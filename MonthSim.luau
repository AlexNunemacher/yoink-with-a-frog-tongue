--[[
	MonthSim (ServerStorage, ModuleScript), v163h
	A kid who plays every day for 30 days (PacingSim is one long session). Real config numbers.
	Run from the command bar:  print(require(game.ServerStorage.MonthSim).Run())
	Knobs (optional, set before Run): _G.MonthPatch = function(E, Y, S) ... end, _G.MonthMinutes = {7 numbers}, _G.MonthSeed,
	_G.MonthSpendMinutes (3 = buy what costs under 3 min of income; math.huge = spends everything),
	_G.MonthRevisit (minutes a day spent finishing old island sets, default 15; 0 = only the newest island),
	_G.MonthTrain (part of the play time spent licking in the Lollipop Gym, default 0.25; 2026-12-15: the gym trains
	TONGUE now, and your tongue gives luck: EconomyConfig.LollipopTongue / TongueAmountLuck)
	Each day: offline coins, daily pad, play, quests + playtime rewards. Every first (island, evolution, lollipop,
	pond size, tongue tier, Frogedex critter, rarity, size, best mutation, island set) is logged; a day with no big
	first and under 2 small ones is BORED.
]]
local M = {}
function M.Run()
	-- MonthSim: a kid who plays every day for 30 days. Uses the real configs.
	-- Per day: MINUTES of active play, then offline earnings, daily pad, quests, playtime rewards.
	-- Logs per day every "first" (new island, evolution, lollipop, pond size, tongue tier, new species,
	-- new best mutation / size, first of a rarity) and scores the day.
	local RS = game:GetService("ReplicatedStorage")
	local function fresh(name) local c = RS[name]:Clone(); c.Parent = RS; local m = require(c); c:Destroy(); return m end
	-- 2026-12-22: EconomyConfig requires its sibling YoinkConfig, so fresh copies of both (and SkinBuffs) go in one folder
	local f = Instance.new("Folder")
	for _, n in { "SkinBuffs", "YoinkConfig", "EconomyConfig" } do RS[n]:Clone().Parent = f end
	local E, Y, S = require(f.EconomyConfig), require(f.YoinkConfig), fresh("ShopConfig")
	local PATCH = _G.MonthPatch
	if PATCH then PATCH(E, Y, S) end
	local MIN = _G.MonthMinutes or { 45, 35, 40, 30, 40, 75, 80 } -- Mon..Sun-ish, weekends longer
	local rng = Random.new(_G.MonthSeed or 11)
	local BUG_OVERHEAD, CRITTER_EVERY, CRITTER_OVERHEAD = 3.0, 6, 6
	local TRAIN, BUBBLE = _G.MonthTrain or 0.25, 1.2 -- gym share of play time; popped x2 bubbles (like PacingSim)

	-- zone bug averages
	local zoneAvg = {}
	local function bugAvg(z)
		if zoneAvg[z] then return zoneAvg[z][1], zoneAvg[z][2] end
		local tw, tg, tt = 0, 0, 0
		for _, b in Y.Bugs do if b.Weight > 0 and (not b.Zone or b.Zone == z) then tw += b.Weight; tg += b.Weight * b.Gain; tt += b.Weight * b.Tug end end
		local n = E.FIRST_GOLDEN_FLY_BY
		zoneAvg[z] = { ((n - 1) * tg / tw + Y.Bugs.GoldenFly.Gain) / n, tt / tw }
		return zoneAvg[z][1], zoneAvg[z][2]
	end
	local zoneCrit = {}
	for name, c in Y.Critters do zoneCrit[c.Zone] = zoneCrit[c.Zone] or {}; table.insert(zoneCrit[c.Zone], { name = name, c = c }) end
	for _, l in zoneCrit do table.sort(l, function(a, b) return a.name < b.name end) end
	local sizeW = 0
	for _, s in Y.Sizes do sizeW += s.Weight end
	local RR = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 }

	local st = { tongue = 0, coins = 0, evo = 1, slots = E.Pond.START_SLOTS, size = 1, L = 0, pond = {}, lolly = 0, dex = {}, bestMut = 0, bestSize = 3, bestRar = 0, streak = 0, luckT = 0 }
	local today
	local function ev(kind, text) table.insert(today, { kind, text }) end
	local function zoneNow() local z = 1; for i, zz in E.Zones do if st.tongue >= zz.Gate then z = i end end; return z end
	st.sets = 0 -- Frogedex island sets done (v163h: E.DEX_SET_BONUS coins + luck each)
	local SETB = E.DEX_SET_BONUS or 0
	local function income() local s = 0; for _, r in st.pond do s += r end; return s * E.Evolutions[st.evo].CoinMult * (1 + SETB * st.sets) end
	local function addCritter(rate)
		table.insert(st.pond, rate); table.sort(st.pond, function(a, b) return a > b end)
		local cap = math.min(st.slots, E.Pond.Sizes[st.size].MaxSlots)
		while #st.pond > cap do st.coins += table.remove(st.pond) * E.Pond.SELL_SECONDS end
	end
	local function rollMut(luck)
		for _, mu in Y.Mutations do if rng:NextNumber() < luck / mu.OneIn then return mu end end
		return nil
	end
	local function catchCritter(z, luck)
		local list, tot = zoneCrit[z], 0
		for _, e in list do tot += e.c.Weight end
		local r, pick = rng:NextNumber() * tot, list[1]
		for _, e in list do r -= e.c.Weight; if r <= 0 then pick = e break end end
		local s, si = rng:NextNumber() * sizeW, 3
		for i, sz in Y.Sizes do s -= sz.Weight; if s <= 0 then si = i break end end
		local mu = rollMut(luck)
		if not st.dex[pick.name] then
			st.dex[pick.name] = true; ev("dex", "new critter " .. pick.name .. " (" .. pick.c.Rarity .. ")")
			if SETB > 0 then
				local all = true
				for _, e in list do if not st.dex[e.name] then all = false end end
				if all then st.sets += 1; ev("big", "ISLAND SET " .. z .. " COMPLETE") end
			end
		end
		if RR[pick.c.BaseRarity or pick.c.Rarity] > st.bestRar then st.bestRar = RR[pick.c.BaseRarity or pick.c.Rarity]; if st.bestRar >= 4 then ev("big", "first " .. pick.c.Rarity .. "!") end end
		if si > st.bestSize and si >= 7 then st.bestSize = si; ev("big", "first " .. Y.Sizes[si].Name .. " critter") end
		if mu and mu.Rank > st.bestMut then st.bestMut = mu.Rank; if mu.Rank >= 5 then ev("mut", "best mutation yet: " .. mu.Name .. " (1 in " .. mu.OneIn .. ")") end end
		local mm = mu and mu.Mult or 1
		return E.CritterRate(z, pick.c.Rarity, Y.Sizes[si].Mult, mm), pick.c.BaseRarity or pick.c.Rarity -- (2026-12-22: tug by base tier)
	end
	local function spend()
		local budget = math.max(income(), 1) * 60 * (_G.MonthSpendMinutes or 3) -- a kid spends it all: _G.MonthSpendMinutes = math.huge
		local nx = E.Evolutions[st.evo + 1]
		if nx and st.tongue >= nx.Tongue then
			if st.coins >= nx.Coins then st.coins -= nx.Coins; st.evo += 1; ev("big", "EVOLVE " .. nx.Name) end
			return
		end
		local bought = true
		while bought do
			bought = false
			local c = {}
			if st.slots < E.Pond.Sizes[st.size].MaxSlots then table.insert(c, { E.SlotUpgradeCost(st.slots), function() st.slots += 2 end }) end
			local ns = E.Pond.Sizes[st.size + 1]
			if ns and st.slots >= E.Pond.Sizes[st.size].MaxSlots then table.insert(c, { ns.Cost, function() st.size += 1; ev("mid", "pond -> " .. ns.Name) end }) end
			if st.L < E.TONGUE_LEVELS then table.insert(c, { E.TongueLevelCost(st.L + 1), function() st.L += 1; if st.L % 5 == 1 then ev("mid", "tongue -> " .. E.TongueLevelName(st.L)); st.tierDay = st.tierDay or {}; table.insert(st.tierDay, st.curDay) end end }) end
			local nl = E.Lollipops[st.lolly + 1]
			if nl then table.insert(c, { nl.Cost, function() st.lolly += 1; ev("mid", "lollipop " .. nl.Name) end }) end
			table.sort(c, function(a, b) return a[1] < b[1] end)
			if c[1] and c[1][1] <= st.coins and c[1][1] <= budget then st.coins -= c[1][1]; c[1][2](); bought = true end
		end
	end
	local function giveContents(list)
		for _, l in list do
			if l.Kind == "IncomeCoins" then st.coins += math.max(l.Min or 0, income() * 60 * l.Minutes)
			elseif l.Kind == "Luck" then st.luckT += l.Seconds
			elseif l.Kind == "Lucky" then st.lucky = (st.lucky or 0) + l.N
			end
		end
	end

	local out, bugs, t = {}, 0, 0
	local lastZoneDay, lastBigDay = 0, 0
	for day = 1, 30 do
		today = {}
		st.curDay = day
		local z0 = zoneNow()
		-- coming back: offline coins
		if day > 1 then st.coins += income() * E.Pond.OFFLINE_SHARE * E.Pond.OFFLINE_CAP_HOURS * 3600 end
		-- daily pad
		st.streak = st.streak % #S.Daily + 1
		giveContents(S.Daily[st.streak].Contents)
		local mins = MIN[(day - 1) % 7 + 1]
		local dayEnd = t + mins * 60
		local dayStart = t
		-- v163h: like a kid with the Frogedex open, first spend REVISIT minutes on the oldest island whose set isn't done
		local hunt
		if SETB > 0 and (_G.MonthRevisit or 15) > 0 then
			for zz = 1, zoneNow() - 1 do
				local all = true
				for _, e in zoneCrit[zz] or {} do if not st.dex[e.name] then all = false end end
				if not all and zoneCrit[zz] then hunt = zz break end
			end
		end
		local huntEnd = dayStart + (_G.MonthRevisit or 15) * 60
		while t < dayEnd do
			local zBest = zoneNow()
			local z = if hunt and t < huntEnd then hunt else zBest
			if st.evo == 1 and st.tongue >= E.Evolutions[2].Tongue then st.evo = 2; ev("big", "EVOLVE Frog") end
			local g, tug = bugAvg(z)
			local dt = BUG_OVERHEAD + tug * E.TongueTug(st.L)
			st.tongue += g * E.BugGain(z) * E.Evolutions[st.evo].TongueMult
			bugs += 1
			if bugs % CRITTER_EVERY == 0 then
				local luck = E.Evolutions[st.evo].LuckMult * E.TongueLuck(st.L) * (if st.luckT > 0 then 2 else 1) * (1 + SETB * st.sets)
					* (if E.TongueAmountLuck then E.TongueAmountLuck(st.tongue) else 1)
				if (st.lucky or 0) > 0 then st.lucky -= 1; luck *= 3 end
				local rate, rar = catchCritter(z, luck)
				dt += CRITTER_OVERHEAD + (Y.TugByRarity[rar] or 5) * E.TongueTug(st.L)
				addCritter(rate)
			end
			-- gym time to go with it (TRAIN of all play time), licking the best lollipop for tongue + a few coins
			if st.lolly > 0 and TRAIN > 0 and E.LollipopTongue then
				local gd = dt * TRAIN / (1 - TRAIN)
				local licks = gd * E.LICKS_PER_SECOND
				st.tongue += licks * E.LollipopTongue(st.lolly) * E.Evolutions[st.evo].TongueMult * BUBBLE
				st.coins += licks * E.LollipopCoins(st.lolly)
				dt += gd
			end
			st.luckT = math.max(0, st.luckT - dt)
			st.coins += income() * dt
			t += dt
			local zn = zoneNow()
			if zn > zBest then ev("big", "NEW ISLAND " .. zn .. " " .. E.Zones[zn].Name) end
			spend()
		end
		-- quests (3) + quest tiers + playtime up to mins
		for _, k in { "Species", "Bugs", "Size" } do giveContents(S.QuestTaskRewards[k].Contents) end
		for _, q in S.QuestRewards do giveContents(q.Contents) end
		for _, p in S.Playtime do if p.Minutes <= mins then giveContents(p.Contents) end end
		spend()
		-- score the day
		local nBig, nMid, nDex, nMut = 0, 0, 0, 0
		local words = {}
		for _, e in today do
			if e[1] == "big" then nBig += 1 elseif e[1] == "mid" then nMid += 1 elseif e[1] == "dex" then nDex += 1 else nMut += 1 end
			if e[1] ~= "dex" then table.insert(words, e[2]) end
		end
		if nBig > 0 then lastBigDay = day end
		local mood = if nBig > 0 then "EXCITED" elseif nMid + nDex + nMut >= 4 then "happy" elseif nMid + nDex + nMut >= 2 then "ok" else "BORED"
		local dexN = 0; for _ in st.dex do dexN += 1 end
		table.insert(out, string.format("d%02d %2dm %-7s isl %2d %-14s | dex %3d (+%d) | %s", day, mins, mood, zoneNow(), E.Evolutions[st.evo].Name, dexN, nDex, table.concat(words, "; "):sub(1, 230)))
	end
	local dexTotal = 0; for _ in Y.Critters do dexTotal += 1 end
	table.insert(out, string.format("end: %.1f h played, tongue %s, coins %s, income %s/s, tongue lvl %d, lolly %d/%d, pond %s %d slots, dex %d critters total, island sets %d\ntongue tiers on days: %s", t / 3600, E.Short(st.tongue), E.Short(st.coins), E.Short(income()), st.L, st.lolly, #E.Lollipops, E.Pond.Sizes[st.size].Name, st.slots, dexTotal, st.sets, table.concat(st.tierDay or {}, " ")))
	return table.concat(out, "\n")
end
return M
