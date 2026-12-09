--[[
	DuckModel (ReplicatedStorage, ModuleScript), session 33
	The Duckling, from the Blender reference sheet (Art/Duckling/Duckling.blend). Session 34: rebuilt as a blocky brick duck
	(26 upright bricks, Plastic with studs on top) to match the voxel/stud style the owner asked for.
	3.9 studs tall at size 1, facing -Z, feet on the ground. Colors are the sheet's palette.

	DuckModel.Build(add, tint?)   -> Body part. CritterModels' builder signature (wild + pond ducks, server).
	DuckModel.BuildModel(tint?)   -> a standalone Model (client: the spinning duck icons in menus).
	DuckModel.Animate(model, t)   -> waddle: wings flap, head bobs, tail wags, feet paddle. Call every frame on the client
	                                 (DuckAnimator: ducks in the world and the menu icons). Server positions stay put.
	Rig groups (attribute "Rig" on each part): Body, Head, WingL, WingR, Tail, LegL, LegR.
	The smooth Blender mesh (Art/Duckling/Duckling.glb) is still there if the round look is ever wanted.
]]
local DuckModel = {}

local function V(x, y, z) return Vector3.new(x, y, z) end
local function C(r, g, b) return Color3.fromRGB(r, g, b) end

-- Session 34: a blocky brick duck (stacked bricks with studs on top, like the voxel creature references), same
-- palette and rig groups as the Blender Duckling. Every part is upright (no turned axes), so studs face up.
-- { name, "B" brick, rig group, center (studs above the ground), size, X axis, Y axis, Z axis, color }
local X, Y, Z = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
local YEL, BUT, ORA, ORD, DARK, WHITE, PINK = C(255, 209, 59), C(255, 229, 102), C(255, 122, 26), C(235, 92, 10), C(44, 37, 35), C(255, 255, 255), C(255, 153, 170)
local function b(name, rig, pos, size, color) return { name, "B", rig, pos, size, X, Y, Z, color } end
DuckModel.Parts = {
	b("Body", "Body", V(0, 1.15, 0.15), V(2.4, 1.5, 2.5), YEL),
	b("BodyTop", "Body", V(0, 2.05, 0.45), V(2.0, 0.3, 1.7), YEL),
	b("BodyBottom", "Body", V(0, 0.32, 0.15), V(2.0, 0.16, 2.1), YEL),
	b("Belly", "Body", V(0, 1.0, -1.15), V(1.8, 1.1, 0.3), BUT),
	b("Head", "Head", V(0, 2.55, -0.35), V(1.9, 1.5, 1.7), YEL),
	b("HeadTop", "Head", V(0, 3.43, -0.35), V(1.5, 0.26, 1.3), YEL),
	b("HeadTuft_0", "Head", V(0, 3.76, -0.3), V(0.3, 0.4, 0.3), YEL),
	b("HeadTuft_1", "Head", V(0.22, 3.68, -0.2), V(0.24, 0.24, 0.24), YEL),
	b("LeftEye", "Head", V(-0.45, 2.72, -1.22), V(0.3, 0.45, 0.1), DARK),
	b("LeftEyeHighlight", "Head", V(-0.5, 2.85, -1.28), V(0.12, 0.12, 0.04), WHITE),
	b("RightEye", "Head", V(0.45, 2.72, -1.22), V(0.3, 0.45, 0.1), DARK),
	b("RightEyeHighlight", "Head", V(0.4, 2.85, -1.28), V(0.12, 0.12, 0.04), WHITE),
	b("LeftCheek", "Head", V(-0.72, 2.32, -1.22), V(0.34, 0.18, 0.06), PINK),
	b("RightCheek", "Head", V(0.72, 2.32, -1.22), V(0.34, 0.18, 0.06), PINK),
	b("Beak", "Head", V(0, 2.28, -1.5), V(1.0, 0.3, 0.6), ORA),
	b("BeakLower", "Head", V(0, 2.04, -1.42), V(0.8, 0.2, 0.45), ORD),
	b("LeftWing", "WingL", V(-1.36, 1.3, 0.25), V(0.32, 0.95, 1.5), YEL),
	b("LeftWingTip", "WingL", V(-1.36, 1.05, 1.08), V(0.26, 0.5, 0.45), YEL),
	b("RightWing", "WingR", V(1.36, 1.3, 0.25), V(0.32, 0.95, 1.5), YEL),
	b("RightWingTip", "WingR", V(1.36, 1.05, 1.08), V(0.26, 0.5, 0.45), YEL),
	b("TailFeather_0", "Tail", V(0, 1.75, 1.6), V(1.0, 0.45, 0.5), YEL),
	b("TailFeather_1", "Tail", V(0, 2.1, 1.75), V(0.55, 0.35, 0.35), YEL),
	b("LeftLeg", "LegL", V(-0.5, 0.36, 0.05), V(0.28, 0.5, 0.28), ORA),
	b("LeftFoot", "LegL", V(-0.52, 0.1, -0.25), V(0.7, 0.2, 0.9), ORD),
	b("RightLeg", "LegR", V(0.5, 0.36, 0.05), V(0.28, 0.5, 0.28), ORA),
	b("RightFoot", "LegR", V(0.52, 0.1, -0.25), V(0.7, 0.2, 0.9), ORD),
}
-- joints (same space as the centers): the neck, shoulders, tail root and hips
DuckModel.Pivots = {
	Head = V(0, 1.9, -0.35),
	WingL = V(-1.2, 1.7, 0.25),
	WingR = V(1.2, 1.7, 0.25),
	Tail = V(0, 1.6, 1.4),
	LegL = V(-0.5, 0.6, 0.05),
	LegR = V(0.5, 0.6, 0.05),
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
		-- brick look: plastic with studs on top (not on the small face details)
		part.Material = Enum.Material.Plastic
		for _, f in { "FrontSurface", "BackSurface", "LeftSurface", "RightSurface", "BottomSurface" } do part[f] = Enum.SurfaceType.Smooth end
		part.TopSurface = if size.X >= 0.25 and size.Z >= 0.25 then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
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
