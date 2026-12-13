--!strict
-- Pure backpack rules. No Roblox APIs and no requires, so it runs under Lune tests. Callers pass
-- the Backpack config. `data.backpack` is the capacity owned; it only ever goes up.

export type Result = "ok" | "unknown" | "owned" | "not_enough_coins"

local Backpack = {}

function Backpack.tier(config: any, slots: any): any?
	for _, tier in config.Tiers do
		if tier.slots == slots then
			return tier
		end
	end
	return nil
end

function Backpack.capacity(data: any, config: any): number
	return math.max(config.StartSlots, data.backpack or 0)
end

function Backpack.owns(data: any, config: any, slots: number): boolean
	return Backpack.capacity(data, config) >= slots
end

-- Buys a size with Coins. Records it and returns the cost; the caller charges it in the same
-- step, with no yields in between.
function Backpack.buy(data: any, config: any, slots: any): (Result, number?)
	local tier = Backpack.tier(config, slots)
	if not tier then
		return "unknown", nil
	end
	if Backpack.owns(data, config, tier.slots) then
		return "owned", nil
	end
	if data.coins < tier.price then
		return "not_enough_coins", tier.price
	end
	data.backpack = tier.slots
	return "ok", tier.price
end

-- How weighed down a diver is, 0 to 1.
function Backpack.load(config: any, weight: number, capacity: number): number
	return if capacity > 0 then math.clamp(weight / (capacity * config.WeightPerSlot), 0, 1) else 0
end

return Backpack
