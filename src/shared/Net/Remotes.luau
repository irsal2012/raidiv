--!strict
-- RemoteEvent registry. The server creates them; clients wait for them.
-- Phase 2 replaces this with Zap-generated typed remotes.
--
--   StartDive  client -> server  ()
--   SetSprint  client -> server  (sprinting: boolean)
--   SetLamp    client -> server  (on: boolean)
--   DiveState  server -> client  (Types.DiveState)
--   Notify     server -> client  (message: string)
--   BuyUpgrade   client -> server  (track: string)
--   SquadInvite          client -> server  (targetUserId: number)
--   SquadRespond         client -> server  (fromUserId: number, accept: boolean)
--   SquadLeave           client -> server  ()
--   SquadState           server -> client  (Types.SquadState)
--   SquadInviteReceived  server -> client  (fromUserId: number, fromName: string)
--   Ping                 client -> server  (position: Vector3)
--   PingShown            server -> client  (position: Vector3, kind: Types.PingKind, label: string, fromName: string)
--   DropRelic            client -> server  ()
--   RequestCollection    client -> server  ()
--   CollectionState      server -> client  (Types.CollectionState)
--   OpenDisplayPicker    server -> client  (slot: string, items: { Types.DisplayItem })
--   ChooseDisplay        client -> server  (slot: string, relicId: string)
--   TutorialState        server -> client  (step: string, relicsTaken: number)
--   TutorialSkip         client -> server  ()
--   SonarPing            server -> client  (hits: { Types.SonarHit })
--   ShopRequest          client -> server  ()
--   ShopState            server -> client  (Types.ShopState)
--   ShopBuyCosmetic      client -> server  (id: string)
--   ShopEquip            client -> server  (id: string)
--   ShopUnequip          client -> server  (slot: string)
--   CosmeticEquipped     server -> client  (slot: string)   after a successful equip
--   OpenSell             server -> client  (items: { Types.RelicItem })
--   SellRelics           client -> server  (relicIds: { string })
--   SellResult           server -> client  (sold: number, total: number, items: { Types.RelicItem })   what's left
--   RequestInventory     client -> server  ()
--   InventoryState       server -> client  (Types.InventoryState)
--   OpenShop             server -> client  (tab: "powerups" | "weapons")
--   ArsenalState         server -> client  (Types.ArsenalState)
--   RequestArsenal       client -> server  ()
--   BuyWeapon            client -> server  (id: string)
--   EquipWeapon          client -> server  (id: string)
--   BuyPowerUp           client -> server  (id: string)
--   BuyBackpack          client -> server  (slots: number)
--   BuyWithRobux         client -> server  (productKey: string)   the server opens Roblox's prompt
--   Attack               client -> server  (aim: Vector3)   direction only; the server finds the target
--   FireStun             client -> server  (aim: Vector3)
--   StunCooldown         server -> client  (seconds: number)
--   CombatEvent          server -> client  (Types.CombatEvent)
--   RareFind             server -> client  (finder: string, relicKey: string, mutation: string?, mine: boolean)
--   DevGrant             client -> server  ()   Studio-only test Coins
--   DevWarden            client -> server  ()   Studio-only: summon the Warden in your room
--   DevRestart           client -> server  ()   Studio-only: preview the restart countdown
--   InviteSent           client -> server  (count: number)   analytics only

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"StartDive",
	"SetSprint",
	"SetLamp",
	"DiveState",
	"Notify",
	"BuyUpgrade",
	"SquadInvite",
	"SquadRespond",
	"SquadLeave",
	"SquadState",
	"SquadInviteReceived",
	"Ping",
	"PingShown",
	"DropRelic",
	"RequestCollection",
	"CollectionState",
	"OpenDisplayPicker",
	"ChooseDisplay",
	"TutorialState",
	"TutorialSkip",
	"SonarPing",
	"ShopRequest",
	"ShopState",
	"ShopBuyCosmetic",
	"ShopEquip",
	"ShopUnequip",
	"CosmeticEquipped",
	"OpenSell",
	"SellRelics",
	"SellResult",
	"RequestInventory",
	"InventoryState",
	"OpenShop",
	"ArsenalState",
	"RequestArsenal",
	"BuyWeapon",
	"EquipWeapon",
	"BuyPowerUp",
	"BuyBackpack",
	"BuyWithRobux",
	"Attack",
	"FireStun",
	"StunCooldown",
	"CombatEvent",
	"RareFind",
	"DevGrant",
	"DevWarden",
	"DevRestart",
	"InviteSent",
}
local FOLDER_NAME = "Remotes"

local folder: Instance
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		for _, name in NAMES do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

local Remotes = {}

function Remotes.get(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
