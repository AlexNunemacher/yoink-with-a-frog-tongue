--[[
	MutationLooks (ReplicatedStorage, ModuleScript), 2026-12-17
	Owner: "make improved looks for the mutations and have them add like stones sticking out for ancient or dark clouds
	around for galaxy and do for all extravagant mutations, or like gemstony skin for ruby or sapphire".
	The table of all 50 is Art/Mutations/MUTATIONS.md. CritterModels.ApplyMutation calls this.

	MutationLooks.Apply(model, name, root) -> true when it dressed a Titan-Toad-style critter:
	  skin    every colour role (Main, Dark, Light, Accent, Rune; Main2...) gets the mutation's colour, material and finish.
	          The face (Face, Eye, Iris, Glint, Keep) is never touched.
	  add-ons pieces of ReplicatedStorage.MutationKit (Blender, Art/Mutations/mutation_kit.py) or plain blocks, fitted to the
	          critter's own template (body box, eyes, head) and riding on its joints: ToadCritters.Animate moves them with the
	          head and body (attributes Joint, MutRest, MutSpin = circles MutPivot). At most 6 parts each.
	  fx      at most 2 particle emitters on the Root, low rates, and one soft light.
	MutationLooks.AddOns(model, name) -> the add-ons alone, for the old brick / mesh critters (fitted to the model's box).
	MutationLooks.Stats(model) -> parts, triangles of its add-ons and its particle effects (checks).
]]
local MutationLooks = {}
local RS = game:GetService("ReplicatedStorage")
local ToadCritters = require(RS:WaitForChild("ToadCritters"))
local kit = RS:FindFirstChild("MutationKit") -- (looked up again when missing: see maker())

local V3, CF, ANG, rad = Vector3.new, CFrame.new, CFrame.Angles, math.rad
local function C(h: string): Color3 return Color3.fromHex(h) end
local M = Enum.Material
local P, G, F, N, I = M.SmoothPlastic, M.Glass, M.Foil, M.Neon, M.Ice

---------------------------------------------------------------- skins
-- role = { colour, material, reflectance?, transparency? }. keep = how much of the animal's own colour stays (Shiny).
-- hue = { from, to, sat, val }: every joint its own hue between from and to (Rainbow, Aurora, Prism, Infinity).
-- alt = { colour A, colour B }: joints take turns (Pixel, Glitch: blocky).
local SKIN = {
	Shiny = { keep = 0.72, Main = { "FFF6B0", P, 0.32 }, Dark = { "FFF6B0", P, 0.3 }, Light = { "FFFDE8", P, 0.35 }, Accent = { "FFF6B0", P, 0.4 }, Rune = { "FFF6B0", N } },
	Leafy = { Main = { "3E9A2E", M.Grass }, Dark = { "2B5A1E", M.Grass }, Light = { "B8E68A", P }, Accent = { "7CFF6B", M.Grass }, Rune = { "9BFF6B", N } },
	Bubbly = { Main = { "8FD8F5", G, 0.3, 0.2 }, Dark = { "4FA9D9", G, 0.3, 0.15 }, Light = { "E8FAFF", G, 0.4, 0.2 }, Accent = { "FFFFFF", G, 0.5, 0.1 }, Rune = { "BFF3FF", N } },
	Fuzzy = { Main = { "C99A66", M.Fabric }, Dark = { "7A5634", M.Fabric }, Light = { "F3DEC0", M.Fabric }, Accent = { "E8C9A0", M.Fabric }, Rune = { "FFE2B8", N } },
	Golden = { Main = { "E5A92A", F, 0.3 }, Dark = { "9C6410", F, 0.2 }, Light = { "FFE08A", F, 0.35 }, Accent = { "FFD23F", F, 0.4 }, Rune = { "FFE45C", N } },
	Frosty = { Main = { "8FD3EE", I }, Dark = { "4E9FC4", M.Glacier }, Light = { "F2FBFF", M.Snow }, Accent = { "D8F6FF", G, 0.2, 0.1 }, Rune = { "BFF3FF", N } },
	Toasty = { Main = { "D9853B", P, 0.05 }, Dark = { "5A2E14", P }, Light = { "F5C77E", P }, Accent = { "FF9B4A", P }, Rune = { "FF8A2A", N } },
	Sparkly = { Main = { "F2B8E8", P, 0.25 }, Dark = { "C77AC0", P, 0.2 }, Light = { "FFF0FF", F, 0.4 }, Accent = { "FFE9FF", N }, Rune = { "FFD6FF", N } },
	Minty = { Main = { "5ED6A8", P, 0.15 }, Dark = { "2E9E7A", I }, Light = { "F2FFF9", P, 0.1 }, Accent = { "B8FFE6", P }, Rune = { "8CFFD0", N } },
	Candy = { Main = { "FF7FC0", P, 0.15 }, Dark = { "FFFFFF", P, 0.15 }, Light = { "FFE0F0", P, 0.1 }, Accent = { "7FD8FF", P, 0.15 }, Rune = { "FF9BD0", N } },
	Silver = { Main = { "B9C0CC", F, 0.4 }, Dark = { "5D6370", F, 0.25 }, Light = { "EEF1F6", F, 0.4 }, Accent = { "D9DEE8", F, 0.5 }, Rune = { "E6F0FF", N } },
	Crystal = { Main = { "7FCDEB", G, 0.25, 0.12 }, Dark = { "3C8FB8", G, 0.3, 0.05 }, Light = { "E0F7FF", G, 0.35, 0.15 }, Accent = { "FFFFFF", N }, Rune = { "A8E8FF", N } },
	Neon = { Main = { "1E3A2A", P, 0.1 }, Dark = { "0F1F16", P }, Light = { "2F5A40", P }, Accent = { "39FF88", N }, Rune = { "39FF88", N } },
	Rainbow = { hue = { 0, 1, 0.72, 1 }, mat = P, refl = 0.15, Light = { "FFFFFF", P, 0.15 }, Rune = { "FFFFFF", N } },
	Shadow = { Main = { "3E3550", M.Slate }, Dark = { "15121C", M.Slate }, Light = { "6B5D85", P }, Accent = { "7A6A9A", P }, Rune = { "A68CFF", N } },
	Lava = { Main = { "2A1E1A", M.Basalt }, Dark = { "3A1A10", M.CrackedLava }, Light = { "5A3A2A", M.Basalt }, Accent = { "FF7A2A", N }, Rune = { "FF6A1F", N } },
	Ocean = { Main = { "1F6FD1", G, 0.3, 0.08 }, Dark = { "0E3A7A", G, 0.2 }, Light = { "DDF4FF", P, 0.1 }, Accent = { "5FC8FF", G, 0.3 }, Rune = { "7FE0FF", N } },
	Electric = { Main = { "F2D21A", P, 0.15 }, Dark = { "3A3410", P }, Light = { "FFF6A0", P }, Accent = { "FFF23A", N }, Rune = { "FFFFA0", N } },
	Pixel = { alt = { "2FC9A0", "1E8F72" }, mat = P, Dark = { "104A3C", P }, Light = { "B8FFE8", P }, Accent = { "5AF0C8", N }, Rune = { "5AF0C8", N } },
	Ghostly = { Main = { "DDE8FF", P, 0, 0.45 }, Dark = { "9DAFD6", P, 0, 0.4 }, Light = { "F5F9FF", P, 0, 0.35 }, Accent = { "FFFFFF", N, 0, 0.3 }, Rune = { "E6F0FF", N } },
	Starry = { Main = { "1C2350", P, 0.15 }, Dark = { "0E1230", P }, Light = { "F5DE8A", P, 0.2 }, Accent = { "FFE680", N }, Rune = { "FFE680", N } },
	Diamond = { Main = { "C9F1FF", G, 0.35, 0.1 }, Dark = { "7FBFD9", G, 0.4, 0.05 }, Light = { "FFFFFF", G, 0.4, 0.12 }, Accent = { "FFFFFF", N }, Rune = { "B9F2FF", N } },
	Ruby = { Main = { "9A0A22", G, 0.3, 0.05 }, Dark = { "4A0210", G, 0.35 }, Light = { "D83A55", G, 0.35, 0.08 }, Accent = { "FF8FA0", N }, Rune = { "FF3355", N } },
	Emerald = { Main = { "169E55", G, 0.3, 0.08 }, Dark = { "084A26", G, 0.35 }, Light = { "7FF0B0", G, 0.35, 0.1 }, Accent = { "D0FFE4", N }, Rune = { "2BD97A", N } },
	Sapphire = { Main = { "1F43C9", G, 0.3, 0.08 }, Dark = { "0A1A66", G, 0.35 }, Light = { "7F9CFF", G, 0.35, 0.1 }, Accent = { "D0DCFF", N }, Rune = { "3366FF", N } },
	Toxic = { Main = { "8FD400", P, 0.25 }, Dark = { "3A1A4A", P, 0.1 }, Light = { "D6FF7A", P, 0.2 }, Accent = { "A6FF00", N }, Rune = { "A6FF00", N } },
	Glitch = { alt = { "E000C8", "00C8D8" }, mat = P, Dark = { "1A0A2A", P }, Light = { "FFB0F5", P }, Accent = { "00FFF0", N }, Rune = { "FF00E6", N } },
	Plasma = { Main = { "6A1FB0", G, 0.3, 0.08 }, Dark = { "2A0A50", P, 0.2 }, Light = { "D9A0FF", G, 0.3, 0.1 }, Accent = { "C04BFF", N }, Rune = { "E0A0FF", N } },
	Aurora = { hue = { 0.42, 0.8, 0.65, 0.9 }, mat = G, refl = 0.25, tr = 0.08, Light = { "D8FFF4", G, 0.3, 0.1 }, Rune = { "6BFFD8", N } },
	Galaxy = { Main = { "2A1A55", G, 0.3 }, Dark = { "0E0820", P, 0.2 }, Light = { "8A5BFF", P, 0.2 }, Accent = { "C9B0FF", N }, Rune = { "8A5BFF", N } },
	Lunar = { Main = { "B8BFD6", M.Slate }, Dark = { "6E7590", M.Slate }, Light = { "EEF1FF", P }, Accent = { "E0E6FF", F, 0.3 }, Rune = { "E0E6FF", N } },
	Solar = { Main = { "F29A1A", F, 0.3 }, Dark = { "B04A0A", F, 0.2 }, Light = { "FFE07A", F, 0.3 }, Accent = { "FFD23F", N }, Rune = { "FFB52E", N } },
	Comet = { Main = { "7FC4EE", I }, Dark = { "2E5A8A", M.Slate }, Light = { "F0FAFF", M.Snow }, Accent = { "9FD8FF", G, 0.3, 0.1 }, Rune = { "CFEFFF", N } },
	Nebula = { Main = { "B03A9E", G, 0.3, 0.05 }, Dark = { "3A1060", P, 0.2 }, Light = { "FFA0E6", G, 0.3, 0.1 }, Accent = { "6BC8FF", N }, Rune = { "FF6BD5", N } },
	Phantom = { Main = { "A898E8", P, 0, 0.45 }, Dark = { "5A4A9A", P, 0, 0.4 }, Light = { "E8E0FF", P, 0, 0.35 }, Accent = { "D8D0FF", N, 0, 0.3 }, Rune = { "B8A8FF", N } },
	Prism = { hue = { 0, 1, 0.3, 1 }, mat = G, refl = 0.4, tr = 0.12, Light = { "FFFFFF", G, 0.4, 0.12 }, Accent = { "FFFFFF", N }, Rune = { "FFFFFF", N } },
	Royal = { Main = { "5A1E9A", M.Fabric }, Dark = { "2E0E55", M.Fabric }, Light = { "F2C24A", F, 0.35 }, Accent = { "FFD23F", F, 0.4 }, Rune = { "D9B0FF", N } },
	Ancient = { Main = { "9C8A66", M.Slate }, Dark = { "5A6A38", M.Grass }, Light = { "D9C9A0", M.Limestone }, Accent = { "B39A60", M.Cobblestone }, Rune = { "5AE0C8", N } },
	Runic = { Main = { "2E3A5A", M.Slate }, Dark = { "141C30", M.Slate }, Light = { "6A7A9A", M.Slate }, Accent = { "4BE3FF", N }, Rune = { "4BE3FF", N } },
	Celestial = { Main = { "F2E6B8", M.Marble }, Dark = { "C9A85A", F, 0.3 }, Light = { "FFFDF2", M.Marble }, Accent = { "FFE07A", F, 0.4 }, Rune = { "FFF0A0", N } },
	Infernal = { Main = { "2A0A08", M.Basalt }, Dark = { "5A1008", M.CrackedLava }, Light = { "6A2A1A", M.Basalt }, Accent = { "FF3A0A", N }, Rune = { "FF2A00", N } },
	Angelic = { Main = { "F5F2EA", M.Marble }, Dark = { "D9C890", F, 0.3 }, Light = { "FFFFFF", P, 0.1 }, Accent = { "FFE07A", F, 0.4 }, Rune = { "FFFBE0", N } },
	Void = { Main = { "1A1028", G, 0.35 }, Dark = { "07040C", P, 0.2 }, Light = { "3A2A55", P, 0.1 }, Accent = { "8A5AFF", N }, Rune = { "9A6AFF", N } },
	Cosmic = { Main = { "2A2A8A", G, 0.3 }, Dark = { "10103A", P, 0.2 }, Light = { "E08AFF", P, 0.2 }, Accent = { "7A5CFF", N }, Rune = { "A08AFF", N } },
	Quantum = { Main = { "0FA89A", G, 0.35, 0.1 }, Dark = { "064A44", G, 0.3 }, Light = { "9AFFF0", G, 0.3, 0.1 }, Accent = { "00FFD5", N }, Rune = { "00FFD5", N } },
	Eternal = { Main = { "F5C6DE", P, 0.3 }, Dark = { "C97AA6", P, 0.2 }, Light = { "FFF5FA", P, 0.25 }, Accent = { "FFD98A", F, 0.4 }, Rune = { "FFD9F0", N } },
	Divine = { Main = { "F2C230", F, 0.35 }, Dark = { "B07A10", F, 0.25 }, Light = { "FFF8E0", P, 0.2 }, Accent = { "FFFFFF", N }, Rune = { "FFE45C", N } },
	Supreme = { Main = { "D11E7E", F, 0.35 }, Dark = { "5A0A36", F, 0.2 }, Light = { "FFB0D8", F, 0.3 }, Accent = { "FFD23F", F, 0.4 }, Rune = { "FF4FA3", N } },
	Omega = { Main = { "7FC21A", F, 0.3 }, Dark = { "0E1408", P, 0.2 }, Light = { "D6FF8A", F, 0.3 }, Accent = { "C8FF3A", N }, Rune = { "C8FF3A", N } },
	Infinity = { hue = { 0, 1, 0.65, 1 }, mat = F, refl = 0.35, Light = { "FFF0FA", F, 0.3 }, Accent = { "FFFFFF", N }, Rune = { "FFFFFF", N } },
}
MutationLooks.SKIN = SKIN

local function skin(m: Model, info, S)
	for _, p in m:GetChildren() do
		local role = p:GetAttribute("Role")
		if not role or p:GetAttribute("Keep") or not p:IsA("BasePart") then continue end
		local second = role:match("%d") ~= nil -- Main2 and so on: a touch darker than its twin
		role = role:gsub("%d", "")
		if role == "Face" or role == "Eye" or role == "Iris" or role == "Glint" or role == "Mut" then continue end
		local e = S[role]
		local col, mat, refl, tr
		if not e and (S.hue or S.alt) and role ~= "Rune" then
			local j = info.byName[p:GetAttribute("Joint")]
			local ji = (j and j.i or 1) + (if role == "Accent" then 3 elseif role == "Dark" then 1 else 0)
			if S.hue then
				local h = S.hue[1] + ((ji * 0.17) % 1) * (S.hue[2] - S.hue[1])
				col = Color3.fromHSV(h % 1, S.hue[3] * (if role == "Dark" then 1.1 else 1), S.hue[4] * (if role == "Dark" then 0.62 else 1))
			else
				col = C(S.alt[ji % 2 + 1])
			end
			mat, refl, tr = S.mat or P, S.refl or 0, S.tr or 0
		else
			e = e or S.Main or { "FFFFFF", P }
			col, mat, refl, tr = C(e[1]), e[2], e[3] or 0, e[4] or 0
		end
		if second and role ~= "Rune" then
			local h, s, v = col:ToHSV()
			col = Color3.fromHSV(h, s, v * 0.82)
		end
		if S.keep then col = col:Lerp(p.Color, S.keep) end
		p.Color, p.Material, p.Reflectance = col, mat, refl
		p.Transparency = math.max(p.Transparency, tr)
	end
end

---------------------------------------------------------------- where things go on a critter
-- in TEMPLATE space (ground at y = 0, facing -Z). c / s = the Body joint's box, u = its average side, top = its top,
-- R = how far orbiting things circle. hj = the joint the eyes are on, em = between the eyes, hw = head width,
-- ht = the top of the head just behind the eyes.
local anchorCache = {}
local function measure(c: Vector3, s: Vector3, eyes: { BasePart }, headParts: (string) -> { BasePart }?)
	local u = (s.X + s.Y + s.Z) / 3
	local A = { c = c, s = s, u = u, top = c.Y + s.Y / 2, R = math.max(s.X, s.Z) * 0.5 + u * 0.35, pivot = c, hj = "Body" }
	local el, eh
	for _, e in eyes do
		el = if el then el:Min(e.Position - e.Size / 2) else e.Position - e.Size / 2
		eh = if eh then eh:Max(e.Position + e.Size / 2) else e.Position + e.Size / 2
	end
	if el then
		A.em = (el + eh) / 2
		A.spread = math.max(eh.X - el.X, u * 0.25)
	else
		A.em = V3(c.X, c.Y + s.Y * 0.3, c.Z - s.Z * 0.42)
		A.spread = s.X * 0.5
	end
	local hw, topY = A.spread * 1.5, A.em.Y + A.spread * 0.45
	local list = headParts and headParts(A.hj)
	if list and #list > 0 then
		local hl, hh
		for _, p in list do
			hl = if hl then hl:Min(p.Position - p.Size / 2) else p.Position - p.Size / 2
			hh = if hh then hh:Max(p.Position + p.Size / 2) else p.Position + p.Size / 2
		end
		hw = math.clamp(hh.X - hl.X, A.spread * 1.1, A.spread * 2.2)
		topY = math.clamp(hh.Y, A.em.Y + A.spread * 0.25, A.em.Y + hw * 0.6)
	end
	A.hw = hw
	A.ht = V3(A.em.X, topY, A.em.Z + hw * 0.22)
	return A
end
local function toadAnchors(kind: string, info)
	local A = anchorCache[kind]
	if A and A.tpl == info.tpl then return A end
	local eyes, byJoint = {}, {}
	for _, p in info.tpl:GetChildren() do
		if not p:IsA("BasePart") then continue end
		local j = p:GetAttribute("Joint") or "Body"
		byJoint[j] = byJoint[j] or {}
		table.insert(byJoint[j], p)
		local r = p:GetAttribute("Role")
		if r == "Eye" or r == "Iris" then table.insert(eyes, p) end
	end
	-- the head: the eyes on "Head" (hydras: the first head), else the front-most eyes
	local hj
	for _, e in eyes do if e:GetAttribute("Joint") == "Head" then hj = "Head" end end
	if not hj and eyes[1] then
		table.sort(eyes, function(a, b) return a.Position.Z < b.Position.Z end)
		hj = eyes[1]:GetAttribute("Joint")
	end
	hj = hj or "Body"
	local mine = {}
	for _, e in eyes do if e:GetAttribute("Joint") == hj then table.insert(mine, e) end end
	local got = measure(info.center, info.size, mine, function()
		return if hj ~= "Body" then byJoint[hj] else nil
	end)
	got.hj, got.tpl = hj, info.tpl
	anchorCache[kind] = got
	return got
end

---------------------------------------------------------------- add-ons
local count = 0
-- put(piece, onHead, cf, k, colour, material, o) : one kit piece (or "Block", o.size) at cf (template space), k times
-- its Blender size. o = { refl, tr, spin (radians per second round the body), stretch = Vector3 }
local function maker(m: Model, ground: CFrame, A, toad: boolean, out)
	return function(name: string, onHead: boolean, cf: CFrame, k: number, col: string, mat: Enum.Material, o)
		o = o or {}
		local p, kcf
		if name == "Block" then
			p = Instance.new("Part")
			p.Size = o.size
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			kcf = CFrame.identity
		else
			kit = kit or RS:FindFirstChild("MutationKit")
			local src = kit and kit:FindFirstChild(name)
			if not src then return end
			p = src:Clone()
			p.Size = src.Size * k * (o.stretch or Vector3.one)
			kcf = CF(src.Position * k) * src.CFrame.Rotation
		end
		count += 1
		local rest = cf * kcf
		p.Name = "Mut_" .. name .. count
		p.Color, p.Material, p.Reflectance, p.Transparency = C(col), mat, o.refl or 0, o.tr or 0
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow, p.Massless = true, false, false, false, false, true
		p.CFrame = ground * rest
		p:SetAttribute("Keep", true) -- (the face rules: not lightened by the hatch, not recoloured again)
		p:SetAttribute("MutAddon", true)
		if toad then
			p:SetAttribute("Joint", if onHead then A.hj else "Body")
			p:SetAttribute("MutRest", rest)
			if o.spin then
				p:SetAttribute("MutSpin", o.spin)
				p:SetAttribute("MutPivot", A.pivot)
			end
		end
		p.Parent = m
		if out then table.insert(out, p) end
	end
end

local function back(A, fx: number, fz: number, sink: number?): Vector3 -- a point on top of the body
	return V3(A.c.X + A.s.X * fx, A.top - A.s.Y * (sink or 0.12), A.c.Z + A.s.Z * fz)
end
local function orbit(A, a: number, R: number, y: number): CFrame -- on the circle round the body, facing out
	local d = V3(math.sin(a), 0, math.cos(a))
	local pos = V3(A.c.X, y, A.c.Z) + d * R
	return CFrame.lookAt(pos, pos + d)
end
local function crystals(put, A, col, mat, tr)
	-- (the eyes on the body itself or a head right on top of it, birds: keep the crystals behind them)
	local z = if A.hj == "Body" or A.em.Y > A.top - A.s.Y * 0.35 then 0.32 else 0
	put("Crystal", false, CF(back(A, 0, -0.05 + z)) * ANG(rad(-12), 0, 0), A.u * 0.6, col, mat, { refl = 0.3, tr = tr })
	put("Crystal", false, CF(back(A, -0.18, 0.18 + z)) * ANG(rad(10), 0, rad(28)), A.u * 0.42, col, mat, { refl = 0.3, tr = tr })
	put("Crystal", false, CF(back(A, 0.18, -0.15 + z)) * ANG(rad(-6), 0, rad(-28)), A.u * 0.4, col, mat, { refl = 0.3, tr = tr })
end
local function halo(put, A, col, mat)
	put("Halo", true, CF(A.ht + V3(0, A.hw * 0.4, 0)) * ANG(rad(-12), 0, 0), A.hw * 0.95, col, mat, { tr = 0.05 })
end
local function wings(put, A, col, mat, refl)
	for _, side in { -1, 1 } do
		local pos = V3(A.c.X + side * A.s.X * 0.2, A.top - A.s.Y * 0.08, A.c.Z - A.s.Z * 0.12)
		-- the kit wing grows towards -X (the critter's left); the right one is the same turned round
		local turn = if side < 0 then ANG(0, rad(28), rad(-12)) else ANG(0, math.pi, 0) * ANG(0, rad(-28), rad(-12))
		put("Wing", false, CF(pos) * turn, A.u * 0.85, col, mat, { refl = refl })
	end
end
local function corona(put, A, col, k)
	put("Corona", true, CF(A.em.X, A.em.Y + A.hw * 0.12, A.em.Z + A.hw * 0.5), A.hw * (k or 1.15), col, N, { tr = 0.15 })
end
local function crown(put, A, k, gold, gem)
	local at = CF(A.ht - V3(0, A.hw * 0.08, 0))
	put("Crown", true, at, A.hw * k, gold, F, { refl = 0.4 })
	put("CrownGem", true, at, A.hw * k, gem, N)
end
local function clouds(put, A, n, cols, mat, tr, spin, size)
	for i = 1, n do
		local y = A.c.Y + A.s.Y * (if i % 2 == 0 then 0.25 else -0.1)
		put("Cloud", false, orbit(A, (i - 1) * 2 * math.pi / n, A.R, y), A.u * (size or 0.4), cols[(i - 1) % #cols + 1], mat, { tr = tr, spin = spin })
	end
end
local function stars(put, A, n, col, k, spin, a0, yk)
	for i = 1, n do
		put("Star", false, orbit(A, (a0 or 0.4) + (i - 1) * 2 * math.pi / n, A.R * 1.05, A.c.Y + A.s.Y * (yk or 0.45)), A.u * k, col, N, { spin = spin })
	end
end
local function ring(put, A, tilt: CFrame, col, k, spin, tr)
	local R = math.max(A.s.X, A.s.Z) * 0.5 + A.u * 0.35
	put("Ring", false, CF(A.c) * tilt, R / 0.5 * (k or 1), col, N, { tr = tr or 0.15, spin = spin })
end

local ADDON = {}
ADDON.Leafy = function(put, A)
	for _, side in { -1, 1 } do
		put("Petal", true, CF(A.ht + V3(side * A.hw * 0.08, -A.hw * 0.08, 0)) * ANG(rad(-12), 0, rad(-side * 32)), A.hw * 0.55, "4FCB3A", P, { refl = 0.1 })
	end
end
ADDON.Frosty = function(put, A) crystals(put, A, "CFF2FF", I, 0.05) end
ADDON.Rainbow = function(put, A)
	local R = A.s.X * 0.5 + A.u * 0.3
	for i, col in { "FF4A5A", "FFE14A", "4AB8FF" } do
		put("Arc", false, CF(A.c), R * (1 - (i - 1) * 0.2) / 0.5, col, N, { tr = 0.1 })
	end
end
local function bolts(put, A, col)
	for _, side in { -1, 1 } do
		put("Bolt", false, CF(A.c.X + side * (A.s.X / 2 + A.u * 0.22), A.c.Y + A.s.Y * 0.15, A.c.Z - A.s.Z * 0.15) * ANG(0, rad(90), rad(side * 12)), A.u * 0.75, col, N)
	end
end
ADDON.Electric = function(put, A) bolts(put, A, "FFF23A") end
ADDON.Plasma = function(put, A) bolts(put, A, "D07BFF") end
ADDON.Pixel = function(put, A)
	for i, d in { { -0.4, 0.25, 0.1, 0.22, "5AF0C8" }, { 0.35, 0.4, -0.2, 0.16, "FF5AA0" }, { 0.05, 0.55, 0.3, 0.12, "FFE14A" } } do
		local e = A.u * d[4]
		put("Block", false, CF(A.c.X + A.s.X * d[1], A.top + A.u * d[2], A.c.Z + A.s.Z * d[3]), 1, d[5], P, { size = V3(e, e, e), spin = 0.5 })
	end
end
ADDON.Glitch = function(put, A)
	for i, d in { { -1, 0.1, -0.1, "FF00E6" }, { 1, -0.05, 0.15, "00FFF0" }, { -1, -0.2, 0.3, "00FFF0" } } do
		put("Block", false, CF(A.c.X + d[1] * (A.s.X / 2 + A.u * 0.08), A.c.Y + A.s.Y * d[2], A.c.Z + A.s.Z * d[3]), 1, d[4], N,
			{ size = V3(A.u * 0.06, A.u * 0.14, A.u * (0.35 + i * 0.1)), tr = 0.25 })
	end
end
local function wisps(put, A, n, col)
	for i = 1, n do
		local fx = if n == 2 then (i - 1.5) * 0.3 else (i - 2) * 0.25
		put("Wisp", false, CF(back(A, fx, 0.05 + (i % 2) * 0.25, 0.05)) * ANG(rad(15), 0, rad(-fx * 40)), A.u * 0.6, col, N, { tr = 0.45 })
	end
end
ADDON.Ghostly = function(put, A) wisps(put, A, 2, "E6F0FF") end
ADDON.Phantom = function(put, A) wisps(put, A, 3, "C8B8FF") end
ADDON.Starry = function(put, A) stars(put, A, 3, "FFE680", 0.32, 0.8) end
ADDON.Diamond = function(put, A) crystals(put, A, "E8FBFF", G, 0.12) end
ADDON.Ruby = function(put, A) crystals(put, A, "E0143A", G, 0.1) end
ADDON.Emerald = function(put, A) crystals(put, A, "1FC46A", G, 0.1) end
ADDON.Sapphire = function(put, A) crystals(put, A, "2F5BFF", G, 0.1) end
ADDON.Toxic = function(put, A)
	for _, d in { { -0.5, -0.1, -0.15 }, { 0.5, -0.2, 0.2 }, { 0, 0.05, 0.5 } } do
		local k = A.u * 0.3
		put("Drip", false, CF(A.c.X + A.s.X * d[1] * 0.95, A.c.Y + A.s.Y * d[2] - k * 0.45, A.c.Z + A.s.Z * d[3]), k, "A6FF00", N, { tr = 0.1 })
	end
end
ADDON.Aurora = function(put, A)
	local R = A.s.X * 0.5 + A.u * 0.35
	for i, col in { "6BFFD8", "B06BFF" } do
		put("Arc", false, CF(A.c.X, A.c.Y, A.c.Z + A.s.Z * (i - 1.5) * 0.4), R * (1 - (i - 1) * 0.12) / 0.5, col, N, { tr = 0.45, stretch = V3(1, 1, 6) })
	end
end
ADDON.Galaxy = function(put, A)
	clouds(put, A, 4, { "2A1845", "3A2060" }, P, 0.3, 0.45)
	stars(put, A, 2, "FFFFFF", 0.22, 0.45, 0.8, 0.5)
end
ADDON.Nebula = function(put, A)
	clouds(put, A, 4, { "E05AC0", "5A7BE0" }, P, 0.3, 0.4)
	stars(put, A, 1, "FFFFFF", 0.24, 0.4, 0.8, 0.5)
end
ADDON.Lunar = function(put, A)
	put("Moon", false, orbit(A, 0.6, A.R * 1.05, A.c.Y + A.s.Y * 0.5), A.u * 0.6, "D8E0FA", N, { spin = 0.6 })
end
ADDON.Solar = function(put, A) corona(put, A, "FFB52E") end
ADDON.Comet = function(put, A)
	put("Crystal", false, CF(back(A, 0, -0.1)) * ANG(rad(35), 0, 0), A.u * 0.45, "BFE6FF", I)
	put("Crystal", false, CF(back(A, 0, 0.2)) * ANG(rad(55), 0, 0), A.u * 0.35, "BFE6FF", I)
end
ADDON.Prism = function(put, A)
	local base = back(A, 0, 0)
	put("Crystal", false, CF(base), A.u * 0.7, "FFFFFF", G, { refl = 0.4, tr = 0.2 })
	local tip = base + V3(0, A.u * 0.55, 0)
	local len = A.u * 1.1
	for i, col in { "FF5A5A", "5AFF7A", "5A8AFF" } do
		put("Block", false, CF(tip) * ANG(0, rad(-60 + (i - 1) * 60), 0) * ANG(rad(55), 0, 0) * CF(0, 0, len / 2), 1, col, N,
			{ size = V3(A.u * 0.05, A.u * 0.05, len), tr = 0.35 })
	end
end
ADDON.Royal = function(put, A) crown(put, A, 0.7, "FFD23F", "E0103A") end
ADDON.Ancient = function(put, A)
	local stone, moss = "8F8676", "4E7A2E"
	put("Shard", false, CF(back(A, 0.05, 0.1, 0.2)) * ANG(rad(18), 0, rad(-8)), A.u * 0.6, stone, M.Slate)
	put("ShardB", false, CF(back(A, -0.3, -0.25, 0.15)) * ANG(rad(-6), 0, rad(25)), A.u * 0.5, stone, M.Slate)
	put("Shard", false, CF(back(A, 0.3, -0.2, 0.18)) * ANG(rad(-5), 0, rad(-25)), A.u * 0.42, "7A7262", M.Slate)
	put("Moss", false, CF(back(A, -0.06, 0.02, 0.06)), A.u * 0.45, moss, M.Grass)
	put("Moss", false, CF(back(A, 0.24, -0.12, 0.06)), A.u * 0.35, moss, M.Grass)
end
ADDON.Runic = function(put, A)
	for i = 1, 3 do
		local cf = orbit(A, (i - 1) * 2 * math.pi / 3, A.R, A.c.Y + A.s.Y * 0.15)
		put("RuneStone", false, cf, A.u * 0.5, "3A4258", M.Slate, { spin = 0.5 })
		put("RuneGlyph", false, cf, A.u * 0.5, "4BE3FF", N, { spin = 0.5 })
	end
end
ADDON.Celestial = function(put, A)
	halo(put, A, "FFE88A", N)
	stars(put, A, 3, "FFF0A0", 0.25, 0.6)
end
ADDON.Infernal = function(put, A)
	for _, side in { -1, 1 } do
		local pos = V3(A.em.X + side * A.hw * 0.28, A.ht.Y - A.hw * 0.12, A.em.Z + A.hw * 0.2)
		local turn = if side < 0 then ANG(rad(20), 0, 0) else ANG(0, math.pi, 0) * ANG(rad(-20), 0, 0)
		put("Horn", true, CF(pos) * turn, A.hw * 0.7, "B8321A", F, { refl = 0.2 })
	end
end
ADDON.Angelic = function(put, A)
	halo(put, A, "FFF6C8", N)
	wings(put, A, "FFFFFF", P, 0.1)
end
ADDON.Void = function(put, A)
	local at = CF(A.c.X, A.top + A.u * 0.45, A.c.Z + A.s.Z * 0.35)
	put("Disc", false, at, A.u * 1.1, "07040C", P)
	put("Ring", false, at * ANG(rad(90), 0, 0), A.u * 1.15, "9A6AFF", N)
	clouds(put, A, 2, { "1A0A2A" }, P, 0.15, 0.5)
end
ADDON.Cosmic = function(put, A)
	ring(put, A, ANG(rad(12), 0, rad(8)), "B7A8FF")
	clouds(put, A, 3, { "2A2A70", "4A2A80" }, P, 0.3, 0.5, 0.35)
end
ADDON.Quantum = function(put, A)
	for i = 0, 2 do ring(put, A, ANG(0, rad(i * 60), 0) * ANG(rad(70), 0, 0), "00FFD5", 0.85, 0.8, 0.25) end
	put("Orb", false, orbit(A, 0, A.R * 0.85, A.c.Y + A.s.Y * 0.2), A.u * 0.18, "FFFFFF", N, { spin = 1.3 })
end
ADDON.Eternal = function(put, A)
	local base = V3(A.c.X, A.top - A.s.Y * 0.1, A.c.Z + A.s.Z * 0.3)
	for a = -60, 60, 30 do
		put("Petal", false, CF(base) * ANG(0, 0, rad(a)), A.u * 0.75, "FFD0E8", P, { refl = 0.3, tr = 0.1 })
	end
	halo(put, A, "FFD98A", N)
end
ADDON.Divine = function(put, A)
	halo(put, A, "FFF2A0", N)
	wings(put, A, "FFE07A", F, 0.3)
	corona(put, A, "FFE45C", 1.05)
end
ADDON.Supreme = function(put, A)
	crown(put, A, 0.9, "FFD23F", "FF4FA3")
	for i = 1, 2 do
		put("Crystal", false, orbit(A, i * math.pi, A.R, A.c.Y + A.s.Y * 0.3), A.u * 0.35, "FF4FA3", G, { refl = 0.3, tr = 0.12, spin = 0.7 })
	end
	corona(put, A, "FF8AC8", 1.25)
end
ADDON.Omega = function(put, A)
	put("Omega", true, CF(A.ht + V3(0, A.hw * 0.6, 0)), A.hw * 0.9, "C8FF3A", N)
	for i = 1, 2 do
		put("Shard", false, orbit(A, i * math.pi + 0.5, A.R, A.c.Y), A.u * 0.35, "2E4A0A", G, { refl = 0.3, spin = 0.7 })
	end
end
ADDON.Infinity = function(put, A)
	put("Fig8", true, CF(A.ht + V3(0, A.hw * 0.6, 0)), A.hw * 1.2, "FF7BE0", N)
	ring(put, A, ANG(rad(70), 0, 0), "FFFFFF", 0.9, 0.6, 0.3)
	ring(put, A, ANG(0, rad(90), 0) * ANG(rad(70), 0, 0), "FFFFFF", 0.9, 0.6, 0.3)
	stars(put, A, 2, "FFFFFF", 0.22, 0.6)
end
MutationLooks.ADDON = ADDON

---------------------------------------------------------------- particles (at most 2) and the light
local TEX = {
	sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	fire = "rbxasset://textures/particles/fire_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
	bubble = "rbxasset://textures/particles/explosion01_core_main.dds",
}
-- { kind, colour (or "rainbow"), rate }
local FX = {
	Shiny = { { "sparkle", "FFF6B0", 3 } }, Leafy = { { "sparkle", "7CFF6B", 3 } }, Bubbly = { { "bubble", "BFF3FF", 4 } },
	Fuzzy = { { "sparkle", "FFE2B8", 2 } }, Golden = { { "sparkle", "FFD23F", 5 } }, Frosty = { { "snow", "FFFFFF", 6 } },
	Toasty = { { "fire", "FF9B4A", 5 } }, Sparkly = { { "sparkle", "FFE9FF", 9 } }, Minty = { { "sparkle", "8CFFD0", 4 } },
	Candy = { { "sparkle", "rainbow", 6 } }, Silver = { { "sparkle", "FFFFFF", 5 } }, Crystal = { { "sparkle", "A8E8FF", 5 } },
	Neon = { { "sparkle", "39FF88", 5 } }, Rainbow = { { "sparkle", "rainbow", 7 } }, Shadow = { { "smoke", "3A3050", 4 } },
	Lava = { { "fire", "FF5A1F", 8 } }, Ocean = { { "bubble", "7FE0FF", 4 } }, Electric = { { "spark", "FFF23A", 6 } },
	Pixel = { { "sparkle", "5AF0C8", 4 } }, Ghostly = { { "smoke", "E6F0FF", 4 } }, Starry = { { "sparkle", "FFE680", 6 } },
	Diamond = { { "sparkle", "FFFFFF", 6 } }, Ruby = { { "sparkle", "FF6F86", 6 } }, Emerald = { { "sparkle", "7FF0B0", 6 } },
	Sapphire = { { "sparkle", "7F9CFF", 6 } }, Toxic = { { "bubble", "A6FF00", 4 } }, Glitch = { { "sparkle", "FF00E6", 4 }, { "sparkle", "00FFF0", 4 } },
	Plasma = { { "spark", "D07BFF", 6 } }, Aurora = { { "sparkle", "6BFFD8", 5 } }, Galaxy = { { "smoke", "2A1845", 4 }, { "sparkle", "FFFFFF", 4 } },
	Lunar = { { "sparkle", "E0E6FF", 5 } }, Solar = { { "fire", "FFB52E", 7 } }, Comet = { { "trail", "BFE6FF", 14 } },
	Nebula = { { "smoke", "E05AC0", 4 }, { "sparkle", "FFFFFF", 3 } }, Phantom = { { "smoke", "B8A8FF", 4 } },
	Prism = { { "sparkle", "rainbow", 7 } }, Royal = { { "sparkle", "FFD23F", 5 } }, Ancient = { { "dust", "C9B88A", 3 } },
	Runic = { { "sparkle", "4BE3FF", 5 } }, Celestial = { { "sparkle", "FFF0A0", 6 } }, Infernal = { { "fire", "FF2A00", 8 } },
	Angelic = { { "sparkle", "FFFFFF", 5 } }, Void = { { "smoke", "1A0A2A", 4 }, { "implode", "9A6AFF", 6 } },
	Cosmic = { { "smoke", "3A3090", 3 }, { "sparkle", "FFFFFF", 4 } }, Quantum = { { "sparkle", "00FFD5", 6 } },
	Eternal = { { "sparkle", "FFD9F0", 6 } }, Divine = { { "sparkle", "FFE45C", 7 }, { "rays", "FFF2A0", 3 } },
	Supreme = { { "sparkle", "FF4FA3", 6 }, { "fire", "FF4FA3", 5 } }, Omega = { { "sparkle", "C8FF3A", 5 }, { "spark", "C8FF3A", 4 } },
	Infinity = { { "sparkle", "rainbow", 7 }, { "sparkle", "FFFFFF", 3 } },
}
local RAINBOW = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)), ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 230, 80)),
	ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 220, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 110, 255)) })
local function NS(a, b) return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) }) end
local function emitter(root: BasePart, spec, u: number)
	local kind, col, rate = spec[1], spec[2], spec[3]
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "MutationFx"
	pe.Color = if col == "rainbow" then RAINBOW else ColorSequence.new(C(col))
	pe.LightEmission = 1
	pe.Texture = TEX.sparkle
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Rate = rate
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Speed = NumberRange.new(0.5, 1.5)
	local z = math.clamp(u / 2, 0.6, 2.5) -- particle size follows the critter (before ScaleTo, which scales them again)
	pe.Size = NS(0.35 * z, 0)
	if kind == "fire" then
		pe.Texture, pe.Acceleration, pe.Size = TEX.fire, V3(0, 4, 0), NS(0.5 * z, 0.1)
		pe.Transparency = NS(0.2, 1)
	elseif kind == "smoke" or kind == "dust" then
		pe.Texture, pe.LightEmission = TEX.smoke, 0
		pe.Transparency = NS(if kind == "dust" then 0.6 else 0.45, 1)
		pe.Size = NS(0.7 * z, 1.6 * z)
		pe.Lifetime = NumberRange.new(1.4, 2.2)
		pe.Speed = NumberRange.new(0.2, 0.6)
		if kind == "dust" then pe.Acceleration = V3(0, -0.5, 0) end
	elseif kind == "bubble" then
		pe.Texture, pe.LightEmission, pe.Acceleration = TEX.bubble, 0.3, V3(0, 2, 0)
		pe.Transparency = NumberSequence.new(0.4)
	elseif kind == "snow" then
		pe.Acceleration = V3(0, -2, 0)
	elseif kind == "spark" then
		pe.Speed, pe.Lifetime, pe.Size = NumberRange.new(3, 5), NumberRange.new(0.15, 0.3), NS(0.25 * z, 0)
	elseif kind == "trail" then -- a comet's tail, streaming out behind
		pe.EmissionDirection = Enum.NormalId.Back
		pe.SpreadAngle = Vector2.new(12, 12)
		pe.Speed, pe.Lifetime = NumberRange.new(3, 5), NumberRange.new(0.6, 1)
		pe.Size = NS(0.45 * z, 0)
	elseif kind == "implode" then -- pulled into the black hole
		pe.Shape, pe.ShapeStyle = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface
		pe.Speed = NumberRange.new(-2, -1.2)
		pe.Lifetime = NumberRange.new(0.6, 0.9)
	elseif kind == "rays" then
		pe.Size, pe.Transparency, pe.Lifetime = NS(1.4 * z, 0.4 * z), NS(0.5, 1), NumberRange.new(1, 1.5)
		pe.Speed = NumberRange.new(0.1, 0.3)
	end
	pe.Parent = root
	return pe
end

---------------------------------------------------------------- the whole look
local SPACE = { Galaxy = true, Cosmic = true, Nebula = true, Celestial = true, Divine = true, Eternal = true, Supreme = true, Void = true, Infinity = true }
local function lightAndFx(name: string, root: BasePart, tint: Color3, u: number)
	local light = Instance.new("PointLight")
	light.Color = tint
	light.Range = 7
	light.Brightness = if SPACE[name] then 1.2 else 0.6
	light.Parent = root
	for i, spec in FX[name] or { { "sparkle", tint:ToHex(), 4 } } do
		if i > 2 then break end
		emitter(root, spec, u)
	end
end

function MutationLooks.Has(name: string?): boolean return name ~= nil and SKIN[name] ~= nil end

function MutationLooks.Apply(m: Model, name: string, root: BasePart?): boolean
	local kind = m:GetAttribute("Toad")
	local info = kind and ToadCritters.Info(kind)
	local S = SKIN[name]
	if not (info and S and root) then return false end
	skin(m, info, S)
	local A = toadAnchors(kind, info)
	local ground = root.CFrame * CF(-info.center)
	if ADDON[name] then ADDON[name](maker(m, ground, A, true), A) end
	lightAndFx(name, root, if S.Rune then C(S.Rune[1]) else Color3.new(1, 1, 1), A.u)
	return true
end

-- the old brick / mesh critters: the add-ons on the model's box (no spin, nothing rides a joint)
function MutationLooks.AddOns(m: Model, name: string)
	if not ADDON[name] then return end
	local ground = m.WorldPivot * CF(0, -0.95, 0)
	local cf, size = m:GetBoundingBox()
	local c = ground:PointToObjectSpace(cf.Position)
	local eyes, head = {}, nil
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Name:find("Eye") and not p.Name:find("Shine") then
			local q = p:Clone()
			q.CFrame = ground:ToObjectSpace(p.CFrame)
			table.insert(eyes, q)
		elseif p:IsA("BasePart") and p.Name == "Head" then
			head = p
		end
	end
	local A = measure(c, size, eyes, function()
		if not head then return nil end
		local q = head:Clone()
		q.CFrame = ground:ToObjectSpace(head.CFrame)
		return { q }
	end)
	ADDON[name](maker(m, ground, A, false), A)
end

-- for the checks: what the add-ons of one mutation cost on a given critter model (parts, triangles)
function MutationLooks.Stats(m: Model)
	local parts, tris, fx = 0, 0, 0
	for _, p in m:GetDescendants() do
		if p:GetAttribute("MutAddon") then
			parts += 1
			local src = kit and kit:FindFirstChild((p.Name:gsub("^Mut_", ""):gsub("%d+$", "")))
			tris += if src then (src:GetAttribute("Tris") or 0) else 12
		elseif p:IsA("ParticleEmitter") or p:IsA("Beam") or p:IsA("Trail") then
			fx += 1
		end
	end
	return parts, tris, fx
end

return MutationLooks
