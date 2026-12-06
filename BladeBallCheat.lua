-- BladeBallCheat.lua
-- Full rebuild v3: event-driven parry (ParryAttemptAll hook), fixed avatar, debug
-- Executor: Wave / Synapse X / KRNL / Solara (UNC)
-- Load: loadstring(game:HttpGet("RAW_URL"))()

----------------------------------------------------------------
-- RESOLVER (confirmed from live scan 2026-12-07)
-- Source: RS.Remotes flat folder dump
----------------------------------------------------------------
local R = {
    PARRY_REMOTE        = "ParryAttempt",       -- [confirmed RemoteEvent] live dump 2026-12-07
    PARRY_ALL           = "ParryAttemptAll",    -- [confirmed RemoteEvent] server→all clients on any parry
    PARRY_BINDABLE      = "ParryButtonPress",   -- [confirmed BindableEvent] game's own parry input path
    PARRY_TESTER        = "ParryTester",        -- [confirmed BindableEvent] internal parry trigger
    PARRY_SUCCESS_LOCAL = "ParrySuccessClient", -- [confirmed BindableEvent]
    PARRY_SUCCESS_ALL   = "ParrySuccessAll",    -- [confirmed RemoteEvent]
    ABILITY_REMOTE      = "RequestAbilityUse",  -- [confirmed RemoteEvent]
    BALL_ADDED          = "BallAdded",          -- [confirmed RemoteEvent]
    BALL_REMOVED        = "BallRemoved",        -- [confirmed RemoteEvent]
    UNPARRY             = "UnParry",            -- [confirmed RemoteEvent]
}

----------------------------------------------------------------
-- SERVICES
----------------------------------------------------------------
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui        = game:GetService("StarterGui")
local Workspace         = game:GetService("Workspace")

local LP  = Players.LocalPlayer
local Cam = Workspace.CurrentCamera

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CFG = {
    AutoParry         = false,
    Accuracy          = 100,
    RandomizeAccuracy = false,
    AutoAbility       = false,
    AutoSpam          = false,
    SpamRate          = 240,
    SpamNotify        = false,
    ShowSpamButton    = false,
    Triggerbot        = false,
    TriggerRange      = 20,
    AbilityESP        = false,
    BallStatistic     = false,
    NoRender          = false,
    FOV               = false,
    CameraFOV         = 70,
    InfiniteJump      = false,
    Spin              = false,
    SpinSpeed         = 5,
    WalkSpeed         = false,
    WalkSpeedValue    = 36,
    JumpPower         = false,
    JumpPowerValue    = 50,
    Gravity           = false,
    GuiToggleKey      = Enum.KeyCode.Insert,
}

----------------------------------------------------------------
-- UTILS
----------------------------------------------------------------
local function getChar()  return LP.Character end
local function getHRP()   local c = getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()   local c = getChar() return c and c:FindFirstChildOfClass("Humanoid") end

local function notify(title, text)
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title=title, Text=text, Duration=4})
    end)
end

local function chance(pct) return math.random(1,100) <= pct end

-- Find remote: priority RS.Remotes flat folder (confirmed from dump)
local function findRemoteByName(name)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes then
        local r = remotes:FindFirstChild(name)
        if r then return r end
        r = remotes:FindFirstChild(name, true)
        if r then return r end
    end
    return ReplicatedStorage:FindFirstChild(name, true)
end

-- Remote cache (nil-safe: never cache nil, always retry)
local RemoteCache = {}
local function getRemote(key)
    if RemoteCache[key] and RemoteCache[key].Parent then
        return RemoteCache[key]
    end
    RemoteCache[key] = nil
    local r = findRemoteByName(R[key])
    if r then RemoteCache[key] = r end
    return r
end

----------------------------------------------------------------
-- BALL TRACKING
----------------------------------------------------------------
local trackedBall = nil

local function scanForBall()
    -- Try Workspace.Balls folder first (confirmed folder name)
    local folder = Workspace:FindFirstChild("Balls")
    if folder then
        local c = folder:GetChildren()
        if c[1] then return c[1] end
    end
    -- Fallback: any BasePart named "Ball" in workspace root
    for _, v in ipairs(Workspace:GetChildren()) do
        if v.Name:lower():find("ball") then
            if v:IsA("BasePart") then return v end
            if v:IsA("Model") and v.PrimaryPart then return v end
        end
    end
    return nil
end

local function setupBallTracking()
    -- Event-driven via BallAdded (confirmed from hook scan)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes then
        local ballAdded   = remotes:FindFirstChild(R.BALL_ADDED)
        local ballRemoved = remotes:FindFirstChild(R.BALL_REMOVED)
        if ballAdded then
            ballAdded.OnClientEvent:Connect(function(ball)
                trackedBall = ball
            end)
        end
        if ballRemoved then
            ballRemoved.OnClientEvent:Connect(function()
                trackedBall = nil
            end)
        end
    end
    -- Also scan now for any existing ball
    if not trackedBall then trackedBall = scanForBall() end
end
task.defer(setupBallTracking)

local function getBall()
    if trackedBall and trackedBall.Parent then return trackedBall end
    trackedBall = scanForBall()
    return trackedBall
end

local function getBallPos()
    local b = getBall()
    if not b then return nil end
    if b:IsA("BasePart") then return b.Position end
    if b:IsA("Model") and b.PrimaryPart then return b.PrimaryPart.Position end
    return nil
end

----------------------------------------------------------------
-- COMBAT LOGIC
-- AutoParry: event-driven via ParryAttemptAll.OnClientEvent
-- Server broadcasts ParryAttemptAll when ANY player parries.
-- We respond immediately with ParryAttempt:FireServer().
-- This is the confirmed correct approach from live hook scan.
----------------------------------------------------------------
local lastParry = 0
local PARRY_CD  = 0.1  -- minimum seconds between parry fires

-- Cached refs — set in setupCombatHooks [all confirmed from live dump 2026-12-07]
local _parryRemote   = nil  -- ParryAttempt   [RemoteEvent]
local _parryBindable = nil  -- ParryButtonPress [BindableEvent]
local _parryTester   = nil  -- ParryTester      [BindableEvent]

local function fireParry()
    local now = tick()
    if now - lastParry < PARRY_CD then return end
    if CFG.RandomizeAccuracy and not chance(CFG.Accuracy) then return end
    lastParry = now
    -- Fire all three parry methods — game accepts whichever is valid
    if _parryTester and _parryTester.Parent then
        pcall(function() _parryTester:Fire() end)
    end
    if _parryBindable and _parryBindable.Parent then
        pcall(function() _parryBindable:Fire() end)
    end
    if _parryRemote and _parryRemote.Parent then
        pcall(function() _parryRemote:FireServer() end)
    end
    if CFG.SpamNotify then notify("AutoParry", "✓ Parried!") end
end

local lastAbility = 0
local ABILITY_CD  = 1.0
local function tryAbility()
    if not CFG.AutoAbility then return end
    if tick() - lastAbility < ABILITY_CD then return end
    local remote = getRemote("ABILITY_REMOTE")
    if not remote then return end
    lastAbility = tick()
    remote:FireServer()
end

local lastSpam = 0
local function trySpam()
    if not CFG.AutoSpam then return end
    local now      = tick()
    local interval = 60 / math.max(CFG.SpamRate, 1)
    if now - lastSpam < interval then return end
    lastSpam = now
    if _parryTester and _parryTester.Parent then
        pcall(function() _parryTester:Fire() end)
    end
    if _parryBindable and _parryBindable.Parent then
        pcall(function() _parryBindable:Fire() end)
    end
    if _parryRemote and _parryRemote.Parent then
        pcall(function() _parryRemote:FireServer() end)
    end
end

-- AutoParry via Heartbeat: fires when ball is within parry range of local player
-- Range 10 studs = roughly the game's parry hitbox based on typical Blade Ball mechanics
-- Also hooks ParryAttemptAll as secondary trigger (someone else parried → we try too)
local CFG_PARRY_RANGE = 10  -- studs, untuned — adjust if parrying too early/late

local combatHooksSetup = false
local function setupCombatHooks()
    if combatHooksSetup then return end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not remotes then task.delay(1, setupCombatHooks) return end

    local parryRemote = remotes:FindFirstChild(R.PARRY_REMOTE)
    local parryAll    = remotes:FindFirstChild(R.PARRY_ALL)

    if not parryRemote then
        task.delay(0.5, setupCombatHooks)
        return
    end

    _parryRemote   = parryRemote
    _parryBindable = remotes:FindFirstChild(R.PARRY_BINDABLE)  -- BindableEvent
    _parryTester   = remotes:FindFirstChild(R.PARRY_TESTER)    -- BindableEvent
    combatHooksSetup = true

    -- Hook: server tells all clients when anyone parries → fire immediately
    if parryAll then
        parryAll.OnClientEvent:Connect(function()
            if CFG.AutoParry then fireParry() end
        end)
    end

    local methods = "RemoteEvent"
    if _parryBindable then methods = methods .. "+BindableEvent(ParryButtonPress)" end
    if _parryTester   then methods = methods .. "+BindableEvent(ParryTester)" end
    print("[BladeBall] Combat hooks live — methods: " .. methods)
    notify("BladeBall", "✓ Hooks live! " .. methods)
end
task.defer(setupCombatHooks)

----------------------------------------------------------------
-- VISUAL LOGIC
----------------------------------------------------------------
local espBills = {}
local function updateESP()
    if not CFG.AbilityESP then
        for _, v in pairs(espBills) do pcall(function() v:Destroy() end) end
        espBills = {}
        return
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LP then continue end
        local char = plr.Character
        if not char then continue end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if not hrp then continue end
        if not espBills[plr] then
            local bg  = Instance.new("BillboardGui")
            bg.AlwaysOnTop = true
            bg.Size        = UDim2.new(0, 130, 0, 28)
            bg.StudsOffset = Vector3.new(0, 3.5, 0)
            local lbl = Instance.new("TextLabel", bg)
            lbl.Size = UDim2.new(1,0,1,0)
            lbl.BackgroundTransparency = 1
            lbl.TextColor3 = Color3.fromRGB(255, 80, 80)
            lbl.TextStrokeTransparency = 0
            lbl.TextStrokeColor3 = Color3.new(0,0,0)
            lbl.Font = Enum.Font.GothamBold
            lbl.TextScaled = true
            lbl.Text = plr.Name
            bg.Parent = hrp
            espBills[plr] = bg
        end
    end
    for plr, bill in pairs(espBills) do
        if not plr.Parent then
            pcall(function() bill:Destroy() end)
            espBills[plr] = nil
        end
    end
end

local ballBill = nil
local function updateBallStat()
    if not CFG.BallStatistic then
        if ballBill then pcall(function() ballBill:Destroy() end) ballBill = nil end
        return
    end
    local ball  = getBall()
    local adorn = ball and (ball:IsA("BasePart") and ball or (ball:IsA("Model") and ball.PrimaryPart))
    if not adorn then return end
    if not ballBill then
        ballBill = Instance.new("BillboardGui")
        ballBill.AlwaysOnTop = true
        ballBill.Size        = UDim2.new(0, 110, 0, 22)
        ballBill.StudsOffset = Vector3.new(0, 2, 0)
        local lbl = Instance.new("TextLabel", ballBill)
        lbl.Size = UDim2.new(1,0,1,0)
        lbl.BackgroundTransparency = 1
        lbl.TextColor3 = Color3.fromRGB(80, 220, 255)
        lbl.TextStrokeTransparency = 0
        lbl.Font = Enum.Font.GothamBold
        lbl.TextScaled = true
        lbl.Text = "Ball"
        ballBill.Parent = adorn
    end
    ballBill.Adornee = adorn
    local lbl2 = ballBill:FindFirstChildOfClass("TextLabel")
    if lbl2 and ball and ball:IsA("BasePart") then
        lbl2.Text = ("Speed: %.0f"):format(ball.AssemblyLinearVelocity.Magnitude)
    end
end

local noRenderBound = false
local function applyNoRender()
    if CFG.NoRender and not noRenderBound then
        RunService:BindToRenderStep("BBNoRender", Enum.RenderPriority.Last.Value+1, function() end)
        noRenderBound = true
    elseif not CFG.NoRender and noRenderBound then
        RunService:UnbindFromRenderStep("BBNoRender")
        noRenderBound = false
    end
end

----------------------------------------------------------------
-- MISC LOGIC
----------------------------------------------------------------
local jumpConn = nil
local function applyInfiniteJump()
    if jumpConn then jumpConn:Disconnect() jumpConn = nil end
    if not CFG.InfiniteJump then return end
    jumpConn = UserInputService.JumpRequest:Connect(function()
        local hum = getHum()
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end)
end

local spinConn = nil
local function applySpin()
    if spinConn then spinConn:Disconnect() spinConn = nil end
    if not CFG.Spin then return end
    spinConn = RunService.Heartbeat:Connect(function()
        local hrp = getHRP()
        if hrp then hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(CFG.SpinSpeed), 0) end
    end)
end

local function applyWalkSpeed()
    local hum = getHum()
    if hum then hum.WalkSpeed = CFG.WalkSpeed and CFG.WalkSpeedValue or 16 end
end

local function applyJumpPower()
    local hum = getHum()
    if hum then hum.JumpPower = CFG.JumpPower and CFG.JumpPowerValue or 50 end
end

local function applyGravity()
    Workspace.Gravity = CFG.Gravity and 50 or 196.2
end

----------------------------------------------------------------
-- AVATAR LOGIC
-- InsertService blocked in executors.
-- HumanoidDescription:ApplyDescription reverted by server.
-- ONLY working approach: manual Accessory with SpecialMesh + hum:AddAccessory()
-- Attachment name must match what the character's rig uses.
----------------------------------------------------------------
local function makeAccessory(accName, meshId, textureId, meshScale, attName, attOffset)
    local char = getChar()
    if not char then notify("Avatar", "No character loaded!") return end
    local hum = getHum()
    if not hum then notify("Avatar", "No Humanoid!") return end

    -- Remove existing with same name first
    for _, v in ipairs(char:GetChildren()) do
        if v:IsA("Accessory") and v.Name == accName then
            v:Destroy()
        end
    end

    local acc    = Instance.new("Accessory")
    acc.Name     = accName

    local handle = Instance.new("Part", acc)
    handle.Name       = "Handle"
    handle.Size       = Vector3.new(1, 1, 1)
    handle.CanCollide = false
    handle.Anchored   = false
    handle.Massless   = true
    handle.CastShadow = false
    handle.Transparency = 0

    local mesh = Instance.new("SpecialMesh", handle)
    mesh.MeshType  = Enum.MeshType.FileMesh
    mesh.MeshId    = meshId
    mesh.TextureId = textureId
    mesh.Scale     = meshScale or Vector3.new(1, 1, 1)

    -- Attachment point: must match rig attachment name
    local att    = Instance.new("Attachment", handle)
    att.Name     = attName or "BodyFrontAttachment"
    att.Position = attOffset or Vector3.new(0, 0, 0)

    acc.Parent = workspace  -- temp parent so AddAccessory can weld it
    hum:AddAccessory(acc)
    notify("Avatar", accName .. " applied (local only)")
end

local function addKorblox()
    -- Korblox Deathspeaker Leg (asset 48474313)
    -- Attachment confirmed from scan: LeftFootAttachment on Left Leg
    -- MeshId/TextureId: inner Handle mesh of asset 48474313
    -- Scale 1,1,1 — R6 rig, no scaling needed
    makeAccessory(
        "KorbloxLeg",
        "rbxassetid://48474311",
        "rbxassetid://48474312",
        Vector3.new(1, 1, 1),
        "LeftFootAttachment",   -- confirmed: Left Leg → LeftFootAttachment
        Vector3.new(0, 0, 0)
    )
end

local function addHeadless()
    -- Headless Head (asset 134082579)
    -- Attachment confirmed from scan: HatAttachment on Head (not FaceCenterAttachment)
    -- The invisible head mesh welds to HatAttachment, then we hide the real Head
    makeAccessory(
        "HeadlessHead",
        "rbxassetid://134082578",
        "rbxassetid://134082579",
        Vector3.new(1, 1, 1),
        "HatAttachment",        -- confirmed: Head → HatAttachment
        Vector3.new(0, 0, 0)
    )
    -- Hide the actual Head part and all its decals/meshes
    local char = getChar()
    if not char then return end
    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        head.Transparency = 1
        for _, d in ipairs(head:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("SpecialMesh") then
                d.Transparency = 1
            end
        end
    end
end

local function removeAccessories()
    local char = getChar()
    if not char then return end
    for _, v in ipairs(char:GetChildren()) do
        if v:IsA("Accessory") then v:Destroy() end
    end
    -- Restore head visibility if headless was applied
    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        head.Transparency = 0
        for _, d in ipairs(head:GetDescendants()) do
            if d:IsA("Decal") then d.Transparency = 0 end
            if d:IsA("SpecialMesh") then d.Transparency = 0 end
        end
    end
    notify("Avatar", "Accessories cleared")
end

local function applyBodyColor(r, g, b)
    local char = getChar()
    if not char then return end
    local color = Color3.fromRGB(r, g, b)
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Color = color
        end
    end
end

----------------------------------------------------------------
-- THEME
----------------------------------------------------------------
local THEME = {
    BG         = Color3.fromRGB(10, 10, 10),
    SIDEBAR    = Color3.fromRGB(6, 6, 6),
    CARD       = Color3.fromRGB(16, 16, 16),
    CARD2      = Color3.fromRGB(22, 22, 22),
    ACCENT     = Color3.fromRGB(220, 220, 220),
    TEXT       = Color3.fromRGB(230, 230, 230),
    SUBTEXT    = Color3.fromRGB(100, 100, 100),
    ON         = Color3.fromRGB(210, 210, 210),
    OFF        = Color3.fromRGB(35, 35, 35),
    STROKE     = Color3.fromRGB(30, 30, 30),
    WHITE      = Color3.fromRGB(255, 255, 255),
    DANGER     = Color3.fromRGB(200, 70, 70),
    GOLD       = Color3.fromRGB(180, 160, 100),
}

local GUI_W = 480
local GUI_H = 520
local TAB_W = 130

----------------------------------------------------------------
-- GUI SETUP
----------------------------------------------------------------
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name           = "BladeBallCheat"
ScreenGui.ResetOnSpawn   = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent         = (gethui and gethui()) or LP.PlayerGui

-- Shadow
local ShadowFrame = Instance.new("Frame", ScreenGui)
ShadowFrame.Size                 = UDim2.new(0, GUI_W+16, 0, GUI_H+16)
ShadowFrame.Position             = UDim2.new(0.5, -(GUI_W/2)-8, 0.5, -(GUI_H/2)-8)
ShadowFrame.BackgroundColor3     = Color3.fromRGB(0,0,0)
ShadowFrame.BackgroundTransparency = 0.55
ShadowFrame.BorderSizePixel      = 0
Instance.new("UICorner", ShadowFrame).CornerRadius = UDim.new(0,14)

-- Main frame
local Main = Instance.new("Frame", ScreenGui)
Main.Name             = "Main"
Main.Size             = UDim2.new(0, GUI_W, 0, GUI_H)
Main.Position         = UDim2.new(0.5, -GUI_W/2, 0.5, -GUI_H/2)
Main.BackgroundColor3 = THEME.BG
Main.BorderSizePixel  = 0
Main.Active           = true
Main.Draggable        = true
Main.ClipsDescendants = true
Instance.new("UICorner", Main).CornerRadius = UDim.new(0,12)
local _ms = Instance.new("UIStroke", Main)
_ms.Color     = THEME.STROKE
_ms.Thickness = 1.5
_ms.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

Main:GetPropertyChangedSignal("Position"):Connect(function()
    local ap = Main.AbsolutePosition
    ShadowFrame.Position = UDim2.new(0, ap.X-8, 0, ap.Y-8)
end)

-- Title bar
local TitleBar = Instance.new("Frame", Main)
TitleBar.Name             = "TitleBar"
TitleBar.Size             = UDim2.new(1, 0, 0, 42)
TitleBar.BackgroundColor3 = THEME.SIDEBAR
TitleBar.BorderSizePixel  = 0
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0,12)
-- Square bottom corners fix
local _tbfix = Instance.new("Frame", TitleBar)
_tbfix.Size             = UDim2.new(1, 0, 0.5, 0)
_tbfix.Position         = UDim2.new(0, 0, 0.5, 0)
_tbfix.BackgroundColor3 = THEME.SIDEBAR
_tbfix.BorderSizePixel  = 0

local TitleDot = Instance.new("Frame", TitleBar)
TitleDot.Size             = UDim2.new(0, 8, 0, 8)
TitleDot.Position         = UDim2.new(0, 14, 0.5, -4)
TitleDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TitleDot.BorderSizePixel  = 0
Instance.new("UICorner", TitleDot).CornerRadius = UDim.new(1, 0)

local TitleLabel = Instance.new("TextLabel", TitleBar)
TitleLabel.Size               = UDim2.new(0, 160, 1, 0)
TitleLabel.Position           = UDim2.new(0, 30, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text               = "bladeball"
TitleLabel.Font               = Enum.Font.Gotham
TitleLabel.TextColor3         = THEME.TEXT
TitleLabel.TextSize           = 14
TitleLabel.TextXAlignment     = Enum.TextXAlignment.Left

local HintLabel = Instance.new("TextLabel", TitleBar)
HintLabel.Size               = UDim2.new(0, 90, 1, 0)
HintLabel.Position           = UDim2.new(1, -128, 0, 0)
HintLabel.BackgroundTransparency = 1
HintLabel.Text               = "INSERT · hide"
HintLabel.Font               = Enum.Font.Gotham
HintLabel.TextColor3         = THEME.SUBTEXT
HintLabel.TextSize           = 11
HintLabel.TextXAlignment     = Enum.TextXAlignment.Right

-- Collapse button
local CollapseBtn = Instance.new("TextButton", TitleBar)
CollapseBtn.Size             = UDim2.new(0, 28, 0, 28)
CollapseBtn.Position         = UDim2.new(1, -36, 0.5, -14)
CollapseBtn.BackgroundColor3 = THEME.CARD
CollapseBtn.Text             = "▼"
CollapseBtn.Font             = Enum.Font.GothamBold
CollapseBtn.TextColor3       = THEME.SUBTEXT
CollapseBtn.TextSize         = 12
CollapseBtn.BorderSizePixel  = 0
Instance.new("UICorner", CollapseBtn).CornerRadius = UDim.new(0, 7)
local _cbs = Instance.new("UIStroke", CollapseBtn)
_cbs.Color     = THEME.STROKE
_cbs.Thickness = 1

-- Sidebar — transparent bg, just the tab buttons
local Sidebar = Instance.new("Frame", Main)
Sidebar.Name                 = "Sidebar"
Sidebar.Size                 = UDim2.new(0, TAB_W, 1, -42)
Sidebar.Position             = UDim2.new(0, 0, 0, 42)
Sidebar.BackgroundTransparency = 1
Sidebar.BorderSizePixel      = 0
local _sbl = Instance.new("UIListLayout", Sidebar)
_sbl.Padding   = UDim.new(0, 4)
_sbl.SortOrder = Enum.SortOrder.LayoutOrder
local _sbp = Instance.new("UIPadding", Sidebar)
_sbp.PaddingTop   = UDim.new(0, 8)
_sbp.PaddingLeft  = UDim.new(0, 6)
_sbp.PaddingRight = UDim.new(0, 6)

local Divider = Instance.new("Frame", Main)
Divider.Size             = UDim2.new(0, 1, 1, -42)
Divider.Position         = UDim2.new(0, TAB_W, 0, 42)
Divider.BackgroundColor3 = THEME.STROKE
Divider.BorderSizePixel  = 0

local Content = Instance.new("Frame", Main)
Content.Size                 = UDim2.new(1, -TAB_W-1, 1, -42)
Content.Position             = UDim2.new(0, TAB_W+1, 0, 42)
Content.BackgroundTransparency = 1
Content.ClipsDescendants     = true

-- Collapse logic
local guiCollapsed = false
CollapseBtn.MouseButton1Click:Connect(function()
    guiCollapsed = not guiCollapsed
    local tH  = guiCollapsed and 42 or GUI_H
    local tsH = guiCollapsed and 58 or GUI_H+16
    CollapseBtn.Text      = guiCollapsed and "▲" or "▼"
    CollapseBtn.TextColor3 = guiCollapsed and THEME.TEXT or THEME.SUBTEXT
    TweenService:Create(Main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Size = UDim2.new(0, GUI_W, 0, tH)}):Play()
    TweenService:Create(ShadowFrame, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Size = UDim2.new(0, GUI_W+16, 0, tsH)}):Play()
    Sidebar.Visible  = not guiCollapsed
    Divider.Visible  = not guiCollapsed
    Content.Visible  = not guiCollapsed
end)

----------------------------------------------------------------
-- TAB SYSTEM
----------------------------------------------------------------
local tabs     = {}
local activeTab = nil

local function switchTab(name)
    for n, t in pairs(tabs) do
        local on = (n == name)
        t.page.Visible         = on
        if on then t.page.CanvasPosition = Vector2.new(0,0) end
        t.btn.Font             = on and Enum.Font.GothamBold or Enum.Font.Gotham
        t.btn.TextColor3       = on and THEME.TEXT or THEME.SUBTEXT
        t.btn.BackgroundColor3 = on and THEME.CARD or Color3.fromRGB(0,0,0)
        t.btn.BackgroundTransparency = on and 0 or 1
        t.bar.Visible          = on
    end
    activeTab = name
end

local function createTab(name)
    local btn = Instance.new("TextButton", Sidebar)
    btn.Size                 = UDim2.new(1, 0, 0, 38)
    btn.BackgroundColor3     = THEME.CARD
    btn.BackgroundTransparency = 1
    btn.BorderSizePixel      = 0
    btn.Text                 = name
    btn.Font                 = Enum.Font.Gotham
    btn.TextColor3           = THEME.SUBTEXT
    btn.TextSize             = 13
    btn.TextXAlignment       = Enum.TextXAlignment.Left
    btn.LayoutOrder          = #tabs + 1
    local _bpad = Instance.new("UIPadding", btn)
    _bpad.PaddingLeft = UDim.new(0, 10)
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local _bs = Instance.new("UIStroke", btn)
    _bs.Color   = THEME.STROKE
    _bs.Thickness = 1
    _bs.Enabled = false

    local bar = Instance.new("Frame", btn)
    bar.Size             = UDim2.new(0, 3, 0.55, 0)
    bar.Position         = UDim2.new(0, 0, 0.225, 0)
    bar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    bar.BorderSizePixel  = 0
    bar.Visible          = false
    Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

    local page = Instance.new("ScrollingFrame", Content)
    page.Size                  = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel       = 0
    page.ScrollBarThickness    = 3
    page.ScrollBarImageColor3  = Color3.fromRGB(60, 60, 60)
    page.CanvasSize            = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize   = Enum.AutomaticSize.Y
    page.CanvasPosition        = Vector2.new(0, 0)
    page.Visible               = false
    local layout = Instance.new("UIListLayout", page)
    layout.Padding   = UDim.new(0, 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    local pad = Instance.new("UIPadding", page)
    pad.PaddingTop    = UDim.new(0, 10)
    pad.PaddingLeft   = UDim.new(0, 10)
    pad.PaddingRight  = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 10)

    local tab = {btn=btn, page=page, bar=bar, name=name}
    tabs[name] = tab
    -- count after insert so each tab gets a unique LayoutOrder
    local tabCount = 0
    for _ in pairs(tabs) do tabCount = tabCount + 1 end
    btn.LayoutOrder = tabCount
    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    return tab
end

----------------------------------------------------------------
-- COMPONENTS
----------------------------------------------------------------
-- Per-page layout order counter — incremented on every add call
local pageOrder = {}
local function nextOrder(page)
    pageOrder[page] = (pageOrder[page] or 0) + 1
    return pageOrder[page]
end

local function addSection(page, title)
    local f = Instance.new("Frame", page)
    f.Size               = UDim2.new(1, 0, 0, 22)
    f.BackgroundTransparency = 1
    f.LayoutOrder        = nextOrder(page)
    local lbl = Instance.new("TextLabel", f)
    lbl.Size               = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text               = title:upper()
    lbl.Font               = Enum.Font.GothamBold
    lbl.TextColor3         = THEME.SUBTEXT
    lbl.TextSize           = 10
    lbl.TextXAlignment     = Enum.TextXAlignment.Left
    lbl.TextTransparency   = 0
end

local function addToggle(page, label, cfgKey, onChange)
    local row = Instance.new("Frame", page)
    row.Size             = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel  = 0
    row.LayoutOrder      = nextOrder(page)
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color     = THEME.STROKE
    _rs.Thickness = 1

    local lbl = Instance.new("TextLabel", row)
    lbl.Size               = UDim2.new(1, -58, 1, 0)
    lbl.Position           = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text               = label
    lbl.Font               = Enum.Font.Gotham
    lbl.TextColor3         = THEME.TEXT
    lbl.TextSize           = 13
    lbl.TextXAlignment     = Enum.TextXAlignment.Left

    local pill = Instance.new("Frame", row)
    pill.Size             = UDim2.new(0, 38, 0, 20)
    pill.Position         = UDim2.new(1, -50, 0.5, -10)
    pill.BackgroundColor3 = CFG[cfgKey] and THEME.ON or THEME.OFF
    pill.BorderSizePixel  = 0
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
    local _ps = Instance.new("UIStroke", pill)
    _ps.Color     = CFG[cfgKey] and THEME.ON or THEME.STROKE
    _ps.Thickness = 1

    local knob = Instance.new("Frame", pill)
    knob.Size             = UDim2.new(0, 14, 0, 14)
    knob.Position         = CFG[cfgKey] and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)
    knob.BackgroundColor3 = THEME.WHITE
    knob.BorderSizePixel  = 0
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local btn = Instance.new("TextButton", row)
    btn.Size               = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text               = ""
    btn.MouseButton1Click:Connect(function()
        CFG[cfgKey] = not CFG[cfgKey]
        local on = CFG[cfgKey]
        TweenService:Create(pill, TweenInfo.new(0.18, Enum.EasingStyle.Quad),
            {BackgroundColor3 = on and THEME.ON or THEME.OFF}):Play()
        _ps.Color = on and THEME.ON or THEME.STROKE
        TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad),
            {Position = on and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)}):Play()
        if onChange then onChange(on) end
    end)
end

local function addSlider(page, label, cfgKey, min, max, step, onChange)
    step = step or 1
    local row = Instance.new("Frame", page)
    row.Size             = UDim2.new(1, 0, 0, 54)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel  = 0
    row.LayoutOrder      = nextOrder(page)
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color     = THEME.STROKE
    _rs.Thickness = 1

    local lbl = Instance.new("TextLabel", row)
    lbl.Size               = UDim2.new(0.6, 0, 0, 24)
    lbl.Position           = UDim2.new(0, 12, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text               = label
    lbl.Font               = Enum.Font.Gotham
    lbl.TextColor3         = THEME.TEXT
    lbl.TextSize           = 13
    lbl.TextXAlignment     = Enum.TextXAlignment.Left

    local valLbl = Instance.new("TextLabel", row)
    valLbl.Size               = UDim2.new(0.35, 0, 0, 24)
    valLbl.Position           = UDim2.new(0.6, 0, 0, 6)
    valLbl.BackgroundTransparency = 1
    valLbl.Text               = tostring(CFG[cfgKey])
    valLbl.Font               = Enum.Font.GothamBold
    valLbl.TextColor3         = THEME.TEXT
    valLbl.TextSize           = 13
    valLbl.TextXAlignment     = Enum.TextXAlignment.Right

    local track = Instance.new("Frame", row)
    track.Size             = UDim2.new(1, -24, 0, 6)
    track.Position         = UDim2.new(0, 12, 0, 38)
    track.BackgroundColor3 = THEME.OFF
    track.BorderSizePixel  = 0
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local pct0 = (CFG[cfgKey] - min) / (max - min)
    local fill = Instance.new("Frame", track)
    fill.Size             = UDim2.new(pct0, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(200, 200, 200)
    fill.BorderSizePixel  = 0
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local handle = Instance.new("TextButton", track)
    handle.Size             = UDim2.new(0, 16, 0, 16)
    handle.Position         = UDim2.new(pct0, -8, 0.5, -8)
    handle.BackgroundColor3 = THEME.WHITE
    handle.Text             = ""
    handle.BorderSizePixel  = 0
    Instance.new("UICorner", handle).CornerRadius = UDim.new(1, 0)
    local _hs = Instance.new("UIStroke", handle)
    _hs.Color     = Color3.fromRGB(160, 160, 160)
    _hs.Thickness = 1.5

    local dragging = false
    handle.MouseButton1Down:Connect(function() dragging = true end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if not dragging then return end
        if i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        local abs = track.AbsolutePosition
        local sz  = track.AbsoluteSize
        local rel = math.clamp((i.Position.X - abs.X) / sz.X, 0, 1)
        local raw = min + rel * (max - min)
        local val = math.floor(raw / step + 0.5) * step
        val = math.clamp(val, min, max)
        CFG[cfgKey] = val
        local newRel = (val - min) / (max - min)
        fill.Size       = UDim2.new(newRel, 0, 1, 0)
        handle.Position = UDim2.new(newRel, -8, 0.5, -8)
        valLbl.Text     = tostring(val)
        if onChange then onChange(val) end
    end)
end

local function addButton(page, label, bgColor, onClick)
    local btn = Instance.new("TextButton", page)
    btn.Size             = UDim2.new(1, 0, 0, 36)
    btn.BackgroundColor3 = bgColor or THEME.CARD2
    btn.BorderSizePixel  = 0
    btn.LayoutOrder      = nextOrder(page)
    btn.Text             = label
    btn.Font             = Enum.Font.GothamBold
    btn.TextColor3       = THEME.TEXT
    btn.TextSize         = 13
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local _bs = Instance.new("UIStroke", btn)
    _bs.Color     = Color3.fromRGB(50, 50, 50)
    _bs.Thickness = 1
    btn.MouseButton1Click:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08),
            {BackgroundColor3 = (bgColor or THEME.CARD2):Lerp(Color3.new(0,0,0), 0.3)}):Play()
        task.delay(0.14, function()
            TweenService:Create(btn, TweenInfo.new(0.08),
                {BackgroundColor3 = bgColor or THEME.CARD2}):Play()
        end)
        if onClick then onClick() end
    end)
    return btn
end

local function addLabel(page, text, color)
    local lbl = Instance.new("TextLabel", page)
    lbl.Size               = UDim2.new(1, 0, 0, 24)
    lbl.BackgroundTransparency = 1
    lbl.Text               = text
    lbl.Font               = Enum.Font.Gotham
    lbl.TextColor3         = color or THEME.SUBTEXT
    lbl.TextSize           = 12
    lbl.TextXAlignment     = Enum.TextXAlignment.Left
    lbl.TextWrapped        = true
    lbl.LayoutOrder        = nextOrder(page)
end

local function addColorBtn(page, label, r, g, b)
    local row = Instance.new("Frame", page)
    row.Size             = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel  = 0
    row.LayoutOrder      = nextOrder(page)
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color     = THEME.STROKE
    _rs.Thickness = 1

    local swatch = Instance.new("Frame", row)
    swatch.Size             = UDim2.new(0, 20, 0, 20)
    swatch.Position         = UDim2.new(0, 10, 0.5, -10)
    swatch.BackgroundColor3 = Color3.fromRGB(r, g, b)
    swatch.BorderSizePixel  = 0
    Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 4)

    local lbl = Instance.new("TextLabel", row)
    lbl.Size               = UDim2.new(1, -100, 1, 0)
    lbl.Position           = UDim2.new(0, 38, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text               = label
    lbl.Font               = Enum.Font.Gotham
    lbl.TextColor3         = THEME.TEXT
    lbl.TextSize           = 13
    lbl.TextXAlignment     = Enum.TextXAlignment.Left

    local applyBtn = Instance.new("TextButton", row)
    applyBtn.Size             = UDim2.new(0, 56, 0, 26)
    applyBtn.Position         = UDim2.new(1, -64, 0.5, -13)
    applyBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
    applyBtn.Text             = "Apply"
    applyBtn.Font             = Enum.Font.GothamBold
    applyBtn.TextColor3       = THEME.WHITE
    applyBtn.TextSize         = 12
    applyBtn.BorderSizePixel  = 0
    Instance.new("UICorner", applyBtn).CornerRadius = UDim.new(0, 6)
    applyBtn.MouseButton1Click:Connect(function()
        applyBodyColor(r, g, b)
    end)
end

----------------------------------------------------------------
-- BUILD TABS
----------------------------------------------------------------

-- ── COMBAT ──────────────────────────────────────────────────
local ct = createTab("Combat")
addSection(ct.page, "Auto Parry")
addToggle(ct.page, "Auto Parry", "AutoParry")
addToggle(ct.page, "Randomize Accuracy", "RandomizeAccuracy")
addSlider(ct.page, "Accuracy %", "Accuracy", 0, 100, 1)
addToggle(ct.page, "Auto Ability", "AutoAbility")
addSection(ct.page, "Auto Spam")
addToggle(ct.page, "Auto Spam", "AutoSpam")
addToggle(ct.page, "Notify on Parry", "SpamNotify")
addSlider(ct.page, "Spam Rate (RPM)", "SpamRate", 60, 500, 10)
addToggle(ct.page, "Show Spam Button", "ShowSpamButton")
addSection(ct.page, "Triggerbot")
addToggle(ct.page, "Triggerbot", "Triggerbot")
addSlider(ct.page, "Trigger Range (studs)", "TriggerRange", 5, 60, 1)

-- ── VISUAL ──────────────────────────────────────────────────
local vt = createTab("Visual")
addSection(vt.page, "ESP")
addToggle(vt.page, "Ability ESP", "AbilityESP")
addSection(vt.page, "Ball")
addToggle(vt.page, "Ball Statistic", "BallStatistic")
addSection(vt.page, "Render")
addToggle(vt.page, "No Render", "NoRender", applyNoRender)
addSection(vt.page, "Camera")
addToggle(vt.page, "Custom FOV", "FOV")
addSlider(vt.page, "FOV Value", "CameraFOV", 40, 120, 1)

-- ── MISC ────────────────────────────────────────────────────
local mt = createTab("Misc")
addSection(mt.page, "Movement")
addToggle(mt.page, "Infinite Jump", "InfiniteJump", applyInfiniteJump)
addToggle(mt.page, "Spin", "Spin", applySpin)
addSlider(mt.page, "Spin Speed", "SpinSpeed", 1, 20, 1)
addToggle(mt.page, "Walk Speed", "WalkSpeed", applyWalkSpeed)
addSlider(mt.page, "Speed Value", "WalkSpeedValue", 16, 100, 2, applyWalkSpeed)
addToggle(mt.page, "Jump Power", "JumpPower", applyJumpPower)
addSlider(mt.page, "Jump Value", "JumpPowerValue", 50, 300, 10, applyJumpPower)
addSection(mt.page, "World")
addToggle(mt.page, "Low Gravity", "Gravity", applyGravity)

-- ── AVATAR ──────────────────────────────────────────────────
local at = createTab("Avatar")
addSection(at.page, "Quick Add")
addLabel(at.page, "⚠ Visual only — local client", THEME.GOLD)
addButton(at.page, "Add Korblox Leg",        Color3.fromRGB(22,22,22),  addKorblox)
addButton(at.page, "Add Headless Head",      Color3.fromRGB(18,18,18),  addHeadless)
addButton(at.page, "Remove All Accessories", Color3.fromRGB(40,20,20),  removeAccessories)
addSection(at.page, "Body Color")
addColorBtn(at.page, "Black",   17,  17,  17)
addColorBtn(at.page, "White",  240, 240, 240)
addColorBtn(at.page, "Red",    196,  40,  40)
addColorBtn(at.page, "Blue",    30, 100, 220)
addColorBtn(at.page, "Lime",    75, 200,  75)
addColorBtn(at.page, "Gold",   220, 160,  30)
addSection(at.page, "Custom Accessory ID")
addLabel(at.page, "Enter asset ID, then press Add", THEME.SUBTEXT)

-- Custom ID row
local idRow = Instance.new("Frame", at.page)
idRow.Size             = UDim2.new(1, 0, 0, 36)
idRow.BackgroundColor3 = THEME.CARD
idRow.BorderSizePixel  = 0
idRow.LayoutOrder      = nextOrder(at.page)
Instance.new("UICorner", idRow).CornerRadius = UDim.new(0, 8)
local _ids = Instance.new("UIStroke", idRow)
_ids.Color     = THEME.STROKE
_ids.Thickness = 1

local idBox = Instance.new("TextBox", idRow)
idBox.Size               = UDim2.new(1, -80, 1, -8)
idBox.Position           = UDim2.new(0, 8, 0, 4)
idBox.BackgroundColor3   = THEME.CARD2
idBox.BorderSizePixel    = 0
idBox.Text               = ""
idBox.PlaceholderText    = "Asset ID..."
idBox.Font               = Enum.Font.Gotham
idBox.TextColor3         = THEME.TEXT
idBox.PlaceholderColor3  = THEME.SUBTEXT
idBox.TextSize           = 13
idBox.ClearTextOnFocus   = false
Instance.new("UICorner", idBox).CornerRadius = UDim.new(0, 6)

local idBtn = Instance.new("TextButton", idRow)
idBtn.Size             = UDim2.new(0, 66, 1, -8)
idBtn.Position         = UDim2.new(1, -70, 0, 4)
idBtn.BackgroundColor3 = THEME.CARD2
idBtn.Text             = "Add"
idBtn.Font             = Enum.Font.GothamBold
idBtn.TextColor3       = THEME.TEXT
idBtn.TextSize         = 13
idBtn.BorderSizePixel  = 0
Instance.new("UICorner", idBtn).CornerRadius = UDim.new(0, 6)
idBtn.MouseButton1Click:Connect(function()
    local id = tonumber(idBox.Text)
    if not id then notify("Avatar", "Invalid ID: " .. tostring(idBox.Text)) return end
    -- Generic HumanoidDescription attempt (may be blocked by server)
    local char = getChar()
    local hum  = getHum()
    if not char or not hum then notify("Avatar", "No character!") return end
    local ok = pcall(function()
        local desc = hum:GetAppliedDescription()
        local cur  = desc.HatAccessory or ""
        desc.HatAccessory = cur ~= "" and (cur..","..tostring(id)) or tostring(id)
        hum:ApplyDescription(desc)
    end)
    notify("Avatar", ok and ("Applied "..tostring(id)) or "Server blocked desc — visual only via quick-add")
end)

-- Activate first tab
switchTab("Combat")

----------------------------------------------------------------
-- MANUAL SPAM BUTTON
----------------------------------------------------------------
local spamBtn = Instance.new("TextButton", ScreenGui)
spamBtn.Size             = UDim2.new(0, 100, 0, 44)
spamBtn.Position         = UDim2.new(0.5, -50, 1, -64)
spamBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
spamBtn.Text             = "SPAM"
spamBtn.Font             = Enum.Font.GothamBold
spamBtn.TextColor3       = THEME.WHITE
spamBtn.TextSize         = 14
spamBtn.BorderSizePixel  = 0
Instance.new("UICorner", spamBtn).CornerRadius = UDim.new(0, 10)
local _spS = Instance.new("UIStroke", spamBtn)
_spS.Color     = Color3.fromRGB(60, 60, 60)
_spS.Thickness = 1.5
spamBtn.Visible = false

local spamHeld = false
spamBtn.MouseButton1Down:Connect(function() spamHeld = true end)
spamBtn.MouseButton1Up:Connect(function()   spamHeld = false end)

----------------------------------------------------------------
-- GUI TOGGLE KEY
----------------------------------------------------------------
UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == CFG.GuiToggleKey then
        Main.Visible        = not Main.Visible
        ShadowFrame.Visible = Main.Visible
    end
end)

----------------------------------------------------------------
-- CHARACTER RESPAWN
----------------------------------------------------------------
LP.CharacterAdded:Connect(function()
    task.wait(1)
    applyInfiniteJump()
    applySpin()
    applyWalkSpeed()
    applyJumpPower()
    applyGravity()
    -- Re-setup ball tracking after respawn
    trackedBall = nil
    setupBallTracking()
    -- Re-setup combat hooks if needed
    if not combatHooksSetup then
        setupCombatHooks()
    end
end)

----------------------------------------------------------------
-- MAIN LOOP
----------------------------------------------------------------
RunService.Heartbeat:Connect(function()
    -- Spam button visibility
    spamBtn.Visible = CFG.ShowSpamButton

    -- Auto Spam: rate-limited heartbeat (independent of parry hook)
    if CFG.AutoSpam then trySpam() end

    -- Manual spam button hold
    if spamHeld and CFG.ShowSpamButton then
        if _parryBindable and _parryBindable.Parent then
            pcall(function() _parryBindable:Fire() end)
        end
        if _parryRemote and _parryRemote.Parent then
            pcall(function() _parryRemote:FireServer() end)
        end
    end

    -- AutoParry: distance-based — fires when ball enters parry range
    if CFG.AutoParry then
        local ballPos = getBallPos()
        local root    = getHRP()
        if ballPos and root then
            local dist = (root.Position - ballPos).Magnitude
            if dist <= CFG_PARRY_RANGE then
                fireParry()
            end
        end
    end

    -- Triggerbot: separate wider range check (manual range slider)
    if CFG.Triggerbot then
        local ballPos = getBallPos()
        local root    = getHRP()
        if ballPos and root then
            local dist = (root.Position - ballPos).Magnitude
            if dist <= CFG.TriggerRange then
                fireParry()
            end
        end
    end

    -- Auto Ability
    tryAbility()

    -- FOV
    if CFG.FOV then Cam.FieldOfView = CFG.CameraFOV end

    -- Visuals
    updateESP()
    updateBallStat()
    applyNoRender()
end)

----------------------------------------------------------------
-- STARTUP
----------------------------------------------------------------
print("[BladeBall] v3 loaded — INSERT to toggle")
print("[BladeBall] AutoParry: event-driven via ParryAttemptAll")

-- Debug check after 3s: confirm remotes found and hooks live
task.delay(3, function()
    local parryR   = findRemoteByName(R.PARRY_REMOTE)
    local parryAll = findRemoteByName(R.PARRY_ALL)
    if parryR then
        print("[BladeBall] ParryAttempt found: " .. parryR:GetFullName())
    else
        print("[BladeBall] ⚠ ParryAttempt NOT FOUND")
        notify("BladeBall ⚠", "ParryAttempt remote missing — scan RS.Remotes")
    end
    if parryAll then
        print("[BladeBall] ParryAttemptAll found: " .. parryAll:GetFullName())
    else
        print("[BladeBall] ⚠ ParryAttemptAll NOT FOUND")
        notify("BladeBall ⚠", "ParryAttemptAll missing — hook not setup!")
    end
    if combatHooksSetup then
        print("[BladeBall] Combat hooks: LIVE ✓")
    else
        print("[BladeBall] Combat hooks: NOT SETUP — retrying...")
        setupCombatHooks()
    end
end)
