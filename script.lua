local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer


local C = { 
    Enabled = false,
    HoldKey = Enum.UserInputType.MouseButton2,
    ToggleKey = Enum.KeyCode.U,
    Smoothing = 3,        -- 1 = snap, mas mataas = mas smooth. 3 = smooth na hatak papunta sa ulo habang hawak ang right click
    FOV = 120,            -- radius sa pixels mula sa gitna ng screen (HINDI nakikita, walang bilog na idinadrowing)
    MaxDistance = 500,    
    WallCheck = true,
    SwitchMargin = 30,    -- pixels: lilipat lang sa ibang target kapag mas malapit siya sa crosshair mo nang ganito kalayo kumpara sa nakalock (mas mataas = mas sticky)
    TargetNPCs = true,    -- true = pati NPC/bot ay target, false = players lang
    Part = "Head",        
}

local E = {
    Enabled = true,
    ToggleKey = Enum.KeyCode.K,
    Fill = Color3.fromRGB(255, 255, 255),
    Outline = Color3.fromRGB(255, 0, 0),       -- RED outline
    FillTransparency = 1,                      -- 1 = walang kulay sa loob, outline lang
    OutlineFadeStart = 100,                    -- studs: simula pumayat ang outline
    OutlineFadeEnd = 800,                      -- studs: dito na pinakamanipis
    OutlineFarTransparency = 0.25,              -- 0 = buo, 1 = invisible (para sa pinakamalayo)
    MaxDistance = 17850,                       -- studs (hindi meters). 17850 studs = ~5000 real meters
    ShowNPCs = true,
    TeamCheck = false,
    MaxHighlights = 20,                        -- pinakamalalapit lang ang may outline (mas magaan sa FPS)
    HPBar = true,                              -- HP bar sa ibaba ng player (sumusunod sa laki ng player)
    HideGameNames = true,
}


if getgenv then
    for _, k in ipairs({"__CamlockEspCleanup", "__CamlockCleanup", "__ChamsCleanup"}) do
        if getgenv()[k] then pcall(getgenv()[k]) end
    end
end

pcall(function() RunService:UnbindFromRenderStep("CamlockStep") end)
pcall(function() RunService:UnbindFromRenderStep("ChamsStep") end)

local parents = {}
pcall(function() table.insert(parents, game:GetService("CoreGui")) end)
if LP:FindFirstChild("PlayerGui") then table.insert(parents, LP.PlayerGui) end
if gethui then
    local okH, h = pcall(gethui)
    if okH and h then table.insert(parents, h) end
end
for _, parent in ipairs(parents) do
    for _, c in ipairs(parent:GetChildren()) do
        if c.Name == "ChamsHolder" or c.Name == "CamlockBtn" or c.Name == "ExilWatermark" then pcall(function() c:Destroy() end) end
    end
end

local models = {}   -- lahat ng model na may Humanoid (pinupunan sa ibaba, gamit din ng ESP)

local touchLock = false 

local function isDown(key)
    if touchLock then return true end
    if key.EnumType == Enum.UserInputType then
        return UIS:IsMouseButtonPressed(key)
    end
    return UIS:IsKeyDown(key)
end

local function getPart(char)
    if C.Part == "Head" then
        return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    end
    return char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
        or char:FindFirstChild("HumanoidRootPart")
end

local function isDead(char, hum)
    if hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
        return true
    end
    local ok, ko = pcall(function()
        local be = char:FindFirstChild("BodyEffects")
        local v = be and be:FindFirstChild("K.O")
        return v and v.Value
    end)
    return ok and ko == true
end

local function visible(cam, part, char)
    if not C.WallCheck then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {char}
    if LP.Character then table.insert(ignore, LP.Character) end
    params.FilterDescendantsInstances = ignore
    local origin = cam.CFrame.Position
    local dir = part.Position - origin
    for _ = 1, 8 do
        local hit = workspace:Raycast(origin, dir, params)
        if not hit then return true end
        local inst = hit.Instance
        if inst.Transparency >= 0.9 or not inst.CanCollide then
            table.insert(ignore, inst)
            params.FilterDescendantsInstances = ignore
        else
            return false
        end
    end
    return false
end

local function findTarget(cam)
    local center = cam.ViewportSize / 2
    local best, bestD = nil, C.FOV
    for char in pairs(models) do
        if char ~= LP.Character and char.Parent and char:IsDescendantOf(workspace)
            and not char:FindFirstAncestor("LobbyClones") then
            local isPlayer = Players:GetPlayerFromCharacter(char) ~= nil
            if isPlayer or C.TargetNPCs then
                local hum = char:FindFirstChildOfClass("Humanoid")
                local part = hum and getPart(char)
                if hum and part and not isDead(char, hum) then
                    local pos, onScreen = cam:WorldToViewportPoint(part.Position)
                    local dist3 = (part.Position - cam.CFrame.Position).Magnitude
                    if onScreen and dist3 <= C.MaxDistance then
                        local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                        if d < bestD and visible(cam, part, char) then
                            best, bestD = char, d
                        end
                    end
                end
            end
        end
    end
    return best
end

local locked = nil
local lastLogged = nil

-- layo (pixels) ng ulo ng target mula sa gitna ng screen; nil kung wala sa screen
local function screenDist(cam, char)
    local part = char and char.Parent and getPart(char)
    if not part then return nil end
    local pos, onScreen = cam:WorldToViewportPoint(part.Position)
    if not onScreen then return nil end
    return (Vector2.new(pos.X, pos.Y) - cam.ViewportSize / 2).Magnitude
end
local tried = false
local lastSearch, cachedCand = 0, nil

local function camStep(dt)
    local cam = workspace.CurrentCamera
    if not cam or not C.Enabled or not isDown(C.HoldKey) then
        locked = nil
        tried = false
        return
    end

    
    -- bantayan ang kasalukuyang lock: dapat buhay at nasa loob pa rin ng FOV
    if locked then
        local char = locked
        local hum = char.Parent and char:FindFirstChildOfClass("Humanoid")
        local part = hum and getPart(char)
        local keep = false
        if hum and part and not isDead(char, hum) then
            local pos, onScreen = cam:WorldToViewportPoint(part.Position)
            if onScreen then
                local d = (Vector2.new(pos.X, pos.Y) - cam.ViewportSize / 2).Magnitude
                keep = d <= C.FOV and visible(cam, part, char)   -- bibitaw kapag may pader sa pagitan
            end
        end
        if not keep then locked = nil lastLogged = nil end
    end

    -- maghanap ng bago (20 beses lang bawat segundo) kung wala pang lock
    local now = os.clock()
    if now - lastSearch >= 0.05 then
        lastSearch = now
        cachedCand = findTarget(cam)
    end
    if not locked then
        locked = cachedCand   -- ang unang nairehistro sa FOV ang magiging focus
    elseif cachedCand and cachedCand ~= locked then
        -- FOCUS: dikit-dikit man sila, hindi lilipat maliban kung mas malapit na talaga sa crosshair mo ang iba
        local dNew, dCur = screenDist(cam, cachedCand), screenDist(cam, locked)
        if dNew and dCur and dNew + C.SwitchMargin < dCur then
            locked = cachedCand
            lastLogged = nil
        end
    end
    if not locked then return end

    local part = getPart(locked)
    if not part then locked = nil return end
    if locked ~= lastLogged then
        lastLogged = locked
        print("[Camlock] lock:", locked.Name)
    end

  
    local s = math.max(1, C.Smoothing)
    local alpha = 1 - (1 - 1 / s) ^ (math.clamp(dt, 0, 0.1) * 60)
    local goal = CFrame.new(cam.CFrame.Position, part.Position)
    cam.CFrame = cam.CFrame:Lerp(goal, alpha)
end


local btnGui
if UIS.TouchEnabled then
    btnGui = Instance.new("ScreenGui")
    btnGui.Name = "CamlockBtn"
    btnGui.ResetOnSpawn = false
    local okP = pcall(function() btnGui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not okP then btnGui.Parent = LP:WaitForChild("PlayerGui") end
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 80, 0, 80)
    b.Position = UDim2.new(1, -110, 0.5, -40)
    b.BackgroundColor3 = Color3.new(0, 0, 0)
    b.BackgroundTransparency = 0.3
    b.BorderColor3 = Color3.fromRGB(0, 200, 120)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.SourceSansBold
    b.TextSize = 18
    b.Text = "LOCK\nOFF"
    b.Active = true
    b.Draggable = true
    b.Parent = btnGui
    b.MouseButton1Click:Connect(function()
        C.Enabled = true
        touchLock = not touchLock
        locked = nil
        b.Text = touchLock and "LOCK\nON" or "LOCK\nOFF"
    end)
end

RunService:BindToRenderStep("CamlockStep", Enum.RenderPriority.Camera.Value + 1, function(dt) pcall(camStep, dt) end)


local holder = Instance.new("Folder")
holder.Name = "ChamsHolder"
local okH2 = pcall(function() holder.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not okH2 then holder.Parent = LP:WaitForChild("PlayerGui") end

local tracked = {}   

local function tryAdd(inst)
    if inst.ClassName == "Humanoid" or (inst.Name == "HumanoidRootPart" and inst:IsA("BasePart")) then
        local m = inst.Parent
        if m and m:IsA("Model") then models[m] = true end
    end
end
for _, d in ipairs(workspace:GetDescendants()) do tryAdd(d) end
local cAdded = workspace.DescendantAdded:Connect(tryAdd)

local function create(model)
    -- WHITE OUTLINE lang (walang kulay sa loob)
    local hl = Instance.new("Highlight")
    hl.Adornee = model
    hl.FillColor = E.Fill
    hl.FillTransparency = E.FillTransparency
    hl.OutlineColor = E.Outline
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = holder

    -- HP BAR sa ibaba ng player. Sukat sa STUDS (Scale), kaya lumalaki/lumiliit kasabay ng player
    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.new(3.5, 0, 0.06, 0)   -- lapad 3.5 studs, kapal 0.06 studs (sobrang nipis)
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

    local o = {hl = hl, bb = bb, fill = fill}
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
    -- 10 beses lang bawat segundo (hindi bawat frame) para mas magaan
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

            -- i-cache ang humanoid at root para hindi hanapin palagi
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

            -- itago ang sariling pangalan/health bar ng laro (isang beses lang)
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
                -- habang lumalayo, pumapayat ang outline (fixed pixel kasi ang kapal ng Highlight)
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
                -- HP bar: nagbabago lang kapag nagbago ang health
                local frac = hum and math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) or 1
                if frac ~= o.frac then
                    o.frac = frac
                    o.fill.Size = UDim2.new(frac, 0, 1, 0)
                    o.fill.BackgroundColor3 = Color3.fromHSV(frac * 0.33, 1, 1) -- pula -> berde
                end
            end
        end
    end

    -- outline: pinakamalalapit lang ang bubuksan (limit para sa FPS)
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


local inputConn = UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == C.ToggleKey then
        C.Enabled = not C.Enabled
        locked = nil
        print("[Camlock] Enabled:", C.Enabled)
    elseif input.KeyCode == E.ToggleKey then
        E.Enabled = not E.Enabled
        print("[Chams] Enabled:", E.Enabled)
    end
end)

if getgenv then
    getgenv().__CamlockEspCleanup = function()
        pcall(function() RunService:UnbindFromRenderStep("CamlockStep") end)
        pcall(function() RunService:UnbindFromRenderStep("ChamsStep") end)
        inputConn:Disconnect()
        cAdded:Disconnect()
        if btnGui then btnGui:Destroy() end
        holder:Destroy()
    end
end

print("[ESP+Camlock] Loaded. U = camlock ON/OFF (hold right click), K = ESP ON/OFF, Y = recoil ON/OFF.")

----------------------------------------------------------------
-- RECOIL (bawas) - Y = ON/OFF
-- Binabawasan ang mga value sa ReplicatedStorage.Shared.Config.RecoilPatterns
----------------------------------------------------------------
local R = {
    Enabled = true,
    Scale = 0.7,                    -- 0 = walang recoil, 0.7 = 70% na lang ng recoil, 1 = walang bawas
    ToggleKey = Enum.KeyCode.Y,
}
-- mga key na HINDI gagalawin (para hindi masira ang fire rate, damage, atbp.)
local SKIP = {"rate", "rpm", "delay", "ammo", "damage", "speed", "time", "cooldown", "range", "spread", "mag"}

if getgenv then
    if getgenv().RecoilRestore then pcall(getgenv().RecoilRestore) end
    if getgenv().__RecoilConn then pcall(function() getgenv().__RecoilConn:Disconnect() end) end
end

local recoilOriginals = {}

local function recoilKeySkipped(k)
    local s = string.lower(tostring(k))
    for _, w in ipairs(SKIP) do
        if string.find(s, w, 1, true) then return true end
    end
    return false
end

-- Base sa totoong laman ng RecoilPatterns: Scale{}, Feel{}, Guns{V, First, Random, Bias, Up{{shot, lakas}}, Side{{shot, lakas}}}
-- Ang lakas lang ang binabawasan. Hindi ginagalaw ang numero ng shot (1, 5, 10...) dahil masisira ang pattern.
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
                        if type(point) == "table" then mul(point, 2) end -- pangalawang numero = lakas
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
    -- hinahanap kahit saan sa ReplicatedStorage (hal. RELOCATED_MODULES.Systems.Gameplay.WeaponSystem.SystemPackage)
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

local recoilConn = UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == R.ToggleKey then
        R.Enabled = not R.Enabled
        if R.Enabled then pcall(recoilApply) else recoilRestore() end
        print("[Recoil] Enabled:", R.Enabled)
    end
end)
if getgenv then getgenv().__RecoilConn = recoilConn end

-- (FPS boost tinanggal na). Ibalik ang graphics kung may natirang setting galing sa lumang run.
if getgenv then
    if getgenv().__FpsRestore then pcall(getgenv().__FpsRestore) getgenv().__FpsRestore = nil end
    if getgenv().__FpsConn then pcall(function() getgenv().__FpsConn:Disconnect() end) getgenv().__FpsConn = nil end
end
