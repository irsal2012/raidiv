--!strict
-- Selling relics for Coins, and telling the client what it is carrying.
--
-- The counter opens a window listing the player's unsold relics; they pick some and confirm.
-- The client sends back relic ids and nothing else. Logic/Sale (unit-tested) checks every id
-- against the saved inventory and refuses the whole request if anything is off, prices come
-- from server config, and removing the relics and paying happen in one step with no yields,
-- so a relic can't be sold twice or paid for without being removed. Relics not selected, on
-- display in the base, or still in the bag on a dive are never touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local BackpackConfig = require(Shared.Config.Backpack)
local Backpack = require(Shared.Logic.Backpack)
local Relics = require(Shared.Config.Relics)
local Loot = require(Shared.Logic.Loot)
local Sale = require(Shared.Logic.Sale)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

-- Wider than the prompt range so players can shift about while the window is open.
local SELL_RANGE = 20

local EconomyService = {}

local services: any
local notifyRemote = Remotes.get("Notify")

local function priceOf(relic: Types.RelicInstance): number
	local base = Loot.sellValue(Relics, relic.relicKey, relic.mutation)
	return Sale.unitPrice(base, services.CurrentsService.current().sellMultiplier or 1)
end

local function describe(relics: { Types.RelicInstance }): { Types.RelicItem }
	local items: { Types.RelicItem } = {}
	for _, relic in relics do
		table.insert(
			items,
			{ id = relic.id, relicKey = relic.relicKey, mutation = relic.mutation, value = priceOf(relic) }
		)
	end
	return items
end

-- Refreshes the player's inventory window. Safe to call at any time.
function EconomyService.sendInventory(player: Player)
	local profile = services.PlayerDataService.get(player)
	if not profile then
		return
	end
	local session = services.DiveService.getSession(player)
	local state: Types.InventoryState = {
		stored = describe(profile.inventory),
		carried = if session then describe(session.carried) else {},
		capacity = Backpack.capacity(profile, BackpackConfig),
	}
	Remotes.get("InventoryState"):FireClient(player, state)
end

local function atCounter(player: Player, counter: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil
		and services.DiveService.getSession(player) == nil
		and (root.Position - counter.Position).Magnitude <= SELL_RANGE
end

local function sell(player: Player, relicIds: any)
	local profile = services.PlayerDataService.get(player)
	if not profile then
		return
	end
	local selected, refusal = Sale.validate(profile.inventory, relicIds)
	if not selected then
		if refusal == "empty" then
			notifyRemote:FireClient(player, "Choose at least one relic to sell")
		else
			-- The normal window can't send this, except when it's a moment out of date.
			notifyRemote:FireClient(player, "That sale didn't match your inventory. Nothing was sold.")
			if refusal == "bad_request" or refusal == "duplicate" then
				services.AntiCheatService.report(player, "economy", `refused sale: {refusal}`)
			end
		end
		Remotes.get("SellResult"):FireClient(player, 0, 0, describe(profile.inventory))
		return
	end

	local sold, total = Sale.commit(profile.inventory, selected, priceOf)
	services.PlayerDataService.addCoins(player, total)
	profile.stats.earned += total
	-- Paid and removed. Everything below is messages.
	services.AnalyticsService.economy(player, "Source", total, profile.coins, "SellRelics")
	services.AnalyticsService.onboardingStep(player, "FirstSale")
	services.TutorialService.onSold(player)
	notifyRemote:FireClient(player, `Sold {#sold} relic(s) for {total} Coins`)
	Remotes.get("SellResult"):FireClient(player, #sold, total, describe(profile.inventory))
	EconomyService.sendInventory(player)
end

function EconomyService.init(allServices: any)
	services = allServices
	services.PlayerDataService.onProfileLoaded(function(player: Player)
		EconomyService.sendInventory(player)
	end)
end

function EconomyService.start()
	local prompt = services.GreyboxService.SellPrompt :: ProximityPrompt
	local counter = prompt.Parent :: BasePart
	prompt.Triggered:Connect(function(player)
		local profile = services.PlayerDataService.get(player)
		if not profile or not atCounter(player, counter) then
			return
		end
		if #profile.inventory == 0 then
			notifyRemote:FireClient(player, "Nothing to sell. Go dive!")
			return
		end
		Remotes.get("OpenSell"):FireClient(player, describe(profile.inventory))
	end)

	local allowSell = RateLimiter.new(2, 3)
	Remotes.get("SellRelics").OnServerEvent:Connect(function(player, relicIds)
		if allowSell(player) and atCounter(player, counter) then
			sell(player, relicIds)
		end
	end)

	local allowRequest = RateLimiter.new(2, 4)
	Remotes.get("RequestInventory").OnServerEvent:Connect(function(player)
		if allowRequest(player) then
			EconomyService.sendInventory(player)
		end
	end)
end

return EconomyService
