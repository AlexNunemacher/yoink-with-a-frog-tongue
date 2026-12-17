--[[
	WaterFlow (StarterPlayerScripts, LocalScript) - session 31
	Makes the studded water move:
	  - every Texture named "Flow" (the waterfall sheets and streaks) scrolls DOWN at its "Speed" attribute
	  - the sea (Map.Lake) studs drift slowly sideways
	Only on the client, so it costs the server nothing.
]]
local RunService = game:GetService("RunService")

local flows, drifts = {}, {}
local function scan()
	table.clear(flows)
	table.clear(drifts)
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	for _, t in map:GetDescendants() do
		if t:IsA("Texture") then
			if t.Name == "Flow" then
				table.insert(flows, t)
			elseif t.Parent and t.Parent.Name == "LakeWater" then
				table.insert(drifts, t)
			end
		end
	end
end

task.wait(2)
scan()
-- parts can stream in later: 2026-12-17 launch audit, textures are added as they arrive (the old whole-map rescan
-- every 15 s was a regular frame hitch)
local function noteTexture(t: Instance)
	if not t:IsA("Texture") then return end
	if t.Name == "Flow" then
		if not table.find(flows, t) then table.insert(flows, t) end
	elseif t.Parent and t.Parent.Name == "LakeWater" then
		if not table.find(drifts, t) then table.insert(drifts, t) end
	end
end
do
	local map = workspace:WaitForChild("Map")
	map.DescendantAdded:Connect(noteTexture)
	map.DescendantRemoving:Connect(function(t)
		if not t:IsA("Texture") then return end
		local i = table.find(flows, t :: any)
		if i then table.remove(flows, i) end
		i = table.find(drifts, t :: any)
		if i then table.remove(drifts, i) end
	end)
end

RunService.Heartbeat:Connect(function(dt)
	for _, t in flows do
		t.OffsetStudsV = (t.OffsetStudsV + dt * (t:GetAttribute("Speed") or 10)) % 2
	end
	for _, t in drifts do
		t.OffsetStudsU = (t.OffsetStudsU + dt * 0.6) % 2
	end
end)

---------------------------------------------------------------- session 35: smooth falls flow too
-- The falls lost their studded "Flow" textures (smooth style), so the motion now comes from short white streaks that
-- slide down the front of every sheet named Fall1 / Fall2 and along the stream (part "Stream") into the Garden pond.
local holder = Instance.new("Folder")
holder.Name = "WaterFlowLocal"
holder.Parent = workspace
local runners = {} -- { part = BasePart, kind = "fall" | "stream", strips = { { p, offset, x, len } } }
local STREAK = Color3.fromRGB(235, 250, 255)
local rng = Random.new()

local function strip(size)
	local s = Instance.new("Part")
	s.Anchored, s.CanCollide, s.CanQuery, s.CanTouch, s.CastShadow = true, false, false, false, false
	s.Material = Enum.Material.SmoothPlastic
	s.Color = STREAK
	s.Transparency = 0.3
	s.Size = size
	s.Parent = holder
	return s
end

local function addRunner(part, kind)
	for _, r in runners do if r.part == part then return end end
	local r = { part = part, kind = kind, strips = {} }
	local w = part.Size.X
	local count = math.max(4, math.floor(w * (if kind == "fall" then 0.9 else 0.7)))
	for i = 1, count do
		local len = if kind == "fall" then rng:NextNumber(2.2, 4.2) else rng:NextNumber(1.4, 2.6)
		local size = if kind == "fall" then Vector3.new(rng:NextNumber(0.35, 0.7), len, 0.12) else Vector3.new(rng:NextNumber(0.3, 0.6), 0.06, len)
		table.insert(r.strips, { p = strip(size), offset = rng:NextNumber(), x = rng:NextNumber(-0.42, 0.42) * w, len = len, speed = rng:NextNumber(0.85, 1.2) })
	end
	table.insert(runners, r)
end

local function findSheets()
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	for _, p in map:GetDescendants() do
		if p:IsA("BasePart") then
			if p.Name == "Fall1" or p.Name == "Fall2" then addRunner(p, "fall")
			elseif p.Name == "Stream" then addRunner(p, "stream") end
		end
	end
end
task.spawn(function()
	task.wait(2)
	for _ = 1, 6 do findSheets(); task.wait(5) end
end)

local FALL_SPEED, STREAM_SPEED = 16, 7
RunService.Heartbeat:Connect(function(dt)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for _, r in runners do
		local part = r.part
		if not part.Parent then
			for _, s in r.strips do s.p:Destroy() end
			table.clear(r.strips)
			continue
		end
		local near = (part.Position - camPos).Magnitude < 260
		for _, s in r.strips do
			s.p.Transparency = if near then 0.3 else 1
			if not near then continue end
			if r.kind == "fall" then
				local h = part.Size.Y
				s.offset = (s.offset + dt * FALL_SPEED * s.speed / h) % 1
				local y = h / 2 - s.offset * h -- top -> bottom
				-- fade in at the top, out at the bottom
				local edge = math.min(s.offset, 1 - s.offset)
				s.p.Transparency = 0.3 + math.clamp(0.12 - edge, 0, 0.12) * 5
				-- on the side of the sheet that faces the garden (lower world Z), away from the mountain
				local front = if part.CFrame.LookVector.Z > 0 then 1 else -1
				s.p.CFrame = part.CFrame * CFrame.new(s.x, y, front * (part.Size.Z / 2 + 0.08))
			else
				local l = part.Size.Z
				s.offset = (s.offset + dt * STREAM_SPEED * s.speed / l) % 1
				local z = l / 2 - s.offset * l -- the stream looks toward the pond (its -Z): move that way
				local edge = math.min(s.offset, 1 - s.offset)
				s.p.Transparency = 0.35 + math.clamp(0.12 - edge, 0, 0.12) * 5
				s.p.CFrame = part.CFrame * CFrame.new(s.x, part.Size.Y / 2 + 0.05, z)
			end
		end
	end
end)
