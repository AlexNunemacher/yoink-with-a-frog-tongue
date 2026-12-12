--[[
	MeshCritters (ReplicatedStorage, ModuleScript), v163l
	The smooth Blender critters from the owner's turnaround sheets (References/2026-12-12 Starter Critter Model Sheets):
	Duckling, Snail, Turtle, Newt, Crayfish, Koi, Swan. Built by Art/Critters/critters.py, uploaded as model asset
	134894047549791 "Yoink Starter Critters"; templates in ReplicatedStorage.CritterMeshes.<Kind> (MeshParts facing -Z,
	feet on y = 0, box collision, no shadows). Each part has attributes Rig (which group moves), Mat (its colour name)
	and Keep (eyes, mouth, blush: a mutation doesn't recolour them).

	MeshCritters.Kinds[kind]             -> true for the kinds built here (they replace the brick ones)
	MeshCritters.Place(kind, model, ground) -> Body part. Clones the template into model, standing on the CFrame ground.
	MeshCritters.BuildModel(kind)        -> a standalone Model (client: spinning menu icons)
	MeshCritters.Animate(model, t)       -> idle animation (client, every frame): heads bob, tails wag, wings and
	                                        fins flap, claws pinch, legs paddle. Pivots come from each rig group's shape.
]]
local MeshCritters = {}

local folder = game:GetService("ReplicatedStorage"):WaitForChild("CritterMeshes")
MeshCritters.Kinds = {}
for _, m in folder:GetChildren() do MeshCritters.Kinds[m.Name] = true end

-- pivots, worked out once per kind from the template (template space: ground at y = 0)
local pivotCache = {}
local function pivotsOf(kind)
	local cached = pivotCache[kind]
	if cached then return cached end
	local tpl = folder[kind]
	local boxes = {}
	for _, p in tpl:GetChildren() do
		if not p:IsA("BasePart") then continue end
		local rig = p:GetAttribute("Rig")
		local h = p.Size / 2
		local b = boxes[rig]
		local lo, hi = p.Position - h, p.Position + h
		if b then b.lo, b.hi = b.lo:Min(lo), b.hi:Max(hi) else boxes[rig] = { lo = lo, hi = hi } end
	end
	local piv = {}
	for rig, b in boxes do
		local c = (b.lo + b.hi) / 2
		if rig == "Body" then
			continue
		elseif rig == "Head" then
			piv.Head = Vector3.new(0, b.lo.Y + (b.hi.Y - b.lo.Y) * 0.15, b.hi.Z) -- neck base: low and at the back
		elseif rig == "Tail" then
			piv.Tail = Vector3.new(0, c.Y, b.lo.Z) -- where it joins the body
		elseif rig == "Shell" then
			piv.Shell = Vector3.new(0, b.lo.Y, c.Z)
		elseif rig == "Antenna" then
			piv.Antenna = Vector3.new(0, b.lo.Y, b.lo.Z)
		else -- left/right pieces turn on their inner edge
			local inner = if c.X > 0 then b.lo.X else b.hi.X
			local y = if rig:find("^Leg") then b.hi.Y else c.Y
			local z = if rig:find("^Claw") then b.hi.Z else c.Z
			piv[rig] = Vector3.new(inner, y, z)
		end
	end
	local side = {}
	for rig, p in piv do side[rig] = if p.X >= 0 then 1 else -1 end
	pivotCache[kind] = { pivots = piv, side = side, body = tpl.Body.CFrame }
	return pivotCache[kind]
end

local sin, abs = math.sin, math.abs
local function A(x, y, z) return CFrame.Angles(x, y, z) end

-- idle animations: rig -> CFrame (around that rig's pivot); s = side (+1 / -1) of left/right pieces
local ANIM = {
	Duckling = function(t, s)
		local flap = abs(sin(t * 5)) * 0.5
		return { Head = A(sin(t * 3) * 0.08, sin(t * 1.3) * 0.12, 0), WingL = A(0, 0, s.WingL * flap), WingR = A(0, 0, s.WingR * flap),
			Tail = A(0, sin(t * 6) * 0.3, 0), LegL = A(sin(t * 6) * 0.3, 0, 0), LegR = A(-sin(t * 6) * 0.3, 0, 0) }
	end,
	Snail = function(t, s)
		return { Head = A(sin(t * 2.2) * 0.05, sin(t * 1.3) * 0.1, 0), Shell = A(0, 0, sin(t * 1.6) * 0.04) }
	end,
	Turtle = function(t, s)
		local w = sin(t * 2.5) * 0.15
		return { Head = A(sin(t * 1.7) * 0.06, sin(t * 1.1) * 0.15, 0), Tail = A(0, sin(t * 3) * 0.3, 0),
			LegFL = A(w, 0, 0), LegBR = A(w, 0, 0), LegFR = A(-w, 0, 0), LegBL = A(-w, 0, 0) }
	end,
	Newt = function(t, s)
		local w = sin(t * 3) * 0.2
		return { Head = A(0, sin(t * 1.5) * 0.15, 0), Tail = A(0, sin(t * 2.4) * 0.25, 0),
			LegFL = A(0, w, 0), LegBR = A(0, w, 0), LegFR = A(0, -w, 0), LegBL = A(0, -w, 0) }
	end,
	Crayfish = function(t, s)
		local pinch = (sin(t * 3) * 0.5 + 0.5) * 0.18
		return { ClawL = A(sin(t * 1.4) * 0.06, s.ClawL * pinch, 0), ClawR = A(sin(t * 1.4 + 1) * 0.06, s.ClawR * pinch, 0),
			Antenna = A(sin(t * 2) * 0.06, sin(t * 1.3) * 0.1, 0), Tail = A(sin(t * 1.8) * 0.06, 0, 0) }
	end,
	Koi = function(t, s)
		local f = abs(sin(t * 6)) * 0.4
		return { Tail = A(0, sin(t * 4) * 0.35, 0), FinL = A(0, 0, s.FinL * f), FinR = A(0, 0, s.FinR * f) }
	end,
	Swan = function(t, s)
		local f = abs(sin(t * 1.5)) * 0.08
		return { Head = A(sin(t * 1.2) * 0.05, sin(t * 0.8) * 0.08, 0), WingL = A(0, 0, s.WingL * f), WingR = A(0, 0, s.WingR * f) }
	end,
}

function MeshCritters.Place(kind: string, m: Model, ground: CFrame): BasePart
	local body
	for _, p in folder[kind]:GetChildren() do
		if not p:IsA("BasePart") then continue end
		local c = p:Clone()
		c.CFrame = ground * p.CFrame
		c.Parent = m
		if c.Name == "Body" then body = c end
	end
	-- upright pivot 0.95 above the feet, like every other critter
	body.PivotOffset = body.CFrame:ToObjectSpace(ground * CFrame.new(0, 0.95, 0))
	return body
end

function MeshCritters.BuildModel(kind: string): Model
	local m = Instance.new("Model")
	m.Name = kind
	m.PrimaryPart = MeshCritters.Place(kind, m, CFrame.new())
	for _, p in m:GetChildren() do if p:IsA("BasePart") then p.CanQuery = false end end
	return m
end

local rigs = setmetatable({}, { __mode = "k" })
function MeshCritters.Animate(model: Model, t: number)
	local info = MeshCritters.Kinds[model.Name] and pivotsOf(model.Name)
	local body = model:FindFirstChild("Body")
	if not (info and body and body:IsA("BasePart")) then return end
	local st = rigs[model]
	if not st then
		st = { rest = {}, phase = (abs(body.Position.X * 7.1 + body.Position.Z * 3.3)) % 6.28 }
		rigs[model] = st
	end
	-- the critter's own axes (x right, y up, -z front) at the body's centre; the body MeshPart itself is turned
	local tplBody = info.body
	local frame = body.CFrame * tplBody.Rotation:Inverse()
	local sc = body.Size.X / folder[model.Name].Body.Size.X -- Small / Huge critters are scaled models
	local angles = ANIM[model.Name](t + st.phase, info.side)
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then continue end
		local rig = part:GetAttribute("Rig")
		local ang = rig and angles[rig]
		local pv = rig and info.pivots[rig]
		if not (ang and pv) then continue end
		local rest = st.rest[part]
		if not rest then
			rest = frame:ToObjectSpace(part.CFrame)
			st.rest[part] = rest
		end
		local pivot = (pv - tplBody.Position) * sc
		part.CFrame = frame * CFrame.new(pivot) * ang * CFrame.new(-pivot) * rest
	end
end

return MeshCritters
