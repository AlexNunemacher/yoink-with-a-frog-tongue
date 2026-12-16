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

	World: Workspace.Yoinkables holds every spawned bug/critter Model.
	Each one is tagged "Yoinkable" with attributes Type ("Bug"|"Critter"), Kind, Base (CFrame for the client bob).
]]
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local CritterModels = require(game:GetService("ReplicatedStorage"):WaitForChild("CritterModels")) -- session 35b: shared with the client (3D menu icons)

local YoinkService = {}
local DataService
local rng = Random.new()

local folder = Instance.new("Folder")
folder.Name = "Yoinkables"
folder.Parent = workspace

---------------------------------------------------------------- models (stud low-poly placeholders)
local function part(model, name, shape, size, color, cf, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = model
	return p
end

-- session 35: every bug is a brick bug now (ReplicatedStorage.BrickBugs, duck style). The old shapes below are a fallback.
local BrickBugs = require(game:GetService("ReplicatedStorage"):WaitForChild("BrickBugs"))
local function makeBug(kind, cf)
	if BrickBugs.Kinds[kind] then
		local bm = BrickBugs.BuildModel(kind, cf)
		pcall(function() bm:ScaleTo(1.8) end) -- session 30b: bugs are bigger so you can spot them
		return bm
	end
	local info = Config.Bugs[kind]
	local m = Instance.new("Model")
	m.Name = kind
	local body = part(m, "Body", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), info.Color, cf)
	if kind == "Butterfly" then
		body.Size = Vector3.new(0.35, 0.35, 1)
		local wing = Color3.fromRGB(255, 170, 60)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.1, 0.06, 1.1), wing, cf * CFrame.new(-0.6, 0.1, -0.15) * CFrame.Angles(0, 0, math.rad(30)))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.1, 0.06, 1.1), wing, cf * CFrame.new(0.6, 0.1, -0.15) * CFrame.Angles(0, 0, math.rad(-30)))
		part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.35, 0.1, 0.35), Color3.fromRGB(40, 30, 30), cf * CFrame.new(-0.7, 0.45, -0.1))
		part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.35, 0.1, 0.35), Color3.fromRGB(40, 30, 30), cf * CFrame.new(0.7, 0.45, -0.1))
	elseif kind == "Dragonfly" then
		body.Size = Vector3.new(0.3, 0.3, 1.8)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), info.Color, cf * CFrame.new(0, 0, -1))
		for _, z in { -0.4, 0 } do
			part(m, "Wing", Enum.PartType.Block, Vector3.new(1.3, 0.04, 0.3), Color3.fromRGB(200, 235, 255), cf * CFrame.new(-0.75, 0.15, z), 0.3)
			part(m, "Wing", Enum.PartType.Block, Vector3.new(1.3, 0.04, 0.3), Color3.fromRGB(200, 235, 255), cf * CFrame.new(0.75, 0.15, z), 0.3)
		end
	elseif kind == "Beetle" then
		body.Size = Vector3.new(1, 0.8, 1.2)
		body.Material = Enum.Material.Glass -- shiny shell
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), Color3.fromRGB(25, 60, 35), cf * CFrame.new(0, 0, -0.65))
		part(m, "Horn", Enum.PartType.Block, Vector3.new(0.12, 0.5, 0.12), Color3.fromRGB(25, 60, 35), cf * CFrame.new(0, 0.25, -0.85) * CFrame.Angles(math.rad(-30), 0, 0))
	elseif kind == "Ladybug" then
		body.Size = Vector3.new(1, 0.7, 1.1)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.45, 0.45, 0.45), Color3.fromRGB(25, 25, 30), cf * CFrame.new(0, 0, -0.6))
		for _, p in { { -0.25, -0.1 }, { 0.25, -0.1 }, { -0.2, 0.3 }, { 0.2, 0.3 } } do
			part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.22, 0.1, 0.22), Color3.fromRGB(25, 25, 30), cf * CFrame.new(p[1], 0.33, p[2]))
		end
	elseif kind == "Grasshopper" then
		body.Size = Vector3.new(0.4, 0.4, 1.6)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.45, 0.5, 0.45), info.Color, cf * CFrame.new(0, 0.05, -0.9))
		part(m, "Leg", Enum.PartType.Block, Vector3.new(0.12, 0.7, 0.12), Color3.fromRGB(80, 160, 40), cf * CFrame.new(-0.3, 0.2, 0.3) * CFrame.Angles(math.rad(40), 0, 0))
		part(m, "Leg", Enum.PartType.Block, Vector3.new(0.12, 0.7, 0.12), Color3.fromRGB(80, 160, 40), cf * CFrame.new(0.3, 0.2, 0.3) * CFrame.Angles(math.rad(40), 0, 0))
	elseif kind == "Moth" then
		body.Size = Vector3.new(0.4, 0.4, 0.9)
		local wing = Color3.fromRGB(230, 220, 190)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.2, 0.06, 0.9), wing, cf * CFrame.new(-0.65, 0.1, 0) * CFrame.Angles(0, 0, math.rad(15)))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.2, 0.06, 0.9), wing, cf * CFrame.new(0.65, 0.1, 0) * CFrame.Angles(0, 0, math.rad(-15)))
	elseif kind == "Mosquito" then
		body.Size = Vector3.new(0.35, 0.35, 1)
		part(m, "Nose", Enum.PartType.Block, Vector3.new(0.06, 0.06, 0.7), Color3.fromRGB(40, 20, 20), cf * CFrame.new(0, 0, -0.8))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.8, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(-0.45, 0.2, 0), 0.4)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.8, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(0.45, 0.2, 0), 0.4)
	elseif kind == "Gnat" then
		body.Size = Vector3.new(0.55, 0.55, 0.55)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.5, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(-0.3, 0.2, 0), 0.4)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.5, 0.04, 0.3), Color3.new(1, 1, 1), cf * CFrame.new(0.3, 0.2, 0), 0.4)
	elseif kind == "Firefly" then
		body.Size = Vector3.new(0.5, 0.5, 0.9)
		body.Color = Color3.fromRGB(60, 50, 40)
		local glow = part(m, "Glow", Enum.PartType.Ball, Vector3.new(0.6, 0.6, 0.6), info.Color, cf * CFrame.new(0, 0, 0.5))
		glow.Material = Enum.Material.Neon
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = info.Color, 8, 1.5
		l.Parent = glow
	else
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.9, 0.08, 0.5), Color3.new(1, 1, 1), cf * CFrame.new(-0.55, 0.35, 0) * CFrame.Angles(0, 0, math.rad(25)), 0.35)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.9, 0.08, 0.5), Color3.new(1, 1, 1), cf * CFrame.new(0.55, 0.35, 0) * CFrame.Angles(0, 0, math.rad(-25)), 0.35)
		part(m, "Eye", Enum.PartType.Ball, Vector3.new(0.32, 0.32, 0.32), Color3.fromRGB(220, 40, 40), cf * CFrame.new(-0.2, 0.15, -0.38))
		part(m, "Eye", Enum.PartType.Ball, Vector3.new(0.32, 0.32, 0.32), Color3.fromRGB(220, 40, 40), cf * CFrame.new(0.2, 0.15, -0.38))
	end
	if kind == "GoldenFly" then
		local s = Instance.new("Sparkles")
		s.SparkleColor = Color3.fromRGB(255, 230, 120)
		s.Parent = body
	end
	m.PrimaryPart = body
	pcall(function() m:ScaleTo(1.8) end) -- session 30b: bugs are bigger so you can spot them
	return m
end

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

-- spread things out: try 30 random spots and keep the one farthest from everything already in that area
-- (plain random points clump; this "best candidate" pick gives an even, natural-looking spread)
local function spreadPointIn(area: BasePart, low: number, high: number)
	local others = {}
	local name = area:GetFullName()
	for _, m in folder:GetChildren() do
		if m:GetAttribute("Area") == name then table.insert(others, m:GetPivot().Position) end
	end
	if #others == 0 then return randomPointIn(area, low, high) end
	local best, bestD = nil, -1
	for _ = 1, 30 do
		local cf = randomPointIn(area, low, high)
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

local function register(m, area, typ, kind)
	m:SetAttribute("Type", typ)
	m:SetAttribute("Kind", kind)
	m:SetAttribute("Base", m:GetPivot())
	m:SetAttribute("Area", area.part:GetFullName())
	m:SetAttribute("Zone", area.part:GetAttribute("Zone") or 1) -- sets bug value and critter strength
	m:SetAttribute("Id", HttpService:GenerateGUID(false))
	CollectionService:AddTag(m, "Yoinkable")
	m.Parent = folder
end

function spawnOne(area, typ)
	if typ == "Bug" then
		local kind = "Fly"
		if rng:NextNumber() < area.settings.GoldenChance then
			kind = "GoldenFly"
		elseif not area.settings.Tutorial then
			kind = weightedPick(zoneBugLists[area.part:GetAttribute("Zone") or 1] or bugList).Name
		end
		local cf = spreadPointIn(area.part, 3, math.min(area.part.Size.Y - 1, 9))
		local m = makeBug(kind, CFrame.new(cf.Position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
		register(m, area, "Bug", kind)
	elseif typ == "Item" then
		local cf = spreadPointIn(area.part, 3, math.min(area.part.Size.Y - 1, 7))
		local kind = weightedPick(itemList).Name
		local m = CritterModels.BuildItem(kind, CFrame.new(cf.Position), Config.Items[kind].Color)
		register(m, area, "Item", kind)
	else
		local cf = spreadPointIn(area.part, 1, 2)
		local ground = groundBelow(cf.Position)
		local pos = if ground then ground + Vector3.new(0, 0.95, 0) else cf.Position
		-- the tutorial pond only has Ducklings; everywhere else picks from the zone's list by Weight
		local zone = area.part:GetAttribute("Zone") or 1
		local kind = if area.settings.Tutorial or not critterLists[zone] then "Duckling" else weightedPick(critterLists[zone]).Name
		-- every wild critter is a tiny bit bigger or smaller (0.92-1.08x)
		local m = CritterModels.Build(kind, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), { glow = true, scale = rng:NextNumber(2.1, 2.4) }) -- big in the field so they stand out (the pond keeps the size roll; session 30: bigger)
		register(m, area, "Critter", kind)
		CollectionService:AddTag(m, "CritterTag") -- CritterTags shows its name + rarity over it
	end
end

-- decor / item / bloom at a fixed point
local function spawnPoint(pt)
	local m, typ, kind
	if pt.typ == "Item" then
		kind = weightedPick(itemList).Name
		m = CritterModels.BuildItem(kind, CFrame.new(pt.pos), Config.Items[kind].Color)
		typ = "Item"
	elseif pt.bloom then
		kind = "Bloom"
		m = CritterModels.BuildBloom(CFrame.new(pt.pos))
		typ = "Decor"
	else
		kind = weightedPick(decorList).Name
		m = CritterModels.BuildDecor(kind, CFrame.new(pt.pos - Vector3.new(0, 1.2, 0)), { glow = true })
		typ = "Decor"
	end
	m:SetAttribute("Type", typ)
	m:SetAttribute("Kind", kind)
	m:SetAttribute("Base", m:GetPivot())
	m:SetAttribute("Point", pt.index)
	m:SetAttribute("Zone", pt.zone)
	if pt.bloom then m:SetAttribute("Bloom", true) end
	m:SetAttribute("Id", HttpService:GenerateGUID(false))
	CollectionService:AddTag(m, "Yoinkable")
	m.Parent = folder
end

local function areaOf(m)
	local path = m:GetAttribute("Area")
	for _, a in areas do
		if a.part:GetFullName() == path then return a end
	end
end

local function removeAndRespawn(m)
	local area = areaOf(m)
	local typ = m:GetAttribute("Type")
	local pt = points[m:GetAttribute("Point") or 0]
	m:Destroy()
	local S = Config.Spawning
	if pt then
		local r = if pt.bloom then S.BLOOM_RESPAWN elseif pt.typ == "Item" then S.ITEM_RESPAWN else S.DECOR_RESPAWN
		task.delay(rng:NextNumber(r[1], r[2]), spawnPoint, pt)
	elseif area then
		local r = if typ == "Item" then S.ITEM_RESPAWN else { S.RESPAWN_MIN, S.RESPAWN_MAX }
		task.delay(rng:NextNumber(r[1], r[2]), spawnOne, area, typ)
	end
end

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
	task.delay(2.2, function()
		if not player.Parent then return end
		luckyRain(player, "ISLAND SET DONE! +5% COINS & LUCK")
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		local nt = folder and folder:FindFirstChild("Notice")
		if nt then nt:FireClient(player, "🏆 You caught every critter on " .. (Config.ZONE_NAMES[c.Zone] or "this island") .. "! Island sets: " .. n .. " = +" .. math.floor(n * Econ.DEX_SET_BONUS * 100 + 0.5) .. "% coins & luck forever") end
	end)
end
local tugs = {} -- [player] = session

-- v159 (owner: "make it so you cant catch critters while in the lolli gym"): the gym is the shop pad (ring) and the
-- 💪 Strength Pad beside it. Standing within GYM_R studs of either (and not far above) = in the gym.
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
	return if d then Econ.StatValue(d, "JumpPower") else 7.2
end
-- mutation luck: decor (Garden Gnome) x Lucky Clover
local function luckMult(player, d): number
	return (1 + Econ.DecorBonus(d, "Luck")) * Econ.TongueLuck(d.TongueLevel) * Econ.EvolutionLuck(d.Evolution) * (if active(player, "luck") then Config.LUCKY_CLOVER_MULT else 1)
		* Econ.StrengthLuck(d.Strength) -- v157: Strength = luck
		* (if Econ.HasPass(d, "x2Luck") then 2 else 1) -- v163b: x2 Luck pass (ShopConfig.LUCK_PASS_MULT)
		* Econ.DexSetMult(d) -- v163h: +5% per finished Frogedex island set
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
	for _, mu in Config.Mutations do
		if rng:NextNumber() < totalLuck / mu.OneIn then mutation = mu; break end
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
		DataService.Update(player, function(d)
			if #d.Carried >= Econ.BellyOf(d) then full = true; return end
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
			catch.Kind = kind
			catch.Lucky = lucky or nil
			table.insert(d.Carried, catch)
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
	if typeof(target) ~= "Instance" or not target:IsDescendantOf(folder) or not CollectionService:HasTag(target, "Yoinkable") then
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
	seconds = Econ.TugSeconds(curve.Seconds, zone, data.Strength or 1, data.TongueLevel) -- the win time at the curve's Rate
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
		for _, m in folder:GetChildren() do
			if m:GetAttribute("Type") == "Bug" and not m:GetAttribute("Busy") then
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
						for _, m in folder:GetChildren() do
							if m:GetAttribute("Type") == "Bug" and not m:GetAttribute("Busy") and Econ.ZoneOpen(pdata, m:GetAttribute("Zone") or 1) then
								local dist = (m:GetPivot().Position - root.Position).Magnitude
								if dist <= reach and (not bd or dist < bd) then best, bd = m, dist end
							end
						end
						if best then
							mp_last[plr] = os.clock()
							best:SetAttribute("Busy", true)
							local glow = Instance.new("Highlight")
							glow.FillColor = Color3.fromRGB(220, 80, 255)
							glow.OutlineColor = Color3.fromRGB(255, 255, 255)
							glow.FillTransparency = 0.2
							glow.Parent = best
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
					for _, m in folder:GetChildren() do
						if m:GetAttribute("Type") == "Bug" and not m:GetAttribute("Busy") and Econ.ZoneOpen(pdata, m:GetAttribute("Zone") or 1) then -- v163e
							local dist = (m:GetPivot().Position - root.Position).Magnitude
							if dist <= reach and (not bd or dist < bd) then best, bd = m, dist end
						end
					end
					if best then
						best:SetAttribute("Busy", true)
						local b = Config.Bugs[best:GetAttribute("Kind")] or Config.Bugs.Fly
						local secs = Econ.TugSeconds(b.Tug, best:GetAttribute("Zone") or 1, pdata.Strength or 1, pdata.TongueLevel)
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
			for _ = 1, settings.Bugs do spawnOne(area, "Bug") end
			for _ = 1, settings.Critters do spawnOne(area, "Critter") end
			for _ = 1, settings.Items or 0 do spawnOne(area, "Item") end
		end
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
		points[pt.index] = pt
		spawnPoint(pt)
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
end

return YoinkService
