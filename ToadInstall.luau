--[[
	ToadInstall (ServerStorage, ModuleScript), 2026-12-16. Studio Edit mode only, the game never runs it.
	Turns an uploaded Toadstyle GLB into critter templates (ReplicatedStorage.ToadCritterModels).
	1. insert_asset(assetId, assetName "ToadImport", parentPath "game.ServerStorage")
	2. execute_luau: return require(game.ServerStorage.ToadInstall:Clone()).Run("<assetId>")
	It only replaces the kinds inside that asset, so several batches can't get in each other's way. The template it replaces
	goes to ServerStorage.ToadBackups.<Kind> (the last one only).
	Everything comes from the mesh names: Kind~Joint~Role~RRGGBB~Parent~px,py,pz, and Kind~RIG~rig~rarity~floats for the
	marker cube that sits on the kind's ground point.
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

function Install.Run(assetId: string?, importName: string?): string
	assert(not game:GetService("RunService"):IsRunning(), "Edit mode only")
	local src = SS:FindFirstChild(importName or "ToadImport")
	assert(src, "insert the asset into ServerStorage as ToadImport first")
	local config = require(RS.YoinkConfig).Critters
	local kinds, n = {}, 0
	for _, d in src:GetDescendants() do
		if not d:IsA("MeshPart") then continue end
		local f = d.Name:split("~")
		assert(#f >= 5, "not a Toadstyle mesh: " .. d.Name)
		local k = kinds[f[1]] or { parts = {} }
		kinds[f[1]] = k
		if f[2] == "RIG" then k.marker, k.rig, k.rarity, k.floats = d, f[3], f[4], f[5]:sub(1, 1) == "1" else table.insert(k.parts, { d, f }) end
	end
	-- check everything before anything changes
	for kind, k in kinds do
		assert(config[kind], kind .. " is not in YoinkConfig.Critters")
		assert(k.marker, kind .. " has no marker cube")
		-- (2026-12-22: the file's tier is the BASE tier; YoinkConfig's Rarity is the island's shifted name)
		local base = config[kind].BaseRarity or config[kind].Rarity
		assert(base == k.rarity, kind .. " is " .. tostring(base) .. " in YoinkConfig, the file says " .. k.rarity)
		for _, e in k.parts do assert(#e[2] == 6 and #e[2][6]:split(",") >= 3, "name cut off: " .. e[1].Name) end
	end
	local home, backups, out = get(RS, "ToadCritterModels"), get(SS, "ToadBackups"), {}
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
			p.Transparency, p.Reflectance = 0, 0
			p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow, p.Massless = true, false, false, true, false, true
			p.DoubleSided = false
			p.CollisionFidelity = Enum.CollisionFidelity.Box
			p:SetAttribute("Joint", f[2])
			p:SetAttribute("Role", role)
			if plain == "Eye" or plain == "Face" or plain == "Iris" or plain == "Glint" then p:SetAttribute("Keep", true) end -- Iris, Glint: the natural eyes (2026-12-17)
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
		model:SetAttribute("Rig", k.rig)
		model:SetAttribute("Rarity", k.rarity)
		model:SetAttribute("Floats", k.floats)
		model:SetAttribute("Enabled", true)
		model:SetAttribute("AssetId", assetId or "?")
		model.WorldPivot = CFrame.identity
		local _, size = model:GetBoundingBox()
		local eye = model:FindFirstChild("Head_Eye") or model:FindFirstChild("Body_Eye") or model:FindFirstChild("Head_Iris") or model:FindFirstChild("Body_Iris")
		if eye and eye.Position.Z > 0.2 then error(kind .. " came in back to front") end
		local old = home:FindFirstChild(kind)
		if old then
			local b = backups:FindFirstChild(kind)
			if b then b:Destroy() end
			old.Parent = backups
		end
		model.Parent = home
		table.insert(out, string.format("%s: %d parts, %.1f x %.1f x %.1f, %s %s", kind, #k.parts, size.X, size.Y, size.Z, k.rarity, k.rig))
	end
	src:Destroy()
	table.sort(out)
	return n .. " parts installed\n" .. table.concat(out, "\n")
end

return Install
