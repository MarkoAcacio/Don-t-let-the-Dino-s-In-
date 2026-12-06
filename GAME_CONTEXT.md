# DontLetTheDinos — Game Context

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
time) over virality. **Target ≤ 3 weeks to MVP.** MVP = levels 1–3 + rebirth.

## Pillars

Every feature must serve at least one.

1. **Readable in 10 seconds.** Arrows and pads, no text walls. Mobile-first, walk-only.
2. **Always under siege.** Something is always getting hungry. Feeding it feels like saving the day.
3. **Your camp runs itself.** Every level ends with you watching workers and conveyors do your old job.
4. **Bigger is visible.** Cash towers, giant dinos, rare chicks: progress others can see from spawn.
5. **You never lose your empire.** Levels are one-way, but finished camps leave trophies and account upgrades carry over.

## Core loop

```
coop pad → raw stack on back → machine (grill/pot/fryer) → feeding table → dinos eat & pay
   → cash pile → walk over it → wallet (cash tower on back) → upgrade pads
   → all pads bought → NEXT pad → new camp (level + 1, Cash resets to 0)
```

Taught as **get the chicken → cook → feed → get cash → upgrade**.
Session shape `[TUNE]`: first cash ≤ 45 s, first pad ≤ 90 s, first worker ~5 min, level 1 done in ~15–20 min.

Key mechanics (details in the GDD §5):
- **Carry stack:** one item type at a time, capacity 8 `[TUNE]`, 1 item per 0.12 s on a pad `[TUNE]`. Server owns
  count and type; the stack visual is client-only.
- **Hunger/fence:** Calm → Restless → Breaking. Level 1 fence can't break before the first worker or 3 min in.
- **Unlock pads:** revealed 1–2 at a time in a fixed order, geometric prices ×2.2–×2.8 per pad `[TUNE]`.
- **Workers** on pre-baked waypoint paths (no PathfindingService), max 3 per level `[TUNE]`. **Conveyor** pad.
- **Levels** are separate camp layouts cloned from `ServerStorage.CampLevels.<n>` onto the plot; one-way.
- **Rebirth** after `LevelConfig.LastLevel` (MVP: 3).
- **Companions (chicks):** gauge-timed egg hatch, Base → Gold → Diamond → Rainbow → Void. First hatch guaranteed Gold.
  Eggs are never sold for Robux.
- **Multipliers:** one capped `GetCashMultiplier(player)`, worst case documented next to the config.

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

## System Status (MVP)

| # | System | Server | Client | Config | Status |
| --- | --- | --- | --- | --- | --- |
| 1 | Bootstrap | `runtime.server` | `runtime.client` | — | not started |
| 2 | Player data | `DataManager` | `DataController` | `DataConfig` | not started |
| 3 | Plots | `PlotManager` | — | `PlotConfig` | not started |
| 4 | Bridges | `shared/Bridges.luau` | | | not started |
| 5 | Loading screen | — | `first/LoadingScreen` | | not started |
| 6 | Debug commands | `CmdrManager` | `CmdrController` | `CmdrConfig` | not started |
| 7 | Zone/Pad framework | `ZoneManager` | `ZoneController` | `ZoneConfig` | not started |
| 8 | Carry stack | `CarryManager` | `CarryController` | `CarryConfig` | not started |
| 9 | Source (coop) | `ZoneManager` | coop VFX | `LevelConfig` | not started |
| 10 | Machines | `MachineManager` | `MachineController` | `MachineConfig` | not started |
| 11 | Feeding tables + crowd | `CustomerManager` | `CrowdController` | `CustomerConfig` | not started |
| 12 | Hunger/fence | `ThreatManager` | `FenceController` | `ThreatConfig` | not started |
| 13 | Cash pile + wallet | `CashManager` | `CashTowerController` | `EconomyConfig` | not started |
| 14 | Unlock pads | `UnlockManager` | `UnlockController` | `UnlockConfig` | not started |
| 15 | Multiplier calc | `MultiplierService` | — | `EconomyConfig` | not started |
| 16 | Levels/camps | `LevelManager` | `LevelController` | `LevelConfig` | not started |
| 17 | Workers | `WorkerManager` | `WorkerController` | `WorkerConfig` | not started |
| 18 | Conveyor | `ConveyorManager` | `ConveyorController` | `ConveyorConfig` | not started |
| 19 | Player stat upgrades | `UnlockManager` | | | not started |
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
| 39 | HUD | | | | not started |
| 40 | Audio and juice | | | | not started |
| 41 | Mobile pass | | | | not started |

Later (not MVP): Index (#22), daily gift (#25), trucks (#26), co-op helpers (#29), invite reward (#30), codes (#33),
Bones/Exchange/Empire Shop/Previous Camp (#20d, Update 1).

## Milestones

| # | Milestone | Done when |
| --- | --- | --- |
| M1 | Greybox + plots | 6 players each spawn on their own greybox camp |
| M2 | Core loop | Coop → grill → table → cash pile → wallet works for one player, data saves |
| M3 | Tension | Hunger meter, fence states, soft break |
| M4 | Unlocks + workers + conveyor | Level 1 can be fully bought out; workers and conveyor run it |
| M5 | Levels 2–3 + rebirth + trophies | NEXT pad works, cash resets to 0, trophy appears, rebirth resets correctly |
| M6 | Companions + goals + offline | First Gold hatch; goal chain guides levels 1–2 |
| M7 | Onboarding + cutscenes + 1 world event | Fresh alt finishes the tutorial without help |
| M8 | Monetization + analytics + feedback | Every product grants exactly once; funnels fire, split by device |
| M9 | Polish + launch | Models, VFX, audio, mobile pass, title, 10+ thumbnails, detail page; then ads |

First playable = M1–M5. **Next M1 task:** greybox 6 plots in Studio (`Workspace.Plots/1..6`, each a Model with an
`OwnerSpawn` part and an `OwnerName` TextLabel). Play errors until `Workspace.Plots` exists (PlotManager asserts).

## Open questions [DECIDE]

1. Pad payment: **partial payment persists per pad** vs pay all at once. (#2)
2. Fence break: **soft fail** (dinos eat the tables and part of the cash pile, never the wallet, ~10 s) vs harsher. (#3)
3. Cash pile on leave: **converts to wallet** (not saved as a pile). (#6)
4. Title: *Feed the Dinos!*, *Feed the Hungry Dinos!*, *Don't Let the Dinos In!* — **open**, check Creator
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

