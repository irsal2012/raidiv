--!strict
-- Fighting back. The client sends only which way it is aiming. The server knows which weapon
-- the player owns and has equipped, when they last swung, where they are and where every
-- creature is, so reach, damage, cooldowns and targets can't be faked (rules in Logic/Combat,
-- unit-tested). Kills, drops and respawns are CreatureService's job.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArsenalConfig = require(Shared.Config.Arsenal)
local Types = require(Shared.Types)
local Arsenal = require(Shared.Logic.Arsenal)
local Combat = require(Shared.Logic.Combat)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local EFFECT_RANGE = 120 -- divers this close see the hit

local CombatService = {}

local services: any
local lastAttack: { [Player]: number } = {}
local stunReadyAt: { [Player]: number } = {}

-- Tells every diver near `event.position` about a hit, kill or stun, so fights look the same
-- to everyone in them.
function CombatService.broadcast(event: Types.CombatEvent)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if
			root
			and services.DiveService.getSession(player)
			and (root.Position - event.position).Magnitude <= EFFECT_RANGE
		then
			Remotes.get("CombatEvent"):FireClient(player, event)
		end
	end
end

-- A usable unit vector, or nil if the client sent anything else.
local function readAim(aim: any): Vector3?
	if typeof(aim) ~= "Vector3" then
		return nil
	end
	local size = aim.Magnitude
	if size ~= size or size < 0.5 or size > 2 then
		return nil
	end
	return aim.Unit
end

-- The diver's position if they are in a state to fight.
local function fighter(player: Player): Vector3?
	local session = services.DiveService.getSession(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not session or session.downed or not root or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return root.Position
end

function CombatService.init(allServices: any)
	services = allServices
end

function CombatService.start()
	local allowAttack = RateLimiter.new(6, 6)
	Remotes.get("Attack").OnServerEvent:Connect(function(player, rawAim)
		local aim = readAim(rawAim)
		local profile = services.PlayerDataService.get(player)
		local origin = fighter(player)
		if not allowAttack(player) or not aim or not profile or not origin then
			return
		end
		local weapon = Arsenal.equippedWeapon(profile, ArsenalConfig)
		if not weapon then
			return -- unarmed: weapons have to be bought first
		end
		local now = os.clock()
		if not Combat.ready(lastAttack[player], now, weapon.cooldown, ArsenalConfig.CooldownSlack) then
			return
		end
		lastAttack[player] = now
		local target =
			services.CreatureService.findTarget(origin, aim, weapon.range + ArsenalConfig.RangeSlack, weapon.minDot)
		if target then
			services.CreatureService.hurt(target, player, weapon.damage)
		end
	end)

	local allowStun = RateLimiter.new(3, 3)
	Remotes.get("FireStun").OnServerEvent:Connect(function(player, rawAim)
		local aim = readAim(rawAim)
		local profile = services.PlayerDataService.get(player)
		local origin = fighter(player)
		if not allowStun(player) or not aim or not profile or not origin then
			return
		end
		local recharge = Arsenal.value(profile, ArsenalConfig, "StunGun")
		if not recharge then
			Remotes.get("Notify"):FireClient(player, "Buy the Stun Gun at the power-up bench first")
			return
		end
		local now = os.clock()
		if now < (stunReadyAt[player] or 0) then
			return
		end
		local target =
			services.CreatureService.findTarget(origin, aim, ArsenalConfig.StunRange, ArsenalConfig.StunMinDot)
		if not target then
			Remotes.get("Notify"):FireClient(player, "No creature in your sights") -- no charge spent
			return
		end
		stunReadyAt[player] = now + recharge
		services.CreatureService.stun(target, origin)
		Remotes.get("StunCooldown"):FireClient(player, recharge)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastAttack[player] = nil
		stunReadyAt[player] = nil
	end)
end

return CombatService
