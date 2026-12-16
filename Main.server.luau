--[[
	Main (ServerScriptService, Script)
	Starts the services, owns the remotes, and keeps leaderstats in step with player data.
	Rule: the server owns every value. Clients only *ask* (SetSetting, RedeemCode) and the server checks.

	Remotes (ReplicatedStorage.Remotes, created here):
	  GetData     RemoteFunction  client -> server : snapshot (yields until the player's data loads)
	  DataChanged RemoteEvent     server -> client : snapshot after every change
	  SetSetting  RemoteEvent     client -> server : (key: string, value: boolean)
	  RedeemCode  RemoteFunction  client -> server : (code: string) -> (ok: boolean, message: string)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Services = ServerScriptService:WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local PondService = require(Services:WaitForChild("PondService"))
local Template = require(Services.DataService:WaitForChild("Template"))

-- remotes ---------------------------------------------------------------
local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
local function remote(class, name)
	local r = remotes:FindFirstChild(name) or Instance.new(class)
	r.Name = name
	r.Parent = remotes
	return r
end
local GetData = remote("RemoteFunction", "GetData")
local DataChanged = remote("RemoteEvent", "DataChanged")
local SetSetting = remote("RemoteEvent", "SetSetting")
local RedeemCode = remote("RemoteFunction", "RedeemCode")
-- Phase 3: yoink + tug-of-war (handled by YoinkService)
remote("RemoteFunction", "Yoink")
remote("RemoteEvent", "TugTap")
remote("RemoteEvent", "TugUpdate")
remote("RemoteEvent", "TugEnd")
remote("RemoteEvent", "YoinkFx")
-- Phase 4: movement (the tongue swing was removed in Phase 6: giant flowers now grow Blooms to yoink)
local oldSwingFx = remotes:FindFirstChild("SwingFx")
if oldSwingFx then oldSwingFx:Destroy() end
remote("RemoteEvent", "Notice") -- server -> client: short message over your head
-- Phase 5: pond
remote("RemoteEvent", "PondFx") -- server -> client: (added, sold, kind?) splash/upgrade sound at your pond
remote("RemoteFunction", "CritterAction") -- client -> server: ("ToPond"|"Sell"|"Favorite"|"SellAll", id) -> ok, message
remote("RemoteEvent", "PondAsk") -- server -> client: (kind "Slots"|"Size", text, cost) "are you sure?" for a pond sign
remote("RemoteEvent", "PondBuy") -- client -> server: (kind) the player said YES
-- Phase 7: training (handled by TrainingService)
remote("RemoteFunction", "Train") -- client -> server: ("Lollipop", i) | ("Stat", name) | ("Evolve") -> ok, message
remote("RemoteEvent", "TrainFx") -- server -> client: (power) after each lick at the Lollipop Gym
-- Phase 8: tutorial (handled by TutorialService)
remote("RemoteEvent", "TutorialFx") -- server -> client: ("Gift", tongue) | ("Frog", evolutionName, unlocks)
-- Phase 9: Robux shop (handled by ShopService)
remote("RemoteFunction", "Buy") -- client -> server: (productOrPassKey) -> ok, message ("prompt" = Roblox's buy window opened)
remote("RemoteEvent", "ShopFx") -- server -> client: (key, results) after a purchase is granted
-- 2026-12-15: Frogedex island set rewards (EconomyConfig.DexSetRewards, handled below)
local DexClaim = remote("RemoteFunction", "DexClaim") -- client -> server: (zone) -> ok, message
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

-- codes live on the server only (clients can't see the list)
local CODES = {
	RIBBIT = { Text = "+500 coins", Give = function(d) d.Coins += 500 end },
	YOINK = { Text = "+1 Lucky Yoink", Give = function(d) d.Items.LuckyYoinks += 1 end },
}

-- simple per-player cooldown so remotes can't be spammed
local last = {}
local function allowed(player, name, gap)
	last[player] = last[player] or {}
	local t = os.clock()
	if t - (last[player][name] or 0) < gap then return false end
	last[player][name] = t
	return true
end

-- what the client sees: the saved data plus a few derived numbers
local function snapshot(data)
	return {
		Coins = data.Coins,
		Tongue = data.Tongue,
		Lollipops = data.Lollipops,
		Evolution = data.Evolution,
		Stats = data.Stats,
		Inventory = data.Inventory, -- 2026-12-15: every catch lands here (the belly / Carried is gone)
		Held = data.Held,
		FreeChestClaimed = data.FreeChestClaimed,
		Pond = data.Pond,
		Frogedex = data.Frogedex,
		DexClaimed = data.DexClaimed or {}, -- island set rewards claimed (2026-12-15)
		Items = data.Items,
		Tutorial = data.Tutorial,
		TutorialProgress = data.TutorialProgress,
		Daily = data.Daily,
		Quests = data.Quests,
		Playtime = data.Playtime,
		FirstJoin = data.FirstJoin,
		Settings = data.Settings,
		Gamepasses = data.Gamepasses,
		Purchases = data.Purchases,
		Skin = data.Skin,
		OwnedSkins = data.OwnedSkins,
		FrogSkin = data.FrogSkin,
		OwnedFrogSkins = data.OwnedFrogSkins,
		TongueLevel = data.TongueLevel or 0, -- Tongue Tailor upgrades (session 35)
		CoinsPerSecond = PondService.IncomeOf(data),
		ServerTime = os.time(),
	}
end

-- leaderstats -------------------------------------------------------------
local function makeLeaderstats(player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local tongue = Instance.new("IntValue"); tongue.Name = "Tongue"; tongue.Parent = ls
	local coins = Instance.new("IntValue"); coins.Name = "Coins"; coins.Parent = ls
	-- 2026-12-15: the title of your best claimed Frogedex island set (cosmetic, shows in the player list)
	local title = Instance.new("StringValue"); title.Name = "Title"; title.Parent = ls
	ls.Parent = player
end
local function updateLeaderstats(player, data)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then return end
	ls.Tongue.Value = math.floor(data.Tongue)
	ls.Coins.Value = math.floor(math.min(data.Coins, 2 ^ 53))
	local title = ls:FindFirstChild("Title")
	if title then title.Value = Econ.DexTitle(data) end
end

DataService.Changed.Event:Connect(function(player, data)
	updateLeaderstats(player, data)
	if player.Parent then DataChanged:FireClient(player, snapshot(data)) end
end)

Players.PlayerAdded:Connect(makeLeaderstats)
for _, plr in Players:GetPlayers() do if not plr:FindFirstChild("leaderstats") then makeLeaderstats(plr) end end
Players.PlayerRemoving:Connect(function(plr) last[plr] = nil end)

-- remote handlers -----------------------------------------------------------
GetData.OnServerInvoke = function(player)
	local data = DataService.WaitFor(player)
	return data and snapshot(data)
end

SetSetting.OnServerEvent:Connect(function(player, key, value)
	if not allowed(player, "SetSetting", 0.2) then return end
	if type(key) ~= "string" or type(value) ~= "boolean" then return end
	if Template.Settings[key] == nil then return end -- only known settings
	DataService.Update(player, function(d) d.Settings[key] = value end)
end)

RedeemCode.OnServerInvoke = function(player, code)
	if not allowed(player, "RedeemCode", 1) then return false, "Slow down!" end
	if type(code) ~= "string" or #code > 30 then return false, "That code doesn't exist (or expired)." end
	code = string.upper((code:gsub("%s", "")))
	local entry = CODES[code]
	local data = DataService.Get(player)
	if not entry or not data then return false, "That code doesn't exist (or expired)." end
	if data.Codes[code] then return false, "You already used that code!" end
	DataService.Update(player, function(d)
		d.Codes[code] = true
		entry.Give(d)
	end)
	return true, "Redeemed: " .. entry.Text
end

-- 2026-12-15: claim an island's Frogedex set reward (every critter of that island caught, once per island):
-- coins + tongue lump and a title (the +% coins & luck works by itself from the moment the set is complete)
DexClaim.OnServerInvoke = function(player, zone)
	if not allowed(player, "DexClaim", 0.5) then return false, "Slow down!" end
	zone = tonumber(zone)
	if not zone or zone % 1 ~= 0 then return false, "Pick an island" end
	local r = Econ.DexSetRewards[zone]
	local data = DataService.Get(player)
	if not (r and data) then return false, "Pick an island" end
	if not Econ.DexSetDone(data, zone) then return false, "Catch every critter here first!" end
	if Econ.DexSetClaimed(data, zone) then return false, "Already claimed!" end
	DataService.Update(player, function(d)
		if type(d.DexClaimed) ~= "table" then d.DexClaimed = {} end
		d.DexClaimed[tostring(zone)] = true
		d.Coins += r.Coins
		d.Tongue += r.Tongue
	end)
	local rain = remotes:FindFirstChild("LuckyRain")
	if rain then rain:FireClient(player, "SET REWARD CLAIMED!") end
	return true, ("+%s coins, +%s tongue! Title: %s"):format(Econ.Short(r.Coins), Econ.Short(r.Tongue), r.Title)
end

-- start --------------------------------------------------------------------
PondService.Start({ DataService = DataService }, remotes)
DataService.Start()
require(Services:WaitForChild("YoinkService")).Start({ DataService = DataService }, remotes)
require(Services:WaitForChild("GateService")).Start({ DataService = DataService }, remotes)
require(Services:WaitForChild("TrainingService")).Start({ DataService = DataService }, remotes)
require(Services:WaitForChild("TutorialService")).Start({ DataService = DataService }, remotes)
require(Services:WaitForChild("ShopService")).Start({ DataService = DataService }, remotes)
require(Services:WaitForChild("GrappleService")).Start({ DataService = DataService }, remotes) -- 2026-12-15: Garden grapple climb
require(Services:WaitForChild("LeaderboardService")).Start({ DataService = DataService, PondService = PondService })
require(Services:WaitForChild("WeatherService")).Start({ YoinkService = require(Services:WaitForChild("YoinkService")) }) -- v167: weather events every 15 min
require(Services:WaitForChild("RareCatchService")).Start(remotes) -- 2026-12-15: global rare-catch banner (MessagingService)

-- pond income, deposits and offline earnings now live in PondService (Phase 5)
