# DontLetTheDinos â€” Game Context

The design source of truth, imported into every chat by `CLAUDE.md`. Full draft GDD (long form, review notes):
`C:\Users\Marko\Desktop\RobloxVault\Roblox\Game Design\Chicken Sell Game\Chicken Sell Game - GDD.md`.

**Update rule:** when a `[DECIDE]` is settled, a `[TUNE]` number is set, a feature ships or a system changes status,
update this file in the same task: the section, the System Status table and the changelog.

`[TUNE]` = guess until a playtest confirms it. `[DECIDE]` = open, current default in **bold**.

## Pitch

Grab chickens from the coop, cook them, and carry the food to a crowd of hungry dinosaurs before they smash through
your fence. Stack your cash sky-high, hire helpers, build conveyors and unlock a new camp with a new chicken machine
every level.

**Goal (user's call, 2026-12-02):** steady ~400 average CCU for side income, not a mega-hit. Retention (D1/D7, play
time) over virality. **Target â‰¤ 3 weeks to MVP.** MVP = levels 1â€“3 + rebirth.

## Reference CCU log (*Sell Fish to Survive Winter*)

Go/no-go check was due 2026-12-08 to 12-10. Log at the same time of day so readings compare.

| Date | Time | CCU | Note |
| --- | --- | --- | --- |
| ~2026-12-02 | ? | ~8K | a few days after launch, likely ad-boosted |
| 2026-12-13 (Sun) | 17:01 PHT (09:01 UTC, ~4 AM US Eastern) | 4.4K | US off-peak, so the daily peak is likely well above this |

## Pillars

Every feature must serve at least one.

1. **Readable in 10 seconds.** Arrows and pads, no text walls. Mobile-first, walk-only.
2. **Always under siege.** Something is always getting hungry. Feeding it feels like saving the day.
3. **Your camp runs itself.** Every level ends with you watching workers and conveyors do your old job.
4. **Bigger is visible.** Cash towers, giant dinos, rare chicks: progress others can see from spawn.
5. **You never lose your empire.** Levels are one-way, but finished camps leave trophies and account upgrades carry over.

## Core loop

```
coop pad â†’ chickens on back â†’ chopping stump (chicken â†’ raw meat) â†’ machine (grill/pot/fryer)
   â†’ feeding table â†’ dinos eat & pay
   â†’ cash pile â†’ walk over it â†’ wallet (cash tower on back) â†’ upgrade pads
   â†’ all pads bought â†’ NEXT pad â†’ new camp (level + 1, Cash resets to 0)
```

Taught as **get the chicken â†’ cook â†’ feed â†’ get cash â†’ upgrade**.
Session shape `[TUNE]`: first cash â‰¤ 45 s, first pad â‰¤ 90 s, first worker ~5 min, level 1 done in ~15â€“20 min.

Key mechanics (details in the GDD Â§5):
- **Carry stack:** one item type at a time, capacity 8 `[TUNE]`, 1 item per 0.12 s on a pad `[TUNE]`. **The client
  runs the stack** (count, type, visual) so pickup feels instant on mobile (user's call, 2026-12-13). The server owns
  everything the stack turns into: machine buffers/outputs, table stock, the cash pile and the wallet. It checks each
  deposit (player on that pad, amount â‰¤ capacity, amount â‰¤ what the elapsed time allows) and each pickup from a
  machine output (takes from the server's output count). Raw chicken is free, and cash is capped by server-side cook
  and eat rates, so a cheating client can only save walking time. Built (M2): deposits drop the whole stack at once
  (the items fly to the pad); the server allows 6 studs of slack and re-checks a deposit once after 0.5 s, because
  it sees the character ~7 studs late (Studio test). The stack is carried **in front, arms out** (user's call); the
  cash tower stays on the back. Items fly one by one from the pad onto the stack, and from the stack into the
  table's display slots on delivery (each landing pops the table with Spr). The hold pose is the
  `ServerStorage.Animations.CarryHold` KeyframeSequence; it plays only once published and its id is in
  `CarryConfig.HoldAnimationId` (avatars use AnimationConstraint joints, so posing Motor6Ds in code doesn't work).
  **Switching items** (stepping on a coop/output pad that gives another item) drops the stack (user's call): up to 5
  items start in front of you at HRP height and fall with physics at 0.15Ã— gravity, tossed and spinning, and shrink away after 4 s; the rest vanish. Dropped
  items are client-only, in collision group `DroppedItems`, which doesn't collide with `Characters` (the local
  character's parts are put in it on the client). Bridge `CarryDrop` empties the server budget.
  **Wrong item** on a machine input or table: the pad (and its table) flashes red for 0.4 s, nothing moves.
  **Full stack:** "MAX" above the stack at `CarryConfig.Capacity`.
  **Juice hooks (sounds hooked 2026-12-07, VFX M9):** `CarryController.ItemPickedUp`, `.ItemDeposited`, `.WrongItem`,
  `MachineController.CookFinished`, `CashTowerController.CashCollected`.
- **Items:** `Chicken` (coop, `Assets.BaseColored`), `RawMeat` (butchered, `Assets.Models.RawChicken`), `Cooked`
  (`Assets.Models.CookedSkewer`: one grill skewer, stick + 3 meat cubes unioned into one part, so raw and cooked
  differ at a glance). Since M4 the flow is coop `Chicken` â†’ stump `RawMeat` â†’ grill `Cooked`.
- **Stump (built, M4):** a machine like the grill (`MachineConfig.Machines.Stump`, 0.25 s/chicken, `Manual`): drop
  chickens on `StumpInput`, and it chops only while you stand at its input or beside it (`Stump.Top` is the output,
  `PadMargin` 2.5), so you collect the raw meat as it's chopped. The `Butcher` upgrade makes it run without you and
  fetches a free chicken every 0.3 s while fewer than 8 wait at the stump.
- **Cash pile:** on leave, whatever is on the pile is added to the saved wallet automatically (user's call, 2026-12-13).
- **Unlock pads:** partial payments persist per pad in `LevelState.PadProgress` (user's call, 2026-12-13).
- **Hunger/fence (built, M3):** per-camp hunger 0â€“100 rises at `LevelConfig.HungerPerSecond` (1.2/s on level 1,
  `[TUNE]`) and drops 8 per serving. Calm < 40 â‰¤ Restless < 75 â‰¤ Breaking; at 100 the fence breaks. **Soft fail**
  (user's call, 2026-12-07): for 10 s the dinos are in, every table's stock is eaten and 30% of the cash pile is lost,
  never the wallet; then hunger restarts at 30. Level 1 grace: no break until the first worker or 3 min into the
  session, whichever comes first (the meter holds at 100 meanwhile; "first session" isn't saved yet, so every
  session gets it). One stocked table out-feeds level 1's hunger, so breaks come from neglect.
  **The fence is the only hunger indicator** (no HUD bar, user's call 2026-12-07): Restless = it's being pushed
  (tilts 15Â° into the camp, runs bulge in ~0.8 studs), Breaking = it's about to give (30Â°, ~1.6 studs, sideways
  jitter, faster blink); jolts run along it and the dinos behind lunge with them. Fed back to Calm it springs past
  upright and settles, with a green flash.
- **Unlock pads:** revealed 1â€“2 at a time in a fixed order, geometric prices Ã—2.2â€“Ã—2.8 per pad `[TUNE]`.
- **Workers** on pre-baked waypoint paths (no PathfindingService), max 3 per level `[TUNE]`. **Conveyor** pad.
- **Levels** are separate camp layouts cloned from `ServerStorage.CampLevels.<n>` onto the plot; one-way.
- **Rebirth** after `LevelConfig.LastLevel` (MVP: 3).
- **Companions (chicks):** gauge-timed egg hatch, Base â†’ Gold â†’ Diamond â†’ Rainbow â†’ Void. First hatch guaranteed Gold.
  Eggs are never sold for Robux.
- **Multipliers:** one capped `GetCashMultiplier(player)`, worst case documented next to the config.

## Camera and plot layout (GDD Â§7.1, decided 2026-12-06, user's call)

Multiplayer servers, one private camp per player; the map, chat, events and leaderboards are shared.
- **Camera (built, `CameraController` + `CameraConfig`):** fixed-angle follow camera, Scriptable, FOV 50, pitch 45Â°,
  turned 30Â° off-axis (`YawOffset` âˆ’30) for a diagonal view. It looks **from the camp's back toward the dino fence**
  (flipped 2026-12-13 after the playtest: from the front, stego-sized dinos covered the tables and the bottom third of
  the screen). It turns with the owner's plot. Zoom by wheel / pinch: `DefaultZoom` 35, `MinZoom` 15, `MaxZoom` 45
  `[TUNE]` (user's numbers). On 16:9, zoom 45 shows ~37 studs either side; the neighbour's edge is 63.6 studs from
  your plot centre, so max zoom doesn't reach it (needs MaxZoom ~80 or a smaller gap).
- **Back of the camp is low:** back wall logs are 2.6 studs tall and the back palms moved to the front corners, so
  nothing behind the player blocks the camera. Side walls are 4.2â€“4.8 and can still cover the player near the back
  corners until the occlusion fade (M9).
- **Cash tower height cap** so a neighbour's tower never enters your view at the buffer distance.
- **Occlusion fade:** anything between your camera and your character turns see-through on your screen only (M9).
- **Work-area barrier (#43):** half done. Each plot's `Barrier.FenceWall` is an invisible wall on the fence line
  (CollisionGroup `PlayerBarrier`, CanQuery/CanTouch off) so players can't walk into the dino queue. The
  `PlayerBarrier` group doesn't collide with the `NPC` group: put dinos/workers that use physics in `NPC`.
- Optional: join cutscene sweeps over neighbouring camps for 2â€“3 s.

## Map (Studio, place v48)

- **Layout:** 6 plots, 2 rows of 3, either side of an open hub (`Workspace.Plots/1..6`). Each camp is 79.2Ã—79.2 studs
  (scaled Ã—0.6 to fit the default character, then widened without resizing models). Plot centres at
  x = âˆ’103.2 / 0 / 103.2, z = âˆ’57.6 (plots 1â€“3, rotated 180Â°) and z = 57.6 (plots 4â€“6). Spacing `[TUNE]` is recorded
  as attributes on `Workspace.Plots`: `PlotSize` 79.2, `PlotGap` 24, `HubWidth` 36. Nothing reads them; moving plots
  means re-pivoting the Models (and retuning `CameraConfig`).
- **Plot 1 is the reference (user's call):** edit plot 1, then copy it to plots 2â€“6 (clone + pivot to each slot).
  Edit inside Model `1`; don't ungroup it (PlotManager only sees numbered Models).
- **Orientation:** plot-local âˆ’Z = front (hub side: dino queue + fence), +Z = back (processing row, next-section
  pad, low back wall). `PrimaryPart` = `Base` (pivot = plot centre, ground level).
- **Starting camp (what's in the plot):** chicken pen + `CoopPad` (back-left), `Grill` with `GrillInput` (12.2, 24)
  and `GrillOutput` table in front of the fire (19.7, 16.2), one table `FeedingTable2` (middle, in the fence line,
  scaled 0.8, top 9.6 Ã— 4.8 studs, user's call 2026-12-07), `CashPile` strip (53.9 wide, z âˆ’14) which is also where
  food is delivered (no separate drop-off spot, user's call 2026-12-07), `WorkerTent` (recruitment tent, always
  there, user's call) at (30.9, âˆ’12.3), fence, walls, decor. Everything SmoothPlastic, no textures; Neon only on pad
  rims and the fire. The static meat props on the output and feeding tables were removed: the tables now show
  their real stock.
- **Pads (M2):** gameplay spots are BaseParts tagged `Pad` with a `PadType` attribute (`Source`, `MachineInput`,
  `MachineOutput`, `Table`, `CashPile`); machine pads also carry `MachineId` (`Grill`), and `GrillOutput.Top` has
  `PadMargin` 2.5 (you stand beside the table). Tagged in every plot: `CoopPad.Base`, `GrillInput`,
  `GrillOutput.Top`, `FeedingTable2.Top` (`Table`: holds the stock, never stood on), `CashPile`, plus the `DropOff`s
  of the hidden table templates. **Delivering food:** walking onto the `CashPile` strip with the level's product
  deposits the stack into the camp's least-stocked table, and the same strip collects the pile. The server accepts a
  `Table` deposit only from a player on that plot's `CashPile` (`ZoneManager:IsOnPad`); budget and owner checks are
  unchanged. Item counts are the server-set `Count` attribute; the pile's cash is `Cash` on `CashPile`.
- **Unlockables start hidden (user's rule):** templates in `ServerStorage.PlotUnlocks`, stored **plot-local** (pivot
  = their offset from the plot pivot), each with `UpgradeId`. The unlock system clones one and does
  `clone:PivotTo(plot:GetPivot() * template:GetPivot())`. To edit one, drag a copy into plot 1, move it, and store it
  back plot-local.

  | Template | `UpgradeId` | Bought at | Plot-local position |
  | --- | --- | --- | --- |
  | `Conveyor` (3 Ã— `Assets.ConveyorBelt` Ã—1.6, stump â†’ grill input, towards the fire only, user's call) | `Conveyor` | `ConveyorPad` (âˆ’2, 32) | centre (0.1, 26.5), feeds the back of `GrillInput` |
  | `FeedingTable1` (left side table) | `FeedingTable1` | `UpgradePad1` (âˆ’33, âˆ’6), left wall | (âˆ’19, âˆ’22.2) |
  | `FeedingTable3` (right side table) | `FeedingTable3` | `UpgradePad2` (33, 14), right wall | (19, âˆ’22.2) |

  **Side tables are back as upgrades (user's call, 2026-12-07):** scale 0.8 like `FeedingTable2`, `Top` tagged as the
  `Table` pad, old `DropOff` deleted. The fence logs in each gap (2 posts + 3 rail pairs, |x âˆ“ 19| < 4.5) carry
  `OpenedBy = FeedingTable1/3`; `UnlockManager` takes them out of the plot once that table is bought (back on a wipe
  or when the plot is released). Food from the strip and the workers goes to the least-stocked table.

  **Unlock spots (M4):** `UpgradePad1` (âˆ’33, âˆ’6), `UpgradePad2` (33, 14), `UpgradePad3` (29.3, 6.4), `UpgradePad4`
  (29.3, âˆ’1), `HireButcherPad` (âˆ’12, 34; moved back from z 32 so it clears the stump's pickup zone), `ConveyorPad`
  (âˆ’2, 32), `NextSectionPad` (8, 32.6). Each `Base` is tagged `Pad`, `PadType = "Unlock"`; what a spot sells comes
  from `UnlockConfig` (the old placeholder `UpgradeId` attributes were removed). `UnlockManager` takes every spot out
  of the plot at boot and puts back the ones to show.
  **Stump (M4, in every plot):** `Greybox.Stump` (âˆ’12, 26.5) with an invisible `Top` (MachineOutput, `MachineId`
  Stump, `PadMargin` 2.5) and `StumpInput` (âˆ’12, 19), a copy of `GrillInput`. The `Stump` template left `PlotUnlocks`.
  **`WorkerPath` (M4, in every plot):** parts `1` (19.7, 12.6, beside the grill output) and `2` (19.7, âˆ’13, on the
  strip), invisible, CanCollide/CanQuery/CanTouch off, `ModelStreamingMode` Atomic (arrives whole).
- **Layout rules (user, 2026-12-13; checked by measurement 2026-12-13):**
  - Pads stay off the walking routes coop â†’ grill input â†’ grill output â†’ cash strip â†’ coop (partial payment
    drains cash on step). Every pad is â‰¥ 5.7 studs from every route.
  - The coop â†’ grill walk is clear of props: stump 5.5 studs off it; the conveyor only touches where it feeds the
    back of the grill input (1.9 studs from the line to the pad centre).
  - Everything you unlock starts hidden; the starting camp is the coop, the grill, one table and the recruitment tent.
  - Food is delivered on the cash strip, inside the fence (2026-12-07; was a drop-off spot per table).
  - Processing sits next to the pen (pen â†’ stump â†’ belt â†’ fire); the long carry is cooked food â†’ tables
    (grill output â†’ cash strip ~30 studs).
  - Automation/unlock pads sit next to what they unlock but off the routes (behind the processing row = the
    camera side now; table pads on the side walls by their tables).
- **Barrier (for now, user's call):** each plot's `Barrier` model has 4 invisible 40-stud walls on the base's outer
  edge plus `FenceWall`; players can't leave their plot. Open it when players should visit the hub or other camps.
- **Pen chickens (built):** 14 per pen, tagged `PenChicken`, each with its own `AnimationController` (Idle/Walk/Run).
  `CreatureController` makes them wander inside the fence posts on each client (idle 1.5â€“4.5 s, walk 3 or run 7
  studs/s); creatures farther than 90 studs from your character are frozen (no animation, no movement).
  `CreatureConfig` holds the numbers, including `FacingYawOffset` if they walk backwards.
- **Streaming:** `StreamingTargetRadius` 128 (was 1024), `StreamOutBehavior` Opportunistic, so far camps unload
  (4 of 6 pens load from plot 1). Each `ChickenPen` and each chicken is `ModelStreamingMode` Atomic, so a pen
  arrives whole. Future dinos should use the same radius gate.
- **Assets:** chickens are the user's `ReplicatedStorage.Assets.BaseColored` variants; fire VFX is a clone of `Workspace.FirePart`; logs are stretched clones of `Workspace.Log`;
  `RawChicken`, `Tent`, `Stump` and `ConveyorBelt` in `ReplicatedStorage.Assets.Models`; palms are a vetted toolbox model
  (`ServerStorage.MapAssets.Palm`).
- **Known gaps:** `Players.MaxPlayers` is 60 (should be 6, set it in Game Settings); the 6-player local test hasn't been run; no world ground
  past the plots (a ground part exists under the plots, check coverage behind the back wall); Studio API access is
  on (2026-12-07), so data saves in Studio; `rbxassetid://203785492` fails to load on every join (not from our code).

## Lighting (`default.project.json` â†’ `Lighting`)

Bright pastel high-exposure tycoon look (like *Sell Fish to Survive Winter*), warmed for a tropical jungle camp: soft
short shadows never black, low contrast, matte surfaces, bloom only on Neon (pads, fire), light distant haze. All
values `[TUNE]` (estimated by eye, 2026-12-06). Rojo syncs them, so tune in Studio and copy the numbers back here and
into the project file.

- **Lighting:** Technology ShadowMap, Brightness 2.5, ExposureCompensation 0.3, Ambient (140,135,150),
  OutdoorAmbient (180,170,165), ColorShift_Top (255,245,230), ColorShift_Bottom (0,0,0), EnvironmentDiffuseScale 1,
  EnvironmentSpecularScale 0.2, GlobalShadows true, ShadowSoftness 0.6, ClockTime 13.5, GeographicLatitude 30.
- **ColorCorrection** (ColorCorrectionEffect): Brightness 0.03, Contrast 0.05, Saturation 0.15, TintColor (255,240,225).
- **Bloom** (BloomEffect): Intensity 0.3, Size 24, Threshold 1.6.
- **Atmosphere:** Density 0.2, Offset 0, Haze 0, Glare 0, Color (215,225,210), Decay (150,170,190).

## Decisions

| Date | Decision | Who |
| --- | --- | --- |
| 2026-12-02 | Theme: dinosaurs (feed them before they break in). Human campers rejected (too close to the reference). | **user's call** |
| 2026-12-02 | Goal ~400 avg CCU, MVP = 3 levels + rebirth. | **user's call** |
| 2026-12-02 | Cash belongs to the current camp; every new camp starts at 0. | **user's call** |
| 2026-12-02 | Two currencies: Cash (camp) and an empire currency (Bones, Update 1). | **user's call** |
| 2026-12-02 | Finished camp stays visitable as the Previous Camp (Update 1); older ones become trophies. | **user's call** |
| 2026-12-03 | Update 1 = Bones, Previous Camp, Exchange pad (level 1: 10,000 Cash = 1 Bone, later camps scale), Empire Shop. Launch ships the trophy wall only. | **user's call** |
| 2026-12-03 | Offline earnings yes, capped ~8 h `[TUNE]`, collected by the player. | **user's call** |
| 2026-12-06 | Project name `DontLetTheDinos`, plots in `Workspace.Plots/1..6`, label "<DisplayName>'s Camp". | **user's call** (M1 setup plan) |
| 2026-12-06 | Foundation copied from Lugawan, minus BetterPath, NeoHotbar, Satchel, RaycastHitbox, windshake. | **user's call** (M1 setup plan) |
| 2026-12-13 | Go: keep building (reference at 4.4K CCU at a US off-peak hour). Launch target **~Dec 27** to catch the holiday break; scope cuts decided as we go. | **user's call** |
| 2026-12-13 | #6: cash pile converts to the wallet on leave (added to saved data automatically). #2: partial pad payments persist. Carry stack runs on the client; server validates deposits and owns everything downstream (see Core loop). | **user's call** |
| 2026-12-06 | Chopping stump between the coop and the grill: chickens are processed into raw meat there before cooking. How it works (pad, timing) is still open. | **user's call** |
| 2026-12-07 | The horde behaves like a queue: a fed dino eats, fades out and leaves; the ones behind walk up to take its spot; a new one arrives at the back. | **user's call** |
| 2026-12-07 | Tables eat fast: a delivered stack is gone in 3â€“4 s (`CustomerConfig.EatInterval` 0.45, was 2), so eating feels instant like pickup and delivery. The table is no longer the loop's bottleneck. | **user's call** |
| 2026-12-07 | Food is delivered on the `CashPile` strip, which also collects cash; the separate `FeedingTable2.DropOff` spot is gone. | **user's call** |
| 2026-12-07 | Middle table (`FeedingTable2`) made larger; the fence gaps for the left/right tables filled with matching fence. | **user's call** |
| 2026-12-07 | HUD hunger bar removed: the fence's lean and glow are the only hunger indicator. Cash label moved to the bottom-left. | **user's call** |
| 2026-12-07 | Stump: in the starting camp, the player chops chicken into raw meat by hand (not only via `HireButcher`). Not built yet (M4). | **user's call** |
| 2026-12-07 | The stump is present in every camp by default (not an unlock). Default flow: chicken â†’ process at the stump â†’ cook â†’ deliver. `HireButcher` only automates the stump. | **user's call** |
| 2026-12-07 | `UpgradePad3` hires a worker (max 3 per level); the first worker ends the level-1 grace. | **user's call** |
| 2026-12-07 | On leave, bought upgrades and unlocked machines are kept (saved); food left on tables is abandoned. | **user's call** |
| 2026-12-07 | BGM is instrumental only (no human voice); "Relaxed Scene" is in the playlist. Sounds live as Sound instances in `SoundService.Music` / `.SFX`. | **user's call** |
| 2026-12-07 | Fence break = soft fail: 10 s, tables eaten, 30% of the pile lost, never the wallet (open question #2 closed). Dino crowd uses the user's models in `Assets.Dinosaurs`. | **user's call** |
| 2026-12-06 | Recruitment tent (`WorkerTent`) is always in the camp, not an unlock. `Assets.Models.RawChicken` is the butchered chicken and, until a cooked model exists, the cooked one too. | **user's call** |
| 2026-12-06 | Carry stack in front of the player with arms raised (real animation, not on the back); stacking fly-in on pickup and delivery; tables pop with Spr and return to their size. | **user's call** |
| 2026-12-06 | UI main font: the default TextLabel font with weight Black (`Enum.FontWeight.Heavy`), starting with the HUD. | **user's call** |
| 2026-12-06 | Multiplayer servers, one private camp per player. Top-down follow camera with limited zoom, buffer strips between camps, low camp edges, occlusion fade, owner-only work area (see Camera and plot layout). | **user's call** |

## System Status (MVP)

| # | System | Server | Client | Config | Status |
| --- | --- | --- | --- | --- | --- |
| 1 | Bootstrap | `runtime.server` | `runtime.client` | â€” | built (2026-12-06), not playtested |
| 2 | Player data | `DataManager` | `DataController` | `DataConfig` | built (2026-12-06), not playtested |
| 3 | Plots | `PlotManager` | â€” | `PlotConfig` | built (2026-12-06); art-pass plots `Workspace.Plots/1..6` in Studio (place v23, 66Ã—66), solo-tested; 6-player test pending |
| 4 | Bridges | `shared/Bridges.luau` | | | built (empty) |
| 5 | Loading screen | â€” | `first/LoadingScreen` | | built (2026-12-06), not playtested |
| 6 | Debug commands | `CmdrManager` | `CmdrController` | `CmdrConfig` | built: `givecash`, `wipedata`, `unlock <player> <id|all>`, `givesessioncash <player> <amount>` (pile); all used in Studio tests 2026-12-07 |
| 7 | Zone/Pad framework | `ZoneManager` | (in `CarryController`) | `ZoneConfig` | done (M2): tagged pads indexed by plot and type, one 10 Hz server tick, owner check (verified: another plot's pads refuse pickup and deposit), `Count` attribute; shared rules in `shared/Pads.luau` |
| 8 | Carry stack | `CarryManager` | `CarryController` | `CarryConfig` | done (M2): client stack in front, fly-in/out, drop on switch, wrong-item flash, MAX label; server budget checks deposits/pickups (per-bridge rate limits). Hold pose waits for the published animation id |
| 9 | Source (coop) | `CarryManager` | `CarryController` | `LevelConfig` | done (M2): free chicken every 0.12 s; no coop VFX |
| 10 | Machines | `MachineManager` | `MachineController` | `MachineConfig` | grill done (M2): input â†’ 0.4 s/item â†’ output (was 1.5, "really slow", user), catches up after hitches; skewer visual; Spr table pop + sparkle burst on cook. Stump done (M4): chicken â†’ raw meat, 0.25 s, by hand (owner at it) until the Butcher; boot warns per plot missing a machine pad |
| 11 | Feeding tables + crowd | `CustomerManager` | `MachineController` (stock), `CrowdController` | `CustomerConfig` | done: tables eat 1 per 0.45 s (a stack of 8 in ~3.6 s, user's call 2026-12-07; was 1 per 2 s) and pay the pile (`Served` signal); food is delivered from the cash strip (2026-12-07). Horde (2026-12-07): `LevelConfig.CrowdSize` 56 dinos per nearby camp in 4 staggered rows, sizes Ã—0.8â€“1.2, pooled single parts moved with one `BulkMoveTo` per camp, client-only; front row presses up to the fence line (`Barrier.FenceWall`, static) or the table but never past it (measured â‰¥ 0.49 studs clear in every state, 2026-12-07), and lunges with the fence's jolt wave; queue behaviour (2026-12-07, user's call): each item a table eats feeds the nearest idle front-row dino (within `EaterReach` 12 studs of the table), which eats 0.5 s and fades out; the dinos behind step up one by one and a newcomer fades in at the back, so the horde stays at 56; camps beyond `CreatureConfig.AnimateRadius` frozen. No order bubbles yet. Stock cap (2026-12-07): a table holds at most `TableStockFactor` 2 Ã— the owner's stack capacity (16/24/32); past it a deposit flashes red and workers wait. Side tables (M4 fix): the horde and the fence rebuild when a table is bought or a gap opens |
| 12 | Hunger/fence | `ThreatManager` | `FenceController` | `ThreatConfig` | done (M3, solo-tested 2026-12-07): meter, states, soft break, grace; fence gives per state (`ThreatConfig.FenceLean` 0/15/30Â°, `FenceBulge` 0/0.8/1.6 studs mid-run, Spr-sprung), jolt pulses run along it (shared `FenceController.GetJolt`, the dinos lunge with them), sideways jitter and a faster blink while Breaking; post tops move 1.6â€“4.4 studs at Breaking (median 3.0). Hidden while Broken; fed back to Calm it overshoots ~5.5Â° past upright and settles, with a green flash. Camera stomps/break shake. HUD hunger bar removed (2026-12-07). No alarm sound (M9) |
| 13 | Cash pile + wallet | `CashManager` | `CashTowerController` | `EconomyConfig` | done (M2): walk the strip to collect (the same strip delivers food, 2026-12-07); pile â†’ wallet on leave and save/reload verified (2026-12-07); back tower log scale. Pile log scale too (2026-12-07): `PileBillsPerDecade` 10, cap 60, bills Ã—2 size (`PileBillScale`): $40 = 17 bills in 4 stacks, $400 = 27, $4K = 37 in 8 stacks; rebuilt only when the bill count changes |
| 14 | Unlock pads | `UnlockManager` | `UnlockController` | `UnlockConfig` | done (M4, solo bot-tested 2026-12-07): 12-pad level-1 list (side tables added), 2 visible, drain on the shared tick (full price in 1.5 s), partial payments + buys saved and kept on a rejoin to another plot; price/name/fill on the pad; effects ported from CatchAFarm (corners float green, rising tick, pop + wiggle + burst on buy, bought model scales in) and RunAPizzaShop (bills sucked from your HRP into the pad); sounds `SFX.PadTick` / `PadBought` (Roblox built-ins, placeholders). Cmdr `unlock <player> <id|all>` and `givesessioncash <player> <amount>` (pile) for testing |
| 15 | Multiplier calc | `CashManager:GetCashMultiplier` | â€” | `EconomyConfig` | built (M2): no terms yet, always 1, cap 10 |
| 16 | Levels/camps | `LevelManager` | `LevelController` | `LevelConfig` | not started |
| 17 | Workers | `WorkerManager` | `WorkerController` | `WorkerConfig` | server done (M4): up to 3, load 8 at the grill output, walk `WorkerPath` at 12 studs/s, feed the emptiest table, walk back; phase on plot attributes `Worker{i}Phase/Since/Carry`. First worker ends the level-1 grace. Loads only while a table has room, unloads what fits. Visuals (2026-12-07): `WorkerController` draws a pooled placeholder walker (body + head, no Humanoid) per hired worker along `WorkerPath`, carrying a visible skewer stack; frozen beyond `AnimateRadius`. Worker art later |
| 18 | Conveyor | `ConveyorManager` | `ConveyorController` | `ConveyorConfig` | done (M4): bought â†’ `PlotUnlocks.Conveyor` cloned in; moves raw meat stump â†’ grill input, 1 per 0.3 s, 2 s ride (client draws each item on the belt); holds back so at most 4 wait at the grill input (no pile, user: "should not STACK") |
| 19 | Player stat upgrades | `UnlockManager` + `shared/Upgrades` | `CarryController` | `UnlockConfig` | done (M4): stack capacity (+4 Ã—2), boots (walk 16 â†’ 22), fast grill (Ã—2); derived from `LevelState.Unlocks`, no new data keys |
| 20 | Rebirth | `RebirthManager` | UI | `RebirthConfig` | not started |
| 20b | Trophy wall | `EmpireManager` | `EmpireController` | `EmpireConfig` | not started |
| 20c | Camp map / level bar | `LevelManager` | `CampMapController` | `LevelConfig` | not started |
| 21 | Companions (basic) | `CompanionManager` | `CompanionController` | `CompanionConfig` | not started |
| 23 | Offline earnings | `OfflineManager` | join popup | `EmpireConfig` | not started |
| 24 | Goals / quest chain | `GoalManager` | `GoalController` | `GoalConfig` | not started |
| 27 | Tutorial + guide arrows | `TutorialManager` | `GuideController` | | not started |
| 28 | Intro + level cutscenes | `CutsceneManager` | `CutsceneController` | | not started |
| 31 | Leaderboards | `LeaderboardManager` | | | not started |
| 32 | World event (1) | `WorldEventManager` | `WorldEventController` | `WorldEvents` | not started |
| 34 | Feedback mailbox | `FeedbackManager` | UI | | not started |
| 35 | Purchases (PurchaseId cache) | | | `ProductConfig` | not started |
| 36 | Shop UI + pathways | | | | not started |
| 37 | Contextual offers | | | | not started |
| 38 | Analytics funnels | | | | not started |
| 39 | HUD | â€” | `HudController` | `HudConfig` | cash label bottom-left (2026-12-07), raised above the thumbstick on touch (checked iPhone 17 Pro, iPad Pro 13", PC); font = default TextLabel family, weight Black; no hunger bar (the fence shows it); rest of the HUD later |
| 40 | Audio and juice | `SoundManager` (bridge `PlaySound`) | `MusicController` | `SoundConfig` | sound pass (2026-12-07): the sounds are Sound instances in Studio, `SoundService.Music` and `SoundService.SFX` (SoundGroups; id and volume set on the instance, saved in the place, not Rojo). BGM playlist `RelaxedScene` (APM, user's pick) â†’ `HappyAndCarefree` (APM, no whistle) â†’ repeat, crossfaded; **instrumental only, no vocals (user's rule)**. SFX on the juice signals (pickup, deposit, cook, cash collect, wrong item, fence Breaking roar, back-to-Calm chime); `SoundConfig.Cooldowns` (pickup 0.3 s, cook 1.2 s, wrong item 0.5 s). Playtested: playlist advances, all 7 SFX found via the bridge. BGM volume 0.55 (user's call); SFX 0.35â€“0.6, not balanced by ear. M9: music per level, dino growls/footsteps, UI clicks, mix |
| 41 | Mobile pass | | | | not started |
| 42 | Camera (top-down follow, zoom limits, occlusion fade) | â€” | `CameraController` | `CameraConfig` | built: follow + zoom, looks from the back toward the fence (flipped 2026-12-13); occlusion fade waits for M9 |
| 43 | Camp work-area barrier (owner only) | `PlotManager` | | `PlotConfig` | half: Studio `FenceWall` blocks players at the fence line (`PlayerBarrier` group); owner-only entry not started |

Later (not MVP): Index (#22), daily gift (#25), trucks (#26), co-op helpers (#29), invite reward (#30), codes (#33),
Bones/Exchange/Empire Shop/Previous Camp (#20d, Update 1).

## Milestones

| # | Milestone | Done when |
| --- | --- | --- |
| M1 | Greybox + plots + camera | 6 players each spawn on their own greybox camp; buffer strips and zoom limits tuned so neighbours show only at max zoom |
| M2 | Core loop | Coop â†’ grill â†’ table â†’ cash pile â†’ wallet works for one player, data saves |
| M3 | Tension | Hunger meter, fence states, soft break |
| M4 | Unlocks + workers + conveyor | Level 1 can be fully bought out; workers and conveyor run it |
| M5 | Levels 2â€“3 + rebirth + trophies | NEXT pad works, cash resets to 0, trophy appears, rebirth resets correctly |
| M6 | Companions + goals + offline | First Gold hatch; goal chain guides levels 1â€“2 |
| M7 | Onboarding + cutscenes + 1 world event | Fresh alt finishes the tutorial without help |
| M8 | Monetization + analytics + feedback | Every product grants exactly once; funnels fire, split by device |
| M9 | Polish + launch | Models, VFX, audio, mobile pass, title, 10+ thumbnails, detail page; then ads |

First playable = M1â€“M5. **Next M1 tasks:** plots and camera are built. Left: commit the camera code, set Max Players
to 6 (Game Settings â†’ Places, read-only from scripts), then a 6-player local test (Test â†’ Clients and Servers): each player lands on a
different plot, sign and camera facing correct, wheel/pinch zoom stays within 15â€“45. Max zoom doesn't reach the
neighbours yet (see Camera); accepted for now, retune later.

### M3 (built 2026-12-07)

`ThreatManager` (server, on the 10 Hz `ZoneManager` tick) keeps each claimed camp's hunger and writes `Hunger`
(whole number, only when it changes) and `FenceState` (Calm/Restless/Breaking/Broken) as attributes on the plot
Model. `CustomerManager.Served` calms it; `CashManager:TakeFromPile` takes the break's share. Client:
`CrowdController` (dinos), `FenceController` (fence + camera). (The HUD hunger bar was removed 2026-12-07.) Signals for M9 juice:
`ThreatManager.StateChanged` / `.FenceBroken` (server), `FenceController.StateChanged` / `.FenceBroken` (client, own
camp). Dino templates: `ReplicatedStorage.Assets.Dinosaurs` (Raptor, Stego, Trice, TRex; one mesh each, no scripts,
anchored, non-colliding; LookVector = front). Each `DinoFence` is `ModelStreamingMode` Atomic.

**Tested (solo, 2026-12-07):** Restless at 40 and Breaking at 75 at 1.2/s; meter held at 100 during grace; feeding 6
items took 100 â†’ 65 and put $30 on the pile; at grace end the fence broke, the pile went $30 â†’ $21, the wallet stayed;
10 s later Calm at 30. Raptors rushed to within 4 studs of the table and returned; the fence hid during the break.

**Guide playtest (2026-12-07): the fence bend doesn't read.** At hunger 86 (Breaking) posts tilt only 3.8â€“6.5Â°
(the wave formula halves the 14Â° max on average), the fence is ~2.5 studs tall so the top moves ~0.2 studs, and it
leans toward the camp = toward the camera, which looks mostly along it, so the lean is foreshortened. On screen the
fence only changes colour. The horde reads well.
**Guide re-test after the fix (2026-12-07):** at Breaking, fence tops sit up to 4.0 studs into the camp (avg 2.2,
was ~0.2) and move ~1 stud while jolting; Restless already shows a visible bow in each run. Reads on screen now.
Economy note: with `EatInterval` 0.45 a table clears 8 items in 3.6 s, so the table is no longer the bottleneck;
carrying (capacity, walk speed) is. First purchases should target the carry loop, not table speed.
**Fixed 2026-12-07:** per-state lean (Restless 15Â°, Breaking 30Â°) instead of hunger Ã— 14Â° (no more halving), plus a
bulge of 0.8/1.6 studs into the camp in the middle of each fence run (0 at the corners and the table), jolt pulses
along the fence (+6/+12Â° and +0.3/+0.6 studs where one passes) that the dinos lunge with, and Â±0.2-stud sideways
jitter while Breaking. Measured at Breaking: post tops move 1.6 studs at the least-moved post, 3.0 median, 4.4 max
(target â‰¥ 1.5); Restless 1.0 / 1.8 / 2.6. Fed back to Calm, the posts swing ~5.5Â° past upright 0.3 s later and
settle. Dinos measured â‰¥ 0.49 studs outside the fence/table in every state. Also fixed: the horde is placed from
the static `Barrier.FenceWall`, not the moving fence, and pads its table check for the nose swinging sideways when
a dino turns (a corner had overlapped the table side by 0.68 studs).

**Open for later:** order bubbles over tables (GDD Â§5.4), more audio (M9; the Breaking roar is in), the "Feast Bomb" offer
(M8), bigger dinos per level (M5). **Break rampage (M9, user's call 2026-12-07):** during a break the dinos run
through the camp and visibly grab bills off the pile. The loss itself doesn't change: tables + 30% of the pile, never the
wallet. Optional: dinos that run through the player knock the carry stack off (session state only).

### M4 (built 2026-12-07; scope approved by the user)

**Done when (GDD):** level 1 can be fully bought out, and the butcher, conveyor and workers run the camp on their own
(pillar 3: "your camp runs itself").

| Piece | What it is |
| --- | --- |
| #14 Unlock pads (`UnlockManager`, `UnlockController`, `UnlockConfig`) | Fixed order per level, 1â€“2 pads visible at a time; stand on a pad to drain the wallet into it, partial payments persist in `LevelState.PadProgress`; bought = `LevelState.Unlocks[id]`; clone the template from `ServerStorage.PlotUnlocks` (plot-local). A pad spot can host several upgrades one after another. Refresh on PlotClaimed + PlayerLoaded + already-present players. Spend â†’ give â†’ refund |
| Stump, by hand | **Present in every starting camp by default** (user's call 2026-12-07): move it out of `ServerStorage.PlotUnlocks` into each plot. Chickens in, raw meat out (reuse `MachineManager` like the grill); `MachineConfig.Grill.Input` â†’ `RawMeat`. Default flow: chicken â†’ process at the stump â†’ cook â†’ deliver |
| #19 Stat upgrades | Stack capacity, boots (walk speed), grill speed: derived from `LevelState.Unlocks`, no new data keys |
| Butcher (`HireButcher`) | Adds the butcher to the existing stump so it works on its own (no player needed); doesn't add the stump |
| #18 Conveyor | Moves raw meat stump â†’ grill input; belt items are client visuals |
| #17 Workers (max 3) | Carry cooked food grill output â†’ cash strip on a waypoint loop; server simulates counts and timing; the first worker ends the level-1 grace. Walker visuals are a separate task (user's call) |
| NEXT pad | Appears last; what it does is M5 |

**Level-1 order (user's, side tables added after the conveyor):** capacity +4 â†’ boots â†’ worker 1 â†’ butcher â†’
conveyor â†’ **table** â†’ grill speed â†’ worker 2 â†’ **table** â†’ capacity +4 â†’ worker 3 â†’ NEXT. The second table comes after
worker 2, not straight after the first: back to back it adds nothing (the grill is the limit until Fast Grill).
**Rates retuned so automation never caps below the tables:** stump 0.25 â†’ 0.15 s, `ButcherInterval` 0.3 â†’ 0.15,
belt `Interval` 0.3 â†’ 0.15, Fast Grill Ã—3 (`Effect` 2, was Ã—2). Once the conveyor runs, income = the smallest of raw
meat supply (6.7/s), the grill (2.5/s, 7.5/s with Fast Grill), carrying (workers 1.5/s each + the player) and the
tables (2.2/s each), so each later pad lifts whichever binds.
**Prices `[TUNE]`:** geometric 100 Ã— 1.43: 100, 140, 200, 290, 420, 600, 860, 1200, 1700, 2500, 3600, 5100. Not
Ã—2.2â€“2.8 (GDD Â§5.5): 12 pads in 15â€“20 min only fit at ~Ã—1.4. First price = ~2.5 laps ($40 a lap). Sources:
`tools/income_sim.py` (every purchase raises income in the model) and a client bot that plays a fresh save in Studio
(real walking, hand-chopping, buying the cheapest shown pad; fence breaks after the grace included).
**Measured (bot, fresh save, 100 Ã— 1.43, 2026-12-07):**

| # | Pad | Price | Bought at | $/s before it (measured) |
| --- | --- | --- | --- | --- |
| 1 | +4 Stack | 100 | 1:28 | 1.6 |
| 2 | Boots | 140 | 2:40 | 2.2 |
| 3 | Worker 1 | 200 | 3:45 | 2.5 |
| 4 | Butcher | 290 | 6:03 | 2.2 |
| 5 | Conveyor | 420 | 7:56 | 3.9 |
| 6 | Table (left) | 600 | 9:01 | 9.5 |
| 7 | Fast Grill | 860 | 10:05 | 13.5 |
| 8 | Worker 2 | 1200 | 11:17 | 16.6 |
| 9 | Table (right) | 1700 | 12:35 | 21.0 |
| 10 | +4 Stack | 2500 | 14:16 | 26.3 |
| 11 | Worker 3 | 3600 | 16:29 | 26.1 |
| 12 | NEXT | 5100 | **19:37** | 27.0 |

First pad 88 s (target â‰¤ 90). Two dips in the measurement: after Worker 1 (2.5 â†’ 2.2; the bot keeps running the full
loop while the worker takes food it waited for, and the grace ends with the first worker) and after the second +4
(flat ~26: the grill output, not carrying, binds then). An earlier run at Ã—1.46 took 20:10.
**Hunger with automation [DECIDE]:** relief 8 per serving vs a rise of 1.2/s means any supply above 0.15 items/s
keeps the camp at 0; the bought-out camp serves ~5/s, so hunger stays at 0 while the camp runs. The stock cap fixes
the drain time: cut the supply in a bought-out camp and the tables were empty within 10 s, hunger 0 â†’ 42 (Restless)
in 40 s, back to Calm within 20 s of supply returning (verified). Before the cap, an 800-item stock kept it at 0 for
minutes. Keeping the siege after automation needs a tuning call (e.g. hunger rise per table/level, or lower relief).
**Backup stacks visibly (user's call):** the grill stops at `OutputCap` 16 cooked; while it's stopped the belt keeps
going until `BackedUpQueue` 12 raw meat wait at the grill input, then the stump fills to the butcher's 8. Verified
with all tables held full: grill output 16, grill input 14, stump 8, workers waiting with their stacks.
**Verified (solo, 2026-12-07):** fresh-save buy-out by the bot; leave mid-payment (Worker1 240/340) and rejoin on
plot 2 kept `PadProgress` and `Unlocks` (walk speed 22, next pads shown); with everything bought the camp earned
$11.2/s with the player standing still (before the side tables). Not verifiable solo: a second player paying into your pads (the drain only
reads pads in the payer's own plot, `ZoneManager:GetCurrentPad` + `PlotManager:IsOwner`; unowned plots show no pads).

**Out:** the guide arrow to the cheapest pad (M7, one guide system), the NEXT transition (M5: the NEXT pad takes
5100 and does nothing yet), worker art, pad icons (only a text label for now).

**Guide playtest (2026-12-07, bought-out save, checked against the vault Playbook + Game Balancing):** the camp earns
$11/s with nobody playing (confirmed cap). Table stock 398 â†’ 403 in 10 s: workers out-deliver the table, so the table
never empties, **hunger sits at 0 (Calm) for the rest of the level**: the siege (pillar 2) ends once workers are
bought. Workers are invisible, so "your camp runs itself" (pillar 3) has no on-screen payoff; only the belt moves.
The cash pile shows 8 bills at $3,965, so a big pile looks like a small one (pillar 4; M8's "Double this pile" needs a
visibly big pile). After the buy-out nothing is left to do (NEXT does nothing until M5). Recommendations in the guide
chat: raise the table cap with an upgrade (the side tables), cap table stock so workers wait, worker visuals before
M5, first pad â‰¤ 90 s, pile on a log scale.

**Guide re-test after the fixes (2026-12-07, Cmdr-driven):** bought-out camp with nobody playing earns $14.8/s
(workers only; the bot's ~27 includes the player carrying); worker walkers visible; hunger stays 0 (open [DECIDE]
above). Issues: (1) `FeedingTable3` (right) stayed at 0 stock for 20 s while tables 1 and 2 went 4 â†’ 7, with the
grill output full (16) and all workers mostly in `Back` with 0 carried: check that workers/strip deliveries reach
the right table. (2) `wipedata` leaves the session cash pile ($1000 here), so a "fresh" test starts with free cash.
(3) `CameraController` warns "Infinite yield possible on Workspace.Plots.1:WaitForChild("Base")" on join (streaming).
(4) From the camp centre at the default zoom, neither first pad (side walls, x Â±33) is on screen; the M7 arrow
should cover it.
**Fixed 2026-12-07:** (1) table choice was right (least-stocked, verified per unload); the three workers loaded in the
same tick, so the grill output split 8/8/1, all tables were empty at unload and ties went FT2 â†’ FT1 â†’ FT3, leaving
FT3 the 1-item scrap every cycle. Workers now wait up to `WorkerConfig.FullLoadWait` 3 s for a full load, which also
staggers them. Measured over 20 s, bought-out camp: every load 8, each table fed +24 and ate it (was FT3 +4 in 15 s).
(2) `wipedata` clears the cash pile, all pad counts and respawns the character (carry budget); verified pile $1760
and stocks â†’ empty. (3) `CameraController` reads the facing from the plot pivot (= `Base`, checked on all 6 plots),
no `WaitForChild`; no infinite-yield warning on join.

### M5 scope (confirmed by the user 2026-12-07)

**Done when (GDD):** NEXT works, Cash resets to 0, a trophy appears, rebirth resets correctly.

| Piece | Decision (**user's call**, 2026-12-07) |
| --- | --- |
| How a level changes the camp | **Same camp footprint for every level** (no new layouts for launch): a level swaps the machine model + product + dino species + ground/decor tint, and its prices, item value and hunger in config. GDD Â§5.8 wanted a cloned layout per level; for Dec 27 a re-dress is enough and every pad spot stays valid |
| Level 2 / 3 content | L2: soup pot, chicken soup, Stego. L3: fryer, fried chicken bucket, Trice. Placeholder models until the user's art (Stego/Trice already in `Assets.Dinosaurs`) |
| NEXT | Short fade, then: `Level` +1, `HighestLevelCleared`, `Trophies[level]`, Cash = 0, `LevelState` reset (unlocks, pad progress), pile/table/machine stock cleared, the camp re-dressed. **Leftover pile and wallet are lost at launch** (Update 1 converts them to Bones) |
| Hunger per level | Higher `HungerPerSecond` and/or lower relief on L2â€“L3 so the siege still matters once workers run (closes the M4 hunger [DECIDE] for later levels; L1 stays gentle) |
| Trophy wall | One trophy per cleared level (the level's machine in gold) on a fixed spot in the camp, visible to neighbours. **Kept on rebirth** (pillar 5) |
| Rebirth | After `LevelConfig.LastLevel` (3): a REBIRTH pad replaces NEXT. Resets Level â†’ 1, Cash, `LevelState`; keeps trophies; `Rebirths` +1; **+25% cash per rebirth `[TUNE]`** as a capped term in `GetCashMultiplier` (worst case written next to the cap) |
| HUD | "Level 2/3" and the rebirth count next to the cash |
| Cut for launch | Boss serving (L3), camp map (#20c), rebirth cosmetic, NEXT cutscene (fade only; the cutscene is M7) |

### M2 scope (lean, for the ~Dec 27 target)

**Done when:** one player runs coop â†’ grill â†’ table â†’ cash pile â†’ wallet on their own plot, Cash and
`TotalCashEarned` save, and a second player can't use the first player's pads.

| In | Notes |
| --- | --- |
| #7 Zone/Pad framework (minimal) | Tagged pad parts on the starting-camp spots (`CoopPad`, `GrillInput`, `GrillOutput`, `FeedingTable2.DropOff`, `CashPile`); enter/leave + one server tick loop; owner check. Must also work on pads cloned in later from `ServerStorage.PlotUnlocks` (M4) |
| #8 Carry stack (client) | `CarryController`: count/type/visual on the back. Server side = deposit/pickup validation only |
| #9 Coop source | Free raw chicken at the pickup rate |
| #10 Grill | Buffer â†’ cook time per item â†’ output count, all server-side. No upgrades, no chef animation |
| #11 Feeding tables (no crowd) | Table stock; server "eats" at a fixed rate and pays to the cash pile. Dino visuals wait for M3 |
| #13 Cash pile + wallet | Walk over to collect into `Cash` (+ `TotalCashEarned`); pile â†’ wallet on leave. Simple stacked-bills tower, no fly-in animation |
| #15 `GetCashMultiplier` | One function returning the capped product of terms; every term is 1 for now |
| HUD cash label | Just the number, so the wallet is visible. Font: the TextLabel default family at weight Black (`Enum.FontWeight.Heavy`, 900) |
| `givecash` already exists | Use it to test |

Configs: `ZoneConfig`, `CarryConfig`, `MachineConfig`, `CustomerConfig`, `EconomyConfig`, `LevelConfig` (level 1 only:
product, value, machine id). No new data keys (Cash and `TotalCashEarned` exist).

**Out (later milestones):** hunger/fence and dino crowd (M3), unlock pads + partial payment (M4), workers, conveyor,
machine upgrades, sounds/juice, wrong-item flash (do it if cheap).

**Guide playtest (2026-12-07, solo):** loop works. 8 chickens â†’ grill 3.2 s â†’ table eats 16 s â†’ $40, collected by
walking the strip. The table (1 per 2 s) is the bottleneck, which is what makes the 2nd table a good first pad.
(2026-12-07: no longer true, tables now eat a stack in ~3.6 s; the walk and the grill set the pace.)
Gaps: cooked food uses the raw-chicken model (raw and cooked look the same); wrong item on a pad does nothing, with no
feedback (GDD Â§5.1 wants a red flash + "nope"); no "full" indicator on the stack; $40 shows as a single bill on the back;
carry hold pose not published; save, rejoin, pile â†’ wallet on leave and the second-player pad check are untested.
**Fixed 2026-12-07:** skewer model for cooked food; red flash on a wrong item; "MAX" on a full stack; log-scale tower
($40 = 7 bills). Verified: solo lap ($75 â†’ $115), pile â†’ wallet on leave and save/reload (Cash 75 /
TotalCashEarned 75), another plot's pads refuse pickup and deposit (forced from the client in solo Play; a real
2-player Test â†’ Clients and Servers run is still worth doing). **Still open:** hold pose needs the published id;
food on tables/machines is lost when you leave (only the pile converts; decide whether tables pay out too).

## Open questions [DECIDE]

4. Title: *Feed the Dinos!*, *Feed the Hungry Dinos!*, *Don't Let the Dinos In!* â€” **open**, check Creator
   Exchange keywords first. (#7)
5. Net-sweep source (reuse *Catch Chicken!* net code): **later experiment, not MVP**. (#8)
6. *Catch Chicken!*: **shelve it and reuse its chicken models + mutation art here**. (#9)
7. Server size: **6 plots**. (#10)
8. Empire currency name: **Bones** vs Fossils vs Dino Coins. (#11)
9. Rebirthed players when a new level ships: **jump straight to the new level** vs replay from level 1. (#12)
10. Bones and Empire upgrades reset on rebirth: **yes** vs keep them. (#13)

## Dead ends

- Flat 10K Cash = 1 Bone in every camp (2026-12-03): late camps earn far more, Bones would be nearly free.
  Replaced by a per-camp rate starting at 10K in level 1.
- Old-camp Cash spendable in the new camp (2026-12-02): trivializes new-camp prices. Replaced by Bones.
- Human campers as customers (2026-12-02): too close to the reference's fantasy. Dinosaurs instead.

## Changelog

- 2026-12-07: M4 re-test fixes: workers wait up to 3 s for a full load (`WorkerConfig.FullLoadWait`), so they no
  longer move in lockstep and starve `FeedingTable3`; `wipedata` clears the camp's session state
  (`CashManager:ClearPile`, `ZoneManager:ClearCounts`, respawn); camera facing from the plot pivot (no
  `WaitForChild("Base")`).

- 2026-12-07: M4 playtest fixes. Side tables are upgrades again (user's call): `FeedingTable1/3` in the level-1 list,
  their fence gaps open on purchase (`OpenedBy` logs), horde and fence rebuild. Table stock cap (`TableStockFactor` 2),
  workers wait for room, red flash on a full table. Grill `OutputCap` 16 + belt `BackedUpQueue` 12 so a backup stacks
  raw meat at the grill (user's call). Faster butcher/stump/belt (0.15 s), Fast Grill Ã—3. Prices 100 Ã— 1.43, bot
  buy-out 19:37, first pad 88 s. Pile on a log scale with bigger bills. Worker visuals (`WorkerController`). Cmdr
  `unlock` and `givesessioncash` (user's request). Place v92.

- 2026-12-07: M4 built. Unlock pads (`UnlockManager`/`UnlockController`/`UnlockConfig`, bridge `UnlockBought`),
  stump in every plot (chopped by hand; `MachineConfig.Grill.Input` â†’ `RawMeat`), stat upgrades (`shared/Upgrades`),
  butcher, conveyor (`ConveyorManager`/`ConveyorController`/`ConveyorConfig`, no pile at the grill input), workers
  (server only, `WorkerManager`/`WorkerConfig`, `WorkerPath` in every plot). `ThreatManager` grace counts bought
  workers (`LevelState.Workers` unused). Pad effects ported from CatchAFarm + RunAPizzaShop (user's request).
  Prices 170 Ã— 1.3, see M4. `HireButcherPad` moved to z 34. `SFX.PadTick`/`PadBought` added. Place v87.

- 2026-12-07: M4 scope approved (user's call); starting with #14 unlock pads. Camera `DefaultZoom` 25 -> 35.
- 2026-12-07: Stump is in the starting camp by default; default flow chicken â†’ stump â†’ grill â†’ deliver (user's
  call). `HireButcher` only automates it.
- 2026-12-07: Break rampage + bill grab moved to M9 (wallet stays safe). M4 scope proposed (see Milestones).

- 2026-12-07: BGM volume 0.3 â†’ 0.55 on both tracks (user's call). Place v76.

- 2026-12-07: Sounds moved into Studio Sound instances (`SoundService.Music` / `.SFX`); `SoundConfig` keeps only
  the playlist, cooldowns and fade time. BGM: `RelaxedScene` (user's pick, 1848354536) and `HappyAndCarefree`
  (1838619773); instrumental only, no vocals (user's rule). The first BGM (`Camp`, ukulele) was rejected. Place v75.

- 2026-12-07: Dino queue (`CrowdController` rewritten around fixed slots; `CustomerConfig` queue values). Each table
  serving feeds a front-row dino, which eats and fades out; the column steps up and a newcomer walks in at the back.
  Solo test: 8 servings, horde back to 56 (55 at the lowest), up to 4 fading and 11 stepping up at once, no dino past
  the fence or table (closest 0.80 studs).

- 2026-12-07: Tables eat 1 item per 0.45 s (was 2 s, user's call): 8 skewers eaten in 3.59 s, $40 to the pile, in a
  solo Studio test. `ThreatConfig.ServingRelief` comment updated (one stack = 64 hunger).

- 2026-12-07: Fence bend made readable (guide playtest): per-state lean and bulge, jolt wave shared with the dino
  lunges, sideways jitter at Breaking, spring-back overshoot (`ThreatConfig` fence block replaced, `CustomerConfig`
  `Press` 2 + per-state `Lunge` + `BackRowLunge`). `CrowdController` places dinos from `Barrier.FenceWall` and pads
  for the turning nose. Verified solo with screenshots at Calm/Restless/Breaking and a freeze frame of the spring-back.
  Place v69.

- 2026-12-07: First sound pass: `SoundConfig` filled (1 BGM + 7 SFX, free Creator Store ids, all load in Studio),
  `MusicController` plays them on the juice signals, puts them in `SoundService.Music` / `.SFX` SoundGroups and
  throttles repeats with a per-sound `Cooldown` (8 fast pickups â†’ ~3 pops).

- 2026-12-07: M2/M3 polish. Food delivered on the cash strip (`FeedingTable2.Top` is now the `Table` pad, `DropOff`
  deleted; `Pads.IsStandable`, `ZoneManager:IsOnPad` checks the strip for tables). `FeedingTable2` scaled 0.6 â†’ 0.8
  and the left/right fence gaps filled; plots 2â€“6 recopied from plot 1. Horde: 56 raptors per camp, pooled,
  `BulkMoveTo`, never past the fence (`CrowdController` rewrite, `CustomerConfig` crowd values replaced). Fence lean,
  wave and blink (`FenceController`, `ThreatConfig`); old shake and scale pop removed. HUD hunger bar removed, cash
  label bottom-left (`HudConfig`). Verified solo: strip-only lap, full Calm â†’ Restless â†’ Breaking â†’ Broken â†’ Calm
  cycle with no dino past the fence or table, HUD on phone/tablet/PC. Crowd cost: 0.42 ms/frame for 2 animated camps
  (0.9 ms if all 6 animated); render CPU +~6 ms with all 336 dinos on screen from the hub (Studio, noisy). Decisions
  on the stump, `UpgradePad3` and data on leave recorded. Place v65.

- 2026-12-07: M3 built: hunger meter, fence states, soft break with level-1 grace (`ThreatManager`, `ThreatConfig`),
  raptor crowd (`CrowdController`), fence/camera effects (`FenceController`), HUD hunger bar. User's dinos moved to
  `ReplicatedStorage.Assets.Dinosaurs`; fences Atomic. Open question #2 closed (soft fail). Place v62.

- 2026-12-07: `MusicController` (BGM crossfade, one-shot SFX), `SoundManager` + bridge `PlaySound` for the server to
  trigger them, `SoundConfig` (empty until sound ids are picked).

- 2026-12-07: M2 finished. Cooked = grill skewer (`Assets.Models.CookedSkewer`), wrong-item flash, MAX label,
  log-scale cash tower, juice signals. Code review fixes: per-bridge rate limits, deposit budget always cleared,
  deposit recheck re-validates after its wait (and no longer grows the trove), cook/eat catch up after hitches,
  pads indexed by type. Verified save/leave/reload and the other-plot pad refusal. Place v59.

- 2026-12-06: Pen chickens animated and wandering (`CreatureController`, `CreatureConfig`, tag `PenChicken`);
  streaming tightened (target 128, opportunistic stream-out, pens/chickens Atomic). Carry stack's bottom at the
  HRP's height; drops start at HRP height with 0.15Ã— gravity. Place v55.

- 2026-12-06: Drop-on-switch added (max 5 physics items, 4 s, floaty fall, no player collision). Collision groups
  `Characters` and `DroppedItems` registered in the place. Place v53.

- 2026-12-06: Output-table pickup slowed (user: "too fast"): items leave 0.15 s apart (`CarryConfig.PickupStagger`)
  and stay hidden on the table until their turn; 8 items now land over ~1.5 s.

- 2026-12-06: Item flights slowed (0.45 s each, 0.08 s apart, user: "smoother"). Tables hold back their display
  until each delivered item lands (no doubles). Table pop no longer stutters: it springs up, holds while items land,
  then springs back once (was snapping to full size per item).

- 2026-12-06: Carry stack moved to the front; hold pose `ServerStorage.Animations.CarryHold` made (needs publishing).
  Items fly onto the stack and into table slots; deliveries pop the table per item. Fixed tables staying ~1.67Ã— big
  after a pop (their base scale is 0.6; the pop now springs relative to it). Grill `CookTime` 1.5 â†’ 0.4. Place v50.

- 2026-12-06: M2 core loop built and solo-tested in Studio (coop â†’ grill â†’ output â†’ table â†’ pile â†’ wallet, $20 in
  one run): `ZoneManager`, `CarryManager`, `MachineManager`, `CustomerManager`, `CashManager`; `CarryController`,
  `MachineController`, `CashTowerController`, `HudController`; `ZoneConfig`, `CarryConfig`, `MachineConfig`,
  `CustomerConfig`, `EconomyConfig`, `LevelConfig`; bridges `CarryDeposit`/`CarryPickup`. Studio: pads tagged,
  tent placed in every plot (removed from `PlotUnlocks`), table meat props removed. Place v48.

- 2026-12-06: UI font decided: the TextLabel default family, weight Black (Heavy). `Workspace.Log` anchored (place
  v44); Max Players has to be set in Game Settings (read-only from scripts).

- 2026-12-13: Playtest fixes. Camera flipped to look from the back toward the fence; back wall lowered to 2.6, back
  palms moved to the front corners. Player-only `FenceWall` on the fence line (`PlayerBarrier` collision group, half
  of #43). Processing row moved back (z 24/26.5) so the coop â†’ grill walk is clear; pads moved off all walking
  routes (table pads to the side walls). Drop-off spots inside the fence; cash strip pulled in to z âˆ’14.
  Unlockables (stump, conveyor, left/right tables, tent) moved to `ServerStorage.PlotUnlocks` (plot-local), so the
  starting camp is coop + grill + one table. Plots 2â€“6 recopied from plot 1. Place v43.
- 2026-12-06: Asset templates moved to `ReplicatedStorage.Assets` (`BaseColored`, `Pads`). Plot pads + their signs
  replaced by `Assets.Pads.Pad` clones (no art, text or price yet).
- 2026-12-06: Lighting setup (all `[TUNE]`) added to `default.project.json`, see Lighting.
- 2026-12-13: Decided #2 (partial payment) and #6 (pile â†’ wallet on leave); carry stack on the client with
  server-validated deposits. M2 scope written under Milestones.
- 2026-12-13: Go decision; launch target ~Dec 27.
- 2026-12-13: Added reference CCU log (4.4K at a US off-peak hour, two weeks after launch).
- 2026-12-06: User re-arranged plot 1 (tent front-right, output table in front of the fire, cash pile as a strip
  behind the tables). Pads re-laid around it, `NextSectionPad` added at the back centre; plots 2â€“6 are clones of
  plot 1, which is now the reference.
- 2026-12-06: Processing moved next to the pen in a back row (stump â†’ 3-segment belt â†’ fire â†’ output table);
  the long walk is now grill output â†’ serving tables (~43 studs). OwnerSpawn moved to open ground. Plot 1 was
  found ungrouped mid-edit and regrouped into Model `1`.
- 2026-12-06: Camps widened to 79.2Ã—79.2. Route spread out: stump front-left, grill + input + output moved to
  front-right of centre on the same row, belt now 4 segments Ã—1.6 scale (~30 studs stump â†’ fire). Barriers rebuilt.
- 2026-12-06: Conveyor upgrade now uses the user's `ConveyorBelt` model (2 segments, stump â†’ grill input, tagged
  `UpgradeId = Conveyor`); placeholder belt removed, template moved to `ReplicatedStorage.Assets.ConveyorBelt`.
- 2026-12-06: Invisible `Barrier` walls around every plot; players can't leave their plot for now.
- 2026-12-06: Worker shed replaced by the user's tent (`WorkerTent`, template in `ReplicatedStorage.Assets.Tent`);
  the crate beside the old shed removed (it overlapped the tent).
- 2026-12-06: Stump moved in front of the coop pad; `Conveyor` belt stump â†’ grill input; `HireButcherPad` and
  `ConveyorPad` added in front of them. Layout patterns written down under Map.
- 2026-12-06: Chopping `Stump` added to every plot between the coop and the grill (chicken â†’ raw meat). Template
  moved to `ReplicatedStorage.Assets.Stump`.
- 2026-12-06: Camera moved to the left side (`YawOffset` âˆ’30) and lowered to a 45Â° pitch.
- 2026-12-06: Camps widened 10% (66Ã—66, models unchanged, layout spread out); ferns removed; camera turned 30Â°
  to the side (`CameraConfig.YawOffset`). Place v23.
- 2026-12-06: Map shrunk Ã—0.6 to fit the player (plots 60Ã—60, gap 24, hub 36); camera zoom 15â€“45 (default 25).
- 2026-12-06: CameraController + CameraConfig: top-down follow camera facing each plot's back, wheel/pinch zoom
  45â€“115 (default 80), tuned with the 40-stud gap. GAME_CONTEXT gets a Map section for the current layout.
- 2026-12-06: No grass in front of the plots (user's call): the queue area is open dirt (`Base` recoloured,
  `CrowdArea` now an invisible helper marking the queue zone, entrance path removed).
- 2026-12-06: Pen chickens swapped to the `BaseColored` models, campfire uses `FirePart`. Saved as place v13.
- 2026-12-06: Plots rebuilt to match the reference art (log walls, rail fence, 3 tables, pads, pen, grill, shed),
  SmoothPlastic only, saved as place v10. Solo Play still claims plot 1 correctly.
- 2026-12-06: M1 greybox: 6 identical plots + hub/buffer strips built in Studio and saved (place v7). Solo Play
  claims plot 1 with "<DisplayName>'s Camp", no PlotManager warnings. System #3 status updated.
- 2026-12-06: M1 foundation committed (bootstrap, data, plots, bridges, loading screen, Cmdr): systems 1â€“6 â†’ built.
- 2026-12-06: Synced with GDD update: camera and plot layout (Â§7.1), systems #42 Camera and #43 work-area barrier,
  M1 now includes camera + buffer tuning.

