--!strict
-- The countdown banner before a server restart. The server puts the time on Workspace attributes
-- (RestartService); a restart ends every dive, and whatever a diver was carrying is lost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RestartNotice = require(Shared:WaitForChild("Logic"):WaitForChild("RestartNotice"))
local Ui = require(script.Parent.Parent.Util.Ui)

local TOP = 78 -- under the oxygen bar and backpack count
local BELOW_TUTORIAL = 128
local CALM = Color3.fromRGB(150, 95, 15)
local URGENT = Color3.fromRGB(190, 35, 35)

local RestartController = {}

function RestartController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Restart"
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local banner = Ui.frame(gui, UDim2.new(0.5, 0, 0, TOP), UDim2.new(0.56, 0, 0, 40))
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.BackgroundTransparency = 0.1
	local text = Ui.label(banner, "", UDim2.fromOffset(12, 6), UDim2.new(1, -24, 1, -12))
	text.Name = "Message"
	text.TextXAlignment = Enum.TextXAlignment.Center
	gui.Parent = playerGui

	local running = false
	local function countDown()
		if running then
			return -- the loop reads the attributes every time, so it picks up a new time itself
		end
		running = true
		while true do
			local restartAt = Workspace:GetAttribute("RestartAt")
			if typeof(restartAt) ~= "number" then
				break
			end
			local message, urgent = RestartNotice.describe(
				restartAt - Workspace:GetServerTimeNow(),
				Workspace:GetAttribute("RestartMaintenance") == true,
				player:GetAttribute("Diving") == true
			)
			if not message then
				break
			end
			local tutorial = playerGui:FindFirstChild("Tutorial")
			local tutorialShown = tutorial ~= nil and tutorial:IsA("ScreenGui") and tutorial.Enabled
			banner.Position = UDim2.new(0.5, 0, 0, if tutorialShown then BELOW_TUTORIAL else TOP)
			banner.BackgroundColor3 = if urgent then URGENT else CALM
			text.Text = message
			gui.Enabled = true
			task.wait(0.25)
		end
		gui.Enabled = false
		running = false
	end

	Workspace:GetAttributeChangedSignal("RestartAt"):Connect(countDown)
	countDown()
end

return RestartController
