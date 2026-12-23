--[[
	YoinkService (ServerScriptService.Services.YoinkService, ModuleScript)
	Phase 3 core: spawns bugs and critters, checks every yoink, runs tug-of-war, rolls catches.
	The client only says "I yoinked that" and "tap"; the server decides everything.
	Phase 6: helpful items (ItemSpawn points + one per spawn area) are yoinkable too. Item buffs (Lucky Clover,
	Speedy Fly, Magnet Moth) live here in memory; Sticky Honey is saved (Items.StickyHoney).
	2026-12-16: pond decor and Blooms were removed from the game (owner); DataService refunds old saves.
	Phase 10: NOTHING is instant. Every yoink (bug, item, critter) starts a tug that takes about
	Tug seconds of tapping (YoinkConfig). 2026-12-15: TAP FAST fights, harder per rarity: tap power, pull-back and
	timeout come from EconomyConfig.TugCurves / TugRule (bugs and items: the easy curve). The Magnet Moth and
	the Auto-Yoink pass run their own slower "auto tugs" on bugs (autoTugs) instead of grabbing instantly.
	TugEnd's catch table has Type = "Bug" | "Item" | "Critter" (the client plays the matching cinematic).

	Remotes (added to ReplicatedStorage.Remotes):
	  Yoink      RemoteFunction client -> server : (target: Model, stamp: number) -> result table
	  TugTap     RemoteEvent    client -> server : ()
	  TugUpdate  RemoteEvent    server -> client : (progress 0..1)
	  TugEnd     RemoteEvent    server -> client : (won: boolean, catch: table?)
	  YoinkFx    RemoteEvent    server -> all    : (player, targetPosition) so everyone sees tongues

	2026-12-15 PER-PLAYER SPAWNS: every player has their own bugs/critters/items (pools, see "per-player spawns");
	  the server keeps plain entries and only the owner's client builds the models (YoinkSpawnsClient, Remotes.MySpawns).
	2026-12-16: nothing spawns ON the start island except the tutorial ring (only for players on tutorial steps 1-4); the
	  Lily Marsh areas spawn on the lake ring outside it. Every critter has a cluster of 2 pickups (bug or power-up)
	  round it, critters keep apart, nothing spawns near portals, shops or objects ("spawn spots", "clusters").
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
local SkinBuffs = require(ReplicatedStorage:WaitForChild("SkinBuffs")) -- 2026-12-16: skins give luck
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

-- 2026-12-15 per-player spawns: the bug / critter / item models are built on each client now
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
-- Phase 6 pick list: items (2026-12-16: the decor and bloom lists are gone with decor)
local itemList = {}
for name, it in Config.Items do table.insert(itemList, { Name = name, Weight = it.Weight }) end
local areas = {} -- { part, settings, bugs = n, critters = n }
local points = {} -- fixed spawn points: { index, pos, typ = "Item", zone }

-- v162k (owner: "dont let anything spawn on this bridge area, including critters and flowers and anything"):
-- parts tagged NoSpawnZone (Map.NoSpawnZones: the docks, the boardwalk, the Garden gate landing) block every spawn
-- v163f (owner: "dont let anything get in a radius of the portal like in the screenshot, or any of the shops"):
-- nothing spawns within a circle round every travel portal or shop. The map's props were moved out of the same circles
-- in Studio (attribute V163fMovedFrom).
-- 2026-12-16 (owner: "make sure that nothing can spawn within a certain radius of the portal or the shop ... critters
-- and flies don't spawn near anything else like decor or the shop or the portal"): the circles are now the portal's /
-- shop's own footprint + Spawning.PORTAL_CLEAR / SHOP_CLEAR studs (25), the lick pad and the start island's docks
-- + OBJECT_CLEAR (10); and every spawn spot must have no object within OBJECT_CLEAR studs (blockedAt, below).
local S = Config.Spawning
local keepClear
-- 2026-12-16 (owner: "Don't let spawns happen too close to the area where you have to grapple or where you have to get
-- off the ledge"): keep-clear circles round every grapple Start pad (GRAPPLE_START_CLEAR) and Landing pad
-- (GRAPPLE_LANDING_CLEAR), Garden hill and islet routes, only near the pad's own height (GRAPPLE_CLEAR_DY: the ledges
-- above / below are 30 studs away). GRAPPLE_CLEAR_BY_TIER[k] = { Start = r, Landing = r } shrinks the pads ON Garden
-- ledge k (a landing k / a start k + 1) if that ledge can't fit its critters.
local function grappleClearRadius(kind: string, hill, tier: number): number
	local o = if hill.kind ~= "Route" then (S.GRAPPLE_CLEAR_BY_TIER or {})[tier] else nil
	if kind == "Start" then return (o and o.Start) or S.GRAPPLE_START_CLEAR or 18 end
	return (o and o.Landing) or S.GRAPPLE_LANDING_CLEAR or 12
end
local function addGrappleClear(list)
	local ok, hills = pcall(Climb.GetHills)
	if not ok or type(hills) ~= "table" then return end
	local dy = S.GRAPPLE_CLEAR_DY or 12
	for _, h in hills do
		for k = 1, h.top do
			local g = h.grapples[k]
			if not g then continue end
			if typeof(g.base) == "Vector3" then
				table.insert(list, { pos = g.base, r = grappleClearRadius("Start", h, k - 1), dy = dy, grapple = "Start" })
			end
			if g.landing then
				table.insert(list, { pos = g.landing.Position, r = grappleClearRadius("Landing", h, k), dy = dy, grapple = "Landing" })
			end
		end
	end
end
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
		add(hub and hub:FindFirstChild("TravelPortal"), S.PORTAL_CLEAR)
		local future = map and map:FindFirstChild("Future")
		for _, z in (future and future:GetChildren() or {}) do
			local zone = tonumber(z.Name:match("^Zone(%d+)")) -- 2026-12-16: island floors, see YoinkConfig FUTURE_CLEAR
			local pad = S.FUTURE_CLEAR + (S.FUTURE_BODY[zone] or 12)
			add(z:FindFirstChild("PortalNewLook"), pad)
			local shops = z:FindFirstChild("IslandShops")
			for _, s in (shops and shops:GetChildren() or {}) do add(s, pad) end
		end
		local shops = map and map:FindFirstChild("Shops")
		for _, s in (shops and shops:GetChildren() or {}) do
			if s.Name ~= "LollipopGym" and s.Name ~= "CoachCricketField" then add(s, S.SHOP_CLEAR) end -- big fields, not a doorway
		end
		-- 2026-12-15b: the 💪 pad + big lollipop moved to the east side (where Bucky's Lodge was): keep it clear too
		local gym = shops and shops:FindFirstChild("LollipopGym")
		add(gym and gym:FindFirstChild("LickPad"), S.OBJECT_CLEAR)
		-- 2026-12-16: the start island's docks (Map.Island.Decor.Dock_*), wherever the rim puts them
		local isl = map and map:FindFirstChild("Island")
		local deco = isl and isl:FindFirstChild("Decor")
		for _, dk in (deco and deco:GetChildren() or {}) do
			if dk.Name:match("^Dock_") then add(dk, S.OBJECT_CLEAR) end
		end
		addGrappleClear(keepClear) -- 2026-12-16: grapple Start / Landing pads
	end
	for _, c in keepClear do
		if math.abs(pos.Y - c.pos.Y) < (c.dy or 25) and Vector3.new(pos.X - c.pos.X, 0, pos.Z - c.pos.Z).Magnitude < c.r then return true end
	end
	return false
end

-- a spot on a climb ledge within LEDGE_EDGE_CLEAR studs of an open edge (where you step / drop off): the ground 8 studs
-- away in any of 8 directions is 4+ studs lower or missing. Higher ground there (the next cliff) is not an edge.
local edgeRay = RaycastParams.new()
edgeRay.FilterType = Enum.RaycastFilterType.Include
edgeRay.RespectCanCollide = true
local function nearLedgeEdge(g: Vector3): boolean
	local map = workspace:FindFirstChild("Map")
	if not map then return false end
	edgeRay.FilterDescendantsInstances = { map }
	local r = S.LEDGE_EDGE_CLEAR or 8
	for i = 0, 7 do
		local a = i * math.pi / 4
		for _, d in { r * 0.5, r } do
			local x, z = g.X + math.cos(a) * d, g.Z + math.sin(a) * d
			local hit = workspace:Raycast(Vector3.new(x, g.Y + 3, z), Vector3.new(0, -40, 0), edgeRay)
			if not hit or hit.Position.Y < g.Y - 4 then return true end
		end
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

---------------------------------------------------------------- spawn spots (2026-12-16)
-- A spot is good when: the ground under it (a ray down onto Map, collidable parts only) is flat, not water (except on
-- the start lake ring, which is water on purpose), not a rock / cliff / rim; it is not in a keep-clear circle or a
-- NoSpawnZone; and no object (tree, rock, fence, sign, stall, pond, dock, gym, grapple post, board, prop...) has any
-- part within OBJECT_CLEAR studs of it from 1 to 9 studs above that ground. Floors and anything flat at ground level
-- (paths, pads, water tiles) and invisible non-collidable markers don't count.
local mapRay = RaycastParams.new()
mapRay.FilterType = Enum.RaycastFilterType.Include
mapRay.RespectCanCollide = true
local mapOverlap = OverlapParams.new()
mapOverlap.FilterType = Enum.RaycastFilterType.Include
local mapSet = false
local function mapFilters()
	if mapSet then return end
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	mapRay.FilterDescendantsInstances = { map }
	mapOverlap.FilterDescendantsInstances = { map }
	mapSet = true
end
local function groundAt(x: number, z: number, fromY: number, depth: number)
	mapFilters()
	return workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -depth, 0), mapRay)
end
local SHORE_MAX_Y = 3 -- start lake ring: the ground under a spawn must be this low (the lake is y 0; the rim and the Garden are higher)
local function goodGround(hit: RaycastResult?, shore: boolean?): boolean
	if not hit or hit.Normal.Y < 0.8 then return false end
	if shore then return hit.Position.Y <= SHORE_MAX_Y end
	local inst = hit.Instance
	local map = workspace:FindFirstChild("Map")
	local lake = map and map:FindFirstChild("Lake")
	if (lake and inst:IsDescendantOf(lake)) or inst.Material == Enum.Material.Water or inst.Name:find("Water") then return false end
	local m = inst:FindFirstAncestorWhichIsA("Model")
	local name = inst.Name .. " " .. (if m then m.Name else "")
	return not (name:find("Rock") or name:find("Cliff") or name:find("Rim"))
end
local function blockedAt(g: Vector3, ground: Instance?): boolean
	mapFilters()
	local r = S.OBJECT_CLEAR
	for _, q in workspace:GetPartBoundsInBox(CFrame.new(g + Vector3.new(0, 5, 0)), Vector3.new(r * 2, 8, r * 2), mapOverlap) do
		if q == ground then continue end
		local e = q.ExtentsSize
		if q.Position.Y + e.Y / 2 <= g.Y + 1 then continue end -- flat at ground level
		if q.Transparency >= 1 and not q.CanCollide then continue end -- markers
		if e.X > 40 and e.Z > 40 then continue end -- big floors / island bodies
		return true
	end
	return false
end
-- 2026-12-21 (owner: "the desert island currently has things spawning in walls"): the climb hills' invisible
-- collider blocks (Map...ClimbHill.Colliders.TierN) reach from the island floor up to their ledge, and a spawn box
-- partly over the next tier's block started its ray down INSIDE that block (a ray never hits a part it starts in), so
-- it found the ledge below and the critter stood inside the cliff. blockedAt skips parts over 40 x 40 (floors), so it
-- missed them too. Now a spot is also refused when a critter-sized box above the ground touches anything solid
-- (exact shape, not the bounding box).
-- 2026-12-22 (owner: "The deserts is broken again, have things spawn along the cliff but not inside it, no animals
-- spawning in walls"): the 3 x 6 x 3 box only covered the middle of a critter, but a wild critter is drawn 2.1-2.4x
-- big, so a Sphinx Cat is ~12 studs long and its head went into the next cliff; and it only saw CanCollide parts, so
-- the hill's rock meshes (CanCollide + CanQuery off, drawn over the invisible collider blocks) were never checked.
-- Now the probe is an upright cylinder as wide as the critter's whole footprint (any facing + its idle sway; measured
-- from its real model, critterFit) and as tall as it, and it checks BOTH solid parts and the visible non-collide parts
-- (rock meshes, cliffs, decor: visualHit). Bugs / power-ups keep a small probe (FIT_SMALL).
local solidProbe = Instance.new("Part")
solidProbe.Anchored, solidProbe.CanCollide, solidProbe.CanQuery, solidProbe.CanTouch = true, false, false, false
solidProbe.Shape = Enum.PartType.Cylinder
local FIT_SMALL = { r = 1.8, h = 6.6 } -- bugs / power-ups (hover 3-8 studs up, ~3 studs big)
local fitCache = {} -- [kind] = { r, h } at scale 1: footprint radius round the pivot, height
local function critterFit(kind: string)
	local f = fitCache[kind]
	if f then return f end
	f = { r = 3.5, h = 4.5 } -- fallback if the model can't be built
	local ok, m = pcall(CritterModels.Build, kind, CFrame.new(0, -2000, 0), { scale = 1 })
	if ok and m then
		local piv = m:GetPivot().Position
		local r, top = 0, -math.huge
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 1 then
				local h = p.Size / 2
				for _, c in { Vector3.new(h.X, h.Y, h.Z), Vector3.new(-h.X, h.Y, h.Z), Vector3.new(h.X, h.Y, -h.Z), Vector3.new(-h.X, h.Y, -h.Z),
					Vector3.new(h.X, -h.Y, h.Z), Vector3.new(-h.X, -h.Y, h.Z), Vector3.new(h.X, -h.Y, -h.Z), Vector3.new(-h.X, -h.Y, -h.Z) } do
					local w = p.CFrame * c
					r = math.max(r, Vector3.new(w.X - piv.X, 0, w.Z - piv.Z).Magnitude)
					top = math.max(top, w.Y)
				end
			end
		end
		m:Destroy()
		if r > 0 then f = { r = r * 0.9, h = math.max(top - (piv.Y - 0.95), 2) } end -- corners overshoot rounded parts a bit
	end
	fitCache[kind] = f
	return f
end
-- visible parts that don't collide / can't be queried (rock meshes over collider blocks, decor): a 2D grid of them
local VCELL = 32
local visGrid
local visOverlap = OverlapParams.new()
visOverlap.FilterType = Enum.RaycastFilterType.Include
local function buildVisGrid()
	visGrid = {}
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	for _, p in map:GetDescendants() do
		if not p:IsA("BasePart") or p.CanQuery or p.CanCollide or p.Transparency >= 0.9 then continue end
		if p.Name:match("^SpawnArea") or p.Material == Enum.Material.Water or p.Name:find("Water") then continue end
		local cf, s = p.CFrame, p.Size / 2
		local ex = math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z
		local ey = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
		local ez = math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
		local c = cf.Position
		if ey * 2 < 0.3 then continue end -- flat decals / ledge tops
		local rec = { p = p, x0 = c.X - ex, x1 = c.X + ex, y0 = c.Y - ey, y1 = c.Y + ey, z0 = c.Z - ez, z1 = c.Z + ez }
		for i = math.floor(rec.x0 / VCELL), math.floor(rec.x1 / VCELL) do
			for k = math.floor(rec.z0 / VCELL), math.floor(rec.z1 / VCELL) do
				local key = i * 65536 + k
				local cell = visGrid[key]
				if not cell then cell = {} visGrid[key] = cell end
				table.insert(cell, rec)
			end
		end
	end
end
-- does the probe (already placed) touch a visible non-collide part? (they are made queryable for this one check)
local function visualHit(g: Vector3, r: number, y0: number, y1: number): boolean
	if not visGrid then buildVisGrid() end
	local list, seen = {}, {}
	for i = math.floor((g.X - r) / VCELL), math.floor((g.X + r) / VCELL) do
		for k = math.floor((g.Z - r) / VCELL), math.floor((g.Z + r) / VCELL) do
			for _, rec in (visGrid[i * 65536 + k] or {}) do
				if seen[rec] or rec.y1 < y0 or rec.y0 > y1 or rec.x1 < g.X - r or rec.x0 > g.X + r or rec.z1 < g.Z - r or rec.z0 > g.Z + r then continue end
				seen[rec] = true
				local p = rec.p
				if p.Parent and not p.CanQuery then table.insert(list, p) end
			end
		end
	end
	if #list == 0 then return false end
	for _, p in list do p.CanQuery = true end
	visOverlap.FilterDescendantsInstances = list
	local hits = workspace:GetPartsInPart(solidProbe, visOverlap)
	for _, p in list do p.CanQuery = false end
	return #hits > 0
end
-- fit = { r, h }: the thing's footprint radius and height (default FIT_SMALL)
local function insideSolid(g: Vector3, ground: Instance?, fit): boolean
	mapFilters()
	fit = fit or FIT_SMALL
	local r = fit.r
	local function probe(from: number, to: number)
		solidProbe.Size = Vector3.new(to - from, r * 2, r * 2) -- cylinder axis = X, stood upright below
		solidProbe.CFrame = CFrame.new(g + Vector3.new(0, (from + to) / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	end
	probe(0.6, math.max(fit.h, 1.6)) -- solid parts: 0.6 studs above the ground up to the top of the thing
	for _, q in workspace:GetPartsInPart(solidProbe, mapOverlap) do
		if q ~= ground and q.CanCollide then return true end
	end
	probe(1.5, math.max(fit.h, 2.5)) -- rock meshes: from 1.5 up (talus aprons / ledge tops lie flatter than that)
	return visualHit(g, r, g.Y + 1.5, g.Y + math.max(fit.h, 2.5))
end
-- ground point at (x, z) for an area (nil if it is not a good spot). `near` = only ground within 3 studs of that height;
-- `fit` = the critter's { r, h } (insideSolid)
local function spotAt(x: number, z: number, fromY: number, depth: number, shore: boolean?, near: number?, fit): Vector3?
	local hit = groundAt(x, z, fromY, depth)
	if not goodGround(hit, shore) then return nil end
	local g = (hit :: RaycastResult).Position
	if near and math.abs(g.Y - near) > 3 then return nil end
	if inNoSpawn(g + Vector3.new(0, 2, 0)) or blockedAt(g, (hit :: RaycastResult).Instance) then return nil end
	if insideSolid(g, (hit :: RaycastResult).Instance, fit) then return nil end
	return g
end

-- a random ground spot inside a spawn area box (a ring between RingInner and the edge for the tutorial ring)
local function randomSpotIn(area: BasePart, fit): Vector3?
	local s = area.Size
	local inner = area:GetAttribute("RingInner")
	local x, z = rng:NextNumber(-s.X / 2 + 2, s.X / 2 - 2), rng:NextNumber(-s.Z / 2 + 2, s.Z / 2 - 2)
	-- v163g (owner: "have this group of critters spawn around the center fountain"): an area with RingInner
	-- spawns in a ring between that radius and the area's edge (the starter group round Grandpa Toad's pond)
	if type(inner) == "number" then
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber(inner ^ 2, (math.min(s.X, s.Z) / 2 - 2) ^ 2))
		x, z = math.cos(a) * r, math.sin(a) * r
	end
	local top = area.CFrame * Vector3.new(x, s.Y / 2, z)
	return spotAt(top.X, top.Z, top.Y, s.Y + 30, nil, nil, fit)
end

---------------------------------------------------------------- start island (2026-12-16)
-- Owner: "remove the spawning of bugs and critters in the main spawn area. only have them spawn for the tutorial" and
-- "leave room so that none of the critters spawn on the inside and all the critters spawn on the outside".
-- Nothing spawns on the start island (Map.Island.Ground.Floor, a round floor) except the tutorial ring round Grandpa
-- Toad's fountain (SpawnArea_Tutorial), and that only for a player still on tutorial steps 1-4 (catch a critter, a fly,
-- 5 bugs, place it in the pond: data.Tutorial < TUTORIAL_SPAWN_STEPS; syncTutorialSpawns adds / clears it).
-- The 12 Lily Marsh areas (Zone 1) spawn on the lake ring OUTSIDE the island instead: each takes its own slice of the
-- ring (by its angle round the island centre), from the floor's edge + SHORE_GAP out to SHORE_OUTER, on open water or
-- shallows only (not the rim rocks, the Garden terrace, the docks or the boardwalk). Players reach it by stepping off
-- the Garden gate landing into the lake (the rim walls are open only there).
local TUTORIAL_SPAWN_STEPS = 2 -- 2026-12-17 tutorial remake: the ring is for steps 1-2 (the Koi, one bug)
local SHORE_GAP = 19 -- studs past the floor's edge: grass bank, rim wall and docks (floor r 137 -> the ring starts at r 156)
local SHORE_OUTER = 205 -- studs from the island centre (the start area's outer walls are 231+ out)
local island -- { center, r } (false = no floor found)
local function islandInfo()
	if island == nil then
		local map = workspace:FindFirstChild("Map")
		local isl = map and map:FindFirstChild("Island")
		local ground = isl and isl:FindFirstChild("Ground")
		local floor = ground and ground:FindFirstChild("Floor")
		island = if floor and floor:IsA("BasePart") then { center = floor.Position, r = math.min(floor.Size.Y, floor.Size.Z) / 2 } else false
	end
	return island or nil
end
local function shoreSpot(area, fit): Vector3?
	local isl = islandInfo()
	if not isl then return nil end
	local a = area.shoreAngle + rng:NextNumber(-area.shoreHalf, area.shoreHalf)
	local r = math.sqrt(rng:NextNumber((isl.r + SHORE_GAP) ^ 2, SHORE_OUTER ^ 2))
	return spotAt(isl.center.X + math.cos(a) * r, isl.center.Z + math.sin(a) * r, 80, 100, true, nil, fit)
end
local function spotIn(area, fit): Vector3?
	if area.shoreAngle then return shoreSpot(area, fit) end
	return randomSpotIn(area.part, fit)
end

---------------------------------------------------------------- clusters (2026-12-16)
-- Owner: "decrease the amount of bugs and flys and magnets, 2 spawns that can be a speed fly, bug, or magnet moth or luck
-- or honey for every critter" + "Only 2 of them spawn around each critter, and each critter spawns a certain distance
-- from each other". Every spawn area (not the tutorial ring) has Critters clusters. A cluster = one critter + its
-- PICKUPS_PER_CRITTER pickups, each PICKUP_MIN..PICKUP_MAX studs from the critter on good ground at its height. A pickup
-- is a power-up (Items odds) ITEM_SHARE of the time, else a bug (the zone's bug odds + GoldenChance). A caught pickup
-- comes back round its critter; a caught critter comes back somewhere new and takes its pickups along. A Fly Storm adds
-- PICKUPS_PER_CRITTER x ExtraBugs storm bugs round every critter (4 per critter in all). Critters keep CRITTER_GAP studs
-- from every other critter of the player's (less where the area is too small for its count: area.gap).
local PICKUPS = S.PICKUPS_PER_CRITTER or 2
local function slotType(): string
	return if rng:NextNumber() < (S.ITEM_SHARE or 0) then "Item" else "Bug"
end
-- the area's critter spacing: CRITTER_GAP, or 0.75 x the side of the square each critter would get if it is too small
local function areaGap(area): number
	local n = math.max(area.settings.Critters or 1, 1)
	local size
	if area.shoreAngle then
		local isl = islandInfo()
		local inner = if isl then isl.r + SHORE_GAP else 150
		size = math.pi * (SHORE_OUTER ^ 2 - inner ^ 2) * (area.shoreHalf / math.pi)
	else
		size = area.part.Size.X * area.part.Size.Z
	end
	return math.min(S.CRITTER_GAP, math.sqrt(size / n) * 0.75)
end

---------------------------------------------------------------- per-player spawns (2026-12-15)
-- Owner: "make it so that critters are only captured per person ... you have your own critters and you have your own
-- progression, and somebody like hogging all the critters is not hurting you".
-- Every player has their OWN pool of bugs, critters and items (same areas, caps, odds and respawn times
-- as before, per player). The server keeps each one as a plain table (an "entry", no Instance) and tells only its
-- owner's client (Remotes.MySpawns); YoinkSpawnsClient builds the models locally in workspace.Yoinkables near the frog.
-- A yoink names an entry Id and is checked against the catcher's own pool, so nobody else can see, aim at or take yours.
-- Entries answer GetAttribute / SetAttribute / GetPivot / PivotTo / Destroy / .Parent like the old models did, so the
-- tug, catch, magnet and auto-yoink code below works on them unchanged.
-- 2026-12-16: + clusters (a list of { area, critter, pickups = set, storm = set }) and critters (set of critter entries)
local pools = {} -- [player] = { byId = { [id] = entry }, byArea = { [area] = { [entry] = true } }, nextId, ready, out, clusters, critters }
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
	local c = self.cluster
	if c then
		if c.critter == self then c.critter = nil end
		c.pickups[self], c.storm[self] = nil, nil
	end
	local pool = pools[self.owner]
	if pool and pool.byId[self.id] == self then
		pool.byId[self.id] = nil
		pool.critters[self] = nil
		if self.area and pool.byArea[self.area] then pool.byArea[self.area][self] = nil end
		send(self.owner, "r", self.id)
	end
end
local function packEntry(e)
	local a = e.attrs
	return { i = e.id, t = a.Type, k = a.Kind, cf = e.cf, z = a.Zone, s = e.scale, c = a.ClimbTier, h = a.ClimbHill, busy = a.Busy }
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
	if typ == "Critter" then pool.critters[e] = true end
	if area then
		pool.byArea[area] = pool.byArea[area] or {}
		pool.byArea[area][e] = true
	end
	send(player, "a", packEntry(e))
	return e
end

local flyStorm = false -- v167: a Fly Storm is on (WeatherService -> YoinkService.SetFlyStorm)

-- what a bug / power-up / critter in this area is
local function bugKind(area): string
	if rng:NextNumber() < area.settings.GoldenChance then return "GoldenFly" end
	if area.tutorial then return "Fly" end -- 2026-12-16: was area.settings.Tutorial (never set, so the ring rolled every bug)
	return weightedPick(zoneBugLists[area.part:GetAttribute("Zone") or 1] or bugList).Name
end
local function critterKind(area): string
	-- the tutorial ring only has Ducklings; everywhere else picks from the zone's list by Weight
	local zone = area.part:GetAttribute("Zone") or 1
	-- 2026-12-15: a climb ledge picks from its own odds (ClimbConfig.Odds: higher ledge = rarer)
	if area.climbTier then return Climb.PickCritter(zone, area.climbTier, area.climbTop, rng) or weightedPick(critterLists[zone]).Name end
	-- 2026-12-17 tutorial remake: the tutorial ring's one critter is the Epic Koi (only the tutorial player sees it)
	if area.tutorial then return "Koi" end
	if not critterLists[zone] then return "Duckling" end
	return weightedPick(critterLists[zone]).Name
end
-- a thing at ground point g: bugs and power-ups hover, critters stand (every wild critter is a tiny bit bigger or smaller;
-- big in the field so they stand out, the pond keeps the size roll)
local function place(player, area, typ, g: Vector3, storm: boolean?, kind: string?, scale: number?)
	if typ == "Bug" then
		return register(player, area, "Bug", bugKind(area), CFrame.new(g + Vector3.new(0, rng:NextNumber(3, 8), 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
			if storm then { StormBug = true } else nil)
	elseif typ == "Item" then
		return register(player, area, "Item", weightedPick(itemList).Name, CFrame.new(g + Vector3.new(0, rng:NextNumber(3, 7), 0)))
	end
	return register(player, area, "Critter", kind or critterKind(area), CFrame.new(g + Vector3.new(0, 0.95, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		{ scale = scale or rng:NextNumber(2.1, 2.4), ClimbTier = area.climbTier })
end

-- a new critter spot for a cluster: CRITTER_TRIES good spots, the first one area.gap from every other critter of
-- this player's wins (else the one farthest from them). Also returns its squared distance to the nearest critter.
-- 2026-12-22: the kind + size are rolled first, so the spot must fit that critter's whole body (insideSolid fit).
-- If no spot fits it at its size, it is tried once more smaller (WILD_MIN_SCALE) before giving up. Returns g, d, kind, scale.
local WILD_MIN_SCALE = 1.6
-- CRITTER_TRIES spots for a critter of footprint `fit`: the first one gap2 from every other critter wins, else the farthest
local function trySpots(pool, area, fit): (Vector3?, number)
	local gap2 = area.gap * area.gap
	local best, bestD = nil, -1
	for _ = 1, S.CRITTER_TRIES do
		local g = spotIn(area, fit)
		if not g then continue end
		if area.climbTier and nearLedgeEdge(g) then continue end -- 2026-12-16: not by a ledge's open edge
		local d = math.huge
		local overlap = false
		for c in pool.critters do
			local p = c.cf.Position
			local dx, dy, dz = p.X - g.X, p.Y - g.Y, p.Z - g.Z
			local dd = dx * dx + dy * dy + dz * dz
			-- 2026-12-22: never inside another critter's body (footprints are round, bodies long: 75% of both radii)
			local touch = (fit.r + critterFit(c.attrs.Kind).r * (c.scale or 2.25)) * 0.75
			if dd < touch * touch then overlap = true break end
			d = math.min(d, dd)
		end
		if overlap then continue end
		if d >= gap2 then return g, d end
		if d > bestD then best, bestD = g, d end
	end
	return best, bestD
end
local function critterSpot(pool, area): (Vector3?, number, string, number)
	local kind = critterKind(area)
	local scale = rng:NextNumber(2.1, 2.4)
	local f = critterFit(kind)
	local g, d = trySpots(pool, area, { r = f.r * scale, h = f.h * scale })
	if not g then
		scale = WILD_MIN_SCALE
		g, d = trySpots(pool, area, { r = f.r * scale, h = f.h * scale })
	end
	return g, d, kind, scale
end
-- a pickup spot round a cluster's critter (not on another of its pickups)
local function pickupSpot(cluster): Vector3?
	local c = cluster.critter
	if not c then return nil end
	local cg = c.cf.Position - Vector3.new(0, 0.95, 0)
	for _ = 1, 16 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(S.PICKUP_MIN, S.PICKUP_MAX)
		local g = spotAt(cg.X + math.cos(a) * r, cg.Z + math.sin(a) * r, cg.Y + 12, 24, cluster.area.shoreAngle ~= nil, cg.Y)
		if g and cluster.area.climbTier and nearLedgeEdge(g) then g = nil end -- 2026-12-16: not by a ledge's open edge
		if g then
			local free = true
			for _, set in { cluster.pickups, cluster.storm } do
				for e in set do
					local p = e.cf.Position
					if Vector3.new(p.X - g.X, 0, p.Z - g.Z).Magnitude < 3 then free = false end
				end
			end
			if free then return g end
		end
	end
	return nil
end
local function count(set): number
	local n = 0
	for _ in set do n += 1 end
	return n
end
-- fill a cluster up to its pickups (and storm bugs while a Fly Storm lasts). No spot found = try again in a moment.
local topUp
function topUp(player, cluster)
	local pool = pools[player]
	if not (pool and cluster.critter) then return end
	local missing = false
	while count(cluster.pickups) < PICKUPS do
		local g = pickupSpot(cluster)
		if not g then missing = true break end
		local e = place(player, cluster.area, slotType(), g)
		if not e then return end
		e.cluster = cluster
		cluster.pickups[e] = true
	end
	local stormN = if flyStorm then math.floor(PICKUPS * (Weather.Events.FlyStorm.ExtraBugs or 1)) else 0
	while count(cluster.storm) < stormN do
		local g = pickupSpot(cluster)
		if not g then missing = true break end
		local e = place(player, cluster.area, "Bug", g, true)
		if not e then return end
		e.cluster = cluster
		cluster.storm[e] = true
	end
	if missing and not cluster.retry then
		cluster.retry = true
		task.delay(5, function()
			cluster.retry = nil
			if pools[player] == pool then topUp(player, cluster) end
		end)
	end
end
-- (re)place a cluster's critter somewhere new; its free pickups move along with it
local function spawnCritter(player, cluster)
	local pool = pools[player]
	if not pool or cluster.critter then return end
	local area = cluster.area
	local g, d, kind, scale = critterSpot(pool, area)
	local sibs = area.siblings
	-- no room here, or only too close to another critter: another area of the same island (from a random one)
	if (not g or d < area.gap * area.gap) and sibs and #sibs > 0 then
		local k = rng:NextInteger(1, #sibs)
		for i = 0, #sibs - 1 do
			local sib = sibs[(k + i - 1) % #sibs + 1]
			local g2, d2, kind2, scale2 = critterSpot(pool, sib)
			local roomy = g2 ~= nil and d2 >= sib.gap * sib.gap
			if g2 and (not g or roomy) then g, cluster.area, kind, scale = g2, sib, kind2, scale2 end
			if roomy then break end
		end
	end
	if not g then
		task.delay(5, function() if pools[player] == pool then spawnCritter(player, cluster) end end)
		return
	end
	local e = place(player, cluster.area, "Critter", g, nil, kind, scale)
	if not e then return end
	e.cluster = cluster
	cluster.critter = e
	for _, set in { cluster.pickups, cluster.storm } do
		for p in table.clone(set) do
			if not p.attrs.Busy then p:Destroy() end
		end
	end
	topUp(player, cluster)
end

-- the tutorial ring (no clusters): its Bugs + Critters spread out, as before
local function spawnOne(player, area, typ)
	local pool = pools[player]
	if not pool then return end
	-- 2026-12-16: the tutorial ring (on the start island) only fills for a player still on tutorial steps 1-4
	if area.tutorial and not pool.tutorial then return end
	local others = {}
	for e in (pool.byArea[area] or {}) do table.insert(others, e.cf.Position) end
	local best, bestD = nil, -1
	for _ = 1, 20 do
		local g = randomSpotIn(area.part)
		if not g then continue end
		local d = math.huge
		for _, p in others do d = math.min(d, (p.X - g.X) ^ 2 + (p.Z - g.Z) ^ 2) end
		if d > bestD then best, bestD = g, d end
	end
	if not best then -- nowhere clear: anywhere in the ring (the tutorial must always have its critter and bugs)
		local s = area.part.Size
		local top = area.part.CFrame * Vector3.new(rng:NextNumber(-s.X / 2, s.X / 2), s.Y / 2, rng:NextNumber(-s.Z / 2, s.Z / 2))
		local hit = groundAt(top.X, top.Z, top.Y, s.Y + 30)
		best = if hit then hit.Position else top - Vector3.new(0, s.Y, 0)
	end
	place(player, area, typ, best)
end

-- an item at a fixed point (each player has their own)
local function spawnPoint(player, pt)
	if not pools[player] then return end
	if pt.typ == "Item" then
		register(player, nil, "Item", weightedPick(itemList).Name, CFrame.new(pt.pos), { point = pt.index, Zone = pt.zone })
	end
end

local function removeAndRespawn(m)
	if not m.Parent then return end -- already gone (and already respawning)
	local player, area, typ, pt = m.owner, m.area, m:GetAttribute("Type"), points[m.point or 0]
	local storm = m:GetAttribute("StormBug") == true -- v167: Fly Storm extra
	local cluster = m.cluster
	local pool = pools[player]
	m:Destroy()
	if not pool then return end
	local function again(fn, ...)
		if pools[player] == pool then fn(player, ...) end -- not if they left (or rejoined with a new pool)
	end
	if pt then
		local r = S.ITEM_RESPAWN
		task.delay(rng:NextNumber(r[1], r[2]), again, spawnPoint, pt)
	elseif cluster then
		if storm and not flyStorm then return end -- v167: storm extras stop coming back when it ends
		local r = if typ == "Item" then S.ITEM_RESPAWN else { S.RESPAWN_MIN, S.RESPAWN_MAX }
		task.delay(rng:NextNumber(r[1], r[2]), again, if typ == "Critter" then spawnCritter else topUp, cluster)
	elseif area then
		if area.tutorial and typ == "Critter" then return end -- 2026-12-17: the tutorial Koi doesn't come back
		task.delay(rng:NextNumber(S.RESPAWN_MIN, S.RESPAWN_MAX), again, spawnOne, area, typ)
	end
end

-- 2026-12-16: the tutorial ring's bugs + critters for a player on tutorial steps 1-4 (data.Tutorial 0-3); cleared once
-- they are past them (things mid-tug finish first; won or lost, they don't come back). Runs on every data change.
local function syncTutorialSpawns(player)
	local pool = pools[player]
	local d = DataService and DataService.Get(player)
	if not (pool and d) then return end
	local need = (d.Tutorial or 0) < TUTORIAL_SPAWN_STEPS
	if need == (pool.tutorial == true) then return end
	pool.tutorial = need or nil
	for _, area in areas do
		if not area.tutorial then continue end
		if need then
			-- 2026-12-17: one Koi, and only while the Koi step is still to do
			if (d.Tutorial or 0) == 0 then spawnOne(player, area, "Critter") end
			for _ = 1, area.settings.Bugs or 0 do spawnOne(player, area, "Bug") end
		else
			for e in table.clone(pool.byArea[area] or {}) do
				if not e.attrs.Busy then e:Destroy() end
			end
		end
	end
end

-- a player's whole pool: every spawn area's clusters, then every fixed point, then the tutorial ring
local function fillPool(player)
	if pools[player] then return end
	local pool = { byId = {}, byArea = {}, nextId = 0, ready = false, out = {}, clusters = {}, critters = {} }
	pools[player] = pool
	local n = 0
	local function step()
		n += 1
		if n % 8 == 0 then task.wait() end -- ~200 clusters per player (each a few spot checks): spread over frames
		return pools[player] == pool and player.Parent ~= nil
	end
	for _, area in areas do
		if area.tutorial then continue end -- 2026-12-16: syncTutorialSpawns fills it (tutorial players only)
		for _ = 1, area.settings.Critters or 0 do
			local cluster = { area = area, pickups = {}, storm = {} }
			table.insert(pool.clusters, cluster)
			spawnCritter(player, cluster)
			if not step() then return end
		end
	end
	for _, pt in points do spawnPoint(player, pt); if not step() then return end end
	if DataService.WaitFor(player) and pools[player] == pool then syncTutorialSpawns(player) end
end

-- v167 Fly Storm (WeatherConfig.Events.FlyStorm): 2026-12-16: ExtraBugs x PICKUPS_PER_CRITTER storm bugs round every
-- critter of this player's (2 + 2 = 4 per critter in a storm; none on the tutorial ring)
function YoinkService.AddStormBugs(player)
	local pool = pools[player]
	if not pool then return end
	for i, cluster in pool.clusters do
		if not flyStorm or pools[player] ~= pool then return end
		topUp(player, cluster)
		if i % 10 == 0 then task.wait() end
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
-- 2026-12-17 remake (owner: "capture an epic koi ... then catch one bug"): Koi, then ONE bug, which also skips the old
-- "5 more bugs" step 2 (kept at 1 bug so a save that was on it finishes with the next bug)
local STEP_GOALS = { [0] = { "Critter", 1 }, [1] = { "Bug", 1 }, [2] = { "Bug", 1 } }
local function advanceTutorial(d, event)
	local goal = STEP_GOALS[d.Tutorial]
	if not goal or goal[1] ~= event then return end
	d.TutorialProgress += 1
	if d.TutorialProgress >= goal[2] then
		d.Tutorial += 1
		d.TutorialProgress = 0
		if d.Tutorial == 2 then d.Tutorial = 3 end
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
local FIRST_LUCK_MIN_ONE_IN = 5000 -- 2026-12-17 (owner: "rarer then 1/5000"): the first Koi is MORE than "1 in 5000"
-- (v163j: 750). firstKoiRoll picks a random size from FIRST_LUCK_SIZES, then a random mutation from the ones that put the
-- whole catch (Koi x size x mutation) above FIRST_LUCK_MIN_ONE_IN and at most FIRST_LUCK_MAX_ONE_IN
local FIRST_LUCK_MAX_ONE_IN = 60000 -- so the starter Koi isn't an endgame earner
local FIRST_LUCK_SIZES = { "Big", "Large", "Huge", "Giant" } -- big enough to see it is special
-- 2026-12-17: the tutorial Koi's coins/s in the pond, whatever its mutation (about 2x the best Garden Common)
local FIRST_LUCK_RATE = { Big = 8, Large = 9.5, Huge = 11, Giant = 12 }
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

---------------------------------------------------------------- 2026-12-17 move check (playtest Breaker #2)
-- The client owns its character, so a cheat can teleport next to a critter and yoink it. The server samples every
-- player's root every MOVE_SAMPLE s; a move faster than walking (x1.6 + a margin), a fling, a fall or a grapple slide
-- allow is "implausible" and blocks yoinks (and anything that asks MovePlausible) until MOVE_STABLE s pass with no
-- other jump. Lenient on purpose: lag spikes and the client's own FallGuard put-back only cost a second.
-- Server teleports (portals, gate send-backs, grapple landings) call YoinkService.TrustMove(player) right after the
-- PivotTo so they never count.
local MOVE_SAMPLE = 0.25
local MOVE_STABLE = 1.0
local MOVE_FLAT_MULT, MOVE_FLAT_ADD = 1.6, 45 -- studs/s: walk x 1.6 + 45 (Speedy Fly, jumps, grapple slides fit)
local MOVE_UP, MOVE_DOWN = 160, 400 -- studs/s up (trampolines, Super Hop) and down (falls)
local MOVE_SLOP = 6 -- studs, any sample (replication jitter)
local moveLast = {} -- [player] = { pos, t }
local moveBlockUntil = {} -- [player] = os.clock()
local moveLogAt = {} -- [player] = os.clock() of the last warn (one per 5 s)
local walkFor -- (defined below)
function YoinkService.TrustMove(player)
	local root = characterRoot(player)
	moveLast[player] = if root then { pos = root.Position, t = os.clock() } else nil
	moveBlockUntil[player] = nil
end
function YoinkService.MovePlausible(player): boolean
	return os.clock() >= (moveBlockUntil[player] or 0)
end
local function moveSample(player)
	local root = characterRoot(player)
	if not root then moveLast[player] = nil; return end
	local now, pos = os.clock(), root.Position
	local last = moveLast[player]
	moveLast[player] = { pos = pos, t = now }
	if not last then return end
	local dt = math.max(now - last.t, 1 / 60)
	local d = pos - last.pos
	local flat = Vector3.new(d.X, 0, d.Z).Magnitude
	local okFlat = flat <= ((walkFor and walkFor(player) or 32) * MOVE_FLAT_MULT + MOVE_FLAT_ADD) * dt + MOVE_SLOP
	local okY = d.Y <= MOVE_UP * dt + MOVE_SLOP and -d.Y <= MOVE_DOWN * dt + MOVE_SLOP
	if okFlat and okY then return end
	moveBlockUntil[player] = now + MOVE_STABLE
	if now - (moveLogAt[player] or 0) > 5 then
		moveLogAt[player] = now
		warn(string.format("[YoinkService] move check: %s moved %.0f studs (%.0f flat, %.0f up) in %.2f s; yoinks wait %.1f s",
			player.Name, d.Magnitude, flat, d.Y, dt, MOVE_STABLE))
	end
end
local moveRejects = {} -- [player] = count, for the log
local function moveRejected(player, what: string): boolean
	if YoinkService.MovePlausible(player) then return false end
	moveRejects[player] = (moveRejects[player] or 0) + 1
	if moveRejects[player] <= 3 or moveRejects[player] % 20 == 0 then
		warn("[YoinkService] move check: refused " .. what .. " for " .. player.Name .. " (x" .. moveRejects[player] .. ")")
	end
	return true
end

-- item buffs (luck is saved in data.BoostsLeft since 2026-12-22, the rest lasts seconds). [player] = { luck = clock, speed = clock, magnet = clock }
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
function walkFor(player): number
	local d = DataService.Get(player)
	local base = if d then Econ.StatValue(d, "HopSpeed") else 32 -- 2026-12-15: 2x speed (was 16)
	return base * (if active(player, "speed") then Config.SPEEDY_FLY_MULT else 1)
end
local function jumpFor(player): number
	local d = DataService.Get(player)
	return if d then Econ.StatValue(d, "JumpPower") else 3.6 -- 2026-12-15: jump halved (was 7.2)
end
-- mutation luck: tongue, evolution, Lucky Clover, passes, worn skins
local function luckMult(player, d): number
	return Econ.TongueLuck(d.TongueLevel) * Econ.EvolutionLuck(d.Evolution) * (if active(player, "luck") then Config.LUCKY_CLOVER_MULT else 1)
		* Econ.TongueAmountLuck(d.Tongue) -- 2026-12-15: your tongue = luck (replaced the old Strength luck)
		* (if Econ.HasPass(d, "x2Luck") then 2 else 1) -- v163b: x2 Luck pass (ShopConfig.LUCK_PASS_MULT)
		* Econ.DexSetMult(d) -- v163h: +5% per finished Frogedex island set
		* Weather.LuckMult(weatherNow()) -- v167: Rain / Snow x1.5
		* SkinBuffs.Luck(d) -- 2026-12-16: worn frog + tongue skin (1 + frog + tongue)
end

-- Pity (EconomyConfig.Pity): after N catches without a Rare (or better), the next catch is upgraded to a
-- Rare from the same zone ("a rare one was hiding!"). Same for Epic and Legendary.
local rarityRank = {}
for i, r in Config.RARITY_ORDER do rarityRank[r] = i end
local function applyPity(d, kind, zone)
	d.Pity = d.Pity or {}
	-- (2026-12-22: by BASE tier, the shown names move up every 2 islands: YoinkConfig.ShiftRarity)
	local rank = rarityRank[Config.Critters[kind].BaseRarity or Config.Critters[kind].Rarity] or 1
	local upgraded
	for _, r in { "Legendary", "Epic", "Rare" } do
		d.Pity[r] = (d.Pity[r] or 0) + 1
		if not upgraded and rank < rarityRank[r] and d.Pity[r] >= Econ.Pity[r] then
			local options = {}
			for name, c in Config.Critters do
				if c.Zone == zone and (c.BaseRarity or c.Rarity) == r then table.insert(options, name) end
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

-- 2026-12-17: the tutorial Koi's size and mutation (see FIRST_LUCK_MIN_ONE_IN): { size = <Sizes entry>, mutation = <Mutations entry> }
local function firstKoiRoll(kind)
	local speciesOneIn = Config.CritterOneIn(kind)
	local sizeName = FIRST_LUCK_SIZES[rng:NextInteger(1, #FIRST_LUCK_SIZES)] -- every size equally likely
	local fits, all = {}, {}
	for _, name in FIRST_LUCK_SIZES do
		local size = Config.Size(name)
		if not size then continue end
		local base = speciesOneIn * (if size.Mult > 1 then size.OneIn else 1)
		for _, mu in Config.Mutations do
			local total = base * mu.OneIn
			if total > FIRST_LUCK_MIN_ONE_IN and total <= FIRST_LUCK_MAX_ONE_IN then
				local o = { size = size, mutation = mu }
				table.insert(all, o)
				if name == sizeName then table.insert(fits, o) end
			end
		end
	end
	if #fits == 0 then fits = all end
	return if #fits > 0 then fits[rng:NextInteger(1, #fits)] else nil -- then any mutation that fits that size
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
	-- luck: Large / Huge are more likely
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
	-- 2026-12-17: the tutorial Koi (forced mutation + the 5000 floor): a random size and mutation, rarer than 1 in 5000
	if forceMutation and minOneIn and minOneIn >= FIRST_LUCK_MIN_ONE_IN then
		local pick = firstKoiRoll(kind)
		if pick then size, mutation = pick.size, pick.mutation end
	end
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

-- 2026-12-22 (owner: "One in 10 times you open an egg, have the egg reroll to a rarer mutation to add surprise"): after
-- the normal roll, 1 egg in REROLL_ONE_IN rerolls its mutation to a strictly rarer one (weighted like the normal roll,
-- 1/OneIn; none when it already has the rarest). catch.Reroll keeps what the egg shows first (HatchShow plays the
-- reroll); pond income, odds, Luckiest Catch and the global banner all use the final one.
-- Studio only: ServerStorage attributes DevForceReroll = true (every egg rerolls), DevForceOdds = N (shown "1 in N",
-- to test the boss frogs; such catches skip the leaderboard and the global banner).
local REROLL_ONE_IN = 10
local function eggSurprise(catch)
	if type(catch) ~= "table" or catch.Type ~= "Critter" then return catch end
	local SS = game:GetService("ServerStorage")
	local studio = game:GetService("RunService"):IsStudio()
	if rng:NextInteger(1, REROLL_ONE_IN) == 1 or (studio and SS:GetAttribute("DevForceReroll") == true) then
		local from = if catch.Mutation then (Config.MutationRank[catch.Mutation] or 0) else 0
		local pool, total = {}, 0
		for _, mu in Config.Mutations do
			if (mu.Rank or 0) > from then table.insert(pool, mu); total += 1 / mu.OneIn end
		end
		if total > 0 then
			local x = rng:NextNumber() * total
			local pick = pool[#pool]
			for _, mu in pool do
				x -= 1 / mu.OneIn
				if x <= 0 then pick = mu; break end
			end
			local old = Config.Mutation(catch.Mutation)
			catch.Reroll = { Mutation = catch.Mutation, OneIn = catch.OneIn, TotalOneIn = catch.TotalOneIn, Rate = catch.Rate }
			catch.TotalOneIn = catch.TotalOneIn / (if old then old.OneIn else 1) * pick.OneIn
			if catch.Rate then catch.Rate = math.floor(catch.Rate * pick.Mult / (if old then old.Mult else 1) * 10 + 0.5) / 10 end
			catch.Mutation, catch.MutationColor, catch.OneIn = pick.Name, pick.Color, pick.OneIn
		end
	end
	local force = studio and tonumber(SS:GetAttribute("DevForceOdds"))
	if force and force > 0 then catch.TotalOneIn = force; catch.DevForced = true end
	return catch
end

local remotes -- set in Start

-- session 33: Daily Quests count catches (ShopService listens on ServerStorage.QuestProgress)
local function questProgress(player, kind, info)
	local ev = game:GetService("ServerStorage"):FindFirstChild("QuestProgress")
	if ev then ev:Fire(player, kind, info) end
end

local catchBug, useItem -- defined below (endTug wins any kind of thing)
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
				if rarityRank[Config.Critters[kind].BaseRarity or Config.Critters[kind].Rarity] < rarityRank.Rare then
					local options = {}
					for name, c in Config.Critters do
						if c.Zone == zone and (c.BaseRarity or c.Rarity) == "Rare" then table.insert(options, name) end
					end
					if #options > 0 then kind = options[rng:NextInteger(1, #options)] end
				end
			end
			catch = rollCatch(kind, s.perfect, zone, luck, Econ.LuckSizeBonus(luck), firstLuck,
				if firstLuck then FIRST_LUCK_MIN_ONE_IN else nil)
			-- 2026-12-15: caught up a climb ledge = +10% coins/s per ledge (ClimbConfig.CoinMult)
			local ledge = m:GetAttribute("ClimbTier")
			if ledge and catch.Rate then
				catch.Rate = math.floor(catch.Rate * Climb.CoinMult(ledge) * 10 + 0.5) / 10
				catch.ClimbTier = ledge
			end
			-- 2026-12-17 (playtest: the tutorial Koi made 84-100 coins/s, 30x any early catch): it keeps its rare size,
			-- mutation and "1 in N", but its pond income is pinned (FIRST_LUCK_RATE by size), it is marked FirstLuck
			-- and favourited, so SELL ALL keeps it. Older saves keep whatever their Koi had.
			if firstLuck then
				catch.Rate = FIRST_LUCK_RATE[catch.Size] or FIRST_LUCK_RATE.Big
				catch.FirstLuck = true
				catch.Favorite = true
			end
			if not firstLuck then catch = eggSurprise(catch) end -- 2026-12-22: 1 egg in 10 rerolls to a rarer mutation
			catch.Kind = kind
			catch.Lucky = lucky or nil
			d.Inventory = d.Inventory or {}
			table.insert(d.Inventory, catch)
			invOver = #d.Inventory > Econ.INVENTORY_SLOTS
			if not d.Frogedex[kind] then newKind = kind end
			d.Frogedex[kind] = true
			-- Luckiest Catch leaderboard: the rarest thing you ever caught
			if (catch.TotalOneIn or 0) > (d.BestCatchOneIn or 0) and not catch.DevForced then
				d.BestCatchOneIn = math.floor(catch.TotalOneIn)
				d.BestCatchName = (if catch.Mutation then catch.Mutation .. " " else "") .. (catch.Size or "") .. " " .. kind
			end
			advanceTutorial(d, "Critter")
		end, "FirstKoi")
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
		-- it got away; someone else can try. 2026-12-16: a tutorial-ring one whose player is past those steps just goes
		local pool = pools[player]
		if m.area and m.area.tutorial and not (pool and pool.tutorial) then m:Destroy() else m:SetAttribute("Busy", nil) end
	end
	-- 2026-12-17: a lost tutorial tug (only by the 60 s timeout or walking off) tells the client to say "Try again!"
	if not won and s.tutorial then catch = { Retry = true } end
	remotes.TugEnd:FireClient(player, won, catch)
	-- 2026-12-15 global rare-catch banner: a critter at 1 in 7.5M+ (catch.TotalOneIn, the reveal's final odds) is
	-- announced to every server (RareCatchService checks the threshold, YoinkConfig.GLOBAL_ANNOUNCE_ONE_IN)
	if won and type(catch) == "table" and catch.Type == "Critter" and not catch.Full and not catch.DevForced then
		local ok, RareCatch = pcall(require, script.Parent:FindFirstChild("RareCatchService"))
		if ok and RareCatch then task.spawn(RareCatch.Announce, player, catch) end
	end
end

---------------------------------------------------------------- bugs and items (won tugs)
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
	end, "GoldenFly")
	if firstLuck then
		task.delay(0.8, luckyRain, player, "GOLDEN FLY! +" .. FIRST_LUCK_COINS .. " COINS")
	end
	if auto then remotes.YoinkFx:FireAllClients(player, target:GetPivot().Position, gain) end
	questProgress(player, "Bug")
	task.delay(Config.TONGUE_OUT, removeAndRespawn, target) -- let the tongue reach it first
	return gain, kind
end

-- 2026-12-22 (owner: "make it so that bought things like 2x stay when leaving"): x2 Luck and your own Fly Swarm keep their
-- seconds left in data.BoostsLeft (written every second and at every change). They wait while you are away and go on when
-- you are back. A Fly Swarm belongs to its buyer: the server's time is the sum of what the players in it have left.
local boostsBack = {} -- [player] = true once the saved time runs again
local function luckLeft(player): number
	local b = buffs[player]
	return math.max(0, (b and b.luck or 0) - os.clock())
end
local function syncSwarm()
	local total = 0
	for _, p in Players:GetPlayers() do
		local d = DataService.Get(p)
		if d and d.BoostsLeft then total += d.BoostsLeft.swarm or 0 end
	end
	local now = workspace:GetServerTimeNow()
	local cur = math.max(0, (workspace:GetAttribute("SwarmUntil") or 0) - now)
	if math.abs(cur - total) > 1.5 or (total == 0 and cur > 0) then
		workspace:SetAttribute("SwarmUntil", if total > 0 then now + total else 0)
	end
end
local extend
local function restoreBoosts(player)
	local d = DataService.Get(player)
	if boostsBack[player] or not d or not player.Parent then return end
	boostsBack[player] = true
	d.BoostsLeft = d.BoostsLeft or { luck = 0, swarm = 0 }
	local left = tonumber(d.BoostsLeft.luck) or 0
	if left > 0 then extend(player, "luck", left) end
	syncSwarm()
end
local function boostTick(dt: number)
	local ticked = false
	for _, p in Players:GetPlayers() do
		local d = DataService.Get(p)
		if not d then continue end
		restoreBoosts(p)
		d.BoostsLeft.luck = math.floor(luckLeft(p))
		if not ticked and (d.BoostsLeft.swarm or 0) > 0 then -- one swarm runs at a time, the next waits
			ticked = true
			d.BoostsLeft.swarm = math.max(0, d.BoostsLeft.swarm - dt)
		end
	end
	syncSwarm()
end
function YoinkService.AddSwarm(player, seconds: number)
	restoreBoosts(player)
	DataService.Update(player, function(d) d.BoostsLeft.swarm = (d.BoostsLeft.swarm or 0) + seconds end)
	syncSwarm()
end

function extend(player, key, seconds)
	if key == "luck" then restoreBoosts(player) end -- (the saved time first, then the new)
	local b = buffOf(player)
	b[key] = math.max(b[key] or 0, os.clock()) + seconds
	-- for the HUD: server time when it runs out (LuckUntil, SpeedUntil, MagnetUntil)
	player:SetAttribute(string.upper(key:sub(1, 1)) .. key:sub(2) .. "Until", workspace:GetServerTimeNow() + (b[key] - os.clock()))
	local d = key == "luck" and DataService.Get(player)
	if d and d.BoostsLeft then d.BoostsLeft.luck = math.floor(luckLeft(player)) end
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
		DataService.Update(player, function(d) d.Coins += coins end, "CoinBag")
		return "💰 +" .. Econ.Short(coins) .. " coins", info.Color
	end
	return info.Emoji .. " " .. info.Display .. "!", info.Color
end

local RARITY_COLOR = Config.RARITY_COLORS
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
-- a rolled critter (not given yet). forceMutation = "Rainbow" for the Rainbow Jar
function YoinkService.MakeCritter(player, kind: string, zone: number, forceMutation: string?)
	local d = DataService.Get(player)
	local lm = if d then luckMult(player, d) else 1
	local c = rollCatch(kind, false, zone, lm, if d then Econ.LuckSizeBonus(lm) else 0)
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

-- 2026-12-17 playtest fixes. Bug tugs by rarity (EconomyConfig.TugRule curves: Seconds at Rate taps/s, Hold = the
-- tapping speed that only holds it even): Common 1.6 s / ~6 taps, Uncommon 1.9 s / ~8 taps, then a bit more per tier.
local BUG_TUG = {
	Common = { Seconds = 1.6, Rate = 4, Hold = 1 },
	Uncommon = { Seconds = 1.9, Rate = 4, Hold = 1.2 },
	Rare = { Seconds = 2.4, Rate = 4.5, Hold = 1.5 },
	Epic = { Seconds = 2.8, Rate = 5, Hold = 1.8 },
	Legendary = { Seconds = 3.2, Rate = 5, Hold = 2 },
	Mythic = { Seconds = 3, Rate = 5, Hold = 2 },
}
local TUTORIAL_KOI_TAPS, TUTORIAL_BUG_TAPS = 11, 6 -- no pull-back while learning: this many taps win, at any speed
local PERFECT_LAG_EARLY, PERFECT_LAG_LATE = 0.12, 0.05 -- s of server-time slack round the estimated click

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
	if moveRejected(player, "a yoink") then return { ok = false, reason = "moving" } end -- 2026-12-17 move check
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

	-- critters: Perfect Yoink if the click landed in the ring's green window.
	-- 2026-12-17 (playtest Breaker #7): judged on SERVER time. The click happened about half a round trip ago
	-- (GetNetworkPing is the round trip); the ring counts as green if it was green at any moment from PERFECT_LAG_EARLY
	-- before that to PERFECT_LAG_LATE after it. The client's own stamp is no longer trusted (`stamp` is ignored).
	local perfect = false
	if typ == "Critter" then
		local clickAt = workspace:GetServerTimeNow() - player:GetNetworkPing() * 0.5
		for k = 0, 4 do
			local phase = Config.RingPhase(clickAt - PERFECT_LAG_EARLY + (PERFECT_LAG_EARLY + PERFECT_LAG_LATE) * k / 4)
			if phase >= Config.RING_PERFECT_FROM and phase <= Config.RING_PERFECT_TO then perfect = true; break end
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
	else
		local c = Config.Critters[kind]
		seconds, rarity, oneIn, emoji, name = Config.TugByRarity[c.BaseRarity or c.Rarity], c.Rarity, Config.CritterOneIn(kind), c.Emoji, kind
	end
	-- 2026-12-15 (owner: tap rapidly, harder per rarity): critters fight by their rarity's curve, bugs and
	-- power-ups by the easy curve over their own seconds (EconomyConfig.TugCurves / TugRule)
	-- (2026-12-22: critters by their BASE tier, so the new tier names fight like before)
	local curve = if typ == "Bug" or typ == "Item" then Econ.TugCurve(nil, seconds or 4)
		else Econ.TugCurve(Config.Critters[kind].BaseRarity or rarity)
	-- 2026-12-17 (playtest: "5-6 s of fast tapping for a +3 Fly"): bugs pull by BUG_TUG (Common/Uncommon ~1.5-2 s,
	-- about 5-8 taps; rarer a bit more). Power-ups and critters keep their curves.
	if typ == "Bug" then curve = BUG_TUG[rarity or "Common"] or BUG_TUG.Mythic end
	local tapPower, drain = Econ.TugRule(curve, Config.TUG_START, data.TongueLevel)
	local timeout = curve.Seconds * 3 + 5
	-- 2026-12-17 tutorial (playtest: the first Koi got away from slow tappers, twice): while Tutorial == 0 (the Koi)
	-- and 1 (the first bug) nothing pulls back and a fixed number of taps wins, at any speed
	local tut = data.Tutorial or 0
	if (typ == "Critter" and tut == 0) or (typ == "Bug" and tut == 1) then
		local taps = if typ == "Critter" then TUTORIAL_KOI_TAPS else TUTORIAL_BUG_TAPS
		tapPower, drain = (1 - Config.TUG_START) / taps + 0.001, 0
		curve = { Seconds = taps / 4, Rate = 4, Hold = 0 }
		timeout = 60
	end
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
		timeout = timeout,
		tutorial = drain == 0 and not honey or nil, -- (a lost tutorial tug says "Try again! Tap fast!")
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

	-- session 36: first-minute luck (see FIRST_LUCK_SECONDS) and the friend bonus
	local rain = remotes:FindFirstChild("LuckyRain") or Instance.new("RemoteEvent")
	rain.Name = "LuckyRain"
	rain.Parent = remotes
	local function welcomeLuck(plr)
		local d = DataService.WaitFor(plr)
		if d and d.Tutorial == 0 and plr.Parent then
			restoreBoosts(plr)
			local more = FIRST_LUCK_SECONDS - luckLeft(plr) -- (rejoining does not pile it up)
			if more <= 0 then return end
			extend(plr, "luck", more)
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
		moveLast[plr], moveBlockUntil[plr], moveLogAt[plr], moveRejects[plr] = nil, nil, nil, nil -- 2026-12-17 move check
		bugsSinceGolden[plr] = nil
		buffs[plr] = nil
		boostsBack[plr] = nil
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
					if #pulls < 3 and os.clock() - (mp_last[plr] or 0) >= MAGNET_EVERY and YoinkService.MovePlausible(plr) then -- (2026-12-17 move check)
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
				if root and pdata and auto and not active(plr, "magnet") and not tugs[plr] and YoinkService.MovePlausible(plr)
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

	task.spawn(function() -- saved boosts (BoostsLeft)
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			boostTick(now - last)
			last = now
		end
	end)

	-- 2026-12-17 move check: sample every player's root every MOVE_SAMPLE s (see moveSample); a new character starts clean
	local moveAcc = 0
	RunService.Heartbeat:Connect(function(dt)
		moveAcc += dt
		if moveAcc < MOVE_SAMPLE then return end
		moveAcc = 0
		for _, p in Players:GetPlayers() do moveSample(p) end
	end)
	local function trustOnSpawn(p)
		p.CharacterAdded:Connect(function() moveLast[p] = nil; moveBlockUntil[p] = nil end)
	end
	Players.PlayerAdded:Connect(trustOnSpawn)
	for _, p in Players:GetPlayers() do trustOnSpawn(p) end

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
			local tutorial = d:GetAttribute("Tutorial") == true
			local settings = if tutorial then Config.Spawning.Tutorial else Config.Spawning.Default
			local area = { part = d, settings = settings, tutorial = tutorial or nil }
			table.insert(areas, area)
		end
	end
	-- 2026-12-17: thinner ground floors on the Garden and the islands (Config.Spawning.GROUND_THIN)
	do
		local thin, from = Config.Spawning.GROUND_THIN, Config.Spawning.GROUND_THIN_FROM or math.huge
		local byZone = {}
		for _, a in areas do
			local zone = a.part:GetAttribute("Zone") or 1
			if not a.tutorial and zone >= from then
				byZone[zone] = byZone[zone] or {}
				table.insert(byZone[zone], a)
			end
		end
		if type(thin) == "table" and #thin > 0 then
			for _, list in byZone do
				table.sort(list, function(x, y) return x.part.Name < y.part.Name end)
				for i, a in list do
					local s = table.clone(a.settings)
					s.Critters = thin[(i - 1) % #thin + 1]
					a.settings = s
				end
			end
		end
	end
	-- 2026-12-16: the Lily Marsh areas (Zone 1) spawn on the lake ring round the start island, one slice each
	local isl = islandInfo()
	if isl then
		local shore = {}
		for _, a in areas do
			if not a.tutorial and (a.part:GetAttribute("Zone") or 1) == 1 then table.insert(shore, a) end
		end
		for _, a in shore do
			local p = a.part.Position - isl.center
			a.shoreAngle, a.shoreHalf = math.atan2(p.Z, p.X), math.pi / #shore
		end
	else
		warn("[YoinkService] Map.Island.Ground.Floor not found: Lily Marsh areas spawn in their own boxes")
	end

	-- 2026-12-15: climb hill spawn boxes (ClimbConfig: Map.Zone2_Garden.ClimbHill.SpawnAreas.Tier0..N)
	for _, sa in Climb.SpawnAreas() do
		local d = sa.part
		d.Transparency, d.CanCollide, d.CanQuery, d.CanTouch = 1, false, false, false
		if not d:GetAttribute("Zone") then d:SetAttribute("Zone", sa.zone) end
		local settings = Climb.SpawnSettings(sa.tier, sa.top)
		local footN = if sa.tier <= 0 then (Config.Spawning.FOOT_CRITTERS or {})[d:GetAttribute("Zone")] else nil
		if footN then
			settings = table.clone(settings)
			settings.Critters = footN
		end
		local area = { part = d, settings = settings, climbTier = if sa.tier > 0 then sa.tier else nil, climbTop = sa.top, climbHill = sa.hill }
		table.insert(areas, area)
		-- 2026-12-15: spawned per player (fillPool uses area.settings; 2026-12-16: Critters only, ClimbConfig Bugs unused)
	end
	for _, a in areas do a.gap = areaGap(a) end -- 2026-12-16: critter spacing per area
	-- 2026-12-16: an area with no good spot left (all near a portal / shop / props) lends its critter to another area of
	-- the same island (same zone, not a climb ledge or the tutorial ring)
	for _, a in areas do
		if a.tutorial then continue end
		if a.climbTop then
			-- 2026-12-21: a climb ledge with no clear ground (the Desert's ledges 1 + 2 are ~10 studs deep, all of it
			-- against the jump guard or the next cliff) lends its critter to another ledge of the same hill
			if a.climbTier then
				a.siblings = {}
				for _, b in areas do
					if b ~= a and b.climbTier and b.climbHill == a.climbHill then table.insert(a.siblings, b) end
				end
			end
			continue
		end
		a.siblings = {}
		for _, b in areas do
			if b ~= a and not b.tutorial and not b.climbTop and (b.part:GetAttribute("Zone") or 1) == (a.part:GetAttribute("Zone") or 1) then
				table.insert(a.siblings, b)
			end
		end
	end

	-- fixed points: ItemSpawn parts (2026-12-16: DecorSpawn / BloomPoint went with decor)
	local function zoneOf(inst)
		local z = inst:FindFirstAncestorWhichIsA("Folder") or inst.Parent
		while z and z ~= workspace do
			local n = tonumber(z.Name:match("^Zone(%d+)_"))
			if n then return n end
			z = z.Parent
		end
		return 1
	end
	local function addPoint(pos, typ, zone)
		if inNoSpawn(pos) then return end
		local pt = { index = #points + 1, pos = pos, typ = typ, zone = zone }
		local lk, lh = Climb.StandLedge(pos) -- 2026-12-15: an item point up on a climb ledge
		if lk > 0 then pt.ledge, pt.hill = lk, lh end
		points[pt.index] = pt -- spawned per player (fillPool)
	end
	for _, d in workspace.Map:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "ItemSpawn" then
			d.Transparency = 1
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			addPoint(d.Position, "Item", zoneOf(d))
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
	-- 2026-12-16: the tutorial ring follows data.Tutorial (fills on steps 1-4, clears after; /newplayer, DevSetData too)
	DataService.Changed.Event:Connect(function(p)
		if pools[p] then syncTutorialSpawns(p) end
	end)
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
			elseif op == "audit" then -- 2026-12-16: ("audit", name) = spawn rule check for one player's pool
				local pool = pools[who(a)]
				if not pool then return nil end
				local out = { areas = {}, minCritterGap = math.huge, maxPickupDist = 0, orphanPickups = 0, onIsland = 0,
					inKeepClear = 0, nearObject = 0, maxPickupsPerCritter = 0, belowAreaGap = 0 }
				for area, set in pool.byArea do
					local c = { gap = math.floor(area.gap or 0) }
					for e in set do c[e.attrs.Type] = (c[e.attrs.Type] or 0) + 1 end
					out.areas[area.part:GetFullName():gsub("^Workspace%.Map%.", "")] = c
				end
				local isl = islandInfo()
				for _, e in pool.byId do
					if e.point then continue end
					local p = e.cf.Position
					if isl and not (e.area and e.area.tutorial) and Vector3.new(p.X - isl.center.X, 0, p.Z - isl.center.Z).Magnitude < isl.r + 11 and p.Y < 30 then out.onIsland += 1 end
					if inNoSpawn(Vector3.new(p.X, p.Y, p.Z)) then out.inKeepClear += 1 end
					local hit = groundAt(p.X, p.Z, p.Y + 1, 20)
					if hit and blockedAt(hit.Position, hit.Instance) then out.nearObject += 1 end
					if hit and insideSolid(hit.Position, hit.Instance) then out.insideSolid = (out.insideSolid or 0) + 1 end -- 2026-12-21
					-- 2026-12-22: a critter's whole body (its size, solid parts + rock meshes) in rock / a wall
					if hit and e.attrs.Type == "Critter" then
						local f = critterFit(e.attrs.Kind)
						local s = e.scale or 1
						if insideSolid(hit.Position, hit.Instance, { r = f.r * s, h = f.h * s }) then
							out.bodyInRock = (out.bodyInRock or 0) + 1
							out.bodyInRockAt = out.bodyInRockAt or {}
							table.insert(out.bodyInRockAt, string.format("%s %.0f,%.0f,%.0f", e.attrs.Kind, p.X, p.Y, p.Z))
						end
					end
					-- 2026-12-16: by a ledge's open edge (climb ledges only)
					if hit and e.area and e.area.climbTier and nearLedgeEdge(hit.Position) then out.nearLedgeEdge = (out.nearLedgeEdge or 0) + 1 end
					if e.attrs.Type == "Critter" and e.cluster then
						local n = count(e.cluster.pickups) + count(e.cluster.storm)
						out.maxPickupsPerCritter = math.max(out.maxPickupsPerCritter, n)
						for o in pool.critters do
							if o ~= e then
								local d = (o.cf.Position - p).Magnitude
								out.minCritterGap = math.min(out.minCritterGap, d)
								if d < (e.area.gap or 0) - 0.01 then out.belowAreaGap += 1 end
							end
						end
					elseif e.cluster then
						local c = e.cluster.critter
						if c then
							local d = Vector3.new(c.cf.Position.X - p.X, 0, c.cf.Position.Z - p.Z).Magnitude
							out.maxPickupDist = math.max(out.maxPickupDist, d)
						else
							out.orphanPickups += 1
						end
					end
				end
				out.belowAreaGap /= 2 -- each pair counted twice
				return out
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
