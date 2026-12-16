--[[
	YoinkService (ServerScriptService.Services.YoinkService, ModuleScript)
	Phase 3 core: spawns bugs and critters, checks every yoink, runs tug-of-war, rolls catches.
	The client only says "I yoinked that" and "tap"; the server decides everything.
	Phase 6: decor (DecorSpawn points + Blooms on giant flowers) and helpful items (ItemSpawn points + one per
	spawn area) are yoinkable too. Item buffs (Lucky Clover, Speedy Fly, Magnet Moth) live here in memory;
	Sticky Honey is saved (Items.StickyHoney). Decor goes into Pond.Decor.
	Phase 10: NOTHING is instant. Every yoink (bug, item, decor, critter) starts a tug that takes about
	Tug seconds of tapping (YoinkConfig). 2026-12-15: TAP FAST fights, harder per rarity: tap power, pull-back and
	timeout come from EconomyConfig.TugCurves / TugRule (bugs and items: the easy curve). The Magnet Moth and
	the Auto-Yoink pass run their own slower "auto tugs" on bugs (autoTugs) instead of grabbing instantly.
	TugEnd's catch table has Type = "Bug" | "Item" | "Decor" | "Critter" (the client plays the matching cinematic).

	Remotes (added to ReplicatedStorage.Remotes):
	  Yoink      RemoteFunction client -> server : (target: Model, stamp: number) -> result table
	  TugTap     RemoteEvent    client -> server : ()
	  TugUpdate  RemoteEvent    server -> client : (progress 0..1)
	  TugEnd     RemoteEvent    server -> client : (won: boolean, catch: table?)
	  YoinkFx    RemoteEvent    server -> all    : (player, targetPosition) so everyone sees tongues

	2026-12-15 PER-PLAYER SPAWNS: every player has their own bugs/critters/items/decor (pools, see "per-player spawns");
	  the server keeps plain entries and only the owner's client builds the models (YoinkSpawnsClient, Remotes.MySpawns).
	World (on each client): Workspace.Yoinkables holds YOUR spawned bug/critter Models (built locally).
	Each one is tagged "Yoinkable" with attributes Type ("Bug"|"Critter"), Kind, Base (CFrame for the client bob).
]]
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Climb = require(ReplicatedStorage:WaitForChild("ClimbConfig")) -- 2026-12-15: Garden grapple climb (ledge spawns + coin bonus)
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
-- v167 weather events (WeatherService sets workspace.Weather / WeatherUntil; numbers in WeatherConfig)
local Weather = require(ReplicatedStorage:WaitForChild("WeatherConfig"))
local function weatherNow(): string?
	local w = workspace:GetAttribute("Weather")
	if type(w) == "string" and w ~= "" and (workspace:GetAttribute("WeatherUntil") or 0) > workspace:GetServerTimeNow() then return w end
	return nil
end
local CritterModels = require(game:GetService("ReplicatedStorage"):WaitForChild("CritterModels")) -- session 35b: shared with the client (3D menu icons)

local YoinkService = {}
local DataService
local rng = Random.new()

local folder = Instance.new("Folder")
folder.Name = "Yoinkables"
folder.Parent = workspace

-- 2026-12-15 per-player spawns: the bug / critter / item / decor models are built on each client now
-- (ReplicatedStorage.YoinkableModels, used by YoinkSpawnsClient); the old makeBug moved there.

---------------------------------------------------------------- spawning
local function weightedPick(list)
	local total = 0
	for _, e in list do total += e.Weight end
	local r = rng:NextNumber() * total
	for _, e in list do
		r -= e.Weight
		if r <= 0 then return e end
	end
	return list[#list]
end
-- weighted pick lists: bugs (Golden Flies come from GoldenChance instead) and critters per zone
local bugList = {}
local zoneBugLists = {} -- v158: [zone] = the usual bugs + that island's themed bugs (Bugs[k].Zone)
for name, b in Config.Bugs do
	if b.Weight > 0 and not b.Zone then table.insert(bugList, { Name = name, Weight = b.Weight }) end
end
for name, b in Config.Bugs do
	if b.Weight > 0 and b.Zone then
		if not zoneBugLists[b.Zone] then zoneBugLists[b.Zone] = table.clone(bugList) end
		table.insert(zoneBugLists[b.Zone], { Name = name, Weight = b.Weight })
	end
end
local critterLists = {} -- [zone] = { { Name, Weight } }
for name, c in Config.Critters do
	critterLists[c.Zone] = critterLists[c.Zone] or {}
	table.insert(critterLists[c.Zone], { Name = name, Weight = c.Weight })
end
-- Phase 6 pick lists: items, decor (DecorSpawn points) and blooms (decor with rarer odds)
local itemList, decorList, bloomList = {}, {}, {}
for name, it in Config.Items do table.insert(itemList, { Name = name, Weight = it.Weight }) end
for name, d in Config.Decor do
	table.insert(decorList, { Name = name, Weight = d.Weight })
	table.insert(bloomList, { Name = name, Weight = d.Weight * (Config.BLOOM_RARITY_BOOST[d.Rarity] or 1) })
end
local areas = {} -- { part, settings, bugs = n, critters = n }
local points = {} -- fixed spawn points: { index, pos, typ = "Item" | "Decor", zone, bloom }

-- v162k (owner: "dont let anything spawn on this bridge area, including critters and flowers and anything"):
-- parts tagged NoSpawnZone (Map.NoSpawnZones: the docks, the boardwalk, the Garden gate landing) block every spawn
-- v163f (owner: "dont let anything get in a radius of the portal like in the screenshot, or any of the shops"):
-- nothing spawns within a circle round every travel portal (portal + 14 studs, hub portal + 12) or shop (+ 5).
-- The map's props were moved out of the same circles in Studio (attribute V163fMovedFrom).
local keepClear
local function inKeepClear(pos: Vector3): boolean
	if not keepClear then
		keepClear = {}
		local map = workspace:FindFirstChild("Map")
		local function add(m, pad)
			if m and m:IsA("Model") then
				local cf, sz = m:GetBoundingBox()
				table.insert(keepClear, { pos = cf.Position, r = math.max(sz.X, sz.Z) / 2 + pad })
			end
		end
		local hub = map and map:FindFirstChild("Hub")
		add(hub and hub:FindFirstChild("TravelPortal"), 12)
		local future = map and map:FindFirstChild("Future")
		for _, z in (future and future:GetChildren() or {}) do
			add(z:FindFirstChild("PortalNewLook"), 14)
			local shops = z:FindFirstChild("IslandShops")
			for _, s in (shops and shops:GetChildren() or {}) do add(s, 5) end
		end
		local shops = map and map:FindFirstChild("Shops")
		for _, s in (shops and shops:GetChildren() or {}) do
			if s.Name ~= "LollipopGym" and s.Name ~= "CoachCricketField" then add(s, 5) end -- big fields, not a doorway
		end
		-- 2026-12-15b: the 💪 pad + big lollipop moved to the east side (where Bucky's Lodge was): keep it clear too
		local gym = shops and shops:FindFirstChild("LollipopGym")
		add(gym and gym:FindFirstChild("LickPad"), 5)
	end
	for _, c in keepClear do
		if math.abs(pos.Y - c.pos.Y) < 25 and Vector3.new(pos.X - c.pos.X, 0, pos.Z - c.pos.Z).Magnitude < c.r then return true end
	end
	return false
end

local function inNoSpawn(pos: Vector3)
	if inKeepClear(pos) then return true end
	for _, z in CollectionService:GetTagged("NoSpawnZone") do
		if z:IsA("BasePart") then
			local l = z.CFrame:PointToObjectSpace(pos)
			if math.abs(l.X) <= z.Size.X / 2 and math.abs(l.Z) <= z.Size.Z / 2 and math.abs(l.Y) <= z.Size.Y / 2 then return true end
		end
	end
	return false
end

local function randomPointIn(area: BasePart, low: number, high: number)
	local s = area.Size
	local cf
	-- v163g (owner: "have this group of critters spawn around the center fountain"): an area with RingInner
	-- spawns in a ring between that radius and the area's edge (the starter group round Grandpa Toad's pond)
	local inner = area:GetAttribute("RingInner")
	for _ = 1, 25 do
		local x = rng:NextNumber(-s.X / 2 + 2, s.X / 2 - 2)
		local z = rng:NextNumber(-s.Z / 2 + 2, s.Z / 2 - 2)
		if type(inner) == "number" then
			local a = rng:NextNumber(0, math.pi * 2)
			local r = math.sqrt(rng:NextNumber(inner ^ 2, (math.min(s.X, s.Z) / 2 - 2) ^ 2))
			x, z = math.cos(a) * r, math.sin(a) * r
		end
		local y = -s.Y / 2 + rng:NextNumber(low, high)
		cf = area.CFrame * CFrame.new(x, y, z)
		if not inNoSpawn(cf.Position) then break end
	end
	return cf
end

---------------------------------------------------------------- per-player spawns (2026-12-15)
-- Owner: "make it so that critters are only captured per person ... you have your own critters and you have your own
-- progression, and somebody like hogging all the critters is not hurting you".
-- Every player has their OWN pool of bugs, critters, items, decor and blooms (same areas, caps, odds and respawn times
-- as before, per player). The server keeps each one as a plain table (an "entry", no Instance) and tells only its
-- owner's client (Remotes.MySpawns); YoinkSpawnsClient builds the models locally in workspace.Yoinkables near the frog.
-- A yoink names an entry Id and is checked against the catcher's own pool, so nobody else can see, aim at or take yours.
-- Entries answer GetAttribute / SetAttribute / GetPivot / PivotTo / Destroy / .Parent like the old models did, so the
-- tug, catch, magnet, Belly Flop and auto-yoink code below works on them unchanged.
local pools = {} -- [player] = { byId = { [id] = entry }, byArea = { [area] = { [entry] = true } }, nextId, ready, out }
local spawnRemote -- Remotes.MySpawns (made in Start)
local function send(player, ...)
	local pool = pools[player]
	if pool and pool.ready then table.insert(pool.out, { ... }) end
end
local Entry = {}
Entry.__index = Entry
function Entry:GetAttribute(k) return self.attrs[k] end
function Entry:SetAttribute(k, v)
	self.attrs[k] = v
	if k == "Busy" and self.Parent then send(self.owner, "b", self.id, v == true) end
end
function Entry:GetPivot() return self.cf end
function Entry:PivotTo(cf) self.cf = cf end
function Entry:Destroy()
	if not self.Parent then return end
	self.Parent = nil
	local pool = pools[self.owner]
	if pool and pool.byId[self.id] == self then
		pool.byId[self.id] = nil
		if self.area and pool.byArea[self.area] then pool.byArea[self.area][self] = nil end
		send(self.owner, "r", self.id)
	end
end
local function packEntry(e)
	local a = e.attrs
	return { i = e.id, t = a.Type, k = a.Kind, cf = e.cf, z = a.Zone, s = e.scale, c = a.ClimbTier, h = a.ClimbHill, b = a.Bloom, busy = a.Busy }
end
local function myEntries(player)
	local list = {}
	local pool = pools[player]
	if pool then for _, e in pool.byId do table.insert(list, e) end end
	return list
end
-- the client sends the Id of one of ITS OWN things (an old client might still send the model)
local function resolveTarget(player, target)
	if typeof(target) == "Instance" then target = target:GetAttribute("Id") end
	local pool = pools[player]
	if not pool or type(target) ~= "number" then return nil end
	return pool.byId[target]
end

-- spread things out: try 30 random spots and keep the one farthest from everything already in that area
-- (plain random points clump; this "best candidate" pick gives an even, natural-looking spread)
-- 2026-12-15: "everything already in that area" = this player's own things there
local function spreadPointIn(area, low: number, high: number, player)
	local others = {}
	local pool = pools[player]
	for e in (pool and pool.byArea[area] or {}) do table.insert(others, e.cf.Position) end
	if #others == 0 then return randomPointIn(area.part, low, high) end
	local best, bestD = nil, -1
	for _ = 1, 30 do
		local cf = randomPointIn(area.part, low, high)
		local d = math.huge
		for _, p in others do
			local dx, dz = p.X - cf.X, p.Z - cf.Z
			d = math.min(d, dx * dx + dz * dz)
		end
		if d > bestD then best, bestD = cf, d end
	end
	return best
end

local function groundBelow(pos: Vector3)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { folder }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -60, 0), params)
	return hit and hit.Position
end

local spawnOne -- forward

-- a new thing in this player's pool. cf = where the client builds it; extra = { scale, point, <attributes> }
local function register(player, area, typ, kind, cf, extra)
	local pool = pools[player]
	if not pool then return nil end
	pool.nextId += 1
	local e = setmetatable({ id = pool.nextId, owner = player, area = area, cf = cf, Parent = folder, attrs = {
		Type = typ, Kind = kind, Id = pool.nextId,
		Zone = if area then (area.part:GetAttribute("Zone") or 1) else 1, -- sets bug value and critter strength
	} }, Entry)
	-- 2026-12-15 ledge catching: everything on a climb ledge (bugs and items too) knows its ledge + hill
	if area and area.climbTier then e.attrs.ClimbTier, e.attrs.ClimbHill = area.climbTier, area.climbHill end
	for k, v in (extra or {}) do
		if k == "scale" then e.scale = v elseif k == "point" then e.point = v else e.attrs[k] = v end
	end
	pool.byId[e.id] = e
	if area then
		pool.byArea[area] = pool.byArea[area] or {}
		pool.byArea[area][e] = true
	end
	send(player, "a", packEntry(e))
	return e
end

local flyStorm = false -- v167: a Fly Storm is on (WeatherService -> YoinkService.SetFlyStorm)
function spawnOne(player, area, typ, storm)
	if not pools[player] then return end
	if storm and not flyStorm then return end -- v167: a storm bug only (re)spawns while the Fly Storm lasts
	if typ == "Bug" then
		local kind = "Fly"
		if rng:NextNumber() < area.settings.GoldenChance then
			kind = "GoldenFly"
		elseif not area.settings.Tutorial then
			kind = weightedPick(zoneBugLists[area.part:GetAttribute("Zone") or 1] or bugList).Name
		end
		local cf = spreadPointIn(area, 3, math.min(area.part.Size.Y - 1, 9), player)
		register(player, area, "Bug", kind, CFrame.new(cf.Position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
			if storm then { StormBug = true } else nil)
	elseif typ == "Item" then
		local cf = spreadPointIn(area, 3, math.min(area.part.Size.Y - 1, 7), player)
		local kind = weightedPick(itemList).Name
		register(player, area, "Item", kind, CFrame.new(cf.Position))
	else
		local cf = spreadPointIn(area, 1, 2, player)
		local ground = groundBelow(cf.Position)
		local pos = if ground then ground + Vector3.new(0, 0.95, 0) else cf.Position
		-- the tutorial pond only has Ducklings; everywhere else picks from the zone's list by Weight
		local zone = area.part:GetAttribute("Zone") or 1
		-- 2026-12-15: a climb ledge picks from its own odds (ClimbConfig.Odds: higher ledge = rarer)
		local kind = if area.climbTier then (Climb.PickCritter(zone, area.climbTier, area.climbTop, rng) or weightedPick(critterLists[zone]).Name)
			elseif area.settings.Tutorial or not critterLists[zone] then "Duckling" else weightedPick(critterLists[zone]).Name
		-- every wild critter is a tiny bit bigger or smaller; big in the field so they stand out (the pond keeps the size roll)
		register(player, area, "Critter", kind, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
			{ scale = rng:NextNumber(2.1, 2.4), ClimbTier = area.climbTier })
	end
end

-- decor / item / bloom at a fixed point (each player has their own)
local function spawnPoint(player, pt)
	if not pools[player] then return end
	if pt.typ == "Item" then
		register(player, nil, "Item", weightedPick(itemList).Name, CFrame.new(pt.pos), { point = pt.index, Zone = pt.zone })
	elseif pt.bloom then
		register(player, nil, "Decor", "Bloom", CFrame.new(pt.pos), { point = pt.index, Zone = pt.zone, Bloom = true })
	else
		register(player, nil, "Decor", weightedPick(decorList).Name, CFrame.new(pt.pos - Vector3.new(0, 1.2, 0)), { point = pt.index, Zone = pt.zone })
	end
end

local function removeAndRespawn(m)
	if not m.Parent then return end -- already gone (and already respawning)
	local player, area, typ, pt = m.owner, m.area, m:GetAttribute("Type"), points[m.point or 0]
	local storm = m:GetAttribute("StormBug") == true -- v167: Fly Storm extra
	local pool = pools[player]
	m:Destroy()
	if not pool then return end
	local function again(fn, ...)
		if pools[player] == pool then fn(player, ...) end -- not if they left (or rejoined with a new pool)
	end
	local S = Config.Spawning
	if pt then
		local r = if pt.bloom then S.BLOOM_RESPAWN elseif pt.typ == "Item" then S.ITEM_RESPAWN else S.DECOR_RESPAWN
		task.delay(rng:NextNumber(r[1], r[2]), again, spawnPoint, pt)
	elseif area then
		if storm and not flyStorm then return end -- v167: storm extras stop coming back when it ends
		local r = if typ == "Item" then S.ITEM_RESPAWN else { S.RESPAWN_MIN, S.RESPAWN_MAX }
		task.delay(rng:NextNumber(r[1], r[2]), again, spawnOne, area, typ, storm or nil)
	end
end

-- a player's whole pool: every spawn area's bugs / critters / items, then every fixed point
local function fillPool(player)
	if pools[player] then return end
	local pool = { byId = {}, byArea = {}, nextId = 0, ready = false, out = {} }
	pools[player] = pool
	local n = 0
	local function step()
		n += 1
		if n % 30 == 0 then task.wait() end -- ~1,070 things per player: spread over frames (no join hitch)
		return pools[player] == pool and player.Parent ~= nil
	end
	for _, area in areas do
		for _ = 1, area.settings.Bugs or 0 do spawnOne(player, area, "Bug"); if not step() then return end end
		for _ = 1, area.settings.Critters or 0 do spawnOne(player, area, "Critter"); if not step() then return end end
		for _ = 1, area.settings.Items or 0 do spawnOne(player, area, "Item"); if not step() then return end end
	end
	for _, pt in points do spawnPoint(player, pt); if not step() then return end end
	if flyStorm then YoinkService.AddStormBugs(player) end -- v167: joined during a Fly Storm
end

-- v167 Fly Storm (WeatherConfig.Events.FlyStorm): ExtraBugs x each area's bug count more bugs in this player's pool
function YoinkService.AddStormBugs(player)
	local pool = pools[player]
	if not pool then return end
	local extra = Weather.Events.FlyStorm.ExtraBugs or 1
	local n = 0
	for _, area in areas do
		for _ = 1, math.floor((area.settings.Bugs or 0) * extra) do
			if not flyStorm or pools[player] ~= pool then return end
			spawnOne(player, area, "Bug", true)
			n += 1
			if n % 25 == 0 then task.wait() end
		end
	end
end
-- WeatherService calls this when a Fly Storm starts (true) / ends (false): extras arrive / fly off (not ones mid-tug)
function YoinkService.SetFlyStorm(on: boolean)
	if flyStorm == on then return end
	flyStorm = on
	for player, pool in pools do
		if on then
			task.spawn(YoinkService.AddStormBugs, player)
		else
			local list = {}
			for _, e in pool.byId do
				if e.attrs.StormBug and not e.attrs.Busy then table.insert(list, e) end
			end
			task.spawn(function()
				for i, e in list do
					e:Destroy()
					if i % 40 == 0 then task.wait() end
				end
			end)
		end
	end
end
function YoinkService.FlyStormOn(): boolean return flyStorm end

---------------------------------------------------------------- tutorial progress
-- Tutorial = last finished step (see UIController OBJECTIVES). Phase 3 handles steps 1-3.
-- v163k (owner: "change the tutorial so that you catch a rare critter first, then catch bugs"): critter, fly, 5 bugs
local STEP_GOALS = { [0] = { "Critter", 1 }, [1] = { "Bug", 1 }, [2] = { "Bug", 5 } }
local function advanceTutorial(d, event)
	local goal = STEP_GOALS[d.Tutorial]
	if not goal or goal[1] ~= event then return end
	d.TutorialProgress += 1
	if d.TutorialProgress >= goal[2] then
		d.Tutorial += 1
		d.TutorialProgress = 0
	end
end

---------------------------------------------------------------- yoink checks
local lastYoink = {} -- [player] = os.clock()
local bugsSinceGolden = {} -- [player] = bugs since the last Golden Fly (pity)

-- session 36 (References/2026-12-09 First Minute Video: "give every new player a win in thirty seconds").
-- A brand-new frog is guaranteed luck in its first minute: x2 Luck for 90 s from the moment it joins, its very first
-- bug is a Golden Fly, its first critter is an Epic Koi with a mutation, and both rain coins on the screen.
-- data.FirstLuck remembers what was given (1 = golden bug, 2 = lucky critter), so it only ever happens once.
local FIRST_LUCK_SECONDS = 90
local FIRST_LUCK_CRITTER = "Koi"
local FIRST_LUCK_COINS = 250
local FIRST_LUCK_MIN_ONE_IN = 750 -- v163j: the first critter is at least "1 in 750"
local FIRST_BUGS, FIRST_BUGS_TONGUE = 5, 150 -- v163j: a new frog's first 5 bugs give at least 150 tongue
local function luckyRain(player, text)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	local ev = folder and folder:FindFirstChild("LuckyRain")
	if ev and player.Parent then ev:FireClient(player, text) end
end
-- v163h: a catch finished an island's Frogedex set (EconomyConfig.DexSetDone): coins rain + a notice. The +5% coins
-- and luck count from now on by themselves (EconomyConfig.DexSetMult). Also called by ShopService for jar critters.
function YoinkService.DexSetCheck(player, kind: string, wasNew: boolean)
	local c = Config.Critters[kind]
	if not (wasNew and c) then return end
	local d = DataService.Get(player)
	if not (d and Econ.DexSetDone(d, c.Zone)) then return end
	local n = Econ.DexSetsDone(d)
	local r = Econ.DexSetRewards and Econ.DexSetRewards[c.Zone] -- 2026-12-15: each island's own reward (claim it in the Frogedex)
	local pct = math.floor(((r and r.Boost) or Econ.DEX_SET_BONUS) * 100 + 0.5)
	task.delay(2.2, function()
		if not player.Parent then return end
		luckyRain(player, "ISLAND SET DONE! +" .. pct .. "% COINS & LUCK")
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		local nt = folder and folder:FindFirstChild("Notice")
		if nt then nt:FireClient(player, "🏆 You caught every critter on " .. (Config.ZONE_NAMES[c.Zone] or "this island") .. "! Island sets: " .. n .. " = +" .. math.floor(Econ.DexSetBonus(d) * 100 + 0.5) .. "% coins & luck forever. Claim your set reward in the Frogedex!") end
	end)
end
local tugs = {} -- [player] = session

-- v159 (owner: "make it so you cant catch critters while in the lolli gym"): the gym is the shop pad (ring) and the
-- lick pad beside it. Standing within GYM_R studs of either (and not far above) = in the gym.
local GYM_R = 18
local gymSpots
local function inGym(pos: Vector3): boolean
	if not gymSpots then
		gymSpots = {}
		local shops = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Shops")
		local gym = shops and shops:FindFirstChild("LollipopGym")
		for _, n in { "Pad", "LickPad" } do
			local x = gym and gym:FindFirstChild(n)
			if x then table.insert(gymSpots, if x:IsA("Model") then x:GetBoundingBox().Position else x.Position) end
		end
	end
	for _, c in gymSpots do
		if Vector3.new(pos.X - c.X, 0, pos.Z - c.Z).Magnitude <= GYM_R and math.abs(pos.Y - c.Y) < 16 then return true end
	end
	return false
end

local function characterRoot(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root and hum.Health > 0) then return nil end
	return root, hum
end

-- item buffs (not saved: they last seconds). [player] = { luck = clock, speed = clock, magnet = clock }
local buffs = {}
local lastAuto = {} -- [player] = os.clock() the last auto tug ended
local autoTugs = {} -- [player] = { target, done = os.clock() it's won } (Auto-Yoink)
local magnetPulls = {} -- [player] = { {target, from, start, glow} } up to 3 bugs flying to you (Magnet Moth)
local mp_last = {} -- [player] = os.clock() of the last magnet grab
local MAGNET_PULL = 0.8 -- seconds a bug takes to fly to you
local MAGNET_EVERY = 1.5 -- seconds between magnet grabs (session 32: was 0.35)
local MAGNET_RANGE = 20 -- v163e: studs past your tongue reach the Magnet Moth pulls from (was 45)
local function buffOf(player)
	buffs[player] = buffs[player] or {}
	return buffs[player]
end
local function active(player, key): boolean
	local b = buffs[player]
	return b ~= nil and (b[key] or 0) > os.clock()
end
-- walk speed = Hop Speed stat (Coach Cricket) x Speedy Fly; jump height = Jump Power stat
local function walkFor(player): number
	local d = DataService.Get(player)
	local base = if d then Econ.StatValue(d, "HopSpeed") else 32 -- 2026-12-15: 2x speed (was 16)
	return base * (if active(player, "speed") then Config.SPEEDY_FLY_MULT else 1)
end
local function jumpFor(player): number
	local d = DataService.Get(player)
	return if d then Econ.StatValue(d, "JumpPower") else 3.6 -- 2026-12-15: jump halved (was 7.2)
end
-- mutation luck: decor (Garden Gnome) x Lucky Clover
local function luckMult(player, d): number
	return (1 + Econ.DecorBonus(d, "Luck")) * Econ.TongueLuck(d.TongueLevel) * Econ.EvolutionLuck(d.Evolution) * (if active(player, "luck") then Config.LUCKY_CLOVER_MULT else 1)
		* Econ.TongueAmountLuck(d.Tongue) -- 2026-12-15: your tongue = luck (replaced the old Strength luck)
		* (if Econ.HasPass(d, "x2Luck") then 2 else 1) -- v163b: x2 Luck pass (ShopConfig.LUCK_PASS_MULT)
		* Econ.DexSetMult(d) -- v163h: +5% per finished Frogedex island set
		* Weather.LuckMult(weatherNow()) -- v167: Rain / Snow x1.5
end

-- Pity (EconomyConfig.Pity): after N catches without a Rare (or better), the next catch is upgraded to a
-- Rare from the same zone ("a rare one was hiding!"). Same for Epic and Legendary.
local rarityRank = {}
for i, r in Config.RARITY_ORDER do rarityRank[r] = i end
local function applyPity(d, kind, zone)
	d.Pity = d.Pity or {}
	local rank = rarityRank[Config.Critters[kind].Rarity] or 1
	local upgraded
	for _, r in { "Legendary", "Epic", "Rare" } do
		d.Pity[r] = (d.Pity[r] or 0) + 1
		if not upgraded and rank < rarityRank[r] and d.Pity[r] >= Econ.Pity[r] then
			local options = {}
			for name, c in Config.Critters do
				if c.Zone == zone and c.Rarity == r then table.insert(options, name) end
			end
			if #options > 0 then
				kind = options[rng:NextInteger(1, #options)]
				rank = rarityRank[r]
				upgraded = true
			end
		end
	end
	for _, r in { "Legendary", "Epic", "Rare" } do
		if rank >= rarityRank[r] then d.Pity[r] = 0 end
	end
	return kind, upgraded
end

local function rollCatch(kind, perfect, zone, luck, sizeBonus, forceMutation, minOneIn)
	local info = Config.Critters[kind]
	local mutation
	local totalLuck = (if perfect then Config.PERFECT_MUTATION_BOOST else 1) * (luck or 1)
	local w = weatherNow() -- v167: Rain / Snow make their own mutations x2 more likely on top
	for _, mu in Config.Mutations do
		if rng:NextNumber() < totalLuck * Weather.MutationMult(w, mu.Name) / mu.OneIn then mutation = mu; break end
	end
	-- first-minute luck: at least the most common mutation
	if forceMutation and not mutation then mutation = Config.Mutations[#Config.Mutations] end
	-- Mushroom Ring decor: Large / Huge are more likely
	local sizes = Config.Sizes
	if sizeBonus and sizeBonus > 0 then
		sizes = {}
		for _, s in Config.Sizes do
			table.insert(sizes, { Name = s.Name, Mult = s.Mult, Weight = if s.Mult > 1 then s.Weight * (1 + sizeBonus) else s.Weight })
		end
	end
	-- v167 Sandstorm: Huge-or-bigger sizes x2 as likely (WeatherConfig.Events.Sandstorm)
	if w == "Sandstorm" then
		local base = sizes
		sizes = {}
		for _, s in base do
			table.insert(sizes, { Name = s.Name, Mult = s.Mult, Weight = s.Weight * Weather.SizeWeightMult(w, s.Mult) })
		end
	end
	local size = weightedPick(sizes)
	-- coins/s in your pond: zone value x rarity x size x mutation (EconomyConfig)
	local rate = Econ.CritterRate(zone or 1, info.Rarity, size.Mult, if mutation then mutation.Mult else 1)
	-- the odds the cinematic shows: this critter in its zone x its size (if rarer than Normal) x its mutation
	local speciesOneIn = Config.CritterOneIn(kind)
	local sizeOneIn = (Config.Size(size.Name) or size).OneIn or 1
	local total = speciesOneIn * (if size.Mult > 1 then sizeOneIn else 1) * (if mutation then mutation.OneIn else 1)
	-- v163j (owner: "have them get a minimum 1 in 750 critter first roll"): if the odds are below minOneIn, the
	-- mutation goes up (most common first) until the whole catch is at least that rare
	if minOneIn and total < minOneIn then
		local base = speciesOneIn * (if size.Mult > 1 then sizeOneIn else 1)
		for i = #Config.Mutations, 1, -1 do
			local mu = Config.Mutations[i]
			if base * mu.OneIn >= minOneIn then mutation = mu; break end
		end
		rate = Econ.CritterRate(zone or 1, info.Rarity, size.Mult, if mutation then mutation.Mult else 1)
		total = base * (if mutation then mutation.OneIn else 1)
	end
	return {
		Type = "Critter",
		SpeciesOneIn = speciesOneIn,
		SizeOneIn = sizeOneIn,
		TotalOneIn = total,
		Luck = math.floor(totalLuck * 10 + 0.5) / 10,
		Id = HttpService:GenerateGUID(false),
		Name = kind,
		Emoji = info.Emoji,
		Rarity = info.Rarity,
		Mutation = mutation and mutation.Name or nil,
		MutationColor = mutation and mutation.Color or nil,
		OneIn = mutation and mutation.OneIn or nil,
		Size = size.Name,
		Rate = rate,
		Zone = zone or 1,
		Perfect = perfect or nil,
	}
end

local remotes -- set in Start

-- session 33: Daily Quests count catches (ShopService listens on ServerStorage.QuestProgress)
local function questProgress(player, kind, info)
	local ev = game:GetService("ServerStorage"):FindFirstChild("QuestProgress")
	if ev then ev:Fire(player, kind, info) end
end

local catchBug, useItem, catchDecor -- defined below (endTug wins any kind of thing)
local function endTug(player, won)
	local s = tugs[player]
	if not s then return end
	tugs[player] = nil
	local _, hum = characterRoot(player)
	if hum then hum.WalkSpeed = walkFor(player); hum.JumpPower = s.jump; hum.JumpHeight = s.jumpHeight end
	local m = s.target
	local catch
	if won and m.Parent and s.typ == "Bug" then
		local gain, caught = catchBug(player, m, false)
		local b = Config.Bugs[caught]
		catch = { Type = "Bug", Gain = gain, Kind = caught, Name = b.Display or caught, Rarity = b.Rarity, Emoji = b.Emoji,
			OneIn = b.OneIn }
	elseif won and m.Parent and s.typ == "Item" then
		local text, color = useItem(player, s.kind)
		local info = Config.Items[s.kind]
		catch = { Type = "Item", Kind = s.kind, Name = info.Display, Emoji = info.Emoji, Text = text, Color = color, Seconds = info.Seconds }
		removeAndRespawn(m)
	elseif won and m.Parent and s.typ == "Decor" then
		local _, _, info = catchDecor(player, s.kind, m:GetAttribute("Zone") or 1, s.luck)
		catch = info
		removeAndRespawn(m)
	elseif won and m.Parent then
		local zone = m:GetAttribute("Zone") or 1
		local full, lucky = false, false
		local usedLucky
		local firstLuck = false
		local newKind -- v163h: first time this critter was caught (Frogedex island sets)
		local invOver = false -- 2026-12-15: more than INVENTORY_SLOTS critters in the Inventory after this catch
		DataService.Update(player, function(d)
			-- 2026-12-15: no belly; catches go to the Inventory. Past INVENTORY_SLOTS they still land (a reminder pops),
			-- only the save-safety cap INVENTORY_HARD_CAP refuses them
			if #(d.Inventory or {}) >= Econ.INVENTORY_HARD_CAP then full = true; return end
			local kind
			kind, lucky = applyPity(d, s.kind, zone)
			-- first-minute luck: a new frog's first critter is an Epic Koi with a mutation
			if d.Tutorial == 0 and math.floor((d.FirstLuck or 0) / 2) % 2 == 0 and Config.Critters[FIRST_LUCK_CRITTER] then
				kind = FIRST_LUCK_CRITTER
				lucky = true
				firstLuck = true
				d.FirstLuck = (d.FirstLuck or 0) + 2
				d.Coins += FIRST_LUCK_COINS
			end
			-- a Lucky Yoink (Robux shop): at least Rare, and mutations x3 as likely
			local luck = luckMult(player, d)
			if (d.Items.LuckyYoinks or 0) > 0 and player:GetAttribute("LuckyArmed") == true then
				d.Items.LuckyYoinks -= 1
				usedLucky = d.Items.LuckyYoinks
				player:SetAttribute("LuckyArmed", false) -- one use; arm the next one yourself
				luck *= Shop.LUCKY_MUTATION_LUCK
				if rarityRank[Config.Critters[kind].Rarity] < rarityRank.Rare then
					local options = {}
					for name, c in Config.Critters do
						if c.Zone == zone and c.Rarity == "Rare" then table.insert(options, name) end
					end
					if #options > 0 then kind = options[rng:NextInteger(1, #options)] end
				end
			end
			catch = rollCatch(kind, s.perfect, zone, luck, Econ.DecorBonus(d, "Size") + Econ.LuckSizeBonus(luck), firstLuck,
				if firstLuck then FIRST_LUCK_MIN_ONE_IN else nil)
			-- 2026-12-15: caught up a climb ledge = +10% coins/s per ledge (ClimbConfig.CoinMult)
			local ledge = m:GetAttribute("ClimbTier")
			if ledge and catch.Rate then
				catch.Rate = math.floor(catch.Rate * Climb.CoinMult(ledge) * 10 + 0.5) / 10
				catch.ClimbTier = ledge
			end
			catch.Kind = kind
			catch.Lucky = lucky or nil
			d.Inventory = d.Inventory or {}
			table.insert(d.Inventory, catch)
			invOver = #d.Inventory > Econ.INVENTORY_SLOTS
			if not d.Frogedex[kind] then newKind = kind end
			d.Frogedex[kind] = true
			-- Luckiest Catch leaderboard: the rarest thing you ever caught
			if (catch.TotalOneIn or 0) > (d.BestCatchOneIn or 0) then
				d.BestCatchOneIn = math.floor(catch.TotalOneIn)
				d.BestCatchName = (if catch.Mutation then catch.Mutation .. " " else "") .. (catch.Size or "") .. " " .. kind
			end
			advanceTutorial(d, "Critter")
		end)
		if full then catch = { Full = true } end
		if catch and not full then questProgress(player, "Critter", catch) end
		if usedLucky and catch then
			task.delay(1.5, function()
				if player.Parent then remotes.Notice:FireClient(player, "🍀 Lucky Yoink used! (" .. usedLucky .. " left)") end
			end)
		end
		if firstLuck and catch and not full then
			task.delay(1.2, luckyRain, player, "LUCKY! +" .. FIRST_LUCK_COINS .. " COINS")
		end
		if newKind and catch and not full then YoinkService.DexSetCheck(player, newKind, true) end
		if invOver and not full then
			task.delay(1.6, function()
				if player.Parent then remotes.Notice:FireClient(player, "📦 Inventory full! Place or sell some") end
			end)
		end
		if lucky and catch then
			task.delay(1.5, function()
				if player.Parent then remotes.Notice:FireClient(player, "LUCKY! A " .. catch.Rarity .. " " .. catch.Name .. " was hiding in there!") end
			end)
		end
		removeAndRespawn(m)
	elseif m.Parent then
		m:SetAttribute("Busy", nil) -- it got away; someone else can try
	end
	remotes.TugEnd:FireClient(player, won, catch)
	-- 2026-12-15 global rare-catch banner: a critter at 1 in 7.5M+ (catch.TotalOneIn, the reveal's final odds) is
	-- announced to every server (RareCatchService checks the threshold, YoinkConfig.GLOBAL_ANNOUNCE_ONE_IN)
	if won and type(catch) == "table" and catch.Type == "Critter" and not catch.Full then
		local ok, RareCatch = pcall(require, script.Parent:FindFirstChild("RareCatchService"))
		if ok and RareCatch then task.spawn(RareCatch.Announce, player, catch) end
	end
end

---------------------------------------------------------------- bugs, items, decor (won tugs)
local function notice(player, text)
	if remotes:FindFirstChild("Notice") then remotes.Notice:FireClient(player, text) end
end

-- a bug: +tongue. auto = the Magnet Moth / Auto-Yoink won it (the client draws the tongue from YoinkFx)
function catchBug(player, target, auto)
	target:SetAttribute("Busy", true)
	local kind = target:GetAttribute("Kind")
	-- pity: after FIRST_GOLDEN_FLY_BY bugs without a Golden Fly, the next fly counts as golden
	local since = (bugsSinceGolden[player] or 0) + 1
	if kind ~= "GoldenFly" and since >= Econ.FIRST_GOLDEN_FLY_BY then kind = "GoldenFly" end
	-- first-minute luck: a brand-new frog's very first bug is a Golden Fly
	local dFirst = DataService.Get(player)
	local firstLuck = dFirst ~= nil and dFirst.Tutorial == 1 and (dFirst.FirstLuck or 0) % 2 == 0 -- v163k: step 1 is the fly now
	if firstLuck then kind = "GoldenFly" end
	bugsSinceGolden[player] = if kind == "GoldenFly" then 0 else since
	local gain = Config.Bugs[kind].Gain * Econ.BugGain(target:GetAttribute("Zone") or 1)
	local d0 = DataService.Get(player)
	if d0 then
		gain *= Econ.TongueMult(d0.Evolution) -- Bullfrog x1.5 ...
		if Econ.HasPass(d0, "x2Tongue") then gain *= 2 end
		if (workspace:GetAttribute("SwarmUntil") or 0) > workspace:GetServerTimeNow() then gain *= Shop.SWARM_MULT end -- Fly Swarm
		gain *= Weather.TongueMult(weatherNow()) -- v167 Fly Storm x2 (x the Fly Swarm when both: x4)
		if player:GetAttribute("FriendBoost") then gain *= 1.5 end -- a Roblox friend is in this server (session 36)
		gain = math.floor(gain + 0.5)
	end
	DataService.Update(player, function(d)
		-- v163j (owner: "gareentee 150 of that in the first 5 fly captures"): a new frog's first 5 bugs give at
		-- least 150 tongue together, so the 200 Garden gate is close by the end of the tutorial
		if d.Tutorial >= 1 and d.Tutorial <= 2 and (d.FirstBugs or 0) < FIRST_BUGS then -- v163k: the bug steps are 1-2 now
			d.FirstBugs = (d.FirstBugs or 0) + 1
			local left = FIRST_BUGS - d.FirstBugs + 1 -- this bug and the ones still to come
			local need = math.max(0, FIRST_BUGS_TONGUE - (d.FirstBugsTongue or 0))
			gain = math.max(gain, math.ceil(need / left))
			d.FirstBugsTongue = (d.FirstBugsTongue or 0) + gain
		end
		d.Tongue += gain
		if firstLuck then
			d.FirstLuck = (d.FirstLuck or 0) + 1
			d.Coins += FIRST_LUCK_COINS
		end
		advanceTutorial(d, "Bug")
	end)
	if firstLuck then
		task.delay(0.8, luckyRain, player, "GOLDEN FLY! +" .. FIRST_LUCK_COINS .. " COINS")
	end
	if auto then remotes.YoinkFx:FireAllClients(player, target:GetPivot().Position, gain) end
	questProgress(player, "Bug")
	task.delay(Config.TONGUE_OUT, removeAndRespawn, target) -- let the tongue reach it first
	return gain, kind
end

local function extend(player, key, seconds)
	local b = buffOf(player)
	b[key] = math.max(b[key] or 0, os.clock()) + seconds
	-- for the HUD: server time when it runs out (LuckUntil, SpeedUntil, MagnetUntil)
	player:SetAttribute(string.upper(key:sub(1, 1)) .. key:sub(2) .. "Until", workspace:GetServerTimeNow() + (b[key] - os.clock()))
end

function useItem(player, kind)
	local info = Config.Items[kind]
	if kind == "LuckyClover" then
		extend(player, "luck", info.Seconds)
		notice(player, "🍀 Lucky Clover! Mutations are x2 as likely for 2 minutes")
	elseif kind == "SpeedyFly" then
		extend(player, "speed", info.Seconds)
		local _, hum = characterRoot(player)
		if hum and not tugs[player] then hum.WalkSpeed = walkFor(player) end
		notice(player, "⚡ Speedy Fly! Super speed for 1 minute")
	elseif kind == "MagnetMoth" then
		extend(player, "magnet", info.Seconds)
		notice(player, "🧲 Magnet Moth! It tugs bugs in for you for 45 seconds")
	elseif kind == "StickyHoney" then
		DataService.Update(player, function(d) d.Items.StickyHoney = (d.Items.StickyHoney or 0) + 1 end)
		notice(player, "🍯 Sticky Honey! Your next catch wins itself, no pulling")
	elseif kind == "CoinBag" then
		local data = DataService.Get(player)
		local coins = math.max(Config.COIN_BAG_MIN, math.floor(Econ.Income(data) * info.Seconds))
		DataService.Update(player, function(d) d.Coins += coins end)
		return "💰 +" .. Econ.Short(coins) .. " coins", info.Color
	end
	return info.Emoji .. " " .. info.Display .. "!", info.Color
end

local RARITY_COLOR = Config.RARITY_COLORS
local MUT_RANK = Config.MutationRank
local PondService -- required on first use (it doesn't need us, so no loop)

-- returns text, color (for the shop's "You got" list) and the reveal table for the cinematic
function catchDecor(player, kind, zone, luckOverride)
	local name = if kind == "Bloom" then weightedPick(bloomList).Name else kind
	local info = Config.Decor[name]
	if not info then return "?", Color3.new(1, 1, 1), nil end
	local outcome, value, mutation = "new", 0, nil
	local mutInfo
	DataService.Update(player, function(d)
		local luck = luckOverride or luckMult(player, d)
		for _, mu in Config.Mutations do
			if rng:NextNumber() < luck / mu.OneIn then mutation = mu.Name; mutInfo = mu; break end
		end
		d.Frogedex[name] = true
		local have
		for i, o in d.Pond.Decor do if o.Name == name then have = i end end
		-- already own one that's as good: sell the new one
		if have and (MUT_RANK[d.Pond.Decor[have].Mutation or ""] or 0) >= (MUT_RANK[mutation or ""] or 0) then
			outcome = "dupe"
			value = math.floor((Econ.Pond.DECOR_SELL[info.Rarity] or 40) * (Econ.Zones[zone] or Econ.Zones[1]).CritterRate)
			d.Coins += value
			return
		end
		local entry = { Id = HttpService:GenerateGUID(false), Name = name, Rarity = info.Rarity, Mutation = mutation }
		if have then d.Pond.Decor[have] = entry; outcome = "upgrade" else table.insert(d.Pond.Decor, entry) end
		local placed = false
		for _, a in Econ.ActiveDecor(d) do if a.Id == entry.Id then placed = true end end
		if not placed then outcome = "stored" end
	end)
	local full = (if mutation then mutation .. " " else "") .. info.Display
	local speciesOneIn = Config.DecorOneIn(name)
	local reveal = {
		Type = "Decor", Kind = name, Name = info.Display, Emoji = info.Emoji, Rarity = info.Rarity,
		Mutation = mutation, MutationColor = mutInfo and mutInfo.Color or nil, OneIn = mutInfo and mutInfo.OneIn or nil,
		SpeciesOneIn = speciesOneIn, TotalOneIn = speciesOneIn * (if mutInfo then mutInfo.OneIn else 1),
		Buff = info.Buff, BuffText = Config.DecorBuffText(name, mutation), Outcome = outcome, Value = value,
		Luck = math.floor((luckOverride or 1) * 10 + 0.5) / 10,
	}
	if outcome == "dupe" then
		notice(player, info.Emoji .. " You already have a " .. info.Display .. ": sold for " .. Econ.Short(value) .. " coins")
		return "+" .. Econ.Short(value) .. " coins", Color3.fromRGB(255, 222, 60), reveal
	elseif outcome == "stored" then
		notice(player, info.Emoji .. " " .. full .. " saved! Your pond's decor spots are full (a bigger pond has more)")
	end
	PondService = PondService or require(script.Parent:WaitForChild("PondService"))
	if PondService.Refresh then task.spawn(PondService.Refresh, player) end
	return info.Emoji .. " " .. full .. "!", RARITY_COLOR[info.Rarity] or Color3.new(1, 1, 1), reveal
end

---------------------------------------------------------------- for ShopService (Robux items)
function YoinkService.Extend(player, key: string, seconds: number)
	extend(player, key, seconds)
end
-- Ladybug Lucy's wagon (EconomyConfig.Wagon entry)
-- Studio only: ServerStorage.DevBuff:Fire(player, "magnet", 30) turns a buff on for testing (no coins spent)
if RunService:IsStudio() then
	local dev = game:GetService("ServerStorage"):FindFirstChild("DevBuff") or Instance.new("BindableEvent")
	dev.Name = "DevBuff"
	dev.Parent = game:GetService("ServerStorage")
	dev.Event:Connect(function(player, key, seconds) extend(player, key, seconds or 30) end)
end
function YoinkService.WagonBuff(player, item)
	if item.Buff then
		extend(player, item.Buff, item.Seconds)
		if item.Buff == "speed" then
			local _, hum = characterRoot(player)
			if hum and not tugs[player] then hum.WalkSpeed = walkFor(player) end
		end
	elseif item.Honey then
		DataService.Update(player, function(d) d.Items.StickyHoney = (d.Items.StickyHoney or 0) + item.Honey end)
	end
end
function YoinkService.GiveDecor(player, name: string, zone: number?)
	return catchDecor(player, name, zone or 1)
end
-- a rolled critter (not given yet). forceMutation = "Rainbow" for the Rainbow Jar
function YoinkService.MakeCritter(player, kind: string, zone: number, forceMutation: string?)
	local d = DataService.Get(player)
	local lm = if d then luckMult(player, d) else 1
	local c = rollCatch(kind, false, zone, lm, if d then Econ.DecorBonus(d, "Size") + Econ.LuckSizeBonus(lm) else 0)
	if forceMutation then
		for _, mu in Config.Mutations do
			if mu.Name == forceMutation then
				local sizeMult = 1
				for _, s in Config.Sizes do if s.Name == c.Size then sizeMult = s.Mult end end
				c.Mutation, c.MutationColor, c.OneIn = mu.Name, mu.Color, mu.OneIn
				c.Rate = Econ.CritterRate(zone, c.Rarity, sizeMult, mu.Mult)
			end
		end
	end
	return c
end

local function onYoink(player, target, stamp)
	-- basic shape checks
	target = resolveTarget(player, target) -- 2026-12-15: an Id from YOUR pool only
	if not target then
		return { ok = false, reason = "gone" }
	end
	if tugs[player] then return { ok = false, reason = "busy" } end
	local now = os.clock()
	local data = DataService.Get(player)
	local cooldown = if data then Econ.StatValue(data, "TongueSpeed") else Config.COOLDOWN
	if now - (lastYoink[player] or 0) < cooldown * 0.8 then return { ok = false, reason = "cooldown" } end
	local root, hum = characterRoot(player)
	if not (data and root) then return { ok = false, reason = "dead" } end
	local pos = target:GetPivot().Position
	local reach = Econ.ReachOf(data) + Config.REACH_LAG_MARGIN
	if (pos - root.Position).Magnitude > reach then return { ok = false, reason = "far" } end
	if not Econ.ZoneOpen(data, target:GetAttribute("Zone") or 1) then return { ok = false, reason = "locked" } end -- v163e
	if target:GetAttribute("Busy") then return { ok = false, reason = "taken" } end
	-- 2026-12-15 (owner: "you can catch critters on a higher ledge from below the ledge. Don't let people do that"):
	-- only from the same climb ledge (where you stand now, by a ray down), and only with a clear line of sight
	local standTier, standHill = Climb.StandLedge(root.Position)
	if not Climb.LedgeOK(standTier, standHill, target:GetAttribute("ClimbTier"), target:GetAttribute("ClimbHill")) then
		return { ok = false, reason = "ledge" }
	end
	if not Climb.ClearShot(Climb.EyeOf(root), pos + Vector3.new(0, 0.5, 0)) then return { ok = false, reason = "sight" } end
	if target:GetAttribute("Type") == "Critter" and inGym(root.Position) then return { ok = false, reason = "gym" } end
	lastYoink[player] = now
	remotes.YoinkFx:FireAllClients(player, pos)

	local typ = target:GetAttribute("Type")
	local kind = target:GetAttribute("Kind")
	local zone = target:GetAttribute("Zone") or 1

	-- critters and decor: Perfect Yoink if the client's click time lands in the ring's green window
	local perfect = false
	if (typ == "Critter" or typ == "Decor") and type(stamp) == "number" then
		local serverNow = workspace:GetServerTimeNow()
		local slack = 0.25 + player:GetNetworkPing() * 2
		if stamp <= serverNow + 0.05 and serverNow - stamp <= slack then
			local phase = Config.RingPhase(stamp)
			perfect = phase >= Config.RING_PERFECT_FROM and phase <= Config.RING_PERFECT_TO
		end
	end
	target:SetAttribute("Busy", true)
	-- what it is: how long the fight is, its rarity tier and its "1 in N" (shown when you grab it)
	local seconds, rarity, oneIn, emoji, name
	if typ == "Bug" then
		local b = Config.Bugs[kind]
		seconds, rarity, oneIn, emoji, name = b.Tug, b.Rarity, b.OneIn, b.Emoji, b.Display or kind
	elseif typ == "Item" then
		local it = Config.Items[kind]
		seconds, emoji, name = Config.ITEM_TUG, it.Emoji, it.Display
	elseif typ == "Decor" then
		local dd = Config.Decor[kind]
		if dd then
			seconds, rarity, oneIn, emoji, name = Config.TugByRarity[dd.Rarity], dd.Rarity, Config.DecorOneIn(kind), dd.Emoji, dd.Display
		else -- a Bloom: a mystery decor
			seconds, rarity, emoji, name = Config.TugByRarity.Rare, "Rare", "🌸", "Giant Bloom"
		end
	else
		local c = Config.Critters[kind]
		seconds, rarity, oneIn, emoji, name = Config.TugByRarity[c.Rarity], c.Rarity, Config.CritterOneIn(kind), c.Emoji, kind
	end
	-- 2026-12-15 (owner: tap rapidly, harder per rarity): critters and decor fight by their rarity's curve, bugs and
	-- power-ups by the easy curve over their own seconds (EconomyConfig.TugCurves / TugRule)
	local curve = if typ == "Bug" or typ == "Item" then Econ.TugCurve(nil, seconds or 4) else Econ.TugCurve(rarity)
	local tapPower, drain = Econ.TugRule(curve, Config.TUG_START, data.TongueLevel)
	seconds = Econ.TugSeconds(curve.Seconds, data.TongueLevel) -- the win time at the curve's Rate
	local start = if perfect then Config.TUG_START_PERFECT else Config.TUG_START
	-- Sticky Honey (item, session 32): the next big catch wins ITSELF, no pulling (bugs don't use it up)
	local honey = false
	if typ ~= "Bug" and ((data.Items and data.Items.StickyHoney) or 0) > 0 then
		DataService.Update(player, function(d) d.Items.StickyHoney -= 1 end)
		start = math.max(start, Config.HONEY_START)
		honey = true
		local left = (DataService.Get(player).Items.StickyHoney or 0)
		notice(player, "🍯 Sticky Honey: auto-win!" .. (if left > 0 then " (" .. left .. " left)" else ""))
	end
	local luck = luckMult(player, data) * (if perfect then Config.PERFECT_MUTATION_BOOST else 1)
	if typ == "Critter" and ((data.Items and data.Items.LuckyYoinks) or 0) > 0 and player:GetAttribute("LuckyArmed") == true then luck *= Shop.LUCKY_MUTATION_LUCK end
	local session = {
		typ = typ,
		tap = tapPower,
		drain = drain,
		timeout = curve.Seconds * 3 + 5,
		luck = luck,
		target = target,
		kind = kind,
		perfect = perfect,
		progress = start,
		honey = honey,
		started = now,
		taps = {},
		walk = hum.WalkSpeed,
		jump = hum.JumpPower,
		jumpHeight = hum.JumpHeight,
	}
	tugs[player] = session
	hum.WalkSpeed = 0 -- planted while tugging
	hum.JumpPower = 0
	hum.JumpHeight = 0
	return {
		ok = true, kind = "Tug", typ = typ, perfect = perfect, progress = start, seconds = seconds,
		emoji = emoji, name = name, rarity = rarity, oneIn = oneIn, luck = math.floor(luck * 10 + 0.5) / 10,
		tap = tapPower, drain = drain, rate = curve.Rate, honey = honey or nil, -- the client predicts the bar between updates
	}
end

local function onTap(player)
	local s = tugs[player]
	if not s then return end
	local now = os.clock()
	-- keep only the last second of taps; ignore anything faster than the cap
	local recent = {}
	for _, t in s.taps do if now - t < 1 then table.insert(recent, t) end end
	if #recent >= Config.TUG_MAX_TAPS_PER_SECOND then s.taps = recent; return end
	table.insert(recent, now)
	s.taps = recent
	s.progress += s.tap
end

function YoinkService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder

	remotes.Yoink.OnServerInvoke = onYoink
	remotes.TugTap.OnServerEvent:Connect(onTap)

	-- v161b: Lucky Yoinks are used when YOU choose (LuckyYoinkClient button): UseLucky(true) arms one for your next
	-- critter catch (player attribute LuckyArmed), UseLucky(false) puts it back. Not saved: rejoining = not armed.
	local useLucky = remotes:FindFirstChild("UseLucky") or Instance.new("RemoteEvent")
	useLucky.Name = "UseLucky"
	useLucky.Parent = remotes
	useLucky.OnServerEvent:Connect(function(plr, on)
		local d = DataService.Get(plr)
		local have = (d and d.Items and d.Items.LuckyYoinks) or 0
		plr:SetAttribute("LuckyArmed", on == true and have > 0)
	end)

	-- session 35: BELLY FLOP (Bullfrog). The client slams you down; on landing it fires BellyFlop and the server
	-- shakes up to 4 bugs within 16 studs loose: they fly to you like the Magnet Moth's (catchBug, auto). 5 s cooldown.
	local flopRemote = remotes:FindFirstChild("BellyFlop") or Instance.new("RemoteEvent")
	flopRemote.Name = "BellyFlop"
	flopRemote.Parent = remotes
	local lastFlop = {}
	flopRemote.OnServerEvent:Connect(function(plr)
		local now = os.clock()
		if now - (lastFlop[plr] or 0) < 5 then return end
		local d = DataService.Get(plr)
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not (d and root and Econ.HasAbility(d, "Belly Flop")) then return end
		lastFlop[plr] = now
		local near = {}
		local st, sh = Climb.StandLedge(root.Position) -- 2026-12-15: only bugs on your own ledge
		for _, m in myEntries(plr) do
			if m:GetAttribute("Type") == "Bug" and not m:GetAttribute("Busy")
				and Climb.LedgeOK(st, sh, m:GetAttribute("ClimbTier"), m:GetAttribute("ClimbHill")) then
				local dist = (m:GetPivot().Position - root.Position).Magnitude
				if dist <= 16 then table.insert(near, { m = m, d = dist }) end
			end
		end
		table.sort(near, function(a, b) return a.d < b.d end)
		local got = 0
		for i = 1, math.min(4, #near) do
			catchBug(plr, near[i].m, true)
			got += 1
		end
		if got > 0 then notice(plr, "💥 BELLY FLOP! Shook " .. got .. " bug" .. (if got > 1 then "s" else "") .. " loose!") end
	end)
	Players.PlayerRemoving:Connect(function(plr) lastFlop[plr] = nil end)

	-- session 36: first-minute luck (see FIRST_LUCK_SECONDS) and the friend bonus
	local rain = remotes:FindFirstChild("LuckyRain") or Instance.new("RemoteEvent")
	rain.Name = "LuckyRain"
	rain.Parent = remotes
	local function welcomeLuck(plr)
		local d = DataService.WaitFor(plr)
		if d and d.Tutorial == 0 and plr.Parent then
			extend(plr, "luck", FIRST_LUCK_SECONDS)
			task.delay(4, function() notice(plr, "🍀 Welcome! x2 LUCK for your first 90 seconds") end)
		end
	end
	-- FRIENDS ("Roblox counts the days friends come back together"): when a Roblox friend is in your server,
	-- you both get x1.5 tongue from bugs and x1.5 pond coins (PondService), shown as a FRIEND x1.5 pill (BuffHud)
	local friendCache = {}
	local function areFriends(a, b)
		local k = math.min(a.UserId, b.UserId) .. "_" .. math.max(a.UserId, b.UserId)
		if friendCache[k] == nil then
			local ok, yes = pcall(a.IsFriendsWith, a, b.UserId)
			if not ok then return false end
			friendCache[k] = yes
		end
		return friendCache[k]
	end
	local function refreshFriends()
		local all = Players:GetPlayers()
		for _, p in all do
			local pal
			for _, q in all do
				if q ~= p and q.Parent and areFriends(p, q) then pal = q break end
			end
			local was = p:GetAttribute("FriendBoost")
			p:SetAttribute("FriendBoost", if pal then true else nil)
			if pal and not was then notice(p, "🤝 " .. pal.DisplayName .. " is here! x1.5 coins and tongue for you both") end
		end
	end
	Players.PlayerAdded:Connect(function(p)
		task.spawn(welcomeLuck, p)
		task.spawn(refreshFriends)
	end)
	Players.PlayerRemoving:Connect(function() task.defer(refreshFriends) end)
	for _, p in Players:GetPlayers() do task.spawn(welcomeLuck, p) end
	task.spawn(refreshFriends)
	Players.PlayerRemoving:Connect(function(plr)
		local s = tugs[plr]
		tugs[plr] = nil
		if s and s.target.Parent then s.target:SetAttribute("Busy", nil) end
		lastYoink[plr] = nil
		bugsSinceGolden[plr] = nil
		buffs[plr] = nil
		lastAuto[plr] = nil
		local at = autoTugs[plr]
		autoTugs[plr] = nil
		if at and at.target.Parent then at.target:SetAttribute("Busy", nil) end
	end)

	-- walk speed + jump from Coach Cricket stats and Speedy Fly (re-applied after respawns and upgrades),
	-- and the Magnet Moth grabbing the nearest bug in reach
	task.spawn(function()
		while true do
			task.wait(Config.MAGNET_INTERVAL)
			for plr in buffs do
				if not plr.Parent then buffs[plr] = nil end
			end
			for _, plr in Players:GetPlayers() do
				local root, hum = characterRoot(plr)
				if hum and not tugs[plr] and hum.WalkSpeed > 0 and math.abs(hum.WalkSpeed - walkFor(plr)) > 0.01 then
					hum.WalkSpeed = walkFor(plr)
				end
				local jh = jumpFor(plr)
				if hum and not tugs[plr] and hum.JumpHeight > 0 and math.abs(hum.JumpHeight - jh) > 0.01 then
					hum.JumpHeight = jh
					hum.JumpPower = math.sqrt(2 * workspace.Gravity * jh)
				end
				-- Magnet Moth / Auto-Yoink pass: an "auto tug" on the nearest bug. Nothing is instant: it
				-- takes the bug's full tug time, and fails if you walk out of reach.
				local pdata = DataService.Get(plr)
				-- session 30c: the Magnet Moth pulls up to 3 bugs AT ONCE from far away; each glows purple and
				-- flies to you over 0.8 s, then it's yours. Runs alongside your own yoinking.
				if active(plr, "magnet") and root and pdata then
					local pulls = magnetPulls[plr] or {}
					magnetPulls[plr] = pulls
					for i = #pulls, 1, -1 do
						local mp = pulls[i]
						if not mp.target.Parent then
							table.remove(pulls, i)
						else
							local k = math.clamp((os.clock() - mp.start) / MAGNET_PULL, 0, 1)
							local goal = root.Position + Vector3.new(0, 2, 0)
							mp.target:PivotTo(CFrame.new(mp.from:Lerp(goal, k * k)) * mp.target:GetPivot().Rotation)
							if k >= 1 then
								table.remove(pulls, i)
								if mp.glow then mp.glow:Destroy() end
								catchBug(plr, mp.target, true)
							end
						end
					end
					if #pulls < 3 and os.clock() - (mp_last[plr] or 0) >= MAGNET_EVERY then
						-- v163e (owner: "give magnet moth a range and dont let it take from area you havent unlocked"):
						-- reach + MAGNET_RANGE (was + 45, enough to empty the next island from its bridge), open islands only
						local reach = Econ.ReachOf(pdata) + MAGNET_RANGE
						local best, bd
						local st, sh = Climb.StandLedge(root.Position) -- 2026-12-15: same ledge + line of sight only
						local eye = Climb.EyeOf(root)
						for _, m in myEntries(plr) do
							if m:GetAttribute("Type") == "Bug" and not m:GetAttribute("Busy") and Econ.ZoneOpen(pdata, m:GetAttribute("Zone") or 1) then
								local dist = (m:GetPivot().Position - root.Position).Magnitude
								if dist <= reach and (not bd or dist < bd)
									and Climb.LedgeOK(st, sh, m:GetAttribute("ClimbTier"), m:GetAttribute("ClimbHill"))
									and Climb.ClearShot(eye, m:GetPivot().Position + Vector3.new(0, 0.5, 0)) then best, bd = m, dist end
							end
						end
						if best then
							mp_last[plr] = os.clock()
							best:SetAttribute("Busy", true)
							local glow = nil -- 2026-12-15: the client draws the purple glow and the glide (YoinkSpawnsClient "p")
							send(plr, "p", best.id, MAGNET_PULL)
							table.insert(pulls, { target = best, from = best:GetPivot().Position, start = os.clock(), glow = glow })
						end
					end
				elseif magnetPulls[plr] then
					for _, mp in magnetPulls[plr] do
						if mp.target.Parent then mp.target:SetAttribute("Busy", nil) end
						if mp.glow then mp.glow:Destroy() end
					end
					magnetPulls[plr] = nil
				end
				local at = autoTugs[plr]
				if at then
					if not at.target.Parent then
						autoTugs[plr] = nil
					elseif os.clock() < at.done then
						-- session 30b: you can SEE the magnet work: the bug glides to you while it's tugged
						if root and at.from then
							local k = math.clamp((os.clock() - at.start) / (at.done - at.start), 0, 1)
							local goal = root.Position + Vector3.new(0, 2, 0)
							at.target:PivotTo(CFrame.new(at.from:Lerp(goal, k * 0.85)) * at.target:GetPivot().Rotation)
						end
					else
						autoTugs[plr] = nil
						lastAuto[plr] = os.clock()
						local inReach = root and pdata
							and (at.target:GetPivot().Position - root.Position).Magnitude <= Econ.ReachOf(pdata) + Config.REACH_LAG_MARGIN
						if inReach or at.magnet then catchBug(plr, at.target, true) else at.target:SetAttribute("Busy", nil) end
					end
					continue
				end
				local auto = pdata ~= nil and Econ.HasPass(pdata, "AutoYoink")
				if not buffs[plr] and not auto then continue end
				if root and pdata and auto and not active(plr, "magnet") and not tugs[plr]
					and os.clock() - (lastAuto[plr] or 0) >= 0.5 then
					local magnet = false
					-- the moth reaches much farther than your tongue
					local reach = Econ.ReachOf(pdata) + (if magnet then 25 else 0)
					local best, bd
					local st, sh = Climb.StandLedge(root.Position) -- 2026-12-15: same ledge + line of sight only
					local eye = Climb.EyeOf(root)
					for _, m in myEntries(plr) do
						if m:GetAttribute("Type") == "Bug" and not m:GetAttribute("Busy") and Econ.ZoneOpen(pdata, m:GetAttribute("Zone") or 1) then -- v163e
							local dist = (m:GetPivot().Position - root.Position).Magnitude
							if dist <= reach and (not bd or dist < bd)
								and Climb.LedgeOK(st, sh, m:GetAttribute("ClimbTier"), m:GetAttribute("ClimbHill"))
								and Climb.ClearShot(eye, m:GetPivot().Position + Vector3.new(0, 0.5, 0)) then best, bd = m, dist end
						end
					end
					if best then
						best:SetAttribute("Busy", true)
						local b = Config.Bugs[best:GetAttribute("Kind")] or Config.Bugs.Fly
						local secs = Econ.TugSeconds(b.Tug, pdata.TongueLevel)
						if magnet then secs = math.min(secs * 0.35, 1.2) end -- the moth is quick: about one bug a second
						autoTugs[plr] = { target = best, done = os.clock() + secs, start = os.clock(),
							from = if magnet then best:GetPivot().Position else nil, magnet = magnet }
						remotes.YoinkFx:FireAllClients(plr, best:GetPivot().Position) -- a tongue flick so you see it working
					end
				end
				if buffs[plr] and not (active(plr, "speed") or active(plr, "magnet") or active(plr, "luck")) then buffs[plr] = nil end
			end
		end
	end)

	-- tug loop: critters pull back; send progress ~10x a second
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		for plr, s in tugs do
			if s.honey then s.progress += dt * Config.HONEY_FILL else s.progress -= s.drain * dt end
			if s.progress >= 1 then
				endTug(plr, true)
			elseif s.progress <= 0 or os.clock() - s.started > s.timeout or not s.target.Parent or not characterRoot(plr) then
				endTug(plr, false)
			end
		end
		if acc >= 0.1 then
			acc = 0
			for plr, s in tugs do remotes.TugUpdate:FireClient(plr, math.clamp(s.progress, 0, 1)) end
		end
	end)

	-- spawn areas from the map
	for _, d in workspace:WaitForChild("Map"):GetDescendants() do
		if d:IsA("BasePart") and d.Name:match("^SpawnArea_") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			local settings = if d:GetAttribute("Tutorial") then Config.Spawning.Tutorial else Config.Spawning.Default
			local area = { part = d, settings = settings }
			table.insert(areas, area)
		end
	end

	-- 2026-12-15: climb hill spawn boxes (ClimbConfig: Map.Zone2_Garden.ClimbHill.SpawnAreas.Tier0..N)
	for _, sa in Climb.SpawnAreas() do
		local d = sa.part
		d.Transparency, d.CanCollide, d.CanQuery, d.CanTouch = 1, false, false, false
		if not d:GetAttribute("Zone") then d:SetAttribute("Zone", sa.zone) end
		local area = { part = d, settings = Climb.SpawnSettings(sa.tier, sa.top), climbTier = if sa.tier > 0 then sa.tier else nil, climbTop = sa.top, climbHill = sa.hill }
		table.insert(areas, area)
		-- 2026-12-15: spawned per player (fillPool uses area.settings)
	end

	-- fixed points: DecorSpawn / ItemSpawn parts, and a Bloom on top of every giant flower (BloomPoint tag)
	local function zoneOf(inst)
		local z = inst:FindFirstAncestorWhichIsA("Folder") or inst.Parent
		while z and z ~= workspace do
			local n = tonumber(z.Name:match("^Zone(%d+)_"))
			if n then return n end
			z = z.Parent
		end
		return 1
	end
	local function addPoint(pos, typ, zone, bloom)
		if inNoSpawn(pos) then return end
		local pt = { index = #points + 1, pos = pos, typ = typ, zone = zone, bloom = bloom }
		local lk, lh = Climb.StandLedge(pos) -- 2026-12-15: a decor / item point up on a climb ledge
		if lk > 0 then pt.ledge, pt.hill = lk, lh end
		points[pt.index] = pt -- spawned per player (fillPool)
	end
	for _, d in workspace.Map:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "DecorSpawn" or d.Name == "ItemSpawn") then
			d.Transparency = 1
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			addPoint(d.Position, if d.Name == "ItemSpawn" then "Item" else "Decor", zoneOf(d), false)
		end
	end
	for _, k in CollectionService:GetTagged("BloomPoint") do
		if k:IsA("BasePart") and k:IsDescendantOf(workspace) then
			addPoint(k.Position + Vector3.new(0, 1.8, 0), "Decor", zoneOf(k), true)
		end
	end

	-- 2026-12-15 per-player spawns: every player gets their own pool. Their client says "ready" once its builder runs
	-- (YoinkSpawnsClient) and gets the whole list, then adds / removes / busy / magnet pulls in batches each frame.
	spawnRemote = remotes:FindFirstChild("MySpawns") or Instance.new("RemoteEvent")
	spawnRemote.Name = "MySpawns"
	spawnRemote.Parent = remotes
	spawnRemote.OnServerEvent:Connect(function(plr, msg)
		if msg ~= "ready" then return end
		if not pools[plr] then task.spawn(fillPool, plr) end -- makes the pool before its first yield
		local pool = pools[plr]
		if not pool or os.clock() - (pool.syncAt or -99) < 3 then return end
		pool.syncAt = os.clock()
		pool.ready = true
		pool.out = { { "s" } } -- clear, then the full list
		for _, e in pool.byId do table.insert(pool.out, { "a", packEntry(e) }) end
	end)
	local BATCH = 200
	RunService.Heartbeat:Connect(function()
		for plr, pool in pools do
			local out = pool.out
			if #out == 0 then continue end
			if #out > BATCH then
				pool.out = table.move(out, BATCH + 1, #out, 1, {})
				out = table.move(out, 1, BATCH, 1, {})
			else
				pool.out = {}
			end
			spawnRemote:FireClient(plr, out)
		end
	end)
	Players.PlayerAdded:Connect(function(p) task.spawn(fillPool, p) end)
	Players.PlayerRemoving:Connect(function(p) pools[p] = nil end)
	-- Studio only: ServerStorage.DevPools:Invoke("stats") = { [name] = counts by type }; ("fake", name) fills a pool for a
	-- pretend player (load test, returns seconds); ("drop", name) removes it; ("steal", from, to) = true if `to` could
	-- yoink one of `from`'s things (must be false)
	if RunService:IsStudio() then
		local dev = game:GetService("ServerStorage"):FindFirstChild("DevPools") or Instance.new("BindableFunction")
		dev.Name = "DevPools"
		dev.Parent = game:GetService("ServerStorage")
		local fakes = {}
		local function who(name)
			return fakes[name] or Players:FindFirstChild(name)
		end
		dev.OnInvoke = function(op, a, b)
			if op == "stats" then
				local out = {}
				for plr, pool in pools do
					local c = { total = 0 }
					for _, e in pool.byId do
						c.total += 1
						c[e.attrs.Type] = (c[e.attrs.Type] or 0) + 1
						if e.area and e.area.climbTop ~= nil or (e.area and e.area.climbTier) then c.climb = (c.climb or 0) + 1 end
					end
					c.ready, c.queued = pool.ready, #pool.out
					out[plr.Name] = c
				end
				return out
			elseif op == "fake" then
				fakes[a] = { Name = a, Parent = Players, UserId = -1 }
				local t0 = os.clock()
				fillPool(fakes[a])
				return os.clock() - t0
			elseif op == "drop" then
				if fakes[a] then pools[fakes[a]] = nil; fakes[a] = nil end
			elseif op == "steal" then
				local from, to = who(a), who(b)
				local pool = from and pools[from]
				local id = pool and next(pool.byId)
				local got = id ~= nil and to ~= nil and resolveTarget(to, id) or nil
				return got ~= nil and got.owner ~= to
			end
			return nil
		end
	end
	for _, p in Players:GetPlayers() do task.spawn(fillPool, p) end
end

return YoinkService
