--[[
	RareCatchClient (StarterPlayer.StarterPlayerScripts, LocalScript) - 2026-12-15
	The GLOBAL rare-catch banner. RareCatchService (server) fires Remotes.RareCatch to every player in every server
	when someone catches a critter whose combined odds (the reveal's final "1 in N") are 1 in 7.5M or rarer.
	  - goes through Notify with priority (ahead of ordinary banners, still held while a catch / gym / unlock
	    cinematic owns the screen, so the catcher sees their own reveal first)
	  - Stud UI: dark glass bar, gold stud "GLOBAL!" sticker, tilted Golden Star, spinning sunburst + the critter's
	    3D icon (a lone emoji label: DuckAnimator swaps it for the spinning model), heavy outlined + extruded text,
	    rarity / size / mutation coloured, a shimmer sweep, bouncy in, quick out, the Unlock + Perfect sounds
	  - a chat system message (TextChatService RBXSystem) when the banner shows, for the record
	No emojis as text on screen (owner rule): the star is an icon, the critter is its 3D model.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local RGB = Color3.fromRGB
local STAR = "rbxassetid://105103627769338" -- CheckUIIcons Main/Star/Golden Star 1st Outline
local SIZE_COLOR = RGB(130, 225, 255) -- the reveal's odds blue
local ODDS_COLOR = RGB(255, 222, 80)
local STAY = 6.5

-- 2026-12-16 (stretched res / mobile audit): the banner lives below the Roblox top bar and clear of notches. At 5:4,
-- 1024x768 and on phones its star + GLOBAL tag used to start inside the top bar row, under the Roblox buttons.
local gui = UI.ScreenGui("RareCatchGlobal", 45, { Parent = pg, Menu = false, IgnoreGuiInset = false,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets })
local scale = Instance.new("UIScale")
scale.Name = "WindowScale"
scale.Parent = gui
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 1050, v.Y / 620), 0.52, 1.18)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local function hex(c: Color3): string return "#" .. c:ToHex() end
local function esc(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;"))
end
local function strip(s: string): string return (s:gsub("<[^>]+>", "")) end
local function rarityColor(r: string?): Color3 return Config.RARITY_COLORS[r or ""] or RGB(255, 255, 255) end
local function mutationColor(p): Color3?
	if not p.Mutation then return nil end
	local ok, c = pcall(Color3.fromHex, p.MutationColor or "")
	return if ok then c else (Config.MutationColor(p.Mutation) or RGB(255, 255, 255))
end
local function critterName(p): string
	local info = p.Kind and Config.Critters[p.Kind]
	return (info and info.Display) or p.Critter
end

-- "Bob caught a Galaxy Huge Peacock!" (rich + plain) and "LEGENDARY  ·  1 in 12.4M!"
local function lines(p)
	local words = {}
	local plain = {}
	local mc = mutationColor(p)
	if p.Mutation then
		table.insert(words, '<font color="' .. hex(mc :: Color3) .. '">' .. esc(p.Mutation) .. "</font>")
		table.insert(plain, p.Mutation)
	end
	if p.Size and p.Size ~= "Normal" then
		table.insert(words, '<font color="' .. hex(SIZE_COLOR) .. '">' .. esc(p.Size) .. "</font>")
		table.insert(plain, p.Size)
	end
	local nm = critterName(p)
	table.insert(words, '<font color="' .. hex(rarityColor(p.Rarity)) .. '">' .. esc(nm) .. "</font>")
	table.insert(plain, nm)
	local first = string.lower(string.sub(plain[1], 1, 1))
	local a = if string.find("aeiou", first, 1, true) then "an" else "a"
	local who = esc(p.Name)
	local l1 = who .. " caught " .. a .. " " .. table.concat(words, " ") .. "!"
	local odds = "1 in " .. Econ.Short(p.OneIn)
	local l2 = '<font color="' .. hex(rarityColor(p.Rarity)) .. '">' .. string.upper(esc(p.Rarity or "Common")) .. "</font>"
		.. '  <font color="#FFFFFF">·</font>  <font color="' .. hex(ODDS_COLOR) .. '">' .. odds .. "!</font>"
	return l1, l2, p.Name .. " caught " .. a .. " " .. table.concat(plain, " ") .. "!", odds
end

-- a heavy outlined label with the 2 px dark extrusion (rich text: the shadow copy is the plain text)
local function richShadow(parent, rich: string, p)
	local base = p.Position
	local sh = table.clone(p)
	sh.Name = "Ombre"; sh.Color = p.Stroke; sh.Rich = false; sh.ZIndex = (p.ZIndex or 9)
	UI.Text(parent, strip(rich):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"):gsub("&quot;", '"'):gsub("&apos;", "'"), sh)
	local tp = table.clone(p)
	tp.Name = "Texte"; tp.Rich = true; tp.Position = base + UDim2.fromOffset(0, -2); tp.ZIndex = (p.ZIndex or 9) + 1
	return UI.Text(parent, rich, tp)
end

local function chat(p)
	if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then return end
	local channels = TextChatService:FindFirstChild("TextChannels")
	local sys = channels and channels:FindFirstChild("RBXSystem")
	if not sys then return end
	local l1, _, _, odds = lines(p)
	local ch = sys :: TextChannel
	pcall(function()
		ch:DisplaySystemMessage('<font color="#FFD23F"><b>[GLOBAL]</b></font> ' .. l1 .. " ("
			.. '<font color="' .. hex(rarityColor(p.Rarity)) .. '">' .. esc(p.Rarity or "Common") .. "</font>, " .. odds .. ")")
	end)
end

local function sfx(name: string)
	local ok, S = pcall(require, ReplicatedStorage:FindFirstChild("FrogSounds"))
	if ok and S then pcall(S.Play, name) end
end

local W, H = 680, 116
local function show(p)
	local old = gui:FindFirstChild("Banner")
	if old then old:Destroy() end
	local l1, l2 = lines(p)
	local rc = rarityColor(p.Rarity)
	-- 2026-12-22: phones: under the top rows, between the menu and YOINK (UIResponsive.BannerArea), in a narrower shape
	-- (words over two lines, a smaller critter) so the words stay 9 px+
	local area = require(ReplicatedStorage:WaitForChild("UIResponsive")).BannerArea()
	local W = if area then 410 else W

	local root = Instance.new("Frame")
	root.Name = "Banner"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0, 24) -- the GLOBAL tag pokes 16 above: 8 px under the top bar
	root.Size = UDim2.fromOffset(W, H)
	root.Parent = gui
	local full = 1
	if area then
		full = math.min(1, area.Width / ((W + 34) * scale.Scale)) -- (34: the star hangs over the left edge)
		root.Position = UDim2.fromOffset(area.Min.X / scale.Scale + (34 + W / 2) * full, area.Min.Y / scale.Scale + 16 * full)
	end
	local pop = Instance.new("UIScale")
	pop.Scale = 0.55
	pop.Parent = root
	local group = Instance.new("Frame") -- (not a CanvasGroup: the 3D icon's ViewportFrame must render)
	group.Name = "Groupe"
	group.BackgroundTransparency = 1
	group.Size = UDim2.new(1, 60, 1, 60)
	group.Position = UDim2.fromOffset(-30, -30)
	group.Parent = root

	-- dark glass body with a rarity-coloured border + light inner line
	local body = UI.InsetBox(group, { Name = "Corps", Size = UDim2.fromOffset(W, H), Position = UDim2.fromOffset(30, 30), Transparency = 0.12, ZIndex = 2 })
	local edge = body:FindFirstChildOfClass("UIStroke")
	if edge then edge.Color = rc:Lerp(RGB(0, 0, 0), 0.35); edge.Thickness = 3.5 end
	-- rarity glow wash from the left
	local wash = Instance.new("Frame")
	wash.Name = "Lueur"
	wash.BorderSizePixel = 0
	wash.BackgroundColor3 = rc
	wash.Size = UDim2.fromScale(1, 1)
	wash.ZIndex = 2
	UI.Corner(wash, 6)
	local wg = Instance.new("UIGradient")
	wg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.55, 0.92), NumberSequenceKeypoint.new(1, 1) })
	wg.Parent = wash
	wash.Parent = body
	-- shimmer sweep
	local shine = Instance.new("Frame")
	shine.Name = "Reflet"
	shine.BorderSizePixel = 0
	shine.BackgroundColor3 = RGB(255, 255, 255)
	shine.Size = UDim2.fromScale(1, 1)
	shine.ZIndex = 3
	UI.Corner(shine, 6)
	local sg = Instance.new("UIGradient")
	sg.Rotation = 20
	sg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) })
	sg.Offset = Vector2.new(-1.2, 0)
	sg.Parent = shine
	shine.Parent = body

	-- critter: spinning sunburst + 3D model on the right
	local sun = UI.Sunburst(body, if area then 84 else 170, { Position = if area then UDim2.new(1, -36, 1, -30) else UDim2.new(1, -62, 0.5, 0), Transparency = 0.35, ZIndex = 3, Color = rc })
	Motion.Spin(sun, 40)
	local icon = Instance.new("TextLabel")
	icon.Name = "Critter"
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = if area then UDim2.new(1, -36, 1, -30) else UDim2.new(1, -62, 0.5, -4)
	icon.Size = if area then UDim2.fromOffset(52, 52) else UDim2.fromOffset(92, 92)
	icon.TextTransparency = 1 -- DuckAnimator puts the 3D model here; the emoji itself never shows
	icon.TextScaled = true
	icon.ZIndex = 5
	icon.Text = p.Emoji or ""
	icon.Parent = body

	-- texts
	richShadow(body, l1, { Size = UDim2.fromOffset(if area then W - 64 else W - 170, 40), Position = UDim2.fromOffset(52, if area then 44 else 50), AnchorPoint = Vector2.new(0, 0.5),
		AlignX = Enum.TextXAlignment.Left, Max = 32, Stroke = RGB(14, 10, 24), Thickness = 3, ZIndex = 8 })
	richShadow(body, l2, { Size = UDim2.fromOffset(W - 170, 30), Position = UDim2.fromOffset(52, 88), AnchorPoint = Vector2.new(0, 0.5),
		AlignX = Enum.TextXAlignment.Left, Max = 26, Stroke = RGB(14, 10, 24), Thickness = 2.6, ZIndex = 8 })

	-- "GLOBAL!" gold stud sticker over the top edge + the tilted Golden Star overflowing the left corner
	local tag = UI.StudPanel(group, { Name = "Global", Size = UDim2.fromOffset(150, 40), Position = UDim2.fromOffset(80, 14),
		Gradient = "gold", Rotation = 90, ZIndex = 10 })
	tag.Rotation = -4
	UI.ShadowText(tag, "GLOBAL!", { Size = UDim2.fromScale(1, 1), TextSize = 28, Stroke = RGB(70, 34, 0), Thickness = 3, ZIndex = 12 })
	local star = UI.Image(group, STAR, { Name = "Icone", Size = UDim2.fromOffset(86, 86), Position = UDim2.fromOffset(40, 42), Rotation = -10, ZIndex = 14 })
	Motion.Sway(star, 6, 1.4)

	-- in: bounce + sound + shimmer
	TweenService:Create(pop, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
	sfx("Unlock")
	task.delay(0.15, sfx, "Perfect")
	chat(p)
	task.spawn(function()
		for _ = 1, 3 do
			if not shine.Parent then return end
			sg.Offset = Vector2.new(-1.2, 0)
			local t = TweenService:Create(sg, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { Offset = Vector2.new(1.2, 0) })
			t:Play()
			t.Completed:Wait()
			task.wait(0.8)
		end
	end)
	-- out
	task.delay(STAY, function()
		if not root.Parent then return end
		Motion.StopIdle(star); Motion.StopIdle(sun)
		TweenService:Create(pop, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(0.22, function() if root.Parent then root:Destroy() end end)
	end)
	return STAY + 0.25
end

remotes:WaitForChild("RareCatch").OnClientEvent:Connect(function(p)
	if type(p) ~= "table" or type(p.Name) ~= "string" or type(p.Critter) ~= "string" or type(p.OneIn) ~= "number" then return end
	Notify.PushShow(function() return show(p) end, "RareCatch:" .. tostring(p.Id), { priority = true })
end)
