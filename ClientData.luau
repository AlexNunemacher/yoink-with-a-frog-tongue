--[[
	ClientData (ReplicatedStorage, ModuleScript, client only)
	The client's read-only copy of its player data, kept fresh by the server.
	  ClientData.Get()         -> latest snapshot (yields until the first one arrives)
	  ClientData.Changed       -> RBXScriptSignal(snapshot)
	  ClientData.SetSetting(key, value)
	  ClientData.RedeemCode(code) -> ok, message
	  ClientData.ServerNow()   -> os.time() on the server (for timers)
	Replaces MockData from Phase 1.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local ClientData = {}
local changed = Instance.new("BindableEvent")
ClientData.Changed = changed.Event

local current
local offset = 0 -- server os.time() minus local os.time()

local function set(snap)
	if type(snap) ~= "table" then return end
	current = snap
	if snap.ServerTime then offset = snap.ServerTime - os.time() end
	changed:Fire(snap)
end

-- 2026-12-17 (network fix): the server sends { F = full snapshot } first, then { O = ops } with only what changed
-- (op = { path, 1, value } set or { path, 0 } remove; Main.server "replication"). The ops are applied to a copy:
-- every table on a changed path is a new table, the rest is shared, so scripts that kept the old snapshot still see
-- the old values, and Get() / Changed give the same full snapshot as before.
local function applyOps(ops)
	local root = table.clone(current)
	local fresh = { [root] = true }
	for _, op in ops do
		local path = op[1]
		if type(path) ~= "table" or #path == 0 then continue end
		local t = root
		for i = 1, #path - 1 do
			local k = path[i]
			local child = t[k]
			if type(child) ~= "table" then
				child = {}
				fresh[child] = true
			elseif not fresh[child] then
				child = table.clone(child)
				fresh[child] = true
			end
			t[k] = child
			t = child
		end
		if op[2] == 0 then t[path[#path]] = nil else t[path[#path]] = op[3] end
	end
	return root
end

remotes:WaitForChild("DataChanged").OnClientEvent:Connect(function(msg)
	if type(msg) ~= "table" then return end
	if msg.F then
		set(msg.F)
	elseif msg.O and current then
		set(applyOps(msg.O))
	end
end)

task.spawn(function()
	local ok, snap = pcall(function() return remotes:WaitForChild("GetData"):InvokeServer() end)
	if ok and snap and not current then set(snap) end
end)

function ClientData.Get()
	while not current do changed.Event:Wait() end
	return current
end

function ClientData.ServerNow()
	return os.time() + offset
end

function ClientData.SetSetting(key, value)
	if current then current.Settings[key] = value end -- instant feedback; the server confirms
	remotes.SetSetting:FireServer(key, value)
end

function ClientData.RedeemCode(code)
	local ok, a, b = pcall(function() return remotes.RedeemCode:InvokeServer(code) end)
	if not ok then return false, "Couldn't reach the server, try again." end
	return a, b
end

return ClientData
