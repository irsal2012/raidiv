# 04 — Monetization & Live Operations

## 1. Principles

- **Never sell exclusive power.** Anything that affects play (weapons, backpacks) costs Coins first; Robux is a way to skip the wait, and unlocks exactly the same thing. No Robux-only weapon, no guaranteed survival, no better loot.
- **One exception:** the two mermaid tails swim 10% faster. It's small on purpose: any diver can buy a 15% boost (Swim Faster) with Coins.
- **Sell identity and convenience.** Looks, space, speed of non-competitive tasks.
- **Earnable path to most things.** Paying accelerates; it doesn't gatekeep.
- **No paid random items** at launch. If added later, follow Roblox's current policy (odds disclosure and any age restrictions).

## 2. Revenue streams

### 2.1 Game passes (one-time)
Icons are in `assets/marketing/`, named `pass_*.png`. Fast Boat, the VIP lounge and the aquarium wall are ideas, not built: create only the passes in `Config/Monetization.luau`, with its descriptions.

| Pass | Suggested price | What it does |
|---|---|---|
| Deluxe Base | 199 R$ | +10 display slots, aquarium wall |
| Fast Boat | 99 R$ | Faster surface travel / quicker queue |
| VIP Diver | 299 R$ | VIP hub lounge, name tag color, 250 bonus Coins a day |
| Swimming trails | 49 / 75 / 99 / 149 / 199 R$ | Bubble Stream, Coral Sunset, Aurora, Golden Wake, Rainbow Tide; shown only while swimming |
| Mermaid Tail | 150 R$ | Tail while swimming, 10% faster |
| Royal Leviathan Tail | 450 R$ | Violet and gold tail while swimming, 10% faster |
| Coral Crown / Manta Wings / Abyssal Seraph Wings | 250 / 600 / 1200 R$ | Worn accessories |

### 2.2 Developer products
Create each one in Creator Hub (Monetization → Developer Products) and paste its ID beside the same `key` in `src/shared/Config/Monetization.luau`. Icons are in `assets/marketing/products/`, named by `key`.

| `key` | Suggested price | What it does | Coin price |
|---|---|---|---|
| Weapon_DiversKnife | 49 R$ | Diver's Knife | 300 |
| Weapon_Cutlass | 99 R$ | Salvager's Cutlass | 900 |
| Weapon_CoralBlade | 249 R$ | Coral Blade | 3,500 |
| Weapon_HarpoonGun | 399 R$ | Harpoon Gun | 7,500 |
| Weapon_TideTrident | 599 R$ | Tide Trident | 14,000 |
| Weapon_AbyssalGreatsword | 999 R$ | Abyssal Greatsword | 35,000 |
| Backpack_15 | 49 R$ | Carry 15 items | 400 |
| Backpack_25 | 199 R$ | Carry 25 items | 2,500 |
| Backpack_30 | 249 R$ | Carry 30 items | 3,500 |
| Backpack_100 | 1,499 R$ | Carry 100 items | 60,000 |
| Coins1000 / Coins5500 / Coins15000 / Coins35000 | 80 / 400 / 1,000 / 2,200 R$ | Coin packs | |

Weapons and backpacks are permanent: one purchase, saved in the player's profile. Roblox lets a product be bought twice, so the server won't open the prompt for something already owned, and if a second payment slips through anyway the player gets the item's Coin price instead.

- **Restore relic** (repair a damaged relic's value) — also purchasable with Coins. Not built.

### 2.3 Cosmetics
- Lamp colours cost Coins; trails, tails, wings and crowns are game passes.
- Ideas: diving suits, helmets, sub skins, base decorations, emotes.
- Rotating shop (daily/weekly) creates urgency without randomness.

### 2.4 Expedition Pass (seasonal)
- ~8–10 week seasons, free and premium tracks (~399 R$ premium).
- Rewards: cosmetics, titles, base items, Coins.
- Progress through dives and weekly challenges, which also drives retention.

### 2.5 Other Roblox revenue
- **Engagement-based payouts** from Premium subscribers' playtime (automatic).
- **Rewarded video ads** (if eligible in your region/age settings) for optional bonuses. Check current Roblox ad policies.
- **Private servers** (small monthly price) for squads that want to play alone.

## 3. Pricing tips

- Launch with prices moderate; raise premium items once you see conversion data. Lowering prices later feels bad to earlier buyers.
- Show the shop after the player's first successful extraction, not before; players buy when they're emotionally invested.
- Offer a **starter pack** (one-time, great value) shown once at the end of the first session.

## 4. Economy health

- Track coins **sourced** vs **sunk** daily. If sources outrun sinks for long, prices inflate and progression breaks.
- Sinks: upgrades, repairs, base items, relic restoration, cosmetic dyes.
- Review upgrade costs so a free player reaches Zone 2 in about 3–5 hours of play.

## 5. KPIs for monetization

| Metric | Healthy early target |
|---|---|
| Payer conversion (% of DAU who purchase) | 1–3% |
| ARPDAU | Track trend; improve through content, not pressure |
| Shop view → purchase | Watch per item; remove items nobody buys |

## 6. Live-ops calendar template

| Week | Event | New content | Monetized drop |
|---|---|---|---|
| 1 | Launch: "The First Tide" | Zone 1 | Founder's Suit |
| 2 | Double Mutation Weekend | 5 relics | Lamp colors |
| 3 | Warden Hunt | Warden bounty | Emote pack |
| 4 | Lore Night: radio log #1 | Hidden room | Base decor set |
| 5–6 | Zone 2 opens | Old Market | Expedition Pass S1 |
| 7 | Halloween: Ghost Tide | Spooky relics, event creature | Ghost suit |
| 8+ | Repeat with seasonal themes | | |

Seasonal hooks: Halloween (perfect for horror), winter holidays, summer. Plan big updates for school breaks, when player counts peak.
