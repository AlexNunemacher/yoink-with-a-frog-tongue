--[=[
	HudButtons (ReplicatedStorage, ModuleScript, client) - 2026-12-16
	Owner: "make the pond and the next weather thing be the same style as all the other buttons, and research the style
	of the buttons and improve upon those buttons, make the best buttons possible." -> [[2026-12-16 HUD Buttons]]

	One feel for every HUD button (Daily Rewards, Shop, Evolve, Frogedex, Quests, Critters, Starter, settings,
	POND, USE LUCKY, weather). They are all StudUI stud buttons (ImageButton > Biseau lip + Face + Icone/Texte/Ombre);
	this adds the shared behaviour:
	  - Bind(btn, opts): hover = grow to 1.06 + the icon tilts a little more + a soft light on the face;
	    press (on pointer-down) = squash to 0.92 AND a "lip press": the face, icon and label sink into the lip, the lip
	    gets thin, like pushing a real toy button; release = springs back with a Back-Out bounce. Click sound + hover
	    sound (StudMotion sounds). opts.sounds (StudUI "Sons" folder), opts.onActivated, opts.hover (1.06).
	    The button's attribute BaseScale (default 1) multiplies every scale, so a script can size a button for the
	    screen without a second UIScale (two UIScales on one object fight).
	  - PolishBadge(badge): every red "!" in one look: 30 px glossy red circle, white ring + dark outer ring, tilted
	    sticker, heavy "!", pulsing; while it shows, the button's icon gives an "attention" wiggle every few seconds.
	  - Badge(btn, name, pos): a new polished badge. WatchBadges(root): polishes badges other scripts add later
	    (names Nouveau, SetBadge, QuestBadge).
	  - HudScale(size): size * screen scale (* 1.3 on phones), the same rule UIController uses for the HUD.
	  - EventTheme(color, dark): a StudUI button theme built from one colour (weather button).
]=]
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))

local H = {}

local RGB = Color3.fromRGB
H.HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
H.PRESS = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
H.RELEASE = TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
H.HOVER_SCALE = 1.06
H.PRESS_SCALE = 0.92
H.TILT = 6 -- extra icon tilt on hover (degrees)
H.TOUCH = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	or (game:GetService("RunService"):IsStudio() and game:GetService("ReplicatedStorage"):GetAttribute("DevForceTouch") == true) -- Studio touch test
H.TOUCH_BOOST = 1.3

local BADGE_NAMES = { Nouveau = true, SetBadge = true, QuestBadge = true }
-- children that stay put when the face sinks (badges, stickers, counters)
local FIXED = { Biseau = true, Face = true, Nouveau = true, SetBadge = true, QuestBadge = true, Sticker = true, Nombre = true,
	Etiquette = true, EnDirect = true, Soleil = true }

function H.HudScale(size: number): number
	local screen = Motion.ScreenScale()
	return size * screen * (if H.TOUCH and screen < 0.8 then H.TOUCH_BOOST else 1)
end

-- a button theme from one colour (lighter top, darker bottom), same luminance steps as the StudUI themes
function H.EventTheme(c: Color3, dark: Color3)
	local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	return {
		fond = ColorSequence.new({
			ColorSequenceKeypoint.new(0, c:Lerp(white, 0.55)),
			ColorSequenceKeypoint.new(0.45, c:Lerp(white, 0.12)),
			ColorSequenceKeypoint.new(1, c:Lerp(black, 0.18)),
		}),
		biseau = ColorSequence.new(c:Lerp(black, 0.55), c:Lerp(black, 0.7)),
		bord = dark, texte = dark, reflet = dark,
	}
end
-- between weather events: night-sky indigo (not purple: purple means Robux)
H.Themes = {
	sky = {
		fond = ColorSequence.new({
			ColorSequenceKeypoint.new(0, RGB(150, 170, 255)),
			ColorSequenceKeypoint.new(0.5, RGB(96, 112, 235)),
			ColorSequenceKeypoint.new(1, RGB(62, 70, 196)),
		}),
		biseau = ColorSequence.new(RGB(34, 36, 120), RGB(22, 22, 84)),
		bord = RGB(12, 12, 44), texte = RGB(14, 14, 50), reflet = RGB(14, 14, 50),
	},
}

---------------------------------------------------------------- hover / press / release
function H.BaseRot(icon: GuiObject): number
	local r = icon:GetAttribute("BaseRot")
	if type(r) ~= "number" then
		r = icon.Rotation
		icon:SetAttribute("BaseRot", r)
	end
	return r
end
local function baseOf(btn: Instance): number
	local b = btn:GetAttribute("BaseScale")
	return if type(b) == "number" then b else 1
end

function H.Bind(btn: GuiButton, opts)
	opts = opts or {}
	if btn:GetAttribute("HudBound") then
		if opts.onActivated then btn.Activated:Connect(opts.onActivated) end
		return
	end
	btn:SetAttribute("HudBound", true)
	local hover = opts.hover or H.HOVER_SCALE
	local sounds = opts.sounds
	local sc = btn:FindFirstChild("ButtonScale")
	if not (sc and sc:IsA("UIScale")) then
		sc = Instance.new("UIScale")
		sc.Name = "ButtonScale"
		sc.Parent = btn
	end
	sc.Scale = baseOf(btn)
	btn:GetAttributeChangedSignal("BaseScale"):Connect(function() sc.Scale = baseOf(btn) end)

	local face = btn:FindFirstChild("Face")
	local lip = btn:FindFirstChild("Biseau")
	-- the soft hover light on the face
	local glow
	if face then
		glow = Instance.new("Frame")
		glow.Name = "Survol"
		glow.BackgroundColor3 = Color3.new(1, 1, 1)
		glow.BackgroundTransparency = 1
		glow.BorderSizePixel = 0
		glow.Size = UDim2.fromScale(1, 1)
		glow.ZIndex = 7
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Transparency = NumberSequence.new(0.2, 1)
		g.Parent = glow
		glow.Parent = face
	end

	-- lip press: how far the face can sink = the lip's height minus 1 px
	local lipH = if lip and lip:IsA("GuiObject") then lip.Size.Y.Offset else 4
	local sink = math.max(2, lipH - 1)
	local bases = {} -- [GuiObject] = Position at rest (read when pressed, so other scripts may move them)
	local movers: { GuiObject } = {}
	local function collect()
		table.clear(movers)
		for _, c in btn:GetChildren() do
			if c:IsA("GuiObject") and not FIXED[c.Name] then table.insert(movers, c) end
		end
		if face then table.insert(movers, face) end
	end
	local lipBase = lip and { size = lip.Size, pos = lip.Position }
	-- the icon is looked up when needed (scripts may add or swap it after binding); its rest angle is kept in BaseRot
	local function iconOf(): (GuiObject?, number)
		local icon = btn:FindFirstChild("Icone")
		if not (icon and icon:IsA("GuiObject")) then return nil, 0 end
		return icon, H.BaseRot(icon)
	end

	local over, down = false, false
	local function tween(o, info, goal) TweenService:Create(o, info, goal):Play() end
	local function setDown(on: boolean)
		if on == down then return end
		down = on
		if on then
			collect()
			table.clear(bases)
			for _, m in movers do
				bases[m] = m.Position
				tween(m, H.PRESS, { Position = m.Position + UDim2.fromOffset(0, sink) })
			end
			if lip and lipBase then
				tween(lip, H.PRESS, { Size = UDim2.new(lipBase.size.X.Scale, lipBase.size.X.Offset, 0, lipH - sink),
					Position = lipBase.pos + UDim2.fromOffset(0, sink) })
			end
			tween(sc, H.PRESS, { Scale = baseOf(btn) * H.PRESS_SCALE })
		else
			for m, p in bases do tween(m, H.RELEASE, { Position = p }) end
			table.clear(bases)
			if lip and lipBase then tween(lip, H.RELEASE, { Size = lipBase.size, Position = lipBase.pos }) end
			tween(sc, H.RELEASE, { Scale = baseOf(btn) * (if over then hover else 1) })
		end
	end
	btn.MouseEnter:Connect(function()
		over = true
		Motion.Play(sounds, "Survol")
		tween(sc, H.HOVER, { Scale = baseOf(btn) * hover })
		if glow then tween(glow, H.HOVER, { BackgroundTransparency = 0.82 }) end
		local icon, rot = iconOf()
		if icon then tween(icon, H.RELEASE, { Rotation = rot - H.TILT }) end
	end)
	btn.MouseLeave:Connect(function()
		over = false
		setDown(false)
		tween(sc, H.HOVER, { Scale = baseOf(btn) })
		if glow then tween(glow, H.HOVER, { BackgroundTransparency = 1 }) end
		local icon, rot = iconOf()
		if icon then tween(icon, H.RELEASE, { Rotation = rot }) end
	end)
	btn.MouseButton1Down:Connect(function()
		Motion.Play(sounds, "Clic", 1)
		setDown(true)
	end)
	btn.MouseButton1Up:Connect(function() setDown(false) end)
	-- a touch that slides off the button never sends MouseButton1Up: let go anyway
	btn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			setDown(false)
			if H.TOUCH then over = false end
		end
	end)
	if opts.onActivated then btn.Activated:Connect(opts.onActivated) end
	return sc
end

---------------------------------------------------------------- badges
local polished = setmetatable({}, { __mode = "k" }) -- [badge] = its button
local function wiggle(icon: GuiObject)
	if icon:GetAttribute("Wiggling") then return end
	icon:SetAttribute("Wiggling", true)
	local r = H.BaseRot(icon)
	local seq = { r - 12, r + 9, r - 6, r + 3, r }
	for i, a in seq do
		task.delay((i - 1) * 0.08, function() TweenService:Create(icon, TweenInfo.new(0.08, Enum.EasingStyle.Sine), { Rotation = a }):Play() end)
	end
	task.delay(#seq * 0.08 + 0.05, function() icon:SetAttribute("Wiggling", nil) end)
end

function H.PolishBadge(badge: Frame)
	if not badge:IsA("Frame") or badge:GetAttribute("Poli") then return badge end
	badge:SetAttribute("Poli", true)
	badge.Size = UDim2.fromOffset(30, 30)
	badge.Rotation = 10
	-- dark outer ring (reads on any background) + a white ring just inside it (reads on any button colour)
	local st = badge:FindFirstChildOfClass("UIStroke")
	if st then st.Color = RGB(52, 4, 16); st.Thickness = 3; st.Transparency = 0 end
	local ring = Instance.new("Frame")
	ring.Name = "Anneau"
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.new(1, -2, 1, -2)
	ring.ZIndex = badge.ZIndex
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(1, 0)
	rc.Parent = ring
	local rs = Instance.new("UIStroke")
	rs.Color = Color3.new(1, 1, 1)
	rs.Thickness = 2
	rs.Transparency = 0.05
	rs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rs.Parent = ring
	ring.Parent = badge
	-- gloss in the top-left
	local gloss = Instance.new("Frame")
	gloss.Name = "Brillance"
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.45
	gloss.BorderSizePixel = 0
	gloss.Size = UDim2.fromScale(0.42, 0.26)
	gloss.Position = UDim2.fromScale(0.2, 0.14)
	gloss.Rotation = -20
	gloss.ZIndex = badge.ZIndex + 1
	local gc = Instance.new("UICorner")
	gc.CornerRadius = UDim.new(1, 0)
	gc.Parent = gloss
	gloss.Parent = badge
	local t = badge:FindFirstChildWhichIsA("TextLabel")
	if t then
		t.Text = "!"
		t.TextColor3 = Color3.new(1, 1, 1)
		t.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
		t.TextScaled = false
		t.TextSize = 23
		t.Size = UDim2.fromScale(1, 1)
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.new(0.5, 0, 0.5, -1)
		t.ZIndex = badge.ZIndex + 2
		local ts = t:FindFirstChildOfClass("UIStroke")
		if ts then ts.Color = RGB(70, 4, 18); ts.Thickness = 2.2 end
	end
	local pulse = badge:FindFirstChild("Pulse")
	if not (pulse and pulse:IsA("UIScale")) then
		pulse = Instance.new("UIScale")
		pulse.Name = "Pulse"
		pulse.Parent = badge
	end
	Motion.PulseScale(pulse, 0.12, 4)
	polished[badge] = badge.Parent
	return badge
end

function H.Badge(btn: GuiObject, name: string?, pos: UDim2?)
	local b = UI.NotifBadge(btn, { Name = name or "Nouveau", Position = pos or UDim2.new(1, -8, 0, 8), ZIndex = 30 })
	return H.PolishBadge(b)
end

function H.WatchBadges(root: Instance)
	local function consider(d: Instance)
		if d:IsA("Frame") and BADGE_NAMES[d.Name] then
			-- other scripts build theirs in one go: polish on the next frame, once the label exists
			task.defer(function() if d.Parent then H.PolishBadge(d) end end)
		end
	end
	for _, d in root:GetDescendants() do consider(d) end
	root.DescendantAdded:Connect(consider)
end

-- attention wiggle: a button with a visible badge shakes its icon every few seconds
task.spawn(function()
	while true do
		task.wait(3.2)
		for badge, btn in polished do
			if badge.Parent and badge.Visible and btn and btn:IsA("GuiObject") and btn.Visible then
				local icon = btn:FindFirstChild("Icone")
				if icon and icon:IsA("GuiObject") then wiggle(icon) end
			end
		end
	end
end)

return H
