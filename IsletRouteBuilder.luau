--[[
	IsletRouteBuilder (ServerStorage, ModuleScript), 2026-12-15 — an EDIT-TIME tool, not used by the running game.
	Owner: "change the way you get from new island to new island. Have there be 3 slightly bigger than right now islands
	in between each island, and use the grapple system to get to them. So you'll need 3 grapples to get to new major
	islands ... have the distance between each island be shorter and have them be higher up so that you'll grapple in a
	steep manner." Owner decisions: pull the islands closer (option A), every hop climbs ~30 studs (no jump reaches).

	Run() (command bar / MCP, Edit mode, after MovementConfig has the v2 layout = MovementConfig.Route):
	  1. backs up and removes the old links: Map.Future.SpiralSteps (Farm -> Arctic), ZoneN_Placeholder.Path (7-15),
	     Map.IslandWalls.Islet_* (the old resting islets' walls) -> ServerStorage.Backup_2026-12-15_IsletRoutes
	  2. moves every island from the Jungle on (Zones 4-15: the whole ZoneN_Placeholder folder - floor, decor, portal,
	     shops, spawn areas, lock label - plus its Map.IslandWalls.ZoneN walls and any Map.Plants on it) with
	     MovementConfig's Move transform (new hub, turned so the side it is entered from faces the island before)
	  3. rim walls: the only gap left on each island is where islet 3 of its route arrives (the Farm also keeps its
	     stairs gap); every old bridge gap is closed with columns cloned from the walls next to it
	  4. builds Map.IsletRoutes.Route_<From>_<To> for every link: 3 islets (ServerStorage.GrappleIsletKit.<Theme> models
	     with Top / Anchor / Landing / Start markers if the kit is there, else a stud placeholder islet), the grapple
	     markers (Grapple_k: Start, Anchor, Landing), the islet volumes (Tiers.Tierk.Zone) and invisible islet walls
	  5. lifts the Moon if the top island now comes near it
	Rerun(): RebuildRoutes() only rebuilds step 4 (e.g. when the islet kit arrives). Undo(): puts the islands and walls
	back from the backup (MovementConfig must be reverted by hand: delete its "islet routes (layout v2)" block).
]]
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")

local B = {}
local BACKUP = "Backup_2026-12-15_IsletRoutes"
local V = Vector3.new

local function fresh(name: string)
	local c = RS:FindFirstChild(name):Clone()
	c.Name = name .. "_IRB"
	c.Parent = RS
	local ok, m = pcall(require, c)
	c:Destroy()
	assert(ok, m)
	return m
end
local function angOf(v: Vector3): number return math.atan2(v.X, v.Z) end
local function deg360(a: number): number return math.deg(a) % 360 end
local function flatUnit(v: Vector3): Vector3
	local f = V(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.zAxis
end
local function angDiffDeg(a, b) return math.abs((a - b + 180) % 360 - 180) end

local function backupFolder(): Folder
	local f = SS:FindFirstChild(BACKUP)
	if not f then
		f = Instance.new("Folder")
		f.Name = BACKUP
		f:SetAttribute("Note", "2026-12-15 islet routes: old island links + the island walls before the move. IsletRouteBuilder.Undo() uses this.")
		f.Parent = SS
	end
	return f
end

---------------------------------------------------------------- moving things
local function moveAttrs(inst: Instance, T: CFrame)
	for k, v in inst:GetAttributes() do
		if typeof(v) == "Vector3" and (k:find("Cent") or k:find("Pos") or k:find("Spot") or k:find("Hub")) then
			inst:SetAttribute(k, T * v)
		end
	end
end
local function xform(root: Instance, T: CFrame)
	moveAttrs(root, T)
	local n = 0
	if root:IsA("BasePart") then root.CFrame = T * root.CFrame end
	for _, d in root:GetDescendants() do
		moveAttrs(d, T)
		if d:IsA("BasePart") then
			d.CFrame = T * d.CFrame
			n += 1
			if n % 800 == 0 then task.wait() end
		elseif d:IsA("Model") and not d.PrimaryPart then
			d.WorldPivot = T * d.WorldPivot
		end
	end
	if root:IsA("Model") and not root.PrimaryPart then root.WorldPivot = T * root.WorldPivot end
end

---------------------------------------------------------------- rim walls
-- columns round a hub: { part, a (deg 0-360, atan2(x, z) like GapsDeg) }
local function columns(folder: Instance, hub: Vector3)
	local list = {}
	for _, p in folder:GetDescendants() do
		if p:IsA("BasePart") then
			local d = V(p.Position.X - hub.X, 0, p.Position.Z - hub.Z)
			if d.Magnitude > 20 then table.insert(list, { part = p, a = deg360(angOf(d)), r = d.Magnitude }) end
		end
	end
	table.sort(list, function(x, y) return x.a < y.a end)
	return list
end
-- keep = { { c = deg, h = half width deg } }: open those, close everything else
local function setGaps(folder: Instance, hub: Vector3, keep)
	local function kept(a) for _, k in keep do if angDiffDeg(a, k.c) <= k.h then return true end end return false end
	-- 1) open the wanted gaps
	for _, c in columns(folder, hub) do
		if kept(c.a) then c.part:Destroy() end
	end
	-- 2) close the rest: any hole wider than 1.7x the usual spacing, outside a wanted gap
	local cols = columns(folder, hub)
	if #cols < 3 then return end
	local steps = {}
	for i = 1, #cols do
		local nx = cols[i % #cols + 1]
		table.insert(steps, (nx.a - cols[i].a) % 360)
	end
	table.sort(steps)
	local step = math.max(steps[math.ceil(#steps / 2)], 0.5)
	for i = 1, #cols do
		local a0, nx = cols[i], cols[i % #cols + 1]
		local span = (nx.a - a0.a) % 360
		if span > step * 1.7 then
			local count = math.floor(span / step + 0.5) - 1
			for j = 1, count do
				local a = (a0.a + span * j / (count + 1)) % 360
				if not kept(a) then
					local src = if j <= count / 2 then a0.part else nx.part
					local srcA = if src == a0.part then a0.a else nx.a
					local q = src:Clone()
					q.CFrame = CFrame.new(hub) * CFrame.Angles(0, math.rad(a - srcA), 0) * CFrame.new(-hub) * src.CFrame
					q.Parent = src.Parent
				end
			end
		end
	end
	-- 3) write GapsDeg (for people reading the map)
	local gaps = {}
	for _, k in keep do table.insert(gaps, ("%d..%d"):format(math.floor(k.c - k.h), math.ceil(k.c + k.h))) end
	folder:SetAttribute("GapsDeg", table.concat(gaps, ", "))
end

---------------------------------------------------------------- islets
local THEME_COLOR = {
	Jungle = { Color3.fromRGB(92, 170, 70), Color3.fromRGB(110, 84, 58) }, Safari = { Color3.fromRGB(206, 182, 96), Color3.fromRGB(150, 104, 62) },
	Arctic = { Color3.fromRGB(236, 244, 250), Color3.fromRGB(150, 170, 190) }, Desert = { Color3.fromRGB(236, 206, 142), Color3.fromRGB(196, 128, 74) },
	Haunted = { Color3.fromRGB(72, 64, 88), Color3.fromRGB(46, 36, 52) }, Reef = { Color3.fromRGB(240, 220, 160), Color3.fromRGB(80, 150, 170) },
	Dino = { Color3.fromRGB(120, 150, 70), Color3.fromRGB(120, 80, 50) }, Circus = { Color3.fromRGB(240, 120, 150), Color3.fromRGB(150, 90, 160) },
	Volcano = { Color3.fromRGB(70, 60, 60), Color3.fromRGB(150, 60, 40) }, Sakura = { Color3.fromRGB(250, 190, 210), Color3.fromRGB(120, 90, 80) },
	Cosmic = { Color3.fromRGB(70, 60, 130), Color3.fromRGB(40, 30, 80) }, Celestial = { Color3.fromRGB(250, 240, 200), Color3.fromRGB(200, 200, 230) },
}
-- which kit theme (GrappleIsletKit.<Theme>, RockSlide.<Theme>) each route uses, by the island it goes to
local KIT_THEME = { Jungle = "Grass", Safari = "Sand", Arctic = "Snow", Desert = "Sand", Haunted = "Fantasy", Reef = "Sand",
	Dino = "Grass", Circus = "Fantasy", Volcano = "Fantasy", Sakura = "Grass", Cosmic = "Fantasy", Celestial = "Fantasy" }
local function part(parent, name, size, cf, color, o)
	o = o or {}
	local p = Instance.new("Part")
	p.Name = name
	if o.shape then p.Shape = o.shape end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = o.material or Enum.Material.Plastic
	p.Anchored = true
	p.CanCollide = o.collide ~= false
	p.CanQuery = o.collide ~= false
	p.CanTouch = false
	p.Transparency = o.tr or 0
	p.TopSurface = if o.studs then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local function marker(parent, name, pos: Vector3, yaw: number)
	return part(parent, name, V(2, 0.2, 2), CFrame.new(pos) * CFrame.Angles(0, yaw, 0), Color3.fromRGB(255, 80, 200), { collide = false, tr = 1 })
end

-- a stud placeholder islet (until ServerStorage.GrappleIsletKit has the theme): floor top at `floorY`, centre c,
-- `back` = flat direction toward the island / islet before (the side you grapple up)
local function placeholderIslet(theme: string, c: Vector3, floorY: number, back: Vector3, _R: number)
	local col = THEME_COLOR[theme] or THEME_COLOR.Jungle
	local m = Instance.new("Model")
	m:SetAttribute("Placeholder", true)
	-- same layout as the kit: local -Z = back (the side you grapple up), Top 17.2 x 19.2, Anchor at (0.15, 4, -14.2)
	local base = CFrame.new(c.X, floorY, c.Z) * CFrame.Angles(0, angOf(-back), 0)
	part(m, "Top", V(17.2, 4, 19.2), base * CFrame.new(0, -2, 0), col[1], { studs = true })
	part(m, "Rock1", V(15, 9, 16), base * CFrame.new(0, -8.5, 0) * CFrame.Angles(0, 0.3, 0), col[2])
	part(m, "Rock2", V(10, 9, 11), base * CFrame.new(0.6, -17, -0.4) * CFrame.Angles(0, 0.9, 0), col[2])
	part(m, "Rock3", V(5, 7, 5), base * CFrame.new(-0.4, -24.5, 0.5) * CFrame.Angles(0, 0.2, 0), col[2])
	-- the cliffhanger: a rock spur out past the lip, its tip 4 studs over the floor
	part(m, "Spur", V(4, 9, 6), base * CFrame.new(0.15, -1, -12), col[2])
	local lip = part(m, "Anchor", V(3, 2.4, 2.4), base * CFrame.new(0.15, 4, -14.2), col[2]:Lerp(Color3.new(1, 1, 1), 0.15))
	m.Name = "Islet"
	m.PrimaryPart = lip
	return m, lip
end

-- an islet from the kit if there is one: { model, anchor (BasePart), landing (Vector3?), start (Vector3?) }
local function kitIslet(island: string, theme: string, c: Vector3, floorY: number, back: Vector3, R: number, index: number)
	local kit = SS:FindFirstChild("GrappleIsletKit")
	local src = kit and (kit:FindFirstChild(theme) or kit:FindFirstChild("Default"))
	if src and not src:IsA("Model") then
		local list = {}
		for _, x in src:GetChildren() do if x:IsA("Model") then table.insert(list, x) end end
		src = if #list > 0 then list[(index - 1) % #list + 1] else nil
	end
	if src and src:IsA("Model") and src:FindFirstChild("Top", true) and src:FindFirstChild("Anchor", true) then
		local m = src:Clone()
		local top, anchor = m:FindFirstChild("Top", true), m:FindFirstChild("Anchor", true)
		-- the kit's markers are offsets from the Top pivot, Landing at y 0: the Top pivot is the floor surface
		local topPos = if top:IsA("BasePart") then top.Position elseif top:IsA("Attachment") then top.WorldPosition else top:GetPivot().Position
		local kd = flatUnit((if anchor:IsA("Attachment") then anchor.WorldPosition else anchor.Position) - topPos)
		local turn = angOf(back) - angOf(kd)
		local T = CFrame.new(c.X, floorY, c.Z) * CFrame.Angles(0, turn, 0) * CFrame.new(-topPos)
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then d.CFrame = T * d.CFrame end
		end
		if not m.PrimaryPart then m.WorldPivot = T * m.WorldPivot end
		for _, n in { "Top", "Anchor", "Landing", "Start" } do -- the kit markers are 1-stud Parts
			local mk = m:FindFirstChild(n, true)
			if mk and mk:IsA("BasePart") then mk.CanCollide, mk.CanQuery, mk.CanTouch, mk.Transparency = false, false, false, 1 end
		end
		local landing, start = m:FindFirstChild("Landing", true), m:FindFirstChild("Start", true)
		local function wp(x) return x and (if x:IsA("Attachment") then x.WorldPosition elseif x:IsA("BasePart") then x.Position else nil) end
		return { model = m, anchor = anchor, landing = wp(landing), start = wp(start), kit = true }
	end
	local m, lip = placeholderIslet(island, c, floorY, back, R)
	return { model = m, anchor = lip }
end

-- invisible walls round an islet (can't walk off); `open` = { c = deg, h = half deg } left open (islet 3 -> island)
local wallTpl
local function isletWalls(parent: Instance, c: Vector3, floorY: number, R: number, open)
	local n = 14
	local r = R + 0.8
	local h = 106
	for i = 0, n - 1 do
		local a = 360 * i / n
		if not (open and angDiffDeg(a, open.c) <= open.h) then
			local q = if wallTpl then wallTpl:Clone() else Instance.new("Part")
			q.Name = "IsletWall"
			q.Size = V(2, h, 2 * math.pi * r / n + 0.4)
			local ar = math.rad(a)
			local p = V(c.X + math.sin(ar) * r, floorY - 6 + h / 2, c.Z + math.cos(ar) * r)
			q.CFrame = CFrame.lookAt(p, V(c.X, p.Y, c.Z)) * CFrame.Angles(0, math.rad(90), 0)
			q.Anchored, q.CanCollide, q.Transparency, q.CastShadow = true, true, 1, false
			q.Parent = parent
		end
	end
end

-- grapple 1's Start on the start island: the nearest standable spot to the planned one (floor at the island's height,
-- flat, room above), walking it in toward the hub / sideways a little if decor is in the way
local function islandStart(planned: Vector3, dir: Vector3, floorY: number, ignore)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	rp.RespectCanCollide = true
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = ignore
	op.RespectCanCollide = true
	local side = dir:Cross(Vector3.yAxis).Unit
	for back = 0, 36, 3 do
		for _, s in { 0, 4, -4, 8, -8 } do
			local p = planned - dir * back + side * s
			local hit = workspace:Raycast(V(p.X, floorY + 20, p.Z), V(0, -30, 0), rp)
			if hit and hit.Normal.Y > 0.95 and math.abs(hit.Position.Y - floorY) < 4 then
				local box = workspace:GetPartBoundsInBox(CFrame.new(hit.Position + V(0, 3.4, 0)), V(4, 5.6, 4), op)
				if #box == 0 then return hit.Position end
			end
		end
	end
	return V(planned.X, floorY, planned.Z)
end

---------------------------------------------------------------- the routes
function B.RebuildRoutes()
	local MC = fresh("MovementConfig")
	assert(MC.Route and MC.Routes, "MovementConfig has no islet-route layout")
	local RT = MC.Route
	local map = workspace.Map
	local old = map:FindFirstChild("IsletRoutes")
	if old then old:Destroy() end
	local root = Instance.new("Folder")
	root.Name = "IsletRoutes"
	root:SetAttribute("Note", "2026-12-15 islet routes, built by ServerStorage.IsletRouteBuilder (MovementConfig.Route numbers). GrappleService / ClimbConfig read these.")
	local wallsRoot = map:FindFirstChild("IslandWalls")
	for _, w in wallsRoot:GetChildren() do
		if w.Name:match("^Route_") then w:Destroy() end
	end
	for _, d in wallsRoot:GetDescendants() do
		if d:IsA("BasePart") then wallTpl = d break end
	end
	local ignore = {}
	for _, p in game:GetService("Players"):GetPlayers() do if p.Character then table.insert(ignore, p.Character) end end
	local report = {}
	for _, r in MC.Routes do
		local name = ("Route_%s_%s"):format(r.FromName, r.ToName)
		local m = Instance.new("Model")
		m.Name = name
		m:SetAttribute("Kind", "Route")
		m:SetAttribute("FromZone", r.From)
		m:SetAttribute("ToZone", r.To)
		m:SetAttribute("FromName", r.FromName)
		m:SetAttribute("ToName", r.ToName)
		m:SetAttribute("Zone", r.To)
		m:SetAttribute("Theme", KIT_THEME[r.ToName] or "Grass") -- the islet kit / rock-slide theme
		local geo = MC.RouteGeometry(r.A, r.B)
		local isletsF = Instance.new("Folder") isletsF.Name = "Islets" isletsF.Parent = m
		local grapplesF = Instance.new("Folder") grapplesF.Name = "Grapples" grapplesF.Parent = m
		local tiersF = Instance.new("Folder") tiersF.Name = "Tiers" tiersF.Parent = m
		local walls = Instance.new("Folder")
		walls.Name = name
		walls:SetAttribute("Note", "2026-12-15 invisible walls round the islets of " .. name .. " (IsletRouteBuilder)")
		local prevStart = islandStart(geo.start, geo.dir, r.A.Y, ignore)
		for k, it in geo.islets do
			local back = -geo.dir
			local got = kitIslet(r.ToName, KIT_THEME[r.ToName] or "Grass", it.center, it.floor, back, RT.ISLET_R, k)
			got.model.Name = "Islet_" .. k
			got.model.Parent = isletsF
			local g = Instance.new("Model")
			g.Name = "Grapple_" .. k
			local yaw = angOf(geo.dir)
			marker(g, "Start", prevStart, yaw)
			local anchor = got.anchor
			-- the grapple model's Anchor is a marker on the cliffhanger rock (the rock itself stays in the islet);
			-- kit markers may be Parts or Attachments
			local acf = if anchor:IsA("Attachment") then anchor.WorldCFrame else anchor.CFrame
			local am = marker(g, "Anchor", acf.Position, yaw)
			am.Size = if anchor:IsA("BasePart") then anchor.Size else V(3, 2.4, 2.4)
			am.CFrame = acf
			marker(g, "Landing", got.landing or it.landing, yaw)
			g.PrimaryPart = am
			g.Parent = grapplesF
			local t = Instance.new("Folder")
			t.Name = "Tier" .. k
			local z = part(t, "Zone", V(2 * RT.ISLET_R + 4, 26, 2 * RT.ISLET_R + 4), CFrame.new(it.center.X, it.floor + 9, it.center.Z) * CFrame.Angles(0, yaw, 0),
				Color3.new(1, 1, 1), { collide = false, tr = 1 })
			z:SetAttribute("Note", "islet volume for ClimbConfig.TierAt")
			t.Parent = tiersF
			isletWalls(walls, it.center, it.floor, RT.ISLET_R, if k == 3 then { c = deg360(angOf(geo.dir)), h = 50 } else nil)
			prevStart = got.start or it.start
			table.insert(report, ("%s islet %d: floor %.1f, centre %.0f, %.0f%s"):format(name, k, it.floor, it.center.X, it.center.Z, if got.kit then " (kit)" else " (placeholder)"))
		end
		m.Parent = root
		walls.Parent = wallsRoot
	end
	root.Parent = map
	return report
end

---------------------------------------------------------------- run / undo
function B.Run()
	local map = workspace.Map
	local future = map.Future
	assert(not future:GetAttribute("IsletRoutesV2"), "already moved (Map.Future.IsletRoutesV2): use RebuildRoutes() or Undo()")
	local MC = fresh("MovementConfig")
	assert(MC.Route and MC.Islands, "MovementConfig has no islet-route layout yet")
	local RT = MC.Route
	local bk = backupFolder()
	local walls = map.IslandWalls

	-- 1) back up the walls as they are, then take the old links out
	local wallsCopy = Instance.new("Folder")
	wallsCopy.Name = "IslandWalls_before"
	for _, w in walls:GetChildren() do w:Clone().Parent = wallsCopy end
	wallsCopy.Parent = bk
	local links = Instance.new("Folder")
	links.Name = "OldLinks"
	links.Parent = bk
	if future:FindFirstChild("SpiralSteps") then future.SpiralSteps.Parent = links end
	for _, z in future:GetChildren() do
		local p = z:FindFirstChild("Path")
		if p then p.Name = z.Name .. "_Path" p.Parent = links end
	end
	for _, w in walls:GetChildren() do
		if w.Name:match("^Islet_") then w.Parent = links end
	end
	task.wait()

	-- 2) move the islands (and what stands on them)
	local moved = {}
	for _, isl in MC.Islands do
		local T = isl.Move
		if T then
			local old = MC.V1[isl.Zone]
			local folder = future:FindFirstChild("Zone" .. isl.Zone .. "_Placeholder")
			local extra = {}
			local plants = map:FindFirstChild("Plants")
			if plants then
				for _, p in plants:GetChildren() do
					local pos = if p:IsA("BasePart") then p.Position elseif p:IsA("Model") then p:GetPivot().Position else nil
					if pos and V(pos.X - old.Hub.X, 0, pos.Z - old.Hub.Z).Magnitude < 96 and pos.Y > old.Hub.Y - 6 and pos.Y < old.Hub.Y + 70 then
						table.insert(extra, p)
					end
				end
			end
			if folder then
				xform(folder, T)
				folder:SetAttribute("IsletRouteMove", T)
			end
			for _, p in extra do xform(p, T) end
			local wf = walls:FindFirstChild("Zone" .. isl.Zone)
			if wf then
				xform(wf, T)
				wf:SetAttribute("Centre", isl.Hub)
			end
			table.insert(moved, ("%s: hub %.0f, %.0f, %.0f -> %.0f, %.0f, %.0f (%d plants)"):format(isl.Name, old.Hub.X, old.Hub.Y, old.Hub.Z, isl.Hub.X, isl.Hub.Y, isl.Hub.Z, #extra))
			task.wait()
		end
	end

	-- 3) wall gaps: islet 3's arrival only (+ the Farm's stairs)
	local half = math.deg(math.atan((RT.ISLET_R + 3) / RT.RIM_R))
	for i, isl in MC.Islands do
		local wf = walls:FindFirstChild("Zone" .. isl.Zone)
		if wf then
			local keep = {}
			local prev = MC.Islands[i - 1]
			if prev then table.insert(keep, { c = deg360(angOf(prev.Hub - isl.Hub)), h = half }) end
			if isl.Zone == 3 then
				local stairs = future:FindFirstChild("Zone3_Placeholder") and future.Zone3_Placeholder:FindFirstChild("FarmStairs")
				if stairs then
					local sp = stairs:GetPivot().Position
					table.insert(keep, { c = deg360(angOf(sp - isl.Hub)), h = 8 })
				end
			end
			setGaps(wf, isl.Hub, keep)
		end
	end

	-- 4) the routes
	local report = B.RebuildRoutes()

	-- 5) the Moon stays well above the top island
	local moon = future:FindFirstChild("Moon")
	if moon then
		local top = MC.Islands[#MC.Islands].Hub
		local mp = moon:GetPivot().Position
		local near = false
		for _, isl in MC.Islands do
			if V(mp.X - isl.Hub.X, 0, mp.Z - isl.Hub.Z).Magnitude < 250 and math.abs(mp.Y - isl.Hub.Y) < 200 then near = true end
		end
		if near then moon:PivotTo(moon:GetPivot() + V(0, top.Y + 300 - mp.Y, 0)) table.insert(moved, "Moon lifted to y " .. math.floor(top.Y + 300)) end
	end

	future:SetAttribute("IsletRoutesV2", true)
	return { moved = moved, routes = report }
end

function B.Undo()
	local map = workspace.Map
	local future = map.Future
	local bk = SS:FindFirstChild(BACKUP)
	assert(bk, "no backup")
	for _, z in future:GetChildren() do
		local T = z:GetAttribute("IsletRouteMove")
		if typeof(T) == "CFrame" then
			xform(z, T:Inverse())
			z:SetAttribute("IsletRouteMove", nil)
		end
	end
	local r = map:FindFirstChild("IsletRoutes")
	if r then r:Destroy() end
	local wallsCopy = bk:FindFirstChild("IslandWalls_before")
	if wallsCopy then
		map.IslandWalls:ClearAllChildren()
		for _, w in wallsCopy:GetChildren() do w:Clone().Parent = map.IslandWalls end
	end
	local links = bk:FindFirstChild("OldLinks")
	if links then
		for _, x in links:GetChildren() do
			if x.Name == "SpiralSteps" then x.Parent = future
			elseif x.Name:match("_Path$") then
				local z = future:FindFirstChild((x.Name:gsub("_Path$", "")))
				if z then x.Name = "Path" x.Parent = z end
			end
		end
	end
	future:SetAttribute("IsletRoutesV2", nil)
	-- (Plants moved with an island and the Moon are not moved back)
end

return B
