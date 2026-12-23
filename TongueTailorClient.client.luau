--[[
	TongueTailorClient (StarterPlayerScripts, LocalScript) - session 29
	Makes the Tongue Tailor menu work. Its 8 cards (MenuTongueTailor.Fenetre.Corps.Grille.Carte_1..8) show
	ShopConfig.TongueSkins: a tongue swatch in the skin's colour, name, rarity, and one button:
	  EQUIPPED (grey) / EQUIP (blue) / coin picture + price (always green, session 32) / ROBUX (opens the Shop).
	Tapping a card selects it (yellow border); the button asks Remotes.TongueSkin to buy and/or wear it.
	Session 33: two tabs on top, 👅 TONGUES and 🐸 FROGS. The Frogs tab is a copy of the card grid showing
	ShopConfig.FrogSkins (a little frog face in the skin colour; "Your Avatar" shows your headshot), bought/worn
	through Remotes.FrogSkin. ShopService puts a frog hood + eyes on your character (your colours and clothes stay).
	Session 35: a third tab, ⬆ UPGRADE: the 50 tongue levels (EconomyConfig tongue levels) bought in order with
	Remotes.TongueUpgrade. Each level = shorter tugs, more reach, more mutation luck.
	2026-12-16 (owner: skins "have a use and are not just cosmetic"): every tongue / frog card shows its buff from
	SkinBuffs in green under the picture ("+15% Luck", "+10% Coins/s", "+20% Gym tongue", "+20% Easier ring"), one per line;
	the picture sits a little higher to make room.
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
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local GetMore = require(ReplicatedStorage:WaitForChild("GetMore")) -- 2026-12-20: short of coins -> the shop's Coins row
-- 2026-12-20 (owner: "if it costs robux, have it prompt to buy the item instantly"): a Robux skin's button opens the
-- shop AND Roblox's buy window for what holds it: Rainbow = the Rainbow Tongue pass, Golden = the Big Frog Bundle
-- (a one-time offer: if it is not on offer the server says so). Not during the tutorial (only the shop opens).
local ROBUX_SKIN = { Rainbow = "RainbowTongue", Golden = "BigFrogBundle" }
local function robuxSkin(name: string)
	local shop = Players.LocalPlayer.PlayerGui:FindFirstChild("MenuShop")
	local b = shop and shop:FindFirstChild("Basculer")
	if b then b:Fire(true) end
	local key = ROBUX_SKIN[name]
	local snap = ClientData.Get()
	if key and snap and (snap.Tutorial or 0) >= 8 then
		task.delay(0.5, function() GetMore.Robux(key) end)
	end
end
-- 2026-12-17: a buy ("✨ New ..." from ShopService) plays the purchase stinger; a refusal the fail blip
local function buySound(ok, msg)
	if ok and type(msg) == "string" and msg:find("New ", 1, true) then Sfx.Play("Purchase") elseif not ok then Sfx.Play("Fail") end
end
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 2026-12-16: 44 px tap zones on touch
local Yoink = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local SkinBuffs = require(ReplicatedStorage:WaitForChild("SkinBuffs")) -- 2026-12-16: what each skin gives
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkinRemote = remotes:WaitForChild("TongueSkin", 30)

local gui = pg:WaitForChild("MenuTongueTailor")
local grid = gui:WaitForChild("Fenetre"):WaitForChild("Corps"):WaitForChild("Grille")
local corps = grid.Parent
local FrogRemote = remotes:WaitForChild("FrogSkin", 30)
for i = 1, 8 do grid:WaitForChild("Carte_" .. i, 10) end
local frogGrid = corps:FindFirstChild("GrilleFrog") or grid:Clone()
frogGrid.Name = "GrilleFrog"
local SEL = Color3.fromRGB(255, 230, 60)
local selected = nil
local rainbowSwatches = {}

-- 2026-12-15 (owner: "use that tongue for everything now"): every swatch shows the real 3D tongue (WavyTongue built
-- from the Blender TongueKit) in the skin's colour, gently wiggling, seen from above (groove up, tip at the bottom).
-- Without the kit the old flat swatch stays.
local WavyTongue = require(ReplicatedStorage:WaitForChild("WavyTongue"))
local tongues3D = {} -- { tongue, color?, neon?, rainbow? }
local function tongue3D(sw: Frame, color: Color3, neon: boolean?)
	if not WavyTongue.Kit() then return nil end
	local vp = sw:FindFirstChild("Tongue3D") or Instance.new("ViewportFrame")
	vp:ClearAllChildren()
	vp.Name = "Tongue3D"
	vp.BackgroundTransparency = 1
	vp.AnchorPoint = Vector2.new(0.5, 0.5)
	vp.Position = UDim2.fromScale(0.5, 0.5)
	vp.Size = UDim2.fromScale(1.5, 1.25)
	vp.Ambient = Color3.fromRGB(200, 200, 200)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.5, -1, -0.6)
	vp.ZIndex = sw.ZIndex + 2
	local world = Instance.new("WorldModel")
	world.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 7.5, -0.35), Vector3.new(0, 0, -0.35), Vector3.zAxis) -- mouth end up
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = sw
	-- the flat swatch steps back: no fill, no outline, no middle line
	sw.BackgroundTransparency = 1
	for _, d in sw:GetChildren() do
		if d:IsA("UIStroke") then d.Enabled = false elseif d:IsA("Frame") and d ~= vp then d.Visible = false end
	end
	local t = WavyTongue.new(world, color, neon, 8)
	local entry = { tongue = t, seed = math.random() * 10, neon = neon }
	table.insert(tongues3D, entry)
	return entry
end
local function drawTongues3D()
	local now = os.clock()
	for _, e in tongues3D do
		if e.rainbow then e.tongue:SetColor(Color3.fromHSV((now * 0.5) % 1, 0.75, 1), e.neon) end
		e.tongue:Draw(Vector3.new(0, 0, 1.7), Vector3.new(0, 0, -1.7), 0.62, 0.22, now * 0.35 + e.seed)
	end
end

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

-- 2026-12-16: the green buff lines on a card (Stud UI text: Montserrat Heavy, green, dark green tinted outline).
-- Between the picture and the rarity; nothing for the free Classic / Your Avatar.
local BUFF_FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local function buffLines(case: GuiObject?, b)
	if not case then return end
	local old = case:FindFirstChild("Buff")
	if old then old:Destroy() end
	local parts = SkinBuffs.Parts(b)
	if #parts == 0 then return end
	local t = Instance.new("TextLabel")
	t.Name = "Buff"
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.new(0.5, 0, 1, -20) -- just above the rarity line
	t.Size = UDim2.new(1, if Responsive.IsTouch() then -8 else -24, 0, (if Responsive.IsTouch() then 18 else 13) * #parts)
	t.FontFace = BUFF_FONT
	t.Text = table.concat(parts, "\n")
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(124, 255, 107)
	t.ZIndex = 8
	local cap = Instance.new("UITextSizeConstraint"); cap.MaxTextSize = 13; cap.Parent = t
	local st = Instance.new("UIStroke"); st.Thickness = 2; st.Color = Color3.fromRGB(26, 36, 2); st.Parent = t
	t.Parent = case
	return t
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
	sw.Position = UDim2.fromScale(0.5, 0.42) -- v163i: lower, the rarity sits under it now (2026-12-16: higher + smaller, buff lines under it)
	sw.Size = UDim2.fromScale(0.3, 0.36)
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
	local t3 = tongue3D(sw, skin.Color, skin.Neon)
	if t3 and skin.Rainbow then t3.rainbow = true end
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
			et.AnchorPoint = Vector2.new(0.5, 1) -- v163i (owner: "put the rarity below the frog, same for the tongue")
			et.Position = UDim2.new(0.5, 0, 1, -2)
			et.TextColor3 = (Yoink.RARITY_COLORS and Yoink.RARITY_COLORS[skin.Rarity]) or et.TextColor3
		end
	end
	buffLines(case, SkinBuffs.OfTongue(skin.Name))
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
		Responsive.Tap(e.btn, function() -- 2026-12-17: ~31 px on a phone, 44 px tap zone
			selected = e.skin.Name
			local snap = ClientData.Get()
			if snap and e.skin.Robux and not Shop.OwnsSkin(snap, e.skin.Name) then
				robuxSkin(e.skin.Name)
				return
			end
			if not SkinRemote then return end
			local ok, msg = SkinRemote:InvokeServer(e.skin.Name)
			buySound(ok, msg)
			if msg and msg ~= "" then banner(msg, if ok then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 170, 170)) end
			if not ok then GetMore.Refused(msg, e.skin.Coins) end
		end)
	end
end

---------------------------------------------------------------- Frogs tab (session 33)
local DARK = Color3.fromRGB(40, 15, 30)
local function round(g, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(r or 0.5, 0); c.Parent = g end
local function stroke(g) local s = Instance.new("UIStroke"); s.Thickness = 3; s.Color = DARK; s.Parent = g end
-- a little frog face drawn with frames: head, two eyes on top, a smile, pink cheeks
local function frogFace(parent, skin, z)
	local old = parent:FindFirstChild("FrogFace")
	if old then old:Destroy() end
	local face = Instance.new("Frame")
	face.Name = "FrogFace"
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.49) -- v163i: a bit lower, the rarity sits under it now (2026-12-16: higher + smaller, buff lines under it)
	face.Size = UDim2.fromScale(0.48, 0.3)
	face.BackgroundColor3 = skin.Color
	face.ZIndex = z
	round(face, 0.45); stroke(face)
	if skin.Neon then
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new(skin.Color:Lerp(Color3.new(1, 1, 1), 0.4), skin.Color)
		g.Rotation = 90
		g.Parent = face
	end
	for _, side in { -1, 1 } do
		local ball = Instance.new("Frame")
		ball.AnchorPoint = Vector2.new(0.5, 0.5)
		ball.Position = UDim2.fromScale(0.5 + side * 0.26, -0.05)
		ball.Size = UDim2.fromScale(0.42, 0.66)
		ball.BackgroundColor3 = skin.Color
		ball.ZIndex = z + 1
		round(ball); stroke(ball)
		ball.Parent = face
		local white = Instance.new("Frame")
		white.AnchorPoint = Vector2.new(0.5, 0.5)
		white.Position = UDim2.fromScale(0.5, 0.45)
		white.Size = UDim2.fromScale(0.7, 0.7)
		white.BackgroundColor3 = skin.Eye or Color3.fromRGB(255, 255, 255)
		white.ZIndex = z + 2
		round(white)
		white.Parent = ball
		local pupil = Instance.new("Frame")
		pupil.AnchorPoint = Vector2.new(0.5, 0.5)
		pupil.Position = UDim2.fromScale(0.5, 0.55)
		pupil.Size = UDim2.fromScale(0.45, 0.5)
		pupil.BackgroundColor3 = Color3.fromRGB(25, 20, 20)
		pupil.ZIndex = z + 3
		round(pupil)
		pupil.Parent = white
		local cheek = Instance.new("Frame")
		cheek.AnchorPoint = Vector2.new(0.5, 0.5)
		cheek.Position = UDim2.fromScale(0.5 + side * 0.33, 0.62)
		cheek.Size = UDim2.fromScale(0.16, 0.16)
		cheek.BackgroundColor3 = Color3.fromRGB(255, 140, 170)
		cheek.BackgroundTransparency = 0.2
		cheek.ZIndex = z + 1
		round(cheek)
		cheek.Parent = face
	end
	local smile = Instance.new("Frame")
	smile.AnchorPoint = Vector2.new(0.5, 0.5)
	smile.Position = UDim2.fromScale(0.5, 0.66)
	smile.Size = UDim2.fromScale(0.36, 0.08)
	smile.BackgroundColor3 = DARK
	smile.ZIndex = z + 1
	round(smile)
	smile.Parent = face
	if skin.Spots then
		for k, p in { { 0.2, 0.35 }, { 0.78, 0.3 }, { 0.62, 0.84 } } do
			local s = Instance.new("Frame")
			s.AnchorPoint = Vector2.new(0.5, 0.5)
			s.Position = UDim2.fromScale(p[1], p[2])
			s.Size = UDim2.fromScale(0.1, 0.16)
			s.BackgroundColor3 = skin.Spots
			s.ZIndex = z + 1
			round(s)
			s.Parent = face
		end
	end
	face.Parent = parent
	return face
end

frogGrid.Visible = false
frogGrid.Parent = corps
local frogCards = {}
for i, skin in Shop.FrogSkins do
	local card = frogGrid:FindFirstChild("Carte_" .. i)
	if not card then continue end
	local case = card:FindFirstChild("Case")
	local icon = case and case:FindFirstChild("Icone")
	if skin.Name == "None" then
		if icon then
			icon.ImageTransparency = 0
			task.spawn(function()
				local ok, img = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
				if ok then icon.Image = img end
			end)
		end
	else
		if icon then icon.ImageTransparency = 1 end
		frogFace(case or card, skin, (icon and icon.ZIndex or 3) + 1)
	end
	if case then
		local nom = case:FindFirstChild("Nom")
		if nom then nom.Text = skin.Display end
		local et = case:FindFirstChild("Etiquette")
		if et then
			et.Text = skin.Rarity
			et.AnchorPoint = Vector2.new(0.5, 1) -- v163i (owner: "put the rarity below the frog, same for the tongue")
			et.Position = UDim2.new(0.5, 0, 1, -2)
			et.TextColor3 = (Yoink.RARITY_COLORS and Yoink.RARITY_COLORS[skin.Rarity]) or et.TextColor3
		end
	end
	buffLines(case, SkinBuffs.OfFrog(skin.Name))
	local btn
	for _, ch in card:GetChildren() do if ch:IsA("GuiButton") and ch ~= case then btn = ch end end
	frogCards[i] = { card = card, case = case, skin = skin, btn = btn }
end
local selectedFrog = nil
local function paintFrogs(snap)
	if not snap then return end
	local wearing = if (snap.FrogSkin or "") == "" then "None" else snap.FrogSkin
	for _, e in frogCards do
		local s = e.skin
		local owned = Shop.OwnsFrogSkin(snap, s.Name)
		local on = wearing == s.Name
		local coche = e.case and e.case:FindFirstChild("Coche")
		if coche then coche.Visible = on end
		local lock = e.case and e.case:FindFirstChild("Cadenas")
		if lock then lock.Visible = not owned end
		local st = e.card:FindFirstChild("SelStroke") or Instance.new("UIStroke")
		st.Name = "SelStroke"
		st.Color = SEL
		st.Thickness = 5
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Enabled = selectedFrog == s.Name or (selectedFrog == nil and on)
		st.Parent = e.card
		if e.btn then
			local text, theme, image
			if on then text, theme = "EQUIPPED", "gris"
			elseif owned then text, theme = "EQUIP", "blue"
			elseif s.Robux then text, theme, image = "ROBUX", "robux", ROBUX_IMAGE
			else text, theme, image = Econ.Short(s.Coins), "green", COIN_IMAGE end
			setIcon(e.btn, image)
			setText(e.btn, text)
			pcall(UI.Recolor, e.btn, theme)
		end
	end
end
for _, e in frogCards do
	if e.case and e.case:IsA("GuiButton") then
		e.case.Activated:Connect(function() selectedFrog = e.skin.Name; paintFrogs(ClientData.Get()) end)
	end
	if e.btn and e.btn:IsA("GuiButton") then
		Responsive.Tap(e.btn, function() -- 2026-12-17: 44 px tap zone on touch
			selectedFrog = e.skin.Name
			local snap = ClientData.Get()
			if snap and e.skin.Robux and not Shop.OwnsFrogSkin(snap, e.skin.Name) then
				robuxSkin(e.skin.Name)
				return
			end
			if not FrogRemote then return end
			local ok, msg = FrogRemote:InvokeServer(e.skin.Name)
			buySound(ok, msg)
			if msg and msg ~= "" then banner(msg, if ok then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 170, 170)) end
			if not ok then GetMore.Refused(msg, e.skin.Coins) end
		end)
	end
end

---------------------------------------------------------------- ⬆ UPGRADE tab (session 35): the 50 tongue levels
-- One panel: your tongue (swatch in its tier colour), "Lv N / 50", its name, what the next level gives
-- (tug time, reach, luck: now -> next) and one BUY button (coin picture + price). Remotes.TongueUpgrade.
local UpRemote = remotes:WaitForChild("TongueUpgrade", 30)
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
local upPanel = corps:FindFirstChild("PanneauUpgrade") or Instance.new("Frame")
upPanel.Name = "PanneauUpgrade"
upPanel.BackgroundTransparency = 1
upPanel.Visible = false
upPanel:ClearAllChildren()
upPanel.Parent = corps
local function label(name, text, pos, size, ts, color, xa)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position, l.Size = pos, size
	l.FontFace = FONT
	l.Text = text
	l.RichText = true
	l.TextScaled = true
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.TextXAlignment = xa or Enum.TextXAlignment.Left
	l.ZIndex = 6
	local c = Instance.new("UITextSizeConstraint"); c.MaxTextSize = ts; c.Parent = l
	local s = Instance.new("UIStroke"); s.Thickness = 2.5; s.Color = DARK; s.Parent = l
	l.Parent = upPanel
	return l
end
-- the tongue picture
local upSw = Instance.new("Frame")
upSw.Name = "Swatch"
upSw.AnchorPoint = Vector2.new(0.5, 0.5)
upSw.Position = UDim2.fromScale(0.16, 0.36)
upSw.Size = UDim2.fromScale(0.16, 0.5)
upSw.ZIndex = 6
round(upSw, 0.5); stroke(upSw)
local upLine = Instance.new("Frame")
upLine.AnchorPoint = Vector2.new(0.5, 0)
upLine.Position = UDim2.fromScale(0.5, 0.12)
upLine.Size = UDim2.fromScale(0.08, 0.5)
upLine.BorderSizePixel = 0
upLine.ZIndex = 7
upLine.Parent = upSw
upSw.Parent = upPanel
local upTongue = tongue3D(upSw, Econ.TongueLevelColor(0), false)
local upAspect = Instance.new("UIAspectRatioConstraint"); upAspect.AspectRatio = 0.62; upAspect.Parent = upSw
local upLevel = label("Niveau", "", UDim2.fromScale(0.02, 0.66), UDim2.fromScale(0.28, 0.12), 30, Color3.fromRGB(255, 230, 60), Enum.TextXAlignment.Center)
local upName = label("Nom", "", UDim2.fromScale(0.33, 0.03), UDim2.fromScale(0.65, 0.14), 34)
local upNext = label("Suivant", "", UDim2.fromScale(0.33, 0.17), UDim2.fromScale(0.65, 0.09), 20, Color3.fromRGB(200, 230, 255))
local rows = {}
for i, r in { { "Tug", "⏱ Tug time" }, { "Reach", "📏 Reach" }, { "Luck", "🍀 Luck" } } do
	label("Titre" .. r[1], r[2], UDim2.fromScale(0.33, 0.28 + (i - 1) * 0.12), UDim2.fromScale(0.3, 0.1), 24)
	rows[r[1]] = label("Val" .. r[1], "", UDim2.fromScale(0.6, 0.28 + (i - 1) * 0.12), UDim2.fromScale(0.38, 0.1), 24, Color3.fromRGB(124, 255, 107))
end
-- 50 little pips: one per level
local pips = Instance.new("Frame")
pips.Name = "Pips"
pips.BackgroundTransparency = 1
pips.Position = UDim2.fromScale(0.03, 0.82)
pips.Size = UDim2.fromScale(0.94, 0.05)
pips.Parent = upPanel
local pipList = {}
for i = 1, Econ.TONGUE_LEVELS do
	local p = Instance.new("Frame")
	p.Position = UDim2.new((i - 1) / Econ.TONGUE_LEVELS, 1, 0, 0)
	p.Size = UDim2.new(1 / Econ.TONGUE_LEVELS, -2, 1, 0)
	p.BorderSizePixel = 0
	p.ZIndex = 6
	round(p, 0.3)
	p.Parent = pips
	pipList[i] = p
end
local upBtn
local templateBtn = (cards[1] and cards[1].btn)
if templateBtn then
	upBtn = templateBtn:Clone()
	upBtn.Name = "Acheter"
	upBtn.AnchorPoint = Vector2.new(0.5, 0)
	upBtn.Position = UDim2.fromScale(0.655, 0.65)
	upBtn.Size = UDim2.new(0.4, 0, 0.14, 0)
	upBtn.Parent = upPanel
end
local function pct(x) return math.floor(x * 100 + 0.5) end
local function paintUp(snap)
	if not snap then return end
	local L = snap.TongueLevel or 0
	local N = math.min(L + 1, Econ.TONGUE_LEVELS)
	local maxed = L >= Econ.TONGUE_LEVELS
	local col = Econ.TongueLevelColor(L)
	upSw.BackgroundColor3 = col
	upLine.BackgroundColor3 = col:Lerp(Color3.new(0, 0, 0), 0.25)
	if upTongue then upTongue.tongue:SetColor(col, false) end
	upLevel.Text = ("Lv %d / %d"):format(L, Econ.TONGUE_LEVELS)
	upName.Text = Econ.TongueLevelName(L)
	upName.TextColor3 = col
	upNext.Text = if maxed then "👑 MAXED! The best tongue in the pond" else "Next: " .. Econ.TongueLevelName(N)
	local arrow = if maxed then "" else " → "
	local function two(a, b) return if maxed then a else a .. arrow .. "<font color=\"#FFE23C\">" .. b .. "</font>" end
	rows.Tug.Text = two("-" .. (100 - pct(Econ.TongueTug(L))) .. "%", "-" .. (100 - pct(Econ.TongueTug(N))) .. "%")
	rows.Reach.Text = two(("+%.1f"):format(Econ.TongueReach(L)), ("+%.1f studs"):format(Econ.TongueReach(N)))
	rows.Luck.Text = two(("x%.2f"):format(Econ.TongueLuck(L)), ("x%.2f"):format(Econ.TongueLuck(N)))
	for i, p in pipList do
		p.BackgroundColor3 = if i <= L then Econ.TongueLevelColor(i) else Color3.fromRGB(60, 40, 55)
	end
	if upBtn then
		if maxed then
			setIcon(upBtn, nil); setText(upBtn, "MAXED"); pcall(UI.Recolor, upBtn, "gris")
		else
			setIcon(upBtn, COIN_IMAGE); setText(upBtn, Econ.Short(Econ.TongueLevelCost(N)))
			pcall(UI.Recolor, upBtn, if snap.Coins >= Econ.TongueLevelCost(N) then "green" else "gris")
		end
	end
end
if upBtn then
	upBtn.Activated:Connect(function()
		if not UpRemote then return end
		local before = ClientData.Get()
		local ok, msg = UpRemote:InvokeServer()
		Sfx.Play(if ok then "Purchase" else "Fail")
		if msg and msg ~= "" then banner(msg, if ok then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 170, 170)) end
		if not ok then -- 2026-12-20: short of coins -> the shop's Coins row
			local level = math.min(((before and before.TongueLevel) or 0) + 1, Econ.TONGUE_LEVELS)
			GetMore.Refused(msg, Econ.TongueLevelCost(level))
		end
	end)
end
ClientData.Changed:Connect(paintUp)
task.spawn(function() paintUp(ClientData.Get()) end)

-- the three tabs: copies of a card button, above the grids (the grids move down to make room)
local TAB_H = 46
local tabs = {}
local function showTab(which)
	grid.Visible = which == "Tongue"
	frogGrid.Visible = which == "Frog"
	upPanel.Visible = which == "Up"
	for k, b in tabs do pcall(UI.Recolor, b, if k == which then "yellow" else "gris") end
end
local template = (cards[1] and cards[1].btn) or (frogCards[1] and frogCards[1].btn)
upPanel.Position = grid.Position
upPanel.Size = grid.Size
if template and not corps:FindFirstChild("Onglet_Tongue") then
	for _, g in { grid, frogGrid, upPanel } do
		g.Position = UDim2.new(g.Position.X.Scale, g.Position.X.Offset, 0, 4 + TAB_H + 6)
		g.Size = UDim2.new(g.Size.X.Scale, g.Size.X.Offset, 1, -(4 + TAB_H + 10))
	end
	for i, t in { { "Tongue", "👅 TONGUES" }, { "Frog", "🐸 FROGS" }, { "Up", "⬆ UPGRADE" } } do
		local b = template:Clone()
		b.Name = "Onglet_" .. t[1]
		local ic = b:FindFirstChild("Icone")
		if ic then ic:Destroy() end
		b.AnchorPoint = Vector2.zero
		b.Position = UDim2.fromOffset(10 + (i - 1) * 176, 4)
		b.Size = UDim2.fromOffset(166, TAB_H)
		b.Parent = corps
		setIcon(b, nil)
		setText(b, t[2])
		b.Activated:Connect(function() showTab(t[1]) end)
		-- 2026-12-16 (UI audit): the tabs are 46 tall = ~27 px on a phone; touch gets a 44 px+ tap zone
		Responsive.MinTap(b, function() showTab(t[1]) end)
		tabs[t[1]] = b
	end
	showTab("Tongue")
end
-- the mock-up's unused side tab rail (Tongues / Frogs, never wired) doubled the top tabs: hide it
local rail = gui.Fenetre:FindFirstChild("Onglets")
if rail then rail.Visible = false end

ClientData.Changed:Connect(paintFrogs)
task.spawn(function() paintFrogs(ClientData.Get()) end)

ClientData.Changed:Connect(paint)
task.spawn(function() paint(ClientData.Get()) end)

-- the Rainbow swatch cycles colours like the real tongue
RunService.RenderStepped:Connect(function()
	if not gui.Enabled then return end
	local t = os.clock()
	for _, sw in rainbowSwatches do sw.BackgroundColor3 = Color3.fromHSV((t * 0.5) % 1, 0.75, 1) end
	drawTongues3D()
end)
