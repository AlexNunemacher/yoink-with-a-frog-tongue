--[[
	ClimbHills.Desert (ReplicatedStorage.ClimbHills.Desert, ModuleScript, shared data)
	The Sunscorch Desert's climb hill (Zone 7), the same climb as the Garden: 4 grapples, 4 ledges (the 4th is the summit),
	3 critters per ledge. Brief: vault Systems/Island Climb Hills.md.
	Island agent: fill Theme, Layout, Grapples, Tiers, SpawnAreas; then in Studio Edit run ServerStorage.ClimbHillTools
	Build / MoveShop / MovePortal / Validate (see its header) and set Enabled = true once Validate ends with OK.
]]
return {
	Name = "Desert",
	Zone = 7,
	Enabled = false, -- the game skips this hill until true
	Art = { "Map", "Future", "Zone7_Placeholder", "ClimbHill" }, -- HillMesh (look) + Colliders (invisible solids) + markers
	JumpGuard = { "Map", "Future", "Zone7_Placeholder", "ClimbHillJumpGuard" }, -- invisible anti-jump walls, BESIDE Art
	FootLabel = nil, -- the sign at the hill foot; nil = ClimbConfig.FOOT_LABEL ("What's up there? Grapple up!")
	Theme = "", -- the biome hill you researched (island agent); island decor now: DesertIsland + DesertDecor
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
		Shop = nil, -- suggested { Compass = 127, Dist = 62 } (now 220); move it with ClimbHillTools.MoveShop
		Portal = nil, -- suggested { Compass = 175, Dist = 72 } (now 260); move it with ClimbHillTools.MovePortal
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
