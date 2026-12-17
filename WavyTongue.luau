--[[
	WavyTongue (ReplicatedStorage.WavyTongue, ModuleScript), v160.
	Owner: "make the animation more animated ... where you can see the tongue waver". A frog tongue made of a chain of
	segments that wiggles like a wet noodle while it's out: both ends stay put (mouth and whatever it touches),
	the middle waves side to side and up and down, and it tapers toward a fat round tip. Local parts, never collide.

	  local t = WavyTongue.new(parent, color, neon?, segments?)   -- 10 segments at least
	  t:Draw(mouth, tip, width, wiggle, time)          -- every frame; wiggle = how far the middle swings (studs)
	  t:DrawWrap(mouth, around, radius, height, width, wiggle, time, squeeze?)
	                                                   -- the tongue runs out to `around` (a CFrame, Y = up) and coils
	                                                   -- round it; squeeze 0..1 pulls the coil in tighter
	  t:Hide()  t:SetColor(color, neon?)  t:Destroy()
	The parts are made once per tongue and reused every frame (YoinkClient also keeps a few tongues to reuse).
	2026-12-15 (owner: "add a different animation for capturing the critter, where the frog will shoot its tongue at the
	critter, it'll wrap around the critter ... add or make a new variation of the tongue model in Blender and use that
	tongue for everything now"): THE tongue of the game: yoink shots, other players' tongues, Magnet Moth / Belly Flop
	flicks and the tug coil (YoinkClient), licking the egg (CatchCinema) and the lollipop (TrainingUI).
	It is built from ReplicatedStorage.TongueKit (Blender meshes, asset 133614501298158) when that folder is there:
	  TongueSegment (chained every SegmentLength studs along the curve), TongueTip, TongueWrap (the coil, sized to the
	  critter). All pieces: local +X = toward the tip, +Y = up (groove), Z = flat width; native width TongueWidth.
	  Folder attributes used: SegmentLength, SegmentMeshLength, TongueWidth, TipAttachOffset, WrapInnerRadius,
	  WrapStartOffset, WrapEndOffset, WrapEndDir, WrapTurns, WrapPitch.
	  Kit material is Glass; skins set the Color, neon skins switch to Neon. Without the kit the old round-part look is
	  used (cylinders + balls).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WavyTongue = {}
WavyTongue.__index = WavyTongue

local COIL_TURNS = 2.5 -- the round-part coil (no kit)
local COIL_SEGS = 18
local MAX_SEGS = 28
local QUARTER = CFrame.Angles(0, math.rad(90), 0) -- turns a lookAt frame so local +X points forward

local function kit(): Instance?
	local k = ReplicatedStorage:FindFirstChild("TongueKit")
	if k and k:FindFirstChild("TongueSegment") and k:FindFirstChild("TongueTip") then return k end
	return nil
end
WavyTongue.Kit = kit

local function attr(k: Instance, name: string, default)
	local v = k:GetAttribute(name)
	if v == nil then return default end
	return v
end

local function prep(p: BasePart, parent: Instance)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Parent = parent
end

local function newPart(parent: Instance, shape: Enum.PartType): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	prep(p, parent)
	return p
end

local function fromKit(k: Instance, name: string, parent: Instance): BasePart?
	local src = k:FindFirstChild(name)
	if not (src and src:IsA("BasePart")) then return nil end
	local p = src:Clone()
	for _, d in p:GetDescendants() do
		if not (d:IsA("SurfaceAppearance") or d:IsA("SpecialMesh") or d:IsA("Decal") or d:IsA("Texture")) then d:Destroy() end
	end
	prep(p, parent)
	return p
end

-- a round-part piece (cylinder, long axis X) from p0 to p1, width w
local function placeRound(part: BasePart, p0: Vector3, p1: Vector3, w: number)
	if (p1 - p0).Magnitude < 1e-3 then p1 = p0 + Vector3.new(0, 0, -1e-3) end -- lookAt needs two different points
	local len = math.max((p1 - p0).Magnitude, 0.02)
	part.Size = Vector3.new(len, w, w)
	part.CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * QUARTER
end

function WavyTongue.new(parent: Instance, color: Color3?, neon: boolean?, segments: number?)
	local self = setmetatable({}, WavyTongue)
	self.n = segments or 10
	self.folder = Instance.new("Folder")
	self.folder.Name = "WavyTongue"
	self.folder.Parent = parent
	self.kit = kit()
	self.segs, self.joints, self.coil = {}, {}, {}
	local k = self.kit
	if k then
		local seg = k:FindFirstChild("TongueSegment") :: BasePart
		self.kitMat = seg.Material
		self.kitW = attr(k, "TongueWidth", seg.Size.Z)
		self.kitStep = attr(k, "SegmentLength", 0.8)
		self.kitStretch = attr(k, "SegmentMeshLength", seg.Size.X) / self.kitStep -- overlap so the bends close up
		self.segSize = seg.Size
		self.tip = fromKit(k, "TongueTip", self.folder) :: BasePart
		self.tipSize = self.tip.Size
		self.tipAttach = attr(k, "TipAttachOffset", Vector3.new(-self.tipSize.X / 2, 0, 0))
	else
		self.tip = newPart(self.folder, Enum.PartType.Ball)
	end
	self:SetColor(color or Color3.fromRGB(255, 105, 150), neon)
	self:_ensure(self.n)
	return self
end

-- make sure there are at least n chain pieces
function WavyTongue:_ensure(n: number)
	for i = #self.segs + 1, n do
		local s = self.kit and fromKit(self.kit, "TongueSegment", self.folder)
		if s then
			self.segs[i] = s
		else
			self.segs[i] = newPart(self.folder, Enum.PartType.Cylinder)
			self.joints[i] = newPart(self.folder, Enum.PartType.Ball)
		end
		self:_paint(self.segs[i])
		if self.joints[i] then self:_paint(self.joints[i]) end
	end
end

function WavyTongue:_paint(p: BasePart, color: Color3?)
	p.Color = color or self.color
	if self.kit then
		p.Material = if self.neon then Enum.Material.Neon else self.kitMat
	else
		p.Material = if self.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

function WavyTongue:SetColor(color: Color3, neon: boolean?)
	self.color = color
	self.neon = neon == true
	for i, s in self.segs do
		self:_paint(s)
		if self.joints[i] then self:_paint(self.joints[i]) end
	end
	for _, c in self.coil do self:_paint(c) end
	for _, w in self.wraps or {} do self:_paint(w) end
	-- the tip is a little lighter, like a wet shine
	self:_paint(self.tip, color:Lerp(Color3.new(1, 1, 1), 0.18))
end

function WavyTongue:Hide()
	for i, s in self.segs do
		s.Transparency = 1
		if self.joints[i] then self.joints[i].Transparency = 1 end
	end
	self:_hideCoil()
	self.tip.Transparency = 1
end

function WavyTongue:_hideCoil()
	for _, c in self.coil do c.Transparency = 1 end
	for _, w in self.wraps or {} do w.Transparency = 1 end
end

-- the chain through pts[0..n], width at the mouth = width, tapering 25% toward the tip
function WavyTongue:_chain(pts, n: number, width: number)
	self:_ensure(n)
	for i = 1, #self.segs do
		local s = self.segs[i]
		if i > n then
			s.Transparency = 1
			if self.joints[i] then self.joints[i].Transparency = 1 end
			continue
		end
		local p0, p1 = pts[i - 1], pts[i]
		local w = width * (1 - 0.25 * i / n)
		if self.kit then
			if (p1 - p0).Magnitude < 1e-3 then p1 = p0 + Vector3.new(0, 0, -1e-3) end
			local len = (p1 - p0).Magnitude
			local sc = w / self.kitW
			s.Size = Vector3.new(len * self.kitStretch, self.segSize.Y * sc, self.segSize.Z * sc)
			-- local +X along the curve, +Y (the groove) kept as close to world up as the curve allows
			s.CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * QUARTER
		else
			placeRound(s, p0, p1, w)
			local j = self.joints[i]
			j.Size = Vector3.new(w, w, w)
			j.CFrame = CFrame.new(p1)
			j.Transparency = 0
		end
		s.Transparency = 0
	end
end

-- puts the tip on `at`, pointing along dir; size = thickness of the tongue where it joins
function WavyTongue:_placeTip(at: Vector3, dir: Vector3, size: number)
	if dir.Magnitude < 1e-3 then dir = Vector3.new(0, 0, -1) end
	local frame = CFrame.lookAt(at, at + dir) * QUARTER
	if self.kit then
		local sc = size / self.kitW
		self.tip.Size = self.tipSize * sc
		self.tip.CFrame = frame * CFrame.new(-self.tipAttach * sc) -- its attach point sits on the chain end
	else
		self.tip.Size = Vector3.one * size * 1.8 -- the old round look: a fat ball
		self.tip.CFrame = frame
	end
	self.tip.Transparency = 0
end

-- how many chain pieces for this length (kit segments repeat every SegmentLength, scaled with the width)
function WavyTongue:_count(len: number, width: number): number
	if not self.kit then return self.n end
	local every = self.kitStep * width / self.kitW
	return math.clamp(math.ceil(len / math.max(every, 0.05)), math.min(self.n, 6), MAX_SEGS)
end

local function wavePoints(a: Vector3, b: Vector3, n: number, wiggle: number, t: number)
	local d = b - a
	local len = d.Magnitude
	local f = d / len
	local side = f:Cross(Vector3.yAxis)
	if side.Magnitude < 0.05 then side = f:Cross(Vector3.xAxis) end
	side = side.Unit
	local up = side:Cross(f).Unit
	local pts = table.create(n + 1)
	for i = 0, n do
		local u = i / n
		local env = math.sin(u * math.pi) -- 0 at the mouth and at the tip, most in the middle
		local w1 = math.sin(t * 17 - u * 7.5) * wiggle * env
		local w2 = math.cos(t * 11 - u * 5) * wiggle * 0.55 * env
		local sag = -len * 0.07 * env -- hangs a little, like something wet and heavy
		pts[i] = a + d * u + side * w1 + up * (w2 + sag)
	end
	return pts
end

-- a: the mouth, b: the tip. width = thickness at the mouth. wiggle = sideways swing of the middle. t = seconds.
function WavyTongue:Draw(a: Vector3, b: Vector3, width: number, wiggle: number, t: number)
	local len = (b - a).Magnitude
	if len < 0.05 then self:Hide() return end
	local n = self:_count(len, width)
	local pts = wavePoints(a, b, n, wiggle, t)
	self:_chain(pts, n, width)
	self:_hideCoil()
	self:_placeTip(pts[n], pts[n] - pts[n - 1], width * 0.75)
end

-- the tongue reaches `around` and coils round it like a lasso
function WavyTongue:DrawWrap(a: Vector3, around: CFrame, radius: number, height: number, width: number, wiggle: number, t: number, squeeze: number?)
	local r = radius * (1 - 0.08 * (squeeze or 0))
	local wrapSrc = self.kit and self.kit:FindFirstChild("TongueWrap")
	if wrapSrc then
		local k = self.kit :: Instance
		-- 2026-12-15 (owner: "make sure the tongue changes its size for wrapping around the [critter] in its entirety
		-- based on the critter's size"): the coil's width = the critter's (radius), and coils stack up to cover its
		-- height: a tall critter gets 2-5 coils, each turned half a turn so one coil's end meets the next one's start.
		local sxz = r / attr(k, "WrapInnerRadius", 1)
		local coilH = attr(k, "WrapPitch", 0.48) * attr(k, "WrapTurns", 1.5) -- height of one coil at scale 1
		local count = math.clamp(math.ceil(height / (coilH * sxz) - 0.3), 1, 5)
		local sy = math.clamp(height / (count * coilH), sxz * 0.6, sxz * 1.6)
		-- a slow throb so it looks alive
		local throb = 1 + math.sin(t * 9) * 0.03
		-- 2026-12-17 (owner: "make it a little thinner so more of the animal is visible"): each band is 0.65 as tall,
		-- still spaced as before, so the critter shows between the bands
		local sc = Vector3.new(sxz * throb, sy * 0.65, sxz * throb)
		-- the first coil's start (+X side in the mesh) faces the frog
		local flat = Vector3.new(a.X - around.Position.X, 0, a.Z - around.Position.Z)
		if flat.Magnitude < 0.05 then flat = around.LookVector end
		local base = CFrame.lookAt(around.Position, around.Position + flat) * QUARTER
		self.wraps = self.wraps or {}
		local first, last
		for i = 1, math.max(count, #self.wraps) do
			local w = self.wraps[i]
			if i > count then
				if w then w.Transparency = 1 end
				continue
			end
			if not w then
				w = fromKit(k, "TongueWrap", self.folder) :: BasePart
				self.wrapSize = self.wrapSize or w.Size
				self:_paint(w)
				self.wraps[i] = w
			end
			local frame = base * CFrame.new(0, (i - 1 - (count - 1) / 2) * coilH * sy, 0)
				* (if i % 2 == 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
			w.Size = self.wrapSize * sc
			w.CFrame = frame
			w.Transparency = 0
			if i == 1 then first = frame end
			last = frame
		end
		for _, c in self.coil do c.Transparency = 1 end
		local entry = first * (attr(k, "WrapStartOffset", Vector3.new(1.156, -0.36, 0)) * sc)
		local exit = last * (attr(k, "WrapEndOffset", Vector3.new(-1.156, 0.36, 0)) * sc)
		local exitDir = last:VectorToWorldSpace(attr(k, "WrapEndDir", Vector3.new(0, 0.066, 0.998)))
		local len = (entry - a).Magnitude
		if len > 0.05 then
			local n = self:_count(len, width)
			self:_chain(wavePoints(a, entry, n, wiggle, t), n, width)
		end
		self:_placeTip(exit, exitDir, width * 0.75)
		return
	end
	-- no kit: a helix of round parts, starting on the side that faces the frog
	local cw = width * 0.8
	local toMouth = around:PointToObjectSpace(a)
	local a0 = math.atan2(toMouth.Z, toMouth.X)
	local coilPts = table.create(COIL_SEGS + 1)
	for k = 0, COIL_SEGS do
		local u = k / COIL_SEGS
		local ang = a0 + u * COIL_TURNS * math.pi * 2
		local wob = 1 + math.sin(t * 9 + u * 12) * 0.04
		coilPts[k] = around * Vector3.new(math.cos(ang) * r * wob, height * (0.5 - u), math.sin(ang) * r * wob)
	end
	local entry = coilPts[0]
	local len = (entry - a).Magnitude
	if len > 0.05 then
		local n = self:_count(len, width)
		self:_chain(wavePoints(a, entry, n, wiggle, t), n, width)
	end
	for k = 1, COIL_SEGS do
		local c = self.coil[k]
		if not c then
			c = newPart(self.folder, Enum.PartType.Cylinder)
			self:_paint(c)
			self.coil[k] = c
		end
		placeRound(c, coilPts[k - 1], coilPts[k], cw * 1.05) -- a little long so the bends close up
		c.Transparency = 0
	end
	self:_placeTip(coilPts[COIL_SEGS], coilPts[COIL_SEGS] - coilPts[COIL_SEGS - 1], cw)
end

function WavyTongue:Destroy()
	self.folder:Destroy()
end

return WavyTongue
