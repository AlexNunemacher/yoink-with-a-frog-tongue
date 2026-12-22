--[[
	ShopConfig (ReplicatedStorage.ShopConfig, ModuleScript)
	Phase 9: every Robux item. Shared by ShopService (server: grants) and ShopUI (client: prices, odds).

	IDs: Id = 0 until the product / pass is created on the Creator Dashboard (Monetization).
	  - In Studio, an Id of 0 gives the item for free as a TEST purchase (so everything can be tested).
	  - In a live game, an Id of 0 shows "Coming soon!" instead of a prompt.
	  Paste the real IDs here when they exist (see the vault note Systems/Gamepasses.md).

	Honest value rule (kids' game: no fake "was" prices):
	  A bundle's crossed-out number is ShopConfig.Worth(): what its contents cost if bought separately in
	  THIS shop, and the UI says "separately". The % is computed from it. Exclusive items aren't counted.
	  Timers are real (Starter Pack: 72 h from your first join, enforced by the server).
]]
local ShopConfig = {}

-- gamepasses (bought once, forever). Order = the Pass_1..7 cards in the shop.
-- 2026-12-15 (belly removed): Big Belly is no longer sold (not in PassOrder); x2 Luck took its card (Pass_6). The pass
-- stays in ShopConfig.Passes so owners are still found: it now gives them +3 pond slots (EconomyConfig.PondSlots).
-- Owner: take the pass off sale / archive it on the Creator Dashboard (Id 2114399347).
ShopConfig.PassOrder = { "x2Coins", "x2Tongue", "AutoYoink", "VIPPond", "RainbowTongue", "x2Luck", "x2Training", "GrapplingHook" }
-- v163b (owner: "balance the robux to max monetization"): prices moved to the genre range (2x passes 249, auto / VIP 349;
-- Pet Sim 99 VIP ~400, Steal a Brainrot 2x Money 299). Live prices changed on Roblox the same day.
-- x2Luck is new: Id 0 until it is created on Roblox (Studio gives it free as a test, a live game shows "Coming soon!").
ShopConfig.LUCK_PASS_MULT = 2
ShopConfig.Passes = {
	x2Coins = { Name = "x2 Coins", Robux = 249, Id = 2114935238, Blurb = "Your pond earns double coins, forever." },
	x2Tongue = { Name = "x2 Tongue Length", Robux = 249, Id = 2113857348, Blurb = "Every bug gives double tongue." },
	AutoYoink = { Name = "Auto-Yoink", Robux = 349, Id = 2114749214, Blurb = "Tugs in the bugs near you for you, forever." },
	VIPPond = { Name = "VIP Pond", Robux = 349, Id = 2113281386, Blurb = "+10 pond slots, forever." },
	RainbowTongue = { Name = "Rainbow Tongue", Robux = 149, Id = 2115097424, Blurb = "A shiny rainbow tongue skin." },
	BigBelly = { Name = "Big Belly", Robux = 129, Id = 2114399347, Blurb = "+3 pond slots, forever. (No longer sold.)", OffSale = true },
	-- 2026-12-15 (Strength removed): was "x2 Strength Training" (key x2Strength, same Roblox pass). Every lick in the
	-- Lollipop Gym now gives double TONGUE (EconomyConfig.LickTongue). DataService moves old x2Strength perks over.
	x2Training = { Name = "x2 Tongue Training", Robux = 199, Id = 2114441328, Blurb = "Every lollipop lick gives double tongue." },
	x2Luck = { Name = "x2 Luck", Robux = 399, Id = 2121278428, Blurb = "Rare critters and mutations x2 as likely, forever." },
	-- 2026-12-22 (owner: "a grappling hook gamepass at 500 robux that allows you to skip all grappling in the game"): hold
	-- the hook out (HOOK button by GRAPPLE) and GRAPPLE goes straight to the top of that climb, no timing ring
	-- (ClimbConfig.Hook, GrappleService "hook"). The 8th pass card (Pass_8). Icon: Marketing/Store Icons/Grappling Hook.png.
	-- Pass id 2132461276 (created by the lead 2026-12-22, 500 Robux). The join check (UserOwnsGamePassAsync) and the
	-- in-game purchase (PromptGamePassPurchaseFinished) give it; GrappleService reads data.Gamepasses.GrapplingHook.
	GrapplingHook = { Name = "Grappling Hook", Robux = 500, Id = 2132461276, Blurb = "Hold out the hook and GRAPPLE: zip straight to the top, no timing!",
		Icon = "rbxassetid://97357819878104" }, -- the store icon, uploaded 2026-12-22
}
ShopConfig.VIP_SLOTS = 10
ShopConfig.BIG_BELLY = 3 -- 2026-12-15: Big Belly owners get +3 POND SLOTS now (the belly is gone)
ShopConfig.AUTO_YOINK_EVERY = 1.2 -- (unused since Phase 10: Auto-Yoink runs full auto tugs, see YoinkService autoTugs)

-- what a product gives: a list of { Kind, ... }
--   Lucky N        Lucky Yoinks (your next N critter catches are at least Rare, x3 mutation luck)
--   Jar Jar N      open N jars (critters go to your Inventory, even if it's full)
--   Pass Pass      a gamepass perk, saved in your data (from a bundle)
--   CoinPack Pack  a coin pack (EconomyConfig.Shop.CoinPacks[Pack]: minutes of your income)
--   Lollipop Index unlock that lollipop (and the ones before it) at the Lollipop Gym
--   Luck Seconds   x2 mutation luck for you
--   Swarm Seconds  the whole server gets x2 tongue from bugs
--   Skin Skin      an exclusive tongue skin
ShopConfig.Products = {
	-- ⭐ featured offers (once per player)
	StarterPondPack = {
		Name = "Starter Pond Pack!", Robux = 49, Id = 3741901664, Once = true, Hours = 72,
		Contents = {
			{ Kind = "Pass", Pass = "RainbowTongue" },
			{ Kind = "Lucky", N = 5 },
			{ Kind = "Jar", Jar = "RainbowJar", N = 1 },
			{ Kind = "CoinPack", Pack = 2 },
			{ Kind = "Lollipop", Index = 3 }, -- Jawbreaker: 50x the first lolly's power
		},
	},
	BigFrogBundle = {
		Name = "Big Frog Bundle!", Robux = 299, Id = 3741901696, Once = true, AfterTutorial = true,
		Contents = {
			{ Kind = "Pass", Pass = "x2Coins" },
			{ Kind = "Lucky", N = 25 },
			{ Kind = "CoinPack", Pack = 3 },
			{ Kind = "Skin", Skin = "Golden" },
			{ Kind = "Lollipop", Index = 4 }, -- Mega Sucker
		},
	},
	-- v163b: a late-game one-time bundle (shown once the Big Frog Bundle is bought or you reach the Sunscorch Desert).
	-- Separately: x2 Luck 399 + 25 Lucky 169 + 3 Rainbow Jars 447 + Coin Chest 399 = 1414 -> 499 (save 64%).
	CosmicBundle = {
		Name = "Cosmic Frog Bundle!", Robux = 499, Id = 3743458020, Once = true,
		Contents = {
			{ Kind = "Pass", Pass = "x2Luck" },
			{ Kind = "Lucky", N = 25 },
			{ Kind = "Jar", Jar = "RainbowJar", N = 3 },
			{ Kind = "CoinPack", Pack = 3 },
		},
	},
	-- Lucky Yoinks
	Lucky1 = { Name = "+1 Lucky Yoink", Robux = 10, Id = 3741901720, Contents = { { Kind = "Lucky", N = 1 } } },
	Lucky3 = { Name = "+3 Lucky Yoinks", Robux = 25, Id = 3741901728, Contents = { { Kind = "Lucky", N = 3 } } },
	Lucky10 = { Name = "+10 Lucky Yoinks", Robux = 75, Id = 3741901740, Contents = { { Kind = "Lucky", N = 10 } } },
	Lucky25 = { Name = "+25 Lucky Yoinks", Robux = 169, Id = 3741901757, Contents = { { Kind = "Lucky", N = 25 } } },
	-- Mystery Jars
	BugJar_x1 = { Name = "Bug Jar", Robux = 49, Id = 3741901762, Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 } } },
	BugJar_x3 = { Name = "3 Bug Jars", Robux = 129, Id = 3741901781, Contents = { { Kind = "Jar", Jar = "BugJar", N = 3 } } },
	BugJar_x10 = { Name = "10 Bug Jars", Robux = 399, Id = 3741901796, Contents = { { Kind = "Jar", Jar = "BugJar", N = 10 } } },
	RainbowJar = { Name = "Rainbow Jar", Robux = 149, Id = 3741901806, Contents = { { Kind = "Jar", Jar = "RainbowJar", N = 1 } } },
	-- 2026-12-16 (removed from the game): the 3 old crate products are no longer sold (no shop
	-- card, onBuy refuses OffSale). Kept only so a purchase still in flight is granted: each crate became a Bug Jar.
	-- Owner: take Ids 3741901814 / 3741901824 / 3741901838 off sale on the Creator Dashboard.
	OldCrate_x1 = { Name = "Bug Jar", Robux = 39, Id = 3741901814, OffSale = true, Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 } } },
	OldCrate_x3 = { Name = "3 Bug Jars", Robux = 99, Id = 3741901824, OffSale = true, Contents = { { Kind = "Jar", Jar = "BugJar", N = 3 } } },
	OldCrate_x10 = { Name = "10 Bug Jars", Robux = 299, Id = 3741901838, OffSale = true, Contents = { { Kind = "Jar", Jar = "BugJar", N = 10 } } },
	-- boosts
	Luck15 = { Name = "x2 Luck (15 min)", Robux = 9, Id = 3741901856, Contents = { { Kind = "Luck", Seconds = 900 } } },
	FlySwarm = { Name = "Fly Swarm", Robux = 99, Id = 3741901865, Contents = { { Kind = "Swarm", Seconds = 900 } } },
	-- coins (minutes of your income: they stay useful as you grow)
	Coins1 = { Name = "Coin Pouch", Robux = 9, Id = 3741901875, Contents = { { Kind = "CoinPack", Pack = 1 } } },
	Coins2 = { Name = "Coin Sack", Robux = 99, Id = 3741901882, Contents = { { Kind = "CoinPack", Pack = 2 } } },
	Coins3 = { Name = "Coin Chest", Robux = 399, Id = 3741901891, Contents = { { Kind = "CoinPack", Pack = 3 } } },
	-- v161c (owner: "add the ability to buy strength and tongue for robux"): they grow with you too
	--   StrengthPack Minutes  that many minutes of licking your best lollipop (EconomyConfig.LICKS_PER_SECOND), as
	--                         TONGUE since 2026-12-15 (Strength removed). These 3 are HIDDEN from the shop (no
	--                         StrengthOrder row; OffSale since 2026-12-17, so Remotes.Buy refuses them too); kept only so a purchase still in flight is granted. Owner decides
	--                         on the Creator Dashboard whether to archive or rename them.
	--   TonguePack Pct Min    +Pct of your tongue length, at least Min studs
	Strength1 = { Name = "Strength Snack", Robux = 5, Id = 3742579451, OffSale = true, Contents = { { Kind = "StrengthPack", Minutes = 10 } } },
	Strength2 = { Name = "Strength Feast", Robux = 49, Id = 3742579482, OffSale = true, Contents = { { Kind = "StrengthPack", Minutes = 120 } } },
	Strength3 = { Name = "Strength Mountain", Robux = 199, Id = 3742579502, OffSale = true, Contents = { { Kind = "StrengthPack", Minutes = 720 } } },
	Tongue1 = { Name = "Tongue Stretch", Robux = 5, Id = 3742579516, Contents = { { Kind = "TonguePack", Pct = 0.1, Min = 250 } } },
	Tongue2 = { Name = "Mega Stretch", Robux = 49, Id = 3742579535, Contents = { { Kind = "TonguePack", Pct = 0.5, Min = 2500 } } },
	Tongue3 = { Name = "Giga Stretch", Robux = 199, Id = 3742579552, Contents = { { Kind = "TonguePack", Pct = 2, Min = 15000 } } },
}
ShopConfig.TongueOrder = { "Tongue1", "Tongue2", "Tongue3" }
-- how much a pack gives this save (the shop shows it, ShopService grants it)
function ShopConfig.PackAmount(line, d): number
	local Econ = require(script.Parent:WaitForChild("EconomyConfig"))
	if line.Kind == "StrengthPack" then
		local lick = Econ.LickTongue({ Lollipops = math.max((d and d.Lollipops) or 0, 1), Evolution = d and d.Evolution, Gamepasses = d and d.Gamepasses })
		return math.max(100, math.floor(lick * Econ.LICKS_PER_SECOND * 60 * line.Minutes))
	elseif line.Kind == "TonguePack" then
		return math.max(line.Min, math.floor(((d and d.Tongue) or 0) * line.Pct))
	end
	return 0
end
-- Free Chest in the hub: favorite the game once to open it (FreeChestClient + ShopService ClaimFree).
-- Strong for a new player: 3 guaranteed-Rare-or-better catches, a Bug Jar critter, 15 min x2 luck, coins.
-- Daily Lily Pads: one pad every 20 h, day 1 -> 7 then it loops. Miss more than 48 h and you're back to day 1.
ShopConfig.DAILY_COOLDOWN = 20 * 3600
ShopConfig.DAILY_RESET = 48 * 3600
ShopConfig.Daily = {
	{ Title = "COINS!", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 5, Min = 500 } } },
	{ Title = "LUCKY YOINK!", Emoji = "🍀", Contents = { { Kind = "Lucky", N = 1 } } },
	{ Title = "X2 LUCK 15M!", Emoji = "✨", Contents = { { Kind = "Luck", Seconds = 900 } } },
	{ Title = "BIG COINS!", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 15, Min = 2500 } } },
	{ Title = "BUG JAR!", Emoji = "🐞", Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 } } },
	{ Title = "3 LUCKY YOINKS!", Emoji = "🍀", Contents = { { Kind = "Lucky", N = 3 } } },
	{ Title = "GOLDEN TONGUE + BUG JAR!", Emoji = "👑", Contents = { { Kind = "Skin", Skin = "Golden" }, { Kind = "Jar", Jar = "BugJar", N = 1 }, { Kind = "IncomeCoins", Minutes = 30, Min = 5000 } } },
}
-- v163h (MonthSim: the 7 pads were the same every week, and the day-7 Golden Tongue was already owned): the streak keeps
-- counting past day 7 (DAY 8, 9...). Week 2 pays coins x1.5, week 3 x2, week 4+ x2.5, +1 Lucky Yoink a week (up to +3),
-- and the 7th pad of every later week is a Rainbow Jar + Bug Jar (2026-12-16: was a Mystery Crate). Miss 48 h and it starts again at day 1.
ShopConfig.DailyWeekPrize = { Title = "RAINBOW JAR + BUG JAR!", Emoji = "🌈", Contents = { { Kind = "Jar", Jar = "RainbowJar", N = 1 }, { Kind = "Jar", Jar = "BugJar", N = 1 }, { Kind = "IncomeCoins", Minutes = 30, Min = 5000 } } }
-- the pad for a claim: claimNumber = pads already claimed in this streak (0 = the first). Returns pad, day in the week, week
function ShopConfig.DailyPad(claimNumber: number)
	local n = #ShopConfig.Daily
	local week = claimNumber // n + 1
	local i = claimNumber % n + 1
	local base = ShopConfig.Daily[i]
	if week <= 1 then return base, i, week end
	if i == n then base = ShopConfig.DailyWeekPrize end
	local mult = math.min(1 + 0.5 * (week - 1), 2.5)
	local pad = { Title = base.Title, Emoji = base.Emoji, Contents = {} }
	for _, l in base.Contents do
		local c = table.clone(l)
		if c.Kind == "IncomeCoins" then
			c.Minutes *= mult
			c.Min = math.floor((c.Min or 0) * mult)
			if #base.Contents == 1 then pad.Title = base.Title .. " x" .. mult end
		elseif c.Kind == "Lucky" then
			c.N += math.min(week - 1, 3)
			pad.Title = c.N .. " LUCKY YOINKS!"
		end
		table.insert(pad.Contents, c)
	end
	return pad, i, week
end
-- session 33: Playtime rewards (bottom of the Daily menu). Minutes played today (UTC day, adds up over visits).
ShopConfig.Playtime = {
	{ Minutes = 5, Title = "COINS", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 3, Min = 300 } } },
	{ Minutes = 10, Title = "LUCKY YOINK", Emoji = "🍀", Contents = { { Kind = "Lucky", N = 1 } } },
	{ Minutes = 20, Title = "X2 LUCK", Emoji = "✨", Contents = { { Kind = "Luck", Seconds = 600 } } },
	{ Minutes = 30, Title = "BIG COINS", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 10, Min = 1500 } } },
	{ Minutes = 45, Title = "BUG JAR", Emoji = "🐞", Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 } } },
	{ Minutes = 60, Title = "JAR + LUCKY", Emoji = "🎁", Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 }, { Kind = "Lucky", N = 2 } } },
}
-- session 33: Daily Quests (Grandpa Toad's ring, MenuQuests). 3 quests a day; reward N unlocks when N are done.
ShopConfig.QuestRewards = {
	{ Title = "COINS", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 20, Min = 2000 } } },
	{ Title = "X2 LUCK", Emoji = "🍀", Contents = { { Kind = "Luck", Seconds = 900 } } },
	{ Title = "BUG JAR", Emoji = "🎁", Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 }, { Kind = "Lucky", N = 3 } } },
}
-- session 35: every Daily Quest also pays its own reward the moment it's done (shown on its row), by quest kind
ShopConfig.QuestTaskRewards = {
	Species = { Title = "Coins", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 10, Min = 1000 } } },
	Rarity = { Title = "+2 Lucky Yoinks", Emoji = "🍀", Contents = { { Kind = "Lucky", N = 2 } } },
	Size = { Title = "Bug Jar", Emoji = "🐞", Contents = { { Kind = "Jar", Jar = "BugJar", N = 1 } } },
	Bugs = { Title = "Coins", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 10, Min = 1000 } } },
	-- 2026-12-17: the first day's quests (FirstDayQuests)
	Critters = { Title = "Coins", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 10, Min = 1000 } } },
	Pond = { Title = "+2 Lucky Yoinks", Emoji = "🍀", Contents = { { Kind = "Lucky", N = 2 } } },
	Licks = { Title = "Coins", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 10, Min = 1000 } } },
}
-- 2026-12-17 playtest ("Catch 4 Rare or better" on day 1 was out of reach for a 3-minute-old frog): a brand-new frog's
-- first quest list is these three, all done in ~10 minutes of normal play (ShopService makeQuests, first day only).
--   Bugs  = yoink N bugs        Pond = have N critters in your pond (counted from data.Pond)
--   Licks = N licks at the gym while tapping (TrainingService fires QuestProgress "Lick")
ShopConfig.FirstDayQuests = {
	{ Kind = "Bugs", Goal = 10 },
	{ Kind = "Pond", Goal = 3 },
	{ Kind = "Licks", Goal = 30 },
}
-- 2026-12-17 speedrun re-run: the normal quest rewards pay MINUTES of pond income, and the starter Koi already earns
-- ~12/s in minute 1, so "Yoink 10 bugs" paid +7,200 coins at ~0:45 (548 -> 7,866). The first day's list pays these
-- fixed amounts instead (ShopService uses them for quests marked First = true; Minutes = 0 so only Min counts).
ShopConfig.FirstDayQuestRewards = {
	Bugs = { Title = "300 Coins", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 0, Min = 300 } } },
	Pond = ShopConfig.QuestTaskRewards.Pond,
	Licks = { Title = "500 Coins", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 0, Min = 500 } } },
}
-- the 1/2/3-done chests on the first day (QuestRewards[1] is 20 minutes of income = +14,400 with the starter Koi)
ShopConfig.FirstDayQuestChests = {
	{ Title = "COINS", Emoji = "💰", Contents = { { Kind = "IncomeCoins", Minutes = 0, Min = 1000 } } },
	ShopConfig.QuestRewards[2],
	ShopConfig.QuestRewards[3],
}
-- the reward a quest row pays (client and server use this so the row shows what it pays)
function ShopConfig.QuestTaskReward(q)
	if type(q) ~= "table" then return nil end
	return (q.First and ShopConfig.FirstDayQuestRewards[q.Kind]) or ShopConfig.QuestTaskRewards[q.Kind]
end
ShopConfig.FreeChest = {
	{ Kind = "Lucky", N = 3 },
	{ Kind = "Jar", Jar = "BugJar", N = 1 },
	{ Kind = "Luck", Seconds = 900 },
	{ Kind = "CoinPack", Pack = 1 },
}

ShopConfig.LuckyOrder = { "Lucky1", "Lucky3", "Lucky10", "Lucky25" }
ShopConfig.CoinOrder = { "Coins1", "Coins2", "Coins3" }

-- jars: rarity odds (%), shown in the ODDS menu. The critter comes from the best zone you've opened.
ShopConfig.Jars = {
	BugJar = { Name = "Bug Jar", Odds = { { "Uncommon", 50 }, { "Rare", 30 }, { "Epic", 15 }, { "Legendary", 5 } } },
	RainbowJar = { Name = "Rainbow Jar", Mutation = "Rainbow", -- always Rainbow: x10 coins
		Odds = { { "Rare", 60 }, { "Epic", 30 }, { "Legendary", 10 } } },
}

ShopConfig.SWARM_MULT = 2
ShopConfig.LUCKY_MUTATION_LUCK = 3

---------------------------------------------------------------- honest value
-- cheapest way to get N Lucky Yoinks from the Lucky packs
local function luckyPrice(n: number): number
	local best = {}
	best[0] = 0
	for i = 1, n do
		best[i] = math.huge
		for _, key in ShopConfig.LuckyOrder do
			local p = ShopConfig.Products[key]
			local k = p.Contents[1].N
			best[i] = math.min(best[i], best[math.max(i - k, 0)] + p.Robux)
		end
	end
	return best[n]
end
-- Robux price of one content line if bought on its own here (0 = not sold alone: exclusive / coins-only)
function ShopConfig.LineWorth(line): number
	if line.Kind == "Pass" then return ShopConfig.Passes[line.Pass].Robux end
	if line.Kind == "Lucky" then return luckyPrice(line.N) end
	if line.Kind == "Jar" and line.Jar == "RainbowJar" then return ShopConfig.Products.RainbowJar.Robux * line.N end
	if line.Kind == "Jar" and line.Jar == "BugJar" then return ShopConfig.Products.BugJar_x1.Robux * line.N end
	if line.Kind == "CoinPack" then return ShopConfig.Products[ShopConfig.CoinOrder[line.Pack]].Robux end
	return 0
end
function ShopConfig.Worth(key: string): number
	local sum = 0
	for _, line in ShopConfig.Products[key].Contents do sum += ShopConfig.LineWorth(line) end
	return sum
end
function ShopConfig.SavePercent(key: string): number
	local worth = ShopConfig.Worth(key)
	if worth <= 0 then return 0 end
	return math.floor((1 - ShopConfig.Products[key].Robux / worth) * 100)
end

-- which featured offer a player sees right now (nil = none). now = os.time() / server time
function ShopConfig.Featured(data, now: number): string?
	local bought = data.Purchases or {}
	local s = ShopConfig.Products.StarterPondPack
	if not bought.StarterPondPack and (data.FirstJoin or 0) > 0 and now < data.FirstJoin + s.Hours * 3600 then
		return "StarterPondPack"
	end
	if not bought.BigFrogBundle and (data.Tutorial or 0) >= 8 then return "BigFrogBundle" end
	-- v163b: after the Big Frog Bundle (or from the 7th island) comes the Cosmic Frog Bundle
	if not bought.CosmicBundle and (bought.BigFrogBundle or (data.Tongue or 0) >= 1_900_000) then return "CosmicBundle" end
	return nil
end
function ShopConfig.HasPass(data, pass: string): boolean
	return data.Gamepasses ~= nil and data.Gamepasses[pass] == true
end

-- Tongue Tailor (session 29): tongue skins for coins. Golden comes from the Big Frog Bundle, Rainbow from its pass.
-- Order = the 8 cards in MenuTongueTailor. Name "Classic" is the plain pink tongue (data.Skin = "").
ShopConfig.TongueSkins = {
	{ Name = "Classic", Display = "Classic Pink", Rarity = "Common", Coins = 0, Color = Color3.fromRGB(255, 110, 150) },
	{ Name = "Bubblegum", Display = "Bubblegum", Rarity = "Common", Coins = 750, Color = Color3.fromRGB(255, 160, 220) },
	{ Name = "Lime", Display = "Sour Lime", Rarity = "Uncommon", Coins = 5_000, Color = Color3.fromRGB(150, 255, 80) },
	{ Name = "Ocean", Display = "Ocean Blue", Rarity = "Rare", Coins = 40_000, Color = Color3.fromRGB(70, 170, 255) },
	{ Name = "Lava", Display = "Hot Lava", Rarity = "Epic", Coins = 400_000, Color = Color3.fromRGB(255, 110, 30), Neon = true },
	{ Name = "Galaxy", Display = "Galaxy", Rarity = "Legendary", Coins = 5_000_000, Color = Color3.fromRGB(140, 80, 255), Neon = true },
	{ Name = "Golden", Display = "Golden", Rarity = "Legendary", Robux = "Big Frog Bundle", Color = Color3.fromRGB(255, 205, 50), Neon = true },
	{ Name = "Rainbow", Display = "Rainbow", Rarity = "Mythic", Robux = "Rainbow Tongue pass", Color = Color3.fromRGB(255, 80, 80), Rainbow = true },
}
function ShopConfig.TongueSkin(name: string?)
	for _, s in ShopConfig.TongueSkins do if s.Name == name then return s end end
	return ShopConfig.TongueSkins[1]
end
-- does this save own the skin? (Classic is free; Rainbow = the pass; Golden = bought through the bundle)
function ShopConfig.OwnsSkin(d, name: string): boolean
	local s = ShopConfig.TongueSkin(name)
	if s.Name == "Classic" then return true end
	if d.OwnedSkins and d.OwnedSkins[name] then return true end
	if name == "Rainbow" then return ShopConfig.HasPass(d, "RainbowTongue") end
	if name == "Golden" then return d.Skin == "Golden" end
	return false
end

-- Frog skins (session 33): the second tab of the Tongue Tailor. They paint your avatar as a frog: body colour,
-- clothes hidden, big frog eyes on top of the head (ShopService dresses the character, so everyone sees it).
-- Name "None" = your own avatar (data.FrogSkin = ""). Golden comes with the Big Frog Bundle (with the Golden tongue).
ShopConfig.FrogSkins = {
	{ Name = "None", Display = "Your Avatar", Rarity = "Common", Coins = 0, Color = Color3.fromRGB(255, 220, 180) },
	{ Name = "Pond", Display = "Pond Green", Rarity = "Common", Coins = 1_000, Color = Color3.fromRGB(70, 180, 70), Belly = Color3.fromRGB(200, 235, 140) },
	{ Name = "Tree", Display = "Tree Frog", Rarity = "Uncommon", Coins = 8_000, Color = Color3.fromRGB(120, 225, 60), Belly = Color3.fromRGB(235, 245, 200), Eye = Color3.fromRGB(230, 40, 40) },
	{ Name = "Toad", Display = "Bumpy Toad", Rarity = "Rare", Coins = 60_000, Color = Color3.fromRGB(150, 110, 70), Belly = Color3.fromRGB(220, 195, 150), Spots = Color3.fromRGB(105, 75, 45), Eye = Color3.fromRGB(230, 160, 40) },
	{ Name = "Dart", Display = "Poison Dart", Rarity = "Epic", Coins = 600_000, Color = Color3.fromRGB(40, 120, 255), Spots = Color3.fromRGB(20, 20, 30), Neon = true },
	{ Name = "Lava", Display = "Lava Frog", Rarity = "Legendary", Coins = 7_500_000, Color = Color3.fromRGB(255, 90, 30), Spots = Color3.fromRGB(255, 220, 60), Eye = Color3.fromRGB(255, 230, 80), Neon = true },
	{ Name = "Golden", Display = "Golden Frog", Rarity = "Legendary", Robux = "Big Frog Bundle", Color = Color3.fromRGB(255, 205, 50), Belly = Color3.fromRGB(255, 240, 160), Neon = true },
	{ Name = "Cosmic", Display = "Cosmic Frog", Rarity = "Mythic", Coins = 75_000_000, Color = Color3.fromRGB(110, 60, 230), Spots = Color3.fromRGB(255, 255, 255), Eye = Color3.fromRGB(120, 255, 255), Neon = true },
}
function ShopConfig.FrogSkin(name: string?)
	for _, s in ShopConfig.FrogSkins do if s.Name == name then return s end end
	return ShopConfig.FrogSkins[1]
end
function ShopConfig.OwnsFrogSkin(d, name: string): boolean
	if ShopConfig.FrogSkin(name).Name == "None" then return true end
	if d.OwnedFrogSkins and d.OwnedFrogSkins[name] then return true end
	if name == "Golden" then return ShopConfig.OwnsSkin(d, "Golden") or (d.OwnedSkins ~= nil and d.OwnedSkins.Golden == true) end
	return false
end

-- 2026-12-16: the Rainbow Tongue pass card says what the skin gives (SkinBuffs)
do
	local SkinBuffs = require(script.Parent:WaitForChild("SkinBuffs"))
	ShopConfig.Passes.RainbowTongue.Blurb = "A shiny rainbow tongue skin: " .. SkinBuffs.Short(SkinBuffs.Tongue.Rainbow) .. "."
end

return ShopConfig
