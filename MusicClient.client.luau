--[[
	MusicClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	v162s music revamp (owner's reference video: research how GTA uses music for atmosphere and tension,
	then decide where and when each song plays):
	  - Each area has its own playlist, picked from where you stand: the hub island (smooth jazz),
	    the Garden (bright, playful) and the Farm (country). Walking into another area crossfades (3 s).
	  - Breathing room: after a song ends there is a quiet gap of 8-20 s before the next one, so the
	    music never becomes wallpaper (open-world games leave space between cues).
	  - Tension: while a tug-of-war catch is on screen (CatchCinema sets SoundService.MusicMood = "Tense")
	    the area song drops to 30% and a driving tension cue fades in over it; it fades out when the tug ends.
	  - Ducking: big sound effects (Perfect, Catch, Unlock) set SoundService.DuckUntil (FrogSounds); the
	    music dips to 45% under them so the reward is heard.
	  - Every track's volume comes from an in-Studio loudness measurement (AudioAnalyzer average RMS), so all
	    songs sit at the same level (target RMS x volume ~ 0.045).
	Follows the Music toggle in Settings (data key Settings.Musique). Tracks are free Creator Store audio.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))

-- { id, volume } : volume = loudness target / measured RMS
local PLAYLISTS = {
	Hub = {
		{ 101443293051695, 0.28 }, -- Smooth Ambient Jazz Piano & Gentle Trumpet
		{ 112264709514001, 0.265 }, -- Bossa Breeze
		{ 115115619185822, 0.33 }, -- Relaxing Elevator Jazz
	},
	Garden = {
		{ 1841083941, 0.23 }, -- Fun Times
		{ 9045803411, 0.45 }, -- High Five Happy (c)
	},
	Farm = {
		{ 89124471925220, 0.13 }, -- Westward Wagonette
	},
}
local TENSION = { 97549415332187, 0.43 } -- HUNTING
local FARM_CENTER = Vector3.new(400, 0, 50)
local HUB_RADIUS = 175
local HUB_CENTER = Vector3.new(0, 0, 40) -- 2026-12-15: the start area moved 40 studs north (was the origin)
local CROSSFADE = 3
local GAP_MIN, GAP_MAX = 8, 20
local TENSE_MAIN = 0.3
local DUCK = 0.45

local player = Players.LocalPlayer
local rng = Random.new()

local function newSound(name)
	local s = Instance.new("Sound")
	s.Name = name
	s.Volume = 0
	s.Parent = SoundService
	return s
end

-- two decks for crossfades + the tension layer
local decks = { newSound("MusicA"), newSound("MusicB") }
local live = 1
local tension = newSound("MusicTension")
tension.SoundId = "rbxassetid://" .. TENSION[1]
tension.Looped = true

local state = {
	area = nil, -- area whose playlist is on
	index = {}, -- last index per area
	trackVol = 0, -- the live track's own volume
	fade = 1, -- 0..1 crossfade level of the live deck
	gapUntil = 0,
	enabled = true,
	tenseLevel = 0,
	duckLevel = 1,
}

local function areaAt(pos: Vector3): string
	local flat = Vector3.new(pos.X, 0, pos.Z)
	if (flat - FARM_CENTER).Magnitude < 110 then return "Farm" end
	if (flat - HUB_CENTER).Magnitude < HUB_RADIUS then return "Hub" end
	return "Garden"
end

local function nextTrack(area)
	local list = PLAYLISTS[area]
	local i = state.index[area] or rng:NextInteger(1, #list)
	if #list > 1 then
		local j
		repeat j = rng:NextInteger(1, #list) until j ~= i
		i = j
	end
	state.index[area] = i
	return list[i]
end

local function start(area, fresh)
	local old = decks[live]
	live = 3 - live
	local d = decks[live]
	local t = nextTrack(area)
	d.SoundId = "rbxassetid://" .. t[1]
	d.TimePosition = 0
	d.Volume = 0
	if state.enabled then d:Play() end
	state.area = area
	state.gapUntil = 0
	state.trackVol = t[2]
	state.fade = fresh and 1 or 0
	-- the old deck fades out on its own
	local oldVol = old.Volume
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < CROSSFADE do
			old.Volume = oldVol * (1 - (os.clock() - t0) / CROSSFADE)
			task.wait()
		end
		old:Stop(); old.Volume = 0
	end)
end

for _, d in decks do
	d.Ended:Connect(function()
		if d ~= decks[live] then return end
		-- a quiet gap, then the next song of the same area
		state.gapUntil = os.clock() + rng:NextNumber(GAP_MIN, GAP_MAX)
	end)
end

RunService.Heartbeat:Connect(function(dt)
	if not state.enabled then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local area = root and areaAt(root.Position) or (state.area or "Hub")
	local now = os.clock()
	if state.area ~= area then
		start(area, state.area == nil)
	elseif state.gapUntil > 0 and now >= state.gapUntil then
		state.gapUntil = 0
		start(area, true)
	end
	-- smooth levels
	state.fade = math.min(1, state.fade + dt / CROSSFADE)
	local tenseTarget = SoundService:GetAttribute("MusicMood") == "Tense" and 1 or 0
	state.tenseLevel += (tenseTarget - state.tenseLevel) * math.min(1, dt * (tenseTarget > state.tenseLevel and 2.5 or 1.2))
	local duckTarget = (SoundService:GetAttribute("DuckUntil") or 0) > now and DUCK or 1
	state.duckLevel += (duckTarget - state.duckLevel) * math.min(1, dt * (duckTarget < state.duckLevel and 10 or 2))
	local mainMul = (1 - state.tenseLevel * (1 - TENSE_MAIN)) * state.duckLevel
	decks[live].Volume = state.trackVol * state.fade * mainMul
	-- tension layer
	if state.tenseLevel > 0.02 then
		if not tension.IsPlaying then
			tension.TimePosition = rng:NextNumber(0, 40)
			tension:Play()
		end
		tension.Volume = TENSION[2] * state.tenseLevel * state.duckLevel
	elseif tension.IsPlaying then
		tension:Stop(); tension.Volume = 0
	end
end)

local function apply(snap)
	local want = not (snap and snap.Settings and snap.Settings.Musique == false)
	if want == state.enabled then return end
	state.enabled = want
	if want then
		local d = decks[live]
		state.fade = 0
		if d.SoundId ~= "" then d:Resume(); if not d.IsPlaying then d:Play() end end
	else
		for _, d in decks do d:Pause() end
		tension:Stop()
	end
end

ClientData.Changed:Connect(apply)
task.spawn(function() apply(ClientData.Get()) end)
