--[[
	PortalClient (StarterPlayerScripts, LocalScript)
	Session 30: portals work. Walk up to the 🌀 Travel portal by spawn, or the portal on any island, and a
	"Where to?" window pops up: every area with its lock (green = go, grey = how much 👅 it needs).
	Tap an open one to teleport there (GateService checks the tongue and that you're at a portal).
	2026-12-20: an island you have the tongue for but never reached yourself is grey too, with "Grapple there first"
	(the Farm: "Walk there first"); tapping it shows the server's message ("Grapple to the Jungle first!").
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Travel = remotes:WaitForChild("Travel", 30)

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local INK = Color3.fromRGB(25, 15, 35)
local GREEN = Color3.fromRGB(90, 210, 70)
local GREY = Color3.fromRGB(78, 78, 90) -- 2026-12-15: darker so the greyed name / icon still read on it
local NAME_LOCKED = Color3.fromRGB(165, 165, 172)
local ICON_LOCKED = Color3.fromRGB(105, 105, 112)

local function stroke(p, c, t, border)
	local s = Instance.new("UIStroke"); s.Color = c; s.Thickness = t
	if border then s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end
	s.Parent = p
end
local function corner(p, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r); c.Parent = p end
local function text(parent, t, size, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.Text = t
	l.TextSize = size
	l.TextColor3 = Color3.new(1, 1, 1)
	l.RichText = true
	stroke(l, INK, math.max(2, size / 12))
	for k, v in props or {} do l[k] = v end
	l.Parent = parent
	return l
end

local gui = Instance.new("ScreenGui")
gui.Name = "PortalPicker"
gui.ResetOnSpawn = false
gui.DisplayOrder = 40
gui.Enabled = false
gui.Parent = pg
local scale = Instance.new("UIScale"); scale.Parent = gui

local n = #MovementConfig.Travel
local FULL_H = math.min(86 + n * 66, 620) -- v158: 15 places -> the list scrolls
local win = Instance.new("Frame")
win.AnchorPoint = Vector2.new(0.5, 0.5)
win.Position = UDim2.fromScale(0.5, 0.5)
win.Size = UDim2.fromOffset(440, FULL_H)
win.BackgroundColor3 = Color3.fromRGB(34, 30, 52)
corner(win, 18)
stroke(win, INK, 4, true)
win.Parent = gui
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	-- 2026-12-15: also fit the (up to 620 px) list window inside short phone screens (was cut off at 375 px tall)
	local s = math.clamp(math.min(v.X / 1280, v.Y / 720, (v.Y - 80) / 620), 0.45, 1.2)
	-- 2026-12-16 (stretched res / mobile audit): on a phone that made the rows 27 px tall. On touch the rows stay
	-- >= 44 px (0.78 x 58) and the window gets shorter instead (its list scrolls); it always fits the safe screen.
	if Responsive.IsTouch() then s = math.max(s, 0.78) end
	local safe = Responsive.SafeArea()
	s = math.max(0.3, math.min(s, (safe.Width - 16) / 440))
	scale.Scale = s
	win.Size = UDim2.fromOffset(440, math.clamp(math.floor((safe.Height - 16) / s), 86 + 66, FULL_H))
end
rescale()
Responsive.Changed(rescale)
local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 62)
head.BackgroundColor3 = Color3.fromRGB(150, 90, 255)
corner(head, 18)
head.Parent = win
-- session 35: real icons, no emojis (header: the Magical Teleport icon, tilted and overflowing the corner)
local function icon(parent: Instance, id: number?, size: number, pos: UDim2, rot: number?)
	local im = Instance.new("ImageLabel")
	im.Name = "Icone"
	im.BackgroundTransparency = 1
	im.Image = if id then "rbxassetid://" .. id else ""
	im.ScaleType = Enum.ScaleType.Fit
	im.AnchorPoint = Vector2.new(0, 0.5)
	im.Size = UDim2.fromOffset(size, size)
	im.Position = pos
	im.Rotation = rot or 0
	im.ZIndex = 3
	im.Parent = parent
	return im
end
icon(head, MovementConfig.TRAVEL_ICON, 74, UDim2.new(0, -14, 0.5, -8), -10)
text(head, "Where to?", 34, { Size = UDim2.new(1, -150, 1, 0), Position = UDim2.fromOffset(70, 0), TextXAlignment = Enum.TextXAlignment.Left })
local x = Instance.new("TextButton")
x.AnchorPoint = Vector2.new(1, 0.5)
x.Position = UDim2.new(1, -10, 0.5, 0)
x.Size = UDim2.fromOffset(46, 46)
x.BackgroundColor3 = Color3.fromRGB(235, 70, 90)
x.FontFace = FONT
x.Text = "X"
x.TextSize = 28
x.TextColor3 = Color3.new(1, 1, 1)
corner(x, 10)
stroke(x, INK, 3, true)
x.Parent = head

local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromOffset(0, 66)
list.Size = UDim2.new(1, 0, 1, -72)
list.CanvasSize = UDim2.fromOffset(0, n * 66 + 8)
list.ScrollBarThickness = 8
list.ScrollBarImageColor3 = Color3.fromRGB(200, 170, 255)
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = win
local rows = {}
for i, dest in MovementConfig.Travel do
	local b = Instance.new("TextButton")
	b.Name = dest.Key
	b.AutoButtonColor = false
	b.Text = ""
	b.Position = UDim2.fromOffset(16, 6 + (i - 1) * 66)
	b.Size = UDim2.new(1, -36, 0, 58)
	b.BackgroundColor3 = GREEN
	corner(b, 14)
	stroke(b, INK, 3, true)
	local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)); g.Rotation = 90; g.Parent = b
	b.Parent = list
	local ic = icon(b, dest.Icon, 48, UDim2.new(0, 8, 0.5, 0), -8)
	local name = text(b, dest.Name, 30, { Size = UDim2.new(0.6, -50, 1, 0), Position = UDim2.fromOffset(64, 0), TextXAlignment = Enum.TextXAlignment.Left })
	local state = text(b, "", 24, { Size = UDim2.new(0.4, -16, 1, 0), Position = UDim2.new(0.6, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	rows[dest.Key] = { button = b, state = state, dest = dest, name = name, icon = ic }
end

local function paint()
	local snap = ClientData.Get()
	local tongue = snap and snap.Tongue or 0
	for _, r in rows do
		local enough = tongue >= r.dest.Need
		-- 2026-12-20 (owner): an island you have not reached yourself yet is locked too ("Grapple there first");
		-- the server sets snap.Reached (GateService) and refuses the trip with a message
		local open = enough and MovementConfig.TravelReached(snap, r.dest)
		local hint = enough and not open
		r.button.BackgroundColor3 = if open then GREEN else GREY
		r.state.Text = if open then "GO!"
			elseif hint then (if r.dest.How == "Walk" then "Walk there first" else "Grapple there first")
			else ("🔒 %s 👅"):format(Econ.Short(r.dest.Need))
		r.state.TextSize = if hint then 18 else 24 -- the hint is longer than "GO!" / the tongue need
		r.state.Size = if hint then UDim2.new(0.55, -16, 1, 0) else UDim2.new(0.4, -16, 1, 0)
		r.state.Position = if hint then UDim2.new(0.45, 0, 0, 0) else UDim2.new(0.6, 0, 0, 0)
		-- 2026-12-15 (owner): locked places are greyed out - grey name, dimmed icon; open ones in full colour
		r.name.TextColor3 = if open then Color3.new(1, 1, 1) else NAME_LOCKED
		r.state.TextColor3 = if open then Color3.new(1, 1, 1) else Color3.fromRGB(255, 220, 230)
		r.icon.ImageColor3 = if open then Color3.new(1, 1, 1) else ICON_LOCKED
		r.icon.ImageTransparency = if open then 0 else 0.25
	end
end

ClientData.Changed:Connect(function() -- tongue or the reached list changed while the picker is open
	if gui.Enabled then paint() end
end)

local busy = false
local function close() gui.Enabled = false end
x.Activated:Connect(close)
Responsive.MinTap(x, close) -- touch: the 46 px X is ~36 px on a phone
for key, r in rows do
	r.button.Activated:Connect(function()
		if busy then return end
		busy = true
		local ok, okServer, msg = pcall(function() return Travel:InvokeServer(key) end)
		busy = false
		local show = ReplicatedStorage:FindFirstChild("ShowBanner")
		if ok and okServer then
			close()
		elseif ok and msg and msg ~= "" and show then
			show:Fire(msg)
		end
	end)
end

-- the hub's Travel portal: a copy of an island portal next to spawn
local map = workspace:WaitForChild("Map")
local function glows()
	local list = {}
	for _, d in map:GetDescendants() do
		if d.Name == "PortalGlow" and d:IsA("BasePart") then table.insert(list, d) end
	end
	return list
end
local allGlows = glows()
-- 2026-12-17 launch audit: a glow streaming in is added to the list (no whole-map rescan each time)
map.DescendantAdded:Connect(function(d)
	if d.Name == "PortalGlow" and d:IsA("BasePart") and not table.find(allGlows, d) then table.insert(allGlows, d) end
end)
map.DescendantRemoving:Connect(function(d)
	if d.Name == "PortalGlow" then
		local i = table.find(allGlows, d :: any)
		if i then table.remove(allGlows, i) end
	end
end)

local inside = false
while true do
	task.wait(0.2)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local near = false
	if root then
		for _, g in allGlows do
			if (g.Position - root.Position).Magnitude < 9 then near = true break end
		end
	end
	if near and not inside then
		paint()
		gui.Enabled = true
		local s = win:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		s.Parent = win
		s.Scale = 0.6
		TweenService:Create(s, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	elseif not near and inside then
		close()
	end
	inside = near
end
