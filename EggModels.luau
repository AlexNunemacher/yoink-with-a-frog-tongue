--[[
	EggModels (ReplicatedStorage.EggModels, ModuleScript), session 36 (v156).
	Owner's reference eggs (References/2026-12-09 Stud Eggs): every catchable thing hatches from a chunky voxel egg
	in ITS OWN colours: a lava egg with an orange zigzag, a green egg with black swirl stripes, a blue egg with a white
	bottom, a dark egg with purple flames licking up from the bottom and a pumpkin on top...
	  EggModels.Colors(typ, kind) -> main, second, accent   (read from the real model: the biggest colours by volume)
	  EggModels.Build(typ, kind, cf) -> Model                (cf = the ground point; the egg stands on it, ~6 studs tall)
	typ = "Critter" | "Bug" | "Item". The pattern (zigzag, stripes, dip, spots, swirl) and the topper
	(stem + cap, two horns, antennae, star) are picked from the kind's name, so each kind always gets the same egg.
	Made of 0.5-stud SmoothPlastic voxels with a little shade noise, like the reference. Local only, never collides.
	v160: smooth glossy eggs instead of voxels (owner: "make the eggs smoother ... cleaner"), fancier the rarer the
	catch: EggModels.Build(typ, kind, cf, overrideMain?, rarity?). EggModels.AddCrack(egg, color, seed) cracks it.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggModels = {}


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


---------------------------------------------------------------- the egg (v160: smooth, glossy, clean)
-- Owner (v160, References/2026-12-10 Egg Hatch Videos): "make the eggs smoother ... the eggs look cleaner". The egg is
-- two smooth ellipsoids (a round body + a narrower cap that makes the top a bit pointy), glossy, with a clean pattern
-- laid on the shell (band, stripes, spots, swirl, dip, zigzag) and a topper. Rarer things get fancier eggs, like the
-- reference's jewelled egg: Rare a ring of gems, Epic a gold lattice with gems, Legendary + a gold crown, Mythic a
-- glowing lattice + crown. Part names: "V" = shell/pattern (a mutation tints them), "G" = gold/gems, "T" = topper,
-- "Shine" = the gloss highlight, "Aura" = a glow shell CatchCinema turns on, "Crack" = cracks (AddCrack).
local BODY_R, BODY_H = 2.3, 2.9 -- body: radius, half height (its middle is 2.9 up)
local CAP_R, CAP_H, CAP_Y = 1.85, 2.25, 3.75 -- cap: narrower, higher; the top of the egg is CAP_Y + CAP_H = 6
local HEIGHT = CAP_Y + CAP_H
local GOLD = Color3.fromRGB(255, 205, 70)
local WHITE = Color3.new(1, 1, 1)
local SPHERE = Enum.MeshType.Sphere

local function ell(r: number, h: number, cy: number, y: number): number
	local t = (y - cy) / h
	if math.abs(t) >= 1 then return 0 end
	return r * math.sqrt(1 - t * t)
end
-- radius of the shell at height y (0 = the bottom of the egg)
local function radiusAt(y: number): number
	return math.max(ell(BODY_R, BODY_H, BODY_H, y), ell(CAP_R, CAP_H, CAP_Y, y))
end
-- a point on the shell (angle a around, height y, `out` studs above it) and the outward normal, in the egg's own
-- space (origin = the bottom of the egg; angle pi = the front, which faces the camera)
local function surface(a: number, y: number, out: number?): (Vector3, Vector3)
	local r = radiusAt(y) + (out or 0)
	local dr = (radiusAt(y + 0.05) - radiusAt(math.max(y - 0.05, 0))) / 0.1
	local p = Vector3.new(math.sin(a) * r, y, math.cos(a) * r)
	local n = Vector3.new(math.sin(a), -dr, math.cos(a)).Unit
	return p, n
end
EggModels.RadiusAt = radiusAt
EggModels.Surface = surface

local function newPart(m: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, o: any?): Part
	o = o or {}
	local p = Instance.new("Part")
	p.Name = name
	if o.shape then p.Shape = o.shape end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Reflectance = o.reflect or 0
	p.Transparency = o.tr or 0
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.CastShadow = false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if o.mesh then
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = SPHERE
		sm.Parent = p
	end
	p.Parent = m
	return p
end
-- a flat strip lying on the shell from p1 to p2 (egg space), `width` across, n = the shell's normal there
local function stripCF(p1: Vector3, p2: Vector3, n: Vector3): (CFrame?, number)
	local d = p2 - p1
	local len = d.Magnitude
	if len < 0.005 then return nil, 0 end
	local look = d / len
	local up = n - look * n:Dot(look)
	up = if up.Magnitude > 0.01 then up.Unit else n
	return CFrame.lookAt((p1 + p2) / 2, (p1 + p2) / 2 + look, up), len
end

local PATTERNS = { "band", "stripes", "spots", "swirl", "dip", "zigzag" }
local TOPPERS = { "leaf", "horns", "sprout", "crest", "bow" }
local RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6,
	-- 2026-12-22: the 7 new tier names (HatchShow passes the base tier; these only matter if a new name comes in)
	Exotic = 6, Ancient = 6, Prismatic = 6, Secret = 6, Transcendent = 6, Celestial = 6, Divine = 6 }

function EggModels.Build(typ: string, kind: string, cf: CFrame, overrideMain: Color3?, rarity: string?): Model
	local main, second, accent = EggModels.Colors(typ, kind)
	if overrideMain then main = overrideMain end
	local seed = hash(kind)
	local pattern = PATTERNS[seed % #PATTERNS + 1]
	local rank = RANK[rarity or ""] or 1
	local topper = if typ == "Bug" then "antennae" elseif typ == "Item" then "star"
		else TOPPERS[(seed // 7) % #TOPPERS + 1]
	if rank >= 5 then topper = "crown" end
	local rng = Random.new(seed)
	local mythic = Color3.fromRGB(255, 80, 120)
	pcall(function() mythic = require(ReplicatedStorage:WaitForChild("YoinkConfig")).RARITY_COLORS.Mythic or mythic end)

	local m = Instance.new("Model")
	m.Name = "Egg_" .. kind
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Transparency = 1
	core.Size = Vector3.new(1, 1, 1)
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch = true, false, false, false
	core.CFrame = cf * CFrame.new(0, HEIGHT / 2, 0)
	core.Parent = m
	m.PrimaryPart = core

	local function at(local_: CFrame): CFrame return cf * local_ end
	local function strip(name: string, p1: Vector3, p2: Vector3, n: Vector3, width: number, thick: number, color: Color3, o: any?)
		local c, len = stripCF(p1, p2, n)
		if not c then return end
		return newPart(m, name, Vector3.new(width, thick, len + width * 0.35), at(c), color, o)
	end
	-- a band all the way round at height y (a ring of strips that follows the curve of the shell)
	local function band(name: string, y: number, width: number, color: Color3, o: any?)
		local N = 30
		for i = 0, N - 1 do
			local a1, a2 = i / N * math.pi * 2, (i + 1) / N * math.pi * 2
			local p1 = surface(a1, y, 0.035)
			local p2 = surface(a2, y, 0.035)
			local _, n = surface((a1 + a2) / 2, y)
			strip(name, p1, p2, n, width, 0.07, color, o)
		end
	end
	-- a line along the shell through these (angle, height) points
	local function line(name: string, pts: { { number } }, width: number, color: Color3, o: any?, out: number?)
		for i = 2, #pts do
			local p1 = surface(pts[i - 1][1], pts[i - 1][2], out or 0.04)
			local p2 = surface(pts[i][1], pts[i][2], out or 0.04)
			local _, n = surface((pts[i - 1][1] + pts[i][1]) / 2, (pts[i - 1][2] + pts[i][2]) / 2)
			strip(name, p1, p2, n, width, 0.07, color, o)
		end
	end
	-- a round flat spot on the shell
	local function spot(name: string, a: number, y: number, d: number, color: Color3, o: any?)
		local p, n = surface(a, y, -0.02)
		o = o or {}
		o.mesh = true
		return newPart(m, name, Vector3.new(d, d, d * 0.28), at(CFrame.lookAt(p, p + n)), color, o)
	end
	local function gem(a: number, y: number, d: number, color: Color3)
		local p = surface(a, y, d * 0.25)
		return newPart(m, "G", Vector3.new(d, d, d), at(CFrame.new(p)), color, { shape = Enum.PartType.Ball, material = Enum.Material.Neon })
	end

	-- the shell: smooth and a little shiny
	newPart(m, "V", Vector3.new(BODY_R * 2, BODY_H * 2, BODY_R * 2), at(CFrame.new(0, BODY_H, 0)), main, { mesh = true, reflect = 0.05 })
	newPart(m, "V", Vector3.new(CAP_R * 2, CAP_H * 2, CAP_R * 2), at(CFrame.new(0, CAP_Y, 0)), main, { mesh = true, reflect = 0.05 })

	-- the pattern, in the second colour
	if pattern == "band" then
		band("V", 2.9, 0.75, second)
		band("V", 2.42, 0.12, accent)
		band("V", 3.38, 0.12, accent)
	elseif pattern == "stripes" then
		for _, y in { 1.55, 2.75, 3.95 } do band("V", y, 0.42, second) end
	elseif pattern == "spots" then
		for _ = 1, 13 do spot("V", rng:NextNumber(0, math.pi * 2), rng:NextNumber(0.9, 5.1), rng:NextNumber(0.6, 1.05), second) end
	elseif pattern == "swirl" then
		for k = 0, 2 do
			local pts = {}
			for i = 0, 22 do
				local u = i / 22
				table.insert(pts, { k * math.pi * 2 / 3 + u * math.pi * 2.2, 0.45 + u * 5.1 })
			end
			line("V", pts, 0.5, second)
		end
	elseif pattern == "dip" then
		-- the bottom half dipped in the second colour (a slightly wider coat that pokes out of the shell below
		-- about y 3), with a wavy edge of drops along the line
		newPart(m, "V", Vector3.new(4.8, 4.8, 4.8), at(CFrame.new(0, 2.35, 0)), second, { mesh = true, reflect = 0.05 })
		for i = 0, 11 do
			local a = i / 12 * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
			spot("V", a, 3.05 + rng:NextNumber(0, 0.22), rng:NextNumber(0.55, 0.85), second)
		end
	elseif pattern == "zigzag" then
		local pts = {}
		for i = 0, 24 do table.insert(pts, { i / 24 * math.pi * 2, 2.9 + (if i % 2 == 0 then 0.42 else -0.42) }) end
		line("V", pts, 0.38, second)
	end

	-- fancier eggs for rarer things
	if rank >= 4 then
		-- a lattice of thin lines both ways round (gold; glowing for Mythic) with gems where they cross
		local lat = if rank >= 6 then mythic else GOLD
		local lo = if rank >= 6 then { material = Enum.Material.Neon } else { reflect = 0.2 }
		local c = math.pi / 3.6 -- one diamond every 1.2 studs up
		for k = 0, 5 do
			for _, sgn in { 1, -1 } do
				local pts = {}
				for i = 0, 14 do
					local y = 0.75 + i * (4.6 / 14)
					table.insert(pts, { k * math.pi / 3 + sgn * c * (y - 3), y })
				end
				line("G", pts, 0.12, lat, table.clone(lo), 0.05)
			end
		end
		for n = -2, 2, 2 do
			for k = 0, 5 do gem(k * math.pi / 3 + n * math.pi / 6, 3 + n * 0.6, 0.32, if k % 2 == 0 then accent else WHITE) end
		end
	elseif rank >= 3 then
		-- a ring of gems round the middle
		for k = 0, 9 do gem(k / 10 * math.pi * 2, 2.9, 0.34, if k % 2 == 0 then accent else WHITE) end
	end

	-- the shine: a soft white highlight high on the front-left, so it reads as glossy
	do
		local p, n = surface(math.pi - 0.55, 4.15, -0.03)
		newPart(m, "Shine", Vector3.new(0.75, 1.45, 0.22), at(CFrame.lookAt(p, p + n) * CFrame.Angles(0, 0, math.rad(-20))), WHITE, { mesh = true, tr = 0.35 })
		local p2, n2 = surface(math.pi - 0.78, 3.25, -0.03)
		newPart(m, "Shine", Vector3.new(0.3, 0.3, 0.12), at(CFrame.lookAt(p2, p2 + n2)), WHITE, { mesh = true, tr = 0.4 })
	end

	-- the topper (smooth bricks: balls, cylinders and flattened spheres)
	local top = HEIGHT - 0.15
	local function ball(d: number, pos: Vector3, color: Color3, o: any?)
		o = o or {}
		o.shape = Enum.PartType.Ball
		return newPart(m, "T", Vector3.new(d, d, d), at(CFrame.new(pos)), color, o)
	end
	local function rod(d: number, p1: Vector3, p2: Vector3, color: Color3, o: any?)
		o = o or {}
		o.shape = Enum.PartType.Cylinder
		local len = (p2 - p1).Magnitude
		return newPart(m, "T", Vector3.new(len, d, d), at(CFrame.lookAt((p1 + p2) / 2, p2) * CFrame.Angles(0, math.rad(90), 0)), color, o)
	end
	local function leaf(pos: Vector3, yaw: number, tiltDeg: number, size: number, color: Color3)
		return newPart(m, "T", Vector3.new(size * 1.6, size * 0.3, size * 0.8),
			at(CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.rad(tiltDeg)) * CFrame.new(size * 0.7, 0, 0)), color, { mesh = true })
	end
	local GREEN, LIGHT_GREEN = Color3.fromRGB(80, 170, 60), Color3.fromRGB(130, 220, 80)
	if topper == "leaf" then
		rod(0.32, Vector3.new(0, top - 0.2, 0), Vector3.new(0.1, top + 0.55, 0), Color3.fromRGB(110, 80, 50))
		leaf(Vector3.new(0.1, top + 0.45, 0), 0.4, 25, 1, GREEN)
	elseif topper == "horns" then
		for _, sd in { -1, 1 } do
			local a = Vector3.new(sd * 0.75, top - 0.35, 0)
			local b = Vector3.new(sd * 1.15, top + 0.45, 0)
			local c = Vector3.new(sd * 1.0, top + 1.05, 0)
			rod(0.42, a, b, accent)
			rod(0.3, b, c, accent)
			ball(0.42, b, accent)
			ball(0.3, c, accent:Lerp(WHITE, 0.3))
		end
	elseif topper == "sprout" then
		rod(0.26, Vector3.new(0, top - 0.2, 0), Vector3.new(0, top + 0.7, 0), GREEN)
		leaf(Vector3.new(0, top + 0.65, 0), 0, 25, 0.8, LIGHT_GREEN)
		leaf(Vector3.new(0, top + 0.65, 0), math.pi, 25, 0.8, LIGHT_GREEN)
	elseif topper == "crest" then
		for i, d in { 0.7, 0.55, 0.4 } do ball(d, Vector3.new(0, top + 0.15 + (i - 1) * 0.1, (i - 2) * 0.5), accent) end
	elseif topper == "bow" then
		for _, sd in { -1, 1 } do
			newPart(m, "T", Vector3.new(1.1, 0.8, 0.4), at(CFrame.new(sd * 0.5, top + 0.15, 0) * CFrame.Angles(0, 0, sd * math.rad(18))), accent, { mesh = true })
		end
		ball(0.42, Vector3.new(0, top + 0.12, 0), accent:Lerp(WHITE, 0.2))
	elseif topper == "antennae" then
		for _, sd in { -1, 1 } do
			local a = Vector3.new(sd * 0.35, top - 0.2, 0)
			local b = Vector3.new(sd * 0.9, top + 1.1, 0)
			rod(0.14, a, b, second:Lerp(Color3.new(0, 0, 0), 0.4))
			ball(0.42, b, accent)
		end
	elseif topper == "star" then
		local c = Vector3.new(0, top + 0.75, 0)
		for i = 0, 4 do
			newPart(m, "T", Vector3.new(0.34, 0.95, 0.2), at(CFrame.new(c) * CFrame.Angles(0, 0, i * math.pi * 2 / 5) * CFrame.new(0, 0.45, 0)), GOLD, { material = Enum.Material.Neon })
		end
		ball(0.55, c, GOLD:Lerp(WHITE, 0.3), { material = Enum.Material.Neon })
	elseif topper == "crown" then
		-- a gold crown: a band, six points with gems, a big gem in front
		local cy = top - 0.35
		local cr = radiusAt(cy) + 0.12
		for i = 0, 5 do
			local a = i / 6 * math.pi * 2
			local p = Vector3.new(math.sin(a) * cr, cy, math.cos(a) * cr)
			newPart(m, "T", Vector3.new(0.4, 0.45, 2 * math.pi * cr / 6 * 1.08), at(CFrame.new(p) * CFrame.Angles(0, a + math.pi / 2, 0)), GOLD, { reflect = 0.25 })
			local tip = p + Vector3.new(math.sin(a) * 0.15, 0.75, math.cos(a) * 0.15)
			rod(0.26, p + Vector3.new(0, 0.15, 0), tip, GOLD, { reflect = 0.25 })
			ball(0.3, tip, if i % 2 == 0 then accent else WHITE, { material = Enum.Material.Neon })
		end
		ball(0.46, Vector3.new(0, cy, -(cr + 0.22)), if rank >= 6 then mythic else accent, { material = Enum.Material.Neon })
	end

	-- a glow shell, off until CatchCinema lights it up
	newPart(m, "Aura", Vector3.new(BODY_R * 2.25, HEIGHT * 1.1, BODY_R * 2.25), at(CFrame.new(0, HEIGHT * 0.5, 0)), WHITE, { mesh = true, material = Enum.Material.Neon, tr = 1 })

	-- the pivot is the BOTTOM of the egg (the ground point), so PivotTo(ground) stands it on the ground and
	-- ScaleTo grows it upward
	core.PivotOffset = CFrame.new(0, -HEIGHT / 2, 0)
	return m
end

-- a glowing crack in the shell, on the side facing you (CatchCinema adds them as the egg gets ready to hatch). Built
-- at the egg's current size and pose, so it moves and grows with the egg afterwards.
function EggModels.AddCrack(egg: Model, color: Color3, seed: number)
	if not egg.Parent then return end
	local rng = Random.new(seed)
	local s = egg:GetScale()
	local pivot = egg:GetPivot()
	local function place(c: CFrame, size: Vector3)
		local p = Instance.new("Part")
		p.Name = "Crack"
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size = size * s
		p.CFrame = pivot * CFrame.new(c.Position * s) * c.Rotation
		p.Parent = egg
	end
	local function run(a: number, y: number, dirY: number, steps: number, width: number)
		local prev = surface(a, y, 0.06)
		for _ = 1, steps do
			a += rng:NextNumber(-0.35, 0.35)
			y = math.clamp(y + dirY * rng:NextNumber(0.3, 0.55), 0.45, 5.6)
			local p, n = surface(a, y, 0.06)
			local c, len = stripCF(prev, p, n)
			if c then place(c, Vector3.new(width, 0.07, len + width * 0.5)) end
			prev = p
			width *= 0.88
		end
		return a, y
	end
	local a0 = math.pi + rng:NextNumber(-1.25, 1.25)
	local y0 = rng:NextNumber(1.6, 4.4)
	local dirY = if rng:NextNumber() < 0.5 then 1 else -1
	local ae, ye = run(a0, y0, dirY, rng:NextInteger(4, 6), 0.17)
	-- and a little branch off the middle
	run((a0 + ae) / 2, (y0 + ye) / 2, -dirY, rng:NextInteger(2, 3), 0.11)
end

EggModels.HEIGHT = HEIGHT
EggModels.WIDTH = BODY_R * 2

return EggModels
