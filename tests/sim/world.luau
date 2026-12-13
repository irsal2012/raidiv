-- A small stand-in for the Roblox engine, so the real server and client code can be played
-- through under Lune: instances with signals, remotes, a virtual clock (an hour of play takes
-- seconds), and players who move and press things. Every property write is checked against
-- Roblox's own API description by @lune/roblox, so typos and wrong types fail loudly.
--
-- Not simulated: physics, rendering, replication delay, real DataStores and purchases. The client
-- and server share one instance tree. A pass here is not a substitute for a Studio playtest.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local World = {}

local unpack = table.unpack
local Vector3 = roblox.Vector3

-- Lune 0.8's CFrame.lookAt mirrors the Z axis; this one matches Roblox.
local function lookAt(at, target, up)
	local back = (at - target).Unit
	local right = (up or Vector3.yAxis):Cross(back)
	if right.Magnitude < 1e-5 then
		right = Vector3.xAxis
	end
	right = right.Unit
	local top = back:Cross(right)
	return roblox.CFrame.new(at.X, at.Y, at.Z, right.X, top.X, back.X, right.Y, top.Y, back.Y, right.Z, top.Z, back.Z)
end
local CFrame: any = setmetatable({
	lookAt = lookAt,
	new = function(a, b, ...)
		if typeof(b) == "Vector3" then
			return lookAt(a, b)
		elseif a == nil then
			return roblox.CFrame.new()
		elseif b == nil then
			return roblox.CFrame.new(a)
		end
		return roblox.CFrame.new(a, b, ...)
	end,
}, { __index = roblox.CFrame })
World.CFrame = CFrame

-- Clock and tasks --------------------------------------------------------------------------------

local FRAME = 1 / 30
local now = 1000
local queue: { any } = {}
local errors: { string } = {}
local resolveErrors: ((string) -> ())? = nil

World.errors = errors

local function report(co, err)
	local text = `{tostring(err)}\n{debug.traceback(co)}`
	table.insert(errors, text)
	if resolveErrors then
		resolveErrors(text)
	end
end

local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		report(co, err)
	end
end

local task = {}
function task.spawn(f, ...)
	local co = if type(f) == "thread" then f else coroutine.create(f)
	resume(co, ...)
	return co
end
function task.delay(seconds, f, ...)
	local co = if type(f) == "thread" then f else coroutine.create(f)
	table.insert(queue, { at = now + math.max(seconds or 0, FRAME / 2), co = co, args = table.pack(...) })
	return co
end
function task.defer(f, ...)
	return task.delay(0, f, ...)
end
function task.wait(seconds)
	local started = now
	task.delay(seconds or 0, coroutine.running())
	coroutine.yield()
	return now - started
end
function task.cancel(co)
	for i, entry in queue do
		if entry.co == co then
			table.remove(queue, i)
			return
		end
	end
end
World.task = task

function World.now(): number
	return now
end

-- Signals ----------------------------------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal
local function newSignal()
	return setmetatable({ list = {} }, Signal)
end
function Signal:Connect(f)
	local connection = { Connected = true }
	connection.f = f
	function connection:Disconnect()
		connection.Connected = false
	end
	table.insert(self.list, connection)
	return connection
end
function Signal:Once(f)
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		f(...)
	end)
	return connection
end
function Signal:Wait()
	local co = coroutine.running()
	self:Once(function(...)
		task.delay(0, co, ...)
	end)
	return coroutine.yield()
end
function Signal:Fire(...)
	for _, connection in table.clone(self.list) do
		if connection.Connected then
			task.spawn(connection.f, ...)
		end
	end
	for i = #self.list, 1, -1 do
		if not self.list[i].Connected then
			table.remove(self.list, i)
		end
	end
end
World.newSignal = newSignal

-- Instances ----------------------------------------------------------------------------------------------

local SIGNALS: { [string]: boolean } = {}
for _, name in
	{
		"ChildAdded",
		"ServerRestartScheduled",
		"ChildRemoved",
		"DescendantAdded",
		"DescendantRemoving",
		"AncestryChanged",
		"Destroying",
		"Triggered",
		"PromptShown",
		"PromptHidden",
		"OnServerEvent",
		"OnClientEvent",
		"PlayerAdded",
		"PlayerRemoving",
		"CharacterAdded",
		"CharacterRemoving",
		"Died",
		"Heartbeat",
		"RenderStepped",
		"PreSimulation",
		"PreRender",
		"Stepped",
		"Activated",
		"PromptGamePassPurchaseFinished",
		"PromptProductPurchaseFinished",
		"InputBegan",
		"InputEnded",
		"InputChanged",
		"StateChanged",
		"Chatted",
		"FocusLost",
		"Touched",
		"Ended",
		"GameInvitePromptClosed",
		"LastInputTypeChanged",
		"MouseEnter",
		"MouseLeave",
		"PlayerMembershipChanged",
		"Changed",
		"HealthChanged",
	}
do
	SIGNALS[name] = true
end

local raw: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any -- proxy -> internals
local proxyMeta: any = {}
local methods: { [string]: any } = {}
local isACache: { [string]: { [string]: boolean } } = {}
local defaults: { [string]: { [string]: any } } = {}
local counts = { parts = 0 }

local FALLBACK: { [string]: any } = {
	WorldPivot = CFrame.new(),
	PivotOffset = CFrame.new(),
	CFrame = CFrame.new(),
	Size = Vector3.new(4, 1.2, 2),
	LocalTransparencyModifier = 0,
	Health = 100,
	MaxHealth = 100,
	WalkSpeed = 16,
	AssemblyLinearVelocity = Vector3.zero,
	AssemblyAngularVelocity = Vector3.zero,
	MoveDirection = Vector3.zero,
	Visible = true,
	AbsoluteSize = roblox.Vector2.new(1280, 720),
	AbsolutePosition = roblox.Vector2.new(0, 0),
	ViewportSize = roblox.Vector2.new(1280, 720),
	IsLoaded = true,
	TouchEnabled = false,
	MouseEnabled = true,
	KeyboardEnabled = true,
	GamepadEnabled = false,
	PlaceId = 1,
	JobId = "sim",
	CreatorId = 1,
	CreatorType = roblox.Enum.CreatorType.User,
	PrivateServerId = "",
	PrivateServerOwnerId = 0,
	TimeLength = 1,
	IsPlaying = false,
	Character = false,
	PrimaryPart = false,
	Adornee = false,
	Attachment0 = false,
	Attachment1 = false,
	Part0 = false,
	Part1 = false,
	CurrentCamera = false,
	SoundGroup = false,
	LocalPlayer = false,
}
local INSTANCE_PROPS = {
	Character = true,
	PrimaryPart = true,
	Adornee = true,
	Attachment0 = true,
	Attachment1 = true,
	Part0 = true,
	Part1 = true,
	CurrentCamera = true,
	SoundGroup = true,
	LocalPlayer = true,
	CameraSubject = true,
}
-- Real and writable at run time, but missing from the file-format description Lune uses.
local UNCHECKED = {
	LocalTransparencyModifier = true,
	Character = true,
	AssemblyLinearVelocity = true,
	DisplayName = true,
	UserId = true,
	Name = true,
	AssemblyAngularVelocity = true,
	AbsoluteSize = true,
	ViewportSize = true,
	MoveDirection = true,
	PrimaryPart = true,
	CFrame = true,
	TimePosition = true,
	CurrentCamera = true,
	WorldPivot = true,
	LocalPlayer = true,
	Health = true,
	MouseIconEnabled = true,
	WaterWaveSize = true,
	Focus = true,
	IsPlaying = true,
	Playing = true,
	ModalEnabled = true,
	MouseEnabled = true,
	TouchEnabled = true,
	ProcessReceipt = true,
	RigType = true,
}

local function isA(className: string, wanted: string): boolean
	local known = isACache[className]
	if not known then
		known = {}
		isACache[className] = known
	end
	if known[wanted] == nil then
		known[wanted] = roblox.Instance.new(className):IsA(wanted)
	end
	return known[wanted]
end

local function newInstance(className: string, parent: any?)
	local self = {
		class = className,
		props = { Name = className },
		attributes = {},
		children = {},
		signals = {},
		parent = nil,
		shadow = roblox.Instance.new(className),
		destroyed = false,
	}
	local proxy = setmetatable({}, proxyMeta)
	raw[proxy] = self
	if className == "Part" then
		counts.parts += 1
	end
	if parent then
		proxy.Parent = parent
	end
	return proxy
end
World.newInstance = newInstance

local function signalOf(self, name: string)
	local signal = self.signals[name]
	if not signal then
		signal = newSignal()
		self.signals[name] = signal
	end
	return signal
end
local function fire(proxy, name: string, ...)
	local signal = raw[proxy].signals[name]
	if signal then
		signal:Fire(...)
	end
end
World.fire = fire

local function eachDescendant(proxy, visit)
	for _, child in raw[proxy].children do
		visit(child)
		eachDescendant(child, visit)
	end
end

local function setParent(proxy, parent)
	local self = raw[proxy]
	if self.destroyed and parent ~= nil then
		error(`The Parent property of {self.props.Name} is locked`)
	end
	local old = self.parent
	if old == parent then
		return
	end
	if old then
		local siblings = raw[old].children
		table.remove(siblings, table.find(siblings, proxy) :: number)
		self.parent = nil
		fire(old, "ChildRemoved", proxy)
	end
	self.parent = parent
	if parent then
		table.insert(raw[parent].children, proxy)
		fire(parent, "ChildAdded", proxy)
		local at = parent
		while at do
			if raw[at].signals.DescendantAdded then
				fire(at, "DescendantAdded", proxy)
				eachDescendant(proxy, function(d)
					fire(at, "DescendantAdded", d)
				end)
			end
			at = raw[at].parent
		end
	end
	fire(proxy, "AncestryChanged", proxy, parent)
	eachDescendant(proxy, function(d)
		fire(d, "AncestryChanged", proxy, parent)
	end)
end

local function readDefault(self, name: string)
	local cache = defaults[self.class]
	if not cache then
		cache = {}
		defaults[self.class] = cache
	end
	local known = cache[name]
	if known == nil then
		local ok, value = pcall(function()
			return self.shadow[name]
		end)
		if ok then
			known = { value }
		elseif FALLBACK[name] ~= nil then
			known = { FALLBACK[name] or nil }
		else
			error(`{name} is not a valid member of {self.class} "{self.props.Name}"`, 3)
		end
		cache[name] = known
	end
	return known[1]
end

proxyMeta.__type = "Instance"
proxyMeta.__tostring = function(proxy)
	return raw[proxy].props.Name
end
proxyMeta.__index = function(proxy, name)
	local self = raw[proxy]
	if name == "Parent" then
		return self.parent
	elseif name == "ClassName" then
		return self.class
	end
	local method = (self.methods and self.methods[name]) or methods[name]
	if method then
		return method
	elseif SIGNALS[name] then
		return signalOf(self, name)
	elseif name == "Position" and isA(self.class, "BasePart") then
		return proxy.CFrame.Position
	end
	local value = self.props[name]
	if value ~= nil then
		return value
	end
	for _, child in self.children do
		if raw[child].props.Name == name then
			return child
		end
	end
	if self.class == "Terrain" and methods[name] then
		return methods[name]
	end
	return readDefault(self, name)
end
proxyMeta.__newindex = function(proxy, name, value)
	local self = raw[proxy]
	if name == "Parent" then
		setParent(proxy, value)
		return
	elseif name == "Position" and isA(self.class, "BasePart") then
		assert(typeof(value) == "Vector3", "Position wants a Vector3")
		self.props.CFrame = proxy.CFrame.Rotation + value
		return
	end
	if raw[value] then
		if not INSTANCE_PROPS[name] then
			error(`{name} can't hold an instance`, 2)
		end
	elseif value ~= nil and not UNCHECKED[name] then
		local ok, err = pcall(function()
			self.shadow[name] = value
		end)
		if not ok then
			error(`{self.class}.{name} = {tostring(value)}: {string.split(tostring(err), "\n")[2] or err}`, 2)
		end
	end
	local before = self.props[name]
	self.props[name] = value
	if before ~= value then
		local changed = self.signals[`changed:{name}`]
		if changed then
			changed:Fire()
		end
		if self.class == "Humanoid" and name == "Health" and value <= 0 and not self.died then
			self.died = true
			fire(proxy, "Died")
		end
	end
end

-- Instance methods ----------------------------------------------------------------------------------------

function methods.GetChildren(proxy)
	return table.clone(raw[proxy].children)
end
function methods.GetDescendants(proxy)
	local list = {}
	eachDescendant(proxy, function(d)
		table.insert(list, d)
	end)
	return list
end
function methods.FindFirstChild(proxy, name, recursive)
	for _, child in raw[proxy].children do
		if raw[child].props.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in raw[proxy].children do
			local found = methods.FindFirstChild(child, name, true)
			if found then
				return found
			end
		end
	end
	return nil
end
function methods.FindFirstChildOfClass(proxy, class)
	for _, child in raw[proxy].children do
		if raw[child].class == class then
			return child
		end
	end
	return nil
end
function methods.FindFirstChildWhichIsA(proxy, class)
	for _, child in raw[proxy].children do
		if isA(raw[child].class, class) then
			return child
		end
	end
	return nil
end
function methods.FindFirstAncestorOfClass(proxy, class)
	local at = raw[proxy].parent
	while at and raw[at].class ~= class do
		at = raw[at].parent
	end
	return at
end
function methods.WaitForChild(proxy, name, timeout)
	local deadline = now + (timeout or 60)
	while true do
		local found = methods.FindFirstChild(proxy, name)
		if found then
			return found
		elseif now > deadline then
			if timeout then
				return nil
			end
			error(`Infinite yield: {raw[proxy].props.Name}:WaitForChild("{name}")`)
		end
		task.wait()
	end
end
function methods.IsA(proxy, class)
	return isA(raw[proxy].class, class)
end
function methods.IsDescendantOf(proxy, ancestor)
	local at = raw[proxy].parent
	while at do
		if at == ancestor then
			return true
		end
		at = raw[at].parent
	end
	return false
end
function methods.Destroy(proxy)
	local self = raw[proxy]
	if self.destroyed then
		return
	end
	fire(proxy, "Destroying")
	setParent(proxy, nil)
	self.destroyed = true
	for _, child in table.clone(self.children) do
		child:Destroy()
	end
	for _, signal in self.signals do
		table.clear(signal.list)
	end
end
function methods.ClearAllChildren(proxy)
	for _, child in table.clone(raw[proxy].children) do
		child:Destroy()
	end
end
function methods.Clone(proxy)
	local self = raw[proxy]
	local copy = newInstance(self.class)
	for name, value in self.props do
		raw[copy].props[name] = value
	end
	for name, value in self.attributes do
		raw[copy].attributes[name] = value
	end
	for _, child in self.children do
		child:Clone().Parent = copy
	end
	return copy
end
function methods.GetFullName(proxy)
	local self = raw[proxy]
	return if self.parent then `{self.parent:GetFullName()}.{self.props.Name}` else self.props.Name
end
function methods.GetAttribute(proxy, name)
	return raw[proxy].attributes[name]
end
function methods.SetAttribute(proxy, name, value)
	local self = raw[proxy]
	if value ~= nil then
		self.shadow:SetAttribute(name, value) -- errors on types attributes can't hold
	end
	if self.attributes[name] ~= value then
		self.attributes[name] = value
		local changed = self.signals[`attribute:{name}`]
		if changed then
			changed:Fire()
		end
	end
end
function methods.GetAttributeChangedSignal(proxy, name)
	return signalOf(raw[proxy], `attribute:{name}`)
end
function methods.GetPropertyChangedSignal(proxy, name)
	return signalOf(raw[proxy], `changed:{name}`)
end

-- Models and parts
local function boundsOf(model)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	eachDescendant(model, function(d)
		if isA(raw[d].class, "BasePart") then
			local cf, size = d.CFrame, d.Size
			local x, y, z = cf.RightVector * size.X / 2, cf.UpVector * size.Y / 2, cf.LookVector * size.Z / 2
			local half = Vector3.new(
				math.abs(x.X) + math.abs(y.X) + math.abs(z.X),
				math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
				math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)
			)
			low, high = low:Min(cf.Position - half), high:Max(cf.Position + half)
		end
	end)
	return low, high
end
World.boundsOf = boundsOf
function methods.GetBoundingBox(proxy)
	local low, high = boundsOf(proxy)
	return CFrame.new((low + high) / 2), high - low
end
function methods.GetExtentsSize(proxy)
	local low, high = boundsOf(proxy)
	return high - low
end
function methods.GetPivot(proxy)
	local self = raw[proxy]
	if isA(self.class, "BasePart") then
		return proxy.CFrame * proxy.PivotOffset
	elseif self.props.PrimaryPart then
		return self.props.PrimaryPart.CFrame * self.props.PrimaryPart.PivotOffset
	elseif self.props.WorldPivot then
		return self.props.WorldPivot
	end
	local low, high = boundsOf(proxy)
	return CFrame.new((low + high) / 2)
end
function methods.PivotTo(proxy, target)
	local self = raw[proxy]
	assert(typeof(target) == "CFrame", "PivotTo wants a CFrame")
	if isA(self.class, "BasePart") then
		proxy.CFrame = target
		return
	end
	local change = target * methods.GetPivot(proxy):Inverse()
	eachDescendant(proxy, function(d)
		if isA(raw[d].class, "BasePart") then
			raw[d].props.CFrame = change * d.CFrame
		elseif raw[d].class == "Model" and raw[d].props.WorldPivot then
			raw[d].props.WorldPivot = change * raw[d].props.WorldPivot
		end
	end)
	if not self.props.PrimaryPart then
		self.props.WorldPivot = target
	end
end
function methods.Emit() end
function methods.Play(proxy)
	raw[proxy].props.IsPlaying = true
end
function methods.Stop(proxy)
	raw[proxy].props.IsPlaying = false
end
function methods.GetState(proxy)
	local root = proxy.Parent and proxy.Parent:FindFirstChild("HumanoidRootPart")
	local under = root ~= nil and root.Position.Y < -1
	return if under then roblox.Enum.HumanoidStateType.Swimming else roblox.Enum.HumanoidStateType.Running
end
function methods.ChangeState() end
function methods.LoadAnimation()
	local track = newInstance("AnimationTrack")
	return track
end

-- Remotes: server and client share the tree, so each call just hands its arguments across.
World.sent = {} :: { [any]: { [string]: { any } } } -- player -> remote -> list of packed args
local clientOf: any = nil
function methods.FireClient(proxy, player, ...)
	assert(raw[player] and raw[player].class == "Player", "FireClient wants a player")
	local log = World.sent[player] or {}
	World.sent[player] = log
	local name = proxy.Name
	log[name] = log[name] or {}
	table.insert(log[name], table.pack(...))
	if player == clientOf then
		fire(proxy, "OnClientEvent", ...)
	end
end
function methods.FireAllClients(proxy, ...)
	for _, player in World.players:GetPlayers() do
		proxy:FireClient(player, ...)
	end
end
function methods.FireServer(proxy, ...)
	assert(clientOf, "FireServer without a client")
	fire(proxy, "OnServerEvent", clientOf, ...)
end

-- Services ----------------------------------------------------------------------------------------------------

local game = newInstance("DataModel")
raw[game].props.Name = "game"
local serviceByName: { [string]: any } = {}
local SERVICE_METHODS: { [string]: { [string]: any } } = {}

local function service(name: string)
	if not serviceByName[name] then
		local s = newInstance(name)
		raw[s].parent = game
		table.insert(raw[game].children, s)
		raw[s].methods = SERVICE_METHODS[name]
		serviceByName[name] = s
	end
	return serviceByName[name]
end
World.service = service
raw[game].methods = {
	GetService = function(_, name)
		return service(name)
	end,
	IsLoaded = function()
		return true
	end,
	BindToClose = function() end,
}
World.game = game

World.ownedPasses = {} :: { [string]: boolean } -- "userId:passId"
World.passChecksFail = false
World.prompted = {} :: { any }
World.productInfo = {} :: { [number]: any }
SERVICE_METHODS.MarketplaceService = {
	UserOwnsGamePassAsync = function(_, userId, passId)
		if World.passChecksFail then
			error("HTTP 500")
		end
		return World.ownedPasses[`{userId}:{passId}`] == true
	end,
	PromptGamePassPurchase = function(_, player, id)
		table.insert(World.prompted, { player = player, id = id })
	end,
	PromptProductPurchase = function(_, player, id)
		table.insert(World.prompted, { player = player, id = id })
	end,
	GetProductInfo = function(_, id)
		return World.productInfo[id] or error("no such product")
	end,
}
SERVICE_METHODS.HttpService = {
	GenerateGUID = function()
		World.guid = (World.guid or 0) + 1
		return `guid-{World.guid}`
	end,
}
SERVICE_METHODS.AnalyticsService = setmetatable({}, {
	__index = function(_, name)
		return if string.sub(name, 1, 3) == "Log" then function() end else nil
	end,
}) :: any
SERVICE_METHODS.MessagingService = {
	SubscribeAsync = function()
		return { Disconnect = function() end }
	end,
	PublishAsync = function() end,
}
local function dataStore()
	local data: { [string]: any } = {}
	return {
		GetAsync = function(_, key)
			return data[key]
		end,
		SetAsync = function(_, key, value)
			data[key] = value
		end,
		UpdateAsync = function(_, key, f)
			data[key] = f(data[key])
			return data[key]
		end,
		RemoveAsync = function(_, key)
			data[key] = nil
		end,
		GetSortedAsync = function()
			local page = {}
			for key, value in data do
				table.insert(page, { key = key, value = value })
			end
			table.sort(page, function(a, b)
				return a.value > b.value
			end)
			return {
				IsFinished = true,
				GetCurrentPage = function()
					return page
				end,
			}
		end,
	}
end
SERVICE_METHODS.DataStoreService = { GetDataStore = dataStore, GetOrderedDataStore = dataStore }
SERVICE_METHODS.ContextActionService = {
	BindAction = function(_, name, handler, _, ...)
		World.actions[name] = handler
		for _, input in { ... } do
			assert(string.find(tostring(input), "%w"), "bad input")
		end
	end,
	UnbindAction = function(_, name)
		World.actions[name] = nil
	end,
	SetTitle = function() end,
	SetPosition = function() end,
	GetButton = function()
		return nil
	end,
}
World.actions = {} :: { [string]: any }
SERVICE_METHODS.UserInputService = {
	GetMouseLocation = function()
		return roblox.Vector2.new(640, 360)
	end,
	GetLastInputType = function()
		return roblox.Enum.UserInputType.MouseMovement
	end,
	IsKeyDown = function()
		return false
	end,
}
SERVICE_METHODS.TweenService = {
	Create = function(_, instance, _, goals)
		return {
			Completed = newSignal(),
			Cancel = function() end,
			Pause = function() end,
			Play = function()
				for name, value in goals do
					instance[name] = value
				end
			end,
		}
	end,
}
SERVICE_METHODS.Debris = {
	AddItem = function(_, instance, seconds)
		task.delay(seconds, function()
			instance:Destroy()
		end)
	end,
}
SERVICE_METHODS.StarterGui = { SetCore = function() end, SetCoreGuiEnabled = function() end }
SERVICE_METHODS.SocialService = {
	CanSendGameInviteAsync = function()
		return true
	end,
	PromptGameInvite = function() end,
}
SERVICE_METHODS.SoundService = { PlayLocalSound = function() end }
SERVICE_METHODS.ContentProvider = { PreloadAsync = function() end }
SERVICE_METHODS.GuiService = {}
SERVICE_METHODS.TextChatService = {}
SERVICE_METHODS.ProximityPromptService = {}
SERVICE_METHODS.CollectionService = {}

local workspace = service("Workspace")
World.workspace = workspace

-- Rays against every collidable box in the filter (only the zone is ever used).
local rayCache: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
SERVICE_METHODS.Workspace = {
	GetServerTimeNow = function()
		return 1.8e9 + now
	end,
	Raycast = function(_, origin, direction, params)
		local boxes = rayCache[params]
		if not boxes then
			boxes = {}
			for _, root in params.FilterDescendantsInstances do
				eachDescendant(root, function(d)
					if isA(raw[d].class, "BasePart") and d.CanQuery then
						table.insert(boxes, { inverse = d.CFrame:Inverse(), half = d.Size / 2, part = d })
					end
				end)
			end
			rayCache[params] = boxes
		end
		for _, box in boxes do
			local from = box.inverse * origin
			local to = box.inverse * (origin + direction)
			local enter, leave = 0, 1
			for _, axis in { "X", "Y", "Z" } do
				local a, b, h = from[axis], to[axis], box.half[axis]
				if math.abs(b - a) < 1e-9 then
					if math.abs(a) > h then
						enter = 2
					end
				else
					local t1, t2 = (-h - a) / (b - a), (h - a) / (b - a)
					enter, leave = math.max(enter, math.min(t1, t2)), math.min(leave, math.max(t1, t2))
				end
			end
			if enter <= leave then
				return { Instance = box.part, Position = origin + direction * enter }
			end
		end
		return nil
	end,
}
raw[workspace].methods = SERVICE_METHODS.Workspace

World.waterFills = {} :: { any }
local terrain = newInstance("Terrain", workspace)
raw[terrain].methods = {
	FillBlock = function(_, cframe, size, material)
		table.insert(World.waterFills, { cframe = cframe, size = size, material = material })
	end,
	Clear = function()
		table.clear(World.waterFills)
	end,
}
local camera = newInstance("Camera", workspace)
raw[camera].methods = {
	ViewportPointToRay = function()
		return { Origin = camera.CFrame.Position, Direction = camera.CFrame.LookVector }
	end,
	WorldToViewportPoint = function()
		return Vector3.new(640, 360, 10), true
	end,
}
raw[camera].methods.WorldToScreenPoint = raw[camera].methods.WorldToViewportPoint
raw[workspace].props.CurrentCamera = camera
World.camera = camera

local players = service("Players")
World.players = players
raw[players].methods = {
	GetPlayers = function()
		local list = {}
		for _, child in raw[players].children do
			if raw[child].class == "Player" then
				table.insert(list, child)
			end
		end
		return list
	end,
	GetPlayerByUserId = function(_, id)
		for _, child in raw[players].children do
			if child.UserId == id then
				return child
			end
		end
		return nil
	end,
	GetPlayerFromCharacter = function(_, character)
		for _, child in raw[players].children do
			if child.Character == character then
				return child
			end
		end
		return nil
	end,
	GetNameFromUserIdAsync = function(_, id)
		return `User{id}`
	end,
}

-- Loading the game's code ------------------------------------------------------------------------------------------

local sources: { [any]: string } = {}
-- Read up front: Lune's file reads yield to its own scheduler, outside our clock.
local code: { [string]: string } = {}
World.studio = false

local function mount(folder: string, parent: any, name: string)
	local node
	for _, init in { "init.server.luau", "init.client.luau", "init.luau" } do
		if fs.isFile(`{folder}/{init}`) then
			node = newInstance(if init == "init.luau" then "ModuleScript" else "Script")
			sources[node] = `{folder}/{init}`
			code[sources[node]] = fs.readFile(sources[node])
		end
	end
	node = node or newInstance("Folder")
	node.Name = name
	for _, entry in fs.readDir(folder) do
		local path = `{folder}/{entry}`
		if fs.isDir(path) then
			mount(path, node, entry)
		elseif string.match(entry, "%.luau$") and not string.match(entry, "^init%.") then
			local module = newInstance("ModuleScript")
			module.Name = string.gsub(entry, "%.luau$", "")
			module.Parent = node
			sources[module] = path
			code[path] = fs.readFile(path)
		end
	end
	node.Parent = parent
	return node
end

local Random = {}
Random.__index = Random
function Random.new(seed)
	return setmetatable({ state = (seed or math.random(1, 2 ^ 30)) % 2147483647 + 1 }, Random)
end
function Random:NextNumber(low, high)
	self.state = self.state * 48271 % 2147483647
	local n = self.state / 2147483647
	return if low then low + (high - low) * n else n
end
function Random:NextInteger(low, high)
	return math.min(high, low + math.floor(self:NextNumber() * (high - low + 1)))
end
function Random:NextUnitVector()
	return Vector3.new(self:NextNumber(-1, 1), self:NextNumber(-1, 1), self:NextNumber(-1, 1)).Unit
end
function Random:Shuffle(list)
	for i = #list, 2, -1 do
		local j = self:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end
World.Random = Random

World.warnings = {} :: { string }

-- One side (server or client): its own module cache and its own idea of RunService.
function World.side(isServer: boolean, overrides: { [string]: any })
	local cache: { [any]: any } = {}
	local side = {}
	local runService = setmetatable({}, {
		__type = "Instance",
		__index = function(_, name)
			if name == "IsServer" then
				return function()
					return isServer
				end
			elseif name == "IsClient" then
				return function()
					return not isServer
				end
			elseif name == "IsStudio" then
				return function()
					return World.studio
				end
			elseif name == "BindToRenderStep" then
				return function(_, _, _, f)
					service("RunService").RenderStepped:Connect(f)
				end
			end
			return service("RunService")[name]
		end,
	})
	local sideGame = setmetatable({}, {
		__type = "Instance",
		__index = function(_, name)
			if name == "GetService" then
				return function(_, wanted)
					return if wanted == "RunService" then runService else service(wanted)
				end
			end
			return (game :: any)[name]
		end,
	})
	local environment = {
		game = sideGame,
		workspace = workspace,
		task = task,
		os = setmetatable({
			clock = function()
				return now
			end,
			time = function(t)
				return if t then os.time(t) else math.floor(1.8e9 + now)
			end,
		}, { __index = os }),
		print = function() end,
		warn = function(...)
			table.insert(World.warnings, table.concat({ tostring((...)) }, " "))
		end,
		Instance = { new = newInstance },
		Random = Random,
		RaycastParams = {
			new = function()
				return { FilterDescendantsInstances = {}, IgnoreWater = false }
			end,
		},
		TweenInfo = {
			new = function()
				return {}
			end,
		},
		typeof = function(value)
			return if raw[value] then "Instance" else typeof(value)
		end,
	}
	for _, name in
		{
			"Vector3",
			"Vector2",
			"CFrame",
			"Color3",
			"ColorSequence",
			"ColorSequenceKeypoint",
			"NumberRange",
			"NumberSequence",
			"NumberSequenceKeypoint",
			"UDim",
			"UDim2",
			"Enum",
			"Region3",
			"Rect",
			"Font",
			"PhysicalProperties",
			"BrickColor",
			"Ray",
		}
	do
		environment[name] = (roblox :: any)[name]
	end
	environment.CFrame = CFrame

	function side.require(module)
		if cache[module] == nil then
			local path = sources[module]
			assert(path, `nothing to require at {tostring(module)}`)
			if overrides[module.Name] then
				cache[module] = overrides[module.Name]
			else
				local scope = table.clone(environment) :: any
				scope.script = module
				scope.require = side.require
				local chunk = luau.load(code[path], { debugName = path, environment = scope })
				cache[module] = { chunk() }
				cache[module] = cache[module][1]
			end
		end
		return cache[module]
	end
	function side.run(node)
		local scope = table.clone(environment) :: any
		scope.script = node
		scope.require = side.require
		task.spawn(luau.load(code[sources[node]], { debugName = sources[node], environment = scope }))
	end
	return side
end

-- Saved data: a stand-in for the vendored ProfileStore.
local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end
World.deepCopy = deepCopy
World.saves = {} :: { [string]: any }
World.savesFail = false
World.loadDelay = 0.3
local ProfileStore = {
	New = function(_, template)
		return {
			StartSessionAsync = function(_, key)
				task.wait(World.loadDelay)
				local profile: any = {
					Data = deepCopy(World.saves[key] or template),
					OnSessionEnd = newSignal(),
					OnAfterSave = newSignal(),
					active = true,
				}
				function profile:AddUserId() end
				function profile:Reconcile()
					for k, v in template do
						if profile.Data[k] == nil then
							profile.Data[k] = deepCopy(v)
						end
					end
				end
				function profile:IsActive()
					return profile.active
				end
				function profile:Save()
					task.delay(0.5, function()
						if not World.savesFail then
							World.saves[key] = deepCopy(profile.Data)
							profile.LastSavedData = World.saves[key]
							profile.OnAfterSave:Fire(profile.LastSavedData)
						end
					end)
				end
				function profile:EndSession()
					if profile.active then
						profile.active = false
						World.saves[key] = deepCopy(profile.Data)
						profile.OnSessionEnd:Fire()
					end
				end
				return profile
			end,
			SetExperimentalFeatures = function() end,
		}
	end,
}

local replicated = service("ReplicatedStorage")
mount("src/shared", replicated, "Shared")
local serverNode = mount("src/server", service("ServerScriptService"), "Server")

-- Modules replaced by name on both sides. Set before booting.
World.overrides = { ProfileStore = ProfileStore } :: { [string]: any }
World.server = World.side(true, World.overrides)
function World.bootServer()
	World.server.run(serverNode)
	World.step(0.1)
	local services = {}
	for _, module in serverNode.Services:GetChildren() do
		services[module.Name] = World.server.require(module)
	end
	return services
end
function World.shared(...)
	local node = replicated.Shared
	for _, name in { ... } do
		node = node[name]
	end
	return World.server.require(node)
end

-- Players -----------------------------------------------------------------------------------------------------------

local function spawnCharacter(player)
	local old = player.Character
	if old then
		old:Destroy()
	end
	local character = newInstance("Model")
	character.Name = player.Name
	for name, size in
		{
			HumanoidRootPart = { 2, 2, 1 },
			Head = { 1.2, 1.2, 1.2 },
			UpperTorso = { 2, 1.6, 1 },
			LowerTorso = { 2, 0.4, 1 },
			LeftUpperLeg = { 1, 1.2, 1 },
			LeftLowerLeg = { 1, 1.2, 1 },
			LeftFoot = { 1, 0.3, 1 },
			RightUpperLeg = { 1, 1.2, 1 },
			RightLowerLeg = { 1, 1.2, 1 },
			RightFoot = { 1, 0.3, 1 },
			RightHand = { 1, 0.3, 1 },
			LeftHand = { 1, 0.3, 1 },
		}
	do
		local part = newInstance("Part", character)
		part.Name = name
		part.Size = Vector3.new(unpack(size))
	end
	character.PrimaryPart = character.HumanoidRootPart
	local humanoid = newInstance("Humanoid", character)
	raw[humanoid].props.RigType = roblox.Enum.HumanoidRigType.R15
	newInstance("Animator", humanoid)
	character.HumanoidRootPart.CFrame = CFrame.new(World.spawnPoint)
	character.Parent = workspace
	raw[player].props.Character = character
	humanoid.Died:Connect(function()
		task.delay(5, function()
			if player.Parent == players and player.Character == character then
				spawnCharacter(player)
			end
		end)
	end)
	fire(player, "CharacterAdded", character)
end
World.spawnPoint = Vector3.new(40, 4, 0)

function World.join(userId: number, name: string)
	local player = newInstance("Player")
	player.Name = name
	player.DisplayName = name
	player.UserId = userId
	raw[player].props.UserId = userId
	raw[player].methods = {
		Kick = function(_, reason)
			World.kicked[userId] = reason or true
			if player.Parent then
				World.leave(player)
			end
		end,
		GetJoinData = function()
			return {}
		end,
		IsFriendsWith = function()
			return false
		end,
		IsFriendsWithAsync = function()
			return false
		end,
		GetMouse = function()
			return {}
		end,
		LoadCharacter = spawnCharacter,
	}
	newInstance("PlayerGui", player).Name = "PlayerGui"
	newInstance("PlayerScripts", player).Name = "PlayerScripts"
	player.Parent = players
	fire(players, "PlayerAdded", player)
	spawnCharacter(player)
	return player
end
World.kicked = {} :: { [number]: any }

function World.leave(player)
	fire(players, "PlayerRemoving", player)
	setParent(player, nil)
	if player.Character then
		player.Character:Destroy()
	end
end

-- Runs the client code as `player`. One client per run.
function World.bootClient(player)
	clientOf = player
	raw[players].props.LocalPlayer = player
	local node = mount("src/client", player.PlayerScripts, "Client")
	World.client = World.side(false, World.overrides)
	World.client.run(node)
	return player.PlayerGui
end

-- Time --------------------------------------------------------------------------------------------------------------------

local movers: { [any]: (number) -> () } = {}

-- Walks or swims the player in a straight line; returns when there.
function World.travel(player, to, speed: number?)
	local done = false
	movers[player] = function(dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or character.Humanoid.Health <= 0 then
			done = true
			return
		end
		local delta = to - root.Position
		local step = (speed or character.Humanoid.WalkSpeed) * dt
		if delta.Magnitude <= step then
			root.Position = to
			raw[root].props.AssemblyLinearVelocity = Vector3.zero
			done = true
		else
			root.CFrame = CFrame.new(root.Position + delta.Unit * step)
			raw[root].props.AssemblyLinearVelocity = delta.Unit * step / dt
		end
	end
	local deadline = now + 120
	while not done and now < deadline do
		World.step(FRAME)
	end
	movers[player] = nil
	return done and now < deadline
end

function World.place(player, at)
	player.Character.HumanoidRootPart.CFrame = CFrame.new(at)
end

World.onFrame = nil :: (() -> ())?
function World.step(seconds: number)
	local finish = now + seconds - 1e-6
	while now < finish do
		now += FRAME
		for _, move in movers do
			move(FRAME)
		end
		local due = {}
		for i = #queue, 1, -1 do
			if queue[i].at <= now then
				table.insert(due, table.remove(queue, i))
			end
		end
		table.sort(due, function(a, b)
			return a.at < b.at
		end)
		for _, entry in due do
			resume(entry.co, unpack(entry.args, 1, entry.args.n))
		end
		fire(service("RunService"), "Heartbeat", FRAME)
		fire(service("RunService"), "PreSimulation", FRAME)
		fire(service("RunService"), "RenderStepped", FRAME)
		if World.onFrame then
			World.onFrame()
		end
	end
end

-- What an exploiter can do: fire any remote with anything, and trigger any prompt from anywhere.
function World.fireRemote(player, name: string, ...)
	fire(replicated.Remotes[name], "OnServerEvent", player, ...)
end
function World.trigger(player, prompt)
	fire(prompt, "Triggered", player)
end
-- Last message of a kind sent to the player.
function World.last(player, name: string)
	local log = World.sent[player] and World.sent[player][name]
	return log and log[#log]
end
World.partCount = function()
	return counts.parts
end
World.raw = raw

return World
