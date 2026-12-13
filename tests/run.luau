--!strict
-- Lune test runner for pure shared logic: `lune run tests/run`
-- Only modules with no Roblox APIs and no instance-based requires can be tested here.

local process = require("@lune/process")

local Relics = require("../src/shared/Config/Relics")
local Gear = require("../src/shared/Config/Gear")
local BackpackConfig = require("../src/shared/Config/Backpack")
local Backpack = require("../src/shared/Logic/Backpack")
local RestartNotice = require("../src/shared/Logic/RestartNotice")
local Migrations = require("../src/shared/Logic/Migrations")
local FloorLoot = require("../src/shared/Logic/FloorLoot")
local ZoneLoot = require("../src/shared/Config/Zone")
local Oxygen = require("../src/shared/Config/Oxygen")
local Swim = require("../src/shared/Config/Swim")
local Creatures = require("../src/shared/Config/Creatures")
local Loot = require("../src/shared/Logic/Loot")
local OxygenMath = require("../src/shared/Logic/OxygenMath")
local SwimMath = require("../src/shared/Logic/SwimMath")
local Upgrade = require("../src/shared/Logic/Upgrade")
local Squads = require("../src/shared/Logic/Squads")
local ZoneLayout = require("../src/shared/Logic/ZoneLayout")
local Currents = require("../src/shared/Logic/Currents")
local CurrentsList = require("../src/shared/Config/Currents")
local Collection = require("../src/shared/Logic/Collection")
local CollectionMilestones = require("../src/shared/Config/Collection")
local Tutorial = require("../src/shared/Logic/Tutorial")
local TutorialConfig = require("../src/shared/Config/Tutorial")
local Store = require("../src/shared/Logic/Store")
local CosmeticsCatalog = require("../src/shared/Config/Cosmetics")
local Format = require("../src/shared/Logic/Format")
local BaseConfig = require("../src/shared/Config/Base")
local HubConfig = require("../src/shared/Config/Hub")
local MonetizationConfig = require("../src/shared/Config/Monetization")
local Movement = require("../src/shared/Logic/Movement")
local AntiCheatConfig = require("../src/shared/Config/AntiCheat")
local ArsenalConfig = require("../src/shared/Config/Arsenal")
local Clams = require("../src/shared/Config/Clams")
local Arsenal = require("../src/shared/Logic/Arsenal")
local BaseVault = require("../src/shared/Logic/BaseVault")
local Combat = require("../src/shared/Logic/Combat")
local PlotLayout = require("../src/shared/Logic/PlotLayout")
local Sale = require("../src/shared/Logic/Sale")

local passed, failed = 0, 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL {name}\n  {err}`)
	end
end

local function expectEq(actual: any, expected: any)
	if actual ~= expected then
		error(`expected {expected}, got {actual}`, 2)
	end
end

local function expectNear(actual: number, expected: number)
	if math.abs(actual - expected) > 1e-9 then
		error(`expected ~{expected}, got {actual}`, 2)
	end
end

-- Deterministic rng for tests (LCG), returns floats in [0, 1).
local function seeded(seed: number): () -> number
	local state = seed
	return function()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

local function fixed(...: number): () -> number
	local values = { ... }
	local i = 0
	return function()
		i += 1
		return values[i]
	end
end

test("room keys treat -0 as 0", function()
	assert(ZoneLayout.key(math.round(-0.2), math.round(-0.4)) == "0,0")
end)

test("weightedPick hits first and last buckets at the extremes", function()
	expectEq(Loot.weightedPick(Relics.RarityOrder, Relics.RaritySpawnWeights, fixed(0)), "Common")
	expectEq(Loot.weightedPick(Relics.RarityOrder, Relics.RaritySpawnWeights, fixed(0.99999)), "Mythic")
end)

test("rarity distribution roughly matches spawn weights", function()
	local rng = seeded(42)
	local counts: { [string]: number } = {}
	local n = 100000
	for _ = 1, n do
		local r = Loot.weightedPick(Relics.RarityOrder, Relics.RaritySpawnWeights, rng)
		counts[r] = (counts[r] or 0) + 1
	end
	local common = counts.Common / n
	assert(common > 0.58 and common < 0.62, `Common share {common} outside 0.58-0.62`)
end)

test("rollMutation respects MutationChance", function()
	expectEq(Loot.rollMutation(Relics, fixed(Relics.MutationChance)), nil)
	expectEq(Loot.rollMutation(Relics, fixed(0, 0)), "Glowing")
end)

test("rollRelic is deterministic for a seed", function()
	local a = { Loot.rollRelic(Relics, seeded(7)) }
	local b = { Loot.rollRelic(Relics, seeded(7)) }
	expectEq(a[1], b[1])
	expectEq(a[2], b[2])
end)

test("every rarity tier has at least one relic", function()
	for _, rarity in Relics.RarityOrder do
		local found = false
		for _, def in Relics.Defs do
			if def.rarity == rarity then
				found = true
			end
		end
		assert(found, `no relic with rarity {rarity}`)
	end
end)

test("sellValue applies mutation multiplier", function()
	expectEq(Loot.sellValue(Relics, "RustyCompass", nil), 15)
	expectEq(Loot.sellValue(Relics, "RustyCompass", "Gilded"), 45)
end)

test("gear tracks have 5 increasing levels", function()
	for key, track in Gear.Tracks do
		expectEq(#track.values, Gear.MaxLevel)
		expectEq(#track.costs, Gear.MaxLevel)
		for i = 2, Gear.MaxLevel do
			assert(track.values[i] > track.values[i - 1], `{key} values not increasing at {i}`)
			assert(track.costs[i] > track.costs[i - 1], `{key} costs not increasing at {i}`)
		end
	end
end)

test("nextCost is nil at max level", function()
	expectEq(Gear.nextCost("tank", Gear.MaxLevel), nil)
	expectEq(Gear.nextCost("tank", 1), 250)
	expectEq(Gear.nextCost("sonar", 0), 400)
end)

test("sprinting with a load drains faster and never goes negative", function()
	local idle = OxygenMath.drainPerSecond(Oxygen, false, 0)
	local loaded = OxygenMath.drainPerSecond(Oxygen, true, 1)
	assert(loaded > idle, "loaded sprint should drain faster")
	expectEq(OxygenMath.step(Oxygen, 1, 100, true, 1), 0)
end)

test("air runs out a little faster than it used to, but a starter tank still lasts a good dive", function()
	local tank = Gear.valueAt("tank", 1) :: number
	local idle = tank / OxygenMath.drainPerSecond(Oxygen, false, 0)
	assert(idle < 180 and idle > 150, `a starter tank lasts {idle} s idle`)
	local worst = tank / OxygenMath.drainPerSecond(Oxygen, true, 1)
	assert(worst > 60, `and {worst} s sprinting fully loaded`)
end)

test("swim speed drops with load and rises with sprint", function()
	expectEq(SwimMath.speed(Swim, 16, false, 0), 16)
	expectNear(SwimMath.speed(Swim, 16, false, 1), 16 * Swim.FullBagSpeedFactor)
	expectNear(SwimMath.speed(Swim, 16, true, 0), 16 * Swim.SprintMultiplier)
	expectNear(SwimMath.speed(Swim, 16, false, 5), 16 * Swim.FullBagSpeedFactor) -- clamped
end)

test("a starter diver can swim away from every jellyfish, but a full bag can't", function()
	local baseSpeed = Gear.valueAt("fins", 1) :: number
	for _, kind in { "Stinger", "Drifter" } do
		local chase = (Creatures :: any)[kind].chaseSpeed
		assert(SwimMath.speed(Swim, baseSpeed, false, 0) > chase, `{kind} outruns an unloaded swimmer`)
		assert(SwimMath.speed(Swim, baseSpeed, false, 1) < chase, `{kind} can't catch a full bag`)
		-- Room to get away: a starter diver opens the gap by at least 3 studs every second.
		assert(baseSpeed - chase >= 3, `{kind} is too fast to escape fairly`)
	end
	expectEq(Creatures.StingerCount, 1) -- with the one Drifter: two jellyfish
end)

test("the Warden catches a full-bag diver but not an unloaded one", function()
	local baseSpeed = Gear.valueAt("fins", 1) :: number
	local warden = Creatures.Warden.chaseSpeed
	assert(SwimMath.speed(Swim, baseSpeed, false, 0) > warden, "unloaded swim should outrun the Warden")
	assert(SwimMath.speed(Swim, baseSpeed, true, 1) < warden, "full-bag sprint should not outrun the Warden")
	-- At the top fins level a full bag must still be a liability.
	local topSpeed = Gear.valueAt("fins", Gear.MaxLevel) :: number
	assert(SwimMath.speed(Swim, topSpeed, false, 1) < warden, "maxed fins, full bag, no sprint")
end)

test("lamp range fits SpotLight's 60-stud cap", function()
	for _, range in Gear.Tracks.lamp.values do
		assert(range <= 60, `lamp range {range} exceeds 60`)
	end
end)

test("upgrade check covers ok, broke, maxed and unknown tracks", function()
	local levels = { tank = 1, fins = 1, lamp = 1, sonar = 0, suit = 1 }
	local result, cost = Upgrade.check(Gear, levels, 250, "tank")
	expectEq(result, "ok")
	expectEq(cost, 250)
	result, cost = Upgrade.check(Gear, levels, 249, "tank")
	expectEq(result, "not_enough_coins")
	expectEq(cost, 250)
	expectEq((Upgrade.check(Gear, { tank = Gear.MaxLevel }, 1e9, "tank")), "max_level")
	-- Sonar starts unowned (level 0) and costs its first rung; the suit isn't sold yet.
	expectEq((Upgrade.check(Gear, levels, 400, "sonar")), "ok")
	expectEq((Upgrade.check(Gear, levels, 1e9, "suit")), "unknown_track")
	expectEq((Upgrade.check(Gear, levels, 1e9, "rocketboots")), "unknown_track")
end)

test("every shop track has a unit and a full cost ladder", function()
	for _, key in Gear.Shop do
		local track = Gear.Tracks[key]
		assert(track.unit ~= "", `{key} has no unit`)
		expectEq(#track.costs, Gear.MaxLevel)
	end
end)

test("squad invite and accept forms a squad led by the inviter", function()
	local state = Squads.new(4, 60)
	expectEq(Squads.invite(state, 1, 2, 0), "ok")
	expectEq(Squads.accept(state, 2, 1, 10), "ok")
	local members = Squads.members(state, 2)
	expectEq(#members, 2)
	expectEq(members[1], 1)
	assert(Squads.areSquadmates(state, 1, 2), "should be squadmates")
	expectEq(Squads.invite(state, 1, 2, 20), "already_squadmates")
end)

test("squad invites reject self, expire, and can't be reused", function()
	local state = Squads.new(4, 60)
	expectEq(Squads.invite(state, 1, 1, 0), "self")
	Squads.invite(state, 1, 2, 0)
	expectEq(Squads.accept(state, 2, 1, 61), "no_invite")
	Squads.invite(state, 1, 3, 0)
	expectEq(Squads.accept(state, 3, 1, 1), "ok")
	Squads.leave(state, 3)
	expectEq(Squads.accept(state, 3, 1, 2), "no_invite")
end)

test("squads cap at max size", function()
	local state = Squads.new(2, 60)
	Squads.invite(state, 1, 2, 0)
	Squads.accept(state, 2, 1, 0)
	expectEq(Squads.invite(state, 1, 3, 0), "full")
end)

test("leaving dissolves a two-person squad; accepting switches squads", function()
	local state = Squads.new(4, 60)
	Squads.invite(state, 1, 2, 0)
	Squads.accept(state, 2, 1, 0)
	Squads.leave(state, 1)
	expectEq(#Squads.members(state, 2), 1)
	assert(not Squads.areSquadmates(state, 1, 2), "squad should be dissolved")

	Squads.invite(state, 1, 2, 0)
	Squads.accept(state, 2, 1, 0)
	Squads.invite(state, 3, 2, 0)
	expectEq(Squads.accept(state, 2, 3, 0), "ok")
	assert(Squads.areSquadmates(state, 2, 3), "2 should have joined 3")
	expectEq(#Squads.members(state, 1), 1)
end)

test("removing a player clears their invites both ways", function()
	local state = Squads.new(4, 60)
	Squads.invite(state, 1, 2, 0)
	Squads.invite(state, 2, 3, 0)
	Squads.removePlayer(state, 2)
	expectEq(Squads.accept(state, 3, 2, 0), "no_invite")
	expectEq(state.invites[2], nil)
end)

local LAYOUT_PARAMS = { roomCount = 10, extraDoors = 2, minCoord = -3, maxCoord = 3 }

test("zone layouts are deterministic per seed and differ across seeds", function()
	local a = ZoneLayout.generate(LAYOUT_PARAMS, seeded(1))
	local b = ZoneLayout.generate(LAYOUT_PARAMS, seeded(1))
	local c = ZoneLayout.generate(LAYOUT_PARAMS, seeded(2))
	expectEq(table.concat(a.order, ";"), table.concat(b.order, ";"))
	assert(table.concat(a.order, ";") ~= table.concat(c.order, ";"), "different seeds should differ")
end)

test("zone layouts are valid for many seeds", function()
	for seed = 1, 200 do
		local layout = ZoneLayout.generate(LAYOUT_PARAMS, seeded(seed))
		expectEq(#layout.order, LAYOUT_PARAMS.roomCount)
		expectEq(layout.start, "0,0")
		assert(layout.deepest ~= layout.start, `seed {seed}: deepest is the start room`)
		for key, room in layout.rooms do
			assert(room.x >= -3 and room.x <= 3 and room.z >= -3 and room.z <= 3, `seed {seed}: {key} out of bounds`)
			-- Every room except the start is reachable (BFS gave it a depth).
			assert(key == layout.start or room.depth > 0, `seed {seed}: {key} unreachable`)
			expectEq(room.deadEnd, key ~= layout.start and #layout.neighbors[key] == 1)
		end
		for _, edge in layout.edges do
			local a, b = layout.rooms[edge[1]], layout.rooms[edge[2]]
			expectEq(math.abs(a.x - b.x) + math.abs(a.z - b.z), 1) -- doors only between adjacent cells
		end
		-- A tree has roomCount - 1 doors; loops add up to extraDoors more.
		local doors = #layout.edges
		assert(doors >= 9 and doors <= 11, `seed {seed}: {doors} doors`)
	end
end)

test("daily current rotates with the seed and handles negative seeds", function()
	expectEq(Currents.forSeed(CurrentsList, 0).id, CurrentsList[1].id)
	expectEq(Currents.forSeed(CurrentsList, 1).id, CurrentsList[2].id)
	expectEq(Currents.forSeed(CurrentsList, #CurrentsList).id, CurrentsList[1].id)
	assert(Currents.forSeed(CurrentsList, -3) ~= nil, "negative seed should still pick a current")
end)

test("currents modify copies of configs, not the originals", function()
	local rich = CurrentsList[1]
	local modified = Currents.relics(Relics, rich)
	expectEq(modified.RaritySpawnWeights.Rare, Relics.RaritySpawnWeights.Rare * 2)
	expectEq(modified.RaritySpawnWeights.Common, Relics.RaritySpawnWeights.Common)
	expectEq(modified.MutationChance, Relics.MutationChance)
	expectEq(modified.Defs, Relics.Defs)

	local glowing = CurrentsList[2]
	expectNear(Currents.relics(Relics, glowing).MutationChance, Relics.MutationChance * 3)
	expectNear(Currents.oxygen(Oxygen, CurrentsList[3]).BaseDrainPerSecond, Oxygen.BaseDrainPerSecond * 0.85)
	expectEq(Currents.oxygen(Oxygen, rich).BaseDrainPerSecond, Oxygen.BaseDrainPerSecond)
	-- Loot rolls still work on a modified config.
	local key = Loot.rollRelic(modified, seeded(3))
	assert(key ~= nil, "roll on modified config")
end)

test("every current has a name, description and at least one effect", function()
	for _, current in CurrentsList do
		assert(current.name ~= "" and current.description ~= "", `{current.id} missing text`)
		local effects = (current.rarityMultipliers and 1 or 0)
			+ (current.mutationMultiplier and 1 or 0)
			+ (current.oxygenDrainMultiplier and 1 or 0)
			+ (current.hearingMultiplier and 1 or 0)
			+ (current.sellMultiplier and 1 or 0)
		assert(effects >= 1, `{current.id} has no effect`)
	end
end)

test("collection records base and mutated finds once", function()
	local book = {}
	local added = Collection.record(book, {
		{ relicKey = "BrassBell" },
		{ relicKey = "BrassBell", mutation = "Gilded" },
		{ relicKey = "BrassBell" },
	})
	expectEq(table.concat(added, ","), "BrassBell,BrassBell#Gilded")
	expectEq(#Collection.record(book, { { relicKey = "BrassBell", mutation = "Gilded" } }), 0)
	local found, total, mutations = Collection.progress(Relics, book)
	expectEq(found, 1)
	local defs = 0
	for _ in Relics.Defs do
		defs += 1
	end
	expectEq(total, defs)
	expectEq(mutations, 1)
end)

test("collection milestones pay once and in order", function()
	local claimed = {}
	local reached = Collection.newMilestones(CollectionMilestones, 1, 7, 1, claimed)
	expectEq(#reached, 1)
	expectEq(reached[1].id, "firstMutation")
	claimed.firstMutation = true
	expectEq(#Collection.newMilestones(CollectionMilestones, 3, 7, 1, claimed), 0) -- 3/7 < half
	reached = Collection.newMilestones(CollectionMilestones, 7, 7, 1, claimed)
	expectEq(#reached, 2)
	expectEq(reached[1].id, "half")
	expectEq(reached[2].id, "complete")
end)

test("tutorial walks the happy path in order", function()
	local n = TutorialConfig.RelicCount
	local step = Tutorial.initialStep(0)
	expectEq(step, "dive")
	step = Tutorial.next(step, "diveStarted", nil, n)
	expectEq(step, "relics")
	step = Tutorial.next(step, "relicTaken", 2, n)
	expectEq(step, "relics")
	step = Tutorial.next(step, "relicTaken", 3, n)
	expectEq(step, "escape")
	step = Tutorial.next(step, "extracted", 3, n)
	expectEq(step, "sell")
	for _, pair in { { "sold", "upgrade" }, { "upgraded", "base" }, { "reachedBase", "squad" }, { "squadTip", "done" } } do
		step = Tutorial.next(step, pair[1] :: any, nil, n)
		expectEq(step, pair[2])
	end
	-- Every step the machine reaches is a configured step.
	expectEq(TutorialConfig.Steps[#TutorialConfig.Steps], "done")
end)

test("tutorial ignores out-of-order events, handles empty extraction and skip", function()
	local n = TutorialConfig.RelicCount
	expectEq(Tutorial.next("dive", "sold", nil, n), "dive")
	expectEq(Tutorial.next("escape", "extracted", 0, n), "relics")
	expectEq(Tutorial.next("relics", "extracted", 1, n), "sell")
	expectEq(Tutorial.next("upgrade", "skip", nil, n), "done")
	expectEq(Tutorial.next("done", "diveStarted", nil, n), "done")
	expectEq(Tutorial.initialStep(4), "done")
	for _, step in TutorialConfig.Steps do
		assert(step == "done" or TutorialConfig.Text[step], `step {step} has no banner text`)
	end
end)

local function storeProfile(): any
	return {
		coins = 0,
		purchases = {},
		cosmetics = { owned = {}, equipped = {} },
		vipLastClaimDay = 0,
		weapons = { owned = {}, equipped = "" },
		backpack = 10,
	}
end

local TEST_PRODUCTS: { any } = {
	{ key = "A", id = 111, kind = "coins", coins = 100 },
	{ key = "B", id = 0, kind = "coins", coins = 999 },
	{ key = "C", id = 222, kind = "weapon", item = "Cutlass" },
	{ key = "D", id = 333, kind = "backpack", slots = 25 },
}
local function receipt(data: any, purchaseId: string, productId: number): (string, any?, number)
	return Store.applyReceipt(data, purchaseId, productId, TEST_PRODUCTS, function()
		return 777
	end)
end

test("receipts grant once, ignore duplicates, unknown and not-yet-created products", function()
	local data = storeProfile()
	local outcome, product, coins = receipt(data, "p1", 111)
	expectEq(outcome, "granted")
	expectEq(product.key, "A")
	expectEq(coins, 100)
	-- Roblox retries the same receipt: nothing more is granted.
	outcome, product, coins = receipt(data, "p1", 111)
	expectEq(outcome, "duplicate")
	expectEq(product, nil)
	expectEq(coins, 0)
	-- Product id 0 means "not created yet" and must never match.
	expectEq((receipt(data, "p2", 0)), "unknown_product")
	expectEq((receipt(data, "p3", 999)), "unknown_product")
	expectEq(data.purchases.p2, nil)
	-- The same pack can be bought again.
	expectEq((receipt(data, "p4", 111)), "granted")
end)

test("Robux unlocks the same weapon and backpack, for good, and never takes money for nothing", function()
	local data = storeProfile()
	expectEq((receipt(data, "w1", 222)), "granted")
	expectEq((Arsenal.equippedWeapon(data, ArsenalConfig) :: any).id, "Cutlass")
	data.coins = 1e6
	expectEq((Arsenal.buyWeapon(data, ArsenalConfig, "Cutlass")), "owned")
	-- Paid twice (e.g. bought with Coins while Roblox's prompt was open): its Coin price instead.
	local outcome, _, coins = receipt(data, "w2", 222)
	expectEq(outcome, "already_owned")
	expectEq(coins, 777)
	expectEq((receipt(data, "w2", 222)), "duplicate")

	expectEq((receipt(data, "b1", 333)), "granted")
	expectEq(data.backpack, 25)
	data.backpack = 100
	expectEq((receipt(data, "b2", 333)), "already_owned")
	expectEq(data.backpack, 100) -- never shrinks
end)

test("backpacks: buy once, keep forever, never downgrade", function()
	local data: any = { coins = 1000 }
	expectEq(Backpack.capacity(data, BackpackConfig), 10)
	expectEq((Backpack.buy(data, BackpackConfig, 10)), "unknown")
	expectEq((Backpack.buy(data, BackpackConfig, 1e9)), "unknown")
	expectEq((Backpack.buy(data, BackpackConfig, 0 / 0)), "unknown")
	expectEq((Backpack.buy(data, BackpackConfig, 100)), "not_enough_coins")
	local result, cost = Backpack.buy(data, BackpackConfig, 15)
	expectEq(result, "ok")
	expectEq(cost, 400)
	expectEq(Backpack.capacity(data, BackpackConfig), 15)
	expectEq((Backpack.buy(data, BackpackConfig, 15)), "owned")
	data.coins = 1e6
	expectEq((Backpack.buy(data, BackpackConfig, 30)), "ok") -- sizes can be skipped
	expectEq((Backpack.buy(data, BackpackConfig, 25)), "owned") -- and the smaller one isn't sold again
	expectEq(Backpack.capacity(data, BackpackConfig), 30)
	-- Sizes and prices as designed: 25 -> 30 is a small step, 100 a huge one.
	local slots, prices = {}, {}
	for i, tier in BackpackConfig.Tiers do
		slots[i], prices[i] = tier.slots, tier.price
	end
	expectEq(table.concat(slots, ","), "15,25,30,100")
	assert(prices[2] > prices[1] * 3 and prices[3] < prices[2] * 2 and prices[4] > prices[3] * 10, "price steps")
	expectEq(Backpack.load(BackpackConfig, 0, 10), 0)
	expectEq(Backpack.load(BackpackConfig, 1e4, 10), 1)
	assert(
		Backpack.load(BackpackConfig, 20, 100) < Backpack.load(BackpackConfig, 20, 15),
		"a bigger pack carries easier"
	)
end)

test("old saves: Pearls become Coins and bag levels become backpacks, with nothing lost", function()
	local old: any = { version = 1, coins = 500, pearls = 30, gear = { tank = 2, bag = 5 } }
	Migrations.run(old, BackpackConfig)
	expectEq(old.version, Migrations.Current)
	expectEq(old.coins, 800)
	expectEq(old.pearls, nil)
	expectEq(old.backpack, 30)
	expectEq(old.gear.bag, nil)
	Migrations.run(old, BackpackConfig) -- running again changes nothing
	expectEq(old.coins, 800)
	for level, weight in { 10, 14, 18, 23, 28 } do -- the old capacities
		assert(BackpackConfig.OldBagLevels[level] >= weight, `bag level {level} lost space`)
	end
	expectEq(#BackpackConfig.OldBagLevels, 5)
end)

test("floor loot: commons stay put, taken rares mostly don't come back, treasures are scarce", function()
	local rng = seeded(5)
	local config = ZoneLoot.FloorLoot
	for _ = 1, 200 do
		expectEq(FloorLoot.roll(config, "TreasureChest", "Rare", true, rng), "TreasureChest")
	end
	local same, chests, rolled = 0, 0, {}
	for _ = 1, 20000 do
		same += if FloorLoot.roll(config, "Seashell", "Common", false, rng) == "Seashell" then 1 else 0
		local key = FloorLoot.roll(config, "TreasureChest", "Rare", false, rng)
		chests += if key == "TreasureChest" then 1 else 0
		local rarity = Relics.Defs[key].rarity -- also proves every key exists
		rolled[rarity] = (rolled[rarity] or 0) + 1
	end
	assert(same > 18000, "commons should mostly return as themselves")
	assert(chests < 20000 * 0.35, `chests came back {chests} times in 20000`)
	assert((rolled.Epic or 0) < 200 and (rolled.Legendary or 0) < 60, "treasures should be scarce")
	assert((rolled.Epic or 0) > 0, "but possible")
	expectEq(ZoneLoot.RespawnSeconds, 30)
end)

test("cosmetics: buy, refuse when broke or owned, equip, default fallback", function()
	local data = storeProfile()
	expectEq(Store.equipped(data, CosmeticsCatalog, "lamp").id, "lamp_standard")
	expectEq((Store.buyCosmetic(data, CosmeticsCatalog, "lamp_teal")), "not_enough_coins")
	data.coins = 200
	local outcome, cost = Store.buyCosmetic(data, CosmeticsCatalog, "lamp_teal")
	expectEq(outcome, "ok")
	expectEq(cost, 150)
	expectEq((Store.buyCosmetic(data, CosmeticsCatalog, "lamp_teal")), "owned")
	expectEq((Store.buyCosmetic(data, CosmeticsCatalog, "lamp_standard")), "owned") -- free items
	expectEq(Store.equipCosmetic(data, CosmeticsCatalog, "lamp_violet"), "not_owned")
	expectEq(Store.equipCosmetic(data, CosmeticsCatalog, "lamp_teal"), "ok")
	expectEq(Store.equipped(data, CosmeticsCatalog, "lamp").id, "lamp_teal")
	expectEq((Store.buyCosmetic(data, CosmeticsCatalog, "nope")), "unknown")
end)

test("VIP daily bonus pays once per day", function()
	local data = storeProfile()
	expectEq(Store.claimVipDaily(data, 100, 25), 25)
	expectEq(Store.claimVipDaily(data, 100, 25), 0)
	expectEq(Store.claimVipDaily(data, 101, 25), 25)
end)

test("products: every weapon and backpack has one, keys are unique, bigger packs are better value", function()
	local previousRate, keys, sells = 0, {}, {}
	for _, product: any in MonetizationConfig.Products do
		assert(not keys[product.key], `{product.key} is listed twice`)
		keys[product.key] = true
		assert(product.price > 0, `{product.key} has no price`)
		if product.kind == "coins" then
			local rate = product.coins / product.price
			assert(rate > previousRate, `{product.key} is not better value than the smaller pack`)
			previousRate = rate
		else
			sells[product.item or product.slots] = product.price
		end
	end
	for _, weapon in ArsenalConfig.Weapons do
		assert(sells[weapon.id], `{weapon.id} can't be bought with Robux`)
	end
	local previous = 0
	for _, tier in BackpackConfig.Tiers do
		assert(
			sells[tier.slots] and sells[tier.slots] > previous,
			`{tier.slots} slots: no Robux price, or out of order`
		)
		previous = sells[tier.slots]
	end
	for _, item in CosmeticsCatalog do
		expectEq(#item.color, 3)
	end
end)

test("movement judge allows legit swims, flags speed hacks and teleports", function()
	local function judge(distance: number, dt: number, speed: number)
		return Movement.judge(
			distance,
			dt,
			speed,
			AntiCheatConfig.SpeedTolerance,
			AntiCheatConfig.SlackStuds,
			AntiCheatConfig.FlagrantFactor
		)
	end
	-- Fastest legit mover: max fins, sprinting, empty bag.
	local fastest = SwimMath.speed(Swim, Gear.valueAt("fins", Gear.MaxLevel) :: number, true, 0, 10)
	expectEq(judge(fastest * 0.5, 0.5, fastest), "ok")
	expectEq(judge(0, 0, fastest), "ok")
	-- 2.5x speed hack over half a second.
	expectEq(judge(fastest * 2.5 * 0.5, 0.5, fastest), "suspicious")
	-- A 200-stud teleport.
	expectEq(judge(200, 0.5, fastest), "flagrant")
end)

test("relic set: saved keys kept, rarity tiers never overlap in value", function()
	local count = 0
	for _ in Relics.Defs do
		count += 1
	end
	expectEq(count, 66)
	expectEq(Relics.Defs.JellyHeart.displayName, "Luminous Jelly Soul")
	-- Keys already in players' saves must never disappear.
	for _, key in
		{
			"RustyCompass",
			"CrackedTeacup",
			"BrassBell",
			"HarborLantern",
			"SilverChalice",
			"CaptainsSextant",
			"DrownedCrown",
			"HarborHeart",
		}
	do
		assert(Relics.Defs[key] ~= nil, `saved relic key {key} was removed`)
	end
	for _, key in TutorialConfig.RelicKeys do
		assert(Relics.Defs[key] ~= nil, `tutorial relic {key} missing`)
	end
	local validShapes = { Block = true, Ball = true, Cylinder = true, Wedge = true }
	local low, high = {}, {}
	for key, def in Relics.Defs do
		assert(def.shape == nil or validShapes[def.shape], `{key} has invalid shape`)
		assert(def.weight >= 1 and def.noise > 0 and def.value > 0, `{key} has bad numbers`)
		low[def.rarity] = math.min(low[def.rarity] or math.huge, def.value)
		high[def.rarity] = math.max(high[def.rarity] or 0, def.value)
	end
	for i = 2, #Relics.RarityOrder do
		local lower, upper = Relics.RarityOrder[i - 1], Relics.RarityOrder[i]
		assert(low[upper] > high[lower], `{upper} relics should all be worth more than {lower} ones`)
	end
end)

test("rarer relics glow at least as far, and within a light's range", function()
	local previous = 0
	for _, rarity in Relics.RarityOrder do
		local range = Relics.GlowRange[rarity]
		assert(range ~= nil, `no glow range for {rarity}`)
		assert(range >= previous, `{rarity} glows less than the tier below it`)
		assert(range + Relics.MutationGlowBonus <= 60, `{rarity} glow exceeds PointLight.Range cap`)
		previous = range
	end
end)

test("Format.compact abbreviates without trailing .0", function()
	expectEq(Format.compact(0), "0")
	expectEq(Format.compact(999), "999")
	expectEq(Format.compact(1000), "1K")
	expectEq(Format.compact(1234), "1.2K")
	expectEq(Format.compact(12345), "12.3K")
	expectEq(Format.compact(999950), "1M")
	expectEq(Format.compact(1250000), "1.3M")
	expectEq(Format.compact(2e9), "2B")
end)

test("Format.thousands and Format.coins", function()
	expectEq(Format.thousands(0), "0")
	expectEq(Format.thousands(999), "999")
	expectEq(Format.thousands(4500), "4,500")
	expectEq(Format.thousands(1234567), "1,234,567")
	expectEq(Format.thousands(-250), "-250")
	expectEq(Format.coins(999999), "999,999")
	expectEq(Format.coins(1250000), "1.3M")
end)

test("base plots: 5 at equal distance and spacing, symmetric, none behind the boards", function()
	local spots = PlotLayout.spots(BaseConfig)
	expectEq(#spots, 5)
	local half = BaseConfig.PlotSize / 2
	local function near(a: number, b: number): boolean
		return math.abs(a - b) < 1e-6
	end
	for i, spot in spots do
		assert(near(math.sqrt(spot.x ^ 2 + spot.z ^ 2), BaseConfig.Radius), `plot {i} is at a different distance`)
		-- Mirror image across the north-south line.
		local mirrored = false
		for _, other in spots do
			if near(other.x, -spot.x) and near(other.z, spot.z) then
				mirrored = true
			end
		end
		assert(mirrored, `plot {i} has no mirror image`)
		-- The boards span this much of the north edge. A plot's corner reaches half * sqrt(2).
		local boardsHalf = HubConfig.HowToPlay.x + HubConfig.HowToPlay.width / 2
		assert(
			math.abs(spot.x) - half * 1.42 > boardsHalf or spot.z + half * 1.42 < HubConfig.BoardZ,
			`plot {i} is behind the boards`
		)
		assert(BaseConfig.Radius - half > HubConfig.PlazaHalfX * 1.42, "plots reach the plaza")
		for j, other in spots do
			if i ~= j then
				local gap = math.sqrt((spot.x - other.x) ^ 2 + (spot.z - other.z) ^ 2)
				assert(gap > BaseConfig.PlotSize * 1.42, `plots {i} and {j} overlap`)
			end
		end
	end
	-- Neighbours are all the same distance apart.
	for i = 2, #spots do
		local a, b = spots[i - 1], spots[i]
		assert(near(math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2), BaseConfig.Radius), "uneven spacing")
	end
end)

local function bag(...: string): { any }
	local relics = {}
	for i, key in { ... } do
		table.insert(relics, { id = `id{i}`, relicKey = key })
	end
	return relics
end

local function priceOf(relic: any): number
	return Loot.sellValue(Relics, relic.relicKey, relic.mutation)
end

test("selling removes exactly the chosen relics and pays exactly their prices", function()
	local inventory = bag("RustyCompass", "BlackPearl", "BrassBell", "RustyCompass")
	local selected = Sale.validate(inventory, { "id3", "id1" })
	assert(selected, "valid selection refused")
	local sold, total = Sale.commit(inventory, selected, priceOf)
	expectEq(#sold, 2)
	expectEq(total, Relics.Defs.RustyCompass.value + Relics.Defs.BrassBell.value)
	expectEq(#inventory, 2)
	expectEq(inventory[1].id, "id2") -- the pearl stays
	expectEq(inventory[2].id, "id4") -- and so does the other compass
	-- Replaying the same request finds nothing to sell.
	local again, why = Sale.validate(inventory, { "id3", "id1" })
	expectEq(again, nil)
	expectEq(why, "not_owned")
end)

test("selling refuses anything a tampered client could send, and touches nothing", function()
	local inventory = bag("BlackPearl", "BrassBell")
	local function refuses(ids: any, reason: string)
		local selected, why = Sale.validate(inventory, ids)
		expectEq(selected, nil)
		expectEq(why, reason)
	end
	refuses(nil, "bad_request")
	refuses("id1", "bad_request")
	refuses({}, "empty")
	refuses({ id1 = true }, "empty")
	refuses({ 1 }, "bad_request")
	refuses({ { id = "id1" } }, "bad_request")
	refuses({ "id1", "id1" }, "duplicate")
	refuses({ "id1", "someone-elses" }, "not_owned")
	refuses({ "id1", "id2", "id3" }, "not_owned")
	expectEq(#inventory, 2)
end)

test("a relic id duplicated in a corrupt save pays once", function()
	local inventory = { { id = "a", relicKey = "BlackPearl" }, { id = "a", relicKey = "BlackPearl" } }
	local selected = Sale.validate(inventory, { "a" })
	assert(selected, "refused")
	local _, total = Sale.commit(inventory, selected, priceOf)
	expectEq(total, Relics.Defs.BlackPearl.value)
	expectEq(#inventory, 1)
end)

test("shown prices add up to the payout under a market bonus", function()
	local shown = Sale.unitPrice(15, 1.25) + Sale.unitPrice(45, 1.25)
	expectEq(shown, 18 + 56)
	expectEq(Sale.unitPrice(100, 1.25), 125)
end)

test("rooms never spawn pearls or trophies; those and rarer relics are worth far more", function()
	local rng = seeded(11)
	for _ = 1, 20000 do
		local key = Loot.rollRelic(Relics, rng)
		assert(key, "no relic")
		assert((Relics.Defs[key].source or "zone") == "zone", `{key} spawned in a room`)
	end
	-- Every pearl and trophy beats every ordinary relic below Epic.
	local bestOrdinary = 0
	for _, def in Relics.Defs do
		if not def.source and (def.rarity == "Common" or def.rarity == "Uncommon" or def.rarity == "Rare") then
			bestOrdinary = math.max(bestOrdinary, def.value)
		end
	end
	for key, def in Relics.Defs do
		if def.source == "clam" or def.source == "monster" then
			assert(def.value > bestOrdinary, `{key} is worth less than an ordinary relic`)
		end
	end
	for i = 2, #Relics.RarityOrder do
		local rarer, commoner = Relics.RarityOrder[i], Relics.RarityOrder[i - 1]
		assert(Relics.RaritySpawnWeights[rarer] < Relics.RaritySpawnWeights[commoner], `{rarer} isn't rarer`)
	end
end)

test("every monster drops its own trophy and returns after a minute; clams hold only pearls", function()
	expectEq(Creatures.RespawnSeconds, 60)
	expectEq(Creatures.Drifter.stunSeconds, 10)
	expectEq(Creatures.Stinger.stunSeconds, 10)
	local seen = {}
	for _, kind in { "Stinger", "Drifter", "Lurker", "Warden" } do
		local config = (Creatures :: any)[kind]
		expectEq(Relics.Defs[config.dropRelic].source, "monster")
		assert(not seen[config.dropRelic], "two monsters share a trophy")
		seen[config.dropRelic] = true
	end
	for _, key in Clams.Order do
		expectEq(Relics.Defs[key].source, "clam")
		assert(Clams.Weights[key] > 0, `{key} never appears`)
	end
end)

local function fighterProfile(coins: number): any
	return { coins = coins, weapons = { owned = {}, equipped = "" }, powerUps = {} }
end

test("weapons: buy, refuse when broke, owned or unknown, equip only what's owned", function()
	local data = fighterProfile(1000)
	expectEq(Arsenal.equippedWeapon(data, ArsenalConfig), nil)
	expectEq(Arsenal.equipWeapon(data, ArsenalConfig, "DiversKnife"), "not_owned")
	for _, weapon in ArsenalConfig.Weapons do
		assert(weapon.price > 0, `{weapon.id} is free: weapons have to be earned`)
	end
	local result, cost = Arsenal.buyWeapon(data, ArsenalConfig, "Cutlass")
	expectEq(result, "ok")
	expectEq(cost, 900)
	expectEq((Arsenal.equippedWeapon(data, ArsenalConfig) :: any).id, "Cutlass")
	expectEq((Arsenal.buyWeapon(data, ArsenalConfig, "Cutlass")), "owned")
	expectEq((Arsenal.buyWeapon(data, ArsenalConfig, "AbyssalGreatsword")), "not_enough_coins")
	expectEq((Arsenal.buyWeapon(data, ArsenalConfig, "Excalibur")), "unknown")
	expectEq(Arsenal.equipWeapon(data, ArsenalConfig, "AbyssalGreatsword"), "not_owned")
	expectEq(Arsenal.equipWeapon(data, ArsenalConfig, "Cutlass"), "ok")
	-- A save holding a weapon that was never bought (or the old free knife) means unarmed.
	data.weapons.equipped = "AbyssalGreatsword"
	expectEq(Arsenal.equippedWeapon(data, ArsenalConfig), nil)
end)

test("power-ups: levels, costs and effects", function()
	local data = fighterProfile(1e9)
	expectEq(Arsenal.value(data, ArsenalConfig, "StunGun"), nil)
	for _, powerUp in ArsenalConfig.PowerUps do
		expectEq(#powerUp.costs, #powerUp.values)
		for level = 1, #powerUp.costs do
			local result, cost = Arsenal.buyPowerUp(data, ArsenalConfig, powerUp.id)
			expectEq(result, "ok")
			expectEq(cost, powerUp.costs[level])
		end
		expectEq((Arsenal.buyPowerUp(data, ArsenalConfig, powerUp.id)), "max_level")
	end
	expectEq((Arsenal.buyPowerUp(fighterProfile(0), ArsenalConfig, "StunGun")), "not_enough_coins")
	expectEq((Arsenal.buyPowerUp(data, ArsenalConfig, "Jetpack")), "unknown")
	expectNear(Arsenal.swimMultiplier(data, ArsenalConfig, 0.1), 1.25)
	expectNear(Arsenal.swimMultiplier(fighterProfile(0), ArsenalConfig, 0), 1)
	expectNear(Arsenal.reduceDamage(data, ArsenalConfig, 100), 55)
	-- The stun always recharges slower than it lasts: no permanent freeze.
	for _, recharge in (Arsenal.powerUp(ArsenalConfig, "StunGun") :: any).values do
		assert(recharge > Creatures.Drifter.stunSeconds, "stun gun can freeze a Drifter forever")
	end
end)

test("combat: reach, cooldown, one kill per creature, trophy to the top fighter", function()
	assert(Combat.inReach(5, 0.9, 10, 0.5, 2), "in front and near")
	assert(not Combat.inReach(5, 0.1, 10, 0.5, 2), "behind the swing")
	assert(not Combat.inReach(11, 1, 10, 0.5, 2), "too far")
	assert(Combat.inReach(1, -1, 10, 0.5, 2), "touching")
	assert(Combat.ready(nil, 0, 1, 0), "first swing")
	assert(not Combat.ready(10, 10.5, 1, 0.1), "still on cooldown")
	assert(Combat.ready(10, 10.95, 1, 0.1), "slack covers latency")
	local health, killed = Combat.hit(30, 20)
	expectEq(health, 10)
	expectEq(killed, false)
	health, killed = Combat.hit(health, 20)
	expectEq(health, 0)
	expectEq(killed, true)
	expectEq(select(2, Combat.hit(health, 20)), false)
	expectEq(Combat.topContributor({ [7] = 40, [3] = 90, [5] = 90 }), 3)
	expectEq(Combat.topContributor({}), nil)
end)

test("base vault: only the owner can move anything, and nothing is duplicated", function()
	local data = { inventory = bag("BlackPearl", "BrassBell"), base = { displays = {} } }
	local owner, thief = 1, 2
	expectEq((BaseVault.place(data, owner, thief, "1", 10, "id1")), "not_owner")
	expectEq((BaseVault.place(data, nil, owner, "1", 10, "id1")), "not_owner")
	expectEq((BaseVault.place(data, owner, owner, "1", 10, "id1")), "ok")
	expectEq(#data.inventory, 1)
	expectEq((BaseVault.take(data, owner, thief, "1", 10)), "not_owner")
	expectEq(data.base.displays["1"].id, "id1")
	expectEq((BaseVault.place(data, owner, owner, "1", 10, "id2")), "occupied")
	expectEq((BaseVault.place(data, owner, owner, "2", 10, "id1")), "not_in_inventory") -- already on show
	for _, slot in { "0", "11", "1.5", "-1", "01", "x", "nan" } do
		expectEq((BaseVault.place(data, owner, owner, slot, 10, "id2")), "no_slot")
	end
	expectEq((BaseVault.take(data, owner, owner, "1", 10)), "ok")
	expectEq((BaseVault.take(data, owner, owner, "1", 10)), "empty")
	expectEq(#data.inventory, 2)
end)

test("pass cosmetics: only a confirmed pass unlocks them, never Coins or save data", function()
	local data = storeProfile()
	data.coins = 1e6
	expectEq((Store.buyCosmetic(data, CosmeticsCatalog, "tail_mermaid")), "robux_only")
	data.cosmetics.owned.tail_mermaid = true -- tampered save
	expectEq(Store.equipCosmetic(data, CosmeticsCatalog, "tail_mermaid"), "not_owned")
	expectEq(Store.equipCosmetic(data, CosmeticsCatalog, "tail_mermaid", { TrailGold = true }), "not_owned")
	data.cosmetics.equipped.tail = "tail_mermaid"
	expectEq(Store.equipped(data, CosmeticsCatalog, "tail", {}), nil)
	expectEq(Store.equipCosmetic(data, CosmeticsCatalog, "tail_mermaid", { MermaidTail = true }), "ok")
	expectEq(Store.equipped(data, CosmeticsCatalog, "tail", { MermaidTail = true }).id, "tail_mermaid")
	expectEq(Store.unequipCosmetic(data, "tail"), true)
	expectEq(Store.unequipCosmetic(data, "tail"), false)
	expectEq(Store.equipped(data, CosmeticsCatalog, "tail", { MermaidTail = true }), nil)
end)

test("every pass cosmetic has a pass, a price, and a place in the shop", function()
	expectEq(MonetizationConfig.GamePasses.MermaidTail.price, 150)
	local passes = MonetizationConfig.GamePasses :: any
	local trails = 0
	for _, item in CosmeticsCatalog do
		assert((item.pass == nil) ~= (item.price == nil), `{item.id} must have a pass or a Coin price, not both`)
		if item.pass then
			assert(passes[item.pass], `{item.id} has no pass {item.pass}`)
			assert(table.find(MonetizationConfig.PassOrder, item.pass), `{item.pass} isn't in PassOrder`)
		end
		if item.slot == "trail" then
			trails += 1
		end
	end
	assert(trails >= 4, "not enough trails")
	for _, key in MonetizationConfig.PassOrder do
		assert(passes[key] and passes[key].price > 0, `{key} is in PassOrder but not a pass`)
	end
end)

test("the restart banner counts down, warns divers, and goes away", function()
	local function says(seconds: number, maintenance: boolean, diving: boolean, expected: string, urgent: boolean)
		local text, isUrgent = RestartNotice.describe(seconds, maintenance, diving)
		assert(text and string.find(text, expected, 1, true), `{seconds}: {text} should say "{expected}"`)
		assert(isUrgent == urgent, `{seconds}: wrong urgency`)
	end
	says(600, false, true, "Update in 10:00! Climb out", false)
	says(600, true, false, "Restart in 10:00. Your things are saved", false)
	says(64.2, false, false, "1:05. Don't dive now", false)
	says(5, false, true, "0:05! Climb out", true)
	says(0, false, true, "any moment! Climb out now", true)
	says(-30, false, false, "any moment", true)
	assert(RestartNotice.describe(-61, false, true) == nil, "the banner never goes away")
end)

print(`{passed} passed, {failed} failed`)
if failed > 0 then
	process.exit(1)
end
