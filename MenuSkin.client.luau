--[[
	MenuSkin (StarterPlayerScripts, LocalScript), session 35 (v148).
	Owner's reference menus: bright blue header with a checkerboard and white snow dripping off its top,
	thick dark-blue outline, light body, every card a bright colour with a checkerboard and a darker border,
	buttons with a gradient face covered in small embossed squares and a light inner line.
	This script restyles every Stud UI window and button in the PlayerGui, including the ones built later at runtime:
	  - window (Fenetre): header Fond -> blue gradient, Studs -> checkerboard, glass streaks off, snow drips on top,
	    dark-blue outline, title stroked dark blue, body light (white -> pale blue) with a dark-blue border
	  - cards: dark slot / card frames inside a window body -> bright checker cards (colour per position)
	  - text sitting straight on the light body (no stroke) turns dark blue so it stays readable
	  - buttons (anything with Face.Studs): the square-stud pattern instead of round studs, no glass streaks
	Textures (Art/UI, drawn session 35): checker 110953612449351, square studs 129259681353419, snow 76137721972769.
	A GuiObject with the attribute NoSkin is left alone (with everything inside it).
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local pg = Players.LocalPlayer:WaitForChild("PlayerGui")

local CHECKER = "rbxassetid://110953612449351"
local STUDSQ = "rbxassetid://129259681353419"
local SNOW = "rbxassetid://76137721972769"

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local INK = rgb(16, 48, 120) -- outlines and dark text
local HEADER = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(120, 215, 255)),
	ColorSequenceKeypoint.new(0.55, rgb(70, 170, 250)),
	ColorSequenceKeypoint.new(1, rgb(45, 130, 235)),
})
local BODY = ColorSequence.new(rgb(246, 250, 255), rgb(214, 232, 250))
-- card colours, in order (like the reference: green, purple, blue, orange, pink, teal)
local CARDS = {
	{ rgb(120, 220, 60), rgb(60, 150, 30) },
	{ rgb(200, 90, 245), rgb(120, 40, 175) },
	{ rgb(70, 175, 255), rgb(30, 100, 200) },
	{ rgb(255, 160, 40), rgb(200, 95, 15) },
	{ rgb(255, 95, 150), rgb(190, 40, 95) },
	{ rgb(40, 210, 200), rgb(15, 135, 140) },
}

local function lum(c: Color3) return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B end
local function darker(c: Color3, k: number) return Color3.new(c.R * k, c.G * k, c.B * k) end

local function skipped(o: Instance): boolean
	local p = o
	while p and p ~= pg do
		if p:GetAttribute("NoSkin") then return true end
		p = p.Parent
	end
	return false
end

-- a checkerboard layer just above the background of frame f, under everything else in it
local function checker(f: GuiObject, tile: number, tr: number, color: Color3?)
	if f:FindFirstChild("Damier") then return end
	local im = Instance.new("ImageLabel")
	im.Name = "Damier"
	im.BackgroundTransparency = 1
	im.Image = CHECKER
	im.ScaleType = Enum.ScaleType.Tile
	im.TileSize = UDim2.fromOffset(tile, tile)
	im.ImageColor3 = color or Color3.new(1, 1, 1)
	im.ImageTransparency = tr
	im.Size = UDim2.fromScale(1, 1)
	im.ZIndex = -1 -- Sibling mode: above the parent's own background, under its other children
	im.Active = false
	local corner = f:FindFirstChildOfClass("UICorner")
	if corner then corner:Clone().Parent = im end
	im:SetAttribute("NoSkin", true)
	im.Parent = f
end

local function setGradient(f: GuiObject, seq: ColorSequence, rot: number)
	local g = f:FindFirstChildOfClass("UIGradient")
	if not g then g = Instance.new("UIGradient") g.Parent = f end
	g.Color = seq
	g.Transparency = NumberSequence.new(0)
	g.Rotation = rot
end

---------------------------------------------------------------- windows
local function skinWindow(fen: Frame)
	if fen:GetAttribute("Skinned") then return end
	fen:SetAttribute("Skinned", true)
	local head = fen:FindFirstChild("Entete")
	if head then
		head.BackgroundColor3 = INK
		local face = head:FindFirstChild("Face")
		if face then
			local fond = face:FindFirstChild("Fond")
			if fond then fond.BackgroundColor3 = Color3.new(1, 1, 1) setGradient(fond, HEADER, 90) end
			for _, r in face:GetChildren() do if r.Name == "Reflets" then r.Visible = false end end
			local studs = face:FindFirstChild("Studs")
			if studs and studs:IsA("ImageLabel") then
				studs.Image = CHECKER
				studs.TileSize = UDim2.fromOffset(30, 30)
				studs.ImageColor3 = Color3.new(1, 1, 1)
				studs.ImageTransparency = 0.8
				local sg = studs:FindFirstChildOfClass("UIGradient")
				if sg then sg.Enabled = false end
			end
			if not face:FindFirstChild("Neige") then
				local top = 0
				for _, c in face:GetChildren() do if c:IsA("GuiObject") then top = math.max(top, c.ZIndex) end end
				local snow = Instance.new("ImageLabel")
				snow.Name = "Neige"
				snow.BackgroundTransparency = 1
				snow.Image = SNOW
				snow.ScaleType = Enum.ScaleType.Tile
				snow.TileSize = UDim2.fromOffset(120, 45)
				snow.Size = UDim2.new(1, 0, 0, 45)
				snow.ZIndex = top + 1
				snow.Parent = face
			end
		end
		local title = head:FindFirstChild("Titre")
		if title and title:IsA("TextLabel") then
			title.TextColor3 = Color3.new(1, 1, 1)
			local st = title:FindFirstChildOfClass("UIStroke")
			if st then st.Color = INK st.Thickness = math.max(st.Thickness, 4) end
		end
	end
	local body = fen:FindFirstChild("Corps")
	if body then
		body.BackgroundColor3 = Color3.new(1, 1, 1)
		body.BackgroundTransparency = 0
		setGradient(body, BODY, 90)
		checker(body, 44, 0.9, rgb(150, 200, 255))
		local st = body:FindFirstChildOfClass("UIStroke")
		if st then st.Color = INK st.Thickness = 5 st.Transparency = 0 end
	end
	local edge = fen:FindFirstChild("LisereCorps")
	if edge then
		local st = edge:FindFirstChildOfClass("UIStroke")
		if st then st.Color = Color3.new(1, 1, 1) st.Transparency = 0.2 end
	end
end

---------------------------------------------------------------- cards and text inside a window body
local function bodyOf(o: Instance): Instance?
	local p = o.Parent
	while p and p ~= pg do
		if p.Name == "Corps" and p.Parent and p.Parent.Name == "Fenetre" then return p end
		p = p.Parent
	end
	return nil
end
local function insideButton(o: Instance): boolean
	local p = o.Parent
	while p and p ~= pg do
		if p:IsA("GuiButton") then return true end
		if p.Name == "Corps" then return false end
		p = p.Parent
	end
	return false
end
local function insideCard(o: Instance): boolean
	local p = o.Parent
	while p and p ~= pg do
		if p:GetAttribute("Carte") then return true end
		if p.Name == "Corps" then return false end
		p = p.Parent
	end
	return false
end

local function skinCard(f: Frame)
	if f:GetAttribute("Carte") or f.Name == "Corps" or f.Name == "Damier" or insideButton(f) then return end
	local abs = f.AbsoluteSize
	if abs.X < 48 or abs.Y < 40 then return end
	if f.BackgroundTransparency > 0.75 or lum(f.BackgroundColor3) > 0.3 then return end
	-- colour by position among its siblings, so a row of cards gets different colours
	local i = 0
	for _, s in f.Parent:GetChildren() do
		if s:IsA("GuiObject") then i += 1 end
		if s == f then break end
	end
	if insideCard(f) then -- a dark box inside a card (price tag, inset) becomes a soft dark panel
		f.BackgroundTransparency = math.max(f.BackgroundTransparency, 0.55)
		return
	end
	local pair = CARDS[(i - 1) % #CARDS + 1]
	f:SetAttribute("Carte", true)
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BackgroundTransparency = 0
	setGradient(f, ColorSequence.new(pair[1], darker(pair[1], 0.85)), 90)
	checker(f, 26, 0.84)
	if not f:FindFirstChildOfClass("UICorner") then
		local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 10) c.Parent = f
	end
	local st = f:FindFirstChildOfClass("UIStroke")
	if not st then st = Instance.new("UIStroke") st.Parent = f end
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Color = pair[2]
	st.Thickness = 4
	st.Transparency = 0
end

local function skinText(t: TextLabel)
	if t:FindFirstChildOfClass("UIStroke") or t.TextStrokeTransparency < 0.5 then return end
	if insideButton(t) or insideCard(t) then return end
	if lum(t.TextColor3) > 0.6 then t.TextColor3 = INK end
end

---------------------------------------------------------------- buttons
local function skinButton(b: GuiButton)
	if b:GetAttribute("BoutonSkin") then return end
	local face = b:FindFirstChild("Face")
	local studs = face and face:FindFirstChild("Studs")
	if not (studs and studs:IsA("ImageLabel")) then return end
	b:SetAttribute("BoutonSkin", true)
	studs.Image = STUDSQ
	studs.TileSize = UDim2.fromOffset(18, 18)
	studs.ImageColor3 = Color3.new(1, 1, 1)
	studs.ImageTransparency = 0.45
	local sg = studs:FindFirstChildOfClass("UIGradient")
	if sg then sg.Enabled = false end
	for _, r in face:GetChildren() do if r.Name == "Reflets" then r.Visible = false end end
	-- a light inner line like the reference
	local inner = face:FindFirstChild("LiseréInterne1")
	if inner then
		local st = inner:FindFirstChildOfClass("UIStroke")
		if st then st.Color = Color3.new(1, 1, 1) st.Transparency = 0.15 st.Thickness = 2 end
	end
end

---------------------------------------------------------------- code-built windows and buttons
-- (popups, the Where to? picker, confirm boxes...: a dark Frame right under a ScreenGui with a coloured header strip)
local NOT_WINDOWS = { Hotbar = true, Tutorial = true, CatchReveal = true, TugMeter = true, RewardBanner = true }
local function isCodeWindow(f: Instance): boolean
	if not f:IsA("Frame") or not f.Parent or not f.Parent:IsA("ScreenGui") then return false end
	local gn = f.Parent.Name
	if NOT_WINDOWS[gn] or gn:sub(1, 3) == "Hud" or f.Name == "Fenetre" then return false end
	return true
end
local function headerOf(win: Frame): Frame?
	local w = win.AbsoluteSize.X
	for _, c in win:GetChildren() do
		if c:IsA("Frame") and c.Position.Y.Scale == 0 and c.Position.Y.Offset <= 4 and c.AbsoluteSize.Y >= 36 and c.AbsoluteSize.Y <= 100 and c.AbsoluteSize.X >= w * 0.85 then
			return c
		end
	end
	return nil
end
local function skinCodeWindow(win: Frame)
	if win:GetAttribute("Skinned") then return end
	local abs = win.AbsoluteSize
	if abs.X < 220 or abs.Y < 140 or win.BackgroundTransparency > 0.4 or lum(win.BackgroundColor3) > 0.3 then return end
	win:SetAttribute("Skinned", true)
	win.BackgroundColor3 = Color3.new(1, 1, 1)
	setGradient(win, BODY, 90)
	checker(win, 44, 0.9, rgb(150, 200, 255))
	local st = win:FindFirstChildOfClass("UIStroke")
	if not st then st = Instance.new("UIStroke") st.Parent = win end
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Color = INK
	st.Thickness = 5
	st.Transparency = 0
	local head = headerOf(win)
	if head then
		head:SetAttribute("Entete", true)
		head.BackgroundColor3 = Color3.new(1, 1, 1)
		head.BackgroundTransparency = 0
		setGradient(head, HEADER, 90)
		-- popup scripts recolour the header for each popup: keep it blue
		local hg = head:FindFirstChildOfClass("UIGradient")
		hg:GetPropertyChangedSignal("Color"):Connect(function() if hg.Color ~= HEADER then hg.Color = HEADER end end)
		head:GetPropertyChangedSignal("BackgroundColor3"):Connect(function() if head.BackgroundColor3 ~= Color3.new(1, 1, 1) then head.BackgroundColor3 = Color3.new(1, 1, 1) end end)
		head.ClipsDescendants = true
		for _, c in head:GetChildren() do
			if c:IsA("Frame") and c.Name == "Frame" then c.BackgroundColor3 = rgb(30, 95, 200) end -- the lip under the header
		end
		checker(head, 30, 0.8)
		if not head:FindFirstChild("Neige") then
			local snow = Instance.new("ImageLabel")
			snow.Name = "Neige"
			snow.BackgroundTransparency = 1
			snow.Image = SNOW
			snow.ScaleType = Enum.ScaleType.Tile
			snow.TileSize = UDim2.fromOffset(100, 38)
			snow.Size = UDim2.new(1, 0, 0, 38)
			snow.ZIndex = 0
			snow:SetAttribute("NoSkin", true)
			snow.Parent = head
		end
		for _, d in head:GetDescendants() do
			if d:IsA("UIStroke") and d.Parent:IsA("TextLabel") then d.Color = INK end
		end
	end
	-- text straight on the light body
	for _, d in win:GetDescendants() do
		if d:IsA("TextLabel") and not (head and d:IsDescendantOf(head)) then
			local p, onBody = d.Parent, true
			while p and p ~= win do
				if p:IsA("GuiButton") or (p:IsA("GuiObject") and p.BackgroundTransparency < 0.5) then onBody = false break end
				p = p.Parent
			end
			if onBody then
				local ts = d:FindFirstChildOfClass("UIStroke")
				if ts then ts.Color = INK
				elseif lum(d.TextColor3) > 0.6 then d.TextColor3 = INK end
			end
		end
	end
end

-- a TextButton with a gradient (code-built) gets the square-stud pattern over its face
local function skinCodeButton(b: TextButton)
	if b:GetAttribute("BoutonSkin") or b:FindFirstChild("Face") then return end
	if not b:FindFirstChildOfClass("UIGradient") or b.BackgroundTransparency > 0.3 then return end
	local abs = b.AbsoluteSize
	if abs.X < 36 or abs.Y < 26 then return end
	b:SetAttribute("BoutonSkin", true)
	local im = Instance.new("ImageLabel")
	im.Name = "Carres"
	im.BackgroundTransparency = 1
	im.Image = STUDSQ
	im.ScaleType = Enum.ScaleType.Tile
	im.TileSize = UDim2.fromOffset(18, 18)
	im.ImageTransparency = 0.62
	im.Size = UDim2.fromScale(1, 1)
	im.ZIndex = -1
	im.Active = false
	local corner = b:FindFirstChildOfClass("UICorner")
	if corner then corner:Clone().Parent = im end
	im:SetAttribute("NoSkin", true)
	im.Parent = b
end

---------------------------------------------------------------- watching
local queue, queued = {}, {}
local function want(o: Instance)
	if queued[o] then return end
	queued[o] = true
	table.insert(queue, o)
end
local function consider(o: Instance)
	if o:IsA("Frame") and o.Name == "Fenetre" then want(o)
	elseif o:IsA("GuiButton") and o:FindFirstChild("Face") then want(o)
	elseif o:IsA("TextButton") then want(o)
	elseif isCodeWindow(o) then want(o)
	elseif o:IsA("Frame") and bodyOf(o) then want(o)
	elseif o:IsA("TextLabel") and bodyOf(o) then want(o)
	elseif o.Name == "Face" and o.Parent and o.Parent:IsA("GuiButton") then want(o.Parent)
	end
end
for _, d in pg:GetDescendants() do consider(d) end
pg.DescendantAdded:Connect(consider)

RunService.Heartbeat:Connect(function()
	if #queue == 0 then return end
	local list = queue
	queue = {}
	-- windows first, then cards (they need the window's body), then text
	table.sort(list, function(a, b)
		local ra = if a.Name == "Fenetre" then 0 elseif a:IsA("TextLabel") then 2 else 1
		local rb = if b.Name == "Fenetre" then 0 elseif b:IsA("TextLabel") then 2 else 1
		return ra < rb
	end)
	for _, o in list do
		queued[o] = nil
		if o.Parent and not skipped(o) then
			if o.Name == "Fenetre" then skinWindow(o)
			elseif o:IsA("GuiButton") and o:FindFirstChild("Face") then skinButton(o)
			elseif o:IsA("TextButton") then
				if o.AbsoluteSize.X == 0 then
					local c
					c = o:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() c:Disconnect() want(o) end)
				else
					skinCodeButton(o)
				end
			elseif isCodeWindow(o) then
				if o.AbsoluteSize.X == 0 then
					local c
					c = o:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() c:Disconnect() want(o) end)
				else
					skinCodeWindow(o)
				end
			elseif o:IsA("Frame") then
				if o.AbsoluteSize.X == 0 then
					-- not laid out yet (hidden menu): try again when it gets a size
					local c
					c = o:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() c:Disconnect() want(o) end)
				else
					skinCard(o)
				end
			elseif o:IsA("TextLabel") then skinText(o)
			end
		end
	end
end)
