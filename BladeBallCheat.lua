--[[
    BladeBall Cheat v4.0 — full rebuild
    Executor: Wave / UNC-compatible
    Toggle GUI: RightShift
]]

---------------------------------------------------------------- SERVICES
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui        = game:GetService("StarterGui")
local Workspace         = game:GetService("Workspace")

local LP  = Players.LocalPlayer
local Cam = Workspace.CurrentCamera

---------------------------------------------------------------- NOTIFY
local function notify(title, text)
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title=title, Text=text, Duration=3})
    end)
end

---------------------------------------------------------------- CONFIG
local CFG = {
    AutoParry      = false,
    AutoSpam       = false,
    SpamRate       = 300,   -- RPM
    AutoAbility    = false,
    InfiniteJump   = false,
    WalkSpeed      = false,
    WalkSpeedVal   = 36,
    Triggerbot     = false,
    TriggerRange   = 12,
}

---------------------------------------------------------------- HELPERS
local function getChar()  return LP.Character end
local function getHRP()   local c=getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()   local c=getChar() return c and c:FindFirstChildOfClass("Humanoid") end

---------------------------------------------------------------- REMOTES (confirmed live dump 2026-12-07)
-- ParryAttempt      [RemoteEvent]   — server validates parry
-- ParryAttemptAll   [RemoteEvent]   — server→all clients when anyone parries
-- ParryButtonPress  [BindableEvent] — game's own input path
-- ParryTester       [BindableEvent] — internal parry trigger
-- RequestAbilityUse [RemoteEvent]   — ability use
-- BallAdded/BallRemoved [RemoteEvent]

local _rem, _bindable, _tester, _parryAll, _ability

local function setupRemotes()
    local r = ReplicatedStorage:FindFirstChild("Remotes")
    if not r then task.delay(1, setupRemotes) return end

    _rem      = r:FindFirstChild("ParryAttempt")
    _bindable = r:FindFirstChild("ParryButtonPress")
    _tester   = r:FindFirstChild("ParryTester")
    _parryAll = r:FindFirstChild("ParryAttemptAll")
    _ability  = r:FindFirstChild("RequestAbilityUse")

    if not _rem then task.delay(0.5, setupRemotes) return end

    -- hook: anyone parries → we parry too (AutoParry event path)
    if _parryAll then
        _parryAll.OnClientEvent:Connect(function()
            if CFG.AutoParry then doParry() end
        end)
    end

    notify("BladeBall", "✓ Remotes hooked!")
    print("[BB] Remotes ready — ParryAttempt:" .. tostring(_rem ~= nil)
        .. " Bindable:" .. tostring(_bindable ~= nil)
        .. " Tester:" .. tostring(_tester ~= nil))
end

-- forward declare
local doParry

local lastParry = 0
doParry = function()
    local now = tick()
    if now - lastParry < 0.1 then return end
    lastParry = now
    if _tester   and _tester.Parent   then pcall(function() _tester:Fire() end) end
    if _bindable and _bindable.Parent then pcall(function() _bindable:Fire() end) end
    if _rem      and _rem.Parent      then pcall(function() _rem:FireServer() end) end
end

task.defer(setupRemotes)

---------------------------------------------------------------- BALL
local function getBallPos()
    local folder = Workspace:FindFirstChild("Balls")
    if folder then
        local c = folder:GetChildren()
        if c[1] then
            local b = c[1]
            if b:IsA("BasePart") then return b.Position end
            if b:IsA("Model") and b.PrimaryPart then return b.PrimaryPart.Position end
        end
    end
    for _, v in ipairs(Workspace:GetChildren()) do
        if v.Name:lower():find("ball") then
            if v:IsA("BasePart") then return v.Position end
            if v:IsA("Model") and v.PrimaryPart then return v.PrimaryPart.Position end
        end
    end
    return nil
end

---------------------------------------------------------------- AVATAR
local function makeAcc(name, meshId, texId, scale, attName)
    local char = getChar() if not char then notify("Avatar","No char") return end
    local hum  = getHum()  if not hum  then notify("Avatar","No hum") return end
    for _, v in ipairs(char:GetChildren()) do
        if v:IsA("Accessory") and v.Name == name then v:Destroy() end
    end
    local acc    = Instance.new("Accessory") acc.Name = name
    local handle = Instance.new("Part", acc)
    handle.Name="Handle" handle.Size=Vector3.new(1,1,1)
    handle.CanCollide=false handle.Anchored=false handle.Massless=true
    local mesh = Instance.new("SpecialMesh", handle)
    mesh.MeshType=Enum.MeshType.FileMesh mesh.MeshId=meshId
    mesh.TextureId=texId mesh.Scale=scale
    local att = Instance.new("Attachment", handle)
    att.Name=attName att.Position=Vector3.new(0,0,0)
    acc.Parent = workspace
    hum:AddAccessory(acc)
    notify("Avatar", name .. " applied!")
end

local function addKorblox()
    makeAcc("KorbloxLeg","rbxassetid://48474311","rbxassetid://48474312",
        Vector3.new(1,1,1),"LeftFootAttachment")
end

local function addHeadless()
    makeAcc("HeadlessHead","rbxassetid://134082578","rbxassetid://134082579",
        Vector3.new(1,1,1),"HatAttachment")
    local char = getChar() if not char then return end
    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        head.Transparency = 1
        for _, d in ipairs(head:GetDescendants()) do
            if d:IsA("Decal") then d.Transparency = 1 end
            -- SpecialMesh has no Transparency property, skip it
        end
    end
end

local function removeAccs()
    local char = getChar() if not char then return end
    for _, v in ipairs(char:GetChildren()) do
        if v:IsA("Accessory") then v:Destroy() end
    end
    local head = char:FindFirstChild("Head")
    if head then
        head.Transparency=0
        for _, d in ipairs(head:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("SpecialMesh") then d.Transparency=0 end
        end
    end
    notify("Avatar","Cleared!")
end

local function setBodyColor(r,g,b)
    local char = getChar() if not char then return end
    local col = Color3.fromRGB(r,g,b)
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then p.Color=col end
    end
end

---------------------------------------------------------------- MISC
local jumpConn
local function applyInfJump()
    if jumpConn then jumpConn:Disconnect() jumpConn=nil end
    if not CFG.InfiniteJump then return end
    jumpConn = UserInputService.JumpRequest:Connect(function()
        local h = getHum() if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end)
end

local function applyWS()
    local h = getHum() if h then h.WalkSpeed = CFG.WalkSpeed and CFG.WalkSpeedVal or 16 end
end

LP.CharacterAdded:Connect(function()
    task.wait(1)
    applyInfJump()
    applyWS()
end)

---------------------------------------------------------------- THEME
local T = {
    BG      = Color3.fromRGB(12,12,12),
    PANEL   = Color3.fromRGB(18,18,18),
    CARD    = Color3.fromRGB(24,24,24),
    TEXT    = Color3.fromRGB(220,220,220),
    SUB     = Color3.fromRGB(90,90,90),
    ON      = Color3.fromRGB(200,200,200),
    OFF     = Color3.fromRGB(40,40,40),
    STROKE  = Color3.fromRGB(35,35,35),
    WHITE   = Color3.fromRGB(255,255,255),
    GOLD    = Color3.fromRGB(180,160,100),
    RED     = Color3.fromRGB(180,60,60),
}

---------------------------------------------------------------- GUI
-- destroy old instance if re-injecting
if gethui then
    local old = gethui():FindFirstChild("BBCheat")
    if old then old:Destroy() end
else
    local old = LP.PlayerGui:FindFirstChild("BBCheat")
    if old then old:Destroy() end
end

local SG = Instance.new("ScreenGui")
SG.Name           = "BBCheat"
SG.ResetOnSpawn   = false
SG.IgnoreGuiInset = true
SG.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
SG.Parent         = (gethui and gethui()) or LP.PlayerGui

-- Main window
local WIN_W, WIN_H, SB_W = 460, 500, 120

local Win = Instance.new("Frame", SG)
Win.Name             = "Win"
Win.Size             = UDim2.new(0, WIN_W, 0, WIN_H)
Win.Position         = UDim2.new(0.5, -WIN_W/2, 0.5, -WIN_H/2)
Win.BackgroundColor3 = T.BG
Win.BorderSizePixel  = 0
Win.Active           = true
Win.Draggable        = true
Win.ClipsDescendants = true
Instance.new("UICorner", Win).CornerRadius = UDim.new(0,10)
local _ws = Instance.new("UIStroke", Win)
_ws.Color=T.STROKE _ws.Thickness=1 _ws.ApplyStrokeMode=Enum.ApplyStrokeMode.Border

-- Title bar
local Bar = Instance.new("Frame", Win)
Bar.Size=UDim2.new(1,0,0,38) Bar.Position=UDim2.new(0,0,0,0)
Bar.BackgroundColor3=T.PANEL Bar.BorderSizePixel=0
-- fix rounded bottom of title bar
local _barfix = Instance.new("Frame", Bar)
_barfix.Size=UDim2.new(1,0,0.5,0) _barfix.Position=UDim2.new(0,0,0.5,0)
_barfix.BackgroundColor3=T.PANEL _barfix.BorderSizePixel=0

local _dot = Instance.new("Frame", Bar)
_dot.Size=UDim2.new(0,7,0,7) _dot.Position=UDim2.new(0,12,0.5,-3.5)
_dot.BackgroundColor3=T.WHITE _dot.BorderSizePixel=0
Instance.new("UICorner",_dot).CornerRadius=UDim.new(1,0)

local _title = Instance.new("TextLabel", Bar)
_title.Size=UDim2.new(0,160,1,0) _title.Position=UDim2.new(0,26,0,0)
_title.BackgroundTransparency=1 _title.Text="bladeball"
_title.Font=Enum.Font.Gotham _title.TextColor3=T.TEXT _title.TextSize=14
_title.TextXAlignment=Enum.TextXAlignment.Left

local _hint = Instance.new("TextLabel", Bar)
_hint.Size=UDim2.new(0,110,1,0) _hint.Position=UDim2.new(1,-115,0,0)
_hint.BackgroundTransparency=1 _hint.Text="RSHIFT · hide"
_hint.Font=Enum.Font.Gotham _hint.TextColor3=T.SUB _hint.TextSize=11
_hint.TextXAlignment=Enum.TextXAlignment.Right

-- Sidebar (left column — just buttons, transparent bg)
local SB = Instance.new("Frame", Win)
SB.Name="SB"
SB.Size=UDim2.new(0,SB_W,1,-38)
SB.Position=UDim2.new(0,0,0,38)
SB.BackgroundTransparency=1
SB.BorderSizePixel=0

local _sbl = Instance.new("UIListLayout", SB)
_sbl.Padding=UDim.new(0,3)
_sbl.SortOrder=Enum.SortOrder.LayoutOrder
local _sbp = Instance.new("UIPadding", SB)
_sbp.PaddingTop=UDim.new(0,8) _sbp.PaddingLeft=UDim.new(0,6) _sbp.PaddingRight=UDim.new(0,6)

-- Divider
local Div = Instance.new("Frame", Win)
Div.Size=UDim2.new(0,1,1,-38) Div.Position=UDim2.new(0,SB_W,0,38)
Div.BackgroundColor3=T.STROKE Div.BorderSizePixel=0

-- Content area
local CA = Instance.new("Frame", Win)
CA.Size=UDim2.new(1,-SB_W-1,1,-38)
CA.Position=UDim2.new(0,SB_W+1,0,38)
CA.BackgroundTransparency=1
CA.ClipsDescendants=true
CA.BorderSizePixel=0

---------------------------------------------------------------- TAB SYSTEM
local tabs = {}
local tabCount = 0

local function switchTab(name)
    for n, t in pairs(tabs) do
        local on = n==name
        t.page.Visible=on
        t.btn.Font             = on and Enum.Font.GothamBold or Enum.Font.Gotham
        t.btn.TextColor3       = on and T.TEXT or T.SUB
        t.btn.BackgroundTransparency = on and 0 or 1
    end
end

local function newTab(name)
    tabCount = tabCount + 1

    local btn = Instance.new("TextButton", SB)
    btn.Size=UDim2.new(1,0,0,36)
    btn.BackgroundColor3=T.CARD
    btn.BackgroundTransparency=1
    btn.BorderSizePixel=0
    btn.Text=name
    btn.Font=Enum.Font.Gotham
    btn.TextColor3=T.SUB
    btn.TextSize=13
    btn.TextXAlignment=Enum.TextXAlignment.Left
    btn.LayoutOrder=tabCount
    local _bp=Instance.new("UIPadding",btn) _bp.PaddingLeft=UDim.new(0,10)
    Instance.new("UICorner",btn).CornerRadius=UDim.new(0,7)

    local page = Instance.new("ScrollingFrame", CA)
    page.Size=UDim2.new(1,0,1,0)
    page.BackgroundTransparency=1
    page.BorderSizePixel=0
    page.ScrollBarThickness=3
    page.ScrollBarImageColor3=T.STROKE
    page.CanvasSize=UDim2.new(0,0,0,0)
    page.AutomaticCanvasSize=Enum.AutomaticSize.Y
    page.Visible=false

    local ll=Instance.new("UIListLayout",page)
    ll.Padding=UDim.new(0,6) ll.SortOrder=Enum.SortOrder.LayoutOrder
    local pp=Instance.new("UIPadding",page)
    pp.PaddingTop=UDim.new(0,10) pp.PaddingLeft=UDim.new(0,10)
    pp.PaddingRight=UDim.new(0,10) pp.PaddingBottom=UDim.new(0,10)

    tabs[name]={btn=btn,page=page}
    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    return page
end

---------------------------------------------------------------- COMPONENTS
local oc = {} -- order counter per page
local function no(p) oc[p]=(oc[p] or 0)+1 return oc[p] end

local function sec(p, txt)
    local f=Instance.new("Frame",p)
    f.Size=UDim2.new(1,0,0,20) f.BackgroundTransparency=1 f.LayoutOrder=no(p)
    local l=Instance.new("TextLabel",f)
    l.Size=UDim2.new(1,0,1,0) l.BackgroundTransparency=1
    l.Text=txt:upper() l.Font=Enum.Font.GothamBold
    l.TextColor3=T.SUB l.TextSize=10 l.TextXAlignment=Enum.TextXAlignment.Left
end

local function tog(p, label, key, cb)
    local row=Instance.new("Frame",p)
    row.Size=UDim2.new(1,0,0,36) row.BackgroundColor3=T.CARD
    row.BorderSizePixel=0 row.LayoutOrder=no(p)
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,8)
    local _rs=Instance.new("UIStroke",row) _rs.Color=T.STROKE _rs.Thickness=1

    local lbl=Instance.new("TextLabel",row)
    lbl.Size=UDim2.new(1,-58,1,0) lbl.Position=UDim2.new(0,12,0,0)
    lbl.BackgroundTransparency=1 lbl.Text=label
    lbl.Font=Enum.Font.Gotham lbl.TextColor3=T.TEXT lbl.TextSize=13
    lbl.TextXAlignment=Enum.TextXAlignment.Left

    local pill=Instance.new("Frame",row)
    pill.Size=UDim2.new(0,38,0,20) pill.Position=UDim2.new(1,-50,0.5,-10)
    pill.BackgroundColor3=CFG[key] and T.ON or T.OFF pill.BorderSizePixel=0
    Instance.new("UICorner",pill).CornerRadius=UDim.new(1,0)
    local _ps=Instance.new("UIStroke",pill) _ps.Color=T.STROKE _ps.Thickness=1

    local knob=Instance.new("Frame",pill)
    knob.Size=UDim2.new(0,14,0,14)
    knob.Position=CFG[key] and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)
    knob.BackgroundColor3=T.WHITE knob.BorderSizePixel=0
    Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)

    local overlay=Instance.new("TextButton",row)
    overlay.Size=UDim2.new(1,0,1,0) overlay.BackgroundTransparency=1 overlay.Text=""
    overlay.MouseButton1Click:Connect(function()
        CFG[key]=not CFG[key]
        local on=CFG[key]
        TweenService:Create(pill,TweenInfo.new(0.15),{BackgroundColor3=on and T.ON or T.OFF}):Play()
        TweenService:Create(knob,TweenInfo.new(0.15),{Position=on and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)}):Play()
        if cb then cb(on) end
    end)
end

local function sld(p, label, key, mn, mx, step)
    step=step or 1
    local row=Instance.new("Frame",p)
    row.Size=UDim2.new(1,0,0,52) row.BackgroundColor3=T.CARD
    row.BorderSizePixel=0 row.LayoutOrder=no(p)
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,8)
    local _rs=Instance.new("UIStroke",row) _rs.Color=T.STROKE _rs.Thickness=1

    local lbl=Instance.new("TextLabel",row)
    lbl.Size=UDim2.new(0.6,0,0,24) lbl.Position=UDim2.new(0,12,0,6)
    lbl.BackgroundTransparency=1 lbl.Text=label
    lbl.Font=Enum.Font.Gotham lbl.TextColor3=T.TEXT lbl.TextSize=13
    lbl.TextXAlignment=Enum.TextXAlignment.Left

    local vl=Instance.new("TextLabel",row)
    vl.Size=UDim2.new(0.35,0,0,24) vl.Position=UDim2.new(0.6,0,0,6)
    vl.BackgroundTransparency=1 vl.Text=tostring(CFG[key])
    vl.Font=Enum.Font.GothamBold vl.TextColor3=T.TEXT vl.TextSize=13
    vl.TextXAlignment=Enum.TextXAlignment.Right

    local track=Instance.new("Frame",row)
    track.Size=UDim2.new(1,-24,0,5) track.Position=UDim2.new(0,12,0,38)
    track.BackgroundColor3=T.OFF track.BorderSizePixel=0
    Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)

    local pct=(CFG[key]-mn)/(mx-mn)
    local fill=Instance.new("Frame",track)
    fill.Size=UDim2.new(pct,0,1,0) fill.BackgroundColor3=T.ON fill.BorderSizePixel=0
    Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)

    local handle=Instance.new("TextButton",track)
    handle.Size=UDim2.new(0,14,0,14) handle.Position=UDim2.new(pct,-7,0.5,-7)
    handle.BackgroundColor3=T.WHITE handle.Text="" handle.BorderSizePixel=0
    Instance.new("UICorner",handle).CornerRadius=UDim.new(1,0)

    local drag=false
    handle.MouseButton1Down:Connect(function() drag=true end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if not drag or i.UserInputType~=Enum.UserInputType.MouseMovement then return end
        local abs=track.AbsolutePosition local sz=track.AbsoluteSize
        local rel=math.clamp((i.Position.X-abs.X)/sz.X,0,1)
        local val=math.floor((mn+rel*(mx-mn))/step+0.5)*step
        val=math.clamp(val,mn,mx)
        CFG[key]=val
        local nr=(val-mn)/(mx-mn)
        fill.Size=UDim2.new(nr,0,1,0)
        handle.Position=UDim2.new(nr,-7,0.5,-7)
        vl.Text=tostring(val)
    end)
end

local function btn(p, label, bg, cb)
    local b=Instance.new("TextButton",p)
    b.Size=UDim2.new(1,0,0,36) b.BackgroundColor3=bg or T.CARD
    b.BorderSizePixel=0 b.Text=label b.Font=Enum.Font.GothamBold
    b.TextColor3=T.TEXT b.TextSize=13 b.LayoutOrder=no(p)
    Instance.new("UICorner",b).CornerRadius=UDim.new(0,8)
    local _bs=Instance.new("UIStroke",b) _bs.Color=T.STROKE _bs.Thickness=1
    b.MouseButton1Click:Connect(function()
        if cb then cb() end
    end)
end

local function lbl(p, text, col)
    local l=Instance.new("TextLabel",p)
    l.Size=UDim2.new(1,0,0,22) l.BackgroundTransparency=1
    l.Text=text l.Font=Enum.Font.Gotham
    l.TextColor3=col or T.SUB l.TextSize=12
    l.TextXAlignment=Enum.TextXAlignment.Left l.TextWrapped=true
    l.LayoutOrder=no(p)
end

local function colBtn(p, name, r, g, b)
    local row=Instance.new("Frame",p)
    row.Size=UDim2.new(1,0,0,36) row.BackgroundColor3=T.CARD
    row.BorderSizePixel=0 row.LayoutOrder=no(p)
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,8)
    local _rs=Instance.new("UIStroke",row) _rs.Color=T.STROKE _rs.Thickness=1

    local sw=Instance.new("Frame",row)
    sw.Size=UDim2.new(0,18,0,18) sw.Position=UDim2.new(0,10,0.5,-9)
    sw.BackgroundColor3=Color3.fromRGB(r,g,b) sw.BorderSizePixel=0
    Instance.new("UICorner",sw).CornerRadius=UDim.new(0,4)

    local nl=Instance.new("TextLabel",row)
    nl.Size=UDim2.new(1,-90,1,0) nl.Position=UDim2.new(0,36,0,0)
    nl.BackgroundTransparency=1 nl.Text=name
    nl.Font=Enum.Font.Gotham nl.TextColor3=T.TEXT nl.TextSize=13
    nl.TextXAlignment=Enum.TextXAlignment.Left

    local ab=Instance.new("TextButton",row)
    ab.Size=UDim2.new(0,52,0,24) ab.Position=UDim2.new(1,-58,0.5,-12)
    ab.BackgroundColor3=T.CARD ab.Text="Apply"
    ab.Font=Enum.Font.GothamBold ab.TextColor3=T.TEXT ab.TextSize=12
    ab.BorderSizePixel=0
    Instance.new("UICorner",ab).CornerRadius=UDim.new(0,6)
    ab.MouseButton1Click:Connect(function() setBodyColor(r,g,b) end)
end

---------------------------------------------------------------- BUILD TABS

-- COMBAT
local cp = newTab("Combat")
sec(cp,"Auto Parry")
tog(cp,"Auto Parry","AutoParry")
sec(cp,"Auto Spam")
tog(cp,"Auto Spam","AutoSpam")
sld(cp,"Spam Rate (RPM)","SpamRate",60,600,10)
sec(cp,"Triggerbot")
tog(cp,"Triggerbot","Triggerbot")
sld(cp,"Range (studs)","TriggerRange",5,50,1)
sec(cp,"Ability")
tog(cp,"Auto Ability","AutoAbility")

-- MISC
local mp = newTab("Misc")
sec(mp,"Movement")
tog(mp,"Infinite Jump","InfiniteJump",applyInfJump)
tog(mp,"Walk Speed","WalkSpeed",applyWS)
sld(mp,"Speed Value","WalkSpeedVal",16,100,2)

-- AVATAR
local ap = newTab("Avatar")
sec(ap,"Quick Add")
lbl(ap,"⚠ Visual only — local client",T.GOLD)
btn(ap,"Add Korblox Leg",    Color3.fromRGB(22,22,22), addKorblox)
btn(ap,"Add Headless Head",  Color3.fromRGB(18,18,18), addHeadless)
btn(ap,"Remove Accessories", Color3.fromRGB(40,20,20), removeAccs)
sec(ap,"Body Color")
colBtn(ap,"Black",   17,  17,  17)
colBtn(ap,"White",  240, 240, 240)
colBtn(ap,"Red",    196,  40,  40)
colBtn(ap,"Blue",    30, 100, 220)
colBtn(ap,"Lime",    75, 200,  75)
colBtn(ap,"Gold",   220, 160,  30)

-- activate Combat by default
switchTab("Combat")

---------------------------------------------------------------- BALL TRACKING
local function getBall()
    local folder = Workspace:FindFirstChild("Balls")
    if folder then
        local c = folder:GetChildren()
        if c[1] then return c[1] end
    end
    for _, v in ipairs(Workspace:GetChildren()) do
        if v.Name:lower():find("ball") then
            if v:IsA("BasePart") or (v:IsA("Model") and v.PrimaryPart) then
                return v
            end
        end
    end
    return nil
end

local function getBallPart()
    local b = getBall()
    if not b then return nil end
    if b:IsA("BasePart") then return b end
    if b:IsA("Model") then return b.PrimaryPart end
    return nil
end

-- Returns true if ball is heading toward player and will arrive within timeThresh seconds
local function ballHeadingToMe(timeThresh)
    local root = getHRP()
    if not root then return false end
    local bp = getBallPart()
    if not bp then return false end

    local ballPos = bp.Position
    local ballVel = bp.AssemblyLinearVelocity
    local myPos   = root.Position
    local dist    = (myPos - ballPos).Magnitude

    -- Ball must be within reasonable distance
    if dist > 60 then return false end

    -- Check if ball velocity is pointing toward player
    if ballVel.Magnitude < 1 then return false end
    local toMe = (myPos - ballPos).Unit
    local dot  = toMe:Dot(ballVel.Unit)

    -- dot > 0.5 means ball is heading roughly toward player
    if dot < 0.5 then return false end

    -- Predict time to reach player
    local timeToReach = dist / ballVel.Magnitude
    return timeToReach <= timeThresh
end

---------------------------------------------------------------- MAIN LOOP
local lastSpam    = 0
local lastAbility = 0

RunService.Heartbeat:Connect(function()
    -- AutoParry: fires when ball is heading toward player and ~0.4s away
    -- 0.4s threshold accounts for network latency + server processing
    if CFG.AutoParry then
        if ballHeadingToMe(0.4) then
            doParry()
        end
    end

    -- AutoSpam: rate-limited fire regardless of ball direction
    if CFG.AutoSpam then
        local now = tick()
        local iv  = 60 / math.max(CFG.SpamRate, 1)
        if now - lastSpam >= iv then
            lastSpam = now
            doParry()
        end
    end

    -- Triggerbot: fires when ball is within range (no direction check)
    if CFG.Triggerbot then
        local bp   = getBallPart()
        local root = getHRP()
        if bp and root and (root.Position - bp.Position).Magnitude <= CFG.TriggerRange then
            doParry()
        end
    end

    -- AutoAbility
    if CFG.AutoAbility and _ability and _ability.Parent then
        local now = tick()
        if now - lastAbility >= 1 then
            lastAbility = now
            pcall(function() _ability:FireServer() end)
        end
    end
end)

---------------------------------------------------------------- TOGGLE KEY
UserInputService.InputBegan:Connect(function(inp,gpe)
    if gpe then return end
    if inp.KeyCode==Enum.KeyCode.RightShift then
        Win.Visible=not Win.Visible
    end
end)

notify("BladeBall","✓ Loaded! RightShift to toggle")
print("[BB] v4.0 loaded")
