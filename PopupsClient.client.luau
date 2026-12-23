--[[
	PopupsClient (StarterPlayerScripts, LocalScript) - session 29
	Popups in the style of the reference screenshots (Snipe For Animals, s29-02 / s29-13):
	  - Welcome Back: purple header, "While you were away your critters earned", big coin amount, time away, CLAIM
	    (the server already paid; PondService sets the player attributes OfflineEarned / OfflineAway on join)
	  - "YOU CAN NOW BUY" drop-down at the top when a big upgrade becomes affordable (next pond size, pond slots,
	    next evolution): icon tile, name, price, green BUY, a timer bar that runs out
	  - message banners: Remotes.Notice now also shows a bold banner at the top of the screen (not just over your head)
	  - POND button (bottom right, above the weather button; top-right row on phones): teleports you to your own pond
	  - money pill: shop menus show how many coins / 👅 you have while they are open
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
-- 2026-12-15: banners and the "YOU CAN NOW BUY" drop-down wait their turn in Notify's queue (one at a time, held while
-- a catch / hatch / gym camera owns the screen)
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
-- 2026-12-16: the POND button is a StudUI stud button with the shared HUD feel
local Hud = require(ReplicatedStorage:WaitForChild("HudButtons"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local P = Econ.Pond

-- 2026-12-15 UI audit: Montserrat Heavy like every Stud UI window (was Fredoka One, the only menus in another font)
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local PURPLE = Color3.fromRGB(150, 80, 255)
local PURPLE_DARK = Color3.fromRGB(90, 40, 170)
local BODY = Color3.fromRGB(32, 26, 48)
local GREEN = Color3.fromRGB(80, 215, 70)
local GOLD = Color3.fromRGB(255, 215, 60)
local INK = Color3.fromRGB(25, 15, 35)

local gui = Instance.new("ScreenGui")
gui.Name = "Popups" -- StudMotion.Window keeps this one when a menu opens? no: banners hide with the HUD, that's fine
gui.ResetOnSpawn = false
gui.DisplayOrder = 40
-- 2026-12-16 (UI audit): clear of the Roblox top bar and notches (UIResponsive.MakeSafe; it ignored the top bar, so on
-- phones the banners and the YOU CAN NOW BUY drop-down started in the top bar row, under the Roblox buttons)
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))
Responsive.MakeSafe(gui)
gui.Parent = pg
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	uiScale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 720), 0.6, 1.15)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local function corner(p, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 14); c.Parent = p; return c end
local function stroke(p, color, t) local s = Instance.new("UIStroke"); s.Color = color or INK; s.Thickness = t or 3; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = p; return s end
local COIN_IMG = "rbxassetid://81781760189273" -- the coin picture (banners, money pills, Welcome Back)
local function label(parent, text, size, color, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.Text = text
	t.TextSize = size
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextWrapped = true
	t.RichText = true
	local s = Instance.new("UIStroke"); s.Color = INK; s.Thickness = math.max(2, size / 9); s.Parent = t
	for k, v in props or {} do t[k] = v end
	t.Parent = parent
	return t
end
local function button(parent, text, color, props)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundColor3 = color
	b.FontFace = FONT
	b.Text = text
	b.TextSize = 26
	b.TextColor3 = Color3.new(1, 1, 1)
	corner(b, 12)
	stroke(b, INK, 3)
	local ts = Instance.new("UIStroke"); ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual; ts.Color = INK; ts.Thickness = 2.5; ts.Parent = b
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190))
	g.Rotation = 90
	g.Parent = b
	local sc = Instance.new("UIScale"); sc.Parent = b
	b.MouseEnter:Connect(function() TweenService:Create(sc, TweenInfo.new(0.08), { Scale = 1.06 }):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(sc, TweenInfo.new(0.08), { Scale = 1 }):Play() end)
	b.MouseButton1Down:Connect(function() TweenService:Create(sc, TweenInfo.new(0.05), { Scale = 0.92 }):Play() end)
	b.MouseButton1Up:Connect(function() TweenService:Create(sc, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play() end)
	for k, v in props or {} do b[k] = v end
	b.Parent = parent
	return b
end
local function sound(id, vol)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.5
	s.PlaybackSpeed = 0.92 + math.random() * 0.16 -- v162s pitch shuffle: never quite the same twice
	s.Parent = gui
	s:Play()
	s.Ended:Connect(function() s:Destroy() end)
end
local POP = "rbxassetid://109359226723492"
local CASH = "rbxassetid://1319346243"

-- a window: purple header bar with a title + dark body (the reference look)
local function window(w, h, title, icon)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = BODY
	f.BackgroundTransparency = 0.05
	corner(f, 18)
	stroke(f, INK, 4)
	local head = Instance.new("Frame")
	head.Name = "Header"
	head.Size = UDim2.new(1, 0, 0, 58)
	head.BackgroundColor3 = PURPLE
	corner(head, 18)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(PURPLE, PURPLE_DARK)
	g.Rotation = 90
	g.Parent = head
	-- square off the header's bottom corners
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = PURPLE_DARK
	fill.Size = UDim2.new(1, 0, 0, 18)
	fill.Position = UDim2.new(0, 0, 1, -18)
	fill.Parent = head
	head.Parent = f
	label(head, (icon and (icon .. "  ") or "") .. title, 34, Color3.new(1, 1, 1), { Size = UDim2.new(1, -70, 1, 0), Position = UDim2.fromOffset(20, 0), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3 })
	return f, head
end
local function closeX(head, onClose)
	local x = button(head, "X", Color3.fromRGB(235, 70, 70), { Size = UDim2.fromOffset(44, 44), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), TextSize = 26, ZIndex = 4 })
	x.Activated:Connect(onClose)
	Responsive.MinTap(x, onClose) -- 2026-12-16: 44 x 0.6 = 26 px on a phone; touch gets a 44 px+ tap zone
	return x
end
local function popIn(f, goalPos)
	local sc = Instance.new("UIScale"); sc.Scale = 0.6; sc.Parent = f
	f.Position = goalPos
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return sc
end

---------------------------------------------------------------- message banners (more obvious than the head text)
local bannerList = Instance.new("Frame")
bannerList.Name = "Banners"
bannerList.BackgroundTransparency = 1
bannerList.AnchorPoint = Vector2.new(0.5, 0)
bannerList.Position = UDim2.new(0.5, 0, 0, 34) -- 2026-12-16: from under the top bar now (was 92 from the screen top)
bannerList.Size = UDim2.fromOffset(620, 300)
bannerList.Parent = gui
local bl = Instance.new("UIListLayout")
bl.HorizontalAlignment = Enum.HorizontalAlignment.Center
bl.Padding = UDim.new(0, 8)
bl.SortOrder = Enum.SortOrder.LayoutOrder
bl.Parent = bannerList
local bannerN = 0
--[[ 2026-12-15 UI audit: the top message banners were a dark rounded box with yellow Fredoka text (and EVERY server
	notice played the "Fail" blip, good news too). Now a Stud toast: dark glass bar (black, thin white inner line, stroke
	tinted to its kind), a tilted stud chip overflowing the left edge with the message's real icon, white Montserrat
	Heavy text with a tinted outline + 2 px extrusion. Kind from the words: refusals ("Need ...", "... first!") are
	red with the fail blip, good news green with a pop, the rest gold. Emojis in the text become the chip icon. ]]
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local TextService = game:GetService("TextService")
local function asset(n: number) return "rbxassetid://" .. n end
local KINDS = {
	good = { panel = "green", ink = Color3.fromRGB(22, 40, 4), icon = asset(105103627769338) }, -- Golden Star
	bad = { panel = ColorSequence.new(Color3.fromRGB(255, 120, 120), Color3.fromRGB(214, 28, 52)), ink = Color3.fromRGB(46, 4, 12), icon = asset(113143163773771) }, -- Exclamation Mark
	info = { panel = "gold", ink = Color3.fromRGB(64, 34, 0), icon = asset(110199384922279) }, -- Info
}
local CHIP_ICON = {
	["👅"] = asset(85629782587939), ["💰"] = COIN_IMG, ["🪙"] = COIN_IMG, ["🍀"] = asset(83040598127035), ["🎁"] = asset(117389287600152),
	["⚡"] = asset(127328968787687), ["🧲"] = asset(97793803512411), ["🍯"] = asset(98355645005199), ["💥"] = asset(132160586991855),
	["📜"] = asset(135470165395528), ["🔒"] = asset(99673707827333), ["🌸"] = asset(134887518393689), ["🤝"] = asset(123551223225225),
	["📦"] = asset(83533863003498), ["🔨"] = asset(79800053259788), ["✅"] = asset(75340450258025), ["🏆"] = asset(85191169051998),
	["🍭"] = asset(78177763580385), ["🥚"] = asset(95204264322969), ["🏠"] = asset(113557408634141), ["⏰"] = asset(138525712797372),
}
local function bannerKind(text: string): string
	local low = string.lower(text)
	if low:find("sold for") or low:find("is open") or low:find("welcome") then return "good" end
	for _, w in { "^need ", "needs ", "need %d", "not ", "n't", "first!", "already", "full", "too ", "no pond", "come back", "keep playing", "wait", "only ", "locked", "unlock this" } do
		if low:find(w) then return "bad" end
	end
	if low:find("%+") or low:find("!") then return "good" end
	return "info"
end
local function stripEmoji(s: string): string
	s = s:gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", "")
	s = s:gsub("\226[\140-\159][\128-\191]", "") -- symbols / dingbats (U+2300-27FF)
	s = s:gsub("\239\184\143", "")
	s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
	return s
end
local function chipIcon(text: string, kind: string): string
	local ok, found = pcall(function()
		for _, cp in utf8.codes(text) do
			local id = CHIP_ICON[utf8.char(cp)]
			if id then return id end
		end
		return nil
	end)
	if ok and found then return found end
	local low = string.lower(text)
	if low:find("coin") then return COIN_IMG end
	if low:find("tongue") then return asset(85629782587939) end
	if low:find("luck") then return asset(83040598127035) end
	return KINDS[kind].icon
end
local TEXT_SIZE, MAX_TEXT_W = 26, 600
local function measure(text: string, maxW: number): Vector2
	local ok, v = pcall(function()
		local p = Instance.new("GetTextBoundsParams")
		p.Text = text
		p.Font = FONT
		p.Size = TEXT_SIZE
		p.Width = maxW
		return TextService:GetTextBoundsAsync(p)
	end)
	if ok and v then return v end
	return Vector2.new(math.min(maxW, #text * 15), TEXT_SIZE + 6)
end
-- draws one banner and returns how long it is on screen (Notify waits that long before the next message)
local function banner(text: string, color: Color3?, waiting: number?): number
	bannerN += 1
	for _, c in bannerList:GetChildren() do
		if c:IsA("Frame") and c.LayoutOrder < bannerN - 2 then c:Destroy() end -- 3 at most
	end
	local kind = bannerKind(text)
	local look = KINDS[kind]
	local words = stripEmoji(text)
	if words == "" then words = text end
	-- 2026-12-22 (owner: "check all ui on mobile"): phones: banners sit under the top rows, clear of the counters, POND and YOINK
	local area, us = Responsive.BannerArea(), uiScale.Scale
	if area then bannerList.Position = UDim2.fromOffset((area.Min.X + area.Max.X) / 2 / us, area.Min.Y / us) end
	local tb = measure(words, if area then math.min(MAX_TEXT_W, area.Width / us - 100) else MAX_TEXT_W)
	local w, h = math.ceil(tb.X) + 4, math.ceil(tb.Y) + 2
	local f = Instance.new("Frame")
	f.Name = "Banniere"
	f.LayoutOrder = bannerN
	f.Size = UDim2.fromOffset(w + 92, math.max(58, h + 22))
	f.BackgroundColor3 = Color3.fromRGB(8, 12, 14)
	f.BackgroundTransparency = 0.28
	f.BorderSizePixel = 0
	corner(f, 6)
	local st = stroke(f, look.ink, 3)
	st.Transparency = 0.1
	local inner = Instance.new("Frame")
	inner.Name = "Lisere"
	inner.BackgroundTransparency = 1
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.new(1, -6, 1, -6)
	corner(inner, 4)
	local ist = Instance.new("UIStroke"); ist.Color = Color3.new(1, 1, 1); ist.Thickness = 1.2; ist.Transparency = 0.72; ist.Parent = inner
	inner.Parent = f
	-- the colored stud chip with the icon, tilted and overflowing the left edge
	local chip = UI.StudPanel(f, { Name = "Pastille", Size = UDim2.fromOffset(60, 60), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 22, 0.5, 0), Gradient = look.panel, ZIndex = 3 })
	chip.Rotation = -8
	local chipStroke = chip:FindFirstChildOfClass("UIStroke")
	if chipStroke then chipStroke.Color = look.ink end
	local ic = Instance.new("ImageLabel")
	ic.Name = "Icone"
	ic.BackgroundTransparency = 1
	ic.Image = chipIcon(text, kind)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.Size = UDim2.fromOffset(48, 48)
	ic.Rotation = 4
	ic.ZIndex = 6
	ic.Parent = chip
	-- white extruded text (UI.ShadowText: dark copy 2 px below), outline tinted to the kind
	UI.ShadowText(f, words, { TextSize = TEXT_SIZE, Font = "Heavy", Stroke = look.ink, Thickness = 2.6,
		AlignX = Enum.TextXAlignment.Left, AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(w, h),
		Position = UDim2.new(0, 66, 0.5, 1), ZIndex = 7 })
	for _, d in f:GetDescendants() do
		if d:IsA("TextLabel") then d.TextWrapped = true; d:SetAttribute("KeepEmoji", true) end
	end
	f.Parent = bannerList
	local sc = Instance.new("UIScale"); sc.Scale = 0.55; sc.Parent = f
	TweenService:Create(sc, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	local cs = Instance.new("UIScale"); cs.Scale = 0.3; cs.Parent = chip
	TweenService:Create(cs, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	local stay = 2.6 + #words / 40
	if (waiting or 0) >= 2 then stay = math.max(1.8, stay * 0.65) end -- a long queue (after a catch): a bit quicker each
	task.delay(stay, function()
		if not f.Parent then return end
		TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.4 }):Play()
		task.delay(0.2, f.Destroy, f)
	end)
	return stay + 0.22
end
Notify.SetBannerRenderer(banner)
-- 2026-12-15 (owner: "make it so the you can now buy notifications cant pop up doing animations or captures"): banners
-- already on screen when a scene starts (tongue out, tug, hatch, gym camera, grapple / rock slide, unlock show) hide
-- until it's over; new ones wait in Notify's queue anyway
Notify.HoldChanged:Connect(function(on) bannerList.Visible = not on end)
bannerList.Visible = not Notify.Held()
-- the "Fail" blip (was played by MovementClient the moment the Notice arrived) now plays when the banner shows;
-- 2026-12-15: only for refusals, good news pops
remotes:WaitForChild("Notice").OnClientEvent:Connect(function(text)
	if type(text) == "string" and text ~= "" then
		Notify.Push(text, nil, { sound = if bannerKind(text) == "bad" then "Fail" else "Pop" })
	end
end)
local bannerEvent = Instance.new("BindableEvent") -- other client scripts: ReplicatedStorage.ShowBanner:Fire(text, color)
bannerEvent.Name = "ShowBanner"
bannerEvent.Parent = ReplicatedStorage
bannerEvent.Event:Connect(function(text, color) Notify.Push(text, color) end)

---------------------------------------------------------------- Welcome Back (offline earnings)
local function clockText(sec)
	sec = math.floor(sec)
	local h, m = sec // 3600, (sec % 3600) // 60
	if h > 0 then return ("%dh %dm"):format(h, m) end
	return ("%dm"):format(math.max(m, 1))
end
local welcomeFrame = nil -- session 35: the "UNLOCKED!" drop-down waits until Welcome Back is closed
local function welcomeBack(earned, away)
	local f, head = window(460, 330, "WELCOME BACK!", "🌙")
	welcomeFrame = f
	local close
	local function shut()
		if not f.Parent then return end
		TweenService:Create(f.UIScale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.7 }):Play()
		task.delay(0.15, f.Destroy, f)
	end
	closeX(head, shut)
	label(f, "While you were away your critters earned", 22, Color3.fromRGB(220, 210, 245), { Size = UDim2.new(1, -40, 0, 54), Position = UDim2.fromOffset(20, 70) })
	-- coin picture + amount, centred together (the 🪙 emoji doesn't draw)
	local amt = Instance.new("Frame")
	amt.BackgroundTransparency = 1
	amt.Size = UDim2.new(1, -40, 0, 80)
	amt.Position = UDim2.fromOffset(20, 120)
	local al = Instance.new("UIListLayout"); al.FillDirection = Enum.FillDirection.Horizontal; al.HorizontalAlignment = Enum.HorizontalAlignment.Center; al.VerticalAlignment = Enum.VerticalAlignment.Center; al.Padding = UDim.new(0, 10); al.SortOrder = Enum.SortOrder.LayoutOrder; al.Parent = amt
	local ci = Instance.new("ImageLabel"); ci.BackgroundTransparency = 1; ci.Image = "rbxassetid://81781760189273"; ci.Size = UDim2.fromOffset(60, 60); ci.LayoutOrder = 1; ci.Parent = amt
	label(amt, Econ.Short(earned), 64, GOLD, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), TextWrapped = false, LayoutOrder = 2 })
	amt.Parent = f
	label(f, "Away for " .. clockText(away), 22, Color3.fromRGB(190, 180, 220), { Size = UDim2.new(1, -40, 0, 30), Position = UDim2.fromOffset(20, 200) })
	close = button(f, "CLAIM", GREEN, { Size = UDim2.fromOffset(220, 58), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), TextSize = 32 })
	close.Activated:Connect(function() sound(CASH, 0.6); shut() end)
	Responsive.MinTap(close, function() sound(CASH, 0.6); shut() end)
	f.Parent = gui
	popIn(f, UDim2.fromScale(0.5, 0.5))
	sound(POP, 0.6)
end
-- 2026-12-22 (Bug 98): never over a scene. It waits for the scene to end, and one that is already open hides while a
-- scene (island unlock show, egg, tug, gym) has the screen, then comes back
Notify.HoldChanged:Connect(function(on)
	if welcomeFrame and welcomeFrame.Parent then welcomeFrame.Visible = not on end
end)
local function checkOffline()
	while Notify.Held() do task.wait(0.25) end
	local earned = player:GetAttribute("OfflineEarned")
	if type(earned) == "number" and earned > 0 then
		player:SetAttribute("OfflineEarned", nil)
		welcomeBack(earned, player:GetAttribute("OfflineAway") or 0)
	end
end
player:GetAttributeChangedSignal("OfflineEarned"):Connect(function() task.delay(1.5, checkOffline) end)
task.delay(3, checkOffline)

---------------------------------------------------------------- "YOU CAN NOW BUY" drop-down
local dropOpen = nil
local function openMenu(name)
	local m = pg:FindFirstChild(name)
	local b = m and m:FindFirstChild("Basculer")
	if b then b:Fire(true) end
end
-- 2026-12-23 (owner: "shrink the unlock message and make it wider for mobile and place it in the top right"): phones get a
-- slim strip, 250 x 36 px, under POND / weather and left of the gear, clear of GRAPPLE and YOINK
local function slimCard(icon, name, price, onBuy)
	local us = uiScale.Scale
	local function rect(guiName, child)
		local g = pg:FindFirstChild(guiName)
		local o = g and g:FindFirstChild(child, true)
		return if o and o:IsA("GuiObject") and o.Visible and o.AbsoluteSize.X > 0 then Responsive.RectOf(o) else nil
	end
	local safe = Responsive.SafeArea()
	local gear, weather = rect("HudRight", "Settings"), rect("HudEvent", "Evenement")
	local right = (if gear then gear.Min.X else safe.Max.X) - 8
	local top = (if weather then weather.Max.Y else safe.Min.Y) + 6
	local f = Instance.new("Frame")
	f.Name = "Debloque"
	f.AnchorPoint = Vector2.new(1, 0)
	f.Size = UDim2.fromOffset(417, 60)
	f.BackgroundColor3 = BODY
	f.BackgroundTransparency = 0.05
	corner(f, 14)
	stroke(f, PURPLE, 3)
	local fit = Instance.new("UIScale")
	fit.Scale = 36 / 60 / us
	fit.Parent = f
	local gp = gui.AbsolutePosition
	local home = UDim2.fromOffset((right - gp.X) / us, (top - gp.Y) / us)
	local away = UDim2.fromOffset(home.X.Offset, -260)
	local function shut()
		if not f.Parent then return end
		TweenService:Create(f, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = away }):Play()
		task.delay(0.26, f.Destroy, f)
		if dropOpen == f then dropOpen = nil end
	end
	local function take() onBuy(); shut() end
	local L = Enum.TextXAlignment.Left
	label(f, icon, 34, Color3.new(1, 1, 1), { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(8, 5) })
	label(f, "UNLOCKED!", 18, GOLD, { Size = UDim2.fromOffset(110, 22), Position = UDim2.fromOffset(62, 4), TextXAlignment = L })
	local coin = Instance.new("ImageLabel")
	coin.BackgroundTransparency = 1
	coin.Image = COIN_IMG
	coin.Size = UDim2.fromOffset(20, 20)
	coin.Position = UDim2.fromOffset(176, 5)
	coin.Parent = f
	label(f, price, 18, Color3.new(1, 1, 1), { Size = UDim2.fromOffset(58, 22), Position = UDim2.fromOffset(200, 4), TextXAlignment = L })
	label(f, name, 24, Color3.new(1, 1, 1), { Size = UDim2.fromOffset(196, 25), Position = UDim2.fromOffset(62, 26), TextXAlignment = L, TextScaled = true })
	local buy = button(f, "BUY", GREEN, { Size = UDim2.fromOffset(94, 40), Position = UDim2.fromOffset(264, 7), TextSize = 25 })
	buy.Activated:Connect(take)
	Responsive.MinTap(buy, take, 40)
	local x = button(f, "X", Color3.fromRGB(235, 70, 70), { Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(370, 8), TextSize = 22 })
	x.Activated:Connect(shut)
	Responsive.MinTap(x, shut, 32)
	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = PURPLE
	bar.Position = UDim2.new(0, 14, 1, -6)
	bar.Size = UDim2.new(1, -28, 0, 4)
	corner(bar, 2)
	bar.Parent = f
	f.Position = away
	f.Parent = gui
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = home }):Play()
	TweenService:Create(bar, TweenInfo.new(7, Enum.EasingStyle.Linear), { Size = UDim2.fromOffset(0, 4) }):Play()
	sound(POP, 0.7)
	task.delay(7, shut)
	return f
end
local function dropdown(icon, name, price, onBuy)
	if dropOpen then dropOpen:Destroy() end
	if Responsive.IsPhone() then
		dropOpen = slimCard(icon, name, price, onBuy)
		return dropOpen
	end
	local f, head = window(400, 206, "UNLOCKED!", "🔓")
	dropOpen = f
	f.AnchorPoint = Vector2.new(0.5, 0)
	local home, away = UDim2.new(0.5, 0, 0, 12), UDim2.new(0.5, 0, 0, -260)
	local function shut()
		if not f.Parent then return end
		TweenService:Create(f, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = away }):Play()
		task.delay(0.26, f.Destroy, f)
		if dropOpen == f then dropOpen = nil end
	end
	closeX(head, shut)
	local tile = Instance.new("Frame")
	tile.Size = UDim2.fromOffset(92, 92)
	tile.Position = UDim2.fromOffset(16, 70)
	tile.BackgroundColor3 = Color3.fromRGB(60, 50, 90)
	corner(tile, 14)
	stroke(tile, GOLD, 3)
	tile.Parent = f
	label(tile, icon, 56, Color3.new(1, 1, 1), { Size = UDim2.fromScale(1, 1) })
	label(f, "YOU CAN NOW BUY", 18, Color3.fromRGB(200, 180, 255), { Size = UDim2.fromOffset(270, 22), Position = UDim2.fromOffset(120, 68), TextXAlignment = Enum.TextXAlignment.Left })
	label(f, name, 28, Color3.new(1, 1, 1), { Size = UDim2.fromOffset(266, 32), Position = UDim2.fromOffset(120, 89), TextXAlignment = Enum.TextXAlignment.Left, TextScaled = true })
	local pc = Instance.new("ImageLabel"); pc.BackgroundTransparency = 1; pc.Image = "rbxassetid://81781760189273"; pc.Size = UDim2.fromOffset(26, 26); pc.Position = UDim2.fromOffset(120, 138); pc.Parent = f
	label(f, price, 22, GOLD, { Size = UDim2.fromOffset(120, 30), Position = UDim2.fromOffset(152, 136), TextXAlignment = Enum.TextXAlignment.Left })
	local buy = button(f, "BUY", GREEN, { Size = UDim2.fromOffset(110, 46), Position = UDim2.fromOffset(276, 128), TextSize = 28 })
	buy.Activated:Connect(function() onBuy(); shut() end)
	Responsive.MinTap(buy, function() onBuy(); shut() end) -- 2026-12-16: 46 x 0.6 = 28 px on a phone
	-- timer bar
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, -32, 0, 8)
	bar.Position = UDim2.new(0, 16, 1, -18)
	bar.BackgroundColor3 = Color3.fromRGB(20, 16, 30)
	corner(bar, 4)
	bar.Parent = f
	local fillBar = Instance.new("Frame")
	fillBar.Size = UDim2.fromScale(1, 1)
	fillBar.BackgroundColor3 = PURPLE
	corner(fillBar, 4)
	fillBar.Parent = bar
	f.Position = away
	f.Parent = gui
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = home }):Play()
	TweenService:Create(fillBar, TweenInfo.new(7, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
	sound(POP, 0.7)
	task.delay(7, shut)
	return f
end
-- 2026-12-15: queued in Notify; it shows when its turn comes and holds the queue until it slides away
-- (checkUpgrades only queues it once Welcome Back is closed, so an open Welcome Back never blocks the banners)
-- 2026-12-15: if a scene starts while it is open (you yoink, grapple...), it slides away at once and queues again,
-- so it shows in full after the scene instead of sitting on top of it
local function queueDropdown(key, icon, name, price, onBuy)
	Notify.PushShow(function()
		local f = dropdown(icon, name, price, onBuy)
		local t0 = os.clock()
		local bumped = false
		while f.Parent and os.clock() - t0 < 8 do
			if Notify.Held() then
				bumped = true
				f:Destroy()
				break
			end
			task.wait(0.05)
		end
		if dropOpen == f then dropOpen = nil end
		if bumped then task.defer(queueDropdown, key, icon, name, price, onBuy) end
		return nil
	end, "Upgrade:" .. key)
end

local function sizeIndex(snap)
	for i, s in P.Sizes do if s.Name == (snap.Pond and snap.Pond.Size) then return i end end
	return 1
end
-- what a big upgrade costs right now (nil = nothing to buy / maxed)
local function candidates(snap)
	local list = {}
	local si = sizeIndex(snap)
	local nextSize = P.Sizes[si + 1]
	if nextSize then
		table.insert(list, { key = "Size" .. si, icon = "🏠", name = nextSize.Name, price = Econ.Short(nextSize.Cost),
			ok = snap.Coins >= nextSize.Cost, buy = function() remotes.PondBuy:FireServer("Size") end })
	end
	local slots = snap.Pond and snap.Pond.Slots or 0
	if slots < P.MAX_SLOTS and slots < P.Sizes[si].MaxSlots then
		local cost = Econ.SlotUpgradeCost(slots)
		table.insert(list, { key = "Slots" .. slots, icon = "🐾", name = ("Pond Slots %d > %d"):format(slots, slots + P.SLOTS_PER_UPGRADE), price = Econ.Short(cost),
			ok = snap.Coins >= cost, buy = function() remotes.PondBuy:FireServer("Slots") end })
	end
	local ei = Econ.EvolutionIndex(snap.Evolution)
	local nextEvo = Econ.Evolutions[ei + 1]
	if nextEvo and nextEvo.Coins > 0 then
		table.insert(list, { key = "Evo" .. ei, icon = "🐸", name = "Evolve: " .. nextEvo.Name, price = Econ.Short(nextEvo.Coins),
			ok = snap.Coins >= nextEvo.Coins and (snap.Tongue or 0) >= nextEvo.Tongue, buy = function() openMenu("MenuEvolve") end })
	end
	return list
end
-- session 30: pops every time a new big upgrade becomes buyable (also right after you join if you can
-- already afford one), one at a time, each upgrade once
local shown = {}
local readyAt = os.clock() + 6 -- let the Welcome Back window go first
local function checkUpgrades(snap)
	if not snap or not snap.Coins or os.clock() < readyAt or dropOpen then return end
	if welcomeFrame and welcomeFrame.Parent then return end -- after Welcome Back is closed (checked again every 3 s)
	if (snap.Tutorial or 99) <= 7 then return end
	for _, c in candidates(snap) do
		if c.ok and not shown[c.key] then
			shown[c.key] = true
			queueDropdown(c.key, c.icon, c.name, c.price, c.buy)
			return
		end
	end
end
ClientData.Changed:Connect(checkUpgrades)
task.spawn(function()
	while true do
		task.wait(3)
		checkUpgrades(ClientData.Get())
	end
end)

---------------------------------------------------------------- POND teleport button
-- 2026-12-16 (owner: "make the pond and the next weather thing be the same style as all the other buttons"): a StudUI
-- stud button (blue = navigation, house icon) with the HudButtons feel, same size rule as the weather button
-- (HudButtons.HudScale(POND_SIZE), set through the BaseScale attribute because this gui has its own UIScale).
-- Desktop: right above the weather button, right edges lined up. Phones (weather moved to the top-right by
-- UIController): left of the weather button on the same row, so the bottom-right stays free for Jump / YOINK.
-- Still named TeleportPond, right under Popups (CatchCinema hides it by that name during catches).
local POND_BIGGER = 1.15 -- 2026-12-22 (owner: "make the pond and place best buttons slightly bigger")
local POND_SIZE = 0.65 * POND_BIGGER -- (0.65 = HudEvent's HudSize)
local home = UI.Button(gui, { Name = "TeleportPond", Theme = "blue", Size = Vector2.new(170, 64), AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -110), Text = "POND", TextSize = 30, Icon = "rbxassetid://113557408634141", IconSize = 0.92 }) -- Green House 1st Outline
-- 2026-12-16 (UI audit): on touch POND is at least 46 px tall and is lifted clear of Roblox's Jump button / the
-- thumbstick if it would reach them (UIResponsive.KeepClear moves by offset, and this gui's UIScale multiplies offsets)
local function touchFloor(baseScale: number, s: number): number
	return if Responsive.IsTouch() then math.max(baseScale, 46 / 64 * Responsive.HudShrink() / s) else baseScale
end
local function keepHomeClear(s: number)
	local lift = Responsive.KeepClear(home)
	if lift > 0 then home.Position -= UDim2.fromOffset(0, math.round(lift / s - lift)) end
end
local function placeHome()
	local s = math.max(uiScale.Scale, 0.01)
	local hudEvent = pg:FindFirstChild("HudEvent")
	local ev = hudEvent and hudEvent:FindFirstChild("Evenement")
	if not (ev and ev:IsA("GuiObject") and ev.AbsoluteSize.X > 0) then
		home:SetAttribute("BaseScale", touchFloor(Hud.HudScale(POND_SIZE) / s, s))
		keepHomeClear(s)
		return
	end
	local gp, gs = gui.AbsolutePosition, gui.AbsoluteSize
	local ep, es = ev.AbsolutePosition, ev.AbsoluteSize
	local gap = 10
	if ev.AnchorPoint.Y < 0.5 then
		-- phones: same row, to the left of the weather button, and just as tall (at least 44 px to tap)
		-- (POND_BIGGER was asked for on PC; on a phone it made POND 148 x 56, a third taller than its neighbours)
		home:SetAttribute("BaseScale", touchFloor(es.Y / 64 / s, s))
		home.AnchorPoint = Vector2.new(1, 0.5)
		home.Position = UDim2.new(1, -(gp.X + gs.X - ep.X + gap) / s, 0, (ep.Y + es.Y / 2 - gp.Y) / s)
	else
		-- desktop / tablet: on top of the weather button, right edges lined up
		home:SetAttribute("BaseScale", touchFloor(Hud.HudScale(POND_SIZE) / s, s))
		home.AnchorPoint = Vector2.new(1, 1)
		home.Position = UDim2.new(1, -(gp.X + gs.X - ep.X - es.X) / s, 0, (ep.Y - gap - gp.Y) / s)
	end
	keepHomeClear(s)
end
-- the button's own size is offset px x BaseScale x the gui UIScale: its anchor point stays on the spot placed above
task.spawn(function()
	while true do
		pcall(placeHome)
		task.wait(0.5)
	end
end)
local lastTp = 0
local function goHome()
	if os.clock() - lastTp < 2 then return end
	local i = player:GetAttribute("Pond")
	local pond = i and workspace.Map:FindFirstChild("PlayerPonds") and workspace.Map.PlayerPonds:FindFirstChild("Pond_" .. i)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (pond and root) then return Notify.Push("No pond yet, wait a second!", Color3.fromRGB(255, 200, 220)) end
	lastTp = os.clock()
	local anchor = pond:FindFirstChild("IncomeAnchor")
	local c = if anchor then anchor.Position else pond:GetPivot().Position
	-- land on the path side of the pond (towards the middle of the map), facing it
	-- 2026-12-15: the middle is the plaza (the start area moved 40 studs north), not the origin
	local plaza = workspace.Map:FindFirstChild("Hub") and workspace.Map.Hub:FindFirstChild("SpawnPlaza")
	local mid = if plaza then plaza:GetPivot().Position else Vector3.zero
	local flat = Vector3.new(c.X - mid.X, 0, c.Z - mid.Z)
	local toward = if flat.Magnitude > 0 then -flat.Unit else Vector3.new(0, 0, 1)
	local spot = c + toward * 20
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(spot + Vector3.new(0, 80, 0), Vector3.new(0, -200, 0), params)
	local y = if hit then hit.Position.Y + 4 else c.Y + 5
	root.AssemblyLinearVelocity = Vector3.zero
	player.Character:PivotTo(CFrame.lookAt(Vector3.new(spot.X, y, spot.Z), Vector3.new(c.X, y, c.Z)))
	sound(POP, 0.5)
end
Hud.Bind(home, { onActivated = goHome })
Responsive.MinTap(home, goHome) -- 2026-12-23: 36 px tall on a phone, still 44 px to tap

---------------------------------------------------------------- money pill in shop menus
local SHOPS = {
	MenuShop = { "Coins" }, MenuPondBuilder = { "Coins" }, MenuEvolve = { "Coins", "Tongue" },
	MenuWagon = { "Coins" }, MenuTongueTailor = { "Coins" }, MenuCoachCricket = { "Coins" },
	MenuLollipopGym = { "Coins", "Tongue" }, MenuCritters = { "Coins" }, -- 2026-12-15: lollipops cost coins and train tongue
}
local ICON = { Tongue = "👅" } -- Coins use the real coin picture (the 🪙 emoji doesn't draw)
-- (COIN_IMG is defined near the top: the banners use it too)
local pills = {}
for name, kinds in SHOPS do
	task.spawn(function()
		local m = pg:WaitForChild(name, 30)
		local fen = m and m:WaitForChild("Fenetre", 10)
		if not fen then return end
		local pill = Instance.new("Frame")
		pill.Name = "Argent"
		pill.AnchorPoint = Vector2.new(0.5, 1)
		pill.Position = UDim2.new(0.5, 0, 0, -6)
		pill.AutomaticSize = Enum.AutomaticSize.X
		pill.Size = UDim2.fromOffset(0, 40)
		pill.BackgroundColor3 = BODY
		pill.BackgroundTransparency = 0.1
		pill.ZIndex = 30
		corner(pill, 20)
		stroke(pill, GOLD, 3)
		local pad = Instance.new("UIPadding"); pad.PaddingLeft = UDim.new(0, 18); pad.PaddingRight = UDim.new(0, 18); pad.Parent = pill
		local row = Instance.new("UIListLayout")
		row.FillDirection = Enum.FillDirection.Horizontal
		row.VerticalAlignment = Enum.VerticalAlignment.Center
		row.Padding = UDim.new(0, 8)
		row.SortOrder = Enum.SortOrder.LayoutOrder
		row.Parent = pill
		label(pill, "You have", 24, Color3.new(1, 1, 1), { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), ZIndex = 31, TextWrapped = false, LayoutOrder = 0 })
		local amounts = {}
		for i, k in kinds do
			-- v162k (owner: "say and if a menu has both ... and coins"): "You have 🪙 12K and 👅 7.6M studs"
			if i > 1 then
				label(pill, "and", 24, Color3.new(1, 1, 1), { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), ZIndex = 31, TextWrapped = false, LayoutOrder = i * 3 - 2 + 10 })
			end
			if k == "Coins" or k == "Tongue" then
				local img = Instance.new("ImageLabel")
				img.BackgroundTransparency = 1
				-- v163i (owner: "specify what the 7.6mill is of, maybe add logo or word"): the tongue gets its picture too
				-- (the 👅 emoji alone drew nothing) and the word "studs" after its amount
				img.Image = if k == "Tongue" then "rbxassetid://85629782587939" else COIN_IMG
				img.Size = UDim2.fromOffset(28, 28)
				img.ZIndex = 31
				img.LayoutOrder = i * 3 - 1 + 10
				img.Parent = pill
			else
				label(pill, ICON[k], 24, Color3.new(1, 1, 1), { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), ZIndex = 31, TextWrapped = false, LayoutOrder = i * 3 - 1 + 10 })
			end
			amounts[k] = label(pill, "", 24, Color3.new(1, 1, 1), { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), ZIndex = 31, TextWrapped = false, LayoutOrder = i * 3 + 10 })
		end
		pill.Parent = fen
		pills[name] = { amounts = amounts, kinds = kinds }
	end)
end
local function paintPills(snap)
	if not snap then return end
	for _, p in pills do
		for _, k in p.kinds do
			-- v162j (owner: "indicate what the number at the top is"): the amount is named
			-- v163i (owner: "get rid of the space between the 5.9b and the and"): no trailing spaces; tongue says "studs"
			-- 2026-12-17 (Normal Player playtest): one name for one resource: "Tongue", like the HUD and Grandpa (was "studs")
			p.amounts[k].Text = Econ.Short(math.floor(snap[k] or 0)) .. (if k == "Tongue" then " Tongue" else "")
		end
	end
end
ClientData.Changed:Connect(paintPills)
task.spawn(function() task.wait(2); paintPills(ClientData.Get()) end)

---------------------------------------------------------------- Starter Pack popup (2026-12-17 playtests)
-- It popped 8 s after the tutorial's last menu (Kid / Normal Player: "asked for Robux before I've had one free minute"),
-- and was lost if you were on the gym pad then (Speedrunner #8). Now it opens once per session, only when:
--   - the tutorial is done, the pack is still on offer (72 h from your first join) and not bought,
--   - you have played ~10 minutes since your first join (first session), or it's a later session (1 min in),
--   - nothing else owns the screen: no menu, no catch / gym / island show (Notify holds), no Welcome Back, no
--     training screen and no Travel window. Until then it waits (checked every 2 s), so it is never lost.
do
	local PACK_HOURS = 72
	local FIRST_PLAY = 10 * 60
	local sessionStart = os.clock()
	local shownThisSession = false
	local function screenFree(): boolean
		if Notify.Held() then return false end
		if welcomeFrame and welcomeFrame.Parent then return false end
		for _, g in pg:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled then
				if g.Name == "GymTraining" or g.Name == "PortalPicker" or g.Name == "CatchCinema" then return false end
				if string.sub(g.Name, 1, 4) == "Menu" then
					local f = g:FindFirstChild("Fenetre")
					if f and f:IsA("GuiObject") and f.Visible then return false end
				end
			end
		end
		return true
	end
	task.spawn(function()
		while not shownThisSession do
			task.wait(2)
			local snap = ClientData.Get()
			if snap and (snap.Tutorial or 0) >= 8 and not (snap.Purchases and snap.Purchases.StarterPondPack) then
				local now = ClientData.ServerNow()
				local first = snap.FirstJoin or now
				local onOffer = now < first + PACK_HOURS * 3600
				local played = os.clock() - sessionStart
				-- joined before this session started (by more than a minute) = a later session
				local laterSession = first < now - played - 60
				local due = if laterSession then played >= 60 else (now - first) >= FIRST_PLAY
				if not onOffer then break end
				if due and screenFree() then
					local pack = pg:FindFirstChild("MenuStarterPack")
					local toggle = pack and pack:FindFirstChild("Basculer")
					if toggle and toggle:IsA("BindableEvent") then
						shownThisSession = true
						toggle:Fire(true)
					end
				end
			end
		end
	end)
end
