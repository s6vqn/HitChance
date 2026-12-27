-- =============================================================
--  DZ METHODS
--  Insert = hide/show menu (rebindable) | U = soft aim | Y = recoil | F2 = ESP | F4 = unload
-- =============================================================
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local GuiService       = game:GetService("GuiService")

local LP = Players.LocalPlayer

print("[DZ] load start (v3.4 — DZ METHODS ui)")

local CONFIG = {
    force_player_gui = false,            -- true = put overlay straight into PlayerGui (if the menu never shows)
    unload_key = Enum.KeyCode.F4,
    whitelist = {},                      -- ["Nickname" or UserId] = true — never draw / aim

esp = {
        enabled        = true,
        key            = Enum.KeyCode.F2,
        outline        = true,
        max_outlines   = 20,
        box            = false,
        name           = false,
        distance       = false,
        health         = false,
        team_check     = true,
        show_teammates = false,
        include_npcs   = true,
        include_corpses = true,
        corpse_color   = Color3.fromRGB(180, 180, 180),
        max_distance   = 700,
        enemy_color    = Color3.fromRGB(255, 60, 60),
        team_color     = Color3.fromRGB(80, 220, 120),
        npc_color      = Color3.fromRGB(255, 180, 60),
        
        -- Minimap / Radar
        minimap_enabled = true,
        minimap_size = 200,
        minimap_position = "topright", -- "topright", "topleft", "bottomright", "bottomleft"
        minimap_range = 1000,          -- studs radius shown on minimap
        minimap_show_players = true,
        minimap_show_npcs = true,
        minimap_show_corpses = true,
        minimap_show_team = true,
        minimap_rotation = true,       -- rotate with camera
        minimap_background = true,
        minimap_bg_color = Color3.fromRGB(10, 10, 15),
        minimap_border_color = Color3.fromRGB(60, 60, 80),
    },

    aim = {
        enabled       = false,
        key           = Enum.KeyCode.U,
        sensitivity   = 5,        -- 1 (banayad) .. 10 (mabilis humatak)
        max_deg       = 150,      -- limit ng bilis ng pag-ikot (deg/sec)
        ease_in       = 0.35,     -- segundo: dahan-dahang lumalakas ang hatak pagka-lock
        smooth_aim    = 18,       -- anti-jitter (12-30)
        lead          = 0.17,     -- prediction (segundo), 0 = off
        predict_fall  = true,
        trace         = 1,        -- 0-1: sunod sa galaw ng target
        break_speed   = 12,       -- px/frame ng mouse: bibitaw ang lock kapag mas mabilis ang hila mo
        sticky        = true,
        include_npcs  = true,
        fov           = 110,
        max_distance  = 500,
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
local OUT_COUNT = 0

-- ==== ESP (GUI overlay) ====

local ESP = {}
ESP.__index = ESP

local UDim2_fromOffset = UDim2.fromOffset
local UDim2_new = UDim2.new
local Color3_fromRGB = Color3.fromRGB
local Vector2_new = Vector2.new

function ESP.new()
    local self = setmetatable({}, ESP)

    self._label, self._box_color = nil, nil
    self._dist_m, self._dist_color = nil, nil
    self._hp_key, self._name_color = nil, nil

    self.box = Instance.new("Frame")
    self.box.BackgroundTransparency = 1
    self.box.BorderSizePixel = 0
    self.box.ZIndex = 2
    self.box.Visible = false
    self.box.Parent = esp_gui
    self.stroke = Instance.new("UIStroke")
    self.stroke.Thickness = 1
    self.stroke.Parent = self.box

    self.name = Instance.new("TextLabel")
    self.name.BackgroundTransparency = 1
    self.name.Font = Enum.Font.GothamMedium
    self.name.TextSize = 12
    self.name.TextColor3 = Color3_fromRGB(255, 255, 255)
    self.name.AnchorPoint = Vector2_new(0.5, 0)
    self.name.AutomaticSize = Enum.AutomaticSize.XY
    self.name.ZIndex = 3
    self.name.Visible = false
    self.name.Parent = esp_gui
    local ns = Instance.new("UIStroke")
    ns.Thickness = 1
    ns.Color = Color3_fromRGB(0, 0, 0)
    ns.Parent = self.name

    self.dist = Instance.new("TextLabel")
    self.dist.BackgroundTransparency = 1
    self.dist.Font = Enum.Font.Gotham
    self.dist.TextSize = 11
    self.dist.TextColor3 = Color3_fromRGB(255, 255, 255)
    self.dist.AnchorPoint = Vector2_new(0.5, 0)
    self.dist.AutomaticSize = Enum.AutomaticSize.XY
    self.dist.ZIndex = 3
    self.dist.Visible = false
    self.dist.Parent = esp_gui
    local ds = Instance.new("UIStroke")
    ds.Thickness = 1
    ds.Color = Color3_fromRGB(0, 0, 0)
    ds.Parent = self.dist

    self.hp_bg = Instance.new("Frame")
    self.hp_bg.BackgroundColor3 = Color3_fromRGB(10, 10, 10)
    self.hp_bg.BorderSizePixel = 0
    self.hp_bg.ZIndex = 2
    self.hp_bg.Visible = false
    self.hp_bg.Parent = esp_gui

    self.hp = Instance.new("Frame")
    self.hp.BorderSizePixel = 0
    self.hp.ZIndex = 3
    self.hp.Parent = self.hp_bg

    self.hl = Instance.new("Highlight")
    self.hl.FillTransparency = 1
    self.hl.OutlineTransparency = 0
    self.hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    self.hl.Enabled = false
    self.hl.Parent = hl_holder

    return self
end

function ESP:hide_parts()
    self.box.Visible = false
    self.name.Visible = false
    self.dist.Visible = false
    self.hp_bg.Visible = false
end

function ESP:hide()
    self:hide_parts()
    if self.hl.Enabled then self.hl.Enabled = false end
end

function ESP:outline(char, color, dist_studs)
    local hl = self.hl
    if not CONFIG.esp.outline then
        if hl.Enabled then hl.Enabled = false end
        return
    end
    OUT_COUNT = OUT_COUNT + 1
    if OUT_COUNT > CONFIG.esp.max_outlines then
        if hl.Enabled then hl.Enabled = false end
        return
    end
    if hl.Adornee ~= char then hl.Adornee = char end
    if self._hl_color ~= color then
        self._hl_color = color
        hl.OutlineColor = color
    end
    local t = math.clamp((dist_studs - 100) / 700, 0, 1)
    local ot = math.floor(t * 0.25 * 20 + 0.5) / 20
    if self._hl_ot ~= ot then
        self._hl_ot = ot
        hl.OutlineTransparency = ot
    end
    if not hl.Enabled then hl.Enabled = true end
end

function ESP:destroy()
    self.box:Destroy()
    self.name:Destroy()
    self.dist:Destroy()
    self.hp_bg:Destroy()
    self.hl:Destroy()
end

function ESP:render(char, hum, label, color, dist_studs)
    self:outline(char, color, dist_studs)
    local pos, size = body_box(char)
    if not pos then
        self:hide_parts()
        return
    end

    local cx = pos.X + size.X * 0.5

    self.box.Visible = CONFIG.esp.box
    if self.box.Visible then
        self.box.Position = UDim2_fromOffset(pos.X, pos.Y)
        self.box.Size = UDim2_fromOffset(size.X, size.Y)
        if self._box_color ~= color then
            self._box_color = color
            self.stroke.Color = color
        end
    end

    self.name.Visible = CONFIG.esp.name
    if self.name.Visible then
        self.name.Position = UDim2_fromOffset(cx, pos.Y - 18)
        if self._label ~= label then
            self._label = label
            self.name.Text = label
        end
        if self._name_color ~= color then
            self._name_color = color
            self.name.TextColor3 = color
        end
    end

    self.dist.Visible = CONFIG.esp.distance
    if self.dist.Visible then
        self.dist.Position = UDim2_fromOffset(cx, pos.Y + size.Y + 2)
        local meters = math.floor(dist_studs * 0.28)
        if self._dist_m ~= meters then
            self._dist_m = meters
            self.dist.Text = string.format("%d m", meters)
        end
        if self._dist_color ~= color then
            self._dist_color = color
            self.dist.TextColor3 = color
        end
    end

    if CONFIG.esp.health and hum then
        local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        self.hp_bg.Visible = true
        self.hp_bg.Position = UDim2_fromOffset(pos.X - 6, pos.Y)
        self.hp_bg.Size = UDim2_fromOffset(3, size.Y)
        local hp_key = math.floor(frac * 100)
        if self._hp_key ~= hp_key then
            self._hp_key = hp_key
            self.hp.Position = UDim2_new(0, 0, 1 - frac, 0)
            self.hp.Size = UDim2_new(1, 0, frac, 0)
            self.hp.BackgroundColor3 = Color3_fromRGB(255, 70, 70):Lerp(Color3_fromRGB(70, 255, 70), frac)
        end
    else
        self.hp_bg.Visible = false
    end
end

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

-- ==== ESP pools (declared before any consumer: offscreen / esp / minimap / unload) ====

local player_esp = {}
local npc_esp = {}
local npc_cache = {}
local corpse_esp = {}
local corpse_cache = {}

-- ==== off-screen indicators (arrows for entities outside viewport) ====

local OFFSCREEN_MARGIN = 50
local offscreen_indicators = {}

local function get_offscreen_indicator(color)
    for _, ind in ipairs(offscreen_indicators) do
        if not ind.in_use and ind.color == color then
            ind.in_use = true
            ind.arrow.Visible = true
            return ind
        end
    end
    local arrow = Instance.new("ImageLabel")
    arrow.BackgroundTransparency = 1
    arrow.Image = "rbxassetid://13177036320"
    arrow.Size = UDim2.fromOffset(28, 28)
    arrow.ZIndex = 5
    arrow.Visible = false
    arrow.Parent = esp_gui
    local ind = { arrow = arrow, color = color, in_use = true }
    offscreen_indicators[#offscreen_indicators + 1] = ind
    return ind
end

local function clear_offscreen_indicators()
    for _, ind in ipairs(offscreen_indicators) do
        ind.in_use = false
        ind.arrow.Visible = false
        ind.arrow.ImageColor3 = Color3.fromRGB(255, 255, 255)
    end
end

local function update_offscreen_indicators(camera)
    clear_offscreen_indicators() -- pool resets every frame — arrows are recreated below
    if not CONFIG.esp.enabled then
        return
    end
    local viewport = camera.ViewportSize
    local center = viewport * 0.5
    local cam_cframe = camera.CFrame
    local cam_pos = cam_cframe.Position
    local cam_look = cam_cframe.LookVector
    local cam_right = cam_cframe.RightVector
    
    local function process_target(world_pos, color, label, dist)
        local sp, on_screen = camera:WorldToViewportPoint(world_pos)
        if on_screen and sp.Z > 0 then return end
        
        local rel = world_pos - cam_pos
        if rel.Magnitude < 1 then return end
        local dir = rel.Unit
        
        local angle = math.atan2(dir:Dot(cam_right), dir:Dot(cam_look)) -- 0 = ahead, ±pi = behind
        local radius = math.min(viewport.X, viewport.Y) * 0.5 - OFFSCREEN_MARGIN
        local screen_x = center.X + math.sin(angle) * radius
        local screen_y = center.Y - math.cos(angle) * radius
        
        screen_x = math.clamp(screen_x, OFFSCREEN_MARGIN, viewport.X - OFFSCREEN_MARGIN)
        screen_y = math.clamp(screen_y, OFFSCREEN_MARGIN, viewport.Y - OFFSCREEN_MARGIN)
        
        local ind = get_offscreen_indicator(color)
        ind.arrow.Position = UDim2.fromOffset(screen_x, screen_y)
        ind.arrow.Rotation = math.deg(angle) + 90
        ind.arrow.ImageColor3 = color
    end
    
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local friendly = is_friendly(plr)
            if not (CONFIG.esp.team_check and friendly) then
                local char, _, root = get_character(plr)
                if char and root then
                    local dist = (root.Position - cam_pos).Magnitude
                    if dist <= CONFIG.esp.max_distance then
                        local color = friendly and CONFIG.esp.team_color or CONFIG.esp.enemy_color
                        process_target(root.Position, color, plr.Name, dist)
                    end
                end
            end
        end
    end
    
    if CONFIG.esp.include_npcs then
        for _, e in ipairs(npc_cache) do
            local root = e.root
            if e.hum.Parent and root and root.Parent then
                local dist = (root.Position - cam_pos).Magnitude
                if dist <= CONFIG.esp.max_distance then
                    process_target(root.Position, CONFIG.esp.npc_color, "NPC", dist)
                end
            end
        end
    end
    
    if CONFIG.esp.include_corpses then
        for _, e in ipairs(corpse_cache) do
            local root = e.root
            if root and root.Parent then
                local dist = (root.Position - cam_pos).Magnitude
                if dist <= CONFIG.esp.max_distance then
                    process_target(root.Position, CONFIG.esp.corpse_color, e.label, dist)
                end
            end
        end
    end
end

-- ==== ESP update ====

local function hide_all_esp()
    for _, esp in pairs(player_esp) do esp:hide() end
    for _, esp in pairs(npc_esp) do esp:hide() end
    for _, esp in pairs(corpse_esp) do esp:hide() end
end

-- ==== entity tracker: incremental, no full-map walks ====
-- old version walked Workspace:GetDescendants() twice every 3 s — on a raid map that
-- allocates a table of tens/hundreds of thousands of instances mid-fight (long stall → crash).
-- now: one background sliced scan at load, then DescendantAdded + a cheap per-4s rebuild
-- over the tracked humanoid set only.

local tracked_hums = {}        -- [Humanoid] = Model — every humanoid ever seen in Workspace
local tracker_stopped = false

local function track_humanoid(hum)
    if tracked_hums[hum] ~= nil then return end
    local model = hum.Parent
    if not model or not model:IsA("Model") then return end
    tracked_hums[hum] = model
end

local function on_workspace_added(d)
    if d:IsA("Humanoid") then
        track_humanoid(d)
    elseif d:IsA("Model") then
        local h = d:FindFirstChildOfClass("Humanoid")
        if h then track_humanoid(h) end
    end
end

local function scan_workspace_sliced()
    local stack = { Workspace }
    local n = 0
    while #stack > 0 and not tracker_stopped do
        local node = stack[#stack]
        stack[#stack] = nil
        local ok, kids = pcall(node.GetChildren, node)
        if ok then
            for i = 1, #kids do
                local k = kids[i]
                if k:IsA("Humanoid") then track_humanoid(k) end
                stack[#stack + 1] = k
            end
        end
        n = n + 1
        if n % 400 == 0 then task.wait() end
    end
end

local CORPSE_LIMIT = 48
local NPC_LIMIT = 256

local function rebuild_entity_caches()
    local player_chars = {}
    for _, p in ipairs(Players:GetPlayers()) do
        local c = p.Character
        if c then player_chars[c] = p end
    end

    local origin
    local lp_char = LP.Character
    if lp_char then
        local lr = lp_char:FindFirstChild("HumanoidRootPart")
        if lr then origin = lr.Position end
    end

    local alive, dead = {}, {}
    for hum, model in pairs(tracked_hums) do
        if not hum.Parent or not model.Parent or not model:IsDescendantOf(Workspace) then
            tracked_hums[hum] = nil
        else
            local root = model_root(model)
            if hum.Health > 0 then
                if not player_chars[model] then
                    alive[#alive + 1] = { model = model, hum = hum, root = root }
                end
            else
                local owner = player_chars[model]
                dead[#dead + 1] = {
                    model = model, hum = hum, root = root,
                    label = owner and (owner.Name .. " (dead)") or "Corpse",
                }
            end
        end
    end

    if origin then
        local sort_by_dist = (function(a, b)
            local da = a.root and a.root.Parent and (a.root.Position - origin).Magnitude or math.huge
            local db = b.root and b.root.Parent and (b.root.Position - origin).Magnitude or math.huge
            return da < db
        end)
        if #alive > NPC_LIMIT then
            table.sort(alive, sort_by_dist)
            for i = NPC_LIMIT + 1, #alive do alive[i] = nil end
        end
        if #dead > CORPSE_LIMIT then
            table.sort(dead, sort_by_dist)
            for i = CORPSE_LIMIT + 1, #dead do dead[i] = nil end
        end
    end

    npc_cache = alive
    corpse_cache = dead
end

local function update_esp(camera)
    OUT_COUNT = 0
    for _, e in pairs(player_esp) do e:hide_parts() end
    for _, e in pairs(npc_esp) do e:hide_parts() end
    for _, e in pairs(corpse_esp) do e:hide_parts() end
    local cam_pos = camera.CFrame.Position
    local current_players = {}

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            current_players[plr] = true
            local esp = player_esp[plr]
            if not esp then
                esp = ESP.new()
                player_esp[plr] = esp
            end

            local char, hum, root = get_character(plr)
            local friendly = is_friendly(plr)
            local dist = root and (root.Position - cam_pos).Magnitude or math.huge
            local drawable = char ~= nil
                and dist <= CONFIG.esp.max_distance
                and not (CONFIG.esp.team_check and friendly and not CONFIG.esp.show_teammates)

            if drawable then
                local color = friendly and CONFIG.esp.team_color or CONFIG.esp.enemy_color
                esp:render(char, hum, plr.Name, color, dist)
            else
                esp:hide()
            end
        end
    end

    for plr, esp in pairs(player_esp) do
        if not current_players[plr] then
            esp:destroy()
            player_esp[plr] = nil
        end
    end

    if not (CONFIG.esp.enabled and CONFIG.esp.include_npcs) then
        for _, esp in pairs(npc_esp) do esp:hide() end
    else
        local active = {}
        for _, e in ipairs(npc_cache) do
            active[e.model] = true
            local esp = npc_esp[e.model]
            if not esp then
                esp = ESP.new()
                npc_esp[e.model] = esp
            end
            local root = e.root
            local dist = root and root.Parent and (root.Position - cam_pos).Magnitude or math.huge
            if e.hum.Parent and e.hum.Health > 0 and dist <= CONFIG.esp.max_distance then
                esp:render(e.model, e.hum, "NPC", CONFIG.esp.npc_color, dist)
            else
                esp:hide()
            end
        end
        for model, esp in pairs(npc_esp) do
            if not active[model] then
                esp:destroy()
                npc_esp[model] = nil
            end
        end
    end

    if not (CONFIG.esp.enabled and CONFIG.esp.include_corpses) then
        for _, esp in pairs(corpse_esp) do esp:hide() end
    else
        local active = {}
        for _, e in ipairs(corpse_cache) do
            active[e.model] = true
            local esp = corpse_esp[e.model]
            if not esp then
                esp = ESP.new()
                corpse_esp[e.model] = esp
            end
            local root = e.root
            local dist = root and root.Parent and (root.Position - cam_pos).Magnitude or math.huge
            if e.hum.Parent and e.hum.Health <= 0 and dist <= CONFIG.esp.max_distance then
                esp:render(e.model, e.hum, e.label, CONFIG.esp.corpse_color, dist)
            else
                esp:hide()
            end
        end
        for model, esp in pairs(corpse_esp) do
            if not active[model] then
                esp:destroy()
                corpse_esp[model] = nil
            end
        end
    end
end

-- ==== Minimap / Radar ====

local minimap_gui = nil
local minimap_container = nil
local minimap_background = nil
local minimap_border = nil
local minimap_center_dot = nil
local minimap_dots = {}
local minimap_labels = {}
local MINIMAP_DOT_POOL = {}

local function create_minimap()
    if minimap_gui then return end
    
    local size = CONFIG.esp.minimap_size
    local pos = CONFIG.esp.minimap_position
    local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
    
    local x, y = 20, 20
    if pos == "topright" then
        x = viewport.X - size - 20
        y = 20
    elseif pos == "bottomleft" then
        x = 20
        y = viewport.Y - size - 20
    elseif pos == "bottomright" then
        x = viewport.X - size - 20
        y = viewport.Y - size - 20
    end
    
    minimap_gui = Instance.new("ScreenGui")
    minimap_gui.Name = "PD_Minimap"
    minimap_gui.ResetOnSpawn = false
    minimap_gui.IgnoreGuiInset = true
    minimap_gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    minimap_gui.DisplayOrder = 997
    minimap_gui.Parent = esp_gui.Parent
    
    minimap_container = Instance.new("Frame")
    minimap_container.Name = "Container"
    minimap_container.Size = UDim2.fromOffset(size, size)
    minimap_container.Position = UDim2.fromOffset(x, y)
    minimap_container.BackgroundTransparency = 1
    minimap_container.ClipsDescendants = true
    minimap_container.Parent = minimap_gui
    
    if CONFIG.esp.minimap_background then
        minimap_background = Instance.new("Frame")
        minimap_background.Name = "Background"
        minimap_background.Size = UDim2.fromScale(1, 1)
        minimap_background.BackgroundColor3 = CONFIG.esp.minimap_bg_color
        minimap_background.BorderSizePixel = 0
        minimap_background.ZIndex = 1
        minimap_background.Parent = minimap_container
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 4)
        corner.Parent = minimap_background
        
        minimap_border = Instance.new("UIStroke")
        minimap_border.Color = CONFIG.esp.minimap_border_color
        minimap_border.Thickness = 1
        minimap_border.Parent = minimap_background
    end
    
    minimap_center_dot = Instance.new("Frame")
    minimap_center_dot.Name = "CenterDot"
    minimap_center_dot.Size = UDim2.fromOffset(6, 6)
    minimap_center_dot.AnchorPoint = Vector2.new(0.5, 0.5)
    minimap_center_dot.Position = UDim2.fromScale(0.5, 0.5)
    minimap_center_dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    minimap_center_dot.BorderSizePixel = 0
    minimap_center_dot.ZIndex = 10
    minimap_center_dot.Parent = minimap_container
    local ccorner = Instance.new("UICorner")
    ccorner.CornerRadius = UDim.new(1, 0)
    ccorner.Parent = minimap_center_dot
    local cstroke = Instance.new("UIStroke")
    cstroke.Color = Color3.fromRGB(0, 0, 0)
    cstroke.Thickness = 1
    cstroke.Parent = minimap_center_dot
    
    local compass = Instance.new("TextLabel")
    compass.Name = "Compass"
    compass.Size = UDim2.fromOffset(size, 20)
    compass.Position = UDim2.fromScale(0, 0)
    compass.BackgroundTransparency = 1
    compass.Text = "N"
    compass.TextColor3 = Color3.fromRGB(200, 200, 200)
    compass.TextSize = 12
    compass.Font = Enum.Font.GothamBold
    compass.ZIndex = 11
    compass.Parent = minimap_container
    
    local legend = Instance.new("TextLabel")
    legend.Name = "Legend"
    legend.Size = UDim2.fromOffset(size - 10, 60)
    legend.Position = UDim2.fromOffset(5, size - 65)
    legend.BackgroundTransparency = 1
    legend.Text = "● Enemy  ● Team  ● NPC  ■ Corpse"
    legend.TextColor3 = Color3.fromRGB(180, 180, 180)
    legend.TextSize = 10
    legend.Font = Enum.Font.Gotham
    legend.TextXAlignment = Enum.TextXAlignment.Left
    legend.TextYAlignment = Enum.TextYAlignment.Top
    legend.ZIndex = 11
    legend.Parent = minimap_container
end

local MINIMAP_FREES = {}       -- [key] = { free dots stack }
local MINIMAP_IN_USE = {}      -- dots acquired this frame

local function dot_key(color, square)
    return string.format("%d_%d_%d_%s",
        math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5),
        square and "s" or "c")
end

local function acquire_dot(color, square)
    local key = dot_key(color, square)
    local stack = MINIMAP_FREES[key]
    local dot
    if stack and #stack > 0 then
        dot = stack[#stack]
        stack[#stack] = nil
        dot.frame.BackgroundColor3 = color
        dot.frame.Visible = true
    else
        local frame = Instance.new("Frame")
        local px = square and 5 or 6
        frame.Size = UDim2.fromOffset(px, px)
        frame.AnchorPoint = Vector2.new(0.5, 0.5)
        frame.BackgroundColor3 = color
        frame.BorderSizePixel = 0
        frame.Visible = true
        frame.ZIndex = 5
        frame.Parent = minimap_container
        if not square then
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = frame
        end
        dot = { frame = frame, key = key, in_use = true, is_square = square }
        MINIMAP_DOT_POOL[#MINIMAP_DOT_POOL + 1] = dot
    end
    dot.in_use = true
    MINIMAP_IN_USE[#MINIMAP_IN_USE + 1] = dot
    return dot
end

local function get_minimap_dot(color) return acquire_dot(color, false) end
local function get_minimap_square(color) return acquire_dot(color, true) end

local function clear_minimap_dots()
    for i = #MINIMAP_IN_USE, 1, -1 do
        local dot = MINIMAP_IN_USE[i]
        dot.in_use = false
        dot.frame.Visible = false
        local stack = MINIMAP_FREES[dot.key]
        if not stack then
            stack = {}
            MINIMAP_FREES[dot.key] = stack
        end
        stack[#stack + 1] = dot
        MINIMAP_IN_USE[i] = nil
    end
end

local function reset_minimap_pool()
    for _, dot in ipairs(MINIMAP_DOT_POOL) do pcall(function() dot.frame:Destroy() end) end
    MINIMAP_DOT_POOL = {}
    MINIMAP_FREES = {}
    MINIMAP_IN_USE = {}
end

local function world_to_minimap(world_pos, cam_pos, cam_look, cam_right, size, range, rotation_enabled)
    local relative = world_pos - cam_pos
    local dist = relative.Magnitude
    if dist > range then return nil end
    
    local scale = size / (range * 2)
    local x, z
    
    if rotation_enabled then
        x = relative:Dot(cam_right) * scale   -- camera basis: right stays right at any yaw
        z = relative:Dot(cam_look) * scale    -- forward stays up
    else
        x = relative.X * scale
        z = -relative.Z * scale               -- north (-Z world) up
    end
    
    local center = size * 0.5
    local screen_x = center + x
    local screen_y = center - z
    
    local margin = 4
    if screen_x < margin or screen_x > size - margin or screen_y < margin or screen_y > size - margin then
        return nil
    end
    
    return Vector2.new(screen_x, screen_y), dist
end

local function update_minimap(camera)
    if not CONFIG.esp.enabled or not CONFIG.esp.minimap_enabled then
        if minimap_gui then minimap_gui.Enabled = false end
        clear_minimap_dots()
        return
    end
    
    if not minimap_gui then
        create_minimap()
    end
    minimap_gui.Enabled = true
    
    local cam_pos = camera.CFrame.Position
    local cam_look = camera.CFrame.LookVector
    local cam_right = camera.CFrame.RightVector
    local size = CONFIG.esp.minimap_size
    local range = CONFIG.esp.minimap_range
    local rotation = CONFIG.esp.minimap_rotation
    
    clear_minimap_dots()
    
    if CONFIG.esp.minimap_show_players then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP then
                local char, _, root = get_character(plr)
                if char and root then
                    local friendly = is_friendly(plr)
                    if friendly and not CONFIG.esp.minimap_show_team then continue end
                    if not friendly and not CONFIG.esp.minimap_show_players then continue end
                    
                    local pos, dist = world_to_minimap(root.Position, cam_pos, cam_look, cam_right, size, range, rotation)
                    if pos then
                        local color = friendly and CONFIG.esp.team_color or CONFIG.esp.enemy_color
                        local dot = get_minimap_dot(color)
                        dot.frame.Position = UDim2.fromOffset(pos.X, pos.Y)
                    end
                end
            end
        end
    end
    
    if CONFIG.esp.minimap_show_npcs then
        for _, e in ipairs(npc_cache) do
            local root = e.root
            if e.hum.Parent and e.hum.Health > 0 and root and root.Parent then
                local pos = world_to_minimap(root.Position, cam_pos, cam_look, cam_right, size, range, rotation)
                if pos then
                    local dot = get_minimap_dot(CONFIG.esp.npc_color)
                    dot.frame.Position = UDim2.fromOffset(pos.X, pos.Y)
                end
            end
        end
    end
    
    if CONFIG.esp.minimap_show_corpses then
        for _, e in ipairs(corpse_cache) do
            local root = e.root
            if root and root.Parent then
                local pos = world_to_minimap(root.Position, cam_pos, cam_look, cam_right, size, range, rotation)
                if pos then
                    local dot = get_minimap_square(CONFIG.esp.corpse_color)
                    dot.frame.Position = UDim2.fromOffset(pos.X, pos.Y)
                end
            end
        end
    end
end

local ui_window = nil            -- custom menu window (.Toggle = visible)
local ui_refs = {}               -- toggle handles so hotkeys keep the menu in sync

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
    local list = {}
    local function consider(model, hum)
        if hum and hum.Health <= 0 then return end
        local part = aim_part(model)
        if not part or not part:IsA("BasePart") then return end
        if (part.Position - cam_pos).Magnitude > CONFIG.aim.max_distance then return end
        local sp, on = camera:WorldToViewportPoint(part.Position)
        if not on or sp.Z <= 0 then return end
        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
        if d <= CONFIG.aim.fov then
            list[#list + 1] = { model = model, hum = hum, part = part, d = d }
        end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and not (CONFIG.aim.team_check and is_friendly(plr)) then
            local char, hum = get_character(plr)
            if char then consider(char, hum) end
        end
    end
    if CONFIG.aim.include_npcs then
        for _, e in ipairs(npc_cache) do
            if e.hum.Parent and e.model.Parent and e.model ~= LP.Character and not in_lobby(e.model) then
                consider(e.model, e.hum)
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
    if ui_window and ui_window.Toggle == true then return end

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
end

local function recoilApply()
    recoilRestore()
    local mod = game:GetService("ReplicatedStorage"):FindFirstChild("RecoilPatterns", true)
    if not mod then
        warn("[DZ] RecoilPatterns not found")
        return
    end
    local ok, data = pcall(require, mod)
    if not ok or type(data) ~= "table" then
        warn("[DZ] RecoilPatterns require failed")
        return
    end
    local okS, count = pcall(recoilScale, data)
    print(okS and string.format("[DZ] recoil: %d values scaled (x%s). Re-equip the gun if nothing changes.", count, tostring(R.Scale))
        or ("[DZ] recoil error: " .. tostring(count)))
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
bind(Workspace.DescendantAdded:Connect(on_workspace_added))

local unloaded = false

local function unload()
    if unloaded then return end
    unloaded = true
    running = false
    tracker_stopped = true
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

    for _, esp in pairs(player_esp) do pcall(function() esp:destroy() end) end
    for _, esp in pairs(npc_esp) do pcall(function() esp:destroy() end) end
    for _, esp in pairs(corpse_esp) do pcall(function() esp:destroy() end) end
    for _, ind in ipairs(offscreen_indicators) do pcall(function() ind.arrow:Destroy() end) end
    if minimap_gui then pcall(function() minimap_gui:Destroy() end) end
    reset_minimap_pool()
    player_esp = {}
    npc_esp = {}
    npc_cache = {}
    corpse_esp = {}
    corpse_cache = {}
    tracked_hums = {}
    offscreen_indicators = {}
    MINIMAP_DOT_POOL = {}
    minimap_gui = nil
    minimap_container = nil
    minimap_background = nil
    minimap_border = nil
    minimap_center_dot = nil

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

-- ==== menu: custom DZ METHODS UI (blue theme, no external libraries) ====

local CFG_FILE = "DZMETHODS_ui.json"

local function build_menu()
    if ui_window then return true end
    local TweenService = game:GetService("TweenService")
    local HttpService = game:GetService("HttpService")

    local C = {
        bg     = Color3.fromRGB(9, 13, 25),
        panel  = Color3.fromRGB(16, 23, 43),
        elem   = Color3.fromRGB(27, 38, 68),
        stroke = Color3.fromRGB(38, 54, 96),
        text   = Color3.fromRGB(230, 237, 252),
        muted  = Color3.fromRGB(125, 140, 176),
    }
    local ACCENTS = {
        Color3.fromRGB(56, 132, 255),
        Color3.fromRGB(80, 190, 255),
        Color3.fromRGB(95, 105, 255),
        Color3.fromRGB(0, 200, 230),
        Color3.fromRGB(150, 210, 255),
        Color3.fromRGB(30, 90, 220),
    }
    local accent = ACCENTS[1]
    local recolor = {}
    local panels = {}
    local uid_n = 0
    local function uid() uid_n = uid_n + 1 return uid_n end

    -- ---- saved settings (executor file api, optional) ----
    local saved = {}
    pcall(function()
        if isfile and readfile and isfile(CFG_FILE) then
            local d = HttpService:JSONDecode(readfile(CFG_FILE))
            if type(d) == "table" then saved = d end
        end
    end)
    if type(saved.keys) ~= "table" then saved.keys = {} end
    local function save_cfg()
        pcall(function()
            if writefile then writefile(CFG_FILE, HttpService:JSONEncode(saved)) end
        end)
    end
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
    ui_window = Window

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
        Position = UDim2.new(0.5, -345, 0.5, -230),
        BackgroundColor3 = C.bg, BorderSizePixel = 0, GroupTransparency = 1, Visible = false,
    }, menu_gui)
    corner(win, 12)
    local winStroke = stroke(win, accent, 1.5, 0.15)
    reg(function() winStroke.Color = accent end)
    local uiScale = mk("UIScale", { Scale = math.clamp(tonumber(saved.scale) or 1, 0.7, 1.3) }, win)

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
                Position = UDim2.fromOffset((i - 1) * 25, 22), Size = UDim2.fromOffset(20, 20),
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
    bind(UserInputService.InputBegan:Connect(function(input)
        if U.binding and input.UserInputType == Enum.UserInputType.Keyboard then
            local b = U.binding
            U.binding = nil
            Window.Binding = false
            Window.Consumed = input
            if input.KeyCode ~= Enum.KeyCode.Escape then pcall(b.cb, input.KeyCode) end
            b.render()
        end
    end))
    bind(UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            if U.drag then pcall(U.drag, input) end
            if U.slide then pcall(U.slide.move, input.Position.X) end
        end
    end))
    bind(UserInputService.InputEnded:Connect(function(input)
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

    local function minimap_rebuild()
        if minimap_gui then pcall(function() minimap_gui:Destroy() end) end
        minimap_gui = nil
        minimap_container = nil
        minimap_background = nil
        minimap_border = nil
        minimap_center_dot = nil
        reset_minimap_pool()
    end

    local SWATCH = {
        Color3.fromRGB(255, 60, 60), Color3.fromRGB(255, 150, 50), Color3.fromRGB(255, 220, 60),
        Color3.fromRGB(80, 220, 120), Color3.fromRGB(60, 220, 255), Color3.fromRGB(70, 130, 255),
        Color3.fromRGB(170, 90, 255), Color3.fromRGB(255, 100, 200), Color3.fromRGB(255, 255, 255),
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
    sTune:AddSlider({ Name = "FOV", Min = 20, Max = 400, Step = 5, Suffix = " px", Default = CONFIG.aim.fov,
        Callback = function(v) CONFIG.aim.fov = v end })
    sTune:AddSlider({ Name = "Prediction", Min = 0, Max = 400, Step = 5, Suffix = " ms", Default = math.floor(CONFIG.aim.lead * 1000 + 0.5),
        Callback = function(v) CONFIG.aim.lead = v / 1000 end })
    sTune:AddSlider({ Name = "Anti-jitter", Min = 5, Max = 40, Step = 1, Default = CONFIG.aim.smooth_aim,
        Callback = function(v) CONFIG.aim.smooth_aim = v end })
    sTune:AddSlider({ Name = "Trace", Min = 0, Max = 100, Step = 5, Suffix = " %", Default = math.floor(CONFIG.aim.trace * 100 + 0.5),
        Callback = function(v) CONFIG.aim.trace = v / 100 end })
    sTune:AddSlider({ Name = "Release speed", Min = 4, Max = 40, Step = 1, Suffix = " px", Default = CONFIG.aim.break_speed,
        Callback = function(v) CONFIG.aim.break_speed = v end })
    sTune:AddSlider({ Name = "Max distance", Min = 50, Max = 1000, Step = 10, Suffix = " studs", Default = CONFIG.aim.max_distance,
        Callback = function(v) CONFIG.aim.max_distance = v end })

    -- ================= VISUAL =================
    local tVis = add_tab("VISUAL")
    local sEsp = new_section(tVis.left, "ESP")
    ui_refs.esp = sEsp:AddToggle({ Name = "Enabled", Default = CONFIG.esp.enabled,
        Callback = function(v)
            CONFIG.esp.enabled = v
            if not v then hide_all_esp() end
        end })
    sEsp:AddToggle({ Name = "Outline", Default = CONFIG.esp.outline, Callback = function(v) CONFIG.esp.outline = v end })
    sEsp:AddToggle({ Name = "Box", Default = CONFIG.esp.box, Callback = function(v) CONFIG.esp.box = v end })
    sEsp:AddToggle({ Name = "Name", Default = CONFIG.esp.name, Callback = function(v) CONFIG.esp.name = v end })
    sEsp:AddToggle({ Name = "Distance", Default = CONFIG.esp.distance, Callback = function(v) CONFIG.esp.distance = v end })
    sEsp:AddToggle({ Name = "Health bar", Default = CONFIG.esp.health, Callback = function(v) CONFIG.esp.health = v end })
    sEsp:AddToggle({ Name = "Ignore teammates", Default = CONFIG.esp.team_check, Callback = function(v) CONFIG.esp.team_check = v end })
    sEsp:AddToggle({ Name = "Show teammates", Default = CONFIG.esp.show_teammates, Callback = function(v) CONFIG.esp.show_teammates = v end })
    sEsp:AddToggle({ Name = "NPC ESP", Default = CONFIG.esp.include_npcs, Callback = function(v) CONFIG.esp.include_npcs = v end })
    sEsp:AddToggle({ Name = "Corpse ESP", Default = CONFIG.esp.include_corpses, Callback = function(v) CONFIG.esp.include_corpses = v end })
    sEsp:AddSlider({ Name = "Max outlines", Min = 5, Max = 30, Step = 1, Default = CONFIG.esp.max_outlines,
        Callback = function(v) CONFIG.esp.max_outlines = v end })
    sEsp:AddSlider({ Name = "Max distance", Min = 50, Max = 1500, Step = 10, Suffix = " studs", Default = CONFIG.esp.max_distance,
        Callback = function(v) CONFIG.esp.max_distance = v end })

    local sCol = new_section(tVis.left, "Colors")
    sCol:AddSwatches({ Name = "Enemy", Colors = SWATCH, Default = CONFIG.esp.enemy_color, Callback = function(c) CONFIG.esp.enemy_color = c end })
    sCol:AddSwatches({ Name = "Team", Colors = SWATCH, Default = CONFIG.esp.team_color, Callback = function(c) CONFIG.esp.team_color = c end })
    sCol:AddSwatches({ Name = "NPC", Colors = SWATCH, Default = CONFIG.esp.npc_color, Callback = function(c) CONFIG.esp.npc_color = c end })
    sCol:AddSwatches({ Name = "Corpse", Colors = SWATCH, Default = CONFIG.esp.corpse_color, Callback = function(c) CONFIG.esp.corpse_color = c end })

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

    local sRad = new_section(tVis.right, "Radar")
    sRad:AddToggle({ Name = "Minimap", Default = CONFIG.esp.minimap_enabled,
        Callback = function(v) CONFIG.esp.minimap_enabled = v minimap_rebuild() end })
    sRad:AddDropdown({ Name = "Position", Values = { "topright", "topleft", "bottomright", "bottomleft" }, Default = CONFIG.esp.minimap_position,
        Callback = function(v) CONFIG.esp.minimap_position = v minimap_rebuild() end })
    sRad:AddSlider({ Name = "Size", Min = 100, Max = 400, Step = 10, Suffix = " px", Default = CONFIG.esp.minimap_size,
        Callback = function(v) CONFIG.esp.minimap_size = v end, Commit = minimap_rebuild })
    sRad:AddSlider({ Name = "Range", Min = 200, Max = 3000, Step = 50, Suffix = " studs", Default = CONFIG.esp.minimap_range,
        Callback = function(v) CONFIG.esp.minimap_range = v end })
    sRad:AddToggle({ Name = "Show players", Default = CONFIG.esp.minimap_show_players, Callback = function(v) CONFIG.esp.minimap_show_players = v end })
    sRad:AddToggle({ Name = "Show team", Default = CONFIG.esp.minimap_show_team, Callback = function(v) CONFIG.esp.minimap_show_team = v end })
    sRad:AddToggle({ Name = "Show NPCs", Default = CONFIG.esp.minimap_show_npcs, Callback = function(v) CONFIG.esp.minimap_show_npcs = v end })
    sRad:AddToggle({ Name = "Show corpses", Default = CONFIG.esp.minimap_show_corpses, Callback = function(v) CONFIG.esp.minimap_show_corpses = v end })
    sRad:AddToggle({ Name = "Rotate with camera", Default = CONFIG.esp.minimap_rotation, Callback = function(v) CONFIG.esp.minimap_rotation = v end })
    sRad:AddToggle({ Name = "Background", Default = CONFIG.esp.minimap_background,
        Callback = function(v)
            CONFIG.esp.minimap_background = v
            if minimap_background then minimap_background.Visible = v end
            if minimap_border then minimap_border.Visible = v end
        end })

    -- ================= MISC =================
    local tMisc = add_tab("MISC")
    local sGen = new_section(tMisc.left, "General")
    sGen:AddLabel("Settings are saved to DZMETHODS_ui.json (if your executor supports writefile).")
    sGen:AddButton({ Name = "Unload script", Risky = true, Callback = unload })

    local sKeys = new_section(tMisc.right, "Keybinds")
    sKeys:AddLabel("Click a key button, then press the key you want. Esc = cancel.")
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
    bind_key("Unload", "unload", function() return CONFIG.unload_key end, function(k) CONFIG.unload_key = k end)

    -- ================= THEME =================
    local tTheme = add_tab("THEME")
    local sAcc = new_section(tTheme.left, "Accent (blue)")
    sAcc:AddSwatches({ Name = "Accent color", Colors = ACCENTS, Default = ACCENTS[tonumber(saved.accent) or 1],
        Callback = function(c, i)
            set_accent(c)
            saved.accent = i
            save_cfg()
        end })
    sAcc:AddSlider({ Name = "UI scale", Min = 70, Max = 130, Step = 5, Suffix = " %", Default = math.floor((tonumber(saved.scale) or 1) * 100 + 0.5),
        Callback = function(v) uiScale.Scale = v / 100 end,
        Commit = function() saved.scale = uiScale.Scale save_cfg() end })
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

    -- finish
    apply_panels()
    if bg_text ~= "" then set_bg(bg_text) end
    local ia = tonumber(saved.accent)
    if ia and ACCENTS[ia] then set_accent(ACCENTS[ia]) end
    select_tab(tabs[1])
    Window:SetVisible(true)
    return true
end

do
    local ok, err = pcall(build_menu)
    if ok then
        print("[DZ] DZ METHODS menu ready · window:", tostring(ui_window ~= nil))
    else
        print("[DZ] menu build failed:", err)
    end
end

-- ==== loops ====

task.spawn(scan_workspace_sliced)
task.spawn(function()
    while running do
        pcall(rebuild_entity_caches)
        sleep_running(1.5)
    end
end)

task.spawn(function()
    while running do
        pcall(resolve_team)
        sleep_running((TEAM.squad or TEAM.faction) and 15 or 4)
    end
end)

local VIS_INTERVAL = 1 / 30
local vis_last = 0

bind(RunService.RenderStepped:Connect(function()
    if not running then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end

    local menu_open = ui_window ~= nil and ui_window.Toggle == true
    if menu_open then
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        UserInputService.MouseIconEnabled = true
    end

    -- visual layer (ESP/offscreen/minimap) runs at 30 Hz max; aim below stays per-frame
    local now = os.clock()
    if now - vis_last >= VIS_INTERVAL then
        vis_last = now
        if CONFIG.esp.enabled then
            pcall(update_esp, camera)
            pcall(update_offscreen_indicators, camera)
            pcall(update_minimap, camera)
        else
            hide_all_esp()
            clear_offscreen_indicators()
            if minimap_gui then minimap_gui.Enabled = false end
            clear_minimap_dots()
        end
    end

    local viewport = camera.ViewportSize
    fov_circle.Visible = CONFIG.aim.enabled and CONFIG.aim.show_fov
    if fov_circle.Visible then
        fov_circle.Position = UDim2.fromOffset(viewport.X * 0.5, viewport.Y * 0.5)
        fov_circle.Size = UDim2.fromOffset(CONFIG.aim.fov * 2, CONFIG.aim.fov * 2)
        fov_stroke.Color = CONFIG.aim.fov_color
    end

    if minimap_container and minimap_gui and minimap_gui.Enabled then
        local pos = CONFIG.esp.minimap_position
        local size = CONFIG.esp.minimap_size
        local x, y = 20, 20
        if pos == "topright" then
            x = viewport.X - size - 20
            y = 20
        elseif pos == "bottomleft" then
            x = 20
            y = viewport.Y - size - 20
        elseif pos == "bottomright" then
            x = viewport.X - size - 20
            y = viewport.Y - size - 20
        end
        minimap_container.Position = UDim2.fromOffset(x, y)
    end

end))

bind(Players.PlayerRemoving:Connect(function(plr)
    local esp = player_esp[plr]
    if esp then
        esp:destroy()
        player_esp[plr] = nil
    end
    if npc_esp[plr] then
        npc_esp[plr]:destroy()
        npc_esp[plr] = nil
    end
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
    esp = player_esp,
    npc_esp = npc_esp,
    corpse_esp = corpse_esp,
    team = TEAM,
    resolve_team = resolve_team,
    dump_team = dump_team,
    toggle_menu = function()
        if ui_window then ui_window:SetVisible(not ui_window.Toggle) end
    end,
}

print("[DZ] DZ METHODS loaded - Insert = hide/show menu (change in MISC > Keybinds)")
pcall(resolve_team)
