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
  - 2026-12-15 (owner: "remove strength in its entirety ... coins ... used to purchase everything ... the lollipop
    train ... you train and get tongue"): there are TWO currencies. Coins buy everything. Tongue (👅, "studs") is
    earned by catching bugs AND by licking lollipops in the Lollipop Gym; it is never spent: it opens islands (Gate)
    and evolutions ("need X tongue", the coins are spent). Tongue also gives luck (TongueAmountLuck), which
    replaced the old Strength luck.
]]
local EconomyConfig = {}
local SkinBuffs = require(script.Parent:WaitForChild("SkinBuffs")) -- 2026-12-16: the worn frog / tongue skin's buffs
-- 2026-12-22: the rarity tiers (CritterRate turns a shown rarity name back into its base tier). YoinkConfig needs nothing
-- from here, so no loop. Optional, so a copy of this module somewhere else still loads.
local YoinkConfig
do
	local m = script.Parent:WaitForChild("YoinkConfig", 10)
	if m then local ok, r = pcall(require, m); if ok then YoinkConfig = r end end
end

---------------------------------------------------------------- zones
-- Gate = tongue needed. BugGain = tongue per normal bug there (Golden x5).
-- CritterRate = coins/s of a Common critter there (Uncommon x2, Rare x4, Epic x10, Legendary x30).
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
-- 2026-12-15 (Strength removed, the gym trains tongue): gates re-fitted with PacingSim (25% of the time licking in the
-- gym, the rest catching) so every island still opens at the same minute as before: Garden 4 min, Farm 11, Jungle 21,
-- Safari 35, Arctic 56, Desert 1h26, Haunted 2h07, Reef 3h10, Dino 4h36, Circus 6h41, Forge 9h30, Sakura 12h38,
-- Nebula 16h41, Celestial Kingdom 22h36 (a player who never trains: 21h03). Was: Farm 1.7K, Jungle 8.7K, Safari 50K, Arctic 330K, Desert 1.9M,
-- Haunted 12M, Reef 64M, Dino 290M, Circus 1.5B, Forge 7.6B, Sakura 28B, Nebula 110B, Celestial Kingdom 450B.
EconomyConfig.Zones = {
	{ Name = "Lily Marsh", Gate = 0, BugGain = 1, CritterRate = 1 },
	-- gates x2.5 on 2026-12-08: bugs now give 1-20 tongue each (avg ~2.5), so the old gates came too fast
	{ Name = "Garden", Gate = 250, BugGain = 3, CritterRate = 4 }, -- v163j (owner: "make the garden unlock at 200 for the tutorial"): was 300; v163k (owner: "change it to 250 for the garden"): 250
	-- gates (2026-12-08 v2): Garden 250 -> Farm 750 (x3), then ~x7-8 per zone
	-- session 35 (15-hour game): Farm 750 -> 1.5K, Jungle 6K -> 15K, Safari 50K -> 150K, Arctic 400K -> 2M
	{ Name = "Farm", Gate = 1_500, BugGain = 10, CritterRate = 16 },
	{ Name = "Jungle", Gate = 7_300, BugGain = 30, CritterRate = 65 },
	{ Name = "Safari", Gate = 44_000, BugGain = 90, CritterRate = 260 },
	{ Name = "Arctic", Gate = 260_000, BugGain = 270, CritterRate = 1_050 },
	-- v158: 9 new islands up the spiral. Gates x6, bugs x3, critters x4 per island.
	{ Name = "Sunscorch Desert", Gate = 1_700_000, BugGain = 810, CritterRate = 4_200 },
	{ Name = "Haunted Hollow", Gate = 11_000_000, BugGain = 2_400, CritterRate = 17_000 },
	{ Name = "Coral Reef", Gate = 60_000_000, BugGain = 7_300, CritterRate = 67_000 },
	{ Name = "Dino Valley", Gate = 270_000_000, BugGain = 22_000, CritterRate = 270_000 },
	{ Name = "Candy Circus", Gate = 1_400_000_000, BugGain = 66_000, CritterRate = 1_070_000 },
	{ Name = "Magma Forge", Gate = 7_100_000_000, BugGain = 200_000, CritterRate = 4_300_000 },
	-- v163h (month-of-play sim, MonthSim: the last island never came in 30 days of play; 4-7 day gaps): last three gates lowered
	{ Name = "Sakura Temple", Gate = 26_000_000_000, BugGain = 600_000, CritterRate = 17_000_000 },
	{ Name = "Cosmic Nebula", Gate = 100_000_000_000, BugGain = 1_800_000, CritterRate = 69_000_000 },
	{ Name = "Celestial Kingdom", Gate = 420_000_000_000, BugGain = 5_400_000, CritterRate = 275_000_000 },
}
-- 2026-12-15 (Strength removed): the luck Strength used to give now comes from your TONGUE (the amount you have,
-- from bugs and gym licks): x(1 + 0.55 per x10 tongue above 20). It follows the old Strength luck at each island:
-- Garden 250 = x1.60 (Strength gave ~x1.59), Farm 1.5K = x2.03 (1.99), Safari 44K = x2.84 (2.79),
-- Desert 1.7M = x3.72 (3.59), Dino 270M = x4.92 (4.79), Celestial Kingdom 420B = x6.68 (6.79).
-- Multiplies with tongue-upgrade, evolution, clover, x2 Luck and island-set luck.
-- Luck makes mutations likelier AND nudges sizes above Normal (LuckSizeBonus).
function EconomyConfig.TongueAmountLuck(tongue: number?): number
	return 1 + 0.55 * math.log10(math.max((tongue or 0) / 20, 1))
end
function EconomyConfig.LuckSizeBonus(luck: number?): number
	return math.max((luck or 1) - 1, 0) * 0.25
end
EconomyConfig.RarityRate = { Common = 1, Uncommon = 2, Rare = 4, Epic = 10, Legendary = 30, Mythic = 100 }
-- 2026-12-22 (owner: the 7 new rarities "have slightly higher luck multiplier"): critters move up one tier name every
-- 2 islands (YoinkConfig.ShiftRarity) but earn by their BASE tier (RarityRate above, so the game's pace stays) times
-- this small bonus for the new name. Each new tier a bit more than the one below. (Checked: PacingSim Celestial Kingdom
-- 22h33 -> 22h25; MonthSim the last island on day 21 instead of 22. With x1.05..x1.4 late income doubled, so kept small.)
EconomyConfig.RarityBonus = { Exotic = 1.03, Ancient = 1.06, Prismatic = 1.09, Secret = 1.12, Transcendent = 1.15,
	Celestial = 1.2, Divine = 1.25 }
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
-- 2026-12-15: catches still land past INVENTORY_SLOTS (with an "Inventory full! Place or sell some" reminder); only
-- this many refuses a catch, to keep the save small
EconomyConfig.INVENTORY_HARD_CAP = 500
-- 2026-12-15 (owner: "Remove the belly and have there just be an inventory ... you have to be in the first area and
-- around your pond to put critters into your pond and equip the best loadout"): every catch goes to the Inventory;
-- Place / Equip Best only work in the start area within PlaceRadius of YOUR pond's centre (MovementConfig.NearPond).
EconomyConfig.PLACE_RIM = 19 -- the pond's curb radius at look scale 1 (PondLooks grows it up to x1.32)
EconomyConfig.PLACE_MARGIN = 25 -- room round the rim where you can still place
function EconomyConfig.PlaceRadius(lookScale: number?): number
	return EconomyConfig.PLACE_RIM * (lookScale or 1) + EconomyConfig.PLACE_MARGIN
end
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
		{ Name = "Lily Pond", Cost = 0, MaxSlots = 10 },
		{ Name = "Big Pond", Cost = 2_000, MaxSlots = 16 },
		{ Name = "Lake", Cost = 40_000, MaxSlots = 22 },
		{ Name = "Lagoon", Cost = 800_000, MaxSlots = 26 },
		{ Name = "Sky Pond", Cost = 15_000_000, MaxSlots = 30 },
		-- v159: 3 more for the new islands
		{ Name = "Crystal Lagoon", Cost = 2_000_000_000, MaxSlots = 34 },
		{ Name = "Rainbow Sea", Cost = 300_000_000_000, MaxSlots = 38 },
		{ Name = "Star Ocean", Cost = 40_000_000_000_000, MaxSlots = 42 },
	},
}

-- 2026-12-16 (owner: "Remove decor from the game completely"): the decor slots, sell values and pond buffs
-- (DecorSlots / ActiveDecor / DecorBonus) were removed here. DataService migrateDecor refunds old saves in coins.
-- coins/s of a whole pond: critter rates x evolution x island sets x passes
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
-- 2026-12-15 (owner: "make the set reward more obvious ... make sure the reward is worth it for completing the set of
-- every island"): every island's set has its OWN reward (was a flat +5% each):
--   Boost  : +coins AND +luck for good, from the moment the set is complete (stacks: all 15 = +105%, was +75%).
--            Automatic, so players who finished sets before this change got the new % straight away.
--   Coins  : a lump you CLAIM in the Frogedex (Remotes.DexClaim): ~15 min of the income you make while on that island
--            (PacingSim: geometric mean of the income on arriving there and on arriving at the next island).
--   Tongue : a lump of tongue, 25-40% of the way to the next island's gate, so it never skips more than one gate.
--   Title  : a cosmetic title (the best one you claimed shows as "Title" in the player list).
-- Old sets (finished before claims existed) can be claimed once like any other.
EconomyConfig.DexSetRewards = {
	{ Boost = 0.04, Coins = 2_500, Tongue = 100, Title = "Marsh Master" }, -- Lily Marsh (Garden gate 250)
	{ Boost = 0.04, Coins = 15_000, Tongue = 500, Title = "Garden Guardian" }, -- Farm 1.5K
	{ Boost = 0.05, Coins = 150_000, Tongue = 2_500, Title = "Farm Hero" }, -- Jungle 7.3K
	{ Boost = 0.05, Coins = 1_500_000, Tongue = 12_000, Title = "Jungle King" }, -- Safari 44K
	{ Boost = 0.06, Coins = 25_000_000, Tongue = 70_000, Title = "Safari Star" }, -- Arctic 260K
	{ Boost = 0.06, Coins = 150_000_000, Tongue = 400_000, Title = "Arctic Ace" }, -- Desert 1.7M
	{ Boost = 0.07, Coins = 1_200_000_000, Tongue = 2_500_000, Title = "Desert Legend" }, -- Haunted 11M
	{ Boost = 0.07, Coins = 8_000_000_000, Tongue = 15_000_000, Title = "Ghost Catcher" }, -- Reef 60M
	{ Boost = 0.07, Coins = 40_000_000_000, Tongue = 60_000_000, Title = "Reef Ruler" }, -- Dino 270M
	{ Boost = 0.08, Coins = 250_000_000_000, Tongue = 300_000_000, Title = "Dino Tamer" }, -- Circus 1.4B
	{ Boost = 0.08, Coins = 1_500_000_000_000, Tongue = 1_500_000_000, Title = "Circus Boss" }, -- Forge 7.1B
	{ Boost = 0.09, Coins = 9_000_000_000_000, Tongue = 6_000_000_000, Title = "Forge Master" }, -- Sakura 26B
	{ Boost = 0.09, Coins = 50_000_000_000_000, Tongue = 20_000_000_000, Title = "Sakura Sage" }, -- Nebula 100B
	{ Boost = 0.10, Coins = 250_000_000_000_000, Tongue = 80_000_000_000, Title = "Star Voyager" }, -- Celestial 420B
	{ Boost = 0.10, Coins = 600_000_000_000_000, Tongue = 300_000_000_000, Title = "Celestial Champion" }, -- last island
}
-- claimed sets are saved as data.DexClaimed["<zone>"] = true
function EconomyConfig.DexSetClaimed(data, zone: number): boolean
	return data ~= nil and type(data.DexClaimed) == "table" and data.DexClaimed[tostring(zone)] == true
end
function EconomyConfig.DexSetClaimable(data, zone: number): boolean
	return EconomyConfig.DexSetRewards[zone] ~= nil and EconomyConfig.DexSetDone(data, zone) and not EconomyConfig.DexSetClaimed(data, zone)
end
-- total permanent bonus from finished sets (0.13 = +13% coins and +13% luck)
function EconomyConfig.DexSetBonus(data): number
	local sum = 0
	for z = 1, #EconomyConfig.Zones do
		if EconomyConfig.DexSetDone(data, z) then
			local r = EconomyConfig.DexSetRewards[z]
			sum += if r then r.Boost else EconomyConfig.DEX_SET_BONUS
		end
	end
	return sum
end
-- the title of the best (highest island) set you claimed, "" if none
function EconomyConfig.DexTitle(data): string
	for z = #EconomyConfig.DexSetRewards, 1, -1 do
		if EconomyConfig.DexSetClaimed(data, z) then return EconomyConfig.DexSetRewards[z].Title end
	end
	return ""
end
function EconomyConfig.DexSetMult(data): number
	return 1 + EconomyConfig.DexSetBonus(data)
end
function EconomyConfig.Income(data): number
	local sum = 0
	for _, c in data.Pond.Critters do sum += (tonumber(c.Rate) or 0) end
	return sum * EconomyConfig.CoinMult(data.Evolution) * EconomyConfig.DexSetMult(data)
		* (if hasPass(data, "x2Coins") then 2 else 1)
		* SkinBuffs.Coins(data) -- 2026-12-16: the worn frog skin's +Coins/s (offline earnings use this too)
end
-- pond slots you can fill: bought slots + VIP Pond pass (+10) + Big Belly pass (+3).
-- 2026-12-15: the belly is gone (catches go to the Inventory), so the old Big Belly pass ("carry 3 more critters")
-- now gives its owners +3 pond slots instead. It is no longer sold (ShopConfig.PassOrder).
function EconomyConfig.PondSlots(data): number
	return (data.Pond and data.Pond.Slots or 0) + (if hasPass(data, "VIPPond") then 10 else 0)
		+ (if hasPass(data, "BigBelly") then 3 else 0)
end
function EconomyConfig.SlotUpgradeCost(slotsNow: number): number
	local p = EconomyConfig.Pond
	local bought = (slotsNow - p.START_SLOTS) / p.SLOTS_PER_UPGRADE
	return math.floor(p.FIRST_SLOT_COST * p.SLOT_COST_GROWTH ^ bought)
end
-- coins/s of one caught critter: zone value x rarity x size x mutation (rolled once, saved on the catch)
function EconomyConfig.CritterRate(zone: number, rarity: string?, sizeMult: number?, mutationMult: number?): number
	local z = EconomyConfig.Zones[zone] or EconomyConfig.Zones[1]
	-- 2026-12-22: `rarity` is the shown name (e.g. "Ancient" for a Celestial Kingdom Common): base tier rate x name bonus
	local base = if YoinkConfig then YoinkConfig.BaseRarity(rarity, zone) else rarity
	local bonus = EconomyConfig.RarityBonus[rarity or ""] or 1
	local r = z.CritterRate * (EconomyConfig.RarityRate[base or "Common"] or 1) * bonus * (sizeMult or 1) * (mutationMult or 1)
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
	JumpPower = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 3.6, 7.5) end, Unit = "jump height" }, -- 2026-12-15 (owner: "1/2 the current jump height at max upgrade so that you can't jump up from part of the mountain to part of the mountain"): halved, was curve(l, 7.2, 15)
	TongueSpeed = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 0.35, 0.19) end, Unit = "s cooldown" },
	Stickiness = { Base = 40, Growth = 1.6, MaxLevel = 35, Effect = function(l) return curve(l, 0, 8) end, Unit = "+ studs reach" }, -- was swing range (swing removed in Phase 6)
	-- 2026-12-15: BellySize removed with the belly (catches go to the Inventory). DataService refunds the coins old
	-- saves spent on it (BellyRefund below).
}
-- the order Coach Cricket's cards show them in (MenuCoachCricket Stat_1..4; Stat_5 is hidden since the belly went)
EconomyConfig.STAT_ORDER = { "TongueSpeed", "Stickiness", "JumpPower", "HopSpeed" }
-- the old Belly Size stat's prices (level n cost 80 x 2.6^n): coins handed back to old saves that bought levels
function EconomyConfig.BellyRefund(levelsBought: number): number
	local sum = 0
	for n = 0, math.clamp(math.floor(levelsBought), 0, 12) - 1 do sum += math.floor(80 * 2.6 ^ n) end
	return sum
end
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

---------------------------------------------------------------- Lollipop Gym (trains TONGUE) + tug-of-war (Phase 7)
-- Lollipops: buy once with coins, then each lick on the gym pad gives Power TONGUE (x your evolution's tongue
-- multiplier, x2 with the x2 Tongue Training pass, x2 during a popped bubble).
-- 2026-12-15 (owner: "you train and get tongue ... scale with the amount of coins you should be making at each
-- island"): ONE LOLLIPOP PER ISLAND. Lollipop n costs about 2-5 minutes of the coins/s you make when you reach
-- island n (PacingSim), and licking it gives about 60% of the tongue a minute that catching bugs gives on island n
-- (popping the x2 bubbles: ~75%; Lil' Lolly is generous for the tutorial). So training is a real second way to grow
-- (and it works while you rest), but catching (which also brings critters and coins) stays the fastest. Was Strength per lick (1 ... 5.2T) and costs 1 ... 50Qa (x12 a step).
EconomyConfig.Lollipops = {
	-- 2026-12-17 (owner, later the same day): "remove click to lick, just have it lick at that rate all the time", "make the
	-- first lolipop start at 1", "unlock the garden in 2 minutes". Licks are automatic at full rate again, and the pad licks
	-- 4 times a second (LICKS_PER_SECOND 2 -> 4). Lil' Lolly +1 a lick = 4 tongue/s (was 0.5 x 2 = 1/s), Swirl Pop 1.5 =
	-- 6/s (was 3/s), Jawbreaker 4 -> 2.5 = 10/s (was 8/s); Mega Sucker and up are halved, so their tongue a second is what
	-- it was. Coins a lick = Cost / 3600 (was / 1800), so coins a second stay the same too (at least 1 a lick).
	-- Swirl Pop 900 -> 600 -> 550 (speedrun re-run: players reach the gym with ~548).
	{ Name = "Lil' Lolly", Cost = 1, Power = 1, Rarity = "Common", Blurb = "Your very first lolly!" }, -- Lily Marsh
	{ Name = "Swirl Pop", Cost = 550, Power = 1.5, Rarity = "Uncommon", Blurb = "Swirly and stretchy." }, -- Garden
	{ Name = "Jawbreaker", Cost = 30_000, Power = 2.5, Rarity = "Rare", Blurb = "Crunchy power." }, -- Farm
	{ Name = "Mega Sucker", Cost = 120_000, Power = 6, Rarity = "Epic", Blurb = "Bigger than your head." }, -- Jungle
	{ Name = "Rainbow Whirl", Cost = 1_300_000, Power = 20, Rarity = "Legendary", Blurb = "So many colors." }, -- Safari
	{ Name = "Cosmic Candy", Cost = 10_000_000, Power = 60, Rarity = "Mythic", Blurb = "Tastes like stars." }, -- Arctic
	-- v157 (owner: "coins can buy a better lollipop to lick in the gym and make more coins"): 4 more, for the
	-- late game, and every lick now also pays coins (LollipopCoins)
	{ Name = "Galaxy Gobstopper", Cost = 120_000_000, Power = 200, Rarity = "Mythic", Blurb = "A whole galaxy, jawbreaker-hard." }, -- Desert
	{ Name = "Sunburst Swirl", Cost = 1_400_000_000, Power = 600, Rarity = "Mythic", Blurb = "Licks like sunshine." }, -- Haunted
	{ Name = "Dragon Drop", Cost = 5_000_000_000, Power = 1_900, Rarity = "Mythic", Blurb = "Spicy. Very spicy." }, -- Reef
	{ Name = "Infinity Lolly", Cost = 32_000_000_000, Power = 5_500, Rarity = "Mythic", Blurb = "It never runs out." }, -- Dino
	-- v159 (owner: "add more items to shops to correspond with the new amount of total things"): 5 more for the
	-- 9 new islands
	{ Name = "Spooky Swirl", Cost = 170_000_000_000, Power = 17_500, Rarity = "Mythic", Blurb = "Glows in the dark. Boo!" }, -- Circus
	{ Name = "Coral Crunch", Cost = 1_300_000_000_000, Power = 50_000, Rarity = "Mythic", Blurb = "Salty-sweet, from the deep." }, -- Forge
	{ Name = "Dino Jawbuster", Cost = 7_000_000_000_000, Power = 150_000, Rarity = "Mythic", Blurb = "Fossil-hard. Roar-tough." }, -- Sakura
	{ Name = "Nebula Whirlpop", Cost = 44_000_000_000_000, Power = 475_000, Rarity = "Mythic", Blurb = "Swirls like a star cloud." }, -- Nebula
	{ Name = "Halo Lolly", Cost = 130_000_000_000_000, Power = 1_400_000, Rarity = "Mythic", Blurb = "The sweetest thing in the sky." }, -- Celestial Kingdom
}
-- tongue one lick gives with lollipop `index` (before the evolution / pass / bubble multipliers)
function EconomyConfig.LollipopTongue(index: number?): number
	local l = EconomyConfig.Lollipops[index or 0]
	return if l then l.Power else 0
end
-- tongue one lick gives THIS player right now: lollipop x evolution tongue multiplier x2 Tongue Training pass
-- x the worn tongue skin's +Gym (2026-12-16, SkinBuffs). TrainingService adds the x2 perfect-ring boost on top.
function EconomyConfig.LickTongue(data): number
	if not data then return 0 end
	return EconomyConfig.LollipopTongue(data.Lollipops) * EconomyConfig.TongueMult(data.Evolution)
		* (if data.Gamepasses and data.Gamepasses.x2Training then 2 else 1)
		* SkinBuffs.Gym(data)
end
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
-- coins per lick: about 1/3600 of what the lollipop cost (4 licks a second), so licking pays it back in ~15 minutes on the pad
function EconomyConfig.LollipopCoins(index: number?): number
	local l = EconomyConfig.Lollipops[index or 0]
	return if l then math.max(1, math.floor(l.Cost / 3600)) else 0
end
-- buy them in order; you always lick with the best one you own. Licking = standing on the gym pad.
EconomyConfig.LICKS_PER_SECOND = 4 -- 2026-12-17 (owner): 2 -> 4, licks are automatic again (no tapping needed)
-- (LickActiveWindow / LickIdleShare, the "tap to lick" rule from earlier on 2026-12-17, are gone: owner "remove click to
-- lick, just have it lick at that rate all the time")
-- 2026-12-15 (owner: "you have to use the clicking at a perfect time mechanic to get the 2 times stat buffs while you're
-- licking the Lollipop"): the x2 Tongue no longer comes from free bubbles. While you lick, the SERVER starts a timing ring
-- over the lollipop every EveryMin..EveryMax s (the Perfect Yoink / grapple ring look: shrinks 1.8x -> 0.9x over Time s).
-- Click / tap / Space / gamepad A while its phase is inside From..To (it turns green) = x2 Tongue for Boost s, +ComboStep s
-- per perfect hit in a row (up to +ComboMax s). A miss (early, late, or no press) = "MISS", no buff, combo back to 0.
-- Window = (To - From) x Time = 0.29 s, like the easiest grapple ring. TrainingService checks the click's server time stamp.
EconomyConfig.LickRing = {
	FirstDelay = 2.5, -- first ring this long after you start licking
	EveryMin = 4.5, EveryMax = 6.5, -- then one every 4.5-6.5 s after the last ring ends
	Time = 1.25, From = 0.74, To = 0.97,
	Overrun = 0.25, -- the ring keeps shrinking to phase 1.25, then it's gone (a miss)
	Boost = 4, -- seconds of x2 Tongue per perfect hit
	ComboStep = 0.5, ComboMax = 3, -- +0.5 s per hit in a row, at most +3 s (x2 for 7 s at combo 7+)
	LagSlack = 0.3, -- (old: how old a client click stamp could be; no longer used, the server times the click itself)
	-- 2026-12-17 (Breaker playtest: the client's stamp could be faked): the server times the click itself, like
	-- YoinkService's Perfect Yoink (PERFECT_LAG_EARLY / _LATE): pressed ~half a round trip before it arrived, and green
	-- at any moment from LagEarly s before that to LagLate s after it counts
	LagEarly = 0.12, LagLate = 0.05,
}
function EconomyConfig.LickRingBoost(combo: number): number
	local r = EconomyConfig.LickRing
	return r.Boost + math.min(math.max(combo - 1, 0) * r.ComboStep, r.ComboMax)
end
-- 2026-12-16: the perfect window (phase From..To) for this save: the worn tongue skin's Ring share makes it wider
-- (60% of the extra before From, 40% after To). TrainingService checks clicks with it, TrainingUI colours the ring.
function EconomyConfig.LickRingWindow(data): (number, number)
	local r = EconomyConfig.LickRing
	local extra = (r.To - r.From) * SkinBuffs.Ring(data)
	return r.From - extra * 0.6, math.min(r.To + extra * 0.4, 1)
end
EconomyConfig.HOLD_TAP_RATE = 6 -- the comfy tapping speed the Common tug is tuned for; the server caps taps at 14/s
-- Phase 10 tugs: every catch is a fight of about `seconds` (YoinkConfig Tug / TugByRarity), shortened only by
-- tongue upgrades (2026-12-15: Strength, which once nudged it, is gone; the TapPower/Pull helpers went with it).
EconomyConfig.TUG_DRAIN = 0.12
EconomyConfig.HOLD_TAPS_REAL = 5.5
function EconomyConfig.TugSeconds(seconds: number, tongueLevel: number?): number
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
		{ Robux = 9, Minutes = 20, Min = 1_000 }, -- 2026-12-17: 9, like ShopConfig.Coins1 and the product on Roblox (was 25)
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
