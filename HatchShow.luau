--[[
	HatchShow (ReplicatedStorage.HatchShow, ModuleScript, client only), 2026-12-16
	The egg opening, from the egg falling out of the sky to the critter standing on screen. CatchCinema owns the HUD, the
	letterbox and the camera lock and calls HatchShow.Run(catch, host); effects come from HatchFx.
	Owner (2026-12-16): "make the animation significantly more extravagant, smooth, and well animated ... as you get a
	higher rarity egg or mutation, make the animation more extravagant ... condense it a little bit so that the animal has
	more room and you can actually see it". Research + beat sheet: References/2026-12-16 Egg Opening Research.

	THE BEATS (each is one function, run in this order by `run`):
	  arrive   it falls, hits, squashes, hops once, settles; the odds appear
	  grow     one step per size (and one for the mutation): lick, rattle, crack, GROW, the word, the odds count up
	  charge   heartbeats that speed up, light sucked in, cracks; rare ones climb through the rarity colours
	  hush     everything holds its breath (very rare ones play dead)
	  boss     1 in 15M or rarer: the Cosmic Frog (1 in 30M+: the Amphibian Emperor) does charge + hush instead
	           (BossFrogScene.Play; 2026-12-22, they replace the Titan Toad, which played from 1 in 7.5M)
	  burst    hit-stop with light between the shell plates, then it blows; the rarest collapse and go off AGAIN
	  present  black shape, then the real animal in its real shading; the labels
	  reroll   1 egg in 10 (the server decides: catch.Reroll) rerolls to a rarer mutation right after the reveal
	LEVEL 0..10 decides how much of it you get (HatchShow.Level: rarity + mutation rank + total odds). ADDS lists what each
	level brings in NEW; LEVELS holds the lengths.
	The animal must always be readable: its look is CritterModels.ApplyMutation, `clearer` helps the dark and the
	see-through ones, and everything in `present` stays behind it or beside it.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView"))
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))
local StageClear = require(ReplicatedStorage:WaitForChild("StageClear")) -- makes room in the map for the show
local EggModels = require(ReplicatedStorage:WaitForChild("EggModels"))
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))
local WavyTongue = require(ReplicatedStorage:WaitForChild("WavyTongue"))
local FxLayers = require(ReplicatedStorage:WaitForChild("FxLayers")) -- v161: hits built in 8 layers
local HatchFx = require(ReplicatedStorage:WaitForChild("HatchFx"))

local HatchShow = {}

local player = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local TAU = math.pi * 2
local ABORT = {} -- thrown inside a beat when the scene was torn down
local Spring, StepSpring = HatchFx.Spring, HatchFx.StepSpring

---------------------------------------------------------------- how big a show
-- charge = build-up before the burst, hush = the held breath, hold = hit-stop, shape = black silhouette (seconds)
local LEVELS = {
	[0] = { charge = 1.9, hush = 0, hold = 0.05, shape = 0 },
	{ charge = 2.2, hush = 0.1, hold = 0.06, shape = 0 },
	{ charge = 2.5, hush = 0.15, hold = 0.07, shape = 0.45 },
	{ charge = 3.0, hush = 0.2, hold = 0.08, shape = 0.6 },
	{ charge = 3.6, hush = 0.25, hold = 0.1, shape = 0.7 },
	{ charge = 4.4, hush = 0.35, hold = 0.12, shape = 0.8 },
	{ charge = 4.8, hush = 0.4, hold = 0.13, shape = 0.85 },
	{ charge = 5.2, hush = 1.2, hold = 0.15, shape = 0.95 },
	{ charge = 5.8, hush = 1.3, hold = 0.17, shape = 1 },
	{ charge = 6.4, hush = 1.4, hold = 0.19, shape = 1.1 },
	{ charge = 5.8, hush = 1.3, hold = 0.22, shape = 1.3 }, -- 10 = a boss (Cosmic Frog / Amphibian Emperor)
}
-- the level each thing first shows up at
local ADDS = {
	confetti = 1, orbit = 2, heart = 2, column = 3, pebbles = 3, crystals = 4, streams = 4, slowmo = 4,
	night = 5, ladder = 5, comets = 6, bolts = 6, stars = 7, rune = 7, playDead = 7, fireworks = 8, aurora = 8, nova = 9,
}
HatchShow.LEVELS, HatchShow.ADDS = LEVELS, ADDS
-- 2026-12-19 (owner: "make left click 1.25x speed of the animation"): a click / tap / Space / A no longer skips the
-- build-up; it plays it at FAST_SPEED (never more, however often you click or how long you hold) up to the reveal.
-- FAST_AFTER: a tap left over from the tug doesn't count.
local FAST_SPEED, FAST_AFTER = 1.25, 0.35
local function speedOf(S): number
	return if S.fast and not S.revealing then FAST_SPEED else 1
end
local BIG_SIZES = { Giant = true, Massive = true, Colossal = true, Titanic = true }

-- Rarity counts most, then the mutation's RANK (1..50, so rank 45 is worth about four rarities and rank 1 almost
-- nothing), then the total odds. 10 is only for the bosses' catches.
-- 2026-12-22 (owner: "For things rarer then 1/15mill ... add a cosmic frog. For things rarer then 1/30 mill ... create
-- the amphibian emperor"): which boss opens an egg of these final odds, or nil
local COSMIC_ONE_IN, EMPEROR_ONE_IN = 15_000_000, 30_000_000
HatchShow.COSMIC_ONE_IN, HatchShow.EMPEROR_ONE_IN = COSMIC_ONE_IN, EMPEROR_ONE_IN
function HatchShow.Boss(oneIn: number?): string?
	local odds = tonumber(oneIn) or 0
	return if odds >= EMPEROR_ONE_IN then "Emperor" elseif odds >= COSMIC_ONE_IN then "Cosmic" else nil
end
function HatchShow.Level(rarity: string?, mutation: string?, size: string?, oneIn: number?): number
	local odds = math.max(tonumber(oneIn) or 1, 1)
	if HatchShow.Boss(odds) then return 10 end
	local tier = (table.find(Config.RARITY_ORDER, rarity or "Common") or 1) - 1
	local rank = mutation and Config.MutationRank[mutation] or 0
	local x = 1.1 * tier + 0.098 * rank + 0.5 * math.log10(odds) + (if BIG_SIZES[size or ""] then 1 else 0) + 0.25
	return math.clamp(math.floor(x), 0, 9)
end

---------------------------------------------------------------- looks
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 240, 90)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(80, 200, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(170, 110, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 110, 200)),
})
local function two(a, b) return ColorSequence.new(a, b) end
-- the size words while the egg grows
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
local ITEM_LINES = {
	LuckyClover = "x2 MUTATION LUCK", SpeedyFly = "SUPER SPEED", MagnetMoth = "AUTO-TUGS BUGS",
	StickyHoney = "NEXT CATCH WINS ITSELF",
}
local GREEN = Color3.fromRGB(110, 235, 80)
local GOLD = Color3.fromRGB(255, 220, 80)

local function rarityColor(r: string?): Color3 return Config.RARITY_COLORS[r or "Common"] or WHITE end
local function lum(c: Color3): number return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B end
-- dark mutation colours (Void, Shadow) would vanish as text or light
local function bright(c: Color3): Color3
	local l = lum(c)
	return if l < 0.5 then c:Lerp(WHITE, (0.5 - l) / (1 - l)) else c
end
local function reducedMotion(): boolean
	local ok, on = pcall(function() return GuiService.ReducedMotionEnabled end)
	return ok and on == true
end

---------------------------------------------------------------- the animal
-- it looks like the one in your pond: every mutation's look is CritterModels.ApplyMutation. Only on this stage, an animal
-- that MEASURES as hard to see gets a little help (glow mutations never do, they're shaded already):
--   body hardly lighter than its own eyes, or than the night sheet behind it -> the same colour, just light enough
--   more see-through than MAX_CLEAR -> MAX_CLEAR, so the stage doesn't shine through it
local SEE_RATIO = 2.2 -- contrast ratio (WCAG formula): under about 2 you can't make out the eyes
local MAX_CLEAR = 0.2
local function linear(x: number): number return if x <= 0.04045 then x / 12.92 else ((x + 0.055) / 1.055) ^ 2.4 end
local function luminance(c: Color3): number return 0.2126 * linear(c.R) + 0.7152 * linear(c.G) + 0.0722 * linear(c.B) end
local function times(c: Color3, k: number): Color3 return Color3.new(math.min(c.R * k, 1), math.min(c.G * k, 1), math.min(c.B * k, 1)) end
-- the night sheet's colour behind the animal (levels 5+)
local function nightColor(c: Color3): Color3
	local hue, sat = c:ToHSV()
	return Color3.fromHSV(hue, math.min(sat, 0.6), 0.1)
end
-- the typical body part's colour (half the surface is darker): an average would be lifted by a few small white bits
local function typicalColor(body: { { p: BasePart, area: number } }, total: number): Color3
	table.sort(body, function(a, b) return luminance(a.p.Color) < luminance(b.p.Color) end)
	local seen = 0
	for _, b in body do
		seen += b.area
		if seen >= total / 2 then return b.p.Color end
	end
	return body[#body].p.Color
end
local function clearer(prize: Model, mutation: string?, night: Color3?)
	if not mutation or CritterModels.IsGlow(mutation) then return end
	local body, total, clear, darkest = {}, 0, 0, if night then luminance(night) else 0
	for _, p in prize:GetDescendants() do
		if not p:IsA("BasePart") or p.Transparency >= 1 then continue end
		if CritterModels.IsFace(p) then
			if p.Name:find("Eye") or p.Name:find("Pupil") then
				local y = luminance(p.Color)
				if y < 0.1 then darkest = math.max(darkest, y) end -- the dark of the eye, not its white or its shine
			end
			continue
		end
		local s = p.Size
		local area = s.X * s.Y + s.Y * s.Z + s.X * s.Z
		table.insert(body, { p = p, area = area })
		total += area
		clear += area * p.Transparency
	end
	if total == 0 then return end
	local typical = typicalColor(body, total)
	local goal = (darkest + 0.05) * SEE_RATIO - 0.05
	if luminance(typical) < goal then
		local lo, hi = 1, 8
		for _ = 1, 12 do
			local mid = (lo + hi) / 2
			if luminance(times(typical, mid)) < goal then lo = mid else hi = mid end
		end
		for _, b in body do b.p.Color = times(b.p.Color, hi) end
	end
	if clear / total > MAX_CLEAR then
		for _, b in body do b.p.Transparency = math.min(b.p.Transparency, MAX_CLEAR) end
	end
end
-- the outline by day (levels 0-4; owner 2026-12-16): most animals are about as bright as the ground behind them, so they
-- get a dark line in their own hue, like the rest of the game's outlined look. At night the pale line stays.
local INK_CLEAR = 0.1 -- its transparency
local function inkColor(prize: Model, mutColor: Color3?): Color3
	local c = mutColor
	if not c then
		local body, total = {}, 0
		for _, p in prize:GetDescendants() do
			if not p:IsA("BasePart") or p.Transparency >= 1 or CritterModels.IsFace(p) then continue end
			local s = p.Size
			local area = s.X * s.Y + s.Y * s.Z + s.X * s.Z
			table.insert(body, { p = p, area = area })
			total += area
		end
		c = if total > 0 then typicalColor(body, total) else WHITE
	end
	local hue, sat = (c :: Color3):ToHSV()
	return Color3.fromHSV(hue, math.min(sat * 1.2, 0.85), 0.2)
end
HatchShow._clearer, HatchShow._nightColor, HatchShow._inkColor, HatchShow._INK_CLEAR = clearer, nightColor, inkColor, INK_CLEAR -- for tests

local function buildPrize(catch, kind: string, cf: CFrame): Model?
	local ok, m = pcall(function()
		if catch.Type == "Critter" then
			return CritterModels.Build(kind, cf, { mutation = catch.Mutation })
		elseif catch.Type == "Item" then
			return CritterModels.BuildItem(kind, cf, if typeof(catch.Color) == "Color3" then catch.Color else nil)
		end
		return require(ReplicatedStorage:WaitForChild("BrickBugs")).BuildModel(kind, cf)
	end)
	if not ok or not m then return nil end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false end
	end
	return m
end
-- how much room it takes on screen at any of the turns it sways through (yaw: see placePrize): half-width, depth toward
-- you, lowest and highest point, all measured from its pivot
local SWAY = { 0.15, 0.42, 0.7 }
local function reach(model: Model, look: Vector3): (number, number, number, number)
	local from, right = model:GetPivot().Position, look:Cross(Vector3.yAxis)
	local w, d, lo, hi = 0.1, 0.1, math.huge, -math.huge
	for _, p in model:GetDescendants() do
		if not p:IsA("BasePart") or p.Transparency > 0.95 then continue end
		local s = p.Size / 2
		for i = 0, 7 do
			local corner = p.CFrame * Vector3.new(if i % 2 == 0 then s.X else -s.X, if i // 2 % 2 == 0 then s.Y else -s.Y, if i // 4 == 0 then s.Z else -s.Z) - from
			lo, hi = math.min(lo, corner.Y), math.max(hi, corner.Y)
			for _, yaw in SWAY do
				local v = CFrame.Angles(0, yaw, 0) * corner
				w, d = math.max(w, math.abs(v:Dot(right))), math.max(d, -v:Dot(look))
			end
		end
	end
	return w, d, lo, hi
end
-- the idle animation for this kind (heads bob, wings flap), same modules DuckAnimator uses in the world
local function animator(kind: string): ((Model, number) -> ())?
	local ok, fn = pcall(function()
		local Toad = require(ReplicatedStorage.ToadCritters) -- critters in the Titan Toad's style
		if Toad.Has(kind) then return Toad.Animate end
		local Mesh = require(ReplicatedStorage.MeshCritters)
		if Mesh.Kinds[kind] then return Mesh.Animate end
		if kind == "Duckling" then return require(ReplicatedStorage.DuckModel).Animate end
		local Bugs = require(ReplicatedStorage.BrickBugs)
		if Bugs.Kinds[kind] or Bugs.ItemKinds[kind] then return Bugs.Animate end
		return require(ReplicatedStorage.BrickCritters).Animate
	end)
	return if ok then fn else nil
end

-- everything dark, lights and particles off; undone by `keep`
local function silhouette(model: Model, on: boolean, keep: { [Instance]: any })
	if on then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				keep[d] = { d.Color, d.Material, d.Reflectance }
				d.Color, d.Material, d.Reflectance = Color3.fromRGB(12, 10, 18), Enum.Material.SmoothPlastic, 0
			elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") then
				keep[d] = d.Enabled
				d.Enabled = false
			elseif d:IsA("Decal") or d:IsA("Texture") then
				keep[d] = d.Transparency
				d.Transparency = 1
			end
		end
		return
	end
	for d, v in keep do
		if not d.Parent then continue end
		if d:IsA("BasePart") then d.Color, d.Material, d.Reflectance = v[1], v[2], v[3]
		elseif d:IsA("Decal") or d:IsA("Texture") then d.Transparency = v
		else d.Enabled = v end
	end
	table.clear(keep)
end

---------------------------------------------------------------- screen: flashes and labels
-- At most 2 full-screen flashes in any second, never pure white at full strength, none with reduced motion
-- (WCAG 2.3.1 and Xbox XAG 118 draw the line at 3 a second). Strong reds are softened: they're the risky ones.
local flashTimes = {}
local function softFlash(S, color: Color3, strength: number)
	if S.reduced then return end
	local now = os.clock()
	while flashTimes[1] and now - flashTimes[1] > 1 do table.remove(flashTimes, 1) end
	if #flashTimes >= 2 then return end
	table.insert(flashTimes, now)
	local f = S.host.frame(S.host.gui, { BackgroundColor3 = color:Lerp(WHITE, 0.45), ZIndex = 3,
		BackgroundTransparency = 1 - 0.65 * math.clamp(strength, 0, 1) })
	require(ReplicatedStorage:WaitForChild("UIResponsive")).CoverScreen(f)
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	task.delay(0.5, f.Destroy, f)
end

local function uiScale(): number
	local v = workspace.CurrentCamera.ViewportSize
	return math.clamp(math.min(v.X / 1280, v.Y / 720), 0.6, 1.25)
end
-- a label on the show's own layer. maxShare = widest it may get (share of the screen); it shrinks to fit.
local function label(S, str: string, size: number, color: Color3?, props, maxShare: number?): TextLabel
	props.ZIndex = 7 -- over the letterbox bars (5)
	local t = S.host.text(S.ui, size, color, props)
	t.Text = str
	local sc = uiScale()
	local wide = t.TextBounds.X * sc
	local max = workspace.CurrentCamera.ViewportSize.X * (maxShare or 0.9)
	if wide > max then sc *= max / wide end
	local s = Instance.new("UIScale")
	s.Scale = sc
	s.Parent = t
	t:SetAttribute("Fit", sc)
	return t
end
local function popIn(t: TextLabel, from: number, delay: number?)
	local s = t:FindFirstChildOfClass("UIScale") :: UIScale
	local fit = t:GetAttribute("Fit")
	s.Scale = fit * from
	task.delay(delay or 0, function()
		if s.Parent then TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit }):Play() end
	end)
end
local function setOdds(S, n: number)
	S.oddsGoal = math.max(1, math.floor(n)) -- the number counts up to it in `frame`
	if S.odds then popIn(S.odds, 1.3) end
end

---------------------------------------------------------------- time
local function check(S)
	if not S.alive then error(ABORT) end
end
-- waits on the show's clock, so hit-stop and slow motion hold the beats too
local function pause(S, sec: number)
	local t = S.fx.time + sec
	repeat
		task.wait()
		check(S)
	until S.fx.time >= t
end
local function pauseReal(S, sec: number)
	local left = sec
	repeat
		left -= task.wait() * speedOf(S) -- (a click part-way through speeds up the rest of the wait)
		check(S)
	until left <= 0
end

---------------------------------------------------------------- small moves the beats share
local function hitStop(S, sec: number, speed: number?)
	S.fx:Slow(speed or 0.04, sec)
end
local function shake(S, amount: number)
	S.trauma = math.clamp(math.max(S.trauma, amount * (if S.reduced then 0.25 else 1)), 0, 1.5)
end
local function kick(S, fov: number, back: number?) -- the lens punches in and the camera recoils
	if S.reduced then fov *= 0.3 end
	S.kickFov.v -= fov * 14
	S.kickDist.v += (back or 0) * 8
end
local function crack(S, color: Color3)
	if not (S.rig and S.egg.Parent) or S.cracks >= 16 then return end -- each one is ~8 parts
	S.cracks += 1
	S.rig.Crack(EggModels.AddCrack, color, S.seed + S.cracks * 31)
end
local function eggMid(S): Vector3 return S.mid end
local function eggH(S): number return EggModels.HEIGHT * S.scale end
local function eggW(S): number return EggModels.WIDTH * S.scale end
local function flat(at: Vector3): CFrame return CFrame.new(at + Vector3.new(0, 0.15, 0)) end

-- one layered hit on the egg: streaks, debris, ground ring, smoke, light (FxLayers) + a wave + the squash
local function thump(S, power: number)
	local h, w = eggH(S), eggW(S)
	S.fx:Shockwave(flat(S.ground), w * (1.3 + 0.5 * power), S.color, 0.5)
	FxLayers.Burst(S.mid - S.look * w * 0.45, { color = S.color, size = w * 0.75 * power, dir = -S.look + Vector3.yAxis, count = math.min(0.7 + S.level * 0.08, 1.4), parent = S.folder })
	S.fx:Puff(S.mid, h * 0.5, S.color, 14)
	S.squash.v += 5 * power
	kick(S, 2 + 3 * power, 0.12)
	shake(S, 0.35 + 0.3 * power)
end

-- your frog LICKS the egg (v158 owner idea, wavy tongue v160): from the bottom of the screen, a slap, a slurp up its
-- front; the egg rocks back and squashes
local function lick(S, times: number)
	local wt = WavyTongue.new(S.folder, S.tongueColor, S.tongueNeon, 12)
	local camera = workspace.CurrentCamera
	for k = 1, times do
		Sfx.Play("Thwip", 1.25 + math.random() * 0.3, 0.3)
		local t0, DUR, slapped = S.fx.time, 0.4, false
		while true do
			check(S)
			local p = math.min(1, (S.fx.time - t0) / DUR)
			local cam, h, d = camera.CFrame, eggH(S), S.camDist
			local mouth = cam.Position + cam.LookVector * (d * 0.25) - cam.UpVector * (d * 0.2)
			local out = math.min(1, math.sin(p * math.pi) * 1.25)
			local target = S.ground + Vector3.new(0, h * (0.18 + 0.55 * p), 0) - S.look * (h * 0.36)
			local tip = mouth:Lerp(target, out)
			if out > 0.04 then
				wt:Draw(mouth, tip, d * 0.045, (tip - mouth).Magnitude * 0.09 * (0.5 + out), S.fx.time + k)
			else
				wt:Hide()
			end
			if p > 0.42 and not slapped then
				slapped = true
				S.lean.v += 2.6 + S.level * 0.1
				S.squash.v -= 2.2
				FxLayers.Burst(target, { color = S.tongueColor, size = eggW(S) * 0.3, dir = -S.look + Vector3.yAxis * 0.4, normal = -S.look, count = 0.5, light = false, parent = S.folder })
				Sfx.Play("Slurp", 1.05 + k * 0.06, 0.35)
			end
			if p >= 1 then break end
			task.wait()
		end
	end
	wt:Destroy()
end

---------------------------------------------------------------- the stage, every frame
local function placeCamera(S, real: number)
	local camera = workspace.CurrentCamera
	local c = S.cam
	for _, s in c do StepSpring(s, real) end
	StepSpring(S.kickFov, real)
	StepSpring(S.kickDist, real)
	local size = math.max(S.scale, 0.3)
	local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
	local fov = math.clamp(c.fov.x, 24, 90)
	local half = math.tan(math.rad(fov) / 2)
	-- the egg shot: distances are for a 50 degree lens; another lens moves the camera to keep the egg the same size on
	-- screen, so only the world behind it stretches (the "vertigo" move in the hush)
	local dist = c.dist.x * EggModels.HEIGHT * size ^ 0.95 * (math.tan(math.rad(25)) / half)
	local focus = S.ground + Vector3.new(0, EggModels.HEIGHT * size * 0.55 + S.drop * S.follow, 0)
	-- the animal's shot: far enough back that its whole box, at any turn, fits the free middle of the screen
	-- (labels live in the top 15% and in the bottom bar)
	if S.shot and S.shotMix > 0 then
		local f = S.shot
		local p = c.pitch.x
		local tall = f.h * math.cos(p) + 2 * f.d * math.sin(p)
		local d = math.max(tall / 2 / (0.7 * half), f.w / (0.84 * half * aspect)) + f.d * 0.35
		dist += (d - dist) * S.shotMix
		focus = focus:Lerp(f.at, S.shotMix)
	end
	dist *= 1 + S.kickDist.x * 0.1
	S.camDist = dist
	S.focus = focus
	local dir = CFrame.Angles(0, c.yaw.x, 0):VectorToWorldSpace(S.look)
	local pos = focus - dir * dist * math.cos(c.pitch.x) + Vector3.new(0, dist * math.sin(c.pitch.x), 0)
	-- 2026-12-15b: stay in front of terrain and slabs too big to fade (snaps in, eases back out)
	local full = math.max((pos - focus).Magnitude, 0.01)
	local ok = math.min((ClearView.SafeCamera(focus, pos) - focus).Magnitude / full, 1)
	S.safe = if ok < S.safe then ok else math.min(1, S.safe + (ok - S.safe) * (1 - math.exp(-real * 3)) + 0.001)
	if S.safe < 0.999 then
		pos = focus + (pos - focus) * S.safe
		fov = math.clamp(math.deg(2 * math.atan(half / S.safe)), fov, 88) -- pushed closer: a wider lens keeps it all in view
	end
	local cf = CFrame.lookAt(pos, focus) * CFrame.Angles(0, 0, c.roll.x)
	-- the toad's camera blends in and out over half a second, so handing it over never cuts
	if S.guestCam then
		local fine, gcf, gfov = pcall(S.guestCam, real)
		if fine and typeof(gcf) == "CFrame" then
			S.guestCf, S.guestFov = gcf, tonumber(gfov) or 50
		else
			warn("[HatchShow] the guest camera failed: " .. tostring(gcf))
			S.guestCam = nil
		end
	end
	S.guestMix = math.clamp(S.guestMix + (if S.guestCam then real else -real) / 0.5, 0, 1)
	if S.guestCf and S.guestMix > 0 then
		local m = HatchFx.InOut(S.guestMix)
		cf = cf:Lerp(S.guestCf, m)
		fov += (S.guestFov - fov) * m
	end
	-- out of the tug's shot, not a cut
	if S.age < 0.45 then
		local m = HatchFx.InOut(S.age / 0.45)
		cf = S.cam0:Lerp(cf, m)
		fov = S.fov0 + (fov - S.fov0) * m
	end
	if S.trauma > 0 then
		-- squared, so small hits only nudge; smooth noise instead of random jumps, the same at any frame rate
		S.trauma = math.max(0, S.trauma - real * 1.9)
		local a, t = S.trauma ^ 2 * 0.045, os.clock() * 17
		cf *= CFrame.Angles(math.noise(t, 1) * a, math.noise(t, 7) * a, math.noise(t, 13) * a * 1.4)
	end
	camera.CFrame = cf
	camera.FieldOfView = math.clamp(fov + S.kickFov.x, 15, 100)
	return camera.CFrame, camera.FieldOfView, aspect
end

local function placeStage(S, dt: number, cam: CFrame, fov: number, aspect: number)
	local fx, P, on = S.fx, S.pieces, S.on
	local t = fx.time
	for k, goal in S.want do on[k] += (goal - on[k]) * (1 - math.exp(-dt * 5)) end
	-- colours glide to the new one instead of switching
	if S.shown ~= S.color then
		S.shown = S.shown:Lerp(S.color, 1 - math.exp(-dt * 12))
		if math.abs(S.shown.R - S.color.R) + math.abs(S.shown.G - S.color.G) + math.abs(S.shown.B - S.color.B) < 0.01 then S.shown = S.color end
		for _, piece in P do if piece.Color then piece.Color(S.shown) end end
		S.glow.Color = S.shown
		if S.aura.Parent then S.aura.Color = S.shown:Lerp(WHITE, S.auraWhite) end
	end
	local size = math.max(S.scale, 0.05)
	local h, w = EggModels.HEIGHT * size, EggModels.WIDTH * size
	local toCam = -S.look
	P.ring.Place(flat(S.ground), w * 0.8 * (1 + math.sin(t * 4) * 0.03 + S.beat * 0.1), 0.14 * size + 0.12, t * 0.7, 1 - 0.9 * on.ring)
	P.disc.Place(S.ground, w * (1.5 + S.beat * 0.2), on.ring)
	for i, r in S.orbits do
		r.Place(CFrame.new(S.mid) * CFrame.Angles(0, t * (0.7 + i * 0.35) * (if i % 2 == 0 then -1 else 1), 0) * CFrame.Angles(math.rad(50 + i * 22), 0, 0),
			w * (0.8 + i * 0.14), 0.1 * size + 0.08, t * (1.5 + i), 1 - 0.75 * on.orbit)
	end
	if P.column then P.column.Place(S.ground, w * (1.1 + 0.5 * S.beat), math.max(400, h * 5), on.column) end
	if P.crystals then P.crystals.Place(S.ground, w, h, on.crystals, toCam, S.sink) end
	if P.rune then P.rune.Place(S.ground, w * 1.45, t, on.rune) end
	-- behind the subject, square to the lens, so it's centred on it on screen (v161b)
	local fwd = cam.LookVector
	local back = CFrame.lookAt(S.focus + fwd * h * 1.25, S.focus + fwd * h * 1.25 + fwd, cam.UpVector)
	P.rays.Place(back, h * 0.28, h * (1.15 + 0.55 * S.reveal), t * 0.22, on.rays)
	if P.comets then P.comets.Place(back + fwd * h * 0.1, h * (0.75 + 0.2 * S.reveal), h, t, on.comets) end
	if P.aurora then P.aurora.Place(back * CFrame.new(0, 0, -h * 0.6), h, t, on.aurora) end
	local far = S.camDist + h * 2.7
	if P.night then
		P.night.Place(cam, far, fov, aspect, nightColor(S.shown), on.night)
	end
	if P.stars then P.stars.Place(cam, far * 0.98, fov, aspect, t, on.stars * on.night) end
	-- at the reveal the sparkles move behind the animal
	P.sparks.Place(CFrame.new(S.mid + fwd * h * 0.9 * S.reveal), Vector3.new(w * (1 + S.reveal), h, w), size)
	S.glow.Range = math.clamp(h * 2.5, 10, 60)
	S.lamp.CFrame = if S.reveal > 0 then CFrame.new(S.focus - fwd * h * 0.9 + Vector3.new(0, h * 0.5, 0)) else CFrame.new(S.mid)
	local g, cc = S.grade, S.cc
	local k = 1 - math.exp(-dt * 5)
	cc.Brightness += (g.b - cc.Brightness) * k
	cc.Contrast += (g.c - cc.Contrast) * k
	cc.Saturation += (g.s - cc.Saturation) * k
	cc.TintColor = cc.TintColor:Lerp(S.shown:Lerp(WHITE, g.white), k)
end

local function placePrize(S, dt: number)
	local z = S.prize
	if not z then return end
	z.t += dt
	local age = z.t
	if not z.settled then
		StepSpring(z.grow, dt)
		local g = math.max(z.grow.x, 0.03)
		if age > 1.3 then
			g, z.settled = 1, true
			-- only now may the idle animation look at it: it remembers where each limb sits the first time it sees the
			-- model, and at a half-grown scale that folded heads, legs and wings into the body
			z.model.Name = z.kind
			z.animate = animator(z.kind)
		end
		z.model:ScaleTo(z.full * g)
	end
	-- lands facing you a little from the side (a 3/4 view shows the shape best), then sways slowly
	local spin = (1 - HatchFx.OutCubic(math.min(1, age / z.spinTime))) * -TAU * z.turns
	local yaw = 0.42 + spin + math.sin(S.fx.time * 0.55) * 0.27 * math.min(1, age / 2)
	local bob = math.sin(S.fx.time * 1.8) * z.h * 0.018
	local jig = Vector3.zero -- (it shakes before a reroll)
	if (S.prizeShake or 0) > 0 then
		local t = os.clock() * 22
		jig = Vector3.new(math.noise(t, 1), math.noise(t, 2), math.noise(t, 3)) * z.h * 0.09 * S.prizeShake
	end
	z.model:PivotTo(CFrame.new(z.pivot.Position + Vector3.new(0, bob, 0) + jig) * CFrame.Angles(0, yaw, 0) * z.pivot.Rotation)
	if z.animate and not z.dark then
		local ok = pcall(z.animate, z.model, S.fx.time)
		if not ok then z.animate = nil end
	end
end

local function frame(S, real: number)
	S.age += real
	local dt = S.fx:Step(real)
	local t = S.fx.time
	-- the egg: springs for anything that gets hit, a rattle on top
	StepSpring(S.squash, dt)
	StepSpring(S.tilt, dt)
	StepSpring(S.lean, dt)
	StepSpring(S.grow, dt)
	S.scale = math.exp(S.grow.x)
	S.beat *= math.exp(-dt * 7)
	S.rattle += (S.rattleGoal - S.rattle) * (1 - math.exp(-dt * 9))
	S.phase += S.rattleSpeed * dt
	local hover = if S.level >= 3 and S.drop <= 0 and S.floats then eggH(S) * 0.05 * (1 + math.sin(t * 2.4)) else 0
	S.hover += (hover - S.hover) * (1 - math.exp(-dt * 4))
	if S.rig and S.egg.Parent then
		if S.eggHeld then
			S.mid = (S.egg:GetPivot() * CFrame.new(0, eggH(S) / 2, 0)).Position
		else
			local r = S.rattle * math.rad(15)
			S.rig.Apply(S.base * CFrame.new(0, S.drop + S.hover, 0)
				* CFrame.Angles(S.lean.x + math.sin(S.phase * 0.73) * r * 0.4, math.sin(S.phase * 0.31) * r * 0.5, S.tilt.x + math.sin(S.phase) * r),
				S.scale, S.squash.x + S.beat * 0.07)
			S.mid = S.ground + Vector3.new(0, S.drop + S.hover + eggH(S) / 2, 0)
		end
	end
	local cam, fov, aspect = placeCamera(S, real)
	placeStage(S, dt, cam, fov, aspect)
	placePrize(S, dt)
	-- the odds run up to the new number (by its size, so 1K -> 1M takes as long as 1 -> 1K)
	if S.odds and S.oddsShown ~= S.oddsGoal then
		local a, b = math.log(S.oddsShown), math.log(S.oddsGoal)
		a += (b - a) * (1 - math.exp(-real * 12))
		S.oddsShown = if math.abs(b - a) < 0.004 then S.oddsGoal else math.exp(a)
		S.odds.Text = "[1 in " .. Econ.Short(math.max(1, math.floor(S.oddsShown + 0.5))) .. "]"
	end
end

---------------------------------------------------------------- setting the stage
-- the ground you can SEE in front of you (walkable floors are often an invisible proxy under a visual, v157)
local function findGround(origin: Vector3, spot: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = false
	local ignore: { Instance } = { player.Character :: any }
	local from = Vector3.new(spot.X, origin.Y + 6, spot.Z)
	for _ = 1, 12 do
		params.FilterDescendantsInstances = ignore
		local r = workspace:Raycast(from, Vector3.new(0, -60, 0), params)
		if not r then break end
		local p = r.Instance
		local see = p == workspace.Terrain or (p.Transparency < 0.9 and p.LocalTransparencyModifier < 0.9)
		local thin = p ~= workspace.Terrain and p.Size.Magnitude < 3
		if see and not thin then return r.Position end
		table.insert(ignore, p)
	end
	return Vector3.new(spot.X, origin.Y - 3, spot.Z)
end

local function setup(S)
	local catch, camera = S.catch, workspace.CurrentCamera
	S.typ = if catch.Type == "Critter" or catch.Type == "Item" then catch.Type else "Bug"
	S.kind = catch.Kind or catch.Name or "Duckling"
	S.quick = S.typ ~= "Critter" -- bugs and power-ups: players catch them all the time, so theirs is short
	S.reduced = reducedMotion()
	S.mutColor = Config.MutationColor(catch.Mutation)
	S.theme = rarityColor(catch.Rarity)
	S.speciesOdds = math.max(1, math.floor(tonumber(catch.SpeciesOneIn or catch.OneIn) or 1))
	S.finalOdds = math.max(S.speciesOdds, math.floor(tonumber(catch.TotalOneIn) or S.speciesOdds))
	-- (2026-12-22: the show's size goes by the BASE tier: a Celestial Kingdom Common is called "Ancient" but stays a Common)
	S.baseRarity = if Config.CatchBaseRarity then Config.CatchBaseRarity(catch) else catch.Rarity
	S.level = HatchShow.Level(S.baseRarity, catch.Mutation, catch.Size, S.finalOdds)
	if S.quick then S.level = math.min(S.level, 2) end
	S.boss = if S.level >= 10 and not S.quick then HatchShow.Boss(S.finalOdds) else nil
	S.len = LEVELS[S.level]
	S.seed, S.cracks = math.random(1, 1_000_000), 0
	local L = S.level

	-- where it stands
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local look = camera.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	S.look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local origin = if root then root.Position else camera.CFrame.Position + S.look * 8
	S.ground = findGround(origin, origin + S.look * 9)
	S.base = CFrame.lookAt(S.ground, S.ground - S.look) -- the egg's front faces you

	S.folder = Instance.new("Folder")
	S.folder.Name = "CatchStage" -- ClearView never fades things in here
	S.folder.Parent = workspace
	S.ui = S.host.frame(S.host.gui, { Name = "HatchLabels", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6 })
	S.fx = HatchFx.new(S.folder)

	-- load the critter inside now, while the egg falls: its meshes are only fetched when first seen, and it would burst out in pieces
	if S.typ == "Critter" then
		local tpl = ReplicatedStorage:FindFirstChild("ToadCritterModels")
		tpl = tpl and tpl:FindFirstChild(S.kind)
		if tpl then task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, { tpl }) end
	end
	-- the egg, up in the sky
	S.egg = EggModels.Build(S.typ, S.kind, S.base, nil, S.baseRarity)
	S.egg.Parent = S.folder
	S.rig = HatchFx.EggRig(S.egg)
	S.aura = S.egg:FindFirstChild("Aura") :: BasePart
	S.auraWhite = 0
	S.eggColors = { EggModels.Colors(S.typ, S.kind) }
	S.scale, S.drop, S.hover, S.follow = 1, EggModels.HEIGHT * 10, 0, if L >= 3 then 0.35 else 0
	S.grow = Spring(0, 2.6, 0.42) -- log of the scale, so Titanic swells as smoothly as Big
	S.squash, S.tilt, S.lean = Spring(0, 3.6, 0.24), Spring(0, 2.4, 0.22), Spring(0, 2.8, 0.25)
	S.rattle, S.rattleGoal, S.rattleSpeed, S.phase, S.beat = 0, 0, 24, 0, 0
	S.floats = false
	S.mid = S.ground + Vector3.new(0, S.drop, 0)

	-- light: one lamp that sits in the egg, and moves beside the camera as the key light for the animal
	S.lamp = Instance.new("Part")
	S.lamp.Name = "Lamp"
	S.lamp.Anchored, S.lamp.CanCollide, S.lamp.CanQuery, S.lamp.CanTouch = true, false, false, false
	S.lamp.Transparency, S.lamp.Size = 1, Vector3.new(0.1, 0.1, 0.1)
	S.lamp.Parent = S.folder
	S.glow = Instance.new("PointLight")
	S.glow.Color, S.glow.Brightness, S.glow.Range, S.glow.Shadows = S.theme, 0.4 + L * 0.2, 14, false
	S.glow.Parent = S.lamp

	-- the pieces this level brings (all start unseen; `want` fades them in and out)
	local fx, c = S.fx, S.theme
	S.color, S.shown = c, c
	S.on = { ring = 0, orbit = 0, column = 0, crystals = 0, rays = 0, night = 0, stars = 0, comets = 0, rune = 0, aurora = 0 }
	S.want = table.clone(S.on)
	S.orbits = {}
	for i = 1, if L >= 5 then 3 elseif L >= 3 then 2 elseif L >= ADDS.orbit then 1 else 0 do S.orbits[i] = fx:Ring(14, if i == 2 then c:Lerp(WHITE, 0.6) else c, 1) end
	local disc = fx:Get(c, 1, Enum.PartType.Cylinder)
	S.pieces = {
		ring = fx:Ring(24, c, 1),
		rays = fx:Rays(if L >= 5 then 16 else 12, c),
		sparks = fx:Sparks(c, if S.quick then 4 else 4 + L * 4),
		disc = {
			Place = function(at: Vector3, d: number, show: number)
				if not disc then return end
				disc.Size = Vector3.new(0.06, d, d)
				disc.CFrame = flat(at) * CFrame.Angles(0, 0, math.rad(90))
				disc.Transparency = 1 - 0.28 * show
			end,
			Color = function(col: Color3) if disc then disc.Color = col end end,
		},
		column = if L >= ADDS.column then fx:Column(c) else nil,
		crystals = if L >= ADDS.crystals then fx:Crystals(math.min(8 + L, 18), c) else nil,
		night = if L >= ADDS.night then fx:Backdrop() else nil,
		comets = if L >= ADDS.comets then fx:Comets(if L >= 9 then 5 else 3, c) else nil,
		stars = if L >= ADDS.stars then fx:Stars(18, c) else nil,
		rune = nil :: any, -- L7+: drawn when the charge starts
		aurora = if L >= ADDS.aurora then fx:Aurora(3, c) else nil,
	}
	for i, r in S.orbits do S.pieces["orbit" .. i] = { Color = r.Color } end
	S.sink, S.reveal = 0, 0

	-- colour grading; rarer = darker and punchier until the reveal, which is almost neutral
	S.cc = Instance.new("ColorCorrectionEffect")
	S.cc.Name = "CatchTint"
	S.cc.Parent = camera
	S.mood = { b = if L >= 3 then -0.05 - L * 0.008 else 0, c = 0.06 + L * 0.02, s = 0.08 + L * 0.03, white = 0.85 }
	S.grade = table.clone(S.mood)

	-- camera springs (critically damped: no wobble of their own)
	S.cam = { dist = Spring(if L >= 3 then 3.4 else 2.9, 0.9, 1), pitch = Spring(math.rad(if L >= 3 then 12 else 20), 0.7, 1), yaw = Spring(if L >= 3 and not S.reduced then -0.22 else 0, 0.35, 1),
		roll = Spring(0, 1.2, 1), fov = Spring(50, 1.1, 1) }
	S.cam.dist.g, S.cam.pitch.g, S.cam.yaw.g = 2.75, math.rad(20), 0
	S.kickFov, S.kickDist = Spring(0, 2.6, 0.55), Spring(0, 2.2, 0.5)
	S.trauma, S.safe, S.age, S.camDist, S.focus = 0, 1, 0, EggModels.HEIGHT * 2.75, S.ground
	S.cam0, S.fov0 = camera.CFrame, camera.FieldOfView
	S.guestMix, S.guestFov = 0, 50
	S.shotMix = 0

	-- your tongue, in your skin
	S.tongueColor, S.tongueNeon = Color3.fromRGB(255, 105, 150), false
	local skin = player:GetAttribute("TongueSkin") or ""
	local ok, tl = pcall(function() return require(ReplicatedStorage:WaitForChild("ShopConfig")).TongueSkin(skin) end)
	if ok and tl and skin ~= "" then
		S.tongueColor = if tl.Rainbow then Color3.fromHSV(math.random(), 0.75, 1) else tl.Color or S.tongueColor
		S.tongueNeon = tl.Neon or false
	end

	S.host.hideCharacter(true)
	-- every other critter, bug and held critter vanishes on your screen (v161b); new ones are caught as they spawn
	task.spawn(function()
		task.wait() -- (one frame later than the setup, so the first frame of the show is lighter)
		while S.alive do
			LocalHide.HideTree(workspace:FindFirstChild("Yoinkables"), "CatchHatch")
			local map = workspace:FindFirstChild("Map")
			local ponds = map and map:FindFirstChild("PlayerPonds")
			if ponds then for _, pond in ponds:GetChildren() do LocalHide.HideTree(pond:FindFirstChild("PondCritters"), "CatchHatch") end end
			for _, pl in Players:GetPlayers() do
				if pl.Character then LocalHide.HideTree(pl.Character:FindFirstChild("HeldCritter"), "CatchHatch") end
			end
			LocalHide.HideTree(player.PlayerGui:FindFirstChild("CritterTags"), "CatchHatch")
			task.wait(0.3)
		end
	end)

	S.rig.Apply(S.base * CFrame.new(0, S.drop, 0), 1, 0)
	S.conn = RunService.RenderStepped:Connect(function(real)
		if not S.alive then return end
		-- 2026-12-19: a click (see HatchShow.Run) runs the build-up at FAST_SPEED, up to the reveal
		local fine, err = xpcall(frame, debug.traceback, S, real * speedOf(S))
		if not fine then -- one warning and a clean exit, not an error every frame with the camera stuck
			S.failed = err
			S.alive = false
		end
	end)
end

---------------------------------------------------------------- BEAT 1: arrive
local function arrive(S)
	local fx, L = S.fx, S.level
	S.want.column, S.want.rays = 1, 0.35
	Sfx.Play("Swoosh", 0.75, 0.5)
	local fall = if S.quick then 0.4 elseif L >= 3 then 0.75 else 0.5
	local h0, t0 = S.drop, fx.time
	S.squash.g = 0.28 -- stretched along the fall
	local lastMote = 0
	while true do
		check(S)
		local p = math.min(1, (fx.time - t0) / fall)
		S.drop = h0 * (1 - p * p)
		if fx.time - lastMote > 0.05 then -- a streak of motes behind it
			lastMote = fx.time
			fx:Puff(S.mid + Vector3.new(0, EggModels.HEIGHT * 0.5, 0), 1.6, S.theme, 3)
		end
		if p >= 1 then break end
		task.wait()
	end
	-- impact: a held frame, flattened, then it springs back
	S.drop, S.follow = 0, 0
	S.squash.g, S.squash.x, S.squash.v = 0, -0.38, 0
	S.want.ring, S.want.orbit = 1, 1
	hitStop(S, 0.045)
	shake(S, 0.55 + L * 0.03)
	kick(S, 5, 0.2)
	Sfx.Play("Boing", 1.1, 0.5)
	if L >= 3 then Sfx.Play("Boom", 1.3, 0.35) end
	fx:Shockwave(flat(S.ground), EggModels.WIDTH * 2.4, S.theme, 0.55)
	if L >= 2 then fx:Shockwave(flat(S.ground), EggModels.WIDTH * 3.4, WHITE, 0.7) end
	FxLayers.Burst(S.ground + Vector3.new(0, 0.4, 0), { color = S.theme, size = EggModels.WIDTH, dir = Vector3.yAxis, normal = Vector3.yAxis, count = if S.quick then 0.6 else 1, parent = S.folder })
	if S.quick then pause(S, 0.22) return end
	-- one little hop, half the energy
	pause(S, 0.12)
	t0 = fx.time
	S.tilt.v += 1.6
	while true do
		check(S)
		local p = math.min(1, (fx.time - t0) / 0.3)
		S.drop = EggModels.HEIGHT * 0.17 * 4 * p * (1 - p)
		if p >= 1 then break end
		task.wait()
	end
	S.drop = 0
	S.squash.v -= 2.4
	S.floats = true
	S.want.column = 0.25
	Sfx.Play("Pop", 0.8, 0.4)
	S.odds = label(S, "[1 in " .. Econ.Short(S.speciesOdds) .. "]", 64, WHITE, { Position = UDim2.fromScale(0.5, 0.2) })
	S.oddsShown, S.oddsGoal = S.speciesOdds, S.speciesOdds
	local g = Instance.new("UIGradient")
	g.Color, g.Rotation = two(Color3.fromRGB(170, 240, 255), Color3.fromRGB(90, 170, 255)), 90
	g.Parent = S.odds
	popIn(S.odds, 0)
	pause(S, 0.3)
end

---------------------------------------------------------------- BEAT 2: grow (the size words live here, and only here)
local function growSteps(S)
	local steps = {}
	local idx, normal = 3, 3
	for i, s in Config.Sizes do
		if s.Name == S.catch.Size then idx = i end
		if s.Name == "Normal" then normal = i end
	end
	if idx ~= normal then
		local dir = if idx > normal then 1 else -1
		for i = normal + dir, idx, dir do
			local nm = Config.Sizes[i].Name
			table.insert(steps, { word = nm, scale = Config.SizeScale[nm] or 1, odds = S.speciesOdds * (if dir > 0 then Config.Sizes[i].OneIn or 1 else 1) })
		end
	end
	if S.catch.Mutation and S.mutColor then
		local last = steps[#steps]
		table.insert(steps, { word = S.catch.Mutation, scale = (if last then last.scale else 1) * 1.15, mutation = true,
			seq = two(bright(S.mutColor):Lerp(WHITE, 0.45), bright(S.mutColor)) })
	end
	if #steps > 0 then steps[#steps].odds = S.finalOdds end
	return steps
end
-- the map makes way (owner 2026-12-16: mountains and walls in or in front of the show go invisible): StageClear gets every
-- size the egg will have and the toad's plan now, so each stage is clear before it starts
local function makeRoom(S)
	local ok, err = pcall(function()
		if HatchShow._oldClear then error("off for a test") end
		local v = workspace.CurrentCamera.ViewportSize
		local aspect = v.X / math.max(v.Y, 1)
		local scales = {}
		if not S.quick then
			for _, st in growSteps(S) do table.insert(scales, st.scale) end
		end
		local plan = nil
		if S.boss and not HatchShow._titan then
			local fine, res = pcall(function()
				return require(ReplicatedStorage.BossFrogScene).Plan(EggModels.HEIGHT * (scales[#scales] or 1), S.ground, S.look, aspect, S.boss)
			end)
			if fine then plan = res else warn("[HatchShow] no plan from the boss scene: " .. tostring(res)) end
		end
		StageClear.Start({ ground = S.ground, look = S.look, height = EggModels.HEIGHT, width = EggModels.WIDTH, scales = scales,
			level = S.level, aspect = aspect, quick = S.quick, pillar = S.level >= ADDS.column, toad = plan })
	end)
	if ok then return end
	if not HatchShow._oldClear then warn("[HatchShow] StageClear failed, using ClearView: " .. tostring(err)) end
	ClearView.Start("hatch", function()
		local side = workspace.CurrentCamera.CFrame.RightVector * eggH(S) * 0.4
		local up = Vector3.new(0, eggH(S) * 0.35, 0)
		local mid = if S.eggHeld or S.shotMix > 0.5 then S.focus else S.ground + Vector3.new(0, eggH(S) * 0.55, 0)
		return { mid, mid + up, mid - up, mid + side, mid - side }
	end, function() return { S.folder } end, { amount = 0.85, sweep = true })
end
local function grow(S)
	local steps = growSteps(S)
	S.steps = #steps
	StageClear.Stage(1) -- (the map clears one size ahead)
	-- a long ladder (Titanic: 7 steps) speeds up as it climbs, so it builds instead of dragging
	for i, st in steps do
		check(S)
		local pace = math.clamp(1.1 - (i - 1) * 0.11, 0.55, 1.1)
		lick(S, 1)
		S.rattleGoal, S.rattleSpeed = 0.35 + i * 0.07, 26 + i * 3
		pause(S, 0.38 * pace)
		S.rattleGoal = 0
		S.squash.v -= 3 -- dips before it jumps up a size
		pause(S, 0.07)
		local seq = st.seq or TIER_LOOK[st.word]
		local kp = seq.Keypoints
		S.color = if st.mutation then bright(S.mutColor) else kp[#kp].Value
		crack(S, S.color:Lerp(WHITE, 0.25))
		S.aura.Transparency = math.max(0.78, 0.92 - i * 0.03)
		S.grow.g = math.log(st.scale)
		thump(S, 0.8 + i * 0.06)
		Sfx.Play("Perfect", 0.85 + i * 0.07, 0.45)
		if st.mutation then
			for _, p in S.egg:GetChildren() do
				if p.Name == "V" then p.Color = p.Color:Lerp(S.mutColor, 0.55) end
			end
			S.fx:Shockwave(CFrame.lookAlong(S.mid, S.look) * CFrame.Angles(math.rad(90), 0, 0), eggW(S) * 2, S.color, 0.6)
			softFlash(S, S.color, 0.4)
		end
		if S.word then S.word:Destroy() end
		S.word = label(S, string.upper(st.word), 60, WHITE, { Position = UDim2.fromScale(0.5, 0.82) })
		local g = Instance.new("UIGradient")
		g.Color, g.Rotation = seq, if seq == RAINBOW then 0 else 90
		g.Parent = S.word
		popIn(S.word, 1.8)
		setOdds(S, st.odds)
		if i < #steps then StageClear.Stage(i + 1) end
		pause(S, 0.5 * pace)
	end
end

---------------------------------------------------------------- BEAT 3: charge
local function charge(S)
	local fx, L, dur = S.fx, S.level, S.len.charge
	if S.quick then
		lick(S, 1)
		S.rattleGoal, S.rattleSpeed = 0.9, 40
		for _ = 1, 3 do
			crack(S, WHITE:Lerp(S.color, 0.35))
			Sfx.Play("Pop", 1.2, 0.25)
			pause(S, 0.14)
		end
		return
	end
	lick(S, if L >= 3 then 3 else 2)
	-- the stage fills up, one thing after another
	if L >= ADDS.night then S.want.night = 0.94 end
	if L >= ADDS.stars then S.want.stars = 1 end
	S.want.rays = 0.6
	if L >= ADDS.pebbles then
		local dirt = Color3.fromRGB(130, 105, 80)
		S.pebbles = fx:Pebbles(8 + L * 2, { dirt, dirt:Lerp(WHITE, 0.25), S.color:Lerp(WHITE, 0.3) }, S.ground, eggW(S), eggH(S))
	end
	if L >= ADDS.streams then fx:Implode(function() return eggMid(S) end, function() return eggH(S) end, function() return S.color end, 14 + L * 2, dur) end
	if L >= 5 then Sfx.Play("Rumble", 0.8, 0.5) end

	-- rare ones climb through the rarity colours, then land on their own (the "is it going to upgrade?" beat)
	local ladder = {}
	if L >= ADDS.ladder then
		for i, r in Config.RARITY_ORDER do
			table.insert(ladder, Config.RARITY_COLORS[r])
			if r == S.catch.Rarity then break end
			if i > 5 then break end
		end
		if S.mutColor then table.insert(ladder, bright(S.mutColor)) end
	end
	local final = if S.mutColor then bright(S.mutColor) else S.theme
	local rung, cracks, beatAt, boltAt = 0, 0, 0, dur * 0.35
	local nCracks = 3 + math.min(L, 7)
	local t0 = fx.time
	S.auraWhite = 0.35
	S.cam.dist.hz, S.cam.dist.g = 0.35, 2.25 -- a slow push in
	if not S.reduced then
		S.cam.yaw.hz, S.cam.yaw.g = 0.16, if L >= 3 then 0.28 + L * 0.02 else 0.1
		S.cam.pitch.g = math.rad(if L >= 5 then 13 else 17)
	end
	while true do
		check(S)
		local t = fx.time - t0
		local p = math.min(1, t / dur)
		S.rattleGoal, S.rattleSpeed = 0.18 + 0.95 * p * p, 22 + 26 * p
		S.aura.Transparency = 0.85 - 0.4 * p * p
		S.glow.Brightness = 0.8 + L * 0.2 + 2 * p * p
		if t > 0.15 and L >= ADDS.crystals and S.want.crystals == 0 then
			S.want.crystals = 1
			Sfx.Play("Shatter", 0.6, 0.35)
			shake(S, 0.4)
		end
		if t > dur * 0.2 and L >= ADDS.rune and not S.pieces.rune then
			S.pieces.rune = fx:Rune(S.color)
			S.want.rune = 1
		end
		if t > dur * 0.3 and L >= ADDS.comets then S.want.comets = 1 end
		if t > dur * 0.45 and L >= ADDS.aurora then S.want.aurora = 1 end
		if L >= ADDS.column then S.want.column = 0.25 + 0.75 * p * p end
		-- heartbeats, closer and closer together
		if t >= beatAt then
			beatAt = t + 0.62 + (0.2 - 0.62) * p
			S.beat = 1
			S.squash.v += 1.2
			if L >= ADDS.heart then
				Sfx.Play("Boom", 2, 0.12 + 0.12 * p)
				fx:Shockwave(flat(S.ground), eggW(S) * 1.5, S.color, 0.4, eggW(S) * 0.03)
				shake(S, 0.18 + 0.2 * p)
			end
			Sfx.Play("Pop", 0.7 + p * 0.9, 0.25)
			if not S.reduced and L >= 4 then S.cam.roll.g = math.rad(1.2 + 2 * p) * (if S.cam.roll.g > 0 then -1 else 1) end
		end
		if cracks < nCracks and p > (cracks + 0.5) / nCracks then
			cracks += 1
			crack(S, WHITE:Lerp(S.color, 0.35))
			Sfx.Play("Shatter", 1.5 + p * 0.4, 0.1 + 0.12 * p)
		end
		if #ladder > 0 and rung < #ladder and p > 0.12 + 0.8 * rung / #ladder then
			rung += 1
			S.color = ladder[rung]
			Sfx.Play("Perfect", 0.7 + rung * 0.11, 0.35)
			fx:Dome(eggMid(S), eggH(S) * 0.95, S.color, 0.5)
			fx:Shockwave(flat(S.ground), eggW(S) * (2 + rung * 0.2), S.color, 0.5)
			S.squash.v += 2.5
			kick(S, 3, 0.1)
		end
		if L >= ADDS.bolts and t >= boltAt and p < 0.97 then
			boltAt = t + (0.85 - 0.45 * p) * (if S.reduced then 2 else 1)
			-- lightning comes down behind or beside it, never across the egg's face
			local a, h = math.random() * math.pi, eggH(S)
			local right = S.look:Cross(Vector3.yAxis)
			local hit = S.ground + right * math.cos(a) * eggW(S) * 1.15 + S.look * math.sin(a) * eggW(S) * 1.15
			fx:Bolt(hit + Vector3.new(0, h * 3.2, 0) + right * (math.random() - 0.5) * h, hit, S.color, h * 0.035, 0.32)
			fx:Puff(hit, h * 0.3, S.color, 8)
			Sfx.Play("Shatter", 0.8, 0.3)
			shake(S, 0.45)
		end
		if p >= 1 then break end
		task.wait()
	end
	S.color = final
end

---------------------------------------------------------------- BEAT 4: hush
local function hush(S)
	local L, dur = S.level, S.len.hush
	if dur <= 0 or S.quick then return end
	S.rattleGoal, S.rattleSpeed = 0, 20
	S.cam.roll.g = 0
	S.want.column, S.want.rays = 0.1, 0.15
	S.pieces.sparks.Rate(0)
	S.grade = { b = S.mood.b - 0.1, c = S.mood.c, s = S.mood.s, white = 0.9 }
	if not S.reduced then
		S.cam.fov.hz, S.cam.fov.g = 1.4, 34 -- the world closes in behind it while it stays the same size
	end
	if L < ADDS.playDead then
		pause(S, dur)
		return
	end
	-- it plays dead: the light goes out, the colour drains, it slumps over. One last heartbeat...
	S.aura.Transparency = 1
	S.glow.Brightness = 0.2
	S.grade.s = -0.65
	S.want.night, S.want.comets, S.want.aurora, S.want.orbit, S.want.rune = 0.98, 0, 0, 0, 0.15
	S.floats = false
	S.tilt.hz, S.tilt.d, S.tilt.g = 1.4, 0.6, math.rad(11)
	S.squash.g = -0.06
	Sfx.Play("Boing", 0.45, 0.25)
	pause(S, dur * 0.62)
	S.beat = 1.4
	S.squash.g, S.squash.v = 0, 2
	S.tilt.hz, S.tilt.d, S.tilt.g = 2.4, 0.4, 0
	S.grade.s = S.mood.s
	S.glow.Brightness = 3
	S.aura.Transparency = 0.5
	crack(S, S.color:Lerp(WHITE, 0.6))
	Sfx.Play("Boom", 1.7, 0.4)
	Sfx.Play("Riser", 1.25, 0.6)
	S.rattleGoal, S.rattleSpeed = 1, 60
	pause(S, dur * 0.38)
end

---------------------------------------------------------------- BEAT 3 + 4 for 1 in 15M+: the Cosmic Frog / Amphibian Emperor
-- ReplicatedStorage.BossFrogScene.Play(ctx) yields until the egg has shattered and returns true. Anything else (no
-- module, false, an error, far too long) and the normal charge + hush play, so a missing boss never breaks a catch.
-- (2026-12-22: was the Titan Toad, TitanToadScene, from 1 in 7.5M.)
-- the boss's name card: big, in the top of the screen, gone after a couple of seconds
local function bossTitle(S, str: string, color: Color3)
	if not S.alive then return end
	local t = label(S, str, 84, WHITE, { Name = "BossTitle", Position = UDim2.fromScale(0.5, 0.2) }, 0.8)
	local g = Instance.new("UIGradient")
	g.Color, g.Rotation = two(WHITE:Lerp(color, 0.35), color), 90
	g.Parent = t
	popIn(t, 2.2)
	Sfx.Play("Perfect", 0.6, 0.5)
	task.delay(2.3, function()
		local s = t:FindFirstChildOfClass("UIScale")
		if not (t.Parent and s) then return end
		TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(0.32, t.Destroy, t)
	end)
end
local TOAD_LIMIT = 60 -- seconds
local function toad(S): boolean
	local play = HatchShow._titan -- tests can put a stand-in here
	if not play then
		local mod = ReplicatedStorage:FindFirstChild("BossFrogScene")
		if not mod then return false end
		local ok, m = pcall(require, mod)
		if not ok or type(m) ~= "table" or type(m.Play) ~= "function" then
			warn("[HatchShow] BossFrogScene didn't load: " .. tostring(m))
			return false
		end
		play = m.Play
	end
	StageClear.Stage((S.steps or 0) + 1) -- room for the toad, its leaps and its long shots
	pause(S, 0.25)
	if S.odds then S.odds:Destroy(); S.odds = nil end
	if S.word then S.word:Destroy(); S.word = nil end
	-- the stage clears for it (a night sheet behind the egg would cut the toad off)
	local want = S.want
	S.want = { ring = 0.4, orbit = 0, column = 0, crystals = 0, rays = 0, night = 0, stars = 0, comets = 0, rune = 0, aurora = 0 }
	S.floats = false
	S.rattleGoal = 0
	-- the boss has its own mood (BossMood): this show's dark, punchy grade on top turned its gold orange and its body black
	S.grade = { b = 0, c = 0.02, s = 0.03, white = 1 }
	pause(S, 0.25)
	S.squash.x, S.squash.v = 0, 0
	S.rig.Bake()
	S.toadFolder = Instance.new("Folder")
	S.toadFolder.Name = "BossFrog"
	S.toadFolder.Parent = S.folder
	S.eggHeld = true -- the baked egg belongs to the scene from here on (its rig must not move it)
	local cracks = 0
	local ctx = {
		boss = S.boss, title = function(str: string, color: Color3) bossTitle(S, str, color) end,
		egg = S.egg, eggHeight = eggH(S), eggWidth = eggW(S), ground = S.ground, look = S.look, folder = S.toadFolder,
		color = if S.mutColor then bright(S.mutColor) else S.theme, level = S.level, reduced = S.reduced,
		setEggControl = function() end, -- always theirs while Play runs: the egg simply waits where it is until they move it
		setCamera = function(fn) S.guestCam = fn end,
		addCrack = function(color: Color3)
			cracks += 1
			EggModels.AddCrack(S.egg, color, S.seed + 5000 + cracks)
		end,
		shake = function(amount: number) shake(S, amount) end,
		flash = function(color: Color3, strength: number) softFlash(S, color, strength) end,
		play = function(sound: string, pitch: number?, volume: number?) Sfx.Play(sound, pitch, volume) end,
		alive = function(): boolean return S.alive end,
		speed = function(): number return speedOf(S) end, -- a click plays the toad's scene at FAST_SPEED too
	}
	local done, ok, res = false, false, nil
	local thread = task.spawn(function()
		ok, res = pcall(play, ctx)
		done = true
	end)
	local t0 = os.clock()
	while not done and S.alive and os.clock() - t0 < TOAD_LIMIT do task.wait() end
	if not done then
		pcall(task.cancel, thread)
		ok, res = false, if S.alive then "it took longer than " .. TOAD_LIMIT .. " s" else nil
	end
	S.guestCam = nil
	check(S)
	if ok and res == true then
		S.toadDone = true
		S.want = want
		return true
	end
	if not ok and res ~= nil then warn("[HatchShow] the boss scene failed: " .. tostring(res)) end
	S.toadFolder:Destroy()
	S.toadFolder = nil
	if not pcall(function() S.egg.Parent = S.folder end) then
		S.eggGone = true -- it destroyed the egg before it failed: go straight to the burst
		return true
	end
	S.rig.Unbake()
	S.eggHeld = false
	S.want, S.floats = want, true
	return false
end

---------------------------------------------------------------- BEAT 5: burst
local function burst(S)
	local fx, L, camera = S.fx, S.level, workspace.CurrentCamera
	local h, w = eggH(S), eggW(S)
	local center = S.ground + Vector3.new(0, h / 2, 0)
	local pose = if S.toadDone or S.eggGone then S.base else S.rig.pose
	local c = S.eggColors
	S.squash.g, S.rattleGoal = 0, 0

	-- the shell splits along its plates and light pours out: everything stands still for a moment
	local away = camera.CFrame.LookVector
	local shell = fx:Shell(pose, S.scale, { c[1], c[2], c[1], c[3] }, EggModels.Surface, away)
	if S.egg.Parent then S.egg:Destroy() end
	S.rig, S.eggHeld = nil, false
	S.mid = center
	local core = fx:Get(S.color:Lerp(WHITE, 0.55), 0.05, Enum.PartType.Ball)
	if core then core.Size, core.CFrame = Vector3.one * w * 0.8, CFrame.new(center) end
	fx:Tween(0.07, function(e) shell.Gap(0.32 * e) end, HatchFx.OutCubic)
	Sfx.Play("Shatter", 1, 0.8)
	pause(S, 0.08)
	hitStop(S, S.len.hold, 0.02)
	pauseReal(S, S.len.hold)

	-- out it goes
	shell.Blow(h, 0.9 + L * 0.03)
	if core then
		fx:Job(function(t)
			local p = math.min(1, t / 0.3)
			core.Size = Vector3.one * w * (0.8 + 1.1 * HatchFx.OutCubic(p))
			core.Transparency = 0.05 + 0.95 * p
			if p >= 1 then fx:Put(core) end
			return p >= 1
		end)
	end
	softFlash(S, S.color, 0.6 + L * 0.04)
	shake(S, 0.7 + L * 0.05)
	S.cam.fov.hz, S.cam.fov.g = 2.2, 50
	S.cam.dist.hz, S.cam.dist.g = 1.6, 2.75
	S.cam.roll.g, S.cam.yaw.hz, S.cam.yaw.g = 0, 0.5, 0
	kick(S, 8 + L, 0.5 + L * 0.05)
	if S.pebbles then S.pebbles.Release() end
	-- the orbit rings and the rune go with the blast (the flash covers it): their parts are the shockwaves' parts now
	for i, r in S.orbits do
		r.Free()
		S.pieces["orbit" .. i] = nil
	end
	S.orbits = {}
	if S.pieces.rune then S.pieces.rune.Free(); S.pieces.rune = nil end
	fx:Shockwave(flat(S.ground), w * 2.6, WHITE:Lerp(S.color, 0.3), 0.6)
	if L >= 2 then fx:Shockwave(flat(S.ground), w * 3.7, S.color, 0.8) end
	if L >= 5 then fx:Shockwave(CFrame.lookAlong(center, S.look) * CFrame.Angles(math.rad(90), 0, 0), h * 1.6, S.color, 0.6) end
	if L >= 3 then fx:Dome(center, h * 1.3, S.color, 0.55) end
	FxLayers.Burst(center, { color = S.color, size = h * 0.75, dir = Vector3.yAxis, count = math.min(1 + L * 0.12, 2), debris = c, parent = S.folder })
	fx:Puff(center, h * 0.8, S.color, if S.quick then 16 else 30)
	if L >= ADDS.confetti then
		fx:Confetti(center, h, 10 + L * 4, { S.color, WHITE, GOLD, S.theme, Color3.fromRGB(120, 220, 255) }, away)
	end
	Sfx.Play("Catch")
	if not S.quick then Sfx.Play("Boom", 1 - L * 0.02, 0.45 + L * 0.05) end
	if S.word then S.word:Destroy(); S.word = nil end
	if S.odds then S.odds:Destroy(); S.odds = nil end
	if L >= ADDS.slowmo then fx:Slow(0.3, 0.2 + L * 0.02) end

	if L < ADDS.nova then return end
	-- the second explosion: all that light falls back into one point... and goes off again, bigger
	local big = if S.toadDone and S.boss == "Emperor" then 1.9 elseif S.toadDone then 1.5 else 1
	pause(S, 0.35)
	Sfx.Play("Riser", 1.5, 0.7)
	local star = fx:Get(WHITE:Lerp(S.color, 0.25), 1, Enum.PartType.Ball)
	fx:Implode(function() return center end, function() return h * 1.1 end, function() return S.color end, 34, 0.6)
	if star then
		fx:Job(function(t)
			local p = math.min(1, t / 0.6)
			star.Size = Vector3.one * h * (0.55 - 0.43 * p * p)
			star.CFrame = CFrame.new(center)
			star.Transparency = math.max(0, 0.7 - p)
			if p >= 1 then fx:Put(star) end
			return p >= 1
		end)
	end
	S.cam.dist.hz, S.cam.dist.g = 1.2, 2.3
	pause(S, 0.6)
	hitStop(S, 0.12, 0.02)
	pauseReal(S, 0.12)
	softFlash(S, S.color, 0.95)
	shake(S, 1.2 * big)
	S.cam.dist.hz, S.cam.dist.g = 1.8, 3
	kick(S, 16, 1.1 * big)
	S.want.column = 1
	for i = 1, 3 do
		fx:Shockwave(CFrame.new(center) * CFrame.Angles(math.rad(i * 58), math.rad(i * 70), 0), h * (1.5 + i * 0.3) * big, if i == 2 then WHITE else S.color, 0.75)
	end
	fx:Shockwave(flat(S.ground), w * 5 * big, S.color, 1)
	fx:Dome(center, h * 1.5 * big, S.color, 0.6)
	fx:Dome(center, h * 2.3 * big, S.theme, 0.95)
	local right = S.look:Cross(Vector3.yAxis)
	for i = -2, 2 do -- five bolts fan out behind it
		local foot = S.ground + right * i * w * 0.75 + S.look * w * 0.8
		fx:Bolt(foot + Vector3.new(0, h * 3.4, 0) + right * i * h * 0.4, foot, S.color, h * 0.05, 0.5)
	end
	fx:Confetti(center, h * 1.25, 26, { S.color, WHITE, GOLD, S.theme }, camera.CFrame.LookVector)
	Sfx.Play("Boom", 0.75, 1)
	Sfx.Play("Shatter", 0.6, 0.7)
	if S.toadDone then
		-- only the toad's eggs: a crown of fireworks and a third, slow ring that rolls out over the island
		for i = 1, 6 do
			local a = math.pi * (i - 0.5) / 6
			fx:Firework(center + right * math.cos(a) * h * 1.5 + Vector3.new(0, math.sin(a) * h * 0.9, 0) + S.look * h, h * 0.55, if i % 2 == 0 then GOLD else S.color)
		end
		fx:Shockwave(flat(S.ground), w * 8, GOLD, 1.5, w * 0.3)
	end
	fx:Slow(0.25, 0.3)
end

---------------------------------------------------------------- BEAT 6: present
local function labels(S)
	local catch, host = S.catch, S.host
	-- owner 2026-12-16: no size, no "perfect yoink". Mutation and name sit tight together on the top bar; rarity + odds
	-- and what it gives are small lines in the corners of the bottom bar. The middle of the screen is the animal's.
	local bar = host.BAR
	local out = {}
	local sc = uiScale()
	local y = 12
	if catch.Mutation then
		local m = label(S, string.upper(catch.Mutation), 28, bright(S.mutColor or WHITE), { Name = "Mutation", Position = UDim2.new(0.5, 0, 0, (y + 14) * sc) }, 0.5)
		popIn(m, 0)
		table.insert(out, m)
		y += 27
	else
		y += 8
	end
	local name = label(S, string.upper(catch.Name or "?"), 50, WHITE, { Name = "CritterName", Position = UDim2.new(0.5, 0, 0, (y + 27) * sc) }, 0.55)
	popIn(name, 0, 0.05)
	table.insert(out, name)

	local line = '<font color="#' .. bright(rarityColor(catch.Rarity)):ToHex() .. '">' .. (catch.Rarity or "Common") .. "</font>"
	if S.finalOdds > 1 then line ..= "  ·  1 in " .. Econ.Short(S.finalOdds) end
	local left = label(S, line, 28, WHITE, { Name = "Rarity", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.03, 1 - bar / 2), TextXAlignment = Enum.TextXAlignment.Left }, 0.34)
	popIn(left, 0, 0.12)
	table.insert(out, left)

	local gives, color = "", GREEN
	if S.typ == "Bug" then
		gives, color = "+" .. math.max(1, math.floor(tonumber(catch.Gain) or 1)) .. " TONGUE", Color3.fromRGB(255, 120, 170)
	elseif S.typ == "Item" then
		gives = ITEM_LINES[catch.Kind] or ""
		if catch.Seconds and gives ~= "" then gives ..= "  ·  " .. string.format("%d:%02d", catch.Seconds // 60, catch.Seconds % 60) end
		if catch.Kind == "CoinBag" then gives = string.upper((tostring(catch.Text or ""):gsub("^💰 ", ""))) end
	else
		local rate = tonumber(catch.Rate) or 0
		gives = "+" .. (if rate < 10 then string.format("%.1f", rate) else Econ.Short(rate)) .. " coins/s"
	end
	local right = label(S, gives, 34, color, { Name = "Gives", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 1 - bar / 2), TextXAlignment = Enum.TextXAlignment.Right }, 0.34)
	popIn(right, 0, 0.18)
	table.insert(out, right)
	S.labels = out
end

local function present(S)
	local fx, L = S.fx, S.level
	local h, w = eggH(S), eggW(S)
	local center = S.ground + Vector3.new(0, h / 2, 0)
	local prize = S.built
	local keep, hl = {}, nil
	local dark = prize ~= nil and S.len.shape > 0 and not S.quick
	local ink = if prize and L < ADDS.night then inkColor(prize, S.mutColor) else nil -- by day; taken before the black shape
	S.want.column = 0
	if prize then
		for _, e in prize:GetDescendants() do
			if e:IsA("ParticleEmitter") then e.ZOffset = -h end -- its sparkles are drawn behind it, not over its face
		end
		-- v163d (owner: "make the animal that comes out the egg bigger, or float him"): its height matches the egg, its
		-- width may be up to 1.6x that; it floats with its middle where the egg's middle was
		local _, size = prize:GetBoundingBox()
		local goal = h * (if S.quick then 0.75 else 0.95)
		local k = math.min(goal / math.max(size.Y, 0.1), goal * 1.6 / math.max(size.X, size.Z, 0.1))
		prize:ScaleTo(prize:GetScale() * k)
		local cf, sz = prize:GetBoundingBox()
		local at = Vector3.new(cf.Position.X, math.max(center.Y, S.ground.Y + sz.Y / 2 + h * 0.04), cf.Position.Z)
		prize:PivotTo(prize:GetPivot() + Vector3.new(0, at.Y - cf.Position.Y, 0))
		hl = Instance.new("Highlight") -- a thin rim so the shape reads on any background
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillColor, hl.FillTransparency = Color3.fromRGB(12, 10, 18), if dark then 0 else 1
		hl.OutlineColor, hl.OutlineTransparency = S.color:Lerp(WHITE, 0.5), 0.15 -- pale round the black shape
		if ink and not dark then hl.OutlineColor, hl.OutlineTransparency = ink, 1 end -- no black shape: it fades in from nothing
		hl.Parent = prize
		if dark then silhouette(prize, true, keep) end
		prize.Name = "Prize" -- not its kind yet: see placePrize
		local piv = prize:GetPivot().Position
		local wide, deep, lo, hi = reach(prize, S.look)
		S.shot = { at = piv + Vector3.new(0, (lo + hi) / 2, 0), h = (hi - lo) * 1.04, w = wide, d = deep }
		S.prize = { model = prize, kind = S.kind, full = prize:GetScale(), pivot = prize:GetPivot(), t = 0, h = sz.Y, dark = dark,
			grow = Spring(0.03, 2.2, 0.5), turns = if S.quick then 1 elseif L >= 5 then 2 else 1.5, spinTime = if S.quick then 0.8 else 1.25 }
		S.prize.grow.g = 1
		prize:ScaleTo(S.prize.full * 0.03)
		prize.Parent = S.folder
	end
	-- the stage opens up round it: rings fly off, the crystals in front sink away, the lens comes level with it
	fx:Tween(0.6, function(e) S.sink = e end, HatchFx.InOut)
	fx:Tween(0.7, function(e) S.shotMix = e end, HatchFx.InOut)
	fx:Tween(0.8, function(e) S.reveal = e end, HatchFx.InOut)
	S.want.orbit, S.want.ring = 0, 0.55
	S.want.rays = 0.85
	-- (the toad leaps away in ~1.2 s, during the burst, so the night sheet can't cut it off here)
	S.want.night = if L >= ADDS.night then 0.92 else 0
	S.want.stars = S.want.night
	if L >= ADDS.comets then S.want.comets = 1 end
	if L >= ADDS.aurora then S.want.aurora = 1 end
	S.cam.pitch.hz, S.cam.pitch.g = 0.8, math.rad(9)

	if dark and S.prize then
		S.grade = { b = S.mood.b, c = S.mood.c, s = S.mood.s, white = 0.8 }
		Sfx.Play("Swoosh", 0.6, 0.4)
		pause(S, S.len.shape)
		-- and the light comes on
		silhouette(S.prize.model, false, keep)
		S.prize.dark = false
		if hl then
			hl.FillColor, hl.FillTransparency = S.color:Lerp(WHITE, 0.7), 0.25
			TweenService:Create(hl, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { FillTransparency = 1 }):Play()
		end
		softFlash(S, S.color, 0.45)
		shake(S, 0.5)
		kick(S, 5, 0.25)
		fx:Shockwave(flat(S.ground), w * 3, S.color, 0.6)
		fx:Shockwave(CFrame.lookAlong(S.shot.at + S.look * h * 0.7, S.look) * CFrame.Angles(math.rad(90), 0, 0), h * 1.7, S.color, 0.7, h * 0.05)
		fx:Confetti(S.shot.at + S.look * h * 0.4, h, 10 + L * 2, { S.color, WHITE, GOLD }, workspace.CurrentCamera.CFrame.LookVector)
		Sfx.Play("Perfect", 1.15, 0.5)
		if L >= 5 then Sfx.Play("Fanfare", 1, 0.5 + L * 0.05) end
	end
	-- real colours from here: almost no grading, a white key light from the camera's side, effects that keep their distance
	S.grade = { b = 0, c = 0.04, s = 0.04, white = 0.97 }
	S.glow.Color = WHITE
	TweenService:Create(S.glow, TweenInfo.new(0.6), { Brightness = 1.1 }):Play()
	S.pieces.sparks.Rate(if S.quick then 3 else 3 + L)
	if hl then
		local goal = if ink then { OutlineColor = ink, OutlineTransparency = INK_CLEAR } else { OutlineTransparency = 0.45 }
		TweenService:Create(hl, if ink then TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut) else TweenInfo.new(1), goal):Play()
	end

	labels(S)
	-- the rarest keep celebrating while you look: fireworks well behind it, left and right
	if L >= ADDS.fireworks and not S.reduced then
		local nextAt, side = 0.5, 1
		fx:Job(function(t)
			if t < nextAt then return false end
			nextAt = t + (if L >= 10 then 0.55 else 0.85) + math.random() * 0.3
			side = -side
			local right = S.look:Cross(Vector3.yAxis)
			fx:Firework(S.shot.at + S.look * h * 1.6 + right * side * h * (1 + math.random() * 0.9) + Vector3.new(0, h * (0.2 + math.random() * 0.8), 0),
				h * 0.5, if math.random() < 0.5 then S.color else GOLD)
			return false
		end)
	end
	pause(S, 0.2)
end

---------------------------------------------------------------- BEAT 7: the reroll (1 egg in 10)
-- 2026-12-22 (owner: "One in 10 times you open an egg, have the egg reroll to a rarer mutation to add surprise, add a
-- special animation for a reroll"). The server already gave the rarer one (catch.Reroll holds what the egg showed
-- first); here: WAIT... / the animal flickers white and shakes / the mutation word shatters into letters / a slot
-- machine ticks through rarer mutations, slowing down / it lands: flash, rings, confetti, "REROLL!", the animal comes
-- back in its new look and the labels show the new odds. ~2.5 s; a click plays the rest twice as fast.
local function pauseR(S, sec: number)
	local left = sec
	repeat
		left -= task.wait() * (if S.rerollFast then 2 else 1)
		check(S)
	until left <= 0
end
-- a label breaks into its letters, which fly apart and fade
local function shatterLabel(S, t: TextLabel)
	local str = t.ContentText
	local n = #str
	if n == 0 then t:Destroy() return end
	local sc = (t:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local base = S.ui.AbsolutePosition
	local mid = t.AbsolutePosition + t.AbsoluteSize / 2 - base
	local wide = t.TextBounds.X * sc
	local color = t.TextColor3
	t:Destroy()
	for i = 1, n do
		local ch = string.sub(str, i, i)
		if ch == " " then continue end
		local x = mid.X - wide / 2 + wide * (i - 0.5) / n
		local l = S.host.text(S.ui, math.floor(28 * sc + 0.5), color, { Name = "Shard", ZIndex = 8, Position = UDim2.fromOffset(x, mid.Y) })
		l.Size = UDim2.fromOffset(40, 40)
		l.Text = ch
		local away = Vector2.new((i - (n + 1) / 2) * 18 + math.random(-30, 30), math.random(-90, 60))
		local info = TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(l, info, { Position = UDim2.fromOffset(x + away.X, mid.Y + away.Y + 70), Rotation = math.random(-200, 200), TextTransparency = 1 }):Play()
		local st = l:FindFirstChildOfClass("UIStroke")
		if st then TweenService:Create(st, info, { Transparency = 1 }):Play() end
		task.delay(0.7, l.Destroy, l)
	end
end
-- the same animal, rebuilt in its new mutation, in the old one's place (keeps its outline)
local function swapPrize(S, catch)
	local z = S.prize
	if not z then return end
	local new = buildPrize(catch, S.kind, S.base)
	if not new then return end
	if S.typ == "Critter" then clearer(new, catch.Mutation, if S.level >= ADDS.night then nightColor(S.mutColor or S.color) else nil) end
	for _, e in new:GetDescendants() do
		if e:IsA("ParticleEmitter") then e.ZOffset = -eggH(S) end
	end
	new:ScaleTo(z.model:GetScale())
	new:PivotTo(z.model:GetPivot())
	local hl = z.model:FindFirstChildOfClass("Highlight")
	if hl then hl.Parent = new end
	new.Name = z.kind
	new.Parent = S.folder
	z.model:Destroy()
	z.model = new
	z.animate = animator(z.kind)
	return hl
end
local function reroll(S)
	local final = S.final
	local fx = S.fx
	local h, w = eggH(S), eggW(S)
	S.rerolling = true
	pauseR(S, 1.1) -- a moment to see what you got first
	-- WAIT...
	local waitLabel = label(S, "WAIT...", 72, WHITE, { Name = "Wait", Position = UDim2.fromScale(0.5, 0.45) }, 0.6)
	popIn(waitLabel, 2.2)
	Sfx.Play("Boom", 1.6, 0.5)
	Sfx.Play("Riser", 1.6, 0.5)
	shake(S, 0.5)
	S.prizeShake = 1
	local hl = S.prize and S.prize.model:FindFirstChildOfClass("Highlight")
	for k = 1, 3 do -- it flickers white, faster and faster
		if hl then hl.FillColor, hl.FillTransparency = WHITE, 0.05 end
		Sfx.Play("Pop", 1.1 + k * 0.2, 0.45)
		pauseR(S, 0.09)
		if hl then hl.FillTransparency = 1 end
		pauseR(S, 0.2 - k * 0.04)
	end
	if hl then hl.FillColor, hl.FillTransparency = WHITE, 0.15 end
	-- the old mutation word breaks
	local mutLabel = nil
	for _, l in S.labels or {} do
		if l.Parent and l.Name == "Mutation" then mutLabel = l end
	end
	if mutLabel then shatterLabel(S, mutLabel) end
	Sfx.Play("Shatter", 1.4, 0.6)
	waitLabel:Destroy()
	-- the slot machine: rarer mutations tick past, slowing down
	local from = if S.catch.Mutation then Config.MutationRank[S.catch.Mutation] or 0 else 0
	local pool = {}
	for _, mu in Config.Mutations do
		if (mu.Rank or 0) > from then table.insert(pool, mu) end
	end
	local slot = label(S, "?", 64, WHITE, { Name = "Slot", Position = UDim2.fromScale(0.5, 0.45) }, 0.7)
	local gap, last = 0.045, nil
	while gap < 0.24 do
		local mu = pool[math.random(1, math.max(#pool, 1))]
		if mu and mu.Name ~= last then
			last = mu.Name
			slot.Text = string.upper(mu.Name)
			slot.TextColor3 = bright(Config.MutationColor(mu.Name) or WHITE)
			popIn(slot, 1.12)
			Sfx.Play("Pop", 1.6 - gap * 2, 0.35)
		end
		pauseR(S, gap)
		gap *= 1.14
	end
	-- and it lands
	slot.Text = string.upper(final.Mutation or "?")
	local fc = Config.MutationColor(final.Mutation) or WHITE
	slot.TextColor3 = bright(fc)
	popIn(slot, 1.6)
	S.catch = final
	S.mutColor = fc
	S.color = bright(fc)
	S.finalOdds = math.max(S.speciesOdds, math.floor(tonumber(final.TotalOneIn) or S.finalOdds))
	S.prizeShake = 0
	local nhl = swapPrize(S, final)
	if nhl then
		nhl.FillColor, nhl.FillTransparency = S.color:Lerp(WHITE, 0.6), 0.1
		TweenService:Create(nhl, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { FillTransparency = 1 }):Play()
	end
	local at = if S.shot then S.shot.at else S.mid
	softFlash(S, S.color, 0.8)
	shake(S, 0.9)
	kick(S, 7, 0.3)
	fx:Shockwave(flat(S.ground), w * 3.6, S.color, 0.7)
	fx:Shockwave(CFrame.lookAlong(at + S.look * h * 0.7, S.look) * CFrame.Angles(math.rad(90), 0, 0), h * 1.9, WHITE:Lerp(S.color, 0.4), 0.7, h * 0.05)
	fx:Dome(at, h * 1.2, S.color, 0.55)
	FxLayers.Burst(at + S.look * h * 0.5, { color = S.color, size = h * 0.6, dir = Vector3.yAxis, count = 1.2, parent = S.folder })
	fx:Confetti(at + S.look * h * 0.4, h * 1.1, 26, { S.color, WHITE, GOLD, Color3.fromRGB(120, 220, 255) }, workspace.CurrentCamera.CFrame.LookVector)
	Sfx.Play("Perfect", 1.3, 0.6)
	Sfx.Play("Sparkle", 1, 0.7)
	Sfx.Play("Boom", 1.1, 0.5)
	-- REROLL!
	local banner = label(S, "REROLL!", 96, WHITE, { Name = "Reroll", Position = UDim2.fromScale(0.5, 0.3), Rotation = -6 }, 0.7)
	local g = Instance.new("UIGradient")
	g.Color, g.Rotation = RAINBOW, 0
	g.Parent = banner
	popIn(banner, 2.6)
	TweenService:Create(banner, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 6 }):Play()
	-- the labels again, with the new mutation and odds
	for _, l in S.labels or {} do if l.Parent then l:Destroy() end end
	pauseR(S, 0.5)
	slot:Destroy()
	labels(S)
	pauseR(S, 0.9)
	local s = banner:FindFirstChildOfClass("UIScale")
	if s then TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play() end
	task.delay(0.32, banner.Destroy, banner)
	S.rerolling = false
end

---------------------------------------------------------------- running it, and always cleaning up
local current = nil
local function cleanup(S)
	S.alive = false
	if S.conn then S.conn:Disconnect() end
	if S.fx then S.fx:Destroy() end
	if S.folder then S.folder:Destroy() end
	if S.built then S.built:Destroy() end -- stopped before the reveal: it was never in the workspace
	if S.ui then S.ui:Destroy() end
	if S.cc then
		TweenService:Create(S.cc, TweenInfo.new(0.3), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = WHITE }):Play()
		task.delay(0.35, S.cc.Destroy, S.cc)
	end
	-- everything comes back at once, right as the scene ends
	LocalHide.Release("CatchHatch")
	ClearView.Stop("hatch")
	StageClear.Stop() -- (this one fades back over 0.4 s)
	S.host.hideCharacter(false)
	if current == S then current = nil end
end

local function run(S)
	setup(S)
	task.wait() -- 2026-12-22: setup and clearing the stage on two frames, not one long one
	check(S)
	makeRoom(S)
	arrive(S)
	-- the animal is built now, in a calm moment, so the reveal itself doesn't hitch
	S.built = buildPrize(S.catch, S.kind, S.base)
	if S.built and S.typ == "Critter" then clearer(S.built, S.catch.Mutation, if S.level >= ADDS.night then nightColor(S.mutColor or S.color) else nil) end
	if not S.quick then grow(S) end
	local taken = S.boss ~= nil and toad(S)
	if not taken then
		charge(S)
		hush(S)
	end
	burst(S)
	if not S.quick then pause(S, 0.12) end
	S.revealing = true -- the reveal itself always plays at normal speed
	present(S)
	if S.final then reroll(S) end -- 2026-12-22: 1 egg in 10
	S.shownAt = os.clock()
	S.host.waitForClick(if S.quick then 2 elseif S.level >= 7 then 12 else 8, function() return S.alive end)
end

-- plays the whole thing; yields until it's over and everything is put back. host = what CatchCinema lends:
-- { gui, frame, text, BAR, waitForClick(seconds, alive), hideCharacter(on) }
function HatchShow.Run(catch, host)
	-- 2026-12-22 reroll: the show plays what the egg showed FIRST (catch.Reroll), then rerolls to the real catch
	local first, final = catch, nil
	if type(catch) == "table" and catch.Type == "Critter" and type(catch.Reroll) == "table" and catch.Mutation then
		local r = catch.Reroll
		first = table.clone(catch)
		first.Mutation = if type(r.Mutation) == "string" then r.Mutation else nil
		first.MutationColor = if first.Mutation then Config.MutationColor(first.Mutation) else nil
		first.OneIn = r.OneIn
		first.TotalOneIn = r.TotalOneIn or catch.TotalOneIn
		first.Rate = r.Rate or catch.Rate
		final = catch
		-- the reroll pushed it into boss odds (1 in 15M+): play the boss show for the final catch instead (the boss is
		-- picked from the egg's first result, so the reroll beat alone would skip the Cosmic Frog / Emperor)
		if HatchShow.Boss(catch.TotalOneIn) ~= HatchShow.Boss(first.TotalOneIn) then
			first, final = catch, nil
		end
	end
	local S = { alive = true, catch = first, final = final, host = host, startedAt = os.clock() } :: any
	current = S
	-- 2026-12-19 (owner): a click / tap / Space / A plays the build-up at FAST_SPEED (was: a jump to the reveal at 6x).
	-- From FAST_AFTER s, so a tug tap doesn't count. The reveal and its "click to continue" stay at normal speed.
	local skipConn = UserInputService.InputBegan:Connect(function(i)
		local t = i.UserInputType
		if not (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or i.KeyCode == Enum.KeyCode.Space
			or i.KeyCode == Enum.KeyCode.ButtonA or i.KeyCode == Enum.KeyCode.Return) then return end
		if S.rerolling then S.rerollFast = true return end
		if S.fast or S.revealing then return end
		if os.clock() - S.startedAt >= FAST_AFTER then S.fast = true end
	end)
	local ok, err = xpcall(run, function(e) return if e == ABORT then e else debug.traceback(tostring(e)) end, S)
	if S.failed then warn("[HatchShow] a frame failed: " .. tostring(S.failed))
	elseif not ok and err ~= ABORT then warn("[HatchShow] failed: " .. tostring(err)) end
	skipConn:Disconnect()
	cleanup(S)
end
-- you respawned (or something else took over): the running beat stops at its next step and Run returns
function HatchShow.Abort()
	if current then current.alive = false end
end
function HatchShow.Current() return current end -- for tests

return HatchShow
