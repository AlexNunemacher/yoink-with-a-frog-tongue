--[[
	LoadingScreen (ReplicatedFirst, LocalScript)
	2026-12-21 (owner: "use the whale picture for the games icon and in loading screen and in all places"): replaces
	Roblox's default loading screen with the Whale thumbnail (the frog yoinking the Whale: Marketing/Game Page/Whale
	Icon/Loading Whale 1024x576.png, image asset 82725687952975), a "Loading..." line with moving dots and a bar.
	It stays until the game has loaded and your frog has spawned (at least MIN_TIME, at most MAX_TIME), then fades out.
]]
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local IMAGE = "rbxassetid://82725687952975"
local MIN_TIME, MAX_TIME = 2.0, 20.0

local player = Players.LocalPlayer
local t0 = os.clock()

local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.IgnoreGuiInset = true
-- 2026-12-22: the picture fills the whole glass, also beside a phone's notch (it left strips of the game there)
gui.ScreenInsets = Enum.ScreenInsets.None
gui.ClipToDeviceSafeArea = false
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(31, 134, 242) -- the picture's sky blue, shown until the image arrives
bg.BorderSizePixel = 0
bg.Parent = gui

local pic = Instance.new("ImageLabel")
pic.Size = UDim2.fromScale(1, 1)
pic.BackgroundTransparency = 1
pic.Image = IMAGE
pic.ScaleType = Enum.ScaleType.Crop -- fills any screen shape, keeps the middle (frog + Whale)
pic.Parent = bg

local shade = Instance.new("Frame")
shade.AnchorPoint = Vector2.new(0, 1)
shade.Position = UDim2.fromScale(0, 1)
shade.Size = UDim2.fromScale(1, 0.28)
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BorderSizePixel = 0
shade.Parent = bg
local fadeUp = Instance.new("UIGradient")
fadeUp.Rotation = -90
fadeUp.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
fadeUp.Parent = shade

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
label.Position = UDim2.new(0.5, 0, 1, -58)
label.Size = UDim2.new(0.8, 0, 0, 44)
label.BackgroundTransparency = 1
label.Font = Enum.Font.FredokaOne
label.Text = "Loading"
label.TextColor3 = Color3.new(1, 1, 1)
label.TextScaled = true
label.Parent = bg
local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Color = Color3.fromRGB(20, 40, 80)
stroke.Parent = label
local cap = Instance.new("UITextSizeConstraint")
cap.MaxTextSize = 40
cap.Parent = label

local track = Instance.new("Frame")
track.AnchorPoint = Vector2.new(0.5, 1)
track.Position = UDim2.new(0.5, 0, 1, -30)
track.Size = UDim2.new(0.5, 0, 0, 14)
track.BackgroundColor3 = Color3.fromRGB(20, 40, 80)
track.BackgroundTransparency = 0.25
track.BorderSizePixel = 0
track.Parent = bg
Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.fromRGB(255, 120, 190) -- tongue pink
fill.BorderSizePixel = 0
fill.Parent = track
Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()
task.spawn(function() pcall(function() ContentProvider:PreloadAsync({ pic }) end) end)

-- dots and a bar that creeps toward 90 % until loading is done
local done = false
local conn = RunService.RenderStepped:Connect(function()
	local t = os.clock() - t0
	label.Text = "Loading" .. string.rep(".", math.floor(t * 2.5) % 4)
	if not done then
		fill.Size = UDim2.fromScale(0.9 * (1 - math.exp(-t / 3)), 1)
	end
end)

local function ready(): boolean
	return game:IsLoaded() and player.Character ~= nil and player.Character:FindFirstChild("HumanoidRootPart") ~= nil
end
while not ready() and os.clock() - t0 < MAX_TIME do task.wait(0.1) end
while os.clock() - t0 < MIN_TIME do task.wait(0.1) end

done = true
TweenService:Create(fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, 1) }):Play()
task.wait(0.3)
local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
for _, o in { bg, pic, shade, track, fill } do
	local props = { BackgroundTransparency = 1 }
	if o == pic then props.ImageTransparency = 1 end
	TweenService:Create(o, info, props):Play()
end
TweenService:Create(label, info, { TextTransparency = 1 }):Play()
TweenService:Create(stroke, info, { Transparency = 1 }):Play()
task.wait(0.65)
conn:Disconnect()
gui:Destroy()
