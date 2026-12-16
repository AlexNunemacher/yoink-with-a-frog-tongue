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
	Enabled = false, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone6_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone6_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "", -- the biome hill you researched (island agent); island decor now: ArcticDecor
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
		Shop = nil, -- suggested { Compass = 156, Dist = 62 } (now 258); move it with ClimbHillTools.MoveShop
		Portal = nil, -- suggested { Compass = 202, Dist = 72 } (now 299); move it with ClimbHillTools.MovePortal
	},
	-- markers (ClimbHillTools.Build writes them into Art; positions are part centres, like the Garden's)
	Grapples = {
		-- [k] = { Start = Vector3 (pad centre, 0.5 over the floor below the cliff), Anchor = Vector3 (the 2-stud lip /
		-- branch the tongue latches), Landing = Vector3 (pad centre, 0.5 over ledge k) }, k = 1..4
	},
	Tiers = {
		-- [k] = { CFrame = CFrame (ledge k floor + 4, turned with the ledge), Size = Vector3.new(width, 14, depth) }
	},
	SpawnAreas = {
		-- [0..4] = { CFrame, Size }: [0] the hill foot on the island floor (2 critters), [1..4] ledges + summit (3 each)
	},
}
