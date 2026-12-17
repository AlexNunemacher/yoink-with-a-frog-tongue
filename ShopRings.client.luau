--[[
	ShopRings (StarterPlayer.StarterPlayerScripts, LocalScript)
	Shops open when you walk into their glowing ring on the ground (like the references), no key to press.
	  Rings are map models tagged "ShopRing" (Map.Shops.<Shop>.Ring) with attributes
	  Menu (ScreenGui name), Center (Vector3, ground level) and Radius (studs).
	  Walk in  -> the menu opens (its Basculer BindableEvent) and the ring brightens.
	  Walk out -> the menu closes if the ring opened it.
	  Close it with X while still inside -> it stays closed until you step out and back in.
	The ring's dashes slowly turn and the glow breathes so you notice it.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")

local inside = {} -- ring -> true while you stand in it
local openedBy = {} -- ring -> the menu Fenetre it opened

local function window(menu: string): GuiObject?
	local gui = pg:FindFirstChild(menu)
	local fen = gui and gui:FindFirstChild("Fenetre")
	return if fen and fen:IsA("GuiObject") then fen else nil
end

local function toggle(menu: string, on: boolean)
	local gui = pg:FindFirstChild(menu)
	local b = gui and gui:FindFirstChild("Basculer")
	if b and b:IsA("BindableEvent") then b:Fire(on) end
end

local function glow(ring: Instance, bright: boolean)
	local g = ring:FindFirstChild("Glow")
	if g and g:IsA("BasePart") then
		TweenService:Create(g, TweenInfo.new(0.25), { Transparency = if bright then 0.3 else 0.6 }):Play()
	end
end

local function enter(ring: Instance)
	inside[ring] = true
	glow(ring, true)
	-- don't pop a shop over the catch cinematic or another open menu window
	local cinema = pg:FindFirstChild("CatchCinema")
	if cinema and cinema.Enabled then return end
	local menu = ring:GetAttribute("Menu")
	if type(menu) ~= "string" then return end
	-- tutorial step 7: Grandpa's ring gives his gift (TutorialService) instead of opening Daily Quests
	local snap = ClientData.Get()
	if menu == "MenuQuests" and snap and (snap.Tutorial or 0) == 6 then return end
	local fen = window(menu)
	if fen and not fen.Visible then
		toggle(menu, true)
		openedBy[ring] = fen
	end
end

local function leave(ring: Instance)
	inside[ring] = nil
	glow(ring, false)
	local fen = openedBy[ring]
	openedBy[ring] = nil
	local menu = ring:GetAttribute("Menu")
	if fen and fen.Visible and type(menu) == "string" then toggle(menu, false) end
end

-- the dashes turn and the glow breathes (client only: the map stays still on the server)
local spin = {} -- ring -> { parts, base CFrames, center }
local function track(ring: Instance)
	local center = ring:GetAttribute("Center")
	if typeof(center) ~= "Vector3" then return end
	local parts = {}
	for _, d in ring:GetChildren() do
		if d:IsA("BasePart") and d.Name == "Dash" then table.insert(parts, { d, d.CFrame }) end
	end
	spin[ring] = { parts = parts, center = center }
end
CollectionService:GetInstanceAddedSignal("ShopRing"):Connect(function(r) task.defer(track, r) end)
CollectionService:GetInstanceRemovedSignal("ShopRing"):Connect(function(r) spin[r] = nil; inside[r] = nil end)
for _, r in CollectionService:GetTagged("ShopRing") do track(r) end

local t0 = os.clock()
-- 2026-12-17 launch audit: only rings near the camera turn (SPIN_NEAR), all moved by one BulkMoveTo
local SPIN_NEAR = 220
local movParts, movCFs = {}, {}
RunService.Heartbeat:Connect(function()
	local t = os.clock() - t0
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	table.clear(movParts); table.clear(movCFs)
	for ring, info in spin do
		if not ring.Parent then spin[ring] = nil; continue end
		-- turn the dashes around the centre
		if (info.center - camPos).Magnitude < SPIN_NEAR then
			local rot = CFrame.new(info.center) * CFrame.Angles(0, t * 0.25, 0) * CFrame.new(-info.center)
			for _, p in info.parts do
				table.insert(movParts, p[1])
				table.insert(movCFs, rot * p[2])
			end
		end
		-- in or out?
		if root then
			local radius = ring:GetAttribute("Radius") or 10
			local flat = Vector3.new(root.Position.X - info.center.X, 0, root.Position.Z - info.center.Z)
			local isIn = flat.Magnitude <= radius and root.Position.Y > info.center.Y - 3 and root.Position.Y < info.center.Y + 12
			if isIn and not inside[ring] then
				enter(ring)
			elseif not isIn and inside[ring] then
				leave(ring)
			end
		end
	end
	if #movParts > 0 then workspace:BulkMoveTo(movParts, movCFs, Enum.BulkMoveMode.FireCFrameChanged) end
end)
