--!strict
-- Tutorial on the client: an objective banner (with Skip) and a highlight on whatever the
-- current step points at. The server owns the step.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TutorialConfig = require(Shared:WaitForChild("Config"):WaitForChild("Tutorial"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local HIGHLIGHT_COLOR = Color3.fromRGB(255, 220, 80)
local REFRESH_SECONDS = 0.5

local TutorialController = {}

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local currentStep = "done"

-- World instances and UI buttons the current step points at.
local function targetsFor(step: string): ({ Instance }, { GuiObject })
	local world: { Instance } = {}
	local ui: { GuiObject } = {}
	local function find(parent: Instance?, ...: string): any
		local node = parent
		for _, name in { ... } do
			node = node and node:FindFirstChild(name)
		end
		return node
	end

	if step == "dive" then
		local button = find(playerGui, "Hud", "DiveButton")
		if button then
			table.insert(ui, button :: GuiObject)
		end
	elseif step == "relics" then
		local relics = Workspace:FindFirstChild("Relics")
		for _, part in if relics then relics:GetChildren() else {} do
			if part:GetAttribute("TutorialFor") == localPlayer.UserId then
				-- Outline the relic's model; the part itself is an invisible anchor.
				table.insert(world, part:FindFirstChild("Art") or part)
			end
		end
	elseif step == "escape" then
		table.insert(world, find(Workspace, "Zone", "ExitLadder"))
	elseif step == "sell" then
		table.insert(world, find(Workspace, "Zone", "SellCounter"))
	elseif step == "upgrade" then
		table.insert(world, find(Workspace, "Zone", "ShopCounter"))
	elseif step == "base" then
		table.insert(world, find(Workspace, "Bases", `Base_{localPlayer.Name}`))
	elseif step == "squad" then
		local button = find(playerGui, "Squad", "SquadButton")
		if button then
			table.insert(ui, button :: GuiObject)
		end
	end
	return world, ui
end

-- Relics reserved for someone else (tutorial relics, fresh monster trophies) can't be taken by
-- us, so hide their prompts until the server lifts the reservation.
local function filterRelicPrompt(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		return
	end
	local prompt = instance
	local function apply()
		local owner = prompt:GetAttribute("OwnerUserId")
		prompt.Enabled = owner == nil or owner == localPlayer.UserId
	end
	apply()
	prompt:GetAttributeChangedSignal("OwnerUserId"):Connect(apply)
end

-- Several new players may be in the first room at once, each with their own three relics in the
-- same spots: draw only ours.
local function hideOthersRelic(part: Instance)
	local owner = part:GetAttribute("TutorialFor")
	if owner == nil or owner == localPlayer.UserId then
		return
	end
	local function hide(instance: Instance)
		if instance:IsA("BasePart") then
			instance.LocalTransparencyModifier = 1
		elseif instance:IsA("Light") or instance:IsA("ParticleEmitter") then
			(instance :: any).Enabled = false
		end
	end
	for _, descendant in part:GetDescendants() do
		hide(descendant)
	end
	part.DescendantAdded:Connect(hide)
end

function TutorialController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local banner = Instance.new("Frame")
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 78)
	banner.Size = UDim2.new(0.5, 0, 0, 44)
	banner.BackgroundColor3 = Color3.fromRGB(20, 70, 110)
	banner.BackgroundTransparency = 0.1
	banner.Parent = gui
	local bannerCorner = Instance.new("UICorner")
	bannerCorner.CornerRadius = UDim.new(0, 10)
	bannerCorner.Parent = banner

	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(12, 4)
	text.Size = UDim2.new(1, -96, 1, -8)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Parent = banner

	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 0.5)
	skip.Position = UDim2.new(1, -8, 0.5, 0)
	skip.Size = UDim2.fromOffset(72, 30)
	skip.BackgroundColor3 = Color3.fromRGB(60, 70, 80)
	skip.Font = Enum.Font.GothamBold
	skip.Text = "Skip"
	skip.TextScaled = true
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.Parent = banner
	local skipCorner = Instance.new("UICorner")
	skipCorner.CornerRadius = UDim.new(0, 8)
	skipCorner.Parent = skip
	skip.Activated:Connect(function()
		Remotes.get("TutorialSkip"):FireServer()
	end)

	Remotes.get("TutorialState").OnClientEvent:Connect(function(step: string, relicsTaken: number)
		currentStep = step
		gui.Enabled = step ~= "done"
		local message = TutorialConfig.Text[step] or ""
		if step == "relics" then
			message ..= ` ({relicsTaken}/{TutorialConfig.RelicCount})`
		end
		text.Text = message
	end)

	local relics = Workspace:WaitForChild("Relics")
	for _, descendant in relics:GetDescendants() do
		filterRelicPrompt(descendant)
	end
	relics.DescendantAdded:Connect(filterRelicPrompt)
	for _, part in relics:GetChildren() do
		hideOthersRelic(part)
	end
	relics.ChildAdded:Connect(hideOthersRelic)

	-- Highlights follow the current targets. Checked twice a second so streamed-in or
	-- respawned targets get picked up; only changes are applied, so nothing flickers.
	local highlights: { [Instance]: Highlight } = {}
	local strokes: { [GuiObject]: UIStroke } = {}
	task.spawn(function()
		while true do
			local world: { Instance }, ui: { GuiObject } = {}, {}
			if currentStep ~= "done" then
				world, ui = targetsFor(currentStep)
			end
			local wantWorld: { [Instance]: boolean }, wantUi: { [GuiObject]: boolean } = {}, {}
			for _, target in world do
				wantWorld[target] = true
				if not highlights[target] or not highlights[target].Parent then
					local highlight = Instance.new("Highlight")
					highlight.FillColor = HIGHLIGHT_COLOR
					highlight.FillTransparency = 0.6
					highlight.OutlineColor = HIGHLIGHT_COLOR
					highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					highlight.Adornee = target
					highlight.Parent = target
					highlights[target] = highlight
				end
			end
			for target, highlight in highlights do
				if not wantWorld[target] then
					highlight:Destroy()
					highlights[target] = nil
				end
			end
			for _, button in ui do
				wantUi[button] = true
				if not strokes[button] then
					local stroke = Instance.new("UIStroke")
					stroke.Color = HIGHLIGHT_COLOR
					stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					stroke.Parent = button
					strokes[button] = stroke
				end
			end
			for button, stroke in strokes do
				if not wantUi[button] then
					stroke:Destroy()
					strokes[button] = nil
				end
			end
			task.wait(REFRESH_SECONDS)
		end
	end)

	-- Pulse the UI outlines.
	RunService.RenderStepped:Connect(function()
		local thickness = 3 + math.sin(os.clock() * 6) * 2
		for _, stroke in strokes do
			stroke.Thickness = thickness
		end
	end)

	gui.Parent = playerGui
end

return TutorialController
