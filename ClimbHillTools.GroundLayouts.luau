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
			{ Name = "Barn", From = { 26, -30 }, Only = { "Barn" }, FrontWas = 270, At = { 50, -52 }, Front = true, Side = "Right" },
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
}
