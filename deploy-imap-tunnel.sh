#!/usr/bin/env bash
#
# deploy-imap-tunnel.sh
#
# Устанавливает на VPS:
#   1. shadowsocks-rust (ssserver) в режиме Shadowsocks-2022 с мульти-юзером —
#      несколько профилей (паролей) на ОДНОМ порту 127.0.0.1:<порт>
#   2. True IMAP Tunnel в режиме "server" — прячет трафик до ssserver внутри
#      IMAP-сессии (почтовый ящик служит транспортом)
#
# Запуск локально:
#   sudo bash deploy-imap-tunnel.sh
#
# Запуск одной строкой с GitHub (замени <user>/<repo>/<branch> на свои):
#   curl -fsSL https://raw.githubusercontent.com/<user>/<repo>/<branch>/deploy-imap-tunnel.sh | sudo bash
#
# Неинтерактивный запуск (без ручного ввода, например из CI или скрипта):
#   curl -fsSL .../deploy-imap-tunnel.sh \
#     | sudo IMAP_HOST=imap.mail.ru:993 IMAP_USER=foo@mail.ru IMAP_PASS=xxxx \
#           IMAP_FOLDER_SEND=TunnelS2C IMAP_FOLDER_RECV=TunnelC2S \
#           PROFILES=alice,bob,carol bash
#
# По умолчанию ssserver пытается занять порт 127.0.0.1:8388. Если он занят,
# скрипт предложит ближайший свободный (Enter — согласиться, или ввести свой).
# Чтобы задать порт заранее и не спрашивать интерактивно, передай SS_PORT и
# SS_PORT_SET=1 (вторая переменная говорит скрипту "я знаю, что делаю, не
# подменяй порт даже если он занят"):
#   ... | sudo SS_PORT=9000 SS_PORT_SET=1 IMAP_HOST=... bash
#
# Профили (пользователи) на одном порту задаются либо через PROFILES
# (через запятую: PROFILES=alice,bob,carol), либо интерактивно — скрипт
# будет спрашивать имена по одному, пустая строка завершает ввод.
#
# После выполнения скрипт выведет для КАЖДОГО профиля отдельную строку
# подключения (пароль в формате серверный_ключ:пользовательский_ключ) —
# их нужно скопировать на клиентские машины, на сервере они больше нигде
# в открытом виде не хранятся.

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Запусти от root (sudo bash $0)"
  exit 1
fi

# ---------------------------------------------------------------------------
# Косметика: цвета только если вывод реально идёт в терминал (не в файл/лог)
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
  C_RESET='\033[0m'; C_BOLD='\033[1m'
  C_GREEN='\033[32m'; C_YELLOW='\033[33m'; C_RED='\033[31m'
  C_BLUE='\033[34m'; C_CYAN='\033[36m'
else
  C_RESET=''; C_BOLD=''; C_GREEN=''; C_YELLOW=''; C_RED=''; C_BLUE=''; C_CYAN=''
fi

step()  { printf '\n%b==>%b %s\n' "${C_BOLD}${C_CYAN}" "$C_RESET" "$1"; }
ok()    { printf '%b✓%b %s\n' "$C_GREEN" "$C_RESET" "$1"; }
info()  { printf '%b·%b %s\n' "$C_BLUE" "$C_RESET" "$1"; }
warn()  { printf '%b⚠%b %s\n' "$C_YELLOW" "$C_RESET" "$1"; }
err()   { printf '%b✗%b %s\n' "$C_RED" "$C_RESET" "$1" >&2; }

# ---------------------------------------------------------------------------
# Поддержка запуска через "curl ... | bash"
#
# В таком запуске stdin уже занят телом скрипта, поэтому обычный `read`
# либо зависнет, либо прочитает мусор. Решение:
#   - если переменная уже задана через env, скрипт берёт её и не спрашивает;
#   - иначе скрипт читает ввод из /dev/tty, что работает даже при curl | bash,
#     пока есть реальный терминал.
# ---------------------------------------------------------------------------
read_input() {
  # read_input <prompt> <varname> [-s]
  local prompt="$1" varname="$2" silent="${3:-}"
  if [ -n "${!varname:-}" ]; then
    return 0
  fi
  if [ ! -e /dev/tty ]; then
    echo "Нет терминала и не задана переменная $varname — запусти с нужными переменными в окружении." >&2
    exit 1
  fi
  if [ "$silent" = "-s" ]; then
    read -rsp "$prompt" "$varname" < /dev/tty; echo
  else
    read -rp "$prompt" "$varname" < /dev/tty
  fi
}

# ---------------------------------------------------------------------------
# Проверка занятости локального порта (127.0.0.1:<port>)
#
# Раньше это делалось через реальное TCP-подключение (/dev/tcp), а у него
# нет тайм-аута: если порт свободен, но ответа (RST) по какой-то причине
# не приходит (файрвол, специфика сети), попытка подключения висит минутами
# и весь скрипт зависает ровно на этом шаге. Теперь вместо подключения
# читаем таблицу слушающих сокетов напрямую — это мгновенно и не зависит
# от сети вообще.
# ---------------------------------------------------------------------------
port_is_busy() {
  local port="$1"
  if command -v ss >/dev/null 2>&1; then
    ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "[.:]${port}\$"
    return $?
  fi
  if command -v netstat >/dev/null 2>&1; then
    netstat -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "[.:]${port}\$"
    return $?
  fi
  # Ни ss, ни netstat не нашлись (редкий случай) — подстраховываемся
  # реальным подключением, но жёстко ограничиваем его по времени,
  # чтобы не повторить прежнее зависание.
  warn "Не нашёл ни ss, ни netstat — проверяю порт $port через TCP-подключение с тайм-аутом 1с"
  timeout 1 bash -c "exec 3<>/dev/tcp/127.0.0.1/${port}" 2>/dev/null
}

find_free_port() {
  local port="$1"
  local tries=0
  while [ "$tries" -lt 200 ]; do
    if ! port_is_busy "$port"; then
      echo "$port"
      return 0
    fi
    port=$((port + 1))
    tries=$((tries + 1))
  done
  echo "Не удалось найти свободный порт в диапазоне 200 попыток" >&2
  return 1
}

# ---------------------------------------------------------------------------
# 1/7 Системные пакеты
# ---------------------------------------------------------------------------
step "[1/7] Установка пакетов"
apt update -qq
apt install -y -qq git curl nano xz-utils openssl >/dev/null
ok "Пакеты установлены"

# ---------------------------------------------------------------------------
# 2/7 Go (нужен для сборки true-imap-tunnel из исходников)
# ---------------------------------------------------------------------------
step "[2/7] Go"
if ! command -v go >/dev/null 2>&1 && [ ! -x /usr/local/go/bin/go ]; then
  ARCH=$(dpkg --print-architecture)
  GOVER="1.26.4"
  info "Go не найден, ставлю версию ${GOVER} для архитектуры ${ARCH}"
  curl -fsSL "https://go.dev/dl/go${GOVER}.linux-${ARCH}.tar.gz" -o /tmp/go.tar.gz
  rm -rf /usr/local/go
  tar -C /usr/local -xzf /tmp/go.tar.gz
else
  info "Go уже установлен, пропускаю"
fi
export PATH=$PATH:/usr/local/go/bin
ok "Версия Go: $(go version)"

# ---------------------------------------------------------------------------
# 3/7 Сборка True IMAP Tunnel из исходников
# ---------------------------------------------------------------------------
step "[3/7] Сборка True IMAP Tunnel"
if [ ! -d /root/true-imap-tunnel ]; then
  git clone -q https://github.com/noiseonwires/true-imap-tunnel /root/true-imap-tunnel
else
  info "Репозиторий уже клонирован, обновляю"
  git -C /root/true-imap-tunnel pull -q
fi
cd /root/true-imap-tunnel
go build -trimpath -o /usr/local/bin/true-imap-tunnel ./cmd/true-imap-tunnel
ok "Бинарник собран: /usr/local/bin/true-imap-tunnel"

# ---------------------------------------------------------------------------
# 4/7 Установка shadowsocks-rust (ssserver) + мульти-юзер конфиг
# ---------------------------------------------------------------------------
step "[4/7] shadowsocks-rust (ssserver), мульти-юзер на одном порту"

DEBARCH=$(dpkg --print-architecture)
case "$DEBARCH" in
  amd64)   SSRUST_TARGET="x86_64-unknown-linux-gnu" ;;
  arm64)   SSRUST_TARGET="aarch64-unknown-linux-gnu" ;;
  armhf)   SSRUST_TARGET="armv7-unknown-linux-gnueabihf" ;;
  *)
    echo "Архитектура $DEBARCH не поддерживается этим скриптом для автозагрузки shadowsocks-rust." >&2
    echo "Собери ssserver вручную (cargo install shadowsocks-rust) и положи в /usr/local/bin/ssserver." >&2
    exit 1
    ;;
esac

if ! command -v ssserver >/dev/null 2>&1; then
  # Важно: сначала полностью забираем ответ curl в переменную, а уже потом
  # парсим его. Если пустить curl напрямую в `grep -m1`, grep закрывает канал
  # сразу после первого совпадения, curl получает SIGPIPE и падает с кодом 23,
  # что вместе с `set -e`/`pipefail` валит весь скрипт.
  SSRUST_API_RESPONSE=$(curl -fsSL https://api.github.com/repos/shadowsocks/shadowsocks-rust/releases/latest)
  SSRUST_TAG=$(printf '%s\n' "$SSRUST_API_RESPONSE" | grep '"tag_name"' | head -n1 | sed -E 's/.*"tag_name":[[:space:]]*"([^"]+)".*/\1/')
  if [ -z "$SSRUST_TAG" ]; then
    err "Не удалось узнать последнюю версию shadowsocks-rust через GitHub API (возможно, рейт-лимит). Попробуй запустить скрипт ещё раз чуть позже."
    exit 1
  fi
  SSRUST_ASSET="shadowsocks-${SSRUST_TAG}.${SSRUST_TARGET}.tar.xz"
  SSRUST_URL="https://github.com/shadowsocks/shadowsocks-rust/releases/download/${SSRUST_TAG}/${SSRUST_ASSET}"
  info "Скачиваю shadowsocks-rust ${SSRUST_TAG} (${SSRUST_TARGET})"
  curl -fsSL "$SSRUST_URL" -o /tmp/shadowsocks-rust.tar.xz
  mkdir -p /opt/shadowsocks-rust
  tar -C /opt/shadowsocks-rust -xJf /tmp/shadowsocks-rust.tar.xz
  ln -sf /opt/shadowsocks-rust/ssserver /usr/local/bin/ssserver
  ok "ssserver установлен: /usr/local/bin/ssserver -> /opt/shadowsocks-rust/ssserver"
else
  info "ssserver уже установлен, пропускаю загрузку"
fi

DEFAULT_SS_PORT=8388
SS_PORT="${SS_PORT:-$DEFAULT_SS_PORT}"

info "Проверяю порт $SS_PORT..."
if port_is_busy "$SS_PORT"; then
  warn "Порт $SS_PORT уже занят каким-то процессом на 127.0.0.1"
  SUGGESTED_PORT=$(find_free_port $((SS_PORT + 1)))
  if [ -n "${SS_PORT_SET:-}" ]; then
    warn "SS_PORT задан через переменную окружения — использую его как есть, несмотря на занятость. Если не уверен(а), останови сначала тот процесс или сними SS_PORT из окружения."
  elif [ -e /dev/tty ]; then
    read -rp "Свободный порт рядом: $SUGGESTED_PORT. Нажми Enter, чтобы использовать его, либо введи свой порт вручную: " PORT_CHOICE < /dev/tty
    if [ -n "$PORT_CHOICE" ]; then
      SS_PORT="$PORT_CHOICE"
      if port_is_busy "$SS_PORT"; then
        err "Порт $SS_PORT тоже занят. Останавливаю выполнение — перезапусти скрипт и укажи другой порт."
        exit 1
      fi
    else
      SS_PORT="$SUGGESTED_PORT"
    fi
  else
    SS_PORT="$SUGGESTED_PORT"
    info "Нет терминала для ручного выбора — автоматически беру свободный порт $SS_PORT"
  fi
fi
ok "Использую порт $SS_PORT"

# Список профилей (пользователей одного порта).
# Через PROFILES="alice,bob,carol" — без вопросов.
# Иначе спрашиваем по одному, пустая строка завершает ввод (минимум один профиль).
PROFILE_NAMES=()
if [ -n "${PROFILES:-}" ]; then
  IFS=',' read -ra PROFILE_NAMES <<< "$PROFILES"
else
  if [ ! -e /dev/tty ]; then
    err "Нет терминала и не задана переменная PROFILES — укажи PROFILES=имя1,имя2,..."
    exit 1
  fi
  info "Введи имена профилей по одному (например: alice). Пустая строка — закончить ввод."
  while true; do
    read -rp "Имя профиля (Enter чтобы закончить): " NAME < /dev/tty
    if [ -z "$NAME" ]; then
      if [ "${#PROFILE_NAMES[@]}" -eq 0 ]; then
        warn "Нужен хотя бы один профиль."
        continue
      fi
      break
    fi
    PROFILE_NAMES+=("$NAME")
  done
fi
ok "Профили: ${PROFILE_NAMES[*]}"

SS_METHOD="2022-blake3-aes-128-gcm"
SS_SERVER_KEY=$(openssl rand -base64 16)

mkdir -p /etc/shadowsocks-rust
PROFILES_JSON_FILE=$(mktemp)
: > "$PROFILES_JSON_FILE"
declare -A PROFILE_KEYS
for NAME in "${PROFILE_NAMES[@]}"; do
  KEY=$(openssl rand -base64 16)
  PROFILE_KEYS["$NAME"]="$KEY"
  echo "${NAME}	${KEY}" >> "$PROFILES_JSON_FILE"
done

python3 - "$SS_PORT" "$SS_METHOD" "$SS_SERVER_KEY" "$PROFILES_JSON_FILE" <<'PYEOF'
import sys, json
port, method, server_key, profiles_file = sys.argv[1:5]
users = []
with open(profiles_file) as f:
    for line in f:
        line = line.rstrip("\n")
        if not line:
            continue
        name, key = line.split("\t", 1)
        users.append({"name": name, "password": key})
cfg = {
    "server": "127.0.0.1",
    "server_port": int(port),
    "password": server_key,
    "method": method,
    "mode": "tcp_only",
    "users": users,
}
with open("/etc/shadowsocks-rust/config.json", "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
PYEOF
rm -f "$PROFILES_JSON_FILE"
chmod 600 /etc/shadowsocks-rust/config.json
ok "Конфиг записан: /etc/shadowsocks-rust/config.json (права 600)"

cat > /etc/systemd/system/ssserver.service <<'EOF'
[Unit]
Description=shadowsocks-rust server (multi-user)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/ssserver -c /etc/shadowsocks-rust/config.json
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now ssserver
ok "ssserver запущен и слушает 127.0.0.1:${SS_PORT} (порт недоступен извне — это ожидаемо, снаружи подключается сам туннель)"

# ---------------------------------------------------------------------------
# 5/7 Данные почтового ящика, который будет транспортом
# ---------------------------------------------------------------------------
step "[5/7] Данные почтового ящика"
warn "Используй ОТДЕЛЬНЫЙ ящик, не основной рабочий/личный"
info "Заранее создай в веб-интерфейсе почты ДВЕ ПУСТЫЕ папки, например TunnelC2S и TunnelS2C"
info "Пароль нужен именно 'пароль приложения' (app password), если провайдер их поддерживает (Mail.ru, Gmail, Yandex и т.д.), а не основной пароль от аккаунта"
echo ""
read_input "IMAP host:port (напр. imap.mail.ru:993): " IMAP_HOST
read_input "Логин (email): " IMAP_USER
read_input "Пароль приложения (для IMAP, не основной пароль): " IMAP_PASS -s
read_input "Папка для исходящих кадров сервера (folder_send, напр. TunnelS2C): " IMAP_FOLDER_SEND
read_input "Папка для входящих кадров сервера (folder_recv, напр. TunnelC2S): " IMAP_FOLDER_RECV

F_SEND="$IMAP_FOLDER_SEND"
F_RECV="$IMAP_FOLDER_RECV"

python3 - "$IMAP_HOST" "$IMAP_USER" "$IMAP_PASS" "$F_SEND" "$F_RECV" "$SS_PORT" <<'PYEOF'
import sys, json
host, user, pw, fsend, frecv, ss_port = sys.argv[1:7]
cfg = f'''mode: server
target: "127.0.0.1:{ss_port}"
accounts:
  - name: "primary"
    host: {json.dumps(host)}
    username: {json.dumps(user)}
    password: {json.dumps(pw)}
    tls: "implicit"
    folder_send: {json.dumps(fsend)}
    folder_recv: {json.dumps(frecv)}
throttle_backoff_ms: 5000
'''
open("/root/imap-server.yaml", "w").write(cfg)
PYEOF
chmod 600 /root/imap-server.yaml
ok "Конфиг записан в /root/imap-server.yaml (права 600, читает только root)"

# ---------------------------------------------------------------------------
# 6/7 systemd-служба imap-tunnel
# ---------------------------------------------------------------------------
step "[6/7] Служба systemd (imap-tunnel)"
cat > /etc/systemd/system/imap-tunnel.service <<'EOF'
[Unit]
Description=True IMAP Tunnel (server mode)
After=network-online.target ssserver.service
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/true-imap-tunnel -config /root/imap-server.yaml
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now imap-tunnel
sleep 5

# ---------------------------------------------------------------------------
# 7/7 Итог
# ---------------------------------------------------------------------------
SERVER_IP=$(curl -s -4 ifconfig.me || echo 'этот VPS')

printf '\n%b' "${C_BOLD}${C_GREEN}"
echo "┌──────────────────────────────────────────────────────────────┐"
echo "│                         ГОТОВО ✓                              │"
echo "└──────────────────────────────────────────────────────────────┘"
printf '%b\n' "$C_RESET"

echo "Адрес сервера:               $SERVER_IP"
echo "Порт сервера (для клиента):  $SS_PORT"
echo "Метод шифрования:            $SS_METHOD"
echo ""
info "Пароль для клиента в мульти-юзер Shadowsocks-2022 собирается так: серверный_ключ:пользовательский_ключ"
echo ""
printf '%b%s%b\n' "$C_BOLD" "Строки подключения по профилям:" "$C_RESET"
for NAME in "${PROFILE_NAMES[@]}"; do
  KEY="${PROFILE_KEYS[$NAME]}"
  printf '  %b[%s]%b shadowsocks_password=%s:%s  method=%s  port=%s\n' \
    "$C_CYAN" "$NAME" "$C_RESET" "$SS_SERVER_KEY" "$KEY" "$SS_METHOD" "$SS_PORT"
done
echo ""
printf '%b%s%b\n' "$C_BOLD" "Строка настроек плагина True IMAP Tunnel на КЛИЕНТЕ:" "$C_RESET"
info "Одна на всех, почтовый ящик общий, различаются только Shadowsocks-пароли выше"
info "Папки отправки/приёма указаны уже зеркально серверным — менять не надо"
echo "imap_host=${IMAP_HOST};imap_username=${IMAP_USER};imap_password=<ПАРОЛЬ_ПРИЛОЖЕНИЯ>;folder_send=${F_RECV};folder_recv=${F_SEND};dns_server=1.1.1.1"
warn "вместо <ПАРОЛЬ_ПРИЛОЖЕНИЯ> подставь тот же пароль приложения, что вводил(а) выше — он сюда намеренно не подставляется, чтобы не попасть в журнал/историю терминала второй раз"
echo ""
printf '%b%s%b\n' "$C_BOLD" "Что делать дальше:" "$C_RESET"
echo "  1. Скопируй строки подключения по профилям и строку плагина в надёжное"
echo "     место (менеджер паролей) — они больше нигде в открытом виде не хранятся."
echo "  2. На каждой клиентской машине настрой Shadowsocks-клиент со своим"
echo "     профильным паролем (метод ${SS_METHOD}, порт ${SS_PORT}), а также"
echo "     плагин True IMAP Tunnel с общей строкой настроек выше."
echo "  3. Проверь статус служб на сервере:"
echo "       journalctl -u imap-tunnel -n 20 --no-pager"
echo "       journalctl -u ssserver -n 20 --no-pager"
echo "  4. Если туннель не поднимается — проверь, что обе IMAP-папки"
echo "     (folder_send/folder_recv) реально существуют в ящике и что"
echo "     включён доступ по IMAP в настройках почты."
echo "  5. Файлы /root/imap-server.yaml и /etc/shadowsocks-rust/config.json"
echo "     содержат секреты в открытом виде — храни VPS так же аккуратно,"
echo "     как и учётку от почты."
echo "  6. Чтобы добавить профиль позже, вручную допиши пользователя в"
echo "     /etc/shadowsocks-rust/config.json (поле users) и выполни"
echo "     'systemctl restart ssserver' — пересоздавать всё заново не нужно."
