--[[
	DuckModel (ReplicatedStorage, ModuleScript), session 33
	The Duckling from the Blender reference sheet (Art/Duckling/Duckling.blend, made with build_duckling.py inside it),
	rebuilt in Roblox from the same 39 shapes: every ellipsoid is a Part with a Sphere SpecialMesh, the legs are cylinders.
	3.5 studs tall at size 1, facing -Z, feet on the ground. Colors are the sheet's palette.

	DuckModel.Build(add, tint?)   -> Body part. CritterModels' builder signature (wild + pond ducks, server).
	DuckModel.BuildModel(tint?)   -> a standalone Model (client: the spinning duck icons in menus).
	DuckModel.Animate(model, t)   -> waddle: wings flap, head bobs, tail wags, feet paddle. Call every frame on the client
	                                 (DuckAnimator: ducks in the world and the menu icons). Server positions stay put.
	Rig groups (attribute "Rig" on each part): Body, Head, WingL, WingR, Tail, LegL, LegR.
	The real mesh (Art/Duckling/Duckling.glb) can replace these shapes once its folder is approved for uploads.
]]
local DuckModel = {}

local function V(x, y, z) return Vector3.new(x, y, z) end
local function C(r, g, b) return Color3.fromRGB(r, g, b) end

-- { name, "S" ellipsoid | "C" cylinder, rig group, center (studs above the ground), size, X axis, Y axis, Z axis, color }
DuckModel.Parts = {
	{ "Body", "S", "Body", V(0.000, 1.120, 0.100), V(2.600, 2.240, 1.840), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 209, 59) },
	{ "Belly", "S", "Body", V(0.000, 1.020, -0.600), V(1.840, 1.100, 1.360), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 229, 102) },
	{ "ChestFeather", "S", "Body", V(0.000, 1.500, -1.100), V(0.185, 0.079, 0.320), V(-1.000, 0.000, 0.000), V(0.000, 0.000, -1.000), V(0.000, -1.000, -0.000), C(255, 229, 102) },
	{ "Head", "S", "Head", V(0.000, 2.300, -0.140), V(2.160, 2.000, 1.920), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 209, 59) },
	{ "LeftEye", "S", "Head", V(-0.423, 2.507, -1.001), V(0.280, 0.400, 0.140), V(-0.867, -0.403, 0.293), V(-0.293, 0.888, 0.355), V(-0.403, 0.222, -0.888), C(44, 37, 35) },
	{ "LeftEyeHighlight", "S", "Head", V(-0.484, 2.601, -1.059), V(0.104, 0.104, 0.040), V(-0.867, -0.403, 0.293), V(-0.293, 0.888, 0.355), V(-0.403, 0.222, -0.888), C(255, 255, 255) },
	{ "LeftEyeSparkle", "S", "Head", V(-0.421, 2.447, -1.063), V(0.050, 0.050, 0.024), V(-0.867, -0.403, 0.293), V(-0.293, 0.888, 0.355), V(-0.403, 0.222, -0.888), C(255, 255, 255) },
	{ "LeftCheek", "S", "Head", V(-0.710, 2.201, -0.859), V(0.380, 0.260, 0.070), V(-0.497, -0.671, 0.550), V(-0.550, 0.734, 0.398), V(-0.671, -0.105, -0.734), C(255, 153, 170) },
	{ "RightEye", "S", "Head", V(0.423, 2.507, -1.001), V(0.280, 0.400, 0.140), V(-0.867, 0.403, -0.293), V(0.293, 0.888, 0.355), V(0.403, 0.222, -0.888), C(44, 37, 35) },
	{ "RightEyeHighlight", "S", "Head", V(0.484, 2.601, -1.059), V(0.104, 0.104, 0.040), V(-0.867, 0.403, -0.293), V(0.293, 0.888, 0.355), V(0.403, 0.222, -0.888), C(255, 255, 255) },
	{ "RightEyeSparkle", "S", "Head", V(0.421, 2.447, -1.063), V(0.050, 0.050, 0.024), V(-0.867, 0.403, -0.293), V(0.293, 0.888, 0.355), V(0.403, 0.222, -0.888), C(255, 255, 255) },
	{ "RightCheek", "S", "Head", V(0.710, 2.201, -0.859), V(0.380, 0.260, 0.070), V(-0.497, 0.671, -0.550), V(0.550, 0.734, 0.398), V(0.671, -0.105, -0.734), C(255, 153, 170) },
	{ "Beak", "S", "Head", V(0.000, 2.150, -1.180), V(0.960, 0.700, 0.310), V(-1.000, 0.000, 0.000), V(0.000, -0.105, 0.995), V(0.000, 0.995, 0.105), C(255, 122, 26) },
	{ "BeakLower", "S", "Head", V(0.000, 1.990, -1.120), V(0.800, 0.580, 0.200), V(-1.000, 0.000, 0.000), V(0.000, 0.139, 0.990), V(0.000, 0.990, -0.139), C(255, 122, 26) },
	{ "Mouth", "S", "Head", V(0.000, 2.055, -1.080), V(0.740, 0.520, 0.100), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(168, 56, 26) },
	{ "HeadTuft_0", "S", "Head", V(0.074, 3.319, -0.080), V(0.141, 0.113, 0.400), V(-0.848, 0.530, 0.000), V(0.000, 0.000, 1.000), V(0.530, 0.848, 0.000), C(255, 209, 59) },
	{ "HeadTuft_1", "S", "Head", V(0.000, 3.396, -0.080), V(0.179, 0.143, 0.560), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 209, 59) },
	{ "HeadTuft_2", "S", "Head", V(-0.070, 3.313, -0.080), V(0.141, 0.113, 0.380), V(-0.848, -0.530, 0.000), V(0.000, 0.000, 1.000), V(-0.530, 0.848, 0.000), C(255, 209, 59) },
	{ "LeftWing", "S", "WingL", V(-1.283, 1.215, 0.259), V(0.361, 0.738, 0.880), V(-0.985, 0.174, 0.000), V(0.065, 0.369, 0.927), V(0.161, 0.913, -0.375), C(255, 209, 59) },
	{ "LeftWingFeather_0", "S", "WingL", V(-1.341, 1.000, 0.510), V(0.146, 0.146, 0.320), V(-0.985, 0.174, 0.000), V(-0.006, -0.034, -0.999), V(-0.174, -0.984, 0.035), C(255, 209, 59) },
	{ "LeftWingFeather_1", "S", "WingL", V(-1.322, 1.110, 0.573), V(0.146, 0.146, 0.320), V(-0.985, 0.174, 0.000), V(0.039, 0.222, -0.974), V(-0.169, -0.960, -0.225), C(255, 209, 59) },
	{ "LeftWingFeather_2", "S", "WingL", V(-1.303, 1.220, 0.636), V(0.146, 0.146, 0.320), V(-0.985, 0.174, 0.000), V(0.082, 0.462, -0.883), V(-0.153, -0.870, -0.469), C(255, 209, 59) },
	{ "RightWing", "S", "WingR", V(1.283, 1.215, 0.259), V(0.361, 0.738, 0.880), V(-0.985, -0.174, 0.000), V(-0.065, 0.369, 0.927), V(-0.161, 0.913, -0.375), C(255, 209, 59) },
	{ "RightWingFeather_0", "S", "WingR", V(1.341, 1.000, 0.510), V(0.146, 0.146, 0.320), V(-0.985, -0.174, 0.000), V(0.006, -0.034, -0.999), V(0.174, -0.984, 0.035), C(255, 209, 59) },
	{ "RightWingFeather_1", "S", "WingR", V(1.322, 1.110, 0.573), V(0.146, 0.146, 0.320), V(-0.985, -0.174, 0.000), V(-0.039, 0.222, -0.974), V(0.169, -0.960, -0.225), C(255, 209, 59) },
	{ "RightWingFeather_2", "S", "WingR", V(1.303, 1.220, 0.636), V(0.146, 0.146, 0.320), V(-0.985, -0.174, 0.000), V(-0.082, 0.462, -0.883), V(0.153, -0.870, -0.469), C(255, 209, 59) },
	{ "TailFeather_0", "S", "Tail", V(0.077, 1.465, 1.208), V(0.225, 0.180, 0.640), V(-0.883, 0.469, 0.000), V(-0.289, -0.544, 0.788), V(0.370, 0.696, 0.616), C(255, 209, 59) },
	{ "TailFeather_1", "S", "Tail", V(0.000, 1.535, 1.248), V(0.278, 0.223, 0.840), V(-1.000, 0.000, 0.000), V(0.000, -0.616, 0.788), V(0.000, 0.788, 0.616), C(255, 209, 59) },
	{ "TailFeather_2", "S", "Tail", V(-0.072, 1.456, 1.200), V(0.225, 0.180, 0.600), V(-0.883, -0.469, 0.000), V(0.289, -0.544, 0.788), V(-0.370, 0.696, 0.616), C(255, 209, 59) },
	{ "LeftLeg", "C", "LegL", V(-0.500, 0.280, 0.025), V(0.284, 0.320, 0.320), V(0.000, -0.984, -0.176), V(1.000, 0.000, -0.000), V(0.000, -0.176, 0.984), C(255, 122, 26) },
	{ "LeftFoot", "S", "LegL", V(-0.520, 0.090, -0.260), V(0.760, 0.880, 0.200), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "LeftToe_0", "S", "LegL", V(-0.285, 0.085, -0.648), V(0.280, 0.340, 0.170), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "LeftToe_1", "S", "LegL", V(-0.520, 0.085, -0.720), V(0.280, 0.340, 0.170), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "LeftToe_2", "S", "LegL", V(-0.755, 0.085, -0.648), V(0.280, 0.340, 0.170), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "RightLeg", "C", "LegR", V(0.500, 0.280, 0.025), V(0.284, 0.320, 0.320), V(0.000, -0.984, -0.176), V(1.000, 0.000, -0.000), V(0.000, -0.176, 0.984), C(255, 122, 26) },
	{ "RightFoot", "S", "LegR", V(0.520, 0.090, -0.260), V(0.760, 0.880, 0.200), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "RightToe_0", "S", "LegR", V(0.755, 0.085, -0.648), V(0.280, 0.340, 0.170), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "RightToe_1", "S", "LegR", V(0.520, 0.085, -0.720), V(0.280, 0.340, 0.170), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
	{ "RightToe_2", "S", "LegR", V(0.285, 0.085, -0.648), V(0.280, 0.340, 0.170), V(-1.000, 0.000, 0.000), V(0.000, 0.000, 1.000), V(0.000, 1.000, 0.000), C(255, 98, 0) },
}
-- joints (same space as the centers): the neck, shoulders, tail root and hips
DuckModel.Pivots = {
	Head = V(0.000, 1.700, -0.050),
	WingL = V(-1.120, 1.450, 0.100),
	WingR = V(1.120, 1.450, 0.100),
	Tail = V(0.000, 1.320, 1.080),
	LegL = V(-0.500, 0.420, 0.050),
	LegR = V(0.500, 0.420, 0.050),
}

local YELLOW, BUTTER = C(255, 209, 59), C(255, 229, 102)
local BODY = DuckModel.Parts[1]
local BODY_ROT = CFrame.fromMatrix(Vector3.zero, BODY[6], BODY[7], BODY[8])
local BODY_W = BODY[5].X

function DuckModel.Build(add, tint: Color3?)
	local body
	for _, p in DuckModel.Parts do
		local name, kind, rig, pos, size, x, y, z, color = table.unpack(p)
		if tint and color == YELLOW then color = tint
		elseif tint and color == BUTTER then color = tint:Lerp(Color3.new(1, 1, 1), 0.35) end
		local rot = CFrame.fromMatrix(Vector3.zero, x, y, z)
		local part = add(name, if kind == "C" then Enum.PartType.Cylinder else Enum.PartType.Block, size, color, pos.X, pos.Y, pos.Z, rot)
		if kind == "S" then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = part
		end
		part:SetAttribute("Rig", rig)
		if name == "Body" then body = part end
	end
	-- the Body ellipsoid is turned (its axes come from Blender): give the model an upright pivot 0.95 above the feet,
	-- like every other critter (CritterModels / PivotTo would otherwise tip the duck over)
	body.PivotOffset = (CFrame.new(BODY[4]) * BODY_ROT):Inverse() * CFrame.new(0, 0.95, 0)
	return body
end

function DuckModel.BuildModel(tint: Color3?): Model
	local m = Instance.new("Model")
	m.Name = "Duckling"
	local function add(name, shape, size, color, x, y, z, rot)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.CFrame = CFrame.new(x, y, z) * rot
		p.Parent = m
		return p
	end
	m.PrimaryPart = DuckModel.Build(add, tint) -- pivot: upright, 0.95 above the feet
	return m
end

---------------------------------------------------------------- animation (client)
local rigs = setmetatable({}, { __mode = "k" }) -- model -> { rest = { part -> CFrame }, phase }
local function rigFrame(body: BasePart): CFrame
	return body.CFrame * BODY_ROT:Inverse()
end

function DuckModel.Animate(model: Model, t: number)
	local body = model:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then return end
	local st = rigs[model]
	if not st then
		st = { rest = {}, phase = (math.abs(body.Position.X * 7.1 + body.Position.Z * 3.3)) % 6.28 }
		rigs[model] = st
	end
	local frame = rigFrame(body)
	local s = body.Size.X / BODY_W -- Small / Huge ducks are scaled models
	t += st.phase
	local flap = (math.sin(t * 9) * 0.5 + 0.5) * 0.55
	local angles = {
		Head = CFrame.Angles(math.sin(t * 3) * 0.09, 0, math.sin(t * 1.6) * 0.07),
		WingL = CFrame.Angles(0, 0, -flap),
		WingR = CFrame.Angles(0, 0, flap),
		Tail = CFrame.Angles(0, math.sin(t * 6) * 0.35, 0),
		LegL = CFrame.Angles(math.sin(t * 5) * 0.35, 0, 0),
		LegR = CFrame.Angles(-math.sin(t * 5) * 0.35, 0, 0),
	}
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then continue end
		local rig = part:GetAttribute("Rig")
		if not rig or rig == "Body" then continue end
		local rest = st.rest[part]
		if not rest then
			rest = frame:ToObjectSpace(part.CFrame)
			st.rest[part] = rest
		end
		local pivot = (DuckModel.Pivots[rig] - BODY[4]) * s
		local r = angles[rig] or CFrame.identity
		part.CFrame = frame * CFrame.new(pivot) * r * CFrame.new(-pivot) * rest
	end
end

return DuckModel
