--[[
	PortalSwirl (StarterPlayerScripts, LocalScript) - 2026-12-17
	Animates the Travel Portal v2 models (Art/Portal2026-12-17, attribute Portal2026 on the model):
	  - parts with SpinSpeed (degrees/s) turn round SpinAxis through SpinCenter (both in the part's own space),
	  - parts with Float bob up and down and turn slowly (the shards),
	  - the Core part pulses.
	Client only (the server never moves them), only portals within 260 studs of the camera, ~30 times a second.
	The portals are found by the Portal2026 attribute anywhere under workspace.Map.
]]
local map = workspace:WaitForChild("Map")
local camera = workspace.CurrentCamera
local NEAR = 260

type Item = { part: BasePart, base: CFrame, kind: string, speed: number, axis: Vector3, centre: Vector3, phase: number, tr: number }
local portals: { [Model]: { Item } } = {}

local function collect(m: Model)
	if portals[m] then return end
	local list = {}
	for _, d in m:GetDescendants() do
		if not d:IsA("BasePart") then continue end
		local spin = d:GetAttribute("SpinSpeed")
		if typeof(spin) == "number" then
			local ax = d:GetAttribute("SpinAxis")
			local c = d:GetAttribute("SpinCenter")
			table.insert(list, { part = d, base = d.CFrame, kind = "spin", speed = math.rad(spin),
				axis = if typeof(ax) == "Vector3" then ax.Unit else Vector3.zAxis, centre = if typeof(c) == "Vector3" then c else Vector3.zero,
				phase = 0, tr = d.Transparency })
		elseif d:GetAttribute("Float") then
			table.insert(list, { part = d, base = d.CFrame, kind = "float", speed = 0, axis = Vector3.yAxis, centre = Vector3.zero,
				phase = (d.Position.X + d.Position.Z) * 0.37, tr = d.Transparency })
		elseif d:GetAttribute("Pulse") then
			table.insert(list, { part = d, base = d.CFrame, kind = "pulse", speed = 0, axis = Vector3.yAxis, centre = Vector3.zero,
				phase = 0, tr = d.Transparency })
		end
	end
	portals[m] = list
end

local function scan()
	for _, d in map:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("Portal2026") then collect(d) end
	end
end
scan()
-- streaming: the models are Atomic, but if parts still arrive late the portal's list is rebuilt once they have
local pending: { [Model]: boolean } = {}
local function recollect(m: Model)
	if pending[m] then return end
	pending[m] = true
	task.defer(function()
		pending[m] = nil
		if m.Parent then portals[m] = nil; collect(m) end
	end)
end
map.DescendantAdded:Connect(function(d)
	if d:IsA("Model") and d:GetAttribute("Portal2026") then recollect(d)
	elseif d:IsA("BasePart") then
		local m = d:FindFirstAncestorWhichIsA("Model")
		while m and not m:GetAttribute("Portal2026") do m = m:FindFirstAncestorWhichIsA("Model") end
		if m then recollect(m) end
	end
end)
map.DescendantRemoving:Connect(function(d)
	if portals[d :: any] then portals[d :: any] = nil end
end)

local t0 = os.clock()
while true do
	task.wait(1 / 30)
	local t = os.clock() - t0
	local cam = camera and camera.CFrame.Position or Vector3.zero
	for m, list in portals do
		if not m.Parent then portals[m] = nil continue end
		local first = list[1]
		if not first or (first.base.Position - cam).Magnitude > NEAR then continue end
		for _, it in list do
			local p = it.part
			if it.kind == "spin" then
				-- turn about the axis through the centre, both in the part's own (start) frame
				p.CFrame = it.base * CFrame.new(it.centre) * CFrame.fromAxisAngle(it.axis, it.speed * t) * CFrame.new(-it.centre)
			elseif it.kind == "float" then
				local up = math.sin(t * 1.3 + it.phase) * 0.45
				p.CFrame = (it.base + Vector3.new(0, up, 0)) * CFrame.Angles(0, math.sin(t * 0.4 + it.phase) * 0.6, 0)
			else
				p.Transparency = math.clamp(it.tr + 0.18 + math.sin(t * 2.6) * 0.18, 0, 0.9)
			end
		end
	end
end
