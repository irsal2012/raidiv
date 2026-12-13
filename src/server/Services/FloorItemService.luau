--!strict
-- Everything lying or growing on a room's floor can be taken: shells and stones worth a few
-- Coins, golden urns and treasure chests, and now and then a surprise worth far more.
-- RoomDressing builds the things; this gives each one a prompt, puts a relic in the diver's
-- backpack when it's taken, and fills the spot again RespawnSeconds later (Logic/FloorLoot decides
-- with what).
--
-- Server-authoritative like every pickup: one item is taken once, by a diver in reach with room in
-- their backpack. Each spot holds one thing at most, so nothing can ever appear twice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local RelicArt = require(Shared.Art.RelicArt)
local Relics = require(Shared.Config.Relics)
local ZoneConfig = require(Shared.Config.Zone)
local FloorLoot = require(Shared.Logic.FloorLoot)
local Remotes = require(Shared.Net.Remotes)

local PROMPT_RANGE = 8
local PICKUP_RANGE = 13 -- the extra covers latency
local CHECK_SECONDS = 1
-- Width in studs of the items drawn here (surprises and stand-ins), by rarity tier.
local DRAWN_SIZE = { 1.5, 1.7, 1.9, 2.1, 2.4, 2.6 }

type Item = {
	native: string, -- what the room was dressed with
	nativeModel: Model,
	key: string, -- what's there now, or was taken last
	model: Model,
	home: Instance,
	position: Vector3,
	takenAt: number?, -- os.clock(); nil while it's there to take
}

local FloorItemService = {}

local services: any
local items: { Item } = {}
local random = Random.new()
local notifyRemote = Remotes.get("Notify")

local function rng(): number
	return random:NextNumber()
end

local function take(player: Player, item: Item)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if item.takenAt or not root or not services.DiveService.getSession(player) then
		return
	end
	if (root.Position - item.position).Magnitude > PICKUP_RANGE then
		return
	end
	local relic = services.RelicService.create(item.key)
	if not services.DiveService.addCarried(player, relic) then
		notifyRemote:FireClient(player, services.DiveService.FULL_MESSAGE)
		return
	end
	item.takenAt = os.clock()
	if item.model == item.nativeModel then
		item.model.Parent = nil -- kept: it usually comes back
	else
		item.model:Destroy()
	end
	services.CreatureService.emitNoise(item.position, Relics.Defs[item.key].noise)
	services.RelicService.celebrate(player, relic)
end

-- The prompt, and for anything better than Common the same rarity cues the relics have: a ring in
-- the rarity's colour, then sparkles, then a light column.
local function finish(item: Item, model: Model, key: string)
	local def = Relics.Defs[key]
	local anchor = Instance.new("Part")
	anchor.Name = "ItemAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = item.position
	anchor.Parent = model
	if def.rarity ~= "Common" then
		RelicArt.halo(model, def.rarity, item.position - Vector3.yAxis * 0.9, 3.4)
		services.RelicService.addRareEffects(anchor, key)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take"
	prompt.ObjectText = def.displayName
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	prompt.Triggered:Connect(function(player)
		if item.model == model then
			take(player, item)
		end
	end)
end

local function fill(item: Item, first: boolean)
	local key = FloorLoot.roll(ZoneConfig.FloorLoot, item.native, Relics.Defs[item.native].rarity, first, rng)
	item.key = key
	if key == item.native then
		item.model = item.nativeModel
	else
		item.nativeModel.Parent = nil
		local size = DRAWN_SIZE[table.find(Relics.RarityOrder, Relics.Defs[key].rarity) :: number]
		local model = RelicArt.build(key, nil, size, false)
		model.Name = key
		model:PivotTo(CFrame.new(item.position + Vector3.yAxis * (size / 2 - 1)))
		finish(item, model, key)
		item.model = model
	end
	item.takenAt = nil
	item.model.Parent = item.home
end

-- All floor items (read-only, for tests).
function FloorItemService.all(): { Item }
	return items
end

function FloorItemService.init(allServices: any)
	services = allServices
end

function FloorItemService.start()
	for _, source in services.GreyboxService.floorItems() do
		local item: Item = {
			native = source.key,
			nativeModel = source.model,
			key = source.key,
			model = source.model,
			home = source.home,
			position = source.position,
		}
		finish(item, source.model, source.key)
		fill(item, true)
		table.insert(items, item)
	end
	while true do
		task.wait(CHECK_SECONDS)
		local now = os.clock()
		for _, item in items do
			if
				item.takenAt
				and now - item.takenAt >= ZoneConfig.RespawnSeconds
				and services.RelicService.isClear(item.position)
			then
				fill(item, false)
			end
		end
	end
end

return FloorItemService
