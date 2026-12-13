--!strict
-- Art pass over a room (doc/07): each room gets one of seven themes, so finding a new room
-- feels like finding a new place. A theme is a set of surfaces, a glow colour, a wall mural
-- and the things that grow or lie there.
--
-- Anything loose or growing on the floor is an item a diver can take: it's built as its own
-- model and listed in the result of dress(), and FloorItemService does the rest. Only the ruins
-- themselves (statues, broken columns, hull ribs, pillars, cover) stay put.
--
-- Dressing parts don't collide and are invisible to raycasts, so creature
-- sight, hiding and movement play exactly as in the bare room. Big pieces stay off relic
-- spots, vents and clams, and off the center-to-door lines (doc/07 §3). Glows are never red or
-- amber: those mean danger (doc/07 §2). Each room has at most four small shadowless lights.

local RoomDressing = {}

type Look = { material: Enum.Material, color: Color3, transparency: number? }

local M = Enum.Material

local function look(material: Enum.Material, r: number, g: number, b: number, transparency: number?): Look
	return { material = material, color = Color3.fromRGB(r, g, b), transparency = transparency }
end

local function neon(color: Color3, transparency: number?): Look
	return { material = M.Neon, color = color, transparency = transparency }
end

local ROCK = look(M.Rock, 92, 100, 98)
local GOLD = look(M.Foil, 214, 178, 84)
local IVORY = look(M.SmoothPlastic, 232, 224, 204)
local WOOD = look(M.WoodPlanks, 104, 78, 54)
local DARK_WOOD = look(M.WoodPlanks, 70, 52, 38)
local IRON = look(M.CorrodedMetal, 96, 88, 80)
local KELP = {
	look(M.Grass, 44, 122, 66),
	look(M.Grass, 64, 140, 60),
	look(M.Grass, 36, 104, 82),
	look(M.Grass, 84, 136, 52),
}
local CORALS = {
	look(M.SmoothPlastic, 255, 128, 140),
	look(M.SmoothPlastic, 250, 160, 210),
	look(M.SmoothPlastic, 170, 120, 235),
	look(M.SmoothPlastic, 255, 190, 150),
	look(M.SmoothPlastic, 90, 205, 200),
}

export type Room = {
	center: Vector3,
	halfWidth: number, -- interior half-width
	height: number, -- interior height
	door: number, -- doorway size
	openDirections: { Vector3 }, -- walls with a doorway
	spawns: { Vector3 }, -- relic spawn points to keep clear
	vents: { Vector3 }, -- Lurker vent positions to keep clear
	clams: { Vector3 }, -- clam positions to keep clear
	shaftHole: number, -- hole in the ceiling (0 = none)
}

-- Something on the floor that can be picked up. `model` is out of the world while taken.
export type FloorItem = { key: string, model: Model, home: Instance, position: Vector3 }

type Ctx = {
	items: { FloorItem },
	model: Instance,
	room: Room,
	random: Random,
	floorY: number,
	glow: Color3,
}

type Theme = {
	wall: Look,
	floor: Look,
	ceiling: Look,
	trim: Look,
	foot: Look,
	mural: Look,
	glow: Color3,
	grow: (Ctx) -> (),
}

-- Building blocks -----------------------------------------------------------------------------

local function style(part: BasePart, l: Look)
	part.Material = l.material
	part.Color = l.color
	part.Transparency = l.transparency or 0
end

local function prop(parent: Instance, cframe: CFrame, size: Vector3, l: Look, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	style(part, l)
	part.Parent = parent
	return part
end

local function ellipsoid(parent: Instance, cframe: CFrame, size: Vector3, l: Look): Part
	local part = prop(parent, cframe, size, l)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- Cylinder along the frame's Y axis (Cylinder parts run along X).
local function column(parent: Instance, cframe: CFrame, diameter: number, height: number, l: Look): Part
	return prop(
		parent,
		cframe * CFrame.Angles(0, 0, math.pi / 2),
		Vector3.new(height, diameter, diameter),
		l,
		Enum.PartType.Cylinder
	)
end

local function ring(parent: Instance, cframe: CFrame, radius: number, thickness: number, l: Look, count: number)
	for i = 1, count do
		prop(
			parent,
			cframe * CFrame.Angles(0, i / count * math.pi * 2, 0) * CFrame.new(radius, 0, 0),
			Vector3.new(thickness, thickness, 2 * math.pi * radius / count * 1.06),
			l
		)
	end
end

local function glowLight(part: BasePart, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = part
end

local function pick<T>(list: { T }, random: Random): T
	return list[random:NextInteger(1, #list)]
end

local function clearOf(points: { Vector3 }, position: Vector3, distance: number): boolean
	for _, point in points do
		if Vector3.new(point.X - position.X, 0, point.Z - position.Z).Magnitude < distance then
			return false
		end
	end
	return true
end

local function isOpen(room: Room, dir: Vector3): boolean
	for _, open in room.openDirections do
		if open:FuzzyEq(dir, 1e-3) then
			return true
		end
	end
	return false
end

local function isClear(room: Room, at: Vector3, margin: number): boolean
	return clearOf(room.spawns, at, margin + 2.5)
		and clearOf(room.vents, at, margin + 5)
		and clearOf(room.clams, at, margin + 5)
end

-- Up to `count` floor spots near the walls, clear of everything that matters, with a frame
-- facing into the room.
local function wallSpots(ctx: Ctx, count: number, inset: number, margin: number): { CFrame }
	local room, random = ctx.room, ctx.random
	local spots: { CFrame } = {}
	local taken: { Vector3 } = {}
	local dirs = { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis }
	for _ = 1, count * 8 do
		if #spots >= count then
			break
		end
		local dir = pick(dirs, random)
		local side = dir:Cross(Vector3.yAxis)
		local reach = room.halfWidth - inset
		local along = random:NextNumber(-reach, reach)
		local at = room.center + dir * reach + side * along
		at = Vector3.new(at.X, ctx.floorY, at.Z)
		-- Keep doorways readable: nothing right in front of one.
		if isOpen(room, dir) and math.abs(along) < room.door / 2 + 2 then
			continue
		end
		if isClear(room, at, margin) and clearOf(taken, at, margin * 2) then
			table.insert(taken, at)
			table.insert(spots, CFrame.lookAt(at, at - dir))
		end
	end
	return spots
end

-- Up to `count` spots out on the open floor, for low things only.
local function floorSpots(ctx: Ctx, count: number, margin: number): { Vector3 }
	local room, random = ctx.room, ctx.random
	local spots: { Vector3 } = {}
	for _ = 1, count * 6 do
		if #spots >= count then
			break
		end
		local reach = room.halfWidth - 4
		local at = Vector3.new(
			room.center.X + random:NextNumber(-reach, reach),
			ctx.floorY,
			room.center.Z + random:NextNumber(-reach, reach)
		)
		if isClear(room, at, margin) and clearOf(spots, at, margin * 2) then
			table.insert(spots, at)
		end
	end
	return spots
end

-- Everything `draw` adds to ctx.model becomes one item of kind `key` (a Config/Relics key).
local function item(ctx: Ctx, key: string, at: Vector3, draw: () -> ())
	local home = ctx.model
	local model = Instance.new("Model")
	model.Name = key
	ctx.model = model
	draw()
	ctx.model = home
	model.Parent = home
	table.insert(ctx.items, { key = key, model = model, home = home, position = at + Vector3.yAxis })
end

-- Things that grow and lie about ----------------------------------------------------------------

local function branchCoral(ctx: Ctx, at: Vector3, scale: number)
	item(ctx, "CoralBranch", at, function()
		local l = pick(CORALS, ctx.random)
		local base = CFrame.new(at) * CFrame.Angles(0, ctx.random:NextNumber(0, 6.28), 0)
		column(ctx.model, base * CFrame.new(0, scale * 0.6, 0), 0.5 * scale, 1.2 * scale, l)
		for i = 1, 4 do
			local arm = base
				* CFrame.new(0, scale * (0.7 + i * 0.12), 0)
				* CFrame.Angles(0, i * 1.7, 0)
				* CFrame.Angles(math.rad(ctx.random:NextNumber(25, 50)), 0, 0)
			local length = scale * ctx.random:NextNumber(1.1, 1.9)
			column(ctx.model, arm * CFrame.new(0, length / 2, 0), 0.32 * scale, length, l)
			prop(ctx.model, arm * CFrame.new(0, length, 0), Vector3.one * 0.45 * scale, l, Enum.PartType.Ball)
		end
	end)
end

local function tubeSponge(ctx: Ctx, at: Vector3, scale: number)
	item(ctx, "TubeSponge", at, function()
		local l = pick(CORALS, ctx.random)
		for i = 1, 4 do
			local height = scale * ctx.random:NextNumber(1.4, 3.4)
			local offset = CFrame.Angles(0, i * 1.57, 0) * Vector3.new(0.55 * scale, 0, 0)
			local frame = CFrame.new(at + offset) * CFrame.Angles(ctx.random:NextNumber(-0.12, 0.12), 0, 0)
			column(ctx.model, frame * CFrame.new(0, height / 2, 0), 0.85 * scale, height, l)
			column(ctx.model, frame * CFrame.new(0, height, 0), 0.55 * scale, 0.1, neon(ctx.glow, 0.15))
		end
	end)
end

local function brainCoral(ctx: Ctx, at: Vector3, scale: number)
	item(ctx, "BrainCoral", at, function()
		ellipsoid(
			ctx.model,
			CFrame.new(at + Vector3.yAxis * 0.35 * scale) * CFrame.Angles(0, ctx.random:NextNumber(0, 6.28), 0),
			Vector3.new(2.2, 1.5, 2) * scale,
			{ material = M.Pebble, color = pick(CORALS, ctx.random).color }
		)
	end)
end

local function anemone(ctx: Ctx, at: Vector3, scale: number)
	item(ctx, "SeaAnemone", at, function()
		column(
			ctx.model,
			CFrame.new(at + Vector3.yAxis * 0.4 * scale),
			0.9 * scale,
			0.8 * scale,
			pick(CORALS, ctx.random)
		)
		for i = 1, 7 do
			local arm = CFrame.new(at + Vector3.yAxis * 0.8 * scale)
				* CFrame.Angles(0, i / 7 * math.pi * 2, 0)
				* CFrame.Angles(math.rad(28), 0, 0)
			column(ctx.model, arm * CFrame.new(0, 0.5 * scale, 0), 0.14 * scale, scale, neon(ctx.glow, 0.1))
		end
	end)
end

local function kelpBed(ctx: Ctx, at: Vector3, strands: number, tallest: number)
	item(ctx, "KelpBundle", at, function()
		local random = ctx.random
		for _ = 1, strands do
			local root = at + Vector3.new(random:NextNumber(-2.2, 2.2), 0, random:NextNumber(-2.2, 2.2))
			if not clearOf(ctx.room.spawns, root, 3) then
				continue
			end
			local height = random:NextNumber(tallest * 0.45, tallest)
			local lean = CFrame.Angles(
				random:NextNumber(-0.12, 0.12),
				random:NextNumber(0, 6.28),
				random:NextNumber(-0.12, 0.12)
			)
			local stalk = CFrame.new(root) * lean
			local l = pick(KELP, random)
			prop(ctx.model, stalk * CFrame.new(0, height / 2, 0), Vector3.new(0.5, height, 0.15), l)
			for i = 1, 3 do -- leaves
				local leaf = stalk * CFrame.new(0, height * i / 4, 0) * CFrame.Angles(0, i * 2.1, math.rad(50))
				prop(ctx.model, leaf * CFrame.new(0, 0.8, 0), Vector3.new(0.5, 1.7, 0.1), l)
			end
		end
		ellipsoid(ctx.model, CFrame.new(at + Vector3.yAxis * 0.2), Vector3.new(4.4, 1.3, 3.8), ROCK)
	end)
end

local function crystals(ctx: Ctx, frame: CFrame, scale: number, color: Color3, count: number)
	for i = 1, count do
		local height = scale * ctx.random:NextNumber(1.4, 3.6)
		local width = scale * ctx.random:NextNumber(0.45, 0.8)
		local tilt = if i == 1 then 0 else math.rad(ctx.random:NextNumber(14, 34))
		local shard = frame * CFrame.Angles(0, i * 2.3, 0) * CFrame.Angles(tilt, 0, 0)
		local bright = i % 2 == 1
		local l = if bright
			then neon(color, 0.1)
			else { material = M.Glass, color = color:Lerp(Color3.new(1, 1, 1), 0.35), transparency = 0.25 }
		prop(
			ctx.model,
			shard * CFrame.new(0, height / 2 - 0.3, 0) * CFrame.Angles(0, 0.78, 0),
			Vector3.new(width, height, width),
			l
		)
		-- Pointed tip: two wedges back to back.
		for _, turn in { 0, math.pi } do
			prop(
				ctx.model,
				shard
					* CFrame.new(0, height - 0.3 + width * 0.4, 0)
					* CFrame.Angles(0, 0.78 + turn, 0)
					* CFrame.new(0, 0, width / 4),
				Vector3.new(width, width * 0.8, width / 2),
				l,
				Enum.PartType.Wedge
			)
		end
	end
end

local function starfish(ctx: Ctx, frame: CFrame, scale: number)
	item(ctx, "Starfish", frame.Position, function()
		local l = pick(CORALS, ctx.random)
		for i = 1, 5 do
			local arm = frame * CFrame.Angles(0, i / 5 * math.pi * 2, 0)
			prop(ctx.model, arm * CFrame.new(0, 0.08, scale * 0.45), Vector3.new(0.34, 0.16, 0.9) * scale, l)
		end
	end)
end

local function shell(ctx: Ctx, at: Vector3, scale: number)
	item(ctx, "Seashell", at, function()
		local frame = CFrame.new(at + Vector3.yAxis * 0.15) * CFrame.Angles(0, ctx.random:NextNumber(0, 6.28), 0.3)
		for i = 0, 2 do
			ellipsoid(
				ctx.model,
				frame * CFrame.new(i * 0.32 * scale, i * 0.05, 0),
				Vector3.new(0.9, 0.6, 0.8) * scale * (1 - i * 0.26),
				IVORY
			)
		end
	end)
end

local function boulder(ctx: Ctx, at: Vector3, scale: number, l: Look?)
	item(ctx, "SeaStone", at, function()
		ellipsoid(
			ctx.model,
			CFrame.new(at + Vector3.yAxis * 0.3 * scale) * CFrame.Angles(0, ctx.random:NextNumber(0, 6.28), 0.2),
			Vector3.new(2.4, 1.6, 2) * scale,
			l or ROCK
		)
	end)
end

local function urn(ctx: Ctx, at: Vector3, scale: number, l: Look)
	item(ctx, if l == GOLD then "GoldenUrn" else "ClayUrn", at, function()
		column(ctx.model, CFrame.new(at + Vector3.yAxis * 0.15 * scale), 0.9 * scale, 0.3 * scale, l)
		ellipsoid(ctx.model, CFrame.new(at + Vector3.yAxis * 1.2 * scale), Vector3.new(1.7, 2, 1.7) * scale, l)
		column(ctx.model, CFrame.new(at + Vector3.yAxis * 2.3 * scale), 0.75 * scale, 0.6 * scale, l)
		column(ctx.model, CFrame.new(at + Vector3.yAxis * 2.65 * scale), 1.1 * scale, 0.18 * scale, GOLD)
	end)
end

local function coinPile(ctx: Ctx, at: Vector3, scale: number)
	item(ctx, "CoinHeap", at, function()
		ellipsoid(ctx.model, CFrame.new(at + Vector3.yAxis * 0.1), Vector3.new(3.4, 1.5, 3) * scale, GOLD)
		for _ = 1, 6 do
			local offset = Vector3.new(ctx.random:NextNumber(-1.8, 1.8), 0.1, ctx.random:NextNumber(-1.6, 1.6)) * scale
			column(
				ctx.model,
				CFrame.new(at + offset)
					* CFrame.Angles(ctx.random:NextNumber(-0.5, 0.5), 0, ctx.random:NextNumber(-0.5, 0.5)),
				0.55,
				0.1,
				GOLD
			)
		end
	end)
end

local function chest(ctx: Ctx, frame: CFrame)
	item(ctx, "TreasureChest", frame.Position, function()
		prop(ctx.model, frame * CFrame.new(0, 0.9, 0), Vector3.new(3.4, 1.8, 2.2), WOOD)
		for _, x in { -1.3, 1.3 } do
			prop(ctx.model, frame * CFrame.new(x, 0.9, 0), Vector3.new(0.3, 1.9, 2.3), GOLD)
		end
		-- Lid thrown open, treasure glinting inside.
		prop(
			ctx.model,
			frame * CFrame.new(0, 2.6, 1.25) * CFrame.Angles(math.rad(65), 0, 0),
			Vector3.new(3.4, 0.4, 2.2),
			WOOD
		)
		ellipsoid(ctx.model, frame * CFrame.new(0, 1.8, 0), Vector3.new(3, 1, 1.9), GOLD)
		for i, x in { -0.8, 0.1, 0.9 } do
			prop(
				ctx.model,
				frame * CFrame.new(x, 2.25, -0.2 + i * 0.1),
				Vector3.one * 0.42,
				neon(ctx.glow),
				Enum.PartType.Ball
			)
		end
	end)
end

local function brokenColumn(ctx: Ctx, at: Vector3, height: number, l: Look, trim: Look)
	prop(ctx.model, CFrame.new(at + Vector3.yAxis * 0.4), Vector3.new(3.4, 0.8, 3.4), trim)
	column(ctx.model, CFrame.new(at + Vector3.yAxis * (0.8 + height / 2)), 2.4, height, l)
	prop(
		ctx.model,
		CFrame.new(at + Vector3.yAxis * (0.8 + height)) * CFrame.Angles(0.35, 0.6, 0.2),
		Vector3.new(1.7, 0.9, 1.7),
		l
	)
end

-- A stone guardian: trident-bearing merfolk bust on a plinth.
local function statue(ctx: Ctx, frame: CFrame, l: Look)
	local m = ctx.model
	prop(m, frame * CFrame.new(0, 0.8, 0), Vector3.new(3.6, 1.6, 3), l)
	prop(m, frame * CFrame.new(0, 1.75, 0), Vector3.new(4, 0.3, 3.4), GOLD)
	ellipsoid(m, frame * CFrame.new(0, 3.6, 0), Vector3.new(2.3, 3.6, 1.7), l)
	ellipsoid(m, frame * CFrame.new(0, 6, -0.1), Vector3.new(1.4, 1.7, 1.4), l)
	for _, x in { -0.3, 0.3 } do
		prop(m, frame * CFrame.new(x, 6.1, -0.72), Vector3.one * 0.22, neon(ctx.glow), Enum.PartType.Ball)
	end
	for i = -1, 1 do
		prop(m, frame * CFrame.new(i * 0.45, 7, 0) * CFrame.Angles(0, 0, -i * 0.25), Vector3.new(0.2, 0.9, 0.2), GOLD)
	end
	column(m, frame * CFrame.new(1.7, 4.4, -0.4), 0.25, 5.4, GOLD)
	for _, x in { -0.5, 0, 0.5 } do
		prop(m, frame * CFrame.new(1.7 + x, 7.4, -0.4), Vector3.new(0.18, 1.1, 0.18), GOLD)
	end
	prop(m, frame * CFrame.new(1.7, 6.9, -0.4), Vector3.new(1.2, 0.2, 0.2), GOLD)
end

-- Glowing sea-mushrooms.
local function glowCaps(ctx: Ctx, at: Vector3, scale: number, color: Color3)
	item(ctx, "Glowcap", at, function()
		for i = 1, 3 do
			local height = scale * (0.8 + i * 0.7)
			local foot = at + (CFrame.Angles(0, i * 2.1, 0) * Vector3.new(0.9 * scale, 0, 0))
			column(ctx.model, CFrame.new(foot + Vector3.yAxis * height / 2), 0.3 * scale, height, IVORY)
			ellipsoid(
				ctx.model,
				CFrame.new(foot + Vector3.yAxis * height),
				Vector3.new(1.9, 0.8, 1.9) * scale,
				neon(color, 0.15)
			)
		end
	end)
end

local function hullRib(ctx: Ctx, frame: CFrame, height: number)
	prop(ctx.model, frame * CFrame.new(0, height * 0.3, 0), Vector3.new(0.9, height * 0.62, 1.1), DARK_WOOD)
	prop(
		ctx.model,
		frame * CFrame.new(0, height * 0.72, -height * 0.11) * CFrame.Angles(math.rad(-28), 0, 0),
		Vector3.new(0.8, height * 0.46, 0.9),
		DARK_WOOD
	)
end

-- A steady thread of bubbles from the floor.
local function bubbler(ctx: Ctx, at: Vector3)
	local source = prop(ctx.model, CFrame.new(at + Vector3.yAxis * 0.2), Vector3.new(0.8, 0.4, 0.8), ROCK)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Bubbles"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Rate = 5
	e.Lifetime = NumberRange.new(4, 6)
	e.Speed = NumberRange.new(2.5, 3.5)
	e.SpreadAngle = Vector2.new(6, 6)
	e.Size = NumberSequence.new(0.1, 0.28)
	e.Color = ColorSequence.new(Color3.fromRGB(225, 250, 255))
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.85, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.EmissionDirection = Enum.NormalId.Top
	e.LightEmission = 0.4
	e.Parent = source
end

-- Themes --------------------------------------------------------------------------------------

local THEMES: { [string]: Theme } = {
	-- Coral garden: pinks and violets over pale sand.
	reef = {
		wall = look(M.Rock, 92, 128, 138),
		floor = look(M.Sand, 214, 200, 164),
		ceiling = look(M.Rock, 64, 96, 108),
		trim = look(M.Pebble, 196, 182, 158),
		foot = look(M.Grass, 70, 130, 96),
		mural = look(M.Sandstone, 226, 206, 176),
		glow = Color3.fromRGB(90, 235, 225),
		grow = function(ctx)
			for i, spot in wallSpots(ctx, 12, 3, 2.2) do
				local scale = ctx.random:NextNumber(1, 1.7)
				if i % 4 == 1 then
					branchCoral(ctx, spot.Position, scale * 1.3)
				elseif i % 4 == 2 then
					tubeSponge(ctx, spot.Position, scale)
				elseif i % 4 == 3 then
					brainCoral(ctx, spot.Position, scale * 1.2)
				else
					anemone(ctx, spot.Position, scale)
				end
			end
		end,
	},
	-- Crystal cavern: blue stone full of glowing shards.
	crystal = {
		wall = look(M.Slate, 66, 76, 122),
		floor = look(M.Slate, 92, 98, 140),
		ceiling = look(M.Slate, 46, 52, 92),
		trim = look(M.Marble, 168, 176, 222),
		foot = look(M.Basalt, 52, 54, 92),
		mural = look(M.Marble, 120, 130, 196),
		glow = Color3.fromRGB(140, 170, 255),
		grow = function(ctx)
			local colors =
				{ Color3.fromRGB(120, 170, 255), Color3.fromRGB(190, 130, 255), Color3.fromRGB(110, 235, 255) }
			for i, spot in wallSpots(ctx, 9, 3, 2.4) do
				item(ctx, "CrystalShard", spot.Position, function()
					crystals(ctx, spot, ctx.random:NextNumber(0.9, 1.6), colors[i % 3 + 1], 4)
				end)
			end
			-- Stalactite shards, clear of the swimming lanes.
			local top = ctx.room.center.Y + ctx.room.height / 2
			for _ = 1, 5 do
				local x = ctx.random:NextNumber(10, 20) * (if ctx.random:NextNumber() < 0.5 then -1 else 1)
				local z = ctx.random:NextNumber(10, 20) * (if ctx.random:NextNumber() < 0.5 then -1 else 1)
				crystals(
					ctx,
					CFrame.new(ctx.room.center.X + x, top, ctx.room.center.Z + z) * CFrame.Angles(math.pi, 0, 0),
					1,
					pick(colors, ctx.random),
					3
				)
			end
		end,
	},
	-- Sunken temple: pale marble, guardians, fallen columns.
	temple = {
		wall = look(M.Limestone, 176, 186, 176),
		floor = look(M.Pavement, 168, 170, 156),
		ceiling = look(M.Limestone, 118, 132, 130),
		trim = look(M.Marble, 222, 220, 204),
		foot = look(M.Grass, 84, 132, 92),
		mural = look(M.Marble, 88, 140, 150),
		glow = Color3.fromRGB(120, 245, 215),
		grow = function(ctx)
			local stone = look(M.Marble, 206, 208, 194)
			for i, spot in wallSpots(ctx, 8, 4, 2.8) do
				if i <= 2 then
					statue(ctx, spot, stone)
				elseif i <= 5 then
					brokenColumn(ctx, spot.Position, ctx.random:NextNumber(3, 9), stone, look(M.Marble, 176, 180, 168))
				else
					urn(ctx, spot.Position, 1.1, look(M.Sandstone, 176, 116, 86))
				end
			end
		end,
	},
	-- Kelp forest: green light through tall fronds.
	kelp = {
		wall = look(M.Cobblestone, 84, 116, 96),
		floor = look(M.Mud, 116, 112, 82),
		ceiling = look(M.Rock, 54, 84, 72),
		trim = look(M.Wood, 130, 108, 74),
		foot = look(M.LeafyGrass, 66, 128, 64),
		mural = look(M.Grass, 60, 116, 78),
		glow = Color3.fromRGB(150, 255, 150),
		grow = function(ctx)
			for i, spot in wallSpots(ctx, 11, 3.5, 2.4) do
				if i % 4 == 0 then
					glowCaps(ctx, spot.Position, 1, Color3.fromRGB(170, 255, 160))
				else
					kelpBed(ctx, spot.Position, 4, ctx.room.height - 5)
				end
			end
		end,
	},
	-- Bioluminescent grotto: dark violet rock, everything else glows.
	biolume = {
		wall = look(M.Basalt, 64, 58, 98),
		floor = look(M.Basalt, 82, 76, 118),
		ceiling = look(M.Basalt, 42, 38, 72),
		trim = look(M.Basalt, 106, 96, 156),
		foot = look(M.Grass, 60, 88, 130),
		mural = look(M.Basalt, 56, 50, 92),
		glow = Color3.fromRGB(225, 120, 255),
		grow = function(ctx)
			local colors =
				{ Color3.fromRGB(90, 255, 230), Color3.fromRGB(235, 120, 255), Color3.fromRGB(120, 170, 255) }
			for i, spot in wallSpots(ctx, 11, 3, 2.2) do
				if i % 3 == 0 then
					anemone(ctx, spot.Position, 1.5)
				else
					glowCaps(ctx, spot.Position, ctx.random:NextNumber(0.9, 1.6), colors[i % 3 + 1])
				end
			end
			-- Glow-worm threads hanging from the ceiling.
			local top = ctx.room.center.Y + ctx.room.height / 2
			for _ = 1, 14 do
				local x, z = ctx.random:NextNumber(-21, 21), ctx.random:NextNumber(-21, 21)
				if math.abs(x) < 8 or math.abs(z) < 8 then
					continue
				end
				local length = ctx.random:NextNumber(2, 6)
				prop(
					ctx.model,
					CFrame.new(ctx.room.center.X + x, top - length / 2, ctx.room.center.Z + z),
					Vector3.new(0.1, length, 0.1),
					neon(pick(colors, ctx.random), 0.35)
				)
			end
		end,
	},
	-- Shipwreck hold: ribs, barrels and cargo.
	wreck = {
		wall = look(M.WoodPlanks, 122, 96, 70),
		floor = look(M.Sand, 168, 156, 126),
		ceiling = look(M.WoodPlanks, 84, 66, 50),
		trim = look(M.Wood, 92, 68, 46),
		foot = look(M.Grass, 74, 110, 84),
		mural = look(M.Fabric, 216, 206, 178),
		glow = Color3.fromRGB(150, 230, 255),
		grow = function(ctx)
			local room = ctx.room
			for _, side in { -1, 1 } do
				for _, z in { -20, -11, 11, 20 } do
					local at = Vector3.new(room.center.X + side * (room.halfWidth - 1.2), ctx.floorY, room.center.Z + z)
					if isClear(room, at, 1) then
						hullRib(ctx, CFrame.lookAt(at, at - Vector3.xAxis * side), room.height - 2)
					end
				end
			end
			for i, spot in wallSpots(ctx, 8, 4, 2.4) do
				if i == 1 then
					chest(ctx, spot)
				elseif i % 3 == 0 then
					item(ctx, "RustedAnchor", spot.Position, function()
						-- Anchor leaning on the wall.
						column(ctx.model, spot * CFrame.new(0, 2.6, 0.8) * CFrame.Angles(0.25, 0, 0.1), 0.5, 5, IRON)
						ring(
							ctx.model,
							spot * CFrame.new(0, 5.4, 1.4) * CFrame.Angles(math.pi / 2, 0, 0),
							0.6,
							0.25,
							IRON,
							8
						)
						for _, x in { -1, 1 } do
							prop(
								ctx.model,
								spot * CFrame.new(x * 1.1, 0.8, 0.2) * CFrame.Angles(0, 0, x * 0.7),
								Vector3.new(2.4, 0.5, 0.5),
								IRON
							)
						end
					end)
				else
					for b = 0, 1 do
						local at = spot * CFrame.new(b * 2.6 - 1.3, 1.6, 0)
						item(ctx, "OldBarrel", at.Position - Vector3.yAxis, function()
							column(ctx.model, at, 2.3, 3.2, WOOD)
							for _, y in { -1, 1 } do
								column(ctx.model, at * CFrame.new(0, y, 0), 2.45, 0.25, IRON)
							end
						end)
					end
				end
			end
		end,
	},
	-- Drowned treasury: gold heaped in a royal vault.
	treasury = {
		wall = look(M.Brick, 78, 104, 124),
		floor = look(M.Marble, 132, 150, 158),
		ceiling = look(M.Brick, 52, 74, 92),
		trim = look(M.Foil, 190, 160, 84),
		foot = look(M.Marble, 96, 112, 124),
		mural = look(M.Fabric, 70, 52, 116),
		glow = Color3.fromRGB(255, 240, 190),
		grow = function(ctx)
			for i, spot in wallSpots(ctx, 9, 3.6, 2.6) do
				if i % 3 == 1 then
					chest(ctx, spot)
				elseif i % 3 == 2 then
					coinPile(ctx, spot.Position, ctx.random:NextNumber(1, 1.5))
				else
					urn(ctx, spot.Position, 1.2, GOLD)
				end
			end
		end,
	},
}

-- Whole-room passes -----------------------------------------------------------------------------

local function skinStructure(model: Instance, theme: Theme)
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part.Name == "Floor" then
			style(part, theme.floor)
		elseif part.Name == "Ceiling" then
			style(part, theme.ceiling)
		elseif part.Name == "Wall" then
			style(part, theme.wall)
		end
	end
end

-- Trim along the walls, stone frames around doors, and a glowing mural on each solid wall.
local function dressWalls(ctx: Ctx, theme: Theme)
	local room, model = ctx.room, ctx.model
	local c, half, floorY = room.center, room.halfWidth, ctx.floorY
	local ceilingY = floorY + room.height
	for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local side = dir:Cross(Vector3.yAxis) -- along the wall
		local face = c + dir * half -- inner face center (at room height)
		local facing = CFrame.lookAt(Vector3.zero, -dir) -- -Z points into the room

		-- Strips along the foot and the top of the wall. X walls run corner to corner and Z walls
		-- fit between them, so strips never overlap at the corners (overlaps flicker).
		local run = if dir.X ~= 0 then half * 2 else half * 2 - 1.6
		prop(
			model,
			CFrame.new(Vector3.new(face.X, floorY + 0.45, face.Z) - dir * 0.4) * facing,
			Vector3.new(run, 0.9, 0.8),
			theme.foot
		)
		prop(
			model,
			CFrame.new(Vector3.new(face.X, ceilingY - 0.5, face.Z) - dir * 0.4) * facing,
			Vector3.new(run, 1, 0.8),
			theme.trim
		)

		if isOpen(room, dir) then
			-- Door frame: two jambs, a lintel with a keystone, and a thin glow so doors are easy to
			-- find from across the room.
			local d = room.door / 2
			for _, s in { -1, 1 } do
				prop(
					model,
					CFrame.new(face - dir * 0.4 + side * s * (d + 0.75)) * facing,
					Vector3.new(1.5, room.door, 0.8),
					theme.trim
				)
				prop(
					model,
					CFrame.new(face - dir * 0.45 + side * s * (d + 0.1)) * facing,
					Vector3.new(0.14, room.door, 0.5),
					neon(theme.glow, 0.2)
				)
			end
			prop(
				model,
				CFrame.new(face - dir * 0.4 + Vector3.yAxis * (d + 0.75)) * facing,
				Vector3.new(room.door + 3, 1.5, 0.8),
				theme.trim
			)
			prop(
				model,
				CFrame.new(face - dir * 0.6 + Vector3.yAxis * (d + 0.9)) * facing,
				Vector3.new(2, 2, 1.1),
				theme.trim
			)
			prop(
				model,
				CFrame.new(face - dir * 1.1 + Vector3.yAxis * (d + 0.9)),
				Vector3.one * 0.8,
				neon(theme.glow),
				Enum.PartType.Ball
			)
		else
			-- Framed mural: a panel with a sun-and-waves emblem picked out in light.
			local scale = math.min(1, (room.height - 6) / 12)
			local at = face - dir * 0.2 + Vector3.yAxis * 2 * scale
			local frame = CFrame.new(at) * facing
			prop(model, frame, Vector3.new(15, 10, 0.4) * Vector3.new(scale, scale, 1), theme.mural)
			for _, s in { -1, 1 } do
				prop(model, frame * CFrame.new(s * 7.8 * scale, 0, -0.1), Vector3.new(0.8, 11 * scale, 0.7), theme.trim)
				prop(
					model,
					frame * CFrame.new(0, s * 5.2 * scale, -0.1),
					Vector3.new(14.8 * scale, 0.7, 0.7),
					theme.trim
				)
			end
			local emblem = frame * CFrame.new(0, 0.8 * scale, -0.35)
			ring(model, emblem * CFrame.Angles(math.pi / 2, 0, 0), 2 * scale, 0.3, neon(theme.glow, 0.1), 14)
			for i = 0, 5 do
				prop(
					model,
					emblem * CFrame.Angles(0, 0, i / 6 * math.pi * 2) * CFrame.new(0, 3 * scale, 0),
					Vector3.new(0.3, 1.1 * scale, 0.2),
					neon(theme.glow, 0.25)
				)
			end
			for i = -2, 2 do
				prop(
					model,
					emblem
						* CFrame.new(i * 2.4 * scale, -3.9 * scale, 0)
						* CFrame.Angles(0, 0, if i % 2 == 0 then 0.3 else -0.3),
					Vector3.new(2.5 * scale, 0.22, 0.2),
					neon(theme.glow, 0.35)
				)
			end
		end

		-- Pilasters at the corners of each wall tie the trim together.
		for _, s in { -1, 1 } do
			if dir.X ~= 0 then
				prop(
					model,
					CFrame.new(face - dir * 0.7 + side * s * (half - 0.7)),
					Vector3.new(1.4, room.height - 1.9, 1.4),
					theme.trim
				)
			end
		end
	end
end

-- Cover blocks (they keep their collision and sight blocking) get a themed body.
local function dressCover(ctx: Ctx, theme: Theme, themeName: string)
	local room, model = ctx.room, ctx.model
	local ceilingY = ctx.floorY + room.height
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		local x, z = part.Position.X, part.Position.Z
		if part.Name == "Pillar" then
			part.Transparency = 1
			column(model, CFrame.new(x, room.center.Y, z), 3.6, room.height, theme.trim)
			prop(model, CFrame.new(x, ctx.floorY + 0.75, z), Vector3.new(5, 1.5, 5), theme.wall)
			prop(model, CFrame.new(x, ceilingY - 0.75, z), Vector3.new(5, 1.5, 5), theme.wall)
			-- Light bands spiralling up.
			for i = 1, 3 do
				ring(model, CFrame.new(x, ctx.floorY + i * room.height / 4, z), 1.84, 0.16, neon(theme.glow, 0.3), 10)
			end
		elseif part.Name == "Crate" and themeName ~= "wreck" then
			style(part, theme.trim)
			local top = Vector3.new(x, part.Position.Y + part.Size.Y / 2, z)
			prop(model, CFrame.new(top - Vector3.yAxis * 0.25), Vector3.new(6.5, 0.6, 6.5), theme.wall)
			if themeName == "crystal" then
				item(ctx, "CrystalShard", top, function()
					crystals(ctx, CFrame.new(top), 1.2, theme.glow, 4)
				end)
			elseif themeName == "treasury" then
				coinPile(ctx, top, 1.2)
			elseif themeName == "temple" then
				urn(ctx, top, 1.1, look(M.Sandstone, 176, 116, 86))
			elseif themeName == "biolume" then
				glowCaps(ctx, top, 1, theme.glow)
			else
				branchCoral(ctx, top, 1.4)
			end
		end
	end
end

-- A low glowing plinth under every relic spot, like a museum display.
local function dressSpawns(ctx: Ctx, theme: Theme)
	for _, spawn in ctx.room.spawns do
		local base = Vector3.new(spawn.X, ctx.floorY, spawn.Z)
		column(ctx.model, CFrame.new(base + Vector3.yAxis * 0.2), 5, 0.4, theme.trim)
		column(ctx.model, CFrame.new(base + Vector3.yAxis * 0.45), 4, 0.1, neon(theme.glow, 0.45))
		column(ctx.model, CFrame.new(base + Vector3.yAxis * 0.5), 3.6, 0.2, theme.foot)
	end
end

local function light(ctx: Ctx, theme: Theme)
	local room = ctx.room
	local hang = room.height / 2 - 2.2
	local reach = room.halfWidth * 0.6
	local range = math.min(60, room.halfWidth * 1.35)
	for _, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1) } do
		local at = room.center + corner * reach + Vector3.yAxis * hang
		column(ctx.model, CFrame.new(at + Vector3.yAxis * 1.3), 0.18, 1.8, theme.trim)
		local lantern = ellipsoid(ctx.model, CFrame.new(at), Vector3.new(1.5, 1.9, 1.5), neon(theme.glow, 0.1))
		lantern.Name = "Lantern"
		ring(ctx.model, CFrame.new(at), 0.95, 0.16, theme.trim, 8)
		glowLight(lantern, theme.glow, range, 1.1)
	end
end

-- Dresses the room and returns the things on its floor that can be picked up.
function RoomDressing.dress(model: Instance, room: Room, random: Random, themeName: string): { FloorItem }
	local theme = THEMES[themeName] or THEMES.reef
	local ctx: Ctx = {
		items = {},
		model = model,
		room = room,
		random = random,
		floorY = room.center.Y - room.height / 2,
		glow = theme.glow,
	}
	skinStructure(model, theme)
	dressCover(ctx, theme, themeName)
	dressWalls(ctx, theme)
	dressSpawns(ctx, theme)
	light(ctx, theme)
	theme.grow(ctx)

	-- Small life everywhere: shells, starfish, stones and a bubbling vent.
	for i, at in floorSpots(ctx, 12, 1) do
		if i % 4 == 0 then
			starfish(ctx, CFrame.new(at), ctx.random:NextNumber(0.9, 1.4))
		elseif i % 4 == 1 then
			shell(ctx, at, ctx.random:NextNumber(0.8, 1.4))
		elseif i % 4 == 2 then
			boulder(ctx, at, ctx.random:NextNumber(0.4, 0.8))
		elseif i == 3 then
			bubbler(ctx, at)
		else
			anemone(ctx, at, 0.7)
		end
	end
	return ctx.items
end

-- The dive shaft: clean stone lining, trim bands, a guiding glow and a few hanging vines.
function RoomDressing.dressShaft(
	parent: Instance,
	walls: { Part },
	center: Vector3,
	size: number,
	bottomY: number,
	topY: number,
	random: Random
)
	local theme = THEMES.reef
	for _, wall in walls do
		style(wall, look(M.Limestone, 138, 156, 156))
	end
	local half = size / 2
	local height = topY - bottomY
	for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local side = dir:Cross(Vector3.yAxis)
		local facing = CFrame.lookAt(Vector3.zero, -dir)
		local run = if dir.X ~= 0 then size else size - 1.2
		for i, y in { bottomY + 0.6, topY - 1.8 } do
			local at = Vector3.new(center.X, y, center.Z) + dir * (half - 0.3)
			prop(parent, CFrame.new(at) * facing, Vector3.new(run, 1.2, 0.6), theme.trim)
			if i == 2 then
				local strip = Vector3.new(center.X, y - 0.85, center.Z) + dir * (half - 0.15)
				prop(parent, CFrame.new(strip) * facing, Vector3.new(size - 1.4, 0.25, 0.2), neon(theme.glow, 0.15))
			end
		end
		-- The ladder is on the -Z side: keep that wall bare.
		if dir.Z < 0 then
			continue
		end
		for _, along in { -0.3, 0.3 } do
			local at = Vector3.new(center.X, bottomY + height * 0.45, center.Z)
				+ dir * (half - 0.6)
				+ side * along * size
			local lamp = ellipsoid(parent, CFrame.new(at), Vector3.new(0.9, 1.4, 0.9), neon(theme.glow, 0.1))
			if along > 0 then
				glowLight(lamp, theme.glow, size * 0.9, 0.9)
			end
		end
		for i = 1, 3 do -- spaced out so strands never overlap
			local length = random:NextNumber(height * 0.2, height * 0.5)
			local at = Vector3.new(center.X, topY - 2.4 - length / 2, center.Z)
				+ dir * (half - 0.35)
				+ side * size * ((i - 2) * 0.27 + random:NextNumber(-0.06, 0.06))
			prop(parent, CFrame.new(at) * facing, Vector3.new(0.5, length, 0.15), pick(KELP, random))
		end
	end
end

return RoomDressing
