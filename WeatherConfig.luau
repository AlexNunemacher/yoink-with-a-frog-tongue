--[[
	WeatherConfig (ReplicatedStorage, ModuleScript, server + client) - v167, 2026-12-15
	Owner: "There's going to be 4 weather events. Each weather event happens every 15 minutes, and there's a 1/4 chance
	for it to be each weather event ... rain, snow, sandstorm, and a flystorm event."

	Schedule (the same on every server, worked out from the server clock, nothing saved):
	  slot = floor(serverTime / CYCLE). Every slot starts with an event that lasts DURATION seconds, then
	  CYCLE - DURATION seconds of clear weather. The slot's event is Random.new(seed(slot)) -> 1 of 4 (1/4 each), and
	  never more than MAX_STREAK of the same in a row (a third repeat is re-rolled to one of the other three).
	  So the next event is known in advance (the HUD shows "Next: SNOW in 9:42").
	Buffs (server side, YoinkService):
	  Rain      : mutation luck x1.5, and the water mutations (Bubbly, Ocean, Electric) another x2
	  Snow      : mutation luck x1.5, and the cold mutations (Frosty, Crystal, Diamond, Aurora, Lunar) another x2
	  Sandstorm : Huge-or-bigger sizes (Huge, Giant, Massive, Colossal, Titanic) x2 as likely
	  Fly Storm : x2 tongue from every bug (multiplies with the paid Fly Swarm: both = x4), and twice the bugs in every
	              area of your own pool (extra bugs come back in 1-3 s while it lasts and fly off when it ends)
	WeatherService (server) publishes the state as workspace attributes: Weather ("" = clear), WeatherUntil,
	WeatherNext, WeatherNextAt (server time). Clients only draw (WeatherClient).
]]
local W = {}

W.CYCLE = 15 * 60 -- a new event every 15 minutes
W.DURATION = 5 * 60 -- each one lasts 5 minutes
W.MAX_STREAK = 2 -- never 3 of the same in a row
W.ANCHOR_SLOT = 1995000 -- the streak rule is worked out forward from this slot (2026-11, before launch)
W.ORDER = { "Rain", "Snow", "Sandstorm", "FlyStorm" }

local RGB = Color3.fromRGB
-- Icon = CheckUIIcons (1st Outline) or the game's Blender fly; Color = banner / pill colour; Dark = its outline tint
W.Events = {
	Rain = {
		Name = "RAIN", Title = "IT'S RAINING!", Icon = "rbxassetid://103129368324258", -- Thunderstorm 1st Outline
		Color = RGB(90, 170, 255), Dark = RGB(6, 26, 52),
		Buff = "Mutations x1.5 (Bubbly, Ocean, Electric x3)", Short = "x1.5 MUTATIONS",
		Ended = "The rain stopped.",
		LuckMult = 1.5, Favour = { Bubbly = true, Ocean = true, Electric = true }, FavourMult = 2, Family = "WATER",
	},
	Snow = {
		Name = "SNOW", Title = "IT'S SNOWING!", Icon = "rbxassetid://73950144165024", -- Crystal Blue Outline
		Color = RGB(190, 235, 255), Dark = RGB(14, 40, 60),
		Buff = "Mutations x1.5 (Frosty, Crystal, Diamond x3)", Short = "x1.5 MUTATIONS",
		Ended = "The snow stopped.",
		LuckMult = 1.5, Favour = { Frosty = true, Crystal = true, Diamond = true, Aurora = true, Lunar = true }, FavourMult = 2, Family = "ICE",
	},
	Sandstorm = {
		Name = "SANDSTORM", Title = "SANDSTORM!", Icon = "rbxassetid://75478230197254", -- Aura 1st Outline (swirl)
		Color = RGB(255, 196, 110), Dark = RGB(60, 30, 4),
		Buff = "Huge or bigger critters x2 as likely", Short = "x2 BIG SIZES",
		Ended = "The sandstorm blew away.",
		BigSizeFrom = 2, BigSizeMult = 2, -- sizes with Mult >= 2 (Huge ... Titanic): weight x2
	},
	FlyStorm = {
		Name = "FLY STORM", Title = "FLY STORM!", Icon = "rbxassetid://125682083007019", -- the game's Blender fly
		Color = RGB(150, 235, 90), Dark = RGB(16, 44, 4),
		Buff = "x2 tongue from bugs + twice the bugs", Short = "x2 BUG TONGUE",
		Ended = "The fly storm is over.",
		TongueMult = 2, -- x the paid Fly Swarm (ShopConfig.SWARM_MULT) when both are on = x4
		ExtraBugs = 1, -- extra bugs per area = this x the area's normal bug count (1 = twice the bugs)
	},
}

---------------------------------------------------------------- schedule
local function raw(slot: number): number
	return Random.new(slot * 7919 + 104729):NextInteger(1, #W.ORDER)
end
local cache = {} -- [slot] = index (slots after ANCHOR_SLOT, filled forward)
local cacheTop = W.ANCHOR_SLOT
cache[W.ANCHOR_SLOT - 1] = raw(W.ANCHOR_SLOT - 1)
cache[W.ANCHOR_SLOT] = raw(W.ANCHOR_SLOT)
local function indexAt(slot: number): number
	if slot <= W.ANCHOR_SLOT then return cache[slot] or raw(slot) end
	while cacheTop < slot do
		local s = cacheTop + 1
		local r = raw(s)
		if r == cache[s - 1] and r == cache[s - 2] then
			-- a third in a row: one of the other three instead (still deterministic)
			r = (r + Random.new(s * 31 + 7):NextInteger(0, #W.ORDER - 2)) % #W.ORDER + 1
		end
		cache[s] = r
		cacheTop = s
	end
	return cache[slot]
end
function W.KindAt(slot: number): string
	return W.ORDER[indexAt(slot)]
end

-- (kind or nil, endsAt, nextKind, nextAt) at server time `now`
function W.State(now: number)
	local slot = math.floor(now / W.CYCLE)
	local start = slot * W.CYCLE
	local nextKind, nextAt = W.KindAt(slot + 1), start + W.CYCLE
	if now - start < W.DURATION then
		return W.KindAt(slot), start + W.DURATION, nextKind, nextAt
	end
	return nil, 0, nextKind, nextAt
end

---------------------------------------------------------------- Golden Hour (2026-12-17, retention)
-- Playtest "come back tomorrow": "timed server events on a schedule kids can plan around ... with a HUD countdown".
-- Every hour at :50 (server clock, UTC minutes = the same minute in almost every time zone) for 5 minutes, in the
-- clear gap after the :45 weather event: x2 catch luck for everyone. Fixed time, so it can be planned and the HUD
-- (RetentionHud) counts down to it. WeatherService publishes workspace GoldenUntil (0 = off) / GoldenNextAt.
W.Golden = {
	Offset = 50 * 60, -- seconds after the hour it starts
	Duration = 5 * 60,
	LuckMult = 2,
	Name = "GOLDEN HOUR", Short = "x2 LUCK",
	Icon = "rbxassetid://105103627769338", -- Golden Star 1st Outline
	Color = RGB(255, 210, 60), Dark = RGB(70, 40, 0),
}
-- (active, endsAt, nextAt) at server time `now`
function W.GoldenState(now: number)
	local g = W.Golden
	local start = math.floor((now - g.Offset) / 3600) * 3600 + g.Offset
	if now - start < g.Duration then return true, start + g.Duration, start + 3600 end
	return false, 0, start + 3600
end
-- on now? (what WeatherService published, so a Studio force counts too)
function W.GoldenOn(): boolean
	return (workspace:GetAttribute("GoldenUntil") or 0) > workspace:GetServerTimeNow()
end

---------------------------------------------------------------- buffs (YoinkService)
-- 2026-12-17: x Golden Hour as well (YoinkService.luckMult calls this for every catch)
function W.LuckMult(kind: string?): number
	local e = kind and W.Events[kind]
	return ((e and e.LuckMult) or 1) * (if W.GoldenOn() then W.Golden.LuckMult else 1)
end
-- extra chance for one mutation (on top of LuckMult)
function W.MutationMult(kind: string?, mutation: string): number
	local e = kind and W.Events[kind]
	return if e and e.Favour and e.Favour[mutation] then e.FavourMult else 1
end
-- extra weight for a size with this Mult
function W.SizeWeightMult(kind: string?, sizeMult: number): number
	local e = kind and W.Events[kind]
	return if e and e.BigSizeFrom and sizeMult >= e.BigSizeFrom then e.BigSizeMult else 1
end
function W.TongueMult(kind: string?): number
	local e = kind and W.Events[kind]
	return (e and e.TongueMult) or 1
end

-- 2026-12-16: the effect in short HUD words, worked out from the numbers above (HUD weather button while the event
-- runs, BuffHud pill, EventBoard): Rain "x1.5 MUTATIONS, x3 WATER MUTATIONS", Snow "x1.5 MUTATIONS, x3 ICE MUTATIONS",
-- Sandstorm "x2 HUGE+ SIZES", Fly Storm "x2 BUG TONGUE, x2 BUGS". Change a number above and the text follows.
local function num(x: number): string
	return if x % 1 == 0 then tostring(math.floor(x)) else (string.format("%.2f", x):gsub("0+$", ""))
end
function W.EffectText(kind: string?): string
	local e = kind and W.Events[kind]
	if not e then return "" end
	local parts = {}
	if e.LuckMult and e.LuckMult ~= 1 then table.insert(parts, "x" .. num(e.LuckMult) .. " MUTATIONS") end
	if e.Favour and e.FavourMult then
		table.insert(parts, "x" .. num((e.LuckMult or 1) * e.FavourMult) .. " " .. (e.Family or "SPECIAL") .. " MUTATIONS")
	end
	if e.BigSizeMult and e.BigSizeMult ~= 1 then table.insert(parts, "x" .. num(e.BigSizeMult) .. " HUGE+ SIZES") end
	if e.TongueMult and e.TongueMult ~= 1 then table.insert(parts, "x" .. num(e.TongueMult) .. " BUG TONGUE") end
	if e.ExtraBugs and e.ExtraBugs > 0 then table.insert(parts, "x" .. num(1 + e.ExtraBugs) .. " BUGS") end
	return table.concat(parts, ", ")
end

function W.Clock(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

return W
