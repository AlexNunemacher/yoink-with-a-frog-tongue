--[[
	Main (ServerScriptService, Script)
	Starts the services, owns the remotes, and keeps leaderstats in step with player data.
	Rule: the server owns every value. Clients only *ask* (SetSetting, RedeemCode) and the server checks.

	Remotes (ReplicatedStorage.Remotes, created here):
	  GetData     RemoteFunction  client -> server : snapshot (yields until the player's data loads)
	  DataChanged RemoteEvent     server -> client : { F = snapshot } first, then { O = ops } with only what changed
	                                               (2026-12-17, see "replication" below; ClientData rebuilds it)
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
	-- 2026-12-20 (owner: "make the codes do more"): bigger rewards; After runs once the save has the code
	RIBBIT = { Text = "+2,500 coins and 2 Lucky Yoinks", Give = function(d) d.Coins += 2500; d.Items.LuckyYoinks += 2 end },
	YOINK = {
		Text = "3 Lucky Yoinks and x2 Luck for 15 minutes",
		Give = function(d) d.Items.LuckyYoinks += 3 end,
		After = function(player)
			require(ServerScriptService.Services.YoinkService).Extend(player, "luck", 900)
		end,
	},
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
		-- 2026-12-21: islands reached by grapple (GateService). It was missing here, so the Travel picker stayed
		-- grey ("Grapple there first") after you arrived
		Reached = data.Reached or {},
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

-- replication (2026-12-17 network fix; the Breaker playtest: with 301 critters one full snapshot was 86 KB and it went
-- out on every change, ~300-600 KB/s per player while licking). Now:
--   * the first message to a player is the full snapshot: { F = snapshot }
--   * after that only what changed: { O = { { path, 1, value } | { path, 0 } } }  (1 = set, 0 = remove; path = list of
--     keys from the snapshot's top, e.g. { "Items", "LuckyYoinks" }). A table where most entries changed (an Inventory
--     sell shifts every index after it) is sent whole as one op.
--   * a change that only touches HOT numbers (coins ticking up, tongue from licks, playtime) waits up to FLUSH_EVERY s
--     and goes out together with the next ones; anything else (catches, items, tutorial, settings...) goes out at
--     once, so it still arrives before any effect remote the service fires right after its DataService.Update.
-- ClientData applies the ops on a copy, so ClientData.Get() keeps the same full snapshot shape and Changed still fires.
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local FLUSH_EVERY = 0.3
local HOT = { Coins = true, Tongue = true, ServerTime = true, CoinsPerSecond = true, Playtime = true }
local sent = {} -- [player] = deep copy of what the client has (nil = nothing yet: send the full snapshot)
local pending = {} -- [player] = true: HOT changes not sent yet

local function deepCopy(t)
	local c = {}
	for k, v in t do c[k] = if type(v) == "table" then deepCopy(v) else v end
	return c
end

local function opPath(path, k)
	local p = table.clone(path)
	table.insert(p, k)
	return p
end

-- ops that turn `old` into `new` (both plain tables); `path` = where they sit in the snapshot
local function diffInto(old, new, path, ops)
	local start, n = #ops, 0
	for k, v in new do
		n += 1
		local o = old[k]
		if type(v) == "table" then
			if type(o) == "table" then
				table.insert(path, k)
				diffInto(o, v, path, ops)
				table.remove(path)
			else
				table.insert(ops, { opPath(path, k), 1, v })
			end
		elseif v ~= o then
			table.insert(ops, { opPath(path, k), 1, v })
		end
	end
	for k in old do
		if new[k] == nil then table.insert(ops, { opPath(path, k), 0 }) end
	end
	local made = #ops - start
	if #path > 0 and made > 4 and made > n / 3 then -- most of this table changed: send it whole
		for i = #ops, start + 1, -1 do ops[i] = nil end
		table.insert(ops, { table.clone(path), 1, new })
	end
end

-- keep `sent` in step with the ops (values copied: the live data keeps changing under us)
local function applyOps(root, ops)
	for _, op in ops do
		local path, t = op[1], root
		for i = 1, #path - 1 do
			local k = path[i]
			if type(t[k]) ~= "table" then t[k] = {} end
			t = t[k]
		end
		local v = op[3]
		t[path[#path]] = if op[2] == 0 then nil elseif type(v) == "table" then deepCopy(v) else v
	end
end

-- Studio meter (ServerStorage attribute DevNetMeter = true): rough bytes the old full snapshots would have sent vs
-- what is sent now, on player attributes NetOldBytes / NetNewBytes / NetMsgs. Off in live games.
local function meterOn(): boolean
	return RunService:IsStudio() and ServerStorage:GetAttribute("DevNetMeter") == true
end
local function sizeOf(v): number
	local t = typeof(v)
	if t == "string" then return #v + 2 end
	if t == "number" then return 9 end
	if t == "boolean" or t == "nil" then return 1 end
	if t == "table" then
		local n = 2
		for k, x in v do n += sizeOf(k) + sizeOf(x) end
		return n
	end
	return 13 -- Color3 / Vector3 / other datatypes
end
local function meter(player, oldBytes: number, newMsg)
	if not meterOn() then return end
	player:SetAttribute("NetOldBytes", (player:GetAttribute("NetOldBytes") or 0) + oldBytes)
	if newMsg then
		player:SetAttribute("NetNewBytes", (player:GetAttribute("NetNewBytes") or 0) + sizeOf(newMsg))
		player:SetAttribute("NetMsgs", (player:GetAttribute("NetMsgs") or 0) + 1)
	end
end

-- send what changed; force = false: hold back changes that only touch HOT numbers
local function replicate(player, data, force: boolean)
	local snap = snapshot(data)
	local base = sent[player]
	if not base then
		sent[player] = deepCopy(snap)
		pending[player] = nil
		local msg = { F = snap }
		DataChanged:FireClient(player, msg)
		meter(player, 0, msg)
		return
	end
	local ops = {}
	diffInto(base, snap, {}, ops)
	if #ops == 0 then pending[player] = nil; return end
	if not force then
		local hotOnly = true
		for _, op in ops do
			if not HOT[op[1][1]] then hotOnly = false break end
		end
		if hotOnly then pending[player] = true; return end
	end
	pending[player] = nil
	applyOps(base, ops)
	local msg = { O = ops }
	DataChanged:FireClient(player, msg)
	meter(player, 0, msg)
end

DataService.Changed.Event:Connect(function(player, data)
	updateLeaderstats(player, data)
	if meterOn() then meter(player, sizeOf(snapshot(data)), nil) end
	if player.Parent then replicate(player, data, false) end
end)

task.spawn(function()
	while true do
		task.wait(FLUSH_EVERY)
		for player in pending do
			local data = DataService.Get(player)
			if data and player.Parent then
				local ok, err = pcall(replicate, player, data, true)
				if not ok then warn("[Main] replicate: " .. tostring(err)) end
			else
				pending[player] = nil
			end
		end
	end
end)

Players.PlayerAdded:Connect(makeLeaderstats)
for _, plr in Players:GetPlayers() do if not plr:FindFirstChild("leaderstats") then makeLeaderstats(plr) end end
Players.PlayerRemoving:Connect(function(plr) last[plr] = nil; sent[plr] = nil; pending[plr] = nil end)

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
	end, { "Code", code })
	if entry.After then pcall(entry.After, player) end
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
	end, { "DexSet", "DexSet " .. zone })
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
