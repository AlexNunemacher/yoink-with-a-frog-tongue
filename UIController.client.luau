--[[
	UIController (StarterPlayerScripts, LocalScript)
	Wires every Stud UI ScreenGui to StudMotion and fills it from the player's real data (ClientData).
	Phase 2: MockData is gone; values come from the server (DataService -> Remotes.DataChanged).

	Studio-only test keys (never active in a live server):
	  Z = catch reveal   X = reward banner   C = tutorial dialogue   V = tug meter   N = perfect ring
	  (R/T/G/L are avoided: Roblox uses them in its own menus.)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Hud = require(ReplicatedStorage:WaitForChild("HudButtons")) -- 2026-12-16: one feel for every HUD button
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 2026-12-16: safe areas, 44 px taps

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
-- ScreenGuis copy in after this script starts: wait for every one
for _, g in game:GetService("StarterGui"):GetChildren() do
	if g:IsA("ScreenGui") then pg:WaitForChild(g.Name) end
end

local STARTER_PACK_HOURS = 72
local DAILY_COOLDOWN = 20 * 3600 -- a new lily pad every 20 h (forgiving for kids' schedules)
local FLY_STORM_EVERY = 4 * 3600

-- tutorial objectives (UI Spec §8); index = last finished step + 1
local OBJECTIVES = {
	{ "CATCH A RARE CRITTER!", 1 }, { "YOINK A BUG!", 1 }, { "YOINK 5 MORE!", 5 }, { "PLACE IT IN YOUR POND!", 1 },
	{ "BUY A LOLLIPOP!", 1 }, { "LICK FOR TONGUE!", 1 }, { "VISIT GRANDPA TOAD", 1 }, { "REACH 250 👅 TO OPEN THE GARDEN", 250 },
}

local function fmt(n: number): string
	local s = tostring(math.floor(n))
	local k
	repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
	return s
end
local EconShort = require(ReplicatedStorage:WaitForChild("EconomyConfig")).Short
local function setText(label: Instance?, text: string)
	if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then label.Text = text end
end
local function pillText(pill: Instance?, rich: string)
	if not pill then return end
	local t = pill:FindFirstChildWhichIsA("TextLabel", true)
	if t then t.Text = rich end
end

---------------------------------------------------------------- screen scaling for the HUD
-- phones/tablets: HUD a bit bigger (fingers need ~44 px targets) and moved off the thumbstick / Jump button
local TOUCH = Responsive.IsTouch() -- 2026-12-17: same test as UIResponsive (Studio DevForceTouch too)
local TOUCH_BOOST = 1.3
local camera = workspace.CurrentCamera
-- 2026-12-16: the HUD button guis keep clear of the Roblox top bar and notches (CoreUISafeInsets, was DeviceSafeInsets).
-- 2026-12-16 (UI audit): Tongue / Coins (HudStats) too, and IgnoreGuiInset off (with it on, CoreUISafeInsets acts
-- like DeviceSafeInsets and the touch layout's top rows sat in the top bar row, under the Roblox buttons)
for _, n in { "HudLeft", "HudRight", "HudEvent", "HudStats" } do
	local g = pg:FindFirstChild(n)
	if g and g:IsA("ScreenGui") then Responsive.MakeSafe(g) end
end
-- touch: the smallest scale at which a root's smallest button is still 46 px tall (tiny phones, short side < 330 px)
local TOUCH_MIN = { ["HudEvent.Evenement"] = 46 / 84, ["HudLeft.Panneau"] = 46 / 106, ["HudRight.Panneau"] = 46 / 84 }
-- phones: the weather button a little bigger (0.65 -> 0.72) so it is at least 44 px tall to tap (POND matches its height)
if TOUCH then
	local ws = pg.HudEvent:FindFirstChild("WindowScale", true)
	if ws then ws:SetAttribute("HudSize", 0.72) end
end
-- 2026-12-23 (owner: "the ui is cluttered still, shrink the buttons besides yoink and grapple"): phones only; HudMobile (YOINK) is
-- not in the list. The counters and hotbar shrink a little less so their words stay readable
local SHRINK = { HudLeft = Responsive.HudShrink(), HudRight = Responsive.HudShrink(), HudEvent = Responsive.HudShrink(),
	HudStats = if Responsive.IsPhone() then 0.85 else 1, Hotbar = if Responsive.IsPhone() then 0.85 else 1 }
for _, gui in pg:GetChildren() do
	if gui:IsA("ScreenGui") and not gui.Name:match("^Menu") then
		for _, d in gui:GetDescendants() do
			if d:IsA("UIScale") and d.Name == "WindowScale" and d:GetAttribute("HudSize") then
				local size = d:GetAttribute("HudSize")
				local function apply()
					local screen = Motion.ScreenScale()
					-- the boost is for phones only; tablets are already big enough
					d.Scale = size * screen * (if TOUCH and screen < 0.8 then TOUCH_BOOST else 1)
					local floor = TOUCH and d.Parent and d.Parent.Parent and TOUCH_MIN[d.Parent.Parent.Name .. "." .. d.Parent.Name]
					if floor then d.Scale = math.max(d.Scale, floor) end
					d.Scale *= SHRINK[gui.Name] or 1
				end
				apply()
				camera:GetPropertyChangedSignal("ViewportSize"):Connect(apply)
			end
		end
	end
end
if TOUCH then
	-- Tongue / Coins: at the top (the thumbstick owns bottom-left), placed with the left menu buttons below
	-- (2026-12-16: in the safe area now, see "touch layout of the left side" further down)
	-- Weather button: top-right (Jump owns bottom-right)
	local event = pg.HudEvent:FindFirstChild("Evenement")
	if event then
		event.AnchorPoint = Vector2.new(1, 0)
		event.Position = UDim2.new(1, -10, 0, 10)
	end
end

---------------------------------------------------------------- menus
local menus = {}
for _, gui in pg:GetChildren() do
	if gui:IsA("ScreenGui") and gui.Name:match("^Menu") and gui:FindFirstChild("Fenetre") then
		local fenetre = gui.Fenetre
		local sons = gui:FindFirstChild("Sons")
		local sounds = sons and Motion.CreateSounds(sons)
		menus[gui.Name] = Motion.Window(gui, fenetre)
		Motion.SpinSunbursts(fenetre, 20)
		local icon = fenetre.Entete:FindFirstChild("Icone")
		if icon then Motion.Sway(icon, 3, 1.6) end
		for _, d in fenetre:GetDescendants() do
			if d:IsA("ImageButton") and d:FindFirstChild("ButtonScale") and d.Name ~= "Fermer" then
				Motion.BindButton(d, if d:FindFirstChild("Face") then 1.05 else 1.06, sounds)
			end
		end
		-- Robux buttons are wired by ShopUI (Phase 9)
	end
end
local function open(name: string)
	local m = menus[name]
	if m then m.Toggle() end
end
-- 2026-12-17 (Speedrunner playtest): a HUD button toggles its menu (open -> a second press closes it), and Esc closes
-- the open menu on PC (StudMotion.Window listens for Escape / gamepad B). Roblox's own menu takes Esc on some clients
-- before the game sees it, so opening Roblox's menu closes ours too.
game:GetService("GuiService").MenuOpened:Connect(function()
	for _, m in menus do
		if m.IsOpen then m.Close() end
	end
end)

---------------------------------------------------------------- HUD buttons
local hudSounds
do
	local sons = pg.HudLeft:FindFirstChild("Sons")
	hudSounds = sons and Motion.CreateSounds(sons)
end
-- 2026-12-16: HudButtons.Bind = hover grow + icon tilt + face light, lip press on pointer-down, Back-Out bounce
local function bindHud(btn: Instance?, menuName: string)
	if btn and btn:IsA("GuiButton") then
		Hud.Bind(btn, { sounds = hudSounds, onActivated = function() open(menuName) end })
	end
end
local left = pg.HudLeft.Panneau
bindHud(left:FindFirstChild("DailyStreak"), "MenuDaily")
bindHud(left:FindFirstChild("Shop"), "MenuShop")
bindHud(left:FindFirstChild("Frogedex"), "MenuFrogedex")
bindHud(left:FindFirstChild("Evolve"), "MenuEvolve")
-- session 33: Evolve (rebirth) sits next to Shop; Frogedex and the new Quests button go under them
do
	local shopBtn, evo, dex = left:FindFirstChild("Shop"), left:FindFirstChild("Evolve"), left:FindFirstChild("Frogedex")
	if shopBtn and evo and dex then
		evo.Visible = true
		evo.Position = dex.Position -- the spot right of Shop
		dex.Position = UDim2.new(shopBtn.Position.X.Scale, shopBtn.Position.X.Offset, shopBtn.Position.Y.Scale, shopBtn.Position.Y.Offset + 114)
		local quests = left:FindFirstChild("Quests") or dex:Clone()
		quests.Name = "Quests"
		quests.Position = UDim2.new(evo.Position.X.Scale, evo.Position.X.Offset, dex.Position.Y.Scale, dex.Position.Y.Offset)
		for _, t in quests:GetDescendants() do
			if t:IsA("TextLabel") and t.Text == "Frogedex" then t.Text = "Quests" end
			if t:IsA("ImageLabel") and t.Name == "Icone" then
				-- 2026-12-16: a real sticker icon (Scroll 1st Outline), not an emoji label on a hidden image
				t.Image = "rbxassetid://75827005467818"
				t.ImageTransparency = 0
				local e = t:FindFirstChild("Emoji")
				if e then e:Destroy() end
			end
		end
		-- 2026-12-16 bug: the clone copied the Frogedex set badge ("!" that nothing ever updated, so it was always on).
		-- Quests gets its own badge below (QuestBadge, on while a quest reward can be claimed).
		local stale = quests:FindFirstChild("SetBadge")
		if stale then stale:Destroy() end
		quests.Parent = left
		bindHud(quests, "MenuQuests")
		-- session 35: the panel now holds both button rows (the buff pills go under it instead of over Frogedex/Quests),
		-- 20% smaller (StarterGui HudLeft.Panneau.WindowScale HudSize 0.7 -> 0.56) and moved up a little
		left.Size = UDim2.fromOffset(left.Size.X.Offset, dex.Position.Y.Offset + dex.Size.Y.Offset / 2 + 4)
		left.Position = UDim2.new(left.Position.X.Scale, left.Position.X.Offset, 0.5, -40)
	end
end
-- 2026-12-16 (owner: "improve upon those buttons, make the best buttons possible", [[2026-12-16 HUD Buttons]]):
-- Daily Rewards was a text-only bar 64 px tall (28 px on a phone, under the 44 px tap minimum): it gets the calendar
-- sticker icon like the tiles, and is 20 px taller; the four tiles under it move down by the same 20 px.
do
	local daily = left:FindFirstChild("DailyStreak")
	if daily and daily:IsA("GuiObject") and not left:GetAttribute("Restyled") then
		left:SetAttribute("Restyled", true)
		local GROW = 20
		daily.Size += UDim2.fromOffset(0, GROW)
		daily.Position += UDim2.fromOffset(0, GROW / 2)
		local w = daily.Size.X.Offset
		local h = daily.Size.Y.Offset
		if not daily:FindFirstChild("Icone") then
			UI.Image(daily, "rbxassetid://133003669234880", { Name = "Icone", Size = UDim2.fromOffset(h - 6, h - 6), -- Calendar 1st Outline
				Position = UDim2.new(0, math.floor(h * 0.5), 0.5, -2), Rotation = -8, ZIndex = daily.ZIndex + 7 })
		end
		local x0 = math.floor(h * 0.98)
		for _, n in { "Texte", "Ombre" } do
			local t = daily:FindFirstChild(n)
			if t and t:IsA("GuiObject") then
				t.Size = UDim2.fromOffset(w - 10 - x0, 44)
				t.Position = UDim2.new(0, (x0 + w - 10) / 2, 0.5, if n == "Texte" then -3 else -1)
			end
		end
		for _, n in { "Shop", "Evolve", "Frogedex", "Quests" } do
			local b = left:FindFirstChild(n)
			if b and b:IsA("GuiObject") then b.Position += UDim2.fromOffset(0, GROW) end
		end
		left.Size += UDim2.fromOffset(0, GROW)
	end
end
-- 2026-12-22 (owner: "fix this cramped display"): on phones the tile names use the whole tile width ("Frogedex" lost its x)
-- and the Starter's VALUE! sticker, which lay over Critters and the gear, is off
if Responsive.IsPhone() then
	for _, n in { "Shop", "Evolve", "Frogedex", "Quests" } do
		local b = left:FindFirstChild(n)
		for _, tn in { "Texte", "Ombre" } do
			local t = b and b:FindFirstChild(tn)
			if t and t:IsA("GuiObject") then t.Size = UDim2.new(1, 4, t.Size.Y.Scale, t.Size.Y.Offset) end
		end
	end
	-- 2026-12-23: the tiles are smaller: short words that still fit in readable letters
	for n, word in { Frogedex = "Dex", DailyStreak = "Daily" } do
		local b = left:FindFirstChild(n)
		for _, tn in { "Texte", "Ombre" } do
			local t = b and b:FindFirstChild(tn)
			if t and t:IsA("TextLabel") then t.Text = word end
		end
	end
	local starter = pg.HudRight.Panneau:FindFirstChild("StarterPack")
	local sticker = starter and starter:FindFirstChild("Sticker")
	if sticker then sticker:Destroy() end
end
-- the red "!" badges: one polished look (HudButtons.PolishBadge), also on the ones other scripts add later
Hud.WatchBadges(pg.HudLeft)
Hud.WatchBadges(pg.HudRight)
local questBadge = left:FindFirstChild("Quests") and Hud.Badge(left.Quests, "QuestBadge", UDim2.new(1, -10, 0, 10))
if questBadge then questBadge.Visible = false end
-- touch layout of the left side (2026-12-16 UI audit, [[2026-12-16 Stretched Res and Mobile UI]]; the HudLeft /
-- HudStats guis are in the core-UI safe area, so y 6 = 6 px under the Roblox top bar):
--   phones (short side <= 500 px): the menu buttons (2 x 2 + Daily) in the top-left corner and Tongue / Coins to their
--     right. Stacked (stats, then buttons) the left column ran ~40 px into the thumbstick corner of a 375 px phone.
--   tablets: Tongue / Coins top-left and the menu buttons right under them (there is room above the thumbstick).
-- Tongue / Coins: the hidden rows above Tongue (boosts, pickups) are skipped, the Tongue row starts at y 6.
if TOUCH then
	local statsHud = pg.HudStats:FindFirstChild("Hud")
	local statsScale = statsHud and statsHud:FindFirstChild("WindowScale")
	local tongue = statsHud and statsHud:FindFirstChild("Tongue")
	local coins = statsHud and statsHud:FindFirstChild("Coins")
	task.spawn(function()
		while true do
			if statsHud and statsScale and tongue and coins and left.AbsoluteSize.Y > 0 then
				local s = statsScale.Scale
				local skip = tongue.Position.Y.Offset * s
				statsHud.AnchorPoint = Vector2.zero
				left.AnchorPoint = Vector2.zero
				if Responsive.IsPhone() then
					left.Position = UDim2.fromOffset(left.Position.X.Offset, 6)
					local x = left.AbsolutePosition.X + left.AbsoluteSize.X + 10 - pg.HudStats.AbsolutePosition.X
					statsHud.Position = UDim2.fromOffset(math.round(x - tongue.Position.X.Offset * s), math.round(6 - skip))
				else
					statsHud.Position = UDim2.fromOffset(8, math.round(6 - skip))
					local gp = pg.HudLeft.AbsolutePosition
					left.Position = UDim2.fromOffset(left.Position.X.Offset, coins.AbsolutePosition.Y + coins.AbsoluteSize.Y + 8 - gp.Y)
				end
			end
			task.wait(1)
		end
	end)
end
-- the Daily Rewards bar is 84 tall: ~37 px on a phone, so touch gets a 44 px+ tap zone that opens it too
do
	local daily = left:FindFirstChild("DailyStreak")
	if daily and daily:IsA("GuiButton") then Responsive.MinTap(daily, function() open("MenuDaily") end) end
end
local right = pg.HudRight.Panneau
-- 2026-12-16: the settings gear 70 -> 84 px (it was 40 px on a phone, under the 44 px tap minimum)
do
	local gear = right:FindFirstChild("Settings")
	if gear and gear:IsA("GuiObject") and gear.Size.Y.Offset < 84 then
		gear.Size = UDim2.fromOffset(84, 84)
		local ic = gear:FindFirstChild("Icone")
		if ic and ic:IsA("GuiObject") then
			ic.Size = UDim2.fromOffset(68, 68)
			ic.Position = UDim2.new(0.5, 0, 0.5, -3)
		end
	end
end
-- phones: the right column starts just under the weather / POND row (top-right) and the gear sits left of Critters,
-- so nothing reaches down to Roblox's Jump button (bottom-right; the column was centred and the gear landed on it)
if TOUCH then
	local gear = right:FindFirstChild("Settings")
	local critters = right:FindFirstChild("Critters")
	if gear and critters and gear:IsA("GuiObject") and critters:IsA("GuiObject") then
		gear.Position = UDim2.fromOffset(critters.Position.X.Offset - critters.Size.X.Offset / 2 - 12 - gear.Size.X.Offset / 2,
			critters.Position.Y.Offset)
	end
	-- 2026-12-22: on very short phones (Galaxy A06, 338 px) going up put Critters on the weather button; there the column
	-- gets a little smaller instead, so it fits between the weather row and Jump
	local colScale = right:FindFirstChild("WindowScale")
	local fittedFor: Vector2? = nil
	task.spawn(function()
		while true do
			local ev = pg.HudEvent:FindFirstChild("Evenement")
			if ev and ev:IsA("GuiObject") and ev.AbsoluteSize.Y > 0 then
				local gp = pg.HudRight.AbsolutePosition
				right.AnchorPoint = Vector2.new(1, 0)
				right.Position = UDim2.new(1, right.Position.X.Offset, 0, ev.AbsolutePosition.Y + ev.AbsoluteSize.Y + 6 - gp.Y)
				-- 2026-12-16 (UI audit): if a visible button / pill of the column still reaches Roblox's Jump button (short
				-- phones), the column goes up by the overlap + 8 px (the panel frame itself is taller than its buttons)
				local lift, fit = 0, 1
				for _, z in Responsive.Reserved() do
					if z.Name == "Jump" or z.Name == "Thumbstick" then
						for _, c in right:GetChildren() do
							if c:IsA("GuiObject") and c.Visible and c.AbsoluteSize.Y > 0 then
								local r = Responsive.RectOf(c)
								if r.Min.X < z.Rect.Max.X and z.Rect.Min.X < r.Max.X and r.Min.Y < z.Rect.Max.Y and z.Rect.Min.Y < r.Max.Y then
									lift = math.max(lift, r.Max.Y - z.Rect.Min.Y + 8)
									local top = Responsive.RectOf(right).Min.Y
									fit = math.min(fit, (z.Rect.Min.Y - 6 - top) / math.max(r.Max.Y - top, 1))
								end
							end
						end
					end
				end
				if lift > 6 and colScale and colScale:IsA("UIScale") and fittedFor ~= camera.ViewportSize then
					fittedFor = camera.ViewportSize
					colScale.Scale *= math.clamp(fit, 0.78, 1)
					continue -- measure again at the new size
				end
				if lift > 0 then right.Position -= UDim2.fromOffset(0, math.round(lift)) end
			end
			task.wait(1)
		end
	end)
end
bindHud(right:FindFirstChild("Critters"), "MenuCritters")
bindHud(right:FindFirstChild("StarterPack"), "MenuStarterPack")
bindHud(right:FindFirstChild("Settings"), "MenuSettings")
if right:FindFirstChild("Settings") then Responsive.MinTap(right.Settings, function() open("MenuSettings") end) end -- 37 px on a tiny phone
bindHud(pg.HudStats:FindFirstChild("BoutonPlus", true), "MenuShop")
-- session 35: the small + coins button gets an invisible tap area almost twice its size (phones)
do
	local plus = pg.HudStats:FindFirstChild("BoutonPlus", true)
	if plus and plus:IsA("GuiObject") and not plus:FindFirstChild("HitPlus") then
		local hit = Instance.new("TextButton")
		hit.Name = "HitPlus"
		hit.Text = ""
		hit.BackgroundTransparency = 1
		hit.AnchorPoint = Vector2.new(0.5, 0.5)
		hit.Position = UDim2.fromScale(0.5, 0.5)
		hit.Size = UDim2.fromScale(1.9, 1.9)
		hit.ZIndex = plus.ZIndex + 1
		hit.Parent = plus
		hit.Activated:Connect(function() open("MenuShop") end)
	end
	-- 2026-12-16 (UI audit): that area was still ~40 px on a phone; touch gets a 44 px+ tap zone over it
	if plus and plus:IsA("GuiObject") then Responsive.MinTap(plus :: GuiButton, function() open("MenuShop") end) end
end

-- buttons inside menus that open other menus
local shop = pg.MenuShop.Fenetre
-- 2026-12-17 (Robux audit): the shop's GIFT button no longer opens MenuGift. That menu is the old mock-up (made-up
-- player names, a "GIFT 149" button wired to nothing), and opening it closed the shop, which cancelled GiftClient's
-- real player picker. GiftClient alone handles the GIFT button now.
for _, n in { "BugJar" } do
	local card = shop.Corps.Liste:FindFirstChild(n)
	local odds = card and card:FindFirstChild("Odds")
	if odds then odds.Activated:Connect(function() open("MenuOdds") end) end
end
local later = pg.MenuStarterPack.Fenetre.Corps:FindFirstChild("PlusTardBouton")
if later then
	later.Activated:Connect(function() menus.MenuStarterPack.Close() end)
	-- 2026-12-16 (UI audit): "maybe later" is 28 tall, ~16 px on a phone: 44 px+ tap zone on touch
	Responsive.MinTap(later, function() menus.MenuStarterPack.Close() end)
end
-- v162c (owner: "extend the menu so the black bar is in whitespace"): the dark pill under the header moves into the
-- body; a UIPadding pushes the body's content down by the same amount and the window grows to fit
for menuName, pillName in { MenuCritters = "Capacite", MenuStarterPack = "Minuteur", MenuCoachCricket = "Citation" } do
	local fen = pg[menuName]:FindFirstChild("Fenetre")
	local pill = fen and fen:FindFirstChild(pillName)
	if not pill or fen:GetAttribute("Grown") then continue end
	fen:SetAttribute("Grown", true)
	local grow = if menuName == "MenuCritters" then 34 else 30
	local corps = fen.Corps
	fen.Size += UDim2.fromOffset(0, grow)
	corps.Size += UDim2.fromOffset(0, grow)
	local lis = fen:FindFirstChild("LisereCorps")
	if lis then lis.Size += UDim2.fromOffset(0, grow) end
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, grow)
	pad.Parent = corps
	local damier = corps:FindFirstChild("Damier")
	if damier then damier.Position = UDim2.fromOffset(0, -grow); damier.Size = UDim2.new(1, 0, 1, grow) end
	pill.Position = UDim2.new(0.5, 0, 0, corps.Position.Y.Offset + 10 + grow / 2)
end
local codesRow = pg.MenuSettings.Fenetre.Corps.Liste:FindFirstChild("Ligne_Codes")
if codesRow and codesRow:FindFirstChild("OuvrirCodes") then
	Responsive.Tap(codesRow.OuvrirCodes, function() open("MenuCodes") end) -- 2026-12-17: ~24 px on a phone, 44 px tap zone
end

-- mobile-only YOINK button
local mobile = pg:FindFirstChild("HudMobile")
if mobile then
	mobile.Enabled = UserInputService.TouchEnabled
	local chain = mobile:FindFirstChild("Chain", true)
	if chain then chain.Visible = false end
	-- 2026-12-23: tablets have a bigger Jump button; YOINK overlapped it by 15 px, so it moves left until it is clear
	task.spawn(function()
		local box = mobile:FindFirstChild("Boutons")
		local yoink = box and box:FindFirstChild("Yoink")
		while yoink and mobile.Enabled do
			for _, z in Responsive.Reserved() do
				local over = yoink.AbsolutePosition.X + yoink.AbsoluteSize.X - z.Rect.Min.X
				if z.Name == "Jump" and over > 0 and yoink.AbsolutePosition.X > 200 then box.Position -= UDim2.fromOffset(math.ceil(over), 0) end
			end
			task.wait(1)
		end
	end)
end

-- boosts / pickups rows only show when something is active (none until Phase 6 items)
local stats = pg.HudStats.Hud
for _, n in { "Boosts", "Ramassages" } do
	local row = stats:FindFirstChild(n)
	if row then row.Visible = false end
end
-- 2026-12-15 (owner: "remove strength in its entirety"): the Strength row above studs and coins is gone. The tap/hover
-- tips sit on the tongue (studs) and coins rows. (owner: "less words in the bottom left description and add one for
-- coins aswell"): two short lines each, popping up just ABOVE the row, as wide as it (clear of the hotbar). The row's Ligne is lifted
-- above the tip zone so the + buttons stay tappable (the HUD uses Sibling ZIndex).
do
	local old = stats:FindFirstChild("Strength")
	if old then old:Destroy() end
end
local tongueRow = stats.Tongue
local function addTip(row: GuiObject, text: string)
	local tip = Instance.new("TextLabel")
	tip.Name = "Astuce"
	tip.Visible = false
	tip.AnchorPoint = Vector2.new(0, 1)
	tip.Position = UDim2.new(0, 0, 0, -4) -- just above the row (covers the row above only while shown)
	tip.Size = UDim2.new(1, 0, 0, 52)
	if TOUCH then
		-- 2026-12-16: on touch the rows sit at the top of the screen, so the tip pops just BELOW the row instead
		tip.AnchorPoint = Vector2.new(0, 0)
		tip.Position = UDim2.new(0, 0, 1, 4)
	end
	tip.BackgroundColor3 = Color3.fromRGB(22, 28, 44)
	tip.BackgroundTransparency = 0.1
	tip.TextColor3 = Color3.new(1, 1, 1)
	tip.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	tip.TextScaled = true
	tip.TextWrapped = true
	tip.ZIndex = 20
	tip.Text = text
	local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0, 10); cr.Parent = tip
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	pad.Parent = tip
	tip.Parent = row
	local hit = Instance.new("TextButton")
	hit.Name = "Zone"
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 19
	hit.Parent = row
	local ligne = row:FindFirstChild("Ligne")
	if ligne and ligne:IsA("GuiObject") then ligne.ZIndex = math.max(ligne.ZIndex, 21) end
	local baseZ = row.ZIndex
	local function show(on: boolean)
		tip.Visible = on
		row.ZIndex = if on then baseZ + 5 else baseZ -- over the row above while it shows
	end
	hit.MouseEnter:Connect(function() show(true) end)
	hit.MouseLeave:Connect(function() show(false) end)
	hit.Activated:Connect(function()
		show(not tip.Visible)
		if tip.Visible then task.delay(4, function() show(false) end) end
	end)
end
addTip(tongueRow, "Opens islands + luck.\nCatch bugs or lick lollipops.")
addTip(stats.Coins, "Buys everything.\nYour pond critters earn them.")
-- v161c (owner: "add the ability to buy strength and tongue for robux and add a plus icon like the coins"): a green +
-- after the studs number too; it opens the shop at the Tongue row (ShopUI ScrollTo). (2026-12-15: Strength row gone)
do
	local coinPlus = stats.Coins.Ligne:FindFirstChild("BoutonPlus")
	for _, info in { { stats.Tongue, "Tongue" } } do
		local row, rowName = info[1], info[2]
		local ligne = row:FindFirstChild("Ligne")
		if coinPlus and ligne and not ligne:FindFirstChild("BoutonPlus") then
			local plus = coinPlus:Clone()
			for _, d in plus:GetChildren() do if d.Name == "HitPlus" or d.Name == "TapZone" then d:Destroy() end end
			plus.Parent = ligne
			-- above the row's tip zone (ZIndex 19)
			for _, d in plus:GetDescendants() do if d:IsA("GuiObject") then d.ZIndex += 20 end end
			plus.ZIndex += 20
			local hit = Instance.new("TextButton")
			hit.Name = "HitPlus"
			hit.Text = ""
			hit.BackgroundTransparency = 1
			hit.AnchorPoint = Vector2.new(0.5, 0.5)
			hit.Position = UDim2.fromScale(0.5, 0.5)
			hit.Size = UDim2.fromScale(1.9, 1.9)
			hit.ZIndex = plus.ZIndex + 1
			hit.Parent = plus
			local function go()
				open("MenuShop")
				task.delay(0.05, function()
					local ev = pg.MenuShop.Fenetre.Corps.Liste:FindFirstChild("ScrollTo")
					if ev then ev:Fire(rowName) end
				end)
			end
			hit.Activated:Connect(go)
			if plus:IsA("GuiButton") then plus.Activated:Connect(go) end
			Responsive.MinTap(plus :: GuiButton, go) -- 2026-12-16: 44 px+ tap zone on touch
		end
	end
end

---------------------------------------------------------------- settings toggles
local toggles = {}
for _, row in pg.MenuSettings.Fenetre.Corps.Liste:GetChildren() do
	local t = row:FindFirstChild("Bascule")
	if t and t:GetAttribute("Reglage") then table.insert(toggles, t) end
end
local function paintToggles(snap)
	for _, t in toggles do
		local on = snap.Settings[t:GetAttribute("Reglage")] == true
		UI.Recolor(t, if on then "green" else "gray") -- session 30: no red buttons
		UI.SetButtonText(t, if on then "ON" else "OFF")
	end
end
for _, t in toggles do
	local function flip()
		local key = t:GetAttribute("Reglage")
		local snap = ClientData.Get()
		ClientData.SetSetting(key, not snap.Settings[key])
		paintToggles(snap)
	end
	t.Activated:Connect(flip)
	Responsive.MinTap(t, flip) -- 2026-12-16 (UI audit): 46 tall = ~27 px on a phone; 44 px+ tap zone on touch
end

---------------------------------------------------------------- frogedex rarity filter
do
	local fen = pg.MenuFrogedex.Fenetre
	local tabs, base = {}, {}
	for _, b in fen.Onglets:GetChildren() do
		if b:IsA("ImageButton") then table.insert(tabs, b); table.insert(base, b.Position) end
	end
	local function choose(tab)
		Motion.SelectTab(tabs, tab, 6, base)
		local r = tab:GetAttribute("Rarete")
		for _, c in fen.Corps.Grille:GetChildren() do
			if c:IsA("GuiObject") and c:GetAttribute("Rarete") then
				c.Visible = r == "All" or c:GetAttribute("Rarete") == r
			end
		end
	end
	for _, b in tabs do
		b.Activated:Connect(function() choose(b) end)
		-- 2026-12-16 (UI audit): the rarity tabs are ~24 px tall on a phone; touch gets a 44 px+ tap zone (CollectionUI
		-- adds its own filter to the same zone)
		Responsive.MinTap(b, function() choose(b) end)
	end
	if fen.Onglets:FindFirstChild("Onglet_All") then choose(fen.Onglets.Onglet_All) end
end

---------------------------------------------------------------- codes (checked by the server)
local function bindCodeBox(box: Instance?, button: Instance?, result: Instance?)
	if not (box and button and result) then return end
	local busy = false
	Responsive.Tap(button, function() -- 2026-12-17: 44 px tap zone on touch
		if busy then return end
		busy = true
		local ok, msg = ClientData.RedeemCode(box.Text)
		result.TextColor3 = if ok then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 110, 110)
		result.Text = msg or ""
		if not ok then Motion.Shake(button) end
		busy = false
	end)
end
do
	local c = pg.MenuCodes.Fenetre.Corps
	bindCodeBox(c.Champ.Saisie, c.Valider, c.Resultat)
	-- 2026-12-22: the code box at the bottom of the shop did nothing; its hint line shows the answer
	local s = pg.MenuShop.Fenetre.Corps.Liste:FindFirstChild("Codes")
	if s then bindCodeBox(s:FindFirstChild("Saisie"), s:FindFirstChild("Redeem"), s:FindFirstChild("Aide")) end
end

---------------------------------------------------------------- HUD values from real data
local obj = pg.HudObjective.Banniere
local function refresh(snap)
	-- 2026-12-22 (owner: "fix this cramped display"): phones write a million and up short (1T), the full number ran under POND
	-- (PC from a trillion up: the box is 15 characters wide, "1,000,000,000,000" lost its last digit)
	local phone = Responsive.IsPhone()
	local function num(n: number): string
		return if n >= (if phone then 1e6 else 1e12) then EconShort(n) else fmt(n)
	end
	setText(stats.Tongue.Ligne.Valeur, num(snap.Tongue))
	setText(stats.Coins.Ligne.Valeur, num(snap.Coins))
	setText(stats.Coins.Ligne.Taux, "+" .. num(snap.CoinsPerSecond or 0) .. "/s")
	local step = OBJECTIVES[(snap.Tutorial or 0) + 1]
	-- Phase 10: during the tutorial TutorialClient's big headline shows the objective instead
	pg.HudObjective.Enabled = false
	if step then
		local done = math.min(snap.TutorialProgress or 0, step[2])
		setText(obj.Objectif, step[1])
		setText(obj.Progression:FindFirstChild("Valeur", true), done .. " / " .. step[2])
		local bar = obj.Progression:FindFirstChild("Remplissage")
		if bar then
			TweenService:Create(bar, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.new(math.max(done / step[2], 0.001), 0, bar.Size.Y.Scale, bar.Size.Y.Offset) }):Play()
		end
	end
	-- hotbar: slot 1 = tongue. 2026-12-15: slots 2-5 showed the critters in your belly; the belly is gone (catches go
	-- to the 📦 Inventory, Critters menu), so they stay hidden
	local hot = pg.Hotbar.Barre
	for i = 2, 5 do
		local slot = hot:FindFirstChild("Case_" .. i)
		if slot then slot.Visible = false end
	end
	paintToggles(snap)
end
ClientData.Changed:Connect(refresh)
task.spawn(function() refresh(ClientData.Get()) end)

-- timers: Starter Pack (72 h from first join), next daily lily pad, Fly Storm
local starterBtn = right:FindFirstChild("StarterPack")
local starterPill = right:FindFirstChild("Minuteur")
local eventTime = pg.HudEvent:FindFirstChild("Temps", true)
local dailyBadge = left:FindFirstChild("DailyStreak") and left.DailyStreak:FindFirstChild("Nouveau", true)
-- the Fly Storm board in the world shows the same countdown on both faces
local boardTimes = {}
do
	local board = workspace:WaitForChild("Map"):WaitForChild("Shops"):WaitForChild("EventBoard"):WaitForChild("Board")
	for _, d in board:GetDescendants() do
		if d:IsA("TextLabel") and d.Name == "Temps" then table.insert(boardTimes, d) end
	end
end
task.spawn(function()
	local snap = ClientData.Get()
	while true do
		snap = ClientData.Get()
		local now = ClientData.ServerNow()
		local packLeft = snap.FirstJoin + STARTER_PACK_HOURS * 3600 - now
		if snap.Purchases and snap.Purchases.StarterPondPack then packLeft = 0 end -- bought: the button goes away
		-- 2026-12-17 (Kid / Normal Player playtests): no Starter "VALUE!" countdown during the tutorial (it showed from
		-- second 0, next to Grandpa's first words); the button and its timer come once the tutorial is done
		local showPack = packLeft > 0 and (snap.Tutorial or 0) >= 8
		if starterBtn then starterBtn.Visible = showPack end
		if starterPill then starterPill.Visible = showPack end
		pillText(starterPill, Motion.Duration(packLeft))
		pillText(pg.MenuStarterPack.Fenetre:FindFirstChild("Minuteur"),
			'Ends in <font color="#FFD23F">' .. Motion.Duration(packLeft) .. "</font>")
		local dailyLeft = (snap.Daily.LastClaim or 0) + DAILY_COOLDOWN - now
		if dailyBadge then dailyBadge.Visible = dailyLeft <= 0 end
		-- 2026-12-16: Quests "!" only while a quest reward can be claimed (same rule as QuestsClient's CLAIM! cards)
		if questBadge then
			local qs = snap.Quests
			local ready = false
			if qs and qs.List and qs.Day == math.floor(now / 86400) then
				local done = 0
				for _, q in qs.List do
					if (q.Have or 0) >= (q.Goal or math.huge) then done += 1 end
				end
				local claimed = qs.Claimed or {}
				for i = 1, done do
					if not claimed[tostring(i)] then ready = true end
				end
			end
			questBadge.Visible = ready
		end
		pillText(pg.MenuDaily.Fenetre:FindFirstChild("Minuteur"), if dailyLeft <= 0
			then '<font color="#7CFF6B">A new reward is ready!</font>' -- v163i (owner: "change the lily pad to say reward")
			else 'Next reward in <font color="#FFD23F">' .. Motion.Duration(dailyLeft) .. "</font>")
		-- v167: the bottom-right pill + EventBoard now show the weather (WeatherClient); the old 4 h Fly Storm countdown is gone
		task.wait(1)
	end
end)

---------------------------------------------------------------- overlays (Studio test keys)
local reveal = pg:WaitForChild("CatchReveal").Revelation
local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", c.R * 255, c.G * 255, c.B * 255)
end
-- catch: the table YoinkService rolls (Name, Emoji, Rarity, Mutation, OneIn, Size, Rate, Perfect)
local function playReveal(catch)
	local c = reveal.Centre
	c.Parfait.Visible = catch.Perfect == true
	setText(c.Emoji, catch.Emoji or "🐥")
	setText(c.Nom, string.upper((if catch.Mutation then catch.Mutation .. " " else "") .. catch.Name))
	setText(c.Taille, string.upper(catch.Size or ""))
	setText(c.Chance, if catch.OneIn then "1 in " .. catch.OneIn else "")
	local rar = UI.Rarities[catch.Rarity]
	local rarColor = if rar and rar.color then hex(rar.color) else "#FFFFFF"
	c.Details.RichText = true
	c.Details.Text = '<font color="' .. rarColor .. '">' .. (catch.Rarity or "Common") .. "</font>"
		.. (if catch.Mutation then '  ·  <font color="' .. (catch.MutationColor or "#FFD23F") .. '">' .. catch.Mutation .. "</font>" else "")
	setText(c.Revenu:FindFirstChild("Valeur"), "+" .. tostring(catch.Rate) .. "/s")
	reveal.Visible = true
	local hidden = {} -- the HUD hides during the cinematic (UI Spec §5)
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and (g.Name:match("^Hud") or g.Name == "Hotbar") then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	local sc = c.WindowScale
	sc.Scale = 0.4
	TweenService:Create(sc, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = Motion.ScreenScale() }):Play()
	local sun = c:FindFirstChild("Soleil", true)
	if sun then Motion.Spin(sun, 30) end
	local conn
	conn = reveal.Toucher.Activated:Connect(function()
		conn:Disconnect()
		reveal.Visible = false
		for _, g in hidden do g.Enabled = true end
	end)
end

-- real catches: since Phase 10 CatchCinema (driven by YoinkClient) plays the egg hatch + reveal

local banner = pg:WaitForChild("RewardBanner").Banniere
local tuto = pg:WaitForChild("Tutorial")
local tug = pg:WaitForChild("TugMeter")
local alerts = pg:FindFirstChild("HudAlerts")
-- 2026-12-17 (Kid playtest): HudAlerts is the Phase 1 mock-up toast ("+1 Tongue grew!"), never driven by a script, so it
-- showed on every join before you had done anything. Real messages use Notify's banners (PopupsClient).
if alerts then alerts:Destroy(); alerts = nil end

if RunService:IsStudio() then
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		local k = input.KeyCode
		if k == Enum.KeyCode.Z then
			-- Phase 10 catch cinematic preview (egg hatch)
			require(ReplicatedStorage:WaitForChild("CatchCinema"))._hatch({ Type = "Critter", Name = "Duckling", Emoji = "🐥",
				Rarity = "Common", Size = "Giant", SizeOneIn = 83, Rate = 4.5, Mutation = "Golden", MutationColor = "#FFD23F",
				OneIn = 31, SpeciesOneIn = 3, TotalOneIn = 3 * 83 * 31, Luck = 2, Perfect = math.random() < 0.5 })
		elseif k == Enum.KeyCode.B then
			-- 2026-12-22 (owner: "spawn me the rarest possible thing animation to test"): B = the rarest catch in the game
			-- (Titanic Infinity Rainbow Dragon -> the Amphibian Emperor show). Preview only: nothing is caught or saved
			local Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema"))
			if Cinema.Busy() then return end
			local Y = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
			local kind, mu, size = "Rainbow Dragon", Y.Mutations[1], Y.Size("Titanic")
			local info, species = Y.Critters[kind], Y.CritterOneIn(kind)
			Cinema._hatch({ Type = "Critter", Name = kind, Emoji = info.Emoji, Rarity = info.Rarity, Size = size.Name,
				SizeOneIn = size.OneIn, Mutation = mu.Name, MutationColor = mu.Color, OneIn = mu.OneIn, SpeciesOneIn = species,
				TotalOneIn = species * size.OneIn * mu.OneIn, Luck = 1, Zone = info.Zone,
				Rate = require(ReplicatedStorage:WaitForChild("EconomyConfig")).CritterRate(info.Zone, info.Rarity, size.Mult, mu.Mult) })
		elseif k == Enum.KeyCode.X then task.spawn(Motion.ShowBanner, banner, 3.2)
		elseif k == Enum.KeyCode.C then tuto.Dialogue.Visible = not tuto.Dialogue.Visible
		elseif k == Enum.KeyCode.V then tug.Tir.Visible = not tug.Tir.Visible
		elseif k == Enum.KeyCode.N then tug.Anneau.Visible = not tug.Anneau.Visible
		end
	end)
end

-- 2026-12-17 (launch audit): on phones some auto-sized captions shrink under 9 px (HUD button captions, hotbar names,
-- rarity tags, shop timers). Touch only, so the PC look is unchanged: those TextScaled labels get a 9 px minimum.
if Responsive.IsTouch() then
	local MIN_TEXT = { Texte = true, Ombre = true, Nom = true, TagRarete = true, Duree = true, Quantite = true, Etiquette = true,
		Valeur = true, Ile = true, Bonus = true, Aide = true, Buff = true } -- 2026-12-22: the last details under 9 px
	local GUIS = { HudLeft = true, HudRight = true, Hotbar = true, HudStats = true, MenuFrogedex = true, MenuShop = true,
		MenuStarterPack = true, MenuDaily = true, MenuFreeChest = true, MenuTongueTailor = true, MenuCritters = true }
	local function minText(d: Instance)
		if not (d:IsA("TextLabel") and d.TextScaled and MIN_TEXT[d.Name]) then return end
		local sg = d:FindFirstAncestorWhichIsA("ScreenGui")
		if not (sg and GUIS[sg.Name]) or d:FindFirstChild("MinText") then return end
		local had = d:FindFirstChildWhichIsA("UITextSizeConstraint")
		if had then
			had.MaxTextSize = math.max(had.MaxTextSize, 9)
			had.MinTextSize = math.max(had.MinTextSize, 9)
			return
		end
		local c = Instance.new("UITextSizeConstraint")
		c.Name = "MinText"
		c.MinTextSize = if sg.Name == "Hotbar" then 7 else 9 -- 2026-12-23: "Tongue" was cut on the smaller phone slot
		c.MaxTextSize = 100
		c.Parent = d
	end
	for _, d in pg:GetDescendants() do minText(d) end
	pg.DescendantAdded:Connect(minText)
end
