--[[
	DailyClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Daily Lily Pads (MenuDaily): 7 pads from ShopConfig.Daily. Today's pad says CLAIM!, earlier ones CLAIMED ✓,
	later ones show their day. A new pad every 20 h (ShopConfig.DAILY_COOLDOWN); miss more than 48 h and the
	streak starts again at day 1. CLAIM -> Remotes.ClaimDaily -> ShopService gives it and ShopUI shows "You got".
	The HUD's red "!" and the "Next pad in" timer are in UIController.

	Session 33: the 7 pads sit in ONE row (smaller cards) and PLAYTIME REWARDS sit under them:
	ShopConfig.Playtime (5, 10, 20, 30, 45, 60 min played today). The server counts the time
	(ShopService, data.Playtime.Start/Secs/Claimed, a new day at 00:00 UTC); CLAIM -> Remotes.ClaimQuest("Play", i).
	The whole menu still fits on one screen (same window size as before).
	2026-12-17 (retention): "TOMORROW: <pad>" line over the pads; tomorrow's pad button says TOMORROW (yellow). The
	"come back tomorrow" reminder toast and the notification opt-in are in RetentionHud.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))

local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local fen = pg:WaitForChild("MenuDaily"):WaitForChild("Fenetre")
local corps = fen:WaitForChild("Corps")
local days = corps:WaitForChild("Jours")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local ClaimDaily = remotes:WaitForChild("ClaimDaily", 30)

local busy = false

---------------------------------------------------------------- layout: one row of pads + a playtime row
local W, PAD = 771, 12
local CARD_H = 158
local function compact(card, w)
	card.Size = UDim2.fromOffset(w, CARD_H)
	local function set(name, anchor, pos, size)
		local c = card:FindFirstChild(name)
		if c and c:IsA("GuiObject") then
			c.AnchorPoint = anchor
			c.Position = pos
			if size then c.Size = size end
		end
	end
	set("Jour", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 7), UDim2.new(1, -8, 0, 22))
	set("Soleil", Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0, 62), UDim2.fromOffset(96, 96))
	set("Icone", Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0, 62), UDim2.fromOffset(50, 50))
	set("Nom", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -40), UDim2.new(1, -8, 0, 26))
	set("Bouton", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -5), UDim2.fromOffset(math.min(w - 12, 100), 32))
	local nom = card:FindFirstChild("Nom")
	if nom and nom:IsA("TextLabel") then nom.TextWrapped = true end
	-- anything else on the card (Day 7's "OP" badge...) shrinks toward the top-right corner
	for _, c in card:GetChildren() do
		if c:IsA("GuiObject") and not ({ Jour = 1, Soleil = 1, Icone = 1, Nom = 1, Bouton = 1, Studs = 1, Lisere = 1 })[c.Name] then
			if c.Size.X.Offset > 40 then c.Size = UDim2.fromOffset(math.floor(c.Size.X.Offset * 0.6), math.floor(c.Size.Y.Offset * 0.6)) end
			c.AnchorPoint = Vector2.new(1, 0)
			c.Position = UDim2.new(1, 6, 0, -8)
		end
	end
end

local scale = days:FindFirstChildOfClass("UIScale")
if scale then scale.Scale = 1 end
days.Position = UDim2.fromOffset(PAD, 24)
days.Size = UDim2.fromOffset(W, CARD_H)
local dw = math.floor((W - 6 * 6) / 7)
for i = 1, 7 do
	local card = days:FindFirstChild("Jour_" .. i)
	if card then
		card.AnchorPoint = Vector2.zero
		card.Position = UDim2.fromOffset((i - 1) * (dw + 6), 0)
		compact(card, dw)
	end
end

-- playtime header + row
local header = corps:FindFirstChild("PlaytimeHeader") or Instance.new("Frame")
header.Name = "PlaytimeHeader"
header.BackgroundTransparency = 1
header.Position = UDim2.fromOffset(PAD, 24 + CARD_H + 6)
header.Size = UDim2.fromOffset(W, 26)
header.Parent = corps
local headTitle = header:FindFirstChild("Titre") or UI.Text(header, "⏰ PLAYTIME REWARDS", {
	Name = "Titre", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0), Size = UDim2.new(0.6, 0, 1, 0),
	AlignX = Enum.TextXAlignment.Left, Max = 22 })
local headTime = header:FindFirstChild("Temps") or UI.Text(header, "", {
	Name = "Temps", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.new(0.4, 0, 1, 0),
	AlignX = Enum.TextXAlignment.Right, Max = 20, Rich = true })
local _ = headTitle

-- 2026-12-17 (playtest "come back tomorrow"): a gold "TOMORROW: <pad>" line over the pads, and tomorrow's pad
-- says TOMORROW on its button, so there is always a thing to come back for
local tomorrowLine = corps:FindFirstChild("Demain") or UI.Text(corps, "", {
	-- 2026-12-22: right of the timer pill (centred, it was hidden behind it)
	Name = "Demain", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -PAD, 0, 1), Size = UDim2.fromOffset(262, 22),
	AlignX = Enum.TextXAlignment.Right, Max = 20, Rich = true })

local row = corps:FindFirstChild("Temps") or Instance.new("Frame")
row.Name = "Temps"
row.BackgroundTransparency = 1
row.Position = UDim2.fromOffset(PAD, 24 + CARD_H + 36)
row.Size = UDim2.fromOffset(W, CARD_H)
row.Parent = corps
corps.Size = UDim2.fromOffset(corps.Size.X.Offset, 24 + CARD_H * 2 + 36 + 12)
local lisere = fen:FindFirstChild("LisereCorps")
if lisere then lisere.Size = UDim2.fromOffset(lisere.Size.X.Offset, corps.Size.Y.Offset + 19) end

local playCards = {}
local template = days:FindFirstChild("Jour_1")
local pw = math.floor((W - 5 * 8) / #Shop.Playtime)
for i, p in Shop.Playtime do
	local card = row:FindFirstChild("Temps_" .. i) or template:Clone()
	card.Name = "Temps_" .. i
	card.AnchorPoint = Vector2.zero
	card.Position = UDim2.fromOffset((i - 1) * (pw + 8), 0)
	compact(card, pw)
	local g = card:FindFirstChild("Degrade")
	if g and g:IsA("UIGradient") then g.Color = if i == #Shop.Playtime then UI.PanelThemes.gold else UI.PanelThemes.green end
	card.Jour.Text = p.Minutes .. " MIN"
	card.Nom.Text = p.Title
	card.Parent = row
	playCards[i] = card
end

---------------------------------------------------------------- state
local function state(snap)
	local now = ClientData.ServerNow()
	local last = snap.Daily and snap.Daily.LastClaim or 0
	local streak = if last > 0 and now - last <= Shop.DAILY_RESET then (snap.Daily.Streak or 0) else 0
	local ready = now - last >= Shop.DAILY_COOLDOWN
	-- the pad you can claim now (or the next one, if you already claimed today)
	local claimedInCycle = streak % #Shop.Daily
	if not ready and claimedInCycle == 0 and streak > 0 then claimedInCycle = #Shop.Daily end
	return ready, claimedInCycle + (if ready then 1 else 0), claimedInCycle, streak - claimedInCycle -- v163h: + claims before this week
end

-- seconds played today (the server's count, ticking on between updates)
local function played(snap)
	local pt = snap and snap.Playtime
	if not pt or pt.Day ~= math.floor(ClientData.ServerNow() / 86400) then return 0 end
	return math.max(0, ClientData.ServerNow() - (pt.Start or ClientData.ServerNow()))
end

local function emojiIcon(icon, emoji)
	if not (icon and icon:IsA("ImageLabel")) then return end
	icon.ImageTransparency = 1
	local e = icon:FindFirstChild("Emoji") or Instance.new("TextLabel")
	e.Name = "Emoji"
	e.BackgroundTransparency = 1
	e.Size = UDim2.fromScale(1, 1)
	e.TextScaled = true
	e.Text = emoji
	e.Parent = icon
end

local function paint(btn, label, theme)
	UI.SetButtonText(btn, label)
	pcall(UI.Recolor, btn, theme)
	local face = btn:FindFirstChild("Face")
	if face and face:IsA("CanvasGroup") then face.GroupTransparency = if theme == "green" or theme == "yellow" then 0 else 0.35 end
end

local function clock(s)
	s = math.max(0, math.ceil(s))
	if s >= 3600 then return string.format("%d:%02d:%02d", s // 3600, s % 3600 // 60, s % 60) end
	return string.format("%d:%02d", s // 60, s % 60)
end

local function refresh(snap)
	if not (snap and snap.Daily) then return end
	local ready, today, claimed, weekStart = state(snap)
	-- tomorrow's pad: the one after today's claim (claim numbers start at 0)
	local tomorrowClaim = if ready then weekStart + today else weekStart + claimed
	local tomorrowCard = if ready then today + 1 else claimed + 1
	local tPad = Shop.DailyPad(tomorrowClaim)
	tomorrowLine.Text = "TOMORROW: <font color=\"#FFD24A\">" .. tPad.Title .. "</font>"
	for i in Shop.Daily do
		local card = days:FindFirstChild("Jour_" .. i)
		if not card then continue end
		local pad = Shop.DailyPad(weekStart + i - 1) -- v163h: week 2+ pads are bigger; days keep counting (DAY 8...)
		card.Nom.Text = pad.Title
		if Responsive.IsTouch() and #pad.Title > 9 then card.Nom.Size = UDim2.new(1, -4, 0, 38) end -- two lines on phones (9 px+)
		if card:FindFirstChild("Jour") then card.Jour.Text = "DAY " .. (weekStart + i) end
		emojiIcon(card:FindFirstChild("Icone"), pad.Emoji)
		local btn = card:FindFirstChild("Bouton")
		if btn then
			if i <= claimed then paint(btn, "CLAIMED", "gray")
			elseif ready and i == today then paint(btn, "CLAIM!", "green")
			elseif i == tomorrowCard then paint(btn, if Responsive.IsTouch() then "SOON" else "TOMORROW", "yellow")
			else paint(btn, "DAY " .. (weekStart + i), "gray") end
		end
	end
	-- playtime
	local secs = played(snap)
	local pt = snap.Playtime
	local claimedPlay = (pt and pt.Day == math.floor(ClientData.ServerNow() / 86400) and pt.Claimed) or {}
	headTime.Text = "Played today: <font color=\"#FFD24A\">" .. math.floor(secs / 60) .. " min</font>"
	for i, p in Shop.Playtime do
		local card = playCards[i]
		emojiIcon(card:FindFirstChild("Icone"), p.Emoji)
		local left = p.Minutes * 60 - secs
		if claimedPlay[tostring(i)] then paint(card.Bouton, "CLAIMED", "gray")
		elseif left <= 0 then paint(card.Bouton, "CLAIM!", "green")
		else paint(card.Bouton, clock(left), "gray") end
	end
end

for i in Shop.Daily do
	local card = days:FindFirstChild("Jour_" .. i)
	local btn = card and card:FindFirstChild("Bouton")
	if btn then
		local function claim()
			local snap = ClientData.Get()
			if busy or not snap then return end
			local ready, today = state(snap)
			if not ready or i ~= today then return end
			busy = true
			pcall(function() ClaimDaily:InvokeServer() end)
			busy = false
		end
		btn.Activated:Connect(claim)
		Responsive.MinTap(btn, claim) -- 2026-12-16: the 32 px CLAIM button is ~19 px on a phone; 44 px tap zone on touch
	end
end
local ClaimQuest = remotes:WaitForChild("ClaimQuest", 30)
for i, card in playCards do
	local function claim()
		if busy or not ClaimQuest then return end
		busy = true
		pcall(function() ClaimQuest:InvokeServer("Play", i) end)
		busy = false
	end
	card.Bouton.Activated:Connect(claim)
	Responsive.MinTap(card.Bouton, claim)
end

-- the new cards' sunbursts turn like the others
RunService.Heartbeat:Connect(function(dt)
	if not fen.Visible then return end
	for _, card in playCards do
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
