--[[
	YoinkableModels (ReplicatedStorage, ModuleScript)
	2026-12-15 per-player spawns: builds the model of one yoinkable from the data YoinkService sends (Remotes.MySpawns).
	Used by YoinkSpawnsClient: each client builds only its own bugs, critters, items, decor and blooms.
	makeBug (brick bugs + the old fallback shapes) moved here from YoinkService.
	Build(d): d.t = "Bug" | "Item" | "Decor" | "Critter", d.k = kind, d.cf = where, d.s = critter scale, d.b = Bloom
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))

local YoinkableModels = {}

---------------------------------------------------------------- models (stud low-poly placeholders)
local function part(model, name, shape, size, color, cf, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = model
	return p
end

-- session 35: every bug is a brick bug now (ReplicatedStorage.BrickBugs, duck style). The old shapes below are a fallback.
local BrickBugs = require(game:GetService("ReplicatedStorage"):WaitForChild("BrickBugs"))
local function makeBug(kind, cf)
	if BrickBugs.Kinds[kind] then
		local bm = BrickBugs.BuildModel(kind, cf)
		pcall(function() bm:ScaleTo(1.8) end) -- session 30b: bugs are bigger so you can spot them
		return bm
	end
	local info = Config.Bugs[kind]
	local m = Instance.new("Model")
	m.Name = kind
	local body = part(m, "Body", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), info.Color, cf)
	if kind == "Butterfly" then
		body.Size = Vector3.new(0.35, 0.35, 1)
		local wing = Color3.fromRGB(255, 170, 60)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.1, 0.06, 1.1), wing, cf * CFrame.new(-0.6, 0.1, -0.15) * CFrame.Angles(0, 0, math.rad(30)))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.1, 0.06, 1.1), wing, cf * CFrame.new(0.6, 0.1, -0.15) * CFrame.Angles(0, 0, math.rad(-30)))
		part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.35, 0.1, 0.35), Color3.fromRGB(40, 30, 30), cf * CFrame.new(-0.7, 0.45, -0.1))
		part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.35, 0.1, 0.35), Color3.fromRGB(40, 30, 30), cf * CFrame.new(0.7, 0.45, -0.1))
	elseif kind == "Dragonfly" then
		body.Size = Vector3.new(0.3, 0.3, 1.8)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), info.Color, cf * CFrame.new(0, 0, -1))
		for _, z in { -0.4, 0 } do
			part(m, "Wing", Enum.PartType.Block, Vector3.new(1.3, 0.04, 0.3), Color3.fromRGB(200, 235, 255), cf * CFrame.new(-0.75, 0.15, z), 0.3)
			part(m, "Wing", Enum.PartType.Block, Vector3.new(1.3, 0.04, 0.3), Color3.fromRGB(200, 235, 255), cf * CFrame.new(0.75, 0.15, z), 0.3)
		end
	elseif kind == "Beetle" then
		body.Size = Vector3.new(1, 0.8, 1.2)
		body.Material = Enum.Material.Glass -- shiny shell
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), Color3.fromRGB(25, 60, 35), cf * CFrame.new(0, 0, -0.65))
		part(m, "Horn", Enum.PartType.Block, Vector3.new(0.12, 0.5, 0.12), Color3.fromRGB(25, 60, 35), cf * CFrame.new(0, 0.25, -0.85) * CFrame.Angles(math.rad(-30), 0, 0))
	elseif kind == "Ladybug" then
		body.Size = Vector3.new(1, 0.7, 1.1)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.45, 0.45, 0.45), Color3.fromRGB(25, 25, 30), cf * CFrame.new(0, 0, -0.6))
		for _, p in { { -0.25, -0.1 }, { 0.25, -0.1 }, { -0.2, 0.3 }, { 0.2, 0.3 } } do
			part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.22, 0.1, 0.22), Color3.fromRGB(25, 25, 30), cf * CFrame.new(p[1], 0.33, p[2]))
		end
	elseif kind == "Grasshopper" then
		body.Size = Vector3.new(0.4, 0.4, 1.6)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.45, 0.5, 0.45), info.Color, cf * CFrame.new(0, 0.05, -0.9))
		part(m, "Leg", Enum.PartType.Block, Vector3.new(0.12, 0.7, 0.12), Color3.fromRGB(80, 160, 40), cf * CFrame.new(-0.3, 0.2, 0.3) * CFrame.Angles(math.rad(40), 0, 0))
		part(m, "Leg", Enum.PartType.Block, Vector3.new(0.12, 0.7, 0.12), Color3.fromRGB(80, 160, 40), cf * CFrame.new(0.3, 0.2, 0.3) * CFrame.Angles(math.rad(40), 0, 0))
	elseif kind == "Moth" then
		body.Size = Vector3.new(0.4, 0.4, 0.9)
		local wing = Color3.fromRGB(230, 220, 190)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.2, 0.06, 0.9), wing, cf * CFrame.new(-0.65, 0.1, 0) * CFrame.Angles(0, 0, math.rad(15)))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.2, 0.06, 0.9), wing, cf * CFrame.new(0.65, 0.1, 0) * CFrame.Angles(0, 0, math.rad(-15)))
	elseif kind == "Mosquito" then
		body.Size = Vector3.new(0.35, 0.35, 1)
		part(m, "Nose", Enum.PartType.Block, Vector3.new(0.06, 0.06, 0.7), Color3.fromRGB(40, 20, 20), cf * CFrame.new(0, 0, -0.8))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.8, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(-0.45, 0.2, 0), 0.4)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.8, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(0.45, 0.2, 0), 0.4)
	elseif kind == "Gnat" then
		body.Size = Vector3.new(0.55, 0.55, 0.55)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.5, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(-0.3, 0.2, 0), 0.4)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.5, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(0.3, 0.2, 0), 0.4)
	elseif kind == "Firefly" then
		body.Size = Vector3.new(0.5, 0.5, 0.9)
		body.Color = Color3.fromRGB(60, 50, 40)
		local glow = part(m, "Glow", Enum.PartType.Ball, Vector3.new(0.6, 0.6, 0.6), info.Color, cf * CFrame.new(0, 0, 0.5))
		glow.Material = Enum.Material.Neon
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = info.Color, 8, 1.5
		l.Parent = glow
	else
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.9, 0.08, 0.5), Color3.new(1, 1, 1), cf * CFrame.new(-0.55, 0.35, 0) * CFrame.Angles(0, 0, math.rad(25)), 0.35)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.9, 0.08, 0.5), Color3.new(1, 1, 1), cf * CFrame.new(0.55, 0.35, 0) * CFrame.Angles(0, 0, math.rad(-25)), 0.35)
		part(m, "Eye", Enum.PartType.Ball, Vector3.new(0.32, 0.32, 0.32), Color3.fromRGB(220, 40, 40), cf * CFrame.new(-0.2, 0.15, -0.38))
		part(m, "Eye", Enum.PartType.Ball, Vector3.new(0.32, 0.32, 0.32), Color3.fromRGB(220, 40, 40), cf * CFrame.new(0.2, 0.15, -0.38))
	end
	if kind == "GoldenFly" then
		local s = Instance.new("Sparkles")
		s.SparkleColor = Color3.fromRGB(255, 230, 120)
		s.Parent = body
	end
	m.PrimaryPart = body
	pcall(function() m:ScaleTo(1.8) end) -- session 30b: bugs are bigger so you can spot them
	return m
end

function YoinkableModels.Build(d)
	if d.t == "Bug" then
		return makeBug(d.k, d.cf)
	elseif d.t == "Item" then
		return CritterModels.BuildItem(d.k, d.cf, Config.Items[d.k] and Config.Items[d.k].Color)
	elseif d.t == "Decor" then
		if d.b then return CritterModels.BuildBloom(d.cf) end
		return CritterModels.BuildDecor(d.k, d.cf, { glow = true })
	end
	return CritterModels.Build(d.k, d.cf, { glow = true, scale = d.s })
end
YoinkableModels.MakeBug = makeBug

return YoinkableModels
