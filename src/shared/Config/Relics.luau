--!strict
-- Relic definitions, rarity tiers and mutations: the 30 Harbor relics for launch (doc/01 §5),
-- plus rare treasures, clam pearls, monster trophies and the things lying about on the floor.
-- Keys are saved in player data (inventory, collection, base displays): never rename or remove
-- one, only add. `shape` is the grey-box placeholder until real models exist (doc/07 §4).

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"
-- Where a relic comes from. "zone" relics lie in the rooms; the others never spawn there.
export type Source = "zone" | "clam" | "monster" | "floor"
export type Mutation = "Glowing" | "Barnacled" | "Gilded" | "Cursed"

export type RelicDef = {
	displayName: string,
	rarity: Rarity,
	value: number, -- base Coins
	weight: number, -- slows swimming and drains air; every relic takes one backpack slot
	noise: number, -- studs; creatures within this radius hear pickup/drop
	shape: Shape?, -- placeholder part shape; Block if unset
	source: Source?, -- "zone" if unset
}

export type Shape = "Block" | "Ball" | "Cylinder" | "Wedge"

local Relics = {}

-- Relative spawn weights, not percentages.
Relics.RaritySpawnWeights = table.freeze({
	Common = 60,
	Uncommon = 25,
	Rare = 10,
	Epic = 4,
	Legendary = 1,
	Mythic = 0.15,
} :: { [Rarity]: number })

-- Soft glow around world relics, in studs. Short on purpose: the lamp should still matter
-- from across a room (doc/07 §1), but rarer loot draws the eye a little farther.
Relics.GlowRange = table.freeze({
	Common = 4,
	Uncommon = 5,
	Rare = 6,
	Epic = 8,
	Legendary = 12,
	Mythic = 16,
} :: { [Rarity]: number })
Relics.GlowBrightness = 0.8
-- Mutated relics glow brighter and farther.
Relics.MutationGlowBonus = 3

Relics.RarityOrder = table.freeze({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" } :: { Rarity })

-- Chance any spawned relic rolls a mutation (design: ~1-3%).
Relics.MutationChance = 0.02

Relics.Mutations = table.freeze({
	Glowing = { valueMultiplier = 2 },
	Barnacled = { valueMultiplier = 1.5 },
	Gilded = { valueMultiplier = 3 },
	Cursed = { valueMultiplier = 4 },
} :: { [Mutation]: { valueMultiplier: number } })

Relics.MutationOrder = table.freeze({ "Glowing", "Barnacled", "Gilded", "Cursed" } :: { Mutation })

Relics.Defs = table.freeze({
	-- Common (10)
	RustyCompass = {
		displayName = "Rusty Compass",
		rarity = "Common",
		value = 15,
		weight = 1,
		noise = 8,
		shape = "Cylinder",
	},
	CrackedTeacup = {
		displayName = "Cracked Teacup",
		rarity = "Common",
		value = 12,
		weight = 1,
		noise = 10,
		shape = "Cylinder",
	},
	BentSpoon = { displayName = "Bent Spoon", rarity = "Common", value = 10, weight = 1, noise = 8, shape = "Wedge" },
	GlassFloat = {
		displayName = "Glass Fishing Float",
		rarity = "Common",
		value = 14,
		weight = 1,
		noise = 12,
		shape = "Ball",
	},
	CopperCoin = {
		displayName = "Copper Coin",
		rarity = "Common",
		value = 12,
		weight = 1,
		noise = 6,
		shape = "Cylinder",
	},
	BrokenPocketWatch = {
		displayName = "Broken Pocket Watch",
		rarity = "Common",
		value = 16,
		weight = 1,
		noise = 8,
		shape = "Cylinder",
	},
	SodaBottle = {
		displayName = "Old Soda Bottle",
		rarity = "Common",
		value = 10,
		weight = 1,
		noise = 10,
		shape = "Cylinder",
	},
	FishingReel = {
		displayName = "Fishing Reel",
		rarity = "Common",
		value = 15,
		weight = 2,
		noise = 10,
		shape = "Cylinder",
	},
	RopeCleat = { displayName = "Rope Cleat", rarity = "Common", value = 13, weight = 2, noise = 12, shape = "Wedge" },
	OldBoot = {
		displayName = "Waterlogged Boot",
		rarity = "Common",
		value = 10,
		weight = 2,
		noise = 8,
		shape = "Wedge",
	},
	-- Uncommon (8)
	BrassBell = { displayName = "Brass Bell", rarity = "Uncommon", value = 45, weight = 3, noise = 20, shape = "Ball" },
	HarborLantern = { displayName = "Harbor Lantern", rarity = "Uncommon", value = 55, weight = 4, noise = 14 },
	WheelSpoke = {
		displayName = "Ship's Wheel Spoke",
		rarity = "Uncommon",
		value = 50,
		weight = 3,
		noise = 14,
		shape = "Cylinder",
	},
	PorcelainVase = {
		displayName = "Porcelain Vase",
		rarity = "Uncommon",
		value = 60,
		weight = 3,
		noise = 18,
		shape = "Cylinder",
	},
	SilverLocket = {
		displayName = "Silver Locket",
		rarity = "Uncommon",
		value = 65,
		weight = 1,
		noise = 8,
		shape = "Ball",
	},
	TelegraphKey = {
		displayName = "Telegraph Key",
		rarity = "Uncommon",
		value = 55,
		weight = 2,
		noise = 12,
		shape = "Wedge",
	},
	HelmetVisor = {
		displayName = "Diving Helmet Visor",
		rarity = "Uncommon",
		value = 60,
		weight = 4,
		noise = 16,
		shape = "Ball",
	},
	CannonBall = { displayName = "Cannonball", rarity = "Uncommon", value = 45, weight = 6, noise = 22, shape = "Ball" },
	-- Rare (6)
	SilverChalice = {
		displayName = "Silver Chalice",
		rarity = "Rare",
		value = 150,
		weight = 3,
		noise = 16,
		shape = "Cylinder",
	},
	CaptainsLogbook = { displayName = "Captain's Logbook", rarity = "Rare", value = 160, weight = 2, noise = 10 },
	GoldPocketWatch = {
		displayName = "Gold Pocket Watch",
		rarity = "Rare",
		value = 170,
		weight = 1,
		noise = 10,
		shape = "Cylinder",
	},
	Figurehead = {
		displayName = "Mermaid Figurehead",
		rarity = "Rare",
		value = 190,
		weight = 6,
		noise = 20,
		shape = "Wedge",
	},
	BronzeAstrolabe = {
		displayName = "Bronze Astrolabe",
		rarity = "Rare",
		value = 180,
		weight = 3,
		noise = 14,
		shape = "Cylinder",
	},
	JadeCompass = {
		displayName = "Jade Compass",
		rarity = "Rare",
		value = 165,
		weight = 2,
		noise = 12,
		shape = "Cylinder",
	},
	-- Epic (4)
	CaptainsSextant = {
		displayName = "Captain's Sextant",
		rarity = "Epic",
		value = 420,
		weight = 4,
		noise = 18,
		shape = "Wedge",
	},
	BellClapper = {
		displayName = "Cathedral Bell Clapper",
		rarity = "Epic",
		value = 450,
		weight = 6,
		noise = 26,
		shape = "Ball",
	},
	MayorsSeal = {
		displayName = "Sunken Mayor's Seal",
		rarity = "Epic",
		value = 480,
		weight = 2,
		noise = 12,
		shape = "Cylinder",
	},
	ClockworkSquid = {
		displayName = "Clockwork Squid",
		rarity = "Epic",
		value = 500,
		weight = 4,
		noise = 20,
		shape = "Ball",
	},
	-- Legendary (2)
	DrownedCrown = {
		displayName = "Drowned Crown",
		rarity = "Legendary",
		value = 1500,
		weight = 8,
		noise = 30,
		shape = "Cylinder",
	},
	HarborHeart = {
		displayName = "Heart of the Harbor",
		rarity = "Legendary",
		value = 1800,
		weight = 5,
		noise = 28,
		shape = "Ball",
	},

	-- Rare treasures ----------------------------------------------------------------------------
	GoldenConch = {
		displayName = "Golden Conch",
		rarity = "Rare",
		value = 240,
		weight = 2,
		noise = 12,
		shape = "Ball",
	},
	CrystalNautilus = {
		displayName = "Crystal Nautilus",
		rarity = "Epic",
		value = 580,
		weight = 3,
		noise = 14,
		shape = "Ball",
	},
	GoldenIdol = { displayName = "Golden Tide Idol", rarity = "Epic", value = 650, weight = 5, noise = 18 },
	AncientTablet = { displayName = "Tablet of the Deep", rarity = "Epic", value = 700, weight = 5, noise = 16 },
	PoseidonsTrident = {
		displayName = "Poseidon's Trident",
		rarity = "Legendary",
		value = 2600,
		weight = 6,
		noise = 26,
		shape = "Cylinder",
	},
	LeviathanEye = {
		displayName = "Leviathan's Eye",
		rarity = "Mythic",
		value = 8000,
		weight = 5,
		noise = 30,
		shape = "Ball",
	},
	StarOfAtlantis = {
		displayName = "Star of Atlantis",
		rarity = "Mythic",
		value = 10000,
		weight = 4,
		noise = 30,
		shape = "Ball",
	},

	-- Clam pearls (ClamService; odds in Config/Clams) -----------------------------------------------
	SeaPearl = {
		displayName = "Sea Pearl",
		rarity = "Rare",
		value = 380,
		weight = 1,
		noise = 8,
		shape = "Ball",
		source = "clam",
	},
	MoonPearl = {
		displayName = "Giant Moon Pearl",
		rarity = "Epic",
		value = 950,
		weight = 2,
		noise = 10,
		shape = "Ball",
		source = "clam",
	},
	RosePearl = {
		displayName = "Giant Rose Pearl",
		rarity = "Legendary",
		value = 3000,
		weight = 3,
		noise = 12,
		shape = "Ball",
		source = "clam",
	},
	BlackPearl = {
		displayName = "Black Abyss Pearl",
		rarity = "Mythic",
		value = 9000,
		weight = 3,
		noise = 14,
		shape = "Ball",
		source = "clam",
	},

	-- Monster trophies (dropped on a kill; see Config/Creatures) --------------------------------------
	StingerBarb = {
		displayName = "Electric Stinger Barb",
		rarity = "Rare",
		value = 340,
		weight = 2,
		noise = 8,
		shape = "Wedge",
		source = "monster",
	},
	JellyHeart = {
		displayName = "Luminous Jelly Soul",
		rarity = "Epic",
		value = 900,
		weight = 2,
		noise = 10,
		shape = "Ball",
		source = "monster",
	},
	EelFang = {
		displayName = "Abyssal Eel Fang",
		rarity = "Epic",
		value = 1200,
		weight = 2,
		noise = 10,
		shape = "Wedge",
		source = "monster",
	},
	WardensLure = {
		displayName = "The Warden's Lure",
		rarity = "Legendary",
		value = 5000,
		weight = 4,
		noise = 16,
		shape = "Ball",
		source = "monster",
	},

	-- Floor finds (the room dressing itself; see FloorItemService) -------------------------------------
	SeaStone = {
		displayName = "Smooth Sea Stone",
		rarity = "Common",
		value = 2,
		weight = 1,
		noise = 4,
		shape = "Ball",
		source = "floor",
	},
	KelpBundle = {
		displayName = "Bundle of Kelp",
		rarity = "Common",
		value = 3,
		weight = 1,
		noise = 3,
		shape = "Block",
		source = "floor",
	},
	Seashell = {
		displayName = "Spiral Seashell",
		rarity = "Common",
		value = 4,
		weight = 1,
		noise = 4,
		shape = "Ball",
		source = "floor",
	},
	Starfish = {
		displayName = "Painted Starfish",
		rarity = "Common",
		value = 5,
		weight = 1,
		noise = 3,
		shape = "Block",
		source = "floor",
	},
	SeaAnemone = {
		displayName = "Sea Anemone",
		rarity = "Common",
		value = 6,
		weight = 1,
		noise = 3,
		shape = "Cylinder",
		source = "floor",
	},
	TubeSponge = {
		displayName = "Tube Sponge",
		rarity = "Common",
		value = 6,
		weight = 1,
		noise = 3,
		shape = "Cylinder",
		source = "floor",
	},
	CoralBranch = {
		displayName = "Coral Branch",
		rarity = "Common",
		value = 8,
		weight = 1,
		noise = 5,
		shape = "Block",
		source = "floor",
	},
	BrainCoral = {
		displayName = "Brain Coral",
		rarity = "Common",
		value = 9,
		weight = 2,
		noise = 5,
		shape = "Ball",
		source = "floor",
	},
	Glowcap = {
		displayName = "Glowcap Mushroom",
		rarity = "Common",
		value = 9,
		weight = 1,
		noise = 4,
		shape = "Cylinder",
		source = "floor",
	},
	OldBarrel = {
		displayName = "Salvaged Barrel",
		rarity = "Uncommon",
		value = 28,
		weight = 5,
		noise = 16,
		shape = "Cylinder",
		source = "floor",
	},
	ClayUrn = {
		displayName = "Clay Urn",
		rarity = "Uncommon",
		value = 30,
		weight = 3,
		noise = 14,
		shape = "Cylinder",
		source = "floor",
	},
	CrystalShard = {
		displayName = "Glowing Crystal Shard",
		rarity = "Uncommon",
		value = 40,
		weight = 2,
		noise = 10,
		shape = "Wedge",
		source = "floor",
	},
	RustedAnchor = {
		displayName = "Rusted Anchor",
		rarity = "Uncommon",
		value = 60,
		weight = 8,
		noise = 22,
		shape = "Block",
		source = "floor",
	},
	CoinHeap = {
		displayName = "Heap of Old Coins",
		rarity = "Uncommon",
		value = 70,
		weight = 3,
		noise = 14,
		shape = "Ball",
		source = "floor",
	},
	GoldenUrn = {
		displayName = "Golden Urn",
		rarity = "Rare",
		value = 140,
		weight = 4,
		noise = 16,
		shape = "Cylinder",
		source = "floor",
	},
	TreasureChest = {
		displayName = "Sunken Treasure Chest",
		rarity = "Rare",
		value = 260,
		weight = 7,
		noise = 24,
		shape = "Block",
		source = "floor",
	},
	-- Surprise finds: now and then a floor spot turns one up (Config/Zone FloorLoot)
	SandDollar = {
		displayName = "Perfect Sand Dollar",
		rarity = "Common",
		value = 12,
		weight = 1,
		noise = 3,
		shape = "Cylinder",
		source = "floor",
	},
	SunkenDoubloon = {
		displayName = "Sunken Doubloon",
		rarity = "Uncommon",
		value = 50,
		weight = 1,
		noise = 6,
		shape = "Cylinder",
		source = "floor",
	},
	DriftPearl = {
		displayName = "Drift Pearl",
		rarity = "Uncommon",
		value = 68,
		weight = 1,
		noise = 5,
		shape = "Ball",
		source = "floor",
	},
	JeweledGoblet = {
		displayName = "Jeweled Goblet",
		rarity = "Epic",
		value = 600,
		weight = 3,
		noise = 14,
		shape = "Cylinder",
		source = "floor",
	},
	SirenMask = {
		displayName = "Siren Queen's Mask",
		rarity = "Legendary",
		value = 2400,
		weight = 4,
		noise = 16,
		shape = "Block",
		source = "floor",
	},
} :: { [string]: RelicDef })

return table.freeze(Relics)
