--!strict
-- Makes rare finds feel rare: Rare and better relics turn and bob where they lie, and picking up
-- an Epic or better raises a banner (the best ones are announced to everyone).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Palette = require(Config:WaitForChild("Palette"))
local Relics = require(Config:WaitForChild("Relics"))
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format"))
local Loot = require(Shared:WaitForChild("Logic"):WaitForChild("Loot"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local ANIMATE_DISTANCE = 70
local BANNER_SECONDS = 4.5

local RelicFxController = {}

local function animateRelics()
	local folder = Workspace:WaitForChild("Relics")
	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		for _, part in folder:GetChildren() do
			local tier = table.find(Relics.RarityOrder, part:GetAttribute("Rarity") :: any)
			if not part:IsA("BasePart") or not tier or tier < 3 then
				continue
			end
			if (part.Position - camera.CFrame.Position).Magnitude > ANIMATE_DISTANCE then
				continue
			end
			local art = part:FindFirstChild("Art")
			if art and art:IsA("Model") then
				local phase = part.Position.X + part.Position.Z
				art:PivotTo(
					part.CFrame
						* CFrame.new(0, 0.25 + math.sin(now * 1.6 + phase) * 0.25, 0)
						* CFrame.Angles(0, now * 0.9 + phase, 0)
				)
			end
		end
	end)
end

function RelicFxController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RareFind"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10

	local banner = Ui.frame(gui, UDim2.new(0.5, 0, 0, 130), UDim2.fromOffset(430, 92), Ui.Panel)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.BackgroundTransparency = 0.08
	banner.Visible = false
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = banner
	local scale = Instance.new("UIScale")
	scale.Parent = banner
	local icon = Ui.frame(banner, UDim2.fromOffset(10, 10), UDim2.fromOffset(72, 72))
	local title = Ui.label(banner, "", UDim2.fromOffset(96, 10), UDim2.new(1, -110, 0, 22))
	title.Font = Enum.Font.GothamBlack
	local name = Ui.label(banner, "", UDim2.fromOffset(96, 36), UDim2.new(1, -110, 0, 24))
	local detail = Ui.label(banner, "", UDim2.fromOffset(96, 64), UDim2.new(1, -110, 0, 17), Ui.Gold)

	local queue: { () -> () } = {}
	local showing = false
	local function nextBanner()
		local show = table.remove(queue, 1)
		if not show then
			showing = false
			return
		end
		showing = true
		show()
		banner.Visible = true
		scale.Scale = 0.6
		TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		task.delay(BANNER_SECONDS, function()
			banner.Visible = false
			nextBanner()
		end)
	end

	Remotes.get("RareFind").OnClientEvent
		:Connect(function(finder: string, relicKey: string, mutation: string?, mine: boolean)
			local def = Relics.Defs[relicKey]
			if not def or #queue >= 3 then
				return
			end
			table.insert(queue, function()
				local color = Palette.Rarity[def.rarity]
				stroke.Color = color
				title.TextColor3 = color
				title.Text = if mine
					then `{string.upper(def.rarity)} FIND!`
					else `{finder} found a {string.upper(def.rarity)} relic!`
				name.Text = Ui.relicName(relicKey, mutation)
				detail.Text = if mine
					then `Worth {Format.thousands(Loot.sellValue(Relics, relicKey, mutation))} Coins. Now get it out!`
					else "The harbor is buzzing."
				Ui.clear(icon)
				Ui.relicIcon(icon, relicKey, mutation, UDim2.new(), UDim2.fromScale(1, 1))
			end)
			if not showing then
				nextBanner()
			end
		end)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	animateRelics()
end

return RelicFxController
