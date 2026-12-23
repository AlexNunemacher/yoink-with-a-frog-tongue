--[[
	ShopUI (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 9: wires every Robux button to ShopService (Remotes.Buy) and fills the shop from ShopConfig.
	  - ⭐ featured card (shop) + Starter Pack popup: the current offer (Starter Pond Pack for 72 h, then
	    the Big Frog Bundle after the tutorial). "separately <s>414</s>" and "SAVE 88%" are computed from
	    real shop prices (ShopConfig.Worth), never made up.
	  - gamepasses show OWNED once you have them; coin packs show how many coins YOU would get.
	  - ODDS: Bug Jar odds come from ShopConfig (the same table the server rolls).
	  2026-12-16: the crate card and its odds are gone (removed from the game).
	  - after a purchase: a "You got" panel lists exactly what was given (Remotes.ShopFx).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local YC = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 2026-12-16: 44 px tap zones on touch
-- 2026-12-20: GetMore opens this shop on the Coins / Tongue row when a coin purchase anywhere is refused (and listens
-- for the pond signs' refusals); required here so it always runs. Every Robux button below already opens Roblox's buy
-- window at once (Remotes.Buy).
require(ReplicatedStorage:WaitForChild("GetMore"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Buy = remotes:WaitForChild("Buy")

local GOOD = Color3.fromRGB(124, 255, 107)
local BAD = Color3.fromRGB(255, 110, 110)
local GOLD = Color3.fromRGB(255, 210, 63)
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy) -- 2026-12-15: Stud UI font
local ICON = {
	Tongue = "rbxassetid://85629782587939", Lucky = "rbxassetid://83040598127035",
	Jar = "rbxassetid://72547337167841", Coins = "rbxassetid://81781760189273",
}

local shopList = pg:WaitForChild("MenuShop"):WaitForChild("Fenetre"):WaitForChild("Corps"):WaitForChild("Liste")
local packWin = pg:WaitForChild("MenuStarterPack"):WaitForChild("Fenetre")
local oddsWin = pg:WaitForChild("MenuOdds"):WaitForChild("Fenetre")

-- 2026-12-17 (analytics): the server logs Robux shop funnel step 1 "Opened Shop" when the shop or the Starter Pack
-- window opens (Analytics.luau; steps 2-4 are logged by ShopService)
task.spawn(function()
	local funnel = remotes:WaitForChild("ShopFunnel", 30)
	if not funnel then return end
	for win, from in { [shopList.Parent.Parent] = "Shop", [packWin] = "StarterPack" } do
		win:GetPropertyChangedSignal("Visible"):Connect(function()
			if win.Visible then funnel:FireServer("Open", from) end
		end)
	end
end)

local function setText(label: Instance?, text: string)
	if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then
		label.RichText = true
		label.Text = text
	end
end
local function setButton(btn: Instance?, text: string)
	if not btn then return end
	if UI.SetButtonText then pcall(UI.SetButtonText, btn, text) end
	setText(btn:FindFirstChild("Texte"), text)
end
local function rarityColor(r: string?): Color3
	local rar = UI.Rarities and UI.Rarities[r or "Common"]
	return rar and rar.color or Color3.new(1, 1, 1)
end

---------------------------------------------------------------- toast + "you got" panel
local gui = Instance.new("ScreenGui")
gui.Name = "ShopToast"
gui.DisplayOrder = 70
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.Parent = pg
local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(0.5, 0.5)
toast.Position = UDim2.fromScale(0.5, 0.86)
toast.Size = UDim2.new(0.8, 0, 0, 34)
toast.BackgroundTransparency = 1
toast.FontFace = FONT
toast.TextSize = 28
toast.TextTransparency = 1
local toastStroke = Instance.new("UIStroke")
toastStroke.Thickness = 3
toastStroke.Color = Color3.fromRGB(25, 15, 35)
toastStroke.Transparency = 1
toastStroke.Parent = toast
toast.Parent = gui
local toastToken = 0
-- 2026-12-15: drawn directly (it answers your click), but never on top of a scene (tongue, catch, hatch, grapple,
-- unlock show): then it waits its turn in Notify
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local function showToast(msg: string, color: Color3)
	if Notify.Busy() then
		Notify.PushShow(function() showToast(msg, color); return 2.8 end, "Toast:" .. msg)
		return
	end
	toastToken += 1
	local my = toastToken
	gui.Enabled = true -- opening a menu hides other ScreenGuis (StudMotion)
	toast.Text = msg
	toast.TextColor3 = color
	toast.TextTransparency, toastStroke.Transparency = 0, 0
	task.delay(2.6, function()
		if my ~= toastToken then return end
		TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end)
end

--[[ 2026-12-15 UI audit (owner: "the notification when you get your daily 2 yoinks ... dark background and some
	yellow. Improve the way that looks"): the old dark "You got:" text box is gone. Every reward (daily pad, playtime,
	quest, free chest, Robux purchase, gift) now shows as the Stud reward banner (skill archetype G, template
	StarterGui.RewardBanner.Banniere): gold stud panel, spinning sunburst, a tilted source icon over the corner, an
	extruded title, and one dark slot per reward with its real icon, the amount on top (+2) and its name under it.
	It drops in with a bounce + cash sound, the slots pop in one by one, tap it to close, it shrinks away.
	It waits its turn in Notify (one message at a time, held while a catch / hatch / gym camera owns the screen).
	ScreenGui "Recompenses": StudMotion never hides it, so it also shows over the Daily / Free Chest menus. ]]
-- (Notify is required above showToast)
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local rewardGui = Instance.new("ScreenGui")
rewardGui.Name = "Recompenses"
rewardGui.DisplayOrder = 45
rewardGui.IgnoreGuiInset = true
rewardGui.ResetOnSpawn = false
rewardGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
rewardGui.Parent = pg
local rewardSons = Instance.new("Folder")
rewardSons.Name = "Sons"
rewardSons.Parent = rewardGui
Motion.CreateSounds(rewardSons)
local bannerTemplate = pg:WaitForChild("RewardBanner"):WaitForChild("Banniere")

local function asset(n: number) return "rbxassetid://" .. n end
-- title + corner icon by where the reward came from (CheckUIIcons "1st Outline")
local HEADINGS = {
	Daily = { "Daily Reward!", asset(133003669234880) }, -- Calendar
	Playtime = { "Playtime Reward!", asset(138525712797372) }, -- Golden Clock
	Quest = { "Quest Reward!", asset(135470165395528) }, -- Golden Scroll
	QuestTask = { "Quest Complete!", asset(135470165395528) },
	FreeChest = { "Free Chest!", asset(96112047202196) }, -- Chest
}
local THANKS = { "Thank You!", asset(105103627769338) } -- Golden Star (Robux purchases)
local GIFT_ICON = asset(117389287600152) -- Red Gift
-- the reward's icon, from the emoji the server puts in front of each line
local LINE_ICON = {
	["🍀"] = ICON.Lucky, ["💰"] = ICON.Coins, ["🪙"] = ICON.Coins, ["👅"] = ICON.Tongue, ["🫙"] = ICON.Jar,
	["📦"] = asset(83533863003498), ["✅"] = asset(75340450258025), ["🍭"] = asset(78177763580385),
	["💪"] = asset(101715782250286), ["✨"] = ICON.Tongue, ["🎁"] = GIFT_ICON, ["🦟"] = asset(127328968787687),
}
local STAR = asset(105103627769338)
local function cleanText(s: string): string
	s = s:gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", "") -- 4-byte emojis
	s = s:gsub("\226[\152-\159][\128-\191]", "") -- dingbats / symbols (U+2600-27FF)
	s = s:gsub("\239\184\143", "") -- variation selector
	s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
	return s
end
-- "🍀 +2 Lucky Yoinks" -> icon, "+2", "Lucky Yoinks", tag
local function splitLine(line: string)
	local lead = line:match("^([\128-\255]+)")
	local icon
	if lead then
		local ok, first = pcall(function() return utf8.char(utf8.codepoint(lead, 1)) end)
		icon = LINE_ICON[lead] or (ok and LINE_ICON[first]) or nil
	end
	local body = cleanText(line)
	local tag
	local name, mins = body:match("^(.-) for (%d+) minutes?$")
	if name then body, tag = name, mins .. " min" end
	local forever = body:match("^(.-) %(forever!%)$")
	if forever then body, tag = forever, "FOREVER" end
	local qty, rest = body:match("^([%+x]%s?[%d%.,]+[KMBTkmbt]?)%s+(.+)$")
	if qty then body = rest:sub(1, 1):upper() .. rest:sub(2) end
	return icon or STAR, qty, body, tag
end

local PER_ROW, MAX_SLOTS = 5, 10
local function showReward(key: string?, lines: { string })
	local head = HEADINGS[key or ""] or THANKS
	local title, headIcon = head[1], head[2]
	local items = {}
	for _, line in lines do
		if type(line) ~= "string" then continue end
		local from = line:match("A gift from (.-)!")
		if from then
			title, headIcon = "Gift from " .. from .. "!", GIFT_ICON
		elseif #items < MAX_SLOTS then
			table.insert(items, table.pack(splitLine(line)))
		end
	end
	if #items == 0 then return end
	local f = bannerTemplate:Clone()
	f.Name = "Banniere"
	local pan = f:WaitForChild("Panneau")
	local cases = pan:WaitForChild("Cases")
	local proto = cases:FindFirstChild("Case_1")
	for _, c in cases:GetChildren() do
		if c:IsA("GuiObject") then c.Parent = nil end
	end
	local list = cases:FindFirstChildOfClass("UIListLayout")
	if list then list:Destroy() end
	local cols = math.min(#items, PER_ROW)
	local rows = math.ceil(#items / PER_ROW)
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(112, 120)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.FillDirectionMaxCells = PER_ROW
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = cases
	f.Size = UDim2.fromOffset(math.max(560, cols * 122 + 78), 210 + (rows - 1) * 130)
	cases.Size = UDim2.new(1, -20, 0, rows * 120 + (rows - 1) * 10)
	-- title: extruded, outline in a dark amber tint of the gold panel (never plain black)
	local titre = pan:FindFirstChild("Titre")
	if titre then
		titre.Text = title
		local st = titre:FindFirstChildOfClass("UIStroke")
		if st then st.Color = Color3.fromRGB(74, 36, 0) end
		local ombre = titre:Clone()
		ombre.Name = "Ombre"
		ombre.TextColor3 = Color3.fromRGB(110, 52, 0)
		ombre.Position = titre.Position + UDim2.fromOffset(0, 3)
		ombre.ZIndex = titre.ZIndex - 1
		ombre.Parent = pan
	end
	-- the source's sticker icon overflowing the top-left corner, tilted (kit rule: let things overflow and tilt)
	local sticker = Instance.new("ImageLabel")
	sticker.Name = "Icone"
	sticker.BackgroundTransparency = 1
	sticker.Image = headIcon
	sticker.AnchorPoint = Vector2.new(0.5, 0.5)
	sticker.Size = UDim2.fromOffset(92, 92)
	sticker.Position = UDim2.fromOffset(24, 18)
	sticker.Rotation = -10
	sticker.ZIndex = 9
	sticker.Parent = pan
	local slots = {}
	for i, it in items do
		local icon, qty, name, tag = it[1], it[2], it[3], it[4]
		local c = proto:Clone()
		c.Name = "Case_" .. i
		c.LayoutOrder = i
		c.AutoButtonColor = false
		local ic = c:FindFirstChild("Icone")
		if ic then ic.Image = icon; ic.Visible = true end
		local q = c:FindFirstChild("Quantite")
		if q then q.Text = qty or ""; q.TextColor3 = Color3.fromRGB(255, 230, 120); q.Visible = qty ~= nil end
		local et = c:FindFirstChild("Etiquette")
		if et then et.Text = tag or ""; et.Visible = tag ~= nil end
		local nm = c:FindFirstChild("Nom")
		if nm then
			nm.Text = name
			if #name > 13 then -- two lines: the name gets more room, the icon moves up a little
				nm.TextWrapped = true
				nm.Size = UDim2.new(1, -8, 0, 36)
				if ic then
					ic.Size = UDim2.fromOffset(56, 56)
					ic.Position = UDim2.new(0.5, 0, 0.5, -16)
				end
			end
		end
		for _, n in { "Coche", "Cadenas" } do
			local x = c:FindFirstChild(n)
			if x then x.Visible = false end
		end
		local sel = c:FindFirstChild("Selection", true)
		if sel and sel:IsA("UIStroke") then sel.Enabled = false end
		c.Parent = cases
		table.insert(slots, c)
	end
	-- tap anywhere on the banner to close it early
	local tap = Instance.new("TextButton")
	tap.Name = "Fermer"
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.Size = UDim2.fromScale(1, 1)
	tap.ZIndex = 20
	tap.Parent = pan
	local closed = false
	tap.Activated:Connect(function() closed = true end)

	local sc = f:FindFirstChild("WindowScale") or Instance.new("UIScale", f)
	local base = Motion.ScreenScale() * (if rows > 1 then 0.78 elseif Responsive.IsPhone() then 1 else 0.85) -- (phones: 0.85 made the names 8 px)
	local home = UDim2.new(0.5, 0, 0, 92)
	sc.Scale = base * 0.7
	f.Position = home - UDim2.fromOffset(0, 40)
	f.Visible = true
	f.Parent = rewardGui
	Sfx.Play("Purchase") -- 2026-12-17: the layered purchase stinger (was the lone Achat chime)
	local sun = pan:FindFirstChild("Soleil")
	if sun then Motion.Spin(sun, 30) end
	Motion.SpinSunbursts(cases, 20)
	Motion.Sway(sticker, 4, 1.8)
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = base }):Play()
	TweenService:Create(f, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = home }):Play()
	for i, c in slots do
		local bs = c:FindFirstChild("ButtonScale")
		if bs then bs.Scale = 0 end
		task.delay(0.12 + i * 0.07, function()
			if not c.Parent then return end
			Motion.PopIn(c)
			Motion.Play(rewardSons, "Carte")
		end)
	end
	local stay = math.clamp(2.6 + 0.45 * #items, 3.2, 7)
	local t0 = os.clock()
	while not closed and os.clock() - t0 < stay and f.Parent do task.wait(0.05) end
	local out = TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = base * 0.5 })
	out:Play()
	task.wait(0.22) -- (not Completed:Wait(): a tween that never runs must not jam the Notify queue)
	f:Destroy()
end
remotes:WaitForChild("ShopFx").OnClientEvent:Connect(function(key, lines)
	if type(lines) ~= "table" then return end
	Notify.PushShow(function()
		local ok, err = pcall(showReward, key, lines)
		if not ok then warn("[ShopUI] reward banner: " .. tostring(err)) end
		return nil
	end)
end)

---------------------------------------------------------------- buying
local busy = false
local function buy(key: string?)
	if not key or busy then return end
	busy = true
	local ok, okServer, msg = pcall(function() return Buy:InvokeServer(key) end)
	busy = false
	if not ok then okServer, msg = false, "Couldn't reach the server, try again." end
	if msg == "prompt" or type(msg) ~= "string" or msg == "" then return end
	showToast(msg, if okServer then GOOD else BAD)
	if okServer then Sfx.Play("Purchase") else Sfx.Play("Fail") end
end
local function bind(btn: Instance?, keyOf: () -> string?)
	if btn and btn:IsA("GuiButton") then
		btn.Activated:Connect(function() buy(keyOf()) end)
		-- 2026-12-16 (UI audit): the Robux buttons are 41 tall = ~24 px on a phone; touch gets a 44 px+ tap zone
		Responsive.MinTap(btn, function() buy(keyOf()) end)
	end
end
-- 2026-12-16 (UI audit): the item names in the small cases (starter pack, bug jar, odds) were TextScaled down to
-- 7-8 px at 1024x768 and ~5 px on phones. They wrap on 2 lines now, with a minimum size worth at least 9 screen px
-- at the window's current scale (WindowScale), kept in step when the screen size changes. The minimum is capped at
-- 10 units: more does not fit a 63-unit case (TextFits false), so phones (window scale ~0.6) get ~6 px, not 9.
local function readableName(nom: Instance?)
	if not (nom and nom:IsA("TextLabel")) or nom:GetAttribute("Readable") then return end
	nom:SetAttribute("Readable", true)
	nom.TextScaled = true
	nom.TextWrapped = true
	nom.AnchorPoint = Vector2.new(0.5, 1)
	nom.Position = UDim2.new(0.5, 0, 1, -2)
	nom.Size = UDim2.new(1, -4, 0, 32)
	local ic = nom.Parent and (nom.Parent:FindFirstChild("Emoji") or nom.Parent:FindFirstChild("Icone"))
	if ic and ic:IsA("GuiObject") then nom.ZIndex = math.max(nom.ZIndex, ic.ZIndex + 1) end
	local c = nom:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	c.Parent = nom
	local fen = nom:FindFirstAncestor("Fenetre")
	local ws = fen and fen:FindFirstChild("WindowScale")
	local function fit()
		local s = if ws and ws:IsA("UIScale") and ws.Scale > 0 then ws.Scale else 1
		c.MinTextSize = math.clamp(math.ceil(9 / s), 9, 10)
		c.MaxTextSize = 13
	end
	fit()
	if ws then ws:GetPropertyChangedSignal("Scale"):Connect(fit) end
end

---------------------------------------------------------------- featured offer (shop card + popup)
local current = ClientData.Get()
local function featured(): string?
	return Shop.Featured(current, ClientData.ServerNow())
end

-- what one content line looks like in a card: name, tag, worth text, icon, emoji, tint
local function lineLook(line)
	if line.Kind == "Pass" then
		local p = Shop.Passes[line.Pass]
		if line.Pass == "RainbowTongue" then return "Rainbow Tongue", "SKIN", nil, ICON.Tongue end
		return p.Name, "PASS", nil, ICON.Coins
	elseif line.Kind == "Lucky" then
		return "Lucky Yoinks", "x" .. line.N, nil, ICON.Lucky
	elseif line.Kind == "Jar" then
		local jar = Shop.Jars[line.Jar]
		return jar.Name, "x" .. line.N, nil, ICON.Jar
	elseif line.Kind == "CoinPack" then
		local coins = Econ.CoinPackAmount(Econ.Shop.CoinPacks[line.Pack], current.CoinsPerSecond or 0)
		return Econ.Short(coins) .. " Coins", Econ.Short(coins), nil, ICON.Coins
	elseif line.Kind == "Lollipop" then
		local l = Econ.Lollipops[line.Index]
		return l.Name, "LOLLY", '<font color="#7CFF6B">+' .. Econ.Short(l.Power) .. (if Responsive.IsTouch() then "</font> a lick" else "</font> tongue a lick"), nil, "🍭"
	elseif line.Kind == "Skin" then
		return line.Skin .. " Tongue", "EXCLUSIVE", '<font color="#FFD23F">exclusive</font>', ICON.Tongue, nil, GOLD
	end
	return "?", "", nil, nil
end

-- lay n cases out over the space the original 4 used (cloning one if there are more items)
local function layoutCases(container: Instance, prefix: string, n: number): { GuiObject }
	local cases = {}
	for _, c in container:GetChildren() do
		if c:IsA("GuiObject") and c.Name:sub(1, #prefix) == prefix then table.insert(cases, c) end
	end
	for _, c in cases do
		if not c:GetAttribute("OrigX") then
			c:SetAttribute("OrigX", c.Position.X.Offset)
			c:SetAttribute("OrigW", c.Size.X.Offset)
			c:SetAttribute("OrigH", c.Size.Y.Offset)
		end
	end
	table.sort(cases, function(a, b) return a:GetAttribute("OrigX") < b:GetAttribute("OrigX") end)
	local first, last = cases[1], cases[#cases]
	local x0, w0, h0 = first:GetAttribute("OrigX"), first:GetAttribute("OrigW"), first:GetAttribute("OrigH")
	local total = last:GetAttribute("OrigX") - x0 + w0 -- the width the original cards cover
	while #cases < n do
		local c = last:Clone()
		c.Name = prefix .. "Extra" .. #cases
		c:SetAttribute("OrigX", last:GetAttribute("OrigX") + 1)
		c.Parent = container
		table.insert(cases, c)
	end
	-- n cards share that width (a little gap between them), shrinking only when needed
	local scale = math.min(1, total / (n * w0 * 1.06))
	local w = w0 * scale
	local step = if n > 1 then (total - w) / (n - 1) else 0
	for i, c in cases do
		c.Visible = i <= n
		c.Size = UDim2.fromOffset(w, h0 * scale)
		c.Position = UDim2.new(c.Position.X.Scale, x0 + (i - 1) * step, c.Position.Y.Scale, c.Position.Y.Offset)
	end
	return cases
end

local function fillCase(c: Instance, line, withWorth: boolean)
	local name, tag, worthText, icon, emoji, tint = lineLook(line)
	setText(c:FindFirstChild("Nom"), name)
	readableName(c:FindFirstChild("Nom"))
	if not withWorth and Responsive.IsPhone() and c:FindFirstChild("Nom") then
		-- 2026-12-22: the shop card's small cases broke words at 9 px ("Rainbo w", "Jawbre aker"): a wider name there
		local long = 0
		for w in name:gmatch("%S+") do long = math.max(long, #w) end
		c.Nom.Size = UDim2.new(1, if long > 8 then 22 else 5, 0, 32)
	end
	if c:FindFirstChild("Quantite") then
		setText(c.Quantite, tag)
		setText(c:FindFirstChild("Etiquette"), "")
	else
		setText(c:FindFirstChild("Etiquette"), tag)
	end
	local ic = c:FindFirstChild("Icone")
	if ic then
		ic.Visible = icon ~= nil
		if icon then ic.Image = icon end
		ic.ImageColor3 = tint or Color3.new(1, 1, 1)
	end
	local em = c:FindFirstChild("Emoji")
	if emoji and not em and ic then
		em = Instance.new("TextLabel")
		em.Name = "Emoji"
		em.BackgroundTransparency = 1
		em.AnchorPoint, em.Position, em.Size = ic.AnchorPoint, ic.Position, ic.Size
		em.TextScaled = true
		em.ZIndex = ic.ZIndex
		em.Parent = c
	end
	if em then
		em.Visible = emoji ~= nil
		em.Text = emoji or ""
	end
	if withWorth then
		local w = Shop.LineWorth(line)
		setText(c:FindFirstChild("Valeur"), worthText or (if w > 0 then '<font color="#FFE678">worth</font> ' .. w else ""))
	end
end

local function fillOffer(win: Instance, key: string, isPopup: boolean)
	local p = Shop.Products[key]
	local worth, save = Shop.Worth(key), Shop.SavePercent(key)
	local holder = if isPopup then win.Corps.Pack else win
	local cases = layoutCases(holder, "Case_", #p.Contents)
	for i, line in p.Contents do fillCase(cases[i], line, isPopup) end
	setText((if isPopup then win.Entete else win):FindFirstChild("Titre"), p.Name)
	local corps = if isPopup then win.Corps else win
	local old = corps:FindFirstChild("AncienPrix")
	if old then
		old.TextScaled = true
		if not isPopup then old.Size = UDim2.fromOffset(170, 26) end -- room for "separately 414" on one line
		setText(old, "separately <s>" .. worth .. "</s>")
	end
	setText(win:FindFirstChild("Sticker"), "SAVE " .. save .. "%!")
	setButton(corps:FindFirstChild("AchatRobux"), (if isPopup then "BUY " else "") .. p.Robux)
	if isPopup then
		setText(win.Corps.Pack:FindFirstChild("Sous"), if key == "StarterPondPack"
			then "New frogs only! One time offer"
			elseif key == "CosmicBundle" then "One time offer for island explorers!"
			else "One time offer for Garden frogs!")
	end
end

local featuredCard = shopList:WaitForChild("StarterPack")
bind(featuredCard:FindFirstChild("AchatRobux"), featured)
bind(packWin.Corps:FindFirstChild("AchatRobux"), function() return featured() or "StarterPondPack" end)

---------------------------------------------------------------- other cards
local luckyRow = shopList:WaitForChild("LuckyYoinks")
for i, key in Shop.LuckyOrder do
	local card = luckyRow:FindFirstChild("Pack_" .. i)
	if card then
		setButton(card:FindFirstChild("AchatRobux"), tostring(Shop.Products[key].Robux))
		bind(card:FindFirstChild("AchatRobux"), function() return key end)
	end
end
local passRow = shopList:WaitForChild("Gamepasses")
-- v163b: an 8th pass (x2 Luck) in the empty slot beside Pass_7 (row 4, right), cloned from Pass_7.
-- 2026-12-15 (belly removed): Big Belly isn't sold any more, so x2 Luck takes its card (Pass_6, clover icon) and there
-- are 7 cards again (ShopConfig.PassOrder). Cards past PassOrder hide.
do
	local p6 = passRow:FindFirstChild("Pass_6")
	local ic = p6 and p6:FindFirstChild("Icone")
	if ic and ICON.Lucky and Shop.PassOrder[6] == "x2Luck" then ic.Image = ICON.Lucky end
	-- 2026-12-22: the 8th card (Grappling Hook) goes in the empty slot beside Pass_7, cloned from it; a pass with its
	-- own Icon (ShopConfig) shows that picture
	local p7 = passRow:FindFirstChild("Pass_7")
	if #Shop.PassOrder >= 8 and p7 and not passRow:FindFirstChild("Pass_8") then
		local p8 = p7:Clone()
		p8.Name = "Pass_8"
		p8.Position = UDim2.fromOffset(370, p7.Position.Y.Offset)
		p8.Parent = passRow
	end
	for i, key in Shop.PassOrder do
		local card = passRow:FindFirstChild("Pass_" .. i)
		local icon = card and card:FindFirstChild("Icone")
		if icon and Shop.Passes[key].Icon then icon.Image = Shop.Passes[key].Icon end
	end
	for i = #Shop.PassOrder + 1, 8 do
		local card = passRow:FindFirstChild("Pass_" .. i)
		if card then card.Visible = false end
	end
end
for i, key in Shop.PassOrder do
	local card = passRow:FindFirstChild("Pass_" .. i)
	if card then
		local p = Shop.Passes[key]
		setText(card:FindFirstChild("Nom"), p.Name)
		setText(card:FindFirstChild("Description"), p.Blurb)
		bind(card:FindFirstChild("AchatRobux"), function() return key end)
	end
end
for _, cardName in { "BugJar" } do
	local card = shopList:FindFirstChild(cardName)
	if card then
		for _, sz in { "x1", "x3", "x10" } do
			local key = cardName .. "_" .. sz
			local btn = card:FindFirstChild("Achat_" .. sz)
			if btn and Shop.Products[key] then
				setButton(btn, tostring(Shop.Products[key].Robux))
				bind(btn, function() return key end)
			end
		end
	end
end
local boosts = shopList:WaitForChild("Boosts")
for i, key in { "Luck15", "FlySwarm", "RainbowJar" } do
	local card = boosts:FindFirstChild("Boost_" .. i)
	if card then
		setButton(card:FindFirstChild("AchatRobux"), tostring(Shop.Products[key].Robux))
		bind(card:FindFirstChild("AchatRobux"), function() return key end)
	end
end
local coinRow = shopList:WaitForChild("Coins")
for i, key in Shop.CoinOrder do
	local card = coinRow:FindFirstChild("Pack_" .. i)
	if card then
		setButton(card:FindFirstChild("AchatRobux"), tostring(Shop.Products[key].Robux))
		bind(card:FindFirstChild("AchatRobux"), function() return key end)
	end
end
-- v161c (owner: "add the ability to buy strength and tongue for robux"): a Tongue row, cloned from the Coins row
-- (same 3 cards), right after it. The + button by the HUD's studs opens it. (2026-12-15: the Strength row is gone)
local packRows = {}
do
	local coinTitle = shopList:FindFirstChild("Titre_Coins")
	local order = coinRow.LayoutOrder
	for _, c in shopList:GetChildren() do -- make room: everything after Coins moves down 2
		if c:IsA("GuiObject") and c.LayoutOrder > order and not c.Name:match("^Titre_Tongue") and c.Name ~= "Tongue" then
			c.LayoutOrder += 2
		end
	end
	for k, info in { { "Tongue", "Tongue", Shop.TongueOrder, ICON.Tongue } } do
		local name, label, orderList, img = info[1], info[2], info[3], info[4]
		if coinTitle and not shopList:FindFirstChild("Titre_" .. name) then
			local t = coinTitle:Clone()
			t.Name = "Titre_" .. name
			t.LayoutOrder = order + k * 2 - 1
			for _, d in t:GetDescendants() do
				if d:IsA("TextLabel") then d.Text = label end
				if d.Name == "Icone" and d:IsA("ImageLabel") then d.Image = img end -- not the coin
			end
			t.Parent = shopList
		end
		local row = shopList:FindFirstChild(name) or coinRow:Clone()
		row.Name = name
		row.LayoutOrder = order + k * 2
		for i, key in orderList do
			local card = row:FindFirstChild("Pack_" .. i)
			if card then
				local ic = card:FindFirstChild("Icone")
				if ic and ic:IsA("ImageLabel") then ic.Image = img end
				local btn = card:FindFirstChild("AchatRobux")
				for _, d in (btn and btn:GetDescendants() or {}) do
					if d.Name == "CoinIcon" then d:Destroy() end
				end
				setButton(btn, tostring(Shop.Products[key].Robux))
				bind(btn, function() return key end)
			end
		end
		row.Parent = shopList
		packRows[name] = { row = row, keys = orderList, word = " Tongue" }
	end
end
-- scroll the open shop to a row (the HUD + buttons)
local function scrollTo(name: string)
	local target = shopList:FindFirstChild("Titre_" .. name)
	if not target then return end
	-- CanvasPosition is in screen pixels (UIScale included), like AbsolutePosition: move by the measured gap,
	-- again once the window's open bounce is done
	local function nudge()
		shopList.CanvasPosition += Vector2.new(0, target.AbsolutePosition.Y - shopList.AbsolutePosition.Y - 6)
	end
	nudge()
	task.delay(0.4, nudge)
end
local scrollEvent = shopList:FindFirstChild("ScrollTo") or Instance.new("BindableEvent")
scrollEvent.Name = "ScrollTo"
scrollEvent.Parent = shopList
scrollEvent.Event:Connect(scrollTo)

---------------------------------------------------------------- odds (same tables the server rolls)
local function jarRows(jarKey: string)
	local zone = 1
	for i, z in Econ.Zones do
		if (current.Tongue or 0) >= z.Gate then
			for _, c in YC.Critters do if c.Zone == i then zone = i; break end end
		end
	end
	local rows = {}
	for _, o in Shop.Jars[jarKey].Odds do
		local names, emoji = {}, "🐸"
		for name, c in YC.Critters do
			if c.Zone == zone and (c.BaseRarity or c.Rarity) == o[1] then table.insert(names, name); emoji = c.Emoji end
		end
		table.sort(names)
		-- 2026-12-22: the jar's odds are base tiers; show the island's tier name (a Farm "Rare" row says Epic)
		local shown = if YC.ShiftRarity then YC.ShiftRarity(o[1], zone) else o[1]
		table.insert(rows, { Name = table.concat(names, " / "), Rarity = shown, Pct = o[2], Emoji = emoji })
	end
	return rows, Econ.Zones[zone].Name
end
local function pct(n: number): string
	return (if n % 1 == 0 then tostring(n) else string.format("%.1f", n)) .. "%"
end
local function fillOdds(kind: string)
	local rows, zoneName = jarRows("BugJar")
	setText(oddsWin.Entete:FindFirstChild("Titre"), "Bug Jar Odds")
	for i = 1, 5 do
		local c = oddsWin.Corps.Chances:FindFirstChild("Case_" .. i)
		local r = rows[i]
		if c then
			c.Visible = r ~= nil
			if r then
				setText(c:FindFirstChild("Nom"), r.Name)
				readableName(c:FindFirstChild("Nom"))
				setText(c:FindFirstChild("Etiquette"), pct(r.Pct))
				setText(c:FindFirstChild("Emoji"), r.Emoji)
				setText(c:FindFirstChild("Rarete"), r.Rarity)
				if c:FindFirstChild("Rarete") then c.Rarete.TextColor3 = rarityColor(r.Rarity) end
			end
		end
	end
	setText(oddsWin.Corps:FindFirstChild("Note"),
		"Exact odds. Critters come from the best zone you've opened (" .. tostring(zoneName) .. "). Luck boosts only raise Golden / Rainbow chances.")
end
-- the shop cards show the same rows
local function fillCard(cardName: string)
	local card = shopList:FindFirstChild(cardName)
	if not card then return end
	local rows = (jarRows("BugJar"))
	local cases = {}
	for _, c in card:GetChildren() do
		if c:IsA("GuiObject") and c.Name:sub(1, 5) == "Case_" then table.insert(cases, c) end
	end
	table.sort(cases, function(a, b) return a.Position.X.Offset < b.Position.X.Offset end)
	for i, c in cases do
		local r = rows[i]
		c.Visible = r ~= nil
		local chance = card:FindFirstChild("Chance_" .. i)
		if chance then chance.Visible = r ~= nil end
		if r then
			setText(c:FindFirstChild("Nom"), r.Name)
			readableName(c:FindFirstChild("Nom"))
			setText(c:FindFirstChild("Etiquette"), r.Rarity)
			if c:FindFirstChild("Etiquette") then c.Etiquette.TextColor3 = rarityColor(r.Rarity) end
			setText(chance, pct(r.Pct))
			local ic = c:FindFirstChild("Icone")
			local em = c:FindFirstChild("Emoji")
			if not em and ic then
				em = Instance.new("TextLabel")
				em.Name = "Emoji"
				em.BackgroundTransparency = 1
				em.AnchorPoint, em.Position, em.Size = ic.AnchorPoint, ic.Position, ic.Size
				em.TextScaled = true
				em.ZIndex = ic.ZIndex + 1
				em.Parent = c
				ic.Visible = false
			end
			if em then em.Text = r.Emoji end
		end
	end
end
for _, cardName in { "BugJar" } do
	local card = shopList:FindFirstChild(cardName)
	local odds = card and card:FindFirstChild("Odds")
	if odds then odds.Activated:Connect(function() fillOdds(cardName) end) end
	-- v162z (owner: "move the odds button"): ODDS sat on top of the x10 buy button; it moves up to the card's
	-- empty top-right corner, level with the title (the buy buttons keep their spots, their x1/x3/x10 tags clear the %s)
	if odds and card then
		odds.AnchorPoint = Vector2.new(0.5, 0.5)
		odds.Position = UDim2.new(0, card.Size.X.Offset - 60, 0, 28)
	end
end

---------------------------------------------------------------- refresh from data
local function refresh(snap)
	current = snap
	-- featured offer
	local key = featured()
	featuredCard.Visible = key ~= nil
	if key then
		fillOffer(featuredCard, key, false)
		local timer = featuredCard:FindFirstChild("Minuteur")
		if timer then timer.Visible = key == "StarterPondPack" end
	end
	fillOffer(packWin, key or "StarterPondPack", true)
	-- passes: OWNED
	for i, pkey in Shop.PassOrder do
		local card = passRow:FindFirstChild("Pass_" .. i)
		local btn = card and card:FindFirstChild("AchatRobux")
		if btn then
			local owned = Shop.HasPass(snap, pkey)
			setButton(btn, if owned then "OWNED" else tostring(Shop.Passes[pkey].Robux))
			local ic = btn:FindFirstChild("Icone")
			if ic then ic.Visible = not owned end
			pcall(UI.Recolor, btn, if owned then "green" else (btn:GetAttribute("Theme") or "purple"))
		end
	end
	-- coin packs: how many coins YOU get
	for i, ckey in Shop.CoinOrder do
		local card = coinRow:FindFirstChild("Pack_" .. i)
		local pack = Econ.Shop.CoinPacks[Shop.Products[ckey].Contents[1].Pack]
		if card then setText(card:FindFirstChild("Montant"), Econ.Short(Econ.CoinPackAmount(pack, snap.CoinsPerSecond or 0)) .. " Coins") end
	end
	-- v161c: tongue packs: how much YOU get
	for _, pr in packRows do
		for i, key in pr.keys do
			local card = pr.row:FindFirstChild("Pack_" .. i)
			if card then setText(card:FindFirstChild("Montant"), "+" .. Econ.Short(Shop.PackAmount(Shop.Products[key].Contents[1], snap)) .. pr.word) end
		end
	end
	-- Lucky Yoinks you have
	local title = shopList:FindFirstChild("Titre_Lucky Yoinks")
	setText(title and title:FindFirstChild("Texte"), "Lucky Yoinks  (you have " .. ((snap.Items and snap.Items.LuckyYoinks) or 0) .. ")")
	fillCard("BugJar")
end
ClientData.Changed:Connect(refresh)
refresh(ClientData.Get())

-- the featured card's timer, and the offer switching when the 72 h end
task.spawn(function()
	local shown = featured()
	while true do
		task.wait(1)
		local key = featured()
		if key ~= shown then shown = key; refresh(current) end
		if key == "StarterPondPack" then
			local left = (current.FirstJoin or 0) + Shop.Products.StarterPondPack.Hours * 3600 - ClientData.ServerNow()
			local timer = featuredCard:FindFirstChild("Minuteur")
			local h, m, s = math.floor(left / 3600), math.floor(left % 3600 / 60), math.floor(left % 60)
			setText(timer and timer:FindFirstChild("Texte"), ('Ends in <font color="#FFD23F">%d:%02d:%02d</font>'):format(h, m, s))
		end
	end
end)
