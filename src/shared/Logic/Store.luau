--!strict
-- Pure store rules: Robux receipts, cosmetics and the VIP daily bonus. No Roblox APIs and no
-- requires, so it runs under Lune tests. Functions record ownership in the profile data they're
-- given but never touch Coins: they return the amount, and the caller adds or charges it in the
-- same step (no yields in between).

export type ReceiptOutcome = "granted" | "already_owned" | "duplicate" | "unknown_product"
export type CosmeticOutcome = "ok" | "owned" | "not_owned" | "unknown" | "not_enough_coins" | "robux_only"

-- Game passes the player owns, as confirmed by Roblox on the server.
export type Passes = { [string]: boolean }

local Store = {}

function Store.findProduct(products: { any }, key: string): any?
	for _, product in products do
		if product.key == key then
			return product
		end
	end
	return nil
end

-- Whether the player already has what a product sells. Coin packs can be bought again and again.
function Store.ownsProduct(data: any, product: any): boolean
	if product.kind == "weapon" then
		return data.weapons.owned[product.item] == true
	elseif product.kind == "backpack" then
		return (data.backpack or 0) >= product.slots
	end
	return false
end

-- Applies a developer-product receipt at most once. The purchase id is recorded in the same
-- change as the grant, so a retried receipt can never grant twice. Returns the outcome, the
-- product, and the Coins the caller must add.
--
-- "already_owned": they paid for a permanent item they got some other way while the purchase was
-- going through. Nobody pays for nothing, so they get its Coin price (`coinPrice`) instead.
function Store.applyReceipt(
	data: any,
	purchaseId: string,
	productId: number,
	products: { any },
	coinPrice: (product: any) -> number
): (ReceiptOutcome, any?, number)
	if data.purchases[purchaseId] then
		return "duplicate", nil, 0
	end
	for _, product in products do
		if product.id == 0 or product.id ~= productId then
			continue
		end
		data.purchases[purchaseId] = true
		if product.kind == "coins" then
			return "granted", product, product.coins
		elseif Store.ownsProduct(data, product) then
			return "already_owned", product, coinPrice(product)
		elseif product.kind == "weapon" then
			data.weapons.owned[product.item] = true
			data.weapons.equipped = product.item
		else
			data.backpack = product.slots
		end
		return "granted", product, 0
	end
	return "unknown_product", nil, 0
end

function Store.findCosmetic(catalog: { any }, id: string): any?
	for _, item in catalog do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- Pass cosmetics are owned only through the pass, whatever the save data says.
function Store.ownsCosmetic(data: any, item: any, passes: Passes?): boolean
	if item.pass then
		return passes ~= nil and passes[item.pass] == true
	end
	return item.price == 0 or data.cosmetics.owned[item.id] == true
end

function Store.buyCosmetic(data: any, catalog: { any }, id: string): (CosmeticOutcome, number?)
	local item = Store.findCosmetic(catalog, id)
	if not item then
		return "unknown", nil
	end
	if item.pass or not item.price then
		return "robux_only", nil -- never for sale in an earned currency
	end
	if Store.ownsCosmetic(data, item) then
		return "owned", nil
	end
	if data.coins < item.price then
		return "not_enough_coins", item.price
	end
	data.cosmetics.owned[item.id] = true
	return "ok", item.price
end

function Store.equipCosmetic(data: any, catalog: { any }, id: string, passes: Passes?): CosmeticOutcome
	local item = Store.findCosmetic(catalog, id)
	if not item then
		return "unknown"
	end
	if not Store.ownsCosmetic(data, item, passes) then
		return "not_owned"
	end
	data.cosmetics.equipped[item.slot] = item.id
	return "ok"
end

-- Takes off whatever is in `slot`. Returns false if nothing was.
function Store.unequipCosmetic(data: any, slot: string): boolean
	if data.cosmetics.equipped[slot] == nil then
		return false
	end
	data.cosmetics.equipped[slot] = nil
	return true
end

-- The equipped item for a slot, falling back to the free default for that slot (if any).
function Store.equipped(data: any, catalog: { any }, slot: string, passes: Passes?): any?
	local item = Store.findCosmetic(catalog, data.cosmetics.equipped[slot] or "")
	if item and item.slot == slot and Store.ownsCosmetic(data, item, passes) then
		return item
	end
	for _, candidate in catalog do
		if candidate.slot == slot and candidate.price == 0 then
			return candidate
		end
	end
	return nil
end

-- VIP bonus: once per UTC day. Returns the Coins to add (0 if already claimed today).
function Store.claimVipDaily(data: any, today: number, amount: number): number
	if data.vipLastClaimDay >= today then
		return 0
	end
	data.vipLastClaimDay = today
	return amount
end

return Store
