--!strict
-- Tells players when this server is about to restart. Roblox fires ServerRestartScheduled when a
-- delayed restart is started in Creator Hub, or for its own maintenance. The time goes on
-- Workspace attributes, so anyone who joins later sees the countdown too:
--   RestartAt           Unix seconds (compare with Workspace:GetServerTimeNow)
--   RestartMaintenance  true for Roblox's maintenance, false for one of our updates
-- The banner itself is client RestartController.

local Workspace = game:GetService("Workspace")

local RestartService = {}

-- A later call replaces the earlier time.
function RestartService.schedule(restartAt: number, maintenance: boolean)
	Workspace:SetAttribute("RestartMaintenance", maintenance)
	Workspace:SetAttribute("RestartAt", restartAt)
end

function RestartService.start()
	-- Newer than the API definitions we type-check against.
	local scheduled = (game :: any).ServerRestartScheduled :: RBXScriptSignal
	scheduled:Connect(function(restartTime: DateTime, source: Enum.CloseReason)
		RestartService.schedule(restartTime.UnixTimestampMillis / 1000, source == Enum.CloseReason.RobloxMaintenance)
	end)
end

return RestartService
