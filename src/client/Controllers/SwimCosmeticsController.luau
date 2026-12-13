--!strict
-- Draws what players wear: trails and mermaid tails (only while really swimming), wings and
-- crowns (always). The server publishes Cosmetic_<slot> on each player after checking they own
-- it; this only draws. Everything is welded to the character on this client, so it follows the
-- body exactly and disappears with it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Atmosphere = require(Config:WaitForChild("Atmosphere"))
local Cosmetics = require(Config:WaitForChild("Cosmetics"))

local SLOTS = { "trail", "tail", "back", "head" }
local MOVING_SPEED = 2 -- studs/s before a trail shows
local LEGS = {
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
	"Left Leg",
	"Right Leg",
}
local TAIL_SEGMENTS = 6

type Joint = { weld: Weld, rest: CFrame }
type Piece = {
	id: string,
	holder: Folder,
	base: BasePart?, -- the body part it hangs from
	parts: { BasePart },
	effects: { Trail | ParticleEmitter },
	animate: ((now: number, swimming: boolean) -> ())?,
}
type Look = { character: Model, pieces: { [string]: Piece }, legsHidden: boolean, swimming: boolean }

local SwimCosmeticsController = {}

local looks: { [Player]: Look } = {}

local function rgb(color: { number }): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

local function find(id: any): any
	for _, item in Cosmetics do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- A weightless part welded to `to`.
local function attach(
	piece: Piece,
	to: BasePart,
	offset: CFrame,
	size: Vector3,
	color: Color3,
	mesh: Enum.MeshType?,
	material: Enum.Material?
): (BasePart, Joint)
	local part = Instance.new("Part")
	part.Name = "Cosmetic"
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	if mesh then
		local shape = Instance.new("SpecialMesh")
		shape.MeshType = mesh
		shape.Parent = part
	end
	part.CFrame = to.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = to
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = piece.holder
	piece.base = piece.base or to
	table.insert(piece.parts, part)
	return part, { weld = weld, rest = offset }
end

-- Builders: each adds to `piece`, or returns false if the character isn't ready yet. ------------------

local function buildTail(piece: Piece, character: Model, item: any): boolean
	local hips = (character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not hips then
		return false
	end
	local main, accent = rgb(item.color), rgb(item.color2)
	local width, depth = hips.Size.X, hips.Size.Z
	local legs = if hips.Name == "Torso" then 2 else 2.4 * (hips.Size.X / 2)
	local length = legs * 1.5 / TAIL_SEGMENTS
	local joints: { Joint } = {}
	local previous: BasePart = hips
	-- Overlapping scales, narrowing from the hips down.
	for i = 1, TAIL_SEGMENTS do
		local s = 1 - (i - 1) / TAIL_SEGMENTS * 0.78
		local offset = if i == 1 then CFrame.new(0, -hips.Size.Y / 2, 0) else CFrame.new(0, -length, 0)
		local part, joint = attach(
			piece,
			previous,
			offset,
			Vector3.new(width * 1.08 * s, length * 2.1, depth * 1.2 * s),
			main:Lerp(accent, (i - 1) / TAIL_SEGMENTS * 0.5),
			Enum.MeshType.Sphere
		)
		part.Reflectance = 0.12
		table.insert(joints, joint)
		previous = part
	end
	-- A belt of shells where the tail meets the body.
	attach(
		piece,
		hips,
		CFrame.new(0, -hips.Size.Y / 2 + 0.1, 0),
		Vector3.new(width * 1.12, 0.3, depth * 1.25),
		accent,
		Enum.MeshType.Sphere,
		Enum.Material.Neon
	)
	-- The fluke: two wide fins, plus a small fin on the back.
	local flukes: { Joint } = {}
	for side = -1, 1, 2 do
		local fin, joint = attach(
			piece,
			previous,
			CFrame.new(side * width * 0.38, -length * 1.1, 0) * CFrame.Angles(0, 0, side * math.rad(48)),
			Vector3.new(width * 0.5, width * 1.15, 0.14),
			accent,
			Enum.MeshType.Sphere,
			Enum.Material.Neon
		)
		fin.Transparency = 0.15
		table.insert(flukes, joint)
	end
	piece.animate = function(now)
		for i, joint in joints do
			-- A wave runs down the tail and grows toward the fluke.
			local bend = math.sin(now * 7 - i * 0.75) * (0.05 + i * 0.028)
			joint.weld.C0 = joint.rest * CFrame.Angles(bend, 0, 0)
		end
		local flick = math.sin(now * 7 - (TAIL_SEGMENTS + 1) * 0.75) * 0.4
		for _, joint in flukes do
			joint.weld.C0 = CFrame.Angles(flick, 0, 0) * joint.rest
		end
	end
	return true
end

local function trailColors(item: any): ColorSequence
	if item.style == "rainbow" then
		local points = {}
		for i = 0, 6 do
			table.insert(points, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 7, 0.75, 1)))
		end
		return ColorSequence.new(points)
	end
	return ColorSequence.new(rgb(item.color), rgb(item.color2))
end

local function buildTrail(piece: Piece, character: Model, item: any): boolean
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	-- An invisible anchor of our own, so cleaning up never touches the character.
	local anchor = attach(piece, root, CFrame.new(0, -1, 0.4), Vector3.one * 0.2, Color3.new())
	anchor.Transparency = 1
	local colors = trailColors(item)
	if item.style ~= "bubbles" then
		local width = if item.style == "sparkle" then 0.35 else 1
		local left = Instance.new("Attachment")
		left.Position = Vector3.new(-width, 0, 0)
		left.Parent = anchor
		local right = Instance.new("Attachment")
		right.Position = Vector3.new(width, 0, 0)
		right.Parent = anchor
		local ribbon = Instance.new("Trail")
		ribbon.Attachment0 = left
		ribbon.Attachment1 = right
		ribbon.Color = colors
		ribbon.Lifetime = if item.style == "rainbow" then 1.8 else 1.3
		ribbon.LightEmission = 0.7
		ribbon.LightInfluence = 0
		ribbon.FaceCamera = true
		ribbon.MinLength = 0.1
		ribbon.Transparency = NumberSequence.new(0.2, 1)
		ribbon.WidthScale = NumberSequence.new(1, 0.15)
		ribbon.Enabled = false
		ribbon.Parent = anchor
		table.insert(piece.effects, ribbon)
	end
	if item.style ~= "ribbon" then
		local bubbles = item.style == "bubbles"
		local e = Instance.new("ParticleEmitter")
		e.Texture = if bubbles
			then "rbxasset://textures/particles/smoke_main.dds"
			else "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = colors
		e.LightEmission = if bubbles then 0.5 else 1
		e.LightInfluence = 0
		e.Rate = if item.style == "rainbow" then 14 else 30
		e.Lifetime = NumberRange.new(0.8, 1.6)
		e.Speed = NumberRange.new(0.3, 1.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, if bubbles then 3 else 0, 0)
		e.Size = if bubbles then NumberSequence.new(0.25, 0.5) else NumberSequence.new(0.5, 0)
		e.Transparency = NumberSequence.new(0.25, 1)
		e.Enabled = false
		e.Parent = anchor
		table.insert(piece.effects, e)
	end
	return true
end

local function buildWings(piece: Piece, character: Model, item: any): boolean
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not torso then
		return false
	end
	local main, accent = rgb(item.color), rgb(item.color2)
	local joints: { { joint: Joint, side: number, phase: number } } = {}
	local back = torso.Size.Z / 2 + 0.1
	for side = -1, 1, 2 do
		if item.id == "back_seraph" then
			for level = 1, 3 do
				local long = 4.4 - level * 0.7
				local tilt = math.rad(65 - level * 32)
				local at = CFrame.new(side * 0.3, 0.8 - level * 0.4, back) * CFrame.Angles(0, side * -0.3, side * tilt)
				local wing, joint = attach(
					piece,
					torso,
					at * CFrame.new(side * long / 2, 0, 0),
					Vector3.new(long, 1, 0.16),
					main,
					Enum.MeshType.Sphere,
					Enum.Material.Neon
				)
				wing.Transparency = 0.2
				attach(
					piece,
					wing,
					CFrame.new(side * long * 0.12, -0.35, 0),
					Vector3.new(long * 0.75, 0.55, 0.14),
					accent,
					Enum.MeshType.Sphere,
					Enum.Material.Neon
				).Transparency =
					0.35
				table.insert(joints, { joint = joint, side = side, phase = level * 0.5 })
			end
		else
			local wing, joint = attach(
				piece,
				torso,
				CFrame.new(side * 1.7, 0.2, back + 0.15) * CFrame.Angles(0, side * -0.35, side * 0.15),
				Vector3.new(3.4, 2.3, 0.28),
				main,
				Enum.MeshType.Sphere
			)
			-- Glowing edge and tip.
			attach(
				piece,
				wing,
				CFrame.new(side * 0.15, 0.75, 0) * CFrame.Angles(0, 0, side * -0.2),
				Vector3.new(2.8, 0.3, 0.3),
				accent,
				Enum.MeshType.Sphere,
				Enum.Material.Neon
			)
			attach(
				piece,
				wing,
				CFrame.new(side * 1.5, 0, 0),
				Vector3.one * 0.35,
				accent,
				Enum.MeshType.Sphere,
				Enum.Material.Neon
			)
			table.insert(joints, { joint = joint, side = side, phase = 0 })
		end
	end
	piece.animate = function(now, swimming)
		local speed, amount = if swimming then 3.6 else 1.4, if swimming then 0.3 else 0.1
		for _, entry in joints do
			local flap = math.sin(now * speed - entry.phase) * amount
			entry.joint.weld.C0 = CFrame.Angles(0, entry.side * flap, 0) * entry.joint.rest
		end
	end
	return true
end

local function buildCrown(piece: Piece, character: Model, item: any): boolean
	local head = character:FindFirstChild("Head") :: BasePart?
	if not head then
		return false
	end
	local main, accent = rgb(item.color), rgb(item.color2)
	local radius = math.min(head.Size.X, head.Size.Z) * 0.52
	local top = head.Size.Y * 0.42
	for i = 1, 9 do
		local angle = i / 9 * math.pi * 2
		local tall = if i % 3 == 0 then 0.85 elseif i % 3 == 1 then 0.6 else 0.45
		local at = CFrame.new(0, top, 0)
			* CFrame.Angles(0, angle, 0)
			* CFrame.new(0, 0, -radius)
			* CFrame.Angles(-0.2, 0, 0)
		attach(piece, head, at * CFrame.new(0, 0.05, 0), Vector3.new(0.42, 0.22, 0.2), main, Enum.MeshType.Sphere)
		attach(piece, head, at * CFrame.new(0, tall / 2, 0), Vector3.new(0.13, tall, 0.13), main)
		attach(
			piece,
			head,
			at * CFrame.new(0, tall, 0),
			Vector3.one * 0.22,
			accent,
			Enum.MeshType.Sphere,
			Enum.Material.Neon
		)
	end
	return true
end

local BUILDERS: { [string]: (Piece, Model, any) -> boolean } = {
	trail = buildTrail,
	tail = buildTail,
	back = buildWings,
	head = buildCrown,
}

-- State ------------------------------------------------------------------------------------------------

-- In the water on a dive. Our own humanoid knows; other players' states don't replicate reliably,
-- so for them it's being on a dive below the water line.
local function isSwimming(player: Player, character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 or player:GetAttribute("Diving") ~= true then
		return false
	end
	if player == Players.LocalPlayer then
		return humanoid:GetState() == Enum.HumanoidStateType.Swimming
	end
	return root.Position.Y < Atmosphere.WaterLineY
end

local function showLegs(character: Model, shown: boolean)
	for _, name in LEGS do
		local leg = character:FindFirstChild(name)
		if leg and leg:IsA("BasePart") then
			leg.LocalTransparencyModifier = if shown then 0 else 1
		end
	end
end

local function refresh(player: Player, look: Look)
	for _, slot in SLOTS do
		local wanted = player:GetAttribute(`Cosmetic_{slot}`)
		local current = look.pieces[slot]
		-- Rebuild too if the body part it was welded to has been replaced (avatar still loading).
		local adrift = current and current.base and not current.base:IsDescendantOf(look.character)
		if current and (current.id ~= wanted or adrift) then
			current.holder:Destroy()
			look.pieces[slot] = nil
			current = nil :: any
		end
		local item = find(wanted)
		if not current and item and item.slot == slot then
			local holder = Instance.new("Folder")
			holder.Name = `Cosmetic_{slot}`
			local piece: Piece = { id = item.id, holder = holder, parts = {}, effects = {}, animate = nil }
			if BUILDERS[slot](piece, look.character, item) then
				holder.Parent = if slot == "tail" then nil else look.character
				look.pieces[slot] = piece
			else
				holder:Destroy()
			end
		end
	end
end

local function update(player: Player, now: number)
	local character = player.Character
	local look = looks[player]
	if look and look.character ~= character then
		for _, piece in look.pieces do
			piece.holder:Destroy()
		end
		looks[player] = nil
		look = nil :: any
	end
	if not character or not character.Parent then
		return
	end
	if not look then
		look = { character = character, pieces = {}, legsHidden = false, swimming = false }
		looks[player] = look
	end
	refresh(player, look)

	look.swimming = isSwimming(player, character)
	local tail = look.pieces.tail
	if tail then
		-- Out of the tree entirely when not swimming: no sliver of it can show on land.
		local parent = if look.swimming then character else nil
		if tail.holder.Parent ~= parent then
			tail.holder.Parent = parent
		end
	end
	local hideLegs = tail ~= nil and look.swimming
	if hideLegs or look.legsHidden then
		showLegs(character, not hideLegs)
		look.legsHidden = hideLegs
	end

	local trail = look.pieces.trail
	if trail then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local moving = look.swimming and root ~= nil and root.AssemblyLinearVelocity.Magnitude > MOVING_SPEED
		for _, effect in trail.effects do
			(effect :: any).Enabled = moving
		end
	end
	for _, piece in look.pieces do
		if piece.animate and piece.holder.Parent then
			piece.animate(now, look.swimming)
		end
	end
end

function SwimCosmeticsController.start()
	Players.PlayerRemoving:Connect(function(player)
		looks[player] = nil
	end)
	-- After the camera scripts, which also set LocalTransparencyModifier on the character.
	RunService:BindToRenderStep("SwimCosmetics", Enum.RenderPriority.Last.Value, function()
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			update(player, now)
		end
	end)
end

return SwimCosmeticsController
