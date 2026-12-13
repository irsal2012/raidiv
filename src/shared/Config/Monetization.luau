--!strict
-- Robux items (doc/04). Create each one in Creator Hub (your experience > Monetization >
-- Passes / Developer Products), then paste its ID here. An ID of 0 means "not created yet":
-- the item is hidden from the shop and ignored by the server.
-- Prices are the doc's suggestions; set the real price in Creator Hub.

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
			description = "Gold VIP name tag and bonus Pearls every day",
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
	-- Developer products (repeatable). Bigger packs give more Pearls per Robux.
	PearlPacks = table.freeze({
		table.freeze({ key = "Pearls100", id = 0, pearls = 100, price = 80 }),
		table.freeze({ key = "Pearls550", id = 0, pearls = 550, price = 400 }),
		table.freeze({ key = "Pearls1500", id = 0, pearls = 1500, price = 1000 }),
		table.freeze({ key = "Pearls3500", id = 0, pearls = 3500, price = 2200 }),
	}),
	VIPDailyPearls = 25,
	DeluxeBaseExtraSlots = 10,
})
