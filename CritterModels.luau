--[[
	CritterModels (ServerScriptService.Services.CritterModels, ModuleScript)
	Builds the placeholder block model for a critter. Used for wild critters (YoinkService) and the
	ones swimming in your pond (PondService). Phase 6 adds more critters here; Phase 12 swaps these
	builders for real Blender models.

	CritterModels.Build(kind, cf, opts?) -> Model (PrimaryPart = "Body", all parts anchored, no collision)
	  opts.glow     = true : a soft light (wild critters, so they're easy to spot)
	  opts.scale    = number: size (Small/Large/Huge catches)
	  opts.mutation = "Golden" etc. : recolors the critter and adds sparkles
]]
local CritterModels = {}

local MUTATION_COLORS = {
	Golden = Color3.fromRGB(255, 205, 40),
}

local function part(model, name, shape, size, color, cf)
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
	p.CFrame = cf
	p.Parent = model
	return p
end

local builders = {}

function builders.Duckling(m, cf, tint)
	local yellow = tint or Color3.fromRGB(255, 214, 60)
	local body = part(m, "Body", Enum.PartType.Block, Vector3.new(2.2, 1.8, 2.6), yellow, cf)
	part(m, "Head", Enum.PartType.Block, Vector3.new(1.6, 1.5, 1.5), yellow, cf * CFrame.new(0, 1.4, -1))
	part(m, "Beak", Enum.PartType.Block, Vector3.new(0.9, 0.35, 0.6), Color3.fromRGB(255, 140, 30), cf * CFrame.new(0, 1.2, -2))
	part(m, "Eye", Enum.PartType.Block, Vector3.new(0.25, 0.35, 0.1), Color3.fromRGB(25, 25, 30), cf * CFrame.new(-0.45, 1.6, -1.78))
	part(m, "Eye", Enum.PartType.Block, Vector3.new(0.25, 0.35, 0.1), Color3.fromRGB(25, 25, 30), cf * CFrame.new(0.45, 1.6, -1.78))
	part(m, "Tail", Enum.PartType.Wedge, Vector3.new(1.2, 0.8, 0.8), yellow, cf * CFrame.new(0, 0.6, 1.6) * CFrame.Angles(0, math.pi, 0))
	return body
end

function CritterModels.Has(kind: string): boolean
	return builders[kind] ~= nil
end

function CritterModels.Build(kind: string, cf: CFrame, opts: { glow: boolean?, scale: number?, mutation: string? }?)
	opts = opts or {}
	local m = Instance.new("Model")
	m.Name = kind
	local tint = opts.mutation and MUTATION_COLORS[opts.mutation]
	local body = (builders[kind] or builders.Duckling)(m, cf, tint)
	m.PrimaryPart = body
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
