--[[
	GetMore (ReplicatedStorage.GetMore, ModuleScript, client only)
	2026-12-20 (owner: "when you click to buy something in shop and you dont have enough ... have it prompt to buy
	... more of the currency that buys it, and pull up the page in the shop where its bought").
	When a coin (or tongue) purchase is refused because you are short:
	  - the Robux shop opens on the row that sells that currency (Coins / Tongue, ShopUI's ScrollTo),
	  - a short message says why ("Not enough coins! Get more here"),
	  - the pack that covers what you miss is lit up, and Roblox's buy window opens for it (Remotes.Buy: the server
	    opens the prompt and ShopService's ProcessReceipt gives it, as for a tap on that card). The smallest pack
	    that covers the missing amount is picked (a pack gives minutes of YOUR income, so it differs per player);
	    if no pack covers it, or the amount is not known, the packs are only lit up.
	Not during the tutorial (its steps open and close menus themselves).
	  GetMore.Offer(kind, missing?)            kind = "Coins" | "Tongue" -> true if the shop was opened
	  GetMore.Refused(msg, coinCost?, tongueNeed?)  call with a server refusal: acts on "Need ... coins" /
	                                           "Need ... 👅 first" messages only -> true if the shop was opened
	  GetMore.Robux(key)                       open Roblox's buy window for a ShopConfig pass / product key now
	Also listens to Remotes.Notice for the pond signs' "Need X coins (you have Y)".
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local GetMore = {}

local KINDS = {
	Coins = {
		Row = "Coins", Order = Shop.CoinOrder, Text = "Not enough coins! Get more here",
		Amount = function(key, snap)
			local line = Shop.Products[key].Contents[1]
			return Econ.CoinPackAmount(Econ.Shop.CoinPacks[line.Pack], Econ.Income(snap)) -- = what ShopService gives
		end,
	},
	Tongue = {
		Row = "Tongue", Order = Shop.TongueOrder, Text = "Not enough tongue! Get more here",
		Amount = function(key, snap) return Shop.PackAmount(Shop.Products[key].Contents[1], snap) end,
	},
}

---------------------------------------------------------------- the message
local gui, toast, toastStroke
local toastToken = 0
local function say(text: string)
	if not gui then
		gui = Instance.new("ScreenGui")
		gui.Name = "GetMoreToast"
		gui.DisplayOrder = 71
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		toast = Instance.new("TextLabel")
		toast.AnchorPoint = Vector2.new(0.5, 0.5)
		toast.Position = UDim2.fromScale(0.5, 0.9)
		toast.Size = UDim2.new(0.9, 0, 0, 36)
		toast.BackgroundTransparency = 1
		toast.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
		toast.TextSize = 28
		toast.TextColor3 = Color3.fromRGB(255, 210, 63)
		toast.TextTransparency = 1
		toastStroke = Instance.new("UIStroke")
		toastStroke.Thickness = 3
		toastStroke.Color = Color3.fromRGB(64, 34, 0)
		toastStroke.Transparency = 1
		toastStroke.Parent = toast
		toast.Parent = gui
		gui.Parent = pg
	end
	toastToken += 1
	local my = toastToken
	toast.Text = text
	toast.TextTransparency, toastStroke.Transparency = 0, 0
	-- opening a menu turns every other ScreenGui off (StudMotion): turn this one back on once the shop is open
	for _, t in { 0, 0.15, 0.4 } do
		task.delay(t, function() if my == toastToken then gui.Enabled = true end end)
	end
	task.delay(3.6, function()
		if my ~= toastToken then return end
		TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end)
end

---------------------------------------------------------------- the shop
local function shopList(): Instance?
	local shop = pg:FindFirstChild("MenuShop")
	local fen = shop and shop:FindFirstChild("Fenetre")
	local corps = fen and fen:FindFirstChild("Corps")
	return corps and corps:FindFirstChild("Liste")
end
local function openShop(row: string): boolean
	local shop = pg:FindFirstChild("MenuShop")
	local fen = shop and shop:FindFirstChild("Fenetre")
	local toggle = shop and shop:FindFirstChild("Basculer")
	local list = shopList()
	if not (fen and list and toggle and toggle:IsA("BindableEvent")) then return false end
	if not (shop.Enabled and fen.Visible) then toggle:Fire(true) end
	task.delay(0.08, function()
		local ev = list:FindFirstChild("ScrollTo")
		if ev and ev:IsA("BindableEvent") then ev:Fire(row) end
	end)
	return true
end
-- a gold pulsing frame round a pack card for a few seconds
local function light(card: Instance?)
	if not (card and card:IsA("GuiObject")) or card:FindFirstChild("GetMoreGlow") then return end
	local s = Instance.new("UIStroke")
	s.Name = "GetMoreGlow"
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = Color3.fromRGB(255, 226, 60)
	s.Thickness = 3
	s.Parent = card
	local tw = TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 9, true), { Thickness = 8 })
	tw:Play()
	task.delay(6.6, function() tw:Cancel(); s:Destroy() end)
end

local function inTutorial(snap): boolean
	return snap == nil or (snap.Tutorial or 0) < 8
end

---------------------------------------------------------------- Robux prompt (the server opens it)
local prompting = false
function GetMore.Robux(key: string): (boolean, string?)
	local buy = remotes:FindFirstChild("Buy")
	if prompting or not (buy and buy:IsA("RemoteFunction")) then return false, nil end
	prompting = true
	local ok, okServer, msg = pcall(function() return buy:InvokeServer(key) end)
	prompting = false
	if not ok then return false, nil end
	-- "prompt" = Roblox's buy window is open; anything else is the server's own message ("You already own this!")
	if type(msg) == "string" and msg ~= "" and msg ~= "prompt" then say(msg) end
	return okServer == true, if type(msg) == "string" then msg else nil
end

---------------------------------------------------------------- short of a currency
local lastOffer = 0
function GetMore.Offer(kind: string, missing: number?): boolean
	local k = KINDS[kind]
	local snap = ClientData.Get()
	if not k or inTutorial(snap) then return false end
	if os.clock() - lastOffer < 1.5 then return false end
	lastOffer = os.clock()
	-- the smallest pack that covers what is missing
	local pick: number? = nil
	if type(missing) == "number" and missing > 0 then
		for i, key in k.Order do
			local ok, amount = pcall(k.Amount, key, snap)
			if ok and type(amount) == "number" and amount >= missing then pick = i break end
		end
	end
	if not openShop(k.Row) then return false end
	say(k.Text)
	task.delay(0.45, function() -- (the row is a clone made by ShopUI for Tongue; the window has bounced open by now)
		local list = shopList()
		local row = list and list:FindFirstChild(k.Row)
		if not row then return end
		for i in k.Order do
			if pick == nil or pick == i then light(row:FindFirstChild("Pack_" .. i)) end
		end
	end)
	if pick then
		local key = k.Order[pick]
		task.delay(0.7, function() GetMore.Robux(key) end)
	end
	return true
end

-- a server refusal: "Need 1.2K coins (you have 30)", "Need 900 more coins", "Need 5K 👅 first"
function GetMore.Refused(msg: any, coinCost: number?, tongueNeed: number?): boolean
	if type(msg) ~= "string" then return false end
	local low = string.lower(msg)
	if not low:find("^need ") then return false end
	local snap = ClientData.Get()
	if low:find("coins") then
		return GetMore.Offer("Coins", if coinCost and snap then coinCost - (snap.Coins or 0) else nil)
	elseif msg:find("👅", 1, true) and low:find("first") then
		return GetMore.Offer("Tongue", if tongueNeed and snap then tongueNeed - (snap.Tongue or 0) else nil)
	end
	return false
end

-- the pond signs (PondService) answer with a Notice: "Need X coins (you have Y)"
task.spawn(function()
	local notice = remotes:WaitForChild("Notice", 30)
	if not notice then return end
	notice.OnClientEvent:Connect(function(text)
		if type(text) == "string" and text:find("^Need .- coins %(you have") then GetMore.Offer("Coins", nil) end
	end)
end)

return GetMore
