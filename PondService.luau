--[[
	PondService (ServerScriptService.Services.PondService, ModuleScript)
	Phase 2: gives every player a free pond (Workspace.Map.PlayerPonds.Pond_1..8) and frees it on leave.
	Phase 5: the Living Pond economy.
	  - 2026-12-15 (owner: "Remove the belly and have there just be an inventory. Critters get sent to the inventory,
	    and then you can choose to put them in your pond"): every catch goes to your 📦 Inventory. You put critters in
	    your pond yourself (Critters menu: Place, ⭐ BEST, or the PLACE BEST button by your pond), and only in the start
	    area near YOUR pond (MovementConfig.NearPond); anywhere else: "You must be near your pond!". The walk-in
	    deposit is gone. Taking a critter OUT of the pond (To Inventory), selling and holding work anywhere.
	  - Nothing is ever sold by itself. Hold: one critter rides in your hand.
	  - Every second your pond pays Rate x evolution CoinMult coins.
	  - Offline: OFFLINE_SHARE of your income for up to OFFLINE_CAP_HOURS, paid when you come back.
	  - Bucky's signs (ProximityPrompts): "Slots" buys +2 slots, "Pond Size" raises the slot cap.
	  - Pond critters are block models in Pond_N.PondCritters; PondClient makes them swim.
	  - PondIncome billboard over the pond: avatar, name, coins/s.
	Numbers: ReplicatedStorage.EconomyConfig.Pond -> vault note "Balance and Progression".
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local YoinkCfg = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local CritterModels = require(game:GetService("ReplicatedStorage"):WaitForChild("CritterModels")) -- session 35b: shared with the client (3D menu icons)
local PondLooks = require(script.Parent:WaitForChild("PondLooks")) -- upgrades you can see: bigger, fancier pond
local Move = require(ReplicatedStorage:WaitForChild("MovementConfig")) -- 2026-12-15: NearPond (start area + your pond)

local PondService = {}
local ponds = workspace:WaitForChild("Map"):WaitForChild("PlayerPonds")
local P = Econ.Pond
local DataService, remotes

local SWIM_Y_OFFSET = 1.1 -- critter body centre above the pond floor

---------------------------------------------------------------- helpers
local function signLabel(part)
	return part and part:FindFirstChildWhichIsA("TextLabel", true)
end

local function setOwnerSign(pond, text, color)
	local label = signLabel(pond:FindFirstChild("OwnerSign"))
	if label then
		label.Text = text
		label.TextColor3 = color
		-- empty ponds show no sign at all (less clutter); owned ponds show the owner's name
		local bb = label:FindFirstAncestorWhichIsA("BillboardGui")
		if bb then bb.Enabled = text ~= "Empty Pond" end
	end
end

function PondService.GetPond(player)
	local i = player:GetAttribute("Pond")
	return i and ponds:FindFirstChild("Pond_" .. i)
end

local function center(pond)
	local anchor = pond:FindFirstChild("IncomeAnchor")
	return anchor and anchor.Position or pond:GetPivot().Position
end

local function floorY(pond)
	local y = -math.huge
	local water = pond:FindFirstChild("Water")
	for _, p in (water and water:GetChildren() or {}) do
		if p:IsA("BasePart") then y = math.max(y, p.Position.Y + p.Size.Y / 2) end
	end
	return if y == -math.huge then center(pond).Y - 20 else y
end

local function sizeIndex(data)
	for i, s in P.Sizes do
		if s.Name == data.Pond.Size then return i end
	end
	return 1
end

function PondService.IncomeOf(data)
	return Econ.Income(data) -- critters x evolution x island sets x passes
end

local function sizeMult(name)
	for _, s in require(ReplicatedStorage:WaitForChild("YoinkConfig")).Sizes do
		if s.Name == name then return s.Mult end
	end
	return 1
end

---------------------------------------------------------------- visuals (signs, billboard, swimming critters)
-- session 29: the upgrade signs look like the reference plot signs: a cream wooden board on a post with the
-- upgrade written ON the board ("🐾 14 > 16") and a green price pill under it (no floating text)
local BOARD_FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local function boardLabel(parent, name, pos, size, color)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Position = pos
	t.Size = size
	t.FontFace = BOARD_FONT
	t.TextScaled = true
	t.RichText = true
	t.TextColor3 = color
	local s = Instance.new("UIStroke"); s.Thickness = 3; s.Color = Color3.fromRGB(60, 35, 15); s.Parent = t
	t.Parent = parent
	return t
end
-- session 30: stud signs like the reference: a brown studded frame on two legs around an orange studded
-- panel; big "🐾 12 > 14" (white > yellow > green) and a green price pill with the coin picture
local STUD_TEX = "rbxassetid://140313822811205"
local COIN_IMG = "rbxassetid://81781760189273"
local FRAME_BROWN = Color3.fromRGB(135, 98, 68)
local PANEL_GOLD = Color3.fromRGB(214, 140, 38)
local function studs(part, faces, transp)
	for _, face in faces do
		local t = Instance.new("Texture")
		t.Name = "Studs"
		t.Texture = STUD_TEX
		t.Face = face
		t.StudsPerTileU, t.StudsPerTileV = 1, 1
		t.Transparency = transp or 0.55
		t.Parent = part
	end
end
local function styleSign(part)
	if not part or part:GetAttribute("Studded") then return end
	part:SetAttribute("Studded", true)
	local label = signLabel(part)
	local bb = label and label:FindFirstAncestorWhichIsA("BillboardGui")
	if bb then bb.Enabled = false end -- the text lives on the board now
	-- each sign has its own post under it: hide the posts (the frame has legs)
	for _, c in (part.Parent and part.Parent:GetChildren() or {}) do
		if c.Name == "SignPost" and c:IsA("BasePart") and (Vector2.new(c.Position.X, c.Position.Z) - Vector2.new(part.Position.X, part.Position.Z)).Magnitude < 1 then
			c.Transparency = 1; c.CanCollide = false
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { part, part.Parent }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(part.Position, Vector3.new(0, -40, 0), params)
	local groundY = if hit then hit.Position.Y else part.Position.Y - 5
	local W, H = 8, 4.6
	local rot = part.CFrame.Rotation
	local cf = CFrame.new(part.Position.X, groundY + 2.2 + H / 2, part.Position.Z) * rot
	part.Size = Vector3.new(W, H, 0.6)
	part.CFrame = cf
	part.Color = PANEL_GOLD
	part.Material = Enum.Material.SmoothPlastic
	-- v162e: the Blender wooden sign (posts, braces, plank roof, iron brackets) round a wooden board
	local tpl = game:GetService("ServerStorage"):FindFirstChild("SpawnKitTemplates")
	local frame = tpl and tpl:FindFirstChild("Sign")
	local cadre
	if frame then
		part.Color = Color3.fromRGB(184, 122, 70)
		part.Material = Enum.Material.Wood
		cadre = frame:Clone()
		cadre.Name = "Cadre"
		cadre:PivotTo(CFrame.new(part.Position.X, groundY, part.Position.Z) * rot)
		for _, p in cadre:GetDescendants() do
			if p:IsA("MeshPart") and (p.Name == "Sign_Wood" or p.Name == "Sign_WoodLight") then
				p.CanCollide = true -- the template is set to Hull collisions
			end
		end
		cadre.Parent = part
	else
		studs(part, { Enum.NormalId.Front, Enum.NormalId.Back })
		cadre = Instance.new("Model")
		cadre.Name = "Cadre"
	end
	local function bar(size, offset)
		local b = Instance.new("Part")
		b.Anchored = true
		b.CanCollide = true
		b.Size = size
		b.CFrame = cf * CFrame.new(offset)
		b.Color = FRAME_BROWN
		b.Material = Enum.Material.SmoothPlastic
		b.TopSurface, b.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		studs(b, { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Top }, 0.45)
		b.Parent = cadre
	end
	if not frame then
	local T, D = 0.8, 1.0
	bar(Vector3.new(W + 2 * T + 0.6, T, D), Vector3.new(0, H / 2 + T / 2, 0)) -- top (sticks out a bit, like the ref)
	bar(Vector3.new(W + 2 * T, T, D), Vector3.new(0, -H / 2 - T / 2, 0)) -- bottom
	local legH = 2.2 + H + T
	for _, sx in { -1, 1 } do
		-- side bars run down to the ground as legs
		bar(Vector3.new(T, legH, D), Vector3.new(sx * (W / 2 + T / 2), H / 2 + T - legH / 2, 0))
	end
	cadre.Parent = part
	end
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local name = "Planche_" .. face.Name
		if part:FindFirstChild(name) then part[name]:Destroy() end
		local sg = Instance.new("SurfaceGui")
		sg.Name = name
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 50
		sg.LightInfluence = 0.2
		sg.MaxDistance = 140
		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundTransparency = 1
		bg.Parent = sg
		boardLabel(bg, "Titre", UDim2.fromScale(0.1, 0.05), UDim2.fromScale(0.8, 0.17), Color3.fromRGB(255, 255, 255))
		boardLabel(bg, "Gros", UDim2.fromScale(0.04, 0.22), UDim2.fromScale(0.92, 0.38), Color3.fromRGB(255, 255, 255))
		local pill = Instance.new("Frame")
		pill.Name = "Prix"
		pill.AnchorPoint = Vector2.new(0.5, 0)
		pill.Position = UDim2.fromScale(0.5, 0.66)
		pill.Size = UDim2.fromScale(0.72, 0.26)
		pill.BackgroundColor3 = Color3.fromRGB(110, 215, 60)
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.3, 0); c.Parent = pill
		local st = Instance.new("UIStroke"); st.Thickness = 5; st.Color = Color3.fromRGB(35, 30, 30); st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = pill
		local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)); g.Rotation = 90; g.Parent = pill
		pill.Parent = bg
		local coin = Instance.new("ImageLabel")
		coin.Name = "Piece"
		coin.BackgroundTransparency = 1
		coin.Image = COIN_IMG
		coin.AnchorPoint = Vector2.new(0, 0.5)
		coin.Position = UDim2.fromScale(0.06, 0.5)
		coin.Size = UDim2.fromScale(0.2, 0.8)
		local ar = Instance.new("UIAspectRatioConstraint"); ar.Parent = coin
		coin.Parent = pill
		boardLabel(pill, "Texte", UDim2.fromScale(0.22, 0.1), UDim2.fromScale(0.72, 0.8), Color3.fromRGB(255, 255, 255))
		sg.Parent = part
	end
end
local function setBoard(part, title, big, price, priceColor)
	if not part then return end
	local isCoins = price:sub(1, 5) == "COIN:"
	if isCoins then price = price:sub(6) end
	for _, sg in part:GetChildren() do
		if sg:IsA("SurfaceGui") and sg.Name:match("^Planche_") then
			local bg = sg:FindFirstChildOfClass("Frame")
			bg.Titre.Text = title
			bg.Gros.Text = big
			bg.Prix.Texte.Text = price
			bg.Prix.Piece.Visible = isCoins
			bg.Prix.Texte.Position = UDim2.fromScale(if isCoins then 0.22 else 0.06, 0.1)
			bg.Prix.Texte.Size = UDim2.fromScale(if isCoins then 0.72 else 0.88, 0.8)
			bg.Prix.BackgroundColor3 = priceColor or Color3.fromRGB(110, 215, 60)
		end
	end
end
-- "12 > 14": white now, yellow arrow, green next (the reference's look)
local function upgradeText(icon, a, b)
	return icon .. ' ' .. a .. ' <font color="#FFD23F">&gt;</font> <font color="#8CFF5A">' .. b .. '</font>'
end

local function updateSigns(pond, data)
	local slotsSign, sizeSign = pond:FindFirstChild("Sign_Slots"), pond:FindFirstChild("Sign_PondSize")
	local GREY = Color3.fromRGB(140, 130, 120)
	if not data then
		setBoard(slotsSign, "PET SLOTS", "🐾 +2", "Claim a pond!", GREY)
		setBoard(sizeSign, "POND SIZE", "🌊 Bigger", "Claim a pond!", GREY)
		return
	end
	local slots = data.Pond.Slots
	local cap = P.Sizes[sizeIndex(data)].MaxSlots
	if slots >= P.MAX_SLOTS then
		setBoard(slotsSign, "PET SLOTS", "🐾 " .. slots, "MAX", GREY)
	elseif slots >= cap then
		setBoard(slotsSign, "PET SLOTS", upgradeText("🐾", slots, slots + P.SLOTS_PER_UPGRADE), "Bigger pond first", Color3.fromRGB(230, 150, 50))
	else
		setBoard(slotsSign, "PET SLOTS", upgradeText("🐾", slots, slots + P.SLOTS_PER_UPGRADE), "COIN:" .. Econ.Short(Econ.SlotUpgradeCost(slots)))
	end
	local nextSize = P.Sizes[sizeIndex(data) + 1]
	if nextSize then
		setBoard(sizeSign, "POND SIZE", '🌊 <font color="#8CFF5A">' .. string.upper(nextSize.Name) .. "</font>", "COIN:" .. Econ.Short(nextSize.Cost))
	else
		setBoard(sizeSign, "POND SIZE", "🌊 " .. data.Pond.Size, "MAX", GREY)
	end
end

local function updatePrompts(pond, data)
	-- (session 31: the signs use a ClickDetector now, so there is no prompt text to update; kept for old ponds)
	local sp = pond:FindFirstChild("Sign_Slots") and pond.Sign_Slots:FindFirstChildOfClass("ProximityPrompt")
	local zp = pond:FindFirstChild("Sign_PondSize") and pond.Sign_PondSize:FindFirstChildOfClass("ProximityPrompt")
	if not data then return end
	local slots = data.Pond.Slots
	if sp then
		sp.ObjectText = "Slots " .. slots .. " → " .. (slots + P.SLOTS_PER_UPGRADE)
		local cap = P.Sizes[sizeIndex(data)].MaxSlots
		sp.ActionText = if slots >= P.MAX_SLOTS then "Max slots"
			elseif slots >= cap then "Bigger pond needed"
			else "Buy (" .. Econ.Short(Econ.SlotUpgradeCost(slots)) .. " coins)"
	end
	local nextSize = P.Sizes[sizeIndex(data) + 1]
	if zp then
		zp.ObjectText = if nextSize then data.Pond.Size .. " → " .. nextSize.Name else data.Pond.Size
		zp.ActionText = if nextSize then "Buy (" .. Econ.Short(nextSize.Cost) .. " coins)" else "Max size"
	end
end

local function updateBillboard(pond, player, data)
	local anchor = pond:FindFirstChild("IncomeAnchor")
	if not anchor then return end
	local bb = anchor:FindFirstChild("PondIncome")
	if not player then
		if bb then bb:Destroy() end
		return
	end
	if not bb then
		local tpl = ReplicatedStorage:FindFirstChild("UITemplates") and ReplicatedStorage.UITemplates:FindFirstChild("PondIncome")
		if not tpl then return end
		bb = tpl:Clone()
		bb.Adornee = anchor
		bb.Parent = anchor
		local root = bb:FindFirstChild("Racine")
		local nom = root and root:FindFirstChild("Nom")
		if nom then nom.Text = player.DisplayName end
		local avatar = root and root:FindFirstChild("Avatar")
		if avatar then
			task.spawn(function()
				local ok, img = pcall(Players.GetUserThumbnailAsync, Players, player.UserId,
					Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
				if ok and avatar.Parent then avatar.Image = img end
			end)
		end
	end
	local rev = bb:FindFirstChild("Revenu", true)
	if rev and data then rev.Text = Econ.Short(PondService.IncomeOf(data)) .. "/s" end
end

-- rebuild the swimming critters to match the saved pond (cheap: at most 30 block models)
local function rebuildCritters(pond, data)
	local folder = pond:FindFirstChild("PondCritters")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "PondCritters"
		folder.Parent = pond
	end
	local want = {}
	for _, c in (data and data.Pond.Critters or {}) do want[c.Id] = c end
	for _, m in folder:GetChildren() do
		if not want[m:GetAttribute("Id")] then m:Destroy() else want[m:GetAttribute("Id")] = nil end
	end
	local c0 = center(pond)
	local y = floorY(pond) + SWIM_Y_OFFSET
	local rng = Random.new()
	for id, c in want do
		local sc = YoinkCfg.CritterScale(c.Size) * rng:NextNumber(0.94, 1.06)
		-- v161: sizes match the hatch. 2026-12-22 (owner: "don't let them be tooo big"): in the pond the biggest ones
		-- are squeezed to fit it (YoinkConfig.PondScale: a Titanic is 39-48 studs long, was ~215, a T-Rex ~400)
		local okE, extent = pcall(CritterModels.BaseExtent, c.Name)
		sc = YoinkCfg.PondScale(sc, if okE then extent else 4, pond:GetAttribute("LookScale"))
		-- big ones swim slow, tight circles near the middle
		local r = if sc >= 4 then rng:NextNumber(1.5, 3.5) else rng:NextNumber(4, 13)
		local a = rng:NextNumber(0, math.pi * 2)
		local cf = CFrame.new(c0.X + math.cos(a) * r, y, c0.Z + math.sin(a) * r)
		local m = CritterModels.Build(c.Name, cf, { scale = sc, mutation = c.Mutation })
		m:SetAttribute("Swim", if sc > 1 then 1 / math.sqrt(sc) else 1)
		-- 2026-12-22 (pond lag): pond critters never collide, touch or cast shadows (a mutation's add-ons included);
		-- a giant one must not catch the mouse / tongue aim meant for things behind it either
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
				p.CanTouch = false
				p.CastShadow = false
				if sc > 2 then p.CanQuery = false end
			end
		end
		m:SetAttribute("Id", id)
		-- name tag (CritterTags, client): name, size, rarity, mutation, coins/s
		m:SetAttribute("Kind", c.Name)
		m:SetAttribute("Size", c.Size)
		m:SetAttribute("Mutation", c.Mutation)
		m:SetAttribute("Rate", c.Rate)
		game:GetService("CollectionService"):AddTag(m, "CritterTag")
		m:SetAttribute("Radius", r)
		m:SetAttribute("Angle", a)
		m:SetAttribute("Dir", if rng:NextNumber() < 0.5 then -1 else 1)
		m:SetAttribute("BaseY", y + 0.95 * (sc - 1) * 0.8) -- v157: big ones (up to 4x) float, not sink
		m.Parent = folder
	end
end

local function refresh(player)
	local pond = PondService.GetPond(player)
	local data = DataService and DataService.Get(player)
	if not (pond and data) then return end
	PondLooks.Apply(pond, sizeIndex(data), data.Pond.Slots, false)
	updateSigns(pond, data)
	updatePrompts(pond, data)
	updateBillboard(pond, player, data)
	rebuildCritters(pond, data)
end
PondService.Refresh = refresh

---------------------------------------------------------------- held critter (in your hand)
local function findAny(d, id)
	for _, list in { d.Pond.Critters, d.Inventory or {} } do
		for i, c in list do if c.Id == id then return list, i, c end end
	end
end
local function updateHeld(player)
	local char = player.Character
	if not char then return end
	local old = char:FindFirstChild("HeldCritter")
	if old then old:Destroy() end
	local d = DataService and DataService.Get(player)
	if not (d and d.Held and d.Held ~= "") then return end
	local _, _, c = findAny(d, d.Held)
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm") or char:FindFirstChild("HumanoidRootPart")
	if not (c and hand) then return end
	-- v161: pond sizes go to 45x now; the one in your hand stays holdable (up to 2.5x a normal one)
	local ok, m = pcall(CritterModels.Build, c.Name, hand.CFrame, { scale = 0.45 * math.min(YoinkCfg.CritterScale(c.Size), 2.5), mutation = c.Mutation })
	if not (ok and m) then return end
	m.Name = "HeldCritter"
	local _, size = m:GetBoundingBox()
	m:PivotTo(hand.CFrame * CFrame.new(0, -hand.Size.Y / 2 - size.Y / 2 + 0.3, -0.4))
	local root = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			if p ~= root then
				if m:GetAttribute("Toad") then -- a Weld, so the client can move its legs and wings (ToadCritters.Animate)
					local w = Instance.new("Weld"); w.Part0 = root; w.Part1 = p; w.C0 = root.CFrame:ToObjectSpace(p.CFrame); w.Parent = p
				else
					local w = Instance.new("WeldConstraint"); w.Part0 = root; w.Part1 = p; w.Parent = p
				end
			end
		elseif p:IsA("Light") then p.Enabled = false end
	end
	local w = Instance.new("WeldConstraint"); w.Part0 = hand; w.Part1 = root; w.Parent = root
	m.Parent = char
end
PondService.UpdateHeld = updateHeld

---------------------------------------------------------------- placing critters (near your pond only)
local function notice(player, text)
	if remotes and remotes:FindFirstChild("Notice") then remotes.Notice:FireClient(player, text) end
end
-- 2026-12-17: players with no pond yet (all 8 taken), first come first served (assign / free below)
local waiting = {}
local NO_POND_TEXT = "All 8 ponds are taken! You'll get the next free one. Keep catching!"
local function questPond(player)
	local ev = game:GetService("ServerStorage"):FindFirstChild("QuestProgress")
	if ev then ev:Fire(player, "Pond") end
end

-- 2026-12-15 (owner: "you have to be in the first area and around your pond to put critters into your pond and equip
-- the best loadout ... display a little notification that says you must be near your pond"). Replaces the walk-in
-- deposit (walk into your pond with a full belly).
PondService.FAR_TEXT = "You must be near your pond!"
local yoinkService -- 2026-12-17: YoinkService's move check (a client-teleported position isn't "near"); required lazily
function PondService.NearOwnPond(player): boolean
	yoinkService = yoinkService or require(script.Parent:WaitForChild("YoinkService"))
	if yoinkService.MovePlausible and not yoinkService.MovePlausible(player) then return false end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and Move.NearPond(root.Position, PondService.GetPond(player))
end
local function refuseFar(player)
	notice(player, PondService.FAR_TEXT) -- the small top banner (PopupsClient -> Notify)
	return false, PondService.FAR_TEXT
end
-- tutorial step 4 "Place in your Pond!" (call inside DataService.Update)
local function placedStep(d)
	if d.Tutorial == 3 then
		d.Tutorial = 4
		d.TutorialProgress = 0
	end
end

---------------------------------------------------------------- upgrades (Bucky's signs)
local function owns(player, pond)
	return pond and pond:GetAttribute("Owner") == tostring(player.UserId)
end

local function buySlots(player, pond)
	if not owns(player, pond) then return notice(player, "That's not your pond!") end
	local data = DataService.Get(player)
	if not data then return end
	local slots = data.Pond.Slots
	if slots >= P.MAX_SLOTS then return notice(player, "Your pond has the most slots!") end
	local nextSize = P.Sizes[sizeIndex(data) + 1]
	if slots >= P.Sizes[sizeIndex(data)].MaxSlots then
		return notice(player, "Make your pond bigger first! (" .. (nextSize and nextSize.Name or "") .. " at the Pond Size sign)")
	end
	local cost = Econ.SlotUpgradeCost(slots)
	if data.Coins < cost then return notice(player, ("Need %s coins (you have %s)"):format(Econ.Short(cost), Econ.Short(data.Coins))) end
	DataService.Update(player, function(d)
		d.Coins -= cost
		d.Pond.Slots = math.min(d.Pond.Slots + P.SLOTS_PER_UPGRADE, P.MAX_SLOTS)
	end, "PondSlots")
	notice(player, ("Pond slots: %d!"):format(data.Pond.Slots))
	if remotes:FindFirstChild("PondFx") then remotes.PondFx:FireClient(player, 0, 0, "Upgrade") end
	PondLooks.Apply(pond, sizeIndex(data), data.Pond.Slots, true) -- a new lily flower pops up
	refresh(player)
end

local function buySize(player, pond)
	if not owns(player, pond) then return notice(player, "That's not your pond!") end
	local data = DataService.Get(player)
	if not data then return end
	local nextSize = P.Sizes[sizeIndex(data) + 1]
	if not nextSize then return notice(player, "Your pond is as big as it gets!") end
	if data.Coins < nextSize.Cost then
		return notice(player, ("Need %s coins (you have %s)"):format(Econ.Short(nextSize.Cost), Econ.Short(data.Coins)))
	end
	DataService.Update(player, function(d)
		d.Coins -= nextSize.Cost
		d.Pond.Size = nextSize.Name
	end, { "PondSize", nextSize.Name })
	notice(player, ("Your pond is now a %s! Up to %d slots."):format(nextSize.Name, nextSize.MaxSlots))
	if remotes:FindFirstChild("PondFx") then remotes.PondFx:FireClient(player, 0, 0, "Upgrade") end
	PondLooks.Apply(pond, sizeIndex(data), data.Pond.Slots, true) -- it grows, the rim gets fancier, splash!
	refresh(player)
end

-- Phase 10: a sign asks "Are you sure?" first (Remotes.PondAsk -> the client's ConfirmBox -> Remotes.PondBuy).
-- If you can't buy it (no coins, maxed) the buy function just says why.
local function askBuy(player, pond, kind)
	if not owns(player, pond) then return notice(player, "That's not your pond!") end
	local d = DataService.Get(player)
	if not d then return end
	local cost, what
	if kind == "Slots" then
		local slots = d.Pond.Slots
		if slots >= P.MAX_SLOTS or slots >= P.Sizes[sizeIndex(d)].MaxSlots then return buySlots(player, pond) end
		cost = Econ.SlotUpgradeCost(slots)
		what = ("+%d pond slots (%d → %d)"):format(P.SLOTS_PER_UPGRADE, slots, math.min(slots + P.SLOTS_PER_UPGRADE, P.MAX_SLOTS))
	else
		local nextSize = P.Sizes[sizeIndex(d) + 1]
		if not nextSize then return buySize(player, pond) end
		cost = nextSize.Cost
		what = ("Make your pond a %s (up to %d slots)"):format(nextSize.Name, nextSize.MaxSlots)
	end
	if d.Coins < cost then
		if kind == "Slots" then return buySlots(player, pond) else return buySize(player, pond) end
	end
	remotes.PondAsk:FireClient(player, kind, what, cost)
end

local function addPrompt(sign, action, onBuy)
	if not sign then return end
	local old = sign:FindFirstChild("BuyPrompt")
	if old then old:Destroy() end
	-- session 31: no "F" prompt. Click / tap the sign itself to upgrade (a ClickDetector on the sign model
	-- covers every part of it: frame, panel, legs).
	local cd = Instance.new("ClickDetector")
	cd.Name = "BuyPrompt"
	cd.MaxActivationDistance = 45
	cd.CursorIcon = ""
	cd.Parent = sign
	cd.MouseClick:Connect(function(player) askBuy(player, sign.Parent, if onBuy == buySlots then "Slots" else "Size") end)
end

---------------------------------------------------------------- Critters menu actions (Remotes.CritterAction)
-- action: "ToPond" | "Sell" | "Favorite" | "SellAll", id: the critter's Id -> (ok, message)
local lastAction = {}
local findCritter = findAny
local function sellValue(c)
	return math.max(5, math.floor((c.Rate or 0) * P.SELL_SECONDS))
end

local function onCritterAction(player, action, id)
	local t = os.clock()
	if t - (lastAction[player] or 0) < 0.2 then return false, "" end
	lastAction[player] = t
	local data = DataService.Get(player)
	local pond = PondService.GetPond(player)
	if not data or type(action) ~= "string" then return false, "" end
	-- 2026-12-17 (Breaker #9): with no pond (all 8 taken) you can still sell, favorite and hold; placing waits
	if not pond then
		if action == "ToPond" or action == "EquipBest" then
			notice(player, NO_POND_TEXT)
			return false, NO_POND_TEXT
		end
	end

	if action == "ToPond" then
		-- 2026-12-15: Place (Inventory -> pond): only in the start area near YOUR pond, if a pond slot is free
		if type(id) ~= "string" then return false, "" end
		local inv = data.Inventory or {}
		for i, c in inv do
			if c.Id == id then
				if not PondService.NearOwnPond(player) then return refuseFar(player) end
				if #data.Pond.Critters >= Econ.PondSlots(data) then
					return false, "Pond is full! Press ⭐ BEST or move one out"
				end
				DataService.Update(player, function(d)
					table.remove(d.Inventory, i)
					table.insert(d.Pond.Critters, c)
					placedStep(d)
				end)
				if remotes:FindFirstChild("PondFx") then remotes.PondFx:FireClient(player, 1, 0) end
				questPond(player) -- 2026-12-17: day-1 quest "critters in your pond" ticks at once (ShopService)
				refresh(player)
				return true, c.Name .. " jumped into your pond! 💦"
			end
		end
		return false, "That critter is gone"
	end
	if action == "EquipBest" then
		-- fill the pond with your best earners from pond + inventory; the pond ones that lose their spot go to the
		-- Inventory. 2026-12-15: only near your pond (the belly is gone)
		if not PondService.NearOwnPond(player) then return refuseFar(player) end
		local slots = Econ.PondSlots(data)
		local pool = {}
		for _, c in data.Pond.Critters do table.insert(pool, { c = c, from = "Pond" }) end
		for _, c in data.Inventory or {} do table.insert(pool, { c = c, from = "Inventory" }) end
		table.sort(pool, function(a, b) return (a.c.Rate or 0) > (b.c.Rate or 0) end)
		local best = {}
		for i = 1, math.min(slots, #pool) do best[pool[i].c] = true end
		local changed = 0
		for _, e in pool do if best[e.c] and e.from ~= "Pond" then changed += 1 end end
		if changed == 0 then
			return false, if #(data.Inventory or {}) == 0 then "Your 📦 Inventory is empty! Go catch critters" else "Your pond already has your best critters! ⭐"
		end
		local before = Econ.Income(data)
		DataService.Update(player, function(d)
			local pond, inv = {}, {}
			for _, e in pool do
				if best[e.c] then table.insert(pond, e.c) else table.insert(inv, e.c) end
			end
			d.Pond.Critters = pond
			d.Inventory = inv
			placedStep(d)
		end)
		if remotes:FindFirstChild("PondFx") then remotes.PondFx:FireClient(player, changed, 0) end
		questPond(player) -- 2026-12-17: day-1 quest "critters in your pond" ticks at once (ShopService)
		refresh(player)
		local gain = Econ.Income(DataService.Get(player)) - before
		return true, ("⭐ Equipped your best! %d swapped in%s"):format(changed, if gain > 0 then (", +" .. Econ.Short(gain) .. " coins/s") else "")
	end
	if action == "ToInventory" then
		if type(id) ~= "string" then return false, "" end
		local list, i, c = findAny(data, id)
		if not c then return false, "That critter is gone" end
		if list == data.Inventory then return false, "It's already in your Inventory" end
		if #(data.Inventory or {}) >= Econ.INVENTORY_SLOTS then return false, "📦 Inventory is full! Sell some first." end
		DataService.Update(player, function(d)
			d.Inventory = d.Inventory or {}
			table.remove(list, i)
			table.insert(d.Inventory, c)
		end)
		if list == data.Pond.Critters then refresh(player) end
		return true, c.Name .. " moved to your 📦 Inventory"
	elseif action == "Hold" then
		if type(id) ~= "string" then return false, "" end
		local _, _, c = findAny(data, id)
		if not c then return false, "That critter is gone" end
		local putAway = data.Held == id
		DataService.Update(player, function(d) d.Held = if putAway then "" else id end)
		updateHeld(player)
		return true, if putAway then "Put away " .. c.Name else "✋ You're holding your " .. c.Name .. "!"
	end

	if action == "SellAll" then
		-- 2026-12-15: sells your 📦 Inventory (was: your belly); ♥ favorites are kept, the pond is never touched
		local n, coins, wasHeld = 0, 0, false
		DataService.Update(player, function(d)
			local inv = d.Inventory or {}
			for i = #inv, 1, -1 do
				local c = inv[i]
				if not c.Favorite then
					coins += sellValue(c)
					n += 1
					if d.Held == c.Id then d.Held = ""; wasHeld = true end
					table.remove(inv, i)
				end
			end
			d.Coins += coins
		end, "Sell")
		if wasHeld then updateHeld(player) end
		if n == 0 then return false, "Nothing to sell (favorites are kept)" end
		return true, ("Sold %d for %s coins"):format(n, Econ.Short(coins))
	end

	if type(id) ~= "string" then return false, "" end
	local list, i, c = findCritter(data, id)
	if not c then return false, "That critter is gone" end
	if action == "Favorite" then
		DataService.Update(player, function() c.Favorite = if c.Favorite then nil else true end)
		return true, if c.Favorite then "Favorited: it won't be sold or swapped out" else "Unfavorited"
	elseif action == "Sell" then
		if c.Favorite then return false, "Unfavorite it first (♥)" end
		local value = sellValue(c)
		local wasHeld = data.Held == c.Id
		DataService.Update(player, function(d)
			table.remove(list, i)
			d.Coins += value
			if wasHeld then d.Held = "" end
		end, "Sell")
		if wasHeld then updateHeld(player) end
		if list == data.Pond.Critters then refresh(player) end
		return true, ("Sold %s for %s coins"):format(c.Name, Econ.Short(value))
	end
	return false, ""
end

---------------------------------------------------------------- join / leave
local function onReady(player, pond)
	-- wait for the save to load
	local data
	repeat
		data = DataService.Get(player)
		if not data then task.wait(0.2) end
	until data or not player.Parent
	if not data then return end
	-- offline earnings
	local now = os.time()
	local away = if (data.LastSeen or 0) > 0 then now - data.LastSeen else 0
	local share = P.OFFLINE_SHARE
	local earned = math.floor(PondService.IncomeOf(data) * share * math.min(away, P.OFFLINE_CAP_HOURS * 3600))
	DataService.Update(player, function(d)
		d.LastSeen = now
		if earned > 0 then d.Coins += earned end
		-- old saves (before Phase 5) used the size name "Lily"
		if P.Sizes[sizeIndex(d)].Name ~= d.Pond.Size then d.Pond.Size = P.Sizes[1].Name end
	end, "Offline")
	if earned > 0 then
		-- PopupsClient shows the Welcome Back window (purple header, amount, time away, CLAIM)
		player:SetAttribute("OfflineAway", away)
		player:SetAttribute("OfflineEarned", earned)
	end
	if PondService.GetPond(player) == pond then refresh(player) end
end

-- v163g (new-player test: Pond 1 was a 350-stud round trip spawn -> pond -> Lollipop Gym, 11 s of walking with
-- nothing to do): free ponds are handed out nearest the spawn and the gym first
local POND_ORDER = { 4, 5, 3, 6, 2, 7, 1, 8 }
local function assign(player)
	for _, i in POND_ORDER do
		local pond = ponds:FindFirstChild("Pond_" .. i)
		local owner = pond and pond:GetAttribute("Owner")
		if pond and (owner == nil or owner == "") then
			pond:SetAttribute("Owner", tostring(player.UserId))
			player:SetAttribute("Pond", i)
			setOwnerSign(pond, player.DisplayName .. "'s Pond", Color3.fromRGB(255, 222, 60))
			if DataService then task.spawn(onReady, player, pond) end
			return pond
		end
	end
	-- 2026-12-17 (Breaker #9): all 8 ponds taken (the server should be capped at 8: Max Players, owner's to-do). You wait
	-- in line and get the next pond that frees up; until then you can still catch, sell and train, and the tutorial's
	-- "place it in your pond" step is skipped for you (PondService loop) so the tutorial can finish.
	warn("[PondService] no free pond for " .. player.Name .. " (server should be capped at 8 players)")
	if not table.find(waiting, player) then table.insert(waiting, player) end
	task.delay(6, function()
		if player.Parent and not PondService.GetPond(player) then notice(player, NO_POND_TEXT) end
	end)
	return nil
end

local function free(player)
	local i = table.find(waiting, player)
	if i then table.remove(waiting, i) end
	local pond = PondService.GetPond(player)
	if pond and pond:GetAttribute("Owner") == tostring(player.UserId) then
		pond:SetAttribute("Owner", "")
		setOwnerSign(pond, "Empty Pond", Color3.new(1, 1, 1))
		PondLooks.Apply(pond, 1, Econ.Pond.START_SLOTS, false) -- back to a plain pond (trees come back)
		updateSigns(pond, nil)
		updateBillboard(pond, nil)
		rebuildCritters(pond, nil)
		-- the first player waiting in line gets it
		while #waiting > 0 do
			local nextPlr = table.remove(waiting, 1)
			if nextPlr.Parent and not PondService.GetPond(nextPlr) then
				if assign(nextPlr) then notice(nextPlr, "🏡 A pond is free! It's yours now. Place your critters in it!") end
				break
			end
		end
	end
end

---------------------------------------------------------------- start
-- services = { DataService = ... }, remoteFolder = ReplicatedStorage.Remotes
function PondService.Start(services, remoteFolder)
	DataService = services and services.DataService
	remotes = remoteFolder
	for _, pond in ponds:GetChildren() do
		if pond:IsA("Model") then
			pond:SetAttribute("Owner", "")
			setOwnerSign(pond, "Empty Pond", Color3.new(1, 1, 1))
			styleSign(pond:FindFirstChild("Sign_Slots"))
			styleSign(pond:FindFirstChild("Sign_PondSize"))
			updateSigns(pond, nil)
			addPrompt(pond:FindFirstChild("Sign_Slots"), "Buy slots", buySlots)
			addPrompt(pond:FindFirstChild("Sign_PondSize"), "Bigger pond", buySize)
		end
	end
	local function watchChar(plr)
		plr.CharacterAdded:Connect(function(char)
			char:WaitForChild("HumanoidRootPart", 10)
			task.wait(0.5)
			updateHeld(plr)
		end)
		if plr.Character then task.spawn(updateHeld, plr) end
	end
	Players.PlayerAdded:Connect(watchChar)
	for _, plr in Players:GetPlayers() do watchChar(plr) end
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(function(plr)
		free(plr)
		lastAction[plr] = nil
	end)
	if remotes and remotes:FindFirstChild("CritterAction") then
		remotes.CritterAction.OnServerInvoke = onCritterAction
	end
	if remotes and remotes:FindFirstChild("PondBuy") then
		local lastBuy = {}
		remotes.PondBuy.OnServerEvent:Connect(function(player, kind)
			local t = os.clock()
			if t - (lastBuy[player] or 0) < 0.4 then return end
			lastBuy[player] = t
			local pond = PondService.GetPond(player)
			if kind == "Slots" then buySlots(player, pond) elseif kind == "Size" then buySize(player, pond) end
		end)
	end
	for _, plr in Players:GetPlayers() do assign(plr) end
	if not DataService then return end

	-- income every second (2026-12-15: the walk-in deposit that also ran here is gone with the belly)
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(0.5)
			tick += 1
			local now = os.time()
			for _, plr in Players:GetPlayers() do
				local data = DataService.Get(plr)
				local pond = PondService.GetPond(plr)
				if data and pond then
					if tick % 2 == 0 then
						local income = PondService.IncomeOf(data)
						if plr:GetAttribute("FriendBoost") then income *= 1.5 end -- a Roblox friend is here (YoinkService, session 36)
						DataService.Update(plr, function(d)
							d.Coins += income
							d.LastSeen = now
						end, "PondIncome")
						if income > 0 then updateBillboard(pond, plr, data) end
						updateSigns(pond, data)
					end
				elseif data and tick % 2 == 0 and data.Tutorial == 3 and table.find(waiting, plr) then
					-- 2026-12-17: no pond for you yet: the "place it in your pond" tutorial step can't be done, skip it
					DataService.Update(plr, placedStep)
					notice(plr, NO_POND_TEXT)
				end
			end
		end
	end)
end

return PondService
