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
2026-12-16c (owner: "make the rockslide animation longer when falling, have bigger rocks and debrie"):
  - the rock slide is 3.8 s (was 2.45; the fall 2.3 s, was 1.25; ClimbConfig.Slide): big boulders, medium rocks and
    small debris (ClimbConfig.SlideRocks), dust clouds + pebbles where they land, a camera kick when a boulder hits
    you; you're swept off your ledge's edge and tumble down the gap with the debris (not back through the island)
  - a missed hill ledge (Garden + island hills) shakes a few rocks loose down the cliff in front of you; you stay
2026-12-22 (owner: "When grappling to next island make sure to not put the camera in the characters head when you land"):
  - camEnd hands back a sane camera: behind the frog (facing the way it landed), the pre-grapple zoom but never under
    CAM_MIN_ZOOM studs, CameraSubject = your Humanoid, and the normal camera's zoom is forced there for a moment (it
    could stay at a zoom taken while a wall had pushed it into your head at the start, and land you in first person)
2026-12-22 the Grappling Hook pass (owner: "allows you to skip all grappling in the game, by holding it out and
grappling it will skip to the highest point of that grapple, like the top of an island"; ClimbConfig.Hook):
  - a HOOK button beside GRAPPLE (or H / gamepad X): owners hold the hook out (the server sets HookOut, every client draws
    the Blender hook, ReplicatedStorage.GrappleHookModel, in that frog's hand); not owned = the pass prompt (Remotes.Buy)
  - hook out + GRAPPLE: no ring. The server ("hook") checks it like any grapple (island locks too), then the hook flies
    up on the tongue rope to the TOP of that hill / route and pulls the frog all the way up (the climb animation, hook
    instead of tongue). Hook put away = the normal ring grapple
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")
local Debris = game:GetService("Debris")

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
-- 2026-12-22 (owner: "improve the grapple button and say what button to press"): under each button, PRESS + a white
-- keycap like the tutorial's. The key follows what you play with (keyboard F / H, gamepad Y / X); hidden on touch.
-- k undoes the button's own UIScale, so both rows are the same size on screen.
local KEY_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local KEY_INK = Color3.fromRGB(25, 15, 35)
local function keyRow(parent: GuiObject, k: number)
	local row = Instance.new("Frame")
	row.Name = "KeyHint"
	row.AnchorPoint = Vector2.new(0.5, 0)
	row.Position = UDim2.new(0.5, 0, 1, 10 * k)
	row.Size = UDim2.fromOffset(160 * k, 34 * k)
	row.BackgroundTransparency = 1
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 8 * k)
	list.Parent = row
	local press = Instance.new("TextLabel")
	press.Name = "Press"
	press.LayoutOrder = 1
	press.AutomaticSize = Enum.AutomaticSize.X
	press.Size = UDim2.fromOffset(0, 30 * k)
	press.BackgroundTransparency = 1
	press.FontFace = KEY_FONT
	press.TextSize = 18 * k
	press.TextColor3 = WHITE
	press.Text = "PRESS"
	local ps = Instance.new("UIStroke")
	ps.Thickness = 2.5 * k
	ps.Color = KEY_INK
	ps.Parent = press
	press.Parent = row
	local cap = Instance.new("TextLabel")
	cap.Name = "Cap"
	cap.LayoutOrder = 2
	cap.Size = UDim2.fromOffset(34 * k, 32 * k)
	cap.BackgroundColor3 = WHITE
	cap.FontFace = KEY_FONT
	cap.TextSize = 20 * k
	cap.TextColor3 = KEY_INK
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 8 * k)
	cc.Parent = cap
	local cs = Instance.new("UIStroke")
	cs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	cs.Thickness = 3 * k
	cs.Color = KEY_INK
	cs.Parent = cap
	cap.Parent = row
	row.Parent = parent
	return row, cap
end
local HOOK_PHONE = require(ReplicatedStorage:WaitForChild("UIResponsive")).IsPhone()
local HOOK_SCALE = if HOOK_PHONE then 0.46 else 0.62 -- 2026-12-23 (owner): smaller on phones, GRAPPLE stays
local keyHint, keyCap = keyRow(button, 1 / 0.85)
local function buttonText(t: string)
	for _, n in { "Texte", "Ombre" } do
		local l = button:FindFirstChild(n)
		if l and l:IsA("TextLabel") then l.Text = t end
	end
	if button:IsA("TextButton") then button.Text = t end
end

-- 2026-12-22 the HOOK button (Grappling Hook pass): a smaller copy of GRAPPLE to its left, with the hook picture
local HOOK_ICON = ShopConfig.Passes.GrapplingHook and ShopConfig.Passes.GrapplingHook.Icon or ""
local hookButton = button:Clone()
hookButton.Name = "HookButton"
hookButton.Position = UDim2.new(0.5, -128, 0.68, 17) -- (bottoms level with GRAPPLE's)
hookButton:FindFirstChildOfClass("UIScale").Scale = HOOK_SCALE
-- 2026-12-22: on phones both ended ~10 px inside the hotbar slot; there they sit just above it
if require(ReplicatedStorage:WaitForChild("UIResponsive")).IsPhone() then
	button.Position = UDim2.new(0.5, 0, 1, -126)
	hookButton.Position = UDim2.new(0.5, -111, 1, -97)
	-- 2026-12-23 (Bugs 125): USE LUCKY moves up beside Jump on some phones; GRAPPLE and HOOK then sit just above it
	task.spawn(function()
		local lift = 0
		while true do
			task.wait(0.2)
			if not button.Visible then continue end
			local holder = pg:FindFirstChild("LuckyYoink")
			local lucky = holder and holder:FindFirstChild("UseLucky")
			local want = 0
			if lucky and lucky.Visible and lucky.AbsoluteSize.X > 0 then
				local lp, ls = lucky.AbsolutePosition, lucky.AbsoluteSize
				for _, b in { button, hookButton } do
					local p, s = b.AbsolutePosition, b.AbsoluteSize
					local low = p.Y + s.Y + lift -- its bottom without the lift
					if p.X < lp.X + ls.X + 6 and lp.X < p.X + s.X + 6 and low > lp.Y - 6 then want = math.max(want, low - lp.Y + 6) end
				end
			end
			if math.abs(want - lift) > 0.5 then
				lift = want
				button.Position = UDim2.new(0.5, 0, 1, -126 - lift)
				hookButton.Position = UDim2.new(0.5, -111, 1, -97 - lift)
			end
		end
	end)
	-- the "Grapple to the ..." sign hangs right behind the counters and POND while you stand at it: off while GRAPPLE shows
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		local map = workspace:FindFirstChild("Map")
		local routes = map and map:FindFirstChild("IsletRoutes")
		for _, r in routes and routes:GetChildren() or {} do
			local signs = r:FindFirstChild("ClimbSigns")
			local foot = signs and signs:FindFirstChild("Foot")
			local bb = foot and foot:FindFirstChildOfClass("BillboardGui")
			if bb then bb.Enabled = not button.Visible end
		end
	end)
end
do -- the frog-tongue picture and GRAPPLE's key row were copied along: out
	for _, n in { "KeyHint", "Icone" } do
		local d = hookButton:FindFirstChild(n)
		if d then d:Destroy() end
	end
end
local hk, hookCap = keyRow(hookButton, 1 / HOOK_SCALE)
do -- the hook itself, in 3D (the shop picture if the model is missing)
	local src = ReplicatedStorage:FindFirstChild("GrappleHookModel")
	local pic: any
	if src and src:IsA("Model") then
		pic = Instance.new("ViewportFrame")
		pic.Ambient = Color3.fromRGB(190, 190, 200)
		pic.LightColor = WHITE
		pic.LightDirection = Vector3.new(-0.5, -1, -0.8)
		local m = src:Clone()
		m:PivotTo(CFrame.Angles(0, math.rad(25), math.rad(-22)))
		m.Parent = pic
		local cf, size = m:GetBoundingBox()
		local vc = Instance.new("Camera")
		vc.FieldOfView = 30
		vc.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, math.max(size.X, size.Y) * 2.05 + size.Z / 2), cf.Position)
		vc.Parent = pic
		pic.CurrentCamera = vc
	else
		pic = Instance.new("ImageLabel")
		pic.Image = HOOK_ICON
	end
	pic.Name = "HookIcon"
	pic.BackgroundTransparency = 1
	pic.AnchorPoint = Vector2.new(0.5, 0.5)
	pic.Position = UDim2.new(0.5, 0, 0, 56)
	pic.Size = UDim2.fromOffset(116, 116)
	pic.ZIndex = 8
	pic.Parent = hookButton
end
-- its colour says its state: gold = get it, blue = put away, green = out
local HOOK_LOOKS = {
	get = { Color3.fromRGB(255, 214, 70), Color3.fromRGB(240, 150, 20), Color3.fromRGB(150, 85, 5) },
	off = { Color3.fromRGB(90, 190, 255), Color3.fromRGB(35, 115, 225), Color3.fromRGB(15, 60, 140) },
	on = { Color3.fromRGB(140, 240, 70), Color3.fromRGB(50, 180, 40), Color3.fromRGB(20, 100, 20) },
}
local hookLook = ""
local function setHookLook(name: string)
	if hookLook == name then return end
	hookLook = name
	local c = HOOK_LOOKS[name]
	local fond = hookButton:FindFirstChild("Fond", true)
	local grad = fond and fond:FindFirstChildOfClass("UIGradient")
	if fond and grad then
		fond.BackgroundColor3 = WHITE
		grad.Color = ColorSequence.new(c[1], c[2])
	end
	local bevel = hookButton:FindFirstChild("Biseau")
	local bg = bevel and bevel:FindFirstChildOfClass("UIGradient")
	if bevel and bg then
		bevel.BackgroundColor3 = WHITE
		bg.Color = ColorSequence.new(c[3])
	end
	hookButton.BackgroundColor3 = c[3]
end
hookButton.Parent = gui
local function hookText(t: string)
	for _, n in { "Texte", "Ombre" } do
		local l = hookButton:FindFirstChild(n)
		if l and l:IsA("TextLabel") then l.Text = t end
	end
	if hookButton:IsA("TextButton") then hookButton.Text = t end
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
fadeFrame.BackgroundColor3 = Color3.fromRGB(245, 238, 225)
fadeFrame.BackgroundTransparency = 1
fadeFrame.BorderSizePixel = 0
fadeFrame.ZIndex = 20
fadeFrame.Parent = gui
require(ReplicatedStorage:WaitForChild("UIResponsive")).CoverScreen(fadeFrame)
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
	-- shake (rock slide rumble + boulder hits) on top, never smoothed away and never kept in cam.cf
	local s = if cam.shake then cam.shake() else 0
	if s > 0.01 then
		local t = os.clock() * 23
		camera.CFrame = cam.cf * CFrame.new(math.noise(t, 1.7) * 2 * s, math.noise(t, 5.3) * 2 * s, 0)
			* CFrame.Angles(math.noise(t, 9.1) * 0.025 * s, math.noise(t, 13.7) * 0.025 * s, 0)
	else
		camera.CFrame = cam.cf
	end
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
local CAM_MIN_ZOOM = 14 -- 2026-12-22: the camera never comes back closer than this (was: in the frog's head)
-- 2026-12-22: the normal camera keeps its own zoom; pushing CameraMinZoomDistance up for a moment makes it take `dist`
local zoomToken = nil
local function forceZoom(dist: number)
	local minZ, maxZ = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
	if player:GetAttribute("GrappleMinZoom") then minZ = player:GetAttribute("GrappleMinZoom") end -- a forceZoom still running
	local d = math.clamp(dist, minZ, math.max(minZ, maxZ))
	if d <= minZ + 0.05 then return end
	local token = {}
	zoomToken = token
	player:SetAttribute("GrappleMinZoom", minZ)
	player.CameraMinZoomDistance = d
	task.delay(0.25, function()
		if zoomToken ~= token then return end
		zoomToken = nil
		player.CameraMinZoomDistance = minZ
		player:SetAttribute("GrappleMinZoom", nil)
	end)
end
local function camEnd(face: Vector3)
	if not cam.on then return end
	local sv = cam.saved
	-- behind the frog, facing the way it landed (on a new island: looking into it, not back at the route), at the
	-- pitch you had before (kept between ~11 and ~34 degrees down)
	local pitch = 0.35
	if sv and sv.look then pitch = math.clamp(math.asin(math.clamp(-sv.look.Y, -1, 1)), 0.2, 0.6) end
	local look = (flat(face) * math.cos(pitch) - UP * math.sin(pitch)).Unit
	local dist = math.max(if sv and sv.zoom then sv.zoom else cam.dist, CAM_MIN_ZOOM)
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
	cam.on, cam.goal, cam.direct, cam.shake = false, nil, false, nil
	local _, _, hum = charParts()
	if hum then camera.CameraSubject = hum end
	camera.CameraType = Enum.CameraType.Custom
	if g then camera.Focus = CFrame.new(g.Position + g.LookVector * dist) end
	forceZoom(dist)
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
local holdToken = nil -- 2026-12-21: set while finish() keeps the controls off until the server's landing check is done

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
	-- 2026-12-21 (owner: "after you reach the ledge there is a short time when you can move and it teleports you back
	-- after, dont let people move during that time"): the server checks you are on the Landing AnimTime +
	-- LAND_GRACE after it got the hit (later than the animation ends here), and walking off before then snapped you
	-- back. The controls stay off until the server clears the player's Grappling attribute (3 s at most).
	if player:GetAttribute("Grappling") then
		local token = {}
		holdToken = token
		task.spawn(function()
			local t0 = os.clock()
			while player:GetAttribute("Grappling") and os.clock() - t0 < 3 and holdToken == token do task.wait() end
			if holdToken == token then
				holdToken = nil
				if state == "idle" then lock(false) end
			end
		end)
	else
		holdToken = nil
		lock(false)
	end
	SceneDeclutter.Stop("Grapple") -- HUD, critters, bugs, decor and tags come back (no-op if never hidden)
	ClearView.Stop("Grapple")
	cam.direct, cam.shake = false, nil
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

-- 2026-12-22 the Grappling Hook model (ReplicatedStorage.GrappleHookModel, Blender: Art/GrappleHook): a loose copy,
-- anchored, no collisions, HAND_SIZE studs tall. Its +Y is the hook's top.
local function hookCopy(): Model?
	local src = ReplicatedStorage:FindFirstChild("GrappleHookModel")
	if not (src and src:IsA("Model")) then return nil end
	local m = src:Clone()
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.Massless, d.CastShadow = true, false, false, false, true, false
		end
	end
	pcall(function() m:ScaleTo(m:GetScale() * Climb.Hook.HAND_SIZE / math.max(m:GetExtentsSize().Y, 0.1)) end)
	return m
end
-- the hook flying with its top along dir (claws first)
local function hookCF(pos: Vector3, dir: Vector3): CFrame
	local d = if dir.Magnitude > 1e-3 then dir.Unit else UP
	if math.abs(d.Y) > 0.98 then return CFrame.new(pos) * (if d.Y > 0 then CFrame.identity else CFrame.Angles(math.pi, 0, 0)) end
	return CFrame.lookAt(pos, pos + d) * CFrame.Angles(-math.pi / 2, 0, 0)
end
local localHookHidden = false -- the hand hook hides while your own hook is thrown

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
	-- 2026-12-22 hook: the hook flies on the tongue rope to the TOP and pulls the frog up the whole way in one long arc
	local hookM = if c.hook then hookCopy() else nil
	local shootT, yankT = A.Shoot * sc, A.Yank * sc
	local dist = (anchor - start).Magnitude
	if c.hook then
		shootT, yankT = Climb.Hook.THROW, Climb.HookFlyTime(dist)
		localHookHidden = true
		if hookM then hookM.Parent = tongueFolder end
	end
	local function drawHook(tip: Vector3, from: Vector3)
		if hookM then hookM:PivotTo(hookCF(tip, tip - from)) end
	end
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
	play(shootT, function(a)
		local now = tick()
		rainbow(now)
		put(crouch, face, lookPitch, dtNow)
		local m = mouthOf(char) or root.Position
		local tip = m:Lerp(anchor, outQuad(a))
		tongue:Draw(m, tip, TONGUE_W, 0.18 * (1 - a) + 0.05, now)
		drawHook(tip, m)
	end)
	-- 3) latch: splat + a little coil, frog winds up
	Sfx.Play("Grab", 1.05)
	FxLayers.Burst(anchor, { color = PINK, size = 2.2, dir = outward + UP, normal = outward, count = 0.8 })
	play(A.Latch, function(a)
		local now = tick()
		rainbow(now)
		put(crouch - UP * 0.25 * math.sin(a * math.pi), face, lookPitch + 0.1 * math.sin(a * math.pi), dtNow)
		tongue:DrawWrap(mouthOf(char) or root.Position, CFrame.new(anchor), wrapR, 0.5, TONGUE_W, 0.06, now, a)
		drawHook(anchor + UP * 0.6, mouthOf(char) or root.Position)
	end)
	-- 4) yanked up in an arc, the tongue shortening as it pulls
	Sfx.Play("Swoosh", 1.1)
	local ctrl = (crouch + hang) / 2 + outward * (2.5 * sc) + UP * (1.5 * sc)
	if c.hook then
		-- one long arc: bulging up (and a little back toward where you came from) so it clears the islets on the way
		local len = (hang - crouch).Magnitude
		ctrl = (crouch + hang) / 2 + flat(crouch - hang) * (len * Climb.Hook.ARC * 0.5) + UP * (len * Climb.Hook.ARC + 2)
	end
	play(yankT, function(a)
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
			local tip = m:Lerp(anchor, r)
			tongue:Draw(m, tip, TONGUE_W, 0.12 * r, now)
			drawHook(tip, m)
		else
			tongue:Hide()
			if hookM then hookM:Destroy() hookM = nil end
		end
	end)
	tongue:Destroy()
	if hookM then hookM:Destroy() end
	localHookHidden = false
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

---------------------------------------------------------------- rock slide (islet routes) + falling rocks (hill misses)
-- Owner: "if you fail one of the 3 grapples ... a rock slide that will come down and knock you back to the old island
-- ... have an animation of the character like kind of falling, and then move them back".
-- 2026-12-16c owner: "make the rockslide animation longer when falling, have bigger rocks and debrie": three sizes
-- (big boulders 5-8 studs that bounce on your ledge with a dust cloud + a pebble spray, medium rocks 2-3.5, small
-- debris 0.5-1.2), dust clouds, a camera kick when a boulder hits you, and you fall down the gap with them for longer.
-- A missed hill ledge (Garden, island hills) gets a small fall of rocks down the cliff in front of you (you stay).
-- Cheap + client-side only: anchored, no collide / query / touch, all moved by ONE Heartbeat loop (BulkMoveTo); stud
-- debris parts are pooled, kit rocks destroyed when done; never more than Climb.SlideRocks.MAX alive.
-- Rocks: ReplicatedStorage.GrappleRockSlide (copied by GrappleService from ServerStorage.GrappleIsletKit.RockSlide,
-- the Blender debris kit) or plain stud rocks if it isn't there.
local RK = Climb.SlideRocks
local ROCK_DARK = Color3.fromRGB(96, 84, 74)
local rockFolder = Instance.new("Folder")
rockFolder.Name = "GrappleRockFx"
rockFolder.Parent = workspace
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
local live = {} -- rocks in the air: { obj, part?, pooled?, t0, life, at(a, t) -> (CFrame, scale?), hits = { { a, fn } } }
local partPool = {}
local driver: RBXScriptConnection? = nil
local function freeRock(r)
	if r.pooled and r.part.Parent then
		r.part.Parent = nil
		if #partPool < RK.MAX then table.insert(partPool, r.part) else r.part:Destroy() end
	else
		r.obj:Destroy()
	end
end
-- a rock `size` studs across: a kit piece (boulders + medium rocks) or a pooled stud rock (debris, or no kit)
local function newRock(size: number, debris: boolean?)
	local tpl = if debris then nil else rockTemplate()
	if tpl and (tpl:IsA("Model") or tpl:IsA("BasePart")) then
		local r = tpl:Clone()
		for _, d in r:GetDescendants() do
			if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false end
		end
		if r:IsA("BasePart") then
			r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch = true, false, false, false
			r.Size = r.Size * (size / math.max(r.Size.X, r.Size.Y, r.Size.Z))
			r.Parent = rockFolder
			return { obj = r, part = r }
		end
		pcall(function() r:ScaleTo(r:GetScale() * size / math.max(r:GetExtentsSize().X, 0.5)) end)
		r.Parent = rockFolder
		return { obj = r }
	end
	local p = table.remove(partPool)
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Material = Enum.Material.Slate
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	end
	p.Color = ROCK:Lerp(ROCK_DARK, math.random())
	p.Size = Vector3.new(size, size * (0.6 + math.random() * 0.4), size * (0.7 + math.random() * 0.5))
	p.CastShadow = size > 1.5
	p.Parent = rockFolder
	return { obj = p, part = p, pooled = true }
end
local function stepRocks()
	local now = os.clock()
	local parts, cfs = {}, {}
	for i = #live, 1, -1 do
		local r = live[i]
		local a = (now - r.t0) / r.life
		if a >= 1 or not r.obj.Parent then
			live[i] = live[#live]
			live[#live] = nil
			freeRock(r)
			continue
		end
		while r.hits[1] and a >= r.hits[1].a do
			local h = table.remove(r.hits, 1)
			task.spawn(pcall, h.fn)
		end
		local cf, s = r.at(a, now - r.t0)
		if s and s ~= r.s then
			r.s = s
			if r.part then r.part.Size = r.size0 * s else pcall(r.obj.ScaleTo, r.obj, r.scale0 * s) end
		end
		if r.part then
			parts[#parts + 1] = r.part
			cfs[#cfs + 1] = cf
		else
			r.obj:PivotTo(cf)
		end
	end
	if #parts > 0 then workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged) end
	if #live == 0 and driver then
		driver:Disconnect()
		driver = nil
	end
end
-- r = newRock(...) + life + at(a, t) (+ hits): off it goes (or straight back to the pool when there are too many)
local function launch(r): boolean
	if #live >= RK.MAX then freeRock(r) return false end
	r.t0 = os.clock()
	r.hits = r.hits or {}
	if r.part then r.size0 = r.part.Size else r.scale0 = r.obj:GetScale() end
	local cf0 = r.at(0, 0)
	r.obj:PivotTo(cf0)
	table.insert(live, r)
	if not driver then driver = RunService.Heartbeat:Connect(stepRocks) end
	return true
end
local function randomSpin(k: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * k
end
-- a CFrame at `at` whose top faces `dir` (particle emitters shoot out of the top)
local function upTo(at: Vector3, dir: Vector3): CFrame
	local d = if dir.Magnitude > 1e-3 then dir.Unit else UP
	if math.abs(d.Y) > 0.97 then return if d.Y > 0 then CFrame.new(at) else CFrame.new(at) * CFrame.Angles(math.pi, 0, 0) end
	return CFrame.lookAt(at, at + d) * CFrame.Angles(-math.pi / 2, 0, 0)
end
-- dust cloud (rolls out, rises, fades) + grit (small dark specks that fly out and drop) at `at`; cleaned up by Debris
local KP = NumberSequenceKeypoint.new
local dustTpl, gritTpl
local function puff(at: Vector3, size: number, dir: Vector3?, grit: number?)
	if not dustTpl then
		dustTpl = Instance.new("ParticleEmitter")
		dustTpl.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dustTpl.Color = ColorSequence.new(Color3.fromRGB(224, 210, 184), Color3.fromRGB(158, 140, 114))
		dustTpl.Transparency = NumberSequence.new({ KP(0, 0.15), KP(0.5, 0.45), KP(1, 1) })
		dustTpl.Lifetime = NumberRange.new(1.4, 2.6)
		dustTpl.SpreadAngle = Vector2.new(80, 80)
		dustTpl.Drag = 2.2
		dustTpl.Rotation = NumberRange.new(0, 360)
		dustTpl.RotSpeed = NumberRange.new(-40, 40)
		dustTpl.LightInfluence = 0.6
		dustTpl.Rate = 0
		dustTpl.EmissionDirection = Enum.NormalId.Top
		gritTpl = dustTpl:Clone()
		gritTpl.Color = ColorSequence.new(Color3.fromRGB(112, 98, 84), Color3.fromRGB(68, 58, 50))
		gritTpl.Transparency = NumberSequence.new({ KP(0, 0), KP(0.8, 0), KP(1, 1) })
		gritTpl.Size = NumberSequence.new({ KP(0, 0.5), KP(1, 0.3) })
		gritTpl.Lifetime = NumberRange.new(0.7, 1.3)
		gritTpl.Speed = NumberRange.new(14, 30)
		gritTpl.SpreadAngle = Vector2.new(55, 55)
		gritTpl.Acceleration = Vector3.new(0, -80, 0)
		gritTpl.Drag = 0.4
		gritTpl.RotSpeed = NumberRange.new(-300, 300)
		gritTpl.LightInfluence = 1
	end
	local att = Instance.new("Attachment")
	att.Name = "RockDust"
	att.Parent = workspace.Terrain
	att.WorldCFrame = upTo(at, dir or UP)
	local dust = dustTpl:Clone()
	dust.Size = NumberSequence.new({ KP(0, size * 0.35), KP(1, size * 1.25) })
	dust.Speed = NumberRange.new(size * 0.8, size * 2)
	dust.Acceleration = Vector3.new(0, size * 0.25, 0)
	dust.Parent = att
	dust:Emit(math.clamp(math.floor(size * 2.2), 4, 18))
	if (grit or 0) > 0 then
		local g = gritTpl:Clone()
		g.Parent = att
		g:Emit(grit)
	end
	Debris:AddItem(att, 3)
end
-- n pebbles (pooled stud bits) thrown out from `at` along `dir`, falling under gravity
local function spray(at: Vector3, dir: Vector3, n: number)
	local d = if dir.Magnitude > 1e-3 then dir.Unit else UP
	for _ = 1, n do
		local r = newRock(0.35 + math.random() * 0.45, true)
		local v = (d * (0.6 + math.random() * 0.6) + UP * (0.6 + math.random() * 0.8)
			+ Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 1.4) * (10 + math.random() * 10)
		local spin = randomSpin(24)
		r.life = 0.9 + math.random() * 0.5
		r.at = function(_, t)
			return CFrame.new(at + v * t - UP * (40 * t * t)) * CFrame.Angles(spin.X * t, spin.Y * t, spin.Z * t)
		end
		launch(r)
	end
end
local groundRay = RaycastParams.new()
groundRay.FilterType = Enum.RaycastFilterType.Exclude
local function groundIgnore()
	local list = { rockFolder, tongueFolder }
	for _, p in Players:GetPlayers() do if p.Character then table.insert(list, p.Character) end end
	groundRay.FilterDescendantsInstances = list
end
-- the ground height at `pos` near height `y` (visible ground only; `y` if there's none)
local function groundAt(pos: Vector3, y: number): number
	local hit = workspace:Raycast(Vector3.new(pos.X, y + 6, pos.Z), Vector3.new(0, -14, 0), groundRay)
	if hit and (hit.Instance:IsA("Terrain") or (hit.Instance :: BasePart).Transparency < 0.9) then return hit.Position.Y end
	return y
end
-- where your ledge ends going `dir` from `from` (feet at `feetY`): the edge over the gap (nil = none within 30 studs)
local function ledgeEdge(from: Vector3, dir: Vector3, feetY: number): Vector3?
	groundIgnore()
	for d = 2, 30, 2 do
		local p = from + dir * d
		if not workspace:Raycast(Vector3.new(p.X, feetY + 3, p.Z), Vector3.new(0, -8, 0), groundRay) then
			return Vector3.new(p.X, feetY, p.Z) - dir
		end
	end
	return nil
end
-- the first visible ground under `at` (the floor of the gap, if it has one within 120 studs)
local function floorUnder(at: Vector3): number?
	local hit = workspace:Raycast(at, Vector3.new(0, -120, 0), groundRay)
	return hit and hit.Position.Y
end

-- one wave of rocks, non-blocking. o = {
--   big, mid, small = how many of each size, dur = s until the first rock reaches `aim`, stagger = s between rocks,
--   atYou = { big, mid, small } share of each size that comes at `aim` (the rest falls straight down the gap),
--   edge = your ledge's edge (rocks that hit your ledge go on over it), down = deep in the gap, floor = y of the gap's
--   floor (rocks stop there), ground = y (a hill miss: rocks land on the ground in front of the cliff and crumble away,
--   never closer than 4 studs to `aim`), hit = fn() when the first boulder reaches `aim`, kick = fn(studs) camera kick }
local function rockSlide(lip: Vector3, outward: Vector3, aim: Vector3, o)
	groundIgnore()
	local side = outward:Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local dur = o.dur or 0.6
	local down = o.down or (aim - UP * 30 + outward * 6)
	local share = o.atYou or { big = 1, mid = 0.5, small = 0.3 }
	puff(lip, 4 + (o.big or 0), outward + UP * 0.6, 8)
	local function one(kind: string, i: number)
		local size = if kind == "big" then 5 + math.random() * 3 elseif kind == "mid" then 2 + math.random() * 1.5
			else 0.5 + math.random() * 0.7
		local r = newRock(size, kind == "small")
		local from = lip + side * (math.random() * 10 - 5) + UP * (size * 0.4 + math.random()) - outward * (size * 0.3)
		local spin = randomSpin(if kind == "big" then 5 elseif kind == "mid" then 10 else 18)
		local function turn(t) return CFrame.Angles(spin.X * t, spin.Y * t, spin.Z * t) end
		local first = kind == "big" and i == 1
		local fallT = if first then dur else dur * (0.85 + math.random() * 0.4)
		if o.ground then
			-- a hill miss: tips over the lip, drops down the face, a hop on the ground, then it crumbles away
			local reach = math.max(0.5, flatDist(lip, aim) - 5.5)
			local land = Vector3.new(lip.X, o.ground, lip.Z) + outward * (1.5 + math.random() * reach) + side * (math.random() * 12 - 6)
			land = Vector3.new(land.X, groundAt(land, o.ground) + size * 0.4, land.Z)
			local ctrl = from + outward * (1.5 + math.random() * 2)
			local hop = land + outward * (size * 0.4 + math.random() * 1.5)
			r.life = fallT + 0.9
			local f1 = fallT / r.life
			r.at = function(a, t)
				if a < f1 then
					local u = a / f1
					return CFrame.new(bezier(from, ctrl, land, u * u)) * turn(t)
				end
				local u = (a - f1) / (1 - f1)
				local hu = math.min(1, u * 2.5)
				local p = land:Lerp(hop, outQuad(hu)) + UP * (math.sin(hu * math.pi) * size * 0.25)
				return CFrame.new(p) * turn(fallT + (t - fallT) * 0.3), if u > 0.45 then math.max(0.05, 1 - (u - 0.45) / 0.55) else nil
			end
			if kind ~= "small" then
				r.hits = { { a = f1, fn = function()
					puff(land - UP * size * 0.4, size, UP, if kind == "big" then 14 else 5)
					if kind == "big" then
						spray(land, outward, 6)
						if o.kick then o.kick(0.35) end
					end
				end } }
			end
		elseif math.random() < (share[kind] or 0) then
			-- at you: across onto your ledge (a boulder bounces there: dust, pebbles, kick), then on over the edge with you
			local spread = if first then 0 elseif kind == "big" then 4 else 6
			local hitAt = aim + side * ((math.random() * 2 - 1) * spread) + outward * (math.random() * 3 - 1) + UP * (size * 0.2)
			local bottom = down + side * (math.random() * 14 - 7) - UP * (math.random() * 12)
			if o.floor then bottom = Vector3.new(bottom.X, math.max(bottom.Y, o.floor + size * 0.4), bottom.Z) end
			local ctrl1 = from + outward * (2 + math.random() * 3) + UP * (1 + math.random() * 2)
			local ctrl2 = if o.edge then hitAt:Lerp(o.edge, 0.6) + UP * (4 + size * 0.3) else hitAt + UP * 2 - outward * 2
			local downT = 1.1 + math.random() * 0.5
			r.life = fallT + downT
			local f1 = fallT / r.life
			r.at = function(a, t)
				if a < f1 then
					local u = a / f1
					return CFrame.new(bezier(from, ctrl1, hitAt, u * u * 0.6 + u * 0.4)) * turn(t)
				end
				local u = (a - f1) / (1 - f1)
				return CFrame.new(bezier(hitAt, ctrl2, bottom, u * u * 0.5 + u * 0.5)) * turn(t), if u > 0.85 then math.max(0.05, (1 - u) / 0.15) else nil
			end
			if kind ~= "small" then
				r.hits = { { a = f1, fn = function()
					puff(hitAt - UP * size * 0.3, size * (if kind == "big" then 1.2 else 0.7), UP + outward * 0.3, if kind == "big" then 16 else 6)
					if kind == "big" then
						spray(hitAt, -outward, 7)
						if first and o.hit then o.hit() end
						if o.kick then o.kick(if first then RK.KICK else 0.45) end
					end
				end } }
			end
		else
			-- straight down the face of the cliff into the gap
			local bottom = down + side * (math.random() * 16 - 8) - outward * (math.random() * 4) - UP * (math.random() * 14)
			if o.floor then bottom = Vector3.new(bottom.X, math.max(bottom.Y, o.floor + size * 0.4), bottom.Z) end
			local ctrl = from + outward * (2 + math.random() * 4) + UP * (0.5 + math.random() * 1.5)
			r.life = fallT + 0.9 + math.random() * 0.5
			r.at = function(a, t)
				return CFrame.new(bezier(from, ctrl, bottom, a * a)) * turn(t), if a > 0.85 then math.max(0.05, (1 - a) / 0.15) else nil
			end
		end
		launch(r)
	end
	-- boulders first in line (the first one is the one that hits you), then the rest at random through the wave
	for i = 1, o.big or 0 do
		if i == 1 then one("big", 1) else task.delay((i - 1) * 0.12 + math.random() * 0.1, one, "big", i) end
	end
	local rest = (o.mid or 0) + (o.small or 0)
	local span = math.max(o.stagger or 0.05, 0.01) * rest
	for i = 1, o.mid or 0 do task.delay(math.random() * span, one, "mid", i) end
	for i = 1, o.small or 0 do task.delay(math.random() * span, one, "small", i) end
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
	-- camera kick when a boulder lands (2026-12-16c)
	local kickAmt, kickAt = 0, 0
	cam.shake = function() return kickAmt * math.exp(-(os.clock() - kickAt) * 6) end
	local function kick(n: number)
		local now = os.clock()
		kickAmt, kickAt = math.max(kickAmt * math.exp(-(now - kickAt) * 6), n), now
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
	-- slap! on the rock, it droops and slides off, and the slap shakes rocks loose down the cliff (2026-12-16c)
	Sfx.Play("Fail")
	FxLayers.Burst(slap, { color = ROCK, size = 1.6, dir = outward + UP * 0.3, normal = outward, count = 0.7, light = false })
	popResult("MISSED!", Color3.fromRGB(255, 120, 120))
	local lip = Vector3.new(anchor.X, topOf(g.landing).Y + 0.5, anchor.Z) - outward * 1.5
	local M = RK.Miss
	rockSlide(lip, outward, start, { big = M.Big, mid = M.Mid, small = M.Small, dur = 0.75, stagger = 0.04,
		ground = start.Y - standOffset(root, hum), kick = kick })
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
	-- arms up while the rocks come down in front of you
	body:Set(POSE.Shield)
	play(0.45, function(a) put(-0.12 * math.sin(a * math.pi)) end)
	hum.PlatformStand = false
	body:Release(0.3)
	camEnd(face)
end

-- the whole slide for the local player: res = the server's answer (feet = where you end up, look, slideTime)
-- Rumble: the cliff top shakes, dust + pebbles off the lip. Shield: boulders, rocks and debris pour at you, arms up.
-- Fall: the first boulder hits you (dust, pebbles, camera kick): you're swept off your ledge's edge and tumble down the
-- gap with the debris for Fall s (a second boulder clips you on the way; the gap's floor, if it has one, stops you),
-- fading out. Land: cut under the fade to your feet on the start island, thump, dust, stagger.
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
	local sideV = face:Cross(UP).Unit
	local lookPitch = math.clamp(math.atan2(anchor.Y - start.Y, flatDist(anchor, start)), 0.2, 0.9)
	local lip = Vector3.new(anchor.X, topOf(g.landing).Y + 0.5, anchor.Z) - outward * 2.5
	local so = standOffset(root, hum)
	local feetY = start.Y - so
	-- where you fall: off your ledge's edge into the gap (half way to the next islet's face), down to its floor if any
	local edge = ledgeEdge(start, face, feetY)
	local xEnd = -12 -- (no gap in front: knocked back, as before)
	local floorY = nil
	if edge then
		local dE = flatDist(start, edge)
		xEnd = math.clamp((dE + flatDist(start, anchor) - 2) / 2, dE + 2, dE + 5)
		floorY = floorUnder(Vector3.new(start.X, feetY - 2, start.Z) + face * xEnd)
	end
	local down = Vector3.new(start.X, feetY, start.Z) + face * xEnd - UP * 45
	if floorY then down = Vector3.new(down.X, math.max(down.Y, floorY + 1), down.Z) end
	local VY, GRAV, TERM = 15, 42, -28
	local tTerm = (VY - TERM) / GRAV
	local function fallAt(t: number): Vector3 -- where the frog is t s into the fall
		local tt = math.min(t, tTerm)
		local y = VY * tt - 0.5 * GRAV * tt * tt + TERM * math.max(0, t - tTerm)
		local p = start + face * (xEnd * outQuad(math.min(1, t / 0.9))) + UP * y + sideV * (math.sin(t * 2.2) * 1.2)
		if floorY then p = Vector3.new(p.X, math.max(p.Y, floorY + so), p.Z) end
		return p
	end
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
	local shake = 0 -- the rumble (studs), plus kicks (a boulder hits)
	local kickAmt, kickAt = 0, 0
	local function kick(n: number)
		local now = os.clock()
		kickAmt, kickAt = math.max(kickAmt * math.exp(-(now - kickAt) * 6), n), now
	end
	local follow = Climb.Camera.FOLLOW
	-- camera: the same wide shot (the rocks come down the islet's face in view); while you're knocked off, its aim
	-- follows you down (2026-12-16); the shake goes on top (2026-12-16c)
	cam.rate, cam.direct = 9, false
	cam.goal = function() return shotCF(c, follow) end
	cam.shake = function() return math.max(shake, kickAmt * math.exp(-(os.clock() - kickAt) * 6)) end
	local W = RK
	local function wave(n, aim, extra)
		local o = { big = n.Big, mid = n.Mid, small = n.Small, edge = edge, down = down, floor = floorY, kick = kick }
		for k, v in extra do o[k] = v end
		rockSlide(lip, outward, aim, o)
	end

	-- 1) the tongue slaps the cliff, the cliff top rumbles, dust and the first pebbles come off the lip
	Sfx.Play("Thwip", 0.8)
	Sfx.Play("Fail")
	popResult("ROCK SLIDE!", Color3.fromRGB(255, 160, 90))
	local slap = anchor - UP * 3 + outward * 0.4
	local trickled = false
	play(S.Rumble, function(a)
		shake = 0.08 + 0.12 * a
		put(start, lookPitch, 0)
		local m = mouthOf(char) or start
		local r = if a < 0.5 then outQuad(a * 2) else 1 - (a - 0.5) * 2
		if r > 0.02 then tongue:Draw(m, m:Lerp(slap, r), TONGUE_W, 0.15, os.clock()) else tongue:Hide() end
		if a >= 0.3 and not trickled then
			trickled = true
			wave(W.Trickle, start, { dur = 0.7, stagger = 0.04, atYou = { big = 0, mid = 0, small = 0 } })
		end
	end)
	tongue:Destroy()
	-- 2) boulders, rocks and debris pour down at you: arms up over the head (the first boulder lands as 3 starts)
	body:Set(POSE.Shield)
	Sfx.Play("Pop", 0.5, 0.8)
	wave(W.Wave, start + UP * 0.5, { dur = S.Shield, stagger = 0.035 })
	play(S.Shield, function(a)
		shake = 0.2 + 0.12 * a
		put(start - UP * 0.3 * a, lookPitch * (1 - a) - 0.2 * a, math.sin(a * 30) * 0.04)
	end)
	-- 3) hit! swept off the edge, tumbling and flailing down the gap with the debris
	Sfx.Play("Swoosh", 0.7)
	Sfx.Play("Pop", 0.4, 1)
	body:Set(POSE.Hit)
	local BONK = math.min(0.95, S.Fall * 0.45) -- the chase boulder clips you this long into the fall
	local bonked, floored = false, false
	wave(W.Chase, fallAt(BONK), { dur = BONK, stagger = 0.05, edge = false,
		atYou = { big = 1, mid = 0.25, small = 0.15 }, hit = function() bonked = true end })
	local spinAxis = Vector3.xAxis
	local spin, spinRate = 0, 6
	local tPrev = os.clock()
	local t0 = tPrev
	play(S.Fall, function(a)
		local now = os.clock()
		local dt = math.min(now - tPrev, 1 / 20)
		tPrev = now
		local t = now - t0
		local pos = fallAt(t)
		if bonked then
			bonked = false
			spinRate = 11
			Sfx.Play("Pop", 0.35, 0.9)
		end
		spinRate += (5 - spinRate) * math.min(1, dt * 1.5)
		if floorY and not floored and pos.Y <= floorY + so + 0.05 then
			floored = true -- the gap has a floor: thump, it's where you stop
			puff(Vector3.new(pos.X, floorY, pos.Z), 5, UP, 10)
			kick(0.5)
			Sfx.Play("Boing", 0.5, 0.6)
		end
		if not floored then spin += dt * spinRate end
		shake = 0.25 * math.max(0, 1 - a * 2)
		follow = Climb.Camera.FOLLOW + (Climb.Camera.SLIDE_FOLLOW - Climb.Camera.FOLLOW) * math.min(1, a / 0.4)
		body:Set(ReactiveBody.Mix(POSE.Hit, ReactiveBody.Flail(t, 1), math.min(1, a * 3)))
		root.CFrame = CFrame.lookAt(pos, pos + face) * CFrame.fromAxisAngle(spinAxis, -spin)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if a > 0.75 then fade((a - 0.75) / 0.25) end
	end)
	-- 4) back on the start island: thump, dust, stagger
	local feet = res and typeof(res.feet) == "Vector3" and res.feet or start
	local look = res and typeof(res.look) == "Vector3" and flat(res.look) or face
	local land = feet + UP * (so + 0.1)
	root.CFrame = CFrame.lookAt(land, land + look)
	root.AssemblyLinearVelocity = Vector3.zero
	-- under the fade, cut to your own camera from before the grapple, round the frog on the start island
	local sv = cam.saved
	local camLook = if sv and sv.look then sv.look else (look * math.cos(0.35) - UP * math.sin(0.35)).Unit
	local focus = land + UP * 1.5
	cam.cf = CFrame.lookAt(ClearView.SafeCamera(focus, focus - camLook * (if sv and sv.zoom then sv.zoom else cam.dist)), focus)
	camera.CFrame = cam.cf
	local landCF = cam.cf
	cam.direct = true
	cam.goal = function() return landCF end -- (held still; the landing thump shakes it)
	face = look
	fade(0, 0.3)
	shake = 0
	kick(0.5)
	body:Set(POSE.Stagger)
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Landed)
	Sfx.Play("Boing", 0.7, 0.7)
	puff(feet, 4, UP, 8)
	spray(feet + UP * 0.5, look, 5)
	play(S.Land, function(a)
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

-- 2026-12-22 the Grappling Hook: GRAPPLE with the hook out = no ring, straight to the top (the server decides)
local function hookOut(): boolean
	return player:GetAttribute("HookOut") == true and player:GetAttribute("HookOwned") == true
end
local function startHook(hill, g)
	local char, root = charParts()
	if not char then return end
	local okData, data = pcall(ClientData.Get)
	if okData and type(data) == "table" and not Econ.ZoneOpen(data, hill.zone) then
		cooldownUntil = os.clock() + 1.5
		popResult("Unlock this island first!", WHITE)
		Sfx.Play("Fail")
		task.spawn(pcall, GrappleRF.InvokeServer, GrappleRF, "hook", g.k) -- (the server's "needs X tongue" notice)
		return
	end
	local top = hill.grapples[hill.top]
	local c = { hill = hill, g = top, k = g.k, hook = true, begin = workspace:GetServerTimeNow() }
	c.side = pickSide(root.Position, top.anchor.Position)
	cur, state = c, "climb"
	button.Visible, hookButton.Visible = false, false
	cam.saved = { cf = camera.CFrame, type = camera.CameraType, subject = camera.CameraSubject, fov = camera.FieldOfView,
		look = camera.CFrame.LookVector, zoom = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 0.5, 400) }
	lock(true)
	local face = flat(top.anchor.Position - root.Position)
	root.CFrame = CFrame.lookAt(root.Position, root.Position + face)
	camStart()
	c.shot = makeShot(c, root.Position)
	camTween(Climb.Camera.IN, function() return shotCF(c, 0) end, function()
		local _, r = charParts()
		return r and r.Position + UP * 2
	end)
	ClearView.Start("Grapple", function()
		local _, r = charParts()
		return if r then { r.Position + UP * 1.5 } else {}
	end, function() return { tongueFolder } end)
	task.spawn(function()
		local ok, res = pcall(GrappleRF.InvokeServer, GrappleRF, "hook", g.k)
		if cur ~= c then return end
		if ok and type(res) == "table" and res.ok then
			SceneDeclutter.Start("Grapple", { hud = true, keepDecor = hill.kind ~= "Route" })
			popResult("HOOKED!", GOLD)
			Sfx.Play("Perfect", 1.1, 0.7)
			cooldownUntil = os.clock() + Climb.Hook.COOLDOWN
			local okAll = pcall(climb, c)
			localHookHidden = false
			if cur == c or not okAll then finish() end
		else
			local reason = ok and type(res) == "table" and res.reason
			if reason == "cooldown" then cooldownUntil = os.clock() + (res.wait or 1) end
			popResult(if reason == "locked" then "Unlock this island first!" elseif reason == "far" then "Get closer to the cliff!"
				else "Not now!", WHITE)
			finish(true)
		end
	end)
end

-- the HOOK button: owners take it out / put it away; everyone else gets the pass prompt (ShopService via Remotes.Buy)
local hookBusy = false
local function toggleHook()
	if hookBusy or state ~= "idle" then return end
	hookBusy = true
	task.spawn(function()
		if player:GetAttribute("HookOwned") then
			local want = if player:GetAttribute("HookOut") then 0 else 1
			pcall(GrappleRF.InvokeServer, GrappleRF, "hookout", want)
			Sfx.Play(if want == 1 then "Grab" else "Pop", 1.1, 0.6)
		else
			local buy = remotes:FindFirstChild("Buy")
			local ok, okServer, msg = pcall(function() return buy:InvokeServer(Climb.Hook.PASS) end)
			if ok and okServer == false and type(msg) == "string" and msg ~= "" then popResult(msg, WHITE) end
		end
		task.wait(0.3)
		hookBusy = false
	end)
end
hookButton.Activated:Connect(toggleHook)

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
		ringLabel.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then "TAP WHEN IT'S GREEN!" else "CLICK WHEN IT'S GREEN!"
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
	if state ~= "idle" then button.Visible, hookButton.Visible = false, false return end
	local _, g = candidate()
	button.Visible = g ~= nil
	hookButton.Visible = g ~= nil
	if g then
		local wait = cooldownUntil - os.clock()
		local hooked = hookOut()
		buttonText(if wait > 0 then ("WAIT %.1f"):format(wait) elseif hooked then "HOOK UP!" else "GRAPPLE!")
		local input = UserInputService.PreferredInput
		local pad = input == Enum.PreferredInput.Gamepad
		local keys = input ~= Enum.PreferredInput.Touch
		keyHint.Visible = keys and wait <= 0
		keyCap.Text = if pad then "Y" else "F"
		hookText(if not player:GetAttribute("HookOwned") then "GET HOOK" elseif hooked then "HOOK: ON" else "HOOK: OFF")
		setHookLook(if not player:GetAttribute("HookOwned") then "get" elseif hooked then "on" else "off")
		hk.Visible = keys
		hookCap.Text = if pad then "X" else "H"
	end
end)

button.Activated:Connect(function()
	if state == "idle" and hookOut() and os.clock() >= cooldownUntil then
		local hill, g = candidate()
		if g then startHook(hill, g) return end
	end
	startRing()
end)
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
	if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonY then
		if hookOut() and os.clock() >= cooldownUntil then
			local hill, g = candidate()
			if g then startHook(hill, g) return end
		end
		startRing()
	elseif (input.KeyCode == Enum.KeyCode.H or input.KeyCode == Enum.KeyCode.ButtonX) and hookButton.Visible then
		toggleHook()
	end
end)
-- 2026-12-16: Studio-only test hook (automated Play checks): GrappleUI.DevGrapple:Fire("start") / Fire("release")
if RunService:IsStudio() then
	local dev = Instance.new("BindableEvent")
	dev.Name = "DevGrapple"
	dev.Event:Connect(function(what)
		if what == "start" then startRing() elseif what == "release" then release()
		elseif what == "hook" then toggleHook() -- 2026-12-22: the HOOK button
		elseif what == "hookstart" then -- the GRAPPLE button with the hook out
			local hill, g = candidate()
			if g and hookOut() then startHook(hill, g) end
		end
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
GrappleFx.OnClientEvent:Connect(function(who: Player, anchor: Vector3, hit: boolean, slap: Vector3, slid: boolean?, hooked: boolean?)
	if who == player or not who.Character then return end
	if hooked then
		-- 2026-12-22: their Grappling Hook: the hook flies up on the rope and they are pulled up (their client moves them)
		task.spawn(function()
			local char = who.Character
			local tongue = newTongue(who)
			local m0 = mouthOf(char)
			local hm = hookCopy()
			if hm then hm.Parent = tongueFolder end
			task.wait(A.LookUp)
			play(Climb.Hook.THROW, function(a)
				local m = mouthOf(char)
				if not m then return end
				local tip = m:Lerp(anchor, outQuad(a))
				tongue:Draw(m, tip, TONGUE_W, 0.15, os.clock())
				if hm then hm:PivotTo(hookCF(tip, tip - m)) end
			end)
			local fly = Climb.HookFlyTime(if m0 then (anchor - m0).Magnitude else 40)
			play(A.Latch + fly + A.Grab, function()
				local m = mouthOf(char)
				if m then tongue:DrawWrap(m, CFrame.new(anchor), 0.5, 0.5, TONGUE_W, 0.05, os.clock(), 1) end
			end)
			tongue:Destroy()
			if hm then hm:Destroy() end
		end)
		return
	end
	local char = who.Character
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and not hit and (root.Position - camera.CFrame.Position).Magnitude < 400 then
		-- their rock slide / their missed hill ledge (cheap: fewer rocks, no camera shake; their own client moves them)
		local outward = flat(root.Position - anchor)
		if slid then
			local O = RK.Others
			local edge = ledgeEdge(root.Position, -outward, root.Position.Y - 3)
			local down = (if edge then edge - outward * 4 else root.Position) - UP * 45
			task.delay(Climb.Slide.Rumble, rockSlide, anchor - outward * 2 + UP * 0.5, outward, root.Position,
				{ big = O.Big, mid = O.Mid, small = O.Small, dur = Climb.Slide.Shield, stagger = 0.05, edge = edge, down = down })
		else
			task.delay(A.LookUp + A.Shoot, rockSlide, anchor + UP * 1 - outward * 1.5, outward, root.Position,
				{ big = 0, mid = 2, small = 6, dur = 0.75, stagger = 0.04, ground = root.Position.Y - 3 })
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

---------------------------------------------------------------- 2026-12-22 the Grappling Hook in the hand
-- every frog whose player has HookOut (set by GrappleService for owners) holds the hook in its right hand (a local copy
-- welded on, no physics); your own one hides while it is thrown
local held = {} -- [player] = Model
local function handOf(char: Model): BasePart?
	for _, n in { "RightHand", "Right Arm", "RightLowerArm", "HumanoidRootPart" } do
		local p = char:FindFirstChild(n)
		if p and p:IsA("BasePart") then return p end
	end
	return nil
end
local function dropHeld(p: Player)
	if held[p] then held[p]:Destroy() held[p] = nil end
end
local function updateHeld()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local want = p:GetAttribute("HookOut") == true and char ~= nil and not (p == player and localHookHidden)
		local hand = want and handOf(char) or nil
		local h = held[p]
		if not hand then
			if h then dropHeld(p) end
		elseif not h or not h.Parent or h:GetAttribute("Hand") ~= hand:GetFullName() then
			dropHeld(p)
			local m = hookCopy()
			if m then
				m:SetAttribute("Hand", hand:GetFullName())
				local main = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
				-- held like a torch: handle in the fist, claws up and a little forward
				local isRoot = hand.Name == "HumanoidRootPart"
				local at = if isRoot then hand.CFrame * CFrame.new(1.4, 0, -0.6) else hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.35, -0.2)
				m:PivotTo(at * CFrame.Angles(math.rad(-20), 0, 0) * CFrame.new(0, Climb.Hook.HAND_SIZE * 0.3, 0))
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") then
						d.Anchored = false
						local w = Instance.new("WeldConstraint")
						w.Part0, w.Part1 = hand, d
						w.Parent = d
					end
				end
				m.Name = "HeldHook"
				m.Parent = char
				held[p] = m
				if main then main:SetAttribute("HookMain", true) end
			end
		end
	end
	for p in held do
		if not p.Parent then dropHeld(p) end
	end
end
local heldAcc = 0
RunService.Heartbeat:Connect(function(dt)
	heldAcc += dt
	if heldAcc < 0.2 then return end
	heldAcc = 0
	pcall(updateHeld)
end)
Players.PlayerRemoving:Connect(dropHeld)
