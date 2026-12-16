--[[
	SceneDeclutter (ReplicatedStorage.SceneDeclutter, ModuleScript, client only)
	2026-12-16 (owner): "When grappling up the side of the mountain, make other parts of the UI disappear, such as other
	critters and bugs" / "While doing the grapple between islands ... make other objects like decor and critters
	invisible while you're doing this grapple animation. Also make other objects like decor and animals invisible while
	in the lollipop training".
	One clean-screen for the scenes where you are locked in (GrappleClient: ring, climb, miss, rock slide; TrainingUI:
	the Lollipop Gym camera). On YOUR screen only, while a key is on:
	  - every wild critter, bug, power-up and wild decor (Workspace.Yoinkables, built per player by YoinkSpawnsClient),
	    the critters and decor in every pond (PondCritters / PondDecor), the critters other players hold (HeldCritter),
	    the rarity tags over critters (PlayerGui.CritterTags) and every world decor folder (Map.*Decor, e.g.
	    Island.Decor, GardenDecor, FarmDecor..., not the shops' own) + Map.Plants.
	    All through LocalHide (reason "Declutter:<key>"), whole trees: a critter that spawns or streams in mid-scene is
	    hidden the moment its parts arrive. New roots (a pond's critters, a held critter) are picked up every 0.3 s.
	  - opts.hud = true: the HUD as well, through CatchCinema.Focus (the same clean screen as a catch or the gym: every
	    ScreenGui but the scene's own, the POND button, world labels), plus the Roblox player list (leaderboard).
	  - opts.keepDecor = true (2026-12-16, owner: "while grappling up ledges in garden, don't make decor invisible"): the
	    map decor folders, Map.Plants and pond decor stay on screen; only the critters, bugs, power-ups (Yoinkables), pond
	    critters, held critters and the critter tags hide. GrappleClient uses it for the Garden ledges.
	Pop-up messages are held by the scenes themselves (Notify.SetHold "Grapple" / "Gym").
	API:
	  SceneDeclutter.Start(key, opts?)   opts = { hud = boolean?, keepDecor = boolean? }
	  SceneDeclutter.Stop(key, fade?)    critters/decor fade back in over `fade` seconds (default 0.35), HUD comes back
	  SceneDeclutter.Active(key?) -> bool
	Start / Stop are idempotent per key (a Stop without a Start does nothing), so callers can Stop on every exit path
	(landing, miss, refusal, death, respawn).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))

local SceneDeclutter = {}

local player = Players.LocalPlayer
local Cinema = nil -- CatchCinema, loaded on first HUD use
local active = {} -- [key] = { gen = number, hud = boolean, keepDecor = boolean, playerList = boolean? }
local gens = {} -- [key] = number (bumped on every Start / Stop so old loops end)

-- world decor folders (scanned once a minute at most; another agent may be removing decor)
local decorCache, decorAt = {}, -math.huge
local function decorRoots()
	if os.clock() - decorAt < 60 then return decorCache end
	decorAt = os.clock()
	local list = {}
	local map = workspace:FindFirstChild("Map")
	if map then
		local shops = map:FindFirstChild("Shops")
		local ponds = map:FindFirstChild("PlayerPonds")
		for _, d in map:GetDescendants() do
			if (d:IsA("Folder") or d:IsA("Model")) and d.Name:find("Decor")
				and not (shops and d:IsDescendantOf(shops)) and not (ponds and d:IsDescendantOf(ponds)) then
				local inside = false
				for _, r in list do
					if d:IsDescendantOf(r) then inside = true break end
				end
				if not inside then table.insert(list, d) end
			end
		end
		local plants = map:FindFirstChild("Plants")
		if plants then table.insert(list, plants) end
	end
	decorCache = list
	return list
end

local function roots(keepDecor: boolean?): { Instance }
	local list = {}
	local function add(x: Instance?) if x then table.insert(list, x) end end
	add(workspace:FindFirstChild("Yoinkables"))
	local map = workspace:FindFirstChild("Map")
	local ponds = map and map:FindFirstChild("PlayerPonds")
	if ponds then
		for _, pond in ponds:GetChildren() do
			add(pond:FindFirstChild("PondCritters"))
			if not keepDecor then add(pond:FindFirstChild("PondDecor")) end
		end
	end
	for _, pl in Players:GetPlayers() do
		if pl ~= player and pl.Character then add(pl.Character:FindFirstChild("HeldCritter")) end
	end
	add(player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("CritterTags"))
	if not keepDecor then
		for _, r in decorRoots() do
			if r.Parent then add(r) end
		end
	end
	return list
end

local function setPlayerList(st, on: boolean)
	if on then
		local ok, v = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList)
		st.playerList = ok and v or false
		if st.playerList then pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, false) end
	elseif st.playerList then
		st.playerList = false
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, true)
	end
end

function SceneDeclutter.Start(key: string, opts)
	if active[key] then return end
	local reason = "Declutter:" .. key
	gens[key] = (gens[key] or 0) + 1
	local gen = gens[key]
	local st = { gen = gen, hud = opts ~= nil and opts.hud == true, keepDecor = opts ~= nil and opts.keepDecor == true }
	active[key] = st
	-- a fade-back of an earlier run may still hold parts half-faded: start clean so the trees re-hide them fully
	LocalHide.Release(reason)
	if st.hud then
		if not Cinema then Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema")) end
		Cinema.Focus(true)
		setPlayerList(st, true)
	end
	for _, r in roots(st.keepDecor) do LocalHide.HideTree(r, reason) end
	task.spawn(function()
		while gens[key] == gen do
			task.wait(0.3)
			if gens[key] ~= gen then break end
			for _, r in roots(st.keepDecor) do LocalHide.HideTree(r, reason) end -- no-op for roots already watched
		end
	end)
end

function SceneDeclutter.Stop(key: string, fade: number?)
	local st = active[key]
	if not st then return end
	active[key] = nil
	gens[key] = (gens[key] or 0) + 1
	local gen = gens[key]
	local reason = "Declutter:" .. key
	if st.hud and Cinema then
		Cinema.Focus(false)
		setPlayerList(st, false)
	end
	fade = fade or 0.35
	if fade <= 0 then
		LocalHide.Release(reason)
		return
	end
	-- fade the critters / decor back in (parts this key hides), then let go of everything
	task.spawn(function()
		local parts = {}
		for _, r in roots(st.keepDecor) do
			if r.Parent then
				for _, d in r:GetDescendants() do
					if (d:IsA("BasePart") or d:IsA("Decal")) and LocalHide.Has(d, reason) then table.insert(parts, d) end
				end
			end
		end
		local t0 = os.clock()
		while gens[key] == gen do
			local a = math.min(1, (os.clock() - t0) / fade)
			if a >= 1 then break end
			for _, p in parts do LocalHide.Fade(p, reason, 1 - a) end
			task.wait(0.05)
		end
		if gens[key] == gen then LocalHide.Release(reason) end -- else a new Start took over (it released first)
	end)
end

function SceneDeclutter.Active(key: string?): boolean
	if key then return active[key] ~= nil end
	return next(active) ~= nil
end

return SceneDeclutter
