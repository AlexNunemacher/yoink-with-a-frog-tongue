-- CameraGuard (LocalScript, StarterPlayerScripts). 2026-12-17.
-- Owner: "make it so ur camera cant go through walls".
-- Roblox's own camera (Popper) only stops at parts that are collidable AND nearly opaque. Our climb hills are drawn
-- by visible meshes that can't be hit (CanCollide/CanQuery off) and collide through invisible Tier blocks, so the
-- camera passed straight through hill walls. After the default camera runs, this casts from the focus to the camera
-- and pulls the camera in front of the first collidable hill block (or any solid, visible collidable part).
-- Only for the normal player camera (CameraType Custom); scripted scenes (catch, hatch, gym) are left alone.
-- 2026-12-22 (owner: "When grappling to next island make sure to not put the camera in the characters head when you
-- land"): a part hit within INSIDE studs of the focus is one the frog's head is inside (the islet lips' flat Ledge_Top
-- meshes have a collision shape that reaches ~4 studs up over the landing), so pulling in front of it only put the
-- camera in the head. Such hits are skipped; the cast goes on through them.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PAD = 0.8 -- studs kept between the camera and the wall
local MAX_TRIES = 4
local INSIDE = 1.2 -- 2026-12-22: hits this close to the focus are parts the head is inside: ignored

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true

local blockerCache = setmetatable({}, { __mode = "k" })

-- Invisible collidable parts only count when they shape a climb hill (or a prop's collider); other invisible walls
-- (island borders, pond fences) would yank the camera in for no visible reason.
local function isBlocker(p: BasePart): boolean
	local cached = blockerCache[p]
	if cached ~= nil then return cached end
	local ok
	if p.Transparency < 0.25 then
		ok = true
	else
		ok = p:FindFirstAncestor("ClimbHill") ~= nil or p:FindFirstAncestor("PropColliders") ~= nil
	end
	blockerCache[p] = ok
	return ok
end

local function step()
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom then return end
	local char = player.Character
	if not char then return end
	local origin = cam.Focus.Position
	local camPos = cam.CFrame.Position
	local offset = camPos - origin
	local dist = offset.Magnitude
	if dist < 1 then return end -- first person / fully zoomed in
	local dir = offset.Unit

	local exclude = { char }
	local start = origin
	local remaining = dist
	for _ = 1, MAX_TRIES do
		params.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(start, dir * remaining, params)
		if not hit then return end
		if isBlocker(hit.Instance) and (hit.Position - origin).Magnitude >= INSIDE then
			local d = math.max((hit.Position - origin).Magnitude - PAD, 0.5)
			if d < dist then
				cam.CFrame = cam.CFrame + dir * (d - dist)
			end
			return
		end
		table.insert(exclude, hit.Instance)
		remaining -= (hit.Position - start).Magnitude
		start = hit.Position
		if remaining <= 0 then return end
	end
end

RunService:BindToRenderStep("YoinkCameraGuard", Enum.RenderPriority.Camera.Value + 1, step)
