--[[
	DailyClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Daily Lily Pads (MenuDaily): 7 pads from ShopConfig.Daily. Today's pad says CLAIM!, earlier ones CLAIMED ✓,
	later ones show their day. A new pad every 20 h (ShopConfig.DAILY_COOLDOWN); miss more than 48 h and the
	streak starts again at day 1. CLAIM -> Remotes.ClaimDaily -> ShopService gives it and ShopUI shows "You got".
	The HUD's red "!" and the "Next pad in" timer are in UIController.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))

local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local fen = pg:WaitForChild("MenuDaily"):WaitForChild("Fenetre")
local days = fen:WaitForChild("Corps"):WaitForChild("Jours")
local ClaimDaily = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimDaily", 30)

local busy = false

local function state(snap)
	local now = ClientData.ServerNow()
	local last = snap.Daily and snap.Daily.LastClaim or 0
	local streak = if last > 0 and now - last <= Shop.DAILY_RESET then (snap.Daily.Streak or 0) else 0
	local ready = now - last >= Shop.DAILY_COOLDOWN
	-- the pad you can claim now (or the next one, if you already claimed today)
	local claimedInCycle = streak % #Shop.Daily
	if not ready and claimedInCycle == 0 and streak > 0 then claimedInCycle = #Shop.Daily end
	return ready, claimedInCycle + (if ready then 1 else 0), claimedInCycle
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

local function refresh(snap)
	if not (snap and snap.Daily) then return end
	local ready, today, claimed = state(snap)
	for i, pad in Shop.Daily do
		local card = days:FindFirstChild("Jour_" .. i)
		if not card then continue end
		card.Nom.Text = pad.Title
		emojiIcon(card:FindFirstChild("Icone"), pad.Emoji)
		local btn = card:FindFirstChild("Bouton")
		if btn then
			local label, theme
			if i <= claimed then label, theme = "CLAIMED ✓", "gray"
			elseif ready and i == today then label, theme = "CLAIM!", "green"
			else label, theme = "DAY " .. i, "gray" end
			UI.SetButtonText(btn, label)
			pcall(UI.Recolor, btn, theme)
			local face = btn:FindFirstChild("Face")
			if face and face:IsA("CanvasGroup") then face.GroupTransparency = if theme == "green" then 0 else 0.35 end
		end
	end
end

for i in Shop.Daily do
	local card = days:FindFirstChild("Jour_" .. i)
	local btn = card and card:FindFirstChild("Bouton")
	if btn then
		btn.Activated:Connect(function()
			local snap = ClientData.Get()
			if busy or not snap then return end
			local ready, today = state(snap)
			if not ready or i ~= today then return end
			busy = true
			pcall(function() ClaimDaily:InvokeServer() end)
			busy = false
		end)
	end
end

ClientData.Changed:Connect(refresh)
task.spawn(function()
	while true do
		refresh(ClientData.Get())
		task.wait(5)
	end
end)
