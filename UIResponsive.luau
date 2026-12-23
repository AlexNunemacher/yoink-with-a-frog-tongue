--!nonstrict
--[[
	UIResponsive (ReplicatedStorage.UIResponsive, ModuleScript, client only)
	2026-12-16 (owner: "audit the game for its buttons and menu placement and notification placement when a stretched
	res player and a mobile player play the game"). One place for the screen maths every UI script needs, so a 4:3 / 5:4
	stretched-res PC, an ultrawide, a phone and a tablet all follow the same rules. See
	References/2026-12-16 Stretched Res and Mobile UI.

	Coordinates: every Rect / Vector2 here is in AbsolutePosition space (origin = top-left of the core-UI safe area,
	i.e. just under the Roblox top bar), so you can compare them straight with GuiObject.AbsolutePosition.

	  Scale(opts?) -> number          min(vx/ref.X, vy/ref.Y) clamped. Default = the Stud UI kit (1050x620, 0.52..1.18).
	                                  Taking the SMALLER ratio is what keeps 4:3, 5:4 and 21:9 screens safe.
	  Bind(uiScale, opts?) -> update  keeps a UIScale at (opts.Size or 1) * Scale(opts) (re-runs on viewport changes).
	                                  opts.Fit = Vector2 unit size of the root: the scale is also capped so the root
	                                  fits the safe screen (opts.Margin px each side, opts.Insets = which safe area).
	  FitScale(unitSize, opts?)       the biggest scale at which a box of unitSize fits the safe area.
	  SafeArea(insets?) -> Rect       usable rect for a ScreenInsets mode (default CoreUISafeInsets = below the top bar,
	                                  clear of the notch). DeviceSafeInsets = full height, clear of the notch only.
	  IsTouch() / IsPhone()           touch device (not a touch laptop) / touch and the short side <= 500 px (Roblox's own switch for
	                                  the small Jump button).
	  Reserved() -> { {Name, Rect} }  areas a tappable thing must not cover: the top bar buttons (left and right of the
	                                  free top bar strip) and, on touch, the Jump button and the thumbstick corner.
	  Hits(obj) -> { names }          which Reserved() areas a GuiObject overlaps.
	  ClampInside(obj, margin?)       moves an offset-positioned GuiObject back inside the safe area (by its Position).
	  KeepClear(obj, opts?)           moves a GuiObject up out of the Jump / thumbstick areas (touch only).
	  MinTap(button, onTap, px?)      touch only: an invisible "TapZone" child, at least px (44) screen px, centred on a
	                                  small button, that calls onTap (a GuiButton's own hit area cannot be enlarged, so
	                                  the caller passes the same function the button runs). Returns it, or nil.
	  Tap(button, fn)                 button.Activated -> fn, plus MinTap(button, fn) (2026-12-17 launch audit).
	                                  Studio only: ReplicatedStorage attribute DevForceTouch = true makes IsTouch() true,
	                                  to read back tap zones on a PC (not needed in the Device Simulator since 2026-12-22).
	  MakeSafe(screenGui)             interactive HUD gui -> ScreenInsets = CoreUISafeInsets (clear of top bar + notch).
	  Changed(fn) -> connection       fn() on viewport size or top bar inset changes.
	  BannerArea(bubble?) -> Rect?    phones: where a banner / toast may sit without covering the HUD (nil on other screens).
	                                  true = asked by Grandpa's bubble itself, so it does not avoid itself.
	  CoverScreen(frame)              a frame directly in a ScreenGui covers the whole glass, also beside a notch.
]]
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local M = {}

M.REFERENCE = Vector2.new(1050, 620) -- Stud UI kit reference screen
M.MIN_SCALE, M.MAX_SCALE = 0.52, 1.18
M.MIN_TAP = 44 -- Apple HIG 44 pt / WCAG 2.5.5 44 px

local function camera()
	return workspace.CurrentCamera
end

function M.Viewport(): Vector2
	local c = camera()
	return if c then c.ViewportSize else Vector2.new(1280, 720)
end

function M.Scale(opts): number
	opts = opts or {}
	local v = M.Viewport()
	if v.X <= 0 or v.Y <= 0 then return 1 end
	local ref = opts.Reference or M.REFERENCE
	return math.clamp(math.min(v.X / ref.X, v.Y / ref.Y), opts.Min or M.MIN_SCALE, opts.Max or M.MAX_SCALE)
end

function M.SafeArea(insets: Enum.ScreenInsets?): Rect
	local ok, r = pcall(GuiService.GetInsetArea, GuiService, insets or Enum.ScreenInsets.CoreUISafeInsets)
	if ok and r then return r end
	local v = M.Viewport()
	local tl = GuiService:GetGuiInset()
	return Rect.new(0, 0, v.X, v.Y - tl.Y)
end

function M.FitScale(unitSize: Vector2, opts): number
	opts = opts or {}
	local r = M.SafeArea(opts.Insets)
	local m = opts.Margin or 8
	local w, h = r.Width - 2 * m, r.Height - 2 * m
	if unitSize.X <= 0 or unitSize.Y <= 0 then return math.huge end
	return math.max(0.05, math.min(w / unitSize.X, h / unitSize.Y))
end

-- 2026-12-22 (owner: "the left side has overlapping things"): KeyboardEnabled is also true in the Device Simulator and on a
-- phone with a keyboard, so those got the PC layout on a phone screen. What the player started with (PreferredInput) and a
-- phone-sized screen decide there. Read once: pressing WASD in the simulator must not switch the layout halfway.
do -- 2026-12-23: the camera reads 1 x 1 while the game loads, so a tablet was taken for a phone; wait for the real size
	local t0 = os.clock()
	while M.Viewport().Y <= 200 and os.clock() - t0 < 5 do task.wait() end
end
local startedOnTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
function M.IsTouch(): boolean
	if RunService:IsStudio() and game:GetService("ReplicatedStorage"):GetAttribute("DevForceTouch") == true then return true end
	if not UserInputService.TouchEnabled then return false end
	if startedOnTouch or not UserInputService.KeyboardEnabled then return true end
	local v = M.Viewport()
	local short = math.min(v.X, v.Y)
	return short > 200 and short <= 500 -- (over 200: the camera reads 1 x 1 while the game loads)
end

function M.IsPhone(): boolean
	local v = M.Viewport()
	return M.IsTouch() and math.min(v.X, v.Y) <= 500
end

-- 2026-12-23 (owner: "the ui is cluttered still, shrink the buttons besides yoink and grapple"): phones: every HUD button is this much smaller
M.PHONE_HUD = 0.78
function M.HudShrink(): number
	return if M.IsPhone() then M.PHONE_HUD else 1
end

function M.Changed(fn: () -> ())
	local c = camera()
	local a = c:GetPropertyChangedSignal("ViewportSize"):Connect(fn)
	local b = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fn)
	return {
		Disconnect = function()
			a:Disconnect()
			b:Disconnect()
		end,
	}
end

function M.Bind(uiScale: UIScale, opts)
	opts = opts or {}
	local function update()
		local s = (opts.Size or 1) * M.Scale(opts)
		if opts.Fit then s = math.min(s, M.FitScale(opts.Fit, opts)) end
		if opts.Anim then s *= opts.Anim.Value end
		uiScale.Scale = s
	end
	M.Changed(update)
	if opts.Anim then opts.Anim.Changed:Connect(update) end
	update()
	return update
end

-- Reserved areas (AbsolutePosition space)
function M.Reserved()
	local list = {}
	local full = M.SafeArea(Enum.ScreenInsets.None)
	local top = M.SafeArea(Enum.ScreenInsets.TopbarSafeInsets)
	if top.Height > 0 then
		if top.Min.X > full.Min.X then
			table.insert(list, { Name = "TopbarLeft", Rect = Rect.new(full.Min.X, top.Min.Y, top.Min.X, top.Max.Y) })
		end
		if top.Max.X < full.Max.X - 1 then
			table.insert(list, { Name = "TopbarRight", Rect = Rect.new(top.Max.X, top.Min.Y, full.Max.X, top.Max.Y) })
		end
	end
	local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
	local touchGui = pg and pg:FindFirstChild("TouchGui")
	if touchGui and touchGui:IsA("ScreenGui") and touchGui.Enabled then
		local jump = touchGui:FindFirstChild("JumpButton", true)
		local jumpSide = 70
		if jump and jump:IsA("GuiObject") and jump.Visible then
			local p, s = jump.AbsolutePosition, jump.AbsoluteSize
			jumpSide = s.X
			table.insert(list, { Name = "Jump", Rect = Rect.new(p.X - 8, p.Y - 8, p.X + s.X + 8, p.Y + s.Y + 8) })
		end
		-- the thumbstick appears where the thumb lands in the bottom-left; keep its resting square free
		local safe = M.SafeArea(Enum.ScreenInsets.DeviceSafeInsets)
		local side = if jumpSide <= 72 then 150 else 230
		table.insert(list, { Name = "Thumbstick", Rect = Rect.new(safe.Min.X, safe.Max.Y - side, safe.Min.X + side, safe.Max.Y) })
	end
	return list
end

local function overlaps(a: Rect, b: Rect): boolean
	return a.Min.X < b.Max.X and b.Min.X < a.Max.X and a.Min.Y < b.Max.Y and b.Min.Y < a.Max.Y
end

local function rectOf(obj: GuiObject): Rect
	local p, s = obj.AbsolutePosition, obj.AbsoluteSize
	return Rect.new(p.X, p.Y, p.X + s.X, p.Y + s.Y)
end
M.RectOf = rectOf

function M.Hits(obj: GuiObject)
	local names = {}
	local r = rectOf(obj)
	for _, z in M.Reserved() do
		if overlaps(r, z.Rect) then table.insert(names, z.Name) end
	end
	return names
end

-- moves obj by its Position offset so its rect sits inside the safe area (margin px)
function M.ClampInside(obj: GuiObject, margin: number?, insets: Enum.ScreenInsets?)
	local m = margin or 6
	local safe = M.SafeArea(insets or Enum.ScreenInsets.CoreUISafeInsets)
	local r = rectOf(obj)
	local dx, dy = 0, 0
	if r.Width <= safe.Width - 2 * m then
		if r.Min.X < safe.Min.X + m then dx = safe.Min.X + m - r.Min.X
		elseif r.Max.X > safe.Max.X - m then dx = safe.Max.X - m - r.Max.X end
	end
	if r.Height <= safe.Height - 2 * m then
		if r.Min.Y < safe.Min.Y + m then dy = safe.Min.Y + m - r.Min.Y
		elseif r.Max.Y > safe.Max.Y - m then dy = safe.Max.Y - m - r.Max.Y end
	end
	if dx ~= 0 or dy ~= 0 then obj.Position += UDim2.fromOffset(math.round(dx), math.round(dy)) end
	return dx, dy
end

-- touch: lift obj above the Jump / thumbstick areas it overlaps (opts.Gap px, default 8)
function M.KeepClear(obj: GuiObject, opts)
	opts = opts or {}
	if not M.IsTouch() then return 0 end
	local gap = opts.Gap or 8
	local r = rectOf(obj)
	local lift = 0
	for _, z in M.Reserved() do
		if (z.Name == "Jump" or z.Name == "Thumbstick") and overlaps(r, z.Rect) then
			lift = math.max(lift, r.Max.Y - z.Rect.Min.Y + gap)
		end
	end
	if lift > 0 then obj.Position -= UDim2.fromOffset(0, math.round(lift)) end
	return lift
end

-- touch: an invisible hit box of at least px (screen pixels) centred on a small button, parented to the button (so it
-- follows it and never joins a UIListLayout) and calling onTap. Presses also squeeze the button's ButtonScale.
local function totalScale(obj: Instance): number
	local s = 1
	local x = obj
	while x and not x:IsA("LayerCollector") do
		for _, c in x:GetChildren() do
			if c:IsA("UIScale") then s *= c.Scale end
		end
		x = x.Parent
	end
	if x then
		for _, c in x:GetChildren() do
			if c:IsA("UIScale") then s *= c.Scale end
		end
	end
	return if s > 0 then s else 1
end

function M.MinTap(button: GuiButton, onTap: () -> (), px: number?)
	if not M.IsTouch() or not button then return nil end
	local want = px or M.MIN_TAP
	local hit = button:FindFirstChild("TapZone") or Instance.new("TextButton")
	hit.Name = "TapZone"
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.AutoButtonColor = false
	hit.Selectable = false
	hit.AnchorPoint = Vector2.new(0.5, 0.5)
	hit.Position = UDim2.fromScale(0.5, 0.5)
	hit.Parent = button
	local function follow()
		local s = totalScale(button)
		local abs = button.AbsoluteSize
		local need = want / s -- local units for `want` screen px
		hit.Size = UDim2.fromOffset(math.ceil(math.max(abs.X / s, need)), math.ceil(math.max(abs.Y / s, need))) -- offsets are whole px
		local z = button.ZIndex
		for _, d in button:GetDescendants() do
			if d:IsA("GuiObject") and d ~= hit then z = math.max(z, d.ZIndex) end
		end
		hit.ZIndex = z + 1
	end
	follow()
	button:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)
	local sc = button:FindFirstChild("ButtonScale")
	hit.MouseButton1Down:Connect(function()
		if sc and sc:IsA("UIScale") then sc.Scale = 0.92 end
	end)
	hit.MouseButton1Up:Connect(function()
		if sc and sc:IsA("UIScale") then sc.Scale = 1 end
	end)
	hit.Activated:Connect(function()
		if sc and sc:IsA("UIScale") then sc.Scale = 1 end
		onTap()
	end)
	return hit
end

-- 2026-12-17 (launch audit): the button's click and its touch tap zone run the same function
function M.Tap(button: GuiButton, fn: () -> ())
	button.Activated:Connect(function() fn() end)
	M.MinTap(button, fn)
end

-- phones (2026-12-22, owner: "check all ui on mobile"): the free strip for banners. Between the left menu and YOINK, under
-- everything in the top rows (counters, boosts, POND, weather, Grandpa's bubble) and above PLACE BEST. nil = not a phone.
function M.BannerArea(forBubble: boolean?): Rect?
	local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
	if not pg or not M.IsPhone() then return nil end
	local function find(guiName: string, ...): Rect?
		local o: any = pg:FindFirstChild(guiName)
		if not o then return nil end -- (not .Enabled: right after the gym or a catch the HUD is still hidden, but it comes back)
		for _, n in { ... } do
			o = o and o:FindFirstChild(n)
			if not o or not o.Visible then return nil end
		end
		return if o.AbsoluteSize.X > 0 then rectOf(o) else nil
	end
	local safe = M.SafeArea()
	local x0, x1, y0, y1 = safe.Min.X + 8, safe.Max.X - 8, safe.Min.Y + 6, safe.Min.Y + safe.Height * 0.62
	local menu, yoink = find("HudLeft", "Panneau"), find("HudMobile", "Boutons", "Yoink")
	if menu then x0 = math.max(x0, menu.Max.X + 8) end
	if yoink then x1 = math.min(x1, yoink.Min.X - 8) end
	for _, r in { find("HudStats", "Hud", "Coins") or false, find("BuffHud", "Liste") or false, find("Popups", "TeleportPond") or false,
		find("HudEvent", "Evenement") or false, not forBubble and find("TutorialBubble", "Holder", "Bubble") or false } do
		if r and r.Min.X < x1 and r.Max.X > x0 and r.Min.Y < y1 then y0 = math.max(y0, r.Max.Y + 6) end
	end
	-- Grandpa's portrait hangs lower than his bubble: stay right of it
	local face = not forBubble and find("TutorialBubble", "Holder", "Portrait")
	if face and y0 < face.Max.Y + 10 then x0 = math.max(x0, math.min(face.Max.X + 4, x1 - 180)) end
	return Rect.new(x0, y0, math.max(x1, x0 + 60), math.max(y1, y0 + 60))
end

-- 2026-12-22 (notched phones): a ScreenGui stops at its safe area, so black film bars, fades and corner glows ended short of
-- the glass beside the notch. frame must sit directly in the ScreenGui; on PC this is the same as a Size of (1, 0, 1, 0).
function M.CoverScreen(frame: GuiObject)
	local sg = frame.Parent :: ScreenGui
	sg.ClipToDeviceSafeArea = false
	local function fit()
		local full, own = M.SafeArea(Enum.ScreenInsets.None), M.SafeArea(sg.ScreenInsets)
		frame.AnchorPoint = Vector2.zero
		frame.Position = UDim2.fromOffset(full.Min.X - own.Min.X, full.Min.Y - own.Min.Y)
		frame.Size = UDim2.fromOffset(full.Width, full.Height)
	end
	fit()
	local con = M.Changed(fit)
	frame.Destroying:Once(function() con.Disconnect() end)
end

function M.MakeSafe(gui: ScreenGui)
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
end

return M
