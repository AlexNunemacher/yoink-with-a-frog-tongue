--[[
	MusicClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Background smooth jazz: plays a small playlist in a loop, quietly. Follows the Music toggle in
	Settings (data key Settings.Musique). Tracks are free Creator Store audio.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))

local PLAYLIST = {
	{ Id = 101443293051695, Name = "Smooth Ambient Jazz Piano & Gentle Trumpet" },
	{ Id = 112264709514001, Name = "Bossa Breeze" },
	{ Id = 115115619185822, Name = "Relaxing Elevator Jazz" },
}
local VOLUME = 0.28

local sound = Instance.new("Sound")
sound.Name = "Music"
sound.Volume = VOLUME
sound.Parent = SoundService

local index = math.random(#PLAYLIST)
local enabled = true

local function playNext()
	index = index % #PLAYLIST + 1
	sound.SoundId = "rbxassetid://" .. PLAYLIST[index].Id
	sound.TimePosition = 0
	if enabled then sound:Play() end
end
sound.Ended:Connect(playNext)

local function apply(snap)
	local want = not (snap and snap.Settings and snap.Settings.Musique == false)
	if want == enabled then return end
	enabled = want
	if enabled then
		sound.Volume = 0
		sound:Resume()
		if not sound.IsPlaying then sound:Play() end
		TweenService:Create(sound, TweenInfo.new(1.5), { Volume = VOLUME }):Play()
	else
		sound:Pause()
	end
end

ClientData.Changed:Connect(apply)
task.spawn(function()
	apply(ClientData.Get())
	playNext()
end)
