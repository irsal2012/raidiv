--!strict
-- What a floor spot holds. Pure, so it's unit-tested; the caller passes the Zone config's
-- FloorLoot table and an rng returning a float in [0, 1).
--
-- Every spot has the thing the room was dressed with (its native item). When that is taken the
-- spot comes back after ZoneConfig.RespawnSeconds, usually the same. Two rules keep the good
-- stuff uncommon even though everything returns quickly: a Rare native often comes back as
-- something humbler, and only now and then does any spot turn up a surprise treasure.

local FloorLoot = {}

local function pick(entries: { any }, rng: () -> number): string
	local total = 0
	for _, entry in entries do
		total += entry.weight
	end
	local roll = rng() * total
	for _, entry in entries do
		roll -= entry.weight
		if roll < 0 then
			return entry.key
		end
	end
	return entries[#entries].key
end

-- `first` is the spot's first fill, when the room is built: rare natives are always there then.
function FloorLoot.roll(config: any, native: string, rarity: string, first: boolean, rng: () -> number): string
	local isRare = rarity ~= "Common" and rarity ~= "Uncommon"
	if not (first and isRare) and rng() < config.SurpriseChance then
		return pick(config.Surprises, rng)
	end
	if not first and isRare and rng() >= config.RareReturnChance then
		return pick(config.Humbler, rng)
	end
	return native
end

return FloorLoot
