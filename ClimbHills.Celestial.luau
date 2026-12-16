--[[
	ClimbHills.Celestial (ReplicatedStorage.ClimbHills.Celestial, ModuleScript, shared data)
	The Celestial Kingdom's climb hill (Zone 15), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Note: the last island: no exit route, so the hill sits straight across from the arrival.
	Island agent: fill Theme, Layout, Grapples, Tiers, SpawnAreas; then in Studio Edit run ServerStorage.ClimbHillTools
	Build / MoveShop / MovePortal / Validate (see its header) and set Enabled = true once Validate ends with OK.
]]
return {
	Name = "Celestial",
	Zone = 15,
	Enabled = false, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone15_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone15_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "", -- the biome hill you researched (island agent); island decor now: CelestialIsland + CelestialDecor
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
		Shop = nil, -- suggested { Compass = 194, Dist = 62 } (now 323); move it with ClimbHillTools.MoveShop
		Portal = nil, -- suggested { Compass = 229, Dist = 72 } (now 4); move it with ClimbHillTools.MovePortal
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
