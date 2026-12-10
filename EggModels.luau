--[[
	EggModels (ReplicatedStorage.EggModels, ModuleScript), session 36 (v156).
	Owner's reference eggs (References/2026-12-09 Stud Eggs): every catchable thing hatches from a chunky voxel egg
	in ITS OWN colours: a lava egg with an orange zigzag, a green egg with black swirl stripes, a blue egg with a white
	bottom, a dark egg with purple flames licking up from the bottom and a pumpkin on top...
	  EggModels.Colors(typ, kind) -> main, second, accent   (read from the real model: the biggest colours by volume)
	  EggModels.Build(typ, kind, cf) -> Model                (cf = the ground point; the egg stands on it, ~6 studs tall)
	typ = "Critter" | "Bug" | "Item" | "Decor". The pattern (zigzag, stripes, dip, spots, swirl) and the topper
	(stem + cap, two horns, antennae, sprout, star) are picked from the kind's name, so each kind always gets the same egg.
	Made of 0.5-stud SmoothPlastic voxels with a little shade noise, like the reference. Local only, never collides.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggModels = {}

local V = 0.5 -- voxel size
local H = 12 -- egg height in voxels (6 studs)
local R = 4.6 -- widest radius in voxels

local function hash(s: string): number
	local h = 7
	for i = 1, #s do h = (h * 31 + string.byte(s, i)) % 1000003 end
	return h
end

local function lum(c: Color3) return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B end
local function dist(a: Color3, b: Color3)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end
local function shade(c: Color3, k: number) return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1)) end

---------------------------------------------------------------- colours from the real model
local cache = {}
local function buildReal(typ: string, kind: string): Model?
	local CM = require(ReplicatedStorage:WaitForChild("CritterModels"))
	local ok, m = pcall(function()
		if typ == "Critter" then return CM.Build(kind, CFrame.new())
		elseif typ == "Decor" then return CM.BuildDecor(kind, CFrame.new())
		elseif typ == "Item" then return CM.BuildItem(kind, CFrame.new())
		else
			local BB = require(ReplicatedStorage:WaitForChild("BrickBugs"))
			return BB.BuildModel(kind, CFrame.new())
		end
	end)
	return ok and m or nil
end
EggModels.BuildReal = buildReal

function EggModels.Colors(typ: string, kind: string): (Color3, Color3, Color3)
	local key = typ .. ":" .. kind
	local c = cache[key]
	if c then return c[1], c[2], c[3] end
	local vols = {}
	local m = buildReal(typ, kind)
	if m then
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.5 then
				local col = p.Color
				local l = lum(col)
				-- eyes (tiny white / black bits) don't count much
				local w = p.Size.X * p.Size.Y * p.Size.Z * (if l < 0.08 or l > 0.93 then 0.15 else 1)
				local k = string.format("%d,%d,%d", col.R * 20, col.G * 20, col.B * 20)
				local e = vols[k]
				if not e then e = { col = col, v = 0 } vols[k] = e end
				e.v += w
			end
		end
		m:Destroy()
	end
	local list = {}
	for _, e in vols do table.insert(list, e) end
	table.sort(list, function(a, b) return a.v > b.v end)
	local main = list[1] and list[1].col or Color3.fromRGB(240, 220, 160)
	local second, accent
	for i = 2, #list do
		if not second and dist(list[i].col, main) > 0.35 then second = list[i].col
		elseif second and not accent and dist(list[i].col, main) > 0.35 and dist(list[i].col, second) > 0.3 then accent = list[i].col end
	end
	-- nothing else stands out: a darker / lighter version of the main colour
	second = second or (if lum(main) > 0.5 then shade(main, 0.55) else shade(main, 1.6))
	accent = accent or (if lum(second) > 0.5 then shade(second, 0.7) else Color3.fromRGB(255, 210, 70))
	cache[key] = { main, second, accent }
	return main, second, accent
end

---------------------------------------------------------------- the egg
-- egg outline: radius (in voxels) at height y (0 = bottom, H = top); wider low, pointier top
local function radiusAt(y: number): number
	local t = (y + 0.5) / H * 2 - 1 -- -1 .. 1
	if math.abs(t) >= 1 then return 0 end
	local r = R * math.sqrt(1 - t * t) * (1 - 0.14 * t)
	return r
end
local function inside(x: number, y: number, z: number): boolean
	if y < 0 or y >= H then return false end
	local r = radiusAt(y)
	return (x + 0.5) ^ 2 + (z + 0.5) ^ 2 <= r * r
end

local PATTERNS = { "zigzag", "stripes", "dip", "spots", "swirl", "flames" }
local TOPPERS = { "cap", "horns", "sprout", "star", "crest" }

local function patternColor(pattern: string, x: number, y: number, z: number, main: Color3, second: Color3, seed: number): Color3
	local a = math.atan2(z + 0.5, x + 0.5) -- -pi .. pi
	local col = math.floor((a + math.pi) / (2 * math.pi) * 24) -- 24 columns around
	if pattern == "zigzag" then
		local zig = math.abs((col % 6) - 3) -- 0..3..0
		local band = 4 + zig * 0.7
		if y >= band and y < band + 1.6 then return second end
	elseif pattern == "stripes" then
		if (y + col // 3) % 4 == 0 then return second end
	elseif pattern == "dip" then
		local wave = math.sin(col * 0.9 + seed) * 0.8
		if y < 3.2 + wave then return second end
	elseif pattern == "spots" then
		local h = (x * 73856093 + y * 19349663 + z * 83492791 + seed) % 11
		if h == 0 or h == 5 then return second end
	elseif pattern == "swirl" then
		if (col + y * 2) % 8 < 2 then return second end
	elseif pattern == "flames" then
		local flame = 2 + (col % 3 == 0 and 3 or (col % 3 == 1 and 1.5 or 0.5))
		if y < flame then return second end
	end
	return main
end

function EggModels.Build(typ: string, kind: string, cf: CFrame, overrideMain: Color3?): Model
	local main, second, accent = EggModels.Colors(typ, kind)
	if overrideMain then main = overrideMain end
	local seed = hash(kind)
	local pattern = PATTERNS[seed % #PATTERNS + 1]
	local topper = if typ == "Bug" then "antennae" elseif typ == "Decor" then "sprout" elseif typ == "Item" then "star"
		else TOPPERS[(seed // 7) % #TOPPERS + 1]
	local rng = Random.new(seed)

	local m = Instance.new("Model")
	m.Name = "Egg_" .. kind
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Transparency = 1
	core.Size = Vector3.new(1, 1, 1)
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch = true, false, false, false
	core.CFrame = cf * CFrame.new(0, H * V / 2, 0)
	core.Parent = m
	m.PrimaryPart = core

	local function voxel(x: number, y: number, z: number, color: Color3, size: Vector3?)
		local p = Instance.new("Part")
		p.Name = "V"
		p.Size = size or Vector3.new(V, V, V)
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Color = shade(color, 0.93 + rng:NextNumber() * 0.12)
		p.CFrame = cf * CFrame.new((x + 0.5) * V, (y + 0.5) * V, (z + 0.5) * V)
		p.Parent = m
		return p
	end

	-- the shell: every voxel inside the egg that touches the outside
	local Ri = math.ceil(R) + 1
	for y = 0, H - 1 do
		for x = -Ri, Ri do
			for z = -Ri, Ri do
				if inside(x, y, z) and not (inside(x + 1, y, z) and inside(x - 1, y, z) and inside(x, y + 1, z)
					and inside(x, y - 1, z) and inside(x, y, z + 1) and inside(x, y, z - 1)) then
					voxel(x, y, z, patternColor(pattern, x, y, z, main, second, seed))
				end
			end
		end
	end
	-- a dark core so you never see through gaps
	local fill = Instance.new("Part")
	fill.Name = "Fill"
	fill.Shape = Enum.PartType.Ball
	fill.Size = Vector3.new(R * 2 * V - 0.6, H * V - 0.8, R * 2 * V - 0.6)
	fill.Anchored, fill.CanCollide, fill.CanQuery, fill.CanTouch = true, false, false, false
	fill.Material = Enum.Material.SmoothPlastic
	fill.Color = shade(main, 0.6)
	fill.CFrame = cf * CFrame.new(0, H * V / 2, 0)
	fill.Parent = m

	-- the topper (like the pumpkin, the horns and the leaf on the reference eggs)
	local top = H
	if topper == "cap" then
		for x = -1, 1 do for z = -1, 1 do if math.abs(x) + math.abs(z) < 2 then voxel(x - 0.5 + 0.5, top, z, accent) end end end
		for x = -2, 2 do for z = -2, 2 do if math.abs(x) + math.abs(z) <= 2 and (math.abs(x) == 2 or math.abs(z) == 2 or math.abs(x) + math.abs(z) == 2) then voxel(x, top - 1, z, accent) end end end
		voxel(0, top + 1, 0, Color3.fromRGB(90, 170, 60))
	elseif topper == "horns" then
		for i = 0, 2 do
			voxel(-2 - i * 0.4, top - 1 + i, 0, accent)
			voxel(1 + i * 0.4, top - 1 + i, 0, accent)
		end
	elseif topper == "antennae" then
		for i = 0, 2 do
			voxel(-1 - i * 0.5, top - 1 + i, 0, shade(second, 0.6))
			voxel(i * 0.5, top - 1 + i, 0, shade(second, 0.6))
		end
		voxel(-2.5, top + 2, 0, accent)
		voxel(1.5, top + 2, 0, accent)
	elseif topper == "sprout" then
		voxel(0, top - 1, 0, Color3.fromRGB(80, 170, 60))
		voxel(0, top, 0, Color3.fromRGB(80, 170, 60))
		voxel(-1, top + 1, 0, Color3.fromRGB(120, 220, 80))
		voxel(1, top + 1, 0, Color3.fromRGB(120, 220, 80))
		voxel(-2, top + 1, 0, Color3.fromRGB(120, 220, 80))
	elseif topper == "star" then
		for _, o in { { 0, 0 }, { 0, 1 }, { 0, 2 }, { -1, 1 }, { 1, 1 } } do voxel(o[1], top - 1 + o[2], 0, Color3.fromRGB(255, 220, 60)) end
	elseif topper == "crest" then
		for i = -2, 1 do voxel(i, top - 1 + (if i == -1 or i == 0 then 1 else 0), 0, accent) end
	end
	-- v157: the pivot is the BOTTOM of the egg (the ground point), so PivotTo(ground) stands it on the ground and
	-- ScaleTo grows it upward (WorldPivot alone didn't stick with a PrimaryPart: the egg sat half underground)
	core.PivotOffset = CFrame.new(0, -H * V / 2, 0)
	return m
end

EggModels.HEIGHT = H * V

return EggModels
