--[[
	QuestsClient (StarterPlayer.StarterPlayerScripts, LocalScript), session 33
	Daily Quests (MenuQuests): opens from Grandpa Toad's ring in the hub (Map.Hub.ToadRing, Menu = "MenuQuests")
	and the HUD's Quests button. 3 quests a day (new ones at 00:00 UTC), picked by the server for your best zone:
	  Species  "Catch 4x Chick in Farm"      Rarity  "Catch 3 Rare or better critters"
	  Size     "Catch 2 Big or bigger critters"   Bugs  "Yoink 100 bugs"
	REWARDS: each quest pays its own reward when done (ShopConfig.QuestTaskRewards, shown on its row, session 35); reward N
	also unlocks when N quests are done (ShopConfig.QuestRewards) -> Remotes.ClaimQuest("Quest", N).
	Progress lives in data.Quests (ShopService counts catches from YoinkService via ServerStorage.QuestProgress).
	MenuQuests is a copy of MenuDaily made in Studio (orange header); this script builds its rows.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))

local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = pg:WaitForChild("MenuQuests", 30)
if not gui then return end
local fen = gui:WaitForChild("Fenetre")
local corps = fen:WaitForChild("Corps")
local rewardsBox = corps:WaitForChild("Jours")
local ClaimQuest = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimQuest", 30)

local W, PAD = 771, 12
local ROW_H = 72
-- v162b (owner: "extend the menu so the black bar is in whitespace"): the timer pill sat on the header seam; it now
-- sits inside the body, everything below moves down TOP and the window grows by the same amount
local GROW = 30
local TOP = 24 + GROW
if not fen:GetAttribute("Grown") then
	fen:SetAttribute("Grown", true)
	fen.Size += UDim2.fromOffset(0, GROW)
	corps.Size += UDim2.fromOffset(0, GROW)
	local lis = fen:FindFirstChild("LisereCorps")
	if lis then lis.Size += UDim2.fromOffset(0, GROW) end
	local pill = fen:FindFirstChild("Minuteur")
	if pill then pill.Position = UDim2.new(0.5, 0, 0, 78 + 10 + pill.Size.Y.Offset / 2) end
end
local busy = false

local function hex(c: Color3) return string.format("#%02X%02X%02X", c.R * 255, c.G * 255, c.B * 255) end
local function colored(word, color) return "<font color=\"" .. hex(color) .. "\">" .. word .. "</font>" end

---------------------------------------------------------------- build
local rows = {}
for i = 1, 3 do
	local r = corps:FindFirstChild("Quete_" .. i) or UI.StudPanel(corps, {
		Name = "Quete_" .. i, Gradient = "blue", Size = UDim2.fromOffset(W, ROW_H),
		Position = UDim2.fromOffset(PAD, TOP + (i - 1) * (ROW_H + 8)), ZIndex = 3 })
	r.Position = UDim2.fromOffset(PAD, TOP + (i - 1) * (ROW_H + 8))
	local icon = r:FindFirstChild("Emoji") or UI.Text(r, "", { Name = "Emoji", Size = UDim2.fromOffset(54, 54),
		Position = UDim2.new(0, 38, 0.5, 0), Max = 48, ZIndex = 6, Thickness = 0 })
	local title = r:FindFirstChild("Titre") or UI.Text(r, "", { Name = "Titre", AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(78, 6), Size = UDim2.fromOffset(460, 28), AlignX = Enum.TextXAlignment.Left, Max = 22,
		Rich = true, ZIndex = 7 })
	local bar = r:FindFirstChild("Barre") or UI.ProgressBar(r, { Name = "Barre", AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(78, 38), Size = UDim2.fromOffset(460, 24), Progress = 0, Text = "0 / 0", Max = 16, ZIndex = 6 })
	local status = r:FindFirstChild("Statut") or UI.Text(r, "", { Name = "Statut", AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(200, 40), Max = 30, ZIndex = 7 })
	-- session 35: what this quest pays (top right) above the % / DONE (bottom right)
	status.AnchorPoint = Vector2.new(1, 0)
	status.Position = UDim2.new(1, -14, 0, 38)
	status.Size = UDim2.fromOffset(205, 26)
	local prize = r:FindFirstChild("Prix") or UI.Text(r, "", { Name = "Prix", AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 6), Size = UDim2.fromOffset(205, 28), Max = 20, Rich = true, ZIndex = 7 })
	rows[i] = { Frame = r, Icon = icon, Title = title, Bar = bar, Status = status, Prize = prize }
end

-- rewards header: "REWARDS" + overall bar "2/3 done"
local rTop = TOP + 3 * (ROW_H + 8) + 2
local rHead = corps:FindFirstChild("RewardsHeader") or Instance.new("Frame")
rHead.Name = "RewardsHeader"
rHead.BackgroundTransparency = 1
rHead.Position = UDim2.fromOffset(PAD, rTop)
rHead.Size = UDim2.fromOffset(W, 28)
rHead.Parent = corps
if not rHead:FindFirstChild("Titre") then
	UI.Text(rHead, "REWARDS", { Name = "Titre", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.fromOffset(150, 26), AlignX = Enum.TextXAlignment.Left, Max = 24 })
end
local totalBar = rHead:FindFirstChild("Barre") or UI.ProgressBar(rHead, { Name = "Barre", AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 160, 0.5, 0), Size = UDim2.fromOffset(470, 22), Progress = 0, Text = "", Max = 14,
	Fill = UI.PanelThemes.gold })
local totalText = rHead:FindFirstChild("Fait") or UI.Text(rHead, "0/3 done", { Name = "Fait", AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(130, 24), AlignX = Enum.TextXAlignment.Right, Max = 22 })

-- reward cards: the first 3 lily-pad cards of the copied Daily menu
local scale = rewardsBox:FindFirstChildOfClass("UIScale")
if scale then scale.Scale = 1 end
local cardH = 132
rewardsBox.Position = UDim2.fromOffset(PAD, rTop + 34)
rewardsBox.Size = UDim2.fromOffset(W, cardH)
local cw = math.floor((W - 2 * 10) / 3)
local cards = {}
for _, c in rewardsBox:GetChildren() do
	local n = tonumber(c.Name:match("^Jour_(%d+)$"))
	if n and n > 3 then c:Destroy() end
end
for i, reward in Shop.QuestRewards do
	local card = rewardsBox:FindFirstChild("Jour_" .. i)
	if not card then continue end
	card.AnchorPoint = Vector2.zero
	card.Position = UDim2.fromOffset((i - 1) * (cw + 10), 0)
	card.Size = UDim2.fromOffset(cw, cardH)
	local g = card:FindFirstChild("Degrade")
	if g and g:IsA("UIGradient") then g.Color = UI.PanelThemes[if i == 3 then "violet" elseif i == 2 then "amber" else "green"]; g.Rotation = 90 end
	local function set(name, anchor, pos, size)
		local c = card:FindFirstChild(name)
		if c and c:IsA("GuiObject") then c.AnchorPoint = anchor; c.Position = pos; if size then c.Size = size end end
	end
	set("Jour", Vector2.new(0, 0), UDim2.fromOffset(8, 6), UDim2.fromOffset(34, 26))
	set("Soleil", Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0, 50), UDim2.fromOffset(90, 90))
	set("Icone", Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0, 46), UDim2.fromOffset(52, 52))
	set("Nom", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -42), UDim2.new(1, -12, 0, 22))
	set("Bouton", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -6), UDim2.fromOffset(cw - 30, 32))
	card.Jour.Text = tostring(i)
	card.Nom.Text = reward.Title
	local icon = card:FindFirstChild("Icone")
	if icon and icon:IsA("ImageLabel") then
		icon.ImageTransparency = 1
		local e = icon:FindFirstChild("Emoji") or Instance.new("TextLabel")
		e.Name = "Emoji"; e.BackgroundTransparency = 1; e.Size = UDim2.fromScale(1, 1); e.TextScaled = true
		e.Text = reward.Emoji
		e.Parent = icon
	end
	cards[i] = card
	local function claim()
		if busy or not ClaimQuest then return end
		busy = true
		pcall(function() ClaimQuest:InvokeServer("Quest", i) end)
		busy = false
	end
	card.Bouton.Activated:Connect(claim)
	Responsive.MinTap(card.Bouton, claim) -- 2026-12-16: the 32 px CLAIM is ~19 px on a phone; 44 px tap zone on touch
end
corps.Size = UDim2.fromOffset(corps.Size.X.Offset, rTop + 34 + cardH + 12)
local lisere = fen:FindFirstChild("LisereCorps")
if lisere then lisere.Size = UDim2.fromOffset(lisere.Size.X.Offset, corps.Size.Y.Offset + 19) end
-- 2026-12-22 (owner: "check all ui on mobile"): the body is ~50 px taller than the window that is fitted to the screen, so
-- on phones the reward buttons hung under the bottom edge. The window counts its whole height there.
if Responsive.IsPhone() then fen.Size = UDim2.fromOffset(fen.Size.X.Offset, corps.Position.Y.Offset + corps.Size.Y.Offset + 3) end

---------------------------------------------------------------- fill
local function questText(q)
	local goal = q.Goal
	if q.Kind == "Species" then
		local zone = Econ.Zones[q.Zone or 1]
		return "Catch " .. goal .. "x " .. q.Arg .. " in " .. colored(zone and zone.Name or "?", Color3.fromRGB(255, 160, 40)),
			(Config.Critters[q.Arg] and Config.Critters[q.Arg].Emoji) or "🐾"
	elseif q.Kind == "Rarity" then
		return "Catch " .. goal .. " " .. colored(q.Arg, Config.RARITY_COLORS[q.Arg] or Color3.new(1, 1, 1)) .. " or better critters", "🍀"
	elseif q.Kind == "Size" then
		return "Catch " .. goal .. " " .. colored(q.Arg, Color3.fromRGB(190, 90, 255)) .. " or bigger critters", "📏"
	elseif q.Kind == "Bugs" then
		return "Yoink " .. goal .. " bugs", "🐛"
	-- 2026-12-17: the first day's easy quests (ShopConfig.FirstDayQuests)
	elseif q.Kind == "Critters" then
		return "Catch " .. goal .. " critters", "🐾"
	elseif q.Kind == "Pond" then
		return "Put " .. goal .. " critters in your " .. colored("pond", Color3.fromRGB(90, 200, 255)), "🏠"
	elseif q.Kind == "Licks" then
		return "Lick " .. goal .. " times at the " .. colored("Gym", Color3.fromRGB(255, 120, 170)), "👅"
	end
	return "?", "❔"
end

local function paint(btn, label, theme)
	UI.SetButtonText(btn, label)
	pcall(UI.Recolor, btn, theme)
	local face = btn:FindFirstChild("Face")
	if face and face:IsA("CanvasGroup") then face.GroupTransparency = if theme == "green" then 0 else 0.35 end
end

local function timer(pill)
	local t = pill and pill:FindFirstChild("Texte")
	if not t then return end
	local left = 86400 - ClientData.ServerNow() % 86400
	-- session 35: the dark pill is wide enough for the whole line
	if not pill:GetAttribute("Wide") then
		pill:SetAttribute("Wide", true)
		pill.AutomaticSize = Enum.AutomaticSize.None
		pill.Size = UDim2.new(0, 400, pill.Size.Y.Scale, pill.Size.Y.Offset)
		t.AutomaticSize = Enum.AutomaticSize.None
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.Size = UDim2.new(1, -24, 1, -4)
	end
	t.RichText = true
	t.Text = string.format("New quests & rewards in <font color=\"#FFD24A\">%dh %02dm</font>", left // 3600, left % 3600 // 60)
end

local function refresh(snap)
	timer(fen:FindFirstChild("Minuteur"))
	local qs = snap and snap.Quests
	if not (qs and qs.List) then return end
	local fresh = qs.Day == math.floor(ClientData.ServerNow() / 86400)
	local done = 0
	for i, row in rows do
		local q = qs.List[i]
		row.Frame.Visible = q ~= nil
		if not q then continue end
		local have = if fresh then q.Have else 0
		local complete = have >= q.Goal
		if complete then done += 1 end
		local text, emoji = questText(q)
		row.Title.Text = text
		row.Icon.Text = emoji
		row.Bar.Remplissage.Size = UDim2.new(math.clamp(have / q.Goal, 0, 1), 0, 1, 0)
		row.Bar.Valeur.Text = have .. " / " .. q.Goal
		local prize = if Shop.QuestTaskReward then Shop.QuestTaskReward(q) else Shop.QuestTaskRewards[q.Kind]
		-- 2026-12-17: no emoji in the middle of the line (EmojiIcons made it a 2nd word: "Reward: Coins Coins")
		row.Prize.Text = if prize then "Reward: <font color=\"#FFD24A\">" .. prize.Title .. "</font>" else ""
		row.Status.Text = if complete then (if q.Paid then "DONE ✓ PAID" else "COMPLETE!") else math.floor(have / q.Goal * 100) .. "%"
		local g = row.Frame:FindFirstChild("Degrade")
		if g then g.Color = UI.PanelThemes[if complete then "green" else "blue"] end
	end
	totalBar.Remplissage.Size = UDim2.new(done / 3, 0, 1, 0)
	totalText.Text = done .. "/3 done"
	local claimed = (fresh and qs.Claimed) or {}
	for i, card in cards do
		if claimed[tostring(i)] then paint(card.Bouton, "CLAIMED", "gray")
		elseif done >= i then paint(card.Bouton, "CLAIM!", "green")
		else paint(card.Bouton, "DO " .. i .. " QUEST" .. (if i > 1 then "S" else ""), "gray") end
	end
end

RunService.Heartbeat:Connect(function(dt)
	if not fen.Visible then return end
	for _, card in cards do
		local s = card:FindFirstChild("Soleil")
		if s then s.Rotation = (s.Rotation + dt * 20) % 360 end
	end
end)
ClientData.Changed:Connect(refresh)
task.spawn(function()
	while true do
		refresh(ClientData.Get())
		task.wait(1)
	end
end)
