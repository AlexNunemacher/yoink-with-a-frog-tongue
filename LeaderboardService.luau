--[[
	LeaderboardService (ServerScriptService.Services.LeaderboardService, ModuleScript)
	Three boards in the hub (Map.Shops.Leaderboards.Boards, Board_1..3), like the references (SFA 31):
	  👅 LONGEST TONGUE  (orange)  data.Tongue
	  💰 TOP COINS       (green)   coins per second (PondService.IncomeOf)
	  🍀 LUCKIEST CATCH  (purple)  the rarest catch ever, "1 in N" (data.BestCatchOneIn, set by YoinkService)
	Every 2 minutes: everyone online is written to an OrderedDataStore, then the top 10 are read back
	and drawn: rank, avatar, name, value; 1st gold, 2nd silver, 3rd bronze, the rest blue.
	If DataStores are off (a Studio place without API access), the boards rank the players online.
]]
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local LeaderboardService = {}

local REFRESH = 120
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local BOARDS = {
	Tongue = { Title = "LONGEST TONGUE", Sub = "Tongue length", Emoji = "👅", Color = Color3.fromRGB(255, 150, 40), Store = "LB_Tongue_v1" },
	Rate = { Title = "TOP COINS", Sub = "Coins per second", Emoji = "💰", Color = Color3.fromRGB(80, 200, 70), Store = "LB_Rate_v1" },
	Luck = { Title = "LUCKIEST CATCH", Sub = "Rarest catch ever", Emoji = "🍀", Color = Color3.fromRGB(170, 80, 235), Store = "LB_Luck_v1" },
}
local COIN_IMAGE = "rbxassetid://81781760189273" -- the coin picture (Top Coins board)
local RANK_COLORS = { Color3.fromRGB(255, 200, 40), Color3.fromRGB(205, 215, 230), Color3.fromRGB(225, 140, 70) }
local ROW_BLUE = Color3.fromRGB(50, 110, 230)

local DataService, PondService
local stores = {}
local names, thumbs = {}, {}

local function valueOf(stat: string, data): number
	if stat == "Tongue" then return math.floor(data.Tongue or 0) end
	if stat == "Rate" then return math.floor((PondService.IncomeOf(data) or 0) * 10) end -- tenths
	return math.floor(data.BestCatchOneIn or 0)
end
local function show(stat: string, v: number): string
	if stat == "Tongue" then return Econ.Short(v) end
	if stat == "Rate" then return Econ.Short(v / 10) .. "/s" end
	return if v > 0 then "1 in " .. Econ.Short(v) else "-"
end

local function nameOf(userId: number): string
	if names[userId] then return names[userId] end
	local plr = Players:GetPlayerByUserId(userId)
	if plr then names[userId] = plr.DisplayName; return plr.DisplayName end
	local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	names[userId] = if ok and n then n else "Player"
	return names[userId]
end
local function thumbOf(userId: number): string
	if thumbs[userId] then return thumbs[userId] end
	local ok, img = pcall(Players.GetUserThumbnailAsync, Players, userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
	thumbs[userId] = if ok and img then img else ""
	return thumbs[userId]
end

---------------------------------------------------------------- drawing
local function text(parent, size: number, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = size
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextXAlignment = Enum.TextXAlignment.Left
	local s = Instance.new("UIStroke")
	s.Thickness = math.max(2, size / 9)
	s.Color = Color3.fromRGB(20, 20, 35)
	s.Parent = t
	for k, v in props do t[k] = v end
	t.Parent = parent
	return t
end

local function buildGui(board: BasePart, stat: string)
	local info = BOARDS[stat]
	local old = board:FindFirstChild("LeaderGui")
	if old then old:Destroy() end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LeaderGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(500, 625)
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.Parent = board
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(28, 40, 96)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	-- header
	local head = Instance.new("Frame")
	head.Size = UDim2.new(1, 0, 0, 110)
	head.BackgroundColor3 = info.Color
	head.BorderSizePixel = 0
	head.Parent = bg
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190))
	g.Parent = head
	local coins = stat == "Rate" -- session 32: the coins board uses the coin picture
	if coins then
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Image = COIN_IMAGE
		img.Size = UDim2.fromOffset(84, 84)
		img.Position = UDim2.fromOffset(17, 13)
		img.Parent = head
	else
		text(head, 64, { Text = info.Emoji, Size = UDim2.fromOffset(90, 90), Position = UDim2.fromOffset(14, 10), TextXAlignment = Enum.TextXAlignment.Center })
	end
	text(head, 44, { Text = info.Title, Size = UDim2.new(1, -120, 0, 54), Position = UDim2.fromOffset(110, 10), TextScaled = true })
	text(head, 24, { Text = info.Sub, Size = UDim2.new(1, -120, 0, 30), Position = UDim2.fromOffset(112, 66) })
	-- rows
	local list = Instance.new("Frame")
	list.Name = "Rows"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(14, 122)
	list.Size = UDim2.new(1, -28, 0, 460)
	list.Parent = bg
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i = 1, 10 do
		local row = Instance.new("Frame")
		row.Name = "Row_" .. i
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 0, 41)
		row.BackgroundColor3 = RANK_COLORS[i] or ROW_BLUE
		row.Parent = list
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = row
		local s = Instance.new("UIStroke")
		s.Thickness = 2.5
		s.Color = Color3.fromRGB(15, 20, 45)
		s.Parent = row
		local rg = Instance.new("UIGradient")
		rg.Rotation = 90
		rg.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
		rg.Parent = row
		text(row, 26, { Name = "Rank", Text = tostring(i), Size = UDim2.fromOffset(40, 41), TextXAlignment = Enum.TextXAlignment.Center })
		local av = Instance.new("ImageLabel")
		av.Name = "Avatar"
		av.BackgroundColor3 = Color3.fromRGB(240, 240, 250)
		av.Size = UDim2.fromOffset(33, 33)
		av.Position = UDim2.fromOffset(42, 4)
		av.Parent = row
		local ac = Instance.new("UICorner")
		ac.CornerRadius = UDim.new(1, 0)
		ac.Parent = av
		text(row, 22, { Name = "Who", Text = "", Size = UDim2.new(1, -230, 1, 0), Position = UDim2.fromOffset(84, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		text(row, 24, { Name = "Value", Text = "", Size = UDim2.fromOffset(140, 41), Position = UDim2.new(1, if coins then -176 else -146, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
		if coins then
			local ci = Instance.new("ImageLabel")
			ci.Name = "Coin"
			ci.BackgroundTransparency = 1
			ci.Image = COIN_IMAGE
			ci.AnchorPoint = Vector2.new(1, 0.5)
			ci.Size = UDim2.fromOffset(28, 28)
			ci.Position = UDim2.new(1, -4, 0.5, 0)
			ci.Parent = row
		end
	end
	text(bg, 20, { Text = "Updates every 2 minutes", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 1, -36), TextXAlignment = Enum.TextXAlignment.Center })
	return gui
end

local function draw(gui: SurfaceGui, stat: string, entries)
	local rows = gui:FindFirstChild("Rows", true)
	for i = 1, 10 do
		local row = rows and rows:FindFirstChild("Row_" .. i)
		if not row then continue end
		local e = entries[i]
		row.Visible = e ~= nil
		if e then
			row:FindFirstChild("Who").Text = nameOf(e.key)
			row:FindFirstChild("Value").Text = show(stat, e.value)
			row:FindFirstChild("Avatar").Image = thumbOf(e.key)
		end
	end
end

---------------------------------------------------------------- update
local guis = {}
local function update()
	local online = {}
	for _, plr in Players:GetPlayers() do
		local d = DataService.Get(plr)
		if d then online[plr.UserId] = d end
	end
	for stat, info in BOARDS do
		local gui = guis[stat]
		if not gui then continue end
		local entries
		local store = stores[stat]
		if store then
			for userId, d in if DataService.IsTest() then {} else online do -- 2026-12-22: Studio tests never write the real boards
				local v = valueOf(stat, d)
				if v > 0 then pcall(store.SetAsync, store, tostring(userId), v) end
			end
			local ok, pages = pcall(store.GetSortedAsync, store, false, 10)
			if ok and pages then
				entries = {}
				for _, item in pages:GetCurrentPage() do
					table.insert(entries, { key = tonumber(item.key) or 0, value = item.value })
				end
			end
		end
		if not entries then -- no DataStores: rank who's online
			entries = {}
			for userId, d in online do table.insert(entries, { key = userId, value = valueOf(stat, d) }) end
			table.sort(entries, function(a, b) return a.value > b.value end)
		end
		draw(gui, stat, entries)
	end
end

function LeaderboardService.Start(services)
	DataService = services.DataService
	PondService = services.PondService
	local holder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Shops")
	holder = holder and holder:FindFirstChild("Leaderboards")
	local boards = holder and holder:FindFirstChild("Boards")
	if not boards then warn("[LeaderboardService] Map.Shops.Leaderboards.Boards not found"); return end
	for _, b in boards:GetChildren() do
		local stat = b:GetAttribute("Stat")
		if b:IsA("BasePart") and BOARDS[stat] then
			guis[stat] = buildGui(b, stat)
			local ok, store = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, BOARDS[stat].Store)
			stores[stat] = if ok then store else nil
		end
	end
	task.spawn(function()
		task.wait(8) -- let the first players load
		while true do
			local ok, err = pcall(update)
			if not ok then warn("[LeaderboardService] " .. tostring(err)) end
			task.wait(REFRESH)
		end
	end)
end

return LeaderboardService
