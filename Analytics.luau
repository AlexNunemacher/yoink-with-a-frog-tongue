--[[
	Analytics (ServerScriptService.Services, ModuleScript)
	2026-12-17 (ANALYTICS agent, skill rbx-instrument-analytics): AnalyticsService logging, so the owner can read the
	economy in Creator Hub -> Analytics (Economy, Funnels, Custom events).

	- COINS (one currency, "Coins"): DataService.Update(player, fn, why) calls Analytics.Changed after every change.
	  `why` names the reason ("PondIncome", {"TongueSkin", "Lava"}, ...; KINDS below). A change with no `why` from
	  TrainingService is worked out from the data (Lollipop / CoachCricket / Evolution sink, Lick source); anything
	  else is "Other" with the script name in CustomField03.
	  Fast flows (pond income every second, licks, critter sales, Other) are summed and sent once a minute
	  (and when the player leaves); everything else is sent at once. Inside DataService.Transaction events wait and
	  are only sent if the transaction succeeds (Hold / Release).
	  Custom fields on every economy event: 01 = "Evolution - <name>", 02 = "Island - <best open island>".
	- CUSTOM EVENTS: "Evolved" (value = minutes since first join; 01 = new evolution, 02 = from) and
	  "IslandUnlocked" (an island's tongue gate is crossed; value = minutes since first join; 01 = island,
	  02 = evolution, 03 = "Via - <script that gave the tongue>").
	- SHOP FUNNEL "RobuxShop" (recurring, one session per shop open): 1 Opened Shop (ShopUI -> Remotes.ShopFunnel),
	  2 Tapped Item (ShopService onBuy), 3 Purchase Prompt (Roblox's buy window shown), 4 Bought (grant / pass).
	- LIMITS: at most ~15 events a minute per player (token bucket; the place limit is 120 + 20 x CCU a minute).
	  Over it, coin events wait in the minute sum and funnel / custom events are dropped (counted).
	- Studio: Roblox drops analytics from Studio, so here every call is only checked and counted; a "[Analytics]"
	  line with the counts is printed every 30 s when something new was sent.
]]
local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local Analytics = {}

local SOURCE, SINK = Enum.AnalyticsEconomyFlowType.Source, Enum.AnalyticsEconomyFlowType.Sink
local TT = Enum.AnalyticsEconomyTransactionType
local F1 = Enum.AnalyticsCustomFieldKeys.CustomField01.Name
local F2 = Enum.AnalyticsCustomFieldKeys.CustomField02.Name
local F3 = Enum.AnalyticsCustomFieldKeys.CustomField03.Name
local CURRENCY = "Coins"
local IS_STUDIO = RunService:IsStudio()

-- every reason a coin balance changes: { flow, transaction type, batch = summed and sent once a minute }
local KINDS = {
	-- sources
	PondIncome = { SOURCE, TT.Gameplay.Name, batch = true }, -- the Living Pond, every second (PondService)
	Lick = { SOURCE, TT.Gameplay.Name, batch = true }, -- coins per lick at the Lollipop Gym (TrainingService)
	Sell = { SOURCE, TT.Shop.Name, batch = true }, -- selling critters (PondService)
	Offline = { SOURCE, TT.TimedReward.Name }, -- coins earned while away (PondService)
	OfflineX2 = { SOURCE, TT.TimedReward.Name }, -- "double your away coins" (Retention)
	Daily = { SOURCE, TT.TimedReward.Name }, -- Daily Lily Pads
	Playtime = { SOURCE, TT.TimedReward.Name }, -- playtime rewards
	Quest = { SOURCE, TT.Gameplay.Name }, -- one finished daily quest
	QuestChest = { SOURCE, TT.Gameplay.Name }, -- the quest reward chests (1-3 quests done)
	FreeChest = { SOURCE, TT.Gameplay.Name }, -- favorite-the-game chest
	Code = { SOURCE, "Code" }, -- a redeemed code
	StarterSet = { SOURCE, TT.Gameplay.Name }, -- Lily Marsh starter set (Retention)
	DexSet = { SOURCE, TT.Gameplay.Name }, -- a Frogedex island set reward
	GoldenFly = { SOURCE, TT.Onboarding.Name }, -- a new frog's first Golden Fly bonus
	FirstKoi = { SOURCE, TT.Onboarding.Name }, -- a new frog's first critter bonus
	CoinBag = { SOURCE, TT.Gameplay.Name }, -- Coin Bag power-up
	RobuxPack = { SOURCE, TT.IAP.Name }, -- coins from a Robux product (sku = product key)
	-- sinks
	Lollipop = { SINK, TT.Shop.Name },
	CoachCricket = { SINK, TT.Shop.Name },
	Evolution = { SINK, TT.Gameplay.Name },
	TongueLevel = { SINK, TT.Shop.Name },
	TongueSkin = { SINK, TT.Shop.Name },
	FrogSkin = { SINK, TT.Shop.Name },
	Wagon = { SINK, TT.Shop.Name },
	PondSlots = { SINK, TT.Shop.Name },
	PondSize = { SINK, TT.Shop.Name },
	-- either way
	Other = { nil, "Other", batch = true },
}

local counts = { Economy = 0, Funnel = 0, Custom = 0, Batched = 0, Dropped = 0, Errors = 0 }
local lastPrinted = ""
Analytics.Counts = counts

---------------------------------------------------------------- sending (rate limited, never errors)
local buckets = {} -- player -> { tokens, t }
local RATE_PER_MIN, BURST = 15, 20
local function takeToken(player): boolean
	local b = buckets[player]
	local now = os.clock()
	if not b then
		b = { tokens = BURST, t = now }
		buckets[player] = b
	end
	b.tokens = math.min(BURST, b.tokens + (now - b.t) * RATE_PER_MIN / 60)
	b.t = now
	if b.tokens < 1 then return false end
	b.tokens -= 1
	return true
end

local warned = {}
local function send(kind: string, method, ...)
	local ok, err = pcall(method, AnalyticsService, ...)
	if ok then
		counts[kind] += 1
	else
		counts.Errors += 1
		local key = kind .. tostring(err)
		if not warned[key] then
			warned[key] = true
			warn("[Analytics] " .. kind .. " event failed: " .. tostring(err))
		end
	end
end

---------------------------------------------------------------- helpers
local function bestIsland(tongue: number): string
	local name = Econ.Zones[1] and Econ.Zones[1].Name or "?"
	for _, z in Econ.Zones do
		if tongue >= (z.Gate or 0) then name = z.Name end
	end
	return name
end

local function econFields(d, extra: string?)
	local f = {
		[F1] = "Evolution - " .. tostring(d.Evolution or "?"),
		[F2] = "Island - " .. bestIsland(tonumber(d.Tongue) or 0),
	}
	if extra then f[F3] = extra end
	return f
end

local function minutesSinceFirstJoin(d): number
	local first = tonumber(d.FirstJoin) or 0
	if first <= 0 then return 0 end
	return math.max(0, math.floor((os.time() - first) / 60))
end

local function scriptName(src: string?): string
	if type(src) ~= "string" or src == "" then return "?" end
	return src:match("([%w_]+)$") or src
end

---------------------------------------------------------------- coins: minute sums
local sums = {} -- player -> { [key] = { flow, tt, sku, amount, balance, fields } }

local function flush(player)
	local list = sums[player]
	if not list then return end
	for key, s in list do
		local amount = math.floor(s.amount)
		if amount >= 1 then
			send("Economy", AnalyticsService.LogEconomyEvent, player, s.flow, CURRENCY, amount, math.max(0, math.floor(s.balance)),
				s.tt, s.sku, s.fields)
			s.amount -= amount
		end
		if s.amount < 1 then list[key] = nil end
	end
	if next(list) == nil then sums[player] = nil end
end

local function addSum(player, flow, tt, sku, amount, balance, fields)
	local list = sums[player] or {}
	sums[player] = list
	local key = tostring(flow) .. "|" .. tt .. "|" .. sku .. "|" .. tostring(fields[F3])
	local s = list[key]
	if not s then
		s = { flow = flow, tt = tt, sku = sku, amount = 0, fields = fields }
		list[key] = s
	end
	s.amount += amount
	s.balance = balance
	s.fields = fields -- the newest evolution / island
	counts.Batched += 1
end

---------------------------------------------------------------- transactions (DataService.Transaction)
local held = {} -- player -> { depth, events = { fn } }
function Analytics.Hold(player)
	local h = held[player] or { depth = 0, events = {} }
	held[player] = h
	h.depth += 1
end
function Analytics.Release(player, ok: boolean)
	local h = held[player]
	if not h then return end
	h.depth -= 1
	if not ok then h.events = {} end
	if h.depth > 0 then return end
	held[player] = nil
	for _, fn in h.events do pcall(fn) end
end
local function later(player, fn)
	local h = held[player]
	if h then table.insert(h.events, fn) else fn() end
end

---------------------------------------------------------------- the coin / progress hook (DataService.Update)
local function resolve(why, d, before, delta: number, caller: string?)
	local kind, sku
	if type(why) == "table" then
		kind, sku = why[1], why[2]
	elseif type(why) == "string" then
		kind = why
	end
	local extra
	if not kind or not KINDS[kind] then
		local from = scriptName(caller)
		if kind then
			extra = "Reason - " .. tostring(kind) -- a reason this module doesn't know: Other, so the dashboard keeps it
			kind = "Other"
		elseif from == "TrainingService" then
			-- TrainingService (GYM agent's file) passes no reason: read it from what changed
			if delta > 0 then
				kind = "Lick"
			elseif d.Evolution ~= before.Evolution then
				kind, sku = "Evolution", tostring(d.Evolution)
			elseif d.Lollipops ~= before.Lollipops then
				kind, sku = "Lollipop", "Lollipop " .. tostring(d.Lollipops)
			else
				kind = "CoachCricket"
			end
		else
			kind = "Other"
			extra = "Script - " .. from
		end
	end
	return kind, tostring(sku or kind), extra
end

-- d = the data after the change, before = DataService's copy from before it, why = the caller's reason,
-- caller = the calling script's path (only when why is nil and the coins changed)
function Analytics.Changed(player, d, before, why, caller: string?)
	local coins0, coins1 = tonumber(before.Coins) or 0, tonumber(d.Coins) or 0
	local delta = coins1 - coins0
	if delta ~= 0 then
		local kind, sku, extra = resolve(why, d, before, delta, caller)
		local info = KINDS[kind]
		local flow = info[1] or (if delta > 0 then SOURCE else SINK)
		if (flow == SOURCE) ~= (delta > 0) then
			-- e.g. a sink reason on a change that added coins: keep the sign right, note it
			flow = if delta > 0 then SOURCE else SINK
			extra = extra or ("Reason - " .. kind)
			kind = "Other"
			info = KINDS.Other
		end
		local fields = econFields(d, extra)
		local amount = math.abs(delta)
		later(player, function()
			if info.batch or not takeToken(player) then
				addSum(player, flow, info[2], sku, amount, coins1, fields)
			elseif amount >= 1 then
				send("Economy", AnalyticsService.LogEconomyEvent, player, flow, CURRENCY, math.floor(amount + 0.5),
					math.max(0, math.floor(coins1)), info[2], sku, fields)
			end
		end)
	end
	-- evolutions
	if d.Evolution ~= before.Evolution and d.Evolution ~= nil then
		local fields = { [F1] = "Evolution - " .. tostring(d.Evolution), [F2] = "From - " .. tostring(before.Evolution) }
		local minutes = minutesSinceFirstJoin(d)
		later(player, function()
			if takeToken(player) then send("Custom", AnalyticsService.LogCustomEvent, player, "Evolved", minutes, fields)
			else counts.Dropped += 1 end
		end)
	end
	-- island gates crossed (tongue is never spent, so each gate is crossed once)
	local t0, t1 = tonumber(before.Tongue) or 0, tonumber(d.Tongue) or 0
	if t1 > t0 then
		for i, z in Econ.Zones do
			local gate = z.Gate or 0
			if i > 1 and gate > t0 and gate <= t1 then
				local fields = {
					[F1] = "Island - " .. z.Name,
					[F2] = "Evolution - " .. tostring(d.Evolution or "?"),
					[F3] = "Via - " .. scriptName(caller),
				}
				local minutes = minutesSinceFirstJoin(d)
				later(player, function()
					if takeToken(player) then send("Custom", AnalyticsService.LogCustomEvent, player, "IslandUnlocked", minutes, fields)
					else counts.Dropped += 1 end
				end)
			end
		end
	end
end

---------------------------------------------------------------- Robux shop funnel
local FUNNEL = "RobuxShop"
local STEPS = { "Opened Shop", "Tapped Item", "Purchase Prompt", "Bought" }
local SESSION_MAX = 15 * 60 -- a shop visit older than this is over
local shop = {} -- player -> { id, t, done = { [step] = true } }
local OPEN_FROM = { Shop = true, StarterPack = true }

local function funnelStep(player, s, step: number, fields)
	if s.done[step] then return end
	s.done[step] = true
	if takeToken(player) then
		send("Funnel", AnalyticsService.LogFunnelStepEvent, player, FUNNEL, s.id, step, STEPS[step], fields)
	else
		counts.Dropped += 1
	end
end

function Analytics.ShopOpened(player, from: string)
	local s = { id = HttpService:GenerateGUID(false), t = os.clock(), done = {} }
	shop[player] = s
	funnelStep(player, s, 1, { [F1] = "From - " .. from })
end

-- step 2-4 for a product / pass key. onlyIfOpen: skip when there is no shop visit (a receipt retry after a rejoin)
function Analytics.ShopStep(player, step: number, key: string, onlyIfOpen: boolean?)
	local s = shop[player]
	if not s or os.clock() - s.t > SESSION_MAX then
		if onlyIfOpen then return end
		Analytics.ShopOpened(player, "Other") -- bought from somewhere other than the shop / Starter Pack windows
		s = shop[player]
	end
	funnelStep(player, s, step, { [F1] = "Item - " .. tostring(key) })
end

---------------------------------------------------------------- start (ShopService.Start)
local started = false
function Analytics.Start(remotes: Folder)
	if started then return end
	started = true
	-- client -> server: ("Open", "Shop" | "StarterPack") when a Robux shop window opens (ShopUI)
	local ev = remotes:FindFirstChild("ShopFunnel") or Instance.new("RemoteEvent")
	ev.Name = "ShopFunnel"
	ev.Parent = remotes
	local lastOpen = {}
	ev.OnServerEvent:Connect(function(player, what, from)
		if what ~= "Open" or type(from) ~= "string" or not OPEN_FROM[from] then return end
		local t = os.clock()
		if t - (lastOpen[player] or 0) < 3 then return end
		lastOpen[player] = t
		Analytics.ShopOpened(player, from)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastOpen[player] = nil
		pcall(flush, player)
		sums[player], shop[player], buckets[player], held[player] = nil, nil, nil, nil
	end)
	task.spawn(function()
		local n = 0
		while true do
			task.wait(30)
			n += 1
			if n % 2 == 0 then
				for player in sums do pcall(flush, player) end
			end
			if IS_STUDIO then
				local line = ("economy %d, funnel %d, custom %d, summed %d, dropped %d, errors %d"):format(
					counts.Economy, counts.Funnel, counts.Custom, counts.Batched, counts.Dropped, counts.Errors)
				if line ~= lastPrinted then
					lastPrinted = line
					print("[Analytics] sent " .. line .. " (Studio: Roblox ignores these, only counted)")
				end
			end
		end
	end)
end

-- Studio tests: send every minute sum now
function Analytics.FlushAll()
	for player in sums do pcall(flush, player) end
end

return Analytics
