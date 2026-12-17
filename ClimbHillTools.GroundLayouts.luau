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
		Portal = { -14, -63.5 }, -- = Layout.Portal in the island module
		Shop = { At = { 41.5, -52 } },
		Foot = { 28, 28.5 },
		SpawnSize = 14,
		Pieces = {
			{ Name = "Pyramid", From = { 30, 69 }, Reach = 6, Only = { "Pyramid" }, At = { 66.5, -23 }, Front = true, Side = "Right" },
			{ Name = "Obelisk", From = { 52, -52 }, Reach = 5, Only = { "Obelisk" }, At = { 2, 14.5 }, Side = "Left" },
			{ Name = "SkullA", From = { 43, -66 }, Reach = 4, Only = { "Skull" }, At = { -2.5, 3 }, Front = true, Side = "Left" },
			{ Name = "SkullB", From = { 67, -43 }, Reach = 4, Only = { "Skull" }, At = { 23.5, -77.5 }, Front = true, Side = "Right" },
			{ Name = "SkullC", From = { 79, -27 }, Reach = 4, Only = { "Skull" }, At = { 77, 6 }, Front = true, Side = "Right" },
			{ Name = "SkullD", From = { 17, 66 }, Reach = 4, Only = { "Skull" }, At = { 4.5, 23.5 }, Front = true, Side = "Left" },
			{ Name = "CactusA", From = { 80, 13 }, Reach = 5, Only = { "Cactus" }, At = { 58, 58 }, Side = "Right" },
			{ Name = "CactusB", From = { 38, -56 }, Reach = 5, Only = { "Cactus" }, At = { 26, 52 }, Side = "Left" },
		},
		Spawns = { { 4, -34.5 }, { 12, -16.5 }, { 23, 0 }, { 59, 32.5 }, { 51, 15 }, { 42, -1.5 } },
	},
	Reef = {
		Middle = { 28, -14 },
		Portal = { -14.5, -64 }, -- = Layout.Portal in the island module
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
			{ Name = "BubblesA", From = { 50, -44 }, Reach = 3, Only = { "Bubbles" }, At = { 67, -38 }, Side = "Right" },
			{ Name = "BubblesB", From = { 18, 65 }, Reach = 6, Only = { "Bubbles" }, At = { 26, 64 }, Side = "Left" },
			{ Name = "BubblesC", From = { 73, -14 }, Reach = 3, Only = { "Bubbles" }, At = { 60, 43 }, Side = "Right" },
		},
		Spawns = { { 4, -32.5 }, { 12.5, -16 }, { 23.5, 0.5 }, { 59.5, 31.5 }, { 52, 14 }, { 42.5, -2.5 } },
	},
	Safari = {
		Middle = { 28, -14 },
		Portal = { -15, -64 }, -- = Layout.Portal in the island module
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
			{ Name = "GrassA", From = { -7, -67 }, Reach = 3, Only = { "TallGrass" }, At = { -12, -13 }, Side = "Left" },
			{ Name = "GrassB", From = { -32, -65 }, Reach = 3, Only = { "TallGrass" }, At = { -27, -44 }, Side = "Left" },
			{ Name = "GrassC", From = { -14, -77 }, Reach = 3, Only = { "TallGrass" }, At = { 34, -82 }, Side = "Right" },
			{ Name = "GrassD", From = { 30, 56 }, Reach = 3, Only = { "TallGrass" }, At = { 58, 62 }, Side = "Right" },
		},
		Spawns = { { 3.5, -34.5 }, { 12, -17 }, { 25.5, 2 }, { 63.5, 23.5 }, { 49.5, 10 }, { 41.5, -8 } },
	},
}
