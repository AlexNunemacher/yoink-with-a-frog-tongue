--[[
	YoinkConfig (ReplicatedStorage.YoinkConfig, ModuleScript, shared)
	Numbers for the core yoink, used by both the server (rules) and the client (aim, visuals).
	Change balance here, not in the scripts.
]]
local YoinkConfig = {}

-- how far the tongue reaches, in studs, for a given tongue length (the +1-per-bug stat)
-- log curve that keeps growing slowly forever: 0 -> 12 studs, 100 -> 28, 1K -> 40, 10K -> 51, 100K -> 63, cap 75
function YoinkConfig.Reach(tongue: number): number
	return math.min(12 + 5 * math.log(1 + math.max(tongue, 0) / 4), 75)
end
YoinkConfig.REACH_LAG_MARGIN = 6 -- extra studs the server allows for lag

YoinkConfig.COOLDOWN = 0.35 -- default seconds between yoinks (the Tongue Speed stat lowers it: EconomyConfig.Stats)
YoinkConfig.TONGUE_OUT = 0.09 -- seconds for the tongue to reach the target
YoinkConfig.TONGUE_BACK = 0.14

-- Phase 10: NOTHING is an instant grab. Every yoink starts a tug-of-war; Tug = seconds it takes (shortened by
-- tongue upgrades, EconomyConfig.TugSeconds). Let go and it pulls back (EconomyConfig.TUG_DRAIN).
-- 2026-12-15 (owner): no more holding. Tugs are TAP FAST fights tuned per rarity by EconomyConfig.TugCurves
-- (TugByRarity below is no longer the fight length for critters; bug/item Tug seconds still are, at 6 taps/s).

-- bugs: they add tongue length. Gain x the zone's BugGain (EconomyConfig). Golden Flies come from
-- GoldenChance + pity, the rest are picked by Weight (rarer bugs: more tongue, longer fight).
-- Average ~2.2 tongue per ~3.6 s fight (was ~1.3 per 0.4 s click: tongue is ~3x harder to earn).
YoinkConfig.Bugs = {
	-- (session 30b: every bug gives about 1.6x more tongue)
	Fly = { Gain = 2, Weight = 34, Tug = 3, Color = Color3.fromRGB(40, 40, 48) },
	Gnat = { Gain = 2, Weight = 20, Tug = 2.5, Color = Color3.fromRGB(120, 110, 90) },
	Mosquito = { Gain = 3, Weight = 14, Tug = 3.5, Color = Color3.fromRGB(150, 60, 60) },
	Moth = { Gain = 5, Weight = 10, Tug = 4, Color = Color3.fromRGB(200, 190, 160) },
	Butterfly = { Gain = 6, Weight = 8, Tug = 4.5, Color = Color3.fromRGB(255, 150, 40) },
	Ladybug = { Gain = 8, Weight = 6, Tug = 4.5, Color = Color3.fromRGB(230, 40, 40) },
	Dragonfly = { Gain = 11, Weight = 4, Tug = 5, Color = Color3.fromRGB(60, 150, 255) },
	Grasshopper = { Gain = 14, Weight = 2.5, Tug = 5.5, Color = Color3.fromRGB(120, 210, 60) },
	Beetle = { Gain = 19, Weight = 1.2, Tug = 6, Color = Color3.fromRGB(40, 170, 90) },
	Firefly = { Gain = 32, Weight = 0.3, Tug = 6.5, Color = Color3.fromRGB(255, 250, 140) },
	GoldenFly = { Gain = 40, Weight = 0, Tug = 5, Color = Color3.fromRGB(255, 205, 40), Display = "Golden Fly" },
	-- v158: two themed bugs per new island (Zone = only spawns there, next to the usual bugs)
	Scarab = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(40, 120, 160), Zone = 7, Rarity = "Rare", Emoji = "🪲" },
	SandWasp = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(240, 190, 60), Zone = 7, Rarity = "Epic", Display = "Sand Wasp", Emoji = "🐝" },
	GhostMoth = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(210, 230, 255), Zone = 8, Rarity = "Rare", Display = "Ghost Moth" },
	Spider = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(70, 40, 90), Zone = 8, Rarity = "Epic", Emoji = "🕷️" },
	JellyFly = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(255, 140, 220), Zone = 9, Rarity = "Rare", Display = "Jelly Fly" },
	BubbleBug = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(120, 220, 255), Zone = 9, Rarity = "Epic", Display = "Bubble Bug" },
	AmberMosquito = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(255, 160, 40), Zone = 10, Rarity = "Rare", Display = "Amber Mosquito" },
	Meganeura = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(60, 200, 120), Zone = 10, Rarity = "Epic" },
	SprinkleFly = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(255, 120, 200), Zone = 11, Rarity = "Rare", Display = "Sprinkle Fly" },
	GumdropBeetle = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(120, 230, 90), Zone = 11, Rarity = "Epic", Display = "Gumdrop Beetle" },
	EmberFly = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(255, 110, 30), Zone = 12, Rarity = "Rare", Display = "Ember Fly" },
	LavaBeetle = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(40, 30, 35), Zone = 12, Rarity = "Epic", Display = "Lava Beetle" },
	PetalButterfly = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(255, 180, 210), Zone = 13, Rarity = "Rare", Display = "Petal Butterfly", Emoji = "🦋" },
	LanternFly = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(255, 80, 60), Zone = 13, Rarity = "Epic", Display = "Lantern Fly" },
	CometFly = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(120, 200, 255), Zone = 14, Rarity = "Rare", Display = "Comet Fly" },
	StarBeetle = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(110, 60, 200), Zone = 14, Rarity = "Epic", Display = "Star Beetle" },
	HaloFly = { Gain = 12, Weight = 7, Tug = 5, Color = Color3.fromRGB(255, 245, 200), Zone = 15, Rarity = "Rare", Display = "Halo Fly" },
	RainbowMoth = { Gain = 22, Weight = 2.5, Tug = 6, Color = Color3.fromRGB(255, 120, 255), Zone = 15, Rarity = "Legendary", Display = "Rainbow Moth", Emoji = "🦋" },
}
YoinkConfig.BUG_ORDER = { "Fly", "Gnat", "Mosquito", "Moth", "Butterfly", "Ladybug", "Dragonfly", "Grasshopper", "Beetle", "Firefly", "GoldenFly",
	"Scarab", "SandWasp", "GhostMoth", "Spider", "JellyFly", "BubbleBug", "AmberMosquito", "Meganeura", "SprinkleFly", "GumdropBeetle",
	"EmberFly", "LavaBeetle", "PetalButterfly", "LanternFly", "CometFly", "StarBeetle", "HaloFly", "RainbowMoth" }
do -- rarity tier and "1 in N" of each bug (Golden Flies: ~1 in 17 from GoldenChance)
	local tiers = { Fly = "Common", Gnat = "Common", Mosquito = "Uncommon", Moth = "Uncommon", Butterfly = "Rare", Ladybug = "Rare",
		Dragonfly = "Epic", Grasshopper = "Epic", Beetle = "Legendary", Firefly = "Legendary",
		GoldenFly = "Epic" } -- 2026-12-17 playtest: was "Mythic" at 1 in 17; Epic matches its odds (Dragonfly ~1 in 14, Grasshopper ~1 in 23)
	for name, b in YoinkConfig.Bugs do if b.Rarity then tiers[name] = b.Rarity end end -- v158 themed bugs carry their own
	-- session 30: rare finds a bit easier (Rare x1.4, Epic x1.6, Legendary x1.8 of their old weight)
	local BOOST = { Rare = 1.7, Epic = 2.1, Legendary = 2.5 } -- (session 30b: a bit easier again)
	for name, b in YoinkConfig.Bugs do b.Weight *= (BOOST[tiers[name] or ""] or 1) end
	local total = 0
	for _, b in YoinkConfig.Bugs do total += b.Weight end
	for name, b in YoinkConfig.Bugs do
		b.Rarity = tiers[name] or "Common"
		b.Emoji = b.Emoji or ({ Butterfly = "🦋", Moth = "🦋", Ladybug = "🐞", Grasshopper = "🦗", Beetle = "🐜", Firefly = "✨", GoldenFly = "⭐" })[name] or "🦟"
		b.OneIn = if b.Weight > 0 then math.max(1, math.floor(total / b.Weight + 0.5)) else 17
	end
end
-- tug seconds by rarity (critters), and for power-up items
YoinkConfig.TugByRarity = { Common = 5, Uncommon = 5.5, Rare = 6.5, Epic = 7.5, Legendary = 9, Mythic = 11 }
-- (2026-12-22: by BASE tier, critters use c.BaseRarity; the new names only fall back to Mythic's)
for _, r in { "Exotic", "Ancient", "Prismatic", "Secret", "Transcendent", "Celestial", "Divine" } do YoinkConfig.TugByRarity[r] = 11 end
YoinkConfig.ITEM_TUG = 3

-- critters: yoink starts a tug-of-war. Their coins/s and pull strength come from EconomyConfig
-- (zone x rarity). Weight = how often each one spawns in its zone (each zone's weights add up to 100).
-- Models: CritterModels (block placeholders until Phase 12).
YoinkConfig.Critters = {
	-- Zone 1: Lily Marsh
	Duckling = { Emoji = "🐥", Rarity = "Common", Zone = 1, Weight = 35 },
	Snail = { Emoji = "🐌", Rarity = "Common", Zone = 1, Weight = 30 },
	Turtle = { Emoji = "🐢", Rarity = "Uncommon", Zone = 1, Weight = 15 },
	Newt = { Emoji = "🦎", Rarity = "Uncommon", Zone = 1, Weight = 10 },
	Crayfish = { Emoji = "🦞", Rarity = "Rare", Zone = 1, Weight = 7 },
	Koi = { Emoji = "🐟", Rarity = "Epic", Zone = 1, Weight = 2.5 },
	Swan = { Emoji = "🦢", Rarity = "Legendary", Zone = 1, Weight = 0.5 },
	-- Zone 2: Garden
	Bunny = { Emoji = "🐰", Rarity = "Common", Zone = 2, Weight = 35 },
	Caterpillar = { Emoji = "🐛", Rarity = "Common", Zone = 2, Weight = 30 },
	Hedgehog = { Emoji = "🦔", Rarity = "Uncommon", Zone = 2, Weight = 15 },
	Mouse = { Emoji = "🐭", Rarity = "Uncommon", Zone = 2, Weight = 10 },
	Squirrel = { Emoji = "🐿️", Rarity = "Rare", Zone = 2, Weight = 7 },
	Hummingbird = { Emoji = "🐦", Rarity = "Epic", Zone = 2, Weight = 2.5 },
	Peacock = { Emoji = "🦚", Rarity = "Legendary", Zone = 2, Weight = 0.5 },
	-- Zone 3: Farm (the floating island past the Garden, 1.5K 👅)
	Chick = { Emoji = "🐤", Rarity = "Common", Zone = 3, Weight = 35 },
	Piglet = { Emoji = "🐷", Rarity = "Common", Zone = 3, Weight = 30 },
	Lamb = { Emoji = "🐑", Rarity = "Uncommon", Zone = 3, Weight = 15 },
	Goat = { Emoji = "🐐", Rarity = "Uncommon", Zone = 3, Weight = 10 },
	Calf = { Emoji = "🐄", Rarity = "Rare", Zone = 3, Weight = 7 },
	Pony = { Emoji = "🐴", Rarity = "Epic", Zone = 3, Weight = 2.5 },
	Rooster = { Emoji = "🐓", Rarity = "Legendary", Zone = 3, Weight = 0.5 },
	-- Zone 4: Jungle (15K 👅)
	Parrot = { Emoji = "🦜", Rarity = "Common", Zone = 4, Weight = 35 },
	Snake = { Emoji = "🐍", Rarity = "Common", Zone = 4, Weight = 30 },
	Monkey = { Emoji = "🐒", Rarity = "Uncommon", Zone = 4, Weight = 15 },
	Crocodile = { Emoji = "🐊", Rarity = "Uncommon", Zone = 4, Weight = 10 },
	Tiger = { Emoji = "🐯", Rarity = "Rare", Zone = 4, Weight = 7 },
	Gorilla = { Emoji = "🦍", Rarity = "Epic", Zone = 4, Weight = 2.5 },
	["Jungle Dragon"] = { Emoji = "🐉", Rarity = "Legendary", Zone = 4, Weight = 0.5 },
	-- Zone 5: Safari (150K 👅)
	Zebra = { Emoji = "🦓", Rarity = "Common", Zone = 5, Weight = 35 },
	Giraffe = { Emoji = "🦒", Rarity = "Common", Zone = 5, Weight = 30 },
	Rhino = { Emoji = "🦏", Rarity = "Uncommon", Zone = 5, Weight = 15 },
	Hippo = { Emoji = "🦛", Rarity = "Uncommon", Zone = 5, Weight = 10 },
	Elephant = { Emoji = "🐘", Rarity = "Rare", Zone = 5, Weight = 7 },
	Lion = { Emoji = "🦁", Rarity = "Epic", Zone = 5, Weight = 2.5 },
	Unicorn = { Emoji = "🦄", Rarity = "Legendary", Zone = 5, Weight = 0.5 },
	-- Zone 6: Arctic (2M 👅)
	Penguin = { Emoji = "🐧", Rarity = "Common", Zone = 6, Weight = 35 },
	["Arctic Fox"] = { Emoji = "🦊", Rarity = "Common", Zone = 6, Weight = 30 },
	["Snowy Owl"] = { Emoji = "🦉", Rarity = "Uncommon", Zone = 6, Weight = 15 },
	Wolf = { Emoji = "🐺", Rarity = "Uncommon", Zone = 6, Weight = 10 },
	["Polar Bear"] = { Emoji = "🐻", Rarity = "Rare", Zone = 6, Weight = 7 },
	Whale = { Emoji = "🐳", Rarity = "Epic", Zone = 6, Weight = 2.5 },
	["Ice Dragon"] = { Emoji = "🐲", Rarity = "Legendary", Zone = 6, Weight = 0.5 },
	-- v158: 9 new islands that keep climbing the spiral (owner: "more extravagant themes", "each island has higher
	-- rarity of things and potential for more absurd animals"). Each one adds a Mythic; islands 11-15 a second,
	-- even rarer Mythic. Rare and up get likelier the higher you go (RISE below).
	-- Zone 7: Sunscorch Desert
	Jerboa = { Emoji = "🐁", Rarity = "Common", Zone = 7, Weight = 35 },
	Camel = { Emoji = "🐪", Rarity = "Common", Zone = 7, Weight = 30 },
	Scorpion = { Emoji = "🦂", Rarity = "Uncommon", Zone = 7, Weight = 15 },
	Vulture = { Emoji = "🦅", Rarity = "Uncommon", Zone = 7, Weight = 10 },
	["Sand Cat"] = { Emoji = "🐆", Rarity = "Rare", Zone = 7, Weight = 7 },
	["Sphinx Cat"] = { Emoji = "🐈", Rarity = "Epic", Zone = 7, Weight = 2.5 },
	["Anubis Jackal"] = { Emoji = "🐕", Rarity = "Legendary", Zone = 7, Weight = 0.5 },
	["Sandworm King"] = { Emoji = "🪱", Rarity = "Mythic", Zone = 7, Weight = 0.12 },
	-- Zone 8: Haunted Hollow
	Bat = { Emoji = "🦇", Rarity = "Common", Zone = 8, Weight = 35 },
	["Black Cat"] = { Emoji = "🐱", Rarity = "Common", Zone = 8, Weight = 30 },
	Raven = { Emoji = "🪶", Rarity = "Uncommon", Zone = 8, Weight = 15 },
	["Pumpkin Hog"] = { Emoji = "🐗", Rarity = "Uncommon", Zone = 8, Weight = 10 },
	["Skeleton Pup"] = { Emoji = "🦴", Rarity = "Rare", Zone = 8, Weight = 7 },
	["Ghost Deer"] = { Emoji = "🦌", Rarity = "Epic", Zone = 8, Weight = 2.5 },
	["Headless Horse"] = { Emoji = "🐎", Rarity = "Legendary", Zone = 8, Weight = 0.5 },
	["Count Batula"] = { Emoji = "🧛", Rarity = "Mythic", Zone = 8, Weight = 0.12 },
	-- Zone 9: Coral Reef
	Crab = { Emoji = "🦀", Rarity = "Common", Zone = 9, Weight = 35 },
	Clownfish = { Emoji = "🐠", Rarity = "Common", Zone = 9, Weight = 30 },
	Pufferfish = { Emoji = "🐡", Rarity = "Uncommon", Zone = 9, Weight = 15 },
	Octopus = { Emoji = "🐙", Rarity = "Uncommon", Zone = 9, Weight = 10 },
	Dolphin = { Emoji = "🐬", Rarity = "Rare", Zone = 9, Weight = 7 },
	Shark = { Emoji = "🦈", Rarity = "Epic", Zone = 9, Weight = 2.5 },
	["Giant Squid"] = { Emoji = "🦑", Rarity = "Legendary", Zone = 9, Weight = 0.5 },
	["Trident Leviathan"] = { Emoji = "🔱", Rarity = "Mythic", Zone = 9, Weight = 0.12 },
	-- Zone 10: Dino Valley
	Dodo = { Emoji = "🦤", Rarity = "Common", Zone = 10, Weight = 35 },
	Raptor = { Emoji = "🦖", Rarity = "Common", Zone = 10, Weight = 30 },
	Stegosaurus = { Emoji = "🌿", Rarity = "Uncommon", Zone = 10, Weight = 15 },
	Triceratops = { Emoji = "🦬", Rarity = "Uncommon", Zone = 10, Weight = 10 },
	Mammoth = { Emoji = "🦣", Rarity = "Rare", Zone = 10, Weight = 7 },
	Brontosaurus = { Emoji = "🦕", Rarity = "Epic", Zone = 10, Weight = 2.5 },
	["T-Rex"] = { Emoji = "🦷", Rarity = "Legendary", Zone = 10, Weight = 0.5 },
	["Meteor Rex"] = { Emoji = "☄️", Rarity = "Mythic", Zone = 10, Weight = 0.12 },
	-- Zone 11: Candy Circus
	Poodle = { Emoji = "🐩", Rarity = "Common", Zone = 11, Weight = 35 },
	["Juggling Seal"] = { Emoji = "🦭", Rarity = "Common", Zone = 11, Weight = 30 },
	Panda = { Emoji = "🐼", Rarity = "Uncommon", Zone = 11, Weight = 15 },
	["Boxing Kangaroo"] = { Emoji = "🦘", Rarity = "Uncommon", Zone = 11, Weight = 10 },
	["Candy Llama"] = { Emoji = "🦙", Rarity = "Rare", Zone = 11, Weight = 7 },
	["Ringmaster Tiger"] = { Emoji = "🎩", Rarity = "Epic", Zone = 11, Weight = 2.5 },
	["Clown Elephant"] = { Emoji = "🤡", Rarity = "Legendary", Zone = 11, Weight = 0.5 },
	["Lollipop Dragon"] = { Emoji = "🍭", Rarity = "Mythic", Zone = 11, Weight = 0.12 },
	["Jester Giraffe"] = { Emoji = "🃏", Rarity = "Mythic", Zone = 11, Weight = 0.03 },
	-- Zone 12: Magma Forge
	["Ember Pup"] = { Emoji = "🐶", Rarity = "Common", Zone = 12, Weight = 35 },
	["Magma Mole"] = { Emoji = "🦫", Rarity = "Common", Zone = 12, Weight = 30 },
	["Ash Ram"] = { Emoji = "🐏", Rarity = "Uncommon", Zone = 12, Weight = 15 },
	["Obsidian Bull"] = { Emoji = "🐂", Rarity = "Uncommon", Zone = 12, Weight = 10 },
	["Flame Fox"] = { Emoji = "🔥", Rarity = "Rare", Zone = 12, Weight = 7 },
	["Lava Golem"] = { Emoji = "🗿", Rarity = "Epic", Zone = 12, Weight = 2.5 },
	Phoenix = { Emoji = "🐦‍🔥", Rarity = "Legendary", Zone = 12, Weight = 0.5 },
	["Magma Dragon"] = { Emoji = "🌋", Rarity = "Mythic", Zone = 12, Weight = 0.12 },
	["Inferno Hydra"] = { Emoji = "♨️", Rarity = "Mythic", Zone = 12, Weight = 0.03 },
	-- Zone 13: Sakura Temple
	["Red Panda"] = { Emoji = "🦝", Rarity = "Common", Zone = 13, Weight = 35 },
	Crane = { Emoji = "🕊️", Rarity = "Common", Zone = 13, Weight = 30 },
	Tanuki = { Emoji = "🦡", Rarity = "Uncommon", Zone = 13, Weight = 15 },
	["Snow Monkey"] = { Emoji = "🙈", Rarity = "Uncommon", Zone = 13, Weight = 10 },
	Shiba = { Emoji = "🐕‍🦺", Rarity = "Rare", Zone = 13, Weight = 7 },
	["Lucky Cat"] = { Emoji = "🎋", Rarity = "Epic", Zone = 13, Weight = 2.5 },
	Kirin = { Emoji = "⛩️", Rarity = "Legendary", Zone = 13, Weight = 0.5 },
	["Blossom Dragon"] = { Emoji = "🌸", Rarity = "Mythic", Zone = 13, Weight = 0.12 },
	["Nine-Tail Fox"] = { Emoji = "🎐", Rarity = "Mythic", Zone = 13, Weight = 0.03 },
	-- Zone 14: Cosmic Nebula
	["Space Hamster"] = { Emoji = "🐹", Rarity = "Common", Zone = 14, Weight = 35 },
	["Moon Bunny"] = { Emoji = "🌙", Rarity = "Common", Zone = 14, Weight = 30 },
	["Alien Cat"] = { Emoji = "👽", Rarity = "Uncommon", Zone = 14, Weight = 15 },
	["Astro Pup"] = { Emoji = "🧑‍🚀", Rarity = "Uncommon", Zone = 14, Weight = 10 },
	["Robo Dog"] = { Emoji = "🤖", Rarity = "Rare", Zone = 14, Weight = 7 },
	["Star Whale"] = { Emoji = "🌠", Rarity = "Epic", Zone = 14, Weight = 2.5 },
	["Galaxy Stag"] = { Emoji = "🌌", Rarity = "Legendary", Zone = 14, Weight = 0.5 },
	["Black Hole Kraken"] = { Emoji = "🕳️", Rarity = "Mythic", Zone = 14, Weight = 0.12 },
	["Saturn Turtle"] = { Emoji = "🪐", Rarity = "Mythic", Zone = 14, Weight = 0.03 },
	-- Zone 15: Celestial Kingdom
	["Cloud Sheep"] = { Emoji = "☁️", Rarity = "Common", Zone = 15, Weight = 35 },
	["Angel Bunny"] = { Emoji = "😇", Rarity = "Common", Zone = 15, Weight = 30 },
	["Rainbow Pony"] = { Emoji = "🌈", Rarity = "Uncommon", Zone = 15, Weight = 15 },
	["Halo Owl"] = { Emoji = "💫", Rarity = "Uncommon", Zone = 15, Weight = 10 },
	["Golden Lion"] = { Emoji = "🏆", Rarity = "Rare", Zone = 15, Weight = 7 },
	["Seraph Swan"] = { Emoji = "🪽", Rarity = "Epic", Zone = 15, Weight = 2.5 },
	Pegasus = { Emoji = "⚡", Rarity = "Legendary", Zone = 15, Weight = 0.5 },
	["Rainbow Dragon"] = { Emoji = "🌟", Rarity = "Mythic", Zone = 15, Weight = 0.12 },
	["Heavenly Hydra"] = { Emoji = "🔆", Rarity = "Mythic", Zone = 15, Weight = 0.03 },
}
-- 2026-12-16 the island rarity curve (owner: "adjust the mobs that spawn as rare mobs become more common on higher
-- islands"). One smooth curve over every island, i = the island's index after the Garden (Garden 0, Farm 1, Jungle 2
-- ... Celestial 13; the Lily Marsh counts as 0 too):
--   ground floor: Rare / Epic / Legendary / Mythic weights x GroundRise = 1 + GROUND_K * i^2 (Farm x1.02, Arctic x1.30,
--     Desert x1.48, Dino x2.22, Celestial x4.21). It replaces v158's +30% per island past the Arctic (zones 7-15 only:
--     x1.3 ... x3.7): never lower than that on any island, plus a gentle start on Farm..Arctic (they had none).
--   climb hills (ClimbConfig.OddsRow): in each ledge's odds row every rarity step up is x HillShift = 1 + HILL_K * i
--     likelier (Garden x1 = the Garden odds exactly, Celestial x1.78).
-- CritterOneIn (the "1 in N" in the catch scene and the Frogdex) is worked out from these final weights.
YoinkConfig.RarityCurve = {
	FIRST_ZONE = 2, -- the Garden: i = zone - FIRST_ZONE (never below 0)
	GROUND_K = 0.019,
	HILL_K = 0.06,
	RISE = { Rare = true, Epic = true, Legendary = true, Mythic = true }, -- the rarities the ground curve lifts
}
function YoinkConfig.IslandIndex(zone: number?): number
	return math.max((zone or 1) - YoinkConfig.RarityCurve.FIRST_ZONE, 0)
end
function YoinkConfig.GroundRise(zone: number?): number
	local i = YoinkConfig.IslandIndex(zone)
	return 1 + YoinkConfig.RarityCurve.GROUND_K * i * i
end
function YoinkConfig.HillShift(zone: number?): number
	return 1 + YoinkConfig.RarityCurve.HILL_K * YoinkConfig.IslandIndex(zone)
end
do
	local RISE = YoinkConfig.RarityCurve.RISE
	for _, c in YoinkConfig.Critters do
		if RISE[c.Rarity] then c.Weight *= YoinkConfig.GroundRise(c.Zone) end
	end
end
do -- session 30: rare critters a bit easier to find (same boost as the bugs)
	local BOOST = { Rare = 1.7, Epic = 2.1, Legendary = 2.5, Mythic = 2.5 } -- (session 30b: a bit easier again)
	for _, c in YoinkConfig.Critters do c.Weight = (c.Weight or 0) * (BOOST[c.Rarity] or 1) end
end
-- 2026-12-22 (owner: "Every 2 islands add a new rarity, for a total of 7 extra rarities, don't change spawning or anything
-- just make them have slightly higher luck multiplier and move every animal add one tier ... make commons into uncommons
-- and no more commons exist"): 7 new rarities above Mythic. Every 2 islands (zones 1-2 none, 3-4 +1, 5-6 +2 ... 13-14
-- +6, 15 +7) EVERY critter there shows one tier higher, so Farm/Jungle have no Commons, the Celestial Kingdom's Commons
-- are Ancient and its two Mythics Divine. Only the NAME moves: c.BaseRarity keeps the old tier and every rule still uses
-- it (spawn weights, ledge odds, jar odds, pity, tug fights, hatch show size), so spawning and odds are exactly as
-- before. The new names give a small coin bonus on top (EconomyConfig.RarityBonus).
YoinkConfig.BASE_RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
YoinkConfig.RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic",
	"Exotic", "Ancient", "Prismatic", "Secret", "Transcendent", "Celestial", "Divine" }
YoinkConfig.RarityRank = {} -- [name] = 1..13
for i, r in YoinkConfig.RARITY_ORDER do YoinkConfig.RarityRank[r] = i end
YoinkConfig.RARITY_SHIFT_EVERY = 2 -- islands per new tier
function YoinkConfig.RarityShift(zone: number?): number
	return math.clamp(((zone or 1) - 1) // YoinkConfig.RARITY_SHIFT_EVERY, 0, #YoinkConfig.RARITY_ORDER - #YoinkConfig.BASE_RARITIES)
end
-- base tier ("Common".."Mythic") -> the name critters of that tier have on island `zone`
function YoinkConfig.ShiftRarity(base: string?, zone: number?): string
	local i = YoinkConfig.RarityRank[base or "Common"] or 1
	return YoinkConfig.RARITY_ORDER[math.min(i + YoinkConfig.RarityShift(zone), #YoinkConfig.RARITY_ORDER)]
end
-- the shown name on island `zone` -> its base tier (a name already below that island's lowest, e.g. an old save's
-- label, is taken as a base tier itself)
function YoinkConfig.BaseRarity(rarity: string?, zone: number?): string
	local i = YoinkConfig.RarityRank[rarity or "Common"] or 1
	local b = i - YoinkConfig.RarityShift(zone)
	if b < 1 then b = i end
	return YoinkConfig.BASE_RARITIES[math.min(b, #YoinkConfig.BASE_RARITIES)]
end
-- the base tier of a catch / saved critter (by its kind when it is a critter, else its Rarity)
function YoinkConfig.CatchBaseRarity(catch): string
	if type(catch) ~= "table" then return "Common" end
	local c = catch.Name and YoinkConfig.Critters[catch.Name]
	if c and (catch.Type == nil or catch.Type == "Critter") then return c.BaseRarity or c.Rarity end
	return catch.Rarity or "Common"
end
for _, c in YoinkConfig.Critters do
	-- (a critter given one of the new names on purpose keeps it; its base tier is Mythic)
	local given = YoinkConfig.RarityRank[c.Rarity or "Common"] or 1
	c.BaseRarity = if given > #YoinkConfig.BASE_RARITIES then "Mythic" else c.Rarity
	c.Rarity = if given > #YoinkConfig.BASE_RARITIES then c.Rarity else YoinkConfig.ShiftRarity(c.BaseRarity, c.Zone)
end
YoinkConfig.RARITY_COLORS = {
	Common = Color3.fromRGB(235, 235, 235), Uncommon = Color3.fromRGB(124, 255, 107), Rare = Color3.fromRGB(90, 180, 255),
	Epic = Color3.fromRGB(222, 150, 255), Legendary = Color3.fromRGB(255, 190, 40), Mythic = Color3.fromRGB(255, 70, 110),
	-- 2026-12-22: the 7 new tiers (StudUI.Rarities has their gradients / tab looks)
	Exotic = Color3.fromRGB(255, 130, 30), Ancient = Color3.fromRGB(214, 160, 92), Prismatic = Color3.fromRGB(70, 240, 230),
	Secret = Color3.fromRGB(215, 255, 60), Transcendent = Color3.fromRGB(255, 84, 220), Celestial = Color3.fromRGB(140, 120, 255),
	Divine = Color3.fromRGB(255, 244, 170),
}
-- 2026-12-15 (owner: "if one player gets a critter that has a combined rarity of 1 in 7.5 mil or rarer, it'll globally
-- display that message to all players"): a won critter whose TotalOneIn (the reveal's final "1 in N", before luck)
-- is at least this is announced in every server (RareCatchService + RareCatchClient)
YoinkConfig.GLOBAL_ANNOUNCE_ONE_IN = 7_500_000
YoinkConfig.ZONE_NAMES = { "Lily Marsh", "Garden", "Farm", "Jungle", "Safari", "Arctic",
	"Sunscorch Desert", "Haunted Hollow", "Coral Reef", "Dino Valley", "Candy Circus", "Magma Forge", "Sakura Temple", "Cosmic Nebula", "Celestial Kingdom" }

-- "1 in N" for one critter in its zone (its Weight out of the zone's total)
function YoinkConfig.CritterOneIn(kind: string): number
	local c = YoinkConfig.Critters[kind]
	if not c then return 1 end
	local total = 0
	for _, o in YoinkConfig.Critters do
		if o.Zone == c.Zone then total += o.Weight end
	end
	return math.max(1, math.floor(total / c.Weight + 0.5))
end

-- every critter in a zone, rarest last (Frogedex order)
function YoinkConfig.CrittersInZone(zone: number): { string }
	local list = {}
	for name, c in YoinkConfig.Critters do
		if c.Zone == zone then table.insert(list, name) end
	end
	local rank = {}
	for i, r in YoinkConfig.RARITY_ORDER do rank[r] = i end
	table.sort(list, function(a, b)
		local ca, cb = YoinkConfig.Critters[a], YoinkConfig.Critters[b]
		if ca.Rarity ~= cb.Rarity then return rank[ca.Rarity] < rank[cb.Rarity] end
		return ca.Weight > cb.Weight
	end)
	return list
end

-- tug-of-war
YoinkConfig.TUG_START = 0.35 -- starting progress (0..1)
YoinkConfig.TUG_START_PERFECT = 0.6
-- (tap power and pull back come from EconomyConfig.TugCurves / TugRule)
YoinkConfig.TUG_MAX_TAPS_PER_SECOND = 14 -- the server ignores faster taps (autoclickers)
YoinkConfig.TUG_TIMEOUT = 10

-- Perfect Yoink ring: shrinks every CYCLE seconds; hitting inside the window = PERFECT
YoinkConfig.RING_CYCLE = 1.1
YoinkConfig.RING_PERFECT_FROM = 0.78 -- phase (0..1) where the green window starts
YoinkConfig.RING_PERFECT_TO = 0.96
function YoinkConfig.RingPhase(serverTime: number): number
	return (serverTime % YoinkConfig.RING_CYCLE) / YoinkConfig.RING_CYCLE
end

-- catch rolls (Phase 10): 50 mutations, each rarer and stronger than the last.
-- Mutation i: 1 in 12 x 1.27^(i-1) (Shiny 1 in 12 ... Infinity ~1 in 1.5M), coins x 1.4 x 1.14^(i-1).
-- About 4 in 10 catches get one. Golden (#5, ~1 in 31) and Rainbow (#14, ~1 in 269) keep their names.
-- Checked rarest first; luck divides every OneIn.
local MUTATION_NAMES = {
	{ "Shiny", "#FFF6B0" }, { "Leafy", "#7CFF6B" }, { "Bubbly", "#9BE7FF" }, { "Fuzzy", "#E8C9A0" }, { "Golden", "#FFD23F" },
	{ "Frosty", "#BFF3FF" }, { "Toasty", "#FF9B4A" }, { "Sparkly", "#FFE9FF" }, { "Minty", "#8CFFD0" }, { "Candy", "#FF9BD0" },
	{ "Silver", "#D9DEE8" }, { "Crystal", "#A8E8FF" }, { "Neon", "#39FF88" }, { "Rainbow", "#FF7BE0" }, { "Shadow", "#7A6A9A" },
	{ "Lava", "#FF5A1F" }, { "Ocean", "#2E9BFF" }, { "Electric", "#FFF23A" }, { "Pixel", "#5AF0C8" }, { "Ghostly", "#E6F0FF" },
	{ "Starry", "#FFE680" }, { "Diamond", "#B9F2FF" }, { "Ruby", "#FF3355" }, { "Emerald", "#2BD97A" }, { "Sapphire", "#3366FF" },
	{ "Toxic", "#A6FF00" }, { "Glitch", "#FF00E6" }, { "Plasma", "#C04BFF" }, { "Aurora", "#6BFFD8" }, { "Galaxy", "#8A5BFF" },
	{ "Lunar", "#E0E6FF" }, { "Solar", "#FFB52E" }, { "Comet", "#9FD8FF" }, { "Nebula", "#FF6BD5" }, { "Phantom", "#B8A8FF" },
	{ "Prism", "#FFFFFF" }, { "Royal", "#B07CFF" }, { "Ancient", "#D9B26B" }, { "Runic", "#4BE3FF" }, { "Celestial", "#FFF0A0" },
	{ "Infernal", "#FF2A00" }, { "Angelic", "#FFFBE0" }, { "Void", "#5A3A8A" }, { "Cosmic", "#7A5CFF" }, { "Quantum", "#00FFD5" },
	{ "Eternal", "#FFD9F0" }, { "Divine", "#FFE45C" }, { "Supreme", "#FF4FA3" }, { "Omega", "#C8FF3A" }, { "Infinity", "#FF7BE0" },
}
YoinkConfig.Mutations = {} -- rarest first: { Name, OneIn, Mult, Color, Rank (1 = most common) }
YoinkConfig.MutationRank = {} -- [name] = 1..50
local mutationByName = {}
for i, e in MUTATION_NAMES do
	local oneIn = math.floor(12 * 1.27 ^ (i - 1) + 0.5)
	local mult = math.floor(1.4 * 1.14 ^ (i - 1) * 10 + 0.5) / 10
	local mu = { Name = e[1], OneIn = oneIn, Mult = mult, Color = e[2], Rank = i }
	table.insert(YoinkConfig.Mutations, 1, mu)
	YoinkConfig.MutationRank[e[1]] = i
	mutationByName[e[1]] = mu
end
function YoinkConfig.Mutation(name: string?)
	return name and mutationByName[name] or nil
end
function YoinkConfig.MutationColor(name: string?): Color3?
	local mu = name and mutationByName[name]
	return mu and Color3.fromHex(mu.Color) or nil
end
YoinkConfig.PERFECT_MUTATION_BOOST = 3 -- perfect yoink makes mutations 3x as likely

-- 10 sizes (Weight out of 100; OneIn for the reveal). Coins x Mult. Model scale is softened (CritterScale).
-- v160 (owner: "make tiny small and normal a lot less common"): Tiny 18 -> 4, Small 26 -> 8, Normal 30 -> 16; Big and
-- Large take most of it (37, 22), Huge 3 -> 8, Giant 1.2 -> 3, Massive 0.5 -> 1.2, Colossal 0.2 -> 0.5, Titanic 0.1 -> 0.3
YoinkConfig.Sizes = {
	{ Name = "Tiny", Weight = 4, Mult = 0.6 },
	{ Name = "Small", Weight = 8, Mult = 0.8 },
	{ Name = "Normal", Weight = 16, Mult = 1 },
	{ Name = "Big", Weight = 37, Mult = 1.25 },
	{ Name = "Large", Weight = 22, Mult = 1.5 },
	{ Name = "Huge", Weight = 8, Mult = 2 },
	{ Name = "Giant", Weight = 3, Mult = 3 },
	{ Name = "Massive", Weight = 1.2, Mult = 5 },
	{ Name = "Colossal", Weight = 0.5, Mult = 8 },
	{ Name = "Titanic", Weight = 0.3, Mult = 15 },
}
for _, s in YoinkConfig.Sizes do s.OneIn = math.max(1, math.floor(100 / s.Weight + 0.5)) end
function YoinkConfig.Size(name: string?)
	for _, s in YoinkConfig.Sizes do
		if s.Name == name then return s end
	end
	return nil
end
-- how big the model looks in your pond / hand. v157 (owner: "have the size display when an animal is in the
-- pond"): you can SEE the size now, Tiny 0.7x ... Titanic 4x (was 0.9x ... 1.35x).
-- v161 (owner: "make the animals in the pond apply the size that is given when they come out of the egg"): the
-- critter in your pond is as many times bigger as its egg grew in the hatch (CatchCinema uses this same table)
-- 2026-12-22 (owner: "Reduce the size by 0.75 for the top 5 sizes of animals, scale it down slightly for the rest,
-- don't let them be tooo big"): Huge ... Titanic x0.75 (were 10 / 15 / 22 / 32 / 45), Big and Large x0.9 (were 2.2 /
-- 4.6). Coins (Mult) and odds are unchanged. In the pond the biggest ones are squeezed further (PondScale below).
YoinkConfig.SizeScale = { Tiny = 0.6, Small = 0.8, Normal = 1, Big = 2, Large = 4.1, Huge = 7.5, Giant = 11.25,
	Massive = 16.5, Colossal = 24, Titanic = 33.75 }
function YoinkConfig.CritterScale(sizeName: string?): number
	return YoinkConfig.SizeScale[sizeName or "Normal"] or 1
end
-- 2026-12-22: the size a critter gets IN THE POND. `extent` = its longest side at scale 1 (studs). Up to POND_FIT_START
-- studs it is the plain size; above that the growth is softened (power POND_FIT_POWER), so every size step still looks
-- bigger than the one below, and nothing is longer than POND_FIT_MAX studs (x the pond's LookScale, bigger ponds fit
-- bigger critters). A median critter (4.8 studs): Large 16, Huge 21, Giant 25, Massive 29, Colossal 34, Titanic 39 studs
-- long (the pond with its rim is about 60 across, the water ~40). Before: Titanic was ~215 studs (T-Rex ~400).
YoinkConfig.POND_FIT_START = 14
YoinkConfig.POND_FIT_POWER = 0.42
YoinkConfig.POND_FIT_MAX = 48 -- the biggest kinds (T-Rex 8.8 studs): Massive 37, Colossal 44, Titanic 48
function YoinkConfig.PondScale(scale: number, extent: number, lookScale: number?): number
	local k = lookScale or 1
	local start, max = YoinkConfig.POND_FIT_START * k, YoinkConfig.POND_FIT_MAX * k
	local long = math.max(extent, 0.1) * scale
	if long <= start then return scale end
	local fit = math.min(start * (long / start) ^ YoinkConfig.POND_FIT_POWER, max)
	return scale * fit / long
end

-- 2026-12-16 (owner: "Remove decor from the game completely"): the pond decorations, their buffs, Blooms and
-- respawn times were removed here. DataService migrateDecor refunds old saves in coins.

-- helpful items (Phase 6): power-ups, used the moment you win the tug (ITEM_TUG seconds)
YoinkConfig.Items = {
	LuckyClover = { Display = "Lucky Clover", Emoji = "🍀", Weight = 30, Seconds = 120, Color = Color3.fromRGB(80, 220, 90) },
	SpeedyFly = { Display = "Speedy Fly", Emoji = "⚡", Weight = 25, Seconds = 60, Color = Color3.fromRGB(255, 230, 60) },
	MagnetMoth = { Display = "Magnet Moth", Emoji = "🧲", Weight = 15, Seconds = 45, Color = Color3.fromRGB(220, 80, 255) }, -- tugs bugs in for you
	StickyHoney = { Display = "Sticky Honey", Emoji = "🍯", Weight = 15, Color = Color3.fromRGB(255, 170, 30) }, -- next catch wins itself (session 32)
	CoinBag = { Display = "Coin Bag", Emoji = "💰", Weight = 15, Seconds = 60, Color = Color3.fromRGB(255, 210, 60) }, -- 60 s of your income
}
YoinkConfig.LUCKY_CLOVER_MULT = 2 -- mutations x2 as likely
YoinkConfig.SPEEDY_FLY_MULT = 1.6 -- walk speed
YoinkConfig.MAGNET_INTERVAL = 0.1 -- how often the moth / Auto-Yoink looks for a bug (each one still takes a full tug)
YoinkConfig.HONEY_START = 0.5 -- Sticky Honey: the tug starts half won...
YoinkConfig.HONEY_FILL = 0.6 -- ...and fills itself (per second) to a win, no pulling (session 32)
YoinkConfig.COIN_BAG_MIN = 50

-- how many of each thing live in a spawn area
YoinkConfig.Spawning = {
	-- v163g: the starter ring round Grandpa Toad's pond; 3 critters (was 1) so "Catch a Critter!" always has one close
	Tutorial = { Bugs = 7, Critters = 3, GoldenChance = 0 },
	Default = { Bugs = 7, Critters = 2, Items = 1, GoldenChance = 0.06 }, -- 7 per 50x50 area, but 21 areas (12 marsh, 9 garden) so they cover the whole map
	-- 2026-12-16 (owner: "2 spawns that can be a speed fly, bug, or magnet moth or luck or honey for every critter ...
	-- Only 2 of them spawn around each critter, and each critter spawns a certain distance from each other"):
	-- every area except Tutorial has Critters clusters: a critter + PICKUPS_PER_CRITTER pickups PICKUP_MIN..PICKUP_MAX
	-- studs round it (Default Bugs / Items above and ClimbConfig's Bugs are no longer used). A pickup is a power-up
	-- (Items odds) ITEM_SHARE of the time (1/8 = the old 7 bugs : 1 item), else a bug. Tutorial keeps Bugs = 7.
	PICKUPS_PER_CRITTER = 2,
	-- 2026-12-17 (owner: "slightly trim the number of characters at the base platform"): the ground floors looked
	-- crowded. From zone GROUND_THIN_FROM up (the Garden and every island), a zone's ground areas take their critter
	-- count by turns from GROUND_THIN, in name order: 1, 2, 1, 2 ... An island's six areas hold 9 critters (were 12) and
	-- with the hill foot's 2 the floor has 11 (was 14); the Garden's nine areas hold 13 (were 18), 15 with the foot (was
	-- 20). Every area keeps at least one. Each critter still brings its 2 pickups, so bugs and power-ups thin by the
	-- same share. Climb ledges, the Lily Marsh and the tutorial ring are unchanged. { 2 } = as before.
	GROUND_THIN_FROM = 2,
	GROUND_THIN = { 1, 2 },
	-- critters in a climb hill's foot box (Tier0) by zone, where ClimbConfig's 2 don't fit: Arctic's floor only has room
	-- for an 8-stud box 10 studs from its pines
	FOOT_CRITTERS = { [6] = 1 },
	ITEM_SHARE = 1 / 8,
	PICKUP_MIN = 4,
	PICKUP_MAX = 10,
	CRITTER_GAP = 20, -- studs between a player's critters (less in an area too small for its count)
	CRITTER_TRIES = 24, -- good spots tried for each critter
	-- 2026-12-16 (owner: "nothing can spawn within a certain radius of the portal or the shop ... critters and flies don't
	-- spawn near anything else like decor or the shop or the portal"): studs kept clear past a portal's / shop's edge, and
	-- round any other object (trees, rocks, fences, signs, ponds, docks, the gym, grapple posts, boards, props)
	PORTAL_CLEAR = 25,
	SHOP_CLEAR = 25,
	-- 2026-12-16 ground floors (lead's call): the islands under Map.Future have six spawn areas, a portal, a shop and the
	-- decor on one half-round floor, and 25 left no room for an even spread. There the gap is FUTURE_CLEAR studs between
	-- the portal's / shop's circle and the critter's BODY (FUTURE_BODY = how far that zone's biggest critter reaches from
	-- its middle at the largest wild scale, 2.4). The start island and the Garden keep the 25s. Raise FUTURE_CLEAR for more room.
	FUTURE_CLEAR = 12,
	FUTURE_BODY = { [3] = 6.5, [4] = 9.4, [5] = 8.1, [6] = 9.4, [7] = 7.3, [8] = 8.9, [9] = 9.4, [10] = 11.8, [11] = 9.4, [12] = 10.2, [13] = 9.4, [14] = 6.8, [15] = 10.2 },
	OBJECT_CLEAR = 10,
	-- 2026-12-16 (owner: "Don't let spawns happen too close to the area where you have to grapple or where you have to
	-- get off the ledge"): no critter / bug / power-up within GRAPPLE_START_CLEAR studs (flat) of a grapple's Start pad
	-- or GRAPPLE_LANDING_CLEAR of its Landing pad (Garden G1-G4 and every islet route; only at the pad's own height,
	-- +-GRAPPLE_CLEAR_DY), nor within LEDGE_EDGE_CLEAR studs of a climb ledge's open edge (a drop of 4+ studs).
	-- GRAPPLE_CLEAR_BY_TIER: smaller radii for one ledge's spawn area (key = ledge number) if it can't fit its critters.
	GRAPPLE_START_CLEAR = 18,
	GRAPPLE_LANDING_CLEAR = 12,
	GRAPPLE_CLEAR_DY = 12,
	LEDGE_EDGE_CLEAR = 8,
	GRAPPLE_CLEAR_BY_TIER = {},
	RESPAWN_MIN = 1,
	RESPAWN_MAX = 3,
	-- items come back slower (they're the rare finds)
	ITEM_RESPAWN = { 45, 90 },
}

return YoinkConfig
