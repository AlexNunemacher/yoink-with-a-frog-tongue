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

YoinkConfig.COOLDOWN = 0.35 -- default seconds between yoinks (the Tongue Speed stat lowers it: EconomyConfig.Stats)
YoinkConfig.TONGUE_OUT = 0.09 -- seconds for the tongue to reach the target
YoinkConfig.TONGUE_BACK = 0.14
YoinkConfig.CARRY_LIMIT = 4 -- starting belly; the Belly Size stat raises it to 12 (EconomyConfig.Stats)

-- bugs: yoink = instant, they add tongue length
-- Gain is multiplied by the zone's BugGain (EconomyConfig). Golden Flies come from GoldenChance + pity,
-- the rest are picked by Weight. Average gain per bug ~1.2x a Fly (the balance sim assumed ~1.3 incl. gold).
YoinkConfig.Bugs = {
	Fly = { Gain = 1, Weight = 85, Color = Color3.fromRGB(40, 40, 48) },
	Butterfly = { Gain = 2, Weight = 10, Color = Color3.fromRGB(255, 150, 40) },
	Dragonfly = { Gain = 3, Weight = 4, Color = Color3.fromRGB(60, 150, 255) },
	Beetle = { Gain = 5, Weight = 1, Color = Color3.fromRGB(40, 170, 90) },
	GoldenFly = { Gain = 5, Weight = 0, Color = Color3.fromRGB(255, 205, 40), Display = "Golden Fly" },
}

-- critters: yoink starts a tug-of-war. Their coins/s and pull strength come from EconomyConfig
-- (zone x rarity). Weight = how often each one spawns in its zone (each zone's weights add up to 100).
-- Models: CritterModels (block placeholders until Phase 12).
YoinkConfig.Critters = {
	-- Zone 1: Lily Marsh
	Duckling = { Emoji = "🐥", Rarity = "Common", Zone = 1, Weight = 35 },
	Snail = { Emoji = "🐌", Rarity = "Common", Zone = 1, Weight = 30 },
	Turtle = { Emoji = "🐢", Rarity = "Uncommon", Zone = 1, Weight = 15 },
	Newt = { Emoji = "🦎", Rarity = "Uncommon", Zone = 1, Weight = 10 },
	Crayfish = { Emoji = "🦞", Rarity = "Rare", Zone = 1, Weight = 7 },
	Koi = { Emoji = "🐟", Rarity = "Epic", Zone = 1, Weight = 2.5 },
	Swan = { Emoji = "🦢", Rarity = "Legendary", Zone = 1, Weight = 0.5 },
	-- Zone 2: Garden
	Bunny = { Emoji = "🐰", Rarity = "Common", Zone = 2, Weight = 35 },
	Caterpillar = { Emoji = "🐛", Rarity = "Common", Zone = 2, Weight = 30 },
	Hedgehog = { Emoji = "🦔", Rarity = "Uncommon", Zone = 2, Weight = 15 },
	Mouse = { Emoji = "🐭", Rarity = "Uncommon", Zone = 2, Weight = 10 },
	Squirrel = { Emoji = "🐿️", Rarity = "Rare", Zone = 2, Weight = 7 },
	Hummingbird = { Emoji = "🐦", Rarity = "Epic", Zone = 2, Weight = 2.5 },
	Peacock = { Emoji = "🦚", Rarity = "Legendary", Zone = 2, Weight = 0.5 },
}
YoinkConfig.RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
YoinkConfig.ZONE_NAMES = { "Lily Marsh", "Garden", "Farm", "Jungle", "Safari", "Arctic" }

-- every critter in a zone, rarest last (Frogedex order)
function YoinkConfig.CrittersInZone(zone: number): { string }
	local list = {}
	for name, c in YoinkConfig.Critters do
		if c.Zone == zone then table.insert(list, name) end
	end
	local rank = {}
	for i, r in YoinkConfig.RARITY_ORDER do rank[r] = i end
	table.sort(list, function(a, b)
		local ca, cb = YoinkConfig.Critters[a], YoinkConfig.Critters[b]
		if ca.Rarity ~= cb.Rarity then return rank[ca.Rarity] < rank[cb.Rarity] end
		return ca.Weight > cb.Weight
	end)
	return list
end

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
YoinkConfig.Mutations = { -- checked in order (rarest first); chance is 1 in N
	{ Name = "Rainbow", OneIn = 250, Mult = 10, Color = "#FF7BE0" },
	{ Name = "Golden", OneIn = 30, Mult = 5, Color = "#FFD23F" },
}
YoinkConfig.PERFECT_MUTATION_BOOST = 3 -- perfect yoink makes mutations 3x as likely
YoinkConfig.Sizes = {
	{ Name = "Small", Weight = 30, Mult = 0.8 },
	{ Name = "Normal", Weight = 50, Mult = 1 },
	{ Name = "Large", Weight = 16, Mult = 1.5 },
	{ Name = "Huge", Weight = 4, Mult = 2.5 },
}

-- decorations (Phase 6): yoinked from the world, placed around your pond automatically (best first,
-- up to the pond size's DecorSlots, EconomyConfig.Pond.Sizes). Buff = what the decor boosts:
--   Coins   = +x% pond income      Luck    = mutations x(1 + x) as likely
--   Size    = Large/Huge x(1 + x) as likely      Offline = +x to the offline share (0.25 -> 0.35)
-- A Golden decor doubles its buff, a Rainbow one triples it. A duplicate (same or worse mutation) sells.
YoinkConfig.Decor = {
	LilyLamp = { Display = "Lily Lamp", Emoji = "🏮", Rarity = "Common", Weight = 45, Buff = "Coins", Value = 0.05 },
	GardenGnome = { Display = "Garden Gnome", Emoji = "🧙", Rarity = "Uncommon", Weight = 28, Buff = "Luck", Value = 0.10 },
	MushroomRing = { Display = "Mushroom Ring", Emoji = "🍄", Rarity = "Rare", Weight = 15, Buff = "Size", Value = 0.15 },
	FrogFountain = { Display = "Frog Fountain", Emoji = "⛲", Rarity = "Epic", Weight = 9, Buff = "Offline", Value = 0.10 },
	ToadStatue = { Display = "Golden Toad Statue", Emoji = "🗿", Rarity = "Legendary", Weight = 3, Buff = "Coins", Value = 0.15 },
}
YoinkConfig.DECOR_MUTATION_MULT = { Golden = 2, Rainbow = 3 }
-- giant-flower Blooms are harder to reach, so they roll rarer decor: weight x this per rarity
YoinkConfig.BLOOM_RARITY_BOOST = { Common = 1, Uncommon = 1.5, Rare = 2.5, Epic = 3.5, Legendary = 4 }

-- "+5% coins", "+10% luck"... for the UI and notices
function YoinkConfig.DecorBuffText(name: string, mutation: string?): string
	local d = YoinkConfig.Decor[name]
	if not d then return "" end
	local v = d.Value * (mutation and YoinkConfig.DECOR_MUTATION_MULT[mutation] or 1)
	local words = { Coins = "coins", Luck = "luck", Size = "big-critter chance", Offline = "offline earnings" }
	return "+" .. math.floor(v * 100 + 0.5) .. "% " .. (words[d.Buff] or d.Buff)
end

-- helpful items (Phase 6): instant power-ups, used the moment you yoink them
YoinkConfig.Items = {
	LuckyClover = { Display = "Lucky Clover", Emoji = "🍀", Weight = 30, Seconds = 120, Color = Color3.fromRGB(80, 220, 90) },
	SpeedyFly = { Display = "Speedy Fly", Emoji = "⚡", Weight = 25, Seconds = 60, Color = Color3.fromRGB(255, 230, 60) },
	MagnetMoth = { Display = "Magnet Moth", Emoji = "🧲", Weight = 15, Seconds = 30, Color = Color3.fromRGB(220, 80, 255) },
	StickyHoney = { Display = "Sticky Honey", Emoji = "🍯", Weight = 15, Color = Color3.fromRGB(255, 170, 30) },
	CoinBag = { Display = "Coin Bag", Emoji = "💰", Weight = 15, Seconds = 60, Color = Color3.fromRGB(255, 210, 60) }, -- 60 s of your income
}
YoinkConfig.LUCKY_CLOVER_MULT = 2 -- mutations x2 as likely
YoinkConfig.SPEEDY_FLY_MULT = 1.6 -- walk speed
YoinkConfig.MAGNET_INTERVAL = 0.4 -- the moth grabs one bug in reach this often
YoinkConfig.COIN_BAG_MIN = 50

-- how many of each thing live in a spawn area
YoinkConfig.Spawning = {
	Tutorial = { Bugs = 7, Critters = 1, GoldenChance = 0 }, -- tutorial pond: Fly + Duckling only
	Default = { Bugs = 12, Critters = 3, Items = 1, GoldenChance = 0.08 },
	RESPAWN_MIN = 3,
	RESPAWN_MAX = 7,
	-- decor, items and blooms come back slower (they're the rare finds)
	ITEM_RESPAWN = { 45, 90 },
	DECOR_RESPAWN = { 120, 240 },
	BLOOM_RESPAWN = { 90, 180 },
}

return YoinkConfig
