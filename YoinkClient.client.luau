--[[
	YoinkClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 3: what the player feels when yoinking. The server (YoinkService) makes every decision.
	  - picks the target nearest the cursor (or nearest in front on touch) inside your reach, and outlines it
	  - Perfect Yoink ring on critters (shrinks every RING_CYCLE; click when it hugs the target)
	  - draws the tongue (yours instantly, other players' from YoinkFx)
	  - tug-of-war: tap / click / Space / A to pull, meter from TugUpdate
	  - floating "+1 👅" text, bug and critter bobbing
	  - sounds (FrogSounds); the slurp climbs in pitch on quick combos; the bug rides the tongue back
	Phase 6: decor, Blooms (on giant flowers) and items are yoinkable too.
	  The Phase 4 tongue swing was removed (the giant flowers grow Blooms instead).
	Phase 10: NOTHING is instant: every yoink is a tug (bugs ~3 s, critters ~5 s+). CatchCinema locks the
	  camera with letterbox bars and shows your luck + the rarity tier while you pull, then plays the win
	  (egg hatch for critters, growing sprout for decor, big pops for bugs and items).
	Inputs: left click, E, gamepad R2, the mobile YOINK button.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local ShopConfig = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema"))
local FxLayers = require(ReplicatedStorage:WaitForChild("FxLayers")) -- v161: layered hit effects
local Pool = require(ReplicatedStorage:WaitForChild("Pool")) -- v162t: reuse the tongue + pop text instead of new ones every yoink
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local YoinkRemote = remotes:WaitForChild("Yoink")
local TugTap = remotes:WaitForChild("TugTap")
local TugUpdate = remotes:WaitForChild("TugUpdate")
local TugEnd = remotes:WaitForChild("TugEnd")
local YoinkFx = remotes:WaitForChild("YoinkFx")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
-- session 35: no fights while a menu is open (a click "through" the window used to start a tug; the catch
-- cinematic and the menu then both hid/restored the HUD and the blur stayed on)
local function menuOpen(): boolean
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled then
			if g.Name == "PortalPicker" or g.Name == "ConfirmBox" then return true end
			if g.Name:match("^Menu") then
				local f = g:FindFirstChild("Fenetre")
				if not f or f.Visible then return true end
			end
		end
	end
	local blur = game:GetService("Lighting"):FindFirstChild("Flou_Menu")
	return blur ~= nil and blur.Size > 1
end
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

-- v162t: pop-up texts come from a pool (built once, reused)
local textPool = Pool.new(function()
	local anchor = Instance.new("Part")
	anchor.Name = "PopText"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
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
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(25, 15, 35)
	s.Parent = t
	t.Parent = bb
	return anchor
end, function(anchor)
	local bb = anchor.BillboardGui
	bb.StudsOffset = Vector3.zero
	bb.TextLabel.TextTransparency = 0
	bb.TextLabel.UIStroke.Transparency = 0
end, 12)

local function popText(worldPos: Vector3, text: string, color: Color3)
	local anchor = textPool:Get()
	local bb = anchor.BillboardGui
	local t = bb.TextLabel
	local s = t.UIStroke
	t.Text = text
	t.TextColor3 = color
	anchor.CFrame = CFrame.new(worldPos)
	anchor.Parent = workspace
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	textPool:ReleaseAfter(anchor, 1)
end

---------------------------------------------------------------- the tongue
-- returns a handle: :Release() retracts it, :Tip() is where the tip is now; follows the mouth while it's out
-- v162t: the tongue and its tip are pooled (every yoink reuses them instead of making + destroying parts)
local function tonguePart(name, shape, size)
	return function()
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		return p
	end
end
local tonguePool = Pool.new(tonguePart("Tongue", Enum.PartType.Block, Vector3.new(0.38, 0.38, 0.1)), nil, 6)
local tipPool = Pool.new(tonguePart("TongueTip", Enum.PartType.Ball, Vector3.new(0.8, 0.8, 0.8)), nil, 6)

local function drawTongue(char: Model, getTarget: () -> Vector3, holdUntilReleased: boolean)
	local tongue = tonguePool:Get()
	-- tongue skins (Robux shop): Rainbow Tongue pass / Golden (Big Frog Bundle), set by the server
	local owner = Players:GetPlayerFromCharacter(char)
	local skin = owner and owner:GetAttribute("TongueSkin") or ""
	local look = if skin ~= "" then ShopConfig.TongueSkin(skin) else nil -- Tongue Tailor skins
	tongue.Color = if look then look.Color else PINK
	tongue.Material = if look and look.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	tongue.Size = Vector3.new(0.38, 0.38, 0.1)
	local tip = tipPool:Get()
	tip.Color, tip.Material = tongue.Color, tongue.Material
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
			conn:Disconnect(); tonguePool:Release(tongue); tipPool:Release(tip); return
		end
		local now = os.clock()
		local reach -- 0..1 how far out the tongue is
		if releasedAt and now >= releasedAt then
			reach = 1 - math.clamp((now - releasedAt) / Config.TONGUE_BACK, 0, 1)
			if reach <= 0 then conn:Disconnect(); tonguePool:Release(tongue); tipPool:Release(tip); return end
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
		if skin == "Rainbow" then
			tongue.Color = Color3.fromHSV((now * 0.8) % 1, 0.75, 1)
			tip.Color = Color3.fromHSV((now * 0.8 + 0.15) % 1, 0.75, 1)
		end
	end)
	return handle
end

-- a local copy of a yoinked bug rides the tongue tip back into the mouth: no spinning (flower stems
-- looked like whirling sticks), it faces you, hops a little and squashes into your mouth at the end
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
	local dur = Config.TONGUE_OUT + Config.TONGUE_BACK + 0.05
	local startRot = copy:GetPivot().Rotation
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = (os.clock() - t0) / dur
		if a >= 1 or not copy.Parent then conn:Disconnect(); copy:Destroy(); return end
		local tip = handle.Tip()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local rot = startRot
		if root then
			local flat = Vector3.new(root.Position.X - tip.X, 0, root.Position.Z - tip.Z)
			if flat.Magnitude > 0.1 then rot = CFrame.lookAt(Vector3.zero, flat.Unit).Rotation end
		end
		local hop = math.sin(a * math.pi) * 0.6
		copy:PivotTo(CFrame.new(tip + Vector3.new(0, hop, 0)) * rot)
		local squash = if a < 0.7 then 1 else 1 - (a - 0.7) / 0.3 * 0.9
		pcall(function() copy:ScaleTo(math.max(squash, 0.05)) end)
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

local target: Instance? = nil -- a Yoinkable model
local tugging = false
local lastFire = 0
local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local combo, lastBugAt = 0, 0

local function basePos(m: Instance): Vector3
	if m:IsA("BasePart") then return m.Position end
	local base = m:GetAttribute("Base")
	return if typeof(base) == "CFrame" then base.Position else (m :: Model):GetPivot().Position
end

local function pickTarget(root: BasePart, reach: number): Instance?
	local best, bestScore = nil, math.huge
	local pointer = if touchOnly then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
	local snapNow = ClientData.Get()
	local function consider(m: Instance, reach: number, bonus: number)
		if not Econ.ZoneOpen(snapNow, m:GetAttribute("Zone") or 1) then return end -- v163e: no aiming into locked islands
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
	for m in bobbers do
		if m.Parent and not m:GetAttribute("Busy") then consider(m, reach, 0) end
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
			local typ = m:GetAttribute("Type")
			if typ == "Bug" or typ == "Item" or (typ == "Decor" and not m:GetAttribute("Bloom")) then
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
	if tugging or Cinema.Busy() or menuOpen() or not root or not snap then
		if not tugging then highlight.Adornee = nil end
		anneau.Visible = false
		return
	end
	target = pickTarget(root, Econ.ReachOf(snap)) -- tongue length + Stickiness
	highlight.Adornee = target

	-- Perfect Yoink ring over critters and decor
	if target and (target:GetAttribute("Type") == "Critter" or target:GetAttribute("Type") == "Decor") then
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

---------------------------------------------------------------- firing
local activeTongue, tugTarget
local function fire()
	if tugging or Cinema.Busy() or menuOpen() then return end
	-- v162f (owner: "make it so you cant lick a critter while in the lolligym"): no yoinks while training on the pad
	local gymHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if gymHum and gymHum:GetAttribute("GymFrozen") then return end
	local now = os.clock()
	local m = target
	if now - lastFire < (if ClientDataReady then Econ.StatValue(ClientData.Get(), "TongueSpeed") else Config.COOLDOWN) then return end -- Tongue Speed stat
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and ClientDataReady) then return end
	lastFire = now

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
		local endPos = (mouthCFrame(char) or root.CFrame).Position + dir.Unit * Econ.ReachOf(snap) * 0.6
		drawTongue(char, function() return endPos end, false)
		return
	end

	local stamp = workspace:GetServerTimeNow()
	local lastPos = basePos(m)
	local function follow()
		if m.Parent then lastPos = (m :: Model):GetPivot().Position end
		return lastPos
	end
	local handle = drawTongue(char, follow, true) -- everything is a tug now: the tongue stays stuck on
	activeTongue = handle
	tugTarget = m
	tugging = true
	anneau.Visible = false

	task.spawn(function()
		local ok, res = pcall(YoinkRemote.InvokeServer, YoinkRemote, m, stamp)
		if not ok or type(res) ~= "table" or not res.ok then
			tugging = false
			handle.Release()
			local reason = type(res) == "table" and res.reason
			if reason == "far" then popText(lastPos, "Too far!", WHITE); Sfx.Play("Fail") end
			if reason == "gym" then popText(lastPos, "No catching critters in the gym!", WHITE); Sfx.Play("Fail") end -- v159
			if reason == "locked" then popText(lastPos, "Unlock this island first!", WHITE); Sfx.Play("Fail") end -- v163e
			return
		end
		-- tug-of-war starts (bugs, items, decor and critters alike)
		if res.perfect then
			popText(lastPos + Vector3.new(0, 2, 0), "PERFECT!", Color3.fromRGB(255, 222, 60))
			Sfx.Play("Perfect")
		else
			Sfx.Play("Grab")
		end
		-- v161: a layered hit where the tongue sticks (core, body, dark twin, streaks, ground ring, debris, smoke, light)
		local root2 = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local back = if root2 then (root2.Position - lastPos) else Vector3.yAxis
		FxLayers.Burst(lastPos, { color = if res.perfect then Color3.fromRGB(255, 222, 60) else Color3.fromRGB(255, 130, 175), size = if res.perfect then 3.2 else 2.4,
			dir = (if back.Magnitude > 0.1 then back.Unit else Vector3.zero) + Vector3.yAxis, count = if res.perfect then 1.4 else 0.8 })
		duel.Text = (res.emoji or "🐥") .. "  vs  🐸   HOLD TO PULL!"
		fill.Size = UDim2.fromScale(res.progress, 1)
		valeur.Text = math.floor(res.progress * 100) .. "%"
		tir.Visible = true
		highlight.Adornee = m
		Cinema.BeginTug(res, m)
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
	if activeTongue then
		activeTongue.Release()
		-- small things ride the tongue back into your mouth
		local t = type(catch) == "table" and catch.Type
		if won and tugTarget and tugTarget.Parent and (t == "Bug" or t == "Item" or t == "Decor") then
			carryBack(tugTarget :: Model, activeTongue)
		end
	end
	tugTarget = nil
	Cinema.EndTug(won, catch)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position + Vector3.new(0, 3, 0)
	if not at then return end
	if not won then
		popText(at, "It got away!", WHITE)
		Sfx.Play("Fail")
	elseif catch and catch.Full then
		popText(at, "Belly full! Visit your pond", Color3.fromRGB(255, 140, 140))
		Sfx.Play("Fail")
	elseif type(catch) == "table" and catch.Type == "Bug" then
		-- quick catches in a row climb in pitch: slurp, slurp, SLURP
		local t = os.clock()
		combo = if t - lastBugAt < 8 then math.min(combo + 1, 8) else 0
		lastBugAt = t
		Sfx.Play("Slurp", 1 + combo * 0.06 + math.random() * 0.05)
	else
		Sfx.Play("Slurp", 1.1)
	end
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
	Cinema.Shake()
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
		if not tugging and not Cinema.Busy() then fire() end -- during a tug, the touch itself counts as a tap (InputBegan)
	end)
end

-- other players' tongues, and the Magnet Moth's auto-yoinks (gain is set: it's our own frog)
YoinkFx.OnClientEvent:Connect(function(who, pos, gain)
	if not who.Character then return end
	if who == player and not gain then return end
	drawTongue(who.Character, function() return pos end, false)
	if who == player and gain then
		Sfx.Play("Slurp", 1.1 + math.random() * 0.1, 0.5)
		popText(pos, "+" .. gain .. " 👅 🧲", PINK)
	end
end)

-- the character stops moving during a tug on the server; drop the tug UI if we respawn
player.CharacterAdded:Connect(function()
	tugging = false
	tir.Visible = false
	tugTarget = nil
	Cinema.EndTug(false, nil)
end)
