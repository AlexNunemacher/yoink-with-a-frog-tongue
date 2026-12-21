--[[
	GateService (ServerScriptService.Services.GateService, ModuleScript)
	Phase 4: zone locks.
	  - Each zone gate (e.g. Map.Zone2_Garden.Gate) has RequiredLength (tongue length needed).
	  - The client opens its own copy of the gate's Barrier when you have enough tongue (MovementClient).
	  - The server checks 4 times a second: a player inside a locked zone, or standing on its parts (by climbing or swinging
	    around the gate) is sent back outside it and told how much tongue they need.
	  - 2026-12-15: the send-back spot is checked at run time (see "send-back spots" below): you always land
	    standing on flat solid ground with room above you, outside the zone, facing away from it.
	Remotes: Notice (server -> client, text) is shared with other systems.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig")) -- v163b: Short() for big numbers in notices

local GateService = {}
local DataService, remotes
local portalGlows: { BasePart }? = nil -- filled on the first travel request (launch audit 2026-12-17)
-- 2026-12-17: YoinkService checks moves against teleport hacks; a teleport the server makes itself is trusted (TrustMove),
-- and a client position it doubts (MovePlausible false) is not believed for "near a portal". Required lazily.
local yoinkService
local function Yoink()
	yoinkService = yoinkService or require(game:GetService("ServerScriptService").Services:WaitForChild("YoinkService"))
	return yoinkService
end
local function trustMove(char: Model)
	local plr = Players:GetPlayerFromCharacter(char)
	local ys = plr and Yoink()
	if ys and ys.TrustMove then ys.TrustMove(plr) end
end

local function required(zone)
	if zone.Need then return zone.Need end -- the floating islands (Farm, Jungle, Safari, Arctic)
	local area = workspace.Map:FindFirstChild(zone.Gate)
	local gate = area and area:FindFirstChild("Gate")
	return gate and gate:GetAttribute("RequiredLength") or 0
end

---------------------------------------------------------------- send-back spots (2026-12-15)
-- Owner: "if you try and go into an area you haven't unlocked yet, it teleports you outside the area at a reasonable
-- place that the character can stand" (the Farm used to put you INSIDE its staircase). The configured spot
-- (zone.SendBack or zone.ReturnTo, a Travel Spot) is only where the search starts: it is checked at run time (flat
-- solid floor under and round the feet, a free character-sized box above it, outside the zone with a margin) and if
-- that fails the nearest good spot is searched for: first straight back out along the way in, then in rings round
-- the spot. Results are cached per zone / travel key and re-checked (cheaply) on every use, so map edits can't
-- strand anyone inside a wall.
local EDGE = 2.2 -- 8 probes on a circle this wide round the feet must find the same floor (no ledge edges, and it
-- rules out anything narrower than ~4.4 studs, like the bridges)
local FLAT = 0.995 -- the floor under the feet must be this level (<6 degrees): no stairs, slopes or sloped bridges
local BODY = Vector3.new(4, 5.6, 4) -- the space a character needs above its feet (R15 ~5.2 tall, 4 wide with arms)
local LIFT = 0.35 -- the body box starts this far above the floor, so the floor itself never counts
local MAX_UP, MAX_DOWN = 8, 20 -- the floor may be this far above / below the configured spot
local MARGIN = 4 -- the spot must stay outside the zone even this many studs further in

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true -- only what you can stand on / bump into (invisible non-colliding props skipped)
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.RespectCanCollide = true
local bodyProbe = Instance.new("Part") -- never parented: only used for GetPartsInPart (exact shapes, not bounding boxes)
bodyProbe.Anchored = true
bodyProbe.CanCollide, bodyProbe.CanQuery, bodyProbe.CanTouch = false, false, false
bodyProbe.Size = BODY
local RIM = {}
for i = 0, 7 do
	local a = i * math.pi / 4
	table.insert(RIM, Vector3.new(math.cos(a) * EDGE, 0, math.sin(a) * EDGE))
end

local function ignoreCharacters()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(list, p.Character) end
	end
	rayParams.FilterDescendantsInstances = list
	overlapParams.FilterDescendantsInstances = list
end

local function goodFloor(hit: RaycastResult): boolean
	if hit.Normal.Y < FLAT then return false end
	if hit.Instance:IsA("Terrain") then return hit.Material ~= Enum.Material.Water end
	local lake = workspace.Map:FindFirstChild("Lake")
	return not (lake and hit.Instance:IsDescendantOf(lake)) -- the lake floor counts as falling (FallGuard)
end

-- 2026-12-17 (Breaker #6, gaps in the send-back): a zone's Contains is a simple shape (the Garden: a ring r 236-350,
-- |angle| < 88; an island: a cylinder from 4 studs under its floor), and its hill, mountain and walls reach past it,
-- and an island's underside hangs below it. So standing ON a locked zone's own parts counts as being in it too: an
-- island's whole folder (Map.Future.Zone<N>_Placeholder), the Garden's ClimbHill / WaterfallMountain / GardenWalls /
-- Terrace (not its gate, landing, stairs or marsh flowers, which stand in the start area), at Y >= 12 (the lake shore
-- colliders are lower). Checked in Edit: no send-back spot or travel spot stands on such a part of its own zone.
local GARDEN_FLOORS = { ClimbHill = true, WaterfallMountain = true, GardenWalls = true, Terrace = true }
local function zoneFolder(zone): Instance?
	if zone.Island then
		local future = workspace.Map:FindFirstChild("Future")
		return future and future:FindFirstChild(zone.Island)
	end
	return zone.Gate and workspace.Map:FindFirstChild(zone.Gate)
end
local function floorIsZone(part: Instance, zone, rootY: number): boolean
	local folder = zoneFolder(zone)
	if not (folder and part:IsDescendantOf(folder)) then return false end
	if zone.Island then return true end
	if rootY < 12 then return false end
	local top = part
	while top.Parent and top.Parent ~= folder do top = top.Parent end
	return GARDEN_FLOORS[top.Name] == true
end

-- the feet position if a character can stand at (x, z) with the floor near height y, else nil
local function standable(x: number, z: number, y: number, zone, away: Vector3): Vector3?
	local hit = workspace:Raycast(Vector3.new(x, y + MAX_UP, z), Vector3.new(0, -(MAX_UP + MAX_DOWN), 0), rayParams)
	if not (hit and goodFloor(hit)) then return nil end
	local feet = hit.Position
	for _, o in RIM do -- the floor goes on all round the feet: not a ledge edge, not half on a step or a bridge
		local c = workspace:Raycast(feet + o + Vector3.new(0, 1.5, 0), Vector3.new(0, -3.5, 0), rayParams)
		if not (c and math.abs(c.Position.Y - feet.Y) < 0.6 and c.Normal.Y > 0.85) then return nil end
	end
	bodyProbe.CFrame = CFrame.new(feet + Vector3.new(0, LIFT + BODY.Y / 2, 0))
	if #workspace:GetPartsInPart(bodyProbe, overlapParams) > 0 then return nil end -- headroom: no wall, stair, rock
	if zone then
		local root = feet + Vector3.new(0, 3, 0)
		if zone.Contains(root) or zone.Contains(root - away * MARGIN) or floorIsZone(hit.Instance, zone, root.Y) then return nil end
	end
	return feet
end

-- nearest standable spot to base: base itself, then straight back out along `away`, then rings round base (each
-- ring tried from the `away` side first)
local function search(base: Vector3, away: Vector3, zone): Vector3?
	local f = standable(base.X, base.Z, base.Y, zone, away)
	if f then return f end
	for d = 2, 90, 2 do -- (Zones 7-15 arrive up a narrow sloped bridge: this reaches the islet at its foot)
		local p = base + away * d
		f = standable(p.X, p.Z, base.Y, zone, away)
		if f then return f end
	end
	local a0 = math.atan2(away.Z, away.X)
	for r = 1, 30 do
		local n = math.max(8, r * 3)
		local step = 2 * math.pi / n
		for k = 0, n - 1 do
			local a = a0 + (if k % 2 == 0 then 1 else -1) * math.ceil(k / 2) * step
			local p = base + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			f = standable(p.X, p.Z, base.Y, zone, away)
			if f then return f end
		end
	end
	return nil
end

-- which way is "back out" of a zone: from the island's middle (Hub) or the gate toward the configured spot
local function awayFrom(zone, base: Vector3): Vector3
	local from = zone.Hub
	if not from and zone.Gate then
		local area = workspace.Map:FindFirstChild(zone.Gate)
		local gate = area and area:FindFirstChild("Gate")
		from = gate and gate:GetPivot().Position
	end
	local d = from and Vector3.new(base.X - from.X, 0, base.Z - from.Z)
	return if d and d.Magnitude > 0.1 then d.Unit else Vector3.new(0, 0, -1)
end

local spotCache = {} -- [key] = feet position
local warned = {}

-- feet position for a send-back (zone) or a travel spot (zone = nil); nil if nothing standable nearby
local function spotFor(key, base: Vector3, zone, away: Vector3): Vector3?
	ignoreCharacters()
	local c = spotCache[key]
	if c and standable(c.X, c.Z, c.Y, zone, away) then return c end
	local feet = search(base, away, zone)
	if feet then
		spotCache[key] = feet
	elseif not warned[key] then
		warned[key] = true
		warn(("[GateService] no standable spot near %s for %s"):format(tostring(base), tostring(key)))
	end
	return feet
end

-- 2026-12-15 (islet routes): other services use the same check. Feet position of the nearest standable spot to
-- `base` (searched first along `away`, then in rings), cached under `key`; nil if nothing is standable nearby.
function GateService.FindSpot(key: string, base: Vector3, away: Vector3): Vector3?
	local a = Vector3.new(away.X, 0, away.Z)
	a = if a.Magnitude > 0.05 then a.Unit else Vector3.new(0, 0, -1)
	return spotFor(key, base, nil, a)
end

-- put the character's feet on `feet`, looking along `look`
local function placeCharacter(char: Model, root: BasePart, feet: Vector3, look: Vector3)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local up = if hum and hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight + root.Size.Y / 2 else 3
	local pos = feet + Vector3.new(0, up + 0.05, 0)
	if hum then hum.Sit = false end
	char:PivotTo(CFrame.lookAt(pos, pos + Vector3.new(look.X, 0, look.Z)))
	trustMove(char)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function lockedZoneAt(pos: Vector3, tongue: number)
	for _, zone in MovementConfig.Zones do
		if tongue < required(zone) and zone.Contains(pos) then return zone end
	end
	return nil
end

-- where a player in a locked zone goes: that zone's send-back spot; if that spot is itself in another zone this
-- player can't enter (the Farm's is on the Garden terrace), that zone's spot instead
local function sendBackSpot(zone, tongue: number): (Vector3?, Vector3)
	local feet, away
	for _ = 1, #MovementConfig.Zones do
		local base = zone.SendBack or zone.ReturnTo
		away = awayFrom(zone, base)
		feet = spotFor(zone.Name, base, zone, away)
		local outer = feet and lockedZoneAt(feet + Vector3.new(0, 3, 0), tongue)
		if not outer or outer == zone then break end
		zone = outer
	end
	return feet, away
end

local lastSent = {}
local markReached -- (defined below, used by check)

-- the locked zone whose own parts you stand on (floorIsZone), or nil
local function lockedFloorAt(pos: Vector3, tongue: number)
	local hit = workspace:Raycast(pos, Vector3.new(0, -8, 0), rayParams)
	if not hit then return nil end
	for _, zone in MovementConfig.Zones do
		if tongue < required(zone) and floorIsZone(hit.Instance, zone, pos.Y) then return zone end
	end
	return nil
end

---------------------------------------------------------------- islands reached (2026-12-20)
-- Owner: "dont let people tp to an island they havent done the grapple to get to yet". data.Reached[island name] is
-- set here, by the server, the first time you really stand on that island: inside its zone, feet on the ground, with
-- enough tongue for it, and at a position the move check believes (a client teleport is doubted for a second, and a
-- locked island sends you back before this runs). The Travel portal never takes you to an island that is not in the
-- list, so a portal trip can not be what marks it. Old saves start empty: grapple there once.
local travelByZone = {} -- [zone number] = its MovementConfig.Travel entry
for _, t in MovementConfig.Travel do
	if t.Zone then travelByZone[t.Zone] = t end
end
function markReached(plr, char, root, data, tongue: number)
	local reached = data.Reached
	for _, zone in MovementConfig.Zones do
		local dest = zone.Island and travelByZone[zone.Zone]
		if dest and not (reached and reached[dest.Key]) and tongue >= required(zone) and zone.Contains(root.Position) then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not (hum and hum.Health > 0 and hum.FloorMaterial ~= Enum.Material.Air) then return end
			local ys = Yoink()
			if ys.MovePlausible and not ys.MovePlausible(plr) then return end
			DataService.Update(plr, function(d)
				if type(d.Reached) ~= "table" then d.Reached = {} end
				d.Reached[dest.Key] = true
			end)
			return
		end
	end
end

local function check()
	ignoreCharacters()
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local data = DataService.Get(plr)
		if root and data then
			local tongue = data.Tongue or 0
			local zone = lockedZoneAt(root.Position, tongue) or lockedFloorAt(root.Position, tongue)
			if not zone then
				markReached(plr, char, root, data, tongue) -- 2026-12-20: note the island you stand on as reached
			else
				local need = required(zone)
				local feet, away = sendBackSpot(zone, tongue)
				if feet then
					placeCharacter(char, root, feet, away)
				else -- nothing standable found (warned once): the old way
					char:PivotTo(CFrame.new(zone.ReturnTo) * CFrame.Angles(0, math.pi, 0))
					trustMove(char)
					root.AssemblyLinearVelocity = Vector3.zero
				end
				local now = os.clock()
				if now - (lastSent[plr] or 0) > 2 then
					lastSent[plr] = now
					remotes.Notice:FireClient(plr, ("The %s needs %s 👅 (you have %s)"):format(zone.Name, Econ.Short(need), Econ.Short(math.floor(tongue))))
				end
			end
		end
	end
end

function GateService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder
	Players.PlayerRemoving:Connect(function(plr) lastSent[plr] = nil end)
	-- v163j: the map gates take their tongue need from EconomyConfig.Zones[n].Gate (the Garden went 300 -> 200 and
	-- its sign still said 300). The clients read the same attribute for the sign and the barrier.
	for _, zone in MovementConfig.Zones do
		local area = zone.Gate and workspace.Map:FindFirstChild(zone.Gate)
		local gate = area and area:FindFirstChild("Gate")
		local need = zone.Zone and Econ.Zones[zone.Zone] and Econ.Zones[zone.Zone].Gate
		if gate and need then gate:SetAttribute("RequiredLength", need) end
	end
	-- session 30: portal travel (picker on the client, checks here)
	local travel = remotes:FindFirstChild("Travel") or Instance.new("RemoteFunction")
	travel.Name = "Travel"
	travel.Parent = remotes
	local lastTravel = {}
	travel.OnServerInvoke = function(plr, key)
		if type(key) ~= "string" then return false, "" end
		if os.clock() - (lastTravel[plr] or 0) < 1.5 then return false, "" end
		local dest
		for _, t in MovementConfig.Travel do if t.Key == key then dest = t end end
		local data = DataService.Get(plr)
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not (dest and data and root) then return false, "" end
		-- only from near a portal (the client opens the picker there)
		local near = false
		-- 2026-12-17 launch audit: the portal glows are listed once (a whole-map scan on every travel cost ~50 ms)
		if not portalGlows then
			portalGlows = {}
			for _, d in workspace.Map:GetDescendants() do
				if d.Name == "PortalGlow" and d:IsA("BasePart") then table.insert(portalGlows, d) end
			end
			workspace.Map.DescendantAdded:Connect(function(d)
				if d.Name == "PortalGlow" and d:IsA("BasePart") then table.insert(portalGlows, d) end
			end)
		end
		for _, glow in portalGlows do
			if glow.Parent and (glow.Position - root.Position).Magnitude < 16 then near = true break end
		end
		local ys = Yoink()
		if ys.MovePlausible and not ys.MovePlausible(plr) then near = false end -- teleported there by the client
		if not near then return false, "Walk into a portal first!" end
		if (data.Tongue or 0) < dest.Need then
			return false, ("%s needs %s 👅 (you have %s)"):format(dest.Name, Econ.Short(dest.Need), Econ.Short(math.floor(data.Tongue or 0)))
		end
		-- 2026-12-20: only to islands you have reached yourself (the tongue message above comes first: without the
		-- tongue you could not grapple there anyway). Spawn is always open.
		if not MovementConfig.TravelReached(data, dest) then
			return false, if dest.How == "Walk" then ("Walk to the %s first!"):format(dest.Name)
				else ("Grapple to the %s first!"):format(dest.Name)
		end
		lastTravel[plr] = os.clock()
		-- 2026-12-15: the Spot is checked like the send-back spots (feet on the floor, room above); same facing as before
		local feet = spotFor("Travel:" .. dest.Key, dest.Spot, nil, Vector3.new(0, 0, -1))
		if feet then
			placeCharacter(char, root, feet, Vector3.new(0, 0, -1))
		else
			char:PivotTo(CFrame.new(dest.Spot))
			trustMove(char)
			root.AssemblyLinearVelocity = Vector3.zero
		end
		return true, "Welcome to " .. dest.Name .. "!"
	end
	task.spawn(function()
		while true do
			task.wait(0.25) -- 2026-12-17: was 0.5 (Breaker #6: a teleport had half a second inside)
			local ok, err = pcall(check)
			if not ok then warn("[GateService] " .. tostring(err)) end
		end
	end)
end

return GateService
