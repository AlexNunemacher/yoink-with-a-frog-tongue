--[[
	FrogSounds (ReplicatedStorage.FrogSounds, ModuleScript, client only)
	Gameplay sound effects (the UI's own clicks live in StudMotion).
	  FrogSounds.Play(name, pitch?, volume?)  -- plays a one-shot copy, so sounds can overlap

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
]]
local SoundService = game:GetService("SoundService")

local FrogSounds = {}

local SHUFFLE_LO, SHUFFLE_HI = 0.92, 1.08
local CALLER_JITTER = 0.04
local MIN_PITCH_STEP = 0.025

-- name = { takes = { { id, volume } ... }, pitch = base pitch, eq = high-band gain in dB (optional), duck = seconds (optional) }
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
	Unlock = { pitch = 1.1, duck = 2.5, takes = { { "rbxassetid://90618709727045", 0.29 }, { "rbxassetid://133457364311560", 0.37 } } }, -- gate opens / unlock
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
}

local folder = Instance.new("Folder")
folder.Name = "FrogSfx"
folder.Parent = SoundService

local templates = {} -- name -> { Sound }
local lastTake, lastPitch = {}, {}
local rng = Random.new()

for name, s in FrogSounds.LIST do
	templates[name] = {}
	for i, take in s.takes do
		local snd = Instance.new("Sound")
		snd.Name = name .. i
		snd.SoundId = take[1]
		snd.Volume = take[2]
		snd.PlaybackSpeed = s.pitch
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

function FrogSounds.Play(name: string, pitch: number?, volume: number?)
	local list = templates[name]
	if not list then return end
	local t = pickTake(name, list)
	local s = t:Clone()
	s.PlaybackSpeed = t.PlaybackSpeed * (pitch or 1) * shuffledPitch(name, pitch)
	if volume then s.Volume = t.Volume * volume end
	s.Parent = folder
	s:Play()
	local duck = FrogSounds.LIST[name].duck
	if duck and (volume or 1) >= 0.4 then
		SoundService:SetAttribute("DuckUntil", math.max(SoundService:GetAttribute("DuckUntil") or 0, os.clock() + duck))
	end
	s.Ended:Once(function() s:Destroy() end)
	task.delay(6, function() if s.Parent then s:Destroy() end end)
end

return FrogSounds
