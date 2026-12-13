--!strict
-- Shared types. Mirrors the profile template in doc/02-tech-stack.md §4.4.

export type RelicInstance = {
	id: string, -- HttpService:GenerateGUID(), for trade auditing
	relicKey: string,
	mutation: string?,
	obtainedAt: number,
}

export type Profile = {
	version: number,
	coins: number,
	level: number,
	xp: number,
	gear: { tank: number, fins: number, lamp: number, sonar: number, suit: number },
	inventory: { RelicInstance },
	base: { displays: { [string]: RelicInstance } }, -- slot ("1"..) -> displayed relic; not in inventory
	collection: { [string]: boolean }, -- discovered relicKeys
	cosmetics: { owned: { [string]: boolean }, equipped: { [string]: string } },
	purchases: { [string]: boolean }, -- processed receipt IDs
	stats: { dives: number, extractions: number, deaths: number, earned: number, kills: number }, -- earned: lifetime Coins from selling (leaderboard)
	onboarding: { [string]: boolean }, -- onboarding funnel steps already logged
	titles: { [string]: boolean }, -- earned titles (display comes with cosmetics)
	collectionRewards: { [string]: boolean }, -- collection milestones already paid
	tutorial: { step: string }, -- "" until first join; see Config/Tutorial
	vipLastClaimDay: number, -- UTC day number of the last VIP Coin bonus
	weapons: { owned: { [string]: boolean }, equipped: string }, -- Config/Arsenal weapon ids
	powerUps: { [string]: number }, -- Config/Arsenal power-up id -> level owned
	backpack: number, -- capacity owned (Config/Backpack); permanent, only goes up
}

-- Server -> client every dive tick.
export type DiveState = {
	diving: boolean,
	oxygen: number,
	maxOxygen: number,
	items: number, -- in the backpack
	capacity: number,
	lampOn: boolean,
	downed: boolean,
	downedSecondsLeft: number,
}

-- Server -> client whenever squad membership changes. Leader first.
export type SquadState = {
	members: { { userId: number, name: string } },
}

-- Server -> client when the collection book opens or changes.
export type CollectionState = {
	collection: { [string]: boolean },
	claimed: { [string]: boolean },
}

-- One unsold relic offered in the base display picker.
export type DisplayItem = { id: string, name: string, rarity: string }

export type SonarHit = { position: Vector3, rarity: string }

-- Server -> client for the shop panel.
export type ShopState = {
	unlocked: boolean, -- the shop appears after the first extraction (doc/04 §3)
	passes: { [string]: boolean },
	ownedCosmetics: { [string]: boolean },
	equipped: { [string]: string },
}

-- One relic as the client sees it: in the selling window and the inventory.
export type RelicItem = { id: string, relicKey: string, mutation: string?, value: number }

-- Server -> client for the inventory window. `carried` is the bag on the current dive.
export type InventoryState = {
	stored: { RelicItem },
	carried: { RelicItem },
	capacity: number, -- backpack slots owned
}

-- Server -> client for the shop, the Gear tab and the combat bar.
export type ArsenalState = {
	coins: number,
	ownedWeapons: { [string]: boolean },
	equippedWeapon: string, -- "" = unarmed
	powerUps: { [string]: number },
	gear: { [string]: number }, -- Config/Gear track -> level
	backpack: number,
}

-- Server -> client: something happened in a fight. Drawn on the client, decided on the server.
export type CombatEvent = {
	kind: "hit" | "kill" | "stun" | "miss" | "hurt",
	position: Vector3,
	amount: number?,
	from: Vector3?, -- where a shot came from, for a tracer
}

export type PingKind = "relic" | "danger" | "look"

return nil
