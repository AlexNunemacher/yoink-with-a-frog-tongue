--[[
	FxLayers (ReplicatedStorage.FxLayers, ModuleScript), v161. Client only (local parts, never collide).
	Owner's VFX video (References/2026-12-10 Effects Depth Video): effects look flat when they're one picture; build
	them in LAYERS. Every burst here has all 8:
	  1 CORE      a white-hot centre that pops first and shrinks away fastest
	  2 BODY      the main shape in the effect's colour, swelling out
	  3 DARK TWIN a darker, slightly bigger copy just behind it, so the bright parts read on any background
	  4 MOTION    streaks shooting out along the direction of the hit, stretched along their speed
	  5 CONTACT   where it touches the world: a ring + scorch on the ground (or surface) and a dust puff
	  6 DEBRIS    small chunks + specks that tumble out under gravity
	  7 TAIL      it doesn't just vanish: smoke rises and spreads, embers drift up and fade
	  8 LIGHT     a PointLight flash that lights up the things around it
	FxLayers.Burst(at, {
		color = Color3,        -- main colour (default white-yellow)
		size = number,         -- studs across the body at its biggest (default 4)
		dir = Vector3?,        -- which way the motion streaks + debris go (default up)
		normal = Vector3?,     -- the surface it hit, for the contact ring; nil = look for the ground below
		debris = { Color3 }?,  -- debris colours (default: colour, white, dark twin)
		count = number?,       -- how much debris/streaks (1 = normal, 2 = double)
		parent = Instance?,
		light = boolean?,      -- false = no light flash
	})
]]
local RunService = game:GetService("RunService")
local FxLayers = {}

local WHITE = Color3.new(1, 1, 1)
local STEP = if RunService:IsClient() then RunService.RenderStepped else RunService.Heartbeat

local function part(parent: Instance, shape: Enum.PartType?, color: Color3, mat: Enum.Material, tr: number): Part
	local p = Instance.new("Part")
	if shape then p.Shape = shape end
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = mat
	p.Color = color
	p.Transparency = tr
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	p.Parent = parent
	return p
end
local function dark(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end
local function easeOut(p: number): number return 1 - (1 - p) ^ 3 end

function FxLayers.Burst(at: Vector3, o: any?)
	o = o or {}
	local color: Color3 = o.color or Color3.fromRGB(255, 235, 150)
	local size: number = math.max(o.size or 4, 0.2)
	local dir: Vector3 = if o.dir and o.dir.Magnitude > 0.01 then o.dir.Unit else Vector3.yAxis
	local count: number = o.count or 1
	local cam = workspace.CurrentCamera
	local folder = Instance.new("Folder")
	folder.Name = "FxBurst"
	folder.Parent = o.parent or workspace
	local twinColor = dark(color, 0.22)
	local toCam = if cam then (cam.CFrame.Position - at) else Vector3.new(0, 0, 1)
	toCam = if toCam.Magnitude > 0.01 then toCam.Unit else Vector3.new(0, 0, 1)

	-- 1-3: core, body, dark twin (the twin sits a little behind the body, away from the camera)
	local core = part(folder, Enum.PartType.Ball, WHITE, Enum.Material.Neon, 0)
	local body = part(folder, Enum.PartType.Ball, color, Enum.Material.Neon, 0.15)
	local twin = part(folder, Enum.PartType.Ball, twinColor, Enum.Material.SmoothPlastic, 0.3)
	local twinAt = at - toCam * size * 0.18

	-- 4: motion streaks, mostly along dir
	local streaks = {}
	for i = 1, math.floor(10 * count) do
		local v = (dir * 1.4 + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2)
		v = if v.Magnitude > 0.01 then v.Unit else dir
		local s = part(folder, nil, if i % 3 == 0 then WHITE else color:Lerp(WHITE, 0.35), Enum.Material.Neon, 0)
		streaks[i] = { p = s, v = v * size * (math.random(35, 70) / 10), pos = at + v * size * 0.15 }
	end

	-- 5: contact with the world: the given surface, or the ground under it (up to 3 sizes down)
	local contactAt, contactN = nil, nil
	if o.normal then
		contactAt, contactN = at, o.normal.Unit
	else
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		local ignore = { folder }
		local lp = game:GetService("Players").LocalPlayer
		if lp and lp.Character then table.insert(ignore, lp.Character) end
		rp.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(at, Vector3.new(0, -size * 3 - 2, 0), rp)
		if hit then contactAt, contactN = hit.Position, hit.Normal end
	end
	local ring, scorch
	local contactCF
	if contactAt then
		-- a cylinder lies along X: turn X onto the surface normal
		contactCF = CFrame.lookAt(contactAt + contactN * 0.06, contactAt + contactN * 0.06 + contactN) * CFrame.Angles(0, math.rad(90), 0)
		ring = part(folder, Enum.PartType.Cylinder, color:Lerp(WHITE, 0.4), Enum.Material.Neon, 0.1)
		scorch = part(folder, Enum.PartType.Cylinder, twinColor, Enum.Material.SmoothPlastic, 0.35)
	end

	-- 6: debris chunks (tumble, gravity) + 7: the tail (smoke + embers) + specks, from one emitter box
	local debrisCols = o.debris or { color, WHITE, color:Lerp(twinColor, 0.5) }
	local chunks = {}
	for i = 1, math.floor(8 * count) do
		local k = size * (math.random(5, 11) / 100)
		local c = part(folder, nil, debrisCols[(i - 1) % #debrisCols + 1], Enum.Material.SmoothPlastic, 0)
		c.Size = Vector3.new(k, k, k)
		c.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local v = (dir + Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5) * 1.6)
		v = if v.Magnitude > 0.01 then v.Unit else dir
		chunks[i] = { p = c, v = v * size * (math.random(20, 45) / 10), w = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10)) }
	end
	local box = part(folder, nil, WHITE, Enum.Material.SmoothPlastic, 1)
	box.Size = Vector3.new(size * 0.4, size * 0.4, size * 0.4)
	box.CFrame = CFrame.new(at)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(color:Lerp(WHITE, 0.6), dark(color, 0.55))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.25), NumberSequenceKeypoint.new(1, size * 0.8) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.9, 1.6)
	smoke.Speed = NumberRange.new(size * 0.4, size * 1.2)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Acceleration = Vector3.new(0, size * 0.6, 0) -- it rises as it fades
	smoke.Drag = 3
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-60, 60)
	smoke.Rate = 0
	smoke.Parent = box
	smoke:Emit(math.floor(10 * count))
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.LightEmission = 1
	embers.Color = ColorSequence.new(WHITE, color)
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.12), NumberSequenceKeypoint.new(1, 0) })
	embers.Lifetime = NumberRange.new(0.8, 1.8)
	embers.Speed = NumberRange.new(size * 0.8, size * 2.5)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Acceleration = Vector3.new(0, size * 0.5, 0)
	embers.Drag = 2.5
	embers.Rate = 0
	embers.Parent = box
	embers:Emit(math.floor(18 * count))
	if contactAt then
		local dust = smoke:Clone()
		dust.Color = ColorSequence.new(Color3.fromRGB(235, 225, 205))
		dust.Speed = NumberRange.new(size * 1.2, size * 2.2)
		dust.SpreadAngle = Vector2.new(80, 80) -- low and wide: it rolls out across the surface
		dust.EmissionDirection = Enum.NormalId.Top
		dust.Acceleration = Vector3.new(0, size * 0.2, 0)
		local dbox = part(folder, nil, WHITE, Enum.Material.SmoothPlastic, 1)
		dbox.Size = Vector3.new(0.2, 0.2, 0.2)
		-- the box's top faces out of the surface
		local tangent = contactN:Cross(if math.abs(contactN.X) < 0.9 then Vector3.xAxis else Vector3.zAxis).Unit
		dbox.CFrame = CFrame.lookAt(contactAt + contactN * 0.2, contactAt + contactN * 0.2 + tangent, contactN)
		dust.Parent = dbox
		dust:Emit(math.floor(12 * count))
	end

	-- 8: light
	local light
	if o.light ~= false then
		light = Instance.new("PointLight")
		light.Color = color:Lerp(WHITE, 0.3)
		light.Range = math.clamp(size * 4, 8, 60)
		light.Brightness = 4
		light.Shadows = false
		light.Parent = box
	end

	local t0 = os.clock()
	local conn
	conn = STEP:Connect(function(dt)
		dt = math.min(dt, 1 / 20)
		local t = os.clock() - t0
		-- core: pops fast, gone by 0.2 s
		local pc = math.min(1, t / 0.2)
		local cs = size * 0.45 * (if pc < 0.3 then easeOut(pc / 0.3) else 1 - (pc - 0.3) / 0.7)
		core.Size = Vector3.one * math.max(cs, 0.01)
		core.CFrame = CFrame.new(at)
		core.Transparency = if pc >= 1 then 1 else 0
		-- body: swells out, then thins away by 0.45 s
		local pb = math.min(1, t / 0.45)
		body.Size = Vector3.one * math.max(size * (0.25 + 0.75 * easeOut(pb)), 0.01)
		body.CFrame = CFrame.new(at)
		body.Transparency = 0.15 + 0.85 * pb ^ 1.5
		-- dark twin: lags a touch behind the body and lasts a little longer
		local pt = math.min(1, math.max(0, t - 0.03) / 0.55)
		twin.Size = Vector3.one * math.max(size * (0.3 + 0.85 * easeOut(pt)), 0.01)
		twin.CFrame = CFrame.new(twinAt)
		twin.Transparency = 0.3 + 0.7 * pt ^ 1.2
		-- motion streaks: fly out, slow down, stretched along their speed
		local ps = math.min(1, t / 0.4)
		for _, s in streaks do
			s.v *= (1 - math.min(dt * 5, 0.6))
			s.pos += s.v * dt
			local sp = s.v.Magnitude
			local len = math.max(sp * 0.06, 0.05)
			local w = size * 0.05 * (1 - ps)
			s.p.Size = Vector3.new(math.max(w, 0.01), math.max(w, 0.01), len)
			if sp > 0.01 then s.p.CFrame = CFrame.lookAt(s.pos, s.pos + s.v) end
			s.p.Transparency = ps
		end
		-- contact: ring races out on the surface, scorch stays a moment then fades
		if ring then
			local pr = math.min(1, t / 0.4)
			local r = size * (0.4 + 1.6 * easeOut(pr))
			ring.Size = Vector3.new(0.05, r * 2, r * 2)
			ring.CFrame = contactCF
			ring.Transparency = 0.1 + 0.9 * pr
			local pz = math.min(1, t / 1.2)
			local rz = size * 0.9 * easeOut(math.min(1, t / 0.15))
			scorch.Size = Vector3.new(0.04, rz, rz)
			scorch.CFrame = contactCF * CFrame.new(-0.01, 0, 0)
			scorch.Transparency = 0.35 + 0.65 * pz ^ 2
		end
		-- debris: gravity, tumble, fade at the end
		for _, c in chunks do
			c.v += Vector3.new(0, -size * 6, 0) * dt
			c.p.CFrame = (c.p.CFrame + c.v * dt) * CFrame.Angles(c.w.X * dt, c.w.Y * dt, c.w.Z * dt)
			c.p.Transparency = math.clamp((t - 0.6) / 0.4, 0, 1)
		end
		-- light: a flash that dies away
		if light then light.Brightness = 4 * math.max(0, 1 - t / 0.45) ^ 2 end
		if t > 1.1 then
			conn:Disconnect()
			for _, p in { core, body, twin } do p:Destroy() end
			for _, s in streaks do s.p:Destroy() end
			for _, c in chunks do c.p:Destroy() end
			if ring then ring:Destroy(); scorch:Destroy() end
			task.delay(2, folder.Destroy, folder) -- smoke + embers finish drifting first (the tail)
		end
	end)
end

return FxLayers
