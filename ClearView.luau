--[[
	ClearView (ReplicatedStorage.ClearView, ModuleScript, client only)
	v163k (owner: "make other objects in the way of animations transparent and return them to normal after the
	animation"): while a camera animation plays, anything between the camera and what it films (trees, fences,
	signs, rails) turns see-through on YOUR screen only (LocalTransparencyModifier), and goes back to exactly how
	it was when the animation stops.
	API:
	  ClearView.Start(key, getTargets, getIgnore?) : getTargets() -> { Vector3 } the points the camera must see
	                                                  getIgnore() -> { Instance } never faded (optional)
	  ClearView.Stop(key)                           : puts back everything this key faded
	Used by CatchCinema (tug camera) and TrainingUI (Lollipop Gym camera). The egg hatch has its own fader.
	2026-12-15: fades go through LocalHide (reason "ClearView:<key>"), so a part another system also hides gets back
	its real original value whichever system lets go last.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))

local ClearView = {}

local FADE = 0.8 -- how see-through a blocker gets
local EVERY = 0.1 -- seconds between checks
local MAX_SIZE = 160 -- bigger parts (ground, water, cliffs) are never faded: that would open holes in the world
local HITS_PER_RAY = 6

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local active = {} -- [key] = { targets = fn, ignore = fn? }
local loop: RBXScriptConnection? = nil
local lastCheck = 0

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = false

local function fade(p: BasePart, key)
	local reason = "ClearView:" .. key
	if LocalHide.Has(p, reason) then return end
	-- hidden by code outside LocalHide (the gym's portal): leave it alone, or our restore would show it again
	if p.LocalTransparencyModifier >= 0.5 and not LocalHide.Has(p) then return end
	LocalHide.Fade(p, reason, FADE)
end

local function check()
	local from = camera.CFrame.Position
	for key, a in active do
		local ok, targets = pcall(a.targets)
		if not ok or type(targets) ~= "table" then continue end
		local base = {}
		for _, pl in Players:GetPlayers() do if pl.Character then table.insert(base, pl.Character) end end
		local yo = workspace:FindFirstChild("Yoinkables")
		if yo then table.insert(base, yo) end
		if a.ignore then
			local ok2, extra = pcall(a.ignore)
			if ok2 and type(extra) == "table" then for _, i in extra do table.insert(base, i) end end
		end
		for _, to in targets do
			if typeof(to) ~= "Vector3" then continue end
			local ignore = table.clone(base)
			for _ = 1, HITS_PER_RAY do
				rp.FilterDescendantsInstances = ignore
				local r = workspace:Raycast(from, to - from, rp)
				if not r then break end
				local p = r.Instance
				if p:IsA("BasePart") and p ~= workspace.Terrain and p.Transparency < 0.95 and p.Size.Magnitude <= MAX_SIZE then
					fade(p, key)
				end
				table.insert(ignore, p)
			end
		end
	end
end

local function ensureLoop()
	if loop then return end
	loop = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastCheck < EVERY then return end
		lastCheck = now
		check()
	end)
end

function ClearView.Start(key: string, getTargets: () -> { Vector3 }, getIgnore: (() -> { Instance })?)
	active[key] = { targets = getTargets, ignore = getIgnore }
	ensureLoop()
	check()
end

function ClearView.Stop(key: string)
	active[key] = nil
	LocalHide.Release("ClearView:" .. key)
	if next(active) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

-- respawning or leaving mid-animation: put everything back
player.CharacterRemoving:Connect(function()
	for key in active do ClearView.Stop(key) end
end)

return ClearView
