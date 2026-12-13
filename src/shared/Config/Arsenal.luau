--!strict
-- Weapons and power-ups, bought with Coins and kept forever. Weapons can also be bought with
-- Robux (Config/Monetization products), which unlocks exactly the same thing. Prices and
-- effects are read on the server only; the client uses this table for display.
--
-- Weapons: damage per hit, reach in studs, seconds between hits, and how wide the swing is
-- (minimum dot product between the aim direction and the target).
-- Power-ups have levels; `values[n]` is the effect at level n and `costs[n]` the price of it.

export type Weapon = {
	id: string,
	name: string,
	description: string,
	price: number, -- Coins. Nobody starts with a weapon
	damage: number,
	range: number,
	cooldown: number,
	minDot: number,
	color: { number },
}

export type PowerUp = {
	id: string,
	name: string,
	description: string,
	unit: string,
	costs: { number },
	values: { number },
}

local weapons: { Weapon } = {
	{
		id = "DiversKnife",
		name = "Diver's Knife",
		description = "Your first weapon. Short, quick, and enough for a Stinger.",
		price = 300,
		damage = 10,
		range = 8,
		cooldown = 0.55,
		minDot = 0.35,
		color = { 190, 195, 200 },
	},
	{
		id = "Cutlass",
		name = "Salvager's Cutlass",
		description = "A pirate's favourite. Honest steel.",
		price = 900,
		damage = 20,
		range = 10,
		cooldown = 0.6,
		minDot = 0.35,
		color = { 215, 220, 230 },
	},
	{
		id = "CoralBlade",
		name = "Coral Blade",
		description = "Living coral, sharper than any forge could make it.",
		price = 3500,
		damage = 36,
		range = 11,
		cooldown = 0.6,
		minDot = 0.35,
		color = { 255, 120, 130 },
	},
	{
		id = "HarpoonGun",
		name = "Harpoon Gun",
		description = "Hits from across a room. Slow to reload.",
		price = 7500,
		damage = 60,
		range = 45,
		cooldown = 2,
		minDot = 0.93,
		color = { 120, 130, 140 },
	},
	{
		id = "TideTrident",
		name = "Tide Trident",
		description = "Long reach and a heavy hit.",
		price = 14000,
		damage = 62,
		range = 14,
		cooldown = 0.75,
		minDot = 0.5,
		color = { 70, 210, 220 },
	},
	{
		id = "AbyssalGreatsword",
		name = "Abyssal Greatsword",
		description = "Forged where no light reaches. Wardens fear it.",
		price = 35000,
		damage = 95,
		range = 13,
		cooldown = 0.75,
		minDot = 0.3,
		color = { 150, 90, 255 },
	},
}

local powerUps: { PowerUp } = {
	{
		id = "StunGun",
		name = "Stun Gun",
		description = "Freezes a jellyfish for 10 seconds. Higher levels recharge faster.",
		unit = "s recharge",
		costs = { 1500, 4000, 10000 },
		values = { 30, 25, 20 },
	},
	{
		id = "SwimFaster",
		name = "Swim Faster",
		description = "Permanent swimming speed. Doesn't change walking.",
		unit = "% speed",
		costs = { 1000, 3500, 9000 },
		values = { 5, 10, 15 },
	},
	{
		id = "ArmorPlating",
		name = "Armor Plating",
		description = "Stings and bites hurt less.",
		unit = "% less damage",
		costs = { 1200, 4000, 11000 },
		values = { 15, 30, 45 },
	},
	{
		id = "SecondWind",
		name = "Second Wind",
		description = "Once per dive, running out of air refills part of your tank instead.",
		unit = "% refill",
		costs = { 2500, 7000 },
		values = { 25, 40 },
	},
}

return table.freeze({
	Weapons = table.freeze(weapons),
	PowerUps = table.freeze(powerUps),
	StunRange = 40,
	StunMinDot = 0.9,
	-- Extra reach and earlier swings the server accepts, to cover latency.
	RangeSlack = 2.5,
	CooldownSlack = 0.08,
})
