--!strict
-- OceanBob (2026-12-22): the floating things in Workspace.OceanScenery (models with attribute Floats = true) bob and
-- rock gently on the water. Client only, decoration only. One loop for all of them, updated ~20 times a second with
-- one BulkMoveTo call. Works with streaming: models are added / dropped as they stream in and out.
local RunService = game:GetService("RunService")

local folder = workspace:WaitForChild("OceanScenery", 30)
if not folder then
	return
end

type Floater = { base: CFrame, parts: { BasePart }, rel: { CFrame }, phase: number, amp: number, speed: number }
local floaters: { [Model]: Floater } = {}

local function add(m: Instance)
	if not m:IsA("Model") or m:GetAttribute("Floats") ~= true or floaters[m] then
		return
	end
	local base = m:GetPivot()
	local parts, rel = {}, {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			table.insert(rel, base:ToObjectSpace(d.CFrame))
		end
	end
	if #parts == 0 then
		return
	end
	local _, size = m:GetBoundingBox()
	local big = math.max(size.X, size.Z)
	local h = 0
	for i = 1, #m.Name do
		h = (h * 31 + string.byte(m.Name, i)) % 1000
	end
	floaters[m] = {
		base = base,
		parts = parts,
		rel = rel,
		phase = h / 1000 * math.pi * 2,
		amp = math.clamp(big * 0.025, 0.2, 0.6),
		speed = 0.9 + (h % 7) * 0.06,
	}
end

local function remove(m: Instance)
	if m:IsA("Model") then
		floaters[m :: Model] = nil
	end
end

for _, m in folder:GetChildren() do
	add(m)
end
folder.ChildAdded:Connect(function(m)
	task.defer(add, m) -- let an atomic model's parts arrive first
end)
folder.ChildRemoved:Connect(remove)

local acc = 0
local partsBuf: { BasePart } = {}
local cfBuf: { CFrame } = {}
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.05 then
		return
	end
	acc = 0
	local t = os.clock()
	local n = 0
	for m, f in floaters do
		if m.Parent ~= folder then
			floaters[m] = nil
			continue
		end
		local s = t * f.speed + f.phase
		local bob = CFrame.new(0, math.sin(s) * f.amp, 0)
			* CFrame.Angles(math.sin(s * 0.8 + 1.3) * 0.035, 0, math.sin(s * 0.7) * 0.035)
		local cf = f.base * bob
		for i, p in f.parts do
			n += 1
			partsBuf[n] = p
			cfBuf[n] = cf * f.rel[i]
		end
	end
	for i = #partsBuf, n + 1, -1 do
		partsBuf[i] = nil
		cfBuf[i] = nil
	end
	if n > 0 then
		workspace:BulkMoveTo(partsBuf, cfBuf, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
