--[[
	CollectionUI (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 6: fills two menus from real data (they held Phase 1 mock cards until now).
	  MenuCritters: your belly + your pond. Tap a card, then To Pond / Sell / ♥ Favorite; SELL ALL sells
	                your belly (favorites kept). The server checks everything (Remotes.CritterAction).
	                Tags: ✓ = swimming in your pond, 🔒 = favorite (never sold or swapped out).
	  MenuFrogedex: every critter per zone. Unknown ones show "???". Tap one for its details.
	                Decor tab: every decoration (buff, odds); the ones you own are shown.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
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
-- session 36 (v156): decor shows its real 3D model (owner: "replace it with the 3d image in this menu").
-- A ViewportFrame "Vue3D" sits where the emoji was; decor you haven't found is a black silhouette.
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))
local modelCache = {}
-- v157: critters too (Critters menu: belly / pond / inventory), built WITH their mutation so you can see it
local function decorModel(name: string, critterMutation: string?): Model?
	local key = if critterMutation ~= nil then "C:" .. name .. ":" .. tostring(critterMutation) else name
	local m = modelCache[key]
	if m == nil then
		local ok, built = pcall(function()
			if critterMutation ~= nil then
				return CritterModels.Build(name, CFrame.new(), { mutation = if critterMutation == "" then nil else critterMutation })
			end
			return CritterModels.BuildDecor(name, CFrame.new())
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
	local m = name and decorModel(name, critterMutation)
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
	-- the dark stats bar: almost as wide as the window so Belly · Pond · Inventory · Decor all fit with room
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
	local whereOf = {} -- id -> "Belly" | "Pond" | "Inventory"
	local flashUntil = 0
	local tab = "Belly" -- Belly | Pond | Inventory: only that group's critters show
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
	UI.SetButtonText(actions.Placer, "To Pond")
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
	selLabel.Size = UDim2.fromOffset(128, 34)
	selLabel.TextScaled = true
	selLabel.TextXAlignment = Enum.TextXAlignment.Left
	actions.Info.AnchorPoint = Vector2.new(0, 0.5)
	actions.Info.Position = UDim2.fromOffset(64, 62)
	actions.Info.Size = UDim2.fromOffset(128, 20)
	local BTN_W = { [actions.Placer] = 100, [toInvBtn] = 118, [actions.Vendre] = 76, [holdBtn] = 52, [actions.Favori] = 52 }
	local ACTIONS = {
		Belly = { actions.Placer, toInvBtn, actions.Vendre, holdBtn, actions.Favori },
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
			b.Size = UDim2.fromOffset(w, 56)
			b.Position = UDim2.fromOffset(x - w / 2, 42)
			x -= w + 6
		end
	end
	layoutActions(nil)

	-- tabs over the grid: Belly · Pond · 📦 Inventory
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
	local TAB_COLORS = { Belly = "yellow", Pond = "blue", Inventory = "purple" }
	local TAB_W = { Belly = 190, Pond = 190, Inventory = 236 }
	local rebuild -- forward
	for i, name in { "Belly", "Pond", "Inventory" } do
		local b = actions.Vendre:Clone()
		b.Name = "Onglet_" .. name
		b.Visible = true -- cloned from Sell, which is hidden until a critter is picked
		b.AnchorPoint = Vector2.new(0, 0)
		b.Position = UDim2.new()
		b.Size = UDim2.fromOffset(TAB_W[name], 38)
		b.LayoutOrder = i
		b.Parent = tabBar
		paintBtn(b, TAB_COLORS[name])
		b.Activated:Connect(function()
			tab = name
			selected = nil
			lastSig = ""
			if lastSnap then rebuild(lastSnap) end
		end)
		tabBtns[name] = b
	end
	local function paintTabs(counts)
		for name, b in tabBtns do
			local label = (if name == "Inventory" then "📦 Inventory" elseif name == "Pond" then "💧 Pond" else "🐸 Belly") .. (if counts[name] then " (" .. counts[name] .. ")" else "")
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

	local WHERE_TEXT = { Belly = "in your belly", Pond = "in your pond", Inventory = "in your inventory" }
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
		local carried, pond = snap.Carried or {}, (snap.Pond and snap.Pond.Critters) or {}
		local inv = snap.Inventory or {}
		local sig = {}
		for _, c in carried do table.insert(sig, c.Id .. (if c.Favorite then "f" else "")) end
		table.insert(sig, "|")
		for _, c in pond do table.insert(sig, c.Id .. (if c.Favorite then "f" else "")) end
		table.insert(sig, "|")
		for _, c in inv do table.insert(sig, c.Id .. (if c.Favorite then "f" else "")) end
		local s = table.concat(sig, ",") .. "#" .. tostring(snap.Pond and snap.Pond.Slots) .. "#" .. #((snap.Pond and snap.Pond.Decor) or {}) .. tostring(snap.Pond and snap.Pond.Size) .. tostring(snap.Held) .. tab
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
				local word = if c.Mutation and sizeWord then c.Mutation .. " · " .. sizeWord else c.Mutation or sizeWord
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
			local mark = (if where == "Inventory" then "📦" else "") .. (if snap.Held == c.Id then "✋" else "")
			if mark ~= "" then
				local m = Instance.new("TextLabel")
				m.Name = "Marque"
				m.BackgroundTransparency = 1
				m.Size = UDim2.fromOffset(40, 26)
				m.Position = UDim2.new(0, 4, 1, -52)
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
		for _, c in byRate(carried) do addCard(c, "Belly") end
		for _, c in byRate(pond) do addCard(c, "Pond") end
		for _, c in byRate(inv) do addCard(c, "Inventory") end
		if selected and not byId[selected] then selected = nil end
		paintTabs({ Belly = #carried, Pond = #pond, Inventory = #inv })

		local sellable = 0
		for _, c in carried do if not c.Favorite then sellable += 1 end end
		if sellAll then
			UI.SetButtonText(sellAll, "SELL " .. sellable)
			sellAll.Visible = sellable > 0 -- v163i (owner: "remove the sell 0 button it does nothing"): only when your belly has critters to sell
		end
		if capacity then
			capacity.RichText = true
			local decor = (snap.Pond and snap.Pond.Decor) or {}
			capacity.Text = ('Belly <font color="#FFD23F">%d / %d</font>   ·   Pond <font color="#7CFF6B">%d / %d</font>   ·   Inventory <font color="#C99BFF">%d / %d</font>   ·   Decor <font color="#FF9BD0">%d / %d</font>')
				:format(#carried, Econ.BellyOf(snap), #pond, snap.Pond and Econ.PondSlots(snap) or 0, #inv, Econ.INVENTORY_SLOTS or 100,
					math.min(#decor, snap.Pond and Econ.DecorSlots(snap) or 0), snap.Pond and Econ.DecorSlots(snap) or 0)
		end
		showSelection()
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
			for _, c in (snap and snap.Carried) or {} do
				if not c.Favorite then n += 1; coins += sellValue(c) end
			end
			if n > 0 and not ConfirmBox.Ask({ Title = "SELL ALL?",
				Text = "Sell " .. n .. " critter" .. (if n > 1 then "s" else "") .. ' in your belly for <font color="#FFD23F">' .. Econ.Short(coins) .. " coins</font>?\n(♥ favorites are kept)",
				Yes = "SELL", No = "KEEP", Color = Color3.fromRGB(255, 120, 80) }) then return false end
		end
		local ok, msg = CritterAction:InvokeServer(action, selected)
		flash(msg)
		return ok
	end
	actions.Placer.Activated:Connect(function() act("ToPond") end)
	toInvBtn.Activated:Connect(function() act("ToInventory") end)
	holdBtn.Activated:Connect(function() act("Hold") end)
	actions.Vendre.Activated:Connect(function() if act("Sell") then selected = nil end end)
	actions.Favori.Activated:Connect(function() act("Favorite") end)
	if sellAll then sellAll.Activated:Connect(function() act("SellAll") end) end
	-- EQUIP BEST (green, left of Sell All): fills the pond with your top earners from belly + pond + inventory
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
		eq.Activated:Connect(function()
			local ok, msg = CritterAction:InvokeServer("EquipBest")
			flash(msg)
		end)
	end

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
	local recompense = detail:FindFirstChild("Recompense")
	if recompense then recompense.Visible = false end -- zone rewards come later

	local ZONE_TABS = { Pond = 1, Garden = 2, Farm = 3, Jungle = 4, Safari = 5, Arctic = 6, -- v158: + the 9 new islands (Zones is a scrolling list now)
		Desert = 7, Haunted = 8, Reef = 9, Dino = 10, Circus = 11, Volcano = 12, Sakura = 13, Cosmic = 14, Celestial = 15 }
	local zone = 1
	local category = "Critters" -- or "Decor"
	local RANK = {}
	for i, r in Config.RARITY_ORDER do RANK[r] = i end
	local decorNames, decorTotal = {}, 0
	for name, d in Config.Decor do table.insert(decorNames, name); decorTotal += d.Weight end
	table.sort(decorNames, function(a, b) return RANK[Config.Decor[a].Rarity] < RANK[Config.Decor[b].Rarity] end)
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
	-- the "Earns ..." line: coins/s for critters, a buff for decor (long buff text shrinks to fit the panel)
	local function setEarns(text: string, isBuff: boolean)
		local infos = detail:FindFirstChild("Infos")
		local rev = infos and infos:FindFirstChild("Revenu")
		if not rev then return end
		local avant, piece, val = rev:FindFirstChild("Avant"), rev:FindFirstChild("Piece"), rev:FindFirstChild("Valeur")
		if avant then avant.Text = if isBuff then "Buff:" else "Earns" end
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
		setText(detail:FindFirstChild("Emoji"), if known then c.Emoji else "❓")
		setModel3D(detail, detail:FindFirstChild("Emoji"), nil, false)
		setText(detail:FindFirstChild("Nom"), if known then string.upper(name) else "???")
		local r = detail:FindFirstChild("Rarete")
		if r then
			r.RichText = true
			r.Text = '<font color="' .. hex(rarityColor(c.Rarity)) .. '">' .. c.Rarity .. "</font>  ·  1 in "
				.. math.max(1, math.floor(100 / c.Weight + 0.5))
		end
		local infos = detail:FindFirstChild("Infos")
		setText(infos and infos:FindFirstChild("Trouve"), "Found: " .. (Config.ZONE_NAMES[c.Zone] or "?")
			.. (if known then "" else "  ·  not caught yet"))
		setEarns(Econ.Short(Econ.CritterRate(c.Zone, c.Rarity)) .. "/s", false)
	end

	local function showDecorDetail(name, known)
		selectedName = name
		markSelected()
		local d = Config.Decor[name]
		setText(detail:FindFirstChild("Emoji"), if known then d.Emoji else "❓")
		setModel3D(detail, detail:FindFirstChild("Emoji"), name, known)
		setText(detail:FindFirstChild("Nom"), if known then string.upper(d.Display) else "???")
		local r = detail:FindFirstChild("Rarete")
		if r then
			r.RichText = true
			r.Text = '<font color="' .. hex(rarityColor(d.Rarity)) .. '">' .. d.Rarity .. "</font>  ·  1 in "
				.. math.max(1, math.floor(decorTotal / d.Weight + 0.5))
		end
		local infos = detail:FindFirstChild("Infos")
		setText(infos and infos:FindFirstChild("Trouve"), "Found: glowing spots up high + flower Blooms"
			.. (if known then "" else "  ·  not found yet"))
		setEarns(Config.DecorBuffText(name), true)
	end

	local function applyFilter()
		for _, card in cards do
			card.Visible = rarityFilter == "All" or card:GetAttribute("Rarete") == rarityFilter
		end
	end

	local function rebuildDecor(snap)
		local dex = snap.Frogedex or {}
		local found = 0
		for i, name in decorNames do
			local d = Config.Decor[name]
			local known = dex[name] == true
			if known then found += 1 end
			local card = template:Clone()
			card.Name = "Carte_" .. i
			card.LayoutOrder = i
			card:SetAttribute("Categorie", "Decor")
			card:SetAttribute("Nom", name)
			card:SetAttribute("Rarete", d.Rarity)
			paintCard(card, d.Rarity)
			setText(ensureEmoji(card, emojiTemplate), if known then d.Emoji else "❓")
			setModel3D(card, card:FindFirstChild("Emoji"), name, known)
			setText(card:FindFirstChild("Nom"), if known then d.Display else "???")
			if card:FindFirstChild("Cadenas") then card.Cadenas.Visible = not known end
			card.Activated:Connect(function() showDecorDetail(name, known) end)
			card.Parent = grid
			table.insert(cards, card)
		end
		applyFilter()
		if recompense then recompense.Visible = false end
		setText(progress:FindFirstChild("Valeur"), ("Decor %d / %d"):format(found, #decorNames))
		local fill = progress:FindFirstChild("Remplissage")
		if fill then fill.Size = UDim2.new(math.max(found / #decorNames, 0.001), 0, fill.Size.Y.Scale, fill.Size.Y.Offset) end
		showDecorDetail(decorNames[1], dex[decorNames[1]] == true)
	end

	local function rebuild(snap)
		local dex = snap.Frogedex or {}
		for _, card in cards do card:Destroy() end
		table.clear(cards)
		body.Zones.Visible = category == "Critters"
		if category == "Decor" then return rebuildDecor(snap) end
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
			setText(ensureEmoji(card, emojiTemplate), if known then c.Emoji else "❓")
			setText(card:FindFirstChild("Nom"), if known then name else "???")
			if card:FindFirstChild("Cadenas") then card.Cadenas.Visible = not known end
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
		setText(progress:FindFirstChild("Valeur"), ("Critters %d / %d  ·  Island sets %d"):format(found, total, Econ.DexSetsDone(snap)))
		-- v163h: this island's set (EconomyConfig.DexSetDone): catch every critter here for +5% coins & luck for good
		if recompense then
			local list, have = Config.CrittersInZone(zone), 0
			for _, n in list do if dex[n] then have += 1 end end
			local pct = math.floor(Econ.DEX_SET_BONUS * 100 + 0.5)
			recompense.Visible = #list > 0
			recompense.Text = if have >= #list then ("🏆 SET DONE! +%d%% coins & luck ✓"):format(pct)
				else ("🏆 Catch all: +%d%% coins & luck (%d/%d)"):format(pct, have, #list)
			recompense.TextColor3 = if have >= #list then Color3.fromRGB(120, 255, 120) else Color3.fromRGB(255, 220, 90)
		end
		local fill = progress:FindFirstChild("Remplissage")
		if fill then fill.Size = UDim2.new(math.max(found / total, 0.001), 0, fill.Size.Y.Scale, fill.Size.Y.Offset) end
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
			tab.Activated:Connect(function()
				if #Config.CrittersInZone(z) == 0 then return end
				zone = z
				rebuild(ClientData.Get())
			end)
		end
	end
	-- Critters | Decor tabs in the header
	local catTabs, catBase = {}, {}
	local categories = fen.Entete:FindFirstChild("Categories")
	for _, b in (categories and categories:GetChildren() or {}) do
		if b:IsA("GuiButton") and b:GetAttribute("Categorie") then table.insert(catTabs, b); table.insert(catBase, b.Position) end
	end
	for _, b in catTabs do
		b.Activated:Connect(function()
			if Motion.SelectTab then pcall(Motion.SelectTab, catTabs, b, 6, catBase) end
			category = b:GetAttribute("Categorie")
			rebuild(ClientData.Get())
		end)
	end

	-- rarity tabs (UIController also highlights them; this keeps the filter after a rebuild)
	for _, b in fen.Onglets:GetChildren() do
		if b:IsA("GuiButton") and b:GetAttribute("Rarete") then
			b.Activated:Connect(function()
				rarityFilter = b:GetAttribute("Rarete")
				applyFilter()
			end)
		end
	end

	local lastDex = ""
	ClientData.Changed:Connect(function(snap)
		local keys = {}
		for k in snap.Frogedex or {} do table.insert(keys, k) end
		table.sort(keys)
		local sig = table.concat(keys, ",")
		if sig ~= lastDex then
			lastDex = sig
			rebuild(snap)
		end
	end)
	task.spawn(function()
		local snap = ClientData.Get()
		local keys = {}
		for k in snap.Frogedex or {} do table.insert(keys, k) end
		table.sort(keys)
		lastDex = table.concat(keys, ",")
		rebuild(snap)
	end)
end
