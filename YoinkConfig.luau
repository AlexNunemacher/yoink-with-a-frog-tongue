--[[
	YoinkConfig (ReplicatedStorage.YoinkConfig, ModuleScript, shared)
	Numbers for the core yoink, used by both the server (rules) and the client (aim, visuals).
	Change balance here, not in the scripts.
]]
local YoinkConfig = {}

-- how far the tongue reaches, in studs, for a given tongue length (the +1-per-bug stat)
-- log curve that keeps growing slowly forever: 0 -> 12 studs, 100 -> 28, 1K -> 40, 10K -> 51, 100K -> 63, cap 75
function YoinkConfig.Reach(tongue: number): number
	return math.min(12 + 5 * math.log(1 + math.max(tongue, 0) / 4), 75)
end
YoinkConfig.REACH_LAG_MARGIN = 6 -- extra studs the server allows for lag

YoinkConfig.COOLDOWN = 0.35 -- seconds between yoinks (Tongue Speed will lower this later)
YoinkConfig.TONGUE_OUT = 0.09 -- seconds for the tongue to reach the target
YoinkConfig.TONGUE_BACK = 0.14
YoinkConfig.CARRY_LIMIT = 4 -- critters you can carry before visiting your pond (hotbar slots 2-5)

-- bugs: yoink = instant, they add tongue length
YoinkConfig.Bugs = {
	Fly = { Gain = 1, Weight = 90, Color = Color3.fromRGB(40, 40, 48) },
	GoldenFly = { Gain = 5, Weight = 10, Color = Color3.fromRGB(255, 205, 40), Display = "Golden Fly" },
}

-- critters: yoink starts a tug-of-war. Rate = coins per second in your pond (Phase 5).
-- Pull = how hard they pull back (progress lost per second). Phase 6 fills in the full lists.
YoinkConfig.Critters = {
	Duckling = { Emoji = "🐥", Rarity = "Common", Rate = 1, Pull = 0.18, Chance = 1 },
}

-- tug-of-war
YoinkConfig.TUG_START = 0.35 -- starting progress (0..1)
YoinkConfig.TUG_START_PERFECT = 0.6
-- (tug tap power and critter pull now come from EconomyConfig.TapPower / EconomyConfig.Pull)
YoinkConfig.TUG_TAP = 0.075 -- progress per tap at Strength 1
YoinkConfig.TUG_TAP_PER_STRENGTH = 0.01
YoinkConfig.TUG_MAX_TAPS_PER_SECOND = 14 -- the server ignores faster taps (autoclickers)
YoinkConfig.TUG_TIMEOUT = 10

-- Perfect Yoink ring: shrinks every CYCLE seconds; hitting inside the window = PERFECT
YoinkConfig.RING_CYCLE = 1.1
YoinkConfig.RING_PERFECT_FROM = 0.78 -- phase (0..1) where the green window starts
YoinkConfig.RING_PERFECT_TO = 0.96
function YoinkConfig.RingPhase(serverTime: number): number
	return (serverTime % YoinkConfig.RING_CYCLE) / YoinkConfig.RING_CYCLE
end

-- catch rolls
YoinkConfig.Mutations = { -- checked in order; chance is 1 in N
	{ Name = "Golden", OneIn = 30, Mult = 5, Color = "#FFD23F" },
}
YoinkConfig.PERFECT_MUTATION_BOOST = 3 -- perfect yoink makes mutations 3x as likely
YoinkConfig.Sizes = {
	{ Name = "Small", Weight = 30, Mult = 0.8 },
	{ Name = "Normal", Weight = 50, Mult = 1 },
	{ Name = "Large", Weight = 16, Mult = 1.5 },
	{ Name = "Huge", Weight = 4, Mult = 2.5 },
}

-- how many of each thing live in a spawn area
YoinkConfig.Spawning = {
	Tutorial = { Bugs = 7, Critters = 1, GoldenChance = 0 },
	Default = { Bugs = 9, Critters = 2, GoldenChance = 0.08 },
	RESPAWN_MIN = 3,
	RESPAWN_MAX = 7,
}

return YoinkConfig
