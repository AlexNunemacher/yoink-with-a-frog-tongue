--[[
	WavyTongue (ReplicatedStorage.WavyTongue, ModuleScript), v160.
	Owner: "make the animation more animated ... where you can see the tongue waver". A frog tongue made of a chain of
	round segments that wiggles like a wet noodle while it's out: both ends stay put (mouth and whatever it touches),
	the middle waves side to side and up and down, and it tapers toward a fat round tip. Local parts, never collide.

	  local t = WavyTongue.new(parent, color, neon?)   -- 10 segments by default
	  t:Draw(mouth, tip, width, wiggle, time)          -- every frame; wiggle = how far the middle swings (studs)
	  t:Hide()  t:SetColor(color, neon?)  t:Destroy()
	Used by CatchCinema (licking the egg) and TrainingUI (licking the lollipop on the Strength Pad).
]]
local WavyTongue = {}
WavyTongue.__index = WavyTongue

local function newPart(parent: Instance, shape: Enum.PartType): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Parent = parent
	return p
end

function WavyTongue.new(parent: Instance, color: Color3?, neon: boolean?, segments: number?)
	local self = setmetatable({}, WavyTongue)
	self.n = segments or 10
	self.folder = Instance.new("Folder")
	self.folder.Name = "WavyTongue"
	self.folder.Parent = parent
	self.segs, self.joints = {}, {}
	for i = 1, self.n do
		self.segs[i] = newPart(self.folder, Enum.PartType.Cylinder)
		self.joints[i] = newPart(self.folder, Enum.PartType.Ball)
	end
	self.tip = newPart(self.folder, Enum.PartType.Ball)
	self:SetColor(color or Color3.fromRGB(255, 105, 150), neon)
	return self
end

function WavyTongue:SetColor(color: Color3, neon: boolean?)
	local mat = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	for i = 1, self.n do
		self.segs[i].Color, self.segs[i].Material = color, mat
		self.joints[i].Color, self.joints[i].Material = color, mat
	end
	-- the tip is a little lighter, like a wet shine
	self.tip.Color = color:Lerp(Color3.new(1, 1, 1), 0.18)
	self.tip.Material = mat
end

function WavyTongue:Hide()
	for i = 1, self.n do
		self.segs[i].Transparency = 1
		self.joints[i].Transparency = 1
	end
	self.tip.Transparency = 1
end

-- a: the mouth, b: the tip. width = thickness at the mouth. wiggle = sideways swing of the middle. t = seconds.
function WavyTongue:Draw(a: Vector3, b: Vector3, width: number, wiggle: number, t: number)
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 then self:Hide() return end
	local f = d / len
	local side = f:Cross(Vector3.yAxis)
	if side.Magnitude < 0.05 then side = f:Cross(Vector3.xAxis) end
	side = side.Unit
	local up = side:Cross(f).Unit
	local n = self.n
	local pts = table.create(n + 1)
	for i = 0, n do
		local u = i / n
		local env = math.sin(u * math.pi) -- 0 at the mouth and at the tip, most in the middle
		local w1 = math.sin(t * 17 - u * 7.5) * wiggle * env
		local w2 = math.cos(t * 11 - u * 5) * wiggle * 0.55 * env
		local sag = -len * 0.07 * env -- hangs a little, like something wet and heavy
		pts[i] = a + d * u + side * w1 + up * (w2 + sag)
	end
	for i = 1, n do
		local p0, p1 = pts[i - 1], pts[i]
		local u = i / n
		local w = width * (1 - 0.25 * u)
		local seg = p1 - p0
		local sl = math.max(seg.Magnitude, 0.02)
		local s = self.segs[i]
		s.Size = Vector3.new(sl, w, w)
		-- a cylinder runs along X: turn it so X points along the segment
		s.CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * CFrame.Angles(0, math.rad(90), 0)
		s.Transparency = 0
		local j = self.joints[i]
		j.Size = Vector3.new(w, w, w)
		j.CFrame = CFrame.new(p1)
		j.Transparency = 0
	end
	self.tip.Size = Vector3.one * width * 1.35
	self.tip.CFrame = CFrame.new(pts[n])
	self.tip.Transparency = 0
end

function WavyTongue:Destroy()
	self.folder:Destroy()
end

return WavyTongue
