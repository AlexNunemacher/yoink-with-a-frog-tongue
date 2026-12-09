--[[
	TongueTailorClient (StarterPlayerScripts, LocalScript) - session 29
	Makes the Tongue Tailor menu work. Its 8 cards (MenuTongueTailor.Fenetre.Corps.Grille.Carte_1..8) show
	ShopConfig.TongueSkins: a tongue swatch in the skin's colour, name, rarity, and one button:
	  EQUIPPED (grey) / EQUIP (blue) / coin picture + price (always green, session 32) / ROBUX (opens the Shop).
	Tapping a card selects it (yellow border); the button asks Remotes.TongueSkin to buy and/or wear it.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Yoink = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkinRemote = remotes:WaitForChild("TongueSkin", 30)

local gui = pg:WaitForChild("MenuTongueTailor")
local grid = gui:WaitForChild("Fenetre"):WaitForChild("Corps"):WaitForChild("Grille")
local SEL = Color3.fromRGB(255, 230, 60)
local selected = nil
local rainbowSwatches = {}

local function banner(text, color)
	local b = ReplicatedStorage:FindFirstChild("ShowBanner")
	if b then b:Fire(text, color) end
end
local function setText(btn, text)
	if not btn then return end
	if UI.SetButtonText then pcall(UI.SetButtonText, btn, text) return end
	for _, n in { "Texte", "Ombre" } do local t = btn:FindFirstChild(n) if t then t.Text = text end end
end

local COIN_IMAGE = "rbxassetid://81781760189273"
local ROBUX_IMAGE = "rbxassetid://132619664297815"
-- every card button can show an icon on its left (coin or Robux); with no icon the text is centred
local function setIcon(btn, image)
	local icon = btn:FindFirstChild("Icone")
	if image and not icon then
		icon = Instance.new("ImageLabel")
		icon.Name = "Icone"
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0, 26, 0.5, -2)
		icon.Size = UDim2.fromOffset(34, 34)
		local t = btn:FindFirstChild("Texte")
		icon.ZIndex = (t and t.ZIndex or 5) + 1
		icon.Parent = btn
	end
	if icon then
		icon.Visible = image ~= nil
		if image then icon.Image = image end
	end
	for _, n in { "Texte", "Ombre" } do
		local t = btn:FindFirstChild(n)
		if t then
			local y = t.Position.Y
			t.Position = UDim2.new(0.5, if image then 20 else 0, y.Scale, y.Offset)
			t.Size = UDim2.new(1, if image then -54 else -14, t.Size.Y.Scale, t.Size.Y.Offset)
		end
	end
end

local cards = {}
for i, skin in Shop.TongueSkins do
	local card = grid:WaitForChild("Carte_" .. i, 10)
	if not card then continue end
	local case = card:FindFirstChild("Case")
	local icon = case and case:FindFirstChild("Icone")
	if icon then icon.ImageTransparency = 1 end
	-- the tongue swatch: a fat rounded tongue shape in the skin's colour
	local sw = (case and case:FindFirstChild("Swatch")) or Instance.new("Frame")
	sw.Name = "Swatch"
	sw.AnchorPoint = Vector2.new(0.5, 0.5)
	sw.Position = UDim2.fromScale(0.5, 0.42)
	sw.Size = UDim2.fromScale(0.36, 0.46)
	sw.BackgroundColor3 = skin.Color
	sw.ZIndex = (icon and icon.ZIndex or 3) + 1
	local c = sw:FindFirstChildOfClass("UICorner") or Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = sw
	local st = sw:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke"); st.Thickness = 3; st.Color = Color3.fromRGB(40, 15, 30); st.Parent = sw
	local line = sw:FindFirstChild("Line") or Instance.new("Frame")
	line.Name = "Line"
	line.AnchorPoint = Vector2.new(0.5, 0)
	line.Position = UDim2.fromScale(0.5, 0.12)
	line.Size = UDim2.fromScale(0.08, 0.5)
	line.BackgroundColor3 = skin.Color:Lerp(Color3.new(0, 0, 0), 0.25)
	line.BorderSizePixel = 0
	line.ZIndex = sw.ZIndex + 1
	line.Parent = sw
	sw.Parent = case or card
	if skin.Rainbow then table.insert(rainbowSwatches, sw) end
	if skin.Neon then
		local glow = sw:FindFirstChild("Glow") or Instance.new("UIGradient")
		glow.Name = "Glow"
		glow.Color = ColorSequence.new(skin.Color:Lerp(Color3.new(1, 1, 1), 0.45), skin.Color)
		glow.Rotation = 90
		glow.Parent = sw
	end
	if case then
		local nom = case:FindFirstChild("Nom")
		if nom then nom.Text = skin.Display end
		local et = case:FindFirstChild("Etiquette")
		if et then
			et.Text = skin.Rarity
			et.TextColor3 = (Yoink.RARITY_COLORS and Yoink.RARITY_COLORS[skin.Rarity]) or et.TextColor3
		end
	end
	-- the mock-up cards each have one button with a different name (Equipe / Equiper / AchatArgent / AchatRobux)
	local btn
	for _, ch in card:GetChildren() do if ch:IsA("GuiButton") and ch ~= case then btn = ch end end
	cards[i] = { card = card, case = case, skin = skin, btn = btn }
end

local function paint(snap)
	if not snap then return end
	local wearing = if (snap.Skin or "") == "" then "Classic" else snap.Skin
	for _, e in cards do
		local s = e.skin
		local owned = Shop.OwnsSkin(snap, s.Name)
		local on = wearing == s.Name
		local coche = e.case and e.case:FindFirstChild("Coche")
		if coche then coche.Visible = on end
		local lock = e.case and e.case:FindFirstChild("Cadenas")
		if lock then lock.Visible = not owned end
		-- selected = yellow border
		local stroke = e.card:FindFirstChild("SelStroke") or Instance.new("UIStroke")
		stroke.Name = "SelStroke"
		stroke.Color = SEL
		stroke.Thickness = 5
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Enabled = selected == s.Name or (selected == nil and on)
		stroke.Parent = e.card
		local btn = e.btn
		if btn then
			local text, theme, image
			if on then text, theme = "EQUIPPED", "gris"
			elseif owned then text, theme = "EQUIP", "blue"
			elseif s.Robux then text, theme, image = "ROBUX", "robux", ROBUX_IMAGE
			else
				-- session 32: not bought yet = always green, with the coin picture (the 🪙 emoji drew as a box)
				text, theme, image = Econ.Short(s.Coins), "green", COIN_IMAGE
			end
			setIcon(btn, image)
			setText(btn, text)
			pcall(UI.Recolor, btn, theme)
		end
	end
end

for _, e in cards do
	local function choose()
		selected = e.skin.Name
		paint(ClientData.Get())
	end
	if e.case and e.case:IsA("GuiButton") then e.case.Activated:Connect(choose) end
	if e.btn and e.btn:IsA("GuiButton") then
		e.btn.Activated:Connect(function()
			selected = e.skin.Name
			local snap = ClientData.Get()
			if snap and e.skin.Robux and not Shop.OwnsSkin(snap, e.skin.Name) then
				local shop = pg:FindFirstChild("MenuShop")
				local b = shop and shop:FindFirstChild("Basculer")
				if b then b:Fire(true) end
				return
			end
			if not SkinRemote then return end
			local ok, msg = SkinRemote:InvokeServer(e.skin.Name)
			if msg and msg ~= "" then banner(msg, if ok then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 170, 170)) end
		end)
	end
end

ClientData.Changed:Connect(paint)
task.spawn(function() paint(ClientData.Get()) end)

-- the Rainbow swatch cycles colours like the real tongue
RunService.RenderStepped:Connect(function()
	if not gui.Enabled then return end
	local t = os.clock()
	for _, sw in rainbowSwatches do sw.BackgroundColor3 = Color3.fromHSV((t * 0.5) % 1, 0.75, 1) end
end)
