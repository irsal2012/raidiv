--!strict
-- Everything equippable for looks. Two kinds:
--   `price`: bought with Pearls (0 = everyone owns it).
--   `pass`:  bought with Robux through the game pass of that key in Config/Monetization. The
--            server asks Roblox who owns it; Pearls and Coins can never buy one.
-- Colors are RGB arrays so this module stays free of Roblox types (Lune tests).

export type Cosmetic = {
	id: string,
	slot: string, -- equip slot: "lamp", "trail", "tail", "back" or "head"
	name: string,
	price: number?, -- Pearls
	pass: string?, -- key in Monetization.GamePasses
	color: { number },
	color2: { number }?, -- second colour of a trail, tail or accessory
	style: string?, -- trail look: "ribbon", "bubbles", "sparkle" or "rainbow"
	speedBonus: number?, -- fraction added to swim speed while equipped (tails)
}

local catalog: { Cosmetic } = {
	{ id = "lamp_standard", slot = "lamp", name = "Standard Lamp", price = 0, color = { 255, 244, 214 } },
	{ id = "lamp_teal", slot = "lamp", name = "Abyss Teal", price = 150, color = { 60, 230, 210 } },
	{ id = "lamp_amber", slot = "lamp", name = "Harbor Amber", price = 150, color = { 255, 170, 60 } },
	{ id = "lamp_violet", slot = "lamp", name = "Deep Violet", price = 250, color = { 170, 110, 255 } },
	{ id = "lamp_crimson", slot = "lamp", name = "Crimson Signal", price = 400, color = { 255, 60, 70 } },

	-- Swimming trails
	{
		id = "trail_bubbles",
		slot = "trail",
		name = "Bubble Stream",
		pass = "TrailBubbles",
		color = { 200, 245, 255 },
		color2 = { 120, 210, 255 },
		style = "bubbles",
	},
	{
		id = "trail_coral",
		slot = "trail",
		name = "Coral Sunset",
		pass = "TrailCoral",
		color = { 255, 120, 110 },
		color2 = { 255, 190, 90 },
		style = "ribbon",
	},
	{
		id = "trail_aurora",
		slot = "trail",
		name = "Aurora",
		pass = "TrailAurora",
		color = { 80, 255, 190 },
		color2 = { 150, 100, 255 },
		style = "ribbon",
	},
	{
		id = "trail_gold",
		slot = "trail",
		name = "Golden Wake",
		pass = "TrailGold",
		color = { 255, 215, 90 },
		color2 = { 255, 245, 190 },
		style = "sparkle",
	},
	{
		id = "trail_rainbow",
		slot = "trail",
		name = "Rainbow Tide",
		pass = "TrailRainbow",
		color = { 255, 80, 120 },
		color2 = { 90, 130, 255 },
		style = "rainbow",
	},

	-- Mermaid tails
	{
		id = "tail_mermaid",
		slot = "tail",
		name = "Mermaid Tail",
		pass = "MermaidTail",
		color = { 40, 190, 180 },
		color2 = { 120, 240, 220 },
		speedBonus = 0.1,
	},
	{
		id = "tail_royal",
		slot = "tail",
		name = "Royal Leviathan Tail",
		pass = "RoyalTail",
		color = { 110, 60, 200 },
		color2 = { 255, 205, 80 },
		speedBonus = 0.1,
	},

	-- Accessories
	{
		id = "head_coral",
		slot = "head",
		name = "Coral Crown",
		pass = "CoralCrown",
		color = { 255, 110, 130 },
		color2 = { 255, 225, 170 },
	},
	{
		id = "back_manta",
		slot = "back",
		name = "Manta Wings",
		pass = "MantaWings",
		color = { 30, 60, 110 },
		color2 = { 80, 220, 255 },
	},
	{
		id = "back_seraph",
		slot = "back",
		name = "Abyssal Seraph Wings",
		pass = "SeraphWings",
		color = { 255, 240, 200 },
		color2 = { 160, 110, 255 },
	},
}

return table.freeze(catalog)
