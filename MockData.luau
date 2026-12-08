--[[
	MockData (ReplicatedStorage, ModuleScript)
	Fake player values so the Phase 1 UI can be tested before gameplay exists.
	Phase 2: replace with the real PlayerData replica (same field names, so UIController keeps working).
]]
return {
	Tongue = 1284,
	Coins = 12450,
	CoinsPerSecond = 35,
	Strength = 2,
	Objective = { Text = "YOINK A BUG!", Done = 0, Goal = 1 },

	StarterPackEnds = 71 * 3600 + 59 * 60 + 12, -- seconds left on the 72h offer
	EventIn = 4 * 60 + 12, -- Fly Storm countdown
	DailyIn = 14 * 3600 + 22 * 60 + 5,

	Carried = {
		{ Name = "Duckling", Mutation = "GOLDEN", Size = "LARGE", Rate = 6 },
		{ Name = "Fly", Rate = 1 },
		{ Name = "Ladybug", Rate = 2 },
	},

	Settings = {
		Musique = true,
		Sons = true,
		ModeRaid = false,
		GraphismesBas = false,
		PasserCommuns = false,
		AutresLangues = true,
		PasserTuto = false,
	},

	Codes = {
		RIBBIT = "500 coins",
		YOINK = "1 Lucky Yoink",
	},
}
