--[[
	YoinkService (ServerScriptService.Services.YoinkService, ModuleScript)
	Phase 3 core: spawns bugs and critters, checks every yoink, runs tug-of-war, rolls catches.
	The client only says "I yoinked that" and "tap"; the server decides everything.

	Remotes (added to ReplicatedStorage.Remotes):
	  Yoink      RemoteFunction client -> server : (target: Model, stamp: number) -> result table
	  TugTap     RemoteEvent    client -> server : ()
	  TugUpdate  RemoteEvent    server -> client : (progress 0..1)
	  TugEnd     RemoteEvent    server -> client : (won: boolean, catch: table?)
	  YoinkFx    RemoteEvent    server -> all    : (player, targetPosition) so everyone sees tongues

	World: Workspace.Yoinkables holds every spawned bug/critter Model.
	Each one is tagged "Yoinkable" with attributes Type ("Bug"|"Critter"), Kind, Base (CFrame for the client bob).
]]
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local CritterModels = require(script.Parent:WaitForChild("CritterModels"))

local YoinkService = {}
local DataService
local rng = Random.new()

local folder = Instance.new("Folder")
folder.Name = "Yoinkables"
folder.Parent = workspace

---------------------------------------------------------------- models (stud low-poly placeholders)
local function part(model, name, shape, size, color, cf, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = model
	return p
end

local function makeBug(kind, cf)
	local info = Config.Bugs[kind]
	local m = Instance.new("Model")
	m.Name = kind
	local body = part(m, "Body", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), info.Color, cf)
	if kind == "Butterfly" then
		body.Size = Vector3.new(0.35, 0.35, 1)
		local wing = Color3.fromRGB(255, 170, 60)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.1, 0.06, 1.1), wing, cf * CFrame.new(-0.6, 0.1, -0.15) * CFrame.Angles(0, 0, math.rad(30)))
		part(m, "Wing", Enum.PartType.Block, Vector3.new(1.1, 0.06, 1.1), wing, cf * CFrame.new(0.6, 0.1, -0.15) * CFrame.Angles(0, 0, math.rad(-30)))
		part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.35, 0.1, 0.35), Color3.fromRGB(40, 30, 30), cf * CFrame.new(-0.7, 0.45, -0.1))
		part(m, "Spot", Enum.PartType.Ball, Vector3.new(0.35, 0.1, 0.35), Color3.fromRGB(40, 30, 30), cf * CFrame.new(0.7, 0.45, -0.1))
	elseif kind == "Dragonfly" then
		body.Size = Vector3.new(0.3, 0.3, 1.8)
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), info.Color, cf * CFrame.new(0, 0, -1))
		for _, z in { -0.4, 0 } do
			part(m, "Wing", Enum.PartType.Block, Vector3.new(1.3, 0.04, 0.3), Color3.fromRGB(200, 235, 255), cf * CFrame.new(-0.75, 0.15, z), 0.3)
			part(m, "Wing", Enum.PartType.Block, Vector3.new(1.3, 0.04, 0.3), Color3.fromRGB(200, 235, 255), cf * CFrame.new(0.75, 0.15, z), 0.3)
		end
	elseif kind == "Beetle" then
		body.Size = Vector3.new(1, 0.8, 1.2)
		body.Material = Enum.Material.Glass -- shiny shell
		part(m, "Head", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), Color3.fromRGB(25, 60, 35), cf * CFrame.new(0, 0, -0.65))
		part(m, "Horn", Enum.PartType.Block, Vector3.new(0.12, 0.5, 0.12), Color3.fromRGB(25, 60, 35), cf * CFrame.new(0, 0.25, -0.85) * CFrame.Angles(math.rad(-30), 0, 0))
	else
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.9, 0.08, 0.5), Color3.new(1, 1, 1), cf * CFrame.new(-0.55, 0.35, 0) * CFrame.Angles(0, 0, math.rad(25)), 0.35)
		part(m, "Wing", Enum.PartType.Block, Vector3.new(0.9, 0.08, 0.5), Color3.new(1, 1, 1), cf * CFrame.new(0.55, 0.35, 0) * CFrame.Angles(0, 0, math.rad(-25)), 0.35)
		part(m, "Eye", Enum.PartType.Ball, Vector3.new(0.32, 0.32, 0.32), Color3.fromRGB(220, 40, 40), cf * CFrame.new(-0.2, 0.15, -0.38))
		part(m, "Eye", Enum.PartType.Ball, Vector3.new(0.32, 0.32, 0.32), Color3.fromRGB(220, 40, 40), cf * CFrame.new(0.2, 0.15, -0.38))
	end
	if kind == "GoldenFly" then
		local s = Instance.new("Sparkles")
		s.SparkleColor = Color3.fromRGB(255, 230, 120)
		s.Parent = body
	end
	m.PrimaryPart = body
	return m
end

---------------------------------------------------------------- spawning
local function weightedPick(list)
	local total = 0
	for _, e in list do total += e.Weight end
	local r = rng:NextNumber() * total
	for _, e in list do
		r -= e.Weight
		if r <= 0 then return e end
	end
	return list[#list]
end
-- weighted pick lists: bugs (Golden Flies come from GoldenChance instead) and critters per zone
local bugList = {}
for name, b in Config.Bugs do
	if b.Weight > 0 then table.insert(bugList, { Name = name, Weight = b.Weight }) end
end
local critterLists = {} -- [zone] = { { Name, Weight } }
for name, c in Config.Critters do
	critterLists[c.Zone] = critterLists[c.Zone] or {}
	table.insert(critterLists[c.Zone], { Name = name, Weight = c.Weight })
end
local areas = {} -- { part, settings, bugs = n, critters = n }

local function randomPointIn(area: BasePart, low: number, high: number)
	local s = area.Size
	local x = rng:NextNumber(-s.X / 2 + 2, s.X / 2 - 2)
	local z = rng:NextNumber(-s.Z / 2 + 2, s.Z / 2 - 2)
	local y = -s.Y / 2 + rng:NextNumber(low, high)
	return area.CFrame * CFrame.new(x, y, z)
end

local function groundBelow(pos: Vector3)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { folder }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -60, 0), params)
	return hit and hit.Position
end

local spawnOne -- forward

local function register(m, area, typ, kind)
	m:SetAttribute("Type", typ)
	m:SetAttribute("Kind", kind)
	m:SetAttribute("Base", m:GetPivot())
	m:SetAttribute("Area", area.part:GetFullName())
	m:SetAttribute("Zone", area.part:GetAttribute("Zone") or 1) -- sets bug value and critter strength
	m:SetAttribute("Id", HttpService:GenerateGUID(false))
	CollectionService:AddTag(m, "Yoinkable")
	m.Parent = folder
end

function spawnOne(area, typ)
	if typ == "Bug" then
		local kind = "Fly"
		if rng:NextNumber() < area.settings.GoldenChance then
			kind = "GoldenFly"
		elseif not area.settings.Tutorial then
			kind = weightedPick(bugList).Name
		end
		local cf = randomPointIn(area.part, 3, math.min(area.part.Size.Y - 1, 9))
		local m = makeBug(kind, CFrame.new(cf.Position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
		register(m, area, "Bug", kind)
	else
		local cf = randomPointIn(area.part, 1, 2)
		local ground = groundBelow(cf.Position)
		local pos = if ground then ground + Vector3.new(0, 0.95, 0) else cf.Position
		-- the tutorial pond only has Ducklings; everywhere else picks from the zone's list by Weight
		local zone = area.part:GetAttribute("Zone") or 1
		local kind = if area.settings.Tutorial or not critterLists[zone] then "Duckling" else weightedPick(critterLists[zone]).Name
		local m = CritterModels.Build(kind, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), { glow = true })
		register(m, area, "Critter", kind)
	end
end

local function areaOf(m)
	local path = m:GetAttribute("Area")
	for _, a in areas do
		if a.part:GetFullName() == path then return a end
	end
end

local function removeAndRespawn(m)
	local area = areaOf(m)
	local typ = m:GetAttribute("Type")
	m:Destroy()
	if area then
		task.delay(rng:NextNumber(Config.Spawning.RESPAWN_MIN, Config.Spawning.RESPAWN_MAX), spawnOne, area, typ)
	end
end

---------------------------------------------------------------- tutorial progress
-- Tutorial = last finished step (see UIController OBJECTIVES). Phase 3 handles steps 1-3.
local STEP_GOALS = { [0] = { "Bug", 1 }, [1] = { "Bug", 5 }, [2] = { "Critter", 1 } }
local function advanceTutorial(d, event)
	local goal = STEP_GOALS[d.Tutorial]
	if not goal or goal[1] ~= event then return end
	d.TutorialProgress += 1
	if d.TutorialProgress >= goal[2] then
		d.Tutorial += 1
		d.TutorialProgress = 0
	end
end

---------------------------------------------------------------- yoink checks
local lastYoink = {} -- [player] = os.clock()
local bugsSinceGolden = {} -- [player] = bugs since the last Golden Fly (pity)
local tugs = {} -- [player] = session

local function characterRoot(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root and hum.Health > 0) then return nil end
	return root, hum
end


-- Pity (EconomyConfig.Pity): after N catches without a Rare (or better), the next catch is upgraded to a
-- Rare from the same zone ("a rare one was hiding!"). Same for Epic and Legendary.
local rarityRank = {}
for i, r in Config.RARITY_ORDER do rarityRank[r] = i end
local function applyPity(d, kind, zone)
	d.Pity = d.Pity or {}
	local rank = rarityRank[Config.Critters[kind].Rarity] or 1
	local upgraded
	for _, r in { "Legendary", "Epic", "Rare" } do
		d.Pity[r] = (d.Pity[r] or 0) + 1
		if not upgraded and rank < rarityRank[r] and d.Pity[r] >= Econ.Pity[r] then
			local options = {}
			for name, c in Config.Critters do
				if c.Zone == zone and c.Rarity == r then table.insert(options, name) end
			end
			if #options > 0 then
				kind = options[rng:NextInteger(1, #options)]
				rank = rarityRank[r]
				upgraded = true
			end
		end
	end
	for _, r in { "Legendary", "Epic", "Rare" } do
		if rank >= rarityRank[r] then d.Pity[r] = 0 end
	end
	return kind, upgraded
end

local function rollCatch(kind, perfect, zone)
	local info = Config.Critters[kind]
	local mutation
	for _, mu in Config.Mutations do
		local oneIn = mu.OneIn / (if perfect then Config.PERFECT_MUTATION_BOOST else 1)
		if rng:NextNumber() < 1 / oneIn then mutation = mu; break end
	end
	local size = weightedPick(Config.Sizes)
	-- coins/s in your pond: zone value x rarity x size x mutation (EconomyConfig)
	local rate = Econ.CritterRate(zone or 1, info.Rarity, size.Mult, if mutation then mutation.Mult else 1)
	return {
		Id = HttpService:GenerateGUID(false),
		Name = kind,
		Emoji = info.Emoji,
		Rarity = info.Rarity,
		Mutation = mutation and mutation.Name or nil,
		MutationColor = mutation and mutation.Color or nil,
		OneIn = mutation and mutation.OneIn or nil,
		Size = size.Name,
		Rate = rate,
		Zone = zone or 1,
		Perfect = perfect or nil,
	}
end

local remotes -- set in Start

local function endTug(player, won)
	local s = tugs[player]
	if not s then return end
	tugs[player] = nil
	local _, hum = characterRoot(player)
	if hum then hum.WalkSpeed = s.walk; hum.JumpPower = s.jump; hum.JumpHeight = s.jumpHeight end
	local m = s.target
	local catch
	if won and m.Parent then
		local zone = m:GetAttribute("Zone") or 1
		local full, lucky = false, false
		DataService.Update(player, function(d)
			if #d.Carried >= Config.CARRY_LIMIT then full = true; return end
			local kind
			kind, lucky = applyPity(d, s.kind, zone)
			catch = rollCatch(kind, s.perfect, zone)
			catch.Lucky = lucky or nil
			table.insert(d.Carried, catch)
			d.Frogedex[kind] = true
			advanceTutorial(d, "Critter")
		end)
		if full then catch = { Full = true } end
		if lucky and catch then
			task.delay(1.5, function()
				if player.Parent then remotes.Notice:FireClient(player, "LUCKY! A " .. catch.Rarity .. " " .. catch.Name .. " was hiding in there!") end
			end)
		end
		removeAndRespawn(m)
	elseif m.Parent then
		m:SetAttribute("Busy", nil) -- it got away; someone else can try
	end
	remotes.TugEnd:FireClient(player, won, catch)
end

local function onYoink(player, target, stamp)
	-- basic shape checks
	if typeof(target) ~= "Instance" or not target:IsDescendantOf(folder) or not CollectionService:HasTag(target, "Yoinkable") then
		return { ok = false, reason = "gone" }
	end
	if tugs[player] then return { ok = false, reason = "busy" } end
	local now = os.clock()
	if now - (lastYoink[player] or 0) < Config.COOLDOWN * 0.8 then return { ok = false, reason = "cooldown" } end
	local data = DataService.Get(player)
	local root, hum = characterRoot(player)
	if not (data and root) then return { ok = false, reason = "dead" } end
	local pos = target:GetPivot().Position
	local reach = Config.Reach(data.Tongue) + Config.REACH_LAG_MARGIN
	if (pos - root.Position).Magnitude > reach then return { ok = false, reason = "far" } end
	if target:GetAttribute("Busy") then return { ok = false, reason = "taken" } end
	lastYoink[player] = now
	remotes.YoinkFx:FireAllClients(player, pos)

	local typ = target:GetAttribute("Type")
	local kind = target:GetAttribute("Kind")
	if typ == "Bug" then
		target:SetAttribute("Busy", true)
		-- pity: after FIRST_GOLDEN_FLY_BY bugs without a Golden Fly, the next fly counts as golden
		local since = (bugsSinceGolden[player] or 0) + 1
		if kind ~= "GoldenFly" and since >= Econ.FIRST_GOLDEN_FLY_BY then kind = "GoldenFly" end
		bugsSinceGolden[player] = if kind == "GoldenFly" then 0 else since
		local gain = Config.Bugs[kind].Gain * Econ.BugGain(target:GetAttribute("Zone") or 1)
		DataService.Update(player, function(d)
			d.Tongue += gain
			advanceTutorial(d, "Bug")
		end)
		task.delay(Config.TONGUE_OUT, removeAndRespawn, target) -- let the tongue reach it first
		return { ok = true, kind = "Bug", gain = gain, name = Config.Bugs[kind].Display or kind }
	end

	-- critter: Perfect Yoink if the client's click time lands in the ring's green window
	local perfect = false
	if type(stamp) == "number" then
		local serverNow = workspace:GetServerTimeNow()
		local slack = 0.25 + player:GetNetworkPing() * 2
		if stamp <= serverNow + 0.05 and serverNow - stamp <= slack then
			local phase = Config.RingPhase(stamp)
			perfect = phase >= Config.RING_PERFECT_FROM and phase <= Config.RING_PERFECT_TO
		end
	end
	target:SetAttribute("Busy", true)
	local pull = Econ.Pull(target:GetAttribute("Zone") or 1, Config.Critters[kind].Rarity)
	local tap = Econ.TapPower(data.Strength or 1)
	local session = {
		pull = pull,
		tap = tap,
		-- way stronger than this critter: it just pops off in about a second
		instant = Econ.HOLD_TAP_RATE * tap >= pull * Econ.INSTANT_WIN_RATIO,
		target = target,
		kind = kind,
		perfect = perfect,
		progress = if perfect then Config.TUG_START_PERFECT else Config.TUG_START,
		started = now,
		taps = {},
		walk = hum.WalkSpeed,
		jump = hum.JumpPower,
		jumpHeight = hum.JumpHeight,
	}
	tugs[player] = session
	hum.WalkSpeed = 0 -- planted while tugging
	hum.JumpPower = 0
	hum.JumpHeight = 0
	return { ok = true, kind = "Critter", perfect = perfect, progress = session.progress, emoji = Config.Critters[kind].Emoji }
end

local function onTap(player)
	local s = tugs[player]
	if not s then return end
	local now = os.clock()
	-- keep only the last second of taps; ignore anything faster than the cap
	local recent = {}
	for _, t in s.taps do if now - t < 1 then table.insert(recent, t) end end
	if #recent >= Config.TUG_MAX_TAPS_PER_SECOND then s.taps = recent; return end
	table.insert(recent, now)
	s.taps = recent
	s.progress += s.tap
end

function YoinkService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder

	remotes.Yoink.OnServerInvoke = onYoink
	remotes.TugTap.OnServerEvent:Connect(onTap)
	Players.PlayerRemoving:Connect(function(plr)
		local s = tugs[plr]
		tugs[plr] = nil
		if s and s.target.Parent then s.target:SetAttribute("Busy", nil) end
		lastYoink[plr] = nil
		bugsSinceGolden[plr] = nil
	end)

	-- tug loop: critters pull back; send progress ~10x a second
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		for plr, s in tugs do
			if s.instant then s.progress += dt else s.progress -= s.pull * dt end
			if s.progress >= 1 then
				endTug(plr, true)
			elseif s.progress <= 0 or os.clock() - s.started > Config.TUG_TIMEOUT or not s.target.Parent or not characterRoot(plr) then
				endTug(plr, false)
			end
		end
		if acc >= 0.1 then
			acc = 0
			for plr, s in tugs do remotes.TugUpdate:FireClient(plr, math.clamp(s.progress, 0, 1)) end
		end
	end)

	-- spawn areas from the map
	for _, d in workspace:WaitForChild("Map"):GetDescendants() do
		if d:IsA("BasePart") and d.Name:match("^SpawnArea_") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			local settings = if d:GetAttribute("Tutorial") then Config.Spawning.Tutorial else Config.Spawning.Default
			local area = { part = d, settings = settings }
			table.insert(areas, area)
			for _ = 1, settings.Bugs do spawnOne(area, "Bug") end
			for _ = 1, settings.Critters do spawnOne(area, "Critter") end
		end
	end
end

return YoinkService
