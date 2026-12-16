--[[
	YoinkSpawnsClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	2026-12-15 (owner: "make it so that critters are only captured per person ... you have your own critters and you
	have your own progression, and somebody hogging all the critters is not hurting you"):
	every player has their OWN bugs, critters, items, decor and blooms. YoinkService keeps them (plain tables, one pool
	per player) and sends this client only ITS list over Remotes.MySpawns. This script builds the models locally in
	workspace.Yoinkables, only within BUILD_R studs of your frog (dropped again past DROP_R), with the attributes and
	tags the old server models had (Type, Kind, Zone, Id, Base, Busy, Bloom, ClimbTier; tags Yoinkable + CritterTag),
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
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MySpawns")
local folder = workspace:WaitForChild("Yoinkables")
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local BUILD_R, DROP_R = 360, 440 -- studs from your frog: built inside BUILD_R, removed past DROP_R
local BUILD_BUDGET = 0.004 -- seconds of model building per frame (nearest first)

local entries = {} -- [id] = { d = data, m = model?, base = CFrame?, busy = bool, pull = {}?, failed = bool? }
local pulling = {} -- [id] = entry (Magnet Moth)

local function drop(e)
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
	if d.b then m:SetAttribute("Bloom", true) end
	if d.c then m:SetAttribute("ClimbTier", d.c) end
	if d.h then m:SetAttribute("ClimbHill", d.h) end -- 2026-12-15: which hill's ledge (YoinkClient aims only from that ledge)
	if e.busy then m:SetAttribute("Busy", true) end
	CollectionService:AddTag(m, "Yoinkable")
	if d.t == "Critter" then CollectionService:AddTag(m, "CritterTag") end -- CritterTags shows its name + rarity
	m.Parent = folder
	e.m = m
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
			entries[d.i] = { d = d, busy = d.busy == true }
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
				if e.m then e.m:SetAttribute("Busy", if e.busy then true else nil) end
				if not e.busy then stopPull(e) end
			end
		elseif what == "p" then
			local e = entries[op[2]]
			if e and e.m and e.base then
				local glow = Instance.new("Highlight")
				glow.FillColor = Color3.fromRGB(220, 80, 255)
				glow.OutlineColor = Color3.fromRGB(255, 255, 255)
				glow.FillTransparency = 0.2
				glow.Parent = e.m
				e.pull = { t0 = os.clock(), secs = math.max(tonumber(op[3]) or 0.8, 0.1), from = e.base.Position, rot = e.base.Rotation, glow = glow }
				pulling[op[2]] = e
			end
		elseif what == "s" then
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
