--[[
	ShopService (ServerScriptService.Services.ShopService, ModuleScript)
	Phase 9: Robux purchases. Everything a player can buy is in ReplicatedStorage.ShopConfig.

	  Buy (RemoteFunction) client -> server: (key) -> ok, message
	    key = a product key (ShopConfig.Products) or a pass key (ShopConfig.Passes).
	    The server checks it's allowed (owned already? offer still running?), then opens Roblox's own
	    buy window. With Id = 0: Studio gives it as a free TEST purchase; a live game says "Coming soon!".
	  ShopFx (RemoteEvent) server -> client: (key, lines) after a purchase is given (the client shows it)

	Developer products go through MarketplaceService.ProcessReceipt:
	  - every line is given first, then the receipt id goes in data.Receipts, all in one DataService.Transaction
	    (an error undoes the lot and records nothing: NotProcessedYet, the retry gives it all), so a retry
	    never gives twice
	  - the data is saved right away (DataService.SaveNow) before telling Roblox it's done
	Gamepasses: checked on join (UserOwnsGamePassAsync) and after buying; saved in data.Gamepasses,
	which bundles also fill (the Big Frog Bundle gives x2 Coins).
	Tongue skin: player attribute TongueSkin ("Golden" > "Rainbow" > ""), read by YoinkClient.
]]
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shop = require(ReplicatedStorage:WaitForChild("ShopConfig"))
local Econ = require(ReplicatedStorage:WaitForChild("EconomyConfig"))
local Config = require(ReplicatedStorage:WaitForChild("YoinkConfig"))

-- 2026-12-17: AnalyticsService (Robux shop funnel; coin reasons go through DataService.Update's 3rd argument)
local Analytics
do
	local m = script.Parent:FindFirstChild("Analytics")
	local ok, a = pcall(function() return m and require(m) end)
	Analytics = if ok then a else nil
end
local function funnel(player, step: number, key: string, onlyIfOpen: boolean?)
	if Analytics then pcall(Analytics.ShopStep, player, step, key, onlyIfOpen) end
end

local ShopService = {}
local DataService, remotes, YoinkService
local rng = Random.new()
local MAX_RECEIPTS = 50

local byProductId, byPassId = {}, {}
for key, p in Shop.Products do if p.Id > 0 then byProductId[p.Id] = key end end
for key, p in Shop.Passes do if p.Id > 0 then byPassId[p.Id] = key end end

local function notice(player, text)
	if remotes:FindFirstChild("Notice") then remotes.Notice:FireClient(player, text) end
end

---------------------------------------------------------------- opening jars
-- the best zone you've opened that has critters
local function bestZone(d): number
	local best = 1
	for i, z in Econ.Zones do
		if (d.Tongue or 0) >= z.Gate then
			for _, c in Config.Critters do
				if c.Zone == i then best = i; break end
			end
		end
	end
	return best
end
ShopService.BestZone = bestZone

local function pick(list) -- { { value, percent }, ... }
	local total = 0
	for _, e in list do total += e[2] end
	local r = rng:NextNumber() * total
	for _, e in list do
		r -= e[2]
		if r <= 0 then return e[1] end
	end
	return list[#list][1]
end

local function openJar(player, jarKey: string)
	local jar = Shop.Jars[jarKey]
	local d = DataService.Get(player)
	local zone = bestZone(d)
	local rarity = pick(jar.Odds)
	local options = {}
	for name, c in Config.Critters do
		if c.Zone == zone and (c.BaseRarity or c.Rarity) == rarity then table.insert(options, name) end -- 2026-12-22: jar odds are base tiers
	end
	if #options == 0 then
		for name, c in Config.Critters do if c.Zone == zone then table.insert(options, name) end end
	end
	local kind = options[rng:NextInteger(1, #options)]
	local c = YoinkService.MakeCritter(player, kind, zone, jar.Mutation)
	-- jar critters always fit: they go in your Inventory even when it's full (paid for). 2026-12-15: was your belly
	local wasNew = false
	DataService.Update(player, function(dd)
		dd.Inventory = dd.Inventory or {}
		table.insert(dd.Inventory, c)
		wasNew = not dd.Frogedex[kind]
		dd.Frogedex[kind] = true
	end)
	YoinkService.DexSetCheck(player, kind, wasNew) -- v163h: a jar critter can finish an island set too
	return (c.Mutation and (c.Mutation .. " ") or "") .. c.Rarity .. " " .. c.Name .. " " .. (c.Emoji or "")
end

---------------------------------------------------------------- giving things
local function setSkin(player, d)
	local skin = if d.Skin ~= "" then d.Skin elseif Shop.HasPass(d, "RainbowTongue") then "Rainbow" else ""
	if player:GetAttribute("TongueSkin") ~= skin then player:SetAttribute("TongueSkin", skin) end
	local frog = d.FrogSkin or ""
	if player:GetAttribute("FrogSkin") ~= frog then player:SetAttribute("FrogSkin", frog) end
end

-- Frog skins (session 33, reworked session 34): your avatar keeps its own body colours and clothes. A skin adds a
-- frog hood in the skin's colour on top of the head, two big frog eyes on it, and spots on the hood for spotty skins.
-- Everything is undone when you go back to "Your Avatar".
local FROG_TAG = "FrogSkinParts"
local function frogPart(parent, name, size, color, weldTo, offset, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
	p.CFrame = weldTo.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = weldTo, p
	w.Parent = p
	p.Parent = parent
	return p
end
local function dressFrog(player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not (char and head) then return end
	local name = player:GetAttribute("FrogSkin") or ""
	local s = if name ~= "" then Shop.FrogSkin(name) else nil
	if s and s.Name == "None" then s = nil end
	local old = char:FindFirstChild(FROG_TAG)
	if old then old:Destroy() end
	-- undo the old (session 33) body paint and hidden clothes, if this character still has them
	for _, p in char:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("FrogOrigColor") ~= nil then
			p.Color = p:GetAttribute("FrogOrigColor")
			p.Material = Enum.Material[p:GetAttribute("FrogOrigMaterial")] or Enum.Material.Plastic
			p:SetAttribute("FrogOrigColor", nil)
			p:SetAttribute("FrogOrigMaterial", nil)
		end
	end
	local hidden = char:FindFirstChild("FrogHiddenClothes")
	if hidden then
		for _, c in hidden:GetChildren() do c.Parent = char end
		hidden:Destroy()
	end
	if not s then return end
	-- the frog bits
	local f = Instance.new("Folder")
	f.Name = FROG_TAG
	local hs = head.Size
	local glow = if s.Neon then Enum.Material.Neon else nil
	local hood = frogPart(f, "FrogHood", Vector3.new(hs.X * 1.18, hs.Y * 0.62, hs.Z * 1.18), s.Color, head, CFrame.new(0, hs.Y * 0.36, 0.03))
	frogPart(f, "FrogHoodRim", Vector3.new(hs.X * 1.22, hs.Y * 0.16, hs.Z * 1.22), s.Belly or s.Color:Lerp(Color3.new(1, 1, 1), 0.3), head, CFrame.new(0, hs.Y * 0.12, 0.03))
	local eye = math.max(hs.X, hs.Z) * 0.5
	for _, side in { -1, 1 } do
		local ball = frogPart(f, "FrogEye", Vector3.one * eye, s.Color, hood, CFrame.new(side * hs.X * 0.3, hs.Y * 0.28, -hs.Z * 0.08))
		local white = frogPart(f, "EyeWhite", Vector3.one * eye * 0.72, s.Eye or Color3.fromRGB(255, 255, 255), ball, CFrame.new(0, eye * 0.08, -eye * 0.22), glow)
		frogPart(f, "Pupil", Vector3.one * eye * 0.36, Color3.fromRGB(25, 20, 20), white, CFrame.new(0, 0, -eye * 0.2))
		frogPart(f, "Shine", Vector3.one * eye * 0.12, Color3.fromRGB(255, 255, 255), white, CFrame.new(side * -eye * 0.08, eye * 0.1, -eye * 0.32), Enum.Material.Neon)
	end
	if s.Spots then
		local rng = Random.new(#s.Name * 31)
		for i = 1, 6 do
			local a = (i / 6) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local r = hs.X * rng:NextNumber(0.16, 0.24)
			local spot = frogPart(f, "Spot", Vector3.new(r, r, r * 0.4), s.Spots, hood,
				CFrame.Angles(0, a, 0) * CFrame.new(0, hs.Y * 0.06, hs.Z * 0.56) * CFrame.Angles(math.rad(-25), 0, 0), glow)
			spot.Name = "Spot"
		end
	end
	f.Parent = char
end

-- why: where it came from, for Analytics' coin events ("Daily", { "RobuxPack", key }, ...)
local function giveLine(player, line, lines, why)
	if line.Kind == "Pass" then
		DataService.Update(player, function(d) d.Gamepasses[line.Pass] = true end)
		table.insert(lines, "✅ " .. Shop.Passes[line.Pass].Name .. " (forever!)")
	elseif line.Kind == "Lucky" then
		DataService.Update(player, function(d) d.Items.LuckyYoinks = (d.Items.LuckyYoinks or 0) + line.N end)
		table.insert(lines, "🍀 +" .. line.N .. " Lucky Yoink" .. (if line.N > 1 then "s" else ""))
	elseif line.Kind == "Jar" then
		for _ = 1, line.N do table.insert(lines, "🫙 " .. openJar(player, line.Jar)) end
	elseif line.Kind == "CoinPack" then
		local coins = Econ.CoinPackAmount(Econ.Shop.CoinPacks[line.Pack], Econ.Income(DataService.Get(player)))
		DataService.Update(player, function(d) d.Coins += coins end, why)
		table.insert(lines, "💰 +" .. Econ.Short(coins) .. " coins")
	elseif line.Kind == "StrengthPack" then -- v161c; 2026-12-15: Strength removed, these packs (hidden) give tongue
		local n = Shop.PackAmount(line, DataService.Get(player))
		DataService.Update(player, function(d) d.Tongue = (d.Tongue or 0) + n end)
		table.insert(lines, "👅 +" .. Econ.Short(n) .. " tongue")
	elseif line.Kind == "TonguePack" then -- v161c
		local n = Shop.PackAmount(line, DataService.Get(player))
		DataService.Update(player, function(d) d.Tongue = (d.Tongue or 0) + n end)
		table.insert(lines, "👅 +" .. Econ.Short(n) .. " tongue")
	elseif line.Kind == "Lollipop" then
		local lolly = Econ.Lollipops[line.Index]
		DataService.Update(player, function(d)
			d.Lollipops = math.max(d.Lollipops or 0, line.Index)
			if d.Tutorial == 4 then d.Tutorial = 5; d.TutorialProgress = 0 end -- "BUY A LOLLIPOP!" counts
		end)
		table.insert(lines, "🍭 " .. lolly.Name .. ": +" .. Econ.Short(lolly.Power) .. " 👅 per lick")
	elseif line.Kind == "Luck" then
		YoinkService.Extend(player, "luck", line.Seconds)
		table.insert(lines, "🍀 x2 Luck for " .. math.floor(line.Seconds / 60) .. " minutes")
	elseif line.Kind == "Swarm" then
		YoinkService.AddSwarm(player, line.Seconds) -- 2026-12-22: saved, it comes with its buyer after a rejoin
		for _, plr in Players:GetPlayers() do
			notice(plr, "🦟 " .. player.DisplayName .. " started a FLY SWARM! x2 tongue from bugs for everyone!")
		end
		table.insert(lines, "🦟 Fly Swarm: x2 tongue for the whole server (" .. math.floor(line.Seconds / 60) .. " min)")
	elseif line.Kind == "IncomeCoins" then
		local coins = math.max(line.Min or 0, math.floor(Econ.Income(DataService.Get(player)) * 60 * line.Minutes))
		DataService.Update(player, function(d) d.Coins += coins end, why)
		table.insert(lines, "💰 +" .. Econ.Short(coins) .. " coins")
	elseif line.Kind == "Skin" then
		DataService.Update(player, function(d)
			d.Skin = line.Skin
			d.OwnedSkins = d.OwnedSkins or {}
			d.OwnedSkins[line.Skin] = true
			if line.Skin == "Golden" then -- the Golden tongue comes with the Golden Frog skin (session 33)
				d.OwnedFrogSkins = d.OwnedFrogSkins or {}
				d.OwnedFrogSkins.Golden = true
			end
		end)
		table.insert(lines, "✨ " .. line.Skin .. " Tongue skin")
	end
end

local function recordReceipt(d, receiptId: string?)
	if receiptId then
		table.insert(d.Receipts, receiptId)
		while #d.Receipts > MAX_RECEIPTS do table.remove(d.Receipts, 1) end
	end
end

-- give a product: returns the lines to show. 2026-12-17 (Breaker playtest #4): every line is given FIRST and the
-- receipt id is recorded LAST, all inside one DataService.Transaction: if any line errors, everything it gave is
-- undone and the receipt is not recorded (the error is raised again -> processReceipt says NotProcessedYet and
-- Roblox's retry gives the whole product). Was: receipt saved first, so a retry after a half-given product said
-- "done" with items missing.
local function grant(player, key: string, receiptId: string?)
	local p = Shop.Products[key]
	local lines = {}
	local ok, err = DataService.Transaction(player, function()
		for _, line in p.Contents do giveLine(player, line, lines, { "RobuxPack", key }) end
		DataService.Update(player, function(d)
			d.Purchases[key] = (d.Purchases[key] or 0) + 1
			recordReceipt(d, receiptId)
		end)
	end)
	if not ok then error(err, 0) end
	funnel(player, 4, key, true)
	setSkin(player, DataService.Get(player))
	remotes.ShopFx:FireClient(player, key, lines)
	return lines
end
-- GIFT (Phase 9): the buyer picked another player in this server (Remotes.GiftTarget) before buying.
-- The receipt is saved on the BUYER (no double gifts); the items go to the friend.
local pendingGift = {} -- buyer -> { target = Player, until = os.clock() deadline }
local function giftTargetOf(buyer)
	local g = pendingGift[buyer]
	if g and g.target.Parent and os.clock() < g.untilT and DataService.Get(g.target) then return g.target end
	return nil
end
local function grantGift(buyer, target, key: string, receiptId: string?)
	local p = Shop.Products[key]
	-- 2026-12-17: the friend gets every line first (all or nothing), then the receipt goes on the buyer
	local lines = {}
	local ok, err = DataService.Transaction(target, function()
		for _, line in p.Contents do giveLine(target, line, lines, { "RobuxPack", key }) end
	end)
	if not ok then error(err, 0) end
	DataService.Update(buyer, function(d) recordReceipt(d, receiptId) end)
	funnel(buyer, 4, key, true)
	setSkin(target, DataService.Get(target))
	table.insert(lines, 1, "🎁 A gift from " .. buyer.DisplayName .. "!")
	remotes.ShopFx:FireClient(target, key, lines)
	notice(buyer, "🎁 You gifted " .. p.Name .. " to " .. target.DisplayName .. "!")
	pendingGift[buyer] = nil
	return lines
end
ShopService.GiftTargetOf = giftTargetOf

local function givePass(player, key: string)
	DataService.Update(player, function(d) d.Gamepasses[key] = true end)
	if not DataService.IsMemoryMode() then task.spawn(DataService.SaveNow, player) end -- 2026-12-22: saved at once, like products
	funnel(player, 4, key, true)
	setSkin(player, DataService.Get(player))
	remotes.ShopFx:FireClient(player, key, { "✅ " .. Shop.Passes[key].Name .. " (forever!)" })
end

---------------------------------------------------------------- buying
-- 2026-12-17 (Robux audit): paid random items (jars, Lucky Yoinks, luck boosts, bundles holding them, the x2 Luck pass)
-- are not sold where the law restricts them (PolicyService.ArePaidRandomItemsRestricted), checked here on the server.
local PolicyService = game:GetService("PolicyService")
local randomRestricted = {} -- player -> true / false, asked once per visit
local function isRandomRestricted(player): boolean
	if randomRestricted[player] ~= nil then return randomRestricted[player] end
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	if not ok or type(info) ~= "table" then return true end -- unknown: don't sell it, ask again next time
	local restricted = info.ArePaidRandomItemsRestricted == true
	if player.Parent then randomRestricted[player] = restricted end
	return restricted
end
local function isRandomItem(key: string): boolean
	if key == "x2Luck" then return true end
	local p = Shop.Products[key]
	for _, line in (p and p.Contents or {}) do
		if line.Kind == "Jar" or line.Kind == "Lucky" or line.Kind == "Luck" or (line.Kind == "Pass" and line.Pass == "x2Luck") then
			return true
		end
	end
	return false
end
ShopService.IsRandomItem = isRandomItem

local lastBuy = {}
local function onBuy(player, key)
	if type(key) ~= "string" then return false, "" end
	local t = os.clock()
	if t - (lastBuy[player] or 0) < 0.6 then return false, "" end
	lastBuy[player] = t
	local d = DataService.Get(player)
	if not d then return false, "Still loading..." end
	local pass, product = Shop.Passes[key], Shop.Products[key]
	if not (pass or product) then return false, "" end
	funnel(player, 2, key)
	if isRandomItem(key) and isRandomRestricted(player) then return false, "Sorry, this one isn't sold in your country." end
	local giftTo = giftTargetOf(player)
	if giftTo and (pass or product.Once) then
		return false, "That one can't be gifted. Pick a jar, Lucky Yoinks or coins!"
	end
	if pass then
		if Shop.HasPass(d, key) then return false, "You already own this!" end
		if pass.OffSale then return false, "That one isn't sold any more." end -- 2026-12-15: Big Belly (belly removed)
		if pass.Id > 0 then
			MarketplaceService:PromptGamePassPurchase(player, pass.Id)
			funnel(player, 3, key)
			return true, "prompt"
		end
	else
		if product.OffSale then return false, "That one isn't sold any more." end -- 2026-12-16: the old crate products
		if product.Once then
			if d.Purchases[key] then return false, "You already got this one!" end
			if Shop.Featured(d, os.time()) ~= key then return false, "This offer isn't available right now." end
		end
		if product.Id > 0 then
			MarketplaceService:PromptProductPurchase(player, product.Id)
			funnel(player, 3, key)
			return true, "prompt"
		end
	end
	if RunService:IsStudio() then
		if giftTo then
			grantGift(player, giftTo, key, nil)
			return true, "TEST gift in Studio (no Robux): " .. product.Name .. " to " .. giftTo.DisplayName
		end
		if pass then givePass(player, key) else grant(player, key, nil) end
		return true, "TEST purchase in Studio (no Robux): " .. (pass or product).Name
	end
	return false, "Coming soon!"
end

local function processReceipt(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local d = DataService.WaitFor(player)
	if not d then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local key = byProductId[info.ProductId]
	if not key then
		warn("[ShopService] unknown product id " .. tostring(info.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- 2026-12-17 (Robux audit): no save in memory mode or on a Studio /newplayer profile (it would never say done)
	local noSave = DataService.IsMemoryMode() or DataService.IsFresh(player)
	if table.find(d.Receipts, info.PurchaseId) then
		-- a retry of one already given: say done only once it is saved (the last SaveNow may have failed)
		if noSave or DataService.SaveNow(player) then return Enum.ProductPurchaseDecision.PurchaseGranted end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local giftTo = giftTargetOf(player)
	local ok, err
	if giftTo and not Shop.Products[key].Once then
		ok, err = pcall(grantGift, player, giftTo, key, info.PurchaseId)
		if ok and not DataService.IsMemoryMode() and not DataService.IsFresh(giftTo) then DataService.SaveNow(giftTo) end
	else
		ok, err = pcall(grant, player, key, info.PurchaseId)
	end
	if not ok then
		warn("[ShopService] granting " .. key .. " failed: " .. tostring(err))
		-- grant / grantGift undo everything they gave on an error and record the receipt last (Transaction), so this only
		-- makes sure the id is not kept: Roblox's retry then gives the whole product again (Robux audit + network fix)
		DataService.Update(player, function(dd)
			local i = table.find(dd.Receipts, info.PurchaseId)
			if i then table.remove(dd.Receipts, i) end
		end)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not noSave and not DataService.SaveNow(player) then
		-- given in this server already; Roblox will retry later and the saved receipt id stops a second gift
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function checkPasses(player)
	local d = DataService.WaitFor(player)
	if not d then return end
	for key, pass in Shop.Passes do
		if pass.Id > 0 and not d.Gamepasses[key] then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
			if ok and owns then DataService.Update(player, function(dd) dd.Gamepasses[key] = true end) end
		end
	end
	setSkin(player, DataService.Get(player) or d)
end

---------------------------------------------------------------- start
function ShopService.Start(services, remoteFolder)
	DataService = services.DataService
	remotes = remoteFolder
	YoinkService = require(ServerScriptService.Services:WaitForChild("YoinkService"))
	remotes:WaitForChild("Buy").OnServerInvoke = onBuy
	if Analytics then pcall(Analytics.Start, remotes) end -- Remotes.ShopFunnel, minute sums, Studio counts

	-- Daily Lily Pads (MenuDaily, DailyClient): claim today's pad
	local dailyRemote = remotes:FindFirstChild("ClaimDaily") or Instance.new("RemoteFunction")
	dailyRemote.Name = "ClaimDaily"
	dailyRemote.Parent = remotes
	local lastDaily = {}
	dailyRemote.OnServerInvoke = function(player)
		local t = os.clock()
		if t - (lastDaily[player] or 0) < 1 then return false, "" end
		lastDaily[player] = t
		local d = DataService.Get(player)
		if not d then return false, "Still loading..." end
		local now = os.time()
		local last = d.Daily.LastClaim or 0
		if now - last < Shop.DAILY_COOLDOWN then return false, "Come back when the timer runs out! 🌸" end
		local streak = if last > 0 and now - last <= Shop.DAILY_RESET then (d.Daily.Streak or 0) else 0
		local day = streak % #Shop.Daily + 1
		DataService.Update(player, function(dd)
			dd.Daily.Streak = streak + 1
			dd.Daily.LastClaim = now
		end)
		local lines = {}
		for _, line in (Shop.DailyPad(streak)).Contents do giveLine(player, line, lines, { "Daily", "Daily " .. day }) end -- v163h: grows every week
		setSkin(player, DataService.Get(player))
		remotes.ShopFx:FireClient(player, "Daily", lines)
		return true, day
	end

	-- session 33: Daily Quests (MenuQuests, QuestsClient) + Playtime rewards (MenuDaily, DailyClient)
	local rarityRank, sizeRank = {}, {}
	for i, r in Config.RARITY_ORDER do rarityRank[r] = i end
	for i, s in Config.Sizes do sizeRank[s.Name] = i end
	local function today() return math.floor(os.time() / 86400) end
	local function makeQuests(d, day)
		-- 2026-12-17 playtest: a brand-new frog's first list is ShopConfig.FirstDayQuests (Bugs / Pond / Licks, ~10 min)
		if (d.Quests == nil or (d.Quests.Day or 0) == 0) and Shop.FirstDayQuests then
			local first = {}
			for _, q in Shop.FirstDayQuests do table.insert(first, { Kind = q.Kind, Arg = q.Arg, Goal = q.Goal, Have = 0, First = true }) end
			return first
		end
		local r = Random.new(day * 7919 + (d.FirstJoin or 0) % 100003)
		local zone = bestZone(d)
		local list = {}
		local species = {}
		for name, c in Config.Critters do
			local base = c.BaseRarity or c.Rarity
			if c.Zone == zone and (base == "Common" or base == "Uncommon") then table.insert(species, name) end
		end
		table.sort(species)
		if #species > 0 then
			table.insert(list, { Kind = "Species", Arg = species[r:NextInteger(1, #species)], Zone = zone, Goal = r:NextInteger(3, 6), Have = 0 })
		end
		local rar = if zone >= 4 then "Epic" else "Rare"
		-- 2026-12-22: named by the island's tier names (a Jungle Epic shows as Legendary), same critters as before
		local goal = if rar == "Epic" then r:NextInteger(2, 3) else r:NextInteger(3, 5)
		table.insert(list, { Kind = "Rarity", Arg = Config.ShiftRarity and Config.ShiftRarity(rar, zone) or rar, Goal = goal, Have = 0 })
		if r:NextNumber() < 0.5 then
			table.insert(list, { Kind = "Size", Arg = "Big", Goal = r:NextInteger(2, 4), Have = 0 })
		else
			table.insert(list, { Kind = "Bugs", Goal = r:NextInteger(2, 6) * 25, Have = 0 })
		end
		return list
	end
	local playJoin, playBase = {}, {}
	-- new day: fresh quests and playtime (call inside DataService.Update)
	local function rollDay(player, d)
		local day = today()
		d.Quests = d.Quests or {}
		if d.Quests.Day ~= day or not d.Quests.List or #d.Quests.List == 0 then
			d.Quests.List = makeQuests(d, day) -- (before Day is set: makeQuests spots a brand-new frog by Day == 0)
			d.Quests.Day = day
			d.Quests.Claimed = {}
		end
		d.Playtime = d.Playtime or {}
		if d.Playtime.Day ~= day then
			d.Playtime.Day = day
			d.Playtime.Secs = 0
			d.Playtime.Claimed = {}
			playBase[player] = 0
			playJoin[player] = os.time()
		end
		local secs = (playBase[player] or d.Playtime.Secs or 0) + (os.time() - (playJoin[player] or os.time()))
		d.Playtime.Secs = secs
		d.Playtime.Start = os.time() - secs -- the client counts up from this
	end
	local function startPlaytime(player)
		-- DataService may not know the player yet (its PlayerAdded can run after this one): wait for the data
		local d
		for _ = 1, 60 do
			d = DataService.Get(player) or DataService.WaitFor(player)
			if d or not player.Parent then break end
			task.wait(0.5)
		end
		if not d or not player.Parent then return end
		playBase[player] = if d.Playtime and d.Playtime.Day == today() then (d.Playtime.Secs or 0) else 0
		playJoin[player] = os.time()
		DataService.Update(player, function(dd) rollDay(player, dd) end)
	end
	Players.PlayerAdded:Connect(startPlaytime)
	for _, plr in Players:GetPlayers() do task.spawn(startPlaytime, plr) end
	Players.PlayerRemoving:Connect(function(plr)
		if playJoin[plr] and DataService.Get(plr) then
			pcall(DataService.Update, plr, function(dd) rollDay(plr, dd) end)
		end
		playJoin[plr], playBase[plr] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for plr in playJoin do
				if plr.Parent and DataService.Get(plr) then DataService.Update(plr, function(dd) rollDay(plr, dd) end) end
			end
		end
	end)

	-- session 35: each finished quest pays its own reward once (Shop.QuestTaskRewards by kind; q.Paid marks it)
	local function payQuests(player)
		local due = {}
		DataService.Update(player, function(d)
			if not (d.Quests and d.Quests.List) or d.Quests.Day ~= today() then return end
			for _, q in d.Quests.List do
				-- 2026-12-17: the first day's list (First = true) pays fixed coins, not minutes of income (ShopConfig)
				local rw = if Shop.QuestTaskReward then Shop.QuestTaskReward(q) else Shop.QuestTaskRewards[q.Kind]
				if q.Have >= q.Goal and not q.Paid and rw then
					q.Paid = true
					table.insert(due, rw)
				end
			end
		end)
		if #due == 0 then return end
		local lines = {}
		for _, reward in due do
			for _, line in reward.Contents do giveLine(player, line, lines, "Quest") end
		end
		-- 2026-12-15 UI audit: one reward banner titled "Quest Complete!" (was the "Daily Reward" box + a second
		-- yellow text banner repeating the same rewards)
		remotes.ShopFx:FireClient(player, "QuestTask", lines)
	end
	-- quests finished before per-quest rewards existed get paid once the save is loaded
	local function payLater(plr)
		for _ = 1, 30 do
			if not plr.Parent then return end
			if DataService.Get(plr) then task.wait(3); if plr.Parent then payQuests(plr) end return end
			task.wait(1)
		end
	end
	Players.PlayerAdded:Connect(payLater)
	for _, plr in Players:GetPlayers() do task.spawn(payLater, plr) end

	-- progress: YoinkService fires ServerStorage.QuestProgress (player, "Critter", catch) / (player, "Bug")
	local ServerStorage = game:GetService("ServerStorage")
	local progress = ServerStorage:FindFirstChild("QuestProgress") or Instance.new("BindableEvent")
	progress.Name = "QuestProgress"
	progress.Parent = ServerStorage
	progress.Event:Connect(function(player, kind, info)
		if not (player and player.Parent and DataService.Get(player)) then return end
		local finished = {}
		DataService.Update(player, function(d)
			rollDay(player, d)
			for _, q in d.Quests.List do
				if q.Have >= q.Goal then continue end
				local hit = false
				if q.Kind == "Pond" then
					-- 2026-12-17 day-1 quest: critters in your pond right now (any event re-counts it)
					local n = 0
					for _ in (d.Pond and d.Pond.Critters) or {} do n += 1 end
					if n > q.Have then
						q.Have = math.min(q.Goal, n)
						if q.Have >= q.Goal then table.insert(finished, q) end
					end
					continue
				end
				if kind == "Bug" then
					hit = q.Kind == "Bugs"
				elseif kind == "Lick" then
					hit = q.Kind == "Licks" -- TrainingService fires (player, "Lick") on each active lick while a Licks quest is open
				elseif kind == "Critter" and info then
					if q.Kind == "Critters" then hit = true
					elseif q.Kind == "Species" then hit = info.Kind == q.Arg or info.Name == q.Arg
					elseif q.Kind == "Rarity" then hit = (rarityRank[info.Rarity] or 0) >= (rarityRank[q.Arg] or 99)
					elseif q.Kind == "Size" then hit = (sizeRank[info.Size] or 0) >= (sizeRank[q.Arg] or 99) end
				end
				if hit then
					q.Have = math.min(q.Goal, q.Have + 1)
					if q.Have >= q.Goal then table.insert(finished, q) end
				end
			end
		end)
		if #finished > 0 then payQuests(player) end
	end)

	local lastQuest = {}
	local questRemote = remotes:FindFirstChild("ClaimQuest") or Instance.new("RemoteFunction")
	questRemote.Name = "ClaimQuest"
	questRemote.Parent = remotes
	-- ("Quest", tier) claims Daily Quest reward tier 1-3; ("Play", i) claims playtime reward i
	questRemote.OnServerInvoke = function(player, what, i)
		local t = os.clock()
		if t - (lastQuest[player] or 0) < 0.5 or type(i) ~= "number" then return false, "" end
		lastQuest[player] = t
		local d = DataService.Get(player)
		if not d then return false, "Still loading..." end
		local reward, msg
		DataService.Update(player, function(dd)
			rollDay(player, dd)
			local key = tostring(i)
			if what == "Quest" then
				local firstDay = dd.Quests.List and dd.Quests.List[1] and dd.Quests.List[1].First
				reward = (firstDay and Shop.FirstDayQuestChests and Shop.FirstDayQuestChests[i]) or Shop.QuestRewards[i]
				if not reward then return end
				local done = 0
				for _, q in dd.Quests.List do if q.Have >= q.Goal then done += 1 end end
				if dd.Quests.Claimed[key] then reward, msg = nil, "Already claimed!"
				elseif done < i then reward, msg = nil, "Finish " .. i .. " quest" .. (if i > 1 then "s" else "") .. " first!"
				else dd.Quests.Claimed[key] = true end
			elseif what == "Play" then
				reward = Shop.Playtime[i]
				if not reward then return end
				if dd.Playtime.Claimed[key] then reward, msg = nil, "Already claimed!"
				elseif dd.Playtime.Secs < reward.Minutes * 60 then reward, msg = nil, "Keep playing! ⏰"
				else dd.Playtime.Claimed[key] = true end
			end
		end)
		if not reward then return false, msg or "" end
		local lines = {}
		local why = if what == "Quest" then { "QuestChest", "QuestChest " .. i } else { "Playtime", "Playtime " .. i }
		for _, line in reward.Contents do giveLine(player, line, lines, why) end
		-- 2026-12-15 UI audit: the reward banner is titled by where it came from (was always "Daily Reward")
		remotes.ShopFx:FireClient(player, if what == "Quest" then "Quest" else "Playtime", lines)
		return true
	end

	-- Tongue Tailor: ("Skin name") -> buy it with coins if you don't own it, then wear it
	local skinRemote = remotes:FindFirstChild("TongueSkin") or Instance.new("RemoteFunction")
	skinRemote.Name = "TongueSkin"
	skinRemote.Parent = remotes
	local lastSkin = {}
	skinRemote.OnServerInvoke = function(player, name)
		local t = os.clock()
		if t - (lastSkin[player] or 0) < 0.4 or type(name) ~= "string" then return false, "" end
		lastSkin[player] = t
		local d = DataService.Get(player)
		local s = Shop.TongueSkin(name)
		if not d or s.Name ~= name then return false, "" end
		local wear = if name == "Classic" then "" else name
		if Shop.OwnsSkin(d, name) then
			DataService.Update(player, function(dd)
				dd.OwnedSkins = dd.OwnedSkins or {}
				if dd.Skin ~= "" then dd.OwnedSkins[dd.Skin] = true end -- keep the Golden one when you swap
				dd.Skin = wear
			end)
			setSkin(player, DataService.Get(player))
			return true, "👅 Wearing your " .. s.Display .. " tongue!"
		end
		if s.Robux then return false, "Get it with the " .. s.Robux .. " in the 🛒 Shop" end
		if d.Coins < s.Coins then return false, ("Need %s coins (you have %s)"):format(Econ.Short(s.Coins), Econ.Short(d.Coins)) end
		DataService.Update(player, function(dd)
			dd.Coins -= s.Coins
			dd.OwnedSkins = dd.OwnedSkins or {}
			if dd.Skin ~= "" then dd.OwnedSkins[dd.Skin] = true end
			dd.OwnedSkins[name] = true
			dd.Skin = wear
		end, { "TongueSkin", name })
		setSkin(player, DataService.Get(player))
		return true, "✨ New tongue: " .. s.Display .. "!"
	end
	Players.PlayerRemoving:Connect(function(p) lastSkin[p] = nil end)

	-- Tongue Tailor, ⬆ UPGRADE tab (session 35): () -> buy the next of the 50 tongue levels with coins
	local upRemote = remotes:FindFirstChild("TongueUpgrade") or Instance.new("RemoteFunction")
	upRemote.Name = "TongueUpgrade"
	upRemote.Parent = remotes
	local lastUp = {}
	upRemote.OnServerInvoke = function(player)
		local t = os.clock()
		if t - (lastUp[player] or 0) < 0.25 then return false, "" end
		lastUp[player] = t
		local d = DataService.Get(player)
		if not d then return false, "" end
		local nextLevel = (d.TongueLevel or 0) + 1
		if nextLevel > Econ.TONGUE_LEVELS then return false, "👑 Your tongue is maxed out!" end
		local cost = Econ.TongueLevelCost(nextLevel)
		if d.Coins < cost then return false, ("Need %s coins (you have %s)"):format(Econ.Short(cost), Econ.Short(d.Coins)) end
		DataService.Update(player, function(dd)
			dd.Coins -= cost
			dd.TongueLevel = nextLevel
		end, "TongueLevel")
		return true, "⬆ " .. Econ.TongueLevelName(nextLevel) .. "! Faster tugs, longer reach, more luck"
	end
	Players.PlayerRemoving:Connect(function(p) lastUp[p] = nil end)

	-- Tongue Tailor, Frog tab (session 33): ("Frog skin name") -> buy with coins if needed, then wear it
	local frogRemote = remotes:FindFirstChild("FrogSkin") or Instance.new("RemoteFunction")
	frogRemote.Name = "FrogSkin"
	frogRemote.Parent = remotes
	local lastFrog = {}
	frogRemote.OnServerInvoke = function(player, name)
		local t = os.clock()
		if t - (lastFrog[player] or 0) < 0.4 or type(name) ~= "string" then return false, "" end
		lastFrog[player] = t
		local d = DataService.Get(player)
		local s = Shop.FrogSkin(name)
		if not d or s.Name ~= name then return false, "" end
		local wear = if name == "None" then "" else name
		if Shop.OwnsFrogSkin(d, name) then
			DataService.Update(player, function(dd) dd.FrogSkin = wear end)
			setSkin(player, DataService.Get(player))
			return true, if wear == "" then "🙂 Back to your own avatar" else "🐸 You're a " .. s.Display .. "!"
		end
		if s.Robux then return false, "Get it with the " .. s.Robux .. " in the 🛒 Shop" end
		if d.Coins < s.Coins then return false, ("Need %s coins (you have %s)"):format(Econ.Short(s.Coins), Econ.Short(d.Coins)) end
		DataService.Update(player, function(dd)
			dd.Coins -= s.Coins
			dd.OwnedFrogSkins = dd.OwnedFrogSkins or {}
			dd.OwnedFrogSkins[name] = true
			dd.FrogSkin = wear
		end, { "FrogSkin", name })
		setSkin(player, DataService.Get(player))
		return true, "✨ New frog skin: " .. s.Display .. "!"
	end
	-- dress every character: on spawn (after the avatar loads) and whenever the skin changes
	local function hookFrog(plr)
		plr:GetAttributeChangedSignal("FrogSkin"):Connect(function() dressFrog(plr) end)
		plr.CharacterAppearanceLoaded:Connect(function() dressFrog(plr) end)
		plr.CharacterAdded:Connect(function(char)
			char:WaitForChild("Head", 10)
			task.wait(1)
			if plr.Character == char then dressFrog(plr) end
		end)
		if plr.Character then dressFrog(plr) end
	end
	Players.PlayerAdded:Connect(hookFrog)
	for _, plr in Players:GetPlayers() do hookFrog(plr) end
	Players.PlayerRemoving:Connect(function(p) lastFrog[p] = nil end)

	-- Ladybug Lucy's wagon: coin boosts priced at a few minutes of your income
	local wagonRemote = remotes:FindFirstChild("WagonBuy") or Instance.new("RemoteFunction")
	wagonRemote.Name = "WagonBuy"
	wagonRemote.Parent = remotes
	local lastWagon = {}
	wagonRemote.OnServerInvoke = function(player, key)
		local t = os.clock()
		if t - (lastWagon[player] or 0) < 0.5 then return false, "" end
		lastWagon[player] = t
		local item
		for _, w in Econ.Wagon do if w.Key == key then item = w end end
		local d = DataService.Get(player)
		if not (item and d) then return false, "" end
		local price = Econ.WagonPrice(item.Key, Econ.Income(d))
		if d.Coins < price then return false, ("Need %s coins (you have %s)"):format(Econ.Short(price), Econ.Short(d.Coins)) end
		DataService.Update(player, function(dd) dd.Coins -= price end, { "Wagon", tostring(item.Key) })
		YoinkService.WagonBuff(player, item)
		return true, item.Emoji .. " " .. item.Name .. "! " .. item.Text:gsub("\n", " ")
	end

	-- GIFT: pick who your next purchase goes to (nil = yourself). Lasts 2 minutes.
	local giftRemote = remotes:FindFirstChild("GiftTarget") or Instance.new("RemoteFunction")
	giftRemote.Name = "GiftTarget"
	giftRemote.Parent = remotes
	giftRemote.OnServerInvoke = function(player, userId)
		if type(userId) ~= "number" then pendingGift[player] = nil; return true end
		local target = Players:GetPlayerByUserId(userId)
		if not target or target == player then return false, "Pick another player in this server." end
		pendingGift[player] = { target = target, untilT = os.clock() + 120 }
		return true, target.DisplayName
	end
	Players.PlayerRemoving:Connect(function(plr) pendingGift[plr] = nil end)

	-- Free Chest: once per player, after favoriting the game (checked on the client with
	-- AvatarEditorService; the server can't read favorites, and it's a one-time free gift)
	local claim = remotes:FindFirstChild("ClaimFree") or Instance.new("RemoteFunction")
	claim.Name = "ClaimFree"
	claim.Parent = remotes
	claim.OnServerInvoke = function(player)
		local d = DataService.Get(player)
		if not d then return false, "Still loading..." end
		if d.FreeChestClaimed then return false, "You already opened the Free Chest!" end
		DataService.Update(player, function(x) x.FreeChestClaimed = true end)
		local lines = {}
		for _, line in Shop.FreeChest do giveLine(player, line, lines, "FreeChest") end
		remotes.ShopFx:FireClient(player, "FreeChest", lines)
		return true
	end
	remotes:WaitForChild("ShopFx")

	MarketplaceService.ProcessReceipt = processReceipt
	-- Studio tests only (DevStore / DevFreshProfile): ServerStorage.DevGrant:Fire(player, key) gives a pass or product, no Robux
	if RunService:IsStudio() and DataService.IsTest() then
		local dev = Instance.new("BindableEvent")
		dev.Name = "DevGrant"
		dev.Parent = game:GetService("ServerStorage")
		dev.Event:Connect(function(player, key)
			if Shop.Passes[key] then givePass(player, key) else grant(player, key, nil); DataService.SaveNow(player) end
		end)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local key = byPassId[passId]
		if purchased and key then givePass(player, key) end
	end)

	Players.PlayerAdded:Connect(function(plr) task.spawn(checkPasses, plr); task.spawn(isRandomRestricted, plr) end)
	for _, plr in Players:GetPlayers() do task.spawn(checkPasses, plr) end
	Players.PlayerRemoving:Connect(function(plr) lastBuy[plr] = nil; randomRestricted[plr] = nil end)
	DataService.Changed.Event:Connect(function(player, d)
		if player.Parent then setSkin(player, d) end
	end)
end

return ShopService
