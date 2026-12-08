--[[
	YoinkClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 3: what the player feels when yoinking. The server (YoinkService) makes every decision.
	  - picks the target nearest the cursor (or nearest in front on touch) inside your reach, and outlines it
	  - Perfect Yoink ring on critters (shrinks every RING_CYCLE; click when it hugs the target)
	  - draws the tongue (yours instantly, other players' from YoinkFx)
	  - tug-of-war: tap / click / Space / A to pull, meter from TugUpdate
	  - floating "+1 👅" text, bug and critter bobbing
	Inputs: left click, E, gamepad R2, the mobile YOINK button.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local YoinkRemote = remotes:WaitForChild("Yoink")
local TugTap = remotes:WaitForChild("TugTap")
local TugUpdate = remotes:WaitForChild("TugUpdate")
local TugEnd = remotes:WaitForChild("TugEnd")
local YoinkFx = remotes:WaitForChild("YoinkFx")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local tugGui = pg:WaitForChild("TugMeter")
local tir, anneau = tugGui:WaitForChild("Tir"), tugGui:WaitForChild("Anneau")
local fill, valeur, duel = tir.Barre.Remplissage, tir.Barre.Valeur, tir.Duel
local ring, ringStroke, cibleStroke = anneau.Retrecit, anneau.Retrecit.Contour, anneau.Cible.Contour

local PINK = Color3.fromRGB(255, 110, 160)
local GREEN = Color3.fromRGB(124, 255, 107)
local WHITE = Color3.new(1, 1, 1)

---------------------------------------------------------------- helpers
local function mouthCFrame(char: Model?)
	local head = char and char:FindFirstChild("Head")
	return head and head.CFrame * CFrame.new(0, -0.3, -0.55)
end

local function popText(worldPos: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(worldPos)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextSize = 30
	t.Text = text
	t.TextColor3 = color
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(25, 15, 35)
	s.Parent = t
	t.Parent = bb
	anchor.Parent = workspace
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(1, anchor.Destroy, anchor)
end

---------------------------------------------------------------- the tongue
-- returns a handle with :Release() that retracts it; follows the mouth while it's out
local function drawTongue(char: Model, getTarget: () -> Vector3, holdUntilReleased: boolean)
	local tongue = Instance.new("Part")
	tongue.Name = "Tongue"
	tongue.Anchored, tongue.CanCollide, tongue.CanQuery, tongue.CanTouch, tongue.CastShadow = true, false, false, false, false
	tongue.Color = PINK
	tongue.Material = Enum.Material.SmoothPlastic
	tongue.Size = Vector3.new(0.38, 0.38, 0.1)
	local tip = tongue:Clone()
	tip.Name = "TongueTip"
	tip.Shape = Enum.PartType.Ball
	tip.Size = Vector3.new(0.8, 0.8, 0.8)
	tongue.Parent = workspace
	tip.Parent = workspace

	local t0 = os.clock()
	local releasedAt = if holdUntilReleased then nil else t0 + Config.TONGUE_OUT + 0.03
	local handle = {}
	function handle.Release() if not releasedAt then releasedAt = os.clock() end end

	local conn
	conn = RunService.RenderStepped:Connect(function()
		local mouth = mouthCFrame(char)
		if not mouth or not char.Parent then
			conn:Disconnect(); tongue:Destroy(); tip:Destroy(); return
		end
		local now = os.clock()
		local reach -- 0..1 how far out the tongue is
		if releasedAt and now >= releasedAt then
			reach = 1 - math.clamp((now - releasedAt) / Config.TONGUE_BACK, 0, 1)
			if reach <= 0 then conn:Disconnect(); tongue:Destroy(); tip:Destroy(); return end
		else
			reach = math.clamp((now - t0) / Config.TONGUE_OUT, 0, 1)
		end
		local from = mouth.Position
		local to = from:Lerp(getTarget(), reach)
		local len = math.max((to - from).Magnitude, 0.1)
		tongue.Size = Vector3.new(0.38, 0.38, len)
		tongue.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len / 2)
		tip.CFrame = CFrame.new(to)
	end)
	return handle
end

---------------------------------------------------------------- bobbing (client only, the server keeps them still)
local bobbers = {}
local function track(m: Instance)
	if m:IsA("Model") then bobbers[m] = math.random() * 10 end
end
CollectionService:GetInstanceAddedSignal("Yoinkable"):Connect(track)
CollectionService:GetInstanceRemovedSignal("Yoinkable"):Connect(function(m) bobbers[m] = nil end)
for _, m in CollectionService:GetTagged("Yoinkable") do track(m) end

---------------------------------------------------------------- targeting
local highlight = Instance.new("Highlight")
highlight.FillColor = PINK
highlight.FillTransparency = 0.55
highlight.OutlineColor = WHITE
highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
highlight.Name = "YoinkTarget"
-- parked in its own empty folder: with no Adornee a Highlight outlines its parent
local fxFolder = Instance.new("Folder")
fxFolder.Name = "LocalYoinkFx"
fxFolder.Parent = workspace
highlight.Parent = fxFolder

local ClientDataReady = false
task.spawn(function() ClientData.Get(); ClientDataReady = true end)

local target: Model? = nil
local tugging = false
local lastFire = 0
local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local function basePos(m: Model): Vector3
	local base = m:GetAttribute("Base")
	return if typeof(base) == "CFrame" then base.Position else m:GetPivot().Position
end

local function pickTarget(root: BasePart, reach: number): Model?
	local best, bestScore = nil, math.huge
	local pointer = if touchOnly then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
	for m in bobbers do
		if m.Parent and not m:GetAttribute("Busy") then
			local pos = basePos(m)
			local dist = (pos - root.Position).Magnitude
			if dist <= reach then
				local screen, onScreen = camera:WorldToViewportPoint(pos)
				if onScreen then
					local px = (Vector2.new(screen.X, screen.Y) - pointer).Magnitude
					-- mouse: must be near the cursor; touch: anything on screen, nearest wins
					local score = if touchOnly then dist + px * 0.02 else px
					if (touchOnly or px < 160) and score < bestScore then best, bestScore = m, score end
				end
			end
		end
	end
	return best
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	-- bob bugs, sway critters (only the ones near the camera)
	local camPos = camera.CFrame.Position
	for m, seed in bobbers do
		local base = m:GetAttribute("Base")
		if typeof(base) == "CFrame" and (base.Position - camPos).Magnitude < 160 then
			if m:GetAttribute("Type") == "Bug" then
				m:PivotTo(base * CFrame.new(math.sin(t * 1.3 + seed) * 0.8, math.sin(t * 3 + seed) * 0.45, math.cos(t * 1.1 + seed) * 0.8)
					* CFrame.Angles(0, t * 2 + seed, 0))
			else
				m:PivotTo(base * CFrame.Angles(0, math.sin(t * 0.8 + seed) * 0.5, math.sin(t * 4 + seed) * 0.06))
			end
		end
	end

	-- target + outline
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local snap = ClientDataReady and ClientData.Get()
	if tugging or not root or not snap then
		if not tugging then highlight.Adornee = nil end
		anneau.Visible = false
		return
	end
	target = pickTarget(root, Config.Reach(snap.Tongue))
	highlight.Adornee = target

	-- Perfect Yoink ring over critters
	if target and target:GetAttribute("Type") == "Critter" then
		local screen = camera:WorldToViewportPoint(basePos(target))
		local inset = game:GetService("GuiService"):GetGuiInset()
		anneau.Position = UDim2.fromOffset(screen.X, screen.Y - inset.Y)
		local phase = Config.RingPhase(workspace:GetServerTimeNow())
		ring.Size = UDim2.fromScale(1.8 - 0.9 * phase, 1.8 - 0.9 * phase)
		local good = phase >= Config.RING_PERFECT_FROM and phase <= Config.RING_PERFECT_TO
		ringStroke.Color = if good then GREEN else WHITE
		cibleStroke.Color = if good then GREEN else Color3.fromRGB(255, 210, 60)
		anneau.Visible = true
	else
		anneau.Visible = false
	end
end)

---------------------------------------------------------------- firing
local activeTongue
local function fire()
	if tugging then return end
	local now = os.clock()
	if now - lastFire < Config.COOLDOWN then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and ClientDataReady) then return end
	lastFire = now

	local m = target
	if not m then
		-- miss: flick toward the cursor (or forward) and back
		local snap = ClientData.Get()
		local dir
		if touchOnly then
			dir = root.CFrame.LookVector
		else
			local mouse = UserInputService:GetMouseLocation()
			local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
			dir = ray.Direction
		end
		local endPos = (mouthCFrame(char) or root.CFrame).Position + dir.Unit * Config.Reach(snap.Tongue) * 0.6
		drawTongue(char, function() return endPos end, false)
		return
	end

	local stamp = workspace:GetServerTimeNow()
	local isCritter = m:GetAttribute("Type") == "Critter"
	local lastPos = basePos(m)
	local function follow()
		if m.Parent then lastPos = m:GetPivot().Position end
		return lastPos
	end
	activeTongue = drawTongue(char, follow, isCritter)
	if isCritter then tugging = true; anneau.Visible = false end

	task.spawn(function()
		local ok, res = pcall(YoinkRemote.InvokeServer, YoinkRemote, m, stamp)
		if not ok or type(res) ~= "table" or not res.ok then
			tugging = false
			if activeTongue then activeTongue.Release() end
			local reason = type(res) == "table" and res.reason
			if reason == "far" then popText(lastPos, "Too far!", WHITE) end
			return
		end
		if res.kind == "Bug" then
			popText(lastPos, "+" .. res.gain .. " 👅", if res.gain > 1 then Color3.fromRGB(255, 222, 60) else PINK)
		else
			-- tug-of-war starts
			if res.perfect then popText(lastPos + Vector3.new(0, 2, 0), "PERFECT!", Color3.fromRGB(255, 222, 60)) end
			duel.Text = (res.emoji or "🐥") .. "  vs  🐸"
			fill.Size = UDim2.fromScale(res.progress, 1)
			valeur.Text = math.floor(res.progress * 100) .. "%"
			tir.Visible = true
			highlight.Adornee = m
		end
	end)
end

TugUpdate.OnClientEvent:Connect(function(progress)
	if not tugging then return end
	TweenService:Create(fill, TweenInfo.new(0.1), { Size = UDim2.fromScale(progress, 1) }):Play()
	valeur.Text = math.floor(progress * 100) .. "%"
end)

TugEnd.OnClientEvent:Connect(function(won, catch)
	tugging = false
	tir.Visible = false
	highlight.Adornee = nil
	if activeTongue then activeTongue.Release() end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position + Vector3.new(0, 3, 0)
	if not at then return end
	if not won then
		popText(at, "It got away!", WHITE)
	elseif catch and catch.Full then
		popText(at, "Belly full! Visit your pond", Color3.fromRGB(255, 140, 140))
	end
	-- a real catch plays the reveal (UIController listens to TugEnd too)
end)

local function tugTap()
	TugTap:FireServer()
	-- little squash on the bar so each tap feels like it did something
	tir.Barre.Size = UDim2.fromOffset(432, 44)
	TweenService:Create(tir.Barre, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(420, 40) }):Play()
end

UserInputService.InputBegan:Connect(function(input, processed)
	local k, typ = input.KeyCode, input.UserInputType
	if tugging then
		if typ == Enum.UserInputType.MouseButton1 or typ == Enum.UserInputType.Touch
			or k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.ButtonR2 or k == Enum.KeyCode.E then
			tugTap()
		end
		return
	end
	if processed then return end
	if typ == Enum.UserInputType.MouseButton1 or k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonR2 then
		fire()
	end
end)

-- mobile YOINK button (HudMobile only shows on touch devices)
local mobile = pg:WaitForChild("HudMobile", 10)
local yoinkBtn = mobile and mobile:FindFirstChild("Yoink", true)
if yoinkBtn then
	yoinkBtn.Activated:Connect(function()
		if not tugging then fire() end -- during a tug, the touch itself counts as a tap (InputBegan)
	end)
end

-- other players' tongues
YoinkFx.OnClientEvent:Connect(function(who, pos)
	if who == player or not who.Character then return end
	drawTongue(who.Character, function() return pos end, false)
end)

-- the character stops moving during a tug on the server; drop the tug UI if we respawn
player.CharacterAdded:Connect(function()
	tugging = false
	tir.Visible = false
end)
