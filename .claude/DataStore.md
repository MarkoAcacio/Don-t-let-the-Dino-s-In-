# DontLetTheDinos — Player Data (ProfileStore)

How player data is saved, loaded, changed and shown. **Update this file in the same task as any data change**
(new key, renamed key, new DataManager function, store rename, new leaderstat, changed save behaviour), and add a
line to the changelog at the bottom.

> The project uses **ProfileStore** (`lm-loleris/profilestore@1.0.3`), the successor of ProfileService by the same
> author. It is a server-only package in `ServerPackages/`.

## Files

| File | Realm | Role |
| --- | --- | --- |
| `src/server/Managers/DataManager/init.luau` | Server | The only code that reads profiles or changes data. Player join/leave, leaderstats, Replica. |
| `src/server/Managers/DataManager/Template.luau` | Server | Default data for new players; the list of keys that exist. |
| `src/server/Managers/DataManager/Loader.luau` | Server | Starts a player's profile session safely. |
| `src/shared/Configs/DataConfig.luau` | Shared | Store name, key prefix, auto-save period, Replica token, leaderstats, kick messages. |
| `src/client/Controllers/DataController.luau` | Client | Read-only mirror of the local player's data for UI and visuals. |

## Data template (current)

Launch keys from GDD §11. Nothing writes them yet except `Wipe` and the Cmdr commands; each system adds itself to
the writer lists below when it ships.

| Key | Type | Default | Leaderstat | Notes |
| --- | --- | --- | --- | --- |
| `Cash` | number | `0` | yes | Current camp's wallet. Set to 0 on NEXT. `Increment` never lets it go below 0. |
| `TotalCashEarned` | number | `0` | no | Lifetime cash earned, never reset (not even on rebirth). Main leaderboard. |
| `Level` | number | `1` | no | Current camp level. |
| `HighestLevelCleared` | number | `0` | no | For the camp map and jump-to-new-level. |
| `Trophies` | table `{ [tostring(level)]: true }` | `{}` | no | Finished camps (trophy wall). String keys so it saves cleanly. |
| `LevelState` | table `{ Unlocks, PadProgress, Workers }` | `{ Unlocks = {}, PadProgress = {}, Workers = 0 }` | no | Current camp only, reset on NEXT. Keyed by the `UnlockConfig` entry `Id` (not the pad spot, which hosts several upgrades in turn): `Unlocks[id] = true` once paid in full, `PadProgress[id]` = cash paid so far (removed when bought). Written only by `UnlockManager`. Stats (capacity, walk speed, machine speed), the butcher, the conveyor and the worker count are all derived from `Unlocks` (`shared/Upgrades.luau`). **`Workers` is not written**: the worker count is the number of bought `Worker` entries; the key stays so old saves don't break. |
| `Rebirths` | number | `0` | no | |
| `Companions` | table `{ [uid]: { Id, Rarity } }` | `{}` | no | Owned chicks. |
| `EquippedCompanions` | table `{ uid }` | `{}` | no | Equipped chick uids in slot order. |
| `Eggs` | number | `0` | no | Unhatched eggs. Never sold for Robux. |
| `Index` | table `{ Chicks, Dishes }` | `{ Chicks = {}, Dishes = {} }` | no | Collection (later, not MVP). |
| `Goals` | table `{ Step }` | `{ Step = 1 }` | no | Goal chain progress. |
| `LastOnline` | number | `0` | no | `os.time()` at last leave, for offline earnings. Write it from `PlayerLeaving`. |
| `TutorialStep` | number | `0` | no | |
| `IsTutorialFinish` | boolean | `false` | no | |
| `Boosts` | table `{ [boostId]: endsAt }` | `{}` | no | Timed boosts, `os.time()` end. |
| `StarterPackBought` | boolean | `false` | no | |
| `PurchaseIdCache` | table `{ PurchaseId }` | `{}` | no | Last ~100 receipt PurchaseIds, newest last (vault Robux Purchases recipe). **`Wipe` keeps it**, or a receipt retried after a wipe pays twice. |
| `Settings` | table `{ Music, Sfx }` | `{ Music = true, Sfx = true }` | no | |

Session state, **not saved**: the carry stack, hunger meter and cash pile (the pile converts to the wallet on leave,
`[DECIDE #6]`).

Store: `DataConfig.StoreName = "PlayerData"`, profile key `Player_<UserId>`.

## Rules

- **Only the server changes data**, and only through `DataManager:Set` / `DataManager:Increment`. Nothing else may
  write to `profile.Data`.
- **The client can only read.** `DataController` receives a Replica subscribed to that one player. There is no
  remote that lets a client set, add or subtract a value. If a client action should change data (buy, serve, claim),
  the client sends *intent* to a server Manager, which validates it and calls DataManager.
- Every write checks: the player is still in the game (`player.Parent == Players`), their profile is loaded, the
  key exists in `Template`, and the value has the template's type (numbers must be finite).
- Only top-level keys are writable. Table keys (`LevelState`, `Companions`, …) are changed by deep-copying the
  current value, editing the copy and `Set`-ing the whole table (never mutate what `Get` returns: it is the live
  profile table and the change would not replicate).
- Writes on leave go in a `DataManager.PlayerLeaving` handler (non-yielding), never `Players.PlayerRemoving`.
- Adding a key: add it to `Template.luau` with its default. Existing saves get it on next load via `Reconcile`.
- Renaming or removing a key: old saves keep the old key (Reconcile only adds, never removes). Plan a migration and
  record it here first.
- Never rename `DataConfig.StoreName` casually: a new name means every player starts with fresh data.

## Loading (Loader + DataManager)

1. `Players.PlayerAdded` (and players already in game at start) → `DataManager:_OnPlayerAdded`. A per-player loading
   flag stops a double load.
2. `Loader.Load` checks the player is still in game, then `store:StartSessionAsync("Player_<UserId>", { Cancel })`.
   `Cancel` returns true as soon as the player leaves, so ProfileStore stops waiting for the session lock.
   The call is wrapped in `pcall`.
3. No profile (DataStore error, or the session lock never freed) → the player is kicked with
   `DataConfig.LoadFailedKickMessage` so they never play on unsaved data.
4. `profile:AddUserId(UserId)` (GDPR) and `profile:Reconcile()` (fill keys missing from the template).
5. Re-check the player is still in game after the yield; if not, `EndSession` and stop.
6. Create `leaderstats`, create the player's Replica (`Data = profile.Data`), subscribe the player once their client
   has requested data, then fire `DataManager.PlayerLoaded`.

## Saving and fail-safes

| Situation | What happens |
| --- | --- |
| Every 5 minutes | ProfileStore auto-saves each loaded profile (`AUTO_SAVE_PERIOD` = `DataConfig.AutoSavePeriod` = 300 s). |
| Player leaves | `PlayerRemoving` → `PlayerLeaving` fires (handlers' writes make the final save) → `profile:EndSession()`: final save and session lock released. Per-player state is cleared. |
| Player leaves mid-load | `Cancel` aborts the load; if the session had already started, it is ended straight away. |
| Server shuts down | ProfileStore's own `BindToClose` ends and saves every active session before the server closes. |
| Same account joins another server | ProfileStore steals the session there; here `profile.OnSessionEnd` fires, data is unloaded and the player (if still here) is kicked with `SessionEndedKickMessage`. |
| DataStore error on load | `pcall` + kick with `LoadFailedKickMessage`. |
| Studio without API access | ProfileStore runs on a mock store automatically: data works in the session but is not saved. Enable *Game Settings → Security → Enable Studio Access to API Services* to test real saving. |

## Server API — `DataManager`

```lua
local DataManager = require(script.Parent.DataManager)   -- inside OnInit of another Manager

DataManager.PlayerLoaded   -- Signal(player)
DataManager.DataChanged    -- Signal(player, key, newValue)
DataManager.PlayerLeaving  -- Signal(player): on leave, data still writable; handlers must not yield

DataManager:IsLoaded(player) -> boolean
DataManager:WaitForLoaded(player) -> boolean     -- yields; false if the player left or failed to load
DataManager:Get(player, key) -> any               -- nil when not loaded
DataManager:GetData(player) -> { [string]: any }? -- shallow copy
DataManager:Set(player, key, value) -> boolean
DataManager:Increment(player, key, amount) -> boolean   -- negative amount subtracts; refuses a result below 0
DataManager:Wipe(player) -> boolean               -- every Template key (except PurchaseIdCache) back to a deep copy of its default
```

Spending pattern: spend → give → refund. `if DataManager:Increment(player, "Cash", -price) then` give, and
`Increment(player, "Cash", price)` back if the give fails.
Re-validate anything else (ownership, distance, state) yourself after any yield before calling these.

## Client API — `DataController`

```lua
DataController.Loaded               -- Signal()
DataController.Changed              -- Signal(key, newValue)
DataController:IsLoaded() -> boolean
DataController:WaitForLoaded()      -- yields
DataController:Get(key) -> any
DataController:GetData() -> { [string]: any }?   -- shallow copy
DataController:Observe(key, fn(value)) -> connection   -- fires now (or on load) and on every change; disconnect it with the UI's Trove
```

`DataController:OnStart` calls `Replica.RequestData()`. It must be the only caller in the client.

### Where data is shown

- `HudController`: `Cash` label (bottom-left, raised above the thumbstick on touch, `HudConfig`), via
  `DataController:Observe("Cash")`.
- `CashTowerController`: bill tower on your back from `Cash` (log scale, `EconomyConfig.TowerBillsPerDecade`).
- leaderstats show `Cash`.
- `CarryController`: stack capacity from `LevelState.Unlocks` (`Upgrades.GetCapacity`), matching the server's check.
- `UnlockController`: price left and fill per pad, from attributes the server sets (`UpgradeId`, `Price`, `Paid`).

### Where Cash changes

| Source | Change | Notes |
| --- | --- | --- |
| Cmdr `givecash <player> <amount>` (admin) | `+ amount` | Positive whole numbers only; the player must be in this server with data loaded. Does not touch `TotalCashEarned`. |
| `CashManager` collect (walk the `CashPile` strip) | `+ pile` on `Cash` and `TotalCashEarned` | The pile is server state per player (not saved), filled by tables at `ProductValue × GetCashMultiplier`. |
| `UnlockManager` (stand on a shown unlock pad) | `- step` each 0.1 s tick | Spend → give → refund in one non-yielding tick: `Increment(Cash, -step)` (step = price × dt / `UnlockConfig.DrainTime`, capped by the wallet and what's left), then `Set(LevelState)` with the new `PadProgress` / `Unlocks`; refunds `step` if the `Set` fails. |
| `CashManager` on leave (`DataManager.PlayerLeaving`) | `+ pile` on `Cash` and `TotalCashEarned` | Pile → wallet on leave (user's call). Verified 2026-12-07: $15 pile + $60 wallet saved as Cash 75 / TotalCashEarned 75. Food still on tables or machines is lost on leave (not saved; table food abandoned, user's call 2026-12-07). |

`Reconcile` recurses into nested tables, so **never remove a key that exists in a nested Template table**: it comes
back with its default on the next join.

### Admin commands (Cmdr, `CmdrManager`)

Console: F2. Allowed in Studio and for `CmdrConfig.AdminUserIds`; the server's `BeforeRun` hook enforces it.

| Command | Change |
| --- | --- |
| `givecash <player> <amount>` | `DataManager:Increment(player, "Cash", amount)`. The player must be in this server. |
| `wipedata <player>` | `DataManager:Wipe`, then clears the session camp: cash pile (`CashManager:ClearPile`, not paid out), every pad `Count` (`ZoneManager:ClearCounts`) and respawns the character (resets the carry budget and client stack). The player must be in this server. Systems that draw from data must refresh on `DataChanged`. |
| `unlock <player> <id\|all>` | Sets `LevelState.Unlocks[id] = true` (and clears its `PadProgress`) for one `UnlockConfig` entry of the player's level, or all of them, through `DataManager:Set`. Testing only; no cash is spent. |
| `givesessioncash <player> <amount>` | `CashManager:AddToPile`: puts cash on the cash pile (session state, not saved until collected or on leave). |

## Leaderboard

`DataConfig.Leaderstats = { "Cash" }` → a `leaderstats` folder with one `IntValue` per key, created on load,
updated by `DataManager:Set`, destroyed with the player's data. Keys listed there must be number keys in the
template (asserted on server start).

## Changelog

- 2026-12-07 — Cmdr `unlock` (writes `LevelState.Unlocks` / `PadProgress`) and `givesessioncash` (cash pile only).
  No template changes.

- 2026-12-07 — `wipedata` also clears the session camp (pile, pad counts, carry budget via respawn), so a wiped
  save starts fresh. No template changes.

- 2026-12-07 — M4: `UnlockManager` writes `LevelState.Unlocks` / `PadProgress` (keyed by `UnlockConfig` entry id)
  and spends `Cash` on unlock pads. `LevelState.Workers` is no longer read (`ThreatManager` grace now counts bought
  `Worker` entries) and never written. No template changes. Verified: leave mid-payment and rejoin on another plot
  keeps `PadProgress` (240/340) and `Unlocks` (walk speed 22, next pads shown).

- 2026-12-07 — HUD cash label moved to the bottom-left (`HudConfig`). Table food on leave stays abandoned
  (user's call). No data changes.

- 2026-12-07 — M2: `CashManager` writes `Cash` + `TotalCashEarned` on pile collect and pile → wallet on leave
  (`PlayerLeaving`). No template changes. Save, leave and reload verified in Studio with API access on.

- 2026-12-06 — Initial setup, copied from Lugawan: ProfileStore store `PlayerData`, GDD §11 launch template, `Cash`
  leaderstat, DataManager (Get, GetData, Set, Increment, Wipe, IsLoaded, WaitForLoaded, PlayerLoaded, DataChanged),
  Loader, Replica per player, DataController. Changes from Lugawan: `PlayerLeaving` signal (from DrawAndShoot);
  `Wipe` keeps `PurchaseIdCache` and deep-copies Template defaults (Lugawan's shallow clone wrote frozen nested
  tables into the profile). Cmdr `givecash`, `wipedata`.
