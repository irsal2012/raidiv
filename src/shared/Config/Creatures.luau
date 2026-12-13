--!strict
-- Creature tuning. Speeds are studs/second; compare with Config/Swim.luau and the fins track.
--
-- There are exactly two jellyfish in the zone: one Stinger and one Drifter. Each has its own nest
--   (CreatureService), so a killed one comes back and there is never a third.
-- Stinger: small electric jellyfish. Weak, slow, the first thing worth fighting.
-- Drifter: big jellyfish. Clearly slower than an unloaded starter diver's normal swim, so
--   swimming away works; a loaded diver has to sprint, drop loot or kill the lamp.
-- Lurker: hides in a wall vent and lunges at noise in its own room. The lunge goes to where
--   the noise was, after a visible windup, so an alert diver can dodge it.
-- Warden: rare boss drawn by heavy loot. An unloaded diver outruns it, a full-bag diver
--   can't even when sprinting: drop loot, fight with friends, or die.
--
-- Combat: touching a creature costs attackDamage health (out of 100), at most once per
-- attackCooldown; jellyfish also drift back for a moment after a sting. Killing one drops
-- dropRelic, and the same creature returns after RespawnSeconds.

return table.freeze({
	RespawnSeconds = 60,
	-- Only the top damage dealer can take a fresh trophy for this long; then anyone can.
	DropReservedSeconds = 45,
	-- With the one Drifter this makes two jellyfish.
	StingerCount = 1,

	Stinger = table.freeze({
		displayName = "Stinger",
		size = 3,
		maxHealth = 45,
		attackDamage = 15,
		attackCooldown = 1.6,
		recoilSeconds = 1.2,
		stunSeconds = 10,
		dropRelic = "StingerBarb",
		patrolSpeed = 4.5,
		investigateSpeed = 6,
		chaseSpeed = 10,
		returnSpeed = 5,
		lightSightRange = 28,
		darkSenseRange = 8,
		hearingMultiplier = 1,
		catchRange = 3.5,
		searchSeconds = 3,
	}),
	Drifter = table.freeze({
		displayName = "Drifter",
		size = 6,
		maxHealth = 140,
		attackDamage = 40,
		attackCooldown = 2,
		recoilSeconds = 1.6,
		stunSeconds = 10,
		dropRelic = "JellyHeart",
		patrolSpeed = 5,
		investigateSpeed = 8.5,
		chaseSpeed = 12,
		returnSpeed = 7,
		lightSightRange = 55, -- sees a diver with the lamp on from this far (needs line of sight)
		darkSenseRange = 10, -- notices a diver with the lamp off only this close
		hearingMultiplier = 2, -- applied to every noise radius
		catchRange = 4.5,
		searchSeconds = 4,
	}),
	Lurker = table.freeze({
		displayName = "Lurker",
		size = 4,
		maxHealth = 180,
		attackDamage = 55,
		attackCooldown = 2,
		recoilSeconds = 0,
		stunSeconds = 6,
		dropRelic = "EelFang",
		hearingMultiplier = 2.5,
		windupSeconds = 0.9,
		lungeSpeed = 38,
		lungeRange = 30, -- max distance from its vent
		retreatSpeed = 9,
		cooldownSeconds = 6,
		catchRange = 5,
	}),
	Warden = table.freeze({
		displayName = "The Warden",
		size = 10,
		maxHealth = 900,
		attackDamage = 70,
		attackCooldown = 2.2,
		recoilSeconds = 0.8,
		stunSeconds = 3, -- a boss shrugs the stun gun off quickly
		dropRelic = "WardensLure",
		patrolSpeed = 7,
		huntSpeed = 11,
		chaseSpeed = 14,
		sightRange = 45,
		catchRange = 7,
		spawnCheckSeconds = 10,
		spawnChance = 0.35,
		-- "Heavy" means a backpack at least this full, or carrying at least this many Coins of loot.
		heavyLoadFraction = 0.7,
		heavyValue = 1000,
		lingerSeconds = 20, -- leaves after this long with nobody heavy to hunt
		repathSeconds = 1.5,
	}),
})
