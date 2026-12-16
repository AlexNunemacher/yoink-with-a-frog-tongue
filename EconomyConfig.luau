--[[
	EconomyConfig (ReplicatedStorage.EconomyConfig, ModuleScript, shared)
	THE balance sheet. Every progression number lives here so the curve can be tuned in one place.
	Design + simulation: vault note "Balance and Progression".

	Targets (average player, no Robux; casual players ~40% slower):
	  ~5-7 min   Garden (250 👅) + evolve to Frog + swing. Reach 12 -> ~30 studs. "I got way better."
	  ~13 min    Zone 3       ~40 min  Zone 4    ~47 min Bullfrog    ~1h40  Zone 5
	  ~4h        King Frog    ~5h      Zone 6    ~15h  Cosmic Frog (max evolution = the end goal)
	  Session 35 (owner): the whole game, to max evolution, should take ~15 hours of play.
	  Checked with ServerStorage.PacingSim (copy: Scripts/PacingSim.luau): print(require(game.ServerStorage.PacingSim).Run())
	Rules:
	  - Gains grow ~x3 per zone, costs/gates grow ~x7-13 per zone -> time per step keeps rising.
	  - Every upgrade's FIRST levels are big and cheap; later levels shrink (diminishing returns).
	  - 2026-12-15 (owner): tugs are TAP FAST fights (no holding). A Common at a comfy 6 taps/s takes what it always
	    took (5 s); every rarity up needs faster tapping (TugCurves). Perfect Yoink is a bonus.
	  - You never lose progress (no reset on evolve, failed tugs cost nothing).
]]
local EconomyConfig = {}

---------------------------------------------------------------- zones
-- Gate = tongue needed. BugGain = tongue per normal bug there (Golden x5).
-- CritterRate = coins/s of a Common critter there (Uncommon x2, Rare x4, Epic x10, Legendary x30).
-- Strength = the Strength a player usually has on arrival (tug difficulty is tuned to it).
-- v163b (owner: "rebalance the game so that it takes 30 hours total to beat"): first 30-hour fit (replaced by v163c):
-- with PacingSim (average player, active play) to: Garden 4 min, Farm 12, Jungle 29, Bullfrog 46, Safari 1h07,
-- King 1h49, Arctic 2h18, Desert 3h17, Cosmic 4h19, Haunted 4h57, Reef 6h55, Dino 9h29, Magma Frog 11h05,
-- Circus 12h35, Magma Forge 15h53, Sakura 20h02, Nebula 24h45, Celestial Frog 27h06, Celestial Kingdom 29h55 (= beaten).
-- v163c (owner: "make it easier so each area scales ... 5 or 10 minutes to beat the first 2 and have it take longer later"):
-- PacingSim fixed (it averaged every island's themed bugs into every zone, so it thought bugs gave ~2.6x more tongue
-- than they do: the owner saw ~2000 a bug in the Arctic and 2+ hours to the Desert). Re-fitted to a curve where each
-- area takes ~1.4x longer than the one before (gates grow ~5-6x per island, like top simulators' 4-5x early on):
-- Garden 5 min, Farm 11, Jungle 21, Bullfrog 28, Safari 36, King 46, Arctic 57, Desert 1h28, Cosmic 1h48,
-- Haunted 2h10, Reef 3h11, Dino 4h37, Magma Frog 5h34, Circus 6h38, Magma Forge 9h28, Sakura 13h23, Nebula 18h51,
-- Celestial Frog 23h40, Celestial Kingdom 29h48 (= beaten).
EconomyConfig.Zones = {
	{ Name = "Lily Marsh", Gate = 0, BugGain = 1, CritterRate = 1, Strength = 1 },
	-- gates x2.5 on 2026-12-08: bugs now give 1-20 tongue each (avg ~2.5), so the old gates came too fast
	{ Name = "Garden", Gate = 250, BugGain = 3, CritterRate = 4, Strength = 30 }, -- v163j (owner: "make the garden unlock at 200 for the tutorial"): was 300; v163k (owner: "change it to 250 for the garden"): 250
	-- gates (2026-12-08 v2): Garden 250 -> Farm 750 (x3), then ~x7-8 per zone
	-- session 35 (15-hour game): Farm 750 -> 1.5K, Jungle 6K -> 15K, Safari 50K -> 150K, Arctic 400K -> 2M
	{ Name = "Farm", Gate = 1_700, BugGain = 10, CritterRate = 16, Strength = 300 },
	{ Name = "Jungle", Gate = 8_700, BugGain = 30, CritterRate = 65, Strength = 3_000 },
	{ Name = "Safari", Gate = 50_000, BugGain = 90, CritterRate = 260, Strength = 30_000 },
	{ Name = "Arctic", Gate = 330_000, BugGain = 270, CritterRate = 1_050, Strength = 300_000 },
	-- v158: 9 new islands up the spiral. Gates x6, bugs x3, critters x4 per island.
	{ Name = "Sunscorch Desert", Gate = 1_900_000, BugGain = 810, CritterRate = 4_200, Strength = 3_000_000 },
	{ Name = "Haunted Hollow", Gate = 12_000_000, BugGain = 2_400, CritterRate = 17_000, Strength = 30_000_000 },
	{ Name = "Coral Reef", Gate = 64_000_000, BugGain = 7_300, CritterRate = 67_000, Strength = 300_000_000 },
	{ Name = "Dino Valley", Gate = 290_000_000, BugGain = 22_000, CritterRate = 270_000, Strength = 3_000_000_000 },
	{ Name = "Candy Circus", Gate = 1_500_000_000, BugGain = 66_000, CritterRate = 1_070_000, Strength = 30_000_000_000 },
	{ Name = "Magma Forge", Gate = 7_600_000_000, BugGain = 200_000, CritterRate = 4_300_000, Strength = 300_000_000_000 },
	-- v163h (month-of-play sim, MonthSim: the last island never came in 30 days of play; 4-7 day gaps): last three gates lowered
	{ Name = "Sakura Temple", Gate = 28_000_000_000, BugGain = 600_000, CritterRate = 17_000_000, Strength = 3_000_000_000_000 },
	{ Name = "Cosmic Nebula", Gate = 110_000_000_000, BugGain = 1_800_000, CritterRate = 69_000_000, Strength = 30_000_000_000_000 },
	{ Name = "Celestial Kingdom", Gate = 450_000_000_000, BugGain = 5_400_000, CritterRate = 275_000_000, Strength = 300_000_000_000_000 },
}
-- session 30b: Strength TIERS. Every tier you reach makes bigger critters (Big, Huge, Giant...) more
-- likely: +15% weight on every size above normal per tier. Shown in the gym as "NEXT TIER".
EconomyConfig.StrengthTiers = { 30, 300, 3_000, 30_000, 300_000, 3_000_000, 30_000_000, 300_000_000, 3_000_000_000, 30_000_000_000, 300_000_000_000, 3_000_000_000_000, 30_000_000_000_000, 300_000_000_000_000, 3_000_000_000_000_000, 30_000_000_000_000_000 } -- v159: + 5 tiers for the new lollipops
EconomyConfig.TIER_SIZE_BONUS = 0.15
function EconomyConfig.StrengthTier(strength: number): number
	local t = 0
	for i, need in EconomyConfig.StrengthTiers do if (strength or 0) >= need then t = i end end
	return t
end
-- v157 (owner: "make it so that strength increases your luck instead"): Strength no longer makes tugs faster or
-- critters bigger. It's LUCK: x(1 + 0.3 per x10 strength). Strength 1 = x1, 30 = x1.44, 3K = x2.04,
-- 300K = x2.64, 30M = x3.24, 3B = x3.84. Multiplies with tongue, evolution, decor and clover luck.
-- Luck makes mutations likelier AND nudges sizes above Normal (LuckSizeBonus).
function EconomyConfig.StrengthLuck(strength: number?): number
	-- v159 (owner: "make the luck scale a little more in the gym"): 0.3 -> 0.4 per x10 strength.
	-- Strength 30 = x1.59, 3K = x2.39, 300K = x3.19, 30M = x3.99, 3B = x4.79
	return 1 + 0.4 * math.log10(math.max(strength or 1, 1))
end
function EconomyConfig.LuckSizeBonus(luck: number?): number
	return math.max((luck or 1) - 1, 0) * 0.25
end
function EconomyConfig.StrengthSizeBonus(_strength: number): number
	return 0 -- v157: strength is luck now (kept so old callers don't break)
end
EconomyConfig.RarityRate = { Common = 1, Uncommon = 2, Rare = 4, Epic = 10, Legendary = 30, Mythic = 100 }
EconomyConfig.RarityPull = { Common = 1, Uncommon = 1.15, Rare = 1.3, Epic = 1.5, Legendary = 1.75, Mythic = 2 }

-- v161b (owner: "easier to get tongues, like get more from bugs"): every bug gives x1.35 tongue
EconomyConfig.BUG_TONGUE_MULT = 1.35
function EconomyConfig.BugGain(zone: number): number
	local z = EconomyConfig.Zones[zone] or EconomyConfig.Zones[1]
	return z.BugGain * EconomyConfig.BUG_TONGUE_MULT
end

-- v163e (owner: "dont let people take from areas that they havent unlocked"): an island is open once your tongue
-- reaches its gate. YoinkService refuses yoinks there, YoinkClient will not aim at them, and the Magnet Moth /
-- Auto-Yoink skip them (bugs on a locked island could be grabbed from its bridge).
function EconomyConfig.ZoneOpen(data, zone: number?): boolean
	local z = EconomyConfig.Zones[zone or 1]
	return z == nil or (data and data.Tongue or 0) >= (z.Gate or 0)
end

---------------------------------------------------------------- evolution (no reset: it costs coins, keeps everything)
-- session 35: evolve coin costs raised (owner: "not enough"): Bullfrog 60K -> 250K, King 30M -> 100M, Cosmic 2B -> 5B
-- session 35: every evolution also multiplies your mutation luck (LuckMult: Frog x1.1, Bullfrog x1.3, King x1.75, Cosmic x2.5)
EconomyConfig.Evolutions = {
	{ Name = "Tadpole", Tongue = 0, Coins = 0, TongueMult = 1, CoinMult = 1, LuckMult = 1, Unlocks = { "Yoink" } },
	{ Name = "Frog", Tongue = 250, Coins = 0, TongueMult = 1, CoinMult = 1, LuckMult = 1.1, Unlocks = { "Super Hop" } }, -- free, at the Garden gate
	-- session 35 (15-hour game): Bullfrog 6K/250K -> 18K/1M, King 400K/100M -> 1.2M/300M, Cosmic 10M/5B -> 25M/25B
	{ Name = "Bullfrog", Tongue = 15_000, Coins = 550_000, TongueMult = 1.5, CoinMult = 1.5, LuckMult = 1.3, Unlocks = { "Double Jump", "Belly Flop" } },
	{ Name = "King Frog", Tongue = 110_000, Coins = 12_000_000, TongueMult = 2.5, CoinMult = 2.25, LuckMult = 1.75, Unlocks = { "Lily Dash" } },
	{ Name = "Cosmic Frog", Tongue = 4_700_000, Coins = 1_300_000_000, TongueMult = 4, CoinMult = 3.5, LuckMult = 2.5, Unlocks = { "Super Yoink" } },
	-- v159: two more for the new islands (no new ability: bigger multipliers)
	{ Name = "Magma Frog", Tongue = 690_000_000, Coins = 1_100_000_000_000, TongueMult = 6, CoinMult = 5, LuckMult = 3.5, Unlocks = { "x6 👅, x5 Coins, x3.5 Luck" } },
	{ Name = "Celestial Frog", Tongue = 420_000_000_000, Coins = 9_400_000_000_000_000, TongueMult = 9, CoinMult = 7.5, LuckMult = 5, Unlocks = { "x9 👅, x7.5 Coins, x5 Luck" } },
}

---------------------------------------------------------------- pond (Phase 5)
EconomyConfig.INVENTORY_SLOTS = 100 -- critters you can keep out of the pond
EconomyConfig.Pond = {
	START_SLOTS = 6,
	SLOTS_PER_UPGRADE = 2,
	MAX_SLOTS = 42, -- v159: 30 -> 42 (3 more pond sizes)
	FIRST_SLOT_COST = 150, -- then x3 each time: 150, 450, 1.35K, 4K, 12K ...
	SLOT_COST_GROWTH = 3,
	MUTATION_AVG_BONUS = 1.13, -- only for the simulator: average income boost from sizes/mutations
	OFFLINE_SHARE = 0.25, -- offline you earn 25% of your income...
	OFFLINE_CAP_HOURS = 2, -- ...for up to 2 hours (upgrade later). A natural stopping point.
	SELL_SECONDS = 60, -- a critter that doesn't fit (pond full and it's not better) sells for 60 s of its income
	-- Pond Size (Bucky's second sign) raises how many slots you're ALLOWED to buy. Grows visibly in Phase 12.
	Sizes = {
		{ Name = "Lily Pond", Cost = 0, MaxSlots = 10, DecorSlots = 3 },
		{ Name = "Big Pond", Cost = 2_000, MaxSlots = 16, DecorSlots = 4 },
		{ Name = "Lake", Cost = 40_000, MaxSlots = 22, DecorSlots = 5 },
		{ Name = "Lagoon", Cost = 800_000, MaxSlots = 26, DecorSlots = 6 },
		{ Name = "Sky Pond", Cost = 15_000_000, MaxSlots = 30, DecorSlots = 8 },
		-- v159: 3 more for the new islands
		{ Name = "Crystal Lagoon", Cost = 2_000_000_000, MaxSlots = 34, DecorSlots = 9 },
		{ Name = "Rainbow Sea", Cost = 300_000_000_000, MaxSlots = 38, DecorSlots = 10 },
		{ Name = "Star Ocean", Cost = 40_000_000_000_000, MaxSlots = 42, DecorSlots = 12 },
	},
	-- a duplicate decor sells for this x the zone's CritterRate coins
	DECOR_SELL = { Common = 40, Uncommon = 100, Rare = 300, Epic = 1_000, Legendary = 4_000 },
}

---------------------------------------------------------------- decor buffs (Phase 6)
-- the decor that counts: your best ones, up to the pond size's DecorSlots
local RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 }
local function mutRank(name: string?): number
	local Yoink = require(script.Parent:WaitForChild("YoinkConfig"))
	return name and Yoink.MutationRank[name] or 0
end
function EconomyConfig.DecorSlots(data): number
	for _, s in EconomyConfig.Pond.Sizes do
		if s.Name == data.Pond.Size then return s.DecorSlots end
	end
	return EconomyConfig.Pond.Sizes[1].DecorSlots
end
function EconomyConfig.ActiveDecor(data): { any }
	local list = table.clone(data.Pond.Decor or {})
	table.sort(list, function(a, b)
		local ra, rb = RANK[a.Rarity] or 0, RANK[b.Rarity] or 0
		if ra ~= rb then return ra > rb end
		return mutRank(a.Mutation) > mutRank(b.Mutation)
	end)
	local n = EconomyConfig.DecorSlots(data)
	for i = #list, n + 1, -1 do list[i] = nil end
	return list
end
-- total bonus of one buff type from active decor (0.05 = +5%)
function EconomyConfig.DecorBonus(data, buff: string): number
	local Yoink = require(script.Parent:WaitForChild("YoinkConfig"))
	local sum = 0
	for _, d in EconomyConfig.ActiveDecor(data) do
		local info = Yoink.Decor[d.Name]
		if info and info.Buff == buff then
			sum += info.Value * Yoink.DecorMutationMult(d.Mutation)
		end
	end
	return sum
end
-- coins/s of a whole pond: critter rates x evolution x (1 + decor coin bonus)
-- gamepass perks saved in data.Gamepasses (ShopService fills it from real passes and from bundles)
local function hasPass(data, pass: string): boolean
	return data.Gamepasses ~= nil and data.Gamepasses[pass] == true
end
EconomyConfig.HasPass = hasPass
-- v163h: Frogedex island sets. Catch every critter of an island -> +5% coins and +5% luck for good, per island
-- (15 islands = +75%). A reason to go back and finish the old islands. Shown in the Frogedex (CollectionUI).
EconomyConfig.DEX_SET_BONUS = 0.05
local zoneCritters -- [zone] = { names }, built once
local function crittersOf(zone: number): { string }
	if not zoneCritters then
		zoneCritters = {}
		local Yoink = require(script.Parent:WaitForChild("YoinkConfig"))
		for name, c in Yoink.Critters do
			zoneCritters[c.Zone] = zoneCritters[c.Zone] or {}
			table.insert(zoneCritters[c.Zone], name)
		end
	end
	return zoneCritters[zone] or {}
end
function EconomyConfig.DexSetDone(data, zone: number): boolean
	local list = crittersOf(zone)
	if #list == 0 then return false end
	local dex = data and data.Frogedex or {}
	for _, name in list do if not dex[name] then return false end end
	return true
end
function EconomyConfig.DexSetsDone(data): number
	local n = 0
	for z = 1, #EconomyConfig.Zones do if EconomyConfig.DexSetDone(data, z) then n += 1 end end
	return n
end
function EconomyConfig.DexSetMult(data): number
	return 1 + EconomyConfig.DEX_SET_BONUS * EconomyConfig.DexSetsDone(data)
end
function EconomyConfig.Income(data): number
	local sum = 0
	for _, c in data.Pond.Critters do sum += (tonumber(c.Rate) or 0) end
	return sum * EconomyConfig.CoinMult(data.Evolution) * (1 + EconomyConfig.DecorBonus(data, "Coins")) * EconomyConfig.DexSetMult(data)
		* (if hasPass(data, "x2Coins") then 2 else 1)
end
-- critters you can carry: Belly Size stat + Big Belly pass (+3)
function EconomyConfig.BellyOf(data): number
	return EconomyConfig.StatValue(data, "BellySize") + (if hasPass(data, "BigBelly") then 3 else 0)
end
-- pond slots you can fill: bought slots + VIP Pond pass (+10)
function EconomyConfig.PondSlots(data): number
	return (data.Pond and data.Pond.Slots or 0) + (if hasPass(data, "VIPPond") then 10 else 0)
end
function EconomyConfig.SlotUpgradeCost(slotsNow: number): number
	local p = EconomyConfig.Pond
	local bought = (slotsNow - p.START_SLOTS) / p.SLOTS_PER_UPGRADE
	return math.floor(p.FIRST_SLOT_COST * p.SLOT_COST_GROWTH ^ bought)
end
-- coins/s of one caught critter: zone value x rarity x size x mutation (rolled once, saved on the catch)
function EconomyConfig.CritterRate(zone: number, rarity: string?, sizeMult: number?, mutationMult: number?): number
	local z = EconomyConfig.Zones[zone] or EconomyConfig.Zones[1]
	local r = z.CritterRate * (EconomyConfig.RarityRate[rarity or "Common"] or 1) * (sizeMult or 1) * (mutationMult or 1)
	return math.floor(r * 10 + 0.5) / 10
end
-- evolution coin multiplier
function EconomyConfig.CoinMult(evolution: string?): number
	for _, e in EconomyConfig.Evolutions do
		if e.Name == evolution then return e.CoinMult end
	end
	return 1
end
-- 1234 -> "1.2K", 5600000 -> "5.6M" (for signs and billboards)
function EconomyConfig.Short(n: number): string
	n = math.floor(n * 10 + 0.5) / 10
	for _, s in { { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if n >= s[1] then
			local v = n / s[1]
			return (if v >= 100 then tostring(math.floor(v)) else string.format("%.1f", v):gsub("%.0$", "")) .. s[2]
		end
	end
	return (string.format("%.1f", n):gsub("%.0$", ""))
end

---------------------------------------------------------------- Coach Cricket stats (Phase 7)
-- cost(level) = Base * Growth^level. Effects approach Max fast at first, then slowly (0.88^level).
local function curve(level, start, max) return start + (max - start) * (1 - 0.88 ^ level) end
-- v159: stat levels 25 -> 35 (Belly 8 -> 12) so Coach Cricket still has things to sell on the new islands
EconomyConfig.Stats = {
	HopSpeed = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 32, 60) end, Unit = "walk speed" }, -- 2026-12-15 (owner: "2x the current player speed"): was curve(l, 16, 30)
	JumpPower = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 7.2, 15) end, Unit = "jump height" },
	TongueSpeed = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 0.35, 0.19) end, Unit = "s cooldown" },
	Stickiness = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 0, 8) end, Unit = "+ studs reach" }, -- was swing range (swing removed in Phase 6)
	BellySize = { Base = 80, Growth = 2.6, MaxLevel = 12, Effect = function(l) return 4 + l end, Unit = "critters carried" }, -- +1 every level (4 -> 16)
}
-- the order Coach Cricket's cards show them in (MenuCoachCricket Stat_1..5)
EconomyConfig.STAT_ORDER = { "TongueSpeed", "Stickiness", "JumpPower", "HopSpeed", "BellySize" }
function EconomyConfig.StatCost(stat: string, level: number): number
	local s = EconomyConfig.Stats[stat]
	return math.floor(s.Base * s.Growth ^ level)
end
-- saved levels start at 1 (= nothing bought yet), so "bought" = saved level - 1
function EconomyConfig.StatBought(data, stat: string): number
	return math.max(((data.Stats and data.Stats[stat]) or 1) - 1, 0)
end
function EconomyConfig.StatValue(data, stat: string): number
	return EconomyConfig.Stats[stat].Effect(EconomyConfig.StatBought(data, stat))
end
-- tongue reach in studs: tongue length (YoinkConfig.Reach) + Stickiness
function EconomyConfig.ReachOf(data): number
	local Yoink = require(script.Parent:WaitForChild("YoinkConfig"))
	return Yoink.Reach(data.Tongue or 0) + EconomyConfig.StatValue(data, "Stickiness") + EconomyConfig.TongueReach(data.TongueLevel)
end
function EconomyConfig.EvolutionIndex(name: string?): number
	for i, e in EconomyConfig.Evolutions do
		if e.Name == name then return i end
	end
	return 1
end
function EconomyConfig.TongueMult(evolution: string?): number
	return EconomyConfig.Evolutions[EconomyConfig.EvolutionIndex(evolution)].TongueMult
end
function EconomyConfig.EvolutionLuck(evolution: string?): number
	return EconomyConfig.Evolutions[EconomyConfig.EvolutionIndex(evolution)].LuckMult or 1
end
function EconomyConfig.HasAbility(data, ability: string): boolean
	for i = 1, EconomyConfig.EvolutionIndex(data.Evolution) do
		if table.find(EconomyConfig.Evolutions[i].Unlocks, ability) then return true end
	end
	return false
end

---------------------------------------------------------------- Lollipop Gym strength + tug-of-war (Phase 7)
-- Lollipops: buy once, then each lick gives Power strength. ~x10 power per tier, ~x12 price.
EconomyConfig.Lollipops = {
	{ Name = "Lil' Lolly", Cost = 1, Power = 1, Rarity = "Common", Blurb = "Your very first lolly!" },
	{ Name = "Swirl Pop", Cost = 150, Power = 6, Rarity = "Uncommon", Blurb = "Swirly and strong." },
	{ Name = "Jawbreaker", Cost = 2_000, Power = 50, Rarity = "Rare", Blurb = "Crunchy power." },
	{ Name = "Mega Sucker", Cost = 25_000, Power = 450, Rarity = "Epic", Blurb = "Bigger than your head." },
	{ Name = "Rainbow Whirl", Cost = 300_000, Power = 4_000, Rarity = "Legendary", Blurb = "So many colors." },
	{ Name = "Cosmic Candy", Cost = 4_000_000, Power = 35_000, Rarity = "Mythic", Blurb = "Tastes like stars." },
	-- v157 (owner: "coins can buy a better lollipop to lick in the gym and make more coins"): 4 more, for the
	-- late game, and every lick now also pays coins (LollipopCoins)
	{ Name = "Galaxy Gobstopper", Cost = 60_000_000, Power = 300_000, Rarity = "Mythic", Blurb = "A whole galaxy, jawbreaker-hard." },
	{ Name = "Sunburst Swirl", Cost = 900_000_000, Power = 2_500_000, Rarity = "Mythic", Blurb = "Licks like sunshine." },
	{ Name = "Dragon Drop", Cost = 14_000_000_000, Power = 20_000_000, Rarity = "Mythic", Blurb = "Spicy. Very spicy." },
	{ Name = "Infinity Lolly", Cost = 200_000_000_000, Power = 160_000_000, Rarity = "Mythic", Blurb = "It never runs out." },
	-- v159 (owner: "add more items to shops to correspond with the new amount of total things"): 5 more for the
	-- 9 new islands, x12 price and x8 power each, so the top one lands around the Celestial Kingdom
	{ Name = "Spooky Swirl", Cost = 2_400_000_000_000, Power = 1_300_000_000, Rarity = "Mythic", Blurb = "Glows in the dark. Boo!" },
	{ Name = "Coral Crunch", Cost = 29_000_000_000_000, Power = 10_000_000_000, Rarity = "Mythic", Blurb = "Salty-sweet, from the deep." },
	{ Name = "Dino Jawbuster", Cost = 350_000_000_000_000, Power = 82_000_000_000, Rarity = "Mythic", Blurb = "Fossil-hard. Roar-strong." },
	{ Name = "Nebula Whirlpop", Cost = 4_200_000_000_000_000, Power = 650_000_000_000, Rarity = "Mythic", Blurb = "Swirls like a star cloud." },
	{ Name = "Halo Lolly", Cost = 50_000_000_000_000_000, Power = 5_200_000_000_000, Rarity = "Mythic", Blurb = "The sweetest thing in the sky." },
}
-- v161b (owner: "fix all the [lollipops] having 1 texture"): each lollipop's own look, drawn as a little 3D lollipop on
-- its Lollipop Gym card (TrainingUI) and on the big pad lollipop. Shape: Disc (flat swirl), Ball (gobstopper), Halo (ring).
-- A = main colour, B = swirl colour, C = middle, Neon = it glows, Dots = sprinkles
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
EconomyConfig.LollipopLooks = {
	{ Shape = "Disc", A = rgb(255, 120, 170), B = rgb(255, 255, 255), C = rgb(255, 200, 220) }, -- Lil' Lolly
	{ Shape = "Disc", A = rgb(90, 220, 110), B = rgb(250, 255, 240), C = rgb(200, 255, 150) }, -- Swirl Pop
	{ Shape = "Ball", A = rgb(235, 60, 60), B = rgb(255, 220, 60), C = rgb(60, 140, 255) }, -- Jawbreaker
	{ Shape = "Disc", A = rgb(150, 80, 230), B = rgb(255, 160, 50), C = rgb(255, 230, 120) }, -- Mega Sucker
	{ Shape = "Disc", A = rgb(255, 70, 70), B = rgb(255, 210, 60), C = rgb(80, 200, 255), Rainbow = true }, -- Rainbow Whirl
	{ Shape = "Disc", A = rgb(30, 30, 90), B = rgb(120, 90, 255), C = rgb(255, 255, 200), Neon = true, Dots = rgb(255, 240, 140) }, -- Cosmic Candy
	{ Shape = "Ball", A = rgb(50, 20, 90), B = rgb(255, 80, 200), C = rgb(80, 230, 255), Neon = true, Dots = rgb(255, 255, 255) }, -- Galaxy Gobstopper
	{ Shape = "Disc", A = rgb(255, 170, 30), B = rgb(255, 240, 90), C = rgb(255, 255, 230), Neon = true }, -- Sunburst Swirl
	{ Shape = "Disc", A = rgb(160, 20, 20), B = rgb(255, 110, 20), C = rgb(40, 20, 20), Neon = true }, -- Dragon Drop
	{ Shape = "Disc", A = rgb(235, 250, 255), B = rgb(60, 220, 255), C = rgb(255, 255, 255), Neon = true, Dots = rgb(150, 240, 255) }, -- Infinity Lolly
	{ Shape = "Disc", A = rgb(255, 120, 20), B = rgb(30, 20, 30), C = rgb(150, 255, 60), Neon = true }, -- Spooky Swirl
	{ Shape = "Disc", A = rgb(255, 120, 110), B = rgb(60, 210, 200), C = rgb(255, 230, 200), Dots = rgb(255, 255, 255) }, -- Coral Crunch
	{ Shape = "Ball", A = rgb(90, 160, 60), B = rgb(140, 95, 50), C = rgb(230, 220, 150), Dots = rgb(60, 90, 40) }, -- Dino Jawbuster
	{ Shape = "Disc", A = rgb(200, 40, 200), B = rgb(60, 100, 255), C = rgb(255, 200, 255), Neon = true, Dots = rgb(255, 255, 255) }, -- Nebula Whirlpop
	{ Shape = "Halo", A = rgb(255, 215, 80), B = rgb(255, 255, 240), C = rgb(255, 250, 200), Neon = true }, -- Halo Lolly
}
-- coins per lick: about 1/1800 of what the lollipop cost, so licking pays it back in ~15 minutes on the pad
function EconomyConfig.LollipopCoins(index: number?): number
	local l = EconomyConfig.Lollipops[index or 0]
	return if l then math.max(1, math.floor(l.Cost / 1800)) else 0
end
-- buy them in order; you always lick with the best one you own. Licking = standing on the gym pad.
EconomyConfig.LICKS_PER_SECOND = 2
-- tug: each tap adds TapPower(strength); critters pull back Pull(zone, rarity) per second.
EconomyConfig.HOLD_TAP_RATE = 6 -- holding the button taps this fast (all ages); mashing can go up to 14/s
function EconomyConfig.TapPower(strength: number): number
	return 0.075 * (1 + 0.35 * math.log(math.max(strength, 1)))
end
-- tuned so HOLDING wins a Common in ~3 s at the zone's usual strength (start 0.35 -> 1.0).
-- Real holding lands ~5.5 taps/s after frame timing, hence the 0.30 margin. Floor 0.16 keeps the
-- very first tutorial duckling (Strength 1) a real tug instead of an instant win.
function EconomyConfig.Pull(zone: number, rarity: string?): number
	local z = EconomyConfig.Zones[zone] or EconomyConfig.Zones[1]
	local base = math.max(EconomyConfig.HOLD_TAP_RATE * EconomyConfig.TapPower(z.Strength) - 0.30, 0.16)
	return base * (EconomyConfig.RarityPull[rarity or "Common"] or 1)
end
-- Phase 10 tugs: every catch is a fight of about `seconds` of holding (YoinkConfig Tug / TugByRarity).
-- Your Strength vs the zone's usual Strength nudges it: up to 15% faster, or up to 40% slower if you're weak.
-- Holding taps ~5.5x a second; letting go loses TUG_DRAIN per second. Mashing (up to 14/s) wins faster.
EconomyConfig.TUG_DRAIN = 0.12
EconomyConfig.HOLD_TAPS_REAL = 5.5
function EconomyConfig.TugSeconds(seconds: number, zone: number, strength: number, tongueLevel: number?): number
	local z = EconomyConfig.Zones[zone] or EconomyConfig.Zones[1]
	-- v157: Strength is luck now; tugs only get faster from tongue upgrades
	return seconds * EconomyConfig.TongueTug(tongueLevel)
end

---------------------------------------------------------------- Tongue upgrades (session 35, Phase 10)
-- 50 tongues bought in order at the Tongue Tailor (⬆ UPGRADE tab) with coins. data.TongueLevel = 0..50.
-- 10 tiers x 5 grades: "Wobbly Tongue I" .. "Legendary Tongue V". Each level, big first then smaller:
--   tug time x(1 - 0.45 * (1 - 0.94^L))  -> L1 -2.7%, L10 -20%, L25 -35%, L50 -43%
--   reach    + 8 * (1 - 0.95^L) studs     -> L1 +0.4, L10 +3.2, L50 +7.4
--   luck     x(1 + 0.02 * L)              -> L50 x2 mutation luck
-- Cost = 60 x 1.42^(L-1) coins: L5 ~240, L10 ~1.4K (Garden), L20 ~47K (Jungle), L30 ~1.6M (Safari),
-- L40 ~52M (Arctic), L50 ~1.7B (endgame). Gains grow slower than prices, like every other upgrade.
-- v159: 75 levels (5 more tiers for the new islands): L60 ~60B, L70 ~2T, L75 ~11T
EconomyConfig.TONGUE_LEVELS = 75
EconomyConfig.TongueTiers = {
	{ Name = "Wobbly", Color = Color3.fromRGB(255, 150, 170) }, { Name = "Sticky", Color = Color3.fromRGB(255, 110, 140) },
	{ Name = "Springy", Color = Color3.fromRGB(130, 220, 90) }, { Name = "Zippy", Color = Color3.fromRGB(90, 200, 255) },
	{ Name = "Super", Color = Color3.fromRGB(80, 130, 255) }, { Name = "Mega", Color = Color3.fromRGB(170, 90, 255) },
	{ Name = "Turbo", Color = Color3.fromRGB(255, 140, 40) }, { Name = "Hyper", Color = Color3.fromRGB(255, 70, 70) },
	{ Name = "Ultra", Color = Color3.fromRGB(255, 220, 60) }, { Name = "Legendary", Color = Color3.fromRGB(255, 240, 150) },
	{ Name = "Mythic", Color = Color3.fromRGB(255, 90, 200) }, { Name = "Molten", Color = Color3.fromRGB(255, 100, 20) },
	{ Name = "Blossom", Color = Color3.fromRGB(255, 170, 210) }, { Name = "Cosmic", Color = Color3.fromRGB(120, 80, 255) },
	{ Name = "Celestial", Color = Color3.fromRGB(255, 250, 210) },
}
local ROMAN = { "I", "II", "III", "IV", "V" }
function EconomyConfig.TongueLevelName(level: number): string
	if level <= 0 then return "Baby Tongue" end
	local tier = EconomyConfig.TongueTiers[math.ceil(level / 5)]
	return tier.Name .. " Tongue " .. ROMAN[(level - 1) % 5 + 1]
end
function EconomyConfig.TongueLevelColor(level: number): Color3
	if level <= 0 then return Color3.fromRGB(255, 190, 200) end
	return EconomyConfig.TongueTiers[math.ceil(level / 5)].Color
end
-- v163h (MonthSim: every level was bought by day 9, then coins piled up with nothing to buy): from level 30 each
-- level also costs x1.25 more, so a new tongue tier still comes every few days up to the end of the first month
EconomyConfig.TONGUE_LATE_FROM = 30
EconomyConfig.TONGUE_LATE_GROWTH = 1.25
function EconomyConfig.TongueLevelCost(level: number): number -- price of buying `level`
	local raw = 60 * 1.42 ^ (level - 1) * EconomyConfig.TONGUE_LATE_GROWTH ^ math.max(0, level - EconomyConfig.TONGUE_LATE_FROM)
	local mag = 10 ^ math.max(math.floor(math.log10(raw)) - 1, 0) -- 2 significant figures
	return math.floor(raw / mag + 0.5) * mag
end
function EconomyConfig.TongueTug(level: number?): number
	return 1 - 0.45 * (1 - 0.94 ^ (level or 0))
end
function EconomyConfig.TongueReach(level: number?): number
	return 8 * (1 - 0.95 ^ (level or 0))
end
function EconomyConfig.TongueLuck(level: number?): number
	return 1 + 0.02 * (level or 0)
end
-- progress one tap adds so that holding from `start` wins in `seconds` against the drain
-- (old hold-to-pull rule, kept for the sims; the game uses TugRule below since 2026-12-15)
function EconomyConfig.TugTap(seconds: number, start: number): number
	return (1 - start + EconomyConfig.TUG_DRAIN * seconds) / (seconds * EconomyConfig.HOLD_TAPS_REAL)
end

-- 2026-12-15 (owner: "remove the ability to hold down ... you have to tap rapidly ... per rarity it becomes harder
-- and harder"): every tug is a TAP FAST fight. Holding a button does nothing after the first press.
-- Each tap adds `tap` progress; the critter pulls back `drain` per second; 1.0 = caught, 0 = it escapes. A curve is:
--   Seconds : how long a win takes when you tap at Rate (from the normal start, YoinkConfig.TUG_START = 0.35)
--   Rate    : the tapping speed the rarity is tuned for (taps per second)
--   Hold    : the tapping speed that only holds it even; tap slower than this and it slowly gets away
-- Win time at r taps/s = (1 - start) / (tap * r - drain). A Common at 6 taps/s = 5 s, the same as the old Common hold.
-- Rarer = more taps AND a stronger pull back, so slow tapping that wins a Common loses a Legendary.
-- Tongue upgrades (TongueTug) make each tap stronger (Tongue level 50: x1.75). The server caps taps at
-- YoinkConfig.TUG_MAX_TAPS_PER_SECOND (14). Sticky Honey still wins by itself.
EconomyConfig.TugCurves = {
	Common = { Seconds = 5, Rate = 6, Hold = 2.0 },
	Uncommon = { Seconds = 5.5, Rate = 6.5, Hold = 2.8 },
	Rare = { Seconds = 6.5, Rate = 7, Hold = 3.6 },
	Epic = { Seconds = 7.5, Rate = 7.5, Hold = 4.4 },
	Legendary = { Seconds = 9, Rate = 8, Hold = 5.2 },
	Mythic = { Seconds = 11, Rate = 9, Hold = 6.2 },
}
-- bugs and power-ups: the easiest curve; Seconds = the bug's own Tug (YoinkConfig.Bugs) / YoinkConfig.ITEM_TUG
EconomyConfig.TUG_EASY_RATE = 6
EconomyConfig.TUG_EASY_HOLD = 1.5
function EconomyConfig.TugCurve(rarity: string?, seconds: number?)
	if seconds then return { Seconds = seconds, Rate = EconomyConfig.TUG_EASY_RATE, Hold = EconomyConfig.TUG_EASY_HOLD } end
	return EconomyConfig.TugCurves[rarity or "Common"] or EconomyConfig.TugCurves.Mythic
end
-- -> tap (progress per tap), drain (per second) for a curve, from the normal start, with your tongue upgrades
function EconomyConfig.TugRule(curve, start: number, tongueLevel: number?): (number, number)
	local tap = (1 - start) / (curve.Seconds * (curve.Rate - curve.Hold))
	return tap / EconomyConfig.TongueTug(tongueLevel), tap * curve.Hold
end
-- seconds to win tapping `rate` taps/s (math.huge = never)
function EconomyConfig.TugWinTime(curve, rate: number, start: number, from: number?, tongueLevel: number?): number
	local tap, drain = EconomyConfig.TugRule(curve, start, tongueLevel)
	local gain = tap * rate - drain
	return if gain > 0 then (1 - (from or start)) / gain else math.huge
end

---------------------------------------------------------------- luck and pity (Phase 6)
-- after this many catches without one, the next catch is at least that rarity
EconomyConfig.Pity = { Rare = 15, Epic = 60, Legendary = 300 }
EconomyConfig.FIRST_GOLDEN_FLY_BY = 30 -- a Golden Fly is guaranteed at least every 30 bugs (so the first comes by ~2-3 min)

---------------------------------------------------------------- shops: always worth it unless you're super far along
EconomyConfig.Shop = {
	-- Robux coin packs give minutes of YOUR income (so they stay good as you grow), with a floor for
	-- new players and a ceiling at about Zone 5 income, so only super-progressed players outgrow them.
	CoinPacks = {
		{ Robux = 25, Minutes = 20, Min = 1_000 },
		{ Robux = 99, Minutes = 120, Min = 6_000 },
		{ Robux = 399, Minutes = 600, Min = 40_000 },
	},
	-- v163b: no cap (was 30K coins/s, about Zone 5): with 15 islands, late players got almost nothing from a pack,
	-- so the packs stopped selling after the first hours. Now a pack is always N minutes of YOUR income.
	COIN_PACK_INCOME_CAP = math.huge,
	-- Ladybug Lucy's wagon (coins): price = a few minutes of your income, effect is strong
	WagonPriceMinutes = { SpeedyFly = 2, LuckyClover = 4, StickyHoney = 6, MagnetMoth = 8 },
	WAGON_MIN_PRICE = 25,
}
-- Ladybug Lucy's wagon, in shelf order (ShopService "WagonBuy" -> YoinkService.WagonBuff)
EconomyConfig.Wagon = {
	{ Key = "SpeedyFly", Name = "Speedy Fly", Emoji = "⚡", Rarity = "Common", Buff = "speed", Seconds = 120, Text = "Super speed\nfor 2 minutes!" },
	{ Key = "LuckyClover", Name = "Lucky Clover", Emoji = "🍀", Rarity = "Uncommon", Buff = "luck", Seconds = 300, Text = "x2 Luck\nfor 5 minutes!" },
	{ Key = "StickyHoney", Name = "Sticky Honey x5", Emoji = "🍯", Rarity = "Rare", Honey = 5, Text = "Win your next 5\ncatches, no pulling!" },
	{ Key = "MagnetMoth", Name = "Magnet Moth", Emoji = "🧲", Rarity = "Epic", Buff = "magnet", Seconds = 180, Text = "Pulls in bugs for you\nfor 3 minutes!" },
}
function EconomyConfig.CoinPackAmount(pack, incomePerSecond: number): number
	local income = math.min(incomePerSecond, EconomyConfig.Shop.COIN_PACK_INCOME_CAP)
	return math.max(pack.Min, math.floor(income * 60 * pack.Minutes))
end
function EconomyConfig.WagonPrice(item: string, incomePerSecond: number): number
	local minutes = EconomyConfig.Shop.WagonPriceMinutes[item] or 3
	return math.max(EconomyConfig.Shop.WAGON_MIN_PRICE, math.floor(incomePerSecond * 60 * minutes))
end

return EconomyConfig
