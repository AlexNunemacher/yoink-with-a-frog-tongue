--[[
	DecoBuilder (ServerStorage, ModuleScript), session 35 — an EDIT-TIME tool, not used by the running game.
	Owner: "update the textures of all the themed deco on the other islands (farm corn, barn), move the silo out of
	the way of the path, update the models of all themed deco for the farm, jungle, safari and arctic".

	Rebuilds the islands' themed deco in the brick style (Plastic bricks, studs on top, small colour variation),
	like the critters and bugs:
	  - REBUILT (new brick models in <Decor>.DecoKit, the old visible parts hidden; their colliders stay):
	    Farm: Barn, Silo (moved off the path, upright), corn in Fields + CornField, HayBales
	    Jungle: PalmTree, Fern, GiantMushroom, MossyRock
	    Safari: AcaciaTree, TallGrass, TermiteMound, Boulder
	    Arctic: SnowyPine, Snowman, IceCrystals, SnowPile
	  - BRICK TEXTURE for every other visible deco part (SmoothPlastic -> Plastic + studs on top + slight tint),
	    attribute "Brickified" holds the old material.
	Hidden parts keep their old transparency in the attribute "DecoHiddenTr", so Undo() can bring them back.

	Run (command bar / MCP, Edit mode):  require(game.ServerStorage.DecoBuilder).Run()   -- builds all four islands
	Undo:                                require(game.ServerStorage.DecoBuilder).Undo()
]]
local ServerStorage = game:GetService("ServerStorage")

local D = {}
local function C(r, g, b) return Color3.fromRGB(r, g, b) end
local function V(x, y, z) return Vector3.new(x, y, z) end
local SMOOTH, STUDS = Enum.SurfaceType.Smooth, Enum.SurfaceType.Studs
local PLASTIC = Enum.Material.Plastic

-- a small, steady colour variation (same part -> same tint), so bricks look hand-built, not flat
local function tint(c: Color3, seed: number, amount: number?): Color3
	local k = 1 + math.noise(seed * 0.173, seed * 0.071, 0.31) * (amount or 0.14)
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

local seedN = 0
-- one brick. o = { shape, material, tr, collide }
local function brick(m: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, o: any?): Part
	o = o or {}
	seedN += 1
	local p = Instance.new("Part")
	p.Name = name
	if o.shape then p.Shape = o.shape end
	p.Size = size
	p.CFrame = cf
	p.Color = if o.exact then color else tint(color, seedN + cf.X * 3.1 + cf.Z * 1.7)
	p.Material = o.material or PLASTIC
	p.Transparency = o.tr or 0
	p.Anchored = true
	p.CanCollide = o.collide == true
	p.CanTouch = false
	p.CanQuery = o.collide == true
	p.CastShadow = o.shadow ~= false
	for _, f in { "FrontSurface", "BackSurface", "LeftSurface", "RightSurface", "BottomSurface" } do p[f] = SMOOTH end
	local studs = p.Material == PLASTIC and p.Shape == Enum.PartType.Block and size.X >= 0.9 and size.Z >= 0.9
	p.TopSurface = if studs then STUDS else SMOOTH
	p.Parent = m
	return p
end
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder's axis is X; this stands it up

---------------------------------------------------------------- builders: (m, base CFrame on the ground, size budget) -> nil
local B = {}

-- FARM ----------------------------------------------------------------------------------------------
local RED, RED2, WHITE, ROOF, ROOF2 = C(196, 40, 40), C(160, 30, 32), C(245, 245, 240), C(95, 70, 60), C(120, 90, 75)
function B.Barn(m, base, sz)
	local W, Dp, H = 20, 16, 12 -- walls; the doors face the model's front (-Z)
	brick(m, "Base", V(W + 1, 0.6, Dp + 1), base * CFrame.new(0, 0.3, 0), C(150, 150, 150))
	brick(m, "Walls", V(W, H, Dp), base * CFrame.new(0, 0.6 + H / 2, 0), RED)
	for i = -4, 4 do -- vertical planks on the long sides
		for _, s in { -1, 1 } do brick(m, "Plank", V(0.5, H - 0.4, 0.2), base * CFrame.new(i * 2.2, 0.6 + H / 2, s * (Dp / 2 + 0.1)), RED2) end
	end
	for _, x in { -1, 1 } do for _, z in { -1, 1 } do
		brick(m, "Corner", V(0.9, H + 0.2, 0.9), base * CFrame.new(x * W / 2, 0.6 + H / 2, z * Dp / 2), WHITE)
	end end
	brick(m, "Trim", V(W + 0.8, 0.8, Dp + 0.8), base * CFrame.new(0, 0.6 + H, 0), WHITE)
	-- gambrel roof built from stepped bricks (studs on every step)
	local y = 0.6 + H + 0.4
	for i = 0, 6 do
		local d = Dp + 1.6 - i * (if i < 3 then 1.6 else 3.2)
		if d <= 0.8 then break end
		brick(m, "Roof", V(W + 1.6, 1.3, d), base * CFrame.new(0, y + 0.65, 0), if i % 2 == 0 then ROOF else ROOF2)
		y += 1.3
	end
	brick(m, "Cupola", V(2.4, 2.2, 2.4), base * CFrame.new(0, y + 1.1, 0), WHITE)
	brick(m, "CupolaRoof", V(3, 0.8, 3), base * CFrame.new(0, y + 2.6, 0), ROOF)
	-- the big front doors with white X and frame
	local fz = -Dp / 2 - 0.15
	for _, s in { -1, 1 } do
		local dc = base * CFrame.new(s * 2.25, 0.6 + 4.4, fz)
		brick(m, "Door", V(4.3, 8.6, 0.3), dc, RED2)
		brick(m, "DoorX", V(0.6, 9.4, 0.2), dc * CFrame.new(0, 0, -0.2) * CFrame.Angles(0, 0, math.rad(27)), WHITE)
		brick(m, "DoorX", V(0.6, 9.4, 0.2), dc * CFrame.new(0, 0, -0.2) * CFrame.Angles(0, 0, math.rad(-27)), WHITE)
		brick(m, "DoorFrame", V(0.7, 9.4, 0.5), base * CFrame.new(s * 4.75, 0.6 + 4.7, fz), WHITE)
	end
	brick(m, "DoorFrame", V(10.2, 0.7, 0.5), base * CFrame.new(0, 0.6 + 9.2, fz), WHITE)
	-- hayloft with hay
	brick(m, "Loft", V(4.6, 3.8, 0.4), base * CFrame.new(0, 0.6 + H - 1.6, fz - 0.05), WHITE)
	brick(m, "LoftHole", V(3.6, 2.8, 0.3), base * CFrame.new(0, 0.6 + H - 1.6, fz - 0.15), C(60, 40, 30))
	brick(m, "Hay", V(3.2, 1.3, 0.5), base * CFrame.new(0, 0.6 + H - 2.6, fz - 0.3), C(240, 205, 90))
	-- side windows
	for _, s in { -1, 1 } do for _, z in { -4, 4 } do
		brick(m, "Window", V(0.3, 2.6, 2.6), base * CFrame.new(s * (W / 2 + 0.15), 0.6 + 7.5, z), WHITE)
		brick(m, "Pane", V(0.3, 2, 2), base * CFrame.new(s * (W / 2 + 0.25), 0.6 + 7.5, z), C(70, 110, 160))
	end end
end

function B.Silo(m, base, sz)
	local H, R = 19, 3.6
	brick(m, "Foot", V(2 * R + 1.4, 0.8, 2 * R + 1.4), base * CFrame.new(0, 0.4, 0), C(140, 140, 145))
	brick(m, "Body", V(H, 2 * R, 2 * R), base * CFrame.new(0, 0.8 + H / 2, 0) * UPRIGHT, C(175, 190, 205), { shape = Enum.PartType.Cylinder })
	for i = 1, 4 do
		brick(m, "Band", V(0.7, 2 * R + 0.25, 2 * R + 0.25), base * CFrame.new(0, 0.8 + i * H / 5, 0) * UPRIGHT, C(200, 45, 45), { shape = Enum.PartType.Cylinder })
	end
	brick(m, "Dome", V(2 * R + 0.1, 2 * R + 0.1, 2 * R + 0.1), base * CFrame.new(0, 0.8 + H, 0), C(210, 215, 225), { shape = Enum.PartType.Ball })
	brick(m, "Cap", V(1.4, 0.8, 1.4), base * CFrame.new(0, 0.8 + H + R + 0.2, 0), C(200, 45, 45))
	for _, s in { -1, 1 } do brick(m, "LadderRail", V(0.25, H, 0.25), base * CFrame.new(s * 0.6, 0.8 + H / 2, -R - 0.35), C(70, 70, 80)) end
	for i = 1, 12 do brick(m, "Rung", V(1.4, 0.2, 0.25), base * CFrame.new(0, 0.8 + i * H / 13, -R - 0.35), C(70, 70, 80)) end
end

-- one corn plant on the ground cf; h = height, cob = has a ripe cob
local function corn(m, cf, h, cob, seed)
	local turn = cf * CFrame.Angles(0, (seed * 1.7) % (math.pi * 2), 0)
	brick(m, "Stalk", V(0.6, h, 0.6), turn * CFrame.new(0, h / 2, 0), C(70, 160, 60))
	for i, a in { 35, -40, 30 } do
		local y = h * (0.35 + i * 0.17)
		local side = if i % 2 == 0 then -1 else 1
		brick(m, "Leaf", V(2.2, 0.15, 0.6), turn * CFrame.new(side * 0.9, y, 0) * CFrame.Angles(0, 0, math.rad(a)), C(110, 200, 80))
	end
	brick(m, "Tassel", V(0.9, 0.6, 0.9), turn * CFrame.new(0, h + 0.3, 0), C(225, 200, 130))
	if cob then
		local cc = turn * CFrame.new(0.55, h * 0.55, 0) * CFrame.Angles(0, 0, math.rad(-12))
		brick(m, "Cob", V(0.9, 1.7, 0.9), cc, C(255, 205, 40))
		brick(m, "Husk", V(1, 0.7, 1), cc * CFrame.new(0, -0.75, 0), C(130, 200, 90))
	end
end
-- the soil rows + corn of a field. plants = list of {CFrame on ground, ripe}
local function field(m, soils, plants)
	for _, s in soils do
		brick(m, "Soil", s.size + V(0, 0, 0), s.cf, C(120, 78, 50))
		-- a darker furrow down the middle (sits 0.04 above, no z-fighting)
		brick(m, "Furrow", V(s.size.X - 0.6, 0.1, math.max(0.4, s.size.Z * 0.25)), s.cf * CFrame.new(0, s.size.Y / 2 + 0.05, 0), C(90, 58, 38))
	end
	for i, pl in plants do corn(m, pl.cf, pl.h, pl.ripe, i) end
end
function B.Fields(m, base, sz, old)
	local soils, plants = {}, {}
	for _, p in old:GetDescendants() do
		if p:IsA("BasePart") and (p.Transparency < 1 or p:GetAttribute("DecoHiddenTr")) then
			if p.Name == "Soil" then
				table.insert(soils, { cf = p.CFrame, size = p.Size })
			elseif p.Name == "Crop" then
				local foot = p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0)
				local ripe = p.Size.Y >= 2.5
				table.insert(plants, { cf = foot - foot.Position + foot.Position, h = if ripe then 5.2 else 3.2, ripe = ripe })
			end
		end
	end
	field(m, soils, plants)
end
function B.CornField(m, base, sz, old)
	local soils, plants = {}, {}
	for _, p in old:GetDescendants() do
		if p:IsA("BasePart") and (p.Transparency < 1 or p:GetAttribute("DecoHiddenTr")) then
			if p.Name == "Soil" then
				table.insert(soils, { cf = p.CFrame, size = p.Size })
			elseif p.Name == "Stalk" then
				local foot = p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0)
				table.insert(plants, { cf = foot, h = p.Size.Y + 0.6, ripe = true })
			end
		end
	end
	field(m, soils, plants)
end
function B.HayBale(m, base, sz)
	local s = V(sz.X, sz.Y, sz.Z)
	brick(m, "Hay", s, base * CFrame.new(0, s.Y / 2, 0), C(235, 200, 95))
	brick(m, "Top", V(s.X - 0.3, 0.12, s.Z - 0.3), base * CFrame.new(0, s.Y + 0.06, 0), C(250, 220, 120))
	for _, z in { -s.Z / 4, s.Z / 4 } do brick(m, "Twine", V(s.X + 0.08, s.Y + 0.08, 0.2), base * CFrame.new(0, s.Y / 2, z), C(190, 60, 50)) end
end

-- JUNGLE ----------------------------------------------------------------------------------------------
local LEAF, LEAF2, TRUNK, TRUNK2 = C(60, 170, 70), C(90, 205, 85), C(170, 120, 70), C(140, 95, 55)
function B.PalmTree(m, base, sz)
	local H = math.clamp(sz.Y, 10, 30) * 0.82
	local n = math.max(5, math.floor(H / 1.6))
	local lean = 0.12
	local top
	for i = 0, n - 1 do
		local y = i * H / n
		local cf = base * CFrame.new(lean * y * y / H, y + H / n / 2, 0)
		brick(m, "Trunk", V(1.4 - i * 0.03, H / n + 0.02, 1.4 - i * 0.03), cf, if i % 2 == 0 then TRUNK else TRUNK2)
		top = base * CFrame.new(lean * H, H, 0)
	end
	brick(m, "Crown", V(1.8, 1, 1.8), top * CFrame.new(0, 0.3, 0), C(110, 80, 50))
	for k = 0, 6 do -- 7 drooping fronds, 3 segments each
		local dir = top * CFrame.Angles(0, k / 7 * math.pi * 2, 0)
		local pos = dir * CFrame.new(0, 0.6, 0)
		for j = 1, 3 do
			local droop = math.rad(8 + j * 7) -- adds up along the frond: 15, 37, 66 degrees
			local seg = pos * CFrame.Angles(-droop, 0, 0) * CFrame.new(0, 0, -1.4) -- -droop tips the frond down
			brick(m, "Frond", V(1.7 - j * 0.2, 0.2, 2.9), seg, if j == 2 then LEAF2 else LEAF)
			pos = seg * CFrame.new(0, 0, -1.4)
		end
	end
	for k = 0, 2 do brick(m, "Coconut", V(0.8, 0.8, 0.8), top * CFrame.Angles(0, k * 2.1, 0) * CFrame.new(0.7, -0.2, 0), C(110, 70, 40)) end
end
function B.Fern(m, base, sz)
	local r = math.clamp(math.max(sz.X, sz.Z) / 2, 1.2, 4)
	for k = 0, 5 do
		local dir = base * CFrame.Angles(0, k / 6 * math.pi * 2 + 0.3, 0)
		brick(m, "Frond", V(0.7, 0.18, r * 1.2), dir * CFrame.new(0, r * 0.35, -r * 0.5) * CFrame.Angles(math.rad(35), 0, 0), if k % 2 == 0 then LEAF else LEAF2)
		brick(m, "Tip", V(0.5, 0.16, 0.6), dir * CFrame.new(0, r * 0.15, -r * 1.05) * CFrame.Angles(math.rad(-15), 0, 0), C(150, 225, 110))
	end
	brick(m, "Heart", V(0.8, 0.6, 0.8), base * CFrame.new(0, 0.3, 0), C(50, 140, 60))
end
function B.GiantMushroom(m, base, sz)
	local H = math.clamp(sz.Y, 4, 20)
	local R = math.clamp(math.max(sz.X, sz.Z) / 2, 2, 8)
	brick(m, "Stem", V(R * 0.55, H * 0.7, R * 0.55), base * CFrame.new(0, H * 0.35, 0), C(240, 230, 205))
	brick(m, "Ring", V(R * 0.8, 0.4, R * 0.8), base * CFrame.new(0, H * 0.5, 0), C(225, 210, 180))
	brick(m, "Gills", V(R * 1.7, 0.5, R * 1.7), base * CFrame.new(0, H * 0.7 + 0.25, 0), C(235, 200, 190))
	brick(m, "Cap", V(R * 2, H * 0.18, R * 2), base * CFrame.new(0, H * 0.79, 0), C(220, 50, 50))
	brick(m, "CapTop", V(R * 1.3, H * 0.12, R * 1.3), base * CFrame.new(0, H * 0.94, 0), C(220, 50, 50))
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		brick(m, "Spot", V(R * 0.35, 0.2, R * 0.35), base * CFrame.new(math.cos(a) * R * 0.8, H * 0.79 + H * 0.09 + 0.08, math.sin(a) * R * 0.8), WHITE)
	end
	brick(m, "Spot", V(R * 0.4, 0.2, R * 0.4), base * CFrame.new(0, H * 1.0 + 0.1, 0), WHITE)
end
local function rock(m, base, sz, col, top)
	local w, h, d = math.max(sz.X, 1.5), math.max(sz.Y, 1), math.max(sz.Z, 1.5)
	brick(m, "Rock", V(w, h * 0.6, d), base * CFrame.new(0, h * 0.3, 0), col)
	brick(m, "Rock", V(w * 0.75, h * 0.3, d * 0.7), base * CFrame.new(w * 0.08, h * 0.75, -d * 0.05), col)
	brick(m, "Rock", V(w * 0.45, h * 0.2, d * 0.4), base * CFrame.new(-w * 0.1, h * 1.0, d * 0.08), col)
	if top then brick(m, "Moss", V(w * 0.6, 0.2, d * 0.55), base * CFrame.new(w * 0.08, h * 0.9 + 0.1, -d * 0.05), top) end
end
function B.MossyRock(m, base, sz) rock(m, base, sz, C(125, 125, 130), C(90, 175, 70)) end

-- SAFARI ----------------------------------------------------------------------------------------------
function B.AcaciaTree(m, base, sz)
	local H = math.clamp(sz.Y, 8, 26)
	local R = math.clamp(math.max(sz.X, sz.Z) / 2, 4, 14)
	brick(m, "Trunk", V(1.2, H * 0.55, 1.2), base * CFrame.new(0, H * 0.275, 0), C(120, 85, 55))
	for _, s in { -1, 1 } do
		brick(m, "Branch", V(0.9, H * 0.4, 0.9), base * CFrame.new(s * H * 0.1, H * 0.7, 0) * CFrame.Angles(0, 0, math.rad(-s * 32)), C(120, 85, 55))
	end
	brick(m, "Canopy", V(R * 2, 1.1, R * 1.4), base * CFrame.new(0, H * 0.86, 0), C(120, 165, 60))
	brick(m, "Canopy", V(R * 1.5, 1, R * 1.1), base * CFrame.new(R * 0.15, H * 0.86 + 1.05, R * 0.05), C(140, 185, 70))
	brick(m, "Canopy", V(R * 0.9, 0.9, R * 0.7), base * CFrame.new(-R * 0.1, H * 0.86 + 1.95, 0), C(160, 200, 85))
end
function B.TallGrass(m, base, sz)
	local H = math.clamp(sz.Y, 1.5, 6)
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local h = H * (0.6 + (k % 3) * 0.2)
		brick(m, "Blade", V(0.25, h, 0.25), base * CFrame.new(math.cos(a) * 0.4, h / 2, math.sin(a) * 0.4) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25), if k % 2 == 0 then C(215, 190, 90) else C(170, 180, 70))
	end
end
function B.TermiteMound(m, base, sz)
	local H = math.clamp(sz.Y, 3, 14)
	local w = math.clamp(math.max(sz.X, sz.Z), 2, 8)
	for i = 0, 4 do
		local f = 1 - i * 0.18
		brick(m, "Mound", V(w * f, H / 5 + 0.05, w * f * 0.9), base * CFrame.new((i % 2) * 0.15, i * H / 5 + H / 10, 0), if i % 2 == 0 then C(190, 110, 60) else C(170, 95, 50))
	end
	brick(m, "Spire", V(w * 0.25, H * 0.25, w * 0.25), base * CFrame.new(w * 0.2, H * 0.65, w * 0.1), C(190, 110, 60))
end
function B.Boulder(m, base, sz) rock(m, base, sz, C(200, 170, 120), nil) end

-- ARCTIC ----------------------------------------------------------------------------------------------
local SNOW, PINE, PINE2 = C(250, 252, 255), C(40, 110, 75), C(55, 135, 90)
function B.SnowyPine(m, base, sz)
	local H = math.clamp(sz.Y, 6, 30)
	local R = math.clamp(math.max(sz.X, sz.Z) / 2, 2, 9)
	brick(m, "Trunk", V(1.2, H * 0.25, 1.2), base * CFrame.new(0, H * 0.125, 0), C(110, 75, 50))
	local tiers = 5
	for i = 0, tiers - 1 do
		local f = 1 - i / tiers
		local y = H * 0.2 + i * H * 0.75 / tiers
		local th = H * 0.75 / tiers
		brick(m, "Tier", V(R * 2 * f, th * 0.8, R * 2 * f), base * CFrame.new(0, y + th * 0.4, 0) * CFrame.Angles(0, i * 0.4, 0), if i % 2 == 0 then PINE else PINE2)
		brick(m, "Snow", V(R * 1.6 * f, 0.3, R * 1.6 * f), base * CFrame.new(0, y + th * 0.8 + 0.15, 0) * CFrame.Angles(0, i * 0.4, 0), SNOW)
	end
	brick(m, "TopSnow", V(1, 1, 1), base * CFrame.new(0, H * 0.97, 0), SNOW)
end
function B.Snowman(m, base, sz)
	local S = math.clamp(sz.Y / 7, 0.5, 2)
	local y = 0
	for i, s in { 3.2, 2.4, 1.7 } do
		s *= S
		brick(m, "Snow", V(s, s, s), base * CFrame.new(0, y + s / 2, 0) * CFrame.Angles(0, i * 0.3, 0), SNOW)
		y += s * 0.92
	end
	local head = 3.2 * S * 0.92 + 2.4 * S * 0.92 + 1.7 * S / 2
	brick(m, "Scarf", V(1.9 * S, 0.4 * S, 1.9 * S), base * CFrame.new(0, (3.2 + 2.4) * S * 0.92 + 0.1 * S, 0), C(220, 45, 55))
	brick(m, "ScarfEnd", V(0.5 * S, 1.2 * S, 0.3 * S), base * CFrame.new(0.5 * S, (3.2 + 2.4) * S * 0.92 - 0.5 * S, -0.95 * S), C(220, 45, 55))
	brick(m, "Hat", V(1.3 * S, 1.1 * S, 1.3 * S), base * CFrame.new(0, y + 0.55 * S, 0), C(35, 35, 40))
	brick(m, "Brim", V(1.9 * S, 0.2 * S, 1.9 * S), base * CFrame.new(0, y + 0.1 * S, 0), C(35, 35, 40))
	for _, s in { -1, 1 } do brick(m, "Eye", V(0.25 * S, 0.25 * S, 0.1 * S), base * CFrame.new(s * 0.35 * S, head + 0.2 * S, -0.88 * S), C(30, 30, 35)) end
	brick(m, "Nose", V(0.3 * S, 0.3 * S, 0.9 * S), base * CFrame.new(0, head, -1.2 * S), C(255, 140, 40))
	for _, s in { -1, 1 } do
		brick(m, "Arm", V(2 * S, 0.2 * S, 0.2 * S), base * CFrame.new(s * 2 * S, 3.2 * S * 0.92 + 1.3 * S, 0) * CFrame.Angles(0, 0, math.rad(s * 25)), C(110, 75, 50))
		brick(m, "Button", V(0.25 * S, 0.25 * S, 0.1 * S), base * CFrame.new(0, 3.2 * S * 0.92 + (0.6 + (s + 1) * 0.4) * S, -1.22 * S), C(30, 30, 35))
	end
end
function B.IceCrystals(m, base, sz)
	local H = math.clamp(sz.Y, 2, 10)
	for k, a in { 0, 1.3, 2.5, 3.9, 5.1 } do
		local h = H * (0.55 + (k % 3) * 0.22)
		local w = 0.9 + (k % 2) * 0.4
		local cf = base * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -0.5 - (k % 2) * 0.4) * CFrame.Angles(math.rad(-14 - k * 3), 0, 0)
		brick(m, "Crystal", V(w, h, w), cf * CFrame.new(0, h / 2, 0), C(150, 225, 255), { material = Enum.Material.Glass, tr = 0.15 })
		brick(m, "Core", V(w * 0.35, h * 0.7, w * 0.35), cf * CFrame.new(0, h * 0.45, 0), C(200, 245, 255), { material = Enum.Material.Neon, shadow = false })
		brick(m, "Tip", V(w * 0.6, w * 0.6, w * 0.6), cf * CFrame.new(0, h + w * 0.2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), C(220, 245, 255), { material = Enum.Material.Glass, tr = 0.1 })
	end
end
function B.SnowPile(m, base, sz)
	local w, h, d = math.max(sz.X, 2), math.max(sz.Y, 0.8), math.max(sz.Z, 2)
	brick(m, "Snow", V(w, h * 0.55, d), base * CFrame.new(0, h * 0.275, 0), SNOW)
	brick(m, "Snow", V(w * 0.7, h * 0.3, d * 0.65), base * CFrame.new(w * 0.06, h * 0.7, 0), SNOW)
	brick(m, "Snow", V(w * 0.4, h * 0.2, d * 0.35), base * CFrame.new(-w * 0.08, h * 0.95, d * 0.05), C(235, 245, 255))
end

D.Builders = B

---------------------------------------------------------------- running it
local ISLANDS = {
	{ zone = "Zone3_Placeholder", decor = "FarmDecor" },
	{ zone = "Zone4_Placeholder", decor = "JungleDecor" },
	{ zone = "Zone5_Placeholder", decor = "SafariDecor" },
	{ zone = "Zone6_Placeholder", decor = "ArcticDecor" },
}
-- never touched (the island ground, rims and earlier kits)
local SKIP = { IslandKit = true, GroundKit = true, ObjectKit = true, PlatformKit = true, DecoKit = true,
	RimFence = true, BambooRim = true, RailRim = true, SnowbankRim = true }
local function skipName(n: string) return SKIP[n] or n:find("Floor") or n:find("Underside") or n:find("Dirt") end

local function hide(model: Instance)
	local list = if model:IsA("BasePart") then { model } else model:GetDescendants()
	for _, d in list do
		if (d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture")) and d.Transparency < 1 then
			d:SetAttribute("DecoHiddenTr", d.Transparency)
			d.Transparency = 1
		end
	end
end

-- the ground-centre CFrame of an old model or part, facing its own front
local function footOf(o: Instance): (CFrame, Vector3)
	local cf, sz
	if o:IsA("BasePart") then cf, sz = o.CFrame, o.Size else cf, sz = o:GetBoundingBox() end
	local piv = o:GetPivot()
	local look = Vector3.new(piv.LookVector.X, 0, piv.LookVector.Z)
	if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
	local bottom = Vector3.new(cf.X, cf.Y - sz.Y / 2, cf.Z)
	return CFrame.lookAt(bottom, bottom + look.Unit), sz
end

local function brickify(o: Instance)
	for _, p in (if o:IsA("BasePart") then { o } else o:GetDescendants()) do
		if p:IsA("Part") and p.Transparency < 1 and p.Material == Enum.Material.SmoothPlastic and not p.Name:lower():find("water") then
			p:SetAttribute("Brickified", p.Material.Name)
			p:SetAttribute("BrickifiedColor", p.Color)
			p.Material = PLASTIC
			p.Color = tint(p.Color, p.Position.X * 0.7 + p.Position.Z * 1.3 + p.Position.Y, 0.1)
			if p.Shape == Enum.PartType.Block and p.Size.X >= 1 and p.Size.Z >= 1 then p.TopSurface = STUDS end
		end
	end
end

-- the two silos go behind the barn (they stood on the portal -> farmhouse path); both spots checked clear of
-- the path (BigFarm.Props.Path) and the other deco
local SILO_SPOTS = { Vector3.new(403, 0, 86), Vector3.new(404, 0, 76) }
local function groundAt(x: number, z: number): number
	local floors = {}
	for _, d in workspace.Map.Future.Zone3_Placeholder:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Floor" then table.insert(floors, d) end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = floors
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else 35.8
end

-- trees and plants stand on the visible ground under them (the old models' boxes reached below or floated above it)
local SETTLE = { PalmTree = true, Fern = true, GiantMushroom = true, AcaciaTree = true, TermiteMound = true, TallGrass = true,
	Boulder = true, SnowyPine = true, Snowman = true }
local function groundUnder(pos: Vector3, kit: Instance): number?
	local ex = { kit }
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 30 do
		params.FilterDescendantsInstances = ex
		local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), params)
		if not hit then return nil end
		if hit.Instance.Transparency >= 1 then table.insert(ex, hit.Instance) else return hit.Position.Y end
	end
	return nil
end

function D.Run()
	local backup = ServerStorage:FindFirstChild("_Backup") or Instance.new("Folder")
	backup.Name = "_Backup"
	backup.Parent = ServerStorage
	local report = {}
	for _, isl in ISLANDS do
		local decor = workspace.Map.Future[isl.zone]:FindFirstChild(isl.decor)
		local kit = decor:FindFirstChild("DecoKit")
		if kit then kit:Destroy() end
		kit = Instance.new("Folder")
		kit.Name = "DecoKit"
		kit.Parent = decor
		local rebuilt, textured = 0, 0
		local function rebuild(o: Instance, kind: string, foot: CFrame?, sz: Vector3?)
			local f, s = footOf(o)
			local g = SETTLE[kind] and groundUnder(f.Position, kit)
			if g then f += Vector3.new(0, g - f.Y, 0) end
			local m = Instance.new("Model")
			m.Name = kind
			m:SetAttribute("DecoFor", o:GetFullName())
			B[kind](m, foot or f, sz or s, o)
			m.Parent = kit
			hide(o)
			rebuilt += 1
		end
		local items = {}
		for _, c in decor:GetChildren() do table.insert(items, c) end
		local big = decor:FindFirstChild("BigFarm")
		if big then for _, c in big:GetChildren() do table.insert(items, c) end end
		local silos = {}
		for i, o in items do
			if skipName(o.Name) or o.Name == "BigFarm" then continue end
			if o.Name == "Silo" then
				table.insert(silos, o)
			elseif B[o.Name] then
				rebuild(o, o.Name)
			else
				brickify(o)
				textured += 1
			end
			if i % 20 == 0 then task.wait() end
		end
		if isl.decor == "FarmDecor" then
			-- the old silos stood on the path: they go to the backup, two new brick silos stand behind the barn
			if #silos > 0 then
				local bk = backup:FindFirstChild("Silos_session35") or Instance.new("Folder")
				bk.Name = "Silos_session35"
				bk.Parent = backup
				for _, s in silos do s:SetAttribute("OldParent", s.Parent:GetFullName()) s.Parent = bk end
			end
			for _, at in SILO_SPOTS do
				local g = groundAt(at.X, at.Z)
				local spot = CFrame.lookAt(Vector3.new(at.X, g, at.Z), Vector3.new(at.X - 10, g, at.Z)) -- ladder faces the barn side
				local m = Instance.new("Model")
				m.Name = "Silo"
				B.Silo(m, spot, Vector3.new(8, 20, 8))
				m.Parent = kit
				rebuilt += 1
				table.insert(report, ("silo placed at (%.0f, %.1f, %.0f)"):format(spot.X, spot.Y, spot.Z))
			end
		end
		table.insert(report, ("%s: %d rebuilt, %d brick-textured"):format(isl.decor, rebuilt, textured))
		task.wait()
	end
	return table.concat(report, "\n")
end

function D.Undo()
	for _, isl in ISLANDS do
		local decor = workspace.Map.Future[isl.zone]:FindFirstChild(isl.decor)
		local kit = decor and decor:FindFirstChild("DecoKit")
		if kit then kit:Destroy() end
		for _, d in decor:GetDescendants() do
			if d:GetAttribute("DecoHiddenTr") then
				d.Transparency = d:GetAttribute("DecoHiddenTr")
				d:SetAttribute("DecoHiddenTr", nil)
			end
			if d:GetAttribute("Brickified") then
				d.Material = Enum.Material[d:GetAttribute("Brickified")]
				d.Color = d:GetAttribute("BrickifiedColor") or d.Color
				d.TopSurface = SMOOTH
				d:SetAttribute("Brickified", nil)
				d:SetAttribute("BrickifiedColor", nil)
			end
		end
	end
	local bk = ServerStorage:FindFirstChild("_Backup") and ServerStorage._Backup:FindFirstChild("Silos_session35")
	if bk then -- the old silos come back from the backup
		for _, s in bk:GetChildren() do s.Parent = workspace.Map.Future.Zone3_Placeholder.FarmDecor end
		bk:Destroy()
	end
	return "undone"
end

return D
