--[[
	RareCatchService (ServerScriptService.Services, ModuleScript) - 2026-12-15
	Owner: "Add a global display that all players playing the game will see. If one player gets a critter that has a
	combined rarity of 1 in 7.5 mil or rarer, it'll globally display that message to all players. And it'll say the
	rarity and size and critter that they got."

	- YoinkService.endTug calls RareCatchService.Announce(player, catch) after every won critter tug.
	- The odds used are catch.TotalOneIn: exactly the "1 in N" the catch reveal (CatchCinema) ends on =
	  species 1-in-N x size 1-in-N (only sizes bigger than Normal) x mutation 1-in-N. It is the BASE odds, before luck
	  (luck only changes how often you roll it; the reveal shows luck separately as "xN luck").
	- Announced when TotalOneIn >= YoinkConfig.GLOBAL_ANNOUNCE_ONE_IN (7,500,000).
	- This server: fired straight to every player (Remotes.RareCatch). Every other server: MessagingService topic
	  "RareCatch" (MessagingService does not reliably echo back to the sender, and not at all in Studio).
	- Payload is fixed game text + the catcher's DisplayName (no free text, nothing to filter).
	- Limits: one publish per catch Id (dedupe), at most PUBLISH_PER_MINUTE publishes per server per minute (queued,
	  extras dropped), 3 tries with back-off; received messages are deduped by Id and capped per minute too.
	Client: RareCatchClient (StarterPlayerScripts) draws the banner through Notify (priority) + a chat system message.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MessagingService = game:GetService("MessagingService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))

local RareCatchService = {}

local TOPIC = "RareCatch"
local PUBLISH_PER_MINUTE = 20 -- far under MessagingService's 150 + 60 x players per minute
local SHOW_PER_MINUTE = 12 -- received from other servers: more than this in a minute are dropped (spam guard)
local MAX_QUEUE = 10

local remote: RemoteEvent? = nil
local seen = {} -- [catch Id] = os.clock() (dedupe: our own echo, repeats)
local pubTimes, showTimes = {}, {}
local pubQueue = {}
local pumping = false

local function threshold(): number
	return Config.GLOBAL_ANNOUNCE_ONE_IN or 7_500_000
end

local function prune(list: { number })
	local now = os.clock()
	while list[1] and now - list[1] > 60 do table.remove(list, 1) end
end

local function markSeen(id: string): boolean -- true = new
	local now = os.clock()
	for k, t in seen do
		if now - t > 600 then seen[k] = nil end
	end
	if seen[id] then return false end
	seen[id] = now
	return true
end

-- only known fields, with types checked (messages from other servers are still just data)
local function clean(p): { [string]: any }?
	if type(p) ~= "table" or type(p.Id) ~= "string" or type(p.Name) ~= "string" or type(p.Critter) ~= "string" then return nil end
	local oneIn = tonumber(p.OneIn)
	if not oneIn or oneIn < threshold() then return nil end
	local function str(v, n) return if type(v) == "string" then string.sub(v, 1, n or 40) else nil end
	return {
		Id = string.sub(p.Id, 1, 64),
		Name = string.sub(p.Name, 1, 40),
		UserId = tonumber(p.UserId),
		Critter = string.sub(p.Critter, 1, 40),
		Kind = str(p.Kind),
		Emoji = str(p.Emoji, 16),
		Rarity = str(p.Rarity, 20),
		Size = str(p.Size, 20),
		Mutation = str(p.Mutation, 20),
		MutationColor = str(p.MutationColor, 9),
		OneIn = math.floor(oneIn),
	}
end

local function showHere(p)
	if not remote or not markSeen(p.Id) then return end
	remote:FireAllClients(p)
end

local function pump()
	if pumping then return end
	pumping = true
	task.spawn(function()
		while #pubQueue > 0 do
			prune(pubTimes)
			if #pubTimes >= PUBLISH_PER_MINUTE then
				task.wait(60 - (os.clock() - pubTimes[1]) + 0.1)
				continue
			end
			local p = table.remove(pubQueue, 1)
			table.insert(pubTimes, os.clock())
			for try = 1, 3 do
				local ok, err = pcall(MessagingService.PublishAsync, MessagingService, TOPIC, p)
				if ok then break end
				warn("[RareCatch] publish failed (try " .. try .. "): " .. tostring(err))
				task.wait(2 ^ try)
			end
		end
		pumping = false
	end)
end

-- called by YoinkService after a won critter tug
function RareCatchService.Announce(player: Player, catch)
	if type(catch) ~= "table" or catch.Full or catch.Type ~= "Critter" then return end
	local oneIn = tonumber(catch.TotalOneIn) or 0
	if oneIn < threshold() then return end
	local p = clean({
		Id = catch.Id or game:GetService("HttpService"):GenerateGUID(false),
		Name = player.DisplayName,
		UserId = player.UserId,
		Critter = catch.Name,
		Kind = catch.Kind or catch.Name,
		Emoji = catch.Emoji,
		Rarity = catch.Rarity,
		Size = catch.Size,
		Mutation = catch.Mutation,
		MutationColor = catch.MutationColor,
		OneIn = oneIn,
	})
	if not p then return end
	showHere(p) -- this server, right away
	p.Job = game.JobId
	if #pubQueue < MAX_QUEUE then
		table.insert(pubQueue, p)
		pump()
	end
end

function RareCatchService.Start(remotes: Folder)
	local r = remotes:FindFirstChild("RareCatch") or Instance.new("RemoteEvent")
	r.Name = "RareCatch"
	r.Parent = remotes
	remote = r :: RemoteEvent
	task.spawn(function()
		for try = 1, 5 do
			local ok, err = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(msg)
				local data = msg and msg.Data
				if type(data) == "table" and data.Job == game.JobId and game.JobId ~= "" then return end -- our own echo
				local p = clean(data)
				if not p then return end
				prune(showTimes)
				if #showTimes >= SHOW_PER_MINUTE then return end
				table.insert(showTimes, os.clock())
				showHere(p)
			end)
			if ok then return end
			warn("[RareCatch] subscribe failed (try " .. try .. "): " .. tostring(err))
			task.wait(5 * try)
		end
	end)
end

return RareCatchService
