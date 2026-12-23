--[[
	TutorialClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	What guides you through the tutorial (the server decides when a step is done; TutorialService has the step list).
	2026-12-17 remake (owner: "4 word text for everything and directing arrows ... a speech bubble with grandpa toads
	face as he says the things in the tutorial") -> the Onboarding note:
	  - Grandpa Toad's speech bubble at the top: his real face (the Map's GrandpaToad mesh, rendered in a ViewportFrame),
	    the step's line (4 words at most) typed out with a little voice blip, and a progress bar (no SKIP: every
	    new player finishes it). It replaced the big white headline.
	  - world goals: white chevrons float from your frog to the goal + a glowing cyan ring on the floor at it
	  - menu goals (the feature tour): a bouncing pointing hand on the HUD button; opening that menu counts
	    (TutorialTour remote, one step at a time)
	  - every finished step reacts: sound, confetti burst, a little camera shake, the bubble pops
	  - after the tour: chevrons to the Garden gate for a while ("Get 250 for Garden!"), the next goal
	Steps (data.Tutorial = finished steps): 0 Koi, 1 bug (2 = the old "5 bugs", same goal), 3 pond, 4 buy lollipop,
	5 lick, 6 Travel Portal, 7 tour (TutorialProgress = tour steps done), 8 = done.
	2026-12-17 playtest fixes (Kid / Speedrunner / Normal Player reports):
	  - key hints say CLICK FAST (PC) / TAP FAST (touch): tugs are tap-only, the old HOLD / PULL lost the Koi
	  - steps 0-1: a clean screen (only the bubble, YOINK, the joystick and Tongue / Coins); the rest comes back at step 3
	  - the bubble and the hand draw ABOVE menus, the Travel window and the gym training screen; while one of those is
	    open the bubble moves to the bottom-left, out of the window's way
	  - the hand is placed in screen pixels (its gui has no inset; the target gui's inset is added), so it sits on
	    YOINK on phones (it was ~60 px too high: the Roblox top bar inset)
	  - tour: open the menu (the step counts), the hand moves to its X ("Close it!"), the menu closes by itself after
	    2 s (or on a click). Since the owner's 2026-12-17 change only Evolve is shown, 1 menu in 1 click. The client resends the step until the server
	    has it (TutorialService drops a step sent within 0.25 s of the last one)
	  - gym (2026-12-22, no shop ring): arrows to the lick pad; on the pad the hand on the training screen's BUY (step 4), then (owner) "Press LEAVE when finished!"
	    with the hand on LEAVE, over the training screen, the whole time you train
	  - portal: Grandpa's gift is a toast; you are in the portal, so its "Where to?" window is open: Grandpa says
	    "Tongue opens new islands!" for 2 s, then the tour starts (TutorialService gift radius 14 -> 7)
	  - no Starter Pack popup after the tour any more (PopupsClient shows it later, see there)
	  - after the tour (owner 2026-12-18): no arrows; the bubble says "Grow tongue to 250!" with "Tongue: gym + bugs"
	    under it and a tongue / 250 bar until you have 250 (then "Walk to the Garden!" for 6 s and it hides)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local camera = workspace.CurrentCamera

local FINAL = 8
local GARDEN_TONGUE = 250
local PINK = Color3.fromRGB(255, 92, 150)
local touch = Responsive.IsTouch() -- same test as the HUD (Studio: ReplicatedStorage DevForceTouch)

---------------------------------------------------------------- the steps (4 words at most)
local STEP_LINES = {
	[0] = "Catch the Epic Koi!",
	[1] = "Now yoink a bug!",
	[2] = "Now yoink a bug!",
	[3] = "Put Koi in pond!",
	[4] = "Go lick a lollipop!", -- 2026-12-22: the lollipop shop is gone, you buy in the gym's training screen
	[5] = "Lick to grow tongue!",
	[6] = "Walk to the portal!",
}
-- the tour (step 7): the HUD button to tap and the menu it opens, in TutorialService.TOUR_STEPS order.
-- inside = the line while that menu is open (it closes by itself after TOUR_OPEN_TIME, or on a click)
-- 2026-12-17 (owner: "dont show ever menu in the tutorial, just the evolve one"): only Evolve. The Critters,
-- Frogedex, Daily, Quests and Shop stops are gone (the table and its code still take more stops)
local TOUR = {
	{ line = "Evolve to grow stronger!", inside = "Close it!", gui = "HudLeft", button = "Evolve", menu = "MenuEvolve" },
}
-- after the tutorial, until 250 tongue (owner 2026-12-18: "leave the grow tongue to 250 message up until 250"):
-- the line stays, a smaller second line says where tongue comes from, the bar shows tongue / 250. No arrows.
local GROW_LINE = "Grow tongue to 250!"
local GROW_SUB = "Tongue: gym + bugs"
local TOUR_OPEN_TIME = 2 -- seconds a tour menu stays open before it closes by itself
local GARDEN_GATE = { "Map", "Zone2_Garden", "Gate" }
-- progress bar: the 7 steps a new player sees
local BAR_INDEX = { [0] = 0, [1] = 1, [2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 5, [7] = 6, [8] = 7 }

---------------------------------------------------------------- Grandpa Toad's speech bubble
local FONT = UI.Fonts.Heavy
local INK = Color3.fromRGB(20, 40, 18) -- dark green tint for outlines (never plain black)
local bubbleGui = Instance.new("ScreenGui")
bubbleGui.Name = "TutorialBubble"
bubbleGui.ResetOnSpawn = false
bubbleGui.DisplayOrder = 45 -- above menus (10-12), the gym screen (30) and the Travel window (40): Grandpa talks over them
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
-- the small second line (after the tutorial: where tongue comes from), between the line and the bar
local subLabel = Instance.new("TextLabel")
subLabel.Name = "SousTexte"
subLabel.BackgroundTransparency = 1
subLabel.FontFace = FONT
subLabel.TextColor3 = Color3.fromRGB(90, 120, 70)
subLabel.TextScaled = true
subLabel.Position = UDim2.new(0, 26, 1, -40)
subLabel.Size = UDim2.new(1, -40, 0, 20)
subLabel.TextXAlignment = Enum.TextXAlignment.Left
subLabel.ZIndex = 3
subLabel.Text = GROW_SUB
subLabel.Visible = false
subLabel.Parent = bubble
do
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 20
	c.Parent = subLabel
end
local function showSub(on: boolean)
	if subLabel.Visible == on then return end
	subLabel.Visible = on
	lineLabel.Size = if on then UDim2.new(1, -40, 1, -52) else UDim2.new(1, -40, 1, -32)
end
-- No SKIP button: the owner wants every new player to finish the tutorial (2026-12-17).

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
		{ "HudLeft", "Panneau" }, { "HudRight", "Panneau" }, { "Popups", "TeleportPond" }, { "BuffHud", "Liste" } } do
		local o: Instance? = pg
		for _, n in path do o = o and o:FindFirstChild(n) end
		local g = pg:FindFirstChild(path[1])
		if o and o:IsA("GuiObject") and o.Visible and o.AbsoluteSize.X > 0 and g and g:IsA("ScreenGui") and g.Enabled then
			local ox, ow = o.AbsolutePosition.X, o.AbsoluteSize.X
			if ox < hx + hw and ox + ow > hx then y = math.max(y, o.AbsolutePosition.Y + o.AbsoluteSize.Y) end
		end
	end
	return y
end
-- docked = a menu, the Travel window or the gym screen is open: the bubble goes to the bottom-left corner, out of the
-- window's way (its X is top-right) and clear of LEAVE (bottom middle)
local docked: string | false = false -- "gym", "menu" or false
local function layout()
	local v = camera.ViewportSize
	-- touch: at least 0.65 (Grandpa's words ~22 px on a phone; 0.545 gave ~18 px, small for an 8-year-old)
	scale.Scale = math.clamp(math.min(v.X / 1050, v.Y / 620), if touch then 0.65 else 0.52, 1.18)
	if docked then
		-- keep left of the middle column (LEAVE, the gym's TAP TO LICK / PRESS LEAVE signs, a menu's centre): at most
		-- half the screen minus ~230 px x the gym HUD scale. Phones over a menu keep the readable 0.65 (the window
		-- fills the screen there anyway; its X is top-right, the bubble bottom-left).
		if docked == "gym" or not touch then
			local hs = math.clamp(math.min(v.X / 1050, v.Y / 620), 0.52, 1.18)
			scale.Scale = math.min(scale.Scale, math.max((v.X / 2 - 230 * hs - 10) / (W + 10), 0.45))
		end
		holder.AnchorPoint = Vector2.new(0, 1)
		holder.Position = UDim2.new(0, 10, 1, -14 + 70 * scale.Scale) -- the holder has 70 px of key-hint room under the bubble
		return
	end
	-- 2026-12-22: phones: centred, but always between the menu and YOINK (its right end lay over YOINK), smaller if it must
	local dx = 0
	local area = Responsive.BannerArea(true)
	if area then
		scale.Scale = math.clamp(area.Width / (W + 10), 0.55, scale.Scale)
		local half = (W + 10) * scale.Scale / 2
		local mid = bubbleGui.AbsoluteSize.X / 2
		dx = math.round(math.max(math.min(mid, area.Max.X - half), area.Min.X + half) - mid)
	end
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, dx, 0, 8)
	local below = overlapsBelow()
	if below > 0 then
		local top = holder.AbsolutePosition.Y
		if below > top - 4 then holder.Position = UDim2.new(0.5, dx, 0, 8 + (below - top) + 6) end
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
-- 2026-12-17: tugs are tap-only (YoinkClient tugTap), so the second hint says to tap fast (it said HOLD / PULL)
if touch then
	keyHint("TAP", "FAST!", 90) -- phones: the hand shows YOINK, this says how to win the tug
else
	keyHint("E", "YOINK", 0)
	keyHint("CLICK", "FAST!", 170)
end

-- the pointing hand: its own ScreenGui that copies the target button's ScreenGui insets, so the positions match
local pointerGui = Instance.new("ScreenGui")
pointerGui.Name = "TutorialPointer"
pointerGui.ResetOnSpawn = false
pointerGui.DisplayOrder = 46
pointerGui.IgnoreGuiInset = true -- screen pixels from the very top-left: pointAt adds the target gui's own origin
pointerGui.ScreenInsets = Enum.ScreenInsets.None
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
-- AbsolutePosition is one shared space for every ScreenGui, but a gui's Position (0, 0) sits at a different place in
-- it depending on its insets (the Roblox top bar, notches). This probe at (0, 0) measures where the pointer gui's origin
-- is, so the hand lands on the target whatever the target gui's insets are. (2026-12-17: copying the target gui's
-- IgnoreGuiInset / ScreenInsets left the hand ~60 px above YOINK on phones.)
local origin = Instance.new("Frame")
origin.Name = "Origine"
origin.BackgroundTransparency = 1
origin.Size = UDim2.fromOffset(1, 1)
origin.Parent = pointerGui
local function shown(o: GuiObject): boolean
	local x: Instance? = o
	while x and x:IsA("GuiObject") do
		if not x.Visible then return false end
		x = x.Parent
	end
	local sg = o:FindFirstAncestorOfClass("ScreenGui")
	return sg ~= nil and sg.Enabled
end
local function pointAt(btn: GuiObject?, below: boolean?)
	if not (btn and btn.AbsoluteSize.X > 0 and shown(btn)) then
		hand.Visible = false
		return
	end
	local s = math.clamp(math.min(camera.ViewportSize.X / 1050, camera.ViewportSize.Y / 620), 0.6, 1.1)
	local o = origin.AbsolutePosition
	local bob = math.abs(math.sin(os.clock() * 4)) * 18 * s
	hand.Size = UDim2.fromOffset(84 * s, 84 * s)
	hand.Visible = true
	local x = btn.AbsolutePosition.X + btn.AbsoluteSize.X / 2 - o.X
	if below or btn.AbsolutePosition.Y - o.Y < 84 * s + 8 then
		-- no room above it (top of the screen): the hand comes from below, pointing up
		hand.AnchorPoint = Vector2.new(0.5, 0)
		hand.Rotation = 45
		hand.Position = UDim2.fromOffset(x, btn.AbsolutePosition.Y + btn.AbsoluteSize.Y - o.Y + 4 + bob)
	else
		hand.AnchorPoint = Vector2.new(0.5, 1)
		hand.Rotation = 225
		hand.Position = UDim2.fromOffset(x, btn.AbsolutePosition.Y - o.Y - 4 - bob)
	end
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
local gateSince = nil -- os.clock() the player reached 250 tongue this session (after the tutorial): chevrons to the gate
local wasUnder = false -- seen under 250 after the tutorial this session (players who already have 250 get no gate arrows)
local override, overrideUntil = nil, 0 -- a short extra line (portal, evolution, the end) shown before the step line
local function sayFor(text: string, seconds: number)
	override, overrideUntil = text, os.clock() + seconds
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
	return g ~= nil and g:IsA("ScreenGui") and g.Enabled and f ~= nil and f:IsA("GuiObject") and f.Visible
end
-- the name of the open menu window (Menu* ScreenGui with its Fenetre showing), if any
local function openMenu(): string?
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and string.sub(g.Name, 1, 4) == "Menu" then
			local f = g:FindFirstChild("Fenetre")
			if f and f:IsA("GuiObject") and f.Visible then return g.Name end
		end
	end
	return nil
end
local function closeMenu(name: string)
	local g = pg:FindFirstChild(name)
	local t = g and g:FindFirstChild("Basculer")
	if t and t:IsA("BindableEvent") then t:Fire(false) end
end
local function closeButton(name: string): GuiObject?
	local g = pg:FindFirstChild(name)
	local x = g and g:FindFirstChild("Fermer", true)
	return if x and x:IsA("GuiObject") then x else nil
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
	-- 2026-12-22: no shop ring any more: steps 4 and 5 both lead to the lick pad (buy on the training screen)
	if done == 4 or done == 5 then return partPos({ "Map", "Shops", "LollipopGym", "LickPad", "Top" }) or partPos({ "Map", "Shops", "LollipopGym", "LickPad" }) end
	if done == 6 then return partPos({ "Map", "Hub", "TravelPortal" }) end
	return nil
end

---------------------------------------------------------------- steps 0-1: a clean screen
-- Only Grandpa's bubble, YOINK, the joystick and Tongue / Coins while you catch the Koi and the first bug (the Kid
-- playtest: "+1 Tongue grew!", "NEXT: SNOW", the Starter VALUE! timer and POND all around Grandpa's 4 words).
-- Only what this script hid comes back (attribute TutoHid), and only when no menu / catch owns the screen, so the
-- menus' and the catch cinematic's own hide-and-restore lists are never fought.
local CLUTTER = { "HudLeft", "HudRight", "HudEvent", "Hotbar" }
local function declutter(on: boolean, screenBusy: boolean)
	local pop = pg:FindFirstChild("Popups")
	local home = pop and pop:FindFirstChild("TeleportPond")
	if on then
		for _, n in CLUTTER do
			local g = pg:FindFirstChild(n)
			if g and g:IsA("ScreenGui") and g.Enabled then
				g.Enabled = false
				g:SetAttribute("TutoHid", true)
			end
		end
		if home and home:IsA("GuiObject") and home.Visible then
			home.Visible = false
			home:SetAttribute("TutoHid", true)
		end
	elseif not screenBusy then
		for _, n in CLUTTER do
			local g = pg:FindFirstChild(n)
			if g and g:GetAttribute("TutoHid") then
				g:SetAttribute("TutoHid", nil)
				if g:IsA("ScreenGui") then g.Enabled = true end
			end
		end
		if home and home:GetAttribute("TutoHid") then
			home:SetAttribute("TutoHid", nil)
			if home:IsA("GuiObject") then home.Visible = true end
		end
	end
end

---------------------------------------------------------------- the frame loop
local tourSeen = 0 -- tour steps whose menu this client has seen open (the server's TutorialProgress can lag behind)
local tourOpenAt = {} -- [index] = os.clock() that tour menu was first seen open
local tourScrolled = {}
local otherOpenAt = {} -- [menu name] = os.clock() a menu that isn't the tour's stop was seen open during the tour
local lastSend = 0
local closeGymAt = nil -- the gym menu closes by itself after the tutorial's first lollipop
local lastTarget, goal, ringGoal = 0, nil, false
local wasDocked = false
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local root = rootPart()
	local snap = current
	local done = if snap then math.clamp(snap.Tutorial or 0, 0, FINAL) else FINAL
	local tongue = if snap then (snap.Tongue or 0) else 0
	local post = done >= FINAL

	-- after the tutorial: the nearest bugs until 250 tongue, then the Garden gate (90 s, or until you're there)
	if post and snap then
		if tongue < GARDEN_TONGUE then
			wasUnder, gateSince = true, nil
		elseif wasUnder and not gateSince then
			gateSince = now
			sayFor("Walk to the Garden!", 6)
		end
	end
	local gatePos = if gateSince and now - gateSince < 90 then partPos(GARDEN_GATE) else nil
	if gatePos and root and (gatePos - root.Position).Magnitude < 25 then gateSince = now - 90 end -- there: done
	local toBugs = post and snap ~= nil and tongue < GARDEN_TONGUE
	local toGate = post and gatePos ~= nil

	local cinema = pg:FindFirstChild("CatchCinema")
	local inCinema = cinema ~= nil and cinema:IsA("ScreenGui") and cinema.Enabled
	local menu = openMenu()
	local gymGui = pg:FindFirstChild("GymTraining")
	local training = gymGui ~= nil and gymGui:IsA("ScreenGui") and gymGui.Enabled
	local picker = pg:FindFirstChild("PortalPicker")
	local travel = picker ~= nil and picker:IsA("ScreenGui") and picker.Enabled

	declutter(snap ~= nil and done <= 1, inCinema or menu ~= nil or training)

	-- the gym menu closes by itself after the tutorial's first lollipop (the Normal Player hunted for its X)
	if closeGymAt and now >= closeGymAt then
		closeGymAt = nil
		if menuOpen("MenuLollipopGym") then closeMenu("MenuLollipopGym") end
	end

	local talking = now < overrideUntil and override ~= nil
	-- after the tutorial the bubble stays up until 250 tongue (hidden while a menu is open; it docks over the gym screen)
	local showBubble = root ~= nil and snap ~= nil and (not post or talking or (toBugs and menu == nil and not travel))
	if not showBubble then
		holder.Visible = false
		hand.Visible = false
	end
	if not root or not snap then
		hideChevrons()
		drawRing(nil, 0)
		return
	end

	-- the catch cinematic owns the screen. Otherwise Grandpa shows over menus and the gym screen (StudMotion and
	-- CatchCinema.Focus switch off every other ScreenGui, the bubble and the hand included)
	if showBubble then
		holder.Visible = not inCinema
		if not inCinema then
			if not bubbleGui.Enabled then bubbleGui.Enabled = true end
			if not pointerGui.Enabled then pointerGui.Enabled = true end
		end
		local dock: string | false = if training then "gym" elseif menu ~= nil or travel then "menu" else false
		if dock ~= wasDocked then
			wasDocked = dock
			docked = dock
			layout()
		end
		if holder.Visible and holder.AbsoluteSize.X > 0 and lineLabel.Text == "" then layout() end
	end

	-- the gym pad (tutorial steps 5-6). Owner (2026-12-17): "Press LEAVE when finished" with the hand on LEAVE, over the
	-- training screen, the whole time you train (the gym's own "HIT THE GREEN RING" line teaches the x2 ring)
	local onPad = training and (done == 5 or done == 6)
	-- 2026-12-22: step 4 on the pad = buy your first lollipop in the training screen's NEXT LOLLIPOP panel
	local buyOnPad = training and done == 4

	-- the tour (step 7): the step the client is on = what it has seen open, never behind the server
	local tour, tourInside = nil, nil
	if done == FINAL - 1 then
		local server = snap.TutorialProgress or 0
		if server >= #TOUR then server = 0 end -- an old save from the 6-stop tour (the server starts it again)
		if server > tourSeen then tourSeen = server end
		local nextI = math.min(tourSeen + 1, #TOUR)
		local t = TOUR[nextI]
		if tourSeen < #TOUR and menuOpen(t.menu) then
			tourSeen = nextI
			tourOpenAt[nextI] = now
		elseif tourSeen < #TOUR and not tourButton(t) and pg:FindFirstChild(t.gui) and time() > 15 then
			tourSeen = nextI -- that button doesn't exist here: skip that stop
		end
		-- send the step the server is missing, again every 0.6 s until it has it (it drops a step sent within 0.25 s)
		if tourSeen > server and now - lastSend > 0.6 then
			lastSend = now
			remotes:WaitForChild("TutorialTour"):FireServer(server + 1)
		end
		local last = TOUR[tourSeen]
		if last and menuOpen(last.menu) then
			tourInside = tourSeen
			if last.scroll and not tourScrolled[tourSeen] then
				tourScrolled[tourSeen] = true
				task.delay(0.35, function()
					local list = pg.MenuShop.Fenetre.Corps:FindFirstChild("Liste")
					local ev = list and list:FindFirstChild("ScrollTo")
					if ev and ev:IsA("BindableEvent") then ev:Fire(last.scroll) end
				end)
			end
			tourOpenAt[tourSeen] = tourOpenAt[tourSeen] or now
			if now - tourOpenAt[tourSeen] > TOUR_OPEN_TIME then closeMenu(last.menu) end
		else
			if last then tourOpenAt[tourSeen] = nil end -- closed: opened again, it gets its 2 s again
			if tourSeen < #TOUR then tour = tourSeen + 1 end
		end
		-- a menu out of order (a fast click landed on another HUD button, a shop ring): it closes by itself after 2 s too
		if menu and menu ~= (last and last.menu) then
			otherOpenAt[menu] = otherOpenAt[menu] or now
			if now - otherOpenAt[menu] > TOUR_OPEN_TIME then closeMenu(menu) end
		end
		for name in otherOpenAt do
			if name ~= menu then otherOpenAt[name] = nil end
		end
	end

	-- the line
	local line
	if buyOnPad then
		line = "Buy a lollipop!"
	elseif onPad then
		line = "Press LEAVE when finished!" -- shown the whole time you train (owner)
	elseif talking then
		line = override
	elseif post then
		line = if toGate then "Walk to the Garden!" else GROW_LINE
	elseif tourInside then
		line = TOUR[tourInside].inside
	elseif done == FINAL - 1 and menu then
		line = "Close it!" -- some other menu (a shop ring): close it, then the tour goes on
	elseif tour then
		line = TOUR[tour].line
	elseif done == 3 and #(snap.Inventory or {}) == 0 then
		line = "Catch another critter!"
	elseif done == FINAL - 1 then
		line = "You did it, frog!"
	elseif done == 6 and travel then
		line = "Tongue opens new islands!" -- in the portal (its window is open): no "Walk to the portal!" flash before the gift
	else
		line = STEP_LINES[done] or ""
	end
	if showBubble then speak(line) end
	local bar = BAR_INDEX[math.min(done, FINAL)] or 7
	if done == FINAL - 1 then bar += math.min(tourSeen, #TOUR) / #TOUR end
	if post then bar = 7 * tongue / GARDEN_TONGUE end -- after the tutorial: the bar is tongue / 250
	barFill.Size = UDim2.fromScale(math.clamp(bar / 7, 0, 1), 1)
	showSub(post and toBugs and not talking and not toGate)
	hints.Visible = done <= 2

	-- the hand
	if not showBubble or inCinema then
		hand.Visible = false
	elseif buyOnPad then
		-- the BUY button of the training screen's NEXT LOLLIPOP panel (TrainingUI: GymTraining.Achat ... Acheter)
		local panel = gymGui:FindFirstChild("Achat")
		local buy = panel and panel:FindFirstChild("Acheter", true)
		pointAt(if buy and buy:IsA("GuiObject") then buy else nil)
	elseif onPad then
		-- one pointer only: TrainingUI's own bouncing chevron over LEAVE (LeaveTip, after the first lick) wins; before
		-- the first lick (step 5) nothing points at LEAVE, so you lick first (its TAP TO LICK! sign shows then)
		local tip = gymGui:FindFirstChild("LeaveTip")
		if done == 6 and not (tip and tip:IsA("GuiObject") and tip.Visible) then
			local leave = gymGui:FindFirstChild("Leave")
			local b = leave and leave:FindFirstChild("Bouton")
			pointAt(if b and b:IsA("GuiObject") then b elseif leave and leave:IsA("GuiObject") then leave else nil)
		else
			hand.Visible = false
		end
	elseif talking and not post then
		hand.Visible = false -- Grandpa's portal line first; the tour hand comes with the tour line
	elseif done == 4 and menu == "MenuLollipopGym" then
		-- the first lollipop you don't have yet: its BUY button
		local list = pg.MenuLollipopGym.Fenetre:FindFirstChild("Liste", true)
		local card = list and list:FindFirstChild("Carte_" .. ((snap.Lollipops or 0) + 1))
		local buy = card and card:FindFirstChild("AchatArgent")
		pointAt(if buy and buy:IsA("GuiObject") then buy else nil)
	elseif tourInside then
		local t = TOUR[tourInside]
		local target = nil
		if t.scroll then
			local list = pg:FindFirstChild(t.menu) and pg[t.menu].Fenetre.Corps:FindFirstChild("Liste")
			local row = list and (list:FindFirstChild(t.scroll) or list:FindFirstChild("Titre_" .. t.scroll))
			if row and row:IsA("GuiObject") and list:IsA("GuiObject")
				and row.AbsolutePosition.Y > list.AbsolutePosition.Y - 4
				and row.AbsolutePosition.Y < list.AbsolutePosition.Y + list.AbsoluteSize.Y - 20 then
				target = row
			end
		end
		pointAt(target or closeButton(t.menu))
	elseif done == FINAL - 1 and menu then
		pointAt(closeButton(menu))
	elseif tour then
		pointAt(tourButton(TOUR[tour]))
	elseif done <= 2 and touch then
		local mobile = pg:FindFirstChild("HudMobile")
		local btn = mobile and mobile.Enabled and mobile:FindFirstChild("Yoink", true)
		pointAt(if btn and btn:IsA("GuiObject") then btn else nil)
	else
		hand.Visible = false
	end

	-- world guide (hidden while a menu, the Travel window or the gym owns the screen)
	if now - lastTarget > 0.3 then -- bugs move and respawn: re-pick a few times a second
		lastTarget = now
		ringGoal = true
		if menu or training or travel or inCinema then
			goal = nil
		elseif post then
			goal = nil -- owner 2026-12-18: no arrows after the tutorial (they went to bugs, then the Garden gate)
		elseif done == FINAL - 1 or talking then
			goal = nil
		else
			goal = goalFor(done, snap)
		end
	end
	if goal and (goal - root.Position).Magnitude > 10 then drawChevrons(root.Position, goal, now) else hideChevrons() end
	drawRing(if ringGoal then goal else nil, now)
end)

---------------------------------------------------------------- step changes
local shownFor = -1
local function onData(snap)
	local before = current
	current = snap
	local done = math.clamp(snap.Tutorial or 0, 0, FINAL)
	-- the tutorial's first lollipop: the gym menu closes by itself a moment later (you see the buy, then the pad)
	if before and (before.Tutorial or 0) == 4 and done == 5 then closeGymAt = os.clock() + 0.8 end
	local key = done * 100 + (if done == FINAL - 1 then (snap.TutorialProgress or 0) else 0)
	if key == shownFor then return end
	local first = shownFor == -1
	shownFor = key
	if first then return end
	-- every finished step (and tour step) reacts: a sound, a burst and a little shake
	Sfx.Play("Unlock", 1.1, 0.5)
	burst(done >= FINAL)
	shake(0.35)
end
---------------------------------------------------------------- tour: one click per menu (Speedrunner re-run)
-- While a menu is open during the tour the HUD is hidden, so a fast clicker's next click did nothing (or opened the
-- wrong button right after the close). Now any click / tap while a menu is open (0.35 s after it opened, so the opening
-- click doesn't count): the tour's menu jumps straight to the next tour menu (StudMotion closes the current one), and
-- the last one or an out-of-order menu just closes.
UserInputService.InputBegan:Connect(function(input)
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then return end
	local snap = current
	if not snap or (snap.Tutorial or 0) ~= FINAL - 1 then return end
	local menu = openMenu()
	if not menu then return end
	local now = os.clock()
	local last = TOUR[tourSeen]
	if last and menu == last.menu then
		if now - (tourOpenAt[tourSeen] or now) < 0.35 then return end
		local nxt = TOUR[tourSeen + 1]
		local g = nxt and pg:FindFirstChild(nxt.menu)
		local t = g and g:FindFirstChild("Basculer")
		if t and t:IsA("BindableEvent") then t:Fire(true) else closeMenu(menu) end
	else
		if now - (otherOpenAt[menu] or now) < 0.35 then return end
		closeMenu(menu)
	end
end)

ClientData.Changed:Connect(onData)
task.spawn(function() onData(ClientData.Get()) end)

---------------------------------------------------------------- gifts, the end, free evolutions
remotes:WaitForChild("TutorialFx").OnClientEvent:Connect(function(kind, a)
	if kind == "Gift" then
		-- you're in the portal: its "Where to?" window (PortalClient) shows every island and the tongue it needs.
		-- The gift is a toast, Grandpa says what the window means for 2 s, then the tour starts.
		burst(true)
		shake(0.6)
		Sfx.Play("Perfect", 1, 0.6)
		Notify.Push("Grandpa's gift: +" .. tostring(a) .. " Tongue!", Color3.fromRGB(255, 210, 63))
		sayFor("Tongue opens new islands!", 2)
	elseif kind == "Done" then
		burst(true)
		shake(0.6)
		Sfx.Play("Perfect", 1, 0.6)
		sayFor("You did it, frog!", 3)
		-- the last tour menu (Evolve) closes by itself too (the tour loop stops at the end of the tutorial)
		local last = TOUR[#TOUR].menu
		task.delay(TOUR_OPEN_TIME, function()
			if menuOpen(last) then closeMenu(last) end
		end)
		-- 2026-12-17: no Starter Pack popup right after the tour any more (it felt pushy); PopupsClient shows it
		-- after ~10 minutes of play or on the next visit, when nothing else is on screen
	elseif kind == "Frog" then
		burst(true)
		shake(0.6)
		Sfx.Play("Perfect", 1, 0.6)
		sayFor("You're a " .. tostring(a) .. "!", 3)
	end
end)
