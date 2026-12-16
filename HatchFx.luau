--[[
	HatchFx (ReplicatedStorage.HatchFx, ModuleScript, client only), 2026-12-16
	The effects kit of the egg show (HatchShow runs the beats and calls these). Rules it keeps for every effect:
	  - ONE clock: everything moves in HatchFx:Step(dt), so hit-stop and slow motion (Slow) hold the whole scene at once
	  - a part POOL with a budget (250 live parts): an effect that can't get parts shows fewer, it never piles up on phones
	  - motion is worked out from time or dt, so it looks the same at 30 and 144 fps
	  - rays, stars, fireworks and the backdrop go BEHIND the subject; nothing here is drawn on the screen over it
	API: local fx = HatchFx.new(parent, budget?)
	  fx:Step(dt)  fx:Slow(speed, seconds)  fx:Destroy()  fx.time / fx.dt / fx.live / fx.peak
	  fx:Job(fn(t, dt) -> done?)  fx:Tween(seconds, fn(eased), ease?)
	  one-shots: Shockwave, Dome, Confetti, Bolt, Implode, Firework, Puff
	  objects (placed every frame by the caller, .Free() when done): Ring, Column, Rays, Crystals, Backdrop, Stars,
	             Comets, Rune, Pebbles, Aurora, Sparks, Shell
	  HatchFx.EggRig(egg) : squash and stretch for an egg Model without ScaleTo
	  HatchFx.Spring(x, hz, damping) -> { x, v, g } ; HatchFx.StepSpring(s, dt)
]]
local HatchFx = {}
HatchFx.__index = HatchFx

local WHITE = Color3.new(1, 1, 1)
local TAU = math.pi * 2
local NEON, SMOOTH = Enum.Material.Neon, Enum.Material.SmoothPlastic
local BLOCK, BALL, CYL, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder lies along X: this stands it up

local function outCubic(p: number): number return 1 - (1 - p) ^ 3 end
local function inOut(p: number): number return p * p * (3 - 2 * p) end
local function outBack(p: number): number return 1 + 2.70158 * (p - 1) ^ 3 + 1.70158 * (p - 1) ^ 2 end
HatchFx.OutCubic, HatchFx.InOut, HatchFx.OutBack = outCubic, inOut, outBack

local function rnd(a: number, b: number): number return a + math.random() * (b - a) end
local function unit(v: Vector3, other: Vector3): Vector3 return if v.Magnitude > 0.001 then v.Unit else other end

---------------------------------------------------------------- springs (overshoot, follow-through)
function HatchFx.Spring(x: number, hz: number, damping: number)
	return { x = x, v = 0, g = x, hz = hz, d = damping }
end
function HatchFx.StepSpring(s, dt: number)
	-- small fixed steps, so a slow phone gets the same bounce as a fast PC
	local n = math.clamp(math.ceil(dt * 240), 1, 30)
	local h, w = dt / n, s.hz * TAU
	for _ = 1, n do
		s.v += (w * w * (s.g - s.x) - 2 * s.d * w * s.v) * h
		s.x += s.v * h
	end
	return s.x
end

---------------------------------------------------------------- the clock, the pool
function HatchFx.new(parent: Instance, budget: number?)
	local folder = Instance.new("Folder")
	folder.Name = "Fx"
	folder.Parent = parent
	return setmetatable({ folder = folder, budget = budget or 250, live = 0, peak = 0, missed = 0, free = {}, jobs = {},
		time = 0, dt = 0, speed = 1, slowTo = 1, slowLeft = 0 }, HatchFx)
end

function HatchFx:Get(color: Color3, tr: number, shape: Enum.PartType?, mat: Enum.Material?): Part?
	if self.live >= self.budget then
		self.missed += 1 -- for tests: how many parts the budget refused
		return nil
	end
	local p = table.remove(self.free)
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Size = Vector3.new(0.05, 0.05, 0.05)
		p.Parent = self.folder
	end
	p.Shape = shape or BLOCK
	p.Material = mat or NEON
	p.Color = color
	p.Transparency = tr
	self.live += 1
	self.peak = math.max(self.peak, self.live)
	return p
end
function HatchFx:Put(p: Part)
	p.Transparency = 1
	p.Size = Vector3.new(0.05, 0.05, 0.05)
	self.live -= 1
	table.insert(self.free, p)
end
function HatchFx:_take(n: number, color: any, tr: number, shape: Enum.PartType?, mat: Enum.Material?): { Part }
	local list = {}
	for i = 1, n do
		local p = self:Get(if type(color) == "function" then color(i) else color, tr, shape, mat)
		if not p then break end
		list[i] = p
	end
	return list
end
function HatchFx:_give(list: { Part })
	for _, p in list do self:Put(p) end
	table.clear(list)
end

function HatchFx:Job(fn: (number, number) -> boolean?)
	table.insert(self.jobs, { f = fn, t = 0 })
end
function HatchFx:Tween(dur: number, fn: (number) -> (), ease: ((number) -> number)?)
	self:Job(function(t)
		local p = math.min(1, t / dur)
		fn(if ease then ease(p) else p)
		return p >= 1
	end)
end
-- hit-stop / slow motion: the scene snaps down to `speed` and eases back after `seconds` (real time)
function HatchFx:Slow(speed: number, seconds: number)
	self.slowTo, self.slowLeft = speed, seconds
end
function HatchFx:Step(real: number)
	real = math.min(real, 0.1)
	local goal = 1
	if self.slowLeft > 0 then
		self.slowLeft -= real
		goal = self.slowTo
	end
	self.speed += (goal - self.speed) * (1 - math.exp(-real * (if goal < self.speed then 70 else 9)))
	local dt = real * self.speed
	self.dt = dt
	self.time += dt
	for i = #self.jobs, 1, -1 do
		local j = self.jobs[i]
		j.t += dt
		local ok, done = pcall(j.f, j.t, dt)
		if not ok then warn("[HatchFx] an effect stopped: " .. tostring(done)) end
		if not ok or done then table.remove(self.jobs, i) end
	end
	return dt
end
function HatchFx:Destroy()
	table.clear(self.jobs)
	table.clear(self.free)
	self.folder:Destroy()
end

---------------------------------------------------------------- rings, waves, domes
function HatchFx:Ring(n: number, color: Color3, tr: number)
	local list = self:_take(n, color, tr)
	local ring = {}
	function ring.Place(cf: CFrame, r: number, w: number, spin: number, t: number?)
		local m = #list
		if m == 0 then return end
		local size = Vector3.new(w, w * 0.45, TAU * r / m * 1.12)
		for i, p in list do
			p.Size = size
			p.CFrame = cf * CFrame.Angles(0, i / m * TAU + spin, 0) * CFrame.new(r, 0, 0)
			if t then p.Transparency = t end
		end
	end
	function ring.Color(c: Color3) for _, p in list do p.Color = c end end
	ring.Free = function() self:_give(list) end
	return ring
end
-- a ring that races out and thins away. cf: lies flat by default; pass a turned CFrame for a standing one
function HatchFx:Shockwave(cf: CFrame, r: number, color: Color3, dur: number, width: number?)
	local ring = self:Ring(20, color, 0)
	local w = width or r * 0.07
	self:Job(function(t)
		local p = math.min(1, t / dur)
		ring.Place(cf, math.max(r * outCubic(p), 0.2), w * (1 - p) ^ 0.7 + 0.05, p * 0.5, p * p)
		if p >= 1 then ring.Free() end
		return p >= 1
	end)
end
-- a bubble of energy: ForceField material lights its rim, so you see through the middle
function HatchFx:Dome(at: Vector3, r: number, color: Color3, dur: number)
	local p1 = self:Get(color, 0, BALL, Enum.Material.ForceField)
	if not p1 then return end
	self:Job(function(t)
		local p = math.min(1, t / dur)
		p1.Size = Vector3.one * math.max(r * 2 * outCubic(p), 0.1)
		p1.CFrame = CFrame.new(at)
		p1.Transparency = p ^ 2
		if p >= 1 then self:Put(p1) end
		return p >= 1
	end)
end

---------------------------------------------------------------- things that fly
-- the shell itself, cut into plates that lie exactly on the egg: Gap pushes them apart so light shows between them
-- (the hit-stop frame), Blow throws them. `away` = from the camera to the egg: plates that would fly into the lens
-- are sent sideways instead, so they never end up in front of the animal.
function HatchFx:Shell(base: CFrame, scale: number, colors: { Color3 }, surface, away: Vector3)
	local bits = {}
	for row, def in { { 0.75, 6 }, { 1.75, 8 }, { 2.85, 9 }, { 3.95, 8 }, { 5, 6 } } do
		local y, n = def[1], def[2]
		for i = 1, n do
			local a = (i + (row % 2) * 0.5) / n * TAU
			local at, nrm = surface(a, y, 0)
			local p = self:Get(colors[(i + row) % #colors + 1], 0, BLOCK, SMOOTH)
			if not p then break end
			local side = Vector3.new(math.cos(a), 0, -math.sin(a))
			local arc = TAU * Vector3.new(at.X, 0, at.Z).Magnitude / n * 1.08
			p.Size = Vector3.new(arc, 0.2, 1.2) * scale
			table.insert(bits, { p = p, at = at * scale, n = nrm, rot = CFrame.fromMatrix(Vector3.zero, side, nrm, side:Cross(nrm)) })
		end
	end
	local shell = {}
	function shell.Gap(k: number)
		for _, b in bits do b.p.CFrame = base * CFrame.new(b.at + b.n * k * scale) * b.rot end
	end
	function shell.Blow(size: number, power: number)
		for _, b in bits do
			local v = base:VectorToWorldSpace(b.n) + Vector3.new(rnd(-0.25, 0.25), rnd(0.15, 0.8), rnd(-0.25, 0.25))
			local toCam = -v:Dot(away)
			if toCam > 0 then v += away * toCam * 1.1 end
			b.v = v * size * rnd(2.6, 5.2) * power
			b.w = Vector3.new(rnd(-11, 11), rnd(-11, 11), rnd(-11, 11))
			b.s = b.p.Size
		end
		self:Job(function(t, dt)
			for _, b in bits do
				b.v = b.v * math.exp(-dt * 1.1) + Vector3.new(0, -size * 6, 0) * dt
				b.p.CFrame = (b.p.CFrame + b.v * dt) * CFrame.Angles(b.w.X * dt, b.w.Y * dt, b.w.Z * dt)
				b.p.Size = b.s * (1 - math.clamp((t - 0.75) / 0.6, 0, 0.98)) -- they shrink away instead of popping out
			end
			if t > 1.35 then
				for _, b in bits do self:Put(b.p) end
				return true
			end
			return false
		end)
	end
	shell.Gap(0)
	return shell
end

function HatchFx:Confetti(at: Vector3, size: number, n: number, colors: { Color3 }, away: Vector3)
	local bits = {}
	for i = 1, n do
		local p = self:Get(colors[(i - 1) % #colors + 1], 0, BLOCK, SMOOTH)
		if not p then break end
		local k = size * rnd(0.035, 0.06)
		p.Size = Vector3.new(k * 1.6, k * 0.12, k)
		local v = Vector3.new(rnd(-1, 1), rnd(0.35, 1.5), rnd(-1, 1))
		local toCam = -v:Dot(away)
		if toCam > 0 then v += away * toCam * 1.6 end -- it falls behind and beside the animal
		p.CFrame = CFrame.new(at + away * size * 0.3) * CFrame.Angles(rnd(0, 6), rnd(0, 6), rnd(0, 6))
		bits[i] = { p = p, v = v * size * rnd(1.6, 3.4), w = Vector3.new(rnd(-9, 9), rnd(-9, 9), rnd(-9, 9)), s = p.Size, o = rnd(0, 6) }
	end
	self:Job(function(t, dt)
		local drag = math.exp(-dt * 2.2)
		for _, b in bits do
			b.v = b.v * drag + Vector3.new(math.sin(t * 5 + b.o) * size * 0.5, -size * 0.9, math.cos(t * 4 + b.o) * size * 0.3) * dt
			b.p.CFrame = (b.p.CFrame + b.v * dt) * CFrame.Angles(b.w.X * dt, b.w.Y * dt, b.w.Z * dt)
			b.p.Size = b.s * (1 - math.clamp((t - 1.9) / 0.9, 0, 0.98))
		end
		if t > 2.8 then
			for _, b in bits do self:Put(b.p) end
			return true
		end
		return false
	end)
end

-- lightning: a jagged line that appears at once and burns out (one fade, never a flicker: photosensitivity)
function HatchFx:Bolt(a: Vector3, b: Vector3, color: Color3, width: number, dur: number)
	local N = 7
	local list = self:_take(N, color:Lerp(WHITE, 0.45), 0)
	local d = b - a
	local side = unit(d:Cross(Vector3.yAxis), Vector3.xAxis)
	local up = unit(side:Cross(d), Vector3.yAxis)
	local pts = { a }
	for i = 1, N do
		local k = if i == N then 0 else d.Magnitude * 0.09
		pts[i + 1] = a + d * (i / N) + side * rnd(-k, k) + up * rnd(-k, k)
	end
	self:Job(function(t)
		local p = math.min(1, t / dur)
		for i, q in list do
			local w = width * (1 - p) * (1.1 - i / N * 0.5) + 0.02
			q.Size = Vector3.new(w, w, (pts[i + 1] - pts[i]).Magnitude + w * 0.6)
			q.CFrame = CFrame.lookAt((pts[i] + pts[i + 1]) / 2, pts[i + 1])
			q.Transparency = p * p
		end
		if p >= 1 then self:_give(list) end
		return p >= 1
	end)
end

-- motes of light spiral in and get swallowed, faster and faster: the egg is charging
function HatchFx:Implode(center: () -> Vector3, size: () -> number, color: () -> Color3, n: number, dur: number)
	local list = self:_take(n, WHITE, 1)
	local motes = {}
	for i = 1, #list do motes[i] = { o = (i - 1) / n, a = rnd(0, TAU), y = rnd(-0.1, 1.1), r = rnd(1.5, 2.6), k = -1 } end
	self:Job(function(t)
		local p = math.min(1, t / dur)
		local c, s, col = center(), size(), color()
		-- each mote makes a trip of `life` seconds; the trips get shorter toward the end
		local trips = (t * 0.9 + t * t * 0.9 / dur)
		for i, q in list do
			local m = motes[i]
			local raw = trips + m.o
			local lap, u = math.floor(raw), raw % 1
			if lap ~= m.k then
				m.k, m.a, m.y, m.r = lap, rnd(0, TAU), rnd(-0.1, 1.1), rnd(1.5, 2.6)
				q.Color = col:Lerp(WHITE, rnd(0.1, 0.6))
			end
			local function at(v: number): Vector3
				local e = v * v
				local r, a = m.r * s * (1 - e), m.a + e * 3.2
				return c + Vector3.new(math.cos(a) * r, (m.y - 0.5) * s * (1 - e), math.sin(a) * r)
			end
			local now, nxt = at(u), at(math.min(1, u + 0.05))
			local len = math.max((nxt - now).Magnitude, 0.05)
			local w = s * 0.022 * (0.4 + u)
			q.Size = Vector3.new(w, w, len)
			if len > 0.051 then q.CFrame = CFrame.lookAt((now + nxt) / 2, nxt) end
			q.Transparency = math.max(1 - u * 4, 0, (p - 0.96) / 0.04)
		end
		if p >= 1 then self:_give(list) end
		return p >= 1
	end)
end

function HatchFx:Firework(at: Vector3, size: number, color: Color3)
	local N = 14
	local list = self:_take(N, function(i) return if i % 3 == 0 then WHITE else color:Lerp(WHITE, 0.2) end, 0)
	local dirs = {}
	for i = 1, #list do dirs[i] = unit(Vector3.new(rnd(-1, 1), rnd(-1, 1), rnd(-1, 1)), Vector3.yAxis) * rnd(0.8, 1.1) end
	self:Job(function(t)
		local p = math.min(1, t / 1.1)
		local e, e2 = outCubic(p), outCubic(math.max(0, p - 0.09))
		local fall = Vector3.new(0, -size * 0.5 * p * p, 0)
		for i, q in list do
			local a, b = at + dirs[i] * size * e2 + fall, at + dirs[i] * size * e + fall
			local w = size * 0.035 * (1 - p) + 0.02
			q.Size = Vector3.new(w, w, math.max((b - a).Magnitude, 0.05))
			if (b - a).Magnitude > 0.01 then q.CFrame = CFrame.lookAt((a + b) / 2, b) end
			q.Transparency = p ^ 3
		end
		if p >= 1 then self:_give(list) end
		return p >= 1
	end)
end

-- a soft puff of smoke + a few sparkles (particles; they die with the scene)
function HatchFx:Puff(at: Vector3, size: number, color: Color3?, n: number?)
	local box = self:Get(WHITE, 1)
	if not box then return end
	box.CFrame = CFrame.new(at)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(WHITE, color or WHITE)
	pe.LightEmission = 0.2
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, math.min(size * 0.4, 10)), NumberSequenceKeypoint.new(1, math.min(size, 10)) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.5, 1)
	pe.Speed = NumberRange.new(size * 1.2, size * 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 4
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-70, 70)
	pe.Rate = 0
	pe.Parent = box
	pe:Emit(n or 22)
	self:Job(function(t)
		if t < 1.2 then return false end
		pe:Destroy()
		self:Put(box)
		return true
	end)
end

---------------------------------------------------------------- standing pieces
-- a pillar of light: a bright core in a soft sleeve
function HatchFx:Column(color: Color3)
	local core, sleeve = self:Get(color:Lerp(WHITE, 0.6), 1, CYL), self:Get(color, 1, CYL)
	local o = {}
	function o.Place(foot: Vector3, w: number, h: number, show: number)
		h = math.min(h, 2000)
		local cf = CFrame.new(foot + Vector3.new(0, h / 2, 0)) * UPRIGHT
		if core then core.Size = Vector3.new(h, w * 0.35, w * 0.35); core.CFrame = cf; core.Transparency = 1 - 0.45 * show end
		if sleeve then sleeve.Size = Vector3.new(h, w, w); sleeve.CFrame = cf; sleeve.Transparency = 1 - 0.22 * show end
	end
	function o.Color(c: Color3)
		if core then core.Color = c:Lerp(WHITE, 0.6) end
		if sleeve then sleeve.Color = c end
	end
	function o.Free()
		if core then self:Put(core) end
		if sleeve then self:Put(sleeve) end
		core, sleeve = nil, nil
	end
	return o
end

-- a sunburst of wedges that widen outward, lying in the plane of `cf` (its LookVector = away from the camera).
-- Colours stay close together and see-through: hard light/dark stripes are a photosensitivity risk and hide the animal.
function HatchFx:Rays(n: number, color: Color3)
	local function tint(i: number, c: Color3) return c:Lerp(WHITE, if i % 2 == 0 then 0.25 else 0.45) end
	local list = self:_take(n, function(i) return tint(i, color) end, 1, WEDGE)
	local jit = {}
	for i = 1, n do jit[i] = rnd(0.75, 1.1) end
	local o = {}
	function o.Place(cf: CFrame, inner: number, outer: number, spin: number, show: number)
		local x = cf.LookVector
		for i, p in list do
			local a = i / n * TAU + spin
			local out = cf.RightVector * math.cos(a) + cf.UpVector * math.sin(a)
			local len = math.max((outer - inner) * jit[i], 0.05)
			p.Size = Vector3.new(0.05, math.max(outer * TAU / n * 0.55, 0.05), len)
			p.CFrame = CFrame.fromMatrix(cf.Position + out * (inner + len / 2), x, out:Cross(x), out)
			p.Transparency = 1 - (if i % 2 == 0 then 0.3 else 0.2) * show
		end
	end
	function o.Color(c: Color3) for i, p in list do p.Color = tint(i, c) end end
	o.Free = function() self:_give(list) end
	return o
end

function HatchFx:Crystals(n: number, color: Color3)
	local function tint(i: number, c: Color3) return c:Lerp(WHITE, (i % 3) * 0.2) end
	local list = self:_take(n, function(i) return tint(i, color) end, 1, BLOCK, Enum.Material.Glass)
	local def = {}
	for i = 1, n do
		def[i] = { a = i / n * TAU + rnd(0, 0.2), h = rnd(0.35, 0.95), w = rnd(0.2, 0.42), r = rnd(0.78, 1.15), lean = math.rad(rnd(15, 40)), o = rnd(0, 0.25) }
	end
	local o = {}
	-- grow 0..1 (each one a touch later than the last); sink 0..1 lowers the ones between you and the animal
	function o.Place(foot: Vector3, w: number, h: number, grow: number, toCam: Vector3, sink: number)
		local s = h / 6
		for i, p in list do
			local d = def[i]
			local out = Vector3.new(math.sin(d.a), 0, math.cos(d.a))
			local g = math.clamp((grow - d.o) / 0.75, 0, 1)
			g = if g >= 1 then 1 else outBack(g)
			local front = math.clamp(out:Dot(toCam) * 1.6 + 0.5, 0, 1)
			local len = math.max(d.h * h * g * (1 - front * math.max(sink, 0.55)), 0.05) -- the front ones stay low: they'd cross the egg's face
			p.Size = Vector3.new(d.w * s, len, d.w * s)
			p.CFrame = CFrame.new(foot + out * w * d.r) * CFrame.Angles(0, d.a, 0) * CFrame.Angles(d.lean, 0, 0) * CFrame.new(0, len / 2, 0)
			p.Transparency = if len <= 0.06 then 1 else 0.2
		end
	end
	function o.Color(c: Color3) for i, p in list do p.Color = tint(i, c) end end
	o.Free = function() self:_give(list) end
	return o
end

-- night falls behind the stage: a dark sheet across the whole view, far behind the egg. Two halves, because a Titanic
-- egg on a wide screen needs more than one part's 2048 studs.
function HatchFx:Backdrop()
	local list = self:_take(2, Color3.new(), 1)
	local o = {}
	function o.Place(cam: CFrame, dist: number, fov: number, aspect: number, color: Color3, show: number)
		local h = math.min(2 * dist * math.tan(math.rad(fov) / 2) * 1.25, 2048)
		local w = math.min(h * math.max(aspect, 1) / 2, 2048)
		for i, p in list do
			p.Size = Vector3.new(w, h, 0.2)
			p.CFrame = cam * CFrame.new((i - 1.5) * w, 0, -dist)
			p.Color = color
			p.Transparency = 1 - show
		end
	end
	o.Free = function() self:_give(list) end
	return o
end
function HatchFx:Stars(n: number, color: Color3)
	local list = self:_take(n, function(i) return if i % 3 == 0 then color:Lerp(WHITE, 0.4) else WHITE end, 1, BALL)
	local def = {}
	for i = 1, n do def[i] = { x = rnd(-1, 1), y = rnd(-0.25, 1), s = rnd(0.5, 1.4), o = rnd(0, 6) } end
	local o = {}
	function o.Place(cam: CFrame, dist: number, fov: number, aspect: number, t: number, show: number)
		local h = dist * math.tan(math.rad(fov) / 2)
		for i, p in list do
			local d = def[i]
			p.Size = Vector3.one * h * 0.014 * d.s * (0.8 + 0.2 * math.sin(t * 1.7 + d.o)) -- a slow twinkle
			p.CFrame = cam * CFrame.Angles(0, 0, t * 0.012) * CFrame.new(d.x * h * aspect, d.y * h, -dist)
			p.Transparency = 1 - 0.85 * show
		end
	end
	o.Free = function() self:_give(list) end
	return o
end

-- comets with real trails that circle the subject
function HatchFx:Comets(n: number, color: Color3)
	local list = {}
	for i = 1, n do
		local p = self:Get(color:Lerp(WHITE, 0.6), 0, BALL)
		if not p then break end
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Parent, b.Parent = p, p
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a, b
		tr.FaceCamera = true
		tr.LightEmission = 0.8
		tr.Lifetime = 0.55
		tr.Color = ColorSequence.new(color:Lerp(WHITE, 0.5), color)
		tr.Transparency = NumberSequence.new(0.1, 1)
		tr.WidthScale = NumberSequence.new(1, 0)
		tr.Parent = p
		list[i] = { p = p, a = a, b = b, tr = tr }
	end
	local o = {}
	function o.Place(cf: CFrame, r: number, size: number, t: number, show: number)
		for i, c in list do
			local a = t * (1.9 + i * 0.13) + i / n * TAU
			local w = size * 0.07 * show
			c.p.Size = Vector3.one * math.max(w, 0.05)
			c.p.CFrame = cf * CFrame.new(math.cos(a) * r, math.sin(a) * r * 0.9 + math.sin(t * 2 + i) * r * 0.06, 0)
			c.p.Transparency = 1 - show
			c.a.Position, c.b.Position = Vector3.new(0, w * 0.5, 0), Vector3.new(0, -w * 0.5, 0)
			c.tr.Enabled = show > 0.05
		end
	end
	function o.Color(col: Color3)
		for _, c in list do
			c.p.Color = col:Lerp(WHITE, 0.6)
			c.tr.Color = ColorSequence.new(col:Lerp(WHITE, 0.5), col)
		end
	end
	function o.Free()
		for _, c in list do c.a:Destroy(); c.b:Destroy(); c.tr:Destroy(); self:Put(c.p) end
		table.clear(list)
	end
	return o
end

-- a spell circle on the ground: two rings and a six-pointed star turning against each other
function HatchFx:Rune(color: Color3)
	local inner, outer = self:Ring(14, color, 1), self:Ring(18, color, 1)
	local bars = self:_take(6, color:Lerp(WHITE, 0.3), 1)
	local o = {}
	function o.Place(foot: Vector3, r: number, t: number, show: number)
		local cf = CFrame.new(foot + Vector3.new(0, 0.12, 0))
		local tr = 1 - 0.85 * show
		outer.Place(cf, r, r * 0.03, t * 0.3, tr)
		inner.Place(cf, r * 0.62, r * 0.022, -t * 0.5, tr)
		for i, b in bars do
			b.Size = Vector3.new(r * 0.02, 0.06, r * math.sqrt(3))
			b.CFrame = cf * CFrame.Angles(0, t * 0.3 + i / 6 * TAU, 0) * CFrame.new(r * 0.5, 0, 0)
			b.Transparency = tr
		end
	end
	function o.Color(c: Color3)
		inner.Color(c); outer.Color(c)
		for _, b in bars do b.Color = c:Lerp(WHITE, 0.3) end
	end
	function o.Free() inner.Free(); outer.Free(); self:_give(bars) end
	return o
end

-- gravity lets go: bits of the ground lift off and hang round the egg; Release throws them out
function HatchFx:Pebbles(n: number, colors: { Color3 }, foot: Vector3, w: number, size: number)
	local list = self:_take(n, function(i) return colors[(i - 1) % #colors + 1] end, 0, BLOCK, SMOOTH)
	local def = {}
	for i = 1, #list do
		local a = rnd(0, TAU)
		def[i] = { a = a, r = w * rnd(0.75, 1.7), h = size * rnd(0.15, 1.05), k = size * rnd(0.025, 0.07), o = rnd(0, 0.45),
			w = Vector3.new(rnd(-2, 2), rnd(-2, 2), rnd(-2, 2)) }
	end
	local released: number? = nil
	self:Job(function(t)
		if released == -1 then released = t end -- "now", on this job's own clock
		local out = if released then math.min(1, (t - released) / 0.55) else 0
		for i, p in list do
			local d = def[i]
			local e = inOut(math.clamp((t - d.o * 2) / 1.6, 0, 1))
			local a = d.a + t * 0.35
			local r = d.r * (1 + outCubic(out) * 2.2)
			p.Size = Vector3.one * math.max(d.k * math.min(1, e * 3) * (1 - out), 0.05)
			p.CFrame = CFrame.new(foot + Vector3.new(math.cos(a) * r, d.h * e + math.sin(t * 1.6 + d.a) * size * 0.03, math.sin(a) * r))
				* CFrame.Angles(d.w.X * t, d.w.Y * t, d.w.Z * t)
		end
		if out >= 1 then
			self:_give(list)
			return true
		end
		return false
	end)
	return { Release = function() if not released then released = -1 end end }
end

-- slow curtains of light behind the animal
function HatchFx:Aurora(n: number, color: Color3)
	local anchor = self:Get(WHITE, 1)
	local list = {}
	for i = 1, if anchor then n else 0 do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Parent, b.Parent = anchor, anchor
		local bm = Instance.new("Beam")
		bm.Attachment0, bm.Attachment1 = a, b
		bm.FaceCamera = true
		bm.Segments = 24
		bm.LightEmission = 0.6
		bm.LightInfluence = 0
		bm.Color = ColorSequence.new(color:Lerp(WHITE, 0.2), Color3.fromHSV((select(1, color:ToHSV()) + 0.12 * i) % 1, 0.6, 1))
		bm.Transparency = NumberSequence.new(1)
		bm.Parent = anchor
		list[i] = { a = a, b = b, bm = bm }
	end
	local shown = -1
	local o = {}
	function o.Place(cf: CFrame, size: number, t: number, show: number)
		if not anchor then return end
		anchor.CFrame = cf
		for i, c in list do
			local y = size * (0.25 + i * 0.28)
			local sway = math.sin(t * 0.5 + i * 2) * size * 0.25
			c.a.CFrame = CFrame.new(-size * 2.4, y + sway, 0)
			c.b.CFrame = CFrame.new(size * 2.4, y - sway, 0)
			c.bm.CurveSize0, c.bm.CurveSize1 = math.sin(t * 0.7 + i) * size, math.cos(t * 0.6 + i) * size
			c.bm.Width0, c.bm.Width1 = size * 0.5, size * 0.35
		end
		if math.abs(show - shown) > 0.02 then
			shown = show
			local mid = 1 - 0.4 * show
			for _, c in list do
				c.bm.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, mid), NumberSequenceKeypoint.new(0.7, mid), NumberSequenceKeypoint.new(1, 1) })
			end
		end
	end
	function o.Free()
		for _, c in list do c.a:Destroy(); c.b:Destroy(); c.bm:Destroy() end
		table.clear(list)
		if anchor then self:Put(anchor); anchor = nil end
	end
	return o
end

function HatchFx:Sparks(color: Color3, rate: number)
	local box = self:Get(WHITE, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.LightEmission = 1
	pe.Lifetime = NumberRange.new(0.8, 1.6)
	pe.SpreadAngle = Vector2.new(30, 30)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-120, 120)
	pe.Rate = rate
	pe.Parent = box
	local last = 0
	local o = {}
	function o.Place(cf: CFrame, size: Vector3, s: number)
		if not box then return end
		box.Size, box.CFrame = size, cf
		if math.abs(s - last) > last * 0.1 + 0.02 then -- a NumberSequence is made only when the size really changed
			last = s
			pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, math.min(0.5 * s, 10)), NumberSequenceKeypoint.new(1, 0) })
			pe.Speed = NumberRange.new(1.5 * s, 4 * s)
		end
	end
	function o.Color(c: Color3) pe.Color = ColorSequence.new(c:Lerp(WHITE, 0.4), WHITE) end
	function o.Rate(r: number) pe.Rate = r end
	function o.Free()
		pe:Destroy()
		if box then self:Put(box); box = nil end
	end
	o.Color(color)
	return o
end

---------------------------------------------------------------- the egg rig
-- Model:ScaleTo can only grow an egg evenly. This keeps every part's place at scale 1 and poses them all itself, so the
-- egg can squash, stretch and grow in one pass (BulkMoveTo). The model's own scale stays 1 and its pivot = the pose, so
-- EggModels.AddCrack still lands right: call Scan after it.
function HatchFx.EggRig(egg: Model)
	local rig = { pose = egg:GetPivot(), f = 1 }
	local parts, pos, rot, sizes, round, out, known = {}, {}, {}, {}, {}, {}, {}
	local lastF, lastX, lastY = -1, -1, -1
	local core = egg.PrimaryPart
	function rig.Scan()
		for _, p in egg:GetChildren() do
			if p:IsA("BasePart") and not known[p] then
				local c = rig.pose:ToObjectSpace(p.CFrame)
				local i = #parts + 1
				known[p] = i
				parts[i], pos[i], rot[i], sizes[i] = p, c.Position, c.Rotation, p.Size
				-- the big upright shells change shape with the squash; little tilted bits only ride along
				round[i] = c.UpVector.Y > 0.999 and p.Size.Y > 2
				lastF = -1
			end
		end
	end
	function rig.Apply(pose: CFrame, f: number, squash: number)
		rig.pose, rig.f = pose, f
		local sy = math.max(1 + squash, 0.35)
		local sx = 1 / math.sqrt(sy) -- the volume stays the same
		local grew = math.abs(f - lastF) > f * 0.001
		local bent = math.abs(sx - lastX) > 0.001 or math.abs(sy - lastY) > 0.001
		for i, p in parts do
			if p == core then
				out[i] = pose * CFrame.new(pos[i]) * rot[i] -- stays at scale 1, so the model's pivot is the pose
				continue
			end
			local at = pos[i]
			out[i] = pose * CFrame.new(at.X * f * sx, at.Y * f * sy, at.Z * f * sx) * rot[i]
			if round[i] then
				if grew or bent then p.Size = sizes[i] * f * Vector3.new(sx, sy, sx) end
			elseif grew then
				p.Size = sizes[i] * f
			end
		end
		if grew then lastF = f end
		if grew or bent then lastX, lastY = sx, sy end -- only when applied, or a slow change would never add up
		workspace:BulkMoveTo(parts, out, Enum.BulkMoveMode.FireCFrameChanged)
	end
	-- hand the egg to someone who uses PivotTo / GetScale (the titan toad), and take it back
	function rig.Bake()
		local pose, f = rig.pose, rig.f
		lastF = -1
		rig.Apply(pose, 1, 0)
		egg:ScaleTo(f)
	end
	function rig.Unbake(): number
		local f = egg:GetScale()
		egg:ScaleTo(1)
		rig.pose = egg:GetPivot()
		rig.Scan()
		lastF = -1
		return f
	end
	function rig.Crack(AddCrack, color: Color3, seed: number)
		AddCrack(egg, color, seed)
		rig.Scan()
	end
	rig.Scan()
	return rig
end

return HatchFx
