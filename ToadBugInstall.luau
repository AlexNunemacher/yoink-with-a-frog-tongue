--[[
	ToadBugInstall (ServerStorage, ModuleScript), 2026-12-17. Studio Edit mode only, the game never runs it.
	Turns an uploaded Toadstyle bug GLB (Art/Critters/Toadstyle/bugrun.py export) into bug templates:
	ReplicatedStorage.ToadBugModels.<Kind>, used by BrickBugs.BuildModel (bugs and power-ups).
	1. insert_asset(assetId, assetName "ToadBugImport_<name>", parentPath "game.ServerStorage")
	2. execute_luau: return require(game.ServerStorage.ToadBugInstall:Clone()).Run("<assetId>", "ToadBugImport_<name>")
	It only replaces the kinds inside that asset; the template it replaces goes to ServerStorage.ToadBugBackups.<Kind>.
	Mesh names: Kind~Joint~Role~RRGGBB~Parent~px,py,pz, and Kind~RIG~bug~rarity~1 for the marker cube (the kind's origin).
	Back to the brick bug: attribute Enabled = false on the template (or on the folder for all of them).
]]
local RS, SS = game:GetService("ReplicatedStorage"), game:GetService("ServerStorage")
local Install = {}

local function get(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

local SEE = { Wing = 0.35, Wing2 = 0.55 } -- see-through roles: Wing = membranes, Wing2 = bubbles, amber, streaks

function Install.Run(assetId: string?, importName: string?): string
	assert(not game:GetService("RunService"):IsRunning(), "Edit mode only")
	local src = SS:FindFirstChild(importName or "ToadBugImport")
	assert(src, "insert the asset into ServerStorage first")
	local BB = require(RS.BrickBugs:Clone())
	local kinds, n = {}, 0
	for _, d in src:GetDescendants() do
		if not d:IsA("MeshPart") then continue end
		local f = d.Name:split("~")
		assert(#f >= 5, "not a Toadstyle mesh: " .. d.Name)
		local k = kinds[f[1]] or { parts = {} }
		kinds[f[1]] = k
		if f[2] == "RIG" then k.marker, k.rarity = d, f[4] else table.insert(k.parts, { d, f }) end
	end
	for kind, k in kinds do
		assert(BB.Kinds[kind] or BB.ItemKinds[kind], kind .. " is not a BrickBugs kind")
		assert(k.marker, kind .. " has no marker cube")
		for _, e in k.parts do assert(#e[2] == 6 and #e[2][6]:split(",") >= 3, "name cut off: " .. e[1].Name) end
	end
	local home, backups, out = get(RS, "ToadBugModels"), get(SS, "ToadBugBackups"), {}
	for kind, k in kinds do
		local model, joints = Instance.new("Model"), Instance.new("Folder")
		model.Name, joints.Name = kind, "Joints"
		local space = k.marker.CFrame
		for _, e in k.parts do
			local s, f = e[1], e[2]
			local role = f[3]
			local plain = role:gsub("%d", "")
			local p = s:Clone()
			p:ClearAllChildren()
			p.Name = f[2] .. "_" .. role
			p.CFrame = space:ToObjectSpace(s.CFrame)
			p.Color = Color3.fromHex(f[4])
			p.TextureID = ""
			p.Material = if plain == "Eye" or plain == "Rune" or plain == "Glint" then Enum.Material.Neon else Enum.Material.SmoothPlastic
			p.Transparency, p.Reflectance = SEE[role] or SEE[plain] or 0, 0
			p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow, p.Massless = true, false, false, true, false, true
			p.DoubleSided = false
			p.CollisionFidelity = Enum.CollisionFidelity.Box
			p:SetAttribute("Joint", f[2])
			p:SetAttribute("Role", role)
			p.Parent = model
			n += 1
			if not joints:FindFirstChild(f[2]) then
				local v = f[6]:split(",")
				local j = Instance.new("Configuration")
				j.Name = f[2]
				j:SetAttribute("Parent", f[5])
				j:SetAttribute("Pivot", Vector3.new(tonumber(v[1]), tonumber(v[2]), tonumber((v[3]:gsub("[^%d%-].*", "")))) / 100)
				j.Parent = joints
			end
		end
		joints.Parent = model
		model:SetAttribute("Rarity", k.rarity)
		model:SetAttribute("Enabled", true)
		model:SetAttribute("AssetId", assetId or "?")
		model.WorldPivot = CFrame.identity
		local cf, size = model:GetBoundingBox()
		model:SetAttribute("Center", cf.Position)
		local eye = model:FindFirstChild("Body_Iris") or model:FindFirstChild("Body_Eye")
		if eye and eye.Position.Z > cf.Position.Z + 0.05 then error(kind .. " came in back to front") end
		local old = home:FindFirstChild(kind)
		if old then
			local b = backups:FindFirstChild(kind)
			if b then b:Destroy() end
			old.Parent = backups
		end
		model.Parent = home
		table.insert(out, string.format("%s: %d parts, %.2f x %.2f x %.2f", kind, #k.parts, size.X, size.Y, size.Z))
	end
	src:Destroy()
	table.sort(out)
	return n .. " parts installed\n" .. table.concat(out, "\n")
end

return Install
