--[[
	TutorialClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 8: what guides you through the tutorial (the server decides when a step is done):
	  - a glowing trail (Beam) from your frog to the next goal, and a bouncing arrow over it
	  - Grandpa Toad's short line for each step (Tutorial.Dialogue, tap or wait to close)
	  - Grandpa Toad's gift (step 7): confetti, then the Starter Pack popup
	  - confetti when you evolve for free (Tadpole -> Frog at 100 👅)
	Phase 10 restyle (References/Snipe For Animals 20-26): no more panel. The objective is a BIG white outlined
	headline at the top ("YOINK A FLY!  1 / 5"), Grandpa Toad's line sits under it, key hints on the left
	([E] YOINK, [HOLD] PULL), a bouncing pointing hand on the mobile YOINK button, and a trail of yellow
	chevrons on the ground to the goal (it replaced the glowing beam). HudObjective is hidden by UIController.
	Session 35 (References/2026-12-09 Polish Video: "nobody reads a slideshow tutorial"): every goal is at most four
	words ("Yoink a Fly!"), Grandpa Toad's long lines are gone, the chevrons are WHITE and float above the ground
	from your frog to the goal, which has a glowing ring on the floor (real Neon + particles + light). No emojis:
	the pointing hand is a real icon, confetti is a real ParticleEmitter burst, and every finished step reacts
	(sound + headline pop + a little camera shake + burst).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local tutoGui = pg:WaitForChild("Tutorial")
local dialogue = tutoGui:WaitForChild("Dialogue")

local FINAL = 8
local PINK = Color3.fromRGB(255, 92, 150)

-- Grandpa Toad's line for each step (index = finished steps + 1). Short, no text walls.
-- session 35: four words at most; the headline already says the goal, so only the last one is said
local LINES = { [9] = "Garden Unlocked!" }

---------------------------------------------------------------- headline (Phase 10 style)
local HEADLINES = {
	{ "Catch a Rare Critter!", 1 }, { "Yoink a Fly!", 1 }, { "Catch 5 Bugs!", 5 }, { "Place in your Pond!", 1 },
	{ "Buy a Lollipop!", 1 }, { "Lick for Tongue!", 1 }, { "Visit Grandpa Toad!", 1 }, { "Get 250 Tongue!", 250 },
}
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local OUTLINE = Color3.fromRGB(18, 18, 26)
local camera = workspace.CurrentCamera
local head = Instance.new("ScreenGui")
head.Name = "TutorialHeadline"
head.ResetOnSpawn = false
head.DisplayOrder = 8
head.Enabled = false
head.Parent = pg
local headScale = Instance.new("UIScale")
local root = Instance.new("Frame")
root.BackgroundTransparency = 1
root.AnchorPoint = Vector2.new(0.5, 0)
root.Position = UDim2.new(0.5, 0, 0, 70)
root.Size = UDim2.fromOffset(1000, 300)
root.Parent = head
headScale.Parent = root
local function bigText(size: number, y: number, color: Color3?)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = size
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextWrapped = true
	t.RichText = true
	t.AnchorPoint = Vector2.new(0.5, 0)
	t.Position = UDim2.new(0.5, 0, 0, y)
	t.Size = UDim2.fromOffset(1000, size * 1.25)
	local s = Instance.new("UIStroke")
	s.Color = OUTLINE
	s.Thickness = math.max(2.5, size / 10)
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = t
	t.Parent = root
	return t
end
local headline = bigText(72, 0)
headline:FindFirstChildOfClass("UIStroke").Thickness = 8 -- the thick black outline of the reference ("Buy a Trail!")
local subline = bigText(44, 96, Color3.fromRGB(255, 230, 90))
subline.Size = UDim2.fromOffset(820, 80)
-- start empty and hidden (a new TextLabel says "Label", which showed mid-screen after the tutorial)
headline.Text, subline.Text = "", ""
subline.TextTransparency = 1
subline:FindFirstChildOfClass("UIStroke").Transparency = 1
local function popHeadline()
	local s = headline:FindFirstChild("UIScale") or Instance.new("UIScale")
	s.Parent = headline
	s.Scale = 1.35
	TweenService:Create(s, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- key hints on the left (desktop / gamepad), like "W ZOOM IN" in the references
local hints = Instance.new("Frame")
hints.BackgroundTransparency = 1
-- session 35: under the headline, side by side (on the left they covered the Frogedex / Quests buttons)
hints.AnchorPoint = Vector2.new(0.5, 0)
hints.Position = UDim2.new(0.5, 0, 0, 178)
hints.Size = UDim2.fromOffset(470, 62)
hints.Parent = head
local hintScale = Instance.new("UIScale")
hintScale.Parent = hints
local function keyHint(key: string, words: string, x: number)
	local box = Instance.new("TextLabel")
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.Position = UDim2.fromOffset(x, 0)
	box.Size = UDim2.fromOffset(if #key > 1 then 104 else 62, 62)
	box.FontFace = FONT
	box.TextSize = if #key > 1 then 24 else 36
	box.TextColor3 = OUTLINE
	box.Text = key
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = box
	local s = Instance.new("UIStroke")
	s.Color = OUTLINE
	s.Thickness = 4
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = box
	box.Parent = hints
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = 32
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Position = UDim2.fromOffset(x + box.Size.X.Offset + 12, 0)
	t.Size = UDim2.fromOffset(130, 62)
	t.Text = words
	local ts = Instance.new("UIStroke")
	ts.Color = OUTLINE
	ts.Thickness = 3
	ts.Parent = t
	t.Parent = hints
end
local UserInputService = game:GetService("UserInputService")
local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
keyHint("E", "YOINK", 0)
keyHint("HOLD", "PULL", 230)

-- a bouncing pointing hand on the mobile YOINK button
-- a real icon (CheckUIIcons "Golden Cursor 1st Outline"), turned to point down at the button
local hand = Instance.new("ImageLabel")
hand.BackgroundTransparency = 1
hand.Image = "rbxassetid://104779476695014"
hand.Size = UDim2.fromOffset(84, 84)
hand.AnchorPoint = Vector2.new(0.5, 1)
hand.Rotation = 225
hand.Visible = false
hand.Parent = head

---------------------------------------------------------------- dialogue
local closeBtn = dialogue:FindFirstChild("Fermer") or Instance.new("TextButton")
closeBtn.Name = "Fermer"
closeBtn.BackgroundTransparency = 1
closeBtn.Text = ""
closeBtn.Size = UDim2.fromScale(1, 1)
closeBtn.ZIndex = 20
closeBtn.Parent = dialogue
local sayToken = 0
local function say(text: string, seconds: number?)
	sayToken += 1
	local my = sayToken
	-- Phase 10: Grandpa Toad talks under the headline (the old panel stays hidden)
	dialogue.Visible = false
	subline.Text = text
	popHeadline()
	subline.TextTransparency = 0
	subline:FindFirstChildOfClass("UIStroke").Transparency = 0
	head.Enabled = true
	Sfx.Play("Pop", 0.8, 0.4)
	task.delay(seconds or 7, function()
		if my == sayToken then
			TweenService:Create(subline, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			TweenService:Create(subline:FindFirstChildOfClass("UIStroke"), TweenInfo.new(0.4), { Transparency = 1 }):Play()
		end
	end)
end
closeBtn.Activated:Connect(function()
	sayToken += 1
	dialogue.Visible = false
end)

---------------------------------------------------------------- confetti
-- session 35: real VFX (ParticleEmitters) instead of UI rectangles: a confetti burst + sparkles around the frog
local function burst(big: boolean)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local a = Instance.new("Attachment")
	a.Position = Vector3.new(0, 2, 0)
	a.Parent = hrp
	local confettiFx = Instance.new("ParticleEmitter")
	confettiFx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	confettiFx.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PINK), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 63)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(124, 255, 107)), ColorSequenceKeypoint.new(0.75, Color3.fromRGB(90, 200, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 120, 255)),
	})
	confettiFx.LightEmission = 0.6
	confettiFx.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.2) })
	confettiFx.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.1), NumberSequenceKeypoint.new(1, 1) })
	confettiFx.Lifetime = NumberRange.new(1, 1.8)
	confettiFx.Speed = NumberRange.new(18, 30)
	confettiFx.SpreadAngle = Vector2.new(60, 60)
	confettiFx.EmissionDirection = Enum.NormalId.Top
	confettiFx.Acceleration = Vector3.new(0, -30, 0)
	confettiFx.Drag = 1.5
	confettiFx.Rotation = NumberRange.new(0, 360)
	confettiFx.RotSpeed = NumberRange.new(-200, 200)
	confettiFx.Rate = 0
	confettiFx.Parent = a
	local ring = Instance.new("ParticleEmitter")
	ring.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	ring.Color = ColorSequence.new(Color3.fromRGB(255, 240, 150))
	ring.LightEmission = 1
	ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
	ring.Lifetime = NumberRange.new(0.4, 0.7)
	ring.Speed = NumberRange.new(14, 18)
	ring.SpreadAngle = Vector2.new(180, 0)
	ring.EmissionDirection = Enum.NormalId.Front
	ring.Shape = Enum.ParticleEmitterShape.Sphere
	ring.Rate = 0
	ring.Parent = a
	confettiFx:Emit(if big then 90 else 40)
	ring:Emit(if big then 40 else 20)
	game:GetService("Debris"):AddItem(a, 2.5)
end
-- a little camera shake (the reaction rule: sound + pop + shake)
local function shake(power: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.28 do
			local k = power * (1 - (os.clock() - t0) / 0.28)
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
			RunService.RenderStepped:Wait()
		end
		hum.CameraOffset = Vector3.zero
	end)
end
local function confetti()
	burst(true)
	shake(0.6)
end

---------------------------------------------------------------- guide: trail + arrow
local guide = Instance.new("Part")
guide.Name = "TutorialTarget"
guide.Size = Vector3.new(1, 1, 1)
guide.Transparency = 1
guide.Anchored, guide.CanCollide, guide.CanQuery, guide.CanTouch = true, false, false, false
guide.Parent = workspace
local targetAtt = Instance.new("Attachment")
targetAtt.Parent = guide
-- Phase 10: yellow chevrons on the ground lead the way (they slide toward the goal)
local beam = { Enabled = false } -- (the old Beam; kept as a flag)
local chevFolder = Instance.new("Model") -- a Model, so the Highlight outline works
chevFolder.Name = "TutorialChevrons"
chevFolder.Parent = workspace
-- a dark outline so the white chevrons also read on the white plaza
local chevOutline = Instance.new("Highlight")
chevOutline.FillTransparency = 1
chevOutline.OutlineColor = Color3.fromRGB(20, 45, 80)
chevOutline.OutlineTransparency = 0.15
chevOutline.DepthMode = Enum.HighlightDepthMode.Occluded
chevOutline.Adornee = chevFolder
chevOutline.Parent = chevFolder
local CHEVRONS, GAP = 14, 4
local chevrons = {}
for i = 1, CHEVRONS do
	local m = Instance.new("Model")
	for _, side in { -1, 1 } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon -- white chevrons that glow a little (reference: "Buy a Trail!")
		p.Color = Color3.fromRGB(235, 245, 255)
		p.Size = Vector3.new(0.65, 0.22, 2.4)
		p:SetAttribute("Side", side)
		p.Parent = m
	end
	m.Parent = nil
	chevrons[i] = m
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundAt(pos: Vector3): Vector3
	rayParams.FilterDescendantsInstances = { chevFolder, player.Character, workspace:FindFirstChild("Yoinkables") }
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), rayParams)
	return if hit then hit.Position + Vector3.new(0, 0.15, 0) else pos
end
local function drawChevrons(from: Vector3, to: Vector3, now: number)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = flat.Magnitude
	if len < 10 then
		for _, m in chevrons do m.Parent = nil end
		return
	end
	local dir = flat.Unit
	local offset = (now * 5) % GAP
	for i, m in chevrons do
		local d = 3 + (i - 1) * GAP + offset
		if d > len - 2 then
			m.Parent = nil
		else
			-- they float a bit over the ground and bob in a wave toward the goal
			local base = groundAt(from + dir * d) + Vector3.new(0, 1.1 + math.sin(now * 4 - d * 0.5) * 0.18, 0)
			local cf = CFrame.lookAt(base, base + dir)
			for _, p in m:GetChildren() do
				local side = p:GetAttribute("Side")
				-- the two arms meet at the tip, in front: a wide ">" pointing at the goal
				local a = math.rad(52)
				p.CFrame = cf * CFrame.new(side * 1.2 * math.sin(a), 0, 1.2 * math.cos(a)) * CFrame.Angles(0, side * a, 0)
				-- fade in near the frog, fade out at the ring
				p.Transparency = math.max(math.clamp((d - (len - 8)) / 6, 0, 0.8), math.clamp(1 - (d - 3) / 4, 0, 1) * 0.8)
			end
			m.Parent = chevFolder
		end
	end
end
-- session 35: a glowing ring on the floor at the goal (replaced the bouncing arrow), real VFX:
-- Neon segments, rising sparkles (ParticleEmitter) and a light
local CYAN = Color3.fromRGB(70, 230, 255)
local ringModel = Instance.new("Model")
ringModel.Name = "TutorialRing"
local ringCenter = Instance.new("Part")
ringCenter.Name = "Center"
ringCenter.Size = Vector3.new(0.2, 0.2, 0.2)
ringCenter.Transparency = 1
ringCenter.Anchored, ringCenter.CanCollide, ringCenter.CanQuery, ringCenter.CanTouch = true, false, false, false
ringCenter.Parent = ringModel
local SEGS, RADIUS = 22, 3.4
local ringSegs = {}
for i = 1, SEGS do
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = CYAN
	p.Size = Vector3.new(0.45, 0.14, 2 * math.pi * RADIUS / SEGS + 0.05)
	p.Parent = ringModel
	ringSegs[i] = p
end
local ringAtt = Instance.new("Attachment")
ringAtt.Parent = ringCenter
local ringFx = Instance.new("ParticleEmitter")
ringFx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
ringFx.Color = ColorSequence.new(CYAN, Color3.new(1, 1, 1))
ringFx.LightEmission = 1
ringFx.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
ringFx.Transparency = NumberSequence.new(0.1, 1)
ringFx.Lifetime = NumberRange.new(0.8, 1.3)
ringFx.Speed = NumberRange.new(2, 4)
ringFx.EmissionDirection = Enum.NormalId.Top
ringFx.Shape = Enum.ParticleEmitterShape.Disc
ringFx.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
ringFx.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
ringFx.Rate = 18
ringFx.Parent = ringAtt
local ringLight = Instance.new("PointLight")
ringLight.Color = CYAN
ringLight.Range = 10
ringLight.Brightness = 1.6
ringLight.Parent = ringCenter
local arrowGui = { Enabled = false } -- (the old billboard arrow; kept as a flag)
local function drawRing(at: Vector3?, now: number)
	if not at then
		ringModel.Parent = nil
		return
	end
	local base = groundAt(at)
	ringCenter.CFrame = CFrame.new(base + Vector3.new(0, 0.05, 0))
	ringAtt.WorldCFrame = CFrame.new(base + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, 0)
	local pulse = 1 + math.sin(now * 4) * 0.06
	for i, p in ringSegs do
		local a = (i - 0.5) / SEGS * math.pi * 2 + now * 0.6
		p.CFrame = CFrame.new(base) * CFrame.Angles(0, a, 0) * CFrame.new(RADIUS * pulse, 0.05, 0)
		p.Transparency = 0.05 + (math.sin(now * 5 + i * 0.6) + 1) * 0.12
	end
	ringModel.Parent = chevFolder
end

local function rootPart(): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function nearest(kind: string): Vector3?
	local root = rootPart()
	local folder = workspace:FindFirstChild("Yoinkables")
	if not (root and folder) then return nil end
	local best, bd
	for _, m in folder:GetChildren() do
		if m:GetAttribute("Type") == kind and not m:GetAttribute("Busy") then
			local base = m:GetAttribute("Base")
			local p = if typeof(base) == "CFrame" then base.Position else m:GetPivot().Position
			local d = (p - root.Position).Magnitude
			if not bd or d < bd then best, bd = p, d end
		end
	end
	return best
end
local function partPos(path: { string }): Vector3?
	local o: Instance? = workspace
	for _, n in path do
		o = o and o:FindFirstChild(n)
	end
	if not o then return nil end
	return if o:IsA("BasePart") then o.Position elseif o:IsA("Model") then o:GetPivot().Position else nil
end
-- where the next goal is, for "finished" steps done
local function goalFor(done: number, snap): Vector3?
	-- v163k: the rare critter comes first, then the fly and 5 bugs
	if done == 0 then return nearest("Critter") end
	if done <= 2 then return nearest("Bug") end
	if done == 3 then
		-- 2026-12-15: critters wait in the Inventory now; at the pond the PLACE BEST button (PondClient) puts them in
		if #(snap.Inventory or {}) == 0 then return nearest("Critter") end -- sold it? catch another
		local pond = player:GetAttribute("Pond")
		local p = pond and partPos({ "Map", "PlayerPonds", "Pond_" .. pond, "IncomeAnchor" })
		return p and Vector3.new(p.X, 7, p.Z)
	end
	-- v163j (owner: "make the arrows direct them to the gym, then the lolipop to lick"): buy step -> the gym ring
	-- (walking in opens the shop), lick step -> the lollipop on the lick pad
	if done == 4 then return partPos({ "Map", "Shops", "LollipopGym", "Ring" }) or partPos({ "Map", "Shops", "LollipopGym", "PromptAnchor" }) end
	if done == 5 then return partPos({ "Map", "Shops", "LollipopGym", "PromptAnchor" }) end
	if done == 6 then return partPos({ "Map", "Hub", "GrandpaToad_Placeholder", "PromptAnchor" }) end
	if done == 7 then return partPos({ "Map", "Zone2_Garden", "Gate" }) end
	return nil
end

local current -- latest snapshot
local lastTarget = 0
RunService.Heartbeat:Connect(function()
	local root = rootPart()
	local done = current and current.Tutorial or FINAL
	if not root or done >= FINAL then
		beam.Enabled, arrowGui.Enabled = false, false
		for _, m in chevrons do m.Parent = nil end
		drawRing(nil, 0)
		-- finished: only Grandpa's last line (while it's showing)
		headline.Text = ""
		hints.Visible, hand.Visible = false, false
		head.Enabled = subline.TextTransparency < 0.99
		return
	end
	-- headline: objective + progress, hints and the hand for the yoinking steps
	-- v163g (new-player test): buying the lolly puts you on the pad, frozen, and the gym panel covered the headline;
	-- the kid stood there 20 s. Once licking is done, the headline says "Press LEAVE!" under the panel and the hand
	-- points at LEAVE.
	local gymGui = pg:FindFirstChild("GymTraining")
	local leaveBtn = if gymGui and gymGui.Enabled then gymGui:FindFirstChild("Leave") else nil
	local onPad = leaveBtn ~= nil and leaveBtn:IsA("GuiObject") and leaveBtn.Visible and done >= 6
	local headFrame = headScale.Parent :: Frame -- the headline frame (root here is the frog)
	headFrame.Position = UDim2.new(0.5, 0, 0, if onPad then 250 * headScale.Scale else 70)
	local step = HEADLINES[done + 1]
	if step then
		local prog = math.min((current and current.TutorialProgress) or 0, step[2])
		local txt = step[1] .. (if step[2] > 1 then '  <font color="#FFD23F">' .. prog .. " / " .. step[2] .. "</font>" else "")
		if onPad then txt = "Press LEAVE!" end
		if headline.Text ~= txt then
			local changed = headline:GetAttribute("Step") ~= done
			headline.Text = txt
			headline:SetAttribute("Step", done)
			if changed then popHeadline() end
		end
	end
	local v = camera.ViewportSize
	headScale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 720), 0.45, 1)
	hintScale.Scale = headScale.Scale
	local cinema = pg:FindFirstChild("CatchCinema")
	head.Enabled = not (cinema and cinema.Enabled) -- the catch cinematic owns the screen
	local yoinking = done <= 2
	hints.Visible = yoinking and not touch
	local mobile = pg:FindFirstChild("HudMobile")
	local btn = mobile and mobile.Enabled and mobile:FindFirstChild("Yoink", true)
	if yoinking and btn and btn:IsA("GuiObject") and btn.Visible then
		local inset = game:GetService("GuiService"):GetGuiInset()
		hand.Visible = true
		hand.Position = UDim2.fromOffset(btn.AbsolutePosition.X + btn.AbsoluteSize.X / 2,
			btn.AbsolutePosition.Y + inset.Y - 8 - math.abs(math.sin(os.clock() * 4)) * 18)
	elseif onPad then
		local inset = game:GetService("GuiService"):GetGuiInset()
		local y = leaveBtn.AbsolutePosition.Y + (if gymGui.IgnoreGuiInset then 0 else inset.Y) -- both GUIs share this space (checked in play)
		hand.Visible = true
		hand.Position = UDim2.fromOffset(leaveBtn.AbsolutePosition.X + leaveBtn.AbsoluteSize.X / 2, y - 8 - math.abs(math.sin(os.clock() * 4)) * 18)
	else
		hand.Visible = false
	end
	local now = os.clock()
	if now - lastTarget > 0.3 then -- bugs move and respawn: re-pick a few times a second
		lastTarget = now
		local goal = goalFor(done, current)
		guide:SetAttribute("Has", goal ~= nil)
		if goal then guide.Position = goal end
	end
	local has = guide:GetAttribute("Has") == true
	-- the trail starts at the frog's root
	local att = root:FindFirstChild("TutorialAttach") or Instance.new("Attachment")
	if att.Parent ~= root then
		att.Name = "TutorialAttach"
		att.Parent = root
	end
	beam.Attachment0 = att
	local far = has and (guide.Position - root.Position).Magnitude > 10
	beam.Enabled = far
	if far then drawChevrons(root.Position, guide.Position, now) else for _, m in chevrons do m.Parent = nil end end
	drawRing(if has then guide.Position else nil, now)
end)

---------------------------------------------------------------- step changes
local shownFor = -1
local lastGift = 0 -- the gift message already says what's next (step 8), so don't cover it
local function onData(snap)
	current = snap
	local done = math.clamp(snap.Tutorial or 0, 0, FINAL)
	if done == shownFor then return end
	local first = shownFor == -1
	shownFor = done
	-- every finished step reacts: a sound, the headline pops, a burst and a little shake
	if not first and done > 0 then
		Sfx.Play("Unlock", 1.1, 0.5)
		burst(done >= FINAL)
		shake(0.35)
	end
	if done == FINAL - 1 and os.clock() - lastGift < 3 then return end
	if first and done >= FINAL then return end -- returning players: nothing to say
	if snap.Settings and snap.Settings.PasserTuto and done >= FINAL then return end
	local line = LINES[done + 1]
	if line then
		say(line, 6)
	end
end
ClientData.Changed:Connect(onData)
task.spawn(function() onData(ClientData.Get()) end)

---------------------------------------------------------------- gifts and free evolutions
remotes:WaitForChild("TutorialFx").OnClientEvent:Connect(function(kind, a, b)
	if kind == "Gift" then
		lastGift = os.clock()
		confetti()
		Sfx.Play("Perfect", 1, 0.6)
		say("Gift: +" .. tostring(a) .. " Tongue!", 5)
		task.delay(4, function()
			local pack = pg:FindFirstChild("MenuStarterPack")
			local toggle = pack and pack:FindFirstChild("Basculer")
			if toggle then toggle:Fire(true) end
		end)
	elseif kind == "Frog" then
		confetti()
		Sfx.Play("Perfect", 1, 0.6)
		say("You're a " .. tostring(a) .. "!", 5)
	end
end)
