--!strict
-- Pure Power Shop rules: buying and equipping weapons, buying power-up levels, and what they
-- do. No Roblox APIs and no requires, so it runs under Lune tests. Callers pass the Arsenal
-- config. These functions record ownership in `data` but never touch Coins: they return the
-- cost, and the caller charges it in the same step (no yields in between).

export type Result = "ok" | "unknown" | "owned" | "not_owned" | "max_level" | "not_enough_coins"

local Arsenal = {}

local function find(list: { any }, id: string): any?
	for _, item in list do
		if item.id == id then
			return item
		end
	end
	return nil
end

function Arsenal.weapon(config: any, id: string): any?
	return find(config.Weapons, id)
end

function Arsenal.powerUp(config: any, id: string): any?
	return find(config.PowerUps, id)
end

function Arsenal.ownsWeapon(data: any, weapon: any): boolean
	return data.weapons.owned[weapon.id] == true
end

function Arsenal.buyWeapon(data: any, config: any, id: string): (Result, number?)
	local weapon = Arsenal.weapon(config, id)
	if not weapon then
		return "unknown", nil
	end
	if Arsenal.ownsWeapon(data, weapon) then
		return "owned", nil
	end
	if data.coins < weapon.price then
		return "not_enough_coins", weapon.price
	end
	data.weapons.owned[id] = true
	data.weapons.equipped = id
	return "ok", weapon.price
end

function Arsenal.equipWeapon(data: any, config: any, id: string): Result
	local weapon = Arsenal.weapon(config, id)
	if not weapon then
		return "unknown"
	end
	if not Arsenal.ownsWeapon(data, weapon) then
		return "not_owned"
	end
	data.weapons.equipped = id
	return "ok"
end

-- The weapon in hand, or nil if unarmed: everyone starts that way and has to buy their first.
-- A saved id that is unknown or was never bought counts as unarmed.
function Arsenal.equippedWeapon(data: any, config: any): any?
	local weapon = Arsenal.weapon(config, data.weapons.equipped)
	return if weapon and Arsenal.ownsWeapon(data, weapon) then weapon else nil
end

function Arsenal.level(data: any, id: string): number
	return data.powerUps[id] or 0
end

function Arsenal.buyPowerUp(data: any, config: any, id: string): (Result, number?)
	local powerUp = Arsenal.powerUp(config, id)
	if not powerUp then
		return "unknown", nil
	end
	local level = Arsenal.level(data, id)
	local cost = powerUp.costs[level + 1]
	if not cost then
		return "max_level", nil
	end
	if data.coins < cost then
		return "not_enough_coins", cost
	end
	data.powerUps[id] = level + 1
	return "ok", cost
end

-- The power-up's effect at the player's level, or nil if they don't own it.
function Arsenal.value(data: any, config: any, id: string): number?
	local powerUp = Arsenal.powerUp(config, id)
	local level = Arsenal.level(data, id)
	return if powerUp and level > 0 then powerUp.values[math.min(level, #powerUp.values)] else nil
end

-- Swim speed multiplier from the Swim Faster power-up and an equipped tail.
function Arsenal.swimMultiplier(data: any, config: any, tailBonus: number): number
	return 1 + (Arsenal.value(data, config, "SwimFaster") or 0) / 100 + tailBonus
end

-- Damage left after Armor Plating.
function Arsenal.reduceDamage(data: any, config: any, damage: number): number
	return damage * (1 - (Arsenal.value(data, config, "ArmorPlating") or 0) / 100)
end

return Arsenal
