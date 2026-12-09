--[[
	BrickCritters (ReplicatedStorage, ModuleScript), session 35
	Brick-built critters in the same style as the brick duck (DuckModel): upright bricks, Plastic, studs on top.
	Built from the owner's reference pictures (References/2026-12-09 Session 35 Animals.md):
	  Snail   purple shell with an orange/gold spiral on a yellow-orange foot, eye stalks
	  Koi     blue fish with white bands, light-blue fins, resting upright
	  Turtle  stepped green dome shell, light-green stubby legs, neck and round head
	  Newt    long low green body, lime back stripe, sprawled legs, segmented tail
	  Crayfish red, two chunky claws, antennae, segmented tail and fan
	  Swan    white, S-shaped neck, orange beak with a black knob, layered wings
	All face -Z with their feet on the ground (y = height above the ground), pivot 0.95 above the feet.

	BrickCritters.Kinds[kind]            -> true for the kinds built here
	BrickCritters.Build(kind, add, tint?) -> Body part. CritterModels' builder signature (wild + pond critters, server).
	BrickCritters.BuildModel(kind, tint?) -> a standalone Model (client: spinning menu icons).
	BrickCritters.Animate(model, t)       -> idle animation by kind (client, every frame; BrickAnimator).
	BrickCritters.Emoji[emoji] = kind    -> which menu emoji gets which 3D model.
	Color roles: "M" = main color (a mutation tints it), "L" = lighter main, anything else stays.
]]
local BrickCritters = {}

local function V(x, y, z) return Vector3.new(x, y, z) end
local function C(r, g, b) return Color3.fromRGB(r, g, b) end
local DARK, WHITE, PINK, GOLD = C(44, 37, 35), C(255, 255, 255), C(255, 153, 170), C(255, 200, 40)

-- { name, rig, center, size, color or role, roleColor }
local function p(name, rig, x, y, z, sx, sy, sz, color, role)
	return { name = name, rig = rig, pos = V(x, y, z), size = V(sx, sy, sz), color = color, role = role }
end
-- a face: two eyes with shines, pink cheeks, a smile, on the plane z (facing -Z)
local function face(list, rig, y, z, spread, eyeSize)
	eyeSize = eyeSize or 0.32
	for _, s in { -1, 1 } do
		table.insert(list, p((s < 0 and "Left" or "Right") .. "Eye", rig, s * spread, y, z, eyeSize * 0.75, eyeSize * 1.1, 0.1, DARK))
		table.insert(list, p((s < 0 and "Left" or "Right") .. "EyeShine", rig, s * spread - 0.05, y + eyeSize * 0.3, z - 0.05, 0.1, 0.1, 0.04, WHITE))
		table.insert(list, p((s < 0 and "Left" or "Right") .. "Cheek", rig, s * (spread + 0.22), y - eyeSize * 0.75, z, 0.28, 0.14, 0.06, PINK))
	end
	table.insert(list, p("Smile", rig, 0, y - eyeSize * 0.95, z, 0.32, 0.07, 0.06, DARK))
end

local defs = {}

---------------------------------------------------------------- Snail
do
	local SHELL, ORA, FOOT = C(150, 70, 220), C(255, 140, 30), C(255, 196, 70)
	local L = {
		p("Body", "Body", 0, 0.35, 0.2, 1.6, 0.7, 3.4, FOOT),
		p("FootTail", "Body", 0, 0.22, 2.05, 1.0, 0.44, 0.6, FOOT),
		p("Head", "Head", 0, 1.05, -1.3, 1.3, 1.1, 1.0, FOOT),
		p("StalkL", "Head", -0.35, 1.95, -1.4, 0.18, 0.8, 0.18, FOOT),
		p("StalkR", "Head", 0.35, 1.95, -1.4, 0.18, 0.8, 0.18, FOOT),
		p("EyeBallL", "Head", -0.35, 2.45, -1.4, 0.36, 0.36, 0.36, DARK),
		p("EyeBallR", "Head", 0.35, 2.45, -1.4, 0.36, 0.36, 0.36, DARK),
		p("EyeShineL", "Head", -0.4, 2.55, -1.6, 0.1, 0.1, 0.04, WHITE),
		p("EyeShineR", "Head", 0.3, 2.55, -1.6, 0.1, 0.1, 0.04, WHITE),
		p("Smile", "Head", 0, 0.9, -1.82, 0.4, 0.08, 0.06, DARK),
		p("CheekL", "Head", -0.42, 1.05, -1.82, 0.26, 0.14, 0.06, PINK),
		p("CheekR", "Head", 0.42, 1.05, -1.82, 0.26, 0.14, 0.06, PINK),
		p("Shell1", "Shell", 0, 1.1, 0.45, 1.9, 0.8, 2.3, SHELL, "M"),
		p("Shell2", "Shell", 0, 1.85, 0.45, 2.1, 0.7, 2.1, SHELL, "M"),
		p("Shell3", "Shell", 0, 2.5, 0.45, 1.8, 0.6, 1.8, SHELL, "M"),
		p("Shell4", "Shell", 0, 2.95, 0.45, 1.2, 0.3, 1.2, SHELL, "M"),
		p("ShellCap", "Shell", 0, 3.2, 0.45, 0.6, 0.2, 0.6, GOLD),
	}
	for _, s in { -1, 1 } do -- the spiral on both sides of the shell
		local x = s * 1.1
		table.insert(L, p("SpiralTop", "Shell", x, 2.4, 0.45, 0.12, 0.25, 1.4, ORA))
		table.insert(L, p("SpiralBack", "Shell", x, 1.75, 1.1, 0.12, 1.3, 0.25, ORA))
		table.insert(L, p("SpiralBottom", "Shell", s * 1.0, 1.1, 0.55, 0.12, 0.25, 1.2, ORA))
		table.insert(L, p("SpiralFront", "Shell", x, 1.6, -0.1, 0.12, 0.9, 0.25, ORA))
		table.insert(L, p("SpiralCenter", "Shell", s * 1.12, 1.75, 0.5, 0.12, 0.5, 0.5, GOLD))
	end
	defs.Snail = {
		Parts = L,
		Pivots = { Head = V(0, 0.6, -1.0), Shell = V(0, 0.7, 0.45) },
		Anim = function(t)
			return {
				Head = CFrame.Angles(math.sin(t * 2.2) * 0.08, math.sin(t * 1.3) * 0.12, 0),
				Shell = CFrame.Angles(0, 0, math.sin(t * 1.6) * 0.05),
			}
		end,
	}
end

---------------------------------------------------------------- Koi
do
	local BLUE, LIGHT = C(60, 140, 230), C(150, 210, 255)
	local L = {
		p("Body", "Body", 0, 1.4, 0, 1.3, 1.4, 2.6, BLUE, "M"),
		p("BodyTop", "Body", 0, 2.25, 0.1, 1.0, 0.3, 2.0, BLUE, "M"),
		p("Belly", "Body", 0, 0.58, 0.1, 1.0, 0.26, 2.0, LIGHT, "L"),
		p("BandFront", "Body", 0, 1.45, -0.55, 1.36, 1.25, 0.3, WHITE),
		p("BandBack", "Body", 0, 1.45, 0.55, 1.36, 1.25, 0.3, WHITE),
		p("Dorsal", "Body", 0, 2.65, 0.2, 0.22, 0.5, 1.2, LIGHT, "L"),
		p("Head", "Body", 0, 1.35, -1.6, 1.1, 1.1, 0.7, BLUE, "M"),
		p("Lips", "Body", 0, 1.1, -2.0, 0.6, 0.35, 0.14, LIGHT, "L"),
		p("TailBase", "Tail", 0, 1.4, 1.55, 0.6, 0.9, 0.6, BLUE, "M"),
		p("TailTop", "Tail", 0, 2.05, 2.1, 0.2, 0.9, 0.7, LIGHT, "L"),
		p("TailBottom", "Tail", 0, 0.75, 2.1, 0.2, 0.9, 0.7, LIGHT, "L"),
		p("FinL", "FinL", -0.8, 0.95, -0.5, 0.3, 0.2, 0.8, LIGHT, "L"),
		p("FinR", "FinR", 0.8, 0.95, -0.5, 0.3, 0.2, 0.8, LIGHT, "L"),
	}
	for _, s in { -1, 1 } do
		table.insert(L, p("Eye", "Body", s * 0.56, 1.6, -1.72, 0.08, 0.36, 0.3, DARK))
		table.insert(L, p("EyeShine", "Body", s * 0.6, 1.7, -1.78, 0.04, 0.1, 0.1, WHITE))
		table.insert(L, p("Cheek", "Body", s * 0.56, 1.2, -1.75, 0.06, 0.14, 0.26, PINK))
	end
	defs.Koi = {
		Parts = L,
		Pivots = { Tail = V(0, 1.4, 1.25), FinL = V(-0.65, 0.95, -0.5), FinR = V(0.65, 0.95, -0.5) },
		Anim = function(t)
			local f = math.sin(t * 6) * 0.4
			return {
				Tail = CFrame.Angles(0, math.sin(t * 4) * 0.4, 0),
				FinL = CFrame.Angles(0, 0, -math.abs(f)),
				FinR = CFrame.Angles(0, 0, math.abs(f)),
			}
		end,
	}
end

---------------------------------------------------------------- Turtle
do
	local SHELL, DEEP, SKIN = C(60, 165, 60), C(35, 115, 45), C(160, 215, 110)
	local L = {
		p("Body", "Body", 0, 0.75, 0.1, 2.6, 0.5, 3.0, SKIN),
		p("Shell1", "Body", 0, 1.25, 0.1, 2.8, 0.5, 3.2, SHELL, "M"),
		p("Shell2", "Body", 0, 1.7, 0.1, 2.4, 0.4, 2.7, DEEP),
		p("Shell3", "Body", 0, 2.05, 0.1, 1.8, 0.3, 2.0, SHELL, "M"),
		p("Shell4", "Body", 0, 2.3, 0.1, 1.0, 0.2, 1.2, DEEP),
		p("Tail", "Body", 0, 0.6, 1.8, 0.35, 0.3, 0.5, SKIN),
		p("Neck", "Head", 0, 1.1, -1.75, 0.8, 0.6, 0.7, SKIN),
		p("Head", "Head", 0, 1.55, -2.25, 1.2, 1.0, 1.1, SKIN),
	}
	for _, s in { -1, 1 } do -- shell plates around the rim
		for _, z in { -0.9, 0.1, 1.1 } do table.insert(L, p("Plate", "Body", s * 1.42, 1.25, z, 0.1, 0.3, 0.6, DEEP)) end
	end
	local f = {}
	face(f, "Head", 1.72, -2.82, 0.3, 0.3)
	for _, x in f do table.insert(L, x) end
	for _, leg in { { "LegFL", -1, -1 }, { "LegFR", 1, -1 }, { "LegBL", -1, 1 }, { "LegBR", 1, 1 } } do
		table.insert(L, p(leg[1], leg[1], leg[2] * 1.2, 0.3, leg[3] * 1.05, 0.8, 0.6, 0.9, SKIN))
	end
	defs.Turtle = {
		Parts = L,
		Pivots = { Head = V(0, 1.0, -1.4), LegFL = V(-1.2, 0.6, -1.05), LegFR = V(1.2, 0.6, -1.05), LegBL = V(-1.2, 0.6, 1.05), LegBR = V(1.2, 0.6, 1.05) },
		Anim = function(t)
			local w = math.sin(t * 3.5) * 0.3
			return {
				Head = CFrame.Angles(math.sin(t * 2) * 0.1, math.sin(t * 1.2) * 0.15, 0),
				LegFL = CFrame.Angles(w, 0, 0), LegBR = CFrame.Angles(w, 0, 0),
				LegFR = CFrame.Angles(-w, 0, 0), LegBL = CFrame.Angles(-w, 0, 0),
			}
		end,
	}
end

---------------------------------------------------------------- Newt
do
	local GREEN, LIME = C(70, 180, 60), C(175, 230, 60)
	local L = {
		p("Body", "Body", 0, 0.55, 0.2, 1.2, 0.6, 1.6, GREEN, "M"),
		p("Chest", "Body", 0, 0.55, -0.75, 1.1, 0.55, 0.6, GREEN, "M"),
		p("Stripe", "Body", 0, 0.9, 0.15, 0.6, 0.12, 1.9, LIME, "L"),
		p("Head", "Head", 0, 0.65, -1.45, 1.4, 0.6, 0.9, GREEN, "M"),
		p("HeadTop", "Head", 0, 1.0, -1.35, 1.0, 0.12, 0.6, LIME, "L"),
		p("Tail1", "Tail", 0, 0.5, 1.3, 0.9, 0.5, 0.7, GREEN, "M"),
		p("Tail2", "TailTip", 0, 0.45, 1.95, 0.65, 0.4, 0.7, LIME, "L"),
		p("Tail3", "TailTip", 0, 0.38, 2.55, 0.4, 0.3, 0.6, GREEN, "M"),
	}
	for _, s in { -1, 1 } do -- eyes bulge on top of the head
		table.insert(L, p("EyeWhite", "Head", s * 0.42, 1.08, -1.6, 0.4, 0.2, 0.4, WHITE))
		table.insert(L, p("Eye", "Head", s * 0.42, 1.2, -1.62, 0.26, 0.2, 0.26, DARK))
		table.insert(L, p("Cheek", "Head", s * 0.5, 0.55, -1.92, 0.26, 0.14, 0.06, PINK))
	end
	table.insert(L, p("Smile", "Head", 0, 0.5, -1.92, 0.6, 0.07, 0.06, DARK))
	for _, leg in { { "LegFL", -1, -0.6 }, { "LegFR", 1, -0.6 }, { "LegBL", -1, 0.8 }, { "LegBR", 1, 0.8 } } do
		local s = leg[2]
		table.insert(L, p(leg[1], leg[1], s * 0.85, 0.35, leg[3], 0.6, 0.25, 0.35, GREEN, "M"))
		table.insert(L, p(leg[1] .. "Foot", leg[1], s * 1.2, 0.12, leg[3] - 0.12, 0.45, 0.2, 0.55, LIME, "L"))
	end
	defs.Newt = {
		Parts = L,
		Pivots = { Head = V(0, 0.55, -1.0), Tail = V(0, 0.5, 0.95), TailTip = V(0, 0.45, 1.6),
			LegFL = V(-0.6, 0.4, -0.6), LegFR = V(0.6, 0.4, -0.6), LegBL = V(-0.6, 0.4, 0.8), LegBR = V(0.6, 0.4, 0.8) },
		Anim = function(t)
			local w = math.sin(t * 4) * 0.35
			return {
				Head = CFrame.Angles(0, math.sin(t * 2) * 0.15, 0),
				Tail = CFrame.Angles(0, math.sin(t * 3) * 0.25, 0),
				TailTip = CFrame.Angles(0, math.sin(t * 3 - 0.8) * 0.45, 0),
				LegFL = CFrame.Angles(0, w, 0), LegBR = CFrame.Angles(0, w, 0),
				LegFR = CFrame.Angles(0, -w, 0), LegBL = CFrame.Angles(0, -w, 0),
			}
		end,
	}
end

---------------------------------------------------------------- Crayfish
do
	local RED, CRIM, ORA = C(225, 50, 40), C(180, 30, 35), C(255, 120, 60)
	local L = {
		p("Body", "Body", 0, 0.75, -0.2, 1.4, 0.9, 1.6, RED, "M"),
		p("Carapace", "Body", 0, 1.3, -0.2, 1.1, 0.2, 1.3, CRIM),
		p("HeadFront", "Body", 0, 0.8, -1.2, 1.0, 0.7, 0.5, RED, "M"),
		p("Tail1", "Tail", 0, 0.62, 0.85, 1.1, 0.6, 0.6, RED, "M"),
		p("Tail2", "Tail", 0, 0.52, 1.4, 0.9, 0.5, 0.55, CRIM),
		p("Tail3", "Tail", 0, 0.42, 1.9, 0.7, 0.4, 0.5, RED, "M"),
		p("Fan", "Tail", 0, 0.25, 2.35, 1.3, 0.2, 0.5, ORA),
	}
	for _, s in { -1, 1 } do
		local side = s < 0 and "L" or "R"
		table.insert(L, p("Stalk", "Body", s * 0.3, 1.25, -1.3, 0.15, 0.3, 0.15, RED, "M"))
		table.insert(L, p("Eye", "Body", s * 0.3, 1.5, -1.32, 0.3, 0.3, 0.3, DARK))
		table.insert(L, p("EyeShine", "Body", s * 0.3 - 0.05, 1.58, -1.5, 0.08, 0.08, 0.04, WHITE))
		table.insert(L, p("Cheek", "Body", s * 0.3, 0.75, -1.47, 0.24, 0.12, 0.06, PINK))
		table.insert(L, p("Antenna", "Antenna", s * 0.3, 1.0, -2.05, 0.12, 0.12, 1.2, ORA))
		table.insert(L, p("AntennaUp", "Antenna", s * 0.3, 1.3, -2.6, 0.12, 0.5, 0.12, ORA))
		table.insert(L, p("Arm", "Claw" .. side, s * 0.95, 0.7, -0.9, 0.4, 0.35, 0.7, RED, "M"))
		table.insert(L, p("ClawBase", "Claw" .. side, s * 1.2, 0.8, -1.55, 0.7, 0.6, 0.8, RED, "M"))
		table.insert(L, p("PincerTop", "Claw" .. side, s * 1.3, 1.15, -2.15, 0.4, 0.3, 0.6, RED, "M"))
		table.insert(L, p("PincerLow", "Claw" .. side, s * 1.1, 0.62, -2.1, 0.32, 0.25, 0.5, CRIM))
		for _, z in { -0.6, -0.1, 0.4 } do table.insert(L, p("Leg", "Body", s * 0.85, 0.22, z, 0.45, 0.15, 0.15, CRIM)) end
	end
	table.insert(L, p("Smile", "Body", 0, 0.68, -1.47, 0.3, 0.07, 0.06, DARK))
	defs.Crayfish = {
		Parts = L,
		Pivots = { Tail = V(0, 0.65, 0.55), Antenna = V(0, 1.0, -1.45), ClawL = V(-0.8, 0.7, -0.7), ClawR = V(0.8, 0.7, -0.7) },
		Anim = function(t)
			local snap = (math.sin(t * 2.5) > 0.7) and 0.25 or 0
			return {
				Tail = CFrame.Angles(math.sin(t * 2) * 0.12, 0, 0),
				Antenna = CFrame.Angles(math.sin(t * 5) * 0.08, math.sin(t * 3) * 0.1, 0),
				ClawL = CFrame.Angles(0, -snap + math.sin(t * 1.5) * 0.1, 0),
				ClawR = CFrame.Angles(0, snap - math.sin(t * 1.5) * 0.1, 0),
			}
		end,
	}
end

---------------------------------------------------------------- Swan
do
	local W, GREY, ORA = C(250, 250, 252), C(222, 226, 235), C(255, 130, 30)
	local L = {
		p("Body", "Body", 0, 1.0, 0.2, 2.2, 1.2, 2.8, W, "M"),
		p("BodyBottom", "Body", 0, 0.3, 0.2, 1.8, 0.2, 2.4, GREY, "L"),
		p("BodyTop", "Body", 0, 1.75, 0.45, 1.8, 0.3, 2.0, W, "M"),
		p("Tail", "Body", 0, 1.6, 1.75, 1.0, 0.5, 0.6, W, "M"),
		p("TailTip", "Body", 0, 2.0, 1.95, 0.6, 0.4, 0.35, W, "M"),
		p("Neck1", "Head", 0, 1.9, -0.95, 0.6, 0.6, 0.6, W, "M"),
		p("Neck2", "Head", 0, 2.45, -1.15, 0.55, 0.6, 0.55, W, "M"),
		p("Neck3", "Head", 0, 3.0, -1.22, 0.5, 0.6, 0.5, W, "M"),
		p("Neck4", "Head", 0, 3.5, -1.12, 0.5, 0.5, 0.5, W, "M"),
		p("Head", "Head", 0, 3.95, -1.35, 0.8, 0.65, 0.95, W, "M"),
		p("Beak", "Head", 0, 3.85, -2.1, 0.4, 0.3, 0.6, ORA),
		p("Knob", "Head", 0, 4.02, -1.86, 0.3, 0.25, 0.14, DARK),
	}
	for _, s in { -1, 1 } do
		local side = s < 0 and "L" or "R"
		table.insert(L, p("Wing", "Wing" .. side, s * 1.2, 1.35, 0.5, 0.35, 1.0, 2.0, W, "M"))
		table.insert(L, p("WingTop", "Wing" .. side, s * 1.15, 2.0, 0.85, 0.3, 0.5, 1.4, GREY, "L"))
		table.insert(L, p("WingTip", "Wing" .. side, s * 1.1, 2.4, 1.3, 0.26, 0.4, 0.7, W, "M"))
		table.insert(L, p("Eye", "Head", s * 0.41, 4.05, -1.55, 0.06, 0.24, 0.2, DARK))
		table.insert(L, p("EyeShine", "Head", s * 0.44, 4.12, -1.6, 0.04, 0.08, 0.08, WHITE))
		table.insert(L, p("Cheek", "Head", s * 0.41, 3.8, -1.5, 0.06, 0.12, 0.24, PINK))
	end
	defs.Swan = {
		Parts = L,
		Pivots = { Head = V(0, 1.7, -0.9), WingL = V(-1.05, 1.8, 0.5), WingR = V(1.05, 1.8, 0.5) },
		Anim = function(t)
			local flap = (math.sin(t * 2.4) * 0.5 + 0.5) * 0.22
			return {
				Head = CFrame.Angles(math.sin(t * 1.7) * 0.07, math.sin(t * 0.9) * 0.12, 0),
				WingL = CFrame.Angles(0, 0, -flap),
				WingR = CFrame.Angles(0, 0, flap),
			}
		end,
	}
end

BrickCritters.Kinds = {}
for k in defs do BrickCritters.Kinds[k] = true end
BrickCritters.Emoji = { ["🐌"] = "Snail", ["🐟"] = "Koi", ["🐢"] = "Turtle", ["🦎"] = "Newt", ["🦞"] = "Crayfish", ["🦢"] = "Swan" }

local function bodyOf(def)
	for _, d in def.Parts do if d.name == "Body" then return d end end
end

function BrickCritters.Build(kind: string, add, tint: Color3?)
	local def = defs[kind]
	local body
	for _, d in def.Parts do
		local color = d.color
		if tint and d.role == "M" then color = tint
		elseif tint and d.role == "L" then color = tint:Lerp(Color3.new(1, 1, 1), 0.4) end
		local part = add(d.name, Enum.PartType.Block, d.size, color, d.pos.X, d.pos.Y, d.pos.Z, CFrame.identity)
		part.Material = Enum.Material.Plastic
		for _, f in { "FrontSurface", "BackSurface", "LeftSurface", "RightSurface", "BottomSurface" } do part[f] = Enum.SurfaceType.Smooth end
		part.TopSurface = if d.size.X >= 0.25 and d.size.Z >= 0.25 then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
		part:SetAttribute("Rig", d.rig)
		if d.name == "Body" then body = part end
	end
	-- upright pivot 0.95 above the feet, like every other critter
	body.PivotOffset = CFrame.new(-bodyOf(def).pos) * CFrame.new(0, 0.95, 0)
	return body
end

function BrickCritters.BuildModel(kind: string, tint: Color3?): Model
	local m = Instance.new("Model")
	m.Name = kind
	local function add(name, shape, size, color, x, y, z, rot)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = shape
		part.Size = size
		part.Color = color
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.CFrame = CFrame.new(x, y, z) * rot
		part.Parent = m
		return part
	end
	m.PrimaryPart = BrickCritters.Build(kind, add, tint)
	return m
end

---------------------------------------------------------------- animation (client)
local rigs = setmetatable({}, { __mode = "k" })
function BrickCritters.Animate(model: Model, t: number)
	local def = defs[model.Name]
	local body = model:FindFirstChild("Body")
	if not (def and body and body:IsA("BasePart")) then return end
	local bdef = bodyOf(def)
	local st = rigs[model]
	if not st then
		st = { rest = {}, phase = (math.abs(body.Position.X * 7.1 + body.Position.Z * 3.3)) % 6.28 }
		rigs[model] = st
	end
	local frame = body.CFrame
	local s = body.Size.X / bdef.size.X -- Small / Huge critters are scaled models
	local angles = def.Anim(t + st.phase)
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then continue end
		local rig = part:GetAttribute("Rig")
		if not rig or rig == "Body" or not def.Pivots[rig] then continue end
		local rest = st.rest[part]
		if not rest then
			rest = frame:ToObjectSpace(part.CFrame)
			st.rest[part] = rest
		end
		local pivot = (def.Pivots[rig] - bdef.pos) * s
		part.CFrame = frame * CFrame.new(pivot) * (angles[rig] or CFrame.identity) * CFrame.new(-pivot) * rest
	end
end

return BrickCritters
