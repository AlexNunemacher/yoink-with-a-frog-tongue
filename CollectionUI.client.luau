--[[
	CollectionUI (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 6: fills two menus from real data (they held Phase 1 mock cards until now).
	  MenuCritters: your 📦 Inventory + your pond. Tap a card, then Place / To Inventory / Sell / ✋ / ♥ Favorite;
	                SELL ALL sells your Inventory (favorites kept). The server checks everything (Remotes.CritterAction).
	                2026-12-15 (belly removed): catches go to the Inventory; Place and ⭐ BEST only work in the start
	                area near YOUR pond (MovementConfig.NearPond): away from it they look greyed out with a hint, and
	                the server answers "You must be near your pond!".
	                Tags: ✓ = swimming in your pond, 🔒 = favorite (never sold or swapped out).
	  MenuFrogedex: every critter per zone. Unknown ones show "???". Tap one for its details.
	                2026-12-16: Bugs tab (where the old pond-buff tab was, then All Critters): every bug and power-up
	                pickup with its spinning 3D model, what it gives, where it spawns and its share of the pickups.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 2026-12-16: 44 px tap zones on touch
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local COIN_IMAGE = "rbxassetid://81781760189273" -- the coin picture (session 32: coins/s on every card)
local CritterAction = remotes:WaitForChild("CritterAction")
local ConfirmBox = require(ReplicatedStorage:WaitForChild("ConfirmBox"))
local function sellValue(c) -- same as PondService (60 s of its income, at least 5)
	return math.max(5, math.floor((tonumber(c.Rate) or 0) * Econ.Pond.SELL_SECONDS))
end

local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", c.R * 255, c.G * 255, c.B * 255)
end
local function rarityColor(r: string?): Color3
	local rar = UI.Rarities and UI.Rarities[r or "Common"]
	return rar and rar.color or Color3.new(1, 1, 1)
end
local function setText(label: Instance?, text: string)
	if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then label.Text = text end
end
local function paintCard(card, rarity)
	local bord = card:FindFirstChild("Bord")
	if bord and bord:IsA("UIStroke") then bord.Color = rarityColor(rarity) end
	local icon = card:FindFirstChild("Icone")
	if icon then icon.Image = "" end
end
-- session 36 (v156): a real 3D model in a ViewportFrame "Vue3D" where the emoji was.
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))
local modelCache = {}
-- v157: critters (Critters menu: inventory / pond), built WITH their mutation so you can see it
local function critterModel(name: string, critterMutation: string?): Model?
	if critterMutation == nil then return nil end
	local key = "C:" .. name .. ":" .. tostring(critterMutation)
	local m = modelCache[key]
	if m == nil then
		local ok, built = pcall(function()
			return CritterModels.Build(name, CFrame.new(), { mutation = if critterMutation == "" then nil else critterMutation })
		end)
		m = if ok and built then built else false
		if m then
			for _, d in m:GetDescendants() do
				if d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Sparkles") or d:IsA("Fire") then d:Destroy() end
			end
		end
		modelCache[key] = m
	end
	return if m then m:Clone() else nil
end
local function setModel3D(holder: GuiObject, emojiLabel: Instance?, name: string?, known: boolean, z: number?, critterMutation: string?)
	local vp = holder:FindFirstChild("Vue3D")
	if vp then vp:Destroy() end
	local m = name and critterModel(name, critterMutation)
	if emojiLabel and emojiLabel:IsA("GuiObject") then emojiLabel.Visible = m == nil end
	if not m then return end
	vp = Instance.new("ViewportFrame")
	vp.Name = "Vue3D"
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(190, 190, 190)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-1, -2, -1.5)
	if emojiLabel and emojiLabel:IsA("GuiObject") then
		vp.AnchorPoint, vp.Position = emojiLabel.AnchorPoint, emojiLabel.Position
		vp.Size = UDim2.new(emojiLabel.Size.X.Scale, emojiLabel.Size.X.Offset * 1.25, emojiLabel.Size.Y.Scale, emojiLabel.Size.Y.Offset * 1.25)
		vp.ZIndex = z or emojiLabel.ZIndex
	end
	if not known then
		vp.ImageColor3 = Color3.new(0, 0, 0)
		vp.ImageTransparency = 0.15
	end
	local world = Instance.new("WorldModel")
	world.Parent = vp
	m.Parent = world
	local cf, size = m:GetBoundingBox()
	local r = math.max(size.X, size.Y, size.Z) * 0.62 + 0.1
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	local dist = r / math.tan(math.rad(20)) * 1.05
	local dir = (CFrame.Angles(0, math.rad(35), 0) * CFrame.Angles(math.rad(-22), 0, 0)).LookVector
	cam.CFrame = CFrame.lookAt(cf.Position - dir * dist, cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = holder
end

local function ensureEmoji(card, template)
	local e = card:FindFirstChild("Emoji")
	if not e and template then
		e = template:Clone()
		e.Parent = card
	end
	return e
end

---------------------------------------------------------------- Critters menu
do
	local fen = pg:WaitForChild("MenuCritters"):WaitForChild("Fenetre")
	local grid = fen.Corps.Grille
	local actions = fen.Corps.Actions
	local selLabel = actions.Selection
	local infoValue = actions.Info:FindFirstChild("Valeur")
	local sellAll = fen.Entete:FindFirstChild("ToutVendre")
	local capacity = fen.Capacite:FindFirstChild("Texte")
	-- the dark stats bar: almost as wide as the window so Pond · Inventory both fit with room
	do
		local pill = fen.Capacite
		pill.AnchorPoint = Vector2.new(0.5, pill.AnchorPoint.Y)
		pill.Position = UDim2.new(0.5, 0, pill.Position.Y.Scale, pill.Position.Y.Offset)
		pill.AutomaticSize = Enum.AutomaticSize.None
		pill.Size = UDim2.new(0, 630, 0, pill.Size.Y.Offset + 4)
		if capacity then
			capacity.AutomaticSize = Enum.AutomaticSize.None
			capacity.AnchorPoint = Vector2.new(0.5, 0.5)
			capacity.Position = UDim2.fromScale(0.5, 0.5)
			capacity.Size = UDim2.new(1, -24, 1, -6)
			capacity.TextScaled = true
			capacity.TextWrapped = false
		end
	end
	local template = grid:FindFirstChild("Case_1"):Clone()
	local emojiTemplate = template:FindFirstChild("Emoji")
	for _, c in grid:GetChildren() do
		if c:IsA("GuiButton") then c:Destroy() end
	end

	local selected: string? = nil
	local lastSig = ""
	local cards = {}
	local byId = {}
	local whereOf = {} -- id -> "Pond" | "Inventory"
	local flashUntil = 0
	local tab = "Inventory" -- Inventory | Pond: only that group's critters show (2026-12-15: the Belly tab is gone)
	local lastSnap = nil

	-- action row: [emoji + selected critter] then only the buttons that critter's group can use
	local function paintBtn(btn, theme: string)
		pcall(UI.Recolor, btn, theme)
	end
	local function fitText(btn)
		for _, n in { "Texte", "Ombre" } do
			local t = btn:FindFirstChild(n)
			if t and t:IsA("TextLabel") then
				t.TextWrapped = false
				t.TextScaled = true
				t.AnchorPoint = Vector2.new(0.5, 0.5)
				t.Size = UDim2.new(1, -14, 0, 30)
				t.Position = UDim2.new(0.5, 0, 0.5, if n == "Ombre" then -1 else -3)
			end
		end
	end
	local holdBtn = actions.Favori:Clone()
	holdBtn.Name = "Tenir"
	holdBtn.Parent = actions
	UI.SetButtonText(holdBtn, "✋")
	paintBtn(holdBtn, "orange")
	local toInvBtn = actions.Placer:Clone()
	toInvBtn.Name = "Ranger"
	toInvBtn.Parent = actions
	UI.SetButtonText(toInvBtn, "To Inventory")
	paintBtn(toInvBtn, "purple")
	UI.SetButtonText(actions.Placer, "Place")
	paintBtn(actions.Placer, "blue")
	for _, b in { actions.Placer, toInvBtn, actions.Vendre, holdBtn, actions.Favori } do
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		fitText(b)
	end
	-- left side: big emoji of the selected critter, its name/where, and its coins/s
	local preview = Instance.new("TextLabel")
	preview.Name = "Apercu"
	preview.BackgroundTransparency = 1
	preview.Size = UDim2.fromOffset(52, 52)
	preview.Position = UDim2.fromOffset(8, 16)
	preview.TextScaled = true
	preview.Text = ""
	preview.Parent = actions
	selLabel.AnchorPoint = Vector2.new(0, 0.5)
	selLabel.Position = UDim2.fromOffset(64, 30)
	local LABEL_W = if Responsive.IsPhone() then 206 else 128 -- 2026-12-22: up to the buttons on a phone (the name was ~7 px)
	selLabel.Size = UDim2.fromOffset(LABEL_W, 34)
	selLabel.TextScaled = true
	selLabel.TextXAlignment = Enum.TextXAlignment.Left
	actions.Info.AnchorPoint = Vector2.new(0, 0.5)
	actions.Info.Position = UDim2.fromOffset(64, 62)
	actions.Info.Size = UDim2.fromOffset(LABEL_W, 20)
	local BIG = if Responsive.IsPhone() then 68 else 0 -- 2026-12-22: ~40 px on a phone (they were 31 x 33 px)
	local BTN_W = { [actions.Placer] = 100, [toInvBtn] = 118, [actions.Vendre] = 76, [holdBtn] = math.max(52, BIG), [actions.Favori] = math.max(52, BIG) }
	local ACTIONS = {
		Pond = { toInvBtn, actions.Vendre, holdBtn, actions.Favori },
		Inventory = { actions.Placer, actions.Vendre, holdBtn, actions.Favori },
	}
	local function layoutActions(where: string?)
		local list = (where and ACTIONS[where]) or {}
		for b in BTN_W do b.Visible = table.find(list, b) ~= nil end
		local x = 626
		for i = #list, 1, -1 do
			local b = list[i]
			local w = BTN_W[b]
			b.Size = UDim2.fromOffset(w, math.max(56, BIG))
			b.Position = UDim2.fromOffset(x - w / 2, 42)
			x -= w + 6
		end
	end
	layoutActions(nil)

	-- tabs over the grid: 📦 Inventory · 💧 Pond (2026-12-15: the Belly tab is gone) + the "go to your pond" hint
	-- (session 30b: everything starts 12 px lower so the stats bar never covers the tabs)
	grid.Position = UDim2.fromOffset(grid.Position.X.Offset, 72)
	grid.Size = UDim2.fromOffset(grid.Size.X.Offset, 236)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "Onglets"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(14, 28)
	tabBar.Size = UDim2.fromOffset(632, 40)
	tabBar.Parent = fen.Corps
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0, 8)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.VerticalAlignment = Enum.VerticalAlignment.Center
	tl.Parent = tabBar
	local tabBtns = {}
	local TAB_COLORS = { Pond = "blue", Inventory = "purple" }
	local TAB_W = { Pond = 200, Inventory = 236 }
	local rebuild -- forward
	for i, name in { "Inventory", "Pond" } do
		local b = actions.Vendre:Clone()
		b.Name = "Onglet_" .. name
		b.Visible = true -- cloned from Sell, which is hidden until a critter is picked
		b.AnchorPoint = Vector2.new(0, 0)
		b.Position = UDim2.new()
		b.Size = UDim2.fromOffset(TAB_W[name], 38)
		b.LayoutOrder = i
		b.Parent = tabBar
		paintBtn(b, TAB_COLORS[name])
		local function pick()
			tab = name
			selected = nil
			lastSig = ""
			if lastSnap then rebuild(lastSnap) end
		end
		b.Activated:Connect(pick)
		Responsive.MinTap(b, pick) -- 2026-12-16 (UI audit): 38 tall = ~21 px on a phone; 44 px+ tap zone on touch
		tabBtns[name] = b
	end
	local function paintTabs(counts)
		for name, b in tabBtns do
			local label = (if name == "Inventory" then "📦 Inventory" else "💧 Pond") .. (if counts[name] then " (" .. counts[name] .. ")" else "")
			UI.SetButtonText(b, label)
			for _, n in { "Texte", "Ombre" } do
				local t = b:FindFirstChild(n)
				if t and t:IsA("TextLabel") then
					t.TextWrapped = false
					t.TextScaled = true
					t.AnchorPoint = Vector2.new(0.5, 0.5)
					t.Size = UDim2.new(1, -18, 0, 26)
					t.Position = UDim2.new(0.5, 0, 0.5, if n == "Ombre" then -1 else -3)
				end
			end
			b.ImageTransparency = 0
			local scale = b:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", b)
			scale.Scale = if name == tab then 1.06 else 0.92
			local face = b:FindFirstChild("Face")
			if face and face:IsA("CanvasGroup") then face.GroupTransparency = if name == tab then 0 else 0.3 end
		end
	end

	-- 2026-12-15: away from your pond, Place and ⭐ BEST are greyed out and this hint sits right of the tabs
	local hint = Instance.new("TextLabel")
	hint.Name = "IndicePond"
	hint.BackgroundTransparency = 1
	hint.LayoutOrder = 9
	hint.Size = UDim2.fromOffset(632 - TAB_W.Inventory - TAB_W.Pond - 2 * tl.Padding.Offset, 34)
	hint.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	hint.TextScaled = true
	hint.TextWrapped = true
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextColor3 = Color3.fromRGB(255, 200, 90)
	hint.Text = "🏠 Go to your pond to place critters"
	hint.Visible = false
	local hs = Instance.new("UIStroke"); hs.Thickness = 2; hs.Color = Color3.fromRGB(60, 30, 0); hs.Parent = hint
	local hc = Instance.new("UITextSizeConstraint"); hc.MaxTextSize = 18; hc.Parent = hint
	hint.Parent = tabBar
	local nearPond = false -- updated by the loop below
	local placeButtons = { actions.Placer } -- + ⭐ BEST (made further down)
	local function paintNear()
		hint.Visible = not nearPond and tab == "Inventory"
		for _, b in placeButtons do pcall(UI.SetDisabled, b, not nearPond) end
	end

	local WHERE_TEXT = { Pond = "in your pond", Inventory = "in your inventory" }
	local function describe(c)
		local tag = (if c.Mutation then c.Mutation .. " " else "") .. c.Name
		return '<font color="' .. (c.MutationColor or hex(rarityColor(c.Rarity))) .. '">' .. tag .. "</font>\n"
			.. '<font color="#B8C0CC">' .. (WHERE_TEXT[whereOf[c.Id]] or "") .. "</font>"
	end

	local SEL_COLOR = Color3.fromRGB(255, 230, 60)
	local function showSelection()
		local c = selected and byId[selected]
		-- the tapped card gets a thick yellow border, grows a little and says "SELECTED"
		for id, card in cards do
			local on = id == selected
			local s = card:FindFirstChild("Lisere") and card.Lisere:FindFirstChild("Selection")
			if s then s.Enabled = on end
			local bord = card:FindFirstChild("Bord")
			if bord and bord:IsA("UIStroke") then
				if bord:GetAttribute("BaseThick") == nil then
					bord:SetAttribute("BaseThick", bord.Thickness)
					bord:SetAttribute("BaseColor", bord.Color)
				end
				bord.Thickness = if on then 5 else bord:GetAttribute("BaseThick")
				bord.Color = if on then SEL_COLOR else bord:GetAttribute("BaseColor")
			end
			local sc = card:FindFirstChild("SelScale") or Instance.new("UIScale")
			sc.Name = "SelScale"
			sc.Scale = if on then 1.06 else (if selected then 0.95 else 1)
			sc.Parent = card
			local tag = card:FindFirstChild("SelTag")
			if on and not tag then
				tag = Instance.new("TextLabel")
				tag.Name = "SelTag"
				tag.BackgroundColor3 = SEL_COLOR
				tag.TextColor3 = Color3.fromRGB(40, 30, 10)
				tag.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
				tag.Text = "SELECTED"
				tag.TextScaled = true
				tag.AnchorPoint = Vector2.new(0.5, 0.5)
				tag.Position = UDim2.new(0.5, 0, 0, 0)
				tag.Size = UDim2.new(0.8, 0, 0, 20)
				tag.ZIndex = 20
				local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0, 8); cr.Parent = tag
				tag.Parent = card
			elseif tag then tag.Visible = on end
		end
		local where = c and whereOf[c.Id]
		layoutActions(where)
		local snap = ClientData.Get()
		UI.SetButtonText(holdBtn, if c and snap and snap.Held == c.Id then "✋✓" else "✋")
		UI.SetButtonText(actions.Favori, if c and c.Favorite then "♥✓" else "♥")
		for _, b in { holdBtn, actions.Favori } do fitText(b) end
		local info = c and Config.Critters[c.Name]
		preview.Text = if info then info.Emoji else ""
		if os.clock() < flashUntil then return end
		selLabel.RichText = true
		selLabel.Text = if c then describe(c) else "Tap a critter to pick it"
		setText(infoValue, if c then Econ.Short(c.Rate or 0) .. "/s" else "-")
	end

	local function flash(msg: string?)
		if not msg or msg == "" then return end
		flashUntil = os.clock() + 2.5
		selLabel.RichText = false
		selLabel.Text = msg
		task.delay(2.6, function()
			if os.clock() >= flashUntil then showSelection() end
		end)
	end

	function rebuild(snap)
		if not snap then return end
		lastSnap = snap
		local pond = (snap.Pond and snap.Pond.Critters) or {}
		local inv = snap.Inventory or {}
		local sig = {}
		for _, c in pond do table.insert(sig, c.Id .. (if c.Favorite then "f" else "")) end
		table.insert(sig, "|")
		for _, c in inv do table.insert(sig, c.Id .. (if c.Favorite then "f" else "")) end
		local s = table.concat(sig, ",") .. "#" .. tostring(snap.Pond and snap.Pond.Slots) .. "#" .. tostring(snap.Pond and snap.Pond.Size) .. tostring(snap.Held) .. tab
		if s == lastSig then return end
		lastSig = s

		for _, card in cards do card:Destroy() end
		table.clear(cards)
		table.clear(byId)
		local order = 0
		table.clear(whereOf)
		local function addCard(c, where)
			local inPond = where == "Pond"
			whereOf[c.Id] = where
			if tab ~= where then return end
			order += 1
			byId[c.Id] = c
			local card = template:Clone()
			card.Name = "Case_" .. order
			card.LayoutOrder = order
			card:SetAttribute("Critter", c.Name)
			card:SetAttribute("Id", c.Id)
			paintCard(card, c.Rarity)
			local info = Config.Critters[c.Name]
			local e = ensureEmoji(card, emojiTemplate)
			setText(e, info and info.Emoji or "❓")
			setText(card:FindFirstChild("Nom"), c.Name)
			local tag = card:FindFirstChild("Etiquette")
			if tag then
				local sizeWord = if c.Size and c.Size ~= "Normal" then c.Size else nil
				-- 2026-12-22: phones: two lines ("RAINBOW · HUGE" on one line was 7 px)
				local two = Responsive.IsPhone() and c.Mutation and sizeWord
				local word = if c.Mutation and sizeWord then c.Mutation .. (if two then "\n" else " · ") .. sizeWord else c.Mutation or sizeWord
				if two then tag.Size = UDim2.fromOffset(tag.Size.X.Offset, 32) end
				tag.AutomaticSize = Enum.AutomaticSize.X
				tag.Visible = word ~= nil
				tag.Text = word and string.upper(word) or ""
				if c.MutationColor then tag.TextColor3 = Color3.fromHex(c.MutationColor) end
			end
			-- session 32: the critter sits higher, the name under it, and a big coin + coins/s row along the bottom
			local q = card:FindFirstChild("Quantite")
			if q then q.Visible = false end
			for _, k in { "Emoji", "Icone" } do
				local g = card:FindFirstChild(k)
				if g then g.AnchorPoint = Vector2.new(0.5, 0.5); g.Position = UDim2.new(0.5, 0, 0, 40); g.Size = UDim2.fromOffset(58, 58) end
			end
			-- v157: the real 3D critter, mutation look and all; bigger sizes sit bigger in the card
			setModel3D(card, card:FindFirstChild("Emoji"), c.Name, true, nil, c.Mutation or "")
			local vp = card:FindFirstChild("Vue3D")
			if vp then
				local k = math.clamp(0.8 + 0.12 * math.log(Config.CritterScale(c.Size)) / math.log(1.2), 0.75, 1.35)
				vp.Size = UDim2.fromOffset(72 * k, 72 * k)
			end
			local nom = card:FindFirstChild("Nom")
			if nom then nom.AnchorPoint = Vector2.new(0.5, 0); nom.Position = UDim2.new(0.5, 0, 0, 71); nom.Size = UDim2.new(1, -10, 0, 17) end
			local row = Instance.new("Frame")
			row.Name = "CoinRow"
			row.AnchorPoint = Vector2.new(0.5, 1)
			row.Position = UDim2.new(0.5, 0, 1, -5)
			row.Size = UDim2.new(1, -10, 0, 28)
			row.BackgroundColor3 = Color3.fromRGB(25, 22, 35)
			row.BackgroundTransparency = 0.25
			row.ZIndex = 7
			local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 8); rc.Parent = row
			local coin = Instance.new("ImageLabel")
			coin.BackgroundTransparency = 1
			coin.Image = COIN_IMAGE
			coin.AnchorPoint = Vector2.new(0, 0.5)
			coin.Position = UDim2.new(0, 3, 0.5, 0)
			coin.Size = UDim2.fromOffset(24, 24)
			coin.ZIndex = 8
			coin.Parent = row
			local amt = Instance.new("TextLabel")
			amt.BackgroundTransparency = 1
			amt.AnchorPoint = Vector2.new(0, 0.5)
			amt.Position = UDim2.new(0, 30, 0.5, 0)
			amt.Size = UDim2.new(1, -33, 0, 22)
			amt.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
			amt.TextScaled = true
			amt.TextXAlignment = Enum.TextXAlignment.Left
			amt.TextColor3 = Color3.fromRGB(255, 214, 64)
			amt.Text = Econ.Short(c.Rate or 0) .. "/s"
			amt.ZIndex = 8
			local st = Instance.new("UIStroke"); st.Thickness = 1.5; st.Color = Color3.fromRGB(60, 35, 0); st.Parent = amt
			amt.Parent = row
			row.Parent = card
			-- the ✓ (in pond) and lock (favorite) badges move to the top-right so they don't cover the coins
			for i, k in { "Coche", "Cadenas" } do
				local g = card:FindFirstChild(k)
				if g then g.AnchorPoint = Vector2.new(0.5, 0.5); g.Position = UDim2.new(1, -15, 0, 15 + (i - 1) * 28); g.Size = UDim2.fromOffset(28, 28) end
			end
			if card:FindFirstChild("Coche") then card.Coche.Visible = inPond end
			if card:FindFirstChild("Cadenas") then card.Cadenas.Visible = c.Favorite == true end
			-- 2026-12-22: phones: no box (the tab already says Inventory; it covered the start of long names), the hand sits higher
			local phone = Responsive.IsPhone()
			local mark = (if where == "Inventory" and not phone then "📦" else "") .. (if snap.Held == c.Id then "✋" else "")
			if mark ~= "" then
				local m = Instance.new("TextLabel")
				m.Name = "Marque"
				m.BackgroundTransparency = 1
				m.Size = UDim2.fromOffset(40, 26)
				m.Position = UDim2.new(0, 4, 1, if phone then -78 else -52)
				m.TextScaled = true
				m.Text = mark
				m.ZIndex = 10
				m.Parent = card
			end
			card.Parent = grid
			card.Activated:Connect(function()
				selected = c.Id
				showSelection()
			end)
			cards[c.Id] = card
		end
		-- session 32: richest first (coins/s, highest to lowest)
		local function byRate(list)
			local t = table.clone(list)
			table.sort(t, function(a, b) return (tonumber(a.Rate) or 0) > (tonumber(b.Rate) or 0) end)
			return t
		end
		for _, c in byRate(inv) do addCard(c, "Inventory") end
		for _, c in byRate(pond) do addCard(c, "Pond") end
		if selected and not byId[selected] then selected = nil end
		paintTabs({ Pond = #pond, Inventory = #inv })

		local sellable = 0
		for _, c in inv do if not c.Favorite then sellable += 1 end end
		if sellAll then
			UI.SetButtonText(sellAll, "SELL " .. sellable)
			-- v163i (owner: "remove the sell 0 button it does nothing"): only when your Inventory has critters to sell
			-- (2026-12-15: was your belly)
			sellAll.Visible = sellable > 0
		end
		if capacity then
			capacity.RichText = true
			local invMax = Econ.INVENTORY_SLOTS or 100
			capacity.Text = ('Pond <font color="#7CFF6B">%d / %d</font>   ·   Inventory <font color="%s">%d / %d</font>')
				:format(#pond, snap.Pond and Econ.PondSlots(snap) or 0, if #inv >= invMax then "#FF8C8C" else "#C99BFF", #inv, invMax)
		end
		showSelection()
		paintNear()
	end

	local function act(action)
		if action ~= "SellAll" and not selected then return flash("Tap a critter first") end
		-- Phase 10: "Are you sure?" before selling
		if action == "Sell" then
			local c = byId[selected]
			if c and not c.Favorite then
				local name = (if c.Mutation then c.Mutation .. " " else "") .. (c.Size and c.Size ~= "Normal" and (c.Size .. " ") or "") .. c.Name
				if not ConfirmBox.Ask({ Title = "SELL " .. string.upper(c.Name) .. "?",
					Text = "Sell your " .. name .. " " .. (c.Emoji or "") .. ' for <font color="#FFD23F">' .. Econ.Short(sellValue(c)) .. " coins</font>?\nYou can't get it back!",
					Yes = "SELL", No = "KEEP", Color = Color3.fromRGB(255, 120, 80) }) then return false end
			end
		elseif action == "SellAll" then
			local snap = ClientData.Get()
			local n, coins = 0, 0
			for _, c in (snap and snap.Inventory) or {} do
				if not c.Favorite then n += 1; coins += sellValue(c) end
			end
			if n > 0 and not ConfirmBox.Ask({ Title = "SELL ALL?",
				Text = "Sell " .. n .. " critter" .. (if n > 1 then "s" else "") .. ' in your Inventory for <font color="#FFD23F">' .. Econ.Short(coins) .. " coins</font>?\n(♥ favorites are kept)",
				Yes = "SELL", No = "KEEP", Color = Color3.fromRGB(255, 120, 80) }) then return false end
		end
		local ok, msg = CritterAction:InvokeServer(action, selected)
		flash(msg)
		return ok
	end
	-- (Tap = Activated + a 44 px tap zone on touch, 2026-12-22)
	Responsive.Tap(actions.Placer, function() act("ToPond") end)
	Responsive.Tap(toInvBtn, function() act("ToInventory") end)
	Responsive.Tap(holdBtn, function() act("Hold") end)
	Responsive.Tap(actions.Vendre, function() if act("Sell") then selected = nil end end)
	Responsive.Tap(actions.Favori, function() act("Favorite") end)
	if sellAll then Responsive.Tap(sellAll, function() act("SellAll") end) end
	-- EQUIP BEST (green, left of Sell All): fills the pond with your top earners from pond + inventory (near your pond)
	if sellAll then
		paintBtn(sellAll, "orange") -- no red buttons in this menu
		local eq = sellAll:Clone()
		eq.Name = "EquipBest"
		-- header: [title] [⭐ EQUIP BEST] [SELL ALL] [X]
		-- session 30: condensed so nothing touches the title or the X (X starts at 591)
		sellAll.Size = UDim2.fromOffset(120, 48)
		sellAll.Position = UDim2.fromOffset(518, 37)
		eq.Size = UDim2.fromOffset(130, 48)
		eq.Position = UDim2.fromOffset(387, 37)
		eq.Parent = sellAll.Parent
		paintBtn(eq, "green")
		UI.SetButtonText(eq, "⭐ BEST")
		Motion.BindButton(eq, 1.05, nil)
		Responsive.Tap(eq, function() -- 2026-12-17: ~26 px on a phone, 44 px tap zone
			local ok, msg = CritterAction:InvokeServer("EquipBest")
			flash(msg)
		end)
		table.insert(placeButtons, eq)
	end

	-- 2026-12-15: are you in the start area near YOUR pond? (the server checks again: this only greys the buttons)
	local Move = require(ReplicatedStorage:WaitForChild("MovementConfig"))
	local pondsFolder = workspace:WaitForChild("Map"):WaitForChild("PlayerPonds")
	task.spawn(function()
		while true do
			local i = player:GetAttribute("Pond")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local now = root ~= nil and Move.NearPond(root.Position, i and pondsFolder:FindFirstChild("Pond_" .. i))
			if now ~= nearPond then
				nearPond = now
				paintNear()
			end
			task.wait(0.4)
		end
	end)
	paintNear()

	ClientData.Changed:Connect(rebuild)
	task.spawn(function() rebuild(ClientData.Get()) end)
end

---------------------------------------------------------------- Frogedex
do
	local fen = pg:WaitForChild("MenuFrogedex"):WaitForChild("Fenetre")
	local body = fen.Corps
	local grid = body.Grille
	local detail = body.Detail
	local progress = body.Progression
	local template = grid:FindFirstChild("Carte_2"):Clone()
	local emojiTemplate = template:FindFirstChild("Emoji")
	for _, c in grid:GetChildren() do
		if c:IsA("GuiButton") then c:Destroy() end
	end
	local ZONE_TABS = { Pond = 1, Garden = 2, Farm = 3, Jungle = 4, Safari = 5, Arctic = 6, -- v158: + the 9 new islands (Zones is a scrolling list now)
		Desert = 7, Haunted = 8, Reef = 9, Dino = 10, Circus = 11, Volcano = 12, Sakura = 13, Cosmic = 14, Celestial = 15 }
	local zone = 1
	local category = "Critters" -- or "Bugs" (2026-12-16: every bug and power-up pickup)
	local recompense = detail:FindFirstChild("Recompense") -- 2026-12-15: now the "Frogedex 40 / 119 · Sets 2 / 15" line
	if recompense then recompense.Visible = false end

	---------------------------------------------------------------- island SET REWARD panel
	-- 2026-12-15 (owner: "make the set reward more obvious and make it stand out. So players are inclined to complete
	-- the set reward because they see it and know it's there ... make sure the reward is worth it"): under the critter
	-- grid, a big gold panel for the island you're looking at: COMPLETE THE SET! + what it gives (coins, tongue,
	-- +% coins & luck forever, a title: EconomyConfig.DexSetRewards), every critter of the set (caught = 3D, missing =
	-- black silhouette + "?"), X / Y caught, and a CLAIM button that pulses once the set is done (Remotes.DexClaim,
	-- Main server). Zone tabs and the HUD Frogedex button get a red "!" while a set reward waits, a crown once claimed.
	local TweenService = game:GetService("TweenService")
	local DexClaim = remotes:WaitForChild("DexClaim", 30)
	local IMG = { Coin = "rbxassetid://81781760189273", Tongue = "rbxassetid://85629782587939",
		Trophy = "rbxassetid://85191169051998", Crown = "rbxassetid://99075977473111" }
	local okBrick, BrickCritters = pcall(function() return require(ReplicatedStorage:WaitForChild("BrickCritters", 5)) end)
	local function has3D(name: string): boolean -- DuckAnimator can show it as a 3D model (so also as a silhouette)
		if CritterModels.Has and CritterModels.Has(name) then return true end
		return okBrick and type(BrickCritters) == "table" and BrickCritters.Kinds ~= nil and BrickCritters.Kinds[name] ~= nil
	end
	local sounds = fen.Parent:FindFirstChild("Sons")
	local GRID_SIZE_FULL = grid.Size
	-- (owner, same day: "make sure the new noti fits within its whitespace") the card has its own strip at the bottom of
	-- the middle column: inside the grid's column, bottom flush with the detail panel, nothing overflowing; the grid
	-- above it gets shorter (2 full rows + a peek of the next, it scrolls). It lives inside the window, whose UIScale
	-- (WindowScale) fits the whole window to every screen, so the card fits on phone, laptop and 1080p alike.
	local GRID_X, GRID_W = grid.Position.X.Offset, grid.Size.X.Offset -- 134, 452
	local CARD_BOTTOM = detail.Position.Y.Offset + detail.Size.Y.Offset -- 406
	local PX, PW, PH = GRID_X + 8, GRID_W - 12, 128
	local PY = CARD_BOTTOM - PH -- 278
	local GRID_H_SET = PY - 8 - grid.Position.Y.Offset -- 266
	local GOLD_STROKE = Color3.fromRGB(95, 40, 0)
	local set = { state = "" }
	do
		local p = UI.StudPanel(body, { Name = "SetReward", Size = UDim2.fromOffset(PW, PH), Position = UDim2.fromOffset(PX, PY), Gradient = "gold", ZIndex = 4 })
		set.panel = p
		local ar = Instance.new("UIAspectRatioConstraint")
		ar.AspectRatio = PW / PH
		ar.Parent = p
		set.glowStroke = p:FindFirstChildOfClass("UIStroke") -- the card's own border: pulses gold while the reward waits
		set.strokeColor = set.glowStroke and set.glowStroke.Color
		-- a shine that sweeps across every few seconds
		local clip = Instance.new("Frame")
		clip.Name = "Brille"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.new(1, -6, 1, -6)
		clip.Position = UDim2.fromOffset(3, 3)
		clip.ZIndex = 5
		clip.Parent = p
		local shine = Instance.new("Frame")
		shine.Name = "Reflet"
		shine.BackgroundColor3 = Color3.new(1, 1, 1)
		shine.BorderSizePixel = 0
		shine.Size = UDim2.new(0, 110, 1, 0)
		shine.Position = UDim2.fromOffset(-140, 0)
		shine.ZIndex = 5
		local sg = Instance.new("UIGradient")
		sg.Rotation = 20
		sg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.45, 0.6),
			NumberSequenceKeypoint.new(0.55, 0.6), NumberSequenceKeypoint.new(1, 1) })
		sg.Parent = shine
		shine.Parent = clip
		set.shine = shine
		-- row 1: spinning sunburst (clipped to the card) + trophy, title, coin and tongue chips; row 2: the bonus line;
		-- row 3: the set's critters + X / Y caught on the left, the LEFT / CLAIM button on the right
		local sun = UI.Sunburst(clip, 116, { Position = UDim2.fromOffset(31, 31), Transparency = 0.3, ZIndex = 5, Color = Color3.fromRGB(255, 250, 210) })
		Motion.Spin(sun, 30)
		local trophy = UI.Image(p, IMG.Trophy, { Name = "Icone", Size = UDim2.fromOffset(54, 54), Position = UDim2.fromOffset(34, 34), Rotation = -10, ZIndex = 7 })
		Motion.Sway(trophy, 5, 1.8)
		set.trophy = trophy
		set.island = UI.Text(p, "", { Name = "Ile", Size = UDim2.fromOffset(192, 15), Position = UDim2.fromOffset(164, 13), Max = 14,
			Stroke = GOLD_STROKE, Thickness = 2, Color = Color3.fromRGB(255, 246, 205), ZIndex = 8 })
		set.title, set.titleShadow = UI.ShadowText(p, "COMPLETE THE SET!", { Name = "Titre", ShadowName = "TitreOmbre", Size = UDim2.fromOffset(192, 26),
			Position = UDim2.fromOffset(164, 35), Max = 26, Stroke = GOLD_STROKE, Thickness = 2.6, ZIndex = 8 })
		local function chip(name, x, icon, color)
			local b = UI.InsetBox(p, { Name = name, Size = UDim2.fromOffset(84, 32), Position = UDim2.fromOffset(x, 7), ZIndex = 8, Transparency = 0.15 })
			UI.Image(b, icon, { Name = "Icone", Size = UDim2.fromOffset(24, 24), Position = UDim2.new(0, 15, 0.5, 0), Rotation = -8, ZIndex = 10 })
			return UI.Text(b, "", { Name = "Valeur", Size = UDim2.new(1, -32, 1, -8), Position = UDim2.new(0, 28, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5),
				AlignX = Enum.TextXAlignment.Left, Max = 20, Color = color, Stroke = Color3.fromRGB(20, 14, 4), Thickness = 2, ZIndex = 10 })
		end
		set.coins = chip("Pieces", 264, IMG.Coin, Color3.fromRGB(255, 214, 64))
		set.tongue = chip("Langue", 352, IMG.Tongue, Color3.fromRGB(255, 150, 185))
		set.bonus = UI.Text(p, "", { Name = "Bonus", Rich = true, Size = UDim2.fromOffset(372, 17), Position = UDim2.fromOffset(252, 52), Max = 16,
			Stroke = Color3.fromRGB(60, 28, 0), Thickness = 2.2, ZIndex = 8 })
		local row = Instance.new("Frame")
		row.Name = "Critters"
		row.BackgroundTransparency = 1
		row.Size = UDim2.fromOffset(288, 30)
		row.Position = UDim2.fromOffset(8, 66)
		row.ZIndex = 8
		local rl = Instance.new("UIListLayout")
		rl.FillDirection = Enum.FillDirection.Horizontal
		rl.HorizontalAlignment = Enum.HorizontalAlignment.Center
		rl.VerticalAlignment = Enum.VerticalAlignment.Center
		rl.Padding = UDim.new(0, 3)
		rl.SortOrder = Enum.SortOrder.LayoutOrder
		rl.Parent = row
		row.Parent = p
		set.row = row
		set.bar = UI.ProgressBar(p, { Name = "Barre", Size = UDim2.fromOffset(288, 22), Position = UDim2.fromOffset(8, 99), Text = "", Max = 15, ZIndex = 8 })
		-- the CLAIM button sits in a holder whose UIScale pulses (the button's own ButtonScale is for hover/press)
		local holder = Instance.new("Frame")
		holder.Name = "Reclamer"
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Size = UDim2.fromOffset(134, 50)
		holder.Position = UDim2.fromOffset(368, 95)
		holder.ZIndex = 9
		local pulse = Instance.new("UIScale")
		pulse.Name = "Pulse"
		pulse.Parent = holder
		holder.Parent = p
		set.pulse = pulse
		set.button = UI.Button(holder, { Name = "Bouton", Theme = "green", Size = Vector2.new(134, 50), Position = UDim2.fromScale(0.5, 0.5),
			Text = "CLAIM!", TextSize = 28, ZIndex = 9 })
		Motion.BindButton(set.button, 1.05, sounds)
		-- the shine loop (only while the panel is on screen)
		task.spawn(function()
			while p.Parent do
				task.wait(if set.state == "ready" then 1.2 else 2.6)
				if p.Visible and fen.Visible then
					shine.Position = UDim2.fromOffset(-140, 0)
					TweenService:Create(shine, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Position = UDim2.fromOffset(PW + 30, 0) }):Play()
				end
			end
		end)
	end
	local function setButton(theme: string, text: string)
		pcall(UI.Recolor, set.button, theme)
		UI.SetButtonText(set.button, text)
	end
	local function paintSet(snap)
		local list = Config.CrittersInZone(zone)
		local r = Econ.DexSetRewards and Econ.DexSetRewards[zone]
		local show = category == "Critters" and #list > 0 and r ~= nil
		set.panel.Visible = show
		grid.Size = if show then UDim2.new(GRID_SIZE_FULL.X.Scale, GRID_SIZE_FULL.X.Offset, 0, GRID_H_SET) else GRID_SIZE_FULL
		progress.Visible = not show
		if not show then set.state = ""; return end
		local dex = snap.Frogedex or {}
		local have = 0
		for _, n in list do if dex[n] then have += 1 end end
		local claimed = Econ.DexSetClaimed(snap, zone)
		local state = if claimed then "claimed" elseif have >= #list then "ready" else "todo"
		set.state = state
		set.island.Text = string.upper(Config.ZONE_NAMES[zone] or ("Island " .. zone)) .. (if Responsive.IsTouch() then " SET" else " SET REWARD") -- short on phones, so it is 9 px+
		local head = if state == "todo" then "COMPLETE THE SET!" elseif state == "ready" then "SET COMPLETE!" else "SET CLAIMED!"
		set.title.Text, set.titleShadow.Text = head, head
		local deg = set.panel:FindFirstChild("Degrade")
		if deg then deg.Color = UI.PanelThemes[if state == "claimed" then "lime" else "gold"] end
		set.coins.Text = "+" .. Econ.Short(r.Coins)
		set.tongue.Text = "+" .. Econ.Short(r.Tongue)
		local pct = math.floor(r.Boost * 100 + 0.5)
		set.bonus.Text = (if state == "todo" then '<font color="#B6FF6B">+%d%% COINS & LUCK</font> FOREVER  ·  TITLE: <font color="#FFF2A8">%s</font>'
			else '<font color="#B6FF6B">+%d%% COINS & LUCK</font> ACTIVE!  ·  TITLE: <font color="#FFF2A8">%s</font>'):format(pct, string.upper(r.Title))
		if Responsive.IsTouch() then set.bonus.Text = set.bonus.Text:gsub(" FOREVER", ""):gsub(" ACTIVE!", ""):gsub("TITLE: ", "") end
		-- the set's critters: caught = 3D (DuckAnimator), missing = black silhouette with a "?"
		for _, ch in set.row:GetChildren() do if ch:IsA("GuiObject") then ch:Destroy() end end
		local cell = math.min(30, math.floor((288 - (#list - 1) * 3) / #list))
		for i, name in list do
			local c = Config.Critters[name]
			local known = dex[name] == true
			local slot = Instance.new("Frame")
			slot.Name = "Case_" .. i
			slot.LayoutOrder = i
			slot.Size = UDim2.fromOffset(cell, cell)
			slot.BackgroundColor3 = if known then Color3.fromRGB(255, 244, 200) else Color3.fromRGB(28, 22, 14)
			slot.BackgroundTransparency = if known then 0.15 else 0.2
			slot.ZIndex = 9
			UI.Corner(slot, 6)
			UI.Stroke(slot, if known then rarityColor(c.Rarity) else Color3.fromRGB(20, 12, 4), 2)
			local sil = not known and has3D(name)
			local e = Instance.new("TextLabel")
			e.Name = "Emoji"
			e.BackgroundTransparency = 1
			e.AnchorPoint = Vector2.new(0.5, 0.5)
			e.Position = UDim2.fromScale(0.5, 0.5)
			e.Size = UDim2.fromScale(0.8, 0.8)
			e.TextScaled = true
			e.ZIndex = 10
			e:SetAttribute("Silhouette", sil)
			e.Text = if known or sil then (c.Emoji or "") else ""
			e.Parent = slot
			if not known then
				UI.Text(slot, "?", { Name = "Inconnu", Size = UDim2.fromScale(0.75, 0.75), Max = 26, Color = Color3.fromRGB(255, 225, 90),
					Stroke = Color3.fromRGB(40, 20, 0), Thickness = 2, ZIndex = 12 })
			end
			slot.Parent = set.row
		end
		local fill = set.bar:FindFirstChild("Remplissage")
		if fill then fill.Size = UDim2.new(math.max(have / #list, 0.001), 0, 1, 0) end
		local val = set.bar:FindFirstChild("Valeur")
		if val then val.Text = ("%d / %d CAUGHT"):format(have, #list) end
		if state == "ready" then
			setButton("green", "CLAIM!")
			UI.SetDisabled(set.button, false)
			Motion.PulseScale(set.pulse, 0.06, 5)
			if set.glowStroke then
				set.glowStroke.Color = Color3.fromRGB(255, 236, 120)
				Motion.PulseStroke(set.glowStroke, 3, 1, 6) -- 2..4 px: stays in the 8 px margin
			end
		else
			Motion.StopIdle(set.pulse)
			set.pulse.Scale = 1
			if set.glowStroke then
				Motion.StopIdle(set.glowStroke)
				set.glowStroke.Thickness = 3
				set.glowStroke.Color = set.strokeColor
			end
			if state == "claimed" then setButton("gray", "CLAIMED") else setButton("yellow", ("%d LEFT"):format(#list - have)) end
			UI.SetDisabled(set.button, state == "claimed")
		end
	end
	local claiming = false
	Responsive.Tap(set.button, function() -- 2026-12-17: ~26 px on a phone, 44 px tap zone
		if set.state == "todo" then
			Motion.Shake(set.button)
			Motion.Float(set.button, "Catch them all!", Color3.fromRGB(255, 225, 90))
			return
		end
		if set.state ~= "ready" or claiming or not DexClaim then return end
		claiming = true
		local ok, msg = DexClaim:InvokeServer(zone)
		claiming = false
		if ok then
			Motion.Float(set.button, "CLAIMED!", Color3.fromRGB(124, 255, 107))
			local notify = ReplicatedStorage:FindFirstChild("Notify")
			if msg and notify then pcall(function() require(notify).Push(msg, Color3.fromRGB(255, 214, 64)) end) end
		else
			Motion.Shake(set.button)
			if msg then Motion.Float(set.button, msg, Color3.fromRGB(255, 120, 120)) end
		end
	end)

	local RANK = {}
	for i, r in Config.RARITY_ORDER do RANK[r] = i end
	-- 2026-12-16 (owner: "replace the All Critters menu with a menu that shows all of the bugs. All of the flies, the speed
	-- flies, the magnet moths, the bugs"): the Bugs tab lists every bug (YoinkConfig.BUG_ORDER), then every power-up
	-- (YoinkConfig.Items). Bug catches are not saved per kind, so every card shows as discovered.
	local ITEM_ORDER = { "LuckyClover", "SpeedyFly", "MagnetMoth", "StickyHoney", "CoinBag" }
	local bugEntries = {} -- { typ = "Bug" | "Item", kind }
	for _, k in Config.BUG_ORDER or {} do
		if Config.Bugs[k] then table.insert(bugEntries, { typ = "Bug", kind = k }) end
	end
	for k in Config.Bugs do
		if not table.find(Config.BUG_ORDER or {}, k) then table.insert(bugEntries, { typ = "Bug", kind = k }) end
	end
	for _, k in ITEM_ORDER do
		if Config.Items[k] then table.insert(bugEntries, { typ = "Item", kind = k }) end
	end
	for k in Config.Items do
		if not table.find(ITEM_ORDER, k) then table.insert(bugEntries, { typ = "Item", kind = k }) end
	end
	local rarityFilter = "All"
	local cards = {}

	-- the card you tapped: yellow border, a bit bigger, a "SELECTED" tag (same look as the Critters menu)
	local SEL = Color3.fromRGB(255, 230, 60)
	local selectedName = nil
	local function markSelected()
		for _, card in cards do
			local on = card:GetAttribute("Nom") == selectedName
			local st = card:FindFirstChild("SelStroke") or Instance.new("UIStroke")
			st.Name = "SelStroke"
			st.Thickness = 5
			st.Color = SEL
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			st.Enabled = on
			st.Parent = card
			local sc = card:FindFirstChild("SelScale") or Instance.new("UIScale")
			sc.Name = "SelScale"
			sc.Scale = if on then 1.05 else 1
			sc.Parent = card
			local tag = card:FindFirstChild("SelTag")
			if on and not tag then
				tag = Instance.new("TextLabel")
				tag.Name = "SelTag"
				tag.BackgroundColor3 = SEL
				tag.TextColor3 = Color3.fromRGB(40, 30, 10)
				tag.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
				tag.Text = "SELECTED"
				tag.TextScaled = true
				tag.AnchorPoint = Vector2.new(0.5, 0.5)
				tag.Position = UDim2.new(0.5, 0, 0, 2)
				tag.Size = UDim2.new(0.8, 0, 0, 18)
				tag.ZIndex = 20
				local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0, 8); cr.Parent = tag
				tag.Parent = card
			end
			if tag then tag.Visible = on end
		end
	end
	-- the "Earns ..." line: coins/s for critters (isBuff: a long text that shrinks to fit the panel; label: own word)
	local function setEarns(text: string, isBuff: boolean, label: string?)
		local infos = detail:FindFirstChild("Infos")
		local rev = infos and infos:FindFirstChild("Revenu")
		if not rev then return end
		local avant, piece, val = rev:FindFirstChild("Avant"), rev:FindFirstChild("Piece"), rev:FindFirstChild("Valeur")
		if avant then avant.Text = label or (if isBuff then "Buff:" else "Earns") end
		if piece then piece.Visible = not isBuff end
		if val and val:IsA("TextLabel") then
			val.Text = text
			if isBuff then
				val.AutomaticSize = Enum.AutomaticSize.None
				val.Size = UDim2.new(1, -60, 1, 0)
				val.TextScaled = true
			else
				val.AutomaticSize = Enum.AutomaticSize.X
				val.Size = UDim2.new(0, 0, 0, 20)
				val.TextScaled = false
			end
		end
	end

	local function showDetail(name, known)
		selectedName = name
		markSelected()
		local c = Config.Critters[name]
		local de = detail:FindFirstChild("Emoji")
		local sil = not known and has3D(name)
		if de then de:SetAttribute("Silhouette", sil) end
		setText(de, if known or sil then c.Emoji else "❓")
		setModel3D(detail, detail:FindFirstChild("Emoji"), nil, false)
		setText(detail:FindFirstChild("Nom"), if known then string.upper(name) else "???")
		local r = detail:FindFirstChild("Rarete")
		if r then
			r.RichText = true
			-- 2026-12-16: the real odds on its island (YoinkConfig.CritterOneIn: weight out of the island's total, the
			-- same number as the catch scene); was 100 / Weight, which drifted once rare weights were boosted
			r.Text = '<font color="' .. hex(rarityColor(c.Rarity)) .. '">' .. c.Rarity .. "</font>  ·  1 in "
				.. Econ.Short(Config.CritterOneIn(name))
		end
		local infos = detail:FindFirstChild("Infos")
		setText(infos and infos:FindFirstChild("Trouve"), "Found: " .. (Config.ZONE_NAMES[c.Zone] or "?")
			.. (if known then "" else "  ·  not caught yet"))
		setEarns(Econ.Short(Econ.CritterRate(c.Zone, c.Rarity)) .. "/s", false)
	end

	-- the rarity filter: bugs have rarities; power-ups (Rarete "Item") only show under All
	local function applyFilter()
		for _, card in cards do
			card.Visible = rarityFilter == "All" or card:GetAttribute("Rarete") == rarityFilter
		end
	end

	---------------------------------------------------------------- Bugs tab: numbers from YoinkConfig
	local SP = Config.Spawning or {}
	local ITEM_SHARE = SP.ITEM_SHARE or 0
	local GOLDEN = (SP.Default and SP.Default.GoldenChance) or 0
	local PER = SP.PICKUPS_PER_CRITTER or 2
	local function bugWeight(zoneOnly: number?): number -- the usual bugs + one island's themed bugs (YoinkService odds)
		local w = 0
		for _, b in Config.Bugs do
			if b.Weight > 0 and (not b.Zone or b.Zone == zoneOnly) then w += b.Weight end
		end
		return math.max(w, 0.001)
	end
	local itemWeight = 0
	for _, it in Config.Items do itemWeight += it.Weight or 0 end
	local function secs(s: number): string
		return if s >= 60 and s % 60 == 0 then (s // 60) .. " min" else s .. " s"
	end
	local function pct(x: number): string
		local p = x * 100
		return (if p >= 10 then tostring(math.floor(p + 0.5)) elseif p >= 1 then ("%.1f"):format(p) else ("%.2f"):format(p)) .. "%"
	end
	-- what one pickup gives: short (card) and long (detail panel)
	local function bugGives(e): (string, string)
		if e.typ == "Bug" then
			local b = Config.Bugs[e.kind]
			local n = math.floor(b.Gain * (if Econ.BugGain then Econ.BugGain(b.Zone or 1) else 1) + 0.5)
			local t = "+" .. Econ.Short(n) .. " tongue"
			return t, t .. (if b.Zone then "" else " (more on later islands)")
		end
		local it = Config.Items[e.kind]
		local s = it.Seconds or 0
		if e.kind == "LuckyClover" then
			local m = Config.LUCKY_CLOVER_MULT or 2
			return ("x%g luck %s"):format(m, secs(s)), ("Mutations x%g as likely for %s"):format(m, secs(s))
		elseif e.kind == "SpeedyFly" then
			local m = Config.SPEEDY_FLY_MULT or 1.6
			return ("x%g speed %s"):format(m, secs(s)), ("Run x%g faster for %s"):format(m, secs(s))
		elseif e.kind == "MagnetMoth" then
			return "Auto-tug " .. secs(s), "Tugs nearby bugs in for you for " .. secs(s)
		elseif e.kind == "StickyHoney" then
			return "Free catch", "Your next catch wins itself, no pulling"
		elseif e.kind == "CoinBag" then
			return secs(s) .. " of coins", ("%s of your pond income (at least %d coins)"):format(secs(s), Config.COIN_BAG_MIN or 50)
		end
		return it.Display or e.kind, it.Display or e.kind
	end
	-- where it spawns, and its share of all the pickups there (YoinkService: ITEM_SHARE power-ups, GoldenChance, weights)
	local function bugWhere(e): (string, string)
		local everywhere = ("every island, %d round each critter"):format(PER)
		if e.typ == "Item" then
			return everywhere, pct(ITEM_SHARE * (Config.Items[e.kind].Weight or 0) / math.max(itemWeight, 0.001)) .. " of pickups"
		end
		local b = Config.Bugs[e.kind]
		local bugs = 1 - ITEM_SHARE
		if b.Weight <= 0 then -- the Golden Fly: its own roll (GoldenChance)
			return everywhere, pct(bugs * GOLDEN) .. " of pickups"
		end
		if b.Zone then
			return ("%s only, %d round each critter"):format(Config.ZONE_NAMES[b.Zone] or "?", PER),
				pct(bugs * (1 - GOLDEN) * b.Weight / bugWeight(b.Zone)) .. " of pickups there"
		end
		return everywhere, pct(bugs * (1 - GOLDEN) * b.Weight / bugWeight(nil)) .. " of pickups (Lily Marsh)"
	end

	-- the real in-game model (YoinkableModels, the same builder as the world's bugs and power-ups), spinning: the model
	-- stays still and the camera circles it, like DuckAnimator's critter icons (smooth, only while this tab is open)
	local YoinkableModels = require(ReplicatedStorage:WaitForChild("YoinkableModels"))
	local bugIcons = {} -- ViewportFrame -> { cam, base }
	local function setBugIcon(holder: GuiObject, label: GuiObject?, e)
		local old = holder:FindFirstChild("Vue3D")
		if old then old:Destroy() end
		local ok, m = pcall(YoinkableModels.Build, { t = e.typ, k = e.kind, cf = CFrame.new() })
		if not ok or typeof(m) ~= "Instance" then m = nil end
		if label and label:IsA("GuiObject") then
			label.Visible = m == nil
			if m == nil then
				local info = if e.typ == "Bug" then Config.Bugs[e.kind] else Config.Items[e.kind]
				setText(label, info and info.Emoji or "")
			end
		end
		if not m then return end
		for _, d in m:GetDescendants() do
			if d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Sparkles") or d:IsA("Fire") or d:IsA("BillboardGui")
				or d:IsA("Sound") or d:IsA("BaseScript") then d:Destroy() end
		end
		local cf, size = m:GetBoundingBox()
		m:TranslateBy(-cf.Position) -- centred on the origin, so the orbit turns it in place
		local vp = Instance.new("ViewportFrame")
		vp.Name = "Vue3D"
		vp.BackgroundTransparency = 1
		vp.Ambient = Color3.fromRGB(200, 200, 200)
		vp.LightColor = Color3.fromRGB(255, 250, 235)
		vp.LightDirection = Vector3.new(-1, -1.4, -1.2)
		if label and label:IsA("GuiObject") then
			vp.AnchorPoint, vp.Position = label.AnchorPoint, label.Position
			vp.Size = UDim2.new(label.Size.X.Scale, label.Size.X.Offset * 1.25, label.Size.Y.Scale, label.Size.Y.Offset * 1.25)
			vp.ZIndex = label.ZIndex
		end
		local r = size.Magnitude / 2
		local elev = math.rad(22)
		local dist = r / math.tan(math.rad(15)) * 0.9
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		local base = CFrame.lookAt(Vector3.new(0, math.sin(elev), -math.cos(elev)) * dist, Vector3.zero)
		cam.CFrame = base
		cam.Parent = vp
		vp.CurrentCamera = cam
		local world = Instance.new("WorldModel")
		world.Parent = vp
		m.Parent = world
		vp.Parent = holder
		bugIcons[vp] = { cam = cam, base = base }
	end
	local menuGui = fen:FindFirstAncestorWhichIsA("ScreenGui")
	local RunService = game:GetService("RunService");
	(RunService.PreRender or RunService.RenderStepped):Connect(function()
		if category ~= "Bugs" or not fen.Visible or (menuGui and not menuGui.Enabled) or next(bugIcons) == nil then return end
		local t = os.clock()
		local rig = CFrame.new(0, -math.sin(t * 3) * 0.08, 0) * CFrame.Angles(0, -t * 1.6, 0)
		for vp, it in bugIcons do
			if not vp.Parent then bugIcons[vp] = nil; continue end
			it.cam.CFrame = rig * it.base
		end
	end)

	-- the small rarity / "gives" strip along the top of a card
	local TAG_FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
	local function cardTag(card, name: string, text: string, color: Color3, left: boolean)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(0.5, -8, 0, 14)
		t.Position = if left then UDim2.fromOffset(8, 6) else UDim2.new(0.5, 0, 0, 6)
		if left and Responsive.IsPhone() then -- 2026-12-22: at 9 px half a card is too narrow ("Unco", "Legen"); under the SELECTED tag
			t.Size, t.Position = UDim2.new(1, -12, 0, 16), UDim2.fromOffset(6, 12)
		end
		t.FontFace = TAG_FONT
		t.TextScaled = true
		t.TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		t.TextColor3 = color
		t.Text = text
		t.ZIndex = 7
		local st = Instance.new("UIStroke")
		st.Thickness = 1.5
		st.Color = Color3.fromRGB(20, 14, 4)
		st.Parent = t
		local sc = Instance.new("UITextSizeConstraint")
		sc.MaxTextSize = 12
		sc.Parent = t
		t.Parent = card
	end

	local function giveTag(card, text: string)
		local t = Instance.new("TextLabel")
		t.Name = "TagDonne"
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, -12, 0, 14)
		t.Position = UDim2.fromOffset(6, 6)
		t.FontFace = TAG_FONT
		t.TextScaled = true
		t.TextColor3 = Color3.fromRGB(190, 255, 130)
		t.Text = text
		t.ZIndex = 7
		local st = Instance.new("UIStroke")
		st.Thickness = 1.5
		st.Color = Color3.fromRGB(20, 14, 4)
		st.Parent = t
		local sc = Instance.new("UITextSizeConstraint")
		sc.MaxTextSize = 12
		sc.Parent = t
		t.Parent = card
	end

	local function countLine(snap, found, total)
		setText(progress:FindFirstChild("Valeur"), ("Critters %d / %d  ·  Island sets %d"):format(found, total, Econ.DexSetsDone(snap)))
		if recompense then
			recompense.Visible = true
			recompense.TextScaled = true
			recompense.Text = ("Frogedex %d / %d  ·  Sets %d / %d"):format(found, total, Econ.DexSetsDone(snap), #Econ.Zones)
			recompense.TextColor3 = Color3.fromRGB(255, 220, 90)
		end
		local fill = progress:FindFirstChild("Remplissage")
		if fill then fill.Size = UDim2.new(math.max(found / math.max(total, 1), 0.001), 0, fill.Size.Y.Scale, fill.Size.Y.Offset) end
	end

	-- Bugs tab detail panel: the spinning model, what it gives, where it spawns and its share of the pickups
	local function showBugDetail(e)
		selectedName = e.kind
		markSelected()
		local info = if e.typ == "Bug" then Config.Bugs[e.kind] else Config.Items[e.kind]
		local de = detail:FindFirstChild("Emoji")
		if de then de:SetAttribute("Silhouette", false) end
		setText(de, "")
		setBugIcon(detail, de, e)
		setText(detail:FindFirstChild("Nom"), string.upper(info.Display or e.kind))
		local _, gives = bugGives(e)
		local where, share = bugWhere(e)
		local r = detail:FindFirstChild("Rarete")
		if r then
			r.RichText = true
			r.Text = if e.typ == "Bug"
				then '<font color="' .. hex(rarityColor(info.Rarity)) .. '">' .. info.Rarity .. "</font>  ·  " .. gives
				else '<font color="' .. hex(info.Color or Color3.new(1, 1, 1)) .. '">Power-up</font>  ·  ' .. gives
		end
		local infos = detail:FindFirstChild("Infos")
		setText(infos and infos:FindFirstChild("Trouve"), "Found: " .. where)
		setEarns(share, true, "Spawn:")
	end

	-- the Bugs tab: one card per bug and power-up, same cards as the island tabs (all shown: catches aren't saved per kind)
	local function rebuildBugs(snap, keepScroll: Vector2)
		local nBugs, nItems = 0, 0
		for i, e in bugEntries do
			local info = if e.typ == "Bug" then Config.Bugs[e.kind] else Config.Items[e.kind]
			if e.typ == "Bug" then nBugs += 1 else nItems += 1 end
			local card = template:Clone()
			card.Name = "Carte_" .. i
			card.LayoutOrder = i
			card:SetAttribute("Categorie", "Bugs")
			card:SetAttribute("Nom", e.kind)
			card:SetAttribute("Rarete", if e.typ == "Bug" then info.Rarity else "Item")
			paintCard(card, info.Rarity)
			if e.typ == "Item" and info.Color then
				local bord = card:FindFirstChild("Bord")
				if bord and bord:IsA("UIStroke") then bord.Color = info.Color end
			end
			local em = ensureEmoji(card, emojiTemplate)
			if em then em:SetAttribute("Silhouette", false) end
			setText(em, "")
			setText(card:FindFirstChild("Nom"), info.Display or e.kind)
			if card:FindFirstChild("Cadenas") then card.Cadenas.Visible = false end
			giveTag(card, (bugGives(e)))
			setBugIcon(card, em, e)
			card.Activated:Connect(function() showBugDetail(e) end)
			card.Parent = grid
			table.insert(cards, card)
		end
		applyFilter()
		paintSet(snap) -- hides the set panel (sets belong to the island tabs)
		setText(progress:FindFirstChild("Valeur"), ("Bugs %d  ·  Power-ups %d  ·  %d round every critter"):format(nBugs, nItems, PER))
		local fill = progress:FindFirstChild("Remplissage")
		if fill then fill.Size = UDim2.new(1, 0, fill.Size.Y.Scale, fill.Size.Y.Offset) end
		if recompense then
			recompense.Visible = true
			recompense.TextScaled = true
			recompense.Text = ("Every critter has %d pickups round it"):format(PER)
			recompense.TextColor3 = Color3.fromRGB(190, 255, 130)
		end
		grid.CanvasPosition = keepScroll
		task.defer(function()
			if category == "Bugs" then grid.CanvasPosition = keepScroll end
		end)
		if bugEntries[1] then showBugDetail(bugEntries[1]) end
	end

	local function rebuild(snap)
		local dex = snap.Frogedex or {}
		local keepScroll = grid.CanvasPosition
		for _, card in cards do card:Destroy() end
		table.clear(cards)
		body.Zones.Visible = category == "Critters"
		if category == "Bugs" then return rebuildBugs(snap, keepScroll) end
		for i, name in Config.CrittersInZone(zone) do
			local c = Config.Critters[name]
			local known = dex[name] == true
			local card = template:Clone()
			card.Name = "Carte_" .. i
			card.LayoutOrder = i
			card:SetAttribute("Categorie", "Critters")
			card:SetAttribute("Nom", name)
			card:SetAttribute("Rarete", c.Rarity)
			paintCard(card, c.Rarity)
			-- 2026-12-15: a critter you haven't caught is its black 3D silhouette ("❓" if it has no 3D model)
			local e = ensureEmoji(card, emojiTemplate)
			local sil = not known and has3D(name)
			if e then e:SetAttribute("Silhouette", sil) end
			setText(e, if known or sil then c.Emoji else "❓")
			setText(card:FindFirstChild("Nom"), if known then name else "???")
			if card:FindFirstChild("Cadenas") then card.Cadenas.Visible = not known end
			cardTag(card, "TagRarete", c.Rarity, rarityColor(c.Rarity), true) -- 2026-12-16: the rarity tag (top left)
			card.Activated:Connect(function() showDetail(name, known) end)
			card.Parent = grid
			table.insert(cards, card)
		end
		applyFilter()
		-- progress over every critter that exists so far
		local total, found = 0, 0
		for name in Config.Critters do
			total += 1
			if dex[name] then found += 1 end
		end
		-- 2026-12-15: the island's set reward is the big panel under the grid (paintSet); this line is the overall count
		countLine(snap, found, total)
		paintSet(snap)
		local first = Config.CrittersInZone(zone)[1]
		if first then showDetail(first, dex[first] == true) end
	end

	-- session 31: an area's tab unlocks (green, no lock, name centred) once you have that area's 👅
	local function paintZoneTabs(snap)
		if not snap then return end
		for _, tab in body.Zones:GetChildren() do
			local z = ZONE_TABS[tab:GetAttribute("Zone") or ""]
			if tab:IsA("GuiButton") and z and z >= 3 then
				local open = (snap.Tongue or 0) >= ((Econ.Zones[z] and Econ.Zones[z].Gate) or math.huge)
				if tab:GetAttribute("Open") ~= open then
					tab:SetAttribute("Open", open)
					local icon = tab:FindFirstChild("Icone")
					if icon then icon.Visible = not open end
					for _, n in { "Texte", "Ombre" } do
						local t = tab:FindFirstChild(n)
						if t then
							t.AnchorPoint = Vector2.new(0.5, t.AnchorPoint.Y)
							t.Position = UDim2.new(0.5, if open then 0 else 22, t.Position.Y.Scale, t.Position.Y.Offset)
							t.Size = UDim2.new(1, if open then -14 else -58, t.Size.Y.Scale, t.Size.Y.Offset)
						end
					end
					pcall(UI.Recolor, tab, if open then "meadow" else "gray")
				end
			end
		end
	end
	ClientData.Changed:Connect(paintZoneTabs)
	task.spawn(function() paintZoneTabs(ClientData.Get()) end)

	-- zone tabs: zones without critters yet stay locked
	for _, tab in body.Zones:GetChildren() do
		local z = ZONE_TABS[tab:GetAttribute("Zone") or ""]
		if tab:IsA("GuiButton") and z then
			local function pick()
				if #Config.CrittersInZone(z) == 0 then return end
				zone = z
				rebuild(ClientData.Get())
			end
			tab.Activated:Connect(pick)
			Responsive.MinTap(tab, pick) -- 2026-12-16 (UI audit): 44 px+ tap zone on touch
		end
	end
	-- Critters | Bugs tabs in the header
	local catTabs, catBase = {}, {}
	local categories = fen.Entete:FindFirstChild("Categories")
	for _, b in (categories and categories:GetChildren() or {}) do
		if b:IsA("GuiButton") and b:GetAttribute("Categorie") then table.insert(catTabs, b); table.insert(catBase, b.Position) end
	end
	for _, b in catTabs do
		local function pick()
			if Motion.SelectTab then pcall(Motion.SelectTab, catTabs, b, 6, catBase) end
			category = b:GetAttribute("Categorie")
			grid.CanvasPosition = Vector2.zero -- a new tab starts at the top
			rebuild(ClientData.Get())
		end
		b.Activated:Connect(pick)
		Responsive.MinTap(b, pick) -- 2026-12-16 (UI audit): 44 px+ tap zone on touch
	end
	-- Studio tests: set the attribute DevCategory ("Critters" | "Bugs") on MenuFrogedex.Fenetre to switch tabs
	if game:GetService("RunService"):IsStudio() then
		fen:GetAttributeChangedSignal("DevCategory"):Connect(function()
			local want = fen:GetAttribute("DevCategory")
			for _, b in catTabs do
				if b:GetAttribute("Categorie") == want then
					if Motion.SelectTab then pcall(Motion.SelectTab, catTabs, b, 6, catBase) end
					category = want
					grid.CanvasPosition = Vector2.zero
					rebuild(ClientData.Get())
				end
			end
		end)
	end

	-- rarity tabs (UIController also highlights them; this keeps the filter after a rebuild)
	for _, b in fen.Onglets:GetChildren() do
		if b:IsA("GuiButton") and b:GetAttribute("Rarete") then
			local function pick()
				rarityFilter = b:GetAttribute("Rarete")
				applyFilter()
			end
			b.Activated:Connect(pick)
			Responsive.MinTap(b, pick) -- 2026-12-16 (UI audit): ~24 px on a phone; shares UIController's tap zone
		end
	end

	-- 2026-12-15: red "!" on a zone tab (and on the HUD Frogedex button) while its set reward waits; crown once claimed
	local hudBtn
	task.spawn(function()
		local hud = pg:WaitForChild("HudLeft", 30)
		local panel = hud and hud:WaitForChild("Panneau", 30)
		hudBtn = panel and panel:WaitForChild("Frogedex", 30)
	end)
	local function paintBadges(snap)
		if not snap then return end
		local any = false
		for _, tab in body.Zones:GetChildren() do
			local z = ZONE_TABS[tab:GetAttribute("Zone") or ""]
			if tab:IsA("GuiButton") and z then
				local ready = Econ.DexSetClaimable(snap, z)
				local claimed = Econ.DexSetClaimed(snap, z)
				any = any or ready
				local b = tab:FindFirstChild("SetBadge")
				if ready and not b then
					b = UI.NotifBadge(tab, { Name = "SetBadge", Position = UDim2.new(1, -8, 0, 6), ZIndex = 30 })
					Motion.PulseScale(b.Pulse, 0.15, 5)
				end
				if b then b.Visible = ready end
				local crown = tab:FindFirstChild("SetCrown")
				if claimed and not crown then
					crown = UI.Image(tab, IMG.Crown, { Name = "SetCrown", Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -10, 0, 6), Rotation = 14, ZIndex = 30 })
				end
				if crown then crown.Visible = claimed end
			end
		end
		if hudBtn then
			local b = hudBtn:FindFirstChild("SetBadge")
			if any and not b then
				b = UI.NotifBadge(hudBtn, { Name = "SetBadge", Position = UDim2.new(1, -10, 0, 10), ZIndex = 30 })
				Motion.PulseScale(b.Pulse, 0.15, 5)
			end
			if b then b.Visible = any end
		end
	end

	local lastDex = ""
	local function dexSig(snap)
		local keys = {}
		for k in snap.Frogedex or {} do table.insert(keys, k) end
		table.sort(keys)
		local claimed = {}
		for k in snap.DexClaimed or {} do table.insert(claimed, k) end
		table.sort(claimed)
		return table.concat(keys, ",") .. "|" .. table.concat(claimed, ",")
	end
	ClientData.Changed:Connect(function(snap)
		paintBadges(snap)
		local sig = dexSig(snap)
		if sig ~= lastDex then
			lastDex = sig
			rebuild(snap)
		end
	end)
	task.spawn(function()
		local snap = ClientData.Get()
		lastDex = dexSig(snap)
		-- open on the first island whose set reward is waiting to be claimed
		for z = 1, #Econ.Zones do
			if Econ.DexSetClaimable(snap, z) and #Config.CrittersInZone(z) > 0 then zone = z; break end
		end
		rebuild(snap)
		paintBadges(snap)
		task.wait(3) -- the HUD button may arrive a bit later
		paintBadges(ClientData.Get())
	end)
end
