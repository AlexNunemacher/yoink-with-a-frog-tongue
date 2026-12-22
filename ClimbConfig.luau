--[[
	ClimbConfig (ReplicatedStorage.ClimbConfig, ModuleScript, shared)
	2026-12-15 (owner): "let's further involve the tongue mechanic ... you need to climb the elevation increases by
	clicking with your tongue like you're capturing a critter ... then you'll grapple up with your tongue and then climb
	up to a platform. And on this area, there'll be rarer spawns of critters ... Have it be 4 or 5 times you have to
	move up an elevation per island. If you fail, it'll stop and keep you at your current level."
	Numbers + the hill finder for the GRAPPLE climb (GrappleService on the server, GrappleClient on the client,
	tier spawns in YoinkService). Change balance here, not in the scripts.

	A climb hill (Garden: Workspace.Map.Zone2_Garden.ClimbHill; test rig: Workspace._GrappleTest) holds:
	  Tiers.Tier1..TierN        the platforms (BasePart or Model; optional child BasePart "Zone" = exact volume)
	  Grapples.Grapple_k        Anchor (BasePart at the cliff-top outcrop/branch the tongue latches onto),
	                            Landing (BasePart on platform k where you land), optional Start (or Base: where you stand below;
	                            otherwise found by a ray down from 5 studs in front of the Anchor)
	  SpawnAreas.Tier0..TierN   spawn boxes (Tier0 = the hill foot, normal zone odds; TierK = the ClimbOdds below)
	Grapple_k takes you from tier k-1 up to tier k. N = how many Grapple_k in a row have an Anchor and a Landing.
	Attribute "Zone" on the hill (default from Hills below) sets the island.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local YoinkConfig = require(ReplicatedStorage:WaitForChild("YoinkConfig"))

local ClimbConfig = {}

-- where the hills live: one data module per island in ReplicatedStorage.ClimbHills (2026-12-16, owner: "Adjust each
-- island to follow the pathing in the garden ... have the same number of hills as the garden, the same rarity").
-- A module returns { Name, Zone, Enabled, Art = path of the hill folder from workspace, JumpGuard = path of its invisible
-- guard walls, FootLabel?, Odds?, TopOdds?, Layout, Grapples, Tiers, SpawnAreas } (schema + island-agent brief: vault
-- note Systems/Island Climb Hills). The game still reads each hill from the MAP (Art: Grapples / Tiers / SpawnAreas /
-- Colliders / HillMesh) exactly as before; ServerStorage.ClimbHillTools.Build writes those markers from the module and
-- ClimbHillTools.Validate checks them. The module adds the island, the foot sign text, the guard walls (sight rule) and
-- odds overrides. Enabled = false (or no Grapples in its Art folder yet) = skipped. No folder = the Garden only.
ClimbConfig.HILLS_FOLDER = "ClimbHills"
local GARDEN_DEF = { Name = "Garden", Zone = 2, Path = { "Map", "Zone2_Garden", "ClimbHill" },
	JumpGuard = { "Map", "Zone2_Garden", "ClimbHillJumpGuard" } }
local defCache, defCount = nil, -1
-- every enabled hill module, by zone: { Name, Zone, Path, JumpGuard, FootLabel, Odds, TopOdds, Module = the raw table }
function ClimbConfig.HillDefs(): { any }
	local folder = ReplicatedStorage:FindFirstChild(ClimbConfig.HILLS_FOLDER)
	local mods = if folder then folder:GetChildren() else {}
	if defCache and #mods == defCount then return defCache end
	local list = {}
	if not (folder and folder:FindFirstChild("Garden")) then list = { GARDEN_DEF } end -- (no Garden module = the Garden as before)
	for _, m in mods do
		if not m:IsA("ModuleScript") then continue end
		local ok, d = pcall(require, m)
		if not ok then
			warn("[ClimbConfig] ClimbHills." .. m.Name .. ": " .. tostring(d))
		elseif type(d) == "table" and d.Enabled ~= false and type(d.Zone) == "number" and type(d.Art) == "table" then
			table.insert(list, { Name = d.Name or m.Name, Zone = d.Zone, Path = d.Art, JumpGuard = d.JumpGuard,
				FootLabel = d.FootLabel, Odds = d.Odds, TopOdds = d.TopOdds, Module = d })
		end
	end
	table.sort(list, function(a, b) return a.Zone < b.Zone end)
	defCache, defCount = list, #mods
	ClimbConfig.Hills = list
	return list
end
-- the hill module of island `zone` (nil if it has none or it is off)
function ClimbConfig.HillDef(zone: number): any
	for _, d in ClimbConfig.HillDefs() do
		if d.Zone == zone then return d end
	end
	return nil
end
ClimbConfig.Hills = {} -- = HillDefs() once it has run (kept for old callers)
-- 2026-12-15 islet routes: every Model in Workspace.Map.IsletRoutes is a route "hill" too (Route_<from>_<to>, built
-- by ServerStorage.IsletRouteBuilder; attributes Kind = "Route", FromZone, ToZone, FromName, ToName). Same parts as a
-- hill: Grapples.Grapple_1..3 (Start on the island / islet before, Anchor on the next islet's lip, Landing on it),
-- Tiers.Tier1..3 (an exact "Zone" box per islet). Differences (GrappleService): a miss sets off a rock slide that
-- knocks you back to the start island (3 hits in a row or nothing), a locked destination refuses grapple 1, falling
-- off sends you back to the start island too.
ClimbConfig.ROUTES_FOLDER = { "Map", "IsletRoutes" }
-- 2026-12-16c (owner: "make the rockslide animation longer when falling, have bigger rocks and debrie"): 2.45 s -> 3.8 s,
-- the fall 1.25 -> 2.3 s (the server's slide timer, cooldown and fallback move all follow SlideTime())
ClimbConfig.Slide = {
	Rumble = 0.45, -- the cliff above shakes, dust + first pebbles off the lip
	Shield = 0.45, -- boulders, rocks and debris pour down at you, arms up
	Fall = 2.3, -- a boulder hits: swept off the edge, tumbling down the gap with the debris (another one clips you)
	Land = 0.6, -- back on the start island: thump, dust, stagger
	COOLDOWN = 1, -- extra wait after you're back before you can grapple again
}
-- rocks per wave (GrappleClient): big boulders / medium rocks / small debris + the camera kick on a boulder hit
ClimbConfig.SlideRocks = {
	Trickle = { Big = 0, Mid = 2, Small = 8 }, -- the rumble: off the lip
	Wave = { Big = 3, Mid = 7, Small = 18 }, -- at you (the first boulder hits you as the fall starts)
	Chase = { Big = 1, Mid = 4, Small = 12 }, -- down the gap with you (the boulder clips you mid-fall)
	Others = { Big = 2, Mid = 4, Small = 10 }, -- someone else's rock slide
	Miss = { Big = 1, Mid = 3, Small = 10 }, -- a missed hill ledge (Garden / island hills): down the cliff, you stay
	MAX = 90, -- rocks + debris alive at once (all slides on screen together)
	KICK = 1.1, -- camera shake (studs) when a boulder hits you
}
function ClimbConfig.SlideTime(): number
	local s = ClimbConfig.Slide
	return s.Rumble + s.Shield + s.Fall + s.Land
end
ClimbConfig.ROUTE_FALL = 22 -- on a route, this far under your islet's floor (not grappling) = fell off: back to the start

---------------------------------------------------------------- the grapple check (the Perfect Yoink ring, one shot)
-- Press GRAPPLE! (button / F / gamepad Y) near a cliff's base: a ring shrinks over the Anchor for Time seconds
-- (1.8x -> 0.9x the target, like the Perfect ring). Click / tap / press again while the phase is inside From..To
-- (the ring turns green as it hugs the target) = grapple up. Outside = the tongue slaps the rock, you stay.
-- Higher cliffs: faster ring, smaller window (window seconds: 0.29, 0.23, 0.18, 0.14, 0.12).
-- 2026-12-22 (owner: "make it 1.5x whatever the time you have to grapple right now"): every window 1.5x wider, the
-- late edge (To) kept, From moved earlier. Window seconds now 0.43, 0.34, 0.26, 0.21, 0.19 (was 0.29 ... 0.12).
ClimbConfig.Rings = {
	[1] = { Time = 1.30, From = 0.65, To = 0.98 },
	[2] = { Time = 1.20, From = 0.685, To = 0.97 },
	[3] = { Time = 1.10, From = 0.72, To = 0.96 },
	[4] = { Time = 1.00, From = 0.74, To = 0.95 },
	[5] = { Time = 0.95, From = 0.755, To = 0.95 },
}
function ClimbConfig.Ring(k: number)
	return ClimbConfig.Rings[math.clamp(k, 1, #ClimbConfig.Rings)]
end
ClimbConfig.RING_OVERRUN = 0.2 -- the ring keeps shrinking to phase 1.2, then it counts as a miss
ClimbConfig.MISS_COOLDOWN = 1.5 -- seconds before you can try again after a miss
ClimbConfig.PROMPT_RADIUS = 12 -- GRAPPLE! shows within this many studs (flat) of the grapple's base
ClimbConfig.SERVER_RADIUS = 18 -- the server allows a bit more (lag)
ClimbConfig.LAG_SLACK = 0.3 -- + 2x ping: how old a click stamp may be when it reaches the server

-- the grapple animation (client), seconds; the server lets the frog finish before it checks the landing
ClimbConfig.Anim = {
	LookUp = 0.2, -- turns to the cliff, crouches, looks up
	Shoot = 0.15, -- tongue flies to the Anchor
	Latch = 0.12, -- splat + little wrap, frog winds up
	Yank = 0.5, -- yanked up in an arc as the tongue shortens
	Grab = 0.1, -- hangs at the edge
	PullUp = 0.3, -- pulls itself over the edge
	Hop = 0.25, -- small hop onto the Landing
}
function ClimbConfig.AnimTime(): number
	local a = ClimbConfig.Anim
	return a.LookUp + a.Shoot + a.Latch + a.Yank + a.Grab + a.PullUp + a.Hop
end
-- taller / longer grapples (30-stud cliffs, islet hops): the tongue flight and the yank take longer, the rest stays
-- the same. Scale 1 at a 16-stud cliff, up to 1.8.
function ClimbConfig.AnimScale(g): number
	if not g then return 1 end
	local d = (g.anchor.Position - g.base).Magnitude
	return math.clamp(d / 18, 1, 1.8)
end
function ClimbConfig.AnimTimeFor(g): number
	local a, s = ClimbConfig.Anim, ClimbConfig.AnimScale(g)
	return a.LookUp + (a.Shoot + a.Yank) * s + a.Latch + a.Grab + a.PullUp + a.Hop
end
ClimbConfig.LAND_GRACE = 0.8 -- after AnimTime(+grace) the server puts you on the Landing if you aren't there

---------------------------------------------------------------- tier spawns
-- Owner: "in the first area you can get commons and 1 rarity up from that. Then in the next area you can get rares
-- and 1 rarity up from that, but it's more common to get the rares. And then at the final area, you can get epics,
-- and then you have a lower chance to get legendaries or mythics."
-- Rarity weights (%) per ledge; the species inside a rarity are picked by their YoinkConfig Weight. TopOdds is
-- always the highest ledge (4-ledge hill: 1, 2, 3, Top; 5-ledge hill: 1, 2, 3, 4, Top).
-- A rarity the island doesn't have moves its weight to the closest one it has (the Garden has no Mythic yet:
-- its 10% goes to the Peacock, so the Garden summit is Epic 70 / Legendary 30).
ClimbConfig.Odds = {
	[1] = { Common = 65, Uncommon = 35 },
	[2] = { Rare = 75, Epic = 25 },
	[3] = { Rare = 45, Epic = 50, Legendary = 5 },
	[4] = { Rare = 20, Epic = 70, Legendary = 10 },
}
-- 2026-12-15 (owner: "make legendary spawns be like a 20% chance and mythic spawns be like a 10% chance"): was
-- Epic 82 / Legendary 15 / Mythic 3
-- 2026-12-22 (owner: "change the base chances for the rarest and second rarest rarity to spawn, from 10 and 20 to 20
-- and 30"): was Epic 70 / Legendary 20 / Mythic 10
ClimbConfig.TopOdds = { Epic = 50, Legendary = 30, Mythic = 20 }

-- how much lives on each spawn box (respawns as usual: YoinkConfig.Spawning RESPAWN_MIN..MAX)
-- 2026-12-15 (owner: "have there only be 2 critters on that legendary, epic, mythic plate, and on the rest of the
-- levels have there be 4 critters that spawn, and then maybe like 10 flies or so, and then only like 1 or 2 flies on
-- the top floor"): was Ledge = 3 bugs + 2 critters everywhere
-- 2026-12-16 (owner: "change the number of critters per platform to 3"): every ledge and the summit = 3 critters per
-- player (was Ledge 4 / Top 2), each with its PICKUPS_PER_CRITTER pickups (6 per platform). Climb areas never lend
-- critters to other areas or borrow them (YoinkService: no siblings for climbTop areas). The foot (the Garden floor
-- by the hill, not a platform) stays at 2.
ClimbConfig.Spawning = {
	Foot = { Bugs = 5, Critters = 2, GoldenChance = 0.06 }, -- Tier0 (normal island odds)
	Ledge = { Bugs = 10, Critters = 3, GoldenChance = 0.1 }, -- Tier1..top-1
	Top = { Bugs = 2, Critters = 3, GoldenChance = 0.1 }, -- the summit
}
function ClimbConfig.SpawnSettings(tier: number, top: number?)
	if tier <= 0 then return ClimbConfig.Spawning.Foot end
	return if top and tier >= top then ClimbConfig.Spawning.Top else ClimbConfig.Spawning.Ledge
end

-- climbing pays: a critter caught on ledge k earns +10% coins/s per ledge in your pond (x1.4 at a 4-ledge summit)
ClimbConfig.COIN_BONUS_PER_TIER = 0.1
function ClimbConfig.CoinMult(tier: number?): number
	return 1 + ClimbConfig.COIN_BONUS_PER_TIER * math.max(tier or 0, 0)
end

-- the world signs: only the hill foot
-- 2026-12-15 (owner: "don't say what can spawn there in text. Let that be a mystery"): ledge number only
-- 2026-12-16 (owner: "dont have the ledge 1 text visible"): the "Ledge 1..4" / "Summit" signs are gone (Labels and
-- ClimbConfig.Label removed; GrappleService also deletes any old Ledge sign it finds)
ClimbConfig.FOOT_LABEL = "⛰️ What's up there? Grapple up!"
-- islet route signs (%s = the island the route goes to)
ClimbConfig.ROUTE_FOOT_LABEL = "🏝️ Grapple to the %s! 3 in a row"
-- 2026-12-16 (owner: "dont make the islet text be there"): ROUTE_ISLET_LABEL ("Islet %d / 3") removed, no islet signs

-- the grapple camera (GrappleClient), islet routes and Garden ledges (2026-12-16, owner's ref "2026-12-16 Grapple Camera
-- Angle Ref": wide and pulled back, behind the frog and well off to one side, a bit above; the islet / ledge side-on
-- with its rock face and the air below it in view)
ClimbConfig.Camera = {
	ANGLES = { 50, 40, 60, 30, 70 }, -- degrees the camera swings from straight behind the frog, tried in this order
	PITCH = 6, -- degrees the camera looks down
	MARGIN = 0.78, -- the subjects fill at most this much of the half-view (room round the edges)
	LIFT = 0.06, -- frame this much (of the subjects' height) higher: frog low, sky over the islet
	MIN_DIST = 20, -- studs from the subjects' plane, at least / at most
	MAX_DIST = 150,
	ROUTE_BELOW = 16, -- islet routes: this far under the lip must be in view (the rock slide's fall space)
	FOLLOW = 0.15, -- during the flight the aim drifts this much toward the frog
	SLIDE_FOLLOW = 0.8, -- knocked off by a rock slide: the aim follows you down this much
	IN = 0.6, -- seconds to ease out to the shot
	OUT = 0.6, -- seconds to ease back to your own camera
}

-- 2026-12-16 the island curve (owner: "adjust the mobs that spawn as rare mobs become more common on higher islands"):
-- a ledge's odds row (Odds[k] / TopOdds above) is shifted up on higher islands: each rarity step above the row's
-- lowest rarity is x YoinkConfig.HillShift(zone) likelier (Garden x1 = the rows above exactly; Celestial x1.78), then
-- the row is scaled back to 100. An island module's own Odds / TopOdds are used as they are (no shift).
function ClimbConfig.OddsRow(zone: number, tier: number, top: number): { [string]: number }
	local def = ClimbConfig.HillDef(zone)
	local own = def and (if tier >= top then def.TopOdds else (def.Odds and def.Odds[tier]))
	local src = own or (if tier >= top then ClimbConfig.TopOdds else (ClimbConfig.Odds[tier] or ClimbConfig.TopOdds))
	local shift = if own then 1 else YoinkConfig.HillShift(zone)
	if shift == 1 then return table.clone(src) end
	local order = YoinkConfig.RARITY_ORDER
	local low = math.huge
	for rarity in src do low = math.min(low, table.find(order, rarity) or 1) end
	local out, total = {}, 0
	for rarity, w in src do
		out[rarity] = w * shift ^ ((table.find(order, rarity) or 1) - low)
		total += out[rarity]
	end
	for rarity, w in out do out[rarity] = w / total * 100 end
	return out
end

-- rarity -> weight for ledge `tier` of a hill with `top` ledges on island `zone`, only rarities the island has
local cache = {}
function ClimbConfig.RarityOdds(zone: number, tier: number, top: number)
	local key = zone .. ":" .. tier .. ":" .. top
	if cache[key] then return cache[key] end
	local src = ClimbConfig.OddsRow(zone, tier, top)
	local order = YoinkConfig.RARITY_ORDER
	local has = {}
	for _, c in YoinkConfig.Critters do
		if c.Zone == zone and c.Weight > 0 then has[c.BaseRarity or c.Rarity] = true end -- 2026-12-22: base tiers (the odds rows use them)
	end
	local out = {}
	for rarity, w in src do
		local i = table.find(order, rarity) or 1
		local pick
		for d = 0, #order do -- closest rarity the island has, lower first
			if order[i - d] and has[order[i - d]] then pick = order[i - d] break end
			if order[i + d] and has[order[i + d]] then pick = order[i + d] break end
		end
		if pick then out[pick] = (out[pick] or 0) + w end
	end
	cache[key] = out
	return out
end

-- the critter species for a new spawn on that ledge (YoinkService); also returns its rarity
function ClimbConfig.PickCritter(zone: number, tier: number, top: number, rng: Random?): (string?, string?)
	rng = rng or Random.new()
	local odds = ClimbConfig.RarityOdds(zone, tier, top)
	local total = 0
	for _, w in odds do total += w end
	if total <= 0 then return nil, nil end
	local r = rng:NextNumber() * total
	local rarity
	for _, name in YoinkConfig.RARITY_ORDER do
		local w = odds[name]
		if w then
			rarity = name
			r -= w
			if r <= 0 then break end
		end
	end
	local list, sum = {}, 0
	for name, c in YoinkConfig.Critters do
		if c.Zone == zone and (c.BaseRarity or c.Rarity) == rarity and c.Weight > 0 then
			table.insert(list, name)
			sum += c.Weight
		end
	end
	table.sort(list)
	local x = rng:NextNumber() * sum
	for _, name in list do
		x -= YoinkConfig.Critters[name].Weight
		if x <= 0 then return name, rarity end
	end
	return list[#list], rarity
end

---------------------------------------------------------------- finding the hills (server + client)
local function walk(path)
	local inst = workspace
	for _, n in path do
		inst = inst and inst:FindFirstChild(n)
	end
	return inst
end

-- position + size of a tier/zone volume
local function box(inst: Instance): (CFrame?, Vector3?)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
	if inst:IsA("Model") then return inst:GetBoundingBox() end
	local lo, hi
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			local h = d.Size / 2
			lo = if lo then lo:Min(d.Position - h) else d.Position - h
			hi = if hi then hi:Max(d.Position + h) else d.Position + h
		end
	end
	if not lo then return nil, nil end
	return CFrame.new((lo + hi) / 2), hi - lo
end

local function basePoint(model: Instance, anchor: BasePart, landing: BasePart, explicit: BasePart?): Vector3
	if explicit then return explicit.Position end
	local flat = anchor.Position - landing.Position
	flat = Vector3.new(flat.X, 0, flat.Z)
	local out = if flat.Magnitude > 0.05 then flat.Unit else Vector3.xAxis
	local from = anchor.Position + out * 5
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local inc = { model, workspace.Terrain }
	local map = workspace:FindFirstChild("Map")
	if map then table.insert(inc, map) end
	params.FilterDescendantsInstances = inc
	local hit = workspace:Raycast(from, Vector3.new(0, -250, 0), params)
	return if hit then hit.Position else from - Vector3.new(0, 10, 0)
end

local function read(def): any
	local model = def.Model or walk(def.Path)
	if not model then return nil end
	local grapplesF, tiersF, spawnsF = model:FindFirstChild("Grapples"), model:FindFirstChild("Tiers"), model:FindFirstChild("SpawnAreas")
	if not grapplesF then return nil end
	local kind = model:GetAttribute("Kind") or "Hill"
	local hill = { model = model, id = model:GetFullName(), kind = kind, zone = model:GetAttribute("Zone") or def.Zone,
		name = def.Name, footLabel = def.FootLabel, def = def, -- 2026-12-16: island hills (ClimbHills.<Island>)
		fromZone = model:GetAttribute("FromZone"), toZone = model:GetAttribute("ToZone"),
		fromName = model:GetAttribute("FromName"), toName = model:GetAttribute("ToName"),
		grapples = {}, tiers = {}, spawns = {}, top = 0 }
	if kind == "Route" then hill.zone = hill.toZone or hill.zone end
	for k = 1, 20 do
		local g = grapplesF:FindFirstChild("Grapple_" .. k)
		local anchor = g and g:FindFirstChild("Anchor", true)
		local landing = g and g:FindFirstChild("Landing", true)
		if not (anchor and anchor:IsA("BasePart") and landing and landing:IsA("BasePart")) then break end
		local explicit = g:FindFirstChild("Start", true) or g:FindFirstChild("Base", true)
		hill.grapples[k] = {
			k = k, folder = g, anchor = anchor, landing = landing,
			base = basePoint(model, anchor, landing, if explicit and explicit:IsA("BasePart") then explicit else nil),
		}
		hill.top = k
	end
	if hill.top == 0 then return nil end
	for k = 0, hill.top do
		local t = tiersF and tiersF:FindFirstChild("Tier" .. k)
		if t and k > 0 then
			local zonePart = t:FindFirstChild("Zone")
			local cf, size = box(if zonePart and zonePart:IsA("BasePart") then zonePart else t)
			if cf then hill.tiers[k] = { cf = cf, size = size, exact = zonePart ~= nil } end
		end
		local s = spawnsF and spawnsF:FindFirstChild("Tier" .. k)
		if s and s:IsA("BasePart") then hill.spawns[k] = s end
	end
	local cf, size = box(model)
	hill.center = cf and cf.Position or hill.grapples[1].base
	hill.radius = if size then size.Magnitude / 2 + 20 else 200
	return hill
end
-- one hill from a def ({ Zone, Path, Name? } or { Model }), straight from the map (ClimbHillTools.Validate uses it)
ClimbConfig.ReadHill = read

local hills, readAt = {}, -math.huge
-- every climb hill in the world right now (re-read every 2 s, so a hill model dropped in later just works)
function ClimbConfig.GetHills(): { any }
	local now = os.clock()
	if now - readAt < 2 then
		local stale = false
		for _, h in hills do if not h.model.Parent then stale = true end end
		if not stale then return hills end
	end
	readAt = now
	hills = {}
	for _, def in ClimbConfig.HillDefs() do -- 2026-12-16: every island's hill module (was the Garden only)
		local h = read(def)
		if h then table.insert(hills, h) end
	end
	local routes = walk(ClimbConfig.ROUTES_FOLDER)
	if routes then
		for _, m in routes:GetChildren() do
			if m:IsA("Model") then
				local h = read({ Model = m, Zone = m:GetAttribute("ToZone") })
				if h then table.insert(hills, h) end
			end
		end
	end
	return hills
end

-- the hill / route you are on or near (nil if none). Routes overlap at the islands (one ends where the next starts),
-- so it's the one with a grapple Start / Landing / islet closest to you; `prefer` (your ClimbHill attribute) wins ties
function ClimbConfig.HillNear(pos: Vector3, prefer: string?): any
	local best, bestD = nil, math.huge
	for _, h in ClimbConfig.GetHills() do
		if (pos - h.center).Magnitude <= h.radius then
			local d = math.huge
			for _, g in h.grapples do
				d = math.min(d, (pos - g.base).Magnitude, (pos - g.landing.Position).Magnitude)
			end
			if h.kind ~= "Route" then d = math.min(d, 40) end -- a hill owns everything inside its box
			if prefer and h.id == prefer then d -= 30 end
			if d < bestD then best, bestD = h, d end
		end
	end
	return best
end

-- the ledge / islet a player may grapple from on this hill (attributes ClimbTier + ClimbHill)
function ClimbConfig.Allowed(plr: Player, hill): number
	if not hill or plr:GetAttribute("ClimbHill") ~= hill.id then return 0 end
	return plr:GetAttribute("ClimbTier") or 0
end

-- which ledge a standing frog is on (0 = not on a ledge). Ledge k counts from its Landing's floor up.
function ClimbConfig.TierAt(hill, pos: Vector3): number
	for k = hill.top, 1, -1 do
		local t = hill.tiers[k]
		local g = hill.grapples[k]
		if t and g then
			local l = t.cf:PointToObjectSpace(pos)
			local inside = math.abs(l.X) <= t.size.X / 2 + 0.5 and math.abs(l.Z) <= t.size.Z / 2 + 0.5
			local floorY = g.landing.Position.Y - g.landing.Size.Y / 2 - 2
			if t.exact then
				inside = inside and math.abs(l.Y) <= t.size.Y / 2
			else
				inside = inside and pos.Y >= floorY and pos.Y <= t.cf.Position.Y + t.size.Y / 2 + 30
			end
			if inside then return k end
		end
	end
	return 0
end

-- spawn boxes for YoinkService: { part, tier, top, zone }
function ClimbConfig.SpawnAreas(): { any }
	local list = {}
	for _, h in ClimbConfig.GetHills() do
		for k = 0, h.top do
			if h.spawns[k] then table.insert(list, { part = h.spawns[k], tier = k, top = h.top, zone = h.zone, hill = h.id }) end
		end
	end
	return list
end

---------------------------------------------------------------- ledge catching (2026-12-15)
-- Owner: "Currently, you can catch critters on a higher ledge from below the ledge. Don't let people do that."
-- A thing on climb ledge k (attributes ClimbTier = k, ClimbHill = hill id) can only be yoinked by a frog STANDING on
-- ledge k of that hill, and a frog standing on a ledge can only yoink things on its own ledge (not the ground or other
-- ledges: both directions). "Standing on" = a ray down from the frog: the Tiers.Tierk top it lands on, else
-- TierAt of that floor point, so falling off a ledge drops access at once (the ClimbTier player attribute is not used).
-- Islet routes have no spawns, so they only use the sight rule. Keyed off Tiers.Tierk + Colliders, not the hill's look.
-- Line of sight for every catch (ClearShot): the line from the frog's head to the target must not pass through
-- hill / cliff / island geometry. Blocks: Terrain, a hill's Tiers + Colliders, any other big visible collidable Map
-- part (longest side >= 12 and middle side >= 6); never decor (a "...Decor" folder / Map.Plants), invisible walls,
-- thin fences or small props.
ClimbConfig.STAND_RAY = 40 -- how far down the "what am I standing on" ray looks
ClimbConfig.LOS_SHORT = 1.5 -- the sight line stops this far before the target (it sits on the floor)

local function mapParams(): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	local inc: { Instance } = { workspace.Terrain }
	local map = workspace:FindFirstChild("Map")
	if map then table.insert(inc, map) end
	p.FilterDescendantsInstances = inc
	p.RespectCanCollide = true
	p.IgnoreWater = true
	return p
end

-- the climb ledge a frog (or a thing) at `pos` stands on: (k, hill id), or (0, nil) on the ground / not near a hill
function ClimbConfig.StandLedge(pos: Vector3): (number, string?)
	local hit = workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -ClimbConfig.STAND_RAY, 0), mapParams())
	local feet = if hit then hit.Position + Vector3.new(0, 1, 0) else pos
	for _, h in ClimbConfig.GetHills() do
		if h.kind ~= "Route" then
			local tiersF = h.model:FindFirstChild("Tiers")
			if hit and tiersF and hit.Instance:IsDescendantOf(tiersF) then
				local t = hit.Instance
				while t.Parent ~= tiersF do t = t.Parent :: Instance end
				local k = tonumber(t.Name:match("^Tier(%d+)$"))
				if k then return k, if k > 0 then h.id else nil end
			end
			if (feet - h.center).Magnitude <= h.radius then
				local k = ClimbConfig.TierAt(h, feet)
				if k > 0 then return k, h.id end
			end
		end
	end
	return 0, nil
end

-- may a frog standing on (standTier, standHill) yoink a thing with attributes ClimbTier = tier, ClimbHill = hill?
function ClimbConfig.LedgeOK(standTier: number, standHill: string?, tier: number?, hill: string?): boolean
	tier = tier or 0
	if tier > 0 then return standTier == tier and (hill == nil or standHill == hill) end
	return standTier == 0
end

local function blocksSight(part: Instance): boolean
	if part:IsA("Terrain") then return true end
	for _, h in ClimbConfig.GetHills() do
		if h.kind ~= "Route" and part:IsDescendantOf(h.model) then
			local t, c = h.model:FindFirstChild("Tiers"), h.model:FindFirstChild("Colliders")
			if (t and part:IsDescendantOf(t)) or (c and part:IsDescendantOf(c)) then return true end
		end
	end
	if not part:IsA("BasePart") or part.Transparency >= 0.9 then return false end
	local a = part.Parent
	while a and a ~= workspace do
		if a.Name:find("Decor") or a.Name == "Plants" then return false end
		a = a.Parent
	end
	local s = part.Size
	local hi, lo = math.max(s.X, s.Y, s.Z), math.min(s.X, s.Y, s.Z)
	return hi >= 12 and (s.X + s.Y + s.Z - hi - lo) >= 6
end

-- 2026-12-16 (owner: "in the spawn area, don't let players capture things through the invisible walls that prevent you
-- from going into the outside pond area"): no catch through an invisible wall either. These walls are CanQuery = false
-- (rays skip them), so the sight line is tested against their boxes directly: every invisible collidable part under
-- BLOCKER_PATHS, kept in a 64-stud grid (rebuilt when parts stream in / out, at most once a second).
ClimbConfig.BLOCKER_PATHS = {
	{ "Island", "IslandWall", "Collision" }, -- the start island rim walls + bank steps
	{ "StartAreaBorder" }, -- the start area's outer walls
	{ "Border" }, -- the map edge
	{ "IslandWalls" }, -- every island's and route's walls
	-- (2026-12-16: every hill's guard walls come from its module's JumpGuard path, the Garden's included; it was
	-- { "Zone2_Garden", "ClimbHillJumpGuard" } here)
}
local CELL = 64
local wallGrid, wallBuilt, wallDirty = nil, 0, true
local watched = {}
-- which hills' guard walls are in the map right now (a locked island's are moved out on its client; 2026-12-16)
local function guardKey(): string
	local k = ""
	for _, def in ClimbConfig.HillDefs() do
		if type(def.JumpGuard) == "table" and walk(def.JumpGuard) then k ..= def.Name .. ";" end
	end
	return k
end
local wallKey, keyAt = "", 0
local function buildWalls()
	wallGrid, wallBuilt, wallDirty = {}, os.clock(), false
	wallKey, keyAt = guardKey(), os.clock()
	local map = workspace:FindFirstChild("Map")
	local roots = {}
	for _, path in ClimbConfig.BLOCKER_PATHS do
		local f: Instance? = map
		for _, n in path do f = f and f:FindFirstChild(n) end
		if f then table.insert(roots, f) end
	end
	for _, def in ClimbConfig.HillDefs() do -- 2026-12-16: each hill's guard walls (module JumpGuard, from workspace)
		local f = if type(def.JumpGuard) == "table" then walk(def.JumpGuard) else nil
		if f and not table.find(roots, f) then table.insert(roots, f) end
	end
	for _, f in roots do
		if not watched[f] then
			watched[f] = true
			f.DescendantAdded:Connect(function() wallDirty = true end)
			f.DescendantRemoving:Connect(function() wallDirty = true end)
		end
		for _, p in f:GetDescendants() do
			if p:IsA("BasePart") and p.CanCollide and p.Transparency >= 0.95 then
				local c, e = p.Position, p.ExtentsSize / 2
				for gx = math.floor((c.X - e.X) / CELL), math.floor((c.X + e.X) / CELL) do
					for gz = math.floor((c.Z - e.Z) / CELL), math.floor((c.Z + e.Z) / CELL) do
						local k = gx .. "," .. gz
						local cell = wallGrid[k]
						if not cell then cell = {}; wallGrid[k] = cell end
						table.insert(cell, p)
					end
				end
			end
		end
	end
end
-- does the segment a -> b pass through this part's box?
local function segHitsBox(p: BasePart, a: Vector3, b: Vector3): boolean
	local la, lb = p.CFrame:PointToObjectSpace(a), p.CFrame:PointToObjectSpace(b)
	local h = p.Size / 2
	local t0, t1 = 0, 1
	for _, ax in { "X", "Y", "Z" } do
		local s, d, hh = (la :: any)[ax], (lb :: any)[ax] - (la :: any)[ax], (h :: any)[ax]
		if math.abs(d) < 1e-6 then
			if s < -hh or s > hh then return false end
		else
			local u, v = (-hh - s) / d, (hh - s) / d
			if u > v then u, v = v, u end
			t0, t1 = math.max(t0, u), math.min(t1, v)
			if t0 > t1 then return false end
		end
	end
	return true
end
-- true if an invisible wall (BLOCKER_PATHS) is between a and b
function ClimbConfig.WallBetween(a: Vector3, b: Vector3): boolean
	if os.clock() - keyAt > 2 then
		keyAt = os.clock()
		if guardKey() ~= wallKey then wallDirty = true end
	end
	if not wallGrid or (wallDirty and os.clock() - wallBuilt > 1) then buildWalls() end
	local seen = {}
	for gx = math.floor(math.min(a.X, b.X) / CELL), math.floor(math.max(a.X, b.X) / CELL) do
		for gz = math.floor(math.min(a.Z, b.Z) / CELL), math.floor(math.max(a.Z, b.Z) / CELL) do
			for _, p in (wallGrid :: any)[gx .. "," .. gz] or {} do
				if not seen[p] then
					seen[p] = true
					if p.Parent and segHitsBox(p, a, b) then return true end
				end
			end
		end
	end
	return false
end

-- true if nothing solid (hill / cliff / island) is between `from` (the frog's head) and `to` (the target)
function ClimbConfig.ClearShot(from: Vector3, to: Vector3): boolean
	local dir = to - from
	local left = dir.Magnitude - ClimbConfig.LOS_SHORT
	if left <= 0 then return true end
	dir = dir.Unit
	if ClimbConfig.WallBetween(from, from + dir * left) then return false end -- 2026-12-16: invisible walls
	local params = mapParams()
	local at = from
	for _ = 1, 8 do
		local hit = workspace:Raycast(at, dir * left, params)
		if not hit then return true end
		if blocksSight(hit.Instance) then return false end
		local step = (hit.Position - at).Magnitude + 0.05
		at += dir * step
		left -= step
		if left <= 0 then return true end
	end
	return true
end

-- where a frog looks from: its Head, else a bit above its root
function ClimbConfig.EyeOf(root: BasePart): Vector3
	local head = root.Parent and root.Parent:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head.Position else root.Position + Vector3.new(0, 1.5, 0)
end

-- 2026-12-22 the Grappling Hook pass (owner: "a grappling hook gamepass at 500 robux that allows you to skip all grappling
-- in the game, by holding it out and grappling it will skip to the highest point of that grapple, like the top of an
-- island"). With the hook out, GRAPPLE at any grapple base has no ring: the hook flies to the TOP grapple of that hill /
-- route and pulls the frog straight up to its landing (the summit, or the far island's last islet). GrappleService
-- judges it (owns the pass, at the base, island open) exactly like a normal grapple. Pass: ShopConfig.Passes.GrapplingHook.
-- The server sets the player attribute HookOwned (true / nil) for the client's HOOK button.
ClimbConfig.Hook = {
	PASS = "GrapplingHook",
	DEV_ATTR = "DevOwnHook", -- Studio only: ServerStorage attribute DevOwnHook = true -> everyone owns the hook (tests)
	THROW = 0.35, -- the hook flies up to the top
	SPEED = 60, -- studs a second the frog is pulled up
	MIN_FLY = 0.7, -- seconds of the pull, at least / at most
	MAX_FLY = 2.4,
	ARC = 0.18, -- the pull's arc bulges out this much of its length
	COOLDOWN = 1.0, -- seconds after a hook grapple before the next
	HAND_SIZE = 2.2, -- studs tall, the hook in the frog's hand
}
-- seconds of the pull for a hook grapple of `dist` studs
function ClimbConfig.HookFlyTime(dist: number): number
	local H = ClimbConfig.Hook
	return math.clamp(dist / H.SPEED, H.MIN_FLY, H.MAX_FLY)
end
-- the whole hook animation (client) for `dist` studs; the server checks the landing after this + LAND_GRACE
function ClimbConfig.HookAnimTime(dist: number): number
	local a = ClimbConfig.Anim
	return a.LookUp + ClimbConfig.Hook.THROW + a.Latch + ClimbConfig.HookFlyTime(dist) + a.Grab + a.PullUp + a.Hop
end

return ClimbConfig
