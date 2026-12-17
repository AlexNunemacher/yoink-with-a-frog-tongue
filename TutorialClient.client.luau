--[[
	TutorialClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	What guides you through the tutorial (the server decides when a step is done; TutorialService has the step list).
	2026-12-17 remake (owner: "4 word text for everything and directing arrows ... a speech bubble with grandpa toads
	face as he says the things in the tutorial") -> the Onboarding note:
	  - Grandpa Toad's speech bubble at the top: his real face (the Map's GrandpaToad mesh, rendered in a ViewportFrame),
	    the step's line (4 words at most) typed out with a little voice blip, a progress bar and a SKIP button (tap
	    twice). It replaced the big white headline.
	  - world goals: white chevrons float from your frog to the goal + a glowing cyan ring on the floor at it
	  - menu goals (the feature tour): a bouncing pointing hand on the HUD button; opening that menu counts
	    (TutorialTour remote, one step at a time)
	  - every finished step reacts: sound, confetti burst, a little camera shake, the bubble pops
	  - after the tour: chevrons to the Garden gate for a while ("Get 250 for Garden!"), the next goal
	Steps (data.Tutorial = finished steps): 0 Koi, 1 bug (2 = the old "5 bugs", same goal), 3 pond, 4 buy lollipop,
	5 lick, 6 Travel Portal, 7 tour (TutorialProgress = tour steps done), 8 = done.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local camera = workspace.CurrentCamera

local FINAL = 8
local GARDEN_TONGUE = 250
local PINK = Color3.fromRGB(255, 92, 150)
local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

---------------------------------------------------------------- the steps (4 words at most)
local STEP_LINES = {
	[0] = "Catch the Epic Koi!",
	[1] = "Now yoink a bug!",
	[2] = "Now yoink a bug!",
	[3] = "Put Koi in pond!",
	[4] = "Buy a lollipop here!",
	[5] = "Lick to grow tongue!",
	[6] = "Portal shows new islands!",
}
-- the feature tour (step 7): the HUD button to tap and the menu it opens, in TutorialService.TOUR_STEPS order
local TOUR = {
	{ line = "Open your Critters!", gui = "HudRight", button = "Critters", menu = "MenuCritters" },
	{ line = "Collect them all here!", gui = "HudLeft", button = "Frogedex", menu = "MenuFrogedex" },
	{ line = "Free daily rewards here!", gui = "HudLeft", button = "DailyStreak", menu = "MenuDaily" },
	{ line = "Quests give big rewards!", gui = "HudLeft", button = "Quests", menu = "MenuQuests" },
	{ line = "Shop for power-ups!", gui = "HudLeft", button = "Shop", menu = "MenuShop" },
	{ line = "Evolve to grow stronger!", gui = "HudLeft", button = "Evolve", menu = "MenuEvolve" },
}
-- progress bar: the 7 steps a new player sees
local BAR_INDEX = { [0] = 0, [1] = 1, [2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 5, [7] = 6, [8] = 7 }

---------------------------------------------------------------- Grandpa Toad's speech bubble
local FONT = UI.Fonts.Heavy
local INK = Color3.fromRGB(20, 40, 18) -- dark green tint for outlines (never plain black)
local bubbleGui = Instance.new("ScreenGui")
bubbleGui.Name = "TutorialBubble"
bubbleGui.ResetOnSpawn = false
bubbleGui.DisplayOrder = 8
bubbleGui.IgnoreGuiInset = false
bubbleGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
bubbleGui.Parent = pg

local W, H = 470, 112
local holder = Instance.new("Frame")
holder.Name = "Holder"
holder.BackgroundTransparency = 1
holder.AnchorPoint = Vector2.new(0.5, 0)
holder.Position = UDim2.new(0.5, 0, 0, 8)
holder.Size = UDim2.fromOffset(W, H + 70)
holder.Visible = false
holder.Parent = bubbleGui
local scale = Instance.new("UIScale")
scale.Name = "WindowScale"
scale.Parent = holder
local pop = Instance.new("UIScale") -- the bounce when Grandpa speaks (a second UIScale on a child, not the holder)

-- the bubble: white rounded box with a thick dark-green outline and a tail pointing at Grandpa's face
local bubble = Instance.new("Frame")
bubble.Name = "Bubble"
bubble.BackgroundColor3 = Color3.fromRGB(255, 253, 240)
bubble.Position = UDim2.fromOffset(120, 10)
bubble.Size = UDim2.fromOffset(W - 122, H - 20)
bubble.ZIndex = 2
bubble.Parent = holder
pop.Parent = bubble
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 18)
	c.Parent = bubble
	local s = Instance.new("UIStroke")
	s.Color = INK
	s.Thickness = 4
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = bubble
	-- tail: a small rotated square on the left edge, half hidden under the bubble
	local tail = Instance.new("Frame")
	tail.Name = "Tail"
	tail.BackgroundColor3 = bubble.BackgroundColor3
	tail.AnchorPoint = Vector2.new(0.5, 0.5)
	tail.Position = UDim2.fromOffset(120, 10 + (H - 20) / 2 + 6)
	tail.Size = UDim2.fromOffset(22, 22)
	tail.Rotation = 45
	tail.ZIndex = 1
	tail.Parent = holder -- a sibling under the bubble (a child would draw on top of it)
	local ts = s:Clone()
	ts.Parent = tail
end
local lineLabel = Instance.new("TextLabel")
lineLabel.Name = "Texte"
lineLabel.BackgroundTransparency = 1
lineLabel.FontFace = FONT
lineLabel.TextColor3 = Color3.fromRGB(40, 70, 30)
lineLabel.TextScaled = true
lineLabel.TextWrapped = true
lineLabel.Position = UDim2.fromOffset(26, 10)
lineLabel.Size = UDim2.new(1, -40, 1, -32)
lineLabel.TextXAlignment = Enum.TextXAlignment.Left
lineLabel.ZIndex = 3
lineLabel.Text = ""
lineLabel.Parent = bubble
do
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 34
	c.Parent = lineLabel
end
-- progress bar along the bottom of the bubble
local barBack = Instance.new("Frame")
barBack.Name = "Progression"
barBack.BackgroundColor3 = Color3.fromRGB(205, 220, 190)
barBack.BorderSizePixel = 0
barBack.Position = UDim2.new(0, 26, 1, -18)
barBack.Size = UDim2.new(1, -110, 0, 9)
barBack.ZIndex = 3 -- (Global ZIndex: above the bubble)
barBack.Parent = bubble
local barFill = Instance.new("Frame")
barFill.Name = "Remplissage"
barFill.BackgroundColor3 = Color3.fromRGB(110, 215, 70)
barFill.BorderSizePixel = 0
barFill.Size = UDim2.fromScale(0, 1)
barFill.ZIndex = 4
barFill.Parent = barBack
for _, f in { barBack, barFill } do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
end
-- SKIP (purple = skip, StudUI semantics). Tap twice: "SKIP?" -> "SURE?"
local skip = UI.Button(bubble, { Style = "Chunky", Theme = "purple", Size = Vector2.new(74, 34), Text = "SKIP",
	FixedTextSize = 18, Position = UDim2.new(1, -44, 1, -12), ZIndex = 6, Name = "Passer" })
local skipArmed = 0
local function setSkipText(t: string)
	pcall(UI.SetButtonText, skip, t)
end
local function onSkip()
	if os.clock() - skipArmed < 3 then
		remotes:WaitForChild("SetSetting"):FireServer("PasserTuto", true)
		holder.Visible = false
		return
	end
	skipArmed = os.clock()
	setSkipText("SURE?")
	task.delay(3, function() if os.clock() - skipArmed >= 3 then setSkipText("SKIP") end end)
end
skip.Activated:Connect(onSkip)
-- touch: SKIP is ~45 x 20 px at phone scale; an invisible 48 px tap zone over it (UIResponsive, like the menus' X)
local okResp, Responsive = pcall(require, ReplicatedStorage:WaitForChild("UIResponsive"))
if okResp and Responsive and Responsive.MinTap then Responsive.MinTap(skip, onSkip, 48) end

-- Grandpa's face: a round ViewportFrame with his head
local portraitRing = Instance.new("Frame")
portraitRing.Name = "Portrait"
portraitRing.BackgroundColor3 = INK
portraitRing.Size = UDim2.fromOffset(H, H)
portraitRing.Position = UDim2.fromOffset(-6, -2)
portraitRing.ZIndex = 4
portraitRing.Parent = holder
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = portraitRing
end
local vp = Instance.new("ViewportFrame")
vp.Name = "Visage"
vp.AnchorPoint = Vector2.new(0.5, 0.5)
vp.Position = UDim2.fromScale(0.5, 0.5)
vp.Size = UDim2.new(1, -8, 1, -8)
vp.BackgroundColor3 = Color3.fromRGB(150, 225, 120)
vp.Ambient = Color3.fromRGB(170, 170, 170)
vp.LightColor = Color3.fromRGB(255, 248, 230)
vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
vp.ZIndex = 5
vp.Parent = portraitRing
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = vp
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 190, 140))
	g.Rotation = 90
	g.Parent = vp
end
local nameTag = UI.Text(portraitRing, "GRANDPA", { Size = UDim2.fromOffset(110, 26), Position = UDim2.new(0.5, 0, 1, 2),
	TextSize = 18, Stroke = INK, Thickness = 3, ZIndex = 7 })
nameTag.AnchorPoint = Vector2.new(0.5, 0.5)
nameTag.Rotation = -6

local FACE_PARTS = { Head = true, EyeWhite = true, Iris = true, Pupil = true, Shine = true, Lids = true, EyeDomes = true,
	Glasses = true, Lenses = true, Mustache = true, Mouth = true, TopHat = true, HatBand = true, Cheeks = true, Chin = true,
	Warts = true, BowTie = true, Body = true, Spots = true }
local faceCam = Instance.new("Camera")
faceCam.FieldOfView = 38
faceCam.Parent = vp
vp.CurrentCamera = faceCam
local function buildFace(): boolean
	local src = ReplicatedStorage:FindFirstChild("TutorialAssets")
	src = src and src:FindFirstChild("GrandpaToadFace")
	if not src then
		local map = workspace:FindFirstChild("Map")
		local hub = map and map:FindFirstChild("Hub")
		local ph = hub and hub:FindFirstChild("GrandpaToad_Placeholder")
		src = ph and ph:FindFirstChild("GrandpaToad")
	end
	if not src then return false end
	local model = Instance.new("Model")
	local head
	for _, p in src:GetChildren() do
		if p:IsA("BasePart") and FACE_PARTS[p.Name] then
			local c = p:Clone()
			for _, d in c:GetChildren() do
				if not (d:IsA("SpecialMesh") or d:IsA("SurfaceAppearance") or d:IsA("Decal") or d:IsA("Texture")) then d:Destroy() end
			end
			c.Anchored = true
			c.Parent = model
			if p.Name == "Head" then head = c end
		end
	end
	if not head then model:Destroy(); return false end
	model.Parent = vp
	local look = head.Position + Vector3.new(0, 1.3, 0)
	faceCam.CFrame = CFrame.lookAt(look + head.CFrame.LookVector * 14 + Vector3.new(0, 1.2, 0), look)
	return true
end
task.spawn(function()
	for _ = 1, 30 do
		if buildFace() then return end
		task.wait(1)
	end
end)

-- the bubble's place: top centre, under anything of the HUD it would cover (Tongue / Coins on phones, weather)
local function overlapsBelow(): number
	local hx, hw = holder.AbsolutePosition.X, holder.AbsoluteSize.X
	local y = 0
	for _, path in { { "HudStats", "Hud", "Tongue" }, { "HudStats", "Hud", "Coins" }, { "HudEvent", "Evenement" },
		{ "HudLeft", "Panneau" }, { "HudRight", "Panneau" } } do
		local o: Instance? = pg
		for _, n in path do o = o and o:FindFirstChild(n) end
		if o and o:IsA("GuiObject") and o.Visible and o.AbsoluteSize.X > 0 then
			local ox, ow = o.AbsolutePosition.X, o.AbsoluteSize.X
			if ox < hx + hw and ox + ow > hx then y = math.max(y, o.AbsolutePosition.Y + o.AbsoluteSize.Y) end
		end
	end
	return y
end
local function layout()
	local v = camera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 1050, v.Y / 620), 0.52, 1.18)
	holder.Position = UDim2.new(0.5, 0, 0, 8)
	local below = overlapsBelow()
	if below > 0 then
		local top = holder.AbsolutePosition.Y
		if below > top - 4 then holder.Position = UDim2.new(0.5, 0, 0, 8 + (below - top) + 6) end
	end
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
task.spawn(function()
	while true do
		task.wait(1)
		if holder.Visible then layout() end
	end
end)

-- saying a line: pop, then type it out with a little voice blip every other letter
local shownText = ""
local typeToken = 0
local function speak(text: string)
	if text == shownText then return end
	shownText = text
	typeToken += 1
	local my = typeToken
	lineLabel.Text = text
	lineLabel.MaxVisibleGraphemes = 0
	pop.Scale = 0.85
	TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.spawn(function()
		local n = utf8.len(text) or #text
		for i = 1, n do
			if my ~= typeToken then return end
			lineLabel.MaxVisibleGraphemes = i
			if i % 2 == 1 and text:sub(i, i) ~= " " then Sfx.Play("Pop", 0.7 + math.random() * 0.25, 0.18) end
			task.wait(0.03)
		end
		lineLabel.MaxVisibleGraphemes = -1
	end)
end

-- key hints under the bubble (desktop): [E] YOINK  [HOLD] PULL
local hints = Instance.new("Frame")
hints.Name = "Touches"
hints.BackgroundTransparency = 1
hints.AnchorPoint = Vector2.new(0.5, 0)
hints.Position = UDim2.new(0.5, 30, 0, H + 6)
hints.Size = UDim2.fromOffset(330, 44)
hints.Visible = false
hints.Parent = holder
local function keyHint(key: string, words: string, x: number)
	local box = Instance.new("TextLabel")
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.Position = UDim2.fromOffset(x, 0)
	box.Size = UDim2.fromOffset(if #key > 1 then 74 else 44, 44)
	box.FontFace = FONT
	box.TextSize = if #key > 1 then 18 else 26
	box.TextColor3 = INK
	box.Text = key
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = box
	local s = Instance.new("UIStroke")
	s.Color = INK
	s.Thickness = 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = box
	box.Parent = hints
	UI.Text(hints, words, { Size = UDim2.fromOffset(100, 44), Position = UDim2.fromOffset(x + box.Size.X.Offset + 58, 22),
		TextSize = 24, Stroke = INK, Thickness = 3 })
end
keyHint("E", "YOINK", 0)
keyHint("HOLD", "PULL", 170)

-- the pointing hand: its own ScreenGui that copies the target button's ScreenGui insets, so the positions match
local pointerGui = Instance.new("ScreenGui")
pointerGui.Name = "TutorialPointer"
pointerGui.ResetOnSpawn = false
pointerGui.DisplayOrder = 9
pointerGui.Parent = pg
local hand = Instance.new("ImageLabel")
hand.Name = "Main"
hand.BackgroundTransparency = 1
hand.Image = "rbxassetid://104779476695014" -- CheckUIIcons "Golden Cursor 1st Outline", turned to point down
hand.Size = UDim2.fromOffset(84, 84)
hand.AnchorPoint = Vector2.new(0.5, 1)
hand.Rotation = 225
hand.Visible = false
hand.Parent = pointerGui
local function pointAt(btn: GuiObject?)
	if not (btn and btn.Visible and btn.AbsoluteSize.X > 0) then
		hand.Visible = false
		return
	end
	local sg = btn:FindFirstAncestorOfClass("ScreenGui")
	if not (sg and sg.Enabled) then hand.Visible = false; return end
	pointerGui.IgnoreGuiInset = sg.IgnoreGuiInset
	pointerGui.ScreenInsets = sg.ScreenInsets
	local s = math.clamp(math.min(camera.ViewportSize.X / 1050, camera.ViewportSize.Y / 620), 0.6, 1.1)
	hand.Size = UDim2.fromOffset(84 * s, 84 * s)
	hand.Visible = true
	hand.Position = UDim2.fromOffset(btn.AbsolutePosition.X + btn.AbsoluteSize.X / 2,
		btn.AbsolutePosition.Y - 4 - math.abs(math.sin(os.clock() * 4)) * 18 * s)
end

---------------------------------------------------------------- confetti + shake (every step reacts)
local function burst(big: boolean)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local a = Instance.new("Attachment")
	a.Position = Vector3.new(0, 2, 0)
	a.Parent = hrp
	local confettiFx = Instance.new("ParticleEmitter")
	confettiFx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	confettiFx.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PINK), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 63)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(124, 255, 107)), ColorSequenceKeypoint.new(0.75, Color3.fromRGB(90, 200, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 120, 255)),
	})
	confettiFx.LightEmission = 0.6
	confettiFx.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.2) })
	confettiFx.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.1), NumberSequenceKeypoint.new(1, 1) })
	confettiFx.Lifetime = NumberRange.new(1, 1.8)
	confettiFx.Speed = NumberRange.new(18, 30)
	confettiFx.SpreadAngle = Vector2.new(60, 60)
	confettiFx.EmissionDirection = Enum.NormalId.Top
	confettiFx.Acceleration = Vector3.new(0, -30, 0)
	confettiFx.Drag = 1.5
	confettiFx.Rotation = NumberRange.new(0, 360)
	confettiFx.RotSpeed = NumberRange.new(-200, 200)
	confettiFx.Rate = 0
	confettiFx.Parent = a
	local ring = Instance.new("ParticleEmitter")
	ring.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	ring.Color = ColorSequence.new(Color3.fromRGB(255, 240, 150))
	ring.LightEmission = 1
	ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
	ring.Lifetime = NumberRange.new(0.4, 0.7)
	ring.Speed = NumberRange.new(14, 18)
	ring.SpreadAngle = Vector2.new(180, 0)
	ring.EmissionDirection = Enum.NormalId.Front
	ring.Shape = Enum.ParticleEmitterShape.Sphere
	ring.Rate = 0
	ring.Parent = a
	confettiFx:Emit(if big then 90 else 40)
	ring:Emit(if big then 40 else 20)
	game:GetService("Debris"):AddItem(a, 2.5)
end
local function shake(power: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.28 do
			local k = power * (1 - (os.clock() - t0) / 0.28)
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
			RunService.RenderStepped:Wait()
		end
		hum.CameraOffset = Vector3.zero
	end)
end

---------------------------------------------------------------- world guide: chevrons + ring
local chevFolder = Instance.new("Model") -- a Model, so the Highlight outline works
chevFolder.Name = "TutorialChevrons"
chevFolder.Parent = workspace
local chevOutline = Instance.new("Highlight")
chevOutline.FillTransparency = 1
chevOutline.OutlineColor = Color3.fromRGB(20, 45, 80)
chevOutline.OutlineTransparency = 0.15
chevOutline.DepthMode = Enum.HighlightDepthMode.Occluded
chevOutline.Adornee = chevFolder
chevOutline.Parent = chevFolder
local CHEVRONS, GAP = 14, 4
local chevrons = {}
for i = 1, CHEVRONS do
	local m = Instance.new("Model")
	for _, side in { -1, 1 } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(235, 245, 255)
		p.Size = Vector3.new(0.65, 0.22, 2.4)
		p:SetAttribute("Side", side)
		p.Parent = m
	end
	m.Parent = nil
	chevrons[i] = m
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundAt(pos: Vector3): Vector3
	rayParams.FilterDescendantsInstances = { chevFolder, player.Character, workspace:FindFirstChild("Yoinkables") }
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), rayParams)
	return if hit then hit.Position + Vector3.new(0, 0.15, 0) else pos
end
local function hideChevrons()
	for _, m in chevrons do m.Parent = nil end
end
local function drawChevrons(from: Vector3, to: Vector3, now: number)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = flat.Magnitude
	if len < 10 then hideChevrons(); return end
	local dir = flat.Unit
	local offset = (now * 5) % GAP
	for i, m in chevrons do
		local d = 3 + (i - 1) * GAP + offset
		if d > len - 2 then
			m.Parent = nil
		else
			local base = groundAt(from + dir * d) + Vector3.new(0, 1.1 + math.sin(now * 4 - d * 0.5) * 0.18, 0)
			local cf = CFrame.lookAt(base, base + dir)
			for _, p in m:GetChildren() do
				local side = p:GetAttribute("Side")
				local a = math.rad(52)
				p.CFrame = cf * CFrame.new(side * 1.2 * math.sin(a), 0, 1.2 * math.cos(a)) * CFrame.Angles(0, side * a, 0)
				p.Transparency = math.max(math.clamp((d - (len - 8)) / 6, 0, 0.8), math.clamp(1 - (d - 3) / 4, 0, 1) * 0.8)
			end
			m.Parent = chevFolder
		end
	end
end
local CYAN = Color3.fromRGB(70, 230, 255)
local ringModel = Instance.new("Model")
ringModel.Name = "TutorialRing"
local ringCenter = Instance.new("Part")
ringCenter.Name = "Center"
ringCenter.Size = Vector3.new(0.2, 0.2, 0.2)
ringCenter.Transparency = 1
ringCenter.Anchored, ringCenter.CanCollide, ringCenter.CanQuery, ringCenter.CanTouch = true, false, false, false
ringCenter.Parent = ringModel
local SEGS, RADIUS = 22, 3.4
local ringSegs = {}
for i = 1, SEGS do
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = CYAN
	p.Size = Vector3.new(0.45, 0.14, 2 * math.pi * RADIUS / SEGS + 0.05)
	p.Parent = ringModel
	ringSegs[i] = p
end
local ringAtt = Instance.new("Attachment")
ringAtt.Parent = ringCenter
local ringFx = Instance.new("ParticleEmitter")
ringFx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
ringFx.Color = ColorSequence.new(CYAN, Color3.new(1, 1, 1))
ringFx.LightEmission = 1
ringFx.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
ringFx.Transparency = NumberSequence.new(0.1, 1)
ringFx.Lifetime = NumberRange.new(0.8, 1.3)
ringFx.Speed = NumberRange.new(2, 4)
ringFx.EmissionDirection = Enum.NormalId.Top
ringFx.Shape = Enum.ParticleEmitterShape.Disc
ringFx.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
ringFx.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
ringFx.Rate = 18
ringFx.Parent = ringAtt
local ringLight = Instance.new("PointLight")
ringLight.Color = CYAN
ringLight.Range = 10
ringLight.Brightness = 1.6
ringLight.Parent = ringCenter
local function drawRing(at: Vector3?, now: number)
	if not at then
		ringModel.Parent = nil
		return
	end
	local base = groundAt(at)
	ringCenter.CFrame = CFrame.new(base + Vector3.new(0, 0.05, 0))
	ringAtt.WorldCFrame = CFrame.new(base + Vector3.new(0, 0.1, 0))
	local pulse = 1 + math.sin(now * 4) * 0.06
	for i, p in ringSegs do
		local a = (i - 0.5) / SEGS * math.pi * 2 + now * 0.6
		p.CFrame = CFrame.new(base) * CFrame.Angles(0, a, 0) * CFrame.new(RADIUS * pulse, 0.05, 0)
		p.Transparency = 0.05 + (math.sin(now * 5 + i * 0.6) + 1) * 0.12
	end
	ringModel.Parent = chevFolder
end

local function rootPart(): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function nearest(kind: string, name: string?): Vector3?
	local root = rootPart()
	local folder = workspace:FindFirstChild("Yoinkables")
	if not (root and folder) then return nil end
	local best, bd
	for _, m in folder:GetChildren() do
		if m:GetAttribute("Type") == kind and not m:GetAttribute("Busy") and (not name or m:GetAttribute("Kind") == name) then
			local base = m:GetAttribute("Base")
			local p = if typeof(base) == "CFrame" then base.Position else m:GetPivot().Position
			local d = (p - root.Position).Magnitude
			if not bd or d < bd then best, bd = p, d end
		end
	end
	return best
end
local function partPos(path: { string }): Vector3?
	local o: Instance? = workspace
	for _, n in path do o = o and o:FindFirstChild(n) end
	if not o then return nil end
	return if o:IsA("BasePart") then o.Position elseif o:IsA("Model") then o:GetPivot().Position else nil
end

---------------------------------------------------------------- what to say and where to point, every frame
local current -- latest snapshot
local gardenUntil = 0 -- after the tour: point at the Garden gate until then (the next goal)
local override, overrideUntil = nil, 0 -- a short extra line (gift, evolution) shown before the step line
local function sayFor(text: string, seconds: number)
	override, overrideUntil = text, os.clock() + seconds
end

local function tourStep(snap): number?
	if (snap.Tutorial or 0) ~= FINAL - 1 then return nil end
	local i = math.clamp((snap.TutorialProgress or 0) + 1, 1, #TOUR)
	return i
end
local function tourButton(t): GuiObject?
	local g = pg:FindFirstChild(t.gui)
	local panel = g and g:FindFirstChild("Panneau")
	local b = panel and panel:FindFirstChild(t.button)
	return if b and b:IsA("GuiObject") then b else nil
end
local function menuOpen(name: string): boolean
	local g = pg:FindFirstChild(name)
	local f = g and g:FindFirstChild("Fenetre")
	return g ~= nil and g.Enabled and f ~= nil and f.Visible
end

-- world goal for a step
local function goalFor(done: number, snap): Vector3?
	if done == 0 then return nearest("Critter", "Koi") or nearest("Critter") end
	if done <= 2 then return nearest("Bug") end
	if done == 3 then
		if #(snap.Inventory or {}) == 0 then return nearest("Critter") end -- sold it? catch another
		local pond = player:GetAttribute("Pond")
		local p = pond and partPos({ "Map", "PlayerPonds", "Pond_" .. pond, "IncomeAnchor" })
		return p and Vector3.new(p.X, 7, p.Z)
	end
	if done == 4 then return partPos({ "Map", "Shops", "LollipopGym", "Ring" }) end
	if done == 5 then return partPos({ "Map", "Shops", "LollipopGym", "LickPad", "Top" }) or partPos({ "Map", "Shops", "LollipopGym", "LickPad" }) end
	if done == 6 then return partPos({ "Map", "Hub", "TravelPortal" }) end
	return nil
end

local tourSent = {} -- [index] = os.clock() it was sent (one send per step, again after 3 s if the server missed it)
local lastTarget, goal = 0, nil
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local root = rootPart()
	local snap = current
	local done = if snap then math.clamp(snap.Tutorial or 0, 0, FINAL) else FINAL
	local garden = done >= FINAL and now < gardenUntil and (snap and (snap.Tongue or 0) < GARDEN_TONGUE)
	if not root or (done >= FINAL and not garden and now > overrideUntil) then
		holder.Visible = false
		hand.Visible = false
		hideChevrons()
		drawRing(nil, 0)
		return
	end
	-- the catch cinematic owns the screen
	local cinema = pg:FindFirstChild("CatchCinema")
	local inCinema = cinema ~= nil and cinema.Enabled
	holder.Visible = not inCinema
	if holder.Visible and holder.AbsoluteSize.X > 0 and lineLabel.Text == "" then layout() end

	-- the line: a short extra line first (gift ...), else this step's
	local line
	local tour = snap and tourStep(snap)
	local gymGui = pg:FindFirstChild("GymTraining")
	local leaveBtn = if gymGui and gymGui.Enabled then gymGui:FindFirstChild("Leave") else nil
	local onPad = leaveBtn ~= nil and leaveBtn:IsA("GuiObject") and leaveBtn.Visible and done >= 6
	if now < overrideUntil and override then
		line = override
	elseif garden then
		line = "Get 250 for Garden!"
	elseif onPad then
		line = "Now press LEAVE!"
	elseif tour then
		line = TOUR[tour].line
	elseif done == 3 and #((snap and snap.Inventory) or {}) == 0 then
		line = "Catch another critter!"
	else
		line = STEP_LINES[done] or ""
	end
	speak(line)
	local bar = BAR_INDEX[math.min(done, FINAL)] or 7
	if tour then bar += (tour - 1) / #TOUR end
	barFill.Size = UDim2.fromScale(math.clamp(bar / 7, 0, 1), 1)
	skip.Visible = done < FINAL
	hints.Visible = done <= 2 and not touch

	-- the hand: mobile YOINK on the catch steps, LEAVE on the pad, the HUD button on the tour
	if tour and not onPad and now < overrideUntil then
		hand.Visible = false -- Grandpa's gift lines first; the tour hand comes with the tour line
	elseif tour and not onPad then
		local t = TOUR[tour]
		local btn = tourButton(t)
		if menuOpen(t.menu) or (not btn and pg:FindFirstChild(t.gui) and time() > 15) then
			-- opened it (or that button doesn't exist here): that tour step is done
			if not tourSent[tour] or now - tourSent[tour] > 3 then
				tourSent[tour] = now
				remotes:WaitForChild("TutorialTour"):FireServer(tour)
			end
			hand.Visible = false
		else
			pointAt(btn)
		end
	elseif onPad then
		pointAt(leaveBtn)
	elseif done <= 2 and touch then
		local mobile = pg:FindFirstChild("HudMobile")
		local btn = mobile and mobile.Enabled and mobile:FindFirstChild("Yoink", true)
		pointAt(if btn and btn:IsA("GuiObject") then btn else nil)
	else
		hand.Visible = false
	end

	-- world guide
	if now - lastTarget > 0.3 then -- bugs move and respawn: re-pick a few times a second
		lastTarget = now
		goal = if garden then partPos({ "Map", "Zone2_Garden", "Gate" }) elseif tour or onPad then nil else (snap and goalFor(done, snap))
	end
	if goal and (goal - root.Position).Magnitude > 10 then drawChevrons(root.Position, goal, now) else hideChevrons() end
	drawRing(goal, now)
end)

---------------------------------------------------------------- step changes
local shownFor = -1
local function onData(snap)
	current = snap
	local done = math.clamp(snap.Tutorial or 0, 0, FINAL)
	local key = done * 100 + (if done == FINAL - 1 then (snap.TutorialProgress or 0) else 0)
	if key == shownFor then return end
	local first = shownFor == -1
	shownFor = key
	if first then return end
	-- every finished step (and tour step) reacts: a sound, a burst and a little shake
	Sfx.Play("Unlock", 1.1, 0.5)
	burst(done >= FINAL)
	shake(0.35)
	if done >= FINAL and snap.Settings and snap.Settings.PasserTuto then overrideUntil = 0 end
end
ClientData.Changed:Connect(onData)
task.spawn(function() onData(ClientData.Get()) end)

---------------------------------------------------------------- gifts, the end, free evolutions
remotes:WaitForChild("TutorialFx").OnClientEvent:Connect(function(kind, a)
	if kind == "Gift" then
		burst(true)
		shake(0.6)
		Sfx.Play("Perfect", 1, 0.6)
		sayFor("Gift: +" .. tostring(a) .. " Tongue!", 2.5)
		task.delay(2.5, function() sayFor("Tongue unlocks new islands!", 3) end)
	elseif kind == "Done" then
		burst(true)
		shake(0.6)
		Sfx.Play("Perfect", 1, 0.6)
		sayFor("You did it, frog!", 3)
		gardenUntil = os.clock() + 3 + 40
		-- the Starter Pack after the tour (it came with Grandpa's gift before the remake)
		task.delay(8, function()
			local pack = pg:FindFirstChild("MenuStarterPack")
			local toggle = pack and pack:FindFirstChild("Basculer")
			if toggle then toggle:Fire(true) end
		end)
	elseif kind == "Frog" then
		burst(true)
		shake(0.6)
		Sfx.Play("Perfect", 1, 0.6)
		sayFor("You're a " .. tostring(a) .. "!", 3)
	end
end)
