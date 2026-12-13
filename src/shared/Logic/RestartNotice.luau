--!strict
-- What the restart banner says. No Roblox APIs and no requires, so it runs under Lune tests.

-- With less time than this, the banner tells players on the surface not to start a dive.
local LAST_CALL_SECONDS = 120
local URGENT_SECONDS = 60
-- Roblox may close the server a little late. After this the restart evidently isn't coming.
local GIVE_UP_SECONDS = 60

local RestartNotice = {}

-- The banner text and whether it's urgent, or nil for no banner. `secondsLeft` may be negative.
function RestartNotice.describe(secondsLeft: number, maintenance: boolean, diving: boolean): (string?, boolean)
	if secondsLeft < -GIVE_UP_SECONDS then
		return nil, false
	end
	local what = if maintenance then "Restart" else "Update"
	local left = math.ceil(secondsLeft)
	if left <= 0 then
		return if diving then `{what} any moment! Climb out now` else `{what} any moment. Your things are saved`, true
	end
	local clock = string.format("%d:%02d", left // 60, left % 60)
	if diving then
		return `{what} in {clock}! Climb out to keep your loot`, left <= URGENT_SECONDS
	elseif left <= LAST_CALL_SECONDS then
		return `{what} in {clock}. Don't dive now: you could lose your loot`, left <= URGENT_SECONDS
	end
	return `{what} in {clock}. Your things are saved`, false
end

return RestartNotice
