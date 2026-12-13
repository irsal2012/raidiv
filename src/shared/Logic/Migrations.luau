--!strict
-- Upgrades saved profiles from older versions of the game. Pure, so it's unit-tested.
-- MIGRATIONS[n] turns version n data into version n + 1. Add one whenever the profile shape
-- changes in a way ProfileStore's Reconcile() can't handle (renames, restructures).

local Migrations = {}

Migrations.Current = 2
-- What one Pearl was worth when Pearls were merged into Coins.
Migrations.CoinsPerPearl = 10

-- Version 2: one currency (Pearls became Coins) and permanent backpacks (were Salvage Bag levels).
local function toV2(data: any, backpackConfig: any)
	data.coins += (data.pearls or 0) * Migrations.CoinsPerPearl
	data.pearls = nil
	local old = backpackConfig.OldBagLevels[data.gear.bag or 1] or backpackConfig.StartSlots
	data.backpack = math.max(data.backpack or 0, old)
	data.gear.bag = nil
end

local STEPS: { [number]: (any, any) -> () } = { [1] = toV2 }

function Migrations.run(data: any, backpackConfig: any)
	while data.version < Migrations.Current do
		STEPS[data.version](data, backpackConfig)
		data.version += 1
	end
end

return Migrations
