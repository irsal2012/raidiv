-- Robux items and the look of the world: the same simulated game, with made-up pass IDs.
-- Run from the project root: lune run tests/sim/passes

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local World = require("./world")

-- The real config with test IDs filled in.
local Monetization = World.deepCopy(require("../../src/shared/Config/Monetization"))
local passId: { [string]: number } = {}
for i, key in Monetization.PassOrder do
	Monetization.GamePasses[key].id = 1000 + i
	passId[key] = 1000 + i
end
for i, pack in Monetization.PearlPacks do
	pack.id = 2000 + i
end
World.overrides.Monetization = Monetization

local Vector3 = roblox.Vector3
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

math.randomseed(tonumber(process.args[1]) or 3)
local S = World.bootServer()
World.step(1)
local alice = World.join(1, "Alice")
local gui = World.bootClient(alice)
World.step(2)
World.fireRemote(alice, "TutorialSkip")
World.step(2)
local marketplace = World.service("MarketplaceService")
local function profile(): any
	return S.PlayerDataService.get(alice)
end
local function part(name: string): any
	return alice.Character[name]
end
local function shown(instance): boolean
	local at = instance
	while at and at:IsA("GuiObject") do
		if not at.Visible then
			return false
		end
		at = at.Parent
	end
	return true
end
local function buttons(root, text: string): { any }
	local list = {}
	for _, d in root:GetDescendants() do
		if d:IsA("TextButton") and d.Text == text and shown(d) then
			table.insert(list, d)
		end
	end
	return list
end
local function press(root, text: string)
	local button = buttons(root, text)[1]
	assert(button, `no visible button "{text}"`)
	World.fire(button, "Activated")
	World.step(0.2)
end

print("\nBuying a pass")
profile().stats.extractions = 1
profile().pearls = 100000
World.fireRemote(alice, "ShopRequest")
World.step(0.5)
press(gui.Shop, "SHOP")
check(#buttons(gui.Shop, "R$ 150") == 1, "the Mermaid Tail is offered for R$ 150")
check(#buttons(gui.Shop, "R$ 1200") == 1, "and the Seraph Wings for R$ 1200")
press(gui.Shop, "R$ 150")
check(World.prompted[1] and World.prompted[1].id == passId.MermaidTail, "the button opens Roblox's own purchase prompt")
check(profile().pearls == 100000 and profile().cosmetics.equipped.tail == nil, "and grants nothing by itself")

World.fire(marketplace, "PromptGamePassPurchaseFinished", alice, passId.MermaidTail, true)
World.step(70)
check(alice:GetAttribute("Cosmetic_tail") == nil, "a faked 'purchase finished' event grants nothing")
World.fireRemote(alice, "ShopBuyCosmetic", "tail_mermaid")
World.step(0.5)
check(profile().pearls == 100000 and alice:GetAttribute("Cosmetic_tail") == nil, "Pearls can't buy it")

local function buy(key: string, lag: number)
	World.fire(marketplace, "PromptGamePassPurchaseFinished", alice, passId[key], true)
	World.step(lag) -- Roblox reports the purchase a little late
	World.ownedPasses[`1:{passId[key]}`] = true
	World.step(10)
end
World.sent[alice].CosmeticEquipped = nil
buy("MermaidTail", 2)
check(alice:GetAttribute("Cosmetic_tail") == "tail_mermaid", "a real purchase unlocks and equips the tail")

print("\nThe note by the inventory button")
local note = gui.InventoryNote:FindFirstChildOfClass("Frame")
local noteText = note:FindFirstChildOfClass("TextLabel")
World.step(4)
check(not note.Visible, "no note to begin with")
for attempt = 1, 2 do
	World.fireRemote(alice, "ShopUnequip", "tail")
	World.step(1)
	World.fireRemote(alice, "ShopEquip", "tail_mermaid")
	World.step(0.2)
	check(note.Visible and noteText.Text == "Will show when player swims", `equip {attempt}: the note appears`)
	World.step(2.6)
	check(note.Visible, "it stays for about 3 s")
	World.step(0.6)
	check(not note.Visible, "then goes")
end

print("\nThe tail shows only while swimming")
local function tail()
	return alice.Character:FindFirstChild("Cosmetic_tail")
end
World.step(0.5)
check(tail() == nil and part("LeftUpperLeg").LocalTransparencyModifier == 0, "on land: legs, no tail")
local landSpeed = alice.Character.Humanoid.WalkSpeed
World.fireRemote(alice, "StartDive")
World.step(1)
check(tail() ~= nil and #tail():GetChildren() >= 8, "in the water: tail")
check(
	part("LeftUpperLeg").LocalTransparencyModifier == 1 and part("RightFoot").LocalTransparencyModifier == 1,
	"and no legs"
)
local withTail = alice.Character.Humanoid.WalkSpeed
World.fireRemote(alice, "ShopUnequip", "tail")
World.step(1)
local without = alice.Character.Humanoid.WalkSpeed
check(math.abs(withTail / without - 1.1) < 0.001, `the tail swims 10% faster ({without} -> {withTail})`)
check(tail() == nil and part("LeftUpperLeg").LocalTransparencyModifier == 0, "taking it off brings the legs back")
World.fireRemote(alice, "ShopEquip", "tail_mermaid")
World.step(1)

print("\nTrails and accessories")
for _, key in { "TrailRainbow", "SeraphWings", "CoralCrown" } do
	buy(key, 0)
end
local function trailOn(): boolean
	for _, d in alice.Character.Cosmetic_trail:GetDescendants() do
		if (d:IsA("Trail") or d:IsA("ParticleEmitter")) and d.Enabled then
			return true
		end
	end
	return false
end
World.step(0.3)
check(not trailOn(), "no trail while floating still")
S.DiveService.getSession(alice).safeUntil = math.huge
S.DiveService.getSession(alice).oxygen = 1e6
local rootPart = part("HumanoidRootPart")
rootPart.AssemblyLinearVelocity = Vector3.new(0, 0, 12)
World.step(0.1)
check(trailOn(), "a trail while swimming along")
check(
	alice.Character:FindFirstChild("Cosmetic_back") and alice.Character:FindFirstChild("Cosmetic_head"),
	"wings and crown worn"
)
World.step(1)
World.travel(alice, Vector3.new(0, S.GreyboxService.ExtractAboveY + 2, 0), 16)
World.step(1)
rootPart.AssemblyLinearVelocity = Vector3.new(0, 0, 12)
World.step(0.2)
check(not S.DiveService.getSession(alice) and not trailOn() and tail() == nil, "back on land: no trail, no tail")
check(alice.Character.Humanoid.WalkSpeed == landSpeed, "and normal walking speed")
for _, item in { "trail_bubbles", "trail_gold", "tail_royal", "back_manta" } do
	World.step(0.5)
	World.fireRemote(alice, "ShopEquip", item)
	World.step(0.2)
end
check(alice:GetAttribute("Cosmetic_trail") == "trail_rainbow", "passes she doesn't own can't be equipped")
for _, key in { "TrailBubbles", "TrailCoral", "TrailAurora", "TrailGold", "RoyalTail", "MantaWings" } do
	buy(key, 0)
end
check(alice:GetAttribute("Cosmetic_back") == "back_manta", "every other look builds too")

print("\nRoblox not answering")
World.passChecksFail = true
local bob = World.join(2, "Bob")
World.ownedPasses[`2:{passId.TrailGold}`] = true
World.saves = World.saves
World.step(3)
check(not S.MonetizationService.owns(bob, "TrailGold"), "an unanswered check gives nothing")
World.passChecksFail = false
check(S.MonetizationService.owns(bob, "TrailGold"), "but isn't remembered as 'not owned'")

print("\nPearl packs")
local receipt = { PlayerId = 1, PurchaseId = "r1", ProductId = 2001 }
local before = profile().pearls
local function process1(): any
	local result
	World.task.spawn(function()
		result = marketplace.ProcessReceipt(receipt)
	end)
	World.step(25)
	return result
end
World.savesFail = true
check(process1() == roblox.Enum.ProductPurchaseDecision.NotProcessedYet, "not confirmed until it is saved")
World.savesFail = false
check(process1() == roblox.Enum.ProductPurchaseDecision.PurchaseGranted, "confirmed once saved")
process1()
check(profile().pearls == before + 100, "and granted once, however often Roblox retries")

print("\nMap")
-- Two faces on the same plane, facing the same way and overlapping, flicker against each other.
local function faces(root, filter)
	local planes: { [string]: { any } } = {}
	local all = {}
	for _, p in root:GetDescendants() do
		if
			p:IsA("BasePart")
			and p.ClassName ~= "TrussPart"
			and p.Transparency < 0.99
			and not p:FindFirstChildOfClass("SpecialMesh")
			and filter(p)
		then
			local cf, size = p.CFrame, p.Size
			if p.ClassName == "Part" and p.Shape ~= roblox.Enum.PartType.Block then
				continue
			end
			local straight = true
			for _, v in { cf.RightVector, cf.UpVector, cf.LookVector } do
				local top = math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
				straight = straight and top > 0.9999
			end
			if straight then
				local x, y, z = cf.RightVector * size.X / 2, cf.UpVector * size.Y / 2, cf.LookVector * size.Z / 2
				local half = {
					math.abs(x.X) + math.abs(y.X) + math.abs(z.X),
					math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
					math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z),
				}
				local c = { cf.Position.X, cf.Position.Y, cf.Position.Z }
				for axis = 1, 3 do
					for side = -1, 1, 2 do
						local at = c[axis] + side * half[axis]
						local key = `{axis}:{side}:{math.floor(at * 50 + 0.5)}`
						planes[key] = planes[key] or {}
						table.insert(planes[key], { part = p, c = c, half = half, axis = axis })
					end
				end
				table.insert(all, p)
			end
		end
	end
	local clashes = {}
	for key, list in planes do
		for i = 1, #list do
			for j = i + 1, #list do
				local a, b = list[i], list[j]
				local area = 1
				for axis = 1, 3 do
					if axis ~= a.axis then
						local overlap = math.min(a.c[axis] + a.half[axis], b.c[axis] + b.half[axis])
							- math.max(a.c[axis] - a.half[axis], b.c[axis] - b.half[axis])
						area *= math.max(0, overlap)
					end
				end
				-- The undersides of things standing on the ground are never seen.
				local hidden = string.sub(key, 1, 4) == "2:-1" and a.c[2] - a.half[2] > -2
				if area > 0.3 and not hidden then
					table.insert(
						clashes,
						`{a.part.Name} / {b.part.Name} {key} area {math.floor(area * 10) / 10} at {a.part.Position}`
					)
				end
			end
		end
	end
	return clashes, #all
end
for _, name in { "Zone", "Bases" } do
	local clashes, count = faces(World.workspace[name], function()
		return true
	end)
	check(#clashes == 0, `{name}: no flickering faces among {count} blocks ({#clashes} found)`)
	for i = 1, math.min(50, #clashes) do
		print("        " .. clashes[i])
	end
end
local lights = 0
for _, d in World.workspace:GetDescendants() do
	if d:IsA("Light") then
		lights += 1
	end
end
print(`  ({#World.workspace:GetDescendants()} instances in the world, {lights} lights)`)

print("\nErrors")
for i = 1, math.min(5, #World.errors) do
	print(World.errors[i])
end
check(#World.errors == 0, `no script errors ({#World.errors})`)
print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
