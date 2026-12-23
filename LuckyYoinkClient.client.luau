--[[
	LuckyYoinkClient (StarterPlayer.StarterPlayerScripts, LocalScript), v161b.
	Owner: "when using lucky yoink make it a item that you can use whenever you choose and not just the next tongue, and
	have it have an animation where clovers appear in the corner of the screen and it looks lucky".
	  - While you own Lucky Yoinks, a green 🍀 USE LUCKY button sits beside the hotbar (and the LUCKY YOINK pill in the
	    buffs list can be clicked too). Click = Remotes.UseLucky -> the server arms one (player attribute LuckyArmed).
	  - Armed: clovers burst out of all four screen corners, a soft green glow hugs the corners, a few clovers keep
	    drifting there, and the button says LUCKY ON. Your next CRITTER catch uses it (at least Rare, x3 mutation luck).
	  - Click again while armed = put it back (not used).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local useRemote = remotes:WaitForChild("UseLucky")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")

local Hud = require(ReplicatedStorage:WaitForChild("HudButtons"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))
-- 2026-12-16: CoreUISafeInsets (clear of the top bar / notch); the corner clovers still fill the screen
local gui = UI.ScreenGui("LuckyYoink", 6, { Parent = pg, Menu = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets })

-- the button, right next to the hotbar's last slot (2026-12-16: one stud button family with the HUD; the screen size
-- goes through the BaseScale attribute, so ButtonScale is its only UIScale; hover / lip press / bounce = HudButtons)
local LUCKY_SIZE = 0.75 -- = the Hotbar's HudSize: the button is as tall as a hotbar slot
local btn = UI.Button(gui, { Name = "UseLucky", Theme = "green", Size = Vector2.new(176, 80), AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0.5, 60, 1, -50), Text = "USE LUCKY", TextSize = 26, Icon = "rbxassetid://83040598127035", IconSize = 0.86 })
btn.Visible = false
-- the count: a small dark sticker on the top-right corner (like the hotbar's x1)
local tag = UI.StudPanel(btn, { Name = "Etiquette", Size = UDim2.fromOffset(50, 28), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, -10, 0, 0), Gradient = ColorSequence.new(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 176, 34)), ZIndex = 18 })
tag.Rotation = 8
local count = UI.Text(tag, "x0", { Name = "Nombre", Size = UDim2.fromScale(1, 1), Position = UDim2.new(0.5, 0, 0.5, -1),
	TextSize = 20, Stroke = Color3.fromRGB(70, 34, 0), Thickness = 2.4, ZIndex = 20 })

-- corner glow + clover layer (under menus, over the world)
local fx = Instance.new("Frame")
fx.Name = "Clovers"
fx.BackgroundTransparency = 1
fx.ZIndex = 1
fx.Parent = gui
Responsive.CoverScreen(fx) -- 2026-12-22: also behind the top bar and beside a notch
local corners = {}
for i, c in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
	-- a green glow that fades from the corner into the screen (diagonal gradient); its strength = the frame's
	-- BackgroundTransparency, tweened below
	local g = Instance.new("Frame")
	g.Name = "Glow" .. i
	g.BorderSizePixel = 0
	g.BackgroundColor3 = Color3.fromRGB(90, 255, 120)
	g.BackgroundTransparency = 1
	g.AnchorPoint = c
	g.Position = UDim2.fromScale(c.X, c.Y)
	g.Size = UDim2.fromOffset(420, 420)
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.45, 0.75), NumberSequenceKeypoint.new(0.7, 1), NumberSequenceKeypoint.new(1, 1) })
	-- gradient runs left->right at 0 deg; point it from this corner toward the middle
	grad.Rotation = if c.X == 0 and c.Y == 0 then 45 elseif c.X == 1 and c.Y == 0 then 135 elseif c.X == 0 then -45 else -135
	grad.Parent = g
	g.Parent = fx
	corners[i] = { glow = g, at = c }
end

local CLOVER = "rbxassetid://83040598127035" -- the shop's Lucky Yoink clover picture
local function clover(corner: Vector2, big: boolean)
	local t = Instance.new("ImageLabel")
	t.BackgroundTransparency = 1
	t.Image = CLOVER
	t.ScaleType = Enum.ScaleType.Fit
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	local s = if big then math.random(34, 62) else math.random(22, 38)
	t.Size = UDim2.fromOffset(s, s)
	t.Position = UDim2.new(corner.X, (if corner.X == 0 then 1 else -1) * math.random(0, 30), corner.Y, (if corner.Y == 0 then 1 else -1) * math.random(0, 30))
	t.Rotation = math.random(-40, 40)
	t.ImageTransparency = 0
	t.ZIndex = 2
	t.Parent = fx
	-- fly in toward the middle a little, spin, float, fade
	local dx = (if corner.X == 0 then 1 else -1) * math.random(60, if big then 260 else 140)
	local dy = (if corner.Y == 0 then 1 else -1) * math.random(40, if big then 200 else 110)
	local dur = if big then math.random(9, 14) / 10 else math.random(16, 24) / 10
	TweenService:Create(t, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = t.Position + UDim2.fromOffset(dx, dy - 30),
		Rotation = t.Rotation + math.random(-200, 200),
		ImageTransparency = 1,
		Size = UDim2.fromOffset(s * 1.3, s * 1.3),
	}):Play()
	task.delay(dur + 0.1, t.Destroy, t)
end

local armed = false
local function burst()
	Sfx.Play("Unlock", 1.2, 0.8)
	for _, c in corners do
		for _ = 1, 9 do clover(c.at, true) end
		c.glow.BackgroundTransparency = 0.05
		TweenService:Create(c.glow, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { BackgroundTransparency = 0.45 }):Play()
	end
	-- the word, big in the middle for a moment
	local w = UI.Text(fx, "LUCKY YOINK ON!", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(620, 70), TextSize = 54, ZIndex = 5 })
	w.TextColor3 = Color3.fromRGB(150, 255, 120)
	local full = 1
	local area = Responsive.BannerArea()
	if area then -- 2026-12-22: phones: in the banners' free strip, not over the counters and POND
		full = math.min(0.6, area.Width / 560)
		local o = fx.AbsolutePosition
		w.Position = UDim2.fromOffset((area.Min.X + area.Max.X) / 2 - o.X, area.Min.Y + 24 - o.Y)
	end
	local sc = Instance.new("UIScale")
	sc.Scale = 0.3
	sc.Parent = w
	TweenService:Create(sc, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
	task.delay(1.6, function()
		TweenService:Create(w, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		local st = w:FindFirstChildOfClass("UIStroke")
		if st then TweenService:Create(st, TweenInfo.new(0.4), { Transparency = 1 }):Play() end
		task.delay(0.45, w.Destroy, w)
	end)
end
local function calm()
	for _, c in corners do
		TweenService:Create(c.glow, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	end
end
-- while armed: a clover now and then in a random corner, the glow breathes
task.spawn(function()
	while true do
		task.wait(0.35)
		if armed then
			clover(corners[math.random(1, 4)].at, false)
			for _, c in corners do
				c.glow.BackgroundTransparency = 0.45 + math.sin(os.clock() * 3) * 0.12
			end
		end
	end
end)

local function refresh()
	local snap = ClientData.Get()
	local n = (snap and snap.Items and snap.Items.LuckyYoinks) or 0
	local on = player:GetAttribute("LuckyArmed") == true and n > 0
	btn.Visible = n > 0
	count.Text = "x" .. n
	UI.SetButtonText(btn, if on then "LUCKY ON!" else "USE LUCKY")
	if on ~= armed then
		armed = on
		if on then burst() else calm() end
	end
end
ClientData.Changed:Connect(refresh)
player:GetAttributeChangedSignal("LuckyArmed"):Connect(refresh)
task.spawn(refresh)

local function use()
	useRemote:FireServer(not armed)
end
Hud.Bind(btn, { onActivated = use })
-- the LUCKY YOINK pill in the buffs list (BuffHud) works as a button too
task.spawn(function()
	while true do
		local buffs = pg:FindFirstChild("BuffHud")
		if buffs then
			for _, d in buffs:GetDescendants() do
				if d:IsA("TextLabel") and string.find(d.Text, "LUCKY YOINK") and not d:GetAttribute("LuckyClick") then
					d:SetAttribute("LuckyClick", true)
					local hit = Instance.new("TextButton")
					hit.Name = "LuckyHit"
					hit.BackgroundTransparency = 1
					hit.Text = ""
					hit.Size = UDim2.fromScale(1, 1)
					hit.ZIndex = d.ZIndex + 5
					hit.Parent = d -- inside the label (the pill itself sizes to its children)
					hit.Activated:Connect(use)
				end
			end
		end
		task.wait(1)
	end
end)

-- 2026-12-16: same size rule as the HUD (HudButtons.HudScale), and placed just right of the hotbar's last visible slot,
-- centred on it (was: right of the whole 5-slot bar frame, far from the one Tongue slot)
-- 2026-12-16 (UI audit): on touch at least 46 px tall (80 x scale), and lifted clear of Roblox's Jump button / the
-- thumbstick if it would reach them (UIResponsive.KeepClear, after it is placed)
task.spawn(function()
	while true do
		local bs = Hud.HudScale(LUCKY_SIZE)
		if Responsive.IsTouch() then bs = math.max(bs, 46 / 80) end
		btn:SetAttribute("BaseScale", bs)
		local hot = pg:FindFirstChild("Hotbar")
		local bar = hot and hot:FindFirstChild("Barre")
		if bar and bar:IsA("GuiObject") and bar.AbsoluteSize.X > 0 then
			local last
			for _, c in bar:GetChildren() do
				if c:IsA("GuiObject") and c.Visible and c.AbsoluteSize.X > 0
					and (not last or c.AbsolutePosition.X > last.AbsolutePosition.X) then last = c end
			end
			local ref = last or bar
			local gp = gui.AbsolutePosition
			btn.Position = UDim2.fromOffset(ref.AbsolutePosition.X + ref.AbsoluteSize.X + 14 - gp.X,
				ref.AbsolutePosition.Y + ref.AbsoluteSize.Y / 2 - gp.Y)
			if btn.Visible then Responsive.KeepClear(btn) end
		end
		task.wait(0.5)
	end
end)
