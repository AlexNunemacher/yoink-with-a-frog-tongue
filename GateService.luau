--[[
	GateService (ServerScriptService.Services.GateService, ModuleScript)
	Phase 4: zone locks.
	  - Each zone gate (e.g. Map.Zone2_Garden.Gate) has RequiredLength (tongue length needed).
	  - The client opens its own copy of the gate's Barrier when you have enough tongue (MovementClient).
	  - The server checks twice a second: a player inside a locked zone (by climbing or swinging
	    around the gate) is sent back to the gate and told how much tongue they need.
	Remotes: Notice (server -> client, text) is shared with other systems.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig")) -- v163b: Short() for big numbers in notices

local GateService = {}
local DataService, remotes

local function required(zone)
	if zone.Need then return zone.Need end -- the floating islands (Farm, Jungle, Safari, Arctic)
	local area = workspace.Map:FindFirstChild(zone.Gate)
	local gate = area and area:FindFirstChild("Gate")
	return gate and gate:GetAttribute("RequiredLength") or 0
end

local lastSent = {}

local function check()
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local data = DataService.Get(plr)
		if root and data then
			for _, zone in MovementConfig.Zones do
				local need = required(zone)
				if data.Tongue < need and zone.Contains(root.Position) then
					char:PivotTo(CFrame.new(zone.ReturnTo) * CFrame.Angles(0, math.pi, 0))
					root.AssemblyLinearVelocity = Vector3.zero
					local now = os.clock()
					if now - (lastSent[plr] or 0) > 2 then
						lastSent[plr] = now
						remotes.Notice:FireClient(plr, ("The %s needs %s 👅 (you have %s)"):format(zone.Name, Econ.Short(need), Econ.Short(math.floor(data.Tongue or 0))))
					end
					break
				end
			end
		end
	end
end

function GateService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder
	Players.PlayerRemoving:Connect(function(plr) lastSent[plr] = nil end)
	-- v163j: the map gates take their tongue need from EconomyConfig.Zones[n].Gate (the Garden went 300 -> 200 and
	-- its sign still said 300). The clients read the same attribute for the sign and the barrier.
	for _, zone in MovementConfig.Zones do
		local area = zone.Gate and workspace.Map:FindFirstChild(zone.Gate)
		local gate = area and area:FindFirstChild("Gate")
		local need = zone.Zone and Econ.Zones[zone.Zone] and Econ.Zones[zone.Zone].Gate
		if gate and need then gate:SetAttribute("RequiredLength", need) end
	end
	-- session 30: portal travel (picker on the client, checks here)
	local travel = remotes:FindFirstChild("Travel") or Instance.new("RemoteFunction")
	travel.Name = "Travel"
	travel.Parent = remotes
	local lastTravel = {}
	travel.OnServerInvoke = function(plr, key)
		if type(key) ~= "string" then return false, "" end
		if os.clock() - (lastTravel[plr] or 0) < 1.5 then return false, "" end
		local dest
		for _, t in MovementConfig.Travel do if t.Key == key then dest = t end end
		local data = DataService.Get(plr)
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not (dest and data and root) then return false, "" end
		-- only from near a portal (the client opens the picker there)
		local near = false
		for _, glow in workspace.Map:GetDescendants() do
			if glow.Name == "PortalGlow" and glow:IsA("BasePart") and (glow.Position - root.Position).Magnitude < 16 then near = true break end
		end
		if not near then return false, "Walk into a portal first!" end
		if (data.Tongue or 0) < dest.Need then
			return false, ("%s needs %s 👅 (you have %s)"):format(dest.Name, Econ.Short(dest.Need), Econ.Short(math.floor(data.Tongue or 0)))
		end
		lastTravel[plr] = os.clock()
		char:PivotTo(CFrame.new(dest.Spot))
		root.AssemblyLinearVelocity = Vector3.zero
		return true, "Welcome to " .. dest.Name .. "!"
	end
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(check)
			if not ok then warn("[GateService] " .. tostring(err)) end
		end
	end)
end

return GateService
