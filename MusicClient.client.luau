--[[
	MusicClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	v162s music revamp (owner's reference video: research how GTA uses music for atmosphere and tension,
	then decide where and when each song plays):
	  - Each area has its own playlist, picked from where you stand. Walking into another area crossfades (3 s).
	  - Breathing room: after a song ends there is a quiet gap before the next one, so the music never becomes
	    wallpaper (open-world games leave space between cues).
	  - Tension: while a tug-of-war catch is on screen (CatchCinema sets SoundService.MusicMood = "Tense")
	    the area song drops to 30% and a driving tension cue fades in over it; it fades out when the tug ends.
	  - Ducking: big sound effects (Perfect, Catch, Unlock, Purchase...) set SoundService.DuckUntil (FrogSounds);
	    the music dips to 45% under them so the reward is heard.

	2026-12-17 sound overhaul (vault: Systems/Sound.md):
	  - Every area has its own music AND its own ambience bed: the hub, the Garden and all 13 islands
	    (areas = MovementConfig.Zones, so the borders match the gates). Both crossfade when you walk in.
	    Between areas (islet routes, mid-air) the last area keeps playing, and an area must hold for 0.6 s
	    before it switches, so a border never flickers.
	  - Stepping onto another island plays a soft whoosh + twinkle (FrogSounds "AreaEnter").
	  - Mixer: music in the Music SoundGroup, beds + weather in Ambience, every PlayerGui sound in UI, other
	    SoundService sounds in SFX. Settings > Music mutes the music; Settings > Sounds (Sons) mutes SFX, UI and
	    Ambience (it did nothing before).
	  - Volumes come from an in-Studio AudioAnalyzer RMS read (music RMS x volume ~0.036, beds ~0.009), so all
	    songs sit at one level and the beds stay well under them. All tracks are free Creator Store audio
	    (APM Music, Pro Sound Effects and Roblox-distributed uploads), each checked to load in Studio.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))

-- music = { { id, volume } ... } (volume = loudness target / measured RMS); amb = { id, volume, speed? }
local AREAS = {
	Hub = { music = {
		{ 101443293051695, 0.28 }, -- Smooth Ambient Jazz Piano & Gentle Trumpet
		{ 112264709514001, 0.265 }, -- Bossa Breeze
		{ 115115619185822, 0.33 }, -- Relaxing Elevator Jazz
	}, amb = { 9112779493, 1.0 } }, -- field birds, cicadas, light breeze
	Garden = { music = {
		{ 1841083941, 0.23 }, -- Fun Times
		{ 9045803411, 0.45 }, -- High Five Happy (c)
	}, amb = { 9112827214, 0.37 } }, -- forest morning: cicadas, crickets, far birds
	Farm = { music = {
		{ 89124471925220, 0.13 }, -- Westward Wagonette
		{ 9043425950, 0.44 }, -- Banjo Boogie (c) (APM, country banjo)
	}, amb = { 9112777821, 1.7 } }, -- farmland evening: crickets, birds, wind in the grass
	Jungle = { music = {
		{ 1841884967, 1.5 }, -- A Fantastic Adventure (b) (APM)
	}, amb = { 9112805227, 0.5 } }, -- jungle birds: squawks, chirps, branches
	Safari = { music = {
		{ 9043826714, 0.41 }, -- African Village 1 (APM, Africa Vol. 2)
	}, amb = { 9113048883, 2.5 } }, -- African day ambience: cicadas, birds, wildlife
	Arctic = { music = {
		{ 1848047667, 2.0 }, -- Nutcracker Suite: Sugar Plum Fairy (APM, celeste)
	}, amb = { 138320690485163, 0.17 } }, -- deep northern wind
	Desert = { music = {
		{ 1840794098, 1.5 }, -- Arabian Souk (C) (APM)
		{ 1842285773, 0.31 }, -- The Cactus Kid (APM, happy mischievous)
	}, amb = { 138320690485163, 0.13, 1.2 } }, -- the same wind, thinner and higher
	Haunted = { music = {
		{ 9043602056, 0.25 }, -- Ghost Ship (APM, Family Gothic Fantasy: spooky but kid-friendly)
	}, amb = { 9112764573, 2.2 } }, -- night crickets
	Reef = { music = {
		{ 1836935447, 0.82 }, -- Ripple Surround (APM)
	}, amb = { 9120572579, 1.1 } }, -- small waves on a shore (Pro Sound Effects; 2026-12-22: the old one was not allowed in this game)
	Dino = { music = {
		{ 1840422726, 1.1 }, -- Prehistoric (A) (APM)
		{ 1842280468, 0.46 }, -- Animal Magic (APM, humorous animal theme)
	}, amb = { 9112810059, 1.5 } }, -- jungle frogs + insect buzz (a warm swamp)
	Circus = { music = {
		{ 1835924107, 0.17 }, -- Happy Circus (APM)
		{ 9046172743, 0.2 }, -- Circus And Clowns (APM)
	} }, -- no bed: the band is the atmosphere
	Volcano = { music = {
		{ 1846800656, 0.23 }, -- Flight Of The Corsairs (APM, driving adventure)
	}, amb = { 9112823552, 0.04 } }, -- lava rumble, kept very low
	Sakura = { music = {
		{ 9042756391, 0.43 }, -- Asian Aroma (APM, flute + light percussion)
	}, amb = { 111062329661761, 3.0 } }, -- bubbling creek
	Cosmic = { music = {
		{ 1837598082, 1.4 }, -- Spaceship to Fantasyland (APM)
		{ 1838926651, 0.11 }, -- Natural Planet (APM)
	}, amb = { 9116386858, 0.12 } }, -- soft force-field hum
	Celestial = { music = {
		{ 1848113516, 0.21 }, -- Choral Hymn To Life (APM, choir)
	}, amb = { 9120750073, 0.7 } }, -- glass wind chimes
}
local TENSION = { 97549415332187, 0.43 } -- HUNTING
local HUB_CENTER = Vector3.new(0, 0, 40) -- 2026-12-15: the start area moved 40 studs north (was the origin)
local HUB_RADIUS = 260 -- the start island + its lake (the Garden is a zone of its own)
local HUB_MAX_Y = 80 -- above this you're on the islet routes / islands, not in the hub
local SETTLE = 0.6 -- an area must hold this long before the sound switches
local CROSSFADE = 3
local GAP_MIN, GAP_MAX = 8, 20
local ISLAND_GAP_MIN, ISLAND_GAP_MAX = 5, 12 -- island songs are short (~60 s), so shorter gaps there
local TENSE_MAIN = 0.3
local DUCK = 0.45
local AMB_DUCK = 0.7 -- the bed dips a little too under big moments
local ENTER_COOLDOWN = 8

local player = Players.LocalPlayer
local rng = Random.new()
local musicGroup = Sfx.Group("Music")
local ambGroup = Sfx.Group("Ambience")
local sfxGroup = Sfx.Group("SFX")
local uiGroup = Sfx.Group("UI")

local function newSound(name, group, looped)
	local s = Instance.new("Sound")
	s.Name = name
	s.Volume = 0
	s.Looped = looped or false
	s.SoundGroup = group
	s.Parent = SoundService
	return s
end

-- two decks for music crossfades, two for ambience, + the tension layer
local decks = { newSound("MusicA", musicGroup), newSound("MusicB", musicGroup) }
local live = 1
local ambDecks = { newSound("AmbienceA", ambGroup, true), newSound("AmbienceB", ambGroup, true) }
local ambLive = 1
local tension = newSound("MusicTension", musicGroup, true)
tension.SoundId = "rbxassetid://" .. TENSION[1]

local state = {
	area = nil, -- area whose sound is on
	pending = nil, pendingSince = 0,
	index = {}, -- last index per area
	trackVol = 0, -- the live track's own volume
	fade = 1, -- 0..1 crossfade level of the live deck
	ambVol = 0, ambFade = 1,
	gapUntil = 0,
	enabled = true,
	sons = true,
	tenseLevel = 0,
	duckLevel = 1,
	lastEnter = -math.huge,
}

local function areaAt(pos: Vector3): string?
	for _, z in MovementConfig.Zones do
		if z.Contains and AREAS[z.Name] and z.Contains(pos) then return z.Name end
	end
	local flat = Vector3.new(pos.X - HUB_CENTER.X, 0, pos.Z - HUB_CENTER.Z)
	if flat.Magnitude < HUB_RADIUS and pos.Y < HUB_MAX_Y then return "Hub" end
	return nil -- between areas: keep what's on
end

local function nextTrack(area)
	local list = AREAS[area].music
	local i = state.index[area] or rng:NextInteger(1, #list)
	if #list > 1 then
		local j
		repeat j = rng:NextInteger(1, #list) until j ~= i
		i = j
	end
	state.index[area] = i
	return list[i]
end

local function fadeOut(s: Sound)
	local v0 = s.Volume
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < CROSSFADE do
			s.Volume = v0 * (1 - (os.clock() - t0) / CROSSFADE)
			task.wait()
		end
		s:Stop(); s.Volume = 0
	end)
end

local function startMusic(area, fresh)
	local old = decks[live]
	live = 3 - live
	local d = decks[live]
	local t = nextTrack(area)
	d.SoundId = "rbxassetid://" .. t[1]
	d.TimePosition = 0
	d.Volume = 0
	if state.enabled then d:Play() end
	state.gapUntil = 0
	state.trackVol = t[2]
	state.fade = fresh and 1 or 0
	fadeOut(old) -- the old deck fades out on its own
end

local function startAmbience(area)
	local a = AREAS[area].amb
	local old = ambDecks[ambLive]
	if a and old.IsPlaying and old.SoundId == "rbxassetid://" .. a[1] and old.PlaybackSpeed == (a[3] or 1) then
		state.ambVol = a[2] -- same bed (Arctic -> Desert wind keeps going)
		return
	end
	ambLive = 3 - ambLive
	local d = ambDecks[ambLive]
	fadeOut(old)
	if not a then state.ambVol = 0; return end
	d.SoundId = "rbxassetid://" .. a[1]
	d.PlaybackSpeed = a[3] or 1
	d.Volume = 0
	d.TimePosition = rng:NextNumber(0, 20) -- never the same start twice
	d:Play()
	state.ambVol = a[2]
	state.ambFade = 0
end

local function enterArea(area)
	local first = state.area == nil
	state.area = area
	startMusic(area, first)
	startAmbience(area)
	local now = os.clock()
	if not first and area ~= "Hub" and area ~= "Garden" and now - state.lastEnter > ENTER_COOLDOWN then
		state.lastEnter = now
		Sfx.Play("AreaEnter")
	end
end

for _, d in decks do
	d.Ended:Connect(function()
		if d ~= decks[live] then return end
		-- a quiet gap, then the next song of the same area
		local island = state.area ~= "Hub" and state.area ~= "Garden"
		state.gapUntil = os.clock() + if island then rng:NextNumber(ISLAND_GAP_MIN, ISLAND_GAP_MAX) else rng:NextNumber(GAP_MIN, GAP_MAX)
	end)
end

RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local now = os.clock()
	local here = root and areaAt(root.Position) or nil
	if state.area == nil then
		enterArea(here or "Hub")
	elseif here and here ~= state.area then
		if state.pending ~= here then
			state.pending, state.pendingSince = here, now
		elseif now - state.pendingSince >= SETTLE then
			state.pending = nil
			enterArea(here)
		end
	else
		state.pending = nil
		if state.gapUntil > 0 and now >= state.gapUntil then
			state.gapUntil = 0
			startMusic(state.area, true)
		end
	end
	-- smooth levels
	state.fade = math.min(1, state.fade + dt / CROSSFADE)
	state.ambFade = math.min(1, state.ambFade + dt / CROSSFADE)
	local tenseTarget = SoundService:GetAttribute("MusicMood") == "Tense" and 1 or 0
	state.tenseLevel += (tenseTarget - state.tenseLevel) * math.min(1, dt * (tenseTarget > state.tenseLevel and 2.5 or 1.2))
	local duckTarget = (SoundService:GetAttribute("DuckUntil") or 0) > now and DUCK or 1
	state.duckLevel += (duckTarget - state.duckLevel) * math.min(1, dt * (duckTarget < state.duckLevel and 10 or 2))
	-- ambience (follows Settings > Sounds through its group)
	local duck01 = (1 - state.duckLevel) / (1 - DUCK) -- 0 = no duck, 1 = full duck
	ambDecks[ambLive].Volume = state.ambVol * state.ambFade * (1 - duck01 * (1 - AMB_DUCK))
	if not state.enabled then return end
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

---------------------------------------------------------------- mixer: put every sound on a bus
-- UI: everything under PlayerGui (StudMotion "Sons" folders, PopupsClient pops). Ambience: weather loops.
-- SFX: any other loose sound in SoundService. Sounds that already have a group keep it.
local function route(d: Instance, group: SoundGroup)
	if d:IsA("Sound") and d.SoundGroup == nil then d.SoundGroup = group end
end
local pg = player:WaitForChild("PlayerGui")
for _, d in pg:GetDescendants() do route(d, uiGroup) end
pg.DescendantAdded:Connect(function(d) route(d, uiGroup) end)
local function routeService(d: Instance)
	if not d:IsA("Sound") then return end
	route(d, if d.Name:sub(1, 7) == "Weather" then ambGroup else sfxGroup)
end
for _, d in SoundService:GetDescendants() do routeService(d) end
SoundService.DescendantAdded:Connect(routeService)

---------------------------------------------------------------- settings: Music + Sounds toggles
local function apply(snap)
	local settings = snap and snap.Settings
	local sons = not (settings and settings.Sons == false)
	if sons ~= state.sons then
		state.sons = sons
		local v = if sons then 1 else 0
		sfxGroup.Volume, uiGroup.Volume, ambGroup.Volume = v, v, v
	end
	local want = not (settings and settings.Musique == false)
	if want == state.enabled then return end
	state.enabled = want
	if want then
		local d = decks[live]
		state.fade = 0
		if d.SoundId ~= "" then d:Resume(); if not d.IsPlaying then d:Play() end end
	else
		for _, d in decks do d:Pause(); d.Volume = 0 end
		tension:Stop()
	end
end

ClientData.Changed:Connect(apply)
task.spawn(function() apply(ClientData.Get()) end)
