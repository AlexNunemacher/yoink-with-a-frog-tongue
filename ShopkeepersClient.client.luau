--[[
	ShopkeepersClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Fills and wires the two hub shops that had a menu but no script:
	  MenuWagon       (Ladybug Lucy): EconomyConfig.Wagon boosts for coins (price = minutes of your income)
	                  -> Remotes.WagonBuy -> ShopService -> YoinkService.WagonBuff. Buff pills show in BuffHud.
	  MenuPondBuilder (Bucky's Lodge): Pond Slots +2 and Pond Size, with "Are you sure?"
	                  -> Remotes.PondBuy -> PondService (same as the signs at your pond).
	ShopRings opens both menus when you step into their ring.
2026-12-15b (owner: "remove Bucky's Lodge, ... all the items can be bought from the signs next to your pond"): the hub
stall and the 12 island copies are gone (backup ServerStorage.Backup_2026-12-15_BuckyHub), so no ring opens
MenuPondBuilder any more. Its wiring below stays harmless (the menu still exists in StarterGui).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local ConfirmBox = require(ReplicatedStorage:WaitForChild("ConfirmBox"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 44 px tap zones on touch
local GetMore = require(ReplicatedStorage:WaitForChild("GetMore")) -- 2026-12-20: short of coins -> the shop's Coins row

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local WagonBuy = remotes:WaitForChild("WagonBuy", 30)
local PondBuy = remotes:WaitForChild("PondBuy", 30)

local GOOD = Color3.fromRGB(124, 255, 107)
local BAD = Color3.fromRGB(255, 110, 110)
local CANT = Color3.fromRGB(255, 125, 125)
local WHITE = Color3.new(1, 1, 1)
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")

local function setText(label: Instance?, text: string)
	if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then label.Text = text end
end
local function priceText(btn: Instance?, text: string, color: Color3)
	if not btn then return end
	for _, n in { "Texte", "Ombre" } do
		local t = btn:FindFirstChild(n)
		if t and t:IsA("TextLabel") then
			t.Text = text
			if n == "Texte" then t.TextColor3 = color end
		end
	end
end
local function emojiIcon(icon: Instance?, emoji: string)
	if not (icon and icon:IsA("ImageLabel")) then return end
	icon.ImageTransparency = 1
	local e = icon:FindFirstChild("Emoji") or Instance.new("TextLabel")
	e.Name = "Emoji"
	e.BackgroundTransparency = 1
	e.AnchorPoint = Vector2.new(0.5, 0.5)
	e.Position = UDim2.fromScale(0.5, 0.5)
	e.Size = UDim2.fromScale(1, 1)
	e.TextScaled = true
	e.Text = emoji
	e.Parent = icon
end

-- toast under the open menu (same look as TrainingUI's)
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "ShopkeeperToast"
toastGui.DisplayOrder = 50
toastGui.IgnoreGuiInset = true
toastGui.ResetOnSpawn = false
toastGui.Parent = pg
local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(0.5, 0.5)
toast.Position = UDim2.fromScale(0.5, 0.86)
toast.Size = UDim2.new(0.8, 0, 0, 34)
toast.BackgroundTransparency = 1
toast.FontFace = FONT
toast.TextSize = 28
toast.TextTransparency = 1
local toastStroke = Instance.new("UIStroke")
toastStroke.Thickness = 3
toastStroke.Color = Color3.fromRGB(25, 15, 35)
toastStroke.Transparency = 1
toastStroke.Parent = toast
toast.Parent = toastGui
local token = 0
-- 2026-12-15: drawn directly (it answers your click), but never on top of a scene (tongue, catch, hatch, grapple,
-- unlock show): then it waits its turn in Notify
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local function showToast(msg: string?, color: Color3)
	if not msg or msg == "" then return end
	if Notify.Busy() then
		Notify.PushShow(function() showToast(msg, color); return 2.8 end, "Toast:" .. msg)
		return
	end
	token += 1
	local my = token
	toastGui.Enabled = true
	toast.Text = msg
	toast.TextColor3 = color
	toast.TextTransparency, toastStroke.Transparency = 0, 0
	task.delay(2.6, function()
		if my ~= token then return end
		TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end)
end

---------------------------------------------------------------- Ladybug Lucy's wagon
local wagon = pg:WaitForChild("MenuWagon"):WaitForChild("Fenetre")
local wagonList = wagon.Corps.Liste
-- the mock-up's Robux "Restock" button and stock timer: the wagon never runs out, so they go
for _, n in { "Restock" } do local x = wagon.Entete:FindFirstChild(n); if x then x.Visible = false end end
if wagon:FindFirstChild("Minuteur") then wagon.Minuteur.Visible = false end
for i = 1, 8 do
	local card = wagonList:FindFirstChild("Carte_" .. i)
	if card and not Econ.Wagon[i] then card.Visible = false end
end
for i, item in Econ.Wagon do
	local card = wagonList:FindFirstChild("Carte_" .. i)
	if not card then continue end
	setText(card:FindFirstChild("Nom"), item.Name)
	local rar = card:FindFirstChild("Rarete")
	setText(rar, item.Rarity)
	if rar then rar.TextColor3 = Config.RARITY_COLORS[item.Rarity] or WHITE end
	setText(card:FindFirstChild("Description"), item.Text)
	setText(card:FindFirstChild("Stock"), "Always in stock")
	emojiIcon(card:FindFirstChild("Icone"), item.Emoji)
	local btn = card:FindFirstChild("AchatArgent")
	if btn then
		Responsive.Tap(btn, function() -- 2026-12-17: ~34 px on a phone, 44 px tap zone
			local ok, okServer, msg = pcall(function() return WagonBuy:InvokeServer(item.Key) end)
			if not ok then okServer, msg = false, "Couldn't reach Lucy, try again." end
			showToast(msg, if okServer then GOOD else BAD)
			Sfx.Play(if okServer then "Purchase" else "Fail") -- 2026-12-17
			if not okServer then
				local snap = ClientData.Get()
				GetMore.Refused(msg, if snap then Econ.WagonPrice(item.Key, Econ.Income(snap)) else nil)
			end
		end)
	end
end
local function refreshWagon(snap)
	local income = Econ.Income(snap)
	for i, item in Econ.Wagon do
		local card = wagonList:FindFirstChild("Carte_" .. i)
		local price = Econ.WagonPrice(item.Key, income)
		priceText(card and card:FindFirstChild("AchatArgent"), Econ.Short(price), if (snap.Coins or 0) >= price then WHITE else CANT)
	end
end

---------------------------------------------------------------- Bucky's Lodge (pond upgrades)
local lodge = pg:WaitForChild("MenuPondBuilder"):WaitForChild("Fenetre")
local lodgeList = lodge.Corps.Liste
for _, c in lodgeList:GetChildren() do
	if c:IsA("GuiObject") and c.Name ~= "Amelioration_1" and c.Name ~= "Amelioration_2" then c.Visible = false end
end
local slotRow, sizeRow = lodgeList:FindFirstChild("Amelioration_1"), lodgeList:FindFirstChild("Amelioration_2")
local P = Econ.Pond
local function sizeIndex(snap)
	for i, s in P.Sizes do if s.Name == snap.Pond.Size then return i end end
	return 1
end
local function lodgeState(snap)
	local idx = sizeIndex(snap)
	local slots = snap.Pond.Slots
	local slotCost = if slots >= P.MAX_SLOTS or slots >= P.Sizes[idx].MaxSlots then nil else Econ.SlotUpgradeCost(slots)
	local nextSize = P.Sizes[idx + 1]
	return idx, slots, slotCost, nextSize
end
local function refreshLodge(snap)
	local idx, slots, slotCost, nextSize = lodgeState(snap)
	if slotRow then
		setText(slotRow:FindFirstChild("Nom"), "Critter Slots")
		local eff = slotRow:FindFirstChild("Effet")
		if eff then
			eff.RichText = true
			eff.Text = if slots >= P.MAX_SLOTS then "MAX (" .. slots .. ")"
				elseif not slotCost then slots .. ' slots · <font color="#FFB0B0">bigger pond needed</font>'
				else slots .. ' → <font color="#7CFF6B">' .. math.min(slots + P.SLOTS_PER_UPGRADE, P.MAX_SLOTS) .. "</font> slots"
		end
		priceText(slotRow:FindFirstChild("Acheter"), if slotCost then Econ.Short(slotCost) else "MAX",
			if slotCost and (snap.Coins or 0) < slotCost then CANT else WHITE)
	end
	if sizeRow then
		setText(sizeRow:FindFirstChild("Nom"), "Pond Size")
		local eff = sizeRow:FindFirstChild("Effet")
		if eff then
			eff.RichText = true
			eff.Text = if nextSize then P.Sizes[idx].Name .. ' → <font color="#7CFF6B">' .. nextSize.Name .. "</font> (" .. nextSize.MaxSlots .. " slots)"
				else P.Sizes[idx].Name .. " (MAX)"
		end
		priceText(sizeRow:FindFirstChild("Acheter"), if nextSize then Econ.Short(nextSize.Cost) else "MAX",
			if nextSize and (snap.Coins or 0) < nextSize.Cost then CANT else WHITE)
	end
end
local function lodgeBuy(kind: string)
	local snap = ClientData.Get()
	if not snap then return end
	local _, slots, slotCost, nextSize = lodgeState(snap)
	local cost, what
	if kind == "Slots" then
		if not slotCost then
			return showToast(if slots >= P.MAX_SLOTS then "Your pond has the most slots!" else "Make your pond bigger first!", BAD)
		end
		cost, what = slotCost, ("+%d pond slots (%d → %d)"):format(P.SLOTS_PER_UPGRADE, slots, math.min(slots + P.SLOTS_PER_UPGRADE, P.MAX_SLOTS))
	else
		if not nextSize then return showToast("Your pond is as big as it gets!", BAD) end
		cost, what = nextSize.Cost, ("Make your pond a %s (up to %d slots)"):format(nextSize.Name, nextSize.MaxSlots)
	end
	if (snap.Coins or 0) < cost then
		GetMore.Offer("Coins", cost - (snap.Coins or 0)) -- 2026-12-20
		return showToast(("Need %s coins (you have %s)"):format(Econ.Short(cost), Econ.Short(snap.Coins or 0)), BAD)
	end
	if ConfirmBox.Ask({ Title = "BUY UPGRADE?", Text = what .. '\nfor <font color="#FFD23F">' .. Econ.Short(cost) .. " coins</font>?",
		Yes = "BUY", No = "NOT NOW", Color = Color3.fromRGB(255, 160, 60) }) then
		PondBuy:FireServer(kind)
		showToast("🔨 Bucky is on it!", GOOD)
	end
end
local slotBtn = slotRow and slotRow:FindFirstChild("Acheter")
local sizeBtn = sizeRow and sizeRow:FindFirstChild("Acheter")
if slotBtn then slotBtn.Activated:Connect(function() lodgeBuy("Slots") end) end
if sizeBtn then sizeBtn.Activated:Connect(function() lodgeBuy("Size") end) end
-- 2026-12-16 (UI audit): the Buy buttons are 52 tall = ~31 px on a phone; touch gets 44 px+ tap zones
Responsive.MinTap(slotBtn, function() lodgeBuy("Slots") end)
Responsive.MinTap(sizeBtn, function() lodgeBuy("Size") end)

---------------------------------------------------------------- live data
local function refresh(snap)
	if not (snap and snap.Pond) then return end
	refreshWagon(snap)
	refreshLodge(snap)
end
ClientData.Changed:Connect(refresh)
task.spawn(function() refresh(ClientData.Get()) end)
