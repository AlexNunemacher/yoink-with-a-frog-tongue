--[[
	ClimbHills.Celestial (ReplicatedStorage.ClimbHills.Celestial, ModuleScript, shared data)
	The Celestial Kingdom's climb hill (Zone 15), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Note: the last island: no exit route, so the hill sits straight across from the arrival.
	2026-12-16: a white-marble Dolomite massif at dawn (research: References/2026-12-16 Celestial Hill.md). Art built in
	Blender (Art/IslandHills/Celestial/celestial_hill.py, asset 91301171278717): sheer pale marble walls with wavy plan
	lines, vertical fluting and horizontal bedding (white / pearl / cream, blush and honey higher up = the dawn alpenglow,
	thin gold veins), a scree apron at the foot, meadow ledges with white blossom trees, marble boulders and cloud puffs,
	a faceted peak crown wrapping the summit, a gold-domed shrine on top; gilded pads and anchor posts at every grapple.
	Colliders = the ledge prisms cut into ~10-stud cells (precise collision, look = hitbox where a frog can touch it);
	ClimbHillJumpGuard = invisible walls round the hill side of the rim (floor - 2 .. floor + 230).
	Layout: shop compass 194, portal 229, hill 254 -> 74; ground spawn boxes in the east of the ground half.
]]
return {
	Name = "Celestial",
	Zone = 15,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone15_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone15_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "white-marble Dolomite massif at dawn (References/2026-12-16 Celestial Hill.md)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Celestial") prints it live)
	Island = {
		Hub = Vector3.new(473, 995.8, 300), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 995.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone15) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 164, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = nil, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 1026.7, 1057.7, 1088.7, 1119.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 254, To = 74 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 83, Dist = 68 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 119, Dist = 74 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		-- [k] = { Start = pad centre 0.5 over the floor below the cliff, Anchor = the gilded post at the lip the tongue
		-- latches, Landing = pad centre 0.5 over ledge k }
		[1] = { Start = Vector3.new(403.665, 996.24, 287.79), Anchor = Vector3.new(402.149, 1027.74, 293.077), Landing = Vector3.new(398.704, 1027.24, 305.093) },
		[2] = { Start = Vector3.new(457.601, 1027.24, 318.042), Anchor = Vector3.new(462.888, 1058.74, 319.558), Landing = Vector3.new(474.904, 1058.24, 323.004) },
		[3] = { Start = Vector3.new(478.924, 1058.24, 337.337), Anchor = Vector3.new(477.408, 1089.74, 342.624), Landing = Vector3.new(473.962, 1089.24, 354.64) },
		[4] = { Start = Vector3.new(458.106, 1089.24, 363.96), Anchor = Vector3.new(452.819, 1120.74, 362.444), Landing = Vector3.new(440.803, 1120.24, 358.999) },
	},
	Tiers = {
		-- [k] = { CFrame = ledge k floor + 4, turned with the massif, Size = width, 14, depth }
		[1] = { CFrame = CFrame.new(421.248, 1030.74, 313.228) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(87.401, 14, 29.931) },
		[2] = { CFrame = CFrame.new(505.884, 1061.74, 337.277) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(95.348, 14, 29.485) },
		[3] = { CFrame = CFrame.new(492.183, 1092.74, 371.495) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(87.432, 14, 53.9) },
		[4] = { CFrame = CFrame.new(431.571, 1123.74, 346.75) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(50.847, 14, 35.112) },
	},
	SpawnAreas = {
		-- [0..4] = { CFrame, Size }: [0] the hill foot on the island floor (2 critters), [1..4] ledges + summit (3 each)
		[0] = { CFrame = CFrame.new(471.64, 1002.80, 290.25), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(425.698, 1033.74, 312.535) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(40, 14, 17) },
		[2] = { CFrame = CFrame.new(510.427, 1064.74, 336.311) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(48, 14, 16) },
		[3] = { CFrame = CFrame.new(495.422, 1095.74, 370.499) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(42, 14, 28) },
		[4] = { CFrame = CFrame.new(433.912, 1126.74, 341.938) * CFrame.Angles(0, -0.27925, 0), Size = Vector3.new(26, 14, 9) }, -- the summit
	},
}
