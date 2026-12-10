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
	{ Zone = 3, Name = "Farm", Center = Vector3.new(345, 35.8, 61), ReturnTo = Vector3.new(309, 28, 55), Hub = Vector3.new(406.8, 35.8, 50), R = 92 }, -- session 32: 4x bigger farm
	{ Zone = 4, Name = "Jungle", Center = Vector3.new(5, 85.3, 406), ReturnTo = Vector3.new(73, 83, 392), Hub = Vector3.new(16.8, 85.3, 468.9), R = 92 }, -- session 34: Farm-sized
	{ Zone = 5, Name = "Safari", Center = Vector3.new(-308, 114.8, 311), ReturnTo = Vector3.new(-190, 107, 380), Hub = Vector3.new(-349, 114.8, 360.6), R = 92 }, -- session 34: Farm-sized
	{ Zone = 6, Name = "Arctic", Center = Vector3.new(-470, 144.1, 0), ReturnTo = Vector3.new(-435, 136, 142), Hub = Vector3.new(-533.8, 144.1, -5.6), R = 92 }, -- session 34: Farm-sized
}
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
local EMOJI = { Farm = "🌾", Jungle = "🌴", Safari = "🦁", Arctic = "❄️" }
-- session 35: a real icon per place for the "Where to?" menu (CheckUIIcons 1st Outline): wheat, banana, paw, ice crystal
local ICON = { Home = 113557408634141, Farm = 126430448804915, Jungle = 112556823045798, Safari = 85994359350332, Arctic = 75464478896141 }
MovementConfig.TRAVEL_ICON = 134244641375149 -- Purple Magical Teleport (the menu's header)
MovementConfig.Travel = { { Key = "Home", Name = "Spawn", Emoji = "🏠", Icon = ICON.Home, Need = 0, Spot = Vector3.new(-12, 8, -58) } }
for _, isl in ISLANDS do
	local c = isl.Center
	local away = Vector3.new(isl.ReturnTo.X - c.X, 0, isl.ReturnTo.Z - c.Z).Unit
	table.insert(MovementConfig.Travel, {
		Key = isl.Name, Name = isl.Name, Emoji = EMOJI[isl.Name] or "🌀", Icon = ICON[isl.Name],
		Need = (Econ.Zones[isl.Zone] and Econ.Zones[isl.Zone].Gate) or 0,
		Spot = c + away * 14 + Vector3.new(0, 4, 0),
	})
end
return MovementConfig
