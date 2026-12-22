--[[
	GrappleService (ServerScriptService.Services.GrappleService, ModuleScript)
	2026-12-15 (owner): climb the Garden hill by grappling up with your tongue; a timed click like the Perfect Yoink
	ring. Numbers + the hill finder live in ClimbConfig. The client (GrappleClient) shows GRAPPLE!, the ring and the
	animation; this service is the judge:
	  - player attributes ClimbTier = the ledge / islet you are on (0 = the ground / an island) and ClimbHill = which
	    hill or route that is (ClimbConfig hill id). Only ever raised here, by a good grapple.
	  - "begin": you must be alive, not tugging / training, near Grapple_k's base (SERVER_RADIUS), on ledge k-1, not
	    on cooldown, and the start stamp must be fresh. Opens a ring session.
	  - "hit": the click stamp's ring phase (stamp - begin) / Ring(k).Time must be inside From..To. Hit = ClimbTier k,
	    the client animates the climb, and after AnimTimeFor + LAND_GRACE the server puts you on the Landing if you are
	    not there. Miss on the Garden hill = MISS_COOLDOWN, you stay.
	  - 4x a second: a frog standing on a ledge higher than its ClimbTier (jumped / glitched up without grappling)
	    is put back at the foot of the cliff it skipped; standing lower (jumped down) lowers ClimbTier.
	  - the hill's foot sign is made here (2026-12-16: no more "Ledge N" / "Summit" signs, old ones are deleted).
	2026-12-15 islet routes (Map.IsletRoutes, owner: "you have to grapple 3 consecutive successful times to get to a new
	island. If not, rocks, play the landslide animation ... and then move them back"):
	  - grapple 1 toward a locked island is refused with the usual "needs X tongue" notice
	  - a miss on any of the 3 = a rock slide: the client plays it (ClimbConfig.Slide), the server puts you on a
	    standable spot on the route's START island (GateService.FindSpot) after SlideTime() and resets the route
	  - falling off an islet (ROUTE_FALL under its floor) also sends you back to the start island
	Remotes: Grapple (RemoteFunction: action, k, stamp), GrappleFx (RemoteEvent server -> other clients: who, anchor
	position, hit, slap position, slide, hook) so everyone sees the tongue (and the rocks).
	2026-12-22 the Grappling Hook pass (ClimbConfig.Hook, ShopConfig.Passes.GrapplingHook):
	  - "hookout" (k = 1 out / 0 away): owners hold the hook out; player attribute HookOut (every client draws it in the hand)
	  - "hook": with the hook out, at grapple k's base: the same checks as "begin" (alive, not busy / cooling down, on
	    ledge k-1, the island open: a locked island is refused with the same notice) + owns the pass. No ring: ClimbTier
	    jumps to the hill's TOP grapple (the summit / the route's last islet) and the landing check runs after
	    HookAnimTime, exactly like a normal hit, so the Travel menu, spawn odds and ledge checks all see a normal climb.
	  - player attribute HookOwned = true while you own it (pass in your data, or Studio + ServerStorage.DevOwnHook)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Climb = require(ReplicatedStorage:WaitForChild("ClimbConfig"))
local YoinkConfig = require(ReplicatedStorage:WaitForChild("YoinkConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local GateService = require(script.Parent:WaitForChild("GateService"))

local GrappleService = {}
local DataService, remotes

local sessions = {} -- [player] = { k, begin, hill }
local climbing = {} -- [player] = { k, untilT, g, hill } or { slide = true, untilT, feet, look }
local cooldown = {} -- [player] = os.clock() when you may try again
local lastWarn = {}
local ISLET_FALL_RADIUS = 40 -- the route fall check only counts this close (flat) to the islet you were on

local function rootOf(plr)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then return char, root, hum end
	return nil
end

local function standOffset(root, hum)
	return if hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight + root.Size.Y / 2 else 3
end

-- stand the frog on a point, facing a direction
local function placeAt(char, root, hum, pos: Vector3, face: Vector3?)
	local flat = face and Vector3.new(face.X, 0, face.Z)
	local cf = CFrame.new(pos + Vector3.new(0, standOffset(root, hum) + 0.2, 0))
	if flat and flat.Magnitude > 0.05 then cf = CFrame.lookAt(cf.Position, cf.Position + flat) end
	char:PivotTo(cf)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function flatDist(a: Vector3, b: Vector3)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function topOf(part: BasePart): Vector3
	return part.Position + Vector3.new(0, part.Size.Y / 2, 0)
end

local function fresh(plr, stamp, now): boolean
	return type(stamp) == "number" and stamp == stamp and stamp <= now + 0.05
		and now - stamp <= Climb.LAG_SLACK + plr:GetNetworkPing() * 2
end

local function setClimb(plr, hill, tier: number)
	plr:SetAttribute("ClimbTier", tier)
	plr:SetAttribute("ClimbHill", if tier > 0 and hill then hill.id else nil)
end

-- a route's way back: a standable spot on its start island, a little inside grapple 1's Start, facing the route
local function startSpot(hill): (Vector3, Vector3)
	local g1 = hill.grapples[1]
	local out = Vector3.new(g1.anchor.Position.X - g1.base.X, 0, g1.anchor.Position.Z - g1.base.Z)
	out = if out.Magnitude > 0.05 then out.Unit else Vector3.zAxis
	local base = g1.base - out * 8
	local feet = GateService.FindSpot and GateService.FindSpot("Route:" .. hill.id, base, -out)
	return feet or g1.base, out
end

local function need(zone: number?): number
	return zone and Econ.Zones[zone] and Econ.Zones[zone].Gate or 0
end

-- 2026-12-22: owns the Grappling Hook pass (in Studio everyone owns it, so tests never open a Robux prompt; ServerStorage attribute DevOwnHook = false = as a player without it)
local ServerStorage = game:GetService("ServerStorage")
local function ownsHook(plr): boolean
	local data = DataService.Get(plr)
	if data and data.Gamepasses and data.Gamepasses[Climb.Hook.PASS] == true then return true end
	return RunService:IsStudio() and ServerStorage:GetAttribute(Climb.Hook.DEV_ATTR) ~= false
end

-- the checks a grapple from grapple k's base must pass (normal ring and hook alike); nil = OK, else the refusal
local function refuse(plr, hill, g, k, root, hum)
	if climbing[plr] then return { ok = false, reason = "busy" } end
	if os.clock() < (cooldown[plr] or 0) then return { ok = false, reason = "cooldown", wait = cooldown[plr] - os.clock() } end
	if Climb.Allowed(plr, hill) ~= k - 1 then return { ok = false, reason = "tier" } end
	if hum.WalkSpeed <= 0 or hum:GetAttribute("GymFrozen") then return { ok = false, reason = "busy" } end -- tugging / training
	local data = DataService.Get(plr)
	if data and not Econ.ZoneOpen(data, hill.zone) then
		if hill.kind == "Route" then
			remotes.Notice:FireClient(plr, ("The %s needs %s 👅 (you have %s)"):format(hill.toName or "next island",
				Econ.Short(need(hill.toZone)), Econ.Short(math.floor(data.Tongue or 0))))
		end
		return { ok = false, reason = "locked" }
	end
	if flatDist(root.Position, g.base) > Climb.SERVER_RADIUS or math.abs(root.Position.Y - g.base.Y) > 14 then
		return { ok = false, reason = "far" }
	end
	return nil
end

---------------------------------------------------------------- the remote
local function onGrapple(plr, action, k, stamp)
	if type(action) ~= "string" or type(k) ~= "number" or k ~= math.floor(k) then return { ok = false } end
	local now = workspace:GetServerTimeNow()
	if action == "cancel" then
		sessions[plr] = nil
		return { ok = true }
	elseif action == "hookout" then
		-- 2026-12-22: hold the Grappling Hook out (k = 1) or put it away (k = 0); only owners can hold it out
		local out = k == 1 and ownsHook(plr)
		plr:SetAttribute("HookOut", if out then true else nil)
		return { ok = out or k ~= 1, owned = ownsHook(plr) }
	end
	local char, root, hum = rootOf(plr)
	if not char then return { ok = false, reason = "dead" } end
	local hill = Climb.HillNear(root.Position, plr:GetAttribute("ClimbHill"))
	local g = hill and hill.grapples[k]
	if not g then return { ok = false, reason = "far" } end

	if action == "begin" then
		local no = refuse(plr, hill, g, k, root, hum)
		if no then return no end
		if not fresh(plr, stamp, now) then stamp = now end -- a stale start just starts the ring later (harder, not easier)
		sessions[plr] = { k = k, begin = stamp, hill = hill }
		return { ok = true, begin = stamp }
	elseif action == "hit" then
		local s = sessions[plr]
		sessions[plr] = nil
		if not s or s.k ~= k or s.hill.model ~= hill.model then return { ok = false, reason = "nosession" } end
		local ring = Climb.Ring(k)
		local phase = if type(stamp) == "number" then (stamp - s.begin) / ring.Time else math.huge
		-- a stamp from the future or too old counts as now (no timing exploits by sending a perfect old stamp)
		if not fresh(plr, stamp, now) or stamp < s.begin then phase = (now - s.begin) / ring.Time end
		local hit = phase >= ring.From and phase <= ring.To
			and flatDist(root.Position, g.base) <= Climb.SERVER_RADIUS + 2
		local slide = not hit and hill.kind == "Route"
		local slap = g.anchor.Position - Vector3.new(0, 3, 0)
		for _, p in Players:GetPlayers() do
			if p ~= plr then remotes.GrappleFx:FireClient(p, plr, g.anchor.Position, hit, slap, slide) end
		end
		local res = { ok = true, hit = hit, phase = math.floor(phase * 1000) / 1000 }
		if hit then
			setClimb(plr, hill, k)
			plr:SetAttribute("Grappling", true)
			climbing[plr] = { k = k, untilT = os.clock() + Climb.AnimTimeFor(g) + Climb.LAND_GRACE, g = g, hill = hill }
			cooldown[plr] = os.clock() + 0.5
			res.cooldown = 0
		elseif slide then
			-- rock slide: knocked back to the start island (the client animates it; we move you when it's over)
			local feet, out = startSpot(hill)
			local t = Climb.SlideTime()
			setClimb(plr, nil, 0)
			plr:SetAttribute("Grappling", true)
			climbing[plr] = { slide = true, untilT = os.clock() + t + 0.4, feet = feet, look = out }
			cooldown[plr] = os.clock() + t + Climb.Slide.COOLDOWN
			res.slide, res.feet, res.look, res.slideTime = true, feet, out, t
			res.theme = hill.model:GetAttribute("Theme")
			res.cooldown = t + Climb.Slide.COOLDOWN
		else
			cooldown[plr] = os.clock() + Climb.MISS_COOLDOWN
			res.cooldown = Climb.MISS_COOLDOWN
		end
		return res
	elseif action == "hook" then
		-- 2026-12-22 the Grappling Hook: no ring, straight to the top grapple's landing (same checks as a normal grapple)
		if not ownsHook(plr) then return { ok = false, reason = "nohook" } end
		if not plr:GetAttribute("HookOut") then return { ok = false, reason = "nohookout" } end
		local no = refuse(plr, hill, g, k, root, hum)
		if no then return no end
		sessions[plr] = nil
		local top = hill.grapples[hill.top]
		local dist = (top.anchor.Position - root.Position).Magnitude
		setClimb(plr, hill, hill.top)
		plr:SetAttribute("Grappling", true)
		climbing[plr] = { k = hill.top, untilT = os.clock() + Climb.HookAnimTime(dist) + Climb.LAND_GRACE, g = top, hill = hill }
		cooldown[plr] = os.clock() + Climb.Hook.COOLDOWN
		for _, p in Players:GetPlayers() do
			if p ~= plr then remotes.GrappleFx:FireClient(p, plr, top.anchor.Position, true, top.anchor.Position, false, true) end
		end
		return { ok = true, hook = true, top = hill.top, dist = dist }
	end
	return { ok = false }
end

---------------------------------------------------------------- ledge checks
local function notify(plr, text)
	local now = os.clock()
	if now - (lastWarn[plr] or 0) > 2.5 then
		lastWarn[plr] = now
		remotes.Notice:FireClient(plr, text)
	end
end

-- standing on the hill model itself (its ground, rocks, trees), not a garden wall or hedge inside its box
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include
local function onHillFloor(hill, root, hum): boolean
	floorParams.FilterDescendantsInstances = { hill.model }
	return workspace:Raycast(root.Position, Vector3.new(0, -(standOffset(root, hum) + 2.5), 0), floorParams) ~= nil
end

local function check()
	local now = os.clock()
	for _, plr in Players:GetPlayers() do
		-- 2026-12-22: the client's HOOK button reads HookOwned (a purchase in game or a join re-check shows up here)
		local owns = ownsHook(plr) or nil
		if plr:GetAttribute("HookOwned") ~= owns then plr:SetAttribute("HookOwned", owns) end
		if not owns and plr:GetAttribute("HookOut") then plr:SetAttribute("HookOut", nil) end
		local char, root, hum = rootOf(plr)
		local c = climbing[plr]
		if c then
			if now >= c.untilT then
				climbing[plr] = nil
				plr:SetAttribute("Grappling", nil)
				if c.slide then
					if char and (root.Position - c.feet).Magnitude > 10 then placeAt(char, root, hum, c.feet, c.look) end
				-- the animation should have put you there; if not (lag, exploit, it got stuck), the server does
				elseif char and flatDist(root.Position, c.g.landing.Position) > 8 then
					placeAt(char, root, hum, topOf(c.g.landing), c.g.landing.Position - c.g.anchor.Position)
				end
			end
		elseif char then
			local hill = Climb.HillNear(root.Position, plr:GetAttribute("ClimbHill"))
			local allowed = Climb.Allowed(plr, hill)
			-- fell off a route islet: back to the start island
			-- (2026-12-15b: only while you are still over / beside that islet; a ClimbTier left over after a portal trip
			-- or a walk onto the island must not count as a fall)
			if hill and hill.kind == "Route" and allowed > 0 then
				local g = hill.grapples[allowed]
				local t = hill.tiers[allowed]
				local nearIslet = t == nil or flatDist(root.Position, t.cf.Position) <= ISLET_FALL_RADIUS
				if g and nearIslet and root.Position.Y < topOf(g.landing).Y - Climb.ROUTE_FALL then
					local feet, out = startSpot(hill)
					placeAt(char, root, hum, feet, out)
					setClimb(plr, nil, 0)
					notify(plr, "You fell! Grapple 3 times in a row to reach the " .. (hill.toName or "next island") .. " 👅")
					continue
				end
			end
			if hum.FloorMaterial ~= Enum.Material.Air then
				local tier = if hill then Climb.TierAt(hill, root.Position) else 0
				if hill and hill.kind == "Route" and tier > allowed and tier == hill.top
					and Econ.ZoneOpen(DataService.Get(plr), hill.zone) then
					-- 2026-12-15b: the last islet reaches over the island it leads to (10 studs up, a normal hop):
					-- stepping up onto it from that island is fine, not a skipped grapple (it used to send you back
					-- to the start island)
					setClimb(plr, hill, tier)
				elseif hill and tier > allowed and onHillFloor(hill, root, hum) then
					-- up a ledge without grappling: back to the foot of the cliff you skipped
					local g = hill.grapples[allowed + 1]
					if g then
						placeAt(char, root, hum, g.base, g.anchor.Position - g.base)
						notify(plr, "Grapple up with your tongue! Walk to the cliff and press GRAPPLE 👅")
					end
				elseif tier < allowed then
					setClimb(plr, hill, tier)
				elseif not hill and (plr:GetAttribute("ClimbTier") or 0) > 0 then
					setClimb(plr, nil, 0)
				elseif hill and tier == 0 and (plr:GetAttribute("ClimbTier") or 0) > 0 and plr:GetAttribute("ClimbHill") ~= hill.id then
					-- standing on the ground near another hill / route: the old climb is over
					setClimb(plr, nil, 0)
				end
			end
		end
	end
end

---------------------------------------------------------------- the signs
local function sign(parent: Instance, name: string, pos: Vector3, text: string, color: Color3, size: number)
	local old = parent:FindFirstChild(name)
	if old then old:Destroy() end
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(pos)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(size * 1.6, size * 0.28)
	bb.LightInfluence = 0
	bb.MaxDistance = 140
	bb.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(25, 15, 35)
	s.Parent = t
	t.Parent = bb
	p.Parent = parent
end

-- signs + hidden markers on every hill that doesn't have them yet (a hill model dropped in later gets them too)
local function prepHills()
	for _, h in Climb.GetHills() do
		local old = h.model:FindFirstChild("ClimbSigns")
		if old then
			-- 2026-12-16 (owner: "dont have the ledge 1 text visible"): no ledge / islet signs, even ones saved in the map
			for _, s in old:GetChildren() do
				if s.Name:match("^Ledge") or s.Name:match("^Islet") then s:Destroy() end
			end
			continue
		end
		-- the markers never get in the way (the hill model's own parts are left alone)
		for k = 1, h.top do
			local g = h.grapples[k]
			for _, p in { g.landing, g.folder:FindFirstChild("Start", true) or g.folder:FindFirstChild("Base", true) } do
				if p and p:IsA("BasePart") then p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = false, false, false, 1 end
			end
		end
		local f = Instance.new("Folder")
		f.Name = "ClimbSigns"
		f.Parent = h.model
		local g1 = h.grapples[1]
		if h.kind == "Route" then
			sign(f, "Foot", g1.base + Vector3.new(0, 7, 0), Climb.ROUTE_FOOT_LABEL:format(h.toName or "next island"), Color3.fromRGB(255, 240, 120), 10)
			-- 2026-12-16 (owner: "dont make the islet text be there"): no "Islet N / 3" signs on the route islets
		else
			-- (2026-12-16: an island hill's module can set its own FootLabel)
			sign(f, "Foot", g1.base + Vector3.new(0, 7, 0), h.footLabel or Climb.FOOT_LABEL, Color3.fromRGB(255, 240, 120), 10)
			-- 2026-12-16 (owner: "dont have the ledge 1 text visible"): no "Ledge N" / "Summit" signs on the ledges
		end
	end
end

---------------------------------------------------------------- start
function GrappleService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder
	local rf = remotes:FindFirstChild("Grapple") or Instance.new("RemoteFunction")
	rf.Name = "Grapple"
	rf.Parent = remotes
	rf.OnServerInvoke = onGrapple
	local fx = remotes:FindFirstChild("GrappleFx") or Instance.new("RemoteEvent")
	fx.Name = "GrappleFx"
	fx.Parent = remotes

	local function hook(plr)
		setClimb(plr, nil, 0)
		plr.CharacterAdded:Connect(function()
			setClimb(plr, nil, 0)
			plr:SetAttribute("Grappling", nil)
			sessions[plr], climbing[plr] = nil, nil
		end)
	end
	for _, plr in Players:GetPlayers() do hook(plr) end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(plr)
		sessions[plr], climbing[plr], cooldown[plr], lastWarn[plr] = nil, nil, nil, nil
	end)

	prepHills()

	-- the rock-slide debris kit for the clients (ServerStorage.GrappleIsletKit.RockSlide -> ReplicatedStorage.GrappleRockSlide)
	local kit = game:GetService("ServerStorage"):FindFirstChild("GrappleIsletKit")
	local rocks = kit and kit:FindFirstChild("RockSlide")
	if rocks and not ReplicatedStorage:FindFirstChild("GrappleRockSlide") then
		local copy = rocks:Clone()
		copy.Name = "GrappleRockSlide"
		copy.Parent = ReplicatedStorage
	end

	local acc, prepAcc = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		prepAcc += dt
		if acc >= 0.25 then
			acc = 0
			local ok, err = pcall(check)
			if not ok then warn("[GrappleService] " .. tostring(err)) end
		end
		if prepAcc >= 5 then
			prepAcc = 0
			prepHills()
		end
	end)
end

-- for tests: run a grapple step without the remote (Studio command bar / MCP)
GrappleService._onGrapple = onGrapple
GrappleService._startSpot = startSpot

return GrappleService
