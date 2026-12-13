--!strict
-- Art pass over the surface hub (doc/07 §1: "bright afternoon, wooden docks, warm"): a stone
-- quay in a shallow harbor, a dive platform with a red and white flag, a market stall around the
-- sell counter, the shop building, two kiosks, lamp posts and a paved path out to each player base.
-- Everything the game code uses (spawn, shaft, ladder, SellCounter, ShopCounter, their prompts,
-- the floating labels and base plots) keeps its position and size; this only restyles those
-- parts and builds around them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HubConfig = require(ReplicatedStorage.Shared.Config.Hub)
local Sign = require(script.Parent.Sign)

local SurfaceDressing = {}

type Look = { material: Enum.Material, color: Color3 }

local function look(material: Enum.Material, r: number, g: number, b: number): Look
	return { material = material, color = Color3.fromRGB(r, g, b) }
end

local QUAY = look(Enum.Material.Cobblestone, 140, 134, 122)
local PLAZA = look(Enum.Material.Pavement, 176, 170, 158)
local BOARD = look(Enum.Material.SmoothPlastic, 22, 36, 46)
local RIM = look(Enum.Material.Concrete, 170, 164, 150)
local DECK = look(Enum.Material.WoodPlanks, 150, 110, 70)
local DARK_WOOD = look(Enum.Material.WoodPlanks, 92, 64, 42)
local HULL = look(Enum.Material.SmoothPlastic, 35, 62, 92)
local WHITE = look(Enum.Material.SmoothPlastic, 235, 235, 230)
local FLAG_RED = look(Enum.Material.Fabric, 200, 40, 40)
local FLAG_WHITE = look(Enum.Material.Fabric, 245, 245, 245)
local TANK = look(Enum.Material.Metal, 230, 190, 40)
local IRON = look(Enum.Material.Metal, 55, 58, 62)
local BRASS = look(Enum.Material.Metal, 181, 146, 66)
local ROPE = look(Enum.Material.Fabric, 170, 150, 110)
local COUNTER = look(Enum.Material.WoodPlanks, 130, 90, 55)
local COUNTER_TRIM = look(Enum.Material.Metal, 200, 170, 60) -- the "gold counter" players learn
local AWNING_A = look(Enum.Material.Fabric, 200, 170, 60)
local AWNING_B = look(Enum.Material.Fabric, 240, 236, 225)
local SHOP_WALL = look(Enum.Material.WoodPlanks, 46, 118, 122) -- the teal shop players learn
local SHOP_SIGN = look(Enum.Material.SmoothPlastic, 18, 52, 60)
local SHOP_ROOF = look(Enum.Material.Slate, 44, 60, 72)
local GOLD_COIN = look(Enum.Material.Foil, 235, 190, 70)
local PACK = look(Enum.Material.Fabric, 190, 110, 60)
local FIN = look(Enum.Material.SmoothPlastic, 240, 200, 50)
local PALM_TRUNK = look(Enum.Material.Wood, 150, 118, 82)
local PALM_LEAF = look(Enum.Material.Grass, 74, 142, 70)
local WEAPON_CANOPY = look(Enum.Material.Fabric, 190, 80, 90)
local POWER_CANOPY = look(Enum.Material.Fabric, 120, 90, 210)
local STEEL = look(Enum.Material.Metal, 205, 212, 222)
local CORAL = look(Enum.Material.SmoothPlastic, 255, 120, 130)
local SPARK = look(Enum.Material.Neon, 130, 220, 255)
local LAMP_GLOW = look(Enum.Material.Neon, 255, 228, 170)

local function style(part: BasePart, l: Look)
	part.Material = l.material
	part.Color = l.color
end

-- Scenery piece. `solid` ones block walking (crates, barrels); the rest are see-through to
-- movement so nothing traps a player or a spawn.
local function prop(
	parent: Instance,
	cframe: CFrame,
	size: Vector3,
	l: Look,
	shape: Enum.PartType?,
	solid: boolean?
): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = solid == true
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = true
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

-- Upright cylinder (Cylinder parts run along X).
local function column(parent: Instance, base: Vector3, diameter: number, height: number, l: Look, solid: boolean?): Part
	return prop(
		parent,
		CFrame.new(base + Vector3.yAxis * height / 2) * CFrame.Angles(0, 0, math.pi / 2),
		Vector3.new(height, diameter, diameter),
		l,
		Enum.PartType.Cylinder,
		solid
	)
end

local function ring(parent: Instance, center: CFrame, radius: number, thickness: number, l: Look)
	local count = 10
	for i = 1, count do
		local angle = i / count * math.pi * 2
		prop(
			parent,
			center * CFrame.Angles(0, angle, 0) * CFrame.new(radius, 0, 0),
			Vector3.new(thickness, thickness, 2 * math.pi * radius / count * 1.1),
			l
		)
	end
end

local function crate(parent: Instance, at: Vector3, size: number, yaw: number)
	local c = prop(
		parent,
		CFrame.new(at + Vector3.yAxis * size / 2) * CFrame.Angles(0, yaw, 0),
		Vector3.one * size,
		DARK_WOOD,
		nil,
		true
	)
	-- Plank bands so it reads as a crate, not a block.
	for _, y in { -0.3, 0.3 } do
		prop(parent, c.CFrame * CFrame.new(0, y * size, 0), Vector3.new(size + 0.1, 0.25, size + 0.1), DECK)
	end
end

local function barrel(parent: Instance, at: Vector3)
	column(parent, at, 2.4, 3.2, DARK_WOOD, true)
	for _, y in { 0.5, 2.7 } do
		column(parent, at + Vector3.yAxis * (y - 0.15), 2.55, 0.3, IRON)
	end
end

local function lampPost(parent: Instance, at: Vector3)
	column(parent, at, 0.5, 8, IRON, true)
	prop(parent, CFrame.new(at + Vector3.new(0, 8.2, 0)), Vector3.new(1.4, 0.3, 1.4), IRON)
	prop(parent, CFrame.new(at + Vector3.new(0, 7.4, 0)), Vector3.new(0.9, 1.2, 0.9), LAMP_GLOW)
end

-- Shallow harbor water around the quay. Kept above DiveService's dive depth (y -4), so wading
-- never starts a dive. The quay (a square `quayHalf` studs to a side of the origin) stays dry.
local function harbor(quayHalf: number, extent: number)
	local terrain = Workspace.Terrain
	-- Split the square [-extent, extent]² into strips around the quay, on a coarse grid.
	local step = 40
	for x = -extent, extent - step, step do
		for z = -extent, extent - step, step do
			local covered = x + step > -quayHalf and x < quayHalf and z + step > -quayHalf and z < quayHalf
			if not covered then
				local center = Vector3.new(x + step / 2, 0, z + step / 2)
				terrain:FillBlock(
					CFrame.new(center - Vector3.yAxis * 6),
					Vector3.new(step, 4, step),
					Enum.Material.Sand
				)
				terrain:FillBlock(
					CFrame.new(center - Vector3.yAxis * 2),
					Vector3.new(step, 4, step),
					Enum.Material.Water
				)
			end
		end
	end
end

-- A notice board on two posts along the plaza's north edge, facing the spawn (-Z). Returns
-- the board face part; callers put a SurfaceGui on its Front.
local function board(parent: Instance, x: number, width: number, height: number, name: string): Part
	local bottom = HubConfig.BoardBottom
	local center = Vector3.new(x, bottom + height / 2, HubConfig.BoardZ)
	local facing = CFrame.lookAt(center, center - Vector3.zAxis)
	local face = prop(parent, facing, Vector3.new(width, height, 0.4), BOARD, nil, true)
	face.Name = name
	prop(parent, facing * CFrame.new(0, 0, 0.35), Vector3.new(width + 1, height + 1, 0.3), DARK_WOOD, nil, true)
	prop(parent, facing * CFrame.new(0, height / 2 + 0.6, 0.1), Vector3.new(width + 1.6, 0.4, 1.2), DARK_WOOD)
	for _, side in { -1, 1 } do
		local foot = (facing * CFrame.new(side * (width / 2 + 0.3), 0, 0.6)).Position
		column(parent, Vector3.new(foot.X, 0, foot.Z), 0.6, bottom + height + 0.6, DARK_WOOD, true)
	end
	return face
end

local function surfaceFrame(part: BasePart): Frame
	local gui = Sign.surface(part, 30)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	return frame
end

local function textLabel(
	parent: Instance,
	text: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	font: Enum.Font,
	align: Enum.TextXAlignment?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = position
	l.Size = size
	l.Font = font
	l.TextScaled = true
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Text = text
	l.Parent = parent
	return l
end

local HOW_TO_PLAY = {
	"1  Press DIVE, swim down (C sinks)",
	"2  Hold E to take what you find",
	"3  Watch your air!",
	"4  Climb the yellow ladder to keep loot",
	"5  Sell at the gold stall, spend it at the SHOP",
}

export type Boards = { leaderboard: Part, current: Part }

local function buildBoards(parent: Instance): Boards
	local how = HubConfig.HowToPlay
	local howBoard = board(parent, how.x, how.width, how.height, "HowToPlayBoard")
	local frame = surfaceFrame(howBoard)
	textLabel(
		frame,
		"HOW TO PLAY",
		UDim2.fromScale(0, 0.04),
		UDim2.fromScale(1, 0.16),
		Color3.fromRGB(80, 220, 200),
		Enum.Font.GothamBlack
	)
	for i, line in HOW_TO_PLAY do
		textLabel(
			frame,
			line,
			UDim2.fromScale(0.05, 0.25 + (i - 1) * 0.145),
			UDim2.fromScale(0.9, 0.11),
			Color3.new(1, 1, 1),
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
	end

	local lb, cur = HubConfig.Leaderboard, HubConfig.Current
	return {
		leaderboard = board(parent, lb.x, lb.width, lb.height, "LeaderboardBoard"),
		current = board(parent, cur.x, cur.width, cur.height, "CurrentBoard"),
	}
end

-- The shop: a teal building open to the plaza (+Z), with a lit sign, striped awning and shelves of
-- what it sells. `counter` is the part with the prompt; everything else is scenery around it.
local function shopBuilding(parent: Instance, counter: BasePart)
	local at = CFrame.new(counter.Position.X, 0, counter.Position.Z)
	local width, wallHeight = 17, 8.4
	local back, front = -6.5, 2.5 -- the building's depth, from the counter's center
	local function box(x: number, y: number, z: number, size: Vector3, l: Look, solid: boolean?): Part
		return prop(parent, at * CFrame.new(x, y, z), size, l, nil, solid)
	end

	style(counter, DARK_WOOD)
	local cs = counter.Size
	box(0, cs.Y + 0.15, 0, Vector3.new(cs.X + 0.4, 0.3, cs.Z + 0.4), DECK)
	for i = -1, 1 do -- panels on the counter's front
		box(i * 2.5, 2.1, cs.Z / 2 + 0.05, Vector3.new(2, 2.6, 0.2), SHOP_WALL)
	end

	-- Shell: floor, back and side walls, corner posts, roof.
	box(0, 0.16, (back + front) / 2, Vector3.new(width - 0.2, 0.22, front - back - 0.2), DECK)
	box(0, wallHeight / 2, back, Vector3.new(width, wallHeight, 0.5), SHOP_WALL, true)
	for _, side in { -1, 1 } do
		box(
			side * (width / 2 - 0.25),
			wallHeight / 2,
			(back + front) / 2 + 0.25,
			Vector3.new(0.5, wallHeight, front - back - 0.5),
			SHOP_WALL,
			true
		)
		box(
			side * (width / 2 - 0.2),
			wallHeight / 2 - 0.1,
			front + 0.1,
			Vector3.new(0.9, wallHeight - 0.2, 0.9),
			DARK_WOOD,
			true
		)
	end
	box(0, wallHeight + 0.3, (back + front) / 2, Vector3.new(width + 1.4, 0.6, front - back + 1.6), SHOP_ROOF)

	-- The sign stands on the roof's front edge, between two big coins.
	local signY = wallHeight + 2.5
	local sign = prop(
		parent,
		CFrame.lookAt(
			(at * CFrame.new(0, signY, front + 0.2)).Position,
			(at * CFrame.new(0, signY, front + 1)).Position
		),
		Vector3.new(11, 3.4, 0.4),
		SHOP_SIGN
	)
	sign.Name = "ShopSign"
	box(0, signY, front - 0.15, Vector3.new(11.6, 4, 0.3), BRASS)
	Sign.line(
		Sign.surface(sign, 40),
		"SHOP",
		UDim2.fromScale(0.08, 0.1),
		UDim2.fromScale(0.84, 0.8),
		104,
		Color3.fromRGB(255, 226, 140),
		Enum.Font.GothamBlack
	)
	for _, side in { -1, 1 } do
		local coin = at * CFrame.new(side * 7.3, signY - 0.2, front + 0.1) * CFrame.Angles(0, math.pi / 2, 0)
		prop(parent, coin, Vector3.new(0.4, 2.8, 2.8), GOLD_COIN, Enum.PartType.Cylinder)
		prop(parent, coin, Vector3.new(0.52, 2, 2), BRASS, Enum.PartType.Cylinder)
		prop(parent, coin, Vector3.new(0.6, 1.1, 0.3), GOLD_COIN)
	end

	-- Striped awning over the counter, and lanterns under it.
	local stripes = 8
	for i = 1, stripes do
		local x = -width / 2 + (i - 0.5) * width / stripes
		prop(
			parent,
			at * CFrame.new(x, 8, front + 1.5) * CFrame.Angles(math.rad(12), 0, 0),
			Vector3.new(width / stripes, 0.2, 2.2),
			if i % 2 == 1 then SHOP_WALL else AWNING_B
		)
	end
	for _, side in { -1, 1 } do
		box(side * 7, 6.9, front + 1.2, Vector3.new(0.12, 1.2, 0.12), IRON)
		box(side * 7, 6, front + 1.2, Vector3.new(0.7, 0.9, 0.7), LAMP_GLOW)
	end

	-- Two shelves: air tanks, a helmet and sonar dish below; backpacks, fins and a tail above.
	for _, y in { 4, 5.9 } do
		box(0, y, back + 0.95, Vector3.new(width - 2.4, 0.2, 1.3), DARK_WOOD)
	end
	local shelf = back + 1
	for i = 0, 2 do
		column(parent, (at * CFrame.new(-6 + i * 0.9, 4.1, shelf)).Position, 0.7, 1.6, TANK)
	end
	prop(parent, at * CFrame.new(-2.2, 4.85, shelf), Vector3.one * 1.4, BRASS, Enum.PartType.Ball)
	box(-2.2, 4.85, shelf + 0.6, Vector3.new(0.7, 0.6, 0.3), SPARK)
	ring(parent, at * CFrame.new(0.6, 4.8, shelf) * CFrame.Angles(math.rad(70), 0, 0), 0.6, 0.14, STEEL)
	prop(parent, at * CFrame.new(0.6, 4.8, shelf), Vector3.one * 0.4, SPARK, Enum.PartType.Ball)
	for i = 0, 1 do -- lamps
		box(3 + i * 1.3, 4.45, shelf, Vector3.new(0.6, 0.7, 0.6), IRON)
		box(3 + i * 1.3, 4.45, shelf + 0.35, Vector3.new(0.4, 0.45, 0.2), LAMP_GLOW)
	end
	for i, size in { 0.9, 1.15, 1.4 } do -- backpacks, small to big
		local x = -6.2 + (i - 1) * 1.9
		box(x, 6 + size / 2, shelf, Vector3.new(size, size, 0.8), PACK)
		box(x, 6 + size * 0.36, shelf + 0.5, Vector3.new(size * 0.7, size * 0.45, 0.3), DECK)
		box(x, 6 + size * 0.86, shelf + 0.05, Vector3.new(size * 1.05, size * 0.22, 0.86), DARK_WOOD)
	end
	for i, x in { 0.2, 1.3 } do
		prop(
			parent,
			at * CFrame.new(x, 6.85, shelf) * CFrame.Angles(0, 0, math.rad(8 * (if i == 1 then 1 else -1))),
			Vector3.new(0.8, 1.6, 0.16),
			FIN
		)
	end
	prop(parent, at * CFrame.new(4.4, 6.6, shelf), Vector3.new(3, 0.9, 0.9), SHOP_WALL, Enum.PartType.Cylinder) -- a tail
	for _, side in { -1, 1 } do
		prop(
			parent,
			at * CFrame.new(6.1, 6.6 + side * 0.35, shelf) * CFrame.Angles(0, 0, math.rad(side * 35)),
			Vector3.new(1.2, 0.4, 0.14),
			SPARK
		)
	end

	crate(parent, (at * CFrame.new(-width / 2 - 2, 0, 0)).Position, 2.6, -0.3)
	crate(parent, (at * CFrame.new(-width / 2 - 2, 2.6, 0)).Position, 1.7, 0.4)
	barrel(parent, (at * CFrame.new(width / 2 + 1.8, 0, -1)).Position)
end

-- A shop kiosk around a station part: back wall, posts, a two-tone canopy in the station's
-- colour and whatever `stock(frame)` hangs up. `station` looks at its customers (-Z).
local function kiosk(parent: Instance, station: BasePart, canopy: Look, stock: (CFrame) -> ())
	local size = station.Size
	local base = station.CFrame * CFrame.new(0, -size.Y / 2, 0) -- on the ground
	style(station, DARK_WOOD)
	prop(
		parent,
		station.CFrame * CFrame.new(0, size.Y / 2 + 0.15, 0),
		Vector3.new(size.X + 0.4, 0.3, size.Z + 0.4),
		canopy
	)
	prop(parent, base * CFrame.new(0, 3.3, size.Z / 2 + 2), Vector3.new(size.X + 3, 6.6, 0.4), DECK, nil, true)
	for _, x in { -size.X / 2 - 1.2, size.X / 2 + 1.2 } do
		prop(parent, base * CFrame.new(x, 2.9, -size.Z / 2 - 1), Vector3.new(0.4, 5.8, 0.4), DARK_WOOD)
	end
	for i = 1, 4 do
		local x = -size.X / 2 - 1.5 + (i - 0.5) * (size.X + 3) / 4
		prop(
			parent,
			base * CFrame.new(x, 6.4, 0.2) * CFrame.Angles(math.rad(8), 0, 0),
			Vector3.new((size.X + 3) / 4, 0.2, size.Z + 5),
			if i % 2 == 0 then AWNING_B else canopy
		)
	end
	stock(base * CFrame.new(0, 0, size.Z / 2 + 1.7))
end

-- A palm between two bases: a leaning trunk and a crown of fronds.
local function palm(parent: Instance, at: Vector3, yaw: number)
	local frame = CFrame.new(at) * CFrame.Angles(0, yaw, 0)
	for i = 1, 4 do
		frame *= CFrame.Angles(math.rad(4), 0, 0)
		column(parent, (frame * CFrame.new(0, (i - 1) * 2.9, 0)).Position, 1.3 - i * 0.12, 3.1, PALM_TRUNK, true)
	end
	local crown = frame * CFrame.new(0, 11.6, 0)
	for i = 1, 7 do
		local frond = CFrame.new(crown.Position) * CFrame.Angles(0, i / 7 * math.pi * 2, 0)
		prop(
			parent,
			frond * CFrame.Angles(math.rad(12), 0, 0) * CFrame.new(0, 0.3, -1.9),
			Vector3.new(1.3, 0.15, 4),
			PALM_LEAF
		)
		prop(
			parent,
			frond * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 1.35, -4.9),
			Vector3.new(0.95, 0.15, 3.4),
			PALM_LEAF
		)
	end
end

export type Hub = {
	ground: { Part },
	shaftSize: number,
	boat: BasePart,
	counter: BasePart,
	shop: BasePart,
	weapons: BasePart,
	powerUps: BasePart,
	plots: { { x: number, z: number, angle: number } }, -- base plot centers
	plotSize: number,
	quayHalf: number, -- the ground plate's half-width
}

function SurfaceDressing.dress(parent: Instance, hub: Hub): Boards
	local folder = Instance.new("Folder")
	folder.Name = "SurfaceDressing"
	folder.Parent = parent

	for _, part in hub.ground do
		style(part, QUAY)
	end

	-- Stone rim around the shaft. The X sides run the full length and the Z sides fit between
	-- them, so the corners don't overlap (overlapping coplanar faces flicker).
	local half = hub.shaftSize / 2 + 1
	for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local length = if dir.X ~= 0 then hub.shaftSize + 4 else hub.shaftSize
		prop(
			folder,
			CFrame.lookAt(dir * half + Vector3.yAxis * 0.6, dir * half + Vector3.yAxis * 0.6 + dir),
			Vector3.new(length, 1.2, 2),
			RIM,
			nil,
			true
		)
	end

	-- Paved plaza around the shaft, in four slabs that leave the shaft and its rim open.
	local px, minZ, maxZ, inner = HubConfig.PlazaHalfX, HubConfig.PlazaMinZ, HubConfig.PlazaMaxZ, half + 1
	for _, slab in
		{
			{ -px, px, minZ, -inner },
			{ -px, px, inner, maxZ },
			{ -px, -inner, -inner, inner },
			{ inner, px, -inner, inner },
		}
	do
		local x0, x1, z0, z1 = slab[1], slab[2], slab[3], slab[4]
		prop(folder, CFrame.new((x0 + x1) / 2, 0.05, (z0 + z1) / 2), Vector3.new(x1 - x0, 0.1, z1 - z0), PLAZA)
	end

	local boards = buildBoards(folder)
	-- A paved path from the plaza out to each base plot, a kerb around the plot, and palms in the
	-- gaps between plots. Path tops sit just under the plaza's so the two never flicker.
	local shaftCenter = Vector3.zero
	for _, plot in hub.plots do
		local center = Vector3.new(plot.x, 0, plot.z)
		local outward = center.Unit
		local from, to = 37, center.Magnitude - hub.plotSize / 2
		local middle = outward * (from + to) / 2
		prop(
			folder,
			CFrame.lookAt(middle + Vector3.yAxis * 0.03, middle + Vector3.yAxis * 0.03 + outward),
			Vector3.new(9, 0.06, to - from),
			PLAZA
		)
		local frame = CFrame.lookAt(center, shaftCenter)
		prop(folder, frame * CFrame.new(0, 0.1, 0), Vector3.new(hub.plotSize + 3, 0.2, hub.plotSize + 3), RIM)
		for _, x in { -5.5, 5.5 } do
			lampPost(folder, (frame * CFrame.new(x, 0, -hub.plotSize / 2 - 4)).Position)
		end
		-- Halfway to each neighbouring step of the circle.
		for _, turn in { -30, 30 } do
			local between = CFrame.Angles(0, math.rad(turn), 0) * center
			if between.Z < center.Magnitude * 0.85 then
				palm(folder, between * 1.12, math.rad(plot.angle + turn))
			end
		end
	end

	-- Dive platform: the boat block becomes a deck with a hull band, rails, flag mast and gear.
	local boat = hub.boat
	style(boat, DECK)
	local bs, bc = boat.Size, boat.CFrame
	prop(folder, bc * CFrame.new(0, -0.3, 0), Vector3.new(bs.X + 0.4, bs.Y * 0.7, bs.Z + 0.4), HULL)
	-- White trim stripe just under the deck surface. Its top must not be level with the deck,
	-- or the two faces z-fight (flicker) across the whole deck.
	prop(folder, bc * CFrame.new(0, bs.Y / 2 - 0.25, 0), Vector3.new(bs.X + 0.5, 0.3, bs.Z + 0.5), WHITE)
	local deckY = bs.Y / 2
	for _, x in { -bs.X / 2 + 0.2, bs.X / 2 - 0.2 } do
		for z = -bs.Z / 2 + 0.5, bs.Z / 2 - 0.5, 3 do
			prop(folder, bc * CFrame.new(x, deckY + 1.1, z), Vector3.new(0.25, 2.2, 0.25), IRON)
		end
		prop(folder, bc * CFrame.new(x, deckY + 2.2, 0), Vector3.new(0.2, 0.2, bs.Z - 0.6), IRON)
	end
	prop(folder, bc * CFrame.new(0, deckY + 2.2, -bs.Z / 2 + 0.2), Vector3.new(bs.X - 0.4, 0.2, 0.2), IRON)
	-- Flag on a mast at the bow corner: red on top, white below.
	local mastBase = (bc * CFrame.new(bs.X / 2 - 1.2, deckY, -bs.Z / 2 + 1.2)).Position
	column(folder, mastBase, 0.35, 9, WHITE)
	prop(folder, CFrame.new(mastBase + Vector3.new(-1.7, 8.3, 0)), Vector3.new(3, 1, 0.1), FLAG_RED)
	prop(folder, CFrame.new(mastBase + Vector3.new(-1.7, 7.3, 0)), Vector3.new(3, 1, 0.1), FLAG_WHITE)
	-- Air tanks and a rope coil on deck.
	for i = 0, 2 do
		column(folder, (bc * CFrame.new(-bs.X / 2 + 1, deckY, -bs.Z / 2 + 1.2 + i * 0.9)).Position, 0.75, 2.4, TANK)
	end
	ring(folder, bc * CFrame.new(-bs.X / 2 + 1.4, deckY + 0.2, bs.Z / 2 - 1.4), 0.7, 0.3, ROPE)

	-- Market stall around the sell counter: wood with the familiar gold trim, striped awning.
	local counter = hub.counter
	style(counter, COUNTER)
	local cs, cc = counter.Size, counter.CFrame
	prop(folder, cc * CFrame.new(0, cs.Y / 2 + 0.15, 0), Vector3.new(cs.X + 0.4, 0.3, cs.Z + 0.4), COUNTER_TRIM)
	-- The hub parts are axis-aligned and stand on the ground (y 0).
	local stallBase = cc.Position - Vector3.yAxis * cc.Position.Y
	local awningY = 5.6 -- below the floating label at y 7
	for _, x in { -cs.X / 2 - 0.5, cs.X / 2 + 0.5 } do
		for _, z in { -cs.Z / 2 - 1.5, cs.Z / 2 + 1.5 } do
			prop(
				folder,
				CFrame.new(stallBase + Vector3.new(x, awningY / 2, z)),
				Vector3.new(0.4, awningY, 0.4),
				DARK_WOOD
			)
		end
	end
	local stripes = 5
	local awningDepth = cs.Z + 3.4
	for i = 1, stripes do
		local x = -cs.X / 2 - 0.9 + (i - 0.5) * (cs.X + 1.8) / stripes
		prop(
			folder,
			CFrame.new(stallBase + Vector3.new(x, awningY + 0.1, 0)) * CFrame.Angles(math.rad(8), 0, 0),
			Vector3.new((cs.X + 1.8) / stripes, 0.2, awningDepth),
			if i % 2 == 1 then AWNING_A else AWNING_B
		)
	end
	crate(folder, stallBase + Vector3.new(cs.X / 2 + 3.5, 0, -3), 2.6, 0.2)
	crate(folder, stallBase + Vector3.new(cs.X / 2 + 3.5, 2.6, -3), 1.8, 0.7)
	barrel(folder, stallBase + Vector3.new(cs.X / 2 + 4, 0, 3))

	shopBuilding(folder, hub.shop)

	-- Weapon kiosk: blades and a harpoon on the back wall.
	kiosk(folder, hub.weapons, WEAPON_CANOPY, function(wall)
		for i, x in { -3.4, -1.7 } do
			local blade = wall * CFrame.new(x, 4, 0) * CFrame.Angles(0, 0, math.rad(if i == 1 then 18 else -18))
			prop(folder, blade * CFrame.new(0, 0.6, 0), Vector3.new(0.4, 2.8, 0.12), if i == 1 then STEEL else CORAL)
			prop(folder, blade * CFrame.new(0, -0.85, 0), Vector3.new(1.1, 0.2, 0.25), BRASS)
			prop(folder, blade * CFrame.new(0, -1.3, 0), Vector3.new(0.22, 0.8, 0.22), DARK_WOOD)
		end
		local shaft = wall * CFrame.new(1.8, 3.9, 0)
		prop(folder, shaft, Vector3.new(4.2, 0.22, 0.22), STEEL)
		prop(folder, shaft * CFrame.new(-1.2, -0.45, 0), Vector3.new(1.6, 0.6, 0.4), IRON)
		for _, y in { -0.35, 0, 0.35 } do
			prop(folder, shaft * CFrame.new(2.3, y, 0), Vector3.new(0.9, 0.12, 0.12), BRASS)
		end
	end)
	-- Power-up bench: a coil, batteries and a pair of jets.
	kiosk(folder, hub.powerUps, POWER_CANOPY, function(wall)
		for i = 0, 3 do
			ring(folder, wall * CFrame.new(-2.6, 2.6 + i * 0.6, 0.1), 0.55, 0.16, BRASS)
		end
		prop(folder, wall * CFrame.new(-2.6, 5, 0.1), Vector3.one * 0.9, SPARK, Enum.PartType.Ball)
		for i = 0, 2 do
			local cell = wall * CFrame.new(-0.4 + i * 0.9, 3.6, 0)
			prop(folder, cell, Vector3.new(0.65, 1.7, 0.4), IRON)
			prop(folder, cell * CFrame.new(0, 0.2, -0.12), Vector3.new(0.4, 0.9, 0.3), SPARK)
		end
		for _, x in { 2.6, 3.6 } do
			prop(folder, wall * CFrame.new(x, 3.9, 0), Vector3.new(0.75, 2.2, 0.6), TANK)
			prop(folder, wall * CFrame.new(x, 2.6, 0), Vector3.new(0.5, 0.5, 0.4), SPARK)
		end
	end)

	-- Lamp posts along the walkways (no lights: neon heads only, for performance).
	for _, at in
		{
			Vector3.new(-17, 0, -9),
			Vector3.new(17, 0, -9),
			Vector3.new(-17, 0, 22),
			Vector3.new(17, 0, 22),
			Vector3.new(-px + 2, 0, minZ + 2),
			Vector3.new(px - 2, 0, minZ + 2),
			Vector3.new(-px + 2, 0, maxZ - 2),
			Vector3.new(px - 2, 0, maxZ - 2),
		}
	do
		lampPost(folder, at)
	end

	-- Bollards and a rope coil near the quay's front edge.
	for x = -30, 30, 15 do
		column(folder, Vector3.new(x, 0, -hub.quayHalf + 3), 1.2, 1.6, IRON, true)
	end

	harbor(hub.quayHalf, 600)
	return boards
end

return SurfaceDressing
