--[[
	EmojiIcons (StarterPlayer.StarterPlayerScripts, LocalScript)
	Session 35 (References/2026-12-09 Polish Video, rule 2: "real icons, never emojis").
	The scripts still write emojis in their texts (they're handy markers), but no emoji ever reaches the screen:
	every TextLabel / TextButton in the PlayerGui and in BillboardGuis / SurfaceGuis in the world is checked,
	  - an emoji at the START of a text becomes a real icon (CheckUIIcons "1st Outline") left of the words,
	  - an emoji at the END becomes an icon right of the words ("1.5K 👅" -> "1.5K" + tongue icon),
	  - a text that is only an emoji becomes one big icon,
	  - an emoji in the MIDDLE becomes a word ("Reach 250 👅 to open" -> "Reach 250 Tongue to open") or is removed.
	Emojis with no icon of their own: animals -> paw, plants -> leaf, others are removed.
	A label can opt out with the attribute KeepEmoji = true.
	Labels that are just a critter emoji are left to DuckAnimator, which shows the 3D brick critter there instead.
	Layout runs at most once per label per frame and uses offsets (a label that auto-sizes to its children
	used to grow, move its icon, grow again... and froze the client).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")

-- the critter emojis DuckAnimator turns into 3D models (same list as DuckAnimator)
local CRITTER = { ["🐥"] = true }
pcall(function()
	local YoinkConfig = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
	local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))
	for kind, info in YoinkConfig.Critters do
		local e = info.Emoji and info.Emoji:gsub("%s", "")
		if e and CritterModels.Has(kind) then CRITTER[e] = true end
	end
	local BrickCritters = require(ReplicatedStorage:WaitForChild("BrickCritters"))
	for e in BrickCritters.Emoji do CRITTER[e] = true end
end)
local NO_MODELS = { MenuEvolve = true } -- DuckAnimator leaves this menu alone, so its emojis become icons

local function id(n: number) return "rbxassetid://" .. n end
local PAW, LEAF, STAR = id(85994359350332), id(134887518393689), id(105103627769338)
local ICON = {
	["👅"] = id(85629782587939), -- Red Trail (the game's tongue icon)
	["💰"] = id(81781760189273), ["🪙"] = id(81781760189273), -- Golden Coin
	["🍀"] = id(83040598127035), -- Clover
	["🎁"] = id(117389287600152), -- Red Gift
	["⭐"] = STAR, ["🌟"] = STAR, ["✨"] = STAR, ["✦"] = STAR,
	["✓"] = id(75340450258025), ["✅"] = id(75340450258025), ["✔"] = id(75340450258025), -- Checkmark
	["📦"] = id(83533863003498), -- Box
	["🐾"] = PAW,
	["⚡"] = id(127328968787687), -- Lighting
	["🧲"] = id(97793803512411), -- Golden Magnet
	["⬆"] = id(120868141819368), -- Green Upgrade
	["♥"] = id(123551223225225), ["💚"] = id(123551223225225), ["❤"] = id(123551223225225),
	["🏠"] = id(113557408634141), -- Green House
	["❓"] = id(108603309206651), ["❔"] = id(108603309206651),
	["🔒"] = id(99673707827333), ["🔓"] = id(99673707827333), -- Lock
	["👑"] = id(99075977473111), -- Crown
	["🛒"] = id(104636553809360), -- Golden Shopping Cart
	["🎲"] = id(103321276944691), -- Dice
	["📜"] = id(135470165395528), -- Golden Scroll
	["🏆"] = id(85191169051998), -- Golden Trophy
	["🥚"] = id(95204264322969), -- Egg
	["🍭"] = id(78177763580385), -- Bubble Gum (lollipop)
	["🍯"] = id(98355645005199), ["🫙"] = id(98355645005199), -- Yellow Potion (honey / jar)
	["🌀"] = id(75478230197254), -- Aura
	["🔨"] = id(79800053259788), -- Hammer
	["🎒"] = id(128512969418141), -- Backpack
	["💎"] = id(75464478896141), -- Blue Diamond
	["💥"] = id(132160586991855), -- Fire
	["🌙"] = id(73190836728795), ["🌌"] = id(73190836728795), -- Golden Planet
	["👆"] = id(104779476695014), ["👇"] = id(104779476695014), ["✋"] = id(104779476695014), ["👍"] = id(75340450258025),
	["📏"] = id(120868141819368),
}
local PLANTS = "🌸🌹🌻🌷🪷🌱🌾🍄🌴🌳🌲🍃"
-- a word for emojis in the middle of a sentence
local WORD = { ["👅"] = "Tongue", ["💰"] = "Coins", ["🪙"] = "Coins", ["🍀"] = "Luck", ["🎁"] = "Gift" }

local function isEmojiCp(cp: number): boolean
	return (cp >= 0x1F300 and cp <= 0x1FAFF) or (cp >= 0x2600 and cp <= 0x27BF) or cp == 0x2B50 or cp == 0x2B06
		or cp == 0x2B07 or cp == 0xFE0F or cp == 0x200D or (cp >= 0x1F1E6 and cp <= 0x1F1FF)
end
local function isAnimalCp(cp: number): boolean
	return (cp >= 0x1F400 and cp <= 0x1F43F) or (cp >= 0x1F980 and cp <= 0x1F9AE) or (cp >= 0x1FAB0 and cp <= 0x1FABF)
end
local function iconFor(cluster: string): string?
	if ICON[cluster] then return ICON[cluster] end
	local first = utf8.codepoint(cluster, 1)
	local key = utf8.char(first)
	if ICON[key] then return ICON[key] end
	if string.find(PLANTS, key, 1, true) then return LEAF end
	if isAnimalCp(first) then return PAW end
	return nil
end

-- splits a (rich) text into pieces: { kind = "tag"|"text"|"emoji", s = ... }
local function tokenize(text: string)
	local out = {}
	local buf, emo = {}, {}
	local inTag = false
	local function flushText() if #buf > 0 then table.insert(out, { kind = "text", s = table.concat(buf) }) buf = {} end end
	local function flushEmo() if #emo > 0 then table.insert(out, { kind = "emoji", s = table.concat(emo) }) emo = {} end end
	local ok = pcall(function()
		for _, cp in utf8.codes(text) do
			local ch = utf8.char(cp)
			if inTag then
				table.insert(buf, ch)
				if ch == ">" then
					table.insert(out, { kind = "tag", s = table.concat(buf) })
					buf = {}
					inTag = false
				end
			elseif ch == "<" then
				flushEmo()
				flushText()
				inTag = true
				table.insert(buf, ch)
			elseif isEmojiCp(cp) then
				flushText()
				table.insert(emo, ch)
			else
				flushEmo()
				table.insert(buf, ch)
			end
		end
	end)
	if not ok then return nil end
	flushEmo()
	flushText()
	return out
end

local KEY = "EmojiIconsText" -- the text we wrote last (so our own change doesn't loop)

local function uiScaleOf(g: Instance): number
	local k = 1
	local a = g.Parent
	while a do
		local s = a:FindFirstChildOfClass("UIScale")
		if s then k *= s.Scale end
		if a:IsA("LayerCollector") then break end -- 2026-12-22: its own scale counts too (Travel on a phone: icons lay on the numbers)
		a = a.Parent
	end
	local own = g:FindFirstChildOfClass("UIScale")
	if own then k *= own.Scale end
	return k
end

local function iconImage(label: GuiObject, name: string): ImageLabel
	local im = label:FindFirstChild(name)
	if not im then
		im = Instance.new("ImageLabel")
		im.Name = name
		im.BackgroundTransparency = 1
		im.ScaleType = Enum.ScaleType.Fit
		im.ZIndex = label.ZIndex
		im.Parent = label
	end
	return im :: ImageLabel
end

local function layout(label: TextLabel)
	local left, right, whole = label:FindFirstChild("_EmojiL"), label:FindFirstChild("_EmojiR"), label:FindFirstChild("_EmojiW")
	if not (left or right or whole) then return end
	local abs = label.AbsoluteSize
	if abs.X < 1 or abs.Y < 1 then return end
	local tb = label.TextBounds
	local k = math.max(uiScaleOf(label), 0.01)
	local fs = label.TextSize * k
	if label.TextScaled then
		-- guess the number of lines from the text length (~0.55 em per character)
		local plain = string.gsub(label.Text, "<[^>]->", "")
		local chars = utf8.len(plain) or #plain
		fs = math.min(tb.Y, abs.Y)
		for lines = 1, 8 do
			local f = tb.Y / (lines * label.LineHeight)
			if chars * 0.55 * f <= lines * abs.X * 1.05 then
				fs = f
				break
			end
		end
	end
	local lineH = fs * label.LineHeight
	local x0 = if label.TextXAlignment == Enum.TextXAlignment.Left then 0
		elseif label.TextXAlignment == Enum.TextXAlignment.Right then abs.X - tb.X
		else (abs.X - tb.X) / 2
	local y0 = if label.TextYAlignment == Enum.TextYAlignment.Top then 0
		elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then abs.Y - tb.Y
		else (abs.Y - tb.Y) / 2
	local size = fs * 1.1
	local function place(im: ImageLabel, x: number, y: number, s: number)
		im.AnchorPoint = Vector2.zero
		im.Size = UDim2.fromOffset(math.floor(s / k + 0.5), math.floor(s / k + 0.5))
		im.Position = UDim2.fromOffset(math.floor(x / k + 0.5), math.floor(y / k + 0.5))
		im.ImageTransparency = label.TextTransparency
		im.Visible = label.Visible
	end
	if whole then
		local s = math.min(abs.X, abs.Y)
		place(whole :: ImageLabel, (abs.X - s) / 2, (abs.Y - s) / 2, s)
	end
	if left then place(left :: ImageLabel, x0 - fs * 0.05, y0 + (math.min(lineH, tb.Y) - size) / 2, size) end
	if right then place(right :: ImageLabel, x0 + tb.X - size + fs * 0.05, y0 + tb.Y - math.min(lineH, tb.Y) + (math.min(lineH, tb.Y) - size) / 2, size) end
end

-- layout waits for the next frame (one pass per label per frame, never in a signal loop)
local dirty = {}
local function queue(label: TextLabel) dirty[label] = true end
RunService.Heartbeat:Connect(function()
	if next(dirty) == nil then return end
	local list = dirty
	dirty = {}
	for label in list do
		if label.Parent then layout(label) end
	end
end)

local PAD = "     " -- room for an icon (5 spaces ~ 1.1 em)

local function process(label: TextLabel)
	if label:GetAttribute("KeepEmoji") then return end
	local text = label.Text
	if text == label:GetAttribute(KEY) then queue(label) return end
	local bare = string.gsub(text, "%s", "")
	if CRITTER[bare] then
		local gui = label:FindFirstAncestorWhichIsA("LayerCollector")
		if not (gui and NO_MODELS[gui.Name]) then return end -- DuckAnimator shows the 3D critter
	end
	local toks = tokenize(text)
	if not toks then return end
	local any = false
	for _, t in toks do if t.kind == "emoji" then any = true break end end
	if not any then
		for _, n in { "_EmojiL", "_EmojiR", "_EmojiW" } do
			local c = label:FindFirstChild(n)
			if c then c:Destroy() end
		end
		return
	end
	-- first and last visible (non-space text or emoji) token
	local firstVis, lastVis
	for i, t in toks do
		if t.kind == "emoji" or (t.kind == "text" and string.find(t.s, "%S")) then
			firstVis = firstVis or i
			lastVis = i
		end
	end
	local onlyEmoji = true
	for _, t in toks do if t.kind == "text" and string.find(t.s, "%S") then onlyEmoji = false break end end
	local leadIcon, trailIcon, wholeIcon
	local parts = {}
	if onlyEmoji then
		for _, t in toks do
			if t.kind == "emoji" then wholeIcon = wholeIcon or iconFor(t.s) end
		end
		for _, t in toks do if t.kind == "tag" then table.insert(parts, t.s) end end
	else
		for i, t in toks do
			if t.kind == "emoji" then
				if i == firstVis then
					leadIcon = iconFor(t.s)
					if leadIcon then table.insert(parts, PAD) end
				elseif i == lastVis then
					trailIcon = iconFor(t.s)
					if trailIcon then table.insert(parts, PAD) end
				else
					local w = WORD[t.s] or WORD[utf8.char(utf8.codepoint(t.s, 1))]
					if w then table.insert(parts, w) end
				end
			elseif t.kind == "text" then
				local s = t.s
				if leadIcon and #parts == 1 then s = string.gsub(s, "^%s+", "") end -- the pad replaces the space
				table.insert(parts, s)
			else
				table.insert(parts, t.s)
			end
		end
	end
	local newText = table.concat(parts)
	newText = string.gsub(newText, "(%S)  +(%S)", "%1 %2") -- spaces left by removed emojis
	newText = string.gsub(newText, "%s+$", "")
	if trailIcon then newText ..= PAD end
	label:SetAttribute(KEY, newText)
	label.Text = newText
	local function set(name: string, img: string?)
		local c = label:FindFirstChild(name)
		if img then iconImage(label, name).Image = img elseif c then c:Destroy() end
	end
	set("_EmojiL", leadIcon)
	set("_EmojiR", trailIcon)
	set("_EmojiW", wholeIcon)
	queue(label)
end

local watched = setmetatable({}, { __mode = "k" })
local function watch(o: Instance)
	if watched[o] then return end
	if not (o:IsA("TextLabel") or o:IsA("TextButton")) then return end
	if o.Name == "_EmojiL" then return end
	watched[o] = true
	local label = o :: TextLabel
	label:GetPropertyChangedSignal("Text"):Connect(function() process(label) end)
	label:GetPropertyChangedSignal("TextBounds"):Connect(function() queue(label) end)
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() queue(label) end)
	label:GetPropertyChangedSignal("TextTransparency"):Connect(function() queue(label) end)
	process(label)
end

local function inWorldGui(o: Instance): boolean
	return o:FindFirstAncestorWhichIsA("BillboardGui") ~= nil or o:FindFirstAncestorWhichIsA("SurfaceGui") ~= nil
end

for _, d in pg:GetDescendants() do watch(d) end
pg.DescendantAdded:Connect(watch)
task.spawn(function()
	local list = workspace:GetDescendants()
	for i, d in list do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and inWorldGui(d) then watch(d) end
		if i % 4000 == 0 then task.wait() end
	end
end)
workspace.DescendantAdded:Connect(function(d)
	if (d:IsA("TextLabel") or d:IsA("TextButton")) and inWorldGui(d) then watch(d) end
end)
