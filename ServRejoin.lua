local CoreGui = game:GetService("CoreGui")
local TS = game:GetService("TeleportService")
local GS = game:GetService("GuiService")
local UIS = game:GetService("UserInputService")
local HS = game:GetService("HttpService")
local player = game:GetService("Players").LocalPlayer

local ASSET = "rbxassetid://115331816771897"
local KEY = Enum.KeyCode.K
local button, credit
local teleporting, building = false, false

local req = request or http_request
    or (syn and syn.request)
    or (http and http.request)
    or (fluxus and fluxus.request)

local function create(class, parent, properties)
    local object = Instance.new(class)
    for property, value in pairs(properties) do
        object[property] = value
    end
    object.Parent = parent
    return object
end

local function getServer()
    local cursor
    local url = "https://games.roblox.com/v1/games/"
        .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"

    for _ = 1, 10 do
        local address = url .. (cursor and
            "&cursor=" .. HS:UrlEncode(cursor) or "")

        local body = req and req({
            Url = address,
            Method = "GET"
        }).Body or game:HttpGet(address)

        local data = HS:JSONDecode(body)
        local servers = {}

        for _, server in ipairs(data.data or {}) do
            if server.id ~= game.JobId
                and server.playing < server.maxPlayers then
                table.insert(servers, server.id)
            end
        end

        if #servers > 0 then
            return servers[math.random(#servers)]
        end

        cursor = data.nextPageCursor
        if not cursor or cursor == "" then break end
    end
end

local function hop()
    if teleporting then return end
    teleporting = true

    task.spawn(function()
        local success, err = pcall(function()
            local server = getServer()
            assert(server, "No available servers")
            TS:TeleportToPlaceInstance(game.PlaceId, server, player)
        end)

        if not success then
            teleporting = false
            warn(err)
        end
    end)
end

TS.TeleportInitFailed:Connect(function(p)
    if p == player then teleporting = false end
end)

local function createButton()
    if building or (button and button.Parent) then return end
    building = true

    local shield = CoreGui:FindFirstChild("SettingsShield", true)
    local frame = shield and shield:FindFirstChild("MenuButtons", true)

    if not frame then
        building = false
        return
    end

    local template = frame:FindFirstChild("MenuButtonContainer1")
        or frame:FindFirstChild("MenuButtonContainer2")

    if not template then
        building = false
        return
    end

    local duplicate = frame:FindFirstChild("IntegratedServerHopButton")
    if duplicate then duplicate:Destroy() end

    button = template:Clone()
    button.Name = "IntegratedServerHopButton"
    button.LayoutOrder = 3

    local existing = frame:FindFirstChild("MenuButtonContainer3")
    if existing then existing.LayoutOrder = 4 end

    local label = button:FindFirstChildWhichIsA("TextLabel", true)
    if label then label.Text = "Server Hop" end

    local hint = button:FindFirstChild("Hint", true)

    if hint and (hint:IsA("ImageLabel") or hint:IsA("ImageButton")) then
        hint.Size = UDim2.fromOffset(24, 24)
        hint.ImageTransparency = 1
        hint.BackgroundTransparency = 1
        hint.ClipsDescendants = false

        local keycap = create("Frame", hint, {
            Name = "CustomKeycap",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = hint.ZIndex + 1
        })

        create("UIStroke", keycap, {
            Color = Color3.new(1, 1, 1),
            Thickness = 1.8,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        create("UICorner", keycap, {
            CornerRadius = UDim.new(0, 1)
        })

        create("ImageLabel", keycap, {
            Image = ASSET,
            Size = UDim2.new(1, -6, 1, -6),
            Position = UDim2.fromScale(0.5, 0.5),
            AnchorPoint = Vector2.new(0.5, 0.5),
            BackgroundTransparency = 1,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = keycap.ZIndex + 1
        })

        create("TextLabel", keycap, {
            Text = KEY.Name,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            TextColor3 = Color3.new(1, 1, 1),
            Font = Enum.Font.GothamMedium,
            TextSize = 14,
            ZIndex = keycap.ZIndex + 2
        })
    end

    local click = button:FindFirstChild("MenuButton", true)
        or button:FindFirstChildWhichIsA("GuiButton", true)

    if click and click:IsA("GuiButton") then
        click.Activated:Connect(hop)

        local function hover(value)
            click.BackgroundTransparency = value
            if click:IsA("ImageButton") then
                click.ImageTransparency = value
            end
        end

        click.MouseEnter:Connect(function() hover(0.81) end)
        click.MouseLeave:Connect(function() hover(0.88) end)
    end

    local channel = shield:FindFirstChild("ServerChannelLabel", true)

    if channel and not credit then
        credit = channel:Clone()
        credit.Name = "IntegratedServerHopCreditLabel"
        credit.Text = "Integrated Server Hop by <b><font color='#69aee5'>Bases</font></b>"
        credit.RichText = true
        credit.Size = UDim2.fromOffset(190, 26)
        credit.LayoutOrder = 7
        credit.Parent = channel.Parent
    end

    button.Parent = frame
    building = false
end

UIS.InputBegan:Connect(function(input)
    if input.KeyCode == KEY and GS.MenuIsOpen
        and not UIS:GetFocusedTextBox() then
        hop()
    end
end)

GS.MenuOpened:Connect(function()
    task.wait(0.1)
    if GS.MenuIsOpen then createButton() end
end)

GS.MenuClosed:Connect(function()
    if button then button:Destroy(); button = nil end
    if credit then credit:Destroy(); credit = nil end
end)

if GS.MenuIsOpen then task.spawn(createButton) end