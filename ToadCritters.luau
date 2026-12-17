--[[
	ToadCritters (ReplicatedStorage, ModuleScript), 2026-12-16
	The critters in the Titan Toad's style. Made in Blender (Art/Critters/Toadstyle, HOW_TO_ADD_A_CRITTER.md), put here by
	ServerStorage.ToadInstall. One template per kind: ReplicatedStorage.ToadCritterModels.<Kind>, MeshParts standing on
	y = 0 facing -Z, with the attributes Joint (what moves) and Role (Main, Dark, Light, Accent, Face, Eye, Iris, Glint, Rune).

	ToadCritters.Has(kind)                  -> true when the kind has a switched-on template
	    Back to the old model: set the template's attribute Enabled = false (or the folder's, for all of them).
	ToadCritters.Place(kind, model, ground) -> Root, an invisible box around the body (the PrimaryPart, pivot 0.95 up)
	ToadCritters.Recolor(model, family, tint) -> a mutation's colours (CritterModels.ApplyMutation calls it)
	ToadCritters.Animate(model, t)          -> client, every frame: breathing, walking, hopping, swimming, flying, blinking.
	    It works out by itself whether the critter moves, swims in a pond or is held. Never move its parts yourself:
	    move the model (PivotTo).
	Always build through CritterModels.Build, which adds size, mutation and lights.
]]
local ToadCritters = {}
local folder = game:GetService("ReplicatedStorage"):WaitForChild("ToadCritterModels")
local sin, cos, abs, pi = math.sin, math.cos, math.abs, math.pi
local CF, ANG, ID = CFrame.new, CFrame.Angles, CFrame.identity

local LocalHide = require(game:GetService("ReplicatedStorage"):WaitForChild("LocalHide"))

function ToadCritters.Has(kind: string): boolean
	local tpl = folder:FindFirstChild(kind)
	return tpl ~= nil and tpl:GetAttribute("Enabled") ~= false and folder:GetAttribute("Enabled") ~= false
end

-- How each body type moves. step = leg swing while moving, rate = steps per stud, hop = jump height, hover = always up in
-- the air (bob), flap = { idle swing, moving swing, idle speed, moving speed }, wave = tail and segment swing.
local RIG = {
	quad    = { step = 0.5, rate = 1.5, hop = 0, flap = { 0.07, 0.3, 1.6, 6 }, wave = 0.2 },
	hopper  = { step = 0.5, rate = 1.1, hop = 0.5, flap = { 0.07, 0.3, 1.6, 6 }, wave = 0.12 },
	biped   = { step = 0.5, rate = 1.6, hop = 0.05, flap = { 0.07, 0.3, 1.6, 6 }, wave = 0.15 },
	bird    = { step = 0.55, rate = 2, hop = 0.05, flap = { 0.05, 0.35, 2, 9 }, wave = 0.07 },
	fish    = { step = 0.3, rate = 1, hop = 0, flap = { 0.25, 0.4, 3, 6 }, wave = 0.35, hover = 0.06 },
	snake   = { step = 0, rate = 1, hop = 0, flap = { 0.05, 0.2, 2, 5 }, wave = 0.3 },
	many    = { step = 0.28, rate = 2.4, hop = 0, flap = { 0.05, 0.3, 2, 8 }, wave = 0.12 },
	flyer   = { step = 0.1, rate = 1, hop = 0, flap = { 0.55, 0.7, 8, 12 }, wave = 0.15, hover = 0.14 },
	floater = { step = 0.1, rate = 1, hop = 0, flap = { 0.2, 0.3, 2, 4 }, wave = 0.18, hover = 0.12 },
}

---------------------------------------------------------------- what a template is made of (worked out once per kind)
-- How far this kind's legs may swing, and the two ends of every foot (2026-12-16, measured with
-- Art/Critters/Toadstyle/motion_check): long feet and neighbouring legs used to go through the ground and each other.
local function limits(info, boxes)
	local R = RIG[info.rig] or RIG.quad
	local step = R.step
	info.feet = {}
	local ends = {}
	for _, j in info.joints do
		local limb = j.word == "Leg" or (j.word == "Arm" and j.parent == info.body) -- (a gorilla's knuckles, a cane)
		if limb and not R.hover and info.rig ~= "many" then
			local foot = j
			for _, c in info.joints do if c.parent == j and (c.word == "Shin" or c.word == "Forearm") then foot = c end end
			local b = boxes[foot.name]
			if not b then continue end
			local lo, z0, z1, x = math.huge, math.huge, -math.huge, 0
			for _, p in b do lo = math.min(lo, p[1].Y) end
			for _, p in b do
				if p[1].Y < lo + 0.1 then z0, z1, x = math.min(z0, p[1].Z), math.max(z1, p[2].Z), (p[1].X + p[2].X) / 2 end
			end
			if j.word == "Leg" then
				step = math.min(step, math.max(0.2, 0.4 * (j.pivot.Y - lo) / math.max(0.05, j.pivot.Z - z0, z1 - j.pivot.Z)))
			elseif lo > 0.1 then
				continue
			end
			local f = { leg = j.i, foot = foot.i, y = lo, a = Vector3.new(x, lo, z0), b = Vector3.new(x, lo, z1), len = j.pivot.Y - lo }
			ends[j.name] = f
			table.insert(info.feet, f)
		elseif j.word == "Jaw" and boxes[j.name] then -- a chin near the ground opens less
			local lo, z = math.huge, math.huge
			for _, p in boxes[j.name] do lo, z = math.min(lo, p[1].Y), math.min(z, p[1].Z) end
			j.open = math.clamp(lo / math.max(0.1, j.pivot.Z - z), 0, 0.25)
		end
	end
	local f, b = ends.LegFR, ends.LegBR
	if info.rig == "quad" and f and b then
		local len = math.max(f.len, b.len)
		step = math.min(step, math.max(0.32, ((b.a.Z - f.b.Z) * 0.5 + len * 0.12) / len))
	end
	info.step = step
	info.rate = R.rate * (if step > 0 and info.rig ~= "hopper" then math.min(1.4, R.step / step) else 1) -- short steps: quicker
end

local infos = {}
local function infoOf(kind: string)
	local tpl = folder:FindFirstChild(kind)
	if not tpl then return nil end
	local info = infos[kind]
	if info and info.tpl == tpl then return info end
	info = { tpl = tpl, rig = tpl:GetAttribute("Rig") or "quad", rarity = tpl:GetAttribute("Rarity"), joints = {}, main = Color3.new(1, 1, 1) }
	local lo, hi, parents, boxes = Vector3.one * math.huge, -Vector3.one * math.huge, {}, {}
	for _, p in tpl:GetChildren() do
		if not p:IsA("BasePart") then continue end
		local jn = p:GetAttribute("Joint")
		if jn then
			boxes[jn] = boxes[jn] or {}
			table.insert(boxes[jn], { p.Position - p.Size / 2, p.Position + p.Size / 2 })
		end
		if jn == "Body" then
			lo, hi = lo:Min(p.Position - p.Size / 2), hi:Max(p.Position + p.Size / 2)
			if p:GetAttribute("Role") == "Main" then info.main = p.Color end
		end
	end
	info.center, info.size = (lo + hi) / 2, hi - lo
	info.toRoot = CF(-info.center)
	-- joints in order, parents first. Their names say what they do: LegFL = leg, front, left
	for _, c in tpl.Joints:GetChildren() do parents[c.Name] = c end
	local done = {}
	local function add(name)
		if done[name] then return done[name] end
		local c = parents[name]
		local par = c:GetAttribute("Parent")
		local pv = c:GetAttribute("Pivot")
		local word, num, fb, side = name:match("^(%a-)(%d*)([FB]?)([LR]?)$")
		if word == "" then word, side = name, "" end
		local j = { name = name, word = word, n = tonumber(num) or 1, back = fb == "B", left = side == "L",
			side = if side == "L" then -1 elseif side == "R" then 1 else 0, pivot = pv, at = CF(pv), un = CF(-pv), parent = if par ~= "" then add(par) else nil }
		table.insert(info.joints, j)
		j.i = #info.joints
		done[name] = j
		return j
	end
	local names = {}
	for n in parents do table.insert(names, n) end
	table.sort(names)
	if not parents.Body then error(kind .. ": no Body joint") end
	for _, n in names do add(n) end
	info.byName = done
	info.body = done.Body
	info.body.pivot, info.body.at, info.body.un = info.center, CF(info.center), CF(-info.center)
	limits(info, boxes)
	infos[kind] = info
	return info
end

-- the template's measurements (MutationLooks fits its add-ons with them): center / size of the Body joint, byName joints, tpl
function ToadCritters.Info(kind: string) return if folder:FindFirstChild(kind) then infoOf(kind) else nil end

---------------------------------------------------------------- building
function ToadCritters.Place(kind: string, m: Model, ground: CFrame): BasePart
	local info = infoOf(kind)
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = info.size
	root.CFrame = ground * CF(info.center)
	root.Color = info.main -- CritterModels takes the soft light's colour from here
	root.Transparency = 1
	root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = true, false, false, false, false
	root.PivotOffset = CF(-info.center + Vector3.new(0, 0.95, 0))
	root.Parent = m
	for _, p in info.tpl:GetChildren() do
		if not p:IsA("BasePart") then continue end
		local c = p:Clone()
		c.CFrame = ground * p.CFrame
		c.Parent = m
	end
	m:SetAttribute("Toad", kind) -- survives a rename (HeldCritter) and a :Clone()
	return root
end

---------------------------------------------------------------- mutations
-- The body takes the mutation's hue in three depths (so the shape stays readable), the face and eyes are never touched
-- and the runes always end up brighter than the body.
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local DEPTH = { Main = 0.72, Dark = 0.4, Light = 1, Accent = 0.92 }
local LOOK = { -- family -> material, reflectance, transparency
	metal = { Enum.Material.Foil, 0.15, 0 }, gem = { Enum.Material.Glass, 0, 0.12 }, ghost = { Enum.Material.SmoothPlastic, 0, 0.4 },
	ice = { Enum.Material.Ice, 0, 0 }, leafy = { Enum.Material.Grass, 0, 0 }, fuzzy = { Enum.Material.Fabric, 0, 0 },
	space = { Enum.Material.Glass, 0, 0 }, candy = { Enum.Material.SmoothPlastic, 0.1, 0 },
}
function ToadCritters.Recolor(m: Model, fam: string, tint: Color3)
	local info = infoOf(m:GetAttribute("Toad"))
	if not info then return end
	local h, s, v = tint:ToHSV()
	v = math.max(v, if fam == "dark" then 0.45 else 0.7) -- a very dark colour would hide the shape
	local look = LOOK[fam]
	for _, p in m:GetChildren() do
		local role = p:GetAttribute("Role")
		if not role or p:GetAttribute("Keep") then continue end
		local second = role:match("%d") ~= nil -- Main2 and so on: a touch darker than its twin
		role = role:gsub("%d", "")
		if role == "Rune" then
			p.Material = Enum.Material.Neon
			p.Color = if fam == "rainbow" then WHITE elseif fam == "dark" then Color3.fromHSV(h, s * 0.75, 1) else Color3.fromHSV(h, s * 0.8, 1) -- (Neon looks paler in the game than its colour)
			continue
		end
		local k = (DEPTH[role] or 0.8) * (if second then 0.82 else 1)
		local c
		if fam == "rainbow" then
			local j = info.byName[p:GetAttribute("Joint")]
			c = Color3.fromHSV(((j and j.i or 1) * 0.17 + (if role == "Accent" then 0.5 elseif second then 0.08 else 0)) % 1, if role == "Light" then 0.35 else 0.72, if role == "Dark" then 0.6 else 1)
		elseif fam == "dark" then
			c = Color3.fromHSV(h, math.min(s, 0.6), v * k * (if role == "Light" then 0.75 else 0.5))
		else
			if fam == "space" then k *= 0.62 end
			-- a darkened yellow turns olive: lean it towards orange, like real gold
			local hue = if h > 0.1 and h < 0.2 and role ~= "Light" then h - (h - 0.085) * (if role == "Dark" then 0.8 else 0.5) else h
			if hue ~= h and role == "Main" then k *= 1.2 end
			c = Color3.fromHSV(hue, if role == "Light" then s * 0.55 elseif role == "Accent" then s * 0.7 else s, math.min(v * k, 1))
		end
		p.Color = c
		if look then
			p.Material, p.Reflectance = look[1], look[2]
			p.Transparency = math.max(p.Transparency, look[3])
		end
	end
end

---------------------------------------------------------------- animation (client)
local function legPhase(rig, j)
	if rig == "many" then return j.n * pi * 0.3 + (if j.left then pi else 0) end
	if rig == "hopper" then return if j.back then 0 else 1.2 end
	return if j.left ~= j.back then 0 else pi -- diagonal pairs; on two legs left and right take turns
end
-- one joint's turn. q = { t, mv 0..1 moving, ph step phase, swim 0..1, held, R = the RIG row, rig = its name }
local function turn(j, q): CFrame?
	local w, t, R, mv = j.word, q.t, q.R, q.mv
	local swing = q.step
	if w == "Leg" or w == "Foot" then
		local p = legPhase(q.rig, j)
		if q.held then return ANG(sin(t * 5 + p) * 0.3, 0, 0) end
		if mv < 0.02 and q.swim < 0.02 and not R.hover then return nil end
		if q.rig == "many" and j.side ~= 0 then return ANG(0, sin(q.ph + p) * swing * mv, j.side * math.max(0, cos(q.ph + p)) * 0.2 * mv) end
		if q.swim > 0.5 then return ANG(sin(t * 5 + p) * 0.4, 0, 0) end
		return ANG(sin(q.ph + p) * swing * mv + (if R.hover then sin(t * 2 + p) * 0.12 else 0), 0, 0)
	elseif w == "Shin" then
		return ANG(-math.max(0, sin(q.ph + legPhase(q.rig, j) + 0.9)) * swing * mv, 0, 0)
	elseif w == "Arm" or w == "Forearm" then
		return ANG(sin(q.ph + (if j.left then pi else 0)) * swing * 0.6 * mv + sin(t * 1.8 + j.side) * 0.04, 0, j.side * (0.02 + sin(t * 1.8) * 0.02))
	elseif w == "Wing" or w == "WingTip" then
		local f, b = R.flap, math.max(mv, if q.held then 0.6 else 0)
		local late = if w == "WingTip" then -0.9 else 0
		local a = sin(t * f[3] + late) * f[1] * (1 - b) + sin(t * f[4] + late) * f[2] * b
		if q.rig == "bird" then a = (a + f[1] * (1 - b) + f[2] * b) * 0.5 end -- folded wings only open outwards, never into the body
		return ANG(0, 0, j.side * a)
	elseif w == "Fin" then
		return ANG(0, j.side * sin(t * R.flap[3] + j.n) * 0.15, j.side * sin(t * R.flap[3]) * R.flap[1])
	elseif w == "Neck" then
		return ANG(sin(t * 1.4) * 0.04 + sin(q.ph * 2) * 0.1 * mv, sin(t * 0.7) * 0.08, 0)
	elseif w == "Head" then
		local o = t + j.n * 1.7 -- hydras: every head on its own time
		return ANG(sin(o * 1.7) * 0.05 + sin(q.ph * 2) * 0.05 * mv, sin(o * 0.9) * 0.14 * (1 - mv * 0.6), sin(o * 0.6) * 0.03)
	elseif w == "Jaw" then
		return ANG(-math.max(0, sin(t * 0.8)) ^ 6 * (j.open or 0.25), 0, 0)
	elseif w == "Ear" then
		local k = math.max(0, sin(t * 0.9 + j.side * 0.5)) ^ 24 -- a quick flick now and then
		return ANG(sin(q.ph) * 0.15 * mv - sin(t * 22) * 0.18 * k, 0, j.side * -0.05 * sin(t * 1.3))
	elseif w == "Fluke" then -- whales and dolphins: the tail beats up and down, its tip (Fluke2) a little later
		return ANG(sin(t * 2.6 - (j.n - 1) * 0.9) * R.wave * 0.7 * (1 + mv * 0.3), 0, 0)
	elseif w == "Tail" or w == "Seg" or w == "Tentacle" then
		local o = q.tph - j.n * 0.9 + (if j.side ~= 0 then j.side * 0.8 else 0)
		if q.rig == "bird" then return ANG(sin(t * 1.5) * R.wave, sin(t * 0.8) * R.wave * 0.6, 0) end
		if w == "Tentacle" then return ANG(sin(o) * R.wave, 0, cos(o * 0.8) * R.wave) end
		return ANG(if q.rig == "snake" then 0 else sin(t * 1.1 - j.n) * 0.04, sin(o) * R.wave * (0.85 + mv * 0.3), 0)
	elseif w == "Claw" then
		return ANG(sin(t * 1.4 + j.side) * 0.06, j.side * (sin(t * 3) * 0.5 + 0.5) * 0.18, 0)
	elseif w == "Antenna" then
		return ANG(sin(t * 2 + j.side) * 0.08, sin(t * 1.3) * 0.08, 0)
	elseif w == "Halo" or w == "Orb" then
		return CF(0, sin(t * 1.6 + j.n) * 0.06, 0) * ANG(0, t * 0.6, 0)
	end
	return nil
end

local states = setmetatable({}, { __mode = "k" })
local function newState(model, root, info)
	local st = { root = root, info = info, parts = {}, joint = {}, rest = {}, welds = nil, cfs = {}, J = {}, eyes = {}, runes = {},
		count = #model:GetChildren(), check = 0, pos = root.Position, at = nil, mv = 0, ph = 0, lid = false, pulse = 0,
		held = model.Name == "HeldCritter", pond = model.Parent ~= nil and model.Parent.Name == "PondCritters" }
	st.seed = abs(root.Position.X * 7.1 + root.Position.Z * 3.3) % 60
	local rest = {}
	for _, p in info.tpl:GetChildren() do if p:IsA("BasePart") then rest[p.Name] = p.CFrame end end
	for _, p in model:GetChildren() do
		local j = p:IsA("BasePart") and info.byName[p:GetAttribute("Joint")]
		-- 2026-12-17: a mutation's add-on (MutationLooks) rides on a joint too, at its own MutRest; MutSpin = it circles MutPivot
		local r = j and (rest[p.Name] or p:GetAttribute("MutRest"))
		if not r then continue end
		table.insert(st.parts, p)
		table.insert(st.joint, j.i)
		table.insert(st.rest, r)
		local spin = p:GetAttribute("MutSpin")
		if spin then
			st.spin = st.spin or {}
			local pv = p:GetAttribute("MutPivot") or info.center
			st.spin[#st.parts] = { spin, CF(pv.X, 0, pv.Z), CF(-pv.X, 0, -pv.Z) }
		end
		if st.held then
			st.welds = st.welds or {}
			st.welds[#st.parts] = p:FindFirstChildOfClass("Weld") or false
		end
		local role = p:GetAttribute("Role")
		if role == "Eye" or role == "Iris" or role == "Glint" then table.insert(st.eyes, p) end -- everything that blinks (Iris, Glint: natural eyes)
		if info.rarity == "Mythic" and role and role:sub(1, 4) == "Rune" and p.Material == Enum.Material.Neon then table.insert(st.runes, { p, p.Color }) end
	end
	states[model] = st
	return st
end

function ToadCritters.Animate(model: Model, t: number)
	local kind, root = model:GetAttribute("Toad"), model.PrimaryPart
	local info = kind and root and infoOf(kind)
	if not info then return end
	local st = states[model]
	if not st or st.info ~= info or st.root ~= root then st = newState(model, root, info) end
	local dt = if st.at then math.clamp(t - st.at, 1 / 240, 0.2) else 1 / 60
	st.at = t
	st.check += dt
	if st.check > 0.5 then -- parts that streamed in or out
		st.check = 0
		if #model:GetChildren() ~= st.count or (model.Parent and model.Parent.Name == "PondCritters") ~= st.pond then
			local mv, ph, seed = st.mv, st.ph, st.seed
			st = newState(model, root, info)
			st.at, st.mv, st.ph, st.seed = t, mv, ph, seed
		end
	end
	local sc = root.Size.X / info.size.X
	local pos = root.Position
	local step = (pos - st.pos) * Vector3.new(1, 0, 1)
	st.pos = pos
	local go = step.Magnitude / sc -- in the critter's own studs, so giants take giant steps
	if go > 6 then go = 0 end -- a teleport
	local R = RIG[info.rig] or RIG.quad
	st.mv += (math.clamp(go / dt / 2, 0, 1) - st.mv) * math.min(1, dt * 8)
	st.ph += math.min(go, 8 * dt) * info.rate * 2
	local mv, tt = st.mv, t + st.seed
	-- 2026-12-17 (owner: "their tails move back and forth rapidly"): the tail's phase is summed frame by frame. It was
	-- sin(clock * speed) with the speed following the walk, so every small change of pace made the tail jump.
	st.tph = (st.tph or st.seed) + dt * (if R.hover or st.pond then 2.4 else 1.5 + math.min(mv, 1) * 2.1)
	local q = { t = tt, tph = st.tph, mv = if st.held then 0 else mv, ph = st.ph, swim = if st.pond then 1 else 0, held = st.held, R = R, rig = info.rig, step = info.step }

	-- the body: breathes, hops, sways in the water. Standing feet stay where they are
	local up, pitch, roll, loose = sin(tt * 2.1) * 0.018, 0, 0, 0
	if st.pond then
		up, pitch, roll, loose = sin(tt * 2.2) * 0.05, sin(tt * 2.2 + 1) * 0.04, sin(tt * 1.7) * 0.04, 1
	elseif R.hover or st.held then
		up, loose = sin(tt * 2) * (R.hover or 0.02), 1
		if R.hover and up < 0 and not info.tpl:GetAttribute("Floats") then up *= 0.2 end
	elseif mv > 0.02 then
		local h = abs(sin(st.ph * 0.5 * (if R.hop > 0.2 then 1 else 2)))
		up += (if R.hop > 0 then h * R.hop else h * 0.06) * mv
		if R.hop > 0.2 then pitch = sin(st.ph) * 0.12 * mv end -- level at take-off and landing
		loose = if R.hop > 0.2 then mv else 0
	end
	local J = st.J
	local body = info.body
	local B = CF(0, up, 0) * body.at * ANG(pitch, 0, roll) * body.un
	for i, j in info.joints do
		if j == body then J[i] = B continue end
		local par = J[j.parent.i]
		if j.parent == body and j.word == "Leg" and loose < 1 then par = if loose <= 0 then ID else ID:Lerp(B, loose) end
		local a = turn(j, q)
		J[i] = if a then par * j.at * a * j.un else par
	end
	if mv > 0.02 and not st.held and not st.pond then -- a foot that would go through the ground is lifted onto it
		for _, f in info.feet do
			local c = J[f.foot]
			local lift = f.y - math.min((c * f.a).Y, (c * f.b).Y)
			if lift > 0 then
				local v = Vector3.new(0, lift, 0)
				J[f.foot] = c + v
				if f.leg ~= f.foot then J[f.leg] += v end
			end
		end
	end
	local toRoot, rootCF, cfs = info.toRoot, root.CFrame, st.cfs
	local spin = st.spin
	for i, ji in st.joint do
		local s = spin and spin[i]
		local c = if s then toRoot * J[ji] * s[2] * ANG(0, tt * s[1], 0) * s[3] * st.rest[i] else toRoot * J[ji] * st.rest[i]
		if sc ~= 1 then c = c.Rotation + c.Position * sc end
		cfs[i] = c
	end
	if st.welds then -- in the hand: physics holds the parts, so the welds move
		for i, c in cfs do if st.welds[i] then st.welds[i].C0 = c end end
	else
		for i, c in cfs do cfs[i] = rootCF * c end
		if model:IsDescendantOf(workspace) then
			workspace:BulkMoveTo(st.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		else
			for i, p in st.parts do p.CFrame = cfs[i] end
		end
	end
	-- blink
	-- (not while a scene hides this critter: LocalHide owns the part then. lid stays as it was, so it catches up after)
	local lid = (tt % 4.3) < 0.11
	if lid ~= st.lid and not (st.eyes[1] and LocalHide.Has(st.eyes[1])) then
		st.lid = lid
		for _, p in st.eyes do p.LocalTransparencyModifier = if lid then 1 else 0 end
	end
	-- Mythic: the runes breathe
	if st.runes[1] and t - st.pulse > 0.1 then
		st.pulse = t
		local k = 0.5 + 0.5 * sin(tt * 2.4)
		for _, r in st.runes do
			if r[1].Material == Enum.Material.Neon then r[1].Color = r[2]:Lerp(BLACK, 0.28 * k) end
		end
	end
end

return ToadCritters
