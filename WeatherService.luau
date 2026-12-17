--[[
	WeatherService (ServerScriptService.Services, ModuleScript) - v167, 2026-12-15
	Runs the weather schedule (WeatherConfig: an event every 15 min, 5 min long, Rain / Snow / Sandstorm / Fly Storm
	1 in 4 each, the same on every server) and publishes it for the clients as workspace attributes:
	  Weather       string  "Rain" | "Snow" | "Sandstorm" | "FlyStorm" | "" (clear)
	  WeatherUntil  number  server time the current event ends (0 when clear)
	  WeatherNext   string  the next event
	  WeatherNextAt number  server time it starts
	2026-12-17 Golden Hour (WeatherConfig.Golden, x2 luck at :50-:55 every hour):
	  GoldenUntil   number  server time it ends (0 when off)    GoldenNextAt number  server time of the next one
	  Studio only: ServerStorage attribute DevGolden = seconds (starts one now), 0 = back to the clock.
	The buffs themselves are in YoinkService (it reads workspace.Weather); a Fly Storm starting / ending also calls
	YoinkService.SetFlyStorm(on) for the extra bugs.
	Studio only (never in a live server): WeatherService.Force(kind, seconds) or set the ServerStorage attribute
	DevWeather = "Rain" (5 min) / "" (back to the schedule).
]]
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local W = require(ReplicatedStorage:WaitForChild("WeatherConfig"))

local WeatherService = {}
local forced -- { kind, untilT } (Studio only)
local goldenForced -- untilT (Studio only, ServerStorage attribute DevGolden = seconds, 0 = back to the clock)

-- 2026-12-17 Golden Hour (WeatherConfig.Golden: x2 luck at :50-:55 every hour): (on, endsAt, nextAt)
function WeatherService.Golden()
	local now = workspace:GetServerTimeNow()
	local on, endsAt, nextAt = W.GoldenState(now)
	if goldenForced then
		if now < goldenForced then return true, goldenForced, nextAt end
		goldenForced = nil
	end
	return on, endsAt, nextAt
end
local current = nil

function WeatherService.Current()
	local now = workspace:GetServerTimeNow()
	local kind, endsAt, nextKind, nextAt = W.State(now)
	if forced then
		if now < forced.untilT then
			return forced.kind, forced.untilT, nextKind, math.max(nextAt, forced.untilT)
		end
		forced = nil
	end
	return kind, endsAt, nextKind, nextAt
end

-- Studio test override. kind = nil clears it.
function WeatherService.Force(kind: string?, seconds: number?): boolean
	if not RunService:IsStudio() then return false end
	if kind == nil or kind == "" then
		forced = nil
		return true
	end
	if not W.Events[kind] then return false end
	forced = { kind = kind, untilT = workspace:GetServerTimeNow() + (seconds or W.DURATION) }
	return true
end

local function set(name, value)
	if workspace:GetAttribute(name) ~= value then workspace:SetAttribute(name, value) end
end

local started = false
function WeatherService.Start(services)
	if started then return end
	started = true
	local YoinkService = services and services.YoinkService
	if RunService:IsStudio() then
		local function dev()
			local v = ServerStorage:GetAttribute("DevWeather")
			WeatherService.Force(if type(v) == "string" and v ~= "" then v else nil)
		end
		ServerStorage:GetAttributeChangedSignal("DevWeather"):Connect(dev)
		dev()
		local function devGolden()
			local s = tonumber(ServerStorage:GetAttribute("DevGolden"))
			goldenForced = if s and s > 0 then workspace:GetServerTimeNow() + s else nil
		end
		ServerStorage:GetAttributeChangedSignal("DevGolden"):Connect(devGolden)
		devGolden()
	end
	task.spawn(function()
		while true do
			local kind, endsAt, nextKind, nextAt = WeatherService.Current()
			set("WeatherUntil", if kind then endsAt else 0)
			set("WeatherNext", nextKind)
			set("WeatherNextAt", nextAt)
			set("Weather", kind or "")
			local gOn, gEnds, gNext = WeatherService.Golden()
			set("GoldenUntil", if gOn then gEnds else 0)
			set("GoldenNextAt", gNext)
			if kind ~= current then
				local was = current
				current = kind
				if YoinkService and YoinkService.SetFlyStorm and ((kind == "FlyStorm") ~= (was == "FlyStorm")) then
					task.spawn(YoinkService.SetFlyStorm, kind == "FlyStorm")
				end
			end
			task.wait(0.5)
		end
	end)
end

return WeatherService
