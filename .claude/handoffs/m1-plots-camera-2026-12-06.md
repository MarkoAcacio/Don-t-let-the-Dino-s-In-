# Handoff: M1 plots greybox + top-down camera (Studio map work)

**Read this fully before doing anything. It replaces a previous chat's context.**
Branch `master` | source session `344d7eb4-2386-480e-b275-1dcdb1a920ec` | written 2026-12-06

This is a **coding/Studio chat**. The separate "Main Guide" chat is no-code (see user memory); this one is not.

## The task
Session arc (all M1, see `GAME_CONTEXT.md` "Milestones" M1 = "6 players each spawn on their own greybox camp; buffer strips and zoom limits tuned so neighbours show only at max zoom"):
1. "Read SETUP_PLAN.md and do the M1 foundation setup it describes. Delete SETUP_PLAN.md before the first commit." -> done, commit `a6aab97`.
2. Build 6 identical camp plots in Studio (pasted spec: `Workspace.Plots` Models "1".."6", `PrimaryPart` = base, `OwnerSpawn`, `OwnerName` TextLabel "Empty", fallback SpawnLocation, Greybox content, "Build plot 1 fully, check it, then duplicate it to 2–6"). Then iterated heavily to match the user's reference images (art pass, chickens, fire, stump, tent, conveyor, resizes, barriers).
3. "CameraController + CameraConfig. Top-down follow camera with min/max zoom. Occlusion fade can wait until M9. Tune the gap and the zoom limits together. At normal zoom you see only your own camp; at max zoom you see the neighbours' edges."
4. Latest ask (pasted playtest notes, 13:05): "Flip the camera ... Point the camera from the back toward the fence, and lower or fade the back wall"; "Add an invisible wall along the fence line for players only (with CanQuery off)"; move UpgradePad1/UpgradePad2 "toward the side walls" off walking routes; "Move the stump and conveyor so the straight walk is clear." All four were done (see State). Then "use handoff agent".

## State right now
- **DONE+VERIFIED (by user's words)** M1 foundation, commit `a6aab97` (Lugawan base, docs, PlotManager/PlotConfig Stall->Plot, DataManager fixes, Cmdr). `wally install` + `rojo build` succeeded; no Luau analyzer installed, never type-checked.
- **DONE, Claude-solo-tested, NOT user-confirmed** Latest playtest fixes, Studio place saved **v43** (Team Create, placeId `83278809014719`):
  - Camera flipped (code, uncommitted): `CameraController:_UpdateForward` now uses `base.CFrame.LookVector` (front) as `_forward`, camera offset is `-forward`, so it sits behind the camp's back. Solo Play measured `cameraBehind=true`.
  - Back wall logs lowered to 2.6 studs; back-corner palms moved to front corners; middle back palm deleted.
  - `Barrier.FenceWall` per plot: CollisionGroup `PlayerBarrier`, CanQuery/CanTouch off; `PlayerBarrier` set to not collide with new `NPC` group. Solo Play: walking out through the table gap and gate corner stopped at z≈-21.2 (inside fence).
  - Pads moved off routes; measured each pad >= 5.7 studs from all routes; stump 5.5 off coop->grill line.
  - Unlockables moved out of plots into `ServerStorage.PlotUnlocks` (stored plot-local, each with `UpgradeId`): `Stump`, `Conveyor`, `FeedingTable1`, `FeedingTable3`, `WorkerTent`. Starting camp shows coop + grill + middle table (`FeedingTable2`) only. Each table has a `DropOff` spot inside the fence. Cash strip pulled in 3.5 studs (z -14).
  - User last said "Okay, I like the current layout of plot 1" (before these fixes) and "Okay, im satisfied with how the map turned out so far" (before barriers). Nothing since v43 has been user-confirmed.
- **DONE, solo-tested** `CameraController` + `CameraConfig` (follow + wheel/pinch zoom, pitch 45, YawOffset -30). Untracked in git.
- **DONE** `GAME_CONTEXT.md` sections "Camera and plot layout" (`GAME_CONTEXT.md:69`) and "Map (Studio, place v43)" (`GAME_CONTEXT.md:88`) describe current state + user's layout rules; System Status #18/#42/#43 updated; changelog entry at `GAME_CONTEXT.md:283`. Uncommitted.
- **NOT DONE** 6-player test (Test -> Clients and Servers). Studio MCP `start_stop_play` only runs solo Play; Claude verified all 6 plots by script only (identical part counts, PrimaryPart=Base, OwnerSpawn, label "Empty").
- **NOT DONE** `Players.MaxPlayers` = 60, should be 6 (`PlotConfig.luau:5` comment says match it). Without it the 7th+ player spawns at the fallback SpawnLocation over no ground.
- **NOT DONE** Real `UpgradeId`s: `UpgradePad4` and `CoopPad` still carry placeholder `Rebirth`. No code reads `UpgradeId` yet (grep of `src/` empty).
- **NOT DONE** Commit. Nothing since `a6aab97` is committed.

## Files
| File | What it does in this task | State |
| --- | --- | --- |
| `src/client/Controllers/CameraController.luau` | Scriptable follow cam; `_UpdateForward` (line 76) reads owner plot's `Base` facing (waits for streaming); `_Step` (line 96) positions camera; re-asserts Scriptable each frame (respawn reset) | untracked, written by Claude |
| `src/shared/Configs/CameraConfig.luau` | FOV 50, Pitch 45, YawOffset -30, DefaultZoom 25, MinZoom 15, MaxZoom 45, ZoomStep 8, FollowSpeed 12, ZoomSpeed 10, FocusHeight 1.5 | untracked; zoom numbers are the **user's** |
| `GAME_CONTEXT.md` | Design source of truth; Camera/Map/Status/Changelog edited by Claude; also holds user/Main-Guide-chat edits (Decisions & changelog entries dated 2026-12-13, M2 scope, Lighting section) | modified, uncommitted |
| `default.project.json` | `Lighting` block (ShadowMap, ColorCorrection, Bloom, Atmosphere) | modified **by the user, not Claude**; uncommitted |
| `Models/conveyor-belt.glb`, `Models/low-poly-chicken-v2.glb` | user-added assets | untracked, user's |
| `src/server/Managers/PlotManager.luau`, `src/shared/Configs/PlotConfig.luau` | plot claim/spawn/label; unchanged this session after the foundation commit | committed |

Studio (not in git; place v43): `Workspace.Plots/1..6` (attrs `PlotSize` 79.2, `PlotGap` 24, `HubWidth` 36 — nothing reads them), each plot: `Base` (PrimaryPart), `Barrier` (4 x 40-stud walls + `FenceWall`), `Greybox`, `Decor`, `WorkArea`, `SignBoard`, `OwnerSpawn`. `ServerStorage.PlotUnlocks` (5 templates), `ServerStorage.MapAssets.Palm`, `ReplicatedStorage.Assets` (`BaseColored`, `Pads.Pad`, `Stump`, `Tent`, `ConveyorBelt`).

## Decisions already made
- **Plot 1 is the reference (user's call):** edit plot 1, then clone + pivot to slots 2–6. User: "Okay, I like the current layout of plot 1. Just make sure to move the pads and etc." Plot 1's tent front-right, output table in front of the fire, cash pile as long strip behind tables are the **user's** placements — keep them.
- **Camera from the back toward the fence (user's call, latest).** Rejected: steeper ~60° pitch (user: "The cheaper option is a steeper pitch ... but I'd flip it").
- **Camera left side + lower (user's call):** "rotate it from the left instead of the right, and lower the camera abit" -> `YawOffset` -30, `Pitch` 45 (was 30 / 55).
- **Zoom 15/25/45 are the user's numbers** (user edited CameraConfig themselves after Claude set 45–115, default 80). Do not silently change them.
- **Map scale:** shrunk x0.6 ("the map is too huge for the player's size"), then +10% ("increase the width and height by 10% of the base. Do not make the other models larger"), then +20% ("The plot is too small") -> 79.2x79.2. Widening = enlarge base and move things outward, never resize models.
- **Processing next to the pen (user's call):** "you can make it close to the chicken pen like in the image, but make sure that there's a significant distance between the output of the campfire to the serviung area". Rejected: stump front-left / spread route (Claude's previous layout).
- **Conveyor "towards the fire only" (user's call)**, it's an upgrade (GDD); animations later ("We will handle it's animations later on").
- **Stump is where chickens become raw meat (user's call)**; needs butcher hire pad + conveyor pad nearby.
- **Tent replaces worker shed (user's call)** — `Workspace.Tent` -> `Greybox.WorkerTent` -> now a hidden unlock.
- **Players can't leave their plot for now (user's call):** "create invisible barriers around the player's plot? and for now, dont let the palyers exit their plot".
- **No grass in front of plots; open dirt queue area (user's call).** No baseplate: "Dont create the baseplate anymore." Ground is the user's Terrain.
- **Unlockables start hidden; start = coop, grill, one table (user's rule, written into GAME_CONTEXT Map "Layout rules").** Unlock system should `clone:PivotTo(plot:GetPivot() * template:GetPivot())` from `ServerStorage.PlotUnlocks`.
- **Pads off walking routes** (partial payment drains cash on step); table unlock pads on side walls by their tables; automation pads behind the processing row.

## Dead ends — do not retry
- **Building a world baseplate** (`MainBaseplate`, mud + grass patches, 741 parts): user interrupted, "Dont create the baseplate anymore." Removed. The original textured Baseplate Claude had moved to ServerStorage as backup was gone (deleted in Team Create) — don't look for it.
- **Toolbox `PalmB`:** contained Script + LocalScript + ScreenGui with TextBox (malware pattern), deleted. Only vetted mesh-only `PalmA` used (`ServerStorage.MapAssets.Palm`). Ferns later removed by user request ("remove the green bushes").
- **Stump directly in front of the coop pad / spread route with stump front-left:** user rejected both ("too near", then "nevermind ... close to the chicken pen").
- **Camera looking from the front:** dinos covered the tables; replaced by the flip.
- **Removing `RBX_ReimportId` attribute from ConveyorBelt copies:** "CoreScript permission required". Harmless, leave it.
- **Setting yaw on `BaseColored` chickens with pure yaw CFrame** tipped them over: their pivot is rotated (90, -90, 0); apply yaw on top of the existing pivot.
- **Building a plot in a multi-step script that errors before parenting** loses the partial build; do whole builds in one execute_luau.

## Constraints and conventions learned here
- Studio MCP: only one Studio, "[ 🦖 ] Don't Let the Dinos In!" placeId `83278809014719`, Team Create; `save_place` saves to Roblox (version number returned). Can only start solo Play, not multi-client.
- `execute_luau` fails with "Edit datamodel is not available in Play mode" when the **user** has a Play test running. Ask before stopping it (user answered "Stop it" twice, but ask each time).
- After editing Luau via Rojo, Play may start before sync: first camera test after a config change still read pitch 55. Verify the synced value (or restart Play) before trusting a test.
- Streaming is on: `CameraController:_UpdateForward` waits for `PrimaryPart`/`Base` (`CameraController.luau:86-87`).
- PlotManager only sees numbered Models in `Workspace.Plots`. The user edits plot 1 by **ungrouping it** (parts become loose in `Workspace.Plots`: `Base`, `Barrier`, `Greybox`, `Decor`, `WorkArea`, `SignBoard`, `OwnerSpawn`). Each time Claude regrouped them into Model `"1"` without moving anything, set `PrimaryPart = Base`, then diffed vs plot 2 to find the user's edits. Expect this again.
- Plot-local axes: -Z = front (hub side, fence + dino queue), +Z = back. Plots 1–3 are rotated 180°. Centres x = -103.2 / 0 / 103.2, z = -57.6 / 57.6.
- All parts SmoothPlastic, no textures; Neon only on pad rims and fire. User-supplied assets keep their textures (stump texture kept).
- `BillboardGui` size doesn't scale with Model:ScaleTo — owner sign label resized by hand.
- `Workspace.Log` (wall-log source) is unanchored and falls in Play — still to anchor (listed in `GAME_CONTEXT.md:235`).
- Pad template `ReplicatedStorage.Assets.Pads.Pad` carries attribute `UpgradeId` (default `Rebirth`); its `PriceGui` is a SurfaceGui on `Base`.
- `rbxassetid://203785492` "Asset type does not match" on every join: not in `src/`, `Packages`, or `ServerPackages`; likely from a model already in the place (e.g. `Rig`). Studio API access is off, so ProfileStore/Cmdr DataStore warnings in Studio are expected.

## User directives (verbatim)
- "Studio work only — do NOT write or change any Luau in src/." (greybox task scope; camera task later explicitly asked for Luau)
- "Before building anything, run list_roblox_studios and confirm with me which Studio instance to edit."
- "No toolbox models (malware risk, see CLAUDE.md)." — later relaxed: "You may use the MCP server and Toolbox to what you need." (vet every insert for scripts)
- "game.Workspace.Log is the logs used for the walls. As for the fences, you may redesign or resize log to create the fences."
- "game.Workspace.BaseColored are the path for the chicken models ... It has different colors as well for variety." / "use game.Workspace.FirePart for the campfire vfx"
- "Dont create the baseplate anymore."
- "infront of the player's plots, do not make a grass anymore."
- "increase the width and height by 10% of the base. Do not make the other models larger."
- "Do take not of some game design patterns since the loop will be dependent on this as well."
- "One pad will be at the back and it will be the uograde to unlock the next section." (-> `NextSectionPad`, `UpgradeId = NextSection`, back centre, x1.4 size)
- "Conveyor belt towards the fire only."
- Everything SmoothPlastic, no textures (stated by user early in the art pass; Claude acknowledged "everything SmoothPlastic, no textures").

## Next steps
1. Ask the user the open stump question below (it was the last thing asked and is unanswered), plus whether they've playtested v43 (flip, FenceWall, pad moves).
2. If Studio is in Play, ask before stopping. Re-check whether plot 1 is still a Model `"1"` (user may have ungrouped it again); if ungrouped, regroup and diff vs plot 2.
3. Set `Players.MaxPlayers` = 6 in Studio and anchor `Workspace.Log`; save place.
4. Ask the user to run Test -> Clients and Servers with 6 players (Claude can't): each on a different plot, sign "<DisplayName>'s Camp", camera behind the camp, zoom stays 15–45.
5. Commit (only when the user asks): `CameraController.luau`, `CameraConfig.luau`, `GAME_CONTEXT.md`, and the user's `default.project.json` Lighting block; ask about `Models/*.glb` (23 MB Models dir already committed in `a6aab97`).
6. Then M2 per `GAME_CONTEXT.md:239` "M2 scope".

## Open questions
- **Stump in the starting camp?** The user's rule ("start = coop, grill, 1 table") made the stump a hidden unlock bought at `HireButcherPad`, so a new player goes coop -> grill directly. But `GAME_CONTEXT.md:42` core loop and the Decisions row at `GAME_CONTEXT.md:170` still say coop -> stump -> grill. Options: (a) chopping is butcher-only unlock (update core loop/decision), (b) stump visible from the start (move `Stump` out of `PlotUnlocks` back into each plot's `Greybox`; the butcher pad then only hires the worker). Unanswered.
- **MaxZoom 45 doesn't show neighbours** (sees ~37 studs either side; neighbour edge 63.6 studs from plot centre). M1 goal says neighbours visible at max zoom; needs MaxZoom ~80 or a smaller gap. GAME_CONTEXT says "accepted for now, retune later". The 15/25/45 numbers are the user's — ask, don't change.
- **Side walls 4.2–4.8 studs** can hide the player near the back corners with the flipped camera until occlusion fade (M9). Lower them now or wait?
- **Date inconsistency:** the newest changelog entry Claude wrote (`GAME_CONTEXT.md:283`) and the "flipped 2026-12-13" notes (`GAME_CONTEXT.md:74`, `:214`, Layout rules `:119`) are dated 2026-12-13, but this session ran 2026-12-06. Other 2026-12-13 entries came from the user/Main Guide chat. Ask the user which date is right before committing.
- Placeholder `UpgradeId = Rebirth` on `UpgradePad4` and `CoopPad`: real IDs needed when the unlock system (M4) is built; `UpgradePad4`'s purpose is undecided.
