--!strict
-- Giant clams. A closed clam has to be pried open (slow and noisy); it then gapes for a few
-- seconds, and the pearl must be grabbed before the shell snaps shut on your hand.

return table.freeze({
	Count = 3, -- rooms with a clam, never the start room
	PrySeconds = 2.5, -- prompt hold
	GrabSeconds = 0.5, -- prompt hold
	OpenSeconds = 4, -- how long the shell stays open
	PryNoise = 16, -- studs; creatures within this radius hear it
	SnapDamage = 20, -- to whoever pried it and is still within SnapRange when it shuts
	SnapRange = 6,
	RefillSeconds = 240, -- until an emptied clam grows a new pearl
	PromptRange = 9,
	Order = table.freeze({ "SeaPearl", "MoonPearl", "RosePearl", "BlackPearl" } :: { string }),
	Weights = table.freeze({
		SeaPearl = 68,
		MoonPearl = 25,
		RosePearl = 6,
		BlackPearl = 1,
	} :: { [string]: number }),
})
