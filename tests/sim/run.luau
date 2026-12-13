-- Plays the real game code through in a simulated world: the full dive loop through the real UI,
-- creatures over time, and the ways a cheater would try to break the economy.
-- Run from the project root: lune run tests/sim/run [seed]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local World = require("./world")

local Vector3, CFrame = roblox.Vector3, World.CFrame
local passed, failed = 0, 0

local function check(condition: any, name: string)
	if condition then
		passed += 1
		print(`  ok    {name}`)
	else
		failed += 1
		print(`  FAIL  {name}`)
	end
end
local function section(name: string)
	print(`\n{name}`)
end

-- Alice plays through the real client code; the others are driven directly.
math.randomseed(tonumber(process.args[1]) or 7) -- picks the map layout
local S = World.bootServer()
local Relics = World.shared("Config", "Relics")
local Creatures = World.shared("Config", "Creatures")
local Monetization = World.shared("Config", "Monetization")
local workspace = World.workspace

-- Moves a player without setting off the anti-cheat, which would pull them back.
local function place(player, at)
	S.AntiCheatService.expectTeleport(player)
	World.place(player, at)
end
local function rootOf(player): any
	return player.Character.HumanoidRootPart
end
local function profileOf(player): any
	return S.PlayerDataService.get(player)
end
local function join(id: number, name: string)
	local player = World.join(id, name)
	World.step(1)
	World.fireRemote(player, "TutorialSkip")
	World.step(1)
	return player
end
local function toDive(player)
	World.step(1.5)
	World.fireRemote(player, "StartDive")
	World.step(0.5)
	assert(S.DiveService.getSession(player), "dive did not start")
end
-- Swims through the rooms' doorways, as a diver must.
local function swimTo(player, target)
	local grey = S.GreyboxService
	local center = grey.roomCenter("0,0")
	local from = grey.roomAt(rootOf(player).Position) or "0,0"
	if rootOf(player).Position.Y > grey.RoomTopY then
		World.travel(player, center, 16)
	end
	local path = grey.path(from, grey.roomAt(target) :: string)
	for i = 2, #path do
		World.travel(player, (grey.roomCenter(path[i - 1]) + grey.roomCenter(path[i])) / 2, 16)
	end
	return World.travel(player, target, 16)
end
local function surface(player)
	local grey = S.GreyboxService
	swimTo(player, grey.roomCenter("0,0"))
	World.travel(player, Vector3.new(0, grey.ExtractAboveY + 2, 0), 16)
	World.step(0.5)
end
local function give(player, key: string, mutation: string?)
	local relic = S.RelicService.create(key)
	relic.mutation = mutation
	table.insert(profileOf(player).inventory, relic)
	return relic.id
end
local function totalRelics(): { [string]: number }
	-- Every relic id in saved inventories, displays and bags, with how many times it appears.
	local seen: { [string]: number } = {}
	for _, player in World.players:GetPlayers() do
		local profile = profileOf(player)
		if profile then
			for _, relic in profile.inventory do
				seen[relic.id] = (seen[relic.id] or 0) + 1
			end
			for _, relic in profile.base.displays do
				seen[relic.id] = (seen[relic.id] or 0) + 1
			end
		end
		local session = S.DiveService.getSession(player)
		if session then
			for _, relic in session.carried do
				seen[relic.id] = (seen[relic.id] or 0) + 1
			end
		end
	end
	return seen
end
local function noDuplicates(): boolean
	for _, count in totalRelics() do
		if count > 1 then
			return false
		end
	end
	return true
end
local function safe(player) -- creatures leave this diver alone; keeps a scenario on topic
	local session = S.DiveService.getSession(player)
	session.safeUntil = math.huge
	session.oxygen, session.maxOxygen = 1e6, 1e6
end
local function findButton(gui, text: string)
	for _, d in gui:GetDescendants() do
		if d:IsA("TextButton") and d.Text == text then
			local at, visible = d, true
			while at and at:IsA("GuiObject") do
				visible = visible and at.Visible
				at = at.Parent
			end
			if visible then
				return d
			end
		end
	end
	return nil
end
-- A button of one row in the shop, e.g. the CoinButton of DiversKnife.
local function pressRow(shop, rowName: string, buttonName: string)
	local frame = shop:FindFirstChild(rowName, true)
	assert(frame, `no row "{rowName}"`)
	local button = frame:FindFirstChild(buttonName)
	assert(button, `no {buttonName} in {rowName}`)
	World.fire(button, "Activated")
	World.step(0.3)
end
local function press(gui, text: string)
	local button = findButton(gui, text)
	assert(button, `no visible button "{text}"`)
	World.fire(button, "Activated")
	World.step(0.1)
end

-- ----------------------------------------------------------------------------------------------------
section("Boot")
World.step(1)
check(#World.errors == 0, "server boots without errors")
local alice = World.join(1, "Alice")
local gui = World.bootClient(alice)
World.step(2)
check(#World.errors == 0, "client boots without errors")
check(profileOf(alice).tutorial.step == "dive", "a new player starts in the tutorial")
check(workspace:FindFirstChild("TutorialCove") == nil, "there is no second dive hole")
check(next(profileOf(alice).weapons.owned) == nil, "nobody starts with a weapon")

-- ----------------------------------------------------------------------------------------------------
section("First dive, in the main hole")
World.step(1.5)
World.fireRemote(alice, "StartDive")
World.step(0.5)
check(S.DiveService.getSession(alice) and profileOf(alice).tutorial.step == "relics", "DIVE starts the relic hunt")
local mine = {}
for _, part in workspace.Relics:GetChildren() do
	if part:GetAttribute("TutorialFor") == 1 then
		table.insert(mine, part)
	end
end
check(#mine == 3, "three relics are waiting")
check(not S.DiveService.isTargetable(alice), "creatures leave a first-time diver alone there")
S.DiveService.getSession(alice).safeUntil = 0
World.travel(alice, S.GreyboxService.roomCenter("0,0"), 16)
check(not S.DiveService.isTargetable(alice), "for the whole visit")
for _, part in mine do
	World.travel(alice, part.Position + Vector3.new(0, 2, 0), 16)
	World.trigger(alice, part:FindFirstChildOfClass("ProximityPrompt"))
	World.step(0.2)
end
check(profileOf(alice).tutorial.step == "escape", "taking all three moves on to the ladder")
surface(alice)
check(profileOf(alice).tutorial.step == "sell" and #profileOf(alice).inventory == 3, "and out through the same hole")
World.fireRemote(alice, "TutorialSkip")
World.step(2)
check(profileOf(alice).tutorial.step == "done", "the tutorial can be skipped")
profileOf(alice).inventory = {}
S.PlayerDataService.addCoins(alice, -profileOf(alice).coins) -- the first mutated relic paid a bonus

-- ----------------------------------------------------------------------------------------------------
section("Bases")
local bob, cara, dan, eve = join(2, "Bob"), join(3, "Cara"), join(4, "Dan"), join(5, "Eve")
local centers = {}
for _, player in { alice, bob, cara, dan, eve } do
	table.insert(centers, S.BaseService.plotCenter(player))
end
check(#centers == 5, "five players get five bases")
local nearest, farthest = math.huge, 0
for i, a in centers do
	for j, b in centers do
		if i ~= j then
			nearest = math.min(nearest, (a - b).Magnitude)
		end
	end
	local distance = Vector3.new(a.X, 0, a.Z).Magnitude
	farthest = math.max(farthest, math.abs(distance - 92))
end
check(farthest < 0.01, "every base is the same distance from the dive hole")
check(nearest > 30 * math.sqrt(2), `bases can't overlap (closest centers {math.floor(nearest)} studs)`)
local frank = join(6, "Frank")
check(
	S.BaseService.plotCenter(frank) == nil and S.BaseService.isWaitingForPlot(frank),
	"a sixth player waits for a base"
)
World.leave(eve)
World.step(1)
check(S.BaseService.plotCenter(frank) ~= nil, "and gets the next one that frees up")
World.leave(frank)
World.step(1)

-- ----------------------------------------------------------------------------------------------------
section("Base security")
local treasure = give(alice, "GoldenIdol")
local aliceBase = (S.BaseService.plotCenter(alice))
local pedestal = workspace.Bases.Base_Alice.Pedestal1
place(alice, pedestal.Position + Vector3.new(0, 2, 4))
World.fireRemote(alice, "ChooseDisplay", "1", treasure)
World.step(0.2)
check(profileOf(alice).base.displays["1"].id == treasure, "the owner can put a relic on display")
place(bob, pedestal.Position + Vector3.new(0, 2, -4))
World.trigger(bob, pedestal:FindFirstChildOfClass("ProximityPrompt"))
World.fireRemote(bob, "ChooseDisplay", "1", treasure)
World.step(0.2)
check(profileOf(alice).base.displays["1"].id == treasure, "a stranger can't take it, even by forcing the prompt")
check(#profileOf(bob).inventory == 0 and next(profileOf(bob).base.displays) == nil, "and ends up with nothing")
place(bob, Vector3.new(0, 4, 30))
World.trigger(bob, pedestal:FindFirstChildOfClass("ProximityPrompt"))
check(profileOf(alice).base.displays["1"] ~= nil, "nor from far away")
World.trigger(alice, pedestal:FindFirstChildOfClass("ProximityPrompt"))
World.step(0.2)
check(profileOf(alice).inventory[1].id == treasure, "the owner can take it back")
check(aliceBase ~= nil and noDuplicates(), "no relic exists twice")

-- ----------------------------------------------------------------------------------------------------
local nameSign = workspace.Bases.Base_Alice.Sign
local lettering = nameSign:FindFirstChildOfClass("SurfaceGui")
check(lettering.SizingMode == roblox.Enum.SurfaceGuiSizingMode.PixelsPerStud, "base signs are lettered to scale")
check(lettering:FindFirstChildOfClass("TextLabel").Text == "Alice's", "with the owner's name")

section("Selling, through the real window")
local counter = S.GreyboxService.SellPrompt.Parent
local ids = { treasure }
for _, key in { "SeaPearl", "SeaPearl", "LeviathanEye", "StingerBarb" } do
	table.insert(ids, give(alice, key))
end
local sellAt = S.CurrentsService.current().sellMultiplier or 1
place(alice, counter.Position + Vector3.new(0, 1, 6))
World.step(0.5)
World.trigger(alice, S.GreyboxService.SellPrompt)
World.step(0.2)
local sellGui = gui.Sell
check(findButton(sellGui, "Cancel"), "the counter opens the selling window")
check(findButton(sellGui, "Nothing selected"), "nothing is selected to begin with")
press(sellGui, "Cancel")
check(#profileOf(alice).inventory == 5 and profileOf(alice).coins == 0, "Cancel sells nothing")
World.trigger(alice, S.GreyboxService.SellPrompt)
World.step(0.2)
press(sellGui, "Select all")
check(findButton(sellGui, "Sell 5 relics"), "Select all picks every relic")
press(sellGui, "Clear all")
-- The last + belongs to the cheapest stack.
local plus = {}
for _, d in sellGui:GetDescendants() do
	if d:IsA("TextButton") and d.Text == "+" then
		table.insert(plus, d)
	end
end
World.fire(plus[#plus], "Activated")
World.step(0.1)
press(sellGui, "Sell 1 relic")
World.step(0.5)
local cheapest = math.huge
for _, key in { "GoldenIdol", "SeaPearl", "LeviathanEye", "StingerBarb" } do
	cheapest = math.min(cheapest, World.shared("Logic", "Loot").sellValue(Relics, key, nil) * sellAt)
end
check(#profileOf(alice).inventory == 4, "only the chosen relic is sold")
check(math.abs(profileOf(alice).coins - cheapest) <= 1, `and pays its price ({profileOf(alice).coins} Coins)`)

local coins = profileOf(alice).coins
local left = profileOf(alice).inventory
local one = left[1].id
local function sellCheat(name: string, payload: any)
	World.step(1.2)
	local before, held = profileOf(alice).coins, #profileOf(alice).inventory
	World.fireRemote(alice, "SellRelics", payload)
	World.step(0.1)
	check(profileOf(alice).coins == before and #profileOf(alice).inventory == held, name)
end
sellCheat("selling the same relic twice in one request is refused", { one, one })
sellCheat("selling a made-up relic is refused", { one, "guid-nope" })
sellCheat("selling junk data is refused", { { one } })
sellCheat("a non-list is refused", 42)
local bobRelic = give(bob, "LeviathanEye")
sellCheat("selling someone else's relic is refused", { bobRelic })
local now = profileOf(alice).coins
World.step(1.2)
for _ = 1, 10 do
	World.fireRemote(alice, "SellRelics", { one })
end
World.step(0.1)
check(#profileOf(alice).inventory == 3 and profileOf(alice).coins > now, "spamming the same sale pays once")
place(alice, Vector3.new(60, 4, 60))
sellCheat("selling away from the counter is refused", { profileOf(alice).inventory[1].id })
check(coins >= 0 and noDuplicates(), "no relic exists twice")

-- ----------------------------------------------------------------------------------------------------
section("The shop")
local shopGui = gui.Shop
local Arsenal = World.shared("Config", "Arsenal")
local function coinsOf(player): number
	return profileOf(player).coins
end
local function setCoins(player, amount: number)
	S.PlayerDataService.addCoins(player, amount - coinsOf(player))
end
check(workspace.Zone:FindFirstChild("GearLocker") == nil, "the old upgrade locker is gone")
place(alice, S.GreyboxService.ShopPrompt.Parent.Position + Vector3.new(0, 1, 6))
World.step(1)
setCoins(alice, 100)
World.fireRemote(alice, "BuyWeapon", "AbyssalGreatsword")
World.step(0.2)
check(not profileOf(alice).weapons.owned.AbyssalGreatsword and coinsOf(alice) == 100, "no Coins, no sword")
World.fireRemote(alice, "EquipWeapon", "AbyssalGreatsword")
World.step(0.2)
check(profileOf(alice).weapons.equipped == "", "an unowned weapon can't be equipped")
World.fireRemote(alice, "EquipWeapon", "DiversKnife")
World.step(0.2)
check(profileOf(alice).weapons.equipped == "", "nor the knife, until it is bought")
check(alice.Character:FindFirstChild("HeldWeapon") == nil, "new players hold nothing")
setCoins(alice, 100000)
World.step(1)
World.trigger(alice, S.GreyboxService.ShopPrompt)
World.step(1)
local rowNames = {}
for _, child in shopGui:FindFirstChild("tank", true).Parent:GetChildren() do
	if child:IsA("Frame") then
		rowNames[child.LayoutOrder] = child.Name
	end
end
check(
	table.concat(rowNames, " ")
		== "tank fins lamp sonar StunGun SwimFaster ArmorPlating SecondWind Backpack15 Backpack25 Backpack30 Backpack100",
	"the building opens Power-Ups: old upgrades first, the 100-item backpack last"
)
pressRow(shopGui, "tank", "CoinButton")
check(profileOf(alice).gear.tank == 2 and coinsOf(alice) == 99750, "the Oxygen Tank costs 250 Coins")
World.step(1)
pressRow(shopGui, "Backpack15", "CoinButton")
check(profileOf(alice).backpack == 15 and coinsOf(alice) == 99350, "the 15-item backpack costs 400 Coins")
World.step(1)
for _, slots in { 15, 10, 1000, -5, 0 / 0 } do
	World.fireRemote(alice, "BuyBackpack", slots)
	World.step(0.5)
end
World.fireRemote(alice, "BuyBackpack", "25")
World.step(0.2)
check(
	profileOf(alice).backpack == 15 and coinsOf(alice) == 99350,
	"owned and made-up sizes are refused, free of charge"
)
setCoins(alice, 100000)
place(alice, S.GreyboxService.WeaponPrompt.Parent.Position + Vector3.new(0, 1, 6))
World.step(1)
World.trigger(alice, S.GreyboxService.WeaponPrompt)
World.step(1)
pressRow(shopGui, "Cutlass", "CoinButton")
check(profileOf(alice).weapons.owned.Cutlass and coinsOf(alice) == 99100, "the Cutlass costs exactly 900 Coins")
World.step(1)
World.fireRemote(alice, "BuyWeapon", "Cutlass")
World.step(0.2)
check(coinsOf(alice) == 99100, "buying it again charges nothing")
World.fireRemote(alice, "BuyWeapon", "DiversKnife")
World.step(0.2)
check(profileOf(alice).weapons.owned.DiversKnife and coinsOf(alice) == 98800, "the knife costs 300 Coins")
World.fireRemote(alice, "EquipWeapon", "Cutlass")
World.step(2)
for _, powerUp in Arsenal.PowerUps do
	World.fireRemote(alice, "BuyPowerUp", powerUp.id)
	World.step(0.5)
end
check(profileOf(alice).powerUps.StunGun == 1 and profileOf(alice).powerUps.SwimFaster == 1, "power-ups can be bought")
local before = coinsOf(alice)
World.step(1)
World.fireRemote(alice, "ShopBuyCosmetic", "lamp_teal")
World.step(0.2)
check(profileOf(alice).cosmetics.owned.lamp_teal and coinsOf(alice) == before - 150, "lamp colours cost Coins too")
check(alice.leaderstats.Coins.Value == coinsOf(alice), "the Coin counter agrees with the save")
World.prompted = {}
World.fireRemote(alice, "BuyWithRobux", "Weapon_CoralBlade")
World.step(0.2)
check(
	#World.prompted == 0 and not profileOf(alice).weapons.owned.CoralBlade,
	"a product with no ID yet can't be bought"
)
local pearlsShown = 0
for _, d in alice.PlayerGui:GetDescendants() do
	if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(d.Text, "Pearls") then
		pearlsShown += 1
	end
end
check(pearlsShown == 0, "no screen mentions Pearls as money")

-- ----------------------------------------------------------------------------------------------------
section("Diving and collecting")
toDive(alice)
check(S.DiveService.getSession(alice).capacity == 15, "the new backpack is on the dive")
local coinsNow = coinsOf(alice)
World.fireRemote(alice, "BuyBackpack", 25)
World.step(0.2)
check(profileOf(alice).backpack == 15 and coinsOf(alice) == coinsNow, "nothing can be bought on a dive")
safe(alice)
check(gui.Combat and findButton(gui.Hud, "DIVE") == nil, "the dive starts and the HUD switches over")
check(alice.Character:FindFirstChild("Weapon", true) or #alice.Character:GetChildren() > 13, "the weapon is in hand")
local relicPart
for _, part in workspace.Relics:GetChildren() do
	if Relics.Defs[part.Name].weight <= 2 and not relicPart then
		relicPart = part
	end
end
local prompt = relicPart:FindFirstChildOfClass("ProximityPrompt")
World.trigger(alice, prompt)
World.step(0.1)
check(#S.DiveService.getSession(alice).carried == 0, "a relic can't be grabbed from across the map")
swimTo(alice, relicPart.Position + Vector3.new(0, 2, 2))
toDive(bob)
safe(bob)
place(bob, relicPart.Position + Vector3.new(0, 2, -2))
World.trigger(alice, prompt)
World.trigger(bob, prompt)
World.trigger(alice, prompt)
World.step(0.1)
check(#S.DiveService.getSession(alice).carried == 1, "a relic in reach can be picked up")
check(#S.DiveService.getSession(bob).carried == 0 and noDuplicates(), "two divers can't both take it")
surface(alice)
check(not S.DiveService.getSession(alice), "climbing out ends the dive")
check(#profileOf(alice).inventory == 4, "and the relic is kept")

section("Things on the floor")
local floorItems = S.FloorItemService.all()
local kinds, count = {}, 0
for _, entry in floorItems do
	if not kinds[entry.key] then
		kinds[entry.key] = true
		count += 1
	end
end
check(count >= 10, `{#floorItems} things lie about, of {count} kinds`)
local unreachable = 0
for _, entry in floorItems do
	unreachable += if S.GreyboxService.roomAt(entry.position) then 0 else 1
end
check(unreachable == 0, "all of them inside rooms")
local function relicSlots(): number
	return #S.DiveService.getSession(alice).carried
end
toDive(alice)
safe(alice)
for _, kind in { "Seashell", "OldBarrel", "TreasureChest" } do
	for _, entry in floorItems do
		if entry.key == kind and entry.native == kind and not entry.takenAt then
			local pickup = entry.model.ItemAnchor:FindFirstChildOfClass("ProximityPrompt")
			local held = S.DiveService.getSession(alice).carried
			local had = #held
			S.DiveService.getSession(alice).capacity = 1000
			place(alice, Vector3.new(0, -20, 0))
			World.trigger(alice, pickup)
			check(#held == had, `{kind}: can't be taken from afar`)
			place(alice, entry.position + Vector3.new(0, 3, 0))
			S.DiveService.getSession(alice).capacity = 0
			World.trigger(alice, pickup)
			check(#held == had and entry.model.Parent, "nor with a full bag")
			S.DiveService.getSession(alice).capacity = 1000
			World.trigger(alice, pickup)
			World.trigger(alice, pickup)
			check(#held == had + 1 and held[#held].relicKey == kind, "taken once")
			check(entry.model.Parent == nil, "and gone from the floor")
			check(relicSlots() == had + 1, "one backpack slot each, whatever it weighs")
			break
		end
	end
end
local taken = {}
for _, entry in floorItems do
	if entry.takenAt then
		table.insert(taken, entry)
	end
end
place(alice, taken[1].position + Vector3.new(0, 3, 0))
World.step(28)
check(#taken == 3 and taken[1].takenAt and taken[2].takenAt and taken[3].takenAt, "nothing returns early")
World.step(4)
local back = 0
for _, entry in taken do
	back += if not entry.takenAt and entry.model.Parent == entry.home then 1 else 0
end
check(back == 3, "all of it is back after 30 s, even with a diver there")
World.step(40)
local occupied, doubled = {}, 0
for _, entry in floorItems do
	doubled += if occupied[tostring(entry.position)] then 1 else 0
	occupied[tostring(entry.position)] = true
	for _, child in entry.home:GetChildren() do
		if child:IsA("Model") and child:FindFirstChild("ItemAnchor") and child ~= entry.model then
			doubled += if (child.ItemAnchor.Position - entry.position).Magnitude < 0.1 then 1 else 0
		end
	end
end
check(doubled == 0, "with only ever one thing on each spot")

-- The room relics follow the same rule.
local relicSpot
for _, part in workspace.Relics:GetChildren() do
	relicSpot = relicSpot or (not part:GetAttribute("TutorialFor") and part) or nil
end
local relicAt = relicSpot.Position
place(alice, relicAt + Vector3.new(0, 2, 0))
World.trigger(alice, relicSpot:FindFirstChildOfClass("ProximityPrompt"))
World.step(0.1)
local function relicsAt(): number
	local n = 0
	for _, part in workspace.Relics:GetChildren() do
		n += if (part.Position - relicAt).Magnitude < 1 then 1 else 0
	end
	return n
end
check(relicsAt() == 0, "a room relic is taken")
World.step(28)
check(relicsAt() == 0, "its spot stays empty for a while")
World.step(4)
check(relicsAt() == 1, "and has exactly one new relic after 30 s")

-- A full backpack, and what happens to a big haul.
S.DiveService.getSession(alice).capacity = relicSlots()
World.trigger(
	alice,
	(function()
		for _, part in workspace.Relics:GetChildren() do
			if (part.Position - relicAt).Magnitude < 1 then
				return part:FindFirstChildOfClass("ProximityPrompt")
			end
		end
		error("no relic")
	end)()
)
World.step(0.1)
check(relicsAt() == 1, "a full backpack takes nothing more")
S.RelicService.dropAt(
	S.GreyboxService.roomCenter("0,0"),
	(function()
		local haul = {}
		for i = 1, 60 do
			haul[i] = S.RelicService.create("Seashell")
		end
		return haul
	end)()
)
local dropped, closest = {}, math.huge
for _, part in workspace.Relics:GetChildren() do
	if part.Name == "Seashell" then
		table.insert(dropped, part.Position)
	end
end
for i = 1, #dropped do
	for j = i + 1, #dropped do
		closest = math.min(closest, (dropped[i] - dropped[j]).Magnitude)
	end
end
check(#dropped == 60 and closest > 2, `60 dropped relics don't pile up (closest {math.floor(closest * 10) / 10} studs)`)
place(alice, Vector3.new(0, -10, 0))
World.step(1)
surface(alice)
profileOf(alice).inventory = {}

section("Giant clam")
toDive(alice)
safe(alice)
local clam = workspace.Clams:GetChildren()[1]
check(#workspace.Clams:GetChildren() == 3, "three clams")
local clamPrompt = clam.Core:FindFirstChildOfClass("ProximityPrompt")
swimTo(alice, clam.Core.Position + Vector3.new(0, 3, 0) + clam.Core.CFrame.LookVector * 5)
World.trigger(alice, clamPrompt)
World.step(0.5)
check(clam:GetAttribute("Open") == true, "prying opens the shell")
place(bob, clam.Core.Position + Vector3.new(0, 4, 0))
World.trigger(bob, clamPrompt)
World.step(0.1)
check(#S.DiveService.getSession(bob).carried == 0, "nobody else can snatch the pearl")
World.trigger(alice, clamPrompt)
World.trigger(alice, clamPrompt)
World.step(0.1)
local bag = S.DiveService.getSession(alice).carried
check(#bag == 1 and Relics.Defs[bag[1].relicKey].source == "clam", `one pearl comes out ({bag[1] and bag[1].relicKey})`)
World.trigger(alice, clamPrompt)
World.step(0.1)
check(#bag == 1, "an empty clam gives nothing")

-- ----------------------------------------------------------------------------------------------------
section("Combat")
local function living(kind: string): { any }
	local list = {}
	for _, creature in S.CreatureService.all() do
		if creature.kind == kind then
			table.insert(list, creature)
		end
	end
	return list
end
local function fight(player, creature, limit: number): number
	local started = World.now()
	while not creature.gone and World.now() - started < limit do
		if creature.state == "Hidden" then
			S.CreatureService.emitNoise(creature.home + Vector3.new(0, 1, 0), 10) -- lure a Lurker out
		end
		local at = creature.part.Position
		local center = S.GreyboxService.roomCenter(S.GreyboxService.roomAt(at) or "0,0")
		local side = center - at
		side = if side.Magnitude > 0.5 then side.Unit else Vector3.xAxis
		place(player, at + side * (creature.part.Size.X / 2 + 3))
		World.fireRemote(player, "Attack", (at - rootOf(player).Position).Unit)
		World.step(1 / 30)
	end
	return World.now() - started
end
check(#living("Stinger") == 1 and #living("Drifter") == 1, "exactly two jellyfish: one Stinger, one Drifter")
local stinger = living("Stinger")[1]
place(alice, S.GreyboxService.roomCenter("0,0"))
local healthBefore = stinger.health
World.fireRemote(alice, "Attack", (stinger.part.Position - rootOf(alice).Position).Unit)
World.fireRemote(alice, "Attack", Vector3.new(1e9, 0, 0))
World.fireRemote(alice, "Attack", Vector3.new(0 / 0, 0, 0))
World.fireRemote(alice, "Attack", "junk")
World.step(0.1)
check(stinger.health == healthBefore, "attacks out of reach, or with junk aim, do nothing")

-- Stun
local drifter = living("Drifter")[1]
-- In front of it, on the room's side: the other side may be behind a wall.
local function approach(creature, gap: number)
	local at = creature.part.Position
	local inward = S.GreyboxService.roomCenter(S.GreyboxService.roomAt(at) :: string) - at
	place(alice, at + (if inward.Magnitude > 1 then inward.Unit else Vector3.xAxis) * gap)
end
approach(drifter, 9)
World.camera.CFrame = CFrame.lookAt(rootOf(alice).Position, drifter.part.Position)
World.fireRemote(alice, "FireStun", (drifter.part.Position - rootOf(alice).Position).Unit)
World.step(0.3)
check(drifter.state == "Stunned", "the stun gun stuns")
local frozenAt = drifter.part.Position
World.step(9)
check(drifter.state == "Stunned" and (drifter.part.Position - frozenAt).Magnitude < 0.01, "frozen for 9 s and counting")
World.fireRemote(alice, "FireStun", (drifter.part.Position - rootOf(alice).Position).Unit)
World.step(1.4)
check(drifter.state ~= "Stunned", "and free after 10 s: the gun can't be fired again while recharging")
World.step(10)

-- The same through the real keys
approach(drifter, 5)
World.camera.CFrame = CFrame.lookAt(rootOf(alice).Position, drifter.part.Position)
local healthThen = drifter.health
local Input = roblox.Enum.UserInputState
World.actions.Attack("Attack", Input.Begin)
World.actions.Attack("Attack", Input.End)
World.step(0.2)
check(drifter.health < healthThen, "clicking attacks")
World.step(12)
approach(drifter, 7)
World.camera.CFrame = CFrame.lookAt(rootOf(alice).Position, drifter.part.Position)
World.actions.StunGun("StunGun", Input.Begin)
World.step(0.2)
local stunned = 0
for _, creature in S.CreatureService.all() do
	stunned += if creature.state == "Stunned" then 1 else 0 -- another may have swum into the line of fire
end
check(stunned == 1, "Q fires the recharged stun gun")
local labels = {}
for _, d in workspace:GetDescendants() do
	if d:IsA("TextLabel") and string.find(d.Text, "STUNNED %d+s") then
		table.insert(labels, d)
	end
end
check(#labels == 1, "a countdown shows over the stunned creature")
World.step(12)

-- Cooldown can't be beaten
approach(drifter, 5)
local hits = drifter.health
for _ = 1, 30 do
	World.fireRemote(alice, "Attack", (drifter.part.Position - rootOf(alice).Position).Unit)
end
World.step(0.05)
check(hits - drifter.health <= 25, `spamming 30 attacks in one frame lands one hit ({hits - drifter.health} damage)`)

for _, kind in { "Stinger", "Drifter", "Lurker" } do
	local creature = living(kind)[1]
	local count = #living(kind)
	local drop = Creatures[kind].dropRelic
	S.DiveService.getSession(alice).capacity = 1000
	local seconds = fight(alice, creature, 180)
	check(creature.gone, `{kind} dies to a Cutlass in {math.floor(seconds * 10) / 10} s`)
	local trophies = {}
	for _, part in workspace.Relics:GetChildren() do
		if part.Name == drop then
			table.insert(trophies, part)
		end
	end
	check(#trophies == count - #living(kind), `and drops exactly one {drop} per kill`)
	local killedAt = World.now()
	local trophyPrompt = trophies[1]:FindFirstChildOfClass("ProximityPrompt")
	place(bob, trophies[1].Position)
	World.trigger(bob, trophyPrompt)
	World.step(0.1)
	check(trophies[1].Parent ~= nil, "which a bystander can't steal")
	place(alice, trophies[1].Position)
	World.trigger(alice, trophyPrompt)
	World.step(0.1)
	check(trophies[1].Parent == nil, "and the fighter can take")
	place(alice, S.GreyboxService.roomCenter("0,0"))
	place(bob, S.GreyboxService.roomCenter("0,0"))
	World.step(killedAt + 59 - World.now())
	check(#living(kind) == count - 1, "it is still gone after 59 s")
	World.step(2)
	check(#living(kind) == count, "and back after 60 s")
	World.step(70)
	check(#living(kind) == count, "with no duplicate later")
end

section("Inventory window")
for _, d in gui.Inventory:GetDescendants() do
	if d.Name == "InventoryButton" then
		World.fire(d, "Activated")
	end
end
World.step(0.3)
check(findButton(gui.Inventory, "Gear"), "ITEMS opens the inventory")
press(gui.Inventory, "Gear")
check(findButton(gui.Inventory, "Equipped"), "the Gear tab shows the weapon in use")
press(gui.Inventory, "Equip")
check(profileOf(alice).weapons.equipped == "DiversKnife", "and can switch weapon mid-dive")
press(gui.Inventory, "Cosmetics")
check(findButton(gui.Inventory, "Wearing"), "the Cosmetics tab shows the lamp in use")
press(gui.Inventory, "X")

section("The Warden")
S.CreatureService.summonWarden("0,1")
S.CreatureService.summonWarden("0,1")
World.step(0.5)
check(#living("Warden") == 1, "there is only ever one Warden")
profileOf(alice).weapons.owned.AbyssalGreatsword = true
World.fireRemote(alice, "EquipWeapon", "AbyssalGreatsword")
local wardenSeconds = fight(alice, living("Warden")[1], 120)
check(#living("Warden") == 0, `the Warden falls to a Greatsword in {math.floor(wardenSeconds)} s`)
local lure
for _, part in workspace.Relics:GetChildren() do
	if part.Name == "WardensLure" then
		lure = part
	end
end
check(lure, "and drops its lure")
World.step(59 - 1)
check(#living("Warden") == 0, "it stays gone for a minute")
World.step(5)
check(#living("Warden") <= 1, "and at most one comes back")
surface(alice)
surface(bob)

-- ----------------------------------------------------------------------------------------------------
section("Game passes")
check(not S.MonetizationService.owns(alice, "MermaidTail"), "nobody owns a pass that has no ID yet")
World.step(1)
World.fireRemote(alice, "ShopEquip", "tail_mermaid")
World.fireRemote(alice, "ShopBuyCosmetic", "tail_mermaid")
World.step(0.3)
check(alice:GetAttribute("Cosmetic_tail") == nil, "a tail can't be equipped or bought with Coins")
profileOf(alice).cosmetics.owned.tail_mermaid = true
profileOf(alice).cosmetics.equipped.tail = "tail_mermaid"
World.step(1)
World.fireRemote(alice, "ShopEquip", "lamp_standard")
World.step(0.3)
check(alice:GetAttribute("Cosmetic_tail") == nil, "even edited save data doesn't unlock it")
check(S.MonetizationService.tailSpeedBonus(alice) == 0, "or its speed bonus")
profileOf(alice).cosmetics.owned.tail_mermaid = nil
profileOf(alice).cosmetics.equipped.tail = nil
check(Monetization.GamePasses.MermaidTail.price == 150, "the Mermaid Tail is listed at 150 Robux")

-- ----------------------------------------------------------------------------------------------------
section("Dying")
toDive(bob)
safe(bob)
local spot
for _, part in workspace.Relics:GetChildren() do
	if Relics.Defs[part.Name].weight <= 3 and (S.GreyboxService.roomAt(part.Position) ~= "0,0") then
		spot = part
	end
end
swimTo(bob, spot.Position + Vector3.new(0, 2, 0))
World.trigger(bob, spot:FindFirstChildOfClass("ProximityPrompt"))
World.step(0.2)
check(#S.DiveService.getSession(bob).carried == 1, "Bob has a relic")
local relicsBefore = #profileOf(bob).inventory
S.DiveService.getSession(bob).oxygen = 0
World.step(1)
check(not S.DiveService.getSession(bob), "running out of air ends the dive")
check(#profileOf(bob).inventory == relicsBefore, "and the bag's relics aren't kept")
World.step(6)
check(bob.Character.Humanoid.Health > 0, "Bob respawns")

-- ----------------------------------------------------------------------------------------------------
section("A scheduled restart")
do
	local notice = gui:FindFirstChild("Restart")
	local function says(text: string): boolean
		return notice.Enabled and string.find(notice.Banner.Message.Text, text, 1, true) ~= nil
	end
	local function scheduleIn(seconds: number, reason: string)
		local at = { UnixTimestampMillis = (workspace:GetServerTimeNow() + seconds) * 1000 }
		World.fire(World.game, "ServerRestartScheduled", at, roblox.Enum.CloseReason[reason], {})
		World.step(0.5)
	end
	check(notice and not notice.Enabled, "no banner until a restart is scheduled")
	scheduleIn(300, "DeveloperUpdate")
	check(says("Update in 5:00") and says("Your things are saved"), "players on the surface see the countdown")
	toDive(alice)
	safe(alice)
	World.step(0.5)
	check(says("Climb out to keep your loot"), "divers are told to climb out")
	surface(alice)
	check(says("Your things are saved"), "and it calms down once they're out")
	scheduleIn(100, "RobloxMaintenance")
	check(says("Restart in 1:40. Don't dive now"), "a new time replaces the old one")
	World.step(50)
	check(says("Restart in 0:"), "it keeps counting")
	World.step(120)
	check(not notice.Enabled, "if the restart never comes, the banner goes away")
	World.fireRemote(alice, "DevRestart")
	World.step(0.5)
	check(not notice.Enabled, "players can't fake a restart with the Studio shortcut")
end

-- ----------------------------------------------------------------------------------------------------
section("Ten minutes of three busy divers")
local divers = { alice, bob, cara }
local random = World.Random.new(99)
local outside, stuckWorst = 0, 0
local lastMoved: { [any]: { at: any, time: number } } = {}
local rooms = {}
for x = -5, 5 do
	for z = -5, 5 do
		local ok, center = pcall(S.GreyboxService.roomCenter, `{x},{z}`)
		if ok and center and S.GreyboxService.roomAt(center) == `{x},{z}` then
			table.insert(rooms, `{x},{z}`)
		end
	end
end
local targets: { [any]: { any } } = {}
World.onFrame = function()
	for _, creature in S.CreatureService.all() do
		local at, radius = creature.part.Position, creature.part.Size.X / 2
		local room = S.GreyboxService.roomAt(at)
		if
			not room
			or at.Y - radius < S.GreyboxService.RoomBottomY - 0.1
			or at.Y + radius > S.GreyboxService.RoomTopY + 0.1
			or at ~= at
		then
			outside += 1
			if outside <= 3 or outside % 5000 == 0 then
				print(`  (outside: {creature.kind} {creature.state} at {at}, room {room})`)
			end
		end
		if creature.kind == "Stinger" or creature.kind == "Drifter" then
			local seen = lastMoved[creature]
			if not seen or (seen.at - at).Magnitude > 2 then
				lastMoved[creature] = { at = at, time = World.now() }
			elseif creature.state ~= "Stunned" then
				stuckWorst = math.max(stuckWorst, World.now() - seen.time)
			end
		end
	end
	for _, diver in divers do
		if S.DiveService.getSession(diver) and diver.Character.Humanoid.Health > 0 then
			local path = targets[diver]
			local root = rootOf(diver)
			if not path or #path == 0 then
				local from = S.GreyboxService.roomAt(root.Position) or "0,0"
				local to = rooms[random:NextInteger(1, #rooms)]
				path = {}
				local route = S.GreyboxService.path(from, to)
				for i = 2, #route do
					table.insert(
						path,
						(S.GreyboxService.roomCenter(route[i - 1]) + S.GreyboxService.roomCenter(route[i])) / 2
					)
				end
				table.insert(
					path,
					S.GreyboxService.roomCenter(to)
						+ Vector3.new(random:NextNumber(-20, 20), random:NextNumber(-9, 9), random:NextNumber(-20, 20))
				)
				targets[diver] = path
			end
			local delta = path[1] - root.Position
			local step = diver.Character.Humanoid.WalkSpeed / 30
			if delta.Magnitude <= step then
				root.Position = path[1]
				table.remove(path, 1)
			else
				root.CFrame = CFrame.new(root.Position + delta.Unit * step)
			end
		end
	end
end
local deaths = 0
for _ = 1, 120 do
	for _, diver in divers do
		local session = S.DiveService.getSession(diver)
		if not session and diver.Character.Humanoid.Health > 0 then
			targets[diver] = nil
			World.fireRemote(diver, "StartDive")
			deaths += 1
		elseif session then
			session.oxygen = session.maxOxygen
			for _, entry in floorItems do
				if not entry.takenAt and (entry.position - rootOf(diver).Position).Magnitude < 12 then
					World.trigger(diver, entry.model.ItemAnchor:FindFirstChildOfClass("ProximityPrompt"))
				end
			end
			for _, part in workspace.Relics:GetChildren() do
				if (part.Position - rootOf(diver).Position).Magnitude < 13 then
					World.trigger(diver, part:FindFirstChildOfClass("ProximityPrompt"))
				end
			end
			if random:NextNumber() < 0.3 then
				for _ = 1, 4 do
					World.fireRemote(diver, "Attack", random:NextUnitVector())
					World.step(0.2)
				end
			end
		end
	end
	World.step(5)
end
World.onFrame = nil
check(outside == 0, "no creature ever leaves the rooms")
check(stuckWorst < 8, `no jellyfish stays put for long (longest pause {math.floor(stuckWorst * 10) / 10} s)`)
check(noDuplicates(), "no relic exists twice")
check(#living("Warden") <= 1 and #living("Stinger") <= 1 and #living("Drifter") <= 1, "never more than two jellyfish")
print(`  ({deaths} dives started, {#workspace.Relics:GetChildren()} relics in the world)`)

-- ----------------------------------------------------------------------------------------------------
section("Errors")
for i = 1, math.min(5, #World.errors) do
	print(World.errors[i])
end
check(#World.errors == 0, `no script errors ({#World.errors})`)

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
