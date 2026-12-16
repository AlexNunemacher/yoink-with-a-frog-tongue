--[[
	TutorialService (ServerScriptService.Services.TutorialService, ModuleScript)
	Phase 8: runs the 8 tutorial steps on real events and logs the onboarding funnel.
	data.Tutorial = number of finished steps (0..8). The steps themselves are finished where they happen:
	  1-3 YoinkService (bugs, critter) · 4 PondService (Place / Equip Best near your pond; 2026-12-15: was the
	  walk-in deposit) · 5-6 TrainingService (lollipop, lick)
	  7 here: talk to Grandpa Toad (his F prompt) -> gift of +25 👅 (TutorialFx "Gift"; the client
	    shows confetti, then the Starter Pack)
	  8 here: tongue reaches 100 (TutorialProgress follows the tongue so the banner fills up)
	Also here:
	  - Tadpoles become Frogs for free at 100 👅 (Super Hop), with confetti (TutorialFx "Frog")
	  - the "Skip tutorial" setting (PasserTuto) finishes the tutorial
	  - analytics: AnalyticsService onboarding funnel, step 1 = joined, step n+1 = step n finished
	    (Studio playtests aren't recorded; check the Creator Dashboard after publishing)
	  - Studio only: ServerStorage.DevSetData (BindableEvent: player, {field = value}) for testing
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
TutorialService.GIFT_TONGUE = 25 -- Grandpa Toad's Golden Fly gift (step 7)
TutorialService.GARDEN_TONGUE = 250 -- step 8 goal (the Garden gate, EconomyConfig.Zones[2].Gate) (v163k: 250; v163j 200, was 300)
local STEP_NAMES = { -- v163k: the critter comes first
	"Catch a critter", "Yoink a bug", "Yoink 5 more", "Place it in your pond",
	"Buy a lollipop", "Lick for tongue", "Visit Grandpa Toad", "Reach 250 tongue",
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

---------------------------------------------------------------- checks after every data change
local busy = {}
local function check(player)
	if busy[player] or not player.Parent then return end
	local d = DataService.Get(player)
	if not d then return end
	busy[player] = true
	logProgress(player, d)

	-- "Skip tutorial" in Settings
	if d.Settings and d.Settings.PasserTuto and d.Tutorial < TutorialService.FINAL then
		DataService.Update(player, function(dd)
			dd.Tutorial = TutorialService.FINAL
			dd.TutorialProgress = 0
		end)
	end

	-- step 8: the banner follows your tongue up to 100
	if d.Tutorial == TutorialService.FINAL - 1 then
		local goal = TutorialService.GARDEN_TONGUE
		if d.Tongue >= goal then
			DataService.Update(player, function(dd)
				dd.Tutorial = TutorialService.FINAL
				dd.TutorialProgress = 0
			end)
		elseif d.TutorialProgress ~= math.floor(d.Tongue) then
			DataService.Update(player, function(dd) dd.TutorialProgress = math.floor(dd.Tongue) end)
		end
	end

	-- free evolutions (Frog at 100 👅): happen on their own
	local nextEvo = Econ.Evolutions[Econ.EvolutionIndex(d.Evolution) + 1]
	if nextEvo and nextEvo.Coins == 0 and d.Tongue >= nextEvo.Tongue then
		DataService.Update(player, function(dd) dd.Evolution = nextEvo.Name end)
		remotes.TutorialFx:FireClient(player, "Frog", nextEvo.Name, nextEvo.Unlocks)
	end
	busy[player] = nil
end

---------------------------------------------------------------- step 7: talk to Grandpa Toad
local function onToad(player)
	local d = DataService.Get(player)
	if not d or d.Tutorial ~= TutorialService.FINAL - 2 then return end
	DataService.Update(player, function(dd)
		dd.Tutorial = TutorialService.FINAL - 1
		dd.TutorialProgress = math.floor(dd.Tongue + TutorialService.GIFT_TONGUE)
		dd.Tongue += TutorialService.GIFT_TONGUE
	end)
	remotes.TutorialFx:FireClient(player, "Gift", TutorialService.GIFT_TONGUE)
end

---------------------------------------------------------------- start
function TutorialService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder
	remotes:WaitForChild("TutorialFx")

	DataService.Changed.Event:Connect(function(player)
		task.defer(check, player)
	end)
	Players.PlayerRemoving:Connect(function(plr)
		logged[plr] = nil
		busy[plr] = nil
	end)

	-- step 7: walking into Grandpa Toad's ring (Map.Hub.ToadRing) counts as talking to him
	local ring = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Hub") and workspace.Map.Hub:WaitForChild("ToadRing", 10)
	local center, radius = ring and ring:GetAttribute("Center"), ring and ring:GetAttribute("Radius")
	if typeof(center) == "Vector3" and type(radius) == "number" then
		task.spawn(function()
			while true do
				task.wait(0.3)
				for _, plr in Players:GetPlayers() do
					local d = DataService.Get(plr)
					if not d or d.Tutorial ~= TutorialService.FINAL - 2 then continue end
					local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
					if not root then continue end
					local p = root.Position
					if Vector3.new(p.X - center.X, 0, p.Z - center.Z).Magnitude <= radius and p.Y > center.Y - 3 and p.Y < center.Y + 12 then
						onToad(plr)
					end
				end
			end
		end)
	else
		warn("[TutorialService] Map.Hub.ToadRing not found: tutorial step 7 can't finish")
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
