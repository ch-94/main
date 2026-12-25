-- ==========================================
-- SCRIPT LOADER — Mountains / Manor
-- ==========================================
-- SETUP:
--   1. Save the "Mecha/LMG/Void/Jester/Sparty" script as  -> manor.lua
--   2. Save the "2xGMK/Baller/Jester/PartyMan" script as  -> mountains.lua
--   3. Run this loader.
--   4. Click a button to load the corresponding script.
--   5. Selection is remembered across runs.
-- ==========================================

local Players           = game:GetService("Players")
local CoreGui           = game:GetService("CoreGui")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local lp = Players.LocalPlayer

-- ==========================================
-- CONFIG
-- ==========================================
local SCRIPT_PATHS = {
    mountains = "mountains.lua",
    manor     = "manor.lua",
}

local SELECTION_FILE = "loader_selection.txt"

-- ==========================================
-- GUI PARENT RESOLUTION
-- ==========================================
local function resolveGuiParent()
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    return CoreGui
end

-- ==========================================
-- PERSISTENCE
-- ==========================================
local function saveSelection(name)
    if type(writefile) ~= "function" then return end
    pcall(writefile, SELECTION_FILE, name or "")
end

local function loadSelection()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return nil
    end
    local ok, exists = pcall(isfile, SELECTION_FILE)
    if not ok or not exists then return nil end
    local ok2, content = pcall(readfile, SELECTION_FILE)
    if not ok2 or type(content) ~= "string" then return nil end
    content = content:gsub("%s+", "")
    if content == "mountains" or content == "manor" then
        return content
    end
    return nil
end

-- ==========================================
-- STATE
-- ==========================================
local currentScript = nil   -- "mountains" | "manor" | nil
local currentLoaded = false

-- ==========================================
-- HELPERS
-- ==========================================
local function isLoadedScriptGuiPresent()
    local function check(container)
        return container ~= nil and container:FindFirstChild("Simple2ButtonGui") ~= nil
    end
    if check(CoreGui) then return true end
    if lp and lp:FindFirstChild("PlayerGui") then
        if check(lp.PlayerGui) then return true end
    end
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and check(h) then return true end
    end
    return false
end

-- Unload the currently loaded script (find its GUI, trigger its Unload button, destroy GUI)
local function unloadLoadedScript()
    local function tryContainer(container)
        if not container then return end
        local scriptGui = container:FindFirstChild("Simple2ButtonGui")
        if not scriptGui then return end

        -- Find the loaded script's own Unload button
        local unloadBtn = nil
        for _, desc in ipairs(scriptGui:GetDescendants()) do
            if desc:IsA("TextButton") and desc.Text == "Unload" then
                unloadBtn = desc
                break
            end
        end

        if unloadBtn then
            -- Method 1: virtual mouse click at button center
            pcall(function()
                local pos = unloadBtn.AbsolutePosition + (unloadBtn.AbsoluteSize / 2)
                VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                task.wait(0.05)
                VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
            end)
            -- Method 2: fire the signal (some executors add :Fire() to signals)
            pcall(function() unloadBtn.MouseButton1Click:Fire() end)
            -- Method 3: :Click() if the executor adds it
            pcall(function() unloadBtn:Click() end)
        end

        -- Force destroy the GUI regardless
        pcall(function() scriptGui:Destroy() end)
    end

    tryContainer(CoreGui)
    if lp and lp:FindFirstChild("PlayerGui") then tryContainer(lp.PlayerGui) end
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then tryContainer(h) end
    end

    currentLoaded = false
    currentScript = nil
end

-- Load a named script
local function loadNamedScript(name)
    if not name or not SCRIPT_PATHS[name] then
        return false, "unknown script name"
    end
    local path = SCRIPT_PATHS[name]

    if type(isfile) ~= "function" then
        return false, "executor missing isfile"
    end
    if type(readfile) ~= "function" then
        return false, "executor missing readfile"
    end
    if type(loadstring) ~= "function" then
        return false, "executor missing loadstring"
    end

    local ok, exists = pcall(isfile, path)
    if not ok or not exists then
        return false, "file not found: " .. path
    end

    local ok2, content = pcall(readfile, path)
    if not ok2 or type(content) ~= "string" or content == "" then
        return false, "failed to read: " .. path
    end

    local fn, err = loadstring(content)
    if not fn then
        return false, "compile failed: " .. tostring(err)
    end

    -- Unload any existing script first
    unloadLoadedScript()

    -- Run the new script in a coroutine so its task.wait(7) doesn't block us
    task.spawn(fn)

    currentLoaded = true
    currentScript = name
    return true
end

-- ==========================================
-- CLEANUP OLD LOADER GUI
-- ==========================================
do
    local h = resolveGuiParent()
    if h then
        local old = h:FindFirstChild("ScriptLoaderGui")
        if old then old:Destroy() end
    end
    local old = CoreGui:FindFirstChild("ScriptLoaderGui")
    if old then old:Destroy() end
end

-- ==========================================
-- GUI
-- ==========================================
local gui = Instance.new("ScreenGui")
gui.Name = "ScriptLoaderGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = resolveGuiParent()

local main = Instance.new("Frame")
main.Size = UDim2.new(0, 190, 0, 108)
main.Position = UDim2.new(1, -10, 1, -10)
main.AnchorPoint = Vector2.new(1, 1)
main.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
main.BackgroundTransparency = 0.15
main.BorderSizePixel = 0
main.Active = true
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

-- Title
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 20)
title.Position = UDim2.new(0, 8, 0, 4)
title.BackgroundTransparency = 1
title.Text = "Script Loader"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = main

-- Button row
local btnRow = Instance.new("Frame")
btnRow.Size = UDim2.new(1, -16, 0, 30)
btnRow.Position = UDim2.new(0, 8, 0, 28)
btnRow.BackgroundTransparency = 1
btnRow.Parent = main

local mountainsBtn = Instance.new("TextButton")
mountainsBtn.Size = UDim2.new(0.5, -3, 1, 0)
mountainsBtn.Position = UDim2.new(0, 0, 0, 0)
mountainsBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
mountainsBtn.BorderSizePixel = 0
mountainsBtn.Text = "Mountains"
mountainsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mountainsBtn.Font = Enum.Font.GothamBold
mountainsBtn.TextSize = 12
mountainsBtn.Parent = btnRow
Instance.new("UICorner", mountainsBtn).CornerRadius = UDim.new(0, 4)

local manorBtn = Instance.new("TextButton")
manorBtn.Size = UDim2.new(0.5, -3, 1, 0)
manorBtn.Position = UDim2.new(0.5, 3, 0, 0)
manorBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
manorBtn.BorderSizePixel = 0
manorBtn.Text = "Manor"
manorBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
manorBtn.Font = Enum.Font.GothamBold
manorBtn.TextSize = 12
manorBtn.Parent = btnRow
Instance.new("UICorner", manorBtn).CornerRadius = UDim.new(0, 4)

-- Status label
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 16)
statusLabel.Position = UDim2.new(0, 8, 0, 62)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "No script selected"
statusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
statusLabel.Font = Enum.Font.Code
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = main

-- Unload button
local unloadBtn = Instance.new("TextButton")
unloadBtn.Size = UDim2.new(1, -16, 0, 22)
unloadBtn.Position = UDim2.new(0, 8, 0, 80)
unloadBtn.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
unloadBtn.BorderSizePixel = 0
unloadBtn.Text = "Unload"
unloadBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
unloadBtn.Font = Enum.Font.GothamBold
unloadBtn.TextSize = 12
unloadBtn.Parent = main
Instance.new("UICorner", unloadBtn).CornerRadius = UDim.new(0, 4)

-- ==========================================
-- VISUAL STATE
-- ==========================================
local function updateButtons()
    if currentScript == "mountains" then
        TweenService:Create(mountainsBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 180, 50)}):Play()
        TweenService:Create(manorBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50)}):Play()
        statusLabel.Text = "Loaded: Mountains"
        statusLabel.TextColor3 = Color3.fromRGB(120, 220, 120)
    elseif currentScript == "manor" then
        TweenService:Create(manorBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 180, 50)}):Play()
        TweenService:Create(mountainsBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50)}):Play()
        statusLabel.Text = "Loaded: Manor"
        statusLabel.TextColor3 = Color3.fromRGB(120, 220, 120)
    else
        TweenService:Create(mountainsBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50)}):Play()
        TweenService:Create(manorBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50)}):Play()
        statusLabel.Text = "No script selected"
        statusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
    end
end

-- ==========================================
-- SELECTION HANDLERS
-- ==========================================
local function selectScript(name)
    local ok, err = loadNamedScript(name)
    if ok then
        saveSelection(name)
        updateButtons()
    else
        statusLabel.Text = "Error: " .. tostring(err)
        statusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
    end
end

mountainsBtn.MouseButton1Click:Connect(function()
    if currentScript == "mountains" and isLoadedScriptGuiPresent() then
        return -- already loaded
    end
    selectScript("mountains")
end)

manorBtn.MouseButton1Click:Connect(function()
    if currentScript == "manor" and isLoadedScriptGuiPresent() then
        return -- already loaded
    end
    selectScript("manor")
end)

unloadBtn.MouseButton1Click:Connect(function()
    unloadLoadedScript()
    saveSelection(nil)
    updateButtons()
end)

-- ==========================================
-- DRAGGING
-- ==========================================
local dragging, dragStart, startPos
main.InputBegan:Connect(function(input)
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
-- AUTO-LOAD SAVED SELECTION ON STARTUP
-- ==========================================
task.spawn(function()
    task.wait(0.5)
    local saved = loadSelection()
    if not saved then
        updateButtons()
        return
    end

    task.wait(0.3)
    local ok, err = loadNamedScript(saved)
    if ok then
        updateButtons()
    else
        -- Failed (e.g. file missing) - show error and clear selection so next run is fresh
        statusLabel.Text = "Auto-load failed: " .. tostring(err)
        statusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
        saveSelection(nil)
        currentScript = nil
        updateButtons()
    end
end)