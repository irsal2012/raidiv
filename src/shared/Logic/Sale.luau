--!strict
-- Pure selling rules. No Roblox APIs and no requires, so it runs under Lune tests.
-- The client only ever sends relic ids. Everything else (does the player have it, what is it
-- worth) comes from the server's copy of the inventory, and a request with anything wrong in
-- it is refused whole, so a sale can never pay for a relic twice or for one that isn't there.

export type Refusal = "bad_request" | "empty" | "duplicate" | "not_owned"

local Sale = {}

-- What one relic sells for today. Rounded per relic, so the prices shown always add up to
-- exactly what is paid.
function Sale.unitPrice(value: number, multiplier: number): number
	return math.floor(value * multiplier + 1e-6)
end

-- Checks a client-sent list of relic ids against `inventory`. Returns the ids as a set, or why
-- the request was refused. `ids` is untrusted: any type, any length.
function Sale.validate(inventory: { any }, ids: any): ({ [string]: boolean }?, Refusal?)
	if type(ids) ~= "table" then
		return nil, "bad_request"
	end
	local count = #ids
	if count == 0 then
		return nil, "empty"
	end
	if count > #inventory then
		return nil, "not_owned"
	end
	local owned = {}
	for _, relic in inventory do
		owned[relic.id] = true
	end
	local selected: { [string]: boolean } = {}
	for i = 1, count do
		local id = ids[i]
		if type(id) ~= "string" then
			return nil, "bad_request"
		end
		if selected[id] then
			return nil, "duplicate"
		end
		if not owned[id] then
			return nil, "not_owned"
		end
		selected[id] = true
	end
	return selected, nil
end

-- Removes exactly the selected relics from `inventory` (in place, keeping the order of the
-- rest) and returns them with the total to pay. `priceOf(relic)` is the price of one relic.
-- Never yields, so nothing can change the inventory halfway through.
function Sale.commit(
	inventory: { any },
	selected: { [string]: boolean },
	priceOf: (relic: any) -> number
): ({ any }, number)
	local sold, total, keep = {}, 0, 0
	local count = #inventory
	for i = 1, count do
		local relic = inventory[i]
		if selected[relic.id] then
			table.insert(sold, relic)
			total += priceOf(relic)
			selected[relic.id] = nil -- a duplicated id in a corrupt save still sells only once
		else
			keep += 1
			inventory[keep] = relic
		end
	end
	for i = keep + 1, count do
		inventory[i] = nil
	end
	return sold, total
end

return Sale
