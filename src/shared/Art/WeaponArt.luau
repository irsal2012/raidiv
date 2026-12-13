--!strict
-- Weapon models built from parts: held by divers (attach) and drawn as shop icons (build).
-- Grip at the origin, business end along +Y, which a hand's grip turns to point forward.

local WeaponArt = {}

local MODEL_NAME = "HeldWeapon"

type Spec = { size: Vector3, at: CFrame, material: Enum.Material, color: Color3, shape: Enum.PartType? }

local M = Enum.Material
local rgb = Color3.fromRGB
local STEEL, DARK, GOLD = rgb(205, 212, 222), rgb(52, 44, 40), rgb(222, 184, 88)

local function box(x: number, y: number, z: number, at: CFrame, material: Enum.Material, color: Color3): Spec
	return { size = Vector3.new(x, y, z), at = at, material = material, color = color }
end
local function wedge(x: number, y: number, z: number, at: CFrame, material: Enum.Material, color: Color3): Spec
	return { size = Vector3.new(x, y, z), at = at, material = material, color = color, shape = Enum.PartType.Wedge }
end
local function ball(d: number, at: CFrame, material: Enum.Material, color: Color3): Spec
	return { size = Vector3.one * d, at = at, material = material, color = color, shape = Enum.PartType.Ball }
end
local at = CFrame.new
local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local SPECS: { [string]: { Spec } } = {
	DiversKnife = {
		box(0.2, 0.9, 0.2, at(0, 0, 0), M.SmoothPlastic, rgb(235, 170, 50)),
		box(0.5, 0.12, 0.25, at(0, 0.5, 0), M.Metal, DARK),
		box(0.08, 1.1, 0.28, at(0, 1.1, 0), M.Metal, STEEL),
		wedge(0.08, 0.4, 0.28, at(0, 1.85, 0), M.Metal, STEEL),
	},
	Cutlass = {
		box(0.22, 1, 0.22, at(0, 0, 0), M.Fabric, DARK),
		box(0.16, 0.18, 1, at(0, 0.55, 0), M.Metal, GOLD),
		box(0.12, 1.1, 0.14, at(0, 0.05, -0.5) * turn(-8, 0, 0), M.Metal, GOLD),
		ball(0.34, at(0, -0.55, 0), M.Metal, GOLD),
		box(0.1, 1.5, 0.38, at(0, 1.35, 0), M.Metal, STEEL),
		box(0.1, 1.3, 0.42, at(0, 2.6, 0.12) * turn(10, 0, 0), M.Metal, STEEL),
		wedge(0.1, 0.8, 0.42, at(0, 3.55, 0.34) * turn(16, 0, 0), M.Metal, STEEL),
	},
	CoralBlade = {
		box(0.24, 1, 0.24, at(0, 0, 0), M.Fabric, rgb(90, 50, 80)),
		box(0.26, 0.24, 0.9, at(0, 0.6, 0), M.SmoothPlastic, rgb(255, 200, 170)),
		box(0.18, 2.4, 0.4, at(0, 1.9, 0), M.SmoothPlastic, rgb(255, 120, 130)),
		box(0.06, 2.3, 0.14, at(0, 1.9, 0) * turn(0, 90, 0), M.Neon, rgb(255, 190, 200)),
		wedge(0.18, 0.7, 0.4, at(0, 3.45, 0), M.SmoothPlastic, rgb(255, 120, 130)),
		wedge(0.16, 0.5, 0.35, at(0, 1.6, 0.34) * turn(35, 0, 0), M.SmoothPlastic, rgb(255, 150, 150)),
		wedge(0.16, 0.45, 0.32, at(0, 2.4, 0.32) * turn(35, 0, 0), M.SmoothPlastic, rgb(255, 150, 150)),
		wedge(0.16, 0.45, 0.32, at(0, 2, -0.34) * turn(35, 180, 0), M.SmoothPlastic, rgb(255, 150, 150)),
	},
	HarpoonGun = {
		box(0.3, 0.9, 0.35, at(0, 0, 0.1) * turn(20, 0, 0), M.WoodPlanks, rgb(110, 76, 50)),
		box(0.36, 2.4, 0.4, at(0, 1.1, -0.35), M.Metal, rgb(120, 130, 140)),
		box(0.5, 0.5, 0.5, at(0, 0.3, -0.35), M.DiamondPlate, DARK),
		box(0.14, 2.2, 0.14, at(0, 2.7, -0.35), M.Metal, STEEL),
		wedge(0.1, 0.6, 0.4, at(0, 4, -0.35), M.Metal, STEEL),
		ball(0.3, at(0, 0.9, -0.05), M.Neon, rgb(110, 230, 255)),
	},
	TideTrident = {
		box(0.2, 5, 0.2, at(0, 0.6, 0), M.Metal, rgb(60, 150, 165)),
		box(0.28, 0.26, 1.5, at(0, 3.1, 0), M.Metal, GOLD),
		box(0.14, 1.3, 0.14, at(0, 3.8, 0), M.Metal, STEEL),
		box(0.14, 1, 0.14, at(0, 3.65, 0.65), M.Metal, STEEL),
		box(0.14, 1, 0.14, at(0, 3.65, -0.65), M.Metal, STEEL),
		wedge(0.14, 0.5, 0.26, at(0, 4.65, 0), M.Neon, rgb(120, 240, 245)),
		wedge(0.14, 0.4, 0.22, at(0, 4.3, 0.65), M.Neon, rgb(120, 240, 245)),
		wedge(0.14, 0.4, 0.22, at(0, 4.3, -0.65), M.Neon, rgb(120, 240, 245)),
		ball(0.42, at(0, 3.1, 0), M.Neon, rgb(90, 230, 235)),
	},
	AbyssalGreatsword = {
		box(0.28, 1.4, 0.28, at(0, 0, 0), M.Fabric, rgb(40, 28, 60)),
		ball(0.44, at(0, -0.8, 0), M.Neon, rgb(180, 110, 255)),
		box(0.34, 0.34, 1.7, at(0, 0.8, 0), M.Metal, rgb(70, 60, 100)),
		wedge(0.3, 0.6, 0.4, at(0, 1.1, 0.75), M.Metal, rgb(70, 60, 100)),
		wedge(0.3, 0.6, 0.4, at(0, 1.1, -0.75) * turn(0, 180, 0), M.Metal, rgb(70, 60, 100)),
		box(0.2, 3.6, 0.75, at(0, 2.7, 0), M.Slate, rgb(34, 28, 52)),
		box(0.24, 3.2, 0.18, at(0, 2.6, 0), M.Neon, rgb(160, 90, 255)),
		wedge(0.2, 0.9, 0.75, at(0, 4.95, 0), M.Slate, rgb(34, 28, 52)),
	},
}

-- A model of weapon `id`, anchored for display. PrimaryPart is the grip.
function WeaponArt.build(id: string): Model
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	for i, spec in SPECS[id] or SPECS.DiversKnife do
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		if spec.shape then
			part.Shape = spec.shape
		end
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Size = spec.size
		part.CFrame = spec.at
		part.Material = spec.material
		part.Color = spec.color
		part.Parent = model
		if i == 1 then
			part.Name = "Grip"
			model.PrimaryPart = part
		end
	end
	return model
end

function WeaponArt.remove(character: Model)
	local held = character:FindFirstChild(MODEL_NAME)
	if held then
		held:Destroy()
	end
end

-- Puts weapon `id` in the character's right hand (R15 or R6), replacing any other. The parts
-- are massless and don't collide, so swimming and animations are unaffected.
function WeaponArt.attach(character: Model, id: string)
	WeaponArt.remove(character)
	local hand = (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")) :: BasePart?
	if not hand then
		return
	end
	local drop = if hand.Name == "Right Arm" then -1 else -0.15
	local grip = CFrame.new(0, drop, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	local model = WeaponArt.build(id)
	model:SetAttribute("WeaponId", id)
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			local offset = grip * part.CFrame
			part.CFrame = hand.CFrame * offset
			local weld = Instance.new("Weld")
			weld.Part0 = hand
			weld.Part1 = part
			weld.C0 = offset
			weld.Parent = part
			part.Anchored = false
		end
	end
	model.Parent = character
end

return WeaponArt
