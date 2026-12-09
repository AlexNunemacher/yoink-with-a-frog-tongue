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
for i in Econ.Lollipops do
	local card = gymList:FindFirstChild("Carte_" .. i)
	local btn = card and card:FindFirstChild("AchatArgent")
	if btn then btn.Activated:Connect(function() ask(btn, "Lollipop", i) end) end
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
		local tip = if i == owned then "\nGo stand on the 💪 Strength Pad and lick!" else "\n" .. lolly.Blurb
		setText(card:FindFirstChild("Description"), "Every lick = +" .. short(lolly.Power) .. " 💪" .. tip)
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
		-- what Strength is for, right where you buy it
		force.Size = UDim2.fromOffset(640, 44)
		force.Position = UDim2.new(force.Position.X.Scale, force.Position.X.Offset, 0, 86) -- under the title, not on it
		label.Size = UDim2.new(1, -16, 1, -4)
		label.TextScaled = true
		label.TextWrapped = true
		label.RichText = true
		label.Text = '💪 Strength <font color="#FFD23F">' .. short(snap.Strength or 1) .. "</font>"
			.. '\n<font color="#D8E0EE">Strength = how hard your tongue PULLS. 🐸 More 💪 = you catch big critters faster! Lick a lollipop on the Strength Pad to grow strong.</font>'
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
local EMOJI = { Tadpole = "🐟", Frog = "🐸", Bullfrog = "🐸", ["King Frog"] = "👑", ["Cosmic Frog"] = "🌌" }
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
	if menu == "MenuEvolve" and (ClientData.Get().Tutorial or 0) == 6 then return end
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

---------------------------------------------------------------- session 29: lick animation + x2 bubbles
-- While you lick on the pad you hold a BIG lollipop in front of your face and your tongue licks it
-- (like the training dummy in the reference game). x2 bubbles float up on screen: tap one = 10s of double licks.
local lastLick = 0
local lolly: Model? = nil
local tongueWeld: Weld? = nil
local CANDY = { Color3.fromRGB(255, 90, 160), Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 200, 255) }
local function buildLolly(head: BasePart)
	local m = Instance.new("Model")
	m.Name = "GymLollipop"
	local function piece(name, shape, size, c0, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CFrame = head.CFrame * c0
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0 = head, p, c0
		w.Parent = p
		p.Parent = m
		return p, w
	end
	local front = -head.Size.Z / 2
	local face = CFrame.new(0, 0.3, front - 2.6) * CFrame.Angles(0, math.rad(90), 0) -- disk faces you
	-- swirl: three rings of candy
	for i, d in { 3.6, 2.5, 1.4 } do
		piece("Candy", Enum.PartType.Cylinder, Vector3.new(0.5 + i * 0.02, d, d), face * CFrame.new(i * 0.02, 0, 0), CANDY[i])
	end
	piece("Stick", Enum.PartType.Block, Vector3.new(0.3, 3.2, 0.3), CFrame.new(0, 0.3 - 3.2 / 2 - 1.2, front - 2.6), Color3.fromRGB(250, 245, 235))
	local _, w = piece("Tongue", Enum.PartType.Block, Vector3.new(0.7, 0.22, 1.2), CFrame.new(0, -0.25, front - 0.5), Color3.fromRGB(255, 110, 150))
	tongueWeld = w
	m.Parent = head.Parent
	return m
end
local function lickOnce()
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end
	if not lolly or not lolly.Parent then lolly = buildLolly(head) end
	local w = tongueWeld
	if not w then return end
	local front = -head.Size.Z / 2
	local out = CFrame.new(0, -0.1, front - 1.75)
	local back = CFrame.new(0, -0.25, front - 0.5)
	TweenService:Create(w, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { C0 = out }):Play()
	task.delay(0.16, function()
		if w.Parent then TweenService:Create(w, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { C0 = back }):Play() end
	end)
end
remotes:WaitForChild("TrainFx").OnClientEvent:Connect(function()
	lastLick = os.clock()
	lickOnce()
end)

-- bubbles
local bubbleGui = Instance.new("ScreenGui")
bubbleGui.Name = "GymBubbles"
bubbleGui.ResetOnSpawn = false
bubbleGui.DisplayOrder = 30
bubbleGui.Parent = pg
local boostLabel = Instance.new("TextLabel")
boostLabel.AnchorPoint = Vector2.new(0.5, 0)
boostLabel.Position = UDim2.new(0.5, 0, 0, 60)
boostLabel.Size = UDim2.fromOffset(300, 44)
boostLabel.BackgroundTransparency = 1
boostLabel.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
boostLabel.TextSize = 34
boostLabel.TextColor3 = Color3.fromRGB(255, 225, 70)
boostLabel.Visible = false
do local s = Instance.new("UIStroke"); s.Thickness = 3; s.Color = Color3.fromRGB(25, 15, 35); s.Parent = boostLabel end
boostLabel.Parent = bubbleGui
local boostEnd = 0
local function spawnBubble()
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromScale(math.random(25, 75) / 100, math.random(35, 70) / 100)
	b.Size = UDim2.fromOffset(96, 96)
	b.BackgroundColor3 = Color3.fromRGB(255, 120, 190)
	b.BackgroundTransparency = 0.1
	b.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	b.Text = "x2\n💪"
	b.TextSize = 30
	b.TextColor3 = WHITE
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = b
	local st = Instance.new("UIStroke"); st.Thickness = 4; st.Color = WHITE; st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = b
	local ts = Instance.new("UIStroke"); ts.Thickness = 3; ts.Color = Color3.fromRGB(120, 20, 80); ts.Parent = b
	local sc = Instance.new("UIScale"); sc.Scale = 0; sc.Parent = b
	b.Parent = bubbleGui
	TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(b, TweenInfo.new(4.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Position = b.Position - UDim2.fromScale(0, 0.18) }):Play()
	-- wobble so it feels alive
	task.spawn(function()
		while b.Parent do
			TweenService:Create(b, TweenInfo.new(0.5, Enum.EasingStyle.Sine), { Rotation = math.random(-12, 12) }):Play()
			task.wait(0.5)
		end
	end)
	local popped = false
	b.Activated:Connect(function()
		if popped then return end
		popped = true
		TweenService:Create(sc, TweenInfo.new(0.15), { Scale = 1.5 }):Play()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		task.delay(0.16, b.Destroy, b)
		Sfx.Play("Slurp", 2, 0.5)
		local ok, okServer, msg = pcall(function() return Train:InvokeServer("Bubble") end)
		if ok and okServer then
			boostEnd = os.clock() + 10
			showToast(msg or "x2 Strength!", GOOD)
		end
	end)
	task.delay(4.5, function() if b.Parent and not popped then b:Destroy() end end)
end
task.spawn(function()
	local nextBubble = os.clock() + 5
	while true do
		task.wait(0.25)
		local licking = os.clock() - lastLick < 1.6
		if not licking then
			if lolly then lolly:Destroy(); lolly = nil; tongueWeld = nil end
			nextBubble = os.clock() + 4
		elseif os.clock() >= nextBubble then
			nextBubble = os.clock() + math.random(60, 85) / 10
			spawnBubble()
		end
		local left = boostEnd - os.clock()
		boostLabel.Visible = left > 0
		if left > 0 then boostLabel.Text = ("⚡ x2 LICKS %ds ⚡"):format(math.ceil(left)) end
	end
end)
