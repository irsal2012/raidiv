--!strict
-- Pure swim speed math. No Roblox APIs and no requires, so it runs under Lune tests.

local SwimMath = {}

-- `load` is how weighed down the diver is, 0 to 1 (Logic/Backpack.load).
function SwimMath.speed(swimConfig: any, baseSpeed: number, sprinting: boolean, load: number): number
	local speed = baseSpeed * (1 - (1 - swimConfig.FullBagSpeedFactor) * math.clamp(load, 0, 1))
	if sprinting then
		speed *= swimConfig.SprintMultiplier
	end
	return speed
end

return SwimMath
