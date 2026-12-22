--[[
	YoinkSpawnsClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	2026-12-15 (owner: "make it so that critters are only captured per person ... you have your own critters and you
	have your own progression, and somebody hogging all the critters is not hurting you"):
	every player has their OWN bugs, critters and items. YoinkService keeps them (plain tables, one pool
	per player) and sends this client only ITS list over Remotes.MySpawns. This script builds the models locally in
	workspace.Yoinkables, only within BUILD_R studs of your frog (dropped again past DROP_R), with the attributes and
	tags the old server models had (Type, Kind, Zone, Id, Base, Busy, ClimbTier; tags Yoinkable + CritterTag),
	so YoinkClient, CritterTags, DuckAnimator, LockedIslands, CatchCinema and the tutorial arrow work as before.
	Other players' things never exist on your screen, and a yoink sends the Id (checked against your own pool).
	Ops arrive in batches: {"s"} clear (the full list follows), {"a", data} add, {"r", id} remove,
	{"b", id, busy} busy on/off, {"p", id, seconds} Magnet Moth pull (the bug glides to you with a purple glow).
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Models = require(ReplicatedStorage:WaitForChild("YoinkableModels"))
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MySpawns")
local folder = workspace:WaitForChild("Yoinkables")
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local BUILD_R, DROP_R = 360, 440 -- studs from your frog: built inside BUILD_R, removed past DROP_R
local BUILD_BUDGET = 0.004 -- seconds of model building per frame (nearest first)

local entries = {} -- [id] = { d = data, m = model?, base = CFrame?, busy = bool, pull = {}?, failed = bool? }
local pulling = {} -- [id] = entry (Magnet Moth)

---------------------------------------------------------------- phasing in
-- 2026-12-22 (owner: "when animals spawn in, have them have a short animation where they appear and phase into
-- existence"): something that spawns near you while you play fades in from the ground up with a flicker. A critter also
-- floats down turning to its spot (attribute SpawnK 0..1, YoinkClient's bobbing adds the move), in a glow of its rarity
-- colour with sparkles; its name tag comes when it is nearly solid. Bugs and items only do the quick fade.
-- Not for the list you get on joining, nor for things you simply walk up to. A yoink ends it at once.
-- Fades go through LocalHide, so a catch scene that hides the animals meanwhile stays right.
local PHASE = { Critter = 0.9, Bug = 0.45, Item = 0.45 } -- seconds
local PHASE_R = 150 -- studs from the camera (YoinkClient only moves things within 160)
local PHASE_MAX = 16 -- at once; more just appear
local PHASE_REASON = "SpawnIn"
local phasing, phaseCount = {}, 0 -- [e] = { t0, dur, parts = { { p, at, last } }, glow, spark, tagged }
local listAt = os.clock() -- when the full list last started coming in

local function endPhase(e)
	local ph = phasing[e]
	if not ph then return end
	phasing[e] = nil
	phaseCount -= 1
	for _, q in ph.parts do LocalHide.Unfade(q.p, PHASE_REASON) end
	if ph.glow then ph.glow:Destroy() end
	if ph.spark then game:GetService("Debris"):AddItem(ph.spark, 1.2) end
	if e.m then
		e.m:SetAttribute("SpawnK", nil)
		if ph.critter and not ph.tagged then CollectionService:AddTag(e.m, "CritterTag") end
	end
end

local function phaseIn(e): boolean
	local m, d = e.m, e.d
	local dur = PHASE[d.t]
	if not dur or phaseCount >= PHASE_MAX or e.busy or (d.cf.Position - camera.CFrame.Position).Magnitude > PHASE_R then return false end
	local ph = { t0 = os.clock(), dur = dur, parts = {}, critter = d.t == "Critter", tagged = false } :: any
	local cf, size = m:GetBoundingBox()
	local low, tall = cf.Position.Y - size.Y / 2, math.max(size.Y, 0.1)
	for _, p in m:GetDescendants() do
		if (p:IsA("BasePart") and p.Transparency < 1) or p:IsA("Decal") then
			local host = if p:IsA("BasePart") then p else p:FindFirstAncestorWhichIsA("BasePart")
			local at = if host then math.clamp((host.Position.Y - low) / tall, 0, 1) else 0
			table.insert(ph.parts, { p = p, at = at, last = 1 })
			LocalHide.Fade(p, PHASE_REASON, 1)
		end
	end
	if ph.critter then
		m:SetAttribute("SpawnK", 0)
		local info = Config.Critters[d.k]
		local color = info and Config.RARITY_COLORS[info.Rarity] or Color3.new(1, 1, 1)
		local glow = Instance.new("Highlight")
		glow.Name = "SpawnGlow"
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.FillColor, glow.OutlineColor = color:Lerp(Color3.new(1, 1, 1), 0.45), Color3.new(1, 1, 1)
		glow.FillTransparency, glow.OutlineTransparency = 0.1, 0
		glow.Parent = m
		ph.glow = glow
		local body = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
		if body then
			local spot = Instance.new("Attachment")
			spot.Name = "SpawnSpark"
			local s = Instance.new("ParticleEmitter")
			s.Enabled = false
			s.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			s.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
			s.LightEmission = 0.8
			local w = math.clamp(size.Magnitude * 0.09, 0.25, 1.6)
			s.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, w), NumberSequenceKeypoint.new(1, 0) })
			s.Lifetime = NumberRange.new(0.5, 1)
			s.Speed = NumberRange.new(size.Magnitude * 0.35, size.Magnitude * 0.8)
			s.Drag = 3
			s.SpreadAngle = Vector2.new(180, 180)
			s.Parent = spot
			spot.Parent = body
			s:Emit(14)
			ph.spark = spot
		end
	end
	phasing[e] = ph
	phaseCount += 1
	return true
end

RunService.Heartbeat:Connect(function()
	if phaseCount == 0 then return end
	local now = os.clock()
	for e, ph in phasing do
		local m = e.m
		local a = (now - ph.t0) / ph.dur
		if a >= 1 or not (m and m.Parent) then endPhase(e) continue end
		for i, q in ph.parts do
			-- from the feet to the head: each part takes 60% of the time, the highest start 40% in
			local k = math.clamp((a - q.at * 0.4) / 0.6, 0, 1)
			local hide = 1 - k * k * (3 - 2 * k)
			if ph.critter and k > 0 and k < 0.8 then hide += math.sin(now * 55 + i * 1.7) * 0.18 * (1 - k) end -- the flicker
			hide = math.floor(math.clamp(hide, 0, 1) * 20 + 0.5) / 20
			if hide ~= q.last then
				q.last = hide
				LocalHide.Fade(q.p, PHASE_REASON, hide)
			end
		end
		if ph.critter then
			m:SetAttribute("SpawnK", a)
			if ph.glow then
				ph.glow.FillTransparency = 0.1 + 0.9 * math.clamp((a - 0.25) / 0.75, 0, 1)
				ph.glow.OutlineTransparency = math.clamp((a - 0.4) / 0.6, 0, 1)
			end
			if a > 0.75 and not ph.tagged then
				ph.tagged = true
				CollectionService:AddTag(m, "CritterTag")
			end
		end
	end
end)

local function drop(e)
	endPhase(e)
	if e.m then
		e.m:Destroy()
		e.m = nil
	end
end

local function build(e)
	local d = e.d
	local ok, m = pcall(Models.Build, d)
	if not ok or not m then
		e.failed = true
		warn("[YoinkSpawns] could not build " .. tostring(d.t) .. " " .. tostring(d.k) .. ": " .. tostring(m))
		return
	end
	e.base = m:GetPivot()
	m:SetAttribute("Type", d.t)
	m:SetAttribute("Kind", d.k)
	m:SetAttribute("Zone", d.z or 1)
	m:SetAttribute("Id", d.i)
	m:SetAttribute("Base", e.base)
	if d.c then m:SetAttribute("ClimbTier", d.c) end
	if d.h then m:SetAttribute("ClimbHill", d.h) end -- 2026-12-15: which hill's ledge (YoinkClient aims only from that ledge)
	if e.busy then m:SetAttribute("Busy", true) end
	CollectionService:AddTag(m, "Yoinkable")
	m.Parent = folder
	e.m = m
	local fresh = e.bornAt ~= nil and os.clock() - e.bornAt < 2 -- it spawned just now (not: you walked up to it)
	e.bornAt = nil
	if not (fresh and phaseIn(e)) and d.t == "Critter" then CollectionService:AddTag(m, "CritterTag") end -- CritterTags shows its name + rarity
end

local function focusPos(): Vector3
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root then root.Position else camera.Focus.Position
end

local function stopPull(e)
	if e.pull then
		if e.pull.glow then e.pull.glow:Destroy() end
		e.pull = nil
	end
	pulling[e.d.i] = nil
	if e.m and e.base then e.m:SetAttribute("Base", e.base) end
end

remote.OnClientEvent:Connect(function(batch)
	if type(batch) ~= "table" then return end
	for _, op in batch do
		local what = op[1]
		if what == "a" then
			local d = op[2]
			local old = entries[d.i]
			if old then drop(old) end
			entries[d.i] = { d = d, busy = d.busy == true, bornAt = if os.clock() - listAt > 2 then os.clock() else nil }
		elseif what == "r" then
			local e = entries[op[2]]
			if e then
				entries[op[2]] = nil
				pulling[op[2]] = nil
				drop(e)
			end
		elseif what == "b" then
			local e = entries[op[2]]
			if e then
				e.busy = op[3] == true
				if e.busy then endPhase(e) end
				if e.m then e.m:SetAttribute("Busy", if e.busy then true else nil) end
				if not e.busy then stopPull(e) end
			end
		elseif what == "p" then
			local e = entries[op[2]]
			if e and e.m and e.base then
				endPhase(e)
				local glow = Instance.new("Highlight")
				glow.FillColor = Color3.fromRGB(220, 80, 255)
				glow.OutlineColor = Color3.fromRGB(255, 255, 255)
				glow.FillTransparency = 0.2
				glow.Parent = e.m
				e.pull = { t0 = os.clock(), secs = math.max(tonumber(op[3]) or 0.8, 0.1), from = e.base.Position, rot = e.base.Rotation, glow = glow }
				pulling[op[2]] = e
			end
		elseif what == "s" then
			listAt = os.clock()
			for _, e in entries do drop(e) end
			table.clear(entries)
			table.clear(pulling)
		end
	end
end)

-- build what's near, drop what's far (a few ms per frame, nearest first)
local queue, qi = {}, 1
local nextScan = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now >= nextScan then
		nextScan = now + 0.4
		local at = focusPos()
		table.clear(queue)
		qi = 1
		for _, e in entries do
			local d2 = (e.d.cf.Position - at).Magnitude
			if e.m then
				if d2 > DROP_R and not e.busy and not e.pull then drop(e) end
			elseif not e.failed and d2 < BUILD_R then
				table.insert(queue, { e = e, d = d2 })
			end
		end
		table.sort(queue, function(a, b) return a.d < b.d end)
	end
	local t0 = os.clock()
	while qi <= #queue and os.clock() - t0 < BUILD_BUDGET do
		local e = queue[qi].e
		qi += 1
		if entries[e.d.i] == e and not e.m and not e.failed then build(e) end
	end
end)

-- Magnet Moth: the bug glides to you (YoinkClient bobs it round its Base, so moving Base moves it)
RunService.RenderStepped:Connect(function()
	for id, e in pulling do
		local m, p = e.m, e.pull
		if not (m and m.Parent and p and entries[id] == e) then
			pulling[id] = nil
			continue
		end
		local k = math.clamp((os.clock() - p.t0) / p.secs, 0, 1)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local goal = if root then root.Position + Vector3.new(0, 2, 0) else p.from
		local cf = CFrame.new(p.from:Lerp(goal, k * k)) * p.rot
		m:SetAttribute("Base", cf)
		m:PivotTo(cf)
	end
end)

remote:FireServer("ready") -- the server answers with {"s"} + our whole list
