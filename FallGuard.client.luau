--[[
	FallGuard (StarterPlayerScripts, LocalScript), session 36 (v151).
	You can't fall off the islands: the moment you land on the lake floor (Map.Lake) after FALLING from higher ground
	(more than DROP studs above it), drop below the world, or end up outside the Border walls, you are put back on the
	last solid ground you stood on. Wading into the water from a shore at lake level is fine (v154: pond water).
	"Solid ground" = you stood on a collidable part that is not the lake for at least 0.4 s.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local map = workspace:WaitForChild("Map")
local lake = map:WaitForChild("Lake")

local LOW_Y = -6 -- below the lake floor (top at y 0) = fallen
local DROP = 32 -- v161b: the last ground was this much higher than the water you landed in = you fell off an island (owner: "just a tiny bit less than the farm island height": the Farm stands ~35 above the lake)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true -- only what you can stand on (props over invisible floors are skipped)

local safeCF: CFrame? = nil
local groundedSince = 0
local lastCheck = 0
local cooldown = 0

local function isLake(p: Instance): boolean
	return p:IsDescendantOf(lake)
end

local function rescue(char: Model, hrp: BasePart)
	if not safeCF then
		local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
		if not spawn then return end
		safeCF = spawn.CFrame + Vector3.new(0, 3, 0)
	end
	cooldown = os.clock() + 1
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	char:PivotTo(safeCF + Vector3.new(0, 3, 0))
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then hum:ChangeState(Enum.HumanoidStateType.Landed) end
end

local function inside(pos: Vector3): boolean
	-- the Border ring: walls face the middle, so being outside means a wall is between you and the middle
	local border = map:FindFirstChild("Border")
	if not border then return true end
	local centre = border:GetAttribute("Centre")
	if typeof(centre) ~= "Vector3" then return true end
	local from = Vector3.new(pos.X, pos.Y, pos.Z)
	local to = Vector3.new(centre.X, pos.Y, centre.Z)
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { border }
	return workspace:Raycast(from, to - from, p) == nil
end

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - lastCheck < 0.1 then return end
	lastCheck = now
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum and hum.Health > 0) then return end
	if now < cooldown then return end

	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -(hum.HipHeight + 6), 0), params)

	local fell = hrp.Position.Y < LOW_Y
		or (hit ~= nil and isLake(hit.Instance) and hrp.Position.Y - hit.Position.Y < hum.HipHeight + 4
			and safeCF ~= nil and safeCF.Position.Y - hrp.Position.Y > DROP)
		or not inside(hrp.Position)
	if fell then
		rescue(char, hrp)
		return
	end

	local onGround = hum.FloorMaterial ~= Enum.Material.Air and hit ~= nil and hit.Instance.CanCollide and not isLake(hit.Instance)
	if onGround then
		if groundedSince == 0 then groundedSince = now end
		if now - groundedSince >= 0.4 then
			safeCF = CFrame.new(hrp.Position) * hrp.CFrame.Rotation
		end
	else
		groundedSince = 0
	end
end)

player.CharacterAdded:Connect(function()
	safeCF = nil
	groundedSince = 0
	cooldown = os.clock() + 2
end)
