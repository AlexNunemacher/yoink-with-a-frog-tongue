--[[
	CatchCinema (ReplicatedStorage.CatchCinema, ModuleScript, client only, used by YoinkClient)
	Phase 10: catching something is a big deal.
	  BeginTug(info, target) : black letterbox bars slide in, the camera locks on your frog and what you grabbed,
	                           the HUD hides; the top bar shows your luck ("🍀 Luck x2 🍀") and what it is
	                           ("UNCOMMON · 1 in 7"). info = the Yoink remote's result.
	  Shake()                : a little camera kick on every pull
	  EndTug(won, catch)     : lost -> back to normal. Won: EVERY catch (bug, power-up, critter) hatches
	                           from a 3D voxel egg in its colours (EggModels): the camera locks and zooms out, the egg
	                           shakes, flashes and grows once per size tier (+1 for a mutation), then
	                           poofs into the real 3D model with its name, odds and what it gives. "CLICK TO CONTINUE".
	  Busy() : true while the cinematic owns the screen (YoinkClient doesn't fire then); v164: also while another
           scene holds it (Hold(key, on)); State() -> { hatch, tug, focus } for scenes that wait their turn
	Style from the references (References/Snipe For Animals 22-29): letterbox, chunky white outlined text,
	green luck header with clovers, spinning dice with a swoosh, egg with "[1 in 100]" and the size under it.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView")) -- v163k: blockers fade during the tug camera
-- 2026-12-15: every local hide/fade goes through LocalHide (one owner per part, so nothing stays invisible after the
-- scene), and pop-up messages wait in Notify's queue while a catch or the gym camera owns the screen
local LocalHide = require(ReplicatedStorage:WaitForChild("LocalHide"))
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))

local CatchCinema = {}

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local OUTLINE = Color3.fromRGB(18, 18, 26)
local LUCK_GREEN = Color3.fromRGB(110, 235, 80)
local BAR = 0.11 -- letterbox bar height (screen share)
local tugOn = false -- a tug is on screen
local busy = false -- a win cinematic owns the screen

---------------------------------------------------------------- building blocks
local gui = Instance.new("ScreenGui")
gui.Name = "CatchCinema"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 40
gui.Enabled = false
gui.Parent = pg

local function frame(parent, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do f[k] = v end
	f.Parent = parent
	return f
end
local function text(parent, size: number, color: Color3?, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = size
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Size = UDim2.fromOffset(900, size * 1.3)
	t.RichText = true
	local s = Instance.new("UIStroke")
	s.Color = OUTLINE
	s.Thickness = math.max(2, size / 11)
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = t
	if size > 100 then -- Roblox caps TextSize at 100: big emoji scale to their box instead
		t.TextScaled = true
		t.Size = UDim2.fromOffset(size * 1.3, size * 1.15)
	end
	for k, v in props or {} do t[k] = v end
	t.Parent = parent
	return t
end

local top = frame(gui, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, -BAR), ZIndex = 5 })
local bottom = frame(gui, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, 1), ZIndex = 5 })
local dim = frame(gui, { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 })
local stage = frame(gui, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
local stageScale = Instance.new("UIScale")
stageScale.Parent = stage

-- tug header (lives in/under the top bar)
local luckLabel = text(gui, 46, LUCK_GREEN, { Position = UDim2.new(0.5, 0, BAR, 34), ZIndex = 6, Visible = false })
local tierLabel = text(gui, 30, nil, { Position = UDim2.new(0.5, 0, BAR, 82), ZIndex = 6, Visible = false })
local continueLabel = text(bottom, 30, Color3.fromRGB(200, 200, 200), { Position = UDim2.fromScale(0.5, 0.5), Text = "CLICK TO CONTINUE", Visible = false, ZIndex = 6 })

local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", c.R * 255, c.G * 255, c.B * 255)
end
local function rarityColor(r: string?): Color3
	return Config.RARITY_COLORS[r or "Common"] or Color3.new(1, 1, 1)
end
local function oneInText(n: number?): string
	if not n or n <= 1 then return "" end
	return "1 in " .. Econ.Short(math.floor(n))
end
local function rateText(rate: number?): string
	rate = tonumber(rate) or 0
	return "+" .. (if rate < 10 then string.format("%.1f", rate) else Econ.Short(rate)) .. " coins/s"
end
local function screenScale(): number
	local v = camera.ViewportSize
	return math.clamp(math.min(v.X / 1280, v.Y / 720), 0.5, 1.2)
end

---------------------------------------------------------------- HUD + camera lock
-- session 30b: while you're locked in (catching, training) EVERYTHING else hides: the HUD buttons, the
-- 🏠 POND button, buff pills, and the big floating labels in the world (FREE! chest, shop names...).
local hidden = {}
-- 2026-12-16: GrappleUI stays (SceneDeclutter hides the HUD through Focus during a grapple; the ring must show)
local KEEP = { CatchCinema = true, GymTraining = true, Popups = true, Freecam = true, PortalPicker = false, GrappleUI = true }
local function hideHud(keepTug: boolean)
	if #hidden > 0 then
		-- already hidden (training -> a catch): only the tug meter may need to go
		if not keepTug then
			local tm = pg:FindFirstChild("TugMeter")
			if tm and tm.Enabled then tm.Enabled = false; table.insert(hidden, tm) end
		end
		return
	end
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] and not (keepTug and g.Name == "TugMeter") then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	-- the Popups gui keeps its banners; only the POND button goes
	local pop = pg:FindFirstChild("Popups")
	local home = pop and pop:FindFirstChild("TeleportPond")
	if home and home.Visible then home.Visible = false; table.insert(hidden, home) end
	-- floating labels in the world (not the critters/bugs or players)
	local yo = workspace:FindFirstChild("Yoinkables")
	for _, b in workspace:GetDescendants() do
		if b:IsA("BillboardGui") and b.Enabled and not (yo and b:IsDescendantOf(yo)) then
			local model = b:FindFirstAncestorWhichIsA("Model")
			if not (model and game:GetService("Players"):GetPlayerFromCharacter(model)) then
				b.Enabled = false
				table.insert(hidden, b)
			end
		end
	end
	for _, b in pg:GetChildren() do -- billboards some scripts parent to PlayerGui (gate signs)
		if b:IsA("BillboardGui") and b.Enabled then b.Enabled = false; table.insert(hidden, b) end
	end
end
local function showHud()
	for _, g in hidden do
		if g:IsA("GuiObject") then g.Visible = true else g.Enabled = true end
	end
	table.clear(hidden)
end
-- TrainingUI (the Strength Pad) uses the same clean screen
local focusCount = 0
function CatchCinema.Focus(on: boolean)
	if on then
		focusCount += 1
		hideHud(true)
	else
		focusCount = math.max(0, focusCount - 1)
		if focusCount == 0 and not tugOn then showHud() end
	end
	Notify.SetHold("Gym", focusCount > 0) -- messages wait until you LEAVE the gym camera
end

local camConn, camGoal
local savedFov, savedOffset -- the camera before the lock (offset from the frog), put back after
local targetPos: Vector3? = nil
local shake = 0
local function lockCamera(getTarget)
	if camConn then camConn:Disconnect() end
	savedFov = savedFov or camera.FieldOfView
	local r0 = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if r0 and not savedOffset then savedOffset = CFrame.new(r0.Position):ToObjectSpace(camera.CFrame) end
	camera.CameraType = Enum.CameraType.Scriptable
	TweenService:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { FieldOfView = 55 }):Play()
	camConn = RunService.RenderStepped:Connect(function(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local a = root.Position + Vector3.new(0, 1.5, 0)
		local b = getTarget() or targetPos or (a + root.CFrame.LookVector * 6)
		targetPos = b
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local dir = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
		local side = dir:Cross(Vector3.yAxis)
		local dist = math.min(flat.Magnitude, 40)
		-- level shot from behind the shoulder at the height between you and the target, so flying bugs
		-- above you don't tip the camera down at the ground (or up at the sky)
		local focus = a:Lerp(b, 0.55)
		local eyeY = math.clamp(focus.Y, a.Y, a.Y + 6) + 1.5
		local back = a - dir * (7 + dist * 0.2) + side * (3.5 + dist * 0.12)
		local pos = Vector3.new(back.X, eyeY, back.Z)
		-- 2026-12-15b (owner: "it's able to clip the camera into the pond walls"): the camera never sits inside the
		-- ground, a cliff or a slab too big to fade (pulled in toward the shot, quickly); smaller walls fade (ClearView)
		local safe = ClearView.SafeCamera(focus, pos)
		local pulled = (safe - pos).Magnitude > 0.3
		pos = safe
		camGoal = CFrame.lookAt(pos, Vector3.new(focus.X, math.clamp(focus.Y, eyeY - 4, eyeY + 4), focus.Z))
		local k = 1 - math.exp(-dt * (if pulled then 16 else 7))
		local cf = camera.CFrame:Lerp(camGoal, k)
		if shake > 0 then
			shake = math.max(0, shake - dt * 4)
			cf *= CFrame.Angles((math.random() - 0.5) * shake * 0.05, (math.random() - 0.5) * shake * 0.05, 0)
		end
		camera.CFrame = cf
	end)
	-- v163k (owner: "make other objects in the way of animations transparent and return them to normal after"):
	-- trees, rails and signs between the camera and your frog / what you grabbed fade until the camera lets go
	-- 2026-12-15b: a sweep (opts.sweep) also fades walls the rays can't see (pond rims, cliff columns, Garden walls,
	-- CanQuery-off meshes) and whatever the camera is inside, along the lines to your frog, the critter and between,
	-- through the coil, the pull into your mouth and until the hatch takes over
	ClearView.Start("tug", function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local list = {}
		local a = root and root.Position + Vector3.new(0, 1.5, 0)
		if a then
			table.insert(list, a)
			table.insert(list, root.Position - Vector3.new(0, 1, 0))
		end
		if targetPos then
			table.insert(list, targetPos)
			if a then table.insert(list, a:Lerp(targetPos, 0.5)) end
		end
		return list
	end, nil, { amount = 0.85, sweep = true })
end
local function unlockCamera()
	ClearView.Stop("tug")
	if camConn then camConn:Disconnect(); camConn = nil end
	local r0 = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if r0 and savedOffset and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CFrame = CFrame.new(r0.Position) * savedOffset -- same angle as before the catch
	end
	savedOffset = nil
	camera.CameraType = Enum.CameraType.Custom
	if savedFov then
		TweenService:Create(camera, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { FieldOfView = savedFov }):Play()
		savedFov = nil
	end
	targetPos = nil
end

local function barsIn()
	gui.Enabled = true
	TweenService:Create(top, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, 0) }):Play()
	TweenService:Create(bottom, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, 1 - BAR) }):Play()
end
local function barsOut()
	TweenService:Create(top, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, -BAR) }):Play()
	TweenService:Create(bottom, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(0, 1) }):Play()
	task.delay(0.32, function()
		if not CatchCinema.Busy() and not tugOn then gui.Enabled = false end
	end)
end

---------------------------------------------------------------- tug
-- v164: other client scenes (LockedIslands' island unlock show) can hold the screen too: Busy() stays true while
-- they do, so no yoink starts and the gym camera doesn't grab the camera back. State() lets them wait for us.
local holds = {}
function CatchCinema.Hold(key: string, on: boolean)
	holds[key] = if on then true else nil
	Notify.SetHold("Scene:" .. key, on) -- 2026-12-15: pop-up messages wait for these scenes too
end
function CatchCinema.Busy(): boolean
	return busy or next(holds) ~= nil
end
function CatchCinema.State()
	return { hatch = busy, tug = tugOn, focus = focusCount }
end

function CatchCinema.BeginTug(info, target: Instance?)
	tugOn = true
	Notify.SetHold("Catch", true) -- 2026-12-15: messages wait until the tug / hatch is over
	-- v162s: the tug is the game's tense moment: MusicClient swaps to the tension cue while it lasts
	game:GetService("SoundService"):SetAttribute("MusicMood", "Tense")
	hideHud(true)
	barsIn()
	lockCamera(function()
		if target and target.Parent then return (target :: Model):GetPivot().Position end
		return nil
	end)
	-- luck indicator + rarity tier of what you grabbed
	local luck = tonumber(info.luck) or 1
	luckLabel.Text = "🍀 Luck x" .. (if luck == math.floor(luck) then tostring(luck) else string.format("%.1f", luck)) .. " 🍀"
	luckLabel.TextColor3 = if luck >= 3 then Color3.fromRGB(255, 210, 60) else LUCK_GREEN
	luckLabel.Visible = true
	local tier = info.rarity
	local parts = {}
	table.insert(parts, string.upper(info.name or "?"))
	if tier then table.insert(parts, '<font color="' .. hex(rarityColor(tier)) .. '">' .. string.upper(tier) .. "</font>") end
	if info.oneIn and info.oneIn > 1 then table.insert(parts, oneInText(info.oneIn)) end
	tierLabel.Text = table.concat(parts, "  ·  ")
	tierLabel.Visible = true
	for _, l in { luckLabel, tierLabel } do
		l.TextTransparency = 1
		TweenService:Create(l, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
	end
	-- the luck header pops like the reference
	local sc = luckLabel:FindFirstChild("UIScale") or Instance.new("UIScale")
	sc.Parent = luckLabel
	sc.Scale = 1.6 * screenScale()
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = screenScale() }):Play()
	local sc2 = tierLabel:FindFirstChild("UIScale") or Instance.new("UIScale")
	sc2.Parent = tierLabel
	sc2.Scale = screenScale()
end

function CatchCinema.Shake()
	shake = math.min(shake + 0.5, 1)
end

local function clearStage()
	for _, c in stage:GetChildren() do
		if not c:IsA("UIScale") then c:Destroy() end
	end
end

local function finish()
	busy = false
	tugOn = false
	Notify.SetHold("Catch", false) -- the queued messages now play one at a time
	game:GetService("SoundService"):SetAttribute("MusicMood", nil) -- v162s: back to the area's music
	luckLabel.Visible, tierLabel.Visible, continueLabel.Visible = false, false, false
	TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	clearStage()
	unlockCamera()
	barsOut()
	if focusCount == 0 then showHud() end -- still training? keep the screen clean
end

-- a big label that pops in on the stage
local function pop(str: string, size: number, color: Color3?, y: number, delay: number?)
	local t = text(stage, size, color, { Position = UDim2.fromScale(0.5, y), Text = str, ZIndex = 4 })
	local s = Instance.new("UIScale")
	s.Scale = 0
	s.Parent = t
	task.delay(delay or 0, function()
		TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end)
	return t
end

-- spinning light rays behind the reveal
local function rays(color: Color3)
	local holder = frame(stage, { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10), ZIndex = 2 })
	for i = 0, 7 do
		local r = frame(holder, { BackgroundColor3 = color, BackgroundTransparency = 0.72, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(46, 900), Rotation = i * 22.5, ZIndex = 2 })
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
		g.Rotation = 90
		g.Parent = r
	end
	task.spawn(function()
		while holder.Parent do
			holder.Rotation += 0.5
			task.wait()
		end
	end)
	return holder
end

-- a soft glow with sparkles circling it (replaced the grey swoosh streaks, which looked like spinning sticks)
local function sparkles(color: Color3)
	local holder = frame(stage, { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10), ZIndex = 3 })
	local glow = frame(holder, { BackgroundColor3 = color, BackgroundTransparency = 0.55, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(330, 330), ZIndex = 2 })
	local gc = Instance.new("UICorner")
	gc.CornerRadius = UDim.new(1, 0)
	gc.Parent = glow
	local gg = Instance.new("UIGradient")
	gg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.5, 0.75), NumberSequenceKeypoint.new(1, 1) })
	gg.Rotation = 90
	gg.Parent = glow
	local stars = {}
	for i = 1, 8 do
		-- session 35 (Polish Video rule 3, real VFX): a real sparkle sprite (Roblox's particle texture),
		-- not a rotated square
		local sz = if i % 2 == 0 then 40 else 60
		local s = Instance.new("ImageLabel")
		s.BackgroundTransparency = 1
		s.Image = "rbxasset://textures/particles/sparkles_main.dds"
		s.ImageColor3 = if i % 3 == 0 then Color3.fromRGB(255, 230, 120) else Color3.new(1, 1, 1)
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Size = UDim2.fromOffset(sz, sz)
		s.ZIndex = 3
		s.Parent = holder
		table.insert(stars, s)
	end
	local t0 = os.clock()
	task.spawn(function()
		while holder.Parent do
			local t = os.clock() - t0
			local pulse = 1 + math.sin(t * 6) * 0.06
			glow.Size = UDim2.fromOffset(330 * pulse, 330 * pulse)
			for i, s in stars do
				local a = t * 1.6 + i / #stars * math.pi * 2
				local r = 150 + math.sin(t * 3 + i) * 14
				s.Position = UDim2.fromOffset(5 + math.cos(a) * r, 5 + math.sin(a) * r * 0.85)
				s.Rotation = 45 + t * 90
				s.ImageTransparency = (math.sin(t * 8 + i * 1.7) + 1) * 0.25
			end
			task.wait()
		end
	end)
	return holder
end

local function flash()
	local f = frame(gui, { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = 8 })
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	task.delay(0.5, f.Destroy, f)
end

-- 2026-12-16: a softened full-screen flash for scenes that plug in (the titan toad). At most 2 in any second, never pure
-- white at full opacity, none at all with reduced motion (WCAG 2.3.1 allows 3 a second; we stay under it).
local flashTimes = {}
local function reducedMotion(): boolean
	local ok, on = pcall(function() return game:GetService("GuiService").ReducedMotionEnabled end)
	return ok and on == true
end
local function softFlash(color: Color3, strength: number)
	if reducedMotion() then return end
	local now = os.clock()
	while flashTimes[1] and now - flashTimes[1] > 1 do table.remove(flashTimes, 1) end
	if #flashTimes >= 2 then return end
	table.insert(flashTimes, now)
	local f = frame(gui, { BackgroundColor3 = color, BackgroundTransparency = 1 - 0.65 * math.clamp(strength, 0, 1), Size = UDim2.fromScale(1, 1), ZIndex = 8 })
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	task.delay(0.5, f.Destroy, f)
end

local function waitForClick(seconds: number)
	continueLabel.Visible = true
	local done = false
	local conn = UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Return then
			done = true
		end
	end)
	local t0 = os.clock()
	task.wait(0.4) -- don't skip by accident while still pulling
	while not done and os.clock() - t0 < seconds do task.wait() end
	conn:Disconnect()
end

---------------------------------------------------------------- the egg hatch (everything you catch)
-- session 36 (v156), owner's reference videos (References/2026-12-09 Stud Eggs): every catch hatches from a 3D voxel
-- egg in the colours of what's inside (EggModels). The camera locks and zooms out, "[1 in N]" sits above the egg
-- with light rays behind it; for every size tier the egg shakes, flashes and GROWS while the size word underneath
-- changes (BIG green, LARGE blue, HUGE purple, GIANT red, MASSIVE gold, COLOSSAL/TITANIC rainbow) and the odds climb.
-- A mutation adds one more step in its colour. Then a big shake, a poof of white smoke, and the real 3D model stands
-- where the egg was. Bugs and power-ups have no size, so their egg shakes once and hatches.
local EggModels = require(ReplicatedStorage:WaitForChild("EggModels"))
local CritterModels = require(ReplicatedStorage:WaitForChild("CritterModels"))

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 240, 90)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(80, 200, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(170, 110, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 110, 200)),
})
local function two(a, b) return ColorSequence.new(a, b) end
local TIER_LOOK = {
	Tiny = two(Color3.fromRGB(200, 220, 240), Color3.fromRGB(140, 160, 190)),
	Small = two(Color3.fromRGB(220, 235, 255), Color3.fromRGB(150, 180, 220)),
	Big = two(Color3.fromRGB(170, 255, 120), Color3.fromRGB(60, 200, 60)),
	Large = two(Color3.fromRGB(140, 220, 255), Color3.fromRGB(50, 130, 255)),
	Huge = two(Color3.fromRGB(220, 160, 255), Color3.fromRGB(140, 70, 255)),
	Giant = two(Color3.fromRGB(255, 160, 140), Color3.fromRGB(230, 40, 60)),
	Massive = two(Color3.fromRGB(255, 240, 120), Color3.fromRGB(255, 150, 20)),
	Colossal = RAINBOW,
	Titanic = RAINBOW,
}

-- a big outlined word with a gradient (the size word under the egg)
local function gradientWord(str: string, size: number, seq: ColorSequence, y: number)
	local t = text(stage, size, Color3.new(1, 1, 1), { Position = UDim2.fromScale(0.5, y), Text = str, ZIndex = 4 })
	local g = Instance.new("UIGradient")
	g.Color = seq
	g.Rotation = if seq == RAINBOW then 0 else 90
	g.Parent = t
	local s = Instance.new("UIScale")
	s.Scale = 1.8
	s.Parent = t
	TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return t
end

local stageFolder: Folder? = nil
local function hideCharacter(on: boolean)
	-- 2026-12-15: through LocalHide (your HeldCritter is also hidden by the "other animals" pass; with two savers the
	-- later restore wrote back the other one's 1 and the critter you hold stayed invisible)
	if on then
		local char = player.Character
		if not char then return end
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then LocalHide.Fade(d, "CatchHatchSelf", 1) end
		end
	else
		LocalHide.Release("CatchHatchSelf")
	end
end

-- light rays in the world behind the egg (3D, so they sit BEHIND it like the reference)
local function worldRays(parent: Instance, center: CFrame, color: Color3, length: number)
	local m = Instance.new("Model")
	m.Name = "Rays"
	for i = 0, 13 do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = if i % 2 == 0 then color else Color3.new(1, 1, 1)
		p.Transparency = if i % 2 == 0 then 0.55 else 0.75
		p.Size = Vector3.new(length * 0.12, length, 0.05)
		p:SetAttribute("A", i / 14 * math.pi * 2)
		p.Parent = m
	end
	m.Parent = parent
	local t0 = os.clock()
	local function place(cf: CFrame, len: number)
		local spin = (os.clock() - t0) * 0.35
		for _, p in m:GetChildren() do
			local a = p:GetAttribute("A") + spin
			p.Size = Vector3.new(len * 0.12, len, 0.05)
			p.CFrame = cf * CFrame.Angles(0, 0, a) * CFrame.new(0, len / 2, 0)
		end
	end
	return m, place
end

local function smokePoof(at: Vector3, size: number)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.new(1, 1, 1))
	pe.LightEmission = 0.3
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size * 1.3) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.7, 1.2)
	pe.Speed = NumberRange.new(size * 2, size * 5)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 4
	pe.RotSpeed = NumberRange.new(-90, 90)
	pe.Rotation = NumberRange.new(0, 360)
	pe.Enabled = false
	pe.Parent = a
	pe:Emit(45)
	local st = Instance.new("ParticleEmitter")
	st.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	st.LightEmission = 1
	st.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.25), NumberSequenceKeypoint.new(1, 0) })
	st.Lifetime = NumberRange.new(0.6, 1)
	st.Speed = NumberRange.new(size * 4, size * 8)
	st.SpreadAngle = Vector2.new(180, 180)
	st.Enabled = false
	st.Parent = a
	st:Emit(30)
	task.delay(2, a.Destroy, a)
end

-- the real 3D model of what you caught
local function buildPrize(catch, cf: CFrame): Model?
	local kind = catch.Kind or catch.Name
	local ok, m = pcall(function()
		if catch.Type == "Critter" then
			return CritterModels.Build(kind, cf, { mutation = catch.Mutation })
		elseif catch.Type == "Item" then
			return CritterModels.BuildItem(kind, cf, typeof(catch.Color) == "Color3" and catch.Color or nil)
		else
			return require(ReplicatedStorage:WaitForChild("BrickBugs")).BuildModel(kind, cf)
		end
	end)
	if not ok or not m then return nil end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then p.Anchored = true; p.CanCollide = false; p.CanQuery = false end
	end
	return m
end

local ITEM_LINES = {
	LuckyClover = "x2 MUTATION LUCK", SpeedyFly = "SUPER SPEED", MagnetMoth = "AUTO-TUGS BUGS",
	StickyHoney = "NEXT CATCH WINS ITSELF",
}

local function eggTypeOf(catch): string
	return if catch.Type == "Critter" or catch.Type == "Item" then catch.Type else "Bug"
end

---------------------------------------------------------------- v160: the lively hatch
-- Owner (v160, References/2026-12-10 Egg Hatch Videos): "make the egg animation ... resemble the ones in the reference
-- videos ... extravagant and lively, make the animation more crazy for higher rarity critters and make the size scale
-- a lot more, where the eggs are like 10x bigger when they get to huge sizes". So, like the videos: the egg falls from
-- the sky with a trail onto a glowing ring and lands with a shockwave; it floats and breathes with sparkles round it;
-- each tier it gets licked, rattles, CRACKS (glowing cracks in the tier's colour), glows brighter, the ring and the
-- whole scene turn that colour, and it grows (Huge = 10x). Then it rattles harder, cracks race over it, it glows
-- white and bursts: a flash, shell shards fly, confetti, a black silhouette that flashes into the real critter.
-- How wild it gets is LEVEL 0..7 (rarity, +1 mutation, +1 Giant or bigger): beams from the sky, orbiting rings,
-- crystal spikes bursting from the ground, darker dramatic grading, more cracks, more shards, more shake.
local WavyTongue = require(ReplicatedStorage:WaitForChild("WavyTongue"))
local FxLayers = require(ReplicatedStorage:WaitForChild("FxLayers")) -- v161: every burst in 8 layers (core, body, dark twin, motion, contact, debris, tail, light)
local RARITY_LEVEL = { Common = 0, Uncommon = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5 }
local BIG_SIZES = { Giant = true, Massive = true, Colossal = true, Titanic = true }
local EGG_SCALE = Config.SizeScale -- v161: one table for the egg AND the critter in your pond (Huge 10x ... Titanic 45x)

local function fxPart(parent: Instance, color: Color3, tr: number, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = tr
	if shape then p.Shape = shape end
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
-- a ring of glowing bars (the ground ring, the orbit rings, the shockwaves)
local function makeRing(parent: Instance, n: number, color: Color3, tr: number): { Part }
	local list = {}
	for i = 1, n do list[i] = fxPart(parent, color, tr) end
	return list
end
local function placeRing(list: { Part }, cf: CFrame, r: number, w: number, spin: number?)
	local n = #list
	local seg = 2 * math.pi * r / n * 1.1
	for i, p in list do
		p.Size = Vector3.new(w, w * 0.45, seg)
		p.CFrame = cf * CFrame.Angles(0, i / n * math.pi * 2 + (spin or 0), 0) * CFrame.new(r, 0, 0)
	end
end
-- a ring that races outward along the ground and fades
local function shockwave(parent: Instance, at: Vector3, r1: number, color: Color3, dur: number?)
	local ring = makeRing(parent, 36, color, 0)
	local t0 = os.clock()
	dur = dur or 0.5
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local p = math.min(1, (os.clock() - t0) / dur)
		local e = 1 - (1 - p) ^ 3
		placeRing(ring, CFrame.new(at + Vector3.new(0, 0.15, 0)), math.max(r1 * e, 0.2), r1 * 0.06 * (1 - p * 0.6) + 0.1, 0)
		for _, q in ring do q.Transparency = p end
		if p >= 1 then
			conn:Disconnect()
			for _, q in ring do q:Destroy() end
		end
	end)
end
-- bits flung out with gravity (shell shards, confetti); they tumble and fade
local function fling(parent: Instance, center: Vector3, size: number, n: number, colors: { Color3 }, confetti: boolean)
	local bits = {}
	for i = 1, n do
		local p = Instance.new(if confetti or i % 3 ~= 0 then "Part" else "WedgePart")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = if confetti then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = colors[(i - 1) % #colors + 1]
		local k = size * (if confetti then 0.05 else math.random(9, 18) / 100)
		p.Size = if confetti then Vector3.new(k * 1.6, k * 0.12, k) else Vector3.new(k, k * 0.35, k * 0.9)
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.9 + 0.25, math.random() - 0.5).Unit
		p.CFrame = CFrame.new(center + dir * size * 0.25) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		p.Parent = parent
		local speed = size * (if confetti then math.random(18, 34) / 10 else math.random(20, 42) / 10)
		bits[i] = { p = p, v = dir * speed, w = Vector3.new(math.random(-9, 9), math.random(-9, 9), math.random(-9, 9)) }
	end
	local t0 = os.clock()
	local life = if confetti then 2.6 else 1.5
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		for _, b in bits do
			if confetti then
				b.v = b.v * (1 - math.min(dt * 2.2, 0.5)) + Vector3.new(math.sin(t * 7 + b.w.X) * size * 0.4, -size * 0.9, 0) * dt
			else
				b.v += Vector3.new(0, -size * 5, 0) * dt
			end
			b.p.CFrame = (b.p.CFrame + b.v * dt) * CFrame.Angles(b.w.X * dt, b.w.Y * dt, b.w.Z * dt)
			b.p.Transparency = math.clamp((t - life * 0.6) / (life * 0.4), 0, 1)
		end
		if t > life then
			conn:Disconnect()
			for _, b in bits do b.p:Destroy() end
		end
	end)
end
-- the black silhouette before the reveal (like the reference): everything dark, lights and particles off
local function silhouette(model: Instance, on: boolean, keep: { [Instance]: any })
	if on then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				keep[d] = { d.Color, d.Material }
				d.Color = Color3.fromRGB(12, 10, 18)
				d.Material = Enum.Material.SmoothPlastic
			elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") then
				keep[d] = d.Enabled
				d.Enabled = false
			elseif d:IsA("Decal") or d:IsA("Texture") then
				keep[d] = d.Transparency
				d.Transparency = 1
			end
		end
	else
		for d, v in keep do
			if d.Parent then
				if d:IsA("BasePart") then d.Color, d.Material = v[1], v[2]
				elseif d:IsA("Decal") or d:IsA("Texture") then d.Transparency = v
				else d.Enabled = v end
			end
		end
		table.clear(keep)
	end
end
local function seqColor(seq: ColorSequence): Color3
	local kp = seq.Keypoints
	return kp[#kp].Value
end

local function hatch(catch)
	busy = true
	Notify.SetHold("Catch", true)
	hideHud(false)
	luckLabel.Visible, tierLabel.Visible = false, false
	stageScale.Scale = screenScale()
	TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
	local typ = eggTypeOf(catch)
	local kind = catch.Kind or catch.Name or "Duckling"
	local quick = typ == "Bug" or typ == "Item"
	local mutColor = Config.MutationColor(catch.Mutation)
	-- how wild this one gets
	local L = RARITY_LEVEL[catch.Rarity or ""] or 0
	if catch.Mutation then L += 1 end
	if BIG_SIZES[catch.Size or ""] then L += 1 end
	if quick then L = math.min(L, 2) end
	local theme = rarityColor(catch.Rarity)
	local WHITE3 = Color3.new(1, 1, 1)

	-- 1) where the egg stands: on the ground in front of you, facing the camera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local look = camera.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local origin = if root then root.Position else camera.CFrame.Position + look * 8
	local spot = origin + look * 9
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- v157: stand on the ground you can SEE (walkable floors are often an invisible proxy under a visual)
	local ignoreList = { player.Character }
	params.RespectCanCollide = false
	local from = Vector3.new(spot.X, origin.Y + 6, spot.Z)
	local hit
	for _ = 1, 12 do
		params.FilterDescendantsInstances = ignoreList
		local r = workspace:Raycast(from, Vector3.new(0, -60, 0), params)
		if not r then break end
		local p = r.Instance
		local see = p == workspace.Terrain or (p.Transparency < 0.9 and p.LocalTransparencyModifier < 0.9)
		local thin = p ~= workspace.Terrain and p.Size.Magnitude < 3
		if see and not thin then hit = r break end
		table.insert(ignoreList, p)
	end
	local ground = if hit then hit.Position else Vector3.new(spot.X, origin.Y - 3, spot.Z)
	local base = CFrame.lookAt(ground, ground - look) -- the egg's front faces you

	stageFolder = Instance.new("Folder")
	stageFolder.Name = "CatchStage"
	stageFolder.Parent = workspace
	local egg = EggModels.Build(typ, kind, base, nil, catch.Rarity)
	egg:PivotTo(base * CFrame.new(0, EggModels.HEIGHT * 10, 0)) -- starts up in the sky, it falls in
	local eggH, eggW = EggModels.HEIGHT, EggModels.WIDTH
	local eggMain, eggSecond, eggAccent = EggModels.Colors(typ, kind)
	local scale = 1
	egg.Parent = stageFolder
	hideCharacter(true)
	local core = egg.PrimaryPart
	local aura = egg:FindFirstChild("Aura")
	local glow = Instance.new("PointLight")
	glow.Color, glow.Brightness, glow.Range, glow.Shadows = theme, 0.4 + L * 0.25, 14, false
	glow.Parent = core

	-- the stage: a glowing ring + disc on the ground, sparkles, and (rarer) orbit rings, crystals, a sky beam
	local fx = Instance.new("Folder")
	fx.Name = "Fx"
	fx.Parent = stageFolder
	local ringColor = theme
	local groundRing = makeRing(fx, 30, theme, 0.1)
	local disc = fxPart(fx, theme, 0.72, Enum.PartType.Cylinder)
	local orbit = {}
	local nOrbit = if L >= 5 then 3 elseif L >= 3 then 2 elseif L >= 2 then 1 else 0
	for k = 1, nOrbit do orbit[k] = makeRing(fx, 28, if k == 2 then WHITE3 else theme, 0.3) end
	local spikes, spikeGrow = {}, 0
	if L >= 4 then
		for i = 1, 8 + L * 2 do
			local p = fxPart(fx, theme:Lerp(WHITE3, (i % 3) * 0.2), 1)
			p.Material = Enum.Material.Glass
			table.insert(spikes, { p = p, a = i / (8 + L * 2) * math.pi * 2 + math.random() * 0.2, h = math.random(35, 95) / 100,
				w = math.random(22, 40) / 100, r = math.random(62, 92) / 100, lean = math.rad(math.random(15, 40)) })
		end
	end
	local beam, beamTr = nil, 1
	if L >= 3 then beam = fxPart(fx, theme, 1, Enum.PartType.Cylinder) end
	local sparkBox = fxPart(fx, theme, 1)
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.LightEmission = 1
	spark.Color = ColorSequence.new(theme:Lerp(WHITE3, 0.4), WHITE3)
	spark.Lifetime = NumberRange.new(0.8, 1.6)
	spark.Rate = 4 + L * 7
	spark.SpreadAngle = Vector2.new(30, 30)
	spark.EmissionDirection = Enum.NormalId.Top
	spark.Rotation = NumberRange.new(0, 360)
	spark.RotSpeed = NumberRange.new(-120, 120)
	spark.Parent = sparkBox
	local function sparkSize(s: number)
		spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.5 * s), NumberSequenceKeypoint.new(1, 0) })
		spark.Speed = NumberRange.new(1.5 * s, 4 * s)
	end
	sparkSize(1)
	-- colour grading: tinted to the rarity; rarer = darker and punchier, so the glow pops like the videos
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "CatchTint"
	cc.Parent = camera
	local ccBase = { Brightness = if L >= 3 then -0.06 - L * 0.012 else 0, Contrast = 0.08 + L * 0.03, Saturation = 0.1 + L * 0.05 }
	TweenService:Create(cc, TweenInfo.new(0.6), { Brightness = ccBase.Brightness, Contrast = ccBase.Contrast, Saturation = ccBase.Saturation,
		TintColor = theme:Lerp(WHITE3, 0.85) }):Play()
	local function setColor(col: Color3)
		ringColor = col
		for _, p in groundRing do p.Color = col end
		disc.Color = col
		for k, r in orbit do if k ~= 2 then for _, p in r do p.Color = col end end end
		if aura then aura.Color = col end
		glow.Color = col
		spark.Color = ColorSequence.new(col:Lerp(WHITE3, 0.4), WHITE3)
		TweenService:Create(cc, TweenInfo.new(0.35), { TintColor = col:Lerp(WHITE3, 0.8) }):Play()
	end

	-- 2) camera: lock and frame the egg; it backs off as the egg grows. Rarer = it slowly sways round the egg.
	local rayColor = Color3.fromRGB(255, 240, 170)
	local wRays, placeRays = worldRays(stageFolder, base, rayColor, eggH * 2.4)
	local tilt, lean, drop, fovKick = 0, 0, eggH * 10, 0
	local camDist = eggH * 2.4
	local wantDist = eggH * 2.75
	local t0 = os.clock()
	local fovBase = camera.FieldOfView
	if camConn then camConn:Disconnect() end
	savedFov = savedFov or camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	local safeFrac = 1
	-- 2026-12-16: the titan toad scene may take the egg and the camera for a while (ctx.setEggControl / ctx.setCamera)
	local eggHeld = false
	local guestCam: ((number) -> (CFrame, number))? = nil
	local guestMix, guestCf, guestFov = 0, nil :: CFrame?, 50
	camConn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		local s = math.max(scale, 0.3)
		camDist += (wantDist * s ^ 0.95 - camDist) * (1 - math.exp(-dt * 3.5))
		local focus = ground + Vector3.new(0, eggH * s * 0.55, 0)
		local yaw = if L >= 3 then math.sin(t * 0.45) * (0.1 + L * 0.025) else 0
		local dir = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(look)
		local pos = focus - dir * camDist + Vector3.new(0, camDist * 0.38, 0)
		-- 2026-12-15b: in front of terrain / slabs too big to fade (snaps in, eases back out); smaller walls fade
		local full = math.max((pos - focus).Magnitude, 0.01)
		local ok = math.min((ClearView.SafeCamera(focus, pos) - focus).Magnitude / full, 1)
		safeFrac = if ok < safeFrac then ok else math.min(1, safeFrac + (ok - safeFrac) * (1 - math.exp(-dt * 3)) + 0.001)
		if safeFrac < 0.999 then pos = focus + (pos - focus) * safeFrac end
		local cf = CFrame.lookAt(pos, focus)
		-- the guest camera blends in and out over half a second, so handing it over never cuts
		if guestCam then
			local ok, c, f = pcall(guestCam, dt)
			if ok and typeof(c) == "CFrame" then
				guestCf, guestFov = c, tonumber(f) or 50
			else
				warn("[CatchCinema] the guest camera failed: " .. tostring(c))
				guestCam = nil
			end
		end
		guestMix = math.clamp(guestMix + (if guestCam then dt else -dt) / 0.5, 0, 1)
		local gm = if guestCf then guestMix * guestMix * (3 - 2 * guestMix) else 0
		if gm > 0 and guestCf then cf = cf:Lerp(guestCf, gm) end
		if shake > 0 then
			shake = math.max(0, shake - dt * 3)
			cf *= CFrame.Angles((math.random() - 0.5) * shake * 0.05, (math.random() - 0.5) * shake * 0.05, 0)
		end
		camera.CFrame = cf
		fovKick = math.max(0, fovKick - dt * 22)
		fovBase += (50 - fovBase) * (1 - math.exp(-dt * 4))
		camera.FieldOfView = fovBase + (guestFov - fovBase) * gm - fovKick -- a punch-in on every burst
		lean += (0 - lean) * (1 - math.exp(-dt * 7))
		-- rare eggs float a little above the ring, all eggs breathe
		local hover = if L >= 3 and drop <= 0 then eggH * s * 0.05 * (1 + math.sin(t * 2.4)) else 0
		local w = eggW * s
		if egg.Parent and not eggHeld then egg:PivotTo(base * CFrame.new(0, drop + hover, 0) * CFrame.Angles(lean, 0, tilt)) end
		local ringCf = CFrame.new(ground + Vector3.new(0, 0.1, 0))
		placeRing(groundRing, ringCf, w * 0.8 * (1 + math.sin(t * 4) * 0.04), 0.14 * s + 0.12, t * 0.7)
		disc.Size = Vector3.new(0.06, w * 1.5, w * 1.5)
		disc.CFrame = ringCf * CFrame.Angles(0, 0, math.rad(90))
		disc.Transparency = 0.72 + math.sin(t * 5) * 0.06
		local mid = ground + Vector3.new(0, drop + hover + eggH * s * 0.5, 0)
		for k, r in orbit do
			placeRing(r, CFrame.new(mid) * CFrame.Angles(0, t * (0.7 + k * 0.35) * (if k % 2 == 0 then -1 else 1), 0)
				* CFrame.Angles(math.rad(50 + k * 22), 0, 0), w * (0.8 + k * 0.14), 0.1 * s + 0.08, t * (1.5 + k))
		end
		for _, sp in spikes do
			local h = math.max(sp.h * eggH * s * spikeGrow, 0.05)
			sp.p.Size = Vector3.new(sp.w * s, h, sp.w * s)
			local at = ground + Vector3.new(math.sin(sp.a), 0, math.cos(sp.a)) * w * sp.r * 1.25
			sp.p.CFrame = CFrame.new(at) * CFrame.Angles(0, sp.a, 0) * CFrame.Angles(sp.lean, 0, 0) * CFrame.new(0, h / 2, 0)
			sp.p.Transparency = if spikeGrow <= 0.01 then 1 else 0.2
		end
		if beam then
			local bl = math.max(400, eggH * s * 5)
			beam.Size = Vector3.new(bl, w * 1.15, w * 1.15)
			beam.CFrame = CFrame.new(ground + Vector3.new(0, bl / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
			beam.Transparency = beamTr
		end
		sparkBox.Size = Vector3.new(w, eggH * s, w)
		sparkBox.CFrame = CFrame.new(mid)
		glow.Range = math.clamp(eggH * s * 2.5, 10, 60)
		-- v161b: the rays sit straight behind the egg/critter ALONG THE CAMERA'S VIEW, so their centre is on the critter on
		-- screen (behind it flat on the ground looked like a light above it, since the camera looks down)
		if wRays.Parent then
			local fwd = camera.CFrame.LookVector
			local rc = focus + fwd * eggH * s * 1.2
			placeRays(CFrame.lookAt(rc, rc + fwd), eggH * s * 1.15)
		end
	end)

	-- anything between the camera and the egg (flowers, signs, trees) fades out so the egg is never hidden
	-- 2026-12-15: through LocalHide ("CatchHatchFade"); released with the other hides when the scene ends. Each loop
	-- watches ITS stage, so a loop that wakes after the next catch began doesn't carry on into that one.
	-- 2026-12-15b: ClearView's "hatch" sweep does it now (one system with the tug): it also fades CanQuery-off walls
	-- (pond rims, cliff columns, Garden walls) and whatever the camera is inside; ClearView.Stop("hatch") at the end
	local myStage = stageFolder
	ClearView.Start("hatch", function()
		local s = math.max(scale, 0.3)
		local side = camera.CFrame.RightVector * eggH * s * 0.4
		local mid = ground + Vector3.new(0, eggH * s * 0.55, 0)
		return { ground + Vector3.new(0, eggH * s * 0.25, 0), mid, ground + Vector3.new(0, eggH * s * 0.9, 0), mid + side, mid - side }
	end, function() return { myStage } end, { amount = 0.85, sweep = true })

	-- v161b (owner: "hide other animals when in the animation"): every other critter, bug and item in the world, the
	-- critters in the ponds and the ones players hold vanish (only on your screen) until the hatch is over
	-- 2026-12-15 (owner: "if another critter spawns while doing this, part of the critter is invisible"): whole trees are
	-- hidden through LocalHide ("CatchHatch"): a critter that spawns or streams in mid-scene is hidden the moment its
	-- parts arrive (no 0.3 s flash), and every part gets its own original value back when the scene ends (hatch end:
	-- LocalHide.Release). This loop only picks up new roots (a pond's critters, a held critter).
	local function hideIn(root: Instance?)
		LocalHide.HideTree(root, "CatchHatch")
	end
	task.spawn(function()
		while myStage.Parent do
			hideIn(workspace:FindFirstChild("Yoinkables"))
			local map = workspace:FindFirstChild("Map")
			local ponds = map and map:FindFirstChild("PlayerPonds")
			if ponds then for _, pond in ponds:GetChildren() do hideIn(pond:FindFirstChild("PondCritters")) end end
			for _, pl in Players:GetPlayers() do
				if pl.Character then hideIn(pl.Character:FindFirstChild("HeldCritter")) end
			end
			hideIn(player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("CritterTags")) -- their name tags
			task.wait(0.3)
		end
	end)

	local function tweenScale(to: number, dur: number)
		local from3 = scale
		local ts = os.clock()
		while true do
			local p = math.min(1, (os.clock() - ts) / dur)
			-- elastic: overshoots and settles, bouncier for rarer catches
			local e = 1 - (1 - p) ^ 3 + math.sin(p * math.pi) * (0.12 + L * 0.02) + math.sin(p * math.pi * 2) * 0.05 * (1 - p)
			scale = from3 + (to - from3) * e
			pcall(function() egg:ScaleTo(math.max(scale, 0.02)) end)
			if p >= 1 then break end
			task.wait()
		end
		scale = to
		pcall(function() egg:ScaleTo(to) end)
	end
	local function wobble(dur: number, amp: number, speed: number)
		local ts = os.clock()
		local nextPop = 0
		while os.clock() - ts < dur do
			local p = (os.clock() - ts) / dur
			tilt = math.sin(os.clock() * speed) * math.rad(amp) * (0.4 + p * 0.6)
			lean = math.sin(os.clock() * speed * 0.73) * math.rad(amp) * 0.35 * p
			if os.clock() >= nextPop then
				nextPop = os.clock() + 0.12
				Sfx.Play("Pop", 0.9 + p * 0.5, 0.18)
			end
			task.wait()
		end
		tilt = 0
	end
	-- the frog LICKS the egg (v158), now with a wavy tongue (v160): it shoots from the bottom of the screen (your
	-- mouth), wiggles, slaps the egg's front, slides up it with a slurp and snaps back; the egg tips back each time
	local tongueColor, tongueNeon = Color3.fromRGB(255, 105, 150), false
	do
		local skin = player:GetAttribute("TongueSkin") or ""
		local ok, look2 = pcall(function() return require(ReplicatedStorage:WaitForChild("ShopConfig")).TongueSkin(skin) end)
		if ok and look2 and skin ~= "" then
			tongueColor = if look2.Rainbow then Color3.fromHSV(math.random(), 0.75, 1) else look2.Color or tongueColor
			tongueNeon = look2.Neon or false
		end
	end
	local function lick(times: number)
		local wt = WavyTongue.new(stageFolder, tongueColor, tongueNeon, 12)
		for k = 1, times do
			if not (stageFolder and stageFolder.Parent) then break end
			Sfx.Play("Thwip", 1.25 + math.random() * 0.3, 0.3)
			local ts, DUR, slurped = os.clock(), 0.42, false
			while true do
				local p = math.min(1, (os.clock() - ts) / DUR)
				local s = math.max(scale, 0.3)
				local cam = camera.CFrame
				local mouth = cam.Position + cam.LookVector * (camDist * 0.25) - cam.UpVector * (camDist * 0.2)
				local out = math.min(1, math.sin(p * math.pi) * 1.25)
				local target = ground + Vector3.new(0, eggH * s * (0.18 + 0.55 * p), 0) - look * (eggH * s * 0.36)
				local tipPos = mouth:Lerp(target, out)
				local len = (tipPos - mouth).Magnitude
				if out > 0.04 then
					wt:Draw(mouth, tipPos, camDist * 0.045, len * 0.09 * (0.5 + out), os.clock() + k)
				else
					wt:Hide()
				end
				if p > 0.45 and not slurped then
					slurped = true
					lean = math.rad(10 + L)
					FxLayers.Burst(target, { color = tongueColor, size = eggW * s * 0.3, dir = -look + Vector3.yAxis * 0.4, normal = -look, count = 0.6, light = false, parent = stageFolder })
					Sfx.Play("Slurp", 1.05 + k * 0.06, 0.35)
				end
				if p >= 1 then break end
				task.wait()
			end
			task.wait(0.04)
		end
		wt:Destroy()
	end
	local function burst()
		local f = frame(gui, { BackgroundColor3 = ringColor:Lerp(WHITE3, 0.6), BackgroundTransparency = 0.3, Size = UDim2.fromScale(1, 1), ZIndex = 8 })
		TweenService:Create(f, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		task.delay(0.32, f.Destroy, f)
		shake = math.min(1, 0.7 + L * 0.06)
		fovKick = 4 + L
		smokePoof(ground + Vector3.new(0, eggH * scale * 0.5, 0), 0.6 * scale)
		shockwave(fx, ground, eggW * scale * 1.6, ringColor, 0.45)
		FxLayers.Burst(ground + Vector3.new(0, eggH * scale * 0.5, 0) - look * eggW * scale * 0.45, { color = ringColor, size = eggW * scale * 0.9, dir = -look + Vector3.yAxis, count = 1 + L * 0.15, parent = fx })
	end

	-- the egg falls out of the sky with a trail (a light beam shows where, for rare ones) and lands with a shockwave
	if beam then
		task.spawn(function()
			for i = 0, 10 do beamTr = 1 - i / 10 * 0.3 task.wait(0.03) end
		end)
	end
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(-eggW * 0.3, 0, 0), Vector3.new(eggW * 0.3, 0, 0)
	a0.Parent, a1.Parent = core, core
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(theme:Lerp(WHITE3, 0.5), theme)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.LightEmission = 1
	trail.Lifetime = 0.35
	trail.FaceCamera = true
	trail.Parent = core
	Sfx.Play("Swoosh", 0.75, 0.5)
	do
		local fall, h0, ts = 0.5, drop, os.clock()
		while true do
			local p = math.min(1, (os.clock() - ts) / fall)
			drop = h0 * (1 - p * p)
			if p >= 1 then break end
			task.wait()
		end
		drop = 0
	end
	trail.Enabled = false
	Sfx.Play("Boing", 1.1, 0.5)
	shake = 0.6 + L * 0.06
	fovKick = 5
	shockwave(fx, ground, eggW * 2.4, theme, 0.55)
	if L >= 2 then task.delay(0.12, shockwave, fx, ground, eggW * 3.4, WHITE3, 0.6) end
	smokePoof(ground + Vector3.new(0, 0.5, 0), 0.7)
	FxLayers.Burst(ground + Vector3.new(0, 0.4, 0), { color = theme, size = eggW * 1.1, dir = Vector3.yAxis, normal = Vector3.yAxis, parent = fx })
	tweenScale(0.82, 0.07)
	tweenScale(1, 0.3)
	if beam then
		task.spawn(function()
			for i = 0, 20 do beamTr = 0.7 + i / 20 * 0.3 task.wait(0.04) end
		end)
	end
	if L >= 4 then
		-- crystals burst up out of the ground round the egg
		Sfx.Play("Perfect", 0.7, 0.35)
		task.spawn(function()
			local ts = os.clock()
			while true do
				local p = math.min(1, (os.clock() - ts) / 0.4)
				spikeGrow = 1 - (1 - p) ^ 3 + math.sin(p * math.pi) * 0.25
				if p >= 1 then break end
				task.wait()
			end
			spikeGrow = 1
		end)
	end

	-- odds above the egg
	local speciesOdds = math.max(1, math.floor(tonumber(catch.SpeciesOneIn or catch.OneIn) or 1))
	local finalOdds = math.max(speciesOdds, math.floor(tonumber(catch.TotalOneIn) or speciesOdds))
	local odds = text(stage, 74, Color3.new(1, 1, 1), { Position = UDim2.fromScale(0.5, 0.2), Text = "[1 in " .. Econ.Short(speciesOdds) .. "]", ZIndex = 4 })
	local og = Instance.new("UIGradient")
	og.Color = two(Color3.fromRGB(170, 240, 255), Color3.fromRGB(90, 170, 255))
	og.Rotation = 90
	og.Parent = odds
	local function setOdds(n: number)
		odds.Text = "[1 in " .. Econ.Short(math.max(1, math.floor(n))) .. "]"
		local s = odds:FindFirstChild("Pop") or Instance.new("UIScale")
		s.Name = "Pop"
		s.Parent = odds
		s.Scale = 1.35
		TweenService:Create(s, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	task.wait(0.3)

	-- 3) the tiers: licked, rattles, cracks + glows in the tier's colour, BURST, grows, new word, odds go up
	local steps = {}
	if typ == "Critter" then
		local idx, normal = 3, 3
		for i, s in Config.Sizes do
			if s.Name == catch.Size then idx = i end
			if s.Name == "Normal" then normal = i end
		end
		if idx > normal then
			for i = normal + 1, idx do
				local nm = Config.Sizes[i].Name
				table.insert(steps, { word = nm, scale = EGG_SCALE[nm] or (1 + i), odds = speciesOdds * (Config.Sizes[i].OneIn or 1) })
			end
		elseif idx < normal then
			for i = normal - 1, idx, -1 do
				local nm = Config.Sizes[i].Name
				table.insert(steps, { word = nm, scale = EGG_SCALE[nm] or 0.7, odds = speciesOdds })
			end
		end
	end
	if catch.Mutation and mutColor then
		local last = steps[#steps]
		table.insert(steps, { word = catch.Mutation, scale = (last and last.scale or 1) * 1.15, odds = finalOdds, mutation = true,
			seq = two(mutColor:Lerp(Color3.new(1, 1, 1), 0.45), mutColor) })
	end
	if #steps > 0 then steps[#steps].odds = finalOdds end

	local crackSeed = math.random(1, 1_000_000)
	local word
	for i, st in steps do
		lick(if i == 1 then 2 else 1)
		wobble(if quick then 0.4 else 0.5 + i * 0.05, 9 + i * 3 + L * 2, 22 + i * 3 + L * 2)
		local seq = st.seq or TIER_LOOK[st.word] or two(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
		local col = if st.mutation then mutColor else seqColor(seq)
		for c = 1, 1 + L // 3 do EggModels.AddCrack(egg, col:Lerp(WHITE3, 0.25), crackSeed + i * 31 + c) end
		setColor(col)
		if aura then aura.Transparency = math.max(0.74, 0.9 - i * 0.03) end -- a soft glow; it only goes bright for the burst
		glow.Brightness = 0.6 + i * 0.35 + L * 0.2
		burst()
		Sfx.Play("Perfect", 0.9 + i * 0.08, 0.45)
		if word then word:Destroy() end
		word = gradientWord(string.upper(st.word), 64, seq, 0.84)
		setOdds(st.odds)
		if st.mutation then
			for _, p in egg:GetDescendants() do
				if p:IsA("BasePart") and p.Name == "V" then p.Color = p.Color:Lerp(mutColor, 0.55) end
			end
		end
		tweenScale(st.scale, 0.35 + math.min(i, 7) * 0.04)
		sparkSize(scale)
		task.wait(0.22)
	end

	-- 4a) 2026-12-16: 1 in 7.5M or rarer: the colossal titan toad picks the egg up, shakes it and slams it
	-- (ReplicatedStorage.TitanToadScene). Play yields until the egg has shattered and returns true; anything else (no
	-- module, false, an error) falls back to the normal climax, so a missing toad never breaks a catch.
	local shattered = false
	if typ == "Critter" and finalOdds >= Config.GLOBAL_ANNOUNCE_ONE_IN then
		local toadFolder = Instance.new("Folder")
		toadFolder.Name = "TitanToad"
		toadFolder.Parent = stageFolder
		local toadCracks = 0
		local ctx = {
			egg = egg, eggHeight = eggH * scale, eggWidth = eggW * scale,
			ground = ground, look = look, folder = toadFolder,
			color = mutColor or theme, level = L, reduced = reducedMotion(),
			setEggControl = function(on: boolean) eggHeld = on end,
			setCamera = function(fn) guestCam = fn end,
			addCrack = function(color: Color3)
				toadCracks += 1
				EggModels.AddCrack(egg, color, crackSeed + 5000 + toadCracks)
			end,
			shake = function(amount: number) shake = math.clamp(math.max(shake, amount * (if reducedMotion() then 0.25 else 1)), 0, 1.5) end,
			flash = softFlash,
			play = function(sound: string, pitch: number?, volume: number?) Sfx.Play(sound, pitch, volume) end,
			alive = function(): boolean return stageFolder == myStage and myStage.Parent ~= nil end,
		}
		local ok, res = pcall(function()
			local play = CatchCinema._titan -- tests can put a stand-in here
			if not play then
				local mod = ReplicatedStorage:FindFirstChild("TitanToadScene")
				if not mod then return false end
				play = require(mod).Play
			end
			return play(ctx)
		end)
		if not ok then warn("[CatchCinema] the titan toad failed: " .. tostring(res)) end
		shattered = ok and res == true
		eggHeld, guestCam = false, nil
		if not shattered then
			toadFolder:Destroy()
			if not egg.Parent then pcall(function() egg.Parent = stageFolder end) end
		end
	end

	-- 4) hatch: last licks, it rattles harder and harder, cracks race over it, it glows white... and BURSTS
	if not shattered then
		lick(if quick then 2 else 3)
		local climax = if quick then 0.6 else 0.85 + L * 0.12
		task.spawn(function()
			local n = 2 + L
			for c = 1, n do
				EggModels.AddCrack(egg, WHITE3:Lerp(ringColor, 0.35), crackSeed + 997 + c)
				task.wait(climax / n)
			end
		end)
		if aura then
			aura.Color = WHITE3:Lerp(ringColor, 0.3)
			TweenService:Create(aura, TweenInfo.new(climax), { Transparency = 0.3 }):Play()
		end
		TweenService:Create(glow, TweenInfo.new(climax), { Brightness = 3 + L * 0.5 }):Play()
		fovKick = 0
		wobble(climax, 16 + L * 3, 34 + L * 5)
	end
	local finalScale = scale
	local eggSize = eggH * finalScale
	local center = ground + Vector3.new(0, eggSize * 0.5, 0)
	burst()
	flash()
	fovKick = 10 + L * 2
	shake = 1
	cc.Brightness = 0.45
	TweenService:Create(cc, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { Brightness = ccBase.Brightness }):Play()
	smokePoof(center, 1.4 * finalScale)
	FxLayers.Burst(center, { color = ringColor, size = eggSize * 0.9, dir = Vector3.yAxis, count = 1.5 + L * 0.2, debris = { eggMain, eggSecond, eggAccent }, parent = fx })
	fling(fx, center, eggSize, 14 + L * 5, { eggMain, eggSecond, eggMain, eggAccent }, false)
	if L >= 3 then
		fling(fx, center + Vector3.new(0, eggSize * 0.4, 0), eggSize, 24 + L * 8,
			{ ringColor, WHITE3, Color3.fromRGB(255, 220, 80), theme, Color3.fromRGB(120, 220, 255) }, true)
	end
	shockwave(fx, ground, eggW * finalScale * 2.6, WHITE3, 0.6)
	if L >= 2 then task.delay(0.15, shockwave, fx, ground, eggW * finalScale * 3.6, ringColor, 0.7) end
	Sfx.Play("Catch")
	if L >= 3 then Sfx.Play("Perfect", 0.75, 0.5) end
	if word then word:Destroy() end
	odds:Destroy()
	egg:Destroy()
	if L >= 1 then rays(ringColor) end
	if L >= 2 then sparkles(ringColor) end

	-- 5) the prize pops up spinning; rare ones show a black silhouette first, then flash into colour
	local prize = buildPrize(catch, base)
	local spinConn
	local keep = {}
	local dark = prize ~= nil and L >= 2 and not quick
	if prize then
		local _, size = prize:GetBoundingBox()
		-- v163d (owner: "make the animal that comes out the egg bigger, or float him so hes middle of the animation"):
		-- the longest side used to match the egg, so long flat critters (whale, croc) came out thin. Now the HEIGHT
		-- matches the egg and the width may be up to 1.6x the egg (the screen is wide), whichever limit comes first.
		local goal = eggSize * (if quick then 0.75 else 0.95)
		local k = math.min(goal / math.max(size.Y, 0.1), goal * 1.6 / math.max(size.X, size.Z, 0.1))
		pcall(function() prize:ScaleTo(prize:GetScale() * k) end)
		local full = prize:GetScale()
		prize.Parent = stageFolder
		local cf, sz = prize:GetBoundingBox()
		-- v163d: float it with its middle where the egg's middle was (it used to sit on the ground, low on screen)
		local lift = math.max(center.Y, ground.Y + sz.Y / 2) - cf.Position.Y
		local pivot0 = prize:GetPivot() + Vector3.new(0, lift, 0)
		prize:PivotTo(pivot0)
		if dark then silhouette(prize, true, keep) end
		local ts = os.clock()
		spinConn = RunService.RenderStepped:Connect(function()
			if not prize.Parent then return end
			local t = os.clock() - ts
			local p = math.min(1, t / 0.5)
			if t < 0.6 then
				local grow = if p >= 1 then 1 else 1 - (1 - p) ^ 3 + math.sin(p * math.pi) * 0.18
				pcall(function() prize:ScaleTo(full * math.max(grow, 0.03)) end)
			end
			local spin = (1 - (1 - math.min(1, t / 0.9)) ^ 3) * math.pi * 2
			prize:PivotTo(CFrame.new(pivot0.Position + Vector3.new(0, math.abs(math.sin(t * 2.2)) * 0.15 * finalScale, 0))
				* pivot0.Rotation * CFrame.Angles(0, spin + math.sin(t * 0.9) * 0.5, 0))
		end)
	end
	if dark then
		task.wait(0.55 + L * 0.06)
		silhouette(prize, false, keep)
		flash()
		Sfx.Play("Perfect", 1.15, 0.5)
		shake = 0.8
		fovKick = 6
		shockwave(fx, ground, eggW * finalScale * 3, ringColor, 0.5)
		FxLayers.Burst(center, { color = ringColor, size = eggSize * 0.7, dir = Vector3.yAxis, count = 1.2, parent = fx })
		fling(fx, center, eggSize, 18 + L * 4, { ringColor, WHITE3, Color3.fromRGB(255, 220, 80) }, true)
	end

	-- 6) the labels (name, rarity, odds, what it gives)
	if catch.Mutation then pop("✨ " .. string.upper(catch.Mutation) .. " ✨", 44, mutColor, 0.14) end
	pop(string.upper(catch.Name or "?"), 84, nil, if catch.Mutation then 0.23 else 0.2)
	local tierLine = '<font color="' .. hex(rarityColor(catch.Rarity)) .. '">' .. (catch.Rarity or "Common") .. "</font>"
	if finalOdds > 1 then tierLine ..= "  ·  " .. oneInText(finalOdds) end
	pop(tierLine, 40, nil, if catch.Mutation then 0.31 else 0.29, 0.1)
	if typ == "Bug" then
		pop("+" .. math.max(1, math.floor(tonumber(catch.Gain) or 1)) .. " 👅", 84, Color3.fromRGB(255, 120, 170), 0.8, 0.15)
	elseif typ == "Item" then
		local line = ITEM_LINES[catch.Kind] or ""
		if catch.Seconds and line ~= "" then line ..= "  ·  " .. string.format("%d:%02d", catch.Seconds // 60, catch.Seconds % 60) end
		if catch.Kind == "CoinBag" then line = (catch.Text or ""):gsub("^💰 ", "") end
		pop(string.upper(line), 52, LUCK_GREEN, 0.8, 0.15)
	else
		if catch.Size and catch.Size ~= "Normal" then
			gradientWord(string.upper(catch.Size), 44, TIER_LOOK[catch.Size] or two(Color3.new(1, 1, 1), Color3.new(1, 1, 1)), 0.71)
		end
		pop(rateText(catch.Rate), 66, LUCK_GREEN, 0.8, 0.2)
		if catch.Perfect then pop("PERFECT YOINK!", 30, Color3.fromRGB(255, 222, 60), 0.37, 0.25) end
	end
	waitForClick(if quick then 2.2 else 8)
	if spinConn then spinConn:Disconnect() end
	TweenService:Create(cc, TweenInfo.new(0.3), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = WHITE3 }):Play()
	task.delay(0.35, cc.Destroy, cc)
	if stageFolder then stageFolder:Destroy(); stageFolder = nil end
	-- everything comes back at once, right as the scene ends (not whenever the hide loops next wake up)
	LocalHide.Release("CatchHatch")
	LocalHide.Release("CatchHatchFade")
	ClearView.Stop("hatch")
	hideCharacter(false)
	finish()
end

-- 2026-12-15: if the hatch ever errors, don't leave the world hidden, the camera locked and the messages held
local function safeHatch(catch)
	local ok, err = xpcall(hatch, debug.traceback, catch)
	if ok then return end
	warn("[CatchCinema] hatch failed: " .. tostring(err))
	if stageFolder then stageFolder:Destroy(); stageFolder = nil end
	local cc = camera:FindFirstChild("CatchTint")
	if cc then cc:Destroy() end
	if camConn then camConn:Disconnect(); camConn = nil end
	LocalHide.Release("CatchHatch")
	LocalHide.Release("CatchHatchFade")
	ClearView.Stop("hatch")
	hideCharacter(false)
	finish()
end

function CatchCinema.EndTug(won: boolean, catch)
	if not won or type(catch) ~= "table" or catch.Full then
		finish()
		return
	end
	ClearView.Stop("tug") -- the hatch fades its own blockers (ClearView "hatch", round the egg)
	task.spawn(safeHatch, catch)
end

-- Studio preview (UIController's Z key used the old reveal)
CatchCinema._hatch = function(catch)
	barsIn()
	task.spawn(safeHatch, catch)
end

return CatchCinema
