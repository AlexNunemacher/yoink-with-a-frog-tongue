--[[
	CritterTags (StarterPlayer.StarterPlayerScripts, LocalScript)
	A tag over every critter, like the references ("Scarecrow / LARGE / $45/s"):
	  wild critters (YoinkService):  ONLY the rarity tier in its colour (session 32: no names)
	  pond critters (PondService):   mutation, size word, rarity tier, coin picture + coins/s
	Models are tagged "CritterTag"; attributes: Kind (both), Size / Mutation / Rate (pond only).
	Only drawn within MAX_DISTANCE so a full pond doesn't flood the screen.
]]
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local MAX_DISTANCE = 55
local COIN = "rbxassetid://81781760189273"
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")

-- 2026-12-16 bug: the holder was a Folder in PlayerGui, and Roblox clears PlayerGui on every respawn (only ScreenGuis
-- with ResetOnSpawn = false stay), so every rarity tag vanished after a death. It is a ScreenGui that survives
-- respawns now (BillboardGuis inside it still draw on their Adornee), and the 2 s loop below re-makes the holder and
-- the tags if anything ever removes them anyway.
local function makeHolder(): ScreenGui
	local h = Instance.new("ScreenGui")
	h.Name = "CritterTags"
	h.ResetOnSpawn = false
	h.Parent = pg
	return h
end
local holder = makeHolder()

local tags = {} -- model -> BillboardGui

local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", c.R * 255, c.G * 255, c.B * 255)
end

local function line(parent, size: number, order: number)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = size
	t.RichText = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Size = UDim2.new(1, 0, 0, size + 2)
	t.LayoutOrder = order
	local s = Instance.new("UIStroke")
	s.Thickness = math.max(1.5, size / 9)
	s.Color = Color3.fromRGB(20, 18, 30)
	s.Parent = t
	t.Parent = parent
	return t
end

-- 2026-12-15: where the tag goes. StudsOffsetWorldSpace from the adornee up to the top of the model's bounding box
-- (world up, so a turned model still counts right) + a margin that grows a little with its size (2.2 studs on a
-- duckling, 5.5 on a Giant / Titanic). Huge critters can be read from further away (their tag is high up).
-- It only moves up at once; it comes down only for a real change (no jitter from flapping wings or a hop).
local function place(m: Model, bb: BillboardGui)
	local adornee = bb.Adornee
	if not (m.Parent and adornee and adornee.Parent and adornee:IsA("BasePart")) then return end
	local ok, cf, size = pcall(m.GetBoundingBox, m)
	if not ok then return end
	local halfY = math.abs(cf.XVector.Y) * size.X / 2 + math.abs(cf.YVector.Y) * size.Y / 2 + math.abs(cf.ZVector.Y) * size.Z / 2
	local h = halfY * 2
	local margin = math.clamp(1.5 + h * 0.08, 2.2, 5.5)
	local y = cf.Position.Y + halfY - adornee.Position.Y + margin
	local cur = bb.StudsOffsetWorldSpace.Y
	if bb:GetAttribute("Placed") == nil or y > cur + 0.3 or y < cur - 1.2 then
		bb.StudsOffsetWorldSpace = Vector3.new(0, y, 0)
		bb:SetAttribute("Placed", true)
	end
	bb.MaxDistance = MAX_DISTANCE + math.min(h * 1.2, 90)
end

local function build(m: Instance)
	if not m:IsA("Model") or tags[m] then return end
	local kind = m:GetAttribute("Kind")
	local info = kind and Config.Critters[kind]
	if not info then return end
	local adornee = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
	if not adornee then return end

	local bb = Instance.new("BillboardGui")
	bb.Name = kind
	bb.Adornee = adornee
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(200, 80)
	-- 2026-12-15 (owner: "have the rarity sit further above the creature"): the tag's BOTTOM edge sits a margin above
	-- the top of the critter's real bounding box (it was half the model's height over its Body part, and the Body is
	-- low in snails, bunnies and ladybugs, so the word sat in their head). place() re-checks it every 2 s.
	bb.SizeOffset = Vector2.new(0, 0.5)
	place(m :: Model, bb)
	task.delay(0.6, place, m, bb) -- streamed / scaled just after the tag was made
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = bb

	local rarity = info.Rarity or "Common"
	local rarityColor = Config.RARITY_COLORS[rarity] or Color3.new(1, 1, 1)
	local mutation = m:GetAttribute("Mutation")
	local size = m:GetAttribute("Size")
	local rate = m:GetAttribute("Rate")

	-- session 32: no names, just the rarity (wild critters show ONLY a big rarity word)
	local wild = rate == nil
	if mutation then
		local mc = Config.MutationColor(mutation)
		local mt = line(bb, 15, 1)
		mt.Text = '<font color="' .. hex(mc or Color3.new(1, 1, 1)) .. '">' .. string.upper(mutation) .. "</font>"
	end
	if size and size ~= "Normal" then
		local s = line(bb, 14, 2)
		s.Text = string.upper(size)
		s.TextColor3 = Color3.fromRGB(255, 230, 140)
	end
	local r = line(bb, if wild then 24 else 17, 3)
	r.Text = string.upper(rarity)
	r.TextColor3 = rarityColor
	if rate then
		-- coin picture + "+X/s"
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, 20)
		row.LayoutOrder = 4
		local h = Instance.new("UIListLayout")
		h.FillDirection = Enum.FillDirection.Horizontal
		h.HorizontalAlignment = Enum.HorizontalAlignment.Center
		h.VerticalAlignment = Enum.VerticalAlignment.Center
		h.Padding = UDim.new(0, 3)
		h.Parent = row
		local coin = Instance.new("ImageLabel")
		coin.BackgroundTransparency = 1
		coin.Image = COIN
		coin.Size = UDim2.fromOffset(18, 18)
		coin.Parent = row
		local c = line(row, 17, 2)
		c.AutomaticSize = Enum.AutomaticSize.X
		c.Size = UDim2.fromOffset(0, 19)
		c.Text = "+" .. (if rate < 10 then string.format("%.1f", rate) else Econ.Short(rate)) .. "/s"
		c.TextColor3 = Color3.fromRGB(255, 220, 80)
		row.Parent = bb
	end
	bb.Parent = holder
	tags[m] = bb
end

local function drop(m)
	local bb = tags[m]
	if bb then bb:Destroy() end
	tags[m] = nil
end

CollectionService:GetInstanceAddedSignal("CritterTag"):Connect(function(m)
	-- attributes are set before the tag, but the model's parts may still be streaming in
	task.defer(build, m)
end)
CollectionService:GetInstanceRemovedSignal("CritterTag"):Connect(drop)
for _, m in CollectionService:GetTagged("CritterTag") do task.spawn(build, m) end

-- clean up tags whose model left (caught, sold)
task.spawn(function()
	while true do
		task.wait(2)
		if holder.Parent ~= pg then -- 2026-12-16: the holder went away (respawn): a new one, every tag rebuilt below
			holder = makeHolder()
			for m in tags do drop(m) end
		end
		for m, bb in tags do
			if not m.Parent or bb.Parent ~= holder then drop(m) else place(m, bb) end -- 2026-12-15: follows growing / rescaled critters
		end
		-- session 32: critters whose parts hadn't streamed in yet get their tag now
		for _, m in CollectionService:GetTagged("CritterTag") do
			if not tags[m] then build(m) end
		end
	end
end)
