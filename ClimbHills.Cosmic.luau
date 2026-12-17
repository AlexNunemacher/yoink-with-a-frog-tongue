--[[
	ClimbHills.Cosmic (ReplicatedStorage.ClimbHills.Cosmic, ModuleScript, shared data)
	The Cosmic Nebula's climb hill (Zone 14), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16: the crystal asteroid crag (Art/IslandHills/Cosmic/cosmic_hill.py, mesh asset 129931962475160): a dark,
	layered rubble-pile mesa stepping up in 31-stud terraces clockwise round the hub (compass 8 -> 172), each level
	wrapping the higher ones as a 6.5-stud bench, a jagged crest along the rim rising to a peak behind the summit,
	amethyst geode clusters glowing at every grapple lip and a crystal spire on the summit.
	Solids: ClimbHill.Colliders (WedgePart prisms of each ledge outline) + Zone14_Placeholder.ClimbHillJumpGuard.
]]
return {
	Name = "Cosmic",
	Zone = 14,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone14_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone14_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "Crystal asteroid crag: dark layered rubble-pile mesa (Bennu / Ryugu regolith, boulders) in 31-stud terraces, amethyst geode clusters + a crystal spire summit",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Cosmic") prints it live)
	Island = {
		Hub = Vector3.new(560, 915.8, 3), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 915.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone14) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 196, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 344, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 946.7, 977.7, 1008.7, 1039.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 8, To = 172 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 237, Dist = 69 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 187, Dist = 62 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		{ Start = Vector3.new(558.224, 916.24, 29.882), Anchor = Vector3.new(563.373, 946.24, 29.158), Landing = Vector3.new(574.261, 947.24, 36.212) },
		{ Start = Vector3.new(582.06, 947.24, 28.69), Anchor = Vector3.new(585.403, 977.24, 24.707), Landing = Vector3.new(598.213, 978.24, 22.663) },
		{ Start = Vector3.new(599.838, 978.24, 8.5), Anchor = Vector3.new(599.838, 1008.24, 3.3), Landing = Vector3.new(608.338, 1009.24, -6.5) },
		{ Start = Vector3.new(599.059, 1009.24, -22.595), Anchor = Vector3.new(595.717, 1039.24, -26.578), Landing = Vector3.new(589.533, 1040.24, -37.837) },
	},
	Tiers = {
		{ CFrame = CFrame.new(592.143, 950.74, 31.601) * CFrame.Angles(0, math.rad(12), 0), Size = Vector3.new(65.018, 14, 118.47) },
		{ CFrame = CFrame.new(600.794, 981.74, 17.019) * CFrame.Angles(0, math.rad(159), 0), Size = Vector3.new(101.583, 14, 64.88) },
		{ CFrame = CFrame.new(610.12, 1012.74, -16.506) * CFrame.Angles(0, math.rad(18), 0), Size = Vector3.new(80.392, 14, 64.85) },
		{ CFrame = CFrame.new(591.417, 1043.74, -53.678) * CFrame.Angles(0, math.rad(61), 0), Size = Vector3.new(58.195, 14, 67.943) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(536.61, 922.80, 35.71), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(591.27, 953.74, 59.413) * CFrame.Angles(0, math.rad(29), 0), Size = Vector3.new(30, 14, 24) },
		[2] = { CFrame = CFrame.new(621.507, 984.74, 26.983) * CFrame.Angles(0, math.rad(70), 0), Size = Vector3.new(27, 14, 18) },
		[3] = { CFrame = CFrame.new(625.095, 1015.74, -19.895) * CFrame.Angles(0, math.rad(110), 0), Size = Vector3.new(31.5, 14, 12) },
		[4] = { CFrame = CFrame.new(593.088, 1046.74, -56.693) * CFrame.Angles(0, math.rad(151), 0), Size = Vector3.new(36, 14, 13.5) },
	},
}
