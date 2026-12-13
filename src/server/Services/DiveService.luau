--!strict
-- Dive sessions: start, oxygen, swim speed, lamp, extraction and death.
-- Phase 1: everyone dives into one shared grey-box zone. Per-squad instances come in Phase 2.
--
-- A dive starts when a player sinks below GreyboxService.DiveStartY (jumping in, or the DIVE
-- button teleporting them into the shaft) and ends when they climb out (extraction), die, or leave.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Gear = require(Shared.Config.Gear)
local Relics = require(Shared.Config.Relics)
local Cosmetics = require(Shared.Config.Cosmetics)
local Store = require(Shared.Logic.Store)
local SquadConfig = require(Shared.Config.Squad)
local SwimConfig = require(Shared.Config.Swim)
local ArsenalConfig = require(Shared.Config.Arsenal)
local BackpackConfig = require(Shared.Config.Backpack)
local Backpack = require(Shared.Logic.Backpack)
local Arsenal = require(Shared.Logic.Arsenal)
local Loot = require(Shared.Logic.Loot)
local WeaponArt = require(Shared.Art.WeaponArt)
local OxygenMath = require(Shared.Logic.OxygenMath)
local SwimMath = require(Shared.Logic.SwimMath)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local TICK_SECONDS = 0.2
-- Creatures ignore a diver this long after they enter the water or are revived.
local SAFE_SECONDS = 4
-- A revived diver has at least this fraction of their health.
local REVIVE_HEALTH_FRACTION = 0.5
local LAMP_NAME = "DiveLamp"

export type Session = {
	oxygen: number,
	maxOxygen: number,
	baseSpeed: number,
	sprinting: boolean,
	lampOn: boolean,
	carried: { Types.RelicInstance },
	weight: number, -- of everything carried
	capacity: number, -- items, from the backpack owned
	-- Downed: waiting for a squadmate to revive. Oxygen is paused and the body is frozen.
	downed: boolean,
	downedUntil: number,
	revivePrompt: ProximityPrompt?,
	safeUntil: number, -- creatures can't target or hurt them before this (os.clock)
	speedMultiplier: number, -- Swim Faster power-up and mermaid tail
	secondWindUsed: boolean,
	-- Analytics
	startedAt: number,
	carriedValue: number, -- sell value picked up this dive; kept after a death drop
	deathCause: string?,
}

export type Cause = "oxygen" | "stinger" | "drifter" | "lurker" | "warden" | "clam"

local DiveService = {
	FULL_MESSAGE = "Backpack full! Drop your heaviest find, or buy a bigger one at the SHOP",
}

local services: any
local sessions: { [Player]: Session } = {}

local diveStateRemote = Remotes.get("DiveState")
local notifyRemote = Remotes.get("Notify")

local function getBody(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?, character:FindFirstChildOfClass("Humanoid")
end

local function getLamp(player: Player): SpotLight?
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	return head and head:FindFirstChild(LAMP_NAME) :: SpotLight?
end

local function sendState(player: Player, session: Session?)
	local state: Types.DiveState = if session
		then {
			diving = true,
			oxygen = session.oxygen,
			maxOxygen = session.maxOxygen,
			items = #session.carried,
			capacity = session.capacity,
			lampOn = session.lampOn,
			downed = session.downed,
			downedSecondsLeft = if session.downed then math.max(0, session.downedUntil - os.clock()) else 0,
		}
		else {
			diving = false,
			oxygen = 0,
			maxOxygen = 0,
			items = 0,
			capacity = 0,
			lampOn = false,
			downed = false,
			downedSecondsLeft = 0,
		}
	diveStateRemote:FireClient(player, state)
end

local function setLamp(player: Player, session: Session, on: boolean)
	session.lampOn = on
	local lamp = getLamp(player)
	if lamp then
		lamp.Enabled = on
	end
	sendState(player, session)
end

-- How weighed down a diver is, 0 to 1.
local function loadOf(session: Session): number
	return Backpack.load(BackpackConfig, session.weight, session.capacity)
end

-- Re-reads what the player has: the weapon in hand, backpack size and swim speed bonuses. Call
-- after anything they own or wear changes; it does nothing on the surface.
function DiveService.refreshLoadout(player: Player)
	local session = sessions[player]
	local profile = services.PlayerDataService.get(player)
	if not session or not profile then
		return
	end
	session.speedMultiplier =
		Arsenal.swimMultiplier(profile, ArsenalConfig, services.MonetizationService.tailSpeedBonus(player))
	session.capacity = math.max(session.capacity, Backpack.capacity(profile, BackpackConfig))
	local character = player.Character
	if character then
		local weapon = Arsenal.equippedWeapon(profile, ArsenalConfig)
		if weapon then
			WeaponArt.attach(character, weapon.id)
		else
			WeaponArt.remove(character)
		end
	end
end

local function startDive(player: Player)
	local profile = services.PlayerDataService.get(player)
	if not profile or sessions[player] then
		return
	end

	local session: Session = {
		oxygen = Gear.valueAt("tank", profile.gear.tank) or 0,
		maxOxygen = Gear.valueAt("tank", profile.gear.tank) or 0,
		baseSpeed = Gear.valueAt("fins", profile.gear.fins) or SwimConfig.SurfaceWalkSpeed,
		sprinting = false,
		lampOn = true,
		carried = {},
		weight = 0,
		capacity = Backpack.capacity(profile, BackpackConfig),
		downed = false,
		downedUntil = 0,
		safeUntil = os.clock() + SAFE_SECONDS,
		speedMultiplier = 1,
		secondWindUsed = false,
		startedAt = os.clock(),
		carriedValue = 0,
	}
	sessions[player] = session
	player:SetAttribute("Diving", true) -- every client draws swimming cosmetics from this
	profile.stats.dives += 1
	services.AnalyticsService.onboardingStep(player, "FirstDive")
	services.TutorialService.onDiveStarted(player)

	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if head then
		local lamp = getLamp(player) or Instance.new("SpotLight")
		lamp.Name = LAMP_NAME
		lamp.Face = Enum.NormalId.Front
		lamp.Angle = 70
		lamp.Brightness = 4
		lamp.Range = math.min(60, Gear.valueAt("lamp", profile.gear.lamp) or 30)
		local lampColor = Store.equipped(profile, Cosmetics, "lamp")
		lamp.Color = if lampColor then Color3.fromRGB(table.unpack(lampColor.color)) else Color3.new(1, 1, 1)
		lamp.Enabled = true
		lamp.Parent = head
	end
	DiveService.refreshLoadout(player)

	sendState(player, session)
	services.EconomyService.sendInventory(player)
end

function DiveService.getSession(player: Player): Session?
	return sessions[player]
end

-- Adds a relic to the player's backpack, one slot each. Returns false if it's full.
function DiveService.addCarried(player: Player, relic: Types.RelicInstance): boolean
	local session = sessions[player]
	if not session or session.downed then
		return false
	end
	if #session.carried >= session.capacity then
		return false
	end
	relic.obtainedAt = os.time()
	table.insert(session.carried, relic)
	session.weight += Relics.Defs[relic.relicKey].weight
	session.carriedValue += Loot.sellValue(Relics, relic.relicKey, relic.mutation)
	sendState(player, session)
	services.EconomyService.sendInventory(player)
	services.AnalyticsService.onboardingStep(player, "FirstRelic")
	return true
end

-- Unfreezes the body and removes the revive prompt. Safe to call when not downed.
local function clearDowned(player: Player, session: Session)
	session.downed = false
	if session.revivePrompt then
		session.revivePrompt:Destroy()
		session.revivePrompt = nil
	end
	local root = getBody(player)
	if root then
		root.Anchored = false
	end
end

local function revive(rescuer: Player, downedPlayer: Player)
	local session = sessions[downedPlayer]
	local rescuerSession = sessions[rescuer]
	if not session or not session.downed or not rescuerSession or rescuerSession.downed then
		return
	end
	if not services.SquadService.areSquadmates(rescuer, downedPlayer) then
		return
	end
	local rescuerRoot = getBody(rescuer)
	local downedRoot = getBody(downedPlayer)
	if not rescuerRoot or not downedRoot or (rescuerRoot.Position - downedRoot.Position).Magnitude > 14 then
		return
	end

	clearDowned(downedPlayer, session)
	session.deathCause = nil
	session.oxygen = math.max(session.oxygen, session.maxOxygen * SquadConfig.ReviveOxygenFraction)
	session.safeUntil = os.clock() + SAFE_SECONDS
	local _, downedHumanoid = getBody(downedPlayer)
	if downedHumanoid then
		downedHumanoid.Health = math.max(downedHumanoid.Health, downedHumanoid.MaxHealth * REVIVE_HEALTH_FRACTION)
	end
	sendState(downedPlayer, session)
	notifyRemote:FireClient(downedPlayer, `{rescuer.DisplayName} revived you!`)
	notifyRemote:FireClient(rescuer, `You revived {downedPlayer.DisplayName}`)
	services.AnalyticsService.revived(rescuer)
end

local function goDown(player: Player, session: Session, root: BasePart, cause: string)
	session.downed = true
	session.downedUntil = os.clock() + SquadConfig.ReviveWindowSeconds
	session.deathCause = cause
	session.sprinting = false
	root.Anchored = true

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Revive"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = SquadConfig.ReviveHoldSeconds
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(rescuer)
		revive(rescuer, player)
	end)
	session.revivePrompt = prompt

	for _, member in services.SquadService.members(player) do
		if member ~= player then
			notifyRemote:FireClient(
				member,
				`{player.DisplayName} is down! Revive them within {SquadConfig.ReviveWindowSeconds}s`
			)
		end
	end
	sendState(player, session)
end

function DiveService.endDive(player: Player, reason: "extracted" | "died" | "left")
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	player:SetAttribute("Diving", nil)
	clearDowned(player, session)
	services.AnalyticsService.diveEnded(
		player,
		reason,
		os.clock() - session.startedAt,
		session.carriedValue,
		session.deathCause,
		#services.SquadService.members(player)
	)

	local profile = services.PlayerDataService.get(player)
	if profile and reason == "extracted" then
		for _, relic in session.carried do
			table.insert(profile.inventory, relic)
		end
		services.CollectionService.record(player, session.carried)
		profile.stats.extractions += 1
		services.AnalyticsService.onboardingStep(player, "FirstExtraction")
		services.TutorialService.onExtracted(player, #session.carried)
		-- First extraction unlocks the shop. Spawned: a pass check may yield, and this runs in the tick loop.
		task.spawn(services.MonetizationService.sendShopState, player)
		local count = #session.carried
		notifyRemote:FireClient(
			player,
			if count > 0 then `Extracted with {count} relic(s)!` else "Extracted empty-handed"
		)
	elseif profile and reason == "died" then
		profile.stats.deaths += 1
		services.TutorialService.onDied(player)
		notifyRemote:FireClient(player, "You didn't make it. Your loot is where you fell.")
	end

	if reason ~= "left" then
		local lamp = getLamp(player)
		if lamp then
			lamp.Enabled = false
		end
		local _, humanoid = getBody(player)
		if humanoid then
			humanoid.WalkSpeed = SwimConfig.SurfaceWalkSpeed
		end
		if player.Character then
			WeaponArt.remove(player.Character)
		end
		sendState(player, nil)
		services.EconomyService.sendInventory(player)
	end
end

-- Takes a diving player out and records why. With a diving squadmate who could revive them
-- they go down first; otherwise they die. Use instead of setting Health directly.
function DiveService.kill(player: Player, cause: Cause)
	local session = sessions[player]
	local root, humanoid = getBody(player)
	if not session or session.downed or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	if services.SquadService.hasDivingSquadmate(player) then
		goDown(player, session, root, cause)
	else
		session.deathCause = cause
		humanoid.Health = 0
	end
end

-- A creature or clam hurts a diver. Armor Plating applies. Returns true if it landed.
function DiveService.damage(player: Player, amount: number, cause: Cause): boolean
	local session = sessions[player]
	local profile = services.PlayerDataService.get(player)
	local root, humanoid = getBody(player)
	if not session or not profile or not root or not humanoid then
		return false
	end
	if session.downed or os.clock() < session.safeUntil or humanoid.Health <= 0 then
		return false
	end
	local dealt = Arsenal.reduceDamage(profile, ArsenalConfig, amount)
	Remotes.get("CombatEvent"):FireClient(player, { kind = "hurt", position = root.Position, amount = dealt })
	if humanoid.Health <= dealt then
		DiveService.kill(player, cause)
	else
		humanoid.Health -= dealt
	end
	return true
end

-- Whether a creature may go after this diver.
function DiveService.isTargetable(player: Player): boolean
	local session = sessions[player]
	local root = getBody(player)
	return session ~= nil
		and root ~= nil
		and not session.downed
		and os.clock() >= session.safeUntil
		and not services.TutorialService.isSheltered(player, root.Position)
end

-- Drops the heaviest carried relic at the diver's position. Dropping makes noise.
function DiveService.dropHeaviest(player: Player)
	local session = sessions[player]
	local root = getBody(player)
	if not session or session.downed or not root or #session.carried == 0 then
		return
	end
	local heaviest = 1
	for i, relic in session.carried do
		if Relics.Defs[relic.relicKey].weight > Relics.Defs[session.carried[heaviest].relicKey].weight then
			heaviest = i
		end
	end
	local relic = table.remove(session.carried, heaviest) :: Types.RelicInstance
	local def = Relics.Defs[relic.relicKey]
	session.weight -= def.weight
	services.RelicService.dropAt(root.Position, { relic })
	services.CreatureService.emitNoise(root.Position, def.noise)
	sendState(player, session)
	services.EconomyService.sendInventory(player)
end

-- Carried relics go back into the world at the player's position for squadmates to recover.
local function dropCarried(player: Player, session: Session)
	local root = getBody(player)
	if root and #session.carried > 0 then
		services.RelicService.dropAt(root.Position, session.carried)
	end
	session.carried = {}
	session.weight = 0
end

local function tick(dt: number)
	local greybox = services.GreyboxService
	for _, player in Players:GetPlayers() do
		local root, humanoid = getBody(player)
		if not root or not humanoid or humanoid.Health <= 0 then
			continue
		end

		local session = sessions[player]
		if not session then
			if root.Position.Y < greybox.DiveStartY then
				startDive(player)
			end
			continue
		end

		if session.downed then
			if os.clock() >= session.downedUntil then
				-- Nobody came. Unfreeze first so dropped loot lands where the body is.
				clearDowned(player, session)
				humanoid.Health = 0
			else
				sendState(player, session)
			end
			continue
		end

		if root.Position.Y > greybox.ExtractAboveY then
			if greybox.nearExit(root.Position) then
				DiveService.endDive(player, "extracted")
			else
				-- The only ways up are the shafts. Anyone surfacing elsewhere went through a wall.
				services.AntiCheatService.report(player, "teleport", "surfaced away from a shaft")
				services.AntiCheatService.expectTeleport(player);
				(player.Character :: Model):PivotTo(CFrame.new(greybox.DiveEntry))
			end
			continue
		end

		local load = loadOf(session)
		session.oxygen = OxygenMath.step(services.CurrentsService.oxygen(), session.oxygen, dt, session.sprinting, load)
		humanoid.WalkSpeed =
			SwimMath.speed(SwimConfig, session.baseSpeed * session.speedMultiplier, session.sprinting, load)
		if session.sprinting then
			services.CreatureService.emitNoise(root.Position, SwimConfig.SprintNoiseRadius)
		end
		if session.oxygen <= 0 then
			local profile = services.PlayerDataService.get(player)
			local refill = profile and Arsenal.value(profile, ArsenalConfig, "SecondWind")
			if refill and not session.secondWindUsed then
				session.secondWindUsed = true
				session.oxygen = session.maxOxygen * refill / 100
				notifyRemote:FireClient(player, `Second Wind! Your tank is back to {refill}%`)
			else
				DiveService.kill(player, "oxygen")
			end
		end
		sendState(player, session)
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Connect(function()
		local session = sessions[player]
		if session then
			dropCarried(player, session)
			DiveService.endDive(player, "died")
		end
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function DiveService.init(allServices: any)
	services = allServices
end

function DiveService.start()
	local greybox = services.GreyboxService

	local allowStartDive = RateLimiter.new(1, 2)
	Remotes.get("StartDive").OnServerEvent:Connect(function(player)
		if not allowStartDive(player) or sessions[player] then
			return
		end
		local root, humanoid = getBody(player)
		if root and humanoid and humanoid.Health > 0 and root.Position.Y > greybox.DiveStartY then
			local character = player.Character :: Model
			services.AntiCheatService.expectTeleport(player)
			character:PivotTo(CFrame.new(greybox.DiveEntry))
		end
	end)

	local allowSprint = RateLimiter.new(10, 10)
	Remotes.get("SetSprint").OnServerEvent:Connect(function(player, sprinting)
		if not allowSprint(player) or typeof(sprinting) ~= "boolean" then
			return
		end
		local session = sessions[player]
		if session then
			session.sprinting = sprinting
		end
	end)

	local allowDrop = RateLimiter.new(3, 3)
	Remotes.get("DropRelic").OnServerEvent:Connect(function(player)
		if allowDrop(player) then
			DiveService.dropHeaviest(player)
		end
	end)

	local allowLamp = RateLimiter.new(5, 5)
	Remotes.get("SetLamp").OnServerEvent:Connect(function(player, on)
		if not allowLamp(player) or typeof(on) ~= "boolean" then
			return
		end
		local session = sessions[player]
		if session then
			setLamp(player, session, on)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			dropCarried(player, session)
			DiveService.endDive(player, "left")
		end
	end)

	while true do
		tick(task.wait(TICK_SECONDS))
	end
end

return DiveService
