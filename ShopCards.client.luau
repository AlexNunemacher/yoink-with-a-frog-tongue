--[[
	ShopCards (StarterPlayer.StarterPlayerScripts, LocalScript)
	Turns the in-world shop menus into the reference's "Gun Shop" look
	(References/Snipe For Animals - Shops, Leaderboards and Town, image SFA 30):
	  one row of tall cards that scrolls sideways, each card coloured by its rarity with a sheen,
	  big outlined name on top, rarity under it, the item big in the middle, a dark info pill,
	  and one huge price button across the bottom. Dark window body.
	Only layout and colours change here: the menus' own scripts (TrainingUI etc.) keep filling the text.
	  Row menus (Carte_N with Nom / Rarete / Icone / Description / Stock / Achat*): Lollipop Gym, Ladybug Wagon
	  Grid menu (Carte_N with Case + Equipe): Tongue Tailor
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))

local pg = Players.LocalPlayer:WaitForChild("PlayerGui")

local ROW_MENUS = { "MenuLollipopGym", "MenuWagon" }
local GRID_MENUS = { "MenuTongueTailor" }
local CARD_W = 250
local BODY = Color3.fromRGB(26, 34, 38)
local OUTLINE = Color3.fromRGB(16, 18, 26)
local WHITE = Color3.new(1, 1, 1)

local function rarityColor(word: string?): Color3
	return Config.RARITY_COLORS[word or ""] or Color3.fromRGB(120, 130, 150)
end

local function corner(p: Instance, r: number)
	local c = p:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = p
end

local function stroke(p: Instance, color: Color3, thick: number, name: string?)
	local s = Instance.new("UIStroke")
	s.Name = name or "CardStroke"
	s.Color = color
	s.Thickness = thick
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
	return s
end

-- the rarity face of a card: colour, a top-lit gradient, a diagonal glass sheen
local function face(card: GuiObject, color: Color3)
	local f = card:FindFirstChild("CardFace") or Instance.new("Frame")
	f.Name = "CardFace"
	f.BorderSizePixel = 0
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = 0
	f.BackgroundColor3 = color
	f.Parent = card
	corner(f, 14)
	if not f:FindFirstChild("Shade") then
		local g = Instance.new("UIGradient")
		g.Name = "Shade"
		g.Rotation = 90
		g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 165, 175))
		g.Parent = f
		stroke(f, OUTLINE, 4)
		local inner = Instance.new("Frame")
		inner.Name = "Inner"
		inner.BackgroundTransparency = 1
		inner.AnchorPoint = Vector2.new(0.5, 0.5)
		inner.Position = UDim2.fromScale(0.5, 0.5)
		inner.Size = UDim2.new(1, -8, 1, -8)
		inner.ZIndex = 0
		corner(inner, 11)
		local s = stroke(inner, WHITE, 2)
		s.Transparency = 0.45
		inner.Parent = f
		local sheen = Instance.new("Frame")
		sheen.Name = "Sheen"
		sheen.BorderSizePixel = 0
		sheen.BackgroundColor3 = WHITE
		sheen.BackgroundTransparency = 0.82
		sheen.AnchorPoint = Vector2.new(0.5, 0.5)
		sheen.Position = UDim2.fromScale(0.62, 0.4)
		sheen.Size = UDim2.new(0, 70, 1.6, 0)
		sheen.Rotation = 28
		sheen.ZIndex = 0
		sheen.Parent = f
		f.ClipsDescendants = true
	end
	return f
end

local function outlined(t: TextLabel, size: number)
	t.TextScaled = false
	t.TextSize = size
	t.TextWrapped = true
	t.TextXAlignment = Enum.TextXAlignment.Center
	local s = t:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	s.Color = OUTLINE
	s.Thickness = math.max(2, size / 10)
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = t
end

local function bigButton(b: GuiObject?)
	if not b then return end
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.new(0.5, 0, 1, -12)
	b.Size = UDim2.new(1, -22, 0, 64)
	b.ZIndex = 3
	local t = b:FindFirstChild("Texte")
	if t and t:IsA("TextLabel") then
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.new(0.5, 0, 0.5, -3)
		t.Size = UDim2.new(1, -16, 0, 40)
		outlined(t, 36)
	end
end

---------------------------------------------------------------- row menus -> card row
local function styleRowCard(card: Frame)
	for _, n in { "Interieur", "BordNoir", "BordClair", "Panneau" } do
		local c = card:FindFirstChild(n)
		if c and c:IsA("GuiObject") then c.Visible = false end
	end
	card.BackgroundTransparency = 1
	card.ClipsDescendants = false
	card.Size = UDim2.new(0, CARD_W, 1, -14) -- v161b: taller cards fill the window

	local rar = card:FindFirstChild("Rarete")
	local f = face(card, rarityColor(rar and rar.Text))

	local nom = card:FindFirstChild("Nom")
	if nom and nom:IsA("TextLabel") then
		nom.AnchorPoint = Vector2.new(0.5, 0)
		nom.Position = UDim2.new(0.5, 0, 0, 12)
		nom.Size = UDim2.new(1, -18, 0, 40)
		nom.TextColor3 = WHITE
		nom.ZIndex = 3
		outlined(nom, 32)
	end
	if rar and rar:IsA("TextLabel") then
		rar.AnchorPoint = Vector2.new(0.5, 0)
		rar.Position = UDim2.new(0.5, 0, 0, 52)
		rar.Size = UDim2.new(1, -18, 0, 26)
		rar.ZIndex = 3
		outlined(rar, 22)
		local grad = rar:FindFirstChildOfClass("UIGradient") -- the kit tints rarity words; white on a rarity card
		if grad then grad.Enabled = false end
		-- the menu script colours Rarete by rarity; on a rarity card it must be white (and the card follows it)
		local function fix()
			if rar.TextColor3 ~= WHITE then rar.TextColor3 = WHITE end
			f.BackgroundColor3 = rarityColor(rar.Text)
		end
		rar:GetPropertyChangedSignal("TextColor3"):Connect(fix)
		rar:GetPropertyChangedSignal("Text"):Connect(fix)
		fix()
	end
	local icon = card:FindFirstChild("Icone")
	if icon and icon:IsA("GuiObject") then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0.5, 0, 0, 124) -- clear of the info pill under it
		icon.Size = UDim2.fromOffset(94, 94)
		icon.Rotation = -8
		icon.ZIndex = 2
	end
	-- the info pill (like the reference's dice bar)
	local desc = card:FindFirstChild("Description")
	if desc and desc:IsA("TextLabel") then
		desc.AnchorPoint = Vector2.new(0.5, 1)
		desc.Position = UDim2.new(0.5, 0, 1, -106)
		desc.Size = UDim2.new(1, -22, 0, 50)
		desc.BackgroundColor3 = Color3.fromRGB(22, 28, 44)
		desc.BackgroundTransparency = 0.1
		desc.TextColor3 = Color3.fromRGB(235, 240, 255)
		desc.TextXAlignment = Enum.TextXAlignment.Center
		desc.TextYAlignment = Enum.TextYAlignment.Center
		desc.TextScaled = false
		desc.TextSize = 15
		desc.TextWrapped = true
		desc.ZIndex = 3
		corner(desc, 12)
		local pad = desc:FindFirstChildOfClass("UIPadding") or Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
		pad.Parent = desc
		if not desc:FindFirstChild("PillStroke") then
			local s = stroke(desc, Color3.fromRGB(10, 12, 20), 3, "PillStroke")
			s.Transparency = 0.2
		end
	end
	local stock = card:FindFirstChild("Stock")
	if stock and stock:IsA("TextLabel") then
		stock.AnchorPoint = Vector2.new(0.5, 1)
		stock.Position = UDim2.new(0.5, 0, 1, -78)
		stock.Size = UDim2.new(1, -20, 0, 26)
		stock.ZIndex = 3
		outlined(stock, 20)
	end
	bigButton(card:FindFirstChild("AchatArgent"))
	bigButton(card:FindFirstChild("AchatRobux"))
end

local function darkBody(fen: Instance)
	local corps = fen:FindFirstChild("Corps")
	if corps and corps:IsA("GuiObject") then
		corps.BackgroundColor3 = BODY
		corps.BackgroundTransparency = 0.04
	end
end

local function styleRowMenu(gui: Instance)
	local fen = gui:FindFirstChild("Fenetre")
	local list = fen and fen:FindFirstChild("Corps") and fen.Corps:FindFirstChild("Liste")
	if not (list and list:IsA("ScrollingFrame")) then return end
	darkBody(fen)
	local layout = list:FindFirstChildOfClass("UIListLayout")
	if layout then
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		layout.Padding = UDim.new(0, 14)
	end
	list.ScrollingDirection = Enum.ScrollingDirection.X
	list.AutomaticCanvasSize = Enum.AutomaticSize.X
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.ScrollBarThickness = 8
	list.HorizontalScrollBarInset = Enum.ScrollBarInset.None
	list.ScrollBarImageColor3 = Color3.fromRGB(190, 195, 210)
	local pad = list:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 14)
	end
	for _, c in list:GetChildren() do
		if c:IsA("Frame") and c.Name:match("^Carte") then styleRowCard(c) end
	end
end

---------------------------------------------------------------- grid menu -> card row
local function styleGridCard(card: Frame)
	card.BackgroundTransparency = 1
	local case = card:FindFirstChild("Case")
	local rarity = case and case:FindFirstChild("Etiquette")
	local f = face(card, rarityColor(rarity and rarity.Text))
	f.ZIndex = 0
	if case and case:IsA("GuiObject") then
		case.AnchorPoint = Vector2.new(0.5, 0)
		case.Position = UDim2.new(0.5, 0, 0, 8)
		case.Size = UDim2.new(1, -16, 1, -86)
		case.BackgroundTransparency = 1
		local bord = case:FindFirstChild("Bord")
		if bord then bord.Enabled = false end
		local lis = case:FindFirstChild("Lisere")
		if lis then lis.Visible = false end
		local icon = case:FindFirstChild("Icone")
		if icon then icon.Size = UDim2.fromOffset(120, 120); icon.Position = UDim2.new(0.5, 0, 0.52, 0) end
		local nom = case:FindFirstChild("Nom")
		if nom and nom:IsA("TextLabel") then
			nom.AnchorPoint = Vector2.new(0.5, 0)
			nom.Position = UDim2.new(0.5, 0, 0, 2)
			nom.Size = UDim2.new(1, 0, 0, 34)
			local c = nom:FindFirstChildOfClass("UITextSizeConstraint")
			if c then c.MaxTextSize = 30 end
		end
		if rarity and rarity:IsA("TextLabel") then
			rarity.AnchorPoint = Vector2.new(0.5, 0)
			rarity.Position = UDim2.new(0.5, 0, 0, 36)
			rarity.Size = UDim2.new(1, -10, 0, 22)
			rarity.TextColor3 = WHITE
			rarity.TextXAlignment = Enum.TextXAlignment.Center
			local c = rarity:FindFirstChildOfClass("UITextSizeConstraint")
			if c then c.MaxTextSize = 20 end
		end
	end
	-- the button is Equipe / Equiper / AchatArgent / AchatRobux depending on the item
	local btn
	for _, c in card:GetChildren() do
		if c:IsA("GuiButton") and c.Name ~= "Case" then btn = c end
	end
	if btn then
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -10)
		btn.Size = UDim2.new(1, -20, 0, 58)
		btn.ZIndex = 3
		for _, n in { "Texte", "Ombre" } do
			local t = btn:FindFirstChild(n)
			if t and t:IsA("TextLabel") then
				t.AnchorPoint = Vector2.new(0.5, 0.5)
				t.Position = UDim2.new(0.5, 0, 0.5, if n == "Ombre" then -1 else -3)
				t.Size = UDim2.new(1, -16, 0, 34)
				local c = t:FindFirstChildOfClass("UITextSizeConstraint")
				if c then c.MaxTextSize = 30 end
			end
		end
	end
end

local function styleGridMenu(gui: Instance)
	local fen = gui:FindFirstChild("Fenetre")
	local grid = fen and fen:FindFirstChild("Corps") and fen.Corps:FindFirstChild("Grille")
	if not (grid and grid:IsA("ScrollingFrame")) then return end
	darkBody(fen)
	local layout = grid:FindFirstChildOfClass("UIGridLayout")
	if layout then
		layout.FillDirection = Enum.FillDirection.Vertical
		layout.FillDirectionMaxCells = 1
		layout.StartCorner = Enum.StartCorner.TopLeft
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.CellPadding = UDim2.fromOffset(14, 14)
		layout.CellSize = UDim2.new(0, 210, 1, -26)
	end
	grid.ScrollingDirection = Enum.ScrollingDirection.X
	grid.AutomaticCanvasSize = Enum.AutomaticSize.X
	grid.CanvasSize = UDim2.new(0, 0, 0, 0)
	grid.ScrollBarThickness = 8
	for _, c in grid:GetChildren() do
		if c:IsA("Frame") and c.Name:match("^Carte") then styleGridCard(c) end
	end
end

---------------------------------------------------------------- apply (menus copy into PlayerGui after this starts)
local function apply(gui: Instance)
	if table.find(ROW_MENUS, gui.Name) then
		task.defer(styleRowMenu, gui)
	elseif table.find(GRID_MENUS, gui.Name) then
		task.defer(styleGridMenu, gui)
	end
end
pg.ChildAdded:Connect(apply)
for _, g in pg:GetChildren() do apply(g) end
