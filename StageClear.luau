--[[
	StageClear (ReplicatedStorage.StageClear, ModuleScript, client only), 2026-12-16
	Owner: "When the animation for the Titan toad and the eggs are happening, make it so that any pieces of like mountain
	or wall or anything that would be above the animation or in the way gets made invisible ... make any map elements ...
	slightly transparent while the animation's happening."
	Makes room in the map for one egg show (HatchShow) on YOUR screen only. It works out AHEAD of time, from the sizes the
	egg will grow through and the cameras' planned paths, which map parts will be in the way, and fades them before they
	block anything. Nothing comes back until the show ends, so nothing flickers while the camera sways.
	  SPACE  inside the show (the egg, the animal, the light pillar, the toad's body, its fall and its leap): invisible
	  VIEW   between any planned camera position and the show: (almost) invisible
	  LOOM   tall pieces close by, and pieces at the edge of the shot in front of it: partly see-through
	  FLOOR  what you and the egg stand on is never touched
	The show is cut into stages (0 = the egg lands, 1.. = each growth step, last = the toad); HatchShow calls Stage(i) just
	before stage i starts.
	How: each volume is a box. Candidates come from workspace:GetPartBoundsInBox plus ClearView's index of CanQuery-false
	parts. A hill mesh's box is far bigger than its rock, so big meshes are tested by their real shape: bare copies go in
	a WorldModel outside workspace and GetPartsInPart asks there. No names are used. The work is spread over frames
	(BUDGET) and done once per stage; parts that stream in later are tested every CHECK seconds.
	All fades go through LocalHide (reason "StageClear"), collisions are never touched.
	A locked island is one black Highlight: if any of it is in the way, the whole island goes.
	API:
	  StageClear.Start(o)    o = { ground, look, height, width (egg at scale 1), scales = { number }, level, aspect, quick,
	                         pillar = boolean, toad = TitanToadScene.Plan(...)? }
	  StageClear.Stage(i)    stage i is about to start
	  StageClear.Stop(now?)  everything fades back (now = at once)
	  StageClear.Stats()     numbers for tests
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView"))

local StageClear = {}

local KEY, KEY_FX = "StageClear", "StageClearFx"
local FADE = 0.4 -- seconds, in and out
local SPACE, VIEW, LOOM = 1, 0.98, 0.65 -- how see-through
local LAYERED = 40 -- a VIEW part this big is a hill look: many sit on top of each other, so those go all the way
local FULL = 0.9 -- from here a part counts as gone (its signs and particles go too, the camera ignores it)
local LOOM_RISE = 12 -- studs above the floor before a piece "looms"
local PRECISE = 10 -- meshes bigger than this are tested by shape, not by box (a huge show: bigger than a quarter of it)
local SLICES = 8 -- boxes along a camera's view
local BUDGET, SHARE, BUDGET_MAX = 0.004, 0.2, 0.012 -- work per frame: this many seconds, or this share of a long frame (a slow device must be ready in time too)
local CHECK = 0.4 -- seconds between looks at parts that streamed in
local LOW = 1 -- studs above the floor: lower things (grass, petals) stay
local MAX = 2000 -- biggest box side a query takes

local FX = { "ParticleEmitter", "Beam", "Trail", "Decal", "Fire", "Smoke", "Sparkles" }
local V3 = Vector3.new

local entries = {} -- [part] = { goal, from, cur, t, items, guis }
local moving = {} -- [part] = true while it fades
local run: any = nil -- the show being cleared
local stepConn: RBXScriptConnection? = nil

---------------------------------------------------------------- fading
local function isFx(d: Instance): boolean
	for _, c in FX do
		if d:IsA(c) then return true end
	end
	return false
end
local function apply(e, v: number)
	e.cur = v
	for _, i in e.items do LocalHide.Fade(i, KEY, v) end
end
local function step(dt: number)
	for p in moving do
		local e = entries[p]
		if not e then moving[p] = nil continue end
		e.t = math.min(1, e.t + dt / FADE)
		local k = e.t * e.t * (3 - 2 * e.t)
		apply(e, e.from + (e.goal - e.from) * k)
		if e.t >= 1 then
			moving[p] = nil
			if e.goal <= 0 then
				for _, i in e.items do LocalHide.Unfade(i, KEY) end
				entries[p] = nil
			end
		end
	end
	if next(moving) == nil and stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
end
local function setGoal(p: BasePart, goal: number)
	local e = entries[p]
	if not e then
		if goal <= 0 then return end
		-- hidden by code outside LocalHide: leave it alone, or our restore would show it again
		if p.LocalTransparencyModifier >= 0.5 and not LocalHide.Has(p) then return end
		local items = if p.Transparency < 0.95 then { p :: any } else {}
		local guis = {}
		for _, d in p:GetDescendants() do
			if isFx(d) then table.insert(items, d)
			elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") then table.insert(guis, d) end
		end
		e = { goal = 0, from = 0, cur = 0, t = 1, items = items, guis = guis }
		entries[p] = e
	end
	if e.goal == goal then return end
	e.goal, e.from, e.t = goal, e.cur, 0
	if goal >= FULL then
		for _, g in e.guis do LocalHide.Disable(g, KEY_FX) end
	end
	moving[p] = true
	if not stepConn then stepConn = RunService.Heartbeat:Connect(step) end
end

---------------------------------------------------------------- volumes (boxes)
type Box = { cf: CFrame, size: Vector3, level: number, rough: boolean? }
local function box(frame: CFrame, lo: Vector3, hi: Vector3, level: number, rough: boolean?): Box
	hi = V3(hi.X, math.min(hi.Y, lo.Y + MAX), hi.Z)
	local s = hi - lo
	return { cf = frame * CFrame.new((lo + hi) / 2), size = V3(math.clamp(s.X, 0.2, MAX), math.clamp(s.Y, 0.2, MAX), math.clamp(s.Z, 0.2, MAX)),
		level = level, rough = rough }
end

-- the space every line from these cameras to these points passes through, as SLICES boxes. Everything is in `frame`.
-- shots = { { eye, { corner } } }
local function viewBoxes(out: { Box }, frame: CFrame, shots, low: number, pad: number, level: number, rough: boolean?)
	for i = 1, SLICES do
		local t0, t1 = (i - 1) / SLICES, i / SLICES
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, s in shots do
			for _, c in s[2] do
				local a, b = c:Lerp(s[1], t0), c:Lerp(s[1], t1)
				lo, hi = lo:Min(a):Min(b), hi:Max(a):Max(b)
			end
		end
		lo -= V3(pad, 0, pad)
		hi += V3(pad, pad, pad)
		if hi.Y > low then table.insert(out, box(frame, V3(lo.X, math.max(lo.Y, low), lo.Z), hi, level, rough)) end
	end
end

-- the corners of what a camera must show, and of everything it can see at that distance
local function shot(eye: Vector3, focus: Vector3, fov: number, aspect: number, lo: Vector3, hi: Vector3)
	local want = { eye, { V3(lo.X, lo.Y, hi.Z), V3(hi.X, lo.Y, hi.Z), V3(lo.X, hi.Y, hi.Z), V3(hi.X, hi.Y, hi.Z), V3(lo.X, hi.Y, lo.Z), V3(hi.X, hi.Y, lo.Z) } }
	local cf = CFrame.lookAt(eye, focus)
	local d = (focus - eye).Magnitude
	local y = math.tan(math.rad(fov / 2)) * d
	local x = y * aspect
	local all = { eye, { (cf * CFrame.new(-x, -y, -d)).Position, (cf * CFrame.new(x, -y, -d)).Position, (cf * CFrame.new(-x, y, -d)).Position, (cf * CFrame.new(x, y, -d)).Position } }
	return want, all
end

-- one size of the egg; `last` = the size it hatches at, so the animal's room and its camera too
local function eggStage(o, scale: number, last: boolean)
	local frame = CFrame.lookAt(o.ground, o.ground + o.look) -- -Z = away from you, +Z = toward the camera
	local s = math.max(scale, 0.6)
	local h, w = o.height * s, o.width * s
	local boxes: { Box } = {}
	table.insert(boxes, box(frame, V3(-w * 0.65, LOW, -w * 0.65), V3(w * 0.65, h * 1.25, w * 0.65), SPACE))
	-- the light pillar, and the way the egg falls
	table.insert(boxes, box(frame, V3(-w * 0.6, LOW, -w * 0.6), V3(w * 0.6, if o.pillar then math.max(400, h * 5) else o.height * 11, w * 0.6), SPACE))
	local half, top = w * 0.65, h * 1.15
	if last then
		half = h * (if o.quick then 0.6 else 0.85) -- an animal may be 1.6 times as wide as the egg is tall, and it turns
		top = h * 1.2
		table.insert(boxes, box(frame, V3(-half, LOW, -half), V3(half, top, half), SPACE))
	end
	-- the farthest the camera gets: the pull back on impact, the long lens in the hush, or the animal's shot
	local far = 3.6 * o.height * s ^ 0.95
	if last then far = math.max(far, 1.6 * h / (0.84 * 0.466 * o.aspect) + h * 0.6) end
	local focus = V3(0, h * 0.55, 0)
	local see, all = {}, {}
	local right = if o.level >= 3 then 0.3 + o.level * 0.02 else 0.12
	for _, pitch in { 8, 21 } do
		for _, yaw in { if o.level >= 3 then -0.24 else -0.04, 0, right } do
			local p = math.rad(pitch)
			local eye = focus + V3(math.sin(yaw) * math.cos(p), math.sin(p), math.cos(yaw) * math.cos(p)) * far
			local a, b = shot(eye, focus, 50, o.aspect, V3(-half, LOW, -half), V3(half, top, half))
			table.insert(see, a)
			table.insert(all, b)
		end
	end
	viewBoxes(boxes, frame, see, LOW, 1.5, VIEW)
	if last then viewBoxes(boxes, frame, all, LOOM_RISE, 0, LOOM, true) end
	return { boxes = boxes, r = math.clamp(h * 1.3, 32, 170), shape = math.max(PRECISE, h / 4) }
end

local function toadStage(o)
	local t = o.toad
	local frame, U = t.ROOT, t.U
	local boxes: { Box } = {}
	for _, b in t.space do
		table.insert(boxes, box(frame, V3(b[1].X * U, math.max(b[1].Y * U, LOW), b[1].Z * U), b[2] * U, SPACE))
	end
	local lo, hi = t.body[1] * U, t.body[2] * U
	lo = V3(lo.X, LOW, lo.Z)
	local see, all = {}, {}
	for _, k in t.cameras do
		local a, b = shot(frame:PointToObjectSpace(k.eye), frame:PointToObjectSpace(k.focus), k.fov, o.aspect, lo, hi)
		-- the scene's frame looks at you: -Z is toward the camera, so the near corners are at lo.Z
		a[2] = { V3(lo.X, lo.Y, lo.Z), V3(hi.X, lo.Y, lo.Z), V3(lo.X, hi.Y, lo.Z), V3(hi.X, hi.Y, lo.Z), V3(lo.X, hi.Y, hi.Z), V3(hi.X, hi.Y, hi.Z) }
		table.insert(see, a)
		table.insert(all, b)
	end
	viewBoxes(boxes, frame, see, LOW, 1.5, VIEW)
	viewBoxes(boxes, frame, all, LOOM_RISE, 0, LOOM, true)
	return { boxes = boxes, r = math.clamp(10 * U, 32, 170), shape = math.max(PRECISE, 2.5 * U) }
end

---------------------------------------------------------------- which parts are in them
local function halfIn(frame: CFrame, p: BasePart): (Vector3, Vector3) -- the part's middle and half size along the frame's axes
	local cf = frame:ToObjectSpace(p.CFrame)
	local h = p.Size / 2
	local X, Y, Z = cf.XVector * h.X, cf.YVector * h.Y, cf.ZVector * h.Z
	return cf.Position, X:Abs() + Y:Abs() + Z:Abs()
end
local function boxHits(b: Box, p: BasePart): boolean
	local c, e = halfIn(b.cf, p)
	local s = b.size / 2
	return math.abs(c.X) < s.X + e.X and math.abs(c.Y) < s.Y + e.Y and math.abs(c.Z) < s.Z + e.Z
end

local function breathe(R): boolean -- true = carry on
	if os.clock() - R.clock > R.budget then
		R.work += os.clock() - R.clock
		R.budget = math.clamp(RunService.Heartbeat:Wait() * SHARE, BUDGET, BUDGET_MAX)
		R.clock = os.clock()
	end
	return run == R
end

local function isShape(p: BasePart, over: number): boolean
	return p.Size.Magnitude > over and (p:IsA("MeshPart") or p:IsA("PartOperation"))
end
local function shapeOf(R, p: BasePart): BasePart?
	local q = R.shape[p]
	if q == nil then
		local ok, c = pcall(Instance.fromExisting, p)
		if ok and c then
			c.Anchored, c.CanQuery = true, true
			c.Parent = R.world
			R.back[c] = p
			q = c
		else
			q = false
		end
		R.shape[p] = q
	end
	return q or nil
end

local function mapPart(R, p: BasePart): boolean -- something of the map that can be seen (or that carries effects)
	if not p:IsDescendantOf(workspace) or p:IsA("Terrain") or p.Material == Enum.Material.Water then return false end
	if p.Transparency >= 0.95 and #p:GetChildren() == 0 then return false end
	for _, root in R.ignore do
		if p:IsDescendantOf(root) then return false end
	end
	return true
end

-- level per part for stage `st`; `only` = just these parts (they streamed in)
local function classify(R, st, only: { [BasePart]: boolean }?): boolean
	local got = {}
	local function add(p: BasePart, level: number)
		if R.floor[p] then R.floorHits[p] = true return end
		if p.Transparency >= 0.95 and level < VIEW then return end
		if level == VIEW and p.Size.Magnitude > LAYERED then level = SPACE end
		if level > (got[p] or 0) then got[p] = level end
	end
	local tall: Box = { cf = CFrame.new(R.o.ground + V3(0, LOOM_RISE + 500, 0)), size = V3(st.r * 2, 1000, st.r * 2), level = LOOM, rough = true }
	local list = table.clone(st.boxes)
	table.insert(list, tall)
	for _, b in list do
		local cands = {}
		if only then
			for p in only do if boxHits(b, p) then cands[p] = true end end
		else
			for _, p in workspace:GetPartBoundsInBox(b.cf, b.size, R.op) do cands[p] = true end
			local e = select(2, halfIn(CFrame.identity, { CFrame = b.cf, Size = b.size } :: any))
			ClearView.EachUnseen(b.cf.Position - e, b.cf.Position + e, function(p) cands[p] = true end)
		end
		if not breathe(R) then return false end
		local shapes = false
		for p in cands do
			local known = R.isMap[p]
			if known == nil then
				known = mapPart(R, p)
				R.isMap[p] = known
			end
			if not known or math.max(got[p] or 0, R.best[p] or 0) >= b.level then continue end -- (stages add up)
			if b.rough then
				if p.Size.Magnitude > 6 and boxHits(b, p) then add(p, b.level) end
			elseif isShape(p, st.shape) and boxHits(b, p) and shapeOf(R, p) then
				shapes = true
			elseif boxHits(b, p) then
				add(p, b.level)
			end
			if not breathe(R) then return false end
		end
		if shapes then
			R.probe.Size, R.probe.CFrame = b.size, b.cf
			for _, q in R.world:GetPartsInPart(R.probe, R.any) do
				local p = R.back[q]
				if p and cands[p] then add(p, b.level) end
			end
			if not breathe(R) then return false end
		end
	end
	for p, level in got do
		if level > (st.parts[p] or 0) then st.parts[p] = level end
		if level > (R.best[p] or 0) then R.best[p] = level end
	end
	return true
end

-- what you stand on: the map parts right under the egg's spot and under you, by their real shape
local function findFloor(R)
	local g, look = R.o.ground, R.o.look
	local right = look:Cross(Vector3.yAxis)
	local near = {}
	local at, size = CFrame.new(g), V3(34, 3, 34)
	local op = R.op
	for _, p in workspace:GetPartBoundsInBox(at, size, op) do near[p] = true end
	ClearView.EachUnseen(g - size / 2, g + size / 2, function(p) near[p] = true end)
	local b: Box = { cf = at, size = size, level = 0 }
	for p in near do
		if p.Transparency < 0.95 and boxHits(b, p) and mapPart(R, p) then
			if isShape(p, PRECISE) then shapeOf(R, p)
			else -- a plain block: its top is the floor
				local c, e = halfIn(at, p)
				if math.abs(c.Y + e.Y) < 0.8 and e.X > 2 and e.Z > 2 then R.floor[p] = true end
			end
		end
		if not breathe(R) then return end
	end
	for _, q in { { 0, 0 }, { -9, 0 }, { -4.5, 0 }, { 0, 3 }, { 0, -3 }, { -9, 3 }, { -9, -3 }, { 4, 0 } } do
		local p = g + look * q[1] + right * q[2]
		local ray = RaycastParams.new()
		local over: { Instance } = {}
		-- a flat part is never in the way, so it stays by itself and what lies on it (a boulder, a bush) may go.
		-- Nothing flat here (a ledge that is one mesh with its cliff): the biggest one is the floor and is kept.
		local main: BasePart? = nil
		for _ = 1, 8 do
			ray.FilterDescendantsInstances = over
			local hit = R.world:Raycast(p + V3(0, 1, 0), V3(0, -2.2, 0), ray)
			if not hit then break end
			table.insert(over, hit.Instance)
			local part = R.back[hit.Instance]
			if part and hit.Normal.Y > 0.7 then
				local c, e = halfIn(at, part)
				if c.Y + e.Y <= LOW then main = nil break end
				if not main or part.Size.Magnitude > main.Size.Magnitude then main = part end
			end
		end
		if main then R.floor[main] = true end
	end
end

---------------------------------------------------------------- locked islands (one black Highlight each)
local function island(p: Instance): Instance?
	local f = workspace:FindFirstChild("LockedSilhouette")
	if not (f and p:IsDescendantOf(f)) then return nil end
	local m = p
	while m.Parent ~= f do m = m.Parent :: Instance end
	return m
end
local function darkHighlights(R)
	local f = workspace:FindFirstChild("LockedIslandsFx")
	if not f then return end
	for _, h in f:GetChildren() do
		if h:IsA("Highlight") and h.Adornee and R.islands[h.Adornee] and os.clock() > R.islands[h.Adornee] then
			LocalHide.Disable(h, KEY_FX)
		end
	end
end

local function show(R, st)
	for p, level in st.parts do
		if not p.Parent then continue end
		local m = island(p)
		if m and not R.home then -- the one you stand on (only a test gets there) keeps its floor
			R.home = {}
			for f in R.floor do
				local i = island(f)
				if i then R.home[i] = true end
			end
		end
		if m and not R.home[m] then
			if level < FULL then continue end -- half see-through does nothing under a solid black Highlight
			if not R.islands[m] then
				R.islands[m] = os.clock() + FADE
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") and d.Transparency < 0.95 then setGoal(d, SPACE) end
				end
				task.delay(FADE + 0.05, function() if run == R then darkHighlights(R) end end)
			end
			level = SPACE
		end
		local e = entries[p]
		if not e or level > e.goal or not R.mine[p] then setGoal(p, level) end
		R.mine[p] = true
	end
end

---------------------------------------------------------------- the show
local function work(R)
	R.clock = os.clock()
	R.world.Parent = ReplicatedStorage
	findFloor(R)
	if run ~= R then return end
	for i, st in R.stages do
		if not classify(R, st) then return end
		st.ready = true
		R.readyAt[i] = os.clock() - R.t0
		if i <= R.stage then show(R, st) end
	end
	R.work += os.clock() - R.clock
	while run == R do
		task.wait(CHECK)
		if run ~= R then return end
		darkHighlights(R)
		if next(R.fresh) == nil then continue end
		local only = {}
		R.clock = os.clock()
		local fresh = R.fresh
		R.fresh = {}
		for p in fresh do
			R.isMap[p] = nil
			local m = mapPart(R, p) and island(p)
			if m and R.islands[m] then setGoal(p, SPACE) R.mine[p] = true
			elseif not entries[p] and mapPart(R, p) then only[p] = true end
			if not breathe(R) then return end
		end
		if next(only) then
			for i, st in R.stages do
				if not classify(R, st, only) then return end
				if i <= R.stage then show(R, st) end
			end
		end
		R.work += os.clock() - R.clock
	end
end

local function finish(R)
	if R.conn then R.conn:Disconnect() end
	R.world:Destroy()
end

function StageClear.Start(o)
	if run then
		finish(run)
		run = nil
	end
	local R: any = { o = o, t0 = os.clock(), clock = os.clock(), work = 0, budget = BUDGET, stage = 1, stages = {}, readyAt = {}, floor = {}, floorHits = {},
		shape = {}, back = {}, isMap = {}, best = {}, islands = {}, mine = {}, fresh = {}, ignore = ClearView.Ignore() }
	R.world = Instance.new("WorldModel")
	R.world.Name = "StageClearShapes"
	R.probe = Instance.new("Part")
	R.probe.Anchored, R.probe.CanQuery = true, false
	R.probe.Parent = R.world
	R.any = OverlapParams.new()
	R.any.RespectCanCollide = false
	R.op = OverlapParams.new()
	R.op.FilterType = Enum.RaycastFilterType.Exclude
	R.op.FilterDescendantsInstances = R.ignore
	R.op.RespectCanCollide = false
	local n = #o.scales
	table.insert(R.stages, eggStage(o, 1, n == 0))
	for i, s in o.scales do table.insert(R.stages, eggStage(o, s, i == n)) end
	if o.toad then table.insert(R.stages, toadStage(o)) end
	for _, st in R.stages do st.parts = {} end
	run = R
	-- an earlier show that is still fading back: its parts keep going unless this one needs them too
	R.conn = workspace.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then R.fresh[d] = true end
	end)
	task.spawn(function()
		local ok, err = xpcall(work, debug.traceback, R)
		if not ok then
			warn("[StageClear] " .. tostring(err))
			if run == R then StageClear.Stop() end
		end
	end)
end

-- stage i (0 = the egg lands) is about to start
function StageClear.Stage(i: number)
	local R = run
	if not R then return end
	local to = math.min(i + 1, #R.stages)
	while R.stage < to do
		R.stage += 1
		if R.stages[R.stage].ready then show(R, R.stages[R.stage]) end
	end
end

function StageClear.Stop(now: boolean?)
	if run then
		finish(run)
		run = nil
	end
	LocalHide.Release(KEY_FX)
	if now then
		LocalHide.Release(KEY)
		table.clear(entries)
		table.clear(moving)
		if stepConn then stepConn:Disconnect() stepConn = nil end
	else
		for p in entries do setGoal(p, 0) end
	end
end

-- the camera's pull-in (ClearView.SafeCamera) ignores what is (about to be) gone
ClearView.Cleared = function(p: BasePart): boolean
	local R = run
	if not R then return false end
	if R.floor[p] then return false end
	local e = entries[p]
	if e and e.goal >= FULL then return true end
	return not R.stages[R.stage].ready -- still working it out: don't jump in for a moment
end

function StageClear.Stats()
	local R = run
	local full, part, floorHits = 0, 0, {}
	for _, e in entries do
		if e.goal >= FULL then full += 1 elseif e.goal > 0 then part += 1 end
	end
	if R then for p in R.floorHits do table.insert(floorHits, p:GetFullName()) end end
	return { running = R ~= nil, full = full, part = part, entries = full + part, readyAt = R and R.readyAt, work = R and R.work,
		stages = R and #R.stages, stage = R and R.stage, floor = R and R.floor, floorHits = floorHits }
end

-- respawning or leaving in the middle: everything back at once
Players.LocalPlayer.CharacterRemoving:Connect(function() StageClear.Stop(true) end)

return StageClear
