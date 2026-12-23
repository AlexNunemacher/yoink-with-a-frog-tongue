--[[
	LuckyRain (StarterPlayerScripts, LocalScript), session 36.
	References/2026-12-09 First Minute Video: "a win in thirty seconds ... and cash raining down".
	Remotes.LuckyRain(text) (YoinkService first-minute luck): coins rain down over the whole screen and a big
	bouncy headline ("GOLDEN FLY! +250 COINS") pops in the middle, with a sound.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
-- 2026-12-15: the rain + headline waits its turn in Notify's queue (it used to land in the middle of the egg hatch)
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")

local COIN = "rbxassetid://81781760189273"
local rng = Random.new()

local gui = Instance.new("ScreenGui")
gui.Name = "LuckyRain"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 60
gui.Parent = pg

local function headline(text: string)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, 0.3)
	t.Size = UDim2.fromOffset(700, 90)
	-- 2026-12-22: phones: 90 px letters filled the screen; there the words go in the banners' free strip, 44 px tall
	local area = require(ReplicatedStorage:WaitForChild("UIResponsive")).BannerArea()
	if area then
		local o = gui.AbsolutePosition
		t.Position = UDim2.fromOffset((area.Min.X + area.Max.X) / 2 - o.X, area.Min.Y + 26 - o.Y)
		t.Size = UDim2.fromOffset(area.Width, 44)
	end
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = Color3.fromRGB(255, 225, 60)
	t.ZIndex = 5
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(110, 50, 0)
	st.Thickness = if area then 3 else 5
	st.Parent = t
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromRGB(255, 255, 200), Color3.fromRGB(255, 180, 30))
	g.Rotation = 90
	g.Parent = t
	local sc = Instance.new("UIScale")
	sc.Scale = 0.2
	sc.Parent = t
	t.Parent = gui
	TweenService:Create(sc, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(2.6, function()
		TweenService:Create(t, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(st, TweenInfo.new(0.4), { Transparency = 1 }):Play()
		task.wait(0.45)
		t:Destroy()
	end)
end

local function rain(count: number)
	for i = 1, count do
		local c = Instance.new("ImageLabel")
		c.BackgroundTransparency = 1
		c.Image = COIN
		local s = rng:NextInteger(34, 64)
		c.Size = UDim2.fromOffset(s, s)
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		local x = rng:NextNumber(0.03, 0.97)
		c.Position = UDim2.new(x, 0, 0, -s)
		c.Rotation = rng:NextNumber(-40, 40)
		c.Parent = gui
		local t = rng:NextNumber(1.3, 2.2)
		TweenService:Create(c, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(x + rng:NextNumber(-0.06, 0.06), 0, 1, s),
			Rotation = c.Rotation + rng:NextNumber(-360, 360),
		}):Play()
		task.delay(t + 0.05, c.Destroy, c)
		if i % 6 == 0 then
			Sfx.Play("Pop", rng:NextNumber(1.1, 1.5), 0.25)
			task.wait(0.05)
		end
	end
end

remotes:WaitForChild("LuckyRain").OnClientEvent:Connect(function(text: string?)
	Notify.PushShow(function()
		Sfx.Play("Perfect", 1, 0.6)
		if text then headline(text) end
		task.spawn(rain, 60)
		return if text then 3.1 else 1.5 -- the headline's time on screen
	end)
end)
