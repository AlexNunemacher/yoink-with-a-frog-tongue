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
-- the swing is a scripted arc (YoinkClient): grab -> swoop under the flower -> fling at the top
MovementConfig.SWING_LENGTH_MIN = 10 -- tongue length while swinging = 75% of the grab distance, kept in this range
MovementConfig.SWING_LENGTH_MAX = 28
MovementConfig.SWING_GRAB_TIME = 0.18 -- seconds for the tongue to yank you to the start of the arc
MovementConfig.SWING_TIME = 1.0 -- seconds for the swoop
MovementConfig.SWING_START_ANGLE = -40 -- degrees from straight down (behind the flower)
MovementConfig.SWING_END_ANGLE = 70 -- degrees (in front, near the top): you let go here
MovementConfig.SWING_RELEASE_FORWARD = 50 -- fling speed forward (studs/s)
MovementConfig.SWING_RELEASE_UP = 70 -- fling speed up (70 = about +12 studs at gravity 196: clears the Garden ledge from the 2nd flower)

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
