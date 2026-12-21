-- =============================================================
--  DROPZONE METHODS + SCRIPT (final merged + soft aimbot)
--  K = ESP ON/OFF | Y = Recoil ON/OFF | U = Soft Aim ON/OFF
-- =============================================================

if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer
while not LP do task.wait() LP = Players.LocalPlayer end
LP:WaitForChild("PlayerGui")

----------------------------------------------------------------
-- 1) CLEANUP NG LUMANG RUN
----------------------------------------------------------------
if getgenv then
    for _, k in ipairs({"__CamlockEspCleanup", "__CamlockCleanup", "__ChamsCleanup"}) do
        if getgenv()[k] then pcall(getgenv()[k]) end
    end
end
pcall(function() RunService:UnbindFromRenderStep("CamlockStep") end)
pcall(function() RunService:UnbindFromRenderStep("ChamsStep") end)
pcall(function() RunService:UnbindFromRenderStep("SoftAimStep") end)

local parents = {}
pcall(function() table.insert(parents, game:GetService("CoreGui")) end)
if LP:FindFirstChild("PlayerGui") then table.insert(parents, LP.PlayerGui) end
if gethui then
    local okH, h = pcall(gethui)
    if okH and h then table.insert(parents, h) end
end
for _, parent in ipairs(parents) do
    for _, c in ipairs(parent:GetChildren()) do
        if c.Name == "ChamsHolder" or c.Name == "CamlockBtn" or c.Name == "ExilWatermark" then
            pcall(function() c:Destroy() end)
        end
    end
end

local holder = Instance.new("Folder")
holder.Name = "ChamsHolder"
local okH2 = pcall(function() holder.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not okH2 then holder.Parent = LP:WaitForChild("PlayerGui") end

----------------------------------------------------------------
-- 3) ESP / CHAMS  (K = ON/OFF)
----------------------------------------------------------------
local E = {
    Enabled = true,
    ToggleKey = Enum.KeyCode.K,
    Fill = Color3.fromRGB(255, 255, 255),
    Outline = Color3.fromRGB(255, 0, 0),
    FillTransparency = 1,
    OutlineFadeStart = 100,
    OutlineFadeEnd = 800,
    OutlineFarTransparency = 0.25,
    MaxDistance = 17850,
    ShowNPCs = true,
    TeamCheck = false,
    MaxHighlights = 20,
    HPBar = true,
    HideGameNames = true,
}

local tracked = {}
local models = {}

local function tryAdd(inst)
    if inst.ClassName == "Humanoid" or (inst.Name == "HumanoidRootPart" and inst:IsA("BasePart")) then
        local m = inst.Parent
        if m and m:IsA("Model") then models[m] = true end
    end
end
local cAdded = workspace.DescendantAdded:Connect(tryAdd)
task.spawn(function()
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        tryAdd(d)
        n += 1
        if n % 1500 == 0 then task.wait() end -- iwas freeze/hitch sa load
    end
end)

local function create(model)
    local hl = Instance.new("Highlight")
    hl.Adornee = model
    hl.FillColor = E.Fill
    hl.FillTransparency = E.FillTransparency
    hl.OutlineColor = E.Outline
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = holder

    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.new(3.5, 0, 0.06, 0)
    bb.StudsOffsetWorldSpace = Vector3.new(0, -3.7, 0)
    bb.AlwaysOnTop = true
    bb.LightInfluence = 0
    bb.Enabled = false
    bb.Parent = holder

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(1, 0, 1, 0)
    bg.BackgroundColor3 = Color3.new(0, 0, 0)
    bg.BackgroundTransparency = 0.3
    bg.BorderSizePixel = 0
    bg.Parent = bb

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(1, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    fill.BorderSizePixel = 0
    fill.Parent = bg

    local o = {hl = hl, bb = bb, fill = fill, frac = -1, ot = -1}
    tracked[model] = o
    return o
end

local function remove(model)
    local o = tracked[model]
    if o then
        pcall(function() o.hl:Destroy() end)
        pcall(function() o.bb:Destroy() end)
        tracked[model] = nil
    end
end

local espAcc = 0

local function espStep(dt)
    espAcc += dt
    if espAcc < 0.1 then return end
    espAcc = 0

    local cam = workspace.CurrentCamera
    if not cam then return end
    local on = E.Enabled and not (getgenv and getgenv().ChamsOff)
    local camPos = cam.CFrame.Position

    local shownList = {}
    for model in pairs(models) do
        if not model.Parent or not model:IsDescendantOf(workspace) then
            models[model] = nil
            remove(model)
        elseif model ~= LP.Character then
            local o = tracked[model] or create(model)

            local hum = o.hum
            if not hum or hum.Parent ~= model then
                hum = model:FindFirstChildOfClass("Humanoid")
                o.hum = hum
            end
            local root = o.root
            if not root or root.Parent ~= model then
                root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
                    or model:FindFirstChild("Torso") or model:FindFirstChild("Head")
                o.root = root
            end

            if E.HideGameNames and hum and not o.nameHidden then
                o.nameHidden = true
                pcall(function() hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
            end

            local plr = (E.TeamCheck or not E.ShowNPCs) and Players:GetPlayerFromCharacter(model) or nil
            local hide = (not on) or (not root)
                or (hum and hum.Health <= 0)
                or (not E.ShowNPCs and not plr)
                or (E.TeamCheck and plr and plr.Team ~= nil and plr.Team == LP.Team)
            if not hide and (root.Position - camPos).Magnitude > E.MaxDistance then
                hide = true
            end

            if hide then
                if o.shown ~= false then
                    o.shown = false
                    o.hl.Enabled = false
                    o.hlOn = false
                    o.bb.Enabled = false
                    o.bbOn = false
                end
            else
                o.shown = true
                o.dist = (root.Position - camPos).Magnitude
                table.insert(shownList, o)

                local t = math.clamp((o.dist - E.OutlineFadeStart) / math.max(E.OutlineFadeEnd - E.OutlineFadeStart, 1), 0, 1)
                local ot = math.floor(t * E.OutlineFarTransparency * 20 + 0.5) / 20
                if o.ot ~= ot then
                    o.ot = ot
                    o.hl.OutlineTransparency = ot
                end
                if o.adornee ~= root then
                    o.adornee = root
                    o.bb.Adornee = root
                end
                if o.bbOn ~= E.HPBar then
                    o.bbOn = E.HPBar
                    o.bb.Enabled = E.HPBar
                end

                local frac = hum and math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) or 1
                local fracR = math.floor(frac * 100 + 0.5) / 100
                if fracR ~= o.frac then
                    o.frac = fracR
                    o.fill.Size = UDim2.new(fracR, 0, 1, 0)
                    o.fill.BackgroundColor3 = Color3.fromHSV(fracR * 0.33, 1, 1)
                end
            end
        end
    end

    table.sort(shownList, function(a, b) return a.dist < b.dist end)
    for i, o in ipairs(shownList) do
        local want = i <= E.MaxHighlights
        if o.hlOn ~= want then
            o.hlOn = want
            o.hl.Enabled = want
        end
    end
end

RunService:BindToRenderStep("ChamsStep", Enum.RenderPriority.Camera.Value + 2, function(dt) pcall(espStep, dt) end)

----------------------------------------------------------------
-- 4) RECOIL (bawas) - Y = ON/OFF
----------------------------------------------------------------
local R = {
    Enabled = true,
    Scale = 0.7,
    ToggleKey = Enum.KeyCode.Y,
}
local SKIP = {"rate", "rpm", "delay", "ammo", "damage", "speed", "time", "cooldown", "range", "spread", "mag"}

if getgenv then
    if getgenv().RecoilRestore then pcall(getgenv().RecoilRestore) end
end

local recoilOriginals = {}

local function recoilScale(data)
    local n = 0
    local function mul(t, k)
        local v = t[k]
        if type(v) == "number" then
            table.insert(recoilOriginals, {t, k, v})
            t[k] = v * R.Scale
            n += 1
        end
    end
    if type(data.Scale) == "table" then
        for k in pairs(data.Scale) do mul(data.Scale, k) end
    end
    if type(data.Feel) == "table" then
        for _, feel in pairs(data.Feel) do
            if type(feel) == "table" then
                for k in pairs(feel) do mul(feel, k) end
            end
        end
    end
    if type(data.Guns) == "table" then
        for _, g in pairs(data.Guns) do
            if type(g) == "table" then
                for _, k in ipairs({"V", "First", "Random", "Bias"}) do mul(g, k) end
                for _, list in ipairs({g.Up or {}, g.Side or {}}) do
                    for _, point in ipairs(list) do
                        if type(point) == "table" then mul(point, 2) end
                    end
                end
            end
        end
    end
    return n
end

local function recoilRestore()
    for _, e in ipairs(recoilOriginals) do pcall(function() e[1][e[2]] = e[3] end) end
    recoilOriginals = {}
end

local function recoilApply()
    recoilRestore()
    local RS = game:GetService("ReplicatedStorage")
    local mod = RS:FindFirstChild("RecoilPatterns", true)
    if not mod then
        warn("[Recoil] Hindi nahanap ang RecoilPatterns sa larong ito.")
        return
    end
    local ok, data = pcall(require, mod)
    if not ok or type(data) ~= "table" then
        warn("[Recoil] Hindi ma-require ang RecoilPatterns:", ok and type(data) or data)
        return
    end
    local okS, count = pcall(recoilScale, data)
    print(okS and string.format("[Recoil] Nabawasan ang %d na value (x%s). I-equip ulit ang baril kung walang pagbabago.", count, tostring(R.Scale))
        or ("[Recoil] Error: " .. tostring(count)))
end

if getgenv then getgenv().RecoilRestore = recoilRestore end
pcall(recoilApply)

----------------------------------------------------------------
-- 5) SOFT AIMBOT - U = ON/OFF
--    Soft/sticky: humahatak pabalik sa torso. Sensitivity 1-10.
--    Ngunit:
--    - hindi lalabas sa FOV circle
--    - hindi nag-i-switch ng target nang kusa (lilipat lang
--      kapag sadyang itinutok mo sa iba — player o NPC)
--    - may wall check
--    - may velocity lead (smooth tracking habang tumatakbo)
----------------------------------------------------------------
local A = {
    Enabled = false,
    ToggleKey = Enum.KeyCode.U,
    Sensitivity = 5,       -- 1 (mabagal/banayad) hanggang 10 (mabilis humatak). Ito lang ang babaguhin mo.
    MaxDegPerSec = 150,    -- limit ng bilis ng pag-ikot (mas mababa = mas smooth, walang flick)
    EaseInTime = 0.35,     -- segundo: dahan-dahang lumalakas ang hatak pagka-attach
    FOV = 90,
    TargetPart = "Head",   -- Head default. Puwede ring "Torso" / "UpperTorso"
    TraceStrength = 1,     -- 0-1: gaano kasunod ang camera sa galaw ng target (takbo/lipat/talon/bagsak). Ikaw pa rin ang may hawak ng mouse.
    SmoothAim = 18,        -- anti-jitter: mas mababa = mas smooth (pero bahagyang mas huli). 12-30 ang saklaw
    LeadTime = 0.17,       -- prediction (segundo): 0 = off. Mas mataas = mas nauuna ang crosshair
    BulletSpeed = 0,       -- studs/s ng bala; kapag may number, dumadagdag ang lead base sa layo (0 = off)
    PredictFall = true,    -- isama ang gravity sa pagtalon/pagbagsak
    TeamCheck = true,
    ShowNPCs = true,
    WallCheck = true,
    ShowFOVCircle = true,
    CircleColor = Color3.fromRGB(255, 0, 0),
    AttachRadius = nil,    -- nil = kahit saan sa loob ng FOV mag-a-attach. Maglagay ng number (px) para paliitin.
    StickyLock = true,     -- true = mananatili sa unang na-lock na target (hindi lilipat hangga't hindi namamatay/lumalabas sa FOV/pader/bumitaw ka)
    BreakSpeed = 12,       -- px/frame ng mouse: kapag mas mabilis ang hila mo, bibitaw ang aim (ikaw ang masusunod)
    BreakCooldown = 0.5,   -- segundo bago ulit mag-attach pagkatapos bumitaw
    SwitchMargin = 30,     -- px: lilipat lang sa ibang target kapag mas malapit ito ng ganito sa crosshair
}

-- FOV circle visual
local fovCircle = nil
if Drawing then
    pcall(function()
        fovCircle = Drawing.new("Circle")
        fovCircle.Thickness = 1
        fovCircle.Color = A.CircleColor
        fovCircle.Filled = false
        fovCircle.Visible = false
    end)
end

local function updateCircle()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local on = A.Enabled and A.ShowFOVCircle
    if fovCircle then
        fovCircle.Position = cam.ViewportSize / 2
        fovCircle.Radius = A.FOV
        fovCircle.Visible = on
    end
end

local currentTarget = nil
local engagedAt = 0
local releaseUntil = 0
local lastWall, wallOk = 0, true
local lastScan = 0

local function getPart(model)
    return model:FindFirstChild(A.TargetPart) or model:FindFirstChild("Head")
        or model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
        or model:FindFirstChild("HumanoidRootPart")
end

local function isAlive(model)
    local hum = model and model:FindFirstChildOfClass("Humanoid")
    if not hum then return true end -- NPC na walang Humanoid
    return hum.Health > 0
end

local function visibleFrom(camPos, part, targetModel)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local exclude = {LP.Character}
    if targetModel then table.insert(exclude, targetModel) end
    params.FilterDescendantsInstances = exclude
    local hit = workspace:Raycast(camPos, part.Position - camPos, params)
    if not hit then return true end
    return hit.Instance and hit.Instance:IsDescendantOf(targetModel)
end

local function candidates(camPos, cam, center)
    local list = {}
    for model in pairs(models) do
        local lobby = workspace:FindFirstChild("LobbyClones")
        if model ~= LP.Character
            and model.Parent and model:IsDescendantOf(workspace)
            and not (lobby and model:IsDescendantOf(lobby))
            and isAlive(model)
        then
            local plr = Players:GetPlayerFromCharacter(model)
            if (A.ShowNPCs or plr)
                and not (A.TeamCheck and plr and plr.Team ~= nil and plr.Team == LP.Team)
            then
                local part = getPart(model)
                if part and part:IsA("BasePart") then
                    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
                    if onScreen then
                        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                        if d <= A.FOV then
                            table.insert(list, {model = model, part = part, d = d})
                        end
                    end
                end
            end
        end
    end
    return list
end

local function pickTarget(camPos)
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local center = cam.ViewportSize / 2

    -- 1) sticky: panatilihin ang target kung buhay, nasa FOV at walang pader
    local curD = nil
    if currentTarget then
        local m = currentTarget.model
        local p = getPart(m)
        local keep = false
        if m.Parent and m:IsDescendantOf(workspace) and isAlive(m) and p then
            currentTarget.part = p
            local sp, onScreen = cam:WorldToViewportPoint(p.Position)
            if onScreen then
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d <= A.FOV then
                    local now = os.clock()
                    if A.WallCheck and now - lastWall >= 0.1 then
                        lastWall = now
                        wallOk = visibleFrom(camPos, p, m)
                    end
                    if not A.WallCheck or wallOk then
                        keep = true
                        curD = d
                    end
                end
            end
        end
        if not keep then currentTarget = nil end
    end

    -- 2) lumipat lang kung sadyang itinutok mo sa iba (mas malapit sa crosshair)
    local best, bestD = nil, math.huge
    local now2 = os.clock()
    if now2 - lastScan < 0.08 then return currentTarget end
    lastScan = now2
    for _, c in ipairs(candidates(camPos, cam, center)) do
        if c.d <= (A.AttachRadius or A.FOV) and c.d < bestD
            and (not currentTarget or c.model ~= currentTarget.model)
            and (not A.WallCheck or visibleFrom(camPos, c.part, c.model))
        then
            best, bestD = c, c.d
        end
    end
    if best then
        if not currentTarget or (not A.StickyLock and curD and bestD + A.SwitchMargin < curD) then
            currentTarget = {model = best.model, part = best.part}
            engagedAt = os.clock()
            lastWall, wallOk = os.clock(), true
        end
    end
    return currentTarget
end

local function aimStep(dt)
    updateCircle()
    if not A.Enabled then
        currentTarget = nil
        return
    end

    local cam = workspace.CurrentCamera
    if not cam then return end
    local camPos = cam.CFrame.Position

    -- manual override: kapag hinila mo ang mouse, bibitaw ang hatak
    local okD, md = pcall(function() return UIS:GetMouseDelta() end)
    if okD and md and md.Magnitude > A.BreakSpeed then
        currentTarget = nil
        releaseUntil = os.clock() + A.BreakCooldown
    end
    if os.clock() < releaseUntil then return end

    local t = pickTarget(camPos)
    if not t then return end

    -- anti-jitter: i-smooth ang aim point (nanginginig ang Head/animation sa battlegrounds)
    local raw = t.part.Position
    if not t.sp or (t.sp - raw).Magnitude > 15 then
        t.sp = raw
    else
        t.sp = t.sp:Lerp(raw, 1 - math.exp(-A.SmoothAim * dt))
    end
    local tp = t.sp
    local lead = A.LeadTime
    if A.BulletSpeed > 0 then lead = lead + (tp - camPos).Magnitude / A.BulletSpeed end
    if lead > 0 then
        local hum = t.model:FindFirstChildOfClass("Humanoid")
        local rp = (hum and hum.RootPart) or t.model:FindFirstChild("HumanoidRootPart")
        if rp then
            local vRaw = rp.AssemblyLinearVelocity
            t.vel = t.vel and t.vel:Lerp(vRaw, 1 - math.exp(-10 * dt)) or vRaw
            local v = t.vel
            -- kaliwa / kanan / harap / likod / talon / bagsak: lahat ng axis
            tp = tp + v * lead
            if A.PredictFall and hum and hum.FloorMaterial == Enum.Material.Air then
                tp = tp - Vector3.new(0, 0.5 * workspace.Gravity * lead * lead, 0)
            end
        end
    end

    local current = cam.CFrame

    -- TRACE: sundan ang aktwal na galaw ng target (kaliwa/kanan/harap/talon/bagsak) mula frame hanggang frame
    local dir = t.sp - camPos
    if dir.Magnitude > 0.01 then
        dir = dir.Unit
        local last = t.lastDir
        t.lastDir = dir
        if last and A.TraceStrength > 0 then
            local ang = math.acos(math.clamp(last:Dot(dir), -1, 1))
            local axis = last:Cross(dir)
            if ang > 1e-5 and ang < 0.35 and axis.Magnitude > 1e-6 then
                local follow = CFrame.fromAxisAngle(axis.Unit, ang * math.clamp(A.TraceStrength, 0, 1))
                current = CFrame.new(camPos) * (follow * current.Rotation)
                cam.CFrame = current
            end
        end
    end

    local goal = CFrame.lookAt(camPos, tp)
    local angle = math.acos(math.clamp(current.LookVector:Dot(goal.LookVector), -1, 1))
    if angle < 1e-4 then return end

    -- frame-rate independent: palaging bumabalik sa torso, Sensitivity ang bilis
    local k = math.clamp(A.Sensitivity, 1, 10) * 0.25
    local ease = math.clamp((os.clock() - engagedAt) / math.max(A.EaseInTime, 0.01), 0, 1)
    ease = ease * ease * (3 - 2 * ease) -- smoothstep: walang biglaang flick
    local alpha = 1 - math.exp(-k * ease * dt)
    local step = math.min(angle * alpha, math.rad(A.MaxDegPerSec) * ease * dt)

    cam.CFrame = CFrame.new(camPos) * current.Rotation:Lerp(goal.Rotation, step / angle)
end

-- guard: hindi mag-crash kahit may problemang sa service
pcall(function()
    RunService:BindToRenderStep("SoftAimStep", Enum.RenderPriority.Last.Value, function(dt) pcall(aimStep, dt) end)
end)

----------------------------------------------------------------
-- 6) ISANG INPUT HANDLER (K = ESP, Y = Recoil, U = SoftAim)
----------------------------------------------------------------
local inputConn = UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == E.ToggleKey then
        E.Enabled = not E.Enabled
        print("[Chams] Enabled:", E.Enabled)
    end
    if input.KeyCode == R.ToggleKey then
        R.Enabled = not R.Enabled
        if R.Enabled then pcall(recoilApply) else recoilRestore() end
        print("[Recoil] Enabled:", R.Enabled)
    end
    if input.KeyCode == A.ToggleKey then
        A.Enabled = not A.Enabled
        currentTarget, releaseUntil, lastScan = nil, 0, 0 -- agad mag-lock sa pinakamalapit sa crosshair sa loob ng FOV
        print("[SoftAim] Enabled:", A.Enabled)
    end
end)

----------------------------------------------------------------
-- 7) CLEANUP
----------------------------------------------------------------
if getgenv then
    getgenv().__CamlockEspCleanup = function()
        pcall(function() RunService:UnbindFromRenderStep("ChamsStep") end)
        pcall(function() RunService:UnbindFromRenderStep("SoftAimStep") end)
        inputConn:Disconnect()
        cAdded:Disconnect()
        holder:Destroy()
        recoilRestore()
        if fovCircle then pcall(function() fovCircle:Remove() end) end
    end
end

-- FPS restore ng lumang run
if getgenv then
    if getgenv().__FpsRestore then pcall(getgenv().__FpsRestore) getgenv().__FpsRestore = nil end
    if getgenv().__FpsConn then pcall(function() getgenv().__FpsConn:Disconnect() end) getgenv().__FpsConn = nil end
end

-- LOAD MESSAGE
print("[ESP] Loaded. K = ESP ON/OFF, Y = recoil ON/OFF, U = SoftAim ON/OFF.")
