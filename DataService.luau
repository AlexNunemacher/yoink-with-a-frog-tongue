--[[
	DataService (ServerScriptService.Services.DataService, ModuleScript)
	Loads, saves and session-locks every player's data. The server is the only writer.

	Record saved per player (key "Player_<UserId>"):
	  { Data = <DataTemplate shape>, Lock = { Job = JobId, Time = os.time() } | nil }

	Session lock: a server claims the key on load and refreshes Lock.Time on every autosave.
	Another server will not load the key while the lock is younger than LOCK_EXPIRE
	(this stops two servers saving over each other when a player server-hops fast).
	A crashed server's lock simply expires.

	API:
	  DataService.Get(player) -> data table (nil until loaded)
	  DataService.WaitFor(player) -> data table (yields until loaded, nil if the player left)
	  DataService.Update(player, fn(data)) -> applies a change, then replicates it (undone if fn errors, error re-raised)
	  DataService.Transaction(player, fn) -> ok, err: several changes that all happen or none (Robux receipts)
	  DataService.Changed: BindableEvent (player, data)
]]
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Template = require(script:WaitForChild("Template"))
local Econ = require(game:GetService("ReplicatedStorage"):WaitForChild("EconomyConfig")) -- 2026-12-15: Belly Size refund
local YoinkConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("YoinkConfig")) -- 2026-12-16: decor refund
-- 2026-12-17: AnalyticsService logging (coins, evolutions, island unlocks). If it is missing or fails, nothing changes here.
local Analytics
do
	local m = script.Parent:FindFirstChild("Analytics")
	local ok, a = pcall(function() return m and require(m) end)
	Analytics = if ok then a else nil
end

local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_EVERY = 60 -- seconds; also refreshes the lock
local LOCK_EXPIRE = 300 -- a lock older than this is treated as abandoned
local LOAD_RETRIES = 8 -- ~40 s of waiting for another server to let go
-- 2026-12-22: Studio only. ServerStorage attribute DevStore = "some name" loads and saves in that test store instead of the
-- real one, to test leaving and rejoining. The leaderboards are not written then (LeaderboardService). Leave it off.
local testStore = false
if RunService:IsStudio() then
	local dev = game:GetService("ServerStorage"):GetAttribute("DevStore")
	if type(dev) == "string" and dev ~= "" then
		STORE_NAME = "DevTest_" .. dev
		testStore = true
		warn("[DataService] DevStore is on: loading and saving in the test store " .. STORE_NAME)
	end
end
local JOB = if game.JobId ~= "" then game.JobId else "Studio"

local DataService = {}
DataService.Changed = Instance.new("BindableEvent")

local store
local memoryMode = false
do
	local ok, result = pcall(function() return DataStoreService:GetDataStore(STORE_NAME) end)
	if ok then store = result else
		memoryMode = true
		warn("[DataService] DataStores unavailable, using memory only (nothing saves): " .. tostring(result))
	end
end

-- v163g: Studio only. ServerStorage attribute DevFreshProfile = true -> everyone joins as a brand-new player and
-- nothing loads or saves (memory mode), to test the first minute without touching real saves. Leave it off.
if RunService:IsStudio() and game:GetService("ServerStorage"):GetAttribute("DevFreshProfile") == true then
	memoryMode = true
	warn("[DataService] DevFreshProfile is on: new-player test, nothing loads or saves")
end

local profiles = {} -- [player] = { Data = table, Key = string, Released = bool }
local loaded = {} -- [player] = BindableEvent fired when the profile is ready

local function deepCopy(t)
	local c = {}
	for k, v in t do c[k] = if type(v) == "table" then deepCopy(v) else v end
	return c
end

-- fill in fields that exist in the template but not in an older save
local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = if type(v) == "table" then deepCopy(v) else v
		elseif type(v) == "table" and type(data[k]) == "table" and next(v) ~= nil then
			reconcile(data[k], v)
		end
	end
end

-- 2026-12-16 MIGRATION (owner: "Remove decor from the game completely"): old saves drop Pond.Decor and the decor
-- Frogdex entries. Each decor is paid back in coins at what it was worth in the game: its duplicate sell value (the
-- old EconomyConfig.Pond.DECOR_SELL by rarity x the CritterRate of the best island you have opened; decor was never
-- sold for coins, only won or rolled from Robux crates) x its mutation (+10% per mutation rank, as its buff was).
-- data.DecorRefundNotice holds the amount until the one-time notice is shown (onJoin).
local OLD_DECOR_SELL = { Common = 40, Uncommon = 100, Rare = 300, Epic = 1_000, Legendary = 4_000 }
local OLD_DECOR_NAMES = { "LilyLamp", "TulipPatch", "GardenGnome", "Sunflower", "MushroomRing", "FireflyJar", "BirdBath",
	"FrogFountain", "LotusLantern", "RoseArch", "ToadStatue", "CrystalLily" }
local function migrateDecor(data): number
	local pond = type(data.Pond) == "table" and data.Pond or nil
	local list = pond and pond.Decor
	local refund = 0
	if type(list) == "table" then
		local rate = Econ.Zones[1].CritterRate
		for _, z in Econ.Zones do
			if (tonumber(data.Tongue) or 0) >= z.Gate then rate = math.max(rate, z.CritterRate) end
		end
		for _, d in list do
			if type(d) == "table" then
				local rank = (d.Mutation and YoinkConfig.MutationRank[d.Mutation]) or 0
				refund += math.floor((OLD_DECOR_SELL[d.Rarity] or 40) * rate * (1 + rank * 0.1))
			end
		end
	end
	if pond then pond.Decor = nil end
	if type(data.Frogedex) == "table" then
		for _, n in OLD_DECOR_NAMES do data.Frogedex[n] = nil end
	end
	if refund > 0 then
		data.Coins = (tonumber(data.Coins) or 0) + refund
		data.DecorRefundNotice = (tonumber(data.DecorRefundNotice) or 0) + refund
	end
	return refund
end
DataService.MigrateDecor = migrateDecor -- for tests (sample data)

local function withRetries(fn)
	local delay = 1
	for attempt = 1, 4 do
		local ok, a, b = pcall(fn)
		if ok then return true, a, b end
		warn(("[DataService] DataStore call failed (try %d): %s"):format(attempt, tostring(a)))
		if attempt < 4 then task.wait(delay); delay *= 2 end
	end
	return false
end

-- returns data or nil + reason ("locked" | "error")
local function loadKey(key)
	if memoryMode then return deepCopy(Template) end
	for _ = 1, LOAD_RETRIES do
		local lockedByOther = false
		local ok, record = withRetries(function()
			return store:UpdateAsync(key, function(old)
				old = old or { Data = deepCopy(Template) }
				local lock = old.Lock
				if lock and lock.Job ~= JOB and os.time() - (lock.Time or 0) < LOCK_EXPIRE then
					lockedByOther = true
					return nil -- don't write: someone else owns this session
				end
				old.Lock = { Job = JOB, Time = os.time() }
				return old
			end)
		end)
		if not ok then return nil, "error" end
		if not lockedByOther and record then
			local data = record.Data or deepCopy(Template)
			reconcile(data, Template)
			-- 2026-12-15 (owner: "remove strength in its entirety"): old saves drop Strength (it gave luck; your tongue
			-- gives that luck now). The x2 Strength Training pass perk becomes x2 Tongue Training (same Roblox pass id).
			data.Strength = nil
			if data.Gamepasses and data.Gamepasses.x2Strength then
				data.Gamepasses.x2Training = true
				data.Gamepasses.x2Strength = nil
			end
			-- 2026-12-15 (owner: "Remove the belly and have there just be an inventory"): critters still in your belly
			-- move to the Inventory (all of them, even past INVENTORY_SLOTS: nothing is lost), and the coins spent on
			-- the removed Belly Size stat come back.
			if type(data.Carried) == "table" then
				data.Inventory = data.Inventory or {}
				for _, c in data.Carried do table.insert(data.Inventory, c) end
			end
			data.Carried = nil
			if data.Stats and data.Stats.BellySize then
				local refund = Econ.BellyRefund((tonumber(data.Stats.BellySize) or 1) - 1)
				data.Stats.BellySize = nil
				if refund > 0 then data.Coins = (data.Coins or 0) + refund end
			end
			migrateDecor(data) -- 2026-12-16
			-- 2026-12-22 (the 7 new rarities): saved critters show their kind's tier name now (a Farm Common is an
			-- Uncommon, a Celestial Mythic Divine). Only the label changes: Rate, size and mutation stay as saved.
			for _, list in { data.Inventory, data.Pond and data.Pond.Critters } do
				if type(list) == "table" then
					for _, c in list do
						local info = type(c) == "table" and c.Name and YoinkConfig.Critters[c.Name]
						if info and c.Rarity ~= info.Rarity then c.Rarity = info.Rarity end
					end
				end
			end
			-- 2026-12-22 (owner: "Have the boosts shown default to being turned on"): every save gets Show Buffs ON once
			-- (old saves had it off by default, so "off" can't be told from "turned off"); after that their choice stays
			if not data.BuffsOnOnce then
				data.Settings = data.Settings or {}
				data.Settings.AfficherBonus = true
				data.BuffsOnOnce = true
			end
			return data
		end
		task.wait(5)
	end
	return nil, "locked"
end

local function saveKey(key, data, release)
	if memoryMode then return true end
	return (withRetries(function()
		return store:UpdateAsync(key, function(old)
			old = old or {}
			-- never overwrite a session another server has since claimed
			if old.Lock and old.Lock.Job ~= JOB and os.time() - (old.Lock.Time or 0) < LOCK_EXPIRE then
				return nil
			end
			old.Data = data
			old.Lock = if release then nil else { Job = JOB, Time = os.time() }
			return old
		end)
	end))
end

local function replicate(player, data)
	DataService.Changed:Fire(player, data)
end

function DataService.Get(player)
	local p = profiles[player]
	return p and p.Data
end

function DataService.WaitFor(player)
	if profiles[player] then return profiles[player].Data end
	-- 2026-12-22: another script's PlayerAdded can run just before ours; it got nil then (no pass check, no welcome luck)
	while not loaded[player] and player.Parent do task.wait() end
	if profiles[player] then return profiles[player].Data end
	local ev = loaded[player]
	if not ev then return nil end
	ev.Event:Wait()
	return profiles[player] and profiles[player].Data
end

-- 2026-12-17 (Breaker playtest): a change that errors half-way is undone, so the data is never left half-changed.
-- restorePoint copies the data before the change: every field and small table in full, big lists (more than BIG
-- entries: Inventory, Pond.Critters, Frogedex...) only as a list of the same entries (cheap; an insert / remove /
-- reorder is undone, an edit inside one critter record is not). restoreInto puts it back in place, so tables other
-- code holds stay the same tables.
local BIG = 64
-- copies: the tables made here (merged back in place); a big list's entries are the live ones (put back as they are)
local function restorePoint(t, full: boolean?, copies)
	local n = 0
	if not full then
		for _ in t do
			n += 1
			if n > BIG then
				local c = table.clone(t)
				copies[c] = true
				return c
			end
		end
	end
	local c = {}
	copies[c] = true
	for k, v in t do c[k] = if type(v) == "table" then restorePoint(v, full, copies) else v end
	return c
end
local function restoreInto(target, saved, copies)
	for k in target do
		if saved[k] == nil then target[k] = nil end
	end
	for k, v in saved do
		local cur = target[k]
		if type(v) == "table" and type(cur) == "table" and copies[v] then
			restoreInto(cur, v, copies)
		else
			target[k] = v
		end
	end
end

-- applies fn(data) and replicates it. If fn errors, the data goes back to how it was and the error is raised again
-- (callers that pcall, like ShopService's receipts, still see it fail).
-- why (optional, 2026-12-17): the reason for a coin change, for Analytics ("PondIncome" or { "TongueSkin", "Lava" }).
function DataService.Update(player, fn, why)
	local p = profiles[player]
	if not p then return false end
	local copies = {}
	local saved = restorePoint(p.Data, false, copies)
	local ok, err = pcall(fn, p.Data)
	if not ok then
		warn("[DataService] a change failed and was undone: " .. tostring(err))
		restoreInto(p.Data, saved, copies)
		error(err, 0)
	end
	replicate(player, p.Data)
	local d = p.Data
	if Analytics and (d.Coins ~= saved.Coins or d.Tongue ~= saved.Tongue or d.Evolution ~= saved.Evolution) then
		local caller = if why == nil or d.Tongue ~= saved.Tongue then debug.info(2, "s") else nil
		local aok, aerr = pcall(Analytics.Changed, player, d, saved, why, caller)
		if not aok then warn("[DataService] analytics: " .. tostring(aerr)) end
	end
	return true
end

-- 2026-12-17: several changes (and DataService.Update calls) that must all happen or none, like the lines of a Robux
-- purchase: fn() runs; if it errors, the whole data (a full copy, big lists too) goes back to how it was before.
-- -> ok, err. Use for rare things only (the full copy costs ~1 ms with a big Inventory).
function DataService.Transaction(player, fn): (boolean, any)
	local p = profiles[player]
	if not p then return false, "no data" end
	local copies = {}
	local saved = restorePoint(p.Data, true, copies)
	if Analytics then Analytics.Hold(player) end -- coin events wait: sent only if the transaction succeeds
	local ok, err = pcall(fn, p.Data)
	if Analytics then pcall(Analytics.Release, player, ok) end
	if not ok then
		if profiles[player] == p then
			warn("[DataService] a transaction failed and was undone: " .. tostring(err))
			restoreInto(p.Data, saved, copies)
			replicate(player, p.Data)
		end
		return false, err
	end
	return true
end

-- save right now (Robux purchases: the receipt is only marked done once this succeeds)
function DataService.SaveNow(player): boolean
	local p = profiles[player]
	if not p or p.Released then return false end
	return saveKey(p.Key, p.Data, false) == true
end

function DataService.IsMemoryMode()
	return memoryMode
end

-- true when nothing here is a real player's progress (memory mode or a Studio test store)
function DataService.IsTest(): boolean
	return memoryMode or testStore
end

-- v163i: true while this player is playing a /newplayer test profile (never saved)
function DataService.IsFresh(player): boolean
	local p = profiles[player]
	return p ~= nil and p.Fresh == true
end

local function onJoin(player)
	loaded[player] = Instance.new("BindableEvent")
	local key = "Player_" .. player.UserId
	local data, reason = loadKey(key)
	if not player.Parent then
		-- left while loading: let go of the lock we may have taken
		if data then saveKey(key, data, true) end
		return
	end
	if not data then
		player:Kick(if reason == "locked"
			then "Your pond is still saving on another server. Please rejoin in a minute!"
			else "Couldn't load your data (Roblox servers are busy). Please rejoin!")
		return
	end
	-- v163i (owner: "make it so i can play the tutorial"): Studio only. After typing /newplayer in chat, the next
	-- playtest starts you as a brand-new player (tutorial from step 0). Your real save is left as it was: this
	-- fresh profile is marked Released, so it is never saved, and the real one is unlocked right away.
	local fresh = false
	if RunService:IsStudio() and not memoryMode and data.DevFreshNext then
		data.DevFreshNext = nil
		saveKey(key, data, true)
		data = deepCopy(Template)
		fresh = true
		warn("[DataService] /newplayer: you are a brand-new player this playtest (nothing saves)")
	end
	if data.FirstJoin == 0 then data.FirstJoin = os.time() end
	profiles[player] = { Data = data, Key = key, Released = fresh or nil, Fresh = fresh }
	loaded[player]:Fire()
	replicate(player, data)
	-- 2026-12-16: one-time notice for the decor refund (migrateDecor); shown once, then forgotten
	if tonumber(data.DecorRefundNotice) then
		task.delay(10, function()
			local p = profiles[player]
			local amount = p and tonumber(p.Data.DecorRefundNotice)
			local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
			local notice = remotes and remotes:FindFirstChild("Notice")
			if not (amount and notice and player.Parent) then return end
			notice:FireClient(player, "Pond decorations were removed from the game. You got " .. Econ.Short(amount) .. " coins for yours!")
			p.Data.DecorRefundNotice = nil
		end)
	end
end

local leaving = 0 -- saves of players who left that are still being written (BindToClose waits for them)
local function onLeave(player)
	local p = profiles[player]
	profiles[player] = nil
	if loaded[player] then loaded[player]:Destroy(); loaded[player] = nil end
	if p and not p.Released then
		p.Released = true
		-- 2026-12-22: the last player's leave closes the server; it did not wait for this save, so it could be cut off
		leaving += 1
		pcall(saveKey, p.Key, p.Data, true)
		leaving -= 1
	end
end

function DataService.Start()
	Players.PlayerAdded:Connect(onJoin)
	Players.PlayerRemoving:Connect(onLeave)
	for _, plr in Players:GetPlayers() do task.spawn(onJoin, plr) end

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_EVERY)
			for plr, p in profiles do
				if not p.Released then saveKey(p.Key, p.Data, false) end
				task.wait(0.5) -- spread writes out
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for plr, p in profiles do
			if not p.Released then
				p.Released = true
				pending += 1
				task.spawn(function() saveKey(p.Key, p.Data, true); pending -= 1 end)
			end
		end
		local t0 = os.clock()
		while pending + leaving > 0 and os.clock() - t0 < 25 do task.wait(0.2) end
	end)

	if memoryMode then warn("[DataService] memory mode") end
	if RunService:IsStudio() and not memoryMode then
		print("[DataService] Studio: saving to the real DataStore '" .. STORE_NAME .. "'")
	end
end

return DataService
