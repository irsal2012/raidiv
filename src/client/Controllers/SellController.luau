--!strict
-- The selling window. Opens when the player uses the gold counter: every unsold relic with its
-- icon, rarity, count and price, steppers to pick how many of each, Select all, and a running
-- total. Confirm sends the chosen relic ids; the server checks them and decides the payout.
-- Nothing is selected to begin with, and Cancel sells nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Palette = require(Shared:WaitForChild("Config"):WaitForChild("Palette"))
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local ROW_HEIGHT = 60
local PRECIOUS_TIER = 5 -- Legendary and up ask for a second tap
local CONFIRM_SECONDS = 3
local REPLY_TIMEOUT = 5

local SellController = {}

function SellController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Sell"
	gui.ResetOnSpawn = false
	gui.Enabled = true

	local window = Ui.window(gui, "Sell relics", 560, 460)
	local panel = window.panel
	Ui.label(
		panel,
		"Pick what to sell. Everything else stays yours.",
		UDim2.fromOffset(16, 46),
		UDim2.new(1, -200, 0, 18),
		Ui.Soft
	).Font =
		Enum.Font.Gotham
	local selectAll = Ui.button(panel, "Select all", Ui.Blue, UDim2.new(1, -164, 0, 50), UDim2.fromOffset(148, 36))
	local list = Ui.scroller(panel, UDim2.fromOffset(16, 92), UDim2.new(1, -32, 1, -164), 6)

	local footer = Ui.frame(panel, UDim2.new(0, 16, 1, -62), UDim2.new(1, -32, 0, 48))
	Ui.label(footer, "You receive", UDim2.fromOffset(0, 0), UDim2.new(0.36, 0, 0, 16), Ui.Soft)
	local totalText = Ui.label(footer, "0 Coins", UDim2.fromOffset(0, 17), UDim2.new(0.36, 0, 0, 30), Ui.Gold)
	local cancel = Ui.button(footer, "Cancel", Ui.Grey, UDim2.new(0.38, 0, 0, 2), UDim2.new(0.22, 0, 1, -4))
	local confirm = Ui.button(footer, "Sell", Ui.Green, UDim2.new(0.62, 0, 0, 2), UDim2.new(0.38, 0, 1, -4))

	local groups: { Ui.Group } = {}
	local chosen: { number } = {} -- how many of groups[i]
	local refreshRow: { () -> () } = {}
	local waiting = false
	local armed = false -- second tap on a precious sale
	local armToken = 0

	local function refresh()
		local count, total, everything, precious = 0, 0, 0, false
		for i, group in groups do
			count += chosen[i]
			everything += #group.ids
			total += chosen[i] * group.value
			if chosen[i] > 0 and group.tier >= PRECIOUS_TIER then
				precious = true
			end
			refreshRow[i]()
		end
		if not precious or count == 0 then
			armed = false
		end
		totalText.Text = `{Format.thousands(total)} Coins`
		selectAll.Text = if everything > 0 and count == everything then "Clear all" else "Select all"
		confirm.BackgroundColor3 = if count > 0 and not waiting then (if armed then Ui.Red else Ui.Green) else Ui.Grey
		confirm.Text = if waiting
			then "Selling..."
			elseif count == 0 then "Nothing selected"
			elseif armed then "Really sell it?"
			else `Sell {count} relic{if count == 1 then "" else "s"}`
	end

	local function choose(index: number, amount: number)
		if waiting then
			return
		end
		chosen[index] = math.clamp(amount, 0, #groups[index].ids)
		armed = false
		refresh()
	end

	local function build(items: { Types.RelicItem })
		Ui.clear(list)
		groups = Ui.groupRelics(items)
		chosen, refreshRow = {}, {}
		armed = false
		for i, group in groups do
			chosen[i] = 0
			local color = Palette.Rarity[group.rarity]
			local row = Ui.frame(list, UDim2.new(), UDim2.new(1, -10, 0, ROW_HEIGHT), Ui.Row)
			row.LayoutOrder = i
			local outline = Instance.new("UIStroke")
			outline.Color = Ui.Gold
			outline.Thickness = 2
			outline.Enabled = false
			outline.Parent = row
			Ui.relicIcon(row, group.relicKey, group.mutation, UDim2.fromOffset(6, 6), UDim2.fromOffset(48, 48))
			Ui.label(
				row,
				Ui.relicName(group.relicKey, group.mutation),
				UDim2.fromOffset(64, 7),
				UDim2.new(0.5, -64, 0, 21)
			)
			Ui.label(row, `{group.rarity}  x{#group.ids}`, UDim2.fromOffset(64, 33), UDim2.new(0.3, -64, 0, 17), color)
			local each = Ui.label(
				row,
				`{Format.thousands(group.value)} each`,
				UDim2.new(0.3, 4, 0, 33),
				UDim2.new(0.2, 0, 0, 17),
				Ui.Gold
			)
			each.Font = Enum.Font.Gotham

			-- Tapping the row anywhere but the steppers toggles the whole stack.
			local toggle = Instance.new("TextButton")
			toggle.BackgroundTransparency = 1
			toggle.Text = ""
			toggle.Size = UDim2.new(0.5, 0, 1, 0)
			toggle.Parent = row
			toggle.Activated:Connect(function()
				choose(i, if chosen[i] == #group.ids then 0 else #group.ids)
			end)

			local less = Ui.button(row, "-", Ui.Grey, UDim2.new(0.52, 0, 0, 10), UDim2.fromOffset(40, 40))
			local amount = Ui.label(row, "", UDim2.new(0.52, 44, 0, 19), UDim2.fromOffset(56, 22))
			amount.TextXAlignment = Enum.TextXAlignment.Center
			local more = Ui.button(row, "+", Ui.Blue, UDim2.new(0.52, 104, 0, 10), UDim2.fromOffset(40, 40))
			local subtotal = Ui.label(row, "", UDim2.new(0.52, 150, 0, 19), UDim2.new(0.48, -158, 0, 22), Ui.Gold)
			subtotal.TextXAlignment = Enum.TextXAlignment.Right
			less.Activated:Connect(function()
				choose(i, chosen[i] - 1)
			end)
			more.Activated:Connect(function()
				choose(i, chosen[i] + 1)
			end)
			refreshRow[i] = function()
				amount.Text = `{chosen[i]}/{#group.ids}`
				subtotal.Text = if chosen[i] > 0 then Format.coins(chosen[i] * group.value) else ""
				outline.Enabled = chosen[i] > 0
			end
		end
		refresh()
	end

	selectAll.Activated:Connect(function()
		if waiting then
			return
		end
		local all = true
		for i, group in groups do
			all = all and chosen[i] == #group.ids
		end
		for i, group in groups do
			chosen[i] = if all then 0 else #group.ids
		end
		armed = false
		refresh()
	end)
	cancel.Activated:Connect(window.close)

	confirm.Activated:Connect(function()
		local ids, precious = {}, false
		for i, group in groups do
			for n = 1, chosen[i] do
				table.insert(ids, group.ids[n])
			end
			precious = precious or (chosen[i] > 0 and group.tier >= PRECIOUS_TIER)
		end
		if waiting or #ids == 0 then
			return
		end
		armToken += 1
		local token = armToken
		if precious and not armed then
			armed = true
			refresh()
			task.delay(CONFIRM_SECONDS, function()
				if armToken == token and not waiting then
					armed = false
					refresh()
				end
			end)
			return
		end
		waiting = true
		refresh()
		Remotes.get("SellRelics"):FireServer(ids)
		task.delay(REPLY_TIMEOUT, function()
			if armToken == token and waiting then
				waiting = false -- e.g. the player walked out of range
				refresh()
			end
		end)
	end)

	Remotes.get("OpenSell").OnClientEvent:Connect(function(items: { Types.RelicItem })
		waiting = false
		build(items)
		window.open()
	end)
	Remotes.get("SellResult").OnClientEvent:Connect(function(_: number, _: number, items: { Types.RelicItem })
		waiting = false
		build(items)
		if #items == 0 then
			window.close()
		end
	end)
	Remotes.get("DiveState").OnClientEvent:Connect(function(state: Types.DiveState)
		if state.diving then
			window.close()
		end
	end)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return SellController
