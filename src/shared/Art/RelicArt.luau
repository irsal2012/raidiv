--!strict
-- Relic models (doc/07 §4): every relic built from a handful of parts, so a compass looks like
-- a compass. Shared: the server places them in the world, the client draws them as item icons. Models are drawn in a unit box and scaled to the relic's old cube size,
-- so pickup range, prompts and spacing are unchanged. Rarity reads from a shimmering ring
-- under world relics (plus the glow light RelicService adds); mutations restyle the whole model
-- as doc/07 §2 describes. Unknown relic keys fall back to the old grey-box shape.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Palette = require(Config:WaitForChild("Palette"))
local Relics = require(Config:WaitForChild("Relics"))

local RelicArt = {}

type Look = { material: Enum.Material, color: Color3, transparency: number? }

local function look(material: Enum.Material, r: number, g: number, b: number, transparency: number?): Look
	return { material = material, color = Color3.fromRGB(r, g, b), transparency = transparency }
end

local BRASS = look(Enum.Material.Metal, 181, 146, 66)
local RUST = look(Enum.Material.CorrodedMetal, 130, 78, 48)
local SILVER = look(Enum.Material.Metal, 196, 200, 206)
local GOLD = look(Enum.Material.Foil, 220, 180, 70)
local COPPER = look(Enum.Material.Metal, 190, 112, 70)
local BRONZE = look(Enum.Material.Metal, 160, 110, 60)
local IRON = look(Enum.Material.Metal, 70, 72, 76)
local WOOD = look(Enum.Material.Wood, 120, 82, 50)
local DARKWOOD = look(Enum.Material.WoodPlanks, 80, 55, 35)
local PORCELAIN = look(Enum.Material.SmoothPlastic, 236, 236, 228)
local BLUEPAINT = look(Enum.Material.SmoothPlastic, 60, 90, 160)
local GLASS = look(Enum.Material.Glass, 150, 210, 200, 0.35)
local GREENGLASS = look(Enum.Material.Glass, 70, 140, 90, 0.3)
local JADE = look(Enum.Material.Glass, 70, 170, 120, 0.1)
local LEATHER = look(Enum.Material.Fabric, 92, 58, 36)
local PAPER = look(Enum.Material.SmoothPlastic, 220, 210, 180)
local ROPE = look(Enum.Material.Fabric, 170, 150, 110)
local BLACK = look(Enum.Material.SmoothPlastic, 25, 25, 28)
local AQUA_GEM = look(Enum.Material.Neon, 90, 230, 220)
local PURPLE_GEM = look(Enum.Material.Neon, 160, 90, 255)
local GOLD_GLOW = look(Enum.Material.Neon, 255, 205, 90)
local ROSE_GLOW = look(Enum.Material.Neon, 255, 120, 170)
local ELECTRIC = look(Enum.Material.Neon, 150, 220, 255)
local DARK_STONE = look(Enum.Material.Slate, 74, 84, 88)
local ABYSS = look(Enum.Material.SmoothPlastic, 18, 16, 28)
local ROCKY = look(Enum.Material.Rock, 92, 100, 98)
local IVORY = look(Enum.Material.SmoothPlastic, 232, 224, 200)

-- Drawing kit. All sizes and offsets are in the unit box; `s` scales them to the world.
type Kit = {
	box: (Look, Vector3, CFrame?) -> BasePart,
	cyl: (Look, number, number, CFrame?) -> BasePart, -- diameter, height (along Y)
	ball: (Look, number, CFrame?) -> BasePart,
	ell: (Look, Vector3, CFrame?) -> BasePart,
	wedge: (Look, Vector3, CFrame?) -> BasePart,
	ring: (Look, number, number, CFrame?, number?) -> (), -- radius, thickness, frame (ring in its XZ plane)
}

local function newKit(model: Model, s: number): Kit
	local function make(l: Look, size: Vector3, cf: CFrame?, shape: Enum.PartType?, mesh: Enum.MeshType?): BasePart
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if shape then
			part.Shape = shape
		end
		part.Size = size * s
		local frame = cf or CFrame.identity
		part.CFrame = frame.Rotation + frame.Position * s
		part.Material = l.material
		part.Color = l.color
		part.Transparency = l.transparency or 0
		if mesh then
			local special = Instance.new("SpecialMesh")
			special.MeshType = mesh
			special.Parent = part
		end
		part.Parent = model
		return part
	end
	local kit = {} :: Kit
	kit.box = function(l, size, cf)
		return make(l, size, cf)
	end
	kit.cyl = function(l, diameter, height, cf)
		-- Cylinder parts run along X; turn them upright.
		return make(
			l,
			Vector3.new(height, diameter, diameter),
			(cf or CFrame.identity) * CFrame.Angles(0, 0, math.pi / 2),
			Enum.PartType.Cylinder
		)
	end
	kit.ball = function(l, diameter, cf)
		return make(l, Vector3.one * diameter, cf, Enum.PartType.Ball)
	end
	kit.ell = function(l, size, cf)
		return make(l, size, cf, nil, Enum.MeshType.Sphere)
	end
	kit.wedge = function(l, size, cf)
		return make(l, size, cf, Enum.PartType.Wedge)
	end
	kit.ring = function(l, radius, thickness, cf, segments)
		local count = segments or 10
		local length = 2 * math.pi * radius / count * 1.08
		for i = 1, count do
			local angle = i / count * math.pi * 2
			local at = (cf or CFrame.identity) * CFrame.Angles(0, angle, 0) * CFrame.new(radius, 0, 0)
			make(l, Vector3.new(thickness, thickness, length), at)
		end
	end
	return kit
end

local up = CFrame.new
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- Builders --------------------------------------------------------------------------------------

local function compass(k: Kit, case: Look, face: Look)
	k.cyl(case, 0.9, 0.22, up(0, -0.2, 0))
	k.cyl(face, 0.72, 0.04, up(0, -0.08, 0))
	k.box(BLUEPAINT, Vector3.new(0.6, 0.03, 0.07), up(0, -0.05, 0) * rot(0, 35, 0))
	k.ball(case, 0.14, up(0, -0.2, -0.48))
	k.ring(case, 0.08, 0.03, up(0, -0.2, -0.58) * rot(90, 0, 0), 6)
end

local function watch(k: Kit, case: Look)
	k.cyl(case, 0.8, 0.2, up(0, -0.25, 0))
	k.cyl(PORCELAIN, 0.64, 0.04, up(0, -0.14, 0))
	k.box(BLACK, Vector3.new(0.03, 0.02, 0.26), up(0, -0.11, -0.1))
	k.box(BLACK, Vector3.new(0.2, 0.02, 0.03), up(0.09, -0.11, 0))
	k.cyl(case, 0.12, 0.12, up(0, -0.25, -0.45) * rot(90, 0, 0))
	k.ring(case, 0.09, 0.035, up(0, -0.25, -0.58) * rot(90, 0, 0), 6)
end

-- A potbellied jar with a painted band.
local function urnShape(k: Kit, body: Look, band: Look)
	k.cyl(body, 0.45, 0.12, up(0, -0.44, 0))
	k.ell(body, Vector3.new(0.8, 0.8, 0.8), up(0, -0.08, 0))
	k.cyl(band, 0.81, 0.07, up(0, -0.08, 0))
	k.cyl(body, 0.34, 0.24, up(0, 0.36, 0))
	k.cyl(body, 0.5, 0.07, up(0, 0.47, 0))
end

-- A pearl resting on a little shell, with a sheen around it.
local function pearl(k: Kit, body: Look, sheen: Look, size: number)
	k.ell(IVORY, Vector3.new(0.95, 0.16, 0.8), up(0, -0.42, 0))
	k.ell(look(Enum.Material.SmoothPlastic, 255, 205, 205), Vector3.new(0.75, 0.12, 0.6), up(0, -0.37, 0))
	k.ball(body, size, up(0, -0.34 + size / 2, 0))
	k.ball(sheen, size * 1.12, up(0, -0.34 + size / 2, 0))
	k.ball(look(Enum.Material.Neon, 255, 255, 255, 0.2), size * 0.2, up(-size * 0.24, -0.2 + size * 0.72, -size * 0.3))
end

local MODELS: { [string]: (Kit) -> () } = {
	RustyCompass = function(k)
		compass(k, RUST, look(Enum.Material.Glass, 190, 200, 180, 0.2))
	end,
	CrackedTeacup = function(k)
		k.cyl(PORCELAIN, 1, 0.06, up(0, -0.42, 0))
		k.cyl(PORCELAIN, 0.62, 0.42, up(0, -0.2, 0))
		k.cyl(look(Enum.Material.SmoothPlastic, 90, 70, 50), 0.54, 0.02, up(0, 0.01, 0))
		k.cyl(BLUEPAINT, 0.64, 0.06, up(0, -0.1, 0))
		k.ring(PORCELAIN, 0.12, 0.05, up(0.36, -0.2, 0) * rot(90, 0, 0), 6)
	end,
	BentSpoon = function(k)
		k.box(SILVER, Vector3.new(0.08, 0.04, 0.5), up(0, -0.4, 0.22))
		k.box(SILVER, Vector3.new(0.08, 0.04, 0.35), up(0, -0.3, -0.15) * rot(25, 0, 0))
		k.ell(SILVER, Vector3.new(0.34, 0.1, 0.44), up(0, -0.22, -0.45) * rot(25, 0, 0))
	end,
	GlassFloat = function(k)
		k.ball(GREENGLASS, 0.85)
		k.ring(ROPE, 0.43, 0.04)
		k.ring(ROPE, 0.43, 0.04, rot(90, 0, 0))
	end,
	CopperCoin = function(k)
		k.cyl(COPPER, 0.9, 0.12, up(0, -0.44, 0))
		k.cyl(look(Enum.Material.Metal, 150, 88, 55), 0.6, 0.14, up(0, -0.43, 0))
	end,
	BrokenPocketWatch = function(k)
		watch(k, SILVER)
		k.box(BLACK, Vector3.new(0.5, 0.01, 0.02), up(0, -0.115, 0) * rot(0, 60, 0)) -- crack
	end,
	SodaBottle = function(k)
		k.cyl(GREENGLASS, 0.45, 0.55, up(0, -0.2, 0))
		k.ball(GREENGLASS, 0.45, up(0, 0.08, 0))
		k.cyl(GREENGLASS, 0.18, 0.3, up(0, 0.3, 0))
		k.cyl(RUST, 0.2, 0.05, up(0, 0.46, 0))
	end,
	FishingReel = function(k)
		k.cyl(IRON, 0.8, 0.08, up(-0.2, 0, 0) * rot(0, 0, 90))
		k.cyl(IRON, 0.8, 0.08, up(0.2, 0, 0) * rot(0, 0, 90))
		k.cyl(ROPE, 0.55, 0.36, rot(0, 0, 90))
		k.box(BRASS, Vector3.new(0.06, 0.4, 0.06), up(0.28, 0.12, 0))
		k.cyl(DARKWOOD, 0.1, 0.18, up(0.36, 0.3, 0) * rot(0, 0, 90))
	end,
	RopeCleat = function(k)
		k.box(IRON, Vector3.new(0.3, 0.12, 0.3), up(0, -0.44, 0))
		k.box(IRON, Vector3.new(0.14, 0.3, 0.14), up(0, -0.25, 0))
		k.box(IRON, Vector3.new(1, 0.14, 0.18), up(0, -0.08, 0))
		k.ring(ROPE, 0.14, 0.06, up(0.25, -0.08, 0) * rot(0, 0, 90), 6)
	end,
	OldBoot = function(k)
		k.box(LEATHER, Vector3.new(0.34, 0.55, 0.38), up(0, -0.05, 0.15))
		k.box(LEATHER, Vector3.new(0.34, 0.25, 0.7), up(0, -0.32, -0.02))
		k.box(BLACK, Vector3.new(0.36, 0.06, 0.74), up(0, -0.47, -0.02))
		k.box(DARKWOOD, Vector3.new(0.36, 0.06, 0.4), up(0, 0.2, 0.15))
	end,
	BrassBell = function(k)
		k.cyl(BRASS, 0.9, 0.12, up(0, -0.42, 0))
		k.cyl(BRASS, 0.75, 0.25, up(0, -0.25, 0))
		k.cyl(BRASS, 0.55, 0.3, up(0, 0.02, 0))
		k.ell(BRASS, Vector3.new(0.55, 0.3, 0.55), up(0, 0.17, 0))
		k.ring(BRASS, 0.1, 0.05, up(0, 0.38, 0) * rot(90, 0, 0), 6)
	end,
	HarborLantern = function(k)
		k.box(IRON, Vector3.new(0.6, 0.1, 0.6), up(0, -0.45, 0))
		k.cyl(look(Enum.Material.Glass, 200, 230, 210, 0.4), 0.45, 0.55, up(0, -0.13, 0))
		for _, x in { -0.26, 0.26 } do
			for _, z in { -0.26, 0.26 } do
				k.box(IRON, Vector3.new(0.05, 0.6, 0.05), up(x, -0.13, z))
			end
		end
		k.wedge(IRON, Vector3.new(0.6, 0.2, 0.3), up(0, 0.26, 0.15))
		k.wedge(IRON, Vector3.new(0.6, 0.2, 0.3), up(0, 0.26, -0.15) * rot(0, 180, 0))
		k.ring(IRON, 0.1, 0.04, up(0, 0.44, 0) * rot(90, 0, 0), 6)
	end,
	WheelSpoke = function(k)
		k.cyl(WOOD, 0.18, 1, rot(0, 0, 80))
		k.ball(WOOD, 0.26, up(-0.42, -0.08, 0))
		k.cyl(DARKWOOD, 0.26, 0.12, up(0.1, 0.02, 0) * rot(0, 0, 80))
		k.cyl(BRASS, 0.24, 0.06, up(0.3, 0.05, 0) * rot(0, 0, 80))
	end,
	PorcelainVase = function(k)
		k.cyl(PORCELAIN, 0.4, 0.1, up(0, -0.45, 0))
		k.ell(PORCELAIN, Vector3.new(0.75, 0.6, 0.75), up(0, -0.12, 0))
		k.cyl(PORCELAIN, 0.3, 0.35, up(0, 0.3, 0))
		k.cyl(PORCELAIN, 0.42, 0.05, up(0, 0.47, 0))
		k.cyl(BLUEPAINT, 0.76, 0.08, up(0, -0.12, 0))
	end,
	SilverLocket = function(k)
		k.ell(SILVER, Vector3.new(0.6, 0.72, 0.16), up(0, -0.05, 0))
		k.ell(look(Enum.Material.Metal, 150, 155, 165), Vector3.new(0.4, 0.5, 0.18), up(0, -0.05, 0))
		k.ring(SILVER, 0.18, 0.03, up(0, 0.42, 0) * rot(90, 0, 0), 8)
	end,
	TelegraphKey = function(k)
		k.box(DARKWOOD, Vector3.new(0.9, 0.15, 0.5), up(0, -0.42, 0))
		k.box(BRASS, Vector3.new(0.7, 0.06, 0.1), up(0.05, -0.25, 0) * rot(0, 0, -6))
		k.box(BRASS, Vector3.new(0.12, 0.14, 0.12), up(-0.25, -0.3, 0))
		k.cyl(BLACK, 0.22, 0.1, up(0.4, -0.17, 0))
		k.cyl(BRASS, 0.12, 0.08, up(0.25, -0.31, 0.15))
	end,
	HelmetVisor = function(k)
		k.ell(BRASS, Vector3.new(0.9, 0.85, 0.9))
		k.cyl(GLASS, 0.48, 0.08, up(0, 0, -0.43) * rot(90, 0, 0))
		k.ring(BRASS, 0.26, 0.06, up(0, 0, -0.45) * rot(90, 0, 0), 10)
		for _, x in { -0.3, 0.3 } do
			k.ball(BRASS, 0.1, up(x, 0.25, -0.35))
		end
	end,
	CannonBall = function(k)
		k.ball(IRON, 0.95)
		k.cyl(BLACK, 0.14, 0.04, up(0, 0.47, 0))
	end,
	SilverChalice = function(k)
		k.cyl(SILVER, 0.55, 0.06, up(0, -0.46, 0))
		k.cyl(SILVER, 0.1, 0.4, up(0, -0.23, 0))
		k.ball(SILVER, 0.18, up(0, -0.12, 0))
		k.cyl(SILVER, 0.34, 0.12, up(0, 0.02, 0))
		k.cyl(SILVER, 0.6, 0.35, up(0, 0.25, 0))
		k.cyl(PURPLE_GEM, 0.12, 0.62, up(0, 0.22, 0) * rot(90, 0, 0))
	end,
	CaptainsLogbook = function(k)
		k.box(LEATHER, Vector3.new(0.75, 0.22, 0.95), up(0, -0.38, 0))
		k.box(PAPER, Vector3.new(0.68, 0.16, 0.9), up(0.04, -0.38, 0))
		k.box(BRASS, Vector3.new(0.06, 0.24, 0.3), up(0.38, -0.38, 0))
	end,
	GoldPocketWatch = function(k)
		watch(k, GOLD)
	end,
	Figurehead = function(k)
		k.ell(WOOD, Vector3.new(0.35, 0.4, 0.35), up(0, 0.3, -0.25))
		k.box(look(Enum.Material.Wood, 70, 45, 30), Vector3.new(0.4, 0.2, 0.2), up(0, 0.35, -0.1)) -- hair
		k.wedge(WOOD, Vector3.new(0.4, 0.6, 0.45), up(0, -0.05, -0.05) * rot(0, 180, 0))
		k.wedge(look(Enum.Material.Wood, 60, 110, 110), Vector3.new(0.35, 0.3, 0.6), up(0, -0.35, 0.25))
		k.wedge(look(Enum.Material.Wood, 60, 110, 110), Vector3.new(0.5, 0.12, 0.25), up(0, -0.42, 0.5))
	end,
	BronzeAstrolabe = function(k)
		k.ring(BRONZE, 0.4, 0.06, rot(90, 0, 0), 12)
		k.ring(BRONZE, 0.4, 0.05, rot(90, 90, 0), 12)
		k.ring(BRONZE, 0.3, 0.04, rot(30, 0, 0), 10)
		k.ball(BRONZE, 0.16)
		k.cyl(BRONZE, 0.3, 0.06, up(0, -0.46, 0))
	end,
	JadeCompass = function(k)
		compass(k, JADE, look(Enum.Material.SmoothPlastic, 225, 230, 215))
	end,
	CaptainsSextant = function(k)
		k.wedge(BRASS, Vector3.new(0.06, 0.7, 0.6), up(0, 0, 0))
		k.ring(BRASS, 0.42, 0.05, up(0, -0.1, 0) * rot(0, 0, 90), 12)
		k.cyl(BRASS, 0.12, 0.55, up(0.08, 0.15, -0.1) * rot(90, 0, 0))
		k.box(DARKWOOD, Vector3.new(0.1, 0.3, 0.1), up(-0.1, -0.2, 0.2))
		k.cyl(GLASS, 0.1, 0.02, up(0.08, 0.15, -0.38) * rot(90, 0, 0))
	end,
	BellClapper = function(k)
		k.ball(IRON, 0.62, up(0, -0.18, 0))
		k.cyl(IRON, 0.14, 0.55, up(0, 0.3, 0))
		k.ring(IRON, 0.1, 0.05, up(0, 0.6, 0) * rot(90, 0, 0), 6)
	end,
	MayorsSeal = function(k)
		k.cyl(BRONZE, 0.8, 0.12, up(0, -0.44, 0))
		k.cyl(BRONZE, 0.25, 0.4, up(0, -0.18, 0))
		k.ball(DARKWOOD, 0.34, up(0, 0.1, 0))
		k.cyl(look(Enum.Material.Metal, 120, 80, 45), 0.55, 0.13, up(0, -0.43, 0))
	end,
	ClockworkSquid = function(k)
		k.ell(COPPER, Vector3.new(0.45, 0.7, 0.45), up(0, 0.1, 0))
		k.ball(GLASS, 0.14, up(0.12, 0.05, -0.2))
		k.ball(GLASS, 0.14, up(-0.12, 0.05, -0.2))
		for i = 1, 6 do
			local angle = i / 6 * 360
			k.box(BRASS, Vector3.new(0.06, 0.05, 0.45), rot(0, angle, 0) * up(0, -0.35, -0.2) * rot(-25, 0, 0))
		end
		k.box(BRASS, Vector3.new(0.05, 0.2, 0.2), up(0, 0.35, 0.25))
	end,
	DrownedCrown = function(k)
		k.ring(GOLD, 0.38, 0.12, up(0, -0.35, 0), 12)
		for i = 1, 6 do
			local angle = i / 6 * 360
			k.wedge(GOLD, Vector3.new(0.12, 0.35, 0.16), rot(0, angle, 0) * up(0, -0.12, -0.38))
			k.ball(if i % 2 == 0 then AQUA_GEM else PURPLE_GEM, 0.1, rot(0, angle + 30, 0) * up(0, -0.35, -0.44))
		end
	end,
	HarborHeart = function(k)
		k.ell(AQUA_GEM, Vector3.new(0.45, 0.6, 0.45))
		k.ell(look(Enum.Material.Glass, 120, 220, 230, 0.55), Vector3.new(0.7, 0.9, 0.7))
		k.ring(GOLD, 0.37, 0.04, CFrame.identity, 12)
		k.ring(GOLD, 0.37, 0.04, rot(90, 0, 0), 12)
	end,

	-- Rare treasures
	GoldenConch = function(k)
		for i = 0, 4 do -- a spiral of shrinking whorls
			k.ell(GOLD, Vector3.new(0.62, 0.3, 0.62) * (1 - i * 0.19), up(0, -0.25 + i * 0.16, 0) * rot(8, i * 40, 0))
		end
		k.ell(ROSE_GLOW, Vector3.new(0.3, 0.42, 0.14), up(0.1, -0.22, -0.28) * rot(0, -15, 20))
		k.wedge(GOLD, Vector3.new(0.12, 0.3, 0.5), up(0.3, -0.28, -0.15) * rot(0, 60, 0))
	end,
	CrystalNautilus = function(k)
		local shell = look(Enum.Material.Glass, 170, 230, 255, 0.15)
		for i = 0, 8 do -- log spiral
			local angle = math.rad(i * 42)
			local radius = 0.36 * 0.86 ^ i
			k.ball(
				if i % 2 == 0 then shell else AQUA_GEM,
				0.4 * 0.86 ^ i,
				up(math.cos(angle) * radius, math.sin(angle) * radius, 0)
			)
		end
		k.ball(GOLD_GLOW, 0.12)
	end,
	GoldenIdol = function(k)
		k.box(DARK_STONE, Vector3.new(0.7, 0.14, 0.6), up(0, -0.43, 0))
		k.box(GOLD, Vector3.new(0.46, 0.36, 0.36), up(0, -0.18, 0))
		k.ell(GOLD, Vector3.new(0.5, 0.46, 0.42), up(0, 0.2, 0))
		for _, x in { -0.11, 0.11 } do
			k.ball(AQUA_GEM, 0.1, up(x, 0.22, -0.2))
		end
		k.box(GOLD, Vector3.new(0.22, 0.05, 0.06), up(0, 0.07, -0.2))
		for _, side in { -1, 1 } do
			k.box(GOLD, Vector3.new(0.12, 0.34, 0.14), up(side * 0.3, -0.16, -0.06) * rot(-20, 0, side * 10))
		end
		for i = -2, 2 do -- sun-ray headdress
			k.wedge(GOLD, Vector3.new(0.1, 0.26, 0.1), rot(0, 0, i * 24) * up(0, 0.48, 0.04))
		end
	end,
	AncientTablet = function(k)
		k.box(DARK_STONE, Vector3.new(0.72, 0.95, 0.16), rot(-8, 0, 0))
		k.box(GOLD, Vector3.new(0.78, 0.06, 0.2), up(0, 0.47, 0.06) * rot(-8, 0, 0))
		k.box(GOLD, Vector3.new(0.78, 0.06, 0.2), up(0, -0.46, -0.06) * rot(-8, 0, 0))
		for row = 0, 3 do -- glowing glyphs
			for column = -1, 1 do
				local tall = (row + column) % 2 == 0
				k.box(
					AQUA_GEM,
					if tall then Vector3.new(0.05, 0.13, 0.03) else Vector3.new(0.13, 0.04, 0.03),
					rot(-8, 0, 0) * up(column * 0.2, 0.28 - row * 0.19, -0.085)
				)
			end
		end
	end,
	PoseidonsTrident = function(k)
		k.cyl(GOLD, 0.08, 1.1, up(0, -0.12, 0))
		k.box(GOLD, Vector3.new(0.56, 0.08, 0.1), up(0, 0.4, 0))
		for _, x in { -0.25, 0, 0.25 } do
			k.box(GOLD, Vector3.new(0.07, 0.3, 0.07), up(x, 0.56, 0))
			k.wedge(GOLD_GLOW, Vector3.new(0.07, 0.18, 0.09), up(x, 0.78 + (if x == 0 then 0.06 else 0), 0))
		end
		k.ball(AQUA_GEM, 0.2, up(0, 0.4, 0))
		k.ring(GOLD, 0.1, 0.04, up(0, -0.3, 0), 8)
		k.ring(AQUA_GEM, 0.16, 0.025, up(0, 0.18, 0), 10)
	end,
	LeviathanEye = function(k)
		k.ball(IVORY, 0.8)
		k.ell(ROSE_GLOW, Vector3.new(0.52, 0.52, 0.2), up(0, 0, -0.33))
		k.ell(ABYSS, Vector3.new(0.12, 0.46, 0.12), up(0, 0, -0.41))
		k.ring(look(Enum.Material.Slate, 50, 36, 66), 0.42, 0.14, rot(90, 0, 0), 14)
		for i = 1, 6 do
			k.wedge(PURPLE_GEM, Vector3.new(0.08, 0.24, 0.1), rot(0, 0, i * 60) * up(0, 0.56, 0))
		end
	end,
	StarOfAtlantis = function(k)
		k.ball(look(Enum.Material.Neon, 235, 250, 255), 0.34)
		for i = 0, 5 do
			local spin = rot(0, 0, i * 60)
			k.wedge(if i % 2 == 0 then AQUA_GEM else GOLD_GLOW, Vector3.new(0.1, 0.42, 0.14), spin * up(0, 0.34, 0))
		end
		for _, tilt in { 20, 80 } do
			k.ring(GOLD, 0.52, 0.035, rot(tilt, 25, 0), 16)
		end
		k.ball(look(Enum.Material.Glass, 150, 230, 255, 0.7), 0.62)
	end,

	-- Clam pearls
	SeaPearl = function(k)
		pearl(k, look(Enum.Material.SmoothPlastic, 245, 245, 250), look(Enum.Material.Glass, 220, 240, 255, 0.7), 0.4)
	end,
	MoonPearl = function(k)
		pearl(k, look(Enum.Material.Neon, 215, 232, 255), look(Enum.Material.Glass, 190, 220, 255, 0.6), 0.62)
	end,
	RosePearl = function(k)
		pearl(k, look(Enum.Material.Neon, 255, 165, 195), look(Enum.Material.Glass, 255, 200, 220, 0.6), 0.66)
	end,
	BlackPearl = function(k)
		pearl(k, look(Enum.Material.Glass, 24, 18, 40), look(Enum.Material.ForceField, 190, 90, 255, 0.2), 0.68)
		k.ring(PURPLE_GEM, 0.46, 0.03, up(0, 0, 0) * rot(18, 0, 0), 14)
	end,

	-- Monster trophies
	StingerBarb = function(k)
		k.wedge(ELECTRIC, Vector3.new(0.18, 0.8, 0.34), rot(0, 0, 12))
		for i = 0, 2 do
			k.wedge(IVORY, Vector3.new(0.08, 0.2, 0.2), up(0.06, -0.28 + i * 0.22, 0.2) * rot(40, 0, 0))
		end
		k.ring(ELECTRIC, 0.26, 0.025, up(0, -0.1, 0) * rot(15, 0, 10), 8)
	end,
	JellyHeart = function(k)
		k.ell(look(Enum.Material.Glass, 130, 225, 235, 0.5), Vector3.new(0.9, 0.62, 0.9), up(0, 0.12, 0))
		k.ell(AQUA_GEM, Vector3.new(0.36, 0.42, 0.36), up(0, 0.1, 0))
		for i = 1, 6 do
			local root = rot(0, i * 60, 0) * up(0, -0.3, -0.24)
			k.box(look(Enum.Material.Neon, 120, 235, 225, 0.35), Vector3.new(0.04, 0.5, 0.04), root * rot(10, 0, 0))
		end
	end,
	EelFang = function(k)
		for i = 0, 3 do -- curved, tapering
			k.ell(IVORY, Vector3.new(0.3, 0.36, 0.3) * (1 - i * 0.2), up(0.02 + i * i * 0.04, -0.28 + i * 0.22, 0))
		end
		k.cyl(BRONZE, 0.36, 0.12, up(0, -0.42, 0))
		k.ring(PURPLE_GEM, 0.19, 0.04, up(0, -0.34, 0), 8)
	end,
	WardensLure = function(k)
		k.cyl(look(Enum.Material.Slate, 70, 36, 42), 0.14, 0.5, up(0, -0.26, 0) * rot(12, 0, 0))
		k.ball(GOLD_GLOW, 0.5, up(0, 0.2, 0))
		k.ball(look(Enum.Material.Glass, 255, 225, 150, 0.6), 0.72, up(0, 0.2, 0))
		for i = 1, 5 do
			k.wedge(
				look(Enum.Material.Slate, 70, 36, 42),
				Vector3.new(0.08, 0.3, 0.1),
				rot(0, i * 72, 0) * up(0, -0.1, -0.3)
			)
		end
	end,
	-- Floor finds
	SeaStone = function(k)
		k.ell(look(Enum.Material.Rock, 112, 122, 120), Vector3.new(0.9, 0.55, 0.7), up(0, -0.2, 0))
		k.ell(look(Enum.Material.Rock, 150, 158, 152), Vector3.new(0.5, 0.3, 0.45), up(0.15, -0.02, -0.05))
	end,
	KelpBundle = function(k)
		for i = -2, 2 do
			k.box(
				look(Enum.Material.Grass, 50 + i * 8, 128, 64),
				Vector3.new(0.14, 1, 0.06),
				up(i * 0.1, 0, i % 2 * 0.06) * rot(0, i * 20, i * 7)
			)
		end
		k.ring(ROPE, 0.2, 0.08, up(0, -0.1, 0), 8)
	end,
	Seashell = function(k)
		for i = 0, 3 do
			k.ell(
				if i % 2 == 0 then IVORY else look(Enum.Material.SmoothPlastic, 255, 190, 170),
				Vector3.new(0.6, 0.55, 0.6) * (1 - i * 0.22),
				up(-0.25 + i * 0.22, -0.15 + i * 0.07, 0)
			)
		end
	end,
	Starfish = function(k)
		local skin = look(Enum.Material.SmoothPlastic, 255, 138, 110)
		for i = 1, 5 do
			k.box(skin, Vector3.new(0.22, 0.14, 0.5), rot(0, i * 72, 0) * up(0, -0.3, -0.25))
			k.ball(IVORY, 0.09, rot(0, i * 72, 0) * up(0, -0.22, -0.3))
		end
		k.ell(skin, Vector3.new(0.36, 0.22, 0.36), up(0, -0.28, 0))
	end,
	SeaAnemone = function(k)
		k.cyl(look(Enum.Material.SmoothPlastic, 250, 160, 210), 0.5, 0.45, up(0, -0.25, 0))
		for i = 1, 7 do
			k.cyl(AQUA_GEM, 0.08, 0.5, rot(0, i * 51.4, 0) * up(0, 0.15, -0.2) * rot(-28, 0, 0))
		end
	end,
	TubeSponge = function(k)
		local skin = look(Enum.Material.SmoothPlastic, 170, 120, 235)
		for i, height in { 0.9, 0.65, 0.5 } do
			local at = rot(0, i * 120, 0) * up(0, -0.5 + height / 2, -0.2)
			k.cyl(skin, 0.3, height, at)
			k.cyl(BLACK, 0.18, 0.02, at * up(0, height / 2 + 0.01, 0))
		end
	end,
	CoralBranch = function(k)
		local skin = look(Enum.Material.SmoothPlastic, 255, 120, 135)
		k.cyl(skin, 0.2, 0.6, up(0, -0.2, 0))
		for i = 1, 4 do
			local arm = up(0, -0.1 + i * 0.07, 0) * rot(0, i * 97, 0) * rot(42, 0, 0)
			k.cyl(skin, 0.13, 0.5, arm * up(0, 0.25, 0))
			k.ball(skin, 0.18, arm * up(0, 0.5, 0))
		end
	end,
	BrainCoral = function(k)
		k.ell(look(Enum.Material.Pebble, 90, 205, 200), Vector3.new(1, 0.75, 0.9), up(0, -0.12, 0))
		k.ell(ROCKY, Vector3.new(0.8, 0.25, 0.7), up(0, -0.4, 0))
	end,
	Glowcap = function(k)
		k.cyl(IVORY, 0.16, 0.6, up(0, -0.2, 0))
		k.ell(look(Enum.Material.Neon, 120, 255, 230, 0.1), Vector3.new(0.85, 0.4, 0.85), up(0, 0.15, 0))
		k.cyl(IVORY, 0.1, 0.35, up(0.3, -0.32, 0.1))
		k.ell(look(Enum.Material.Neon, 225, 120, 255, 0.1), Vector3.new(0.4, 0.2, 0.4), up(0.3, -0.12, 0.1))
	end,
	OldBarrel = function(k)
		k.cyl(WOOD, 0.72, 1, up(0, 0, 0))
		for _, y in { -0.32, 0.32 } do
			k.cyl(RUST, 0.78, 0.09, up(0, y, 0))
		end
		k.cyl(DARKWOOD, 0.6, 0.02, up(0, 0.51, 0))
	end,
	ClayUrn = function(k)
		urnShape(k, look(Enum.Material.Sandstone, 176, 116, 86), BLUEPAINT)
	end,
	CrystalShard = function(k)
		for i, height in { 1, 0.7, 0.55 } do
			local at = rot(0, i * 115, 0) * rot(if i == 1 then 0 else 26, 0, 0)
			local glass = if i == 2 then ELECTRIC else look(Enum.Material.Glass, 150, 180, 255, 0.15)
			k.box(glass, Vector3.new(0.24, height, 0.24), at * up(0, -0.5 + height / 2, 0) * rot(0, 45, 0))
			k.ball(ELECTRIC, 0.16, at * up(0, -0.5 + height, 0))
		end
	end,
	RustedAnchor = function(k)
		k.cyl(RUST, 0.13, 0.9, up(0, 0, 0))
		k.ring(RUST, 0.13, 0.06, up(0, 0.5, 0) * rot(90, 0, 0), 8)
		k.box(RUST, Vector3.new(0.5, 0.09, 0.09), up(0, 0.28, 0))
		for side = -1, 1, 2 do
			k.box(RUST, Vector3.new(0.5, 0.12, 0.12), up(side * 0.2, -0.35, 0) * rot(0, 0, side * 35))
			k.wedge(RUST, Vector3.new(0.1, 0.22, 0.22), up(side * 0.42, -0.14, 0) * rot(0, side * 90, 0))
		end
	end,
	CoinHeap = function(k)
		k.ell(GOLD, Vector3.new(1, 0.5, 0.9), up(0, -0.35, 0))
		for i = 1, 7 do
			k.cyl(GOLD, 0.26, 0.05, rot(0, i * 51, 0) * up(0.28, -0.14 + i % 3 * 0.05, 0) * rot(i * 13, 0, 20))
		end
	end,
	GoldenUrn = function(k)
		urnShape(k, GOLD, AQUA_GEM)
	end,
	TreasureChest = function(k)
		k.box(WOOD, Vector3.new(1, 0.5, 0.65), up(0, -0.25, 0))
		for _, x in { -0.38, 0.38 } do
			k.box(GOLD, Vector3.new(0.09, 0.53, 0.68), up(x, -0.25, 0))
		end
		k.ell(GOLD, Vector3.new(0.88, 0.34, 0.54), up(0, 0.02, 0))
		k.box(WOOD, Vector3.new(1, 0.12, 0.62), up(0, 0.24, 0.42) * rot(68, 0, 0))
		k.ball(ROSE_GLOW, 0.14, up(-0.2, 0.18, -0.05))
		k.ball(AQUA_GEM, 0.14, up(0.18, 0.18, 0.02))
	end,
	SandDollar = function(k)
		k.cyl(IVORY, 0.95, 0.12, up(0, -0.42, 0))
		k.cyl(look(Enum.Material.SmoothPlastic, 250, 246, 232), 0.7, 0.06, up(0, -0.35, 0))
		for i = 1, 5 do
			k.ell(ROPE, Vector3.new(0.11, 0.05, 0.28), rot(0, i * 72, 0) * up(0, -0.32, -0.18))
		end
	end,
	SunkenDoubloon = function(k)
		k.cyl(GOLD, 0.95, 0.12, rot(72, 0, 0))
		k.cyl(look(Enum.Material.Metal, 170, 125, 40), 0.72, 0.14, rot(72, 0, 0))
		k.box(GOLD, Vector3.new(0.1, 0.16, 0.4), rot(72, 0, 0))
		k.box(GOLD, Vector3.new(0.3, 0.16, 0.1), rot(72, 0, 0))
	end,
	DriftPearl = function(k)
		pearl(k, look(Enum.Material.SmoothPlastic, 255, 232, 240), look(Enum.Material.Glass, 255, 225, 245, 0.7), 0.34)
	end,
	JeweledGoblet = function(k)
		k.cyl(GOLD, 0.6, 0.08, up(0, -0.46, 0))
		k.cyl(GOLD, 0.14, 0.4, up(0, -0.24, 0))
		k.ball(ROSE_GLOW, 0.2, up(0, -0.2, 0))
		k.ell(GOLD, Vector3.new(0.75, 0.6, 0.75), up(0, 0.12, 0))
		k.cyl(GOLD, 0.74, 0.2, up(0, 0.32, 0))
		for i = 1, 6 do
			local gem = if i % 2 == 0 then AQUA_GEM else PURPLE_GEM
			k.ball(gem, 0.14, rot(0, i * 60, 0) * up(0, 0.32, -0.36))
		end
	end,
	SirenMask = function(k)
		k.ell(GOLD, Vector3.new(0.8, 1, 0.4))
		k.ell(look(Enum.Material.Foil, 240, 214, 130), Vector3.new(0.16, 0.36, 0.2), up(0, -0.02, -0.17))
		for side = -1, 1, 2 do
			k.ell(AQUA_GEM, Vector3.new(0.2, 0.1, 0.1), up(side * 0.19, 0.12, -0.17) * rot(0, 0, side * 14))
			for i = 1, 3 do
				k.wedge(
					if i == 2 then AQUA_GEM else GOLD,
					Vector3.new(0.06, 0.42 - i * 0.06, 0.2),
					up(side * (0.34 + i * 0.07), 0.42 - i * 0.2, 0) * rot(0, 0, -side * (20 + i * 22))
				)
			end
		end
		k.ell(ROSE_GLOW, Vector3.new(0.22, 0.07, 0.1), up(0, -0.26, -0.16))
		k.ball(PURPLE_GEM, 0.16, up(0, 0.36, -0.14))
		k.ring(GOLD_GLOW, 0.56, 0.03, rot(90, 0, 0), 16)
	end,
}

-- Mutations -------------------------------------------------------------------------------------

local function mutate(model: Model, mutation: string, s: number, random: Random)
	local parts: { BasePart } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
		end
	end
	if mutation == "Glowing" then
		for _, part in parts do
			part.Material = Enum.Material.Neon
			part.Color = part.Color:Lerp(Color3.fromRGB(150, 255, 235), 0.35)
		end
	elseif mutation == "Gilded" then
		for _, part in parts do
			part.Material = Enum.Material.Foil
			part.Color = GOLD.color
			part.Transparency = 0
		end
	elseif mutation == "Cursed" then
		for _, part in parts do
			part.Material = Enum.Material.Slate
			part.Color = Color3.fromRGB(42, 22, 52)
		end
		local wisp = Instance.new("Part")
		wisp.Name = "CurseWisp"
		wisp.Anchored = true
		wisp.CanCollide = false
		wisp.CanQuery = false
		wisp.CanTouch = false
		wisp.Shape = Enum.PartType.Ball
		wisp.Material = Enum.Material.Neon
		wisp.Color = Color3.fromRGB(150, 60, 220)
		wisp.Transparency = 0.35
		wisp.Size = Vector3.one * 0.25 * s
		wisp.CFrame = CFrame.new(0, 0.75 * s, 0)
		wisp.Parent = model
	elseif mutation == "Barnacled" then
		for _, part in parts do
			part.Material = Enum.Material.Slate
			part.Color = part.Color:Lerp(Color3.fromRGB(80, 100, 85), 0.5)
		end
		-- Barnacles stuck to random pieces.
		for _ = 1, 5 do
			local host = parts[random:NextInteger(1, #parts)]
			local offset =
				Vector3.new(random:NextNumber(-0.5, 0.5), random:NextNumber(-0.5, 0.5), random:NextNumber(-0.5, 0.5))
			local barnacle = Instance.new("Part")
			barnacle.Anchored = true
			barnacle.CanCollide = false
			barnacle.CanQuery = false
			barnacle.CanTouch = false
			barnacle.Shape = Enum.PartType.Ball
			barnacle.Material = Enum.Material.Pebble
			barnacle.Color = Color3.fromRGB(215, 210, 195)
			barnacle.Size = Vector3.one * random:NextNumber(0.1, 0.18) * s
			barnacle.CFrame = host.CFrame * CFrame.new(host.Size * offset)
			barnacle.Parent = model
		end
	end
end

-- Public ----------------------------------------------------------------------------------------

-- A flat, shimmering ring in the rarity's colour under something lying in the world.
function RelicArt.halo(parent: Instance, rarity: string, at: Vector3, diameter: number)
	local ring = Instance.new("Part")
	ring.Name = "RarityHalo"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.ForceField
	ring.Color = Palette.Rarity[rarity]
	ring.Size = Vector3.new(0.05, diameter, diameter)
	ring.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = parent
end

-- A model of `relicKey` about `size` studs across, centered on the origin (pivot it into place).
-- `halo` adds the rarity ring for relics lying in the world.
function RelicArt.build(relicKey: string, mutation: string?, size: number, halo: boolean): Model
	local def = Relics.Defs[relicKey]
	local model = Instance.new("Model")
	model.Name = "Art"
	local kit = newKit(model, size)
	local builder = MODELS[relicKey]
	if builder then
		builder(kit)
	else
		local shape = (Enum.PartType :: any)[def and def.shape or "Block"]
		local part = kit.box(look(Enum.Material.SmoothPlastic, 170, 170, 170), Vector3.one) :: Part
		part.Shape = shape
	end
	if mutation then
		mutate(model, mutation, size, Random.new(#relicKey))
	end
	if halo and def then
		RelicArt.halo(model, def.rarity, Vector3.new(0, -0.5 * size, 0), 1.5 * size)
	end
	model.WorldPivot = CFrame.identity
	return model
end

return RelicArt
