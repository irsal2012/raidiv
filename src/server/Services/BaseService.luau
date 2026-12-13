--!strict
-- Personal bases: each player gets a surface plot with display pedestals. Owners move unsold
-- relics from their inventory onto pedestals and back; anyone can walk over and look.
-- Displayed relics live in profile.base.displays and are not in the inventory, so selling
-- never touches them. Pedestal prompts carry an OwnerUserId attribute; BaseController hides
-- other players' prompts on each client.
--
-- Security: the prompts being hidden is only a courtesy. Every move of a relic goes through
-- Logic/BaseVault (unit-tested), which refuses anyone but the plot's owner, and only ever
-- touches the owner's own profile. Nothing in a base is a world relic, so it can't be picked up.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Palette = require(Shared.Config.Palette)
local Types = require(Shared.Types)
local BaseConfig = require(Shared.Config.Base)
local Monetization = require(Shared.Config.Monetization)
local Relics = require(Shared.Config.Relics)
local RelicArt = require(Shared.Art.RelicArt)
local Remotes = require(Shared.Net.Remotes)
local BaseVault = require(Shared.Logic.BaseVault)
local PlotLayout = require(Shared.Logic.PlotLayout)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Sign = require(script.Parent.Parent.Util.Sign)

local RARITY_COLORS = Palette.Rarity

type Plot = {
	index: number,
	center: Vector3,
	frame: CFrame, -- at the center, looking toward the plaza (the sign's side)
	owner: Player?,
	model: Model?,
	vacantSign: Model?,
	slots: number,
	pedestals: { [string]: BasePart },
}

local BaseService = {}

local services: any
local plots: { Plot } = {}
local plotOf: { [Player]: Plot } = {}
local waiting: { Player } = {} -- players with no plot yet, in order of arrival
local folder: Folder
local notifyRemote = Remotes.get("Notify")

local function relicLabel(relic: Types.RelicInstance): string
	local name = Relics.Defs[relic.relicKey].displayName
	return if relic.mutation then `{relic.mutation} {name}` else name
end

local function pedestalOffset(slot: number, slots: number): Vector3
	-- Rows of five, centred on the plot and nudged away from the sign at the front edge.
	local column = (slot - 1) % 5
	local row = math.floor((slot - 1) / 5)
	local rows = math.ceil(slots / 5)
	return Vector3.new(-10 + column * 5, 0, 1.5 + (row - (rows - 1) / 2) * 6)
end

local function slotCount(player: Player): number
	local extra = if services.MonetizationService.owns(player, "DeluxeBase")
		then Monetization.DeluxeBaseExtraSlots
		else 0
	return BaseConfig.Slots + extra
end

-- Shows (or clears) the relic on one pedestal.
local function renderSlot(plot: Plot, slot: string, relic: Types.RelicInstance?)
	local pedestal = plot.pedestals[slot]
	local old = pedestal:FindFirstChild("Display")
	if old then
		old:Destroy()
	end
	local prompt = pedestal:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	if not relic then
		prompt.ActionText = "Display a relic"
		return
	end
	prompt.ActionText = "Take back"

	local def = Relics.Defs[relic.relicKey]
	local display = Instance.new("Part")
	display.Name = "Display"
	display.Anchored = true
	display.CanCollide = false
	display.Size = Vector3.one * (1 + def.weight * 0.3)
	display.Shape = (Enum.PartType :: any)[def.shape or "Block"]
	display.CFrame = CFrame.new(pedestal.Position + Vector3.new(0, pedestal.Size.Y / 2 + display.Size.Y / 2 + 0.2, 0))
	display.Color = RARITY_COLORS[def.rarity]
	display.Material = if relic.mutation then Enum.Material.Neon else Enum.Material.SmoothPlastic
	display.Transparency = 1 -- anchors the label; the model is the look
	local art = RelicArt.build(relic.relicKey, relic.mutation, display.Size.X, false)
	art:PivotTo(display.CFrame)
	art.Parent = display

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(140, 30)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)
	billboard.MaxDistance = 40
	billboard.Parent = display
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextStrokeTransparency = 0.3
	text.TextColor3 = RARITY_COLORS[def.rarity]
	text.Text = relicLabel(relic)
	text.Parent = billboard

	display.Parent = pedestal
end

local function isNear(player: Player, part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - part.Position).Magnitude <= BaseConfig.PedestalRange
end

-- Someone who isn't the owner got a request through anyway: refuse, and keep a record.
local function refuseStranger(player: Player)
	services.AntiCheatService.report(player, "base", "tried to use another player's base")
	notifyRemote:FireClient(player, "That base belongs to someone else")
end

local function onPedestal(player: Player, plot: Plot, slot: string)
	local pedestal = plot.pedestals[slot]
	if not pedestal or not isNear(player, pedestal) then
		return
	end
	local owner = plot.owner
	if not owner or owner ~= player then
		refuseStranger(player)
		return
	end
	local profile = services.PlayerDataService.get(player)
	if not profile then
		return
	end

	local result, displayed = BaseVault.take(profile, owner.UserId, player.UserId, slot, plot.slots)
	if result == "ok" and displayed then
		renderSlot(plot, slot, nil)
		notifyRemote:FireClient(player, `{relicLabel(displayed)} is back in your bag of unsold relics`)
		services.EconomyService.sendInventory(player)
		return
	elseif result ~= "empty" then
		return
	end

	if #profile.inventory == 0 then
		notifyRemote:FireClient(player, "No unsold relics to display. Keep some instead of selling them!")
		return
	end
	local items: { Types.DisplayItem } = {}
	for _, relic in profile.inventory do
		table.insert(
			items,
			{ id = relic.id, name = relicLabel(relic), rarity = Relics.Defs[relic.relicKey].rarity :: string }
		)
	end
	Remotes.get("OpenDisplayPicker"):FireClient(player, slot, items)
end

-- An "open plot" notice on plots nobody owns, so empty ones look intentional.
local function showVacant(plot: Plot)
	if plot.vacantSign then
		return
	end
	local model = Instance.new("Model")
	model.Name = "OpenPlot"
	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Anchored = true
	sign.Size = Vector3.new(9, 2.4, 0.4)
	sign.CFrame = plot.frame * CFrame.new(0, 3.2, -BaseConfig.PlotSize / 2 + 1)
	sign.Material = Enum.Material.WoodPlanks
	sign.Color = Color3.fromRGB(96, 72, 50)
	sign.Parent = model
	for _, side in { -1, 1 } do
		local post = Instance.new("Part")
		post.Anchored = true
		post.Size = Vector3.new(0.5, 4, 0.5)
		post.CFrame = sign.CFrame * CFrame.new(side * 3.8, -1.1, 0.5)
		post.Material = Enum.Material.WoodPlanks
		post.Color = Color3.fromRGB(80, 58, 40)
		post.Parent = model
	end
	Sign.line(
		Sign.surface(sign, 40),
		"Open plot",
		UDim2.fromScale(0.08, 0.15),
		UDim2.fromScale(0.84, 0.7),
		52,
		Color3.fromRGB(235, 225, 205)
	)
	model.Parent = folder
	plot.vacantSign = model
end

local function clearPlot(plot: Plot)
	if plot.model then
		plot.model:Destroy()
		plot.model = nil
	end
	plot.pedestals = {}
end

-- Builds the owner's base on a plot already reserved for them (plot.owner is set).
local function buildPlot(plot: Plot, owner: Player, profile: Types.Profile)
	local slots = slotCount(owner) -- may yield once per session (game pass check)
	if plot.owner ~= owner then
		return -- left while we waited
	end
	clearPlot(plot)
	plot.slots = slots
	if plot.vacantSign then
		plot.vacantSign:Destroy()
		plot.vacantSign = nil
	end
	local model = Instance.new("Model")
	model.Name = `Base_{owner.Name}`

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(BaseConfig.PlotSize, 1, BaseConfig.PlotSize)
	floor.CFrame = plot.frame * CFrame.new(0, 0.5, 0)
	floor.Material = Enum.Material.WoodPlanks
	floor.Color = Color3.fromRGB(150, 120, 85)
	floor.Parent = model
	model.PrimaryPart = floor

	-- High enough to walk under, with the name on one line and BASE below it.
	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Anchored = true
	sign.Size = Vector3.new(16, 4, 0.5)
	sign.CFrame = plot.frame * CFrame.new(0, 9, -BaseConfig.PlotSize / 2 + 1)
	sign.Color = Color3.fromRGB(28, 42, 54)
	sign.Parent = model
	local trim = Instance.new("Part")
	trim.Name = "SignTrim"
	trim.Anchored = true
	trim.CanCollide = false
	trim.Size = Vector3.new(16.6, 4.6, 0.3)
	trim.CFrame = sign.CFrame * CFrame.new(0, 0, 0.25)
	trim.Material = Enum.Material.WoodPlanks
	trim.Color = Color3.fromRGB(95, 75, 55)
	trim.Parent = model
	-- Two posts from the floor up to the sign.
	for _, side in { -1, 1 } do
		local post = Instance.new("Part")
		post.Name = "SignPost"
		post.Anchored = true
		post.Size = Vector3.new(0.6, 10, 0.6)
		post.CFrame = sign.CFrame * CFrame.new(side * 7, -3.2, 0.75)
		post.Material = Enum.Material.WoodPlanks
		post.Color = Color3.fromRGB(95, 75, 55)
		post.Parent = model
	end
	local signGui = Sign.surface(sign, 40)
	Sign.line(
		signGui,
		`{owner.DisplayName}'s`,
		UDim2.fromScale(0.06, 0.1),
		UDim2.fromScale(0.88, 0.5),
		76,
		Color3.new(1, 1, 1)
	)
	Sign.line(
		signGui,
		"BASE",
		UDim2.fromScale(0.06, 0.63),
		UDim2.fromScale(0.88, 0.26),
		38,
		Color3.fromRGB(80, 220, 200)
	)

	for i = 1, slots do
		local slot = tostring(i)
		local pedestal = Instance.new("Part")
		pedestal.Name = `Pedestal{slot}`
		pedestal.Anchored = true
		pedestal.Shape = Enum.PartType.Cylinder
		pedestal.Size = Vector3.new(3, 3, 3)
		-- Cylinders run along X; stand it up.
		pedestal.CFrame = CFrame.new(
			(plot.frame * CFrame.new(pedestalOffset(i, slots))).Position + Vector3.new(0, 2.5, 0)
		) * CFrame.Angles(0, 0, math.rad(90))
		pedestal.Color = Color3.fromRGB(200, 200, 205)
		pedestal.Material = Enum.Material.Marble
		pedestal.Parent = model

		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = `Pedestal {slot}`
		prompt.HoldDuration = 0.3
		prompt.MaxActivationDistance = 8
		prompt:SetAttribute("OwnerUserId", owner.UserId)
		prompt.Parent = pedestal
		prompt.Triggered:Connect(function(player)
			onPedestal(player, plot, slot)
		end)

		plot.pedestals[slot] = pedestal
	end

	model.Parent = folder
	plot.model = model

	for slot, relic in profile.base.displays do
		if plot.pedestals[slot] then
			renderSlot(plot, slot, relic)
		end
	end
	for slot in plot.pedestals do
		if not profile.base.displays[slot] then
			renderSlot(plot, slot, nil)
		end
	end
end

-- Center of the player's plot, or nil if they don't have one.
function BaseService.plotCenter(player: Player): Vector3?
	local plot = plotOf[player]
	return plot and plot.center
end

-- True if every plot is taken and the player is in line for the next free one.
function BaseService.isWaitingForPlot(player: Player): boolean
	return table.find(waiting, player) ~= nil
end

-- Rebuilds the player's plot in place, e.g. after buying Deluxe Base.
function BaseService.rebuild(player: Player)
	local plot = plotOf[player]
	local profile = services.PlayerDataService.get(player)
	if not plot or not profile then
		return
	end
	buildPlot(plot, player, profile)
end

-- Reserves the first free plot before building anything. Building can yield, and two players
-- joining together must never be given the same plot.
local function assignPlot(player: Player, profile: Types.Profile): boolean
	if plotOf[player] then
		return true
	end
	for _, plot in plots do
		if not plot.owner then
			plot.owner = player
			plotOf[player] = plot
			buildPlot(plot, player, profile)
			return true
		end
	end
	return false
end

local function onProfileLoaded(player: Player, profile: Types.Profile)
	if not assignPlot(player, profile) then
		table.insert(waiting, player)
		notifyRemote:FireClient(player, "All 5 bases are taken. You'll get the next one that opens up.")
	end
end

local function releasePlot(player: Player)
	local position = table.find(waiting, player)
	if position then
		table.remove(waiting, position)
	end
	local plot = plotOf[player]
	if not plot then
		return
	end
	plotOf[player] = nil
	plot.owner = nil
	clearPlot(plot)
	showVacant(plot)

	-- Hand it to whoever has waited longest.
	while #waiting > 0 do
		local nextPlayer = table.remove(waiting, 1) :: Player
		local profile = services.PlayerDataService.get(nextPlayer)
		if profile and nextPlayer.Parent == Players then
			notifyRemote:FireClient(nextPlayer, "A base opened up. It's yours!")
			assignPlot(nextPlayer, profile)
			break
		end
	end
end

function BaseService.init(allServices: any)
	services = allServices
	for index, spot in PlotLayout.spots(BaseConfig) do
		local center = Vector3.new(spot.x, services.GreyboxService.SurfaceY, spot.z)
		table.insert(plots, {
			index = index,
			center = center,
			frame = CFrame.lookAt(center, Vector3.new(0, center.Y, 0)),
			slots = 0,
			pedestals = {},
		})
	end
	-- Created here, not in start(): a profile may finish loading before this service starts.
	folder = Instance.new("Folder")
	folder.Name = "Bases"
	folder.Parent = Workspace
	for _, plot in plots do
		showVacant(plot)
	end
	services.PlayerDataService.onProfileLoaded(onProfileLoaded)
end

function BaseService.start()
	local allowChoose = RateLimiter.new(3, 3)
	Remotes.get("ChooseDisplay").OnServerEvent:Connect(function(player, slot, relicId)
		if not allowChoose(player) or typeof(slot) ~= "string" or typeof(relicId) ~= "string" then
			return
		end
		local plot = plotOf[player]
		local profile = services.PlayerDataService.get(player)
		local pedestal = plot and plot.pedestals[slot]
		if not plot or not plot.owner or not profile or not pedestal or not isNear(player, pedestal) then
			return
		end
		local result, relic = BaseVault.place(profile, plot.owner.UserId, player.UserId, slot, plot.slots, relicId)
		if result == "ok" and relic then
			renderSlot(plot, slot, relic)
			services.EconomyService.sendInventory(player)
		end
	end)

	Players.PlayerRemoving:Connect(releasePlot)
end

return BaseService
