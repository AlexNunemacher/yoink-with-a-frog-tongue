--[[
	ClimbHills.Jungle (ReplicatedStorage.ClimbHills.Jungle, ModuleScript, shared data)
	The Jungle's climb hill (Zone 4), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16 karst tower hill (vault References/2026-12-16 Jungle Hill.md): 4 side-by-side limestone towers, each 31
	studs higher, spiralling clockwise round the back half of the island from the portal side (compass 331) to 151,
	plus a crown pinnacle (top y 292) behind the summit with a waterfall into a summit pool. Look = HillMesh
	(Roblox asset 80259586226355, Blender script Art/IslandHills/Jungle/jungle_hill.py); collision = exact wedge-filled
	tower outlines in ClimbHill.Colliders (build_colliders.luau); markers from jungle_plan.py / ground_pack.py.
]]
return {
	Name = "Jungle",
	Zone = 4,
	Enabled = true,
	Art = { "Map", "Future", "Zone4_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone4_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "karst towers: Guilin / Ha Long limestone towers with tepui jungle tops (2026-12-16 Jungle Hill)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Jungle") prints it live)
	Island = {
		Hub = Vector3.new(430, 115.8, 358), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 115.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone4) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 184, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 298, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 146.7, 177.7, 208.7, 239.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 331, To = 151 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 225, Dist = 68 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 163, Dist = 73 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		{ Start = Vector3.new(388.755, 116.240, 418.133), Anchor = Vector3.new(393.251, 145.540, 420.083), Landing = Vector3.new(405.269, 147.240, 425.296) },
		{ Start = Vector3.new(437.382, 147.240, 398.105), Anchor = Vector3.new(442.036, 176.540, 396.570), Landing = Vector3.new(454.477, 178.240, 392.469) },
		{ Start = Vector3.new(494.273, 178.240, 393.115), Anchor = Vector3.new(495.817, 207.540, 388.464), Landing = Vector3.new(499.945, 209.240, 376.032) },
		{ Start = Vector3.new(474.049, 209.240, 349.975), Anchor = Vector3.new(472.439, 238.540, 345.347), Landing = Vector3.new(468.133, 240.240, 332.975) },
	},
	Tiers = {
		{ CFrame = CFrame.new(425.141, 150.740, 409.895) * CFrame.Angles(0, -0.06981, 0), Size = Vector3.new(76.729, 14.000, 75.124) },
		{ CFrame = CFrame.new(466.219, 181.740, 396.135) * CFrame.Angles(0, 0.76794, 0), Size = Vector3.new(73.708, 14.000, 74.553) },
		{ CFrame = CFrame.new(485.821, 212.740, 358.851) * CFrame.Angles(0, 1.55334, 0), Size = Vector3.new(67.408, 14.000, 67.893) },
		{ CFrame = CFrame.new(474.107, 243.740, 320.745) * CFrame.Angles(0, 2.28638, 0), Size = Vector3.new(61.756, 14.000, 63.504) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(391.65, 122.80, 368.70), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(427.370, 153.740, 418.300) * CFrame.Angles(0, 0.39270, 0), Size = Vector3.new(38.000, 14.000, 50.000) },
		[2] = { CFrame = CFrame.new(469.370, 184.740, 403.300) * CFrame.Angles(0, 0.39270, 0), Size = Vector3.new(32.000, 14.000, 50.000) },
		[3] = { CFrame = CFrame.new(493.370, 215.740, 355.300) * CFrame.Angles(0, 1.57080, 0), Size = Vector3.new(32.000, 14.000, 42.000) },
		[4] = { CFrame = CFrame.new(481.370, 246.740, 325.300) * CFrame.Angles(0, 1.96350, 0), Size = Vector3.new(38.000, 14.000, 42.000) },
	},
}
