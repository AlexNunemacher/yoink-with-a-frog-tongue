--[[
	CritterTags (StarterPlayer.StarterPlayerScripts, LocalScript)
	A tag over every critter, like the references ("Scarecrow / LARGE / $45/s"):
	  wild critters (YoinkService):  name, then the rarity tier in its colour
	  pond critters (PondService):   mutation + name, size word, rarity tier, +coins/s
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
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")

local holder = Instance.new("Folder")
holder.Name = "CritterTags"
holder.Parent = pg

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
	bb.MaxDistance = MAX_DISTANCE
	bb.Size = UDim2.fromOffset(200, 80)
	local height = (m:GetExtentsSize().Y) / 2 + 1.6
	bb.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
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

	local name = line(bb, 20, 1)
	name.Text = (info.Display or kind)
	if mutation then
		local mc = Config.MutationColor(mutation)
		name.Text = '<font color="' .. hex(mc or Color3.new(1, 1, 1)) .. '">' .. mutation .. "</font> " .. name.Text
	end
	if size and size ~= "Normal" then
		local s = line(bb, 14, 2)
		s.Text = string.upper(size)
		s.TextColor3 = Color3.fromRGB(255, 230, 140)
	end
	local r = line(bb, 15, 3)
	r.Text = string.upper(rarity)
	r.TextColor3 = rarityColor
	if rate then
		local c = line(bb, 16, 4)
		c.Text = "+" .. (if rate < 10 then string.format("%.1f", rate) else Econ.Short(rate)) .. "/s"
		c.TextColor3 = Color3.fromRGB(120, 240, 90)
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
		for m in tags do
			if not m.Parent then drop(m) end
		end
	end
end)
