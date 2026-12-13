--!strict
-- The Power Shop: weapons and power-ups for Coins. The client sends an item id; what it costs,
-- whether the player can afford it and whether they already own it are decided here from
-- server config and the saved profile (rules in Logic/Arsenal, unit-tested). Ownership and the
-- charge are written together with no yields in between.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArsenalConfig = require(Shared.Config.Arsenal)
local Types = require(Shared.Types)
local Arsenal = require(Shared.Logic.Arsenal)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local STATION_RANGE = 20

local ArsenalService = {}

local services: any
local notifyRemote = Remotes.get("Notify")

function ArsenalService.sendState(player: Player)
	local profile = services.PlayerDataService.get(player)
	if not profile then
		return
	end
	local weapon = Arsenal.equippedWeapon(profile, ArsenalConfig)
	local state: Types.ArsenalState = {
		coins = profile.coins,
		ownedWeapons = profile.weapons.owned,
		equippedWeapon = if weapon then weapon.id else "",
		powerUps = profile.powerUps,
	}
	Remotes.get("ArsenalState"):FireClient(player, state)
end

local function atStation(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or services.DiveService.getSession(player) then
		return false
	end
	for _, prompt in { services.GreyboxService.WeaponPrompt, services.GreyboxService.PowerUpPrompt } do
		if (root.Position - (prompt.Parent :: BasePart).Position).Magnitude <= STATION_RANGE then
			return true
		end
	end
	return false
end

local function explain(player: Player, result: string, cost: number?)
	if result == "not_enough_coins" then
		notifyRemote:FireClient(player, `Need {cost} Coins`)
	elseif result == "owned" then
		notifyRemote:FireClient(player, "You already own that")
	elseif result == "max_level" then
		notifyRemote:FireClient(player, "Already at max level")
	end
end

function ArsenalService.init(allServices: any)
	services = allServices
	services.PlayerDataService.onProfileLoaded(ArsenalService.sendState)
end

function ArsenalService.start()
	for tab, prompt in
		{ weapons = services.GreyboxService.WeaponPrompt, powerups = services.GreyboxService.PowerUpPrompt }
	do
		(prompt :: ProximityPrompt).Triggered:Connect(function(player)
			if atStation(player) then
				ArsenalService.sendState(player)
				Remotes.get("OpenArsenal"):FireClient(player, tab)
			end
		end)
	end

	local allowBuy = RateLimiter.new(3, 3)
	Remotes.get("BuyWeapon").OnServerEvent:Connect(function(player, id)
		local profile = services.PlayerDataService.get(player)
		if not allowBuy(player) or typeof(id) ~= "string" or not profile or not atStation(player) then
			return
		end
		local result, cost = Arsenal.buyWeapon(profile, ArsenalConfig, id)
		if result == "ok" and cost then
			services.PlayerDataService.addCoins(player, -cost)
			services.AnalyticsService.economy(player, "Sink", cost, profile.coins, `Weapon_{id}`)
			notifyRemote:FireClient(
				player,
				`{(Arsenal.weapon(ArsenalConfig, id) :: any).name} is yours, and in your hand`
			)
		else
			explain(player, result, cost)
		end
		ArsenalService.sendState(player)
	end)

	Remotes.get("BuyPowerUp").OnServerEvent:Connect(function(player, id)
		local profile = services.PlayerDataService.get(player)
		if not allowBuy(player) or typeof(id) ~= "string" or not profile or not atStation(player) then
			return
		end
		local result, cost = Arsenal.buyPowerUp(profile, ArsenalConfig, id)
		if result == "ok" and cost then
			services.PlayerDataService.addCoins(player, -cost)
			local level = Arsenal.level(profile, id)
			services.AnalyticsService.economy(player, "Sink", cost, profile.coins, `PowerUp_{id}_{level}`)
			notifyRemote:FireClient(player, `{(Arsenal.powerUp(ArsenalConfig, id) :: any).name} level {level}!`)
		else
			explain(player, result, cost)
		end
		ArsenalService.sendState(player)
	end)

	-- Equipping works anywhere, so a diver can switch blade for harpoon mid-dive.
	local allowEquip = RateLimiter.new(3, 5)
	Remotes.get("EquipWeapon").OnServerEvent:Connect(function(player, id)
		local profile = services.PlayerDataService.get(player)
		if not allowEquip(player) or typeof(id) ~= "string" or not profile then
			return
		end
		if Arsenal.equipWeapon(profile, ArsenalConfig, id) == "ok" then
			services.DiveService.refreshLoadout(player)
		end
		ArsenalService.sendState(player)
	end)

	local allowRequest = RateLimiter.new(2, 4)
	Remotes.get("RequestArsenal").OnServerEvent:Connect(function(player)
		if allowRequest(player) then
			ArsenalService.sendState(player)
		end
	end)
end

return ArsenalService
