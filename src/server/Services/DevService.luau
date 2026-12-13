--!strict
-- Studio-only test shortcuts. The server refuses every request outside Studio, so the remote
-- existing in the live game grants nothing even if an exploiter fires it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local GRANT_COINS = 5000
local RESTART_PREVIEW_SECONDS = 150 -- long enough to see every stage of the banner

local DevService = {}

local services: any

function DevService.init(allServices: any)
	services = allServices
end

function DevService.start()
	if not RunService:IsStudio() then
		return
	end
	local allowGrant = RateLimiter.new(1, 2)
	Remotes.get("DevGrant").OnServerEvent:Connect(function(player)
		local loaded = services.PlayerDataService.get(player) ~= nil
		if not RunService:IsStudio() or not allowGrant(player) or not loaded then
			return
		end
		services.PlayerDataService.addCoins(player, GRANT_COINS)
		services.ShopService.sendState(player)
		Remotes.get("Notify"):FireClient(player, `[Studio] +{GRANT_COINS} Coins`)
	end)
	Remotes.get("DevWarden").OnServerEvent:Connect(function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local room = root and services.GreyboxService.roomAt(root.Position)
		if not RunService:IsStudio() or not allowGrant(player) or not room then
			return
		end
		services.CreatureService.summonWarden(room)
	end)
	-- Nothing restarts: this only shows the banner, because Studio never gets Roblox's event.
	Remotes.get("DevRestart").OnServerEvent:Connect(function(player)
		if RunService:IsStudio() and allowGrant(player) then
			services.RestartService.schedule(Workspace:GetServerTimeNow() + RESTART_PREVIEW_SECONDS, false)
		end
	end)
	print("[Dev] Studio shortcuts on: P for Coins, K (while diving) summons the Warden, L previews a restart")
end

return DevService
