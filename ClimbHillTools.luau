--[[
	ClimbHillTools (ServerStorage.ClimbHillTools, ModuleScript, Studio Edit tools; the game never requires it)
	2026-12-16 island climb hills (owner: "Adjust each island to follow the pathing in the garden ... have the same number
	of hills as the garden, the same rarity ... Take the same number of swings to get up each top floor").
	Every island's hill is data (ReplicatedStorage.ClimbHills.<Island>) + art (its Art folder in the map). The game reads
	the markers from the map (ClimbConfig), these tools write them from the module and check the result.
	Vault: Systems/Island Climb Hills.md (the island-agent brief).

	Command bar / execute_luau (Edit):
	  local T = require(game.ServerStorage.ClimbHillTools)
	  print(T.Survey("Desert"))     -- island facts: hub, floor, arrival / exit, hill sector, ledge heights, shop + portal
	  print(T.Build("Desert"))      -- (re)makes Grapples / Tiers / SpawnAreas markers in the Art folder from the module
	  print(T.Validate("Desert"))   -- every check, one line each; the last line is "OK" or "FAIL (n)"
	  print(T.MovePortal("Desert")) -- the island's portal models to Layout.Portal (travel follows via MovementConfig)
	  print(T.MoveShop("Desert"))   -- IslandShops.LadybugWagon (+ its ring Center) to Layout.Shop
	  print(T.Export("Garden"))     -- the hill's markers as they are in the map, as module source (Grapples / Tiers /
	                                -- SpawnAreas), for a hill whose markers were placed by hand
	Modules are read from a fresh copy on every call, so a module edit counts at once (require would cache it).
	The spawn checks copy YoinkService's spot rules (goodGround, blockedAt, keep-clear circles, NoSpawnZone, ledge
	edges, areaGap); if those rules change there, change them here too.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local T = {}

---------------------------------------------------------------- helpers
local function fresh(mod: ModuleScript): any
	local c = mod:Clone()
	local ok, r = pcall(require, c)
	c:Destroy()
	if not ok then error(mod:GetFullName() .. ": " .. tostring(r)) end
	return r
end
-- ClimbConfig + YoinkConfig as they are now. Studio Edit keeps the first require of a module even after its source
-- changes, so ClimbConfig gets its own fresh YoinkConfig (a copy parented under it) instead of the cached one.
local function freshClimb(): (any, any)
	local y = (ReplicatedStorage:WaitForChild("YoinkConfig") :: ModuleScript):Clone()
	local c = (ReplicatedStorage:WaitForChild("ClimbConfig") :: ModuleScript):Clone()
	c.Source = (c.Source:gsub('require%(ReplicatedStorage:WaitForChild%("YoinkConfig"%)%)', 'require(script:WaitForChild("YoinkConfig"))', 1))
	y.Parent = c
	local ok, climb = pcall(require, c)
	local ok2, yc = pcall(require, y)
	c:Destroy()
	if not ok then error("ClimbConfig: " .. tostring(climb)) end
	if not ok2 then error("YoinkConfig: " .. tostring(yc)) end
	return climb, yc
end

function T.Def(name: string): any
	local folder = ReplicatedStorage:FindFirstChild("ClimbHills")
	local m = folder and folder:FindFirstChild(name)
	assert(m and m:IsA("ModuleScript"), "no ReplicatedStorage.ClimbHills." .. name)
	local d = fresh(m)
	assert(type(d) == "table" and type(d.Zone) == "number" and type(d.Art) == "table", name .. ": module needs Zone + Art")
	return d
end

local function walk(path: { string }, from: Instance?): Instance?
	local inst: Instance? = from or workspace
	for _, n in path do inst = inst and inst:FindFirstChild(n) end
	return inst
end

-- the island folder (Art minus its last name)
local function islandFolder(d): Instance?
	local p = table.clone(d.Art)
	table.remove(p)
	return walk(p)
end

local function flat(v: Vector3): Vector3 return Vector3.new(v.X, 0, v.Z) end
local function compass(hub: Vector3, p: Vector3): number
	return math.deg(math.atan2(p.X - hub.X, p.Z - hub.Z)) % 360
end
local function dirOf(c: number): Vector3
	local a = math.rad(c)
	return Vector3.new(math.sin(a), 0, math.cos(a))
end
-- is compass c inside the sector From -> To (clockwise as compass grows, wrapping past 360)?
local function inSector(c: number, s): boolean
	local w = (s.To - s.From) % 360
	return (c - s.From) % 360 <= w
end
local function v3(v: Vector3): string return ("(%.1f, %.1f, %.1f)"):format(v.X, v.Y, v.Z) end

local function mapParams(respect: boolean): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { workspace:FindFirstChild("Map") :: Instance }
	p.RespectCanCollide = respect
	return p
end

local function island(d): any
	-- a fresh MovementConfig: it (and EconomyConfig, YoinkConfig ...) finds its neighbours through script.Parent, so it is
	-- required from a scratch folder holding fresh copies of every ReplicatedStorage module + ClimbHills (Studio Edit
	-- keeps old requires)
	local tmp = Instance.new("Folder")
	for _, c in ReplicatedStorage:GetChildren() do
		if c:IsA("ModuleScript") or c.Name == "ClimbHills" then c:Clone().Parent = tmp end
	end
	local done, okM, MC = false, false, nil
	task.spawn(function()
		okM, MC = pcall(require, tmp:FindFirstChild("MovementConfig") :: ModuleScript)
		done = true
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < 5 do task.wait() end
	tmp:Destroy()
	if not done then error("MovementConfig did not load in 5 s (a module waits for something that is not in ReplicatedStorage)") end
	if not okM then error("MovementConfig: " .. tostring(MC)) end
	if d.Zone == 2 then return { Zone = 2, Name = "Garden", MC = MC } end
	for _, isl in MC.Islands do
		if isl.Zone == d.Zone then
			local r = table.clone(isl)
			r.MC = MC
			return r
		end
	end
	return { Zone = d.Zone, MC = MC }
end

-- the route into / out of this island (Map.IsletRoutes)
local function routes(zone: number): (Model?, Model?)
	local f = walk({ "Map", "IsletRoutes" })
	local into, out
	for _, r in (f and f:GetChildren() or {}) do
		if r:GetAttribute("ToZone") == zone then into = r end
		if r:GetAttribute("FromZone") == zone then out = r end
	end
	return into, out
end
local function routePart(r: Instance?, k: number, name: string): BasePart?
	local g = r and r:FindFirstChild("Grapples")
	g = g and g:FindFirstChild("Grapple_" .. k)
	local p = g and g:FindFirstChild(name, true)
	return if p and p:IsA("BasePart") then p else nil
end

---------------------------------------------------------------- Survey
function T.Survey(name: string): string
	local d = T.Def(name)
	local isl = island(d)
	local out = { ("%s (Zone %d)  Art %s"):format(name, d.Zone, table.concat(d.Art, ".")) }
	if not isl.Hub then table.insert(out, "(not an island: no hub in MovementConfig)") return table.concat(out, "\n") end
	local hub = isl.Hub
	table.insert(out, ("hub %s  floor Y %.1f  R %d (rim walls ~89-95)"):format(v3(hub), hub.Y, isl.R or 92))
	local into, outR = routes(d.Zone)
	local land = routePart(into, 3, "Landing")
	local st = routePart(outR, 1, "Start")
	if land then table.insert(out, ("arrival (islet route 3 landing) %s compass %.0f, %.0f studs out"):format(v3(land.Position), compass(hub, land.Position), flat(land.Position - hub).Magnitude)) end
	if st then table.insert(out, ("exit (next route's grapple 1 Start) %s compass %.0f, %.0f studs out"):format(v3(st.Position), compass(hub, st.Position), flat(st.Position - hub).Magnitude)) end
	local L = d.Layout or {}
	if L.HillSector then table.insert(out, ("hill sector compass %d -> %d (clockwise)"):format(L.HillSector.From, L.HillSector.To)) end
	local f = {}
	for k = 0, 4 do table.insert(f, ("%.1f"):format(hub.Y + 31 * k)) end
	table.insert(out, "ledge floors (foot, 1..4): " .. table.concat(f, " / "))
	local folder = islandFolder(d)
	local glow = folder and folder:FindFirstChild("PortalGlow")
	if glow then table.insert(out, ("portal now %s compass %.0f, %.0f out"):format(v3(glow.Position), compass(hub, glow.Position), flat(glow.Position - hub).Magnitude)) end
	local shops = folder and folder:FindFirstChild("IslandShops")
	for _, m in (shops and shops:GetChildren() or {}) do
		if m:IsA("Model") then
			local cf = m:GetBoundingBox()
			table.insert(out, ("shop %s now %s compass %.0f, %.0f out"):format(m.Name, v3(cf.Position), compass(hub, cf.Position), flat(cf.Position - hub).Magnitude))
		end
	end
	for _, c in (folder and folder:GetChildren() or {}) do
		if c:IsA("BasePart") and c.Name:match("^SpawnArea_") then
			table.insert(out, ("%s %s size %s compass %.0f, %.0f out"):format(c.Name, v3(c.Position), v3(c.Size), compass(hub, c.Position), flat(c.Position - hub).Magnitude))
		end
	end
	return table.concat(out, "\n")
end

---------------------------------------------------------------- Build
local function marker(parent: Instance, name: string, pos: Vector3, size: Vector3, cf: CFrame?)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf or CFrame.new(pos)
	p.Parent = parent
	return p
end
local function folderIn(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f :: Instance
end

-- writes the module's markers into the Art folder (HillMesh, Colliders and the guard walls are left alone)
function T.Build(name: string, opts: { force: boolean? }?): string
	local d = T.Def(name)
	if d.Markers == "map" and not (opts and opts.force) then
		return name .. ": markers are authored in the map (Markers = \"map\"); nothing built"
	end
	local parent = islandFolder(d)
	assert(parent, name .. ": the island folder " .. table.concat(d.Art, ".") .. " (minus its last name) is missing")
	local art = folderIn(parent, d.Art[#d.Art])
	art:SetAttribute("Zone", d.Zone)
	local gf, tf, sf = folderIn(art, "Grapples"), folderIn(art, "Tiers"), folderIn(art, "SpawnAreas")
	for _, f in { gf, tf, sf } do
		for _, c in f:GetChildren() do
			if c.Name:match("^Grapple_%d+$") or c.Name:match("^Tier%d+$") then c:Destroy() end
		end
	end
	local n = 0
	for k, g in d.Grapples or {} do
		local f = Instance.new("Folder")
		f.Name = "Grapple_" .. k
		marker(f, "Start", g.Start, Vector3.new(6, 1, 6))
		marker(f, "Anchor", g.Anchor, Vector3.new(2, 2, 2))
		marker(f, "Landing", g.Landing, Vector3.new(6, 1, 6))
		f.Parent = gf
		n += 1
	end
	for k, t in d.Tiers or {} do
		local f = Instance.new("Folder")
		f.Name = "Tier" .. k
		marker(f, "Zone", t.CFrame.Position, t.Size, t.CFrame)
		f.Parent = tf
	end
	for k = 0, 20 do
		local s = (d.SpawnAreas or {})[k]
		if s then marker(sf, "Tier" .. k, s.CFrame.Position, s.Size, s.CFrame) end
	end
	return ("%s: built %d grapples, %d tier zones, spawn areas in %s"):format(name, n, #(d.Tiers or {}), art:GetFullName())
end

---------------------------------------------------------------- Export
local function cfSrc(cf: CFrame): string
	local _, ry = cf:ToOrientation()
	local p = cf.Position
	if math.abs(ry) < 1e-4 then return ("CFrame.new(%.3f, %.3f, %.3f)"):format(p.X, p.Y, p.Z) end
	return ("CFrame.new(%.3f, %.3f, %.3f) * CFrame.Angles(0, %.5f, 0)"):format(p.X, p.Y, p.Z, ry)
end
local function vSrc(v: Vector3): string return ("Vector3.new(%.3f, %.3f, %.3f)"):format(v.X, v.Y, v.Z) end

function T.Export(name: string): string
	local d = T.Def(name)
	local art = walk(d.Art)
	assert(art, name .. ": no Art folder")
	local L = { "\tGrapples = {" }
	local gf = art:FindFirstChild("Grapples")
	for k = 1, 20 do
		local g = gf and gf:FindFirstChild("Grapple_" .. k)
		if not g then break end
		local s, a, l = g:FindFirstChild("Start", true), g:FindFirstChild("Anchor", true), g:FindFirstChild("Landing", true)
		table.insert(L, ("\t\t{ Start = %s, Anchor = %s, Landing = %s },"):format(vSrc(s.Position), vSrc(a.Position), vSrc(l.Position)))
	end
	table.insert(L, "\t},")
	table.insert(L, "\tTiers = {")
	local tf = art:FindFirstChild("Tiers")
	for k = 1, 20 do
		local t = tf and tf:FindFirstChild("Tier" .. k)
		if not t then break end
		local z = t:FindFirstChild("Zone")
		local cf, size
		if z and z:IsA("BasePart") then
			cf, size = z.CFrame, z.Size
		elseif t:IsA("Model") then
			cf, size = t:GetBoundingBox()
		elseif t:IsA("BasePart") then
			cf, size = t.CFrame, t.Size
		end
		if cf then
			table.insert(L, ("\t\t{ CFrame = %s, Size = %s%s },"):format(cfSrc(cf), vSrc(size), if z then "" else ", FromModel = true"))
		end
	end
	table.insert(L, "\t},")
	table.insert(L, "\tSpawnAreas = {")
	local sf = art:FindFirstChild("SpawnAreas")
	for k = 0, 20 do
		local s = sf and sf:FindFirstChild("Tier" .. k)
		if s and s:IsA("BasePart") then table.insert(L, ("\t\t[%d] = { CFrame = %s, Size = %s },"):format(k, cfSrc(s.CFrame), vSrc(s.Size))) end
	end
	table.insert(L, "\t},")
	return table.concat(L, "\n")
end

---------------------------------------------------------------- moving the portal / shop
local function turnAbout(hub: Vector3, from: number, to: number, dist: number?, curDist: number): CFrame
	-- rotate round the hub's vertical axis by (to - from) compass degrees, then slide along the new radius
	local turn = math.rad(to - from)
	local R = CFrame.new(hub) * CFrame.Angles(0, turn, 0) * CFrame.new(-hub) -- (+turn moves +Z toward +X: compass grows)
	local slide = if dist then dirOf(to) * (dist - curDist) else Vector3.zero
	return CFrame.new(slide) * R
end

function T.MovePortal(name: string): string
	local d = T.Def(name)
	local p = d.Layout and d.Layout.Portal
	assert(p and type(p.Compass) == "number", name .. ": set Layout.Portal = { Compass = deg, Dist = studs } first")
	local isl = island(d)
	assert(isl.Hub, name .. ": no hub")
	local folder = islandFolder(d)
	local glow = folder and folder:FindFirstChild("PortalGlow")
	assert(glow and glow:IsA("BasePart"), name .. ": no PortalGlow in the island folder")
	local hub = Vector3.new(isl.Hub.X, 0, isl.Hub.Z)
	local cur = compass(hub, glow.Position)
	local M = turnAbout(hub, cur, p.Compass, p.Dist or 72, flat(glow.Position - hub).Magnitude)
	local moved = {}
	for _, c in (folder :: Instance):GetChildren() do
		if c.Name:match("^Portal") then
			if c:IsA("Model") then c:PivotTo(M * c:GetPivot()) elseif c:IsA("BasePart") then c.CFrame = M * c.CFrame end
			table.insert(moved, c.Name)
		end
	end
	return ("%s: portal %s moved from compass %.0f to %.0f, %.0f out: %s"):format(name, folder and folder.Name or "?", cur,
		p.Compass, flat(glow.Position - hub).Magnitude, table.concat(moved, ", "))
end

function T.MoveShop(name: string): string
	local d = T.Def(name)
	local s = d.Layout and d.Layout.Shop
	assert(s and type(s.Compass) == "number", name .. ": set Layout.Shop = { Compass = deg, Dist = studs } first")
	local isl = island(d)
	assert(isl.Hub, name .. ": no hub")
	local folder = islandFolder(d)
	local shops = folder and folder:FindFirstChild("IslandShops")
	assert(shops and #shops:GetChildren() > 0, name .. ": no IslandShops (the Farm has none)")
	local hub = Vector3.new(isl.Hub.X, 0, isl.Hub.Z)
	local out = {}
	for _, wagon in shops:GetChildren() do
		if not wagon:IsA("Model") then continue end
		local cf = wagon:GetBoundingBox()
		-- like IslandBuilder: the counter's front faces the hub
		local front = wagon:FindFirstChild("LadybugLucy_Counter", true)
		local F = if front and front:IsA("BasePart") then front.CFrame.LookVector else wagon:GetPivot().LookVector
		local bc = hub + dirOf(s.Compass) * (s.Dist or 62)
		local yaw = math.atan2((hub - bc).X, (hub - bc).Z) - math.atan2(F.X, F.Z)
		local M = CFrame.new(Vector3.new(bc.X, 0, bc.Z)) * CFrame.Angles(0, yaw, 0) * CFrame.new(-cf.X, 0, -cf.Z)
		for _, r in wagon:GetDescendants() do
			local c = r:GetAttribute("Center")
			if typeof(c) == "Vector3" then r:SetAttribute("Center", M * c) end
		end
		if typeof(wagon:GetAttribute("Center")) == "Vector3" then wagon:SetAttribute("Center", M * wagon:GetAttribute("Center")) end
		wagon:PivotTo(M * wagon:GetPivot())
		local n = wagon:GetBoundingBox()
		table.insert(out, ("%s -> %s compass %.0f, %.0f out"):format(wagon.Name, v3(n.Position), compass(hub, n.Position), flat(n.Position - hub).Magnitude))
	end
	return name .. ": " .. table.concat(out, "; ")
end

---------------------------------------------------------------- the spawn rules (copied from YoinkService, see header)
local function spawnRules(extra: any?)
	local Climb, Y = freshClimb()
	local S = Y.Spawning
	local map = workspace:FindFirstChild("Map") :: Instance
	local ray = mapParams(true)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { map }
	local keep = {}
	local function add(m, pad)
		if m and m:IsA("Model") then
			local cf, sz = m:GetBoundingBox()
			table.insert(keep, { pos = cf.Position, r = math.max(sz.X, sz.Z) / 2 + pad })
		end
	end
	local hub = map:FindFirstChild("Hub")
	add(hub and hub:FindFirstChild("TravelPortal"), S.PORTAL_CLEAR)
	local fut = map:FindFirstChild("Future")
	for _, z in (fut and fut:GetChildren() or {}) do
		local pad = S.FUTURE_CLEAR + (S.FUTURE_BODY[tonumber(z.Name:match("^Zone(%d+)"))] or 12)
		add(z:FindFirstChild("PortalNewLook"), pad)
		local shops = z:FindFirstChild("IslandShops")
		for _, s in (shops and shops:GetChildren() or {}) do add(s, pad) end
	end
	local shops = map:FindFirstChild("Shops")
	for _, s in (shops and shops:GetChildren() or {}) do
		if s.Name ~= "LollipopGym" and s.Name ~= "CoachCricketField" then add(s, S.SHOP_CLEAR) end
	end
	local hills = Climb.GetHills()
	if extra then hills = table.clone(hills) table.insert(hills, extra) end
	for _, h in hills do
		for k = 1, h.top do
			local g = h.grapples[k]
			table.insert(keep, { pos = g.base, r = S.GRAPPLE_START_CLEAR or 18, dy = S.GRAPPLE_CLEAR_DY or 12, why = "grapple " .. k .. " Start" })
			table.insert(keep, { pos = g.landing.Position, r = S.GRAPPLE_LANDING_CLEAR or 12, dy = S.GRAPPLE_CLEAR_DY or 12, why = "grapple " .. k .. " Landing" })
		end
	end
	local R = { S = S, Climb = Climb, Y = Y }
	function R.noSpawn(pos: Vector3): string?
		for _, c in keep do
			if math.abs(pos.Y - c.pos.Y) < (c.dy or 25) and flat(pos - c.pos).Magnitude < c.r then return c.why or "portal / shop circle" end
		end
		for _, z in CollectionService:GetTagged("NoSpawnZone") do
			if z:IsA("BasePart") then
				local l = z.CFrame:PointToObjectSpace(pos)
				if math.abs(l.X) <= z.Size.X / 2 and math.abs(l.Z) <= z.Size.Z / 2 and math.abs(l.Y) <= z.Size.Y / 2 then return "NoSpawnZone" end
			end
		end
		return nil
	end
	function R.goodGround(hit: RaycastResult?): boolean
		if not hit or hit.Normal.Y < 0.8 then return false end
		local inst = hit.Instance
		local lake = map:FindFirstChild("Lake")
		if (lake and inst:IsDescendantOf(lake)) or inst.Material == Enum.Material.Water or inst.Name:find("Water") then return false end
		local m = inst:FindFirstAncestorWhichIsA("Model")
		local nm = inst.Name .. " " .. (if m then m.Name else "")
		return not (nm:find("Rock") or nm:find("Cliff") or nm:find("Rim"))
	end
	function R.blocked(g: Vector3, ground: Instance?): Instance?
		local r = S.OBJECT_CLEAR
		for _, q in workspace:GetPartBoundsInBox(CFrame.new(g + Vector3.new(0, 5, 0)), Vector3.new(r * 2, 8, r * 2), overlap) do
			if q == ground then continue end
			local e = q.ExtentsSize
			if q.Position.Y + e.Y / 2 <= g.Y + 1 then continue end
			if q.Transparency >= 1 and not q.CanCollide then continue end
			if e.X > 40 and e.Z > 40 then continue end
			return q
		end
		return nil
	end
	-- 2026-12-21: = YoinkService insideSolid (a critter-sized box above the ground touching a solid part, e.g. the next
	-- ledge's collider block: the "spawning in walls" bug on the Desert)
	local probe = Instance.new("Part")
	probe.Anchored, probe.CanCollide, probe.CanQuery, probe.CanTouch = true, false, false, false
	probe.Size = Vector3.new(3, 6, 3)
	function R.solid(g: Vector3, ground: Instance?): Instance?
		probe.CFrame = CFrame.new(g + Vector3.new(0, 3.6, 0))
		for _, q in workspace:GetPartsInPart(probe, overlap) do
			if q ~= ground and q.CanCollide then return q end
		end
		return nil
	end
	function R.nearEdge(g: Vector3): boolean
		local r = S.LEDGE_EDGE_CLEAR or 8
		for i = 0, 7 do
			local a = i * math.pi / 4
			for _, dd in { r * 0.5, r } do
				local hit = workspace:Raycast(Vector3.new(g.X + math.cos(a) * dd, g.Y + 3, g.Z + math.sin(a) * dd), Vector3.new(0, -40, 0), ray)
				if not hit or hit.Position.Y < g.Y - 4 then return true end
			end
		end
		return false
	end
	-- good spots in a spawn box (3-stud grid) + why the others failed; then how many critters fit area.gap apart
	function R.fit(part: BasePart, n: number, ledge: boolean)
		local s = part.Size
		local spots, why = {}, {}
		for x = -s.X / 2 + 2, s.X / 2 - 2, 3 do
			for z = -s.Z / 2 + 2, s.Z / 2 - 2, 3 do
				local top = part.CFrame * Vector3.new(x, s.Y / 2, z)
				local hit = workspace:Raycast(top, Vector3.new(0, -(s.Y + 30), 0), ray)
				local reason
				if not R.goodGround(hit) then
					reason = if hit then "ground " .. hit.Instance.Name else "no ground"
				else
					local g = (hit :: RaycastResult).Position
					reason = R.noSpawn(g + Vector3.new(0, 2, 0))
					if not reason then
						local b = R.blocked(g, (hit :: RaycastResult).Instance)
						if b then reason = "object " .. b.Name end
					end
					if not reason then
						local w = R.solid(g, (hit :: RaycastResult).Instance)
						if w then reason = "inside " .. w.Name end
					end
					if not reason and ledge and R.nearEdge(g) then reason = "ledge edge" end
					if not reason then table.insert(spots, g) end
				end
				if reason then why[reason] = (why[reason] or 0) + 1 end
			end
		end
		local gap = math.min(S.CRITTER_GAP, math.sqrt(s.X * s.Z / math.max(n, 1)) * 0.75)
		-- farthest-point picking from the box middle: how many spots stay `gap` apart
		local picked = {}
		if #spots > 0 then
			local best, bd = spots[1], math.huge
			for _, g in spots do
				local dd = (g - part.Position).Magnitude
				if dd < bd then best, bd = g, dd end
			end
			local function from(start: Vector3)
				local got = { start }
				while #got < n do
					local far, fd = nil, -1
					for _, g in spots do
						local m = math.huge
						for _, p in got do m = math.min(m, (g - p).Magnitude) end
						if m > fd then far, fd = g, m end
					end
					if not far or fd < gap then break end
					table.insert(got, far)
				end
				return got
			end
			picked = from(best)
			-- the middle can be an unlucky start (one corner blocked): then try the other spots too
			if #picked < n then
				for _, g in spots do
					local got = from(g)
					if #got > #picked then picked = got end
					if #picked >= n then break end
				end
			end
		end
		return #picked, #spots, gap, why
	end
	return R
end

---------------------------------------------------------------- Validate
function T.Validate(name: string): string
	local d = T.Def(name)
	local lines, fails, warns = {}, 0, 0
	local function ok(msg) table.insert(lines, "  ok    " .. msg) end
	local function bad(msg) fails += 1 table.insert(lines, "  FAIL  " .. msg) end
	local function warn_(msg) warns += 1 table.insert(lines, "  warn  " .. msg) end
	table.insert(lines, ("Validate %s (Zone %d)"):format(name, d.Zone))

	local art = walk(d.Art)
	if not art then
		bad("Art folder " .. table.concat(d.Art, ".") .. " is missing")
		table.insert(lines, ("FAIL (%d)"):format(fails))
		return table.concat(lines, "\n")
	end
	local hill = (freshClimb()).ReadHill({ Name = name, Zone = d.Zone, Path = d.Art })
	if not hill then
		bad("no hill: Art needs Grapples.Grapple_1.. with Anchor + Landing (run T.Build)")
		table.insert(lines, ("FAIL (%d)"):format(fails))
		return table.concat(lines, "\n")
	end
	local R = spawnRules(hill)
	local Climb = R.Climb
	if d.Enabled == false then warn_("module Enabled = false: the game skips this hill until you set it true") end
	local isl = island(d)
	local hub = isl.Hub
	local floorY = if hub then hub.Y else nil

	-- art
	for _, n in { "HillMesh", "Colliders" } do
		local f = art:FindFirstChild(n)
		if f and #f:GetDescendants() > 0 then ok(n .. ": " .. #f:GetDescendants() .. " objects") else bad(n .. " missing or empty") end
	end
	local guard = d.JumpGuard and walk(d.JumpGuard)
	local nGuard = 0
	for _, p in (guard and guard:GetDescendants() or {}) do
		if p:IsA("BasePart") then
			nGuard += 1
			if not (p.CanCollide and p.Transparency >= 0.95) then warn_("guard part " .. p.Name .. " is not invisible + collidable") break end
		end
	end
	if nGuard > 0 then ok("jump guard: " .. nGuard .. " walls (" .. guard:GetFullName() .. ")") else bad("no jump guard walls at " .. table.concat(d.JumpGuard or {}, ".")) end
	if guard and guard:IsDescendantOf(art) then bad("the jump guard must not be inside the Art folder (it would stretch the hill's box): put it beside it") end

	-- markers vs module
	if hill.top == 4 then ok("4 grapples (G1-G4)") else bad(("%d grapples (need 4, like the Garden)"):format(hill.top)) end
	local function near(a: Vector3, b: Vector3) return (a - b).Magnitude <= 0.6 end
	for k, g in hill.grapples do
		local m = (d.Grapples or {})[k]
		if not m then
			if d.Markers ~= "map" then bad(("G%d is in the map but not in the module (T.Export, then paste)"):format(k)) end
		elseif not (near(m.Start, g.base) and near(m.Anchor, g.anchor.Position) and near(m.Landing, g.landing.Position)) then
			bad(("G%d markers differ from the module (run T.Build, or T.Export if the map is right)"):format(k))
		end
	end

	-- heights, pads, paths
	local vis = mapParams(false)
	local col = mapParams(true)
	for k = 1, hill.top do
		local g = hill.grapples[k]
		local prevY = if k == 1 then floorY else hill.grapples[k - 1].landing.Position.Y
		local cliff = g.landing.Position.Y - g.base.Y
		if cliff >= 28 then ok(("G%d cliff %.1f studs"):format(k, cliff)) else bad(("G%d cliff %.1f studs: must be 28+ (a jump reaches ~27)"):format(k, cliff)) end
		if prevY and math.abs(g.base.Y - (prevY + (if k == 1 then 0.5 else 0))) > 3 then
			warn_(("G%d Start Y %.1f is not on the %s (Y %.1f)"):format(k, g.base.Y, if k == 1 then "island floor" else "ledge below", prevY))
		end
		if flat(g.anchor.Position - g.base).Magnitude > 14 then warn_(("G%d Anchor is %.1f studs (flat) from its Start: keep it 3-8 (right over the cliff foot)"):format(k, flat(g.anchor.Position - g.base).Magnitude)) end
		for _, pad in { { "Start", g.base }, { "Landing", g.landing.Position } } do
			local hit = workspace:Raycast(pad[2] + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), col)
			if not hit then bad(("G%d %s: no collidable floor under it"):format(k, pad[1]))
			elseif hit.Normal.Y < 0.85 then bad(("G%d %s: floor is a slope"):format(k, pad[1]))
			elseif math.abs(hit.Position.Y - (pad[2].Y - 0.5)) > 1.5 then warn_(("G%d %s: floor at Y %.1f, pad bottom at %.1f"):format(k, pad[1], hit.Position.Y, pad[2].Y - 0.5)) end
			local over = workspace:GetPartBoundsInBox(CFrame.new(pad[2] + Vector3.new(0, 3.6, 0)), Vector3.new(3, 6, 3), (function()
				local o = OverlapParams.new()
				o.FilterType = Enum.RaycastFilterType.Include
				o.FilterDescendantsInstances = { workspace:FindFirstChild("Map") :: Instance }
				o.RespectCanCollide = true
				return o
			end)())
			if #over > 0 then bad(("G%d %s: no headroom (%s is in the way)"):format(k, pad[1], over[1]:GetFullName())) end
			-- room round the pad: a frog turning to the cliff or landing must not step off a ledge (2026-12-16 test hill)
			local drop
			for i = 0, 15 do
				local a = i * math.pi / 8
				local q = pad[2] + Vector3.new(math.cos(a) * 5, 45, math.sin(a) * 5) -- (from above a cliff it stands by)
				local h2 = workspace:Raycast(q, Vector3.new(0, -55, 0), col)
				if not h2 or h2.Position.Y < pad[2].Y - 3 then drop = i * 22.5 break end
			end
			if drop then bad(("G%d %s: a drop within 5 studs of the pad (at %d deg): move it further onto the floor"):format(k, pad[1], drop)) end
		end
		-- the tongue's path Start -> Anchor and the yank Anchor -> Landing: no rock / collider on the way
		local function clear(a: Vector3, b: Vector3, skipEnd: number): Instance?
			for _, params in { vis, col } do
				local dir = b - a
				local len = dir.Magnitude - skipEnd
				if len > 0 then
					local hit = workspace:Raycast(a, dir.Unit * len, params)
					while hit and (hit.Instance.Transparency >= 0.95 and not hit.Instance.CanCollide) do
						local rest = len - (hit.Position - a).Magnitude - 0.05
						if rest <= 0 then hit = nil break end
						hit = workspace:Raycast(hit.Position + dir.Unit * 0.05, dir.Unit * rest, params)
					end
					if hit and not hit.Instance:IsDescendantOf(g.folder) then return hit.Instance end
				end
			end
			return nil
		end
		local b1 = clear(g.base + Vector3.new(0, 3, 0), g.anchor.Position, 3)
		if b1 then bad(("G%d tongue path Start -> Anchor hits %s"):format(k, b1:GetFullName())) else ok(("G%d tongue path clear"):format(k)) end
		local b2 = clear(g.anchor.Position + Vector3.new(0, 3, 0), g.landing.Position + Vector3.new(0, 3, 0), 1)
		if b2 then warn_(("G%d over-the-lip path Anchor -> Landing hits %s"):format(k, b2:GetFullName())) end
		-- the ledges: TierAt must say k on the landing and k - 1 at the start
		local onL = Climb.TierAt(hill, g.landing.Position + Vector3.new(0, 2.5, 0))
		local onS = Climb.TierAt(hill, g.base + Vector3.new(0, 2.5, 0))
		if onL == k and onS == k - 1 then ok(("G%d tier zones: start = ledge %d, landing = ledge %d"):format(k, k - 1, k))
		else bad(("G%d tier zones: start reads ledge %d (want %d), landing %d (want %d): fix Tiers[%d]"):format(k, onS, k - 1, onL, k, k)) end
	end

	-- spawn areas: the foot (2 critters) and every ledge + the summit (3 each)
	for k = 0, hill.top do
		local p = hill.spawns[k]
		local need = (Climb.SpawnSettings(k, hill.top)).Critters or 0
		if k == 0 then need = (R.Y.Spawning.FOOT_CRITTERS or {})[d.Zone] or need end -- 2026-12-17
		if not p then bad(("SpawnAreas.Tier%d missing"):format(k)) continue end
		local fit, nspots, gap, why = R.fit(p, need, k > 0)
		local whyT = {}
		for w, c in why do table.insert(whyT, w .. " x" .. c) end
		local msg = ("SpawnAreas.Tier%d: %d of %d critters fit %.1f apart (%d good spots%s)"):format(k, fit, need, gap, nspots,
			if #whyT > 0 then "; rejected: " .. table.concat(whyT, ", ") else "")
		-- (closer than the gap still spawns: YoinkService then takes the farthest spot it finds, or a sibling area)
		if fit >= need then ok(msg) elseif nspots >= need then warn_(msg .. ": they will spawn closer than the gap") else bad(msg) end
		if k > 0 then
			local t = Climb.TierAt(hill, p.Position - Vector3.new(0, p.Size.Y / 2 - 3, 0))
			if t ~= k then warn_(("SpawnAreas.Tier%d sits in ledge %d's zone (want %d)"):format(k, t, k)) end
		end
	end

	-- the island: hill inside the rim, exit + arrival kept free, ground spawns, portal, shop, travel spot
	if hub then
		local L = d.Layout or {}
		local maxR, inExit, sectorOut = 0, nil, 0
		local _, outR = routes(d.Zone)
		local into = routes(d.Zone)
		local st = routePart(outR, 1, "Start")
		local land = routePart(into, 3, "Landing")
		for _, f in { art:FindFirstChild("HillMesh"), art:FindFirstChild("Colliders") } do
			for _, p in (f and f:GetDescendants() or {}) do
				if p:IsA("BasePart") then
					local fr = flat(p.Position - hub).Magnitude + math.min(p.Size.X, p.Size.Z) / 2 * 0
					maxR = math.max(maxR, fr)
					if st and flat(p.Position - st.Position).Magnitude < 16 and p.Position.Y < st.Position.Y + 30 then inExit = p end
					if L.HillSector and fr > 14 and not inSector(compass(hub, p.Position), { From = L.HillSector.From - 12, To = L.HillSector.To + 12 }) then sectorOut += 1 end
				end
			end
		end
		if maxR <= 89 then ok(("hill parts within %.0f studs of the hub (rim ~89)"):format(maxR)) else bad(("hill part centres reach %.0f studs from the hub: keep inside the rim (<= 89)"):format(maxR)) end
		if inExit then bad("hill part " .. inExit.Name .. " is within 16 studs of the exit grapple Start") elseif st then ok("exit grapple Start clear") end
		if sectorOut > 0 then warn_(("%d hill parts outside Layout.HillSector (+-12 deg)"):format(sectorOut)) end
		if land then
			local a = compass(hub, land.Position)
			local hits = 0
			for _, f in { art:FindFirstChild("HillMesh"), art:FindFirstChild("Colliders") } do
				for _, p in (f and f:GetDescendants() or {}) do
					if p:IsA("BasePart") and flat(p.Position - hub).Magnitude > 50 and inSector(compass(hub, p.Position), { From = (a - 20) % 360, To = (a + 20) % 360 }) then hits += 1 end
				end
			end
			if hits == 0 then ok("arrival (islet 3) side clear of the hill") else bad(("%d hill parts within 20 deg of the arrival, 50+ studs out"):format(hits)) end
		end
		-- ground spawns: out of the hill sector, each fits its 2 critters
		local folder = islandFolder(d)
		for _, c in (folder and folder:GetChildren() or {}) do
			if c:IsA("BasePart") and c.Name:match("^SpawnArea_") then
				local need = (R.Y.Spawning.Default.Critters or 2)
				local fit, nspots, gap = R.fit(c, need, false)
				local where = compass(hub, c.Position)
				local inHill = L.HillSector and flat(c.Position - hub).Magnitude > 14 and inSector(where, L.HillSector)
				local msg = ("%s at compass %.0f: %d of %d critters fit %.1f apart (%d spots)%s"):format(c.Name, where, fit, need, gap, nspots, if inHill then ", INSIDE the hill sector" else "")
				if inHill or nspots < need then bad(msg) elseif fit < need then warn_(msg .. ": they will spawn closer than the gap") else ok(msg) end
			end
		end
		local glow = folder and folder:FindFirstChild("PortalGlow")
		if L.Portal and glow then
			local want = Vector3.new(hub.X, glow.Position.Y, hub.Z) + dirOf(L.Portal.Compass) * (L.Portal.Dist or 72)
			if flat(glow.Position - want).Magnitude <= 6 then ok("portal at Layout.Portal") else bad(("portal glow is %.0f studs from Layout.Portal (run T.MovePortal)"):format(flat(glow.Position - want).Magnitude)) end
		end
		if glow and L.HillSector and inSector(compass(hub, glow.Position), L.HillSector) then bad("the portal is inside the hill sector") end
		local shops = folder and folder:FindFirstChild("IslandShops")
		for _, m in (shops and shops:GetChildren() or {}) do
			if m:IsA("Model") then
				local cf = m:GetBoundingBox()
				if L.HillSector and inSector(compass(hub, cf.Position), L.HillSector) then bad(m.Name .. " is inside the hill sector") end
				if L.Shop then
					local want = hub + dirOf(L.Shop.Compass) * (L.Shop.Dist or 62)
					if flat(cf.Position - want).Magnitude <= 8 then ok(m.Name .. " at Layout.Shop") else bad(("%s is %.0f studs from Layout.Shop (run T.MoveShop)"):format(m.Name, flat(cf.Position - want).Magnitude)) end
				end
				for _, r in m:GetDescendants() do
					local c = r:GetAttribute("Center")
					if typeof(c) == "Vector3" and flat(c - cf.Position).Magnitude > 20 then bad(m.Name .. ": ring Center is " .. math.floor(flat(c - cf.Position).Magnitude) .. " studs from the shop (move it with T.MoveShop)") end
				end
			end
		end
		for _, t0 in isl.MC.Travel do
			if t0.Key == isl.Name then
				local t = { Spot = t0.Spot }
				if L.Portal and isl.Center then -- the spot MovementConfig will give once the game restarts (same formula)
					local a, r = math.rad(L.Portal.Compass), L.Portal.Dist or 72
					local P = Vector3.new(hub.X + math.sin(a) * r, isl.Center.Y, hub.Z + math.cos(a) * r)
					t.Spot = P + Vector3.new(hub.X - P.X, 0, hub.Z - P.Z).Unit * 14 + Vector3.new(0, 4, 0)
				end
				local hit = workspace:Raycast(t.Spot + Vector3.new(0, 6, 0), Vector3.new(0, -16, 0), mapParams(true))
				if hit and hit.Normal.Y > 0.85 then ok(("travel spot %s stands on %s"):format(v3(t.Spot), hit.Instance.Name)) else bad(("travel spot %s has no flat floor (GateService will search round it)"):format(v3(t.Spot))) end
				if glow and flat(t.Spot - glow.Position).Magnitude > 25 then warn_(("travel spot is %.0f studs from the portal: set Layout.Portal to where the portal is"):format(flat(t.Spot - glow.Position).Magnitude)) end
			end
		end
		local walls = walk({ "Map", "IslandWalls", "Zone" .. d.Zone })
		if walls and #walls:GetDescendants() > 0 then ok("rim walls Map.IslandWalls.Zone" .. d.Zone .. ": " .. #walls:GetDescendants() .. " parts") else bad("rim walls Map.IslandWalls.Zone" .. d.Zone .. " missing") end
		local cf, size = hill.center, hill.radius
		if hill.radius > 200 then bad(("the hill's box is huge (radius %.0f): something in the Art folder is far away or very tall"):format(hill.radius)) else ok(("hill box radius %.0f around %s"):format(size, v3(cf))) end
	end

	-- odds (for the record)
	local rows = {}
	for k = 1, hill.top do
		local o = Climb.RarityOdds(d.Zone, k, hill.top)
		local tot, parts = 0, {}
		for _, w in o do tot += w end
		for _, r in R.Y.RARITY_ORDER do
			if o[r] then table.insert(parts, ("%s %.0f"):format(r, o[r] / tot * 100)) end
		end
		table.insert(rows, ("L%d %s"):format(k, table.concat(parts, "/")))
	end
	table.insert(lines, "  odds  " .. table.concat(rows, " | "))
	table.insert(lines, if fails == 0 then ("OK (%d warnings)"):format(warns) else ("FAIL (%d, %d warnings)"):format(fails, warns))
	return table.concat(lines, "\n")
end

---------------------------------------------------------------- ground floors (2026-12-16, data in GroundLayouts)
-- d, the layout and a fresh copy of the Ground tools
local function ground(name: string): (any, any, any)
	local d = T.Def(name)
	local all = fresh(script:WaitForChild("GroundLayouts") :: ModuleScript)
	return d, all[name] or { Middle = { 25, -20 }, PortalFrontWas = 0, Pieces = {}, Spawns = {} }, fresh(script:WaitForChild("Ground") :: ModuleScript)
end
function T.SurveyGround(name: string): string local d, _, G = ground(name) return G.Survey(d) end
function T.LayoutGround(name: string): string local d, L, G = ground(name) return G.Layout(d, L) end
function T.ValidateGround(name: string): string local d, L, G = ground(name) local R = spawnRules() return G.Validate(d, L, R, R.S.FUTURE_BODY[d.Zone]) end
function T.PlanGround(name: string, withHill: boolean?): string local d, L, G = ground(name) return G.Plan(d, L, withHill) end

return T
