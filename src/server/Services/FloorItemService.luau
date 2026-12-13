--!strict
-- Everything lying or growing on a room's floor can be taken: shells and stones worth a few
-- Coins up to golden urns and treasure chests. RoomDressing builds the things; this gives each
-- one a prompt, puts a relic in the diver's bag when it's taken, and grows it back later.
--
-- Server-authoritative like every pickup: one item is taken once, by a diver in reach with
-- room in their bag.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Relics = require(Shared.Config.Relics)
local ZoneConfig = require(Shared.Config.Zone)
local Remotes = require(Shared.Net.Remotes)

local PROMPT_RANGE = 8
local PICKUP_RANGE = 13 -- the extra covers latency
local CHECK_SECONDS = 5

type Item = {
	key: string,
	model: Model,
	home: Instance,
	position: Vector3,
	takenAt: number?, -- os.clock(); nil while it's there to take
}

local FloorItemService = {}

local services: any
local items: { Item } = {}
local notifyRemote = Remotes.get("Notify")

local function take(player: Player, item: Item)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if item.takenAt or not root or not services.DiveService.getSession(player) then
		return
	end
	if (root.Position - item.position).Magnitude > PICKUP_RANGE then
		return
	end
	if not services.DiveService.addCarried(player, services.RelicService.create(item.key)) then
		notifyRemote:FireClient(player, "Bag full! Drop your heaviest find to make room")
		return
	end
	item.takenAt = os.clock()
	item.model.Parent = nil
	services.CreatureService.emitNoise(item.position, Relics.Defs[item.key].noise)
end

local function addPrompt(item: Item)
	local def = Relics.Defs[item.key]
	local anchor = Instance.new("Part")
	anchor.Name = "ItemAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = item.position
	anchor.Parent = item.model

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take"
	prompt.ObjectText = def.displayName
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	prompt.Triggered:Connect(function(player)
		take(player, item)
	end)
end

-- Grows taken things back once their time is up and no diver is close enough to see it.
local function regrow()
	local now = os.clock()
	for _, item in items do
		local takenAt = item.takenAt
		if not takenAt or now - takenAt < ZoneConfig.FloorRefillSeconds[Relics.Defs[item.key].rarity] then
			continue
		end
		local watched = false
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local diving = services.DiveService.getSession(player) ~= nil
			if root and diving and (root.Position - item.position).Magnitude < ZoneConfig.FloorRefillClearStuds then
				watched = true
				break
			end
		end
		if not watched then
			item.takenAt = nil
			item.model.Parent = item.home
		end
	end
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
		local item: Item = { key = source.key, model = source.model, home = source.home, position = source.position }
		addPrompt(item)
		table.insert(items, item)
	end
	while true do
		task.wait(CHECK_SECONDS)
		regrow()
	end
end

return FloorItemService
