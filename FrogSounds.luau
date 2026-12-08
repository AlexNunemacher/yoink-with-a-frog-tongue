--[[
	FrogSounds (ReplicatedStorage.FrogSounds, ModuleScript, client only)
	Gameplay sound effects (the UI's own clicks live in StudMotion).
	  FrogSounds.Play(name, pitch?, volume?)  -- plays a one-shot copy, so sounds can overlap
	All ids are free Creator Store audio. Swap them here.
]]
local SoundService = game:GetService("SoundService")

local FrogSounds = {}

-- name = { id, volume, base pitch }
FrogSounds.LIST = {
	Thwip = { "rbxassetid://123796710194563", 0.35, 1.6 }, -- tongue shoots out (whoosh, pitched up)
	Slurp = { "rbxassetid://9114688047", 0.55, 1.15 }, -- bug yoinked
	Pop = { "rbxassetid://109359226723492", 0.45, 1 }, -- tug tap / small pops
	Perfect = { "rbxassetid://1319346243", 0.5, 1.2 }, -- PERFECT! yoink
	Catch = { "rbxassetid://1840076509", 0.45, 1 }, -- critter caught (short sting)
	Fail = { "rbxasset://sounds/clickfast.wav", 0.5, 0.8 }, -- it got away / too far
	Grab = { "rbxassetid://109359226723492", 0.55, 0.7 }, -- tongue sticks to a swing knob
	Swoosh = { "rbxassetid://123796710194563", 0.5, 1 }, -- swing release
	Boing = { "rbxassetid://2772396665", 0.45, 1 }, -- super hop / trampoline
	Unlock = { "rbxassetid://1840076509", 0.6, 1.1 }, -- gate opens
}

local folder = Instance.new("Folder")
folder.Name = "FrogSfx"
folder.Parent = SoundService
local templates = {}
for name, s in FrogSounds.LIST do
	local snd = Instance.new("Sound")
	snd.Name = name
	snd.SoundId = s[1]
	snd.Volume = s[2]
	snd.PlaybackSpeed = s[3]
	snd.Parent = folder
	templates[name] = snd
end

function FrogSounds.Play(name: string, pitch: number?, volume: number?)
	local t = templates[name]
	if not t then return end
	local s = t:Clone()
	s.PlaybackSpeed = t.PlaybackSpeed * (pitch or 1)
	if volume then s.Volume = t.Volume * volume end
	s.Parent = folder
	s:Play()
	s.Ended:Once(function() s:Destroy() end)
	task.delay(6, function() if s.Parent then s:Destroy() end end)
end

return FrogSounds
