--!strict
-- Server-side creature AI. Decisions run every 0.2 s; movement runs on Heartbeat.
-- Creatures travel room to room through the middle of doorways (see GreyboxService), so no
-- pathfinding is needed. Chases head for the next doorway until they share a room with the
-- diver, then straight at them. Every goal is kept inside a room, so a creature can never end
-- up in a wall, in the shaft, or outside the zone.
--
-- Stinger, Drifter (jellyfish): Patrol -> Investigate (noise) -> Chase (lit lamp, or very close)
--                    -> Recoil (after a sting) / Search (lost sight) -> Return -> Patrol
-- Lurker (vent):     Hidden -> Windup (noise in its room) -> Lunge (to the noise) -> Retreat
--                    -> Cooldown -> Hidden
-- Warden (boss):     spawns while someone carries a heavy load; Hunt (room to room toward the
--                    heaviest carrier) <-> Chase (in sight); Patrol while nobody is heavy, then leaves.
-- Any of them:       Stunned (stun gun)
--
-- Divers who are downed, in the safe shaft, only just in the water, or in the first room on
-- their tutorial dive are never targets.
--
-- Spawning: every creature belongs to a Nest. A nest holds at most one living creature, and a
-- kill books exactly one return RespawnSeconds later, so there can't be duplicates.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local CreatureConfig = require(Shared.Config.Creatures)
local Relics = require(Shared.Config.Relics)
local Combat = require(Shared.Logic.Combat)
local Loot = require(Shared.Logic.Loot)
local Remotes = require(Shared.Net.Remotes)

local THINK_SECONDS = 0.2
local ROOM_HALF = 24 -- interior half-width (GreyboxService)
local DOOR_REACHED = 3

local TEAL = Color3.fromRGB(80, 220, 200)
local AMBER = Color3.fromRGB(255, 170, 40)
local RED = Color3.fromRGB(255, 40, 40)
local STUN_BLUE = Color3.fromRGB(110, 160, 255)

local STATE_COLORS: { [string]: Color3 } = {
	Patrol = TEAL,
	Return = TEAL,
	Investigate = AMBER,
	Search = AMBER,
	Recoil = AMBER,
	Chase = RED,
	Hidden = TEAL,
	Windup = AMBER,
	Lunge = RED,
	Retreat = TEAL,
	Cooldown = TEAL,
	Hunt = RED,
	Stunned = STUN_BLUE,
}

type Kind = "Stinger" | "Drifter" | "Lurker" | "Warden"
type State =
	"Patrol"
	| "Investigate"
	| "Chase"
	| "Search"
	| "Recoil"
	| "Return"
	| "Hidden"
	| "Windup"
	| "Lunge"
	| "Retreat"
	| "Cooldown"
	| "Hunt"
	| "Stunned"

export type Creature = {
	kind: Kind,
	config: any,
	nest: Nest,
	part: BasePart,
	light: PointLight,
	state: State,
	health: number,
	damageBy: { [number]: number }, -- UserId -> damage dealt, to decide who earned the trophy
	path: { Vector3 }, -- positions to visit in order; unused while chasing
	room: string, -- room it is in or heading to
	lastRoom: string?, -- previous patrol room, to avoid instant backtracking
	target: Player?,
	lastKnown: Vector3?, -- jellyfish: last seen target. Lurker: lunge point.
	searchUntil: number?,
	stateUntil: number, -- end of a timed state; Warden departure time (0 = has a target)
	nextAttackAt: number,
	repathAt: number,
	home: Vector3, -- Lurker vent
	gone: boolean,
}

type Nest = {
	kind: Kind,
	room: string,
	position: Vector3,
	firstState: State,
	creature: Creature?,
	returning: boolean, -- killed, and due back
}

local CreatureService = {}

local services: any
local greybox: any
local creatures: { Creature } = {}
local wardenNest: Nest
local random = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true
local notifyRemote = Remotes.get("Notify")

local function hasLineOfSight(from: Vector3, to: Vector3): boolean
	return Workspace:Raycast(from, to - from, rayParams) == nil
end

-- Divers a creature may target, with their room.
local function eligibleDivers(): { { player: Player, session: any, root: BasePart, room: string } }
	local result = {}
	for _, player in Players:GetPlayers() do
		local session = services.DiveService.getSession(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not session or not root or not humanoid or humanoid.Health <= 0 then
			continue
		end
		local room = greybox.roomAt(root.Position)
		if room and root.Position.Y < greybox.RoomTopY and services.DiveService.isTargetable(player) then
			table.insert(result, { player = player, session = session, root = root, room = room })
		end
	end
	return result
end

-- Movement -------------------------------------------------------------------------------------

-- The nearest point to `position` where the creature fits inside `room`.
local function fitInRoom(creature: Creature, room: string, position: Vector3): Vector3
	local center: Vector3 = greybox.roomCenter(room)
	local radius = creature.part.Size.X / 2
	local reach = ROOM_HALF - radius
	return Vector3.new(
		math.clamp(position.X, center.X - reach, center.X + reach),
		math.clamp(position.Y, greybox.RoomBottomY + radius, greybox.RoomTopY - radius),
		math.clamp(position.Z, center.Z - reach, center.Z + reach)
	)
end

local function doorBetween(a: string, b: string): Vector3
	return (greybox.roomCenter(a) + greybox.roomCenter(b)) / 2
end

local function roomOf(creature: Creature): string
	return greybox.roomAt(creature.part.Position) or creature.room
end

-- Doorways from the creature's current room to `toRoom`, then `position`. It leaves from where
-- it is, so being sent somewhere new mid-journey never makes it double back.
local function routeTo(creature: Creature, toRoom: string, position: Vector3)
	local fromRoom = roomOf(creature)
	local path = {}
	local rooms = greybox.path(fromRoom, toRoom)
	for i = 2, #rooms do
		table.insert(path, doorBetween(rooms[i - 1], rooms[i]))
	end
	table.insert(path, fitInRoom(creature, toRoom, position))
	creature.path = path
	creature.room = toRoom
end

-- Where a chasing creature should head right now: the next doorway, or the diver if in the
-- same room.
local function chaseGoal(creature: Creature, target: Player): Vector3?
	local character = target.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local targetRoom = greybox.roomAt(root.Position)
	if not targetRoom then
		return nil
	end
	local myRoom = roomOf(creature)
	if myRoom == targetRoom then
		return fitInRoom(creature, targetRoom, root.Position)
	end
	local rooms = greybox.path(myRoom, targetRoom)
	local door = doorBetween(rooms[1], rooms[2] or rooms[1])
	if (door - creature.part.Position).Magnitude > DOOR_REACHED then
		return door
	end
	return fitInRoom(creature, targetRoom, root.Position)
end

local SPEED_KEY: { [string]: string } = {
	Patrol = "patrolSpeed",
	Investigate = "investigateSpeed",
	Search = "investigateSpeed",
	Recoil = "patrolSpeed",
	Return = "returnSpeed",
	Chase = "chaseSpeed",
	Hunt = "huntSpeed",
	Lunge = "lungeSpeed",
	Retreat = "retreatSpeed",
}

local function move(creature: Creature, dt: number)
	local key = SPEED_KEY[creature.state]
	local speed = key and creature.config[key] or 0
	if speed <= 0 then
		return
	end
	local chasing = creature.state == "Chase"
	local goal = if chasing
		then (if creature.target then chaseGoal(creature, creature.target) else nil)
		else creature.path[1]
	if not goal then
		return
	end

	local position = creature.part.Position
	local delta = goal - position
	local distance = delta.Magnitude
	local step = speed * dt
	if distance <= math.max(step, 0.05) then
		creature.part.CFrame = creature.part.CFrame.Rotation + goal
		if not chasing then
			table.remove(creature.path, 1)
		end
		return
	end
	local nextPosition = position + delta.Unit * step
	-- Backing off from a sting, it keeps facing the way it came.
	local facing = if creature.state == "Recoil" or creature.state == "Retreat" then -delta.Unit else delta.Unit
	-- lookAt has no defined turn for a straight up or down direction: keep the old one.
	if math.abs(facing.Y) > 0.98 then
		creature.part.CFrame = creature.part.CFrame.Rotation + nextPosition
	else
		creature.part.CFrame = CFrame.lookAt(nextPosition, nextPosition + facing)
	end
end

local function startReturn(creature: Creature)
	creature.state = "Return"
	creature.target = nil
	creature.searchUntil = nil
	local room = roomOf(creature)
	routeTo(creature, room, greybox.roomCenter(room))
end

local function patrolNext(creature: Creature)
	local room = roomOf(creature)
	creature.room = room
	local options = {}
	for _, key in greybox.neighbors(room) do
		-- Creatures leave the room under the shaft alone, so arriving divers get a fair start.
		if key ~= creature.lastRoom and key ~= "0,0" then
			table.insert(options, key)
		end
	end
	if #options == 0 then
		options = if creature.lastRoom
				and creature.lastRoom ~= "0,0"
				and creature.lastRoom ~= room
			then { creature.lastRoom }
			else greybox.neighbors(room)
	end
	local nextRoom = options[random:NextInteger(1, #options)]
	creature.lastRoom = room
	-- Wander around the middle of the next room, not always its exact center.
	local drift = Vector3.new(random:NextNumber(-7, 7), random:NextNumber(-4, 4), random:NextNumber(-7, 7))
	routeTo(creature, nextRoom, greybox.roomCenter(nextRoom) + drift)
end

-- Attacking ------------------------------------------------------------------------------------

-- Hurts `target` if the creature's attack is off cooldown. Returns true if it struck.
local function strike(creature: Creature, target: Player): boolean
	local now = os.clock()
	if now < creature.nextAttackAt then
		return false
	end
	if not services.DiveService.damage(target, creature.config.attackDamage, string.lower(creature.kind)) then
		return false
	end
	creature.nextAttackAt = now + creature.config.attackCooldown
	return true
end

-- Drift away from the victim for a moment: their chance to swim for it or hit back.
local function recoil(creature: Creature, from: Vector3)
	local away = creature.part.Position - from
	local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
	local room = roomOf(creature)
	creature.state = "Recoil"
	creature.stateUntil = os.clock() + creature.config.recoilSeconds
	creature.path = { fitInRoom(creature, room, creature.part.Position + direction * 10) }
	creature.room = room
end

-- Jellyfish (Stinger, Drifter) --------------------------------------------------------------------

local function findVisibleTarget(creature: Creature): (Player?, BasePart?)
	local position = creature.part.Position
	local best: Player?, bestRoot: BasePart? = nil, nil
	local bestDistance = math.huge
	for _, diver in eligibleDivers() do
		local distance = (diver.root.Position - position).Magnitude
		local range = if diver.session.lampOn then creature.config.lightSightRange else creature.config.darkSenseRange
		if distance <= range and distance < bestDistance and hasLineOfSight(position, diver.root.Position) then
			best, bestRoot, bestDistance = diver.player, diver.root, distance
		end
	end
	return best, bestRoot
end

local function thinkJellyfish(creature: Creature)
	local config, now = creature.config, os.clock()
	if creature.state == "Recoil" then
		if now < creature.stateUntil then
			return
		end
		creature.state = "Search"
		creature.path = {}
		creature.searchUntil = nil
	end

	local target, targetRoot = findVisibleTarget(creature)
	if target and targetRoot then
		creature.state = "Chase"
		creature.target = target
		creature.lastKnown = targetRoot.Position
		creature.searchUntil = nil
		local reach = (targetRoot.Position - creature.part.Position).Magnitude
		if reach <= config.catchRange and strike(creature, target) then
			recoil(creature, targetRoot.Position)
		end
		return
	end

	if creature.state == "Chase" then
		creature.state = "Search"
		creature.target = nil
		creature.searchUntil = nil
		local room = creature.lastKnown and greybox.roomAt(creature.lastKnown)
		if room and creature.lastKnown then
			routeTo(creature, room, creature.lastKnown)
		else
			creature.path = {}
		end
	end

	if #creature.path > 0 then
		return
	end
	if creature.state == "Search" then
		if not creature.searchUntil then
			creature.searchUntil = now + config.searchSeconds
		elseif now >= creature.searchUntil then
			startReturn(creature)
		end
	elseif creature.state == "Investigate" then
		creature.state = "Search"
		creature.searchUntil = now + config.searchSeconds
	elseif creature.state == "Return" then
		creature.state = "Patrol"
	elseif creature.state == "Patrol" then
		patrolNext(creature)
	end
end

-- Lurker -------------------------------------------------------------------------------------

local function thinkLurker(creature: Creature)
	local config, now = creature.config, os.clock()
	if creature.state == "Windup" and now >= creature.stateUntil then
		creature.state = "Lunge"
		creature.path = { creature.lastKnown or creature.home }
	end

	if creature.state == "Lunge" then
		for _, diver in eligibleDivers() do
			if (diver.root.Position - creature.part.Position).Magnitude <= config.catchRange then
				strike(creature, diver.player) -- one bite per lunge: the cooldown outlasts it
			end
		end
		if #creature.path == 0 then
			creature.state = "Retreat"
			creature.path = { creature.home }
		end
	elseif creature.state == "Retreat" and #creature.path == 0 then
		creature.state = "Cooldown"
		creature.stateUntil = now + config.cooldownSeconds
	elseif creature.state == "Cooldown" and now >= creature.stateUntil then
		creature.state = "Hidden"
	end
end

-- Warden -------------------------------------------------------------------------------------

local function isHeavy(config: any, session: any): boolean
	if #session.carried == 0 then
		return false
	end
	if session.capacity > 0 and #session.carried / session.capacity >= config.heavyLoadFraction then
		return true
	end
	local value = 0
	for _, relic in session.carried do
		value += Loot.sellValue(Relics, relic.relicKey, relic.mutation)
	end
	return value >= config.heavyValue
end

type Diver = { player: Player, session: any, root: BasePart, room: string }

local function heaviestCarrier(config: any): Diver?
	local best: Diver? = nil
	for _, diver in eligibleDivers() do
		if isHeavy(config, diver.session) and (not best or diver.session.weight > best.session.weight) then
			best = diver
		end
	end
	return best
end

local function thinkWarden(creature: Creature)
	local config, now = creature.config, os.clock()
	if creature.state == "Recoil" then
		if now < creature.stateUntil then
			return
		end
		creature.state = "Hunt"
		creature.path = {}
		creature.stateUntil = 0
	end
	local target = heaviestCarrier(config)

	if not target then
		creature.target = nil
		if creature.stateUntil == 0 or creature.state ~= "Patrol" then
			creature.stateUntil = now + config.lingerSeconds
			creature.state = "Patrol"
			creature.path = {}
		elseif now >= creature.stateUntil then
			creature.gone = true
			return
		end
		if #creature.path == 0 then
			patrolNext(creature)
		end
		return
	end

	creature.stateUntil = 0
	creature.target = target.player
	local position = creature.part.Position
	local distance = (target.root.Position - position).Magnitude
	if distance <= config.sightRange and hasLineOfSight(position, target.root.Position) then
		creature.state = "Chase"
		if distance <= config.catchRange and strike(creature, target.player) then
			recoil(creature, target.root.Position)
		end
	elseif creature.state ~= "Hunt" or now >= creature.repathAt or #creature.path == 0 then
		creature.state = "Hunt"
		routeTo(creature, target.room, target.root.Position)
		creature.repathAt = now + config.repathSeconds
	end
end

-- Shared -------------------------------------------------------------------------------------

local function recoverFromStun(creature: Creature)
	creature.stateUntil = 0
	creature.part:SetAttribute("StunnedUntil", nil)
	if creature.kind == "Lurker" then
		creature.state = "Retreat"
		creature.path = { creature.home }
	elseif creature.kind == "Warden" then
		creature.state = "Hunt"
		creature.path = {}
	else
		creature.state = "Search"
		creature.path = {}
		creature.searchUntil = nil
	end
end

local function think(creature: Creature)
	if creature.state == "Stunned" then
		if os.clock() >= creature.stateUntil then
			recoverFromStun(creature)
		end
	elseif creature.kind == "Lurker" then
		thinkLurker(creature)
	elseif creature.kind == "Warden" then
		thinkWarden(creature)
	else
		thinkJellyfish(creature)
	end

	creature.light.Color = STATE_COLORS[creature.state]
	if creature.kind == "Lurker" then
		-- Nearly invisible in its vent; the windup glow is the dodge cue.
		local exposed = creature.state == "Windup" or creature.state == "Lunge" or creature.state == "Stunned"
		creature.light.Enabled = exposed
		creature.light.Brightness = if creature.state == "Windup" then 5 else 3
	end
	-- Replicated so clients can play state cues (AudioController, CreatureVisualsController).
	if creature.part:GetAttribute("State") ~= creature.state then
		creature.part:SetAttribute("State", creature.state)
	end
end

local BODY_COLORS: { [string]: Color3 } = {
	Stinger = Color3.fromRGB(90, 60, 110),
	Drifter = Color3.fromRGB(20, 30, 35),
	Lurker = Color3.fromRGB(25, 20, 30),
	Warden = Color3.fromRGB(60, 10, 10),
}

-- Puts the nest's creature in the water. Does nothing if it already has one.
local function spawnFrom(nest: Nest): Creature?
	if nest.creature then
		return nil
	end
	local kind: Kind = nest.kind
	local config = CreatureConfig[kind]
	local part = Instance.new("Part")
	part.Name = kind
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * config.size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Color = BODY_COLORS[kind]
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 1 -- logic and light only; every client draws the body
	part.Position = nest.position
	part:SetAttribute("State", nest.firstState)
	part:SetAttribute("DisplayName", config.displayName)
	part:SetAttribute("Health", config.maxHealth)
	part:SetAttribute("MaxHealth", config.maxHealth)

	local light = Instance.new("PointLight")
	light.Range = math.max(10, config.size * 2.5)
	light.Brightness = 2
	light.Color = STATE_COLORS[nest.firstState]
	light.Enabled = kind ~= "Lurker"
	light.Parent = part

	part.Parent = Workspace

	local creature: Creature = {
		kind = kind,
		config = config,
		nest = nest,
		part = part,
		light = light,
		state = nest.firstState,
		health = config.maxHealth,
		damageBy = {},
		path = {},
		room = nest.room,
		stateUntil = 0,
		nextAttackAt = 0,
		repathAt = 0,
		home = nest.position,
		gone = false,
	}
	nest.creature = creature
	table.insert(creatures, creature)
	return creature
end

local function removeCreature(creature: Creature)
	creature.gone = true
	if creature.nest.creature == creature then
		creature.nest.creature = nil
	end
	local index = table.find(creatures, creature)
	if index then
		table.remove(creatures, index)
	end
	creature.part:Destroy()
end

-- Combat (called by CombatService) ---------------------------------------------------------------

-- The nearest creature within `range` of `origin` and in front of `aim`, with a clear line to it.
-- Distances are to the creature's skin, so big ones aren't harder to reach.
function CreatureService.findTarget(origin: Vector3, aim: Vector3, range: number, minDot: number): Creature?
	local best: Creature?, bestDistance = nil, math.huge
	for _, creature in creatures do
		if creature.gone or creature.state == "Hidden" or creature.state == "Cooldown" then
			continue -- a Lurker in its vent can't be hit
		end
		local offset = creature.part.Position - origin
		local radius = creature.part.Size.X / 2
		local distance = math.max(0, offset.Magnitude - radius)
		local dot = if offset.Magnitude > 0.01 then aim:Dot(offset.Unit) else 1
		if
			distance < bestDistance
			and Combat.inReach(distance, dot, range, minDot, 2)
			and hasLineOfSight(origin, creature.part.Position)
		then
			best, bestDistance = creature, distance
		end
	end
	return best
end

local function die(creature: Creature, killer: Player)
	local nest, config, position = creature.nest, creature.config, creature.part.Position
	removeCreature(creature)

	-- The trophy goes to whoever did most of the work and is still here.
	local earnedBy = killer
	local remaining = table.clone(creature.damageBy)
	while true do
		local top = Combat.topContributor(remaining)
		if not top then
			break
		end
		local player = Players:GetPlayerByUserId(top)
		if player then
			earnedBy = player
			break
		end
		remaining[top] = nil
	end
	local room = greybox.roomAt(position) or nest.room
	local center: Vector3 = greybox.roomCenter(room)
	local reach = ROOM_HALF - 3
	local dropAt = Vector3.new(
		math.clamp(position.X, center.X - reach, center.X + reach),
		math.max(position.Y - 1, greybox.RoomBottomY + 2),
		math.clamp(position.Z, center.Z - reach, center.Z + reach)
	)
	services.RelicService.spawnTrophy(config.dropRelic, dropAt, earnedBy.UserId, CreatureConfig.DropReservedSeconds)
	local profile = services.PlayerDataService.get(killer)
	if profile then
		profile.stats.kills += 1
	end
	services.CombatService.broadcast({ kind = "kill", position = position })
	local trophy = Relics.Defs[config.dropRelic].displayName
	notifyRemote:FireClient(earnedBy, `{config.displayName} defeated! It dropped: {trophy}`)
	if creature.kind == "Warden" then
		for _, player in Players:GetPlayers() do
			if player ~= earnedBy then
				notifyRemote:FireClient(player, `{earnedBy.DisplayName} defeated the Warden!`)
			end
		end
	end

	-- Exactly one return per death: this nest is empty, and nothing else fills it meanwhile.
	nest.returning = true
	task.delay(CreatureConfig.RespawnSeconds, function()
		nest.returning = false
		spawnFrom(nest)
	end)
end

-- `attacker` hits `creature` for `damage`. Returns true if that killed it.
function CreatureService.hurt(creature: Creature, attacker: Player, damage: number): boolean
	if creature.gone then
		return false
	end
	local dealt = math.min(damage, creature.health)
	local health, killed = Combat.hit(creature.health, damage)
	creature.health = health
	creature.damageBy[attacker.UserId] = (creature.damageBy[attacker.UserId] or 0) + dealt
	creature.part:SetAttribute("Health", health)
	services.CombatService.broadcast({ kind = "hit", position = creature.part.Position, amount = damage })
	if killed then
		die(creature, attacker)
		return true
	end
	-- A jellyfish hit from the dark comes looking for whoever did it.
	if creature.state == "Patrol" or creature.state == "Return" or creature.state == "Search" then
		local character = attacker.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local room = root and greybox.roomAt(root.Position)
		if root and room and creature.kind ~= "Warden" then
			routeTo(creature, room, root.Position)
			creature.state = "Investigate"
			creature.searchUntil = nil
		end
	end
	return false
end

-- The stun gun: the creature freezes where it is for its stunSeconds.
function CreatureService.stun(creature: Creature, from: Vector3)
	if creature.gone then
		return
	end
	local seconds = creature.config.stunSeconds
	creature.state = "Stunned"
	creature.stateUntil = os.clock() + seconds
	creature.target = nil
	creature.path = {}
	-- Server clock, so clients can show an accurate countdown over it.
	creature.part:SetAttribute("StunnedUntil", Workspace:GetServerTimeNow() + seconds)
	creature.part:SetAttribute("State", creature.state)
	creature.light.Color = STUN_BLUE
	services.CombatService.broadcast({
		kind = "stun",
		position = creature.part.Position,
		amount = seconds,
		from = from,
	})
end

-- Warden ------------------------------------------------------------------------------------------

local function wardenSpawnLoop()
	local config = CreatureConfig.Warden
	while true do
		task.wait(config.spawnCheckSeconds)
		if
			wardenNest.creature
			or wardenNest.returning
			or not heaviestCarrier(config)
			or random:NextNumber() >= config.spawnChance
		then
			continue
		end
		spawnFrom(wardenNest)
		for _, diver in eligibleDivers() do
			notifyRemote:FireClient(diver.player, "The water trembles... something is hunting heavy loot.")
		end
	end
end

-- Studio test hook (DevService): a Warden in `room` right now, if none is out.
function CreatureService.summonWarden(room: string)
	if not wardenNest.creature and not wardenNest.returning then
		local creature = spawnFrom(wardenNest)
		if creature then
			creature.part.Position = greybox.roomCenter(room)
			creature.room = room
		end
	end
end

-- Queries ------------------------------------------------------------------------------------------

-- Living creatures (read-only, for tests and debugging).
function CreatureService.all(): { Creature }
	return creatures
end

function CreatureService.isNear(position: Vector3, radius: number): boolean
	for _, creature in creatures do
		-- A hidden Lurker stays a surprise: pings don't reveal it.
		if creature.state ~= "Hidden" and (creature.part.Position - position).Magnitude <= radius then
			return true
		end
	end
	return false
end

-- Something made noise at `position`. Jellyfish within earshot investigate; a hidden Lurker
-- lunges if the noise is in its own room. Wardens ignore noise.
function CreatureService.emitNoise(position: Vector3, radius: number)
	local room = greybox.roomAt(position)
	if not room or position.Y >= greybox.RoomTopY then
		return -- the shaft is out of earshot
	end
	for _, creature in creatures do
		if creature.kind == "Warden" or creature.state == "Stunned" or creature.state == "Recoil" then
			continue
		end
		local hearing = radius
			* creature.config.hearingMultiplier
			* (services.CurrentsService.current().hearingMultiplier or 1)
		if (creature.part.Position - position).Magnitude > hearing then
			continue
		end
		if creature.kind == "Lurker" then
			if creature.state ~= "Hidden" or room ~= creature.room then
				continue
			end
			local offset = position - creature.home
			local reach = math.min(offset.Magnitude, creature.config.lungeRange)
			local lungeTo = if offset.Magnitude > 0 then creature.home + offset.Unit * reach else creature.home
			creature.lastKnown = fitInRoom(creature, room, lungeTo)
			creature.state = "Windup"
			creature.stateUntil = os.clock() + creature.config.windupSeconds
		elseif creature.state ~= "Chase" then
			routeTo(creature, room, position)
			creature.state = "Investigate"
			creature.searchUntil = nil
		end
	end
end

function CreatureService.init(allServices: any)
	services = allServices
	greybox = allServices.GreyboxService
end

function CreatureService.start()
	rayParams.FilterDescendantsInstances = { greybox.ZoneFolder }

	local function nest(kind: Kind, room: string, position: Vector3, firstState: State): Nest
		return { kind = kind, room = room, position = position, firstState = firstState, returning = false }
	end

	local lair = greybox.CreatureSpawnRoom
	spawnFrom(nest("Drifter", lair, greybox.roomCenter(lair), "Patrol"))
	for _, spot in greybox.lurkerSpots() do
		spawnFrom(nest("Lurker", spot.room, spot.position, "Hidden"))
	end
	-- The Stinger starts in another room away from the shaft. That makes two jellyfish, and since a
	-- nest only ever holds one, there can't be more.
	local rooms: { string } = {}
	for _, key in greybox.roomsAwayFromStart() do
		if key ~= lair then
			table.insert(rooms, key)
		end
	end
	for _ = 1, math.min(CreatureConfig.StingerCount, #rooms) do
		local key = table.remove(rooms, random:NextInteger(1, #rooms)) :: string
		spawnFrom(nest("Stinger", key, greybox.roomCenter(key) + Vector3.new(8, 2, -6), "Patrol"))
	end
	wardenNest = nest("Warden", lair, greybox.roomCenter(lair), "Hunt")
	task.spawn(wardenSpawnLoop)

	RunService.Heartbeat:Connect(function(dt)
		for _, creature in creatures do
			move(creature, dt)
		end
	end)

	while true do
		task.wait(THINK_SECONDS)
		for _, creature in table.clone(creatures) do
			if not creature.gone then
				think(creature)
			end
			if creature.gone and creature.part.Parent then
				removeCreature(creature) -- a Warden that gave up and left
			end
		end
	end
end

return CreatureService
