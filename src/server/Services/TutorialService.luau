--!strict
-- First-time user experience (doc/01 §4). New players dive down the main shaft like everyone
-- else and find 3 glowing relics in the room below that only they can see and take, then climb
-- out to sell, visit the shop, see their base and learn about squads. Creatures leave them alone in
-- that first room until they're through.
-- Step rules live in Logic/Tutorial.luau (unit-tested); progress saves in profile.tutorial.
--
-- Players who have already extracted skip it. In Studio, set a boolean attribute
-- ForceTutorial = true on Workspace to replay it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local TutorialConfig = require(Shared.Config.Tutorial)
local Tutorial = require(Shared.Logic.Tutorial)
local Remotes = require(Shared.Net.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

-- The steps that happen on the first dive.
local DIVE_STEPS = { dive = true, relics = true, escape = true }

local TutorialService = {}

local services: any
local relicsTaken: { [Player]: number } = {}
local stateRemote = Remotes.get("TutorialState")
local notifyRemote = Remotes.get("Notify")

local function stepOf(player: Player): string?
	local profile = services.PlayerDataService.get(player)
	return profile and profile.tutorial.step
end

local function sendState(player: Player)
	local step = stepOf(player)
	if step then
		stateRemote:FireClient(player, step, relicsTaken[player] or 0)
	end
end

local function spawnTutorialRelics(player: Player)
	services.RelicService.removeOwnedBy(player.UserId)
	relicsTaken[player] = 0
	for i, relicKey in TutorialConfig.RelicKeys do
		local spot = services.GreyboxService.TutorialSpots[i]
		services.RelicService.spawnOwned(relicKey, TutorialConfig.Mutation, spot, player.UserId)
	end
end

local function advance(player: Player, event: Tutorial.Event, value: number?)
	local profile = services.PlayerDataService.get(player)
	if not profile then
		return
	end
	local before = profile.tutorial.step
	local after = Tutorial.next(before, event, value, TutorialConfig.RelicCount)
	if after == before then
		sendState(player)
		return
	end
	profile.tutorial.step = after

	if after == "relics" then
		spawnTutorialRelics(player)
	elseif after == "sell" then
		services.RelicService.removeOwnedBy(player.UserId)
	elseif after == "squad" then
		task.delay(TutorialConfig.SquadTipSeconds, function()
			if player.Parent == Players then
				advance(player, "squadTip")
			end
		end)
	elseif after == "done" then
		services.RelicService.removeOwnedBy(player.UserId)
		if event ~= "skip" then
			notifyRemote:FireClient(player, "You're ready. Good luck down there, diver.")
		end
	end
	sendState(player)
end

-- Hooks called by other services ------------------------------------------------------------

-- Whether creatures should leave this diver alone: on their first dive, in the first room.
-- (Only there, so nobody can roam the zone untouched by never finishing the tutorial.)
function TutorialService.isSheltered(player: Player, position: Vector3): boolean
	local step = stepOf(player)
	return step ~= nil and DIVE_STEPS[step] == true and services.GreyboxService.roomAt(position) == "0,0"
end

function TutorialService.onDiveStarted(player: Player)
	local step = stepOf(player)
	if step == "dive" then
		advance(player, "diveStarted")
	elseif (step == "relics" or step == "escape") and not relicsTaken[player] then
		spawnTutorialRelics(player) -- rejoined mid-tutorial
		sendState(player)
	end
end

function TutorialService.onTutorialRelicTaken(player: Player)
	relicsTaken[player] = (relicsTaken[player] or 0) + 1
	advance(player, "relicTaken", relicsTaken[player])
end

function TutorialService.onExtracted(player: Player, carried: number)
	local step = stepOf(player)
	if step == "relics" or step == "escape" then
		-- A bag of seashells alone doesn't count: it wouldn't pay for the upgrade that comes next.
		local found = (relicsTaken[player] or 0) > 0
		relicsTaken[player] = nil
		advance(player, "extracted", if found then carried else 0)
	end
end

-- Died mid-tutorial: the next dive gets a fresh set of relics.
function TutorialService.onDied(player: Player)
	local step = stepOf(player)
	if step == "relics" or step == "escape" then
		relicsTaken[player] = nil
		services.RelicService.removeOwnedBy(player.UserId)
		if step == "escape" then
			local profile = services.PlayerDataService.get(player)
			if profile then
				profile.tutorial.step = "relics"
			end
		end
	end
end

function TutorialService.onSold(player: Player)
	advance(player, "sold")
end

function TutorialService.onUpgraded(player: Player)
	advance(player, "upgraded")
end

-- Lifecycle -----------------------------------------------------------------------------------

local function onProfileLoaded(player: Player, profile: any)
	local forced = RunService:IsStudio() and Workspace:GetAttribute("ForceTutorial") == true
	if forced then
		profile.tutorial.step = "dive"
	elseif profile.tutorial.step == "" then
		profile.tutorial.step = Tutorial.initialStep(profile.stats.extractions)
	end
	sendState(player)
end

function TutorialService.init(allServices: any)
	services = allServices
	services.PlayerDataService.onProfileLoaded(onProfileLoaded)
end

function TutorialService.start()
	local allowSkip = RateLimiter.new(1, 2)
	Remotes.get("TutorialSkip").OnServerEvent:Connect(function(player)
		if allowSkip(player) then
			advance(player, "skip")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		relicsTaken[player] = nil
		services.RelicService.removeOwnedBy(player.UserId)
	end)

	-- The base step completes by walking onto your plot.
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			if stepOf(player) ~= "base" then
				continue
			end
			if services.BaseService.isWaitingForPlot(player) then
				advance(player, "reachedBase") -- server full of bases: don't leave them stuck
				continue
			end
			local center = services.BaseService.plotCenter(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if center and root and (root.Position - center).Magnitude <= TutorialConfig.BaseReachDistance then
				advance(player, "reachedBase")
			end
		end
	end
end

return TutorialService
