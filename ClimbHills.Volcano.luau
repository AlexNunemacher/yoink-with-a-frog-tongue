--[[
	ClimbHills.Volcano (ReplicatedStorage.ClimbHills.Volcano, ModuleScript, shared data)
	The Magma Forge's climb hill (Zone 12), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md. Art: Art/IslandHills/Volcano (volcano_hill.py builds
	the look, the collider data and these markers; research: References/2026-12-16 Volcano Hill).
	2026-12-16 (island agent): a terraced volcanic cone in the island's back half. Four stacked lava-flow benches wind up
	round a summit crater: G1 from the ground (NE front) -> bench 1, G2 -> bench 2 (SW front), G3 -> bench 3 (SW back),
	G4 -> the summit (NE back) in front of the crater rim. Cliffs are 31 studs, layered flows (colonnade, entablature, red
	clinker tops); the collision is exact (wedge prisms over the same outlines, Colliders.Tier1..4 / Talus / CraterWall).
]]
return {
	Name = "Volcano",
	Zone = 12,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone12_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone12_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "terraced volcanic cone: layered basalt lava-flow cliffs (columns, red clinker tops), ash / scoria / cooled-crust benches, talus aprons, summit crater rim, glowing fissures, ohia trees, amau ferns, obsidian, sulfur vents",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Volcano") prints it live)
	Island = {
		Hub = Vector3.new(247, 755.8, -502), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 755.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone12) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 260, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 48, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 786.7, 817.7, 848.7, 879.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 72, To = 236 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 300, Dist = 68 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 246, Dist = 65 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		{ Start = Vector3.new(274.547, 756.240, -499.018), Anchor = Vector3.new(277.065, 788.740, -504.465), Landing = Vector3.new(282.100, 787.240, -515.357) },
		{ Start = Vector3.new(270.238, 787.240, -522.403), Anchor = Vector3.new(264.845, 819.740, -525.033), Landing = Vector3.new(254.059, 818.240, -530.293) },
		{ Start = Vector3.new(240.478, 818.240, -548.498), Anchor = Vector3.new(243.275, 850.740, -553.806), Landing = Vector3.new(248.869, 849.240, -564.422) },
		{ Start = Vector3.new(260.941, 849.240, -558.090), Anchor = Vector3.new(266.334, 881.740, -555.460), Landing = Vector3.new(277.119, 880.240, -550.199) },
	},
	Tiers = {
		[1] = { CFrame = CFrame.new(303.010, 790.740, -509.756) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(84, 14, 36) },
		[2] = { CFrame = CFrame.new(223.478, 821.740, -547.434) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(96, 14, 36) },
		[3] = { CFrame = CFrame.new(234.766, 852.740, -581.982) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(84, 14, 48) },
		[4] = { CFrame = CFrame.new(310.286, 883.740, -542.923) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(94, 14, 52) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(269.71, 762.80, -469.56), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(310.223, 793.740, -504.013) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(40, 14, 16) },
		[2] = { CFrame = CFrame.new(207.760, 824.740, -553.988) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(44, 14, 16) },
		[3] = { CFrame = CFrame.new(237.484, 855.740, -578.431) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(40, 14, 30) },
		[4] = { CFrame = CFrame.new(304.960, 886.740, -538.846) * CFrame.Angles(0, -0.45379, 0), Size = Vector3.new(44, 14, 16) },
	},
}
