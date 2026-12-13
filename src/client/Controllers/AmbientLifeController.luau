--!strict
-- Harmless small fish circling in the rooms near the camera, so the zone feels alive. Drawn on
-- each client only, with a fixed handful of fish that move to whichever rooms are closest.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SCHOOLS = 3
local FISH_PER_SCHOOL = 6
local ROOM_DISTANCE = 75
local RECHECK_SECONDS = 1

local COLORS: { [string]: { Color3 } } = {
	reef = { Color3.fromRGB(255, 170, 90), Color3.fromRGB(90, 190, 255) },
	crystal = { Color3.fromRGB(170, 200, 255), Color3.fromRGB(210, 160, 255) },
	temple = { Color3.fromRGB(240, 235, 200), Color3.fromRGB(90, 210, 200) },
	kelp = { Color3.fromRGB(190, 230, 100), Color3.fromRGB(250, 220, 120) },
	biolume = { Color3.fromRGB(120, 255, 235), Color3.fromRGB(240, 130, 255) },
	wreck = { Color3.fromRGB(190, 200, 210), Color3.fromRGB(120, 170, 210) },
	treasury = { Color3.fromRGB(255, 225, 140), Color3.fromRGB(150, 130, 230) },
}

type Fish = { body: Part, tail: Part, phase: number, radius: number, height: number, speed: number }
type School = { fish: { Fish }, room: Instance?, center: Vector3 }

local AmbientLifeController = {}

local function piece(parent: Instance, size: Vector3, mesh: Enum.MeshType): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = size
	local shape = Instance.new("SpecialMesh")
	shape.MeshType = mesh
	shape.Parent = part
	part.Parent = parent
	return part
end

function AmbientLifeController.start()
	local folder = Instance.new("Folder")
	folder.Name = "AmbientLife"
	local schools: { School } = {}
	for _ = 1, SCHOOLS do
		local fish = {}
		for i = 1, FISH_PER_SCHOOL do
			table.insert(fish, {
				body = piece(folder, Vector3.new(0.35, 0.7, 1.3), Enum.MeshType.Sphere),
				tail = piece(folder, Vector3.new(0.12, 0.6, 0.55), Enum.MeshType.Wedge),
				phase = i * 0.32 + math.random() * 0.15,
				radius = 11 + math.random() * 5,
				height = math.random() * 5 - 1,
				speed = 0.28 + math.random() * 0.05,
			})
		end
		table.insert(schools, { fish = fish, room = nil, center = Vector3.zero })
	end

	local function roomsNear(position: Vector3): { Model }
		local rooms: { Model } = {}
		for _, name in { "Zone" } do
			local parent = Workspace:FindFirstChild(name)
			for _, child in if parent then parent:GetChildren() else {} do
				local center = child:GetAttribute("RoomCenter")
				if
					child:IsA("Model")
					and typeof(center) == "Vector3"
					and (center - position).Magnitude < ROOM_DISTANCE
				then
					table.insert(rooms, child)
				end
			end
		end
		table.sort(rooms, function(a, b)
			return ((a:GetAttribute("RoomCenter") :: any) - position).Magnitude
				< ((b:GetAttribute("RoomCenter") :: any) - position).Magnitude
		end)
		return rooms
	end

	task.spawn(function()
		while true do
			local camera = Workspace.CurrentCamera
			local under = camera ~= nil and camera.CFrame.Position.Y < 0
			local rooms = if camera and under then roomsNear(camera.CFrame.Position) else {}
			for i, school in schools do
				local room = rooms[i]
				if room ~= school.room then
					school.room = room
					if room then
						school.center = room:GetAttribute("RoomCenter") :: any
						local colors = COLORS[room:GetAttribute("Theme") :: any] or COLORS.reef
						for n, fish in school.fish do
							fish.body.Color = colors[n % #colors + 1]
							fish.tail.Color = fish.body.Color
						end
					end
				end
			end
			folder.Parent = if #rooms > 0 then Workspace else nil
			task.wait(RECHECK_SECONDS)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not folder.Parent then
			return
		end
		local now = os.clock()
		for index, school in schools do
			for _, fish in school.fish do
				if not school.room then
					fish.body.CFrame = CFrame.new(0, -500, 0)
					fish.tail.CFrame = fish.body.CFrame
					continue
				end
				local angle = now * fish.speed * (if index % 2 == 0 then -1 else 1) + fish.phase
				local function at(a: number): Vector3
					return school.center
						+ Vector3.new(
							math.cos(a) * fish.radius,
							fish.height + math.sin(a * 2 + fish.phase * 9) * 1.2,
							math.sin(a) * fish.radius
						)
				end
				local ahead = if index % 2 == 0 then -0.05 else 0.05
				local frame = CFrame.lookAt(at(angle), at(angle + ahead))
				local wag = math.sin(now * 11 + fish.phase * 20)
				fish.body.CFrame = frame * CFrame.Angles(0, wag * 0.12, 0)
				fish.tail.CFrame = frame * CFrame.Angles(0, wag * 0.5, 0) * CFrame.new(0, 0, 0.8)
			end
		end
	end)
end

return AmbientLifeController
