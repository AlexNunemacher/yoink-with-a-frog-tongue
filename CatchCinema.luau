--[[
	CatchCinema (ReplicatedStorage.CatchCinema, ModuleScript, client only, used by YoinkClient)
	Phase 10: catching something is a big deal.
	  BeginTug(info, target) : black letterbox bars slide in, the camera locks on your frog and what you grabbed,
	                           the HUD hides; the top bar shows your luck ("🍀 Luck x2 🍀") and what it is
	                           ("UNCOMMON · 1 in 7"). info = the Yoink remote's result.
	  Shake()                : a little camera kick on every pull
	  EndTug(won, catch)     : lost -> back to normal. Won:
	      Bug    -> big "+3 👅" pop, back to normal
	      Item   -> big buff banner ("🍀 x2 LUCK · 2:00"), back to normal
	      Critter-> luck dice spin, then an EGG wobbles while its size and "[1 in N]" roll, cracks, and the
	                critter hatches: name, rarity tier, mutation, size, +coins/s. "CLICK TO CONTINUE".
	      Decor  -> same, but a sprout grows into the decor and its buff shows big ("+15% LUCK!")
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

---------------------------------------------------------------- the hatch (critters and decor)
local function hatch(catch)
	busy = true
	hideHud(false)
	luckLabel.Visible, tierLabel.Visible = false, false
	TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 0.45 }):Play()
	stageScale.Scale = screenScale()
	local isDecor = catch.Type == "Decor"
	local mutColor = Config.MutationColor(catch.Mutation)

	-- 1) the luck dice
	local luck = tonumber(catch.Luck) or 1
	local header = pop("🍀 Luck x" .. (if luck == math.floor(luck) then tostring(luck) else string.format("%.1f", luck)) .. " 🍀", 64,
		if luck >= 3 then Color3.fromRGB(255, 210, 60) else LUCK_GREEN, 0.2)
	local sw = sparkles(if luck >= 3 then Color3.fromRGB(255, 210, 60) else LUCK_GREEN)
	local dice = text(stage, 150, nil, { Position = UDim2.fromScale(0.5, 0.52), Text = "🎲", ZIndex = 4 })
	local t0 = os.clock()
	while os.clock() - t0 < 1.3 do
		local p = (os.clock() - t0) / 1.3
		-- the dice bounces and wobbles (no more spinning blur)
		dice.Rotation = math.sin(p * math.pi * 6) * 22 * (1 - p)
		dice.Position = UDim2.fromScale(0.5, 0.52 - math.abs(math.sin(p * math.pi * 3)) * 0.05 * (1 - p))
		task.wait()
	end
	dice.Text = "🎲"
	Sfx.Play("Pop", 0.8, 0.6)
	header:Destroy(); sw:Destroy(); dice:Destroy()

	-- 2) the egg (or sprout) rolls size + odds
	local eggEmoji = if isDecor then "🌱" else "🥚"
	local egg = text(stage, 190, nil, { Position = UDim2.fromScale(0.5, 0.53), Text = eggEmoji, ZIndex = 4 })
	local eggScale = Instance.new("UIScale")
	eggScale.Scale = 0
	eggScale.Parent = egg
	TweenService:Create(eggScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local odds = text(stage, 70, Color3.fromRGB(120, 210, 255), { Position = UDim2.fromScale(0.5, 0.24), Text = "[1 in 1]", ZIndex = 4 })
	local sizeLabel = text(stage, 60, LUCK_GREEN, { Position = UDim2.fromScale(0.5, 0.82), Text = "", ZIndex = 4 })
	local finalOdds = math.max(1, math.floor(tonumber(catch.TotalOneIn) or 1))
	local cycle = {}
	if isDecor then
		for _, r in Config.RARITY_ORDER do table.insert(cycle, r) end
	else
		for _, s in Config.Sizes do table.insert(cycle, s.Name) end
	end
	local finalWord = if isDecor then (catch.Rarity or "Common") else (catch.Size or "Normal")
	local dur = 2.2
	t0 = os.clock()
	local nextTick = 0
	while os.clock() - t0 < dur do
		local p = (os.clock() - t0) / dur
		egg.Rotation = math.sin(os.clock() * (10 + p * 25)) * (6 + p * 16)
		if isDecor then eggScale.Scale = 1 + p * 0.5 end
		-- odds count up (ease out) to the real number
		local shown = math.max(1, math.floor(finalOdds ^ (1 - (1 - p) ^ 2)))
		odds.Text = "[" .. oneInText(shown):gsub("^$", "1 in 1") .. "]"
		-- the size / rarity word flicks by, slowing down
		if os.clock() >= nextTick then
			nextTick = os.clock() + 0.05 + p * p * 0.3
			sizeLabel.Text = string.upper(cycle[math.random(#cycle)])
			Sfx.Play("Pop", 1.2 + p * 0.6, 0.25)
		end
		task.wait()
	end
	odds.Text = "[" .. (if finalOdds > 1 then oneInText(finalOdds) else "1 in 1") .. "]"
	sizeLabel.Text = string.upper(finalWord)
	sizeLabel.TextColor3 = if isDecor then rarityColor(finalWord) else LUCK_GREEN
	task.wait(0.35)

	-- 3) crack!
	for i = 1, 6 do
		egg.Rotation = if i % 2 == 0 then 18 else -18
		task.wait(0.05)
	end
	flash()
	Sfx.Play("Perfect", 1, 0.7)
	egg:Destroy(); odds:Destroy(); sizeLabel:Destroy()

	-- 4) the reveal
	rays(mutColor or rarityColor(catch.Rarity))
	local hero = text(stage, 170, nil, { Position = UDim2.fromScale(0.5, 0.52), Text = catch.Emoji or "🐥", ZIndex = 4 })
	local heroScale = Instance.new("UIScale")
	heroScale.Scale = 0
	heroScale.Parent = hero
	TweenService:Create(heroScale, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Scale = if isDecor then 1 else math.clamp(Config.CritterScale(catch.Size) ^ 0.5, 0.8, 1.5) }):Play()
	if catch.Mutation then
		pop("✨ " .. string.upper(catch.Mutation) .. " ✨", 44, mutColor, 0.14)
	end
	pop(string.upper(catch.Name or "?"), 84, nil, if catch.Mutation then 0.23 else 0.2)
	local tierLine = '<font color="' .. hex(rarityColor(catch.Rarity)) .. '">' .. (catch.Rarity or "Common") .. "</font>"
	if catch.SpeciesOneIn and catch.SpeciesOneIn > 1 then tierLine ..= "  ·  " .. oneInText(catch.SpeciesOneIn) end
	if catch.Mutation and catch.OneIn then tierLine ..= '  ·  <font color="' .. catch.MutationColor .. '">' .. catch.Mutation .. " " .. oneInText(catch.OneIn) .. "</font>" end
	pop(tierLine, 40, nil, if catch.Mutation then 0.31 else 0.29, 0.1)
	if isDecor then
		if catch.Outcome == "dupe" then
			pop("Already have it: +" .. Econ.Short(catch.Value or 0) .. " coins", 52, Color3.fromRGB(255, 222, 60), 0.78, 0.2)
		else
			pop(string.upper(catch.BuffText or "") .. "!", 66, LUCK_GREEN, 0.77, 0.2)
			pop(if catch.Outcome == "stored" then "Saved (your decor spots are full)" else "Placed by your pond!", 30, nil, 0.85, 0.3)
		end
	else
		if catch.Size and catch.Size ~= "Normal" then
			pop(string.upper(catch.Size) .. (if catch.SizeOneIn and catch.SizeOneIn > 3 then "  (" .. oneInText(catch.SizeOneIn) .. ")" else ""), 36, Color3.fromRGB(255, 230, 140), 0.71, 0.15)
		end
		pop(rateText(catch.Rate), 66, LUCK_GREEN, 0.8, 0.2)
		if catch.Perfect then pop("PERFECT YOINK!", 30, Color3.fromRGB(255, 222, 60), 0.37, 0.25) end
	end
	Sfx.Play("Catch")
	waitForClick(8)
	finish()
end

---------------------------------------------------------------- quick wins (bugs, items)
local ITEM_LINES = {
	LuckyClover = "x2 MUTATION LUCK", SpeedyFly = "SUPER SPEED", MagnetMoth = "AUTO-TUGS BUGS",
	StickyHoney = "NEXT CATCH WINS ITSELF",
}
local function quickWin(catch)
	busy = true
	luckLabel.Visible, tierLabel.Visible = false, false
	stageScale.Scale = screenScale()
	if catch.Type == "Bug" then
		-- roll: the bug bobs in a glow while the tongue number spins, slows down and lands
		local gain = math.max(1, math.floor(tonumber(catch.Gain) or 1))
		local glowColor = rarityColor(catch.Rarity)
		local sp = sparkles(glowColor)
		sp.Position = UDim2.fromScale(0.5, 0.36)
		local bug = text(stage, 110, nil, { Position = UDim2.fromScale(0.5, 0.36), Text = catch.Emoji or "🐞", ZIndex = 4 })
		local name = '<font color="' .. hex(glowColor) .. '">' .. string.upper(catch.Rarity or "Common") .. "</font>  " .. string.upper(catch.Name or "Bug")
		if catch.OneIn and catch.OneIn > 1 then name ..= "  ·  " .. oneInText(catch.OneIn) end
		pop(name, 38, nil, 0.5, 0.05)
		local num = text(stage, 104, Color3.fromRGB(255, 120, 170), { Position = UDim2.fromScale(0.5, 0.62), Text = "+1 👅", ZIndex = 4 })
		local numScale = Instance.new("UIScale")
		numScale.Parent = num
		local hi = math.max(gain * 2, 5)
		local t0, dur, nextTick = os.clock(), 1.0, 0
		while os.clock() - t0 < dur do
			local p = (os.clock() - t0) / dur
			bug.Position = UDim2.fromScale(0.5, 0.36 - math.abs(math.sin(p * math.pi * 4)) * 0.025)
			if os.clock() >= nextTick then
				nextTick = os.clock() + 0.04 + p * p * 0.18
				num.Text = "+" .. math.random(1, hi) .. " 👅"
				Sfx.Play("Pop", 1.3 + p * 0.5, 0.2)
			end
			task.wait()
		end
		num.Text = "+" .. gain .. " 👅"
		numScale.Scale = 1.5
		TweenService:Create(numScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		Sfx.Play("Perfect", 1.2, 0.5)
		task.wait(0.9)
	else
		local line = ITEM_LINES[catch.Kind] or ""
		if catch.Seconds and line ~= "" then
			line ..= "  ·  " .. string.format("%d:%02d", catch.Seconds // 60, catch.Seconds % 60)
		end
		if catch.Kind == "CoinBag" then line = (catch.Text or ""):gsub("^💰 ", "") end
		-- roll (session 29): power-ups spin through the possibilities like a slot machine, then land
		do
			local ROLL = { "🍀", "⚡", "🧲", "🍯", "💰", "🦟", "⭐" }
			local sp = sparkles(Color3.fromRGB(255, 230, 120))
			sp.Position = UDim2.fromScale(0.5, 0.4)
			local spin = text(stage, 120, nil, { Position = UDim2.fromScale(0.5, 0.4), Text = ROLL[1], ZIndex = 4 })
			local t0, dur, nextTick, k = os.clock(), 0.9, 0, 1
			while os.clock() - t0 < dur do
				local p = (os.clock() - t0) / dur
				if os.clock() >= nextTick then
					nextTick = os.clock() + 0.04 + p * p * 0.2
					k = k % #ROLL + 1
					spin.Text = ROLL[k]
					Sfx.Play("Pop", 1.2 + p * 0.6, 0.2)
				end
				spin.Position = UDim2.fromScale(0.5, 0.4 - math.abs(math.sin(p * math.pi * 3)) * 0.02)
				task.wait()
			end
			spin:Destroy()
			Sfx.Play("Perfect", 1.1, 0.5)
		end
		pop(catch.Emoji or "⭐", 120, nil, 0.4)
		pop(string.upper(catch.Name or "") .. "!", 72, typeof(catch.Color) == "Color3" and catch.Color or nil, 0.56, 0.05)
		pop(string.upper(line), 46, LUCK_GREEN, 0.66, 0.1)
		task.wait(1.6)
	end
	finish()
end

function CatchCinema.EndTug(won: boolean, catch)
	if not won or type(catch) ~= "table" or catch.Full then
		finish()
		return
	end
	if catch.Type == "Critter" or catch.Type == "Decor" then
		task.spawn(hatch, catch)
	else
		task.spawn(quickWin, catch)
	end
end

-- Studio preview (UIController's Z key used the old reveal)
CatchCinema._hatch = function(catch)
	barsIn()
	task.spawn(hatch, catch)
end

return CatchCinema
