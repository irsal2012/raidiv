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
	-- Anything taken from a room, relic or floor find, comes back this long after. Each spot holds
	-- one thing at a time, and waits if something dropped is lying on it.
	RespawnSeconds = 30,
	RespawnClearStuds = 2.5,
	-- What a floor spot may come back as (Logic/FloorLoot).
	FloorLoot = table.freeze({
		SurpriseChance = 0.06, -- any spot turning up something from Surprises
		Surprises = table.freeze({
			table.freeze({ key = "SandDollar", weight = 44 }),
			table.freeze({ key = "SunkenDoubloon", weight = 30 }),
			table.freeze({ key = "DriftPearl", weight = 20 }),
			table.freeze({ key = "JeweledGoblet", weight = 5 }),
			table.freeze({ key = "SirenMask", weight = 1 }),
		}),
		RareReturnChance = 0.3, -- a taken chest or golden urn coming back as itself...
		Humbler = table.freeze({ -- ...instead of as one of these
			table.freeze({ key = "ClayUrn", weight = 3 }),
			table.freeze({ key = "CoinHeap", weight = 2 }),
			table.freeze({ key = "SunkenDoubloon", weight = 2 }),
		}),
	}),
})
