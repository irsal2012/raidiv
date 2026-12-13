--!strict
-- First-time user experience (doc/01-game-design.md §4). Steps run in this order; the
-- banner shows `text` while a step is active. "done" means the tutorial is finished.

return table.freeze({
	Steps = table.freeze({ "dive", "relics", "escape", "sell", "upgrade", "base", "squad", "done" }),
	Text = table.freeze({
		dive = "Press DIVE to jump in",
		relics = "Swim down and grab the 3 glowing relics",
		escape = "Nice haul! Climb the yellow ladder before your air runs out",
		sell = "Open the gold counter and choose relics to sell",
		upgrade = "Spend your Coins at the SHOP: pick your first power-up",
		base = "Visit your base: show off your best finds here",
		squad = "Diving is better with friends. Tap SQUAD to team up or invite a friend",
	} :: { [string]: string }),
	RelicCount = 3,
	-- Glowing relics chosen so the three together afford the cheapest upgrade.
	RelicKeys = table.freeze({ "RustyCompass", "HarborLantern", "BrassBell" }),
	Mutation = "Glowing",
	SquadTipSeconds = 12,
	BaseReachDistance = 20,
})
