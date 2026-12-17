--[[
	ClimbHills.Haunted (ReplicatedStorage.ClimbHills.Haunted, ModuleScript, shared data)
	The Haunted Hollow's climb hill (Zone 8), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16: built as a Dartmoor-style granite tor (vault References/2026-12-16 Haunted Hill.md): four stacked,
	jointed granite blocks spiral clockwise up the west half of the island (G1 by the portal at compass ~195, the summit
	at the north end with a pillow-stack tor on it). Art: Art/IslandHills/Haunted (tor_layout.py is the one source of
	every outline, pad and box below). The collision is exact: each level is its outline extruded 31 studs, built from
	10-stud grid Parts + WedgeParts on the edges (Colliders.TierK.LedgeFloor); the rock skin sits up to ~1 stud outside it.
]]
return {
	Name = "Haunted",
	Zone = 8,
	Enabled = true, -- 2026-12-16: built + validated (the game skips a hill while false)
	Art = { "Map", "Future", "Zone8_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone8_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "misty granite tor (Dartmoor): stacked jointed granite pillows, heather moor ledges, wind-bent dead hawthorns, clitter boulders, a pillow-stack tor + logan stone on the summit",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Haunted") prints it live)
	Island = {
		Hub = Vector3.new(-548, 435.8, 117), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 435.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone8) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 28, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 176, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 466.7, 497.7, 528.7, 559.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 200, To = 4 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 136, Dist = 70 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 17, Dist = 63 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	-- G1 face compass 199 (r 46), G2 242 (r 44), G3 285 (r 48), G4 326 (r 52): Start 6 studs out, Landing 12 in
	Grapples = {
		{ Start = Vector3.new(-556.892, 436.200, 71.528), Anchor = Vector3.new(-562.108, 466.300, 72.915), Landing = Vector3.new(-573.387, 467.200, 78.440) },
		{ Start = Vector3.new(-583.381, 467.200, 90.854), Anchor = Vector3.new(-586.264, 497.300, 95.415), Landing = Vector3.new(-590.678, 498.200, 107.171) },
		{ Start = Vector3.new(-595.252, 498.200, 123.146), Anchor = Vector3.new(-594.216, 528.300, 128.443), Landing = Vector3.new(-589.550, 529.200, 140.108) },
		{ Start = Vector3.new(-581.548, 529.200, 156.076), Anchor = Vector3.new(-577.274, 559.300, 159.372), Landing = Vector3.new(-566.147, 560.200, 165.218) },
	},
	-- each Zone box covers the whole level outline (ledge k's floor + its strips round the higher blocks)
	Tiers = {
		{ CFrame = CFrame.new(-591.207, 470.700, 125.677) * CFrame.Angles(0, 4.91747, 0), Size = Vector3.new(171.466, 14.000, 85.053) },
		{ CFrame = CFrame.new(-590.142, 501.700, 144.403) * CFrame.Angles(0, 5.29271, 0), Size = Vector3.new(150.356, 14.000, 72.457) },
		{ CFrame = CFrame.new(-581.044, 532.700, 163.754) * CFrame.Angles(0, 5.66796, 0), Size = Vector3.new(109.247, 14.000, 58.435) },
		{ CFrame = CFrame.new(-564.049, 563.700, 178.908) * CFrame.Angles(0, 6.02575, 0), Size = Vector3.new(56.731, 14.000, 45.103) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(-497.53, 442.80, 167.18), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-582.967, 473.700, 68.059) * CFrame.Angles(0, 3.76991, 0), Size = Vector3.new(40.000, 14.000, 28.000) },
		[2] = { CFrame = CFrame.new(-602.578, 504.700, 112.945) * CFrame.Angles(0, 4.64589, 0), Size = Vector3.new(26.000, 14.000, 46.000) },
		[3] = { CFrame = CFrame.new(-596.547, 535.700, 151.442) * CFrame.Angles(0, 5.33198, 0), Size = Vector3.new(32.000, 14.000, 28.000) },
		[4] = { CFrame = CFrame.new(-564.790, 566.700, 176.198) * CFrame.Angles(0, 6.00393, 0), Size = Vector3.new(30.000, 14.000, 30.000) },
	},
}
