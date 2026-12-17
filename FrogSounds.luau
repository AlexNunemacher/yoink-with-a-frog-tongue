--[[
	FrogSounds (ReplicatedStorage.FrogSounds, ModuleScript, client only)
	Gameplay sound effects (the UI's own clicks live in StudMotion).
	  FrogSounds.Play(name, pitch?, volume?)  -- plays a one-shot copy, so sounds can overlap
	  FrogSounds.Group(name)                  -- the SoundGroup bus "Music" / "Ambience" / "SFX" / "UI"

	v162s sound revamp (owner's 3 reference videos):
	  - Audit: every sound was played through an AudioAnalyzer in Studio (peak, average RMS, spectrum).
	    Volumes below are set so each sound lands on a loudness TARGET (average RMS x volume), not by ear:
	    core loop ~0.022-0.032, rewards ~0.034-0.036, fail 0.02. Before, Catch was 6x louder than Perfect,
	    Thwip peaked at 0.98 and the Slurp (the main reward) was one of the quietest.
	  - Harsh sounds (most energy above 5 kHz: Perfect) get an EqualizerSoundEffect that cuts the highs.
	  - Pitch shuffle: every play gets a random pitch between 0.92 and 1.08 (a caller's own pitch, like the
	    combo slurp that climbs, gets a smaller +-4% so the climb still reads), never the same pitch twice
	    in a row, and sounds with several takes never play the same take twice in a row.
	  - Big moments (Perfect, Catch, Unlock) duck the music for a moment (SoundService attribute DuckUntil,
	    read by MusicClient).
	All ids are free Creator Store audio. Swap them here.

	2026-12-17 sound overhaul (vault: Systems/Sound.md):
	  - Mixer: four SoundGroups in SoundService (Music, Ambience, SFX, UI), made by FrogSounds.Group(name).
	    Every FrogSounds sound plays in SFX; MusicClient puts music, area ambience, weather and UI sounds in
	    theirs and mutes SFX + UI + Ambience when Settings > Sounds is off.
	  - Layered stingers: an entry can list `layers` = { { name, delay, pitch?, volume? } } that play with it.
	    Purchase (pop + ka-ching + sparkle + chime), IslandUnlock (Unlock + low boom + jingle + sparkle tail),
	    AreaEnter (soft whoosh + twinkle). Unlock now rings out on a small sparkle.
	  - Every play also gets a small random volume (0.9-1.05), and one name never stacks more than 6 copies.
	  - Every new id was checked in Studio (PreloadAsync Success, TimeLength > 0) and its volume set from an
	    AudioAnalyzer RMS read against the old sounds (rewards ~0.03 RMS x volume).
]]
local SoundService = game:GetService("SoundService")

local FrogSounds = {}

local SHUFFLE_LO, SHUFFLE_HI = 0.92, 1.08
local CALLER_JITTER = 0.04
local MIN_PITCH_STEP = 0.025
local VOL_LO, VOL_HI = 0.9, 1.05
local MAX_VOICES = 6

-- name = { takes = { { id, volume } ... }, pitch = base pitch, eq = high-band gain in dB (optional), duck = seconds (optional),
--          layers = { { name, delay, pitch?, volume? } ... } (optional, other names played with it) }
FrogSounds.LIST = {
	Thwip = { pitch = 1.6, takes = { { "rbxassetid://123796710194563", 0.18 }, { "rbxassetid://9126283272", 0.7 } } }, -- tongue shoots out
	Slurp = { pitch = 1.15, takes = { { "rbxassetid://9114688047", 1.28 }, { "rbxassetid://9114688489", 0.8 }, { "rbxassetid://9114688425", 0.46 } } }, -- bug yoinked
	Pop = { pitch = 1, takes = { { "rbxassetid://109359226723492", 0.49 }, { "rbxassetid://140323850218372", 1.05 }, { "rbxassetid://6586979979", 1.45 } } }, -- tug tap / small pops
	Perfect = { pitch = 1.2, eq = -5, duck = 1.4, takes = { { "rbxassetid://1319346243", 1.6 } } }, -- PERFECT! yoink
	Catch = { pitch = 1, duck = 2.2, takes = { { "rbxassetid://1840076509", 0.21 } } }, -- critter caught (short sting)
	Fail = { pitch = 0.8, takes = { { "rbxasset://sounds/clickfast.wav", 0.22 } } }, -- it got away / too far
	Grab = { pitch = 0.7, takes = { { "rbxassetid://72264591133889", 0.62 }, { "rbxassetid://109359226723492", 0.53 } } }, -- tongue sticks to a swing knob
	Swoosh = { pitch = 1, takes = { { "rbxassetid://9126283592", 1.1 }, { "rbxassetid://9126283272", 0.6 }, { "rbxassetid://123796710194563", 0.15 } } }, -- swing release
	Boing = { pitch = 1, takes = { { "rbxassetid://2772396665", 0.27 } } }, -- super hop / trampoline
	Unlock = { pitch = 1.1, duck = 2.5, takes = { { "rbxassetid://90618709727045", 0.29 }, { "rbxassetid://133457364311560", 0.37 } },
		layers = { { "Sparkle", 0.14, 1.25, 0.45 } } }, -- gate opens / unlock / small wins (2026-12-17: rings out on a sparkle)
	-- v164 island unlock show (LockedIslands), Pro Sound Effects audio from the Creator Store
	ChainRattle = { pitch = 1, takes = { { "rbxassetid://9113763639", 0.35 }, { "rbxassetid://9113763589", 0.35 } } }, -- the padlock shakes its chains
	LockClank = { pitch = 1, takes = { { "rbxassetid://9114842503", 0.3 } } }, -- the shackle pops open
	ChainDrop = { pitch = 0.95, takes = { { "rbxassetid://9113760351", 0.4 }, { "rbxassetid://9113760343", 0.4 } } }, -- chains slide off and fall
	-- 2026-12-16 egg show (HatchShow, TitanToadScene), Pro Sound Effects + APM audio from the Creator Store. Volumes
	-- set from PlaybackLoudness against Catch / Unlock / Pop, not by ear
	Boom = { pitch = 1, takes = { { "rbxassetid://9125484367", 0.4 }, { "rbxassetid://9125484743", 0.3 } } }, -- deep hit: burst, heartbeats (pitched up)
	Shatter = { pitch = 1, takes = { { "rbxassetid://9114031754", 0.6 } } }, -- the shell breaks, crystals, lightning
	Rumble = { pitch = 1, takes = { { "rbxassetid://9113220677", 0.4 } } }, -- the ground shakes while it charges
	Riser = { pitch = 1, takes = { { "rbxassetid://1837834257", 1 } } }, -- the climb right before the burst
	Fanfare = { pitch = 1, duck = 4, takes = { { "rbxassetid://115889148511042", 0.16 } } }, -- level 5+ reveal
	ToadRoar = { pitch = 0.72, takes = { { "rbxassetid://9113980319", 0.8 } } }, -- the titan toad
	EggCrack = { pitch = 1.1, takes = { { "rbxassetid://9113734496", 0.5 } } }, -- it shakes the egg
	-- 2026-12-17 overhaul: reward layers (free Creator Store audio, loaded + measured in Studio)
	Sparkle = { pitch = 1.1, takes = { { "rbxassetid://4612374495", 0.9 }, { "rbxassetid://3199238931", 0.7 } } }, -- bright gem bling
	SparkleTail = { pitch = 1, takes = { { "rbxassetid://135385970610304", 0.42 } } }, -- a longer twinkle that rings out
	KaChing = { pitch = 1.05, takes = { { "rbxassetid://91609406292294", 0.5 }, { "rbxassetid://99023919906775", 0.42 } } }, -- cash register / coins
	Chime = { pitch = 1, eq = -5, takes = { { "rbxassetid://1319346243", 1.25 } } }, -- the old purchase chime (StudMotion Achat)
	Jingle = { pitch = 1, takes = { { "rbxassetid://1839881844", 0.15 } } }, -- APM "Spinning Around (b)": a 2 s lively link
	-- layered stingers (no takes of their own): play these names from game code
	Purchase = { duck = 2.4, layers = { { "Pop", 0, 1.35, 0.55 }, { "KaChing", 0.03 }, { "Sparkle", 0.13, 1.1 }, { "Chime", 0.22, 1.05, 0.8 } } }, -- any coin / Robux buy
	IslandUnlock = { duck = 4.5, layers = { { "Unlock", 0 }, { "Boom", 0, 0.7, 0.45 }, { "Jingle", 0.18 }, { "SparkleTail", 0.45 } } }, -- new island / big unlock
	AreaEnter = { layers = { { "Swoosh", 0, 0.75, 0.35 }, { "SparkleTail", 0.1, 1.15, 0.45 } } }, -- walking onto another island
}

-- the mixer: one SoundGroup per bus, shared by every client script (made once, found after)
local GROUP_VOLUME = { Music = 1, Ambience = 1, SFX = 1, UI = 1 }
function FrogSounds.Group(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name)
	if g and g:IsA("SoundGroup") then return g end
	g = Instance.new("SoundGroup")
	g.Name = name
	g.Volume = GROUP_VOLUME[name] or 1
	g.Parent = SoundService
	return g
end
local sfxGroup = FrogSounds.Group("SFX")

local folder = Instance.new("Folder")
folder.Name = "FrogSfx"
folder.Parent = SoundService

local templates = {} -- name -> { Sound }
local lastTake, lastPitch = {}, {}
local rng = Random.new()

for name, s in FrogSounds.LIST do
	templates[name] = {}
	for i, take in s.takes or {} do
		local snd = Instance.new("Sound")
		snd.Name = name .. i
		snd.SoundId = take[1]
		snd.Volume = take[2]
		snd.PlaybackSpeed = s.pitch or 1
		snd.SoundGroup = sfxGroup
		if s.eq then
			local eq = Instance.new("EqualizerSoundEffect")
			eq.LowGain = 0; eq.MidGain = 0; eq.HighGain = s.eq
			eq.Parent = snd
		end
		snd.Parent = folder
		table.insert(templates[name], snd)
	end
end

local function pickTake(name, list)
	if #list == 1 then return list[1] end
	local i
	repeat i = rng:NextInteger(1, #list) until i ~= lastTake[name]
	lastTake[name] = i
	return list[i]
end

local function shuffledPitch(name, callerPitch)
	local lo, hi = SHUFFLE_LO, SHUFFLE_HI
	if callerPitch then lo, hi = 1 - CALLER_JITTER, 1 + CALLER_JITTER end
	local p
	for _ = 1, 8 do
		p = rng:NextNumber(lo, hi)
		if not lastPitch[name] or math.abs(p - lastPitch[name]) >= MIN_PITCH_STEP then break end
	end
	lastPitch[name] = p
	return p
end

local voices = {} -- name -> copies playing now
local function playOne(name: string, pitch: number?, volume: number?)
	local list = templates[name]
	if not list or #list == 0 then return end
	if (voices[name] or 0) >= MAX_VOICES then return end
	local t = pickTake(name, list)
	local s = t:Clone()
	s.PlaybackSpeed = t.PlaybackSpeed * (pitch or 1) * shuffledPitch(name, pitch)
	s.Volume = t.Volume * (volume or 1) * rng:NextNumber(VOL_LO, VOL_HI)
	s.Parent = folder
	s:Play()
	voices[name] = (voices[name] or 0) + 1
	local gone = false
	local function done()
		if gone then return end
		gone = true
		voices[name] = math.max(0, (voices[name] or 1) - 1)
		s:Destroy()
	end
	s.Ended:Once(done)
	task.delay(8, done)
end

function FrogSounds.Play(name: string, pitch: number?, volume: number?)
	local entry = FrogSounds.LIST[name]
	if not entry then return end
	playOne(name, pitch, volume)
	-- layers play with it: { name, delay, pitch?, volume? }, scaled by the caller's pitch / volume
	for _, l in entry.layers or {} do
		local lp = (l[3] or 1) * (pitch or 1)
		local lv = (l[4] or 1) * (volume or 1)
		if (l[2] or 0) <= 0 then
			playOne(l[1], lp, lv)
		else
			task.delay(l[2], playOne, l[1], lp, lv)
		end
	end
	local duck = entry.duck
	if duck and (volume or 1) >= 0.4 then
		SoundService:SetAttribute("DuckUntil", math.max(SoundService:GetAttribute("DuckUntil") or 0, os.clock() + duck))
	end
end

return FrogSounds
