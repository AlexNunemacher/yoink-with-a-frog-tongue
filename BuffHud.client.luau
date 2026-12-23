--[[
	BuffHud (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 10: every buff you have, big and on screen (left side), so you SEE what your items and boosts give.
	  Timed (with a countdown): 🍀 x2 Luck (Lucky Clover / x2 Luck product), ⚡ Speed, 🧲 Auto-Tug (Magnet Moth),
	                            🦟 Fly Swarm (whole server). From player attributes LuckUntil / SpeedUntil /
	                            MagnetUntil and workspace SwarmUntil (server time).
	  Lasting: tongue luck, Sticky Honey and Lucky Yoinks (2026-12-16: the pond-buff pills are gone).
	  2026-12-16: the worn skins' buffs (SkinBuffs): SKINS +x% LUCK (frog + tongue), SKIN +x% COINS/S (frog),
	  SKIN +x% GYM, +y% RING (tongue). They change as soon as you equip another skin.
	A pill pops (grows, then settles) when a buff starts or gets bigger.
	  2026-12-22 (owner: "the left side has overlapping things"): phones show ONE row right under Coins: the first two
	  boosts and a "+N" pill; a tap on it unfolds them all (LESS folds them again). The weather and Lucky Yoink pills are
	  left out there: the weather button and USE LUCKY already show them.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Weather = require(ReplicatedStorage:WaitForChild("WeatherConfig")) -- v167: weather buff pill
local SkinBuffs = require(ReplicatedStorage:WaitForChild("SkinBuffs")) -- 2026-12-16: skin buff pills

local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")

local gui = Instance.new("ScreenGui")
gui.Name = "BuffHud"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = pg
local list = Instance.new("Frame")
list.Name = "Liste"
list.BackgroundTransparency = 1
list.Position = UDim2.fromOffset(14, 400) -- moved under the left menu buttons every frame (see the loop)
list.Size = UDim2.fromOffset(300, 200)
list.Parent = gui
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 4)
layout.FillDirection = Enum.FillDirection.Horizontal -- session 30: small pills packed in rows at the left edge
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.VerticalAlignment = Enum.VerticalAlignment.Top
layout.HorizontalFlex = Enum.UIFlexAlignment.None
layout.Wraps = true -- a row fills up -> the next pill starts a new row (never further into the screen)
layout.Parent = list
local listScale = Instance.new("UIScale")
listScale.Parent = list
local PHONE = Responsive.IsPhone()
local PHONE_PILLS = 2 -- how many show before "+N"
local PHONE_SCALE = 0.7 -- 12 px words
local unfolded = false

-- key -> { order, emoji, color }
local KINDS = {
	luck = { 1, "🍀", Color3.fromRGB(110, 235, 80) },
	swarm = { 2, "🦟", Color3.fromRGB(255, 120, 170) },
	speed = { 3, "⚡", Color3.fromRGB(255, 230, 60) },
	magnet = { 4, "🧲", Color3.fromRGB(220, 110, 255) },
	honey = { 5, "🍯", Color3.fromRGB(255, 170, 30) },
	lucky = { 6, "🌟", Color3.fromRGB(255, 210, 60) },
	friend = { 7, "🤝", Color3.fromRGB(120, 200, 255) }, -- session 36: a Roblox friend in the server
	tongue = { 8, "👅", Color3.fromRGB(255, 200, 90) }, -- 2026-12-15: tongue = luck (was the Strength luck pill)
	Coins = { 10, "COIN", Color3.fromRGB(255, 210, 60) }, -- session 32: the coin picture, not 💰
	Luck = { 11, "🍀", Color3.fromRGB(110, 235, 80) },
	Size = { 12, "🍄", Color3.fromRGB(255, 140, 110) },
	Offline = { 13, "🌙", Color3.fromRGB(140, 190, 255) },
	-- 2026-12-16: worn skins (pictures: star, coin, tongue)
	skinLuck = { 14, "IMG", Color3.fromRGB(110, 235, 80), "rbxassetid://105103627769338" },
	skinCoins = { 15, "COIN", Color3.fromRGB(255, 210, 60) },
	skinGym = { 16, "IMG", Color3.fromRGB(255, 120, 170), "rbxassetid://85629782587939" },
}
-- v167: the active weather (WeatherConfig), its icon as a picture ("IMG", 4th field); the text is WeatherConfig.EffectText
for _, k in Weather.ORDER do
	local e = Weather.Events[k]
	KINDS["w" .. k] = { 0, "IMG", e.Color, e.Icon }
end

local pills = {} -- key -> { frame, label, last text }
local function pill(key: string)
	local p = pills[key]
	if p then return p end
	local k = KINDS[key]
	local f = Instance.new("Frame")
	f.Name = key
	f.LayoutOrder = k[1]
	f.AutomaticSize = Enum.AutomaticSize.X
	f.Size = UDim2.fromOffset(0, 26)
	f.BackgroundColor3 = Color3.fromRGB(24, 26, 40)
	f.BackgroundTransparency = 0.2
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = k[3]
	s.Thickness = 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 7), UDim.new(0, 9)
	pad.Parent = f
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 3)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = f
	if k[2] == "COIN" or k[2] == "IMG" then
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Image = k[4] or "rbxassetid://81781760189273"
		img.Size = UDim2.fromOffset(19, 19)
		img.LayoutOrder = 0
		img.Parent = f
	end
	local t = Instance.new("TextLabel")
	t.LayoutOrder = 1
	t.BackgroundTransparency = 1
	t.AutomaticSize = Enum.AutomaticSize.X
	t.Size = UDim2.fromScale(0, 1)
	t.FontFace = FONT
	t.TextSize = 17
	t.TextColor3 = Color3.new(1, 1, 1)
	t.RichText = true
	local ts = Instance.new("UIStroke")
	ts.Thickness = 2.5
	ts.Color = Color3.fromRGB(18, 18, 26)
	ts.Parent = t
	t.Parent = f
	local sc = Instance.new("UIScale")
	sc.Parent = f
	f.Parent = list
	p = { frame = f, label = t, scale = sc, text = nil, value = nil }
	pills[key] = p
	return p
end

-- phones: the "+N" pill at the end of the row
local more: TextButton? = nil
if PHONE then
	list.AutomaticSize = Enum.AutomaticSize.Y
	local b = Instance.new("TextButton")
	b.Name = "Plus"
	b.LayoutOrder = 99
	b.AutomaticSize = Enum.AutomaticSize.X
	b.Size = UDim2.fromOffset(0, 26)
	b.AutoButtonColor = false
	b.BackgroundColor3 = Color3.fromRGB(24, 26, 40)
	b.BackgroundTransparency = 0.2
	b.FontFace = FONT
	b.TextSize = 17
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Visible = false
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = b
	local s = Instance.new("UIStroke")
	s.Color = Color3.new(1, 1, 1)
	s.Thickness = 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = b
	b.Parent = list
	more = b
end
local function fold()
	if not more then return end
	local on = {}
	for _, p in pills do table.insert(on, p.frame) end
	table.sort(on, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	for i, f in on do f.Visible = unfolded or i <= PHONE_PILLS end
	more.Visible = #on > PHONE_PILLS
	more.Text = if unfolded then "LESS" else "+" .. (#on - PHONE_PILLS)
	if #on == 0 then list.Visible = false end
end
if more then
	Responsive.Tap(more, function()
		unfolded = not unfolded
		fold()
	end)
end

local function set(key: string, text: string?, value: number?)
	if not text then
		if pills[key] then pills[key].frame:Destroy(); pills[key] = nil end
		return
	end
	local isNew = pills[key] == nil
	local p = pill(key)
	local e = KINDS[key][2]
	p.label.Text = if e == "COIN" or e == "IMG" then text else e .. " " .. text
	-- pop when it starts or gets bigger
	if isNew or (value and p.value and value > p.value + 1e-6) then
		p.scale.Scale = 1.5
		TweenService:Create(p.scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	p.value = value
end

local function clock(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end
local function pct(v: number): string
	return "+" .. math.floor(v * 100 + 0.5) .. "%"
end

local snap
ClientData.Changed:Connect(function(s) snap = s end)
task.spawn(function() snap = ClientData.Get() end)

while true do
	local v = camera.ViewportSize
	listScale.Scale = if PHONE then PHONE_SCALE else math.clamp(math.min(v.X / 1280, v.Y / 720), 0.55, 1)
	-- sit right under the left menu buttons (HudLeft), above the tongue/coins counters
	local left = pg:FindFirstChild("HudLeft")
	local panel = left and left:FindFirstChild("Panneau")
	if panel and panel:IsA("GuiObject") then
		local top = panel.AbsolutePosition.Y + panel.AbsoluteSize.Y + 8
		list.Position = UDim2.fromOffset(14, top)
		-- never run down over the studs / coins rows: stop just above the highest of them
		local hud = pg:FindFirstChild("HudStats") and pg.HudStats:FindFirstChild("Hud")
		local bottom = v.Y - 160
		if hud then
			for _, n in { "Tongue" } do
				local row = hud:FindFirstChild(n)
				if row and row:IsA("GuiObject") and row.Visible then bottom = math.min(bottom, row.AbsolutePosition.Y - 6) end
			end
		end
		list.Size = UDim2.fromOffset(250, math.max(30, (bottom - top) / math.max(listScale.Scale, 0.01)))
		-- 2026-12-22 (owner: "fix this cramped display"): on a phone the pills covered the chip under the menu; they go in the
		-- free space under the Coins row, between the menu and YOINK
		local coins = hud and hud:FindFirstChild("Coins")
		if PHONE and coins and coins:IsA("GuiObject") then
			local x = panel.AbsolutePosition.X + panel.AbsoluteSize.X + 12
			local mobile = pg:FindFirstChild("HudMobile")
			local yoink = mobile and mobile:FindFirstChild("Yoink", true)
			local right = if yoink and yoink:IsA("GuiObject") and yoink.AbsoluteSize.X > 0 then yoink.AbsolutePosition.X - 10 else x + 280
			list.Position = UDim2.fromOffset(x, coins.AbsolutePosition.Y + coins.AbsoluteSize.Y + 6)
			list.Size = UDim2.fromOffset((right - x) / PHONE_SCALE, 0) -- (as tall as its rows)
		end
	end
	-- v161c (owner: "remove the buffs by default but add a setting to turn them on"): Settings > Show Buffs
	-- 2026-12-22 (owner: "Have the boosts shown default to being turned on"): ON unless the player turned it off
	list.Visible = snap ~= nil and snap.Settings ~= nil and snap.Settings.AfficherBonus ~= false
		and (not PHONE or (snap.Tutorial or 0) >= 8) -- phones: not over Grandpa's words
	local now = workspace:GetServerTimeNow()
	local function timed(key, attrUntil, label)
		local left = (attrUntil or 0) - now
		set(key, if left > 0 then label .. " " .. clock(left) else nil, attrUntil)
	end
	timed("luck", player:GetAttribute("LuckUntil"), "x2 LUCK")
	timed("swarm", workspace:GetAttribute("SwarmUntil"), "x2 TONGUE")
	local wk = workspace:GetAttribute("Weather")
	for _, k in Weather.ORDER do
		-- 2026-12-16: the same effect words as the HUD weather button (WeatherConfig.EffectText), only while it runs
		timed("w" .. k, if wk == k and not PHONE then workspace:GetAttribute("WeatherUntil") else nil, Weather.EffectText(k))
	end
	timed("speed", player:GetAttribute("SpeedUntil"), "SPEED")
	timed("magnet", player:GetAttribute("MagnetUntil"), "AUTO-TUG")
	set("friend", if player:GetAttribute("FriendBoost") then "FRIEND x1.5" else nil, nil)
	if snap then
		local items = snap.Items or {}
		local sl = Econ.TongueAmountLuck(snap.Tongue)
		set("tongue", if sl > 1.005 then ("x%.2f LUCK"):format(sl) else nil, math.floor(sl * 100))
		set("honey", if (items.StickyHoney or 0) > 0 then "STICKY x" .. items.StickyHoney else nil, items.StickyHoney)
		set("lucky", if (items.LuckyYoinks or 0) > 0 and not PHONE then "LUCKY YOINK x" .. items.LuckyYoinks else nil, items.LuckyYoinks)
		-- 2026-12-16: the worn skins
		local skL, skC, skG, skR = SkinBuffs.Luck(snap) - 1, SkinBuffs.Coins(snap) - 1, SkinBuffs.Gym(snap) - 1, SkinBuffs.Ring(snap)
		set("skinLuck", if skL > 0.001 then "SKINS " .. pct(skL) .. " LUCK" else nil, skL)
		set("skinCoins", if skC > 0.001 then "SKIN " .. pct(skC) .. " COINS/S" else nil, skC)
		set("skinGym", if skG > 0.001 or skR > 0.001 then "SKIN " .. (if skG > 0.001 then pct(skG) .. " GYM" else "")
			.. (if skG > 0.001 and skR > 0.001 then ", " else "") .. (if skR > 0.001 then pct(skR) .. " RING" else "") else nil, skG + skR)
	end
	fold()
	task.wait(0.25)
end
