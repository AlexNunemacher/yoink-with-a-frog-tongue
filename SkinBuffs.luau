--[[
	SkinBuffs (ReplicatedStorage.SkinBuffs, ModuleScript) - 2026-12-16
	Owner: "Make it so that the frog skins and the tongue skins have a use and are not just cosmetic."
	Every number for skin buffs lives here (research + full table: References/2026-12-16 Skin Buffs).
	Only the EQUIPPED frog skin (data.FrogSkin) and the EQUIPPED tongue skin (data.Skin, or Rainbow when the
	Rainbow Tongue pass is owned and no other skin is worn: same rule as ShopService.setSkin) count.
	  Luck  = +share of mutation luck (YoinkService.luckMult; also feeds the size luck from it)
	  Coins = +share of pond coins/s (EconomyConfig.Income, so the offline share gets it too)
	  Gym   = +share of tongue per lick in the Lollipop Gym (EconomyConfig.LickTongue)
	  Ring  = the perfect window of the gym lick ring gets this share wider (EconomyConfig.LickRingWindow)
	Stacking: the frog and tongue Luck add together (1 + frog + tongue), then that ONE factor multiplies with
	everything else (tongue level, tongue length, evolution, x2 Luck pass, Lucky Clover / x2 Luck, Frogdex sets,
	weather, Lucky Yoink, perfect yoink). Coins and Gym are one factor each, multiplied in the same way.
	No requires: safe to use from EconomyConfig, ShopConfig, the server and the client.
]]
local SkinBuffs = {}

-- frog skins (ShopConfig.FrogSkins): Luck or Coins/s, more the pricier / rarer the skin
SkinBuffs.Frog = {
	None = {},
	Pond = { Luck = 0.05 }, -- 1K coins, Common
	Tree = { Coins = 0.05 }, -- 8K, Uncommon
	Toad = { Luck = 0.10 }, -- 60K, Rare
	Dart = { Coins = 0.15 }, -- 600K, Epic
	Lava = { Luck = 0.20 }, -- 7.5M, Legendary
	Golden = { Luck = 0.25, Coins = 0.25 }, -- Big Frog Bundle (Robux), Legendary
	Cosmic = { Luck = 0.40, Coins = 0.10 }, -- 75M, Mythic (the top coin price)
}
-- tongue skins (ShopConfig.TongueSkins): Luck and / or Gym (tongue per lick) and an easier lick ring
SkinBuffs.Tongue = {
	Classic = {},
	Bubblegum = { Gym = 0.10 }, -- 750 coins, Common
	Lime = { Luck = 0.05 }, -- 5K, Uncommon
	Ocean = { Gym = 0.20, Ring = 0.10 }, -- 40K, Rare
	Lava = { Luck = 0.10, Gym = 0.25 }, -- 400K, Epic
	Galaxy = { Luck = 0.15, Gym = 0.35, Ring = 0.20 }, -- 5M, Legendary
	Golden = { Luck = 0.20, Gym = 0.40, Ring = 0.20 }, -- Big Frog Bundle (Robux), Legendary
	Rainbow = { Luck = 0.25, Gym = 0.50, Ring = 0.30 }, -- Rainbow Tongue pass (Robux), Mythic: the best
}

local EMPTY = {}
-- the worn skins' names ("None" / "Classic" when nothing is worn)
function SkinBuffs.FrogName(d): string
	local n = d and d.FrogSkin or ""
	return if n ~= "" then n else "None"
end
function SkinBuffs.TongueName(d): string
	local n = d and d.Skin or ""
	if n ~= "" then return n end
	if d and d.Gamepasses and d.Gamepasses.RainbowTongue then return "Rainbow" end
	return "Classic"
end
function SkinBuffs.OfFrog(name: string?) return SkinBuffs.Frog[name or ""] or EMPTY end
function SkinBuffs.OfTongue(name: string?) return SkinBuffs.Tongue[name or ""] or EMPTY end

-- the multipliers for a save (1 = no buff)
function SkinBuffs.Luck(d): number
	local f, t = SkinBuffs.OfFrog(SkinBuffs.FrogName(d)), SkinBuffs.OfTongue(SkinBuffs.TongueName(d))
	return 1 + (f.Luck or 0) + (t.Luck or 0)
end
function SkinBuffs.Coins(d): number
	local f, t = SkinBuffs.OfFrog(SkinBuffs.FrogName(d)), SkinBuffs.OfTongue(SkinBuffs.TongueName(d))
	return 1 + (f.Coins or 0) + (t.Coins or 0)
end
function SkinBuffs.Gym(d): number
	local f, t = SkinBuffs.OfFrog(SkinBuffs.FrogName(d)), SkinBuffs.OfTongue(SkinBuffs.TongueName(d))
	return 1 + (f.Gym or 0) + (t.Gym or 0)
end
function SkinBuffs.Ring(d): number
	local f, t = SkinBuffs.OfFrog(SkinBuffs.FrogName(d)), SkinBuffs.OfTongue(SkinBuffs.TongueName(d))
	return (f.Ring or 0) + (t.Ring or 0)
end

-- display: { "+10% Luck", "+25% Gym tongue" } in a fixed order
local LABELS = { { "Luck", "Luck" }, { "Coins", "Coins/s" }, { "Gym", "Gym tongue" }, { "Ring", "Easier ring" } }
function SkinBuffs.Parts(b): { string }
	local out = {}
	for _, l in LABELS do
		local v = b and b[l[1]]
		if v and v > 0 then table.insert(out, "+" .. math.floor(v * 100 + 0.5) .. "% " .. l[2]) end
	end
	return out
end
function SkinBuffs.Short(b): string
	return table.concat(SkinBuffs.Parts(b), ", ")
end

return SkinBuffs
