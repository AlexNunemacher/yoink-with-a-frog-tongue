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
-- v163 (owner: "move the portals out of the way but keep them on the island"): on Zones 4-15 the portal leaves
-- the arrival spot (Center, where the step path lands) for a side spot near the rim: the arrival direction turned
-- PORTAL_ANGLE degrees, 72 studs from the hub. Travel lands just inside it. Center (the arrival area) is unchanged.
-- v163b (owner: "move the portal towards the back for all islands"): every portal now sits at the BACK of its island,
-- about 180 degrees from where the bridge path arrives (160-210, clear of the exit bridge and the big landmarks).
-- Zones 4-6 read lower here only because their Center (the old landing) is not in line with the bridge they arrive by.
MovementConfig.PORTAL_ANGLE = { [4] = 133.2, [5] = 122.6, [6] = 148.8, [7] = 190, [8] = 200, [9] = 190, [10] = 210, [11] = 190,
	[12] = 190, [13] = 190, [14] = 190, [15] = 180 }
for _, isl in ISLANDS do
	local deg = MovementConfig.PORTAL_ANGLE[isl.Zone]
	if deg and isl.Hub then
		local u = Vector3.new(isl.Center.X - isl.Hub.X, 0, isl.Center.Z - isl.Hub.Z).Unit
		local dir = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(deg)):VectorToWorldSpace(u)
		isl.Portal = Vector3.new(isl.Hub.X, isl.Center.Y, isl.Hub.Z) + dir * 72
	end
end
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
			return Vector3.new(p.X - h.X, 0, p.Z - h.Z).Magnitude < (isl.R or 30) + 1 and p.Y > c.Y - 4 and p.Y < c.Y + 60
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
MovementConfig.Travel = { { Key = "Home", Name = "Spawn", Emoji = "🏠", Icon = ICON.Home, Need = 0, Spot = Vector3.new(-12, 8, -10) } }
for _, isl in ISLANDS do
	local c = isl.Center
	local away = Vector3.new(isl.ReturnTo.X - c.X, 0, isl.ReturnTo.Z - c.Z).Unit
	local spot = c + away * 14 + Vector3.new(0, 4, 0)
	if isl.Portal then -- v163: beside the moved portal, toward the middle of the island
		local inward = Vector3.new(isl.Hub.X - isl.Portal.X, 0, isl.Hub.Z - isl.Portal.Z).Unit
		spot = isl.Portal + inward * 14 + Vector3.new(0, 4, 0)
	end
	table.insert(MovementConfig.Travel, {
		Key = isl.Name, Name = isl.Name, Emoji = EMOJI[isl.Name] or "🌀", Icon = ICON[isl.Name],
		Need = (Econ.Zones[isl.Zone] and Econ.Zones[isl.Zone].Gate) or 0,
		Spot = spot,
	})
end
return MovementConfig
