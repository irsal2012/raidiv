--!strict
-- The SHOP window. Premium looks and passes (Robux, through Roblox's own purchase prompt), lamp
-- colours (Pearls, checked on the server) and Pearl packs (Robux). The SHOP button appears after
-- the first extraction. Robux items whose id is still 0 in Config/Monetization are hidden from
-- players; Studio shows them marked "Needs ID" so they aren't forgotten.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Config = Shared:WaitForChild("Config")
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local ROW_HEIGHT = 58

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

-- Puts the real Creator Hub price on the button, in case Config is out of date.
local function showPrice(button: TextButton, id: number, infoType: Enum.InfoType, fallback: number)
	button.Text = `R$ {livePrices[id] or fallback}`
	if id == 0 or livePrices[id] then
		return
	end
	task.spawn(function()
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
		if ok and info and info.PriceInRobux then
			livePrices[id] = info.PriceInRobux
			button.Text = `R$ {info.PriceInRobux}`
		end
	end)
end

function ShopController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false

	local openButton =
		Ui.button(gui, "SHOP", Color3.fromRGB(170, 120, 20), UDim2.new(0, 16, 0.5, 30), UDim2.fromOffset(110, 40))
	openButton.Name = "ShopButton"
	openButton.Visible = false

	local window = Ui.window(gui, "Shop", 540, 460)
	local panel = window.panel
	window.title.Size = UDim2.new(0.4, 0, 0, 28)
	local pearlsText =
		Ui.label(panel, "", UDim2.new(0.5, 0, 0, 16), UDim2.new(0.5, -64, 0, 22), Color3.fromRGB(230, 225, 245))
	pearlsText.TextXAlignment = Enum.TextXAlignment.Right
	local list = Ui.scroller(panel, UDim2.fromOffset(16, 100), UDim2.new(1, -32, 1, -114), 6)

	local tab = "looks"
	local shop: Types.ShopState? = nil
	local order = 0

	local function row(name: string, description: string?): Frame
		order += 1
		local frame = Ui.frame(list, UDim2.new(), UDim2.new(1, -10, 0, ROW_HEIGHT), Ui.Row)
		frame.LayoutOrder = order
		Ui.label(frame, name, UDim2.fromOffset(58, if description then 8 else 18), UDim2.new(0.68, -62, 0, 21))
		if description then
			local about = Ui.label(frame, description, UDim2.fromOffset(58, 34), UDim2.new(0.68, -62, 0, 15), Ui.Soft)
			about.Font = Enum.Font.Gotham
		end
		return frame
	end
	local function swatch(frame: Frame, item: any)
		local box = Ui.frame(frame, UDim2.fromOffset(8, 9), UDim2.fromOffset(40, 40), Color3.new(1, 1, 1))
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(Ui.rgb(item.color), Ui.rgb(item.color2 or item.color))
		gradient.Rotation = 45
		gradient.Parent = box
	end
	local function action(frame: Frame, text: string, color: Color3): TextButton
		return Ui.button(frame, text, color, UDim2.new(0.68, 4, 0, 9), UDim2.new(0.32, -12, 0, 40))
	end
	local function note(text: string)
		order += 1
		local label = Ui.label(list, text, UDim2.new(), UDim2.new(1, -10, 0, 22), Ui.Soft)
		label.Font = Enum.Font.Gotham
		label.LayoutOrder = order
	end

	local function equipButtons(frame: Frame, item: any, equipped: boolean, removable: boolean)
		if equipped and removable then
			action(frame, "Take off", Ui.Grey).Activated:Connect(function()
				Remotes.get("ShopUnequip"):FireServer(item.slot)
			end)
		elseif equipped then
			action(frame, "Wearing", Ui.Grey)
		else
			action(frame, "Wear", Ui.Green).Activated:Connect(function()
				Remotes.get("ShopEquip"):FireServer(item.id)
			end)
		end
	end

	-- Passes are sold by Roblox only: this button opens Roblox's own prompt.
	local function passRows(state: Types.ShopState, looks: boolean)
		local shown = false
		for _, key in Monetization.PassOrder do
			local pass = (Monetization.GamePasses :: any)[key]
			local item = cosmeticByPass[key]
			if (item ~= nil) ~= looks or (pass.id == 0 and not RunService:IsStudio()) then
				continue
			end
			shown = true
			local frame = row(pass.name, pass.description)
			swatch(frame, item or { color = { 255, 205, 60 }, color2 = { 170, 110, 20 } })
			if state.passes[key] then
				if item then
					equipButtons(frame, item, state.equipped[item.slot] == item.id, true)
				else
					action(frame, "Owned", Ui.Grey)
				end
			elseif pass.id == 0 then
				action(frame, `Needs ID (R$ {pass.price})`, Ui.Grey)
			else
				local buy = action(frame, "", Ui.Robux)
				showPrice(buy, pass.id, Enum.InfoType.GamePass, pass.price)
				buy.Activated:Connect(function()
					MarketplaceService:PromptGamePassPurchase(localPlayer, pass.id)
				end)
			end
		end
		if not shown then
			note("Coming soon")
		end
	end

	local function lampRows(state: Types.ShopState)
		for _, item in Cosmetics do
			local price = item.price
			if not price then
				continue
			end
			local frame = row(item.name)
			swatch(frame, item)
			if price == 0 or state.ownedCosmetics[item.id] then
				equipButtons(frame, item, (state.equipped[item.slot] or "lamp_standard") == item.id, false)
			else
				action(frame, `{price} Pearls`, if state.pearls >= price then Ui.Green else Ui.Grey).Activated:Connect(
					function()
						Remotes.get("ShopBuyCosmetic"):FireServer(item.id)
					end
				)
			end
		end
	end

	local function pearlRows()
		local shown = false
		for _, pack in Monetization.PearlPacks do
			if pack.id == 0 and not RunService:IsStudio() then
				continue
			end
			shown = true
			local frame = row(`{pack.pearls} Pearls`)
			swatch(frame, { color = { 250, 245, 255 }, color2 = { 190, 180, 220 } })
			if pack.id == 0 then
				action(frame, `Needs ID (R$ {pack.price})`, Ui.Grey)
			else
				local buy = action(frame, "", Ui.Robux)
				showPrice(buy, pack.id, Enum.InfoType.Product, pack.price)
				buy.Activated:Connect(function()
					MarketplaceService:PromptProductPurchase(localPlayer, pack.id)
				end)
			end
		end
		if not shown then
			note("Coming soon")
		end
	end

	local function render()
		local state = shop
		if not state then
			return
		end
		pearlsText.Text = `{state.pearls} Pearls`
		if not window.isOpen() then
			return
		end
		Ui.clear(list)
		order = 0
		if tab == "looks" then
			passRows(state, true)
		elseif tab == "lamps" then
			lampRows(state)
		elseif tab == "passes" then
			passRows(state, false)
		else
			pearlRows()
		end
	end

	local pickTab = Ui.tabs(panel, UDim2.fromOffset(16, 52), UDim2.new(1, -32, 0, 40), {
		{ key = "looks", text = "Swim Style" },
		{ key = "lamps", text = "Lamps" },
		{ key = "passes", text = "Passes" },
		{ key = "pearls", text = "Pearls" },
	}, function(key)
		tab = key
		render()
	end)

	openButton.Activated:Connect(function()
		if window.isOpen() then
			window.close()
			return
		end
		window.open()
		pickTab(tab)
		Remotes.get("ShopRequest"):FireServer()
	end)
	Remotes.get("ShopState").OnClientEvent:Connect(function(state: Types.ShopState)
		shop = state
		openButton.Visible = state.unlocked or RunService:IsStudio()
		render()
	end)

	gui.Parent = localPlayer:WaitForChild("PlayerGui")
end

return ShopController
