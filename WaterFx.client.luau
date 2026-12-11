--[[
	WaterFx (StarterPlayerScripts, LocalScript), session 35
	The water reacts to you (only on your screen, nothing on the server):
	  - walking / hopping across water leaves expanding ripple rings behind your feet
	  - landing in water (after a jump or a fall) makes a splash: 3 rings + a burst of drops
	  - the low-poly lake near you gently bobs (all tiles together, so no seams show)
	Water = anything tagged "WaterSurface" (the old water parts, now invisible, and the new water meshes).
	Ring mesh: ReplicatedStorage.WaterFx.Ripple (from the Blender structure kit).
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local fxFolder = ReplicatedStorage:WaitForChild("WaterFx")
local RIPPLE = fxFolder:WaitForChild("Ripple")
local Pool = require(ReplicatedStorage:WaitForChild("Pool")) -- v162t: ripples and splash drops are reused

local holder = Instance.new("Folder")
holder.Name = "WaterFxLocal"
holder.Parent = workspace

local ripplePool = Pool.new(function()
	local r = RIPPLE:Clone()
	r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch, r.CastShadow = true, false, false, false, false
	return r
end, nil, 20)
local splashPool = Pool.new(function()
	local a = Instance.new("Part")
	a.Anchored, a.CanCollide, a.CanQuery, a.CanTouch, a.CastShadow, a.Transparency = true, false, false, false, false, 1
	a.Size = Vector3.new(1, 1, 1)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Drops"
	e.Color = ColorSequence.new(Color3.fromRGB(220, 250, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.5, 0.8)
	e.Speed = NumberRange.new(10, 16)
	e.SpreadAngle = Vector2.new(35, 35)
	e.Acceleration = Vector3.new(0, -45, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = a
	return a
end, nil, 4)

local RING_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function ring(pos: Vector3, startSize: number, endSize: number, life: number?)
	local r = ripplePool:Get()
	r.Size = Vector3.new(startSize, 0.06, startSize)
	r.CFrame = CFrame.new(pos)
	r.Transparency = 0.15
	r.Parent = holder
	local info = if life then TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) else RING_INFO
	TweenService:Create(r, info, { Size = Vector3.new(endSize, 0.06, endSize), Transparency = 1 }):Play()
	ripplePool:ReleaseAfter(r, info.Time + 0.05)
end

local function splash(pos: Vector3)
	for i = 0, 2 do
		task.delay(i * 0.12, function() ring(pos, 1.5, 9 + i * 3, 1.1) end)
	end
	local a = splashPool:Get()
	a.CFrame = CFrame.new(pos)
	a.Parent = holder
	a.Drops:Emit(22)
	splashPool:ReleaseAfter(a, 1.2)
end

-- the water meshes that bob (their resting CFrame is kept the first time we see them)
local bobbers = {} -- [MeshPart] = rest CFrame
local function track(p)
	if p:IsA("MeshPart") then bobbers[p] = p.CFrame end
end
for _, p in CollectionService:GetTagged("WaterMesh") do track(p) end
CollectionService:GetInstanceAddedSignal("WaterMesh"):Connect(track)
CollectionService:GetInstanceRemovedSignal("WaterMesh"):Connect(function(p) bobbers[p] = nil end)

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local movingParts, movingCFrames = {}, {}
local lastRipple, wasOnWater, airTime, lastY = 0, false, 0, nil
RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local t = os.clock()
	local onWater, hitPos = false, nil
	if root and hum then
		params.FilterDescendantsInstances = { char, holder }
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), params)
		if hit and (CollectionService:HasTag(hit.Instance, "WaterSurface") or CollectionService:HasTag(hit.Instance, "WaterMesh")) then
			onWater, hitPos = true, hit.Position
		end
		local grounded = hum.FloorMaterial ~= Enum.Material.Air
		if not grounded then airTime += dt else
			if onWater and airTime > 0.35 then splash(hitPos + Vector3.new(0, 0.15, 0)) end
			airTime = 0
		end
		local v = root.AssemblyLinearVelocity
		if onWater and grounded and Vector3.new(v.X, 0, v.Z).Magnitude > 3 and t - lastRipple > 0.2 then
			lastRipple = t
			ring(hitPos + Vector3.new(0, 0.12, 0), 1.2, 6)
		elseif onWater and grounded and t - lastRipple > 1.1 then -- standing still: a slow small ring now and then
			lastRipple = t
			ring(hitPos + Vector3.new(0, 0.12, 0), 1, 4, 1.4)
		end
	end
	wasOnWater = onWater
	-- gentle bob for the lake near you (all tiles in step)
	local cam = workspace.CurrentCamera
	local focus = (root and root.Position) or (cam and cam.CFrame.Position) or Vector3.zero
	-- v162t: one BulkMoveTo for all near tiles (cheaper than ~200 single CFrame writes every frame)
	local lift = Vector3.new(0, math.sin(t * 1.4) * 0.12, 0)
	table.clear(movingParts); table.clear(movingCFrames)
	for p, rest in bobbers do
		if p.Parent == nil then bobbers[p] = nil; continue end
		if (rest.Position - focus).Magnitude < 160 then
			-- every tile moves together, so the edges always line up (no seams between tiles)
			table.insert(movingParts, p)
			table.insert(movingCFrames, rest + lift)
		end
	end
	if #movingParts > 0 then
		workspace:BulkMoveTo(movingParts, movingCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
