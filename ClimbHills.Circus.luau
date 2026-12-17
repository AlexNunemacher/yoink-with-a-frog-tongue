--[[
	ClimbHills.Circus (ReplicatedStorage.ClimbHills.Circus, ModuleScript, shared data)
	The Candy Circus's climb hill (Zone 11), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	2026-12-16: the Candy Mesa. A stepped mesa of pastel candy strata (the Rainbow Mountains of Zhangye / Vinicunca and
	Danxia red-bed cliffs, stylised as candy) with frosting caps that drip over each lip, lollipop trees, gumdrop bushes,
	candy canes and a macaron + giant swirl-pop landmark on the summit. Art: Art/IslandHills/Circus/candy_mesa.py
	(Blender, background) -> asset 91983058222509 (HillMesh, look only). Colliders = invisible wedge prisms on the exact
	ledge outlines (build_candy_mesa_colliders.luau), so the hitbox is the look. Markers below come from the same script.
]]
return {
	Name = "Circus",
	Zone = 11,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone11_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone11_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = "Climb the Candy Mesa!", -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL
	Theme = "striped candy mesa (2026-12-16 Circus Hill: Rainbow Mountains / Danxia cliffs as candy strata)",
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Circus") prints it live)
	Island = {
		Hub = Vector3.new(-57, 675.8, -557), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 675.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone11) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 292, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 80, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 706.7, 737.7, 768.7, 799.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 104, To = 268 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 332, Dist = 66 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 278, Dist = 65 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		{ Start = Vector3.new(-10.293, 676.240, -569.859), Anchor = Vector3.new(-12.606, 709.340, -574.958), Landing = Vector3.new(-17.730, 707.240, -586.251) },
		{ Start = Vector3.new(-31.527, 707.240, -600.237), Anchor = Vector3.new(-36.588, 740.340, -602.633), Landing = Vector3.new(-47.796, 738.240, -607.940) },
		{ Start = Vector3.new(-63.301, 738.240, -606.614), Anchor = Vector3.new(-68.821, 771.340, -605.669), Landing = Vector3.new(-81.043, 769.240, -603.577) },
		{ Start = Vector3.new(-94.625, 769.240, -594.318), Anchor = Vector3.new(-97.734, 802.340, -589.661), Landing = Vector3.new(-104.618, 800.240, -579.347) },
	},
	Tiers = {
		{ CFrame = CFrame.new(-15.112, 710.740, -592.599) * CFrame.Angles(0, 2.33719, 0), Size = Vector3.new(60.79, 14, 62.73) },
		{ CFrame = CFrame.new(-50.594, 741.740, -614.225) * CFrame.Angles(0, 3.04474, 0), Size = Vector3.new(66.40, 14, 57.56) },
		{ CFrame = CFrame.new(-89.514, 772.740, -608.267) * CFrame.Angles(0, -2.57004, 0), Size = Vector3.new(50.49, 14, 51.49) },
		{ CFrame = CFrame.new(-114.620, 803.740, -583.678) * CFrame.Angles(0, -1.97635, 0), Size = Vector3.new(50.72, 14, 46.02) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(-19.81, 682.80, -542.37), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-13.731, 713.740, -598.061) * CFrame.Angles(0, 2.33719, 0), Size = Vector3.new(42, 14, 62) },
		[2] = { CFrame = CFrame.new(-46.528, 744.740, -614.374) * CFrame.Angles(0, 3.04474, 0), Size = Vector3.new(38, 14, 40) },
		[3] = { CFrame = CFrame.new(-89.465, 775.740, -613.113) * CFrame.Angles(0, -2.57004, 0), Size = Vector3.new(34, 14, 34) },
		[4] = { CFrame = CFrame.new(-121.239, 806.740, -591.127) * CFrame.Angles(0, -1.97635, 0), Size = Vector3.new(42, 14, 22) },
	},
}
