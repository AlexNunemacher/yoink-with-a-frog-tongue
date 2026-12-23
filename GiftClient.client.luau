--[[
	GiftClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	The 🎁 GIFT button in the Robux shop's header (MenuShop.Fenetre.Entete.Gift).
	  Tap it -> a list of the other players in this server. Pick one -> Remotes.GiftTarget tells the server,
	  the button reads "🎁 <name>" and your next jar / Lucky Yoinks / coins / boost goes to them
	  (ShopService.grantGift). Gamepasses and one-time bundles can't be gifted.
	  Tap the button again (or close the shop, or wait 2 minutes) to buy for yourself again.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local gui = pg:WaitForChild("MenuShop")
local fen = gui:WaitForChild("Fenetre")
local giftBtn = fen:WaitForChild("Entete"):WaitForChild("Gift")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local GiftTarget = remotes:WaitForChild("GiftTarget", 30)

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local target: Player? = nil
local untilT = 0

local function label(text: string)
	for _, n in { "Texte", "Ombre" } do
		local t = giftBtn:FindFirstChild(n, true)
		if t and t:IsA("TextLabel") then t.Text = text; t.TextScaled = true end
	end
end

local function setTarget(p: Player?)
	target = p
	untilT = os.clock() + 118
	label(if p then "🎁 " .. p.DisplayName else "🎁 GIFT")
	if GiftTarget then pcall(function() GiftTarget:InvokeServer(if p then p.UserId else nil) end) end
end

-- the player picker (built once, inside the shop window)
local picker = Instance.new("Frame")
picker.Name = "GiftPicker"
picker.Visible = false
picker.ZIndex = 50
picker.AnchorPoint = Vector2.new(1, 0)
picker.Position = UDim2.new(0, giftBtn.Position.X.Offset + 70, 0, 70)
picker.Size = UDim2.fromOffset(260, 60)
picker.AutomaticSize = Enum.AutomaticSize.Y
picker.BackgroundColor3 = Color3.fromRGB(26, 34, 38)
picker.Parent = fen
do
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = picker
	local s = Instance.new("UIStroke"); s.Thickness = 3; s.Color = Color3.fromRGB(255, 200, 60); s.Parent = picker
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = picker
	local l = Instance.new("UIListLayout"); l.Padding = UDim.new(0, 6); l.SortOrder = Enum.SortOrder.LayoutOrder; l.Parent = picker
end

local function row(text: string, color: Color3, order: number, onClick)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 40)
	b.LayoutOrder = order
	b.BackgroundColor3 = color
	b.FontFace = FONT
	b.TextScaled = true
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	b.ZIndex = 51
	b.AutoButtonColor = true
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = b
	local s = Instance.new("UIStroke"); s.Thickness = 2; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual; s.Color = Color3.fromRGB(20, 20, 30); s.Parent = b
	local pad = Instance.new("UIPadding"); pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6); pad.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = picker
	return b
end

local function openPicker()
	for _, c in picker:GetChildren() do if c:IsA("GuiButton") or c:IsA("TextLabel") then c:Destroy() end end
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 30)
	title.FontFace = FONT
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 220, 80)
	title.Text = "🎁 Gift to who?"
	title.ZIndex = 51
	title.LayoutOrder = 0
	title.Parent = picker
	local n = 0
	for _, p in Players:GetPlayers() do
		if p ~= player then
			n += 1
			row(p.DisplayName, Color3.fromRGB(60, 150, 255), n, function()
				picker.Visible = false
				setTarget(p)
			end)
		end
	end
	if n == 0 then
		local none = title:Clone()
		none.Text = "Nobody else is here yet!"
		none.TextColor3 = Color3.new(1, 1, 1)
		none.LayoutOrder = 1
		none.Parent = picker
	end
	row("Buy for me", Color3.fromRGB(120, 125, 135), 999, function()
		picker.Visible = false
		setTarget(nil)
	end)
	picker.Visible = true
end

-- Tap = Activated + a 44 px tap zone on touch (2026-12-22: the button is 33 px tall on a phone)
require(ReplicatedStorage:WaitForChild("UIResponsive")).Tap(giftBtn, function()
	if picker.Visible then picker.Visible = false; return end
	if target then setTarget(nil) return end
	openPicker()
end)

-- reset when the shop closes, the friend leaves, after a gift, or after 2 minutes
fen:GetPropertyChangedSignal("Visible"):Connect(function()
	if not fen.Visible then picker.Visible = false; if target then setTarget(nil) end end
end)
Players.PlayerRemoving:Connect(function(p) if p == target then setTarget(nil) end end)
local notice = remotes:FindFirstChild("Notice")
if notice then
	notice.OnClientEvent:Connect(function(text)
		if type(text) == "string" and text:find("You gifted") then target = nil; label("🎁 GIFT") end
	end)
end
task.spawn(function()
	while true do
		task.wait(2)
		if target and os.clock() > untilT then setTarget(nil) end
	end
end)
label("🎁 GIFT")
