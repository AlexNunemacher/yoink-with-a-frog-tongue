--[[
	PondClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 5 client side of the Living Pond (server: PondService).
	  - Critters in every pond swim in circles and bob (local animation only: the server just places them).
	  - Bucky's sign prompts only show on YOUR pond.
	  - Sounds for placing critters / upgrades (Remotes.PondFx) and a "+X" coin pop over your pond while you're near it.
	  - 2026-12-15: the PLACE BEST button by your pond (the belly + walk-in deposit are gone), see the bottom.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))

local player = Players.LocalPlayer
local ponds = workspace:WaitForChild("Map"):WaitForChild("PlayerPonds")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local SWIM_SPEED = 2.5 -- studs per second
local ANIMATE_WITHIN = 220 -- studs from the camera

local function center(pond)
	local a = pond:FindFirstChild("IncomeAnchor")
	return a and a.Position
end

---------------------------------------------------------------- swimming
RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local t = os.clock()
	for _, pond in ponds:GetChildren() do
		local folder = pond:FindFirstChild("PondCritters")
		local c = folder and #folder:GetChildren() > 0 and center(pond)
		if c and (c - cam.CFrame.Position).Magnitude < ANIMATE_WITHIN then
			for _, m in folder:GetChildren() do
				local r = m:GetAttribute("Radius")
				if r then r *= pond:GetAttribute("LookScale") or 1 end -- bigger pond, wider swim (PondLooks)
				if r and m.PrimaryPart then
					local dir = m:GetAttribute("Dir") or 1
					local a0 = m:GetAttribute("Angle") or 0
					local a = a0 + dir * t * SWIM_SPEED * (m:GetAttribute("Swim") or 1) / r -- v161: big ones turn slowly
					local y = (m:GetAttribute("BaseY") or c.Y) + math.sin(t * 2.2 + a0 * 3) * 0.15
					local pos = Vector3.new(c.X + math.cos(a) * r, y, c.Z + math.sin(a) * r)
					local forward = Vector3.new(-math.sin(a), 0, math.cos(a)) * dir
					m:PivotTo(CFrame.lookAt(pos, pos + forward) * CFrame.Angles(0, 0, math.sin(t * 3 + a0) * 0.06))
				end
			end
		end
	end
end)

---------------------------------------------------------------- prompts: only on my pond
local function myPond()
	local i = player:GetAttribute("Pond")
	return i and ponds:FindFirstChild("Pond_" .. i)
end
task.spawn(function()
	while true do
		local mine = myPond()
		for _, pond in ponds:GetChildren() do
			for _, d in pond:GetDescendants() do
				if d:IsA("ProximityPrompt") and d.Name == "BuyPrompt" then d.Enabled = pond == mine end
				-- click-to-upgrade signs: only your own pond's signs can be clicked
				if d:IsA("ClickDetector") and d.Name == "BuyPrompt" then d.MaxActivationDistance = if pond == mine then 45 else 0 end
			end
		end
		task.wait(1)
	end
end)

---------------------------------------------------------------- feedback
local function popOver(part: BasePart, text: string, color: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.StudsOffset = Vector3.new(0, -4, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 80
	bb.Adornee = part
	-- session 32: "+X coins" shows the coin picture instead of the word
	local coin = string.match(text, "^(.-) coins$")
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	local lay = Instance.new("UIListLayout")
	lay.FillDirection = Enum.FillDirection.Horizontal
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lay.VerticalAlignment = Enum.VerticalAlignment.Center
	lay.Padding = UDim.new(0, 4)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = row
	row.Parent = bb
	local img
	if coin then
		img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Image = "rbxassetid://81781760189273"
		img.Size = UDim2.fromOffset(32, 32)
		img.LayoutOrder = 0
		img.Parent = row
		text = coin
	end
	local l = Instance.new("TextLabel")
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.LayoutOrder = 1
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = 32
	l.TextColor3 = color
	l.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(40, 30, 10)
	stroke.Parent = l
	l.Parent = row
	if img then TweenService:Create(img, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { ImageTransparency = 1 }):Play() end
	bb.Parent = player:WaitForChild("PlayerGui")
	TweenService:Create(bb, TweenInfo.new(1.4, Enum.EasingStyle.Quad), { StudsOffset = Vector3.new(0, 1, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(1.5, bb.Destroy, bb)
end

-- Phase 10: Bucky's signs ask first
local ConfirmBox = require(ReplicatedStorage:WaitForChild("ConfirmBox"))
remotes:WaitForChild("PondAsk").OnClientEvent:Connect(function(kind, text, cost)
	local yes = ConfirmBox.Ask({
		Title = if kind == "Slots" then "BUY POND SLOTS?" else "BIGGER POND?",
		Text = tostring(text) .. '\nfor <font color="#FFD23F">' .. Econ.Short(tonumber(cost) or 0) .. " coins</font>",
		Yes = "BUY", No = "NO",
	})
	if yes then remotes.PondBuy:FireServer(kind) end
end)

remotes:WaitForChild("PondFx").OnClientEvent:Connect(function(added, sold, kind)
	if kind == "Upgrade" then
		Sfx.Play("Purchase") -- 2026-12-17: a bigger pond is a coin buy
	elseif (added or 0) > 0 then
		Sfx.Play("Catch", 1.1)
	elseif (sold or 0) > 0 then
		Sfx.Play("Pop", 0.9)
	end
end)

-- "+X" over your pond every few seconds while you're close: you SEE it earning
task.spawn(function()
	local GOLD = Color3.fromRGB(255, 214, 60)
	while true do
		task.wait(3)
		local pond = myPond()
		local anchor = pond and pond:FindFirstChild("IncomeAnchor")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local rate = (ClientData.Get() or {}).CoinsPerSecond or 0
		if anchor and root and rate > 0 and (anchor.Position - root.Position).Magnitude < 70 then
			popOver(anchor, "+" .. Econ.Short(rate * 3) .. " coins", GOLD)
		end
	end
end)

---------------------------------------------------------------- PLACE BEST button (2026-12-15)
-- Owner: "Remove the belly and have there just be an inventory. Critters get sent to the inventory, and then you can
-- choose to put them in your pond ... you have to be in the first area and around your pond". The walk-in deposit is
-- gone, so standing by YOUR pond with critters in your 📦 Inventory that would earn more there shows a green
-- PLACE BEST button over the hotbar (= the Critters menu's ⭐ BEST: Remotes.CritterAction "EquipBest", server-checked).
-- It pulses during the tutorial's "Place in your Pond!" step. Hidden during catch scenes (Notify holds).
do
	local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
	local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
	local Move = require(ReplicatedStorage:WaitForChild("MovementConfig"))
	local CritterAction = remotes:WaitForChild("CritterAction")
	local pg = player:WaitForChild("PlayerGui")
	local gui = UI.ScreenGui("PlaceBest", 6, { Parent = pg, Menu = false })
	-- 2026-12-20 (owner: "make the place best button at the bottom bigger"): 300 x 86, text 34 (was 210 x 62, text 24).
	-- Still centred, its bottom edge in the same place (it grows upward, clear of the hotbar and USE LUCKY).
	local btn = UI.Button(gui, { Name = "PlaceBest", Theme = "green", Size = Vector2.new(300, 86), AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -106), Text = "PLACE BEST", TextSize = 34 })
	btn.Visible = false
	local scale = Instance.new("UIScale")
	scale.Parent = btn
	local baseScale = 1
	local camera = workspace.CurrentCamera
	local UIS = game:GetService("UserInputService")
	local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
	-- would Equip Best put at least one Inventory critter in the pond? (same rule as PondService: top N by coins/s)
	local function improves(snap): boolean
		local inv = snap and snap.Inventory or {}
		if #inv == 0 or not snap.Pond then return false end
		local pool = {}
		for _, c in snap.Pond.Critters or {} do table.insert(pool, { r = tonumber(c.Rate) or 0, inv = false }) end
		for _, c in inv do table.insert(pool, { r = tonumber(c.Rate) or 0, inv = true }) end
		table.sort(pool, function(a, b) return a.r > b.r end)
		for i = 1, math.min(Econ.PondSlots(snap), #pool) do
			if pool[i].inv then return true end
		end
		return false
	end
	local busy = false
	btn.Activated:Connect(function()
		if busy then return end
		busy = true
		scale.Scale = baseScale * 0.9
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = baseScale }):Play()
		local ok, msg = CritterAction:InvokeServer("EquipBest")
		if ok and type(msg) == "string" and msg ~= "" then Notify.Push(msg, Color3.fromRGB(140, 255, 120)) end
		busy = false
	end)
	local t0 = os.clock()
	RunService.Heartbeat:Connect(function()
		if not btn.Visible then return end
		local snap = ClientData.Get()
		local pulse = if snap and snap.Tutorial == 3 then 1 + 0.06 * math.sin((os.clock() - t0) * 6) else 1
		local v = camera.ViewportSize
		baseScale = math.clamp(math.min(v.X / 1280, v.Y / 720), 0.6, 1)
		-- 2026-12-16 (mobile audit): never smaller than 0.72 on touch (2026-12-20: the button is 86 tall, so 62 px+)
		if touch then baseScale = math.max(baseScale, 0.72) end
		if not busy then scale.Scale = baseScale * pulse end
	end)
	task.spawn(function()
		while true do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local snap = ClientData.Get()
			btn.Visible = root ~= nil and not Notify.Held() and Move.NearPond(root.Position, myPond()) and improves(snap)
			task.wait(0.3)
		end
	end)
end
