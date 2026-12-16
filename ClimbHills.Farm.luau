--[[
	ClimbHills.Farm (ReplicatedStorage.ClimbHills.Farm, ModuleScript, shared data)
	The Farm's climb hill (Zone 3), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Note: the Farm is reached up the wooden Farm stairs from the Garden (arrival = the stairs top, west side); it has no island shop.
	Island agent: fill Theme, Layout, Grapples, Tiers, SpawnAreas; then in Studio Edit run ServerStorage.ClimbHillTools
	Build / MoveShop / MovePortal / Validate (see its header) and set Enabled = true once Validate ends with OK.
]]
return {
	Name = "Farm",
	Zone = 3,
	Enabled = false, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone3_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone3_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "", -- the biome hill you researched (island agent); island decor now: FarmDecor (big farm: barn, silos, windmill, fields)
	Odds = nil, -- nil = the Garden's ledge odds shifted by the island curve (ClimbConfig.OddsRow); set only to override
	TopOdds = nil,

	-- the island (2026-12-16 survey of MovementConfig + the map; ClimbHillTools.Survey("Farm") prints it live)
	Island = {
		Hub = Vector3.new(407, 35.8, 50), -- the island's middle; compass degrees below are round it (0 = +Z, 90 = +X)
		Floor = 36.0, -- top of the island floor
		RimR = 89, -- rim walls (Map.IslandWalls.Zone3) stand ~89-95 studs out and reach y 3500
		ArrivalCompass = 274, -- where you arrive (the islet route's last landing, ~100 studs out)
		ExitCompass = 4, -- the route to the next island (its grapple 1 Start, 80 studs out)
		LedgeFloors = { 67.0, 98.0, 129.0, 160.0 }, -- floor + 31 per ledge, like the Garden
	},
	-- where things go (compass degrees round the hub; Dist = studs out from the hub)
	Layout = {
		HillSector = { From = 49, To = 229 }, -- clockwise From -> To: the hill's half of the island
		Shop = nil, -- (no island shop on the Farm)
		Portal = nil, -- suggested { Compass = 344, Dist = 72 } (now 251); move it with ClimbHillTools.MovePortal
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
