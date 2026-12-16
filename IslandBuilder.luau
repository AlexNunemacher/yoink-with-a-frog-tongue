--[[
	IslandBuilder (ServerStorage, ModuleScript), v158 — an EDIT-TIME tool, not used by the running game.
	Owner: "Make more islands that tower up in the same way so there is 9 added islands ... with each island come up with
	themes that are more extravagant ... for now just build the island with themed decorations and an overall theme".

	Builds the 9 islands in MovementConfig.NEW_ISLANDS (Desert, Haunted, Reef, Dino, Circus, Volcano, Sakura, Cosmic,
	Celestial) up the spiral after the Arctic:
	  - the island body is a copy of the Arctic's (floor, cliff kit, ground kit, landing platform, portal, lock label,
	    6 critter spawn areas, the two island shops), turned to face the island before it and recoloured to the theme
	  - a new brick rim with gaps where the path comes in and goes out
	  - themed brick decor round the edge (big props + small ones), Plastic + studs like the rest of the game
	  - a step-pad path (with 3 resting islets) from the island before, each pad a little higher
	Also: opens a gap in the Arctic rim toward the Desert, moves the Moon up out of the Magma Forge, and rebuilds
	Map.Border around everything.

	Run (command bar / MCP, Edit mode):  require(game.ServerStorage.IslandBuilder).Run()
	Undo:                                require(game.ServerStorage.IslandBuilder).Undo()
	Re-running Run() first removes what an earlier run built (folders tagged with the attribute "IslandBuilder").
]]
local RS = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local B = {}
local function C(r, g, b) return Color3.fromRGB(r, g, b) end
local function V(x, y, z) return Vector3.new(x, y, z) end
local PLASTIC, NEON, GLASS = Enum.Material.Plastic, Enum.Material.Neon, Enum.Material.Glass
local ARCTIC_HUB = V(-533.8, 144.1, -5.6)
local ARCTIC_LANDING = V(-470, 144.1, 0)
local RIM_R = 89

local function tint(c: Color3, seed: number, amount: number?): Color3
	local k = 1 + math.noise(seed * 0.173, seed * 0.071, 0.31) * (amount or 0.14)
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end
local seedN = 0
-- one brick; o = { shape, material, tr, collide, exact }
local function brick(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, o: any?): Part
	o = o or {}
	seedN += 1
	local p = Instance.new("Part")
	p.Name = name
	if o.shape then p.Shape = o.shape end
	p.Size = size
	p.CFrame = cf
	p.Color = if o.exact or o.material == NEON then color else tint(color, seedN + cf.X * 3.1 + cf.Z * 1.7)
	p.Material = o.material or PLASTIC
	p.Transparency = o.tr or 0
	p.Anchored = true
	p.CanCollide = o.collide == true
	p.CanTouch = false
	p.CanQuery = o.collide == true
	p.CastShadow = o.material ~= NEON and (o.tr or 0) < 0.5
	for _, f in { "FrontSurface", "BackSurface", "LeftSurface", "RightSurface", "BottomSurface" } do p[f] = Enum.SurfaceType.Smooth end
	p.TopSurface = if p.Material == PLASTIC and size.X >= 0.8 and size.Z >= 0.8 then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local function ball(parent, name, d, cf, color, o) o = o or {} o.shape = Enum.PartType.Ball return brick(parent, name, V(d, d, d), cf, color, o) end
local function cyl(parent, name, h, d, cf, color, o) -- upright cylinder (h tall, d wide)
	o = o or {} o.shape = Enum.PartType.Cylinder
	return brick(parent, name, V(h, d, d), cf * CFrame.Angles(0, 0, math.rad(90)), color, o)
end
local function light(part, color, range)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = color, range or 12, 1.2
	l.Parent = part
end
local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

---------------------------------------------------------------- themes
-- top = floor / grass, cap = cliff caps, dirt, rock, rim, pad = step pads, blades = ground-kit tufts, glow = portal
local THEMES = {
	Desert = { top = C(236, 206, 142), cap = C(226, 192, 122), dirt = C(196, 128, 74), rock = C(172, 112, 62), rim = C(244, 220, 166),
		pad = C(236, 200, 130), blades = { C(206, 176, 96), C(126, 154, 66) }, glow = C(255, 205, 80), emoji = "🏜️" },
	Haunted = { top = C(72, 64, 88), cap = C(88, 74, 100), dirt = C(46, 36, 52), rock = C(62, 56, 72), rim = C(52, 46, 62),
		pad = C(96, 80, 120), blades = { C(96, 72, 116), C(64, 96, 64) }, glow = C(150, 255, 120), emoji = "🎃" },
	Reef = { top = C(250, 226, 172), cap = C(255, 196, 186), dirt = C(62, 140, 182), rock = C(42, 110, 162), rim = C(255, 142, 132),
		pad = C(255, 170, 160), blades = { C(62, 202, 162), C(255, 122, 162) }, glow = C(90, 230, 255), emoji = "🐠" },
	Dino = { top = C(112, 172, 62), cap = C(96, 150, 56), dirt = C(122, 82, 50), rock = C(102, 92, 82), rim = C(132, 112, 82),
		pad = C(120, 175, 70), blades = { C(62, 142, 52), C(152, 192, 72) }, glow = C(255, 140, 40), emoji = "🦕" },
	Circus = { top = C(255, 192, 222), cap = C(255, 240, 246), dirt = C(182, 122, 222), rock = C(122, 222, 222), rim = C(255, 92, 122),
		pad = C(255, 170, 210), blades = { C(255, 122, 182), C(122, 232, 202), C(255, 232, 92) }, glow = C(255, 120, 200), emoji = "🎪", stripes = C(255, 255, 255) },
	Volcano = { top = C(62, 52, 56), cap = C(82, 62, 56), dirt = C(42, 32, 36), rock = C(32, 26, 30), rim = C(92, 72, 66),
		pad = C(80, 64, 60), blades = { C(255, 112, 22), C(255, 182, 42) }, glow = C(255, 110, 20), emoji = "🌋", neonBlades = true },
	Sakura = { top = C(132, 202, 112), cap = C(255, 202, 222), dirt = C(142, 96, 82), rock = C(122, 112, 122), rim = C(250, 242, 236),
		pad = C(255, 205, 225), blades = { C(255, 172, 212), C(122, 192, 102) }, glow = C(255, 150, 200), emoji = "🌸" },
	Cosmic = { top = C(62, 52, 112), cap = C(92, 72, 162), dirt = C(32, 26, 62), rock = C(46, 36, 92), rim = C(82, 62, 152),
		pad = C(100, 80, 180), blades = { C(122, 222, 255), C(202, 122, 255) }, glow = C(160, 110, 255), emoji = "🪐", neonBlades = true },
	Celestial = { top = C(250, 250, 255), cap = C(255, 242, 202), dirt = C(202, 222, 255), rock = C(255, 230, 152), rim = C(255, 216, 92),
		pad = C(255, 245, 200), blades = { C(255, 242, 182), C(202, 232, 255) }, glow = C(255, 230, 120), emoji = "🌈" },
}

local function recolor(root: Instance, T)
	local list = root:GetDescendants()
	if root:IsA("BasePart") then table.insert(list, root) end
	for i, p in list do
		if not p:IsA("BasePart") or p.Transparency >= 1 then continue end
		local n = p.Name
		local c
		if n == "GrassTop" or n == "Floor" or n == "ArcticFloor" or n == "Patch" then c = T.top
		elseif n == "GrassCap" then c = T.cap
		elseif n == "Dirt" then c = T.dirt
		elseif n == "DirtBand" or n == "Rock" or n == "Crack" or n == "ArcticUnderside" or n == "Underside" then c = T.rock
		elseif n == "Blade" then
			c = T.blades[(i % #T.blades) + 1]
			if T.neonBlades and i % 3 == 0 then p.Material = NEON end
		elseif n == "PortalGlow" then c = T.glow
		end
		if c then
			if p:IsA("PartOperation") then p.UsePartColor = true end
			p.Color = if p.Material == NEON then c else tint(c, i * 1.37)
		end
	end
end

---------------------------------------------------------------- themed props (cf = ground point, facing anything)
-- each returns nothing; s = a size factor 0.8..1.3. Big props are 10-30 studs, small ones 2-6.
local P = {}
-- DESERT
function P.Pyramid(m, cf, s)
	local SAND = C(230, 196, 128)
	for i = 0, 5 do
		local w = (16 - i * 2.6) * s
		brick(m, "Step", V(w, 2.4 * s, w), cf * CFrame.new(0, (1.2 + i * 2.4) * s, 0), SAND)
	end
	brick(m, "Cap", V(2.4 * s, 2 * s, 2.4 * s), cf * CFrame.new(0, 15.4 * s, 0), C(255, 205, 60), { material = NEON })
	brick(m, "Door", V(3 * s, 4 * s, 0.4), cf * CFrame.new(0, 2 * s, -8.05 * s), C(90, 60, 40))
end
function P.Obelisk(m, cf, s)
	brick(m, "Base", V(5 * s, 1.5 * s, 5 * s), cf * CFrame.new(0, 0.75 * s, 0), C(200, 170, 120))
	for i = 0, 5 do brick(m, "Shaft", V((3 - i * 0.25) * s, 3 * s, (3 - i * 0.25) * s), cf * CFrame.new(0, (3 + i * 3) * s, 0), C(225, 195, 140)) end
	brick(m, "Tip", V(1.4 * s, 1.6 * s, 1.4 * s), cf * CFrame.new(0, 20 * s, 0), C(255, 205, 60), { material = NEON })
	for i = 0, 2 do brick(m, "Glyph", V(0.8 * s, 0.8 * s, 0.1), cf * CFrame.new(0, (5 + i * 3.5) * s, -1.45 * s), C(40, 80, 190)) end
end
function P.Cactus(m, cf, s)
	local G = C(80, 160, 70)
	brick(m, "Trunk", V(1.8 * s, 8 * s, 1.8 * s), cf * CFrame.new(0, 4 * s, 0), G)
	for _, sd in { -1, 1 } do
		brick(m, "Arm", V(1.8 * s, 1.3 * s, 1.3 * s), cf * CFrame.new(sd * 1.5 * s, (3 + sd) * s + 1, 0), G)
		brick(m, "ArmUp", V(1.3 * s, 3 * s, 1.3 * s), cf * CFrame.new(sd * 2.1 * s, (4.5 + sd) * s + 1, 0), G)
	end
	brick(m, "Flower", V(0.9 * s, 0.5 * s, 0.9 * s), cf * CFrame.new(0, 8.2 * s, 0), C(255, 110, 160))
end
function P.Oasis(m, cf, s)
	brick(m, "Water", V(14 * s, 0.3, 10 * s), cf * CFrame.new(0, 0.15, 0), C(70, 190, 230), { material = GLASS, tr = 0.2 })
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		brick(m, "Stone", V(2.2, 0.8, 2.2), cf * CFrame.new(math.cos(a) * 7.6 * s, 0.4, math.sin(a) * 5.6 * s), C(210, 180, 130))
	end
	for _, x in { -1, 1 } do P.Palm(m, cf * CFrame.new(x * 8 * s, 0, x * 3), s * 0.9) end
end
function P.Palm(m, cf, s)
	local TR = C(150, 105, 60)
	for i = 0, 5 do brick(m, "Trunk", V(1.4 * s, 2 * s, 1.4 * s), cf * CFrame.new(i * 0.25 * s, (1 + i * 2) * s, 0), if i % 2 == 0 then TR else C(130, 90, 50)) end
	local top = cf * CFrame.new(1.5 * s, 12.2 * s, 0)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		brick(m, "Leaf", V(1.6 * s, 0.4 * s, 5.5 * s), top * CFrame.Angles(0, a, 0) * CFrame.new(0, -0.4 * s, 2.6 * s) * CFrame.Angles(math.rad(-18), 0, 0), C(70, 170, 60))
	end
	ball(m, "Coconut", 1 * s, top * CFrame.new(0, -0.9 * s, 0.6), C(110, 75, 40))
end
function P.SphinxStatue(m, cf, s)
	local S = C(222, 186, 126)
	brick(m, "Plinth", V(10 * s, 1.5 * s, 16 * s), cf * CFrame.new(0, 0.75 * s, 0), C(200, 166, 110))
	brick(m, "Body", V(7 * s, 4 * s, 11 * s), cf * CFrame.new(0, 3.5 * s, 1 * s), S)
	for _, sd in { -1, 1 } do brick(m, "Paw", V(2 * s, 1.6 * s, 5 * s), cf * CFrame.new(sd * 2.4 * s, 2.3 * s, -6 * s), S) end
	brick(m, "Head", V(4.4 * s, 4.6 * s, 4 * s), cf * CFrame.new(0, 8 * s, -3.4 * s), S)
	for _, sd in { -1, 1 } do brick(m, "Nemes", V(1.2 * s, 5 * s, 3.6 * s), cf * CFrame.new(sd * 2.6 * s, 7 * s, -3 * s), C(40, 80, 190)) end
	brick(m, "Band", V(4.6 * s, 0.6 * s, 4.2 * s), cf * CFrame.new(0, 9.6 * s, -3.4 * s), C(255, 200, 50))
	for _, sd in { -1, 1 } do brick(m, "Eye", V(0.8 * s, 0.6 * s, 0.2), cf * CFrame.new(sd * 1 * s, 8.6 * s, -5.45 * s), C(60, 200, 230), { material = NEON }) end
end
function P.Skull(m, cf, s)
	brick(m, "Skull", V(2.2 * s, 1.8 * s, 2 * s), cf * CFrame.new(0, 0.9 * s, 0), C(240, 234, 218))
	for _, sd in { -1, 1 } do brick(m, "Socket", V(0.6 * s, 0.6 * s, 0.1), cf * CFrame.new(sd * 0.5 * s, 1.1 * s, -1.03 * s), C(40, 30, 30)) end
	brick(m, "Horn", V(4 * s, 0.5 * s, 0.5 * s), cf * CFrame.new(0, 1.9 * s, 0.2), C(240, 234, 218))
end
-- HAUNTED
function P.DeadTree(m, cf, s)
	local W = C(60, 48, 50)
	for i = 0, 4 do brick(m, "Trunk", V((2 - i * 0.25) * s, 2.6 * s, (2 - i * 0.25) * s), cf * CFrame.new(math.sin(i) * 0.3 * s, (1.3 + i * 2.6) * s, 0), W) end
	for i, b in { { -1, 6, 30 }, { 1, 8, -35 }, { -1, 10, 45 }, { 1, 11.5, -20 } } do
		brick(m, "Branch", V(5 * s, 0.6 * s, 0.6 * s), cf * CFrame.new(b[1] * 2.3 * s, b[2] * s, 0) * CFrame.Angles(0, i, math.rad(b[3])), W)
	end
end
function P.Grave(m, cf, s)
	brick(m, "Mound", V(3 * s, 0.6 * s, 5 * s), cf * CFrame.new(0, 0.3 * s, 1.5 * s), C(70, 60, 60))
	brick(m, "Stone", V(2.6 * s, 3.4 * s, 0.6 * s), cf * CFrame.new(0, 1.7 * s, -1 * s), C(140, 140, 155))
	brick(m, "Top", V(2.2 * s, 0.6 * s, 0.6 * s), cf * CFrame.new(0, 3.6 * s, -1 * s), C(140, 140, 155))
	brick(m, "Cross", V(0.3 * s, 1.4 * s, 0.1), cf * CFrame.new(0, 2.2 * s, -1.33 * s), C(90, 90, 100))
end
function P.Pumpkin(m, cf, s)
	brick(m, "Pumpkin", V(3 * s, 2.4 * s, 3 * s), cf * CFrame.new(0, 1.2 * s, 0), C(255, 140, 30))
	brick(m, "Stem", V(0.5 * s, 0.8 * s, 0.5 * s), cf * CFrame.new(0, 2.8 * s, 0), C(70, 120, 50))
	for _, sd in { -1, 1 } do brick(m, "EyeGlow", V(0.6 * s, 0.6 * s, 0.1), cf * CFrame.new(sd * 0.7 * s, 1.5 * s, -1.53 * s), C(255, 230, 80), { material = NEON }) end
	local g = brick(m, "Grin", V(1.8 * s, 0.4 * s, 0.1), cf * CFrame.new(0, 0.8 * s, -1.53 * s), C(255, 230, 80), { material = NEON })
	if s > 1.1 then light(g, C(255, 180, 60), 10) end
end
function P.Mansion(m, cf, s)
	local WALL, ROOF, WIN = C(80, 70, 92), C(60, 30, 80), C(255, 220, 110)
	brick(m, "Base", V(18 * s, 10 * s, 12 * s), cf * CFrame.new(0, 5 * s, 0), WALL)
	brick(m, "Upper", V(14 * s, 7 * s, 10 * s), cf * CFrame.new(0, 13.5 * s, 0), WALL)
	for i = 0, 3 do brick(m, "Roof", V((16 - i * 4) * s, 1.6 * s, (12 - i * 3) * s), cf * CFrame.new(0, (17.8 + i * 1.6) * s, 0), ROOF) end
	brick(m, "Tower", V(4 * s, 22 * s, 4 * s), cf * CFrame.new(8 * s, 11 * s, -4 * s), WALL)
	for i = 0, 2 do brick(m, "Spire", V((4 - i * 1.3) * s, 2 * s, (4 - i * 1.3) * s), cf * CFrame.new(8 * s, (23 + i * 2) * s, -4 * s), ROOF) end
	brick(m, "Door", V(3 * s, 5 * s, 0.4), cf * CFrame.new(0, 2.5 * s, -6.1 * s), C(50, 30, 30))
	for _, x in { -6, -3, 3, 6 } do for _, y in { 4, 13 } do
		if not (y == 4 and math.abs(x) == 3) then brick(m, "Window", V(1.8 * s, 2.4 * s, 0.2), cf * CFrame.new(x * s, y * s, -6.05 * s + (if y == 13 then 1 * s else 0)), WIN, { material = NEON }) end
	end end
	light(m:FindFirstChild("Window"), C(255, 200, 120), 18)
end
function P.Cauldron(m, cf, s)
	cyl(m, "Pot", 3 * s, 4 * s, cf * CFrame.new(0, 1.7 * s, 0), C(40, 40, 45))
	cyl(m, "Brew", 0.3, 3.4 * s, cf * CFrame.new(0, 3.2 * s, 0), C(130, 255, 90), { material = NEON })
	for i = 0, 2 do ball(m, "Bubble", (0.6 + i * 0.2) * s, cf * CFrame.new((i - 1) * s, (3.6 + i * 0.5) * s, (i % 2) * 0.6), C(170, 255, 140), { material = NEON, tr = 0.3 }) end
	for i = 0, 3 do brick(m, "Log", V(0.6 * s, 0.6 * s, 3 * s), cf * CFrame.new(0, 0.3 * s, 0) * CFrame.Angles(0, i * math.pi / 4, 0), C(110, 70, 40)) end
	light(m:FindFirstChild("Brew"), C(130, 255, 90), 14)
end
function P.Fence(m, cf, s)
	for i = -2, 2 do brick(m, "Picket", V(0.5, 3 * s, 0.4), cf * CFrame.new(i * 1.2, 1.5 * s, 0), C(70, 60, 70)) end
	brick(m, "Rail", V(6, 0.4, 0.3), cf * CFrame.new(0, 2 * s, 0.3), C(60, 50, 60))
end
-- REEF
function P.Coral(m, cf, s)
	local cols = { C(255, 110, 130), C(255, 170, 70), C(180, 110, 255), C(80, 220, 200) }
	local col = cols[(math.floor(cf.X + cf.Z) % #cols) + 1]
	brick(m, "Stem", V(1.4 * s, 4 * s, 1.4 * s), cf * CFrame.new(0, 2 * s, 0), col)
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		local h = (3 + (i % 3) * 1.6) * s
		brick(m, "Branch", V(0.9 * s, h, 0.9 * s), cf * CFrame.new(math.cos(a) * 1.4 * s, 3 * s + h / 2, math.sin(a) * 1.4 * s), col)
		ball(m, "Tip", 1.2 * s, cf * CFrame.new(math.cos(a) * 1.4 * s, 3 * s + h, math.sin(a) * 1.4 * s), tint(col, i, 0.3))
	end
end
function P.Clam(m, cf, s)
	brick(m, "Lower", V(4 * s, 1 * s, 3.4 * s), cf * CFrame.new(0, 0.5 * s, 0), C(230, 200, 220))
	brick(m, "Upper", V(4 * s, 0.8 * s, 3.4 * s), cf * CFrame.new(0, 2 * s, 1.2 * s) * CFrame.Angles(math.rad(-35), 0, 0), C(240, 210, 230))
	local p = ball(m, "Pearl", 1.2 * s, cf * CFrame.new(0, 1.6 * s, -0.2), C(255, 250, 255), { material = NEON })
	light(p, C(220, 240, 255), 8)
end
function P.Kelp(m, cf, s)
	local G = C(60, 160, 90)
	for i = 0, 6 do brick(m, "Kelp", V(0.8 * s, 2.2 * s, 0.5 * s), cf * CFrame.new(math.sin(i * 0.9) * 0.6 * s, (1.1 + i * 2.2) * s, 0), tint(G, i, 0.25)) end
	for i = 1, 5, 2 do brick(m, "Leaf", V(1.8 * s, 0.4 * s, 0.4 * s), cf * CFrame.new(math.sin(i * 0.9) * 0.6 * s + 0.9 * s, (1 + i * 2.2) * s, 0), G) end
end
function P.Ship(m, cf, s)
	local W, D = C(130, 85, 50), C(95, 60, 35)
	brick(m, "Hull", V(8 * s, 4 * s, 22 * s), cf * CFrame.new(0, 2 * s, 0) * CFrame.Angles(0, 0, math.rad(12)), W)
	brick(m, "Keel", V(5 * s, 2 * s, 18 * s), cf * CFrame.new(0, 0.4 * s, 0) * CFrame.Angles(0, 0, math.rad(12)), D)
	brick(m, "Deck", V(7 * s, 0.5 * s, 20 * s), cf * CFrame.new(-0.4 * s, 4.1 * s, 0) * CFrame.Angles(0, 0, math.rad(12)), C(160, 115, 70))
	brick(m, "Mast", V(0.9 * s, 16 * s, 0.9 * s), cf * CFrame.new(-1.6 * s, 11 * s, -2 * s) * CFrame.Angles(0, 0, math.rad(12)), D)
	brick(m, "Sail", V(0.2, 7 * s, 8 * s), cf * CFrame.new(-2.3 * s, 12 * s, -2 * s) * CFrame.Angles(0, 0, math.rad(12)), C(235, 225, 200))
	brick(m, "Flag", V(0.2, 1.6 * s, 2.6 * s), cf * CFrame.new(-3.4 * s, 18.5 * s, -1 * s) * CFrame.Angles(0, 0, math.rad(12)), C(30, 30, 35))
	for _, z in { -6, 0, 6 } do brick(m, "Porthole", V(0.2, 1.2 * s, 1.2 * s), cf * CFrame.new(4.1 * s, 2.6 * s, z * s) * CFrame.Angles(0, 0, math.rad(12)), C(90, 230, 255), { material = NEON }) end
	brick(m, "Treasure", V(3 * s, 2 * s, 2 * s), cf * CFrame.new(7 * s, 1 * s, 6 * s), C(140, 90, 40))
	brick(m, "Gold", V(2.6 * s, 0.6 * s, 1.6 * s), cf * CFrame.new(7 * s, 2.2 * s, 6 * s), C(255, 205, 60), { material = NEON })
end
function P.Bubbles(m, cf, s)
	for i = 0, 5 do ball(m, "Bubble", (0.8 + (i % 3) * 0.5) * s, cf * CFrame.new(math.sin(i * 2.1) * s, (1 + i * 2.2) * s, math.cos(i * 1.7) * s), C(200, 240, 255), { tr = 0.55, material = GLASS }) end
end
function P.Starfish(m, cf, s)
	local col = C(255, 140, 80)
	for i = 0, 4 do brick(m, "Arm", V(0.7 * s, 0.4 * s, 2 * s), cf * CFrame.Angles(0, i * math.pi * 2 / 5, 0) * CFrame.new(0, 0.2 * s, -1 * s), col) end
end
-- DINO
function P.Fern(m, cf, s)
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2
		brick(m, "Frond", V(1.2 * s, 0.4 * s, 5 * s), cf * CFrame.Angles(0, a, 0) * CFrame.new(0, 1.4 * s, -2.2 * s) * CFrame.Angles(math.rad(30), 0, 0), tint(C(60, 150, 60), i, 0.25))
	end
end
function P.TreeFern(m, cf, s)
	local TR = C(110, 80, 50)
	for i = 0, 4 do brick(m, "Trunk", V(1.6 * s, 2.4 * s, 1.6 * s), cf * CFrame.new(0, (1.2 + i * 2.4) * s, 0), tint(TR, i)) end
	local top = cf * CFrame.new(0, 12 * s, 0)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		brick(m, "Frond", V(1.6 * s, 0.4 * s, 7 * s), top * CFrame.Angles(0, a, 0) * CFrame.new(0, -0.6 * s, 3.2 * s) * CFrame.Angles(math.rad(-22), 0, 0), C(70, 150, 60))
	end
end
function P.Ribcage(m, cf, s)
	local BONE = C(240, 232, 212)
	brick(m, "Spine", V(1.2 * s, 1.2 * s, 18 * s), cf * CFrame.new(0, 7 * s, 0), BONE)
	for i = -3, 3 do
		for _, sd in { -1, 1 } do
			brick(m, "Rib", V(0.8 * s, 7.5 * s, 0.8 * s), cf * CFrame.new(sd * 3 * s, 3.7 * s, i * 2.4 * s) * CFrame.Angles(0, 0, sd * math.rad(-22)), BONE)
		end
	end
	brick(m, "Skull", V(4 * s, 3.6 * s, 6 * s), cf * CFrame.new(0, 5 * s, -12 * s) * CFrame.Angles(math.rad(-20), 0, 0), BONE)
	for _, sd in { -1, 1 } do brick(m, "Socket", V(1 * s, 1 * s, 0.2), cf * CFrame.new(sd * 1 * s, 6 * s, -14.7 * s), C(50, 40, 40)) end
end
function P.Nest(m, cf, s)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		brick(m, "Twig", V(3 * s, 1 * s, 1 * s), cf * CFrame.new(math.cos(a) * 3 * s, 0.6 * s, math.sin(a) * 3 * s) * CFrame.Angles(0, -a + math.pi / 2, 0), tint(C(140, 100, 60), i, 0.25))
	end
	for i, c in { C(250, 240, 220), C(170, 230, 160), C(250, 200, 160) } do
		ball(m, "Egg", 2 * s, cf * CFrame.new((i - 2) * 1.6 * s, 1.2 * s, (i % 2) * 0.8 * s), c)
	end
end
function P.MiniVolcano(m, cf, s, lava)
	local R = C(90, 70, 60)
	for i = 0, 5 do brick(m, "Cone", V((20 - i * 3.2) * s, 2.4 * s, (20 - i * 3.2) * s), cf * CFrame.new(0, (1.2 + i * 2.4) * s, 0) * CFrame.Angles(0, i * 0.3, 0), tint(R, i, 0.2)) end
	local top = brick(m, "Lava", V(3.4 * s, 0.6 * s, 3.4 * s), cf * CFrame.new(0, 14.6 * s, 0), lava or C(255, 110, 20), { material = NEON })
	for i = 0, 3 do brick(m, "Flow", V(1.2 * s, 0.3, (4 + i * 2) * s), cf * CFrame.new(0, (13.4 - i * 2.6) * s, -(2.4 + i * 1.7) * s) * CFrame.Angles(math.rad(-40), 0, 0), lava or C(255, 110, 20), { material = NEON }) end
	light(top, C(255, 130, 40), 20)
end
function P.TarPit(m, cf, s)
	brick(m, "Tar", V(9 * s, 0.3, 7 * s), cf * CFrame.new(0, 0.15, 0), C(25, 22, 28))
	for i = 0, 2 do ball(m, "Bubble", 1 * s, cf * CFrame.new((i - 1) * 2.4 * s, 0.4, (i % 2) * 1.5), C(40, 35, 45)) end
	brick(m, "Bone", V(3 * s, 0.6 * s, 0.6 * s), cf * CFrame.new(2 * s, 0.4, -2 * s) * CFrame.Angles(0, 0.6, 0), C(240, 232, 212))
end
-- CIRCUS
function P.BigTop(m, cf, s)
	local R, W = C(235, 50, 70), C(255, 250, 250)
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		brick(m, "Wall", V(4.4 * s, 9 * s, 0.8 * s), cf * CFrame.Angles(0, a, 0) * CFrame.new(0, 4.5 * s, -8 * s), if i % 2 == 0 then R else W)
	end
	for i = 0, 4 do cyl(m, "Roof", 2 * s, (18 - i * 3.8) * s, cf * CFrame.new(0, (10 + i * 2) * s, 0), if i % 2 == 0 then R else W) end
	brick(m, "Pole", V(0.4, 4 * s, 0.4), cf * CFrame.new(0, 21 * s, 0), C(255, 205, 60))
	brick(m, "Flag", V(0.1, 1.4 * s, 2.4 * s), cf * CFrame.new(0, 22.3 * s, 1.2 * s), C(255, 205, 60), { material = NEON })
	brick(m, "Door", V(4 * s, 6 * s, 0.3), cf * CFrame.new(0, 3 * s, -8.45 * s), C(60, 20, 40))
	for i = 0, 7 do ball(m, "Bulb", 0.6, cf * CFrame.Angles(0, i / 8 * math.pi * 2, 0) * CFrame.new(0, 9.4 * s, -8.6 * s), C(255, 240, 150), { material = NEON }) end
end
function P.Balloons(m, cf, s)
	local cols = { C(255, 80, 90), C(90, 180, 255), C(255, 230, 70), C(150, 230, 120), C(220, 120, 255) }
	brick(m, "Weight", V(1, 0.6, 1), cf * CFrame.new(0, 0.3, 0), C(80, 80, 90))
	for i, c in cols do
		local off = V(math.sin(i * 1.3) * 2 * s, (9 + (i % 3) * 1.6) * s, math.cos(i * 1.3) * 2 * s)
		brick(m, "String", V(0.08, off.Y, 0.08), cf * CFrame.new(off.X / 2, off.Y / 2, off.Z / 2), C(240, 240, 240))
		ball(m, "Balloon", 2.4 * s, cf * CFrame.new(off), c)
	end
end
function P.CandyCane(m, cf, s)
	for i = 0, 9 do brick(m, "Cane", V(1.4 * s, 1.2 * s, 1.4 * s), cf * CFrame.new(0, (0.6 + i * 1.2) * s, 0), if i % 2 == 0 then C(240, 40, 60) else C(255, 255, 255)) end
	for i = 0, 3 do
		local a = i / 3 * math.pi
		brick(m, "Hook", V(1.4 * s, 1.4 * s, 1.4 * s), cf * CFrame.new((1.4 - math.cos(a) * 1.4) * s, (12 + math.sin(a) * 1.4) * s, 0), if i % 2 == 0 then C(255, 255, 255) else C(240, 40, 60))
	end
end
function P.Lollipop(m, cf, s)
	brick(m, "Stick", V(0.5 * s, 7 * s, 0.5 * s), cf * CFrame.new(0, 3.5 * s, 0), C(255, 255, 255))
	local cols = { C(255, 90, 160), C(120, 220, 255), C(255, 230, 80) }
	cyl(m, "Candy", 0.8 * s, 5 * s, cf * CFrame.new(0, 9 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), cols[(math.floor(cf.X) % 3) + 1])
	cyl(m, "Swirl", 0.9 * s, 2.4 * s, cf * CFrame.new(0, 9 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), C(255, 255, 255))
end
function P.Carousel(m, cf, s)
	cyl(m, "Base", 1 * s, 16 * s, cf * CFrame.new(0, 0.5 * s, 0), C(255, 220, 240))
	cyl(m, "Pole", 10 * s, 1.4 * s, cf * CFrame.new(0, 6 * s, 0), C(255, 205, 60))
	for i = 0, 2 do cyl(m, "Roof", 1.4 * s, (17 - i * 5) * s, cf * CFrame.new(0, (11.2 + i * 1.4) * s, 0), if i % 2 == 0 then C(240, 60, 100) else C(255, 255, 255)) end
	ball(m, "Topper", 1.6 * s, cf * CFrame.new(0, 15 * s, 0), C(255, 205, 60), { material = NEON })
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local at = cf * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -6 * s)
		brick(m, "Rod", V(0.3, 10 * s, 0.3), at * CFrame.new(0, 6 * s, 0), C(255, 205, 60))
		local col = ({ C(255, 255, 255), C(255, 180, 220), C(170, 220, 255) })[i % 3 + 1]
		brick(m, "Horse", V(1.2 * s, 1.6 * s, 3.2 * s), at * CFrame.new(0, (3.8 + (i % 2)) * s, 0), col)
		brick(m, "HorseHead", V(1 * s, 1.8 * s, 1.2 * s), at * CFrame.new(0, (5 + (i % 2)) * s, -1.6 * s), col)
	end
end
function P.FerrisWheel(m, cf, s)
	local F = C(240, 240, 250)
	for _, sd in { -1, 1 } do
		brick(m, "Leg", V(1 * s, 15 * s, 1 * s), cf * CFrame.new(sd * 3 * s, 7 * s, -2 * s) * CFrame.Angles(math.rad(-12), 0, 0), F)
		brick(m, "Leg", V(1 * s, 15 * s, 1 * s), cf * CFrame.new(sd * 3 * s, 7 * s, 2 * s) * CFrame.Angles(math.rad(12), 0, 0), F)
	end
	local hub = cf * CFrame.new(0, 14 * s, 0)
	cyl(m, "Axle", 7 * s, 1.4 * s, hub * CFrame.Angles(0, 0, math.rad(90)), C(255, 205, 60))
	local cols = { C(255, 80, 90), C(90, 180, 255), C(255, 230, 70), C(150, 230, 120), C(220, 120, 255), C(255, 150, 60) }
	for i = 0, 17 do
		local a = i / 18 * math.pi * 2
		brick(m, "Rim", V(1, 0.8 * s, 3.4 * s), hub * CFrame.Angles(a, 0, 0) * CFrame.new(0, 0, -10.5 * s), C(255, 120, 200))
		if i % 3 == 0 then
			brick(m, "Spoke", V(0.4, 0.4, 10 * s), hub * CFrame.Angles(a, 0, 0) * CFrame.new(0, 0, -5 * s), F)
			local p = hub * CFrame.Angles(a, 0, 0) * CFrame.new(0, 0, -10.5 * s)
			brick(m, "Cabin", V(2.6 * s, 2.2 * s, 2.2 * s), CFrame.new(p.Position - V(0, 1.4 * s, 0)) * (cf - cf.Position), cols[i / 3 + 1])
			ball(m, "Bulb", 0.6, p, C(255, 240, 150), { material = NEON })
		end
	end
end
function P.GiftBox(m, cf, s)
	local c = ({ C(120, 200, 255), C(255, 130, 190), C(150, 230, 120) })[(math.floor(cf.Z) % 3) + 1]
	brick(m, "Box", V(2.4 * s, 2.4 * s, 2.4 * s), cf * CFrame.new(0, 1.2 * s, 0), c)
	brick(m, "Ribbon", V(2.5 * s, 2.5 * s, 0.5 * s), cf * CFrame.new(0, 1.2 * s, 0), C(255, 230, 80))
	brick(m, "Ribbon", V(0.5 * s, 2.5 * s, 2.5 * s), cf * CFrame.new(0, 1.2 * s, 0), C(255, 230, 80))
end
-- VOLCANO
function P.Obsidian(m, cf, s)
	for i = 0, 3 do brick(m, "Shard", V((2.4 - i * 0.5) * s, (4 - i * 0.6) * s, (2 - i * 0.4) * s), cf * CFrame.new(0, (2 + i * 3) * s, 0) * CFrame.Angles(0, i * 0.5, math.rad(6 * i)), C(35, 30, 45)) end
	brick(m, "Glow", V(0.4 * s, 5 * s, 0.3), cf * CFrame.new(0.8 * s, 4 * s, -1 * s), C(255, 110, 20), { material = NEON })
end
function P.LavaPool(m, cf, s)
	local l = brick(m, "Lava", V(10 * s, 0.4, 8 * s), cf * CFrame.new(0, 0.2, 0), C(255, 110, 20), { material = NEON })
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		brick(m, "Crust", V(3 * s, 1 * s, 2 * s), cf * CFrame.new(math.cos(a) * 5.6 * s, 0.5 * s, math.sin(a) * 4.6 * s) * CFrame.Angles(0, -a, 0), C(40, 32, 36))
	end
	light(l, C(255, 120, 40), 16)
end
function P.Forge(m, cf, s)
	local ST, D = C(80, 70, 70), C(45, 40, 45)
	brick(m, "Base", V(12 * s, 6 * s, 9 * s), cf * CFrame.new(0, 3 * s, 0), ST)
	brick(m, "Mouth", V(5 * s, 3.4 * s, 0.4), cf * CFrame.new(0, 2.6 * s, -4.6 * s), C(255, 120, 30), { material = NEON })
	brick(m, "Chimney", V(3.4 * s, 12 * s, 3.4 * s), cf * CFrame.new(3.6 * s, 12 * s, 2 * s), ST)
	brick(m, "Smoke", V(2.6 * s, 2.6 * s, 2.6 * s), cf * CFrame.new(3.6 * s, 19.5 * s, 2 * s), C(110, 105, 110), { tr = 0.4 })
	brick(m, "Anvil", V(3 * s, 1.2 * s, 1.4 * s), cf * CFrame.new(-6 * s, 2.4 * s, -7 * s), D)
	brick(m, "AnvilFoot", V(1.4 * s, 1.8 * s, 1.2 * s), cf * CFrame.new(-6 * s, 0.9 * s, -7 * s), D)
	brick(m, "Hot", V(1.6 * s, 0.3, 0.6 * s), cf * CFrame.new(-6 * s, 3.1 * s, -7 * s), C(255, 160, 40), { material = NEON })
	light(m:FindFirstChild("Mouth"), C(255, 130, 40), 20)
end
function P.Brazier(m, cf, s)
	brick(m, "Pillar", V(1.6 * s, 5 * s, 1.6 * s), cf * CFrame.new(0, 2.5 * s, 0), C(60, 55, 60))
	brick(m, "Bowl", V(3 * s, 1 * s, 3 * s), cf * CFrame.new(0, 5.5 * s, 0), C(40, 35, 40))
	local f = brick(m, "Fire", V(1.8 * s, 1.8 * s, 1.8 * s), cf * CFrame.new(0, 6.9 * s, 0) * CFrame.Angles(0, 0.7, 0), C(255, 130, 30), { material = NEON })
	brick(m, "FireTop", V(1 * s, 1.2 * s, 1 * s), cf * CFrame.new(0, 8.2 * s, 0), C(255, 220, 80), { material = NEON })
	light(f, C(255, 140, 50), 12)
end
-- SAKURA
function P.Cherry(m, cf, s)
	local TR = C(110, 70, 60)
	for i = 0, 3 do brick(m, "Trunk", V(1.8 * s, 2.6 * s, 1.8 * s), cf * CFrame.new(math.sin(i * 0.8) * 0.5 * s, (1.3 + i * 2.6) * s, 0), TR) end
	for i, b in { { 0, 12, 0, 9 }, { -4, 11, 2, 6 }, { 4, 11, -2, 6 }, { 1, 14, -3, 5 }, { -2, 13.5, 3, 5 } } do
		brick(m, "Blossom", V(b[4] * s, b[4] * 0.6 * s, b[4] * s), cf * CFrame.new(b[1] * s, b[2] * s, b[3] * s), tint(C(255, 175, 205), i, 0.2))
	end
	for i = 0, 3 do brick(m, "Petal", V(0.8, 0.1, 0.8), cf * CFrame.new(math.sin(i * 2) * 5 * s, 0.05, math.cos(i * 2) * 5 * s), C(255, 190, 215)) end
end
function P.Pagoda(m, cf, s)
	local RED, ROOF, W = C(200, 40, 45), C(50, 45, 55), C(250, 240, 230)
	for i = 0, 3 do
		local w = (12 - i * 2.4) * s
		local y = i * 5.4 * s
		brick(m, "Floor", V(w * 0.75, 4 * s, w * 0.75), cf * CFrame.new(0, y + 2 * s, 0), if i == 0 then W else RED)
		brick(m, "Roof", V(w + 2 * s, 0.8 * s, w + 2 * s), cf * CFrame.new(0, y + 4.4 * s, 0), ROOF)
		for _, c in { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do brick(m, "Tip", V(0.8 * s, 0.8 * s, 0.8 * s), cf * CFrame.new(c[1] * (w / 2 + 0.8 * s), y + 5 * s, c[2] * (w / 2 + 0.8 * s)), C(255, 205, 60)) end
	end
	brick(m, "Spire", V(0.6 * s, 5 * s, 0.6 * s), cf * CFrame.new(0, 24 * s, 0), C(255, 205, 60))
	brick(m, "Door", V(2.6 * s, 3.4 * s, 0.3), cf * CFrame.new(0, 1.7 * s, -4.6 * s), RED)
end
function P.Torii(m, cf, s)
	local RED = C(215, 40, 40)
	for _, sd in { -1, 1 } do
		brick(m, "Pillar", V(1.4 * s, 12 * s, 1.4 * s), cf * CFrame.new(sd * 5 * s, 6 * s, 0), RED)
		brick(m, "Foot", V(1.8 * s, 1 * s, 1.8 * s), cf * CFrame.new(sd * 5 * s, 0.5 * s, 0), C(40, 35, 40))
	end
	brick(m, "Beam", V(13 * s, 1 * s, 1.2 * s), cf * CFrame.new(0, 9.6 * s, 0), RED)
	brick(m, "Top", V(16 * s, 1.2 * s, 1.8 * s), cf * CFrame.new(0, 12.4 * s, 0), C(35, 30, 35))
	brick(m, "TopRed", V(15 * s, 0.8 * s, 1.5 * s), cf * CFrame.new(0, 11.5 * s, 0), RED)
end
function P.StoneLantern(m, cf, s)
	local G = C(150, 150, 160)
	brick(m, "Base", V(2.4 * s, 0.8 * s, 2.4 * s), cf * CFrame.new(0, 0.4 * s, 0), G)
	brick(m, "Post", V(1 * s, 3 * s, 1 * s), cf * CFrame.new(0, 2.3 * s, 0), G)
	brick(m, "Box", V(2 * s, 1.6 * s, 2 * s), cf * CFrame.new(0, 4.6 * s, 0), G)
	local l = brick(m, "Light", V(1.4 * s, 1 * s, 2.1 * s), cf * CFrame.new(0, 4.6 * s, 0), C(255, 220, 140), { material = NEON })
	brick(m, "Roof", V(3.2 * s, 0.6 * s, 3.2 * s), cf * CFrame.new(0, 5.7 * s, 0), G)
	brick(m, "Knob", V(0.8 * s, 0.8 * s, 0.8 * s), cf * CFrame.new(0, 6.4 * s, 0), G)
	light(l, C(255, 210, 140), 10)
end
function P.KoiPond(m, cf, s)
	brick(m, "Water", V(14 * s, 0.3, 10 * s), cf * CFrame.new(0, 0.15, 0), C(80, 170, 220), { material = GLASS, tr = 0.15 })
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		brick(m, "Stone", V(2, 0.9, 2), cf * CFrame.new(math.cos(a) * 7.4 * s, 0.45, math.sin(a) * 5.4 * s), C(140, 140, 150))
	end
	for i, c in { C(255, 130, 40), C(255, 255, 255), C(255, 90, 60) } do
		brick(m, "Koi", V(0.8, 0.3, 2), cf * CFrame.new((i - 2) * 3 * s, 0.35, (i % 2) * 2 - 1) * CFrame.Angles(0, i, 0), c)
	end
	brick(m, "LilyPad", V(1.8, 0.1, 1.8), cf * CFrame.new(3 * s, 0.32, -2 * s), C(90, 180, 80))
end
function P.Bamboo(m, cf, s)
	for k = 0, 2 do
		local x, z = (k - 1) * 1.2, (k % 2) * 0.8
		for i = 0, 5 do brick(m, "Cane", V(0.7, 1.8 * s, 0.7), cf * CFrame.new(x, (0.9 + i * 1.9) * s, z), if i % 2 == 0 then C(130, 190, 80) else C(110, 170, 70)) end
		brick(m, "Leaf", V(2, 0.2, 0.6), cf * CFrame.new(x + 1, (9 + k) * s, z), C(90, 170, 70))
	end
end
-- COSMIC
function P.Planet(m, cf, s)
	local cols = { C(240, 160, 80), C(120, 200, 255), C(200, 120, 255), C(255, 120, 150) }
	local col = cols[(math.floor(math.abs(cf.X + cf.Z)) % #cols) + 1]
	brick(m, "Post", V(0.6, 8 * s, 0.6), cf * CFrame.new(0, 4 * s, 0), C(120, 110, 160))
	local core = cf * CFrame.new(0, 12 * s, 0)
	ball(m, "Planet", 8 * s, core, col)
	cyl(m, "Band", 1.2 * s, 8.2 * s, core * CFrame.new(0, 1 * s, 0), tint(col, 3, 0.4))
	for i = 0, 17 do
		local a = i / 18 * math.pi * 2
		brick(m, "Ring", V(2.4 * s, 0.3, 1.4 * s), core * CFrame.Angles(math.rad(18), 0, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -7.2 * s), C(240, 230, 190), { material = NEON })
	end
end
function P.Rocket(m, cf, s)
	local W, R = C(240, 240, 245), C(230, 50, 60)
	for i = 0, 4 do cyl(m, "Body", 3 * s, 4.4 * s, cf * CFrame.new(0, (3 + i * 3) * s, 0), if i == 2 then R else W) end
	for i = 0, 2 do cyl(m, "Nose", 1.3 * s, (3.6 - i * 1.2) * s, cf * CFrame.new(0, (17 + i * 1.3) * s, 0), R) end
	for i = 0, 3 do brick(m, "Fin", V(0.4 * s, 4 * s, 3 * s), cf * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 3 * s, -2.8 * s), R) end
	ball(m, "Window", 2 * s, cf * CFrame.new(0, 11 * s, -2 * s), C(120, 220, 255), { material = NEON })
	local f = brick(m, "Flame", V(2.4 * s, 2 * s, 2.4 * s), cf * CFrame.new(0, 0.6 * s, 0), C(120, 220, 255), { material = NEON, tr = 0.2 })
	light(f, C(120, 220, 255), 14)
end
function P.Dome(m, cf, s)
	cyl(m, "Base", 1.2 * s, 14 * s, cf * CFrame.new(0, 0.6 * s, 0), C(180, 185, 200))
	ball(m, "Glass", 13 * s, cf * CFrame.new(0, 1.2 * s, 0), C(170, 220, 255), { material = GLASS, tr = 0.55 })
	for i = 0, 2 do P.Crystal(m, cf * CFrame.new((i - 1) * 3 * s, 1.2 * s, (i % 2) * 2), 0.6 * s) end
end
function P.Crystal(m, cf, s)
	local col = ({ C(190, 110, 255), C(110, 220, 255), C(255, 120, 220) })[(math.floor(math.abs(cf.Z)) % 3) + 1]
	for i, c in { { 0, 0, 5, 0 }, { 1.2, 0.6, 3.4, 25 }, { -1.1, -0.5, 3, -25 } } do
		brick(m, "Crystal", V(1.4 * s, c[3] * s, 1.4 * s), cf * CFrame.new(c[1] * s, c[3] * s / 2, c[2] * s) * CFrame.Angles(0, 0.8, math.rad(c[4])), col, { material = NEON, tr = 0.1 })
	end
end
function P.StarPost(m, cf, s)
	brick(m, "Post", V(0.5, 5 * s, 0.5), cf * CFrame.new(0, 2.5 * s, 0), C(120, 110, 160))
	local core = cf * CFrame.new(0, 6 * s, 0)
	for i = 0, 4 do brick(m, "Point", V(0.8 * s, 2 * s, 0.4), core * CFrame.Angles(0, 0, i * math.pi * 2 / 5) * CFrame.new(0, 1 * s, 0), C(255, 235, 120), { material = NEON }) end
end
function P.Dish(m, cf, s)
	brick(m, "Base", V(3 * s, 3 * s, 3 * s), cf * CFrame.new(0, 1.5 * s, 0), C(180, 185, 200))
	cyl(m, "Dish", 0.8 * s, 9 * s, cf * CFrame.new(0, 6 * s, 0) * CFrame.Angles(math.rad(-40), 0, 0), C(230, 232, 240))
	brick(m, "Arm", V(0.4, 4 * s, 0.4), cf * CFrame.new(0, 7.6 * s, -1.3 * s) * CFrame.Angles(math.rad(-40), 0, 0), C(150, 150, 165))
	ball(m, "Beacon", 0.9 * s, cf * CFrame.new(0, 9.2 * s, -2.6 * s), C(255, 80, 80), { material = NEON })
end
-- CELESTIAL
function P.Cloud(m, cf, s)
	for i, b in { { 0, 2, 0, 5 }, { -3, 1.6, 1, 4 }, { 3, 1.6, -1, 4 }, { 1, 3.4, 1, 3.6 }, { -1.5, 1.4, -2, 3.4 } } do
		ball(m, "Puff", b[4] * s, cf * CFrame.new(b[1] * s, b[2] * s, b[3] * s), C(250, 252, 255))
	end
end
function P.RainbowArch(m, cf, s)
	local cols = { C(255, 80, 80), C(255, 160, 50), C(255, 230, 60), C(90, 220, 90), C(80, 170, 255), C(170, 100, 240) }
	for k, c in cols do
		local r = (13 - k * 1.2) * s
		for i = 0, 11 do
			local a = i / 11 * math.pi
			brick(m, "Band", V(1.3 * s, 1.3 * s, 1.6 * s), cf * CFrame.new(math.cos(a) * r, math.sin(a) * r, 0) * CFrame.Angles(0, 0, a), c)
		end
	end
	P.Cloud(m, cf * CFrame.new(12 * s, 0, 0), 0.9 * s)
	P.Cloud(m, cf * CFrame.new(-12 * s, 0, 0), 0.9 * s)
end
function P.GoldGate(m, cf, s)
	local G = C(255, 205, 70)
	for _, sd in { -1, 1 } do
		brick(m, "Pillar", V(2 * s, 14 * s, 2 * s), cf * CFrame.new(sd * 6 * s, 7 * s, 0), C(250, 248, 240))
		brick(m, "Cap", V(2.8 * s, 1 * s, 2.8 * s), cf * CFrame.new(sd * 6 * s, 14.5 * s, 0), G)
		ball(m, "Orb", 1.6 * s, cf * CFrame.new(sd * 6 * s, 15.8 * s, 0), G, { material = NEON })
	end
	for i = 0, 8 do
		local a = i / 8 * math.pi
		brick(m, "Arch", V(1.8 * s, 1 * s, 1 * s), cf * CFrame.new(math.cos(a) * 6 * s, 14 * s + math.sin(a) * 3 * s, 0) * CFrame.Angles(0, 0, a + math.pi / 2), G)
	end
	for i = -4, 4 do brick(m, "Bar", V(0.3, 12 * s, 0.3), cf * CFrame.new(i * 1.1 * s, 6 * s, 0), G) end
end
function P.HaloPillar(m, cf, s)
	brick(m, "Base", V(3 * s, 1 * s, 3 * s), cf * CFrame.new(0, 0.5 * s, 0), C(240, 238, 230))
	cyl(m, "Column", 9 * s, 2 * s, cf * CFrame.new(0, 5.5 * s, 0), C(250, 248, 240))
	brick(m, "Top", V(3 * s, 1 * s, 3 * s), cf * CFrame.new(0, 10.5 * s, 0), C(240, 238, 230))
	local h = cf * CFrame.new(0, 13 * s, 0)
	for i = 0, 11 do brick(m, "Halo", V(1 * s, 0.3, 0.4), h * CFrame.Angles(0, i / 12 * math.pi * 2, 0) * CFrame.new(0, 0, -1.8 * s), C(255, 225, 90), { material = NEON }) end
	light(m:FindFirstChild("Halo"), C(255, 230, 140), 12)
end
function P.Fountain(m, cf, s)
	local G = C(255, 205, 70)
	cyl(m, "Basin", 1.4 * s, 12 * s, cf * CFrame.new(0, 0.7 * s, 0), C(250, 248, 240))
	cyl(m, "Water", 0.3, 10.6 * s, cf * CFrame.new(0, 1.3 * s, 0), C(150, 220, 255), { material = GLASS, tr = 0.2 })
	cyl(m, "Stem", 5 * s, 1.6 * s, cf * CFrame.new(0, 3.5 * s, 0), G)
	cyl(m, "Bowl", 0.8 * s, 5 * s, cf * CFrame.new(0, 6.2 * s, 0), G)
	ball(m, "Spray", 2 * s, cf * CFrame.new(0, 7.6 * s, 0), C(200, 240, 255), { material = NEON, tr = 0.3 })
end
function P.Harp(m, cf, s)
	local G = C(255, 205, 70)
	brick(m, "Base", V(3 * s, 0.8 * s, 1.4 * s), cf * CFrame.new(0, 0.4 * s, 0), G)
	brick(m, "Pillar", V(0.8 * s, 7 * s, 0.8 * s), cf * CFrame.new(-1.2 * s, 4 * s, 0), G)
	brick(m, "Neck", V(4 * s, 0.8 * s, 0.8 * s), cf * CFrame.new(0.4 * s, 7.2 * s, 0) * CFrame.Angles(0, 0, math.rad(-15)), G)
	for i = 0, 4 do brick(m, "String", V(0.08, (5.5 - i * 0.6) * s, 0.08), cf * CFrame.new((-0.6 + i * 0.6) * s, (3.6 + 0.1 * i) * s, 0), C(255, 250, 220), { material = NEON }) end
end

-- per theme: big props (ring at r 70-82, ~12) and small props (r 62-86, ~26)
local DECOR = {
	Desert = { big = { "Pyramid", "Obelisk", "SphinxStatue", "Oasis", "Pyramid", "Palm", "Obelisk", "Palm" }, small = { "Cactus", "Cactus", "Skull", "Palm" } },
	Haunted = { big = { "Mansion", "DeadTree", "Cauldron", "DeadTree", "DeadTree" }, small = { "Grave", "Grave", "Pumpkin", "Fence", "Pumpkin" } },
	Reef = { big = { "Ship", "Coral", "Kelp", "Coral", "Bubbles", "Coral" }, small = { "Clam", "Starfish", "Kelp", "Coral", "Bubbles" } },
	Dino = { big = { "MiniVolcano", "Ribcage", "TreeFern", "TreeFern", "Nest", "TreeFern" }, small = { "Fern", "Fern", "TarPit", "Nest" } },
	Circus = { big = { "BigTop", "FerrisWheel", "Carousel", "Balloons", "CandyCane", "Lollipop" }, small = { "Balloons", "CandyCane", "Lollipop", "GiftBox" } },
	Volcano = { big = { "MiniVolcano", "Forge", "Obsidian", "LavaPool", "Obsidian", "Brazier" }, small = { "Brazier", "Obsidian", "LavaPool" } },
	Sakura = { big = { "Pagoda", "Torii", "Cherry", "KoiPond", "Cherry", "Cherry" }, small = { "StoneLantern", "Bamboo", "Cherry", "StoneLantern" } },
	Cosmic = { big = { "Rocket", "Planet", "Dome", "Planet", "Dish", "Crystal" }, small = { "Crystal", "StarPost", "Crystal" } },
	Celestial = { big = { "RainbowArch", "GoldGate", "Fountain", "HaloPillar", "Cloud", "HaloPillar" }, small = { "Cloud", "Harp", "HaloPillar", "Cloud" } },
}

---------------------------------------------------------------- helpers
local function angOf(v: Vector3): number return math.atan2(v.X, v.Z) end
local function angDiff(a, b) return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi) end
local function at(hub: Vector3, a: number, r: number, y: number?): Vector3
	return V(hub.X + math.sin(a) * r, y or hub.Y, hub.Z + math.cos(a) * r)
end

local function moveTo(objs: { Instance }, parent: Instance, from: CFrame, to: CFrame)
	local m = Instance.new("Model")
	m.Name = "_move"
	for _, o in objs do o.Parent = m end
	m.WorldPivot = from
	m:PivotTo(to)
	for _, o in m:GetChildren() do o.Parent = parent end
	m:Destroy()
end

-- the step-pad template (one PadTop and its PadDirt pieces, relative to the top)
local function padTemplate()
	local pads = workspace.Map.Future.SpiralSteps.StepPads
	local top
	for _, p in pads:GetDescendants() do if p.Name == "PadTop" and p:IsA("BasePart") then top = p break end end
	local parts = { { part = top, rel = CFrame.identity } }
	for _, p in pads:GetDescendants() do
		if p.Name == "PadDirt" and p:IsA("BasePart") then
			local d = p.Position - top.Position
			if V(d.X, 0, d.Z).Magnitude < 4 and d.Y < 0 and d.Y > -10 then table.insert(parts, { part = p, rel = top.CFrame:ToObjectSpace(p.CFrame) }) end
		end
	end
	return parts
end

local function buildPath(folder: Instance, fromHub: Vector3, toHub: Vector3, T, islet: Model, pad)
	local path = model(folder, "Path")
	local d = V(toHub.X - fromHub.X, 0, toHub.Z - fromHub.Z).Unit
	local S = V(fromHub.X, 0, fromHub.Z) + d * 100
	local E = V(toHub.X, 0, toHub.Z) - d * 100
	local L = (E - S).Magnitude
	local n = math.max(2, math.floor(L / 9 + 0.5) + 1)
	local fromTop, toTop = fromHub.Y - 0.06, toHub.Y - 0.06
	local rise = (toTop - fromTop) / (n + 1)
	local isletAt = {}
	if n > 14 then isletAt[math.floor(n * 0.28)] = true isletAt[math.floor(n * 0.5)] = true isletAt[math.floor(n * 0.72)] = true end
	local skip = {}
	for k in isletAt do skip[k - 1] = true skip[k + 1] = true end
	local pts = {}
	local yaw = CFrame.Angles(0, angOf(d), 0)
	local padH = pad[1].part.Size.Y
	for i = 0, n - 1 do
		local p = S + (E - S) * (i / (n - 1))
		local top = fromTop + rise * (i + 1)
		table.insert(pts, V(p.X, top, p.Z))
		if isletAt[i] then
			local c = islet:Clone()
			local cf, sz = c:GetBoundingBox()
			local topY = -math.huge
			for _, x in c:GetDescendants() do
				if x:IsA("BasePart") and (x.Name == "GrassTop" or x.Name == "Floor") and x.Transparency < 1 then topY = math.max(topY, x.Position.Y + x.Size.Y / 2) end
			end
			if topY == -math.huge then topY = cf.Y + sz.Y / 2 end
			c:PivotTo(CFrame.new(V(p.X, c:GetPivot().Y + (top - topY), p.Z)) * yaw)
			recolor(c, T)
			c.Parent = path
		elseif not skip[i] then
			local cf = CFrame.new(p.X, top - padH / 2, p.Z) * yaw
			for _, piece in pad do
				local q = piece.part:Clone()
				q.CFrame = cf * piece.rel
				q.Color = tint(if piece.part.Name == "PadTop" then T.pad else T.dirt, i * 2.3 + q.Position.Y)
				q.Parent = path
			end
		end
	end
	return pts
end

local function buildRim(folder, hub, T, gaps, bankTpl, bankRel)
	local rim = model(folder, "Rim")
	local N = 110
	for i = 0, N - 1 do
		local a = i / N * math.pi * 2
		local open = false
		for _, g in gaps do if angDiff(a, g) < math.rad(5.5) then open = true end end
		if open then continue end
		local b = bankTpl:Clone()
		b.CFrame = CFrame.new(hub.X, hub.Y - 0.06, hub.Z) * CFrame.Angles(0, a, 0) * bankRel
		b.Color = if T.stripes and i % 2 == 0 then T.stripes else tint(T.rim, i * 1.9)
		b.Material = PLASTIC
		b.TopSurface = Enum.SurfaceType.Studs
		b.Parent = rim
	end
end

local function decorate(folder, hub, theme, entryA, exitA, avoid)
	local T = THEMES[theme]
	local deco = model(folder, theme .. "Decor")
	local D = DECOR[theme]
	local rng = Random.new(#theme * 7919 + math.floor(hub.Y))
	local placed = {}
	local function free(a, r, rad)
		if angDiff(a, entryA) < math.rad(32) then return false end
		if exitA and angDiff(a, exitA) < math.rad(16) then return false end
		local p = at(hub, a, r)
		for _, q in placed do if (V(p.X, 0, p.Z) - V(q.p.X, 0, q.p.Z)).Magnitude < rad + q.rad then return false end end
		for _, box in avoid do if (V(p.X, 0, p.Z) - box.c).Magnitude < rad + box.r then return false end end
		return true
	end
	local function put(kind, a, r, s, rad)
		local p = at(hub, a, r, hub.Y - 0.06)
		local face = CFrame.new(p) * CFrame.Angles(0, a + math.pi, 0) -- front faces the middle
		local m = model(deco, kind)
		P[kind](m, face, s)
		table.insert(placed, { p = p, rad = rad })
	end
	-- big props round the edge
	local nBig = 11
	for i = 0, nBig - 1 do
		local kind = D.big[i % #D.big + 1]
		for _ = 1, 12 do
			local a = (i + rng:NextNumber(-0.3, 0.3)) / nBig * math.pi * 2
			local r = rng:NextNumber(70, 78)
			local s = rng:NextNumber(0.9, 1.15)
			if free(a, r, 9) then put(kind, a, r, s, 9) break end
		end
	end
	-- small props filling in
	for i = 0, 40 do
		local kind = D.small[i % #D.small + 1]
		for _ = 1, 8 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(62, 85)
			if free(a, r, 3.5) then put(kind, a, r, rng:NextNumber(0.75, 1.1), 3.5) break end
		end
	end
	-- the island's centrepiece sits in the middle, between the spawn patches
	return deco
end

---------------------------------------------------------------- run
function B.Undo()
	for _, f in workspace.Map.Future:GetChildren() do
		if f:GetAttribute("IslandBuilder") then f:Destroy() end
	end
	local arctic = workspace.Map.Future.Zone6_Placeholder.ArcticDecor.SnowbankRim
	for _, b in arctic:GetDescendants() do
		if b:IsA("BasePart") and b:GetAttribute("IBHidden") then
			b.Transparency, b.CanCollide = b:GetAttribute("IBHidden"), true
			b:SetAttribute("IBHidden", nil)
		end
	end
	local moon = workspace.Map.Future:FindFirstChild("Moon")
	if moon and moon:GetAttribute("IBOldPivot") then moon:PivotTo(moon:GetAttribute("IBOldPivot")) moon:SetAttribute("IBOldPivot", nil) end
	local border = workspace.Map.Border
	local backup = game:GetService("ServerStorage"):FindFirstChild("IslandBuilderOldBorder")
	if backup then
		for _, w in border:GetChildren() do w:Destroy() end
		for _, w in backup:GetChildren() do w.Parent = border end
		backup:Destroy()
	end
end

-- a fresh copy of a ReplicatedStorage module (the edit session caches the first require of each)
local function fresh(name: string)
	local c = RS[name]:Clone()
	c.Name = name .. "_IB"
	c.Parent = RS
	local ok, m = pcall(require, c)
	c:Destroy()
	assert(ok, m)
	return m
end

-- 2026-12-15 (owner: "move the Ladybug shop towards the back. So on one part of the island you have the portal towards
-- the back facing the center of the island, and on the other side you have the shop towards the back facing the center
-- of the island"): the portal stands MovementConfig.PORTAL_ANGLE degrees round from the arrival direction (n.U), 72
-- studs out; the Ladybug wagon is its mirror image across the arrival line (360 - PORTAL_ANGLE), its bounding-box
-- centre 62 studs out, its front (the NewLook parts' LookVector: Lucy, counter and sign) turned to the hub. The ring's
-- Center attribute moves with it. Same maths as the 2026-12-15 Studio move, so a re-run keeps the layout.
local PORTAL_R, SHOP_R = 72, 62
local function placePortalAndShop(folder: Instance, hub: Vector3, u: Vector3, deg: number?)
	if not deg then return end
	local fh = V(hub.X, 0, hub.Z)
	local function dirAt(d) return CFrame.fromAxisAngle(Vector3.yAxis, math.rad(d)):VectorToWorldSpace(u) end
	local base = folder:FindFirstChild("PortalBase")
	if base then
		local turn = angOf(dirAt(deg)) - angOf(base.Position - hub)
		local R = CFrame.new(hub) * CFrame.Angles(0, turn, 0) * CFrame.new(-hub)
		for _, c in folder:GetChildren() do
			if c.Name:match("^Portal") then
				if c:IsA("Model") then c:PivotTo(R * c:GetPivot()) elseif c:IsA("BasePart") then c.CFrame = R * c.CFrame end
			end
		end
	end
	local shops = folder:FindFirstChild("IslandShops")
	local wagon = shops and shops:FindFirstChild("LadybugWagon")
	if wagon then
		local cf = wagon:GetBoundingBox()
		local front = wagon:FindFirstChild("LadybugLucy_Counter", true)
		local F = if front then front.CFrame.LookVector else wagon:GetPivot().LookVector
		local bc = fh + dirAt(360 - deg) * SHOP_R
		local M = CFrame.new(bc) * CFrame.Angles(0, angOf(fh - bc) - angOf(V(F.X, 0, F.Z)), 0) * CFrame.new(-cf.X, 0, -cf.Z)
		for _, r in wagon:GetDescendants() do
			local c = r:GetAttribute("Center")
			if typeof(c) == "Vector3" then r:SetAttribute("Center", M * c) end
		end
		wagon:PivotTo(M * wagon:GetPivot())
	end
end

function B.Run()
	-- 2026-12-15: the islands were moved for the islet routes (IsletRouteBuilder); a rebuild here would put them back
	-- at the old layout and wipe the route edits. Undo the routes first (IsletRouteBuilder.Undo) if you really mean it.
	assert(not workspace.Map.Future:GetAttribute("IsletRoutesV2"), "IslandBuilder.Run: islands use the islet-route layout (Map.Future.IsletRoutesV2); run IsletRouteBuilder.Undo() first")
	B.Undo()
	local MC = fresh("MovementConfig")
	local Econ = fresh("EconomyConfig")
	local Y = fresh("YoinkConfig")
	local future = workspace.Map.Future
	local z6 = future.Zone6_Placeholder
	local ad = z6.ArcticDecor
	local u6 = V(ARCTIC_LANDING.X - ARCTIC_HUB.X, 0, ARCTIC_LANDING.Z - ARCTIC_HUB.Z).Unit
	local F6 = CFrame.lookAt(ARCTIC_HUB, ARCTIC_HUB + u6)

	-- rim bank template, relative to its own radial frame
	local bankTpl
	for _, b in ad.SnowbankRim:GetDescendants() do if b:IsA("BasePart") then bankTpl = b break end end
	local a0 = angOf(bankTpl.Position - ARCTIC_HUB)
	local bankRel = (CFrame.new(ARCTIC_HUB.X, ARCTIC_HUB.Y - 0.06, ARCTIC_HUB.Z) * CFrame.Angles(0, a0, 0)):ToObjectSpace(bankTpl.CFrame)
	local pad = padTemplate()
	local islet = future.SpiralSteps:FindFirstChild("Islet")

	local COPY = { "PortalBase", "PortalFrame", "PortalGlow", "LockLabel", "Top", "PlatformKit", "IslandShops" }
	local DECOR_COPY = { "ArcticFloor", "ArcticUnderside", "IslandKit", "GroundKit" }
	local list = MC.NEW_ISLANDS
	local allPts = {}
	for idx, n in list do
		local T = THEMES[n.Theme]
		local folder = Instance.new("Folder")
		folder.Name = "Zone" .. n.Zone .. "_Placeholder"
		folder:SetAttribute("IslandBuilder", true)
		folder.Parent = future
		local body = model(folder, n.Theme .. "Island")
		local objs = {}
		for _, c in z6:GetChildren() do
			if table.find(COPY, c.Name) or c.Name:match("^SpawnArea_Zone6") or c.Name == "Underside" then table.insert(objs, c:Clone()) end
		end
		for _, c in ad:GetChildren() do if table.find(DECOR_COPY, c.Name) then table.insert(objs, c:Clone()) end end
		local Fn = CFrame.lookAt(n.Hub, n.Hub + n.U)
		moveTo(objs, body, F6, Fn)
		local xform = Fn * F6:Inverse()
		-- the spawn areas, shops and label belong to this island
		for _, c in body:GetChildren() do
			if c.Name:match("^SpawnArea_Zone6") then
				c.Name = c.Name:gsub("Zone6", "Zone" .. n.Zone)
				c:SetAttribute("Zone", n.Zone)
				c.Parent = folder
			elseif c.Name == "LockLabel" or c.Name == "IslandShops" or c.Name:match("^Portal") then
				c.Parent = folder
			end
		end
		for _, r in folder:GetDescendants() do
			local cen = r:GetAttribute("Center")
			if typeof(cen) == "Vector3" then r:SetAttribute("Center", xform * cen) end
		end
		placePortalAndShop(folder, n.Hub, n.U, MC.PORTAL_ANGLE and MC.PORTAL_ANGLE[n.Zone])
		local lab = folder.LockLabel:FindFirstChild("TextLabel", true)
		if lab then lab.Text = T.emoji .. " " .. string.upper(Y.ZONE_NAMES[n.Zone] or n.Name) end
		local sub = folder.LockLabel:FindFirstChild("Sous", true)
		if sub then sub.Text = "🔒 " .. Econ.Short(Econ.Zones[n.Zone].Gate) .. " 👅" end
		recolor(body, T)
		recolor(folder.PortalGlow, T)

		-- rim, decor and the path up from the island before
		local entryA = angOf(n.U)
		local nxt = list[idx + 1]
		local exitA = nxt and angOf(nxt.Hub - n.Hub) or nil
		buildRim(folder, n.Hub, T, { entryA, exitA }, bankTpl, bankRel)
		local avoid = {}
		for _, c in folder:GetChildren() do
			if c.Name:match("^SpawnArea") then table.insert(avoid, { c = V(c.Position.X, 0, c.Position.Z), r = c.Size.X * 0.45 }) end
		end
		for _, m in folder.IslandShops:GetChildren() do
			local cf, sz = m:GetBoundingBox()
			table.insert(avoid, { c = V(cf.X, 0, cf.Z), r = math.max(sz.X, sz.Z) * 0.6 })
		end
		table.insert(avoid, { c = V(n.Center.X, 0, n.Center.Z), r = 16 })
		local pb = folder:FindFirstChild("PortalBase")
		if pb then table.insert(avoid, { c = V(pb.Position.X, 0, pb.Position.Z), r = 24 }) end -- the portal's keep-clear circle
		decorate(folder, n.Hub, n.Theme, entryA, exitA, avoid)
		for _, p in buildPath(folder, n.Prev, n.Hub, T, islet, pad) do table.insert(allPts, p) end
		task.wait()
	end

	-- the Arctic's rim opens toward the Desert
	local toDesert = angOf(list[1].Hub - ARCTIC_HUB)
	for _, b in ad.SnowbankRim:GetDescendants() do
		if b:IsA("BasePart") and angDiff(angOf(b.Position - ARCTIC_HUB), toDesert) < math.rad(5.5) then
			b:SetAttribute("IBHidden", b.Transparency)
			b.Transparency, b.CanCollide = 1, false
		end
	end
	-- the Moon floated right where the Magma Forge goes: up it goes
	local moon = future:FindFirstChild("Moon")
	if moon then
		moon:SetAttribute("IBOldPivot", moon:GetPivot())
		moon:PivotTo(moon:GetPivot() + V(0, 560, 0))
	end

	-- Border: one wall every 2 degrees round Centre, 4 studs past the farthest land within +-12 degrees
	local border = workspace.Map.Border
	local centre = border:GetAttribute("Centre")
	local old = {}
	for _, w in border:GetChildren() do if w:IsA("BasePart") then table.insert(old, w) end end
	local tpl = old[1]:Clone()
	local disks = {}
	for _, z in MC.Zones do if z.Hub and (z.R or 0) >= 60 then table.insert(disks, { c = z.Hub, r = z.R }) end end
	for _, p in allPts do table.insert(disks, { c = p, r = 10 }) end
	local function oldDist(a)
		local best, bd = 0, math.huge
		for _, w in old do
			local v = w.Position - centre
			local d = angDiff(angOf(v), a)
			if d < bd then bd, best = d, V(v.X, 0, v.Z).Magnitude end
		end
		return best
	end
	local function ext(a)
		local dir = V(math.sin(a), 0, math.cos(a))
		local far = 0
		for _, dk in disks do
			local v = V(dk.c.X - centre.X, 0, dk.c.Z - centre.Z)
			local proj = v:Dot(dir)
			local perp = (v - dir * proj).Magnitude
			if proj > 0 and perp < dk.r then far = math.max(far, proj + math.sqrt(dk.r ^ 2 - perp ^ 2)) end
		end
		return far
	end
	local keep = Instance.new("Folder")
	keep.Name = "IslandBuilderOldBorder" -- Undo() puts these back
	for _, w in old do w.Parent = keep end
	keep.Parent = game:GetService("ServerStorage")
	local steps = 180
	for i = 0, steps - 1 do
		local a = i / steps * math.pi * 2
		local D = oldDist(a)
		for k = -6, 6 do D = math.max(D, ext(a + math.rad(k * 2)) + 4) end
		local w = tpl:Clone()
		local width = 2 * D * math.tan(math.pi / steps) + 3
		w.Size = V(width, tpl.Size.Y, tpl.Size.Z)
		local p = V(centre.X + math.sin(a) * D, tpl.Position.Y, centre.Z + math.cos(a) * D)
		w.CFrame = CFrame.lookAt(p, V(centre.X, p.Y, centre.Z))
		w.Parent = border
	end
	tpl:Destroy()
	return ("built %d islands, %d path points, border %d walls"):format(#list, #allPts, steps)
end

return B
