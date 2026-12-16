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
		Dragonfly = "Epic", Grasshopper = "Epic", Beetle = "Legendary", Firefly = "Legendary", GoldenFly = "Mythic" }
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
-- tug seconds by rarity (critters and decor), and for power-up items
YoinkConfig.TugByRarity = { Common = 5, Uncommon = 5.5, Rare = 6.5, Epic = 7.5, Legendary = 9, Mythic = 11 }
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
do -- v158: the higher the island, the likelier its Rare / Epic / Legendary / Mythic (+30% per island past the Arctic)
	local RISE = { Rare = true, Epic = true, Legendary = true, Mythic = true }
	for _, c in YoinkConfig.Critters do
		if (c.Zone or 1) > 6 and RISE[c.Rarity] then c.Weight *= 1 + 0.3 * (c.Zone - 6) end
	end
end
do -- session 30: rare critters a bit easier to find (same boost as the bugs)
	local BOOST = { Rare = 1.7, Epic = 2.1, Legendary = 2.5, Mythic = 2.5 } -- (session 30b: a bit easier again)
	for _, c in YoinkConfig.Critters do c.Weight = (c.Weight or 0) * (BOOST[c.Rarity] or 1) end
end
YoinkConfig.RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
YoinkConfig.RARITY_COLORS = {
	Common = Color3.fromRGB(235, 235, 235), Uncommon = Color3.fromRGB(124, 255, 107), Rare = Color3.fromRGB(90, 180, 255),
	Epic = Color3.fromRGB(222, 150, 255), Legendary = Color3.fromRGB(255, 190, 40), Mythic = Color3.fromRGB(255, 70, 110),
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
YoinkConfig.SizeScale = { Tiny = 0.6, Small = 0.8, Normal = 1, Big = 2.2, Large = 4.6, Huge = 10, Giant = 15,
	Massive = 22, Colossal = 32, Titanic = 45 }
function YoinkConfig.CritterScale(sizeName: string?): number
	return YoinkConfig.SizeScale[sizeName or "Normal"] or 1
end

-- decorations (Phase 6): yoinked from the world, placed around your pond automatically (best first,
-- up to the pond size's DecorSlots, EconomyConfig.Pond.Sizes). Buff = what the decor boosts:
--   Coins   = +x% pond income      Luck    = mutations x(1 + x) as likely
--   Size    = Large/Huge x(1 + x) as likely      Offline = +x to the offline share (0.25 -> 0.35)
-- A Golden decor doubles its buff, a Rainbow one triples it. A duplicate (same or worse mutation) sells.
YoinkConfig.Decor = {
	LilyLamp = { Display = "Lily Lamp", Emoji = "🏮", Rarity = "Common", Weight = 26, Buff = "Coins", Value = 0.05 },
	TulipPatch = { Display = "Tulip Patch", Emoji = "🌷", Rarity = "Common", Weight = 22, Buff = "Luck", Value = 0.05 },
	GardenGnome = { Display = "Garden Gnome", Emoji = "🧙", Rarity = "Uncommon", Weight = 14, Buff = "Luck", Value = 0.10 },
	Sunflower = { Display = "Sunflower", Emoji = "🌻", Rarity = "Uncommon", Weight = 12, Buff = "Coins", Value = 0.08 },
	MushroomRing = { Display = "Mushroom Ring", Emoji = "🍄", Rarity = "Rare", Weight = 8, Buff = "Size", Value = 0.15 },
	FireflyJar = { Display = "Firefly Jar", Emoji = "🫙", Rarity = "Rare", Weight = 7, Buff = "Luck", Value = 0.18 },
	BirdBath = { Display = "Bird Bath", Emoji = "🪶", Rarity = "Rare", Weight = 5, Buff = "Offline", Value = 0.06 },
	FrogFountain = { Display = "Frog Fountain", Emoji = "⛲", Rarity = "Epic", Weight = 3, Buff = "Offline", Value = 0.10 },
	LotusLantern = { Display = "Lotus Lantern", Emoji = "🪷", Rarity = "Epic", Weight = 2, Buff = "Coins", Value = 0.20 },
	RoseArch = { Display = "Rose Arch", Emoji = "🌹", Rarity = "Epic", Weight = 1.5, Buff = "Size", Value = 0.30 },
	ToadStatue = { Display = "Golden Toad Statue", Emoji = "🗿", Rarity = "Legendary", Weight = 0.8, Buff = "Coins", Value = 0.35 },
	CrystalLily = { Display = "Crystal Lily", Emoji = "💎", Rarity = "Legendary", Weight = 0.5, Buff = "Luck", Value = 0.50 },
}
-- a mutated decor makes its buff stronger: Shiny x1.1 ... Golden x1.5, Rainbow x2.3 ... Infinity x6
function YoinkConfig.DecorMutationMult(mutation: string?): number
	local rank = mutation and YoinkConfig.MutationRank[mutation]
	return if rank then 1 + rank * 0.1 else 1
end
function YoinkConfig.DecorOneIn(name: string): number
	local d = YoinkConfig.Decor[name]
	if not d then return 1 end
	local total = 0
	for _, o in YoinkConfig.Decor do total += o.Weight end
	return math.max(1, math.floor(total / d.Weight + 0.5))
end
-- giant-flower Blooms are harder to reach, so they roll rarer decor: weight x this per rarity
YoinkConfig.BLOOM_RARITY_BOOST = { Common = 1, Uncommon = 1.5, Rare = 2.5, Epic = 3.5, Legendary = 4 }

-- "+5% coins", "+10% luck"... for the UI and notices
function YoinkConfig.DecorBuffText(name: string, mutation: string?): string
	local d = YoinkConfig.Decor[name]
	if not d then return "" end
	local v = d.Value * YoinkConfig.DecorMutationMult(mutation)
	local words = { Coins = "coins", Luck = "luck", Size = "big-critter chance", Offline = "offline earnings" }
	return "+" .. math.floor(v * 100 + 0.5) .. "% " .. (words[d.Buff] or d.Buff)
end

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
	OBJECT_CLEAR = 10,
	RESPAWN_MIN = 1,
	RESPAWN_MAX = 3,
	-- decor, items and blooms come back slower (they're the rare finds)
	ITEM_RESPAWN = { 45, 90 },
	DECOR_RESPAWN = { 120, 240 },
	BLOOM_RESPAWN = { 90, 180 },
}

return YoinkConfig
