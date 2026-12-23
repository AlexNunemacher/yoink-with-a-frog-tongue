--[[
	WeatherClient (StarterPlayer.StarterPlayerScripts, LocalScript) - v167, 2026-12-15
	Draws the weather events (WeatherConfig / WeatherService). The server owns the schedule and the buffs; this only
	reads the workspace attributes Weather, WeatherUntil, WeatherNext, WeatherNextAt.
	  - bottom-right HUD stud button (pg.HudEvent.Evenement.Meteo, 2026-12-16; was a flat pill): during an event
	    "RAIN  3:21" + its effect (WeatherConfig.EffectText) in the event's colour, otherwise only "NEXT: SNOW" +
	    "in 9:42" (indigo, no effect text). Tap it: a small card with the 4 events.
	  - the world EventBoard (Map.Shops.EventBoard) shows the same (the effect only while the event runs)
	  - a top banner when an event starts (Notify, priority: waits for catch / gym / unlock scenes) and a plain one
	    when it ends; a chat system line
	  - light effects around the camera only (a few particles, a faint tint and haze, a soft loop sound): rain streaks,
	    snowflakes, sand streaks + warm haze, flies buzzing round your frog. Fewer particles on phones / low graphics,
	    and all of it pauses while a scene owns the screen (Notify.Held(): catch tug + hatch, Lollipop Gym camera).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TextChatService = game:GetService("TextChatService")

local W = require(ReplicatedStorage:WaitForChild("WeatherConfig"))
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local Hud = require(ReplicatedStorage:WaitForChild("HudButtons")) -- 2026-12-16: the shared HUD button feel
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local RGB = Color3.fromRGB

local function now(): number return workspace:GetServerTimeNow() end
local function current(): string?
	local k = workspace:GetAttribute("Weather")
	if type(k) == "string" and W.Events[k] and (workspace:GetAttribute("WeatherUntil") or 0) > now() then return k end
	return nil
end
local function hex(c: Color3): string return "#" .. c:ToHex() end

local function lowGraphics(): boolean
	local ok, q = pcall(function() return UserSettings():GetService("UserGameSettings").SavedQualityLevel end)
	if ok and q ~= Enum.SavedQualitySetting.Automatic and q.Value <= 3 then return true end
	return false
end
local TOUCH = require(ReplicatedStorage:WaitForChild("UIResponsive")).IsTouch()
local function rateScale(): number
	return (if lowGraphics() then 0.4 else 1) * (if TOUCH then 0.6 else 1)
end

---------------------------------------------------------------- effects
local SOUNDS = {
	Rain = { "rbxassetid://9112852671", 0.22 }, -- Rain Continuous Drizzle 2 (ProSoundEffects)
	Snow = { "rbxassetid://9125742111", 0.08 }, -- airy wind (ProSoundEffects)
	Sandstorm = { "rbxassetid://9125742111", 0.16 },
	FlyStorm = { "rbxassetid://9112738526", 0.18 }, -- island air, dense insects + flies buzz (ProSoundEffects)
}
local SOFT = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local function rigPart(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.Parent = workspace
	return p
end
local function emitter(parent: Instance, props): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.LightEmission = 0
	e.LightInfluence = 1
	for k, v in props do (e :: any)[k] = v end
	e:SetAttribute("BaseRate", props.Rate or 10)
	e.Parent = parent
	return e
end
local NS, NR, CS = NumberSequence.new, NumberRange.new, ColorSequence.new

-- one rig per kind: { parts = { {part, follow = "sky"|"around"|"frog", offset} }, emitters = {}, tint, haze }
local rigs = {}
local function buildRig(kind: string)
	local r = { parts = {}, emitters = {} }
	local function add(part, follow, offset) table.insert(r.parts, { part = part, follow = follow, offset = offset }) end
	if kind == "Rain" then
		local sky = rigPart("WeatherRain", Vector3.new(110, 1, 110))
		add(sky, "sky", Vector3.new(0, 26, 0))
		table.insert(r.emitters, emitter(sky, {
			Texture = SOFT, Color = CS(RGB(200, 225, 255)), Transparency = NS({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.7) }),
			Size = NS(0.09), Squash = NS(3), Orientation = Enum.ParticleOrientation.VelocityParallel,
			EmissionDirection = Enum.NormalId.Bottom, Speed = NR(70, 85), Lifetime = NR(0.55, 0.75),
			Acceleration = Vector3.new(4, -20, 2), Rate = 140, LightEmission = 0.2,
		}))
		r.tint = { Brightness = -0.03, Saturation = -0.12, TintColor = RGB(232, 240, 255) }
		r.haze = { Haze = 1.4, Color = RGB(190, 205, 225) }
	elseif kind == "Snow" then
		local sky = rigPart("WeatherSnow", Vector3.new(120, 1, 120))
		add(sky, "sky", Vector3.new(0, 20, 0))
		table.insert(r.emitters, emitter(sky, {
			Texture = SPARK, Color = CS(RGB(255, 255, 255)), Transparency = NS({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.15), NumberSequenceKeypoint.new(0.85, 0.25), NumberSequenceKeypoint.new(1, 1) }),
			Size = NS({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.3) }), EmissionDirection = Enum.NormalId.Bottom,
			Speed = NR(5, 8), Lifetime = NR(5, 7), Acceleration = Vector3.new(1.4, 0, 0.6), RotSpeed = NR(-60, 60),
			Rotation = NR(0, 360), Rate = 70, SpreadAngle = Vector2.new(15, 15), LightEmission = 0.3,
		}))
		r.tint = { Brightness = 0.02, Saturation = -0.1, TintColor = RGB(244, 249, 255) }
		r.haze = { Haze = 1.6, Color = RGB(235, 242, 250) }
	elseif kind == "Sandstorm" then
		local box = rigPart("WeatherSand", Vector3.new(90, 26, 90))
		add(box, "around", Vector3.new(0, 4, 0))
		table.insert(r.emitters, emitter(box, { -- streaks blowing past
			Texture = SOFT, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Color = CS(RGB(235, 190, 120)), Transparency = NS({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.55), NumberSequenceKeypoint.new(0.8, 0.6), NumberSequenceKeypoint.new(1, 1) }),
			Size = NS(0.12), Squash = NS(3), Orientation = Enum.ParticleOrientation.VelocityParallel,
			EmissionDirection = Enum.NormalId.Right, Speed = NR(38, 50), SpreadAngle = Vector2.new(6, 4), Lifetime = NR(1.2, 1.8),
			Rate = 110,
		}))
		table.insert(r.emitters, emitter(box, { -- faint dust puffs
			Texture = SOFT, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Color = CS(RGB(225, 180, 120)), Transparency = NS({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.88), NumberSequenceKeypoint.new(0.7, 0.9), NumberSequenceKeypoint.new(1, 1) }),
			Size = NS({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 14) }),
			EmissionDirection = Enum.NormalId.Right, Speed = NR(14, 20), Lifetime = NR(3.5, 5), Rotation = NR(0, 360), RotSpeed = NR(-20, 20),
			Rate = 7,
		}))
		r.tint = { Brightness = 0, Saturation = -0.06, TintColor = RGB(255, 236, 205) }
		r.haze = { Haze = 2.2, Color = RGB(225, 185, 130) }
	elseif kind == "FlyStorm" then
		local around = rigPart("WeatherFlies", Vector3.new(46, 12, 46))
		add(around, "frog", Vector3.new(0, 3, 0))
		table.insert(r.emitters, emitter(around, { -- flies darting about
			Texture = W.Events.FlyStorm.Icon, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Color = CS(RGB(255, 255, 255)), Transparency = NS({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
			Size = NS(0.75), Speed = NR(4, 9), SpreadAngle = Vector2.new(180, 180), Lifetime = NR(1.2, 2.2),
			Rotation = NR(0, 360), RotSpeed = NR(-200, 200), Drag = 1.5, Rate = 16,
		}))
		table.insert(r.emitters, emitter(around, { -- far-off specks of the swarm
			Texture = SPARK, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Color = CS(RGB(30, 34, 24)), Transparency = NS({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) }),
			Size = NS(0.16), Speed = NR(6, 12), SpreadAngle = Vector2.new(180, 180), Lifetime = NR(0.8, 1.4), Rate = 40,
		}))
		r.tint = { Brightness = 0, Saturation = 0.04, TintColor = RGB(246, 255, 236) }
	end
	local s = SOUNDS[kind]
	if s then
		local snd = Instance.new("Sound")
		snd.Name = "Weather" .. kind
		snd.SoundId = s[1]
		snd.Looped = true
		snd.Volume = 0
		snd:SetAttribute("BaseVolume", s[2])
		snd.Parent = SoundService
		r.sound = snd
	end
	for _, p in r.parts do p.part.Parent = nil end -- only in the world while the event runs
	rigs[kind] = r
	return r
end

-- shared tint (our own ColorCorrection, nothing else touches it) and a gentle Atmosphere haze (restored after)
local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "WeatherTint"
tint.Parent = Lighting
local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
local atmo0 = atmo and { Haze = atmo.Haze, Color = atmo.Color }
local function fadeTo(r)
	local info = TweenInfo.new(4, Enum.EasingStyle.Sine)
	local t = (r and r.tint) or { Brightness = 0, Saturation = 0, TintColor = RGB(255, 255, 255) }
	TweenService:Create(tint, info, t):Play()
	if atmo and atmo0 then
		local h = r and r.haze
		TweenService:Create(atmo, info, {
			Haze = if h then math.max(atmo0.Haze, h.Haze) else atmo0.Haze,
			Color = if h then atmo0.Color:Lerp(h.Color, 0.6) else atmo0.Color,
		}):Play()
	end
end

local active -- kind drawn now
local paused = false
local function setEmitting(r, on: boolean)
	local sc = rateScale()
	for _, e in r.emitters do
		e.Rate = (e:GetAttribute("BaseRate") or 10) * sc
		e.Enabled = on
	end
	if r.sound then
		if on and not r.sound.IsPlaying then r.sound:Play() end
		TweenService:Create(r.sound, TweenInfo.new(if on then 3 else 1.5), { Volume = if on then r.sound:GetAttribute("BaseVolume") else 0 }):Play()
	end
end
local function startFx(kind: string?)
	if kind == active then return end
	if active then
		local old = rigs[active]
		setEmitting(old, false)
		local parts, snd = old.parts, old.sound
		task.delay(3, function()
			if active == nil or rigs[active] ~= old then
				for _, p in parts do p.part.Parent = nil end
				if snd and snd.Volume < 0.01 then snd:Stop() end
			end
		end)
	end
	active = kind
	local r = kind and (rigs[kind] or buildRig(kind))
	if r then
		for _, p in r.parts do p.part.Parent = workspace end
		setEmitting(r, not paused)
	end
	fadeTo(r)
end

-- follow the camera / frog; pause while a scene owns the screen
RunService.RenderStepped:Connect(function()
	local r = active and rigs[active]
	if not r then return end
	local held = Notify.Held()
	if held ~= paused then
		paused = held
		setEmitting(r, not held)
	end
	local cam = camera.CFrame.Position
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	for _, p in r.parts do
		local base = if p.follow == "frog" and root then root.Position else cam
		local cf = CFrame.new(base + p.offset)
		if p.follow == "around" then cf *= CFrame.Angles(0, math.rad(25), 0) end -- the wind blows a bit off-axis
		p.part.CFrame = cf
	end
end)

---------------------------------------------------------------- banner (start) + plain banner (end)
-- 2026-12-16 (UI audit): like RareCatchClient, the gui keeps clear of the Roblox top bar and notches (it ignored the
-- top bar, so at 1024x768, on tablets and phones the banner and its WEATHER! tag started in the top bar row)
local bannerGui = UI.ScreenGui("WeatherBanner", 44, { Parent = pg, Menu = false, IgnoreGuiInset = false,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets })
local bscale = Instance.new("UIScale")
bscale.Name = "WindowScale"
bscale.Parent = bannerGui
local function rescale()
	local v = camera.ViewportSize
	bscale.Scale = math.clamp(math.min(v.X / 1050, v.Y / 620), 0.52, 1.18)
end
rescale()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local function sfx(name: string)
	local ok, S = pcall(require, ReplicatedStorage:FindFirstChild("FrogSounds"))
	if ok and S then pcall(S.Play, name) end
end
local function chat(text: string)
	if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then return end
	local channels = TextChatService:FindFirstChild("TextChannels")
	local sys = channels and channels:FindFirstChild("RBXSystem")
	if sys then pcall(function() (sys :: TextChannel):DisplaySystemMessage(text) end) end
end

local BW, BH, STAY = 600, 104, 5.5
local function showBanner(kind: string)
	local e = W.Events[kind]
	if current() ~= kind then return 0 end -- it already ended while waiting
	local old = bannerGui:FindFirstChild("Banner")
	if old then old:Destroy() end
	local root = Instance.new("Frame")
	root.Name = "Banner"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0, 24) -- under the top bar now (was 70 from the screen top): the WEATHER! tag pokes 18 above
	root.Size = UDim2.fromOffset(BW, BH)
	root.Parent = bannerGui
	-- 2026-12-22: phones: under the top rows, between the menu and YOINK (UIResponsive.BannerArea)
	local full = 1
	local area = require(ReplicatedStorage:WaitForChild("UIResponsive")).BannerArea()
	if area then
		full = math.min(1, area.Width / (BW * bscale.Scale))
		root.Position = UDim2.fromOffset((area.Min.X + area.Max.X) / 2 / bscale.Scale, area.Min.Y / bscale.Scale + 18 * full)
	end
	local pop = Instance.new("UIScale")
	pop.Scale = 0.55
	pop.Parent = root
	local body = UI.InsetBox(root, { Name = "Corps", Size = UDim2.fromOffset(BW, BH), Transparency = 0.12, ZIndex = 2 })
	local edge = body:FindFirstChildOfClass("UIStroke")
	if edge then edge.Color = e.Color:Lerp(RGB(0, 0, 0), 0.35); edge.Thickness = 3.5 end
	local wash = Instance.new("Frame")
	wash.Name = "Lueur"
	wash.BorderSizePixel = 0
	wash.BackgroundColor3 = e.Color
	wash.Size = UDim2.fromScale(1, 1)
	wash.ZIndex = 2
	UI.Corner(wash, 6)
	local wg = Instance.new("UIGradient")
	wg.Transparency = NS({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.6, 0.92), NumberSequenceKeypoint.new(1, 1) })
	wg.Parent = wash
	wash.Parent = body
	local left = workspace:GetAttribute("WeatherUntil") - now()
	UI.ShadowText(body, e.Title, { Size = UDim2.fromOffset(BW - 150, 44), Position = UDim2.fromOffset(122, 40), AnchorPoint = Vector2.new(0, 0.5),
		AlignX = Enum.TextXAlignment.Left, Max = 38, Color = e.Color:Lerp(RGB(255, 255, 255), 0.55), Stroke = e.Dark, Thickness = 3.2, ZIndex = 8 })
	UI.Text(body, e.Buff .. '  <font color="#FFD23F">' .. W.Clock(left) .. "</font>", { Size = UDim2.fromOffset(BW - 150, 28), Position = UDim2.fromOffset(122, 78),
		AnchorPoint = Vector2.new(0, 0.5), AlignX = Enum.TextXAlignment.Left, Max = 24, Rich = true, Stroke = RGB(14, 10, 24), Thickness = 2.4, ZIndex = 8 })
	local sun = UI.Sunburst(body, 150, { Position = UDim2.fromOffset(62, 52), Transparency = 0.4, ZIndex = 3, Color = e.Color })
	Motion.Spin(sun, 40)
	local icon = UI.Image(body, e.Icon, { Name = "Icone", Size = UDim2.fromOffset(92, 92), Position = UDim2.fromOffset(60, 46), Rotation = -10, ZIndex = 9 })
	Motion.Sway(icon, 6, 1.4)
	local tag = UI.StudPanel(root, { Name = "Meteo", Size = UDim2.fromOffset(150, 36), Position = UDim2.fromOffset(BW - 170, -18),
		Gradient = ColorSequence.new(e.Color:Lerp(RGB(255, 255, 255), 0.35), e.Color), Rotation = 90, ZIndex = 10 })
	tag.Rotation = 4
	UI.ShadowText(tag, "WEATHER!", { Size = UDim2.fromScale(1, 1), TextSize = 24, Stroke = e.Dark, Thickness = 3, ZIndex = 12 })
	TweenService:Create(pop, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
	sfx("Unlock")
	task.delay(STAY, function()
		if not root.Parent then return end
		Motion.StopIdle(icon); Motion.StopIdle(sun)
		TweenService:Create(pop, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(0.22, function() if root.Parent then root:Destroy() end end)
	end)
	return STAY + 0.25
end

---------------------------------------------------------------- HUD weather button + world board
-- 2026-12-16 (owner: "make the pond and the next weather thing be the same style as all the other buttons ... have
-- the next weather thing also show what is the effect of the weather, and when the weather is ongoing, have it show
-- the effect of the weather, not before it happens"): the old flat pill (HudEvent.Evenement.Panneau, kept hidden) is
-- now a StudUI stud button with the HudButtons feel (hover, lip press, bounce).
--   before an event: indigo sky theme, the next event's icon, "NEXT: RAIN" + "in 9:46" (no effect text)
--   during an event: the event's colour, "RAIN  4:58" + its effect (WeatherConfig.EffectText: "x1.5 MUTATIONS, x3 WATER
--   MUTATIONS"), a spinning sunburst behind the icon and a LIVE! sticker
-- Tap: the Weather card. The world EventBoard follows the same rule (effect only while it runs).
local hud = pg:WaitForChild("HudEvent")
hud.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- clear of the Roblox top bar and notches (UIController moves it top-right on phones)
local holder = hud:WaitForChild("Evenement")
local oldPanel = holder:FindFirstChild("Panneau")
if oldPanel then oldPanel.Visible = false end
local BTN_W, BTN_H = 270, 84
holder.Size = UDim2.fromOffset(BTN_W, BTN_H)
local meteo = UI.Button(holder, { Name = "Meteo", Theme = Hud.Themes.sky, Size = Vector2.new(BTN_W, BTN_H),
	Position = UDim2.fromScale(0.5, 0.5), Icon = W.Events.Rain.Icon, IconSize = 0.86, ZIndex = 2 })
local icone = meteo:FindFirstChild("Icone") :: ImageLabel
local sun = UI.Sunburst(meteo, 118, { Position = icone.Position, Transparency = 1, ZIndex = 3 })
Motion.Spin(sun, 30)
-- text column right of the icon (StudUI "Left" layout: text from 1.05 x height to the right edge)
local TX = math.floor(BTN_H * 1.05)
local TW = BTN_W - 10 - TX
local titre = UI.ShadowText(meteo, "", { Font = "Gotham", Size = UDim2.fromOffset(TW, 30), Position = UDim2.fromOffset(TX + TW / 2, 24),
	Max = 26, Rich = true, Stroke = Hud.Themes.sky.texte, Thickness = 3, ZIndex = 10 })
local sous = UI.Text(meteo, "", { Name = "Sous", Font = "Gotham", Size = UDim2.fromOffset(TW, 34), Position = UDim2.fromOffset(TX + TW / 2, 56),
	Max = 19, Rich = true, Stroke = Hud.Themes.sky.texte, Thickness = 2.4, ZIndex = 10 })
sous.TextWrapped = true
local live = UI.StudPanel(meteo, { Name = "EnDirect", Size = UDim2.fromOffset(64, 26), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, -18, 0, 2), Gradient = ColorSequence.new(RGB(255, 236, 120), RGB(255, 170, 30)), ZIndex = 14 })
live.Rotation = 8
live.Visible = false
UI.ShadowText(live, "LIVE!", { Font = "Gotham", Size = UDim2.fromScale(1, 1), TextSize = 17, Stroke = RGB(70, 34, 0), Thickness = 2.4, ZIndex = 16 })
local ombre = meteo:FindFirstChild("Ombre")

local faces = {}
task.spawn(function()
	local board = workspace:WaitForChild("Map"):WaitForChild("Shops"):WaitForChild("EventBoard", 30)
	board = board and board:WaitForChild("Board", 10)
	if not board then return end
	for _, f in board:GetChildren() do
		if f:FindFirstChild("Titre") then table.insert(faces, f) end
	end
end)

local function setLabel(l: Instance?, text: string)
	if l and l:IsA("TextLabel") and l.Text ~= text then l.Text = text end
end
local lastLook
local PHONE = require(ReplicatedStorage:WaitForChild("UIResponsive")).IsPhone()
local function paintHud()
	local k = current()
	local nextKind = workspace:GetAttribute("WeatherNext")
	local ne = type(nextKind) == "string" and W.Events[nextKind]
	local e = k and W.Events[k] or ne
	local t, s, board1, board2, board3
	if k then
		local left = (workspace:GetAttribute("WeatherUntil") or 0) - now()
		t = W.Events[k].Name .. '  <font color="#FFE14A">' .. W.Clock(left) .. "</font>"
		s = W.EffectText(k)
		board1, board2, board3 = W.Events[k].Name .. " NOW!", W.EffectText(k), W.Clock(left) .. " left"
	elseif ne then
		local at = (workspace:GetAttribute("WeatherNextAt") or 0) - now()
		t = "NEXT: " .. ne.Name
		s = 'in <font color="#FFE14A">' .. W.Clock(at) .. "</font>"
		board1, board2, board3 = "NEXT: " .. ne.Name, "Weather coming soon!", "in " .. W.Clock(at)
	else
		return
	end
	if PHONE then -- 2026-12-23: the button is smaller: no effect text while a weather runs (tap it for the card)
		if k then s = "" end
		local y = if k then BTN_H / 2 - 2 else 24
		titre.Position = UDim2.fromOffset(TX + TW / 2, y)
		if ombre then ombre.Position = UDim2.fromOffset(TX + TW / 2, y + 2) end
	end
	setLabel(titre, t)
	setLabel(ombre, (t:gsub("<[^>]+>", "")))
	setLabel(sous, s)
	local look = (k or "") .. "|" .. (if e then e.Icon else "")
	if look ~= lastLook then
		lastLook = look
		if e then icone.Image = e.Icon end
		local th = if k and e then Hud.EventTheme(e.Color, e.Dark) else Hud.Themes.sky
		UI.Recolor(meteo, th)
		local ss = sous:FindFirstChildOfClass("UIStroke")
		if ss then ss.Color = th.texte end
		sous.TextSize = if k then 16 else 20
		local c = sous:FindFirstChildOfClass("UITextSizeConstraint")
		if c then c.MaxTextSize = if k then 17 else 21 end
		live.Visible = k ~= nil
		sun.ImageTransparency = if k then 0.45 else 1
		if k and e then sun.ImageColor3 = e.Color:Lerp(Color3.new(1, 1, 1), 0.5) end
	end
	for _, f in faces do
		local ft = f:FindFirstChild("Titre")
		setLabel(ft, "     " .. board1) -- the leading spaces leave room for the icon (EmojiIcons' _EmojiL)
		local img = ft and ft:FindFirstChild("_EmojiL")
		if img and e and img:IsA("ImageLabel") then img.Image = e.Icon end
		setLabel(f:FindFirstChild("Sous"), board2)
		setLabel(f:FindFirstChild("Temps"), board3)
	end
end

---------------------------------------------------------------- info card (tap the pill)
local infoGui = UI.ScreenGui("MenuWeather", 12, { Parent = pg })
local win = UI.Window(infoGui, { Size = Vector2.new(560, 420), Title = "Weather", Header = "blue", Icon = W.Events.Rain.Icon })
Motion.CreateSounds(infoGui.Sons)
local rows = {}
for i, kind in W.ORDER do
	local e = W.Events[kind]
	local row = UI.InsetBox(win.Corps, { Name = kind, Size = UDim2.fromOffset(520, 62), Position = UDim2.fromOffset(18, 14 + (i - 1) * 70), Transparency = 0.25, ZIndex = 3 })
	UI.Image(row, e.Icon, { Size = UDim2.fromOffset(54, 54), Position = UDim2.fromOffset(36, 31), Rotation = -8, ZIndex = 6 })
	UI.ShadowText(row, e.Name, { Size = UDim2.fromOffset(200, 30), Position = UDim2.fromOffset(74, 20), AnchorPoint = Vector2.new(0, 0.5),
		AlignX = Enum.TextXAlignment.Left, Max = 26, Color = e.Color:Lerp(RGB(255, 255, 255), 0.4), Stroke = e.Dark, Thickness = 2.6, ZIndex = 6 })
	UI.Text(row, e.Buff, { Size = UDim2.fromOffset(420, 24), Position = UDim2.fromOffset(74, 45), AnchorPoint = Vector2.new(0, 0.5),
		AlignX = Enum.TextXAlignment.Left, Max = 19, Font = "Bold", ZIndex = 6 })
	local tag = UI.Text(row, "", { Name = "Etat", Size = UDim2.fromOffset(120, 26), Position = UDim2.fromOffset(508, 20), AnchorPoint = Vector2.new(1, 0.5),
		AlignX = Enum.TextXAlignment.Right, Max = 22, Color = RGB(255, 210, 63), Stroke = RGB(40, 24, 0), ZIndex = 7 })
	rows[kind] = tag
end
UI.Text(win.Corps, "A new weather every 15 minutes, for 5 minutes. Each one has a 1 in 4 chance. Everyone in the server gets the buff.",
	{ Size = UDim2.fromOffset(520, 40), Position = UDim2.fromOffset(18, 298), AnchorPoint = Vector2.zero, Max = 18, Font = "Bold", ZIndex = 6 })
local menu = Motion.Window(infoGui, win.Fenetre)
local function paintCard()
	local k = current()
	local nk = workspace:GetAttribute("WeatherNext")
	for kind, tag in rows do
		tag.Text = if kind == k then "NOW!" elseif kind == nk then "NEXT" else ""
	end
end

local function openCard()
	paintCard()
	menu.Toggle()
end
Hud.Bind(meteo, { sounds = infoGui:FindFirstChild("Sons"), onActivated = openCard })
require(ReplicatedStorage:WaitForChild("UIResponsive")).MinTap(meteo, openCard) -- 2026-12-23: smaller on phones, still 44 px to tap

---------------------------------------------------------------- start / end
local shown = nil -- the kind we last announced
local function onWeather()
	local k = current()
	startFx(k)
	if k == shown then return end
	local was = shown
	shown = k
	-- 2026-12-17 playtest (Kid, Normal Player): a "SNOW" banner in a new player's first minute, over Grandpa's
	-- tutorial. While the tutorial runs (data.Tutorial < 8) no start / end banner and no chat line; the weather
	-- itself, its effects and the HUD button still run.
	local snap = ClientData.Get()
	if (snap and snap.Tutorial or 8) < 8 then
		paintCard()
		return
	end
	if was and W.Events[was] then
		local ne = W.Events[workspace:GetAttribute("WeatherNext") or ""]
		local tail = if ne then " Next: " .. ne.Name .. " in " .. W.Clock((workspace:GetAttribute("WeatherNextAt") or 0) - now()) else ""
		Notify.Push(W.Events[was].Ended .. tail, W.Events[was].Color)
	end
	if k then
		local e = W.Events[k]
		Notify.PushShow(function() return showBanner(k) end, "Weather:" .. k .. ":" .. tostring(workspace:GetAttribute("WeatherUntil")), { priority = true })
		chat('<font color="' .. hex(e.Color) .. '"><b>[WEATHER]</b></font> ' .. e.Title .. " " .. e.Buff .. " for 5 minutes.")
	end
	paintCard()
end
workspace:GetAttributeChangedSignal("Weather"):Connect(onWeather)
task.defer(onWeather)

task.spawn(function()
	while true do
		paintHud()
		if active and not current() then onWeather() end -- ended without an attribute change (clock)
		task.wait(0.5)
	end
end)
