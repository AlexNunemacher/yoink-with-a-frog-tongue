--[[
	PondLooks (ServerScriptService.Services.PondLooks, ModuleScript, used by PondService)
	Your pond LOOKS upgraded when you upgrade it (References: SFA 36, "WOOD > STRAW" fence + "10 > 12" slots).
	  Pond Size (5 levels): the pond grows longer, away from the path (the edge by the signs stays put),
	    and its rim gets fancier: white -> stone -> marble -> gold -> crystal. Level 3+ adds lanterns
	    round the rim, level 5 a sparkling fountain. Trees in the way are hidden (and come back when the
	    pond is freed).
	  Pond Slots: one flowering lily pad floats in the water for every slot upgrade bought.
	  Upgrades play out: everything tweens to the new size over ~1.6 s with a big splash.
	API:
	  PondLooks.Apply(pond, sizeLevel, slots, animate)  -- cheap when nothing changed
	  PondLooks.Scale(pond) -> number                    -- 1 .. 1.32, for swim / deposit radii
	Parts moved: Water, Curb, OwnerTrim, RimDetail (their parts), LilyPads, IncomeAnchor, OwnerSign. Original
	CFrame / Size / Color / Material are kept as attributes (O_CF, O_Size, ...) on first use.
]]
local TweenService = game:GetService("TweenService")
local Econ = require(game:GetService("ReplicatedStorage"):WaitForChild("EconomyConfig"))

local PondLooks = {}

local SCALE = { 1, 1.08, 1.16, 1.24, 1.32 }
local RIM = {
	nil, -- level 1: as built
	{ Color3.fromRGB(170, 172, 180), Enum.Material.Slate },
	{ Color3.fromRGB(244, 236, 240), Enum.Material.Marble },
	{ Color3.fromRGB(255, 200, 60), Enum.Material.SmoothPlastic },
	{ Color3.fromRGB(130, 225, 255), Enum.Material.Glass },
}
local TRIM_RADIUS = 22.6 -- the owner trim ring's outer radius at level 1
local TWEEN = TweenInfo.new(1.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local TWEEN_SOFT = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function moving(pond: Model): { BasePart }
	local list = {}
	-- 2026-12-16 (smooth Blender pond): RimDetail = the reeds + pebbles; they grow with the pond but are not tinted
	for _, n in { "Water", "Curb", "OwnerTrim", "RimDetail" } do
		local g = pond:FindFirstChild(n)
		if g then
			for _, p in g:GetDescendants() do
				if p:IsA("BasePart") then table.insert(list, p) end
			end
		end
	end
	for _, p in pond:GetChildren() do
		if p:IsA("BasePart") and (p.Name == "LilyPad" or p.Name == "IncomeAnchor" or p.Name == "OwnerSign") then
			table.insert(list, p)
		end
	end
	return list
end

local function remember(p: BasePart)
	if p:GetAttribute("O_CF") == nil then
		p:SetAttribute("O_CF", p.CFrame)
		p:SetAttribute("O_Size", p.Size)
		p:SetAttribute("O_Color", p.Color)
		p:SetAttribute("O_Mat", p.Material.Name)
		p:SetAttribute("O_Tr", p.Transparency)
	end
end

-- the pond's centre at level 1 (IncomeAnchor's original spot, flattened)
local function baseCenter(pond: Model): Vector3
	local a = pond:FindFirstChild("IncomeAnchor")
	if a then
		remember(a)
		local cf = a:GetAttribute("O_CF")
		local curb = pond:FindFirstChild("Curb")
		local y = if curb then curb:GetBoundingBox().Y else cf.Y
		return Vector3.new(cf.X, y, cf.Z)
	end
	return pond:GetPivot().Position
end

-- scale a part's two horizontal axes (whichever local axis points up keeps its length)
local function scaledSize(cf: CFrame, size: Vector3, k: number): Vector3
	local ax = math.abs(cf.RightVector.Y)
	local ay = math.abs(cf.UpVector.Y)
	local az = math.abs(cf.LookVector.Y)
	if ax >= ay and ax >= az then return Vector3.new(size.X, size.Y * k, size.Z * k) end
	if az >= ay and az >= ax then return Vector3.new(size.X * k, size.Y * k, size.Z) end
	return Vector3.new(size.X * k, size.Y, size.Z * k)
end

local function setTo(p: BasePart, props, animate: boolean, info: TweenInfo?)
	if animate then
		TweenService:Create(p, info or TWEEN, props):Play()
	else
		for k, v in props do p[k] = v end
	end
end

-- trees and bushes that would stand in the water
local function clearTrees(pond: Model, center: Vector3, radius: number)
	local map = workspace:FindFirstChild("Map")
	local skip = { pond }
	for _, n in { "PlayerPonds", "Hub", "Shops", "Border", "Lake" } do
		local f = map and map:FindFirstChild(n)
		if f then table.insert(skip, f) end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	local floor = center.Y
	for _, p in workspace:GetPartBoundsInRadius(center + Vector3.new(0, 8, 0), radius + 3, params) do
		local flat = (Vector3.new(p.Position.X, 0, p.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
		local isGround = p.Size.X > 30 or p.Size.Z > 30 or (p.Position.Y + p.Size.Y / 2) < floor + 1.5
		-- session 35: only scenery from the Map. Before, a Sky Pond upgrade hid the buyer's own body (invisible character).
		-- v161c (owner: "you are able to walk through these parts of the pond"): the island's cliff columns are its edge,
		-- never hide them (hidden = no collision, and their textures could still show = walk-through pillars)
		-- v162q: the merged island wall (and its invisible collision blocks) is the edge now too
		local cliff = p:FindFirstAncestor("Cliffs") ~= nil or p:FindFirstAncestor("IslandWall") ~= nil
		if map and p:IsDescendantOf(map) and not isGround and not cliff and flat < radius + 2 and p:GetAttribute("HiddenByPond") == nil then
			p:SetAttribute("HiddenByPond", pond.Name)
			p:SetAttribute("HiddenTr", p.Transparency)
			p:SetAttribute("HiddenCollide", p.CanCollide)
			TweenService:Create(p, TWEEN_SOFT, { Transparency = 1 }):Play()
			p.CanCollide = false
		end
	end
end
local function restoreTrees(pond: Model)
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	for _, p in map:GetDescendants() do
		if p:IsA("BasePart") and p:GetAttribute("HiddenByPond") == pond.Name then
			p.Transparency = p:GetAttribute("HiddenTr") or 0
			p.CanCollide = p:GetAttribute("HiddenCollide") ~= false
			p:SetAttribute("HiddenByPond", nil)
		end
	end
end

local function extras(pond: Model): Folder
	local f = pond:FindFirstChild("Upgrades")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Upgrades"
		f.Parent = pond
	end
	return f
end

local function newPart(parent, name, size, cf, color, mat)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- pop in: grows from nothing
local function pop(p: BasePart, animate: boolean, delay: number?)
	if not animate then return end
	local size = p.Size
	p.Size = size * 0.05
	task.delay(delay or 0, function()
		if p.Parent then TweenService:Create(p, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size }):Play() end
	end)
end

local function splash(at: Vector3)
	local p = newPart(workspace, "PondSplash", Vector3.new(1, 1, 1), CFrame.new(at), Color3.new(1, 1, 1))
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(Color3.fromRGB(160, 230, 255), Color3.new(1, 1, 1))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(18, 34)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Acceleration = Vector3.new(0, -45, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = p
	e:Emit(90)
	local s = e:Clone()
	s.Color = ColorSequence.new(Color3.fromRGB(255, 235, 120))
	s.LightEmission = 1
	s.Size = NumberSequence.new(0.6, 0)
	s.Speed = NumberRange.new(8, 20)
	s.Parent = p
	s:Emit(40)
	task.delay(2, p.Destroy, p)
end

function PondLooks.Scale(pond: Model): number
	return pond:GetAttribute("LookScale") or 1
end

function PondLooks.Apply(pond: Model, level: number, slots: number, animate: boolean?)
	level = math.clamp(level or 1, 1, #SCALE)
	slots = slots or Econ.Pond.START_SLOTS
	local pads = math.max(0, math.floor((slots - Econ.Pond.START_SLOTS) / Econ.Pond.SLOTS_PER_UPGRADE))
	if pond:GetAttribute("LookLevel") == level and pond:GetAttribute("LookPads") == pads then return end
	local grew = (pond:GetAttribute("LookLevel") or 1) ~= level
	local anim = animate == true

	local k = SCALE[level]
	local c0 = baseCenter(pond)
	local away = Vector3.new(c0.X, 0, c0.Z)
	away = if away.Magnitude > 0 then away.Unit else Vector3.new(0, 0, 1)
	local center = c0 + away * TRIM_RADIUS * (k - 1) -- grows away from the path: the near edge stays put
	pond:SetAttribute("LookScale", k)
	pond:SetAttribute("LookLevel", level)
	pond:SetAttribute("LookPads", pads)

	-- 1) the pond grows (or goes back to level 1)
	if grew or not anim then
		for _, p in moving(pond) do
			remember(p)
			local ocf: CFrame = p:GetAttribute("O_CF")
			local rel = ocf.Position - c0
			local pos = center + Vector3.new(rel.X * k, rel.Y, rel.Z * k)
			local props = { CFrame = ocf.Rotation + pos }
			if p.Name ~= "IncomeAnchor" and p.Name ~= "OwnerSign" then
				props.Size = scaledSize(ocf, p:GetAttribute("O_Size"), k)
			end
			setTo(p, props, anim)
		end
		-- 2) the rim gets fancier
		local style = RIM[level]
		local curb = pond:FindFirstChild("Curb")
		for _, p in (curb and curb:GetDescendants() or {}) do
			-- v162e: the old curb is hidden under the Blender rim; only the rim's stone takes the level colour
			-- (its wood, iron and moss stay as they are)
			if p:IsA("BasePart") and p:GetAttribute("ShopKitTr") == nil and (p:GetAttribute("RimKit") == nil or p:GetAttribute("RimTint")) then
				remember(p)
				local color = if style then style[1] else p:GetAttribute("O_Color")
				local mat = if style then style[2] else Enum.Material[p:GetAttribute("O_Mat")]
				p.Material = mat
				p.Transparency = if level == 5 then 0.15 else p:GetAttribute("O_Tr")
				setTo(p, { Color = color }, anim, TWEEN_SOFT)
			end
		end
		if level > 1 then clearTrees(pond, center, TRIM_RADIUS * k) else restoreTrees(pond) end
	end

	-- 3) extras: lanterns (3+), fountain (5), lily flowers (one per slot upgrade)
	local ex = extras(pond)
	local waterY = c0.Y
	local water = pond:FindFirstChild("Water")
	if water then
		local wcf, wsize = water:GetBoundingBox()
		waterY = wcf.Y + wsize.Y / 2
	end
	local rimR = 20.2 * k
	if grew or not anim then
		for _, c in ex:GetChildren() do
			if c.Name ~= "Flower" then c:Destroy() end
		end
		if level >= 3 then
			for i = 0, 5 do
				local a = i / 6 * math.pi * 2 + 0.26
				local base = center + Vector3.new(math.cos(a) * rimR, 0, math.sin(a) * rimR)
				local post = newPart(ex, "LanternPost", Vector3.new(0.6, 5, 0.6), CFrame.new(base.X, waterY + 2.6, base.Z), Color3.fromRGB(90, 60, 40))
				local lamp = newPart(ex, "Lantern", Vector3.new(1.4, 1.4, 1.4), CFrame.new(base.X, waterY + 5.6, base.Z), Color3.fromRGB(255, 215, 110), Enum.Material.Neon)
				local light = Instance.new("PointLight")
				light.Color = Color3.fromRGB(255, 210, 120)
				light.Range = 12
				light.Brightness = 1.2
				light.Parent = lamp
				pop(post, anim, 0.9 + i * 0.08)
				pop(lamp, anim, 1 + i * 0.08)
			end
		end
		if level >= 5 then
			local f = newPart(ex, "Fountain", Vector3.new(1.6, 9, 1.6), CFrame.new(center.X, waterY + 4.5, center.Z), Color3.fromRGB(170, 235, 255), Enum.Material.Neon)
			f.Transparency = 0.35
			local e = Instance.new("ParticleEmitter")
			e.Color = ColorSequence.new(Color3.fromRGB(200, 245, 255))
			e.Size = NumberSequence.new(0.8, 0)
			e.Lifetime = NumberRange.new(1, 1.6)
			e.Speed = NumberRange.new(10, 16)
			e.SpreadAngle = Vector2.new(25, 25)
			e.Acceleration = Vector3.new(0, -30, 0)
			e.Rate = 40
			e.EmissionDirection = Enum.NormalId.Top
			e.Parent = f
			pop(f, anim, 1.2)
		end
	end
	-- lily flowers: add or remove to match the slot upgrades
	local flowers = {}
	for _, c in ex:GetChildren() do
		if c.Name == "Flower" then table.insert(flowers, c) end
	end
	for i = #flowers, pads + 1, -1 do flowers[i]:Destroy() end
	local rng = Random.new(#pond.Name * 97)
	for i = 1, pads do
		local a = i * 2.39996 -- golden angle: spread nicely
		local r = (6 + (i % 4) * 3) * k
		local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
		local existing = flowers[i]
		if existing and existing:IsA("Model") then
			existing:PivotTo(CFrame.new(x, waterY - 0.1, z) * existing:GetPivot().Rotation)
		elseif existing and existing:IsA("MeshPart") then
			setTo(existing, { CFrame = CFrame.new(x, waterY + 0.25, z) * existing.CFrame.Rotation }, anim)
			local bloom = existing:FindFirstChild("Bloom")
			if bloom then bloom.CFrame = CFrame.new(x, waterY + 0.75, z) end
		elseif existing then
			setTo(existing, { CFrame = CFrame.new(x, waterY + 0.25, z) * CFrame.Angles(0, 0, math.rad(90)) }, anim)
			local bloom = existing:FindFirstChild("Bloom")
			if bloom then bloom.CFrame = CFrame.new(x, waterY + 0.75, z) end
		else
			-- v162e: the Blender lily pad (ServerStorage.SpawnKitTemplates.Lily) when it's there
			local tpl = game:GetService("ServerStorage"):FindFirstChild("SpawnKitTemplates")
			local lily = tpl and tpl:FindFirstChild("Lily") and tpl.Lily:FindFirstChild("Lily_Lily")
			-- v162f: the Blender lily pad with mini pads, mushrooms and a pink blossom
			local lilyB = tpl and tpl:FindFirstChild("LilyB")
			local pad
			if lilyB then
				local m = lilyB:Clone()
				m.Name = "Flower"
				m:PivotTo(CFrame.new(x, waterY - 0.1, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
				m:ScaleTo(0.55)
				m.Parent = ex
				continue
			elseif lily then
				pad = lily:Clone()
				pad.Name = "Flower"
				pad.Size *= 0.66
				pad.CFrame = CFrame.new(x, waterY + 0.25, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
				pad.Parent = ex
			else
				pad = newPart(ex, "Flower", Vector3.new(3.2, 0.3, 3.2), CFrame.new(x, waterY + 0.25, z), Color3.fromRGB(70, 180, 80))
				pad.Shape = Enum.PartType.Cylinder
				pad.Size = Vector3.new(0.3, 3.2, 3.2)
				pad.CFrame = CFrame.new(x, waterY + 0.25, z) * CFrame.Angles(0, 0, math.rad(90))
			end
			local colors = { Color3.fromRGB(255, 130, 200), Color3.fromRGB(255, 240, 255), Color3.fromRGB(255, 210, 80) }
			local bloom = newPart(pad, "Bloom", Vector3.new(1.1, 0.9, 1.1), CFrame.new(x, waterY + 0.75, z), colors[rng:NextInteger(1, #colors)])
			pop(pad, anim, 0.2)
			pop(bloom, anim, 0.35)
		end
	end
	if anim then splash(center + Vector3.new(0, 1, 0)) end
end

return PondLooks
