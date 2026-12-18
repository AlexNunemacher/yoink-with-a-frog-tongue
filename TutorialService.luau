--[[
	TutorialService (ServerScriptService.Services.TutorialService, ModuleScript)
	2026-12-17 remake (owner: "capture an epic koi with a random mutation and size rarer than 1/5000, then catch one bug,
	then train in the gym, then tell them how to unlock new areas, show all major features and menus, 4 word text").
	-> the Onboarding note. data.Tutorial = number of finished steps (0..8), the same save field and the same 8 as before,
	so players who finished the old tutorial (8) never see it again and other scripts' checks (>= 8, == 3 ...) still hold.
	  0 -> 1  Catch the Epic Koi      YoinkService (the tutorial ring has one Koi, just for you; rarer than 1 in 5000)
	  1 -> 3  Yoink one bug           YoinkService (the old "5 bugs" step 2 is skipped: one bug finishes both)
	  3 -> 4  Place Koi in pond       PondService
	  4 -> 5  Buy a lollipop          ShopService / TrainingService (the gym)
	  5 -> 6  Lick to train           TrainingService
	  6 -> 7  Unlock new islands      here: walk into the Travel Portal (Map.Hub.TravelPortal) -> +25 tongue gift.
	                                  Grandpa Toad's ring also finishes it (players who were on the old "Visit Grandpa")
	  7 -> 8  Open Evolve             here: TutorialTour remote, the client sends the index of each menu you opened
	                                  (2026-12-17 owner: only the Evolve menu now; was a 6-menu feature tour)
	                                  (TutorialProgress = tour steps done, TOUR_STEPS of them). Was "reach 250 tongue".
	Also here:
	  - Tadpoles become Frogs for free at 100 👅 (Super Hop), with confetti (TutorialFx "Frog")
	  - no skipping (owner, 2026-12-17): the old "Skip tutorial" setting (PasserTuto) no longer finishes it
	  - analytics: AnalyticsService onboarding funnel, step 1 = joined, step n+1 = step n finished
	    (Studio playtests aren't recorded; check the Creator Dashboard after publishing)
	  - Studio only: ServerStorage.DevSetData (BindableEvent: player, {field = value}) and /newplayer for testing
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local TutorialService = {}
local DataService, remotes

TutorialService.FINAL = 8
TutorialService.GIFT_TONGUE = 25 -- Grandpa Toad's gift when you find the portal (step 7)
TutorialService.TOUR_STEPS = 1 -- Evolve (TutorialClient TOUR). 2026-12-17 (owner: "dont show ever menu in the tutorial,
-- just the evolve one"): was 6 (Critters, Frogedex, Daily, Quests, Shop, Evolve)
TutorialService.PORTAL_RADIUS = 7 -- studs from the Travel Portal's centre (flat) that count as "at the portal".
-- 2026-12-17: 14 -> 7, so the gift comes when you are IN the portal and its "Where to?" window (PortalClient, 9 studs
-- from the glow) is open: Grandpa explains the island list while you look at it (TutorialClient)
local STEP_NAMES = {
	"Catch the Epic Koi", "Yoink a bug", "(skipped)", "Place it in your pond",
	"Buy a lollipop", "Lick to train", "Find the portal", "Open Evolve",
}

---------------------------------------------------------------- analytics (onboarding funnel)
local logged = {} -- [player] = highest finished step already logged this session
local function logStep(player, step: number, name: string)
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, name)
	if not ok then warn("[TutorialService] analytics: " .. tostring(err)) end
end
local function logProgress(player, d)
	local done = math.clamp(d.Tutorial or 0, 0, TutorialService.FINAL)
	local from = logged[player]
	if from == nil then
		logStep(player, 1, "Joined")
		from = 0
	end
	for s = from + 1, done do
		logStep(player, s + 1, "Done: " .. STEP_NAMES[s])
	end
	logged[player] = math.max(from, done)
end

local function finish(player)
	DataService.Update(player, function(dd)
		dd.Tutorial = TutorialService.FINAL
		dd.TutorialProgress = 0
	end)
end

---------------------------------------------------------------- checks after every data change
local busy = {}
local function check(player)
	if busy[player] or not player.Parent then return end
	local d = DataService.Get(player)
	if not d then return end
	busy[player] = true
	logProgress(player, d)

	-- the tour counts its own steps in TutorialProgress. A save from the old tutorial ("reach 250 tongue" kept the
	-- tongue there) or from the 6-stop tour (1-5 stops done) starts the tour from the top: Evolve
	if d.Tutorial == TutorialService.FINAL - 1 and (d.TutorialProgress or 0) >= TutorialService.TOUR_STEPS then
		DataService.Update(player, function(dd) dd.TutorialProgress = 0 end)
	end

	-- free evolutions (Frog at 100 👅): happen on their own
	local nextEvo = Econ.Evolutions[Econ.EvolutionIndex(d.Evolution) + 1]
	if nextEvo and nextEvo.Coins == 0 and d.Tongue >= nextEvo.Tongue then
		DataService.Update(player, function(dd) dd.Evolution = nextEvo.Name end)
		remotes.TutorialFx:FireClient(player, "Frog", nextEvo.Name, nextEvo.Unlocks)
	end
	busy[player] = nil
end

---------------------------------------------------------------- step 7: the portal (or Grandpa Toad) -> gift
local function onPortal(player)
	local d = DataService.Get(player)
	if not d or d.Tutorial ~= TutorialService.FINAL - 2 then return end
	DataService.Update(player, function(dd)
		dd.Tutorial = TutorialService.FINAL - 1
		dd.TutorialProgress = 0
		dd.Tongue += TutorialService.GIFT_TONGUE
	end)
	remotes.TutorialFx:FireClient(player, "Gift", TutorialService.GIFT_TONGUE)
end

---------------------------------------------------------------- step 8: the feature tour
local lastTour = {}
local function onTour(player, index)
	if type(index) ~= "number" or index ~= index then return end
	local now = os.clock()
	if now - (lastTour[player] or 0) < 0.25 then return end
	lastTour[player] = now
	local d = DataService.Get(player)
	if not d or d.Tutorial ~= TutorialService.FINAL - 1 then return end
	index = math.floor(index)
	-- one step at a time, in order (the client sends the step it just finished)
	if index ~= (d.TutorialProgress or 0) + 1 then return end
	if index >= TutorialService.TOUR_STEPS then
		finish(player)
		remotes.TutorialFx:FireClient(player, "Done")
	else
		DataService.Update(player, function(dd) dd.TutorialProgress = index end)
	end
end

---------------------------------------------------------------- start
local function ringOf(model: Instance?, radius: number?): (Vector3?, number?)
	if not model then return nil end
	local c, r = model:GetAttribute("Center"), model:GetAttribute("Radius")
	if typeof(c) == "Vector3" and type(r) == "number" then return c, r end
	if model:IsA("Model") then return model:GetPivot().Position, radius end
	return nil
end

function TutorialService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder
	remotes:WaitForChild("TutorialFx")
	local tour = remotes:FindFirstChild("TutorialTour") or Instance.new("RemoteEvent")
	tour.Name = "TutorialTour" -- client -> server: (index) the tour step you just finished
	tour.Parent = remotes
	tour.OnServerEvent:Connect(onTour)

	DataService.Changed.Event:Connect(function(player)
		task.defer(check, player)
	end)
	Players.PlayerRemoving:Connect(function(plr)
		logged[plr] = nil
		busy[plr] = nil
		lastTour[plr] = nil
	end)

	-- step 7: the Travel Portal by spawn (its "Where to?" window shows every island and the tongue it needs) or
	-- Grandpa Toad's ring (Map.Hub.ToadRing)
	local hub = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Hub")
	local spots = {}
	local pc, pr = ringOf(hub and hub:WaitForChild("TravelPortal", 10), TutorialService.PORTAL_RADIUS)
	if pc then table.insert(spots, { pc, pr }) else warn("[TutorialService] Map.Hub.TravelPortal not found") end
	local tc, tr = ringOf(hub and hub:WaitForChild("ToadRing", 10))
	if tc then table.insert(spots, { tc, tr }) end
	if #spots > 0 then
		task.spawn(function()
			while true do
				task.wait(0.3)
				for _, plr in Players:GetPlayers() do
					local d = DataService.Get(plr)
					if not d or d.Tutorial ~= TutorialService.FINAL - 2 then continue end
					local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
					if not root then continue end
					local p = root.Position
					for _, s in spots do
						local c, r = s[1], s[2]
						if Vector3.new(p.X - c.X, 0, p.Z - c.Z).Magnitude <= r and math.abs(p.Y - c.Y) < 16 then
							onPortal(plr)
							break
						end
					end
				end
			end
		end)
	else
		warn("[TutorialService] no portal / ToadRing found: tutorial step 7 can't finish")
	end

	-- Studio-only test hook: set saved fields on a player
	if RunService:IsStudio() then
		local dev = ServerStorage:FindFirstChild("DevSetData") or Instance.new("BindableEvent")
		dev.Name = "DevSetData"
		dev.Parent = ServerStorage
		-- v163i (owner: "make it so i can play the tutorial"): type /newplayer in chat, stop, press Play again:
		-- you start as a brand-new player and play the whole tutorial. Your real save is kept and comes back after.
		local TextChatService = game:GetService("TextChatService")
		if not TextChatService:FindFirstChild("NewPlayerCommand") then
			local cmd = Instance.new("TextChatCommand")
			cmd.Name = "NewPlayerCommand"
			cmd.PrimaryAlias = "/newplayer"
			cmd.Parent = TextChatService
			cmd.Triggered:Connect(function(source)
				local player = Players:GetPlayerByUserId(source.UserId)
				if not player then return end
				if DataService.IsFresh(player) then
					remotes.Notice:FireClient(player, "You are already a new player! Stop and press Play to get your real save back.")
					return
				end
				DataService.Update(player, function(dd) dd.DevFreshNext = true end)
				DataService.SaveNow(player)
				remotes.Notice:FireClient(player, "Stop and press Play again: you will start as a NEW player and play the tutorial. Your real save is kept!")
			end)
		end
		dev.Event:Connect(function(player, fields)
			if typeof(player) ~= "Instance" or type(fields) ~= "table" then return end
			DataService.Update(player, function(dd)
				for k, v in fields do
					if k == "Stats" or k == "Settings" then
						for k2, v2 in v do dd[k][k2] = v2 end
					else
						dd[k] = v
					end
				end
			end)
		end)
	end
end

return TutorialService
