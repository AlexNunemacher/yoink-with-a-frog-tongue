--[[
	TrainingService (ServerScriptService.Services.TrainingService, ModuleScript)
	Phase 7: the Lollipop Gym (Strength), Coach Cricket (stats) and Frog evolution.
	  - Buy lollipops in order. Standing on the 💪 Strength Pad (Map.Shops.LollipopGym.LickPad, beside the
	    gym; the gym's own ring only opens the shop) licks your best one LICKS_PER_SECOND times a
	    second: +Power Strength per lick, plus a few coins (v157: EconomyConfig.LollipopCoins). Strength = LUCK
	    (v157, EconomyConfig.StrengthLuck): rarer mutations and bigger critters.
	  - Coach Cricket sells levels of the 5 stats (EconomyConfig.Stats). YoinkService applies them.
	  - Evolve never resets anything: it needs tongue length and costs coins (EconomyConfig.Evolutions).
	Remotes (made in Main):
	  Train   RemoteFunction client -> server : ("Lollipop", index) | ("Stat", name) | ("Evolve") -> ok, message
	  TrainFx RemoteEvent    server -> client : (power) after each lick, for the "+N 💪" pop
	Places (built in Studio): Map.Shops.LollipopGym.LickPad, Map.Shops.CoachCricketField, Map.Hub.GrandpaToad_Placeholder.
	Grandpa Toad has no F prompt: his teal ring (Map.Hub.ToadRing, ShopRings) opens Evolve.
	Each gets a ProximityPrompt (F) with a "Menu" attribute; the client opens that menu.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local TrainingService = {}
local DataService

local LICK_GAP = 1 / Econ.LICKS_PER_SECOND
local BUBBLE_BOOST = 3 -- seconds of x2 licks from a popped bubble (short and snappy, session 30)
local lastTap = {}
local lastBubble, boostUntil = {}, {}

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
	return true, "🍭 " .. lolly.Name .. "! Lick it on the 💪 Strength Pad: +" .. short(lolly.Power) .. " 💪 and +" .. short(Econ.LollipopCoins(index)) .. " coins per lick"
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
	if d.Tongue < nextEvo.Tongue then return false, "Need " .. short(nextEvo.Tongue) .. " 👅 tongue first" end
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
local function onPad(player): boolean
	if not padCenter then return false end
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

	Train.OnServerInvoke = function(player, action, arg)
		if not allowed(player) then return false, "Slow down!" end
		if action == "Lollipop" and type(arg) == "number" then return buyLollipop(player, math.floor(arg)) end
		if action == "Stat" and type(arg) == "string" then return buyStat(player, arg) end
		if action == "Evolve" then return evolve(player) end
		if action == "Tap" then
			-- the big purple TAP button while training: one extra lick, at most 4 a second
			local t = os.clock()
			if t - (lastTap[player] or 0) < 0.25 or not onPad(player) then return false, "" end
			lastTap[player] = t
			local d = DataService.Get(player)
			local lolly = d and Econ.Lollipops[d.Lollipops or 0]
			if not lolly then return false, "Buy a lollipop at the Lollipop Gym first!" end
			local power = lolly.Power * (if Econ.HasPass(d, "x2Strength") then 2 else 1)
				* (if (boostUntil[player] or 0) > t then 2 else 1)
			local coins = Econ.LollipopCoins(d.Lollipops)
			DataService.Update(player, function(dd)
				dd.Strength = (dd.Strength or 1) + power
				dd.Coins += coins
				tutorialStep(dd, 6)
			end)
			TrainFx:FireClient(player, power)
			return true, ""
		end
		if action == "Bubble" then
			-- a x2 bubble popped while licking (TrainingUI spawns one every ~7s): 10s of double licks
			local t = os.clock()
			if not onPad(player) then return false, "" end
			if t - (lastBubble[player] or 0) < 5 then return false, "" end
			lastBubble[player] = t
			boostUntil[player] = t + BUBBLE_BOOST
			return true, "x2 Strength for " .. BUBBLE_BOOST .. "s! 💪"
		end
		return false, "?"
	end
	Players.PlayerRemoving:Connect(function(plr) lastCall[plr] = nil; lastBubble[plr] = nil; boostUntil[plr] = nil; lastTap[plr] = nil end)

	findPad()
	buildPrompts()

	-- licking: everyone on the pad with a lollipop gets +Power Strength per lick
	task.spawn(function()
		while true do
			task.wait(LICK_GAP)
			for _, plr in Players:GetPlayers() do
				local d = DataService.Get(plr)
				local lolly = d and Econ.Lollipops[d.Lollipops or 0]
				if lolly and onPad(plr) then
					local power = lolly.Power * (if Econ.HasPass(d, "x2Strength") then 2 else 1) -- x2 Strength Training pass
						* (if (boostUntil[plr] or 0) > os.clock() then 2 else 1) -- popped a x2 bubble
					local coins = Econ.LollipopCoins(d.Lollipops)
					DataService.Update(plr, function(dd)
						dd.Strength = (dd.Strength or 1) + power
						dd.Coins += coins -- v157: licking pays coins too
						tutorialStep(dd, 6)
					end)
					TrainFx:FireClient(plr, power)
				end
			end
		end
	end)
end

return TrainingService
