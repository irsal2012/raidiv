--!strict
-- The Power Shop window: weapons and power-ups for Coins. Opens from either kiosk, on that
-- kiosk's tab. Prices shown come from the shared config; the server charges from its own copy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local ArsenalConfig = require(Shared:WaitForChild("Config"):WaitForChild("Arsenal"))
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local ROW_HEIGHT = 78
local GLYPHS: { [string]: { text: string, color: Color3 } } = {
	StunGun = { text = "STUN", color = Color3.fromRGB(90, 170, 255) },
	SwimFaster = { text = "SWIM", color = Color3.fromRGB(60, 210, 190) },
	ArmorPlating = { text = "ARMOR", color = Color3.fromRGB(190, 160, 100) },
	SecondWind = { text = "AIR", color = Color3.fromRGB(140, 220, 255) },
}

local ArsenalController = {}

function ArsenalController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Arsenal"
	gui.ResetOnSpawn = false

	local window = Ui.window(gui, "Power Shop", 560, 460)
	local panel = window.panel
	local coinsText = Ui.label(panel, "", UDim2.new(0.5, 0, 0, 15), UDim2.new(0.5, -64, 0, 24), Ui.Gold)
	coinsText.TextXAlignment = Enum.TextXAlignment.Right
	window.title.Size = UDim2.new(0.5, -16, 0, 28)
	local list = Ui.scroller(panel, UDim2.fromOffset(16, 100), UDim2.new(1, -32, 1, -114), 8)

	local tab = "weapons"
	local state: Types.ArsenalState? = nil

	local function row(order: number): Frame
		local frame = Ui.frame(list, UDim2.new(), UDim2.new(1, -10, 0, ROW_HEIGHT), Ui.Row)
		frame.LayoutOrder = order
		return frame
	end
	local function texts(frame: Frame, name: string, description: string, stats: string)
		Ui.label(frame, name, UDim2.fromOffset(80, 7), UDim2.new(0.72, -84, 0, 21))
		local about = Ui.label(frame, description, UDim2.fromOffset(80, 30), UDim2.new(0.72, -84, 0, 22), Ui.Soft)
		about.Font = Enum.Font.Gotham
		about.TextScaled = false
		about.TextSize = 12
		about.TextWrapped = true
		about.TextYAlignment = Enum.TextYAlignment.Top
		Ui.label(frame, stats, UDim2.fromOffset(80, 57), UDim2.new(0.72, -84, 0, 15), Color3.fromRGB(150, 235, 215))
	end
	local function action(frame: Frame, text: string, color: Color3): TextButton
		return Ui.button(frame, text, color, UDim2.new(0.72, 4, 0, 18), UDim2.new(0.28, -14, 0, 42))
	end

	local function render()
		local now = state
		if not now then
			return
		end
		coinsText.Text = `{Format.coins(now.coins)} Coins`
		if not window.isOpen() then
			return
		end
		Ui.clear(list)
		if tab == "weapons" then
			for i, weapon in ArsenalConfig.Weapons do
				local frame = row(i)
				Ui.weaponIcon(frame, weapon.id, Ui.rgb(weapon.color), UDim2.fromOffset(8, 8), UDim2.fromOffset(62, 62))
				texts(
					frame,
					weapon.name,
					weapon.description,
					`Damage {weapon.damage}  |  Reach {weapon.range}  |  Every {weapon.cooldown}s`
				)
				local owned = now.ownedWeapons[weapon.id] == true
				if now.equippedWeapon == weapon.id then
					action(frame, "Equipped", Ui.Grey)
				elseif owned then
					action(frame, "Equip", Ui.Blue).Activated:Connect(function()
						Remotes.get("EquipWeapon"):FireServer(weapon.id)
					end)
				else
					local affordable = now.coins >= weapon.price
					action(frame, Format.thousands(weapon.price), if affordable then Ui.Green else Ui.Grey).Activated:Connect(
						function()
							Remotes.get("BuyWeapon"):FireServer(weapon.id)
						end
					)
				end
			end
			return
		end
		for i, powerUp in ArsenalConfig.PowerUps do
			local frame = row(i)
			local glyph = GLYPHS[powerUp.id]
			local icon =
				Ui.frame(frame, UDim2.fromOffset(8, 8), UDim2.fromOffset(62, 62), glyph.color:Lerp(Ui.Panel, 0.55))
			local mark = Ui.label(icon, glyph.text, UDim2.fromOffset(4, 22), UDim2.new(1, -8, 0, 18), glyph.color)
			mark.Font = Enum.Font.GothamBlack
			mark.TextXAlignment = Enum.TextXAlignment.Center
			local level = now.powerUps[powerUp.id] or 0
			local cost = powerUp.costs[level + 1]
			for pip = 1, #powerUp.costs do
				Ui.frame(
					icon,
					UDim2.new(0.5, (pip - 1) * 14 - #powerUp.costs * 7 + 2, 1, -13),
					UDim2.fromOffset(10, 6),
					if pip <= level then glyph.color else Ui.Panel
				)
			end
			local stats = if level == 0
				then `Level 1: {powerUp.values[1]}{powerUp.unit}`
				elseif
					cost
				then `Now {powerUp.values[level]}{powerUp.unit}, next {powerUp.values[level + 1]}{powerUp.unit}`
				else `{powerUp.values[level]}{powerUp.unit}`
			texts(frame, if level > 0 then `{powerUp.name}  Lv {level}` else powerUp.name, powerUp.description, stats)
			if cost then
				action(frame, Format.thousands(cost), if now.coins >= cost then Ui.Green else Ui.Grey).Activated:Connect(
					function()
						Remotes.get("BuyPowerUp"):FireServer(powerUp.id)
					end
				)
			else
				action(frame, "MAX", Ui.Grey)
			end
		end
	end

	local pickTab = Ui.tabs(panel, UDim2.fromOffset(16, 52), UDim2.new(1, -32, 0, 40), {
		{ key = "weapons", text = "Weapons" },
		{ key = "powerups", text = "Power-ups" },
	}, function(key)
		tab = key
		render()
	end)

	Remotes.get("ArsenalState").OnClientEvent:Connect(function(newState: Types.ArsenalState)
		state = newState
		render()
	end)
	Remotes.get("OpenArsenal").OnClientEvent:Connect(function(which: string)
		window.open()
		pickTab(which)
	end)
	Remotes.get("DiveState").OnClientEvent:Connect(function(dive: Types.DiveState)
		if dive.diving then
			window.close()
		end
	end)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return ArsenalController
