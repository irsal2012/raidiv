--!strict
-- Zone generation tuning (Harbor). See Logic/ZoneLayout.luau.

return table.freeze({
	RoomCount = 10,
	-- Doors added after the tree is built, creating loops to escape through.
	ExtraDoors = 2,
	-- Grid bounds in rooms, both axes. The start room is (0, 0), under the shaft.
	MinCoord = -3,
	MaxCoord = 3,
	-- Relic spawn points per room. Dead ends hold more: that's the greed pull.
	SpawnsStart = 1,
	SpawnsNormal = 3,
	SpawnsDeadEnd = 5,
	-- Lurkers hide in wall vents in this many rooms (never the start room or its neighbours).
	LurkerCount = 2,
	-- Relative odds for grey-box room modules (not used for the start room).
	RoomKindWeights = table.freeze({ plain = 3, pillars = 2, crates = 2 }),
	-- Looks (Util/RoomDressing). The start room is always the first; the rest are dealt out so
	-- every theme appears before any repeats.
	StartTheme = "reef",
	Themes = table.freeze({ "reef", "crystal", "temple", "kelp", "biolume", "wreck", "treasury" } :: { string }),
	-- A refilled relic spot must have been empty this long, with no diver this close.
	RelicRefillSeconds = 60,
	RelicRefillClearStuds = 55,
	-- The same for things taken off the floor (FloorItemService): the better, the slower.
	FloorRefillSeconds = table.freeze({
		Common = 90,
		Uncommon = 240,
		Rare = 480,
	} :: { [string]: number }),
	FloorRefillClearStuds = 40,
})
