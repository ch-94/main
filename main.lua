-- ==========================================
-- 7 SECOND STARTUP DELAY
-- ==========================================
task.wait(7)

-- gmk, gmk, baller, jester, sparty

-- ==========================================
-- FIRE SPEED PACKET
-- ==========================================
task.spawn(function()
    local event = game:GetService("ReplicatedStorage"):WaitForChild("NetserEvent", 10)
    if event then
        local bytes = { 35, 0, 1, 1, 0, 0, 0, 0, 0, 0, 16, 64 }
        local b = buffer.create(#bytes)
        for i = 1, #bytes do
            buffer.writeu8(b, i - 1, bytes[i])
        end
        pcall(function()
            event:FireServer({ data = b, references = {} })
        end)
    end
end)

-- ==========================================
-- SERVICES & CONFIG
-- ==========================================
local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui           = game:GetService("CoreGui")
local TweenService      = game:GetService("TweenService")
local TeleportService   = game:GetService("TeleportService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local RunService        = game:GetService("RunService")
local lp                = Players.LocalPlayer

-- [UPDATED] Renamed to LOBBY_ID for clarity
local LOBBY_ID = 18343561950
local ORIGINAL_NAME = lp.Name
local ORIGINAL_DISPLAY = lp.DisplayName

local SPOOF_NAME = ""
local SPOOF_DISPLAY = ""

local CONFIG = {
    MIN_MONEY        = 1000,
    FIRE_COOLDOWN    = 0,
    UPGRADE_GAP      = 0.6,
    MAX_LOG_LINES    = 100,
    LOOP_LIMIT       = 30
}

-- ==========================================
-- MAP SELECTION
-- ==========================================
-- Options: "M1Map" (replaces old "MountainsMap"), "ManorMap"
-- Confirm the exact string your game expects (e.g. "M1" vs "M1Map").
local MAP_NAME = "M1Map"

local function buildChangeMapPacket(name)
    local bytes = {
        85, 0, 3, 2,                                  -- header
        9, 0, 0, 0,                                   -- "ChangeMap" length
        67, 104, 97, 110, 103, 101, 77, 97, 112,      -- "ChangeMap"
        1, 0, 0, 64, 154, 239, 148, 233, 65,          -- token/flag (unchanged)
        2                                             -- string field marker
    }
    local len = #name
    bytes[#bytes + 1] = len % 256
    bytes[#bytes + 1] = math.floor(len / 256) % 256
    bytes[#bytes + 1] = math.floor(len / 65536) % 256
    bytes[#bytes + 1] = math.floor(len / 16777216) % 256
    for i = 1, len do
        bytes[#bytes + 1] = string.byte(name, i)
    end
    return bytes
end

local isRunning = true
local lastHeartbeat = tick()
local lastLobbyFire = 0
local lastSpeedupTime = 0
local matchCompleted = false
local matchCompleteTime = 0
local STEP31_TIMEOUT = 1800

-- ==========================================
-- AUTO REJOIN SYSTEM
-- ==========================================
local function safeTeleport()
    local success, src = pcall(function() return getscriptsource() end)
    if queue_on_teleport then
        if success and src and #src > 100 then
            pcall(function() queue_on_teleport(src) end)
        else
            pcall(function()
                local paths = {"AutoExecute/main.lua", "autoexec/main.lua", "main.lua"}
                for _, p in ipairs(paths) do
                    if isfile(p) then queue_on_teleport('loadstring(readfile("' .. p .. '"))()') break end
                end
            end)
        end
    elseif queueonteleport then
        if success and src and #src > 100 then
            pcall(function() queueonteleport(src) end)
        else
            pcall(function() queueonteleport('loadstring(readfile("AutoExecute/main.lua"))()') end)
        end
    end
    task.wait(0.5)
    pcall(function() TeleportService:Teleport(LOBBY_ID) end)
end

-- ==========================================
-- DISABLE AFK TELEPORT & HIDE ERRORS
-- ==========================================
task.spawn(function()
    pcall(function()
        local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
        if remotes then
            local afkRemote = remotes:WaitForChild("TeleportToAfkZone", 10)
            if afkRemote then afkRemote.FireServer = function() end end
        end
    end)
end)

local oldWarn = warn
warn = function(...)
    local text = tostring(...)
    if string.find(text, "Fusion") or string.find(text, "Cannot require a non-RobloxScript") then return end
    oldWarn(...)
end

local oldPrint = print
print = function(...)
    local text = tostring(...)
    if string.find(text, "ANTI_MARCO") or string.find(text, "ANTI_MACRO") then return end
    oldPrint(...)
end

-- ==========================================
-- HELPER FUNCTIONS
-- ==========================================
local function safeFind(parent, name, recursive)
    if not parent then return nil end
    local ok, r = pcall(function() return parent:FindFirstChild(name, recursive) end)
    return ok and r or nil
end

local function toBuffer(bytes)
    local b = buffer.create(#bytes)
    for i = 1, #bytes do buffer.writeu8(b, i - 1, bytes[i]) end
    return b
end

local function parseMoney(text)
    if type(text) ~= "string" then return tonumber(text) or 0 end
    text = text:gsub("[,%s%$]", "")
    local num = tonumber(text:match("%d+%.?%d*"))
    if not num then return 0 end
    local suffix = text:match("[kKmMbB]")
    if suffix then
        suffix = suffix:lower()
        if     suffix == "k" then num = num * 1e3
        elseif suffix == "m" then num = num * 1e6
        elseif suffix == "b" then num = num * 1e9
        end
    end
    return num
end

local function resolveGuiParent()
    if gethui then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    return CoreGui
end

-- ==========================================
-- PLACEMENT PACKETS (UPDATED)
-- ==========================================
-- partyman
local PM_PKT     = { 39, 0, 4, 2, 36, 0, 0, 0, 53, 99, 101, 54, 99, 50, 53, 102, 45, 98, 102, 52, 102, 45, 52, 54, 97, 52, 45, 57, 97, 101, 97, 45, 55, 102, 102, 57, 56, 100, 99, 97, 54, 57, 48, 53, 3, 34, 134, 53, 68, 96, 0, 128, 63, 4, 119, 77, 197, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2, 38, 0, 0, 0, 123, 65, 67, 69, 56, 50, 51, 70, 50, 45, 65, 70, 52, 51, 45, 52, 68, 66, 50, 45, 65, 49, 65, 68, 45, 52, 50, 52, 66, 68, 57, 54, 49, 57, 66, 53, 53, 125 }
-- jester
local JESTER_PKT = { 39, 0, 4, 2, 36, 0, 0, 0, 97, 52, 55, 54, 56, 52, 99, 54, 45, 102, 97, 48, 97, 45, 52, 57, 101, 48, 45, 98, 52, 56, 98, 45, 100, 98, 97, 54, 53, 101, 54, 55, 51, 102, 101, 51, 3, 57, 253, 52, 68, 96, 0, 128, 63, 169, 84, 77, 197, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2, 38, 0, 0, 0, 123, 49, 53, 69, 69, 68, 50, 48, 57, 45, 68, 65, 55, 68, 45, 52, 52, 65, 65, 45, 57, 65, 51, 68, 45, 48, 49, 51, 55, 66, 53, 65, 56, 48, 69, 69, 48, 125 }
-- baller
local BALLER_PKT = { 39, 0, 4, 2, 36, 0, 0, 0, 98, 100, 100, 56, 102, 50, 49, 48, 45, 52, 56, 98, 100, 45, 52, 98, 57, 57, 45, 97, 56, 54, 56, 45, 102, 53, 48, 97, 51, 102, 50, 48, 52, 52, 102, 51, 3, 90, 157, 54, 68, 96, 0, 128, 63, 134, 15, 77, 197, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2, 38, 0, 0, 0, 123, 53, 68, 57, 68, 56, 54, 49, 69, 45, 56, 56, 57, 57, 45, 52, 51, 56, 54, 45, 57, 57, 68, 66, 45, 56, 48, 53, 66, 55, 53, 69, 69, 69, 48, 56, 67, 125 }
-- gmk2
local GMK2_PKT   = { 39, 0, 4, 2, 36, 0, 0, 0, 54, 101, 98, 48, 53, 57, 99, 97, 45, 53, 51, 48, 48, 45, 52, 98, 101, 54, 45, 56, 51, 55, 55, 45, 97, 99, 48, 48, 52, 97, 54, 99, 100, 52, 50, 54, 3, 201, 60, 60, 68, 96, 0, 128, 63, 196, 217, 77, 197, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2, 38, 0, 0, 0, 123, 49, 70, 67, 57, 66, 69, 68, 53, 45, 49, 49, 55, 57, 45, 52, 66, 65, 70, 45, 65, 50, 55, 67, 45, 50, 70, 48, 53, 48, 68, 70, 53, 68, 65, 65, 70, 125 }
-- gmk1
local GMK1_PKT   = { 39, 0, 4, 2, 36, 0, 0, 0, 100, 48, 101, 100, 98, 52, 52, 97, 45, 102, 97, 100, 53, 45, 52, 56, 97, 54, 45, 98, 101, 57, 97, 45, 99, 51, 51, 102, 98, 57, 57, 53, 53, 98, 98, 101, 3, 185, 71, 60, 68, 96, 0, 128, 63, 16, 131, 77, 197, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2, 38, 0, 0, 0, 123, 66, 54, 67, 66, 56, 69, 55, 50, 45, 65, 57, 56, 49, 45, 52, 65, 53, 50, 45, 65, 53, 55, 55, 45, 56, 56, 49, 48, 48, 70, 53, 53, 52, 55, 67, 70, 125 }

-- ==========================================
-- ULTIMATE STEALTH / SPOOFING SYSTEM
-- ==========================================
pcall(function()
    local oldIndex
    oldIndex = hookmetamethod(game, "__index", function(self, key)
        if not checkcaller() then
            if self == lp then
                if key == "Name" then return SPOOF_NAME end
                if key == "DisplayName" then return SPOOF_DISPLAY end
            end
        end
        return oldIndex(self, key)
    end)

    local oldNewIndex
    oldNewIndex = hookmetamethod(game, "__newindex", function(self, key, value)
        if not checkcaller() and type(key) == "string" then
            if key == "Text" or key == "Value" then
                if type(value) == "string" then
                    if value == ORIGINAL_NAME then value = SPOOF_DISPLAY
                    elseif value == ORIGINAL_DISPLAY then value = SPOOF_DISPLAY
                    elseif value == "@" .. ORIGINAL_NAME then value = "@" .. SPOOF_NAME
                    elseif string.find(value, ORIGINAL_NAME, 1, true) or string.find(value, ORIGINAL_DISPLAY, 1, true) then
                        value = string.gsub(value, ORIGINAL_DISPLAY, SPOOF_DISPLAY)
                        value = string.gsub(value, ORIGINAL_NAME, SPOOF_NAME)
                    end
                end
            end
        end
        return oldNewIndex(self, key, value)
    end)

    local oldNameCall
    oldNameCall = hookmetamethod(game, "__namecall", function(self, ...)
        if not checkcaller() then
            local method = getnamecallmethod()
            if self == lp and method == "GetFullName" then return SPOOF_DISPLAY end
            
            if method == "SendAsync" then
                local args = {...}
                if type(args[1]) == "string" then
                    local msg = args[1]
                    if string.find(msg, ORIGINAL_NAME, 1, true) then
                        args[1] = string.gsub(msg, ORIGINAL_NAME, SPOOF_NAME)
                    end
                end
                return oldNameCall(self, table.unpack(args))
            end
        end
        return oldNameCall(self, ...)
    end)
end)

pcall(function()
    local TextChatService = game:GetService("TextChatService")
    if TextChatService then
        TextChatService.OnIncomingMessage = function(message)
            local props = Instance.new("TextChatMessageProperties")
            if message.TextSource then
                local original = message.TextSource.Name
                local display = message.TextSource.DisplayName
                if original == ORIGINAL_NAME or display == ORIGINAL_DISPLAY or original == SPOOF_NAME or display == SPOOF_DISPLAY then
                    props.PrefixText = " "
                end
            end
            if message.Text then
                local newMsg = message.Text
                if string.find(newMsg, ORIGINAL_NAME, 1, true) or string.find(newMsg, ORIGINAL_DISPLAY, 1, true) then
                    newMsg = string.gsub(newMsg, ORIGINAL_DISPLAY, SPOOF_DISPLAY)
                    newMsg = string.gsub(newMsg, ORIGINAL_NAME, SPOOF_NAME)
                    props.Text = newMsg
                end
            end
            return props
        end
    end
end)

local function processObj(obj)
    if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
        local s, txt = pcall(function() return obj.Text end)
        if s and type(txt) == "string" then
            local newTxt = txt
            if newTxt == ORIGINAL_NAME then
                newTxt = SPOOF_DISPLAY
            elseif newTxt == ORIGINAL_DISPLAY then
                newTxt = SPOOF_DISPLAY
            elseif newTxt == "@" .. ORIGINAL_NAME then
                newTxt = "@" .. SPOOF_NAME
            elseif string.find(newTxt, ORIGINAL_NAME, 1, true) or string.find(newTxt, ORIGINAL_DISPLAY, 1, true) then
                newTxt = string.gsub(newTxt, ORIGINAL_DISPLAY, SPOOF_DISPLAY)
                newTxt = string.gsub(newTxt, ORIGINAL_NAME, SPOOF_NAME)
            end
            if newTxt ~= txt then
                pcall(function() obj.Text = newTxt end)
            end
        end
    end
end

local function hookGui(gui)
    if not gui then return end
    for _, obj in ipairs(gui:GetDescendants()) do
        processObj(obj)
    end
    gui.DescendantAdded:Connect(processObj)
end

task.spawn(function()
    while isRunning do
        pcall(function()
            hookGui(game:GetService("CoreGui"))
            if lp:FindFirstChild("PlayerGui") then
                hookGui(lp.PlayerGui)
            end
        end)
        task.wait(1)
    end
end)

-- ==========================================
-- GUI CREATION
-- ==========================================
do
    local h = resolveGuiParent()
    if h then
        local old = h:FindFirstChild("Simple2ButtonGui")
        if old then old:Destroy() end
    end
    local old = CoreGui:FindFirstChild("Simple2ButtonGui")
    if old then old:Destroy() end
end

local gui = Instance.new("ScreenGui")
gui.Name = "Simple2ButtonGui"
gui.ResetOnSpawn = false
gui.Parent = resolveGuiParent()

local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.new(0, 250, 0, 30)
statsLabel.Position = UDim2.new(1, -260, 0, 5)
statsLabel.BackgroundTransparency = 1
statsLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
statsLabel.Font = Enum.Font.GothamBold
statsLabel.TextSize = 14
statsLabel.TextXAlignment = Enum.TextXAlignment.Right
statsLabel.Text = "Loops: 0 | Avg: 0m 0s"
statsLabel.Parent = gui

local loopsCompleted = 0
local totalLoopTime = 0
local currentLoopStart = tick()

local function updateStatsUI()
    pcall(function()
        local avgTime = 0
        if loopsCompleted > 0 then avgTime = math.floor(totalLoopTime / loopsCompleted) end
        local mins = math.floor(avgTime / 60)
        local secs = avgTime % 60
        statsLabel.Text = string.format("Loops: %d | Avg: %dm %ds", loopsCompleted, mins, secs)
    end)
end

local main = Instance.new("Frame")
main.Size = UDim2.new(0, 260, 0, 250)
main.Position = UDim2.new(1, -270, 0, 35)
main.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
main.BackgroundTransparency = 0.7
main.BorderSizePixel = 0
main.Active = true
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 4)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 22)
header.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
header.BackgroundTransparency = 0.3
header.BorderSizePixel = 0
header.Parent = main
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 4)

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(0.5, -15, 0, 25)
toggleBtn.Position = UDim2.new(0, 10, 0, 30)
toggleBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
toggleBtn.BorderSizePixel = 0
toggleBtn.Text = "Farm"
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 12
toggleBtn.TextXAlignment = Enum.TextXAlignment.Center
toggleBtn.Parent = main
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(1, 0)

local knob = Instance.new("Frame")
knob.Size = UDim2.new(0, 19, 0, 19)
knob.Position = UDim2.new(0, 3, 0.5, -9.5)
knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
knob.Parent = toggleBtn
Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

local unloadBtn = Instance.new("TextButton")
unloadBtn.Size = UDim2.new(0.5, -15, 0, 25)
unloadBtn.Position = UDim2.new(0.5, 5, 0, 30)
unloadBtn.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
unloadBtn.BorderSizePixel = 0
unloadBtn.Text = "Unload"
unloadBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
unloadBtn.Font = Enum.Font.Gotham
unloadBtn.TextSize = 12
unloadBtn.Parent = main

local logFrame = Instance.new("ScrollingFrame")
logFrame.Size = UDim2.new(1, -20, 0, 175)
logFrame.Position = UDim2.new(0, 10, 0, 65)
logFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
logFrame.BackgroundTransparency = 0.7
logFrame.BorderSizePixel = 0
logFrame.ScrollBarThickness = 4
logFrame.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 80)
logFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
logFrame.Parent = main
Instance.new("UICorner", logFrame).CornerRadius = UDim.new(0, 4)

local loggingPaused = false
local pauseLogBtn = Instance.new("TextButton")
pauseLogBtn.Size = UDim2.new(0, 16, 0, 16)
pauseLogBtn.Position = UDim2.new(1, -24, 0, 5)
pauseLogBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
pauseLogBtn.Text = ""
pauseLogBtn.BorderSizePixel = 0
pauseLogBtn.ZIndex = 5
pauseLogBtn.Parent = logFrame
Instance.new("UICorner", pauseLogBtn).CornerRadius = UDim.new(1, 0)

local fillCircle = Instance.new("Frame")
fillCircle.Size = UDim2.new(0, 0, 0, 0)
fillCircle.Position = UDim2.new(0.5, 0, 0.5, 0)
fillCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fillCircle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
fillCircle.BorderSizePixel = 0
fillCircle.ZIndex = 6
fillCircle.Parent = pauseLogBtn
Instance.new("UICorner", fillCircle).CornerRadius = UDim.new(1, 0)

pauseLogBtn.MouseButton1Click:Connect(function()
    loggingPaused = not loggingPaused
    local targetSize = loggingPaused and UDim2.new(1, 0, 1, 0) or UDim2.new(0, 0, 0, 0)
    local targetColor = loggingPaused and Color3.fromRGB(255, 100, 100) or Color3.fromRGB(255, 255, 255)
    fillCircle.BackgroundColor3 = targetColor
    TweenService:Create(fillCircle, TweenInfo.new(0.2), {Size = targetSize}):Play()
end)

local logLayout = Instance.new("UIListLayout")
logLayout.SortOrder = Enum.SortOrder.LayoutOrder
logLayout.Padding = UDim.new(0, 2)
logLayout.Parent = logFrame

local logPad = Instance.new("UIPadding")
logPad.PaddingTop = UDim.new(0, 5)
logPad.PaddingLeft = UDim.new(0, 5)
logPad.Parent = logFrame

local currentLogOrder = 0
local function addLog(text, color)
    if not logFrame or not logFrame.Parent or loggingPaused then return end
    local isAtBottom = (logFrame.CanvasPosition.Y >= (logFrame.CanvasSize.Y.Offset - logFrame.AbsoluteSize.Y - 20))
    pcall(function()
        local lbl = Instance.new("TextLabel")
        currentLogOrder = currentLogOrder + 1
        lbl.LayoutOrder = currentLogOrder
        lbl.Size = UDim2.new(1, -5, 0, 14)
        lbl.BackgroundTransparency = 1
        lbl.Text = "> " .. text
        lbl.TextColor3 = color or Color3.fromRGB(200, 200, 200)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Code
        lbl.TextSize = 11
        lbl.Parent = logFrame
        local labels = {}
        for _, c in ipairs(logFrame:GetChildren()) do
            if c:IsA("TextLabel") then labels[#labels + 1] = c end
        end
        table.sort(labels, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
        while #labels > CONFIG.MAX_LOG_LINES do
            labels[1]:Destroy()
            table.remove(labels, 1)
        end
        logFrame.CanvasSize = UDim2.new(0, 0, 0, logLayout.AbsoluteContentSize.Y + logPad.PaddingTop.Offset + 5)
        if isAtBottom then
            local maxScroll = math.max(0, logLayout.AbsoluteContentSize.Y - logFrame.AbsoluteSize.Y + logPad.PaddingTop.Offset)
            logFrame.CanvasPosition = Vector2.new(0, maxScroll)
        end
    end)
end

local function completeMatch()
    if not matchCompleted then return end
    matchCompleted = false
    matchCompleteTime = 0
    loopsCompleted = loopsCompleted + 1
    local elapsed = tick() - currentLoopStart
    totalLoopTime = totalLoopTime + elapsed
    currentLoopStart = tick()
    updateStatsUI()
    local avg = math.floor(totalLoopTime / loopsCompleted)
    addLog("Loop " .. loopsCompleted .. " complete (" .. math.floor(elapsed) .. "s, avg " .. avg .. "s)", Color3.fromRGB(50, 200, 50))

    -- [NEW] Reached 30 loops, teleport to lobby
    if loopsCompleted >= CONFIG.LOOP_LIMIT then
        addLog("Reached " .. CONFIG.LOOP_LIMIT .. " loops! Teleporting to lobby...", Color3.fromRGB(255, 150, 50))
        task.spawn(function()
            isRunning = false
            task.wait(2)
            safeTeleport()
        end)
    end
end

local dragging, dragStart, startPos
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging, dragStart, startPos = true, input.Position, main.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local d = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)

-- ==========================================
-- CACHED ACCESSORS
-- ==========================================
local cachedEvent, cachedMainGui
local function getEvent()
    if cachedEvent and cachedEvent.Parent then return cachedEvent end
    cachedEvent = ReplicatedStorage:FindFirstChild("NetserEvent")
    return cachedEvent
end

local function getMainGui()
    if cachedMainGui and cachedMainGui.Parent then return cachedMainGui end
    local pg = lp:FindFirstChild("PlayerGui")
    cachedMainGui = pg and pg:FindFirstChild("MainGui") or nil
    return cachedMainGui
end

local function getCurrentMoney()
    local leaderstats = lp:FindFirstChild("leaderstats")
    local moneyObj = leaderstats and leaderstats:FindFirstChild("Money")
    if moneyObj and moneyObj:IsA("ValueBase") then return parseMoney(tostring(moneyObj.Value)) end
    local mainGui = getMainGui()
    local loadout = mainGui and safeFind(mainGui, "LoadoutTop")
    local moneyLbl = loadout and safeFind(loadout, "MoneyLabel")
    if moneyLbl then
        local s, txt = pcall(function() return moneyLbl.Text end)
        if s and txt then return parseMoney(txt) end
    end
    return 0
end

local LSelect_m, Visual_m
pcall(function()
    local Client = ReplicatedStorage:FindFirstChild("Client")
    if Client then
        LSelect_m = require(Client.LSelect)
        Visual_m = require(Client.Visual)
    end
end)

-- ==========================================
-- SPEEDUP FUNCTION
-- ==========================================
local function enable4xSpeed()
    local Event = getEvent()
    if Event then
        pcall(function()
            Event:FireServer({ data = toBuffer({ 35, 0, 1, 1, 0, 0, 0, 0, 0, 0, 16, 64 }), references = {} })
        end)
    end
    local mainGui = getMainGui()
    if mainGui then
        local speedUp = mainGui:FindFirstChild("SpeedUp")
        if speedUp then
            local frame = speedUp:FindFirstChild("Frame")
            if frame then
                local btn = frame:GetChildren()[4]
                if btn and (btn:IsA("TextButton") or btn:IsA("ImageButton")) then
                    pcall(function() btn:Click() end)
                    task.spawn(function()
                        pcall(function()
                            local pos = btn.AbsolutePosition + (btn.AbsoluteSize / 2)
                            VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                            task.wait(0.1)
                            VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
                        end)
                    end)
                end
            end
        end
    end
end

-- ==========================================
-- FORCE RETRY
-- ==========================================
local function forceRetry()
    local Event = getEvent()
    addLog("Forcing Retry...", Color3.fromRGB(255, 150, 50))
    local mainGui = getMainGui()
    
    if mainGui then
        local clicked = false
        
        local retryFolder = safeFind(mainGui, "Retry", true)
        if retryFolder then
            for _, guiObj in ipairs(retryFolder:GetDescendants()) do
                if guiObj:IsA("TextButton") or guiObj:IsA("ImageButton") then
                    pcall(function() guiObj:Click() end)
                    task.spawn(function()
                        pcall(function()
                            local pos = guiObj.AbsolutePosition + (guiObj.AbsoluteSize / 2)
                            VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                            task.wait(0.2)
                            VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
                        end)
                    end)
                    clicked = true
                end
            end
        end

        if not clicked then
            for _, guiObj in ipairs(mainGui:GetDescendants()) do
                if guiObj:IsA("TextButton") or guiObj:IsA("ImageButton") then
                    local nameLower = string.lower(guiObj.Name)
                    local textLower = ""
                    
                    local s, txt = pcall(function() return guiObj.Text end)
                    if s and txt then textLower = string.lower(txt) end
                    
                    if string.find(nameLower, "retry") or string.find(textLower, "retry") or
                       string.find(nameLower, "restart") or string.find(textLower, "restart") or
                       string.find(nameLower, "play") or string.find(textLower, "play again") then
                        
                        pcall(function() guiObj:Click() end)
                        task.spawn(function()
                            pcall(function()
                                local pos = guiObj.AbsolutePosition + (guiObj.AbsoluteSize / 2)
                                VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                                task.wait(0.2)
                                VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
                            end)
                        end)
                    end
                end
            end
        end
    end
    
    if Event then
        for _ = 1, 5 do
            pcall(function()
                Event:FireServer({ data = toBuffer({45, 0, 0}), references = {} })
            end)
            task.wait(0.2)
        end
    end
end

-- ==========================================
-- AUTO START MATCH
-- ==========================================
local function startMatch()
    local Event = getEvent()
    if not Event then return end
    addLog("Auto-Starting Match...", Color3.fromRGB(50, 200, 50))
    pcall(function()
        Event:FireServer({ data = toBuffer({ 85, 0, 2, 2, 11, 0, 0, 0, 67, 114, 101, 97, 116, 101, 76, 111, 98, 98, 121, 6 }), references = {} })
        task.wait(1)
        Event:FireServer({ data = toBuffer({ 85, 0, 3, 2, 11, 0, 0, 0, 77, 97, 107, 101, 80, 114, 105, 118, 97, 116, 101, 1, 0, 0, 64, 154, 239, 148, 233, 65, 12, 1 }), references = {} })
        task.wait(1)
        -- [UPDATED] Map changed from "MountainsMap" -> MAP_NAME ("M1Map")
        Event:FireServer({ data = toBuffer(buildChangeMapPacket(MAP_NAME)), references = {} })
        task.wait(1)
        Event:FireServer({ data = toBuffer({ 85, 0, 2, 2, 10, 0, 0, 0, 83, 116, 97, 114, 116, 80, 97, 114, 116, 121, 1, 0, 0, 64, 154, 239, 148, 233, 65 }), references = {} })
    end)
    local mainGui = getMainGui()
    if mainGui then
        for _, guiObj in ipairs(mainGui:GetDescendants()) do
            if guiObj:IsA("TextButton") or guiObj:IsA("ImageButton") then
                local text = ""
                local s, txt = pcall(function() return guiObj.Text end)
                if s and txt then text = string.lower(txt) end
                
                if string.find(text, "start") or string.find(text, "play") or string.find(text, "create") then
                    pcall(function() guiObj:Click() end)
                    task.spawn(function()
                        pcall(function()
                            local pos = guiObj.AbsolutePosition + (guiObj.AbsoluteSize / 2)
                            VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                            task.wait(0.2)
                            VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
                        end)
                    end)
                end
            end
        end
    end
end

-- ==========================================
-- STARTUP VERIFICATION
-- ==========================================
task.spawn(function()
    task.wait(5)
    local startCheckT = tick()
    local inGame = false
    
    while tick() - startCheckT < 15 do
        local pg = lp:FindFirstChild("PlayerGui")
        local mainGui = pg and pg:FindFirstChild("MainGui")
        
        local hasColliders = workspace:FindFirstChild("SizeColliders") ~= nil
        local hasDiff = mainGui and mainGui:FindFirstChild("Difficulty")
        local hasRetry = mainGui and mainGui:FindFirstChild("Retry")
        
        if hasColliders or hasDiff or hasRetry then
            inGame = true
            break
        end
        task.wait(1)
    end
    
    if not inGame then
        if game.PlaceId == LOBBY_ID then
            addLog("Startup: Detected Lobby. Firing events to join game...", Color3.fromRGB(50, 200, 50))
            lastLobbyFire = tick()
            startMatch()
        else
            addLog("Startup: Not in game (PlaceId: " .. game.PlaceId .. "). Teleporting to Lobby...", Color3.fromRGB(255, 50, 50))
            safeTeleport()
        end
    else
        addLog("Startup: Successfully detected in game.", Color3.fromRGB(50, 200, 50))
    end
end)

-- ==========================================
-- TOWER SORTER
-- ==========================================
local function getTowerList(nameMatch)
    local list = {}
    local towers = workspace:FindFirstChild("Towers")
    if towers and Visual_m and Visual_m.entities then
        for _, m in ipairs(towers:GetChildren()) do
            if string.find(m.Name, nameMatch) then
                local id = m:GetAttribute("EntityId")
                if id and Visual_m.entities[id] then
                    table.insert(list, {model = m, data = Visual_m.entities[id]})
                end
            end
        end
        table.sort(list, function(a, b)
            local posA = a.model:GetPivot().Position
            local posB = b.model:GetPivot().Position
            if math.abs(posA.X - posB.X) > 0.5 then
                return posA.X > posB.X
            else
                return posA.Z > posB.Z
            end
        end)
    end
    return list
end

local function getTargetData(nameMatch, index)
    local list = getTowerList(nameMatch)
    if list[index] then return list[index].data end
    return nil
end

-- ==========================================
-- STRICT UPGRADE
-- ==========================================
local function performStrictUpgrade(towerData, towerName, upgradeCount, requiredMoney)
    if not towerData or not LSelect_m then return false end
    local successfulUpgrades = 0
    local attempts = 0
    while successfulUpgrades < upgradeCount and attempts < 15 do
        if not isRunning then return false end
        attempts = attempts + 1
        if getCurrentMoney() < requiredMoney then
            addLog("Waiting for money", Color3.fromRGB(200, 200, 50))
            task.wait(1)
        else
            addLog("Upgrading " .. towerName .. " (" .. (successfulUpgrades + 1) .. "/" .. upgradeCount .. ")", Color3.fromRGB(255, 150, 50))
            local success = false
            pcall(function() success = LSelect_m.callbacks.upgrade(towerData, true) end)
            if success then
                successfulUpgrades = successfulUpgrades + 1
            else
                addLog(towerName .. " upgrade failed (syncing). Retrying", Color3.fromRGB(255, 80, 80))
                task.wait(1)
            end
        end
        task.wait(CONFIG.UPGRADE_GAP)
    end
    return successfulUpgrades >= upgradeCount
end

-- ==========================================
-- MAIN LOOP VARIABLES
-- ==========================================
local isToggled = false
local step      = 1
local missingDataCount = 0

local function setFarmState(state)
    isToggled = state
    if isToggled then
        TweenService:Create(knob, TweenInfo.new(0.2), {Position = UDim2.new(1, -22, 0.5, -9.5)}):Play()
        TweenService:Create(toggleBtn, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(50, 180, 50)}):Play()
        addLog("Farm Enabled. Starting sequence", Color3.fromRGB(50, 200, 50))
    else
        TweenService:Create(knob, TweenInfo.new(0.2), {Position = UDim2.new(0, 3, 0.5, -9.5)}):Play()
        TweenService:Create(toggleBtn, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(50, 50, 50)}):Play()
        addLog("Farm Disabled", Color3.fromRGB(200, 100, 100))
    end
end

toggleBtn.MouseButton1Click:Connect(function() setFarmState(not isToggled) end)
unloadBtn.MouseButton1Click:Connect(function()
    isRunning = false
    isToggled = false
    if gui and gui.Parent then gui:Destroy() end
end)

task.spawn(function()
    task.wait(1)
    setFarmState(true)
end)

-- ==========================================
-- BACKGROUND THREADS
-- ==========================================
task.spawn(function()
    task.wait(1)
    enable4xSpeed()
end)

task.spawn(function()
    while gui.Parent and isRunning do
        task.wait(1)
        pcall(function()
            local guiFolder = ReplicatedStorage:FindFirstChild("Gui")
            if guiFolder then
                local skip = guiFolder:FindFirstChild("Skip")
                if skip then
                    local clipping = skip:FindFirstChild("Clipping")
                    if clipping then
                        local mainFrame = clipping:FindFirstChild("Main")
                        if mainFrame then
                            local checkmark = mainFrame:FindFirstChild("checkmark")
                            if checkmark and (checkmark.Visible or checkmark.Active) then
                                local Event = getEvent()
                                if Event then
                                    Event:FireServer({ data = toBuffer({ 36, 0, 0 }), references = {} })
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
end)

task.spawn(function()
    while gui.Parent and isRunning do
        task.wait(300)
        pcall(function() collectgarbage("collect") end)
    end
end)

task.spawn(function()
    while gui.Parent and isRunning do
        task.wait(60)
        pcall(function()
            if not isRunning then return end
            -- [NEW] Skip anti-AFK spin if T0 system is active (avoids interrupting prompt holds)
            local t0 = workspace:FindFirstChild("T0")
            if t0 and (t0:FindFirstChild("Root") or t0:FindFirstChild("HumanoidRootPart")) then return end
            local char = lp.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChild("Humanoid")
            local cam = workspace.CurrentCamera
            if hrp and hum and hum.Health > 0 and cam then
                local startPos = hrp.Position
                local startCFrame = cam.CFrame
                for i = 1, 20 do
                    if not isRunning then break end
                    local angle = math.rad(i * 9)
                    local target = startPos + Vector3.new(math.cos(-angle) * 1.5, 0, math.sin(-angle) * 1.5)
                    hum:MoveTo(target)
                    cam.CFrame = startCFrame * CFrame.Angles(0, math.rad(-9 * i), 0)
                    task.wait(0.05)
                end
                hum:MoveTo(startPos)
                cam.CFrame = startCFrame
            end
        end)
    end
end)

task.spawn(function()
    while gui.Parent and isRunning do
        task.wait(5)
        if tick() - lastHeartbeat > 120 then
            addLog("Game frozen for 2 mins. Rejoining", Color3.fromRGB(255, 50, 50))
            completeMatch()
            safeTeleport()
            break
        end
    end
end)

-- ==========================================
-- [NEW] T0 TELEPORT + HOLD-E PROMPT SYSTEM
-- ==========================================
local function findT0Root()
    local t0 = workspace:FindFirstChild("T0")
    if not t0 then return nil, nil end
    local root = t0:FindFirstChild("Root") or t0:FindFirstChild("HumanoidRootPart")
    if root and not root:IsA("BasePart") then
        if root:IsA("Model") then
            root = root.PrimaryPart or root:FindFirstChildWhichIsA("BasePart", true)
        end
    end
    if root and root:IsA("BasePart") then
        return t0, root
    end
    return t0, nil
end

local function findHoldEPrompt(t0, root)
    local best = nil
    local function scan(container)
        if not container then return end
        for _, d in ipairs(container:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                if d.KeyboardKeyCode == Enum.KeyCode.E then
                    return d
                end
                if not best then best = d end
            end
        end
    end
    scan(t0)
    if not best then scan(root) end
    return best
end

task.spawn(function()
    local promptCooldowns = setmetatable({}, {__mode = "k"})
    while gui.Parent and isRunning do
        pcall(function()
            local t0, root = findT0Root()
            if t0 and root then
                local char = lp.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChild("Humanoid")
                if hrp and hum and hum.Health > 0 then
                    -- Loop teleport (no spinning) to T0's root
                    hrp.CFrame = root.CFrame
                    -- Look for hold-E prompt and trigger it
                    local prompt = findHoldEPrompt(t0, root)
                    if prompt then
                        local now = tick()
                        local cd = promptCooldowns[prompt] or 0
                        if now >= cd then
                            local holdDur = prompt.HoldDuration or 0
                            promptCooldowns[prompt] = now + math.max(holdDur, 0.2) + 0.3
                            task.spawn(function()
                                pcall(function()
                                    if fireproximityprompt then
                                        fireproximityprompt(prompt)
                                    else
                                        prompt:InputHoldBegin()
                                        task.wait(math.max(holdDur, 0.1))
                                        prompt:InputHoldEnd()
                                    end
                                end)
                            end)
                        end
                    end
                end
            end
        end)
        task.wait(0.15)
    end
end)

-- ==========================================
-- MAIN FARM LOOP
-- ==========================================
task.spawn(function()
    local lastFireTime = 0
    local isProcessing = false

    while gui.Parent and isRunning do
        if isToggled and not isProcessing and isRunning then
            isProcessing = true
            lastHeartbeat = tick()

            local ok, err = pcall(function()
                local Event = getEvent()
                local mainGui = getMainGui()
                if not Event then return end

                local now = tick()
                local towers = workspace:FindFirstChild("Towers")
                local anyTower = towers and towers:GetChildren()[1]
                local hasColliders = workspace:FindFirstChild("SizeColliders") ~= nil

                if not hasColliders then
                    completeMatch()
                    if not isRunning then return end -- Stop loop if teleporting
                    if now - lastLobbyFire > 5 then
                        lastLobbyFire = now
                        startMatch()
                        step = 1
                        lastFireTime = tick()
                    end
                    return
                end

                local retryFolder = mainGui and safeFind(mainGui, "Retry", true)
                local restartBtn = retryFolder and safeFind(retryFolder, "TextButton", true)
                local isGameOver = false

                if restartBtn and (restartBtn.Active or restartBtn.Visible) then
                    isGameOver = true
                elseif retryFolder and retryFolder:IsA("GuiObject") and retryFolder.Visible then
                    isGameOver = true
                elseif step > 1 and not anyTower then
                    isGameOver = true
                end

                if isGameOver then
                    completeMatch()
                    if not isRunning then return end -- Stop loop if teleporting
                    if now - lastFireTime > 2 then
                        forceRetry()
                        step = 1
                        lastFireTime = tick()
                        task.wait(3)
                    end
                    return
                end

                local diffGui = mainGui and safeFind(mainGui, "Difficulty")
                local isDiffActive = false
                if diffGui then
                    if diffGui:IsA("ScreenGui")   then isDiffActive = diffGui.Enabled
                    elseif diffGui:IsA("GuiObject") then isDiffActive = diffGui.Visible end
                end

                local holder = diffGui and safeFind(diffGui, "Holder")
                if isDiffActive and holder then
                    local btnCount = 0
                    for _, c in ipairs(holder:GetChildren()) do
                        if c:IsA("TextButton") or c:IsA("ImageButton") then btnCount = btnCount + 1 end
                    end
                    if btnCount >= 3 then
                        if now - lastFireTime > 2 then
                            addLog("Difficulty detected. Clicking...", Color3.fromRGB(255, 150, 50))
                            pcall(function()
                                local pkt = {44, 0, 1, 2, 11, 0, 0, 0, 66, 111, 115, 115, 82, 117, 115, 104, 79, 110, 101}
                                Event:FireServer({ data = toBuffer(pkt), references = {} })
                            end)
                            lastFireTime = tick()
                            step = 1
                            task.wait(2)
                        end
                        return
                    end
                end

                if step == 31 then
                    if matchCompleted and matchCompleteTime > 0 and (tick() - matchCompleteTime) > STEP31_TIMEOUT then
                        addLog("Stuck at match end for " .. math.floor(STEP31_TIMEOUT/60) .. " min. Rejoining.", Color3.fromRGB(255, 50, 50))
                        completeMatch()
                        if not isRunning then return end
                        safeTeleport()
                        return
                    end
                    return
                end

                if now - lastFireTime <= CONFIG.FIRE_COOLDOWN then return end

                if step == 1 then
                    if not mainGui then return end

                    if now - lastSpeedupTime > 10 then
                        lastSpeedupTime = now
                        enable4xSpeed()
                    end

                    towers = workspace:FindFirstChild("Towers")
                    local gmkCount, ballerCount, jesterCount, pmCount = 0, 0, 0, 0
                    if towers then
                        for _, t in ipairs(towers:GetChildren()) do
                            if string.find(t.Name, "GoldenMonkey") then gmkCount = gmkCount + 1 end
                            if string.find(t.Name, "Baller") then ballerCount = ballerCount + 1 end
                            if string.find(t.Name, "Jester") then jesterCount = jesterCount + 1 end
                            if string.find(t.Name, "PartyMan") then pmCount = pmCount + 1 end
                        end
                    end

                    if gmkCount < 1 then
                        if getCurrentMoney() >= 1000 then
                            addLog("Placing GMK 1", Color3.fromRGB(50, 200, 50))
                            pcall(function() Event:FireServer({ data = toBuffer(GMK1_PKT), references = {} }) end)
                        end
                        lastFireTime = tick() return
                    elseif gmkCount < 2 then
                        if getCurrentMoney() >= 1000 then
                            addLog("Placing GMK 2", Color3.fromRGB(50, 200, 50))
                            pcall(function() Event:FireServer({ data = toBuffer(GMK2_PKT), references = {} }) end)
                        end
                        lastFireTime = tick() return
                    elseif ballerCount < 1 then
                        if getCurrentMoney() >= 1000 then
                            addLog("Placing Baller", Color3.fromRGB(50, 200, 50))
                            pcall(function() Event:FireServer({ data = toBuffer(BALLER_PKT), references = {} }) end)
                        end
                        lastFireTime = tick() return
                    elseif jesterCount < 1 then
                        if getCurrentMoney() >= 1000 then
                            addLog("Placing Jester", Color3.fromRGB(50, 200, 50))
                            pcall(function() Event:FireServer({ data = toBuffer(JESTER_PKT), references = {} }) end)
                        end
                        lastFireTime = tick() return
                    elseif pmCount < 1 then
                        if getCurrentMoney() >= 1000 then
                            addLog("Placing PartyMan", Color3.fromRGB(50, 200, 50))
                            pcall(function() Event:FireServer({ data = toBuffer(PM_PKT), references = {} }) end)
                        end
                        lastFireTime = tick() return
                    end

                    addLog("All towers placed. Starting upgrades", Color3.fromRGB(50, 200, 50))
                    step = 2
                    lastFireTime = tick()
                    return
                end

                local stepConfig = {
                    [2]  = { money = 2400,   tower = "Baller" },
                    [3]  = { money = 5000,   tower = "Baller" },
                    [4]  = { money = 10000,  tower = "Baller" },
                    [5]  = { money = 50000,  tower = "Baller" },
                    [6]  = { money = 2000,   tower = "GMK1" },
                    [7]  = { money = 2000,   tower = "GMK2" },
                    [8]  = { money = 10000,  tower = "GMK1" },
                    [9]  = { money = 10000,  tower = "GMK2" },
                    [10] = { money = 10000,  tower = "Jester" },
                    [11] = { money = 20000,  tower = "Jester" },
                    [12] = { money = 50000,  tower = "GMK1" },
                    [13] = { money = 50000,  tower = "GMK2" },
                    [14] = { money = 125000, tower = "Baller" },
                    [15] = { money = 2500,   tower = "PartyMan" },
                    [16] = { money = 10000,  tower = "PartyMan" },
                    [17] = { money = 15000,  tower = "PartyMan" },
                    [18] = { money = 150000, tower = "GMK1" },
                    [19] = { money = 150000, tower = "GMK2" },
                    [20] = { money = 20000,  tower = "PartyMan" },
                    [21] = { money = 50000,  tower = "PartyMan" },
                    [22] = { money = 50000,  tower = "Jester" },
                    [23] = { money = 100000, tower = "Jester" },
                    [24] = { money = 250000, tower = "Baller" },
                    [25] = { money = 200000, tower = "Jester" },
                    [26] = { money = 350000, tower = "Baller" },
                    [27] = { money = 500000, tower = "Baller" },
                    [28] = { money = 350000, tower = "Jester" },
                    [29] = { money = 500000, tower = "Jester" },
                    [30] = { money = 750000, tower = "Jester" },
                }

                local cfg = stepConfig[step]
                if cfg then
                    if getCurrentMoney() >= cfg.money then
                        if not isToggled or not isRunning then return end

                        local targetData = nil
                        local waitT = tick() + 5
                        while tick() < waitT do
                            if cfg.tower == "GMK1" then targetData = getTargetData("GoldenMonkey", 1)
                            elseif cfg.tower == "GMK2" then targetData = getTargetData("GoldenMonkey", 2)
                            else targetData = getTargetData(cfg.tower, 1) end
                            if targetData then break end
                            task.wait(0.2)
                        end

                        if targetData then
                            missingDataCount = 0
                            addLog("Money " .. cfg.money .. " Upgrading " .. cfg.tower, Color3.fromRGB(50, 200, 50))
                            if performStrictUpgrade(targetData, cfg.tower, 1, cfg.money) then
                                step = step + 1
                                lastFireTime = tick()
                                if step > 30 then
                                    addLog("All specific upgrades complete. Waiting for end", Color3.fromRGB(50, 200, 50))
                                    step = 31
                                    matchCompleted = true
                                    matchCompleteTime = tick()
                                end
                            else
                                addLog(cfg.tower .. " stalled. Retrying", Color3.fromRGB(255, 80, 80))
                                lastFireTime = tick()
                            end
                        else
                            missingDataCount = missingDataCount + 1
                            addLog(cfg.tower .. " data missing. Retrying", Color3.fromRGB(255, 80, 80))
                            lastFireTime = tick()
                            if missingDataCount >= 4 then
                                missingDataCount = 0
                                addLog("Persistent desync. Forcing Retry", Color3.fromRGB(255, 50, 50))
                                forceRetry()
                                step = 1
                            end
                        end
                    end
                    return
                end
            end)

            if not ok then addLog("Loop error: " .. tostring(err), Color3.fromRGB(255, 80, 80)) end
            isProcessing = false
        end
        task.wait(0.1)
    end
end)

addLog("GUI Loaded — fully automatic", Color3.fromRGB(255, 255, 255))
