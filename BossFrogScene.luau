--[[
	BossFrogScene (ReplicatedStorage.BossFrogScene, ModuleScript, client only), 2026-12-22 (was TitanToadScene, 2026-12-16)
	Owner 2026-12-22: "For things rarer then 1/15mill, remove the titian toad and let's make a more extravagant animation
	and add a cosmic frog. For things rarer then 1/30 mill, make an even more extravagant animation and create the
	amphibian emperor." Two bosses open the rarest eggs (HatchShow picks one by the final odds):
	  Cosmic   1 in 15M+  night falls, a galaxy turns in the sky, the frog falls from space with a comet tail and its
	                      planets circling its head, lifts the egg into orbit round itself and cracks it with a beam
	  Emperor  1 in 30M+  dusk, gold light pillars and crystal spikes burst out of the ground, the Emperor rises out of it
	                      crowned, grabs the egg, slams it: crystal shockwave, gem shards rain, a gold dome
	Called by the hatch show:

	  BossFrogScene.Play(ctx) -> true once the egg has shattered (the caller bursts and reveals straight away);
	                             false if it can't play (no model, torn down), then the caller plays its own climax.
	                             After true the boss leaves by itself (about 1.2 s) and cleans up.
	  BossFrogScene.Preload()    loads the meshes; call it in the background after join.

	ctx: boss ("Cosmic" / "Emperor"), egg, eggHeight, eggWidth, ground, look, folder, color, level, setEggControl,
	setCamera, addCrack, shake, flash, play, reduced, alive, speed, title(text, color) (the contract is in
	References/2026-12-16 Colossal Titan Toad.md; boss and title are new).

	The models are ReplicatedStorage.CosmicFrog / ReplicatedStorage.AmphibianEmperor, rigged like the Titan Toad
	(Art/Critters/TitanToad): MeshParts named Joint__Material, 10 units tall,
	front -Z, feet on Y 0, plus a "Rig" folder with every joint's Parent and Pivot. If a model is missing the Titan Toad
	stands in. Joints: Body > Throat, Tail,
	Head > Jaw, Crown, LidR/L; Body > UpperArm > Forearm > Hand > Thumb, Finger1-3; Body > Thigh > Shin > Foot (R and L).

	How it moves: everything is measured in toad units (U studs each) in the toad's own space and runs on one clock T.
	  TRACKS   keyframes per channel (body height, pitch, jaw...), each with its own times, so parts overlap
	  IK       two-bone arms and legs: planted hands and feet stay put while the body moves, and while it holds the egg
	           the palms are placed ON the egg's side, so there is no gap whatever the size
	  SPRINGS  head, crown, tail, jaw and throat lag behind the body and overshoot (follow-through)
	  EVENTS   one-shot effects at set times. Two hit-stops freeze T for a moment so the hits feel heavy.
	Effects come from one pool of parts (POOL) and every moving part goes through one BulkMoveTo a frame.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local BossFrogScene = {}

local rad, sin, cos, clamp, max, min, pi = math.rad, math.sin, math.cos, math.clamp, math.max, math.min, math.pi
local V3, CF, ANG = Vector3.new, CFrame.new, CFrame.Angles
local WHITE = Color3.new(1, 1, 1)
local HOT = Color3.fromRGB(255, 246, 200)
local GOLD = Color3.fromRGB(255, 190, 60)
local PARK = CF(0, -50000, 0)

local EGG_UNITS = 3.03 -- the egg's height in toad units: 30% of the toad
local EGG_FWD = 5.4 -- how far in front of the toad's middle the egg stands
local PALM = V3(4.0, 0, -1.9) -- middle of the right palm at rest (it faces down)
local POOL = 240 -- (2026-12-22: 150 -> 240, the bosses throw more at once)

-- the beats (seconds)
local FALL, LAND = 1.72, 2.3
local ROAR, ROAR_END = 4.15, 5.05
local GRIP, LIFT = 5.95, 6.85
local RATTLES = { { 7.0, 7.55, 0.5 }, { 7.85, 8.45, 0.72 }, { 8.8, 9.6, 1 } } -- from, to, strength
local RAISE, HIGH = 9.92, 10.52
local SLAM, IMPACT = 11.6, 11.8
local GONE = IMPACT + 1.25

---------------------------------------------------------------- easing and tracks
local EASE = {
	io = function(p) return p * p * (3 - 2 * p) end,
	inq = function(p) return p * p end,
	inc = function(p) return p * p * p end,
	out = function(p) return 1 - (1 - p) ^ 3 end,
	back = function(p) local q = p - 1 return 1 + 2.6 * q * q * q + 1.6 * q * q end, -- goes past, then settles
	hold = function(p) return if p >= 1 then 1 else 0 end,
}
-- { time, value, how it gets there }
local TRACKS = {
	-- whole toad: up (ry) and back (rz). It drops out of the sky from behind, and leaves the same way.
	ry = { { 0, 60 }, { FALL, 46, "hold" }, { LAND, 0, "inq" }, { IMPACT + 0.42, 0 }, { GONE, 75, "inq" } },
	rz = { { 0, 12 }, { FALL, 12 }, { LAND, 0, "io" }, { IMPACT + 0.42, 0 }, { GONE, 26, "inq" } },
	tuck = { { 0, 1 }, { LAND - 0.14, 0.8 }, { LAND, 0, "io" }, { IMPACT + 0.42, 0 }, { IMPACT + 0.7, 1, "out" } },
	-- body: height, forward, pitch (+ = rears up)
	by = { { 0, 0.4 }, { LAND, 0.2 }, { LAND + 0.09, -0.6, "out" }, { LAND + 0.5, 0.35, "io" }, { LAND + 0.95, 0, "io" },
		{ 3.7, 0 }, { 4.08, 0.45, "io" }, { 4.24, -0.1, "inq" }, { 4.9, 0.1, "io" }, { 5.3, 0 },
		{ GRIP, -0.45, "io" }, { GRIP + 0.2, -0.62, "io" }, { LIFT, 0.5, "back" }, { 9.6, 0.4, "io" },
		{ RAISE, -0.15, "io" }, { HIGH, 1.0, "back" }, { 11.4, 0.85, "io" }, { SLAM, 1.12, "io" }, { IMPACT, -0.42, "inc" },
		{ IMPACT + 0.12, -0.55, "out" }, { IMPACT + 0.42, -0.65, "io" }, { IMPACT + 0.6, 0.5, "out" } },
	bf = { { 0, 0 }, { LAND, -0.2 }, { LAND + 0.09, -0.6, "out" }, { LAND + 0.7, 0, "io" }, { 3.7, 0 }, { 4.08, -0.5, "io" }, { 4.24, 0.45, "inq" }, { 5.0, 0.2, "io" }, { GRIP, 0.75, "io" },
		{ LIFT, 0.2, "io" }, { RAISE, 0.1, "io" }, { HIGH, 0.3, "io" }, { SLAM, -0.05, "io" }, { IMPACT, 0.55, "inc" },
		{ IMPACT + 0.12, 0.5 }, { IMPACT + 0.32, -1, "out" }, { IMPACT + 0.6, -0.6, "io" } },
	bp = { { 0, 14 }, { LAND - 0.2, 16 }, { LAND + 0.08, -5, "inq" }, { LAND + 0.5, 4, "io" }, { LAND + 1, 0, "io" },
		{ 3.7, 0 }, { 4.08, 13, "io" }, { 4.26, 3, "inq" }, { 5.0, 1, "io" }, { GRIP, -9, "io" }, { GRIP + 0.2, -11, "io" },
		{ LIFT + 0.05, 24, "back" }, { 9.6, 22, "io" }, { RAISE, 13, "io" }, { HIGH + 0.05, 45, "back" }, { 11.4, 46, "io" },
		{ SLAM, 52, "io" }, { IMPACT, -12, "inc" }, { IMPACT + 0.3, -8, "io" }, { IMPACT + 0.5, 20, "io" }, { GONE, 30 } },
	-- head: pitch in the world (so it looks where it should whatever the body does), roll, turn
	hw = { { 0, 4 }, { LAND + 0.12, -14, "io" }, { 3.4, -12 }, { 3.75, 0, "back" }, { 4.1, -9, "io" }, { 4.26, 15, "out" },
		{ 5.0, 12 }, { 5.3, -4, "io" }, { GRIP, -6 }, { LIFT + 0.1, 2, "io" }, { 7.7, -7, "io" }, { 8.7, -9 }, { 9.7, -2, "io" },
		{ HIGH, 10, "io" }, { SLAM, 13 }, { IMPACT, -13, "inc" }, { IMPACT + 0.5, 8, "io" } },
	hr = { { 0, 0 }, { 7.55, 0 }, { 7.72, 9, "io" }, { 7.85, 4, "io" }, { 8.45, 0 }, { 8.62, -11, "io" }, { 8.8, -3, "io" }, { 9.5, 0, "io" } },
	jaw = { { 0, 0 }, { LAND, 0 }, { LAND + 0.1, 9, "out" }, { LAND + 0.5, 0, "io" }, { 4.12, 0 }, { 4.25, 35, "out" }, { 4.95, 31 }, { ROAR_END + 0.2, 0, "io" },
		{ RAISE, 0 }, { HIGH, 9, "io" }, { 11.4, 14 }, { SLAM, 18 }, { IMPACT, 27, "inq" }, { IMPACT + 0.4, 3, "io" } },
	puff = { { 0, 0 }, { 3.7, 0 }, { 4.08, 0.34, "io" }, { 4.4, -0.06, "out" }, { 5.2, 0, "io" }, { GRIP, 0.1, "io" }, { LIFT, 0 },
		{ RAISE, 0.16, "io" }, { HIGH, 0 }, { SLAM, 0.22, "io" }, { IMPACT, 0, "inq" } },
	-- lids: 1 = shut, 0 = the angry brow, below 0 = wide
	lidR = { { 0, 1 }, { 2.9, 1 }, { 3.0, -0.3, "out" }, { 3.4, 0, "io" } },
	lidL = { { 0, 1 }, { 3.08, 1 }, { 3.18, -0.3, "out" }, { 3.5, 0, "io" } },
	-- hands: 0 = planted on the ground, 1 = on the egg. The right one goes first.
	gripR = { { 0, 0 }, { 5.22, 0 }, { 5.8, 1, "io" }, { IMPACT + 0.14, 1 }, { IMPACT + 0.42, 0, "io" } },
	gripL = { { 0, 0 }, { 5.34, 0 }, { 5.9, 1, "io" }, { IMPACT + 0.16, 1 }, { IMPACT + 0.42, 0, "io" } },
	squeeze = { { 0, 0 }, { 5.7, 0 }, { GRIP + 0.04, 1, "inq" }, { IMPACT + 0.12, 1 }, { IMPACT + 0.24, 0, "out" } },
	curl = { { 0, 0 }, { 5.5, -0.25, "io" }, { 5.8, -0.2 }, { GRIP + 0.12, 1, "out" }, { IMPACT + 0.12, 1 }, { IMPACT + 0.3, 0, "io" } },
	gp = { { 0, -18 }, { GRIP, -18 }, { LIFT, 48, "io" }, { RAISE, 42, "io" }, { HIGH, 72, "io" }, { SLAM, 80 }, { IMPACT, -22, "inq" } },
	shrug = { { 0, 0 }, { 5.2, 0 }, { GRIP, 0.6, "io" }, { LIFT, 0.5 }, { RAISE, 0.4 }, { HIGH, 1.1, "io" }, { SLAM, 1.15 }, { IMPACT, 0.4, "inq" }, { IMPACT + 0.4, 0, "io" } },
	-- the egg's middle: height, forward, and how far it swings out to clear the face on the way up and down
	ey = { { 0, 1.515 }, { GRIP + 0.14, 1.515 }, { LIFT, 4.7, "back" }, { 9.6, 4.6, "io" }, { RAISE, 4.05, "io" }, { HIGH, 12.9, "io" }, { 11.4, 12.75, "io" },
		{ SLAM, 13.3, "io" }, { IMPACT, 1.515, "inq" } },
	ef = { { 0, EGG_FWD }, { GRIP + 0.14, EGG_FWD }, { LIFT, 4.95, "io" }, { RAISE, 4.8, "io" }, { HIGH, 2.2, "io" }, { SLAM, 1.6, "io" }, { IMPACT, EGG_FWD, "io" } },
	arc = { { 0, 0 }, { RAISE, 0 }, { (RAISE + HIGH) / 2, 1.3, "io" }, { HIGH, 0, "io" }, { SLAM, 0 }, { SLAM + 0.1, 1.4, "io" }, { IMPACT, 0, "io" } },
	ep = { { 0, 0 }, { LIFT, 0 }, { RAISE, 6, "io" }, { HIGH, -8, "io" }, { SLAM, -16, "io" }, { IMPACT, 0, "io" } },
	-- camera: eye height, distance, what it looks at (height, forward), angle round the toad, lens
	ch = { { 0, 2.2 }, { 1.5, 1.3, "io" }, { 4.0, 1.5 }, { 5.6, 1.7, "io" }, { 7.0, 2.6, "io" }, { 9.6, 2.4 }, { HIGH, 1.2, "io" }, { IMPACT, 2.2, "io" } },
	cd = { { 0, 15 }, { 1.55, 22, "io" }, { LAND, 21.5 }, { 3.95, 17, "io" }, { 4.3, 17, "out" }, { 5.1, 15.5, "io" }, { GRIP, 16 }, { 7.0, 14.5, "io" },
		{ 9.5, 13.6, "io" }, { HIGH, 23.5, "io" }, { 11.5, 21, "io" }, { IMPACT, 19, "inq" } },
	cy = { { 0, 2.6 }, { 1.2, 4.2, "io" }, { 1.85, 7.2, "io" }, { LAND + 0.05, 4.8, "inq" }, { 3.9, 5.2, "io" }, { 4.3, 5.8, "io" }, { GRIP, 4.2, "io" },
		{ 7.0, 5.6, "io" }, { 9.6, 5.5 }, { HIGH + 0.05, 8.1, "io" }, { SLAM, 8.2 }, { IMPACT + 0.03, 4.6, "inq" } },
	cf = { { 0, 5.4 }, { 1.5, 3.5, "io" }, { GRIP, 4 }, { HIGH, 2.4, "io" }, { IMPACT, 4, "io" } },
	ca = { { 0, 0 }, { 1.6, -5, "io" }, { LAND, -7 }, { 3.9, 9, "io" }, { 5.1, 12, "io" }, { GRIP + 0.2, -10, "io" }, { 9.6, 14, "io" }, { HIGH, 0, "io" }, { 11.5, -6, "io" }, { IMPACT, 0, "io" } },
	fov = { { 0, 50 }, { 4.1, 47, "io" }, { 4.28, 56, "out" }, { 5.1, 50, "io" }, { 10.4, 50 }, { 11.5, 45, "io" }, { IMPACT, 54, "inq" } },
}

---------------------------------------------------------------- the two bosses
-- pace: the whole timeline runs this much faster than the Titan Toad's did (Cosmic ~9 s, Emperor ~10 s to the shatter).
-- light / accent: its lights and its gold. spin: the Crown joint turns round this point (crown space), Cosmic only:
-- its orbit ring and planets go round its head. tracks: channels that replace the Titan Toad's (the rest are shared).
local VARIANTS = {
	Cosmic = {
		model = "CosmicFrog", title = "COSMIC FROG", pace = 1.3,
		glow = Color3.fromRGB(120, 230, 255), hot = Color3.fromRGB(235, 250, 255), deep = Color3.fromRGB(180, 120, 255),
		light = Color3.fromRGB(150, 130, 255), accent = Color3.fromRGB(255, 205, 90), spin = V3(0.07, 0, 1.28),
		tracks = {
			-- it never grabs the egg: the hands stay planted and the egg floats (see cosmicEgg)
			gripR = { { 0, 0 } }, gripL = { { 0, 0 } }, squeeze = { { 0, 0 } }, shrug = { { 0, 0 } },
			curl = { { 0, 0 }, { GRIP, -0.25, "io" }, { IMPACT, -0.25 }, { IMPACT + 0.3, 0, "io" } },
			by = { { 0, 0.4 }, { LAND, 0.2 }, { LAND + 0.09, -0.6, "out" }, { LAND + 0.5, 0.35, "io" }, { LAND + 0.95, 0, "io" },
				{ 3.7, 0 }, { 4.08, 0.45, "io" }, { 4.24, -0.1, "inq" }, { 4.9, 0.1, "io" }, { 5.3, 0 },
				{ GRIP, -0.2, "io" }, { LIFT, 0.35, "back" }, { 9.6, 0.25, "io" }, { RAISE, 0, "io" }, { HIGH, 0.7, "back" }, { SLAM, 0.8, "io" },
				{ IMPACT, -0.4, "inc" }, { IMPACT + 0.12, -0.5, "out" }, { IMPACT + 0.42, -0.55, "io" }, { IMPACT + 0.6, 0.5, "out" } },
			bp = { { 0, 14 }, { LAND - 0.2, 16 }, { LAND + 0.08, -5, "inq" }, { LAND + 0.5, 4, "io" }, { LAND + 1, 0, "io" },
				{ 3.7, 0 }, { 4.08, 13, "io" }, { 4.26, 3, "inq" }, { 5.0, 1, "io" }, { GRIP, -4, "io" }, { LIFT, 10, "back" },
				{ 9.6, 8, "io" }, { RAISE, 6, "io" }, { HIGH + 0.05, 22, "back" }, { SLAM, 26, "io" }, { IMPACT, -10, "inc" },
				{ IMPACT + 0.3, -6, "io" }, { IMPACT + 0.5, 12, "io" }, { GONE, 20 } },
			bf = { { 0, 0 }, { LAND, -0.2 }, { LAND + 0.09, -0.6, "out" }, { LAND + 0.7, 0, "io" }, { 3.7, 0 }, { 4.08, -0.5, "io" },
				{ 4.24, 0.45, "inq" }, { 5.0, 0.2, "io" }, { GRIP, 0.1, "io" }, { HIGH, -0.2, "io" }, { SLAM, -0.3, "io" },
				{ IMPACT, 0.5, "inc" }, { IMPACT + 0.32, -0.6, "out" }, { IMPACT + 0.6, -0.4, "io" } },
			-- the camera stays a little wider: the egg goes round the frog
			cd = { { 0, 15 }, { 1.55, 22, "io" }, { LAND, 21.5 }, { 3.95, 17, "io" }, { 4.3, 17, "out" }, { 5.1, 15.5, "io" }, { GRIP, 17 },
				{ 7.0, 19.5, "io" }, { 9.5, 18, "io" }, { HIGH, 23.5, "io" }, { 11.5, 21, "io" }, { IMPACT, 19, "inq" } },
			cy = { { 0, 2.6 }, { 1.2, 5.5, "io" }, { 1.85, 8.2, "io" }, { LAND + 0.05, 4.8, "inq" }, { 3.9, 5.2, "io" }, { 4.3, 5.8, "io" },
				{ GRIP, 4.6, "io" }, { 7.0, 5.8, "io" }, { 9.6, 5.8 }, { HIGH + 0.05, 8.1, "io" }, { SLAM, 8.2 }, { IMPACT + 0.03, 4.6, "inq" } },
		},
	},
	Emperor = {
		model = "AmphibianEmperor", title = "AMPHIBIAN EMPEROR", pace = 1.15,
		glow = Color3.fromRGB(190, 110, 255), hot = Color3.fromRGB(255, 236, 150), deep = Color3.fromRGB(150, 70, 255),
		light = Color3.fromRGB(255, 200, 90), accent = Color3.fromRGB(255, 200, 70),
		tracks = {
			-- it rises out of the ground (and sinks back into it at the end)
			ry = { { 0, -17 }, { 1.25, -17 }, { LAND - 0.1, 0.9, "out" }, { LAND + 0.25, 0, "io" }, { IMPACT + 0.42, 0 }, { GONE, -20, "inq" } },
			rz = { { 0, 0 } },
			tuck = { { 0, 0.6 }, { LAND - 0.15, 0.6 }, { LAND + 0.1, 0, "io" }, { IMPACT + 0.42, 0 }, { IMPACT + 0.7, 0.5, "out" } },
			bp = { { 0, 20 }, { LAND - 0.1, 18 }, { LAND + 0.1, -5, "inq" }, { LAND + 0.5, 4, "io" }, { LAND + 1, 0, "io" },
				{ 3.7, 0 }, { 4.08, 13, "io" }, { 4.26, 3, "inq" }, { 5.0, 1, "io" }, { GRIP, -9, "io" }, { GRIP + 0.2, -11, "io" },
				{ LIFT + 0.05, 24, "back" }, { 9.6, 22, "io" }, { RAISE, 13, "io" }, { HIGH + 0.05, 45, "back" }, { 11.4, 46, "io" },
				{ SLAM, 52, "io" }, { IMPACT, -12, "inc" }, { IMPACT + 0.3, -8, "io" }, { IMPACT + 0.5, 20, "io" }, { GONE, 0 } },
			-- longer camera moves: it starts low and wide, swings round as it rises, and pulls far out for the slam
			ch = { { 0, 0.8 }, { 1.5, 0.9 }, { 4.0, 1.5, "io" }, { 5.6, 1.7, "io" }, { 7.0, 2.6, "io" }, { 9.6, 2.4 }, { HIGH, 1.0, "io" }, { IMPACT, 2.2, "io" } },
			cd = { { 0, 26 }, { 1.4, 24, "io" }, { LAND, 21.5, "io" }, { 3.95, 17, "io" }, { 4.3, 17, "out" }, { 5.1, 15.5, "io" }, { GRIP, 16 },
				{ 7.0, 14.5, "io" }, { 9.5, 13.6, "io" }, { HIGH, 26, "io" }, { 11.5, 23, "io" }, { IMPACT, 21, "inq" } },
			cy = { { 0, 1.0 }, { 1.2, 1.4, "io" }, { LAND + 0.15, 6.2, "out" }, { 3.9, 5.2, "io" }, { 4.3, 5.8, "io" }, { GRIP, 4.2, "io" },
				{ 7.0, 5.6, "io" }, { 9.6, 5.5 }, { HIGH + 0.05, 8.1, "io" }, { SLAM, 8.2 }, { IMPACT + 0.03, 4.6, "inq" } },
			ca = { { 0, -32 }, { 1.5, -16, "io" }, { LAND + 0.3, 6, "io" }, { 3.9, 12, "io" }, { 5.1, 16, "io" }, { GRIP + 0.2, -14, "io" },
				{ 9.6, 18, "io" }, { HIGH, 0, "io" }, { 11.5, -8, "io" }, { IMPACT, 0, "io" } },
		},
	},
}
-- the tracks one boss uses: its own, then the Titan Toad's
local function tracksFor(boss: string?)
	local v = VARIANTS[boss or "Cosmic"] or VARIANTS.Cosmic
	return setmetatable(table.clone(v.tracks), { __index = TRACKS }), v
end
BossFrogScene.VARIANTS = VARIANTS

local function sample(track, t: number): number
	local n = #track
	if t <= track[1][1] then return track[1][2] end
	if t >= track[n][1] then return track[n][2] end
	for i = 2, n do
		local b = track[i]
		if t < b[1] then
			local a = track[i - 1]
			return a[2] + (b[2] - a[2]) * EASE[b[3] or "io"]((t - a[1]) / (b[1] - a[1]))
		end
	end
	return track[n][2]
end

-- where the camera is at time T (before it is pulled in front of anything): eye, what it looks at, lens
local function cameraAt(S, ROOT: CFrame, U: number, floorY: number, aspect: number, T: number): (Vector3, Vector3, number)
	local f = ROOT * (V3(0, sample(S.cy, T), -sample(S.cf, T)) * U)
	local a = rad(sample(S.ca, T) + sin(T * 0.7) * 0.8)
	local d = sample(S.cd, T)
	if aspect > 0 and aspect < 1.5 then d *= 1.5 / max(aspect, 0.6) end -- narrow screens step back, so the arms fit
	local eye = ROOT * (V3(sin(a) * d, sample(S.ch, T), -cos(a) * d - 2) * U)
	return V3(eye.X, max(eye.Y, floorY + 3.5), eye.Z), f, sample(S.fov, T)
end
-- sizes: the toad is always 3.3 eggs tall. Giant eggs are held smaller (they ease down while the camera pulls out),
-- or a Titanic toad would be a kilometre tall and stand in the next islands.
local function sizeAndPlace(full: number, ground: Vector3, look: Vector3): (number, number, CFrame)
	local held = if full <= 60 then full else 60 + (full - 60) * 0.36
	local U = held / EGG_UNITS
	local rootPos = ground + look * EGG_FWD * U
	return held, U, CFrame.lookAt(rootPos, rootPos - look) -- it faces you, the egg between you
end

-- when each lit part wakes up: eyes, ears and gem, emblem and cracks, then down the arms, legs and tail
-- (by joint: every part whose material name has "Glow" in it, so both bosses' glows work: GlowStar, GlowSwirl, GlowGem...)
local IGNITE = {
	Head = 2.86, Crown = 3.24, Body = 3.42, UpperArmR = 3.5, UpperArmL = 3.56, ForearmR = 3.54, ForearmL = 3.62, HandR = 3.66,
	HandL = 3.7, ThighR = 3.74, ThighL = 3.8, ShinR = 3.82, ShinL = 3.84, FootR = 3.85, FootL = 3.86, Tail = 3.86, Jaw = 4.1,
}
local IGNITE_SOUNDS = { { 2.9, 0.75 }, { 3.08, 0.85 }, { 3.24, 1 }, { 3.42, 0.7 }, { 3.54, 1.1 }, { 3.62, 1.2 }, { 3.74, 1.3 }, { 3.86, 1.45 } }

---------------------------------------------------------------- small maths
-- a damped spring chasing a target; small fixed steps, so it behaves the same at 30 and 144 fps
local function spring(k: number, c: number, x: number?)
	return { x = x or 0, v = 0, k = k, c = c }
end
local function stepSpring(s, target: number, dt: number)
	local n = max(1, math.ceil(dt / 0.008))
	local h = dt / n
	for _ = 1, n do
		s.v += (s.k * (target - s.x) - s.c * s.v) * h
		s.x += s.v * h
	end
	return s.x
end
-- a frame whose X runs along a bone and whose Z is the bend plane's normal
local function boneFrame(dir: Vector3, normal: Vector3): CFrame
	return CFrame.fromMatrix(Vector3.zero, dir, normal:Cross(dir).Unit, normal)
end
local function limb(s0: Vector3, e0: Vector3, w0: Vector3)
	local dir = (w0 - s0).Unit
	local pole = (e0 - s0) - dir * (e0 - s0):Dot(dir)
	local n = dir:Cross(pole).Unit
	return { L1 = (e0 - s0).Magnitude, L2 = (w0 - e0).Magnitude, pole = pole.Unit,
		f1 = boneFrame((e0 - s0).Unit, n):Inverse(), f2 = boneFrame((w0 - e0).Unit, n):Inverse() }
end
-- two-bone IK. Past full reach both bones stretch a little (cartoon arms) so the hand never leaves its target.
local function solve(l, s: Vector3, w: Vector3, pole: Vector3): (CFrame, CFrame, number)
	local d = w - s
	local dist = max(d.Magnitude, 0.01)
	local dir = d / dist
	local stretch = max(1, dist / ((l.L1 + l.L2) * 0.985))
	local a1, a2 = l.L1 * stretch, l.L2 * stretch
	dist = max(dist, math.abs(a1 - a2) + 0.01)
	local along = clamp((a1 * a1 - a2 * a2 + dist * dist) / (2 * dist), -a1, a1)
	local out = math.sqrt(max(a1 * a1 - along * along, 0))
	local p = pole - dir * pole:Dot(dir)
	p = if p.Magnitude > 1e-3 then p.Unit else dir:Cross(Vector3.xAxis).Unit
	local e = s + dir * along + p * out
	local n = dir:Cross(p).Unit
	return CF(s) * (boneFrame((e - s).Unit, n) * l.f1), CF(e) * (boneFrame((w - e).Unit, n) * l.f2), stretch
end
-- how far a finger can close before its inner face meets an egg of radius r (all in units, in the palm's plane)
local function curlFor(r: number): number
	local lo, hi = 0, rad(85)
	for _ = 1, 18 do
		local a = (lo + hi) / 2
		local ok = true
		for i = 0, 6 do
			local u = 1.15 * i / 6
			local d = 0.95 + u * cos(a) - 0.5 * sin(a)
			local n = -0.5 + u * sin(a) + 0.5 * cos(a)
			if d * d + (n - r) ^ 2 < r * r then ok = false break end
		end
		if ok then lo = a else hi = a end
	end
	return lo
end

---------------------------------------------------------------- the show
-- builds everything and returns { step(dt), cleanup(), ... }. step never yields, so a test can run it frame by frame.
function BossFrogScene._build(ctx)
	local TR, V = tracksFor(ctx.boss)
	local cosmic = V == VARIANTS.Cosmic
	local source = ReplicatedStorage:FindFirstChild(V.model) or ReplicatedStorage:FindFirstChild("TitanToad")
	local rigFolder = source and source:FindFirstChild("Rig")
	if not (source and rigFolder and ctx.egg and ctx.egg.PrimaryPart) then return nil end
	local GLOW, ACCENT = V.glow, V.accent
	local GOLD, HOT = if cosmic then GLOW else ACCENT, V.hot -- (the shared beats' two light colours, per boss)

	local full: number = ctx.eggHeight
	local eggR = ctx.eggWidth / full * EGG_UNITS / 2
	local look: Vector3 = ctx.look
	local ground: Vector3 = ctx.ground
	local held, U, ROOT = sizeAndPlace(full, ground, look)
	local rootPos = ROOT.Position

	local PIV, PAR = {}, {}
	for _, j in rigFolder:GetChildren() do
		PIV[j.Name], PAR[j.Name] = j:GetAttribute("Pivot"), j:GetAttribute("Parent")
	end
	local function rel(name: string): Vector3
		return PIV[name] - PIV[PAR[name]]
	end

	local self = { T = 0, joints = {}, done = false, dead = false, stretch = { R = 1, L = 1 }, U = U, ROOT = ROOT, pace = V.pace, boss = V.model }
	local J = self.joints
	local folder = Instance.new("Folder")
	folder.Name = "BossFrogShow"
	folder.Parent = ctx.folder

	-- the boss: clone every part once, remember where it sits on its joint
	local toad = Instance.new("Model")
	toad.Name = V.model
	local body = {} -- { part, joint, offset position, offset rotation, size }
	local glows, lids = {}, {}
	local anchorPart: BasePart, gemPart: BasePart
	for _, s in source:GetChildren() do
		if not s:IsA("BasePart") then continue end
		local p = s:Clone()
		local joint = p:GetAttribute("Rig")
		local size = s.Size * U
		p.Size = size
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.CFrame = PARK
		local row = { p = p, j = joint, at = s.Position - PIV[joint], rot = s.CFrame.Rotation, size = size, k = 1 }
		table.insert(body, row)
		local mat = string.match(p.Name, "__(.+)$") or ""
		if IGNITE[joint] and string.find(mat, "Glow") then
			table.insert(glows, { p = p, base = p.Color, at = IGNITE[joint] + (if string.find(mat, "Hot") then 0.04 else 0), last = -1,
				phase = -s.Position.Z * 0.35 + s.Position.Y * 0.2 })
			if joint == "Body" and not anchorPart then anchorPart = p end
			if (joint == "Crown" or joint == "Head") and not gemPart then gemPart = p end
		end
		if joint == "LidR" or joint == "LidL" then lids[joint] = row end
		p.Parent = toad
	end
	anchorPart = anchorPart or body[1].p
	gemPart = gemPart or body[1].p
	toad.Parent = folder
	self.toad = toad

	local aura = Instance.new("Highlight") -- the glow round its outline
	aura.FillColor, aura.OutlineColor = V.light, V.light
	aura.FillTransparency, aura.OutlineTransparency = 1, 1
	aura.DepthMode = Enum.HighlightDepthMode.Occluded
	aura.Adornee = toad
	aura.Parent = toad
	local function light(p: BasePart, range: number): PointLight
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = V.light, clamp(range * U, 8, 60), 0, false
		l.Parent = p
		return l
	end
	local bellyLight, gemLight = light(anchorPart, 9), light(gemPart, 6)

	-- embers that rise off it all the time once it has woken up
	local emberBox = Instance.new("Part")
	emberBox.Name = "Embers"
	emberBox.Anchored, emberBox.CanCollide, emberBox.CanQuery, emberBox.CanTouch, emberBox.CastShadow = true, false, false, false, false
	emberBox.Transparency = 1
	emberBox.Size = V3(8, 6, 7) * U
	emberBox.CFrame = PARK
	emberBox.Parent = folder
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.LightEmission, embers.LightInfluence = 1, 0
	embers.Color = ColorSequence.new(V.hot, V.deep)
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 0.34 * U), NumberSequenceKeypoint.new(1, 0) })
	embers.Lifetime = NumberRange.new(1.1, 2.2)
	embers.Speed = NumberRange.new(1.2 * U, 2.6 * U)
	embers.SpreadAngle = Vector2.new(25, 25)
	embers.RotSpeed = NumberRange.new(-120, 120)
	embers.Rate = 0
	embers.Parent = emberBox

	---------------------------------------------------------------- effect parts: one pool, reused
	local free, live = {}, {}
	for i = 1, POOL do
		local p = Instance.new("Part")
		p.Name = "Fx"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Transparency, p.CFrame = 1, PARK
		p.Parent = folder
		free[i] = p
	end
	local moveParts, moveCfs = {}, {}
	local function put(p: BasePart, cf: CFrame)
		local n = #moveParts + 1
		moveParts[n], moveCfs[n] = p, cf
	end
	-- fn(p, a, t): a = 0..1 through its life. When the pool is empty the effect is simply skipped.
	local function fx(shape: Enum.PartType, color: Color3, mat: Enum.Material, life: number, fn, delay: number?)
		local p = table.remove(free)
		if not p then return end
		p.Shape, p.Color, p.Material, p.Transparency = shape, color, mat, 1
		table.insert(live, { p = p, t = -(delay or 0), life = life, fn = fn })
	end
	local function stepFx(dt: number)
		for i = #live, 1, -1 do
			local e = live[i]
			e.t += dt
			if e.t >= e.life then
				e.p.Transparency = 1
				put(e.p, PARK)
				table.insert(free, e.p)
				live[i] = live[#live]
				live[#live] = nil
			elseif e.t >= 0 then
				e.fn(e.p, e.t / e.life, e.t)
			end
		end
	end
	local BALL, BLOCK, CYL = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
	local NEON, MATTE = Enum.Material.Neon, Enum.Material.SmoothPlastic
	local rng = Random.new()
	local function r(a: number, b: number): number return rng:NextNumber(a, b) end
	local FLOOR = ground + V3(0, 0.04 * U, 0)

	-- dust and debris take the colour of the ground they come out of
	local dustColor, rockColor = Color3.fromRGB(196, 176, 148), Color3.fromRGB(110, 92, 76)
	do
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { ctx.folder, ctx.egg }
		local hit = workspace:Raycast(ground + V3(0, 2, 0), V3(0, -12, 0), rp)
		if hit and hit.Instance:IsA("BasePart") and hit.Instance.Transparency < 0.5 and hit.Instance ~= workspace.Terrain then
			dustColor = dustColor:Lerp(hit.Instance.Color, 0.35)
			rockColor = rockColor:Lerp(hit.Instance.Color, 0.45)
		end
	end
	local function dust(at: Vector3, n: number, r0: number, r1: number, size: number, life: number)
		for i = 1, n do
			local a = i / n * 2 * pi + r(-0.2, 0.2)
			local d = V3(cos(a), 0, sin(a))
			local far, s, up = r1 * r(0.75, 1.1), size * r(0.7, 1.25), r(0.25, 0.9) * size
			fx(BALL, dustColor:Lerp(WHITE, r(0, 0.25)), MATTE, life * r(0.75, 1), function(p, q)
				local e = 1 - (1 - q) ^ 3
				local w = s * (0.35 + 0.65 * e) * U
				p.Size = V3(w, w, w)
				p.Transparency = 0.25 + 0.75 * q * q
				put(p, CF(at + (d * (r0 + (far - r0) * e) + V3(0, up * e, 0)) * U))
			end)
		end
	end
	local function chunks(at: Vector3, n: number, speed: number, size: number, colors: { Color3 }, from0: number?)
		for i = 1, n do
			local a = r(0, 2 * pi)
			local v = V3(cos(a) * r(0.35, 1), r(0.8, 1.7), sin(a) * r(0.35, 1)) * speed * r(0.7, 1.15)
			local s = V3(r(0.6, 1.2), r(0.5, 1), r(0.6, 1.2)) * size
			local spin = V3(r(-6, 6), r(-6, 6), r(-6, 6))
			local from = at + V3(cos(a), 0, sin(a)) * (from0 or 0.5) * U
			fx(BLOCK, colors[i % #colors + 1], MATTE, r(0.8, 1.35), function(p, q, t)
				p.Transparency = 0
				p.Size = s * U * (1 - max(0, q - 0.7) / 0.3)
				put(p, CF(from + (v * t - V3(0, 13 * t * t, 0)) * U) * ANG(spin.X * t, spin.Y * t, spin.Z * t))
			end)
		end
	end
	-- a ring of short bars; face = the frame it lies in (default flat on the ground)
	local function ring(face: CFrame, r0: number, r1: number, w: number, color: Color3, life: number, delay: number?)
		local n = 22
		for i = 1, n do
			local a = i / n * 2 * pi
			fx(BLOCK, color, NEON, life, function(p, q)
				local e = 1 - (1 - q) ^ 3
				local rr = (r0 + (r1 - r0) * e) * U
				local ww = w * (1 - q) * U + 0.02
				p.Size = V3(2 * pi * rr / n * 1.06, ww, ww)
				p.Transparency = 0.1 + 0.9 * q * q
				put(p, face * CF(cos(a) * rr, 0, sin(a) * rr) * ANG(0, -a + pi / 2, 0))
			end, delay)
		end
	end
	-- lit cracks that race out over the ground from the hit
	local function fissures(rays: number, reach: number, color: Color3, life: number, center: Vector3?)
		for i = 1, rays do
			local a = i / rays * 2 * pi + r(-0.18, 0.18)
			local at = (center or FLOOR) + V3(cos(a), 0, sin(a)) * 0.6 * U
			local w = r(0.2, 0.34)
			for k = 1, 4 do
				local len = reach / 4 * r(0.7, 1.15)
				local from = at
				a += r(-0.45, 0.45)
				at = from + V3(cos(a), 0, sin(a)) * len * U
				local cf = CFrame.lookAt(from, at)
				local ww, born = w * (1 - (k - 1) * 0.2), (k - 1) * 0.045
				fx(BLOCK, color, NEON, life, function(p, _, t)
					local grow = clamp(t / 0.06, 0, 1)
					local fade = clamp((t - life * 0.45) / (life * 0.55), 0, 1)
					p.Size = V3(ww * U * (1 - fade * 0.7), 0.06 * U, len * U * grow * 1.05)
					p.Transparency = fade * fade
					put(p, cf * CF(0, 0, -len * U * grow / 2))
				end, born)
			end
		end
	end

	---------------------------------------------------------------- the egg, the shadow, the light inside the egg
	local egg: Model = ctx.egg
	local eggStart = egg:GetPivot()
	local eggScale0 = egg:GetScale()
	local eggBase = CF(ground) * ROOT.Rotation
	local eggScaleNow = 1
	local eggColors = {}
	for _, d in egg:GetChildren() do
		if d:IsA("BasePart") and d.Transparency < 0.5 and d.Name ~= "Crack" then
			table.insert(eggColors, d.Color)
			if #eggColors >= 24 then break end
		end
	end
	if #eggColors == 0 then eggColors[1] = ctx.color end
	local leak = 0 -- how much light gets out of the egg (0..1)
	local rays = {}
	for i = 1, 9 do
		local p = table.remove(free)
		p.Shape, p.Material, p.Color = CYL, NEON, ctx.color:Lerp(HOT, 0.5)
		local a, b = i / 9 * 2 * pi * 2 + r(-0.3, 0.3), r(-0.9, 1.1)
		rays[i] = { p = p, dir = V3(cos(a) * cos(b), sin(b), sin(a) * cos(b)), len = r(0.7, 1.3), at = i / 9 }
	end
	local eggLight = Instance.new("PointLight")
	eggLight.Color, eggLight.Range, eggLight.Brightness, eggLight.Shadows = ctx.color, clamp(7 * U, 8, 60), 0, false
	eggLight.Parent = egg.PrimaryPart
	local shadow = table.remove(free)
	shadow.Shape, shadow.Material, shadow.Color = CYL, MATTE, Color3.fromRGB(14, 8, 12)

	---------------------------------------------------------------- pose
	local armRest, legRest = {}, {}
	for s, side in { [1] = "R", [-1] = "L" } do
		armRest[side] = limb(PIV["UpperArm" .. side], PIV["Forearm" .. side], PIV["Hand" .. side])
		legRest[side] = limb(PIV["Thigh" .. side], PIV["Shin" .. side], PIV["Foot" .. side])
	end
	local curlMax = curlFor(eggR)
	local sp = { head = spring(150, 15, 4), roll = spring(90, 10), yaw = spring(60, 9), crown = spring(260, 11), tail = spring(90, 8), jaw = spring(320, 18), throat = spring(140, 9) }
	local lastBody, lastPitch = nil :: number?, 0
	local eggMid = CF() -- the egg's middle in toad space

	local function rattle(T: number): (number, number) -- strength, phase
		for i, b in RATTLES do
			if T >= b[1] and T < b[2] then
				local q = (T - b[1]) / (b[2] - b[1])
				return b[3] * min(1, q * 6) * min(1, (1 - q) * 3.5), (T - b[1]) * (21 + i * 2.5)
			end
		end
		return 0, 0
	end
	self.rattle = rattle

	-- Cosmic: the egg floats up off the ground, goes once round the frog in orbit (wobbling and cracking on the way),
	-- comes back to the front, rises over its head, hangs there charging, and the beam drives it down into the ground
	local ORBIT_R, ORBIT_Y = EGG_FWD + 1.8, 6.2
	local HOVER = V3(0, 12.5, -4.4)
	local function cosmicEgg(T: number, amp: number, ph: number): CFrame
		local base = V3(0, EGG_UNITS / 2, -EGG_FWD)
		local front = V3(0, ORBIT_Y, -ORBIT_R)
		local p
		if T < GRIP then
			p = base
		elseif T < LIFT then
			p = base:Lerp(front, EASE.back((T - GRIP) / (LIFT - GRIP)))
		elseif T < 9.6 then
			local q = EASE.io((T - LIFT) / (9.6 - LIFT))
			local a = -pi / 2 + 2 * pi * q
			p = V3(cos(a) * ORBIT_R, ORBIT_Y + sin(q * 2 * pi) * 1.4, sin(a) * ORBIT_R)
		elseif T < RAISE then
			p = front + V3(0, sin((T - 9.6) * 6) * 0.15, 0)
		elseif T < HIGH then
			p = front:Lerp(HOVER, EASE.io((T - RAISE) / (HIGH - RAISE)))
		elseif T < SLAM then
			p = HOVER + V3(0, sin(T * 3) * 0.25, 0)
		elseif T < IMPACT then
			p = HOVER:Lerp(base, EASE.inq((T - SLAM) / (IMPACT - SLAM)))
		else
			p = base
		end
		p += V3(sin(ph) * 0.5 * amp, sin(ph * 2 + 0.6) * 0.3 * amp, 0)
		-- it tumbles slowly while it floats, and lands upright
		local k = clamp((T - GRIP) / 0.5, 0, 1) * (1 - clamp((T - SLAM) / (IMPACT - SLAM), 0, 1))
		return CF(p) * ANG(rad(sin(T * 1.3) * 18 * k + sin(ph * 2) * 5 * amp), T * 2.2 * k, rad(cos(T * 1.1) * 12 * k + sin(ph + 0.35) * -15 * amp))
	end
	local crownSpin = 0

	local function pose(T: number, dt: number)
		local S = TR
		local amp, ph = rattle(T)
		local charge = clamp((T - HIGH) / (SLAM - HIGH), 0, 1)
		if T >= IMPACT then charge = 0 end
		local tremor = charge * 0.05
		local wake = clamp((T - LAND - 0.6) / 1.2, 0, 1)
		local by = sample(S.by, T) + sin(T * 1.9) * 0.05 * wake + sin(T * 61) * tremor
		local bp = sample(S.bp, T) + sin(T * 1.9 - 0.6) * 0.6 * wake
		local bf = sample(S.bf, T)
		local ry, rz = sample(S.ry, T), sample(S.rz, T)
		local tuck = sample(S.tuck, T)
		-- the body is dragged along by the shaking a beat late, and the other way
		local byaw = -sin(ph - 0.9) * 5.5 * amp
		local broll = sin(ph - 0.7) * 4 * amp
		local root = CF(0, ry, rz)
		local Bj = root * CF(PIV.Body + V3(-sin(ph - 0.8) * 0.22 * amp, by, -bf)) * ANG(rad(bp), rad(byaw), rad(broll))
		J.Body = Bj

		local h = by + ry * 0.12
		local vy = if lastBody and dt > 0 then clamp((h - lastBody) / dt, -14, 14) else 0
		local vp = if lastBody and dt > 0 then clamp((bp - lastPitch) / dt, -400, 400) else 0
		lastBody, lastPitch = h, bp
		self.impulse = vy

		local hw = stepSpring(sp.head, sample(S.hw, T) + sin(ph * 0.9 - 1.4) * 3 * amp, dt)
		local hroll = stepSpring(sp.roll, sample(S.hr, T) + sin(ph - 1.2) * 6 * amp, dt)
		-- (Cosmic: its head follows the egg round its orbit)
		local follow = 0
		if cosmic and T > LIFT and T < RAISE then
			local e = eggMid.Position
			follow = clamp(math.deg(math.atan2(-e.X, -e.Z)), -38, 38) * clamp(-e.Z / 3 + 0.4, 0, 1)
		end
		local hyaw = stepSpring(sp.yaw, sin(T * 0.8) * 2.5 * wake - sin(ph - 1.5) * 5 * amp + follow, dt)
		local roar = if T > ROAR and T < ROAR_END then sin((T - ROAR) / (ROAR_END - ROAR) * pi) else 0
		local Hj = Bj * CF(rel("Head")) * ANG(rad(hw - bp), rad(hyaw - byaw * 0.5 + sin(T * 17) * 1.6 * roar), rad(hroll + sin(T * 43) * 1.1 * roar))
		J.Head = Hj
		local jaw = max(0, sample(S.jaw, T) + stepSpring(sp.jaw, clamp(-vy * 0.9, -3, 7), dt) + sin(T * 47) * 2.2 * roar)
		J.Jaw = Hj * CF(rel("Jaw")) * ANG(-rad(jaw), 0, 0)
		local crown = stepSpring(sp.crown, clamp(-vp * 0.02 - vy * 0.5, -7, 7), dt)
		J.Crown = Hj * CF(rel("Crown") + V3(0, max(0, crown) * 0.01, 0)) * ANG(rad(crown), 0, rad(-sin(ph - 1.8) * 5 * amp))
		if V.spin then
			-- the orbit ring and its planets go round its head: slowly at first, fast while it charges
			local charging = clamp((T - RAISE) / (SLAM - RAISE), 0, 1) * (if T < IMPACT + 0.3 then 1 else 0)
			crownSpin += dt * (0.5 + 1.2 * wake + 5 * charging)
			J.Crown = J.Crown * CF(V.spin) * ANG(0, crownSpin, 0) * CF(-V.spin)
		end
		for _, side in { "LidR", "LidL" } do
			local lid = sample(S[if side == "LidR" then "lidR" else "lidL"], T)
			for _, b in { 6.96, 8.6, 10.75 } do -- blinks
				local q = math.abs(T - b) / 0.08
				if q < 1 then lid = max(lid, 1 - q * q) end
			end
			if T > ROAR - 0.1 and T < ROAR_END then lid = max(lid, 0.22) end -- it squints when it roars
			J[side] = Hj * CF(rel(side) + V3(0, -0.6 * lid, 0))
			lids[side].k = 1 + 0.3 * max(0, lid)
		end
		local puff = 1 + stepSpring(sp.throat, sample(S.puff, T) + sin(T * 1.9 + 0.8) * 0.035 * wake, dt)
		self.puff = puff
		J.Throat = Bj * CF(rel("Throat"))
		-- the tail block stays upright when the body rears, and swings behind it
		local tail = stepSpring(sp.tail, clamp(vp * 0.05 + vy * 1.2, -16, 16), dt)
		J.Tail = Bj * CF(rel("Tail")) * ANG(rad(-bp * 0.92 + tail), rad(byaw * -1.6), 0)

		-- the egg, then the hands that hold it
		local ey, ef = sample(S.ey, T), sample(S.ef, T) + sample(S.arc, T)
		local up = if T >= GRIP + 0.14 then 1 else 0
		eggMid = CF(sin(ph) * 0.62 * amp, ey + sin(ph * 2 + 0.6) * 0.3 * amp + sin(T * 71) * tremor * up, -ef)
			* ANG(rad(sample(S.ep, T) + sin(ph * 2) * 5 * amp), 0, rad(sin(ph + 0.35) * -15 * amp + sin(T * 57) * charge * 1.2))
		if cosmic then eggMid = cosmicEgg(T, amp, ph) * CF(V3(sin(T * 71), sin(T * 53), 0) * tremor * up) end
		local shrug = sample(S.shrug, T)
		local sq, gp = sample(S.squeeze, T), rad(sample(S.gp, T))
		local curl = sample(S.curl, T)
		for s, side in { [1] = "R", [-1] = "L" } do
			local g = sample(S["grip" .. side], T)
			local handName = "Hand" .. side
			local palm = V3(PALM.X * s, PALM.Y, PALM.Z)
			local toWrist = PIV[handName] - palm
			-- planted on the ground (or dangling in the air)
			local rest = root * CF(PIV[handName] + V3(0.3 * s, 0.9, -0.5) * tuck) * ANG(rad(-25) * tuck, 0, rad(14 * s) * tuck)
			local hand = rest
			if g > 0 then
				local gap = eggR - 0.03 + (1 - sq) * 1.1
				local on = root * eggMid * ANG(gp, 0, 0) * CF(gap * s, 0, 0) * ANG(0, 0, -pi / 2 * s) * CF(toWrist)
				if g >= 1 then
					hand = on
				else
					hand = rest:Lerp(on, g) + V3(0.7 * s, 1.3, 0) * sin(g * pi)
				end
			end
			J[handName] = hand
			local shoulder = (Bj * rel("UpperArm" .. side)) + V3(0, 0.6, -0.5) * shrug
			local pole = armRest[side].pole:Lerp(V3(0.9 * s, -0.5, 0.35), g * 0.85)
			local a, b, st = solve(armRest[side], shoulder, hand.Position, pole)
			J["UpperArm" .. side], J["Forearm" .. side] = a, b
			self.stretch[side] = st
			local c = if curl >= 0 then curl * curlMax else curl * rad(40)
			local wig = sin(T * 5 + s) * 0.03 * wake * (1 - g)
			for k = 1, 3 do
				local n = "Finger" .. k .. side
				J[n] = hand * CF(rel(n)) * ANG(-(c * (if k == 3 then 0.9 else 1)) + wig * k + 0.25 * tuck, 0, 0)
			end
			J["Thumb" .. side] = hand * CF(rel("Thumb" .. side)) * ANG(0, 0, (max(c, -0.2) * 0.75) * s)

			local foot = root * CF(PIV["Foot" .. side] + V3(0.2 * s, -0.9, 0.9) * tuck) * ANG(rad(-38) * tuck, 0, 0)
			local hip = Bj * rel("Thigh" .. side)
			local ta, tb = solve(legRest[side], hip, foot.Position, legRest[side].pole)
			J["Thigh" .. side], J["Shin" .. side], J["Foot" .. side] = ta, tb, foot
		end
		self.eggMid = eggMid
	end

	local function place()
		for _, row in body do
			local j = J[row.j]
			local at, p = row.at, row.p
			local name = row.j
			if name == "Throat" then
				local k = math.floor(self.puff * 100 + 0.5) / 100
				if k ~= row.k then row.k = k p.Size = row.size * V3(1 + (k - 1) * 0.5, k, k) end
				at += V3(0, (1 - k) * 0.1, (1 - k) * 0.5)
			elseif name == "LidR" or name == "LidL" then
				local k = math.floor(row.k * 50 + 0.5) / 50
				if k ~= row.last then row.last = k p.Size = row.size * V3(1, k, 1) end
			elseif string.sub(name, 1, 8) == "UpperArm" or string.sub(name, 1, 7) == "Forearm" then
				-- stretched arms: the bone grows along itself (the meshes stand upright at rest, so that is their Y)
				local st = math.floor(self.stretch[string.sub(name, -1)] * 50 + 0.5) / 50
				if st ~= row.k then row.k = st p.Size = row.size * V3(1, st, 1) end
				at = V3(at.X, at.Y * st, at.Z)
			end
			put(p, ROOT * (CF(j.Position * U) * j.Rotation) * CF(at * U) * row.rot)
		end
	end

	---------------------------------------------------------------- camera
	local camCf, camFov = CFrame.lookAt(ground - look * 15 * U + V3(0, 3 * U, 0), ground), 50
	local clearFrac = 1
	local okView, ClearView = pcall(function() return require(ReplicatedStorage:FindFirstChild("ClearView")) end)
	local function stepCamera(T: number, dt: number)
		local v = workspace.CurrentCamera.ViewportSize
		local eye, f, lens = cameraAt(TR, ROOT, U, ground.Y, v.X / max(v.Y, 1), T)
		if okView and ClearView.SafeCamera then
			-- never inside a cliff: pulled in fast, let back out slowly
			local want = (eye - f).Magnitude
			local frac = clamp((ClearView.SafeCamera(f, eye) - f).Magnitude / want, 0.45, 1)
			clearFrac = if frac < clearFrac then frac else min(1, clearFrac + dt * 0.35)
			eye = f + (eye - f) * clearFrac
		end
		camCf = CFrame.lookAt(eye, f)
		camFov = lens
	end
	self.camera = function() return camCf, camFov end

	---------------------------------------------------------------- one-shot moments
	local color: Color3 = ctx.color
	local function play(name: string, pitch: number?, volume: number?) pcall(ctx.play, name, pitch, volume) end
	local stop = 0
	local function quake(power: number)
		ctx.shake(0.35 + power * 0.5)
		play("Rumble", 0.8 + power * 0.15, 0.45 + power * 0.3)
		dust(FLOOR, 10, 1.2, 3 + power * 3, 0.5 + power * 0.4, 0.8)
		chunks(FLOOR, math.floor(4 + power * 5), 3 + power * 2, 0.16, { rockColor, dustColor })
	end
	local EVENTS = {
		{ 0.35, function() quake(0.2) end },
		{ 0.85, function() quake(0.5) end },
		{ 1.3, function() quake(0.85) end },
		{ FALL - 0.1, function() play("Swoosh", 0.45, 0.8) end },
		{ LAND, function()
			stop = 0.07
			ctx.shake(1.4)
			play("Boom", 0.75, 1)
			play("Rumble", 1, 0.8)
			local at = ROOT.Position + V3(0, 0.1 * U, 0)
			dust(at, 26, 5, 14, 2.3, 1.3)
			chunks(at, 20, 8, 0.42, { rockColor, dustColor, rockColor }, 5.5)
			ring(CF(at), 4, 17, 0.5, dustColor:Lerp(GOLD, 0.5), 0.6)
		end },
		{ LAND + 0.22, function() dust(ROOT.Position, 12, 7, 11, 1.4, 1) end },
		{ ROAR, function()
			play("ToadRoar", if cosmic then 0.95 else 0.6, 1) -- (the Titan Toad: 0.72)
			play("Boom", 1.3, 0.35)
			ctx.shake(1.1)
			ctx.flash(GOLD, 0.25)
			for i = 0, 3 do -- rings of sound out of its mouth
				ring(ROOT * CF(V3(0, 6.6, -6) * U) * ANG(rad(78), 0, 0), 0.8, 8 + i, 0.22, GOLD:Lerp(WHITE, 0.3), 0.55, i * 0.17)
			end
			dust(FLOOR, 12, 2, 9, 1, 0.9)
		end },
		{ 4.45, function() ctx.shake(1) end },
		{ 4.72, function() ctx.shake(0.8) end },
		{ 5.8, function() play("Grab", 0.5, 0.7) end },
		{ GRIP, function()
			ctx.shake(0.35)
			play("Boom", 1.5, 0.3)
			dust(FLOOR, 8, 1.4, 3, 0.5, 0.5)
		end },
		{ GRIP + 0.2, function() play("Swoosh", 0.6, 0.6) dust(FLOOR, 8, 0.6, 2.6, 0.6, 0.7) end },
		{ RAISE, function() play("Swoosh", 0.5, 0.8) end },
		{ HIGH - 0.05, function() play("Riser", 1, 0.9) ctx.shake(0.4) end },
		{ SLAM, function() play("Swoosh", 0.7, 1) end },
		{ IMPACT, function()
			stop = if ctx.reduced then 0.05 else 0.13
			self.hit = true -- the egg stays whole, flat on the ground, until the hit-stop lets go
			ctx.shake(1.5)
			play("Boom", 0.6, 1)
			play("Shatter", 0.9, 1)
			fissures(9, 11, color:Lerp(HOT, 0.35), 1.5)
		end },
	}
	for _, s in IGNITE_SOUNDS do
		table.insert(EVENTS, { s[1], function() play("Perfect", s[2], 0.22) ctx.shake(0.18) end })
	end
	local crackN = 0
	for i, b in RATTLES do
		local hits = 1 + i -- 2, 3, then 4 cracks
		for k = 1, hits do
			table.insert(EVENTS, { b[1] + (b[2] - b[1]) * (k - 0.5) / hits, function()
				crackN += 1
				if crackN <= 8 then pcall(ctx.addCrack, color:Lerp(HOT, 0.4)) end
				leak = min(1, leak + 0.11)
				ctx.shake(0.3 + b[3] * 0.4)
				play("EggCrack", 0.9 + crackN * 0.06, 0.6)
				play("Pop", 0.6 + crackN * 0.07, 0.5)
				chunks(ROOT * (self.eggMid.Position * U), 3 + i, 4, 0.13, eggColors)
			end })
		end
	end

	---------------------------------------------------------------- the boss's own layer (2026-12-22)
	-- the mood: the sky goes to night (Cosmic) or a royal dusk (Emperor) on this screen only, and comes back at the shatter
	local moodSaved, moodBack = {}, false
	-- a white key light in front of the boss: the low sun is often behind it, which left it near black and its gold rust red
	local keyPart = Instance.new("Part")
	keyPart.Name = "BossKeyLight"
	keyPart.Anchored, keyPart.CanCollide, keyPart.CanQuery, keyPart.CanTouch, keyPart.CastShadow = true, false, false, false, false
	keyPart.Transparency, keyPart.Size = 1, V3(1, 1, 1)
	keyPart.CFrame = ROOT * CF(V3(0, 9, -11) * U)
	keyPart.Parent = folder
	local keyLight = Instance.new("PointLight")
	keyLight.Color, keyLight.Range, keyLight.Brightness, keyLight.Shadows = Color3.fromRGB(255, 246, 235), clamp(26 * U, 20, 60), 0, false
	keyLight.Parent = keyPart
	TweenService:Create(keyLight, TweenInfo.new(1.2), { Brightness = if cosmic then 1.6 else 2 }):Play()
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "BossMood"
	tint.Parent = Lighting
	local function remember(inst: Instance?, props: { string })
		if not inst then return end
		local t = {}
		for _, k in props do
			local ok, v = pcall(function() return (inst :: any)[k] end)
			if ok then t[k] = v end
		end
		moodSaved[inst] = t
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local sky = Lighting:FindFirstChildOfClass("Sky")
	remember(Lighting, { "ClockTime", "Ambient", "OutdoorAmbient" })
	remember(atmosphere, { "Density", "Haze", "Glare", "Color", "Decay" })
	remember(sky, { "StarCount" })
	local function moodTo(goals, sec: number)
		for inst, g in goals do
			pcall(function() TweenService:Create(inst, TweenInfo.new(sec, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), g):Play() end)
		end
	end
	local function moodRestore(sec: number)
		if moodBack then return end
		moodBack = true
		moodTo(moodSaved, sec)
		if keyLight.Parent then TweenService:Create(keyLight, TweenInfo.new(sec), { Brightness = 0 }):Play() end
		pcall(function() TweenService:Create(tint, TweenInfo.new(sec), { TintColor = WHITE, Saturation = 0, Contrast = 0, Brightness = 0 }):Play() end)
		task.delay(sec + 0.1, function() tint:Destroy() end)
	end
	self.moodRestore = moodRestore
	if cosmic then
		moodTo({
			[Lighting] = { ClockTime = 0.4, Ambient = Color3.fromRGB(110, 100, 155), OutdoorAmbient = Color3.fromRGB(125, 115, 175) },
			[atmosphere or tint] = if atmosphere then { Density = 0.25, Haze = 0, Glare = 0, Color = Color3.fromRGB(70, 55, 140), Decay = Color3.fromRGB(40, 20, 90) } else {},
			[tint] = { TintColor = Color3.fromRGB(220, 210, 255), Saturation = 0.1, Contrast = 0.06 },
		}, 1.4)
		if sky then sky.StarCount = 5000 end
	else
		moodTo({
			[Lighting] = { ClockTime = 17.7, Ambient = Color3.fromRGB(165, 145, 165), OutdoorAmbient = Color3.fromRGB(190, 165, 185) },
			[atmosphere or tint] = if atmosphere then { Haze = 1.2, Color = Color3.fromRGB(255, 190, 160), Decay = Color3.fromRGB(120, 60, 140) } else {},
			[tint] = { TintColor = Color3.fromRGB(255, 245, 250), Saturation = 0.05, Contrast = 0.05 },
		}, 1.2)
	end

	-- parts the boss keeps for the whole scene (not from the pool)
	local function own(shape: Enum.PartType, c: Color3, mat: Enum.Material): BasePart
		local p = Instance.new("Part")
		p.Name = "BossFx"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Shape, p.Color, p.Material, p.Transparency, p.CFrame = shape, c, mat, 1, PARK
		p.Parent = folder
		return p
	end
	local function worldOf(joint: string, off: Vector3): Vector3
		local j = J[joint]
		return if j then ROOT * ((j * CF(off)).Position * U) else ROOT.Position
	end
	local function titleCard()
		if ctx.title then pcall(ctx.title, V.title, if cosmic then GLOW else ACCENT) end
	end

	local galaxy, beam, beamCore, pillars, crystals = {}, nil, nil, {}, {}
	local trailIn, starIn, shardIn = 0, 0.6, 0
	local DISC = ROOT * CF(0, 15 * U, 42 * U) * ANG(rad(68), 0, rad(18)) -- the galaxy's plane, high up behind the frog
	if cosmic then
		-- a spiral galaxy: two arms of glowing dots and a bright core, turning slowly
		local core = own(BALL, Color3.fromRGB(255, 225, 250), NEON)
		galaxy[1] = { p = core, r = 0, a = 0, s = 4.2 }
		for arm = 0, 1 do
			for i = 1, 22 do
				local q = i / 22
				local c = Color3.fromRGB(255, 170, 240):Lerp(Color3.fromRGB(150, 110, 255), min(1, q * 1.6)):Lerp(GLOW, max(0, q - 0.55) * 2)
				table.insert(galaxy, { p = own(BALL, c, NEON), r = 1.2 + q * 15, a = arm * pi + q * 3.4 + r(-0.15, 0.15), s = 1.5 - q * 0.9, y = r(-0.4, 0.4) })
			end
		end
		beam, beamCore = own(CYL, GLOW, NEON), own(CYL, WHITE, NEON)
		table.insert(EVENTS, { 0.15, function() play("SparkleTail", 0.7, 0.8) play("Riser", 0.55, 0.45) end })
		table.insert(EVENTS, { 1.1, function() play("Swoosh", 0.35, 0.9) end })
		table.insert(EVENTS, { LAND, function()
			ring(CF(ROOT.Position + V3(0, 0.15 * U, 0)), 2, 20, 0.7, GLOW, 0.8)
			ring(CF(ROOT.Position + V3(0, 0.2 * U, 0)), 1, 13, 0.5, ACCENT, 0.7, 0.1)
			play("Sparkle", 0.7, 0.8)
		end })
		table.insert(EVENTS, { LAND + 0.35, function() titleCard() play("Chime", 0.75, 0.7) end })
		table.insert(EVENTS, { GRIP - 0.15, function() play("SparkleTail", 1.2, 0.6) end }) -- the egg lifts off
		table.insert(EVENTS, { SLAM - 0.45, function() play("Riser", 1.7, 0.8) play("Sparkle", 0.6, 0.7) end })
		table.insert(EVENTS, { SLAM, function() play("Swoosh", 1.4, 1) ctx.flash(GLOW, 0.3) end })
	else
		-- gold light pillars round the back half, crystal spikes between them (the front stays open for the camera)
		for i = 0, 7 do
			local a = rad(-12 + i * 29)
			table.insert(pillars, { p = own(CYL, ACCENT:Lerp(WHITE, 0.25), NEON), at = V3(cos(a) * 13, 0, sin(a) * 13), t0 = 0.25 + i * 0.13 })
		end
		for i = 0, 13 do
			local a = rad(-25 + i * 17 + r(-4, 4))
			local far = r(8, 10.5)
			local tall = r(4.5, 8)
			table.insert(crystals, { p = own(BLOCK, V.deep:Lerp(WHITE, r(0, 0.2)), NEON), at = V3(cos(a) * far, 0, sin(a) * far), tall = tall,
				w = r(1.1, 1.7), tilt = CFrame.lookAt(Vector3.zero, V3(cos(a), 0, sin(a))) * ANG(rad(-r(14, 26)), 0, 0) * ANG(0, rad(45), 0),
				t0 = 0.55 + i * 0.11 })
			table.insert(EVENTS, { 0.55 + i * 0.11, function()
				local at = ROOT * (V3(cos(a) * far, 0.1, sin(a) * far) * U)
				chunks(at, 3, 4, 0.2, { rockColor, V.deep })
				if i % 3 == 0 then play("Shatter", 1.3 + i * 0.03, 0.25) end
			end })
		end
		for i = 0, 7 do
			table.insert(EVENTS, { 0.25 + i * 0.13, function() play("Perfect", 0.6 + i * 0.08, 0.2) end })
		end
		table.insert(EVENTS, { 0.1, function() play("Rumble", 0.6, 0.9) ctx.shake(0.5) end })
		table.insert(EVENTS, { 1.25, function() fissures(10, 9, ACCENT, 1.6, ROOT.Position + V3(0, 0.05 * U, 0)) play("Boom", 0.5, 0.7) ctx.shake(0.9) end })
		table.insert(EVENTS, { LAND, function()
			ring(CF(ROOT.Position + V3(0, 0.15 * U, 0)), 3, 22, 0.8, ACCENT, 0.9)
			ring(CF(ROOT.Position + V3(0, 0.2 * U, 0)), 2, 15, 0.6, GLOW, 0.8, 0.12)
		end })
		table.insert(EVENTS, { LAND + 0.3, function() titleCard() play("Fanfare", 0.85, 0.7) play("Jingle", 0.8, 0.6) end })
		table.insert(EVENTS, { IMPACT, function()
			-- the crystal shockwave: three rings of spikes burst out of the ground, one after the other
			for w = 1, 3 do
				for i = 1, 10 do
					local a = i / 10 * 2 * pi + w * 0.3
					local at = FLOOR + V3(cos(a), 0, sin(a)) * (2.5 + w * 3) * U
					local tall, wid = r(2.5, 4) + w * 0.6, r(0.8, 1.2)
					local tilt = CFrame.lookAt(Vector3.zero, V3(cos(a), 0, sin(a))) * ANG(rad(-25), 0, 0) * ANG(0, rad(45), 0)
					fx(BLOCK, if i % 3 == 0 then ACCENT else V.deep:Lerp(WHITE, 0.15), NEON, 0.95, function(p, q)
						local up = if q < 0.2 then EASE.back(q / 0.2) else 1 - EASE.inq(max(0, q - 0.6) / 0.4)
						local h = tall * U * max(up, 0.02)
						p.Size = V3(wid * U, h, wid * U)
						p.Transparency = 0.05 + 0.6 * max(0, q - 0.6) / 0.4
						put(p, CF(at) * tilt * CF(0, h / 2 - 0.2 * U, 0))
					end, (w - 1) * 0.07)
				end
			end
			play("Shatter", 0.7, 1)
		end })
	end
	local function bossStep(T: number, dt: number)
		if cosmic then
			-- the galaxy fades in and turns
			local show = clamp((T - 0.3) / 1.6, 0, 1) * (1 - clamp((T - IMPACT - 0.6) / 1, 0, 1))
			for _, g in galaxy do
				local a = g.a + T * 0.22
				local s = g.s * U * (1 + 0.12 * sin(T * 3 + g.r))
				g.p.Size = V3(s, s, s)
				g.p.Transparency = 1 - show * (if g.r == 0 then 0.55 else 0.85)
				put(g.p, DISC * CF(cos(a) * g.r * U, (g.y or 0) * U, sin(a) * g.r * U))
			end
			-- shooting stars across the sky
			starIn -= dt
			if starIn <= 0 and T < GONE then
				starIn = r(0.35, 0.8)
				local from = DISC * V3(r(-30, 30) * U, r(-6, 6) * U, r(-20, 10) * U)
				local dir = V3(r(-1, 1), r(-0.6, -0.2), r(-0.3, 0.3)).Unit
				fx(BLOCK, WHITE:Lerp(GLOW, r(0, 0.6)), NEON, 0.7, function(p, q)
					local l = 6 * U * (1 - q * 0.5)
					p.Size = V3(0.18 * U, 0.18 * U, l)
					p.Transparency = 0.1 + 0.9 * q
					put(p, CFrame.lookAt(from + dir * q * 40 * U, from + dir * (q * 40 * U + 1)))
				end)
			end
			-- its comet tail while it falls out of space, then the egg's sparkle trail while it floats
			trailIn -= dt
			while trailIn <= 0 do
				trailIn += 0.035
				local at
				if T < LAND - 0.05 and J.Body then
					at = worldOf("Body", V3(r(-2, 2), r(-1, 3), r(-2, 2)))
				elseif T > GRIP and T < SLAM and self.eggMid then
					at = ROOT * (self.eggMid.Position * U) + V3(r(-0.5, 0.5), r(-0.5, 0.5), r(-0.5, 0.5)) * U
				end
				if not at then break end
				local c = if rng:NextNumber() < 0.3 then ACCENT else GLOW:Lerp(V.deep, rng:NextNumber())
				local s0 = (if T < LAND then r(0.8, 1.6) else r(0.25, 0.5)) * U
				fx(BALL, c, NEON, r(0.45, 0.8), function(p, q)
					local s = s0 * (1 - q)
					p.Size = V3(s, s, s)
					p.Transparency = 0.15 + 0.85 * q
					put(p, CF(at + V3(0, q * 0.6 * U, 0)))
				end)
			end
			-- the beam: from its mouth into the egg, and down with it
			local on = if T > SLAM - 0.45 and T < IMPACT + 0.06 then 1 else 0
			if on > 0 and J.Jaw then
				local from = worldOf("Jaw", V3(0, 0.2, -2.7))
				local to = ROOT * (self.eggMid.Position * U)
				local len = (to - from).Magnitude
				local thick = if T < SLAM then 0.35 + 0.15 * sin(T * 60) else 1.3
				beam.Size = V3(len, thick * U, thick * U)
				beam.Transparency = if T < SLAM then 0.45 else 0.2
				beamCore.Size = V3(len, thick * 0.45 * U, thick * 0.45 * U)
				beamCore.Transparency = 0.05
				local cf = CFrame.lookAt(from:Lerp(to, 0.5), to) * ANG(0, pi / 2, 0)
				put(beam, cf)
				put(beamCore, cf)
			elseif beam.Transparency < 1 then
				beam.Transparency, beamCore.Transparency = 1, 1
				put(beam, PARK)
				put(beamCore, PARK)
			end
		else
			for _, pl in pillars do
				local q = clamp((T - pl.t0) / 0.5, 0, 1)
				local out = clamp((T - IMPACT - 0.5) / 1, 0, 1)
				if q > 0 and out < 1 then
					local flare = if T > IMPACT then math.exp(-(T - IMPACT) * 3) * 1.2 else 0
					local tall = 70 * U * EASE.out(q)
					local w = (1.1 + 0.15 * sin(T * 5 + pl.t0 * 9) + flare) * U * (1 - out)
					pl.p.Size = V3(tall, w, w)
					pl.p.Transparency = 0.35 + 0.15 * sin(T * 4 + pl.t0 * 7) + 0.5 * out
					put(pl.p, ROOT * CF(pl.at * U + V3(0, tall / 2, 0)) * ANG(0, 0, pi / 2))
				elseif out >= 1 and pl.p.Transparency < 1 then
					pl.p.Transparency = 1
					put(pl.p, PARK)
				end
			end
			for _, c in crystals do
				local q = clamp((T - c.t0) / 0.35, 0, 1)
				local sink = clamp((T - IMPACT - 0.6) / 0.8, 0, 1)
				if q > 0 and sink < 1 then
					local h = c.tall * U
					local rise = EASE.back(q) - EASE.inq(sink)
					c.p.Size = V3(c.w * U, h, c.w * U)
					c.p.Transparency = 0.12 + 0.1 * sin(T * 3 + c.t0 * 5)
					put(c.p, ROOT * CF(c.at * U) * c.tilt * CF(0, h / 2 - h * (1 - rise) - 0.3 * U, 0))
				elseif sink >= 1 and c.p.Transparency < 1 then
					c.p.Transparency = 1
					put(c.p, PARK)
				end
			end
			-- gem shards rain for a while after the slam
			if T > IMPACT and T < IMPACT + 1.8 then
				shardIn -= dt
				while shardIn <= 0 do
					shardIn += 0.045
					local at = FLOOR + V3(r(-13, 13), r(18, 26), r(-13, 13)) * U
					local s = r(0.35, 0.8) * U
					local spin = V3(r(-8, 8), r(-8, 8), r(-8, 8))
					local c = if rng:NextNumber() < 0.35 then ACCENT else V.deep:Lerp(GLOW, rng:NextNumber())
					fx(BLOCK, c, NEON, r(1.3, 1.9), function(p, q, t)
						p.Size = V3(s, s * 1.6, s)
						p.Transparency = 0.05 + max(0, q - 0.8) * 4
						put(p, CF(at - V3(0, 14 * t * t * U + 3 * t * U, 0)) * ANG(spin.X * t, spin.Y * t, spin.Z * t))
					end)
				end
			end
		end
	end
	local function bossShatter(k: number)
		moodRestore(1.6)
		if cosmic then
			-- a supernova: a white star swells and goes cyan, star shards fly flat out, two tilted rings
			fx(BALL, WHITE, NEON, 0.9, function(p, q)
				local s = (2 + 22 * EASE.out(q)) * k * U
				p.Size = V3(s, s, s)
				p.Color = WHITE:Lerp(GLOW, q)
				p.Transparency = 0.15 + 0.85 * q
				put(p, CF(FLOOR + V3(0, EGG_UNITS * 0.5 * U, 0)))
			end)
			for i = 1, 16 do
				local a = i / 16 * 2 * pi
				local d = V3(cos(a), r(-0.15, 0.35), sin(a)).Unit
				fx(BLOCK, if i % 2 == 0 then ACCENT else GLOW, NEON, r(0.8, 1.1), function(p, q)
					local s = 0.9 * U * (1 - q * 0.7)
					p.Size = V3(s, s, s * 0.3)
					p.Transparency = 0.05 + 0.95 * q * q
					put(p, CF(FLOOR + V3(0, EGG_UNITS * 0.5 * U, 0) + d * EASE.out(q) * 16 * k * U) * ANG(0, a, q * 6))
				end)
			end
			ring(CF(FLOOR + V3(0, 1.5 * U, 0)) * ANG(rad(70), 0, rad(25)), 1, 14 * k, 0.5 * k, V.deep, 0.8)
			ring(CF(FLOOR + V3(0, 1.5 * U, 0)) * ANG(rad(-65), 0, rad(-30)), 1, 12 * k, 0.4 * k, GLOW, 0.8, 0.06)
			play("SparkleTail", 1.15, 0.9)
		else
			-- the gold dome
			fx(BALL, ACCENT, NEON, 1.1, function(p, q)
				local s = (3 + 30 * EASE.out(q)) * k * U
				p.Size = V3(s, s, s)
				p.Color = HOT:Lerp(ACCENT, q)
				p.Transparency = 0.3 + 0.7 * q
				put(p, CF(FLOOR))
			end)
			ring(CF(FLOOR), 2, 24 * k, 0.9 * k, ACCENT, 1.1, 0.05)
			ring(CF(FLOOR + V3(0, 0.1 * U, 0)), 1.5, 18 * k, 0.6 * k, V.deep, 1, 0.12)
			play("Boom", 0.5, 1)
			play("SparkleTail", 0.9, 0.9)
		end
	end

	table.sort(EVENTS, function(a, b) return a[1] < b[1] end)
	-- what flies when the hit-stop lets go: the same frame Play returns, so the reveal's own burst lands on top of it
	local function shatter()
		ctx.flash(color:Lerp(WHITE, 0.4), 0.5)
		local k = full / held -- the burst is as big as the real egg
		local mid = FLOOR + V3(0, EGG_UNITS * 0.5 * U, 0)
		ring(CF(FLOOR), 1.5, 15 * k, 0.6 * k, color:Lerp(WHITE, 0.3), 0.6)
		ring(CF(FLOOR), 1, 9 * k, 0.4 * k, GOLD, 0.7, 0.08)
		chunks(mid, 22, 8.5 * k ^ 0.5, 0.45 * k ^ 0.5, eggColors)
		dust(FLOOR, 14, 2, 10 * k, 1.6 * k, 1.1)
		for i = 1, 2 do -- the pillar of light
			local c = if i == 1 then HOT else color
			fx(CYL, c, NEON, 0.95, function(p, q)
				local w = (if i == 1 then 0.75 else 1.7) * k * U * (min(1, q * 9) * (1 - q) ^ 1.6 + 0.01)
				local tall = min(90 * U, 2000) * min(1, q * 7 + 0.15)
				p.Size = V3(tall, w, w)
				p.Transparency = (if i == 1 then 0.1 else 0.6) + 0.4 * q * q
				put(p, CF(FLOOR + V3(0, tall / 2, 0)) * ANG(0, 0, pi / 2))
			end)
		end
		bossShatter(k)
	end

	---------------------------------------------------------------- one frame
	local nextEvent, streakIn, released = 1, 0, false
	function self.step(dt: number)
		if self.dead then return end
		dt = min(dt, 0.1)
		local slow = dt
		if stop > 0 then -- hit-stop: the toad freezes, the effects crawl
			stop -= dt
			slow, dt = dt * 0.15, 0
			if stop <= 0 and self.hit and not released then
				released, self.shattered = true, true
				shatter()
				self.done = true
			end
		end
		self.T += dt
		local T = self.T
		while EVENTS[nextEvent] and T >= EVENTS[nextEvent][1] do
			EVENTS[nextEvent][2]()
			nextEvent += 1
		end
		table.clear(moveParts)
		table.clear(moveCfs)
		if T < GONE then
			pose(T, dt)
			place()
			put(emberBox, ROOT * (CF(J.Body.Position * U) * J.Body.Rotation) * CF(0, 1.5 * U, -2 * U))
		elseif toad.Parent then
			toad:Destroy()
			embers.Rate = 0
		end
		stepCamera(T, dt)
		bossStep(T, dt)

		-- glow: each rune wakes with a flare, then breathes in a wave that runs down the body; charging speeds it up
		local charge = if T >= IMPACT then 0 else clamp((T - HIGH + 0.1) / (SLAM - HIGH), 0, 1)
		local roar = if T > ROAR and T < ROAR_END then 1 else 0
		local lit = 0
		for _, g in glows do
			local on = T - g.at
			local v = 0
			if on > 0 then
				local flare = math.exp(-on * 3.2) * 1.1
				v = min(1, on / 0.08) * (0.82 + 0.16 * sin(T * 3.1 - g.phase)) + flare
				v += charge * (0.5 + 0.4 * sin(T * (9 + charge * 9) - g.phase * 2)) + roar * 0.35
				if T > IMPACT then v += math.exp(-(T - IMPACT) * 4) * 0.8 end
			end
			v = math.floor(clamp(v, 0, 2) * 40 + 0.5) / 40
			lit += v
			if v ~= g.last then
				g.last = v
				local ember = Color3.new(g.base.R * 0.2, g.base.G * 0.12, g.base.B * 0.1) -- asleep: a dark ember
				g.p.Color = if v <= 1 then ember:Lerp(g.base, v) else g.base:Lerp(HOT, (v - 1) * 0.8)
			end
		end
		lit /= #glows
		if T < GONE then
			aura.OutlineTransparency = 1 - clamp(lit * 0.55, 0, 0.85)
			aura.FillTransparency = 1 - clamp((lit - 0.6) * 0.12 + charge * 0.12, 0, 0.22)
			bellyLight.Brightness, gemLight.Brightness = lit * 2.2, lit * 1.8
			embers.Rate = math.floor(clamp(lit, 0, 1.6) * (if T > IMPACT then 50 else 22) + charge * 30)
		end

		-- energy pulled into the egg while it is held high
		if charge > 0 and T < SLAM then
			streakIn -= dt
			while streakIn <= 0 do
				streakIn += 0.03 - charge * 0.017
				local a, b = r(0, 2 * pi), r(-0.7, 0.9)
				local d = V3(cos(a) * cos(b), sin(b), sin(a) * cos(b))
				local far, len = r(6, 10), r(1.4, 2.8)
				fx(BLOCK, if rng:NextNumber() < 0.5 then GOLD else color:Lerp(WHITE, 0.3), NEON, r(0.32, 0.5), function(p, q)
					local mid = ROOT * (self.eggMid.Position * U)
					local e = q * q
					local dist = (far * (1 - e) + 0.8 * e) * U
					local l = len * (0.3 + q) * (1 - q * 0.6) * U
					p.Size = V3(0.17 * U, 0.17 * U, l)
					p.Transparency = clamp(0.9 - q * 1.4, 0, 1)
					put(p, CFrame.lookAt(mid + d * dist, mid) * CF(0, 0, l / 2))
				end)
			end
		end

		-- the shadow that falls over the egg before anything is there to cast it
		if cosmic and T < LAND + 0.5 then -- (the Emperor comes up out of the ground: no shadow from above)
			local q = clamp((T - 0.75) / (LAND - 0.75), 0, 1)
			local w = (3 + 11 * q * q) * U
			shadow.Size = V3(0.05 * U, w, w)
			shadow.Transparency = 1 - 0.62 * min(1, q * 1.6) * clamp((LAND + 0.5 - T) / 0.5, 0, 1)
			put(shadow, CF(rootPos + look * -2.2 * U + V3(0, 0.06 * U, 0)) * ANG(0, 0, pi / 2))
		elseif shadow.Transparency < 1 then
			shadow.Transparency = 1
			put(shadow, PARK)
		end

		-- the egg
		if not self.shattered then
			local k = held / full
			if k < 0.999 and eggScaleNow > k then
				eggScaleNow = 1 + (k - 1) * EASE.io(clamp((T - 0.15) / 1.35, 0, 1))
				if T >= 1.5 then eggScaleNow = k end
				egg:ScaleTo(eggScale0 * eggScaleNow)
			end
			if T < (if cosmic then GRIP else GRIP + 0.14) then -- (Cosmic: it floats up from GRIP, see cosmicEgg)
				-- on the ground: it settles, then trembles with every footfall
				local q = EASE.io(clamp(T / 0.5, 0, 1))
				local tr = if T < LAND then clamp(T / LAND, 0, 1) else math.exp(-(T - LAND) * 2.5) * 2
				local wob = ANG(rad(sin(T * 37) * 1.6 * tr), 0, rad(sin(T * 43 + 1) * 2.2 * tr))
				local hop = if T > LAND and T < LAND + 0.35 then sin((T - LAND) / 0.35 * pi) * 0.5 * U else 0
				egg:PivotTo(eggStart:Lerp(eggBase, q) * CF(0, hop, 0) * wob)
				self.eggMid = CF(0, EGG_UNITS / 2 + hop / U, -EGG_FWD)
			else
				local m = self.eggMid
				egg:PivotTo(ROOT * (CF(m.Position * U) * m.Rotation) * CF(0, -EGG_UNITS / 2 * U, 0))
			end
			local glow = min(1.6, leak + charge * 0.7)
			eggLight.Brightness = glow * 4
			local mid = ROOT * (self.eggMid.Position * U)
			for i, q in rays do
				local s = clamp(glow * 1.5 - q.at * 0.9, 0, 1)
				if s > 0 then
					local l = (1.1 + 2.1 * q.len * s * (1 + 0.15 * sin(T * 19 + i * 2))) * U
					local w = (0.1 + 0.16 * s) * U
					local d = (self.eggMid.Rotation * ANG(0, T * 0.5, 0)) * q.dir
					d = ROOT:VectorToWorldSpace(d)
					q.p.Size = V3(l, w, w)
					q.p.Transparency = 0.86 - 0.4 * s
					put(q.p, CFrame.lookAt(mid + d * (l / 2 + 0.3 * U), mid + d * (l + U)) * ANG(0, pi / 2, 0))
				end
			end
		elseif self.hidden == nil then
			self.hidden = true
			for _, d in egg:GetDescendants() do
				if d:IsA("BasePart") then d.Transparency = 1
				elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Trail") then d.Enabled = false end
			end
			for _, q in rays do q.p.Transparency = 1 put(q.p, PARK) table.insert(free, q.p) end
			eggLight.Brightness = 0
		end

		stepFx(slow)
		if #moveParts > 0 then workspace:BulkMoveTo(moveParts, moveCfs, Enum.BulkMoveMode.FireCFrameChanged) end
		if T > GONE + 0.4 and #live == 0 then self.finished = true end
	end
	self.liveCount = function() return #live end
	self.eggRadius, self.curlMax = eggR, curlMax

	function self.cleanup(restoreEgg: boolean?)
		if self.dead then return end
		self.dead = true
		if restoreEgg and egg.Parent then
			pcall(function()
				egg:ScaleTo(eggScale0)
				egg:PivotTo(eggBase)
			end)
			eggLight:Destroy()
		end
		moodRestore(0.35) -- (already on its way back after a shatter; this is for a torn-down scene)
		folder:Destroy()
	end
	return self
end

---------------------------------------------------------------- public
function BossFrogScene.Play(ctx): boolean
	local show = BossFrogScene._build(ctx)
	if not show then return false end
	local failed: string? = nil
	ctx.setEggControl(true)
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		-- a torn-down scene (respawn, next catch) ends here too, so nothing is left running
		local gone = not ctx.alive() or ctx.folder.Parent == nil
		local ok, err = true, nil
		-- a click: 1.25x (HatchShow); pace: each boss's own tempo
		if not gone then ok, err = xpcall(show.step, debug.traceback, dt * show.pace * (if ctx.speed then ctx.speed() else 1)) end
		if gone or not ok or show.finished then
			conn:Disconnect()
			if not ok then failed = err end
			if not show.done and not failed then failed = "torn down" end
			show.cleanup(not show.done)
		end
	end)
	ctx.setCamera(function() return show.camera() end)
	while not show.done and not failed do task.wait() end
	if failed then
		ctx.setCamera(nil)
		ctx.setEggControl(false)
		if failed ~= "torn down" then warn("[BossFrogScene] " .. failed) end
		return false
	end
	return true
end

-- the room the scene will need, for StageClear (nothing is built). eggHeight / ground / look as in Play's ctx.
-- { U, ROOT, cameras = { { eye, focus, fov } }, body = { lo, hi }, space = { { lo, hi } } }; body and space are in toad
-- units in ROOT's frame (-Z = toward you)
function BossFrogScene.Plan(eggHeight: number, ground: Vector3, look: Vector3, aspect: number, boss: string?)
	local TR = tracksFor(boss)
	local _, U, ROOT = sizeAndPlace(eggHeight, ground, look)
	local cameras = {}
	for T = 0, IMPACT + 0.4, 0.25 do
		local eye, focus, fov = cameraAt(TR, ROOT, U, ground.Y, aspect, T)
		table.insert(cameras, { eye = eye, focus = focus, fov = fov })
	end
	local up, back = 0, 0
	for _, k in TR.ry do up = max(up, k[2]) end
	for _, k in TR.rz do back = max(back, k[2]) end
	local space = {
		{ V3(-8.5, 0, -8.5), V3(8.5, 15, 8.5) }, -- (Cosmic: the egg's orbit goes round it)
		{ V3(-6, 8, -5.5), V3(6, up + 11, back + 6) }, -- out of the sky, and away again
	}
	if boss == "Emperor" then table.insert(space, { V3(-11, 0, -3), V3(11, 9, 11) }) end -- its crystal spikes
	return { U = U, ROOT = ROOT, cameras = cameras,
		body = { V3(-6.5, 0, -7.5), V3(6.5, 15, 6) }, -- arms out, the egg held high
		space = space }
end

function BossFrogScene.Preload()
	local list = {}
	for _, v in VARIANTS do
		local model = ReplicatedStorage:FindFirstChild(v.model)
		if model then table.insert(list, model) end
	end
	if #list > 0 then pcall(function() ContentProvider:PreloadAsync(list) end) end
end

return BossFrogScene
