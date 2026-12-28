-- =============================================================
--  DZ METHODS
--  Insert = hide/show menu (rebindable) | U = soft aim | Y = recoil | K = ESP | F4 = unload
-- =============================================================
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local GuiService       = game:GetService("GuiService")

local LP = Players.LocalPlayer

print("[DZ] load start (v3.4 — DZ METHODS ui)")

do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    if ge.DZ_METHODS and ge.DZ_METHODS.unload then pcall(ge.DZ_METHODS.unload) end
end

-- remove leftovers of older scripts (their outlines would stack on top of these and look thicker)
do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    for _, k in ipairs({ "__CamlockEspCleanup", "__CamlockCleanup", "__ChamsCleanup" }) do
        if ge[k] then pcall(ge[k]) end
    end
    for _, n in ipairs({ "CamlockStep", "ChamsStep", "SoftAimStep" }) do
        pcall(function() RunService:UnbindFromRenderStep(n) end)
    end
    local roots = {}
    pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
    if LP:FindFirstChild("PlayerGui") then table.insert(roots, LP.PlayerGui) end
    if gethui then
        local okG, h = pcall(gethui)
        if okG and h then table.insert(roots, h) end
    end
    for _, root in ipairs(roots) do
        for _, c in ipairs(root:GetChildren()) do
            if c.Name == "ChamsHolder" or c.Name == "CamlockBtn" or c.Name == "ExilWatermark" then
                pcall(function() c:Destroy() end)
            end
        end
    end
end

local CONFIG = {
    force_player_gui = false,            -- true = put overlay straight into PlayerGui (if the menu never shows)
    unload_key = Enum.KeyCode.F4,
    cursor_key = Enum.KeyCode.LeftAlt,
    whitelist = {},                      -- ["Nickname" or UserId] = true — never draw / aim

    esp = {
        enabled        = true,
        key            = Enum.KeyCode.K,
        hp_bar         = true,
        include_npcs   = true,
        team_check     = false,       -- true = hide teammates
        max_outlines   = 20,
        max_distance   = 5000,
        fade_start     = 100,
        fade_end       = 800,
        fade_far       = 0.1,
        strength       = 90,          -- outline strength %, lower = thinner looking outline
        enemy_color    = Color3.fromRGB(255, 0, 0),
        team_color     = Color3.fromRGB(0, 255, 60),
        npc_color      = Color3.fromRGB(255, 0, 0),
    },

    aim = {
        enabled       = false,
        key           = Enum.KeyCode.U,
        sensitivity   = 5,        -- 1 (gentle) .. 10 (fast pull)
        max_deg       = 150,      -- camera turn speed limit (deg/sec)
        ease_in       = 0.35,     -- seconds: pull ramps up smoothly after locking on
        smooth_aim    = 18,       -- anti-jitter (12-30)
        lead          = 0.17,     -- prediction (seconds), 0 = off
        predict_fall  = true,
        trace         = 1,        -- 0-1: how closely the camera follows the target's movement
        break_speed   = 12,       -- mouse px/frame: the lock releases when you move the mouse faster than this
        sticky        = true,
        include_npcs  = true,
        fov           = 110,
        max_distance  = 5000,
        team_check    = true,
        wall_check    = true,
        hit_part      = "Head",
        show_fov      = true,
        fov_color     = Color3.fromRGB(255, 255, 255),
    },

    team = {
        mode   = "auto",                 -- "auto" = squad first, then faction · "squad" · "faction" · "none"
        debug  = true,
        key    = nil,
        manual = nil,
    },
}

-- ==== team check ====

local SQUAD_KEYWORDS = { "squad", "party", "group", "lobby" }
local FACTION_KEYWORDS = { "faction", "team", "side", "allegiance", "clan", "guild" }

local TEAM = {
    squad = nil,
    faction = nil,
    attempts = 0,
    last_report = "",
}

local function classify(key)
    local n = string.lower(key)
    for _, k in ipairs(SQUAD_KEYWORDS) do
        if string.find(n, k, 1, true) then return "squad" end
    end
    for _, k in ipairs(FACTION_KEYWORDS) do
        if string.find(n, k, 1, true) then return "faction" end
    end
    return nil
end

local function primitive(v)
    local t = type(v)
    return t == "string" or t == "number" or t == "boolean"
end

local function desc_read(plr, desc)
    if not desc then return nil end
    if desc.scope == "team" then
        local t = plr.Team
        return t and tostring(t) or nil
    end
    local root
    if desc.scope == "char" then
        root = plr.Character
    elseif desc.scope == "leaderstats" then
        root = plr:FindFirstChild("leaderstats")
    else
        root = plr
    end
    if not root then return nil end

    if desc.kind == "attr" then
        local v = root:GetAttribute(desc.key)
        return (v ~= nil and primitive(v)) and tostring(v) or nil
    end

    local obj = root
    for _, step in ipairs(desc.path) do
        obj = obj:FindFirstChild(step)
        if not obj then return nil end
    end
    if obj:IsA("ValueBase") and primitive(obj.Value) then
        return tostring(obj.Value)
    end
    return nil
end

local function desc_str(desc)
    if not desc then return "none" end
    if desc.scope == "team" then return "Player.Team" end
    if desc.kind == "attr" then return string.format("%s.attr '%s'", desc.scope, desc.key) end
    return string.format("%s.%s", desc.scope, table.concat(desc.path, "."))
end

local function collect_candidates()
    local map = {}
    local function add(class, desc)
        map[class] = map[class] or {}
        map[class][desc_str(desc)] = desc
    end
    local function add_values(scope, container)
        for _, c in ipairs(container:GetChildren()) do
            if c:IsA("ValueBase") and primitive(c.Value) then
                local cls = classify(c.Name)
                if cls then add(cls, { scope = scope, kind = "value", path = { c.Name } }) end
            end
        end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Team ~= nil then
            add("faction", { scope = "team" })
        end
        for k, v in pairs(plr:GetAttributes()) do
            if primitive(v) then
                local cls = classify(k)
                if cls then add(cls, { scope = "player", kind = "attr", key = k }) end
            end
        end
        add_values("player", plr)
        for _, c in ipairs(plr:GetChildren()) do
            if c:IsA("Folder") or c:IsA("Configuration") then
                for _, sc in ipairs(c:GetChildren()) do
                    if sc:IsA("ValueBase") and primitive(sc.Value) then
                        local cls = classify(sc.Name)
                        if cls then
                            add(cls, { scope = "player", kind = "value", path = { c.Name, sc.Name } })
                        end
                    end
                end
            end
        end
        local ls = plr:FindFirstChild("leaderstats")
        if ls then add_values("leaderstats", ls) end
        local char = plr.Character
        if char then
            for k, v in pairs(char:GetAttributes()) do
                if primitive(v) then
                    local cls = classify(k)
                    if cls then add(cls, { scope = "char", kind = "attr", key = k }) end
                end
            end
            add_values("char", char)
        end
    end
    return map
end

local function score(desc)
    local distinct, count, mine = {}, 0, false
    for _, plr in ipairs(Players:GetPlayers()) do
        local v = desc_read(plr, desc)
        if v ~= nil then
            count = count + 1
            distinct[v] = true
            if plr == LP then mine = true end
        end
    end
    local d = 0
    for _ in pairs(distinct) do d = d + 1 end
    return mine, count, d, distinct
end

local function resolve_team()
    local best = { squad = nil, faction = nil }
    local reports = { squad = "none", faction = "none" }

    if CONFIG.team.key then
        for _, desc in ipairs({
            { scope = "player", kind = "attr", key = CONFIG.team.key },
            { scope = "player", kind = "value", path = { CONFIG.team.key } },
            { scope = "leaderstats", kind = "value", path = { CONFIG.team.key } },
            { scope = "char", kind = "attr", key = CONFIG.team.key },
            { scope = "char", kind = "value", path = { CONFIG.team.key } },
        }) do
            local _, count = score(desc)
            if count > 0 then
                local class = classify(CONFIG.team.key) or "faction"
                best[class] = desc
                reports[class] = desc_str(desc) .. " (forced)"
                break
            end
        end
    else
        local candidates = collect_candidates()
        for class, list in pairs(candidates) do
            local winner = nil
            for _, desc in pairs(list) do
                local mine, count, d, distinct = score(desc)
                if mine and count >= 2 and d >= 2 then
                    if winner == nil or d > winner.d or (d == winner.d and count > winner.count) then
                        winner = { desc = desc, d = d, count = count, distinct = distinct }
                    end
                end
            end
            if winner then
                best[class] = winner.desc
                local vals = {}
                for v in pairs(winner.distinct) do
                    vals[#vals + 1] = v
                    if #vals >= 4 then break end
                end
                reports[class] = string.format("%s (%d vals: %s)", desc_str(winner.desc), winner.d, table.concat(vals, "/"))
            end
        end
    end

    TEAM.squad = best.squad
    TEAM.faction = best.faction
    TEAM.attempts = TEAM.attempts + 1

    local report = string.format("team[%s]: squad = %s · faction = %s", CONFIG.team.mode, reports.squad, reports.faction)
    if CONFIG.team.debug and report ~= TEAM.last_report then
        TEAM.last_report = report
        print("[DZ] " .. report)
    end
    if CONFIG.team.debug and not best.squad and not best.faction and TEAM.attempts == 8 then
        print("[DZ] no discriminating team source yet — run DZ_METHODS.dump_team() and set config.team.key")
    end
end

local function is_friendly(plr)
    if plr == LP then return true end
    if CONFIG.whitelist[plr.Name] or CONFIG.whitelist[plr.UserId] then return true end

    if type(CONFIG.team.manual) == "function" then
        local ok, res = pcall(CONFIG.team.manual, plr)
        if ok and res ~= nil then return res and true or false end
    end

    local mode = CONFIG.team.mode
    if mode == "none" then return false end

    if mode == "squad" then
        local a, b = desc_read(plr, TEAM.squad), desc_read(LP, TEAM.squad)
        return a ~= nil and b ~= nil and a == b
    end
    if mode == "faction" then
        local a, b = desc_read(plr, TEAM.faction), desc_read(LP, TEAM.faction)
        return a ~= nil and b ~= nil and a == b
    end

    if TEAM.squad then
        local a, b = desc_read(plr, TEAM.squad), desc_read(LP, TEAM.squad)
        return a ~= nil and b ~= nil and a == b
    elseif TEAM.faction then
        local a, b = desc_read(plr, TEAM.faction), desc_read(LP, TEAM.faction)
        return a ~= nil and b ~= nil and a == b
    end
    return false
end

local function dump_team()
    print("==== [DZ] team dump ====")
    for _, plr in ipairs(Players:GetPlayers()) do
        local parts = { plr.Name, "Team=" .. tostring(plr.Team) }
        for k, v in pairs(plr:GetAttributes()) do
            if primitive(v) then parts[#parts + 1] = string.format("attr.%s=%s", k, tostring(v)) end
        end
        for _, c in ipairs(plr:GetChildren()) do
            if c:IsA("ValueBase") then parts[#parts + 1] = string.format("%s=%s", c.Name, tostring(c.Value)) end
            if c:IsA("Folder") or c:IsA("Configuration") then
                for _, sc in ipairs(c:GetChildren()) do
                    if sc:IsA("ValueBase") then
                        parts[#parts + 1] = string.format("%s.%s=%s", c.Name, sc.Name, tostring(sc.Value))
                    end
                end
            end
        end
        local ls = plr:FindFirstChild("leaderstats")
        if ls then
            for _, c in ipairs(ls:GetChildren()) do
                if c:IsA("ValueBase") then
                    parts[#parts + 1] = string.format("ls.%s=%s", c.Name, tostring(c.Value))
                end
            end
        end
        local char = plr.Character
        if char then
            for k, v in pairs(char:GetAttributes()) do
                if primitive(v) then parts[#parts + 1] = string.format("char.attr.%s=%s", k, tostring(v)) end
            end
            for _, c in ipairs(char:GetChildren()) do
                if c:IsA("ValueBase") then
                    parts[#parts + 1] = string.format("char.%s=%s", c.Name, tostring(c.Value))
                end
            end
        end
        print("  " .. table.concat(parts, " | "))
    end
end

-- ==== character helpers ====

local function get_character(plr)
    local char = plr.Character
    if not char or not char.Parent then return nil end
    local hum  = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart or char:FindFirstChildWhichIsA("BasePart")
    if not hum or not root or hum.Health <= 0 then return nil end
    return char, hum, root
end

local function to_screen(world_pos)
    local camera = Workspace.CurrentCamera
    if not camera then return nil end
    local sp, on_screen = camera:WorldToViewportPoint(world_pos)
    if not on_screen or sp.Z <= 0 then return nil end
    return Vector2.new(sp.X, sp.Y)
end

local function body_box(char)
    -- one engine call instead of a GetDescendants() walk per entity per frame
    local ok, cf, size = pcall(function() return char:GetBoundingBox() end)
    if not ok or size.Y < 0.05 then return nil end

    local p = cf.Position
    local a = to_screen(Vector3.new(p.X, p.Y + size.Y * 0.5, p.Z))
    local b = to_screen(Vector3.new(p.X, p.Y - size.Y * 0.5, p.Z))
    if not a or not b then return nil end

    local top_scr, bottom_scr = math.min(a.Y, b.Y), math.max(a.Y, b.Y)
    local height = bottom_scr - top_scr
    if height < 5 then return nil end
    local width = height * 0.5
    return Vector2.new((a.X + b.X) * 0.5 - width * 0.5, top_scr), Vector2.new(width, height)
end

local function model_root(model)
    return model.PrimaryPart
        or model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChildWhichIsA("BasePart")
end

-- ==== visibility raycast ====

local ray_params = RaycastParams.new()
ray_params.FilterType = Enum.RaycastFilterType.Exclude
ray_params.IgnoreWater = true

local VIEW_HINTS = { "view", "vm", "arm", "hand", "weapon", "gun", "muzzle", "scope", "tool" }
local IGNORE_TABLE = {}

local function ray_blocked(origin, world_pos, ignore)
    table.clear(IGNORE_TABLE)
    for _, v in ipairs(ignore) do IGNORE_TABLE[#IGNORE_TABLE + 1] = v end
    ray_params.FilterDescendantsInstances = IGNORE_TABLE
    local result = Workspace:Raycast(origin, world_pos - origin, ray_params)
    if result == nil then return false end
    local inst = result.Instance
    if inst == nil or inst == Workspace.Terrain then return true end
    if inst.CanCollide == false and inst.Transparency >= 0.9 then return false end
    local n = string.lower(inst.Name)
    for _, frag in ipairs(VIEW_HINTS) do
        if string.find(n, frag, 1, true) then
            local parent = inst.Parent
            if parent and (parent:IsA("Tool") or parent:IsA("Model") and parent:FindFirstChildOfClass("Humanoid")) then
                return false
            end
        end
    end
    return true
end

local function is_visible(target_char, world_pos)
    local camera = Workspace.CurrentCamera
    if not camera then return false end
    local ignore = { camera }
    local lp_char = LP.Character
    if lp_char then ignore[#ignore + 1] = lp_char end
    if target_char then ignore[#ignore + 1] = target_char end
    if not ray_blocked(camera.CFrame.Position, world_pos, ignore) then return true end
    local head = lp_char and lp_char:FindFirstChild("Head")
    if head and not ray_blocked(head.Position, world_pos, ignore) then return true end
    return false
end

-- ==== overlay container ====

local overlay_parent
if not CONFIG.force_player_gui then
    if type(gethui) == "function" then
        local ok, res = pcall(gethui)
        if ok and res then overlay_parent = res end
    end
    if not overlay_parent then
        local ok, res = pcall(function() return game:GetService("CoreGui") end)
        if ok and res then overlay_parent = res end
    end
end

local screens = {}
local warned_fallback = false

local function new_screen(name, order)
    local g = Instance.new("ScreenGui")
    g.Name = name
    g.ResetOnSpawn = false
    g.IgnoreGuiInset = true
    g.DisplayOrder = order
    g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local placed = false
    if overlay_parent then
        placed = pcall(function() g.Parent = overlay_parent end)
    end
    if not placed then
        g.Parent = LP:WaitForChild("PlayerGui")
        if not warned_fallback then
            warned_fallback = true
            print("[DZ] gethui unavailable — overlay in PlayerGui (visible to client AC)")
        end
    end
    screens[#screens + 1] = g
    return g
end

local esp_gui = new_screen("UI_Overlay", 998)
local menu_gui = new_screen("UI_Menu", 999)

local hl_holder = Instance.new("Folder")
hl_holder.Name = "DZ_Outlines"
local okHL = overlay_parent ~= nil and pcall(function() hl_holder.Parent = overlay_parent end)
if not okHL then hl_holder.Parent = LP:WaitForChild("PlayerGui") end
screens[#screens + 1] = hl_holder
-- ==== fov circle ====

local fov_circle = Instance.new("Frame")
fov_circle.AnchorPoint = Vector2.new(0.5, 0.5)
fov_circle.BackgroundTransparency = 1
fov_circle.BorderSizePixel = 0
fov_circle.ZIndex = 4
fov_circle.Visible = false
fov_circle.Parent = esp_gui
local fov_stroke = Instance.new("UIStroke")
fov_stroke.Thickness = 1
fov_stroke.Color = Color3.fromRGB(255, 255, 255)
fov_stroke.Transparency = 0.5
fov_stroke.Parent = fov_circle
local fov_corner = Instance.new("UICorner")
fov_corner.CornerRadius = UDim.new(1, 0)
fov_corner.Parent = fov_circle
local fov_aspect = Instance.new("UIAspectRatioConstraint")
fov_aspect.AspectRatio = 1
fov_aspect.Parent = fov_circle

local ui_window = nil            -- custom menu window (.Toggle = visible)
local ui_refs = {}               -- toggle handles so hotkeys keep the menu in sync

-- ==== chams ESP: outline (Highlight) + HP bar ====

local models = {}                -- every Model that has a Humanoid or HumanoidRootPart
local chams = {}                 -- [model] = render state
local chams_alive = true
local chams_acc = 0

local function tryAdd(inst)
    if inst.ClassName == "Humanoid" or (inst.Name == "HumanoidRootPart" and inst:IsA("BasePart")) then
        local m = inst.Parent
        if m and m:IsA("Model") then models[m] = true end
    end
end
local chams_conn = Workspace.DescendantAdded:Connect(tryAdd)
task.spawn(function()
    local n = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if not chams_alive then return end
        tryAdd(d)
        n = n + 1
        if n % 1500 == 0 then task.wait() end
    end
end)

local function chams_create(model)
    local hl = Instance.new("Highlight")
    hl.Adornee = model
    hl.FillColor = Color3.new(1, 1, 1)
    hl.FillTransparency = 1
    hl.OutlineColor = CONFIG.esp.enemy_color
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Enabled = false
    hl.Parent = hl_holder

    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.new(3.5, 0, 0.06, 0)
    bb.StudsOffsetWorldSpace = Vector3.new(0, -3.7, 0)
    bb.AlwaysOnTop = true
    bb.LightInfluence = 0
    bb.Enabled = false
    bb.Parent = hl_holder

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

    local o = { hl = hl, bb = bb, fill = fill, frac = -1, ot = -1 }
    chams[model] = o
    return o
end

local function chams_remove(model)
    local o = chams[model]
    if o then
        pcall(function() o.hl:Destroy() end)
        pcall(function() o.bb:Destroy() end)
        chams[model] = nil
    end
end

local function hide_all_esp()
    for _, o in pairs(chams) do
        o.shown = false
        o.hlOn = false
        o.bbOn = false
        o.hl.Enabled = false
        o.bb.Enabled = false
    end
end

local function chams_step(dt)
    chams_acc = chams_acc + dt
    if chams_acc < 0.1 then return end
    chams_acc = 0

    local cam = Workspace.CurrentCamera
    if not cam then return end
    local on = CONFIG.esp.enabled
    local camPos = cam.CFrame.Position
    local lobby = Workspace:FindFirstChild("LobbyClones")
    local E = CONFIG.esp

    local shownList = {}
    for model in pairs(models) do
        if not model.Parent or not model:IsDescendantOf(Workspace) then
            models[model] = nil
            chams_remove(model)
        elseif model ~= LP.Character then
            local o = chams[model]

            local hum = o and o.hum
            if not hum or hum.Parent ~= model then
                hum = model:FindFirstChildOfClass("Humanoid")
            end
            local root = o and o.root
            if not root or root.Parent ~= model then
                root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
                    or model:FindFirstChild("Torso") or model:FindFirstChild("Head")
            end

            local plr = Players:GetPlayerFromCharacter(model)
            local friendly = plr ~= nil and is_friendly(plr)
            local hide = (not on) or (not root)
                or (lobby ~= nil and model:IsDescendantOf(lobby))
                or (hum ~= nil and hum.Health <= 0)
                or (not E.include_npcs and plr == nil)
                or (E.team_check and friendly)
            local dist = 0
            if not hide then
                dist = (root.Position - camPos).Magnitude
                if dist > E.max_distance then hide = true end
            end

            if hide then
                if o and o.shown ~= false then
                    o.shown = false
                    o.hl.Enabled = false
                    o.hlOn = false
                    o.bb.Enabled = false
                    o.bbOn = false
                end
            else
                if not o then o = chams_create(model) end
                o.hum, o.root = hum, root
                o.shown = true
                o.dist = dist
                shownList[#shownList + 1] = o

                local color = friendly and E.team_color or (plr and E.enemy_color or E.npc_color)
                if o.color ~= color then
                    o.color = color
                    o.hl.OutlineColor = color
                end

                local t = math.clamp((dist - E.fade_start) / math.max(E.fade_end - E.fade_start, 1), 0, 1)
                local base = t * E.fade_far
                local ot = 1 - (1 - base) * (math.clamp(E.strength, 5, 100) / 100)
                ot = math.floor(ot * 20 + 0.5) / 20
                if o.ot ~= ot then
                    o.ot = ot
                    o.hl.OutlineTransparency = ot
                end
                if o.adornee ~= root then
                    o.adornee = root
                    o.bb.Adornee = root
                end
                if o.bbOn ~= E.hp_bar then
                    o.bbOn = E.hp_bar
                    o.bb.Enabled = E.hp_bar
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
        local want = i <= E.max_outlines
        if o.hlOn ~= want then
            o.hlOn = want
            o.hl.Enabled = want
        end
    end
end

pcall(function() RunService:UnbindFromRenderStep("DZChamsStep") end)
RunService:BindToRenderStep("DZChamsStep", Enum.RenderPriority.Camera.Value + 2, function(dt) pcall(chams_step, dt) end)

local function chams_cleanup()
    chams_alive = false
    pcall(function() chams_conn:Disconnect() end)
    pcall(function() RunService:UnbindFromRenderStep("DZChamsStep") end)
    for m in pairs(chams) do chams_remove(m) end
    for m in pairs(models) do models[m] = nil end
end

-- ==== smooth soft-aim (U / F3 / menu) ====

local AIMX = { target = nil, engaged = 0, release_until = 0, last_scan = 0, last_wall = 0, wall_ok = true }

local function aim_part(model)
    return model:FindFirstChild(CONFIG.aim.hit_part) or model:FindFirstChild("Head")
        or model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
        or model:FindFirstChild("HumanoidRootPart")
end

local function in_lobby(model)
    local lobby = Workspace:FindFirstChild("LobbyClones")
    return lobby ~= nil and model:IsDescendantOf(lobby)
end

local function aim_candidates(camera)
    local center = camera.ViewportSize * 0.5
    local cam_pos = camera.CFrame.Position
    local lobby = Workspace:FindFirstChild("LobbyClones")
    local list = {}
    for model in pairs(models) do
        if model ~= LP.Character and model.Parent and model:IsDescendantOf(Workspace)
            and not (lobby ~= nil and model:IsDescendantOf(lobby)) then
            local plr = Players:GetPlayerFromCharacter(model)
            if (plr ~= nil or CONFIG.aim.include_npcs)
                and not (CONFIG.aim.team_check and plr ~= nil and is_friendly(plr)) then
                local hum = model:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health > 0 then
                    local part = aim_part(model)
                    if part and part:IsA("BasePart")
                        and (part.Position - cam_pos).Magnitude <= CONFIG.aim.max_distance then
                        local sp, on = camera:WorldToViewportPoint(part.Position)
                        if on and sp.Z > 0 then
                            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                            if d <= CONFIG.aim.fov then
                                list[#list + 1] = { model = model, hum = hum, part = part, d = d }
                            end
                        end
                    end
                end
            end
        end
    end
    return list
end

local function aim_pick(camera)
    local center = camera.ViewportSize * 0.5
    local now = os.clock()
    local cur = AIMX.target
    local cur_d = nil

    if cur then
        local m, hum = cur.model, cur.hum
        local p = m.Parent and aim_part(m)
        local keep = false
        if p and (not hum or hum.Health > 0) then
            cur.part = p
            local sp, on = camera:WorldToViewportPoint(p.Position)
            if on and sp.Z > 0 then
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d <= CONFIG.aim.fov then
                    if CONFIG.aim.wall_check and now - AIMX.last_wall >= 0.1 then
                        AIMX.last_wall = now
                        AIMX.wall_ok = is_visible(m, p.Position)
                    end
                    if not CONFIG.aim.wall_check or AIMX.wall_ok then
                        keep = true
                        cur_d = d
                    end
                end
            end
        end
        if not keep then
            AIMX.target = nil
            cur = nil
        end
    end

    if cur and CONFIG.aim.sticky then return cur end
    if now - AIMX.last_scan < 0.08 then return cur end
    AIMX.last_scan = now

    local best = nil
    for _, c in ipairs(aim_candidates(camera)) do
        if (not cur or c.model ~= cur.model) and (not best or c.d < best.d)
            and (not CONFIG.aim.wall_check or is_visible(c.model, c.part.Position)) then
            best = c
        end
    end
    if best and (not cur or (cur_d and best.d + 30 < cur_d)) then
        AIMX.target = { model = best.model, hum = best.hum, part = best.part }
        AIMX.engaged = now
        AIMX.last_wall, AIMX.wall_ok = now, true
        cur = AIMX.target
    end
    return cur
end

local function aim_step(dt)
    local camera = Workspace.CurrentCamera
    if not camera then return end
    if not CONFIG.aim.enabled then
        AIMX.target = nil
        return
    end

    local now = os.clock()
    local okd, md = pcall(function() return UserInputService:GetMouseDelta() end)
    if okd and md and md.Magnitude > CONFIG.aim.break_speed then
        AIMX.target = nil
        AIMX.release_until = now + 0.5
    end
    if now < AIMX.release_until then return end

    local cam_pos = camera.CFrame.Position
    local t = aim_pick(camera)
    if not t then return end

    -- smoothed aim point (anti-jitter)
    local raw = t.part.Position
    if not t.sp or (t.sp - raw).Magnitude > 15 then
        t.sp = raw
    else
        t.sp = t.sp:Lerp(raw, 1 - math.exp(-CONFIG.aim.smooth_aim * dt))
    end

    -- prediction (all axes + gravity while airborne)
    local tp = t.sp
    local lead = CONFIG.aim.lead
    if lead > 0 then
        local rp = (t.hum and t.hum.RootPart) or t.model:FindFirstChild("HumanoidRootPart")
        if rp then
            local vr = rp.AssemblyLinearVelocity
            t.vel = t.vel and t.vel:Lerp(vr, 1 - math.exp(-10 * dt)) or vr
            tp = tp + t.vel * lead
            if CONFIG.aim.predict_fall and t.hum and t.hum.FloorMaterial == Enum.Material.Air then
                tp = tp - Vector3.new(0, 0.5 * Workspace.Gravity * lead * lead, 0)
            end
        end
    end

    local current = camera.CFrame

    -- trace: follow the target's real movement frame to frame
    local dir = t.sp - cam_pos
    if dir.Magnitude > 0.01 then
        dir = dir.Unit
        local last = t.last_dir
        t.last_dir = dir
        if last and CONFIG.aim.trace > 0 then
            local ang = math.acos(math.clamp(last:Dot(dir), -1, 1))
            local axis = last:Cross(dir)
            if ang > 1e-5 and ang < 0.35 and axis.Magnitude > 1e-6 then
                local follow = CFrame.fromAxisAngle(axis.Unit, ang * math.clamp(CONFIG.aim.trace, 0, 1))
                current = CFrame.new(cam_pos) * (follow * current.Rotation)
                camera.CFrame = current
            end
        end
    end

    local goal = CFrame.lookAt(cam_pos, tp)
    local angle = math.acos(math.clamp(current.LookVector:Dot(goal.LookVector), -1, 1))
    if angle < 1e-4 then return end

    local k = math.clamp(CONFIG.aim.sensitivity, 1, 10) * 0.25
    local ease = math.clamp((now - AIMX.engaged) / math.max(CONFIG.aim.ease_in, 0.01), 0, 1)
    ease = ease * ease * (3 - 2 * ease)
    local alpha = 1 - math.exp(-k * ease * dt)
    local step = math.min(angle * alpha, math.rad(CONFIG.aim.max_deg) * ease * dt)

    camera.CFrame = CFrame.new(cam_pos) * current.Rotation:Lerp(goal.Rotation, step / angle)
end

pcall(function() RunService:UnbindFromRenderStep("DZAimStep") end)
RunService:BindToRenderStep("DZAimStep", Enum.RenderPriority.Last.Value, function(dt) pcall(aim_step, dt) end)

-- ==== recoil reduce (Y) ====

local R = { Enabled = true, Scale = 0.7, key = Enum.KeyCode.Y }
do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    if ge.RecoilRestore then pcall(ge.RecoilRestore) end
end

local recoilOriginals = {}

local function recoilScale(data)
    local n = 0
    local function mul(t, k)
        local v = t[k]
        if type(v) == "number" then
            table.insert(recoilOriginals, { t, k, v })
            t[k] = v * R.Scale
            n = n + 1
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
                for _, k in ipairs({ "V", "First", "Random", "Bias" }) do mul(g, k) end
                for _, list in ipairs({ g.Up or {}, g.Side or {} }) do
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
    R.applied = false
end

local recoil_warned = false

local function recoilApply()
    recoilRestore()
    local mod = game:GetService("ReplicatedStorage"):FindFirstChild("RecoilPatterns", true)
    if not mod then
        if not recoil_warned then
            recoil_warned = true
            warn("[DZ] RecoilPatterns not found - will keep retrying in the background")
        end
        return false
    end
    local ok, data = pcall(require, mod)
    if not ok or type(data) ~= "table" then
        return false
    end
    local okS, count = pcall(recoilScale, data)
    if okS and type(count) == "number" and count > 0 then
        R.applied = true
        print(string.format("[DZ] recoil: %d values scaled (x%s). Re-equip the gun if nothing changes.", count, tostring(R.Scale)))
        return true
    end
    return false
end

do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    ge.RecoilRestore = recoilRestore
end
pcall(recoilApply)

-- ==== lifecycle ====

local connections = {}
local running = true


local function bind(conn)
    connections[#connections + 1] = conn
end

local function on_character_added(char)
    task.wait(0.5)
    if running then
        print("[DZ] LP character respawned")
    end
end

if LP.Character then
    on_character_added(LP.Character)
end
bind(LP.CharacterAdded:Connect(on_character_added))

local unloaded = false

local function unload()
    if unloaded then return end
    unloaded = true
    running = false
    pcall(function() RunService:UnbindFromRenderStep("DZAimStep") end)
    pcall(recoilRestore)

    task.wait(0.1)

    local genv = (type(getgenv) == "function" and getgenv()) or _G
    local exp = genv.DZ_METHODS
    if exp and exp.config == CONFIG then
        exp.config.aim.enabled = false
        exp.config.esp.enabled = false
        genv.DZ_METHODS = nil
    end
    CONFIG.aim.enabled = false
    CONFIG.esp.enabled = false

    for _, conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    connections = {}

    ui_window = nil

    pcall(chams_cleanup)

    for _, g in ipairs(screens) do
        pcall(function() g:Destroy() end)
    end
    screens = {}

    print("[DZ] unloaded - GUI destroyed, loops stopped")
end

local function sleep_running(seconds)
    for _ = 1, math.ceil(seconds / 0.25) do
        if not running then return end
        task.wait(0.25)
    end
end

-- ==== saved settings (module level, shared by the menu and the control module) ====

local CFG_FILE = "DZMETHODS_ui.json"
local HttpService = game:GetService("HttpService")

local SAVED = {}
pcall(function()
    if isfile and readfile and isfile(CFG_FILE) then
        local d = HttpService:JSONDecode(readfile(CFG_FILE))
        if type(d) == "table" then SAVED = d end
    end
end)
if type(SAVED.keys) ~= "table" then SAVED.keys = {} end
if type(SAVED.configs) ~= "table" then SAVED.configs = {} end
-- one-time migration to the bright palette / new defaults (K for ESP, UI size 85%)
if SAVED.ver ~= 2 then
    SAVED.ver = 2
    SAVED.scale = nil
    if SAVED.keys.esp == "F2" then SAVED.keys.esp = nil end
    if type(SAVED.cfg) == "table" then
        for _, grp in ipairs({ "aim", "esp" }) do
            local g = SAVED.cfg[grp]
            if type(g) == "table" then
                g.enemy_color, g.team_color, g.npc_color, g.fov_color = nil, nil, nil, nil
                g.fade_far, g.strength = nil, nil
            end
        end
    end
end

local function save_cfg()
    pcall(function()
        if writefile then writefile(CFG_FILE, HttpService:JSONEncode(SAVED)) end
    end)
end

local function dump_settings()
    local out = { aim = {}, esp = {}, recoil = { enabled = R.Enabled, scale = R.Scale } }
    for _, grp in ipairs({ "aim", "esp" }) do
        for k, v in pairs(CONFIG[grp]) do
            local tv = typeof(v)
            if tv == "number" or tv == "boolean" or tv == "string" then
                out[grp][k] = v
            elseif tv == "Color3" then
                out[grp][k] = { math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5) }
            end
        end
    end
    return out
end

local function apply_cfg(tbl)
    if type(tbl) ~= "table" then return end
    for _, grp in ipairs({ "aim", "esp" }) do
        local src = tbl[grp]
        if type(src) == "table" then
            for k, cur in pairs(CONFIG[grp]) do
                local v = src[k]
                local tc = typeof(cur)
                if v ~= nil then
                    if tc == "Color3" and type(v) == "table" and #v == 3 then
                        CONFIG[grp][k] = Color3.fromRGB(v[1], v[2], v[3])
                    elseif (tc == "number" or tc == "boolean" or tc == "string") and type(v) == tc then
                        CONFIG[grp][k] = v
                    end
                end
            end
        end
    end
    local rc = tbl.recoil
    if type(rc) == "table" then
        if type(rc.enabled) == "boolean" then R.Enabled = rc.enabled end
        if type(rc.scale) == "number" then R.Scale = math.clamp(rc.scale, 0.1, 1) end
    end
    if not CONFIG.esp.enabled then pcall(hide_all_esp) end
    if R.Enabled then pcall(recoilApply) else recoilRestore() end
end

local UI_FIELDS = { "style", "accent", "scale", "panel", "bg", "bg_vis" }

local function snapshot()
    local s = { cfg = dump_settings(), keys = {}, ui = {} }
    for k, v in pairs(SAVED.keys) do s.keys[k] = v end
    for _, f in ipairs(UI_FIELDS) do s.ui[f] = SAVED[f] end
    return s
end

local function apply_snapshot(s)
    if type(s) ~= "table" then return false end
    if type(s.cfg) == "table" then apply_cfg(s.cfg) end
    if type(s.keys) == "table" then
        SAVED.keys = {}
        for k, v in pairs(s.keys) do SAVED.keys[k] = v end
    end
    if type(s.ui) == "table" then
        for _, f in ipairs(UI_FIELDS) do SAVED[f] = s.ui[f] end
    end
    SAVED.cfg = dump_settings()
    save_cfg()
    return true
end

-- ==== recoil: keep retrying until the recoil module is found and scaled ====

task.spawn(function()
    local tries = 0
    while running do
        if R.Enabled and not R.applied then
            tries = tries + 1
            pcall(recoilApply)
        end
        sleep_running(tries < 30 and 2 or 10)
    end
end)

-- ==== menu: custom DZ METHODS UI (blue theme, no external libraries) ====

local build_menu
local menu_conns = {}
local menu_win = nil
local menu_gen = 0
local startup_loaded = false

local function bind_m(conn)
    menu_conns[#menu_conns + 1] = conn
end

local function rebuild_menu()
    local vis = ui_window ~= nil and ui_window.Toggle == true
    for _, c in ipairs(menu_conns) do pcall(function() c:Disconnect() end) end
    menu_conns = {}
    if menu_win then pcall(function() menu_win:Destroy() end) end
    menu_win = nil
    ui_window = nil
    for k in pairs(ui_refs) do ui_refs[k] = nil end
    menu_gen = menu_gen + 1
    local ok, err = pcall(build_menu, vis)
    if not ok then print("[DZ] menu rebuild failed:", err) end
end

function build_menu(start_visible)
    if ui_window then return true end
    local TweenService = game:GetService("TweenService")
    local saved = SAVED
    local my_gen = menu_gen

    local C = {
        bg     = Color3.fromRGB(9, 13, 25),
        panel  = Color3.fromRGB(16, 23, 43),
        elem   = Color3.fromRGB(27, 38, 68),
        stroke = Color3.fromRGB(38, 54, 96),
        text   = Color3.fromRGB(230, 237, 252),
        muted  = Color3.fromRGB(125, 140, 176),
    }
    local ACCENTS = {
        Color3.fromRGB(0, 110, 255),
        Color3.fromRGB(0, 255, 255),
        Color3.fromRGB(170, 0, 255),
        Color3.fromRGB(255, 0, 0),
        Color3.fromRGB(0, 255, 60),
        Color3.fromRGB(255, 0, 200),
    }
    local accent = ACCENTS[1]
    local recolor = {}
    local panels = {}
    local uid_n = 0
    local function uid() uid_n = uid_n + 1 return uid_n end

    local function key_from(name, fallback)
        if type(name) == "string" then
            local ok, k = pcall(function() return Enum.KeyCode[name] end)
            if ok and k then return k end
        end
        return fallback
    end

    local Window = {
        Toggle = false,
        Binding = false,
        Consumed = nil,
        HideKey = key_from(saved.keys.hide, Enum.KeyCode.Insert),
    }
    CONFIG.aim.key = key_from(saved.keys.aim, CONFIG.aim.key)
    R.key = key_from(saved.keys.recoil, R.key)
    CONFIG.esp.key = key_from(saved.keys.esp, CONFIG.esp.key)
    CONFIG.unload_key = key_from(saved.keys.unload, CONFIG.unload_key)
    CONFIG.cursor_key = key_from(saved.keys.cursor, CONFIG.cursor_key)

    -- load saved settings once per injection (skipped when "Auto load" is off)
    if not startup_loaded then
        startup_loaded = true
        if SAVED.auto_load ~= false and type(SAVED.cfg) == "table" then apply_cfg(SAVED.cfg) end
    end
    ui_window = Window
    menu_win = nil

    local U = { binding = nil, drag = nil, slide = nil }

    -- ---- helpers ----
    local function mk(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props) do o[k] = v end
        if parent then o.Parent = parent end
        return o
    end
    local function corner(o, r)
        return mk("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o)
    end
    local function stroke(o, color, th, tr)
        return mk("UIStroke", { Color = color, Thickness = th or 1, Transparency = tr or 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
    end
    local function label(parent, text, props)
        local l = mk("TextLabel", {
            BackgroundTransparency = 1, Text = text, Font = Enum.Font.Gotham, TextSize = 13,
            TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
        }, nil)
        for k, v in pairs(props or {}) do l[k] = v end
        l.Parent = parent
        return l
    end
    local function tween(o, t, props)
        pcall(function()
            TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
        end)
    end
    local function reg(fn)
        recolor[#recolor + 1] = fn
        fn()
    end
    local function set_accent(c)
        accent = c
        for _, fn in ipairs(recolor) do pcall(fn) end
    end
    local function near(a, b)
        return (a.R - b.R) ^ 2 + (a.G - b.G) ^ 2 + (a.B - b.B) ^ 2 < 0.0004
    end

    -- ---- window ----
    local win = mk("CanvasGroup", {
        Name = "Window", Size = UDim2.fromOffset(690, 460),
        Position = UDim2.new(0, 30, 0.5, -230),
        BackgroundColor3 = C.bg, BorderSizePixel = 0, GroupTransparency = 1, Visible = false,
    }, menu_gui)
    menu_win = win
    corner(win, 12)
    local winStroke = stroke(win, accent, 1.5, 0.15)
    reg(function() winStroke.Color = accent end)
    local uiScale = mk("UIScale", { Scale = math.clamp(tonumber(saved.scale) or 0.85, 0.5, 1.3) }, win)

    local bgimg = mk("ImageLabel", {
        Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        Image = "", ImageTransparency = 1, ScaleType = Enum.ScaleType.Crop, ZIndex = 1,
    }, win)
    local content = mk("Frame", { Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, win)

    -- title bar
    local title = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.panel, BackgroundTransparency = 0.15, BorderSizePixel = 0,
    }, content)
    local accentBar = mk("Frame", {
        Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, BackgroundColor3 = accent,
    }, title)
    reg(function() accentBar.BackgroundColor3 = accent end)
    local titleText = label(title, "", {
        Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0, 260, 1, -2),
        Font = Enum.Font.GothamBold, TextSize = 18, RichText = true,
    })
    reg(function()
        titleText.Text = string.format('<font color="rgb(%d,%d,%d)">DZ</font> METHODS',
            math.floor(accent.R * 255), math.floor(accent.G * 255), math.floor(accent.B * 255))
    end)
    local hint = label(title, "", {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -48, 0, 0), Size = UDim2.new(0, 220, 1, -2),
        TextXAlignment = Enum.TextXAlignment.Right, TextSize = 12, TextColor3 = C.muted,
    })
    local function refresh_hint()
        hint.Text = "[" .. Window.HideKey.Name .. "] hide / show"
    end
    refresh_hint()
    local hideBtn = mk("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, -1), Size = UDim2.fromOffset(26, 26),
        BackgroundColor3 = C.elem, Text = "-", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.text,
        AutoButtonColor = false,
    }, title)
    corner(hideBtn, 6)
    hideBtn.MouseButton1Click:Connect(function() Window:SetVisible(false) end)

    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            local sp, st = input.Position, win.Position
            U.drag = function(i)
                local d = i.Position - sp
                win.Position = UDim2.new(st.X.Scale, st.X.Offset + d.X, st.Y.Scale, st.Y.Offset + d.Y)
            end
        end
    end)

    -- sidebar + pages
    local side = mk("Frame", {
        Position = UDim2.fromOffset(0, 44), Size = UDim2.new(0, 128, 1, -44),
        BackgroundColor3 = C.panel, BackgroundTransparency = 0.35, BorderSizePixel = 0,
    }, content)
    mk("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, side)
    mk("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, side)
    local pagesHost = mk("Frame", {
        Position = UDim2.fromOffset(140, 56), Size = UDim2.new(1, -152, 1, -68), BackgroundTransparency = 1,
    }, content)

    local function column(parent, right)
        local sf = mk("ScrollingFrame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(0.5, -5, 1, 0),
            Position = right and UDim2.new(0.5, 5, 0, 0) or UDim2.new(0, 0, 0, 0),
            ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
            ScrollBarImageColor3 = accent,
        }, parent)
        reg(function() sf.ScrollBarImageColor3 = accent end)
        mk("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
        mk("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, sf)
        return sf
    end

    local tabs = {}
    local function select_tab(t)
        for _, x in ipairs(tabs) do
            x.sel = (x == t)
            x.page.Visible = x.sel
            x.paint()
        end
    end
    local function add_tab(name)
        local t = { sel = false }
        t.btn = mk("TextButton", {
            Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.elem, BackgroundTransparency = 1,
            AutoButtonColor = false, Text = "   " .. name, Font = Enum.Font.GothamMedium, TextSize = 13,
            TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = uid(),
        }, side)
        corner(t.btn, 7)
        t.bar = mk("Frame", { Size = UDim2.new(0, 3, 0, 18), Position = UDim2.new(0, 2, 0.5, -9), BorderSizePixel = 0, Visible = false }, t.btn)
        corner(t.bar, 2)
        t.page = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, pagesHost)
        t.left = column(t.page, false)
        t.right = column(t.page, true)
        t.paint = function()
            t.btn.BackgroundTransparency = t.sel and 0.1 or 1
            t.btn.TextColor3 = t.sel and C.text or C.muted
            t.bar.Visible = t.sel
            t.bar.BackgroundColor3 = accent
        end
        reg(t.paint)
        t.btn.MouseButton1Click:Connect(function() select_tab(t) end)
        tabs[#tabs + 1] = t
        return t
    end

    -- ---- widgets ----
    local Section = {}
    Section.__index = Section

    local function new_section(col, name)
        local f = mk("Frame", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = uid(),
        }, col)
        corner(f, 9)
        stroke(f, C.stroke, 1, 0.2)
        panels[#panels + 1] = f
        mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, f)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11),
        }, f)
        local h = label(f, string.upper(name), {
            Size = UDim2.new(1, 0, 0, 16), Font = Enum.Font.GothamBold, TextSize = 11, LayoutOrder = uid(),
        })
        reg(function() h.TextColor3 = accent end)
        return setmetatable({ frame = f }, Section)
    end

    local function row(sec, h)
        return mk("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundTransparency = 1, LayoutOrder = uid() }, sec.frame)
    end

    function Section:AddLabel(text)
        local r = row(self, math.max(18, math.ceil(#text / 34) * 15))
        label(r, text, { Size = UDim2.fromScale(1, 1), TextSize = 12, TextColor3 = C.muted, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
    end

    function Section:AddInfo(text)
        local l = mk("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
            Text = text or "", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.muted, TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = uid(),
        }, self.frame)
        return { Set = function(t) l.Text = tostring(t) end }
    end

    function Section:AddToggle(o)
        local r = row(self, 26)
        label(r, o.Name, { Size = UDim2.new(1, -46, 1, 0) })
        local sw = mk("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(38, 20), BackgroundColor3 = C.elem, BorderSizePixel = 0 }, r)
        corner(sw, 10)
        local knob = mk("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, sw)
        corner(knob, 8)
        local btn = mk("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "" }, r)
        local state = o.Default and true or false
        local function render(anim)
            local pos = state and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2)
            local col = state and accent or C.elem
            if anim then
                tween(knob, 0.12, { Position = pos })
                tween(sw, 0.12, { BackgroundColor3 = col })
            else
                knob.Position = pos
                sw.BackgroundColor3 = col
            end
        end
        reg(function() render(false) end)
        btn.MouseButton1Click:Connect(function()
            state = not state
            render(true)
            if o.Callback then pcall(o.Callback, state) end
        end)
        return {
            Set = function(v) state = v and true or false render(true) end,
            Get = function() return state end,
        }
    end

    function Section:AddSlider(o)
        local min, max, step = o.Min, o.Max, o.Step or 1
        local r = row(self, 40)
        label(r, o.Name, { Size = UDim2.new(0.6, 0, 0, 18) })
        local valL = label(r, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0.4, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.muted, TextSize = 12 })
        local track = mk("Frame", { Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = C.elem, BorderSizePixel = 0 }, r)
        corner(track, 3)
        local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0 }, track)
        corner(fill, 3)
        local knob = mk("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(13, 13), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3 }, track)
        corner(knob, 7)
        reg(function() fill.BackgroundColor3 = accent end)
        local hit = mk("TextButton", { Position = UDim2.new(0, 0, 0, 16), Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Text = "" }, r)
        local val = o.Default or min
        local function fmt(v)
            local s
            if step >= 1 then s = tostring(math.floor(v + 0.5))
            elseif step >= 0.1 then s = string.format("%.1f", v)
            else s = string.format("%.2f", v) end
            return s .. (o.Suffix or "")
        end
        local function setv(v, fire)
            v = math.clamp(v, min, max)
            v = math.floor((v - min) / step + 0.5) * step + min
            v = math.clamp(tonumber(string.format("%.4f", v)) or v, min, max)
            val = v
            local frac = (max > min) and ((v - min) / (max - min)) or 0
            fill.Size = UDim2.new(frac, 0, 1, 0)
            knob.Position = UDim2.new(frac, 0, 0.5, 0)
            valL.Text = fmt(v)
            if fire and o.Callback then pcall(o.Callback, v) end
        end
        local function from_x(x)
            local w = math.max(track.AbsoluteSize.X, 1)
            setv(min + (max - min) * math.clamp((x - track.AbsolutePosition.X) / w, 0, 1), true)
        end
        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                U.slide = { move = from_x, commit = o.Commit }
                from_x(input.Position.X)
            end
        end)
        setv(val, false)
        return { Set = function(v) setv(v, false) end, Get = function() return val end }
    end

    function Section:AddDropdown(o)
        local r = row(self, 28)
        label(r, o.Name, { Size = UDim2.new(0.5, 0, 1, 0) })
        local btn = mk("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.5, 0, 0, 24),
            BackgroundColor3 = C.elem, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.text, AutoButtonColor = false, Text = "",
        }, r)
        corner(btn, 6)
        stroke(btn, C.stroke, 1, 0.2)
        local idx = 1
        for i, v in ipairs(o.Values) do if v == o.Default then idx = i end end
        local function render() btn.Text = tostring(o.Values[idx]) .. "  >" end
        render()
        btn.MouseButton1Click:Connect(function()
            idx = idx % #o.Values + 1
            render()
            if o.Callback then pcall(o.Callback, o.Values[idx]) end
        end)
        return { Set = function(v) for i, x in ipairs(o.Values) do if x == v then idx = i end end render() end }
    end

    function Section:AddButton(o)
        local btn = mk("TextButton", {
            Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.elem, Text = o.Name, Font = Enum.Font.GothamMedium,
            TextSize = 13, TextColor3 = C.text, AutoButtonColor = false, LayoutOrder = uid(),
        }, self.frame)
        corner(btn, 7)
        local st = stroke(btn, o.Risky and Color3.fromRGB(220, 70, 70) or C.stroke, 1, 0.2)
        reg(function() if not o.Risky then st.Color = accent end end)
        btn.MouseEnter:Connect(function() tween(btn, 0.1, { BackgroundColor3 = o.Risky and Color3.fromRGB(80, 30, 36) or Color3.fromRGB(36, 52, 92) }) end)
        btn.MouseLeave:Connect(function() tween(btn, 0.1, { BackgroundColor3 = C.elem }) end)
        btn.MouseButton1Click:Connect(function() if o.Callback then pcall(o.Callback) end end)
        return btn
    end

    function Section:AddKeybind(o)
        local r = row(self, 28)
        label(r, o.Name, { Size = UDim2.new(0.55, 0, 1, 0) })
        local btn = mk("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.45, 0, 0, 24),
            BackgroundColor3 = C.elem, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.text, AutoButtonColor = false, Text = "",
        }, r)
        corner(btn, 6)
        local st = stroke(btn, C.stroke, 1, 0.2)
        local function render()
            if U.binding and U.binding.btn == btn then
                btn.Text = "press a key..."
                st.Color = accent
            else
                btn.Text = "[" .. o.Get().Name .. "]"
                st.Color = C.stroke
            end
        end
        render()
        btn.MouseButton1Click:Connect(function()
            if U.binding then
                local old = U.binding
                U.binding = nil
                old.render()
            end
            U.binding = { btn = btn, render = render, cb = o.Set }
            Window.Binding = true
            render()
        end)
        return { Render = render }
    end

    function Section:AddSwatches(o)
        local r = row(self, 48)
        label(r, o.Name, { Size = UDim2.new(1, 0, 0, 18) })
        local list = {}
        local current = o.Default
        local function paint()
            for _, b in ipairs(list) do b.st.Enabled = current ~= nil and near(b.color, current) end
        end
        for i, c in ipairs(o.Colors) do
            local b = mk("TextButton", {
                Position = UDim2.fromOffset((i - 1) * 23, 22), Size = UDim2.fromOffset(20, 20),
                BackgroundColor3 = c, Text = "", AutoButtonColor = false,
            }, r)
            corner(b, 5)
            local st = mk("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
            list[#list + 1] = { color = c, st = st }
            b.MouseButton1Click:Connect(function()
                current = c
                paint()
                if o.Callback then pcall(o.Callback, c, i) end
            end)
        end
        paint()
    end

    function Section:AddTextBox(o)
        local r = row(self, 52)
        label(r, o.Name, { Size = UDim2.new(1, 0, 0, 18) })
        local tb = mk("TextBox", {
            Position = UDim2.new(0, 0, 0, 22), Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.elem,
            Text = o.Default or "", PlaceholderText = o.Placeholder or "", PlaceholderColor3 = C.muted,
            TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, r)
        corner(tb, 6)
        mk("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, tb)
        local st = stroke(tb, C.stroke, 1, 0.2)
        reg(function() if tb:IsFocused() then st.Color = accent end end)
        tb.Focused:Connect(function() st.Color = accent end)
        tb.FocusLost:Connect(function(enter)
            st.Color = C.stroke
            if o.Callback then pcall(o.Callback, tb.Text, enter) end
        end)
        return tb
    end

    -- ---- global input plumbing ----
    bind_m(UserInputService.InputBegan:Connect(function(input)
        if U.binding and input.UserInputType == Enum.UserInputType.Keyboard then
            local b = U.binding
            U.binding = nil
            Window.Binding = false
            Window.Consumed = input
            if input.KeyCode ~= Enum.KeyCode.Escape then pcall(b.cb, input.KeyCode) end
            b.render()
        end
    end))
    bind_m(UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            if U.drag then pcall(U.drag, input) end
            if U.slide then pcall(U.slide.move, input.Position.X) end
        end
    end))
    bind_m(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            U.drag = nil
            if U.slide then
                local s = U.slide
                U.slide = nil
                if s.commit then pcall(s.commit) end
            end
        end
    end))

    function Window:SetVisible(v)
        self.Toggle = v and true or false
        if self.Toggle then
            win.Visible = true
            tween(win, 0.18, { GroupTransparency = 0 })
        else
            tween(win, 0.15, { GroupTransparency = 1 })
            task.delay(0.17, function()
                if not Window.Toggle then win.Visible = false end
            end)
        end
    end

    local SWATCH = {
        Color3.fromRGB(255, 0, 0),     -- red
        Color3.fromRGB(255, 128, 0),   -- orange
        Color3.fromRGB(255, 255, 0),   -- yellow
        Color3.fromRGB(0, 255, 60),    -- green
        Color3.fromRGB(0, 255, 255),   -- cyan
        Color3.fromRGB(0, 110, 255),   -- blue
        Color3.fromRGB(170, 0, 255),   -- purple
        Color3.fromRGB(255, 0, 200),   -- pink
        Color3.fromRGB(255, 255, 255), -- white
        Color3.fromRGB(0, 0, 0),       -- black
    }

    -- ================= AIM =================
    local tAim = add_tab("AIM")
    local sAim = new_section(tAim.left, "Soft aim")
    ui_refs.aim = sAim:AddToggle({ Name = "Enabled", Default = CONFIG.aim.enabled,
        Callback = function(v) CONFIG.aim.enabled = v end })
    sAim:AddDropdown({ Name = "Hitbox", Values = { "Head", "UpperTorso", "HumanoidRootPart" }, Default = CONFIG.aim.hit_part,
        Callback = function(v) CONFIG.aim.hit_part = v end })
    sAim:AddToggle({ Name = "Sticky lock", Default = CONFIG.aim.sticky,
        Callback = function(v) CONFIG.aim.sticky = v end })
    sAim:AddToggle({ Name = "Wall check", Default = CONFIG.aim.wall_check,
        Callback = function(v) CONFIG.aim.wall_check = v end })
    sAim:AddToggle({ Name = "Ignore teammates", Default = CONFIG.aim.team_check,
        Callback = function(v) CONFIG.aim.team_check = v end })
    sAim:AddToggle({ Name = "Include NPCs", Default = CONFIG.aim.include_npcs,
        Callback = function(v) CONFIG.aim.include_npcs = v end })
    sAim:AddToggle({ Name = "Predict fall / jump", Default = CONFIG.aim.predict_fall,
        Callback = function(v) CONFIG.aim.predict_fall = v end })
    local sFov = new_section(tAim.left, "FOV circle")
    sFov:AddToggle({ Name = "Show circle", Default = CONFIG.aim.show_fov,
        Callback = function(v) CONFIG.aim.show_fov = v end })
    sFov:AddSwatches({ Name = "Circle color", Colors = SWATCH, Default = CONFIG.aim.fov_color,
        Callback = function(c) CONFIG.aim.fov_color = c end })

    local sTune = new_section(tAim.right, "Tuning")
    sTune:AddSlider({ Name = "Sensitivity", Min = 1, Max = 10, Step = 0.5, Default = CONFIG.aim.sensitivity,
        Callback = function(v) CONFIG.aim.sensitivity = v end })
    sTune:AddSlider({ Name = "FOV radius", Min = 20, Max = 400, Step = 5, Suffix = " px", Default = CONFIG.aim.fov,
        Callback = function(v) CONFIG.aim.fov = v end })
    sTune:AddSlider({ Name = "Prediction", Min = 0, Max = 400, Step = 5, Suffix = " ms", Default = math.floor(CONFIG.aim.lead * 1000 + 0.5),
        Callback = function(v) CONFIG.aim.lead = v / 1000 end })
    sTune:AddSlider({ Name = "Anti-jitter", Min = 5, Max = 40, Step = 1, Default = CONFIG.aim.smooth_aim,
        Callback = function(v) CONFIG.aim.smooth_aim = v end })
    sTune:AddSlider({ Name = "Trace", Min = 0, Max = 100, Step = 5, Suffix = " %", Default = math.floor(CONFIG.aim.trace * 100 + 0.5),
        Callback = function(v) CONFIG.aim.trace = v / 100 end })
    sTune:AddSlider({ Name = "Release speed", Min = 4, Max = 40, Step = 1, Suffix = " px", Default = CONFIG.aim.break_speed,
        Callback = function(v) CONFIG.aim.break_speed = v end })
    sTune:AddSlider({ Name = "Max distance", Min = 100, Max = 10000, Step = 100, Suffix = " studs", Default = CONFIG.aim.max_distance,
        Callback = function(v) CONFIG.aim.max_distance = v end })

    -- ================= VISUAL =================
    local tVis = add_tab("VISUAL")
    local sEsp = new_section(tVis.left, "ESP chams (outline)")
    ui_refs.esp = sEsp:AddToggle({ Name = "Outline ESP", Default = CONFIG.esp.enabled,
        Callback = function(v)
            CONFIG.esp.enabled = v
            if not v then hide_all_esp() end
        end })
    sEsp:AddToggle({ Name = "HP bar", Default = CONFIG.esp.hp_bar, Callback = function(v) CONFIG.esp.hp_bar = v end })
    sEsp:AddToggle({ Name = "NPC ESP", Default = CONFIG.esp.include_npcs, Callback = function(v) CONFIG.esp.include_npcs = v end })
    sEsp:AddToggle({ Name = "Hide teammates", Default = CONFIG.esp.team_check, Callback = function(v) CONFIG.esp.team_check = v end })
    sEsp:AddSlider({ Name = "Outline strength", Min = 10, Max = 100, Step = 5, Suffix = " %", Default = CONFIG.esp.strength,
        Callback = function(v) CONFIG.esp.strength = v end })
    sEsp:AddSlider({ Name = "Max outlines", Min = 5, Max = 30, Step = 1, Default = CONFIG.esp.max_outlines,
        Callback = function(v) CONFIG.esp.max_outlines = v end })
    sEsp:AddSlider({ Name = "Max distance", Min = 100, Max = 10000, Step = 100, Suffix = " studs", Default = CONFIG.esp.max_distance,
        Callback = function(v) CONFIG.esp.max_distance = v end })

    local sCol = new_section(tVis.left, "Colors")
    sCol:AddSwatches({ Name = "Chams color (enemy + NPC)", Colors = SWATCH, Default = CONFIG.esp.enemy_color,
        Callback = function(c) CONFIG.esp.enemy_color = c CONFIG.esp.npc_color = c end })
    sCol:AddSwatches({ Name = "Enemy", Colors = SWATCH, Default = CONFIG.esp.enemy_color, Callback = function(c) CONFIG.esp.enemy_color = c end })
    sCol:AddSwatches({ Name = "Team", Colors = SWATCH, Default = CONFIG.esp.team_color, Callback = function(c) CONFIG.esp.team_color = c end })
    sCol:AddSwatches({ Name = "NPC", Colors = SWATCH, Default = CONFIG.esp.npc_color, Callback = function(c) CONFIG.esp.npc_color = c end })

    local sRec = new_section(tVis.right, "Recoil")
    ui_refs.recoil = sRec:AddToggle({ Name = "Recoil control", Default = R.Enabled,
        Callback = function(v)
            R.Enabled = v
            if v then pcall(recoilApply) else recoilRestore() end
        end })
    sRec:AddSlider({ Name = "Recoil amount", Min = 10, Max = 100, Step = 5, Suffix = " %", Default = math.floor(R.Scale * 100 + 0.5),
        Callback = function(v) R.Scale = v / 100 end,
        Commit = function() if R.Enabled then pcall(recoilApply) end end })
    sRec:AddLabel("100% = original recoil, lower = less recoil. Re-equip the gun if nothing changes.")

    -- ================= MISC =================
    local tMisc = add_tab("MISC")
    local sGen = new_section(tMisc.left, "General")
    sGen:AddLabel("Everything is saved to DZMETHODS_ui.json in your executor workspace (see the SETTINGS tab).")
    sGen:AddButton({ Name = "Unload script", Risky = true, Callback = unload })

    local sKeys = new_section(tMisc.right, "Keybinds")
    sKeys:AddLabel("Click a key button, then press the key you want. Esc = cancel. The menu stays visible while you play; hold the Free cursor key to click it when your mouse is locked.")
    local function bind_key(name, id, get, set)
        sKeys:AddKeybind({ Name = name, Get = get,
            Set = function(k)
                set(k)
                saved.keys[id] = k.Name
                save_cfg()
                refresh_hint()
            end })
    end
    bind_key("Hide / show UI", "hide", function() return Window.HideKey end, function(k) Window.HideKey = k end)
    bind_key("Aim toggle", "aim", function() return CONFIG.aim.key end, function(k) CONFIG.aim.key = k end)
    bind_key("Recoil toggle", "recoil", function() return R.key end, function(k) R.key = k end)
    bind_key("ESP toggle", "esp", function() return CONFIG.esp.key end, function(k) CONFIG.esp.key = k end)
    bind_key("Free cursor (hold)", "cursor", function() return CONFIG.cursor_key end, function(k) CONFIG.cursor_key = k end)
    bind_key("Unload", "unload", function() return CONFIG.unload_key end, function(k) CONFIG.unload_key = k end)

    -- ================= THEME =================
    local tTheme = add_tab("THEME")
    local STYLES = {
        Navy  = { bg = Color3.fromRGB(9, 13, 25), panel = Color3.fromRGB(16, 23, 43), elem = Color3.fromRGB(27, 38, 68),
                  stroke = Color3.fromRGB(38, 54, 96), text = Color3.fromRGB(230, 237, 252), muted = Color3.fromRGB(125, 140, 176) },
        Black = { bg = Color3.fromRGB(5, 5, 7), panel = Color3.fromRGB(13, 13, 16), elem = Color3.fromRGB(26, 26, 32),
                  stroke = Color3.fromRGB(44, 44, 54), text = Color3.fromRGB(236, 236, 242), muted = Color3.fromRGB(138, 138, 152) },
    }
    local function apply_style(name)
        local to = STYLES[name]
        if not to then return end
        local from = {}
        for k, v in pairs(C) do from[k] = v end
        for k, v in pairs(to) do C[k] = v end
        local function remap(c)
            for k, old in pairs(from) do
                if near(c, old) then return C[k] end
            end
            return nil
        end
        for _, d in ipairs(win:GetDescendants()) do
            if d:IsA("GuiObject") then
                for _, p in ipairs({ "BackgroundColor3", "TextColor3", "PlaceholderColor3" }) do
                    local ok, cur = pcall(function() return d[p] end)
                    if ok and typeof(cur) == "Color3" then
                        local n = remap(cur)
                        if n then d[p] = n end
                    end
                end
            elseif d:IsA("UIStroke") then
                local n = remap(d.Color)
                if n then d.Color = n end
            end
        end
        win.BackgroundColor3 = C.bg
    end

    local sAcc = new_section(tTheme.left, "Style and accent")
    sAcc:AddDropdown({ Name = "Style", Values = { "Navy", "Black" }, Default = saved.style or "Navy",
        Callback = function(v)
            apply_style(v)
            saved.style = v
            save_cfg()
        end })
    sAcc:AddSwatches({ Name = "Accent color", Colors = ACCENTS, Default = ACCENTS[tonumber(saved.accent) or 1],
        Callback = function(c, i)
            set_accent(c)
            saved.accent = i
            save_cfg()
        end })
    local panel_alpha = tonumber(saved.panel) or 75
    local function apply_panels()
        for _, p in ipairs(panels) do p.BackgroundTransparency = 1 - panel_alpha / 100 end
    end
    sAcc:AddSlider({ Name = "Panel opacity", Min = 20, Max = 100, Step = 5, Suffix = " %", Default = panel_alpha,
        Callback = function(v) panel_alpha = v apply_panels() end,
        Commit = function() saved.panel = panel_alpha save_cfg() end })

    local bg_vis = tonumber(saved.bg_vis) or 55
    local bg_text = type(saved.bg) == "string" and saved.bg or ""
    local function apply_bg_vis()
        if bgimg.Image ~= "" then bgimg.ImageTransparency = 1 - bg_vis / 100 end
    end
    local function resolve_image(text)
        text = tostring(text or ""):gsub("%s", "")
        if text == "" then return "" end
        if text:sub(1, 5) == "file:" then
            local ok, asset = pcall(function() return getcustomasset(text:sub(6)) end)
            return (ok and asset) or ""
        end
        local id = text:match("%d+")
        if not id then return "" end
        local okO, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
        if okO and type(objs) == "table" and objs[1] then
            local o = objs[1]
            local tex = nil
            if o:IsA("Decal") or o:IsA("Texture") then tex = o.Texture end
            pcall(function() o:Destroy() end)
            if tex and tex ~= "" then return tex end
        end
        return "rbxassetid://" .. id
    end
    local function set_bg(text)
        bg_text = text or ""
        saved.bg = bg_text
        save_cfg()
        task.spawn(function()
            local img = resolve_image(bg_text)
            bgimg.Image = img
            if img == "" then bgimg.ImageTransparency = 1 else apply_bg_vis() end
        end)
    end

    local sBg = new_section(tTheme.right, "Background")
    local bgBox = sBg:AddTextBox({ Name = "Decal / image ID", Default = bg_text,
        Placeholder = "123456789  |  rbxassetid://...  |  file:name.png",
        Callback = function(text) set_bg(text) end })
    sBg:AddSlider({ Name = "Background visibility", Min = 5, Max = 100, Step = 5, Suffix = " %", Default = bg_vis,
        Callback = function(v) bg_vis = v apply_bg_vis() end,
        Commit = function() saved.bg_vis = bg_vis save_cfg() end })
    sBg:AddButton({ Name = "Clear background", Callback = function() bgBox.Text = "" set_bg("") end })
    sBg:AddLabel("Paste a Roblox decal or image ID and press Enter. file:name.png loads an image from your executor workspace folder (if your executor supports getcustomasset).")

    -- ================= SETTINGS =================
    local tSet = add_tab("SETTINGS")
    local sAuto = new_section(tSet.left, "Auto save / load")
    sAuto:AddToggle({ Name = "Auto save", Default = SAVED.auto_save ~= false,
        Callback = function(v)
            SAVED.auto_save = v
            if v then SAVED.cfg = dump_settings() end
            save_cfg()
        end })
    sAuto:AddToggle({ Name = "Auto load on inject", Default = SAVED.auto_load ~= false,
        Callback = function(v) SAVED.auto_load = v save_cfg() end })
    sAuto:AddLabel("With both on, your last setup (sliders, toggles, colors, keybinds, theme) comes back in every game and after every rejoin.")

    local sSize = new_section(tSet.left, "Interface")
    sSize:AddSlider({ Name = "UI size", Min = 50, Max = 130, Step = 5, Suffix = " %",
        Default = math.floor(uiScale.Scale * 100 + 0.5),
        Callback = function(v) uiScale.Scale = v / 100 end,
        Commit = function() saved.scale = uiScale.Scale save_cfg() end })

    local sCfg = new_section(tSet.right, "Saved configs")
    local cfg_list = sCfg:AddInfo("")
    local cfg_status = sCfg:AddInfo("")
    local cfgBox = sCfg:AddTextBox({ Name = "Config name", Placeholder = "type a name" })
    local function cfg_names()
        local n = {}
        for k in pairs(SAVED.configs) do n[#n + 1] = k end
        table.sort(n)
        return n
    end
    local function refresh_cfg_list()
        local n = cfg_names()
        cfg_list.Set(#n > 0 and ("Saved: " .. table.concat(n, ", ")) or "No saved configs yet.")
    end
    local function cfg_name()
        return ((cfgBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    refresh_cfg_list()
    sCfg:AddButton({ Name = "Save config", Callback = function()
        local name = cfg_name()
        if name == "" then cfg_status.Set("Type a config name first.") return end
        SAVED.configs[name] = snapshot()
        save_cfg()
        refresh_cfg_list()
        cfg_status.Set("Saved '" .. name .. "'.")
    end })
    sCfg:AddButton({ Name = "Load config", Callback = function()
        local name = cfg_name()
        local c = SAVED.configs[name]
        if not c then cfg_status.Set("No config named '" .. name .. "'.") return end
        apply_snapshot(c)
        task.spawn(rebuild_menu)
    end })
    sCfg:AddButton({ Name = "Delete config", Risky = true, Callback = function()
        local name = cfg_name()
        if SAVED.configs[name] == nil then cfg_status.Set("No config named '" .. name .. "'.") return end
        SAVED.configs[name] = nil
        save_cfg()
        refresh_cfg_list()
        cfg_status.Set("Deleted '" .. name .. "'.")
    end })
    sCfg:AddButton({ Name = "Next saved config", Callback = function()
        local n = cfg_names()
        if #n == 0 then return end
        local cur = cfg_name()
        local idx = 0
        for i, v in ipairs(n) do if v == cur then idx = i end end
        cfgBox.Text = n[idx % #n + 1]
    end })

    local sShare = new_section(tSet.right, "Move to another device")
    sShare:AddLabel("Executor files stay on one PC. Copy your code here and import it on the other device.")
    local share_status = sShare:AddInfo("")
    sShare:AddButton({ Name = "Copy config code", Callback = function()
        local ok, js = pcall(function() return HttpService:JSONEncode(snapshot()) end)
        if not ok then share_status.Set("Could not build the code.") return end
        local clip = setclipboard or toclipboard
        if type(clip) == "function" and pcall(clip, js) then
            share_status.Set("Copied. Paste it into 'Import config code' on the other device.")
        else
            print("[DZ] config code:", js)
            share_status.Set("No clipboard support - the code was printed to the console (F9).")
        end
    end })
    sShare:AddTextBox({ Name = "Import config code", Placeholder = "paste code, press Enter",
        Callback = function(text)
            text = tostring(text or "")
            if text:gsub("%s", "") == "" then return end
            local ok, d = pcall(function() return HttpService:JSONDecode(text) end)
            if ok and type(d) == "table" and apply_snapshot(d) then
                share_status.Set("Imported. Rebuilding UI...")
                task.spawn(rebuild_menu)
            else
                share_status.Set("That code is not valid.")
            end
        end })

    -- finish
    apply_panels()
    if saved.style and STYLES[saved.style] and saved.style ~= "Navy" then apply_style(saved.style) end
    if bg_text ~= "" then set_bg(bg_text) end
    local ia = tonumber(saved.accent)
    if ia and ACCENTS[ia] then set_accent(ACCENTS[ia]) end
    select_tab(tabs[1])
    if start_visible then Window:SetVisible(true) end

    -- autosave: changes are written to disk within ~2 seconds (when "Auto save" is on)
    local last_json = ""
    task.spawn(function()
        while running and my_gen == menu_gen do
            if SAVED.auto_save ~= false then
                local ok, js = pcall(function() return HttpService:JSONEncode(dump_settings()) end)
                if ok and js ~= last_json then
                    last_json = js
                    SAVED.cfg = dump_settings()
                    save_cfg()
                end
            end
            sleep_running(2)
        end
    end)
    return true
end

do
    local ok, err = pcall(build_menu, false)
    if ok then
        print("[DZ] DZ METHODS loaded - UI is hidden, press " .. (ui_window and ui_window.HideKey.Name or "Insert") .. " to open it")
    else
        print("[DZ] menu build failed:", err)
    end
end

-- ==== loops ====

task.spawn(function()
    while running do
        pcall(resolve_team)
        sleep_running((TEAM.squad or TEAM.faction) and 15 or 4)
    end
end)

bind(RunService.RenderStepped:Connect(function()
    if not running then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end

    -- menu stays visible while playing; hold the cursor key to free the mouse and click it
    if ui_window ~= nil and ui_window.Toggle == true and UserInputService:IsKeyDown(CONFIG.cursor_key) then
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        UserInputService.MouseIconEnabled = true
    end

    local viewport = camera.ViewportSize
    fov_circle.Visible = CONFIG.aim.enabled and CONFIG.aim.show_fov
    if fov_circle.Visible then
        fov_circle.Position = UDim2.fromOffset(viewport.X * 0.5, viewport.Y * 0.5)
        fov_circle.Size = UDim2.fromOffset(CONFIG.aim.fov * 2, CONFIG.aim.fov * 2)
        fov_stroke.Color = CONFIG.aim.fov_color
    end

end))

bind(Players.PlayerRemoving:Connect(function()
    resolve_team()
end))

bind(Players.PlayerAdded:Connect(function()
    resolve_team()
end))

bind(UserInputService.InputBegan:Connect(function(input, game_processed)
    if not running then return end
    if ui_window and (ui_window.Binding or ui_window.Consumed == input) then return end
    if game_processed then return end
    local k = input.KeyCode
    if k == Enum.KeyCode.Unknown then return end
    if ui_window and k == ui_window.HideKey then
        ui_window:SetVisible(not ui_window.Toggle)
    elseif k == CONFIG.esp.key then
        CONFIG.esp.enabled = not CONFIG.esp.enabled
        if not CONFIG.esp.enabled then hide_all_esp() end
        if ui_refs.esp then ui_refs.esp.Set(CONFIG.esp.enabled) end
        print("[DZ] ESP:", CONFIG.esp.enabled and "on" or "off")
    elseif k == CONFIG.aim.key then
        CONFIG.aim.enabled = not CONFIG.aim.enabled
        if ui_refs.aim then ui_refs.aim.Set(CONFIG.aim.enabled) end
        print("[DZ] AIM:", CONFIG.aim.enabled and "on" or "off")
    elseif k == R.key then
        R.Enabled = not R.Enabled
        if R.Enabled then pcall(recoilApply) else recoilRestore() end
        if ui_refs.recoil then ui_refs.recoil.Set(R.Enabled) end
        print("[DZ] recoil:", R.Enabled and "on" or "off")
    elseif k == CONFIG.unload_key then
        unload()
    end
end))

-- ==== export ====

local genv = (type(getgenv) == "function" and getgenv()) or _G
genv.DZ_METHODS = {
    config = CONFIG,
    unload = unload,
    team = TEAM,
    resolve_team = resolve_team,
    dump_team = dump_team,
    toggle_menu = function()
        if ui_window then ui_window:SetVisible(not ui_window.Toggle) end
    end,
}

pcall(resolve_team)
