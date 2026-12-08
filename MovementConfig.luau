--[[
	MovementConfig (ReplicatedStorage.MovementConfig, ModuleScript, shared)
	Numbers for Phase 4 movement: tongue swing, Super Hop, trampolines, zone gates.
]]
local YoinkConfig = require(script.Parent:WaitForChild("YoinkConfig"))

local MovementConfig = {}

-- tongue swing on SwingPoint knobs
-- range grows with tongue length: 0 -> 30 studs, 100 -> 50, capped at 80
function MovementConfig.SwingRange(tongue: number): number
	return math.min(YoinkConfig.Reach(tongue) + 18, 80)
end
MovementConfig.SWING_REEL = 0.55 -- the tongue reels in to this much of the grab distance (yanks you up)
MovementConfig.SWING_MIN_LENGTH = 8
MovementConfig.SWING_PUMP = 40 -- studs/s² pushed in the move direction while swinging
MovementConfig.SWING_MAX_SPEED = 70 -- tested: 70/95 flung the frog over the knob
MovementConfig.SWING_RELEASE_UP = 28 -- upward kick when you let go
MovementConfig.SWING_RELEASE_BOOST = 1.15 -- horizontal speed multiplier when you let go
MovementConfig.SWING_MAX_TIME = 10 -- seconds before the tongue lets go by itself

-- Super Hop: keep holding Jump after takeoff to hop higher (up to about 2x)
MovementConfig.HOP_HOLD_TIME = 0.4 -- seconds of extra lift while held
MovementConfig.HOP_ACCEL = 90 -- studs/s² of extra lift while held (tested: tap 7.3 studs, full hold ~2x)

-- trampolines: BouncePower attribute on the tagged part is the launch speed (studs/s)
MovementConfig.TRAMPOLINE_DEFAULT = 90
MovementConfig.TRAMPOLINE_COOLDOWN = 0.3

-- zone gates: a zone's area, used by the server to send locked players back to the gate
MovementConfig.Zones = {
	{
		Zone = 2,
		Name = "Garden",
		Gate = "Zone2_Garden", -- Workspace.Map.<Gate>.Gate holds RequiredLength
		ReturnTo = Vector3.new(0, 7, 198), -- the GateLanding, in front of the gate
		Contains = function(p: Vector3): boolean
			if p.Y < 12 then return false end
			local r = math.sqrt(p.X * p.X + p.Z * p.Z)
			local angle = math.deg(math.atan2(p.X, p.Z)) -- 0 = north (+Z)
			local onStairs = math.abs(p.X) < 10 and p.Z > 214 and p.Z < 250
			local onCliff = r > 236 and r < 350 and math.abs(angle) < 88
			return onStairs or onCliff
		end,
	},
}

return MovementConfig
