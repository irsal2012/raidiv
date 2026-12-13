--!strict
-- Robux items (doc/04). Create each one in Creator Hub (your experience > Monetization >
-- Passes / Developer Products), then paste its ID here. An ID of 0 means "not created yet":
-- the item can't be bought with Robux, is hidden from players, and is ignored by the server.
-- Prices are the doc's suggestions; set the real price in Creator Hub.
--
-- Game passes: looks and perks. Roblox remembers who owns them.
-- Products: coin packs, and the weapons and backpacks that also cost Coins. Their receipts are
-- handled by MonetizationService, and permanent ones are saved in the player's profile.

export type Product = {
	key: string,
	id: number,
	price: number, -- Robux
	kind: string, -- "coins", "weapon" or "backpack"
	coins: number?,
	item: string?, -- a weapon id in Config/Arsenal
	slots: number?, -- a size in Config/Backpack
}

local products: { Product } = {
	-- Weapons: the same ones the weapon stand sells for Coins.
	{ key = "Weapon_DiversKnife", id = 0, price = 49, kind = "weapon", item = "DiversKnife" },
	{ key = "Weapon_Cutlass", id = 0, price = 99, kind = "weapon", item = "Cutlass" },
	{ key = "Weapon_CoralBlade", id = 0, price = 249, kind = "weapon", item = "CoralBlade" },
	{ key = "Weapon_HarpoonGun", id = 0, price = 399, kind = "weapon", item = "HarpoonGun" },
	{ key = "Weapon_TideTrident", id = 0, price = 599, kind = "weapon", item = "TideTrident" },
	{ key = "Weapon_AbyssalGreatsword", id = 0, price = 999, kind = "weapon", item = "AbyssalGreatsword" },
	-- Backpacks.
	{ key = "Backpack_15", id = 0, price = 49, kind = "backpack", slots = 15 },
	{ key = "Backpack_25", id = 0, price = 199, kind = "backpack", slots = 25 },
	{ key = "Backpack_30", id = 0, price = 249, kind = "backpack", slots = 30 },
	{ key = "Backpack_100", id = 0, price = 1499, kind = "backpack", slots = 100 },
	-- Coin packs. Bigger packs give more Coins per Robux.
	{ key = "Coins1000", id = 0, price = 80, kind = "coins", coins = 1000 },
	{ key = "Coins5500", id = 0, price = 400, kind = "coins", coins = 5500 },
	{ key = "Coins15000", id = 0, price = 1000, kind = "coins", coins = 15000 },
	{ key = "Coins35000", id = 0, price = 2200, kind = "coins", coins = 35000 },
}

return table.freeze({
	-- Shop display order.
	PassOrder = table.freeze({
		"MermaidTail",
		"RoyalTail",
		"TrailBubbles",
		"TrailCoral",
		"TrailAurora",
		"TrailGold",
		"TrailRainbow",
		"CoralCrown",
		"MantaWings",
		"SeraphWings",
		"VIPDiver",
		"DeluxeBase",
	} :: { string }),
	GamePasses = table.freeze({
		DeluxeBase = table.freeze({
			id = 0,
			name = "Deluxe Base",
			price = 199,
			description = "+10 display pedestals at your base",
		}),
		VIPDiver = table.freeze({
			id = 0,
			name = "VIP Diver",
			price = 299,
			description = "Gold VIP name tag and 250 bonus Coins every day",
		}),
		-- Cosmetics (looks in Config/Cosmetics). Passes are permanent: Roblox remembers the owner.
		TrailBubbles = table.freeze({
			id = 0,
			name = "Bubble Stream Trail",
			price = 49,
			description = "A stream of bubbles behind you while you swim",
		}),
		TrailCoral = table.freeze({
			id = 0,
			name = "Coral Sunset Trail",
			price = 75,
			description = "A warm coral ribbon behind you while you swim",
		}),
		TrailAurora = table.freeze({
			id = 0,
			name = "Aurora Trail",
			price = 99,
			description = "Green and violet light behind you while you swim",
		}),
		TrailGold = table.freeze({
			id = 0,
			name = "Golden Wake Trail",
			price = 149,
			description = "Golden sparks behind you while you swim",
		}),
		TrailRainbow = table.freeze({
			id = 0,
			name = "Rainbow Tide Trail",
			price = 199,
			description = "Every colour of the reef behind you while you swim",
		}),
		MermaidTail = table.freeze({
			id = 0,
			name = "Mermaid Tail",
			price = 150,
			description = "Swim with a mermaid tail, 10% faster. Shows while swimming",
		}),
		CoralCrown = table.freeze({
			id = 0,
			name = "Coral Crown",
			price = 250,
			description = "A living crown of glowing coral",
		}),
		RoyalTail = table.freeze({
			id = 0,
			name = "Royal Leviathan Tail",
			price = 450,
			description = "Violet and gold tail, 10% faster. Shows while swimming",
		}),
		MantaWings = table.freeze({
			id = 0,
			name = "Manta Wings",
			price = 600,
			description = "Wide manta wings that ripple as you swim",
		}),
		SeraphWings = table.freeze({
			id = 0,
			name = "Abyssal Seraph Wings",
			price = 1200,
			description = "Six glowing wings. The rarest look in the harbor",
		}),
	}),
	Products = table.freeze(products),
	VIPDailyCoins = 250,
	DeluxeBaseExtraSlots = 10,
})
