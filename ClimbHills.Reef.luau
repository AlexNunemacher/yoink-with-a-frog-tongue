--[[
	ClimbHills.Reef (ReplicatedStorage.ClimbHills.Reef, ModuleScript, shared data)
	The Coral Reef's climb hill (Zone 9), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16: a raised coral-limestone sea stack (research: References/2026-12-16 Reef Hill.md). Art built in Blender
	(Art/IslandHills/Reef/reef_sea_stack.py, asset 99769071199481): pale limestone benches with sand / turf, a black
	waterline band, one continuous sea cliff with a tidal notch on the rim side, scrub, palms, beach grass, tide pools
	and coral heads (one at each grapple lip). Colliders = exact ledge prisms (precise collision, look = hitbox);
	ClimbHillJumpGuard = invisible walls (y 513.7-720.5) along the sea-cliff crest behind ledges 1-3, the summit's sea
	edge and both ends of the cliff. Colliders: ledges 1-3 = convex mesh prism pieces (asset 87411032170941, cut so no
	piece's box covers a grapple pad), ledge 4 = wedge parts.
	Layout: shop compass 63, portal 111, hill 168 -> 332 (the stack's face looks toward compass 70).
]]
return {
	Name = "Reef",
	Zone = 9,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone9_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone9_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "raised coral-limestone sea stack (References/2026-12-16 Reef Hill.md)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Reef") prints it live)
	Island = {
		Hub = Vector3.new(-526, 515.8, -192), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 515.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone9) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 356, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 144, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 546.7, 577.7, 608.7, 639.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 168, To = 332 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 103, Dist = 69 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 342, Dist = 65 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		-- [k] = { Start = pad centre 0.5 over the floor below the cliff, Anchor = the coral lip the tongue latches,
		-- Landing = pad centre 0.5 over ledge k }
		[1] = { Start = Vector3.new(-509.423, 516.24, -258.166), Anchor = Vector3.new(-514.233, 545.74, -259.917), Landing = Vector3.new(-525.398, 547.24, -263.981) },
		[2] = { Start = Vector3.new(-563.504, 547.24, -258.695), Anchor = Vector3.new(-564.789, 576.74, -253.41), Landing = Vector3.new(-567.781, 578.24, -241.096) },
		[3] = { Start = Vector3.new(-554.29, 578.24, -213.838), Anchor = Vector3.new(-555.94, 607.74, -209.305), Landing = Vector3.new(-560.447, 609.24, -196.924) },
		[4] = { Start = Vector3.new(-599.064, 609.24, -196.081), Anchor = Vector3.new(-598.772, 638.74, -190.185), Landing = Vector3.new(-598.045, 640.24, -175.491) },
	},
	Tiers = {
		-- [k] = { CFrame = ledge k floor + 4, turned with the stack, Size = width, 14, depth }
		[1] = { CFrame = CFrame.new(-573.899, 550.74, -208.205) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(76, 14, 170) },
		[2] = { CFrame = CFrame.new(-581.946, 581.74, -192.675) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(68.5, 14, 129.309) },
		[3] = { CFrame = CFrame.new(-590.334, 612.74, -176.21) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(61, 14, 86.039) },
		[4] = { CFrame = CFrame.new(-595.405, 643.74, -163.721) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(48.559, 14, 50.069) },
	},
	SpawnAreas = {
		-- [0..4] = { CFrame, Size }: [0] the hill foot on the island floor (2 critters), [1..4] ledges + summit (3 each)
		[0] = { CFrame = CFrame.new(-500.18, 522.80, -217.26), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-532.066, 553.74, -251.509) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(36, 14, 27) },
		[2] = { CFrame = CFrame.new(-566.161, 584.74, -230.929) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(42, 14, 36) },
		[3] = { CFrame = CFrame.new(-567.882, 615.74, -191.117) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(48, 14, 30) },
		[4] = { CFrame = CFrame.new(-579.935, 646.74, -166.77) * CFrame.Angles(0, 2.79253, 0), Size = Vector3.new(24, 14, 24) }, -- the summit
	},
}
