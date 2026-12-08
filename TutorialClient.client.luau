--[[
	TutorialClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 8: what guides you through the tutorial (the server decides when a step is done):
	  - a glowing trail (Beam) from your frog to the next goal, and a bouncing arrow over it
	  - Grandpa Toad's short line for each step (Tutorial.Dialogue, tap or wait to close)
	  - Grandpa Toad's gift (step 7): confetti, then the Starter Pack popup
	  - confetti when you evolve for free (Tadpole -> Frog at 100 👅)
	The objective banner itself is filled by UIController (OBJECTIVES).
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
	"Ribbit! Point at a fly and YOINK it with your tongue! (E or click)",
	"Every bug makes your tongue longer. Yoink 5 more!",
	"See that duckling? Yoink it, then HOLD to pull it in!",
	"Bring it home! Walk into YOUR pond (follow the glow).",
	"Critters earn coins! Grab a lollipop at the gym, it's only 1 coin.",
	"Stand on the pink pad to lick it and get STRONG!",
	"Come see me in the middle of town, I have a gift for you!",
	"Grow your tongue to 100 to open the Garden up the stairs!",
	"You did it! The Garden is open. Hold Jump to Super Hop!",
}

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
	local label = dialogue:FindFirstChild("Texte")
	if label then label.Text = text end
	tutoGui.Enabled = true
	dialogue.Visible = true
	Sfx.Play("Pop", 0.8, 0.4)
	task.delay(seconds or 7, function()
		if my == sayToken then dialogue.Visible = false end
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
local beam = Instance.new("Beam")
beam.Attachment1 = targetAtt
beam.Color = ColorSequence.new(PINK, Color3.fromRGB(255, 210, 63))
beam.Transparency = NumberSequence.new(0.15, 0.5)
beam.LightEmission = 1
beam.Width0, beam.Width1 = 0.6, 0.6
beam.FaceCamera = true
beam.Segments = 24
beam.Enabled = false
beam.Parent = guide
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
		return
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
		say("A gift for you: Golden Flies, +" .. tostring(a) .. " 👅! Grow your tongue to 100 to open the Garden!", 8)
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
