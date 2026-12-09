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
						remotes.Notice:FireClient(plr, ("The %s needs %d 👅 (you have %d)"):format(zone.Name, need, data.Tongue))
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
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(check)
			if not ok then warn("[GateService] " .. tostring(err)) end
		end
	end)
end

return GateService
