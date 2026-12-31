--[[
    Roblox Luau CE v0.2.0 (Beta)

    A value scanner for Roblox executors. Searches the Luau heap (tables, upvalues, instances)
    to find where variables are stored, and lets you modify or freeze them.

    https://github.com/Dramorm/roblox-luau-CE
]]

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TextService      = game:GetService("TextService")
local LocalPlayer      = Players.LocalPlayer
local PlayerGui        = LocalPlayer:WaitForChild("PlayerGui")

local function envGet(name)
    for _, g in ipairs({ function() return getfenv()[name] end,
                         function() return getgenv()[name] end,
                         function() return _G[name] end }) do
        local ok, v = pcall(g)
        if ok and v ~= nil then return v end
    end
end
local getgc        = envGet("getgc")
local writefile    = envGet("writefile")
local setclipboard = envGet("setclipboard")

if not getgc then
    local g = Instance.new("ScreenGui"); g.IgnoreGuiInset = true; g.Parent = PlayerGui
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0, 480, 0, 80); l.Position = UDim2.new(0.5, -240, 0.5, -40)
    l.BackgroundColor3 = Color3.fromRGB(30, 30, 30); l.TextColor3 = Color3.fromRGB(255, 100, 100)
    l.Font = Enum.Font.Code; l.TextSize = 14; l.Text = "getgc() unavailable."
    l.Parent = g
    return
end

-- ============================================================
-- SELF TABLE REGISTRY
-- ============================================================

local selfSet = setmetatable({}, {__mode = "k"})
local function markSelf(t)
    if type(t) == "table" then selfSet[t] = true end
    return t
end

-- ============================================================
-- PALETTE
-- ============================================================

local C = markSelf({
    window    = Color3.fromRGB(24, 24, 27),
    group     = Color3.fromRGB(39, 39, 42),
    input     = Color3.fromRGB(18, 18, 20),
    border    = Color3.fromRGB(63, 63, 70),
    text      = Color3.fromRGB(244, 244, 245),
    dim       = Color3.fromRGB(161, 161, 170),
    btn       = Color3.fromRGB(63, 63, 70),
    btnHover  = Color3.fromRGB(82, 82, 91),
    accent    = Color3.fromRGB(59, 130, 246),
    accentHov = Color3.fromRGB(96, 165, 250),
    red       = Color3.fromRGB(239, 68, 68),
    redHov    = Color3.fromRGB(248, 113, 113),
    green     = Color3.fromRGB(34, 197, 94),
    greenHov  = Color3.fromRGB(74, 222, 128),
    rowA      = Color3.fromRGB(39, 39, 42),
    rowB      = Color3.fromRGB(30, 30, 33),
    selected  = Color3.fromRGB(30, 58, 138),
    changedTx = Color3.fromRGB(248, 113, 113),
    changedBg = Color3.fromRGB(69, 10, 10),
    frozen    = Color3.fromRGB(74, 222, 128),
    header    = Color3.fromRGB(30, 30, 33),
})

-- ============================================================
-- TYPES
-- ============================================================

local function parseBool(s)
    s = string.lower(tostring(s))
    if s == "true" or s == "1" then return true end
    if s == "false" or s == "0" then return false end
    return nil
end

local TYPES = markSelf({
    all    = markSelf({ key="all",    label="All",   fmt=function(v) return tostring(v) end }),
    bool   = markSelf({ key="bool",   label="Bool",  fmt=function(v) return tostring(v) end }),
    int    = markSelf({ key="int",    label="Int",   fmt=function(v) return string.format("%d", v) end }),
    float  = markSelf({ key="float",  label="Float", fmt=function(v) return string.format("%.6g", v) end }),
    string = markSelf({ key="string", label="String",fmt=function(v) return v end }),
})
local TYPE_LIST = markSelf({ TYPES.all, TYPES.bool, TYPES.int, TYPES.float, TYPES.string })

local SCOPES = markSelf({
    markSelf({ key="all",       label="All (Slow)" }),
    markSelf({ key="tables",    label="Tables" }),
    markSelf({ key="upvalues",  label="Upvalues" }),
    markSelf({ key="instances", label="Instances" }),
})
local SCOPE_LIST = markSelf({ SCOPES[1], SCOPES[2], SCOPES[3], SCOPES[4] })

local LEVELS = markSelf({
    markSelf({ key="1", label="Lvl 1 (Flat)" }),
    markSelf({ key="2", label="Lvl 2 (Nested)" }),
    markSelf({ key="3", label="Lvl 3 (Deep)" }),
})
local LEVEL_LIST = markSelf({ LEVELS[1], LEVELS[2], LEVELS[3] })

local function typeAccepts(key, v)
    local t = type(v)
    if key == "all" then return t == "number" or t == "string" or t == "boolean" end
    if key == "bool" then return t == "boolean" end
    if key == "int" then return t == "number" and math.floor(v) == v end
    if key == "float" then return t == "number" end
    if key == "string" then return t == "string" end
    return false
end

local MODES = markSelf({
    exact        = markSelf({ key="exact",        label="Exact Value",           needValue=true,  needValue2=false, phase="both" }),
    bigger       = markSelf({ key="bigger",       label="Bigger than...",        needValue=true,  needValue2=false, phase="both",  numericOnly=true }),
    smaller      = markSelf({ key="smaller",      label="Smaller than...",       needValue=true,  needValue2=false, phase="both",  numericOnly=true }),
    between      = markSelf({ key="between",      label="Value between...",      needValue=true,  needValue2=true,  phase="both",  numericOnly=true }),
    unknown      = markSelf({ key="unknown",      label="Unknown initial value", needValue=false, needValue2=false, phase="first" }),
    increased    = markSelf({ key="increased",    label="Increased value",       needValue=false, needValue2=false, phase="next",  numericOnly=true }),
    increased_by = markSelf({ key="increased_by", label="Increased value by...", needValue=true,  needValue2=false, phase="next",  numericOnly=true }),
    decreased    = markSelf({ key="decreased",    label="Decreased value",       needValue=false, needValue2=false, phase="next",  numericOnly=true }),
    decreased_by = markSelf({ key="decreased_by", label="Decreased value by...", needValue=true,  needValue2=false, phase="next",  numericOnly=true }),
    changed      = markSelf({ key="changed",      label="Changed value",         needValue=false, needValue2=false, phase="next" }),
    unchanged    = markSelf({ key="unchanged",    label="Unchanged value",       needValue=false, needValue2=false, phase="next" }),
    same         = markSelf({ key="same",         label="Same value",            needValue=true,  needValue2=false, phase="next" }),
})
local MODE_LIST = markSelf({
    MODES.exact, MODES.bigger, MODES.smaller, MODES.between,
    MODES.unknown, MODES.increased, MODES.increased_by,
    MODES.decreased, MODES.decreased_by, MODES.changed,
    MODES.unchanged, MODES.same,
})

local function matchExact(v, target, valueKey)
    if valueKey == "all" then
        local t = type(v)
        if t == "number" then local n = tonumber(target); return n ~= nil and v == n end
        if t == "string" then return v == target end
        if t == "boolean" then local b = parseBool(target); return b ~= nil and v == b end
        return false
    end
    if valueKey == "bool" then local b = parseBool(target); return b ~= nil and v == b end
    if valueKey == "int" then local n = tonumber(target); return n ~= nil and v == math.floor(n) end
    if valueKey == "float" then
        local n = tonumber(target)
        return n ~= nil and math.abs(v - n) < 1e-6 * math.max(1, math.abs(n))
    end
    if valueKey == "string" then return v == target end
    return false
end

local function matchCriteria(v, modeKey, valueKey, target, target2, last)
    if not typeAccepts(valueKey, v) then return false end
    local M = MODES[modeKey]
    if M.numericOnly and type(v) ~= "number" then return false end

    if modeKey == "exact" or modeKey == "same" then return matchExact(v, target, valueKey) end
    if modeKey == "bigger" then local n = tonumber(target); return n ~= nil and v > n end
    if modeKey == "smaller" then local n = tonumber(target); return n ~= nil and v < n end
    if modeKey == "between" then
        local a, b = tonumber(target), tonumber(target2)
        if not a or not b then return false end
        local lo, hi = math.min(a, b), math.max(a, b)
        return v >= lo and v <= hi
    end
    if modeKey == "unknown" then return true end
    if modeKey == "increased" then return type(last) == "number" and v > last end
    if modeKey == "increased_by" then
        local n = tonumber(target); return n ~= nil and type(last) == "number" and v >= last + n
    end
    if modeKey == "decreased" then return type(last) == "number" and v < last end
    if modeKey == "decreased_by" then
        local n = tonumber(target); return n ~= nil and type(last) == "number" and v <= last - n
    end
    if modeKey == "changed" then return v ~= last end
    if modeKey == "unchanged" then return v == last end
    return false
end

-- ============================================================
-- HANDLES
-- ============================================================

local handleSeq = 0
local function nextId() handleSeq = handleSeq + 1; return handleSeq end

local function cleanAddr(obj)
    local s = tostring(obj)
    return (string.gsub(s, "^table: ", ""))
end

local function makeTableHandle(container, key, path, addr, display)
    return markSelf({ id=nextId(), kind="table", path=path, addr=addr, display=display,
        get=function() return container[key] end,
        set=function(v) container[key] = v end })
end

local function makeUpvalueHandle(fn, idx, name, path, addr, display)
    return markSelf({ id=nextId(), kind="upvalue", path=path, addr=addr, display=display,
        get=function() local ok,_,v = pcall(debug.getupvalue, fn, idx); return ok and v or nil end,
        set=function(v) pcall(debug.setupvalue, fn, idx, v) end })
end

local function makeInstanceHandle(inst, key, isAttr, path, addr, display)
    if isAttr then
        return markSelf({ id=nextId(), kind="attribute", path=path, addr=addr, display=display,
            get=function() return inst:GetAttribute(key) end,
            set=function(v) pcall(function() inst:SetAttribute(key, v) end) end })
    end
    return markSelf({ id=nextId(), kind="property", path=path, addr=addr, display=display,
        get=function() local ok, v = pcall(function() return inst[key] end); return ok and v or nil end,
        set=function(v) pcall(function() inst[key] = v end) end })
end

-- ============================================================
-- SCANNER STATE
-- ============================================================

local Scan = markSelf({
    results = markSelf({}), previous = nil, history = markSelf({}),
    valueKey = "all", modeKey = "exact", levelKey = "1", scopeKey = "all",
    target = nil, target2 = nil, running = false,
})

local cancelRequested = false
local aborted = false

local NUMERIC_PROPS = markSelf({
    "WalkSpeed","JumpPower","JumpHeight","Health","MaxHealth",
    "Transparency","Reflectance","Brightness","Value","FOV",
    "Volume","PlaybackSpeed","Gravity","TimePosition",
    "CameraMaxZoomDistance","CameraMinZoomDistance","FieldOfView",
})

local function formatNum(n)
    if n < 1000 then return tostring(n) end
    if n < 1000000 then return string.format("%.1fK", n / 1000) end
    return string.format("%.1fM", n / 1000000)
end

local function doFirstScan(onProgress)
    aborted = false
    Scan.results = markSelf({})
    local count = 0
    local matches = 0
    local lastYield = os.clock()
    local gcList = getgc(true)
    local maxLevel = tonumber(Scan.levelKey) or 1
    local scope = Scan.scopeKey
    local mode = Scan.modeKey
    local valueKey = Scan.valueKey
    local target = Scan.target
    local target2 = Scan.target2

    local function tick()
        if cancelRequested then
            cancelRequested = false
            aborted = true
            return
        end
        count = count + 1
        if os.clock() - lastYield > 0.1 then
            task.wait()
            lastYield = os.clock()
            if onProgress then onProgress(count, matches) end
        end
    end

    if scope == "all" or scope == "tables" then
        for _, obj in ipairs(gcList) do
            if aborted then break end
            if type(obj) == "table" and not selfSet[obj] then
                local addr = cleanAddr(obj)
                for k, v in pairs(obj) do
                    tick()
                    if aborted then break end
                    if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
                        if matchCriteria(v, mode, valueKey, target, target2, nil) then
                            local ks = tostring(k)
                            local h = makeTableHandle(obj, k, addr .. "." .. ks, addr, "tbl[" .. addr .. "]." .. ks)
                            h.matchedType = type(v); h._last = v; h._display = v; h._changed = false
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    elseif type(v) == "table" and maxLevel >= 2 and not selfSet[v] then
                        for k2, v2 in pairs(v) do
                            tick()
                            if aborted then break end
                            if type(v2) == "number" or type(v2) == "string" or type(v2) == "boolean" then
                                if matchCriteria(v2, mode, valueKey, target, target2, nil) then
                                    local ks1, ks2 = tostring(k), tostring(k2)
                                    local h = makeTableHandle(v, k2, addr .. "." .. ks1 .. "." .. ks2, addr, "tbl[" .. addr .. "]." .. ks1 .. "." .. ks2)
                                    h.matchedType = type(v2); h._last = v2; h._display = v2; h._changed = false
                                    table.insert(Scan.results, h); matches = matches + 1
                                end
                            elseif type(v2) == "table" and maxLevel >= 3 and not selfSet[v2] then
                                for k3, v3 in pairs(v2) do
                                    tick()
                                    if aborted then break end
                                    if type(v3) == "number" or type(v3) == "string" or type(v3) == "boolean" then
                                        if matchCriteria(v3, mode, valueKey, target, target2, nil) then
                                            local ks1, ks2, ks3 = tostring(k), tostring(k2), tostring(k3)
                                            local h = makeTableHandle(v2, k3, addr .. "." .. ks1 .. "." .. ks2 .. "." .. ks3, addr, "tbl[" .. addr .. "]." .. ks1 .. "." .. ks2 .. "." .. ks3)
                                            h.matchedType = type(v3); h._last = v3; h._display = v3; h._changed = false
                                            table.insert(Scan.results, h); matches = matches + 1
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if (scope == "all" or scope == "upvalues") and not aborted then
        for i, obj in ipairs(gcList) do
            if aborted then break end
            if type(obj) == "function" then
                local addr = cleanAddr(obj)
                for idx = 1, 32 do
                    local ok, name, v = pcall(debug.getupvalue, obj, idx)
                    if not ok or not name then break end
                    local tv = type(v)
                    if tv == "number" or tv == "string" or tv == "boolean" then
                        if matchCriteria(v, mode, valueKey, target, target2, nil) then
                            local h = makeUpvalueHandle(obj, idx, name, addr .. "." .. name, addr, "fn[" .. addr .. "]." .. name)
                            h.matchedType = tv; h._last = v; h._display = v; h._changed = false
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    end
                end
            end
            if i % 200 == 0 then tick() end
        end
    end

    if (scope == "all" or scope == "instances") and not aborted then
        local descendants = game:GetDescendants()
        for i, inst in ipairs(descendants) do
            if aborted then break end
            local fullName = "Unknown"
            pcall(function() fullName = inst:GetFullName() end)

            for _, prop in ipairs(NUMERIC_PROPS) do
                local ok, v = pcall(function() return inst[prop] end)
                if ok and v ~= nil then
                    local tv = type(v)
                    if tv == "number" or tv == "string" or tv == "boolean" then
                        if matchCriteria(v, mode, valueKey, target, target2, nil) then
                            local path = fullName .. "." .. prop
                            local h = makeInstanceHandle(inst, prop, false, path, fullName, path)
                            h.matchedType = tv; h._last = v; h._display = v; h._changed = false
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    end
                end
            end
            local okA, attrs = pcall(function() return inst:GetAttributes() end)
            if okA and attrs then
                for name, v in pairs(attrs) do
                    local tv = type(v)
                    if tv == "number" or tv == "string" or tv == "boolean" then
                        if matchCriteria(v, mode, valueKey, target, target2, nil) then
                            local path = fullName .. ":" .. name
                            local h = makeInstanceHandle(inst, name, true, path, fullName, path)
                            h.matchedType = tv; h._last = v; h._display = v; h._changed = false
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    end
                end
            end
            if i % 100 == 0 then tick() end
        end
    end

    Scan.history = markSelf({ #Scan.results })
    return Scan.results, aborted
end

local function doNextScan()
    local survivors = markSelf({})
    local mode = Scan.modeKey
    local valueKey = Scan.valueKey
    local target = Scan.target
    local target2 = Scan.target2
    for _, h in ipairs(Scan.results) do
        local ok, v = pcall(h.get)
        if ok and v ~= nil and matchCriteria(v, mode, valueKey, target, target2, h._last) then
            h._last = v
            h._display = v
            h._changed = false
            table.insert(survivors, h)
        end
    end
    Scan.previous = Scan.results
    Scan.results = survivors
    table.insert(Scan.history, #survivors)
    return survivors
end

-- ============================================================
-- SERIALIZE SCRIPT
-- ============================================================

local function serializeScript(handles)
    local targetLines = {}
    for _, h in ipairs(handles) do
        local ok, v = pcall(h.get)
        local luaType = ok and type(v) or "nil"
        local valStr = ok and tostring(v) or "nil"
        local k = h.kind
        local comment
        if k == "table" or k == "upvalue" then
            local addrShort = h.addr and string.sub(h.addr, 1, 10) or "?"
            comment = string.format(" -- %s | %s | val=%s | %s", k, luaType, valStr, addrShort)
        else
            comment = string.format(" -- %s | %s | val=%s", k, luaType, valStr)
        end

        if k == "table" then
            local parts = {}
            for p in string.gmatch(h.path, "([^%.]+)") do parts[#parts+1] = p end
            table.remove(parts, 1)
            targetLines[#targetLines+1] = string.format('  {"t",{%s}},%s', '"' .. table.concat(parts, '","') .. '"', comment)
        elseif k == "upvalue" then
            local parts = {}
            for p in string.gmatch(h.path, "([^%.]+)") do parts[#parts+1] = p end
            table.remove(parts, 1)
            targetLines[#targetLines+1] = string.format('  {"u",{"%s"}},%s', parts[1], comment)
        elseif k == "property" then
            local parts = {}
            for p in string.gmatch(h.path, "([^%.]+)") do parts[#parts+1] = p end
            local prop = table.remove(parts)
            targetLines[#targetLines+1] = string.format('  {"i",{%s},"%s"},%s', '"' .. table.concat(parts, '","') .. '"', prop, comment)
        elseif k == "attribute" then
            local ci = string.find(h.path, ":", 1, true)
            if ci then
                local ip = string.sub(h.path, 1, ci - 1)
                local an = string.sub(h.path, ci + 1)
                local parts = {}
                for p in string.gmatch(ip, "([^%.]+)") do parts[#parts+1] = p end
                targetLines[#targetLines+1] = string.format('  {"a",{%s},"%s"},%s', '"' .. table.concat(parts, '","') .. '"', an, comment)
            end
        end
    end

    local lines = {
        "local T = {",
        table.concat(targetLines, "\n"),
        "}",
        "local G = getgc(true)",
        "for _, t in ipairs(T) do",
        "  local k, v = t[1], t[2]",
        '  if k == "t" then',
        '    for _, o in ipairs(G) do if type(o) == "table" then',
        "      local c, p, l, ok = o, nil, nil, true",
        '      for _, kk in ipairs(v) do if type(c) ~= "table" then ok = false break end p, l = c, kk c = c[kk] if not c then local n = tonumber(kk) if n then c = p[n] l = n end end end',
        '      if ok and c then local x = p[l] print(table.concat(v, ".").." = "..tostring(x).." ("..typeof(x)..")") break end',
        "    end end",
        '  elseif k == "u" then',
        '    for _, o in ipairs(G) do if type(o) == "function" then',
        "      for i = 1, 32 do local ok, n = pcall(debug.getupvalue, o, i) if not ok or not n then break end",
        '        if n == v[1] then local _,_,x = pcall(debug.getupvalue, o, i) print(n.." = "..tostring(x).." ("..typeof(x)..")") break end',
        "      end",
        "    end end",
        '  elseif k == "i" then',
        "    local c = game for _, p in ipairs(v) do c = c and c:FindFirstChild(p) end",
        '    if c then local ok, x = pcall(function() return c[t[3]] end) if ok then print(table.concat(v, ".").."."..t[3].." = "..tostring(x).." ("..typeof(x)..")") end end',
        "  else",
        "    local c = game for _, p in ipairs(v) do c = c and c:FindFirstChild(p) end",
        '    if c then local x = c:GetAttribute(t[3]) print(table.concat(v, ".")..":"..t[3].." = "..tostring(x).." ("..typeof(x)..")") end',
        "  end",
        "end",
    }
    return table.concat(lines, "\n")
end

-- ============================================================
-- UI HELPERS
-- ============================================================

local function make(class, props, children)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do inst[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = inst end
    return inst
end

local function corner(p, r) return make("UICorner", { CornerRadius = UDim.new(0, r or 4), Parent = p }) end
local function stroke(p, c, t) return make("UIStroke", { Color = c or C.border, Thickness = t or 1, Parent = p }) end

local function label(text, size, pos, parent, opts)
    opts = opts or {}
    return make("TextLabel", {
        Text = text, Size = size, Position = pos, BackgroundTransparency = 1,
        TextColor3 = opts.color or C.text, Font = Enum.Font.Code, TextSize = opts.size or 13,
        TextXAlignment = opts.align or Enum.TextXAlignment.Left,
        TextTruncate = opts.truncate or Enum.TextTruncate.None,
        Parent = parent,
    })
end

local function button(text, size, pos, parent, color, onClick)
    local base = color or C.btn
    local b = make("TextButton", {
        Text = text, Size = size, Position = pos, BackgroundColor3 = base,
        TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 13,
        BorderSizePixel = 0, AutoButtonColor = false, Parent = parent,
    })
    corner(b, 3); stroke(b, C.border, 1)
    b.MouseEnter:Connect(function()
        if base == C.accent then b.BackgroundColor3 = C.accentHov
        elseif base == C.red then b.BackgroundColor3 = C.redHov
        elseif base == C.green then b.BackgroundColor3 = C.greenHov
        else b.BackgroundColor3 = C.btnHover end
    end)
    b.MouseLeave:Connect(function() b.BackgroundColor3 = base end)
    if onClick then b.MouseButton1Click:Connect(onClick) end
    return b
end

local function inputBox(placeholder, size, pos, parent)
    local tb = make("TextBox", {
        Text = "", Size = size, Position = pos, BackgroundColor3 = C.input,
        TextColor3 = C.text, PlaceholderColor3 = C.dim, PlaceholderText = placeholder or "",
        Font = Enum.Font.Code, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false, BorderSizePixel = 0, Parent = parent,
    })
    corner(tb, 3); stroke(tb, C.border, 1)
    make("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = tb })
    return tb
end

local function makeDropdown(parent, options, defaultKey, onChange, width)
    local height = 24
    local currentKey = defaultKey
    local optionMap = {}
    for _, o in ipairs(options) do optionMap[o.key] = o end

    local frame = make("TextButton", {
        Size = UDim2.new(0, width, 0, height), BackgroundColor3 = C.input,
        Text = "", AutoButtonColor = false, BorderSizePixel = 0, Parent = parent,
    })
    corner(frame, 3); stroke(frame, C.border, 1)

    local lbl = make("TextLabel", {
        Size = UDim2.new(1, -26, 1, 0), Position = UDim2.new(0, 6, 0, 0),
        BackgroundTransparency = 1, Text = optionMap[currentKey].label,
        TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.text,
        Font = Enum.Font.Code, TextSize = 13, Parent = frame,
    })
    make("TextLabel", {
        Size = UDim2.new(0, 20, 1, 0), Position = UDim2.new(1, -22, 0, 0),
        BackgroundTransparency = 1, Text = "v", TextColor3 = C.dim,
        Font = Enum.Font.Code, TextSize = 11, Parent = frame,
    })

    local popup = nil
    local function close() if popup then popup:Destroy(); popup = nil end end
    local function open()
        close()
        popup = make("Frame", {
            Size = UDim2.new(0, width, 0, height * #options), Position = UDim2.new(0, 0, 1, 2),
            BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 300, Parent = frame,
        })
        corner(popup, 3); stroke(popup, C.border, 1)
        for i, o in ipairs(options) do
            local item = make("TextButton", {
                Size = UDim2.new(1, 0, 0, height), Position = UDim2.new(0, 0, 0, (i-1)*height),
                BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
                ZIndex = 301, Parent = popup,
            })
            make("TextLabel", {
                Size = UDim2.new(1, -8, 1, 0), Position = UDim2.new(0, 6, 0, 0),
                BackgroundTransparency = 1, Text = o.label, TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 13, ZIndex = 302, Parent = item,
            })
            item.MouseEnter:Connect(function() item.BackgroundTransparency = 0.85 end)
            item.MouseLeave:Connect(function() item.BackgroundTransparency = 1 end)
            item.MouseButton1Click:Connect(function()
                currentKey = o.key; lbl.Text = o.label; close()
                if onChange then onChange(o.key) end
            end)
        end
    end
    frame.MouseButton1Click:Connect(function() if popup then close() else open() end end)
    return { frame = frame, get = function() return currentKey end, set = function(k) currentKey = k; lbl.Text = optionMap[k].label end }
end

local function makeGroupBox(parent, title, size, pos)
    local g = make("Frame", { Size = size, Position = pos, BackgroundColor3 = C.group, BorderSizePixel = 0, Parent = parent })
    corner(g, 6); stroke(g, C.border, 1)
    make("TextLabel", {
        Size = UDim2.new(0, #title * 8 + 16, 0, 16), Position = UDim2.new(0, 10, 0, -8),
        BackgroundColor3 = C.group, Text = "  " .. title .. "  ", TextColor3 = C.dim,
        Font = Enum.Font.Code, TextSize = 11, BorderSizePixel = 0, Parent = g,
    })
    return g
end

-- ============================================================
-- ROOT UI
-- ============================================================

local gui = make("ScreenGui", { Name = "LuauCE", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999, Parent = PlayerGui })

local root = make("Frame", {
    Size = UDim2.new(0, 900, 0, 700),
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    BackgroundColor3 = C.window, BorderSizePixel = 0, Parent = gui,
})
corner(root, 8); stroke(root, C.border, 1)

local uiScale = make("UIScale", { Scale = 1, Parent = root })

local function updateUIScale()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    if vp.X == 0 or vp.Y == 0 then return end
    local s = math.min(vp.X / 900, vp.Y / 700, 1)
    uiScale.Scale = math.max(s, 0.4)
end

task.spawn(function()
    if not workspace.CurrentCamera then
        workspace:GetPropertyChangedSignal("CurrentCamera"):Wait()
    end
    updateUIScale()
    workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateUIScale)
end)

local titleBar = make("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = C.group, BorderSizePixel = 0, Parent = root })
corner(titleBar, 8)
make("Frame", { Size = UDim2.new(1, 0, 0, 8), Position = UDim2.new(0, 0, 1, -8), BackgroundColor3 = C.group, BorderSizePixel = 0, Parent = titleBar })

label(" Roblox Luau CE v0.2.0 (Beta)", UDim2.new(1, -300, 1, 0), UDim2.new(0, 10, 0, 0), titleBar, { size = 13, color = C.text })

local urlBtn = make("TextButton", {
    Size = UDim2.new(0, 260, 1, 0), Position = UDim2.new(1, -300, 0, 0),
    BackgroundTransparency = 1, Text = "love from github.com/Dramorm/roblox-luau-CE",
    TextColor3 = C.dim, Font = Enum.Font.Code, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Right, Parent = titleBar,
})
urlBtn.MouseEnter:Connect(function() urlBtn.TextColor3 = C.text end)
urlBtn.MouseLeave:Connect(function() urlBtn.TextColor3 = C.dim end)
urlBtn.MouseButton1Click:Connect(function()
    if setclipboard then
        setclipboard("https://github.com/Dramorm/roblox-luau-CE")
        log("Copied GitHub link to clipboard!", C.green)
    end
end)

local closeBtn = make("TextButton", {
    Text = "X", Size = UDim2.new(0, 26, 0, 20), Position = UDim2.new(1, -32, 0, 6),
    BackgroundColor3 = C.btn, TextColor3 = C.text, Font = Enum.Font.Code,
    TextSize = 13, BorderSizePixel = 0, AutoButtonColor = false, Parent = titleBar,
})
corner(closeBtn, 4); stroke(closeBtn, C.border, 1)

local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; dragStart = i.Position; startPos = root.Position end
end)
UserInputService.InputChanged:Connect(function(i)
    if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
        local d = i.Position - dragStart
        root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)

-- ============================================================
-- SCAN PANEL
-- ============================================================

local scanBox = makeGroupBox(root, "Scan Controls", UDim2.new(1, -20, 0, 150), UDim2.new(0, 10, 0, 42))

label("Scan Type:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 10, 0, 10), scanBox)
local modeDropdown = makeDropdown(scanBox, MODE_LIST, "exact", function(k)
    local m = MODES[k]
    valueBox.Visible = m.needValue ~= false
    valueBox2.Visible = m.needValue2 or false
    andLbl.Visible = m.needValue2 or false
end, 130)
modeDropdown.frame.Position = UDim2.new(0, 10, 0, 30)

label("Value Type:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 150, 0, 10), scanBox)
local typeDropdown = makeDropdown(scanBox, TYPE_LIST, "all", function(k) Scan.valueKey = k end, 120)
typeDropdown.frame.Position = UDim2.new(0, 150, 0, 30)

label("Scope:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 280, 0, 10), scanBox)
local scopeDropdown = makeDropdown(scanBox, SCOPE_LIST, "all", function(k)
    Scan.scopeKey = k
end, 120)
scopeDropdown.frame.Position = UDim2.new(0, 280, 0, 30)

label("Depth:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 410, 0, 10), scanBox)
local levelDropdown = makeDropdown(scanBox, LEVEL_LIST, "1", function(k)
    Scan.levelKey = k
    if k == "3" then log("WARNING: Level 3 is very slow on large games.", C.red) end
end, 120)
levelDropdown.frame.Position = UDim2.new(0, 410, 0, 30)

label("Value:", UDim2.new(0, 60, 0, 20), UDim2.new(0, 10, 0, 68), scanBox)
local valueBox = inputBox("value...", UDim2.new(0, 200, 0, 24), UDim2.new(0, 10, 0, 88), scanBox)

local andLbl = label("and", UDim2.new(0, 30, 0, 24), UDim2.new(0, 218, 0, 88), scanBox)
andLbl.Visible = false

local valueBox2 = inputBox("max...", UDim2.new(0, 120, 0, 24), UDim2.new(0, 250, 0, 88), scanBox)
valueBox2.Visible = false

local firstScanBtn = button("First Scan", UDim2.new(0, 120, 0, 28), UDim2.new(1, -270, 0, 30), scanBox, C.green)
local nextScanBtn  = button("Next Scan",  UDim2.new(0, 120, 0, 28), UDim2.new(1, -270, 0, 64), scanBox, C.green)
local undoBtn      = button("Undo Scan", UDim2.new(0, 120, 0, 28), UDim2.new(1, -140, 0, 30), scanBox, C.btn)
local newScanBtn   = button("New Scan",  UDim2.new(0, 120, 0, 28), UDim2.new(1, -140, 0, 64), scanBox, C.red)

-- Clean transparent scanning text + bouncing bar + grey lag note
local scanStatusFrame = make("Frame", {
    Size = UDim2.new(0, 360, 0, 50), Position = UDim2.new(0, 240, 0, 68),
    BackgroundTransparency = 1, BorderSizePixel = 0, Parent = scanBox,
})

local scanTextLbl = make("TextLabel", {
    Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0, 0),
    BackgroundTransparency = 1, Text = "",
    TextColor3 = C.accent, Font = Enum.Font.Code, TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Center, Parent = scanStatusFrame,
})

local scanBarTrack = make("Frame", {
    Size = UDim2.new(0, 260, 0, 4), Position = UDim2.new(0.5, -130, 0, 22),
    BackgroundColor3 = C.border, BorderSizePixel = 0,
    BackgroundTransparency = 1, Visible = false, Parent = scanStatusFrame,
})
corner(scanBarTrack, 2)

local scanBarFill = make("Frame", {
    Size = UDim2.new(0, 52, 1, 0), Position = UDim2.new(0, 0, 0, 0),
    BackgroundColor3 = C.accent, BorderSizePixel = 0, Parent = scanBarTrack,
})
corner(scanBarFill, 2)

local scanLagLbl = make("TextLabel", {
    Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 32),
    BackgroundTransparency = 1, Text = "you might lag",
    TextColor3 = Color3.fromRGB(125, 125, 135), Font = Enum.Font.Code, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Center, Visible = false, Parent = scanStatusFrame,
})

task.spawn(function()
    while gui.Parent do
        if Scan.running then
            local dots = (math.floor(os.clock() * 3) % 3) + 1
            scanTextLbl.Text = "scanning" .. string.rep(".", dots)
            scanTextLbl.TextColor3 = C.accent
            scanBarTrack.Visible = true
            scanBarTrack.BackgroundTransparency = 0
            scanBarFill.Visible = true
            scanLagLbl.Visible = true
            -- Ping-pong / bounce back animation
            local cycle = (os.clock() * 1.4) % 2
            local t = cycle > 1 and (2 - cycle) or cycle
            local px = math.floor(t * (260 - 52))
            scanBarFill.Position = UDim2.new(0, px, 0, 0)
        else
            scanTextLbl.Text = ""
            scanBarTrack.Visible = false
            scanBarFill.Visible = false
            scanLagLbl.Visible = false
        end
        task.wait(0.03)
    end
end)

local foundLbl   = label("Found: 0", UDim2.new(0, 150, 0, 20), UDim2.new(0, 10, 0, 120), scanBox)
local historyLbl = label("History: —", UDim2.new(0, 380, 0, 20), UDim2.new(0, 180, 0, 120), scanBox, { color = C.dim, size = 12 })
local statusLbl  = label("ready", UDim2.new(0, 240, 0, 20), UDim2.new(1, -250, 0, 120), scanBox, { color = C.dim, size = 12, align = Enum.TextXAlignment.Right })

-- ============================================================
-- CHEAT TABLE
-- ============================================================

local tableBox = makeGroupBox(root, "Cheat Table", UDim2.new(1, -20, 0, 340), UDim2.new(0, 10, 0, 202))

local filterBox = inputBox("filter (description, value)...", UDim2.new(0, 300, 0, 22), UDim2.new(0, 10, 0, 6), tableBox)
filterBox.ZIndex = 5
make("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = filterBox })

local filterCountLbl = label("", UDim2.new(0, 200, 0, 22), UDim2.new(0, 320, 0, 6), tableBox, { color = C.dim, size = 11 })

local COLS = {
    { name = "Active",      width = 50,  align = Enum.TextXAlignment.Center, sortKey = nil },
    { name = "Description", width = 580, align = Enum.TextXAlignment.Left,   sortKey = "display" },
    { name = "Type",        width = 55,  align = Enum.TextXAlignment.Center, sortKey = "matchedType" },
    { name = "Value",       width = 140, align = Enum.TextXAlignment.Right,  sortKey = "value" },
}

local function computeColumnX()
    local pos, x = {}, 8
    for i, c in ipairs(COLS) do
        pos[i] = { x = x, w = c.width }
        x = x + c.width + 2
    end
    return pos
end
local COLX = computeColumnX()

local header = make("Frame", {
    Size = UDim2.new(1, -20, 0, 24), Position = UDim2.new(0, 10, 0, 34),
    BackgroundTransparency = 1, BorderSizePixel = 0, Parent = tableBox,
})

local sortState = { column = nil, dir = 0 }
local headerCells = markSelf({})

local function sizeHeaderButton(btn, text, align, columnX, columnWidth)
    local tw = TextService:GetTextSize(text, 12, Enum.Font.Code, Vector2.new(10000, 100)).X
    local btnWidth = tw + 12
    local posX
    if align == Enum.TextXAlignment.Center then
        posX = columnX + (columnWidth - btnWidth) / 2
    elseif align == Enum.TextXAlignment.Right then
        posX = columnX + (columnWidth - btnWidth)
    else
        posX = columnX
    end
    btn.Size = UDim2.new(0, btnWidth, 0, 24)
    btn.Position = UDim2.new(0, posX, 0, 0)
end

local function refreshAllHeaders()
    for _, info in ipairs(headerCells) do
        local sortKey = info.sortKey
        local state = (sortState.column == sortKey) and sortState.dir or nil

        local text
        if state == 0 then text = info.baseName .. " ▲"
        elseif state == 1 then text = info.baseName .. " ▼"
        else text = info.baseName end

        info.btn.Text = text
        info.btn.TextColor3 = state and C.accent or C.text

        sizeHeaderButton(info.btn, text, info.align, info.columnX, info.columnWidth)
    end
end

for i, c in ipairs(COLS) do
    local sortable = c.sortKey ~= nil
    local btn = make("TextButton", {
        Size = UDim2.new(0, COLX[i].w, 0, 24), Position = UDim2.new(0, COLX[i].x, 0, 0),
        BackgroundTransparency = 1, Text = c.name, TextColor3 = C.text,
        Font = Enum.Font.Code, TextSize = 12,
        TextXAlignment = c.align or Enum.TextXAlignment.Left,
        AutoButtonColor = false, Parent = header,
    })

    if sortable then
        btn.MouseEnter:Connect(function() btn.TextColor3 = C.accent end)
        btn.MouseLeave:Connect(function()
            if sortState.column ~= c.sortKey then btn.TextColor3 = C.text end
        end)
        btn.MouseButton1Click:Connect(function()
            if sortState.column == c.sortKey then
                if sortState.dir == 0 then
                    sortState.dir = 1
                else
                    sortState.column = nil
                    sortState.dir = 0
                end
            else
                sortState.column = c.sortKey
                sortState.dir = 0
            end
            refreshAllHeaders()
            renderRowsFull()
        end)
        table.insert(headerCells, {
            btn = btn, sortKey = c.sortKey, baseName = c.name,
            align = c.align or Enum.TextXAlignment.Left,
            columnX = COLX[i].x, columnWidth = COLX[i].w,
        })
    end
end

local rowsScroll = make("ScrollingFrame", {
    Size = UDim2.new(1, -20, 1, -60), Position = UDim2.new(0, 10, 0, 58),
    BackgroundColor3 = C.rowB, BorderSizePixel = 0, ScrollBarThickness = 8,
    CanvasSize = UDim2.new(0, 0, 0, 0), Parent = tableBox,
})
corner(rowsScroll, 4)
local listLayout = make("UIListLayout", { Parent = rowsScroll, SortOrder = Enum.SortOrder.LayoutOrder })
make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = rowsScroll })

-- ============================================================
-- CONSOLE
-- ============================================================

local consoleBox = makeGroupBox(root, "Console Output", UDim2.new(1, -20, 0, 100), UDim2.new(0, 10, 0, 552))

local consoleScroll = make("ScrollingFrame", {
    Size = UDim2.new(1, -8, 1, -10), Position = UDim2.new(0, 4, 0, 4),
    BackgroundColor3 = C.input, BorderSizePixel = 0, ScrollBarThickness = 8,
    CanvasSize = UDim2.new(0, 0, 0, 0), Parent = consoleBox,
})
corner(consoleScroll, 4)

local consoleLines = markSelf({})
local function log(text, color)
    local l = label(text, UDim2.new(1, -8, 0, 16), UDim2.new(0, 4, 0, #consoleLines * 16),
        consoleScroll, { color = color or C.text, size = 12 })
    table.insert(consoleLines, l)
    if #consoleLines > 60 then
        local first = table.remove(consoleLines, 1)
        first:Destroy()
        for i, ln in ipairs(consoleLines) do
            ln.Position = UDim2.new(0, 4, 0, (i-1) * 16)
        end
    end
    consoleScroll.CanvasSize = UDim2.new(0, 0, 0, #consoleLines * 16 + 8)
    consoleScroll.CanvasPosition = Vector2.new(0, #consoleLines * 16)
end

-- ============================================================
-- FOOTER
-- ============================================================

local footer = make("Frame", {
    Size = UDim2.new(1, -20, 0, 34), Position = UDim2.new(0, 10, 1, -40),
    BackgroundColor3 = C.window, BorderSizePixel = 0, Parent = root,
})
make("UIListLayout", { Parent = footer, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center })

local printBtn      = button("Print",       UDim2.new(0, 60, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local editBtn       = button("Edit",        UDim2.new(0, 60, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local copyBtn       = button("Copy",        UDim2.new(0, 60, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local copyScriptBtn = button("Copy Script", UDim2.new(0, 95, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local freezeBtn     = button("Freeze",      UDim2.new(0, 70, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.green)
local deleteBtn     = button("Delete",      UDim2.new(0, 60, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.red)
local saveBtn       = button("Save",        UDim2.new(0, 60, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local clearBtn      = button("Clear",       UDim2.new(0, 60, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local selectedLbl   = label("Selected: —",  UDim2.new(0, 250, 0, 24), UDim2.new(0, 0, 0, 0), footer, { size = 13 })

-- ============================================================
-- STATE
-- ============================================================

local RENDER_CAP = 500
local selectedHandle = nil
local selectedSet = markSelf({})
local lastSelectedIdx = nil
local frozenSet = markSelf({})
local filterText = ""
local renderedRows = markSelf({})
local orderedHandles = markSelf({})
local lastFilterTime = 0

-- ============================================================
-- RENDERING
-- ============================================================

local function computeFilteredSorted()
    local src = Scan.results
    local ft = filterText

    local filtered = {}
    if ft == "" then
        filtered = src
    else
        local lo = string.lower(ft)
        local T = TYPES[Scan.valueKey]
        for _, h in ipairs(src) do
            local ok, v = pcall(h.get)
            local vs = ok and T.fmt(v) or ""
            if string.find(string.lower(h.display), lo, 1, true)
               or string.find(string.lower(h.path), lo, 1, true)
               or string.find(string.lower(vs), lo, 1, true) then
                table.insert(filtered, h)
            end
        end
    end

    if sortState.column then
        local sc = sortState.column
        local desc = sortState.dir == 1
        local copy = {}
        for i, h in ipairs(filtered) do copy[i] = { i = i, h = h } end
        table.sort(copy, function(a, b)
            local va, vb
            if sc == "value" then
                local oka, xa = pcall(a.h.get); local okb, xb = pcall(b.h.get)
                va = oka and xa or 0; vb = okb and xb or 0
            elseif sc == "display" then
                va = a.h.display; vb = b.h.display
            elseif sc == "matchedType" then
                va = a.h.matchedType or ""; vb = b.h.matchedType or ""
            end
            local cmp
            if type(va) == "number" and type(vb) == "number" then cmp = va < vb
            else cmp = tostring(va) < tostring(vb) end
            if desc then cmp = not cmp end
            if va == vb then return a.i < b.i end
            return cmp
        end)
        local out = {}
        for i, e in ipairs(copy) do out[i] = e.h end
        filtered = out
    end

    return filtered
end

local function buildRow(h, index)
    local ok, current = pcall(h.get)
    local bgColor = (index % 2 == 0) and C.rowB or C.rowA
    if selectedSet[h] then bgColor = C.selected end
    if h._changed and not selectedSet[h] then bgColor = C.changedBg end

    local row = make("Frame", {
        Size = UDim2.new(1, -8, 0, 22), BackgroundColor3 = bgColor,
        BorderSizePixel = 0, Parent = rowsScroll, LayoutOrder = index,
    })
    corner(row, 4)

    local activeBtn = make("TextButton", {
        Size = UDim2.new(0, 20, 0, 20),
        Position = UDim2.new(0, COLX[1].x + (COLX[1].w - 20) / 2, 0, 1),
        BackgroundColor3 = C.input, Text = frozenSet[h] and "F" or "",
        TextColor3 = C.frozen, Font = Enum.Font.Code, TextSize = 12,
        BorderSizePixel = 0, AutoButtonColor = false, Parent = row,
    })
    corner(activeBtn, 3); stroke(activeBtn, C.border, 1)
    activeBtn.MouseButton1Click:Connect(function()
        toggleFreeze(h)
    end)

    label(h.display, UDim2.new(0, COLX[2].w - 8, 0, 22), UDim2.new(0, COLX[2].x, 0, 0), row,
        { color = C.text, size = 12, truncate = Enum.TextTruncate.AtEnd })
    label(h.matchedType or "?", UDim2.new(0, COLX[3].w, 0, 22), UDim2.new(0, COLX[3].x, 0, 0), row,
        { color = C.dim, size = 11, align = Enum.TextXAlignment.Center })

    local valueStr = ok and TYPES[Scan.valueKey].fmt(current) or "—"
    local valColor = h._changed and C.changedTx or C.text
    local valueLbl = label(valueStr, UDim2.new(0, COLX[4].w - 8, 0, 22), UDim2.new(0, COLX[4].x, 0, 0), row,
        { color = valColor, size = 12, align = Enum.TextXAlignment.Right, truncate = Enum.TextTruncate.AtEnd })

    local click = make("TextButton", {
        Size = UDim2.new(1, -52, 1, 0), Position = UDim2.new(0, 52, 0, 0),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = row,
    })
    click.MouseButton1Click:Connect(function()
        local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
        local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
        if ctrl then
            toggleSelection(h)
        elseif shift and lastSelectedIdx then
            selectRange(lastSelectedIdx, index)
        else
            selectOnly(h, index)
        end
    end)
    click.MouseButton2Click:Connect(function()
        selectOnly(h, index)
        local m = UserInputService:GetMouseLocation()
        local sw = gui.AbsoluteSize.X
        local sh = gui.AbsoluteSize.Y
        local menuW, menuH = 170, 230
        local x = math.clamp(m.X, 0, math.max(0, sw - menuW))
        local y = math.clamp(m.Y, 0, math.max(0, sh - menuH))
        showContextMenu(h, Vector2.new(x, y))
    end)

    return {
        row = row, valueLbl = valueLbl, activeBtn = activeBtn,
        normalBg = (index % 2 == 0) and C.rowB or C.rowA,
        handle = h, index = index,
    }
end

local function clearAllRows()
    for _, r in pairs(renderedRows) do r.row:Destroy() end
    renderedRows = markSelf({})
    orderedHandles = markSelf({})
end

renderRowsFull = function()
    clearAllRows()
    local list = computeFilteredSorted()
    local limit = math.min(#list, RENDER_CAP)
    for i = 1, limit do
        local h = list[i]
        local data = buildRow(h, i)
        renderedRows[h] = data
        orderedHandles[i] = h
    end
    rowsScroll.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8)
    foundLbl.Text = string.format("Found: %s", formatNum(#Scan.results))
    if filterText ~= "" then
        filterCountLbl.Text = string.format("%d shown after filter", limit)
    else
        filterCountLbl.Text = ""
    end
    if #Scan.results > RENDER_CAP then
        statusLbl.Text = string.format("showing %d of %s", RENDER_CAP, formatNum(#Scan.results))
    end
end

local renderRows = renderRowsFull

local function appendRow(h, index)
    if renderedRows[h] then return end
    local data = buildRow(h, index)
    renderedRows[h] = data
    orderedHandles[index] = h
    rowsScroll.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8)
end

local function refreshRowFreeze(h)
    local r = renderedRows[h]
    if not r then return end
    r.activeBtn.Text = frozenSet[h] and "F" or ""
    if frozenSet[h] then
        r.valueLbl.TextColor3 = C.frozen
    end
end

local function refreshRowSelect(h)
    local r = renderedRows[h]
    if not r then return end
    if selectedSet[h] then
        r.row.BackgroundColor3 = C.selected
    elseif h._changed then
        r.row.BackgroundColor3 = C.changedBg
    else
        r.row.BackgroundColor3 = r.normalBg
    end
end

local function updateSelectedDisplay()
    if not selectedHandle then selectedLbl.Text = "Selected: —"; return end
    local ok, v = pcall(selectedHandle.get)
    local T = TYPES[Scan.valueKey]
    local countSuffix = ""
    local n = 0
    for _ in pairs(selectedSet) do n = n + 1 end
    if n > 1 then countSuffix = string.format(" (+%d more)", n - 1) end
    selectedLbl.Text = "Selected: " .. (ok and T.fmt(v) or "—") .. countSuffix
end

function selectOnly(h, idx)
    for h2 in pairs(selectedSet) do
        selectedSet[h2] = nil
        refreshRowSelect(h2)
    end
    selectedSet[h] = true
    selectedHandle = h
    lastSelectedIdx = idx
    refreshRowSelect(h)
    updateSelectedDisplay()
end

function toggleSelection(h)
    if selectedSet[h] then
        selectedSet[h] = nil
    else
        selectedSet[h] = true
    end
    if not selectedHandle then selectedHandle = h end
    refreshRowSelect(h)
    updateSelectedDisplay()
end

function selectRange(fromIdx, toIdx)
    for h2 in pairs(selectedSet) do
        selectedSet[h2] = nil
        refreshRowSelect(h2)
    end
    local lo = math.min(fromIdx, toIdx)
    local hi = math.max(fromIdx, toIdx)
    for i = lo, hi do
        local h = orderedHandles[i]
        if h then
            selectedSet[h] = true
            refreshRowSelect(h)
        end
    end
    selectedHandle = orderedHandles[toIdx] or selectedHandle
    updateSelectedDisplay()
end

local function getSelectionList()
    local out = {}
    for h in pairs(selectedSet) do table.insert(out, h) end
    return out
end

-- ============================================================
-- ACTIONS
-- ============================================================

function doPrint(target)
    local list
    if target then list = { target } else list = getSelectionList() end
    if #list == 0 then return end
    for _, h in ipairs(list) do
        local ok, v = pcall(h.get)
        if ok then
            local msg = string.format("%s = %s (%s)", h.display, TYPES[Scan.valueKey].fmt(v), Scan.valueKey)
            log(msg, C.text)
            print(msg)
        end
    end
end

function doCopy(target)
    local list
    if target then list = { target } else list = getSelectionList() end
    if #list == 0 then return end
    local parts = {}
    for i, h in ipairs(list) do
        local ok, v = pcall(h.get)
        local valStr = ok and tostring(v) or "nil"
        local luaType = ok and typeof(v) or "nil"
        local rawType = ok and type(v) or "nil"
        table.insert(parts, string.format(
            "[%d] %s\n    address: %s\n    kind: %s | type: %s (%s)\n    value: %s",
            i, h.display, h.addr or "?", h.kind, rawType, luaType, valStr
        ))
    end
    local combined = table.concat(parts, "\n")
    if setclipboard then
        setclipboard(combined)
        log(string.format("Copied %d entr%s to clipboard", #list, #list == 1 and "y" or "ies"), C.green)
    else
        log("setclipboard not available.", C.red)
    end
end

function doCopyScript(target)
    local list
    if target then list = { target } else list = getSelectionList() end
    if #list == 0 then
        log("Nothing selected for Copy Script.", C.red)
        return
    end
    local script = serializeScript(list)
    if setclipboard then
        setclipboard(script)
        log(string.format("Copied script (%d value%s).", #list, #list == 1 and "" or "s"), C.green)
    else
        log("setclipboard not available.", C.red)
    end
end

function toggleFreeze(target)
    local list
    if target then list = { target } else list = getSelectionList() end
    if #list == 0 then return end
    local anyUnfrozen = false
    for _, h in ipairs(list) do
        if not frozenSet[h] then anyUnfrozen = true; break end
    end
    for _, h in ipairs(list) do
        if anyUnfrozen then
            local ok, v = pcall(h.get)
            if ok then frozenSet[h] = v end
        else
            frozenSet[h] = nil
        end
        refreshRowFreeze(h)
    end
    log(anyUnfrozen and string.format("Froze %d value%s", #list, #list == 1 and "" or "s")
                    or string.format("Unfroze %d value%s", #list, #list == 1 and "" or "s"),
        anyUnfrozen and C.frozen or C.dim)
end

function doDelete(target)
    local list
    if target then list = { target } else list = getSelectionList() end
    if #list == 0 then return end
    local set = {}
    for _, h in ipairs(list) do set[h] = true end
    for i = #Scan.results, 1, -1 do
        if set[Scan.results[i]] then table.remove(Scan.results, i) end
    end
    for _, h in ipairs(list) do
        local r = renderedRows[h]
        if r then r.row:Destroy(); renderedRows[h] = nil end
        frozenSet[h] = nil
        selectedSet[h] = nil
    end
    if selectedHandle and set[selectedHandle] then selectedHandle = nil end
    renderRowsFull()
end

-- ============================================================
-- EDIT / CONTEXT / DIALOGS
-- ============================================================

local editPopup = nil
local overlay = nil

local function closePopup()
    if editPopup then editPopup:Destroy(); editPopup = nil end
    if overlay then overlay:Destroy(); overlay = nil end
end

local function createOverlay()
    if overlay then overlay:Destroy() end
    overlay = make("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "",
        ZIndex = 490, Parent = gui,
    })
    overlay.MouseButton1Click:Connect(closePopup)
    overlay.MouseButton2Click:Connect(closePopup)
end

local function showEditDialog(h)
    closePopup(); createOverlay()
    local ok, v = pcall(h.get)
    if not ok then return end

    local popup = make("Frame", {
        Size = UDim2.new(0, 400, 0, 120), Position = UDim2.new(0.5, -200, 0.5, -60),
        BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 500, Parent = gui,
    })
    corner(popup, 6); stroke(popup, C.border, 1); editPopup = popup

    label("Edit Value — " .. tostring(h.display), UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 0, 8), popup).ZIndex = 501
    local tb = inputBox(tostring(v), UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 36), popup)
    tb.Text = tostring(v); tb.ZIndex = 501; tb:CaptureFocus()

    local setB    = button("Set",    UDim2.new(0, 90, 0, 26), UDim2.new(0, 8,   0, 74), popup, C.green); setB.ZIndex = 501
    local cancelB = button("Cancel", UDim2.new(0, 90, 0, 26), UDim2.new(0, 106, 0, 74), popup, C.btn); cancelB.ZIndex = 501

    setB.MouseButton1Click:Connect(function()
        local newV
        if Scan.valueKey == "bool" then newV = parseBool(tb.Text)
        elseif Scan.valueKey == "int" then newV = math.floor(tonumber(tb.Text) or 0)
        elseif Scan.valueKey == "float" then newV = tonumber(tb.Text) or 0
        elseif Scan.valueKey == "string" then newV = tb.Text
        else newV = tonumber(tb.Text) or tb.Text end
        if newV ~= nil then
            local okSet, err = pcall(h.set, newV)
            if okSet then
                h._changed = true
                h._display = newV
                log(string.format("Set %s = %s", h.display, tostring(newV)), C.green)
            else
                log("Set failed: " .. tostring(err), C.red)
            end
        end
        closePopup()
        renderRowsFull()
    end)
    cancelB.MouseButton1Click:Connect(closePopup)
end

local function showMemoryViewer(targetTable)
    if type(targetTable) ~= "table" then return end
    closePopup(); createOverlay()
    local popup = make("Frame", {
        Size = UDim2.new(0, 400, 0, 300), Position = UDim2.new(0.5, -200, 0.5, -150),
        BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 500, Parent = gui,
    })
    corner(popup, 6); stroke(popup, C.border, 1); editPopup = popup

    label("Dump Table — " .. tostring(targetTable), UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 8), popup).ZIndex = 501
    local scroll = make("ScrollingFrame", {
        Size = UDim2.new(1, -16, 1, -50), Position = UDim2.new(0, 8, 0, 32),
        BackgroundColor3 = C.input, BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.new(0, 0, 0, 0), Parent = popup, ZIndex = 501
    })
    corner(scroll, 4)

    local y = 0
    for k, v in pairs(targetTable) do
        local ks = (type(k) == "string") and k or ("[" .. tostring(k) .. "]")
        label(ks .. " : " .. tostring(v), UDim2.new(1, -8, 0, 18), UDim2.new(0, 4, 0, y), scroll, { size = 12 }).ZIndex = 502
        y = y + 18
    end
    scroll.CanvasSize = UDim2.new(0, 0, 0, y)

    local cBtn = button("Close", UDim2.new(0, 80, 0, 24), UDim2.new(1, -88, 1, -32), popup, C.red, closePopup)
    cBtn.ZIndex = 501
end

function showContextMenu(h, mousePos)
    closePopup(); createOverlay()
    local menu = make("Frame", {
        Size = UDim2.new(0, 170, 0, 230), Position = UDim2.new(0, mousePos.X, 0, mousePos.Y),
        BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 500, Parent = gui,
    })
    corner(menu, 6); stroke(menu, C.border, 1); editPopup = menu

    local y = 4
    local function addBtn(text, callback)
        local b = make("TextButton", {
            Size = UDim2.new(1, -8, 0, 24), Position = UDim2.new(0, 4, 0, y),
            BackgroundColor3 = C.btn, Text = text, TextColor3 = C.text,
            Font = Enum.Font.Code, TextSize = 12, BorderSizePixel = 0, ZIndex = 501, Parent = menu,
        })
        corner(b, 4)
        b.MouseEnter:Connect(function() b.BackgroundColor3 = C.btnHover end)
        b.MouseLeave:Connect(function() b.BackgroundColor3 = C.btn end)
        b.MouseButton1Click:Connect(function() closePopup(); if callback then callback() end end)
        y = y + 26
    end

    addBtn("Edit Value", function() showEditDialog(h) end)
    addBtn("Print Value", function() doPrint(h) end)
    addBtn("Copy Info", function() doCopy(h) end)
    addBtn("Copy Script", function() doCopyScript(h) end)
    addBtn("Toggle Freeze", function() toggleFreeze(h) end)
    if type(h.get()) == "table" then
        addBtn("Dump Table", function() showMemoryViewer(h.get()) end)
    end
    addBtn("Delete", function() doDelete(h) end)
    addBtn("Cancel", closePopup)

    menu.Size = UDim2.new(0, 170, 0, y + 4)
end

-- ============================================================
-- LIVE LOOP
-- ============================================================

local lastLive = 0
RunService.Heartbeat:Connect(function()
    if not gui.Parent then return end
    local now = os.clock()
    if now - lastLive < 0.2 then return end
    lastLive = now

    for h, v in pairs(frozenSet) do pcall(h.set, v) end

    local T = TYPES[Scan.valueKey]
    for h, r in pairs(renderedRows) do
        if not frozenSet[h] then
            local ok, v = pcall(h.get)
            if ok then
                if v ~= h._display then
                    h._display = v
                    h._changed = true
                end
                r.valueLbl.Text = T.fmt(v)
                if h._changed then
                    r.valueLbl.TextColor3 = C.changedTx
                    if not selectedSet[h] then r.row.BackgroundColor3 = C.changedBg end
                else
                    r.valueLbl.TextColor3 = C.text
                    if not selectedSet[h] then r.row.BackgroundColor3 = r.normalBg end
                end
            else
                r.valueLbl.Text = "—"; r.valueLbl.TextColor3 = C.dim
            end
        else
            local ok, v = pcall(h.get)
            if ok then r.valueLbl.Text = T.fmt(v) end
            r.valueLbl.TextColor3 = C.frozen
        end
    end
    updateSelectedDisplay()
end)

-- ============================================================
-- SCAN ACTIONS
-- ============================================================

local function setScanningUI(scanning)
    if scanning then
        firstScanBtn.Text = "CANCEL"
        firstScanBtn.BackgroundColor3 = C.red
    else
        firstScanBtn.Text = "First Scan"
        firstScanBtn.BackgroundColor3 = C.green
    end
end

function doFirstScanUI()
    if Scan.running then
        cancelRequested = true
        return
    end
    local modeKey = modeDropdown.get()
    local M = MODES[modeKey]
    if M.phase == "next" then log("'" .. M.label .. "' is next-scan only.", C.red); return end

    Scan.valueKey = typeDropdown.get()
    Scan.scopeKey = scopeDropdown.get()
    Scan.levelKey = levelDropdown.get()

    if M.needValue and valueBox.Text == "" then log("enter a value", C.red); return end

    clearAllRows()
    Scan.results = markSelf({})
    selectedSet = markSelf({})
    selectedHandle = nil

    statusLbl.Text = "scanning..."; statusLbl.TextColor3 = C.dim
    Scan.running = true
    setScanningUI(true)

    task.spawn(function()
        local t0 = os.clock()
        Scan.target = valueBox.Text; Scan.target2 = valueBox2.Text; Scan.modeKey = modeKey

        local lastShown = 0
        local results, wasAborted = doFirstScan(function(n, matches)
            statusLbl.Text = string.format("checked %s, found %d...", formatNum(n), matches)
            if matches > lastShown then
                local limit = math.min(matches, RENDER_CAP)
                for i = lastShown + 1, limit do
                    local h = Scan.results[i]
                    if h and not renderedRows[h] then
                        appendRow(h, i)
                    end
                end
                lastShown = limit
            end
        end)

        if wasAborted then
            statusLbl.Text = "cancelled after " .. formatNum(#results) .. " checks"
            log(string.format("Scan cancelled — %d partial results kept.", #results), C.red)
        else
            statusLbl.Text = string.format("done in %.1fs", os.clock() - t0)
            log(string.format("First scan -> %d results in %.1fs", #results, os.clock() - t0), C.green)
        end

        historyLbl.Text = "History: " .. table.concat(Scan.history, " > ")
        selectedHandle = #results > 0 and results[1] or nil
        Scan.running = false
        setScanningUI(false)

        renderRowsFull()
    end)
end

function doNextScanUI()
    if Scan.running then return end
    if #Scan.results == 0 then log("no results", C.red); return end
    local modeKey = modeDropdown.get(); local M = MODES[modeKey]
    Scan.valueKey = typeDropdown.get()
    if M.needValue and valueBox.Text == "" then log("enter a value", C.red); return end

    Scan.target = valueBox.Text; Scan.target2 = valueBox2.Text; Scan.modeKey = modeKey
    local survivors = doNextScan()
    historyLbl.Text = "History: " .. table.concat(Scan.history, " > ")
    selectedHandle = #survivors > 0 and survivors[1] or nil
    selectedSet = markSelf({})
    if selectedHandle then selectedSet[selectedHandle] = true end
    log(string.format("Next scan -> %d results", #survivors), C.green)
    renderRowsFull()
    updateSelectedDisplay()
end

function doUndo()
    if Scan.previous then
        Scan.results, Scan.previous = Scan.previous, Scan.results
        table.remove(Scan.history); historyLbl.Text = "History: " .. table.concat(Scan.history, " > ")
        selectedHandle = #Scan.results > 0 and Scan.results[1] or nil
        selectedSet = markSelf({})
        if selectedHandle then selectedSet[selectedHandle] = true end
        for _, h in ipairs(Scan.results) do
            h._changed = false
            local ok, v = pcall(h.get)
            if ok then h._display = v end
        end
        log("Undo — back to " .. #Scan.results .. " results", C.dim)
        renderRowsFull()
        updateSelectedDisplay()
    end
end

function doNewScan()
    Scan.previous = Scan.results
    Scan.results = markSelf({})
    Scan.history = markSelf({})
    historyLbl.Text = "History: —"; selectedHandle = nil
    selectedSet = markSelf({})
    frozenSet = markSelf({})
    log("New scan started", C.dim)
    renderRowsFull()
    updateSelectedDisplay()
end

function doSave()
    local lines = { "# Luau CE saved list — " .. os.date() }
    for _, h in ipairs(Scan.results) do
        local ok, v = pcall(h.get)
        if ok then table.insert(lines, h.display .. "\t" .. tostring(v) .. "\t" .. (h.matchedType or "?")) end
    end
    local content = table.concat(lines, "\n")
    if writefile then
        local ok = pcall(writefile, "luau_ce_list.txt", content)
        log(ok and ("Saved " .. #Scan.results .. " entries") or "Save failed", ok and C.green or C.red)
    elseif setclipboard then setclipboard(content); log("Copied " .. #Scan.results .. " entries to clipboard", C.green)
    else log("No writefile or setclipboard available", C.red) end
end

function doClear()
    Scan.previous = Scan.results
    Scan.results = markSelf({})
    Scan.history = markSelf({})
    historyLbl.Text = "History: —"; selectedHandle = nil
    selectedSet = markSelf({})
    frozenSet = markSelf({})
    renderRowsFull()
    updateSelectedDisplay()
end

filterBox:GetPropertyChangedSignal("Text"):Connect(function()
    lastFilterTime = os.clock()
    task.delay(0.25, function()
        if os.clock() - lastFilterTime >= 0.24 then
            filterText = filterBox.Text
            renderRowsFull()
        end
    end)
end)

-- ============================================================
-- WIRE FOOTER BUTTONS
-- ============================================================

firstScanBtn.MouseButton1Click:Connect(doFirstScanUI)
nextScanBtn.MouseButton1Click:Connect(doNextScanUI)
undoBtn.MouseButton1Click:Connect(doUndo)
newScanBtn.MouseButton1Click:Connect(doNewScan)
printBtn.MouseButton1Click:Connect(function() doPrint() end)
editBtn.MouseButton1Click:Connect(function()
    if selectedHandle then showEditDialog(selectedHandle) end
end)
copyBtn.MouseButton1Click:Connect(function() doCopy() end)
copyScriptBtn.MouseButton1Click:Connect(function() doCopyScript() end)
freezeBtn.MouseButton1Click:Connect(function() toggleFreeze() end)
deleteBtn.MouseButton1Click:Connect(function() doDelete() end)
saveBtn.MouseButton1Click:Connect(doSave)
clearBtn.MouseButton1Click:Connect(doClear)

-- ============================================================
-- HOTKEYS / TEARDOWN
-- ============================================================

local connections = {}
table.insert(connections, UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.F1 then valueBox:CaptureFocus()
    elseif input.KeyCode == Enum.KeyCode.F2 then doFirstScanUI()
    elseif input.KeyCode == Enum.KeyCode.F3 then doNextScanUI()
    elseif input.KeyCode == Enum.KeyCode.F4 then toggleFreeze()
    elseif input.KeyCode == Enum.KeyCode.F5 then doPrint()
    elseif input.KeyCode == Enum.KeyCode.End then
        for _, c in ipairs(connections) do c:Disconnect() end
        pcall(function() gui:Destroy() end)
    end
end))

table.insert(connections, closeBtn.MouseButton1Click:Connect(function()
    for _, c in ipairs(connections) do c:Disconnect() end
    pcall(function() gui:Destroy() end)
end))

-- ============================================================
-- INIT
-- ============================================================

refreshAllHeaders()
renderRowsFull()
log("Roblox Luau CE v0.2.0 (Beta) loaded.", C.green)