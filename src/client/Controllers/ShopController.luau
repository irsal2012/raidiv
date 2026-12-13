--!strict
-- The shop: one window for everything that's for sale. It opens from the shop building, from the
-- weapon stand and power-up bench (on their own tab), and from the SHOP button.
--
--   Power-Ups  gear levels, power-ups, backpacks and the Mermaid Tail
--   Weapons    every weapon, for Coins or Robux
--   Style      trails, tails, wings and lamp colours
--   Extras     game passes and Coin packs
--
-- A price in Coins is always the gold coin and a number; Robux has its own button to the right of
-- it. Neither does anything by itself: Coin buttons ask the server, which charges from its own
-- prices, and Robux buttons lead to Roblox's own purchase prompt. Robux items whose id is still 0
-- in Config/Monetization are hidden from players; Studio shows them greyed as "needs ID".

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Config = Shared:WaitForChild("Config")
local ArsenalConfig = require(Config:WaitForChild("Arsenal"))
local BackpackConfig = require(Config:WaitForChild("Backpack"))
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local Gear = require(Config:WaitForChild("Gear"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local ROW_HEIGHT = 80
local COIN_WIDTH, ROBUX_WIDTH, GAP = 112, 144, 6
-- The priciest backpack goes last in the list, after the tail.
local LAST_BACKPACK = 100

local TILES: { [string]: { text: string, color: Color3 } } = {
	tank = { text = "AIR", color = Color3.fromRGB(110, 200, 255) },
	fins = { text = "FINS", color = Color3.fromRGB(240, 200, 70) },
	lamp = { text = "LAMP", color = Color3.fromRGB(255, 225, 150) },
	sonar = { text = "SONAR", color = Color3.fromRGB(110, 235, 170) },
	StunGun = { text = "STUN", color = Color3.fromRGB(90, 170, 255) },
	SwimFaster = { text = "SWIM", color = Color3.fromRGB(60, 210, 190) },
	ArmorPlating = { text = "ARMOR", color = Color3.fromRGB(190, 160, 100) },
	SecondWind = { text = "2ND AIR", color = Color3.fromRGB(140, 220, 255) },
}
local PACK_COLOR = Color3.fromRGB(230, 150, 90)

local ShopController = {}

local localPlayer = Players.LocalPlayer
local livePrices: { [number]: number } = {}

-- The pass that unlocks each look.
local cosmeticByPass: { [string]: any } = {}
for _, item in Cosmetics do
	if item.pass then
		cosmeticByPass[item.pass] = item
	end
end

-- "Buy with Robux" over the price, using the real Creator Hub price in case Config is out of date.
local function showPrice(button: TextButton, id: number, infoType: Enum.InfoType, fallback: number)
	button.Text = `Buy with Robux\nR$ {Format.thousands(livePrices[id] or fallback)}`
	if livePrices[id] then
		return
	end
	task.spawn(function()
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
		if ok and info and info.PriceInRobux then
			livePrices[id] = info.PriceInRobux
			button.Text = `Buy with Robux\nR$ {Format.thousands(info.PriceInRobux)}`
		end
	end)
end

local function canShow(id: number): boolean
	return id ~= 0 or RunService:IsStudio()
end

function ShopController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false

	local openButton =
		Ui.button(gui, "SHOP", Color3.fromRGB(170, 120, 20), UDim2.new(0, 16, 0.5, 30), UDim2.fromOffset(110, 40))
	openButton.Name = "ShopButton"
	openButton.Visible = false

	local window = Ui.window(gui, "Shop", 620, 470)
	local panel = window.panel
	window.title.Size = UDim2.new(0.4, 0, 0, 28)
	local setBalance = Ui.amount(panel, UDim2.new(0.5, 0, 0, 14), UDim2.new(0.5, -66, 0, 26), Enum.TextXAlignment.Right)
	local list = Ui.scroller(panel, UDim2.fromOffset(16, 100), UDim2.new(1, -32, 1, -114), 8)

	local tab = "powerups"
	local shop: Types.ShopState? = nil
	local arsenal: Types.ArsenalState? = nil
	local diving = false
	local order = 0

	-- Pieces of a row: an icon on the left, texts, and one or two buttons on the right ---------------

	local function row(name: string): Frame
		order += 1
		local frame = Ui.frame(list, UDim2.new(), UDim2.new(1, -10, 0, ROW_HEIGHT), Ui.Row)
		frame.Name = name
		frame.LayoutOrder = order
		return frame
	end
	local function heading(text: string)
		order += 1
		Ui.label(list, text, UDim2.new(), UDim2.new(1, -10, 0, 20), Ui.Soft).LayoutOrder = order
	end
	local function texts(frame: Frame, name: string, description: string, stats: string?, buttons: number)
		local width = UDim2.new(1, -80 - 12 - ROBUX_WIDTH - (if buttons > 1 then COIN_WIDTH + GAP else 0), 0, 0)
		Ui.label(frame, name, UDim2.fromOffset(80, 8), width + UDim2.fromOffset(0, 20))
		local about = Ui.label(frame, description, UDim2.fromOffset(80, 31), width + UDim2.fromOffset(0, 28), Ui.Soft)
		about.Font = Enum.Font.Gotham
		about.TextScaled = false
		about.TextSize = 12
		about.TextWrapped = true
		about.TextYAlignment = Enum.TextYAlignment.Top
		if stats then
			Ui.label(
				frame,
				stats,
				UDim2.fromOffset(80, 60),
				width + UDim2.fromOffset(0, 14),
				Color3.fromRGB(150, 235, 215)
			)
		end
	end
	local function tile(frame: Frame, text: string, color: Color3): Frame
		local icon = Ui.frame(frame, UDim2.fromOffset(9, 9), UDim2.fromOffset(62, 62), color:Lerp(Ui.Panel, 0.55))
		local mark = Ui.label(icon, text, UDim2.fromOffset(4, 22), UDim2.new(1, -8, 0, 18), color)
		mark.Font = Enum.Font.GothamBlack
		mark.TextXAlignment = Enum.TextXAlignment.Center
		return icon
	end
	local function pips(icon: Frame, level: number, count: number, color: Color3)
		for pip = 1, count do
			Ui.frame(
				icon,
				UDim2.new(0.5, (pip - 1) * 11 - count * 5.5 + 1, 1, -12),
				UDim2.fromOffset(9, 6),
				if pip <= level then color else Ui.Panel
			)
		end
	end
	local function swatch(frame: Frame, color: { number }, color2: { number }?)
		local box = Ui.frame(frame, UDim2.fromOffset(9, 9), UDim2.fromOffset(62, 62), Color3.new(1, 1, 1))
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(Ui.rgb(color), Ui.rgb(color2 or color))
		gradient.Rotation = 45
		gradient.Parent = box
	end

	local function rightButton(frame: Frame, text: string, color: Color3): TextButton
		return Ui.button(
			frame,
			text,
			color,
			UDim2.new(1, -ROBUX_WIDTH - 8, 0, 13),
			UDim2.fromOffset(ROBUX_WIDTH, ROW_HEIGHT - 26)
		)
	end
	-- The price in Coins, as a button. Left of the Robux one if there is one.
	local function coinButton(frame: Frame, price: number, withRobux: boolean, buy: () -> ())
		local right = 8 + (if withRobux then ROBUX_WIDTH + GAP else 0)
		local affordable = arsenal ~= nil and arsenal.coins >= price
		local width = if withRobux then COIN_WIDTH else ROBUX_WIDTH
		Ui.priceButton(
			frame,
			Format.thousands(price),
			if affordable then Ui.Green else Ui.Grey,
			UDim2.new(1, -width - right, 0, 13),
			UDim2.fromOffset(width, ROW_HEIGHT - 26)
		).Activated
			:Connect(buy)
	end
	local function robuxButton(frame: Frame, id: number, infoType: Enum.InfoType, price: number, buy: () -> ())
		local button = rightButton(frame, "", if id == 0 then Ui.Grey else Ui.Robux)
		button.Name = "RobuxButton"
		if id == 0 then
			button.Text = `Buy with Robux\nR$ {Format.thousands(price)} (needs ID)`
		else
			showPrice(button, id, infoType, price)
		end
		button.Activated:Connect(buy)
	end
	-- The server checks the player doesn't own it yet, then opens Roblox's prompt.
	local function productButton(frame: Frame, product: any)
		robuxButton(frame, product.id, Enum.InfoType.Product, product.price, function()
			Remotes.get("BuyWithRobux"):FireServer(product.key)
		end)
	end
	local function productFor(kind: string, field: string, value: any): any?
		for _, product: any in Monetization.Products do
			if product.kind == kind and product[field] == value and canShow(product.id) then
				return product
			end
		end
		return nil
	end

	local function wearButtons(frame: Frame, item: any, equipped: boolean, removable: boolean)
		if equipped and removable then
			rightButton(frame, "Take off", Ui.Grey).Activated:Connect(function()
				Remotes.get("ShopUnequip"):FireServer(item.slot)
			end)
		elseif equipped then
			rightButton(frame, "Wearing", Ui.Grey)
		else
			rightButton(frame, "Wear", Ui.Blue).Activated:Connect(function()
				Remotes.get("ShopEquip"):FireServer(item.id)
			end)
		end
	end

	-- Rows ------------------------------------------------------------------------------------------

	-- Anything with levels: the gear tracks and the power-ups.
	local function levelRow(
		id: string,
		name: string,
		description: string,
		unit: string,
		values: { number },
		level: number,
		cost: number?,
		remote: string
	)
		local frame = row(id)
		local look = TILES[id]
		pips(tile(frame, look.text, look.color), level, #values, look.color)
		local stats = if level == 0
			then `Level 1: {values[1]}{unit}`
			elseif cost then `Now {values[level]}{unit}, next {values[level + 1]}{unit}`
			else `{values[level]}{unit}`
		texts(frame, if level > 0 then `{name}  Lv {level}` else name, description, stats, 1)
		if cost then
			coinButton(frame, cost, false, function()
				Remotes.get(remote):FireServer(id)
			end)
		else
			rightButton(frame, "MAX", Ui.Grey)
		end
	end

	local function backpackRow(state: Types.ArsenalState, backpack: any)
		local frame = row(`Backpack{backpack.slots}`)
		tile(frame, `{backpack.slots}`, PACK_COLOR)
		local owned = state.backpack >= backpack.slots
		local product = productFor("backpack", "slots", backpack.slots)
		texts(
			frame,
			`{backpack.name}: {backpack.slots} items`,
			`{backpack.description} Yours forever.`,
			if owned then nil else `You carry {state.backpack} now`,
			if owned or not product then 1 else 2
		)
		if owned then
			rightButton(frame, if state.backpack == backpack.slots then "In use" else "Owned", Ui.Grey)
			return
		end
		coinButton(frame, backpack.price, product ~= nil, function()
			Remotes.get("BuyBackpack"):FireServer(backpack.slots)
		end)
		if product then
			productButton(frame, product)
		end
	end

	-- Passes are sold by Roblox only: this button opens Roblox's own prompt.
	local function passRow(state: Types.ShopState, key: string): boolean
		local pass = (Monetization.GamePasses :: any)[key]
		local item = cosmeticByPass[key]
		if not canShow(pass.id) then
			return false
		end
		local frame = row(key)
		if item then
			swatch(frame, item.color, item.color2)
		else
			swatch(frame, { 255, 205, 60 }, { 170, 110, 20 })
		end
		texts(frame, pass.name, pass.description, nil, 1)
		if state.passes[key] and item then
			wearButtons(frame, item, state.equipped[item.slot] == item.id, true)
		elseif state.passes[key] then
			rightButton(frame, "Owned", Ui.Grey)
		else
			robuxButton(frame, pass.id, Enum.InfoType.GamePass, pass.price, function()
				if pass.id ~= 0 then
					MarketplaceService:PromptGamePassPurchase(localPlayer, pass.id)
				end
			end)
		end
		return true
	end

	local function powerUpRows(state: Types.ArsenalState, looks: Types.ShopState)
		for _, key in Gear.Shop do
			local track = Gear.Tracks[key]
			local level = state.gear[key] or 0
			levelRow(
				key,
				track.displayName,
				track.description,
				track.unit,
				track.values,
				level,
				Gear.nextCost(key, level),
				"BuyUpgrade"
			)
		end
		for _, powerUp in ArsenalConfig.PowerUps do
			local level = state.powerUps[powerUp.id] or 0
			levelRow(
				powerUp.id,
				powerUp.name,
				powerUp.description,
				powerUp.unit,
				powerUp.values,
				level,
				powerUp.costs[level + 1],
				"BuyPowerUp"
			)
		end
		for _, backpack in BackpackConfig.Tiers do
			if backpack.slots ~= LAST_BACKPACK then
				backpackRow(state, backpack)
			end
		end
		passRow(looks, "MermaidTail")
		for _, backpack in BackpackConfig.Tiers do
			if backpack.slots == LAST_BACKPACK then
				backpackRow(state, backpack)
			end
		end
	end

	local function weaponRows(state: Types.ArsenalState)
		for _, weapon in ArsenalConfig.Weapons do
			local frame = row(weapon.id)
			Ui.weaponIcon(frame, weapon.id, Ui.rgb(weapon.color), UDim2.fromOffset(9, 9), UDim2.fromOffset(62, 62))
			local owned = state.ownedWeapons[weapon.id] == true
			local product = productFor("weapon", "item", weapon.id)
			texts(
				frame,
				weapon.name,
				weapon.description,
				`Damage {weapon.damage}  |  Reach {weapon.range}  |  Every {weapon.cooldown}s`,
				if owned or not product then 1 else 2
			)
			if state.equippedWeapon == weapon.id then
				rightButton(frame, "Equipped", Ui.Grey)
			elseif owned then
				rightButton(frame, "Equip", Ui.Blue).Activated:Connect(function()
					Remotes.get("EquipWeapon"):FireServer(weapon.id)
				end)
			else
				coinButton(frame, weapon.price, product ~= nil, function()
					Remotes.get("BuyWeapon"):FireServer(weapon.id)
				end)
				if product then
					productButton(frame, product)
				end
			end
		end
	end

	local function styleRows(state: Types.ShopState)
		heading("Swim style")
		local shown = false
		for _, key in Monetization.PassOrder do
			if cosmeticByPass[key] then
				shown = passRow(state, key) or shown
			end
		end
		if not shown then
			heading("Coming soon")
		end
		heading("Lamp colours")
		for _, item in Cosmetics do
			local price = item.price
			if not price then
				continue
			end
			local frame = row(item.id)
			swatch(frame, item.color, item.color2)
			texts(frame, item.name, "The colour of your dive lamp", nil, 1)
			if price == 0 or state.ownedCosmetics[item.id] then
				wearButtons(frame, item, (state.equipped[item.slot] or "lamp_standard") == item.id, false)
			else
				coinButton(frame, price, false, function()
					Remotes.get("ShopBuyCosmetic"):FireServer(item.id)
				end)
			end
		end
	end

	local function extraRows(state: Types.ShopState)
		local shown = false
		for _, key in Monetization.PassOrder do
			if not cosmeticByPass[key] then
				shown = passRow(state, key) or shown
			end
		end
		for _, product: any in Monetization.Products do
			if product.kind == "coins" and canShow(product.id) then
				shown = true
				local frame = row(product.key)
				Ui.coin(frame, UDim2.fromOffset(17, 17), 46)
				texts(frame, `{Format.thousands(product.coins)} Coins`, "Added to your balance right away", nil, 1)
				productButton(frame, product)
			end
		end
		if not shown then
			heading("Coming soon")
		end
	end

	local function render()
		local gear, looks = arsenal, shop
		if gear then
			setBalance(Format.coins(gear.coins))
		end
		if not window.isOpen() or not gear or not looks then
			return
		end
		local scrolled = list.CanvasPosition -- buying something shouldn't jump back to the top
		Ui.clear(list)
		order = 0
		if tab == "powerups" then
			powerUpRows(gear, looks)
		elseif tab == "weapons" then
			weaponRows(gear)
		elseif tab == "style" then
			styleRows(looks)
		else
			extraRows(looks)
		end
		list.CanvasPosition = scrolled
	end

	local pickTab = Ui.tabs(panel, UDim2.fromOffset(16, 52), UDim2.new(1, -32, 0, 40), {
		{ key = "powerups", text = "Power-Ups" },
		{ key = "weapons", text = "Weapons" },
		{ key = "style", text = "Style" },
		{ key = "extras", text = "Extras" },
	}, function(key)
		if key ~= tab then
			list.CanvasPosition = Vector2.zero
		end
		tab = key
		render()
	end)

	local function refreshButton()
		openButton.Visible = not diving and (RunService:IsStudio() or (shop ~= nil and shop.unlocked))
	end
	openButton.Activated:Connect(function()
		if window.isOpen() then
			window.close()
			return
		end
		window.open()
		pickTab(tab)
		Remotes.get("ShopRequest"):FireServer()
		Remotes.get("RequestArsenal"):FireServer()
	end)
	Remotes.get("OpenShop").OnClientEvent:Connect(function(which: string)
		window.open()
		pickTab(which)
	end)
	Remotes.get("ShopState").OnClientEvent:Connect(function(state: Types.ShopState)
		shop = state
		refreshButton()
		render()
	end)
	Remotes.get("ArsenalState").OnClientEvent:Connect(function(state: Types.ArsenalState)
		arsenal = state
		render()
	end)
	Remotes.get("DiveState").OnClientEvent:Connect(function(state: Types.DiveState)
		if state.diving ~= diving then
			diving = state.diving
			refreshButton()
			if diving then
				window.close()
			end
		end
	end)

	gui.Parent = localPlayer:WaitForChild("PlayerGui")
end

return ShopController
