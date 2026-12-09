--[[
	CoinIcon (ReplicatedStorage, ModuleScript) - session 32
	Puts the coin picture just left of a coin amount in any TextLabel (price buttons, bars, pills).
	  CoinIcon.Attach(label, mode?)
	    mode "money" (default): the coin shows only while the text is an amount
	      (digits with K/M/B, "+", "/", "/s" or the word coins), so OWNED / EQUIP / MAX hide it.
	    mode "always": the coin always shows.
	  A button's "Texte" label with an "Ombre" shadow twin: the shadow is padded the same way.
	The label gets a UIPadding on the left so the coin + text stay centred together.
]]
local CoinIcon = {}
CoinIcon.IMAGE = "rbxassetid://81781760189273"

function CoinIcon.LooksLikeMoney(text: string): boolean
	local s = string.gsub(text, "<[^>]+>", "")
	s = string.gsub(s, "[Cc][Oo][Ii][Nn][Ss]?", "")
	if not string.find(s, "%d") then return false end
	return string.match(s, "^[%s%+%-%d%.,/KMBTQkmbtqs]*$") ~= nil
end

local attached = setmetatable({}, { __mode = "k" })

function CoinIcon.Attach(label: TextLabel, mode: string?)
	if attached[label] then
		attached[label]()
		return
	end
	local shadow = if label.Name == "Texte" and label.Parent then label.Parent:FindFirstChild("Ombre") else nil
	local targets = { label }
	if shadow and shadow:IsA("TextLabel") then table.insert(targets, shadow) end
	local pads, baseL = {}, {}
	for i, l in targets do
		local p = l:FindFirstChildOfClass("UIPadding")
		if not p then
			p = Instance.new("UIPadding")
			p.Parent = l
		end
		pads[i] = p
		baseL[i] = p.PaddingLeft.Offset
	end
	local baseR = pads[1].PaddingRight.Offset

	local icon = Instance.new("ImageLabel")
	icon.Name = "CoinIcon"
	icon.BackgroundTransparency = 1
	icon.Image = CoinIcon.IMAGE
	icon.AnchorPoint = Vector2.new(1, 0.5)
	icon.ZIndex = label.ZIndex + 1
	icon.Parent = label

	local busy = false
	local function update()
		if busy or not label.Parent then return end
		busy = true
		local on = mode == "always" or CoinIcon.LooksLikeMoney(label.Text)
		local h = math.floor(math.clamp(label.AbsoluteSize.Y * 0.85, 14, 44))
		local extra = if on then h + 4 else 0
		for i, p in pads do p.PaddingLeft = UDim.new(0, baseL[i] + extra) end
		icon.Visible = on
		icon.Size = UDim2.fromOffset(h, h)
		-- children of a padded label sit in its content box (which starts after the padding)
		local inner = label.AbsoluteSize.X - baseL[1] - extra - baseR
		local tb = math.min(label.TextBounds.X, math.max(inner, 0))
		local x
		if label.TextXAlignment == Enum.TextXAlignment.Left then
			x = 0
		elseif label.TextXAlignment == Enum.TextXAlignment.Right then
			x = inner - tb
		else
			x = (inner - tb) / 2
		end
		icon.Position = UDim2.new(0, x - 3, 0.5, 0)
		busy = false
	end
	attached[label] = update
	label:GetPropertyChangedSignal("Text"):Connect(update)
	label:GetPropertyChangedSignal("TextBounds"):Connect(function() task.defer(update) end)
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
end

return CoinIcon
