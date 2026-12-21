--[[
	ClimbHills.Safari (ReplicatedStorage.ClimbHills.Safari, ModuleScript, shared data)
	The Safari's climb hill (Zone 5), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Island agent: fill Theme, Layout, Grapples, Tiers, SpawnAreas; then in Studio Edit run ServerStorage.ClimbHillTools
	Build / MoveShop / MovePortal / Validate (see its header) and set Enabled = true once Validate ends with OK.
]]
return {
	Name = "Safari",
	Zone = 5,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone5_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone5_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "granite kopje / castle koppie (2026-12-16 Safari Hill): jointed granite pillars, crest boulders, a summit tor, aloes, euphorbia, acacia, rock fig",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Safari") prints it live)
	Island = {
		Hub = Vector3.new(175, 195.8, 532), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 195.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone5) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 124, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 272, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 226.7, 257.7, 288.7, 319.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 296, To = 100 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 238, Dist = 70 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 110, Dist = 65 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		{ Start = Vector3.new(109.408, 196.200, 564.458), Anchor = Vector3.new(110.892, 225.700, 569.023), Landing = Vector3.new(114.971, 227.200, 581.577) },
		{ Start = Vector3.new(233.325, 227.200, 544.563), Anchor = Vector3.new(234.809, 256.700, 549.128), Landing = Vector3.new(238.888, 258.200, 561.682) },
		{ Start = Vector3.new(215.444, 258.200, 567.196), Anchor = Vector3.new(210.879, 287.700, 568.679), Landing = Vector3.new(198.325, 289.200, 572.758) },
		{ Start = Vector3.new(172.932, 289.200, 585.215), Anchor = Vector3.new(174.415, 318.700, 589.780), Landing = Vector3.new(178.494, 320.200, 602.334) },
	},
	Tiers = {
		{ CFrame = CFrame.new(191.596, 230.700, 584.408) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(188.000, 14.000, 86.000) },
		{ CFrame = CFrame.new(214.349, 261.700, 586.478) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(144.000, 14.000, 60.000) },
		{ CFrame = CFrame.new(181.062, 292.700, 597.294) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(74.000, 14.000, 60.000) },
		{ CFrame = CFrame.new(194.614, 323.700, 603.405) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(52.000, 14.000, 38.000) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(132.20, 202.80, 556.50), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor; 2026-12-21 moved 28 W / 9 N: the old spot was inside the Tier1 collider)
		[1] = { CFrame = CFrame.new(192.097, 233.700, 560.062) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(40.000, 14.000, 30.000) },
		[2] = { CFrame = CFrame.new(226.713, 264.700, 582.461) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(36.000, 14.000, 24.000) },
		[3] = { CFrame = CFrame.new(162.707, 295.700, 599.052) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(24.000, 14.000, 36.000) },
		[4] = { CFrame = CFrame.new(201.223, 326.700, 607.566) * CFrame.Angles(0, 0.31416, 0), Size = Vector3.new(24.000, 14.000, 36.000) },
	},
}
