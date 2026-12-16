--[[
	ReactiveBody (ReplicatedStorage.ReactiveBody, ModuleScript, client only)
	2026-12-15 (owner): "make the character have reactive movement during this animation. So react parts of the
	character's body to the landslide ... When grappling, have parts of the character's body react to the grapple."
	Procedural pose layer on top of the normal animations: GrappleClient sets target joint offsets every frame (crouch,
	reach for the anchor, legs trailing, shield, flail ...); each joint springs toward its target and the whole layer
	blends in / out with a weight, then hands back to the Animator with nothing left over.
	Avatar Joint Upgrade: R15 joints may be AnimationConstraints (the new rig) or Motor6Ds (saved rigs). Both have
	Transform; this only ever does joint.Transform = offset * joint.Transform in PreSimulation (after the Animator,
	before physics) - it never touches C0/C1/Part0/Part1 or the rig attachments, so skins and hoods stay attached.

	local body = ReactiveBody.new(character)
	body:Set({ RightShoulder = CFrame.Angles(...), ... })   -- target offsets (joints not named go back to rest)
	body:Blend(1, 8)                                         -- weight goal, speed (1/s)
	body:Release(0.3)                                        -- blend out over ~0.3 s, then stop + clean up
	ReactiveBody.Poses / ReactiveBody.Mix(a, b, t) / ReactiveBody.Reach(body, side, worldTarget) are helpers.
]]
local RunService = game:GetService("RunService")

local ReactiveBody = {}
ReactiveBody.__index = ReactiveBody

local NAMES = { "Neck", "Waist", "Root", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow", "LeftWrist", "RightWrist",
	"LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftAnkle", "RightAnkle" }
local ID = CFrame.identity

local function isJoint(j: Instance?): boolean
	return j ~= nil and (j:IsA("AnimationConstraint") or j:IsA("Motor6D"))
end

local function findJoints(char: Model)
	local out = {}
	for _, n in NAMES do
		-- by class, not by assuming Motor6D (Avatar Joint Upgrade): the first joint with that name anywhere in the rig
		for _, d in char:GetDescendants() do
			if d.Name == n and isJoint(d) then
				out[n] = d
				break
			end
		end
	end
	return out
end

function ReactiveBody.new(char: Model)
	local self = setmetatable({}, ReactiveBody)
	self.char = char
	self.joints = findJoints(char)
	self.target = {} -- [name] = CFrame offset
	self.cur = {} -- [name] = smoothed offset
	self.weight, self.goal, self.speed = 0, 0, 8
	self.stiff = 14 -- how fast each joint follows its target (1/s)
	self.dead = false
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	self.conn = RunService.PreSimulation:Connect(function(dt)
		if self.dead or not char.Parent then self:Destroy() return end
		local w = self.weight + (self.goal - self.weight) * (1 - math.exp(-dt * self.speed))
		if math.abs(w - self.goal) < 0.002 then w = self.goal end
		self.weight = w
		if self.goal <= 0 and w <= 0.002 then self:Destroy() return end
		if animator and animator:IsA("Animator") then
			local ok, throttled = pcall(function() return (animator :: any).EvaluationThrottled end)
			if ok and throttled then return end -- the engine skipped animating this frame: don't stack offsets
		end
		local k = 1 - math.exp(-dt * self.stiff)
		for name, j in self.joints do
			if j.Parent then
				local goal = self.target[name] or ID
				local c = (self.cur[name] or ID):Lerp(goal, k)
				self.cur[name] = c
				local off = ID:Lerp(c, w)
				j.Transform = off * j.Transform
			end
		end
	end)
	return self
end

function ReactiveBody:Set(pose: { [string]: CFrame })
	self.target = pose or {}
end

function ReactiveBody:Blend(goal: number, speed: number?)
	self.goal = goal
	if speed then self.speed = speed end
end

function ReactiveBody:Release(fadeTime: number?)
	self.goal = 0
	self.speed = 3 / math.max(fadeTime or 0.3, 0.05)
end

function ReactiveBody:Destroy()
	if self.dead then return end
	self.dead = true
	if self.conn then self.conn:Disconnect() self.conn = nil end
end

---------------------------------------------------------------- poses
-- R15 joint frames as the poses are WRITTEN (fixSides below converts them to the real rig): shoulders / hips swing forward-back round X
-- (positive X = arm/leg forward and up), out to the side round Z (LeftShoulder +Z / RightShoulder -Z = out);
-- elbows / knees bend round X (elbow +X bends the forearm forward, knee -X bends the shin back); Waist / Neck +X =
-- lean / look up, -X = hunch / look down.
local function A(x, y, z) return CFrame.Angles(x or 0, y or 0, z or 0) end
ReactiveBody.A = A

ReactiveBody.Poses = {
	Rest = {},
	-- anticipation: knees bent, hips back, leaning in, looking up at the anchor
	Crouch = { LeftHip = A(0.7), RightHip = A(0.7), LeftKnee = A(-1.1), RightKnee = A(-1.1), Waist = A(-0.25), Neck = A(0.45),
		LeftShoulder = A(-0.4), RightShoulder = A(-0.4) },
	-- tongue out: both arms stretched up toward the anchor, body stretched
	Reach = { LeftShoulder = A(2.7, 0, 0.15), RightShoulder = A(2.7, 0, -0.15), LeftElbow = A(0.1), RightElbow = A(0.1),
		Waist = A(0.25), Neck = A(0.35), LeftHip = A(-0.2), RightHip = A(-0.2) },
	-- yanked through the air: arms up, legs trailing behind and apart
	Trail = { LeftShoulder = A(2.9, 0, 0.2), RightShoulder = A(2.9, 0, -0.2), Waist = A(0.35), Neck = A(0.2),
		LeftHip = A(-0.7, 0, -0.2), RightHip = A(-0.5, 0, 0.2), LeftKnee = A(-0.5), RightKnee = A(-0.9) },
	-- caught the edge: hanging by the arms, legs dangling
	Hang = { LeftShoulder = A(3.0, 0, 0.35), RightShoulder = A(3.0, 0, -0.35), LeftElbow = A(0.5), RightElbow = A(0.5),
		Waist = A(0.1), Neck = A(0.3), LeftHip = A(0.15), RightHip = A(-0.1), LeftKnee = A(-0.3), RightKnee = A(-0.2) },
	-- pulling up: elbows bent hard, one knee up onto the ledge
	PullUp = { LeftShoulder = A(1.6, 0, 0.3), RightShoulder = A(1.6, 0, -0.3), LeftElbow = A(1.6), RightElbow = A(1.6),
		Waist = A(-0.35), Neck = A(0.15), LeftHip = A(1.3), LeftKnee = A(-1.5), RightHip = A(-0.2), RightKnee = A(-0.4) },
	-- landed: little squash
	Land = { LeftHip = A(0.5), RightHip = A(0.5), LeftKnee = A(-0.8), RightKnee = A(-0.8), Waist = A(-0.2),
		LeftShoulder = A(0.3, 0, 0.5), RightShoulder = A(0.3, 0, -0.5) },
	-- landslide: arms up crossed over the head, hunched, knees bent
	Shield = { LeftShoulder = A(2.3, 0, -0.5), RightShoulder = A(2.3, 0, 0.5), LeftElbow = A(1.4), RightElbow = A(1.4),
		Neck = A(-0.45), Waist = A(-0.35), LeftHip = A(0.5), RightHip = A(0.5), LeftKnee = A(-0.8), RightKnee = A(-0.8) },
	-- knocked back: arched, arms thrown out
	Hit = { LeftShoulder = A(1.2, 0, 1.3), RightShoulder = A(1.2, 0, -1.3), Waist = A(0.6), Neck = A(0.6),
		LeftHip = A(0.9), RightHip = A(0.4), LeftKnee = A(-0.9), RightKnee = A(-0.4) },
	-- staggering after the landing
	Stagger = { Waist = A(-0.3, 0, 0.2), Neck = A(-0.2, 0, -0.15), LeftShoulder = A(0.5, 0, 0.9), RightShoulder = A(0.2, 0, -0.6),
		LeftHip = A(0.4), RightHip = A(0.2), LeftKnee = A(-0.6), RightKnee = A(-0.3) },
}

-- 2026-12-15 measured in Play on the frog rig (AnimationConstraint joints): shoulder +X = arm forward/up, hip +X = leg
-- forward/up, knee -X = shin back, Waist +X = lean back. The side swing (Z) of the shoulders / hips is the other way
-- round from how the poses above were written (RightShoulder -Z moved the hand IN), so it's flipped here once.
local SIDE = { LeftShoulder = true, RightShoulder = true, LeftHip = true, RightHip = true }
local function fixSides(pose)
	for n, c in pose do
		if SIDE[n] then
			local x, y, z = c:ToEulerAnglesXYZ()
			pose[n] = CFrame.Angles(x, y, -z)
		end
	end
	return pose
end
for _, pose in ReactiveBody.Poses do fixSides(pose) end
-- blend two poses (t = 0 -> a, 1 -> b)
function ReactiveBody.Mix(a, b, t: number)
	local out = {}
	for n, c in a do out[n] = c:Lerp(b[n] or ID, t) end
	for n, c in b do if not out[n] then out[n] = ID:Lerp(c, t) end end
	return out
end

-- flailing limbs (falling / tumbling): phase = time (s), amp = 0..1
function ReactiveBody.Flail(phase: number, amp: number)
	return fixSides(ReactiveBody._flail(phase, amp))
end
function ReactiveBody._flail(phase: number, amp: number)
	local s = math.sin
	return {
		LeftShoulder = A(1.6 + s(phase * 11) * 1.3 * amp, 0, 0.9 + s(phase * 7.3) * 0.6 * amp),
		RightShoulder = A(1.6 + s(phase * 10.1 + 1.7) * 1.3 * amp, 0, -0.9 - s(phase * 8.1 + 0.4) * 0.6 * amp),
		LeftElbow = A(0.6 + s(phase * 13) * 0.6 * amp), RightElbow = A(0.6 + s(phase * 12.2 + 2) * 0.6 * amp),
		LeftHip = A(0.4 + s(phase * 9.4) * 0.9 * amp), RightHip = A(0.4 + s(phase * 9.4 + math.pi) * 0.9 * amp),
		LeftKnee = A(-0.6 - (s(phase * 9.4 + 1) * 0.5 + 0.5) * 0.8 * amp), RightKnee = A(-0.6 - (s(phase * 9.4 + 4) * 0.5 + 0.5) * 0.8 * amp),
		Waist = A(s(phase * 6) * 0.3 * amp, 0, s(phase * 4.7) * 0.25 * amp), Neck = A(0.3 + s(phase * 8) * 0.3 * amp),
	}
end

return ReactiveBody
