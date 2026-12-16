--[[
	ClimbHills.Garden (ReplicatedStorage.ClimbHills.Garden, ModuleScript, shared data)
	The Garden's climb hill (Zone 2): the first one, the model every island copies. 4 grapples, 4 ledges (the 4th is the
	summit), 3 critters per ledge. Brief + schema: vault Systems/Island Climb Hills.md.
	Markers = "map": the Garden's markers were placed by hand in the map (Workspace.Map.Zone2_Garden.ClimbHill), so
	ClimbHillTools.Build never rewrites them. The Grapples / Tiers / SpawnAreas below are a 2026-12-16 copy of them
	(ClimbHillTools.Export("Garden")) for the record and for the island agents to copy sizes from.
]]
return {
	Name = "Garden",
	Zone = 2,
	Enabled = true,
	Markers = "map",
	Art = { "Map", "Zone2_Garden", "ClimbHill" },
	JumpGuard = { "Map", "Zone2_Garden", "ClimbHillJumpGuard" },
	FootLabel = nil, -- ClimbConfig.FOOT_LABEL
	Theme = "alpine mountain (2026-12-16 Alpine Mountain Style)",
	Odds = nil, -- the Garden IS the base: ClimbConfig.Odds / TopOdds exactly
	TopOdds = nil,
	Layout = {}, -- the Garden's shop / portal / paths stay where they are
	-- (Tiers: the Garden's ledges are Models of Top slabs, so these are their bounding boxes, FromModel = true; a new
	-- hill uses one exact Zone box per ledge instead, centre = ledge floor + 4, 14 tall)
	Grapples = {
		{ Start = Vector3.new(-171.173, 24.500, 235.331), Anchor = Vector3.new(-174.823, 53.700, 232.697), Landing = Vector3.new(-184.621, 55.500, 224.936) },
		{ Start = Vector3.new(-209.437, 55.500, 202.032), Anchor = Vector3.new(-214.396, 92.000, 199.771), Landing = Vector3.new(-217.081, 86.500, 186.204) },
		{ Start = Vector3.new(-241.338, 86.500, 162.594), Anchor = Vector3.new(-243.867, 115.700, 158.871), Landing = Vector3.new(-250.420, 117.500, 148.226) },
		{ Start = Vector3.new(-265.906, 117.500, 118.216), Anchor = Vector3.new(-269.792, 154.000, 114.396), Landing = Vector3.new(-267.675, 148.500, 100.728) },
	},
	Tiers = {
		{ CFrame = CFrame.new(-244.144, 53.750, 130.111) * CFrame.Angles(0, -0.79274, 0), Size = Vector3.new(247.359, 2.500, 135.554), FromModel = true },
		{ CFrame = CFrame.new(-257.234, 84.750, 120.352) * CFrame.Angles(0, -1.04720, 0), Size = Vector3.new(187.516, 2.500, 88.540), FromModel = true },
		{ CFrame = CFrame.new(-270.127, 115.750, 100.353) * CFrame.Angles(0, -1.01229, 0), Size = Vector3.new(120.083, 2.500, 75.853), FromModel = true },
		{ CFrame = CFrame.new(-276.276, 146.750, 82.528) * CFrame.Angles(0, -1.18682, 0), Size = Vector3.new(57.952, 2.500, 42.340), FromModel = true },
	},
	SpawnAreas = {
		[0] = { CFrame = CFrame.new(-154.992, 31.000, 245.107) * CFrame.Angles(0, -0.56386, 0), Size = Vector3.new(43.290, 14.000, 50.000) },
		[1] = { CFrame = CFrame.new(-199.192, 62.000, 212.141) * CFrame.Angles(0, -0.75393, 0), Size = Vector3.new(37.350, 14.000, 74.000) },
		[2] = { CFrame = CFrame.new(-233.800, 93.000, 174.925) * CFrame.Angles(0, -0.92846, 0), Size = Vector3.new(38.960, 14.000, 54.090) },
		[3] = { CFrame = CFrame.new(-258.780, 124.000, 130.737) * CFrame.Angles(0, -1.10299, 0), Size = Vector3.new(39.800, 14.000, 38.490) },
		[4] = { CFrame = CFrame.new(-279.575, 155.000, 84.425) * CFrame.Angles(0, -1.27753, 0), Size = Vector3.new(41.300, 14.000, 22.400) },
	},
}
