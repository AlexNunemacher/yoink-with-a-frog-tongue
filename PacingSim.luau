--[[
	PacingSim (ServerStorage, ModuleScript), session 35
	A rough simulator of an AVERAGE player, using the real numbers in EconomyConfig / YoinkConfig.
	Run from the Studio command bar:  print(require(game.ServerStorage.PacingSim).Run())
	Assumptions (tune here, not in the game):
	  - BUG_OVERHEAD s per bug besides the tug (walk, aim, tongue, short cinematic); tugs use the real Tug seconds,
	    shortened by the tongue level; Strength keeps up with the zone (factor 1).
	  - one critter every CRITTER_EVERY bugs (critter tug by rarity + CRITTER_OVERHEAD s reveal).
	  - plays in the best zone it has unlocked; keeps the best critters in the pond.
	  - spends coins: evolution first (saves for it once the tongue is there), then pond slots / pond size /
	    tongue levels / gym lollipops when one costs under SPEND_MINUTES of income.
	  - active play only (no offline earnings, no Robux, no quests or chests).
	Returns a text table of when each zone and evolution is reached.
]]
local RS = game:GetService("ReplicatedStorage")
-- fresh copies every run (require caches modules, and Studio keeps old ones between edits)
local function fresh(name)
	local c = RS[name]:Clone()
	c.Parent = RS
	local m = require(c)
	c:Destroy()
	return m
end
local Econ, Y

local Sim = {}
Sim.BUG_OVERHEAD = 3.0
Sim.CRITTER_EVERY = 6
Sim.CRITTER_OVERHEAD = 6
Sim.SPEND_MINUTES = 3

local function fmt(sec)
	local m = math.floor(sec / 60)
	if m < 60 then return m .. " min" end
	return string.format("%dh%02d", m // 60, m % 60)
end

function Sim.Run(maxHours: number?, patch: ((any, any) -> ())?)
	Econ, Y = fresh("EconomyConfig"), fresh("YoinkConfig")
	if patch then patch(Econ, Y) end -- try numbers without editing the game: Run(30, function(E, Y) E.Zones[3].Gate = 1500 end)
	-- bug averages per zone (v163c fix: zone-only bugs count only in their own zone, like YoinkService spawns them;
	-- before, every themed bug was averaged in everywhere, which made the average bug ~2.6x too rich)
	-- Golden Fly every FIRST_GOLDEN_FLY_BY bugs
	local n = Econ.FIRST_GOLDEN_FLY_BY
	local zoneAvg = {}
	local function bugAvg(z)
		if zoneAvg[z] then return zoneAvg[z][1], zoneAvg[z][2] end
		local tw, tg, tt = 0, 0, 0
		for name, b in Y.Bugs do
			if b.Weight > 0 and (not b.Zone or b.Zone == z) then tw += b.Weight; tg += b.Weight * b.Gain; tt += b.Weight * b.Tug end
		end
		zoneAvg[z] = { ((n - 1) * tg / tw + Y.Bugs.GoldenFly.Gain) / n, tt / tw }
		return zoneAvg[z][1], zoneAvg[z][2]
	end
	local avgGain, avgTug = bugAvg(1)
	-- critter averages per zone: list of (weight, rarity)
	local zoneCrit = {}
	for _, c in Y.Critters do
		zoneCrit[c.Zone] = zoneCrit[c.Zone] or {}
		table.insert(zoneCrit[c.Zone], c)
	end
	local sizeW = 0
	for _, s in Y.Sizes or {} do sizeW += s.Weight end
	local rng = Random.new(7)
	local function rollCritter(z)
		local list, tot = zoneCrit[z], 0
		for _, c in list do tot += c.Weight end
		local r = rng:NextNumber() * tot
		local pick = list[1]
		for _, c in list do r -= c.Weight; if r <= 0 then pick = c break end end
		local size = 1
		if Y.Sizes then
			local s = rng:NextNumber() * sizeW
			for _, sz in Y.Sizes do s -= sz.Weight; if s <= 0 then size = sz.Mult break end end
		end
		return Econ.CritterRate(z, pick.Rarity, size, Econ.Pond.MUTATION_AVG_BONUS), pick.Rarity
	end

	local st = { t = 0, tongue = 0, coins = 0, evo = 1, slots = Econ.Pond.START_SLOTS, size = 1, L = 0, pond = {}, lolly = 0 }
	local events, seen = {}, {}
	local function mark(key, text) if not seen[key] then seen[key] = true; table.insert(events, { st.t, text }) end end
	local function zoneNow()
		local z = 1
		for i, zz in Econ.Zones do if st.tongue >= zz.Gate then z = i end end
		return z
	end
	local function income()
		local s = 0
		for _, r in st.pond do s += r end
		return s * Econ.Evolutions[st.evo].CoinMult
	end
	local function addCritter(rate)
		table.insert(st.pond, rate)
		table.sort(st.pond, function(a, b) return a > b end)
		local cap = math.min(st.slots, Econ.Pond.Sizes[st.size].MaxSlots)
		while #st.pond > cap do
			local r = table.remove(st.pond)
			st.coins += r * Econ.Pond.SELL_SECONDS -- sold
		end
	end
	local function spend()
		local inc = math.max(income(), 1)
		local budget = inc * 60 * Sim.SPEND_MINUTES
		local nextEvo = Econ.Evolutions[st.evo + 1]
		if nextEvo then
			if st.tongue >= nextEvo.Tongue then
				if st.coins >= nextEvo.Coins then
					st.coins -= nextEvo.Coins; st.evo += 1
					mark("evo" .. st.evo, "EVOLVE: " .. nextEvo.Name)
				end
				return -- save up for it
			end
		end
		local bought = true
		while bought do
			bought = false
			local cands = {}
			if st.slots < Econ.Pond.Sizes[st.size].MaxSlots then table.insert(cands, { Econ.SlotUpgradeCost(st.slots), function() st.slots += Econ.Pond.SLOTS_PER_UPGRADE end }) end
			local ns = Econ.Pond.Sizes[st.size + 1]
			if ns and st.slots >= Econ.Pond.Sizes[st.size].MaxSlots then table.insert(cands, { ns.Cost, function() st.size += 1 end }) end
			if st.L < Econ.TONGUE_LEVELS then table.insert(cands, { Econ.TongueLevelCost(st.L + 1), function() st.L += 1 end }) end
			table.sort(cands, function(a, b) return a[1] < b[1] end)
			local c = cands[1]
			if c and c[1] <= st.coins and c[1] <= budget then st.coins -= c[1]; c[2](); bought = true end
		end
	end

	local limit = (maxHours or 60) * 3600
	local bugs = 0
	-- v163b: "beaten" = the last island open AND the last evolution (was: the last evolution only)
	while st.t < limit and not (st.evo >= #Econ.Evolutions and zoneNow() >= #Econ.Zones) do
		local z = zoneNow()
		if z > 1 then mark("zone" .. z, "Zone " .. z .. " " .. Econ.Zones[z].Name) end
		if st.evo == 1 and st.tongue >= Econ.Evolutions[2].Tongue then st.evo = 2; mark("evo2", "EVOLVE: Frog (free)") end
		-- one bug
		avgGain, avgTug = bugAvg(z)
		local dt = Sim.BUG_OVERHEAD + avgTug * Econ.TongueTug(st.L)
		local gain = avgGain * Econ.BugGain(z) * Econ.Evolutions[st.evo].TongueMult
		st.tongue += gain
		bugs += 1
		-- a critter now and then
		if bugs % Sim.CRITTER_EVERY == 0 then
			local rate, rarity = rollCritter(z)
			dt += Sim.CRITTER_OVERHEAD + (Y.TugByRarity[rarity] or 5) * Econ.TongueTug(st.L)
			addCritter(rate)
		end
		st.coins += income() * dt
		st.t += dt
		spend()
	end
	do -- the loop ends as soon as the last island opens: still log it
		local zf = zoneNow()
		if zf > 1 then mark("zone" .. zf, "Zone " .. zf .. " " .. Econ.Zones[zf].Name) end
	end
	Sim.LastEvents = events -- {seconds, text} list, for tuning scripts
	local out = { string.format("avg bug: %.2f tongue, %.2f s tug", avgGain, avgTug) }
	for _, e in events do table.insert(out, string.format("%8s  %s", fmt(e[1]), e[2])) end
	table.insert(out, string.format("end %s: tongue %s, coins %s, income %s/s, tongue lvl %d, slots %d", fmt(st.t), Econ.Short(st.tongue), Econ.Short(st.coins), Econ.Short(income()), st.L, st.slots))
	return table.concat(out, "\n")
end

return Sim
