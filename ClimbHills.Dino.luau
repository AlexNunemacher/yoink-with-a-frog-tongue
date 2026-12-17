--[[
	ClimbHills.Dino (ReplicatedStorage.ClimbHills.Dino, ModuleScript, shared data)
	The Dino Valley's climb hill (Zone 10), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md. Research: References/2026-12-16 Dino Hill.
	2026-12-16 (island hill agent): a stepped columnar-basalt massif. Four lava-flow "trap" steps spiral clockwise from
	compass 131 to 297, made of flat-top hex columns with crown columns round the summit. Mesozoic cycads, horsetails and
	ferns on the mossy ledges. Built in Blender (Art/IslandHills/Dino/dino_hill.py), asset 82146390002589; the collision
	is exact hex-run blocks (Colliders.Tier1..4) plus invisible guard walls along the faces.
	Layout: arrival 324 -> shop 30 -> portal 66 -> exit 106 -> hill 130..300 (G1 at compass 121).
]]
return {
	Name = "Dino",
	Zone = 10,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone10_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone10_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "stepped columnar-basalt massif (flood-basalt trap steps, Na Pali fluting) with Mesozoic cycads, horsetails and ferns (2026-12-16 Dino Hill)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Dino") prints it live)
	Island = {
		Hub = Vector3.new(-344, 595.8, -442), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 595.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone10) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 324, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 106, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 626.74, 657.74, 688.74, 719.74 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 130, To = 300 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 1, Dist = 70 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 311, Dist = 64 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		{ Start = Vector3.new(-305.799, 596.240, -464.609), Anchor = Vector3.new(-309.142, 627.740, -468.592), Landing = Vector3.new(-317.052, 627.240, -478.012) },
		{ Start = Vector3.new(-337.141, 627.240, -488.590), Anchor = Vector3.new(-342.338, 658.740, -488.767), Landing = Vector3.new(-354.631, 658.240, -489.186) },
		{ Start = Vector3.new(-372.034, 658.240, -483.586), Anchor = Vector3.new(-376.039, 689.740, -480.270), Landing = Vector3.new(-385.512, 689.240, -472.424) },
		{ Start = Vector3.new(-395.590, 689.240, -455.678), Anchor = Vector3.new(-396.379, 720.740, -450.538), Landing = Vector3.new(-398.247, 720.240, -438.381) },
	},
	Tiers = {
		{ CFrame = CFrame.new(-318.219, 630.740, -492.568) * CFrame.Angles(0, 2.69056, 0), Size = Vector3.new(74.618, 14.000, 67.655) },
		{ CFrame = CFrame.new(-364.184, 661.740, -497.040) * CFrame.Angles(0, 3.46798, 0), Size = Vector3.new(64.418, 14.000, 66.671) },
		{ CFrame = CFrame.new(-396.735, 692.740, -469.972) * CFrame.Angles(0, 4.19011, 0), Size = Vector3.new(65.703, 14.000, 62.824) },
		{ CFrame = CFrame.new(-403.184, 723.740, -432.051) * CFrame.Angles(0, 4.86651, 0), Size = Vector3.new(58.622, 14.000, 59.605) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(-295.11, 602.80, -442.94), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-313.146, 633.740, -502.507) * CFrame.Angles(0, 2.69056, 0), Size = Vector3.new(51.443, 14.000, 28.644) },
		[2] = { CFrame = CFrame.new(-363.990, 664.740, -508.959) * CFrame.Angles(0, 3.46798, 0), Size = Vector3.new(34.912, 14.000, 26.896) },
		[3] = { CFrame = CFrame.new(-405.524, 695.740, -481.023) * CFrame.Angles(0, 4.19011, 0), Size = Vector3.new(39.103, 14.000, 22.034) },
		[4] = { CFrame = CFrame.new(-402.195, 726.740, -434.745) * CFrame.Angles(0, 4.86651, 0), Size = Vector3.new(33.523, 14.000, 33.200) },
	},
}
