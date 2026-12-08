--[[
	CritterModels (ServerScriptService.Services.CritterModels, ModuleScript)
	Builds the placeholder block model for a critter. Used for wild critters (YoinkService) and the
	ones swimming in your pond (PondService). Phase 12 swaps these builders for real Blender models.

	CritterModels.Build(kind, cf, opts?) -> Model (PrimaryPart = "Body", all parts anchored, no collision)
	  cf            = the point 0.95 studs above the ground where the critter stands, facing -Z
	  opts.glow     = true : a soft light (wild critters, so they're easy to spot)
	  opts.scale    = number: size (Small/Large/Huge catches)
	  opts.mutation = "Golden" / "Rainbow" : recolors the critter and adds sparkles
]]
local CritterModels = {}

-- every mutation's color (50 of them, YoinkConfig.Mutations)
local MUTATION_COLORS = {}
for _, mu in require(game:GetService("ReplicatedStorage"):WaitForChild("YoinkConfig")).Mutations do
	MUTATION_COLORS[mu.Name] = Color3.fromHex(mu.Color)
end

local BLOCK, BALL, WEDGE, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Wedge, Enum.PartType.Cylinder
local BLACK = Color3.fromRGB(25, 25, 30)
local WHITE = Color3.fromRGB(245, 245, 245)
local PINK = Color3.fromRGB(255, 160, 190)
local ORANGE = Color3.fromRGB(255, 140, 30)

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end

-- a builder gets: add(name, shape, size, color, x, y, z, rot?) where y = height above the ground
local builders = {}

builders.Duckling = function(add, main)
	main = main or rgb(255, 214, 60)
	local body = add("Body", BLOCK, Vector3.new(2.2, 1.8, 2.6), main, 0, 0.95, 0)
	add("Head", BLOCK, Vector3.new(1.6, 1.5, 1.5), main, 0, 2.35, -1)
	add("Beak", BLOCK, Vector3.new(0.9, 0.35, 0.6), ORANGE, 0, 2.15, -2)
	add("Eye", BLOCK, Vector3.new(0.25, 0.35, 0.1), BLACK, -0.45, 2.55, -1.78)
	add("Eye", BLOCK, Vector3.new(0.25, 0.35, 0.1), BLACK, 0.45, 2.55, -1.78)
	add("Tail", WEDGE, Vector3.new(1.2, 0.8, 0.8), main, 0, 1.55, 1.6, CFrame.Angles(0, math.pi, 0))
	return body
end

builders.Snail = function(add, main)
	local body = add("Body", BLOCK, Vector3.new(1, 0.6, 2.6), rgb(230, 205, 150), 0, 0.3, 0)
	add("Shell", BALL, Vector3.new(1.9, 1.9, 1.9), main or rgb(170, 95, 45), 0, 1.2, 0.35)
	add("Swirl", BALL, Vector3.new(0.9, 0.9, 0.9), rgb(220, 150, 80), 0.55, 1.35, 0.35)
	add("Stalk", BLOCK, Vector3.new(0.15, 0.8, 0.15), rgb(230, 205, 150), -0.25, 0.9, -1.1)
	add("Stalk", BLOCK, Vector3.new(0.15, 0.8, 0.15), rgb(230, 205, 150), 0.25, 0.9, -1.1)
	add("Eye", BALL, Vector3.new(0.3, 0.3, 0.3), BLACK, -0.25, 1.35, -1.1)
	add("Eye", BALL, Vector3.new(0.3, 0.3, 0.3), BLACK, 0.25, 1.35, -1.1)
	return body
end

builders.Turtle = function(add, main)
	main = main or rgb(70, 160, 70)
	local body = add("Body", BLOCK, Vector3.new(2.4, 0.9, 2.8), main, 0, 0.75, 0)
	add("ShellTop", BLOCK, Vector3.new(1.8, 0.6, 2.1), rgb(50, 120, 55), 0, 1.45, 0)
	add("Head", BLOCK, Vector3.new(0.9, 0.8, 0.9), rgb(150, 205, 110), 0, 0.85, -1.8)
	add("Eye", BLOCK, Vector3.new(0.18, 0.25, 0.1), BLACK, -0.25, 1.0, -2.26)
	add("Eye", BLOCK, Vector3.new(0.18, 0.25, 0.1), BLACK, 0.25, 1.0, -2.26)
	for _, p in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		add("Leg", BLOCK, Vector3.new(0.6, 0.5, 0.6), rgb(150, 205, 110), p[1] * 1.1, 0.25, p[2] * 1.1)
	end
	return body
end

builders.Newt = function(add, main)
	main = main or rgb(255, 120, 40)
	local body = add("Body", BLOCK, Vector3.new(0.9, 0.6, 2.4), main, 0, 0.45, 0)
	add("Head", BLOCK, Vector3.new(1, 0.55, 0.9), main, 0, 0.5, -1.55)
	add("Tail", WEDGE, Vector3.new(0.5, 0.5, 1.6), main, 0, 0.4, 2, CFrame.Angles(0, math.pi, 0))
	add("Eye", BALL, Vector3.new(0.28, 0.28, 0.28), BLACK, -0.35, 0.8, -1.7)
	add("Eye", BALL, Vector3.new(0.28, 0.28, 0.28), BLACK, 0.35, 0.8, -1.7)
	for _, p in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		add("Leg", BLOCK, Vector3.new(0.5, 0.3, 0.3), rgb(255, 170, 90), p[1] * 0.65, 0.15, p[2] * 0.8)
	end
	add("Spot", BLOCK, Vector3.new(0.4, 0.05, 0.4), BLACK, 0, 0.78, 0.3)
	return body
end

builders.Crayfish = function(add, main)
	main = main or rgb(220, 60, 45)
	local body = add("Body", BLOCK, Vector3.new(1.2, 0.7, 1.8), main, 0, 0.5, 0)
	add("Tail", BLOCK, Vector3.new(1, 0.5, 1.2), main, 0, 0.4, 1.4)
	add("Fan", WEDGE, Vector3.new(1.4, 0.3, 0.6), main, 0, 0.3, 2.2, CFrame.Angles(0, math.pi, 0))
	add("Claw", BLOCK, Vector3.new(0.6, 0.45, 1.1), main, -0.9, 0.55, -1.4, CFrame.Angles(0, math.rad(-20), 0))
	add("Claw", BLOCK, Vector3.new(0.6, 0.45, 1.1), main, 0.9, 0.55, -1.4, CFrame.Angles(0, math.rad(20), 0))
	add("Antenna", BLOCK, Vector3.new(0.08, 0.08, 1.4), rgb(255, 120, 100), -0.3, 0.9, -1.5, CFrame.Angles(math.rad(-20), math.rad(-15), 0))
	add("Antenna", BLOCK, Vector3.new(0.08, 0.08, 1.4), rgb(255, 120, 100), 0.3, 0.9, -1.5, CFrame.Angles(math.rad(-20), math.rad(15), 0))
	add("Eye", BALL, Vector3.new(0.25, 0.25, 0.25), BLACK, -0.3, 0.95, -0.85)
	add("Eye", BALL, Vector3.new(0.25, 0.25, 0.25), BLACK, 0.3, 0.95, -0.85)
	return body
end

builders.Koi = function(add, main)
	local body = add("Body", BLOCK, Vector3.new(1.1, 1.2, 2.6), main or WHITE, 0, 0.9, 0)
	add("Spot", BLOCK, Vector3.new(1.15, 0.6, 0.9), ORANGE, 0, 1.2, -0.5)
	add("Spot", BLOCK, Vector3.new(1.15, 0.5, 0.6), ORANGE, 0, 0.8, 0.7)
	add("Tail", WEDGE, Vector3.new(0.2, 1.4, 1), ORANGE, 0, 0.9, 1.75, CFrame.Angles(0, math.pi, 0))
	add("Fin", WEDGE, Vector3.new(0.15, 0.6, 0.9), ORANGE, 0, 1.75, 0.1, CFrame.Angles(0, math.pi, 0))
	add("Eye", BALL, Vector3.new(0.25, 0.25, 0.25), BLACK, -0.55, 1.1, -1)
	add("Eye", BALL, Vector3.new(0.25, 0.25, 0.25), BLACK, 0.55, 1.1, -1)
	return body
end

builders.Swan = function(add, main)
	main = main or WHITE
	local body = add("Body", BLOCK, Vector3.new(2.4, 1.6, 3), main, 0, 0.9, 0)
	add("Wing", BLOCK, Vector3.new(0.3, 1, 2.2), main, -1.3, 1.3, 0.2, CFrame.Angles(math.rad(-15), 0, 0))
	add("Wing", BLOCK, Vector3.new(0.3, 1, 2.2), main, 1.3, 1.3, 0.2, CFrame.Angles(math.rad(-15), 0, 0))
	add("Neck", BLOCK, Vector3.new(0.5, 2.4, 0.5), main, 0, 2.6, -1.2)
	add("Head", BLOCK, Vector3.new(0.8, 0.7, 1), main, 0, 3.9, -1.4)
	add("Beak", BLOCK, Vector3.new(0.4, 0.3, 0.7), ORANGE, 0, 3.8, -2.15)
	add("Eye", BLOCK, Vector3.new(0.1, 0.2, 0.2), BLACK, -0.41, 4.0, -1.6)
	add("Eye", BLOCK, Vector3.new(0.1, 0.2, 0.2), BLACK, 0.41, 4.0, -1.6)
	add("Crown", BLOCK, Vector3.new(0.5, 0.25, 0.5), rgb(255, 215, 80), 0, 4.35, -1.4)
	return body
end

builders.Bunny = function(add, main)
	main = main or WHITE
	local body = add("Body", BLOCK, Vector3.new(1.6, 1.4, 2), main, 0, 0.75, 0.2)
	add("Head", BLOCK, Vector3.new(1.3, 1.2, 1.2), main, 0, 1.7, -0.8)
	add("Ear", BLOCK, Vector3.new(0.35, 1.3, 0.2), main, -0.35, 2.9, -0.8)
	add("Ear", BLOCK, Vector3.new(0.35, 1.3, 0.2), main, 0.35, 2.9, -0.8)
	add("EarIn", BLOCK, Vector3.new(0.18, 1, 0.05), PINK, -0.35, 2.9, -0.92)
	add("EarIn", BLOCK, Vector3.new(0.18, 1, 0.05), PINK, 0.35, 2.9, -0.92)
	add("Nose", BLOCK, Vector3.new(0.25, 0.2, 0.1), PINK, 0, 1.6, -1.42)
	add("Eye", BLOCK, Vector3.new(0.18, 0.28, 0.1), BLACK, -0.32, 1.9, -1.41)
	add("Eye", BLOCK, Vector3.new(0.18, 0.28, 0.1), BLACK, 0.32, 1.9, -1.41)
	add("Tail", BALL, Vector3.new(0.7, 0.7, 0.7), WHITE, 0, 0.9, 1.3)
	return body
end

builders.Caterpillar = function(add, main)
	main = main or rgb(120, 210, 60)
	local body
	for i = 0, 4 do
		local s = add(if i == 2 then "Body" else "Segment", BALL, Vector3.new(0.9, 0.9, 0.9),
			if i % 2 == 0 then main else rgb(90, 180, 50), 0, 0.45, 1.4 - i * 0.65)
		if i == 2 then body = s end
	end
	add("Head", BALL, Vector3.new(1.1, 1.1, 1.1), rgb(240, 200, 60), 0, 0.75, -1.8)
	add("Eye", BALL, Vector3.new(0.25, 0.25, 0.25), BLACK, -0.25, 0.9, -2.3)
	add("Eye", BALL, Vector3.new(0.25, 0.25, 0.25), BLACK, 0.25, 0.9, -2.3)
	add("Antenna", BLOCK, Vector3.new(0.08, 0.6, 0.08), BLACK, -0.25, 1.5, -1.8)
	add("Antenna", BLOCK, Vector3.new(0.08, 0.6, 0.08), BLACK, 0.25, 1.5, -1.8)
	return body
end

builders.Hedgehog = function(add, main)
	main = main or rgb(110, 75, 50)
	local body = add("Body", BALL, Vector3.new(2, 1.6, 2.2), main, 0, 0.85, 0)
	add("Face", BLOCK, Vector3.new(1, 0.8, 0.7), rgb(225, 190, 140), 0, 0.7, -1.05)
	add("Nose", BALL, Vector3.new(0.3, 0.3, 0.3), BLACK, 0, 0.7, -1.45)
	add("Eye", BLOCK, Vector3.new(0.15, 0.2, 0.08), BLACK, -0.28, 0.95, -1.4)
	add("Eye", BLOCK, Vector3.new(0.15, 0.2, 0.08), BLACK, 0.28, 0.95, -1.4)
	for i = -1, 1 do
		for j = 0, 2 do
			add("Spike", WEDGE, Vector3.new(0.3, 0.6, 0.5), rgb(70, 45, 30), i * 0.55, 1.6, -0.3 + j * 0.55, CFrame.Angles(math.rad(-25), math.pi, 0))
		end
	end
	return body
end

builders.Mouse = function(add, main)
	main = main or rgb(170, 170, 180)
	local body = add("Body", BLOCK, Vector3.new(1.2, 1, 1.8), main, 0, 0.55, 0)
	add("Head", BLOCK, Vector3.new(1, 0.9, 1), main, 0, 0.8, -1.2)
	add("Ear", BALL, Vector3.new(0.7, 0.7, 0.2), PINK, -0.45, 1.45, -1.15)
	add("Ear", BALL, Vector3.new(0.7, 0.7, 0.2), PINK, 0.45, 1.45, -1.15)
	add("Nose", BALL, Vector3.new(0.25, 0.25, 0.25), PINK, 0, 0.75, -1.75)
	add("Eye", BLOCK, Vector3.new(0.15, 0.2, 0.08), BLACK, -0.25, 1.0, -1.71)
	add("Eye", BLOCK, Vector3.new(0.15, 0.2, 0.08), BLACK, 0.25, 1.0, -1.71)
	add("Tail", BLOCK, Vector3.new(0.12, 0.12, 1.8), PINK, 0, 0.4, 1.7, CFrame.Angles(math.rad(10), 0, 0))
	return body
end

builders.Squirrel = function(add, main)
	main = main or rgb(200, 110, 50)
	local body = add("Body", BLOCK, Vector3.new(1.2, 1.5, 1.3), main, 0, 0.8, 0)
	add("Belly", BLOCK, Vector3.new(0.8, 1, 0.1), rgb(245, 215, 170), 0, 0.8, -0.66)
	add("Head", BLOCK, Vector3.new(1, 0.9, 0.9), main, 0, 1.95, -0.3)
	add("Ear", WEDGE, Vector3.new(0.25, 0.45, 0.3), main, -0.3, 2.6, -0.3)
	add("Ear", WEDGE, Vector3.new(0.25, 0.45, 0.3), main, 0.3, 2.6, -0.3)
	add("Eye", BLOCK, Vector3.new(0.15, 0.22, 0.08), BLACK, -0.25, 2.05, -0.76)
	add("Eye", BLOCK, Vector3.new(0.15, 0.22, 0.08), BLACK, 0.25, 2.05, -0.76)
	add("Tail", BLOCK, Vector3.new(0.9, 2.2, 0.8), rgb(225, 140, 70), 0, 1.6, 1.1, CFrame.Angles(math.rad(15), 0, 0))
	add("TailTip", BLOCK, Vector3.new(0.9, 0.7, 0.9), rgb(225, 140, 70), 0, 2.75, 0.7)
	return body
end

builders.Hummingbird = function(add, main)
	main = main or rgb(40, 200, 140)
	local body = add("Body", BLOCK, Vector3.new(0.8, 0.8, 1.4), main, 0, 1.6, 0)
	add("Throat", BLOCK, Vector3.new(0.6, 0.4, 0.3), rgb(230, 40, 90), 0, 1.45, -0.6)
	add("Head", BLOCK, Vector3.new(0.6, 0.6, 0.6), main, 0, 2.05, -0.55)
	add("Beak", BLOCK, Vector3.new(0.1, 0.1, 1), BLACK, 0, 2.0, -1.35)
	add("Wing", BLOCK, Vector3.new(1.2, 0.08, 0.6), rgb(200, 240, 230), -0.9, 1.9, 0, CFrame.Angles(0, 0, math.rad(25)))
	add("Wing", BLOCK, Vector3.new(1.2, 0.08, 0.6), rgb(200, 240, 230), 0.9, 1.9, 0, CFrame.Angles(0, 0, math.rad(-25)))
	add("Tail", WEDGE, Vector3.new(0.5, 0.15, 0.7), main, 0, 1.45, 0.95, CFrame.Angles(0, math.pi, 0))
	add("Eye", BLOCK, Vector3.new(0.1, 0.15, 0.1), BLACK, -0.31, 2.1, -0.65)
	add("Eye", BLOCK, Vector3.new(0.1, 0.15, 0.1), BLACK, 0.31, 2.1, -0.65)
	add("Perch", BLOCK, Vector3.new(0.12, 1.1, 0.12), rgb(120, 80, 50), 0, 0.6, 0)
	return body
end

builders.Peacock = function(add, main)
	main = main or rgb(40, 90, 210)
	local body = add("Body", BLOCK, Vector3.new(1.5, 1.6, 2), main, 0, 1.1, 0)
	add("Neck", BLOCK, Vector3.new(0.5, 1.5, 0.5), main, 0, 2.4, -0.8)
	add("Head", BLOCK, Vector3.new(0.6, 0.6, 0.8), main, 0, 3.2, -0.95)
	add("Beak", BLOCK, Vector3.new(0.2, 0.2, 0.4), rgb(230, 200, 150), 0, 3.15, -1.5)
	add("Crest", BLOCK, Vector3.new(0.1, 0.5, 0.4), rgb(80, 200, 220), 0, 3.7, -0.9)
	add("Fan", BLOCK, Vector3.new(4.4, 3.4, 0.3), rgb(30, 160, 120), 0, 2.6, 1.2, CFrame.Angles(math.rad(-15), 0, 0))
	for _, p in { { -1.5, 3.4 }, { 0, 3.8 }, { 1.5, 3.4 }, { -0.8, 2.4 }, { 0.8, 2.4 } } do
		add("EyeSpot", BALL, Vector3.new(0.6, 0.6, 0.2), rgb(40, 60, 200), p[1], p[2], 1.05)
	end
	add("Eye", BLOCK, Vector3.new(0.1, 0.15, 0.1), BLACK, -0.31, 3.3, -1.1)
	add("Eye", BLOCK, Vector3.new(0.1, 0.15, 0.1), BLACK, 0.31, 3.3, -1.1)
	add("Leg", BLOCK, Vector3.new(0.2, 0.5, 0.2), rgb(230, 200, 150), -0.4, 0.25, 0)
	add("Leg", BLOCK, Vector3.new(0.2, 0.5, 0.2), rgb(230, 200, 150), 0.4, 0.25, 0)
	return body
end

---------------------------------------------------------------- decor, items, blooms (Phase 6)
-- same add(...) helper; y = height above the point the model stands on
local decorBuilders = {}
decorBuilders.LilyLamp = function(add, tint)
	local body = add("Body", CYL, Vector3.new(0.4, 0.5, 0.5), rgb(60, 140, 60), 0, 0.2, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Pole", BLOCK, Vector3.new(0.25, 2.6, 0.25), rgb(60, 140, 60), 0, 1.5, 0)
	add("Lamp", BALL, Vector3.new(1.3, 1.5, 1.3), tint or rgb(255, 120, 150), 0, 3.3, 0)
	add("Leaf", BLOCK, Vector3.new(1.4, 0.15, 0.9), rgb(90, 190, 80), 0, 2.6, 0, CFrame.Angles(0, 0, math.rad(15)))
	return body
end
decorBuilders.GardenGnome = function(add, tint)
	local body = add("Body", BLOCK, Vector3.new(1.2, 1.4, 1), tint or rgb(50, 110, 220), 0, 0.7, 0)
	add("Face", BLOCK, Vector3.new(0.9, 0.8, 0.8), rgb(255, 210, 170), 0, 1.75, 0)
	add("Beard", WEDGE, Vector3.new(1, 0.9, 0.5), WHITE, 0, 1.25, -0.45, CFrame.Angles(0, math.pi, math.pi))
	add("Hat", WEDGE, Vector3.new(1, 1.4, 1), rgb(220, 40, 50), 0, 2.85, 0)
	add("Nose", BALL, Vector3.new(0.35, 0.35, 0.35), rgb(255, 170, 150), 0, 1.75, -0.45)
	return body
end
decorBuilders.MushroomRing = function(add, tint)
	local body = add("Body", CYL, Vector3.new(0.15, 3, 3), rgb(100, 170, 70), 0, 0.07, 0, CFrame.Angles(0, 0, math.rad(90)))
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local x, z = math.cos(a) * 1.2, math.sin(a) * 1.2
		add("Stem", BLOCK, Vector3.new(0.3, 0.6, 0.3), rgb(240, 230, 210), x, 0.4, z)
		add("Cap", BALL, Vector3.new(0.8, 0.4, 0.8), tint or rgb(230, 60, 60), x, 0.8, z)
	end
	return body
end
decorBuilders.FrogFountain = function(add, tint)
	local stone = tint or rgb(170, 175, 190)
	local body = add("Body", CYL, Vector3.new(0.6, 2.8, 2.8), stone, 0, 0.3, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Water", CYL, Vector3.new(0.1, 2.4, 2.4), rgb(90, 190, 255), 0, 0.62, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Pillar", BLOCK, Vector3.new(0.5, 1.2, 0.5), stone, 0, 1.2, 0)
	add("Frog", BLOCK, Vector3.new(0.9, 0.6, 0.9), rgb(90, 200, 90), 0, 2.1, 0)
	add("Eye", BALL, Vector3.new(0.3, 0.3, 0.3), WHITE, -0.25, 2.45, -0.3)
	add("Eye", BALL, Vector3.new(0.3, 0.3, 0.3), WHITE, 0.25, 2.45, -0.3)
	add("Spout", BLOCK, Vector3.new(0.15, 0.15, 0.6), rgb(120, 210, 255), 0, 2.1, -0.7, CFrame.Angles(math.rad(-30), 0, 0), 0.3)
	return body
end
decorBuilders.ToadStatue = function(add, tint)
	local gold = tint or rgb(255, 200, 50)
	local body = add("Body", BLOCK, Vector3.new(1.6, 0.5, 1.6), rgb(150, 150, 160), 0, 0.25, 0)
	add("Toad", BLOCK, Vector3.new(1.4, 1.1, 1.3), gold, 0, 1.05, 0)
	add("Head", BLOCK, Vector3.new(1.2, 0.7, 0.9), gold, 0, 1.9, -0.2)
	add("Eye", BALL, Vector3.new(0.4, 0.4, 0.4), gold, -0.35, 2.3, -0.35)
	add("Eye", BALL, Vector3.new(0.4, 0.4, 0.4), gold, 0.35, 2.3, -0.35)
	add("Crown", BLOCK, Vector3.new(0.7, 0.3, 0.5), rgb(255, 120, 200), 0, 2.45, -0.1)
	return body
end

-- Phase 10 decor
decorBuilders.TulipPatch = function(add, tint)
	local body = add("Body", CYL, Vector3.new(0.2, 2.4, 2.4), rgb(110, 75, 50), 0, 0.1, 0, CFrame.Angles(0, 0, math.rad(90)))
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		local x, z = math.cos(a) * 0.7, math.sin(a) * 0.7
		add("Stem", BLOCK, Vector3.new(0.12, 1, 0.12), rgb(70, 170, 60), x, 0.6, z)
		add("Bud", BALL, Vector3.new(0.45, 0.6, 0.45), tint or ({ rgb(255, 80, 120), rgb(255, 200, 60), rgb(200, 110, 255) })[i % 3 + 1], x, 1.2, z)
	end
	return body
end
decorBuilders.Sunflower = function(add, tint)
	local body = add("Body", BLOCK, Vector3.new(0.3, 3.4, 0.3), rgb(70, 160, 60), 0, 1.7, 0)
	add("Leaf", BLOCK, Vector3.new(1, 0.1, 0.5), rgb(80, 180, 70), 0.45, 1.4, 0, CFrame.Angles(0, 0, math.rad(-20)))
	add("Petals", CYL, Vector3.new(0.15, 2.2, 2.2), tint or rgb(255, 210, 40), 0, 3.6, -0.1, CFrame.Angles(0, math.rad(90), 0))
	add("Face", CYL, Vector3.new(0.2, 1.1, 1.1), rgb(110, 70, 30), 0, 3.6, -0.2, CFrame.Angles(0, math.rad(90), 0))
	return body
end
decorBuilders.FireflyJar = function(add, tint)
	local body = add("Body", CYL, Vector3.new(1.4, 1.1, 1.1), rgb(200, 240, 255), 0, 0.7, 0, CFrame.Angles(0, 0, math.rad(90)), 0.5)
	add("Lid", CYL, Vector3.new(0.2, 1.15, 1.15), rgb(150, 110, 60), 0, 1.5, 0, CFrame.Angles(0, 0, math.rad(90)))
	for _, p in { { -0.2, 0.5, 0.1 }, { 0.2, 0.9, -0.1 }, { 0, 0.7, 0.2 } } do
		local f = add("Firefly", BALL, Vector3.new(0.25, 0.25, 0.25), tint or rgb(255, 250, 120), p[1], p[2], p[3])
		f.Material = Enum.Material.Neon
	end
	return body
end
decorBuilders.BirdBath = function(add, tint)
	local stone = tint or rgb(200, 200, 210)
	local body = add("Body", BLOCK, Vector3.new(1.2, 0.3, 1.2), stone, 0, 0.15, 0)
	add("Pillar", CYL, Vector3.new(1.6, 0.5, 0.5), stone, 0, 1, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Bowl", CYL, Vector3.new(0.4, 2.2, 2.2), stone, 0, 1.9, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Water", CYL, Vector3.new(0.1, 1.9, 1.9), rgb(90, 190, 255), 0, 2.12, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Bird", BALL, Vector3.new(0.5, 0.45, 0.6), rgb(90, 160, 255), 0.6, 2.4, 0)
	return body
end
decorBuilders.LotusLantern = function(add, tint)
	local body = add("Body", CYL, Vector3.new(0.15, 2.2, 2.2), rgb(80, 180, 90), 0, 0.08, 0, CFrame.Angles(0, 0, math.rad(90)))
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		add("Petal", BALL, Vector3.new(0.9, 0.35, 0.45), tint or rgb(255, 150, 200), math.cos(a) * 0.5, 0.4, math.sin(a) * 0.5, CFrame.Angles(0, -a, math.rad(30)))
	end
	local glow = add("Glow", BALL, Vector3.new(0.6, 0.6, 0.6), rgb(255, 240, 150), 0, 0.55, 0)
	glow.Material = Enum.Material.Neon
	return body
end
decorBuilders.RoseArch = function(add, tint)
	local wood = rgb(120, 85, 55)
	local body = add("Body", BLOCK, Vector3.new(0.3, 3.4, 0.3), wood, -1.4, 1.7, 0)
	add("Post", BLOCK, Vector3.new(0.3, 3.4, 0.3), wood, 1.4, 1.7, 0)
	add("Top", BLOCK, Vector3.new(3.2, 0.3, 0.4), wood, 0, 3.5, 0)
	for _, x in { -1.4, -0.7, 0, 0.7, 1.4 } do
		add("Rose", BALL, Vector3.new(0.45, 0.45, 0.45), tint or rgb(230, 40, 70), x, 3.75, 0)
	end
	add("Rose", BALL, Vector3.new(0.4, 0.4, 0.4), tint or rgb(230, 40, 70), -1.4, 2.4, -0.2)
	add("Rose", BALL, Vector3.new(0.4, 0.4, 0.4), tint or rgb(230, 40, 70), 1.4, 1.6, -0.2)
	return body
end
decorBuilders.CrystalLily = function(add, tint)
	local body = add("Body", CYL, Vector3.new(0.2, 1.8, 1.8), rgb(80, 180, 90), 0, 0.1, 0, CFrame.Angles(0, 0, math.rad(90)))
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local p = add("Petal", BLOCK, Vector3.new(0.35, 1.6, 0.35), tint or rgb(170, 230, 255), math.cos(a) * 0.35, 0.9, math.sin(a) * 0.35,
			CFrame.Angles(math.sin(a) * 0.5, 0, -math.cos(a) * 0.5))
		p.Material = Enum.Material.Glass
		p.Transparency = 0.15
	end
	local core = add("Core", BALL, Vector3.new(0.5, 0.5, 0.5), rgb(255, 255, 255), 0, 0.7, 0)
	core.Material = Enum.Material.Neon
	return body
end

local itemBuilders = {}
itemBuilders.LuckyClover = function(add)
	local body = add("Body", BLOCK, Vector3.new(0.15, 0.8, 0.15), rgb(60, 150, 60), 0, 0, 0)
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2
		add("Leaf", BALL, Vector3.new(0.7, 0.15, 0.7), rgb(80, 220, 90), math.cos(a) * 0.35, 0.45, math.sin(a) * 0.35)
	end
	return body
end
itemBuilders.SpeedyFly = function(add)
	local body = add("Body", BALL, Vector3.new(0.8, 0.8, 1), rgb(255, 230, 60), 0, 0, 0)
	add("Stripe", BLOCK, Vector3.new(0.85, 0.85, 0.15), BLACK, 0, 0, 0.15)
	add("Wing", BLOCK, Vector3.new(0.9, 0.06, 0.5), WHITE, -0.6, 0.35, 0, CFrame.Angles(0, 0, math.rad(25)), 0.3)
	add("Wing", BLOCK, Vector3.new(0.9, 0.06, 0.5), WHITE, 0.6, 0.35, 0, CFrame.Angles(0, 0, math.rad(-25)), 0.3)
	return body
end
itemBuilders.MagnetMoth = function(add)
	local body = add("Body", BLOCK, Vector3.new(0.4, 0.4, 1), rgb(120, 60, 160), 0, 0, 0)
	add("Wing", BLOCK, Vector3.new(1.2, 0.06, 1), rgb(220, 80, 255), -0.75, 0.1, 0, CFrame.Angles(0, 0, math.rad(20)))
	add("Wing", BLOCK, Vector3.new(1.2, 0.06, 1), rgb(220, 80, 255), 0.75, 0.1, 0, CFrame.Angles(0, 0, math.rad(-20)))
	add("Magnet", BLOCK, Vector3.new(0.6, 0.3, 0.2), rgb(230, 50, 50), 0, -0.35, -0.4)
	return body
end
itemBuilders.StickyHoney = function(add)
	local body = add("Body", CYL, Vector3.new(1, 0.9, 0.9), rgb(255, 170, 30), 0, 0, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Lid", CYL, Vector3.new(0.25, 1, 1), rgb(200, 120, 50), 0, 0.6, 0, CFrame.Angles(0, 0, math.rad(90)))
	add("Drip", BALL, Vector3.new(0.3, 0.4, 0.3), rgb(255, 190, 40), 0.35, 0.45, -0.3)
	return body
end
itemBuilders.CoinBag = function(add)
	local body = add("Body", BALL, Vector3.new(1.1, 1, 1.1), rgb(190, 140, 80), 0, 0, 0)
	add("Tie", BLOCK, Vector3.new(0.5, 0.35, 0.5), rgb(150, 100, 50), 0, 0.55, 0)
	add("Coin", CYL, Vector3.new(0.12, 0.6, 0.6), rgb(255, 210, 60), 0, 0.1, -0.56, CFrame.Angles(0, math.rad(90), 0))
	return body
end

-- shared helper so decor/items/blooms use the same part settings as critters
local function newAdder(m, origin)
	return function(name, shape, size, color, x, y, z, rot, transparency)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Transparency = transparency or 0
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = true
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CFrame = origin * CFrame.new(x, y, z) * (rot or CFrame.identity)
		p.Parent = m
		return p
	end
end

local function finish(m, body, cf, glowColor, sparkle)
	m.PrimaryPart = body
	m.WorldPivot = cf
	if glowColor then
		local l = Instance.new("PointLight")
		l.Color = glowColor
		l.Range = 10
		l.Brightness = 0.8
		l.Parent = body
	end
	if sparkle then
		local s = Instance.new("Sparkles")
		s.SparkleColor = sparkle
		s.Parent = body
	end
	return m
end

-- decor standing on the point cf (the ground). opts.glow for world pickups, opts.mutation tints it
function CritterModels.BuildDecor(name: string, cf: CFrame, opts: { glow: boolean?, mutation: string? }?)
	opts = opts or {}
	local m = Instance.new("Model")
	m.Name = name
	local tint = opts.mutation and MUTATION_COLORS[opts.mutation]
	local body = (decorBuilders[name] or decorBuilders.LilyLamp)(newAdder(m, cf), tint)
	return finish(m, body, cf, if opts.glow then Color3.fromRGB(255, 240, 180) else nil, tint or (opts.glow and Color3.fromRGB(255, 240, 180)) or nil)
end

-- a power-up floating at cf
function CritterModels.BuildItem(name: string, cf: CFrame, color: Color3?)
	local m = Instance.new("Model")
	m.Name = name
	local body = (itemBuilders[name] or itemBuilders.CoinBag)(newAdder(m, cf))
	return finish(m, body, cf, color or Color3.new(1, 1, 1), color)
end

-- the glowing bloom on top of a giant flower (yoink it for a decor roll)
function CritterModels.BuildBloom(cf: CFrame)
	local m = Instance.new("Model")
	m.Name = "Bloom"
	local add = newAdder(m, cf)
	local body = add("Body", BALL, Vector3.new(1.4, 1.4, 1.4), rgb(255, 240, 120), 0, 0, 0)
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		add("Petal", BALL, Vector3.new(1.3, 0.35, 0.8), rgb(255, 110, 190), math.cos(a) * 0.9, 0.1, math.sin(a) * 0.9, CFrame.Angles(0, -a, 0))
	end
	return finish(m, body, cf, rgb(255, 160, 220), rgb(255, 200, 240))
end

function CritterModels.Has(kind: string): boolean
	return builders[kind] ~= nil
end

function CritterModels.Build(kind: string, cf: CFrame, opts: { glow: boolean?, scale: number?, mutation: string? }?)
	opts = opts or {}
	local m = Instance.new("Model")
	m.Name = kind
	local ground = cf * CFrame.new(0, -0.95, 0)
	local function add(name, shape, size, color, x, y, z, rot)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = true
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CFrame = ground * CFrame.new(x, y, z) * (rot or CFrame.identity)
		p.Parent = m
		return p
	end
	local tint = opts.mutation and MUTATION_COLORS[opts.mutation]
	local body = (builders[kind] or builders.Duckling)(add, tint)
	m.PrimaryPart = body
	m.WorldPivot = cf
	if opts.glow then
		local glow = Instance.new("PointLight")
		glow.Color = body.Color
		glow.Range = 8
		glow.Brightness = 0.6
		glow.Parent = body
	end
	if tint then
		local s = Instance.new("Sparkles")
		s.SparkleColor = tint
		s.Parent = body
	end
	if opts.scale and opts.scale ~= 1 then m:ScaleTo(opts.scale) end
	return m
end

return CritterModels
