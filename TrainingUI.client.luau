--[[
	TrainingUI (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 7: fills three Phase 1 menus from real data and sends the purchases to TrainingService.
	  MenuLollipopGym : the 6 lollipops (Owned / Available / Locked), your Strength. Buy in order.
	  MenuCoachCricket: the 5 stats (level, now -> next, price; red price = can't afford yet).
	  MenuEvolve      : current and next evolution, tongue + coin bars, Evolve button.
	Also: F prompts on the gym, Coach Cricket and Grandpa Toad open their menu, and every lick on
	the gym pad pops "+N 💪" over your head.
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
local function showToast(msg: string, color: Color3)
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
	local ok, okServer, msg = pcall(function() return Train:InvokeServer(action, arg) end)
	if not ok then okServer, msg = false, "Couldn't reach the server, try again." end
	if type(msg) == "string" and msg ~= "" then showToast(msg, if okServer then GOOD else BAD) end
	if okServer then Sfx.Play("Unlock", 1.2, 0.5) else Sfx.Play("Fail") end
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
for i in Econ.Lollipops do
	local card = gymList:FindFirstChild("Carte_" .. i)
	local btn = card and card:FindFirstChild("AchatArgent")
	if btn then btn.Activated:Connect(function() ask(btn, "Lollipop", i) end) end
end
-- v161b (owner: "fix all the [lollipops] having 1 texture" + "fill the space in the menu"): every card shows its own
-- little 3D lollipop (EconomyConfig.LollipopLooks), big enough to fill the card between the name and the info pill,
-- turning slowly while the menu is open
local lollyViews = {}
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
		local tip = if i == owned then "\nGo stand on the 💪 Pad and lick!" else "\n" .. lolly.Blurb
		setText(card:FindFirstChild("Description"), "Every lick = +" .. short(lolly.Power) .. " 💪 and +" .. short(Econ.LollipopCoins(i)) .. " coins" .. tip)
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
		label.Text = '💪 <font color="#FFD23F">' .. short(snap.Strength or 1) .. '</font>  ·  Strength = LUCK <font color="#7CFF6B">x'
			.. string.format("%.2f", Econ.StrengthLuck(snap.Strength)) .. "</font>"
	end
end

---------------------------------------------------------------- Coach Cricket
local cricket = pg:WaitForChild("MenuCoachCricket"):WaitForChild("Fenetre")
local statCards = cricket.Corps.Stats
local NAMES = { TongueSpeed = "Tongue Speed", Stickiness = "Stickiness", JumpPower = "Jump Power", HopSpeed = "Hop Speed", BellySize = "Belly Size" }
-- what each stat does, under its name on the card
local WHAT = {
	TongueSpeed = "Less wait between yoinks",
	Stickiness = "Your tongue reaches farther",
	JumpPower = "Jump higher",
	HopSpeed = "Walk and hop faster",
	BellySize = "Carry more critters at once",
}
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
	if btn then btn.Activated:Connect(function() ask(btn, "Stat", stat) end) end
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
	if (e.LuckMult or 1) > 1 then table.insert(bits, "x" .. e.LuckMult .. " 🍀 Luck") end -- session 35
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
			bar(cond:FindFirstChild("Langue"), snap.Tongue / math.max(nxt.Tongue, 1), "👅 " .. short(math.min(snap.Tongue, nxt.Tongue)) .. " / " .. short(nxt.Tongue) .. " studs")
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
			bar(cond:FindFirstChild("Langue"), 1, "👅 " .. short(snap.Tongue) .. " studs")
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

---------------------------------------------------------------- "+N 💪" every lick
remotes:WaitForChild("TrainFx").OnClientEvent:Connect(function(power)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head or type(power) ~= "number" then return end
	-- session 30c: while training, the "+N 💪" pops rise on the LEFT of the screen (not behind the top text)
	local gym = pg:FindFirstChild("GymTraining")
	if gym and gym.Enabled then
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.new(0.22 + math.random(-4, 4) / 100, 0, 0.55, 0)
		t.Size = UDim2.fromOffset(220, 50)
		t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
		t.TextSize = 40
		t.TextColor3 = Color3.fromRGB(255, 210, 63)
		t.Text = "+" .. short(power) .. " 💪"
		local s = Instance.new("UIStroke")
		s.Thickness = 4
		s.Color = Color3.fromRGB(25, 15, 35)
		s.Parent = t
		t.Parent = gym
		TweenService:Create(t, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = t.Position - UDim2.fromScale(0, 0.14) }):Play()
		TweenService:Create(t, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6), { TextTransparency = 1 }):Play()
		TweenService:Create(s, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6), { Transparency = 1 }):Play()
		task.delay(1.05, t.Destroy, t)
		Sfx.Play("Slurp", 1.5 + math.random() * 0.2, 0.25)
		return
	end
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
	t.Text = "+" .. short(power) .. " 💪"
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

---------------------------------------------------------------- session 30: Strength Pad training mode
-- Step on the 💪 Strength Pad (with a lollipop bought): your frog locks in place facing the big lollipop,
-- the camera holds still and your tongue (your Tongue Tailor colour) licks it. Tap the big purple button
-- for extra licks; tap a floating x2 bubble for 3 s of double licks. LEAVE puts everything back.
-- (Ref: Snipe For Animals' range target: locked view, big tap button, LEAVE.)
local RunService = game:GetService("RunService")
local Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema")) -- shared "clean screen" while locked in
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView")) -- v163k: blockers fade while the gym camera films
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
	end
	ClientData.Changed:Connect(paintCandy)
	task.spawn(function() paintCandy(ClientData.Get()) end)
	local sign = padModel and padModel:FindFirstChild("PadSign", true)
	local lbl = sign and sign:FindFirstChildWhichIsA("TextLabel")
	if lbl then
		-- v162c (owner: "condense the text ... to like 4 words")
		lbl.Text = 'LICK TO GET <font color="#FFE14A">STRONGER!</font>'
	end
end

local training = false
local mustStepOff = false -- after LEAVE you have to walk off the pad before it grabs you again
local savedCamType = nil
local boostEnd = 0
local lastLick = 0

local gymGui = Instance.new("ScreenGui")
gymGui.Name = "GymTraining"
gymGui.ResetOnSpawn = false
gymGui.DisplayOrder = 30
gymGui.IgnoreGuiInset = true
gymGui.Enabled = false
gymGui.Parent = pg
local gymScale = Instance.new("UIScale")
gymScale.Parent = gymGui
local function rescale()
	local v = camera.ViewportSize
	gymScale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 720), 0.6, 1.2)
end
rescale()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local function glabel(parent, text, size, color, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.Text = text
	t.TextSize = size
	t.TextColor3 = color or WHITE
	t.RichText = true
	local s = Instance.new("UIStroke"); s.Thickness = math.max(2, size / 10); s.Color = INK; s.Parent = t
	for k, v in props or {} do t[k] = v end
	t.Parent = parent
	return t
end
-- top: what you have and what's next (one line each)
local topLbl = glabel(gymGui, "", 46, WHITE, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(700, 52) })
local nextLbl = glabel(gymGui, "", 30, WHITE, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 126), Size = UDim2.fromOffset(600, 34) })
local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0, 164)
bar.Size = UDim2.fromOffset(460, 36)
bar.BackgroundColor3 = Color3.fromRGB(30, 26, 40)
do local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = bar; local s = Instance.new("UIStroke"); s.Thickness = 3; s.Color = INK; s.Parent = bar end
bar.Parent = gymGui
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0.3, 1)
barFill.BackgroundColor3 = Color3.fromRGB(255, 120, 190)
do local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = barFill end
barFill.Parent = bar
local barText = glabel(bar, "", 22, WHITE, { Size = UDim2.fromScale(1, 1), ZIndex = 3 })
local boostLabel = glabel(gymGui, "", 34, Color3.fromRGB(255, 225, 70), { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 208), Size = UDim2.fromOffset(400, 40), Visible = false })

-- the big purple TAP button
local tap = Instance.new("TextButton")
tap.Name = "Tap"
tap.AutoButtonColor = false
tap.AnchorPoint = Vector2.new(0.5, 0.5)
tap.Position = UDim2.new(0.5, 0, 1, -200)
tap.Size = UDim2.fromOffset(130, 130)
tap.BackgroundColor3 = Color3.fromRGB(160, 80, 255)
tap.Text = ""
do
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = tap
	local s = Instance.new("UIStroke"); s.Thickness = 6; s.Color = Color3.fromRGB(90, 30, 170); s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = tap
	local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)); g.Rotation = 90; g.Parent = tap
end
glabel(tap, "👆", 80, WHITE, { Size = UDim2.fromScale(1, 0.8), Position = UDim2.fromScale(0, 0.05) })
glabel(tap, "TAP!", 28, WHITE, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 6, 1, 4), Size = UDim2.fromOffset(70, 32) })
local tapScale = Instance.new("UIScale"); tapScale.Parent = tap
tap.Parent = gymGui
tap.Visible = false -- session 30b: no TAP button (licking is automatic; pop the x2 bubbles)

-- LEAVE (orange: no red buttons)
local leaveBtn = Instance.new("TextButton")
leaveBtn.Name = "Leave"
leaveBtn.AutoButtonColor = false
leaveBtn.AnchorPoint = Vector2.new(0.5, 1)
leaveBtn.Position = UDim2.new(0.5, 0, 1, -40)
leaveBtn.Size = UDim2.fromOffset(300, 84)
leaveBtn.BackgroundColor3 = Color3.fromRGB(255, 150, 40)
leaveBtn.FontFace = FONT
leaveBtn.Text = "LEAVE"
leaveBtn.TextSize = 50
leaveBtn.TextColor3 = WHITE
do
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 16); c.Parent = leaveBtn
	local s = Instance.new("UIStroke"); s.Thickness = 4; s.Color = INK; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = leaveBtn
	local ts = Instance.new("UIStroke"); ts.Thickness = 3; ts.Color = INK; ts.Parent = leaveBtn
	local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 205)); g.Rotation = 90; g.Parent = leaveBtn
end
leaveBtn.Parent = gymGui

local boosted = false -- a x2 bubble is running: a green "x2" sits next to the Strength number
local lastTopSnap
local function paintTop(snap)
	if not snap then return end
	lastTopSnap = snap
	local s = snap.Strength or 1
	topLbl.Text = '💪 STRENGTH: <font color="#FFD23F">' .. short(s) .. "</font>"
		.. (if boosted then ' <font color="#7CFF6B">x2</font>' else "")
	-- next goal: the next Strength tier. v157: Strength = luck, so the goal shows the luck you'll have there
	local tier = Econ.StrengthTier(s)
	local goal = Econ.StrengthTiers[tier + 1]
	if goal then
		nextLbl.Text = ('LUCK x%.2f · NEXT: <font color="#7CFF6B">x%.2f LUCK</font>'):format(Econ.StrengthLuck(s), Econ.StrengthLuck(goal))
		barFill.Size = UDim2.fromScale(math.clamp(s / goal, 0.02, 1), 1)
		barText.Text = short(s) .. " / " .. short(goal)
	else
		nextLbl.Text = ("MAX TIER! LUCK x%.2f"):format(Econ.StrengthLuck(s))
		barFill.Size = UDim2.fromScale(1, 1)
		barText.Text = short(s)
	end
end
ClientData.Changed:Connect(paintTop)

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
local LICK_DUR = 0.42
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
				L.tongue:Draw(mouth, tip, 0.36, len * 0.2 * wig, now)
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
	lolly.lickT0 = os.clock()
	lolly.hit = false
end
remotes:WaitForChild("TrainFx").OnClientEvent:Connect(function()
	lastLick = os.clock()
	if training then lickOnce() end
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
	-- whole lollipop, from further out, aimed a little above their middle so they sit below the Strength labels
	local top = candy.Position.Y + candy.Size.Y / 2
	local low = c.Y
	local mid = Vector3.new((c.X + candy.Position.X) / 2, (top + low) / 2 + 2, (c.Z + candy.Position.Z) / 2)
	-- v162f (owner: "zoom out the lollipop gym a little further so the whole lollipop is in view"): 21 -> 33 out
	local camPos = mid + right * 33 - dir * 6 + Vector3.new(0, 6, 0) -- v163d: other side (was mid - right * 33)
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
	-- the pad's floating labels would cover the lollipop: hide them while training
	for _, b in padModel.Parent:GetDescendants() do
		if b:IsA("BillboardGui") and b.Enabled then b:SetAttribute("GymHid", true); b.Enabled = false end
	end
	lollyStart() -- v160: the lollipop reacts to every lick
end
local function leave()
	if not training then return end
	training = false
	hidePortal(false)
	ClearView.Stop("gym")
	mustStepOff = true
	gymGui.Enabled = false
	Cinema.Focus(false)
	lollyStop()
	for _, c in gymGui:GetChildren() do if c.Name == "Bubble" then c:Destroy() end end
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
	if root then
		if c and candy then
			local dir = Vector3.new(candy.Position.X - c.X, 0, candy.Position.Z - c.Z).Unit
			local out = Vector3.new(c.X, root.Position.Y, c.Z) - dir * 10 -- step off the far side of the pad
			root.CFrame = CFrame.lookAt(out, out - dir)
		end
	end
	camera.CameraType = savedCamType or Enum.CameraType.Custom
end
leaveBtn.Activated:Connect(leave)
player.CharacterAdded:Connect(function()
	if training then training = false; gymGui.Enabled = false; camera.CameraType = Enum.CameraType.Custom; Cinema.Focus(false) end
	hidePortal(false)
	ClearView.Stop("gym")
	lollyStop()
end)

local lastTapAt = 0
tap.Activated:Connect(function()
	if not training or os.clock() - lastTapAt < 0.26 then return end
	lastTapAt = os.clock()
	tapScale.Scale = 0.88
	TweenService:Create(tapScale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.spawn(function() pcall(function() Train:InvokeServer("Tap") end) end)
end)

-- x2 bubbles (3 s of double licks)
local function spawnBubble()
	local b = Instance.new("TextButton")
	b.Name = "Bubble"
	b.AutoButtonColor = false
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	local side = if math.random() < 0.5 then math.random(18, 32) else math.random(68, 82)
	b.Position = UDim2.fromScale(side / 100, math.random(38, 62) / 100)
	b.Size = UDim2.fromOffset(96, 96)
	b.BackgroundColor3 = Color3.fromRGB(255, 120, 190)
	b.BackgroundTransparency = 0.1
	b.FontFace = FONT
	b.Text = "x2"
	b.TextSize = 40
	b.TextColor3 = WHITE
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = b
	local st = Instance.new("UIStroke"); st.Thickness = 4; st.Color = WHITE; st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = b
	local ts = Instance.new("UIStroke"); ts.Thickness = 3; ts.Color = Color3.fromRGB(120, 20, 80); ts.Parent = b
	local sc = Instance.new("UIScale"); sc.Scale = 0; sc.Parent = b
	b.Parent = gymGui
	TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(b, TweenInfo.new(4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Position = b.Position - UDim2.fromScale(0, 0.15) }):Play()
	local popped = false
	b.Activated:Connect(function()
		if popped then return end
		popped = true
		TweenService:Create(sc, TweenInfo.new(0.15), { Scale = 1.5 }):Play()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		task.delay(0.16, b.Destroy, b)
		Sfx.Play("Slurp", 2, 0.5)
		local ok, okServer = pcall(function() return Train:InvokeServer("Bubble") end)
		if ok and okServer then boostEnd = os.clock() + 3 end
	end)
	task.delay(4, function() if b.Parent and not popped then b:Destroy() end end)
end

task.spawn(function()
	local nextBubble = os.clock() + 4
	while true do
		task.wait(0.15)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local snap = ClientData.Get()
		if root and not training then
			local on = onPadLocal(root)
			if not on then mustStepOff = false end
			if on and not mustStepOff and snap and (snap.Lollipops or 0) > 0 then enter() end
		end
		if training then
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then
				-- other scripts set walk speed / jump from your stats: keep them at 0 while training
				if hum.WalkSpeed > 0 then hum:SetAttribute("GymWalk", hum.WalkSpeed); hum.WalkSpeed = 0 end
				if hum.JumpHeight > 0 then hum:SetAttribute("GymJump", hum.JumpHeight); hum.JumpHeight = 0 end
				if hum.JumpPower > 0 then hum:SetAttribute("GymJumpP", hum.JumpPower); hum.JumpPower = 0 end
			end
			if os.clock() >= nextBubble then
				nextBubble = os.clock() + math.random(55, 80) / 10
				spawnBubble()
			end
			local left = boostEnd - os.clock()
			boostLabel.Visible = false -- (session 30c: no "x2 LICKS" text; the x2 sits by the Strength number)
			if (left > 0) ~= boosted then
				boosted = left > 0
				paintTop(lastTopSnap)
			end
		else
			nextBubble = os.clock() + 4
		end
	end
end)
