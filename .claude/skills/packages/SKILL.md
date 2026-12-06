---
name: packages
description: API cheat sheet for the wally packages declared in this project, with the real signatures of the installed versions — BridgeNet2, Trove, Signal, Promise, Replica, ProfileStore, Component, Spr, ZonePlus, plus where to look for Cmdr, CameraShaker, RichText, TopbarPlus, Input, Sift and the rest. Use before writing a call into any package, when unsure of a method name or argument order, or when asked what packages are available. Read this instead of spawning the doc-package-scout agent.
---

# Packages

Paths are relative to the repo root. Signatures below were read from the installed source. If a package is not
covered here, or you need a method this does not list, read the source directly — it is quick:

```
Packages/<Name>.lua                          one line: which _Index folder and version it resolves to
Packages/_Index/<owner>_<name>@<ver>/<name>/ the source
ServerPackages/                              same shape, server-only (ProfileStore, Cmdr)
```

If `Packages/` does not exist yet, run `wally install` first.

**Trust the link file, not `wally.toml`.** The declared range and the installed version differ for several
packages (Trove is declared `1.3.0` and resolves to `1.8.0`; Signal `2.0.1` → `2.0.3`; Cmdr `1.12.0` →
`1.13.1`). If a link file shows a version other than the one in a heading below, re-read that package's source
before relying on this page, then update the heading.

`Packages/` and `ServerPackages/` are wally-managed — never edit them. A package that needs a patch is vendored
into `src/` instead.

Requires (Rojo maps `Packages` into ReplicatedStorage and `ServerPackages` into ServerScriptService):

```lua
local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)

local ServerPackages = ServerScriptService.ServerPackages   -- server only
```

## BridgeNet2 — 1.0.0 — networking

```lua
BridgeNet2.ReferenceBridge(name: string) -> Bridge          -- same call on both realms

-- server
bridge:Fire(target: Player | PlayerContainer, content)
bridge:Connect(callback: (player: Player, content) -> (), name: string?) -> Connection
bridge:Once(callback)            bridge:Wait() -> (Player, content)
bridge.OnServerInvoke = function(player, content) return ... end

-- client
bridge:Fire(content)
bridge:Connect(callback: (content) -> (), name: string?) -> Connection
bridge:InvokeServerAsync(content) -> any                     -- yields

-- server-side targets
BridgeNet2.AllPlayers()   BridgeNet2.Players({ Player })   BridgeNet2.PlayersExcept({ Player })
```

- One `content` value per fire. Send a table with named fields; on the server treat it as untrusted and check
  `typeof` before indexing.
- `Connect` returns a connection. Store it and disconnect it like any other, in a list or a Trove.
- Both realms must spell the bridge name identically.
- To address a subset: `bridge:Fire(BridgeNet2.Players(list), payload)`.
- On the client `ReferenceBridge` yields until the server has referenced the same name, so call it in `OnStart`, never `OnInit`.

- The server's `OnServerInvoke` runs inside BridgeNet2's receive loop, so a handler that yields stalls it. For a
  request that yields (path checks, DataStore), use a request bridge plus a reply bridge and `task.spawn` the handler.

In this repo: bridge names live in `src/shared/Bridges.luau` (`CarryDeposit` fire, `CarryPickup` invoke, `CarryDrop` fire, `PlaySound` server → client via `SoundManager`; add each name
there before using it). `CarryManager` is the reference for a non-yielding `OnServerInvoke` with payload checks.

## Trove — 1.8.0 — cleanup

```lua
Trove.new() -> Trove
trove:Add(object, cleanupMethod: string?) -> object    -- Instance, connection, function, thread, or table with Destroy/Disconnect
trove:Connect(signal, fn) -> connection                -- RBXScriptSignal or a Signal
trove:Once(signal, fn) -> connection
trove:Clone(instance) -> Instance                      -- clones and tracks the clone
trove:Construct(class, ...) -> object                  -- class.new(...) or a function, tracked
trove:Extend() -> Trove                                -- child trove, cleaned with the parent
trove:BindToRenderStep(name, priority, fn)             -- unbound on clean
trove:AddPromise(promise) -> promise                   -- cancelled on clean
trove:Remove(object) -> boolean                        -- cleans that one object now
trove:Pop(object) -> boolean                           -- stops tracking it WITHOUT cleaning
trove:AttachToInstance(instance)                       -- destroy the trove when the instance is destroyed
trove:Clean()                                          -- clean everything, trove stays usable
trove:Destroy()                                        -- same as Clean; use at end of life
```

- `Add` returns what you pass, so `local part = trove:Add(Instance.new("Part"))` works.
- A function added to a trove is **called** on clean — the idiom for "cancel this tween", "restore this
  property".
- Use `Extend` for a nested lifetime and `Clean` on it when that inner thing ends; `Destroy` the outer one at
  the end.
- A tween is not auto-cancelled: `trove:Add(function() tween:Cancel() end)`.

## Signal — 2.0.3 — in-process events

```lua
Signal.new() -> Signal
Signal.Wrap(rbxScriptSignal) -> Signal
signal:Connect(fn) -> Connection          signal:Once(fn) -> Connection
signal:Fire(...)                          signal:FireDeferred(...)
signal:Wait() -> ...                      -- yields
signal:DisconnectAll()                    signal:Destroy()
connection:Disconnect()
```

## Promise — 4.0.0 (evaera)

```lua
Promise.new(function(resolve, reject, onCancel) ... end)
Promise.resolve(...)   Promise.reject(...)   Promise.try(fn, ...)   Promise.promisify(fn)
Promise.all({ p })     Promise.race({ p })   Promise.any({ p })     Promise.allSettled({ p })
Promise.delay(seconds) Promise.retry(fn, times, ...)   Promise.retryWithDelay(fn, times, seconds, ...)
Promise.fromEvent(event, predicate?)

p:andThen(onOk, onFail?)   p:catch(onFail)   p:finally(fn)   p:tap(fn)
p:timeout(seconds, rejectionValue?)   p:cancel()
p:await() -> ok: boolean, ...          -- yields; never throws
p:expect() -> ...                      -- yields; throws on rejection
p:getStatus()
```

`:await()` yields, so do not call it during module initialisation, and re-validate any player after it (they
may have left). An `:andThen` with no `:catch` logs an unhandled rejection when it fails.

## Replica — 0.1.7 — replicated state tables

```lua
-- server
Replica.Token(name: string) -> token                       -- create once per name, at module level
Replica.New({ Token = token, Data = {}, Tags = {}?, WriteLib = ModuleScript? }) -> replica
replica:Set(path: { string }, value)          replica:SetValues(path, { [string]: any })
replica:TableInsert(path, value, index?) -> number          replica:TableRemove(path, index) -> any
replica:Replicate()                           -- to everyone
replica:Subscribe(player)   replica:Unsubscribe(player)     -- to chosen players
replica:FireClient(player, ...)   replica:FireAllClients(...)
replica:IsActive() -> boolean                 replica:Destroy()
replica.Data                                  -- read-only view; mutate only through the methods above

-- client
Replica.RequestData()                          -- call exactly once per client
Replica.OnNew(token: string, function(replica) ... end) -> Connection
replica:OnSet(path, listener) -> Connection
replica:OnChange(function(action, path, param1, param2?) ... end) -> Connection
replica:OnWrite(functionName, listener) -> Connection
replica.Data
```

A path is always an array of keys: `replica:Set({ "Active", eventId }, value)`.

In this repo: `DataManager` creates one Replica per player (token `DataConfig.ReplicaToken`, `Data = profile.Data`)
and `Subscribe`s only that player, after `Replica.ReadyPlayers[player]` or `Replica.NewReadyPlayer` — `Subscribe`
on a non-ready player just warns and does nothing. `Replica.RequestData()` is called once, in `DataController:OnStart`;
don't call it anywhere else.

## ProfileStore — 1.0.3 — server only

Used only by `DataManager` (see `.claude/DataStore.md`). Other code goes through DataManager, never a profile.
`ProfileStore.SetConstant("AUTO_SAVE_PERIOD", seconds)` sets the auto-save period; ProfileStore binds its own
`BindToClose`. Without Studio API access it silently uses a mock store (`ProfileStore.DataStoreState ~= "Access"`).

```lua
ProfileStore.New(storeName, template) -> store
store:StartSessionAsync(key, params) -> profile?          -- yields
store:MessageAsync(key, message) -> boolean                -- reaches an online or offline profile
store:GetAsync(key, version?)   store:RemoveAsync(key)
profile.Data   profile.OnSessionEnd                        -- signal
profile:AddUserId(userId)   profile:Reconcile()   profile:EndSession()
profile:MessageHandler(fn)   profile:Save()   profile:IsActive()
```

## Component — 2.4.8 — behaviour bound to a CollectionService tag

```lua
local Thing = Component.new({ Tag = script.Name })   -- optional: Ancestors = { ... }, Extensions = { ... }

function Thing:Construct() end   -- self.Instance is the tagged instance; set up fields
function Thing:Start() end       -- other components exist by now
function Thing:Stop() end        -- the tag or instance was removed: clean up here

Thing:GetAll() -> { component }
Thing:FromInstance(instance) -> component?
Thing:WaitForInstance(instance, timeout?) -> Promise<component>
```

Connections made in `Construct` must be undone in `Stop` — keep a Trove on `self`.

## Spr — 2.1.1 — spring animation

```lua
Spr.target(instance, dampingRatio: number, frequency: number, { Property = goal, ... })
Spr.stop(instance, property: string?)
Spr.completed(instance, callback)
```

**The third argument is a frequency in Hz, not a duration.** To animate over a known time, convert the
duration to a frequency first. Call `Spr.stop(instance)` on cleanup; a spring left running on a destroyed
instance is a leak.

In this repo: Spr can't drive `Model:ScaleTo`, so `MachineController` springs a `NumberValue` multiplier and calls
`ScaleTo(baseScale * value)` from its `Changed` (the table pop). Multiply by `GetScale()` read at start: the map's
models are scaled 0.6, and `ScaleTo(1)` would leave them 1.67× too big. `CarryController` springs item `Size` for the stack pop-in.

## ZonePlus — 3.2.0 — region enter/exit

```lua
local zone = Zone.new(containerOrParts)        -- a part, a model/folder of parts, or an array
zone.playerEntered:Connect(function(player) end)       zone.playerExited:Connect(...)
zone.localPlayerEntered:Connect(function() end)        zone.localPlayerExited:Connect(...)   -- client only
zone.itemEntered / itemExited   zone:trackItem(instance)   zone:untrackItem(instance)
zone:getPlayers() -> { Player }   zone:findPlayer(player) -> boolean   zone:findPoint(position) -> boolean
zone:setAccuracy(name)   zone:setDetection(name)   zone:relocate()
zone:destroy()                                 -- lowercase d
```

Methods are camelCase, unlike everything else here. A zone polls for as long as it has listeners — store it
and `zone:destroy()` it on cleanup.

## TopbarPlus — 3.0.5 — topbar icons (client)

Not used yet (source in `Packages/_Index/legitatx_topbarplus@3.0.5/topbarplus/src/Icon/init.lua`).
Setters return the icon, so they chain. Destroy the icon with the owner's Trove.

```lua
local Icon = require(Packages.TopbarPlus)
local icon = Icon.new():setImage("rbxassetid://..."):setLabel("Settings")
icon.toggled:Connect(function(isSelected) end)   -- also icon.selected / icon.deselected
icon:select()  icon:deselect()  icon:setOrder(n)  icon:setRight()  icon:bindToggleKey(Enum.KeyCode.X)  icon:destroy()
```

## CameraShaker — 0.1.0 — camera shake (client)

In this repo: `FenceController` owns one shaker at `RenderPriority.Camera + 2` (after `CameraController`'s
`Camera + 1`), multiplying `CurrentCamera.CFrame`. One shaker per controller; it binds a render step named `"CameraShaker"` while
running, so `Start` it only for the shake and `Stop` it after (`FadeIn + FadeOut`), and `Stop` it on cleanup.

```lua
local shaker = CameraShaker.new(Enum.RenderPriority.Camera.Value + 1, function(shake: CFrame)
	Workspace.CurrentCamera.CFrame *= shake
end)
shaker:Start()                                   shaker:Stop()
shaker:ShakeOnce(magnitude, roughness, fadeIn?, fadeOut?, posInfluence?, rotInfluence?)
shaker:Shake(CameraShaker.Presets.Bump)          -- Bump, Explosion, Earthquake, Vibration, RoughDriving, ...
shaker:ShakeSustain(instance)  shaker:StopSustained(fadeOut?)
```

## Other packages — read the source

| Package | Version | What it is |
| --- | --- | --- |
| Cmdr | 1.13.1 | Admin console (server package), F2. `CmdrManager` registers `Hooks/` and `Commands/` (add `Types/` with the first custom arg type) (`<name>` definition + `<name>Server` run); `CmdrController` requires `ReplicatedStorage.CmdrClient` for admins. Live servers refuse commands without a `BeforeRun` hook |
| CameraShaker | 0.1.0 | Screen shake |
| RichText | 1.0.1 | Animated rich-text markup (`<AnimateStyle=Wiggle>…<AnimateStyle=/>`) |
| TopbarPlus | 3.0.5 | Topbar icons |
| Input | 2.3.0 | Keyboard, mouse, gamepad and touch helpers |
| Sift | 0.0.11 | Immutable table helpers |
| Fusion | 0.2.0 | Declarative UI |
| PartCache | 1.0.0 | Part pooling |
| Spring | 0.1.0 | Spring physics |

Versions are the expected resolved versions; confirm against the link file. For exact signatures, read the
package source under `Packages/_Index/`.
