--!strict
-- Where the base plots go (see Config/Base). Pure, so the spacing is unit-tested.

export type Spot = { x: number, z: number, angle: number } -- angle in degrees clockwise from north (+Z)

local PlotLayout = {}

-- Plots on a circle, one every `stepDegrees`, skipping north (0 degrees) where the boards are.
function PlotLayout.spots(config: any): { Spot }
	local spots: { Spot } = {}
	for i = 1, config.PlotCount do
		local angle = i * config.StepDegrees
		local radians = math.rad(angle)
		table.insert(
			spots,
			{ x = math.sin(radians) * config.Radius, z = math.cos(radians) * config.Radius, angle = angle }
		)
	end
	return spots
end

return PlotLayout
