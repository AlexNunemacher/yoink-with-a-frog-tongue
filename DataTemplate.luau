--[[
	DataTemplate (ServerScriptService.Services.DataService.Template, ModuleScript)
	The shape of one player's saved data. New fields added here are filled in for old saves
	automatically (DataService reconciles on load). Never rename a field without a migration.
]]
return {
	Version = 1,

	-- currencies / growth
	Coins = 0,
	Tongue = 0, -- tongue length in studs: from bugs and from licking lollipops at the Lollipop Gym (never spent)
	-- (2026-12-15: Strength removed; DataService drops it from old saves)
	Lollipops = 0, -- best lollipop owned (index in EconomyConfig.Lollipops, bought in order with coins)
	Evolution = "Tadpole", -- EconomyConfig.Evolutions; Frog is free at 100 👅 (unlocks Super Hop)
	Stats = { TongueSpeed = 1, Stickiness = 1, JumpPower = 1, HopSpeed = 1 }, -- 1 = nothing bought yet (2026-12-15: BellySize removed)

	-- critters: { Id, Name, Rarity, Mutation?, Size?, Rate, Favorite? }
	-- 2026-12-15: no more belly (Carried): every catch goes to the Inventory; DataService moves old Carried critters there
	Inventory = {}, -- your critters out of the pond (EconomyConfig.INVENTORY_SLOTS); Place them in your pond near it
	Held = "", -- Id of the critter you hold in your hand ("" = none)
	Pond = { Slots = 6, Size = "Lily Pond", Critters = {}, Upgrades = {} }, -- Phase 5: EconomyConfig.Pond
	LastSeen = 0, -- os.time() of the last income tick (offline earnings)
	Frogedex = {}, -- [critterName] = true
	StarterSetClaimed = false, -- 2026-12-17: the day-1 Starter Set (5 Lily Marsh critters up to Rare) was claimed (Retention.server)
	DexClaimed = {}, -- 2026-12-15: ["<zone>"] = true once that island's set reward was claimed (EconomyConfig.DexSetRewards)
	-- (2026-12-16: Pond.Decor removed; DataService migrateDecor refunds old saves in coins)
	Pity = { Rare = 0, Epic = 0, Legendary = 0 }, -- catches since the last critter of that rarity or better
	BoostsLeft = { luck = 0, swarm = 0 }, -- 2026-12-22: seconds left of x2 Luck / your Fly Swarm; they wait while you are away (YoinkService)
	Items = { LuckyYoinks = 0, StickyHoney = 0 }, -- StickyHoney: next tugs are instant wins (Phase 6 item)

	-- progress
	BestCatchOneIn = 0, -- rarest critter ever caught, "1 in N" (Luckiest Catch leaderboard)
	BestCatchName = "",
	Tutorial = 0, -- last finished tutorial step (0..8)
	TutorialProgress = 0, -- count toward the current step's goal (e.g. 3 of 5 bugs)
	Daily = { Streak = 0, LastClaim = 0 },
	Quests = { Day = 0, List = {}, Claimed = {} }, -- session 33: Daily Quests (ShopService), List = { Kind, Arg?, Zone?, Goal, Have }
	Playtime = { Day = 0, Secs = 0, Start = 0, Claimed = {} }, -- session 33: minutes played today -> Playtime rewards
	FirstJoin = 0, -- os.time() of the first session (Starter Pack 72h timer)
	FirstLuck = 0, -- session 36: first-minute luck given (1 = Golden Fly first bug, 2 = Epic Koi first critter)
	-- 2026-12-20: islands you have reached yourself (walked / grappled there with enough tongue), [island name] = true
	-- (MovementConfig.Travel Key: "Farm", "Jungle"...). The Travel portal only goes to these (GateService). Old saves
	-- get an empty list: they grapple to each island once and it unlocks.
	Reached = {},
	Codes = {}, -- [CODE] = true once redeemed
	Purchases = {}, -- [ShopConfig product key] = times bought (Phase 9)
	FreeChestClaimed = false, -- favorited the game and opened the hub's Free Chest (once)
	Gamepasses = {}, -- [ShopConfig pass key] = true (Phase 9: real passes + perks from bundles)
	Receipts = {}, -- last Robux receipt ids already granted (so a retry never gives twice)
	Skin = "", -- tongue skin being worn: "" (Classic) or a ShopConfig.TongueSkins name
	OwnedSkins = {}, -- [skin name] = true (Tongue Tailor, session 29)
	FrogSkin = "", -- frog skin being worn: "" (your own avatar) or a ShopConfig.FrogSkins name (session 33)
	OwnedFrogSkins = {}, -- [frog skin name] = true
	TongueLevel = 0, -- Tongue Tailor upgrades bought, 0..50 (EconomyConfig tongue levels, session 35)

	Settings = {
		Musique = true,
		Sons = true,
		GraphismesBas = false,
		PasserCommuns = false,
		AutresLangues = true,
		PasserTuto = false,
		-- v161c: Settings > Show Buffs (the buff pills under the left menu buttons). 2026-12-22 (owner: "Have the boosts
		-- shown default to being turned on"): ON by default; old saves are switched on once by DataService (BuffsOnOnce)
		AfficherBonus = true,
		-- 2026-12-22 (owner: "have hide pets of yourself and others as a settings option"): your own pets (the critter in
		-- your hand + the ones in your pond) / other players' pets, hidden on YOUR screen only (PetHide.client)
		CacherMesAnimaux = false,
		CacherAutresAnimaux = false,
	},
}
