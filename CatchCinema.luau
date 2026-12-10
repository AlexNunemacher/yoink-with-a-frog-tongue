--[[
	CatchCinema (ReplicatedStorage.CatchCinema, ModuleScript, client only, used by YoinkClient)
	Phase 10: catching something is a big deal.
	  BeginTug(info, target) : black letterbox bars slide in, the camera locks on your frog and what you grabbed,
	                           the HUD hides; the top bar shows your luck ("🍀 Luck x2 🍀") and what it is
	                           ("UNCOMMON · 1 in 7"). info = the Yoink remote's result.
	  Shake()                : a little camera kick on every pull
	  EndTug(won, catch)     : lost -> back to normal. Won: EVERY catch (bug, power-up, critter, decor) hatches
	                           from a 3D voxel egg in its colours (EggModels): the camera locks and zooms out, the egg
	                           shakes, flashes and grows once per size tier (rarity for decor, +1 for a mutation), then
	                           poofs into the real 3D model with its name, odds and what it gives. "CLICK TO CONTINUE".
	  Busy() : true while the cinematic owns the screen (YoinkClient doesn't fire then)
	Style from the references (References/Snipe For Animals 22-29): letterbox, chunky white outlined text,
	green luck header with clovers, spinning dice with a swoosh, egg with "[1 in 100]" and the size under it.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))

local CatchCinema = {}

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local OUTLINE = Color3.fromRGB(18, 18, 26)
local LUCK_GREEN = Color3.fromRGB(110, 235, 80)
local BAR = 0.11 -- letterbox bar height (screen share)
local tugOn = false -- a tug is on screen
local busy = false -- a win cinematic owns the screen

---------------------------------------------------------------- building blocks
local gui = Instance.new("ScreenGui")
gui.Name = "CatchCinema"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 40
gui.Enabled = false
gui.Parent = pg

local function frame(parent, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do f[k] = v end
	f.Parent = parent
	return f
end
local function text(parent, size: number, color: Color3?, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = size
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Size = UDim2.fromOffset(900, size * 1.3)
	t.RichText = true
	local s = Instance.new("UIStroke")
	s.Color = OUTLINE
	s.Thickness = math.max(2, size / 11)
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = t
	if size > 100 then -- Roblox caps TextSize at 100: big emoji scale to their box instead
		t.TextScaled = true
		t.Size = UDim2.fromOffset(size * 1.3, size * 1.15)
	end
	for k, v in props or {} do t[k] = v end
	t.Parent = parent
	return t
end

local top = frame(gui, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, -BAR), ZIndex = 5 })
local bottom = frame(gui, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, 1), ZIndex = 5 })
local dim = frame(gui, { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 })
local stage = frame(gui, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
local stageScale = Instance.new("UIScale")
stageScale.Parent = stage

-- tug header (lives in/under the top bar)
local luckLabel = text(gui, 46, LUCK_GREEN, { Position = UDim2.new(0.5, 0, BAR, 34), ZIndex = 6, Visible = false })
local tierLabel = text(gui, 30, nil, { Position = UDim2.new(0.5, 0, BAR, 82), ZIndex = 6, Visible = false })
local continueLabel = text(bottom, 30, Color3.fromRGB(200, 200, 200), { Position = UDim2.fromScale(0.5, 0.5), Text = "CLICK TO CONTINUE", Visible = false, ZIndex = 6 })

local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", c.R * 255, c.G * 255, c.B * 255)
end
local function rarityColor(r: string?): Color3
	return Config.RARITY_COLORS[r or "Common"] or Color3.new(1, 1, 1)
end
local function oneInText(n: number?): string
	if not n or n <= 1 then return "" end
	return "1 in " .. Econ.Short(math.floor(n))
end
local function rateText(rate: number?): string
	rate = tonumber(rate) or 0
	return "+" .. (if rate < 10 then string.format("%.1f", rate) else Econ.Short(rate)) .. " coins/s"
end
local function screenScale(): number
	local v = camera.ViewportSize
	return math.clamp(math.min(v.X / 1280, v.Y / 720), 0.5, 1.2)
end

---------------------------------------------------------------- HUD + camera lock
-- session 30b: while you're locked in (catching, training) EVERYTHING else hides: the HUD buttons, the
-- 🏠 POND button, buff pills, and the big floating labels in the world (FREE! chest, shop names...).
local hidden = {}
local KEEP = { CatchCinema = true, GymTraining = true, Popups = true, Freecam = true, PortalPicker = false }
local function hideHud(keepTug: boolean)
	if #hidden > 0 then
		-- already hidden (training -> a catch): only the tug meter may need to go
		if not keepTug then
			local tm = pg:FindFirstChild("TugMeter")
			if tm and tm.Enabled then tm.Enabled = false; table.insert(hidden, tm) end
		end
		return
	end
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] and not (keepTug and g.Name == "TugMeter") then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	-- the Popups gui keeps its banners; only the POND button goes
	local pop = pg:FindFirstChild("Popups")
	local home = pop and pop:FindFirstChild("TeleportPond")
	if home and home.Visible then home.Visible = false; table.insert(hidden, home) end
	-- floating labels in the world (not the critters/bugs or players)
	local yo = workspace:FindFirstChild("Yoinkables")
	for _, b in workspace:GetDescendants() do
		if b:IsA("BillboardGui") and b.Enabled and not (yo and b:IsDescendantOf(yo)) then
			local model = b:FindFirstAncestorWhichIsA("Model")
			if not (model and game:GetService("Players"):GetPlayerFromCharacter(model)) then
				b.Enabled = false
				table.insert(hidden, b)
			end
		end
	end
	for _, b in pg:GetChildren() do -- billboards some scripts parent to PlayerGui (gate signs)
		if b:IsA("BillboardGui") and b.Enabled then b.Enabled = false; table.insert(hidden, b) end
	end
end
local function showHud()
	for _, g in hidden do
		if g:IsA("GuiObject") then g.Visible = true else g.Enabled = true end
	end
	table.clear(hidden)
end
-- TrainingUI (the Strength Pad) uses the same clean screen
local focusCount = 0
function CatchCinema.Focus(on: boolean)
	if on then
		focusCount += 1
		hideHud(true)
	else
		focusCount = math.max(0, focusCount - 1)
		if focusCount == 0 and not tugOn then showHud() end
	end
end

local camConn, camGoal
local savedFov, savedOffset -- the camera before the lock (offset from the frog), put back after
local targetPos: Vector3? = nil
local shake = 0
local function lockCamera(getTarget)
	if camConn then camConn:Disconnect() end
	savedFov = savedFov or camera.FieldOfView
	local r0 = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if r0 and not savedOffset then savedOffset = CFrame.new(r0.Position):ToObjectSpace(camera.CFrame) end
	camera.CameraType = Enum.CameraType.Scriptable
	TweenService:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { FieldOfView = 55 }):Play()
	camConn = RunService.RenderStepped:Connect(function(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local a = root.Position + Vector3.new(0, 1.5, 0)
		local b = getTarget() or targetPos or (a + root.CFrame.LookVector * 6)
		targetPos = b
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local dir = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
		local side = dir:Cross(Vector3.yAxis)
		local dist = math.min(flat.Magnitude, 40)
		-- level shot from behind the shoulder at the height between you and the target, so flying bugs
		-- above you don't tip the camera down at the ground (or up at the sky)
		local focus = a:Lerp(b, 0.55)
		local eyeY = math.clamp(focus.Y, a.Y, a.Y + 6) + 1.5
		local back = a - dir * (7 + dist * 0.2) + side * (3.5 + dist * 0.12)
		local pos = Vector3.new(back.X, eyeY, back.Z)
		camGoal = CFrame.lookAt(pos, Vector3.new(focus.X, math.clamp(focus.Y, eyeY - 4, eyeY + 4), focus.Z))
		local k = 1 - math.exp(-dt * 7)
		local cf = camera.CFrame:Lerp(camGoal, k)
		if shake > 0 then
			shake = math.max(0, shake - dt * 4)
			cf *= CFrame.Angles((math.random() - 0.5) * shake * 0.05, (math.random() - 0.5) * shake * 0.05, 0)
		end
		camera.CFrame = cf
	end)
end
local function unlockCamera()
	if camConn then camConn:Disconnect(); camConn = nil end
	local r0 = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if r0 and savedOffset and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CFrame = CFrame.new(r0.Position) * savedOffset -- same angle as before the catch
	end
	savedOffset = nil
	camera.CameraType = Enum.CameraType.Custom
	if savedFov then
		TweenService:Create(camera, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { FieldOfView = savedFov }):Play()
		savedFov = nil
	end
	targetPos = nil
end

local function barsIn()
	gui.Enabled = true
	TweenService:Create(top, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, 0) }):Play()
	TweenService:Create(bottom, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, 1 - BAR) }):Play()
end
local function barsOut()
	TweenService:Create(top, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, -BAR) }):Play()
	TweenService:Create(bottom, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, 1) }):Play()
	task.delay(0.32, function()
		if not CatchCinema.Busy() and not tugOn then gui.Enabled = false end
	end)
end

---------------------------------------------------------------- tug
function CatchCinema.Busy(): boolean
	return busy
end

function CatchCinema.BeginTug(info, target: Instance?)
	tugOn = true
	hideHud(true)
	barsIn()
	lockCamera(function()
		if target and target.Parent then return (target :: Model):GetPivot().Position end
		return nil
	end)
	-- luck indicator + rarity tier of what you grabbed
	local luck = tonumber(info.luck) or 1
	luckLabel.Text = "🍀 Luck x" .. (if luck == math.floor(luck) then tostring(luck) else string.format("%.1f", luck)) .. " 🍀"
	luckLabel.TextColor3 = if luck >= 3 then Color3.fromRGB(255, 210, 60) else LUCK_GREEN
	luckLabel.Visible = true
	local tier = info.rarity
	local parts = {}
	table.insert(parts, string.upper(info.name or "?"))
	if tier then table.insert(parts, '<font color="' .. hex(rarityColor(tier)) .. '">' .. string.upper(tier) .. "</font>") end
	if info.oneIn and info.oneIn > 1 then table.insert(parts, oneInText(info.oneIn)) end
	tierLabel.Text = table.concat(parts, "  ·  ")
	tierLabel.Visible = true
	for _, l in { luckLabel, tierLabel } do
		l.TextTransparency = 1
		TweenService:Create(l, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
	end
	-- the luck header pops like the reference
	local sc = luckLabel:FindFirstChild("UIScale") or Instance.new("UIScale")
	sc.Parent = luckLabel
	sc.Scale = 1.6 * screenScale()
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = screenScale() }):Play()
	local sc2 = tierLabel:FindFirstChild("UIScale") or Instance.new("UIScale")
	sc2.Parent = tierLabel
	sc2.Scale = screenScale()
end

function CatchCinema.Shake()
	shake = math.min(shake + 0.5, 1)
end

local function clearStage()
	for _, c in stage:GetChildren() do
		if not c:IsA("UIScale") then c:Destroy() end
	end
end

local function finish()
	busy = false
	tugOn = false
	luckLabel.Visible, tierLabel.Visible, continueLabel.Visible = false, false, false
	TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	clearStage()
	unlockCamera()
	barsOut()
	if focusCount == 0 then showHud() end -- still training? keep the screen clean
end

-- a big label that pops in on the stage
local function pop(str: string, size: number, color: Color3?, y: number, delay: number?)
	local t = text(stage, size, color, { Position = UDim2.fromScale(0.5, y), Text = str, ZIndex = 4 })
	local s = Instance.new("UIScale")
	s.Scale = 0
	s.Parent = t
	task.delay(delay or 0, function()
		TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end)
	return t
end

-- spinning light rays behind the reveal
local function rays(color: Color3)
	local holder = frame(stage, { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(10, 10), ZIndex = 2 })
	for i = 0, 7 do
		local r = frame(holder, { BackgroundColor3 = color, BackgroundTransparency = 0.72, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(46, 900), Rotation = i * 22.5, ZIndex = 2 })
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
		g.Rotation = 90
		g.Parent = r
	end
	task.spawn(function()
		while holder.Parent do
			holder.Rotation += 0.5
			task.wait()
		end
	end)
	return holder
end

-- a soft glow with sparkles circling it (replaced the grey swoosh streaks, which looked like spinning sticks)
local function sparkles(color: Color3)
	local holder = frame(stage, { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(10, 10), ZIndex = 3 })
	local glow = frame(holder, { BackgroundColor3 = color, BackgroundTransparency = 0.55, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(330, 330), ZIndex = 2 })
	local gc = Instance.new("UICorner")
	gc.CornerRadius = UDim.new(1, 0)
	gc.Parent = glow
	local gg = Instance.new("UIGradient")
	gg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.5, 0.75), NumberSequenceKeypoint.new(1, 1) })
	gg.Rotation = 90
	gg.Parent = glow
	local stars = {}
	for i = 1, 8 do
		-- session 35 (Polish Video rule 3, real VFX): a real sparkle sprite (Roblox's particle texture),
		-- not a rotated square
		local sz = if i % 2 == 0 then 40 else 60
		local s = Instance.new("ImageLabel")
		s.BackgroundTransparency = 1
		s.Image = "rbxasset://textures/particles/sparkles_main.dds"
		s.ImageColor3 = if i % 3 == 0 then Color3.fromRGB(255, 230, 120) else Color3.new(1, 1, 1)
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Size = UDim2.fromOffset(sz, sz)
		s.ZIndex = 3
		s.Parent = holder
		table.insert(stars, s)
	end
	local t0 = os.clock()
	task.spawn(function()
		while holder.Parent do
			local t = os.clock() - t0
			local pulse = 1 + math.sin(t * 6) * 0.06
			glow.Size = UDim2.fromOffset(330 * pulse, 330 * pulse)
			for i, s in stars do
				local a = t * 1.6 + i / #stars * math.pi * 2
				local r = 150 + math.sin(t * 3 + i) * 14
				s.Position = UDim2.fromOffset(5 + math.cos(a) * r, 5 + math.sin(a) * r * 0.85)
				s.Rotation = 45 + t * 90
				s.ImageTransparency = (math.sin(t * 8 + i * 1.7) + 1) * 0.25
			end
			task.wait()
		end
	end)
	return holder
end

local function flash()
	local f = frame(gui, { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = 8 })
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	task.delay(0.5, f.Destroy, f)
end

local function waitForClick(seconds: number)
	continueLabel.Visible = true
	local done = false
	local conn = UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Return then
			done = true
		end
	end)
	local t0 = os.clock()
	task.wait(0.4) -- don't skip by accident while still pulling
	while not done and os.clock() - t0 < seconds do task.wait() end
	conn:Disconnect()
end

---------------------------------------------------------------- the egg hatch (everything you catch)
-- session 36 (v156), owner's reference videos (References/2026-12-09 Stud Eggs): every catch hatches from a 3D voxel
-- egg in the colours of what's inside (EggModels). The camera locks and zooms out, "[1 in N]" sits above the egg
-- with light rays behind it; for every size tier the egg shakes, flashes and GROWS while the size word underneath
-- changes (BIG green, LARGE blue, HUGE purple, GIANT red, MASSIVE gold, COLOSSAL/TITANIC rainbow) and the odds climb.
-- A mutation adds one more step in its colour. Then a big shake, a poof of white smoke, and the real 3D model stands
-- where the egg was. Bugs and power-ups have no size, so their egg shakes once and hatches.
local EggModels = require(ReplicatedStorage:WaitForChild("EggModels"))
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 240, 90)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(80, 200, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(170, 110, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 110, 200)),
})
local function two(a, b) return ColorSequence.new(a, b) end
local TIER_LOOK = {
	Tiny = two(Color3.fromRGB(200, 220, 240), Color3.fromRGB(140, 160, 190)),
	Small = two(Color3.fromRGB(220, 235, 255), Color3.fromRGB(150, 180, 220)),
	Big = two(Color3.fromRGB(170, 255, 120), Color3.fromRGB(60, 200, 60)),
	Large = two(Color3.fromRGB(140, 220, 255), Color3.fromRGB(50, 130, 255)),
	Huge = two(Color3.fromRGB(220, 160, 255), Color3.fromRGB(140, 70, 255)),
	Giant = two(Color3.fromRGB(255, 160, 140), Color3.fromRGB(230, 40, 60)),
	Massive = two(Color3.fromRGB(255, 240, 120), Color3.fromRGB(255, 150, 20)),
	Colossal = RAINBOW,
	Titanic = RAINBOW,
}

-- a big outlined word with a gradient (the size word under the egg)
local function gradientWord(str: string, size: number, seq: ColorSequence, y: number)
	local t = text(stage, size, Color3.new(1, 1, 1), { Position = UDim2.fromScale(0.5, y), Text = str, ZIndex = 4 })
	local g = Instance.new("UIGradient")
	g.Color = seq
	g.Rotation = if seq == RAINBOW then 0 else 90
	g.Parent = t
	local s = Instance.new("UIScale")
	s.Scale = 1.8
	s.Parent = t
	TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return t
end

local stageFolder: Folder? = nil
local hiddenChar = {}
local function hideCharacter(on: boolean)
	if on then
		local char = player.Character
		if not char then return end
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				hiddenChar[d] = d.LocalTransparencyModifier
				d.LocalTransparencyModifier = 1
			end
		end
	else
		for d, v in hiddenChar do if d.Parent then d.LocalTransparencyModifier = v end end
		table.clear(hiddenChar)
	end
end

-- light rays in the world behind the egg (3D, so they sit BEHIND it like the reference)
local function worldRays(parent: Instance, center: CFrame, color: Color3, length: number)
	local m = Instance.new("Model")
	m.Name = "Rays"
	for i = 0, 13 do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = if i % 2 == 0 then color else Color3.new(1, 1, 1)
		p.Transparency = if i % 2 == 0 then 0.55 else 0.75
		p.Size = Vector3.new(length * 0.12, length, 0.05)
		p:SetAttribute("A", i / 14 * math.pi * 2)
		p.Parent = m
	end
	m.Parent = parent
	local t0 = os.clock()
	local function place(cf: CFrame, len: number)
		local spin = (os.clock() - t0) * 0.35
		for _, p in m:GetChildren() do
			local a = p:GetAttribute("A") + spin
			p.Size = Vector3.new(len * 0.12, len, 0.05)
			p.CFrame = cf * CFrame.Angles(0, 0, a) * CFrame.new(0, len / 2, 0)
		end
	end
	return m, place
end

local function smokePoof(at: Vector3, size: number)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.new(1, 1, 1))
	pe.LightEmission = 0.3
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size * 1.3) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.7, 1.2)
	pe.Speed = NumberRange.new(size * 2, size * 5)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 4
	pe.RotSpeed = NumberRange.new(-90, 90)
	pe.Rotation = NumberRange.new(0, 360)
	pe.Enabled = false
	pe.Parent = a
	pe:Emit(45)
	local st = Instance.new("ParticleEmitter")
	st.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	st.LightEmission = 1
	st.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.25), NumberSequenceKeypoint.new(1, 0) })
	st.Lifetime = NumberRange.new(0.6, 1)
	st.Speed = NumberRange.new(size * 4, size * 8)
	st.SpreadAngle = Vector2.new(180, 180)
	st.Enabled = false
	st.Parent = a
	st:Emit(30)
	task.delay(2, a.Destroy, a)
end

-- the real 3D model of what you caught
local function buildPrize(catch, cf: CFrame): Model?
	local kind = catch.Kind or catch.Name
	local ok, m = pcall(function()
		if catch.Type == "Critter" then
			return CritterModels.Build(kind, cf, { mutation = catch.Mutation })
		elseif catch.Type == "Decor" then
			return CritterModels.BuildDecor(kind, cf, { mutation = catch.Mutation })
		elseif catch.Type == "Item" then
			return CritterModels.BuildItem(kind, cf, typeof(catch.Color) == "Color3" and catch.Color or nil)
		else
			return require(ReplicatedStorage:WaitForChild("BrickBugs")).BuildModel(kind, cf)
		end
	end)
	if not ok or not m then return nil end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then p.Anchored = true; p.CanCollide = false; p.CanQuery = false end
	end
	return m
end

local ITEM_LINES = {
	LuckyClover = "x2 MUTATION LUCK", SpeedyFly = "SUPER SPEED", MagnetMoth = "AUTO-TUGS BUGS",
	StickyHoney = "NEXT CATCH WINS ITSELF",
}

local function eggTypeOf(catch): string
	return if catch.Type == "Critter" or catch.Type == "Decor" or catch.Type == "Item" then catch.Type else "Bug"
end

local function hatch(catch)
	busy = true
	hideHud(false)
	luckLabel.Visible, tierLabel.Visible = false, false
	stageScale.Scale = screenScale()
	TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
	local typ = eggTypeOf(catch)
	local kind = catch.Kind or catch.Name or "Duckling"
	local isDecor = typ == "Decor"
	local quick = typ == "Bug" or typ == "Item"
	local mutColor = Config.MutationColor(catch.Mutation)

	-- 1) where the egg stands: on the ground in front of you, facing the camera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local look = camera.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local origin = if root then root.Position else camera.CFrame.Position + look * 8
	local spot = origin + look * 9
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- v157: stand on the ground you can SEE. Walkable floors are often an invisible collidable proxy a bit under a
	-- non-collidable visual (owner: "it spawns half in the ground"), so the ray hits every visible part and skips
	-- invisible ones, from just above your head (so a roof doesn't count) down.
	local ignoreList = { player.Character }
	params.RespectCanCollide = false
	local from = Vector3.new(spot.X, origin.Y + 6, spot.Z)
	local hit
	for _ = 1, 12 do
		params.FilterDescendantsInstances = ignoreList
		local r = workspace:Raycast(from, Vector3.new(0, -60, 0), params)
		if not r then break end
		local p = r.Instance
		local see = p == workspace.Terrain or (p.Transparency < 0.9 and p.LocalTransparencyModifier < 0.9)
		local thin = p ~= workspace.Terrain and p.Size.Magnitude < 3 -- grass tufts, pebbles, critter parts
		if see and not thin then hit = r break end
		table.insert(ignoreList, p)
	end
	local ground = if hit then hit.Position else Vector3.new(spot.X, origin.Y - 3, spot.Z)
	local base = CFrame.lookAt(ground, ground - look) -- the egg's front faces you

	stageFolder = Instance.new("Folder")
	stageFolder.Name = "CatchStage"
	stageFolder.Parent = workspace
	local egg = EggModels.Build(typ, kind, base)
	local eggH = EggModels.HEIGHT
	local scale = 0.05
	pcall(function() egg:ScaleTo(scale) end)
	egg.Parent = stageFolder
	hideCharacter(true)

	-- 2) camera: lock and zoom out to frame the egg; it keeps backing off as the egg grows
	local rayColor = if isDecor then rarityColor(catch.Rarity) else Color3.fromRGB(255, 240, 170)
	local rays, placeRays = worldRays(stageFolder, base, rayColor, eggH * 2.4)
	local tilt = 0 -- egg wobble angle (radians)
	local lean = 0 -- v158: the egg tips back a little when it gets licked
	local camDist = eggH * 1.2
	local wantDist = eggH * 2.7
	if camConn then camConn:Disconnect() end
	savedFov = savedFov or camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { FieldOfView = 50 }):Play()
	camConn = RunService.RenderStepped:Connect(function(dt)
		local s = math.max(scale, 0.3)
		-- v157: the egg can grow to 30x; the camera backs off with it (a bit slower, so it still LOOKS bigger each time)
		camDist += (wantDist * s ^ 0.85 - camDist) * (1 - math.exp(-dt * 3.5))
		local focus = ground + Vector3.new(0, eggH * s * 0.55, 0)
		local pos = focus - look * camDist + Vector3.new(0, camDist * 0.38, 0)
		local cf = CFrame.lookAt(pos, focus)
		if shake > 0 then
			shake = math.max(0, shake - dt * 3)
			cf *= CFrame.Angles((math.random() - 0.5) * shake * 0.04, (math.random() - 0.5) * shake * 0.04, 0)
		end
		camera.CFrame = cf
		lean += (0 - lean) * (1 - math.exp(-dt * 7))
		if egg.Parent then egg:PivotTo(base * CFrame.Angles(lean, 0, tilt)) end
		if rays.Parent then placeRays(CFrame.lookAt(focus + look * eggH * s * 1.2, focus + look * eggH * s * 2), eggH * s * 1.15) end
	end)

	-- anything between the camera and the egg (flowers, signs, trees) fades out so the egg is never hidden
	local faded = {}
	task.spawn(function()
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.RespectCanCollide = false
		while stageFolder and stageFolder.Parent do
			local ignore = { stageFolder, player.Character }
			local from = camera.CFrame.Position
			local s = math.max(scale, 0.3)
			for _, h in { 0.25, 0.55, 0.9 } do
				for _, side in { -0.4, 0, 0.4 } do
					local to = ground + Vector3.new(0, eggH * s * h, 0) + camera.CFrame.RightVector * eggH * s * side
					for _ = 1, 6 do
						rp.FilterDescendantsInstances = ignore
						local r = workspace:Raycast(from, to - from, rp)
						if not r then break end
						local p = r.Instance
						if p:IsA("BasePart") and faded[p] == nil and p ~= workspace.Terrain then
							faded[p] = p.LocalTransparencyModifier
							p.LocalTransparencyModifier = 0.85
						end
						table.insert(ignore, p)
					end
				end
			end
			task.wait(0.15)
		end
		for p, v in faded do if p.Parent then p.LocalTransparencyModifier = v end end
	end)

	local function tweenScale(to: number, dur: number)
		local from = scale
		local t0 = os.clock()
		while true do
			local p = math.min(1, (os.clock() - t0) / dur)
			local e = 1 - (1 - p) ^ 3
			-- a little overshoot like a Back ease
			e += math.sin(p * math.pi) * 0.12
			scale = from + (to - from) * e
			pcall(function() egg:ScaleTo(math.max(scale, 0.02)) end)
			if p >= 1 then break end
			task.wait()
		end
		scale = to
		pcall(function() egg:ScaleTo(to) end)
	end
	local function wobble(dur: number, amp: number, speed: number)
		local t0 = os.clock()
		local nextPop = 0
		while os.clock() - t0 < dur do
			local p = (os.clock() - t0) / dur
			tilt = math.sin(os.clock() * speed) * math.rad(amp) * (0.4 + p * 0.6)
			if os.clock() >= nextPop then
				nextPop = os.clock() + 0.12
				Sfx.Play("Pop", 0.9 + p * 0.5, 0.18)
			end
			task.wait()
		end
		tilt = 0
	end
	-- v158: the frog LICKS the egg (owner: "the character licks the egg over and over like a frog as it changes size,
	-- so have the egg be licked, shake then it can size change or open"). A pink tongue shoots from the bottom of the
	-- screen (your mouth), slaps the egg's front, slides up it with a slurp and snaps back; the egg tips back each time.
	local function lick(times: number)
		local PINK = Color3.fromRGB(255, 105, 150)
		local function piece(name, shape)
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = shape
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = PINK
			p.Transparency = 1
			p.Parent = stageFolder
			return p
		end
		local tongue = piece("LickTongue", Enum.PartType.Cylinder)
		local tip = piece("LickTip", Enum.PartType.Ball)
		for k = 1, times do
			if not (stageFolder and stageFolder.Parent) then break end
			Sfx.Play("Thwip", 1.25 + math.random() * 0.3, 0.3)
			local t0, DUR, slurped = os.clock(), 0.32, false
			while true do
				local p = math.min(1, (os.clock() - t0) / DUR)
				local s = math.max(scale, 0.3)
				local cam = camera.CFrame
				local mouth = cam.Position + cam.LookVector * (camDist * 0.25) - cam.UpVector * (camDist * 0.2)
				local out = math.min(1, math.sin(p * math.pi) * 1.2) -- 0 -> out -> back
				-- the tip slides up the egg's front while it's out
				local target = ground + Vector3.new(0, eggH * s * (0.18 + 0.5 * p), 0) - look * (eggH * s * 0.34)
				local tipPos = mouth:Lerp(target, out)
				local len = (tipPos - mouth).Magnitude
				local w = camDist * 0.05
				tongue.Size = Vector3.new(math.max(len, 0.05), w, w)
				-- a cylinder runs along X; turned 90 degrees so X points along the tongue
				tongue.CFrame = CFrame.lookAt((mouth + tipPos) / 2, tipPos) * CFrame.Angles(0, math.rad(90), 0)
				tip.Size = Vector3.one * w * 1.6
				tip.CFrame = CFrame.new(tipPos)
				local vis = if out > 0.04 then 0 else 1
				tongue.Transparency, tip.Transparency = vis, vis
				if p > 0.45 and not slurped then
					slurped = true
					lean = math.rad(9)
					Sfx.Play("Slurp", 1.05 + k * 0.06, 0.35)
				end
				if p >= 1 then break end
				task.wait()
			end
			task.wait(0.05)
		end
		tongue:Destroy()
		tip:Destroy()
	end
	local function burst()
		local f = frame(gui, { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35, Size = UDim2.fromScale(1, 1), ZIndex = 8 })
		TweenService:Create(f, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		task.delay(0.32, f.Destroy, f)
		shake = 1
		smokePoof(ground + Vector3.new(0, eggH * scale * 0.5, 0), 0.6 * scale)
	end

	-- the egg pops in
	Sfx.Play("Pop", 0.7, 0.6)
	tweenScale(1, 0.45)

	-- odds above the egg
	local speciesOdds = math.max(1, math.floor(tonumber(catch.SpeciesOneIn or catch.OneIn) or 1))
	local finalOdds = math.max(speciesOdds, math.floor(tonumber(catch.TotalOneIn) or speciesOdds))
	local odds = text(stage, 74, Color3.new(1, 1, 1), { Position = UDim2.fromScale(0.5, 0.2), Text = "[1 in " .. Econ.Short(speciesOdds) .. "]", ZIndex = 4 })
	local og = Instance.new("UIGradient")
	og.Color = two(Color3.fromRGB(170, 240, 255), Color3.fromRGB(90, 170, 255))
	og.Rotation = 90
	og.Parent = odds
	local function setOdds(n: number)
		odds.Text = "[1 in " .. Econ.Short(math.max(1, math.floor(n))) .. "]"
		local s = odds:FindFirstChild("Pop") or Instance.new("UIScale")
		s.Name = "Pop"
		s.Parent = odds
		s.Scale = 1.35
		TweenService:Create(s, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	task.wait(0.35)

	-- 3) the tiers: shake, flash, grow, new word, odds go up
	local steps = {}
	if typ == "Critter" then
		local idx, normal = 3, 3
		for i, s in Config.Sizes do
			if s.Name == catch.Size then idx = i end
			if s.Name == "Normal" then normal = i end
		end
		if idx > normal then
			for i = normal + 1, idx do
				-- v157: grows up to 30x at the top size (owner: "up to like 30x as big"), same factor every tier
				table.insert(steps, { word = Config.Sizes[i].Name, scale = 30 ^ ((i - normal) / (#Config.Sizes - normal)), odds = speciesOdds * (Config.Sizes[i].OneIn or 1) })
			end
		elseif idx < normal then
			for i = normal - 1, idx, -1 do
				table.insert(steps, { word = Config.Sizes[i].Name, scale = 1 - 0.22 * (normal - i), odds = speciesOdds })
			end
		end
	elseif isDecor then
		local rank = 1
		for i, r in Config.RARITY_ORDER do if r == catch.Rarity then rank = i end end
		for i = 2, rank do
			local r = Config.RARITY_ORDER[i]
			table.insert(steps, { word = r, scale = 1 + 0.5 * (i - 1), odds = speciesOdds, seq = two(rarityColor(r):Lerp(Color3.new(1, 1, 1), 0.4), rarityColor(r)) })
		end
	end
	if catch.Mutation and mutColor then
		local last = steps[#steps]
		table.insert(steps, { word = catch.Mutation, scale = (last and last.scale or 1) * 1.12, odds = finalOdds, mutation = true,
			seq = two(mutColor:Lerp(Color3.new(1, 1, 1), 0.45), mutColor) })
	end
	if #steps > 0 then steps[#steps].odds = finalOdds end

	local word
	for i, st in steps do
		lick(if quick then 1 else 2) -- v158: licked, then shakes, then grows
		wobble(if quick then 0.4 else 0.55 + i * 0.05, 9 + i * 3, 22 + i * 3)
		burst()
		Sfx.Play("Perfect", 0.9 + i * 0.08, 0.45)
		if word then word:Destroy() end
		word = gradientWord(string.upper(st.word), 64, st.seq or TIER_LOOK[st.word] or two(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)), 0.84)
		setOdds(st.odds)
		if st.mutation then
			for _, p in egg:GetDescendants() do
				if p:IsA("BasePart") and p.Name == "V" then p.Color = p.Color:Lerp(mutColor, 0.55) end
			end
		end
		tweenScale(st.scale, 0.3 + math.min(i, 7) * 0.04)
		task.wait(0.3)
	end

	-- 4) hatch: a last round of licks, one big shake, poof, the real model
	lick(if quick then 2 else 3)
	wobble(if quick then 0.45 else 0.8, 16, 34)
	local finalScale = scale
	local center = ground + Vector3.new(0, eggH * finalScale * 0.5, 0)
	burst()
	flash()
	smokePoof(center, 1.4 * finalScale)
	Sfx.Play("Catch")
	if word then word:Destroy() end
	odds:Destroy()
	egg:Destroy()

	local prize = buildPrize(catch, base)
	local spinConn
	if prize then
		-- as tall as the egg was (a bit less), standing on the ground where it stood
		local _, size = prize:GetBoundingBox()
		local goal = eggH * finalScale * (if quick then 0.75 else 0.95)
		local k = goal / math.max(size.X, size.Y, size.Z, 0.1)
		pcall(function() prize:ScaleTo(prize:GetScale() * k) end)
		prize.Parent = stageFolder
		local cf, sz = prize:GetBoundingBox()
		local lift = ground.Y - (cf.Position.Y - sz.Y / 2)
		local pivot0 = prize:GetPivot() + Vector3.new(0, lift, 0)
		prize:PivotTo(pivot0)
		local t0 = os.clock()
		spinConn = RunService.RenderStepped:Connect(function()
			if not prize.Parent then return end
			local t = os.clock() - t0
			prize:PivotTo(CFrame.new(pivot0.Position + Vector3.new(0, math.abs(math.sin(t * 2.2)) * 0.15 * finalScale, 0))
				* pivot0.Rotation * CFrame.Angles(0, math.sin(t * 0.9) * 0.5, 0))
		end)
	end

	-- 5) the labels (name, rarity, odds, what it gives)
	if catch.Mutation then pop("✨ " .. string.upper(catch.Mutation) .. " ✨", 44, mutColor, 0.14) end
	pop(string.upper(catch.Name or "?"), 84, nil, if catch.Mutation then 0.23 else 0.2)
	local tierLine = '<font color="' .. hex(rarityColor(catch.Rarity)) .. '">' .. (catch.Rarity or "Common") .. "</font>"
	if finalOdds > 1 then tierLine ..= "  ·  " .. oneInText(finalOdds) end
	pop(tierLine, 40, nil, if catch.Mutation then 0.31 else 0.29, 0.1)
	if typ == "Bug" then
		pop("+" .. math.max(1, math.floor(tonumber(catch.Gain) or 1)) .. " 👅", 84, Color3.fromRGB(255, 120, 170), 0.8, 0.15)
	elseif typ == "Item" then
		local line = ITEM_LINES[catch.Kind] or ""
		if catch.Seconds and line ~= "" then line ..= "  ·  " .. string.format("%d:%02d", catch.Seconds // 60, catch.Seconds % 60) end
		if catch.Kind == "CoinBag" then line = (catch.Text or ""):gsub("^💰 ", "") end
		pop(string.upper(line), 52, LUCK_GREEN, 0.8, 0.15)
	elseif isDecor then
		if catch.Outcome == "dupe" then
			pop("Already have it: +" .. Econ.Short(catch.Value or 0) .. " coins", 52, Color3.fromRGB(255, 222, 60), 0.78, 0.2)
		else
			pop(string.upper(catch.BuffText or "") .. "!", 66, LUCK_GREEN, 0.77, 0.2)
			pop(if catch.Outcome == "stored" then "Saved (your decor spots are full)" else "Placed by your pond!", 30, nil, 0.85, 0.3)
		end
	else
		if catch.Size and catch.Size ~= "Normal" then
			gradientWord(string.upper(catch.Size), 44, TIER_LOOK[catch.Size] or two(Color3.new(1, 1, 1), Color3.new(1, 1, 1)), 0.71)
		end
		pop(rateText(catch.Rate), 66, LUCK_GREEN, 0.8, 0.2)
		if catch.Perfect then pop("PERFECT YOINK!", 30, Color3.fromRGB(255, 222, 60), 0.37, 0.25) end
	end
	waitForClick(if quick then 2.2 else 8)
	if spinConn then spinConn:Disconnect() end
	if stageFolder then stageFolder:Destroy(); stageFolder = nil end
	hideCharacter(false)
	finish()
end

function CatchCinema.EndTug(won: boolean, catch)
	if not won or type(catch) ~= "table" or catch.Full then
		finish()
		return
	end
	task.spawn(hatch, catch)
end

-- Studio preview (UIController's Z key used the old reveal)
CatchCinema._hatch = function(catch)
	barsIn()
	task.spawn(hatch, catch)
end

return CatchCinema
