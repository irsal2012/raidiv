--!strict
-- Gear upgrade tracks: 5 tracks x 5 levels. Placeholder numbers.
-- `values[n]` is the stat at level n; `costs[n]` is the Coin price to reach level n
-- (costs[1] is 0 because level 1 is the starting level).

export type TrackKey = "tank" | "fins" | "lamp" | "sonar" | "suit"

export type Track = {
	displayName: string,
	description: string,
	stat: string,
	unit: string, -- follows the number, so it brings its own space
	values: { number },
	costs: { number },
}

local tracks: { [string]: Track } = {
	tank = {
		displayName = "Oxygen Tank",
		description = "More air, so you can stay down longer.",
		stat = "oxygenCapacity", -- seconds of air at base drain
		unit = "s air",
		values = { 180, 210, 245, 285, 330 },
		costs = { 0, 250, 700, 1600, 3500 },
	},
	fins = {
		displayName = "Fins",
		description = "Swim faster, loaded or not.",
		stat = "swimSpeed", -- studs/second
		unit = " speed",
		values = { 16, 17.5, 19, 20.5, 22 },
		costs = { 0, 200, 600, 1400, 3000 },
	},
	lamp = {
		displayName = "Lamp",
		description = "Light up more of every room.",
		stat = "lampRange", -- studs; SpotLight.Range caps at 60
		unit = " range",
		values = { 28, 34, 42, 50, 60 },
		costs = { 0, 150, 500, 1200, 2600 },
	},
	sonar = {
		-- Profile starts sonar at level 0 (not owned). Level 1 must be bought.
		displayName = "Sonar",
		description = "Pings treasure through walls every few seconds.",
		stat = "sonarRange", -- studs
		unit = " range",
		values = { 40, 60, 80, 105, 130 },
		costs = { 400, 700, 1300, 2400, 4500 },
	},
	suit = {
		-- OPEN QUESTION: the design doc doesn't define what the suit upgrades.
		-- Assumed: depth rating that gates deeper zones.
		displayName = "Dive Suit",
		description = "Not for sale yet.",
		stat = "maxDepth", -- meters
		unit = "m",
		values = { 50, 80, 120, 170, 230 },
		costs = { 0, 500, 1200, 2800, 6000 },
	},
}

local Gear = {}

Gear.Tracks = table.freeze(tracks)
Gear.MaxLevel = 5

-- Tracks sold in the shop, in display order: they lead its Power-Ups list. The suit joins once
-- its effect is decided (doc/06 §4). Carrying capacity is Config/Backpack.
local shop: { string } = { "tank", "fins", "lamp", "sonar" }
Gear.Shop = table.freeze(shop)

function Gear.valueAt(track: string, level: number): number?
	return tracks[track].values[level]
end

-- Cost to go from `currentLevel` to `currentLevel + 1`, or nil if maxed.
function Gear.nextCost(track: string, currentLevel: number): number?
	return tracks[track].costs[currentLevel + 1]
end

return table.freeze(Gear)
