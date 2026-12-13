# 07: Style Guide and Builder Spec

For builders, artists and UI work in Phase 3. The grey-box game already runs. Art replaces grey boxes without changing the measurements below, because the code depends on them.

## 1. Mood

A drowned harbor city, eerie rather than gory (13+, doc/01 §6). Fear comes from **darkness, sound and chase**, not violence. The surface should feel safe and warm; the depths cold and quiet.

| Place | Feel | Current settings (`GreyboxService.init`) |
|---|---|---|
| Surface / hub | Bright afternoon, wooden docks, warm | `Lighting.ClockTime = 14`, `Brightness = 2`, `OutdoorAmbient = (120,130,140)` |
| Rooms underwater | Dim enough that the lamp matters, bright enough to navigate | `Lighting.Ambient = (70,80,90)` |
| Water | Murky teal | `Terrain.WaterColor = (30,95,105)`, `WaterTransparency = 0.5` |

Playtest rule: a player with the lamp **off** can find doorways but can't read relic colours from across a room. If rooms get darker, raise lamp range rather than ambient.

## 2. Colour

Rarity colours live in `src/shared/Config/Palette.luau`. Change them there only, and relics, pedestals, sonar dots and the collection book all follow.

| Rarity | RGB | Use |
|---|---|---|
| Common | 170, 170, 170 | |
| Uncommon | 85, 200, 110 | |
| Rare | 70, 140, 255 | |
| Epic | 170, 90, 255 | |
| Legendary | 255, 190, 40 | Reserve this gold for Legendary only; don't use it on scenery |

Signal colours players learn: **teal** = creature calm, **amber** = creature alerted, **red** = creature attacking / danger. Don't use red or amber lights as decoration underwater; they would read as threats.

Mutations must be recognisable at a glance: Glowing (emissive), Barnacled (encrusted texture), Gilded (gold metal), Cursed (dark, purple-black). They are currently rendered as Neon material on the rarity colour.

## 3. Room modules (builder spec)

The zone generator (`Logic/ZoneLayout.luau`) places rooms on a 50-stud grid and connects them with doors. A Studio-built room model must match these numbers, or creatures will swim through walls and players will get stuck.

| Rule | Value |
|---|---|
| Interior size | 48 × 24 × 48 studs (X × Y × Z); room center at Y = −30 |
| Walls, floor, ceiling | Walls 1 stud thick, floor and ceiling 2; outer footprint exactly 50 × 50, so neighbouring rooms meet without overlapping (overlapping faces flicker) |
| Doorways | 12 × 12, **centered** on each wall, vertically centered in the room. Build all four; the generator seals unused ones. |
| Keep clear | A straight line from the room center to each doorway center. Creatures travel along these lines; no props there. |
| Relic spawns | Near the floor at offsets (−14,−10,−14), (14,−10,10), (−16,−10,14), (16,−10,−16), (4,−10,18) from center. Keep these spots open. |
| Hiding props | Pillars and crates on the diagonals, about 8 studs from center (see `decorate` in `GreyboxService`) |
| Vents (Lurker) | On a doorless wall, 3 studs in from the wall, 6 studs below the room's center height |
| Start room | Has a 22 × 22 hole in the ceiling for the shaft |
| Performance | Mobile first: MeshParts, a small part count per room, only a few soft lights per room. Target 60 FPS on a mid phone, < 700 MB client memory (doc/02 §4.7). |

Room kinds today are `plain`, `pillars` and `crates` (`Config/Zone.luau` weights). New kinds are added the same way. Each room also gets a look from `Config/Zone.luau` Themes (reef, crystal, temple, kelp, biolume, wreck, treasury), drawn by `Util/RoomDressing.luau`. Anything loose or growing on the floor is a takeable item: draw it inside `item(ctx, key, ...)` with a `source = "floor"` relic, and `FloorItemService` adds the prompt and regrowth. After changing geometry, run `lune run tests/sim/passes`: it reports faces that would flicker.

## 4. Creatures, relics and assets needed

| Asset | Now | Needed |
|---|---|---|
| Stinger | Code-drawn 3-stud violet jellyfish with sparks | Small and quick to read as the weak one |
| Drifter | Code-drawn 6-stud jellyfish, glowing in its state colour | Slow, eerie floater; the silhouette readable in lamp light |
| Lurker | Code-drawn eel, hidden in its vent | Vent-dweller; the amber windup must be obvious (dodge cue) |
| Warden | Code-drawn 10-stud anglerfish with a glowing lure | Big, slow, relentless boss |
| Relics (61) | Code-built models (`Art/RelicArt.luau`); Rare and up sparkle, spin and bob, Epic and up stand in a column of light | Mesh versions |
| Room modules (20+) | Grey boxes | Ruins, kelp, harbor architecture per §3 |
| Surface hub | Code-built quay (`SurfaceDressing`): paved central plaza around the shaft with the spawn platform, sell stall, the teal SHOP building and three boards (How to Play, global leaderboard, today's current) on its north edge; 5 base plots on a circle of radius 92 around the shaft, 60° apart, with the boards holding the sixth place (north), signs facing the shaft (`Config/Hub.luau`, `Config/Base.luau`) | Modelled dock, market and base props |
| Audio | None | Ambience layers, breathing below 25% air, creature cues, stingers |
| Icon + 3–5 thumbnails | Roblox defaults | Doc/05 §3: one creature or diver face, high contrast |

## 5. UI rules

- **Mobile first.** Layouts are authored at 720 px tall and scaled by `UIScaleController` (0.7×–1.15×, down to 0.55× on an upright phone, where width is the limit). Check every screen at 360 px tall (landscape phone).
- Touch targets at least 40 px at 1× (28 px after the minimum scale).
- Panels no larger than about 620 × 470 at 1×, so they fit a phone after scaling.
- Roblox chat owns the top left. The SQUAD / BOOK / SHOP buttons stack at the left middle, with ITEMS beside SQUAD, then the coin counter, then the squad list; the weapon and stun boxes sit at the bottom center during a dive; the top center holds oxygen, bag and the tutorial banner; the bottom right is Roblox's touch controls and our action buttons (Attack, Stun, Up, Down, Sprint, Lamp, Ping, Drop). Keep new UI out of those zones.
- Fonts: Gotham Black for buttons and headings, Gotham Bold for labels, Gotham for secondary text.
- Money is always the drawn gold coin followed by a number (`Ui.amount`, `Ui.priceButton`), never an emoji or the word alone on a price. A Robux price has its own teal "Buy with Robux" button, to the right of the Coin one.
- Lettering on parts goes through `server/Util/Sign.luau`, which sizes the text per stud so it never stretches.
- Build windows with `client/Util/Ui.luau`: opening one closes the others, and item icons come from the real models.
- New screens must be added to `OUR_GUIS` in `UIScaleController`, or they won't scale, and to `HIDDEN_GUIS` in `ClipModeController`.
