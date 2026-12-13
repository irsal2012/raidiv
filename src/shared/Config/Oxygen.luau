--!strict
-- Oxygen tuning. All values are placeholders until the Phase 1 playtest.

return table.freeze({
	-- Drain per second while idle/swimming normally. A starter tank (180) lasts about 2:35.
	BaseDrainPerSecond = 1.15,
	SprintDrainMultiplier = 1.75,
	-- Extra drain when fully weighed down (Logic/Backpack.load), as a fraction of base drain.
	FullLoadDrain = 0.25,
	-- Breathing audio intensifies below this fraction.
	LowOxygenThreshold = 0.25,
	-- Refill rate at stations / air pockets, per second.
	RefillPerSecond = 20,
})
