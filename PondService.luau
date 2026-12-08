--[[
	PondService (ServerScriptService.Services.PondService, ModuleScript)
	Gives every player who joins a free pond (Workspace.Map.PlayerPonds.Pond_1..8):
	  - sets the pond's "Owner" attribute to the player's UserId (string) and the player's "Pond" attribute
	  - writes "<Name>'s Pond" on the OwnerSign
	Frees the pond when the player leaves. 8 ponds = 8 players max per server (set in Game Settings).
]]
local Players = game:GetService("Players")

local PondService = {}
local ponds = workspace:WaitForChild("Map"):WaitForChild("PlayerPonds")

local function signLabel(pond)
	local sign = pond:FindFirstChild("OwnerSign")
	return sign and sign:FindFirstChildWhichIsA("TextLabel", true)
end

local function setSign(pond, text, color)
	local label = signLabel(pond)
	if label then
		label.Text = text
		label.TextColor3 = color
		-- empty ponds show no sign at all (less clutter); owned ponds show the owner's name
		local bb = label:FindFirstAncestorWhichIsA("BillboardGui")
		if bb then bb.Enabled = text ~= "Empty Pond" end
	end
end

function PondService.GetPond(player)
	local i = player:GetAttribute("Pond")
	return i and ponds:FindFirstChild("Pond_" .. i)
end

local function assign(player)
	for i = 1, 8 do
		local pond = ponds:FindFirstChild("Pond_" .. i)
		local owner = pond and pond:GetAttribute("Owner")
		if pond and (owner == nil or owner == "") then
			pond:SetAttribute("Owner", tostring(player.UserId))
			player:SetAttribute("Pond", i)
			setSign(pond, player.DisplayName .. "'s Pond", Color3.fromRGB(255, 222, 60))
			return pond
		end
	end
	warn("[PondService] no free pond for " .. player.Name .. " (server should be capped at 8 players)")
	return nil
end

local function free(player)
	local pond = PondService.GetPond(player)
	if pond and pond:GetAttribute("Owner") == tostring(player.UserId) then
		pond:SetAttribute("Owner", "")
		setSign(pond, "Empty Pond", Color3.new(1, 1, 1))
	end
end

function PondService.Start()
	for _, pond in ponds:GetChildren() do
		if pond:IsA("Model") then
			pond:SetAttribute("Owner", "")
			setSign(pond, "Empty Pond", Color3.new(1, 1, 1))
		end
	end
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(free)
	for _, plr in Players:GetPlayers() do assign(plr) end
end

return PondService
