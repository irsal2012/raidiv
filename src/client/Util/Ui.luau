--!strict
-- Shared UI kit for the game's windows (doc/07 §5): one look, 40 px touch targets, 3D icons
-- made from the real item models. Windows opened with `Ui.window` close each other, so two
-- never stack up on a phone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RelicArt = require(Shared:WaitForChild("Art"):WaitForChild("RelicArt"))
local WeaponArt = require(Shared:WaitForChild("Art"):WaitForChild("WeaponArt"))
local Config = Shared:WaitForChild("Config")
local Palette = require(Config:WaitForChild("Palette"))
local Relics = require(Config:WaitForChild("Relics"))

local Ui = {}

Ui.Panel = Color3.fromRGB(13, 24, 36)
Ui.Row = Color3.fromRGB(24, 38, 52)
Ui.Green = Color3.fromRGB(38, 160, 92)
Ui.Grey = Color3.fromRGB(70, 80, 90)
Ui.Red = Color3.fromRGB(170, 56, 60)
Ui.Blue = Color3.fromRGB(34, 110, 170)
Ui.Robux = Color3.fromRGB(0, 140, 90)
Ui.Gold = Color3.fromRGB(255, 205, 60)
Ui.Soft = Color3.fromRGB(160, 190, 210)

function Ui.corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 8)
	corner.Parent = parent
end

function Ui.frame(parent: Instance, position: UDim2, size: UDim2, color: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.BorderSizePixel = 0
	frame.Position = position
	frame.Size = size
	if color then
		frame.BackgroundColor3 = color
		Ui.corner(frame)
	else
		frame.BackgroundTransparency = 1
	end
	frame.Parent = parent
	return frame
end

function Ui.label(parent: Instance, text: string, position: UDim2, size: UDim2, color: Color3?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Position = position
	label.Size = size
	label.Parent = parent
	return label
end

function Ui.button(parent: Instance, text: string, color: Color3, position: UDim2, size: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.Font = Enum.Font.GothamBlack
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextScaled = true
	button.Text = text
	button.BackgroundColor3 = color
	button.Position = position
	button.Size = size
	Ui.corner(button)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.16, 0)
	padding.PaddingBottom = UDim.new(0.16, 0)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = button
	button.Parent = parent
	return button
end

-- Money -------------------------------------------------------------------------------------------

-- The Coin symbol: the same drawn gold coin everywhere, so it looks alike on every device.
function Ui.coin(parent: Instance, position: UDim2, size: number): Frame
	local coin = Ui.frame(parent, position, UDim2.fromOffset(size, size), Ui.Gold)
	coin.Name = "Coin"
	local corner = coin:FindFirstChildOfClass("UICorner") :: UICorner
	corner.CornerRadius = UDim.new(0.5, 0)
	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromRGB(190, 140, 30)
	rim.Thickness = math.max(1, size / 14)
	rim.Parent = coin
	local mark = Ui.label(coin, "C", UDim2.new(), UDim2.fromScale(1, 1), Color3.fromRGB(150, 100, 20))
	mark.Font = Enum.Font.GothamBlack
	mark.TextXAlignment = Enum.TextXAlignment.Center
	return coin
end

-- The Coin symbol followed by an amount, as tall as `size`. Returns a setter; nil hides it.
function Ui.amount(parent: Instance, position: UDim2, size: UDim2, align: Enum.TextXAlignment?): (text: string?) -> ()
	local holder = Ui.frame(parent, position, size)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = if align == Enum.TextXAlignment.Right
		then Enum.HorizontalAlignment.Right
		else Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = holder
	local height = size.Y.Offset
	Ui.coin(holder, UDim2.new(), height - 2).LayoutOrder = 1
	local label = Ui.label(holder, "", UDim2.new(), UDim2.new(0, 0, 1, 0), Ui.Gold)
	label.LayoutOrder = 2
	label.TextScaled = false
	label.TextSize = height
	label.AutomaticSize = Enum.AutomaticSize.X
	return function(text: string?)
		holder.Visible = text ~= nil
		label.Text = text or ""
	end
end

-- A button whose label is a price in Coins.
function Ui.priceButton(parent: Instance, price: string, color: Color3, position: UDim2, size: UDim2): TextButton
	local button = Ui.button(parent, price, color, position, size)
	button.Name = "CoinButton"
	local padding = button:FindFirstChildOfClass("UIPadding") :: UIPadding
	padding.PaddingLeft = UDim.new(0, 38)
	local coin = Ui.coin(button, UDim2.new(0, -31, 0.5, 0), 24) -- in the space left of the number
	coin.AnchorPoint = Vector2.new(0, 0.5)
	return button
end

function Ui.scroller(parent: Instance, position: UDim2, size: UDim2, gap: number): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = position
	list.Size = size
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollBarThickness = 6
	list.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	return list
end

function Ui.clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Windows ---------------------------------------------------------------------------------------

export type Window = {
	gui: ScreenGui,
	panel: Frame,
	title: TextLabel,
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	onClose: (() -> ())?,
}

local windows: { Window } = {}

-- A centered panel with a title and a close button, hidden until opened.
function Ui.window(gui: ScreenGui, title: string, width: number, height: number): Window
	local panel = Ui.frame(gui, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(width, height), Ui.Panel)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundTransparency = 0.04
	panel.Active = true -- clicks on the window don't swing a weapon behind it
	panel.Visible = false
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(60, 130, 150)
	stroke.Transparency = 0.4
	stroke.Thickness = 2
	stroke.Parent = panel

	local window = {
		gui = gui,
		panel = panel,
		title = Ui.label(panel, title, UDim2.fromOffset(16, 13), UDim2.new(1, -80, 0, 28)),
	} :: Window
	window.close = function()
		if panel.Visible then
			panel.Visible = false
			if window.onClose then
				window.onClose()
			end
		end
	end
	window.open = function()
		for _, other in windows do
			if other ~= window then
				other.close()
			end
		end
		panel.Visible = true
	end
	window.isOpen = function()
		return panel.Visible
	end
	Ui.button(panel, "X", Ui.Red, UDim2.new(1, -52, 0, 8), UDim2.fromOffset(44, 38)).Activated:Connect(window.close)
	table.insert(windows, window)
	return window
end

-- Close every window, e.g. when a dive starts.
function Ui.closeAll()
	for _, window in windows do
		window.close()
	end
end

-- A row of tab buttons. `onPick` runs with the tab's key when it changes; returns a setter.
function Ui.tabs(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	tabs: { { key: string, text: string } },
	onPick: (key: string) -> ()
): (key: string) -> ()
	local holder = Ui.frame(parent, position, size)
	local buttons: { [string]: TextButton } = {}
	local function pick(key: string)
		for other, button in buttons do
			button.BackgroundColor3 = if other == key then Ui.Blue else Ui.Row
		end
		onPick(key)
	end
	for i, tab in tabs do
		local button = Ui.button(
			holder,
			tab.text,
			Ui.Row,
			UDim2.new((i - 1) / #tabs, if i == 1 then 0 else 3, 0, 0),
			UDim2.new(1 / #tabs, -6, 1, 0)
		)
		buttons[tab.key] = button
		button.Activated:Connect(function()
			pick(tab.key)
		end)
	end
	return pick
end

-- Item icons ------------------------------------------------------------------------------------

local function viewport(parent: Instance, position: UDim2, size: UDim2, model: Model, distance: number, tint: Color3)
	local view = Instance.new("ViewportFrame")
	view.BackgroundColor3 = tint:Lerp(Color3.fromRGB(10, 18, 28), 0.72)
	view.BorderSizePixel = 0
	view.Position = position
	view.Size = size
	view.Ambient = Color3.fromRGB(170, 180, 190)
	view.LightColor = Color3.fromRGB(255, 250, 235)
	view.LightDirection = Vector3.new(-0.6, -1, -0.8)
	Ui.corner(view)
	local stroke = Instance.new("UIStroke")
	stroke.Color = tint
	stroke.Thickness = 2
	stroke.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local center = model:GetBoundingBox().Position
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0.55, 0.5, -1).Unit * distance, center)
	camera.Parent = view
	view.CurrentCamera = camera
	model.Parent = view
	view.Parent = parent
	return view
end

-- A relic's real model in a rarity-coloured box.
function Ui.relicIcon(
	parent: Instance,
	relicKey: string,
	mutation: string?,
	position: UDim2,
	size: UDim2
): ViewportFrame
	local def = Relics.Defs[relicKey]
	local model = RelicArt.build(relicKey, mutation, 1, false)
	return viewport(parent, position, size, model, 2.9, Palette.Rarity[def.rarity])
end

function Ui.weaponIcon(parent: Instance, weaponId: string, color: Color3, position: UDim2, size: UDim2): ViewportFrame
	local model = WeaponArt.build(weaponId)
	model:PivotTo(CFrame.Angles(0, math.rad(60), math.rad(-38)))
	local extent = model:GetExtentsSize().Magnitude
	return viewport(parent, position, size, model, extent * 1.9, color)
end

function Ui.rgb(color: { number }): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

function Ui.relicName(relicKey: string, mutation: string?): string
	local name = Relics.Defs[relicKey].displayName
	return if mutation then `{mutation} {name}` else name
end

-- Groups --------------------------------------------------------------------------------------------

export type Group = {
	relicKey: string,
	mutation: string?,
	rarity: string,
	tier: number, -- 1 = Common
	value: number, -- each
	ids: { string },
}

-- Stacks identical relics, rarest and most valuable first.
function Ui.groupRelics(items: { any }): { Group }
	local byKey: { [string]: Group } = {}
	local groups: { Group } = {}
	for _, item in items do
		local key = `{item.relicKey}#{item.mutation or ""}`
		local group = byKey[key]
		if not group then
			local rarity = Relics.Defs[item.relicKey].rarity
			local created: Group = {
				relicKey = item.relicKey,
				mutation = item.mutation,
				rarity = rarity,
				tier = table.find(Relics.RarityOrder, rarity) :: number,
				value = item.value,
				ids = {},
			}
			byKey[key] = created
			table.insert(groups, created)
			group = created
		end
		table.insert(group.ids, item.id)
	end
	table.sort(groups, function(a, b)
		if a.tier ~= b.tier then
			return a.tier > b.tier
		elseif a.value ~= b.value then
			return a.value > b.value
		end
		return `{a.relicKey}{a.mutation or ""}` < `{b.relicKey}{b.mutation or ""}`
	end)
	return groups
end

return Ui
