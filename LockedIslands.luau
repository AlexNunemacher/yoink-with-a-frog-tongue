--[[
	LockedIslands (ReplicatedStorage.LockedIslands, ModuleScript, client only, required by MovementClient)
	v164 (owner: "lets make every island unlock come with more satisfaction... before you unlock every island like the
	garden, make every island look like this and when you unlock it, have the lock spin and open and the chains drop
	while the island gains color, psuedo realism"; sheet: a black island, two gold chains crossing in an X over its
	front, a chain round its waist, a big gold padlock where the X crosses).

	Owner change (2026-12-15): the Garden gets NO padlock, chains or silhouette: while locked it sits in a drifting,
	pseudo-real fog bank that rolls back when it opens. Every locked island keeps silhouette + chains + padlock AND
	gets the same fog round its base and sides, which clears together with the chains and the colour.

	Everything here is YOUR screen only (unlocks are per player):
	  FOG          big soft smoke clouds (built-in smoke texture, lit by the sun, slow drift + wind, faded edges) from
	               a few invisible anchor boxes: 11 along the Garden crescent + 1 behind the arch; 8 round each
	               island's rim + 1 under it. Only the FOG_MAX_AREAS nearest areas within FOG_DISTANCE of the camera
	               emit, so 14 locked islands never all smoke at once. No Lighting/Atmosphere changes.
	  LOCKED LOOK  every island you have not opened is a pure black silhouette: its
	               models are moved (on your client only) into its own Model, `workspace.LockedSilhouette.<Island>`
	               (LockedSilhouette is a Folder), each with its own Highlight `LockedIslandsFx.Silhouette_<Island>`
	               (black fill, no outline, Occluded). Billboards, SurfaceGuis and particles inside it are
	               switched off; wild critters, bugs and power-ups standing in a locked area are hidden via LocalHide (and their
	               rarity tags; the Garden's too, under its fog). The island's lock sign (LockLabel) and the
	               Garden gate sign stay readable.
	               (The areas are Folders in the map, and a Highlight only works on a Model or a part, hence the move.)
	               Fix 2026-12-15 (owner: "when the garden unlocks the chains are there but its not blackout"): one
	               shared Highlight over every locked island (~30K parts for a new player) left islands in colour; now
	               one Highlight per island (14 max, Roblox draws up to 255), and every 0.5 s keepBlack re-checks each
	               locked island: models that streamed back into the map folder go black again, and its Highlight is
	               swapped for a fresh one when its parts changed (stream in / out) or it went missing / off.
	  CHAINS       two gold chains wrap each locked island as tilted rings that cross in an X on the face you walk
	               up to (MovementConfig ReturnTo side) and again at the back, one chain ring round the waist just
	               under the rim, and a big padlock where the X crosses. The chains hug the island: their radius
	               comes from rays at each height (fallback: the measured island profile). All in
	               `workspace.LockedIslandsFx`, anchored,
	               no collision / query / touch, no shadows on the chains; destroyed after the unlock.
	               Meshes: ReplicatedStorage.IslandLock (Padlock, ChainStrand, ChainEnd + attributes StrandLength,
	               ShackleHinge, BodyWidth). Without it a gold block placeholder with the same layout is built.
	  UNLOCK SHOW  when an area goes locked -> open: wait until no catch / hatch / gym camera owns the screen, then a
	               ~4 s shot of the area: the padlock rattles, spins a full turn, the shackle pops up and swings open
	               (clank), chains go slack and fall away in a wave from the lock while the padlock drops, a gold
	               burst + a light ring sweeps across the island while the black fades back to full colour and the
	               fog rolls away (the Garden: a ~3 s shot of the arch while its fog rolls back); then
	               back to your frog and the old "The X is open!" notice (OnOpened). Two unlocks play one after
	               the other. Areas already open when you join get no lock and no show.
	API:
	  LockedIslands.Update(snap)      -- MovementClient.refresh calls it with ClientData (it also reads ClientData itself)
	  LockedIslands.OnOpened = fn(name) -- called when an area's show ends (or right away if it could not play)
	  LockedIslands.Debug             -- table for Studio tests (areas, kit)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local Move = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema"))
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView"))
local FxLayers = require(ReplicatedStorage:WaitForChild("FxLayers"))
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))

local LockedIslands = {}
LockedIslands.OnOpened = nil :: ((name: string) -> ())?

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

---------------------------------------------------------------- tuning
local GOLD = Color3.fromRGB(255, 190, 70)
local ISLAND_LOCK_WIDTH = 30 -- padlock body width on a 184-stud island (studs)
local ISLAND_CHAIN_WIDTH = 3.2 -- chain thickness on islands (studs)
local X_MID = 6 -- the X crosses this high over the island's top (studs)
local X_AMP = 26 -- the X rings rise/fall this much at the island's sides
local WAIST_H = -7 -- waist ring height (under the rim). 2026-12-15b: was -5, which ran through the hanging roots of
-- the islet-route arrival islet (islet 3 overhangs every island's rim 4 studs, 10 up); padlocks were already clear
local RING_STEP = 4 -- degrees between chain path samples
-- how far (degrees, round the island's up axis) the lock face is turned from the approach side. Checked in Studio
-- 2026-12-15 with box tests (lock box grown 4 studs each way) against every visible part near each island: at 0 the
-- padlock hit the rope bridge / islets on Jungle..Celestial; at 30 nothing (Jungle: -30, as +30 puts a chain
-- through an islet). Farm: -12 and 3 studs up clears the Garden terrace edge next to its face.
-- 2026-12-15b (islet routes, islands moved): at +-30 the two X chains crossed the arrival islet 3 (it reaches 4 studs
-- over every island's rim, 10 up) through its hanging roots; at -60 the X passes 28 over / 16 under it (Jungle to
-- Celestial), and the padlock sits ~150 degrees from the departure route. Bounding-box checked in Play (client).
local LOCK_TURN_DEFAULT = -60
local LOCK_TURN = { [3] = -12 }
-- owner 2026-12-21: "make the locked animation look at the part of the island with things going on and not the wall".
-- Where each island's ground floor is busy (its 6 spawn areas + portal + shop, measured in Studio 2026-12-21):
-- { degrees round from the lock face (a.F, + = the CFrame.Angles(0, +a) way), studs from the hub }. The climb hill
-- sits about -50 degrees, so the show's camera swings half-way towards the busy side and looks there (not at the hill).
local BUSY = { [3] = { 43, 33 }, [4] = { 108, 35 }, [5] = { 100, 38 }, [6] = { 123, 35 }, [7] = { 100, 39 },
	[8] = { 110, 35 }, [9] = { 102, 37 }, [10] = { 121, 31 }, [11] = { 105, 34 }, [12] = { 101, 40 }, [13] = { 140, 33 },
	[14] = { 121, 35 }, [15] = { 42, 32 } }
local LOCK_LIFT = { [3] = 3 } -- extra studs up for the padlock only (the X stays put)
-- fog
local FOG_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FOG_COLOR = Color3.fromRGB(236, 240, 244)
local FOG_DISTANCE = 900 -- areas further than this from the camera stop emitting
local FOG_MAX_AREAS = 6 -- at most this many areas emit at once (nearest first)
local FOG_TOP_H = 26 -- the cloud layer over a locked island hovers this high over its top (studs)
-- measured island profiles (depth under the top -> radius), used when rays find nothing (not streamed in yet)
local PROFILE_ISLAND = { { 0, 89 }, { 3, 87 }, { 12, 86 }, { 15, 66 }, { 20, 40 }, { 30, 18 }, { 34, 6 } }
local PROFILE_FARM = { { 0, 92 }, { 12, 91 }, { 20, 75 }, { 30, 62 }, { 45, 40 }, { 70, 15 }, { 84, 5 } }

---------------------------------------------------------------- containers
local fxRoot = Instance.new("Folder")
fxRoot.Name = "LockedIslandsFx"
fxRoot.Parent = workspace

-- a Folder: each locked island gets its own Model + Highlight in it (areaShadow)
local shadow = Instance.new("Folder")
shadow.Name = "LockedSilhouette"
shadow.Parent = workspace

-- 2026-12-18 (owner screenshot: "big black blobs in the sky", they spoil the trailers): the locked look was a pure black
-- cut-out (fill 0). Now a soft dusk-blue tint the island shows through; chains, padlock and fog still say "locked"
local LOCKED_TINT = Color3.fromRGB(38, 46, 78)
local LOCKED_FILL = 0.35 -- Highlight FillTransparency of a locked island (0 = the old pure black)
local function newHighlight(adornee: Instance, fill: number): Highlight
	local h = Instance.new("Highlight")
	h.FillColor = LOCKED_TINT
	h.FillTransparency = fill
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = adornee
	h.Parent = fxRoot
	return h
end

---------------------------------------------------------------- fx inside black areas (signs, particles) off
local FX_CLASSES = { BillboardGui = true, SurfaceGui = true, ParticleEmitter = true, Beam = true, Trail = true }
local hiddenFx = {} -- [instance] = true (we switched it off)
local function hideFx(d: Instance)
	if FX_CLASSES[d.ClassName] and (d :: any).Enabled then
		(d :: any).Enabled = false
		hiddenFx[d] = true
	end
end
shadow.DescendantAdded:Connect(hideFx) -- also catches parts streaming in later
local function showFxIn(root: Instance)
	for _, d in root:GetDescendants() do
		if hiddenFx[d] then
			hiddenFx[d] = nil
			(d :: any).Enabled = true
		end
	end
end

---------------------------------------------------------------- the kit (real meshes or the placeholder)
local function dominant(v: Vector3, fallback: Vector3): Vector3
	local ax, ay, az = math.abs(v.X), math.abs(v.Y), math.abs(v.Z)
	if math.max(ax, ay, az) < 1e-4 then return fallback end
	if ax >= ay and ax >= az then return Vector3.new(math.sign(v.X), 0, 0) end
	if ay >= az then return Vector3.new(0, math.sign(v.Y), 0) end
	return Vector3.new(0, 0, math.sign(v.Z))
end
local function alongAxis(size: Vector3, axis: Vector3): number
	return math.abs(axis.X) * size.X + math.abs(axis.Y) * size.Y + math.abs(axis.Z) * size.Z
end
local function gold(p: BasePart, mat: Enum.Material?)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Material = mat or Enum.Material.Metal
	p.Color = GOLD
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
end

-- placeholder in the real kit's layout: body 8 wide, keyhole on -Z, shackle above, hinge leg at +X
local placeholderPadlock: Model? = nil
local function buildPlaceholderPadlock(): Model
	local m = Instance.new("Model")
	m.Name = "Padlock"
	local body = Instance.new("Part")
	body.Name = "PadlockBody"
	body.Size = Vector3.new(8, 7.64, 3.47)
	gold(body)
	body.CFrame = CFrame.new()
	body.Parent = m
	local key = Instance.new("Part")
	key.Name = "Keyhole"
	key.Size = Vector3.new(1.4, 3.2, 0.12)
	gold(key, Enum.Material.SmoothPlastic)
	key.Color = Color3.fromRGB(15, 12, 10)
	key.CFrame = CFrame.new(0, -0.3, -1.76)
	key.Parent = m
	local bar = Instance.new("Part")
	bar.Name = "PadlockShackle"
	bar.Size = Vector3.new(5.6, 1.3, 1.3)
	gold(bar)
	bar.CFrame = CFrame.new(0, 7.2, 0.136)
	bar.Parent = m
	for _, x in { -2.16, 2.16 } do
		local leg = Instance.new("Part")
		leg.Name = "ShackleLeg"
		leg.Size = Vector3.new(1.3, 4.4, 1.3)
		gold(leg)
		leg.CFrame = CFrame.new(x, 5.0, 0.136)
		leg:SetAttribute("Shackle", true)
		leg.Parent = m
	end
	m.PrimaryPart = body
	return m
end

local function getKit()
	local f = ReplicatedStorage:FindFirstChild("IslandLock")
	local pad = f and f:FindFirstChild("Padlock")
	local strand = f and f:FindFirstChild("ChainStrand")
	local kit: any = {}
	if pad and pad:IsA("Model") and strand and strand:IsA("BasePart") then
		kit.real = true
		kit.padlock = pad
		kit.strand = strand
		kit.chainEnd = f:FindFirstChild("ChainEnd")
		kit.endOffset = f:GetAttribute("ChainEndOffset")
		kit.strandLen = f:GetAttribute("StrandLength") or strand.Size.X
		kit.strandThick = math.max(strand.Size.Y, strand.Size.Z)
		kit.hinge = f:GetAttribute("ShackleHinge")
	else
		placeholderPadlock = placeholderPadlock or buildPlaceholderPadlock()
		kit.real = false
		kit.padlock = placeholderPadlock
		kit.strandLen = 9.984
		kit.strandThick = 1.35
		kit.hinge = Vector3.new(2.16, 3.54, 0.136)
	end
	local body = kit.padlock.PrimaryPart or kit.padlock:FindFirstChild("PadlockBody")
	kit.bodyName = body.Name
	local shackle = kit.padlock:FindFirstChild("PadlockShackle")
	local key = kit.padlock:FindFirstChild("Keyhole", true)
	-- which way the lock faces / which way is up, from where its parts sit (real kit: -Z front, +Y up)
	kit.up = if shackle then dominant(body.CFrame:PointToObjectSpace((shackle :: any):GetPivot().Position), Vector3.yAxis) else Vector3.yAxis
	kit.front = if key and key:IsA("BasePart") then dominant(body.CFrame:PointToObjectSpace(key.Position), Vector3.new(0, 0, -1)) else Vector3.new(0, 0, -1)
	if math.abs(kit.front:Dot(kit.up)) > 0.5 then kit.front = Vector3.new(0, 0, -1) end
	local right = kit.front:Cross(kit.up)
	kit.orient = CFrame.fromMatrix(Vector3.zero, right, kit.up, -kit.front)
	kit.bodyWidth = (f and f:GetAttribute("BodyWidth")) or alongAxis(body.Size, right)
	kit.bodyHeight = alongAxis(body.Size, kit.up)
	kit.bodyDepth = alongAxis(body.Size, kit.front)
	if typeof(kit.hinge) ~= "Vector3" then kit.hinge = right * kit.bodyWidth * 0.27 + kit.up * kit.bodyHeight * 0.46 end
	return kit
end

-- one chain piece: { parts, rels, cf } (rels = each part relative to cf, so a piece can fall as one body)
local function placeStrand(kit, parent: Instance, cf: CFrame, len: number, width: number)
	local k = width / kit.strandThick
	local stretch = len / (kit.strandLen * k)
	if kit.real then
		local s = kit.strand:Clone()
		s.Size = Vector3.new(kit.strand.Size.X * k * stretch, kit.strand.Size.Y * k, kit.strand.Size.Z * k)
		s.Anchored, s.CanCollide, s.CanQuery, s.CanTouch, s.CastShadow = true, false, false, false, false
		s.CFrame = cf
		s.Parent = parent
		return { parts = { s }, rels = { CFrame.identity }, cf = cf }
	end
	-- placeholder: 4 alternating flat/upright links per tile
	local parts, rels = {}, {}
	local pitch = len / 4
	for i = 0, 3 do
		local p = Instance.new("Part")
		p.Name = "PlaceholderLink"
		gold(p)
		p.CastShadow = false
		local w, t, l = width, width * 0.38, pitch * 1.35
		p.Size = if i % 2 == 0 then Vector3.new(l, t, w) else Vector3.new(l, w, t)
		local rel = CFrame.new(-len / 2 + pitch * (i + 0.5), 0, 0)
		p.CFrame = cf * rel
		p.Parent = parent
		table.insert(parts, p)
		table.insert(rels, rel)
	end
	return { parts = parts, rels = rels, cf = cf }
end

-- the end piece that finishes an open chain (real kit only)
local function placeEnd(kit, parent: Instance, cf: CFrame, width: number)
	if not (kit.real and kit.chainEnd and typeof(kit.endOffset) == "Vector3") then return nil end
	local k = width / kit.strandThick
	local e = kit.chainEnd:Clone()
	e.Size = e.Size * k
	e.Anchored, e.CanCollide, e.CanQuery, e.CanTouch, e.CastShadow = true, false, false, false, false
	local c = cf * CFrame.new(kit.endOffset * k)
	e.CFrame = c
	e.Parent = parent
	return { parts = { e }, rels = { CFrame.identity }, cf = c }
end

local function placePadlock(kit, parent: Instance, pos: Vector3, outward: Vector3, width: number)
	local m = kit.padlock:Clone()
	local k = width / kit.bodyWidth
	if math.abs(k - 1) > 1e-3 then m:ScaleTo(m:GetScale() * k) end
	local body = m:FindFirstChild(kit.bodyName) :: BasePart
	local bodyCF0 = body.CFrame
	local W = CFrame.lookAt(pos, pos + Vector3.new(outward.X, 0, outward.Z))
	local base = W * kit.orient:Inverse()
	local shackleRoot = m:FindFirstChild("PadlockShackle")
	local info = { model = m, parts = {}, rels = {}, shackle = {}, base = base, k = k, orientInv = kit.orient:Inverse(),
		hinge = kit.hinge * k, up = kit.up, height = kit.bodyHeight * k, depth = kit.bodyDepth * k, width = width }
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			local rel = bodyCF0:ToObjectSpace(p.CFrame)
			table.insert(info.parts, p)
			info.rels[p] = rel
			if p == shackleRoot or p:GetAttribute("Shackle") or (shackleRoot and p:IsDescendantOf(shackleRoot)) then info.shackle[p] = true end
			p.CFrame = base * rel
		end
	end
	m.Parent = parent
	return info
end

---------------------------------------------------------------- areas
local areas = {}
local byZone = {}
for _, z in Move.Zones do
	local a: any = { zone = z, key = z.Zone, name = z.Name, kind = if z.Island then "island" else "garden",
		want = nil, status = nil, moved = {}, conns = {} }
	if a.kind == "island" then
		local hub = z.Hub
		a.O = Vector3.new(hub.X, hub.Y, hub.Z)
		local f = Vector3.new(z.ReturnTo.X - hub.X, 0, z.ReturnTo.Z - hub.Z)
		a.F = if f.Magnitude > 1 then f.Unit else Vector3.new(0, 0, -1)
		-- owner 2026-12-15: the lock overlapped the islets / rope bridge landing on the approach face, so the lock (and
		-- the X, and the show's camera) turn LOCK_TURN degrees round the island to clear face beside the landing
		a.F = CFrame.Angles(0, math.rad(LOCK_TURN[z.Zone] or LOCK_TURN_DEFAULT), 0):VectorToWorldSpace(a.F)
		a.S = a.F:Cross(Vector3.yAxis)
		a.R = z.R or 92
		a.profile = if z.Zone == 3 then PROFILE_FARM else PROFILE_ISLAND
		a.center = a.O + Vector3.new(0, 6, 0)
		local b = BUSY[z.Zone] or { 100, 36 }
		a.busy = a.O + CFrame.Angles(0, math.rad(b[1]), 0):VectorToWorldSpace(a.F) * b[2] + Vector3.new(0, 4, 0)
		a.camDir = CFrame.Angles(0, math.rad(b[1] * 0.5), 0):VectorToWorldSpace(a.F)
	else
		a.F = Vector3.new(0, 0, -1)
		a.S = a.F:Cross(Vector3.yAxis)
		a.center = Vector3.new(0, 26, 280)
	end
	table.insert(areas, a)
	byZone[z.Zone] = a
end
LockedIslands.Debug = { areas = areas, getKit = getKit }

local function areaFolder(a): Instance?
	local map = workspace:FindFirstChild("Map")
	if not map then return nil end
	if a.kind == "garden" then return map:FindFirstChild(a.zone.Gate) end
	local fut = map:FindFirstChild("Future")
	return fut and fut:FindFirstChild(a.zone.Island)
end
local function goesBlack(a, c: Instance): boolean
	if a.kind == "garden" then return false end -- the Garden is fogged, not blacked out (owner 2026-12-15)
	return (c:IsA("Model") or c:IsA("Folder")) and c.Name ~= "Path" -- the walkway up to the island stays in colour
end

-- the island's own black Model (+ Highlight) inside workspace.LockedSilhouette
local function freshHighlight(a)
	local old = a.hl
	local h = newHighlight(a.shadow, LOCKED_FILL)
	h.Name = "Silhouette_" .. a.name
	a.hl = h
	a.hlDirty = false
	if old then old:Destroy() end -- new one first, so no frame without black
end
local function areaShadow(a): Model
	if not (a.shadow and a.shadow.Parent == shadow) then
		local m = Instance.new("Model")
		m.Name = a.name
		m.Parent = shadow
		a.shadow = m
		m.DescendantAdded:Connect(function() a.hlDirty = true end)
		freshHighlight(a)
	end
	return a.shadow
end
local function zoneBlack(a): boolean
	return a.status == "locked" or (a.status == "unlocking" and not a.revealed)
end

local function moveIn(a, c: Instance)
	if c.Parent ~= a.folder or not goesBlack(a, c) then return end
	a.moved[c] = a.folder
	c.Parent = areaShadow(a)
	hideFx(c)
	for _, d in c:GetDescendants() do hideFx(d) end
end

---------------------------------------------------------------- critters / bugs / power-ups on locked areas: hidden
-- through LocalHide (one owner of LocalTransparencyModifier hides, so these never clash with the hatch / ClearView
-- hides), reason "LockedIsland:<zone>"; the whole zone is let go at once when it opens
local yoHidden = {} -- [model] = zone
local darkZones = {} -- [zone] = true while its critters are hidden
local function hideReason(z: number): string
	return "LockedIsland:" .. tostring(z)
end
local function zoneDark(z: number?): boolean
	local a = z and byZone[z]
	return a ~= nil and (a.status == "locked" or (a.status == "unlocking" and not a.revealed))
end
local function sweepYoinkables()
	local yo = workspace:FindFirstChild("Yoinkables")
	-- zones that just got their colour back: let all their critters (and rarity tags) show again
	for z in darkZones do
		if not zoneDark(z) then
			darkZones[z] = nil
			LocalHide.Release(hideReason(z))
			for m, mz in yoHidden do if mz == z then yoHidden[m] = nil end end
		end
	end
	if yo then
		for _, m in yo:GetChildren() do
			local z = m:GetAttribute("Zone")
			if zoneDark(z) and yoHidden[m] == nil then
				yoHidden[m] = z
				darkZones[z] = true
				LocalHide.HideTree(m, hideReason(z)) -- also hides parts it grows later
			end
		end
	end
	for m in yoHidden do if not m.Parent then yoHidden[m] = nil end end
	-- CritterTags puts the rarity tags in PlayerGui.CritterTags (Adornee = a part of the critter)
	local holder = pg:FindFirstChild("CritterTags")
	if holder then
		for _, bb in holder:GetChildren() do
			if not bb:IsA("BillboardGui") then continue end
			local top = bb.Adornee
			while top and top.Parent and top.Parent ~= yo do top = top.Parent end
			local z = top and yoHidden[top]
			if z ~= nil and not LocalHide.Has(bb, hideReason(z)) then LocalHide.Disable(bb, hideReason(z)) end
		end
	end
end
task.spawn(function()
	while true do
		local ok, err = pcall(sweepYoinkables)
		if not ok then warn("[LockedIslands] " .. tostring(err)) end
		task.wait(0.5)
	end
end)

---------------------------------------------------------------- chain paths
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.RespectCanCollide = false

local function profileR(profile, depth: number): number
	if depth <= profile[1][1] then return profile[1][2] end
	for i = 1, #profile - 1 do
		local a, b = profile[i], profile[i + 1]
		if depth <= b[1] then return a[2] + (b[2] - a[2]) * (depth - a[1]) / (b[1] - a[1]) end
	end
	return profile[#profile][2]
end
-- radius of the island's side at angle th and height h (h = studs over its top); rays first, profile if nothing
local function sideR(a, th: number, h: number): number
	local d = a.F * math.cos(th) + a.S * math.sin(th)
	if a.rayList and #a.rayList > 0 then
		local reach = a.R + 60
		local from = a.O + d * reach + Vector3.new(0, h, 0)
		local dir = -d * reach
		for _ = 1, 6 do
			rp.FilterDescendantsInstances = a.rayList
			local r = workspace:Raycast(from, dir, rp)
			if not r then break end
			local p = r.Instance
			if p.Transparency < 0.6 and not (p.Parent and p.Parent.Name:find("Stairs")) then
				local v = r.Position - a.O
				return Vector3.new(v.X, 0, v.Z).Magnitude
			end
			-- see-through collider: keep looking past it
			local left = dir.Magnitude - (r.Position - from).Magnitude - 0.05
			if left <= 0 then break end
			from = r.Position + dir.Unit * 0.05
			dir = dir.Unit * left
		end
	end
	return profileR(a.profile, -h)
end
local function surfR(a, th: number, h: number, rimR: number): number
	if h > -1.5 then return rimR - math.max(0, h) * 0.3 end -- over the top: lean in a little, like draped over it
	return math.min(sideR(a, th, h), rimR + 4)
end

-- points of a closed chain round the island: hOf(th) = height over the top
local function ringPoints(a, hOf: (number) -> number, clear: number, rims: { number })
	local raw = {}
	local n = math.floor(360 / RING_STEP)
	for i = 0, n - 1 do
		local th = math.rad(i * RING_STEP)
		local h = hOf(th)
		raw[i + 1] = { th = th, h = h, r = surfR(a, th, h, rims[i + 1]) }
	end
	-- smooth the radius so rocks on the cliff don't make the chain zig-zag
	for _ = 1, 2 do
		local nr = {}
		for i = 1, n do
			local p, c, q = raw[(i - 2) % n + 1], raw[i], raw[i % n + 1]
			nr[i] = (p.r + c.r * 2 + q.r) / 4
		end
		for i = 1, n do raw[i].r = nr[i] end
	end
	local pts = {}
	for i = 1, n do
		local s = raw[i]
		local d = a.F * math.cos(s.th) + a.S * math.sin(s.th)
		pts[i] = a.O + d * (s.r + clear) + Vector3.new(0, s.h, 0)
	end
	return pts
end

-- lays chain tiles along a polyline; each piece remembers how far (along the chain) it is from the lock
local function layChain(a, kit, pts: { Vector3 }, closed: boolean, width: number, normalOf: (Vector3) -> Vector3, lockS: number?)
	local n = #pts
	local last = if closed then n else n - 1
	local cum = { 0 }
	local total = 0
	for i = 1, last do
		total += (pts[i % n + 1] - pts[i]).Magnitude
		cum[i + 1] = total
	end
	local function at(s: number): Vector3
		s = math.clamp(s, 0, total)
		for i = 1, last do
			if s <= cum[i + 1] then
				local seg = cum[i + 1] - cum[i]
				return pts[i]:Lerp(pts[i % n + 1], if seg > 0 then (s - cum[i]) / seg else 0)
			end
		end
		return pts[if closed then 1 else n]
	end
	local unit = kit.strandLen * (width / kit.strandThick)
	local count = math.max(1, math.floor(total / unit + 0.5))
	local step = total / count
	local pieces = {}
	for i = 0, count - 1 do
		local p0, p1 = at(i * step), at((i + 1) * step)
		local mid = (p0 + p1) / 2
		local x = (p1 - p0).Unit
		local nrm = normalOf(mid)
		local y = nrm - x * nrm:Dot(x)
		y = if y.Magnitude > 1e-3 then y.Unit else Vector3.yAxis
		local cf = CFrame.fromMatrix(mid, x, y)
		local piece = placeStrand(kit, a.fx, cf, step, width)
		local sMid = (i + 0.5) * step
		piece.dist = if closed then math.min(sMid, total - sMid) else math.abs(sMid - (lockS or 0))
		piece.out = nrm
		table.insert(pieces, piece)
		if not closed and (i == 0 or i == count - 1) then
			-- ChainEnd continues off the strand's -X end: flip the last piece so its -X points outward
			local ecf = if i == 0 then cf else cf * CFrame.Angles(0, math.pi, 0)
			local e = placeEnd(kit, a.fx, ecf, width)
			if e then e.dist = piece.dist + step / 2; e.out = nrm; table.insert(pieces, e) end
		end
	end
	return pieces, total
end

---------------------------------------------------------------- lock / unlock an area (instant)
local function buildChains(a)
	local kit = getKit()
	a.fx = Instance.new("Folder")
	a.fx.Name = "Lock_" .. a.name
	a.pieces = {}
	if a.kind == "garden" then
		-- the Garden: no lock or chains (owner 2026-12-15), only its fog; the show films the GARDEN arch
		a.lockPos = Vector3.new(0, 18, 212)
		a.groundY = 24.5
		a.sweepR = 380
	else
		local width = ISLAND_CHAIN_WIDTH
		local clear = width * 0.55 + 0.3
		-- rim radius at every sample angle (rays just under the top)
		local n = math.floor(360 / RING_STEP)
		local rims = {}
		for i = 0, n - 1 do rims[i + 1] = sideR(a, math.rad(i * RING_STEP), -1.5) end
		local outward = function(p: Vector3)
			local v = Vector3.new(p.X - a.O.X, 0, p.Z - a.O.Z)
			return if v.Magnitude > 0.1 then v.Unit else a.F
		end
		local chains = {
			ringPoints(a, function(th) return X_MID + X_AMP * math.sin(th) end, clear, rims),
			ringPoints(a, function(th) return X_MID - X_AMP * math.sin(th) end, clear + width * 0.9, rims),
			ringPoints(a, function() return WAIST_H end, clear, rims),
		}
		for _, pts in chains do
			local pieces = layChain(a, kit, pts, true, width, outward)
			for _, p in pieces do table.insert(a.pieces, p) end
		end
		local front = chains[2][1] -- the outer X ring at angle 0 (where they cross)
		local rFront = Vector3.new(front.X - a.O.X, 0, front.Z - a.O.Z).Magnitude
		local depth = kit.bodyDepth * (ISLAND_LOCK_WIDTH / kit.bodyWidth)
		local lockPos = a.O + a.F * (rFront + width * 0.6 + depth / 2)
			+ Vector3.new(0, X_MID - kit.bodyHeight * (ISLAND_LOCK_WIDTH / kit.bodyWidth) * 0.1 + (LOCK_LIFT[a.key] or 0), 0)
		a.lock = placePadlock(kit, a.fx, lockPos, a.F, ISLAND_LOCK_WIDTH)
		a.lockPos = lockPos
		a.groundY = a.O.Y + 1
		a.sweepR = a.R * 2.2
	end
	a.fx.Parent = fxRoot
end

---------------------------------------------------------------- fog (Garden + every locked island)
-- one fog anchor: an invisible box that puffs big soft smoke clouds throughout its volume
local fogAreas = {} -- [area] = true while it has fog
local function fogAnchor(parent: Instance, cf: CFrame, size: Vector3, puff: number, rate: number, life: number, wind: Vector3, thick: number?)
	local p = Instance.new("Part")
	p.Name = "FogAnchor"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Fog"
	pe.Texture = FOG_TEXTURE
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	pe.Color = ColorSequence.new(FOG_COLOR, Color3.fromRGB(214, 222, 230))
	pe.LightInfluence = 0.85
	pe.LightEmission = 0.05
	pe.Brightness = 1.4
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, puff * 0.7), NumberSequenceKeypoint.new(1, puff * 1.15) })
	-- soft in, thick in the middle of its life, soft out: no popping edges
	local mid = thick or 0.32
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, mid),
		NumberSequenceKeypoint.new(0.7, mid + 0.03), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(life * 0.8, life * 1.2)
	pe.Rate = rate
	pe.Speed = NumberRange.new(0.6, 2.2)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 0.4
	pe.Acceleration = wind
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-6, 6)
	pe.ZOffset = -2
	pe.Enabled = false
	pe.Parent = p
	p.Parent = parent
	return pe
end

local function buildFog(a)
	if a.fog then a.fog.folder:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "Fog_" .. a.name
	local list = {}
	if a.kind == "garden" then
		-- a fog bank over the whole Garden crescent (r 236-350 round the hub, +-88 degrees from north), two staggered
		-- rings high enough to swallow the trees and the waterfall mountain, + a low cloud just behind the arch
		for ring, r in { 278, 326 } do
			for i = 0, 8 do
				local ang = math.rad(-84 + i * 21 + (ring - 1) * 10)
				local d = Vector3.new(math.sin(ang), 0, math.cos(ang))
				local c = d * r + Vector3.new(0, 48, 0)
				table.insert(list, fogAnchor(folder, CFrame.lookAt(c, c + d), Vector3.new(80, 44, 60), 72, 1.65, 13, Vector3.new(1.2, 0.15, 0.4), 0.16))
			end
		end
		table.insert(list, fogAnchor(folder, CFrame.new(0, 32, 262), Vector3.new(44, 20, 44), 40, 1.35, 11, Vector3.new(0.6, 0.1, 0), 0.2))
		a.fogCenter = Vector3.new(0, 40, 290)
	else
		-- a cloud bed round the island's base and lower sides + a wide low bank under it. (The silhouette's Highlight
		-- draws on top of fog, so fog only shows round the black island, not over it. The front (where the padlock
		-- hangs) gets no side cloud so the lock stays bright gold.)
		for k = 1, 7 do
			local th = k * math.pi / 4
			local d = a.F * math.cos(th) + a.S * math.sin(th)
			local c = a.O + d * (a.R + 16) + Vector3.new(0, -20, 0)
			table.insert(list, fogAnchor(folder, CFrame.lookAt(c, c + d), Vector3.new(56, 14, 24), 46, 0.8, 12, Vector3.new(0.9, 0.12, 0.3), 0.45))
		end
		-- the Farm sits in the lake (bottom under water): its bank lies on the water; the sky islands get one under them
		local low = if a.key == 3 then Vector3.new(0, -28, 0) else Vector3.new(0, -40, 0)
		local wide = if a.key == 3 then Vector3.new(220, 8, 220) else Vector3.new(130, 16, 130)
		table.insert(list, fogAnchor(folder, CFrame.new(a.O + low), wide, 60, 1.2, 12, Vector3.new(0.6, 0.05, 0.2), 0.45))
		-- owner 2026-12-15: "move more of the fog over top of the island": a soft cloud layer hovering over the top,
		-- set back from the face you walk up to so the padlock stays clear and gold
		local topBack = a.O - a.F * (a.R * 0.2) + Vector3.new(0, FOG_TOP_H, 0)
		table.insert(list, fogAnchor(folder, CFrame.lookAt(topBack, topBack - a.F), Vector3.new(70, 10, 60), 54, 0.7, 13, Vector3.new(1.0, 0.1, 0.35), 0.4))
		for k = 1, 3 do
			local th = k * math.pi / 2 -- the two sides and the back
			local d = a.F * math.cos(th) + a.S * math.sin(th)
			local c = a.O + d * (a.R * 0.5) + Vector3.new(0, FOG_TOP_H - 4, 0)
			table.insert(list, fogAnchor(folder, CFrame.lookAt(c, c + d), Vector3.new(56, 10, 40), 48, 0.6, 13, Vector3.new(1.0, 0.1, 0.35), 0.42))
		end
		a.fogCenter = a.O
	end
	folder.Parent = fxRoot
	a.fog = { folder = folder, emitters = list, on = false }
	fogAreas[a] = true
end

local function setFogOn(a, on: boolean)
	local f = a.fog
	if not f or f.on == on then return end
	f.on = on
	for _, pe in f.emitters do
		if not pe.Parent then continue end -- cut for a show's camera
		pe.Enabled = on
		if on then pe:Emit(math.max(2, math.floor(pe.Rate * 9))) end -- fill it in at once, not over 12 s
	end
end

-- the fog rolls back: no new puffs, the clouds drift up and outward and thin to nothing over `dur`
local function clearFog(a, dur: number)
	local f = a.fog
	if not f then return end
	a.fog = nil
	fogAreas[a] = nil
	local list, base = {}, {}
	for _, pe in f.emitters do
		local anchor = pe.Parent
		if not (anchor and anchor:IsA("BasePart")) then continue end
		pe.Enabled = false
		table.insert(list, pe)
		table.insert(base, pe.Transparency.Keypoints)
		pe.Acceleration = anchor.CFrame.LookVector * 5 + Vector3.new(0, 3, 0)
		pe.Drag = 0
	end
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local p = math.clamp((os.clock() - t0) / dur, 0, 1)
		for i, pe in list do
			local kps = {}
			for _, k in base[i] do table.insert(kps, NumberSequenceKeypoint.new(k.Time, k.Value + (1 - k.Value) * p)) end
			pe.Transparency = NumberSequence.new(kps)
		end
		if p >= 1 then
			conn:Disconnect()
			f.folder:Destroy()
		end
	end)
end

-- only the nearest few fogged areas puff at a time
task.spawn(function()
	while true do
		local cam = camera.CFrame.Position
		local list = {}
		for a in fogAreas do
			local d = (a.fogCenter - cam).Magnitude
			if a.showing then d = 0 end
			table.insert(list, { a = a, d = d })
		end
		table.sort(list, function(x, y) return x.d < y.d end)
		for i, e in list do
			setFogOn(e.a, i <= FOG_MAX_AREAS and e.d < FOG_DISTANCE)
		end
		task.wait(0.5)
	end
end)

-- models streaming in later (or back in) go black too
local function hookFolder(a, folder: Instance)
	a.folder = folder
	for _, c in a.conns do c:Disconnect() end
	table.clear(a.conns)
	table.insert(a.conns, folder.ChildAdded:Connect(function(c)
		if not zoneBlack(a) then return end
		task.defer(function()
			if zoneBlack(a) and c.Parent == a.folder and goesBlack(a, c) then
				a.moved[c] = a.folder
				c.Parent = areaShadow(a)
				hideFx(c)
				for _, d in c:GetDescendants() do hideFx(d) end
			end
		end)
	end))
end

local function lockArea(a): boolean
	local folder = areaFolder(a)
	if not folder then return false end
	hookFolder(a, folder)
	for _, c in folder:GetChildren() do moveIn(a, c) end
	a.rayList = {}
	for c in a.moved do table.insert(a.rayList, c) end
	if a.fx then a.fx:Destroy() end
	local ok, err = pcall(buildChains, a)
	if not ok then warn("[LockedIslands] chains for " .. a.name .. ": " .. tostring(err)) end
	a.lockPos = a.lockPos or a.center
	a.groundY = a.groundY or a.center.Y
	a.sweepR = a.sweepR or 200
	local ok2, err2 = pcall(buildFog, a)
	if not ok2 then warn("[LockedIslands] fog for " .. a.name .. ": " .. tostring(err2)) end
	a.status = "locked"
	a.revealed = false
	return true
end

-- back to normal: models home, signs on, critters back, chains gone
local function openArea(a)
	for c, parent in a.moved do
		if c.Parent and parent.Parent then
			pcall(function() c.Parent = parent end)
			showFxIn(c)
			if hiddenFx[c] then hiddenFx[c] = nil; (c :: any).Enabled = true end
		end
	end
	table.clear(a.moved)
	for _, c in a.conns do c:Disconnect() end
	table.clear(a.conns)
	if a.hl then a.hl:Destroy(); a.hl = nil end
	if a.shadow then
		-- anything still in it (its home went away) goes back to the area folder, never destroyed
		for _, c in a.shadow:GetChildren() do
			if a.folder and a.folder.Parent then pcall(function() c.Parent = a.folder end) end
		end
		if #a.shadow:GetChildren() == 0 then a.shadow:Destroy() end
		a.shadow = nil
	end
	if a.fx then a.fx:Destroy(); a.fx = nil end
	if a.fog then clearFog(a, 1.5) end
	a.pieces, a.lock, a.rayList = nil, nil, nil
	a.status = "open"
	a.revealed = true
	sweepYoinkables()
end

-- every 0.5 s, each locked island: models that came back into the map folder without being caught go black, and
-- its Highlight is there, on, black, aimed at its Model, and swapped for a fresh one when its parts changed
-- (a Highlight could keep drawing only the parts it had when it started)
local function keepBlack(a)
	if a.kind ~= "island" or a.status ~= "locked" then return end
	local folder = areaFolder(a)
	if folder and folder ~= a.folder then hookFolder(a, folder) end
	if a.folder then
		for _, c in a.folder:GetChildren() do moveIn(a, c) end
	end
	local m = areaShadow(a)
	if a.hlDirty or not (a.hl and a.hl.Parent == fxRoot) or a.hl.Adornee ~= m then freshHighlight(a) end
	local h = a.hl
	if not h.Enabled and not LocalHide.Has(h) then h.Enabled = true end
	if h.FillTransparency ~= LOCKED_FILL then h.FillTransparency = LOCKED_FILL end
end
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, a in areas do
			local ok, err = pcall(keepBlack, a)
			if not ok then warn("[LockedIslands] keep black " .. a.name .. ": " .. tostring(err)) end
		end
	end
end)

---------------------------------------------------------------- show helpers
local gui = Instance.new("ScreenGui")
gui.Name = "IslandUnlockShow"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 45
gui.Enabled = false
gui.Parent = pg
local BAR = 0.11
-- 2026-12-22: the bars and the blackout cover the whole glass (they stopped short beside a phone's notch)
local film = Instance.new("Frame")
film.Name = "Film"
film.BackgroundTransparency = 1
film.ZIndex = 5
film.Parent = gui
require(ReplicatedStorage:WaitForChild("UIResponsive")).CoverScreen(film)
local function frame(props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do (f :: any)[k] = v end
	f.Parent = film
	return f
end
local barTop = frame({ BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, -BAR), ZIndex = 5 })
local barBottom = frame({ BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, 1), ZIndex = 5 })
local blackout = frame({ BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 10 })
local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.Position = UDim2.fromScale(0.5, 0.8)
title.Size = UDim2.fromOffset(900, 90)
title.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
title.TextSize = 72
title.TextColor3 = Color3.fromRGB(255, 214, 80)
title.Visible = false
title.ZIndex = 6
local tStroke = Instance.new("UIStroke")
tStroke.Thickness = 6
tStroke.Color = Color3.fromRGB(60, 30, 5)
tStroke.LineJoinMode = Enum.LineJoinMode.Round
tStroke.Parent = title
local tScale = Instance.new("UIScale")
tScale.Parent = title
title.Parent = gui

local function tween(obj, t, props, style, dir)
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function screenScale(): number
	local v = camera.ViewportSize
	return math.clamp(math.min(v.X / 1280, v.Y / 720), 0.5, 1.2)
end

local function easeInOut(p) return if p < 0.5 then 4 * p * p * p else 1 - (-2 * p + 2) ^ 3 / 2 end
local function easeOutBack(p)
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (p - 1) ^ 3 + c1 * (p - 1) ^ 2
end

-- a ring of glowing bars racing outward from the lock (the colour wave)
local function shockwave(center: Vector3, r1: number, dur: number, color: Color3)
	local bars = {}
	local N = 48
	for i = 1, N do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Parent = fxRoot
		bars[i] = p
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local p = math.min(1, (os.clock() - t0) / dur)
		local e = 1 - (1 - p) ^ 2
		local r = math.max(1, r1 * e)
		local seg = 2 * math.pi * r / N * 1.08
		local w = (r1 * 0.025 + 1) * (1 - p * 0.6)
		for i, b in bars do
			b.Size = Vector3.new(w, w * 0.6, seg)
			b.CFrame = CFrame.new(center) * CFrame.Angles(0, i / N * math.pi * 2, 0) * CFrame.new(r, 0, 0)
			b.Transparency = 0.15 + p * 0.85
		end
		if p >= 1 then
			conn:Disconnect()
			for _, b in bars do b:Destroy() end
		end
	end)
end

local function sparkleBurst(at: Vector3, size: number)
	local holder = Instance.new("Part")
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.Transparency = true, false, false, false, 1
	holder.Size = Vector3.one
	holder.Position = at
	holder.Parent = fxRoot
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 160), Color3.fromRGB(255, 190, 70))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.09), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new(0, 0.2)
	pe.Lifetime = NumberRange.new(0.8, 1.6)
	pe.Speed = NumberRange.new(size * 0.8, size * 2.2)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 2
	pe.Acceleration = Vector3.new(0, -size * 0.6, 0)
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(70)
	task.delay(2.2, holder.Destroy, holder)
end

---------------------------------------------------------------- is the screen free for a show?
local function hum(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function cameraFree(): boolean
	if Cinema.Busy() then return false end
	local st = Cinema.State and Cinema.State()
	if st and (st.tug or st.focus > 0) then return false end
	local h = hum()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (h and root and h.Health > 0) then return false end
	if h:GetAttribute("GymFrozen") then return false end
	if camera.CameraType == Enum.CameraType.Scriptable then return false end
	return true
end
local function intruded(): boolean
	-- something else grabbed the screen mid-show (an auto-yoink tug, the gym pad, a respawn)
	local st = Cinema.State and Cinema.State()
	if st and (st.tug or st.hatch) then return true end
	local h = hum()
	return not (h and h.Health > 0) or h:GetAttribute("GymFrozen") == true
end

-- owner 2026-12-15: "when unlocking an island, the island stays blurry in the animation": a menu / popup blur
-- (Lighting.Flou_Menu, e.g. the Welcome Back popup) or a depth-of-field can be on when the show starts. Every
-- Blur / DepthOfField in Lighting or on the camera is held off for the whole show (re-checked every frame, so one
-- switched on mid-show goes off too) and put back as it was afterwards.
local blurHeld = {} -- [effect] = Enabled before the show
local function holdBlurOff()
	for _, root in { Lighting, camera } do
		for _, e in root:GetChildren() do
			if (e:IsA("BlurEffect") or e:IsA("DepthOfFieldEffect")) and e.Enabled then
				if blurHeld[e] == nil then blurHeld[e] = true end
				e.Enabled = false
			end
		end
	end
end
local function releaseBlur()
	for e, was in blurHeld do
		if e.Parent then e.Enabled = was end
	end
	table.clear(blurHeld)
end

---------------------------------------------------------------- the unlock show
local function runShow(a)
	a.status = "unlocking"
	a.revealed = false
	local lock = a.lock
	local aborted = false
	Cinema.Hold("IslandUnlock", true)
	Cinema.Focus(true) -- clean screen (HUD, buttons, world labels hidden)
	holdBlurOff() -- a sharp island, not a blurred one
	gui.Enabled = true
	title.Visible = false
	tween(barTop, 0.35, { Position = UDim2.fromScale(0, 0) })
	tween(barBottom, 0.35, { Position = UDim2.fromScale(0, 1 - BAR) })
	tween(blackout, 0.25, { BackgroundTransparency = 0 })
	task.wait(0.28)
	-- make sure the area is streamed in before we look at it
	if a.lockPos then pcall(function() player:RequestStreamAroundAsync(a.lockPos, 1.5) end) end

	-- the shot: swung round from the lock face towards the island's busy ground floor (portal, shop, spawn areas;
	-- 2026-12-21, it used to look past the lock straight into the climb hill's wall), slowly pushing in
	local camA, camB, look
	if a.kind == "island" then
		local lockAt = a.lockPos or (a.O + a.F * (a.R + 12) + Vector3.new(0, 10, 0))
		look = a.busy:Lerp(lockAt, 0.3)
		camA = a.O + a.camDir * (a.R + 140) + Vector3.new(0, 46, 0)
		camB = a.O + a.camDir * (a.R + 112) + Vector3.new(0, 36, 0)
	else
		camA = Vector3.new(14, 27, 150)
		camB = Vector3.new(10, 24, 163)
		look = Vector3.new(0, 19, 232)
	end
	-- owner 2026-12-22: "move the lock to the camera angle ... unlock front and center so that you can see the island
	-- while unlocking". For the show the padlock leaves the island face and hangs in the middle of the shot, between
	-- the camera and the island (about a third of the screen high), facing the camera, so it breaks open with the
	-- island behind it. It follows the camera's push-in, so it stays centred the whole time.
	local function showBase(camCF: CFrame): CFrame
		local fwd = camCF.LookVector
		local tanH = math.tan(math.rad(camera.FieldOfView / 2))
		local vp = camera.ViewportSize
		local aspect = if vp.Y > 1 then vp.X / vp.Y else 16 / 9
		-- far enough that the body is at most ~20% of the screen high and ~15% wide (bigger hid the island)
		local d = math.max(lock.height / (0.2 * 2 * tanH), lock.width / (0.15 * 2 * tanH * aspect))
		-- body a little under the centre line, so body + shackle together sit in the middle
		local pos = camCF.Position + fwd * d - camCF.UpVector * (lock.height * 0.3)
		return CFrame.lookAt(pos, pos - fwd, camCF.UpVector) * lock.orientInv
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local savedOffset = if root then CFrame.new(root.Position):ToObjectSpace(camera.CFrame) else nil
	local savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 62
	camera.CFrame = CFrame.lookAt(camA, look)
	ClearView.Start("IslandUnlock", function()
		local list = { look }
		if a.lockPos then table.insert(list, a.lockPos) end
		return list
	end, function() return { fxRoot, shadow } end)
	-- fog between the camera and the island goes now (cut while the screen is black), so the shot is sharp; the
	-- rest of the fog rolls away with the chains
	if a.fog then
		local camPos = camA
		local toIsland = (look - camPos).Unit
		for _, pe in a.fog.emitters do
			local anchor = pe.Parent
			if anchor and anchor:IsA("BasePart") and (anchor.Position - camPos):Dot(toIsland) < (look - camPos).Magnitude + 20 then
				anchor:Destroy()
			end
		end
	end
	tween(blackout, 0.3, { BackgroundTransparency = 1 })

	local T_SHAKE, T_SPIN, T_POP, T_DROP, T_END = 0.4, 1.3, 2.2, 2.45, 4.6
	if not lock then T_SHAKE, T_SPIN, T_POP, T_DROP, T_END = 0.5, 0.6, 0.9, 0.95, 3.9 end -- the Garden: just the fog
	local t0 = os.clock()
	local kick = 0
	local dropBodies = {}
	local padFall -- { cf, v, w, t }
	local conn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		if intruded() then aborted = true end
		holdBlurOff()
		-- camera
		local p = math.clamp(t / T_END, 0, 1)
		local cf = CFrame.lookAt(camA:Lerp(camB, 1 - (1 - p) ^ 2), look)
		local lockBase = if lock then showBase(cf) else nil -- front and centre of the (unshaken) shot
		if lock then lock.showCF = lockBase end
		if kick > 0 then
			kick = math.max(0, kick - dt * 3)
			cf *= CFrame.Angles((math.random() - 0.5) * kick * 0.03, (math.random() - 0.5) * kick * 0.03, 0)
		end
		camera.CFrame = cf
		-- padlock
		if lock and lock.model.Parent then
			local bodyCF = lockBase
			local open = CFrame.identity
			if t >= T_SHAKE and t < T_SPIN then
				local q = (t - T_SHAKE) / (T_SPIN - T_SHAKE)
				local amp = math.sin(q * math.pi) * 0.6 + q * 0.4
				bodyCF = lockBase * CFrame.new(math.sin(t * 61) * lock.width * 0.015 * amp, 0, 0)
					* CFrame.Angles(0, 0, math.sin(t * 47) * 0.12 * amp)
			elseif t >= T_SPIN and t < T_DROP then
				local q = math.clamp((t - T_SPIN) / (T_POP - T_SPIN), 0, 1)
				local lift = math.sin(q * math.pi) * lock.height * 0.35
				bodyCF = lockBase * CFrame.new(0, lift, 0) * CFrame.Angles(0, easeInOut(q) * math.pi * 2, 0)
			end
			if t >= T_POP then
				-- the shackle pops up on its hinge leg and swings open round it
				local q = math.clamp((t - T_POP) / 0.4, 0, 1)
				local up = lock.up * math.min(1, q * 3) * lock.height * 0.16
				local ang = -math.rad(115) * easeOutBack(math.clamp((q - 0.15) / 0.85, 0, 1))
				open = CFrame.new(lock.hinge + up) * CFrame.fromAxisAngle(lock.up, ang) * CFrame.new(-lock.hinge)
			end
			if t >= T_DROP then
				if not padFall then
					-- pops up a little and drops out of the bottom of the shot, tumbling
					padFall = { cf = lockBase, v = cf.RightVector * (lock.width * (math.random() - 0.5) * 0.4) + Vector3.new(0, lock.width * 0.6, 0),
						w = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit * 4 }
				end
				padFall.v += Vector3.new(0, -lock.width * 3.2, 0) * dt
				padFall.cf = (padFall.cf + padFall.v * dt) * CFrame.fromAxisAngle(padFall.w.Unit, padFall.w.Magnitude * dt)
				bodyCF = padFall.cf
			end
			local fade = math.clamp((t - (T_DROP + 0.7)) / 0.6, 0, 1)
			local parts, cfs = {}, {}
			for _, part in lock.parts do
				local rel = lock.rels[part]
				table.insert(parts, part)
				table.insert(cfs, if lock.shackle[part] then bodyCF * open * rel else bodyCF * rel)
				if fade > 0 then part.Transparency = fade end
			end
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
		-- falling chain pieces
		if #dropBodies > 0 then
			local parts, cfs = {}, {}
			for _, b in dropBodies do
				local tt = t - b.start
				if tt < 0 then continue end
				if not b.going then
					b.going = true
					b.v = b.out * b.push + Vector3.new(0, b.push * 0.5, 0)
				end
				b.v += Vector3.new(0, -b.g, 0) * dt
				b.cf = (b.cf + b.v * dt) * CFrame.fromAxisAngle(b.w.Unit, b.w.Magnitude * dt)
				local fade = math.clamp((tt - 0.35) / 0.9, 0, 1)
				for i, part in b.parts do
					table.insert(parts, part)
					table.insert(cfs, b.cf * b.rels[i])
					part.Transparency = fade
				end
			end
			if #parts > 0 then workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged) end
		end
	end)

	local function waitUntil(tt: number): boolean
		while os.clock() - t0 < tt do
			if aborted then return false end
			task.wait()
		end
		return not aborted
	end

	local ok = waitUntil(T_SHAKE)
	if ok and lock then Sfx.Play("ChainRattle") end
	ok = ok and waitUntil(T_SPIN)
	if ok and lock then Sfx.Play("Swoosh", 0.8) end
	ok = ok and waitUntil(T_POP)
	if ok then
		if lock then Sfx.Play("LockClank") end
		Sfx.Play("IslandUnlock") -- 2026-12-17: layered unlock + boom + jingle + sparkle tail (was Unlock)
		kick = 1
		-- the burst goes off where the padlock is on screen (front and centre), or at the Garden arch
		local burstAt = if lock and lock.showCF then lock.showCF.Position else a.lockPos
		if burstAt then
			pcall(FxLayers.Burst, burstAt + Vector3.new(0, lock and lock.height * 0.5 or 0, 0),
				{ color = Color3.fromRGB(255, 214, 90), size = (lock and lock.width or 14) * 1.2, parent = fxRoot, count = 1.5 })
			sparkleBurst(burstAt, lock and lock.width or 16)
		end
		title.Text = string.upper(a.name) .. " UNLOCKED!"
		title.Visible = true
		title.TextTransparency, tStroke.Transparency = 0, 0
		tScale.Scale = 0
		tween(tScale, 0.45, { Scale = screenScale() }, Enum.EasingStyle.Back)
	end
	ok = ok and waitUntil(T_DROP)
	if ok then
		-- the fog rolls back
		clearFog(a, if lock then 2.2 else 2.6)
		-- chains go slack and fall in a wave out from the lock
		if a.pieces and #a.pieces > 0 then Sfx.Play("ChainDrop") end
		local maxD = 1
		for _, piece in a.pieces or {} do maxD = math.max(maxD, piece.dist or 0) end
		local size = if a.kind == "island" then 1 else 0.35
		for _, piece in a.pieces or {} do
			table.insert(dropBodies, {
				parts = piece.parts, rels = piece.rels, cf = piece.cf, out = piece.out or a.F,
				start = (T_DROP - 0.02) + 0.55 * ((piece.dist or 0) / maxD) + math.random() * 0.06,
				push = (6 + math.random() * 8) * size, g = 150 * size,
				w = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit * (1 + math.random() * 3),
			})
		end
		-- the black sweeps back to colour behind a ring of light racing out from the lock
		-- (its own Highlight fades; keepBlack leaves an island alone once it is no longer "locked")
		if a.hl then
			tween(a.hl, 1.3, { FillTransparency = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end
		shockwave(Vector3.new(a.lockPos.X, a.groundY, a.lockPos.Z), a.sweepR, 1.3, Color3.fromRGB(255, 236, 170))
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "IslandUnlockFlash"
		cc.Brightness = 0.18
		cc.Saturation = 0.25
		cc.Parent = Lighting
		tween(cc, 1.2, { Brightness = 0, Saturation = 0 })
		task.delay(1.3, cc.Destroy, cc)
		task.delay(0.7, function()
			a.revealed = true -- critters and bugs come back with the colour
			sweepYoinkables()
		end)
	end
	ok = ok and waitUntil(T_END)

	-- back to your frog
	tween(blackout, 0.25, { BackgroundTransparency = 0 })
	task.wait(0.27)
	conn:Disconnect()
	ClearView.Stop("IslandUnlock")
	openArea(a)
	title.Visible = false
	local r0 = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if r0 and savedOffset then camera.CFrame = CFrame.new(r0.Position) * savedOffset end
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = savedFov
	Cinema.Focus(false)
	releaseBlur()
	Cinema.Hold("IslandUnlock", false)
	tween(barTop, 0.3, { Position = UDim2.fromScale(0, -BAR) })
	tween(barBottom, 0.3, { Position = UDim2.fromScale(0, 1) })
	tween(blackout, 0.35, { BackgroundTransparency = 1 })
	task.delay(0.4, function() if not a.showing then gui.Enabled = false end end)
end

local function opened(a)
	if LockedIslands.OnOpened then
		local ok, err = pcall(LockedIslands.OnOpened, a.name)
		if not ok then warn("[LockedIslands] OnOpened: " .. tostring(err)) end
	end
end

local function playShow(a)
	local freeSince = nil
	while true do
		if a.want ~= true then return end
		if cameraFree() then
			freeSince = freeSince or os.clock()
			if os.clock() - freeSince >= 0.8 then break end
		else
			freeSince = nil
		end
		task.wait(0.1)
	end
	a.showing = true
	local ok, err = pcall(runShow, a)
	a.showing = false
	if not ok then
		warn("[LockedIslands] show for " .. a.name .. ": " .. tostring(err))
		pcall(ClearView.Stop, "IslandUnlock")
		releaseBlur()
		Cinema.Hold("IslandUnlock", false)
		if camera.CameraType == Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Custom end
		blackout.BackgroundTransparency = 1
		gui.Enabled = false
		openArea(a)
	end
	opened(a)
end

---------------------------------------------------------------- state from data
function LockedIslands.Update(snap)
	if type(snap) ~= "table" then return end
	for _, a in areas do
		a.want = Econ.ZoneOpen(snap, a.key)
	end
end
ClientData.Changed:Connect(function(snap) LockedIslands.Update(snap) end)

-- one worker: builds locks, plays shows one after another (in zone order)
task.spawn(function()
	while not ClientData.Get() do task.wait(0.2) end
	LockedIslands.Update(ClientData.Get())
	while true do
		for _, a in areas do
			if a.want == false and a.status ~= "locked" then
				local ok, built = pcall(lockArea, a)
				if not ok then warn("[LockedIslands] lock " .. a.name .. ": " .. tostring(built)) end
				task.wait() -- one area per frame
			elseif a.want == true then
				if a.status == nil then
					a.status = "open" -- open when you joined: no lock, no show
				elseif a.status == "locked" then
					playShow(a)
				end
			end
		end
		task.wait(0.25)
	end
end)

return LockedIslands
