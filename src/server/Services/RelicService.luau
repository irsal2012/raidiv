--!strict
-- Relic spawning, server-validated pickup, and death drops.
-- A relic exists in exactly one place at a time: in the world (tracked here), in a dive
-- session's bag, or in a profile's inventory. Its id never changes, which keeps dupes traceable.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Palette = require(Shared.Config.Palette)
local Types = require(Shared.Types)
local Relics = require(Shared.Config.Relics)
local ZoneConfig = require(Shared.Config.Zone)
local Loot = require(Shared.Logic.Loot)
local Remotes = require(Shared.Net.Remotes)
local RelicArt = require(Shared.Art.RelicArt)

-- Prompt range is 10; the extra covers latency.
local PICKUP_RANGE = 14
local REFILL_CHECK_SECONDS = 1
-- Loot nobody came back for disappears after this long, so a busy server doesn't fill up.
local DROPPED_SECONDS = 600
-- Dropped loot: studs between pieces, and how many places to try for each.
local DROP_SPACING = 2.2
local DROP_TRIES = 60
-- Finds this good get a banner; the best are announced to the whole server.
local CELEBRATE = { Epic = true, Legendary = true, Mythic = true }
local ANNOUNCE = { Legendary = true, Mythic = true }

local RARITY_COLORS = Palette.Rarity

type WorldRelic = {
	relic: Types.RelicInstance,
	part: BasePart,
	slot: number?,
	owner: number?, -- UserId; only they can take it (tutorial relics, fresh trophies)
	tutorial: boolean,
	expiresAt: number?, -- os.clock() time it disappears
}

local RelicService = {}

local services: any
local worldRelics: { [string]: WorldRelic } = {}
local slotOccupant: { [number]: string } = {}
local slotEmptiedAt: { [number]: number } = {}
local celebrated: { [string]: boolean } = {} -- relic ids already announced (dropped loot can be re-taken)
local folder: Folder
local random = Random.new()
local notifyRemote = Remotes.get("Notify")

local function rng(): number
	return random:NextNumber()
end

local function labelOf(relic: Types.RelicInstance): string
	local name = Relics.Defs[relic.relicKey].displayName
	return if relic.mutation then `{relic.mutation} {name}` else name
end

-- A rare relic just went into `player`'s bag: banner for them, news for everyone if it's big.
function RelicService.celebrate(player: Player, relic: Types.RelicInstance)
	local rarity = Relics.Defs[relic.relicKey].rarity
	if celebrated[relic.id] or not CELEBRATE[rarity] then
		return
	end
	celebrated[relic.id] = true
	for _, other in Players:GetPlayers() do
		if other == player or ANNOUNCE[rarity] then
			Remotes.get("RareFind")
				:FireClient(other, player.DisplayName, relic.relicKey, relic.mutation, other == player)
		end
	end
end

-- A brand-new relic with its own id. The only place relics are ever created.
local function newRelic(relicKey: string, mutation: string?): Types.RelicInstance
	return {
		id = HttpService:GenerateGUID(false),
		relicKey = relicKey,
		mutation = mutation,
		obtainedAt = 0,
	}
end

function RelicService.create(relicKey: string): Types.RelicInstance
	return newRelic(relicKey, nil)
end

local function tryPickup(player: Player, id: string)
	local entry = worldRelics[id]
	if not entry or not services.DiveService.getSession(player) then
		return
	end
	if entry.owner and entry.owner ~= player.UserId then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Position - entry.part.Position).Magnitude > PICKUP_RANGE then
		return
	end
	if not services.DiveService.addCarried(player, entry.relic) then
		notifyRemote:FireClient(player, services.DiveService.FULL_MESSAGE)
		return
	end

	worldRelics[id] = nil
	if entry.slot then
		slotOccupant[entry.slot] = nil
		slotEmptiedAt[entry.slot] = os.clock()
	end
	local position = entry.part.Position
	entry.part:Destroy()
	services.CreatureService.emitNoise(position, Relics.Defs[entry.relic.relicKey].noise)
	RelicService.celebrate(player, entry.relic)
	if entry.tutorial then
		services.TutorialService.onTutorialRelicTaken(player)
	end
end

-- Effects for the better finds, here and on the floor (FloorItemService).
-- Sparkles and a soft light column over the better relics, so spotting one from a doorway is a
-- small thrill of its own. Particle counts stay low: a room never holds more than a few.
function RelicService.addRareEffects(part: BasePart, relicKey: string)
	local def = Relics.Defs[relicKey]
	local tier = table.find(Relics.RarityOrder, def.rarity) :: number
	if tier < 3 then
		return
	end
	local color = RARITY_COLORS[def.rarity]
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "Sparkles"
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	sparkles.LightEmission = 1
	sparkles.Rate = ({ [3] = 3, [4] = 6, [5] = 10, [6] = 16 } :: { [number]: number })[tier] or 3
	sparkles.Lifetime = NumberRange.new(1, 2)
	sparkles.Speed = NumberRange.new(0.5, 1.6)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.2 + tier * 0.05),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Parent = part
	if tier < 4 then
		return
	end
	local height = 6 + (tier - 4) * 4
	local beam = Instance.new("Part")
	beam.Name = "Beacon"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Shape = Enum.PartType.Cylinder
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Transparency = 0.8
	beam.Size = Vector3.new(height, part.Size.X * 0.7, part.Size.X * 0.7)
	beam.CFrame = CFrame.new(part.Position + Vector3.yAxis * height / 2) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Parent = part
end

type SpawnOptions = { slot: number?, owner: number?, tutorial: boolean?, lifetime: number? }

local function spawnWorldRelic(relic: Types.RelicInstance, position: Vector3, options: SpawnOptions)
	local slot, owner = options.slot, options.owner
	local def = Relics.Defs[relic.relicKey]

	local part = Instance.new("Part")
	part.Name = relic.relicKey
	part.Size = Vector3.one * (1 + def.weight * 0.35)
	part.Shape = (Enum.PartType :: any)[def.shape or "Block"]
	part.Anchored = true
	part.CanCollide = false
	part.Color = RARITY_COLORS[def.rarity]
	part.Material = if relic.mutation then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Position = position
	-- The part stays as the pickup's anchor (prompt, glow, sonar position); the model is the look.
	part.Transparency = 1
	local art = RelicArt.build(relic.relicKey, relic.mutation, part.Size.X, true)
	art:PivotTo(part.CFrame)
	art.Parent = part

	local glow = Instance.new("PointLight")
	glow.Color = part.Color
	glow.Range = Relics.GlowRange[def.rarity] + (if relic.mutation then Relics.MutationGlowBonus else 0)
	glow.Brightness = Relics.GlowBrightness * (if relic.mutation then 2 else 1)
	glow.Shadows = false
	glow.Parent = part

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take"
	prompt.ObjectText = labelOf(relic)
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		tryPickup(player, relic.id)
	end)

	RelicService.addRareEffects(part, relic.relicKey)
	part:SetAttribute("Rarity", def.rarity) -- RelicFxController turns and bobs the better ones

	if owner then
		prompt:SetAttribute("OwnerUserId", owner)
		if options.tutorial then
			part:SetAttribute("TutorialFor", owner) -- the client highlights its own
		end
	end

	part.Parent = folder
	worldRelics[relic.id] = {
		relic = relic,
		part = part,
		slot = slot,
		owner = owner,
		tutorial = options.tutorial == true,
		expiresAt = if options.lifetime then os.clock() + options.lifetime else nil,
	}
	if slot then
		slotOccupant[slot] = relic.id
	end
end

-- Whether nothing is lying at `position`, so something new can appear there without overlapping.
function RelicService.isClear(position: Vector3): boolean
	for _, entry in worldRelics do
		if (entry.part.Position - position).Magnitude < ZoneConfig.RespawnClearStuds then
			return false
		end
	end
	return true
end

-- Puts a new relic on each spot whose last one was taken RespawnSeconds ago. The roll is the same
-- as at the start, so rare relics stay as rare as they were.
local function fillEmptySlots()
	for slot, position in services.GreyboxService.relicSpawns() do
		if slotOccupant[slot] or os.clock() - (slotEmptiedAt[slot] or -math.huge) < ZoneConfig.RespawnSeconds then
			continue
		end
		if not RelicService.isClear(position) then
			continue
		end
		local relicKey, mutation = Loot.rollRelic(services.CurrentsService.relics(), rng)
		if relicKey then
			spawnWorldRelic(newRelic(relicKey, mutation), position, { slot = slot })
		end
	end
end

local function removeExpired()
	local now = os.clock()
	for id, entry in worldRelics do
		if entry.expiresAt and now >= entry.expiresAt then
			entry.part:Destroy()
			worldRelics[id] = nil
		end
	end
end

-- Spawns a relic only `ownerUserId` can take (tutorial relics).
function RelicService.spawnOwned(relicKey: string, mutation: string?, position: Vector3, ownerUserId: number)
	spawnWorldRelic(newRelic(relicKey, mutation), position, { owner = ownerUserId, tutorial = true })
end

-- A monster's trophy. `ownerUserId` (who earned it) has `reservedSeconds` to pick it up before
-- anyone can.
function RelicService.spawnTrophy(relicKey: string, position: Vector3, ownerUserId: number, reservedSeconds: number)
	local relic = newRelic(relicKey, nil)
	spawnWorldRelic(relic, position, { owner = ownerUserId, lifetime = DROPPED_SECONDS })
	task.delay(reservedSeconds, function()
		local entry = worldRelics[relic.id]
		if entry and entry.owner == ownerUserId then
			entry.owner = nil
			local prompt = entry.part:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt:SetAttribute("OwnerUserId", nil)
			end
		end
	end)
end

-- Removes every tutorial relic belonging to `ownerUserId`.
function RelicService.removeOwnedBy(ownerUserId: number)
	for id, entry in worldRelics do
		if entry.tutorial and entry.owner == ownerUserId then
			entry.part:Destroy()
			worldRelics[id] = nil
		end
	end
end

-- World relics within `radius` of `position` that `userId` could take, for sonar.
function RelicService.near(position: Vector3, radius: number, userId: number): { Types.SonarHit }
	local hits: { Types.SonarHit } = {}
	for _, entry in worldRelics do
		local owned = entry.owner == nil or entry.owner == userId
		if owned and (entry.part.Position - position).Magnitude <= radius then
			table.insert(
				hits,
				{ position = entry.part.Position, rarity = Relics.Defs[entry.relic.relicKey].rarity :: string }
			)
		end
	end
	return hits
end

-- Display name of a world relic within `radius` of `position`, for pings.
function RelicService.nameNear(position: Vector3, radius: number): string?
	for _, entry in worldRelics do
		if (entry.part.Position - position).Magnitude <= radius then
			return labelOf(entry.relic)
		end
	end
	return nil
end

-- Puts relics back into the world around `position` (death or disconnect mid-dive), spread out in
-- a spiral so a big haul doesn't land in one pile.
function RelicService.dropAt(position: Vector3, relics: { Types.RelicInstance })
	local step = 0
	for _, relic in relics do
		local spot = position
		for _ = 1, DROP_TRIES do
			local distance, angle = DROP_SPACING * math.sqrt(step), step * 2.4
			step += 1
			local candidate = position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
			if services.GreyboxService.isInside(candidate) and RelicService.isClear(candidate) then
				spot = candidate
				break
			end
		end
		spawnWorldRelic(relic, spot, { lifetime = DROPPED_SECONDS })
	end
end

function RelicService.init(allServices: any)
	services = allServices
	-- Created here, not in start(): tutorial relics may be asked for before this service starts.
	folder = Instance.new("Folder")
	folder.Name = "Relics"
	folder.Parent = Workspace
end

function RelicService.start()
	fillEmptySlots()
	while true do
		task.wait(REFILL_CHECK_SECONDS)
		removeExpired()
		fillEmptySlots()
	end
end

return RelicService
