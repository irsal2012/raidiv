--!strict
-- Personal bases: five surface plots on a circle around the dive shaft, one per player, each
-- with display pedestals and a name sign facing the shaft. The circle is split into six equal
-- 60-degree steps; the leaderboard wall holds the north step and the plots hold the other five,
-- so every plot is the same distance from the shaft and from its neighbours, and none is
-- behind the boards. Set the place's Max Players to 5 so everyone gets a plot.

return table.freeze({
	Slots = 10, -- the Deluxe Base game pass adds 10 more (doc/04)
	PlotCount = 5,
	PlotSize = 30,
	Radius = 92, -- shaft center to plot center
	StepDegrees = 60,
	PedestalRange = 12, -- server-side check for pedestal prompts
})
