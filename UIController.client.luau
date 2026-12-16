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
local TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local TOUCH_BOOST = 1.3
local camera = workspace.CurrentCamera
for _, gui in pg:GetChildren() do
	if gui:IsA("ScreenGui") and not gui.Name:match("^Menu") then
		for _, d in gui:GetDescendants() do
			if d:IsA("UIScale") and d.Name == "WindowScale" and d:GetAttribute("HudSize") then
				local size = d:GetAttribute("HudSize")
				local function apply()
					local screen = Motion.ScreenScale()
					-- the boost is for phones only; tablets are already big enough
					d.Scale = size * screen * (if TOUCH and screen < 0.8 then TOUCH_BOOST else 1)
				end
				apply()
				camera:GetPropertyChangedSignal("ViewportSize"):Connect(apply)
			end
		end
	end
end
if TOUCH then
	-- Tongue / Coins: top-left under Roblox's buttons (the thumbstick owns bottom-left)
	local statsHud = pg.HudStats:FindFirstChild("Hud")
	if statsHud then
		statsHud.AnchorPoint = Vector2.new(0, 0)
		statsHud.Position = UDim2.new(0, 8, 0, 48)
	end
	-- Fly Storm timer: top-right (Jump owns bottom-right)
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

---------------------------------------------------------------- HUD buttons
local hudSounds
do
	local sons = pg.HudLeft:FindFirstChild("Sons")
	hudSounds = sons and Motion.CreateSounds(sons)
end
local function bindHud(btn: Instance?, menuName: string)
	if btn and btn:IsA("GuiButton") then
		Motion.BindButton(btn, 1.06, hudSounds, function() open(menuName) end)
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
				t.ImageTransparency = 1
				local e = t:FindFirstChild("Emoji") or Instance.new("TextLabel")
				e.Name = "Emoji"; e.BackgroundTransparency = 1; e.Size = UDim2.fromScale(1, 1); e.TextScaled = true; e.Text = "📜"
				e.Parent = t
			end
		end
		quests.Parent = left
		bindHud(quests, "MenuQuests")
		-- session 35: the panel now holds both button rows (the buff pills go under it instead of over Frogedex/Quests),
		-- 20% smaller (StarterGui HudLeft.Panneau.WindowScale HudSize 0.7 -> 0.56) and moved up a little
		left.Size = UDim2.fromOffset(left.Size.X.Offset, dex.Position.Y.Offset + dex.Size.Y.Offset / 2 + 4)
		left.Position = UDim2.new(left.Position.X.Scale, left.Position.X.Offset, 0.5, -40)
	end
end
local right = pg.HudRight.Panneau
bindHud(right:FindFirstChild("Critters"), "MenuCritters")
bindHud(right:FindFirstChild("StarterPack"), "MenuStarterPack")
bindHud(right:FindFirstChild("Settings"), "MenuSettings")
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
end

-- buttons inside menus that open other menus
local shop = pg.MenuShop.Fenetre
local gift = shop.Entete:FindFirstChild("Gift")
if gift then gift.Activated:Connect(function() open("MenuGift") end) end
for _, n in { "BugJar", "DecorCrate" } do
	local card = shop.Corps.Liste:FindFirstChild(n)
	local odds = card and card:FindFirstChild("Odds")
	if odds then odds.Activated:Connect(function() open("MenuOdds") end) end
end
local later = pg.MenuStarterPack.Fenetre.Corps:FindFirstChild("PlusTardBouton")
if later then later.Activated:Connect(function() menus.MenuStarterPack.Close() end) end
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
	codesRow.OuvrirCodes.Activated:Connect(function() open("MenuCodes") end)
end

-- mobile-only YOINK button
local mobile = pg:FindFirstChild("HudMobile")
if mobile then
	mobile.Enabled = UserInputService.TouchEnabled
	local chain = mobile:FindFirstChild("Chain", true)
	if chain then chain.Visible = false end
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
			for _, d in plus:GetChildren() do if d.Name == "HitPlus" then d:Destroy() end end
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
	t.Activated:Connect(function()
		local key = t:GetAttribute("Reglage")
		local snap = ClientData.Get()
		ClientData.SetSetting(key, not snap.Settings[key])
		paintToggles(snap)
	end)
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
	for _, b in tabs do b.Activated:Connect(function() choose(b) end) end
	if fen.Onglets:FindFirstChild("Onglet_All") then choose(fen.Onglets.Onglet_All) end
end

---------------------------------------------------------------- codes (checked by the server)
local function bindCodeBox(box: Instance?, button: Instance?, result: Instance?)
	if not (box and button and result) then return end
	local busy = false
	button.Activated:Connect(function()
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
end

---------------------------------------------------------------- HUD values from real data
local obj = pg.HudObjective.Banniere
local function refresh(snap)
	setText(stats.Tongue.Ligne.Valeur, fmt(snap.Tongue))
	setText(stats.Coins.Ligne.Valeur, fmt(snap.Coins))
	setText(stats.Coins.Ligne.Taux, "+" .. fmt(snap.CoinsPerSecond or 0) .. "/s")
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
		if starterBtn then starterBtn.Visible = packLeft > 0 end
		if starterPill then starterPill.Visible = packLeft > 0 end
		pillText(starterPill, Motion.Duration(packLeft))
		pillText(pg.MenuStarterPack.Fenetre:FindFirstChild("Minuteur"),
			'Ends in <font color="#FFD23F">' .. Motion.Duration(packLeft) .. "</font>")
		local dailyLeft = (snap.Daily.LastClaim or 0) + DAILY_COOLDOWN - now
		if dailyBadge then dailyBadge.Visible = dailyLeft <= 0 end
		pillText(pg.MenuDaily.Fenetre:FindFirstChild("Minuteur"), if dailyLeft <= 0
			then '<font color="#7CFF6B">A new reward is ready!</font>' -- v163i (owner: "change the lily pad to say reward")
			else 'Next reward in <font color="#FFD23F">' .. Motion.Duration(dailyLeft) .. "</font>")
		local stormIn = "in " .. Motion.Duration(FLY_STORM_EVERY - now % FLY_STORM_EVERY)
		if eventTime then eventTime.Text = stormIn end
		for _, t in boardTimes do t.Text = stormIn end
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

if RunService:IsStudio() then
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		local k = input.KeyCode
		if k == Enum.KeyCode.Z then
			-- Phase 10 catch cinematic preview (egg hatch)
			require(ReplicatedStorage:WaitForChild("CatchCinema"))._hatch({ Type = "Critter", Name = "Duckling", Emoji = "🐥",
				Rarity = "Common", Size = "Giant", SizeOneIn = 83, Rate = 4.5, Mutation = "Golden", MutationColor = "#FFD23F",
				OneIn = 31, SpeciesOneIn = 3, TotalOneIn = 3 * 83 * 31, Luck = 2, Perfect = math.random() < 0.5 })
		elseif k == Enum.KeyCode.X then task.spawn(Motion.ShowBanner, banner, 3.2)
		elseif k == Enum.KeyCode.C then tuto.Dialogue.Visible = not tuto.Dialogue.Visible
		elseif k == Enum.KeyCode.V then tug.Tir.Visible = not tug.Tir.Visible
		elseif k == Enum.KeyCode.N then tug.Anneau.Visible = not tug.Anneau.Visible
		end
	end)
end
