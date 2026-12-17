--[[
	ClearView (ReplicatedStorage.ClearView, ModuleScript, client only)
	v163k (owner: "make other objects in the way of animations transparent and return them to normal after the
	animation"): while a camera animation plays, anything between the camera and what it films (trees, fences,
	signs, rails) turns see-through on YOUR screen only (LocalTransparencyModifier), and goes back to exactly how
	it was when the animation stops.
	API:
	  ClearView.Start(key, getTargets, getIgnore?, opts?) : getTargets() -> { Vector3 } the points the camera must see
	                                                  getIgnore() -> { Instance } never faded (optional)
	                                                  opts = { amount = 0.85, sweep = true } (optional)
	  ClearView.Stop(key)                           : puts back everything this key faded
	  ClearView.SafeCamera(focus, want, ignore?) -> Vector3 : `want` pulled in toward `focus` when terrain or a part too
	                                                  big to fade (ground slabs, cliffs) is in between
	Used by CatchCinema (tug + hatch cameras), TrainingUI (Lollipop Gym camera) and LockedIslands (unlock show).
	2026-12-15: fades go through LocalHide (reason "ClearView:<key>"), so a part another system also hides gets back
	its real original value whichever system lets go last.
	2026-12-15b (owner: "when capturing an animal around the pond or some objects, it's able to clip the camera into the
	pond walls, make sure that all walls or objects become transparent when capturing the critter"): a SWEEP key
	(opts.sweep) also fades parts the rays can't see: CanQuery-false meshes (pond rims, cliff columns, Garden walls,
	props; kept in a grid index here) and anything the camera itself is inside, by testing each part's box against a
	~1.2-stud tube round every line of sight. Rules (geometry only, no names): never the ground or water under the
	shot (box top below the subjects), never a big shell whose box holds a subject (a pond rim ring, an island rim),
	never parts over MAX_SIZE (SafeCamera pulls the camera in front of those instead). A sweep key gives a part back
	once it has stopped blocking for LINGER seconds, and fades at most MAX_FADED parts at once.
	2026-12-16: the egg show clears its own room ahead of time (StageClear). It uses EachUnseen (the CanQuery-false index,
	the biggest parts included) and Ignore, and sets ClearView.Cleared so SafeCamera doesn't pull in for a part that is gone.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))

local ClearView = {}

local FADE = 0.8 -- how see-through a blocker gets (default; the catch keys ask for 0.85)
local EVERY = 0.08 -- seconds between checks (~12 a second)
local MAX_SIZE = 200 -- bigger parts (ground, lake, island rims) are never faded: that would open holes in the world
local HITS_PER_RAY = 6
local MARGIN = 1.2 -- sweep: radius of the see-through tube round each line of sight
local SHELL = 40 -- sweep: a part at least this big whose box holds a subject is a shell (rim ring, floor), not a wall
local LINGER = 0.6 -- sweep: a part that stopped blocking comes back after this long
local MAX_FADED = 120 -- sweep: per key
local CELL = 32 -- grid cell (studs) of the CanQuery-false index

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local active = {} -- [key] = { targets, ignore, amount, sweep, seen = { [part] = os.clock() }, n }
local loop: RBXScriptConnection? = nil
local lastCheck = 0

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = false
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
op.RespectCanCollide = false
op.MaxParts = 200
local sp = RaycastParams.new()
sp.FilterType = Enum.RaycastFilterType.Exclude
sp.RespectCanCollide = false
sp.IgnoreWater = true

---------------------------------------------------------------- geometry
local function halfExtents(cf: CFrame, size: Vector3): Vector3 -- world-axis half size of a part's box
	local h = size / 2
	local X, Y, Z = cf.XVector, cf.YVector, cf.ZVector
	return Vector3.new(
		math.abs(X.X) * h.X + math.abs(Y.X) * h.Y + math.abs(Z.X) * h.Z,
		math.abs(X.Y) * h.X + math.abs(Y.Y) * h.Y + math.abs(Z.Y) * h.Z,
		math.abs(X.Z) * h.X + math.abs(Y.Z) * h.Y + math.abs(Z.Z) * h.Z)
end

-- does the segment a-b pass within `m` studs (box-wise) of the part's box?
local function segHits(p: BasePart, a: Vector3, b: Vector3, m: number): boolean
	local cf = p.CFrame
	local la, lb = cf:PointToObjectSpace(a), cf:PointToObjectSpace(b)
	local h = p.Size / 2
	local d = lb - la
	local t0, t1 = 0, 1
	for i = 1, 3 do
		local o = if i == 1 then la.X elseif i == 2 then la.Y else la.Z
		local dd = if i == 1 then d.X elseif i == 2 then d.Y else d.Z
		local e = (if i == 1 then h.X elseif i == 2 then h.Y else h.Z) + m
		if math.abs(dd) < 1e-6 then
			if o < -e or o > e then return false end
		else
			local u, v = (-e - o) / dd, (e - o) / dd
			if u > v then u, v = v, u end
			if u > t0 then t0 = u end
			if v < t1 then t1 = v end
			if t0 > t1 then return false end
		end
	end
	return true
end

local function inside(p: BasePart, pt: Vector3): boolean
	local l = p.CFrame:PointToObjectSpace(pt)
	local h = p.Size / 2
	return math.abs(l.X) < h.X and math.abs(l.Y) < h.Y and math.abs(l.Z) < h.Z
end

---------------------------------------------------------------- index of CanQuery-false parts (queries can't see them)
local cells = {} -- [cell] = { [part] = true }
local partCells = {} -- [part] = { cell }
local huge = {} -- [part] = true: CanQuery-false parts over MAX_SIZE (no cells; only EachUnseen gives them out)
local function unindex(p: Instance)
	huge[p] = nil
	local ks = partCells[p]
	if not ks then return end
	partCells[p] = nil
	for _, k in ks do
		local c = cells[k]
		if c then
			c[p] = nil
			if next(c) == nil then cells[k] = nil end
		end
	end
end
local function index(p: Instance)
	if not p:IsA("BasePart") or p.CanQuery or p:IsA("Terrain") then return end
	unindex(p)
	if p.Size.Magnitude > MAX_SIZE then
		huge[p] = true
		return
	end
	local c, e = p.Position, halfExtents(p.CFrame, p.Size)
	local ks = {}
	for x = math.floor((c.X - e.X) / CELL), math.floor((c.X + e.X) / CELL) do
		for z = math.floor((c.Z - e.Z) / CELL), math.floor((c.Z + e.Z) / CELL) do
			local k = x * 100000 + z
			local cell = cells[k]
			if not cell then
				cell = {}
				cells[k] = cell
			end
			cell[p] = true
			table.insert(ks, k)
		end
	end
	partCells[p] = ks
end
task.spawn(function()
	workspace.DescendantAdded:Connect(index)
	workspace.DescendantRemoving:Connect(unindex)
	local all = workspace:GetDescendants()
	for i, d in all do
		index(d)
		if i % 4000 == 0 then task.wait() end
	end
end)

-- every CanQuery-false part whose box may touch the world box lo..hi
function ClearView.EachUnseen(lo: Vector3, hi: Vector3, fn: (BasePart) -> ())
	local function test(p: any)
		if not p.Parent then return end
		local c, e = p.Position, halfExtents(p.CFrame, p.Size)
		if c.X + e.X > lo.X and c.X - e.X < hi.X and c.Y + e.Y > lo.Y and c.Y - e.Y < hi.Y and c.Z + e.Z > lo.Z and c.Z - e.Z < hi.Z then fn(p) end
	end
	for p in huge do test(p) end
	local x0, x1 = math.floor(lo.X / CELL), math.floor(hi.X / CELL)
	local z0, z1 = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL)
	local done = {}
	for x = x0, x1 do
		for z = z0, z1 do
			local cell = cells[x * 100000 + z]
			if cell then
				for p in cell do
					if not done[p] then
						done[p] = true
						test(p)
					end
				end
			end
		end
	end
end

---------------------------------------------------------------- fading
local function fade(p: BasePart, key, a)
	local reason = "ClearView:" .. key
	if a.seen then
		if a.seen[p] then a.seen[p] = os.clock() return end
		if a.n >= MAX_FADED then return end
	elseif LocalHide.Has(p, reason) then
		return
	end
	-- hidden by code outside LocalHide (the gym's portal): leave it alone, or our restore would show it again
	if p.LocalTransparencyModifier >= 0.5 and not LocalHide.Has(p) then return end
	LocalHide.Fade(p, reason, a.amount)
	if a.seen then
		a.seen[p] = os.clock()
		a.n += 1
	end
end

local function baseIgnore(extra: { Instance }?): { Instance }
	local base = {}
	for _, pl in Players:GetPlayers() do if pl.Character then table.insert(base, pl.Character) end end
	for _, n in { "Yoinkables", "LocalTongues", "CatchStage" } do -- critters, the tongue + tug puppet, the hatch stage
		local f = workspace:FindFirstChild(n)
		if f then table.insert(base, f) end
	end
	if extra then for _, i in extra do table.insert(base, i) end end
	return base
end

ClearView.Ignore = baseIgnore

-- sweep: every visible part whose box crosses the tube camera -> target
local function sweep(key, a, from: Vector3, targets: { Vector3 }, ignore: { Instance })
	local lowY = math.huge
	for _, t in targets do lowY = math.min(lowY, t.Y) end
	local tested = {}
	local function consider(p: BasePart)
		if tested[p] then return end
		tested[p] = true
		if p.Transparency >= 0.95 or p:IsA("Terrain") or p.Material == Enum.Material.Water then return end
		local size = p.Size.Magnitude
		if size > MAX_SIZE then return end
		local e = halfExtents(p.CFrame, p.Size)
		local top = p.Position.Y + e.Y
		-- the ground / water / floor under the shot: its top is below the subjects (flat sheets get a bit more room)
		if top <= lowY + (if e.Y * 2 < 1.5 then 1.5 else 0.6) then return end
		for _, root in ignore do
			if p:IsDescendantOf(root) then return end
		end
		if size >= SHELL then
			for _, t in targets do
				if inside(p, t) then return end -- a rim ring / shell round the subject: its box isn't a wall
			end
		end
		for _, t in targets do
			if segHits(p, from, t, MARGIN) then
				fade(p, key, a)
				return
			end
		end
	end
	for _, t in targets do
		local d = t - from
		local len = d.Magnitude
		if len < 0.1 then continue end
		-- parts spatial queries can see (their boxes overlap the tube)
		op.FilterDescendantsInstances = ignore
		local box = CFrame.lookAt(from + d / 2, t)
		for _, p in workspace:GetPartBoundsInBox(box, Vector3.new(MARGIN * 2, MARGIN * 2, len + MARGIN * 2), op) do
			consider(p)
		end
		-- parts they can't (CanQuery off): from the grid cells the tube crosses
		local lo = Vector3.new(math.min(from.X, t.X), 0, math.min(from.Z, t.Z)) - Vector3.new(MARGIN, 0, MARGIN)
		local hi = Vector3.new(math.max(from.X, t.X), 0, math.max(from.Z, t.Z)) + Vector3.new(MARGIN, 0, MARGIN)
		for x = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
			for z = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
				local cell = cells[x * 100000 + z]
				if cell then
					for p in cell do
						if p.Parent then consider(p) end
					end
				end
			end
		end
	end
end

local function check()
	local from = camera.CFrame.Position
	local now = os.clock()
	for key, a in active do
		local ok, targets = pcall(a.targets)
		if not ok or type(targets) ~= "table" then continue end
		local extra = nil
		if a.ignore then
			local ok2, x = pcall(a.ignore)
			if ok2 and type(x) == "table" then extra = x end
		end
		local base = baseIgnore(extra)
		local pts = {}
		for _, to in targets do
			if typeof(to) == "Vector3" then table.insert(pts, to) end
		end
		for _, to in pts do
			local ignore = table.clone(base)
			for _ = 1, HITS_PER_RAY do
				rp.FilterDescendantsInstances = ignore
				local r = workspace:Raycast(from, to - from, rp)
				if not r then break end
				local p = r.Instance
				if p:IsA("BasePart") and p ~= workspace.Terrain and p.Transparency < 0.95 and p.Size.Magnitude <= MAX_SIZE
					and p.Material ~= Enum.Material.Water then
					fade(p, key, a)
				end
				table.insert(ignore, p)
			end
		end
		if a.sweep and #pts > 0 then
			sweep(key, a, from, pts, base)
			-- parts that stopped blocking come back
			local reason = "ClearView:" .. key
			for p, t in a.seen do
				if now - t > LINGER or not p.Parent then
					a.seen[p] = nil
					a.n -= 1
					LocalHide.Unfade(p, reason)
				end
			end
		end
	end
end

local function ensureLoop()
	if loop then return end
	loop = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastCheck < EVERY then return end
		lastCheck = now
		check()
	end)
end

function ClearView.Start(key: string, getTargets: () -> { Vector3 }, getIgnore: (() -> { Instance })?, opts: { [string]: any }?)
	local o = opts or {}
	if active[key] then LocalHide.Release("ClearView:" .. key) end
	active[key] = {
		targets = getTargets, ignore = getIgnore, amount = tonumber(o.amount) or FADE,
		sweep = o.sweep == true, seen = if o.sweep then {} else nil, n = 0,
	}
	ensureLoop()
	check()
end

function ClearView.Stop(key: string)
	active[key] = nil
	LocalHide.Release("ClearView:" .. key)
	if next(active) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

-- where the camera may sit on the line focus -> want: in front of terrain and of parts too big to fade (those would
-- otherwise put the camera inside a cliff or under the ground). Smaller blockers are left to the fade, and so is
-- anything ClearView.Cleared says is gone (StageClear, during an egg show).
ClearView.Cleared = nil :: ((BasePart) -> boolean)?
function ClearView.SafeCamera(focus: Vector3, want: Vector3, extraIgnore: { Instance }?): Vector3
	local d = want - focus
	local len = d.Magnitude
	if len < 1 or len > 1000 then return want end -- (shapecasts stop at 1024 studs)
	local unit = d / len
	local ignore = baseIgnore(extraIgnore)
	local start, gone = focus, 0
	for _ = 1, 8 do
		sp.FilterDescendantsInstances = ignore
		local r = workspace:Spherecast(start, 0.6, want - start, sp)
		if not r then return want end
		local p = r.Instance
		local at = gone + r.Distance
		if p == workspace.Terrain or (p:IsA("BasePart") and p.Transparency < 0.95 and p.Size.Magnitude > MAX_SIZE
			and not (ClearView.Cleared and ClearView.Cleared(p))) then
			return focus + unit * math.clamp(at - 0.4, math.min(2.5, len), len)
		end
		table.insert(ignore, p)
		-- carry on from where this hit was (the next cast skips the part just found)
		gone = at
		start = focus + unit * gone
		if gone >= len then return want end
	end
	return want
end

-- respawning or leaving mid-animation: put everything back
player.CharacterRemoving:Connect(function()
	for key in active do ClearView.Stop(key) end
end)

return ClearView
