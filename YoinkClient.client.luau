--[[
	YoinkClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 3: what the player feels when yoinking. The server (YoinkService) makes every decision.
	  - picks the target nearest the cursor (or nearest in front on touch) inside your reach, and outlines it
	  - Perfect Yoink ring on critters (shrinks every RING_CYCLE; click when it hugs the target)
	  - draws the tongue (yours instantly, other players' from YoinkFx)
	  - tug-of-war: tap / click / Space / A to pull, meter from TugUpdate
	2026-12-15 (owner): TAP FAST, no holding (one tap per press); harder per rarity (EconomyConfig.TugCurves). The
	  tongue shoots out, coils round what you grabbed (a local puppet copy of it) and drags it toward you as the bar
	  fills; it wriggles back when you stop tapping. A win pulls it into your mouth, then the egg hatch plays.
	  Every tongue is WavyTongue now (Blender TongueKit meshes when ReplicatedStorage.TongueKit exists).
	  - floating "+1 👅" text, bug and critter bobbing
	  - sounds (FrogSounds); the slurp climbs in pitch on quick combos; the bug rides the tongue back
	Phase 6: items are yoinkable too. The Phase 4 tongue swing was removed.
	Phase 10: NOTHING is instant: every yoink is a tug (bugs ~3 s, critters ~5 s+). CatchCinema locks the
	  camera with letterbox bars and shows your luck + the rarity tier while you pull, then plays the win
	  (egg hatch for critters, big pops for bugs and items).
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
local WavyTongue = require(ReplicatedStorage:WaitForChild("WavyTongue")) -- 2026-12-15: the one tongue for everything
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide")) -- hides the real critter while its puppet is pulled
-- 2026-12-15: pop-ups ("YOU CAN NOW BUY", banners) wait from the moment the tongue goes out, not only once the tug starts
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local Climb = require(ReplicatedStorage:WaitForChild("ClimbConfig")) -- 2026-12-15: ledge catching + line of sight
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
-- 2026-12-15: every tongue is a WavyTongue (the wiggly one from the egg lick; Blender TongueKit meshes when they
-- exist), reused from a small free list. handle.wrap = { around = fn -> CFrame, radius, height, squeeze = fn } makes it
-- coil round what it caught (the tug); handle.wiggle adds wobble (the critter struggling).
local tongueFolder = Instance.new("Folder")
tongueFolder.Name = "LocalTongues"
tongueFolder.Parent = workspace
local freeTongues = {}
local TONGUE_W = 0.42
local function getTongue()
	while #freeTongues > 0 do
		local t = table.remove(freeTongues)
		if t.kit == WavyTongue.Kit() then return t end
		t:Destroy() -- the Blender kit arrived (or left) since this one was built
	end
	return WavyTongue.new(tongueFolder, PINK, false, 8)
end
local function freeTongue(t)
	t:Hide()
	if #freeTongues < 6 then table.insert(freeTongues, t) else t:Destroy() end
end

local function drawTongue(char: Model, getTarget: () -> Vector3, holdUntilReleased: boolean)
	local tongue = getTongue()
	-- tongue skins (Robux shop): Rainbow Tongue pass / Golden (Big Frog Bundle), set by the server
	local owner = Players:GetPlayerFromCharacter(char)
	local skin = owner and owner:GetAttribute("TongueSkin") or ""
	local look = if skin ~= "" then ShopConfig.TongueSkin(skin) else nil -- Tongue Tailor skins
	local neon = look ~= nil and look.Neon == true
	tongue:SetColor(if look and look.Color then look.Color else PINK, neon)

	local t0 = os.clock()
	local releasedAt = if holdUntilReleased then nil else t0 + Config.TONGUE_OUT + 0.03
	local tipPos = (mouthCFrame(char) or CFrame.new()).Position
	local handle = { wrap = nil, wiggle = 0 }
	function handle.Release() if not releasedAt then releasedAt = os.clock() end end
	function handle.Tip() return tipPos end

	local conn
	local function stop() conn:Disconnect(); freeTongue(tongue) end
	conn = RunService.RenderStepped:Connect(function()
		local mouth = mouthCFrame(char)
		if not mouth or not char.Parent then stop() return end
		local now = os.clock()
		local back = releasedAt ~= nil and now >= releasedAt
		local reach -- 0..1 how far out the tongue is
		if back then
			reach = 1 - math.clamp((now - releasedAt) / Config.TONGUE_BACK, 0, 1)
			if reach <= 0 then stop() return end
		else
			reach = math.clamp((now - t0) / Config.TONGUE_OUT, 0, 1)
		end
		if skin == "Rainbow" then tongue:SetColor(Color3.fromHSV((now * 0.8) % 1, 0.75, 1), neon) end
		local from = mouth.Position
		local w = handle.wrap
		if w and not back and reach >= 1 then
			-- coiled round the critter: the coil follows it as it gets dragged in
			local around = w.around()
			tipPos = around.Position
			tongue:DrawWrap(from, around, w.radius, w.height, handle.width or TONGUE_W, 0.1 + handle.wiggle, now, w.squeeze())
		else
			local goal = if back and w then tipPos else getTarget() -- unwinding: shrink back from where the coil was
			local to = from:Lerp(goal, reach)
			if not (back and w) then tipPos = to end
			tongue:Draw(from, to, handle.width or TONGUE_W, (0.12 + handle.wiggle) * reach, now)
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
do -- 2026-12-23: a tablet with a mouse / trackpad aimed at the pointer even while you tap; what you play with decides now
	local function update()
		touchOnly = UserInputService.PreferredInput == Enum.PreferredInput.Touch or (UserInputService.TouchEnabled and not UserInputService.MouseEnabled)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(update)
	update()
end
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
	-- 2026-12-15 ledge catching (same rule as YoinkService.onYoink): only things on the climb ledge you stand on,
	-- and (below) only one with a clear line of sight; the others are simply not aimed at
	local standTier, standHill = Climb.StandLedge(root.Position)
	local ranked = {}
	local function consider(m: Instance, reach: number, bonus: number)
		if not Econ.ZoneOpen(snapNow, m:GetAttribute("Zone") or 1) then return end -- v163e: no aiming into locked islands
		if not Climb.LedgeOK(standTier, standHill, m:GetAttribute("ClimbTier"), m:GetAttribute("ClimbHill")) then return end
		local pos = basePos(m)
		local dist = (pos - root.Position).Magnitude
		if dist > reach then return end
		local screen, onScreen = camera:WorldToViewportPoint(pos)
		if not onScreen then return end
		local px = (Vector2.new(screen.X, screen.Y) - pointer).Magnitude
		-- mouse: must be near the cursor; touch: anything on screen, nearest wins
		local score = (if touchOnly then dist + px * 0.02 else px) + bonus
		if touchOnly or px < 160 then table.insert(ranked, { m = m, score = score, pos = pos }) end
	end
	for m in bobbers do
		if m.Parent and not m:GetAttribute("Busy") then consider(m, reach, 0) end
	end
	table.sort(ranked, function(a, b) return a.score < b.score end)
	local eye = Climb.EyeOf(root)
	for i = 1, math.min(#ranked, 6) do -- best first; skip ones behind a cliff / the hill
		local c = ranked[i]
		if Climb.ClearShot(eye, c.pos + Vector3.new(0, 0.5, 0)) then best, bestScore = c.m, c.score break end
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
			if typ == "Bug" or typ == "Item" then
				m:PivotTo(base * CFrame.new(math.sin(t * 1.3 + seed) * 0.8, math.sin(t * 3 + seed) * 0.45, math.cos(t * 1.1 + seed) * 0.8)
					* CFrame.Angles(0, t * 2 + seed, 0))
			else
				local cf = base * CFrame.Angles(0, math.sin(t * 0.8 + seed) * 0.5, math.sin(t * 4 + seed) * 0.06)
				local k = m:GetAttribute("SpawnK") -- 2026-12-22: phasing in (YoinkSpawnsClient): it floats down, turning
				if k then
					local left = (1 - k) ^ 3
					cf = CFrame.new(0, left * 2.5, 0) * cf * CFrame.Angles(0, left * math.pi, 0)
				end
				m:PivotTo(cf)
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

	-- Perfect Yoink ring over critters
	if target and target:GetAttribute("Type") == "Critter" then
		local screen = camera:WorldToViewportPoint(basePos(target))
		-- 2026-12-16: viewport px -> this gui's own space. TugMeter ignores the top bar (IgnoreGuiInset) so the old
		-- "- inset.Y" put the ring 58 px above the critter, and a notched phone also shifts the gui sideways.
		local inset = game:GetService("GuiService"):GetGuiInset()
		local origin = tugGui.AbsolutePosition + inset
		anneau.Position = UDim2.fromOffset(screen.X - origin.X, screen.Y - origin.Y)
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

---------------------------------------------------------------- the tug puppet (2026-12-15)
-- Owner: "the frog will shoot its tongue at the critter, it'll wrap around the critter, and as you get closer to
-- capturing the critter, the frog's tongue will pull the critter closer and closer towards the character".
-- A local copy of what you grabbed (the real one is hidden on your screen) sits in the tongue's coil and slides from
-- where it stood toward your frog with the bar; between server updates the bar is predicted from the tug's tap and
-- drain (sent with the Yoink result). It wriggles and leans away when you stop tapping, jerks toward you on a tap.
local activeTongue, tugTarget
local consigne = tir:FindFirstChild("Consigne")
local consigneScale = consigne and (consigne:FindFirstChildOfClass("UIScale") or Instance.new("UIScale"))
if consigneScale then consigneScale.Parent = consigne end
local puppet = nil -- { real, clone, base, center, size, scale, shown, goal, tap, drain, honey, lastTap, jerk, struggle }

local function startPuppet(m: Instance, res, handle)
	if not (m:IsA("Model") and m.Parent) then return nil end
	local ok, clone = pcall(function() return m:Clone() end)
	if not ok or not clone then return nil end
	CollectionService:RemoveTag(clone, "Yoinkable")
	CollectionService:RemoveTag(clone, "CritterTag")
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false end
	end
	local base = (m :: Model):GetPivot()
	clone:PivotTo(base)
	clone.Parent = tongueFolder
	LocalHide.HideTree(m, "TugPuppet")
	-- its real size (size tier / mutation scale included), from the parts you can see (no invisible hitboxes),
	-- measured in its own frame so a long critter turned sideways isn't counted as wide
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			local h = d.Size / 2
			for _, c in { Vector3.new(1, 1, 1), Vector3.new(1, 1, -1), Vector3.new(1, -1, 1), Vector3.new(1, -1, -1),
				Vector3.new(-1, 1, 1), Vector3.new(-1, 1, -1), Vector3.new(-1, -1, 1), Vector3.new(-1, -1, -1) } do
				local q = base:PointToObjectSpace(d.CFrame * (h * c))
				lo, hi = lo:Min(q), hi:Max(q)
			end
		end
	end
	local center, size
	if lo.X < math.huge then
		center, size = (lo + hi) / 2, hi - lo
	else
		local bcf, bsize = clone:GetBoundingBox()
		center, size = base:PointToObjectSpace(bcf.Position), bsize
	end
	local p = {
		real = m, clone = clone, base = base, center = center, size = size,
		scale = clone:GetScale(), shown = tonumber(res.progress) or 0.35, goal = tonumber(res.progress) or 0.35,
		tap = tonumber(res.tap) or 0.03, drain = tonumber(res.drain) or 0.07, honey = res.honey == true,
		start = tonumber(res.progress) or 0.35, lastTap = os.clock(), jerk = 0, struggle = 0,
	}
	puppet = p
	-- 2026-12-15 (owner: "make sure the tongue that wraps around it expands"): the coil hugs the whole body, so a
	-- bigger (rarer, mutated) critter gets a wider coil and more coils up its height; it moves with the critter
	-- 2026-12-17 (owner: "decrease the size of tongue when wrapping things"): the coil hugs the body's narrow side,
	-- not the widest span (wings, tails and horns made it huge), and climbs about half the height
	local radius = math.min(size.X, size.Z) * 0.5 * 0.85 + 0.06
	handle.wrap = {
		around = function()
			local pv = clone:GetPivot()
			local _, yaw = pv:ToEulerAnglesYXZ()
			return CFrame.new(pv * p.center) * CFrame.Angles(0, yaw, 0)
		end,
		radius = radius,
		height = math.max(size.Y * 0.5, 0.4),
		squeeze = function() return math.clamp(p.shown, 0, 1) end,
	}
	handle.width = TONGUE_W * math.clamp(math.sqrt(radius), 1, 1.15) -- a fatter tongue for a big catch
	return clone
end

RunService.RenderStepped:Connect(function(dt)
	local p = puppet
	if not (p and p.clone.Parent) then return end
	local now = os.clock()
	if p.honey then p.goal += dt * Config.HONEY_FILL else p.goal -= p.drain * dt end
	p.goal = math.clamp(p.goal, 0, 1)
	p.shown += (p.goal - p.shown) * (1 - math.exp(-dt * 14))
	-- it fights back when you stop tapping
	local slipping = not p.honey and now - p.lastTap > 0.3
	p.struggle += ((if slipping then 1 else 0.15) - p.struggle) * (1 - math.exp(-dt * 6))
	p.jerk = math.max(0, p.jerk - dt * 6)
	if activeTongue then activeTongue.wiggle = 0.05 + p.struggle * 0.3 + p.jerk * 0.1 end
	fill.Size = UDim2.fromScale(math.clamp(p.shown, 0, 1), 1)
	valeur.Text = math.floor(math.clamp(p.shown, 0, 1) * 100) .. "%"
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local basePos = p.base.Position
	local flat = Vector3.new(root.Position.X - basePos.X, 0, root.Position.Z - basePos.Z)
	local dist = flat.Magnitude
	local dir = if dist > 0.1 then flat / dist else Vector3.zAxis
	local travel = math.max(dist - (2.2 + math.max(p.size.X, p.size.Z) * 0.5), 0) -- stops just in front of your mouth
	-- where it stood at the start of the fight, right in front of you at 100%; slides back if the bar drops
	local k = math.clamp((p.shown - p.start) / math.max(1 - p.start, 0.05), 0, 1)
	local pos = basePos + dir * (travel * k + p.jerk * 0.3 - p.struggle * 0.15 * (1 + math.sin(now * 13)))
		+ Vector3.new(0, math.sin(k * math.pi) * 0.5 + math.abs(math.sin(now * 11)) * 0.3 * p.struggle, 0)
	-- turns to face you as it's dragged; wriggles side to side, leans back when slipping, tips toward you on a tap
	local rot = p.base.Rotation:Lerp(CFrame.lookAt(Vector3.zero, dir).Rotation, k * 0.7)
	local axis = dir:Cross(Vector3.yAxis)
	local lean = -0.3 * p.jerk + 0.18 * p.struggle
	rot = CFrame.fromAxisAngle(if axis.Magnitude > 0.01 then axis.Unit else Vector3.xAxis, lean)
		* CFrame.Angles(0, math.sin(now * 17) * 0.35 * p.struggle, 0) * rot
	p.clone:PivotTo(CFrame.new(pos) * rot)
end)

-- the end of the tug: a win drags it into your mouth (~0.3 s), a loss springs it back to where it stood
local function endPuppet(p, won: boolean, handle)
	local from = p.clone:GetPivot()
	local dur = if won then 0.3 else 0.25
	local t0 = os.clock()
	while p.clone.Parent do
		local a = math.min(1, (os.clock() - t0) / dur)
		if won then
			local mouth = mouthCFrame(player.Character)
			local to = if mouth then mouth.Position else from.Position
			p.clone:PivotTo(CFrame.new(from.Position:Lerp(to, a * a)) * from.Rotation)
			pcall(function() p.clone:ScaleTo(p.scale * math.max(1 - a * 0.85, 0.05)) end)
		else
			p.clone:PivotTo(from:Lerp(p.base, 1 - (1 - a) ^ 3))
		end
		if a >= 1 then break end
		task.wait()
	end
	if handle then handle.Release() end
	p.clone:Destroy()
	LocalHide.Release("TugPuppet")
end

---------------------------------------------------------------- firing
local function fire()
	if tugging or Cinema.Busy() or menuOpen() then return end
	if player:GetAttribute("GrappleUI") then return end -- 2026-12-15: the grapple ring / climb owns the click (GrappleClient)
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
	Notify.SetHold("Tongue", true)
	anneau.Visible = false

	task.spawn(function()
		-- 2026-12-15 per-player spawns: the model is built on this client only, so send its Id (YoinkSpawnsClient)
		local ok, res = pcall(YoinkRemote.InvokeServer, YoinkRemote, m:GetAttribute("Id"), stamp)
		if not ok or type(res) ~= "table" or not res.ok then
			tugging = false
			Notify.SetHold("Tongue", false)
			handle.Release()
			local reason = type(res) == "table" and res.reason
			if reason == "far" then popText(lastPos, "Too far!", WHITE); Sfx.Play("Fail") end
			if reason == "gym" then popText(lastPos, "No catching critters in the gym!", WHITE); Sfx.Play("Fail") end -- v159
			if reason == "locked" then popText(lastPos, "Unlock this island first!", WHITE); Sfx.Play("Fail") end -- v163e
			if reason == "moving" then popText(lastPos, "Hold still, try again!", WHITE) end -- 2026-12-17 server move check
			return
		end
		-- tug-of-war starts (bugs, items and critters alike)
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
		-- 2026-12-15: TAP FAST (no holding); rarer = the prompt asks for faster tapping
		local rate = tonumber(res.rate) or 6
		duel.Text = (res.emoji or "🐥") .. "  vs  🐸"
		if consigne then
			consigne.Text = if res.honey then "🍯 STICKY HONEY!" elseif rate >= 8.5 then "TAP SUPER FAST!!!" elseif rate >= 7.5 then "TAP REALLY FAST!!" elseif rate >= 6.5 then "TAP FAST!" else "TAP TAP TAP!"
		end
		fill.Size = UDim2.fromScale(res.progress, 1)
		valeur.Text = math.floor(res.progress * 100) .. "%"
		tir.Visible = true
		-- the tongue coils round a local copy of it and drags that toward you (the real one hides on your screen)
		local pup = if tugging then startPuppet(m, res, handle) else nil
		highlight.Adornee = pup or m
		Cinema.BeginTug(res, pup or m)
	end)
end

TugUpdate.OnClientEvent:Connect(function(progress)
	if not tugging then return end
	local p = puppet
	if p then
		-- the server is the judge; it's about a ping behind our last taps, so meet it halfway (no jumps back)
		p.goal += (progress - p.goal) * 0.5
		return
	end
	TweenService:Create(fill, TweenInfo.new(0.1), { Size = UDim2.fromScale(progress, 1) }):Play()
	valeur.Text = math.floor(progress * 100) .. "%"
end)

TugEnd.OnClientEvent:Connect(function(won, catch)
	tir.Visible = false
	highlight.Adornee = nil
	local handle, p = activeTongue, puppet
	activeTongue, puppet = nil, nil
	if p then
		-- 2026-12-15: the coiled tongue yanks it into your mouth (or it springs back), THEN the hatch plays
		endPuppet(p, won == true, handle)
	elseif handle then
		handle.Release()
		-- small things ride the tongue back into your mouth
		local t = type(catch) == "table" and catch.Type
		if won and tugTarget and tugTarget.Parent and (t == "Bug" or t == "Item") then
			carryBack(tugTarget :: Model, handle)
		end
	end
	tugging = false
	tugTarget = nil
	Cinema.EndTug(won, catch) -- (a win starts the hatch, which keeps the "Catch" hold on)
	Notify.SetHold("Tongue", false)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position + Vector3.new(0, 3, 0)
	if not at then return end
	if not won then
		-- 2026-12-17: a lost tutorial tug (YoinkService sends { Retry = true }) coaches instead of scolding
		popText(at, if type(catch) == "table" and catch.Retry then "Try again! Tap fast!" else "It got away!", WHITE)
		Sfx.Play("Fail")
	elseif catch and catch.Full then
		popText(at, "Inventory full! Place or sell some", Color3.fromRGB(255, 140, 140))
		Sfx.Play("Fail")
	elseif type(catch) == "table" and catch.Type == "Bug" then
		-- quick catches in a row climb in pitch: slurp, slurp, SLURP
		local t = os.clock()
		combo = if t - lastBugAt < 8 then math.min(combo + 1, 8) else 0
		lastBugAt = t
		Sfx.Play("Slurp", 1 + combo * 0.06 + math.random() * 0.05)
		-- 2026-12-17 (playtest): Common / Uncommon bugs have no egg show (CatchCinema.QuickBug), just this "+N" pop
		if Cinema.QuickBug(catch) and catch.Gain then
			popText(at + Vector3.new(0, 1, 0), "+" .. tostring(catch.Gain) .. " 👅", PINK)
			Sfx.Play("Pop", 1.3 + combo * 0.05, 0.5)
		end
	else
		Sfx.Play("Slurp", 1.1)
	end
end)

-- 2026-12-15 (owner: "remove the ability to hold down and just capture the critter ... you have to tap rapidly"):
-- every PRESS is one tap (click, touch anywhere, Space, E, A, R2); holding does nothing more. The server counts them
-- (max 14 a second) and decides the fight.
local tapCount = 0
local function tugTap()
	TugTap:FireServer()
	Cinema.Shake()
	tapCount += 1
	local prog = 0.5
	local p = puppet
	if p then
		p.goal = math.min(1, p.goal + p.tap) -- predicted; TugUpdate corrects it
		p.lastTap = os.clock()
		p.jerk = 1
		prog = math.clamp(p.shown, 0, 1)
	end
	-- the pop climbs in pitch as you get closer to winning
	Sfx.Play("Pop", 1.1 + prog * 0.6 + (tapCount % 3) * 0.04, 0.6)
	-- little squash on the bar and a bounce on TAP! so each tap feels like it did something
	tir.Barre.Size = UDim2.fromOffset(432, 44)
	TweenService:Create(tir.Barre, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(420, 40) }):Play()
	if consigneScale then
		consigneScale.Scale = 1.25
		TweenService:Create(consigneScale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	local k, typ = input.KeyCode, input.UserInputType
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
	if puppet then
		puppet.clone:Destroy()
		puppet = nil
		LocalHide.Release("TugPuppet")
	end
	Cinema.EndTug(false, nil)
	Notify.SetHold("Tongue", false)
end)
