--!strict
-- The inventory window, behind the ITEMS button: relics (this dive's bag and the unsold pile),
-- gear to equip (and the backpack size), and cosmetics to wear. Also shows the "Will show when player swims" note beside
-- the button each time a mermaid tail is equipped. Read-only views of server state; every
-- equip is a request the server checks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Config = Shared:WaitForChild("Config")
local ArsenalConfig = require(Config:WaitForChild("Arsenal"))
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local Gear = require(Config:WaitForChild("Gear"))
local Palette = require(Config:WaitForChild("Palette"))
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local NOTE_SECONDS = 3
local NOTES: { [string]: string } = {
	tail = "Will show when player swims",
	trail = "Will show when player swims",
}
local SLOT_NAMES: { [string]: string } = { lamp = "Lamp", trail = "Trail", tail = "Tail", back = "Back", head = "Head" }

local InventoryController = {}

function InventoryController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Inventory"
	gui.ResetOnSpawn = false

	-- Beside SQUAD in the left-middle button block (doc/07 §5).
	local openButton =
		Ui.button(gui, "ITEMS", Color3.fromRGB(40, 130, 120), UDim2.new(0, 134, 0.5, -70), UDim2.fromOffset(110, 40))
	openButton.Name = "InventoryButton"

	local window = Ui.window(gui, "Inventory", 560, 450)
	local panel = window.panel
	window.title.Size = UDim2.new(0.4, 0, 0, 28)
	local capacityText =
		Ui.label(panel, "", UDim2.new(0.4, 0, 0, 16), UDim2.new(0.6, -66, 0, 22), Color3.fromRGB(230, 170, 120))
	capacityText.TextXAlignment = Enum.TextXAlignment.Right
	local list = Ui.scroller(panel, UDim2.fromOffset(16, 100), UDim2.new(1, -32, 1, -114), 6)

	local inventory: Types.InventoryState = { stored = {}, carried = {}, capacity = 0 }
	local arsenal: Types.ArsenalState = {
		coins = 0,
		ownedWeapons = {},
		equippedWeapon = "",
		powerUps = {},
		gear = {},
		backpack = 0,
	}
	local shop: Types.ShopState? = nil
	local tab = "relics"
	local diving = false
	local order = 0

	local function heading(text: string)
		order += 1
		Ui.label(list, text, UDim2.new(), UDim2.new(1, -10, 0, 20), Ui.Soft).LayoutOrder = order
	end
	local function row(height: number): Frame
		order += 1
		local frame = Ui.frame(list, UDim2.new(), UDim2.new(1, -10, 0, height), Ui.Row)
		frame.LayoutOrder = order
		return frame
	end
	local function empty(text: string)
		order += 1
		local note = Ui.label(list, text, UDim2.new(), UDim2.new(1, -10, 0, 20), Color3.fromRGB(130, 145, 160))
		note.Font = Enum.Font.Gotham
		note.LayoutOrder = order
	end

	local function relicRows(items: { Types.RelicItem })
		for _, group in Ui.groupRelics(items) do
			local frame = row(54)
			Ui.relicIcon(frame, group.relicKey, group.mutation, UDim2.fromOffset(6, 5), UDim2.fromOffset(44, 44))
			Ui.label(
				frame,
				Ui.relicName(group.relicKey, group.mutation),
				UDim2.fromOffset(60, 6),
				UDim2.new(0.65, -60, 0, 20)
			)
			Ui.label(
				frame,
				`{group.rarity}  x{#group.ids}`,
				UDim2.fromOffset(60, 30),
				UDim2.new(0.5, -60, 0, 16),
				Palette.Rarity[group.rarity]
			)
			Ui.amount(frame, UDim2.new(0.66, 0, 0, 17), UDim2.new(0.34, -12, 0, 20), Enum.TextXAlignment.Right)(
				Format.thousands(group.value * #group.ids)
			)
		end
	end

	local function renderRelics()
		if #inventory.carried > 0 then
			heading(
				`In your backpack on this dive ({#inventory.carried}/{inventory.capacity}): get out alive to keep them`
			)
			relicRows(inventory.carried)
		end
		heading(`Unsold relics ({#inventory.stored})`)
		if #inventory.stored == 0 then
			empty("None yet. Bring some up from a dive!")
		else
			relicRows(inventory.stored)
		end
	end

	local function renderGear()
		heading("Weapon")
		local armed = false
		for _, weapon in ArsenalConfig.Weapons do
			if not arsenal.ownedWeapons[weapon.id] then
				continue
			end
			armed = true
			local frame = row(54)
			Ui.weaponIcon(frame, weapon.id, Ui.rgb(weapon.color), UDim2.fromOffset(6, 5), UDim2.fromOffset(44, 44))
			Ui.label(frame, weapon.name, UDim2.fromOffset(60, 7), UDim2.new(0.6, -60, 0, 20))
			Ui.label(
				frame,
				`Damage {weapon.damage}   Reach {weapon.range}`,
				UDim2.fromOffset(60, 31),
				UDim2.new(0.6, -60, 0, 15),
				Ui.Soft
			)
			local equipped = arsenal.equippedWeapon == weapon.id
			local button = Ui.button(
				frame,
				if equipped then "Equipped" else "Equip",
				if equipped then Ui.Grey else Ui.Green,
				UDim2.new(0.7, 0, 0, 7),
				UDim2.new(0.3, -8, 0, 40)
			)
			button.Activated:Connect(function()
				if not equipped then
					Remotes.get("EquipWeapon"):FireServer(weapon.id)
				end
			end)
		end
		if not armed then
			empty("None yet. Sell what you find, then buy a knife at the SHOP.")
		end
		heading("Power-ups")
		local function owned(name: string, effect: string)
			local frame = row(40)
			Ui.label(frame, name, UDim2.fromOffset(12, 10), UDim2.new(0.5, -12, 0, 20))
			Ui.label(frame, effect, UDim2.new(0.5, 0, 0, 11), UDim2.new(0.5, -12, 0, 18), Ui.Soft).TextXAlignment =
				Enum.TextXAlignment.Right
		end
		owned("Backpack", `{arsenal.backpack} items`)
		for _, key in Gear.Shop do
			local track, level = Gear.Tracks[key], arsenal.gear[key] or 0
			if level > 0 then
				owned(`{track.displayName}  Lv {level}`, `{track.values[level]}{track.unit}`)
			end
		end
		for _, powerUp in ArsenalConfig.PowerUps do
			local level = arsenal.powerUps[powerUp.id] or 0
			if level > 0 then
				owned(`{powerUp.name}  Lv {level}`, `{powerUp.values[level]}{powerUp.unit}`)
			end
		end
	end

	local function renderCosmetics()
		local state = shop
		if not state then
			empty("Loading...")
			return
		end
		heading("Tap to wear or take off")
		for _, item in Cosmetics do
			local owned = if item.pass
				then state.passes[item.pass] == true
				else item.price == 0 or state.ownedCosmetics[item.id] == true
			if not owned then
				continue
			end
			local frame = row(46)
			local swatch = Ui.frame(frame, UDim2.fromOffset(8, 8), UDim2.fromOffset(30, 30), Color3.new(1, 1, 1))
			local gradient = Instance.new("UIGradient")
			gradient.Color = ColorSequence.new(Ui.rgb(item.color), Ui.rgb(item.color2 or item.color))
			gradient.Parent = swatch
			Ui.label(frame, item.name, UDim2.fromOffset(48, 5), UDim2.new(0.65, -48, 0, 20))
			Ui.label(
				frame,
				SLOT_NAMES[item.slot] or item.slot,
				UDim2.fromOffset(48, 27),
				UDim2.new(0.5, -48, 0, 14),
				Ui.Soft
			)
			local equipped = state.equipped[item.slot] == item.id
				or (item.id == "lamp_standard" and state.equipped.lamp == nil)
			local removable = equipped and item.slot ~= "lamp"
			local button = Ui.button(
				frame,
				if removable then "Take off" elseif equipped then "Wearing" else "Wear",
				if equipped then Ui.Grey else Ui.Green,
				UDim2.new(0.7, 0, 0, 4),
				UDim2.new(0.3, -8, 0, 38)
			)
			button.Activated:Connect(function()
				if removable then
					Remotes.get("ShopUnequip"):FireServer(item.slot)
				elseif not equipped then
					Remotes.get("ShopEquip"):FireServer(item.id)
				end
			end)
		end
	end

	-- Backpack use while diving, its size otherwise.
	local function refreshCapacity()
		local carried, size = #inventory.carried, inventory.capacity
		capacityText.Text = if diving then `Backpack {carried} / {size}` else `Backpack holds {size}`
		openButton.Text = if diving
			then `BAG {carried}/{size}`
			elseif #inventory.stored > 0 then `ITEMS {#inventory.stored}`
			else "ITEMS"
	end

	local function render()
		if not window.isOpen() then
			return
		end
		Ui.clear(list)
		order = 0
		if tab == "relics" then
			renderRelics()
		elseif tab == "gear" then
			renderGear()
		else
			renderCosmetics()
		end
	end

	local pickTab = Ui.tabs(panel, UDim2.fromOffset(16, 52), UDim2.new(1, -32, 0, 40), {
		{ key = "relics", text = "Relics" },
		{ key = "gear", text = "Gear" },
		{ key = "cosmetics", text = "Cosmetics" },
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
		Remotes.get("RequestInventory"):FireServer()
		Remotes.get("RequestArsenal"):FireServer()
		Remotes.get("ShopRequest"):FireServer()
	end)

	Remotes.get("InventoryState").OnClientEvent:Connect(function(state: Types.InventoryState)
		inventory = state
		refreshCapacity()
		if tab == "relics" then
			render()
		end
	end)
	Remotes.get("ArsenalState").OnClientEvent:Connect(function(state: Types.ArsenalState)
		arsenal = state
		if tab == "gear" then
			render()
		end
	end)
	Remotes.get("ShopState").OnClientEvent:Connect(function(state: Types.ShopState)
		shop = state
		if tab == "cosmetics" then
			render()
		end
	end)
	Remotes.get("DiveState").OnClientEvent:Connect(function(state: Types.DiveState)
		if state.diving ~= diving then
			diving = state.diving
			refreshCapacity()
		end
	end)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- The note sits just under the ITEMS button, above any open window.
	local noteGui = Instance.new("ScreenGui")
	noteGui.Name = "InventoryNote"
	noteGui.ResetOnSpawn = false
	noteGui.DisplayOrder = 20
	local note = Ui.frame(noteGui, UDim2.new(0, 134, 0.5, -24), UDim2.fromOffset(250, 34), Color3.fromRGB(28, 120, 125))
	note.Visible = false
	local noteText = Ui.label(note, "", UDim2.fromOffset(10, 8), UDim2.new(1, -20, 1, -16))
	noteText.TextXAlignment = Enum.TextXAlignment.Center
	noteGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local noteToken = 0
	Remotes.get("CosmeticEquipped").OnClientEvent:Connect(function(slot: string)
		local message = NOTES[slot]
		if not message then
			return
		end
		noteToken += 1
		local token = noteToken
		noteText.Text = message
		note.Visible = true
		note.BackgroundTransparency = 1
		noteText.TextTransparency = 1
		TweenService:Create(note, TweenInfo.new(0.2), { BackgroundTransparency = 0.05 }):Play()
		TweenService:Create(noteText, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
		task.delay(NOTE_SECONDS, function()
			if noteToken == token then
				note.Visible = false
			end
		end)
	end)
end

return InventoryController
