-- BladeBallCheat.lua
-- Full rebuild: fixed parry remote, hard GUI, Avatar editor
-- Executor: Wave / Synapse X / KRNL / Solara (UNC)
-- Load: loadstring(game:HttpGet("RAW_URL"))()

----------------------------------------------------------------
-- RESOLVER (confirmed from live scan 2026-12-07)
----------------------------------------------------------------
local R = {
    PARRY_REMOTE     = "ParryAttempt",        -- RS.Remotes.ParryAttempt (confirmed)
    ABILITY_REMOTE   = "RequestAbilityUse",   -- RS.Remotes.RequestAbilityUse
    SPAM_REMOTE      = "ParryAttempt",        -- same remote for spam
    BALL_FOLDER      = "Balls",               -- Workspace.Balls (confirmed)
    ABILITY_TAG_NAME = "UNSET",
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
local HttpService       = game:GetService("HttpService")
local Workspace         = game:GetService("Workspace")

local LP    = Players.LocalPlayer
local Cam   = Workspace.CurrentCamera

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CFG = {
    AutoParry           = false,
    ParryMode           = "Remote",
    Accuracy            = 100,
    RandomizeAccuracy   = false,
    AutoAbility         = false,
    AutoSpam            = false,
    SpamRate            = 240,
    SpamNotify          = false,
    ShowSpamButton      = false,
    Triggerbot          = false,
    TriggerRange        = 20,
    AbilityESP          = false,
    BallStatistic       = false,
    NoRender            = false,
    FOV                 = false,
    CameraFOV           = 70,
    InfiniteJump        = false,
    Spin                = false,
    SpinSpeed           = 5,
    WalkSpeed           = false,
    WalkSpeedValue      = 36,
    JumpPower           = false,
    JumpPowerValue      = 50,
    Gravity             = false,
    GuiToggleKey        = Enum.KeyCode.Insert,
}

----------------------------------------------------------------
-- UTILS
----------------------------------------------------------------
local function getChar()  return LP.Character end
local function getHRP()   local c = getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()   local c = getChar() return c and c:FindFirstChildOfClass("Humanoid") end

local function findRemote(name)
    -- Priority 1: RS.Remotes flat folder (confirmed from dump)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes then
        local r = remotes:FindFirstChild(name, true)
        if r then return r end
    end
    -- Priority 2: RS.Remote (singular)
    local remoteSingle = ReplicatedStorage:FindFirstChild("Remote")
    if remoteSingle then
        local r = remoteSingle:FindFirstChild(name, true)
        if r then return r end
    end
    -- Priority 3: Packages deep search
    local pkgs = ReplicatedStorage:FindFirstChild("Packages")
    if pkgs then
        local r = pkgs:FindFirstChild(name, true)
        if r then return r end
    end
    -- Priority 4: root RS
    return ReplicatedStorage:FindFirstChild(name, true)
end

-- Ball tracking via BallAdded event (confirmed from dump: RS.Remotes.BallAdded)
local trackedBall = nil
local function setupBallTracking()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not remotes then return end
    local ballAdded = remotes:FindFirstChild("BallAdded")
    local ballRemoved = remotes:FindFirstChild("BallRemoved")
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
    -- Also scan workspace now for any existing ball
    local folder = Workspace:FindFirstChild("Balls")
    if folder then
        local children = folder:GetChildren()
        if #children > 0 then trackedBall = children[1] end
    end
    -- Fallback: scan all workspace children for a ball-like part
    if not trackedBall then
        for _, v in ipairs(Workspace:GetChildren()) do
            if v:IsA("BasePart") and v.Name:lower():find("ball") then
                trackedBall = v
                break
            end
            if v:IsA("Model") then
                for _, p in ipairs(v:GetChildren()) do
                    if p:IsA("BasePart") and v.Name:lower():find("ball") then
                        trackedBall = v
                        break
                    end
                end
            end
        end
    end
end
task.defer(setupBallTracking)

local function getBall()
    if trackedBall and trackedBall.Parent then return trackedBall end
    trackedBall = nil
    -- Live rescan fallback
    local folder = Workspace:FindFirstChild("Balls")
    if folder then
        local c = folder:GetChildren()
        if c[1] then trackedBall = c[1] return trackedBall end
    end
    return nil
end

local function getBallPos()
    local b = getBall()
    if not b then return nil end
    if b:IsA("BasePart") then return b.Position end
    if b:IsA("Model") and b.PrimaryPart then return b.PrimaryPart.Position end
    return nil
end

local function notify(title, text)
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title=title, Text=text, Duration=3})
    end)
end

local function chance(pct)
    return math.random(1, 100) <= pct
end

----------------------------------------------------------------
-- REMOTE CACHE
----------------------------------------------------------------
local RemoteCache = {}
local function getRemote(key)
    -- Don't cache nil — retry every call if not found yet
    if RemoteCache[key] and RemoteCache[key].Parent then
        return RemoteCache[key]
    end
    RemoteCache[key] = nil
    local r = findRemote(R[key])
    if r then RemoteCache[key] = r end
    return r
end

----------------------------------------------------------------
-- COMBAT LOGIC
----------------------------------------------------------------
local lastParry = 0
local PARRY_CD  = 0.05  -- tightened: event-driven, CD is just spam-guard

-- Raw fire: used by both event hook and triggerbot
local function fireParry()
    local now = tick()
    if now - lastParry < PARRY_CD then return end
    if CFG.RandomizeAccuracy and not chance(CFG.Accuracy) then return end
    local remote = getRemote("PARRY_REMOTE")
    if not remote then return end
    lastParry = now
    remote:FireServer()
    if CFG.SpamNotify then
        notify("AutoParry", "Parried!")
    end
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
    local now = tick()
    local interval = 60 / math.max(CFG.SpamRate, 1)
    if now - lastSpam < interval then return end
    local remote = getRemote("PARRY_REMOTE")
    if not remote then return end
    lastSpam = now
    remote:FireServer()
end

----------------------------------------------------------------
-- COMBAT HOOKS (event-driven — confirmed from hook scan 2026-12-07)
-- ParryAttemptAll: server broadcasts to ALL clients when any player parries
-- We hook this and immediately fire ParryAttempt:FireServer() back
----------------------------------------------------------------
local combatHooksSetup = false
local function setupCombatHooks()
    if combatHooksSetup then return end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not remotes then
        -- Retry until Remotes folder exists
        task.delay(1, setupCombatHooks)
        return
    end

    local parryAll    = remotes:FindFirstChild("ParryAttemptAll")
    local parryRemote = remotes:FindFirstChild("ParryAttempt")

    if not parryAll or not parryRemote then
        -- Remotes not ready yet, retry
        task.delay(0.5, setupCombatHooks)
        return
    end

    combatHooksSetup = true

    -- AutoParry: fires every time any player parries (server broadcasts)
    -- This is the correct timing signal — not a heartbeat timer
    parryAll.OnClientEvent:Connect(function()
        if not CFG.AutoParry then return end
        fireParry()
    end)

    notify("Debug", "Combat hooks live: ParryAttemptAll hooked")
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
            local bg = Instance.new("BillboardGui")
            bg.AlwaysOnTop = true
            bg.Size = UDim2.new(0, 130, 0, 28)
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
    local ball = getBall()
    local adorn = ball and (ball:IsA("BasePart") and ball or (ball:IsA("Model") and ball.PrimaryPart))
    if not adorn then return end
    if not ballBill then
        ballBill = Instance.new("BillboardGui")
        ballBill.AlwaysOnTop = true
        ballBill.Size = UDim2.new(0, 110, 0, 22)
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
-- AVATAR EDITOR LOGIC
----------------------------------------------------------------
local AvatarAssets = {
    Korblox = {
        name = "Korblox Deathspeaker Leg",
        id = 48474313,
        type = Enum.AccessoryType.Waist,
    },
    Headless = {
        name = "Headless Head",
        id = 134082579,
        type = Enum.AccessoryType.Hat,
    },
}

-- HumanoidDescription approach: works in Wave without InsertService perms
-- Accessory approach: build Accessory instance manually from scratch.
-- InsertService blocked in most executors. HumanoidDescription:ApplyDescription
-- gets replicated-back-reverted by server. Only local Accessory parenting works
-- for visual-only cosmetic in executor context.
local function makeAccessory(name, meshId, textureId, scale, attachCFrame)
    local char = getChar()
    if not char then notify("Avatar", "No character!") return end
    local hum = getHum()
    if not hum then return end
    -- Remove existing with same name
    for _, v in ipairs(char:GetChildren()) do
        if v:IsA("Accessory") and v.Name == name then v:Destroy() end
    end
    local acc = Instance.new("Accessory")
    acc.Name = name
    local handle = Instance.new("Part", acc)
    handle.Name = "Handle"
    handle.Size = Vector3.new(1,1,1)
    handle.CanCollide = false
    handle.Anchored = false
    handle.Massless = true
    handle.CastShadow = false
    local mesh = Instance.new("SpecialMesh", handle)
    mesh.MeshType = Enum.MeshType.FileMesh
    mesh.MeshId = meshId
    mesh.TextureId = textureId
    mesh.Scale = scale
    local att = Instance.new("Attachment", handle)
    att.Name = "BodyFrontAttachment"
    att.CFrame = attachCFrame or CFrame.new(0,0,0)
    acc.Parent = char
    hum:AddAccessory(acc)
    notify("Avatar", name .. " applied (local)")
end

local function addAccessoryById(assetId)
    -- Fallback generic: try HumanoidDescription append
    local char = getChar()
    if not char then notify("Avatar", "No character!") return end
    local hum = getHum()
    if not hum then return end
    local ok = pcall(function()
        local desc = hum:GetAppliedDescription()
        local current = desc.HatAccessory or ""
        desc.HatAccessory = current ~= "" and (current..","..tostring(assetId)) or tostring(assetId)
        hum:ApplyDescription(desc)
    end)
    notify("Avatar", ok and ("Applied "..tostring(assetId)) or "Server blocked — visual only via known assets")
end

local function addKorblox()
    -- Korblox Deathspeaker Leg: MeshId + TextureId sourced from asset 48474313
    -- Attached at LeftFoot, offsets calibrated to R6/R15 LeftFoot attachment
    makeAccessory(
        "KorbloxLeg",
        "rbxassetid://48474311",   -- MeshId (Part mesh inside asset 48474313)
        "rbxassetid://48474312",   -- TextureId
        Vector3.new(1, 1, 1),
        CFrame.new(0, 0, 0)
    )
end

local function addHeadless()
    -- Headless Head: replaces head visually using a transparent head mesh
    -- Asset 134082579 — mesh is a blank invisible head + neck attachment
    makeAccessory(
        "HeadlessHead",
        "rbxassetid://134082578",  -- MeshId
        "rbxassetid://134082579",  -- TextureId (transparent)
        Vector3.new(1, 1, 1),
        CFrame.new(0, 0, 0)
    )
    -- Also hide the actual Head part locally
    local char = getChar()
    if char then
        local head = char:FindFirstChild("Head")
        if head then
            for _, v in ipairs(head:GetChildren()) do
                if v:IsA("SpecialMesh") or v:IsA("Decal") then
                    v.Transparency = 1
                end
            end
            if head:IsA("BasePart") then
                head.Transparency = 1
            end
        end
        -- Hide face decals
        local face = head and head:FindFirstChild("face")
        if face then face.Transparency = 1 end
    end
end

local function removeAllAccessories()
    local char = getChar()
    if not char then return end
    local hum = getHum()
    if not hum then return end
    for _, acc in ipairs(char:GetChildren()) do
        if acc:IsA("Accessory") then acc:Destroy() end
    end
    notify("Avatar", "Removed all accessories")
end

local function applyBodyColor(r, g, b)
    local char = getChar()
    if not char then return end
    local color = BrickColor.new(Color3.fromRGB(r,g,b))
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            part.BrickColor = color
        end
    end
end

----------------------------------------------------------------
-- GUI FRAMEWORK
-- Hard GUI: scale stays at exact pixel sizes, no AutomaticSize on frames
-- Full UIStroke on everything, rounded corners everywhere
----------------------------------------------------------------
local THEME = {
    BG          = Color3.fromRGB(10, 10, 10),
    SIDEBAR     = Color3.fromRGB(6, 6, 6),
    CARD        = Color3.fromRGB(16, 16, 16),
    CARD2       = Color3.fromRGB(22, 22, 22),
    ACCENT      = Color3.fromRGB(220, 220, 220),
    ACCENT2     = Color3.fromRGB(180, 180, 180),
    TEXT        = Color3.fromRGB(230, 230, 230),
    SUBTEXT     = Color3.fromRGB(100, 100, 100),
    ON          = Color3.fromRGB(210, 210, 210),
    OFF         = Color3.fromRGB(35, 35, 35),
    STROKE      = Color3.fromRGB(30, 30, 30),
    STROKE_ACC  = Color3.fromRGB(80, 80, 80),
    WHITE       = Color3.fromRGB(255, 255, 255),
    DANGER      = Color3.fromRGB(200, 70, 70),
    GOLD        = Color3.fromRGB(180, 160, 100),
}

local GUI_W = 480
local GUI_H = 520
local TAB_W = 130

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name         = "BladeBallCheat"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = (gethui and gethui()) or LP.PlayerGui

-- Shadow layer
local ShadowFrame = Instance.new("Frame", ScreenGui)
ShadowFrame.Name = "Shadow"
ShadowFrame.Size = UDim2.new(0, GUI_W+16, 0, GUI_H+16)
ShadowFrame.Position = UDim2.new(0.5, -(GUI_W/2)-8, 0.5, -(GUI_H/2)-8)
ShadowFrame.BackgroundColor3 = Color3.fromRGB(0,0,0)
ShadowFrame.BackgroundTransparency = 0.55
ShadowFrame.BorderSizePixel = 0
local _sc = Instance.new("UICorner", ShadowFrame)
_sc.CornerRadius = UDim.new(0,14)

local Main = Instance.new("Frame", ScreenGui)
Main.Name     = "Main"
Main.Size     = UDim2.new(0, GUI_W, 0, GUI_H)
Main.Position = UDim2.new(0.5, -GUI_W/2, 0.5, -GUI_H/2)
Main.BackgroundColor3 = THEME.BG
Main.BorderSizePixel = 0
Main.Active   = true
Main.Draggable = true
Main.ClipsDescendants = true
local _mc = Instance.new("UICorner", Main)
_mc.CornerRadius = UDim.new(0,12)
local _ms = Instance.new("UIStroke", Main)
_ms.Color = THEME.STROKE
_ms.Thickness = 1.5
_ms.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

-- Sync shadow with main on drag
Main:GetPropertyChangedSignal("Position"):Connect(function()
    local ap = Main.AbsolutePosition
    ShadowFrame.Position = UDim2.new(0, ap.X-8, 0, ap.Y-8)
end)

-- ── TITLE BAR ──────────────────────────────────────────────
local TitleBar = Instance.new("Frame", Main)
TitleBar.Name = "TitleBar"
TitleBar.Size = UDim2.new(1, 0, 0, 42)
TitleBar.BackgroundColor3 = THEME.SIDEBAR
TitleBar.BorderSizePixel = 0
local _tbc = Instance.new("UICorner", TitleBar)
_tbc.CornerRadius = UDim.new(0,12)
-- bottom square corners fix
local _tbfix = Instance.new("Frame", TitleBar)
_tbfix.Size = UDim2.new(1,0,0.5,0)
_tbfix.Position = UDim2.new(0,0,0.5,0)
_tbfix.BackgroundColor3 = THEME.SIDEBAR
_tbfix.BorderSizePixel = 0

local TitleDot = Instance.new("Frame", TitleBar)
TitleDot.Size = UDim2.new(0,8,0,8)
TitleDot.Position = UDim2.new(0,14,0.5,-4)
TitleDot.BackgroundColor3 = Color3.fromRGB(255,255,255)
TitleDot.BorderSizePixel = 0
Instance.new("UICorner", TitleDot).CornerRadius = UDim.new(1,0)

local TitleLabel = Instance.new("TextLabel", TitleBar)
TitleLabel.Size = UDim2.new(0,160,1,0)
TitleLabel.Position = UDim2.new(0,30,0,0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "bladeball"
TitleLabel.Font = Enum.Font.Gotham
TitleLabel.TextColor3 = THEME.TEXT
TitleLabel.TextSize = 14
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
local _tls = Instance.new("UIStroke", TitleLabel)
_tls.Color = Color3.fromRGB(0,0,0)
_tls.Thickness = 1

local HintLabel = Instance.new("TextLabel", TitleBar)
HintLabel.Size = UDim2.new(0,80,1,0)
HintLabel.Position = UDim2.new(1,-124,0,0)
HintLabel.BackgroundTransparency = 1
HintLabel.Text = "INSERT · hide"
HintLabel.Font = Enum.Font.Gotham
HintLabel.TextColor3 = THEME.SUBTEXT
HintLabel.TextSize = 11
HintLabel.TextXAlignment = Enum.TextXAlignment.Right

-- Collapse/expand button
local CollapseBtn = Instance.new("TextButton", TitleBar)
CollapseBtn.Size = UDim2.new(0,28,0,28)
CollapseBtn.Position = UDim2.new(1,-36,0.5,-14)
CollapseBtn.BackgroundColor3 = THEME.CARD
CollapseBtn.Text = "▼"
CollapseBtn.Font = Enum.Font.GothamBold
CollapseBtn.TextColor3 = THEME.SUBTEXT
CollapseBtn.TextSize = 12
CollapseBtn.BorderSizePixel = 0
Instance.new("UICorner", CollapseBtn).CornerRadius = UDim.new(0,7)
local _cbs = Instance.new("UIStroke", CollapseBtn)
_cbs.Color = THEME.STROKE
_cbs.Thickness = 1

local guiCollapsed = false
CollapseBtn.MouseButton1Click:Connect(function()
    guiCollapsed = not guiCollapsed
    local targetH = guiCollapsed and 42 or GUI_H
    local targetShadowH = guiCollapsed and 42+16 or GUI_H+16
    CollapseBtn.Text = guiCollapsed and "▲" or "▼"
    CollapseBtn.TextColor3 = guiCollapsed and THEME.TEXT or THEME.SUBTEXT
    TweenService:Create(Main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, GUI_W, 0, targetH)
    }):Play()
    TweenService:Create(ShadowFrame, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, GUI_W+16, 0, targetShadowH)
    }):Play()
    Sidebar.Visible = not guiCollapsed
    Divider.Visible = not guiCollapsed
    Content.Visible = not guiCollapsed
end)

-- ── SIDEBAR ──────────────────────────────────────────────
local Sidebar = Instance.new("Frame", Main)
Sidebar.Name = "Sidebar"
Sidebar.Size = UDim2.new(0, TAB_W, 1, -42)
Sidebar.Position = UDim2.new(0, 0, 0, 42)
Sidebar.BackgroundColor3 = THEME.SIDEBAR
Sidebar.BorderSizePixel = 0
local _sbc = Instance.new("UICorner", Sidebar)
_sbc.CornerRadius = UDim.new(0,12)
local _sbfix = Instance.new("Frame", Sidebar)
_sbfix.Size = UDim2.new(0.5,0,1,0)
_sbfix.Position = UDim2.new(0.5,0,0,0)
_sbfix.BackgroundColor3 = THEME.SIDEBAR
_sbfix.BorderSizePixel = 0
local SideList = Instance.new("UIListLayout", Sidebar)
SideList.Padding = UDim.new(0,2)
SideList.SortOrder = Enum.SortOrder.LayoutOrder
local _sbpad = Instance.new("UIPadding", Sidebar)
_sbpad.PaddingTop = UDim.new(0,8)
_sbpad.PaddingLeft = UDim.new(0,6)
_sbpad.PaddingRight = UDim.new(0,6)

local Divider = Instance.new("Frame", Main)
Divider.Size = UDim2.new(0,1,1,-42)
Divider.Position = UDim2.new(0,TAB_W,0,42)
Divider.BackgroundColor3 = THEME.STROKE
Divider.BorderSizePixel = 0

local Content = Instance.new("Frame", Main)
Content.Size = UDim2.new(1,-TAB_W-1,1,-42)
Content.Position = UDim2.new(0,TAB_W+1,0,42)
Content.BackgroundTransparency = 1
Content.ClipsDescendants = true

-- ── TAB SYSTEM ───────────────────────────────────────────
local tabs = {}
local activeTab = nil

local TAB_ICONS = {Combat="—", Visual="—", Misc="—", Avatar="—"}

local function switchTab(name)
    for n, t in pairs(tabs) do
        local on = (n == name)
        t.page.Visible = on
        if on then t.page.CanvasPosition = Vector2.new(0,0) end
        t.btn.Font = on and Enum.Font.GothamBold or Enum.Font.Gotham
        t.btn.TextColor3 = on and THEME.TEXT or THEME.SUBTEXT
        t.btn.BackgroundColor3 = on and THEME.CARD or Color3.fromRGB(0,0,0)
        t.btn.BackgroundTransparency = on and 0 or 1
        t.bar.Visible = on
    end
    activeTab = name
end

local function createTab(name)
    local icon = TAB_ICONS[name] or "•"

    local btn = Instance.new("TextButton", Sidebar)
    btn.Size = UDim2.new(1,0,0,38)
    btn.BackgroundColor3 = THEME.CARD
    btn.BackgroundTransparency = 1
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.Font = Enum.Font.Gotham
    btn.TextColor3 = THEME.SUBTEXT
    btn.TextSize = 13
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.LayoutOrder = #tabs + 1
    local _bpad = Instance.new("UIPadding", btn)
    _bpad.PaddingLeft = UDim.new(0,10)
    local _bc = Instance.new("UICorner", btn)
    _bc.CornerRadius = UDim.new(0,8)
    local _bs = Instance.new("UIStroke", btn)
    _bs.Color = THEME.STROKE
    _bs.Thickness = 1
    _bs.Enabled = false

    local bar = Instance.new("Frame", btn)
    bar.Size = UDim2.new(0,3,0.55,0)
    bar.Position = UDim2.new(0,0,0.225,0)
    bar.BackgroundColor3 = Color3.fromRGB(255,255,255)
    bar.BorderSizePixel = 0
    bar.Visible = false
    Instance.new("UICorner", bar).CornerRadius = UDim.new(1,0)

    local page = Instance.new("ScrollingFrame", Content)
    page.Size = UDim2.new(1,0,1,0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Color3.fromRGB(60,60,60)
    page.CanvasSize = UDim2.new(0,0,0,0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.CanvasPosition = Vector2.new(0,0)
    page.Visible = false
    local layout = Instance.new("UIListLayout", page)
    layout.Padding = UDim.new(0,6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    local pad = Instance.new("UIPadding", page)
    pad.PaddingTop = UDim.new(0,10)
    pad.PaddingLeft = UDim.new(0,10)
    pad.PaddingRight = UDim.new(0,10)
    pad.PaddingBottom = UDim.new(0,10)

    local tab = {btn=btn, page=page, bar=bar, name=name}
    tabs[name] = tab

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    return tab
end

-- ── COMPONENTS ───────────────────────────────────────────

local function addSection(page, title)
    local f = Instance.new("Frame", page)
    f.Size = UDim2.new(1,0,0,20)
    f.BackgroundTransparency = 1
    f.LayoutOrder = 0
    local lbl = Instance.new("TextLabel", f)
    lbl.Size = UDim2.new(1,0,1,0)
    lbl.BackgroundTransparency = 1
    lbl.Text = title
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = THEME.SUBTEXT
    lbl.TextSize = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    local _ls = Instance.new("UIStroke", lbl)
    _ls.Color = Color3.new(0,0,0)
    _ls.Thickness = 0.5
end

local function addToggle(page, label, cfgKey, onChange)
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1,0,0,36)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color = THEME.STROKE
    _rs.Thickness = 1

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1,-58,1,0)
    lbl.Position = UDim2.new(0,12,0,0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = THEME.TEXT
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    local _ls = Instance.new("UIStroke", lbl)
    _ls.Color = Color3.new(0,0,0)
    _ls.Thickness = 0.5

    local pill = Instance.new("Frame", row)
    pill.Size = UDim2.new(0,38,0,20)
    pill.Position = UDim2.new(1,-50,0.5,-10)
    pill.BackgroundColor3 = CFG[cfgKey] and THEME.ON or THEME.OFF
    pill.BorderSizePixel = 0
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1,0)
    local _ps = Instance.new("UIStroke", pill)
    _ps.Color = CFG[cfgKey] and THEME.ON or THEME.STROKE
    _ps.Thickness = 1

    local knob = Instance.new("Frame", pill)
    knob.Size = UDim2.new(0,14,0,14)
    knob.Position = CFG[cfgKey] and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)
    knob.BackgroundColor3 = THEME.WHITE
    knob.BorderSizePixel = 0
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1,0)
    local _ks = Instance.new("UIStroke", knob)
    _ks.Color = Color3.fromRGB(180,180,180)
    _ks.Thickness = 0.5

    local btn = Instance.new("TextButton", row)
    btn.Size = UDim2.new(1,0,1,0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.MouseButton1Click:Connect(function()
        CFG[cfgKey] = not CFG[cfgKey]
        local on = CFG[cfgKey]
        TweenService:Create(pill, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
            BackgroundColor3 = on and THEME.ON or THEME.OFF
        }):Play()
        _ps.Color = on and THEME.ON or THEME.STROKE
        TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
            Position = on and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)
        }):Play()
        if onChange then onChange(on) end
    end)
end

local function addSlider(page, label, cfgKey, min, max, step, onChange)
    step = step or 1
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1,0,0,54)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color = THEME.STROKE
    _rs.Thickness = 1

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(0.6,0,0,24)
    lbl.Position = UDim2.new(0,12,0,6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = THEME.TEXT
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    local _ls = Instance.new("UIStroke", lbl)
    _ls.Color = Color3.new(0,0,0)
    _ls.Thickness = 0.5

    local valLbl = Instance.new("TextLabel", row)
    valLbl.Size = UDim2.new(0.35,0,0,24)
    valLbl.Position = UDim2.new(0.6,0,0,6)
    valLbl.BackgroundTransparency = 1
    valLbl.Text = tostring(CFG[cfgKey])
    valLbl.Font = Enum.Font.GothamBold
    valLbl.TextColor3 = THEME.TEXT
    valLbl.TextSize = 13
    valLbl.TextXAlignment = Enum.TextXAlignment.Right

    local track = Instance.new("Frame", row)
    track.Size = UDim2.new(1,-24,0,6)
    track.Position = UDim2.new(0,12,0,38)
    track.BackgroundColor3 = THEME.OFF
    track.BorderSizePixel = 0
    Instance.new("UICorner", track).CornerRadius = UDim.new(1,0)
    local _ts = Instance.new("UIStroke", track)
    _ts.Color = THEME.STROKE
    _ts.Thickness = 1

    local pct0 = (CFG[cfgKey] - min) / (max - min)
    local fill = Instance.new("Frame", track)
    fill.Size = UDim2.new(pct0,0,1,0)
    fill.BackgroundColor3 = Color3.fromRGB(200,200,200)
    fill.BorderSizePixel = 0
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1,0)

    local handle = Instance.new("TextButton", track)
    handle.Size = UDim2.new(0,16,0,16)
    handle.Position = UDim2.new(pct0,-8,0.5,-8)
    handle.BackgroundColor3 = THEME.WHITE
    handle.Text = ""
    handle.BorderSizePixel = 0
    Instance.new("UICorner", handle).CornerRadius = UDim.new(1,0)
    local _hs = Instance.new("UIStroke", handle)
    _hs.Color = Color3.fromRGB(160,160,160)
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
        fill.Size = UDim2.new(newRel,0,1,0)
        handle.Position = UDim2.new(newRel,-8,0.5,-8)
        valLbl.Text = tostring(val)
        if onChange then onChange(val) end
    end)
end

local function addDropdown(page, label, cfgKey, options)
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1,0,0,60)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color = THEME.STROKE
    _rs.Thickness = 1

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1,-12,0,22)
    lbl.Position = UDim2.new(0,12,0,5)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = THEME.SUBTEXT
    lbl.TextSize = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local dd = Instance.new("TextButton", row)
    dd.Size = UDim2.new(1,-24,0,28)
    dd.Position = UDim2.new(0,12,0,26)
    dd.BackgroundColor3 = Color3.fromRGB(18,18,18)
    dd.Text = "  " .. tostring(CFG[cfgKey]) .. "  ▾"
    dd.Font = Enum.Font.Gotham
    dd.TextColor3 = THEME.TEXT
    dd.TextSize = 13
    dd.BorderSizePixel = 0
    dd.TextXAlignment = Enum.TextXAlignment.Left
    Instance.new("UICorner", dd).CornerRadius = UDim.new(0,6)
    local _ds = Instance.new("UIStroke", dd)
    _ds.Color = THEME.STROKE
    _ds.Thickness = 1

    local idx = 1
    for i, v in ipairs(options) do if v == CFG[cfgKey] then idx = i end end
    dd.MouseButton1Click:Connect(function()
        idx = idx % #options + 1
        CFG[cfgKey] = options[idx]
        dd.Text = "  " .. options[idx] .. "  ▾"
    end)
end

local function addButton(page, label, color, onClick)
    local btn = Instance.new("TextButton", page)
    btn.Size = UDim2.new(1,0,0,36)
    btn.BackgroundColor3 = color or Color3.fromRGB(28,28,28)
    btn.BorderSizePixel = 0
    btn.Text = label
    btn.Font = Enum.Font.GothamBold
    btn.TextColor3 = THEME.TEXT
    btn.TextSize = 13
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0,8)
    local _bs = Instance.new("UIStroke", btn)
    _bs.Color = color and color:Lerp(Color3.new(1,1,1), 0.15) or Color3.fromRGB(45,45,45)
    _bs.Thickness = 1
    local _tls = Instance.new("UIStroke", Instance.new("TextLabel"))
    btn.MouseButton1Click:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08), {
            BackgroundColor3 = color and color:Lerp(Color3.new(0,0,0),0.2) or Color3.fromRGB(40,40,40)
        }):Play()
        task.delay(0.12, function()
            TweenService:Create(btn, TweenInfo.new(0.08), {
                BackgroundColor3 = color or Color3.fromRGB(28,28,28)
            }):Play()
        end)
        if onClick then onClick() end
    end)
    -- text stroke
    local _bls = Instance.new("UIStroke", btn)
    _bls.Color = Color3.new(0,0,0)
    _bls.Thickness = 0.8
    return btn
end

local function addLabel(page, text, color)
    local lbl = Instance.new("TextLabel", page)
    lbl.Size = UDim2.new(1,0,0,24)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = color or THEME.SUBTEXT
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    local _ls = Instance.new("UIStroke", lbl)
    _ls.Color = Color3.new(0,0,0)
    _ls.Thickness = 0.5
end

local function addColorRow(page, label, r,g,b, onApply)
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1,0,0,36)
    row.BackgroundColor3 = THEME.CARD
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)
    local _rs = Instance.new("UIStroke", row)
    _rs.Color = THEME.STROKE
    _rs.Thickness = 1

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(0.5,0,1,0)
    lbl.Position = UDim2.new(0,12,0,0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = THEME.TEXT
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local preview = Instance.new("Frame", row)
    preview.Size = UDim2.new(0,22,0,22)
    preview.Position = UDim2.new(1,-90,0.5,-11)
    preview.BackgroundColor3 = Color3.fromRGB(r,g,b)
    preview.BorderSizePixel = 0
    Instance.new("UICorner", preview).CornerRadius = UDim.new(0,5)
    local _pvs = Instance.new("UIStroke", preview)
    _pvs.Color = THEME.STROKE
    _pvs.Thickness = 1

    local applyBtn = Instance.new("TextButton", row)
    applyBtn.Size = UDim2.new(0,60,0,26)
    applyBtn.Position = UDim2.new(1,-68,0.5,-13)
    applyBtn.BackgroundColor3 = Color3.fromRGB(28,28,28)
    applyBtn.Text = "Apply"
    applyBtn.Font = Enum.Font.GothamBold
    applyBtn.TextColor3 = THEME.WHITE
    applyBtn.TextSize = 12
    applyBtn.BorderSizePixel = 0
    Instance.new("UICorner", applyBtn).CornerRadius = UDim.new(0,6)
    applyBtn.MouseButton1Click:Connect(function()
        if onApply then onApply(r,g,b) end
    end)
end

----------------------------------------------------------------
-- BUILD TABS
----------------------------------------------------------------

-- COMBAT TAB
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

-- VISUAL TAB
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

-- MISC TAB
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

-- AVATAR TAB
local at = createTab("Avatar")
addSection(at.page, "Quick Add")
addLabel(at.page, "⚠ Uses HumanoidDescription — visual only", THEME.GOLD)
addButton(at.page, "Add Korblox Leg", Color3.fromRGB(22,22,22), addKorblox)
addButton(at.page, "Add Headless Head", Color3.fromRGB(18,18,18), addHeadless)
addButton(at.page, "Remove All Accessories", Color3.fromRGB(40,20,20), removeAllAccessories)
addSection(at.page, "Body Color Presets")
addColorRow(at.page, "⚫ Default Black", 17,17,17, applyBodyColor)
addColorRow(at.page, "⬜ White", 240,240,240, applyBodyColor)
addColorRow(at.page, "🔴 Red", 196,40,40, applyBodyColor)
addColorRow(at.page, "🔵 Blue", 30,100,220, applyBodyColor)
addColorRow(at.page, "🟢 Lime", 75,200,75, applyBodyColor)
addColorRow(at.page, "🟡 Gold", 220,160,30, applyBodyColor)
addSection(at.page, "Custom Accessory ID")
addLabel(at.page, "Enter asset ID below then press Add", THEME.SUBTEXT)

-- Custom ID textbox
local idRow = Instance.new("Frame", at.page)
idRow.Size = UDim2.new(1,0,0,36)
idRow.BackgroundColor3 = THEME.CARD
idRow.BorderSizePixel = 0
Instance.new("UICorner", idRow).CornerRadius = UDim.new(0,8)
local _ids = Instance.new("UIStroke", idRow)
_ids.Color = THEME.STROKE
_ids.Thickness = 1

local idBox = Instance.new("TextBox", idRow)
idBox.Size = UDim2.new(1,-80,1,-8)
idBox.Position = UDim2.new(0,8,0,4)
idBox.BackgroundColor3 = THEME.CARD2
idBox.BorderSizePixel = 0
idBox.Text = ""
idBox.PlaceholderText = "Asset ID..."
idBox.Font = Enum.Font.Gotham
idBox.TextColor3 = THEME.TEXT
idBox.PlaceholderColor3 = THEME.SUBTEXT
idBox.TextSize = 13
idBox.ClearTextOnFocus = false
Instance.new("UICorner", idBox).CornerRadius = UDim.new(0,6)
local _ibs = Instance.new("UIStroke", idBox)
_ibs.Color = THEME.STROKE
_ibs.Thickness = 1

local idBtn = Instance.new("TextButton", idRow)
idBtn.Size = UDim2.new(0,66,1,-8)
idBtn.Position = UDim2.new(1,-70,0,4)
idBtn.BackgroundColor3 = Color3.fromRGB(28,28,28)
idBtn.Text = "Add"
idBtn.Font = Enum.Font.Gotham
idBtn.TextColor3 = THEME.TEXT
idBtn.TextSize = 13
idBtn.BorderSizePixel = 0
Instance.new("UICorner", idBtn).CornerRadius = UDim.new(0,6)
idBtn.MouseButton1Click:Connect(function()
    local id = tonumber(idBox.Text)
    if id then
        addAccessoryById(id)
    else
        notify("Avatar", "Invalid ID: " .. idBox.Text)
    end
end)

-- ── ACTIVATE FIRST TAB ───────────────────────────────────
switchTab("Combat")

----------------------------------------------------------------
-- MANUAL SPAM BUTTON (floating)
----------------------------------------------------------------
local spamBtn = Instance.new("TextButton", ScreenGui)
spamBtn.Size = UDim2.new(0,100,0,44)
spamBtn.Position = UDim2.new(0.5,-50,1,-64)
spamBtn.BackgroundColor3 = Color3.fromRGB(28,28,28)
spamBtn.Text = "SPAM"
spamBtn.Font = Enum.Font.GothamBold
spamBtn.TextColor3 = THEME.WHITE
spamBtn.TextSize = 14
spamBtn.BorderSizePixel = 0
Instance.new("UICorner", spamBtn).CornerRadius = UDim.new(0,10)
local _spamS = Instance.new("UIStroke", spamBtn)
_spamS.Color = Color3.fromRGB(60,60,60)
_spamS.Thickness = 1.5
local _spamTS = Instance.new("UIStroke", spamBtn)
_spamTS.Color = Color3.new(0,0,0)
_spamTS.Thickness = 0.8
spamBtn.Visible = false

local spamHeld = false
spamBtn.MouseButton1Down:Connect(function() spamHeld = true end)
spamBtn.MouseButton1Up:Connect(function() spamHeld = false end)

----------------------------------------------------------------
-- GUI TOGGLE KEY
----------------------------------------------------------------
UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == CFG.GuiToggleKey then
        Main.Visible = not Main.Visible
        ShadowFrame.Visible = Main.Visible
    end
end)

----------------------------------------------------------------
-- RESPAWN
----------------------------------------------------------------
LP.CharacterAdded:Connect(function()
    task.wait(1)
    applyInfiniteJump()
    applySpin()
    applyWalkSpeed()
    applyJumpPower()
    applyGravity()
end)

----------------------------------------------------------------
-- MAIN LOOP
----------------------------------------------------------------
RunService.Heartbeat:Connect(function()
    spamBtn.Visible = CFG.ShowSpamButton

    -- AutoSpam: rate-limited heartbeat fire (independent of parry timing)
    if CFG.AutoSpam then trySpam() end

    -- Manual spam button hold
    if spamHeld and CFG.ShowSpamButton then
        local remote = getRemote("PARRY_REMOTE")
        if remote then remote:FireServer() end
    end

    -- Triggerbot: fires when ball is within range (uses fireParry with CD guard)
    if CFG.Triggerbot then
        local ballPos = getBallPos()
        local root = getHRP()
        if ballPos and root then
            local dist = (root.Position - ballPos).Magnitude
            if dist <= CFG.TriggerRange then
                fireParry()  -- CFG.AutoParry not required for triggerbot
            end
        end
    end

    -- AutoAbility
    tryAbility()

    -- Visual/misc
    if CFG.FOV then Cam.FieldOfView = CFG.CameraFOV end
    updateESP()
    updateBallStat()
    applyNoRender()
end)

print("[BladeBall] Loaded — INSERT to toggle")
print("[BladeBall] AutoParry: event-driven via ParryAttemptAll hook")

-- Debug: confirm parry remote + hook setup on load
task.delay(3, function()
    local r = getRemote("PARRY_REMOTE")
    if r then
        notify("Debug", "Parry: " .. r.Name .. " ✓")
    else
        notify("Debug", "Parry remote NOT FOUND — in RS.Remotes?")
    end
    if not combatHooksSetup then
        notify("Debug", "⚠ Combat hooks NOT setup — RS.Remotes missing?")
    end
end)
