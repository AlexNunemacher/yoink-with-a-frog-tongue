--[[
	Retention (ServerScriptService, Script) - 2026-12-17, RETENTION fixer (playtest "come back tomorrow" notes)
	Server side of the retention features. The client part is RetentionHud (StarterPlayerScripts).
	Rule: the server owns every number. The client only asks; every claim is checked here.

	1. Offline x2. PondService pays the offline earnings on join and sets the player attribute OfflineEarned (amount,
	   server side). Here that amount is remembered for this session; after OFFLINE_X2_WAIT seconds in the game the
	   player can claim the same amount again once (free, no Robux): Remotes.OfflineDouble:InvokeServer() -> ok, text.
	   Player attributes for the HUD: OfflineX2 (amount, nil when gone), OfflineX2At (server os.time() it is ready).
	2. Starter Set (the first Frogedex set, reachable on day 1): the 5 Lily Marsh critters up to Rare (Duckling, Snail,
	   Turtle, Newt, Crayfish). Claim once: Remotes.StarterSet:InvokeServer() -> ok, text. Saved as data.StarterSetClaimed.
	   Player attribute StarterSetClaimed mirrors it for the HUD (the snapshot from Main doesn't carry it).
	   The full Lily Marsh set (7, with Koi + Swan) is still claimed in the Frogedex (Main DexClaim).
	3. Golden Hour runs in WeatherService / WeatherConfig (x2 luck at :50-:55 of every hour), nothing here.

	Studio only (never live): ServerStorage.DevOffline (BindableEvent: player, secondsAway) pays offline earnings the
	way PondService does on join (same formula, so the Welcome Back popup and the x2 chip show), for tests.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local Services = ServerScriptService:WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local PondService = require(Services:WaitForChild("PondService"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local OFFLINE_X2_WAIT = 45 -- seconds in the game before the free x2 opens
local STARTER_SET = { "Duckling", "Snail", "Turtle", "Newt", "Crayfish" }
local STARTER_REWARD = { Coins = 1_000, Lucky = 1 }

local function remote(class, name)
	local r = remotes:FindFirstChild(name) or Instance.new(class)
	r.Name = name
	r.Parent = remotes
	return r
end
local OfflineDouble = remote("RemoteFunction", "OfflineDouble")
local StarterSet = remote("RemoteFunction", "StarterSet")

local lastCall = {} -- [player] = os.clock()
local function slow(player): boolean
	local t = os.clock()
	if lastCall[player] and t - lastCall[player] < 0.5 then return true end
	lastCall[player] = t
	return false
end
local function rain(player, text)
	local r = remotes:FindFirstChild("LuckyRain")
	if r then r:FireClient(player, text) end
end

---------------------------------------------------------------- 1. offline x2
local pending = {} -- [player] = { amount, readyAt }
local function offer(player)
	local amount = tonumber(player:GetAttribute("OfflineEarned"))
	if not amount or amount <= 0 or pending[player] then return end
	pending[player] = { amount = math.floor(amount), readyAt = os.time() + OFFLINE_X2_WAIT }
	player:SetAttribute("OfflineX2At", pending[player].readyAt)
	player:SetAttribute("OfflineX2", pending[player].amount)
end

OfflineDouble.OnServerInvoke = function(player)
	if slow(player) then return false, "Slow down!" end
	local p = pending[player]
	if not p or p.claimed then return false, "Nothing to double" end
	if os.time() < p.readyAt then return false, "Almost ready!" end
	if not DataService.Get(player) then return false, "Try again" end
	p.claimed = true
	DataService.Update(player, function(d) d.Coins += p.amount end, "OfflineX2")
	player:SetAttribute("OfflineX2", nil)
	player:SetAttribute("OfflineX2At", nil)
	rain(player, "AWAY COINS X2!")
	return true, "+" .. Econ.Short(p.amount) .. " coins!"
end

---------------------------------------------------------------- 2. starter set
local function starterHave(data): number
	local n = 0
	local dex = data and data.Frogedex or {}
	for _, name in STARTER_SET do if dex[name] then n += 1 end end
	return n
end

StarterSet.OnServerInvoke = function(player)
	if slow(player) then return false, "Slow down!" end
	local data = DataService.Get(player)
	if not data then return false, "Try again" end
	if data.StarterSetClaimed == true then return false, "Already claimed!" end
	if starterHave(data) < #STARTER_SET then return false, "Catch all 5 first!" end
	DataService.Update(player, function(d)
		d.StarterSetClaimed = true
		d.Coins += STARTER_REWARD.Coins
		d.Items = d.Items or {}
		d.Items.LuckyYoinks = (d.Items.LuckyYoinks or 0) + STARTER_REWARD.Lucky
	end, "StarterSet")
	player:SetAttribute("StarterSetClaimed", true)
	rain(player, "MARSH SET DONE!")
	return true, ("+%s coins, +%d Lucky Yoink!"):format(Econ.Short(STARTER_REWARD.Coins), STARTER_REWARD.Lucky)
end

---------------------------------------------------------------- join / leave
local function onJoin(player)
	player:GetAttributeChangedSignal("OfflineEarned"):Connect(function() offer(player) end)
	local data = DataService.Get(player)
	while not data and player.Parent do
		task.wait(0.3)
		data = DataService.Get(player)
	end
	if not player.Parent then return end
	if data then player:SetAttribute("StarterSetClaimed", data.StarterSetClaimed == true) end
	offer(player)
end
Players.PlayerAdded:Connect(onJoin)
for _, p in Players:GetPlayers() do task.spawn(onJoin, p) end
Players.PlayerRemoving:Connect(function(p)
	pending[p] = nil
	lastCall[p] = nil
end)

---------------------------------------------------------------- Studio test hook
if RunService:IsStudio() then
	local dev = ServerStorage:FindFirstChild("DevOffline") or Instance.new("BindableEvent")
	dev.Name = "DevOffline"
	dev.Parent = ServerStorage
	dev.Event:Connect(function(player, away)
		local data = typeof(player) == "Instance" and DataService.Get(player)
		away = tonumber(away)
		if not (data and away and away > 0) then return end
		local P = Econ.Pond
		local earned = math.floor(PondService.IncomeOf(data) * P.OFFLINE_SHARE * math.min(away, P.OFFLINE_CAP_HOURS * 3600))
		if earned <= 0 then
			warn("[Retention] DevOffline: income is 0, nothing earned")
			return
		end
		DataService.Update(player, function(d) d.Coins += earned end, "Offline")
		pending[player] = nil
		player:SetAttribute("OfflineAway", away)
		player:SetAttribute("OfflineEarned", earned)
		offer(player)
		print(("[Retention] DevOffline: %d s away -> %d coins"):format(away, earned))
	end)
end
