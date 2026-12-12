

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer


local E = {
    Enabled = true,
    ToggleKey = Enum.KeyCode.K,
    Fill = Color3.fromRGB(255, 255, 255),
    Outline = Color3.fromRGB(255, 0, 0),       -- RED outline
    FillTransparency = 1,                      -- 1 = walang kulay sa loob, outline lang
    OutlineFadeStart = 100,                    -- studs: simula pumayat ang outline
    OutlineFadeEnd = 800,                      -- studs: dito na pinakamanipis
    OutlineFarTransparency = 0.25,             -- 0 = buo, 1 = invisible (para sa pinakamalayo)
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

local holder = Instance.new("Folder")
holder.Name = "ChamsHolder"
local okH2 = pcall(function() holder.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not okH2 then holder.Parent = LP:WaitForChild("PlayerGui") end

local tracked = {}   
local models = {}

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
    if input.KeyCode == E.ToggleKey then
        E.Enabled = not E.Enabled
        print("[Chams] Enabled:", E.Enabled)
    end
end)

if getgenv then
    getgenv().__CamlockEspCleanup = function()
        pcall(function() RunService:UnbindFromRenderStep("ChamsStep") end)
        inputConn:Disconnect()
        cAdded:Disconnect()
        holder:Destroy()
    end
end

print("[ESP] Loaded. K = ESP ON/OFF, Y = recoil ON/OFF.")

----------------------------------------------------------------
-- RECOIL (bawas) - Y = ON/OFF
-- Binabawasan ang mga value sa ReplicatedStorage.Shared.Config.RecoilPatterns
----------------------------------------------------------------
local R = {
    Enabled = true,
    Scale = 0.7,                    -- 0 = walang recoil, 0.7 = 70% na lang ng recoil, 1 = walang bawas
    TouchVisual = false,            -- false = pattern lang ang binabago (Up/Side/Random). true = pati Scale{} at Feel{} (pwedeng sumira ng camera/viewmodel)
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
    -- Scale{} at Feel{} = camera/viewmodel (Visual, Aim, Roll, Shake...). Hindi ginagalaw maliban kung TouchVisual = true,
    -- kasi kapag nag-iba ito sa totoong pattern, nagkakaroon ng mali sa posisyon ng baril/bala.
    if R.TouchVisual then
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
    end
    if type(data.Guns) == "table" then
        for _, g in pairs(data.Guns) do
            if type(g) == "table" then
                -- Random lang + lakas ng Up/Side. Hindi ginagalaw ang V, First, Bias at ang numero ng shot.
                mul(g, "Random")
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
