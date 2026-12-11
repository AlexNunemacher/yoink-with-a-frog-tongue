-- WindmillSpin (StarterPlayerScripts): turns every model tagged "SpinBlades" around its pivot's forward axis.
-- Client only, so the server never replicates the motion. Skips blades farther than 400 studs from the camera.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local SPEED = math.rad(40) -- degrees per second
local RANGE = 400

local blades = {}
local function add(m)
	if m:IsA("Model") then blades[m] = m:GetPivot() end
end
for _, m in CollectionService:GetTagged("SpinBlades") do add(m) end
CollectionService:GetInstanceAddedSignal("SpinBlades"):Connect(add)
CollectionService:GetInstanceRemovedSignal("SpinBlades"):Connect(function(m) blades[m] = nil end)

local angle = 0
RunService.RenderStepped:Connect(function(dt)
	angle = (angle + SPEED * dt) % (math.pi * 2)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for m, base in blades do
		if m.Parent and (base.Position - camPos).Magnitude < RANGE then
			m:PivotTo(base * CFrame.Angles(0, 0, angle))
		end
	end
end)
