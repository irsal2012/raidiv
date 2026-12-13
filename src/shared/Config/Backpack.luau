--!strict
-- How many things a diver can carry. Bigger backpacks are permanent: bought once, with Coins or
-- with Robux (Config/Monetization products), saved in profile.backpack and never lost. Owning a
-- size includes every smaller one.

export type Tier = {
	slots: number,
	name: string,
	description: string,
	price: number, -- Coins
}

local tiers: { Tier } = {
	{ slots = 15, name = "Satchel", description = "Room for a few more finds on every dive.", price = 400 },
	{ slots = 25, name = "Salvage Pack", description = "Clear out a whole room in one trip.", price = 2500 },
	{ slots = 30, name = "Deep Hauler", description = "The Salvage Pack with extra side pockets.", price = 3500 },
	{
		slots = 100,
		name = "Leviathan Vault",
		description = "The biggest backpack ever made. Empty the deep.",
		price = 60000,
	},
}

return table.freeze({
	StartSlots = 10,
	Tiers = table.freeze(tiers),
	-- Every item takes one slot, but heavy ones still slow you down. A backpack weighs a diver down
	-- fully at this much weight per slot, so a bigger one also makes the same haul feel lighter.
	WeightPerSlot = 2,
	-- What the old Salvage Bag levels 1-5 became (Logic/Migrations). Nobody lost space.
	OldBagLevels = table.freeze({ 10, 15, 25, 25, 30 }),
})
