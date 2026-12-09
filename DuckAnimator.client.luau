--[[
	DuckAnimator (StarterPlayer.StarterPlayerScripts, LocalScript), session 33
	1. Ducks in the world (wild ones, the ones swimming in ponds and the water): every model named "Duckling" with
	   rigged parts (DuckModel) waddles: wings flap, head bobs, tail wags, feet paddle. Only ducks near the camera move.
	2. Duck icons: anywhere the UI shows the 🐥 emoji on its own (Critters menu, Frogedex, catch reveal, shops...),
	   the emoji is hidden and a spinning, flapping 3D duck (ViewportFrame) takes its place. When the label shows
	   something else again, the emoji comes back.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DuckModel = require(ReplicatedStorage:WaitForChild("DuckModel"))

local DUCK = "🐥"
local NEAR = 140 -- studs: ducks farther away stay still

---------------------------------------------------------------- ducks in the world
local ducks = {}
local function watch(m)
	if m:IsA("Model") and m.Name == "Duckling" then ducks[m] = true end
end
for _, d in workspace:GetDescendants() do watch(d) end
workspace.DescendantAdded:Connect(watch)
workspace.DescendantRemoving:Connect(function(d) ducks[d] = nil end)

---------------------------------------------------------------- duck icons in the UI
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local icons = {} -- label -> { vf, model, transparency }

local function visible(g: GuiObject): boolean
	local x = g
	while x and not x:IsA("ScreenGui") do
		if x:IsA("GuiObject") and not x.Visible then return false end
		x = x.Parent
	end
	return x ~= nil and x.Enabled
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

local function attach(label)
	if icons[label] then return end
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
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 2.6, -8.2), Vector3.new(0, 1.75, 0))
	cam.Parent = vf
	vf.CurrentCamera = cam
	local model = DuckModel.BuildModel()
	model.Parent = vf
	vf.Parent = label
	icons[label] = { vf = vf, model = model, transparency = orig }
	label.TextTransparency = 1
end

local function check(label)
	local isDuck = label.Text:gsub("%s", "") == DUCK
	if isDuck then attach(label) else detach(label) end
end

local function track(d)
	if d:IsA("TextLabel") or d:IsA("TextButton") then
		check(d)
		d:GetPropertyChangedSignal("Text"):Connect(function() check(d) end)
	end
end
for _, d in pg:GetDescendants() do track(d) end
pg.DescendantAdded:Connect(track)
pg.DescendantRemoving:Connect(function(d) if icons[d] then icons[d] = nil end end)

---------------------------------------------------------------- every frame
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local rootPos = root and root.Position or camPos
	for m in ducks do
		if not m.Parent then ducks[m] = nil; continue end
		local body = m:FindFirstChild("Body")
		if body and body:IsA("BasePart") and math.min((body.Position - camPos).Magnitude, (body.Position - rootPos).Magnitude) < NEAR then
			DuckModel.Animate(m, t)
		end
	end
	for label, it in icons do
		if not label.Parent then icons[label] = nil; continue end
		if visible(label) then
			it.model:PivotTo(CFrame.new(0, 0.95 + math.sin(t * 3) * 0.08, 0) * CFrame.Angles(0, t * 1.6, 0))
			DuckModel.Animate(it.model, t)
		end
	end
end)
