--[[
	BrickBugs (ReplicatedStorage, ModuleScript), session 35
	All 11 bugs (Fly, Gnat, Mosquito, Moth, Butterfly, Ladybug, Dragonfly, Grasshopper, Beetle, Firefly, Golden Fly)
	built in the brick-duck style: upright Plastic bricks with studs on top, big cute eyes with shines, rigged wings.
	Bugs are the same in every area (the area only multiplies their 👅), so this restyles them everywhere.
	Sizes are before YoinkService scales bugs x1.8. Each faces -Z; the Body brick sits at the model's pivot.

	BrickBugs.Kinds[kind]          -> true for every bug kind built here
	BrickBugs.BuildModel(kind, cf) -> Model (PrimaryPart Body at cf). Used by YoinkService.makeBug (server).
	BrickBugs.Animate(model, t)    -> wings flap / shells open / legs kick (client, DuckAnimator, every frame).
	BrickBugs.ItemKinds[kind]      -> the 5 power-ups (Magnet Moth, Speedy Fly, Lucky Clover, Sticky Honey, Coin Bag),
	                                  same style; CritterModels.BuildItem builds them (session 35).
]]
local BrickBugs = {}

local function V(x, y, z) return Vector3.new(x, y, z) end
local function C(r, g, b) return Color3.fromRGB(r, g, b) end
local DARK, WHITE, RED_EYE, PINK = C(30, 28, 32), C(255, 255, 255), C(220, 40, 40), C(255, 153, 170)
local WING = C(225, 245, 255)

-- { name, rig, center, size, color, transparency?, neon? }
local function p(name, rig, x, y, z, sx, sy, sz, color, tr, neon)
	return { name = name, rig = rig, pos = V(x, y, z), size = V(sx, sy, sz), color = color, tr = tr, neon = neon }
end
-- two eyes with shines on the plane z, plus pink cheeks when there's room
local function eyes(L, x, y, z, w, h, color, cheeks)
	for _, s in { -1, 1 } do
		table.insert(L, p("Eye", "Body", s * x, y, z, w, h, 0.08, color or DARK))
		table.insert(L, p("EyeShine", "Body", s * x - 0.04, y + h * 0.25, z - 0.04, w * 0.35, h * 0.3, 0.03, WHITE))
		if cheeks then table.insert(L, p("Cheek", "Body", s * (x + w * 0.4), y - h * 0.7, z, w * 0.6, 0.07, 0.03, PINK)) end
	end
end
local function legs(L, x, y, zs, color, h)
	for _, s in { -1, 1 } do
		for _, z in zs do table.insert(L, p("Leg", "Body", s * x, y, z, 0.09, h or 0.3, 0.09, color)) end
	end
end
local function wings(L, x, y, z, sx, sz, color, tr, extra)
	for _, s in { -1, 1 } do
		table.insert(L, p("Wing", s < 0 and "WingL" or "WingR", s * x, y, z, sx, 0.05, sz, color or WING, tr or 0.3))
		if extra then extra(L, s) end
	end
end

local defs = {}
local FLAP = { fast = 22, mid = 12, slow = 6 }

-- the plain fly: dark round body, grey back stripe, big red eyes, see-through wings
local function flyDef(body, stripe, eyeColor, wingColor)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.8, 0.7, 1.0, body),
		p("Stripe", "Body", 0, 0.36, 0.25, 0.6, 0.06, 0.5, stripe),
		p("Head", "Body", 0, 0.03, -0.55, 0.7, 0.6, 0.4, body),
	}
	eyes(L, 0.2, 0.1, -0.78, 0.28, 0.32, eyeColor)
	wings(L, 0.45, 0.42, 0.2, 0.6, 0.7, wingColor, 0.3)
	legs(L, 0.38, -0.45, { -0.2, 0.1, 0.4 }, body)
	return { Parts = L, Pivots = { WingL = V(-0.15, 0.42, 0.2), WingR = V(0.15, 0.42, 0.2) }, Flap = FLAP.fast, Amp = 0.7 }
end
defs.Fly = flyDef(C(45, 45, 55), C(95, 95, 110), RED_EYE)
defs.GoldenFly = flyDef(C(255, 205, 40), C(255, 240, 150), C(200, 60, 30), C(255, 245, 190))
defs.GoldenFly.Sparkles = C(255, 230, 120)

do -- Gnat: tiny brown fly
	local B = C(120, 110, 90)
	local L = {
		p("Body", "Body", 0, 0, 0.05, 0.55, 0.5, 0.6, B),
		p("Head", "Body", 0, 0.02, -0.4, 0.45, 0.4, 0.3, B),
	}
	eyes(L, 0.12, 0.06, -0.56, 0.16, 0.2)
	wings(L, 0.32, 0.3, 0.1, 0.45, 0.35, nil, 0.35)
	legs(L, 0.25, -0.32, { -0.1, 0.15 }, B, 0.2)
	defs.Gnat = { Parts = L, Pivots = { WingL = V(-0.1, 0.3, 0.1), WingR = V(0.1, 0.3, 0.1) }, Flap = FLAP.fast, Amp = 0.7 }
end

do -- Mosquito: thin striped body, long nose, long legs
	local B, S = C(150, 60, 60), C(90, 30, 30)
	local L = {
		p("Body", "Body", 0, 0, 0.2, 0.4, 0.4, 1.0, B),
		p("Band", "Body", 0, 0, 0.15, 0.44, 0.44, 0.15, S),
		p("Band", "Body", 0, 0, 0.5, 0.44, 0.44, 0.15, S),
		p("Head", "Body", 0, 0.03, -0.45, 0.4, 0.4, 0.35, B),
		p("Nose", "Body", 0, -0.05, -0.9, 0.08, 0.08, 0.6, DARK),
	}
	eyes(L, 0.11, 0.08, -0.63, 0.14, 0.18)
	wings(L, 0.4, 0.25, 0.1, 0.7, 0.3, nil, 0.4)
	legs(L, 0.3, -0.45, { -0.2, 0.15, 0.5 }, S, 0.6)
	defs.Mosquito = { Parts = L, Pivots = { WingL = V(-0.1, 0.25, 0.1), WingR = V(0.1, 0.25, 0.1) }, Flap = FLAP.fast, Amp = 0.6 }
end

do -- Moth: fuzzy cream body, big cream wings with brown eye-spots, feathery antennae
	local B, W, SPOT = C(200, 190, 160), C(235, 225, 195), C(150, 115, 85)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.45, 0.45, 0.9, B),
		p("Fuzz", "Body", 0, 0.25, -0.15, 0.5, 0.1, 0.35, W),
		p("Head", "Body", 0, 0.02, -0.5, 0.45, 0.4, 0.3, B),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Antenna", "Body", s * 0.14, 0.38, -0.6, 0.07, 0.35, 0.07, SPOT))
		table.insert(L, p("AntennaTip", "Body", s * 0.18, 0.58, -0.62, 0.2, 0.07, 0.12, SPOT))
	end
	eyes(L, 0.12, 0.06, -0.66, 0.15, 0.18, nil, true)
	wings(L, 0.7, 0.15, 0, 1.0, 0.9, W, 0, function(list, s)
		table.insert(list, p("WingSpot", s < 0 and "WingL" or "WingR", s * 0.78, 0.19, 0.05, 0.35, 0.04, 0.35, SPOT))
	end)
	defs.Moth = { Parts = L, Pivots = { WingL = V(-0.2, 0.15, 0), WingR = V(0.2, 0.15, 0) }, Flap = FLAP.slow, Amp = 0.6 }
end

do -- Butterfly: dark slim body, orange front + back wings with black spots and white dots
	local B, O, O2 = C(45, 35, 35), C(255, 150, 40), C(255, 120, 30)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.3, 0.3, 0.9, B),
		p("Head", "Body", 0, 0.03, -0.48, 0.35, 0.35, 0.3, B),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Antenna", "Body", s * 0.1, 0.33, -0.6, 0.06, 0.4, 0.06, B))
		table.insert(L, p("AntennaTip", "Body", s * 0.1, 0.55, -0.62, 0.13, 0.13, 0.13, B))
		local rig = s < 0 and "WingL" or "WingR"
		table.insert(L, p("WingFront", rig, s * 0.6, 0.1, -0.2, 0.9, 0.06, 0.7, O))
		table.insert(L, p("WingBack", rig, s * 0.5, 0.1, 0.4, 0.7, 0.06, 0.5, O2))
		table.insert(L, p("WingSpot", rig, s * 0.72, 0.14, -0.2, 0.3, 0.04, 0.3, B))
		table.insert(L, p("WingDot", rig, s * 0.98, 0.14, -0.45, 0.12, 0.04, 0.12, WHITE))
		table.insert(L, p("WingDot", rig, s * 0.98, 0.14, -0.05, 0.12, 0.04, 0.12, WHITE))
	end
	eyes(L, 0.1, 0.06, -0.64, 0.12, 0.15, WHITE)
	defs.Butterfly = { Parts = L, Pivots = { WingL = V(-0.15, 0.1, 0.1), WingR = V(0.15, 0.1, 0.1) }, Flap = FLAP.slow, Amp = 0.8 }
end

-- a round shelled bug: the shell is two halves that lift open a little (Ladybug, Beetle)
local function shellDef(shell, head, spots, horn)
	local L = {
		p("Body", "Body", 0, -0.12, 0.1, 0.85, 0.3, 1.0, head),
		p("Head", "Body", 0, -0.05, -0.6, 0.6, 0.4, 0.3, head),
	}
	for _, s in { -1, 1 } do
		local rig = s < 0 and "ShellL" or "ShellR"
		table.insert(L, p("Shell", rig, s * 0.26, 0.15, 0.1, 0.5, 0.45, 1.1, shell))
		table.insert(L, p("ShellTop", rig, s * 0.21, 0.43, 0.1, 0.4, 0.12, 0.9, shell))
		for _, sp in spots do table.insert(L, p("Spot", rig, s * sp[1], 0.5, sp[2], 0.22, 0.04, 0.22, DARK)) end
	end
	eyes(L, 0.15, 0.0, -0.77, 0.14, 0.17, WHITE)
	legs(L, 0.45, -0.32, { -0.3, 0.1, 0.45 }, head, 0.25)
	if horn then
		table.insert(L, p("Horn", "Body", 0, 0.22, -0.78, 0.12, 0.45, 0.12, head))
		table.insert(L, p("HornTip", "Body", 0, 0.42, -0.9, 0.12, 0.12, 0.3, head))
	end
	return { Parts = L, Pivots = { ShellL = V(-0.05, 0.3, 0.1), ShellR = V(0.05, 0.3, 0.1) }, Shell = true }
end
defs.Ladybug = shellDef(C(230, 40, 40), C(30, 28, 32), { { 0.22, -0.1 }, { 0.25, 0.35 } })
defs.Beetle = shellDef(C(40, 170, 90), C(25, 60, 35), {}, true)

do -- Dragonfly: blue thorax, long thin tail, huge green eyes, four long wings
	local B, EYE = C(60, 150, 255), C(60, 220, 200)
	local L = {
		p("Body", "Body", 0, 0, -0.3, 0.45, 0.45, 0.6, B),
		p("Tail", "Body", 0, 0, 0.65, 0.25, 0.25, 1.4, B),
		p("TailBand", "Body", 0, 0, 0.5, 0.29, 0.29, 0.15, C(30, 80, 170)),
		p("TailBand", "Body", 0, 0, 0.95, 0.29, 0.29, 0.15, C(30, 80, 170)),
		p("Head", "Body", 0, 0.03, -0.75, 0.55, 0.45, 0.35, B),
		p("EyeL", "Body", -0.22, 0.12, -0.82, 0.25, 0.3, 0.28, EYE),
		p("EyeR", "Body", 0.22, 0.12, -0.82, 0.25, 0.3, 0.28, EYE),
		p("EyeShineL", "Body", -0.27, 0.2, -0.97, 0.08, 0.08, 0.03, WHITE),
		p("EyeShineR", "Body", 0.17, 0.2, -0.97, 0.08, 0.08, 0.03, WHITE),
	}
	for _, s in { -1, 1 } do
		local rig = s < 0 and "WingL" or "WingR"
		table.insert(L, p("Wing", rig, s * 0.8, 0.25, -0.45, 1.3, 0.04, 0.3, WING, 0.3))
		table.insert(L, p("Wing", rig, s * 0.75, 0.25, -0.1, 1.2, 0.04, 0.28, WING, 0.3))
	end
	defs.Dragonfly = { Parts = L, Pivots = { WingL = V(-0.15, 0.25, -0.3), WingR = V(0.15, 0.25, -0.3) }, Flap = FLAP.mid, Amp = 0.45 }
end

do -- Grasshopper: green body, folded darker wings, big back legs that kick
	local G, D = C(120, 210, 60), C(80, 160, 40)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.45, 0.45, 1.3, G),
		p("WingFold", "Body", 0, 0.26, 0.2, 0.4, 0.06, 1.0, D),
		p("Head", "Body", 0, 0.1, -0.75, 0.5, 0.55, 0.4, G),
	}
	for _, s in { -1, 1 } do
		local rig = s < 0 and "LegL" or "LegR"
		table.insert(L, p("Thigh", rig, s * 0.3, 0.15, 0.35, 0.15, 0.45, 0.6, D))
		table.insert(L, p("Shin", rig, s * 0.3, -0.25, 0.6, 0.1, 0.4, 0.1, D))
		table.insert(L, p("Antenna", "Body", s * 0.12, 0.5, -0.9, 0.06, 0.4, 0.06, D))
	end
	eyes(L, 0.14, 0.16, -0.96, 0.16, 0.2, nil, true)
	legs(L, 0.24, -0.35, { -0.45, -0.1 }, D, 0.3)
	defs.Grasshopper = { Parts = L, Pivots = { LegL = V(-0.3, 0.3, 0.1), LegR = V(0.3, 0.3, 0.1) }, Kick = true }
end

do -- Firefly: dark body, a glowing yellow neon tail with a light
	local B, GLOW = C(60, 50, 40), C(255, 250, 140)
	local L = {
		p("Body", "Body", 0, 0, -0.05, 0.45, 0.45, 0.6, B),
		p("Head", "Body", 0, 0.02, -0.45, 0.45, 0.4, 0.3, C(230, 90, 60)),
		p("Glow", "Glow", 0, -0.02, 0.45, 0.5, 0.5, 0.5, GLOW, 0, true),
	}
	eyes(L, 0.12, 0.06, -0.61, 0.15, 0.18)
	wings(L, 0.35, 0.3, -0.05, 0.5, 0.5, nil, 0.4)
	defs.Firefly = { Parts = L, Pivots = { WingL = V(-0.1, 0.3, 0), WingR = V(0.1, 0.3, 0) }, Flap = FLAP.fast, Amp = 0.6, Light = GLOW }
end

-- v158: the 9 new islands' themed bugs (2 per island), same brick style
local function fancyFly(body, stripe, eyeColor, wingColor, extra)
	local d = flyDef(body, stripe, eyeColor, wingColor)
	if extra then extra(d.Parts) end
	return d
end
local function fancyShell(shell, head, spots, horn, extra)
	local d = shellDef(shell, head, spots, horn)
	if extra then extra(d.Parts) end
	return d
end
local function fancyMoth(body, wing, spot, glow, light)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.45, 0.45, 0.9, body),
		p("Head", "Body", 0, 0.02, -0.5, 0.45, 0.4, 0.3, body),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Antenna", "Body", s * 0.14, 0.38, -0.6, 0.07, 0.35, 0.07, spot))
		table.insert(L, p("AntennaTip", "Body", s * 0.18, 0.58, -0.62, 0.2, 0.07, 0.12, spot, nil, glow))
	end
	eyes(L, 0.12, 0.06, -0.66, 0.15, 0.18, nil, true)
	wings(L, 0.7, 0.15, 0, 1.0, 0.9, wing, 0, function(list, sd)
		table.insert(list, p("WingSpot", sd < 0 and "WingL" or "WingR", sd * 0.78, 0.19, 0.05, 0.35, 0.04, 0.35, spot, nil, glow))
	end)
	return { Parts = L, Pivots = { WingL = V(-0.2, 0.15, 0), WingR = V(0.2, 0.15, 0) }, Flap = FLAP.slow, Amp = 0.6, Light = light }
end
local GOLD = C(255, 205, 50)

-- Desert: blue scarab with a gold sun, a striped sand wasp with a stinger
defs.Scarab = fancyShell(C(40, 120, 160), C(30, 60, 80), {}, true, function(L)
	table.insert(L, p("Sun", "Body", 0, 0.52, 0.1, 0.4, 0.06, 0.4, GOLD, nil, true))
end)
defs.Scarab.Light = GOLD
defs.SandWasp = fancyFly(C(240, 190, 60), DARK, DARK, C(255, 245, 220), function(L)
	for _, z in { 0, 0.35 } do table.insert(L, p("Band", "Body", 0, 0, z, 0.84, 0.74, 0.12, DARK)) end
	table.insert(L, p("Stinger", "Body", 0, -0.1, 0.72, 0.1, 0.1, 0.3, DARK))
end)
-- Haunted: a see-through glowing ghost moth, a purple spider with eight legs
defs.GhostMoth = fancyMoth(C(220, 235, 255), C(230, 240, 255), C(140, 255, 220), true, C(140, 255, 220))
for _, d in defs.GhostMoth.Parts do if d.name == "Wing" or d.name == "Body" then d.tr = 0.35 end end
do
	local B = C(70, 40, 100)
	local L = {
		p("Body", "Body", 0, 0, 0.25, 0.8, 0.65, 0.8, B),
		p("Head", "Body", 0, -0.05, -0.35, 0.55, 0.45, 0.45, B),
		p("Mark", "Body", 0, 0.33, 0.25, 0.3, 0.05, 0.3, C(255, 120, 30), nil, true),
	}
	eyes(L, 0.13, 0.05, -0.59, 0.15, 0.18, C(255, 50, 60))
	for _, s in { -1, 1 } do
		for i, z in { -0.3, -0.05, 0.2, 0.45 } do
			table.insert(L, p("Leg", s < 0 and "LegL" or "LegR", s * 0.55, 0.05, z, 0.5, 0.08, 0.08, DARK))
			table.insert(L, p("Foot", s < 0 and "LegL" or "LegR", s * 0.82, -0.2, z, 0.08, 0.45, 0.08, DARK))
		end
	end
	defs.Spider = { Parts = L, Pivots = { LegL = V(-0.3, 0.05, 0.1), LegR = V(0.3, 0.05, 0.1) }, Kick = true }
end
-- Reef: a glowing pink jelly-fly, a bubble bug inside a clear bubble
do
	local J = C(255, 140, 220)
	local L = {
		p("Body", "Body", 0, 0.1, 0, 0.9, 0.55, 0.9, J, 0.2),
		p("Head", "Body", 0, 0.42, 0, 0.6, 0.2, 0.6, J, 0.2),
		p("Core", "Body", 0, 0.1, 0, 0.4, 0.3, 0.4, C(255, 220, 250), nil, true),
	}
	eyes(L, 0.15, 0.1, -0.48, 0.14, 0.17)
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2 + 0.4
		table.insert(L, p("Tentacle", i % 2 == 0 and "WingL" or "WingR", math.sin(a) * 0.28, -0.4, math.cos(a) * 0.28, 0.08, 0.6, 0.08, J, 0.2))
	end
	defs.JellyFly = { Parts = L, Pivots = { WingL = V(0, -0.15, 0), WingR = V(0, -0.15, 0) }, Flap = FLAP.slow, Amp = 0.35, Light = J }
end
defs.BubbleBug = fancyFly(C(60, 170, 230), C(150, 220, 255), DARK, C(210, 240, 255), function(L)
	table.insert(L, p("Bubble", "Body", 0, 0, -0.1, 1.5, 1.4, 1.7, C(200, 240, 255), 0.75))
end)
-- Dino: an amber mosquito (stuck in a glowing amber block), a giant ancient dragonfly
do
	local B, S = C(150, 80, 40), C(90, 45, 20)
	local L = {
		p("Body", "Body", 0, 0, 0.2, 0.4, 0.4, 1.0, B),
		p("Head", "Body", 0, 0.03, -0.45, 0.4, 0.4, 0.35, B),
		p("Nose", "Body", 0, -0.05, -0.9, 0.08, 0.08, 0.6, DARK),
		p("Amber", "Body", 0, 0, 0, 1.5, 1.1, 2.0, C(255, 170, 40), 0.55, true),
	}
	eyes(L, 0.11, 0.08, -0.63, 0.14, 0.18)
	wings(L, 0.4, 0.25, 0.1, 0.7, 0.3, nil, 0.4)
	legs(L, 0.3, -0.45, { -0.2, 0.15, 0.5 }, S, 0.6)
	defs.AmberMosquito = { Parts = L, Pivots = { WingL = V(-0.1, 0.25, 0.1), WingR = V(0.1, 0.25, 0.1) }, Flap = FLAP.slow, Amp = 0.25, Light = C(255, 170, 40) }
end
do
	local B, EYE = C(90, 120, 60), C(220, 120, 40)
	local L = {
		p("Body", "Body", 0, 0, -0.3, 0.6, 0.6, 0.8, B),
		p("Tail", "Body", 0, 0, 0.9, 0.35, 0.35, 2.0, B),
		p("Head", "Body", 0, 0.03, -0.9, 0.7, 0.55, 0.45, B),
		p("EyeL", "Body", -0.28, 0.14, -1.0, 0.32, 0.36, 0.32, EYE),
		p("EyeR", "Body", 0.28, 0.14, -1.0, 0.32, 0.36, 0.32, EYE),
	}
	for _, z in { 0.4, 0.9, 1.4 } do table.insert(L, p("TailBand", "Body", 0, 0, z, 0.39, 0.39, 0.15, C(60, 80, 40))) end
	for _, s in { -1, 1 } do
		local rig = s < 0 and "WingL" or "WingR"
		table.insert(L, p("Wing", rig, s * 1.2, 0.32, -0.55, 2.0, 0.05, 0.4, C(240, 230, 200), 0.3))
		table.insert(L, p("Wing", rig, s * 1.1, 0.32, -0.05, 1.8, 0.05, 0.38, C(240, 230, 200), 0.3))
	end
	defs.Meganeura = { Parts = L, Pivots = { WingL = V(-0.2, 0.32, -0.3), WingR = V(0.2, 0.32, -0.3) }, Flap = FLAP.mid, Amp = 0.4 }
end
-- Circus: a sprinkle fly, a gumdrop beetle
defs.SprinkleFly = fancyFly(C(255, 150, 200), WHITE, C(80, 40, 120), C(255, 240, 250), function(L)
	for i, c in { C(255, 80, 80), C(80, 200, 255), C(255, 230, 60), C(120, 230, 120) } do
		table.insert(L, p("Sprinkle", "Body", (i - 2.5) * 0.17, 0.37, 0.05 + (i % 2) * 0.2, 0.06, 0.04, 0.2, c))
	end
end)
defs.GumdropBeetle = fancyShell(C(120, 230, 160), C(255, 120, 180), { { 0.2, -0.2 }, { 0.22, 0.35 } }, false, function(L)
	for _, d in L do if d.name == "Spot" then d.color = WHITE end end
	table.insert(L, p("Sugar", "Body", 0, 0.52, 0.1, 0.35, 0.08, 0.35, WHITE))
end)
-- Volcano: an ember fly with a burning tail, a cracked lava beetle
defs.EmberFly = fancyFly(C(60, 40, 40), C(255, 120, 30), C(255, 220, 60), C(255, 200, 140), function(L)
	table.insert(L, p("Ember", "Body", 0, 0, 0.6, 0.45, 0.45, 0.4, C(255, 110, 20), nil, true))
end)
defs.EmberFly.Light = C(255, 120, 30)
defs.LavaBeetle = fancyShell(C(45, 35, 40), C(30, 25, 28), {}, true, function(L)
	for _, s in { -1, 1 } do
		table.insert(L, p("Crack", s < 0 and "ShellL" or "ShellR", s * 0.26, 0.38, 0.1, 0.06, 0.1, 0.8, C(255, 110, 20), nil, true))
	end
end)
defs.LavaBeetle.Light = C(255, 110, 20)
-- Sakura: a pink petal butterfly, a lantern fly with a glowing paper lantern
do
	local B, P1, P2 = C(90, 50, 60), C(255, 180, 210), C(255, 140, 190)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.3, 0.3, 0.9, B),
		p("Head", "Body", 0, 0.03, -0.48, 0.35, 0.35, 0.3, B),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Antenna", "Body", s * 0.1, 0.33, -0.6, 0.06, 0.4, 0.06, B))
		local rig = s < 0 and "WingL" or "WingR"
		table.insert(L, p("WingFront", rig, s * 0.6, 0.1, -0.2, 0.9, 0.06, 0.7, P1))
		table.insert(L, p("WingBack", rig, s * 0.5, 0.1, 0.4, 0.7, 0.06, 0.5, P2))
		table.insert(L, p("Petal", rig, s * 0.7, 0.14, -0.2, 0.3, 0.04, 0.3, WHITE))
	end
	eyes(L, 0.1, 0.06, -0.64, 0.12, 0.15, WHITE)
	defs.PetalButterfly = { Parts = L, Pivots = { WingL = V(-0.15, 0.1, 0.1), WingR = V(0.15, 0.1, 0.1) }, Flap = FLAP.slow, Amp = 0.8 }
end
defs.LanternFly = fancyFly(C(60, 40, 40), C(210, 40, 45), DARK, C(255, 230, 200), function(L)
	table.insert(L, p("Lantern", "Body", 0, -0.75, 0.1, 0.5, 0.6, 0.5, C(255, 80, 60), nil, true))
	table.insert(L, p("LanternCap", "Body", 0, -0.42, 0.1, 0.55, 0.08, 0.55, DARK))
end)
defs.LanternFly.Light = C(255, 120, 80)
-- Cosmic: a comet fly with a glowing tail, a star beetle
defs.CometFly = fancyFly(C(40, 40, 90), C(90, 230, 255), C(90, 230, 255), C(200, 230, 255), function(L)
	table.insert(L, p("Comet", "Body", 0, 0, 0.85, 0.5, 0.5, 0.7, C(120, 220, 255), nil, true))
	table.insert(L, p("CometTail", "Body", 0, 0, 1.4, 0.3, 0.3, 0.6, C(200, 240, 255), 0.3, true))
end)
defs.CometFly.Light = C(120, 220, 255)
defs.StarBeetle = fancyShell(C(50, 30, 120), C(25, 20, 60), { { 0.2, -0.2 }, { 0.22, 0.3 } }, false, function(L)
	for _, d in L do if d.name == "Spot" then d.color, d.neon = C(255, 240, 150), true end end
end)
defs.StarBeetle.Light = C(255, 240, 150)
-- Celestial: a halo fly, the rainbow moth
defs.HaloFly = fancyFly(WHITE, C(255, 230, 150), C(120, 180, 255), C(255, 255, 255), function(L)
	for _, h in { { 0, -0.3, 0.6, 0.1 }, { 0, 0.3, 0.6, 0.1 }, { -0.3, 0, 0.1, 0.5 }, { 0.3, 0, 0.1, 0.5 } } do
		table.insert(L, p("Halo", "Body", h[1], 0.75, -0.55 + h[2], h[3], 0.06, h[4], GOLD, nil, true))
	end
end)
defs.HaloFly.Light = GOLD
defs.HaloFly.Sparkles = C(255, 240, 180)
do
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.45, 0.45, 0.9, WHITE),
		p("Head", "Body", 0, 0.02, -0.5, 0.45, 0.4, 0.3, WHITE),
	}
	eyes(L, 0.12, 0.06, -0.66, 0.15, 0.18, nil, true)
	local RB = { C(255, 80, 80), C(255, 160, 50), C(255, 230, 60), C(90, 220, 90), C(80, 170, 255), C(170, 100, 240) }
	for _, s in { -1, 1 } do
		local rig = s < 0 and "WingL" or "WingR"
		for i, c in RB do
			table.insert(L, p("Wing", rig, s * 0.7, 0.15, -0.5 + i * 0.16, 1.1, 0.05, 0.17, c, nil, true))
		end
		table.insert(L, p("Antenna", "Body", s * 0.14, 0.38, -0.6, 0.07, 0.35, 0.07, GOLD))
	end
	defs.RainbowMoth = { Parts = L, Pivots = { WingL = V(-0.2, 0.15, 0), WingR = V(0.2, 0.15, 0) }, Flap = FLAP.slow, Amp = 0.6,
		Light = C(255, 200, 255), Sparkles = C(255, 200, 255) }
end

BrickBugs.Kinds = {}
for k in defs do BrickBugs.Kinds[k] = true end

---------------------------------------------------------------- power-ups (session 35, owner: "make a better magnet moth and all the other powerups")
-- Same brick style; built by CritterModels.BuildItem, animated by DuckAnimator. Not bugs, so not in Kinds.
BrickBugs.ItemKinds = {}

do -- Magnet Moth: purple fuzzy moth with magenta wings, carrying a red horseshoe magnet with silver tips
	local B, FUZZ, W1, W2, SPOT = C(130, 70, 190), C(205, 165, 255), C(220, 80, 255), C(165, 60, 225), C(255, 230, 120)
	local RED, STEEL = C(230, 40, 50), C(220, 225, 235)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.5, 0.5, 0.9, B),
		p("Fuzz", "Body", 0, 0.28, -0.15, 0.56, 0.1, 0.36, FUZZ),
		p("Head", "Body", 0, 0.02, -0.5, 0.5, 0.45, 0.3, B),
		p("MagnetTop", "Body", 0, -0.34, -0.05, 0.64, 0.16, 0.18, RED),
		p("MagnetLegL", "Body", -0.24, -0.6, -0.05, 0.16, 0.36, 0.18, RED),
		p("MagnetLegR", "Body", 0.24, -0.6, -0.05, 0.16, 0.36, 0.18, RED),
		p("MagnetTipL", "Body", -0.24, -0.86, -0.05, 0.17, 0.16, 0.19, STEEL),
		p("MagnetTipR", "Body", 0.24, -0.86, -0.05, 0.17, 0.16, 0.19, STEEL),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Antenna", "Body", s * 0.15, 0.4, -0.6, 0.07, 0.35, 0.07, FUZZ))
		table.insert(L, p("AntennaTip", "Body", s * 0.19, 0.6, -0.62, 0.2, 0.08, 0.14, W1))
		local rig = s < 0 and "WingL" or "WingR"
		table.insert(L, p("WingFront", rig, s * 0.72, 0.15, -0.1, 1.0, 0.06, 0.8, W1))
		table.insert(L, p("WingBack", rig, s * 0.6, 0.15, 0.52, 0.75, 0.06, 0.55, W2))
		table.insert(L, p("WingSpot", rig, s * 0.82, 0.19, -0.1, 0.32, 0.04, 0.32, SPOT))
		table.insert(L, p("WingEdge", rig, s * 1.16, 0.19, -0.1, 0.1, 0.04, 0.72, FUZZ))
	end
	eyes(L, 0.13, 0.06, -0.66, 0.16, 0.19, nil, true)
	defs.MagnetMoth = { Parts = L, Pivots = { WingL = V(-0.22, 0.15, 0.1), WingR = V(0.22, 0.15, 0.1) }, Flap = FLAP.slow, Amp = 0.6 }
end

do -- Speedy Fly: yellow fly with black bands, a glowing lightning bolt on its back and speed streaks behind
	local Y, BAND, BOLT = C(255, 225, 50), C(35, 32, 38), C(255, 170, 30)
	local L = {
		p("Body", "Body", 0, 0, 0.1, 0.8, 0.7, 1.0, Y),
		p("Band", "Body", 0, 0, 0.05, 0.84, 0.74, 0.14, BAND),
		p("Band", "Body", 0, 0, 0.38, 0.84, 0.74, 0.14, BAND),
		p("Head", "Body", 0, 0.03, -0.55, 0.7, 0.6, 0.4, Y),
		p("Bolt", "Body", 0.08, 0.39, -0.22, 0.14, 0.06, 0.24, BOLT, 0, true),
		p("Bolt", "Body", 0, 0.39, -0.04, 0.3, 0.06, 0.12, BOLT, 0, true),
		p("Bolt", "Body", -0.08, 0.39, 0.14, 0.14, 0.06, 0.24, BOLT, 0, true),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Streak", "Body", s * 0.22, 0.05, 0.95, 0.06, 0.06, 0.6, WHITE, 0.35))
	end
	table.insert(L, p("Streak", "Body", 0, 0.22, 1.05, 0.06, 0.06, 0.7, WHITE, 0.35))
	eyes(L, 0.2, 0.1, -0.78, 0.28, 0.32, C(40, 120, 230))
	wings(L, 0.45, 0.42, 0.2, 0.6, 0.7, nil, 0.3)
	legs(L, 0.38, -0.45, { -0.2, 0.1, 0.4 }, BAND)
	defs.SpeedyFly = { Parts = L, Pivots = { WingL = V(-0.15, 0.42, 0.2), WingR = V(0.15, 0.42, 0.2) }, Flap = FLAP.fast, Amp = 0.7 }
end

do -- Lucky Clover: four brick leaves around a smiling middle, standing up to face you, on a stem
	local G, G2, LIGHT, STEM = C(70, 200, 85), C(50, 165, 70), C(150, 240, 140), C(60, 140, 60)
	local L = { p("Body", "Body", 0, 0, 0, 0.5, 0.5, 0.26, G2) }
	for _, q in { { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } } do
		local x, y = q[1] * 0.38, q[2] * 0.38
		table.insert(L, p("Leaf", "Body", x, y, 0, 0.62, 0.62, 0.2, G))
		table.insert(L, p("LeafLobe", "Body", x + q[1] * 0.2, y - q[2] * 0.05, 0, 0.3, 0.4, 0.2, G))
		table.insert(L, p("LeafShine", "Body", x - q[1] * 0.08, y + 0.1, -0.12, 0.2, 0.2, 0.04, LIGHT))
	end
	table.insert(L, p("Stem", "Body", 0.06, -0.75, 0, 0.12, 0.6, 0.12, STEM))
	eyes(L, 0.1, 0.05, -0.15, 0.1, 0.13, nil, true)
	defs.LuckyClover = { Parts = L, Pivots = {} }
end

do -- Sticky Honey: an amber honey jar with a cloth lid, a label with a face, honey drips, and a bee on the lid
	local HONEY, DRIP, LID, CLOTH, LABEL = C(255, 165, 30), C(255, 200, 50), C(150, 95, 45), C(235, 70, 70), C(255, 240, 205)
	local BEE, STRIPE = C(255, 215, 40), C(35, 32, 38)
	local L = {
		p("Body", "Body", 0, 0, 0, 0.9, 0.85, 0.9, HONEY),
		p("Neck", "Body", 0, 0.48, 0, 0.7, 0.12, 0.7, HONEY),
		p("Lid", "Body", 0, 0.6, 0, 0.82, 0.14, 0.82, LID),
		p("Cloth", "Body", 0, 0.7, 0, 0.98, 0.08, 0.98, CLOTH),
		p("Label", "Body", 0, -0.05, -0.46, 0.62, 0.42, 0.04, LABEL),
		p("Drip", "Body", 0.3, 0.32, -0.47, 0.14, 0.3, 0.06, DRIP),
		p("Drip", "Body", -0.32, 0.36, -0.47, 0.12, 0.2, 0.06, DRIP),
		p("Drip", "Body", 0.47, 0.25, 0.1, 0.06, 0.35, 0.14, DRIP),
		p("BeeBody", "Body", 0.18, 0.88, 0.05, 0.3, 0.26, 0.38, BEE),
		p("BeeStripe", "Body", 0.18, 0.88, 0.1, 0.32, 0.28, 0.08, STRIPE),
		p("BeeEye", "Body", 0.12, 0.92, -0.15, 0.06, 0.08, 0.03, STRIPE),
		p("BeeEye", "Body", 0.24, 0.92, -0.15, 0.06, 0.08, 0.03, STRIPE),
	}
	eyes(L, 0.13, 0.0, -0.49, 0.1, 0.13, nil, true)
	table.insert(L, p("Wing", "WingL", 0.02, 1.05, 0.08, 0.22, 0.04, 0.18, WING, 0.3))
	table.insert(L, p("Wing", "WingR", 0.34, 1.05, 0.08, 0.22, 0.04, 0.18, WING, 0.3))
	defs.StickyHoney = { Parts = L, Pivots = { WingL = V(0.12, 1.02, 0.08), WingR = V(0.24, 1.02, 0.08) }, Flap = FLAP.fast, Amp = 0.5 }
end

do -- Coin Bag: a tied brown sack with a gold coin emblem and a face, coins spilling out of the top and around it
	local SACK, SACK2, TIE, GOLD, GOLD2 = C(195, 145, 85), C(165, 115, 65), C(220, 50, 50), C(255, 205, 50), C(235, 165, 30)
	local L = {
		p("Body", "Body", 0, 0, 0, 1.0, 0.85, 1.0, SACK),
		p("Bottom", "Body", 0, -0.38, 0, 1.08, 0.18, 1.08, SACK2),
		p("Neck", "Body", 0, 0.52, 0, 0.5, 0.22, 0.5, SACK),
		p("Tie", "Body", 0, 0.5, 0, 0.58, 0.1, 0.58, TIE),
		p("Top", "Body", 0, 0.7, 0, 0.72, 0.16, 0.72, SACK2),
		p("Coin", "Body", 0.1, 0.84, 0.05, 0.36, 0.1, 0.36, GOLD),
		p("Coin", "Body", -0.12, 0.9, -0.08, 0.36, 0.1, 0.36, GOLD2),
		p("Emblem", "Body", 0, -0.08, -0.51, 0.42, 0.42, 0.04, GOLD),
		p("EmblemCore", "Body", 0, -0.08, -0.535, 0.2, 0.2, 0.02, GOLD2),
		p("Coin", "Body", 0.62, -0.42, -0.25, 0.3, 0.1, 0.3, GOLD),
		p("Coin", "Body", -0.6, -0.42, 0.3, 0.3, 0.1, 0.3, GOLD2),
	}
	eyes(L, 0.2, 0.26, -0.51, 0.12, 0.15, nil, true)
	defs.CoinBag = { Parts = L, Pivots = {} }
end

for _, k in { "MagnetMoth", "SpeedyFly", "LuckyClover", "StickyHoney", "CoinBag" } do BrickBugs.ItemKinds[k] = true end

local function bodyOf(def)
	for _, d in def.Parts do if d.name == "Body" then return d end end
end

---------------------------------------------------------------- 2026-12-17: the Titan Toad style bugs
-- (owner: "Model all things in the bugs tab with the new style models in blender, remake and improve in realism").
-- Made in Blender (Art/Critters/Toadstyle/bugkit.py, bugs/*.py), put in ReplicatedStorage.ToadBugModels.<Kind> by
-- ServerStorage.ToadBugInstall: MeshParts with the attributes Joint (Body, WingL/R, Wing2L/R, ShellL/R, LegL/R,
-- LegBL/R, TentacleL/R, Halo) and Role, a Joints folder (Pivot, template space) and the template's bounding-box centre
-- (attribute Center). BuildModel keeps the old invisible Body brick as the PrimaryPart (same size, pivot and facing,
-- so YoinkService's x1.8, the bob, aiming and the hatch frame work as before) and lays the meshes so their centre sits
-- where the brick bug's centre was. A kind with no template (or Enabled = false on it or on the folder) is built from
-- bricks as before.
local RS = game:GetService("ReplicatedStorage")
local function toadTemplate(kind: string): Model?
	local f = RS:FindFirstChild("ToadBugModels")
	local t = f and f:FindFirstChild(kind)
	if t and t:IsA("Model") and t:GetAttribute("Enabled") ~= false and f:GetAttribute("Enabled") ~= false then return t end
	return nil
end
BrickBugs.HasToad = function(kind: string): boolean return toadTemplate(kind) ~= nil end

local oldCentres = {}
local function oldCentre(kind: string, def): Vector3 -- the brick bug's bounding-box centre, from its Body brick
	local c = oldCentres[kind]
	if c then return c end
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, d in def.Parts do lo, hi = lo:Min(d.pos - d.size / 2), hi:Max(d.pos + d.size / 2) end
	local b = def.Parts[1]
	for _, d in def.Parts do if d.name == "Body" then b = d end end
	c = (lo + hi) / 2 - b.pos
	oldCentres[kind] = c
	return c
end

local function buildToad(kind: string, def, tpl: Model, cf: CFrame): Model
	local m = Instance.new("Model")
	m.Name = kind
	local bdef = bodyOf(def)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = bdef.size
	body.Transparency = 1
	body.Anchored, body.CanCollide, body.CanTouch, body.CastShadow = true, false, false, false
	body.CFrame = cf
	body.Parent = m
	local centre = tpl:GetAttribute("Center") or Vector3.zero
	local off = CFrame.new(oldCentre(kind, def) - centre) -- template space -> body space
	for _, p in tpl:GetChildren() do
		if not p:IsA("BasePart") then continue end
		local c = p:Clone()
		c.CFrame = cf * off * p.CFrame
		c.Parent = m
	end
	if def.Light then
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = def.Light, 8, 1.5
		l.Parent = body
	end
	if def.Sparkles then
		local s = Instance.new("Sparkles")
		s.SparkleColor = def.Sparkles
		s.Parent = body
	end
	m:SetAttribute("ToadBug", true)
	m.PrimaryPart = body
	return m
end

function BrickBugs.BuildModel(kind: string, cf: CFrame): Model
	local def = defs[kind]
	local tpl = def and toadTemplate(kind)
	if tpl then
		local ok, m = pcall(buildToad, kind, def, tpl, cf)
		if ok then return m end
		warn("[BrickBugs] " .. kind .. ": " .. tostring(m) .. " (brick bug instead)")
	end
	local m = Instance.new("Model")
	m.Name = kind
	local origin = cf * CFrame.new(-bodyOf(def).pos)
	local body
	for _, d in def.Parts do
		local part = Instance.new("Part")
		part.Name = d.name
		part.Size = d.size
		part.Color = d.color
		part.Transparency = d.tr or 0
		part.Material = if d.neon then Enum.Material.Neon else Enum.Material.Plastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CastShadow = false
		for _, f in { "FrontSurface", "BackSurface", "LeftSurface", "RightSurface", "BottomSurface" } do part[f] = Enum.SurfaceType.Smooth end
		part.TopSurface = if d.size.X >= 0.25 and d.size.Z >= 0.25 and not d.neon then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
		part.CFrame = origin * CFrame.new(d.pos)
		part:SetAttribute("Rig", d.rig)
		part.Parent = m
		if d.name == "Body" then body = part end
		if d.neon and def.Light then
			local l = Instance.new("PointLight")
			l.Color, l.Range, l.Brightness = def.Light, 8, 1.5
			l.Parent = part
		end
	end
	if def.Sparkles then
		local s = Instance.new("Sparkles")
		s.SparkleColor = def.Sparkles
		s.Parent = body
	end
	m.PrimaryPart = body
	return m
end

---------------------------------------------------------------- animation (client)
local rigs = setmetatable({}, { __mode = "k" })
local sin, max = math.sin, math.max
local ANG = CFrame.Angles

-- the Titan Toad style bugs: every joint turns round its pivot. Wings flap (Wing2 a beat later), wing cases lift now and
-- then, spider legs paddle, a hopper's back legs kick, tentacles sway, a halo floats and turns
local function toadTurn(word: string, side: number, t: number, def): CFrame?
	if word == "Wing" or word == "Wing2" then
		local amp = def.Amp or 0.6
		local a = sin(t * (def.Flap or 14) - (if word == "Wing2" then 0.7 else 0)) * amp + amp * 0.25
		return ANG(0, 0, side * a)
	elseif word == "Shell" then
		local open = max(0, sin(t * 1.5)) ^ 3 * 0.45
		return ANG(-open * 0.5, 0, side * open)
	elseif word == "Leg" then
		return ANG(sin(t * 3.2 + side) * 0.1, sin(t * 3.2) * 0.12 * side, 0)
	elseif word == "LegB" then
		return ANG(-max(0, sin(t * 2.2)) ^ 4 * 0.7, 0, 0)
	elseif word == "Tentacle" then
		return ANG(sin(t * 2 + side) * 0.22, 0, sin(t * 1.6) * 0.15 * side)
	elseif word == "Antenna" then
		return ANG(sin(t * 2.3 + side) * 0.08, 0, 0)
	end
	return nil
end
local function animateToad(model: Model, t: number, def, body: BasePart)
	local st = rigs[model]
	if not st then
		local tpl = toadTemplate(model.Name)
		if not tpl then return end
		local s = body.Size.X / bodyOf(def).size.X -- bugs are scaled x1.8
		local shift = oldCentre(model.Name, def) - (tpl:GetAttribute("Center") or Vector3.zero)
		local joints = {}
		local frame = body.CFrame
		st = { joints = joints, phase = (math.abs(body.Position.X * 7.1 + body.Position.Z * 3.3)) % 6.28 }
		for _, p in model:GetChildren() do
			local jn = p:IsA("BasePart") and p:GetAttribute("Joint")
			if not jn or jn == "Body" then continue end
			local j = joints[jn]
			if not j then
				local cfg = tpl:FindFirstChild("Joints") and tpl.Joints:FindFirstChild(jn)
				local pv = (cfg and cfg:GetAttribute("Pivot") or Vector3.zero)
				local word, sd = jn:match("^(%a-%d?)([LR]?)$")
				if not word or word == "" then word, sd = jn, "" end
				local at = (pv + shift) * s
				j = { word = word, side = if sd == "L" then -1 elseif sd == "R" then 1 else 0, at = CFrame.new(at), un = CFrame.new(-at), parts = {}, rest = {} }
				joints[jn] = j
			end
			table.insert(j.parts, p)
			table.insert(j.rest, frame:ToObjectSpace(p.CFrame))
		end
		rigs[model] = st
	end
	t += st.phase
	local frame = body.CFrame
	for _, j in st.joints do
		local a
		if j.word == "Halo" then
			a = CFrame.new(0, sin(t * 1.6) * 0.06, 0) * ANG(0, t * 0.6, 0)
		else
			a = toadTurn(j.word, j.side, t, def)
		end
		if not a then continue end
		local base = frame * j.at * a * j.un
		for i, p in j.parts do p.CFrame = base * j.rest[i] end
	end
end
BrickBugs._toadTurn = toadTurn -- for tests

function BrickBugs.Animate(model: Model, t: number)
	local def = defs[model.Name]
	local body = model:FindFirstChild("Body")
	if not (def and body and body:IsA("BasePart")) then return end
	if model:GetAttribute("ToadBug") then return animateToad(model, t, def, body) end
	local bdef = bodyOf(def)
	local st = rigs[model]
	if not st then
		st = { rest = {}, phase = (math.abs(body.Position.X * 7.1 + body.Position.Z * 3.3)) % 6.28 }
		rigs[model] = st
	end
	t += st.phase
	local s = body.Size.X / bdef.size.X -- bugs are scaled x1.8
	local angles = {}
	if def.Flap then
		local a = math.sin(t * def.Flap) * def.Amp
		angles.WingL, angles.WingR = CFrame.Angles(0, 0, -a), CFrame.Angles(0, 0, a)
	elseif def.Shell then -- the shell pops open now and then
		local open = math.max(0, math.sin(t * 1.5)) ^ 3 * 0.5
		angles.ShellL, angles.ShellR = CFrame.Angles(0, 0, open), CFrame.Angles(0, 0, -open)
	elseif def.Kick then
		local k = math.max(0, math.sin(t * 2.2)) ^ 4 * 0.7
		angles.LegL, angles.LegR = CFrame.Angles(-k, 0, 0), CFrame.Angles(-k, 0, 0)
	end
	local frame = body.CFrame
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then continue end
		local rig = part:GetAttribute("Rig")
		local ang = rig and angles[rig]
		if not ang then continue end
		local rest = st.rest[part]
		if not rest then
			rest = frame:ToObjectSpace(part.CFrame)
			st.rest[part] = rest
		end
		local pivot = (def.Pivots[rig] - bdef.pos) * s
		part.CFrame = frame * CFrame.new(pivot) * ang * CFrame.new(-pivot) * rest
	end
end

return BrickBugs
