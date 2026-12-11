--[[
	ShopUI (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 9: wires every Robux button to ShopService (Remotes.Buy) and fills the shop from ShopConfig.
	  - ⭐ featured card (shop) + Starter Pack popup: the current offer (Starter Pond Pack for 72 h, then
	    the Big Frog Bundle after the tutorial). "separately <s>414</s>" and "SAVE 88%" are computed from
	    real shop prices (ShopConfig.Worth), never made up.
	  - gamepasses show OWNED once you have them; coin packs show how many coins YOU would get.
	  - ODDS: Bug Jar / Decor Crate odds come from ShopConfig (the same table the server rolls).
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

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Buy = remotes:WaitForChild("Buy")

local GOOD = Color3.fromRGB(124, 255, 107)
local BAD = Color3.fromRGB(255, 110, 110)
local GOLD = Color3.fromRGB(255, 210, 63)
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local ICON = {
	Tongue = "rbxassetid://85629782587939", Lucky = "rbxassetid://83040598127035",
	Jar = "rbxassetid://72547337167841", Coins = "rbxassetid://81781760189273",
}

local shopList = pg:WaitForChild("MenuShop"):WaitForChild("Fenetre"):WaitForChild("Corps"):WaitForChild("Liste")
local packWin = pg:WaitForChild("MenuStarterPack"):WaitForChild("Fenetre")
local oddsWin = pg:WaitForChild("MenuOdds"):WaitForChild("Fenetre")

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
local function showToast(msg: string, color: Color3)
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

local panel = Instance.new("TextButton") -- tap to close
panel.Name = "YouGot"
panel.AutoButtonColor = false
panel.Text = ""
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.45)
panel.Size = UDim2.fromOffset(460, 120)
panel.BackgroundColor3 = Color3.fromRGB(30, 20, 45)
panel.BackgroundTransparency = 0.1
panel.Visible = false
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 18)
local panelStroke = Instance.new("UIStroke")
panelStroke.Thickness = 4
panelStroke.Color = GOLD
panelStroke.Parent = panel
local panelScale = Instance.new("UIScale")
panelScale.Parent = panel
local panelText = Instance.new("TextLabel")
panelText.BackgroundTransparency = 1
panelText.Size = UDim2.new(1, -30, 1, -20)
panelText.Position = UDim2.fromOffset(15, 10)
panelText.FontFace = FONT
panelText.TextSize = 24
panelText.TextColor3 = Color3.new(1, 1, 1)
panelText.RichText = true
panelText.TextWrapped = true
panelText.TextYAlignment = Enum.TextYAlignment.Top
panelText.Parent = panel
local panelToken = 0
local HEADINGS = { Daily = "Daily Reward! You got:", FreeChest = "Free Chest! You got:" }
local function showGot(lines: { string }, key: string?)
	panelToken += 1
	local my = panelToken
	gui.Enabled = true
	panelText.Text = '<font color="#FFD23F" size="30">' .. (HEADINGS[key or ""] or "THANK YOU! You got:") .. "</font>\n" .. table.concat(lines, "\n")
	panel.Size = UDim2.fromOffset(460, 70 + 30 * #lines)
	panel.Visible = true
	panelScale.Scale = 0.6
	TweenService:Create(panelScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	Sfx.Play("Perfect", 1, 0.6)
	task.delay(6 + #lines * 0.6, function()
		if my == panelToken then panel.Visible = false end
	end)
end
panel.Activated:Connect(function() panel.Visible = false end)
remotes:WaitForChild("ShopFx").OnClientEvent:Connect(function(key, lines)
	if type(lines) == "table" then showGot(lines, key) end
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
	if not okServer then Sfx.Play("Fail") end
end
local function bind(btn: Instance?, keyOf: () -> string?)
	if btn and btn:IsA("GuiButton") then
		btn.Activated:Connect(function() buy(keyOf()) end)
	end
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
		return l.Name, "LOLLY", '<font color="#7CFF6B">' .. Econ.Short(l.Power) .. "x</font> power", nil, "🍭"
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
-- v163b: an 8th pass (x2 Luck) in the empty slot beside Pass_7 (row 4, right), cloned from Pass_7
do
	local p7 = passRow:FindFirstChild("Pass_7")
	if p7 and not passRow:FindFirstChild("Pass_8") then
		local p8 = p7:Clone()
		p8.Name = "Pass_8"
		p8.Position = UDim2.new(p7.Position.X.Scale, p7.Position.X.Offset + 370, p7.Position.Y.Scale, p7.Position.Y.Offset)
		local ic = p8:FindFirstChild("Icone")
		if ic and ICON.Lucky then ic.Image = ICON.Lucky end
		p8.Parent = passRow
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
for _, cardName in { "BugJar", "DecorCrate" } do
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
-- v161c (owner: "add the ability to buy strength and tongue for robux"): a Strength row and a Tongue row, cloned
-- from the Coins row (same 3 cards), right after it. The + buttons by the HUD's strength / studs open them.
local packRows = {}
do
	local coinTitle = shopList:FindFirstChild("Titre_Coins")
	local order = coinRow.LayoutOrder
	for _, c in shopList:GetChildren() do -- make room: everything after Coins moves down 4
		if c:IsA("GuiObject") and c.LayoutOrder > order and not c.Name:match("^Titre_Strength") and not c.Name:match("^Titre_Tongue") and c.Name ~= "Strength" and c.Name ~= "Tongue" then
			c.LayoutOrder += 4
		end
	end
	for k, info in { { "Strength", "Strength", Shop.StrengthOrder, "rbxassetid://101715782250286" }, { "Tongue", "Tongue", Shop.TongueOrder, ICON.Tongue } } do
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
		packRows[name] = { row = row, keys = orderList, word = if name == "Strength" then " Strength" else " Tongue" }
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
			if c.Zone == zone and c.Rarity == o[1] then table.insert(names, name); emoji = c.Emoji end
		end
		table.sort(names)
		table.insert(rows, { Name = table.concat(names, " / "), Rarity = o[1], Pct = o[2], Emoji = emoji })
	end
	return rows, Econ.Zones[zone].Name
end
local function crateRows()
	local rows = {}
	for _, o in Shop.CrateOdds do
		local d = YC.Decor[o[1]]
		table.insert(rows, { Name = d.Display, Rarity = d.Rarity, Pct = o[2], Emoji = d.Emoji, Key = o[1] })
	end
	return rows
end
-- v162z (owner: "in that menu make it render"): most decor emojis have no icon (EmojiIcons drops them), so the
-- crate card and the ODDS menu showed empty slots. Decor rows now show the real 3D model (as in the Index menu).
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))
local decorCache = {}
local function setDecor3D(holder: Instance, emojiLabel: Instance?, key: string?): boolean
	local old = holder:FindFirstChild("Vue3D")
	if old then old:Destroy() end
	if not key or not (emojiLabel and emojiLabel:IsA("GuiObject")) then return false end
	local m = decorCache[key]
	if m == nil then
		local ok, built = pcall(CritterModels.BuildDecor, key, CFrame.new())
		m = if ok and built then built else false
		if m then
			for _, d in m:GetDescendants() do
				if d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Sparkles") or d:IsA("Fire") then d:Destroy() end
			end
		end
		decorCache[key] = m
	end
	if not m then return false end
	-- an icon EmojiIcons left from the Bug Jar odds (the paw) would sit behind the model
	for _, n in { "_EmojiL", "_EmojiR", "_EmojiW" } do
		local e = emojiLabel:FindFirstChild(n)
		if e then e:Destroy() end
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Vue3D"
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(190, 190, 190)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-1, -2, -1.5)
	vp.AnchorPoint, vp.Position, vp.Size = emojiLabel.AnchorPoint, emojiLabel.Position, emojiLabel.Size
	vp.ZIndex = emojiLabel.ZIndex
	local world = Instance.new("WorldModel")
	world.Parent = vp
	local clone = m:Clone()
	clone.Parent = world
	local cf, size = clone:GetBoundingBox()
	local r = math.max(size.X, size.Y, size.Z) * 0.62 + 0.1
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	local dir = (CFrame.Angles(0, math.rad(35), 0) * CFrame.Angles(math.rad(-22), 0, 0)).LookVector
	cam.CFrame = CFrame.lookAt(cf.Position - dir * (r / math.tan(math.rad(20)) * 1.05), cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = holder
	return true
end
local function pct(n: number): string
	return (if n % 1 == 0 then tostring(n) else string.format("%.1f", n)) .. "%"
end
local function fillOdds(kind: string)
	local rows, zoneName
	if kind == "DecorCrate" then rows = crateRows() else rows, zoneName = jarRows("BugJar") end
	setText(oddsWin.Entete:FindFirstChild("Titre"), if kind == "DecorCrate" then "Decor Crate Odds" else "Bug Jar Odds")
	for i = 1, 5 do
		local c = oddsWin.Corps.Chances:FindFirstChild("Case_" .. i)
		local r = rows[i]
		if c then
			c.Visible = r ~= nil
			if r then
				setText(c:FindFirstChild("Nom"), r.Name)
				setText(c:FindFirstChild("Etiquette"), pct(r.Pct))
				local shown = setDecor3D(c, c:FindFirstChild("Emoji"), r.Key)
				setText(c:FindFirstChild("Emoji"), if shown then "" else r.Emoji)
				setText(c:FindFirstChild("Rarete"), r.Rarity)
				if c:FindFirstChild("Rarete") then c.Rarete.TextColor3 = rarityColor(r.Rarity) end
			end
		end
	end
	setText(oddsWin.Corps:FindFirstChild("Note"), if kind == "DecorCrate"
		then "Exact odds. Luck boosts can also make it <font color=\"#FFD23F\">Golden</font> or <font color=\"#FF7BE0\">Rainbow</font>."
		else "Exact odds. Critters come from the best zone you've opened (" .. tostring(zoneName) .. "). Luck boosts only raise Golden / Rainbow chances.")
end
-- the shop cards show the same rows
local function fillCard(cardName: string)
	local card = shopList:FindFirstChild(cardName)
	if not card then return end
	local rows = if cardName == "DecorCrate" then crateRows() else (jarRows("BugJar"))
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
			if em then
				local shown = setDecor3D(c, em, r.Key)
				em.Text = if shown then "" else r.Emoji
			end
		end
	end
end
for _, cardName in { "BugJar", "DecorCrate" } do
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
	-- v161c: strength / tongue packs: how much YOU get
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
	fillCard("DecorCrate")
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
