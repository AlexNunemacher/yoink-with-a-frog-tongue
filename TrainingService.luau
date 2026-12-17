--[[
	TrainingService (ServerScriptService.Services.TrainingService, ModuleScript)
	Phase 7: the Lollipop Gym (trains TONGUE), Coach Cricket (stats) and Frog evolution.
	  - Buy lollipops in order, with coins. Standing on the lick pad (Map.Shops.LollipopGym.LickPad, beside the
	    gym; the gym's own ring only opens the shop) licks your best one LICKS_PER_SECOND times a
	    second: +TONGUE per lick (EconomyConfig.LickTongue: lollipop x evolution x2 Tongue Training pass, x2 after a
	    perfect hit on the lick ring), plus a few coins (v157: EconomyConfig.LollipopCoins).
	  - 2026-12-15 lick ring (EconomyConfig.LickRing): while you lick, the server starts a timing ring now and then
	    (TrainFx "Ring", id, beginServerTime). Train("Perfect", id, clickStamp) inside the green window = x2 Tongue for
	    LickRingBoost(combo) s. One answer per ring, stamps checked like GrappleService. (Replaced the free x2 bubbles.)
	    2026-12-15 (owner: "remove strength in its entirety ... you train and get tongue"): was +Strength.
	  - Coach Cricket sells levels of the 5 stats (EconomyConfig.Stats). YoinkService applies them.
	  - Evolve never resets anything: it needs tongue length and costs coins (EconomyConfig.Evolutions).
	Remotes (made in Main):
	  Train   RemoteFunction client -> server : ("Lollipop", index) | ("Stat", name) | ("Evolve") -> ok, message
	          ("Perfect", ringId, stamp) -> ok, { hit, combo, boost } (2026-12-17: timed by the server; stamp ignored)
	        ("Lick") -> true: you tapped on the pad, licks pay in full for Econ.LickActiveWindow s; TrainFx adds `idle`
	  TrainFx RemoteEvent    server -> client : (tongue, boosted) after each lick, for the "+N 👅" pop
	                                            ("Ring", id, begin) a lick ring starts at server time `begin`
	Places (built in Studio): Map.Shops.LollipopGym.LickPad, Map.Shops.CoachCricketField, Map.Hub.GrandpaToad_Placeholder.
	Grandpa Toad has no F prompt: his teal ring (Map.Hub.ToadRing, ShopRings) opens Evolve.
	Each gets a ProximityPrompt (F) with a "Menu" attribute; the client opens that menu.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local TrainingService = {}
local DataService

local LICK_GAP = 1 / Econ.LICKS_PER_SECOND
local RING = Econ.LickRing -- 2026-12-15: x2 Tongue = a perfectly timed click on the lick ring (was: pop a free bubble)
local lastTap = {}
local boostUntil = {} -- os.clock() until which licks count x2
-- the timing ring, one per player on the pad: { id, begin (server time), done }; nextRing = server time of the next one
local rings, nextRing, ringIds, combo = {}, {}, {}, {}

-- per-player cooldown on the Train remote
local lastCall = {}
local function allowed(player): boolean
	local t = os.clock()
	if t - (lastCall[player] or 0) < 0.15 then return false end
	lastCall[player] = t
	return true
end

local function short(n: number): string
	return Econ.Short(n)
end

---------------------------------------------------------------- tutorial (UIController OBJECTIVES)
-- step 5 "BUY A LOLLIPOP!" (Tutorial == 4), step 6 "LICK TO TRAIN!" (Tutorial == 5)
local function tutorialStep(d, finished: number)
	if d.Tutorial == finished - 1 then
		d.Tutorial = finished
		d.TutorialProgress = 0
	end
end

---------------------------------------------------------------- shop actions
local function buyLollipop(player, index): (boolean, string)
	local lolly = Econ.Lollipops[index]
	local d = DataService.Get(player)
	if not (lolly and d) then return false, "That lollipop doesn't exist." end
	if (d.Lollipops or 0) >= index then return false, "You already have it!" end
	if index > (d.Lollipops or 0) + 1 then return false, "Buy the one before it first!" end
	if d.Coins < lolly.Cost then return false, "Need " .. short(lolly.Cost - d.Coins) .. " more coins" end
	DataService.Update(player, function(dd)
		dd.Coins -= lolly.Cost
		dd.Lollipops = index
		tutorialStep(dd, 5)
	end)
	return true, "🍭 " .. lolly.Name .. "! Lick it on the pad: +" .. short(Econ.LickTongue(DataService.Get(player))) .. " 👅 and +" .. short(Econ.LollipopCoins(index)) .. " coins per lick"
end

local function buyStat(player, stat): (boolean, string)
	local info = Econ.Stats[stat]
	local d = DataService.Get(player)
	if not (info and d) then return false, "Coach Cricket doesn't teach that." end
	local bought = Econ.StatBought(d, stat)
	if bought >= info.MaxLevel then return false, "Maxed out! 🏆" end
	local cost = Econ.StatCost(stat, bought)
	if d.Coins < cost then return false, "Need " .. short(cost - d.Coins) .. " more coins" end
	DataService.Update(player, function(dd)
		dd.Coins -= cost
		dd.Stats[stat] = bought + 2 -- saved level = bought + 1
	end)
	return true, "Level up! " .. stat:gsub("(%l)(%u)", "%1 %2")
end

local function evolve(player): (boolean, string)
	local d = DataService.Get(player)
	if not d then return false, "Try again in a moment." end
	local i = Econ.EvolutionIndex(d.Evolution)
	local nextEvo = Econ.Evolutions[i + 1]
	if not nextEvo then return false, "You're already the biggest frog there is! 🌌" end
	if d.Tongue < nextEvo.Tongue then return false, "Need " .. short(nextEvo.Tongue) .. " 👅 first" end
	if d.Coins < nextEvo.Coins then return false, "Need " .. short(nextEvo.Coins - d.Coins) .. " more coins" end
	DataService.Update(player, function(dd)
		dd.Coins -= nextEvo.Coins
		dd.Evolution = nextEvo.Name
	end)
	return true, "🐸 You evolved into a " .. nextEvo.Name .. "! Unlocked: " .. table.concat(nextEvo.Unlocks, ", ")
end

---------------------------------------------------------------- gym pad
local padCenter, padRadius, padTop
local function findPad()
	local gym = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Shops") and workspace.Map.Shops:FindFirstChild("LollipopGym")
	local padModel = gym and gym:FindFirstChild("LickPad")
	local pad = padModel and padModel:FindFirstChild("Top")
	if not pad then warn("[TrainingService] Map.Shops.LollipopGym.LickPad.Top not found: licking is off"); return end
	local cf, size = pad.CFrame, Vector3.new(pad.Size.Y, pad.Size.X, pad.Size.Z) -- a lying cylinder: X is its height
	padCenter = Vector3.new(cf.X, 0, cf.Z)
	padRadius = math.min(size.X, size.Z) / 2
	padTop = cf.Y + size.Y / 2
end
-- 2026-12-17 (CATCH agent's server move check): no licks while YoinkService says the frog just jumped implausibly
-- (a teleport onto the pad)
local Yoink
local function movePlausible(player): boolean
	if Yoink == nil then
		local ok, mod = pcall(function() return require(script.Parent:FindFirstChild("YoinkService")) end)
		Yoink = if ok and type(mod) == "table" and mod.MovePlausible then mod else false
	end
	return not Yoink or Yoink.MovePlausible(player)
end
local function onPad(player): boolean
	if not padCenter or not movePlausible(player) then return false end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum and hum.Health > 0) then return false end
	local p = root.Position
	return (Vector3.new(p.X, 0, p.Z) - padCenter).Magnitude <= padRadius and p.Y > padTop - 2 and p.Y < padTop + 10
end

---------------------------------------------------------------- prompts (F) that open the menus
local function addPrompt(parentPart: BasePart, menu: string, action: string, object: string, distance: number?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TrainPrompt"
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- E is the yoink key
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = distance or 14
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Menu", menu)
	prompt.Parent = parentPart
end
-- an invisible anchor at a spot (prompts need a part)
local function anchorAt(parent: Instance, name: string, pos: Vector3): BasePart
	local old = parent:FindFirstChild(name)
	if old then old:Destroy() end
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(1, 1, 1)
	p.Transparency = 1
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Position = pos
	p.Parent = parent
	return p
end
local function buildPrompts()
	local map = workspace:FindFirstChild("Map")
	local shops = map and map:FindFirstChild("Shops")
	if not shops then return end
	-- the Gym and Coach Cricket open by walking into their ring (ShopRings, client): no F prompt.
	-- The anchors stay: the tutorial points its arrow at them.
	if shops:FindFirstChild("LollipopGym") and padCenter then
		anchorAt(shops.LollipopGym, "PromptAnchor", Vector3.new(padCenter.X, padTop + 3, padCenter.Z))
	end
	local field = shops:FindFirstChild("CoachCricketField")
	local cricket = field and field:FindFirstChild("CricketBody")
	if cricket then
		anchorAt(field, "PromptAnchor", cricket.Position)
	end
	local toad = map:FindFirstChild("Hub") and map.Hub:FindFirstChild("GrandpaToad_Placeholder")
	if toad then
		local cf, size = toad:GetBoundingBox()
		-- at his feet: the tutorial arrow points here. No F prompt: his ring opens Evolve (ShopRings).
		anchorAt(toad, "PromptAnchor", Vector3.new(cf.X, cf.Y - size.Y / 2 + 3, cf.Z))
	end
end

---------------------------------------------------------------- start
function TrainingService.Start(services, remotes)
	DataService = services.DataService
	local Train = remotes:WaitForChild("Train")
	local TrainFx = remotes:WaitForChild("TrainFx")

	local function handle(player, action, arg) -- the shop / stat / evolve / tap actions (set as OnServerInvoke below)
		if not allowed(player) then return false, "Slow down!" end
		if action == "Lollipop" and type(arg) == "number" then return buyLollipop(player, math.floor(arg)) end
		if action == "Stat" and type(arg) == "string" then return buyStat(player, arg) end
		if action == "Evolve" then return evolve(player) end
		return false, "?"
	end
	-- 2026-12-15: the click on the lick ring. arg = ring id, stamp = the client's click time (workspace:GetServerTimeNow()).
	-- One answer per ring (no spamming: the ring is spent on the first click); a stamp from the future or too old counts
	-- as "now", so an old perfect stamp can't be replayed (same rule as GrappleService). Not under the 0.15 s Train cooldown.
	-- (callbacks can't be read back: never read Train.OnServerInvoke, wrap the local handler instead)
	Train.OnServerInvoke = function(player, action, arg, _stamp)
		-- 2026-12-17 playtest fix: "Lick" = you tapped / clicked / pressed on the pad (TrainingUI, at most ~4 a second).
		-- Licks pay in full only within Econ.LickActiveWindow s of one (see the lick loop). Cheap: no data write.
		-- ("Tap" was the old hidden TAP button's extra lick; it only counts as input now, so it can't add licks.)
		if action == "Lick" or action == "Tap" then
			lastTap[player] = os.clock()
			return true, ""
		end
		if action ~= "Perfect" then return handle(player, action, arg) end
		local r = rings[player]
		if not (r and not r.done and arg == r.id) then return false, { hit = false, reason = "nora" } end
		r.done = true
		-- 2026-12-17 (Breaker playtest): the client's stamp is no longer trusted. Same rule as YoinkService's Perfect Yoink: the click happened about half a round trip ago (GetNetworkPing is
		-- the round trip); green at any moment from LagEarly before that to LagLate after it counts.
		local clickAt = workspace:GetServerTimeNow() - player:GetNetworkPing() * 0.5
		local phaseA = (clickAt - RING.LagEarly - r.begin) / RING.Time
		local phaseB = (clickAt + RING.LagLate - r.begin) / RING.Time
		local from, to = Econ.LickRingWindow(DataService.Get(player)) -- 2026-12-16: tongue skins widen it (SkinBuffs Ring)
		local phase = (clickAt - r.begin) / RING.Time -- (sent back for debugging)
		local hit = phaseB >= from and phaseA <= to and onPad(player)
		if hit then
			combo[player] = (combo[player] or 0) + 1
			local secs = Econ.LickRingBoost(combo[player])
			boostUntil[player] = os.clock() + secs
			return true, { hit = true, combo = combo[player], boost = secs, phase = math.floor(phase * 1000) / 1000 }
		end
		combo[player] = 0
		return true, { hit = false, combo = 0, phase = math.floor(phase * 1000) / 1000 }
	end
	Players.PlayerRemoving:Connect(function(plr)
		lastCall[plr] = nil; boostUntil[plr] = nil; lastTap[plr] = nil
		rings[plr] = nil; nextRing[plr] = nil; ringIds[plr] = nil; combo[plr] = nil
	end)

	findPad()
	buildPrompts()

	-- licking: everyone on the pad with a lollipop gets +tongue per lick (2026-12-15: was +Strength)
	task.spawn(function()
		while true do
			task.wait(LICK_GAP)
			for _, plr in Players:GetPlayers() do
				local d = DataService.Get(plr)
				local lolly = d and Econ.Lollipops[d.Lollipops or 0]
				if lolly and onPad(plr) then
					local boosted = (boostUntil[plr] or 0) > os.clock()
					-- 2026-12-17: full licks only while you tap (Train "Lick"); AFK = LickIdleShare of the tongue, no coins
					local active = os.clock() - (lastTap[plr] or 0) <= Econ.LickActiveWindow
					local power = Econ.LickTongue(d) -- lollipop x evolution x2 Tongue Training pass x tongue skin Gym
						* (if boosted then 2 else 1) -- a perfect hit on the lick ring
						* (if active then 1 else Econ.LickIdleShare)
					local coins = if active then Econ.LollipopCoins(d.Lollipops) else 0
					local lickQuest = false
					DataService.Update(plr, function(dd)
						dd.Tongue = (dd.Tongue or 0) + power
						dd.Coins += coins -- v157: licking pays coins too
						tutorialStep(dd, 6)
						-- 2026-12-17: a day-1 "Lick" quest (ShopConfig.FirstDayQuests) counts active licks
						if active and dd.Quests and dd.Quests.List then
							for _, q in dd.Quests.List do
								if q.Kind == "Licks" and (q.Have or 0) < (q.Goal or 0) then lickQuest = true break end
							end
						end
					end)
					if lickQuest then
						local qp = ServerStorage:FindFirstChild("QuestProgress")
						if qp then qp:Fire(plr, "Lick") end
					end
					TrainFx:FireClient(plr, power, boosted, not active)
					-- the lick ring: the server decides when one starts (TrainFx "Ring", id, begin) and checks the click
					local now = workspace:GetServerTimeNow()
					local r = rings[plr]
					if r and now > r.begin + RING.Time * (1 + RING.Overrun) + RING.LagSlack + 0.5 then
						if not r.done then combo[plr] = 0 end -- never clicked = a miss
						rings[plr] = nil
						r = nil
					end
					if not nextRing[plr] then nextRing[plr] = now + RING.FirstDelay end
					if not r and now >= nextRing[plr] then
						ringIds[plr] = (ringIds[plr] or 0) + 1
						local begin = now + 0.2 -- a little lead so the client draws it from the start
						rings[plr] = { id = ringIds[plr], begin = begin, done = false }
						nextRing[plr] = begin + RING.Time * (1 + RING.Overrun) + RING.EveryMin + math.random() * (RING.EveryMax - RING.EveryMin)
						TrainFx:FireClient(plr, "Ring", ringIds[plr], begin)
					end
				elseif nextRing[plr] then
					-- off the pad: no ring, the combo and the schedule start over next time
					nextRing[plr], rings[plr], combo[plr] = nil, nil, 0
				end
			end
		end
	end)
end

return TrainingService
