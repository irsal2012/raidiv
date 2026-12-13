--!strict
-- The shop's Coin side: gear levels, power-ups, backpacks and weapons. (Robux is
-- MonetizationService's.) The client sends which item it wants and nothing else; what it costs,
-- whether the player can afford it and whether they already own it are decided here from server
-- config and the saved profile (rules in Logic/, unit-tested). Ownership and the charge are
-- written together with no yields in between.
--
-- The shop building, the weapon stand and the power-up bench open the same window, on different
-- tabs, and so does the SHOP button. Buying works anywhere on the surface, never on a dive.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArsenalConfig = require(Shared.Config.Arsenal)
local BackpackConfig = require(Shared.Config.Backpack)
local Gear = require(Shared.Config.Gear)
local Types = require(Shared.Types)
local Arsenal = require(Shared.Logic.Arsenal)
local Backpack = require(Shared.Logic.Backpack)
local Upgrade = require(Shared.Logic.Upgrade)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

-- Wider than the prompts' own range, to cover latency.
local STATION_RANGE = 20

local ShopService = {}

local services: any
local notifyRemote = Remotes.get("Notify")

-- What the player owns and can afford, for the shop, the Gear tab and the combat bar.
function ShopService.sendState(player: Player)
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
		gear = profile.gear :: any,
		backpack = Backpack.capacity(profile, BackpackConfig),
	}
	Remotes.get("ArsenalState"):FireClient(player, state)
end

-- The player's profile if they may shop right now: in the game, and not on a dive.
local function shopper(player: Player): Types.Profile?
	if services.DiveService.getSession(player) then
		notifyRemote:FireClient(player, "The shop is on the surface")
		return nil
	end
	return services.PlayerDataService.get(player)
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

-- Takes the Coins for something the rules just recorded as bought.
local function charge(player: Player, profile: Types.Profile, cost: number, sku: string, message: string)
	services.PlayerDataService.addCoins(player, -cost)
	services.AnalyticsService.economy(player, "Sink", cost, profile.coins, sku)
	notifyRemote:FireClient(player, message)
	-- The tutorial asks for a first purchase; anything from here counts.
	services.TutorialService.onUpgraded(player)
end

function ShopService.init(allServices: any)
	services = allServices
	services.PlayerDataService.onProfileLoaded(ShopService.sendState)
end

function ShopService.start()
	local greybox = services.GreyboxService
	local stations: { { prompt: ProximityPrompt, tab: string } } = {
		{ prompt = greybox.ShopPrompt, tab = "powerups" },
		{ prompt = greybox.PowerUpPrompt, tab = "powerups" },
		{ prompt = greybox.WeaponPrompt, tab = "weapons" },
	}
	for _, station in stations do
		local at = (station.prompt.Parent :: BasePart).Position
		station.prompt.Triggered:Connect(function(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - at).Magnitude <= STATION_RANGE and shopper(player) then
				ShopService.sendState(player)
				Remotes.get("OpenShop"):FireClient(player, station.tab)
			end
		end)
	end

	local allowBuy = RateLimiter.new(3, 3)
	local function onBuy(remote: string, kind: string, buy: (Player, Types.Profile, any) -> ())
		Remotes.get(remote).OnServerEvent:Connect(function(player, id)
			if not allowBuy(player) or typeof(id) ~= kind then
				return
			end
			local profile = shopper(player)
			if profile then
				buy(player, profile, id)
				ShopService.sendState(player)
			end
		end)
	end

	onBuy("BuyUpgrade", "string", function(player, profile, track)
		local levels = profile.gear :: any
		local result, cost = Upgrade.check(Gear, levels, profile.coins, track)
		if result == "ok" and cost then
			levels[track] += 1
			charge(
				player,
				profile,
				cost,
				`Upgrade_{track}_{levels[track]}`,
				`{Gear.Tracks[track].displayName} level {levels[track]}! Active on your next dive.`
			)
			services.AnalyticsService.onboardingStep(player, "FirstUpgrade")
		else
			explain(player, result, cost)
		end
	end)

	onBuy("BuyPowerUp", "string", function(player, profile, id)
		local result, cost = Arsenal.buyPowerUp(profile, ArsenalConfig, id)
		if result == "ok" and cost then
			local level = Arsenal.level(profile, id)
			local name = (Arsenal.powerUp(ArsenalConfig, id) :: any).name
			charge(player, profile, cost, `PowerUp_{id}_{level}`, `{name} level {level}!`)
		else
			explain(player, result, cost)
		end
	end)

	onBuy("BuyBackpack", "number", function(player, profile, slots)
		local result, cost = Backpack.buy(profile, BackpackConfig, slots)
		if result == "ok" and cost then
			local tier = Backpack.tier(BackpackConfig, slots) :: any
			charge(player, profile, cost, `Backpack_{slots}`, `{tier.name}: you can now carry {slots} items, for good`)
			services.EconomyService.sendInventory(player)
		else
			explain(player, result, cost)
		end
	end)

	onBuy("BuyWeapon", "string", function(player, profile, id)
		local result, cost = Arsenal.buyWeapon(profile, ArsenalConfig, id)
		if result == "ok" and cost then
			local name = (Arsenal.weapon(ArsenalConfig, id) :: any).name
			charge(player, profile, cost, `Weapon_{id}`, `{name} is yours, and in your hand`)
		else
			explain(player, result, cost)
		end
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
		ShopService.sendState(player)
	end)

	local allowRequest = RateLimiter.new(2, 4)
	Remotes.get("RequestArsenal").OnServerEvent:Connect(function(player)
		if allowRequest(player) then
			ShopService.sendState(player)
		end
	end)
end

return ShopService
