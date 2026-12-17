--[[
	ClimbHillTools.GroundLayouts (ModuleScript under ServerStorage.ClimbHillTools; Studio Edit only)
	2026-12-16: where everything stands on each island's ground floor (tools + rules: ClimbHillTools.Ground).
	All spots are { right, forward } studs from the hub as a player arriving sees it (entrance = { 0, -86 }).
	  Middle         = middle of the open floor (the six spawn areas close in on it)
	  Entry          = { right0, right1, forward1 }: the spot you step onto, kept open
	  Pieces         = { Name, From = where its props stood before the first move, Reach = studs round From, Only = { prop
	                   names }, FrontWas = compass degrees its front looked at then, At = where it goes, Face = nil (the
	                   entrance) | "middle" | { right, forward }, Keep = true (don't turn), Flat = true (a path you walk
	                   on), Front = true (has a front: checked), Side = "Left" | "Right" }
	  Spawns         = L1 L2 L3 R1 R2 R3 (middle of each box, SpawnSize studs square)
	  PortalFrontWas = compass degrees the portal looked at before the first move; its spot is Layout.Portal in
	                   ReplicatedStorage.ClimbHills.<Island> (the travel spot follows it)
]]
return {
	Farm = {
		Middle = { 26, -25 },
		Entry = { -10, 16, -82 }, -- the Garden-to-Farm stairs' worn earth patch
		Foot = { 60, 37 },
		SpawnSize = 14,
		PortalFrontWas = 164,
		Pieces = {
			{ Name = "Barn", From = { 26, -30 }, Only = { "Barn" }, At = { 50, -52 }, Front = true, Side = "Right" },
			{ Name = "SiloA", From = { 25, 0 }, Reach = 4, Only = { "Silo" }, FrontWas = 274, At = { 67, -32 }, Side = "Right" },
			{ Name = "SiloB", From = { 36, -1 }, Reach = 4, Only = { "Silo" }, FrontWas = 274, At = { 74, -20 }, Side = "Right" },
			{ Name = "ChickenCoop", From = { 53, -53 }, Only = { "ChickenCoop" }, FrontWas = 108, At = { 2, -1 }, Front = true, Side = "Left" },
			{ Name = "DirtPath", From = { 1, -10 }, Reach = 12, Only = { "Path" }, FrontWas = 104, At = { 14.5, -58.75 }, Face = { 26, -25 }, Flat = true }, -- from the stairs' top step to the middle (+ PathEnd, the round patch there)
			-- brought back from ServerStorage.Backup_2026-12-16_FarmHill for the left side (already tagged with GroundPiece)
			{ Name = "HayBales", From = { 0, 0 }, Only = {}, At = { 19, 4 }, Side = "Left" },
			{ Name = "FenceRun", From = { 0, 0 }, Only = {}, At = { -30, -46 }, Front = true, Side = "Left" },
		},
		Spawns = { { -6, -64 }, { 0, -46 }, { 8, -28.5 }, { 62, 19 }, { 52, -1 }, { 37, -17 } },
	},
	Desert = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 62, 12 } },
		ShopVia = { 25.2, -18.1 }, -- the bend on the way to the shop (it stands beyond the main right piece)
		Foot = { 27, 30 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Pyramid", From = { 30, 69 }, Reach = 6, Only = { "Pyramid" }, At = { 66.5, -23 }, Front = true, Side = "Right" },
			{ Name = "Obelisk", From = { 52, -52 }, Reach = 5, Only = { "Obelisk" }, At = { 4, 22 }, Side = "Left" },
			{ Name = "SkullA", From = { 43, -66 }, Reach = 4, Only = { "Skull" }, At = { -2.5, 3 }, Front = true, Side = "Left" },
			{ Name = "SkullB", From = { 67, -43 }, Reach = 4, Only = { "Skull" }, At = { 23.5, -77.5 }, Front = true, Side = "Right" },
			{ Name = "SkullC", From = { 79, -27 }, Reach = 4, Only = { "Skull" }, At = { 84, 2 }, Front = true, Side = "Right" },
			{ Name = "SkullD", From = { 17, 66 }, Reach = 4, Only = { "Skull" }, At = { 0, 12.5 }, Front = true, Side = "Left" },
			{ Name = "CactusA", From = { 80, 13 }, Reach = 5, Only = { "Cactus" }, At = { 58, 58 }, Side = "Right" },
			{ Name = "CactusB", From = { 38, -56 }, Reach = 5, Only = { "Cactus" }, At = { 26, 52 }, Side = "Left" },
		},
		Spawns = { { 4, -34.5 }, { 10, -16 }, { 22.5, -1 }, { 32.5, -56 }, { 47.5, -46 }, { 35, -33.5 } },
	},
	Reef = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 66, 20 } },
		ShopVia = { 28.3, -17.6 }, -- the bend on the way to the shop (it stands beyond the main right piece)
		Foot = { 24, 27 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Ship", From = { 71, 5 }, Reach = 5, Only = { "Ship" }, At = { 68.5, -17.5 }, Front = true, Side = "Right" },
			{ Name = "CoralA", From = { 57, -48 }, Reach = 7, Only = { "Coral", "Starfish" }, At = { 58.5, 56.5 }, Side = "Right" },
			{ Name = "CoralB", From = { 66, 46 }, Reach = 6, Only = { "Coral" }, At = { -3.5, 5.5 }, Side = "Left" },
			{ Name = "CoralC", From = { 32, 66 }, Reach = 6, Only = { "Coral" }, At = { 25, 52 }, Side = "Left" },
			{ Name = "ClamA", From = { 35, -56 }, Reach = 5, Only = { "Clam" }, At = { 23, -78 }, Front = true, Side = "Right" },
			{ Name = "KelpA", From = { 44, -52 }, Reach = 4, Only = { "Kelp" }, At = { -3.5, 20 }, Side = "Left" },
			{ Name = "KelpB", From = { 78, -27 }, Reach = 4, Only = { "Kelp" }, At = { 84, -1 }, Side = "Right" },
			{ Name = "KelpC", From = { 14, 72 }, Reach = 4, Only = { "Kelp" }, At = { 2.5, 18 }, Side = "Left" },
			{ Name = "BubblesA", From = { 50, -44 }, Reach = 3, Only = { "Bubbles" }, At = { 67, -38 }, Float = true, Side = "Right" },
			{ Name = "BubblesB", From = { 18, 65 }, Reach = 6, Only = { "Bubbles" }, At = { 26, 64 }, Float = true, Side = "Left" },
			{ Name = "BubblesC", From = { 73, -14 }, Reach = 3, Only = { "Bubbles" }, At = { 47, 55 }, Float = true, Side = "Left" },
			{ Name = "BubblesD", From = { 74, 6 }, Reach = 14, Only = { "Bubbles" }, At = { 66, -7 }, Float = true, Side = "Right" },
			{ Name = "StarfishA", From = { 70, 0 }, Reach = 3, Only = { "Starfish" }, At = { 76, -34 }, Side = "Right" },
			{ Name = "StarfishB", From = { 79, 10 }, Reach = 3, Only = { "Starfish" }, At = { 84, -7 }, Side = "Right" },
			{ Name = "StarfishC", From = { 85, 2 }, Reach = 3, Only = { "Starfish" }, At = { 78, -4 }, Side = "Right" },
		},
		Spawns = { { 0, -31 }, { 12.5, -16 }, { 22.5, 4 }, { 27.5, -56 }, { 45, -46 }, { 37.5, -31 } },
	},
	Safari = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 64, 28 } },
		ShopVia = { 27.3, -26.0 }, -- the bend on the way to the shop (it stands beyond the main right piece)
		Foot = { -19.5, 31 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "WateringHole", From = { 46, 59 }, Reach = 6, Only = { "WateringHole" }, At = { 70, -14 }, Side = "Right" },
			{ Name = "Acacia", From = { 34, 67 }, Reach = 6, Only = { "AcaciaTree" }, At = { 66, 56 }, Canopy = true, Side = "Right" },
			{ Name = "StudTree", From = { 14, -65 }, Reach = 6, Only = { "StudTree" }, At = { 0.5, 9.5 }, Canopy = true, Side = "Left" },
			{ Name = "Tower", From = { -13, -65 }, Reach = 5, Only = { "LookoutTower" }, At = { 5.5, 31 }, Front = true, Side = "Left" },
			{ Name = "Jeep", From = { 53, -58 }, Reach = 5, Only = { "SafariJeep" }, At = { 69, -34 }, Front = true, Side = "Right" },
			{ Name = "Termite", From = { 61, -52 }, Reach = 5, Only = { "TermiteMound" }, At = { 76.5, 3 }, Side = "Right" },
			{ Name = "BouldersR", From = { 43, -50 }, Reach = 6, Only = { "Boulder" }, At = { 21, -82 }, Side = "Right" },
			{ Name = "BouldersL", From = { -1.5, -72 }, Reach = 7, Only = { "Boulder" }, At = { 26, 53.5 }, Side = "Left" },
			{ Name = "GrassA", From = { -7, -67 }, Reach = 3, Only = { "TallGrass" }, At = { -7, -5 }, Side = "Left" },
			{ Name = "GrassB", From = { -32, -65 }, Reach = 3, Only = { "TallGrass" }, At = { -23, -44 }, Side = "Left" },
			{ Name = "GrassC", From = { -14, -77 }, Reach = 3, Only = { "TallGrass" }, At = { 33.5, -80 }, Side = "Right" },
			{ Name = "GrassD", From = { 30, 56 }, Reach = 3, Only = { "TallGrass" }, At = { 58, 62 }, Side = "Right" },
		},
		Spawns = { { 2.5, -33.5 }, { 12, -17 }, { 25, -3.5 }, { 27.5, -61 }, { 37.5, -46 }, { 45, -31 } },
	},
	Circus = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 60, 32 } },
		ShopVia = { 33.0, -1.4 }, -- the bend on the way to the shop (it stands beyond the main right piece)
		Foot = { 18, 30 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "BigTop", From = { -16, -1 }, Reach = 5, Only = { "BigTop" }, At = { 67.5, -18.5 }, Front = true, Side = "Right" },
			{ Name = "Carousel", From = { -20, -25 }, Reach = 5, Only = { "Carousel" }, At = { -16.5, 0.5 }, Side = "Left" },
			{ Name = "BalloonsA", From = { 53, 55 }, Reach = 4, Only = { "Balloons" }, At = { 59.5, 58 }, Side = "Right" },
			{ Name = "BalloonsB", From = { -5, 14 }, Reach = 4, Only = { "Balloons" }, At = { -1.5, 14.5 }, Side = "Left" },
			{ Name = "BalloonsC", From = { 72, 0 }, Reach = 4, Only = { "Balloons" }, At = { 80, 5 }, Side = "Right" },
			{ Name = "BalloonsD", From = { 42, -48 }, Reach = 4, Only = { "Balloons" }, At = { -21.5, -20 }, Side = "Left" },
			{ Name = "CaneA", From = { 11, -51 }, Reach = 4, Only = { "CandyCane" }, At = { 18, -79 }, Side = "Right" },
			{ Name = "CaneB", From = { 41, 21 }, Reach = 4, Only = { "CandyCane" }, At = { 24, 51 }, Side = "Left" },
			{ Name = "CaneC", From = { 39, -59 }, Reach = 4, Only = { "CandyCane" }, At = { 65, -38 }, Side = "Right" },
			{ Name = "LolliA", From = { 24, -29 }, Reach = 4, Only = { "Lollipop" }, At = { -25, -25.5 }, Side = "Left" },
			{ Name = "LolliB", From = { -17, 14 }, Reach = 4, Only = { "Lollipop" }, At = { 81, 20 }, Side = "Right" },
			{ Name = "LolliC", From = { 36, 4 }, Reach = 4, Only = { "Lollipop" }, At = { 22, 60 }, Side = "Left" },
			{ Name = "GiftA", From = { 34, -53 }, Reach = 3, Only = { "GiftBox" }, At = { 66, 53 }, Side = "Right" },
			{ Name = "GiftB", From = { 26, -8 }, Reach = 3, Only = { "GiftBox" }, At = { -3.5, 20 }, Side = "Left" },
			{ Name = "GiftC", From = { 79, -3 }, Reach = 3, Only = { "GiftBox" }, At = { 66, -43 }, Side = "Right" },
		},
		Spawns = { { 0, -26 }, { 15, -8.5 }, { 22.5, 9 }, { 30, -58.5 }, { 45, -46 }, { 35, -33.5 } },
	},
	Volcano = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 66, 16 } },
		ShopVia = { 30.2, -17.2 }, -- the bend on the way to the shop (it stands beyond the main right piece)
		Foot = { 24, 27 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Forge", From = { 28, -65 }, Reach = 5, Only = { "Forge" }, At = { 70, -17 }, Front = true, Side = "Right" },
			{ Name = "LavaA", From = { 54, 51 }, Reach = 5, Only = { "LavaPool" }, At = { 61.5, 49 }, Side = "Right" },
			{ Name = "LavaB", From = { 37, -44 }, Reach = 5, Only = { "LavaPool" }, At = { -1.2, 7 }, Side = "Left" },
			{ Name = "ObsA", From = { 34, -53 }, Reach = 4, Only = { "Obsidian" }, At = { 22.5, 51.5 }, Side = "Left" },
			{ Name = "ObsB", From = { 41, -59 }, Reach = 4, Only = { "Obsidian" }, At = { 66, -31 }, Side = "Right" },
			{ Name = "ObsC", From = { 34, 69 }, Reach = 4, Only = { "Obsidian" }, At = { -11.5, -14 }, Side = "Left" },
			{ Name = "ObsD", From = { 42, 3 }, Reach = 4, Only = { "Obsidian" }, At = { 84, -4 }, Side = "Right" },
			{ Name = "BrazA", From = { 60, -46 }, Reach = 3, Only = { "Brazier" }, At = { 21, -82 }, Side = "Right" },
			{ Name = "BrazB", From = { 15, 61 }, Reach = 3, Only = { "Brazier" }, At = { 16, 50.5 }, Side = "Left" },
			{ Name = "BrazC", From = { 22, 75 }, Reach = 3, Only = { "Brazier" }, At = { 66, -25 }, Side = "Right" },
			{ Name = "BrazD", From = { 64, 13 }, Reach = 3, Only = { "Brazier" }, At = { 24, 64 }, Side = "Left" },
		},
		Spawns = { { 5, -33.5 }, { 12, -17 }, { 24, -2 }, { 27.5, -58.5 }, { 42.5, -48.5 }, { 42.5, -31 } },
	},
	Jungle = {
		Middle = { 29, -22 },
		Portal = { -26, -68 }, -- = Layout.Portal in the island module
		Shop = { At = { 45, -51 } },
		Foot = { 39, 8 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "TreeBig", From = { 65, 39 }, Reach = 5, Only = { "StudTree" }, At = { 74.5, -26 }, Canopy = true, Side = "Right" },
			{ Name = "TreeSmall", From = { -14, -54 }, Reach = 5, Only = { "StudTree" }, At = { -10.5, -3 }, Canopy = true, Side = "Left" },
			{ Name = "Rock", From = { 39, 36 }, Reach = 5, Only = { "MossyRock" }, At = { -17.8, -39.8 }, Side = "Left" },
			{ Name = "FernA", From = { 77, 25 }, Reach = 5, Only = { "Fern" }, At = { 2.5, 8 }, Side = "Left" },
			{ Name = "FernB", From = { -26, -77 }, Reach = 5, Only = { "Fern" }, At = { -14, -20 }, Side = "Left" },
			{ Name = "FernC", From = { -25, -64 }, Reach = 5, Only = { "Fern" }, At = { -19.8, -50 }, Side = "Left" },
			{ Name = "FernD", From = { -37, -70 }, Reach = 5, Only = { "Fern" }, At = { 78.5, 9.5 }, Side = "Right" },
			{ Name = "FernE", From = { 72, 9 }, Reach = 5, Only = { "Fern" }, At = { 24.5, -76.5 }, Side = "Right" },
		},
		Spawns = { { 3.8, -44 }, { 11.5, -27 }, { 21, -10 }, { 56, 23 }, { 55.5, 4 }, { 40.5, -9.5 } },
	},
	Arctic = {
		Middle = { 35, -14 },
		Portal = { -9.5, -61 }, -- = Layout.Portal in the island module
		Shop = { At = { 40.5, -55.5 } },
		Foot = { 34.5, 23.5 }, FootSize = 8,
		SpawnSize = 14,
		Pieces = {
			{ Name = "Igloo", From = { 11, -69 }, Reach = 5, Only = { "Igloo" }, At = { 64, -32.5 }, Front = true, Side = "Right" },
			{ Name = "Pond", From = { 13, -42 }, Reach = 5, Only = { "FrozenPond" }, At = { -5.5, 2 }, Side = "Left" },
			{ Name = "Cabin", From = { 25, 0 }, Reach = 5, Only = { "LogCabin" }, At = { 67, 42 }, Front = true, Side = "Right" },
			{ Name = "PinesA", From = { -14, -72 }, Reach = 4, Only = { "SnowyPine" }, At = { 30, 68 }, Canopy = true, Side = "Left" },
			{ Name = "PinesB", From = { 35, 47 }, Reach = 5, Only = { "SnowyPine" }, At = { 83, -2 }, Canopy = true, Side = "Right" },
			{ Name = "PinesC", From = { 39, 65 }, Reach = 5, Only = { "SnowyPine" }, At = { 33.5, 45.5 }, Canopy = true, Side = "Left" },
			{ Name = "PinesD", From = { -18, -61 }, Reach = 4, Only = { "SnowyPine" }, At = { 29, 80 }, Canopy = true, Side = "Left" },
			{ Name = "PinesE", From = { -19, -82 }, Reach = 4, Only = { "SnowyPine" }, At = { 28, -82 }, Canopy = true, Side = "Right" },
			{ Name = "StudTree", From = { 34, -72 }, Reach = 6, Only = { "StudTree" }, At = { 84, 16 }, Canopy = true, Side = "Right" },
			{ Name = "Snowman", From = { 17, -19 }, Reach = 5, Only = { "Snowman" }, At = { 7, -46.5 }, Front = true, Side = "Left" },
			{ Name = "Sled", From = { -6, -53 }, Reach = 5, Only = { "Sled" }, At = { 76, 30 }, Front = true, Side = "Right" },
			{ Name = "CrystalA", From = { -1, -28 }, Reach = 4, Only = { "IceCrystals" }, At = { 80, -12 }, Side = "Right" },
			{ Name = "CrystalB", From = { -7, -40 }, Reach = 4, Only = { "IceCrystals" }, At = { 5.5, 14 }, Side = "Left" },
			{ Name = "CrystalC", From = { 30, 76 }, Reach = 4, Only = { "IceCrystals" }, At = { 32.5, 56.5 }, Side = "Left" },
			{ Name = "PileA", From = { 45, -72 }, Reach = 3, Only = { "SnowPile" }, At = { 19, -83 }, Side = "Right" },
			{ Name = "PileB", From = { 27, -54 }, Reach = 3, Only = { "SnowPile" }, At = { -9, -36 }, Side = "Left" },
			{ Name = "PileC", From = { -27, -80 }, Reach = 3, Only = { "SnowPile" }, At = { -14, -44 }, Side = "Left" },
			{ Name = "PileD", From = { 26, 65 }, Reach = 3, Only = { "SnowPile" }, At = { 22, 64 }, Side = "Left" },
			{ Name = "PileE", From = { 38, 65 }, Reach = 8, Only = { "SnowPile" }, At = { 83, -20 }, Side = "Right" },
		},
		Spawns = { { 12, -24 }, { 21.8, -7 }, { 32, 10.5 }, { 58, 2.5 }, { 52.5, 19.5 }, { 41.5, -5.5 } },
	},
	Dino = {
		Middle = { 28, -14 },
		Portal = { -14.8, -62 }, -- = Layout.Portal in the island module
		Shop = { At = { 42, -56 } },
		Foot = { 39, 29.5 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Volcano", From = { 32, 63 }, Reach = 6, Only = { "MiniVolcano" }, At = { 67, -23.5 }, Side = "Right" },
			{ Name = "Ribcage", From = { 42, -63 }, Reach = 6, Only = { "Ribcage" }, At = { -17.6, -3.5 }, Front = true, Side = "Left" },
			{ Name = "TarPit", From = { -22, -16 }, Reach = 5, Only = { "TarPit" }, At = { 0, 15 }, Side = "Left" },
			{ Name = "TreeFernA", From = { 30, -79 }, Reach = 5, Only = { "TreeFern" }, At = { 67, 55 }, Canopy = true, Side = "Right" },
			{ Name = "TreeFernB", From = { -19.5, -9 }, Reach = 4, Only = { "TreeFern" }, At = { 75.5, -43.5 }, Canopy = true, Side = "Right" },
			{ Name = "TreeFernC", From = { -12, -19 }, Reach = 4, Only = { "TreeFern" }, At = { 31, 76 }, Canopy = true, Side = "Left" },
			{ Name = "Nest", From = { -25, 2 }, Reach = 5, Only = { "Nest" }, At = { 61.5, -43 }, Side = "Right" },
			{ Name = "FernA", From = { -2, 18 }, Reach = 4, Only = { "Fern" }, At = { 29.8, 60 }, Side = "Left" },
			{ Name = "FernB", From = { -13, 14 }, Reach = 4, Only = { "Fern" }, At = { 77.5, -1 }, Side = "Right" },
		},
		Spawns = { { 6.5, -31 }, { 14, -12.5 }, { 28.5, 10.5 }, { 60, 24 }, { 46.5, 12 }, { 34.5, -6 } },
	},
	Haunted = {
		Middle = { 28, -14 },
		Portal = { -12.5, -61.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 66, 22 } },
		ShopVia = { 29.6, -9.8 }, -- the bend on the way to the shop (it stands beyond the main right piece)
		Foot = { 21, -68 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "DeadTree", From = { 36, -69 }, Reach = 5, Only = { "DeadTree" }, At = { 87, 2 }, Canopy = true, Side = "Right" },
			{ Name = "Cauldron", From = { -26, -76 }, Reach = 5, Only = { "Cauldron" }, At = { -5, 4.5 }, Side = "Left" },
			{ Name = "Grave", From = { -6, -34 }, Reach = 5, Only = { "Grave" }, At = { -10, -3.5 }, Front = true, Side = "Left" },
			{ Name = "IronFence", From = { 29, -78 }, Reach = 5, Only = { "IronFence" }, At = { 64, -34 }, Front = true, Side = "Right" },
			{ Name = "PumpkinsA", From = { 29, 65 }, Reach = 9, Only = { "Pumpkin" }, At = { 57, 53 }, Side = "Right" },
			{ Name = "PumpkinB", From = { 46, -68 }, Reach = 4, Only = { "Pumpkin" }, At = { 60, -28 }, Side = "Right" },
			{ Name = "PumpkinC", From = { 2, -38 }, Reach = 4, Only = { "Pumpkin" }, At = { 81, -4 }, Side = "Right" },
			{ Name = "PumpkinD", From = { 22, 79 }, Reach = 4, Only = { "Pumpkin" }, At = { 8, 17.5 }, Side = "Left" },
			{ Name = "Mansion", From = { -55, 49 }, Reach = 3, Only = { "Mansion" }, At = { 70, -17 }, Front = true, Side = "Right" }, -- back from Backup_2026-12-16_HauntedHill
			{ Name = "DeadTreeB", From = { 0, -31 }, Reach = 2, Only = { "DeadTree" }, At = { 29.5, 53 }, Canopy = true, Side = "Left" }, -- back from the same backup
			{ Name = "GraveB", From = { -54, 32 }, Reach = 2, Only = { "Grave" }, At = { 27, 62 }, Front = true, Side = "Left" }, -- back from the same backup
		},
		Spawns = { { 8.5, -24.5 }, { 15.5, -7.5 }, { 27.5, 9 }, { 32.5, -53.5 }, { 40, -38.5 }, { 40, -21 } },
	},
	Sakura = {
		Middle = { 35, -14 },
		Portal = { -10, -60.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 4, -2 } },
		ShopVia = { 10.0, -64.3 }, -- the bend past the portal on the way to the shop (it stands on the left)
		Foot = { 25.5, -66.5 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "KoiPond", From = { 39, -62 }, Reach = 6, Only = { "KoiPond" }, At = { 72.5, -19.5 }, Side = "Right" },
			{ Name = "Cherry", From = { 78, 10 }, Reach = 5, Only = { "Cherry" }, At = { 85, -9 }, Canopy = true, Side = "Right" },
			{ Name = "Torii", From = { 26, 71 }, Reach = 5, Only = { "Torii" }, At = { 61, 54 }, Front = true, Side = "Left" },
			{ Name = "LanternA", From = { 39, -49 }, Reach = 4, Only = { "StoneLantern" }, At = { 16, -27 }, Side = "Left" },
			{ Name = "LanternB", From = { 42, -67 }, Reach = 12, Only = { "StoneLantern" }, At = { 67, -36 }, Side = "Right" },
			{ Name = "BambooA", From = { 62, -50 }, Reach = 2, Only = { "Bamboo" }, At = { 22, -21 }, Side = "Left" }, -- back from the same backup
			{ Name = "BambooB", From = { 69, 31 }, Reach = 2, Only = { "Bamboo" }, At = { 26, 70 }, Side = "Left" }, -- back from the same backup
		},
		Spawns = { { 32.5, 44 }, { 45, 31.5 }, { 45, 11.5 }, { 62.5, 14 }, { 37.5, -51 }, { 45, -33.5 } },
	},
	Cosmic = {
		Middle = { 35, -14 },
		Portal = { -9.5, -61 }, -- = Layout.Portal in the island module
		Shop = { At = { 45.5, -52 } },
		Foot = { 31.5, 25 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Planet", From = { 71, -28 }, Reach = 5, Only = { "Planet" }, At = { 68.5, -24 }, Float = true, Side = "Right" },
			{ Name = "Dome", From = { 49, -56 }, Reach = 6, Only = { "Dome" }, At = { 68, 50 }, Front = true, Canopy = true, Side = "Right" },
			{ Name = "Rocket", From = { 20, 77 }, Reach = 5, Only = { "Rocket" }, At = { -7.5, 3 }, Front = true, Side = "Left" },
			{ Name = "Dish", From = { 71, 27 }, Reach = 5, Only = { "Dish" }, At = { 51.5, 51.5 }, Front = true, Side = "Left" },
			{ Name = "CrystalA", From = { 84, -10 }, Reach = 3, Only = { "Crystal" }, At = { 24, -77 }, Side = "Right" },
			{ Name = "CrystalB", From = { 13, 62 }, Reach = 3, Only = { "Crystal" }, At = { -9, -9 }, Side = "Left" },
			{ Name = "CrystalC", From = { 76, 13 }, Reach = 3, Only = { "Crystal" }, At = { 34.5, 51.5 }, Side = "Left" },
			{ Name = "CrystalD", From = { 84, -1 }, Reach = 3, Only = { "Crystal" }, At = { 76.5, 3.5 }, Side = "Right" },
			{ Name = "CrystalE", From = { 50, -39 }, Reach = 3, Only = { "Crystal" }, At = { 18, 47.5 }, Side = "Left" },
			{ Name = "CrystalF", From = { 72, -43 }, Reach = 3, Only = { "Crystal" }, At = { 83, 4 }, Side = "Right" },
			{ Name = "StarA", From = { 60, -43 }, Reach = 3, Only = { "StarPost" }, At = { 1.5, -1 }, Side = "Left" },
			{ Name = "StarB", From = { 41, 74 }, Reach = 3, Only = { "StarPost" }, At = { 82.5, 10.5 }, Side = "Right" },
			{ Name = "StarC", From = { 21, 62 }, Reach = 3, Only = { "StarPost" }, At = { 20, 66.5 }, Side = "Left" },
			{ Name = "StarD", From = { 32, 73 }, Reach = 3, Only = { "StarPost" }, At = { 75, -41 }, Side = "Right" },
			{ Name = "StarE", From = { 21, 71 }, Reach = 3, Only = { "StarPost" }, At = { 28.5, 71.5 }, Side = "Left" },
			{ Name = "CrystalG", From = { 62, -4 }, Reach = 3, Only = { "Crystal" }, At = { 30.5, 59 }, Side = "Left" },
			{ Name = "CrystalH", From = { 73, -2 }, Reach = 2.5, Only = { "Crystal" }, At = { 34, 44 }, Side = "Left" },
			{ Name = "CrystalI", From = { 59, -35 }, Reach = 3, Only = { "Crystal" }, At = { 81, -7 }, Side = "Right" },
			{ Name = "StarF", From = { 67, 6 }, Reach = 3, Only = { "StarPost" }, At = { 68, -47 }, Side = "Right" },
		},
		Spawns = { { 9.3, -34.5 }, { 17, -17 }, { 25.5, 2.5 }, { 63.5, 21 }, { 50, 10.5 }, { 39.5, -5 } },
	},
	Celestial = { -- the hill stands opposite the arrival here: shop on the left, the open floor is the near half
		Middle = { 0, -35 },
		Portal = { -52, -52 }, -- = Layout.Portal in the island module
		Shop = { At = { -67.5, -11 } },
		Foot = { 4, -9 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Fountain", From = { -72, -30 }, Reach = 5, Only = { "Fountain" }, At = { 44, -64 }, Side = "Right" },
			{ Name = "HaloBlossom", From = { -57, -51 }, Reach = 6, Only = { "HaloPillar", "BlossomTree" }, At = { 27, -76 }, Canopy = true, Side = "Right" },
			{ Name = "CloudsA", From = { -57, -34 }, Reach = 5, Only = { "Cloud" }, At = { 60, -52 }, Side = "Right" },
			{ Name = "CloudB", From = { -64, -13 }, Reach = 4, Only = { "Cloud" }, At = { 76, -9 }, Side = "Right" },
			{ Name = "CloudC", From = { -64, -4 }, Reach = 4, Only = { "Cloud" }, At = { -29, -77 }, Side = "Left" },
			{ Name = "BlossomA", From = { -78, -17 }, Reach = 5, Only = { "BlossomTree" }, At = { 81, -24 }, Canopy = true, Side = "Right" },
			{ Name = "BlossomB", From = { -13, -76 }, Reach = 5, Only = { "BlossomTree" }, At = { -43, -76 }, Canopy = true, Side = "Left" },
			{ Name = "CloudPuff", From = { -50, -62 }, Reach = 5, Only = { "CloudPuff" }, At = { -69, -41 }, Side = "Left" },
			{ Name = "BoulderA", From = { -24, -78 }, Reach = 5, Only = { "MarbleBoulder" }, At = { 72, -38 }, Side = "Right" },
			{ Name = "BoulderB", From = { -70, -40 }, Reach = 4, Only = { "MarbleBoulder" }, At = { 32, -4 }, Side = "Right" },
			{ Name = "HaloPillar", From = { -64, -43 }, Reach = 3, Only = { "HaloPillar" }, At = { 73, -28 }, Side = "Right" },
			{ Name = "HarpB", From = { -48, -44 }, Reach = 3, Only = { "Harp" }, At = { 10, -66 }, Front = true, Side = "Right" },
			{ Name = "Harp", From = { -43, -53 }, Reach = 3, Only = { "Harp" }, At = { 13, -72 }, Front = true, Side = "Right" },
		},
		Spawns = { { -23, -9.5 }, { -26, -27 }, { -14, -43 }, { 50, -23 }, { 34, -34 }, { 18, -45 } },
	},
}
