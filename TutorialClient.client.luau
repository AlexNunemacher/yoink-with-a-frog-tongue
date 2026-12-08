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
local LINES = {
	"Ribbit! Point at a fly, YOINK it (E or click), then HOLD to pull it in!",
	"Every bug makes your tongue longer. Catch 5 more!",
	"See that duckling? Yoink it, then HOLD to win the tug-of-war!",
	"Bring it home! Walk into YOUR pond (follow the glow).",
	"Critters earn coins! Grab a lollipop at the gym, it's only 1 coin.",
	"Stand on the pink pad to lick it and get STRONG!",
	"Come see me in the middle of town, I have a gift for you!",
	"Grow your tongue to 250 to open the Garden up the stairs!",
	"You did it! The Garden is open. Hold Jump to Super Hop!",
}

---------------------------------------------------------------- headline (Phase 10 style)
local HEADLINES = {
	{ "YOINK A FLY!", 1 }, { "CATCH 5 MORE BUGS!", 5 }, { "CATCH A CRITTER!", 1 }, { "PUT IT IN YOUR POND!", 1 },
	{ "BUY A LOLLIPOP!", 1 }, { "LICK TO TRAIN!", 1 }, { "VISIT GRANDPA TOAD!", 1 }, { "REACH 250 👅 TO OPEN THE GARDEN!", 250 },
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
local headline = bigText(68, 0)
local subline = bigText(28, 92, Color3.fromRGB(255, 240, 200))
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
hints.Position = UDim2.new(0, 18, 0.26, 0)
hints.Size = UDim2.fromOffset(300, 150)
hints.Parent = head
local hintScale = Instance.new("UIScale")
hintScale.Parent = hints
local function keyHint(key: string, words: string, y: number)
	local box = Instance.new("TextLabel")
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.Position = UDim2.fromOffset(0, y)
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
	t.Position = UDim2.fromOffset(box.Size.X.Offset + 12, y)
	t.Size = UDim2.fromOffset(200, 62)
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
keyHint("HOLD", "PULL", 74)

-- a bouncing pointing hand on the mobile YOINK button
local hand = Instance.new("TextLabel")
hand.BackgroundColor3 = Color3.fromRGB(150, 80, 255)
hand.Size = UDim2.fromOffset(96, 96)
hand.AnchorPoint = Vector2.new(0.5, 1)
hand.FontFace = FONT
hand.TextSize = 54
hand.Text = "👇"
hand.Visible = false
local hc = Instance.new("UICorner")
hc.CornerRadius = UDim.new(1, 0)
hc.Parent = hand
local hs = Instance.new("UIStroke")
hs.Color = Color3.new(1, 1, 1)
hs.Thickness = 4
hs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
hs.Parent = hand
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
	subline.Text = "🐸 " .. text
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
local function confetti()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Confetti"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 60
	gui.Parent = pg
	local colors = { PINK, Color3.fromRGB(255, 210, 63), Color3.fromRGB(124, 255, 107), Color3.fromRGB(90, 200, 255), Color3.fromRGB(200, 120, 255) }
	for _ = 1, 70 do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = colors[math.random(#colors)]
		f.Size = UDim2.fromOffset(math.random(8, 14), math.random(12, 20))
		f.Position = UDim2.new(math.random(), 0, -0.05, 0)
		f.Rotation = math.random(0, 360)
		f.Parent = gui
		local t = math.random(18, 32) / 10
		TweenService:Create(f, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(f.Position.X.Scale + (math.random() - 0.5) * 0.3, 0, 1.05, 0),
			Rotation = f.Rotation + math.random(-540, 540),
		}):Play()
	end
	task.delay(3.4, gui.Destroy, gui)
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
local chevFolder = Instance.new("Folder")
chevFolder.Name = "TutorialChevrons"
chevFolder.Parent = workspace
local CHEVRONS, GAP = 12, 4
local chevrons = {}
for i = 1, CHEVRONS do
	local m = Instance.new("Model")
	for _, side in { -1, 1 } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 214, 40)
		p.Size = Vector3.new(0.45, 0.12, 1.5)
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
	return if hit then hit.Position + Vector3.new(0, 0.12, 0) else pos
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
			local base = groundAt(from + dir * d)
			local cf = CFrame.lookAt(base, base + dir)
			for _, p in m:GetChildren() do
				local side = p:GetAttribute("Side")
				-- two bars meeting at the front: a ">" pointing forward
				p.CFrame = cf * CFrame.new(side * 0.45, 0, 0.1) * CFrame.Angles(0, side * math.rad(-40), 0)
				p.Transparency = math.clamp((d - (len - 8)) / 6, 0, 0.8)
			end
			m.Parent = chevFolder
		end
	end
end
local arrowGui = Instance.new("BillboardGui")
arrowGui.Size = UDim2.fromOffset(64, 64)
arrowGui.AlwaysOnTop = true
arrowGui.Adornee = guide
arrowGui.Enabled = false
arrowGui.Parent = pg
local arrow = Instance.new("ImageLabel")
local source = tutoGui:FindFirstChild("Fleche")
arrow.Image = source and source.Image or ""
arrow.Rotation = source and source.Rotation or 180
arrow.BackgroundTransparency = 1
arrow.Size = UDim2.fromScale(1, 1)
arrow.Parent = arrowGui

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
	if done <= 1 then return nearest("Bug") end
	if done == 2 then return nearest("Critter") end
	if done == 3 then
		if #(snap.Carried or {}) == 0 then return nearest("Critter") end -- lost it? catch another
		local pond = player:GetAttribute("Pond")
		local p = pond and partPos({ "Map", "PlayerPonds", "Pond_" .. pond, "IncomeAnchor" })
		return p and Vector3.new(p.X, 7, p.Z)
	end
	if done == 4 or done == 5 then return partPos({ "Map", "Shops", "LollipopGym", "PromptAnchor" }) end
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
		-- finished: only Grandpa's last line (while it's showing)
		headline.Text = ""
		hints.Visible, hand.Visible = false, false
		head.Enabled = subline.TextTransparency < 0.99
		return
	end
	-- headline: objective + progress, hints and the hand for the yoinking steps
	local step = HEADLINES[done + 1]
	if step then
		local prog = math.min((current and current.TutorialProgress) or 0, step[2])
		local txt = step[1] .. (if step[2] > 1 then '  <font color="#FFD23F">' .. prog .. " / " .. step[2] .. "</font>" else "")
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
	arrowGui.Enabled = has
	arrowGui.StudsOffset = Vector3.new(0, 3.5 + math.sin(now * 5) * 0.6, 0)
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
	if done == FINAL - 1 and os.clock() - lastGift < 3 then return end
	if first and done >= FINAL then return end -- returning players: nothing to say
	if snap.Settings and snap.Settings.PasserTuto and done >= FINAL then return end
	local line = LINES[done + 1]
	if line then
		if not first and done > 0 then Sfx.Play("Unlock", 1.1, 0.5) end
		say(line, if done >= FINAL then 6 else 9)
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
		say("A gift for you: Golden Flies, +" .. tostring(a) .. " 👅! Grow your tongue to 250 to open the Garden!", 8)
		task.delay(4, function()
			local pack = pg:FindFirstChild("MenuStarterPack")
			local toggle = pack and pack:FindFirstChild("Basculer")
			if toggle then toggle:Fire(true) end
		end)
	elseif kind == "Frog" then
		confetti()
		Sfx.Play("Perfect", 1, 0.6)
		local unlocks = if type(b) == "table" then table.concat(b, ", ") else ""
		say("You evolved into a " .. tostring(a) .. "! Unlocked: " .. unlocks .. ". Hold Jump to hop higher!", 7)
	end
end)
