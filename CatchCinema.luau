--[[
	CatchCinema (ReplicatedStorage.CatchCinema, ModuleScript, client only, used by YoinkClient)
	Phase 10: catching something is a big deal.
	  BeginTug(info, target) : black letterbox bars slide in, the camera locks on your frog and what you grabbed,
	                           the HUD hides; the top bar shows your luck ("🍀 Luck x2 🍀") and what it is
	                           ("UNCOMMON · 1 in 7"). info = the Yoink remote's result.
	  Shake()                : a little camera kick on every pull
	  EndTug(won, catch)     : lost -> back to normal. Won: EVERY catch (bug, power-up, critter) hatches from a 3D voxel
	                           egg: HatchShow runs that whole show (beats, effects, camera, reveal); this module keeps
	                           the HUD, the letterbox bars, the messages and the camera lock round it.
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

-- 2026-12-22: the bars' own layer covers the whole glass (they stopped short beside a phone's notch)
local film = frame(gui, { Name = "Film", BackgroundTransparency = 1, ZIndex = 5 })
require(ReplicatedStorage:WaitForChild("UIResponsive")).CoverScreen(film)
local top = frame(film, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, -BAR), ZIndex = 5 })
local bottom = frame(film, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, 1), ZIndex = 5 })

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
-- 2026-12-17 launch audit: the world's BillboardGuis are kept in a set, so a catch no longer scans the whole workspace
-- (that scan cost tens of ms on every catch start)
local worldBillboards: { [BillboardGui]: boolean } = {}
local function noteBillboard(d: Instance)
	if d:IsA("BillboardGui") then worldBillboards[d] = true end
end
workspace.DescendantAdded:Connect(noteBillboard)
workspace.DescendantRemoving:Connect(function(d) worldBillboards[d :: any] = nil end)
task.spawn(function()
	for i, d in workspace:GetDescendants() do
		noteBillboard(d)
		if i % 4000 == 0 then task.wait() end
	end
end)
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
	for b in worldBillboards do
		if b.Parent and b.Enabled and not (yo and b:IsDescendantOf(yo)) then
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
	TweenService:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { FieldOfView = 61 }):Play() -- 2026-12-17 (owner: "zoom the camera out a little bit"): was 55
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
		local back = a - dir * (8.5 + dist * 0.24) + side * (4 + dist * 0.13)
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

local function finish()
	busy = false
	tugOn = false
	Notify.SetHold("Catch", false) -- the queued messages now play one at a time
	game:GetService("SoundService"):SetAttribute("MusicMood", nil) -- v162s: back to the area's music
	luckLabel.Visible, tierLabel.Visible, continueLabel.Visible = false, false, false
	unlockCamera()
	barsOut()
	if focusCount == 0 then showHud() end -- still training? keep the screen clean
end

local function waitForClick(seconds: number, alive: (() -> boolean)?)
	local input = UserInputService.PreferredInput
	continueLabel.Text = if input == Enum.PreferredInput.Touch then "TAP TO CONTINUE" elseif input == Enum.PreferredInput.Gamepad then "PRESS A TO CONTINUE" else "CLICK TO CONTINUE"
	local sc = continueLabel:FindFirstChild("UIScale") or Instance.new("UIScale")
	sc.Parent = continueLabel
	sc.Scale = screenScale() * 0.8 -- it shares the bottom bar with the rarity and the coins
	continueLabel.Visible = true
	local done = false
	local conn = UserInputService.InputBegan:Connect(function(i)
		local t = i.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
			or i.KeyCode == Enum.KeyCode.Space or i.KeyCode == Enum.KeyCode.ButtonA or i.KeyCode == Enum.KeyCode.Return then
			done = true
		end
	end)
	local t0 = os.clock()
	task.wait(0.4) -- don't skip by accident while still pulling
	while not done and os.clock() - t0 < seconds and not (alive and not alive()) do task.wait() end
	conn:Disconnect()
end

---------------------------------------------------------------- the egg hatch (everything you catch)
-- 2026-12-16: the show itself lives in HatchShow (timeline) and HatchFx (effects). This is only the frame round it.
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

local function hatch(catch)
	if busy then return end -- one at a time
	busy = true
	Notify.SetHold("Catch", true)
	hideHud(false)
	luckLabel.Visible, tierLabel.Visible = false, false
	-- the show moves the camera itself from here; unlockCamera (in finish) puts the old view back
	if camConn then camConn:Disconnect(); camConn = nil end
	savedFov = savedFov or camera.FieldOfView
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and not savedOffset then savedOffset = CFrame.new(root.Position):ToObjectSpace(camera.CFrame) end
	camera.CameraType = Enum.CameraType.Scriptable
	-- Run cleans up after itself even when a beat errors; the pcall is for the module not loading at all
	local ok, err = pcall(function()
		require(ReplicatedStorage:WaitForChild("HatchShow")).Run(catch, {
			gui = gui, frame = frame, text = text, BAR = BAR, waitForClick = waitForClick, hideCharacter = hideCharacter,
		})
	end)
	if not ok then
		warn("[CatchCinema] the egg show failed: " .. tostring(err))
		hideCharacter(false)
	end
	finish()
end

-- 2026-12-17 (playtest: "a 4.7 s egg for a fly"): Common and Uncommon bugs get no egg show, just YoinkClient's slurp
-- and "+N" pop. Rare+ bugs and power-ups keep a short egg that a click plays at 1.25x (HatchShow).
function CatchCinema.QuickBug(catch): boolean
	return type(catch) == "table" and catch.Type == "Bug" and (catch.Rarity == nil or catch.Rarity == "Common" or catch.Rarity == "Uncommon")
end

function CatchCinema.EndTug(won: boolean, catch)
	if won and CatchCinema.QuickBug(catch) and not catch.Full then
		if not busy then finish() end -- straight back to play: camera, bars and HUD return at once
		return
	end
	if not won or type(catch) ~= "table" or catch.Full then
		if busy then
			-- you respawned in the middle of an egg: the show stops at its next step and `hatch` finishes, once.
			-- (finish() here used to unlock the camera under a show that was still running)
			require(ReplicatedStorage:WaitForChild("HatchShow")).Abort()
			return
		end
		finish()
		return
	end
	task.spawn(hatch, catch)
	-- the hatch clears its own room (StageClear, 0.4 s): what the tug faded stays faded until that is done
	task.delay(0.5, function()
		if busy or not camConn then ClearView.Stop("tug") end
	end)
end

-- Studio preview (UIController's Z key used the old reveal)
CatchCinema._hatch = function(catch)
	barsIn()
	task.spawn(hatch, catch)
end

-- load the show (and the boss frogs, when they have something to prepare) a few seconds after you join, so the first catch
-- does not hitch
task.delay(6, function()
	pcall(require, ReplicatedStorage:WaitForChild("HatchShow"))
	pcall(function() require(ReplicatedStorage:WaitForChild("BossFrogScene", 5)).Preload() end)
end)

return CatchCinema
