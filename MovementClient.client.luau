--[[
	MovementClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	Phase 4 movement that isn't the tongue swing (that one lives in YoinkClient):
	  - SUPER HOP: keep holding Jump after takeoff to hop up to ~2x higher (MovementConfig.HOP_*).
	    Tap = normal jump. Works on keyboard, gamepad and the touch jump button.
	  - TRAMPOLINES: landing on a part tagged "Trampoline" launches you at its BouncePower (studs/s).
	  - ZONE GATES: your own copy of a gate's Barrier opens once your tongue is long enough,
	    and the gate's sign shows "need / have". The server (GateService) stops people sneaking in.
	  - NOTICE remote: short server messages float over your head.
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
local function notice(text: string, color: Color3?)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end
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
end
remotes:WaitForChild("Notice").OnClientEvent:Connect(function(text)
	if type(text) == "string" then Sfx.Play("Fail") end -- the message itself is a big banner now (PopupsClient)
end)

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

---------------------------------------------------------------- zone gates (local barrier + sign)
local gates = {} -- { gate, barrier, label, need, open }

local function makeSign(gate: Model, barrier: BasePart)
	local anchor = gate:FindFirstChild("LockSign", true)
	local bb = anchor and anchor:FindFirstChildWhichIsA("BillboardGui")
	if bb then return bb:FindFirstChildWhichIsA("TextLabel", true) end
	-- built locally if the map has no sign
	bb = Instance.new("BillboardGui")
	bb.Name = "LockSign"
	bb.Size = UDim2.fromScale(16, 3.4)
	-- float clearly above the whole gate arch (it used to sit on the arch)
	local gcf, gsize = gate:GetBoundingBox()
	bb.StudsOffset = Vector3.new(0, (gcf.Position.Y + gsize.Y / 2) - barrier.Position.Y + 3, 0)
	bb.MaxDistance = 140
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
for _, zone in Move.Zones do
	if not zone.Island then continue end
	task.spawn(function()
		local f = workspace:WaitForChild("Map"):WaitForChild("Future"):WaitForChild(zone.Island, 60)
		local lab = f and f:WaitForChild("LockLabel", 30)
		local sub = lab and lab:FindFirstChild("Sous", true)
		-- session 30b: each island has a big gateway; its door sinks into the ground (just for you) once
		-- you have enough 👅. Invisible walls around the island keep everyone else out.
		local gw = f and f:WaitForChild("Gateway", 30)
		local door = gw and gw:WaitForChild("GateDoor", 10)
		if sub then table.insert(islands, { zone = zone, sub = sub, open = nil, door = door, home = door and door.CFrame }) end
	end)
end
local function refreshIslands(snap)
	for _, isl in islands do
		local open = snap.Tongue >= isl.zone.Need
		isl.sub.Text = if open then "OPEN! Hop on in" else ("🔒 %s / %s 👅"):format(Econ.Short(math.min(snap.Tongue, isl.zone.Need)), Econ.Short(isl.zone.Need))
		isl.sub.TextColor3 = if open then Color3.fromRGB(124, 255, 107) else Color3.fromRGB(255, 220, 230)
		if isl.open == false and open then
			notice(("🌸 The %s is open! 🌸"):format(isl.zone.Name), Color3.fromRGB(255, 222, 60))
			Sfx.Play("Unlock")
		end
		if isl.door and isl.open ~= open then
			local down = isl.home - Vector3.new(0, isl.door.Size.Y + 1, 0)
			isl.door.CanCollide = not open
			TweenService:Create(isl.door, TweenInfo.new(if isl.open == nil then 0 else 2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
				{ CFrame = if open then down else isl.home }):Play()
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
			notice(("Need %d 👅 to enter the %s (you have %d)"):format(g.need, zone.Name, snap.Tongue), Color3.fromRGB(255, 200, 220))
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
	refreshIslands(snap)
	for _, g in gates do
		local open = snap.Tongue >= g.need
		if g.label then
			g.label.Text = if open then ("🌸 %s: OPEN"):format(g.zone.Name)
				else ("🔒 %s: %d / %d 👅"):format(g.zone.Name, math.min(snap.Tongue, g.need), g.need)
		end
		if open ~= g.open then
			local wasClosed = g.open == false
			g.open = open
			g.barrier.CanCollide = not open
			TweenService:Create(g.barrier, TweenInfo.new(0.6), { Transparency = if open then 1 else g.baseTransparency }):Play()
			if open and wasClosed then
				notice(("🌸 The %s is open! 🌸"):format(g.zone.Name), Color3.fromRGB(255, 222, 60))
				Sfx.Play("Unlock")
			end
		end
	end
end
ClientData.Changed:Connect(refresh)
