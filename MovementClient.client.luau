--[[
	MovementClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 4 movement that isn't the tongue swing (that one lives in YoinkClient):
	  - SUPER HOP: keep holding Jump after takeoff to hop up to ~2x higher (MovementConfig.HOP_*).
	    Tap = normal jump. Works on keyboard, gamepad and the touch jump button.
	  - DOUBLE JUMP + BELLY FLOP (Bullfrog, session 35): Jump again in the air; Q / gamepad B / FLOP button slams down
	    and shakes nearby bugs loose (Remotes.BellyFlop).
	  - TRAMPOLINES: landing on a part tagged "Trampoline" launches you at its BouncePower (studs/s).
	  - ZONE GATES: your own copy of a gate's Barrier opens once your tongue is long enough,
	    and the gate's sign shows "need / have". The server (GateService) stops people sneaking in.
	  - NOTICE remote: short server messages float over your head.
  - v164 LOCKED AREAS: ReplicatedStorage.LockedIslands makes every area you haven't opened look locked (Garden: fog;
    islands: black silhouette + gold chains + padlock + fog) and plays the unlock show when one opens; the
    "The X is open!" notice now comes at the end of that show (Locks.OnOpened).
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Move = require(ReplicatedStorage:WaitForChild("MovementConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

---------------------------------------------------------------- notices
-- 2026-12-15 (owner: "hold notifications to go one at a time until after the animation is done"): the head text waits
-- its turn in ReplicatedStorage.Notify's queue (held during a catch / hatch / gym camera, one message at a time)
local function notice(text: string, color: Color3?)
	require(ReplicatedStorage:WaitForChild("Notify")).PushShow(function()
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return 0 end
	local bb = Instance.new("BillboardGui")
	-- long messages wrap onto more lines (and stay a bit longer) instead of running off the screen
	local lines = 0
	for part in (text .. "\n"):gmatch("(.-)\n") do lines += math.max(1, math.ceil(utf8.len(part) or #part) / 34) end
	lines = math.clamp(math.ceil(lines), 1, 5)
	bb.Size = UDim2.fromOffset(440, 34 * lines + 10)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Adornee = head
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextSize = 24
	t.TextWrapped = true
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.Text = text
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(25, 15, 35)
	s.Parent = t
	t.Parent = bb
	bb.Parent = player:WaitForChild("PlayerGui")
	local stay = 1.6 + (lines - 1) * 1.2
	TweenService:Create(bb, TweenInfo.new(stay + 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 5, 0) }):Play()
	task.delay(stay, function()
		TweenService:Create(t, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		TweenService:Create(s, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end)
	task.delay(stay + 0.7, bb.Destroy, bb)
	return stay + 0.7
	end, "Head:" .. text)
end
-- v164: the locked look + unlock show (if the module fails to load, the old instant notice is used)
-- (never blocks: if the module is missing the rest of MovementClient still runs)
local locksModule = ReplicatedStorage:FindFirstChild("LockedIslands") or ReplicatedStorage:WaitForChild("LockedIslands", 5)
local okLocks, Locks = false, "ReplicatedStorage.LockedIslands not found" :: any
if locksModule then okLocks, Locks = pcall(require, locksModule) end
if not okLocks then
	warn("[MovementClient] LockedIslands: " .. tostring(Locks))
	Locks = nil
else
	Locks.OnOpened = function(name: string)
		notice(("🌸 The %s is open! 🌸"):format(name), Color3.fromRGB(255, 222, 60))
	end
end

-- 2026-12-15: the Notice blip now plays when its banner shows (PopupsClient -> Notify), not mid-catch

---------------------------------------------------------------- jump held? (all devices)
-- this place has no PlayerModule in PlayerScripts, so read keys directly; the touch
-- jump button keeps Humanoid.Jump true while it's held
local function jumpHeld(hum: Humanoid): boolean
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) then return true end
	if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA) then return true end
	return hum.Jump
end

---------------------------------------------------------------- Super Hop + trampolines
local hopStart: number? = nil
local hopAnnounced = false
local lastBounce = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function trampolineOf(inst: Instance?): Instance?
	while inst and inst ~= workspace do
		if CollectionService:HasTag(inst, "Trampoline") then return inst end
		inst = inst.Parent
	end
	return nil
end

local function hookCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	rayParams.FilterDescendantsInstances = { char }
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			-- Super Hop unlocks with the Frog evolution (Tadpoles just jump)
			local snap = ClientData.Get()
			hopStart = if Econ.HasAbility(snap, "Super Hop") then os.clock() else nil
			hopAnnounced = false
		elseif new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			hopStart = nil
		end
	end)
end
player.CharacterAdded:Connect(hookCharacter)
if player.Character then task.spawn(hookCharacter, player.Character) end

RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum and hum.Health > 0) then return end
	local v = root.AssemblyLinearVelocity

	-- Super Hop: extra lift while Jump is still held early in the jump
	if hopStart and hum:GetState() ~= Enum.HumanoidStateType.Physics then
		local held = os.clock() - hopStart
		if held <= Move.HOP_HOLD_TIME and v.Y > 0 and jumpHeld(hum) then
			root.AssemblyLinearVelocity = v + Vector3.new(0, Move.HOP_ACCEL * dt, 0)
			-- (no sound here: a boing on every held jump got annoying fast)
		elseif held > Move.HOP_HOLD_TIME or not jumpHeld(hum) then
			hopStart = nil
		end
	end

	-- trampolines: something tagged under our feet and we're not already going up fast
	local now = os.clock()
	if now - lastBounce > Move.TRAMPOLINE_COOLDOWN and v.Y < 8 then
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -(hum.HipHeight + root.Size.Y / 2 + 1.2), 0), rayParams)
		local tramp = hit and trampolineOf(hit.Instance)
		if tramp then
			lastBounce = now
			local power = tramp:GetAttribute("BouncePower") or Move.TRAMPOLINE_DEFAULT
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
			root.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
			Sfx.Play("Boing", 0.9 + math.random() * 0.2)
			-- squash the mushroom a little (visual only)
			if tramp:IsA("BasePart") then
				local size = tramp.Size
				tramp.Size = Vector3.new(size.X * 1.08, size.Y * 0.8, size.Z * 1.08)
				TweenService:Create(tramp, TweenInfo.new(0.35, Enum.EasingStyle.Elastic), { Size = size }):Play()
			end
		end
	end
end)

---------------------------------------------------------------- Double Jump + Belly Flop (Bullfrog, session 35)
-- DOUBLE JUMP: press Jump again in the air (once per jump). BELLY FLOP: in the air press Q / gamepad B / the
-- FLOP button (phones, shows while you're in the air): you slam down, and on landing a shockwave shakes up to 4
-- bugs within 16 studs loose (server: Remotes.BellyFlop, 5 s cooldown).
do
	local flopRemote = remotes:WaitForChild("BellyFlop", 30)
	local airJumped, releasedInAir, flopping, lastFlop = false, false, false, 0
	local function airborne(hum: Humanoid): boolean
		local s = hum:GetState()
		return s == Enum.HumanoidStateType.Freefall or s == Enum.HumanoidStateType.Jumping
	end
	local function has(ability: string): boolean
		local snap = ClientData.Get()
		return snap ~= nil and Econ.HasAbility(snap, ability)
	end
	local function puff(pos: Vector3, color: Color3, size: number)
		local ring = Instance.new("Part")
		ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Size = Vector3.new(0.3, 2, 2)
		ring.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
		ring.Transparency = 0.2
		ring.Parent = workspace
		TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.3, size, size), Transparency = 1 }):Play()
		task.delay(0.5, ring.Destroy, ring)
	end
	local function flop()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (hum and root and airborne(hum)) or flopping or os.clock() - lastFlop < 5 or not has("Belly Flop") then return end
		flopping = true
		lastFlop = os.clock()
		hopStart = nil
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X * 0.3, -110, v.Z * 0.3)
		Sfx.Play("Swoosh", 0.7)
	end
	UserInputService.JumpRequest:Connect(function()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (hum and root and hum.Health > 0) or not airborne(hum) then return end
		if airJumped or not releasedInAir or flopping or not has("Double Jump") then return end
		airJumped = true
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, 0) + hum.JumpPower, v.Z)
		Sfx.Play("Boing", 1.25)
		puff(root.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(140, 255, 120), 7)
	end)
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonB then flop() end
	end)
	-- phones: a FLOP button that only shows in the air
	local gui = Instance.new("ScreenGui")
	gui.Name = "HudFlop"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local btn = Instance.new("TextButton")
	btn.Name = "Flop"
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = UDim2.new(1, -200, 1, -150)
	btn.Size = UDim2.fromOffset(78, 78)
	btn.BackgroundColor3 = Color3.fromRGB(255, 120, 60)
	btn.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
	btn.Text = "💥\nFLOP"
	btn.TextSize = 20
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Visible = false
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
	local st = Instance.new("UIStroke"); st.Thickness = 3; st.Color = Color3.fromRGB(90, 30, 10); st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = btn
	btn.Parent = gui
	btn.Activated:Connect(flop)
	local touch = UserInputService.TouchEnabled
	RunService.Heartbeat:Connect(function()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (hum and root) then return end
		local air = airborne(hum)
		if air and not jumpHeld(hum) then releasedInAir = true end
		btn.Visible = touch and air and not flopping and os.clock() - lastFlop >= 5 and has("Belly Flop")
		if btn.Visible then
			-- 2026-12-16 (mobile audit): FLOP used to sit on top of the YOINK button on phones and tablets; it now
			-- sits just left of YOINK, at the same height (wherever the HUD scale puts YOINK)
			local hm = gui.Parent and gui.Parent:FindFirstChild("HudMobile")
			local yk = hm and hm:FindFirstChild("Yoink", true)
			if yk and yk:IsA("GuiObject") and yk.AbsoluteSize.X > 0 then
				local a, s, o = yk.AbsolutePosition, yk.AbsoluteSize, gui.AbsolutePosition
				btn.AnchorPoint = Vector2.new(1, 0.5)
				btn.Position = UDim2.fromOffset(a.X - 14 - o.X, a.Y + s.Y / 2 - o.Y)
			end
		end
		if not air and hum:GetState() ~= Enum.HumanoidStateType.Physics then
			if flopping then
				flopping = false
				if flopRemote then flopRemote:FireServer() end
				Sfx.Play("Pop", 0.6)
				puff(root.Position - Vector3.new(0, 2.8, 0), Color3.fromRGB(255, 170, 60), 32)
				-- a quick camera bump
				local cam = workspace.CurrentCamera
				for i = 1, 6 do
					task.delay(i * 0.03, function() if cam then cam.CFrame *= CFrame.new((math.random() - 0.5) * 0.6, (math.random() - 0.5) * 0.6, 0) end end)
				end
			end
			airJumped, releasedInAir = false, false
		end
	end)
end

---------------------------------------------------------------- zone gates (local barrier + sign)
local gates = {} -- { gate, barrier, label, need, open }

local function makeSign(gate: Model, barrier: BasePart)
	local anchor = gate:FindFirstChild("LockSign", true)
	local bb = anchor and anchor:FindFirstChildWhichIsA("BillboardGui")
	if bb then return bb:FindFirstChildWhichIsA("TextLabel", true) end
	-- built locally if the map has no sign
	bb = Instance.new("BillboardGui")
	bb.Name = "LockSign"
	-- v164 (owner: "move the island name and the amount of tongues you need to unlock it overhead more so that it's
	-- very visible"): bigger, with a pixel floor so it stays readable from far away, and over the Garden's fog
	bb.Size = UDim2.new(22, 110, 4.6, 24)
	-- float clearly above the whole gate arch (it used to sit on the arch)
	local gcf, gsize = gate:GetBoundingBox()
	-- v163j (owner: "move this red text higher so its visable"): the pink tree by the Garden gate hid it; 7 over the arch
	-- (11 put it behind the tutorial headline from the lake)
	bb.StudsOffset = Vector3.new(0, (gcf.Position.Y + gsize.Y / 2) - barrier.Position.Y + 16, 0) -- v164: 16 over the arch
	bb.MaxDistance = 400
	bb.AlwaysOnTop = true -- v164: shows over the Garden's fog bank
	bb.LightInfluence = 0
	bb.Adornee = barrier
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(120, 20, 70)
	s.Parent = t
	t.Parent = bb
	bb.Parent = player:WaitForChild("PlayerGui")
	return t
end

local refresh
-- gates are Persistent models (always streamed in), but they can still arrive after this script starts
-- the floating islands (Farm and up): no barrier, their LockLabel says locked / open
local islands = {}
-- 2026-12-16 (owner: "dont make the name and requirement of the island as big"): the island sign (name + OPEN /
-- requirement line) is half its old size; was UDim2.new(44, 150, 19, 64) in the map's LockLabel BillboardGui
local ISLAND_SIGN_SIZE = UDim2.new(22, 75, 9.5, 32)
for _, zone in Move.Zones do
	if not zone.Island then continue end
	task.spawn(function()
		local f = workspace:WaitForChild("Map"):WaitForChild("Future"):WaitForChild(zone.Island, 60)
		local lab = f and f:WaitForChild("LockLabel", 30)
		local sub = lab and lab:FindFirstChild("Sous", true)
		local bb = sub and sub:FindFirstAncestorWhichIsA("BillboardGui")
		if bb then bb.Size = ISLAND_SIGN_SIZE end
		-- session 30c: no gateway. The island's edge is an invisible line: walk in without enough 👅 and
		-- GateService sends you back outside (zone.Contains / ReturnTo); with enough you just walk in.
		if sub then
			table.insert(islands, { zone = zone, sub = sub, bb = bb, open = nil })
			task.defer(function() if refresh then refresh(ClientData.Get()) end end) -- show / hide it right away
		end
	end)
end
local function refreshIslands(snap)
	-- 2026-12-16 (owner: "dont show the name and requirements that arent unlocked, beyond the next island to unlock"):
	-- open islands keep their sign, the NEXT locked island shows its name + requirement, the ones after it show
	-- nothing. While the Garden gate is still locked the Garden is the next unlock, so no locked island shows.
	local nextNeed = math.huge
	local gardenLocked = false
	for _, g in gates do
		if snap.Tongue < g.need then gardenLocked = true end
	end
	if not gardenLocked then
		for _, isl in islands do
			if snap.Tongue < isl.zone.Need and isl.zone.Need < nextNeed then nextNeed = isl.zone.Need end
		end
	end
	for _, isl in islands do
		local open = snap.Tongue >= isl.zone.Need
		if isl.bb then isl.bb.Enabled = open or isl.zone.Need == nextNeed end
		isl.sub.Text = if open then "OPEN! Hop on in" else ("🔒 %s / %s 👅"):format(Econ.Short(math.min(snap.Tongue, isl.zone.Need)), Econ.Short(isl.zone.Need))
		isl.sub.TextColor3 = if open then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 220, 230)
		-- 2026-12-15 (owner: "names of islands grayed out ... before you unlock them"): the island NAME is grey while
		-- locked and tweens back to white as part of the unlock moment
		isl.name = isl.name or isl.sub.Parent:FindFirstChild("TextLabel")
		if isl.name and open ~= isl.open then
			local col = if open then Color3.new(1, 1, 1) else Color3.fromRGB(150, 150, 155)
			if isl.open == false and open then
				TweenService:Create(isl.name, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { TextColor3 = col }):Play()
			else
				isl.name.TextColor3 = col
			end
		end
		if isl.open == false and open and not Locks then -- v164: LockedIslands shows it after its unlock show
			notice(("🌸 The %s is open! 🌸"):format(isl.zone.Name), Color3.fromRGB(255, 222, 60))
			Sfx.Play("Unlock")
		end
		isl.open = open
	end
end

for _, zone in Move.Zones do
	if zone.Island then continue end
	task.spawn(function()
		local gate = workspace:WaitForChild("Map"):WaitForChild(zone.Gate):WaitForChild("Gate")
		local barrier = gate:WaitForChild("Barrier")
		local g = {
			zone = zone,
			gate = gate,
			barrier = barrier,
			baseTransparency = barrier.Transparency,
			label = makeSign(gate, barrier),
			need = gate:GetAttribute("RequiredLength") or 0,
			open = nil,
		}
		table.insert(gates, g)
		-- bumping a closed gate tells you what you need
		local lastTold = 0
		barrier.Touched:Connect(function(hit)
			if g.open or not player.Character or not hit:IsDescendantOf(player.Character) then return end
			if os.clock() - lastTold < 2 then return end
			lastTold = os.clock()
			local snap = ClientData.Get()
			notice(("Need %s 👅 to enter the %s (you have %s)"):format(Econ.Short(g.need), zone.Name, Econ.Short(math.floor(snap.Tongue or 0))), Color3.fromRGB(255, 200, 220))
			Sfx.Play("Fail")
		end)
		gate:GetAttributeChangedSignal("RequiredLength"):Connect(function()
			g.need = gate:GetAttribute("RequiredLength") or 0
			refresh(ClientData.Get())
		end)
		task.defer(function() if refresh then refresh(ClientData.Get()) end end) -- refresh is defined just below
	end)
end

function refresh(snap)
	if not snap then return end
	if Locks then Locks.Update(snap) end
	refreshIslands(snap)
	for _, g in gates do
		local open = snap.Tongue >= g.need
		if g.label then
			g.label.Text = if open then ("🌸 %s: OPEN"):format(g.zone.Name)
				else ("🔒 %s: %s / %s 👅"):format(g.zone.Name, Econ.Short(math.min(snap.Tongue, g.need)), Econ.Short(g.need))
			-- 2026-12-15: grey sign while locked, tweens to white on unlock
			if open ~= g.open then
				local col = if open then Color3.new(1, 1, 1) else Color3.fromRGB(150, 150, 155)
				if g.open == false and open then
					TweenService:Create(g.label, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { TextColor3 = col }):Play()
				else
					g.label.TextColor3 = col
				end
			end
		end
		if open ~= g.open then
			local wasClosed = g.open == false
			g.open = open
			g.barrier.CanCollide = not open
			TweenService:Create(g.barrier, TweenInfo.new(0.6), { Transparency = if open then 1 else g.baseTransparency }):Play()
			if open and wasClosed and not Locks then -- v164: LockedIslands shows it after its unlock show
				notice(("🌸 The %s is open! 🌸"):format(g.zone.Name), Color3.fromRGB(255, 222, 60))
				Sfx.Play("Unlock")
			end
		end
	end
end
ClientData.Changed:Connect(refresh)
