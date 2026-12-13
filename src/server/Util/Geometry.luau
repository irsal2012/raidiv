--!strict
-- Grey-box building helpers for the zone and its shaft.

local Workspace = game:GetService("Workspace")

local Geometry = {}

-- Walls, floors and ceilings are this thick.
Geometry.WALL = 2

-- Rotates a panel to lie flat (thickness along world Y).
Geometry.FLAT = CFrame.Angles(math.rad(90), 0, 0)

function Geometry.block(parent: Instance, cframe: CFrame, size: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Material = Enum.Material.Slate
	part.Color = Color3.fromRGB(90, 96, 100)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Flat panel: local X = width, local Y = height, local Z = thickness. Optional centered hole.
-- Returns the parts, so callers can restyle them.
function Geometry.panel(
	parent: Instance,
	cframe: CFrame,
	width: number,
	height: number,
	holeWidth: number,
	holeHeight: number,
	thickness: number?
): { Part }
	local wall = thickness or Geometry.WALL
	if holeWidth <= 0 then
		return { Geometry.block(parent, cframe, Vector3.new(width, height, wall)) }
	end
	local sideWidth = (width - holeWidth) / 2
	local capHeight = (height - holeHeight) / 2
	local sideX = (holeWidth + sideWidth) / 2
	local capY = (holeHeight + capHeight) / 2
	return {
		Geometry.block(parent, cframe * CFrame.new(-sideX, 0, 0), Vector3.new(sideWidth, height, wall)),
		Geometry.block(parent, cframe * CFrame.new(sideX, 0, 0), Vector3.new(sideWidth, height, wall)),
		Geometry.block(parent, cframe * CFrame.new(0, capY, 0), Vector3.new(holeWidth, capHeight, wall)),
		Geometry.block(parent, cframe * CFrame.new(0, -capY, 0), Vector3.new(holeWidth, capHeight, wall)),
	}
end

-- Four walls around a vertical square shaft of inner width `size`, from bottomY to topY. The X
-- walls run corner to corner and the Z walls fit between them, so no two faces share a plane
-- (overlapping faces flicker). Stop topY at the underside of the ground slab, not its top.
function Geometry.shaft(parent: Instance, center: Vector3, size: number, bottomY: number, topY: number): { Part }
	local wall = Geometry.WALL
	local parts = {}
	for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local wallCenter = Vector3.new(center.X, (bottomY + topY) / 2, center.Z) + dir * (size / 2 + wall / 2)
		local width = if dir.X ~= 0 then size + wall * 2 else size
		local part = Geometry.block(
			parent,
			CFrame.lookAt(wallCenter, wallCenter + dir),
			Vector3.new(width, topY - bottomY, wall)
		)
		part.Name = "ShaftWall"
		table.insert(parts, part)
	end
	return parts
end

-- Fills a square shaft with water whose surface lies flat. Terrain water rounds off near its
-- edges, so a pool exactly as wide as the hole bulges into a lump. This one runs OVERFILL studs
-- past the hole on every side, where the ground slab (top at groundY) hides the rounded edge,
-- and only the flat middle shows. The surface sits just under the ground so it can't poke up.
local OVERFILL = 8
Geometry.WATER_DROP = 1
function Geometry.floodShaft(center: Vector3, size: number, bottomY: number, groundY: number)
	local topY = groundY - Geometry.WATER_DROP
	Workspace.Terrain:FillBlock(
		CFrame.new(center.X, (bottomY + topY) / 2, center.Z),
		Vector3.new(size + OVERFILL * 2, topY - bottomY, size + OVERFILL * 2),
		Enum.Material.Water
	)
end

-- A closed room with its own walls, all inside the given outer size: floor and ceiling slabs
-- of `outer` x `outer`, and walls `wall` thick standing between them. X walls run corner to
-- corner and Z walls fit between, so nothing overlaps anywhere. `door(dir)` is the size of the
-- centered doorway on that side (0 = solid), `shaftHole` the hole in the ceiling (0 = none).
function Geometry.room(
	parent: Instance,
	center: Vector3,
	outer: number,
	height: number,
	wall: number,
	door: (dir: Vector3) -> number,
	shaftHole: number
)
	local slab = Geometry.WALL
	local function tag(parts: { Part }, name: string)
		for _, part in parts do
			part.Name = name
		end
	end
	local rise = Vector3.yAxis * (height / 2 + slab / 2)
	tag(Geometry.panel(parent, CFrame.new(center - rise) * Geometry.FLAT, outer, outer, 0, 0), "Floor")
	tag(
		Geometry.panel(parent, CFrame.new(center + rise) * Geometry.FLAT, outer, outer, shaftHole, shaftHole),
		"Ceiling"
	)
	for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local wallCenter = center + dir * (outer / 2 - wall / 2)
		local width = if dir.X ~= 0 then outer else outer - wall * 2
		local hole = door(dir)
		tag(
			Geometry.panel(parent, CFrame.lookAt(wallCenter, wallCenter + dir), width, height, hole, hole, wall),
			"Wall"
		)
	end
end

-- Climbable TrussPart from bottomY to topY at `position` (X/Z). TrussPart sizes snap to
-- multiples of 2, so the height is rounded up to an even number.
function Geometry.ladder(parent: Instance, position: Vector3, bottomY: number, topY: number): TrussPart
	local height = math.ceil((topY - bottomY) / 2) * 2
	local ladder = Instance.new("TrussPart")
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, height, 2)
	ladder.CFrame = CFrame.new(position.X, bottomY + height / 2, position.Z)
	ladder.Color = Color3.fromRGB(230, 180, 40)
	ladder.Parent = parent
	return ladder
end

return Geometry
