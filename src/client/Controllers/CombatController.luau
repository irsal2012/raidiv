--!strict
-- Fighting on the client: attack (click / R2 / touch) and stun gun (Q / L1 / touch) input, the
-- weapon and stun boxes at the bottom of the screen during a dive, and hit effects. It sends
-- only an aim direction; the server finds the target and decides the damage.

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local ArsenalConfig = require(Shared:WaitForChild("Config"):WaitForChild("Arsenal"))
local Arsenal = require(Shared:WaitForChild("Logic"):WaitForChild("Arsenal"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ui = require(script.Parent.Parent.Util.Ui)

local CREATURES = { Stinger = true, Drifter = true, Lurker = true, Warden = true }
-- Roblox's own tool-slash animations.
local SLASH = { R15 = "rbxassetid://522635514", R6 = "rbxassetid://129967390" }
local STUN_BLUE = Color3.fromRGB(110, 190, 255)

local CombatController = {}

local localPlayer = Players.LocalPlayer
local diving, downed = false, false
local attackHeld = false
local lastSwing = 0
local stunReadyAt = 0
local arsenal: Types.ArsenalState? = nil
local slashTracks: { [Humanoid]: AnimationTrack } = {}

local function rootPart(): BasePart?
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- The weapon in hand, or nil while unarmed.
local function weapon(): any?
	return arsenal and Arsenal.weapon(ArsenalConfig, arsenal.equippedWeapon)
end

-- Which way to strike: at the creature nearest the cursor (or the screen center on touch and
-- gamepad) if one is close to that line, otherwise straight where the player is pointing.
local function aim(reach: number, forgiving: boolean): Vector3?
	local camera = Workspace.CurrentCamera
	local root = rootPart()
	if not camera or not root then
		return nil
	end
	local mouse = UserInputService.MouseEnabled and UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch
	local screen = if mouse then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local pointing = ray.Direction.Unit
	local best: Vector3?, bestScore = nil, if mouse and not forgiving then 0.94 else 0.3
	for _, child in Workspace:GetChildren() do
		if not child:IsA("BasePart") or not CREATURES[child.Name] then
			continue
		end
		local offset = child.Position - root.Position
		if offset.Magnitude - child.Size.X / 2 > reach + 4 or offset.Magnitude < 0.01 then
			continue
		end
		local score = pointing:Dot((child.Position - ray.Origin).Unit)
		if score > bestScore then
			best, bestScore = offset.Unit, score
		end
	end
	return best or pointing
end

local function playSlash()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not humanoid or not animator then
		return
	end
	local track = slashTracks[humanoid]
	if not track then
		local animation = Instance.new("Animation")
		animation.AnimationId = if humanoid.RigType == Enum.HumanoidRigType.R15 then SLASH.R15 else SLASH.R6
		local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
		if not ok then
			return
		end
		loaded.Priority = Enum.AnimationPriority.Action
		slashTracks[humanoid] = loaded
		humanoid.Destroying:Once(function()
			slashTracks[humanoid] = nil
		end)
		track = loaded
	end
	track:Play(0.05)
end

-- Effects ------------------------------------------------------------------------------------------

local function anchorAt(position: Vector3, seconds: number): Part
	local anchor = Instance.new("Part")
	anchor.Name = "CombatFx"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position
	anchor.Parent = Workspace
	Debris:AddItem(anchor, seconds)
	return anchor
end

local function burst(position: Vector3, color: Color3, count: number, speed: number)
	local anchor = anchorAt(position, 1.5)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.4, 0.9)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Size = NumberSequence.new(0.7, 0)
	e.Parent = anchor
	e:Emit(count)
end

local function floatText(position: Vector3, text: string, color: Color3)
	local anchor = anchorAt(position, 1)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 34)
	billboard.AlwaysOnTop = true
	billboard.Parent = anchor
	local label = Ui.label(billboard, text, UDim2.new(), UDim2.fromScale(1, 1), color)
	label.Font = Enum.Font.GothamBlack
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.3
	TweenService:Create(billboard, TweenInfo.new(0.9), { StudsOffset = Vector3.new(0, 3.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
end

local function tracer(from: Vector3, to: Vector3, color: Color3, width: number)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local line = Instance.new("Part")
	line.Anchored = true
	line.CanCollide = false
	line.CanQuery = false
	line.CanTouch = false
	line.Material = Enum.Material.Neon
	line.Color = color
	line.Size = Vector3.new(width, width, length)
	line.CFrame = CFrame.lookAt((from + to) / 2, to)
	line.Parent = Workspace
	TweenService:Create(line, TweenInfo.new(0.35), { Transparency = 1, Size = Vector3.new(0.02, 0.02, length) }):Play()
	Debris:AddItem(line, 0.4)
end

-- Input --------------------------------------------------------------------------------------------

local function canAct(): boolean
	return diving and not downed
end

local function attack()
	local current = weapon()
	local now = os.clock()
	if not current or not canAct() or now - lastSwing < current.cooldown then
		return
	end
	local direction = aim(current.range, current.range < 20)
	local root = rootPart()
	if not direction or not root then
		return
	end
	lastSwing = now
	playSlash()
	if current.range >= 20 then
		tracer(root.Position, root.Position + direction * current.range, Color3.fromRGB(210, 240, 255), 0.12)
	end
	Remotes.get("Attack"):FireServer(direction)
end

local function fireStun()
	if not canAct() or os.clock() < stunReadyAt then
		return
	end
	local direction = aim(ArsenalConfig.StunRange, false)
	if direction then
		Remotes.get("FireStun"):FireServer(direction)
	end
end

local function bind()
	ContextActionService:BindAction("Attack", function(_, inputState: Enum.UserInputState)
		if inputState == Enum.UserInputState.Begin then
			attackHeld = true
			attack()
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			attackHeld = false
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:SetTitle("Attack", "Attack")
	ContextActionService:SetPosition("Attack", UDim2.new(1, -170, 1, -210))

	ContextActionService:BindAction("StunGun", function(_, inputState: Enum.UserInputState)
		if inputState == Enum.UserInputState.Begin then
			fireStun()
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
	ContextActionService:SetTitle("StunGun", "Stun")
	ContextActionService:SetPosition("StunGun", UDim2.new(1, -100, 1, -210))
end

local function unbind()
	ContextActionService:UnbindAction("Attack")
	ContextActionService:UnbindAction("StunGun")
	attackHeld = false
end

function CombatController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Combat"
	gui.ResetOnSpawn = false

	-- Bottom center: free during a dive, because the DIVE button is hidden then.
	local bar = Ui.frame(gui, UDim2.new(0.5, 0, 1, -14), UDim2.fromOffset(310, 54))
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Visible = false
	local function box(x: number): (Frame, Frame, TextLabel, TextLabel)
		local frame = Ui.frame(bar, UDim2.fromOffset(x, 0), UDim2.fromOffset(150, 54), Ui.Panel)
		frame.BackgroundTransparency = 0.2
		frame.ClipsDescendants = true
		local charge = Ui.frame(frame, UDim2.new(0, 0, 1, -5), UDim2.new(1, 0, 0, 5), Ui.Green)
		local name = Ui.label(frame, "", UDim2.fromOffset(8, 6), UDim2.new(1, -16, 0, 18))
		name.TextXAlignment = Enum.TextXAlignment.Center
		local hint = Ui.label(frame, "", UDim2.fromOffset(8, 27), UDim2.new(1, -16, 0, 15), Ui.Soft)
		hint.TextXAlignment = Enum.TextXAlignment.Center
		return frame, charge, name, hint
	end
	local _, weaponCharge, weaponName, weaponHint = box(0)
	local stunBox, stunCharge, stunName, stunHint = box(160)
	stunCharge.BackgroundColor3 = STUN_BLUE
	stunName.Text = "Stun Gun"

	-- Red flash at the screen edges when hurt.
	local hurt = Ui.frame(gui, UDim2.fromScale(-0.5, -0.5), UDim2.fromScale(2, 2))
	hurt.BackgroundColor3 = Color3.fromRGB(220, 30, 30)
	hurt.BackgroundTransparency = 1
	hurt.ZIndex = 0

	local stunLength = 1
	local function refreshBar()
		local current = weapon()
		weaponName.Text = if current then current.name else "Unarmed"
		weaponHint.Text = if not current
			then "Weapons are sold up top"
			elseif UserInputService.TouchEnabled then "Attack"
			else "Click to attack"
		stunBox.Visible = arsenal ~= nil and (arsenal.powerUps.StunGun or 0) > 0
		bar.Size = UDim2.fromOffset(if stunBox.Visible then 310 else 150, 54)
	end

	Remotes.get("ArsenalState").OnClientEvent:Connect(function(state: Types.ArsenalState)
		arsenal = state
		refreshBar()
	end)
	Remotes.get("StunCooldown").OnClientEvent:Connect(function(seconds: number)
		stunLength = seconds
		stunReadyAt = os.clock() + seconds
	end)
	Remotes.get("DiveState").OnClientEvent:Connect(function(state: Types.DiveState)
		downed = state.downed
		if state.diving ~= diving then
			diving = state.diving
			bar.Visible = diving
			if diving then
				refreshBar()
				bind()
			else
				unbind()
			end
		end
	end)

	Remotes.get("CombatEvent").OnClientEvent:Connect(function(event: Types.CombatEvent)
		if event.kind == "hit" then
			burst(event.position, Color3.fromRGB(190, 245, 255), 14, 12)
			floatText(
				event.position + Vector3.yAxis * 2,
				`-{math.floor(event.amount or 0)}`,
				Color3.fromRGB(255, 235, 150)
			)
		elseif event.kind == "kill" then
			burst(event.position, Color3.fromRGB(255, 220, 130), 60, 26)
			burst(event.position, Color3.fromRGB(130, 240, 255), 40, 16)
			floatText(event.position + Vector3.yAxis * 3, "DEFEATED!", Ui.Gold)
		elseif event.kind == "stun" then
			if event.from then
				tracer(event.from, event.position, STUN_BLUE, 0.4)
			end
			burst(event.position, STUN_BLUE, 40, 14)
			floatText(event.position + Vector3.yAxis * 3, "STUNNED!", STUN_BLUE)
		elseif event.kind == "hurt" then
			hurt.BackgroundTransparency = 0.55
			TweenService:Create(hurt, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
			floatText(
				event.position + Vector3.yAxis * 3,
				`-{math.ceil(event.amount or 0)}`,
				Color3.fromRGB(255, 90, 90)
			)
		end
	end)

	RunService.Heartbeat:Connect(function()
		if not diving then
			return
		end
		if attackHeld then
			attack()
		end
		local now = os.clock()
		local current = weapon()
		local charged = if current then math.clamp((now - lastSwing) / current.cooldown, 0, 1) else 0
		weaponCharge.Size = UDim2.new(charged, 0, 0, 5)
		local left = stunReadyAt - now
		stunCharge.Size = UDim2.new(1 - math.clamp(left / stunLength, 0, 1), 0, 0, 5)
		stunHint.Text = if left > 0
			then `Recharging {math.ceil(left)}s`
			elseif UserInputService.TouchEnabled then "Ready"
			else "Ready: press Q"
	end)

	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	Remotes.get("RequestArsenal"):FireServer()
end

return CombatController
