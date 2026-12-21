--[[
	ClimbHills.Desert (ReplicatedStorage.ClimbHills.Desert, ModuleScript, shared data)
	The Sunscorch Desert's climb hill (Zone 7), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16: a stepped red-sandstone mesa (Monument Valley research: vault References/2026-12-16 Desert Hill).
	Built by Art/IslandHills/Desert/desert_hill.py (Blender), placed by place_desert_in_studio.luau, guard walls by
	place_desert_guards.luau. The 4 ledges are curved terraces that step back to the island rim;
	the climb zig-zags: grapple 1 and 3 at the left (compass ~234) end, 2 and 4 at the right end.
	2026-12-21 v2 ledges (owner: "have a couple things spawn on the ledges, widen the ledges slightly"): ledges 1-3 are
	~22 / 19 / 20 studs deep in the middle (were 12 / 13 / 20), the bottom tier steps ~12 studs toward the hub, tiers 2-3
	are calm (no promontories) over the spawn stretch, the spawn boxes sit on the strip YoinkService can use. Model asset
	110668588777587 (was 119355926518445). Art/IslandHills/Desert/README.md.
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
		[1] = { Start = Vector3.new(-437.859, 356.240, 348.959), Anchor = Vector3.new(-440.806, 387.300, 354.070), Landing = Vector3.new(-446.102, 387.200, 363.252) },
		[2] = { Start = Vector3.new(-378.461, 387.200, 436.297), Anchor = Vector3.new(-382.885, 418.300, 440.201), Landing = Vector3.new(-390.833, 418.200, 447.214) },
		[3] = { Start = Vector3.new(-461.277, 418.200, 378.984), Anchor = Vector3.new(-465.218, 449.300, 383.375), Landing = Vector3.new(-472.298, 449.200, 391.264) },
		[4] = { Start = Vector3.new(-420.260, 449.200, 446.362), Anchor = Vector3.new(-424.805, 480.300, 450.124), Landing = Vector3.new(-432.970, 480.200, 456.884) },
	},
	Tiers = {
		-- [k] = { CFrame = ledge k floor + 4, turned with the mesa (local X along the terraces), Size = width, 14, depth }
		[1] = { CFrame = CFrame.new(-433.088, 390.700, 419.135) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 93.678) },
		[2] = { CFrame = CFrame.new(-440.891, 421.700, 426.671) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 71.982) },
		[3] = { CFrame = CFrame.new(-447.228, 452.700, 432.790) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 54.364) },
		[4] = { CFrame = CFrame.new(-454.521, 483.700, 439.832) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(179, 14, 34.088) },
	},
	SpawnAreas = {
		-- [0..4] = { CFrame, Size }: [0] the hill foot on the island floor (2 critters), [1..4] ledges + summit (3 each)
		[0] = { CFrame = CFrame.new(-414.48, 362.80, 350.62), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-414.939, 393.700, 398.829) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(72, 14, 13) },
		[2] = { CFrame = CFrame.new(-426.547, 424.700, 415.599) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(68, 14, 11) },
		[3] = { CFrame = CFrame.new(-453.773, 455.700, 415.477) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(42, 14, 9) },
		[4] = { CFrame = CFrame.new(-457.380, 486.700, 439.813) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(28, 14, 6) }, -- the summit (a thin strip: lip guard in front, rim walls behind)
	},
}
