--[[
	ClimbHillTools.Ground (ModuleScript under ServerStorage.ClimbHillTools, Studio Edit tools; the game never requires it)
	2026-12-16 ground floors (owner: "For the bottom floor of all of the mountain areas, rearrange it ... 3 spawns of
	critters on the right, 3 spawns of critters on the left, and have them spread out evenly so that they move towards the
	middle. And don't let them spawn near any decor ... make sure all the decor faces towards where you enter the island").
	The layouts are data: ClimbHillTools.GroundLayouts. Use them through ClimbHillTools:
	  T.SurveyGround(name)   -- the decor groups standing on the floor now (view frame), for writing a layout
	  T.LayoutGround(name)   -- moves pieces, portal, shop and the SpawnArea boxes to the layout (safe to run again)
	  T.ValidateGround(name) -- every rule with distances, last line OK / FAIL
	  T.PlanGround(name)     -- oriented footprints as text (Art/GroundLayouts/*.svg are drawn from it)
	View frame = what a player arriving sees: { right, forward } studs from the hub; forward = arrival -> hub.
	Each moved part / model gets the attribute GroundPiece; ServerStorage.GroundPieces.<Island>.<Piece> keeps the piece's
	current frame (its middle on the floor, -Z = its front), so a second run moves it from where it is, not twice.
]]
local ServerStorage = game:GetService("ServerStorage")
local M = {}

local CONTAINER = { DecoKit = true, ZoneKitProps = true, ObjectKit = true, IslandKit = true, GroundKit = true, BigFarm = true, Props = true, Fences = true, JeepDecor = true }
local NOT_DECOR = { ClimbHill = true, ClimbHillJumpGuard = true, IslandShops = true, PlatformKit = true, Underside = true, Top = true, LockLabel = true, FarmStairs = true }
local RIMMY = { "Fence", "Rim", "Rail", "Bank" } -- the fence / rim ring stays where it is

---------------------------------------------------------------- 2D helpers (Vector2 = x, z round the hub)
local function seen(p: BasePart): boolean return p.Transparency < 0.98 or p.CanCollide end
local function corners(p: BasePart, hub: Vector3, out)
	local s, cf = p.Size / 2, p.CFrame
	local lo, hi = math.huge, -math.huge
	for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
		local w = cf * Vector3.new(s.X * x, s.Y * y, s.Z * z)
		lo, hi = math.min(lo, w.Y - hub.Y), math.max(hi, w.Y - hub.Y)
		table.insert(out, Vector2.new(w.X - hub.X, w.Z - hub.Z))
	end end end
	return lo, hi
end
local function hull(src: { Vector2 }): { Vector2 }
	local pts = table.clone(src)
	table.sort(pts, function(a, b) return if a.X == b.X then a.Y < b.Y else a.X < b.X end)
	local function half(list)
		local h = {}
		for _, p in list do
			while #h >= 2 and (h[#h] - h[#h - 1]):Cross(p - h[#h - 1]) <= 1e-6 do table.remove(h) end
			table.insert(h, p)
		end
		table.remove(h)
		return h
	end
	local rev = {}
	for i = #pts, 1, -1 do table.insert(rev, pts[i]) end
	local a, b = half(pts), half(rev)
	for _, p in b do table.insert(a, p) end
	return a
end
local function segDist(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local t = if ab.Magnitude < 1e-6 then 0 else math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - a - ab * t).Magnitude
end
local function inside(p: Vector2, h: { Vector2 }): boolean
	if #h < 3 then return false end
	for i = 1, #h do
		local a, b = h[i], h[i % #h + 1]
		if (b - a):Cross(p - a) < 0 then return false end
	end
	return true
end
local function ccw(a, b, c) return (b - a):Cross(c - a) end
-- gap between two convex outlines (0 = they touch or overlap)
local function gap(A: { Vector2 }, B: { Vector2 }): number
	local best = math.huge
	for _, p in A do if inside(p, B) then return 0 end end
	for _, p in B do if inside(p, A) then return 0 end end
	for i = 1, #A do
		local a, b = A[i], A[i % #A + 1]
		for j = 1, #B do
			local c, d = B[j], B[j % #B + 1]
			if ccw(a, b, c) * ccw(a, b, d) < 0 and ccw(c, d, a) * ccw(c, d, b) < 0 then return 0 end
			best = math.min(best, segDist(a, c, d), segDist(c, a, b))
		end
	end
	return best
end
M.gap, M.hull = gap, hull

---------------------------------------------------------------- an island's frame
function M.Frame(d)
	local F = { d = d, hub = d.Island.Hub }
	F.zone = workspace.Map.Future:FindFirstChild("Zone" .. d.Zone .. "_Placeholder")
	assert(F.zone, d.Name .. ": no island folder")
	local a = math.rad(d.Island.ArrivalCompass)
	F.fwd = Vector2.new(-math.sin(a), -math.cos(a)) -- arrival -> hub
	F.right = Vector2.new(-F.fwd.Y, F.fwd.X) -- the player's right: look x up
	function F.at(rf): Vector2 return F.right * rf[1] + F.fwd * rf[2] end -- view frame -> x, z round the hub
	function F.rf(v: Vector2) return v:Dot(F.right), v:Dot(F.fwd) end
	function F.world(v: Vector2, y: number?): Vector3 return Vector3.new(F.hub.X + v.X, F.hub.Y + (y or 0), F.hub.Z + v.Y) end
	F.entry = F.at({ 0, -86 }) -- where you step onto the floor
	return F
end
-- a frame on the floor at v whose -Z looks along dir
local function frameAt(F, v: Vector2, dir: Vector2): CFrame
	local p = F.world(v)
	return CFrame.lookAt(p, p + Vector3.new(dir.X, 0, dir.Y))
end

---------------------------------------------------------------- units: whole props, not their parts
local function units(F)
	local out = {}
	local function walk(inst, depth)
		for _, c in inst:GetChildren() do
			if depth == 0 and (NOT_DECOR[c.Name] or c.Name:match("^Portal") or c.Name:match("^SpawnArea")) then continue end
			local holder = CONTAINER[c.Name] or c:IsA("Folder") or (depth == 0 and c:IsA("Model") and c.Name ~= "StudTree" and not c:GetAttribute("GroundPiece"))
				or (c:IsA("Model") and c.Name:find("Rim") ~= nil)
			if holder then walk(c, depth + 1) continue end
			if not (c:IsA("Model") or c:IsA("BasePart")) then continue end
			local pts, lo, hi = {}, math.huge, -math.huge
			local parts = {}
			local all = c:GetDescendants()
			table.insert(all, c)
			for _, p in all do
				if p:IsA("BasePart") and seen(p) then
					local l, h = corners(p, F.hub, pts)
					lo, hi = math.min(lo, l), math.max(hi, h)
					table.insert(parts, p)
				end
			end
			if #parts == 0 then continue end
			local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
			for _, p in pts do x0, x1, z0, z1 = math.min(x0, p.X), math.max(x1, p.X), math.min(z0, p.Y), math.max(z1, p.Y) end
			local rim = false
			for _, w in RIMMY do if c.Name:find(w) or inst.Name:find(w) then rim = true end end
			if ((x0 + x1) / 2) ^ 2 + ((z0 + z1) / 2) ^ 2 > 87 ^ 2 then rim = true end -- stands on the rim itself
			if c.Name == "IronFence" or c:GetAttribute("GroundPiece") then rim = false end
			if inst.Name == "ObjectKit" and ((x0 + x1) / 2) ^ 2 + ((z0 + z1) / 2) ^ 2 > 74 ^ 2 then rim = true end -- loose rail posts
			table.insert(out, { inst = c, name = c.Name, home = inst.Name, parts = parts, pts = pts, lo = lo, hi = hi,
				size = Vector2.new(x1 - x0, z1 - z0), mid = Vector2.new((x0 + x1) / 2, (z0 + z1) / 2), rim = rim,
				ground = inst.Name == "GroundKit", piece = c:GetAttribute("GroundPiece") })
		end
	end
	walk(F.zone, 0)
	return out
end
local function isDecor(u): boolean
	return not u.rim and not u.ground and u.hi > 0.3 and u.lo < 14 and not (u.size.X > 60 and u.size.Y > 60)
end
M.Units, M.IsDecor = units, isDecor

local function store(name: string, make: boolean?): Instance?
	local top = ServerStorage:FindFirstChild("GroundPieces")
	if not top and make then top = Instance.new("Folder") top.Name = "GroundPieces" top.Parent = ServerStorage end
	local f = top and top:FindFirstChild(name)
	if not f and make then f = Instance.new("Folder") f.Name = name f.Parent = top end
	return f
end

---------------------------------------------------------------- Survey: groups of touching props
function M.Survey(d): string
	local F = M.Frame(d)
	local list = {}
	for _, u in units(F) do if isDecor(u) then table.insert(list, u) u.h = hull(u.pts) end end
	local group = {}
	for i = 1, #list do group[i] = i end
	local function find(i) while group[i] ~= i do i = group[i] end return i end
	for i = 1, #list do for j = i + 1, #list do
		if (list[i].mid - list[j].mid).Magnitude < 40 and gap(list[i].h, list[j].h) < 0.2 then group[find(i)] = find(j) end
	end end
	local g = {}
	for i, u in list do local r = find(i) g[r] = g[r] or {} table.insert(g[r], u) end
	local out = {}
	for _, us in g do
		local pts, names, hi, lo = {}, {}, -math.huge, math.huge
		for _, u in us do
			for _, p in u.pts do table.insert(pts, p) end
			local nm = u.name .. (if u.piece then "*" .. u.piece else "")
			names[nm] = (names[nm] or 0) + 1
			hi, lo = math.max(hi, u.hi), math.min(lo, u.lo)
		end
		local r0, r1, f0, f1 = math.huge, -math.huge, math.huge, -math.huge
		for _, p in pts do local r, f = F.rf(p) r0, r1, f0, f1 = math.min(r0, r), math.max(r1, r), math.min(f0, f), math.max(f1, f) end
		local nm = {}
		for k, v in names do table.insert(nm, k .. "x" .. v) end
		table.insert(out, { (r1 - r0) * (f1 - f0), ("{%.0f, %.0f} %.0fx%.0f y%.1f..%.1f %s"):format((r0 + r1) / 2, (f0 + f1) / 2, r1 - r0, f1 - f0, lo, hi, table.concat(nm, " ")) })
	end
	table.sort(out, function(a, b) return a[1] > b[1] end)
	local L = { d.Name .. " decor groups { right, forward } size:" }
	for _, o in out do table.insert(L, o[2]) end
	return table.concat(L, "\n")
end

function M.PivotCompass(i: Instance): number
	local l = (if i:IsA("Model") then i:GetPivot() else (i :: BasePart).CFrame).LookVector
	return if math.abs(l.X) + math.abs(l.Z) < 0.01 then 180 else math.deg(math.atan2(l.X, l.Z)) % 360
end

---------------------------------------------------------------- pieces
-- finds each piece's props (first run: the props standing at From, later: the GroundPiece attribute)
local function gather(F, L, tag: boolean?)
	local us = units(F)
	local st = store(F.d.Name, tag)
	local pieces, loose = {}, {}
	local byPiece = {}
	for _, u in us do if u.piece then byPiece[u.piece] = byPiece[u.piece] or {} table.insert(byPiece[u.piece], u) end end
	for _, pc in L.Pieces do
		local mine = byPiece[pc.Name]
		if not mine then
			mine = {}
			for _, u in us do
				if u.piece or not (isDecor(u) or pc.Flat) or u.ground then continue end
				if pc.Only and not table.find(pc.Only, u.name) then continue end
				if (u.mid - F.at(pc.From)).Magnitude <= (pc.Reach or 6) then u.piece = pc.Name table.insert(mine, u) end
			end
			if tag then for _, u in mine do u.inst:SetAttribute("GroundPiece", pc.Name) end end
		end
		local v = st and st:FindFirstChild(pc.Name)
		local cf = v and v.Value
		if not cf and #mine > 0 then
			-- first time: middle of its outline; front = FrontWas (compass degrees), or the way its biggest prop's pivot looks
			-- (every kit in Art/HubKit is built with its front along the pivot's -Z: MarkPivot / MarkFront)
			local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
			for _, u in mine do for _, p in u.pts do x0, x1, z0, z1 = math.min(x0, p.X), math.max(x1, p.X), math.min(z0, p.Y), math.max(z1, p.Y) end end
			local big = mine[1]
			for _, u in mine do if u.size.Magnitude > big.size.Magnitude then big = u end end
			local c = math.rad(pc.FrontWas or M.PivotCompass(big.inst))
			cf = frameAt(F, Vector2.new((x0 + x1) / 2, (z0 + z1) / 2), Vector2.new(math.sin(c), math.cos(c)))
			if tag and st then
				v = Instance.new("CFrameValue")
				v.Name, v.Value, v.Parent = pc.Name, cf, st
			end
		end
		pieces[pc.Name] = { def = pc, units = mine, frame = cf, value = v }
	end
	for _, u in us do if not u.piece and isDecor(u) then table.insert(loose, u) end end
	return pieces, loose, us
end
local function outline(us): { Vector2 }
	local pts = {}
	for _, u in us do for _, p in u.pts do table.insert(pts, p) end end
	return if #pts > 0 then hull(pts) else {}
end
local function modelOutline(F, m: Instance?): { Vector2 }
	local pts = {}
	for _, p in (if m then m:GetDescendants() else {}) do
		if p:IsA("BasePart") and seen(p) then corners(p, F.hub, pts) end
	end
	return if #pts > 0 then hull(pts) else {}
end
local function boxOutline(F, p: BasePart): { Vector2 }
	local pts = {}
	corners(p, F.hub, pts)
	return hull(pts)
end
-- the way a piece should look: "entry" (default), "middle", or { right, forward } = a point to look at
local function lookDir(F, L, v: Vector2, face): Vector2
	local t = if face == "middle" then F.at(L.Middle) elseif type(face) == "table" then F.at(face) else F.entry
	return (t - v).Unit
end

---------------------------------------------------------------- LayoutGround
function M.Layout(d, L): string
	local F = M.Frame(d)
	local out = { d.Name }
	local pieces = gather(F, L, true)
	for _, pc in L.Pieces do
		local P = pieces[pc.Name]
		if #P.units == 0 then table.insert(out, "  MISSING " .. pc.Name) continue end
		if not pc.At then continue end
		local v = F.at(pc.At)
		local dir = if pc.Keep then Vector2.new(P.frame.LookVector.X, P.frame.LookVector.Z) else lookDir(F, L, v, pc.Face)
		local to = frameAt(F, v, dir)
		local D = to * P.frame:Inverse()
		for _, u in P.units do
			if u.inst:IsA("Model") then u.inst:PivotTo(D * u.inst:GetPivot()) else u.inst.CFrame = D * u.inst.CFrame end
		end
		P.value.Value = to
		table.insert(out, ("  %s -> {%.0f, %.0f}"):format(pc.Name, pc.At[1], pc.At[2]))
	end
	-- the portal: Layout.Portal in the island module says where (travel follows it); PortalFace turns it on its spot
	local po = d.Layout.Portal
	if po then
		local glow = F.zone.PortalGlow
		local a = math.rad(po.Compass)
		local v = Vector2.new(math.sin(a), math.cos(a)) * po.Dist
		local st = store(d.Name, true) :: Instance
		local val = st:FindFirstChild("_Portal")
		if not val then
			local c = math.rad(L.PortalFrontWas or M.PivotCompass(F.zone.PortalNewLook)) -- compass its front looked at before the first move
			val = Instance.new("CFrameValue")
			val.Name = "_Portal"
			val.Value = frameAt(F, Vector2.new(glow.Position.X - F.hub.X, glow.Position.Z - F.hub.Z), Vector2.new(math.sin(c), math.cos(c)))
			val.Parent = st
		end
		local to = frameAt(F, v, lookDir(F, L, v, L.PortalFace))
		local D = to * val.Value:Inverse()
		for _, c in F.zone:GetChildren() do
			if c.Name:match("^Portal") then
				if c:IsA("Model") then c:PivotTo(D * c:GetPivot()) elseif c:IsA("BasePart") then c.CFrame = D * c.CFrame end
			end
		end
		val.Value = to
		table.insert(out, ("  portal -> compass %.0f @%.0f"):format(po.Compass, po.Dist))
	end
	-- the shop wagon: its counter faces the entrance (the ring's Center attributes move along, like T.MoveShop)
	local shops = F.zone:FindFirstChild("IslandShops")
	if L.Shop and shops then
		local v = F.at(L.Shop.At)
		for _, w in shops:GetChildren() do
			if not w:IsA("Model") then continue end
			local cf = w:GetBoundingBox()
			local counter = w:FindFirstChild("LadybugLucy_Counter", true)
			local look = (if counter then counter.CFrame else w:GetPivot()).LookVector
			local at = Vector2.new(cf.X - F.hub.X, cf.Z - F.hub.Z)
			local D = frameAt(F, v, lookDir(F, L, v, L.Shop.Face)) * frameAt(F, at, Vector2.new(look.X, look.Z).Unit):Inverse()
			for _, q in w:GetDescendants() do
				local c = q:GetAttribute("Center")
				if typeof(c) == "Vector3" then q:SetAttribute("Center", D * c) end
			end
			if typeof(w:GetAttribute("Center")) == "Vector3" then w:SetAttribute("Center", D * w:GetAttribute("Center")) end
			w:PivotTo(D * w:GetPivot())
		end
		table.insert(out, ("  shop -> {%.0f, %.0f} = compass %.0f @%.0f"):format(L.Shop.At[1], L.Shop.At[2], math.deg(math.atan2(v.X, v.Y)) % 360, v.Magnitude))
	end
	-- the hill-foot spawn box (marker Tier0; the island module's SpawnAreas[0] has to say the same)
	if L.Foot then
		local t0 = F.zone.ClimbHill.SpawnAreas.Tier0
		local fs = L.FootSize or 14 -- 2026-12-17: a smaller box where the floor has no room for 14 (Arctic)
		t0.Size = Vector3.new(fs, 14, fs)
		t0.CFrame = CFrame.new(F.world(F.at(L.Foot), 7))
		table.insert(out, ("  foot = CFrame.new(%.2f, %.1f, %.2f)"):format(t0.Position.X, t0.Position.Y, t0.Position.Z))
	end
	-- spawn areas: L1..L3, R1..R3 become SpawnArea_Zone<N>, _2 .. _6
	local zoneName = "SpawnArea_Zone" .. d.Zone
	local main = F.zone:FindFirstChild(zoneName) :: BasePart
	for i, s in L.Spawns do
		local nm = if i == 1 then zoneName else zoneName .. "_" .. i
		local p = F.zone:FindFirstChild(nm)
		if not p then
			p = main:Clone()
			p.Name = nm
			p.Parent = F.zone
		end
		local size = s.Size or L.SpawnSize or 16
		p.Size = Vector3.new(size, 14, size)
		p.CFrame = CFrame.new(F.world(F.at(s), 7)) * CFrame.Angles(0, math.rad(d.Island.ArrivalCompass), 0)
		p:SetAttribute("Side", if i <= 3 then "Left" else "Right")
	end
	-- grass tufts (GroundKit) that now stand inside something step out to free floor (never removed)
	local now, _, us = gather(F, L, false)
	local solid = { modelOutline(F, F.zone:FindFirstChild("PortalNewLook")), modelOutline(F, F.zone:FindFirstChild("IslandShops")) }
	for _, P in now do if not P.def.Flat then table.insert(solid, outline(P.units)) end end
	for _, c in F.zone:GetChildren() do if c.Name:match("^SpawnArea") then table.insert(solid, boxOutline(F, c)) end end
	local moved = 0
	local rng = Random.new(d.Zone)
	for _, u in us do
		if not u.ground or u.hi < 1 then continue end
		local h = hull(u.pts)
		local bad = false
		for _, s in solid do if #s > 0 and gap(h, s) < 1 then bad = true break end end
		if not bad then continue end
		for _ = 1, 200 do
			local a, r = rng:NextNumber(0, math.pi * 2), math.sqrt(rng:NextNumber(0, 1)) * 80
			local v = Vector2.new(math.cos(a), math.sin(a)) * r
			local free = M.FreeFloor(F, v, 3)
			if free then
				local q = {}
				for k = 0, 5 do table.insert(q, v + Vector2.new(math.cos(k), math.sin(k)) * 2) end
				q = hull(q)
				for _, s in solid do if #s > 0 and gap(q, s) < 2 then free = false break end end
			end
			if free then
				local delta = v - u.mid
				local w = Vector3.new(delta.X, 0, delta.Y)
				if u.inst:IsA("Model") then u.inst:PivotTo(u.inst:GetPivot() + w) else u.inst.Position += w end
				moved += 1
				break
			end
		end
	end
	table.insert(out, ("  %d grass tufts stepped aside"):format(moved))
	return table.concat(out, "\n")
end

-- flat open island floor at v (nothing of the hill within r)?
function M.FreeFloor(F, v: Vector2, r: number): boolean
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { F.zone }
	ray.RespectCanCollide = true
	for i = 0, 8 do
		local a = i * math.pi / 4
		local q = if i == 8 then v else v + Vector2.new(math.cos(a), math.sin(a)) * r
		local hit = workspace:Raycast(F.world(q, 25), Vector3.new(0, -30, 0), ray)
		if not hit or math.abs(hit.Position.Y - F.hub.Y) > 0.6 or hit.Normal.Y < 0.9 then return false end
	end
	return true
end

-- the solid hill on a 3-stud grid (view frame): a ray from above hits something of it over the floor. Works for every
-- way the hills are built (Farm: 1189 small colliders, Safari: a few big ones)
function M.HillCells(F): { { number } }
	if F.cells then return F.cells end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { F.zone.ClimbHill, F.zone.ClimbHillJumpGuard }
	ray.RespectCanCollide = true
	local out = {}
	for f = -87, 87, 3 do for r = -90, 90, 3 do
		if r * r + f * f < 92 * 92 then
			local hit = workspace:Raycast(F.world(F.at({ r, f }), 220), Vector3.new(0, -219.2, 0), ray)
			if hit then table.insert(out, { r, f }) end
		end
	end end
	F.cells = out
	return out
end

---------------------------------------------------------------- what stands on the floor, as outlines
local function scene(F, L)
	local S = { pieces = {}, rim = {}, hill = {}, spawns = {} }
	local pieces, loose, us = gather(F, L, false)
	for _, pc in L.Pieces do
		local P = pieces[pc.Name]
		if #P.units > 0 then
			local lo, hi = math.huge, -math.huge
			for _, u in P.units do lo, hi = math.min(lo, u.lo), math.max(hi, u.hi) end
			table.insert(S.pieces, { name = pc.Name, h = outline(P.units), def = pc, frame = P.frame, lo = lo, hi = hi, flat = pc.Flat })
		end
	end
	for _, u in loose do table.insert(S.pieces, { name = u.name .. "?", h = hull(u.pts), lo = u.lo, hi = u.hi, loose = true }) end
	for _, u in us do if u.rim and u.hi > 1 and u.size.X < 60 then table.insert(S.rim, { name = u.name, h = hull(u.pts) }) end end
	local portal = modelOutline(F, F.zone:FindFirstChild("PortalNewLook"))
	if #portal > 0 then S.portal = portal end
	local shop = modelOutline(F, F.zone:FindFirstChild("IslandShops"))
	if #shop > 0 then S.shop = shop end
	local n = 0
	for _, rootName in { "ClimbHill", "ClimbHillJumpGuard" } do
		for _, p in F.zone[rootName]:GetDescendants() do
			n += 1
			if n % 2000 == 0 then task.wait() end
			if p:IsA("BasePart") and seen(p) and not p:FindFirstAncestor("Grapples") then
				local pts = {}
				local lo, hi = corners(p, F.hub, pts)
				-- small look parts at the foot; the solid hill itself comes from M.HillCells (its meshes have loose boxes)
				if hi > 0.6 and lo < 12 and not p.CanCollide and p.Size.X < 14 and p.Size.Z < 14 then
					table.insert(S.hill, { name = p.Name, h = hull(pts), mid = Vector2.new(p.Position.X - F.hub.X, p.Position.Z - F.hub.Z), r = p.Size.Magnitude / 2 })
				end
			end
		end
	end
	for _, c in M.HillCells(F) do
		local a, b = c[1], c[2]
		table.insert(S.hill, { name = "hill", h = hull({ F.at({ a - 1.5, b - 1.5 }), F.at({ a + 1.5, b - 1.5 }), F.at({ a + 1.5, b + 1.5 }), F.at({ a - 1.5, b + 1.5 }) }), mid = F.at(c), r = 2.2 })
	end
	local zoneName = "SpawnArea_Zone" .. F.d.Zone
	for i = 1, 6 do
		local p = F.zone:FindFirstChild(if i == 1 then zoneName else zoneName .. "_" .. i)
		if p then table.insert(S.spawns, { i = i, name = (if i <= 3 then "L" .. i else "R" .. (i - 3)), part = p, h = boxOutline(F, p), mid = Vector2.new(p.Position.X - F.hub.X, p.Position.Z - F.hub.Z) }) end
	end
	return S
end
M.Scene = scene

---------------------------------------------------------------- ValidateGround
M.SPAWN_GAP = 10 -- studs from a spawn box to any decor, portal, shop, fence or hill (the spots inside follow YoinkService too)
function M.Validate(d, L, R, body: number?): string
	local want10 = math.max(M.SPAWN_GAP, (body or 0) + 2) -- the biggest critters reach further than 10 studs
	local F = M.Frame(d)
	local S = scene(F, L)
	local lines, fails = { "ValidateGround " .. d.Name }, 0
	local function say(ok, msg) if not ok then fails += 1 end table.insert(lines, (if ok then "  ok    " else "  FAIL  ") .. msg) end
	local solid = {}
	for _, p in S.pieces do if not p.flat then table.insert(solid, p) end end
	if S.portal then table.insert(solid, { name = "PORTAL", h = S.portal }) end
	if S.shop then table.insert(solid, { name = "SHOP", h = S.shop }) end
	local function nearest(h, list, skip): (number, string)
		local best, who = math.huge, "-"
		for _, q in list do if q ~= skip then local g = gap(h, q.h) if g < best then best, who = g, q.name end end end
		return best, who
	end
	-- 1 nothing overlaps
	local worst, w1 = math.huge, ""
	for i, a in solid do for j = i + 1, #solid do
		local b = solid[j]
		local g = gap(a.h, b.h)
		local big = a.name == "PORTAL" or a.name == "SHOP" or b.name == "PORTAL" or b.name == "SHOP"
		local limit = if big then 6 else 1.5
		if g < limit then say(false, ("%s and %s are %.1f apart (want %.1f)"):format(a.name, b.name, g, limit)) end
		if g < worst then worst, w1 = g, a.name .. " / " .. b.name end
	end end
	say(true, ("closest two pieces: %.1f (%s)"):format(worst, w1))
	for _, a in solid do
		local g, who = nearest(a.h, S.rim)
		if g < 0.5 and not (a.def and a.def.Canopy) then say(false, ("%s is %.1f from the rim fence (%s)"):format(a.name, g, who)) end
		g, who = nearest(a.h, S.hill)
		if g < 1 then say(false, ("%s is %.1f from the hill (%s)"):format(a.name, g, who)) end
		-- 2 on the floor: every corner inside the round floor (r 89), its bottom on or in the ground
		local far = 0
		for _, p in a.h do far = math.max(far, p.Magnitude) end
		if far > (if a.def and a.def.Canopy then 96 else 89) then say(false, ("%s reaches %.0f studs out (floor edge 89)"):format(a.name, far)) end
		if a.lo and a.lo > 0.35 and not (a.def and a.def.Float) then say(false, ("%s floats %.1f"):format(a.name, a.lo)) end
	end
	-- 3 grapple pads: G1 Start and the exit Start keep open floor round them
	local pads = { G1 = d.Grapples[1].Start }
	if d.Island.ExitCompass then local e = math.rad(d.Island.ExitCompass) pads.Exit = F.hub + Vector3.new(math.sin(e), 0, math.cos(e)) * 80 end
	for nm, p in pads do
		local v = Vector2.new(p.X - F.hub.X, p.Z - F.hub.Z)
		local g, who = nearest(hull({ v + Vector2.new(-3, -3), v + Vector2.new(3, -3), v + Vector2.new(3, 3), v + Vector2.new(-3, 3) }), solid)
		say(g >= 8, ("%s pad: nearest piece %.1f (%s)"):format(nm, g, who))
	end
	-- 4 walks: 8 studs wide, nothing on them
	local mid = F.at(L.Middle)
	local function walkLine(nm, a: Vector2, b: Vector2, skip)
		local n = (b - a).Unit
		local s = Vector2.new(-n.Y, n.X) * 4
		local strip = hull({ a + s, a - s, b + s, b - s })
		local best, who = math.huge, "-"
		for _, q in solid do if q.name ~= skip then local g = gap(strip, q.h) if g < best then best, who = g, q.name end end end
		say(best > 0, ("walk %s clear (nearest %.1f %s)"):format(nm, best, who))
	end
	walkLine("entry -> middle", F.entry, mid)
	walkLine("middle -> G1", mid, Vector2.new(pads.G1.X - F.hub.X, pads.G1.Z - F.hub.Z))
	if pads.Exit then walkLine("middle -> exit", mid, Vector2.new(pads.Exit.X - F.hub.X, pads.Exit.Z - F.hub.Z)) end
	local a = math.rad(d.Layout.Portal.Compass)
	local pv = Vector2.new(math.sin(a), math.cos(a)) * d.Layout.Portal.Dist
	walkLine("entry -> portal", F.entry, pv, "PORTAL")
	local function centre(h) local c = Vector2.zero for _, p in h do c += p / #h end return c end
	local sv = S.shop and centre(S.shop)
	-- the way to the shop: straight, or with one bend (L.ShopVia); 8 studs wide, no piece and no spawn box on it
	local shopWay = {}
	if sv then
		local via = L.ShopVia and F.at(L.ShopVia)
		shopWay = if via then { { F.entry, via }, { via, sv } } else { { F.entry, sv } }
		for i, w in shopWay do walkLine("entry -> shop" .. (if via then " part " .. i else ""), w[1], w[2], "SHOP") end
	end
	-- 4b the spot you step onto (the last landing / the stairs' foot; L.Entry = { right0, right1, forward1 }) stays open,
	-- and no spawn box lies on the walk in
	local e = L.Entry or { -10, 10, -78 }
	local step = hull({ F.at({ e[1], -90 }), F.at({ e[2], -90 }), F.at({ e[2], e[3] }), F.at({ e[1], e[3] }) })
	local eg, ew = nearest(step, solid)
	say(eg >= 4, ("way in: nearest piece %.1f (%s)"):format(eg, ew))
	local wn = (mid - F.entry).Unit
	local ws = Vector2.new(-wn.Y, wn.X) * 4
	local wstrip = hull({ F.entry + ws, F.entry - ws, mid + ws, mid - ws })
	for _, s in S.spawns do
		local g, w = gap(step, s.h), gap(wstrip, s.h)
		for _, q in shopWay do
			local n = (q[2] - q[1]).Unit
			local o = Vector2.new(-n.Y, n.X) * 4
			if L.ShopVia and gap(hull({ q[1] + o, q[1] - o, q[2] + o, q[2] - o }), s.h) <= 0 then say(false, ("%s lies on the way to the shop"):format(s.name)) end
		end
		if g < 2 or w <= 0 then say(false, ("%s lies on the way in (%.1f from the step, %.1f from the walk)"):format(s.name, g, w)) end
	end
	-- 5 fronts look at the entrance
	for _, p in S.pieces do
		if p.def and p.def.Front and p.frame then
			local at = Vector2.new(p.frame.X - F.hub.X, p.frame.Z - F.hub.Z)
			local look = Vector2.new(p.frame.LookVector.X, p.frame.LookVector.Z)
			local off = math.deg(math.acos(math.clamp(look:Dot((F.entry - at).Unit), -1, 1)))
			say(off <= 25, ("%s faces %.0f deg off the entrance"):format(p.name, off))
		end
	end
	local counter = F.zone:FindFirstChild("IslandShops") and F.zone.IslandShops:FindFirstChild("LadybugLucy_Counter", true)
	if counter and sv then
		local off = math.deg(math.acos(math.clamp(Vector2.new(counter.CFrame.LookVector.X, counter.CFrame.LookVector.Z).Unit:Dot((F.entry - sv).Unit), -1, 1)))
		say(off <= 25, ("shop counter faces %.0f deg off the entrance"):format(off))
	end
	-- 6 left and right, as the arriving player sees them
	local function angle(v: Vector2): number -- degrees right (+) / left (-) of the line arrival -> middle of the open floor
		local f = (mid - F.entry).Unit
		local t = (v - F.entry).Unit
		return math.deg(math.atan2(t:Dot(Vector2.new(-f.Y, f.X)), t:Dot(f)))
	end
	local function hubAngle(v) local t = (v - F.entry).Unit return math.deg(math.atan2(t:Dot(F.right), t:Dot(F.fwd))) end
	say(angle(pv) < 0, ("portal %+.0f deg from the middle line (%+.0f from the way you arrive; + = right)"):format(angle(pv), hubAngle(pv)))
	if sv then table.insert(lines, ("  info  shop %+.0f deg from the middle line (%+.0f from the way you arrive)"):format(angle(sv), hubAngle(sv))) end
	for _, p in S.pieces do
		if p.def and p.def.Side then
			local c = centre(p.h)
			say((angle(c) > 0) == (p.def.Side == "Right"), ("%s %+.0f deg from the middle line (%+.0f from the way you arrive), want %s"):format(p.name, angle(c), hubAngle(c), p.def.Side))
		end
	end
	-- 7 the six spawn areas
	if #S.spawns ~= 6 then say(false, #S.spawns .. " SpawnArea boxes (want 6)") end
	local gaps = {}
	for _, s in S.spawns do
		local g, who = nearest(s.h, solid)
		local gr = nearest(s.h, S.rim)
		local gh = nearest(s.h, S.hill)
		local near = math.huge
		for _, t in S.spawns do if t ~= s then near = math.min(near, (t.mid - s.mid).Magnitude) end end
		table.insert(gaps, near)
		local side = angle(s.mid)
		local want = if s.i <= 3 then side < 0 else side > 0
		local fit, spots = -1, -1
		if R then fit, spots = R.fit(s.part, 2, false) end
		say(g >= want10 and gr >= want10 and gh >= want10 and want and (not R or fit >= 2),
			("%s: decor %.1f (%s), rim %.1f, hill %.1f, next area %.0f, %+.0f deg, %d of 2 critters fit (%d spots)"):format(s.name, g, who, gr, gh, near, side, fit, spots))
	end
	-- 7b the hill-foot spawn box (ClimbHill.SpawnAreas.Tier0, 2 critters): the same room from decor, portal and shop as
	-- the six areas, and it must not lie on one of them (2026-12-17: it stood 3 studs from Sakura's Torii unseen)
	local t0 = F.zone:FindFirstChild("ClimbHill") and F.zone.ClimbHill:FindFirstChild("SpawnAreas") and F.zone.ClimbHill.SpawnAreas:FindFirstChild("Tier0")
	if t0 then
		local h = boxOutline(F, t0)
		local g, who = nearest(h, solid)
		local ga, wa = nearest(h, S.spawns)
		say(g >= want10 and ga >= 1, ("hill foot: decor %.1f (%s), nearest area %.1f (%s)"):format(g, who, ga, wa))
	end
	if #gaps > 0 then
		local lo, hi = math.min(table.unpack(gaps)), math.max(table.unpack(gaps))
		say(hi / lo <= 1.8, ("even spread: nearest-area distances %.0f..%.0f"):format(lo, hi))
	end
	local loose = {}
	for _, p in S.pieces do if p.loose then table.insert(loose, p.name) end end
	if #loose > 0 then say(false, #loose .. " props not in the layout: " .. table.concat(loose, " ", 1, math.min(8, #loose))) end
	table.insert(lines, if fails == 0 then "OK" else ("FAIL (%d)"):format(fails))
	return table.concat(lines, "\n")
end

---------------------------------------------------------------- Plan: footprints as text, view frame
local function obb(h: { Vector2 }, F)
	local best
	for i = 1, #h do
		local e = (h[i % #h + 1] - h[i])
		if e.Magnitude < 0.05 then continue end
		e = e.Unit
		local n = Vector2.new(-e.Y, e.X)
		local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
		for _, p in h do local a, b = p:Dot(e), p:Dot(n) a0, a1, b0, b1 = math.min(a0, a), math.max(a1, a), math.min(b0, b), math.max(b1, b) end
		local area = (a1 - a0) * (b1 - b0)
		if not best or area < best[1] then best = { area, e * ((a0 + a1) / 2) + n * ((b0 + b1) / 2), a1 - a0, b1 - b0, e } end
	end
	if not best then return "0,0,0,0,0" end
	local r, f = F.rf(best[2])
	local er, ef = F.rf(best[5])
	return ("%.0f,%.0f,%.0f,%.0f,%.0f"):format(r, f, best[3], best[4], math.deg(math.atan2(ef, er)) % 180)
end
function M.Plan(d, L, withHill: boolean?): string
	local F = M.Frame(d)
	local S = scene(F, L)
	local o = {}
	local function arrow(cf): string
		if not cf then return "" end
		local r, f = F.rf(Vector2.new(cf.LookVector.X, cf.LookVector.Z))
		return (",%.0f"):format(math.deg(math.atan2(f, r)) % 360)
	end
	for _, p in S.pieces do table.insert(o, "p " .. p.name .. "|" .. obb(p.h, F) .. (if p.def and p.def.Front then arrow(p.frame) else "")) end
	if S.portal then
		local st = store(d.Name)
		local v = st and st:FindFirstChild("_Portal")
		table.insert(o, "P " .. obb(S.portal, F) .. arrow(v and v.Value))
	end
	if S.shop then
		local c = F.zone.IslandShops:FindFirstChild("LadybugLucy_Counter", true)
		table.insert(o, "S " .. obb(S.shop, F) .. arrow(c and c.CFrame))
	end
	for _, s in S.spawns do table.insert(o, "s " .. s.name .. "|" .. obb(s.h, F)) end
	local t0 = F.zone.ClimbHill.SpawnAreas:FindFirstChild("Tier0")
	if t0 then table.insert(o, "t " .. obb(boxOutline(F, t0), F)) end
	local function pt(p) local r, f = F.rf(Vector2.new(p.X - F.hub.X, p.Z - F.hub.Z)) return ("%.0f,%.0f"):format(r, f) end
	table.insert(o, "g " .. pt(d.Grapples[1].Start))
	if d.Island.ExitCompass then local e = math.rad(d.Island.ExitCompass) table.insert(o, "e " .. pt(F.hub + Vector3.new(math.sin(e), 0, math.cos(e)) * 80)) end
	if withHill then
		local rows = {}
		local on = {}
		for _, c in M.HillCells(F) do on[c[2]] = on[c[2]] or {} on[c[2]][c[1]] = true end
		for f = -87, 87, 3 do
			local runs, from = {}, nil
			for r = -90, 93, 3 do
				local solid = on[f] and on[f][r]
				if solid and not from then from = r elseif not solid and from then
					table.insert(runs, from .. ":" .. (r - 3))
					from = nil
				end
			end
			if #runs > 0 then table.insert(rows, f .. "=" .. table.concat(runs, " ")) end
		end
		table.insert(o, "h " .. table.concat(rows, ";"))
	end
	return table.concat(o, "\n")
end

return M
