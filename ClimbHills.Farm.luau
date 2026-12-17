--[[
	ClimbHills.Farm (ReplicatedStorage.ClimbHills.Farm, ModuleScript, shared data)
	The Farm's climb hill (Zone 3), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Note: the Farm is reached up the wooden Farm stairs from the Garden (arrival = the stairs top, west side); it has no island shop.
	Look: a Yorkshire Dales stepped limestone hill (References/2026-12-16 Farm Hill.md). Built by
	Art/IslandHills/Farm/farm_hill.py (HillMesh) + build_farm_colliders.luau (Colliders, ClimbHillJumpGuard).
	The hill climbs clockwise round the east/south half: ledge 1 (compass 54-98), ledge 2 (98-141), ledge 3 (141-183),
	summit (183-226). Each column also steps down toward the farm in 9-stud scenery shelves, walled off from the ledges.
]]
return {
	Name = "Farm",
	Zone = 3,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone3_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone3_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "Yorkshire Dales stepped limestone hill: bedded scars, pasture terraces, dry-stone walls (References/2026-12-16 Farm Hill.md)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Farm") prints it live)
	Island = {
		Hub = Vector3.new(407, 35.8, 50), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 35.8, -- top of the island floor (FarmFloor)
		RimR = 89, -- rim walls (Map.IslandWalls.Zone3) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 274, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 4, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 66.8, 97.8, 128.8, 159.8 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 49, To = 229 }, -- clockwise From -> To: the hill's half of the island
		Shop = nil, -- (no island shop on the Farm)
		Portal = { Compass = 241, Dist = 75 }, -- hard left as you arrive (2026-12-16 ground floor; ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		-- [k] = { Start = pad centre 0.5 over the floor below the scar, Anchor = the iron ring on the tether post at the
		-- lip, Landing = pad centre 0.5 over ledge k }
		[1] = { Start = Vector3.new(438.87, 36.3, 80.717), Anchor = Vector3.new(441.809, 69.3, 76.672), Landing = Vector3.new(449.45, 67.3, 66.154) },
		[2] = { Start = Vector3.new(447.246, 67.3, 50.375), Anchor = Vector3.new(446.55, 100.3, 45.423), Landing = Vector3.new(444.741, 98.3, 32.55) },
		[3] = { Start = Vector3.new(442.929, 98.3, 14.919), Anchor = Vector3.new(439.043, 131.3, 11.772), Landing = Vector3.new(428.94, 129.3, 3.591) },
		[4] = { Start = Vector3.new(409.756, 129.3, -8.235), Anchor = Vector3.new(404.763, 162.3, -7.973), Landing = Vector3.new(391.781, 160.3, -7.292) },
	},
	Tiers = {
		-- [k] = { CFrame = ledge k floor + 4, turned to the ledge's middle compass, Size = width, 14, depth (whole wedge) }
		[1] = { CFrame = CFrame.new(457.211, 70.8, 62.569) * CFrame.Angles(0, 1.32645, 0), Size = Vector3.new(70.928, 14, 82.092) },
		[2] = { CFrame = CFrame.new(455.319, 101.8, 22.549) * CFrame.Angles(0, 2.08567, 0), Size = Vector3.new(69.436, 14, 74.507) },
		[3] = { CFrame = CFrame.new(425.206, 132.8, -6.649) * CFrame.Angles(0, 2.82743, 0), Size = Vector3.new(67.94, 14, 66.872) },
		[4] = { CFrame = CFrame.new(380.557, 163.8, -7.585) * CFrame.Angles(0, 3.5692, 0), Size = Vector3.new(69.436, 14, 59.435) },
	},
	SpawnAreas = {
		-- [0..4] = { CFrame, Size }: [0] the hill foot on the island floor (2 critters), [1..4] ledges + summit (3 each)
		[0] = { CFrame = CFrame.new(417.56, 42.8, 86.35) * CFrame.Angles(0, 1.50098, 0), Size = Vector3.new(14, 14, 14) }, -- the hill foot (island floor; 2026-12-16 clear of the six ground areas)
		[1] = { CFrame = CFrame.new(464.29, 73.8, 64.334) * CFrame.Angles(0, 1.32645, 0), Size = Vector3.new(31.322, 14, 38.5) },
		[2] = { CFrame = CFrame.new(460.98, 104.8, 19.347) * CFrame.Angles(0, 2.08567, 0), Size = Vector3.new(35.24, 14, 32.5) },
		[3] = { CFrame = CFrame.new(425.109, 135.8, -6.350) * CFrame.Angles(0, 2.82743, 0), Size = Vector3.new(29.709, 14, 38.500) }, -- r 40-78.5: clear of the G3 Landing / G4 Start circles
		[4] = { CFrame = CFrame.new(377.979, 166.8, -13.242) * CFrame.Angles(0, 3.5692, 0), Size = Vector3.new(46.269, 14, 19) }, -- the summit
	},
}
