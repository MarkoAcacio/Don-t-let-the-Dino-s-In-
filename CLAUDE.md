# DontLetTheDinos

Roblox carry-stack tycoon in Luau (feed hungry dinos before they break the fence), synced with Rojo 7.7, packages
via Wally. Tools via rokit (`aftman.toml` pins rojo 7.7.0 and wally 0.3.2).

@GAME_CONTEXT.md

```
wally install                     # populate Packages/ and ServerPackages/
rojo serve                        # live sync into Studio
rojo build -o "DontLetTheDinos.rbxlx"     # build place file
```

## Layout

```
src/
├── server/                    -> ServerScriptService.Server       (server only)
│   ├── runtime.server.luau       bootstrap: loads every Manager
│   └── Managers/                 server systems (one ModuleScript or folder w/ init.luau each)
├── client/                    -> StarterPlayerScripts.Client      (client only)
│   ├── runtime.client.luau       bootstrap: loads every Controller
│   └── Controllers/              client systems (one ModuleScript or folder w/ init.luau each)
├── first/                     -> ReplicatedFirst                  (client, runs before anything else replicates)
│   └── LoadingScreen.client.luau loading screen; no Shared requires (not replicated yet)
└── shared/                    -> ReplicatedStorage.Shared         (both)
    ├── Bridges.luau              BridgeNet2 bridge names
    └── Configs/                  tuning values and constants
Packages/, ServerPackages/     -> wally-managed, READ ONLY
```

### Managers (`src/server/Managers/`)

- One Manager per server system, named `<Feature>Manager` (e.g. `RoundManager`, `PlayerDataManager`, `RewardManager`).
- Owns authoritative state, bridge handlers, data, rewards, cooldowns and attributes for its feature.
- Managers talk to each other through direct requires; resolve cross-Manager requires inside `OnInit` to avoid require cycles.
- Expose `Signal`s for events other Managers need to react to.

### Controllers (`src/client/Controllers/`)

- One Controller per client system, named `<Feature>Controller` (e.g. `UIController`, `SoundController`, `AnimationController`).
- Owns UI, animations, SFX, VFX, camera and input for its feature.
- Reads server state from Replica/attributes and sends intent through bridges; never decides outcomes.

### Configs (`src/shared/Configs/`)

- One ModuleScript per domain, named `<Domain>Config` (e.g. `RoundConfig`, `RewardConfig`, `ShopConfig`), returning a frozen table (`table.freeze`).
- All tuning numbers (cooldowns, rewards, prices, durations, distances) live here, never hard-coded in Managers or Controllers.
- Configs hold data only: no requires of Managers/Controllers, no side effects.
- Anything secret or server-only (e.g. drop weights the client must not see) goes in a server-side module, not `Configs/`.
- **Validate configs on server start.** The Manager that reads a config checks every entry in `OnStart` and `warn`s
  per bad entry, naming the system and the exact thing (`warn(`UnlockManager: pad "{id}" has no price`)`). Never
  error the whole boot over bad data; `assert` only for a required map piece (e.g. `Workspace.Plots`).

### Bootstrap (`runtime.server.luau` / `runtime.client.luau`)

- Requires every ModuleScript directly under `Managers/` / `Controllers/`.
- Calls `:OnInit()` on all of them (setup only, must not yield), then `:OnStart()` on all (connections, loops, may yield).
- Module shape:

```lua
local RoundManager = {}

function RoundManager:OnInit()
end

function RoundManager:OnStart()
end

return RoundManager
```
### Other shared code

- Shared types, utilities and pure logic go in `src/shared/`. Nothing in shared may assume a realm unless guarded by `RunService:IsServer()`.
- Tag-driven instance behaviour uses `Component` bound to a CollectionService tag.
- Never edit `Packages/` or `ServerPackages/`. Load the `packages` skill before calling a package API you are unsure of.

## Core rules

### 1. Memory leaks and performance — always check

Every connection, instance, tween, thread and spawned object must have an owner that cleans it up. Use **Trove**.

- Per-player state: one Trove per player, cleaned on `Players.PlayerRemoving`. Per-player tables (`self._data[player]`) are cleared there too.
- Per-character state: Trove cleaned on `CharacterRemoving` / `Humanoid.Died`.
- Per-round / per-session state: Trove cleaned when the round ends.
- Client UI: Trove per screen/component, cleaned when the UI closes or is destroyed.
- Use `trove:Connect(signal, fn)` instead of bare `:Connect` for anything not living for the whole server lifetime.
- Add tweens, sounds, cloned instances and `task.spawn`/`task.delay` threads to the Trove so they are cancelled/destroyed.
- `trove:AttachToInstance(instance)` when cleanup should follow an instance's lifetime.

Performance:

- Use `task.wait/spawn/delay/defer`, never `wait/spawn/delay`.
- One shared `RunService` loop per system, not one per object. Avoid `while true do task.wait() end` polling where an event exists.
- No per-frame remote traffic; batch or throttle network sends.
- Cache services and frequently used instances at the top of the module; avoid `GetDescendants`/`FindFirstChild` chains in hot paths.
- Reuse frequently spawned parts with `PartCache` instead of `Instance.new` + `Destroy` spam.
- Before finishing a task, re-read the changed code for unowned connections, uncleared tables and orphaned instances.

### 2. Client owns presentation

Unless explicitly told otherwise, the **client** handles:

- Animations (loading and playing on the local character / rigs)
- UI (creation, state, tweens, Fusion/Spr effects)
- SFX and local VFX, camera effects (CameraShaker)
- UIButton and input listeners (`Activated`, `Input`, keybinds, TopbarPlus)

The client sends **intent** to the server ("player wants to buy X"), never results ("give me 100 coins"). The client never decides rewards, currency, cooldown completion or anything another player can observe as authoritative.

### 3. Server owns authority

The **server** handles:

- Remote/bridge handling and validation of every client request
- Player rewarding, currency, inventory, data (ProfileStore)
- Core game loop, rounds, timers and global/game cooldowns
- Setting gameplay attributes and anything replicated to all players
- Anything that must be protected from exploiters

Every bridge handler must:

1. Type-check the payload before indexing it.
2. Re-verify the player is still in game and has a live character/Humanoid when relevant.
3. Check distance, ownership and state server-side.
4. Enforce a per-player debounce/rate limit, cleared on every exit path and on `PlayerRemoving`.
5. Re-validate state after any yield.

**Spend → give → refund.** Every purchase spends first with `DataManager:Increment(player, "Cash", -price)` (it
refuses a result below 0, so it is the affordability check), gives second, and refunds the price if the give fails.
Hold a per-player lock across any yield in between, and re-validate after it.

### 4. Plots: the boot-order trap

A plot can be claimed **before** its owner's data has loaded, and `OnStart`s run concurrently. Every system that
draws a plot from saved data must refresh on all three:

```lua
PlotManager.PlotClaimed:Connect(refresh)
DataManager.PlayerLoaded:Connect(function(player) refresh(PlotManager:GetPlot(player)) end)
for _, player in Players:GetPlayers() do refresh(PlotManager:GetPlot(player)) end  -- claimed before this OnStart
```

Players can get a different plot number on rejoin, so anything positional is saved **relative to the plot pivot**.
Every system calls `PlotManager:IsOwner(player, plot)` before acting on a plot.

### 5. Writing data on leave

Write data on leave from `DataManager.PlayerLeaving`, **not** `Players.PlayerRemoving`: the order of
`PlayerRemoving` handlers isn't guaranteed, so a write there can land after `EndSession` and be refused.
`PlayerLeaving` handlers must not yield. (`PlayerRemoving` is still right for clearing per-player tables and Troves.)

### 6. Toolbox assets

Toolbox models can be malware (Lugawan found a "Runtime" payload, a ScreenGui with RemoteFunctions, in a model
labelled "No scripts"). Check every inserted asset for Scripts, LocalScripts and ModuleScripts before using it,
and delete any you didn't write.

## Networking and data

- Networking: `BridgeNet2`. Bridge names are strings defined once in `src/shared` (e.g. a `Bridges` constants module) so both sides match.
- Persistent data: `ProfileStore` on the server only. Replicate to clients with `Replica`; clients read Replica data, never write.
- All player data changes go through `DataManager` (`src/server/Managers/DataManager/`); clients read it through `DataController`. Any data-related change (template keys, DataManager API, store name, leaderstats, save behaviour) must update `.claude/DataStore.md` in the same task, including its changelog.
- Server-only state never goes in `ReplicatedStorage`.

## Design doc (`GAME_CONTEXT.md`)

`GAME_CONTEXT.md` is the design source of truth and is imported above. When a `[DECIDE]` question is settled, a
number is tuned, a feature ships or a system changes status, update `GAME_CONTEXT.md` **in the same task**: the
relevant section, the System Status table and the changelog. Mark decisions the user made as **user's call** and
never "improve" them away.

## Code style

- Luau with type annotations; `--!strict` where practical.
- `game:GetService` at the top of the file; requires after services.
- PascalCase for modules, classes and methods; camelCase for locals; `_private` prefix for internal fields.
- Prefer early returns over nested conditionals.
- No deprecated APIs (`wait`, `spawn`, `delay`, `:connect`, `Instance.new(class, parent)`).

## Comments

- Minimal. Code should explain itself through naming.
- Only comment the non-obvious *why* (an exploit check, an engine quirk, a cycle-avoidance pattern).
- One short line; no block headers, no narrating what each line does, no change-log comments.

## Skills (`.claude/skills/`)

Skills must stay accurate as the game grows.

### Updating existing skills — allowed without asking

- When a change makes a skill outdated (new Manager/Controller, renamed bridge, new Config, package version bump, changed convention), update that skill's `SKILL.md` in the same task.
- Keep edits factual and tied to the current code: real paths, real signatures, real names. Remove entries for things that no longer exist.
- Mention which skills were updated in the final summary.

### Creating new skills — ask first

Never create a new skill without the user's approval. First propose it with:

1. **Name** and one-line description (the trigger).
2. **What it contains:** the sections and the knowledge or workflow it captures.
3. **Why it should exist:** the repeated task, recurring mistake or growing system it addresses, and why `CLAUDE.md` or an existing skill can't cover it.
4. **When it would be used:** example prompts or situations that should load it.

Only create it after the user confirms.
