--!strict
-- Giant clams (Config/Clams). To get the pearl a diver pries the shell open (a long, noisy
-- hold), then grabs the pearl from its mouth before it snaps shut. Too slow and it bites.
-- The server owns each clam's state; clients only animate the lid from the Open attribute
-- (ClamController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local ClamConfig = require(Shared.Config.Clams)
local Loot = require(Shared.Logic.Loot)
local Remotes = require(Shared.Net.Remotes)
local RelicArt = require(Shared.Art.RelicArt)

type Clam = {
	model: Model,
	core: BasePart,
	prompt: ProximityPrompt,
	state: "closed" | "open" | "empty",
	pearl: string?, -- relic key
	opener: Player?, -- only they may take the pearl while it's open
	round: number, -- bumped on every change, so a stale timer does nothing
}

local ClamService = {}

local services: any
local random = Random.new()
local notifyRemote = Remotes.get("Notify")

local function rng(): number
	return random:NextNumber()
end

local function part(parent: Instance, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = frame
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- One half-shell: overlapping ribs fanned out from the hinge, with a scalloped glowing lip.
-- `frame` is the hinge, the shell reaching out along -Z; `up` is 1 for the lid, -1 for the base.
local function halfShell(parent: Instance, frame: CFrame, up: number)
	for i = -3, 3 do
		local spread = CFrame.Angles(0, math.rad(i * 15), 0)
		local length = 7.2 - math.abs(i) * 0.5
		local rib = part(
			parent,
			frame * spread * CFrame.new(0, up * 0.75, -length / 2),
			Vector3.new(2.3, 1.9, length),
			if i % 2 == 0 then Color3.fromRGB(126, 92, 150) else Color3.fromRGB(104, 78, 134),
			Enum.Material.SmoothPlastic
		)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = rib
		local lip = part(
			parent,
			frame * spread * CFrame.new(0, up * 0.2, -length + 0.35),
			Vector3.new(1.5, 0.4, 0.9),
			Color3.fromRGB(120, 240, 225),
			Enum.Material.Neon
		)
		local lipMesh = Instance.new("SpecialMesh")
		lipMesh.MeshType = Enum.MeshType.Sphere
		lipMesh.Parent = lip
	end
	-- Soft pink flesh inside.
	local flesh = part(
		parent,
		frame * CFrame.new(0, up * 0.12, -3.5),
		Vector3.new(6, 0.8, 5.4),
		Color3.fromRGB(255, 170, 185),
		Enum.Material.SmoothPlastic
	)
	local fleshMesh = Instance.new("SpecialMesh")
	fleshMesh.MeshType = Enum.MeshType.Sphere
	fleshMesh.Parent = flesh
end

local function setPearl(clam: Clam, key: string?)
	clam.pearl = key
	local old = clam.model:FindFirstChild("Pearl")
	if old then
		old:Destroy()
	end
	if key then
		local art = RelicArt.build(key, nil, 2.1, false)
		art.Name = "Pearl"
		art:PivotTo(clam.core.CFrame * CFrame.new(0, 0.9, -0.4))
		art.Parent = clam.model
	end
end

local function setState(clam: Clam, state: "closed" | "open" | "empty", opener: Player?)
	clam.state = state
	clam.opener = opener
	clam.round += 1
	clam.model:SetAttribute("Open", state == "open")
	local prompt = clam.prompt
	prompt.Enabled = state ~= "empty"
	prompt:SetAttribute("OwnerUserId", if opener then opener.UserId else nil)
	if state == "open" then
		prompt.ActionText = "Grab the pearl!"
		prompt.HoldDuration = ClamConfig.GrabSeconds
	else
		prompt.ActionText = "Pry open"
		prompt.HoldDuration = ClamConfig.PrySeconds
	end
end

local function distanceTo(player: Player, clam: Clam): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then (root.Position - clam.core.Position).Magnitude else math.huge
end

local function snapShut(clam: Clam)
	local opener = clam.opener
	setState(clam, "closed")
	if opener and opener.Parent and distanceTo(opener, clam) <= ClamConfig.SnapRange then
		if services.DiveService.damage(opener, ClamConfig.SnapDamage, "clam") then
			notifyRemote:FireClient(opener, "The clam snapped shut on you! Grab faster.")
		end
	end
end

local function refill(clam: Clam)
	setPearl(clam, Loot.weightedPick(ClamConfig.Order :: any, ClamConfig.Weights :: any, rng) :: string)
	setState(clam, "closed")
end

local function onPrompt(player: Player, clam: Clam)
	local session = services.DiveService.getSession(player)
	if not session or session.downed or distanceTo(player, clam) > ClamConfig.PromptRange + 4 then
		return
	end
	if clam.state == "closed" then
		setState(clam, "open", player)
		services.CreatureService.emitNoise(clam.core.Position, ClamConfig.PryNoise)
		local round = clam.round
		task.delay(ClamConfig.OpenSeconds, function()
			if clam.round == round then
				snapShut(clam)
			end
		end)
	elseif clam.state == "open" and clam.opener == player and clam.pearl then
		local relic = services.RelicService.create(clam.pearl)
		if not services.DiveService.addCarried(player, relic) then
			notifyRemote:FireClient(player, "Backpack full! Drop something, quick!")
			return
		end
		setPearl(clam, nil)
		setState(clam, "empty")
		services.RelicService.celebrate(player, relic)
		task.delay(ClamConfig.RefillSeconds, refill, clam)
	end
end

local function build(parent: Instance, position: Vector3, facing: Vector3)
	local model = Instance.new("Model")
	model.Name = "GiantClam"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local frame = CFrame.lookAt(position, position + facing) -- -Z toward the room
	local hinge = frame * CFrame.new(0, 1.7, 3)

	-- Solid, invisible body; also the prompt's and the pearl's anchor.
	local core = part(
		model,
		frame * CFrame.new(0, 1, -0.5),
		Vector3.new(7, 2, 6),
		Color3.fromRGB(104, 78, 134),
		Enum.Material.SmoothPlastic
	)
	core.Name = "Core"
	core.Transparency = 1
	core.CanCollide = true
	model.PrimaryPart = core

	local base = Instance.new("Model")
	base.Name = "Base"
	halfShell(base, hinge, -1)
	base.Parent = model
	local lid = Instance.new("Model")
	lid.Name = "Lid"
	halfShell(lid, hinge, 1)
	lid.WorldPivot = hinge -- clients swing the lid about the hinge
	lid.Parent = model
	model:SetAttribute("Hinge", hinge)

	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(190, 220, 255)
	glow.Range = 14
	glow.Brightness = 1.2
	glow.Shadows = false
	glow.Parent = core

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Giant Clam"
	prompt.MaxActivationDistance = ClamConfig.PromptRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = core

	local clam: Clam = { model = model, core = core, prompt = prompt, state = "closed", round = 0 }
	refill(clam)
	prompt.Triggered:Connect(function(player)
		onPrompt(player, clam)
	end)
	model.Parent = parent
end

function ClamService.init(allServices: any)
	services = allServices
end

function ClamService.start()
	local folder = Instance.new("Folder")
	folder.Name = "Clams"
	folder.Parent = Workspace
	for _, spot in services.GreyboxService.clamSpots() do
		build(folder, spot.position, spot.facing)
	end
end

return ClamService
