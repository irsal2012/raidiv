--!strict
-- Giant clam lids: swings each lid open and shut from the server's Open attribute, and hides the
-- prompt of a clam someone else has pried open (the server refuses them anyway).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ClamConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Clams"))

local CLOSED = math.rad(5)
local OPEN = math.rad(58)
local DRAW_DISTANCE = 110

local ClamController = {}

function ClamController.start()
	local folder = Workspace:WaitForChild("Clams")

	local function filterPrompt(instance: Instance)
		if not instance:IsA("ProximityPrompt") then
			return
		end
		local function apply()
			local owner = instance:GetAttribute("OwnerUserId")
			-- MaxActivationDistance, not Enabled: the server switches Enabled itself.
			instance.MaxActivationDistance = if owner == nil or owner == Players.LocalPlayer.UserId
				then ClamConfig.PromptRange
				else 0
		end
		apply()
		instance:GetAttributeChangedSignal("OwnerUserId"):Connect(apply)
	end
	for _, descendant in folder:GetDescendants() do
		filterPrompt(descendant)
	end
	folder.DescendantAdded:Connect(filterPrompt)

	local angles: { [Instance]: number } = {}
	folder.ChildRemoved:Connect(function(model)
		angles[model] = nil
	end)
	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		for _, model in folder:GetChildren() do
			local hinge = model:GetAttribute("Hinge")
			local lid = model:FindFirstChild("Lid")
			if typeof(hinge) ~= "CFrame" or not lid or not lid:IsA("Model") then
				continue
			end
			if (camera.CFrame.Position - hinge.Position).Magnitude > DRAW_DISTANCE then
				continue
			end
			local open = model:GetAttribute("Open") == true
			local goal = if open then OPEN else CLOSED
			-- Creaks open, snaps shut.
			local angle = angles[model] or goal
			angle += (goal - angle) * (1 - math.exp(-dt * (if open then 5 else 18)))
			angles[model] = angle
			-- A closed shell breathes a little, so it reads as alive.
			local breath = if open then 0 else math.sin(os.clock() * 1.4 + hinge.Position.X) * math.rad(1.5)
			lid:PivotTo(hinge * CFrame.Angles(angle + breath, 0, 0))
		end
	end)
end

return ClamController
