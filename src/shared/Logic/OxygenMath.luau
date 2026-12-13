--!strict
-- Pure oxygen math. No Roblox APIs and no requires, so it runs under Lune tests.

local OxygenMath = {}

-- `load` is how weighed down the diver is, 0 to 1 (Logic/Backpack.load).
function OxygenMath.drainPerSecond(oxygenConfig: any, sprinting: boolean, load: number): number
	local rate = oxygenConfig.BaseDrainPerSecond
	if sprinting then
		rate *= oxygenConfig.SprintDrainMultiplier
	end
	return rate * (1 + load * oxygenConfig.FullLoadDrain)
end

-- Steps oxygen forward by `dt` seconds; never goes below 0.
function OxygenMath.step(oxygenConfig: any, current: number, dt: number, sprinting: boolean, load: number): number
	return math.max(0, current - OxygenMath.drainPerSecond(oxygenConfig, sprinting, load) * dt)
end

return OxygenMath
