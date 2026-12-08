--[[
	YoinkClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 3: what the player feels when yoinking. The server (YoinkService) makes every decision.
	  - picks the target nearest the cursor (or nearest in front on touch) inside your reach, and outlines it
	  - Perfect Yoink ring on critters (shrinks every RING_CYCLE; click when it hugs the target)
	  - draws the tongue (yours instantly, other players' from YoinkFx)
	  - tug-of-war: tap / click / Space / A to pull, meter from TugUpdate
	  - floating "+1 👅" text, bug and critter bobbing
	  - sounds (FrogSounds); the slurp climbs in pitch on quick combos; the bug rides the tongue back
	Phase 4: TONGUE SWING.
	  - SwingPoint knobs are targets too, inside MovementConfig.SwingRange(tongue).
	  - Yoink a knob: the tongue sticks and you swing (rope + upright align, humanoid in Physics state).
	  - Scripted arc: swoop under the flower and get flung forward + up at the top. Jump or Yoink lets go early.
	  - Yoink another knob while swinging: let go and grab it straight away (chain swings).
	Inputs: left click, E, gamepad R2, the mobile YOINK button. Let go: Jump (any device) or Yoink.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Move = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local YoinkRemote = remotes:WaitForChild("Yoink")
local TugTap = remotes:WaitForChild("TugTap")
local TugUpdate = remotes:WaitForChild("TugUpdate")
local TugEnd = remotes:WaitForChild("TugEnd")
local YoinkFx = remotes:WaitForChild("YoinkFx")
local SwingFx = remotes:WaitForChild("SwingFx")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local tugGui = pg:WaitForChild("TugMeter")
local tir, anneau = tugGui:WaitForChild("Tir"), tugGui:WaitForChild("Anneau")
local fill, valeur, duel = tir.Barre.Remplissage, tir.Barre.Valeur, tir.Duel
local ring, ringStroke, cibleStroke = anneau.Retrecit, anneau.Retrecit.Contour, anneau.Cible.Contour

local PINK = Color3.fromRGB(255, 110, 160)
local GREEN = Color3.fromRGB(124, 255, 107)
local WHITE = Color3.new(1, 1, 1)

local bobbers = {} -- Yoinkable models -> random seed (filled in the bobbing section)

---------------------------------------------------------------- helpers
local function mouthCFrame(char: Model?)
	local head = char and char:FindFirstChild("Head")
	return head and head.CFrame * CFrame.new(0, -0.3, -0.55)
end

local function popText(worldPos: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(worldPos)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextSize = 30
	t.Text = text
	t.TextColor3 = color
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(25, 15, 35)
	s.Parent = t
	t.Parent = bb
	anchor.Parent = workspace
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(1, anchor.Destroy, anchor)
end

---------------------------------------------------------------- the tongue
-- returns a handle: :Release() retracts it, :Tip() is where the tip is now; follows the mouth while it's out
local function drawTongue(char: Model, getTarget: () -> Vector3, holdUntilReleased: boolean)
	local tongue = Instance.new("Part")
	tongue.Name = "Tongue"
	tongue.Anchored, tongue.CanCollide, tongue.CanQuery, tongue.CanTouch, tongue.CastShadow = true, false, false, false, false
	tongue.Color = PINK
	tongue.Material = Enum.Material.SmoothPlastic
	tongue.Size = Vector3.new(0.38, 0.38, 0.1)
	local tip = tongue:Clone()
	tip.Name = "TongueTip"
	tip.Shape = Enum.PartType.Ball
	tip.Size = Vector3.new(0.8, 0.8, 0.8)
	tongue.Parent = workspace
	tip.Parent = workspace

	local t0 = os.clock()
	local releasedAt = if holdUntilReleased then nil else t0 + Config.TONGUE_OUT + 0.03
	local tipPos = (mouthCFrame(char) or CFrame.new()).Position
	local handle = {}
	function handle.Release() if not releasedAt then releasedAt = os.clock() end end
	function handle.Tip() return tipPos end

	local conn
	conn = RunService.RenderStepped:Connect(function()
		local mouth = mouthCFrame(char)
		if not mouth or not char.Parent then
			conn:Disconnect(); tongue:Destroy(); tip:Destroy(); return
		end
		local now = os.clock()
		local reach -- 0..1 how far out the tongue is
		if releasedAt and now >= releasedAt then
			reach = 1 - math.clamp((now - releasedAt) / Config.TONGUE_BACK, 0, 1)
			if reach <= 0 then conn:Disconnect(); tongue:Destroy(); tip:Destroy(); return end
		else
			reach = math.clamp((now - t0) / Config.TONGUE_OUT, 0, 1)
		end
		local from = mouth.Position
		local to = from:Lerp(getTarget(), reach)
		tipPos = to
		local len = math.max((to - from).Magnitude, 0.1)
		tongue.Size = Vector3.new(0.38, 0.38, len)
		tongue.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len / 2)
		tip.CFrame = CFrame.new(to)
	end)
	return handle
end

-- a local copy of a yoinked bug rides the tongue tip back into the mouth and shrinks away
local function carryBack(model: Model, handle)
	local ok, copy = pcall(function() return model:Clone() end)
	if not ok or not copy then return end
	CollectionService:RemoveTag(copy, "Yoinkable")
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false end
	end
	copy.Parent = workspace
	-- hide the real one locally until the server removes it (and stop bobbing it back into view)
	bobbers[model] = nil
	model:PivotTo(model:GetPivot() * CFrame.new(0, -500, 0))
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = (os.clock() - t0) / (Config.TONGUE_OUT + Config.TONGUE_BACK + 0.05)
		if a >= 1 or not copy.Parent then conn:Disconnect(); copy:Destroy(); return end
		copy:PivotTo(CFrame.new(handle.Tip()) * CFrame.Angles(0, a * 12, 0))
		pcall(function() copy:ScaleTo(math.max(1 - a * 0.8, 0.05)) end)
	end)
end

---------------------------------------------------------------- bobbing (client only, the server keeps them still)
local function track(m: Instance)
	if m:IsA("Model") then bobbers[m] = math.random() * 10 end
end
CollectionService:GetInstanceAddedSignal("Yoinkable"):Connect(track)
CollectionService:GetInstanceRemovedSignal("Yoinkable"):Connect(function(m) bobbers[m] = nil end)
for _, m in CollectionService:GetTagged("Yoinkable") do track(m) end

---------------------------------------------------------------- targeting
local highlight = Instance.new("Highlight")
highlight.FillColor = PINK
highlight.FillTransparency = 0.55
highlight.OutlineColor = WHITE
highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
highlight.Name = "YoinkTarget"
-- parked in its own empty folder: with no Adornee a Highlight outlines its parent
local fxFolder = Instance.new("Folder")
fxFolder.Name = "LocalYoinkFx"
fxFolder.Parent = workspace
highlight.Parent = fxFolder

local ClientDataReady = false
task.spawn(function() ClientData.Get(); ClientDataReady = true end)

local target: Instance? = nil -- a Yoinkable model, or a SwingPoint knob
local tugging = false
local lastFire = 0
local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local combo, lastBugAt = 0, 0

local function basePos(m: Instance): Vector3
	if m:IsA("BasePart") then return m.Position end
	local base = m:GetAttribute("Base")
	return if typeof(base) == "CFrame" then base.Position else (m :: Model):GetPivot().Position
end

local function isKnob(m: Instance?): boolean
	return m ~= nil and CollectionService:HasTag(m, "SwingPoint")
end

-- swing state (filled in below)
local swing = nil :: { knob: BasePart, tongue: any, started: number, jumpWasDown: boolean, forward: Vector3, length: number, from: Vector3 }?

local function pickTarget(root: BasePart, tongue: number): Instance?
	local best, bestScore = nil, math.huge
	local pointer = if touchOnly then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
	local function consider(m: Instance, reach: number, bonus: number)
		local pos = basePos(m)
		local dist = (pos - root.Position).Magnitude
		if dist > reach then return end
		local screen, onScreen = camera:WorldToViewportPoint(pos)
		if not onScreen then return end
		local px = (Vector2.new(screen.X, screen.Y) - pointer).Magnitude
		-- mouse: must be near the cursor; touch: anything on screen, nearest wins
		local score = (if touchOnly then dist + px * 0.02 else px) + bonus
		if (touchOnly or px < 160) and score < bestScore then best, bestScore = m, score end
	end
	if not swing then
		for m in bobbers do
			if m.Parent and not m:GetAttribute("Busy") then consider(m, Config.Reach(tongue), 0) end
		end
	end
	-- knobs: only ones above your waist; on touch they lose to bugs/critters in reach
	local swingRange = Move.SwingRange(tongue)
	for _, k in CollectionService:GetTagged("SwingPoint") do
		if k:IsA("BasePart") and k:IsDescendantOf(workspace) and (not swing or k ~= swing.knob)
			and k.Position.Y > root.Position.Y + 2 then
			consider(k, swingRange, if touchOnly then 25 else 0)
		end
	end
	return best
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	-- bob bugs, sway critters (only the ones near the camera)
	local camPos = camera.CFrame.Position
	for m, seed in bobbers do
		local base = m:GetAttribute("Base")
		if typeof(base) == "CFrame" and (base.Position - camPos).Magnitude < 160 then
			if m:GetAttribute("Type") == "Bug" then
				m:PivotTo(base * CFrame.new(math.sin(t * 1.3 + seed) * 0.8, math.sin(t * 3 + seed) * 0.45, math.cos(t * 1.1 + seed) * 0.8)
					* CFrame.Angles(0, t * 2 + seed, 0))
			else
				m:PivotTo(base * CFrame.Angles(0, math.sin(t * 0.8 + seed) * 0.5, math.sin(t * 4 + seed) * 0.06))
			end
		end
	end

	-- target + outline
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local snap = ClientDataReady and ClientData.Get()
	if tugging or not root or not snap then
		if not tugging then highlight.Adornee = nil end
		anneau.Visible = false
		return
	end
	target = pickTarget(root, snap.Tongue)
	highlight.Adornee = target

	-- Perfect Yoink ring over critters
	if target and target:GetAttribute("Type") == "Critter" then
		local screen = camera:WorldToViewportPoint(basePos(target))
		local inset = game:GetService("GuiService"):GetGuiInset()
		anneau.Position = UDim2.fromOffset(screen.X, screen.Y - inset.Y)
		local phase = Config.RingPhase(workspace:GetServerTimeNow())
		ring.Size = UDim2.fromScale(1.8 - 0.9 * phase, 1.8 - 0.9 * phase)
		local good = phase >= Config.RING_PERFECT_FROM and phase <= Config.RING_PERFECT_TO
		ringStroke.Color = if good then GREEN else WHITE
		cibleStroke.Color = if good then GREEN else Color3.fromRGB(255, 210, 60)
		anneau.Visible = true
	else
		anneau.Visible = false
	end
end)

---------------------------------------------------------------- swing
-- while swinging the frog passes through giant flowers (their stems would block the pendulum).
-- Groups are set up in Studio: SwingFlowers (every GiantFlower part) never collides with SwingingFrog.
local function setFrogGroup(char: Model?, group: string)
	if not char then return end
	for _, p in char:GetDescendants() do
		if p:IsA("BasePart") then p.CollisionGroup = group end
	end
end

-- The swing is a scripted "Tarzan" arc, not a physics pendulum: grab -> swoop down under the
-- flower -> fling out forward and up. Cliffs and leaves can't block it, and it needs no pumping
-- (works for every age). Jump or Yoink during the arc lets go early; Yoink another knob to chain.
local function flingVelocity(s)
	return s.forward * Move.SWING_RELEASE_FORWARD + Vector3.new(0, Move.SWING_RELEASE_UP, 0)
end

local function endSwing(boost: boolean)
	local s = swing
	if not s then return end
	swing = nil
	s.tongue.Release()
	SwingFx:FireServer(nil)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 then hum:ChangeState(Enum.HumanoidStateType.Freefall) end
	-- back to normal collisions once we've flown clear of the flower
	task.delay(0.6, function()
		if not swing and player.Character == char then setFrogGroup(char, "Default") end
	end)
	if root then
		root.AssemblyLinearVelocity = if boost then flingVelocity(s) else Vector3.zero
		if boost then Sfx.Play("Swoosh", 0.9 + math.random() * 0.2) end
	end
	-- the default Humanoid brakes in the air when no move key is held, which killed the fling after
	-- ~0.2 s. Keep the forward speed until we land (steering with move keys takes over).
	if boost and root and hum then
		local keep = s.forward * Move.SWING_RELEASE_FORWARD
		local untilT = os.clock() + 2
		local conn
		conn = RunService.Heartbeat:Connect(function()
			local st = hum:GetState()
			if swing or os.clock() > untilT or hum.Health <= 0 or not root.Parent
				or st == Enum.HumanoidStateType.Landed or st == Enum.HumanoidStateType.Running then
				conn:Disconnect()
				return
			end
			if hum.MoveDirection.Magnitude < 0.1 then
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(keep.X, v.Y, keep.Z)
			end
		end)
	end
end

local function startSwing(knob: BasePart)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum and hum.Health > 0) then return end
	if swing then endSwing(false) end

	-- swing toward (and past) the flower; if we're right under it, swing where the camera looks
	local toKnob = Vector3.new(knob.Position.X - root.Position.X, 0, knob.Position.Z - root.Position.Z)
	local look = camera.CFrame.LookVector
	local forward = if toKnob.Magnitude > 3 then toKnob.Unit else Vector3.new(look.X, 0, look.Z).Unit
	local length = math.clamp((knob.Position - root.Position).Magnitude * 0.75, Move.SWING_LENGTH_MIN, Move.SWING_LENGTH_MAX)

	hum:ChangeState(Enum.HumanoidStateType.Physics)
	setFrogGroup(char, "SwingingFrog")
	local tongue = drawTongue(char, function() return knob.Position end, true)
	swing = {
		knob = knob, tongue = tongue, started = os.clock(), jumpWasDown = true,
		forward = forward, length = length, from = root.Position,
	}
	SwingFx:FireServer(knob)
	Sfx.Play("Grab", 0.95 + math.random() * 0.15)
end

-- where the frog is at arc angle a (radians from straight down; negative = behind the flower)
local function arcPoint(s, a)
	return s.knob.Position + s.forward * (s.length * math.sin(a)) - Vector3.new(0, s.length * math.cos(a), 0)
end

RunService.Heartbeat:Connect(function()
	local s = swing
	if not s then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum and hum.Health > 0 and s.knob.Parent) then
		endSwing(false)
		return
	end
	-- Jump lets go early. JumpRequest doesn't fire in the Physics state, so read the jump input itself
	-- (only a fresh press counts, so holding Jump from before the grab doesn't drop you)
	local jumpDown = hum.Jump or UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
	local pressed = jumpDown and not s.jumpWasDown
	s.jumpWasDown = jumpDown
	if pressed and os.clock() - s.started > 0.15 then
		hum.Jump = false
		endSwing(true)
		return
	end
	if hum:GetState() ~= Enum.HumanoidStateType.Physics then hum:ChangeState(Enum.HumanoidStateType.Physics) end

	local t = os.clock() - s.started
	local a0, a1 = math.rad(Move.SWING_START_ANGLE), math.rad(Move.SWING_END_ANGLE)
	local pos
	if t < Move.SWING_GRAB_TIME then
		-- the tongue yanks you to the start of the arc
		local u = t / Move.SWING_GRAB_TIME
		pos = s.from:Lerp(arcPoint(s, a0), u * u * (3 - 2 * u))
	else
		local u = math.min((t - Move.SWING_GRAB_TIME) / Move.SWING_TIME, 1)
		-- fast at the bottom, slow at the ends, like a real pendulum
		local a = a0 + (a1 - a0) * (1 - math.cos(math.pi * u)) / 2
		pos = arcPoint(s, a)
		if u >= 1 then
			endSwing(true) -- top of the arc: fling!
			return
		end
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(pos, pos + s.forward)
end)

-- Jump lets go (works for keyboard, gamepad and the touch jump button)
UserInputService.JumpRequest:Connect(function()
	if swing then endSwing(true) end
end)

---------------------------------------------------------------- firing
local activeTongue
local function fire()
	if tugging then return end
	local now = os.clock()
	local m = target
	-- while swinging: another knob = chain to it, anything else = let go
	if swing then
		if isKnob(m) and now - swing.started > 0.15 then
			startSwing(m :: BasePart)
		elseif now - swing.started > 0.15 then
			endSwing(true)
		end
		return
	end
	if now - lastFire < Config.COOLDOWN then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and ClientDataReady) then return end
	lastFire = now

	if isKnob(m) then
		startSwing(m :: BasePart)
		return
	end

	Sfx.Play("Thwip", 0.9 + math.random() * 0.2)
	if not m then
		-- miss: flick toward the cursor (or forward) and back
		local snap = ClientData.Get()
		local dir
		if touchOnly then
			dir = root.CFrame.LookVector
		else
			local mouse = UserInputService:GetMouseLocation()
			local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
			dir = ray.Direction
		end
		local endPos = (mouthCFrame(char) or root.CFrame).Position + dir.Unit * Config.Reach(snap.Tongue) * 0.6
		drawTongue(char, function() return endPos end, false)
		return
	end

	local stamp = workspace:GetServerTimeNow()
	local isCritter = m:GetAttribute("Type") == "Critter"
	local lastPos = basePos(m)
	local function follow()
		if m.Parent then lastPos = (m :: Model):GetPivot().Position end
		return lastPos
	end
	local handle = drawTongue(char, follow, isCritter)
	activeTongue = handle
	if isCritter then tugging = true; anneau.Visible = false end

	task.spawn(function()
		local ok, res = pcall(YoinkRemote.InvokeServer, YoinkRemote, m, stamp)
		if not ok or type(res) ~= "table" or not res.ok then
			tugging = false
			handle.Release()
			local reason = type(res) == "table" and res.reason
			if reason == "far" then popText(lastPos, "Too far!", WHITE); Sfx.Play("Fail") end
			return
		end
		if res.kind == "Bug" then
			-- quick yoinks in a row climb in pitch: slurp, slurp, SLURP
			local t = os.clock()
			combo = if t - lastBugAt < 1.6 then math.min(combo + 1, 8) else 0
			lastBugAt = t
			Sfx.Play("Slurp", 1 + combo * 0.06 + math.random() * 0.05)
			carryBack(m :: Model, handle)
			popText(lastPos, "+" .. res.gain .. " 👅", if res.gain > 1 then Color3.fromRGB(255, 222, 60) else PINK)
		else
			-- tug-of-war starts
			if res.perfect then
				popText(lastPos + Vector3.new(0, 2, 0), "PERFECT!", Color3.fromRGB(255, 222, 60))
				Sfx.Play("Perfect")
			else
				Sfx.Play("Grab")
			end
			duel.Text = (res.emoji or "🐥") .. "  vs  🐸"
			fill.Size = UDim2.fromScale(res.progress, 1)
			valeur.Text = math.floor(res.progress * 100) .. "%"
			tir.Visible = true
			highlight.Adornee = m
		end
	end)
end

TugUpdate.OnClientEvent:Connect(function(progress)
	if not tugging then return end
	TweenService:Create(fill, TweenInfo.new(0.1), { Size = UDim2.fromScale(progress, 1) }):Play()
	valeur.Text = math.floor(progress * 100) .. "%"
end)

TugEnd.OnClientEvent:Connect(function(won, catch)
	tugging = false
	tir.Visible = false
	highlight.Adornee = nil
	if activeTongue then activeTongue.Release() end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position + Vector3.new(0, 3, 0)
	if not at then return end
	if not won then
		popText(at, "It got away!", WHITE)
		Sfx.Play("Fail")
	elseif catch and catch.Full then
		popText(at, "Belly full! Visit your pond", Color3.fromRGB(255, 140, 140))
		Sfx.Play("Fail")
	else
		Sfx.Play("Catch")
	end
	-- a real catch plays the reveal (UIController listens to TugEnd too)
end)

-- hold to pull (all ages): holding any tug button taps at HOLD_TAP_RATE; mashing still works (server caps 14/s)
local held = {} -- [KeyCode | UserInputType | touch InputObject] = true
local lastTap = 0
local function isTugInput(input)
	local k, typ = input.KeyCode, input.UserInputType
	return typ == Enum.UserInputType.MouseButton1 or typ == Enum.UserInputType.Touch
		or k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.ButtonR2 or k == Enum.KeyCode.E
end
local function holdKey(input)
	if input.UserInputType == Enum.UserInputType.Touch then return input end
	if input.KeyCode ~= Enum.KeyCode.Unknown then return input.KeyCode end
	return input.UserInputType
end

local tapCount = 0
local function tugTap()
	TugTap:FireServer()
	lastTap = os.clock()
	tapCount += 1
	Sfx.Play("Pop", 1.3 + (tapCount % 4) * 0.08, 0.6)
	-- little squash on the bar so each tap feels like it did something
	tir.Barre.Size = UDim2.fromOffset(432, 44)
	TweenService:Create(tir.Barre, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(420, 40) }):Play()
end

UserInputService.InputEnded:Connect(function(input)
	if isTugInput(input) then held[holdKey(input)] = nil end
end)
UserInputService.WindowFocusReleased:Connect(function() table.clear(held) end)
RunService.Heartbeat:Connect(function()
	if tugging and next(held) and os.clock() - lastTap >= 1 / Econ.HOLD_TAP_RATE then tugTap() end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	local k, typ = input.KeyCode, input.UserInputType
	if isTugInput(input) then held[holdKey(input)] = true end
	-- a quick Jump tap can fall between frames, so catch it here too (the jump binding marks it processed)
	if swing and (k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA) and os.clock() - swing.started > 0.15 then
		endSwing(true)
		return
	end
	if tugging then
		if typ == Enum.UserInputType.MouseButton1 or typ == Enum.UserInputType.Touch
			or k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.ButtonR2 or k == Enum.KeyCode.E then
			tugTap()
		end
		return
	end
	if processed then return end
	if typ == Enum.UserInputType.MouseButton1 or k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonR2 then
		fire()
	end
end)

-- mobile YOINK button (HudMobile only shows on touch devices)
local mobile = pg:WaitForChild("HudMobile", 10)
local yoinkBtn = mobile and mobile:FindFirstChild("Yoink", true)
if yoinkBtn then
	yoinkBtn.Activated:Connect(function()
		if not tugging then fire() end -- during a tug, the touch itself counts as a tap (InputBegan)
	end)
end

-- other players' tongues
YoinkFx.OnClientEvent:Connect(function(who, pos)
	if who == player or not who.Character then return end
	drawTongue(who.Character, function() return pos end, false)
end)

local otherSwings = {}
SwingFx.OnClientEvent:Connect(function(who, knob)
	if who == player then return end
	if otherSwings[who] then otherSwings[who].Release(); otherSwings[who] = nil end
	if knob and knob.Parent and who.Character then
		otherSwings[who] = drawTongue(who.Character, function() return knob.Position end, true)
	end
end)
Players.PlayerRemoving:Connect(function(who)
	if otherSwings[who] then otherSwings[who].Release(); otherSwings[who] = nil end
end)

-- the character stops moving during a tug on the server; drop the tug UI and any swing if we respawn
player.CharacterAdded:Connect(function()
	tugging = false
	tir.Visible = false
	if swing then endSwing(false) end
end)
