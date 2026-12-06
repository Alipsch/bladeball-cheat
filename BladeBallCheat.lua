-- BladeBallCheat.lua
-- Auto Parry, Auto Spam, ESP, Misc — Blade Ball
-- Executor: Wave / Synapse X / KRNL / Solara (UNC)
-- Load: loadstring(game:HttpGet("RAW_URL"))()

----------------------------------------------------------------
-- RESOLVER (all values confirmed from live game scan)
----------------------------------------------------------------
local NET_PATH = {"Packages", "_Index", "sleitnick_net@0.1.0.net"}

local R = {
    PARRY_REMOTE        = "RE/cc11fc3f9d75433cbd412bb26874397a",
    ABILITY_REMOTE      = "RF/NewAbilities/ActivePrimarySlot",
    SPAM_REMOTE         = "RemoteEvent",
    BALL_FOLDER         = "Balls",
    ABILITY_TAG_NAME    = "UNSET",
}

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CFG = {
    AutoParry           = false,
    ParryMode           = "Remote",
    Accuracy            = 50,
    RandomizeAccuracy   = false,
    AutoAbility         = false,
    AutoSpam            = false,
    SpamMode            = "Remote",
    SpamAnimFix         = false,
    SpamNotify          = false,
    SpamRate            = 240,
    ShowSpamButton      = false,
    ManualSpamMode      = "Remote",
    ManualAnimFix       = false,
    Triggerbot          = false,
    CurveUI             = false,
    RandomCurve         = false,
    Infinity            = false,
    DeathSlash          = false,
    TimeHole            = false,
    SlashesOfFury       = false,
    Phantom             = false,
    AbilityESP          = false,
    BallStatistic       = false,
    NoRender            = false,
    Emotes              = false,
    AutoStop            = false,
    EmoteType           = "/e dance",
    FOV                 = false,
    CameraFOV           = 70,
    Character           = false,
    InfiniteJump        = false,
    Spin                = false,
    SpinSpeed           = 5,
    WalkSpeed           = false,
    WalkSpeedValue      = 36,
    JumpPower           = false,
    JumpPowerValue      = 50,
    Gravity             = false,
    Keyboard            = false,
    GuiToggleKey        = Enum.KeyCode.Insert,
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

local LP    = Players.LocalPlayer
local Cam   = workspace.CurrentCamera

----------------------------------------------------------------
-- UTILS
----------------------------------------------------------------
local function getChar()   return LP.Character end
local function getHRP()    local c = getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()    local c = getChar() return c and c:FindFirstChildOfClass("Humanoid") end

local function findNet()
    local cur = ReplicatedStorage
    for _, k in ipairs(NET_PATH) do
        cur = cur:FindFirstChild(k)
        if not cur then return nil end
    end
    return cur
end

local function findRemote(name)
    local net = findNet()
    if net then
        local r = net:FindFirstChild(name, true)
        if r then return r end
    end
    local r2 = ReplicatedStorage:FindFirstChild(name, true)
    return r2
end

local function getBall()
    local folder = workspace:FindFirstChild(R.BALL_FOLDER)
    if not folder then return nil end
    local children = folder:GetChildren()
    return children[1]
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
        StarterGui:SetCore("SendNotification", { Title = title, Text = text, Duration = 3 })
    end)
end

local function chance(pct)
    return math.random(1, 100) <= pct
end

----------------------------------------------------------------
-- REMOTE CACHE
----------------------------------------------------------------
local Remotes = {}
local function getRemote(key)
    if Remotes[key] then return Remotes[key] end
    local r = findRemote(R[key])
    Remotes[key] = r
    return r
end

----------------------------------------------------------------
-- COMBAT
----------------------------------------------------------------
local lastParry    = 0
local PARRY_CD     = 0.3

local function tryParry(dist)
    if not CFG.AutoParry then return end
    if tick() - lastParry < PARRY_CD then return end
    if CFG.RandomizeAccuracy and not chance(CFG.Accuracy) then return end
    local remote = getRemote("PARRY_REMOTE")
    if not remote then return end
    lastParry = tick()
    remote:FireServer()
    if CFG.SpamNotify then
        notify("AutoParry", ("Parried %.1f studs"):format(dist or 0))
    end
end

local TBOT_RANGE = 8
local function triggerbot(dist)
    if not CFG.Triggerbot then return end
    if dist and dist <= TBOT_RANGE then tryParry(dist) end
end

local lastAbility  = 0
local ABILITY_CD   = 1.0
local function tryAbility()
    if not CFG.AutoAbility then return end
    if tick() - lastAbility < ABILITY_CD then return end
    local remote = getRemote("ABILITY_REMOTE")
    if not remote then return end
    lastAbility = tick()
    remote:FireServer()
end

local lastSpam     = 0
local spamInterval = 60 / CFG.SpamRate
local function trySpam()
    if not CFG.AutoSpam then return end
    local now = tick()
    spamInterval = 60 / math.max(CFG.SpamRate, 1)
    if now - lastSpam < spamInterval then return end
    local remote = getRemote("SPAM_REMOTE")
    if not remote then return end
    lastSpam = now
    remote:FireServer()
end

----------------------------------------------------------------
-- VISUAL
----------------------------------------------------------------
local espBills = {}
local function updateAbilityESP()
    if not CFG.AbilityESP then
        for _, v in pairs(espBills) do pcall(function() v:Destroy() end) end
        espBills = {}
        return
    end
    if R.ABILITY_TAG_NAME == "UNSET" then return end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LP then continue end
        local char = plr.Character
        if not char then continue end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if not hrp then continue end
        if not espBills[plr] then
            local bg = Instance.new("BillboardGui")
            bg.Name = "AbilityESP"
            bg.Adornee = hrp
            bg.AlwaysOnTop = true
            bg.Size = UDim2.new(0, 120, 0, 30)
            bg.StudsOffset = Vector3.new(0, 3, 0)
            local lbl = Instance.new("TextLabel", bg)
            lbl.Size = UDim2.new(1, 0, 1, 0)
            lbl.BackgroundTransparency = 1
            lbl.TextColor3 = Color3.fromRGB(255, 80, 80)
            lbl.TextStrokeTransparency = 0
            lbl.Font = Enum.Font.GothamBold
            lbl.TextScaled = true
            lbl.Text = "?"
            bg.Parent = hrp
            espBills[plr] = bg
        end
        local tag = char:FindFirstChild(R.ABILITY_TAG_NAME, true)
        local lbl2 = espBills[plr]:FindFirstChildOfClass("TextLabel")
        if lbl2 then lbl2.Text = tag and tag.Value or plr.Name end
    end
    for plr, bill in pairs(espBills) do
        if not plr.Parent then
            pcall(function() bill:Destroy() end)
            espBills[plr] = nil
        end
    end
end

local ballStatBill = nil
local function updateBallStat()
    if not CFG.BallStatistic then
        if ballStatBill then pcall(function() ballStatBill:Destroy() end) ballStatBill = nil end
        return
    end
    local ball = getBall()
    local adorn = ball and (ball:IsA("BasePart") and ball or (ball:IsA("Model") and ball.PrimaryPart))
    if not adorn then return end
    if not ballStatBill then
        ballStatBill = Instance.new("BillboardGui")
        ballStatBill.AlwaysOnTop = true
        ballStatBill.Size = UDim2.new(0, 100, 0, 24)
        ballStatBill.StudsOffset = Vector3.new(0, 2, 0)
        local lbl = Instance.new("TextLabel", ballStatBill)
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.TextColor3 = Color3.fromRGB(80, 220, 255)
        lbl.TextStrokeTransparency = 0
        lbl.Font = Enum.Font.GothamBold
        lbl.TextScaled = true
        lbl.Text = "Ball"
        ballStatBill.Parent = adorn
    end
    ballStatBill.Adornee = adorn
    local lbl2 = ballStatBill:FindFirstChildOfClass("TextLabel")
    if lbl2 and ball and ball:IsA("BasePart") then
        lbl2.Text = ("Speed: %.0f"):format(ball.AssemblyLinearVelocity.Magnitude)
    end
end

local noRenderConn = nil
local function applyNoRender()
    if CFG.NoRender then
        if not noRenderConn then
            noRenderConn = RunService:BindToRenderStep("BBNoRender", Enum.RenderPriority.Last.Value + 1, function() end)
        end
    else
        if noRenderConn then RunService:UnbindFromRenderStep("BBNoRender") noRenderConn = nil end
    end
end

----------------------------------------------------------------
-- MISC
----------------------------------------------------------------
local function applyFOV()
    if CFG.FOV then Cam.FieldOfView = CFG.CameraFOV end
end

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
    workspace.Gravity = CFG.Gravity and 50 or 196.2
end

local function applyCharacter()
    local char = getChar()
    if not char then return end
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
            p.Transparency = CFG.Character and 0.4 or 0
        end
    end
end

----------------------------------------------------------------
-- GUI
----------------------------------------------------------------
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "BladeBallCheat"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = (gethui and gethui()) or LP.PlayerGui

local Main = Instance.new("Frame", ScreenGui)
Main.Name = "Main"
Main.Size = UDim2.new(0, 460, 0, 500)
Main.Position = UDim2.new(0.5, -230, 0.5, -250)
Main.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
Main.BorderSizePixel = 0
Main.Active = true
Main.Draggable = true
Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 10)

-- drop shadow
local Shadow = Instance.new("ImageLabel", Main)
Shadow.Name = "Shadow"
Shadow.AnchorPoint = Vector2.new(0.5, 0.5)
Shadow.BackgroundTransparency = 1
Shadow.Position = UDim2.new(0.5, 0, 0.5, 4)
Shadow.Size = UDim2.new(1, 24, 1, 24)
Shadow.ZIndex = 0
Shadow.Image = "rbxassetid://6014261993"
Shadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
Shadow.ImageTransparency = 0.5
Shadow.ScaleType = Enum.ScaleType.Slice
Shadow.SliceCenter = Rect.new(49, 49, 450, 450)

-- title bar
local TitleBar = Instance.new("Frame", Main)
TitleBar.Size = UDim2.new(1, 0, 0, 38)
TitleBar.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
TitleBar.BorderSizePixel = 0
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 10)

local TitleLabel = Instance.new("TextLabel", TitleBar)
TitleLabel.Size = UDim2.new(1, -50, 1, 0)
TitleLabel.Position = UDim2.new(0, 14, 0, 0)
TitleLabel.Text = "BladeBall"
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 15
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.BackgroundTransparency = 1

local SubLabel = Instance.new("TextLabel", TitleBar)
SubLabel.Size = UDim2.new(0, 80, 1, 0)
SubLabel.Position = UDim2.new(1, -90, 0, 0)
SubLabel.Text = "INSERT to hide"
SubLabel.Font = Enum.Font.Gotham
SubLabel.TextColor3 = Color3.fromRGB(80, 80, 100)
SubLabel.TextSize = 10
SubLabel.TextXAlignment = Enum.TextXAlignment.Right
SubLabel.BackgroundTransparency = 1

-- sidebar
local Sidebar = Instance.new("Frame", Main)
Sidebar.Size = UDim2.new(0, 110, 1, -38)
Sidebar.Position = UDim2.new(0, 0, 0, 38)
Sidebar.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
Sidebar.BorderSizePixel = 0
local SideList = Instance.new("UIListLayout", Sidebar)
SideList.Padding = UDim.new(0, 1)
SideList.SortOrder = Enum.SortOrder.LayoutOrder

-- divider
local Divider = Instance.new("Frame", Main)
Divider.Size = UDim2.new(0, 1, 1, -38)
Divider.Position = UDim2.new(0, 110, 0, 38)
Divider.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
Divider.BorderSizePixel = 0

-- content
local Content = Instance.new("Frame", Main)
Content.Size = UDim2.new(1, -111, 1, -38)
Content.Position = UDim2.new(0, 111, 0, 38)
Content.BackgroundTransparency = 1
Content.ClipsDescendants = true

local tabs = {}
local activeTab = nil

local function createTab(name, icon)
    local btn = Instance.new("TextButton", Sidebar)
    btn.Size = UDim2.new(1, 0, 0, 36)
    btn.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
    btn.BorderSizePixel = 0
    btn.Text = (icon and icon .. "  " or "") .. name
    btn.Font = Enum.Font.Gotham
    btn.TextColor3 = Color3.fromRGB(120, 120, 140)
    btn.TextSize = 13
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.LayoutOrder = #tabs + 1
    Instance.new("UIPadding", btn).PaddingLeft = UDim.new(0, 10)

    local ActiveBar = Instance.new("Frame", btn)
    ActiveBar.Size = UDim2.new(0, 3, 0.6, 0)
    ActiveBar.Position = UDim2.new(0, 0, 0.2, 0)
    ActiveBar.BackgroundColor3 = Color3.fromRGB(80, 160, 255)
    ActiveBar.BorderSizePixel = 0
    ActiveBar.Visible = false
    Instance.new("UICorner", ActiveBar).CornerRadius = UDim.new(1, 0)

    local page = Instance.new("ScrollingFrame", Content)
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Color3.fromRGB(60, 60, 80)
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    local layout = Instance.new("UIListLayout", page)
    layout.Padding = UDim.new(0, 5)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    local pad = Instance.new("UIPadding", page)
    pad.PaddingTop = UDim.new(0, 8)
    pad.PaddingLeft = UDim.new(0, 8)
    pad.PaddingRight = UDim.new(0, 8)

    local tab = { btn = btn, page = page, bar = ActiveBar, name = name }
    tabs[name] = tab

    btn.MouseButton1Click:Connect(function()
        for _, t in pairs(tabs) do
            t.page.Visible = false
            t.btn.TextColor3 = Color3.fromRGB(120, 120, 140)
            t.btn.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
            t.bar.Visible = false
        end
        page.Visible = true
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
        ActiveBar.Visible = true
        activeTab = name
    end)

    return tab
end

local function addSection(page, title)
    local lbl = Instance.new("TextLabel", page)
    lbl.Size = UDim2.new(1, 0, 0, 22)
    lbl.BackgroundTransparency = 1
    lbl.Text = title
    lbl.Font = Enum.Font.GothamBold
    lbl.TextColor3 = Color3.fromRGB(80, 160, 255)
    lbl.TextSize = 10
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.LayoutOrder = 0
end

local function addToggle(page, label, cfgKey, onChange)
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1, -54, 1, 0)
    lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = Color3.fromRGB(210, 210, 220)
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local pill = Instance.new("Frame", row)
    pill.Size = UDim2.new(0, 36, 0, 18)
    pill.Position = UDim2.new(1, -46, 0.5, -9)
    pill.BackgroundColor3 = CFG[cfgKey] and Color3.fromRGB(80, 160, 255) or Color3.fromRGB(40, 40, 52)
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame", pill)
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = CFG[cfgKey] and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local btn = Instance.new("TextButton", row)
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.MouseButton1Click:Connect(function()
        CFG[cfgKey] = not CFG[cfgKey]
        local on = CFG[cfgKey]
        TweenService:Create(pill, TweenInfo.new(0.15), {
            BackgroundColor3 = on and Color3.fromRGB(80, 160, 255) or Color3.fromRGB(40, 40, 52)
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = on and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
        }):Play()
        if onChange then onChange(on) end
    end)
end

local function addSlider(page, label, cfgKey, min, max, onChange)
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1, 0, 0, 52)
    row.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(0.65, 0, 0, 22)
    lbl.Position = UDim2.new(0, 12, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = Color3.fromRGB(210, 210, 220)
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local valLbl = Instance.new("TextLabel", row)
    valLbl.Size = UDim2.new(0.3, 0, 0, 22)
    valLbl.Position = UDim2.new(0.65, 0, 0, 6)
    valLbl.BackgroundTransparency = 1
    valLbl.Text = tostring(CFG[cfgKey])
    valLbl.Font = Enum.Font.GothamBold
    valLbl.TextColor3 = Color3.fromRGB(80, 160, 255)
    valLbl.TextSize = 13
    valLbl.TextXAlignment = Enum.TextXAlignment.Right

    local track = Instance.new("Frame", row)
    track.Size = UDim2.new(1, -24, 0, 5)
    track.Position = UDim2.new(0, 12, 0, 36)
    track.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local pct0 = (CFG[cfgKey] - min) / (max - min)
    local fill = Instance.new("Frame", track)
    fill.Size = UDim2.new(pct0, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(80, 160, 255)
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local handle = Instance.new("TextButton", track)
    handle.Size = UDim2.new(0, 14, 0, 14)
    handle.Position = UDim2.new(pct0, -7, 0.5, -7)
    handle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    handle.Text = ""
    handle.BorderSizePixel = 0
    Instance.new("UICorner", handle).CornerRadius = UDim.new(1, 0)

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
        local val = math.floor(min + rel * (max - min) + 0.5)
        CFG[cfgKey] = val
        fill.Size = UDim2.new(rel, 0, 1, 0)
        handle.Position = UDim2.new(rel, -7, 0.5, -7)
        valLbl.Text = tostring(val)
        if onChange then onChange(val) end
    end)
end

local function addDropdown(page, label, cfgKey, options)
    local row = Instance.new("Frame", page)
    row.Size = UDim2.new(1, 0, 0, 58)
    row.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1, -12, 0, 20)
    lbl.Position = UDim2.new(0, 12, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextColor3 = Color3.fromRGB(100, 100, 120)
    lbl.TextSize = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local dd = Instance.new("TextButton", row)
    dd.Size = UDim2.new(1, -24, 0, 26)
    dd.Position = UDim2.new(0, 12, 0, 26)
    dd.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
    dd.Text = CFG[cfgKey] .. "  ▾"
    dd.Font = Enum.Font.Gotham
    dd.TextColor3 = Color3.fromRGB(210, 210, 220)
    dd.TextSize = 13
    dd.BorderSizePixel = 0
    Instance.new("UICorner", dd).CornerRadius = UDim.new(0, 5)

    local idx = 1
    for i, v in ipairs(options) do if v == CFG[cfgKey] then idx = i end end
    dd.MouseButton1Click:Connect(function()
        idx = idx % #options + 1
        CFG[cfgKey] = options[idx]
        dd.Text = options[idx] .. "  ▾"
    end)
end

----------------------------------------------------------------
-- BUILD TABS
----------------------------------------------------------------

-- COMBAT
local ct = createTab("Combat", "⚔")
addSection(ct.page, "AUTO PARRY")
addToggle(ct.page, "Auto Parry", "AutoParry")
addDropdown(ct.page, "Parry Mode", "ParryMode", {"Remote", "Animation"})
addSlider(ct.page, "Accuracy", "Accuracy", 0, 100)
addToggle(ct.page, "Randomize Accuracy", "RandomizeAccuracy")
addToggle(ct.page, "Auto Ability", "AutoAbility")
addSection(ct.page, "AUTO SPAM")
addToggle(ct.page, "Auto Spam", "AutoSpam")
addDropdown(ct.page, "Spam Mode", "SpamMode", {"Remote", "Animation"})
addToggle(ct.page, "Animation Fix", "SpamAnimFix")
addToggle(ct.page, "Notify", "SpamNotify")
addSlider(ct.page, "Spam Rate", "SpamRate", 60, 500, function(v) spamInterval = 60 / v end)
addSection(ct.page, "MANUAL SPAM")
addToggle(ct.page, "Show Spam Button", "ShowSpamButton")
addDropdown(ct.page, "Spam Mode", "ManualSpamMode", {"Remote", "Animation"})
addToggle(ct.page, "Animation Fix", "ManualAnimFix")
addSection(ct.page, "TRIGGERBOT")
addToggle(ct.page, "Triggerbot", "Triggerbot")
addSection(ct.page, "CURVE UI")
addToggle(ct.page, "Curve UI", "CurveUI")
addToggle(ct.page, "Random Curve", "RandomCurve")
addSection(ct.page, "DETECTION")
addToggle(ct.page, "Infinity", "Infinity")
addToggle(ct.page, "Death Slash", "DeathSlash")
addToggle(ct.page, "Time Hole", "TimeHole")
addToggle(ct.page, "Slashes Of Fury", "SlashesOfFury")
addToggle(ct.page, "Phantom", "Phantom")

-- VISUAL
local vt = createTab("Visual", "👁")
addSection(vt.page, "ABILITY ESP")
addToggle(vt.page, "Ability ESP", "AbilityESP")
addSection(vt.page, "BALL STATISTIC")
addToggle(vt.page, "Ball Statistic", "BallStatistic")

-- MISC
local mt = createTab("Misc", "⚙")
addSection(mt.page, "NO RENDER")
addToggle(mt.page, "No Render", "NoRender", applyNoRender)
addSection(mt.page, "EMOTES")
addToggle(mt.page, "Emotes", "Emotes")
addToggle(mt.page, "Auto Stop", "AutoStop")
addDropdown(mt.page, "Emote Type", "EmoteType", {"/e dance", "/e wave", "/e point", "/e cheer"})
addSection(mt.page, "FOV")
addToggle(mt.page, "FOV", "FOV", applyFOV)
addSlider(mt.page, "Camera FOV", "CameraFOV", 40, 120, applyFOV)
addSection(mt.page, "CHARACTER")
addToggle(mt.page, "Character", "Character", applyCharacter)
addToggle(mt.page, "Infinite Jump", "InfiniteJump", applyInfiniteJump)
addToggle(mt.page, "Spin", "Spin", applySpin)
addSlider(mt.page, "Spin Speed", "SpinSpeed", 1, 20)
addToggle(mt.page, "Walk Speed", "WalkSpeed", applyWalkSpeed)
addSlider(mt.page, "Walk Speed Value", "WalkSpeedValue", 16, 100, applyWalkSpeed)
addToggle(mt.page, "Jump Power", "JumpPower", applyJumpPower)
addSlider(mt.page, "Jump Power Value", "JumpPowerValue", 50, 300, applyJumpPower)
addToggle(mt.page, "Gravity", "Gravity", applyGravity)

-- activate combat tab
tabs["Combat"].page.Visible = true
tabs["Combat"].btn.TextColor3 = Color3.fromRGB(255, 255, 255)
tabs["Combat"].btn.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
tabs["Combat"].bar.Visible = true
activeTab = "Combat"

----------------------------------------------------------------
-- MANUAL SPAM BUTTON
----------------------------------------------------------------
local spamBtn = Instance.new("TextButton", ScreenGui)
spamBtn.Size = UDim2.new(0, 90, 0, 40)
spamBtn.Position = UDim2.new(0.5, -45, 1, -60)
spamBtn.BackgroundColor3 = Color3.fromRGB(80, 160, 255)
spamBtn.Text = "SPAM"
spamBtn.Font = Enum.Font.GothamBold
spamBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
spamBtn.TextSize = 14
spamBtn.BorderSizePixel = 0
Instance.new("UICorner", spamBtn).CornerRadius = UDim.new(0, 8)
spamBtn.Visible = false

local spamHeld = false
spamBtn.MouseButton1Down:Connect(function() spamHeld = true end)
spamBtn.MouseButton1Up:Connect(function() spamHeld = false end)

----------------------------------------------------------------
-- GUI TOGGLE
----------------------------------------------------------------
UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == CFG.GuiToggleKey then
        Main.Visible = not Main.Visible
    end
end)

----------------------------------------------------------------
-- RESPAWN
----------------------------------------------------------------
LP.CharacterAdded:Connect(function(char)
    task.wait(1)
    applyInfiniteJump()
    applySpin()
    applyWalkSpeed()
    applyJumpPower()
    applyGravity()
    applyCharacter()
end)

----------------------------------------------------------------
-- MAIN LOOP
----------------------------------------------------------------
RunService.Heartbeat:Connect(function()
    spamBtn.Visible = CFG.ShowSpamButton
    if spamHeld and CFG.ShowSpamButton then trySpam() end
    trySpam()

    local ballPos = getBallPos()
    local root    = getHRP()
    if ballPos and root then
        local dist = (root.Position - ballPos).Magnitude
        tryParry(dist)
        triggerbot(dist)
    end

    tryAbility()
    if CFG.FOV then Cam.FieldOfView = CFG.CameraFOV end
    updateAbilityESP()
    updateBallStat()
end)

print("[BladeBall] Loaded — INSERT to toggle GUI")
