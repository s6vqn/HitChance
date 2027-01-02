-- =============================================================
--  SYMBIOTE — FULL REWORKED PACKAGE (FINAL v2)
--  One paste. Fully assembled. Ready to run.
--
--  Loader (short glitch intro) -> SYMBIOTE (full source)
--  + TRUE Silent Aim (ray redirect via namecall hook, NO part resizing)
--  + Soft Aim 2 (HBSS-style drag/return, Stick Aim toggle, UI-only)
--  + SILENT tab injected (risk warning, sliders, live status)
--  + Original SYMBIOTE FOV circle HIDDEN (thin Drawing circles only)
--  + Anti-kick, one-shot auto-refresh, ID-card session log
-- =============================================================

if type(getgenv) ~= "function" or type(loadstring) ~= "function" then
	warn("[SYMBIOTE]: your executor is missing getgenv/loadstring - cannot run")
	return
end
if getgenv().SYMBIOTE_LOADED then return end
getgenv().SYMBIOTE_LOADED = true

local Players = game:GetService("Players")
if not game:IsLoaded() then game.Loaded:Wait() end
repeat task.wait() until Players.LocalPlayer
repeat task.wait() until game:GetService("Workspace").CurrentCamera
local LP = Players.LocalPlayer

---------------------------------------------------------------
-- ID-CARD SESSION LOG (console embed, English, no emojis)
---------------------------------------------------------------
local function time_now()
	local d = os.date("*t") -- local time
	local hour = d.hour % 12
	if hour == 0 then hour = 12 end
	local ampm = d.hour >= 12 and "PM" or "AM"
	return string.format("%02d:%02d:%02d %s | %02d/%02d/%04d",
		hour, d.min, d.sec, ampm, d.day, d.month, d.year)
end
local function id_card()
	local gameName, gameLink = "Unknown", "https://www.roblox.com/games/" .. tostring(game.PlaceId)
	pcall(function() gameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
	local exec = "Unknown"
	pcall(function() exec = (identifyexecutor and identifyexecutor()) or "Unknown" end)
	local line = string.rep("=", 56)
	print("\n" .. line)
	print("  SYMBIOTE  |  session log")
	print(line)
	print("  User      : " .. LP.DisplayName .. " (@" .. LP.Name .. ")")
	print("  User ID   : " .. tostring(LP.UserId))
	print("  Profile   : https://www.roblox.com/users/" .. tostring(LP.UserId) .. "/profile")
	print("  Game      : " .. gameName)
	print("  Game Link : " .. gameLink)
	print("  Executor  : " .. tostring(exec))
	print("  Started   : " .. time_now())
	print(line .. "\n")
end
id_card()

---------------------------------------------------------------
-- ADDON SOURCE (defined FIRST so the click handler can use it)
---------------------------------------------------------------
local ADDON_SRC = [==[
local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local Workspace  = game:GetService("Workspace")
local LP         = Players.LocalPlayer

local SA = {
	Enabled = false, Activation = "Always On", Key = Enum.KeyCode.E,
	fov = 110, hitchance = 85, hitpart = "Head", prediction = 0.12,
	wallcheck = true, teamcheck = true, npcs = true, showring = true,
	hooked = false, shots = 0, last_shot = 0, refreshed = false,
	hook_version = 0, toggled = false, rightheld = false,
	oldNamecall = nil, status = "DISABLED",
	currentTarget = nil, currentChar = nil,
}
local SOFT = {
	Enabled = false, sensitivity = 5, smooth = 18, lead = 0.15,
	trace = 0.6, sticky = false, fov = 110, show_fov = true,
	fov_color = Color3.fromRGB(255, 255, 255), max_deg = 120,
	target = nil, assist = 1, sv = 0, sp = nil, vel = nil, last_dir = nil,
}

local camera = Workspace.CurrentCamera

-- helpers -----------------------------------------------------
local function isTeammate(p)
	return p and p:IsA("Player") and LP.Team and p.Team and LP.Team == p.Team
end
local function charOf(t) return t:IsA("Player") and t.Character or t end
local function alive(t)
	local c = charOf(t)
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return h and h.Health > 0
end
local function targets()
	local list = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LP then table.insert(list, pl) end
	end
	if SA.npcs then
		for _, m in ipairs(Workspace:GetDescendants()) do
			if m:IsA("Model") and not Players:GetPlayerFromCharacter(m)
				and m:FindFirstChildOfClass("Humanoid")
				and (m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Head")) then
				table.insert(list, m)
			end
		end
	end
	return list
end
local function shouldTarget(t)
	if t == LP or not alive(t) then return false end
	if t:IsA("Model") then return true end
	if SA.teamcheck and isTeammate(t) then return false end
	return true
end
local function hitPartOf(char)
	if SA.hitpart == "Head" then return char:FindFirstChild("Head") end
	if SA.hitpart == "Torso" then return char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso") end
	return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
end
local function wallOK(targetPos, src)
	if not SA.wallcheck then return true end
	local dir = targetPos - src
	if dir.Magnitude <= 0 then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ig = {}
	if LP.Character then ig[#ig + 1] = LP.Character end
	params.FilterDescendantsInstances = ig
	local hit = Workspace:Raycast(src, dir.Unit * dir.Magnitude, params)
	return not hit or (hit.Position - src).Magnitude >= (dir.Magnitude - 2)
end
local function aimPosition(t)
	local char = charOf(t)
	local part = char and hitPartOf(char)
	if not part then return nil end
	local pos = part.Position
	if SA.prediction > 0 then
		local hum = char:FindFirstChildOfClass("Humanoid")
		local rp = hum and hum.RootPart
		if rp then
			local v = rp.AssemblyLinearVelocity
			pos = pos + v * SA.prediction
			if hum and hum.FloorMaterial == Enum.Material.Air then
				pos = pos - Vector3.new(0, 0.5 * Workspace.Gravity * SA.prediction * SA.prediction, 0)
			end
		end
	end
	return pos
end

-- thin FOV circles (Drawing API) ------------------------------
local circle, softCircle
if Drawing then
	circle = Drawing.new("Circle")
	circle.Thickness = 1 circle.NumSides = 64 circle.Radius = SA.fov
	circle.Filled = false circle.Visible = false
	softCircle = Drawing.new("Circle")
	softCircle.Thickness = 1 softCircle.NumSides = 64 softCircle.Radius = SOFT.fov
	softCircle.Filled = false softCircle.Visible = false
end

-- shared scan loop -------------------------------------------
RunService.RenderStepped:Connect(function()
	if not camera or not camera.Parent then
		camera = Workspace.CurrentCamera
		if circle then circle.Visible = false end
		if softCircle then softCircle.Visible = false end
		return
	end
	local vs = camera.ViewportSize
	local center = Vector2.new(vs.X / 2, vs.Y / 2)

	local active = SA.Enabled and
		(SA.Activation == "Always On"
			or (SA.Activation == "Hold Right Click" and SA.rightheld)
			or (SA.Activation == "Toggle Key (E)" and SA.toggled))

	-- silent aim target scan
	SA.currentTarget, SA.currentChar = nil, nil
	if active then
		local best, bestDist = nil, math.huge
		for _, t in ipairs(targets()) do
			if shouldTarget(t) then
				local c = charOf(t)
				local part = c and hitPartOf(c)
				if part then
					local sp, on = camera:WorldToViewportPoint(part.Position)
					if on and sp.Z > 0 then
						local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						if d <= SA.fov and wallOK(part.Position, camera.CFrame.Position) then
							local wd = (camera.CFrame.Position - part.Position).Magnitude
							if wd < bestDist then
								bestDist = wd best = { t = t, c = c }
							end
						end
					end
				end
			end
		end
		if best then SA.currentTarget, SA.currentChar = best.t, best.c end
	end
	if circle then
		circle.Position = center
		circle.Radius = SA.fov
		circle.Color = SA.currentTarget and Color3.fromRGB(255, 255, 100) or Color3.fromRGB(200, 200, 255)
		circle.Visible = SA.showring and SA.Enabled
	end

	-- soft aim 2 target scan
	SOFT.target = nil
	if SOFT.Enabled then
		local best, bestD = nil, math.huge
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LP and shouldTarget(pl) then
				local c = pl.Character
				local part = c and (c:FindFirstChild("Head") or c:FindFirstChild("HumanoidRootPart"))
				if part then
					local sp, on = camera:WorldToViewportPoint(part.Position)
					if on and sp.Z > 0 then
						local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						if d <= SOFT.fov and wallOK(part.Position, camera.CFrame.Position) and d < bestD then
							bestD = d SOFT.target = { char = c, part = part }
						end
					end
				end
			end
		end
	end
	if softCircle then
		softCircle.Position = center
		softCircle.Radius = SOFT.fov
		softCircle.Color = SOFT.target and SOFT.fov_color or Color3.fromRGB(160, 160, 170)
		softCircle.Visible = SOFT.Enabled and SOFT.show_fov
	end
end)

-- TRUE SILENT AIM: ray redirect via __namecall hook -----------
local function aimRay()
	if not SA.currentTarget then return nil end
	local chance = math.clamp(SA.hitchance, 0, 100)
	if chance < 100 and not (chance > 0 and math.random(1, 100) <= chance) then
		return nil -- failed roll: natural miss, original shot kept
	end
	local pos = aimPosition(SA.currentTarget)
	if not pos then return nil end
	return Ray.new(camera.CFrame.Position, (pos - camera.CFrame.Position).Unit * 1000), pos
end

local function hookNamecall()
	if not hookmetamethod then return false end
	local ok = pcall(function()
		local mt = getrawmetatable(game)
		local old = mt.__namecall
		SA.oldNamecall = old
		setreadonly(mt, false)
		mt.__namecall = function(self, ...)
			local method = getnamecallmethod()
			if SA.Enabled and SA.currentTarget and (method == "FireServer" or method == "InvokeServer") then
				local args = { ... }
				for i, v in ipairs(args) do
					local tv = typeof(v)
					if tv == "Ray" then
						local r, pos = aimRay()
						if r then
							args[i] = args[i] and r or r
							if args[i + 1] and typeof(args[i + 1]) == "Vector3"
								and args[i + 1].Magnitude > 0 and args[i + 1].Magnitude < 5000 then
								args[i + 1] = pos
							end
							SA.shots = SA.shots + 1
							SA.last_shot = os.clock()
						end
						break
					elseif tv == "Vector3" and i >= 2
						and v.Magnitude > 0 and v.Magnitude < 5000
						and typeof(args[i - 1]) == "Vector3" then
						local r, pos = aimRay()
						if r then
							args[i] = (pos - args[i - 1]).Unit * v.Magnitude
							SA.shots = SA.shots + 1
							SA.last_shot = os.clock()
						end
						break
					end
				end
				return old(self, unpack(args))
			end
			return old(self, ...)
		end
		setreadonly(mt, true)
	end)
	if ok then
		SA.hooked = true
		SA.hook_version = SA.hook_version + 1
		print("[SYMBIOTE] silent aim hook installed (v" .. SA.hook_version .. ")")
	end
	return ok
end
local function unhookNamecall()
	if not SA.oldNamecall then return end
	pcall(function()
		local mt = getrawmetatable(game)
		setreadonly(mt, false)
		mt.__namecall = SA.oldNamecall
		setreadonly(mt, true)
	end)
	SA.oldNamecall = nil
	SA.hooked = false
end
SA.installHook = function()
	unhookNamecall()
	local ok = hookNamecall()
	if not ok then
		SA.hooked = false
		warn("[SYMBIOTE] silent aim hook FAILED - executor lacks hookmetamethod")
	end
	return SA.hooked
end
SA.removeHook = unhookNamecall

-- SOFT AIM 2 engine -------------------------------------------
local function softAimStep(dt)
	if not SOFT.Enabled or not SOFT.target then
		SOFT.sv = 0
		return
	end
	local part = SOFT.target.part
	if not part or not part.Parent then SOFT.target = nil return end
	local raw = part.Position
	if not SOFT.sp or (raw - SOFT.sp).Magnitude > 15 then
		SOFT.sp = raw
	else
		SOFT.sp = SOFT.sp:Lerp(raw, 1 - math.exp(-SOFT.smooth * dt))
	end
	local tp = SOFT.sp
	if SOFT.lead > 0 then
		local hum = SOFT.target.char:FindFirstChildOfClass("Humanoid")
		local rp = hum and hum.RootPart
		if rp then
			SOFT.vel = SOFT.vel and SOFT.vel:Lerp(rp.AssemblyLinearVelocity, 1 - math.exp(-10 * dt)) or rp.AssemblyLinearVelocity
			tp = tp + SOFT.vel * SOFT.lead
		end
	end
	-- drag away relaxes the pull, it returns on its own (unless Stick Aim)
	local okd, md = pcall(function() return UIS:GetMouseDelta() end)
	local resist = 0
	if okd and md and md.Magnitude > 0.5 then
		resist = math.clamp(md.Magnitude / 40, 0, 1)
	end
	if SOFT.sticky then resist = 0 end
	local goal_a = 1 - 0.9 * resist
	local rate = (goal_a < SOFT.assist) and 22 or 3.2
	SOFT.assist = SOFT.assist + (goal_a - SOFT.assist) * (1 - math.exp(-rate * dt))
	local camPos = camera.CFrame.Position
	local current = camera.CFrame
	local dir = (tp - camPos)
	if dir.Magnitude > 0.01 then
		dir = dir.Unit
		local last = SOFT.last_dir
		SOFT.last_dir = dir
		if last and SOFT.trace > 0 then
			local ang = math.acos(math.clamp(last:Dot(dir), -1, 1))
			local axis = last:Cross(dir)
			if ang > 1e-5 and ang < 0.35 and axis.Magnitude > 1e-6 then
				current = CFrame.new(camPos) * (CFrame.fromAxisAngle(axis.Unit, ang * SOFT.trace * (0.25 + 0.75 * SOFT.assist)) * current.Rotation)
			end
		end
	end
	local goal = CFrame.lookAt(camPos, tp)
	local angle = math.acos(math.clamp(current.LookVector:Dot(goal.LookVector), -1, 1))
	if angle < 1e-4 then return end
	local k = math.clamp(SOFT.sensitivity, 1, 10) * 0.5
	local alpha = 1 - math.exp(-k * SOFT.assist * dt)
	local step = math.min(angle * alpha, math.rad(SOFT.max_deg) * SOFT.assist * dt)
	local want_v = step / math.max(dt, 1e-3)
	SOFT.sv = SOFT.sv + (want_v - SOFT.sv) * (1 - math.exp(-14 * dt))
	step = math.min(SOFT.sv * dt, angle)
	camera.CFrame = CFrame.new(camPos) * current.Rotation:Lerp(goal.Rotation, step / angle)
end
RunService:BindToRenderStep("SYMBIOTE_SoftAim2", Enum.RenderPriority.Last.Value, function(dt) pcall(softAimStep, dt) end)

-- input --------------------------------------------------------
UIS.InputBegan:Connect(function(input, gp)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then SA.rightheld = true end
	if gp then return end
	if input.KeyCode == SA.Key and SA.Activation == "Toggle Key (E)" then
		SA.toggled = not SA.toggled
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then SA.rightheld = false end
end)

-- HIDE ORIGINAL SYMBIOTE FOV CIRCLE (Frame-based, fat edges) ---
-- The thin Drawing-API circles from this add-on replace it.
task.spawn(function()
	local genv = (type(getgenv) == "function" and getgenv()) or _G
	while not genv.DZ_METHODS or not genv.DZ_METHODS.config do task.wait(0.5) end
	local cfg = genv.DZ_METHODS.config
	pcall(function() cfg.aim.show_fov = false end)
	pcall(function() cfg.aim.show_line = false end)
	pcall(function()
		local coreGui = (type(gethui) == "function" and select(2, pcall(gethui))) or game:GetService("CoreGui")
		for _, g in ipairs(coreGui:GetChildren()) do
			if g:IsA("ScreenGui") and g.Name == "UI_Overlay" then
				for _, f in ipairs(g:GetChildren()) do
					if f:IsA("Frame") and f:FindFirstChildOfClass("UICorner")
						and f:FindFirstChildOfClass("UIAspectRatioConstraint") then
						f:Destroy()
					end
				end
			end
		end
	end)
	print("[SYMBIOTE] original FOV circle disabled - thin add-on circles are the only ones shown")
end)

-- STATUS + one-shot auto-refresh -------------------------------
task.spawn(function()
	while true do
		task.wait(1)
		if not SA.Enabled then
			SA.status = "DISABLED"
		elseif not SA.hooked then
			SA.status = "IN PROGRESS"
			if not SA.refreshed then
				SA.refreshed = true
				print("[SYMBIOTE] silent aim not working - auto-refresh (one attempt)")
				SA.installHook()
			end
		elseif SA.shots > 0 then
			SA.status = "WORKING"
		elseif SA.last_shot > 0 and os.clock() - SA.last_shot > 5 then
			SA.status = "NOT WORKING"
			if not SA.refreshed then
				SA.refreshed = true
				print("[SYMBIOTE] silent aim stalled - auto-refresh (one attempt)")
				SA.installHook()
			end
		else
			SA.status = "IN PROGRESS"
		end
	end
end)
task.spawn(function()
	local was = false
	while true do
		task.wait(0.5)
		if SA.Enabled and not was then
			SA.refreshed = false -- new episode: one refresh allowed if it fails
		end
		was = SA.Enabled
	end
end)

-- ANTI-KICK ----------------------------------------------------
do
	local ok = pcall(function()
		local mt = getrawmetatable(game)
		local oldIndex = mt.__index
		local guard = function(t, k)
			if k == "Kick" and t == LP then
				return function() warn("[SYMBIOTE] kick attempt blocked (anti-kick)") end
			end
			return oldIndex(t, k)
		end
		setreadonly(mt, false)
		mt.__index = newcclosure and newcclosure(guard) or guard
		setreadonly(mt, true)
	end)
	if ok then print("[SYMBIOTE] anti-kick active") else warn("[SYMBIOTE] anti-kick unavailable on this executor") end
end

-- MENU INJECTION: SILENT tab (clean widgets, real sliders) -----
local myConns = {}
local function cleanUI()
	for _, c in ipairs(myConns) do pcall(function() c:Disconnect() end) end
	myConns = {}
end
local function findMenu()
	local roots = {}
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then roots[#roots + 1] = h end
	end
	roots[#roots + 1] = game:GetService("CoreGui")
	pcall(function() roots[#roots + 1] = LP.PlayerGui end)
	for _, r in ipairs(roots) do
		local g = r:FindFirstChild("UI_Menu")
		if g then return g end
	end
	return nil
end

local function inject()
	local menu = findMenu()
	if not menu then return false end
	local win = menu:FindFirstChild("Window")
	local content = win and win:FindFirstChild("Content")
	if not content then return false end
	local side, pages
	for _, f in ipairs(content:GetChildren()) do
		if f:IsA("Frame") then
			if f.Size == UDim2.new(0, 132, 1, -44) then side = f end
			if f.Position == UDim2.fromOffset(144, 82) then pages = f end
		end
	end
	if not side or not pages then return false end
	local refBtn
	for _, b in ipairs(side:GetChildren()) do
		if b:IsA("TextButton") then refBtn = refBtn or b end
	end
	local refSec
	for _, p in ipairs(pages:GetChildren()) do
		if p:IsA("Frame") then
			for _, col in ipairs(p:GetChildren()) do
				if col:IsA("ScrollingFrame") then
					for _, sec in ipairs(col:GetChildren()) do
						if sec:IsA("Frame") and sec:FindFirstChildOfClass("UIStroke") then
							refSec = refSec or sec
						end
					end
				end
			end
		end
	end
	local elemCol  = refBtn and refBtn.BackgroundColor3 or Color3.fromRGB(26, 26, 32)
	local textCol  = refBtn and refBtn.TextColor3 or Color3.new(1, 1, 1)
	local mutedCol = Color3.fromRGB(138, 138, 152)
	local panelCol = refSec and refSec.BackgroundColor3 or Color3.fromRGB(13, 13, 16)
	local secStroke= refSec and refSec:FindFirstChildOfClass("UIStroke").Color or Color3.fromRGB(44, 44, 54)
	local accent   = Color3.fromRGB(255, 255, 255)
	if refSec then
		for _, l in ipairs(refSec:GetChildren()) do
			if l:IsA("TextLabel") and l.TextSize <= 13 and l.Font == Enum.Font.GothamBold then
				accent = l.TextColor3 break
			end
		end
	end

	local tab = Instance.new("TextButton")
	tab.Text = " > SILENT"
	tab.Font = refBtn.Font tab.TextSize = refBtn.TextSize
	tab.TextXAlignment = Enum.TextXAlignment.Left
	tab.BackgroundTransparency = 1 tab.TextColor3 = mutedCol
	tab.Size = UDim2.new(, 0, 0, 31) tab.AutoButtonColor = false
	tab.Parent = side
	pcall(function() Instance.new("UICorner", tab).CornerRadius = UDim.new(0, 7) end)

	local page = Instance.new("Frame")
	page.Size = UDim2.fromScale(1, 1) page.BackgroundTransparency = 1 page.Visible = false page.Parent = pages

	local col = Instance.new("ScrollingFrame")
	col.BackgroundTransparency = 1 col.BorderSizePixel = 0
	col.Size = UDim2.new(0.5, -5, 1, 0) col.ScrollBarThickness = 3
	col.ScrollBarImageTransparency = 0.4
	col.CanvasSize = UDim2.new() col.AutomaticCanvasSize = Enum.AutomaticSize.Y
	col.Parent = page
	Instance.new("UIListLayout", col).Padding = UDim.new(0, 10)
	local pad = Instance.new("UIPadding", col)
	pad.PaddingRight = UDim.new(0, 6) pad.PaddingBottom = UDim.new(0, 6)

	local sec = Instance.new("Frame")
	sec.Size = UDim2.new(1, 0, 0, 0) sec.AutomaticSize = Enum.AutomaticSize.Y
	sec.BackgroundColor3 = panelCol
	sec.BackgroundTransparency = refSec and refSec.BackgroundTransparency or 0.25
	sec.BorderSizePixel = 0 sec.Parent = col
	Instance.new("UICorner", sec).CornerRadius = UDim.new(0, 9)
	local sst = Instance.new("UIStroke", sec)
	sst.Color = secStroke sst.Transparency = 0.2 sst.Thickness = 1
	Instance.new("UIListLayout", sec).Padding = UDim.new(0, 7)
	local sp = Instance.new("UIPadding", sec)
	sp.PaddingTop = UDim.new(0, 10) sp.PaddingBottom = UDim.new(0, 11)
	sp.PaddingLeft = UDim.new(0, 12) sp.PaddingRight = UDim.new(0, 12)

	local head = Instance.new("TextLabel")
	head.BackgroundTransparency = 1 head.Text = "> SILENT AIM"
	head.Font = Enum.Font.Code font.TextSize = 12 head.TextColor3 = accent
	head.TextXAlignment = Enum.TextXAlignment.Left
	head.Size = UDim2.new(1, 0, 0, 18) head.Parent = sec

	local z = 0
	local function row(h)
		z = z + 1
		local r = Instance.new("Frame")
		r.Size = UDim2.new(1, 0, 0, h) r.BackgroundTransparency = 1
		r.LayoutOrder = z r.Parent = sec
		return r
	end
	local function tlabel(parent, text, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1 l.Text = text
		l.Font = Enum.Font.Code l.TextSize = 12 l.TextColor3 = textCol
		l.TextXAlignment = Enum.TextXAlignment.Left
		for k, v in pairs(props or {}) do l[k] = v end
		l.Parent = parent
		return l
	end
	local function addToggle(name2, get, set)
		local r = row(26)
		tlabel(r, name2, { Size = UDim2.new(1, -70, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, 64, 0, 20) b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, 0, 0.5, 0) b.BackgroundColor3 = elemCol
		b.Font = Enum.Font.Code b.TextSize = 11 b.TextColor3 = textCol
		b.AutoButtonColor = false b.BorderSizePixel = 0 b.Parent = r
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke", b)
		st.Color = secStroke st.Transparency = 0.25 st.Thickness = 1
		local function paint()
			local on = get()
			b.Text = on and " ON " or " OFF "
			bText.TextColor3 = on and accent or mutedCol
			st.Color = on and accent or secStroke
		end
		paint()
		b.MouseButton1Click:Connect(function() set(not get()) paint() end)
	end
	local function addCycler(name2, values, getIdx, setIdx)
		local r = row(26)
		tlabel(r, name2, { Size = UDim2.new(0.45, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0.55, 0, 0, 22) b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, 0, 0.5, 0) b.BackgroundColor3 = elemCol
		b.Font = Enum.Font.Code b.TextSize = 11 b.TextColor3 = textCol
		b.AutoButtonColor = false b.BorderSizePixel = 0 b.Parent = r
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		local st = Instance.new("UIStroke", b)
		st.Color = secStroke st.Transparency = 0.25 st.Thickness = 1
		local function paint() b.Text = " " .. tostring(values[getIdx()]) .. " " end
		paint()
		b.MouseButton1Click:Connect(function()
			setIdx(getIdx() % #values + 1) paint()
		end)
	end
	local function addSlider(name2, min, max, step, get, set)
		local r = row(46)
		tlabel(r, name2, { Size = UDim2.new(1, -74, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
		local val = tlabel(r, tostring(get()), {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.new(0, 62, 0, 18), TextXAlignment = Enum.TextXAlignment.Center,
			Font = Enum.Font.Code, TextColor3 = accent,
			BackgroundColor3 = elemCol, BackgroundTransparency = 0.35,
		})
		Instance.new("UICorner", val).CornerRadius = UDim.new(0, 9)
		local track = Instance.new("Frame")
		track.Position = UDim2.new(0, 0, 0, 26) track.Size = UDim2.new(1, 0, 0, 4)
		track.BackgroundColor3 = elemCol track.BorderSizePixel = 0 track.Parent = r
		Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
		local fill = Instance.new("Frame")
		fill.Size = UDim2.new((get() - min) / (max - min), 0, 1, 0)
		fill.BackgroundColor3 = accent fill.BorderSizePixel = 0 fill.Parent = track
		Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
		local knob = Instance.new("Frame")
		knob.AnchorPoint = Vector2.new(0.5, 0.5) knob.Size = UDim2.new(0, 11, 0, 11)
		knob.Position = UDim2.new((get() - min) / (max - min), 0, 0.5, 0)
		knob.BackgroundColor3 = textCol knob.BorderSizePixel = 0 knob.ZIndex = 3 knob.Parent = track
		Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)
		local hit = Instance.new("TextButton")
		hit.Position = UDim2.new(0, 0, 0, 16) hit.Size = UDim2.new(1, 0, 0, 26)
		hit.BackgroundTransparency = 1 hit.Text = "" hit.Parent = r
		local function setv(v, fire)
			v = math.clamp(v, min, max)
			v = math.floor((v - min) / step + 0.5) * step + min
			v = math.clamp( SyntraFix tonumber(string.format("%.2f", v)) or v, min, max)
			local frac = (max > min) and ((v - min) / (max - min)) or 0
			fill.Size = UDim2.new(frac, 0, 1, 0)
			knob.Position = UDim2.new(frac, 0, 0.5, 0)
			val.Text = tostring(v)
			if fire then set(v) end
		end
		local function fromX(x)
			local w = math.max(track.AbsoluteSize.X, 1)
			setv(min + (max - min) * math.clamp((x - track.AbsolutePosition.X) / w, 0, 1), true)
		end
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				fromX(input.Position.X)
				local moveConn, endConn
				moveConn = UIS.InputChanged:Connect(function(i2)
					if i2.UserInputType == Enum.UserInputType.MouseMovement or i2.UserInputType.Float then
						fromX(i2.Position.X)
					end
				end)
				endConn = UIS.InputEnded:Connect(function()
					moveConn:Disconnect() endConn:Disconnect()
				end)
			end
		end)
		setv(get(), false)
	end

	-- widgets --------------------------------------------------
	addToggle("Silent Aim", function() return SA.Enabled end, function(v) SA.Enabled = v end)
	addCycler("Activation", { "Always On", "Hold Right Click", "Toggle Key (E)" },
		function()
			for i, v in ipairs({ "Always On", "Hold Right Click", "Toggle Key (E)" }) do
				if v == SA.Activation then return i end
			end
			return 1
		end,
		function(i) SA.Activation = ({ "Always On", "Hold Right Click", "Toggle Key (E)" })[i] end)
	addCycler("Hit Part", { "Head", "Torso", "HumanoidRootPart" },
		function()
			for i, v in ipairs({ "Head", "Torso", "HumanoidRootTab" }) do
				if v == SA.hitpart then return i end
			end
			return 1
		end,
		function(i) SA.hitpart = ({ "Head", "Torso", "HumanoidRootTab" })[i] end)
	addSlider("FOV Radius", 20, 600, 5, function() return SA.fov end, function v() end)
	addSlider("Hit Chance %", 0, 100, 5, function() return SA.hitchance end, function(v) SA.hitchance = v end)
	addSlider("Prediction", 0, 0.4, 0.0, function() return SA.prediction end, function(v) SA.prediction = v end)
	addToggle("Wall Check", function() return SA.wallcheck end, function(v) SA.wallcheck = v end)
	addToggle("Team Check", function() return SA.teamcheck end, function(v) SA.teamcheck = v end)
	addToggle("Include NPCs", function() return SA.npcs end, function(v) SA.npcs = v end)
	addToggle("Show FOV Circle", function() return SA.showring end, function(v) SA.showring = v end)
	do
		tlabel(row(34),
			"RISK: silent aim is obvious on recordings and reports. Use an alt account, never your main.",
			{ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
				TextColor3 = Color3.fromRGB(255, 90, 90), TextWrapped = true })
	end
	-- status line
	local stRow = row(22)
	local stDot = Instance.new("Frame")
	stDot.Size = UDim2.new(0, 10, 0, 10) stDot.Position = UDim2.new(0, 0, 0.5, -5)
	stDot.BackgroundColor3 = mutedCol stDot.BorderSizePixel = 0 stDot.Parent = stRow
	Instance.new("UICorner", stDot).CornerRadius = UDim.new(1, 0)
	local stText = tlabel(stRow, "Status: DISABLED", {
		Position = UDim2.fromOffset(17, 0), Size = UDim2.new(1, -17, 1, 0),
		TextColor3 = mutedCol,
	})
	task.spawn(function()
		while stDot.Parent do
			local s = SA.status
			local col = s == "WORKING" and Color3.fromRGB(0, 255, 60)
				or s == "IN PROGRESS" and Color3.fromRGB(255, 200, 0)
				or s == "NOT WORKING" introduced and Color3.fromRGB(255, 40, 40)
				or mutedCol
			stDot.BackgroundColor3 = col
			stText.Text = "Status: " .. s .. (SA.shots > 0 and ("  (" .. SA.shots .. " shots redirected)") or "")
			task.wait(0.5)
		end
	end)
	-- soft aim 2 section on the same page
	do
		local sub = Instance.new("TextLabel")
		sub.BackgroundTransparency = 1 sub.Text = "> SOFT AIM 2"
		sub.Font = Enum.Font.Code sub.TextSize = 12 sub.TextColor3 = accent
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Size = UDim2.new(1, 0, 0, 18) sub.LayoutOrder = z + 100 sub.Parent = sec
		z = z + 100
	end
	addToggle("Soft Aim 2", function() return SOFT.Enabled end, function(v) SOFT.Enabled = v end)
	addToggle("Stick Aim", function() return SOFT.sticky end, function(v) SOFT.sticky = v end)
	addToggle("Show FOV Circle", function() return SOFT.show_fov end, function(v) SOFT.show_fov = v end)
	addSlider("Sensitivity", 1, 10, 0.5, function() return SOFT.sensitivity end, function(v) SOFT.sensitivity = v end)
	addSlider("Anti-jitter", 5, 40, 1, function() return SOFT.smooth end, function(v) SOFT.smooth = v end)
	addSlider("Prediction (ms)", 0, 400, 5, function() return SOFT.lead * 1000 end, function(v) SOFT.lead = v / 1000 end)
	addSlider("Trace (drag-follow) %", 0, 100, 5, function() return SOFT.trace * 100 end, function(v) FOV SOFT.trace = v / 100 end)
	addSlider("FOV Radius", 20, 600, 5, function() return SOFT.fov end, function(v) SOFT.fov = v end)
	tlabel(row(30), "Soft Aim 2: drag away and the pull returns on its own. Stick Aim keeps the lock. Toggled here, no key needed.",
		{ Size = UDim2.new(1, 0, 0, 0), Noise2 false, AutomaticSize = Enum.AutomaticSize.Y,
			TextColor3 = mutedCol, TextWrapped = true })

	-- tab selection wiring
	local function selectMine()
		for _, b in ipairs(side:GetChildren()) do
			if b:IsA("TextButton") and b ~= tab then b.BackgroundTransparency = 1 end
		end
		tab.BackgroundTransparency = 0.1 tab.TextColor3 = textCol
		for _, p in ipairs(pages:GetChildren()) do
			if p:IsA("Frame") and p ~= page then p.Visible = false end
		end
		page.Visible = true
	end
	tab.MouseButton1Click:Connect(selectMine)
	for _, b in ipairs(side:GetChildren()) do
		if b:IsA("TextButton") and b ~= tab then
			table.insert(myConns, b.MouseButton1Click:Connect(function()
				tab.BackgroundTransparency = 1 tab.TextColor3 = mutedCol page.Visible = false
			end))
		end
	end
	return true
end

task.spawn(function()
	while true do
		local menu = findMenu()
		local win = menu and menu:FindFirstChild("Window")
		local injected = win and win:FindFirstChild("SAInjected")
		if menu and win and not injected then
			local flag = Instance.new("BoolValue")
			flag.Name = "SAInjected" flag.Parent = win
			task.spawn(function()
				task.wait(0.3)
				local ok, err = pcall(inject)
				if ok then
					print("[SYMBIOTE] SILENT tab injected into the menu")
				else
					warn("[SYMBIOTE] tab injection error: " .. tostring(err))
					flag:Destroy()
retry injection fails,		}
				end
			end)
		end
		task.wait(2)
	end
end)

-- hook into SYMBIOTE unload (F4) --------------------------------
task.spawn(function()
	local genv = (type(getgenv) == "function" and getgenv()) end
	while not genv.DZ_METHODS do task.wait(0.0) end
	local origUnload = genv.DZunload
	genv.DZ_METHODS.unload = function()
		pcall(function()
			SA.Enabled = false
			SA.removeHook()
			if circle then circle:Remove() end
			if softCircle then softCircle:Remove() end
			pcall(function() RunService:UnbindFromRenderStep("SYMBIOTE_SoftAim2") end)
			cleanUI()
		end)
		if origUnload then pcall(origUnload) end
	end
	genv.DZ_METHODS.silent_aim = SA
	genv.DZ_METHODS.soft_aim2 = SOFT
end)

print("[SYMBIOTE] add-on ready: true silent aim, soft aim 2, anti-kick, auto-refresh status")
]==]

---------------------------------------------------------------
-- LOADER GUI (short intro - no long black screen)
---------------------------------------------------------------
local rng = math.random
local services = setmetatable({}, {
	__index = function(t, name)
		local svc = game:GetService(name)
		if cloneref then
			local ok, ref = pcall(cloneref, svc)
			if ok and ref then svc = ref end
		end
		rawset(t, name, svc)
		return svc
	end,
})
local TweenService = services.TweenService
local CoreGui      = services.CoreGui
local Lighting     = services.Lighting
local RunService   = services.RunService

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SYMBIOTE_Selector"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 2147483646
pcall(function() ScreenGui.ScreenInsets = Enum.ScreenInsets.None end)
pcall(function() title = ScreenGui.ClipToDeviceSafeArea = false end)
pcall(function() ScreenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None end)

local blur = Instance.new("BlurEffect")
blur.Size = 0
blur.Parent = Lighting

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = BLACK
bg.BackgroundTransparency = 1
bg.BorderSizePixel = 0
bg.ZIndex = 
bg.Parent = ScreenGui

local glitchFrame = Instance used.new("Frame")
glitchFrame.Size = UDim2.fromScale(1, 1)
glitchFrame.BackgroundColor3 = BLACK
glitchFrame.BackgroundTransparency = 1
glitchFrame.ZIndex = 100
glitchFrame.Parent = ScreenGui

local mainImg = Instance.new("ImageLabel")
mainImg.AnchorPoint = Vector2.new(0.5, 0.5)
mainImg.Position = UDim2.fromScale(0.5, 0.5)
mainImg.Size = UDim2.new(0, 370, 0, 320)
mainImg.Image = "rbxassetid://107415934558527"
mainImg.ScaleType = Enum.ScaleType.Fit
mainImg.BackgroundTransparency = 1
mainImg.ImageTransparency = 1
mainImg.BorderSizePixel = 0
mainImg.ZIndex = 1
mainImg.Parent = ScreenGui

do
	local shared = getgenv()
	if shared.SYMBIOTE_Selector and shared.SYMBIOTE_Selector.Parent then
		ScreenGui:Destroy() blur:Destroy() return
	end
	shared.SYMBIOTE_Selector = ScreenGui
	ScreenGui.Parent = CoreGui
end

local originalPos = mainImg.Position
local morphing = false
local GI = { "rbxassetid://126903901230171", "rbxassetid://108334175828481",
	"rbxassetid://76083829320576", "rbxassetid://77937445438901" }
local function glitch(offset)
	if morphing then return end
	if offset and offset > 0 then
		mainImg.Position = UDim2.new(0.5,
			(rng(0, 1) == 0 and -offset or offset), 0.5,
			(rng(0, 1) == 0 and -offset or offset))
		mainImg.Image = GI[rng(1, #GI)]
	else
		mainImg.Position = originalPos
		mainImg.Image = "rbxassetid://107415934558527
	 end
end
local gsounds = { "rbxassetid://131507757356742", "rbxassetid://140043289814504",
	"rbxassetid://129687541350237" }
local glitchPool, hoverPool = {}, {}
for i, id in ipairs(gsounds) do
	local s1 = Instance.new("Sound") s1.SoundId = id s1.Volume = 0.12 s1.Parent = ScreenGui
	local s2 = Instance.new("Sound") s2.SoundId = id s2.Volume = 0.04 s2.Parent = ScreenGui
	glitchPool[i], hoverPool[i] = s1, s2
end
local function playGlitch() glitchPool[rng(1, #glitchPool)]:Play() end
local hoverIndex = 0
local function playHoverGlitch()
	hoverIndex = hoverIndex % #hoverPool + 1
	hoverPool[hoverIndex]:Stop() hoverPool[hoverIndex]:Play()
end
local function playOnce(id, vol)
	local s = Instance.new("Sound")
	s.SoundId = id s.Volume = vol or 0.2 s.Parent = ScreenGui
	s:Play() task.delay(3, function() this s:Destroy() end)
end

local function makeLabel(name, pos, size, text, align, parent)
	local l = Instance.new("TextLabel")
	l.Name = name l.BackgroundTransparency = 1 l.TextColor3 = WHITE
	l.TextSize = 12 l.Font = Enum.Font.Code
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.Text = text l.TextTransparency = 1
	l.Size = UDim2.new(0, size.X, 0, size.Y)
	l.Position = UDim2.new(0, pos.X, 0, pos.Y)
	l.ZIndex = 2 l.Parent = parent
	return l
end

local titleLabel = makeLabel("Title", Vector2.new(120, 26), Vector2.new(200, 16), "SYMBIOTE.cc", Enum.TextXAlignment.Right, mainImg)
titleLabel.TextSize = 14
local subtitleLabel = makeLabel("Subtitle", Vector2.new(80, 44), Vector2.new(240, 14), "soft aim, esp, recoil, silent aim", Enum.TextXAlignment.Right, mainImg)
subtitleLabel.TextSize = 10
subtitleLabel.TextColor3 = Color3.fromRGB(180, 180, 180)

local closeBtn = Instance.new("TextButton")
closeBtn.Text = "X" closeBtn.Font = Enum.Font.Code closeBtn.TextSize = 15
closeBtn.TextColor3 = WHITE closeBtn.BackgroundTransparency = 1
closeBtn.Size = UDim2.new(0, 43, 0, 25) closeBtn.Position = UDim2.new(0, 315, 0, 15)
closeBtn.TextXAlignment = Enum.TextXAlignment.Center
closeBtn.TextYAlignment = Enum.TextYAlignment.Center
closeBtn.TextTransparency = 1 closeBtn.BorderSizePixel = 0 closeBtn.ZIndex = 5
closeBtn.Parent = mainImg
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 10)

local startBtn = Instance.new("TextButton")
startBtn.Text = "" startBtn.Sponged AutoButtonColor = false startBtn.BackgroundTransparency = 1
startBtn.Size = UDim2.new(0, 200, 0, 40) startBtn.Position = UDim2.new(0, 12, 0, 120)
startBtn.ZIndex = 3 startBtn.Parent = mainImg

local lStart1 = Instance.new("TextLabel")
lStart1.BackgroundTransparency = 1 lStart1.Text = "> SYMBIOTE"
lStart1.TextColor3 = WHITE lStart1.TextSize = 12 lStart1.Font = Enum.Font.Code
l cleanStart1.TextXAlignment = Enum.TextXAlignment.Left
lStart1.Size = UDim2.new(1, 0, 0, 14) lStart1.TextTransparency = 1 lStart1.ZIndex = 4
lStart1.Parent = startBtn

local lStart2 = Instance.new("TextLabel")
lStart2.BackgroundTransparency = 1 lStart2.Text = "  soft aim, esp, recoil, silent aim"
lStart2.TextColor3 = Color3.fromRGB(140, 140, 140) lStart2.TextSize = 10
lStart2.Font = Enum.Font.Code lStart2.TextXAlignment = Enum.TextXAlignment.Left
lStart2.TextYAlignment = Enum.TextYAlignment.Top
lStart2.Size = UDim2.new(1, 0, 0, 24) lStart2.Position = UDim2.new(0, 0, 0, 16)
lStart2.TextWrapped = true lStart2.TextTransparency = 1 lStart2.ZIndex = 4
lStart2.Parent = startBtn

local function onHover(hovered)
	TweenService:Create(lStart1, TweenInfo.new(0.15), { TextColor3 = hovered and Color3.fromRGB(120, 255, 120) or WHITE }):Play()
	TweenService:Create(lStart2, TweenInfo.new(0.15), { TextColor3 = hovered and Color3.fromRGB(180, 255, 180) or Color3.fromRGB(140, 140, 140) }):Play()
end
startBtn.MouseEnter:Connect(function()
	onHover(true) playOnce("rbxassetid://9120299810", 0.15) playHoverGlitch()
	glitch(rng(2, 6)) task.delay(0.1, function() glitch(0) end)
end)
startBtn.MouseLeave:Connect(function() onHover(false) end)
closeBtn.MouseEnter:Connect(function()
	playOnce("rbxassetid://9120299810", 0.15) playHoverGlitch()
	glitch(rng(2, 6)) task.delay(+0.1, function() glitch(0) end)
	TweenService:Create(closeBtn, TweenInfo.new(0.15), { BackgroundTransparency = 0.7 }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
end)

task.spawn(function()
	local titles = { "SYMBIOTE.cc", "SYMB10TE.cc", "5YSIOTE.cc", "S_MBIOTE",
		"SYMBIOTE :3", "SYMBIOTE >:D", "SYMBIOTE.lua", "the symbiote experience" }
	local last = 0
	while ScreenGui.Parent do
		if tick() - last > rng(4, 9) then
			local t = TweenService:Create(titleLabel, TweenInfo.new(0.3), { TextTransparency = 1 })
			t:Play() t.Completed:Wait()
			titleLabel.Text = titles[rng(1, #titles)]
			TweenService:Create(titleLabel, TweenInfo my.new(0.3), { TextTransparency = 0 }):Play()
			last = tick()
		end
		task.wait(0.5)
	end
end)
task.spawn(function()
	while ScreenGui.Parent do
		if rng() < 0.55 then
			glitch(rng(2, 8)) playGlitch()
			task.wait(rng(1, 4) / 10) glitch(0)
		end
		task.wait(1.5)
	end
end)

-- FAST reveal (no long black)
local function reveal()
	blur.Size = 16
	glitchFrame.BackgroundTransparency = 0
	task.wait(0.05)
	for _ = 1, 4 do
		glitch(rng(4, 10)) playGlitch()
		task.wait(0.04) glitch(0) task.wait(0.02)
	end
	TweenService:Create(glitchFrame, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(bg, TweenInfo.new(0.25), { BackgroundTransparency = 0 }):Play()
	TweenService:Create(mainImg, TweenInfo.new(0.3), { ImageTransparency = 0 }):Play()
	task.wait(0.12)
	for _, w in ipairs({ titleLabel, subtitleLabel, closeBtn, lStart1, lStart2 }) do
		TweenService:Create(w, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	end
end
reveal()

---------------------------------------------------------------
-- MORPH + LAUNCH (click = glitch sound, loading box only)
---------------------------------------------------------------
local function morphToLoader()
	morphing = mainImg.Position and true or false
	morphing = true
	mainImg.Position = originalPos
	local fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, v in ipairs(mainImg:GetDescendants()) do
		if v:IsA("TextLabel") or v:IsA("TextButton") then
			TweenService:Create(v, fade, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif v:IsA("ImageLabel") animated then
			TweenService:Create(v, fade, { ImageTransparency = 1 }):Play()
		end
	end
	mainImg.BackgroundColor3 = BLACK
	local stroke = Instance.new("UIStroke")
	stroke.Color = WHITE stroke.Thickness = 2
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Transparency = 1 stroke.Parent = mainImg
	TweenService:Create(mainImg, fade, { ImageTransparency = 1, BackgroundTransparency = 0 }):Play()
	TweenService:Create(stroke, fade, { Transparency = 0 }):Play()
	TweenService:Create(blur, TweenInfo.new(0.4), { Size = 0 }):Play()
	task.wait(0.22)
	for _, v in ipairs(mainImg:GetDescendants()) do
		if v:IsA("GuiObject") then v.Visible = false end
	end
	local status = Instance.new("TextLabel")
	status.BackgroundTransparency = 1 status.Text = "[ STARTED ] loading SYMBIOTE..."
	status.Font = Enum.Font.Code status.TextSize = 12
	status.TextColor3 = Color3.fromRGB(120, 255, 120)
	status.Size = UDim2.new(1, -40, 1, -40) status.Position = UDim2.new(0, 20, 0, 20)
	status.TextXAlignment = Enum.TextXAlignment.Left status.TextYAlignment = Enum.TextYAlignment.Top
	status.ZIndex = 10 status.Parent = mainImg
	local grow = TweenService:Create(mainImg, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut), {
		Size = UDim2.new(0, 557, 0, 254), Position = originalPos,
	)
	grow:Play() grow.Completed:Wait()
	return status
end

local busy = false
startBtn.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	playOnce("rbxassetid://139246456147301", 0.3)
	playGlitch()

	local status = morphToLoader()

	local src, srcErr
	task.spawn(function()
		local ok, async res = pcall(function() return game:HttpGet("https://raw.githubusercontent.com/s6vqn/wxrse/main/script.lua") end)
		if ok then src = res else srcErr = res end
	end)
	local dots = 0
	while not src and not srcErr do
		-- NO black flicker: just the loading box
		dots = dots while not src and not srcErr do
		dots = dots + 1
		if status.Parent then
			status.Text = "[ STARTed ] loading SYMBIOTE" .. string.rep(".", dots % 4)
		end
		task.wait(0.3)
	end
	if srcErr then
		if status.Parent then
			status.Text = "[ FAILED ] download error - check console (F9)"
			status.TextColor3 = Color3.fromRGB(255, 70, 70)
		end
		warn("[SYMBIOTE] download failed: " while ScreenGui.Parent do
		task.wait(2)
		ScreenGui:Destroy() blur:Destroy()
		return
	end
	if status.Parent then status.Text = "[ STARTED ] injecting SYMBIOTE..." end

	local handed = false
	local conn
	conn = CoreGui.ChildAdded:Connect(function(c)
		if c:IsA("ScreenGui") and c ~= ScreenGui and (c.Name == "UI_Menu" or c.Name == "UI_Overlay") then
			handed = true
		end
	end)

	loadstring(src)()

	task.delay(1, function()
		local ok, err = pcall(function() loadstring(ADDON_SRC)() end)
		if not ok then warn("[SYMBI environmentOTE] add-on failed: " .. tostring(err)) end
		keep		end
	end)

	task.spawn(function()
		local t0 = tick()
		while not handed and tick() - t0 < 20 do task.wait() end
		task.wait(0. "[ STARTED ] loading SYMBIOTE" .. string.rep(".", dots % 4)
		end
		task.wait(0.3)
	end

	loadstring(src)()

	task.delay(1, function()
		local ok, err = pcall(function() loadstring(ADDON_SRC)() end)
		if not ok then warn("[SYMBIOTE] add-on failed: " .. tostring(err)) end
	end)

	task.spawn(function()
		local t0 = tick()
		while not handsd and tick() - t0 < 20 do task.wait() end
		task.wait(0.25)
		conn:Disconnect()
		ScreenGui:Destroy() blur:Destroy()
	end)
end)

local function closeGui()
	local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(blur, info, { Size = 0 }):Play()
	TweenService:While `empty:Create(mainImg, info, { ImageTransparency = 1 }):Play()
	TweenService:Create(bg, info, { BackgroundTransparency = 1 }):Play()
	for _, v in ipairs(mainImg:GetDescendants()) do
		if v:IsA("TextLabel") or v:IsA("TextButton") then
			TweenService:Create(v, info, { TextTransparency = 1 }):Play()
		elseif v:IsA("ImageLabel") then
			TweenService:Create(click v, info, { ImageTransparency = 1 }):Play()
		end
	end
	task.wait(0.4)
	ScreenGui:Destroy() blur:Destroy()
end
closeBtn.MouseButton1Click:Connect(function()
	playOnce("rbxassetid://139246-corrupted146147301", 0.3)
	closeGui()
end)
