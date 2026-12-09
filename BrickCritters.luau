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
	Session 35c: every other critter too (Garden, Farm, Jungle, Safari, Arctic: 35 more), built with two shared
	builders (four-legged animals and birds) plus a few by hand.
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

---------------------------------------------------------------- zones 2-6 (session 35c)
-- Garden, Farm, Jungle, Safari and Arctic critters, same brick style. Two shared builders (four-legged animals and
-- birds) take a short description; the odd shapes (Caterpillar, Snake, Whale, Gorilla, Monkey, dragons) are built by
-- hand. Every animal faces -Z with its feet on the ground, like the Lily Marsh ones.
local function put(L, list) for _, x in list do table.insert(L, x) end end
local function shade(c: Color3, k: number): Color3 return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1)) end

-- quad{ body=V, main, legH, legW?, legColor?, hoof?, belly?, head=V, headColor?, headUp?, headIn?, neck={h,w,color}?,
--   snout={size=V, color, nose?, lift?}?, eyeSize?, ears={kind="up"|"pointy"|"flop"|"round"|"big", size=V, color?, inner?}?,
--   tail={kind="stub"|"long"|"bushy"|"up"|"curl"|"tuft", len?, color?, tip?}?, extras=function(L, k)?, swing? }
-- k (passed to extras) = { bodyY, top, front, back, w, l, headY, headZ, head, faceZ }
local function quad(s)
	local L = {}
	local b, legH, legW = s.body, s.legH, s.legW or 0.55
	local main = s.main
	local bodyY = legH + b.Y / 2
	local front, back = -b.Z / 2, b.Z / 2
	table.insert(L, p("Body", "Body", 0, bodyY, 0, b.X, b.Y, b.Z, main, "M"))
	if s.belly then table.insert(L, p("Belly", "Body", 0, legH - 0.02, 0.05, b.X * 0.78, 0.18, b.Z * 0.72, s.belly, "L")) end
	local xs, zs = b.X / 2 - legW / 2 - 0.05, b.Z / 2 - legW / 2 - 0.15
	for _, leg in { { "LegFL", -1, -1 }, { "LegFR", 1, -1 }, { "LegBL", -1, 1 }, { "LegBR", 1, 1 } } do
		table.insert(L, p(leg[1], leg[1], leg[2] * xs, legH / 2 + 0.05, leg[3] * zs, legW, legH + 0.1, legW, s.legColor or main, if s.legColor then nil else "M"))
		if s.hoof then table.insert(L, p(leg[1] .. "Hoof", leg[1], leg[2] * xs, 0.12, leg[3] * zs, legW + 0.06, 0.24, legW + 0.06, s.hoof)) end
	end
	local h = s.head
	local headY, headZ
	if s.neck then
		local nh, nw = s.neck.h, s.neck.w or h.X * 0.6
		local nz = front + nw / 2 + 0.15
		table.insert(L, p("Neck", "Head", 0, bodyY + b.Y / 2 + nh / 2 - 0.4, nz, nw, nh, nw, s.neck.color or main, if s.neck.color then nil else "M"))
		headY = bodyY + b.Y / 2 + nh - 0.4 + h.Y / 2 - 0.15
		headZ = nz - (h.Z / 2 - nw / 2) - 0.2
	else
		headY = bodyY + b.Y * 0.28 + (s.headUp or 0)
		headZ = front - h.Z / 2 + (s.headIn or 0.4)
	end
	table.insert(L, p("Head", "Head", 0, headY, headZ, h.X, h.Y, h.Z, s.headColor or main, if s.headColor then nil else "M"))
	local faceZ = headZ - h.Z / 2 - 0.03
	local eye = s.eyeSize or 0.3
	local f = {}
	face(f, "Head", headY + h.Y * 0.14, faceZ, h.X * 0.25, eye)
	put(L, f)
	if s.snout then
		local sn = s.snout.size
		local sy = headY - h.Y / 2 + sn.Y / 2 + (s.snout.lift or 0.05)
		local sz = faceZ - sn.Z / 2 + 0.05
		table.insert(L, p("Snout", "Head", 0, sy, sz, sn.X, sn.Y, sn.Z, s.snout.color))
		table.insert(L, p("Nose", "Head", 0, sy + sn.Y / 2 - 0.12, sz - sn.Z / 2 - 0.03, math.max(0.3, sn.X * 0.4), 0.2, 0.08, s.snout.nose or DARK))
		table.insert(L, p("Mouth", "Head", 0, sy - sn.Y * 0.2, sz - sn.Z / 2 - 0.03, sn.X * 0.45, 0.07, 0.06, DARK))
	end
	if s.ears then
		local e, ek = s.ears.size, s.ears.kind
		local ec = s.ears.color or s.headColor or main
		local role = if s.ears.color or s.headColor then nil else "M"
		for _, sd in { -1, 1 } do
			local ex, ey, ez
			if ek == "up" or ek == "pointy" then ex, ey, ez = sd * h.X * 0.3, headY + h.Y / 2 + e.Y / 2 - 0.05, headZ + 0.1
			elseif ek == "round" then ex, ey, ez = sd * h.X * 0.38, headY + h.Y / 2 + e.Y / 2 - 0.08, headZ + 0.15
			elseif ek == "flop" then ex, ey, ez = sd * (h.X / 2 + e.X / 2 - 0.02), headY + h.Y / 2 - e.Y / 2, headZ + 0.1
			else ex, ey, ez = sd * (h.X / 2 + e.X / 2), headY - 0.05, headZ + 0.35 end -- big (elephant)
			table.insert(L, p("Ear", "Head", ex, ey, ez, e.X, e.Y, e.Z, ec, role))
			if s.ears.inner then
				if ek == "big" then
					table.insert(L, p("EarInner", "Head", ex, ey, ez - e.Z / 2 - 0.02, e.X * 0.6, e.Y * 0.7, 0.05, s.ears.inner))
				else
					table.insert(L, p("EarInner", "Head", ex, ey - e.Y * 0.05, ez - e.Z / 2 - 0.02, e.X * 0.55, e.Y * 0.7, 0.05, s.ears.inner))
				end
			end
		end
	end
	local tailY = bodyY + b.Y * 0.2
	if s.tail then
		local t, len = s.tail, s.tail.len or 1
		local tc = t.color or main
		local role = if t.color then nil else "M"
		if t.kind == "stub" then
			table.insert(L, p("Tail", "Tail", 0, tailY, back + 0.2, 0.55, 0.55, 0.5, tc, role))
		elseif t.kind == "long" or t.kind == "tuft" then
			table.insert(L, p("Tail", "Tail", 0, tailY - len * 0.15, back + len / 2, 0.25, 0.25, len, tc, role))
			if t.tip then table.insert(L, p("TailTip", "Tail", 0, tailY - len * 0.3, back + len + 0.1, 0.45, 0.45, 0.45, t.tip)) end
		elseif t.kind == "bushy" then
			table.insert(L, p("Tail", "Tail", 0, tailY, back + len / 2, 0.75, 0.7, len, tc, role))
			if t.tip then table.insert(L, p("TailTip", "Tail", 0, tailY + 0.05, back + len + 0.15, 0.6, 0.55, 0.35, t.tip)) end
		elseif t.kind == "up" then
			table.insert(L, p("Tail", "Tail", 0, bodyY + len / 2, back + 0.45, 1.0, len, 0.8, tc, role))
			table.insert(L, p("TailCurl", "Tail", 0, bodyY + len - 0.1, back - 0.1, 1.0, 0.7, 1.2, tc, role))
			if t.tip then table.insert(L, p("TailTip", "Tail", 0, bodyY + len * 0.5, back + 0.9, 0.7, len * 0.6, 0.12, t.tip)) end
		elseif t.kind == "curl" then
			table.insert(L, p("Tail", "Tail", 0, tailY + 0.1, back + 0.15, 0.22, 0.22, 0.35, tc, role))
			table.insert(L, p("TailCurl", "Tail", 0, tailY + 0.3, back + 0.32, 0.22, 0.35, 0.22, tc, role))
		end
	end
	local k = { bodyY = bodyY, top = bodyY + b.Y / 2, front = front, back = back, w = b.X, l = b.Z, headY = headY, headZ = headZ, head = h, faceZ = faceZ, legH = legH, xs = xs, zs = zs }
	if s.extras then s.extras(L, k) end
	local swing = s.swing or 0.22
	return {
		Parts = L,
		Pivots = {
			Head = V(0, headY - h.Y * 0.45, headZ + h.Z * 0.3), Tail = V(0, tailY, back),
			LegFL = V(-xs, legH, -zs), LegFR = V(xs, legH, -zs), LegBL = V(-xs, legH, zs), LegBR = V(xs, legH, zs),
		},
		Anim = function(t)
			local w = math.sin(t * 3) * swing
			return {
				Head = CFrame.Angles(math.sin(t * 1.8) * 0.07, math.sin(t * 0.9) * 0.14, 0),
				Tail = CFrame.Angles(0, math.sin(t * 5) * 0.35, 0),
				LegFL = CFrame.Angles(w, 0, 0), LegBR = CFrame.Angles(w, 0, 0),
				LegFR = CFrame.Angles(-w, 0, 0), LegBL = CFrame.Angles(-w, 0, 0),
			}
		end,
	}
end

-- bird{ body=V, main, belly?, legH, legColor, head=V, headColor?, headY?, headZ?, beak={size=V, color}, wing?, wingSize?,
--   tail={size=V, color?, up?}?, comb?, eyeSize?, flap?, flapSpeed?, extras? }
local function bird(s)
	local L = {}
	local b, legH = s.body, s.legH or 0.5
	local main = s.main
	local bodyY = legH + b.Y / 2
	table.insert(L, p("Body", "Body", 0, bodyY, 0, b.X, b.Y, b.Z, main, "M"))
	if s.belly then table.insert(L, p("Belly", "Body", 0, bodyY - b.Y * 0.1, -b.Z / 2 - 0.02, b.X * 0.7, b.Y * 0.6, 0.08, s.belly, "L")) end
	for _, sd in { -1, 1 } do
		local side = sd < 0 and "L" or "R"
		table.insert(L, p("Leg", "Leg" .. side, sd * b.X * 0.22, legH / 2 + 0.05, 0.1, 0.18, legH + 0.1, 0.18, s.legColor or GOLD))
		table.insert(L, p("Foot", "Leg" .. side, sd * b.X * 0.22, 0.07, -0.1, 0.42, 0.14, 0.5, s.legColor or GOLD))
		local ws = s.wingSize or V(0.25, b.Y * 0.75, b.Z * 0.8)
		table.insert(L, p("Wing", "Wing" .. side, sd * (b.X / 2 + ws.X / 2 - 0.02), bodyY + 0.05, 0.1, ws.X, ws.Y, ws.Z, s.wing or main, if s.wing then nil else "M"))
	end
	local h = s.head
	local headY = s.headY or (legH + b.Y + h.Y / 2 - 0.3)
	local headZ = s.headZ or (-b.Z / 2 + h.Z / 2 + 0.05)
	table.insert(L, p("Head", "Head", 0, headY, headZ, h.X, h.Y, h.Z, s.headColor or main, if s.headColor then nil else "M"))
	local faceZ = headZ - h.Z / 2 - 0.03
	local f = {}
	face(f, "Head", headY + h.Y * 0.12, faceZ, h.X * 0.26, s.eyeSize or 0.26)
	-- the beak replaces the smile
	for i = #f, 1, -1 do if f[i].name == "Smile" then table.remove(f, i) end end
	put(L, f)
	local bk = s.beak.size
	table.insert(L, p("Beak", "Head", 0, headY - h.Y * 0.12, faceZ - bk.Z / 2 + 0.03, bk.X, bk.Y, bk.Z, s.beak.color))
	if s.comb then
		table.insert(L, p("Comb", "Head", 0, headY + h.Y / 2 + 0.2, headZ - 0.05, 0.25, 0.4, h.Z * 0.7, s.comb))
		table.insert(L, p("Wattle", "Head", 0, headY - h.Y * 0.4, faceZ - 0.05, 0.22, 0.35, 0.15, s.comb))
	end
	if s.tail then
		local tz = s.tail.size
		local ty = if s.tail.up then bodyY + b.Y * 0.3 + tz.Y / 2 else bodyY + b.Y * 0.15
		table.insert(L, p("Tail", "Tail", 0, ty, b.Z / 2 + tz.Z / 2 - 0.1, tz.X, tz.Y, tz.Z, s.tail.color or main, if s.tail.color then nil else "M"))
	end
	local k = { bodyY = bodyY, top = bodyY + b.Y / 2, front = -b.Z / 2, back = b.Z / 2, w = b.X, l = b.Z, headY = headY, headZ = headZ, head = h, faceZ = faceZ, legH = legH }
	if s.extras then s.extras(L, k) end
	local flap, speed = s.flap or 0.25, s.flapSpeed or 2.6
	return {
		Parts = L,
		Pivots = {
			Head = V(0, headY - h.Y * 0.45, headZ), Tail = V(0, bodyY, b.Z / 2),
			WingL = V(-b.X / 2, bodyY + b.Y * 0.35, 0.1), WingR = V(b.X / 2, bodyY + b.Y * 0.35, 0.1),
			LegL = V(-b.X * 0.22, legH, 0.1), LegR = V(b.X * 0.22, legH, 0.1),
		},
		Anim = function(t)
			local a = (math.sin(t * speed) * 0.5 + 0.5) * flap
			local step = math.sin(t * 3) * 0.15
			return {
				Head = CFrame.Angles(math.sin(t * 2.2) * 0.1, math.sin(t * 1.1) * 0.18, 0),
				Tail = CFrame.Angles(math.sin(t * 1.5) * 0.06, math.sin(t * 2) * 0.12, 0),
				WingL = CFrame.Angles(0, 0, -a), WingR = CFrame.Angles(0, 0, a),
				LegL = CFrame.Angles(step, 0, 0), LegR = CFrame.Angles(-step, 0, 0),
			}
		end,
	}
end

-- stripes / spots helpers (thin blocks on the body sides and top)
local function stripes(L, k, color, n, rig)
	for i = 1, n do
		local z = k.front + k.l * (i - 0.5) / n
		for _, sd in { -1, 1 } do table.insert(L, p("Stripe", rig or "Body", sd * (k.w / 2 + 0.02), k.bodyY + 0.1, z, 0.06, (k.top - k.bodyY) * 1.5, 0.22, color)) end
		table.insert(L, p("Stripe", rig or "Body", 0, k.top + 0.02, z, k.w * 0.7, 0.06, 0.22, color))
	end
end
local function spots(L, k, color, list)
	for _, s in list do -- { side (-1/1/0 = top), y or z offset, z, size }
		if s[1] == 0 then
			table.insert(L, p("Spot", "Body", s[2], k.top + 0.02, s[3], s[4], 0.06, s[4] * 0.8, color))
		else
			table.insert(L, p("Spot", "Body", s[1] * (k.w / 2 + 0.02), k.bodyY + s[2], s[3], 0.06, s[4] * 0.8, s[4], color))
		end
	end
end

local BROWN, TAN, CREAM, GREY, BLACK = C(140, 90, 55), C(210, 165, 110), C(250, 238, 210), C(150, 152, 160), C(40, 40, 46)
local PINKSKIN, ORANGE, YELLOW = C(255, 170, 185), C(255, 150, 40), C(255, 215, 60)

-- Garden ----------------------------------------------------------------
defs.Bunny = quad({ body = V(1.5, 1.3, 1.9), main = C(240, 240, 245), legH = 0.4, legW = 0.5, belly = WHITE,
	head = V(1.3, 1.2, 1.1), headUp = 0.55, headIn = 0.55, eyeSize = 0.3,
	snout = { size = V(0.6, 0.35, 0.2), color = WHITE, nose = PINK, lift = 0.1 },
	ears = { kind = "up", size = V(0.35, 1.3, 0.25), inner = PINKSKIN },
	tail = { kind = "stub", color = WHITE }, swing = 0.12 })
defs.Caterpillar = (function()
	local L, GREEN, LIME = {}, C(110, 200, 60), C(170, 230, 80)
	for i = 1, 5 do
		local z = -1.4 + (i - 1) * 0.75
		local sz = 0.95 - math.abs(i - 2) * 0.06
		table.insert(L, p(if i == 1 then "Body" else "Seg" .. i, "Seg" .. i, 0, sz / 2 + 0.12, z, sz, sz, 0.7, if i % 2 == 0 then LIME else GREEN, if i % 2 == 0 then "L" else "M"))
		for _, sd in { -1, 1 } do table.insert(L, p("Foot", "Seg" .. i, sd * 0.32, 0.07, z, 0.18, 0.14, 0.18, C(60, 120, 40))) end
	end
	table.insert(L, p("Head", "Seg0", 0, 0.75, -2.05, 1.1, 1.0, 0.8, YELLOW))
	local f = {} face(f, "Seg0", 0.85, -2.47, 0.27, 0.28) put(L, f)
	for _, sd in { -1, 1 } do
		table.insert(L, p("Antenna", "Seg0", sd * 0.3, 1.5, -2.0, 0.1, 0.55, 0.1, DARK))
		table.insert(L, p("AntennaTip", "Seg0", sd * 0.3, 1.82, -2.0, 0.22, 0.22, 0.22, C(255, 90, 90)))
	end
	local piv = { Seg0 = V(0, 0.4, -1.7) }
	for i = 1, 5 do piv["Seg" .. i] = V(0, 0.4, -1.4 + (i - 1) * 0.75) end
	return { Parts = L, Pivots = piv, Anim = function(t)
		local r = {}
		for i = 0, 5 do r["Seg" .. i] = CFrame.new(0, math.max(0, math.sin(t * 4 - i * 0.9)) * 0.22, 0) end
		r.Seg1 = nil -- the body stays put
		return r
	end }
end)()
defs.Hedgehog = quad({ body = V(1.8, 1.1, 2.0), main = C(150, 105, 70), legH = 0.3, legW = 0.4, legColor = TAN,
	head = V(1.1, 0.9, 0.8), headColor = TAN, headUp = -0.15, eyeSize = 0.26,
	snout = { size = V(0.45, 0.4, 0.45), color = TAN, nose = DARK },
	ears = { kind = "round", size = V(0.3, 0.25, 0.15), color = TAN },
	extras = function(L, k) -- spikes in rows on the back
		for i, z in { -0.7, -0.2, 0.3, 0.8 } do
			for _, x in { -0.6, -0.2, 0.2, 0.6 } do
				table.insert(L, p("Spike", "Body", x + (i % 2) * 0.1, k.top + 0.18, z, 0.22, 0.4 + (i % 2) * 0.1, 0.22, C(95, 65, 45)))
			end
		end
	end, swing = 0.15 })
defs.Mouse = quad({ body = V(1.3, 1.0, 1.8), main = C(175, 178, 190), legH = 0.28, legW = 0.35, legColor = PINKSKIN, belly = C(230, 230, 236),
	head = V(1.05, 0.95, 0.9), headUp = 0.1, eyeSize = 0.26,
	snout = { size = V(0.45, 0.35, 0.35), color = C(200, 202, 212), nose = PINK },
	ears = { kind = "round", size = V(0.7, 0.7, 0.12), inner = PINKSKIN },
	tail = { kind = "long", len = 1.6, color = PINKSKIN }, swing = 0.15 })
defs.Squirrel = quad({ body = V(1.2, 1.2, 1.6), main = C(205, 110, 50), legH = 0.35, legW = 0.38, belly = CREAM,
	head = V(1.1, 1.0, 0.9), headUp = 0.45, headIn = 0.5, eyeSize = 0.28,
	snout = { size = V(0.5, 0.35, 0.25), color = CREAM, nose = DARK },
	ears = { kind = "pointy", size = V(0.28, 0.45, 0.2), inner = PINKSKIN },
	tail = { kind = "up", len = 2.0, tip = CREAM }, swing = 0.12 })
defs.Hummingbird = bird({ body = V(0.9, 0.9, 1.4), main = C(50, 190, 120), belly = C(240, 245, 235), legH = 0.35, legColor = DARK,
	head = V(0.8, 0.75, 0.75), headColor = C(40, 160, 100), beak = { size = V(0.12, 0.12, 1.0), color = DARK },
	wing = C(120, 220, 180), wingSize = V(0.15, 0.5, 1.2), flap = 0.9, flapSpeed = 28,
	tail = { size = V(0.5, 0.12, 0.6), color = C(40, 140, 90) },
	extras = function(L, k) table.insert(L, p("Throat", "Head", 0, k.headY - 0.25, k.faceZ - 0.01, 0.45, 0.22, 0.06, C(230, 40, 100))) end })
defs.Peacock = bird({ body = V(1.3, 1.5, 1.7), main = C(30, 90, 200), legH = 0.7, legColor = GREY,
	head = V(0.75, 0.8, 0.8), headY = 3.1, headZ = -0.75, beak = { size = V(0.25, 0.2, 0.35), color = C(210, 200, 170) },
	wing = C(60, 120, 170),
	extras = function(L, k)
		table.insert(L, p("Neck", "Head", 0, 2.45, -0.65, 0.5, 0.9, 0.5, C(30, 90, 200), "M"))
		for _, x in { -0.18, 0, 0.18 } do table.insert(L, p("Crest", "Head", x, 3.75, -0.75, 0.08, 0.45, 0.08, C(30, 90, 200))) end
		-- the fan of tail feathers, with eye spots
		for i = -3, 3 do
			local a = i * 0.24
			local x, y = math.sin(a) * 2.0, k.bodyY + math.cos(a) * 1.9
			table.insert(L, p("Feather", "Tail", x, y, 1.2, 0.75, 1.4, 0.12, C(40, 160, 90)))
			table.insert(L, p("EyeSpot", "Tail", x, y + 0.4, 1.12, 0.4, 0.4, 0.06, C(30, 90, 200)))
			table.insert(L, p("EyeDot", "Tail", x, y + 0.4, 1.08, 0.18, 0.18, 0.05, C(255, 210, 60)))
		end
	end })

-- Farm ----------------------------------------------------------------
defs.Chick = bird({ body = V(1.3, 1.2, 1.3), main = C(255, 225, 70), legH = 0.35, legColor = ORANGE,
	head = V(1.0, 0.9, 0.9), headY = 1.75, headZ = -0.35, beak = { size = V(0.35, 0.25, 0.3), color = ORANGE },
	wing = C(255, 205, 50), wingSize = V(0.2, 0.7, 0.8), flap = 0.3,
	extras = function(L, k) table.insert(L, p("Tuft", "Head", 0, k.headY + 0.55, k.headZ, 0.15, 0.3, 0.3, C(255, 205, 50))) end })
defs.Rooster = bird({ body = V(1.4, 1.5, 1.8), main = C(250, 248, 240), legH = 0.6, legColor = YELLOW,
	head = V(0.8, 0.9, 0.85), headY = 2.75, headZ = -0.75, beak = { size = V(0.3, 0.22, 0.35), color = YELLOW }, comb = C(230, 40, 40),
	wing = C(225, 215, 195), tail = { size = V(0.7, 1.4, 0.7), color = C(40, 60, 60), up = true },
	extras = function(L, k)
		table.insert(L, p("Neck", "Head", 0, 2.2, -0.7, 0.6, 0.7, 0.6, C(255, 160, 60)))
		table.insert(L, p("TailFeather", "Tail", 0, k.top + 1.0, 1.25, 0.4, 0.9, 0.35, C(30, 120, 90)))
	end })
defs.Piglet = quad({ body = V(1.8, 1.4, 2.2), main = C(255, 175, 190), legH = 0.4, legW = 0.45, hoof = C(200, 120, 130),
	head = V(1.4, 1.2, 1.0), headIn = 0.45, eyeSize = 0.28,
	snout = { size = V(0.7, 0.5, 0.3), color = C(255, 140, 165), nose = C(200, 90, 120), lift = 0.12 },
	ears = { kind = "flop", size = V(0.4, 0.45, 0.35) },
	tail = { kind = "curl" }, swing = 0.18 })
defs.Lamb = quad({ body = V(1.8, 1.4, 2.2), main = C(250, 250, 248), legH = 0.6, legW = 0.38, legColor = BLACK,
	head = V(1.0, 1.0, 0.9), headColor = C(60, 55, 60), headUp = 0.2, eyeSize = 0.26,
	ears = { kind = "flop", size = V(0.45, 0.25, 0.35), color = C(60, 55, 60) },
	tail = { kind = "stub" },
	extras = function(L, k) -- wool puffs
		for _, w in { { -0.5, -0.6 }, { 0.5, -0.6 }, { 0, 0 }, { -0.5, 0.6 }, { 0.5, 0.6 } } do
			table.insert(L, p("Wool", "Body", w[1], k.top + 0.15, w[2], 0.8, 0.4, 0.8, C(250, 250, 248), "M"))
		end
		table.insert(L, p("WoolHead", "Head", 0, k.headY + 0.55, k.headZ + 0.1, 0.8, 0.3, 0.7, C(250, 250, 248), "M"))
	end })
defs.Goat = quad({ body = V(1.6, 1.4, 2.3), main = C(235, 232, 225), legH = 0.85, legW = 0.38, hoof = C(70, 60, 55),
	head = V(0.95, 1.0, 1.0), headUp = 0.5, eyeSize = 0.26,
	snout = { size = V(0.55, 0.4, 0.3), color = C(215, 205, 195), nose = C(120, 100, 95) },
	ears = { kind = "flop", size = V(0.45, 0.22, 0.3) },
	tail = { kind = "stub" },
	extras = function(L, k)
		for _, sd in { -1, 1 } do
			table.insert(L, p("Horn", "Head", sd * 0.25, k.headY + 0.75, k.headZ + 0.2, 0.18, 0.55, 0.18, C(150, 130, 110)))
			table.insert(L, p("HornTip", "Head", sd * 0.25, k.headY + 0.95, k.headZ + 0.45, 0.16, 0.16, 0.35, C(150, 130, 110)))
		end
		table.insert(L, p("Beard", "Head", 0, k.headY - 0.75, k.faceZ + 0.15, 0.25, 0.4, 0.2, C(200, 195, 185)))
	end })
defs.Calf = quad({ body = V(1.9, 1.5, 2.5), main = C(250, 250, 250), legH = 0.85, legW = 0.45, hoof = BLACK,
	head = V(1.2, 1.1, 1.0), headUp = 0.35, eyeSize = 0.28,
	snout = { size = V(0.85, 0.5, 0.3), color = PINKSKIN, nose = C(200, 100, 120) },
	ears = { kind = "flop", size = V(0.45, 0.25, 0.3), color = BLACK, inner = PINKSKIN },
	tail = { kind = "tuft", len = 1.0, tip = BLACK },
	extras = function(L, k)
		spots(L, k, BLACK, { { -1, 0.1, -0.4, 0.7 }, { 1, 0.2, 0.5, 0.8 }, { 0, -0.3, 0.3, 0.7 }, { 1, -0.1, -0.6, 0.5 } })
		for _, sd in { -1, 1 } do table.insert(L, p("Horn", "Head", sd * 0.35, k.headY + 0.62, k.headZ + 0.15, 0.18, 0.22, 0.18, CREAM)) end
	end })
defs.Pony = quad({ body = V(1.7, 1.5, 2.6), main = C(160, 105, 65), legH = 1.1, legW = 0.42, hoof = C(70, 50, 40),
	head = V(0.9, 1.0, 1.4), headColor = nil, neck = { h = 1.2, w = 0.7 }, eyeSize = 0.26,
	snout = { size = V(0.8, 0.55, 0.3), color = C(200, 160, 120), nose = DARK },
	ears = { kind = "pointy", size = V(0.22, 0.35, 0.18) },
	tail = { kind = "long", len = 1.4, color = C(80, 50, 35) },
	extras = function(L, k)
		table.insert(L, p("Mane", "Head", 0, k.top + 0.9, k.front + 0.45, 0.25, 1.4, 0.5, C(80, 50, 35)))
		table.insert(L, p("Forelock", "Head", 0, k.headY + 0.55, k.headZ - 0.1, 0.3, 0.3, 0.5, C(80, 50, 35)))
	end, swing = 0.25 })

-- Jungle ----------------------------------------------------------------
defs.Parrot = bird({ body = V(1.1, 1.6, 1.2), main = C(225, 35, 40), legH = 0.4, legColor = GREY,
	head = V(0.9, 0.85, 0.85), headY = 2.35, headZ = -0.2, beak = { size = V(0.35, 0.45, 0.35), color = C(250, 240, 220) },
	wing = C(40, 110, 220), wingSize = V(0.22, 1.2, 1.0),
	tail = { size = V(0.5, 1.2, 0.25), color = C(40, 110, 220) },
	extras = function(L, k)
		for _, sd in { -1, 1 } do table.insert(L, p("WingBand", "Wing" .. (sd < 0 and "L" or "R"), sd * (k.w / 2 + 0.15), k.bodyY + 0.35, 0.1, 0.06, 0.3, 1.0, YELLOW)) end
		table.insert(L, p("FacePatch", "Head", 0, k.headY + 0.05, k.faceZ + 0.01, 0.7, 0.4, 0.04, WHITE))
	end })
defs.Snake = (function()
	local L, G, Y2 = {}, C(80, 190, 70), C(230, 220, 70)
	-- a coil on the ground and the head raised in front
	local coil = { { 0, 0.6 }, { 0.75, 0.3 }, { 0.75, -0.45 }, { 0, -0.75 }, { -0.75, -0.45 }, { -0.75, 0.3 } }
	for i, c in coil do
		table.insert(L, p(if i == 1 then "Body" else "Coil", "Body", c[1], 0.3, c[2], 0.65, 0.6, 0.65, if i % 2 == 0 then Y2 else G, if i % 2 == 0 then "L" else "M"))
		table.insert(L, p("CoilTop", "Body", c[1] * 0.6, 0.85, c[2] * 0.6, 0.55, 0.5, 0.55, if i % 2 == 1 then Y2 else G, if i % 2 == 1 then "L" else "M"))
	end
	table.insert(L, p("Neck1", "Head", 0, 1.35, -0.3, 0.5, 0.7, 0.5, G, "M"))
	table.insert(L, p("Neck2", "Head", 0, 1.85, -0.6, 0.45, 0.6, 0.45, Y2, "L"))
	table.insert(L, p("Head", "Head", 0, 2.25, -1.0, 0.9, 0.55, 0.95, G, "M"))
	local f = {} face(f, "Head", 2.33, -1.5, 0.22, 0.24) put(L, f)
	table.insert(L, p("Tongue", "Head", 0, 2.05, -1.65, 0.1, 0.05, 0.35, C(230, 40, 60)))
	table.insert(L, p("Tail", "Body", 0.3, 0.15, 1.2, 0.3, 0.3, 0.6, G, "M"))
	return { Parts = L, Pivots = { Head = V(0, 1.1, -0.3) }, Anim = function(t)
		return { Head = CFrame.Angles(math.sin(t * 1.6) * 0.1, math.sin(t * 1.1) * 0.35, 0) }
	end }
end)()
defs.Monkey = (function()
	local L, B, F = {}, C(140, 90, 55), C(235, 200, 160)
	table.insert(L, p("Body", "Body", 0, 1.25, 0.1, 1.3, 1.4, 1.1, B, "M"))
	table.insert(L, p("Tummy", "Body", 0, 1.15, -0.47, 0.8, 0.9, 0.06, F))
	table.insert(L, p("Head", "Head", 0, 2.45, 0, 1.3, 1.1, 1.1, B, "M"))
	table.insert(L, p("Face", "Head", 0, 2.35, -0.57, 1.0, 0.85, 0.06, F))
	local f = {} face(f, "Head", 2.5, -0.62, 0.25, 0.26) put(L, f)
	for _, sd in { -1, 1 } do
		local side = sd < 0 and "L" or "R"
		table.insert(L, p("Ear", "Head", sd * 0.78, 2.5, 0.05, 0.28, 0.45, 0.3, F))
		table.insert(L, p("Arm", "Arm" .. side, sd * 0.8, 1.2, -0.1, 0.35, 1.2, 0.35, B, "M"))
		table.insert(L, p("Hand", "Arm" .. side, sd * 0.8, 0.55, -0.15, 0.38, 0.25, 0.38, F))
		table.insert(L, p("Leg", "Body", sd * 0.4, 0.3, -0.2, 0.45, 0.6, 0.7, B, "M"))
		table.insert(L, p("Foot", "Body", sd * 0.4, 0.1, -0.6, 0.45, 0.2, 0.35, F))
	end
	table.insert(L, p("Tail", "Tail", 0, 0.7, 0.9, 0.22, 0.22, 1.0, B, "M"))
	table.insert(L, p("TailUp", "Tail", 0, 1.2, 1.35, 0.22, 1.0, 0.22, B, "M"))
	table.insert(L, p("TailCurl", "Tail", 0, 1.7, 1.15, 0.22, 0.22, 0.5, B, "M"))
	return { Parts = L, Pivots = { Head = V(0, 1.9, 0), Tail = V(0, 0.8, 0.6), ArmL = V(-0.8, 1.75, -0.1), ArmR = V(0.8, 1.75, -0.1) },
		Anim = function(t)
			local a = math.sin(t * 2.5) * 0.35
			return { Head = CFrame.Angles(0, math.sin(t * 1.4) * 0.25, math.sin(t * 2) * 0.06), Tail = CFrame.Angles(0, math.sin(t * 2) * 0.3, 0),
				ArmL = CFrame.Angles(a, 0, 0), ArmR = CFrame.Angles(-a, 0, 0) }
		end }
end)()
defs.Crocodile = quad({ body = V(1.6, 0.8, 3.0), main = C(70, 140, 60), legH = 0.35, legW = 0.45, belly = C(200, 215, 140),
	head = V(1.2, 0.7, 1.0), headUp = 0.0, headIn = 0.3, eyeSize = 0.24,
	snout = { size = V(1.0, 0.4, 1.3), color = C(80, 155, 65), nose = DARK, lift = 0.0 },
	tail = { kind = "long", len = 2.2 }, swing = 0.15,
	extras = function(L, k)
		for _, sd in { -1, 1 } do
			table.insert(L, p("EyeBump", "Head", sd * 0.32, k.headY + 0.42, k.headZ, 0.38, 0.25, 0.38, C(70, 140, 60), "M"))
			for i = 0, 3 do table.insert(L, p("Tooth", "Head", sd * 0.38, k.headY - 0.25, k.faceZ - 0.25 - i * 0.28, 0.1, 0.14, 0.1, WHITE)) end
		end
		for i = 0, 4 do table.insert(L, p("Ridge", "Body", 0, k.top + 0.1, k.front + 0.4 + i * 0.55, 0.4, 0.2, 0.3, C(50, 110, 45))) end
	end })
defs.Tiger = quad({ body = V(1.6, 1.3, 2.6), main = C(245, 140, 40), legH = 0.75, legW = 0.48, belly = CREAM,
	head = V(1.3, 1.15, 1.0), headUp = 0.3, eyeSize = 0.28,
	snout = { size = V(0.7, 0.45, 0.3), color = CREAM, nose = PINK },
	ears = { kind = "round", size = V(0.35, 0.35, 0.15), inner = CREAM },
	tail = { kind = "long", len = 1.6, tip = BLACK },
	extras = function(L, k)
		stripes(L, k, BLACK, 4)
		for _, sd in { -1, 1 } do table.insert(L, p("HeadStripe", "Head", sd * 0.2, k.headY + 0.58, k.headZ, 0.12, 0.05, 0.7, BLACK)) end
	end })
defs.Gorilla = (function()
	local L, D, F = {}, C(55, 55, 62), C(110, 100, 105)
	table.insert(L, p("Body", "Body", 0, 1.7, 0.2, 2.0, 1.8, 1.5, D, "M"))
	table.insert(L, p("Chest", "Body", 0, 1.8, -0.57, 1.3, 1.1, 0.06, F))
	table.insert(L, p("Head", "Head", 0, 2.95, -0.1, 1.2, 1.0, 1.0, D, "M"))
	table.insert(L, p("Brow", "Head", 0, 3.25, -0.62, 1.1, 0.2, 0.15, D, "M"))
	table.insert(L, p("Face", "Head", 0, 2.85, -0.62, 0.9, 0.7, 0.06, F))
	table.insert(L, p("Muzzle", "Head", 0, 2.65, -0.72, 0.7, 0.35, 0.2, F))
	local f = {} face(f, "Head", 3.0, -0.67, 0.22, 0.24) put(L, f)
	for _, x in L do if x.name == "Smile" then x.pos = V(0, 2.6, -0.84) end end
	for _, sd in { -1, 1 } do
		local side = sd < 0 and "L" or "R"
		table.insert(L, p("Arm", "Arm" .. side, sd * 1.25, 1.35, -0.25, 0.6, 2.0, 0.6, D, "M"))
		table.insert(L, p("Fist", "Arm" .. side, sd * 1.25, 0.2, -0.3, 0.7, 0.4, 0.7, F))
		table.insert(L, p("Leg", "Body", sd * 0.5, 0.45, 0.4, 0.6, 0.9, 0.6, D, "M"))
		table.insert(L, p("Foot", "Body", sd * 0.5, 0.1, 0.15, 0.6, 0.2, 0.6, F))
		table.insert(L, p("Ear", "Head", sd * 0.65, 2.95, -0.05, 0.12, 0.3, 0.25, F))
	end
	return { Parts = L, Pivots = { Head = V(0, 2.5, 0), ArmL = V(-1.25, 2.3, -0.25), ArmR = V(1.25, 2.3, -0.25) },
		Anim = function(t)
			local beat = math.max(0, math.sin(t * 3)) * 0.25 -- a little chest-thump wobble
			return { Head = CFrame.Angles(math.sin(t * 1.2) * 0.06, math.sin(t * 0.8) * 0.2, 0),
				ArmL = CFrame.Angles(-beat, 0, 0), ArmR = CFrame.Angles(-math.max(0, math.sin(t * 3 + 3.14)) * 0.25, 0, 0) }
		end }
end)()
local function dragon(main, belly, wing, horn, spike)
	return quad({ body = V(1.8, 1.4, 2.8), main = main, legH = 0.8, legW = 0.5, belly = belly,
		head = V(1.2, 1.0, 1.2), neck = { h = 1.0, w = 0.8 }, eyeSize = 0.28,
		snout = { size = V(0.8, 0.45, 0.6), color = main, nose = shade(main, 0.6) },
		tail = { kind = "long", len = 2.2, tip = spike },
		extras = function(L, k)
			for _, sd in { -1, 1 } do
				local side = sd < 0 and "L" or "R"
				table.insert(L, p("Horn", "Head", sd * 0.35, k.headY + 0.7, k.headZ + 0.3, 0.2, 0.6, 0.2, horn))
				table.insert(L, p("HornTip", "Head", sd * 0.35, k.headY + 0.95, k.headZ + 0.55, 0.16, 0.16, 0.4, horn))
				table.insert(L, p("WingArm", "Wing" .. side, sd * 1.3, k.top + 0.5, -0.2, 1.4, 0.2, 0.3, main, "M"))
				table.insert(L, p("Wing", "Wing" .. side, sd * 1.5, k.top + 0.35, 0.4, 1.6, 0.12, 1.3, wing))
				table.insert(L, p("WingTip", "Wing" .. side, sd * 2.2, k.top + 0.35, 0.9, 0.9, 0.12, 0.8, wing))
			end
			for i = 0, 4 do table.insert(L, p("Spike", "Body", 0, k.top + 0.2, k.front + 0.4 + i * 0.5, 0.15, 0.35, 0.35, spike)) end
		end, swing = 0.18 })
end
defs["Jungle Dragon"] = dragon(C(60, 175, 80), C(200, 230, 120), C(120, 210, 110), C(250, 220, 120), C(255, 170, 50))
do -- the dragon's wings flap
	local d = defs["Jungle Dragon"]
	d.Pivots.WingL, d.Pivots.WingR = V(-0.8, 3.0, -0.2), V(0.8, 3.0, -0.2)
	local base = d.Anim
	d.Anim = function(t)
		local r = base(t)
		local a = (math.sin(t * 2.2) * 0.5 + 0.5) * 0.45
		r.WingL, r.WingR = CFrame.Angles(0, 0, a), CFrame.Angles(0, 0, -a)
		return r
	end
end

-- Safari ----------------------------------------------------------------
defs.Zebra = quad({ body = V(1.6, 1.4, 2.6), main = C(250, 250, 250), legH = 1.1, legW = 0.42, hoof = BLACK,
	head = V(0.85, 0.95, 1.4), neck = { h = 1.1, w = 0.7 }, eyeSize = 0.26,
	snout = { size = V(0.75, 0.5, 0.3), color = BLACK, nose = C(80, 80, 85) },
	ears = { kind = "pointy", size = V(0.22, 0.4, 0.18), inner = PINKSKIN },
	tail = { kind = "tuft", len = 1.2, tip = BLACK },
	extras = function(L, k)
		stripes(L, k, BLACK, 5)
		table.insert(L, p("Mane", "Head", 0, k.top + 0.9, k.front + 0.45, 0.22, 1.3, 0.45, BLACK))
		for _, y in { 0.1, -0.3 } do table.insert(L, p("HeadStripe", "Head", 0, k.headY + y, k.headZ + 0.3, 0.9, 0.12, 0.5, BLACK)) end
	end, swing = 0.25 })
defs.Giraffe = quad({ body = V(1.5, 1.3, 2.3), main = C(250, 200, 90), legH = 1.7, legW = 0.38, hoof = C(110, 75, 45),
	head = V(0.75, 0.8, 1.2), neck = { h = 2.4, w = 0.55 }, eyeSize = 0.24,
	snout = { size = V(0.6, 0.45, 0.3), color = C(240, 220, 170), nose = C(110, 75, 45) },
	ears = { kind = "pointy", size = V(0.18, 0.3, 0.15) },
	tail = { kind = "tuft", len = 1.1, tip = C(110, 75, 45) },
	extras = function(L, k)
		spots(L, k, C(185, 110, 45), { { -1, 0.2, -0.6, 0.55 }, { -1, -0.2, 0.4, 0.6 }, { 1, 0.15, -0.2, 0.6 }, { 1, -0.25, 0.7, 0.5 }, { 0, -0.3, -0.4, 0.55 }, { 0, 0.3, 0.5, 0.5 } })
		for _, sd in { -1, 1 } do
			table.insert(L, p("Ossicone", "Head", sd * 0.18, k.headY + 0.6, k.headZ + 0.3, 0.14, 0.45, 0.14, C(185, 110, 45)))
			table.insert(L, p("OssiconeTip", "Head", sd * 0.18, k.headY + 0.85, k.headZ + 0.3, 0.22, 0.18, 0.22, C(110, 75, 45)))
		end
		for i = 0, 2 do table.insert(L, p("NeckSpot", "Head", 0.29, k.top + 0.6 + i * 0.7, k.front + 0.45, 0.04, 0.35, 0.35, C(185, 110, 45))) end
	end, swing = 0.2 })
defs.Hippo = quad({ body = V(2.4, 1.6, 2.8), main = C(150, 130, 165), legH = 0.5, legW = 0.6, belly = C(235, 180, 190),
	head = V(1.6, 1.2, 1.1), headIn = 0.35, eyeSize = 0.26,
	snout = { size = V(1.5, 0.75, 0.6), color = C(165, 145, 180), nose = C(100, 85, 110), lift = 0.05 },
	ears = { kind = "round", size = V(0.3, 0.25, 0.2), inner = PINKSKIN },
	tail = { kind = "stub" }, swing = 0.12,
	extras = function(L, k)
		for _, sd in { -1, 1 } do table.insert(L, p("Tooth", "Head", sd * 0.4, k.headY - 0.2, k.faceZ - 0.62, 0.16, 0.22, 0.08, WHITE)) end
	end })
defs.Rhino = quad({ body = V(2.0, 1.5, 3.0), main = C(160, 160, 170), legH = 0.7, legW = 0.6, hoof = C(110, 110, 118),
	head = V(1.2, 1.1, 1.4), headIn = 0.3, headUp = -0.1, eyeSize = 0.24,
	snout = { size = V(0.9, 0.6, 0.4), color = C(175, 175, 185), nose = C(110, 110, 118) },
	ears = { kind = "pointy", size = V(0.22, 0.4, 0.18) },
	tail = { kind = "tuft", len = 0.8, tip = C(110, 110, 118) },
	extras = function(L, k)
		table.insert(L, p("Horn", "Head", 0, k.headY + 0.2, k.faceZ - 0.55, 0.35, 0.8, 0.35, CREAM))
		table.insert(L, p("HornTip", "Head", 0, k.headY + 0.7, k.faceZ - 0.5, 0.22, 0.3, 0.22, CREAM))
		table.insert(L, p("SmallHorn", "Head", 0, k.headY + 0.62, k.headZ - 0.1, 0.25, 0.3, 0.25, CREAM))
	end })
defs.Elephant = quad({ body = V(2.4, 2.0, 3.0), main = C(165, 170, 185), legH = 1.0, legW = 0.75, hoof = C(230, 230, 230),
	head = V(1.6, 1.6, 1.3), headUp = 0.3, headIn = 0.45, eyeSize = 0.28,
	ears = { kind = "big", size = V(0.2, 1.6, 1.3), inner = PINKSKIN },
	tail = { kind = "tuft", len = 1.0, tip = C(100, 100, 110) }, swing = 0.12,
	extras = function(L, k)
		-- the trunk swings (its own rig)
		table.insert(L, p("Trunk1", "Trunk", 0, k.headY - 0.55, k.faceZ - 0.2, 0.55, 0.7, 0.45, C(165, 170, 185), "M"))
		table.insert(L, p("Trunk2", "Trunk", 0, k.headY - 1.15, k.faceZ - 0.3, 0.45, 0.65, 0.42, C(165, 170, 185), "M"))
		table.insert(L, p("Trunk3", "Trunk", 0, k.headY - 1.6, k.faceZ - 0.5, 0.38, 0.4, 0.5, C(165, 170, 185), "M"))
		for _, sd in { -1, 1 } do table.insert(L, p("Tusk", "Head", sd * 0.45, k.headY - 0.6, k.faceZ - 0.25, 0.18, 0.18, 0.7, WHITE)) end
	end })
do
	local e = defs.Elephant
	local head = e.Pivots.Head
	e.Pivots.Trunk = V(0, head.Y + 0.55, head.Z - 0.9)
	local base = e.Anim
	e.Anim = function(t)
		local r = base(t)
		r.Trunk = r.Head * CFrame.Angles(math.sin(t * 1.6) * 0.25, math.sin(t * 1.1) * 0.2, 0)
		return r
	end
end
defs.Lion = quad({ body = V(1.6, 1.3, 2.6), main = C(235, 180, 90), legH = 0.75, legW = 0.48, belly = CREAM,
	head = V(1.2, 1.1, 1.0), headUp = 0.35, eyeSize = 0.28,
	snout = { size = V(0.7, 0.45, 0.3), color = CREAM, nose = C(150, 90, 70) },
	ears = { kind = "round", size = V(0.3, 0.3, 0.15) },
	tail = { kind = "tuft", len = 1.5, tip = C(150, 80, 40) },
	extras = function(L, k) -- the mane around the head
		local M = C(170, 95, 40)
		table.insert(L, p("ManeBack", "Head", 0, k.headY, k.headZ + 0.45, 2.0, 1.9, 0.5, M))
		table.insert(L, p("ManeTop", "Head", 0, k.headY + 0.7, k.headZ + 0.1, 1.7, 0.4, 0.8, M))
		for _, sd in { -1, 1 } do table.insert(L, p("ManeSide", "Head", sd * 0.78, k.headY - 0.1, k.headZ + 0.1, 0.4, 1.3, 0.8, M)) end
		table.insert(L, p("ManeChin", "Head", 0, k.headY - 0.75, k.headZ + 0.1, 1.2, 0.4, 0.8, M))
	end })
defs.Unicorn = quad({ body = V(1.7, 1.5, 2.6), main = C(252, 248, 255), legH = 1.1, legW = 0.42, hoof = C(255, 200, 90),
	head = V(0.9, 1.0, 1.4), neck = { h = 1.2, w = 0.7 }, eyeSize = 0.28,
	snout = { size = V(0.8, 0.55, 0.3), color = C(255, 225, 240), nose = C(230, 160, 200) },
	ears = { kind = "pointy", size = V(0.22, 0.35, 0.18), inner = PINKSKIN },
	tail = { kind = "long", len = 1.5, color = C(200, 140, 255) },
	extras = function(L, k)
		local mane = { C(255, 140, 200), C(200, 140, 255), C(120, 200, 255) }
		for i, c in mane do table.insert(L, p("Mane", "Head", 0, k.top + 0.4 + i * 0.4, k.front + 0.55 - i * 0.05, 0.28, 0.5, 0.55, c)) end
		table.insert(L, p("Horn", "Head", 0, k.headY + 0.75, k.headZ - 0.25, 0.22, 0.6, 0.22, GOLD))
		table.insert(L, p("HornTip", "Head", 0, k.headY + 1.15, k.headZ - 0.3, 0.12, 0.3, 0.12, C(255, 240, 160)))
		table.insert(L, p("TailTip", "Tail", 0, k.bodyY - 0.2, k.back + 1.5, 0.45, 0.45, 0.45, C(120, 200, 255)))
	end, swing = 0.25 })

-- Arctic ----------------------------------------------------------------
defs.Penguin = bird({ body = V(1.4, 1.9, 1.2), main = C(40, 45, 60), belly = WHITE, legH = 0.2, legColor = ORANGE,
	head = V(1.1, 0.9, 1.0), headY = 2.45, headZ = 0, beak = { size = V(0.3, 0.2, 0.35), color = ORANGE },
	wingSize = V(0.2, 1.3, 0.6), flap = 0.35, flapSpeed = 4,
	extras = function(L, k) table.insert(L, p("FaceWhite", "Head", 0, k.headY - 0.05, k.faceZ + 0.01, 0.8, 0.55, 0.04, WHITE)) end })
defs["Snowy Owl"] = bird({ body = V(1.5, 1.7, 1.3), main = C(248, 248, 252), legH = 0.25, legColor = C(60, 60, 60),
	head = V(1.4, 1.1, 1.1), headY = 2.35, headZ = -0.05, beak = { size = V(0.2, 0.25, 0.2), color = DARK }, eyeSize = 0.36,
	wing = C(235, 235, 245), flap = 0.15,
	extras = function(L, k)
		for _, s in { { -0.4, 1.4 }, { 0.3, 1.0 }, { -0.2, 0.8 }, { 0.45, 1.6 } } do
			table.insert(L, p("Speck", "Body", s[1], s[2], k.front - 0.02, 0.15, 0.1, 0.05, DARK))
		end
		for _, sd in { -1, 1 } do
			table.insert(L, p("EyeRing", "Head", sd * 0.36, k.headY + 0.13, k.faceZ + 0.02, 0.45, 0.45, 0.04, YELLOW))
			table.insert(L, p("Tuft", "Head", sd * 0.45, k.headY + 0.62, k.headZ, 0.25, 0.25, 0.25, C(235, 235, 245)))
		end
	end })
defs["Arctic Fox"] = quad({ body = V(1.4, 1.1, 2.1), main = C(248, 250, 255), legH = 0.55, legW = 0.38, legColor = C(225, 230, 240),
	head = V(1.1, 0.95, 0.9), headUp = 0.3, eyeSize = 0.26,
	snout = { size = V(0.45, 0.35, 0.45), color = C(240, 242, 250), nose = DARK },
	ears = { kind = "pointy", size = V(0.3, 0.45, 0.2), inner = PINKSKIN },
	tail = { kind = "bushy", len = 1.6, tip = C(225, 230, 240) } })
defs.Wolf = quad({ body = V(1.5, 1.3, 2.5), main = C(140, 145, 160), legH = 0.85, legW = 0.42, belly = C(220, 222, 230),
	head = V(1.15, 1.0, 1.0), headUp = 0.35, eyeSize = 0.26,
	snout = { size = V(0.55, 0.45, 0.6), color = C(215, 218, 228), nose = DARK },
	ears = { kind = "pointy", size = V(0.3, 0.5, 0.2), inner = C(220, 222, 230) },
	tail = { kind = "bushy", len = 1.4, tip = C(220, 222, 230) } })
defs["Polar Bear"] = quad({ body = V(2.2, 1.7, 3.0), main = C(248, 248, 244), legH = 0.75, legW = 0.65, legColor = nil,
	head = V(1.3, 1.1, 1.2), headIn = 0.35, eyeSize = 0.26,
	snout = { size = V(0.7, 0.55, 0.5), color = C(240, 238, 230), nose = DARK },
	ears = { kind = "round", size = V(0.32, 0.3, 0.18) },
	tail = { kind = "stub" }, swing = 0.15 })
defs.Whale = (function()
	local L, B, Wb = {}, C(70, 130, 220), C(225, 238, 250)
	table.insert(L, p("Body", "Body", 0, 1.1, 0, 2.2, 2.0, 3.4, B, "M"))
	table.insert(L, p("Belly", "Body", 0, 0.45, -0.3, 1.8, 0.7, 2.6, Wb, "L"))
	table.insert(L, p("Head", "Body", 0, 1.2, -2.0, 2.0, 1.7, 0.7, B, "M"))
	table.insert(L, p("Chin", "Body", 0, 0.55, -2.05, 1.6, 0.5, 0.6, Wb, "L"))
	local f = {} face(f, "Body", 1.35, -2.38, 0.6, 0.32) put(L, f)
	table.insert(L, p("Blowhole", "Body", 0, 2.12, -1.0, 0.35, 0.06, 0.35, C(40, 80, 150)))
	table.insert(L, p("Tail1", "Tail", 0, 1.1, 2.05, 1.1, 1.0, 0.8, B, "M"))
	table.insert(L, p("Tail2", "Tail", 0, 1.3, 2.65, 0.7, 0.7, 0.6, B, "M"))
	table.insert(L, p("Fluke", "Tail", 0, 1.6, 3.15, 2.2, 0.2, 0.8, B, "M"))
	for _, sd in { -1, 1 } do
		local side = sd < 0 and "L" or "R"
		table.insert(L, p("Flipper", "Fin" .. side, sd * 1.35, 0.5, -0.6, 0.8, 0.2, 0.9, B, "M"))
	end
	-- a little water spout
	table.insert(L, p("Spout", "Spout", 0, 2.6, -1.0, 0.25, 0.8, 0.25, C(200, 235, 255)))
	table.insert(L, p("SpoutTop", "Spout", 0, 3.05, -1.0, 0.8, 0.25, 0.8, C(200, 235, 255)))
	return { Parts = L, Pivots = { Tail = V(0, 1.1, 1.65), FinL = V(-1.1, 0.6, -0.6), FinR = V(1.1, 0.6, -0.6), Spout = V(0, 2.1, -1.0) },
		Anim = function(t)
			local s = 0.6 + 0.4 * math.abs(math.sin(t * 1.2))
			return { Tail = CFrame.Angles(math.sin(t * 1.5) * 0.2, 0, 0), FinL = CFrame.Angles(0, 0, -math.sin(t * 2) * 0.2),
				FinR = CFrame.Angles(0, 0, math.sin(t * 2) * 0.2), Spout = CFrame.new(0, (s - 1) * 0.5, 0) }
		end }
end)()
defs["Ice Dragon"] = dragon(C(150, 215, 245), C(235, 248, 255), C(200, 235, 255), C(235, 250, 255), C(110, 180, 235))
do
	local d = defs["Ice Dragon"]
	d.Pivots.WingL, d.Pivots.WingR = V(-0.8, 3.0, -0.2), V(0.8, 3.0, -0.2)
	local base = d.Anim
	d.Anim = function(t)
		local r = base(t)
		local a = (math.sin(t * 2.2) * 0.5 + 0.5) * 0.45
		r.WingL, r.WingR = CFrame.Angles(0, 0, a), CFrame.Angles(0, 0, -a)
		return r
	end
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
