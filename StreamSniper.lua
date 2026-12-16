--// Stream Sniper V1.5
--// UI style: The Last Path / textboxes: Fly GUI V5.0

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local StarterGui = game:GetService("StarterGui")

local localPlayer = Players.LocalPlayer

local Config = { DefaultLanguage = "en" }

local WARNING_STR = "_|WARNING:-DO-NOT-SHARE-THIS.--Sharing-this-will-allow-someone-to-log-in-as-you-and-to-steal-your-ROBUX-and-items.|_"

local Localization = {
    en = {
        title = "Stream Sniper",
        lang_switch = "RU",
        start_search = "Search",
        stop_search = "Stop",
        status_ready = "Ready.",
        placeholder_nick = "enter username",
        placeholder_place = "PlaceID (optional)",
        placeholder_cookie = "cookie (optional)",
        warning_cookie = "⚠ Never share or show your cookie. Anyone with it can access your account without password or 2FA.",
        list_header = "Actions & help",
        cookie_help_btn = "Cookie help (Kiwi Browser)",
        cookie_help_title = "How to get cookie",
        cookie_help_text = "1. Install Kiwi Browser (Google Play).\n2. Open roblox.com and log in.\n3. Tap the three dots next to the address bar.\n4. Tap Developers.\n5. Tap Storage Manager.\n6. Tap cookies.\n7. Find the 7th item named .ROBLOSECURITY.\n8. Copy everything after:\n" .. WARNING_STR .. "\n9. Paste into Stream Sniper.",
        close = "Close",
        teleport = "Teleport",
        copy_job = "Copy Job",
        copy_lua = "Copy Lua",
        copy_place_id = "PlaceID",
        copy_place_name = "Place Name",
        copy_link = "HTTPS",
        no_result = "No result yet",
        resolving_user = "Resolving user...",
        user_not_found = "User not found",
        no_thumb = "No avatar",
        scanning_manual = "Scanning manual PlaceID %d...",
        scanning_current = "Scanning current place %d...",
        scanning_target = "Scanning place %d...",
        scan_progress = "Scanning %d: page %d (%d tokens)",
        found = "Found! Press Teleport.",
        not_found = "Not found",
        manual_not_found = "Not found in manual place",
        place_not_defined = "PlaceID not determined",
        stopping = "Stopping...",
        stopped = "Stopped",
        enter_nick = "Enter username",
        starting = "Starting...",
        current_server = "Current server",
        place_label = "PlaceID: %d",
        job_label = "JobID: %s",
        job_copied = "JobID copied",
        lua_copied = "Lua copied",
        place_copied = "PlaceID copied",
        place_name_copied = "Place name copied",
        link_copied = "HTTPS link copied",
        teleport_sent = "Teleport sent",
        teleport_failed = "Teleport failed — HTTPS link copied",
    },
    ru = {
        title = "Stream Sniper",
        lang_switch = "EN",
        start_search = "Поиск",
        stop_search = "Стоп",
        status_ready = "Готов.",
        placeholder_nick = "введите ник",
        placeholder_place = "PlaceID (необязательно)",
        placeholder_cookie = "cookie (необязательно)",
        warning_cookie = "⚠ Никому не показывай и не передавай cookie. С ним можно войти в аккаунт без пароля и 2FA.",
        list_header = "Действия и помощь",
        cookie_help_btn = "Помощь с cookie (Kiwi Browser)",
        cookie_help_title = "Как получить cookie",
        cookie_help_text = "1. Установи Kiwi Browser (Google Play).\n2. Открой roblox.com и войди в аккаунт.\n3. Нажми три точки рядом со строкой ввода.\n4. Нажми Developers.\n5. Нажми Storage Manager.\n6. Нажми cookies.\n7. Найди 7-й пункт с названием .ROBLOSECURITY.\n8. Скопируй всё после:\n" .. WARNING_STR .. "\n9. Вставь в Stream Sniper.",
        close = "Закрыть",
        teleport = "Телепорт",
        copy_job = "Копир. Job",
        copy_lua = "Копир. Lua",
        copy_place_id = "PlaceID",
        copy_place_name = "Название",
        copy_link = "HTTPS",
        no_result = "Пока нет результата",
        resolving_user = "Ищу пользователя...",
        user_not_found = "Пользователь не найден",
        no_thumb = "Нет аватарки",
        scanning_manual = "Скан ручного PlaceID %d...",
        scanning_current = "Скан текущего плейса %d...",
        scanning_target = "Скан плейса %d...",
        scan_progress = "Скан %d: стр. %d (%d токенов)",
        found = "Найдено! Нажми Телепорт.",
        not_found = "Не найдено",
        manual_not_found = "В ручном плейсе не найдено",
        place_not_defined = "PlaceID не определён",
        stopping = "Остановка...",
        stopped = "Остановлено",
        enter_nick = "Введи ник",
        starting = "Старт...",
        current_server = "Текущий сервер",
        place_label = "PlaceID: %d",
        job_label = "JobID: %s",
        job_copied = "JobID скопирован",
        lua_copied = "Lua скопирован",
        place_copied = "PlaceID скопирован",
        place_name_copied = "Название скопировано",
        link_copied = "HTTPS ссылка скопирована",
        teleport_sent = "Телепорт отправлен",
        teleport_failed = "Телепорт не удался — HTTPS ссылка скопирована",
    }
}

local currentLang = Config.DefaultLanguage
local L = Localization[currentLang]

local function switchLang()
    currentLang = (currentLang == "ru") and "en" or "ru"
    L = Localization[currentLang]
end

local function fmt(key, ...)
    local s = L[key]
    if select("#", ...) > 0 then
        return string.format(s, ...)
    end
    return s
end

----------------------------------------------------------------------
-- HTTP
----------------------------------------------------------------------
local running = false
local abort = false
local csrfToken = nil

local function getHeader(headers, name)
    if type(headers) ~= "table" then return nil end
    local low = name:lower()
    for k, v in pairs(headers) do
        if tostring(k):lower() == low then return v end
    end
    return nil
end

local function rawRequest(opts)
    local fn = request or http_request or (syn and syn.request)
    if not fn then return nil end
    local ok, res = pcall(fn, opts)
    if ok then return res end
    return nil
end

local function getCookie()
    if getgenv and getgenv().getcookie then
        local ok, c = pcall(getgenv().getcookie)
        if ok and type(c) == "string" and #c > 20 then return c end
    end
    if syn and syn.getcookie then
        local ok, c = pcall(syn.getcookie)
        if ok and type(c) == "string" and #c > 20 then return c end
    end
    return nil
end

local function isRobloxUrl(url)
    if type(url) ~= "string" then return false end
    local low = url:lower()
    return low:find("roblox.com", 1, true) ~= nil
end

local function buildHeaders(url, cookie, withCsrf)
    local h = {
        ["Content-Type"] = "application/json",
        ["Accept"] = "application/json, text/html",
    }
    if cookie and cookie ~= "" and isRobloxUrl(url) then
        h["Cookie"] = ".ROBLOSECURITY=" .. cookie
        if withCsrf and csrfToken then
            h["X-CSRF-TOKEN"] = csrfToken
        end
    end
    return h
end

local function fetchCsrf(cookie)
    if csrfToken then return csrfToken end
    if not cookie or cookie == "" then return nil end
    local url = "https://auth.roblox.com/v2/logout"
    local res = rawRequest({
        Url = url,
        Method = "POST",
        Headers = buildHeaders(url, cookie, false),
        Body = "{}",
    })
    if res then
        local tok = getHeader(res.Headers or res.headers, "x-csrf-token")
        if tok then csrfToken = tok end
    end
    return csrfToken
end

local function postJson(url, bodyTable, cookie, needCsrf)
    local body = HttpService:JSONEncode(bodyTable or {})

    if needCsrf and cookie and cookie ~= "" and not csrfToken then
        fetchCsrf(cookie)
    end

    local function send()
        return rawRequest({
            Url = url,
            Method = "POST",
            Headers = buildHeaders(url, cookie, needCsrf),
            Body = body,
        })
    end

    local res = send()
    local code = res and (res.StatusCode or res.Status) or 0

    if (code == 403 or code == 401) and cookie and cookie ~= "" then
        csrfToken = nil
        fetchCsrf(cookie)
        if csrfToken then
            res = send()
            code = res and (res.StatusCode or res.Status) or 0
        end
    end

    local raw = res and res.Body or nil
    if not raw and (not cookie or cookie == "") then
        local ok, b = pcall(function()
            return HttpService:PostAsync(url, body, Enum.HttpContentType.ApplicationJson)
        end)
        if ok and b then raw = b end
    end
    if not raw then return nil, code end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
    return ok and data or nil, code
end

local function getText(url, cookie)
    local res = rawRequest({
        Url = url,
        Method = "GET",
        Headers = buildHeaders(url, cookie, false),
    })
    if res and res.Body and res.Body ~= "" then return res.Body end
    if not cookie or cookie == "" then
        local ok, b = pcall(game.HttpGet, game, url)
        if ok and b then return b end
    end
    return nil
end

local function getJson(url, cookie)
    local raw = getText(url, cookie)
    if not raw then return nil end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
    return ok and data or nil
end

local function normalizeUrl(u)
    if not u then return nil end
    return (u:gsub("%?.*$", "")):lower()
end

local function resolveUserId(input, cookie)
    input = tostring(input or ""):match("^%s*(.-)%s*$")
    if input == "" then return nil end
    if input:match("^%d+$") then return tonumber(input) end

    local data = postJson("https://users.roblox.com/v1/usernames/users", {
        usernames = { input },
        excludeBannedUsers = false,
    }, cookie, false)
    if data and data.data and data.data[1] and data.data[1].id then
        return data.data[1].id
    end

    local q = HttpService:UrlEncode(input)
    local s = getJson("https://users.roblox.com/v1/users/search?keyword=" .. q .. "&limit=10", cookie)
    if s and s.data then
        local low = input:lower()
        for _, u in ipairs(s.data) do
            if u.name and u.name:lower() == low then return u.id end
        end
        if s.data[1] and s.data[1].id then return s.data[1].id end
    end
    return nil
end

local function getThumbnail(uid, cookie)
    local d = getJson(("https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=%d&size=150x150&format=Png&isCircular=false"):format(uid), cookie)
    if d and d.data and d.data[1] and d.data[1].imageUrl then
        return d.data[1].imageUrl
    end
    return nil
end

local function getPresence(uid, cookie)
    if not cookie or cookie == "" then return nil end
    local data = postJson("https://presence.roblox.com/v1/presence/users", { userIds = { uid } }, cookie, true)
    if data and data.userPresences and data.userPresences[1] then
        return data.userPresences[1]
    end
    return nil
end

local function getPlaceInfo(placeId, cookie)
    local uni = getJson(("https://apis.roblox.com/universes/v1/places/%d/universe"):format(placeId), cookie)
    local universeId = uni and uni.universeId
    local name = nil
    if universeId then
        local g = getJson(("https://games.roblox.com/v1/games?universeIds=%d"):format(universeId), cookie)
        if g and g.data and g.data[1] then name = g.data[1].name end
    end
    return universeId, name
end

local function parseProfilePlace(uid, cookie)
    local html = getText(("https://www.roblox.com/users/%d/profile"):format(uid), cookie)
    if not html then return {} end
    local out = {}
    local function num(pat)
        local m = html:match(pat)
        return m and tonumber(m) or nil
    end
    out.placeId = num('"placeId"%s*:%s*(%d+)')
    out.rootPlaceId = num('"rootPlaceId"%s*:%s*(%d+)')
    out.presenceType = num('"presenceType"%s*:%s*(%d+)')
    if not out.placeId then out.placeId = out.rootPlaceId end
    local g = html:match('"gameId"%s*:%s*"([^"]+)"')
    if g and g ~= "" then out.gameId = g end
    if not out.placeId and out.presenceType == 2 then
        local m = html:match('/games/(%d+)')
        if m then out.placeId = tonumber(m) end
    end
    return out
end

local function scanPlace(placeId, targetThumb, cookie, onProgress)
    local target = normalizeUrl(targetThumb)
    if not target then return nil, "no_thumb" end

    local cursor = ""
    local page = 0
    repeat
        if abort then return nil, "aborted" end

        local url = ("https://games.roblox.com/v1/games/%d/servers/Public?limit=100"):format(placeId)
        if cursor ~= "" then url = url .. "&cursor=" .. HttpService:UrlEncode(cursor) end
        local d = getJson(url, cookie)
        if not d or not d.data then return nil, "api_fail" end

        local all = {}
        for _, s in ipairs(d.data) do
            for _, tok in ipairs(s.playerTokens or {}) do
                all[#all + 1] = { token = tok, server = s.id }
            end
        end

        page = page + 1
        if onProgress then onProgress(page, #all, placeId) end

        for i = 1, #all, 100 do
            if abort then return nil, "aborted" end
            local batch = {}
            local tokenToServer = {}
            for j = i, math.min(i + 99, #all) do
                local e = all[j]
                batch[#batch + 1] = {
                    requestId = "0:" .. e.token .. ":AvatarHeadshot:150x150:png:regular",
                    type = "AvatarHeadShot",
                    targetId = 0,
                    token = e.token,
                    format = "png",
                    size = "150x150",
                }
                tokenToServer[e.token] = e.server
            end

            local r = postJson("https://thumbnails.roblox.com/v1/batch", batch, cookie, false)
            if r and r.data then
                for _, item in ipairs(r.data) do
                    if item.imageUrl and normalizeUrl(item.imageUrl) == target then
                        local tok = item.requestId and item.requestId:match("^0:([^:]+):")
                        if tok and tokenToServer[tok] then
                            return tokenToServer[tok], nil
                        end
                    end
                end
            end
            task.wait(0.25)
        end

        cursor = d.nextPageCursor or ""
    until cursor == ""

    return nil, "not_found"
end

local function buildLua(placeId, jobId)
    return ("local TeleportService = game:GetService('TeleportService')\nlocal Players = game:GetService('Players')\nTeleportService:TeleportToPlaceInstance(%d, '%s', Players.LocalPlayer)"):format(placeId, jobId)
end

local function buildHttpsLink(placeId, jobId)
    return ("https://www.roblox.com/games/start?placeId=%d&gameInstanceId=%s"):format(placeId, jobId)
end

local function copyText(txt)
    return pcall(function()
        if setclipboard then setclipboard(txt)
        elseif toclipboard then toclipboard(txt)
        elseif set_clipboard then set_clipboard(txt)
        else error("no clipboard") end
    end)
end

----------------------------------------------------------------------
-- GUI
----------------------------------------------------------------------
if getgenv and getgenv().StreamSniperGui then
    pcall(function() getgenv().StreamSniperGui:Destroy() end)
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "StreamSniperGUI"
screenGui.ResetOnSpawn = false
local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
if okCore and coreGui then
    screenGui.Parent = coreGui
else
    screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
end
if getgenv then getgenv().StreamSniperGui = screenGui end

local WIDTH = 320
local PAD = 0.05

local isMinimized = false
local isListMinimized = true

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, WIDTH, 0, 226)
frame.Position = UDim2.new(0.5, -WIDTH / 2, 0.5, -113)
frame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
frame.BackgroundTransparency = 0.3
frame.Parent = screenGui
frame.Active = true
frame.Draggable = true

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 8)
UICorner.Parent = frame

local borderFrame = Instance.new("Frame")
borderFrame.Size = frame.Size
borderFrame.Position = frame.Position
borderFrame.BackgroundTransparency = 1
borderFrame.AnchorPoint = frame.AnchorPoint
borderFrame.ZIndex = frame.ZIndex - 1
borderFrame.Parent = screenGui

local borderCorner = frame.UICorner:Clone()
borderCorner.Parent = borderFrame

local borderStroke = Instance.new("UIStroke")
borderStroke.Thickness = 3
borderStroke.LineJoinMode = Enum.LineJoinMode.Round
borderStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
borderStroke.Parent = borderFrame

frame:GetPropertyChangedSignal("Position"):Connect(function()
    borderFrame.Position = frame.Position
end)
frame:GetPropertyChangedSignal("Size"):Connect(function()
    borderFrame.Size = frame.Size
end)

local toggleMinimizeBtn = Instance.new("TextButton")
toggleMinimizeBtn.Size = UDim2.new(0, 20, 0, 20)
toggleMinimizeBtn.Position = UDim2.new(1, -25, 0, 5)
toggleMinimizeBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
toggleMinimizeBtn.Text = "-"
toggleMinimizeBtn.TextColor3 = Color3.new(1, 1, 1)
toggleMinimizeBtn.TextSize = 14
toggleMinimizeBtn.ZIndex = 2
toggleMinimizeBtn.Parent = frame
local toggleMinimizeCorner = Instance.new("UICorner")
toggleMinimizeCorner.CornerRadius = UDim.new(0, 4)
toggleMinimizeCorner.Parent = toggleMinimizeBtn

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 25)
title.Position = UDim2.new(0, 0, 0, 5)
title.BackgroundTransparency = 1
title.Text = "Stream Sniper"
title.TextColor3 = Color3.new(1, 1, 1)
title.Font = Enum.Font.GothamBold
title.TextSize = 18
title.Parent = frame

local textGradient = Instance.new("UIGradient", title)
textGradient.Rotation = 90

local function lerpColor(color1, color2, alpha)
    return Color3.new(
        color1.R + (color2.R - color1.R) * alpha,
        color1.G + (color2.G - color1.G) * alpha,
        color1.B + (color2.B - color1.B) * alpha
    )
end

local function animateTextGradient()
    local duration = 2
    local steps = 60
    local stepTime = duration / steps
    local color1 = Color3.fromRGB(255, 255, 255)
    local color2 = Color3.fromRGB(0, 0, 0)
    while true do
        for i = 0, steps do
            local alpha = i / steps
            textGradient.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, lerpColor(color1, color2, alpha)),
                ColorSequenceKeypoint.new(1, lerpColor(color2, color1, alpha))
            })
            task.wait(stepTime)
        end
        for i = 0, steps do
            local alpha = i / steps
            textGradient.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, lerpColor(color2, color1, alpha)),
                ColorSequenceKeypoint.new(1, lerpColor(color1, color2, alpha))
            })
            task.wait(stepTime)
        end
    end
end

task.spawn(animateTextGradient)

local langBtn = Instance.new("TextButton")
langBtn.Size = UDim2.new(0, 35, 0, 25)
langBtn.Position = UDim2.new(1, -70, 0, 5)
langBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
langBtn.Text = L.lang_switch
langBtn.TextColor3 = Color3.new(1, 1, 1)
langBtn.Font = Enum.Font.GothamBold
langBtn.TextSize = 12
langBtn.Parent = frame
local langCorner = Instance.new("UICorner")
langCorner.CornerRadius = UDim.new(0, 4)
langCorner.Parent = langBtn

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 16)
statusLabel.Position = UDim2.new(0, 10, 0, 34)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = L.status_ready
statusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 11
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = frame

local function makeTextBox(placeholder, y)
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1 - PAD * 2, 0, 0, 28)
    box.Position = UDim2.new(PAD, 0, 0, y)
    box.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    box.Text = ""
    box.PlaceholderText = placeholder
    box.PlaceholderColor3 = Color3.fromRGB(120, 120, 120)
    box.TextColor3 = Color3.new(1, 1, 1)
    box.ClearTextOnFocus = false
    box.Font = Enum.Font.Code
    box.TextSize = 13
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.TextWrapped = false
    box.ClipsDescendants = true
    box.Parent = frame

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 6)
    pad.PaddingRight = UDim.new(0, 6)
    pad.Parent = box

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = box
    return box
end

local nickBox = makeTextBox(L.placeholder_nick, 52)
local placeBox = makeTextBox(L.placeholder_place, 84)
local cookieBox = makeTextBox(L.placeholder_cookie, 116)

local warningLabel = Instance.new("TextLabel")
warningLabel.Size = UDim2.new(1 - PAD * 2, 0, 0, 32)
warningLabel.Position = UDim2.new(PAD, 0, 0, 0)
warningLabel.BackgroundTransparency = 1
warningLabel.Text = L.warning_cookie
warningLabel.TextColor3 = Color3.fromRGB(255, 150, 120)
warningLabel.Font = Enum.Font.Gotham
warningLabel.TextSize = 10
warningLabel.TextWrapped = true
warningLabel.TextXAlignment = Enum.TextXAlignment.Left
warningLabel.TextYAlignment = Enum.TextYAlignment.Top
warningLabel.Visible = false
warningLabel.Parent = frame

local searchBtn = Instance.new("TextButton")
searchBtn.Size = UDim2.new(1 - PAD * 2, 0, 0, 34)
searchBtn.Position = UDim2.new(PAD, 0, 0, 148)
searchBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
searchBtn.Text = L.start_search
searchBtn.TextColor3 = Color3.new(1, 1, 1)
searchBtn.Font = Enum.Font.Sarpanch
searchBtn.TextSize = 15
searchBtn.Parent = frame
local searchCorner = Instance.new("UICorner")
searchCorner.CornerRadius = UDim.new(0, 6)
searchCorner.Parent = searchBtn

local listHeader = Instance.new("Frame")
listHeader.Size = UDim2.new(1 - PAD * 2, 0, 0, 22)
listHeader.Position = UDim2.new(PAD, 0, 0, 186)
listHeader.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
listHeader.BorderSizePixel = 0
listHeader.Parent = frame
local listHeaderCorner = Instance.new("UICorner")
listHeaderCorner.CornerRadius = UDim.new(0, 6)
listHeaderCorner.Parent = listHeader

local listLabel = Instance.new("TextLabel")
listLabel.Size = UDim2.new(0.8, 0, 1, 0)
listLabel.Position = UDim2.new(0.05, 0, 0, 0)
listLabel.BackgroundTransparency = 1
listLabel.Text = L.list_header
listLabel.TextColor3 = Color3.new(1, 1, 1)
listLabel.Font = Enum.Font.Gotham
listLabel.TextSize = 12
listLabel.TextXAlignment = Enum.TextXAlignment.Left
listLabel.Parent = listHeader

local listToggleBtn = Instance.new("TextButton")
listToggleBtn.Size = UDim2.new(0, 20, 0, 20)
listToggleBtn.Position = UDim2.new(1, -22, 0, 1)
listToggleBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
listToggleBtn.Text = "+"
listToggleBtn.TextColor3 = Color3.new(1, 1, 1)
listToggleBtn.TextSize = 14
listToggleBtn.Parent = listHeader
local listToggleCorner = Instance.new("UICorner")
listToggleCorner.CornerRadius = UDim.new(0, 4)
listToggleCorner.Parent = listToggleBtn

local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.Size = UDim2.new(1 - PAD * 2, 0, 0, 40)
scrollFrame.Position = UDim2.new(PAD, 0, 0, 212)
scrollFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
scrollFrame.BackgroundTransparency = 0.5
scrollFrame.BorderSizePixel = 0
scrollFrame.ScrollBarThickness = 4
scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
scrollFrame.Visible = false
scrollFrame.Parent = frame
local scrollCorner = Instance.new("UICorner")
scrollCorner.CornerRadius = UDim.new(0, 6)
scrollCorner.Parent = scrollFrame

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = scrollFrame

local currentResult = nil

local function setStatus(text)
    statusLabel.Text = text
end

local function setResult(placeId, jobId, gameName)
    currentResult = {
        placeId = placeId,
        jobId = jobId,
        gameName = gameName or ("Place " .. tostring(placeId)),
    }
end

local function updateLayout()
    if isMinimized then return end

    local y = 34 + 16 + 2
    nickBox.Position = UDim2.new(PAD, 0, 0, y)
    y = y + 28 + 4

    placeBox.Position = UDim2.new(PAD, 0, 0, y)
    y = y + 28 + 4

    cookieBox.Position = UDim2.new(PAD, 0, 0, y)
    y = y + 28 + 4

    searchBtn.Position = UDim2.new(PAD, 0, 0, y)
    y = y + 34 + 4

    if warningLabel.Visible then
        warningLabel.Position = UDim2.new(PAD, 0, 0, y)
        y = y + 32 + 4
    end

    listHeader.Position = UDim2.new(PAD, 0, 0, y)
    y = y + 22 + 4

    scrollFrame.Position = UDim2.new(PAD, 0, 0, y)

    local sfH = scrollFrame.Visible and scrollFrame.Size.Y.Offset or 0
    frame.Size = UDim2.new(0, WIDTH, 0, y + sfH + 10)
end

local function updateWarning()
    warningLabel.Text = L.warning_cookie
    warningLabel.Visible = (cookieBox.Text ~= "") and not isMinimized
    updateLayout()
end

cookieBox:GetPropertyChangedSignal("Text"):Connect(updateWarning)

----------------------------------------------------------------------
-- Cookie help dialog
----------------------------------------------------------------------
local cookieDialog = Instance.new("Frame")
cookieDialog.Size = UDim2.new(0, 300, 0, 268)
cookieDialog.Position = UDim2.new(0.5, -150, 0.5, -134)
cookieDialog.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
cookieDialog.BorderSizePixel = 0
cookieDialog.Visible = false
cookieDialog.ZIndex = 100
cookieDialog.Parent = screenGui
local cookieDialogCorner = Instance.new("UICorner")
cookieDialogCorner.CornerRadius = UDim.new(0, 8)
cookieDialogCorner.Parent = cookieDialog

local cookieTitle = Instance.new("TextLabel")
cookieTitle.Size = UDim2.new(1, 0, 0, 22)
cookieTitle.Position = UDim2.new(0, 0, 0, 5)
cookieTitle.BackgroundTransparency = 1
cookieTitle.Text = L.cookie_help_title
cookieTitle.TextColor3 = Color3.new(1, 1, 1)
cookieTitle.Font = Enum.Font.GothamBold
cookieTitle.TextSize = 14
cookieTitle.ZIndex = 101
cookieTitle.Parent = cookieDialog

local cookieContent = Instance.new("TextLabel")
cookieContent.Size = UDim2.new(0.92, 0, 0, 210)
cookieContent.Position = UDim2.new(0.04, 0, 0, 28)
cookieContent.BackgroundTransparency = 1
cookieContent.Text = L.cookie_help_text
cookieContent.TextColor3 = Color3.fromRGB(220, 220, 220)
cookieContent.Font = Enum.Font.Gotham
cookieContent.TextSize = 10
cookieContent.TextWrapped = true
cookieContent.TextXAlignment = Enum.TextXAlignment.Left
cookieContent.TextYAlignment = Enum.TextYAlignment.Top
cookieContent.ZIndex = 101
cookieContent.Parent = cookieDialog

local cookieClose = Instance.new("TextButton")
cookieClose.Size = UDim2.new(0.4, 0, 0, 24)
cookieClose.Position = UDim2.new(0.3, 0, 0, 240)
cookieClose.BackgroundColor3 = Color3.fromRGB(80, 20, 20)
cookieClose.Text = L.close
cookieClose.TextColor3 = Color3.new(1, 1, 1)
cookieClose.Font = Enum.Font.Gotham
cookieClose.TextSize = 12
cookieClose.ZIndex = 101
cookieClose.Parent = cookieDialog
local cookieCloseCorner = Instance.new("UICorner")
cookieCloseCorner.CornerRadius = UDim.new(0, 4)
cookieCloseCorner.Parent = cookieClose

local function showCookieHelp()
    cookieTitle.Text = L.cookie_help_title
    cookieContent.Text = L.cookie_help_text
    cookieClose.Text = L.close
    cookieDialog.Visible = true
end

cookieClose.MouseButton1Click:Connect(function()
    cookieDialog.Visible = false
end)

----------------------------------------------------------------------
-- Result list
----------------------------------------------------------------------
local MAX_SCROLL_H = 200

local refreshList

local function toggleListMinimize()
    isListMinimized = not isListMinimized
    scrollFrame.Visible = not isListMinimized
    listToggleBtn.Text = isListMinimized and "+" or "-"
    updateLayout()
end

refreshList = function()
    for _, child in ipairs(scrollFrame:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    if currentResult then
        local resultFrame = Instance.new("Frame")
        resultFrame.Size = UDim2.new(1, 0, 0, 0)
        resultFrame.AutomaticSize = Enum.AutomaticSize.Y
        resultFrame.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
        resultFrame.BorderSizePixel = 0
        resultFrame.LayoutOrder = 1
        resultFrame.Parent = scrollFrame

        local rc = Instance.new("UICorner")
        rc.CornerRadius = UDim.new(0, 6)
        rc.Parent = resultFrame

        local rlayout = Instance.new("UIListLayout")
        rlayout.Padding = UDim.new(0, 4)
        rlayout.SortOrder = Enum.SortOrder.LayoutOrder
        rlayout.Parent = resultFrame

        local rpad = Instance.new("UIPadding")
        rpad.PaddingLeft = UDim.new(0, 6)
        rpad.PaddingRight = UDim.new(0, 6)
        rpad.PaddingTop = UDim.new(0, 6)
        rpad.PaddingBottom = UDim.new(0, 6)
        rpad.Parent = resultFrame

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Size = UDim2.new(1, 0, 0, 16)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Text = currentResult.gameName
        nameLabel.TextColor3 = Color3.new(1, 1, 1)
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.TextSize = 11
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.LayoutOrder = 1
        nameLabel.Parent = resultFrame

        local placeLabel = Instance.new("TextLabel")
        placeLabel.Size = UDim2.new(1, 0, 0, 14)
        placeLabel.BackgroundTransparency = 1
        placeLabel.Text = fmt("place_label", currentResult.placeId)
        placeLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
        placeLabel.Font = Enum.Font.Code
        placeLabel.TextSize = 11
        placeLabel.TextXAlignment = Enum.TextXAlignment.Left
        placeLabel.LayoutOrder = 2
        placeLabel.Parent = resultFrame

        local jobLabel = Instance.new("TextLabel")
        jobLabel.Size = UDim2.new(1, 0, 0, 14)
        jobLabel.BackgroundTransparency = 1
        jobLabel.Text = fmt("job_label", tostring(currentResult.jobId))
        jobLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
        jobLabel.Font = Enum.Font.Code
        jobLabel.TextSize = 11
        jobLabel.TextXAlignment = Enum.TextXAlignment.Left
        jobLabel.TextTruncate = Enum.TextTruncate.AtEnd
        jobLabel.LayoutOrder = 3
        jobLabel.Parent = resultFrame

        local function makeRow(order)
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, 0, 0, 22)
            row.BackgroundTransparency = 1
            row.LayoutOrder = order
            row.Parent = resultFrame

            local rl = Instance.new("UIListLayout")
            rl.FillDirection = Enum.FillDirection.Horizontal
            rl.Padding = UDim.new(0, 4)
            rl.SortOrder = Enum.SortOrder.LayoutOrder
            rl.Parent = row
            return row
        end

        local function makeBtn(parentRow, text, order, cb, bg)
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1 / 3, -3, 1, 0)
            b.LayoutOrder = order
            b.BackgroundColor3 = bg or Color3.fromRGB(60, 60, 60)
            b.Text = text
            b.TextColor3 = Color3.new(1, 1, 1)
            b.Font = Enum.Font.Gotham
            b.TextSize = 9
            b.TextTruncate = Enum.TextTruncate.AtEnd
            b.Parent = parentRow
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(0, 4)
            c.Parent = b
            b.MouseButton1Click:Connect(cb)
            return b
        end

        local row1 = makeRow(4)

        makeBtn(row1, L.teleport, 1, function()
            local ok = pcall(function()
                TeleportService:TeleportToPlaceInstance(currentResult.placeId, currentResult.jobId, localPlayer)
            end)
            if ok then
                setStatus(L.teleport_sent)
            else
                copyText(buildHttpsLink(currentResult.placeId, currentResult.jobId))
                setStatus(L.teleport_failed)
            end
        end, Color3.fromRGB(45, 90, 50))

        makeBtn(row1, L.copy_lua, 2, function()
            copyText(buildLua(currentResult.placeId, currentResult.jobId))
            setStatus(L.lua_copied)
        end)

        makeBtn(row1, L.copy_job, 3, function()
            copyText(tostring(currentResult.jobId))
            setStatus(L.job_copied)
        end)

        local row2 = makeRow(5)

        makeBtn(row2, L.copy_place_id, 1, function()
            copyText(tostring(currentResult.placeId))
            setStatus(L.place_copied)
        end)

        makeBtn(row2, L.copy_place_name, 2, function()
            copyText(tostring(currentResult.gameName))
            setStatus(L.place_name_copied)
        end)

        makeBtn(row2, L.copy_link, 3, function()
            copyText(buildHttpsLink(currentResult.placeId, currentResult.jobId))
            setStatus(L.link_copied)
        end, Color3.fromRGB(50, 80, 120))
    else
        local noRes = Instance.new("TextLabel")
        noRes.Size = UDim2.new(1, 0, 0, 20)
        noRes.BackgroundTransparency = 1
        noRes.Text = L.no_result
        noRes.TextColor3 = Color3.fromRGB(180, 180, 180)
        noRes.Font = Enum.Font.Gotham
        noRes.TextSize = 11
        noRes.LayoutOrder = 1
        noRes.Parent = scrollFrame
    end

    local helpBtn = Instance.new("TextButton")
    helpBtn.Size = UDim2.new(1, 0, 0, 26)
    helpBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
    helpBtn.Text = L.cookie_help_btn
    helpBtn.TextColor3 = Color3.new(1, 1, 1)
    helpBtn.Font = Enum.Font.Gotham
    helpBtn.TextSize = 10
    helpBtn.LayoutOrder = 10
    helpBtn.Parent = scrollFrame
    local hc = Instance.new("UICorner")
    hc.CornerRadius = UDim.new(0, 4)
    hc.Parent = helpBtn
    helpBtn.MouseButton1Click:Connect(showCookieHelp)

    task.defer(function()
        task.wait()
        local contentH = listLayout.AbsoluteContentSize.Y + 8
        local h = math.min(contentH, MAX_SCROLL_H)
        scrollFrame.CanvasSize = UDim2.new(0, 0, 0, contentH)
        scrollFrame.Size = UDim2.new(1 - PAD * 2, 0, 0, h)
        updateLayout()
    end)
end

local function setRunningUI(run)
    if run then
        searchBtn.Text = L.stop_search
        searchBtn.BackgroundColor3 = Color3.fromRGB(80, 20, 20)
    else
        searchBtn.Text = L.start_search
        searchBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    end
end

local function applyLanguage()
    langBtn.Text = L.lang_switch
    searchBtn.Text = running and L.stop_search or L.start_search
    nickBox.PlaceholderText = L.placeholder_nick
    placeBox.PlaceholderText = L.placeholder_place
    cookieBox.PlaceholderText = L.placeholder_cookie
    listLabel.Text = L.list_header
    cookieTitle.Text = L.cookie_help_title
    cookieContent.Text = L.cookie_help_text
    cookieClose.Text = L.close
    warningLabel.Text = L.warning_cookie
    if not running then statusLabel.Text = L.status_ready end
    refreshList()
end

local function startSearch()
    if running then
        abort = true
        setStatus(L.stopping)
        return
    end

    local nick = nickBox.Text:match("^%s*(.-)%s*$")
    if nick == "" then
        setStatus(L.enter_nick)
        return
    end

    local manualPlace = tonumber(placeBox.Text:match("%d+") or "")
    local cookie = cookieBox.Text:match("^%s*(.-)%s*$")
    if cookie == "" then cookie = getCookie() end

    running = true
    abort = false
    currentResult = nil
    refreshList()
    setRunningUI(true)
    setStatus(L.starting)

    task.spawn(function()
        local ok, err = pcall(function()
            local low = nick:lower()
            for _, p in ipairs(Players:GetPlayers()) do
                if p.Name:lower() == low or p.DisplayName:lower() == low then
                    setResult(game.PlaceId, game.JobId, L.current_server)
                    setStatus(L.found)
                    if isListMinimized then toggleListMinimize() end
                    refreshList()
                    return
                end
            end

            setStatus(L.resolving_user)
            local uid = resolveUserId(nick, cookie)
            if not uid then setStatus(L.user_not_found); return end

            local thumb = getThumbnail(uid, cookie)
            if not thumb then setStatus(L.no_thumb); return end

            local function progress(page, tokens, placeId)
                setStatus(fmt("scan_progress", placeId, page, tokens))
            end

            local function finish(pid, jid, name)
                setResult(pid, jid, name)
                setStatus(L.found)
                if isListMinimized then toggleListMinimize() end
                refreshList()
            end

            if manualPlace and manualPlace > 0 then
                setStatus(fmt("scanning_manual", manualPlace))
                local job, scanErr = scanPlace(manualPlace, thumb, cookie, progress)
                if abort then setStatus(L.stopped); return end
                if job then
                    local _, gname = getPlaceInfo(manualPlace, cookie)
                    finish(manualPlace, job, gname or ("Place %d"):format(manualPlace))
                else
                    setStatus(L.manual_not_found)
                end
                return
            end

            setStatus(fmt("scanning_current", game.PlaceId))
            local job, scanErr = scanPlace(game.PlaceId, thumb, cookie, progress)
            if abort then setStatus(L.stopped); return end
            if job then
                finish(game.PlaceId, job, ("Place %d"):format(game.PlaceId))
                return
            end

            local detectedPlace, detectedRoot, detectedJob, detectedName = nil, nil, nil, nil

            if cookie and cookie ~= "" then
                local pres = getPresence(uid, cookie)
                if pres and pres.userPresenceType == 2 then
                    detectedPlace = pres.placeId or pres.rootPlaceId
                    detectedRoot = pres.rootPlaceId
                    if pres.gameId and pres.gameId ~= "" then detectedJob = pres.gameId end
                    detectedName = pres.lastLocation
                end
            end

            if not detectedPlace then
                local prof = parseProfilePlace(uid, cookie)
                if prof.placeId then
                    detectedPlace = prof.placeId
                    detectedRoot = prof.rootPlaceId
                    detectedJob = prof.gameId
                end
            end

            if not detectedPlace then
                setStatus(L.place_not_defined)
                return
            end

            local _, gname = getPlaceInfo(detectedPlace, cookie)
            if not gname then gname = detectedName or ("Place " .. detectedPlace) end

            if detectedJob then
                finish(detectedPlace, detectedJob, gname)
                return
            end

            setStatus(fmt("scanning_target", detectedPlace))
            job, scanErr = scanPlace(detectedPlace, thumb, cookie, progress)
            if abort then setStatus(L.stopped); return end

            if not job and detectedRoot and detectedRoot ~= detectedPlace then
                setStatus(fmt("scanning_target", detectedRoot))
                job, scanErr = scanPlace(detectedRoot, thumb, cookie, progress)
                if abort then setStatus(L.stopped); return end
                if job then detectedPlace = detectedRoot end
            end

            if job then
                finish(detectedPlace, job, gname)
            else
                setStatus(L.not_found)
            end
        end)

        if not ok then setStatus("Error: " .. tostring(err)) end
        running = false
        abort = false
        setRunningUI(false)
    end)
end

searchBtn.MouseButton1Click:Connect(startSearch)
nickBox.FocusLost:Connect(function(enter)
    if enter then startSearch() end
end)

langBtn.MouseButton1Click:Connect(function()
    switchLang()
    applyLanguage()
end)

listToggleBtn.MouseButton1Click:Connect(toggleListMinimize)

local invisibleExpandBtn = Instance.new("TextButton")
invisibleExpandBtn.Size = UDim2.new(1, 0, 1, 0)
invisibleExpandBtn.Position = UDim2.new(0, 0, 0, 0)
invisibleExpandBtn.BackgroundTransparency = 1
invisibleExpandBtn.Text = ""
invisibleExpandBtn.TextTransparency = 1
invisibleExpandBtn.Visible = false
invisibleExpandBtn.Parent = frame

local elementsToHide = {
    langBtn, statusLabel, nickBox, placeBox, cookieBox, warningLabel,
    searchBtn, listHeader, scrollFrame, toggleMinimizeBtn
}

local function toggleMinimize()
    isMinimized = not isMinimized
    if isMinimized then
        title.Text = "SS"
        title.Size = UDim2.new(1, 0, 1, 0)
        title.Position = UDim2.new(0, 0, 0, 0)
        for _, el in ipairs(elementsToHide) do el.Visible = false end
        warningLabel.Visible = false
        frame.Size = UDim2.new(0, 60, 0, 30)
        invisibleExpandBtn.Visible = true
        invisibleExpandBtn.Active = true
    else
        title.Text = "Stream Sniper"
        title.Size = UDim2.new(1, 0, 0, 25)
        title.Position = UDim2.new(0, 0, 0, 5)
        for _, el in ipairs(elementsToHide) do el.Visible = true end
        scrollFrame.Visible = not isListMinimized
        listToggleBtn.Text = isListMinimized and "+" or "-"
        invisibleExpandBtn.Visible = false
        updateWarning()
        updateLayout()
    end
end

toggleMinimizeBtn.MouseButton1Click:Connect(toggleMinimize)
invisibleExpandBtn.MouseButton1Click:Connect(function()
    if isMinimized then toggleMinimize() end
end)

applyLanguage()
updateWarning()
updateLayout()
refreshList()

task.spawn(function()
    local ok, content = pcall(function()
        local userId = Players:GetUserIdFromNameAsync("prespeshnikShashlika")
        local c = Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size420x420)
        return c
    end)
    local icon = ok and content or nil
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = "Stream Sniper",
            Text = "version V1.5",
            Icon = icon,
            Duration = 7
        })
    end)
end)