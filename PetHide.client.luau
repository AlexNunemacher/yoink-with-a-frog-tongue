--[[
	PetHide (StarterPlayer.StarterPlayerScripts, LocalScript)
	2026-12-22 (owner: "have hide pets of yourself and others as a settings option"). Two settings toggles:
	  Settings > Hide My Pets     (CacherMesAnimaux)    : the critter in your hand (Character.HeldCritter) and the
	                                                      critters swimming in your pond (Pond_N.PondCritters)
	  Settings > Hide Others' Pets (CacherAutresAnimaux) : the same for every other player
	Pets = the pond critters (the pond signs say "PET SLOTS") + the one you hold. Wild critters are never touched.
	Only on YOUR screen, through LocalHide (reasons "PetHide:Mine" / "PetHide:Others"), so it never clashes with the
	hatch / ClearView / declutter hides. A critter added later (new catch, someone claims a pond, a new held critter)
	is hidden the moment it arrives (HideTree watches the folder; the sweep below picks up new roots), and its name tag
	(PlayerGui.CritterTags) is switched off with it. Collisions are not changed (pets have none that matter).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local REASON = { mine = "PetHide:Mine", others = "PetHide:Others" }
local want = { mine = false, others = false }
local current = { mine = {}, others = {} } -- [root] = true, what each reason hides right now

local function ponds(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("PlayerPonds")
end

-- every pet root (folder or model) and whose it is
local function roots(): { mine: { Instance }, others: { Instance } }
	local r = { mine = {}, others = {} }
	local pp = ponds()
	if pp then
		for _, pond in pp:GetChildren() do
			local owner = pond:GetAttribute("Owner")
			local folder = pond:FindFirstChild("PondCritters")
			if folder and type(owner) == "string" and owner ~= "" then
				table.insert(if owner == myId then r.mine else r.others, folder)
			end
		end
	end
	for _, pl in Players:GetPlayers() do
		local held = pl.Character and pl.Character:FindFirstChild("HeldCritter")
		if held then table.insert(if pl == player then r.mine else r.others, held) end
	end
	return r
end

local function sameSet(a: { [Instance]: boolean }, list: { Instance }): boolean
	local n = 0
	for _ in a do n += 1 end
	if n ~= #list then return false end
	for _, x in list do
		if not a[x] then return false end
	end
	return true
end

-- the name tags of hidden pets (BillboardGuis in PlayerGui.CritterTags, Adornee = a part of the critter)
local function hideTags()
	local holder = pg:FindFirstChild("CritterTags")
	if not holder then return end
	for _, bb in holder:GetChildren() do
		if not bb:IsA("BillboardGui") then continue end
		local a = bb.Adornee
		if not a then continue end
		for key, set in current do
			if not want[key] or LocalHide.Has(bb, REASON[key]) then continue end
			for root in set do
				if a:IsDescendantOf(root) then
					LocalHide.Disable(bb, REASON[key])
					break
				end
			end
		end
	end
end

local function apply()
	local r = roots()
	for key, reason in REASON do
		local list = if want[key] then r[key] else {}
		if not sameSet(current[key], list) then
			-- release + re-hide in the same frame: nothing flickers, gone roots are dropped
			LocalHide.Release(reason)
			current[key] = {}
			for _, root in list do
				LocalHide.HideTree(root, reason)
				current[key][root] = true
			end
		end
	end
	hideTags()
end

-- Roblox's camera (TransparencyController) writes LocalTransparencyModifier on every part of YOUR character, the
-- held critter included, while the camera zooms (right after a respawn too), which showed it again. Held critters
-- are re-hidden on each sweep (a few dozen parts, only while the toggle is on).
local function keepHeldHidden()
	for key, set in current do
		for root in set do
			if root:IsA("Model") and root.Parent then
				for _, d in root:GetDescendants() do
					if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 then LocalHide.Fade(d, REASON[key], 1) end
				end
			end
		end
	end
end

local function readSettings(snap)
	local s = snap and snap.Settings
	if not s then return end
	local m, o = s.CacherMesAnimaux == true, s.CacherAutresAnimaux == true
	if m ~= want.mine or o ~= want.others then
		want.mine, want.others = m, o
		apply()
	end
end

-- instant when a held critter appears (it is parented whole, so HideTree sees every part)
local function watchCharacter(char: Model)
	char.ChildAdded:Connect(function(c)
		if c.Name == "HeldCritter" then apply() end
	end)
end
local function watchPlayer(pl: Player)
	if pl.Character then watchCharacter(pl.Character) end
	pl.CharacterAdded:Connect(watchCharacter)
end
for _, pl in Players:GetPlayers() do watchPlayer(pl) end
Players.PlayerAdded:Connect(watchPlayer)

ClientData.Changed:Connect(readSettings)
task.spawn(function() readSettings(ClientData.Get()) end)

-- pond owners change, PondCritters folders get made, tags get built near you: a light sweep catches it all
task.spawn(function()
	local n = 0
	while true do
		task.wait(0.25)
		n += 1
		-- ClientData.SetSetting writes the new value into the snapshot at once (Changed only fires when the server
		-- confirms), so reading it here makes the toggle feel instant
		readSettings(ClientData.Get())
		keepHeldHidden()
		if n % 2 == 0 and (want.mine or want.others or next(current.mine) or next(current.others)) then
			local ok, err = pcall(apply)
			if not ok then warn("[PetHide] " .. tostring(err)) end
		end
	end
end)
