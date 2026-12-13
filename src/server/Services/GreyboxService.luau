--!strict
-- Zone builder. The layout comes from Logic/ZoneLayout (seeded, unit-tested); this
-- service turns it into flooded rooms with doors, plus the surface: shaft, ladder, boat and the
-- four stations (sell counter, shop, weapon stand, power-up bench).
--
-- Every room builds its own walls inside its own 50-stud cell, so neighbours stand back to back
-- and no two wall faces ever share a plane (shared walls built twice used to flicker).
--
-- Seed: the day number by default, so everyone gets the same layout each day ("seed of the
-- day"). To reproduce a layout, set a number attribute ZoneSeed on Workspace in Studio.
-- The seed in use is written to Workspace's ActiveZoneSeed attribute and printed.
--
-- Doorways sit at the center of shared walls, so a straight line between adjacent room
-- centers always passes through the door. CreatureService relies on this.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local ZoneConfig = require(Shared.Config.Zone)
local Loot = require(Shared.Logic.Loot)
local PlotLayout = require(Shared.Logic.PlotLayout)
local ZoneLayout = require(Shared.Logic.ZoneLayout)
local BaseConfig = require(Shared.Config.Base)
local ClamConfig = require(Shared.Config.Clams)
local Geometry = require(script.Parent.Parent.Util.Geometry)
local RoomDressing = require(script.Parent.Parent.Util.RoomDressing)
local SurfaceDressing = require(script.Parent.Parent.Util.SurfaceDressing)

local ROOM_SPACING = 50 -- 48 interior + a 1-stud wall on each side
local ROOM_WALL = 1
local ROOM_HALF = 24 -- interior half-width
local ROOM_HEIGHT = 24
local ROOM_Y = -30
local WALL = Geometry.WALL
local DOOR = 12
local SHAFT = 22

-- Floor-level offsets from a room center. Each room uses the first N. All sit well off the
-- center lines so they never block the doorway-to-doorway paths.
local SPAWN_OFFSETS = {
	Vector3.new(-14, -10, -14),
	Vector3.new(14, -10, 10),
	Vector3.new(-16, -10, 14),
	Vector3.new(16, -10, -16),
	Vector3.new(4, -10, 18),
}

-- Where a room's clam may sit: against a wall, under the door line, clear of every relic spot.
local CLAM_OFFSETS = { Vector3.new(-18, 0, 0), Vector3.new(18, 0, 0), Vector3.new(0, 0, -18) }

local FLAT = Geometry.FLAT

local GreyboxService = {
	SurfaceY = 0,
	-- A player below this height counts as diving.
	DiveStartY = -4,
	-- A diving player above this height has climbed out: extraction.
	ExtractAboveY = 2,
	-- Deep in the shaft, so a diver starts well underwater instead of bobbing at the top.
	DiveEntry = Vector3.new(0, -9, 0),
	-- Divers above this are in the shaft, which is safe: creatures can't enter or target it.
	RoomTopY = ROOM_Y + ROOM_HEIGHT / 2,
	RoomBottomY = ROOM_Y - ROOM_HEIGHT / 2,
	-- Where each new player's three tutorial relics lie, in the room under the shaft.
	TutorialSpots = {
		Vector3.new(12, ROOM_Y - 10, 12),
		Vector3.new(-12, ROOM_Y - 10, 12),
		Vector3.new(12, ROOM_Y - 10, -12),
	},
	Seed = 0,
	CreatureSpawnRoom = "",
	ZoneFolder = nil :: Folder?,
	SellPrompt = nil :: ProximityPrompt?,
	ShopPrompt = nil :: ProximityPrompt?,
	WeaponPrompt = nil :: ProximityPrompt?,
	PowerUpPrompt = nil :: ProximityPrompt?,
	-- Plaza boards (SurfaceDressing); LeaderboardService and CurrentsService write on them.
	LeaderboardBoard = nil :: BasePart?,
	CurrentBoard = nil :: BasePart?,
}

local layout: ZoneLayout.Layout
local roomKinds: { [string]: string } = {}
local roomThemes: { [string]: string } = {}
local relicSpawns: { Vector3 } = {}
local floorItems: { RoomDressing.FloorItem } = {}

export type LurkerSpot = { room: string, position: Vector3, facing: Vector3 }
local lurkerSpots: { LurkerSpot } = {}

export type ClamSpot = { room: string, position: Vector3, facing: Vector3 } -- on the floor
local clamSpots: { ClamSpot } = {}

function GreyboxService.roomCenter(key: string): Vector3
	local room = layout.rooms[key]
	return Vector3.new(room.x * ROOM_SPACING, ROOM_Y, room.z * ROOM_SPACING)
end

-- Room containing `position` by grid cell, or nil outside the zone. The shaft counts as the
-- start room.
function GreyboxService.roomAt(position: Vector3): string?
	local key = ZoneLayout.key(math.round(position.X / ROOM_SPACING), math.round(position.Z / ROOM_SPACING))
	return if layout.rooms[key] then key else nil
end

function GreyboxService.neighbors(key: string): { string }
	return layout.neighbors[key]
end

-- Breadth-first route of room keys from `fromKey` to `toKey`, inclusive.
function GreyboxService.path(fromKey: string, toKey: string): { string }
	if fromKey == toKey then
		return { fromKey }
	end
	local previous: { [string]: string } = {}
	local visited = { [fromKey] = true }
	local queue = { fromKey }
	local head = 1
	while head <= #queue do
		local key = queue[head]
		head += 1
		for _, nextKey in layout.neighbors[key] do
			if visited[nextKey] then
				continue
			end
			visited[nextKey] = true
			previous[nextKey] = key
			if nextKey == toKey then
				local route = { toKey }
				local current = toKey
				while previous[current] do
					current = previous[current]
					table.insert(route, 1, current)
				end
				return route
			end
			table.insert(queue, nextKey)
		end
	end
	return { fromKey }
end

function GreyboxService.relicSpawns(): { Vector3 }
	return relicSpawns
end

-- Things on the rooms' floors that divers can take.
function GreyboxService.floorItems(): { RoomDressing.FloorItem }
	return floorItems
end

function GreyboxService.lurkerSpots(): { LurkerSpot }
	return lurkerSpots
end

function GreyboxService.clamSpots(): { ClamSpot }
	return clamSpots
end

-- Rooms a creature may patrol from, nearest first; never the start room or its neighbours.
function GreyboxService.roomsAwayFromStart(): { string }
	local keys = {}
	for _, key in layout.order do
		if layout.rooms[key].depth >= 2 then
			table.insert(keys, key)
		end
	end
	return keys
end

-- Whether something lying at `position` would be in open water, not in a wall.
function GreyboxService.isInside(position: Vector3): boolean
	local key = GreyboxService.roomAt(position)
	if not key then
		return false
	end
	local offset = position - GreyboxService.roomCenter(key)
	local reach = (if position.Y > GreyboxService.RoomTopY then SHAFT / 2 else ROOM_HALF) - 2
	return math.abs(offset.X) <= reach and math.abs(offset.Z) <= reach
end

-- Whether `position` is near the way out: the shaft.
function GreyboxService.nearExit(position: Vector3): boolean
	return Vector3.new(position.X, 0, position.Z).Magnitude <= SHAFT / 2 + 24
end

local block = Geometry.block
local panel = Geometry.panel

-- Grey-box "room modules": interior props that break line of sight so a diver can hide from
-- a lamp-hunting creature. Props sit on the diagonals, clear of the center lines and spawns.
local function decorate(parent: Instance, center: Vector3, kind: string)
	local floorY = center.Y - ROOM_HEIGHT / 2
	if kind == "pillars" then
		for _, corner in { Vector3.new(8, 0, 8), Vector3.new(-8, 0, 8), Vector3.new(8, 0, -8), Vector3.new(-8, 0, -8) } do
			local pillar = block(parent, CFrame.new(center + corner), Vector3.new(4, ROOM_HEIGHT, 4))
			pillar.Name = "Pillar"
		end
	elseif kind == "crates" then
		for _, spot in { Vector3.new(8, 0, -8), Vector3.new(-8, 0, 8), Vector3.new(9, 0, 9) } do
			local crate =
				block(parent, CFrame.new(center.X + spot.X, floorY + 3, center.Z + spot.Z), Vector3.new(6, 6, 6))
			crate.Name = "Crate"
			crate.Material = Enum.Material.WoodPlanks
			crate.Color = Color3.fromRGB(95, 75, 55)
		end
	end
end

local function buildRoom(parent: Instance, key: string)
	local room = layout.rooms[key]
	local center = GreyboxService.roomCenter(key)
	local model = Instance.new("Model")
	model.Name = `Room {key} ({roomThemes[key]}, {roomKinds[key]})`
	-- For the client's ambient life (AmbientLifeController).
	model:SetAttribute("RoomCenter", center)
	model:SetAttribute("Theme", roomThemes[key])
	model.Parent = parent

	local openDirections = {}
	for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local neighbor = ZoneLayout.key(room.x + math.round(dir.X), room.z + math.round(dir.Z))
		if table.find(layout.neighbors[key], neighbor) then
			table.insert(openDirections, dir)
		end
	end
	local shaftHole = if key == layout.start then SHAFT else 0
	Geometry.room(model, center, ROOM_SPACING, ROOM_HEIGHT, ROOM_WALL, function(dir)
		return if table.find(openDirections, dir) then DOOR else 0
	end, shaftHole)

	decorate(model, center, roomKinds[key])

	for _, spot in lurkerSpots do
		if spot.room == key then
			local vent = block(
				model,
				CFrame.lookAt(spot.position - spot.facing * 2.5, spot.position - spot.facing * 3),
				Vector3.new(8, 6, 0.5)
			)
			vent.Name = "Vent"
			vent.Material = Enum.Material.DiamondPlate
			vent.Color = Color3.fromRGB(35, 38, 40)
		end
	end

	local spawns, vents, clams = {}, {}, {}
	for _, position in relicSpawns do
		if GreyboxService.roomAt(position) == key then
			table.insert(spawns, position)
		end
	end
	if key == layout.start then
		for _, position in GreyboxService.TutorialSpots do
			table.insert(spawns, position)
		end
	end
	for _, spot in lurkerSpots do
		if spot.room == key then
			table.insert(vents, spot.position)
		end
	end
	for _, spot in clamSpots do
		if spot.room == key then
			table.insert(clams, spot.position)
		end
	end
	local loose = RoomDressing.dress(model, {
		center = center,
		halfWidth = ROOM_HALF,
		height = ROOM_HEIGHT,
		door = DOOR,
		openDirections = openDirections,
		spawns = spawns,
		vents = vents,
		clams = clams,
		shaftHole = shaftHole,
	}, Random.new(GreyboxService.Seed * 97 + (table.find(layout.order, key) or 0)), roomThemes[key])
	table.move(loose, 1, #loose, #floorItems + 1, floorItems)

	-- Flood the room and a little beyond its walls: water rounds off at its edges, so the edge has
	-- to lie outside the room.
	Workspace.Terrain:FillBlock(
		CFrame.new(center),
		Vector3.new(ROOM_SPACING + 8, ROOM_HEIGHT + WALL * 2, ROOM_SPACING + 8),
		Enum.Material.Water
	)
end

-- A floating world label (sized in studs, so it shrinks with distance like a real sign).
local function floatingLabel(parent: Instance, position: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Name = `Label_{text}`
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	anchor.Parent = parent

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(12, 2.5)
	billboard.MaxDistance = 150
	billboard.LightInfluence = 0
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = billboard
end

local function buildSurface(parent: Instance)
	-- Shaft from the top of the start room's ceiling slab to the underside of the ground.
	local shaftHeight = -(ROOM_Y + ROOM_HEIGHT / 2 + WALL)
	local shaft = Instance.new("Folder")
	shaft.Name = "Shaft"
	shaft.Parent = parent
	local shaftWalls = Geometry.shaft(shaft, Vector3.zero, SHAFT, -shaftHeight, GreyboxService.SurfaceY - WALL)
	RoomDressing.dressShaft(
		shaft,
		shaftWalls,
		Vector3.zero,
		SHAFT,
		-shaftHeight,
		GreyboxService.SurfaceY,
		Random.new(GreyboxService.Seed)
	)

	-- Climbable ladder on the boat side of the shaft, rising a little above the ground so
	-- players can step off. Jumping out of terrain water is unreliable.
	-- TrussPart sizes snap to multiples of 2, so keep the height even.
	local ladderTop = GreyboxService.SurfaceY + 4
	local ladder = Instance.new("TrussPart")
	ladder.Name = "ExitLadder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, ladderTop - -shaftHeight, 2)
	ladder.CFrame = CFrame.new(0, (ladderTop - shaftHeight) / 2, -SHAFT / 2 + 1)
	ladder.Color = Color3.fromRGB(230, 180, 40)
	ladder.Parent = parent

	-- Ground with a hole over the shaft. Top face at SurfaceY.
	local ground = panel(parent, CFrame.new(0, GreyboxService.SurfaceY - WALL / 2, 0) * FLAT, 400, 400, SHAFT, SHAFT)

	local boat = block(parent, CFrame.new(0, 1, -20), Vector3.new(14, 2, 10))
	boat.Name = "DiveBoat"
	boat.Material = Enum.Material.WoodPlanks
	boat.Color = Color3.fromRGB(120, 85, 55)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "BoatSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(0, 2.5, -20)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = parent

	local counter = block(parent, CFrame.new(24, 2, -20), Vector3.new(8, 4, 3))
	counter.Name = "SellCounter"
	counter.Color = Color3.fromRGB(200, 170, 60)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Sell relics"
	prompt.ObjectText = "Salvage Buyer"
	prompt.MaxActivationDistance = 10
	prompt.Parent = counter
	GreyboxService.SellPrompt = prompt

	local shopCounter = block(parent, CFrame.new(-24, 2, -20), Vector3.new(8, 4, 3))
	shopCounter.Name = "ShopCounter"

	local shopPrompt = Instance.new("ProximityPrompt")
	shopPrompt.ActionText = "Open the shop"
	shopPrompt.ObjectText = "Deep Salvage Shop"
	shopPrompt.MaxActivationDistance = 12
	shopPrompt.Parent = shopCounter
	GreyboxService.ShopPrompt = shopPrompt

	-- Two stands that open the same shop on their own tab: weapons on the east side of the shaft,
	-- power-ups on the west.
	local function station(
		name: string,
		x: number,
		action: string,
		object: string,
		color: Color3
	): (Part, ProximityPrompt)
		local at = Vector3.new(x, 2, 12)
		local part = block(parent, CFrame.lookAt(at, Vector3.new(0, 2, 12)), Vector3.new(8, 4, 3))
		part.Name = name
		part.Color = color
		local stationPrompt = Instance.new("ProximityPrompt")
		stationPrompt.ActionText = action
		stationPrompt.ObjectText = object
		stationPrompt.MaxActivationDistance = 10
		stationPrompt.Parent = part
		return part, stationPrompt
	end
	local weapons, weaponPrompt =
		station("WeaponStand", 27, "Browse weapons", "Harpooner's Armory", Color3.fromRGB(190, 80, 90))
	local powerUps, powerUpPrompt =
		station("PowerUpStand", -27, "Browse power-ups", "Tinkerer's Bench", Color3.fromRGB(120, 90, 210))
	GreyboxService.WeaponPrompt = weaponPrompt
	GreyboxService.PowerUpPrompt = powerUpPrompt

	-- Signs so a first-time player can read the hub without help (Phase 3 exit test).
	floatingLabel(parent, Vector3.new(24, 7.4, -20), "SELL RELICS", Color3.fromRGB(255, 205, 60))
	floatingLabel(parent, Vector3.new(-24, 15.4, -20), "SHOP", Color3.fromRGB(80, 220, 200))
	floatingLabel(parent, Vector3.new(27, 8.4, 12), "WEAPONS", Color3.fromRGB(255, 140, 150))
	floatingLabel(parent, Vector3.new(-27, 8.4, 12), "POWER-UPS", Color3.fromRGB(190, 160, 255))
	floatingLabel(parent, Vector3.new(0, 7, 0), "DIVE HERE", Color3.fromRGB(80, 220, 200))

	local boards = SurfaceDressing.dress(parent, {
		ground = ground,
		shaftSize = SHAFT,
		boat = boat,
		counter = counter,
		shop = shopCounter,
		weapons = weapons,
		powerUps = powerUps,
		plots = PlotLayout.spots(BaseConfig),
		plotSize = BaseConfig.PlotSize,
		quayHalf = 200,
	})
	GreyboxService.LeaderboardBoard = boards.leaderboard
	GreyboxService.CurrentBoard = boards.current
end

-- Picks the seed, generates the layout, room kinds and relic spawns. Deterministic per seed.
local function generate()
	local override = Workspace:GetAttribute("ZoneSeed")
	local seed = if typeof(override) == "number" then override else math.floor(os.time() / 86400)
	GreyboxService.Seed = seed
	Workspace:SetAttribute("ActiveZoneSeed", seed)
	print(`[Zone] seed {seed}`)

	local random = Random.new(seed)
	local function rng(): number
		return random:NextNumber()
	end

	layout = ZoneLayout.generate({
		roomCount = ZoneConfig.RoomCount,
		extraDoors = ZoneConfig.ExtraDoors,
		minCoord = ZoneConfig.MinCoord,
		maxCoord = ZoneConfig.MaxCoord,
	}, rng)
	GreyboxService.CreatureSpawnRoom = layout.deepest

	local kinds: { string } = {}
	for kind in ZoneConfig.RoomKindWeights :: { [string]: number } do
		table.insert(kinds, kind)
	end
	table.sort(kinds) -- table iteration order isn't stable; the seed must be
	for _, key in layout.order do
		roomKinds[key] = if key == layout.start
			then "plain"
			else Loot.weightedPick(kinds, ZoneConfig.RoomKindWeights :: any, rng) :: string
	end

	-- Lurker vents: rooms away from the start, on a wall without a door, low on the wall.
	local candidates = {}
	for _, key in layout.order do
		local room = layout.rooms[key]
		if key ~= layout.start and room.depth >= 2 and #layout.neighbors[key] < 4 then
			table.insert(candidates, key)
		end
	end
	for _ = 1, math.min(ZoneConfig.LurkerCount, #candidates) do
		local key = table.remove(candidates, math.floor(rng() * #candidates) + 1) :: string
		local room = layout.rooms[key]
		for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local neighbor = ZoneLayout.key(room.x + math.round(dir.X), room.z + math.round(dir.Z))
			if not table.find(layout.neighbors[key], neighbor) then
				local wallInside = GreyboxService.roomCenter(key) + dir * (ROOM_HALF - 3) - Vector3.yAxis * 6
				-- `facing` points into the room, away from the wall.
				table.insert(lurkerSpots, { room = key, position = wallInside, facing = -dir })
				break
			end
		end
	end

	-- Clams: the deepest rooms first, on a wall clear of any vent.
	local clamRooms = table.clone(layout.order)
	table.remove(clamRooms, 1) -- the start room
	local order: { [string]: number } = {}
	for i, key in clamRooms do
		order[key] = i
	end
	table.sort(clamRooms, function(a, b)
		local da, db = layout.rooms[a].depth, layout.rooms[b].depth
		return if da ~= db then da > db else order[a] < order[b]
	end)
	for i = 1, math.min(ClamConfig.Count, #clamRooms) do
		local key = clamRooms[i]
		local center = GreyboxService.roomCenter(key)
		local offsets = {}
		for _, offset in CLAM_OFFSETS do
			local blocked = false
			for _, spot in lurkerSpots do
				if spot.room == key and spot.facing:Dot(offset) < -1 then
					blocked = true
				end
			end
			if not blocked then
				table.insert(offsets, offset)
			end
		end
		local offset = offsets[math.floor(rng() * #offsets) + 1]
		table.insert(clamSpots, {
			room = key,
			position = center + offset - Vector3.yAxis * (ROOM_HEIGHT / 2),
			facing = -offset.Unit,
		})
	end

	-- Themes: deal out the whole deck before repeating any.
	local deck: { string } = {}
	for i, key in layout.order do
		if i == 1 then
			roomThemes[key] = ZoneConfig.StartTheme
			continue
		end
		if #deck == 0 then
			for _, theme in ZoneConfig.Themes do
				if i > 7 or theme ~= ZoneConfig.StartTheme then
					table.insert(deck, theme)
				end
			end
		end
		roomThemes[key] = table.remove(deck, math.floor(rng() * #deck) + 1) :: string
	end

	for _, key in layout.order do
		local room = layout.rooms[key]
		local count = if key == layout.start
			then ZoneConfig.SpawnsStart
			elseif room.deadEnd then ZoneConfig.SpawnsDeadEnd
			else ZoneConfig.SpawnsNormal
		for i = 1, count do
			table.insert(relicSpawns, GreyboxService.roomCenter(key) + SPAWN_OFFSETS[i])
		end
	end
end

function GreyboxService.init()
	-- The default Studio template's baseplate and spawn would cover the shaft.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	generate()

	local folder = Instance.new("Folder")
	folder.Name = "Zone"
	for _, key in layout.order do
		buildRoom(folder, key)
	end
	buildSurface(folder)
	folder.Parent = Workspace
	GreyboxService.ZoneFolder = folder

	-- Water up the shaft (rooms flood themselves in buildRoom), flat and calm.
	local terrain = Workspace.Terrain
	Geometry.floodShaft(Vector3.zero, SHAFT, ROOM_Y + ROOM_HEIGHT / 2 - WALL, GreyboxService.SurfaceY)
	terrain.WaterColor = Color3.fromRGB(34, 116, 128)
	terrain.WaterTransparency = 0.6
	terrain.WaterWaveSize = 0
	terrain.WaterWaveSpeed = 4

	-- Bright surface; dim rooms you can navigate without the lamp, but where the lamp
	-- still helps you spot relics. Ambient drives indoor light, OutdoorAmbient the surface.
	Lighting.ClockTime = 14
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(92, 104, 116)
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 130, 140)
end

return GreyboxService
