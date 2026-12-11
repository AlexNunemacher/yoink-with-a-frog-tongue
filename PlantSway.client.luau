--[[
	PlantSway (StarterPlayerScripts, LocalScript), session 35
	A light breeze, only on your screen (the server and collisions don't change):
	  - trees (StudTree, AcaciaTree, PalmTree, SnowyPine): the canopy rocks gently around the top of the trunk;
	    the trunk stays still
	  - plants (flowers, ferns, reeds, cattails, tall grass, bushes): the whole plant sways from its base
	  - the small grass tufts (Map.Plants.KitTufts, and the Blades in each island's GroundKit) flutter a little more
	Only things within NEAR studs of the camera move. Every model of the Blender overworld kit has the
	attribute OverworldKit = true; the kind is the model's name.
]]
local RunService = game:GetService("RunService")

local NEAR = 150
local TREES = { StudTree = 1.1, AcaciaTree = 0.9, PalmTree = 1.6, SnowyPine = 0.8 } -- degrees
local PLANTS = {
	Daisy = 3, Tulip = 3, Fern = 2.5, Reeds = 4, Cattail = 3.5, Cattails = 3.5, TallGrass = 4.5,
	StudBush = 1.2, GiantFlower = 1.4, GiantMushroom = 0.6, Mushroom = 0.8,
}
local TUFT = 6

local entries = {} -- { pivot = CFrame, parts = { BasePart }, rest = { CFrame }, amp = radians, phase, speed }
local seen = {}

local function add(parts, pivot: CFrame, ampDeg: number, speed: number)
	if #parts == 0 then return end
	local rest = {}
	for i, p in parts do rest[i] = pivot:ToObjectSpace(p.CFrame) end
	local pos = pivot.Position
	table.insert(entries, {
		pivot = pivot, parts = parts, rest = rest, amp = math.rad(ampDeg), speed = speed,
		-- neighbours sway in a wave, not all at once
		phase = pos.X * 0.045 + pos.Z * 0.03,
	})
end

local function register(m: Instance)
	if seen[m] then return end
	-- v162l: the Blender garden bushes (hedges on the cliffs, BushSway = true): their leaves sway from the base
	if m:IsA("Model") and m:GetAttribute("BushSway") then
		local parts = {}
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and (p.Name:find("Leaf") or p.Name:find("Berry")) then table.insert(parts, p) end
		end
		if #parts == 0 then return end -- not streamed in yet: try again on the next scan
		seen[m] = true
		local cf, size = m:GetBoundingBox()
		add(parts, CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0)), 2.2, 1.1)
		return
	end
	-- v162s: the Blender canopy trees in the Garden: the leaf blocks rock around the top of the trunk
	if m:IsA("Model") and m.Name == "CanopyTree" then
		local parts = {}
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and p.Name:find("Leaf") then table.insert(parts, p) end
		end
		if #parts == 0 then return end
		seen[m] = true
		local piv = m:GetPivot().Position
		local cf, size = m:GetBoundingBox()
		add(parts, CFrame.new(piv + Vector3.new(0, size.Y * 0.45, 0)), 1.0, 0.9)
		return
	end
	if m:IsA("Model") and m:GetAttribute("OverworldKit") then
		local amp = TREES[m.Name]
		if amp then
			local trunk = m:FindFirstChild("Trunk")
			if not (trunk and trunk:IsA("BasePart")) then return end
			seen[m] = true
			local parts = {}
			for _, p in m:GetChildren() do
				if p:IsA("BasePart") and p ~= trunk then table.insert(parts, p) end
			end
			local top = trunk.Position + Vector3.new(0, trunk.Size.Y * 0.35, 0)
			-- v162e: the Blender spawn-kit tree inside it: only its leaves and flowers sway
			local nl = m:FindFirstChild("NewLook")
			if nl and nl:GetAttribute("SwayTop") then
				parts = {}
				for _, p in nl:GetChildren() do
					if p:IsA("BasePart") and (p.Name:find("Leaf") or p.Name:find("Flower")) then table.insert(parts, p) end
				end
				top = nl:GetAttribute("SwayTop")
			end
			add(parts, CFrame.new(top), amp, 0.9)
			return
		end
		amp = PLANTS[m.Name]
		if amp then
			seen[m] = true
			local parts = {}
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and not (p.Parent and p.Parent:GetAttribute("BushSway")) then table.insert(parts, p) end -- v162l: a Blender bush inside sways on its own
			end
			local cf, size = m:GetBoundingBox()
			add(parts, CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0)), amp, 1.3)
		end
	elseif m:IsA("MeshPart") and m.Parent and (m.Parent.Name == "KitTufts" or (m.Parent.Name == "GroundKit" and m.Name == "Blade")) then
		seen[m] = true
		add({ m }, CFrame.new(m.Position - Vector3.new(0, m.Size.Y / 2, 0)), TUFT, 1.8)
	end
end

local function scan()
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	for _, d in map:GetDescendants() do register(d) end
end
task.spawn(function()
	task.wait(3)
	for _ = 1, 8 do scan(); task.wait(6) end
	-- v162l: with streaming, parts can arrive later: register a model when one of its parts shows up
	local map = workspace:FindFirstChild("Map")
	if map then
		map.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") and d.Parent and d.Parent:IsA("Model") then
				local m = d.Parent
				task.delay(0.5, function() if m.Parent then register(m) end end)
			end
		end)
	end
end)

local parts, cfs = {}, {}
RunService.Heartbeat:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	local t = os.clock()
	table.clear(parts)
	table.clear(cfs)
	for _, e in entries do
		if (e.pivot.Position - camPos).Magnitude > NEAR then continue end
		local w = t * e.speed + e.phase
		-- a slow main sway plus a small faster flutter, mostly along X (the breeze)
		local ax = (math.sin(w) * 0.8 + math.sin(w * 2.7) * 0.2) * e.amp
		local az = math.sin(w * 0.7 + 1.3) * 0.35 * e.amp
		local rot = e.pivot * CFrame.Angles(az, 0, ax)
		for i, p in e.parts do
			if p.Parent then
				table.insert(parts, p)
				table.insert(cfs, rot * e.rest[i])
			end
		end
	end
	if #parts > 0 then workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged) end
end)
