--!strict
-- Pure combat rules. No Roblox APIs and no requires, so it runs under Lune tests. The client
-- only sends which way it is aiming; the server measures distances itself and asks these.

local Combat = {}

-- Whether an action last done at `last` (nil = never) is ready again at `now`.
function Combat.ready(last: number?, now: number, cooldown: number, slack: number): boolean
	return last == nil or now - last >= cooldown - slack
end

-- Whether a target is in reach and in front. `dot` is aim direction . direction to target.
-- A target the attacker is touching always counts as in front.
function Combat.inReach(distance: number, dot: number, range: number, minDot: number, touching: number): boolean
	if distance > range then
		return false
	end
	return distance <= touching or dot >= minDot
end

-- Health after a hit, and whether this hit is the one that killed it. An already dead target
-- is never killed twice.
function Combat.hit(health: number, damage: number): (number, boolean)
	if health <= 0 then
		return 0, false
	end
	local left = math.max(0, health - damage)
	return left, left == 0
end

-- The key with the most damage in `damageBy` (ties go to the smaller id, so it's stable).
function Combat.topContributor(damageBy: { [number]: number }): number?
	local best: number?, bestDamage = nil, 0
	for id, damage in damageBy do
		if damage > bestDamage or (damage == bestDamage and best ~= nil and id < best) then
			best, bestDamage = id, damage
		end
	end
	return best
end

return Combat
