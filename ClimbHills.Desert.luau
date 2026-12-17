--[[
	ClimbHills.Desert (ReplicatedStorage.ClimbHills.Desert, ModuleScript, shared data)
	The Sunscorch Desert's climb hill (Zone 7), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16: a stepped red-sandstone mesa (Monument Valley research: vault References/2026-12-16 Desert Hill).
	Built by Art/IslandHills/Desert/desert_hill.py (Blender), placed by place_desert_in_studio.luau, guard walls by
	place_desert_guards.luau. The 4 ledges are curved terraces that step back to the island rim (each 12+ studs deep);
	the climb zig-zags: grapple 1 and 3 at the left (compass ~234) end, 2 and 4 at the right end.
]]
return {
	Name = "Desert",
	Zone = 7,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone7_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone7_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "sandstone mesa (2026-12-16 Desert Hill: Monument Valley strata, talus skirts, desert varnish, Totem spire)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Desert") prints it live)
	Island = {
		Hub = Vector3.new(-402, 355.8, 389), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 355.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone7) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 60, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 208, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 386.7, 417.7, 448.7, 479.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 232, To = 36 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 161, Dist = 63 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 46, Dist = 65 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		-- [k] = { Start = pad centre 0.5 over the floor below the cliff (6.5 out from the cliff), Anchor = the caprock lip
		-- the tongue latches (0.6 out, 0.6 over ledge k), Landing = pad centre 0.5 over ledge k (10 back from the lip) }
		[1] = { Start = Vector3.new(-443.776, 356.240, 356.742), Anchor = Vector3.new(-447.822, 387.300, 361.036), Landing = Vector3.new(-455.092, 387.200, 368.750) },
		[2] = { Start = Vector3.new(-382.543, 387.200, 440.748), Anchor = Vector3.new(-387.181, 418.300, 444.396), Landing = Vector3.new(-395.512, 418.200, 450.949) },
		[3] = { Start = Vector3.new(-463.439, 418.200, 380.300), Anchor = Vector3.new(-466.988, 449.300, 385.013), Landing = Vector3.new(-473.364, 449.200, 393.481) },
		[4] = { Start = Vector3.new(-416.637, 449.200, 449.076), Anchor = Vector3.new(-421.443, 480.300, 452.499), Landing = Vector3.new(-430.077, 480.200, 458.648) },
	},
	Tiers = {
		-- [k] = { CFrame = ledge k floor + 4, turned with the mesa (local X along the terraces), Size = width, 14, depth }
		[1] = { CFrame = CFrame.new(-437.614, 390.700, 423.506) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 81.094) },
		[2] = { CFrame = CFrame.new(-441.591, 421.700, 427.346) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 70.037) },
		[3] = { CFrame = CFrame.new(-446.602, 452.700, 432.185) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 56.105) },
		[4] = { CFrame = CFrame.new(-453.811, 483.700, 439.147) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 36.059) },
	},
	SpawnAreas = {
		-- [0..4] = { CFrame, Size }: [0] the hill foot on the island floor (2 critters), [1..4] ledges + summit (3 each)
		[0] = { CFrame = CFrame.new(-414.48, 362.80, 350.62), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-418.920, 393.700, 404.063) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(70, 14, 18) },
		[2] = { CFrame = CFrame.new(-425.877, 424.700, 417.732) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(68, 14, 17) },
		[3] = { CFrame = CFrame.new(-447.782, 455.700, 416.643) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(48, 14, 17) },
		[4] = { CFrame = CFrame.new(-450.719, 486.700, 443.112) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(38, 14, 16) }, -- the summit
	},
}
