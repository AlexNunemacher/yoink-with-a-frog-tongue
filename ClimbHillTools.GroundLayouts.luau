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
		SpawnSize = 14,
		PortalFrontWas = 164,
		Pieces = {
			{ Name = "Barn", From = { 26, -30 }, Only = { "Barn" }, At = { 50, -52 }, Front = true, Side = "Right" },
			{ Name = "SiloA", From = { 25, 0 }, Reach = 4, Only = { "Silo" }, FrontWas = 274, At = { 67, -32 }, Side = "Right" },
			{ Name = "SiloB", From = { 36, -1 }, Reach = 4, Only = { "Silo" }, FrontWas = 274, At = { 74, -20 }, Side = "Right" },
			{ Name = "ChickenCoop", From = { 53, -53 }, Only = { "ChickenCoop" }, FrontWas = 108, At = { 2, -1 }, Front = true, Side = "Left" },
			{ Name = "DirtPath", From = { 1, -10 }, Reach = 12, Only = { "Path" }, FrontWas = 104, At = { 13, -56 }, Face = { 26, -25 }, Flat = true },
			-- brought back from ServerStorage.Backup_2026-12-16_FarmHill for the left side (already tagged with GroundPiece)
			{ Name = "HayBales", From = { 0, 0 }, Only = {}, At = { 19, 4 }, Side = "Left" },
			{ Name = "FenceRun", From = { 0, 0 }, Only = {}, At = { -30, -46 }, Front = true, Side = "Left" },
		},
		Spawns = { { -6, -64 }, { 0, -46 }, { 8, -28.5 }, { 62, 19 }, { 52, -1 }, { 37, -17 } },
	},
	Desert = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 41.5, -52 } },
		Foot = { 28, 28.5 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Pyramid", From = { 30, 69 }, Reach = 6, Only = { "Pyramid" }, At = { 66.5, -23 }, Front = true, Side = "Right" },
			{ Name = "Obelisk", From = { 52, -52 }, Reach = 5, Only = { "Obelisk" }, At = { 4, 22 }, Side = "Left" },
			{ Name = "SkullA", From = { 43, -66 }, Reach = 4, Only = { "Skull" }, At = { -2.5, 3 }, Front = true, Side = "Left" },
			{ Name = "SkullB", From = { 67, -43 }, Reach = 4, Only = { "Skull" }, At = { 23.5, -77.5 }, Front = true, Side = "Right" },
			{ Name = "SkullC", From = { 79, -27 }, Reach = 4, Only = { "Skull" }, At = { 77, 6 }, Front = true, Side = "Right" },
			{ Name = "SkullD", From = { 17, 66 }, Reach = 4, Only = { "Skull" }, At = { 0, 12.5 }, Front = true, Side = "Left" },
			{ Name = "CactusA", From = { 80, 13 }, Reach = 5, Only = { "Cactus" }, At = { 58, 58 }, Side = "Right" },
			{ Name = "CactusB", From = { 38, -56 }, Reach = 5, Only = { "Cactus" }, At = { 26, 52 }, Side = "Left" },
		},
		Spawns = { { 4, -34.5 }, { 12, -16.5 }, { 23, 0 }, { 59, 32.5 }, { 51, 15 }, { 42, -1.5 } },
	},
	Reef = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 43, -50 } },
		Foot = { 28, 28 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Ship", From = { 71, 5 }, Reach = 5, Only = { "Ship" }, At = { 68.5, -17.5 }, Front = true, Side = "Right" },
			{ Name = "CoralA", From = { 57, -48 }, Reach = 7, Only = { "Coral", "Starfish" }, At = { 58.5, 56.5 }, Side = "Right" },
			{ Name = "CoralB", From = { 66, 46 }, Reach = 6, Only = { "Coral" }, At = { -3.5, 5.5 }, Side = "Left" },
			{ Name = "CoralC", From = { 32, 66 }, Reach = 6, Only = { "Coral" }, At = { 25, 52 }, Side = "Left" },
			{ Name = "ClamA", From = { 35, -56 }, Reach = 5, Only = { "Clam" }, At = { 23, -78 }, Front = true, Side = "Right" },
			{ Name = "KelpA", From = { 44, -52 }, Reach = 4, Only = { "Kelp" }, At = { -3.5, 20 }, Side = "Left" },
			{ Name = "KelpB", From = { 78, -27 }, Reach = 4, Only = { "Kelp" }, At = { 78, 8 }, Side = "Right" },
			{ Name = "KelpC", From = { 14, 72 }, Reach = 4, Only = { "Kelp" }, At = { 2.5, 18 }, Side = "Left" },
			{ Name = "BubblesA", From = { 50, -44 }, Reach = 3, Only = { "Bubbles" }, At = { 67, -38 }, Float = true, Side = "Right" },
			{ Name = "BubblesB", From = { 18, 65 }, Reach = 6, Only = { "Bubbles" }, At = { 26, 64 }, Float = true, Side = "Left" },
			{ Name = "BubblesC", From = { 73, -14 }, Reach = 3, Only = { "Bubbles" }, At = { 47, 55 }, Float = true, Side = "Left" },
			{ Name = "BubblesD", From = { 74, 6 }, Reach = 14, Only = { "Bubbles" }, At = { 82, 13 }, Float = true, Side = "Right" },
			{ Name = "StarfishA", From = { 70, 0 }, Reach = 3, Only = { "Starfish" }, At = { 76, -34 }, Side = "Right" },
			{ Name = "StarfishB", From = { 79, 10 }, Reach = 3, Only = { "Starfish" }, At = { 82, -6 }, Side = "Right" },
			{ Name = "StarfishC", From = { 85, 2 }, Reach = 3, Only = { "Starfish" }, At = { 72, 2 }, Side = "Right" },
		},
		Spawns = { { 4, -32.5 }, { 12.5, -16 }, { 23.5, 0.5 }, { 58.5, 30.5 }, { 52, 14 }, { 42.5, -2.5 } },
	},
	Safari = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 43, -50 } },
		Foot = { 28.5, 28 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "WateringHole", From = { 46, 59 }, Reach = 6, Only = { "WateringHole" }, At = { 70, -14 }, Side = "Right" },
			{ Name = "Acacia", From = { 34, 67 }, Reach = 6, Only = { "AcaciaTree" }, At = { 68, 50 }, Canopy = true, Side = "Right" },
			{ Name = "StudTree", From = { 14, -65 }, Reach = 6, Only = { "StudTree" }, At = { 0.5, 9.5 }, Canopy = true, Side = "Left" },
			{ Name = "Tower", From = { -13, -65 }, Reach = 5, Only = { "LookoutTower" }, At = { 5.5, 31 }, Front = true, Side = "Left" },
			{ Name = "Jeep", From = { 53, -58 }, Reach = 5, Only = { "SafariJeep" }, At = { 68.5, -33.5 }, Front = true, Side = "Right" },
			{ Name = "Termite", From = { 61, -52 }, Reach = 5, Only = { "TermiteMound" }, At = { 76.5, 3 }, Side = "Right" },
			{ Name = "BouldersR", From = { 43, -50 }, Reach = 6, Only = { "Boulder" }, At = { 26, -78 }, Side = "Right" },
			{ Name = "BouldersL", From = { -1.5, -72 }, Reach = 7, Only = { "Boulder" }, At = { 26, 53.5 }, Side = "Left" },
			{ Name = "GrassA", From = { -7, -67 }, Reach = 3, Only = { "TallGrass" }, At = { -7, -5 }, Side = "Left" },
			{ Name = "GrassB", From = { -32, -65 }, Reach = 3, Only = { "TallGrass" }, At = { -23, -44 }, Side = "Left" },
			{ Name = "GrassC", From = { -14, -77 }, Reach = 3, Only = { "TallGrass" }, At = { 33.5, -80 }, Side = "Right" },
			{ Name = "GrassD", From = { 30, 56 }, Reach = 3, Only = { "TallGrass" }, At = { 58, 62 }, Side = "Right" },
		},
		Spawns = { { 3.5, -34.5 }, { 12, -17 }, { 25.5, 2 }, { 63.5, 23.5 }, { 49.5, 10 }, { 41.5, -8 } },
	},
	Circus = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 43, -50.5 } },
		Foot = { 27.5, 29 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "BigTop", From = { -16, -1 }, Reach = 5, Only = { "BigTop" }, At = { 67.5, -18.5 }, Front = true, Side = "Right" },
			{ Name = "Carousel", From = { -20, -25 }, Reach = 5, Only = { "Carousel" }, At = { -16.5, 0.5 }, Side = "Left" },
			{ Name = "BalloonsA", From = { 53, 55 }, Reach = 4, Only = { "Balloons" }, At = { 59.5, 58 }, Side = "Right" },
			{ Name = "BalloonsB", From = { -5, 14 }, Reach = 4, Only = { "Balloons" }, At = { -1.5, 14.5 }, Side = "Left" },
			{ Name = "BalloonsC", From = { 72, 0 }, Reach = 4, Only = { "Balloons" }, At = { 80, 5 }, Side = "Right" },
			{ Name = "BalloonsD", From = { 42, -48 }, Reach = 4, Only = { "Balloons" }, At = { -21.5, -20 }, Side = "Left" },
			{ Name = "CaneA", From = { 11, -51 }, Reach = 4, Only = { "CandyCane" }, At = { 23.5, -76.5 }, Side = "Right" },
			{ Name = "CaneB", From = { 41, 21 }, Reach = 4, Only = { "CandyCane" }, At = { 24, 51 }, Side = "Left" },
			{ Name = "CaneC", From = { 39, -59 }, Reach = 4, Only = { "CandyCane" }, At = { 65, -38 }, Side = "Right" },
			{ Name = "LolliA", From = { 24, -29 }, Reach = 4, Only = { "Lollipop" }, At = { -25, -25.5 }, Side = "Left" },
			{ Name = "LolliB", From = { -17, 14 }, Reach = 4, Only = { "Lollipop" }, At = { 78, 20 }, Side = "Right" },
			{ Name = "LolliC", From = { 36, 4 }, Reach = 4, Only = { "Lollipop" }, At = { 22, 60 }, Side = "Left" },
			{ Name = "GiftA", From = { 34, -53 }, Reach = 3, Only = { "GiftBox" }, At = { 77, 37 }, Side = "Right" },
			{ Name = "GiftB", From = { 26, -8 }, Reach = 3, Only = { "GiftBox" }, At = { -3.5, 20 }, Side = "Left" },
			{ Name = "GiftC", From = { 79, -3 }, Reach = 3, Only = { "GiftBox" }, At = { 56.5, -34 }, Side = "Right" },
		},
		Spawns = { { 2, -31.5 }, { 12.5, -15.5 }, { 23, 0.5 }, { 55.5, 34.5 }, { 49, 17.5 }, { 40, 1 } },
	},
	Volcano = {
		Middle = { 28, -14 },
		Portal = { -16, -62.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 43.5, -52 } },
		Foot = { 28, 28 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Forge", From = { 28, -65 }, Reach = 5, Only = { "Forge" }, At = { 70, -17 }, Front = true, Side = "Right" },
			{ Name = "LavaA", From = { 54, 51 }, Reach = 5, Only = { "LavaPool" }, At = { 61.5, 49 }, Side = "Right" },
			{ Name = "LavaB", From = { 37, -44 }, Reach = 5, Only = { "LavaPool" }, At = { -1.2, 7 }, Side = "Left" },
			{ Name = "ObsA", From = { 34, -53 }, Reach = 4, Only = { "Obsidian" }, At = { 22.5, 51.5 }, Side = "Left" },
			{ Name = "ObsB", From = { 41, -59 }, Reach = 4, Only = { "Obsidian" }, At = { 62, -32 }, Side = "Right" },
			{ Name = "ObsC", From = { 34, 69 }, Reach = 4, Only = { "Obsidian" }, At = { -11.5, -14 }, Side = "Left" },
			{ Name = "ObsD", From = { 42, 3 }, Reach = 4, Only = { "Obsidian" }, At = { 79.5, 3 }, Side = "Right" },
			{ Name = "BrazA", From = { 60, -46 }, Reach = 3, Only = { "Brazier" }, At = { 22, -77 }, Side = "Right" },
			{ Name = "BrazB", From = { 15, 61 }, Reach = 3, Only = { "Brazier" }, At = { 16, 50.5 }, Side = "Left" },
			{ Name = "BrazC", From = { 22, 75 }, Reach = 3, Only = { "Brazier" }, At = { 56.5, -24 }, Side = "Right" },
			{ Name = "BrazD", From = { 64, 13 }, Reach = 3, Only = { "Brazier" }, At = { 24, 64 }, Side = "Left" },
		},
		Spawns = { { 3.5, -34 }, { 12, -17 }, { 24, -2 }, { 62, 21 }, { 46.5, 16.5 }, { 42.5, -2 } },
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
		Foot = { 30, 28.5 },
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
		Foot = { 42, 34 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Volcano", From = { 32, 63 }, Reach = 6, Only = { "MiniVolcano" }, At = { 67, -23.5 }, Side = "Right" },
			{ Name = "Ribcage", From = { 42, -63 }, Reach = 6, Only = { "Ribcage" }, At = { -17.6, -3.5 }, Front = true, Side = "Left" },
			{ Name = "TarPit", From = { -22, -16 }, Reach = 5, Only = { "TarPit" }, At = { 0, 15 }, Side = "Left" },
			{ Name = "TreeFernA", From = { 30, -79 }, Reach = 5, Only = { "TreeFern" }, At = { 67, 55 }, Canopy = true, Side = "Right" },
			{ Name = "TreeFernB", From = { -19.5, -9 }, Reach = 4, Only = { "TreeFern" }, At = { 75.5, -43.5 }, Canopy = true, Side = "Right" },
			{ Name = "TreeFernC", From = { -12, -19 }, Reach = 4, Only = { "TreeFern" }, At = { 31, 76 }, Canopy = true, Side = "Left" },
			{ Name = "Nest", From = { -25, 2 }, Reach = 5, Only = { "Nest" }, At = { 61.5, -43 }, Side = "Right" },
			{ Name = "FernA", From = { -2, 18 }, Reach = 4, Only = { "Fern" }, At = { 29.8, 58 }, Side = "Left" },
			{ Name = "FernB", From = { -13, 14 }, Reach = 4, Only = { "Fern" }, At = { 77.5, -1 }, Side = "Right" },
		},
		Spawns = { { 6.5, -31 }, { 14, -12.5 }, { 28.5, 10.5 }, { 60, 24 }, { 46.5, 12 }, { 34.5, -6 } },
	},
}
