--[[
	ClimbHills.Arctic (ReplicatedStorage.ClimbHills.Arctic, ModuleScript, shared data)
	The Arctic's climb hill (Zone 6), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Island agent: fill Theme, Layout, Grapples, Tiers, SpawnAreas; then in Studio Edit run ServerStorage.ClimbHillTools
	Build / MoveShop / MovePortal / Validate (see its header) and set Enabled = true once Validate ends with OK.
]]
return {
	Name = "Arctic",
	Zone = 6,
	Enabled = true, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone6_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone6_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "Glaciated peak: snow benches with blue hanging-ice lips over dark rock strata, a granite nunatak spire (Ulvetanna-like), snow-laden pines low down, cairn + red flag on top", -- vault References/2026-12-16 Arctic Hill.md; island decor: ArcticDecor
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Arctic") prints it live)
	Island = {
		Hub = Vector3.new(-134, 275.8, 544), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 275.7, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone6) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 92, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 234, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 306.7, 337.7, 368.7, 399.7 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 258, To = 68 }, -- clockwise From -> To: the hill's half of the island
		Shop = { Compass = 128, Dist = 69 }, -- 2026-12-16 ground floor: right as you arrive (ClimbHillTools.LayoutGround)
		Portal = { Compass = 83, Dist = 62 }, -- 2026-12-16 ground floor: left as you arrive (ClimbHillTools.LayoutGround)
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	-- from Art/IslandHills/Arctic/arctic_hill_parts.json (arctic_hill.py): grapples wind clockwise up the spiral of ledges
	Grapples = {
		{ Start = Vector3.new(-184.239, 276.240, 528.211), Anchor = Vector3.new(-185.257, 305.740, 533.004), Landing = Vector3.new(-186.345, 307.240, 544.752) },
		{ Start = Vector3.new(-186.859, 307.240, 563.743), Anchor = Vector3.new(-184.711, 336.740, 568.147), Landing = Vector3.new(-178.318, 338.240, 578.333) },
		{ Start = Vector3.new(-166.700, 338.240, 599.075), Anchor = Vector3.new(-162.296, 367.740, 601.223), Landing = Vector3.new(-151.199, 369.240, 605.387) },
		{ Start = Vector3.new(-124.410, 369.240, 619.227), Anchor = Vector3.new(-119.617, 398.740, 618.208), Landing = Vector3.new(-107.063, 400.240, 614.573) },
	},
	Tiers = {
		{ CFrame = CFrame.new(-141.023, 310.740, 571.452) * CFrame.Angles(0, 2.93215, 0), Size = Vector3.new(187.225, 14.000, 59.605) },
		{ CFrame = CFrame.new(-135.595, 341.740, 582.946) * CFrame.Angles(0, 0.27925, 0), Size = Vector3.new(162.153, 14.000, 65.906) },
		{ CFrame = CFrame.new(-117.577, 372.740, 602.290) * CFrame.Angles(0, 1.85005, 0), Size = Vector3.new(66.521, 14.000, 126.791) },
		{ CFrame = CFrame.new(-98.794, 403.740, 602.388) * CFrame.Angles(0, 0.19199, 0), Size = Vector3.new(47.278, 14.000, 60.047) },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(-163.53, 282.80, 515.01), Size = Vector3.new(14, 14, 14) }, -- the hill foot (2026-12-16 ground floor)
		[1] = { CFrame = CFrame.new(-207.446, 313.740, 555.219) * CFrame.Angles(0, -1.41372, 0), Size = Vector3.new(26.000, 14.000, 18.000) },
		[2] = { CFrame = CFrame.new(-187.588, 344.740, 595.048) * CFrame.Angles(0, -0.80285, 0), Size = Vector3.new(26.000, 14.000, 18.000) },
		[3] = { CFrame = CFrame.new(-142.492, 375.740, 595.003) * CFrame.Angles(0, -0.15708, 0), Size = Vector3.new(16.000, 14.000, 14.000) },
		[4] = { CFrame = CFrame.new(-107.572, 406.740, 596.212) * CFrame.Angles(0, 0.47124, 0), Size = Vector3.new(16.000, 14.000, 14.000) },
	},
}
