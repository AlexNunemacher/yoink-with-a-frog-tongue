--[[
	MovementConfig (ReplicatedStorage.MovementConfig, ModuleScript, shared)
	Numbers for Phase 4 movement: Super Hop, trampolines, zone gates.
]]
local YoinkConfig = require(script.Parent:WaitForChild("YoinkConfig"))

local MovementConfig = {}

-- (the Phase 4 tongue swing was removed in Phase 6: giant flowers grow yoinkable Blooms instead)

-- Super Hop: keep holding Jump after takeoff to hop higher (up to about 2x)
MovementConfig.HOP_HOLD_TIME = 0.4 -- seconds of extra lift while held
MovementConfig.HOP_ACCEL = 90 -- studs/s² of extra lift while held (tested: tap 7.3 studs, full hold ~2x)

-- trampolines: BouncePower attribute on the tagged part is the launch speed (studs/s)
MovementConfig.TRAMPOLINE_DEFAULT = 90
MovementConfig.TRAMPOLINE_COOLDOWN = 0.3

-- zone gates: a zone's area, used by the server to send locked players back to the gate
MovementConfig.Zones = {
	{
		Zone = 2,
		Name = "Garden",
		Gate = "Zone2_Garden", -- Workspace.Map.<Gate>.Gate holds RequiredLength
		ReturnTo = Vector3.new(0, 7, 198), -- the GateLanding, in front of the gate
		Contains = function(p: Vector3): boolean
			if p.Y < 12 then return false end
			local r = math.sqrt(p.X * p.X + p.Z * p.Z)
			local angle = math.deg(math.atan2(p.X, p.Z)) -- 0 = north (+Z)
			local onStairs = math.abs(p.X) < 10 and p.Z > 214 and p.Z < 250
			local onCliff = r > 236 and r < 350 and math.abs(angle) < 88
			return onStairs or onCliff
		end,
	},
}

-- zones 3-6 are the floating islands up the spiral (Map.Future.Zone<N>_Placeholder). No barrier: walking
-- onto a locked island sends you back to the step before it. Need = EconomyConfig.Zones[N].Gate.
local Econ = require(script.Parent:WaitForChild("EconomyConfig"))
local ISLANDS = {
	-- Hub/R: the walled area (session 30b: the Farm island is bigger: 92 studs; session 32: 184 studs across)
	{ Zone = 3, Name = "Farm", Center = Vector3.new(343, 35.8, 28), ReturnTo = Vector3.new(309, 28, 55), Hub = Vector3.new(406.8, 35.8, 50), R = 92 }, -- session 32: 4x bigger farm; v162x: portal moved to the open grass on the left
	{ Zone = 4, Name = "Jungle", Center = Vector3.new(5, 85.3, 406), ReturnTo = Vector3.new(73, 83, 392), Hub = Vector3.new(16.8, 85.3, 468.9), R = 92 }, -- session 34: Farm-sized
	{ Zone = 5, Name = "Safari", Center = Vector3.new(-308, 114.8, 311), ReturnTo = Vector3.new(-190, 107, 380), Hub = Vector3.new(-349, 114.8, 360.6), R = 92 }, -- session 34: Farm-sized
	{ Zone = 6, Name = "Arctic", Center = Vector3.new(-470, 144.1, 0), ReturnTo = Vector3.new(-435, 136, 142), Hub = Vector3.new(-533.8, 144.1, -5.6), R = 92 }, -- session 34: Farm-sized
}
-- v158: 9 more islands keep climbing the spiral: 45 degrees further round and 50 studs higher each, hubs 560 studs
-- from the middle (the second lap floats 400 studs over the first). Center = the landing (64 studs from the hub,
-- toward the island before), ReturnTo = the last step pad before it. IslandBuilder (ServerStorage) uses these too.
MovementConfig.NEW_ISLANDS = {
	{ Zone = 7, Name = "Desert", Theme = "Desert" },
	{ Zone = 8, Name = "Haunted", Theme = "Haunted" },
	{ Zone = 9, Name = "Reef", Theme = "Reef" },
	{ Zone = 10, Name = "Dino", Theme = "Dino" },
	{ Zone = 11, Name = "Circus", Theme = "Circus" },
	{ Zone = 12, Name = "Volcano", Theme = "Volcano" },
	{ Zone = 13, Name = "Sakura", Theme = "Sakura" },
	{ Zone = 14, Name = "Cosmic", Theme = "Cosmic" },
	{ Zone = 15, Name = "Celestial", Theme = "Celestial" },
}
do
	local prev = ISLANDS[#ISLANDS].Hub
	for i, n in MovementConfig.NEW_ISLANDS do
		local a = math.rad(-135 - 45 * (i - 1))
		local hub = Vector3.new(560 * math.sin(a), 144.1 + 50 * i, 560 * math.cos(a))
		local u = Vector3.new(prev.X - hub.X, 0, prev.Z - hub.Z).Unit
		n.Hub, n.Prev, n.U = hub, prev, u
		n.Center = hub + u * 64
		n.ReturnTo = hub + u * 100 + Vector3.new(0, 1, 0) -- on the last step pad (pads end 100 studs out)
		n.R = 92
		table.insert(ISLANDS, { Zone = n.Zone, Name = n.Name, Center = n.Center, ReturnTo = n.ReturnTo, Hub = hub, R = 92 })
		prev = hub
	end
end
---------------------------------------------------------------- 2026-12-15: islet routes (layout v2)
-- Owner: "change the way you get from new island to new island. Have there be 3 slightly bigger than right now islands
-- in between each island, and use the grapple system to get to them ... grapple 1 time per island, and have the
-- distance between each island be shorter and have them be higher up so that you'll grapple in a steep manner."
-- + "raise climbs to ~30 studs so no jump can reach" (max jump with every upgrade + Super Hop + Double Jump is ~27).
-- Every link from the Farm on (Farm -> Jungle -> ... -> Celestial) is 3 islets, one grapple each (GrappleService /
-- ClimbConfig read the route models in Workspace.Map.IsletRoutes, built by ServerStorage.IsletRouteBuilder).
-- The islands were pulled in along the spiral so the hops stay short: the Farm stays put, every later hub sits on a
-- RING_R circle, one route length (RouteLength) after the one before, ISLAND_RISE higher. The old layout is kept in
-- MovementConfig.V1 (the builder moves each island from there).
MovementConfig.Route = {
	HOP = 26, -- flat studs from a Start (where you press GRAPPLE) to the next islet's Anchor
	RISE = 30, -- each islet's floor is this much above the one before (steep: ~50 degrees)
	-- the islet kit (ServerStorage.GrappleIsletKit, model -Z = the side you grapple up): Top 17.2 x 19.2, markers
	-- from the Top pivot: Anchor (0.15, 4, -14.2) = the cliffhanger rock, Landing (0, 0, -5.6), Start (0, 0, 7)
	ANCHOR_BACK = 14.2, LANDING_BACK = 5.6, START_FWD = 7,
	ISLET_R = 10.5, -- islet "radius" for its walls / volume (Top half-length 9.6 + a little)
	START_IN = 80, -- grapple 1's Start, this far from the start island's hub (rim walls at ~89)
	RIM_R = 89, -- island rim radius
	OVERLAP = 4, -- islet 3's far end reaches this far over the destination island's rim (you step off it onto the island)
	ISLAND_RISE = 80, -- each island's floor above the one before; islet 3 is 3 * RISE - ISLAND_RISE (10) above it
	RING_R = 560, -- the hubs from the Jungle on sit on this circle round the lake
}
local RT = MovementConfig.Route
local function angOf(v: Vector3): number return math.atan2(v.X, v.Z) end
local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.zAxis
end
-- along-route distances (from the start island's hub): Start_0, then per islet: lip (Anchor), centre, Landing, Start
function MovementConfig.RouteSteps()
	local s, out = RT.START_IN, { start = RT.START_IN, islets = {} }
	for k = 1, 3 do
		local lip = s + RT.HOP
		local c = lip + RT.ANCHOR_BACK
		local it = { lip = lip, c = c, landing = c - RT.LANDING_BACK, start = c + RT.START_FWD }
		out.islets[k] = it
		s = it.start
	end
	out.length = out.islets[3].c + 9.6 + RT.RIM_R - RT.OVERLAP -- hub to hub (9.6 = the Top's half length)
	return out
end
-- world positions of one route (fromHub/toHub = the islands' hubs, Y = their floor tops)
function MovementConfig.RouteGeometry(fromHub: Vector3, toHub: Vector3)
	local st = MovementConfig.RouteSteps()
	local d = flatUnit(toHub - fromHub)
	local function at(s, y) return Vector3.new(fromHub.X, y, fromHub.Z) + d * s end
	local g = { dir = d, yaw = angOf(d), start = at(st.start, fromHub.Y), islets = {} }
	for k, it in st.islets do
		local floorY = fromHub.Y + RT.RISE * k
		g.islets[k] = {
			floor = floorY, center = at(it.c, floorY), lip = at(it.lip, floorY),
			landing = at(it.landing, floorY), start = at(it.start, floorY),
		}
	end
	return g
end

-- the old (v1) hubs, centres and arrival directions, for IsletRouteBuilder
MovementConfig.V1 = {}
for i, isl in ISLANDS do
	local prevHub = if i > 1 then ISLANDS[i - 1].Hub else nil
	MovementConfig.V1[isl.Zone] = { Hub = isl.Hub, Center = isl.Center, ReturnTo = isl.ReturnTo,
		U = if prevHub then flatUnit(prevHub - isl.Hub) else nil }
end

-- the v2 layout: new hubs, every island turned so the side it was entered from faces the island before again;
-- Center (the old landing / Travel reference) moves with its island; ReturnTo (where GateService sends you if the
-- island is locked) is on the island before, just inside the route's first grapple
do
	local L = MovementConfig.RouteSteps().length
	local farm = ISLANDS[1].Hub
	local rF = Vector3.new(farm.X, 0, farm.Z).Magnitude
	local cosD = (rF * rF + RT.RING_R * RT.RING_R - L * L) / (2 * rF * RT.RING_R)
	local a = angOf(farm) - math.acos(math.clamp(cosD, -1, 1))
	local step = 2 * math.asin(L / (2 * RT.RING_R))
	MovementConfig.Routes = {}
	for i = 2, #ISLANDS do
		local isl = ISLANDS[i]
		local prev = ISLANDS[i - 1]
		local old = MovementConfig.V1[isl.Zone]
		local hub = Vector3.new(RT.RING_R * math.sin(a), farm.Y + RT.ISLAND_RISE * (i - 1), RT.RING_R * math.cos(a))
		local u = flatUnit(prev.Hub - hub)
		local turn = angOf(u) - angOf(old.U)
		local T = CFrame.new(hub) * CFrame.Angles(0, turn, 0) * CFrame.new(-old.Hub)
		isl.Hub, isl.Center = hub, T * old.Center
		isl.Move = T -- old world -> new world for everything on this island
		isl.ReturnTo = prev.Hub + flatUnit(hub - prev.Hub) * (RT.START_IN - 16) + Vector3.new(0, 1, 0)
		table.insert(MovementConfig.Routes, { From = prev.Zone, To = isl.Zone, FromName = prev.Name, ToName = isl.Name,
			A = prev.Hub, B = hub })
		a -= step
	end
	-- keep NEW_ISLANDS (IslandBuilder) in step
	for _, n in MovementConfig.NEW_ISLANDS do
		for i, isl in ISLANDS do
			if isl.Zone == n.Zone then
				n.Hub, n.Prev = isl.Hub, ISLANDS[i - 1].Hub
				n.U = flatUnit(n.Prev - n.Hub)
				n.Center, n.ReturnTo = isl.Center, isl.ReturnTo
			end
		end
	end
end
MovementConfig.Islands = ISLANDS
-- v163 (owner: "move the portals out of the way but keep them on the island"): on Zones 4-15 the portal leaves
-- the arrival spot (Center, where the step path lands) for a side spot near the rim: the arrival direction turned
-- PORTAL_ANGLE degrees, 72 studs from the hub. Travel lands just inside it. Center (the arrival area) is unchanged.
-- v163b (owner: "move the portal towards the back for all islands"): every portal now sits at the BACK of its island,
-- about 180 degrees from where the bridge path arrives (160-210, clear of the exit bridge and the big landmarks).
-- Zones 4-6 read lower here only because their Center (the old landing) is not in line with the bridge they arrive by.
-- 2026-12-15 (owner: "on one part of the island you have the portal towards the back facing the center of the island,
-- and on the other side you have the shop towards the back facing the center"): every portal now sits 20 degrees off the
-- back (200 from the arrival direction; Zones 4-6 read 153.2 / 142.6 / 148.8 here for the reason above) and the island's
-- Ladybug wagon is its mirror image at 160 (IslandShops.LadybugWagon, 62 studs out, front to the hub; IslandBuilder).
-- Was { 4 = 133.2, 5 = 122.6, 7 = 190, 9 = 190, 10 = 210, 11-14 = 190, 15 = 180 }.
MovementConfig.PORTAL_ANGLE = { [4] = 153.2, [5] = 142.6, [6] = 148.8, [7] = 200, [8] = 200, [9] = 200, [10] = 200, [11] = 200,
	[12] = 200, [13] = 200, [14] = 200, [15] = 200 }
for _, isl in ISLANDS do
	local deg = MovementConfig.PORTAL_ANGLE[isl.Zone]
	if deg and isl.Hub then
		local u = Vector3.new(isl.Center.X - isl.Hub.X, 0, isl.Center.Z - isl.Hub.Z).Unit
		local dir = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(deg)):VectorToWorldSpace(u)
		isl.Portal = Vector3.new(isl.Hub.X, isl.Center.Y, isl.Hub.Z) + dir * 72
	end
end
-- 2026-12-16 island climb hills (owner: "On the island have a ground floor with some decor, the shop then the portal,
-- then make the hilly area take up about 50 percent of the island"): an island's module in ReplicatedStorage.ClimbHills
-- can move its portal with Layout.Portal = { Compass = degrees round the hub (0 = +Z, 90 = +X), Dist = studs out }.
-- The portal models are moved in the map by ServerStorage.ClimbHillTools.MovePortal; the travel spot below follows.
do
	local folder = script.Parent:WaitForChild("ClimbHills", 5)
	for _, isl in ISLANDS do
		local m = folder and folder:FindFirstChild(isl.Name)
		if not (m and m:IsA("ModuleScript") and isl.Hub) then continue end
		local ok, d = pcall(require, m)
		local p = ok and type(d) == "table" and type(d.Layout) == "table" and d.Layout.Portal
		if type(p) == "table" and type(p.Compass) == "number" then
			local a, r = math.rad(p.Compass), p.Dist or 72
			isl.Portal = Vector3.new(isl.Hub.X + math.sin(a) * r, isl.Center.Y, isl.Hub.Z + math.cos(a) * r)
		end
	end
end
-- (2026-12-16) how high over an island's floor still counts as on it: the climb hills' summits are ~124 up (was 60)
MovementConfig.ISLAND_CEILING = 200
for _, isl in ISLANDS do
	local c = isl.Center
	table.insert(MovementConfig.Zones, {
		Zone = isl.Zone,
		Name = isl.Name,
		Island = "Zone" .. isl.Zone .. "_Placeholder", -- Workspace.Map.Future.<Island>.LockLabel shows the lock
		Need = (Econ.Zones[isl.Zone] and Econ.Zones[isl.Zone].Gate) or 0,
		ReturnTo = isl.ReturnTo,
		Hub = isl.Hub or c,
		R = isl.R or 30,
		Contains = function(p: Vector3): boolean
			local h = isl.Hub or c
			return Vector3.new(p.X - h.X, 0, p.Z - h.Z).Magnitude < (isl.R or 30) + 1 and p.Y > c.Y - 4 and p.Y < c.Y + MovementConfig.ISLAND_CEILING
		end,
	})
end

-- session 30: portals. Touching the 🌀 Travel portal by spawn (or an island's portal) opens a "Where to?"
-- picker; an open area teleports you next to its portal (not into it).
local EMOJI = { Farm = "🌾", Jungle = "🌴", Safari = "🦁", Arctic = "❄️", Desert = "🏜️", Haunted = "🎃", Reef = "🐠", Dino = "🦕",
	Circus = "🎪", Volcano = "🌋", Sakura = "🌸", Cosmic = "🪐", Celestial = "🌈" }
-- session 35: a real icon per place for the "Where to?" menu (CheckUIIcons 1st Outline): wheat, banana, paw, ice crystal
local ICON = { Home = 113557408634141, Farm = 126430448804915, Jungle = 112556823045798, Safari = 85994359350332, Arctic = 75464478896141,
	Desert = 96112047202196, Haunted = 83738751439313, Reef = 81714912397250, Dino = 86873987099451, Circus = 97965574919706,
	Volcano = 132160586991855, Sakura = 88748821950417, Cosmic = 102027666188634, Celestial = 99075977473111 }
MovementConfig.TRAVEL_ICON = 134244641375149 -- Purple Magical Teleport (the menu's header)
-- 2026-12-15: the whole start area moved 40 studs north (+Z) and was pulled 10% in round the fountain, so the Home spot
-- moved with the portal and stays ~16 studs in front of it (was -12, 8, -58)
-- 2026-12-15b (owner: "center the portal in its space with the lollipop missing"): the portal now stands at x = 0
-- (was -12.6), facing the plaza straight on; the Home spot moved with it (was -12, 8, -10)
MovementConfig.Travel = { { Key = "Home", Name = "Spawn", Emoji = "🏠", Icon = ICON.Home, Need = 0, Spot = Vector3.new(0, 8, -10) } }
for _, isl in ISLANDS do
	local c = isl.Center
	local away = Vector3.new(isl.ReturnTo.X - c.X, 0, isl.ReturnTo.Z - c.Z).Unit
	local spot = c + away * 14 + Vector3.new(0, 4, 0)
	if isl.Portal then -- v163: beside the moved portal, toward the middle of the island
		local inward = Vector3.new(isl.Hub.X - isl.Portal.X, 0, isl.Hub.Z - isl.Portal.Z).Unit
		spot = isl.Portal + inward * 14 + Vector3.new(0, 4, 0)
	end
	-- 2026-12-20 (owner: "dont let people tp to an island they havent done the grapple to get to yet"): Zone = the
	-- island's zone number, How = how you get there the first time ("Grapple": it is the end of an islet route;
	-- "Walk": the Farm, up the stairs from the Garden). The Spawn entry has neither and is always open.
	local how = "Walk"
	for _, r in MovementConfig.Routes do
		if r.To == isl.Zone then how = "Grapple" end
	end
	table.insert(MovementConfig.Travel, {
		Key = isl.Name, Name = isl.Name, Emoji = EMOJI[isl.Name] or "🌀", Icon = ICON[isl.Name],
		Need = (Econ.Zones[isl.Zone] and Econ.Zones[isl.Zone].Gate) or 0,
		Spot = spot,
		Zone = isl.Zone, How = how,
	})
end
-- has this player (saved data or the client's snapshot) reached a Travel destination by themselves? Spawn: always.
function MovementConfig.TravelReached(data, dest): boolean
	if not dest.Zone then return true end
	local reached = data and data.Reached
	return type(reached) == "table" and reached[dest.Key] == true
end

-- 2026-12-15 (belly removed, critters go to the Inventory): you can only put critters in your pond (Place / Equip
-- Best) in the start area (Zone 1: not inside the Garden or any island zone) and near YOUR pond. Server: PondService;
-- client: the Critters menu greys its buttons and PondClient shows the PLACE button.
function MovementConfig.InStartArea(pos: Vector3): boolean
	for _, z in MovementConfig.Zones do
		if z.Contains and z.Contains(pos) then return false end
	end
	return true
end
-- pond = Workspace.Map.PlayerPonds.Pond_N (its IncomeAnchor floats ~20 studs over the water)
function MovementConfig.NearPond(pos: Vector3, pond: Instance?): boolean
	if not pond then return false end
	local anchor = pond:FindFirstChild("IncomeAnchor")
	local c = if anchor and anchor:IsA("BasePart") then anchor.Position elseif pond:IsA("Model") then pond:GetPivot().Position else nil
	if not c then return false end
	local flat = Vector2.new(pos.X - c.X, pos.Z - c.Z).Magnitude
	return flat <= Econ.PlaceRadius(pond:GetAttribute("LookScale")) and pos.Y > c.Y - 45 and pos.Y < c.Y + 20
		and MovementConfig.InStartArea(pos)
end
return MovementConfig
