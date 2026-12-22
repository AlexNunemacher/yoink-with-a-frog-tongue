--[[
	DuckAnimator (StarterPlayer.StarterPlayerScripts, LocalScript), session 33
	1. Ducks in the world (wild ones, the ones swimming in ponds and the water): every model named "Duckling" with
	   rigged parts (DuckModel) waddles: wings flap, head bobs, tail wags, feet paddle. Only ducks near the camera move.
	2. Duck icons: anywhere the UI shows the 🐥 emoji on its own (Critters menu, Frogedex, catch reveal, shops...),
	   the emoji is hidden and a spinning, flapping 3D duck (ViewportFrame) takes its place. When the label shows
	   something else again, the emoji comes back.
	Session 35: the same for the brick Snail 🐌, Koi 🐟, Turtle 🐢, Newt 🦎, Crayfish 🦞 and Swan 🦢 (BrickCritters).
	Session 35b: every other critter emoji too (Garden, Farm, Jungle, Safari, Arctic): its in-game model from
	CritterModels (now in ReplicatedStorage) spins in the card instead of the flat emoji. Icons are framed by
	the model's size, looking down a little more on long, low critters (Newt, Crayfish...) so they fill the card.
	2026-12-15 (owner: "make the spin of the critters more frequently, right now it looks like it has like 10 frames per
	second"): the icons used to turn by MOVING the model's parts every frame (PivotTo + the limb animation). Roblox only
	re-uploads a limited number of moved parts inside ViewportFrames per frame, so with a menu full of critters each one
	got a new picture only every few frames (~10 fps). Now the model stays still and the icon's CAMERA orbits around it
	(a camera move costs nothing to re-render), in one PreRender loop, only for icons that are on screen. Smooth 60 fps.
	A label with the attribute Silhouette = true shows its critter as a black shape (Frogedex: not caught yet).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DuckModel = require(ReplicatedStorage:WaitForChild("DuckModel"))
-- session 35: the brick Snail, Koi, Turtle, Newt, Crayfish and Swan animate here too, and get 3D icons for their emoji
local BrickCritters = require(ReplicatedStorage:WaitForChild("BrickCritters"))
local BrickBugs = require(ReplicatedStorage:WaitForChild("BrickBugs")) -- the 11 brick bugs: wings flap, shells open, legs kick
local MeshCritters = require(ReplicatedStorage:WaitForChild("MeshCritters")) -- v163l: the 7 starter critters are smooth Blender meshes
local NO_ICONS = { MenuEvolve = true } -- the Evolve menu uses 🐟 for the Tadpole
-- session 35b: every critter's emoji -> its kind (the in-game models, CritterModels, now live in ReplicatedStorage)
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))
local ToadCritters = require(ReplicatedStorage:WaitForChild("ToadCritters")) -- 2026-12-16: critters in the Titan Toad's style
local YoinkConfig = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local EMOJI_KIND = {}
for kind, info in YoinkConfig.Critters do
	local e = info.Emoji and info.Emoji:gsub("%s", "")
	if e and not EMOJI_KIND[e] and CritterModels.Has(kind) then EMOJI_KIND[e] = kind end
end
for e, kind in BrickCritters.Emoji do EMOJI_KIND[e] = kind end

local DUCK = "🐥"
local NEAR = 140 -- studs: ducks farther away stay still

---------------------------------------------------------------- ducks in the world
local ducks = {}
local function watch(m)
	if m:IsA("Model") and (m:GetAttribute("Toad") or m.Name == "Duckling" or BrickCritters.Kinds[m.Name] or BrickBugs.Kinds[m.Name] or BrickBugs.ItemKinds[m.Name]) then ducks[m] = true end -- session 35: + the brick power-ups
end
for _, d in workspace:GetDescendants() do watch(d) end
workspace.DescendantAdded:Connect(watch)
workspace.DescendantRemoving:Connect(function(d) ducks[d] = nil end)

---------------------------------------------------------------- duck icons in the UI
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local icons = {} -- label -> { vf, model, transparency }

-- on screen? (memo: one walk up the tree per container per frame, shared by every icon in it)
local seen = {}
local function visible(g: Instance): boolean
	local v = seen[g]
	if v ~= nil then return v end
	if g:IsA("ScreenGui") then v = g.Enabled
	elseif g:IsA("GuiObject") and not g.Visible then v = false
	elseif g.Parent and (g:IsA("GuiBase2d") or g:IsA("Folder")) then v = visible(g.Parent)
	else v = false end
	seen[g] = v
	return v
end
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local function paintSilhouette(label, vf)
	local s = label:GetAttribute("Silhouette") == true
	vf.ImageColor3 = if s then BLACK else WHITE
	vf.ImageTransparency = if s then 0.1 else 0
end

local function detach(label)
	local it = icons[label]
	icons[label] = nil
	if it then it.vf:Destroy() end
	-- a label cloned from one that had a duck (card templates) carries a copy of the duck: remove it too
	local copy = label:FindFirstChild("Duck3D")
	if copy then copy:Destroy() end
	local orig = label:GetAttribute("DuckTextTransparency")
	if orig ~= nil then
		label.TextTransparency = orig
		label:SetAttribute("DuckTextTransparency", nil)
	end
end

local function attach(label, kind)
	if icons[label] and icons[label].kind == kind then return end
	if icons[label] then detach(label) end
	local old = label:FindFirstChild("Duck3D") -- copied from a cloned template: build a live one
	if old then old:Destroy() end
	local orig = label:GetAttribute("DuckTextTransparency")
	if orig == nil then
		orig = label.TextTransparency
		label:SetAttribute("DuckTextTransparency", orig)
	end
	local vf = Instance.new("ViewportFrame")
	vf.Name = "Duck3D"
	vf.BackgroundTransparency = 1
	vf.AnchorPoint = Vector2.new(0.5, 0.5)
	vf.Position = UDim2.fromScale(0.5, 0.5)
	vf.Size = UDim2.fromScale(1.35, 1.35)
	vf.SizeConstraint = Enum.SizeConstraint.RelativeYY
	vf.ZIndex = label.ZIndex
	vf.Ambient = Color3.fromRGB(200, 200, 200)
	vf.LightColor = Color3.fromRGB(255, 250, 235)
	vf.LightDirection = Vector3.new(-1, -1.4, -1.2)
	local model
	if ToadCritters.Has(kind) then model = CritterModels.Build(kind, CFrame.new(0, 0.95, 0))
	elseif MeshCritters.Kinds[kind] then model = MeshCritters.BuildModel(kind)
	elseif kind == "Duckling" then model = DuckModel.BuildModel()
	elseif BrickCritters.Kinds[kind] then model = BrickCritters.BuildModel(kind)
	else model = CritterModels.Build(kind, CFrame.new(0, 0.95, 0)) end
	model:PivotTo(CFrame.new(0, 0.95, 0))
	-- frame the whole critter by its size (bounding sphere); long, low ones get a higher view and a closer camera
	local ext = model:GetExtentsSize()
	local r = ext.Magnitude / 2
	local flat = ext.Y < math.max(ext.X, ext.Z) * 0.6
	local elev = math.rad(if flat then 32 else 14)
	local dist = r / math.tan(math.rad(15)) * (if flat then 0.74 else 0.9)
	local center = Vector3.new(0, ext.Y * 0.45, 0)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	-- the camera's resting place (the critter faces it); the loop turns this around the critter's up axis
	local base = CFrame.lookAt(center + Vector3.new(0, math.sin(elev), -math.cos(elev)) * dist, center)
	cam.CFrame = base
	cam.Parent = vf
	vf.CurrentCamera = cam
	model.Parent = vf
	paintSilhouette(label, vf)
	vf.Parent = label
	icons[label] = { vf = vf, model = model, transparency = orig, kind = kind, cam = cam, base = base }
	label.TextTransparency = 1
end

local function check(label)
	local text = label.Text:gsub("%s", "")
	local kind = if text == DUCK then "Duckling" else EMOJI_KIND[text]
	local gui = label:FindFirstAncestorWhichIsA("ScreenGui")
	if kind and gui and NO_ICONS[gui.Name] then kind = nil end
	if kind then attach(label, kind) else detach(label) end
end

local function track(d)
	if d:IsA("TextLabel") or d:IsA("TextButton") then
		check(d)
		d:GetPropertyChangedSignal("Text"):Connect(function() check(d) end)
		d:GetAttributeChangedSignal("Silhouette"):Connect(function()
			local it = icons[d]
			if it then paintSilhouette(d, it.vf) end
		end)
	end
end
for _, d in pg:GetDescendants() do track(d) end
pg.DescendantAdded:Connect(track)
pg.DescendantRemoving:Connect(function(d) if icons[d] then icons[d] = nil end end)

---------------------------------------------------------------- every frame
local frame = 0
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	frame += 1
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local rootPos = root and root.Position or camPos
	for m in ducks do
		if not m.Parent then ducks[m] = nil; continue end
		if m:GetAttribute("Toad") then
			-- 2026-12-22: critters swimming in a pond are moved AND animated by PondClient (one pass, cheaper)
			local par = m.Parent
			if par and par.Name == "PondCritters" then continue end
			local root = m.PrimaryPart
			if not root then continue end
			local away = math.min((root.Position - camPos).Magnitude, (root.Position - rootPos).Magnitude)
			-- giants are seen from farther away; small ones past 60 studs move every second frame
			local big = math.max(1, root.Size.Y / 2)
			if away < NEAR * math.min(big, 3) and (away < 60 * big or frame % 2 == 0) then
				local at, on = cam:WorldToViewportPoint(root.Position) -- behind you or well off the screen: leave it still
				local view = cam.ViewportSize
				if on or away < 12 * big or (at.Z > 0 and at.X > -view.X * 0.2 and at.X < view.X * 1.2) then ToadCritters.Animate(m, t) end
			end
			continue
		end
		local body = m:FindFirstChild("Body")
		if body and body:IsA("BasePart") and math.min((body.Position - camPos).Magnitude, (body.Position - rootPos).Magnitude) < NEAR then
			if MeshCritters.Kinds[m.Name] then MeshCritters.Animate(m, t) elseif m.Name == "Duckling" then DuckModel.Animate(m, t) elseif BrickBugs.Kinds[m.Name] or BrickBugs.ItemKinds[m.Name] then BrickBugs.Animate(m, t) else BrickCritters.Animate(m, t) end
		end
	end
end)

-- UI icons: every rendered frame (PreRender = just before the frame is drawn), only the ones on screen.
-- The model never moves: the camera circles it (spin) and bobs (the old hop), which re-renders smoothly.
local SPIN = 1.6 -- radians per second, the same turn speed as before
local iconUpdates = 0
local renderSignal = RunService.PreRender or RunService.RenderStepped
renderSignal:Connect(function()
	local t = os.clock()
	table.clear(seen)
	local turn = CFrame.Angles(0, -t * SPIN, 0)
	local bob = CFrame.new(0, -math.sin(t * 3) * 0.08, 0)
	local rig = bob * turn
	for label, it in icons do
		if not label.Parent then icons[label] = nil; continue end
		if it.cam and visible(label) then
			it.cam.CFrame = rig * it.base
			iconUpdates += 1
		end
	end
end)
-- for tests: icon camera moves so far (read with the attribute "IconUpdates" on this script)
task.spawn(function()
	while script.Parent do
		task.wait(1)
		script:SetAttribute("IconUpdates", iconUpdates)
	end
end)
