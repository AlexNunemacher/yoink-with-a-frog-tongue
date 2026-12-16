--[[
	GrappleClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	2026-12-15 (owner): "you need to climb the elevation increases by clicking with your tongue like you're capturing a
	critter, and then having an animation where your character it'll click, then you'll grapple up with your tongue and
	then climb up to a platform ... If you fail, it'll stop and keep you at your current level."
	What the player sees; GrappleService decides everything (numbers + hill finder in ClimbConfig).
	  - Walk to the foot of the next cliff (ClimbTier + 1): a GRAPPLE! button pops up (the YOINK button's look).
	    Press it (or F / gamepad Y): the camera tilts up at the cliff top and the Perfect Yoink ring (cloned from
	    TugMeter.Anneau) shrinks over the Anchor. Click / tap / F / E / Space / A / R2 while it is green.
	  - Hit: the frog looks up, the tongue shoots to the Anchor and latches (splat + a little coil), the frog is yanked
	    up in an arc while the tongue shortens, hangs on the edge, pulls itself over and hops onto the Landing. The
	    camera follows and hands back to the normal camera with no jump.
	  - Miss: the tongue slaps the rock below the edge, droops and snaps back; "MISSED!" and a 1.5 s wait.
	  - Other players' grapples draw their tongue too (GrappleFx).
	While the ring or the climb runs the player attribute GrappleUI is set locally (YoinkClient doesn't yoink then).
2026-12-16 (owner: "When grappling up the side of the mountain, make other parts of the UI disappear, such as other
critters and bugs" + "While doing the grapple between islands, move the camera slightly to the right or the left ...
make other objects like decor and critters invisible" + "When trying to grapple to an area that you don't have unlocked
yet, it pushes your camera down. Just have your camera remain the same"):
  - from the server's OK on the ring until you land (or the miss / rock slide is over) SceneDeclutter("Grapple") hides
    the HUD, player list, world labels, every critter / bug / power-up / decor and their tags; they fade back after
  - islet routes: the camera swings ~13 degrees + 3 studs to the clearer side (raycast) and never sits inside rock
  - a locked island is refused BEFORE the camera, ring or clean screen start; other refusals put the camera back
  - dying mid-grapple gives everything back at once
2026-12-16b (owner: "move the camera to an angle like this during grappling so the rock slide is visible. same for
grappling up ledges in the garden. also while grappling up ledges in garden, don't make decor invisible"):
  - the 13 degree side swing is replaced by one wide shot for the whole grapple (ring, flight, landing, miss, rock
    slide), islet routes and Garden ledges alike: behind the frog, swung ~50 degrees to the open side, a bit above,
    fitted so the frog, the lip, the landing, the rock face and the air under it are all in frame (ClimbConfig.Camera).
    It eases out at the start and back to your own camera (same angle + zoom) at the end; never inside rock
    (ClearView.SafeCamera), small blockers in front of the frog fade (ClearView "Grapple")
  - Garden ledges keep the decor on screen (SceneDeclutter keepDecor); critters, bugs and their tags still hide
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")

local Climb = require(ReplicatedStorage:WaitForChild("ClimbConfig"))
local ShopConfig = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local Cinema = require(ReplicatedStorage:WaitForChild("CatchCinema"))
local FxLayers = require(ReplicatedStorage:WaitForChild("FxLayers"))
local WavyTongue = require(ReplicatedStorage:WaitForChild("WavyTongue"))
local ReactiveBody = require(ReplicatedStorage:WaitForChild("ReactiveBody")) -- 2026-12-15: the body reacts (grapple + rock slide)
local Notify = require(ReplicatedStorage:WaitForChild("Notify")) -- 2026-12-15: pop-ups wait for the grapple / rock slide
local SceneDeclutter = require(ReplicatedStorage:WaitForChild("SceneDeclutter")) -- 2026-12-16: clean screen + world
local ClearView = require(ReplicatedStorage:WaitForChild("ClearView")) -- 2026-12-16: wide shot never in rock, blockers fade
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData")) -- 2026-12-16: locked-island check
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local POSE = ReactiveBody.Poses
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local GrappleRF = remotes:WaitForChild("Grapple")
local GrappleFx = remotes:WaitForChild("GrappleFx")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local PINK = Color3.fromRGB(255, 110, 160)
local GREEN = Color3.fromRGB(124, 255, 107)
local GOLD = Color3.fromRGB(255, 210, 60)
local WHITE = Color3.new(1, 1, 1)
local ROCK = Color3.fromRGB(140, 128, 116)
local UP = Vector3.yAxis
local A = Climb.Anim

local controls
task.spawn(function()
	local ok, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10))
	end)
	if ok and pm then controls = pm:GetControls() end
end)

---------------------------------------------------------------- helpers
local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.zAxis
end
local function flatDist(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end
local function topOf(p: BasePart): Vector3
	return p.Position + Vector3.new(0, p.Size.Y / 2, 0)
end
local function inOut(a: number): number -- cubic ease in-out
	return if a < 0.5 then 4 * a * a * a else 1 - (-2 * a + 2) ^ 3 / 2
end
local function outQuad(a: number): number
	return 1 - (1 - a) * (1 - a)
end
local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, t: number): Vector3
	return p0:Lerp(p1, t):Lerp(p1:Lerp(p2, t), t)
end
local function mouthOf(char: Model?): Vector3?
	local head = char and char:FindFirstChild("Head")
	return head and (head.CFrame * CFrame.new(0, -0.3, -0.55)).Position
end
local function charParts()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then return char, root, hum end
	return nil
end
local function standOffset(root, hum): number
	return if hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight + root.Size.Y / 2 else 3
end
-- runs fn(a) every frame for dur seconds (a = 0..1), yields until done. Heartbeat (after physics, every frame) so the
-- frog's CFrame isn't pushed by the physics step before it's drawn, and it still runs when the window isn't drawing
local function play(dur: number, fn)
	local t0 = os.clock()
	while true do
		local a = math.min(1, (os.clock() - t0) / math.max(dur, 1e-3))
		fn(a)
		if a >= 1 then break end
		RunService.Heartbeat:Wait()
	end
end
-- same check as YoinkClient: no grapple from inside a menu
local function menuOpen(): boolean
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled then
			if g.Name == "PortalPicker" or g.Name == "ConfirmBox" then return true end
			if g.Name:match("^Menu") then
				local f = g:FindFirstChild("Fenetre")
				if not f or f.Visible then return true end
			end
		end
	end
	local blur = Lighting:FindFirstChild("Flou_Menu")
	return blur ~= nil and blur.Size > 1
end

---------------------------------------------------------------- UI
local gui = Instance.new("ScreenGui")
gui.Name = "GrappleUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 7
gui.Parent = pg

-- the GRAPPLE! button: the mobile YOINK button's stud look
local button
do
	local mobile = pg:WaitForChild("HudMobile", 10)
	local src = mobile and mobile:FindFirstChild("Yoink", true)
	if src then
		button = src:Clone()
		for _, d in button:GetDescendants() do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
		for _, n in { "Texte", "Ombre" } do
			local t = button:FindFirstChild(n)
			if t and t:IsA("TextLabel") then t.Text = "GRAPPLE!" end
		end
	else
		button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(150, 150)
		button.Text = "GRAPPLE!"
		button.TextScaled = true
		button.BackgroundColor3 = PINK
	end
	button.Name = "GrappleButton"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.fromScale(0.5, 0.68)
	button.Visible = false
	button.Parent = gui
	local s = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	s.Scale = 0.85
	s.Parent = button
end
local keyHint = Instance.new("TextLabel")
keyHint.Name = "KeyHint"
keyHint.AnchorPoint = Vector2.new(0.5, 0)
keyHint.Position = UDim2.new(0.5, 0, 1, 6)
keyHint.Size = UDim2.fromOffset(160, 26)
keyHint.BackgroundTransparency = 1
keyHint.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
keyHint.TextSize = 22
keyHint.TextColor3 = WHITE
keyHint.Text = "[F]"
local khs = Instance.new("UIStroke")
khs.Thickness = 2.5
khs.Color = Color3.fromRGB(25, 15, 35)
khs.Parent = keyHint
keyHint.Parent = button
local function buttonText(t: string)
	for _, n in { "Texte", "Ombre" } do
		local l = button:FindFirstChild(n)
		if l and l:IsA("TextLabel") then l.Text = t end
	end
	if button:IsA("TextButton") then button.Text = t end
end

-- the ring (same look as the Perfect Yoink ring)
local ringFrame
do
	local tug = pg:WaitForChild("TugMeter", 10)
	local src = tug and tug:FindFirstChild("Anneau")
	if src then
		ringFrame = src:Clone()
	else
		ringFrame = Instance.new("Frame")
		ringFrame.Size = UDim2.fromOffset(130, 130)
		ringFrame.BackgroundTransparency = 1
		for _, n in { "Cible", "Retrecit" } do
			local f = Instance.new("Frame")
			f.Name = n
			f.BackgroundTransparency = 1
			f.Size = UDim2.fromScale(1, 1)
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = f
			local st = Instance.new("UIStroke")
			st.Name = "Contour"
			st.Thickness = if n == "Cible" then 6 else 4
			st.Color = if n == "Cible" then GREEN else WHITE
			st.Parent = f
			f.Parent = ringFrame
		end
		ringFrame.Retrecit.AnchorPoint = Vector2.new(0.5, 0.5)
		ringFrame.Retrecit.Position = UDim2.fromScale(0.5, 0.5)
	end
	ringFrame.Name = "GrappleRing"
	ringFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	ringFrame.Visible = false
	ringFrame.Parent = gui
end
local ring, ringStroke = ringFrame:WaitForChild("Retrecit"), ringFrame.Retrecit:WaitForChild("Contour")
local cibleStroke = ringFrame:WaitForChild("Cible"):WaitForChild("Contour")
local ringLabel = Instance.new("TextLabel")
ringLabel.Name = "Hint"
ringLabel.AnchorPoint = Vector2.new(0.5, 0)
ringLabel.Position = UDim2.new(0.5, 0, 1, 34)
ringLabel.Size = UDim2.fromOffset(360, 34)
ringLabel.BackgroundTransparency = 1
ringLabel.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
ringLabel.TextSize = 28
ringLabel.TextColor3 = WHITE
ringLabel.Text = "CLICK WHEN IT'S GREEN!"
local rls = Instance.new("UIStroke")
rls.Thickness = 3
rls.Color = Color3.fromRGB(25, 15, 35)
rls.Parent = ringLabel
ringLabel.Parent = ringFrame

-- big result text (MISSED! / GRAPPLE!)
local result = Instance.new("TextLabel")
result.Name = "Result"
result.AnchorPoint = Vector2.new(0.5, 0.5)
result.Position = UDim2.fromScale(0.5, 0.38)
result.Size = UDim2.fromOffset(420, 60)
result.BackgroundTransparency = 1
result.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
result.TextSize = 48
result.TextTransparency = 1
local rs = Instance.new("UIStroke")
rs.Thickness = 4
rs.Color = Color3.fromRGB(25, 15, 35)
rs.Transparency = 1
rs.Parent = result
local resultScale = Instance.new("UIScale")
resultScale.Parent = result
result.Parent = gui
local function popResult(text: string, color: Color3)
	result.Text = text
	result.TextColor3 = color
	result.TextTransparency, rs.Transparency = 0, 0
	resultScale.Scale = 1.5
	TweenService:Create(resultScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(0.8, function()
		if result.Text ~= text then return end
		TweenService:Create(result, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		TweenService:Create(rs, TweenInfo.new(0.35), { Transparency = 1 }):Play()
	end)
end

-- while the ring is up, a see-through full-screen catcher takes the click (no click-through to HUD or yoink)
local catcher = Instance.new("TextButton")
catcher.Name = "Catcher"
catcher.Size = UDim2.fromScale(1, 1)
catcher.BackgroundTransparency = 1
catcher.Text = ""
catcher.AutoButtonColor = false
catcher.Visible = false
catcher.ZIndex = 0
catcher.Parent = gui

-- a quick fade for the rock slide's cut back to the start island
local fadeFrame = Instance.new("Frame")
fadeFrame.Name = "Fade"
fadeFrame.Size = UDim2.fromScale(1, 1)
fadeFrame.BackgroundColor3 = Color3.fromRGB(245, 238, 225)
fadeFrame.BackgroundTransparency = 1
fadeFrame.BorderSizePixel = 0
fadeFrame.ZIndex = 20
fadeFrame.Parent = gui
local function fade(to: number, t: number?)
	if (t or 0) <= 0 then fadeFrame.BackgroundTransparency = 1 - to return end
	TweenService:Create(fadeFrame, TweenInfo.new(t), { BackgroundTransparency = 1 - to }):Play()
end

---------------------------------------------------------------- tongues
local tongueFolder = Instance.new("Folder")
tongueFolder.Name = "GrappleTongues"
tongueFolder.Parent = workspace
local function newTongue(who: Player)
	local t = WavyTongue.new(tongueFolder, PINK, false, 10)
	local skin = who:GetAttribute("TongueSkin") or ""
	local look = if skin ~= "" then ShopConfig.TongueSkin(skin) else nil
	t:SetColor(if look and look.Color then look.Color else PINK, look ~= nil and look.Neon == true)
	return t, skin
end
local TONGUE_W = 0.42

---------------------------------------------------------------- camera
-- cam.goal() -> CFrame each frame; cam.direct = use it as is (eased tweens), else smoothed at cam.rate
local cam = { on = false, dist = 14, goal = nil, rate = 8 }
local function camStart()
	if cam.on then return end
	cam.on = true
	cam.dist = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 10, 26)
	cam.cf = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
end
RunService:BindToRenderStep("GrappleCam", Enum.RenderPriority.Camera.Value + 2, function(dt)
	if not cam.on or not cam.goal then return end
	local goal = cam.goal()
	if not goal then return end
	cam.cf = if cam.direct then goal else cam.cf:Lerp(goal, 1 - math.exp(-dt * cam.rate))
	camera.CFrame = cam.cf
end)
-- an eased move from the camera's current spot to goalFn() (which may move) over dur seconds, then goalFn() as is
-- (stays direct until the next phase sets its own goal)
local function camTween(dur: number, goalFn: () -> CFrame?, safeFocus: (() -> Vector3?)?)
	local from = cam.cf or camera.CFrame
	local t0 = os.clock()
	cam.direct = true
	cam.goal = function()
		local g = goalFn()
		if not g then return nil end
		local a = math.min(1, (os.clock() - t0) / dur)
		if a >= 1 then return g end
		local cf = from:Lerp(g, inOut(a))
		-- on the way out / back in the camera never passes through a cliff or the ground
		local f = safeFocus and safeFocus()
		if f then cf = CFrame.lookAt(ClearView.SafeCamera(f, cf.Position), cf.Position + cf.LookVector) end
		return cf
	end
end
-- hand back to the normal camera exactly as it was before the grapple (same look direction + zoom, round the frog
-- where it is now): an eased move there, then the classic camera takes over from that very spot (no jump)
local function camEnd(face: Vector3)
	if not cam.on then return end
	local sv = cam.saved
	local look = if sv and sv.look then sv.look else (flat(face) * math.cos(0.35) - UP * math.sin(0.35)).Unit
	local dist = if sv and sv.zoom then sv.zoom else cam.dist
	local function home(): CFrame?
		local _, root = charParts()
		if not root then return nil end
		local focus = root.Position + Vector3.new(0, 1.5, 0)
		return CFrame.lookAt(focus - look * dist, focus)
	end
	local function head(): Vector3?
		local _, root = charParts()
		return root and root.Position + Vector3.new(0, 1.5, 0)
	end
	camTween(Climb.Camera.OUT, home, head)
	task.wait(Climb.Camera.OUT)
	local g = home()
	if g then camera.CFrame = g end
	cam.on, cam.goal, cam.direct = false, nil, false
	camera.CameraType = Enum.CameraType.Custom
end
local camRay = RaycastParams.new()
camRay.FilterType = Enum.RaycastFilterType.Exclude
local function camExclude()
	local list = { tongueFolder }
	if player.Character then table.insert(list, player.Character) end
	local y = workspace:FindFirstChild("Yoinkables")
	if y then table.insert(list, y) end
	camRay.FilterDescendantsInstances = list
end
local function pickSide(from: Vector3, toward: Vector3): number
	camExclude()
	local side = flat(toward - from):Cross(UP).Unit
	local best, bestFree = 1, -1
	for _, s in { 1, -1 } do
		local free = 0
		for _, o in { from + UP * 2, from + UP * 7 } do
			local hit = workspace:Raycast(o, side * s * 16, camRay)
			free += if hit then hit.Distance else 16
		end
		if free > bestFree + 0.5 then best, bestFree = s, free end
	end
	return best
end
-- 2026-12-16 (owner: "move the camera to an angle like this during grappling so the rock slide is visible. same for
-- grappling up ledges in the garden", ref References/2026-12-16 Grapple Camera Angle Ref): one wide, pulled-back shot
-- for the whole grapple (ring, flight, landing, miss, rock slide). The camera stands behind the frog and well off to
-- the side with more open air, a bit above, so the frog sits low in the frame and the islet / ledge is side-on, with
-- its whole rock face and the air under it (where a rock slide comes down) in view. Numbers: ClimbConfig.Camera.
-- How: the subjects (frog, anchor, landing, rock face, the slide's fall space) are fitted into the view at each
-- candidate angle (the preferred side first); the first angle whose camera spot and sight lines are clear of rock /
-- terrain wins (else the least blocked one, pulled in front of rock by ClearView.SafeCamera).
-- a sight line from -> to: 0 clear, 1 a visible part in the way, 2 terrain / big rock (collision proxies count: the
-- alpine rock and the islets are see-only meshes with invisible colliders)
local function lineBlock(from: Vector3, to: Vector3): number
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.IgnoreWater = true
	local ignore = table.clone(camRay.FilterDescendantsInstances)
	local dir = to - from
	if dir.Magnitude < 0.5 then return 0 end
	for _ = 1, 10 do
		p.FilterDescendantsInstances = ignore
		local r = workspace:Raycast(from, dir, p)
		if not r or (to - r.Position).Magnitude < 1.5 then return 0 end
		local hit = r.Instance
		if hit == workspace.Terrain then return 2 end
		if hit:IsA("BasePart") then
			local seen = hit.Transparency < 0.95 and hit.LocalTransparencyModifier < 0.95
			local proxy = not seen and hit.CanCollide and hit.Size.Y < 400 and hit.Size.Magnitude > 12
			if seen then return if hit.Size.Magnitude > 60 then 2 else 1 end
			if proxy then return 2 end
		end
		table.insert(ignore, hit)
	end
	return 0
end
-- the subjects of the shot for grapple c with the frog at `start`
local function shotPoints(c, start: Vector3): ({ Vector3 }, { Vector3 })
	local g = c.g
	local anchor = g.anchor.Position
	local land = topOf(g.landing)
	local out = flat(anchor - g.landing.Position) -- off the lip, toward the frog
	local head = start + UP * 2
	local pts = { start - UP * 2.5, head + UP * 1.5, anchor + UP * 2, land + UP * 3, land - out * 4 + UP * 2 }
	-- the rock face under the lip (and on a route, the air under the islet the rock slide falls through)
	local below = if c.hill.kind == "Route" then Climb.Camera.ROUTE_BELOW else math.max(anchor.Y - start.Y, 4)
	table.insert(pts, anchor - UP * below + out * 2)
	if c.hill.kind == "Route" then
		table.insert(pts, start + out * 5 - UP * Climb.Camera.ROUTE_BELOW * 0.6) -- where the rocks fly past the frog
	end
	-- sight lines that must be clear: the frog, the lip, the frog's head once it stands on the landing (the landing's
	-- floor itself may sit behind the lip when the camera is lower than the islet)
	local sight = { head, anchor + out * 1.5 + UP * 1, land + UP * 4.5 }
	return pts, sight
end
-- fit pts into a camera looking along fwd: returns the camera position
local function fitShot(pts: { Vector3 }, fwd: Vector3): Vector3
	local C = Climb.Camera
	local right = fwd:Cross(UP).Unit
	local up = right:Cross(fwd).Unit
	local vs = camera.ViewportSize
	local aspect = if vs.Y > 1 then vs.X / vs.Y else 16 / 9
	local tV = math.tan(math.rad(camera.FieldOfView) / 2) * C.MARGIN
	local tH = tV * aspect
	local o = pts[1]
	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, p in pts do
		local q = p - o
		minX, maxX = math.min(minX, q:Dot(right)), math.max(maxX, q:Dot(right))
		minY, maxY = math.min(minY, q:Dot(up)), math.max(maxY, q:Dot(up))
	end
	local a = (minX + maxX) / 2
	local b = (minY + maxY) / 2 + (maxY - minY) * C.LIFT -- frame a little high: the frog sits low, sky over the islet
	local d = 0
	for _, p in pts do
		local q = p - o
		local z = q:Dot(fwd)
		d = math.max(d, math.abs(q:Dot(right) - a) / tH - z, math.abs(q:Dot(up) - b) / tV - z)
	end
	d = math.clamp(d, C.MIN_DIST, C.MAX_DIST)
	return o + right * a + up * b - fwd * d
end
-- the shot for grapple c from the frog at `start`: { pos, look, fwd }
local function makeShot(c, start: Vector3)
	local C = Climb.Camera
	camExclude()
	local g = c.g
	local anchor = g.anchor.Position
	local pts, sight = shotPoints(c, start)
	local along = flat(anchor - start)
	if flatDist(anchor, start) < 2 then along = flat(anchor - g.landing.Position) * -1 end
	local pref = c.side or 1
	local best, bestScore = nil, math.huge
	for _, s in { pref, -pref } do
		for i, deg in C.ANGLES do
			-- the camera sits behind the frog, swung deg toward side s, looking down PITCH at the action
			local back = CFrame.fromAxisAngle(UP, math.rad(deg) * s):VectorToWorldSpace(-along)
			local fwd = (-back * math.cos(math.rad(C.PITCH)) - UP * math.sin(math.rad(C.PITCH))).Unit
			local pos = fitShot(pts, fwd)
			local score = (if s == pref then 0 else 0.5) + i * 0.1
			if lineBlock(start + UP * 2, pos) > 0 then score += 4 end -- camera inside / behind rock
			for _, t in sight do score += lineBlock(pos, t) * 1.5 end
			if score < bestScore then
				best, bestScore = { pos = pos, fwd = fwd, deg = deg * s }, score
			end
			if score < 1 then break end
		end
		if bestScore < 1 then break end
	end
	-- never inside rock: pull it in front of terrain / cliffs (smaller things in the way fade: ClearView)
	best.pos = ClearView.SafeCamera(start + UP * 2, best.pos)
	-- look at the middle of the subjects from there
	local sum = Vector3.zero
	for _, p in pts do sum += p end
	local mid = sum / #pts
	best.look = best.pos + best.fwd * math.max((mid - best.pos):Dot(best.fwd), 4)
	best.score = bestScore
	return best
end
-- the shot camera now: the fixed wide shot, its aim drifting `follow` (0..1) toward the frog
local function shotCF(c, follow: number?, jitter: Vector3?): CFrame?
	local s = c and c.shot
	if not s then return nil end
	local _, root = charParts()
	local look = s.look
	if root and (follow or 0) > 0 then look = look:Lerp(root.Position, follow) end
	local j = jitter or Vector3.zero
	return CFrame.lookAt(s.pos + j, look + j)
end

---------------------------------------------------------------- state
local state = "idle" -- idle | ring | climb | miss | slide
local cur = nil -- { hill, g, k, begin, sent, result }
local cooldownUntil = 0
local activeBody = nil -- the ReactiveBody layer of the running grapple (released by finish())

local function lock(on: boolean)
	local _, _, hum = charParts()
	if controls then
		pcall(function() if on then controls:Disable() else controls:Enable() end end)
	end
	if hum then hum.AutoRotate = not on end
	player:SetAttribute("GrappleUI", if on then true else nil)
	Notify.SetHold("Grapple", on) -- ring, climb, miss and rock slide: no "YOU CAN NOW BUY" / banners on top
end

-- restoreCam: a refused grapple puts the camera back exactly where it was when you clicked
local function finish(restoreCam: boolean?)
	state, cur = "idle", nil
	ringFrame.Visible, catcher.Visible = false, false
	local _, root, hum = charParts()
	if hum then hum.PlatformStand = false end
	lock(false)
	SceneDeclutter.Stop("Grapple") -- HUD, critters, bugs, decor and tags come back (no-op if never hidden)
	ClearView.Stop("Grapple")
	cam.direct = false
	if cam.on then
		cam.on, cam.goal = false, nil
		camera.CameraType = Enum.CameraType.Custom
	end
	local sv = cam.saved
	cam.saved = nil
	if restoreCam and sv then
		camera.CameraType = sv.type
		if sv.subject and sv.subject.Parent then camera.CameraSubject = sv.subject end
		camera.FieldOfView = sv.fov
		camera.CFrame = sv.cf
	end
	if root then root.Anchored = false end
	if activeBody then activeBody:Release(0.25) activeBody = nil end
	fade(0)
end

local function candidate()
	local char, root, hum = charParts()
	if not char or Cinema.Busy() or Cinema.State().tug or menuOpen() or hum:GetAttribute("GymFrozen") then return nil end
	local hill = Climb.HillNear(root.Position, player:GetAttribute("ClimbHill"))
	if not hill then return nil end
	local g = hill.grapples[Climb.Allowed(player, hill) + 1]
	if not g then return nil end
	if flatDist(root.Position, g.base) <= Climb.PROMPT_RADIUS and math.abs(root.Position.Y - g.base.Y) < 10 then
		return hill, g
	end
	return nil
end

---------------------------------------------------------------- the climb
-- frog root frame: standing at pos, facing face, nose pitched up by pitch (radians)
local function frogCF(pos: Vector3, face: Vector3, pitch: number): CFrame
	return CFrame.lookAt(pos, pos + flat(face)) * CFrame.Angles(pitch, 0, 0)
end

local function climb(c)
	local char, root, hum = charParts()
	if not char then return end
	local g = c.g
	local anchor = g.anchor.Position
	local so = standOffset(root, hum)
	local inward = flat(g.landing.Position - anchor)
	local outward = -inward
	local start = root.Position
	local face = flat(anchor - start)
	local floorY = topOf(g.landing).Y
	local hang = anchor + outward * 1.4 - UP * (so + 0.6)
	local edge = Vector3.new(anchor.X, floorY, anchor.Z) + inward * 0.8 + UP * so
	local land = topOf(g.landing) + UP * so
	local tongue, skin = newTongue(player)
	local wrapR = math.clamp(math.max(g.anchor.Size.X, g.anchor.Size.Z) * 0.5 + 0.15, 0.35, 1.2)
	local sc = Climb.AnimScale(g) -- taller / longer grapples: slower tongue flight + yank
	local body = ReactiveBody.new(char)
	activeBody = body
	body:Set(POSE.Crouch)
	body:Blend(1, 10)
	local vel = Vector3.zero
	local last = start
	local function put(pos: Vector3, faceDir: Vector3, pitch: number, dt: number?)
		local cf = frogCF(pos, faceDir, pitch)
		root.CFrame = cf
		vel = (pos - last) / math.max(dt or 1 / 60, 1 / 240)
		last = pos
		root.AssemblyLinearVelocity = vel
		root.AssemblyAngularVelocity = Vector3.zero
	end
	local function rainbow(now)
		if skin == "Rainbow" then tongue:SetColor(Color3.fromHSV((now * 0.8) % 1, 0.75, 1), false) end
	end
	hum.PlatformStand = true
	-- camera: the same wide shot, its aim drifting a little toward the frog as it flies (2026-12-16)
	cam.rate, cam.direct = 5, false
	cam.goal = function()
		return shotCF(c, Climb.Camera.FOLLOW)
	end
	local dtNow = 1 / 60
	local prevClock = os.clock()
	local function tick()
		local n = os.clock()
		dtNow = math.max(n - prevClock, 1 / 240)
		prevClock = n
		return n
	end

	-- 1) look up + crouch (anticipation)
	local lookPitch = math.clamp(math.atan2(anchor.Y - start.Y, flatDist(anchor, start)), 0.2, 0.75)
	play(A.LookUp, function(a)
		tick()
		local e = outQuad(a)
		put(start - UP * 0.35 * e, face, lookPitch * e, dtNow)
	end)
	local crouch = start - UP * 0.35
	-- 2) the tongue shoots out
	Sfx.Play("Thwip", 0.85)
	body:Set(POSE.Reach)
	play(A.Shoot * sc, function(a)
		local now = tick()
		rainbow(now)
		put(crouch, face, lookPitch, dtNow)
		local m = mouthOf(char) or root.Position
		tongue:Draw(m, m:Lerp(anchor, outQuad(a)), TONGUE_W, 0.18 * (1 - a) + 0.05, now)
	end)
	-- 3) latch: splat + a little coil, frog winds up
	Sfx.Play("Grab", 1.05)
	FxLayers.Burst(anchor, { color = PINK, size = 2.2, dir = outward + UP, normal = outward, count = 0.8 })
	play(A.Latch, function(a)
		local now = tick()
		rainbow(now)
		put(crouch - UP * 0.25 * math.sin(a * math.pi), face, lookPitch + 0.1 * math.sin(a * math.pi), dtNow)
		tongue:DrawWrap(mouthOf(char) or root.Position, CFrame.new(anchor), wrapR, 0.5, TONGUE_W, 0.06, now, a)
	end)
	-- 4) yanked up in an arc, the tongue shortening as it pulls
	Sfx.Play("Swoosh", 1.1)
	local ctrl = (crouch + hang) / 2 + outward * (2.5 * sc) + UP * (1.5 * sc)
	play(A.Yank * sc, function(a)
		local now = tick()
		rainbow(now)
		local e = inOut(a)
		-- arms still up the tongue, legs trailing; the legs swing harder in the middle of the arc
		body:Set(ReactiveBody.Mix(POSE.Reach, POSE.Trail, math.min(1, a * 2.5)))
		local pos = bezier(crouch, ctrl, hang, e)
		local toA = anchor - pos
		local pitch = math.clamp(math.atan2(toA.Y, Vector3.new(toA.X, 0, toA.Z).Magnitude), -0.2, 1.1)
		put(pos, face, pitch * (1 - e * 0.6), dtNow)
		tongue:DrawWrap(mouthOf(char) or pos, CFrame.new(anchor), wrapR, 0.5, TONGUE_W, 0.04 + 0.08 * (1 - a), now, 1)
	end)
	-- 5) grabs the edge, hangs a moment
	Sfx.Play("Pop", 0.8, 0.6)
	body:Set(POSE.Hang)
	play(A.Grab, function(a)
		local now = tick()
		rainbow(now)
		put(hang + UP * 0.12 * math.sin(a * math.pi * 2), inward, 0.25, dtNow)
		tongue:DrawWrap(mouthOf(char) or hang, CFrame.new(anchor), wrapR, 0.5, TONGUE_W * 0.9, 0.03, now, 1)
	end)
	-- 6) pulls itself up over the edge, the tongue snaps back in
	Sfx.Play("Slurp", 1.15, 0.7)
	local over = Vector3.new(hang.X, edge.Y + 0.6, hang.Z)
	body:Set(POSE.PullUp)
	play(A.PullUp, function(a)
		local now = tick()
		rainbow(now)
		local e = outQuad(a)
		put(bezier(hang, over, edge, e), inward, 0.25 - 0.6 * e, dtNow)
		local r = math.clamp(1 - a / 0.5, 0, 1)
		if r > 0 then
			local m = mouthOf(char) or root.Position
			tongue:Draw(m, m:Lerp(anchor, r), TONGUE_W, 0.12 * r, now)
		else
			tongue:Hide()
		end
	end)
	tongue:Destroy()
	-- 7) small hop onto the landing
	body:Set(POSE.Land)
	play(A.Hop, function(a)
		tick()
		local e = inOut(a)
		put(edge:Lerp(land, e) + UP * math.sin(a * math.pi) * 1.4, inward, -0.35 * (1 - e), dtNow)
	end)
	put(land, inward, 0, dtNow)
	root.AssemblyLinearVelocity = Vector3.zero
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Landed)
	Sfx.Play("Boing", 1.2, 0.6)
	FxLayers.Burst(topOf(g.landing), { color = Color3.fromRGB(190, 230, 140), size = 2, dir = UP, normal = UP, count = 0.6, light = false })
	body:Release(0.35)
	camEnd(inward)
end

local function miss(c)
	local char, root, hum = charParts()
	if not char then return end
	local g = c.g
	local anchor = g.anchor.Position
	local outward = flat(anchor - g.landing.Position)
	local start = root.Position
	local face = flat(anchor - start)
	local slap = anchor - UP * 3 + outward * 0.4
	local tongue = newTongue(player)
	local lookPitch = math.clamp(math.atan2(anchor.Y - start.Y, flatDist(anchor, start)), 0.2, 0.75)
	hum.PlatformStand = true
	local function put(pitch, yaw)
		root.CFrame = CFrame.lookAt(start, start + face) * CFrame.Angles(0, yaw or 0, 0) * CFrame.Angles(pitch, 0, 0)
		root.AssemblyLinearVelocity = Vector3.zero
	end
	local body = ReactiveBody.new(char)
	activeBody = body
	body:Set(POSE.Crouch)
	body:Blend(1, 10)
	play(A.LookUp, function(a) put(lookPitch * outQuad(a)) end)
	Sfx.Play("Thwip", 0.8)
	body:Set(POSE.Reach)
	play(A.Shoot, function(a)
		put(lookPitch)
		local m = mouthOf(char) or start
		tongue:Draw(m, m:Lerp(slap, outQuad(a)), TONGUE_W, 0.15, os.clock())
	end)
	-- slap! on the rock, it droops and slides off
	Sfx.Play("Fail")
	FxLayers.Burst(slap, { color = ROCK, size = 1.6, dir = outward + UP * 0.3, normal = outward, count = 0.7, light = false })
	popResult("MISSED!", Color3.fromRGB(255, 120, 120))
	body:Set(POSE.Stagger) -- the slap jolts back through the body
	play(0.35, function(a)
		local m = mouthOf(char) or start
		tongue:Draw(m, slap - UP * 2.2 * a * a + outward * 0.6 * a, TONGUE_W, 0.15 + 0.35 * a, os.clock())
		put(lookPitch * (1 - a), math.sin(a * math.pi * 4) * 0.12 * (1 - a))
	end)
	local droop = slap - UP * 2.2 + outward * 0.6
	play(0.18, function(a)
		local m = mouthOf(char) or start
		tongue:Draw(m, droop:Lerp(m, a), TONGUE_W, 0.2 * (1 - a), os.clock())
		put(0)
	end)
	tongue:Destroy()
	hum.PlatformStand = false
	body:Release(0.3)
	camEnd(face)
end

---------------------------------------------------------------- rock slide (islet routes)
-- Owner: "if you fail one of the 3 grapples ... a rock slide that will come down and knock you back to the old island
-- ... have an animation of the character like kind of falling, and then move them back".
-- Rocks: ReplicatedStorage.GrappleRockSlide (copied by GrappleService from ServerStorage.GrappleIsletKit.RockSlide,
-- the Blender debris kit) or plain stud rocks if it isn't there. They tumble off the islet's lip in an arc at `aim`.
local rockKit = nil
local rockTheme: string? = nil -- the route's kit theme (Grass / Snow / Sand / Fantasy) for the slide being played
local function rockTemplate(): Instance?
	if rockKit == nil then rockKit = ReplicatedStorage:FindFirstChild("GrappleRockSlide") or false end
	if not rockKit then return nil end
	-- RockSlide.<Theme> folders of pieces (or loose pieces)
	local from = rockTheme and rockKit:FindFirstChild(rockTheme) or nil
	if not from then
		local themes = {}
		for _, x in rockKit:GetChildren() do if x:IsA("Folder") then table.insert(themes, x) end end
		from = if #themes > 0 then themes[math.random(1, #themes)] else rockKit
	end
	local list = {}
	for _, x in from:GetChildren() do if x:IsA("Model") or x:IsA("BasePart") then table.insert(list, x) end end
	return if #list > 0 then list[math.random(1, #list)] else nil
end
local function newRock(size: number): (Instance, (CFrame) -> ())
	local tpl = rockTemplate()
	if tpl and (tpl:IsA("Model") or tpl:IsA("BasePart")) then
		local r = tpl:Clone()
		for _, d in r:GetDescendants() do
			if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false end
		end
		if r:IsA("BasePart") then
			r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch = true, false, false, false
			r.Size = r.Size * (size / math.max(r.Size.X, r.Size.Y, r.Size.Z))
			r.Parent = tongueFolder
			return r, function(cf) r.CFrame = cf end
		end
		pcall(function() r:ScaleTo(r:GetScale() * size / math.max(r:GetExtentsSize().X, 0.5)) end)
		r.Parent = tongueFolder
		return r, function(cf) r:PivotTo(cf) end
	end
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Material = Enum.Material.Slate
	p.Color = ROCK:Lerp(Color3.fromRGB(96, 84, 74), math.random())
	p.Size = Vector3.new(size, size * (0.7 + math.random() * 0.4), size * (0.8 + math.random() * 0.4))
	p.Parent = tongueFolder
	return p, function(cf) p.CFrame = cf end
end
-- n rocks from `lip` (the islet top edge) tumbling down past `aim` over `dur` s (non-blocking); dust where they go over
local function rockSlide(lip: Vector3, outward: Vector3, aim: Vector3, n: number, dur: number, delayEach: number?)
	local side = outward:Cross(UP).Unit
	FxLayers.Burst(lip, { color = Color3.fromRGB(170, 150, 120), size = 3, dir = outward + UP * 0.5, normal = outward, count = 1, light = false })
	for i = 1, n do
		task.delay((i - 1) * (delayEach or 0.06), function()
			local size = 1.2 + math.random() * 2.4
			local rock, put = newRock(size)
			local from = lip + side * (math.random() * 8 - 4) + UP * (0.5 + math.random())
			local to = aim + side * (math.random() * 5 - 2.5) - UP * (10 + math.random() * 14) + outward * (4 + math.random() * 6)
			local ctrl = from + outward * (3 + math.random() * 3) + UP * (1 + math.random() * 2)
			local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 18
			local t0 = os.clock()
			local life = dur * (0.85 + math.random() * 0.3)
			local conn
			conn = RunService.Heartbeat:Connect(function()
				local a = (os.clock() - t0) / life
				if a >= 1 or not rock.Parent then
					conn:Disconnect()
					rock:Destroy()
					return
				end
				local e = a * a -- falls faster and faster
				local t = os.clock() - t0
				put(CFrame.new(bezier(from, ctrl, to, e)) * CFrame.Angles(spin.X * t, spin.Y * t, spin.Z * t))
			end)
		end)
	end
end

-- the whole slide for the local player: res = the server's answer (feet = where you end up, look, slideTime)
local function slide(c, res)
	local char, root, hum = charParts()
	if not char then return end
	local S = Climb.Slide
	rockTheme = res.theme
	local g = c.g
	local anchor = g.anchor.Position
	local outward = flat(anchor - g.landing.Position) -- from the islet out over the gap (toward us)
	local start = root.Position
	local face = flat(anchor - start)
	local lookPitch = math.clamp(math.atan2(anchor.Y - start.Y, flatDist(anchor, start)), 0.2, 0.9)
	local lip = Vector3.new(anchor.X, topOf(g.landing).Y + 0.5, anchor.Z) - outward * 2.5
	local tongue = newTongue(player)
	local body = ReactiveBody.new(char)
	activeBody = body
	body:Set(POSE.Reach)
	body:Blend(1, 12)
	hum.PlatformStand = true
	local function put(pos, pitch, roll)
		root.CFrame = CFrame.lookAt(pos, pos + face) * CFrame.Angles(pitch, 0, roll or 0)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	local shake = 0
	local follow = Climb.Camera.FOLLOW
	-- camera: the same wide shot (the rocks come down the islet's face in view); while you're knocked off, its aim
	-- follows you down (2026-12-16)
	cam.rate, cam.direct = 9, false
	cam.goal = function()
		local j = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shake
		return shotCF(c, follow, j)
	end

	-- 1) the tongue slaps the cliff, the cliff top rumbles, first pebbles
	Sfx.Play("Thwip", 0.8)
	Sfx.Play("Fail")
	popResult("ROCK SLIDE!", Color3.fromRGB(255, 160, 90))
	local slap = anchor - UP * 3 + outward * 0.4
	play(S.Rumble, function(a)
		shake = 0.25 + 0.35 * a
		put(start, lookPitch, 0)
		local m = mouthOf(char) or start
		local r = if a < 0.5 then outQuad(a * 2) else 1 - (a - 0.5) * 2
		if r > 0.02 then tongue:Draw(m, m:Lerp(slap, r), TONGUE_W, 0.15, os.clock()) else tongue:Hide() end
	end)
	tongue:Destroy()
	rockSlide(lip, outward, start, 4, S.Shield + 0.35, 0.03)
	-- 2) rocks tumble down at you: arms up over the head
	body:Set(POSE.Shield)
	Sfx.Play("Pop", 0.5, 0.8)
	rockSlide(lip, outward, start, 7, S.Shield + S.Fall * 0.6, 0.05)
	play(S.Shield, function(a)
		shake = 0.6 + 0.4 * a
		put(start - UP * 0.3 * a, lookPitch * (1 - a) - 0.2 * a, math.sin(a * 30) * 0.04)
	end)
	-- 3) hit! knocked off, tumbling and flailing as you fall away
	Sfx.Play("Swoosh", 0.7)
	Sfx.Play("Pop", 0.4, 1)
	FxLayers.Burst(start + UP, { color = Color3.fromRGB(180, 160, 130), size = 3, dir = -face + UP * 0.4, normal = -face, count = 1.2, light = false })
	body:Set(POSE.Hit)
	local vel = -face * 16 + UP * 12
	local pos = start
	local spinAxis = face:Cross(UP).Unit
	local spin = 0
	local tPrev = os.clock()
	local t0 = tPrev
	play(S.Fall, function(a)
		local now = os.clock()
		local dt = math.min(now - tPrev, 1 / 20)
		tPrev = now
		vel += Vector3.new(0, -70 * dt, 0)
		pos += vel * dt
		spin += dt * 7
		shake = 0.6 * (1 - a)
		follow = Climb.Camera.FOLLOW + (Climb.Camera.SLIDE_FOLLOW - Climb.Camera.FOLLOW) * math.min(1, a * 2)
		body:Set(ReactiveBody.Mix(POSE.Hit, ReactiveBody.Flail(now - t0, 1), math.min(1, a * 3)))
		root.CFrame = CFrame.lookAt(pos, pos + face) * CFrame.fromAxisAngle(Vector3.xAxis, -spin)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if a > 0.75 then fade((a - 0.75) / 0.25) end
	end)
	-- 4) back on the start island: thump, dust, stagger
	local feet = res and typeof(res.feet) == "Vector3" and res.feet or start
	local look = res and typeof(res.look) == "Vector3" and flat(res.look) or face
	local so = standOffset(root, hum)
	local land = feet + UP * (so + 0.1)
	root.CFrame = CFrame.lookAt(land, land + look)
	root.AssemblyLinearVelocity = Vector3.zero
	-- under the fade, cut to your own camera from before the grapple, round the frog on the start island
	local sv = cam.saved
	local camLook = if sv and sv.look then sv.look else (look * math.cos(0.35) - UP * math.sin(0.35)).Unit
	local focus = land + UP * 1.5
	cam.goal = nil
	cam.cf = CFrame.lookAt(ClearView.SafeCamera(focus, focus - camLook * (if sv and sv.zoom then sv.zoom else cam.dist)), focus)
	camera.CFrame = cam.cf
	face = look
	fade(0, 0.3)
	shake = 0.3
	body:Set(POSE.Stagger)
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Landed)
	Sfx.Play("Boing", 0.7, 0.7)
	FxLayers.Burst(feet, { color = Color3.fromRGB(190, 175, 150), size = 2.5, dir = UP, normal = UP, count = 0.8, light = false })
	play(S.Land, function(a)
		shake = 0.3 * (1 - a)
		body:Set(ReactiveBody.Mix(POSE.Stagger, POSE.Rest, a))
	end)
	body:Release(0.3)
	camEnd(look)
end

---------------------------------------------------------------- the ring
local function release()
	if state ~= "ring" or not cur or cur.sent then return end
	local c = cur
	c.sent = true
	local stamp = workspace:GetServerTimeNow()
	local ringCfg = Climb.Ring(c.k)
	local phase = (stamp - c.begin) / ringCfg.Time
	local good = phase >= ringCfg.From and phase <= ringCfg.To
	catcher.Visible = false
	ringStroke.Color = if good then GREEN else Color3.fromRGB(255, 120, 120)
	if good then Sfx.Play("Perfect", 1.1, 0.7) end
	task.spawn(function()
		local ok, res = pcall(GrappleRF.InvokeServer, GrappleRF, "hit", c.k, stamp)
		ringFrame.Visible = false
		if cur ~= c then return end
		local okAll = pcall(function()
			if ok and type(res) == "table" and res.ok and res.hit then
				state = "climb"
				popResult("GRAPPLE!", GREEN)
				climb(c)
			elseif ok and type(res) == "table" and res.slide then
				state = "slide"
				cooldownUntil = os.clock() + (res.cooldown or Climb.SlideTime())
				slide(c, res)
			else
				state = "miss"
				cooldownUntil = os.clock() + (if ok and type(res) == "table" and res.cooldown then res.cooldown else Climb.MISS_COOLDOWN)
				miss(c)
			end
		end)
		if cur == c then finish() end
		if not okAll then finish() end
	end)
end

local function startRing()
	if state ~= "idle" or os.clock() < cooldownUntil then return end
	local hill, g = candidate()
	if not g then return end
	local char, root = charParts()
	if not char then return end
	-- 2026-12-16: a locked island is refused here, before the camera, the ring or the clean screen move anything (the
	-- server's begin still runs so its "needs X tongue" notice shows; a stale OK is cancelled at once)
	local okData, data = pcall(ClientData.Get)
	if okData and type(data) == "table" and not Econ.ZoneOpen(data, hill.zone) then
		cooldownUntil = os.clock() + 1.5
		popResult("Unlock this island first!", WHITE)
		Sfx.Play("Fail")
		task.spawn(function()
			local ok, res = pcall(GrappleRF.InvokeServer, GrappleRF, "begin", g.k, workspace:GetServerTimeNow())
			if ok and type(res) == "table" and res.ok then pcall(GrappleRF.InvokeServer, GrappleRF, "cancel", g.k) end
		end)
		return
	end
	local c = { hill = hill, g = g, k = g.k, begin = workspace:GetServerTimeNow() }
	-- 2026-12-16: islet routes AND Garden ledges get the wide side-on shot, on the side with more open air (raycast)
	c.side = pickSide(root.Position, g.anchor.Position)
	cur, state = c, "ring"
	button.Visible = false
	cam.saved = { cf = camera.CFrame, type = camera.CameraType, subject = camera.CameraSubject, fov = camera.FieldOfView,
		look = camera.CFrame.LookVector, zoom = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 0.5, 400) }
	lock(true)
	-- turn to the cliff; the camera eases out to the wide shot
	local face = flat(g.anchor.Position - root.Position)
	root.CFrame = CFrame.lookAt(root.Position, root.Position + face)
	camStart()
	c.shot = makeShot(c, root.Position)
	camTween(Climb.Camera.IN, function() return shotCF(c, 0) end, function()
		local _, r = charParts()
		return r and r.Position + UP * 2
	end)
	-- anything small between the camera and the frog (a tree, a fence, a sign) goes see-through on your screen
	ClearView.Start("Grapple", function()
		local _, r = charParts()
		return if r then { r.Position + UP * 1.5 } else {}
	end, function() return { tongueFolder } end)
	ringStroke.Color = WHITE
	ring.Size = UDim2.fromScale(1.8, 1.8)
	ringFrame.Visible = true
	catcher.Visible = true
	Sfx.Play("Pop", 1.3, 0.5)
	task.spawn(function()
		local ok, res = pcall(GrappleRF.InvokeServer, GrappleRF, "begin", c.k, c.begin)
		if cur ~= c then return end
		if ok and type(res) == "table" and res.ok then
			if type(res.begin) == "number" then c.begin = res.begin end
			-- the grapple is on: everything else goes until finish(). 2026-12-16 (owner: "while grappling up ledges in
			-- garden, don't make decor invisible"): Garden ledges keep the map decor + plants, only critters / bugs /
			-- power-ups and their tags go; islet routes hide decor as before
			SceneDeclutter.Start("Grapple", { hud = true, keepDecor = c.hill.kind ~= "Route" })
		elseif state == "ring" and not c.sent then
			local reason = ok and type(res) == "table" and res.reason
			if reason == "cooldown" then cooldownUntil = os.clock() + (res.wait or 1) end
			popResult(if reason == "locked" then "Unlock this island first!" elseif reason == "far" then "Get closer to the cliff!" else "Not now!", WHITE)
			pcall(GrappleRF.InvokeServer, GrappleRF, "cancel", c.k)
			finish(true) -- refused: the camera goes back to exactly where it was
		end
	end)
end

RunService.Heartbeat:Connect(function()
	if state == "ring" and cur then
		local c = cur
		local ringCfg = Climb.Ring(c.k)
		local phase = (workspace:GetServerTimeNow() - c.begin) / ringCfg.Time
		if not c.sent then
			ring.Size = UDim2.fromScale(math.max(1.8 - 0.9 * phase, 0.6), math.max(1.8 - 0.9 * phase, 0.6))
			local good = phase >= ringCfg.From and phase <= ringCfg.To
			ringStroke.Color = if good then GREEN else WHITE
			cibleStroke.Color = if good then GREEN else GOLD
		end
		local screen, onScreen = camera:WorldToViewportPoint(c.g.anchor.Position)
		local vs = camera.ViewportSize
		-- (math.max: a tiny / minimised window must not make clamp's max < min)
		local x = if onScreen then math.clamp(screen.X, 90, math.max(90, vs.X - 90)) else vs.X / 2
		local y = if onScreen then math.clamp(screen.Y, 90, math.max(90, vs.Y - 160)) else vs.Y * 0.4
		-- 2026-12-16 (UI audit): viewport px -> this gui's own space. The gui ignores the top bar but keeps clear of a
		-- notch (DeviceSafeInsets), so on a notched phone it starts 44 px in and the ring sat 44 px off the anchor.
		local o = gui.AbsolutePosition + GuiService:GetGuiInset()
		ringFrame.Position = UDim2.fromOffset(x - o.X, y - o.Y)
		if not c.sent and phase > 1 + Climb.RING_OVERRUN then release() end -- too late = a miss
		return
	end
	if state ~= "idle" then button.Visible = false return end
	local _, g = candidate()
	button.Visible = g ~= nil
	if g then
		local wait = cooldownUntil - os.clock()
		buttonText(if wait > 0 then ("WAIT %.1f"):format(wait) else "GRAPPLE!")
		keyHint.Visible = UserInputService.KeyboardEnabled and wait <= 0
	end
end)

button.Activated:Connect(startRing)
catcher.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then release() end
end)
local RELEASE_KEYS = {
	[Enum.KeyCode.F] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.Space] = true,
	[Enum.KeyCode.ButtonA] = true, [Enum.KeyCode.ButtonY] = true, [Enum.KeyCode.ButtonR2] = true,
}
UserInputService.InputBegan:Connect(function(input, processed)
	if state == "ring" then
		if RELEASE_KEYS[input.KeyCode] then release() end
		return
	end
	if processed or state ~= "idle" then return end
	if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonY then startRing() end
end)
-- 2026-12-16: Studio-only test hook (automated Play checks): GrappleUI.DevGrapple:Fire("start") / Fire("release")
if RunService:IsStudio() then
	local dev = Instance.new("BindableEvent")
	dev.Name = "DevGrapple"
	dev.Event:Connect(function(what)
		if what == "start" then startRing() elseif what == "release" then release() end
	end)
	dev.Parent = gui
end

-- 2026-12-16: dying mid-grapple gives the HUD, critters and camera back at once (the respawn does it again)
local function watchDeath(char: Model)
	local hum = char:WaitForChild("Humanoid", 10)
	if not (hum and hum:IsA("Humanoid")) then return end
	hum.Died:Connect(function()
		if state == "idle" and not SceneDeclutter.Active("Grapple") then return end
		local c = cur
		if c then task.spawn(pcall, GrappleRF.InvokeServer, GrappleRF, "cancel", c.k) end
		finish()
	end)
end
if player.Character then task.spawn(watchDeath, player.Character) end
player.CharacterAdded:Connect(function(char)
	if cur then pcall(GrappleRF.InvokeServer, GrappleRF, "cancel", cur.k) end
	finish()
	tongueFolder:ClearAllChildren()
	task.spawn(watchDeath, char)
end)

---------------------------------------------------------------- other players' grapples
GrappleFx.OnClientEvent:Connect(function(who: Player, anchor: Vector3, hit: boolean, slap: Vector3, slid: boolean?)
	if who == player or not who.Character then return end
	local char = who.Character
	if slid then -- their rock slide (cheap: just the rocks, their own client moves them)
		local root = char:FindFirstChild("HumanoidRootPart")
		if root and (root.Position - camera.CFrame.Position).Magnitude < 400 then
			local outward = flat(root.Position - anchor)
			task.delay(Climb.Slide.Rumble, rockSlide, anchor - outward * 2 + UP * 0.5, outward, root.Position, 8, Climb.Slide.Shield + 0.6, 0.05)
		end
	end
	task.spawn(function()
		local tongue = newTongue(who)
		task.wait(A.LookUp)
		local goal = if hit then anchor else slap
		play(A.Shoot, function(a)
			local m = mouthOf(char)
			if m then tongue:Draw(m, m:Lerp(goal, outQuad(a)), TONGUE_W, 0.15, os.clock()) end
		end)
		if hit then
			play(A.Latch + A.Yank + A.Grab, function()
				local m = mouthOf(char)
				if m then tongue:DrawWrap(m, CFrame.new(anchor), 0.5, 0.5, TONGUE_W, 0.05, os.clock(), 1) end
			end)
		else
			play(0.35, function(a)
				local m = mouthOf(char)
				if m then tongue:Draw(m, goal - UP * 2.2 * a * a, TONGUE_W, 0.15 + 0.35 * a, os.clock()) end
			end)
			goal -= UP * 2.2
		end
		play(0.15, function(a)
			local m = mouthOf(char)
			if m then tongue:Draw(m, (if hit then anchor else goal):Lerp(m, a), TONGUE_W, 0.1, os.clock()) end
		end)
		tongue:Destroy()
	end)
end)
