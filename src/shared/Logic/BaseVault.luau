--!strict
-- Pure ownership rules for relics on display in a player's base. No Roblox APIs and no
-- requires, so it runs under Lune tests. Every way of touching a pedestal goes through here,
-- and every call names who is asking: only the plot's owner can ever move anything.
-- `data` is the OWNER's profile. A relic is always in exactly one of inventory or displays.

export type Result = "ok" | "not_owner" | "no_slot" | "occupied" | "empty" | "not_in_inventory"

local BaseVault = {}

local function check(ownerId: number?, actorId: number, slot: any, slotCount: number): Result
	if ownerId == nil or ownerId ~= actorId then
		return "not_owner"
	end
	local index = if type(slot) == "string" then tonumber(slot) else nil
	if not index or index < 1 or index > slotCount or index % 1 ~= 0 or tostring(index) ~= slot then
		return "no_slot"
	end
	return "ok"
end

-- Moves the relic on `slot` back to the owner's inventory.
function BaseVault.take(data: any, ownerId: number?, actorId: number, slot: any, slotCount: number): (Result, any?)
	local allowed: Result = check(ownerId, actorId, slot, slotCount)
	if allowed ~= "ok" then
		return allowed, nil
	end
	local relic = data.base.displays[slot]
	if not relic then
		return "empty", nil
	end
	data.base.displays[slot] = nil
	table.insert(data.inventory, relic)
	return "ok", relic
end

-- Moves relic `relicId` from the owner's inventory onto the empty `slot`.
function BaseVault.place(
	data: any,
	ownerId: number?,
	actorId: number,
	slot: any,
	slotCount: number,
	relicId: any
): (Result, any?)
	local allowed: Result = check(ownerId, actorId, slot, slotCount)
	if allowed ~= "ok" then
		return allowed, nil
	end
	if data.base.displays[slot] then
		return "occupied", nil
	end
	for i, relic in data.inventory do
		if relic.id == relicId then
			table.remove(data.inventory, i)
			data.base.displays[slot] = relic
			return "ok", relic
		end
	end
	return "not_in_inventory", nil
end

return BaseVault
