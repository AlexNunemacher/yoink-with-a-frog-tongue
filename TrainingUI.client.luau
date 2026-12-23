--[[
	TrainingUI (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 7: fills three Phase 1 menus from real data and sends the purchases to TrainingService.
	  MenuLollipopGym : the lollipops (Owned / Available / Locked), your tongue. Buy in order, with coins.
	  MenuCoachCricket: the 5 stats (level, now -> next, price; red price = can't afford yet).
	  MenuEvolve      : current and next evolution, tongue + coin bars, Evolve button.
	Also: F prompts on the gym, Coach Cricket and Grandpa Toad open their menu, and every lick on
	the gym pad pops "+N 👅" (tongue) over your head. 2026-12-15: the gym trains TONGUE (Strength is gone).
	2026-12-22: the lollipop shop booth + ring are gone; lollipops are bought on the training screen (NEXT LOLLIPOP
	panel, top-left, GymTraining.Achat), the "+N" lick pops start on the right side, and you can step on the pad with
	no lollipop. MenuLollipopGym is still filled but nothing opens it any more.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 2026-12-16: 44 px tap zones on touch
local CoinIcon = require(ReplicatedStorage:WaitForChild("CoinIcon")) -- 2026-12-22: the coin on the in-training lollipop price
local GetMore = require(ReplicatedStorage:WaitForChild("GetMore")) -- 2026-12-20: short of coins / tongue -> that shop row
local SkinBuffs = require(ReplicatedStorage:WaitForChild("SkinBuffs")) -- 2026-12-16: tongue skins = more tongue per lick, wider ring

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Train = remotes:WaitForChild("Train")

local GOOD = Color3.fromRGB(124, 255, 107)
local BAD = (UI.Colors and UI.Colors.FloatError) or Color3.fromRGB(255, 110, 110)
local CANT = Color3.fromRGB(255, 125, 125)
local WHITE = Color3.new(1, 1, 1)

local function setText(label: Instance?, text: string)
	if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then label.Text = text end
end
local function rarityColor(r: string?): Color3
	local rar = UI.Rarities and UI.Rarities[r or "Common"]
	return rar and rar.color or WHITE
end
local function short(n: number): string
	return Econ.Short(n)
end

-- the server's answer shows as a toast under the open menu (Motion.Float got hidden inside the cards)
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "TrainToast"
toastGui.DisplayOrder = 50
toastGui.IgnoreGuiInset = true
toastGui.ResetOnSpawn = false
toastGui.Parent = pg
local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(0.5, 0.5)
toast.Position = UDim2.fromScale(0.5, 0.86)
toast.Size = UDim2.new(0.8, 0, 0, 34)
toast.BackgroundTransparency = 1
toast.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
toast.TextSize = 28
toast.TextTransparency = 1
toast.Text = ""
local toastStroke = Instance.new("UIStroke")
toastStroke.Thickness = 3
toastStroke.Color = Color3.fromRGB(25, 15, 35)
toastStroke.Transparency = 1
toastStroke.Parent = toast
toast.Parent = toastGui
local toastToken = 0
-- 2026-12-15: drawn directly (it answers your click), but never on top of a scene (tongue, catch, hatch, grapple,
-- unlock show): then it waits its turn in Notify. The gym camera doesn't count (you buy and train right there).
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local function showToast(msg: string, color: Color3)
	if Notify.Busy({ Gym = true }) then
		Notify.PushShow(function() showToast(msg, color); return 2.6 end, "Toast:" .. msg)
		return
	end
	toastToken += 1
	local my = toastToken
	toastGui.Enabled = true -- opening a menu hides other ScreenGuis (StudMotion), this one included
	toast.Text = msg
	toast.TextColor3 = color
	toast.TextTransparency, toastStroke.Transparency = 0, 0
	toast.Position = UDim2.fromScale(0.5, 0.88)
	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0.5, 0.86) }):Play()
	task.delay(2.4, function()
		if my ~= toastToken then return end
		TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end)
end
local function ask(_button: GuiObject, action: string, arg: any)
	local before = ClientData.Get()
	local inTutorial = before ~= nil and (before.Tutorial or 0) < 8
	local ok, okServer, msg = pcall(function() return Train:InvokeServer(action, arg) end)
	-- 2026-12-17 playtest: during the tutorial a lollipop buy closes the gym menu, so Grandpa's bubble and the arrow to
	-- the lick pad show at once (the menu hid them and kids had to find the X). Walking back into the ring reopens it.
	if ok and okServer and action == "Lollipop" and inTutorial then
		task.delay(0.6, function()
			local g = pg:FindFirstChild("MenuLollipopGym")
			local b = g and g:FindFirstChild("Basculer")
			if b and b:IsA("BindableEvent") then b:Fire(false) end
		end)
	end
	if not ok then okServer, msg = false, "Couldn't reach the server, try again." end
	if type(msg) == "string" and msg ~= "" then showToast(msg, if okServer then GOOD else BAD) end
	-- 2026-12-17: a lollipop buy plays the purchase stinger, evolving the big unlock, a level up the small one
	local m = if type(msg) == "string" then msg else ""
	-- 2026-12-20 (owner): a buy refused for coins (lollipop, Coach Cricket, Evolve) or tongue (Evolve) opens the Robux
	-- shop on that currency's row and offers the pack that covers it (GetMore; never during the tutorial)
	if not okServer and before then
		local coinCost, tongueNeed
		if action == "Lollipop" then
			local l = Econ.Lollipops[arg]
			coinCost = l and l.Cost
		elseif action == "Stat" and Econ.Stats[arg] then
			coinCost = Econ.StatCost(arg, Econ.StatBought(before, arg))
		elseif action == "Evolve" then
			local nextEvo = Econ.Evolutions[Econ.EvolutionIndex(before.Evolution) + 1]
			coinCost, tongueNeed = nextEvo and nextEvo.Coins, nextEvo and nextEvo.Tongue
		end
		GetMore.Refused(m, coinCost, tongueNeed)
	end
	if not okServer then Sfx.Play("Fail")
	elseif m:find("evolved", 1, true) then Sfx.Play("IslandUnlock")
	elseif m:find("Lick it", 1, true) then Sfx.Play("Purchase")
	else Sfx.Play("Unlock", 1.2, 0.5) end
end

---------------------------------------------------------------- Lollipop Gym
local gym = pg:WaitForChild("MenuLollipopGym"):WaitForChild("Fenetre")
local gymList = gym.Corps.Liste
-- v157: 10 lollipops now; the menu was built with 6 cards, so clone the last one for the rest
do
	local last = gymList:FindFirstChild("Carte_6")
	for i = 7, #Econ.Lollipops do
		if last and not gymList:FindFirstChild("Carte_" .. i) then
			local c = last:Clone()
			-- the live card already carries CoinIcons' coin + the room it made on the left: drop the coin and give
			-- that room back, CoinIcons adds a fresh coin (otherwise 2 coins, or a coin over the price)
			local liveIcon = last:FindFirstChild("CoinIcon", true)
			local extra = if liveIcon and liveIcon.Visible then liveIcon.Size.X.Offset + 4 else 0
			for _, d in c:GetDescendants() do
				if d.Name == "CoinIcon" then d:Destroy()
				elseif d:IsA("UIPadding") and d.Parent and (d.Parent.Name == "Texte" or d.Parent.Name == "Ombre") then
					d.PaddingLeft = UDim.new(0, math.max(0, d.PaddingLeft.Offset - extra))
				end
			end
			c.Name = "Carte_" .. i
			c.LayoutOrder = last.LayoutOrder + (i - 6)
			c.Parent = gymList
		end
	end
	if gymList:IsA("ScrollingFrame") then
		local layout = gymList:FindFirstChildWhichIsA("UIListLayout")
		local sideways = layout and layout.FillDirection == Enum.FillDirection.Horizontal
		gymList.AutomaticCanvasSize = if sideways then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
		gymList.CanvasSize = UDim2.new()
	end
end
-- 2026-12-15 (UI audit): long names ("Galaxy Gobstopper", "Dino Jawbuster", "Nebula Whirlpop") and long descriptions
-- were clipped: they shrink to fit now (TextScaled + a max size). The window title gets the header's full width.
do
	local function shrinkToFit(label: Instance?, maxSize: number, wrap: boolean)
		if not (label and label:IsA("TextLabel")) then return end
		label.TextWrapped = wrap
		label.TextScaled = true
		local cap = label:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
		cap.MaxTextSize = maxSize
		cap.MinTextSize = 8
		cap.Parent = label
	end
	for _, card in gymList:GetChildren() do
		if card.Name:match("^Carte_") then
			shrinkToFit(card:FindFirstChild("Nom"), 32, false)
			shrinkToFit(card:FindFirstChild("Description"), 15, true)
		end
	end
	local titre = gym:FindFirstChild("Entete") and gym.Entete:FindFirstChild("Titre")
	if titre and titre:IsA("TextLabel") then
		titre.Size = UDim2.fromOffset(math.max(titre.Size.X.Offset, gym.Entete.Size.X.Offset - titre.Position.X.Offset - 76), titre.Size.Y.Offset)
		shrinkToFit(titre, 50, false)
	end
end
for i in Econ.Lollipops do
	local card = gymList:FindFirstChild("Carte_" .. i)
	local btn = card and card:FindFirstChild("AchatArgent")
	if btn then Responsive.Tap(btn, function() ask(btn, "Lollipop", i) end) end -- 2026-12-17: 44 px tap zone on touch
end
-- v161b (owner: "fix all the [lollipops] having 1 texture" + "fill the space in the menu"): every card shows its own
-- little 3D lollipop (EconomyConfig.LollipopLooks), big enough to fill the card between the name and the info pill,
-- turning slowly while the menu is open
local lollyViews = {}
local buildLolly -- (look) -> Model: the little 3D lollipop (also shown in the training HUD)
do
	local function piece(parent: Instance, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, neon: boolean?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Shape = shape
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end
	local RAINBOW = { Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 160, 40), Color3.fromRGB(255, 230, 60),
		Color3.fromRGB(90, 220, 90), Color3.fromRGB(70, 160, 255), Color3.fromRGB(170, 90, 255) }
	local function build(look): Model
		local m = Instance.new("Model")
		local head = CFrame.new(0, 1.3, 0)
		piece(m, Enum.PartType.Cylinder, Vector3.new(2.8, 0.32, 0.32), CFrame.new(0, -0.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(250, 250, 245)) -- stick
		if look.Shape == "Ball" then
			piece(m, Enum.PartType.Ball, Vector3.one * 3.6, head, look.A, false)
			piece(m, Enum.PartType.Cylinder, Vector3.new(0.5, 3.66, 3.66), head * CFrame.Angles(0, 0, math.rad(25)), look.B, look.Neon)
			piece(m, Enum.PartType.Cylinder, Vector3.new(0.4, 3.64, 3.64), head * CFrame.Angles(0, math.rad(90), math.rad(-35)), look.C, look.Neon)
		elseif look.Shape == "Halo" then
			for i = 0, 17 do
				local a = i / 18 * math.pi * 2
				piece(m, Enum.PartType.Ball, Vector3.one * 0.85, head * CFrame.new(math.cos(a) * 1.75, math.sin(a) * 1.75, 0), look.A, look.Neon)
			end
			piece(m, Enum.PartType.Ball, Vector3.one * 1.3, head, look.C, look.Neon)
			piece(m, Enum.PartType.Cylinder, Vector3.new(0.12, 3.2, 3.2), head * CFrame.Angles(0, math.rad(90), 0), look.B, false).Transparency = 0.5
		else
			-- flat swirl: a disc facing the camera with rings stacked a hair in front, alternating colours
			local face = head * CFrame.Angles(0, math.rad(90), 0) -- the cylinder's axis (X) points at the camera (+Z)
			piece(m, Enum.PartType.Cylinder, Vector3.new(0.7, 4.2, 4.2), face, look.A, false)
			local n = 4
			for i = 1, n do
				local d = 4.2 * (1 - i / (n + 1))
				local col = if look.Rainbow then RAINBOW[(i % #RAINBOW) + 1] elseif i % 2 == 1 then look.B else look.A
				piece(m, Enum.PartType.Cylinder, Vector3.new(0.72 + i * 0.02, d, d), face, col, look.Neon and i % 2 == 1)
			end
			piece(m, Enum.PartType.Cylinder, Vector3.new(0.84, 0.8, 0.8), face, look.C, look.Neon)
		end
		if look.Dots then
			for i = 1, 9 do
				local a = i * 2.4
				local r = 0.6 + (i % 3) * 0.45
				piece(m, Enum.PartType.Ball, Vector3.one * 0.28, head * CFrame.new(math.cos(a) * r, math.sin(a) * r, 0.5), look.Dots, true)
			end
		end
		m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
		return m
	end
	buildLolly = build
	for i in Econ.Lollipops do
		local card = gymList:FindFirstChild("Carte_" .. i)
		local look = Econ.LollipopLooks and Econ.LollipopLooks[i]
		if not (card and look) then continue end
		local icon = card:FindFirstChild("Icone")
		if icon and icon:IsA("GuiObject") then icon.Visible = false end
		local vp = Instance.new("ViewportFrame")
		vp.Name = "LollyView"
		vp.AnchorPoint = Vector2.new(0.5, 0.5)
		vp.Position = UDim2.new(0.5, 0, 0, 148)
		vp.Size = UDim2.fromOffset(128, 128)
		vp.BackgroundTransparency = 1
		vp.ZIndex = 2 -- under the info pill, so the stick end tucks behind it
		vp.Ambient = Color3.fromRGB(170, 170, 180)
		vp.LightColor = Color3.new(1, 1, 1)
		vp.LightDirection = Vector3.new(-0.6, -1, -0.8)
		local world = Instance.new("WorldModel")
		world.Parent = vp
		local model = build(look)
		model.Parent = world
		local cam = Instance.new("Camera")
		cam.FieldOfView = 40
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.8, 8.2), Vector3.new(0, 0.8, 0))
		cam.Parent = vp
		vp.CurrentCamera = cam
		vp.Parent = card
		lollyViews[i] = { model = model, base = model:GetPivot(), phase = i * 0.7 }
	end
	local gymGui = gym.Parent :: ScreenGui
	game:GetService("RunService").RenderStepped:Connect(function()
		if not (gymGui.Enabled and gym.Visible) then return end
		local t = os.clock()
		for _, v in lollyViews do
			v.model:PivotTo(v.base * CFrame.Angles(0, math.sin(t * 1.1 + v.phase) * 0.55, math.rad(-10) + math.sin(t * 1.7 + v.phase) * 0.05))
		end
	end)
end
local function refreshGym(snap)
	local owned = snap.Lollipops or 0
	for i, lolly in Econ.Lollipops do
		local card = gymList:FindFirstChild("Carte_" .. i)
		if not card then continue end
		setText(card:FindFirstChild("Nom"), lolly.Name)
		local rar = card:FindFirstChild("Rarete")
		setText(rar, lolly.Rarity)
		if rar then rar.TextColor3 = rarityColor(lolly.Rarity) end
		local tip = if i == owned then "\nGo stand on the lick pad!" else "\n" .. lolly.Blurb
		-- what one lick gives YOU (your evolution's tongue multiplier, the x2 Tongue Training pass and your tongue skin included)
		local perLick = Econ.LickTongue({ Lollipops = i, Evolution = snap.Evolution, Gamepasses = snap.Gamepasses, Skin = snap.Skin, FrogSkin = snap.FrogSkin })
		setText(card:FindFirstChild("Description"), "Every lick = +" .. short(perLick) .. " 👅 and +" .. short(Econ.LollipopCoins(i)) .. " coins" .. tip)
		local state = if i == owned then "Licking ✓" elseif i < owned then "Owned" elseif i == owned + 1 then "Available" else "Locked"
		setText(card:FindFirstChild("Stock"), state)
		local btn = card:FindFirstChild("AchatArgent")
		local t = btn and btn:FindFirstChild("Texte")
		if t then
			t.Text = if i <= owned then "✓" else short(lolly.Cost)
			t.TextColor3 = if i <= owned or (i == owned + 1 and snap.Coins >= lolly.Cost) then WHITE else CANT
		end
	end
	local force = gym:FindFirstChild("Force")
	local label = force and force:FindFirstChild("Texte")
	if label then
		-- session 30: a taller window; one short line under the title, the cards start below it (no overlap)
		if not gym:GetAttribute("Laid") then
			gym:SetAttribute("Laid", true)
			-- v162j (owner: "stretch the menu so the black bar is in white space"): 28 taller, bar and cards lower
			gym.Size = UDim2.fromOffset(662, 548)
			local corps = gym:FindFirstChild("Corps")
			if corps then
				corps.Position = UDim2.fromOffset(corps.Position.X.Offset, 154)
				corps.Size = UDim2.fromOffset(corps.Size.X.Offset, 386)
				local liste = corps:FindFirstChild("Liste")
				if liste then liste.Size = UDim2.fromOffset(liste.Size.X.Offset, 378) end
			end
			local lisere = gym:FindFirstChild("LisereCorps")
			if lisere then lisere.Size = UDim2.fromOffset(lisere.Size.X.Offset, 487) end
			-- v163i (owner: "fill the gap with whitespace"): the strip between the header and the cards was see-through
			if corps and not gym:FindFirstChild("FondHaut") then
				local fill = Instance.new("Frame")
				fill.Name = "FondHaut"
				fill.BackgroundColor3 = Color3.new(1, 1, 1)
				fill.BorderSizePixel = 0
				fill.Position = UDim2.fromOffset(corps.Position.X.Offset, 60)
				fill.Size = UDim2.fromOffset(corps.Size.X.Offset, corps.Position.Y.Offset - 60 + 4)
				fill.ZIndex = 0 -- under the white frame line
				local damier = corps:FindFirstChild("Damier")
				if damier then local d = damier:Clone(); d.Size = UDim2.fromScale(1, 1); d.Position = UDim2.new(); d.Parent = fill end
				fill.Parent = gym
			end
		end
		force.Size = UDim2.fromOffset(600, 38)
		force.Position = UDim2.new(force.Position.X.Scale, force.Position.X.Offset, 0, 115)
		label.Size = UDim2.new(1, -20, 1, -8)
		label.TextScaled = true
		label.TextWrapped = false
		label.RichText = true
		label.Text = '👅 <font color="#FFD23F">' .. short(math.floor(snap.Tongue or 0)) .. ' Tongue</font>  ·  Tongue = LUCK <font color="#7CFF6B">x'
			.. string.format("%.2f", Econ.TongueAmountLuck(snap.Tongue)) .. "</font>"
		-- 2026-12-16: your tongue skin's gym buff (SkinBuffs), already inside the per-lick numbers on the cards
		local gymPct = math.floor((SkinBuffs.Gym(snap) - 1) * 100 + 0.5)
		if gymPct > 0 then label.Text ..= '  ·  Skin <font color="#7CFF6B">+' .. gymPct .. "% lick</font>" end
	end
end

---------------------------------------------------------------- Coach Cricket
local cricket = pg:WaitForChild("MenuCoachCricket"):WaitForChild("Fenetre")
local statCards = cricket.Corps.Stats
local NAMES = { TongueSpeed = "Tongue Speed", Stickiness = "Stickiness", JumpPower = "Jump Power", HopSpeed = "Hop Speed" }
-- what each stat does, under its name on the card
local WHAT = {
	TongueSpeed = "Less wait between yoinks",
	Stickiness = "Your tongue reaches farther",
	JumpPower = "Jump higher",
	HopSpeed = "Walk and hop faster",
}
-- 2026-12-15 (belly removed): Belly Size is gone, so the cards past STAT_ORDER (Stat_5) hide and the row centres
for i = #Econ.STAT_ORDER + 1, 8 do
	local card = statCards:FindFirstChild("Stat_" .. i)
	if card then card.Visible = false end
end
do
	local list = statCards:FindFirstChildOfClass("UIListLayout")
	if list then list.HorizontalAlignment = Enum.HorizontalAlignment.Center end
end
for i, stat in Econ.STAT_ORDER do
	local card = statCards:FindFirstChild("Stat_" .. i)
	if not card then continue end
	local nom = card:FindFirstChild("Nom")
	if nom then nom.Position = UDim2.new(nom.Position.X.Scale, nom.Position.X.Offset, 0, 18) end
	local d = card:FindFirstChild("Quoi") or Instance.new("TextLabel")
	d.Name = "Quoi"
	d.BackgroundTransparency = 1
	d.AnchorPoint = Vector2.new(0.5, 0)
	d.Position = UDim2.new(0.5, 0, 0, 36)
	d.Size = UDim2.new(1, -14, 0, 30)
	d.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	d.TextScaled = true
	d.TextWrapped = true
	d.TextColor3 = Color3.fromRGB(225, 235, 250)
	d.Text = WHAT[stat] or ""
	d.ZIndex = 5
	local cap = d:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 14 -- every card's line the same size
	cap.Parent = d
	local st = d:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	st.Thickness = 2
	st.Color = Color3.fromRGB(20, 25, 40)
	st.Parent = d
	d.Parent = card
	for _, n in { "Icone", "Soleil" } do
		local o = card:FindFirstChild(n)
		if o then o.Position = UDim2.new(o.Position.X.Scale, o.Position.X.Offset, 0, 108) end
	end
	local ic = card:FindFirstChild("Icone")
	if ic then ic.Size = UDim2.fromOffset(66, 66) end
end
local function effectText(stat: string, a: number, b: number?): string
	-- ("→" draws like a "+" in this font, so ">")
	if stat == "TongueSpeed" then return if b then string.format("%.2fs > %.2fs", a, b) else string.format("%.2fs", a) end
	if stat == "Stickiness" then return if b then string.format("+%.1f > +%.1f reach", a, b) else string.format("+%.1f reach", a) end
	if stat == "JumpPower" then return if b then string.format("%.1f > %.1f jump", a, b) else string.format("%.1f jump", a) end
	if stat == "HopSpeed" then return if b then string.format("%.1f > %.1f speed", a, b) else string.format("%.1f speed", a) end
	return if b then string.format("%d > %d critters", a, b) else string.format("%d critters", a)
end
for i, stat in Econ.STAT_ORDER do
	local card = statCards:FindFirstChild("Stat_" .. i)
	local btn = card and card:FindFirstChild("Ameliorer")
	if btn then
		btn.Activated:Connect(function() ask(btn, "Stat", stat) end)
		Responsive.MinTap(btn, function() ask(btn, "Stat", stat) end) -- 2026-12-16: 52 tall = ~31 px on a phone
	end
	local eff = card and card:FindFirstChild("Prochain") and card.Prochain:FindFirstChild("Effet")
	if eff then eff.TextScaled = true end
end
local function refreshCricket(snap)
	for i, stat in Econ.STAT_ORDER do
		local card = statCards:FindFirstChild("Stat_" .. i)
		if not card then continue end
		local info = Econ.Stats[stat]
		local bought = Econ.StatBought(snap, stat)
		local maxed = bought >= info.MaxLevel
		setText(card:FindFirstChild("Nom"), NAMES[stat])
		setText(card:FindFirstChild("Niveau"), if maxed then "MAX" else "Lv " .. (bought + 1))
		local prochain = card:FindFirstChild("Prochain")
		if prochain then
			setText(prochain:FindFirstChild("Titre"), if maxed then "Now:" else "Next:")
			setText(prochain:FindFirstChild("Effet"), if maxed then effectText(stat, info.Effect(bought)) else effectText(stat, info.Effect(bought), info.Effect(bought + 1)))
		end
		local btn = card:FindFirstChild("Ameliorer")
		if btn then
			local cost = Econ.StatCost(stat, bought)
			local txt = if maxed then "MAX" else short(cost)
			setText(btn:FindFirstChild("Texte"), txt)
			setText(btn:FindFirstChild("Ombre"), txt)
			local t = btn:FindFirstChild("Texte")
			if t then t.TextColor3 = if maxed or snap.Coins >= cost then WHITE else CANT end
		end
	end
end

---------------------------------------------------------------- Evolve
local evolve = pg:WaitForChild("MenuEvolve"):WaitForChild("Fenetre")
local ev = evolve.Corps
local EMOJI = { Tadpole = "🐟", Frog = "🐸", Bullfrog = "🐸", ["King Frog"] = "👑", ["Cosmic Frog"] = "🌌", ["Magma Frog"] = "🌋", ["Celestial Frog"] = "🌈" }
-- no Robux skip until Phase 9: hide it and center the Evolve button
for _, n in { "Passer", "Ou" } do
	local o = ev:FindFirstChild(n)
	if o then o.Visible = false end
end
local evoBtn = ev:FindFirstChild("Evoluer")
if evoBtn then
	evoBtn.AnchorPoint = Vector2.new(0.5, evoBtn.AnchorPoint.Y)
	evoBtn.Position = UDim2.new(0.5, 0, evoBtn.Position.Y.Scale, evoBtn.Position.Y.Offset)
	evoBtn.Activated:Connect(function() ask(evoBtn, "Evolve") end)
end
local function describe(e): string
	local bits = {}
	if e.CoinMult > 1 then table.insert(bits, "x" .. e.CoinMult .. " Coins") end
	if e.TongueMult > 1 then table.insert(bits, "x" .. e.TongueMult .. " 👅") end
	-- session 35; 2026-12-17: no emoji in the middle (EmojiIcons turned it into a 2nd "Luck": "x1.1 Luck Luck")
	if (e.LuckMult or 1) > 1 then table.insert(bits, "x" .. e.LuckMult .. " Luck") end
	if #bits == 0 then return table.concat(e.Unlocks, ", ") end
	return table.concat(bits, "\n")
end
local function bar(frame: Instance?, frac: number, text: string)
	if not frame then return end
	local fill = frame:FindFirstChild("Remplissage")
	if fill then fill.Size = UDim2.new(math.clamp(frac, 0, 1), 0, 1, 0) end
	setText(frame:FindFirstChild("Valeur"), text)
end
local function refreshEvolve(snap)
	local i = Econ.EvolutionIndex(snap.Evolution)
	local cur, nxt = Econ.Evolutions[i], Econ.Evolutions[i + 1]
	local function fill(panel, e)
		if not panel then return end
		panel.Visible = e ~= nil
		if not e then return end
		setText(panel:FindFirstChild("Emoji"), EMOJI[e.Name] or "🐸")
		setText(panel:FindFirstChild("Rang"), e.Name)
		local multi = panel:FindFirstChild("Multi")
		if multi then multi.TextScaled = true; multi.Text = describe(e) end
	end
	fill(ev:FindFirstChild("Actuel"), cur)
	fill(ev:FindFirstChild("Suivant"), nxt)
	local fleche = ev:FindFirstChild("Fleche")
	if fleche then fleche.Visible = nxt ~= nil end
	local cond = ev:FindFirstChild("Conditions")
	if cond then
		if nxt then
			bar(cond:FindFirstChild("Langue"), snap.Tongue / math.max(nxt.Tongue, 1), "👅 " .. short(math.min(snap.Tongue, nxt.Tongue)) .. " / " .. short(nxt.Tongue) .. " Tongue")
			if nxt.Coins > 0 then
				bar(cond:FindFirstChild("Pieces"), snap.Coins / nxt.Coins, short(math.min(snap.Coins, nxt.Coins)) .. " / " .. short(nxt.Coins) .. " coins")
			else
				bar(cond:FindFirstChild("Pieces"), 1, "Free!")
			end
			local note = cond:FindFirstChild("Note")
			if note then
				note.RichText = true
				note.Text = 'Keeps <font color="#7CFF6B">everything</font>! Unlocks: ' .. table.concat(nxt.Unlocks, ", ")
			end
		else
			bar(cond:FindFirstChild("Langue"), 1, "👅 " .. short(snap.Tongue) .. " Tongue")
			bar(cond:FindFirstChild("Pieces"), 1, "The biggest frog there is!")
			setText(cond:FindFirstChild("Note"), "")
		end
	end
	if evoBtn then
		local label = if nxt then "Evolve" else "MAX"
		setText(evoBtn:FindFirstChild("Texte"), label)
		setText(evoBtn:FindFirstChild("Ombre"), label)
	end
end

---------------------------------------------------------------- refresh on every data change
local function refresh(snap)
	if not snap then return end
	refreshGym(snap)
	refreshCricket(snap)
	refreshEvolve(snap)
end
ClientData.Changed:Connect(refresh)
task.spawn(function() refresh(ClientData.Get()) end)

---------------------------------------------------------------- F prompts open the menus
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local menu = prompt:GetAttribute("Menu")
	-- tutorial step 7: talking to Grandpa Toad gives the gift instead (TutorialService / TutorialClient)
	if (menu == "MenuEvolve" or menu == "MenuQuests") and (ClientData.Get().Tutorial or 0) == 6 then return end
	local gui = menu and pg:FindFirstChild(menu)
	local toggle = gui and gui:FindFirstChild("Basculer")
	if toggle then toggle:Fire(true) end
end)
-- hide the F bubbles while one of these menus is open (they showed through the window)
local windows = { gym, cricket, evolve }
local function syncPrompts()
	local anyOpen = false
	for _, w in windows do
		if w.Visible then anyOpen = true end
	end
	ProximityPromptService.Enabled = not anyOpen
end
for _, w in windows do w:GetPropertyChangedSignal("Visible"):Connect(syncPrompts) end
syncPrompts()

---------------------------------------------------------------- "+N 👅" (tongue) every lick
remotes:WaitForChild("TrainFx").OnClientEvent:Connect(function(power)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head or type(power) ~= "number" then return end
	-- while training, the gym HUD below draws its own pops (by the lollipop) and tongue bursts
	local gym = pg:FindFirstChild("GymTraining")
	if gym and gym.Enabled then return end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 2, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = head
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextSize = 26
	t.TextColor3 = Color3.fromRGB(255, 210, 63)
	t.Text = "+" .. short(power) .. " 👅"
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(25, 15, 35)
	s.Parent = t
	t.Parent = bb
	bb.Parent = pg
	TweenService:Create(bb, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = bb.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6), { Transparency = 1 }):Play()
	task.delay(1.05, bb.Destroy, bb)
	Sfx.Play("Slurp", 1.5 + math.random() * 0.2, 0.25)
end)

---------------------------------------------------------------- session 30: lick pad training mode
-- Step on the lick pad (with a lollipop bought): your frog locks in place facing the big lollipop,
-- the camera holds still and your tongue (your Tongue Tailor colour) licks it, twice a second (server).
-- 2026-12-15: x2 Tongue = click the lick ring when it turns green (see "the lick ring" below; the free x2 bubbles
-- and the hidden TAP button are gone). LEAVE puts everything back.
-- (Ref: Snipe For Animals' range target: locked view, LEAVE.)
local RunService = game:GetService("RunService")
local Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema")) -- shared "clean screen" while locked in
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView")) -- v163k: blockers fade while the gym camera films
-- 2026-12-16 (owner: "make other objects like decor and animals invisible while in the lollipop training"): critters,
-- bugs, power-ups, pond critters/decor, world decor and rarity tags hide while you train (same module as the grapple)
local SceneDeclutter = require(ReplicatedStorage:WaitForChild("SceneDeclutter"))
local ShopConfig = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local INK = Color3.fromRGB(25, 15, 35)
local camera = workspace.CurrentCamera
local padModel = workspace:WaitForChild("Map"):WaitForChild("Shops"):WaitForChild("LollipopGym"):WaitForChild("LickPad", 30)
local padTopPart = padModel and padModel:WaitForChild("Top", 10)
local candy = padModel and padModel:WaitForChild("Candy", 10)
-- v157: the big lollipop on the pad looks like the one you own (its rarity colour), and the sign says what
-- strength does now (luck)
do
	local function paintCandy(snap)
		local lolly = snap and Econ.Lollipops[snap.Lollipops or 0]
		if not (padModel and lolly) then return end
		local YC = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
		local col = YC.RARITY_COLORS[lolly.Rarity] or rarityColor(lolly.Rarity)
		if (snap.Lollipops or 0) > 6 then col = Color3.fromHSV(((snap.Lollipops - 6) * 0.21) % 1, 0.75, 1) end
		-- v161b: the pad lollipop wears the same colours as its card (EconomyConfig.LollipopLooks)
		local look = Econ.LollipopLooks and Econ.LollipopLooks[snap.Lollipops or 0]
		if look then col = look.A end
		for _, n in { "Candy", "Ring3" } do
			local p = padModel:FindFirstChild(n)
			if p then p.Color = col end
		end
		local r2 = padModel:FindFirstChild("Ring2")
		if look and r2 then r2.Color = look.B end
		local center = padModel:FindFirstChild("Center")
		if center then center.Color = col:Lerp(Color3.new(1, 1, 1), 0.35) end
		-- v162d: the Blender lollipop keeps its pink body (owner's sheet); its wide swirl stripe wears your lollipop's colour
		local nl = padModel:FindFirstChild("NewLook")
		local purple = nl and nl:FindFirstChild("Lolly_HeadPurple")
		if purple then purple.Color = col end
		-- 2026-12-15 (new gym model): its second swirl stripe wears the lollipop's swirl colour (LollipopLooks B)
		local headB = nl and nl:FindFirstChild("Lolly_HeadB")
		if look and headB then headB.Color = look.B end
	end
	ClientData.Changed:Connect(paintCandy)
	task.spawn(function() paintCandy(ClientData.Get()) end)
	local sign = padModel and padModel:FindFirstChild("PadSign", true)
	local lbl = sign and sign:FindFirstChildWhichIsA("TextLabel")
	if lbl then
		-- v162c (owner: "condense the text ... to like 4 words")
		-- 2026-12-15 (owner: the gym trains tongue now, not strength)
		lbl.Text = 'LICK TO GROW YOUR <font color="#FFE14A">TONGUE!</font>'
	end
end

local training = false
local mustStepOff = false -- after LEAVE you have to walk off the pad before it grabs you again
local savedCamType = nil
local boostEnd, boostLen = 0, 1 -- x2 Tongue runs until boostEnd (os.clock), boostLen = its full length (for the bar)
local lastLick = 0

---------------------------------------------------------------- 2026-12-15 training HUD (Stud UI)
-- Owner: "improve the UI and looks of when you're in the Lollipop training area. Make it so that you have to use the
-- clicking at a perfect time mechanic to get the 2 times stat buffs while you're licking the Lollipop."
-- Top: a stud panel "TONGUE TRAINING" with your lollipop (turning 3D, spinning sunburst), your tongue, tongue per lick,
-- tongue a second, the x2 timer and a bar to the next island gate. Middle: the lick ring over the lollipop (Perfect
-- Yoink look), "+N" pops and tongue icons flying into your total, PERFECT! / MISS and a COMBO sticker. Bottom: LEAVE.
-- Every root is offsets for a 1050x620 screen + one WindowScale (clamp(min(vx/1050, vy/620), 0.52, 1.18)).
local UserInputService = game:GetService("UserInputService")
local RING = Econ.LickRing
-- 2026-12-16: the green window for YOUR save (tongue skins widen it: SkinBuffs Ring, EconomyConfig.LickRingWindow)
local ringSnap = nil
ClientData.Changed:Connect(function(s) ringSnap = s end)
task.spawn(function() ringSnap = ClientData.Get() end)
local function ringWindow(): (number, number)
	return Econ.LickRingWindow(ringSnap)
end
local GREEN = Color3.fromRGB(124, 255, 107)
local GOLD = Color3.fromRGB(255, 210, 63)
local MISS_RED = Color3.fromRGB(255, 110, 110)
local TONGUE_ICON = "rbxassetid://85629782587939" -- the game's tongue icon (EmojiIcons' 👅)
local DARK = UI.Colors.StrokeDark

local gymGui = Instance.new("ScreenGui")
gymGui.Name = "GymTraining"
gymGui.ResetOnSpawn = false
gymGui.DisplayOrder = 30
gymGui.IgnoreGuiInset = true
gymGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gymGui.Enabled = false
gymGui.Parent = pg

local scales = {}
local function hudScale(): number
	local v = camera.ViewportSize
	return math.clamp(math.min(v.X / 1050, v.Y / 620), 0.52, 1.18)
end
local function addRoot(f: GuiObject)
	local s = Instance.new("UIScale")
	s.Name = "WindowScale"
	s.Scale = hudScale()
	s.Parent = f
	table.insert(scales, s)
end
local function rescale()
	local s = hudScale()
	for _, sc in scales do sc.Scale = s end
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

-- while a ring is up, a see-through full-screen catcher takes the click / tap (made first = under the panel and LEAVE)
local catcher = Instance.new("TextButton")
catcher.Name = "RingCatcher"
catcher.Size = UDim2.fromScale(1, 1)
catcher.BackgroundTransparency = 1
catcher.Text = ""
catcher.AutoButtonColor = false
catcher.Visible = false
catcher.ZIndex = 1
catcher.Parent = gymGui

-- the top panel
local PW = 540
local panel = Instance.new("Frame")
panel.Name = "Panneau"
panel.BackgroundTransparency = 1
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 10)
panel.Size = UDim2.fromOffset(PW, 192)
panel.ZIndex = 2
panel.Parent = gymGui
addRoot(panel)
-- 2026-12-17 phone audit (736x414): the panel sat at y 10, in Roblox's top bar row, its left end under the top bar's
-- left buttons (x 0-208 there). When it would touch a top bar button area it moves just under the top bar; on PC
-- (panel far from the buttons) it stays at y 10.
local panelY = 10
local function placePanel()
	local hs = hudScale()
	local vx = camera.ViewportSize.X
	local x0, x1 = vx / 2 - (PW / 2 + 16) * hs, vx / 2 + PW * hs / 2 -- (16: the tongue sticker hangs over the left end)
	local y = 10
	for _, r in Responsive.Reserved() do
		if (r.Name == "TopbarLeft" or r.Name == "TopbarRight") and x1 > r.Rect.Min.X and x0 < r.Rect.Max.X then
			y = game:GetService("GuiService"):GetGuiInset().Y + 4
		end
	end
	panelY = y
	panel.Position = UDim2.new(0.5, 0, 0, y)
end
placePanel()
Responsive.Changed(placePanel)
local header = UI.StudPanel(panel, { Name = "Entete", Size = UDim2.fromOffset(PW, 46), Gradient = UI.HeaderThemes.pink, ZIndex = 3 })
UI.ShadowText(header, "TONGUE TRAINING", { Size = UDim2.new(1, -150, 1, -8), Position = UDim2.new(0.5, 0, 0.5, 1), Max = 30,
	Stroke = Color3.fromRGB(70, 8, 36), Thickness = 3, ZIndex = 8 })
local sticker = UI.Image(panel, TONGUE_ICON, { Name = "Icone", Size = UDim2.fromOffset(72, 72), Position = UDim2.fromOffset(20, 12), Rotation = -10, ZIndex = 12 })
Motion.Sway(sticker, 4, 1.4)

local body = Instance.new("Frame")
body.Name = "Corps"
body.BackgroundColor3 = UI.Colors.BodyGlass
body.BackgroundTransparency = 0.45
body.BorderSizePixel = 0
body.Position = UDim2.fromOffset(0, 50)
body.Size = UDim2.fromOffset(PW, 108)
body.ZIndex = 2
UI.Corner(body, 6)
UI.Stroke(body, Color3.new(0, 0, 0), 3)
body.Parent = panel
do
	local line = Instance.new("Frame")
	line.Name = "Lisere"
	line.BackgroundTransparency = 1
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale(0.5, 0.5)
	line.Size = UDim2.new(1, -8, 1, -8)
	line.ZIndex = 2
	UI.Corner(line, 4)
	UI.Stroke(line, Color3.new(1, 1, 1), 1.2, 0.6)
	line.Parent = body
end

-- your lollipop: a dark slot with a spinning sunburst and the little 3D lollipop turning in it
local slot = UI.ItemSlot(body, { Name = "Sucette", Button = false, Size = Vector2.new(96, 96), Position = UDim2.fromOffset(6, 6), Icon = "", Title = "", ZIndex = 3 })
local slotName = slot:FindFirstChild("Nom")
if slotName then slotName.Visible = false end
local lollyVp = Instance.new("ViewportFrame")
lollyVp.Name = "LollyView"
lollyVp.AnchorPoint = Vector2.new(0.5, 0.5)
lollyVp.Position = UDim2.fromScale(0.5, 0.5)
lollyVp.Size = UDim2.fromOffset(100, 100)
lollyVp.BackgroundTransparency = 1
lollyVp.ZIndex = 6
lollyVp.Ambient = Color3.fromRGB(170, 170, 180)
lollyVp.LightColor = Color3.new(1, 1, 1)
lollyVp.LightDirection = Vector3.new(-0.6, -1, -0.8)
lollyVp.Parent = slot
local lollyWorld = Instance.new("WorldModel")
lollyWorld.Parent = lollyVp
do
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.8, 8.2), Vector3.new(0, 0.8, 0))
	cam.Parent = lollyVp
	lollyVp.CurrentCamera = cam
end
local hudLolly, hudLollyBase, hudLollyIndex = nil, nil, -1
Motion.SpinSunbursts(slot, 18)

-- row 1: lollipop name (rarity colour) + your tongue (gold, tongue icon)
local lollyName = UI.Text(body, "", { Name = "NomSucette", AnchorPoint = Vector2.zero, Position = UDim2.fromOffset(112, 7),
	Size = UDim2.fromOffset(230, 30), Max = 26, AlignX = Enum.TextXAlignment.Left, Thickness = 3, ZIndex = 6 })
local total = Instance.new("Frame")
total.Name = "Total"
total.BackgroundTransparency = 1
total.AnchorPoint = Vector2.new(1, 0)
total.Position = UDim2.fromOffset(PW - 10, 5)
total.Size = UDim2.fromOffset(190, 34)
total.ZIndex = 6
total.Parent = body
local totalPunch = Instance.new("UIScale")
totalPunch.Name = "Punch"
totalPunch.Parent = total
local totalText = UI.Text(total, "0", { Name = "Valeur", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -38, 0.5, 0),
	Size = UDim2.new(1, -38, 1, 0), Max = 30, AlignX = Enum.TextXAlignment.Right, Color = GOLD, Stroke = Color3.fromRGB(60, 34, 0), Thickness = 3, ZIndex = 7 })
local totalIcon = UI.Image(total, TONGUE_ICON, { Name = "Icone", Size = UDim2.fromOffset(34, 34), Position = UDim2.new(1, -16, 0.5, 0), Rotation = -8, ZIndex = 8 })

-- row 2: per lick + per second
local function chip(name: string, x: number): TextLabel
	local box = UI.InsetBox(body, { Name = name, Size = UDim2.fromOffset(206, 28), Position = UDim2.fromOffset(x, 41), ZIndex = 4 })
	UI.Image(box, TONGUE_ICON, { Name = "Icone", Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(18, 14), Rotation = -8, ZIndex = 7 })
	return UI.Text(box, "", { Name = "Valeur", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 36, 0.5, 0), Size = UDim2.new(1, -44, 1, -6),
		Max = 19, AlignX = Enum.TextXAlignment.Left, Rich = true, ZIndex = 7 })
end
local perLickText = chip("ParLechouille", 112)
local perSecText = chip("ParSeconde", 324)

-- row 3: the x2 timer (a green bar that drains) / how to get it
local boostBox = UI.InsetBox(body, { Name = "Boost", Size = UDim2.fromOffset(418, 28), Position = UDim2.fromOffset(112, 73), ZIndex = 4 })
boostBox.ClipsDescendants = true
local boostFill = Instance.new("Frame")
boostFill.Name = "Remplissage"
boostFill.BackgroundColor3 = Color3.new(1, 1, 1)
boostFill.BorderSizePixel = 0
boostFill.Size = UDim2.fromScale(0, 1)
boostFill.ZIndex = 5
UI.Corner(boostFill, 5)
UI.Gradient(boostFill, UI.seq(Color3.fromRGB(190, 255, 120), Color3.fromRGB(70, 200, 40)), 90)
boostFill.Parent = boostBox
local boostText = UI.Text(boostBox, "", { Name = "Valeur", Size = UDim2.new(1, -12, 1, -6), Max = 18, Rich = true, ZIndex = 7 })

-- the bar to the next island gate
local gateBar = UI.ProgressBar(panel, { Name = "Barre", Size = UDim2.fromOffset(PW, 30), Position = UDim2.fromOffset(0, 162), Progress = 0, Text = "", Max = 20, ZIndex = 4 })
local gateText = gateBar:FindFirstChild("Valeur")
-- 2026-12-17 (owner: "make sure to say tongue is from gym or bugs"): a small line under the bar
local gateHint = UI.Text(panel, "Get tongue: gym + bugs", { Name = "AstuceLangue", AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 196), Size = UDim2.fromOffset(PW, 22), TextSize = 18, Color = WHITE, Stroke = INK,
	Thickness = 2, ZIndex = 4 })

-- COMBO sticker, tilted, overflowing the panel's right edge
local comboHolder = Instance.new("Frame")
comboHolder.Name = "Combo"
comboHolder.BackgroundTransparency = 1
comboHolder.AnchorPoint = Vector2.new(0.5, 0.5)
comboHolder.Position = UDim2.fromOffset(PW - 6, 2)
comboHolder.Size = UDim2.fromOffset(170, 42)
comboHolder.Rotation = 8
comboHolder.ZIndex = 14
comboHolder.Visible = false
comboHolder.Parent = panel
local comboPop = Instance.new("UIScale")
comboPop.Parent = comboHolder
local comboText, comboShadow = UI.ShadowText(comboHolder, "COMBO x2", { Max = 32, Stroke = Color3.fromRGB(70, 30, 0), Thickness = 3,
	Gradient = UI.seq(Color3.fromRGB(255, 250, 170), Color3.fromRGB(255, 200, 40)), ZIndex = 14 })

-- PERFECT! / MISS (middle, above the lollipop)
local resultHolder = Instance.new("Frame")
resultHolder.Name = "Resultat"
resultHolder.BackgroundTransparency = 1
resultHolder.AnchorPoint = Vector2.new(0.5, 0.5)
resultHolder.Position = UDim2.fromScale(0.5, 0.42)
resultHolder.Size = UDim2.fromOffset(460, 90)
resultHolder.ZIndex = 20
resultHolder.Parent = gymGui
addRoot(resultHolder)
local resultInner = Instance.new("Frame")
resultInner.BackgroundTransparency = 1
resultInner.Size = UDim2.fromScale(1, 1)
resultInner.ZIndex = 20
resultInner.Parent = resultHolder
local resultPop = Instance.new("UIScale")
resultPop.Parent = resultInner
local resultText, resultShadow = UI.ShadowText(resultInner, "", { Size = UDim2.new(1, 0, 0, 62), Position = UDim2.new(0.5, 0, 0, 31), Max = 56,
	Thickness = 4, ZIndex = 21, Offset = 3 })
local resultSub = UI.Text(resultInner, "", { Name = "Sous", Size = UDim2.new(1, 0, 0, 28), Position = UDim2.new(0.5, 0, 0, 74), Max = 24, Rich = true, Thickness = 3, ZIndex = 21 })
resultInner.Visible = false
local resultToken = 0
local function showResult(text: string, color: Color3, stroke: Color3, sub: string, big: boolean)
	resultToken += 1
	local my = resultToken
	resultText.Text, resultShadow.Text = text, text
	resultText.TextColor3 = color
	resultShadow.TextColor3 = stroke
	for _, l in { resultText, resultShadow } do
		local st = l:FindFirstChildOfClass("UIStroke")
		if st then st.Color = stroke end
	end
	resultSub.Text = sub
	resultInner.Visible = true
	resultInner.Position = UDim2.new()
	resultPop.Scale = if big then 1.6 else 1.25
	TweenService:Create(resultPop, TweenInfo.new(if big then 0.3 else 0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = if big then 1 else 0.8 }):Play()
	if not big then Motion.Shake(resultInner) end
	task.delay(if big then 1.1 else 0.7, function()
		if my ~= resultToken then return end
		TweenService:Create(resultInner, TweenInfo.new(0.25), { Position = UDim2.fromOffset(0, -18) }):Play()
		TweenService:Create(resultPop, TweenInfo.new(0.25), { Scale = 0.6 }):Play()
		task.delay(0.25, function() if my == resultToken then resultInner.Visible = false end end)
	end)
end

-- LEAVE (orange stud button, bottom middle). "Leave" = the holder (TutorialClient points its hand at it)
local leaveHolder = Instance.new("Frame")
leaveHolder.Name = "Leave"
leaveHolder.BackgroundTransparency = 1
leaveHolder.AnchorPoint = Vector2.new(0.5, 1)
leaveHolder.Position = UDim2.new(0.5, 0, 1, -14)
leaveHolder.Size = UDim2.fromOffset(220, 70)
leaveHolder.ZIndex = 30
leaveHolder.Parent = gymGui
addRoot(leaveHolder)
local leaveBtn = UI.Button(leaveHolder, { Name = "Bouton", Theme = "orange", Size = Vector2.new(210, 64), Position = UDim2.fromScale(0.5, 0.5),
	Text = "LEAVE", TextSize = 38, ZIndex = 30 })
Motion.BindButton(leaveBtn, 1.05)
-- gamepad: (B) on the button's corner
local padHint = UI.Pill(leaveHolder, "B", { Width = 34, Height = 30, Position = UDim2.new(1, -4, 0, 4), TextSize = 18, ZIndex = 40 })
padHint.Visible = false

-- 2026-12-22 (owner: "Have the lollipop shop removed, and add it inside training in the lollipop gym, where you can
-- click to buy the next lollipop and show the name of the lollipop and a small visual of the lollipop. Also move the
-- plus tounge icon off to the right side and put the lollipop buy on the left"): the shop booth + ring are gone; this
-- panel (top-left, under Roblox's top bar) shows the NEXT lollipop: its little 3D model turning in a sunburst slot,
-- name (rarity colour), tongue per lick, price with the coin, BUY (Train "Lollipop", the same server buy as the old
-- menu: "Not enough coins" toast + GetMore). All owned: ALL LOLLIPOPS OWNED! and a grey MAX.
-- You can step on the pad with no lollipop now (no licks until you buy one here). TutorialClient points at
-- GymTraining.Achat's "Acheter" button for the "Buy a lollipop!" step.
local BW = 236
local buyPanel = Instance.new("Frame")
buyPanel.Name = "Achat"
buyPanel.BackgroundTransparency = 1
buyPanel.Size = UDim2.fromOffset(BW, 292)
buyPanel.ZIndex = 2
buyPanel.Parent = gymGui
addRoot(buyPanel)
local function placeBuy()
	local GuiService = game:GetService("GuiService")
	local safe = Responsive.SafeArea()
	local left = math.max(12, safe.Min.X + 8)
	buyPanel.Position = UDim2.fromOffset(left, GuiService:GetGuiInset().Y + 10)
end
placeBuy()
Responsive.Changed(placeBuy)
camera:GetPropertyChangedSignal("ViewportSize"):Connect(placeBuy)
local buyHeader = UI.StudPanel(buyPanel, { Name = "Entete", Size = UDim2.fromOffset(BW, 42), Gradient = UI.HeaderThemes.pink, ZIndex = 3 })
UI.ShadowText(buyHeader, "NEXT LOLLIPOP", { Size = UDim2.new(1, -20, 1, -8), Position = UDim2.new(0.5, 0, 0.5, 1), Max = 24,
	Stroke = Color3.fromRGB(70, 8, 36), Thickness = 3, ZIndex = 8 })
local buyBody = Instance.new("Frame")
buyBody.Name = "Corps"
buyBody.BackgroundColor3 = UI.Colors.BodyGlass
buyBody.BackgroundTransparency = 0.45
buyBody.BorderSizePixel = 0
buyBody.Position = UDim2.fromOffset(0, 46)
buyBody.Size = UDim2.fromOffset(BW, 246)
buyBody.ZIndex = 2
UI.Corner(buyBody, 6)
UI.Stroke(buyBody, Color3.new(0, 0, 0), 3)
buyBody.Parent = buyPanel
do
	local line = Instance.new("Frame")
	line.Name = "Lisere"
	line.BackgroundTransparency = 1
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale(0.5, 0.5)
	line.Size = UDim2.new(1, -8, 1, -8)
	line.ZIndex = 2
	UI.Corner(line, 4)
	UI.Stroke(line, Color3.new(1, 1, 1), 1.2, 0.6)
	line.Parent = buyBody
end
local buySlot = UI.ItemSlot(buyBody, { Name = "Sucette", Button = false, Size = Vector2.new(100, 100), Position = UDim2.fromOffset((BW - 100) / 2, 8), Icon = "", Title = "", ZIndex = 3 })
do local n = buySlot:FindFirstChild("Nom"); if n then n.Visible = false end end
Motion.SpinSunbursts(buySlot, 18)
local buyVp = Instance.new("ViewportFrame")
buyVp.Name = "LollyView"
buyVp.AnchorPoint = Vector2.new(0.5, 0.5)
buyVp.Position = UDim2.fromScale(0.5, 0.5)
buyVp.Size = UDim2.fromOffset(104, 104)
buyVp.BackgroundTransparency = 1
buyVp.ZIndex = 6
buyVp.Ambient = Color3.fromRGB(170, 170, 180)
buyVp.LightColor = Color3.new(1, 1, 1)
buyVp.LightDirection = Vector3.new(-0.6, -1, -0.8)
buyVp.Parent = buySlot
local buyWorld = Instance.new("WorldModel")
buyWorld.Parent = buyVp
do
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.8, 8.2), Vector3.new(0, 0.8, 0))
	cam.Parent = buyVp
	buyVp.CurrentCamera = cam
end
local buyName = UI.Text(buyBody, "", { Name = "Nom", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 112),
	Size = UDim2.fromOffset(BW - 16, 28), Max = 24, Thickness = 3, ZIndex = 6 })
local buyPer = UI.Text(buyBody, "", { Name = "ParLechouille", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 140),
	Size = UDim2.fromOffset(BW - 16, 20), Max = 17, Rich = true, Thickness = 2, ZIndex = 6 })
local priceRow = Instance.new("Frame")
priceRow.Name = "Prix"
priceRow.BackgroundTransparency = 1
priceRow.AnchorPoint = Vector2.new(0.5, 0)
priceRow.Position = UDim2.new(0.5, 0, 0, 162)
priceRow.Size = UDim2.fromOffset(BW - 16, 28)
priceRow.ZIndex = 6
priceRow.Parent = buyBody
do
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.Padding = UDim.new(0, 4)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = priceRow
end
local coinImg = UI.Image(priceRow, CoinIcon.IMAGE, { Name = "Icone", Size = UDim2.fromOffset(28, 28), Rotation = -8, ZIndex = 7 })
coinImg.AnchorPoint = Vector2.zero
coinImg.LayoutOrder = 1
local priceText = UI.Text(priceRow, "", { Name = "Valeur", Size = UDim2.fromOffset(150, 28), TextSize = 24, Color = GOLD,
	Stroke = Color3.fromRGB(60, 34, 0), Thickness = 3, ZIndex = 7, AlignX = Enum.TextXAlignment.Left })
priceText.AnchorPoint = Vector2.zero
priceText.AutomaticSize = Enum.AutomaticSize.X
priceText.Size = UDim2.fromOffset(0, 28)
priceText.LayoutOrder = 2
local buyBtn = UI.Button(buyBody, { Name = "Acheter", Theme = "green", Size = Vector2.new(204, 50), Position = UDim2.new(0.5, 0, 0, 218),
	Text = "BUY", TextSize = 30, ZIndex = 8 })
Motion.BindButton(buyBtn, 1.05)
local buyModel, buyModelBase, buyModelIndex = nil, nil, -1
local buyNext = nil -- the lollipop index BUY buys (nil = all owned)
local buyBusy = false
local function paintBuy(snap)
	if not snap then return end
	local owned = snap.Lollipops or 0
	local nextI = owned + 1
	local info = Econ.Lollipops[nextI]
	buyNext = if info then nextI else nil
	local show = if info then nextI else owned
	if show ~= buyModelIndex then
		buyModelIndex = show
		if buyModel then buyModel:Destroy(); buyModel = nil end
		local look = Econ.LollipopLooks and Econ.LollipopLooks[show]
		if look and buildLolly then
			buyModel = buildLolly(look)
			buyModel.Parent = buyWorld
			buyModelBase = buyModel:GetPivot()
		end
	end
	if info then
		buyName.Text = info.Name:upper()
		buyName.TextColor3 = rarityColor(info.Rarity)
		local per = Econ.LickTongue({ Lollipops = nextI, Evolution = snap.Evolution, Gamepasses = snap.Gamepasses, Skin = snap.Skin, FrogSkin = snap.FrogSkin })
		buyPer.Text = '+' .. short(per) .. ' <font color="#B9C6D2">tongue / lick</font>'
		priceRow.Visible = true
		priceText.Text = short(info.Cost)
		local can = (snap.Coins or 0) >= info.Cost
		priceText.TextColor3 = if can then GOLD else CANT
		UI.SetButtonText(buyBtn, "BUY")
		if buyBtn:GetAttribute("Theme") ~= "green" then UI.Recolor(buyBtn, "green") end
		UI.SetDisabled(buyBtn, false)
	else
		buyName.Text = "ALL LOLLIPOPS OWNED!"
		buyName.TextColor3 = GOLD
		buyPer.Text = '<font color="#B9C6D2">You have the best one</font>'
		priceRow.Visible = false
		UI.SetButtonText(buyBtn, "MAX")
		if buyBtn:GetAttribute("Theme") ~= "gray" then UI.Recolor(buyBtn, "gray") end
		UI.SetDisabled(buyBtn, true)
	end
end
local function onBuy()
	if not buyNext or buyBusy then return end
	buyBusy = true
	ask(buyBtn, "Lollipop", buyNext)
	buyBusy = false
end
Responsive.Tap(buyBtn, onBuy)
ClientData.Changed:Connect(paintBuy)
task.spawn(function() paintBuy(ClientData.Get()) end)

-- the lick ring (the Perfect Yoink ring: a white ring shrinking onto a gold target, both green inside the window)
local ringFrame
do
	local tug = pg:FindFirstChild("TugMeter")
	local src = tug and tug:FindFirstChild("Anneau")
	if src and src:FindFirstChild("Retrecit") and src:FindFirstChild("Cible") then
		ringFrame = src:Clone()
	else
		ringFrame = Instance.new("Frame")
		ringFrame.BackgroundTransparency = 1
		for _, n in { "Cible", "Retrecit" } do
			local f = Instance.new("Frame")
			f.Name = n
			f.BackgroundTransparency = 1
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale(0.5, 0.5)
			f.Size = UDim2.fromScale(1, 1)
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = f
			local st = Instance.new("UIStroke")
			st.Name = "Contour"
			st.Thickness = if n == "Cible" then 6 else 4
			st.Color = if n == "Cible" then GOLD else WHITE
			st.Parent = f
			f.Parent = ringFrame
		end
	end
	for _, d in ringFrame:GetDescendants() do
		if d:IsA("TextLabel") then d:Destroy() end
	end
	ringFrame.Name = "LickRing"
	ringFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	ringFrame.Size = UDim2.fromOffset(130, 130)
	ringFrame.Visible = false
	ringFrame.ZIndex = 10
	ringFrame.Parent = gymGui
	ringFrame.Retrecit.AnchorPoint = Vector2.new(0.5, 0.5)
	ringFrame.Retrecit.Position = UDim2.fromScale(0.5, 0.5)
end
local ringShrink = ringFrame.Retrecit
local ringStroke = ringShrink:WaitForChild("Contour")
local targetStroke = ringFrame.Cible:WaitForChild("Contour")
local ringPop = Instance.new("UIScale")
ringPop.Parent = ringFrame
local ringHint = UI.Text(ringFrame, "", { Name = "Hint", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 14),
	Size = UDim2.fromOffset(380, 32), TextSize = 26, Rich = true, Thickness = 3, ZIndex = 12 })
local function inputKind(): string
	local ok, pref = pcall(function() return UserInputService.PreferredInput end)
	if ok and pref == Enum.PreferredInput.Gamepad then return "Gamepad" end
	if ok and pref == Enum.PreferredInput.Touch then return "Touch" end
	if ok and pref == Enum.PreferredInput.KeyboardAndMouse then return "KeyboardAndMouse" end
	return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Touch" else "KeyboardAndMouse"
end
local function paintInputHints()
	local kind = inputKind()
	ringHint.Text = if kind == "Gamepad" then 'PRESS <font color="#7CFF6B">A</font> ON GREEN!'
		elseif kind == "Touch" then 'TAP ON <font color="#7CFF6B">GREEN</font>!'
		else 'CLICK ON <font color="#7CFF6B">GREEN</font>!'
	padHint.Visible = kind == "Gamepad"
end
paintInputHints()
pcall(function() UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(paintInputHints) end)

---------------------------------------------------------------- HUD numbers
local boosted = false
local comboN = 0
local function setLolly(index: number)
	if index == hudLollyIndex then return end
	hudLollyIndex = index
	if hudLolly then hudLolly:Destroy(); hudLolly = nil end
	local look = Econ.LollipopLooks and Econ.LollipopLooks[index]
	if look and buildLolly then
		hudLolly = buildLolly(look)
		hudLolly.Parent = lollyWorld
		hudLollyBase = hudLolly:GetPivot()
	end
end
local lastTopSnap
local function paintTop(snap)
	if not snap then return end
	lastTopSnap = snap
	local s = math.floor(snap.Tongue or 0)
	local index = snap.Lollipops or 0
	local lollyInfo = Econ.Lollipops[index]
	setLolly(index)
	lollyName.Text = if lollyInfo then lollyInfo.Name:upper() else "NO LOLLIPOP"
	lollyName.TextColor3 = if lollyInfo then rarityColor(lollyInfo.Rarity) else WHITE
	totalText.Text = short(s)
	local per = Econ.LickTongue(snap) * (if boosted then 2 else 1)
	local x2 = if boosted then ' <font color="#7CFF6B">x2</font>' else ""
	perLickText.Text = "+" .. short(per) .. ' <font color="#B9C6D2">/ lick</font>' .. x2
	perSecText.Text = "+" .. short(per * Econ.LICKS_PER_SECOND) .. ' <font color="#B9C6D2">/ sec</font>' .. x2
	-- the goal: the next island's tongue gate
	local nextZone
	for _, z in Econ.Zones do
		if (z.Gate or 0) > s then nextZone = z break end
	end
	local fill = gateBar:FindFirstChild("Remplissage")
	if nextZone then
		if fill then fill.Size = UDim2.new(math.clamp(s / nextZone.Gate, 0.02, 1), 0, 1, 0) end
		gateHint.Visible = true
		if gateText then
			gateText.Text = 'NEXT ISLAND: <font color="#FFD23F">' .. nextZone.Name:upper() .. "</font>  " .. short(s) .. " / " .. short(nextZone.Gate)
		end
	else
		if fill then fill.Size = UDim2.fromScale(1, 1) end
		gateHint.Visible = false
		if gateText then gateText.Text = 'EVERY ISLAND OPEN!  LUCK <font color="#7CFF6B">x' .. string.format("%.2f", Econ.TongueAmountLuck(s)) .. "</font>" end
	end
end
ClientData.Changed:Connect(paintTop)

local function setCombo(n: number)
	comboN = n
	comboHolder.Visible = n >= 2
	if n >= 2 then
		comboText.Text, comboShadow.Text = "COMBO x" .. n, "COMBO x" .. n
		comboPop.Scale = 1.5
		TweenService:Create(comboPop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end
local onRingStart, lickPop -- (set at the end of this script: the lick ring and the lick feedback)

local function padCenter(): (Vector3?, number)
	if not padTopPart then return nil, 0 end
	local r = math.min(padTopPart.Size.Y, padTopPart.Size.Z) / 2 -- a lying cylinder
	return padTopPart.Position, r
end
local function onPadLocal(root: BasePart): boolean
	local c, r = padCenter()
	if not c then return false end
	local p = root.Position
	return Vector2.new(p.X - c.X, p.Z - c.Z).Magnitude <= r and p.Y > c.Y - 2 and p.Y < c.Y + 10
end

local function tongueColor(): (Color3, boolean)
	local skin = player:GetAttribute("TongueSkin") or ""
	local look = if skin ~= "" then ShopConfig.TongueSkin(skin) else nil
	if look and look.Rainbow then return Color3.fromHSV(math.random(), 0.75, 1), false end
	return (look and look.Color) or Color3.fromRGB(255, 110, 150), (look and look.Neon) or false
end

-- v160 (owner: "make the animation more animated for ... licking the lollipop where you can see the tongue waver and
-- the lollipop reacts to being licked"): every lick a wavy tongue (WavyTongue) shoots out, slaps the bottom of the
-- candy, slides up its face and snaps back. The lollipop reacts, only on your screen: it wobbles back and forth on its
-- stick, the candy jiggles like jelly, the swirl dots on its face spin faster, its face flashes, and sparkles + candy
-- crumbs fly off where the tongue hit. Everything goes back exactly as it was when you LEAVE.
local WavyTongue = require(ReplicatedStorage:WaitForChild("WavyTongue"))
local FxLayers = require(ReplicatedStorage:WaitForChild("FxLayers")) -- v161: layered hit effect
local LOLLY_PARTS = { "Candy", "Ring2", "Ring3", "Stick" }
local JIGGLE = { Candy = true, Ring2 = true, Ring3 = true }
local LICK_DUR = math.min(0.42, 0.9 / Econ.LICKS_PER_SECOND) -- 2026-12-17: 4 licks a second -> 0.225 s
local lolly = nil -- the running reaction while you train: springs, swirl dots, crumbs, the tongue

local function lollyStop()
	if not lolly then return end
	lolly.conn:Disconnect()
	for p, o in lolly.orig do
		if p.Parent then p.CFrame, p.Size = o[1], o[2] end
	end
	lolly.fx:Destroy()
	lolly = nil
end

local function fxBit(parent: Instance, shape: Enum.PartType?, color: Color3, mat: Enum.Material?): Part
	local p = Instance.new("Part")
	if shape then p.Shape = shape end
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Color = color
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function lollyStart()
	lollyStop()
	local stick = padModel and padModel:FindFirstChild("Stick")
	local c = padCenter()
	if not (candy and stick and c) then return end
	local L = { orig = {}, theta = 0, omega = 0, q = 0, qv = 0, spin = 0, spinV = 1.2, shine = 0, crumbs = {}, lickT0 = nil, hit = false }
	for _, n in LOLLY_PARTS do
		local p = padModel:FindFirstChild(n)
		if p and p:IsA("BasePart") then L.orig[p] = { p.CFrame, p.Size } end
	end
	-- v162d: the Blender lollipop (LickPad.NewLook) wobbles too: Lolly = "Head" follows the candy, "Stick" tips with the stick
	for _, p in padModel:GetDescendants() do
		if p:IsA("BasePart") and p:GetAttribute("Lolly") then L.orig[p] = { p.CFrame, p.Size } end
	end
	if not L.orig[candy] then return end
	local dir = Vector3.new(candy.Position.X - c.X, 0, candy.Position.Z - c.Z).Unit
	-- the lollipop tips about the bottom of its stick, away from you when licked
	local hinge = CFrame.new(stick.Position - Vector3.new(0, stick.Size.Y / 2, 0))
	local axis = Vector3.yAxis:Cross(dir).Unit
	local candy0 = L.orig[candy][1]
	-- the candy's face toward you, in its own space (its thin axis is X): each disc's radius and how far it sticks out
	local side = if candy0.RightVector:Dot(dir) > 0 then -1 else 1
	local faces = {}
	for _, n in { "Ring3", "Ring2", "Candy" } do
		local p = padModel:FindFirstChild(n)
		if p and L.orig[p] then
			local off = candy0:PointToObjectSpace(L.orig[p][1].Position).X
			table.insert(faces, { r = p.Size.Y / 2, x = off + side * p.Size.X / 2 })
		end
	end
	local function faceX(r: number): number
		local best = side * candy.Size.X / 2
		for _, f in faces do
			if r <= f.r and f.x * side > best * side then best = f.x end
		end
		return best
	end
	local outer = candy.Size.Y / 2

	L.fx = Instance.new("Folder")
	L.fx.Name = "LollyFx"
	L.fx.Parent = workspace
	L.tongue = WavyTongue.new(L.fx, nil, false, 10)
	L.tongue:Hide() -- 2026-12-22: nothing of the tongue shows until the first lick
	-- swirl dots on the face (two arms), they spin
	local dots = {}
	for arm = 0, 1 do
		for i = 0, 5 do
			local d = fxBit(L.fx, Enum.PartType.Cylinder, if arm == 0 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 240, 160))
			local size = 0.3 + i * 0.07
			d.Size = Vector3.new(0.08, size, size)
			table.insert(dots, { p = d, arm = arm, i = i, r = math.min(0.5 + i * 0.47, outer - size / 2 - 0.1) })
		end
	end
	-- a white flash over the face when it gets licked
	local shine = fxBit(L.fx, Enum.PartType.Cylinder, Color3.new(1, 1, 1), Enum.Material.Neon)
	shine.Size = Vector3.new(0.05, outer * 2 * 0.98, outer * 2 * 0.98)
	shine.Transparency = 1
	-- sparkles where the tongue hits
	local sparkAt = fxBit(L.fx, nil, Color3.new(1, 1, 1))
	sparkAt.Size = Vector3.new(0.4, 0.4, 0.4)
	sparkAt.Transparency = 1
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.LightEmission = 1
	spark.Rate = 0
	spark.Lifetime = NumberRange.new(0.35, 0.7)
	spark.Speed = NumberRange.new(4, 9)
	spark.SpreadAngle = Vector2.new(70, 70)
	spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	spark.Rotation = NumberRange.new(0, 360)
	spark.Parent = sparkAt

	local function contact(candyNow: CFrame, y: number): Vector3
		return candyNow * Vector3.new(faceX(math.abs(y)) * (1 - L.q * 0.5) + side * 0.14, y, 0)
	end
	local function onHit(at: Vector3)
		local boosted2 = os.clock() < boostEnd
		local k = if boosted2 then 1.6 else 1
		L.omega += 1.15 * k * (0.85 + math.random() * 0.3)
		L.qv += 2.6 * k
		L.spinV += 7 * k
		L.shine = 1
		sparkAt.Position = at
		spark.Color = ColorSequence.new(candy.Color:Lerp(Color3.new(1, 1, 1), 0.5), Color3.new(1, 1, 1))
		spark:Emit(if boosted2 then 14 else 8)
		Sfx.Play("Pop", 1.35 + math.random() * 0.3, 0.15)
		FxLayers.Burst(at, { color = candy.Color, size = if boosted2 then 2 else 1.5, dir = -dir + Vector3.yAxis * 0.5, normal = -dir, count = 0.7, parent = L.fx })
		local cols = { candy.Color, Color3.new(1, 1, 1), candy.Color:Lerp(Color3.new(1, 1, 1), 0.4) }
		local r2 = padModel:FindFirstChild("Ring2")
		if r2 then table.insert(cols, r2.Color) end
		for i = 1, (if boosted2 then 12 else 7) do
			local b = fxBit(L.fx, nil, cols[(i - 1) % #cols + 1])
			local s = math.random(14, 26) / 100
			b.Size = Vector3.new(s, s, s)
			b.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
			local sideways = axis * (math.random() - 0.5) * 7
			table.insert(L.crumbs, { p = b, t0 = os.clock(), v = -dir * math.random(25, 55) / 10 + sideways + Vector3.new(0, math.random(25, 65) / 10, 0),
				w = Vector3.new(math.random(-12, 12), math.random(-12, 12), math.random(-12, 12)) })
		end
	end

	L.conn = RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 1 / 30)
		local now = os.clock()
		-- springs: the wobble on the stick, the jelly squash, the swirl spin (settles back to a slow turn)
		L.omega += (-85 * L.theta - 3 * L.omega) * dt
		L.theta += L.omega * dt
		L.qv += (-300 * L.q - 9 * L.qv) * dt
		L.q += L.qv * dt
		L.spinV += (1.2 - L.spinV) * (1 - math.exp(-dt * 1.6))
		L.spin += L.spinV * dt
		L.shine = math.max(0, L.shine - dt * 4.5)
		local rot = hinge * CFrame.fromAxisAngle(axis, L.theta) * hinge:Inverse()
		local candyNow = rot * candy0
		for p, o in L.orig do
			if p.Parent then
				if p:GetAttribute("Lolly") == "Head" then
					p.CFrame = candyNow * (candy0:Inverse() * o[1])
				elseif JIGGLE[p.Name] then
					local sz = o[2]
					p.Size = Vector3.new(sz.X * (1 - L.q * 0.5), sz.Y * (1 + L.q * 0.35), sz.Z * (1 + L.q * 0.35))
					p.CFrame = candyNow * (candy0:Inverse() * o[1])
				else
					p.CFrame = rot * o[1]
				end
			end
		end
		local grow = 1 + L.q * 0.35
		for _, d in dots do
			local a = L.spin + d.arm * math.pi + d.i * 0.8
			local r = d.r * grow
			d.p.CFrame = candyNow * CFrame.new(faceX(d.r) * (1 - L.q * 0.5) + side * 0.04, math.sin(a) * r, math.cos(a) * r)
		end
		local front = faceX(0)
		shine.CFrame = candyNow * CFrame.new(front * (1 - L.q * 0.5) + side * 0.08, 0, 0)
		shine.Transparency = 1 - L.shine * 0.55
		-- crumbs fall and fade
		for i = #L.crumbs, 1, -1 do
			local b = L.crumbs[i]
			local age = now - b.t0
			if age > 0.85 then
				b.p:Destroy()
				table.remove(L.crumbs, i)
			else
				b.v += Vector3.new(0, -38, 0) * dt
				b.p.CFrame = (b.p.CFrame + b.v * dt) * CFrame.Angles(b.w.X * dt, b.w.Y * dt, b.w.Z * dt)
				b.p.Transparency = math.clamp((age - 0.55) / 0.3, 0, 1)
			end
		end
		-- the tongue: out to the bottom of the candy, a long lick up its face, then back in
		if L.lickT0 then
			local p = (now - L.lickT0) / LICK_DUR
			local char = player.Character
			local head = char and char:FindFirstChild("Head")
			if p >= 1 or not (head and head:IsA("BasePart")) then
				L.tongue:Hide()
				L.lickT0 = nil
			else
				local mouth = (head.CFrame * CFrame.new(0, -0.35, -head.Size.Z / 2)).Position
				local low, high = -outer * 0.55, outer * 0.5
				local tip, wig
				if p < 0.3 then
					tip = mouth:Lerp(contact(candyNow, low), 1 - (1 - p / 0.3) ^ 2)
					wig = 1
				elseif p < 0.68 then
					if not L.hit then
						L.hit = true
						onHit(contact(candyNow, low))
					end
					local u = (p - 0.3) / 0.38
					tip = contact(candyNow, low + (high - low) * math.sin(u * math.pi / 2))
					wig = 0.5
				else
					tip = contact(candyNow, high):Lerp(mouth, ((p - 0.68) / 0.32) ^ 1.4)
					wig = 0.85
				end
				local len = (tip - mouth).Magnitude
				L.tongue:Draw(mouth, tip, 0.5, len * 0.2 * wig, now) -- 2026-12-22: 0.36 -> 0.5, readable from the gym camera
			end
		end
	end)
	lolly = L
end

-- one lick (the server licks for you twice a second while you stand on the pad)
local function lickOnce()
	if not lolly then return end
	local color, neon = tongueColor()
	lolly.tongue:SetColor(color, neon)
	-- 2026-12-22 (owner: "Fix visual bug where there is an invis tounge in loli gym at start"): the tongue kit is Glass,
	-- which from the gym camera (~40 studs out) reads as a see-through ghost tongue. The gym tongue is solid plastic
	-- (neon skins stay neon) so the lick is clearly visible from the first lick.
	if not neon then
		for _, p in lolly.tongue.folder:GetDescendants() do
			if p:IsA("BasePart") then p.Material = Enum.Material.SmoothPlastic end
		end
	end
	lolly.lickT0 = os.clock()
	lolly.hit = false
end
remotes:WaitForChild("TrainFx").OnClientEvent:Connect(function(power, a, b)
	if power == "Ring" then
		-- the server started a lick ring (id a) at server time b
		if training and onRingStart and type(a) == "number" and type(b) == "number" then onRingStart(a, b) end
		return
	end
	lastLick = os.clock()
	if training then
		lickOnce()
		if lickPop and type(power) == "number" then lickPop(power, a == true) end
	end
end)

-- v163d (owner: "change the angle so theres no portal in the way"): the hub Travel portal stands 25 studs from the gym,
-- so it shows from almost any angle. The camera now films from the other side (the old side looked straight through
-- the portal), and the portal fades out on YOUR screen only while you train (LocalTransparencyModifier).
-- v163d: a catch scene that ends while you train (a popup, a bug grabbed for you...) hands the camera back to
-- normal follow mode, which left the gym screen up with the camera stuck next to your frog. While you train, and
-- no catch scene is playing, the gym view is put back.
local gymCam: CFrame?, gymCamFrom = nil, 0
RunService.RenderStepped:Connect(function()
	if not training or not gymCam or os.clock() - gymCamFrom < 0.6 or Cinema.Busy() then return end
	if camera.CameraType ~= Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Scriptable end
	if (camera.CFrame.Position - gymCam.Position).Magnitude > 0.05 then camera.CFrame = gymCam end
end)

local function hidePortal(on: boolean)
	local hub = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Hub")
	local tp = hub and hub:FindFirstChild("TravelPortal")
	if not tp then return end
	for _, d in tp:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = on and 1 or 0
		elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") then
			if on and d.Enabled then d:SetAttribute("GymHidPortal", true); d.Enabled = false
			elseif not on and d:GetAttribute("GymHidPortal") then d:SetAttribute("GymHidPortal", nil); d.Enabled = true end
		end
	end
end

local function enter()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local c = padCenter()
	if not (root and c and candy) then return end
	training = true
	-- stand just in front of the lollipop, facing it, and freeze there
	local dir = Vector3.new(candy.Position.X - c.X, 0, candy.Position.Z - c.Z).Unit
	local stand = Vector3.new(c.X, root.Position.Y, c.Z) + dir * 2.2
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(stand, stand + dir)
	-- hold still without anchoring (an anchored root stops sending its position, so the server
	-- would think you left the pad): no walking, no jumping, no turning until LEAVE
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.AutoRotate = false
		hum:SetAttribute("GymFrozen", true)
	end
	-- the camera holds still over your shoulder, looking at the lollipop
	savedCamType = camera.CameraType
	camera.CameraType = Enum.CameraType.Scriptable
	-- side view: the frog on one side, the lollipop on the other, both in the top half of the screen
	local right = dir:Cross(Vector3.yAxis)
	-- v161 (owner: "have the lollipop gym zoom out more so you can see the whole thing"): frame the whole pad AND the
	-- whole lollipop, from further out, aimed a little above their middle so they sit below the tongue labels
	local top = candy.Position.Y + candy.Size.Y / 2
	local low = c.Y
	-- v162f: 21 -> 33 out. 2026-12-15b: the pad moved east (Bucky's old spot), far from the portal: film from the -right
	-- side (the +right side looks through a big StudTree whose leaves ClearView can't fade).
	-- 2026-12-15c (new gym model, a 34-stud lollipop, + the Stud UI HUD): the distance and aim are FITTED to the screen,
	-- so the pad and the whole lollipop fill the band between the TONGUE TRAINING panel and LEAVE on every device
	-- (phones are short: a fixed 33-40 studs left the candy's top under the panel).
	local vy = camera.ViewportSize.Y
	local hs = hudScale()
	local bandTop = panelY + 192 * hs + 6 -- under the top panel (panelY: 10, or under the top bar on phones)
	local bandBot = vy - (14 + 70 * hs) - 6 -- above LEAVE
	local tanH = math.tan(math.rad(camera.FieldOfView) / 2)
	local span = top - low + 2.5
	local dist = math.clamp(vy / (2 * tanH * (math.max(bandBot - bandTop, 120) / span)), 30, 70)
	local px = vy / (2 * tanH * dist) -- pixels per stud at that distance
	local aimY = (top + low) / 2 + ((bandTop + bandBot) / 2 - vy / 2) / px
	local mid = Vector3.new((c.X + candy.Position.X) / 2, aimY, (c.Z + candy.Position.Z) / 2)
	local camPos = mid - right * dist - dir * 6 + Vector3.new(0, 5, 0) -- v163d had mid + right * 33
	hidePortal(true)
	TweenService:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.lookAt(camPos, mid) }):Play()
	gymCam, gymCamFrom = CFrame.lookAt(camPos, mid), os.clock()
	-- v163k (owner: "make other objects in the way of animations transparent and return them to normal after"):
	-- anything between the gym camera and your frog / the lollipop fades until you LEAVE
	ClearView.Start("gym", function()
		local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local list = { mid, Vector3.new(candy.Position.X, top - 1, candy.Position.Z) }
		if r then table.insert(list, r.Position) end
		return list
	end, function() return { padModel, candy } end)
	paintTop(ClientData.Get())
	gymGui.Enabled = true
	Cinema.Focus(true) -- hide the HUD, buttons and the big floating labels
	SceneDeclutter.Start("Gym") -- and the critters, bugs and decor (on your screen)
	-- the pad's floating labels would cover the lollipop: hide them while training
	for _, b in padModel.Parent:GetDescendants() do
		if b:IsA("BillboardGui") and b.Enabled then b:SetAttribute("GymHid", true); b.Enabled = false end
	end
	lollyStart() -- v160: the lollipop reacts to every lick
end
local leaveKeepPos = false -- set by the off-pad check: don't step the frog back to the pad
local function leave()
	if not training then return end
	training = false
	hidePortal(false)
	ClearView.Stop("gym")
	mustStepOff = true
	gymGui.Enabled = false
	Cinema.Focus(false)
	SceneDeclutter.Stop("Gym") -- they fade back in
	lollyStop()
	for _, b in padModel.Parent:GetDescendants() do
		if b:IsA("BillboardGui") and b:GetAttribute("GymHid") then b:SetAttribute("GymHid", nil); b.Enabled = true end
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local c = padCenter()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.AutoRotate = true
		hum:SetAttribute("GymFrozen", nil)
		hum.WalkSpeed = (hum:GetAttribute("GymWalk") or 32) -- 2026-12-15: 2x base speed (was 16)
		hum.JumpHeight = (hum:GetAttribute("GymJump") or 7.2)
		hum.JumpPower = (hum:GetAttribute("GymJumpP") or 50)
	end
	if root and not leaveKeepPos then
		if c and candy then
			local dir = Vector3.new(candy.Position.X - c.X, 0, candy.Position.Z - c.Z).Unit
			local out = Vector3.new(c.X, root.Position.Y, c.Z) - dir * 10 -- step off the far side of the pad
			root.CFrame = CFrame.lookAt(out, out - dir)
		end
	end
	camera.CameraType = savedCamType or Enum.CameraType.Custom
end
leaveBtn.Activated:Connect(leave)
-- 2026-12-16 (UI audit): LEAVE is 64 tall, ~38 px on a phone; touch gets a 44 px+ tap zone that also leaves
Responsive.MinTap(leaveBtn, leave)
player.CharacterAdded:Connect(function()
	if training then training = false; gymGui.Enabled = false; camera.CameraType = Enum.CameraType.Custom; Cinema.Focus(false) end
	hidePortal(false)
	ClearView.Stop("gym")
	SceneDeclutter.Stop("Gym", 0) -- reset / death while training: everything back at once
	lollyStop()
end)

---------------------------------------------------------------- lick feedback: "+N" pops and tongue icons into your total
local function candyScreen(): Vector2?
	if not candy then return nil end
	local p, onScreen = camera:WorldToViewportPoint(candy.Position)
	if not onScreen then return nil end
	return Vector2.new(p.X, p.Y)
end
local function punchTotal()
	totalPunch.Scale = 1.18
	TweenService:Create(totalPunch, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end
local function flyIcon(from: Vector2, size: number, delay: number)
	local to = totalIcon.AbsolutePosition + totalIcon.AbsoluteSize / 2
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Image = TONGUE_ICON
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Size = UDim2.fromOffset(size, size)
	img.Rotation = math.random(-25, 25)
	img.ZIndex = 25
	local burst = from + Vector2.new(math.random(-70, 70), math.random(-60, 10)) * hudScale()
	img.Position = UDim2.fromOffset(from.X, from.Y)
	img.Parent = gymGui
	TweenService:Create(img, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(burst.X, burst.Y) }):Play()
	task.delay(0.22 + delay, function()
		if not img.Parent then return end
		local t = TweenService:Create(img, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(size * 0.6, size * 0.6), Rotation = 0 })
		t:Play()
		t.Completed:Connect(function()
			img:Destroy()
			punchTotal()
		end)
	end)
end
-- 2026-12-22 (owner: "move the plus tounge icon off to the right side and put the lollipop buy on the left"): the "+N"
-- pops and the tongue icons start from the right side of the screen (middle height), not over the lollipop
local function popSpot(): Vector2
	local s = hudScale()
	local vs = camera.ViewportSize
	local safe = Responsive.SafeArea()
	local right = math.min(vs.X, safe.Max.X)
	return Vector2.new(right - 170 * s, vs.Y * 0.5)
end
lickPop = function(power: number, x2: boolean, idle: boolean?)
	local at = popSpot()
	local s = hudScale()
	if idle then
		-- (2026-12-17: a small grey "+N" for an AFK lick; unused since licks are automatic at full rate again)
		local h = Instance.new("Frame")
		h.BackgroundTransparency = 1
		h.AnchorPoint = Vector2.new(0.5, 0.5)
		h.Size = UDim2.fromOffset(200 * s, 40 * s)
		local p0 = at + Vector2.new(math.random(-40, 40), math.random(-20, 10)) * s
		h.Position = UDim2.fromOffset(p0.X, p0.Y)
		h.ZIndex = 22
		h.Parent = gymGui
		local l = UI.Text(h, "+" .. short(power), { TextSize = math.floor(24 * s), Color = Color3.fromRGB(190, 196, 206),
			Stroke = Color3.fromRGB(30, 30, 40), Thickness = 2, ZIndex = 23 })
		TweenService:Create(h, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(p0.X, p0.Y - 50 * s) }):Play()
		TweenService:Create(l, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.5), { TextTransparency = 1 }):Play()
		task.delay(0.85, h.Destroy, h)
		return
	end
	-- "+N" (gold; green with a x2 tag while the buff runs) rising from where the tongue hits
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Size = UDim2.fromOffset(260 * s, 54 * s)
	local start = at + Vector2.new(math.random(-50, 50), math.random(-30, 10)) * s
	holder.Position = UDim2.fromOffset(start.X, start.Y)
	holder.ZIndex = 22
	holder.Parent = gymGui
	local txt = "+" .. short(power) .. (if x2 then " x2" else "")
	local label = UI.Text(holder, txt, { TextSize = math.floor((if x2 then 44 else 36) * s), Color = if x2 then GREEN else GOLD,
		Stroke = if x2 then Color3.fromRGB(12, 50, 0) else Color3.fromRGB(60, 34, 0), Thickness = 3, ZIndex = 23 })
	local pop = Instance.new("UIScale")
	pop.Scale = 0.4
	pop.Parent = holder
	TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(holder, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(start.X, start.Y - 90 * s) }):Play()
	local fade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6)
	TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
	local st = label:FindFirstChildOfClass("UIStroke")
	if st then TweenService:Create(st, fade, { Transparency = 1 }):Play() end
	task.delay(0.95, holder.Destroy, holder)
	-- tongue icons burst off the lollipop and fly into your tongue total
	for i = 1, (if x2 then 4 else 2) do
		flyIcon(at, math.floor(30 * s), i * 0.04)
	end
	Sfx.Play("Slurp", 1.5 + math.random() * 0.2, 0.22)
end

---------------------------------------------------------------- the lick ring (2026-12-15)
-- The server starts a ring now and then while you lick (TrainFx "Ring", id, begin). It shrinks onto the gold target over
-- RING.Time; press while it's green (phase From..To) = PERFECT! x2 Tongue. The click's server time stamp goes to the
-- server, which decides. Early / late / no press = MISS, no buff, combo back to 0.
local ring = nil -- { id, begin, sent }
local function ringHide(r)
	if ring ~= r then return end
	ring = nil
	catcher.Visible = false
	TweenService:Create(ringPop, TweenInfo.new(0.14), { Scale = 0.01 }):Play()
	task.delay(0.15, function() if not ring then ringFrame.Visible = false; ringPop.Scale = 1 end end)
end
local function onMiss(why: string)
	setCombo(0)
	showResult("MISS", MISS_RED, Color3.fromRGB(50, 6, 6), '<font color="#E2E6EC">' .. why .. "</font>", false)
	Sfx.Play("Fail", 1.1, 0.35)
	-- a little fizz: grey puffs off the ring
	local c = ringFrame.AbsolutePosition + ringFrame.AbsoluteSize / 2
	for _ = 1, 6 do
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.BackgroundColor3 = Color3.fromRGB(200, 200, 210)
		d.BorderSizePixel = 0
		d.Size = UDim2.fromOffset(12, 12)
		d.Position = UDim2.fromOffset(c.X, c.Y)
		d.ZIndex = 11
		UI.Corner(d, 6)
		d.Parent = gymGui
		local a = math.random() * math.pi * 2
		local r = math.random(40, 80) * hudScale()
		TweenService:Create(d, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.fromOffset(c.X + math.cos(a) * r, c.Y + math.sin(a) * r), BackgroundTransparency = 1, Size = UDim2.fromOffset(4, 4) }):Play()
		task.delay(0.42, d.Destroy, d)
	end
end
local function onPerfect(n: number, secs: number)
	boostEnd, boostLen = os.clock() + secs, secs
	setCombo(n)
	showResult("PERFECT!", GREEN, Color3.fromRGB(12, 50, 0), ('x2 TONGUE FOR <font color="#FFD23F">%gs</font>'):format(secs), true)
	Sfx.Play("Perfect", 1.1, 0.7)
	if lolly then lolly.omega += 2.2; lolly.spinV += 14 end -- the lollipop rocks
	local c = ringFrame.AbsolutePosition + ringFrame.AbsoluteSize / 2
	for i = 1, 8 do flyIcon(c, math.floor(34 * hudScale()), i * 0.03) end
end
local function release()
	local r = ring
	if not r or r.sent then return end
	r.sent = true
	local stamp = workspace:GetServerTimeNow()
	local phase = (stamp - r.begin) / RING.Time
	local from, to = ringWindow()
	local good = phase >= from and phase <= to
	ringStroke.Color = if good then GREEN else MISS_RED
	ringPop.Scale = if good then 1.25 else 0.9
	TweenService:Create(ringPop, TweenInfo.new(0.12), { Scale = 1 }):Play()
	task.spawn(function()
		local ok, okServer, res = pcall(function() return Train:InvokeServer("Perfect", r.id, stamp) end)
		task.delay(0.12, ringHide, r)
		if ok and okServer and type(res) == "table" and res.hit then
			onPerfect(tonumber(res.combo) or 1, tonumber(res.boost) or RING.Boost)
		else
			onMiss(if phase < from then "TOO EARLY" else "TOO LATE")
		end
	end)
end
onRingStart = function(id: number, begin: number)
	ring = { id = id, begin = begin, sent = false }
	ringShrink.Size = UDim2.fromScale(1.8, 1.8)
	ringStroke.Color = WHITE
	ringPop.Scale = 0.3
	TweenService:Create(ringPop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	ringFrame.Visible = true
	catcher.Visible = true
	Sfx.Play("Pop", 1.3, 0.4)
end
RunService.RenderStepped:Connect(function()
	if not gymGui.Enabled then return end
	local s = hudScale()
	-- the ring follows the lollipop's face on screen
	if ringFrame.Visible then
		local at = candyScreen()
		local vs = camera.ViewportSize
		local x = if at then math.clamp(at.X, 100 * s, vs.X - 100 * s) else vs.X / 2
		local y = if at then math.clamp(at.Y, 230 * s, vs.Y - 150 * s) else vs.Y * 0.5
		ringFrame.Position = UDim2.fromOffset(x, y)
		ringFrame.Size = UDim2.fromOffset(130 * s, 130 * s)
		ringHint.TextSize = math.floor(26 * s)
		ringHint.Position = UDim2.new(0.5, 0, 1, 12 * s)
	end
	local r = ring
	if r and not r.sent then
		local phase = (workspace:GetServerTimeNow() - r.begin) / RING.Time
		local k = math.clamp(1.8 - 0.9 * math.max(phase, 0), 0.6, 1.8)
		ringShrink.Size = UDim2.fromScale(k, k)
		local from, to = ringWindow()
		local good = phase >= from and phase <= to
		ringStroke.Color = if good then GREEN else WHITE
		targetStroke.Color = if good then GREEN else GOLD
		if phase > 1 + RING.Overrun then
			r.sent = true
			ringHide(r)
			onMiss("TOO LATE")
		end
	end
	-- the x2 bar drains
	local left = boostEnd - os.clock()
	if left > 0 then
		boostFill.Size = UDim2.fromScale(math.clamp(left / boostLen, 0, 1), 1)
		boostText.Text = ('x2 TONGUE  <font color="#FFD23F">%.1fs</font>'):format(left)
	elseif lastTopSnap and (lastTopSnap.Lollipops or 0) == 0 then
		boostFill.Size = UDim2.fromScale(0, 1)
		boostText.Text = '<font color="#FFD23F">BUY A LOLLIPOP</font> TO START LICKING!' -- 2026-12-22: the BUY panel on the left
	else
		boostFill.Size = UDim2.fromScale(0, 1)
		boostText.Text = 'HIT THE <font color="#7CFF6B">GREEN RING</font> FOR x2 TONGUE!'
	end
	-- the little lollipop turns in its slot
	if hudLolly and hudLollyBase then
		local t = os.clock()
		hudLolly:PivotTo(hudLollyBase * CFrame.Angles(0, math.sin(t * 1.1) * 0.55, math.rad(-10) + math.sin(t * 1.7) * 0.05))
	end
	-- and the next one in the BUY panel
	if buyModel and buyModelBase then
		local t = os.clock() + 1.3
		buyModel:PivotTo(buyModelBase * CFrame.Angles(0, math.sin(t * 1.1) * 0.55, math.rad(-10) + math.sin(t * 1.7) * 0.05))
	end
end)
-- 2026-12-17 (owner: "remove click to lick, just have it lick at that rate all the time"): licks are automatic; a press
-- only answers the lick ring (x2 Tongue bonus)
catcher.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if ring then release() end
	end
end)
local RING_KEYS = {
	[Enum.KeyCode.Space] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.F] = true,
	[Enum.KeyCode.ButtonA] = true, [Enum.KeyCode.ButtonX] = true, [Enum.KeyCode.ButtonR2] = true,
}
UserInputService.InputBegan:Connect(function(input)
	if not training then return end
	if RING_KEYS[input.KeyCode] then
		if ring then release() end
		return
	end
	if input.KeyCode == Enum.KeyCode.ButtonB then leave() end
end)
-- 2026-12-17 (owner: "over the gym in tutorial say, press leave when finished and point to it"): during the tutorial,
-- once you've licked (Tutorial 6-7), a sign + a bouncing white chevron sit right over LEAVE
local leaveTip = Instance.new("Frame")
leaveTip.Name = "LeaveTip"
leaveTip.BackgroundTransparency = 1
leaveTip.AnchorPoint = Vector2.new(0.5, 1)
leaveTip.Position = UDim2.new(0.5, 0, 1, -88)
leaveTip.Size = UDim2.fromOffset(460, 84)
leaveTip.ZIndex = 31
leaveTip.Visible = false
leaveTip.Parent = gymGui
addRoot(leaveTip)
local leaveText = UI.Text(leaveTip, "PRESS LEAVE NOW!", { Name = "Texte", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
	Size = UDim2.new(1, 0, 0, 40), TextSize = 34, Color = WHITE, Stroke = INK, Thickness = 4, ZIndex = 31 })
local chevron = Instance.new("Frame")
chevron.Name = "Chevron"
chevron.BackgroundTransparency = 1
chevron.AnchorPoint = Vector2.new(0.5, 0)
chevron.Position = UDim2.new(0.5, 0, 0, 44)
chevron.Size = UDim2.fromOffset(44, 30)
chevron.ZIndex = 31
chevron.Parent = leaveTip
for _, side in { -1, 1 } do
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(30, 9)
	bar.Position = UDim2.new(0.5, side * 10, 0.5, 0)
	bar.Rotation = side * -35
	bar.BackgroundColor3 = WHITE
	bar.BorderSizePixel = 0
	bar.ZIndex = 32
	UI.Corner(bar, 4)
	local st = Instance.new("UIStroke")
	st.Color = INK
	st.Thickness = 2
	st.Parent = bar
	bar.Parent = chevron
end
local function inTutorialAfterLick(): boolean
	local snap = ClientData.Get()
	local t = snap and snap.Tutorial or 8
	return t >= 6 and t < 8
end
-- 2026-12-17 (owner: Garden in ~2 min): in the tutorial you lick until the Garden is in reach: the next island's gate,
-- minus Grandpa's portal gift (+25, TutorialService.GIFT_TONGUE) if you haven't had it yet (Tutorial < 7). Until then
-- the sign says KEEP LICKING! with the count; then PRESS LEAVE NOW! with the chevron over LEAVE. The gymGui attribute
-- LeaveReady says which one is up (for TutorialClient).
local PORTAL_GIFT = 25
local function leaveGoal(snap): number?
	local s = snap and snap.Tongue or 0
	for _, z in Econ.Zones do
		if (z.Gate or 0) > s then return z.Gate - (if (snap.Tutorial or 8) < 7 then PORTAL_GIFT else 0) end
	end
	return nil
end
RunService.RenderStepped:Connect(function()
	if not gymGui.Enabled then return end
	local tip = training and inTutorialAfterLick()
	leaveTip.Visible = tip
	local ready = true
	if tip then
		local snap = ClientData.Get()
		local goal = leaveGoal(snap)
		local have = math.floor(snap and snap.Tongue or 0)
		ready = goal == nil or have >= goal
		leaveText.Text = if ready or goal == nil then "PRESS LEAVE NOW!" else "KEEP LICKING! " .. have .. " / " .. goal
		leaveText.TextColor3 = if ready then WHITE else GOLD
		chevron.Visible = ready
		if ready then chevron.Position = UDim2.new(0.5, 0, 0, 44 + math.abs(math.sin(os.clock() * 4)) * 8) end
	end
	if gymGui:GetAttribute("LeaveReady") ~= ready then gymGui:SetAttribute("LeaveReady", ready) end
	-- 2026-12-17 phone audit: the gap follows the HUD scale (LEAVE is 70 x scale tall), so on a 414 px phone the tip
	-- sits right on LEAVE (it floated 27 px above it). At 1080p (scale 1.18) it gives the old -88.
	local hs = hudScale()
	local leaveTop = 14 + 70 * hs
	leaveTip.Position = UDim2.new(0.5, 0, 1, -math.round(leaveTop - 8))
end)
local function ringReset()
	ring = nil
	ringFrame.Visible, catcher.Visible = false, false
	resultInner.Visible = false
	setCombo(0)
	boostEnd = 0
end
gymGui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not gymGui.Enabled then ringReset() end
end)

local offPadTicks = 0
task.spawn(function()
	while true do
		task.wait(0.15)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local snap = ClientData.Get()
		if root and not training then
			local on = onPadLocal(root)
			if not on then mustStepOff = false end
			-- 2026-12-22: no lollipop needed to step in (the shop is gone: you buy your first one in the training screen)
			if on and not mustStepOff and snap then enter() end
		end
		-- 2026-12-22: moved off the pad without LEAVE (teleport, respawn, POND/Travel): leave properly, so the camera and
		-- jump come back (they stayed Scriptable / 0 before)
		if training then
			if not root or not onPadLocal(root) then
				offPadTicks += 1
				if offPadTicks >= 3 then
					offPadTicks = 0
					leaveKeepPos = true
					leave()
					leaveKeepPos = false
					continue
				end
			else
				offPadTicks = 0
			end
		end
		if training then
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then
				-- other scripts set walk speed / jump from your stats: keep them at 0 while training
				if hum.WalkSpeed > 0 then hum:SetAttribute("GymWalk", hum.WalkSpeed); hum.WalkSpeed = 0 end
				if hum.JumpHeight > 0 then hum:SetAttribute("GymJump", hum.JumpHeight); hum.JumpHeight = 0 end
				if hum.JumpPower > 0 then hum:SetAttribute("GymJumpP", hum.JumpPower); hum.JumpPower = 0 end
			end
			local left = boostEnd - os.clock()
			if (left > 0) ~= boosted then
				boosted = left > 0
				paintTop(lastTopSnap)
			end
		end
	end
end)
