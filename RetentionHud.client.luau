--[[
	RetentionHud (StarterPlayer.StarterPlayerScripts, LocalScript) - 2026-12-17, RETENTION fixer
	From the 2026-12-17 playtests ("What would make me come back tomorrow"). Its own ScreenGui (RetentionHud), hidden
	until the tutorial is finished (data.Tutorial >= 8) and while a cinematic holds the screen (Notify.Held()).
	A small column of stud chips (short words, StudUI + HudButtons feel), placed where no other HUD piece is:
	  - GOLDEN HOUR: countdown to the hourly x2 luck event (WeatherConfig.Golden, workspace GoldenNextAt /
	    GoldenUntil from WeatherService); "x2 LUCK 4:12" + gold corner glow while it runs; banners at 1 min and start.
	  - SET: day-1 Starter Set progress "MARSH SET 3/5" -> "CLAIM SET!" (Remotes.StarterSet, Retention.server), then
	    the next Frogedex island set "LILY MARSH 6/7" -> "CLAIM IN DEX!" (opens the Frogedex). A gold strip = progress.
	  - AWAY x2: after the Welcome Back popup, "x2 AWAY 0:32" -> "CLAIM +1.2K!" (Remotes.OfflineDouble; the server
	    checks the amount and the wait; player attributes OfflineX2 / OfflineX2At).
	  - FRIENDS: "INVITE: x1.5 BOOST" (SocialService:PromptGameInvite), "FRIENDS x1.5 ON" while FriendBoost is on.
	Come back tomorrow: after 15 min in a session a banner "Come back tomorrow: <tomorrow's Daily pad>!", and
	Roblox's Experience Notifications opt-in prompt (ExperienceNotificationService, 13+ only, Roblox decides when it
	can show) after that banner or right after a Daily claim. Never blocks play.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Hud = require(ReplicatedStorage:WaitForChild("HudButtons"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive"))
local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Notify = require(ReplicatedStorage:WaitForChild("Notify"))
local Sfx = require(ReplicatedStorage:WaitForChild("FrogSounds"))
local W = require(ReplicatedStorage:WaitForChild("WeatherConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Yoink = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")

local RGB = Color3.fromRGB
local CHIP = Vector2.new(236, 54)
local GAP = 8
local STARTER_SET = { "Duckling", "Snail", "Turtle", "Newt", "Crayfish" } -- = Retention.server
local REMIND_AFTER = 15 * 60 -- seconds in this session before "come back tomorrow"

local ICON = {
	Golden = W.Golden.Icon,
	Set = "rbxassetid://116366045684496", -- Blue Book 1st Outline (Frogedex)
	Away = "rbxassetid://81781760189273", -- the game's coin picture
	Friends = "rbxassetid://104726247016522", -- Friend 1st Outline
}

---------------------------------------------------------------- gui
-- below the Roblox top bar like the other HUD guis, so AbsolutePosition, UIResponsive.SafeArea / Reserved and our
-- Position all use the same coordinates (0 = just under the top bar)
local gui = UI.ScreenGui("RetentionHud", 5, { Parent = pg, Menu = false, ScreenInsets = Enum.ScreenInsets.None })
gui.IgnoreGuiInset = false
gui.ClipToDeviceSafeArea = false -- (the golden glow reaches the real screen corners, also behind a notch)
gui.Enabled = false

local pile = Instance.new("Frame")
pile.Name = "Pile"
pile.BackgroundTransparency = 1
pile.AnchorPoint = Vector2.zero
pile.Size = UDim2.fromOffset(CHIP.X, CHIP.Y)
pile.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = pile
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, GAP)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.HorizontalAlignment = Enum.HorizontalAlignment.Left
list.Parent = pile

-- 2026-12-22 (owner: "fix this cramped display"): a phone shows ONE chip at a time, bigger, not a stack of three small ones.
-- A chip with something to claim (or the running Golden Hour) stays; otherwise they take turns.
local phoneChip: string? = nil
local PHONE_TURN = 8 -- seconds
local chips = {}
local function chip(key: string, order: number, theme: string, onTap: () -> ())
	local b = UI.Button(pile, { Name = key, Theme = theme, Size = CHIP, AnchorPoint = Vector2.zero, Position = UDim2.new(),
		Text = "", TextSize = 24, Icon = ICON[key], IconSize = 0.82, LayoutOrder = order })
	-- the label (StudUI puts none when Text is empty): same extruded Gotham look as the HUD buttons
	local start = math.floor(CHIP.Y * 1.05)
	local cx, tw = (start + CHIP.X - 10) / 2, CHIP.X - 10 - start
	UI.ShadowText(b, "", { Font = "Gotham", Stroke = RGB(20, 20, 30), Thickness = 3, ZIndex = 9,
		Size = UDim2.fromOffset(tw, math.floor(CHIP.Y * 0.56)), Max = 24, Position = UDim2.new(0, cx, 0.5, -1) })
	-- thin progress strip on the bottom of the face (Set chip)
	local strip = Instance.new("Frame")
	strip.Name = "Progres"
	strip.BorderSizePixel = 0
	strip.BackgroundColor3 = RGB(255, 214, 60)
	strip.AnchorPoint = Vector2.new(0, 1)
	strip.Position = UDim2.new(0, 4, 1, -6)
	strip.Size = UDim2.new(0, 0, 0, 4)
	strip.ZIndex = 9
	strip.Visible = false
	strip.Parent = b
	b.Visible = false
	Hud.Bind(b, { onActivated = onTap })
	Responsive.MinTap(b, onTap)
	chips[key] = { btn = b, theme = theme, strip = strip }
	return chips[key]
end
local function setChip(key: string, visible: boolean, text: string?, theme: string?, progress: number?)
	local c = chips[key]
	if not c then return end
	c.want = visible
	c.btn.Visible = visible and (not Responsive.IsPhone() or key == phoneChip)
	if not visible then return end
	if text and c.text ~= text then
		c.text = text
		UI.SetButtonText(c.btn, text)
	end
	if theme and theme ~= c.theme then
		c.theme = theme
		pcall(UI.Recolor, c.btn, theme)
	end
	c.strip.Visible = progress ~= nil
	if progress then c.strip.Size = UDim2.new(0, math.floor((CHIP.X - 8) * math.clamp(progress, 0, 1)), 0, 4) end
end

local phoneAt = 0
local function pickPhoneChip()
	if not Responsive.IsPhone() then return end
	local waiting = {}
	local pick: string? = nil
	for _, key in { "Set", "Away", "Golden", "Friends" } do
		local c = chips[key]
		if c and c.want then
			table.insert(waiting, key)
			local urgent = (key ~= "Friends" and c.theme == "green") or (key == "Golden" and c.theme == "yellow")
			if urgent and not pick then pick = key end
		end
	end
	if not pick then
		local at = phoneChip and table.find(waiting, phoneChip)
		if at and os.clock() - phoneAt < PHONE_TURN then return end
		pick = waiting[(at or 0) % math.max(#waiting, 1) + 1]
	end
	if pick ~= phoneChip then
		phoneChip, phoneAt = pick, os.clock()
		for key, c in chips do c.btn.Visible = c.want == true and key == pick end
	elseif #waiting == 1 then
		phoneAt = os.clock()
	end
end

local function clock(s: number): string
	s = math.max(0, math.ceil(s))
	if s >= 3600 then return string.format("%d:%02d:%02d", s // 3600, s % 3600 // 60, s % 60) end
	return string.format("%d:%02d", s // 60, s % 60)
end
local function openMenu(name: string)
	local m = pg:FindFirstChild(name)
	local b = m and m:FindFirstChild("Basculer")
	if b and b:IsA("BindableEvent") then b:Fire(true) end
end

---------------------------------------------------------------- chips
local busy = false
local function invoke(name: string): (boolean, string?)
	if busy then return false end
	local r = remotes:FindFirstChild(name)
	if not r then return false end
	busy = true
	local ok, a, b = pcall(function() return r:InvokeServer() end)
	busy = false
	if not ok then return false, "Try again" end
	return a, b
end

chip("Golden", 1, "yellow", function()
	Notify.Push("GOLDEN HOUR: x2 LUCK, every hour at :50!", W.Golden.Color)
end)

local setState = nil -- "starter" | "starterReady" | "zone" | "zoneReady"
chip("Set", 2, "blue", function()
	if setState == "starterReady" then
		local ok, msg = invoke("StarterSet")
		if ok then Sfx.Play("Purchase") end
		if msg then Notify.Push(msg, if ok then RGB(120, 255, 120) else nil) end
	else
		openMenu("MenuFrogedex")
	end
end)

chip("Away", 3, "gray", function()
	local at = player:GetAttribute("OfflineX2At")
	if not at then return end
	if ClientData.ServerNow() < at then
		Notify.Push("Keep playing: x2 in " .. clock(at - ClientData.ServerNow()) .. "!")
		return
	end
	local ok, msg = invoke("OfflineDouble")
	if ok then Sfx.Play("Purchase") end
	if msg then Notify.Push(msg, if ok then RGB(120, 255, 120) else nil) end
end)

chip("Friends", 4, "blue", function()
	task.spawn(function()
		local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
		if ok and can then
			pcall(SocialService.PromptGameInvite, SocialService, player)
		else
			Notify.Push("Invites aren't available right now")
		end
	end)
end)

---------------------------------------------------------------- set progress
local zoneList = {} -- [zone] = { names }
for name, c in Yoink.Critters do
	if c.Zone then
		zoneList[c.Zone] = zoneList[c.Zone] or {}
		table.insert(zoneList[c.Zone], name)
	end
end
local function countIn(dex, names): number
	local n = 0
	for _, name in names do if dex[name] then n += 1 end end
	return n
end
local function updateSet(snap)
	local dex = snap.Frogedex or {}
	if player:GetAttribute("StarterSetClaimed") ~= true then
		local n = countIn(dex, STARTER_SET)
		if n >= #STARTER_SET then
			setState = "starterReady"
			setChip("Set", true, "CLAIM SET!", "green", 1)
		else
			setState = "starter"
			setChip("Set", true, "MARSH SET " .. n .. "/" .. #STARTER_SET, "blue", n / #STARTER_SET)
		end
		return
	end
	local claimed = snap.DexClaimed or {}
	for z = 1, #Econ.Zones do
		local names = zoneList[z]
		if names and #names > 0 and Econ.DexSetRewards[z] and not claimed[tostring(z)] then
			local n = countIn(dex, names)
			if z == 1 or n > 0 then
				if n >= #names then
					setState = "zoneReady"
					setChip("Set", true, "CLAIM IN DEX!", "green", 1)
				else
					setState = "zone"
					setChip("Set", true, string.upper(Econ.Zones[z].Name) .. " " .. n .. "/" .. #names, "blue", n / #names)
				end
				return
			end
		end
	end
	setState = nil
	setChip("Set", false)
end

---------------------------------------------------------------- golden hour
local glow = Instance.new("Frame")
glow.Name = "OrGlow"
glow.BackgroundTransparency = 1
glow.Size = UDim2.fromScale(1, 1)
glow.ZIndex = 0
glow.Visible = false
glow.Parent = gui
for i, c in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
	local g = Instance.new("Frame")
	g.Name = "Coin" .. i
	g.BorderSizePixel = 0
	g.BackgroundColor3 = W.Golden.Color
	g.BackgroundTransparency = 0.55
	g.AnchorPoint = c
	g.Position = UDim2.fromScale(c.X, c.Y)
	g.Size = UDim2.fromOffset(360, 360)
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.8), NumberSequenceKeypoint.new(0.65, 1), NumberSequenceKeypoint.new(1, 1) })
	grad.Rotation = if c.X == 0 and c.Y == 0 then 45 elseif c.X == 1 and c.Y == 0 then 135 elseif c.X == 0 then -45 else -135
	grad.Parent = g
	g.Parent = glow
end

-- 2026-12-22 (owner: "the framing for the golden hour is too low"): this gui starts under Roblox's top bar, so the glow's
-- top corners began 58 px down with a hard edge. It now covers the whole screen, top bar included.
local function fitGlow()
	local o = gui.AbsolutePosition + game:GetService("GuiService"):GetGuiInset()
	local v = workspace.CurrentCamera.ViewportSize
	glow.Position = UDim2.fromOffset(-o.X, -o.Y)
	glow.Size = UDim2.fromOffset(v.X, v.Y)
end

local goldenWas = nil
local warnedFor = 0
local function updateGolden(tutorialDone: boolean)
	local now = workspace:GetServerTimeNow()
	local untilT = workspace:GetAttribute("GoldenUntil") or 0
	local nextAt = workspace:GetAttribute("GoldenNextAt") or 0
	local on = untilT > now
	if on then
		setChip("Golden", true, "x2 LUCK " .. clock(untilT - now), "yellow")
	elseif nextAt > now then
		setChip("Golden", true, "GOLDEN HOUR " .. clock(nextAt - now), "blue")
		-- 1 minute warning (once per event)
		if tutorialDone and nextAt - now <= 60 and nextAt - now > 50 and warnedFor ~= nextAt then
			warnedFor = nextAt
			Notify.Push("GOLDEN HOUR IN 1 MIN!", W.Golden.Color)
		end
	else
		setChip("Golden", false)
	end
	glow.Visible = on and tutorialDone
	if on then
		fitGlow()
		local t = 0.55 + math.sin(os.clock() * 2.4) * 0.12
		for _, g in glow:GetChildren() do if g:IsA("Frame") then g.BackgroundTransparency = t end end
	end
	if goldenWas ~= nil and on and not goldenWas and tutorialDone then
		Notify.Push("GOLDEN HOUR! x2 LUCK!", W.Golden.Color, { sound = "Fanfare" })
	elseif goldenWas and not on and tutorialDone then
		Notify.Push("Golden Hour is over. Next at :50!")
	end
	goldenWas = on
end

---------------------------------------------------------------- away x2
local function updateAway()
	local amount = player:GetAttribute("OfflineX2")
	local at = player:GetAttribute("OfflineX2At")
	if not (amount and at) then
		setChip("Away", false)
		return
	end
	local left = at - ClientData.ServerNow()
	if left > 0 then
		setChip("Away", true, "x2 AWAY " .. clock(left), "gray")
	else
		setChip("Away", true, "CLAIM +" .. Econ.Short(amount) .. "!", "green")
	end
end

---------------------------------------------------------------- friends
local function updateFriends()
	if player:GetAttribute("FriendBoost") then
		setChip("Friends", true, "FRIENDS x1.5 ON", "green")
	else
		setChip("Friends", true, "INVITE: x1.5 BOOST", "blue")
	end
end

---------------------------------------------------------------- notifications opt-in + come back tomorrow
local optInAsked = false
local function askOptIn()
	if optInAsked then return end
	optInAsked = true
	task.spawn(function()
		local ok, ens = pcall(game.GetService, game, "ExperienceNotificationService")
		if not (ok and ens) then return end
		local ok2, can = pcall(ens.CanPromptOptInAsync, ens)
		if ok2 and can and not Notify.Held() then pcall(ens.PromptOptIn, ens) end
	end)
end

local function tomorrowTitle(snap): string?
	local d = snap and snap.Daily
	if not d then return nil end
	local now = ClientData.ServerNow()
	local last = d.LastClaim or 0
	local streak = if last > 0 and now - last <= Shop.DAILY_RESET then (d.Streak or 0) else 0
	local ready = now - last >= Shop.DAILY_COOLDOWN
	local pad = Shop.DailyPad(if ready then streak + 1 else streak)
	return pad and pad.Title
end

local sessionStart = os.clock()
local reminded = false
local lastDailyClaim = nil

---------------------------------------------------------------- placement: a spot no other HUD piece uses
local function rectOf(o: GuiObject): Rect?
	if not (o and o:IsA("GuiObject") and o.Visible) then return nil end
	local sg = o:FindFirstAncestorWhichIsA("LayerCollector")
	if not (sg and sg:IsA("ScreenGui") and sg.Enabled) then return nil end
	local p, s = o.AbsolutePosition, o.AbsoluteSize
	if s.X < 2 or s.Y < 2 then return nil end
	-- a gui that ignores the inset counts from the very top of the screen: move it into our coordinates
	local off = if sg.IgnoreGuiInset then Vector2.new(0, -game:GetService("GuiService"):GetGuiInset().Y) else Vector2.zero
	return Rect.new(p.X + off.X, p.Y + off.Y, p.X + s.X + off.X, p.Y + s.Y + off.Y)
end
local function find(path: { string }): GuiObject?
	local o: Instance? = pg
	for _, n in path do
		o = o and o:FindFirstChild(n)
	end
	return if o and o:IsA("GuiObject") then o else nil
end
local function obstacles(): { Rect }
	local out = {}
	for _, path in {
		{ "HudLeft", "Panneau" }, { "HudRight", "Panneau" }, { "HudStats", "Hud" }, { "Hotbar", "Barre" },
		{ "HudEvent", "Evenement" }, { "HudMobile", "Boutons" }, { "HudObjective", "Banniere" }, { "LuckyYoink", "UseLucky" },
	} do
		local r = rectOf(find(path))
		if r then table.insert(out, r) end
	end
	-- BuffHud's pills (Settings > Show Buffs): only the pills that show, not their fixed 300x200 holder
	local buffs = find({ "BuffHud", "Liste" })
	if buffs and buffs.Visible then
		for _, pill in buffs:GetChildren() do
			local pr = pill:IsA("GuiObject") and rectOf(pill)
			if pr then table.insert(out, pr) end
		end
	end
	local pond = pg:FindFirstChild("TeleportPond", true)
	local r = pond and rectOf(pond)
	if r then table.insert(out, r) end
	for _, z in Responsive.Reserved() do table.insert(out, z.Rect) end
	return out
end
local function overlapArea(a: Rect, list: { Rect }): number
	local sum = 0
	for _, b in list do
		local w = math.min(a.Max.X, b.Max.X) - math.max(a.Min.X, b.Min.X)
		local h = math.min(a.Max.Y, b.Max.Y) - math.max(a.Min.Y, b.Min.Y)
		if w > 0 and h > 0 then sum += w * h end
	end
	return sum
end

local function place()
	local n = 0
	for _, c in chips do if c.btn.Visible then n += 1 end end
	if n == 0 then return end
	local safe = Responsive.SafeArea(Enum.ScreenInsets.CoreUISafeInsets)
	local s = Hud.HudScale(if Responsive.IsPhone() then 0.74 else 0.62)
	scale.Scale = s
	local w, h = CHIP.X * s, (n * CHIP.Y + (n - 1) * GAP) * s
	pile.Size = UDim2.fromOffset(CHIP.X, n * CHIP.Y + (n - 1) * GAP)
	local obs = obstacles()
	local m = 10
	local cands = {}
	local left, right = find({ "HudLeft", "Panneau" }), find({ "HudRight", "Panneau" })
	local lr, rr = left and rectOf(left), right and rectOf(right)
	local topY = math.max(safe.Min.Y, 0) + m
	if lr and Responsive.IsPhone() then -- the one phone chip: always right under the left menu
		pile.Position = UDim2.fromOffset(math.round(lr.Min.X), math.round(lr.Max.Y + m))
		return
	end
	if lr then
		-- 2026-12-22 (owner: Golden Hour "is too low"): over the menu first (was under it, then it jumped up when a buff showed)
		table.insert(cands, Vector2.new(lr.Min.X, lr.Min.Y - m - h)) -- over the left menu
		table.insert(cands, Vector2.new(lr.Min.X, lr.Max.Y + m)) -- under it
		table.insert(cands, Vector2.new(lr.Max.X + m, lr.Min.Y)) -- right of it
	end
	if rr then
		table.insert(cands, Vector2.new(rr.Max.X - w, rr.Min.Y - m - h)) -- over the right column
		table.insert(cands, Vector2.new(rr.Min.X - m - w, rr.Min.Y)) -- left of it
		table.insert(cands, Vector2.new(rr.Max.X - w, rr.Max.Y + m)) -- under it
	end
	table.insert(cands, Vector2.new(safe.Min.X + m, topY + 60))
	table.insert(cands, Vector2.new(safe.Max.X - w - m, topY + 60))
	local best, bestCost = nil, math.huge
	for i, c in cands do
		local x = math.clamp(c.X, safe.Min.X + m, math.max(safe.Min.X + m, safe.Max.X - w - m))
		local y = math.clamp(c.Y, topY, math.max(topY, safe.Max.Y - h - m))
		local cost = overlapArea(Rect.new(x, y, x + w, y + h), obs) + i -- earlier = preferred on a tie
		if cost < bestCost then best, bestCost = Vector2.new(x, y), cost end
	end
	if best then pile.Position = UDim2.fromOffset(math.round(best.X), math.round(best.Y)) end
end
Responsive.Changed(function() task.defer(place) end)

---------------------------------------------------------------- main loop (light: 4 times a second)
local snapNow = nil
ClientData.Changed:Connect(function(snap) snapNow = snap end)
task.spawn(function() snapNow = snapNow or ClientData.Get() end)

local lastPlace = 0
task.spawn(function()
	while true do
		task.wait(0.25)
		local snap = snapNow
		if not snap then continue end
		local done = (snap.Tutorial or 0) >= 8
		gui.Enabled = done
		pile.Visible = not Notify.Held()
		updateGolden(done)
		if not done then continue end
		updateSet(snap)
		updateAway()
		updateFriends()
		pickPhoneChip()
		if os.clock() - lastPlace > 2 then
			lastPlace = os.clock()
			place()
		end
		-- come back tomorrow
		if not reminded and os.clock() - sessionStart >= REMIND_AFTER and not Notify.Held() then
			reminded = true
			local t = tomorrowTitle(snap)
			if t then Notify.Push("Come back tomorrow: " .. t, RGB(255, 214, 80), { sound = "Chime" }) end
			task.delay(4, askOptIn)
		end
		-- right after a Daily claim: ask for notifications (the moment a reminder is clearly useful)
		local lc = snap.Daily and snap.Daily.LastClaim or 0
		if lastDailyClaim ~= nil and lc > lastDailyClaim then task.delay(3, askOptIn) end
		lastDailyClaim = lc
	end
end)

-- a little life on the chips that want a tap
task.spawn(function()
	while true do
		task.wait(1.6)
		for _, key in { "Set", "Away" } do
			local c = chips[key]
			if c and c.btn.Visible and c.theme == "green" and gui.Enabled then
				local sc = c.btn:FindFirstChild("ButtonScale")
				if sc then
					TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Quad), { Scale = 1.08 }):Play()
					task.delay(0.2, function()
						TweenService:Create(sc, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
					end)
				end
			end
		end
	end
end)
