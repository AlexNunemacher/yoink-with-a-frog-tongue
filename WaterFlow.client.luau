--[[
	WaterFlow (StarterPlayerScripts, LocalScript) - session 31
	Makes the studded water move:
	  - every Texture named "Flow" (the waterfall sheets and streaks) scrolls DOWN at its "Speed" attribute
	  - the sea (Map.Lake) studs drift slowly sideways
	Only on the client, so it costs the server nothing.
]]
local RunService = game:GetService("RunService")

local flows, drifts = {}, {}
local function scan()
	table.clear(flows)
	table.clear(drifts)
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	for _, t in map:GetDescendants() do
		if t:IsA("Texture") then
			if t.Name == "Flow" then
				table.insert(flows, t)
			elseif t.Parent and t.Parent.Name == "LakeWater" then
				table.insert(drifts, t)
			end
		end
	end
end

task.wait(2)
scan()
-- parts can stream in later: rescan now and then
task.spawn(function()
	while true do
		task.wait(if time() < 40 then 3 else 15)
		scan()
	end
end)

RunService.Heartbeat:Connect(function(dt)
	for _, t in flows do
		t.OffsetStudsV = (t.OffsetStudsV + dt * (t:GetAttribute("Speed") or 10)) % 2
	end
	for _, t in drifts do
		t.OffsetStudsU = (t.OffsetStudsU + dt * 0.6) % 2
	end
end)
