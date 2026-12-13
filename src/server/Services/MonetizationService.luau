--!strict
-- Robux purchases, the Pearl shop and equipped cosmetics (doc/04). Pearls buy looks; passes buy
-- convenience, status and premium looks (the mermaid tails also add a small swim bonus).
--
-- Receipts (Pearl packs): the grant and the receipt id are written together, the profile is
-- saved, and only once the save is confirmed do we return PurchaseGranted. On any failure we
-- return NotProcessedYet and Roblox retries later; the stored id stops a double grant.
-- Game passes: Roblox is asked who owns what (UserOwnsGamePassAsync), once per session and again
-- after a purchase. The "purchase finished" event alone is never trusted, because an exploiter
-- can fire it; it only tells us to go and ask. Pass cosmetics are owned through the pass and
-- nothing else, so editing saved data or firing remotes can't unlock one.
-- Equipped cosmetics are published as Cosmetic_<slot> attributes on the player, set here after
-- the ownership check; every client draws them from that (SwimCosmeticsController).
-- Items with id 0 in Config/Monetization aren't created yet and are ignored.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Cosmetics = require(Shared.Config.Cosmetics)
local Monetization = require(Shared.Config.Monetization)
local Store = require(Shared.Logic.Store)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local SAVE_CONFIRM_SECONDS = 20
local VIP_TAG = "VipTag"
-- Roblox can take a little while to report a brand-new purchase.
local PURCHASE_CHECKS = { 0, 1, 2, 4, 8, 15, 30 }
-- Slots that show on the character (lamps are handled by DiveService).
local WORN_SLOTS = { "trail", "tail", "back", "head" }

local MonetizationService = {}

local services: any
local passOwnership: { [Player]: { [string]: boolean } } = {}
local verifying: { [Player]: { [string]: boolean } } = {}
local shopStateRemote = Remotes.get("ShopState")
local notifyRemote = Remotes.get("Notify")

local function today(): number
	return math.floor(os.time() / 86400)
end

-- Whether the player owns a game pass. The first call per pass per session asks Roblox (yields).
function MonetizationService.owns(player: Player, passKey: string): boolean
	local cache = passOwnership[player]
	if not cache then
		cache = {}
		passOwnership[player] = cache
	end
	if cache[passKey] ~= nil then
		return cache[passKey]
	end
	local pass = (Monetization.GamePasses :: any)[passKey]
	if not pass then
		return false
	end
	-- Studio only: set a boolean attribute PreviewPasses on Workspace to try every pass item
	-- before its real pass exists.
	if RunService:IsStudio() and Workspace:GetAttribute("PreviewPasses") == true then
		return true
	end
	if pass.id == 0 then
		return false
	end
	local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
	if not ok then
		return false -- Roblox didn't answer: don't remember that as "not owned"
	end
	if passOwnership[player] then -- may have left while we waited
		passOwnership[player][passKey] = result == true
	end
	return result == true
end

-- Passes already confirmed this session. Never yields.
local function knownPasses(player: Player): { [string]: boolean }
	if RunService:IsStudio() and Workspace:GetAttribute("PreviewPasses") == true then
		local all = {}
		for key in Monetization.GamePasses :: any do
			all[key] = true
		end
		return all
	end
	return passOwnership[player] or {}
end

-- Publishes what the player wears, after checking they own it. Call after any change.
local function publishCosmetics(player: Player)
	local data = services.PlayerDataService.get(player)
	if not data then
		return
	end
	local passes = knownPasses(player)
	for _, slot in WORN_SLOTS do
		local item = Store.equipped(data, Cosmetics, slot, passes)
		player:SetAttribute(`Cosmetic_{slot}`, if item then item.id else nil)
	end
	services.DiveService.refreshLoadout(player)
end

-- Extra swim speed from an equipped tail the player really owns, as a fraction.
function MonetizationService.tailSpeedBonus(player: Player): number
	local data = services.PlayerDataService.get(player)
	local tail = data and Store.equipped(data, Cosmetics, "tail", knownPasses(player))
	return tail and tail.speedBonus or 0
end

-- Asks Roblox again about a pass we had down as not owned.
local function confirmPass(player: Player, passKey: string): boolean
	local cache = passOwnership[player]
	if cache and not cache[passKey] then
		cache[passKey] = nil
	end
	return MonetizationService.owns(player, passKey)
end

function MonetizationService.sendShopState(player: Player)
	local data = services.PlayerDataService.get(player)
	if not data then
		return
	end
	local passes: { [string]: boolean } = {}
	for key in Monetization.GamePasses :: any do
		passes[key] = MonetizationService.owns(player, key)
	end
	local state: Types.ShopState = {
		unlocked = data.stats.extractions > 0,
		pearls = data.pearls,
		passes = passes,
		ownedCosmetics = data.cosmetics.owned,
		equipped = data.cosmetics.equipped,
	}
	shopStateRemote:FireClient(player, state)
end

local function applyVip(player: Player)
	local data = services.PlayerDataService.get(player)
	if data then
		local granted = Store.claimVipDaily(data, today(), Monetization.VIPDailyPearls)
		if granted > 0 then
			notifyRemote:FireClient(player, `VIP daily bonus: {granted} Pearls`)
		end
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if head and not head:FindFirstChild(VIP_TAG) then
		local tag = Instance.new("BillboardGui")
		tag.Name = VIP_TAG
		tag.Size = UDim2.fromOffset(60, 22)
		tag.StudsOffset = Vector3.new(0, 2.6, 0)
		tag.MaxDistance = 60
		tag.Parent = head
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.GothamBlack
		text.TextScaled = true
		text.TextColor3 = Color3.fromRGB(255, 205, 60)
		text.TextStrokeTransparency = 0.3
		text.Text = "VIP"
		text.Parent = tag
	end
end

local function applyPass(player: Player, passKey: string)
	-- A cosmetic's pass: put it on right away.
	local data = services.PlayerDataService.get(player)
	for _, item in Cosmetics do
		if item.pass == passKey and data then
			Store.equipCosmetic(data, Cosmetics, item.id, knownPasses(player))
			publishCosmetics(player)
			Remotes.get("CosmeticEquipped"):FireClient(player, item.slot)
		end
	end
	if passKey == "DeluxeBase" then
		services.BaseService.rebuild(player)
	elseif passKey == "VIPDiver" then
		applyVip(player)
	end
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = player and services.PlayerDataService.get(player)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local outcome, pearls = Store.applyReceipt(data, receipt.PurchaseId, receipt.ProductId, Monetization.PearlPacks)
	if outcome == "unknown_product" then
		warn(`[Monetization] Unknown product {receipt.ProductId}; add it to Config/Monetization`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Granted now or on an earlier attempt: either way, only confirm once it's saved.
	local saved = services.PlayerDataService.saveUntil(player, function(savedData)
		return savedData.purchases ~= nil and savedData.purchases[receipt.PurchaseId] == true
	end, SAVE_CONFIRM_SECONDS)
	if not saved then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if outcome == "granted" then
		notifyRemote:FireClient(player, `+{pearls} Pearls. Thank you!`)
		services.AnalyticsService.pearlsPurchased(player, pearls :: number, receipt.ProductId)
		MonetizationService.sendShopState(player)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.init(allServices: any)
	services = allServices
	services.PlayerDataService.onProfileLoaded(function(player: Player)
		if MonetizationService.owns(player, "VIPDiver") then
			applyVip(player)
		end
		MonetizationService.sendShopState(player) -- checks every pass
		publishCosmetics(player)
	end)
end

function MonetizationService.start()
	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for key, pass in Monetization.GamePasses :: any do
			if pass.id == 0 or pass.id ~= passId or knownPasses(player)[key] then
				continue
			end
			local busy = verifying[player] or {}
			verifying[player] = busy
			if busy[key] then
				return -- already checking this one
			end
			busy[key] = true
			local owned = false
			for _, seconds in PURCHASE_CHECKS do
				task.wait(seconds)
				if player.Parent ~= Players then
					return
				end
				owned = confirmPass(player, key)
				if owned then
					break
				end
			end
			busy[key] = nil
			if owned then
				applyPass(player, key)
				notifyRemote:FireClient(player, `{pass.name} unlocked. Thank you!`)
				MonetizationService.sendShopState(player)
			else
				-- A faked event, or Roblox being slow: a real purchase is picked up on the next join.
				notifyRemote:FireClient(player, "Roblox hasn't confirmed that purchase yet. Rejoin to refresh it.")
			end
		end
	end)

	local allowShop = RateLimiter.new(3, 5)
	Remotes.get("ShopRequest").OnServerEvent:Connect(function(player)
		if allowShop(player) then
			MonetizationService.sendShopState(player)
		end
	end)

	Remotes.get("ShopBuyCosmetic").OnServerEvent:Connect(function(player, id)
		local data = services.PlayerDataService.get(player)
		if not allowShop(player) or typeof(id) ~= "string" or not data then
			return
		end
		local outcome = Store.buyCosmetic(data, Cosmetics, id)
		if outcome == "ok" then
			Store.equipCosmetic(data, Cosmetics, id)
			local item = Store.findCosmetic(Cosmetics, id)
			notifyRemote:FireClient(player, `Bought and equipped {if item then item.name else id}`)
		elseif outcome == "not_enough_pearls" then
			notifyRemote:FireClient(player, "Not enough Pearls")
		elseif outcome == "robux_only" then
			services.AntiCheatService.report(player, "economy", `tried to buy pass item {id} with Pearls`)
		end
		MonetizationService.sendShopState(player)
	end)

	Remotes.get("ShopEquip").OnServerEvent:Connect(function(player, id)
		local data = services.PlayerDataService.get(player)
		if not allowShop(player) or typeof(id) ~= "string" or not data then
			return
		end
		local outcome = Store.equipCosmetic(data, Cosmetics, id, knownPasses(player))
		if outcome == "ok" then
			local item = Store.findCosmetic(Cosmetics, id) :: any
			publishCosmetics(player)
			Remotes.get("CosmeticEquipped"):FireClient(player, item.slot)
		end
		MonetizationService.sendShopState(player)
	end)

	Remotes.get("ShopUnequip").OnServerEvent:Connect(function(player, slot)
		local data = services.PlayerDataService.get(player)
		if not allowShop(player) or typeof(slot) ~= "string" or not data then
			return
		end
		if Store.unequipCosmetic(data, slot) then
			publishCosmetics(player)
		end
		MonetizationService.sendShopState(player)
	end)

	-- The VIP tag lives on the character, so reapply it after each respawn.
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head")
			if passOwnership[player] and passOwnership[player].VIPDiver then
				applyVip(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		passOwnership[player] = nil
		verifying[player] = nil
	end)
end

return MonetizationService
