--[[
	Notify (ReplicatedStorage.Notify, ModuleScript, client only)
	2026-12-15 (owner: "during the animation notifications can appear, hold notifications to go one at a time until
	after the animation is done"). ONE queue for every message that pops up on your screen: the top banners
	(Remotes.Notice, ReplicatedStorage.ShowBanner), the text over your frog's head (MovementClient), the "YOU CAN NOW
	BUY" drop-down, the coin rain headline (LuckyRain)...
	  - one at a time: each is fully shown (and gone) before the next one, with a short gap
	  - held: while any hold is on (catch tug + egg hatch, the Lollipop Gym camera, an island unlock show) nothing new
	    shows; messages wait and then play one by one once every hold is off
	  - the same message twice in the queue is shown once; with a long queue each one stays a bit shorter
	API:
	  Notify.Push(text, color?, opts?)  : a top banner (its look lives in PopupsClient). opts.sound = a FrogSounds name
	                                      played when it shows (Remotes.Notice uses "Fail")
	  Notify.PushShow(show, key?, opts?): anything else. opts.priority = goes ahead of ordinary messages (global rare catch). show(waiting) puts it on screen when its turn comes and returns
	                                      the seconds it stays (or yields until it's gone and returns nil).
	                                      waiting = how many more are queued. key: a repeat with the same key is dropped
	  Notify.SetHold(reason, on)        : e.g. SetHold("IslandUnlock", true) ... SetHold("IslandUnlock", false)
	  Notify.Held() -> boolean          : any hold on (= a cinematic owns the screen)
	  Notify.SetBannerRenderer(fn)      : PopupsClient: fn(text, color, waiting) -> seconds on screen
	  Notify.Busy(except?) -> boolean   : a hold other than except[reason] is on (direct pop-ups check it, see below)
  Notify.HoldChanged                : event (on: boolean) when the screen becomes held / free
Holds used now: "Tongue" (YoinkClient: the tongue is out, before the tug starts), "Catch" (CatchCinema tug + hatch),
"Gym" (CatchCinema.Focus, the Lollipop Gym camera), "Scene:<key>" (CatchCinema.Hold: the island unlock show),
"Grapple" (GrappleClient: the grapple ring, climb and rock slide).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Notify = {}

local GAP = 0.2 -- seconds of empty screen between two messages
local MAX_QUEUE = 12 -- more than this waiting: the oldest plain banners are dropped

local queue = {} -- { { text, color, opts } | { show, key } }
local holds = {} -- [reason] = true
local renderer: ((string, Color3?, number) -> number?)? = nil
local running = false
local Sfx = nil

local function held(): boolean
	return next(holds) ~= nil
end
Notify.Held = held

local function playSound(name: string)
	if not Sfx then
		local ok, m = pcall(function() return require(ReplicatedStorage:WaitForChild("FrogSounds")) end)
		if not ok then return end
		Sfx = m
	end
	pcall(Sfx.Play, name)
end

local function pump()
	if running then return end
	running = true
	task.spawn(function()
		while true do
			-- wait for the screen: no hold, and (for a banner) PopupsClient has registered how to draw one
			while #queue > 0 and (held() or (queue[1].show == nil and renderer == nil)) do task.wait(0.1) end
			local item = table.remove(queue, 1)
			if not item then break end
			local secs
			local ok, err = pcall(function()
				if item.opts and item.opts.sound then playSound(item.opts.sound) end
				if item.show then
					secs = item.show(#queue)
				else
					secs = (renderer :: any)(item.text, item.color, #queue)
				end
			end)
			if not ok then warn("[Notify] " .. tostring(err)) end
			if type(secs) == "number" and secs > 0 then task.wait(secs) end
			task.wait(GAP)
		end
		running = false
	end)
end

local function trim()
	while #queue > MAX_QUEUE do
		local dropped = false
		for i, it in queue do
			if it.text then
				table.remove(queue, i)
				dropped = true
				break
			end
		end
		if not dropped then break end
	end
end

function Notify.Push(text: string, color: Color3?, opts: { sound: string? }?)
	if type(text) ~= "string" or text == "" then return end
	for _, it in queue do
		if it.text == text then return end -- already waiting
	end
	table.insert(queue, { text = text, color = color, opts = opts })
	trim()
	pump()
end

-- opts.priority (2026-12-15, global rare-catch banner): jumps ahead of every ordinary message still waiting (after
-- earlier priority ones); holds still apply
function Notify.PushShow(show: (number) -> number?, key: string?, opts: { priority: boolean? }?)
	if type(show) ~= "function" then return end
	if key then
		for _, it in queue do
			if it.key == key then return end
		end
	end
	local item = { show = show, key = key, priority = (opts and opts.priority) or nil }
	if item.priority then
		local at = #queue + 1
		for i, it in queue do
			if not it.priority then at = i; break end
		end
		table.insert(queue, at, item)
	else
		table.insert(queue, item)
	end
	trim()
	pump()
end

-- 2026-12-15 (owner: "make it so the you can now buy notifications cant pop up doing animations or captures"):
-- HoldChanged(on) fires when the screen goes from free to held and back, so whatever is ALREADY showing can get out
-- of the way (PopupsClient hides its banners and sends an open "YOU CAN NOW BUY" back into the queue)
local holdChanged = Instance.new("BindableEvent")
Notify.HoldChanged = holdChanged.Event

function Notify.SetHold(reason: string, on: boolean)
	local before = held()
	if on then holds[reason] = true else holds[reason] = nil end
	local after = held()
	if before ~= after then holdChanged:Fire(after) end
end

-- Busy(except?) : a hold is on other than the ones named in except (e.g. { Gym = true }). For a pop-up that has to be
-- drawn directly (a menu's reply toast): if Busy(), PushShow it instead so it waits for the scene.
function Notify.Busy(except: { [string]: boolean }?): boolean
	for reason in holds do
		if not (except and except[reason]) then return true end
	end
	return false
end

function Notify.SetBannerRenderer(fn)
	renderer = fn
	if #queue > 0 then pump() end
end

return Notify
