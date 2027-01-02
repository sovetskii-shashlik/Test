#!/usr/bin/env bash
#
# deploy-imap-tunnel.sh
#
# Устанавливает на VPS:
#   1. Shadowsocks-libev, слушающий только на 127.0.0.1:8388 (наружу не торчит)
#   2. True IMAP Tunnel в режиме "server" — прячет трафик до Shadowsocks
#      внутри IMAP-сессии (почтовый ящик служит транспортом)
#
# Запуск локально:
#   sudo bash deploy-imap-tunnel.sh
#
# Запуск одной строкой с GitHub (замени <user>/<repo>/<branch> на свои):
#   curl -fsSL https://raw.githubusercontent.com/<user>/<repo>/<branch>/deploy-imap-tunnel.sh | sudo bash
#
# Неинтерактивный запуск (без ручного ввода, например из CI или скрипта):
#   curl -fsSL https://raw.githubusercontent.com/<user>/<repo>/<branch>/deploy-imap-tunnel.sh \
#     | sudo IMAP_HOST=imap.mail.ru:993 IMAP_USER=foo@mail.ru IMAP_PASS=xxxx \
#           IMAP_FOLDER_SEND=TunnelS2C IMAP_FOLDER_RECV=TunnelC2S bash
#
# После выполнения скрипт выведет пароль Shadowsocks и готовую строку
# настроек для клиентского плагина — их нужно скопировать на клиентскую
# машину, на сервере они больше нигде не хранятся в открытом виде.

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Запусти от root (sudo bash $0)"
  exit 1
fi

# ---------------------------------------------------------------------------
# Поддержка запуска через "curl ... | bash"
#
# В таком запуске stdin уже занят телом скрипта, поэтому обычный `read`
# либо зависнет, либо прочитает мусор. Решение:
#   - если переменные IMAP_HOST / IMAP_USER / IMAP_PASS / IMAP_FOLDER_SEND /
#     IMAP_FOLDER_RECV заданы заранее (через env), скрипт берёт их и ничего
#     не спрашивает — удобно для автоматизации/CI;
#   - иначе скрипт читает ввод из /dev/tty, что работает даже при curl | bash,
#     пока есть реальный терминал.
#
# Пример неинтерактивного запуска:
#   curl -fsSL https://raw.githubusercontent.com/<user>/<repo>/main/deploy-imap-tunnel.sh \
#     | IMAP_HOST=imap.mail.ru:993 IMAP_USER=foo@mail.ru IMAP_PASS=xxxx \
#       IMAP_FOLDER_SEND=TunnelS2C IMAP_FOLDER_RECV=TunnelC2S bash
# ---------------------------------------------------------------------------
read_input() {
  # read_input <prompt> <varname> [-s]
  local prompt="$1" varname="$2" silent="${3:-}"
  if [ -n "${!varname:-}" ]; then
    return 0
  fi
  if [ ! -e /dev/tty ]; then
    echo "Нет терминала и не задана переменная $varname — запусти с IMAP_HOST/IMAP_USER/IMAP_PASS/IMAP_FOLDER_SEND/IMAP_FOLDER_RECV в окружении." >&2
    exit 1
  fi
  if [ "$silent" = "-s" ]; then
    read -rsp "$prompt" "$varname" < /dev/tty; echo
  else
    read -rp "$prompt" "$varname" < /dev/tty
  fi
}

# ---------------------------------------------------------------------------
# 1/6 Системные пакеты
# ---------------------------------------------------------------------------
echo "=== [1/6] Установка пакетов ==="
apt update -qq
apt install -y -qq shadowsocks-libev git curl nano >/dev/null

# ---------------------------------------------------------------------------
# 2/6 Go (нужен для сборки true-imap-tunnel из исходников)
# ---------------------------------------------------------------------------
echo "=== [2/6] Go ==="
if ! command -v go >/dev/null 2>&1 && [ ! -x /usr/local/go/bin/go ]; then
  ARCH=$(dpkg --print-architecture)
  GOVER="1.26.4"
  echo "Go не найден, ставлю версию ${GOVER} для архитектуры ${ARCH}"
  curl -fsSL "https://go.dev/dl/go${GOVER}.linux-${ARCH}.tar.gz" -o /tmp/go.tar.gz
  rm -rf /usr/local/go
  tar -C /usr/local -xzf /tmp/go.tar.gz
else
  echo "Go уже установлен, пропускаю"
fi
export PATH=$PATH:/usr/local/go/bin
echo "Версия Go: $(go version)"

# ---------------------------------------------------------------------------
# 3/6 Сборка True IMAP Tunnel из исходников
# ---------------------------------------------------------------------------
echo "=== [3/6] Сборка True IMAP Tunnel ==="
if [ ! -d /root/true-imap-tunnel ]; then
  git clone -q https://github.com/noiseonwires/true-imap-tunnel /root/true-imap-tunnel
else
  echo "Репозиторий уже клонирован, обновляю"
  git -C /root/true-imap-tunnel pull -q
fi
cd /root/true-imap-tunnel
go build -trimpath -o /usr/local/bin/true-imap-tunnel ./cmd/true-imap-tunnel
echo "Бинарник собран: /usr/local/bin/true-imap-tunnel"

# ---------------------------------------------------------------------------
# 4/6 Shadowsocks — слушает ТОЛЬКО локально, наружу не светится
# ---------------------------------------------------------------------------
echo "=== [4/6] Настройка Shadowsocks (127.0.0.1:8388) ==="
SS_PASS=$(openssl rand -hex 16)
cat > /etc/shadowsocks-libev/config.json <<EOF
{"server":"127.0.0.1","server_port":8388,"password":"$SS_PASS","method":"chacha20-ietf-poly1305","mode":"tcp_only"}
EOF
systemctl enable --now shadowsocks-libev >/dev/null
systemctl restart shadowsocks-libev
echo "Shadowsocks запущен и слушает 127.0.0.1:8388 (порт недоступен извне — это ожидаемо, снаружи подключается сам туннель)"

# ---------------------------------------------------------------------------
# 5/6 Данные почтового ящика, который будет транспортом
# ---------------------------------------------------------------------------
echo "=== [5/6] Данные почтового ящика ==="
echo "Важно:"
echo "  - Используй ОТДЕЛЬНЫЙ ящик, не основной рабочий/личный."
echo "  - Заранее создай в веб-интерфейсе почты ДВЕ ПУСТЫЕ папки,"
echo "    например TunnelC2S и TunnelS2C."
echo "  - Пароль нужен именно 'пароль приложения' (app password), если"
echo "    почтовый провайдер их поддерживает (Mail.ru, Gmail, Yandex и т.д.),"
echo "    а не основной пароль от аккаунта."
echo ""
read_input "IMAP host:port (напр. imap.mail.ru:993): " IMAP_HOST
read_input "Логин (email): " IMAP_USER
read_input "Пароль приложения (для IMAP, не основной пароль): " IMAP_PASS -s
read_input "Папка для исходящих кадров сервера (folder_send, напр. TunnelS2C): " IMAP_FOLDER_SEND
read_input "Папка для входящих кадров сервера (folder_recv, напр. TunnelC2S): " IMAP_FOLDER_RECV

F_SEND="$IMAP_FOLDER_SEND"
F_RECV="$IMAP_FOLDER_RECV"

python3 - "$IMAP_HOST" "$IMAP_USER" "$IMAP_PASS" "$F_SEND" "$F_RECV" <<'PYEOF'
import sys, json
host, user, pw, fsend, frecv = sys.argv[1:6]
cfg = f'''mode: server
target: "127.0.0.1:8388"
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
echo "Конфиг записан в /root/imap-server.yaml (права 600, читает только root)"

# ---------------------------------------------------------------------------
# 6/6 systemd-служба
# ---------------------------------------------------------------------------
echo "=== [6/6] Служба systemd ==="
cat > /etc/systemd/system/imap-tunnel.service <<'EOF'
[Unit]
Description=True IMAP Tunnel (server mode)
After=network-online.target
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
# Итог
# ---------------------------------------------------------------------------
echo ""
echo "=== ГОТОВО ==="
echo "Shadowsocks пароль (для клиента): $SS_PASS"
echo "Метод шифрования:                 chacha20-ietf-poly1305"
echo "Порт сервера (для клиента):       8388"
echo "Адрес сервера:                    $(curl -s -4 ifconfig.me || echo 'этот VPS')"
echo ""
echo "Строка настроек плагина True IMAP Tunnel на КЛИЕНТЕ"
echo "(папки отправки/приёма указаны уже зеркально серверным — менять не надо):"
echo "imap_host=${IMAP_HOST};imap_username=${IMAP_USER};imap_password=<ПАРОЛЬ_ПРИЛОЖЕНИЯ>;folder_send=${F_RECV};folder_recv=${F_SEND};dns_server=1.1.1.1"
echo "(вместо <ПАРОЛЬ_ПРИЛОЖЕНИЯ> подставь тот же пароль приложения, что вводил(а) выше —"
echo " он сюда намеренно не подставляется, чтобы не попасть в журнал/историю терминала второй раз)"
echo ""
echo "Что делать дальше:"
echo "  1. Скопируй пароль Shadowsocks и строку настроек плагина в надёжное"
echo "     место (менеджер паролей) — они больше нигде в открытом виде не"
echo "     хранятся."
echo "  2. На клиентской машине настрой Shadowsocks-клиент с этим паролем и"
echo "     методом шифрования, а также плагин True IMAP Tunnel с указанной"
echo "     строкой настроек."
echo "  3. Проверь статус службы на сервере:"
echo "       journalctl -u imap-tunnel -n 20 --no-pager"
echo "     и статус Shadowsocks:"
echo "       systemctl status shadowsocks-libev --no-pager"
echo "  4. Если туннель не поднимается — проверь, что обе IMAP-папки"
echo "     (folder_send/folder_recv) реально существуют в ящике и что"
echo "     включён доступ по IMAP в настройках почты."
echo "  5. Файл /root/imap-server.yaml содержит пароль от почты в открытом"
echo "     виде — храни VPS так же аккуратно, как и учётку от почты."
