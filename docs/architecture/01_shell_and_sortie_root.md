# 01 — App shell, boot path, main.gd and multiplayer

Line numbers are from 2026-11-15.
Deeper docs: `docs/dev_flags.md`, `docs/multiplayer.md`, and the header of `net.gd`.

## 1. Boot path

### Launch
- `project.godot` sets the main scene to `menu.tscn`.
- Autoloads, in order: `Crash`, `Terrain`, `Game`, `Net`, `Pilots`.
- `Game._ready`:
  - sets up the render thread and the key bindings;
  - mutes the audio and stops taking focus for helper/test runs (`Game.background_window()`);
  - installs the always-on tools `DevFlags`, `EventLog`, `BugNote` (Delete key), `MatScan` and `FrameLog`.

### Menu (`menu.gd`)
- Calls `Net.leave()` and reads the command line.
- **Any user args in solo mode skip the UI and go straight into a sortie.** That is how `-- --auto=… --shots=…` test runs work. A static `_args_launched` stops it looping.
- CAMPAIGN and SORTIES → `LobbyLayout.scene()`, which is the iso base by default, on the campaign's or the sorties' side of the saves (see `05_lobby_and_meta.md` 2). PILOTS → `pilots_page.gd`.
- DEBUG SCENES → `DebugScenes.select(id)` → `main.tscn`.
- Host / join → `Net.host` / `Net.join`.

### Lobby to sortie
1. The mission is picked on the Mission Board (`mission_board.gd`), which sets `Game.mission_id`. The host decides in multiplayer.
2. The host calls `Net.begin(group)`. `Net.start_mission` fires on every machine in the group.
3. The lobby's `_launch` runs → `LoadingScreen.go(tree, "res://main.tscn", title)`.
4. A client whose host isn't in the group gets `Net.begin_local()`, a hostless sortie on its own machine.

### Back to base
- `main._return_to_base` writes the pilot record: `Pilots.finish_mission`, `SortiesFlown`, `PilotGen`, `Romance` and `CharMemory`.
- It then changes scene to `Game.lobby_scene`.
- **Exceptions:** debug flights and debug scenes write nothing, and a story flown as a premade persona leaves the record alone.

## 2. Autoloads

| Autoload | What it owns |
|---|---|
| `Crash` | Error log ring, session lock files (they detect a crash), F8 bug reports, secret scrubbing (`add_secret`). Writes to `user://crash`. |
| `Terrain` | The heightmap and zone data, plus the ground queries. See `06`. |
| `Game` | The per-run service locator (below), the floating origin, sortie state, and the graphics and settings system (`GFX`, presets, `user://settings.cfg`). |
| `Net` | Role (solo / host / client), `my_slot`, `roster`, lobby and sortie groups, and every RPC. `Hosting` is its child (UPnP, DuckDNS, LAN). |
| `Pilots` | Saves in `user://pilot.json` (and `pilot_2` to `pilot_4`), `account.json`, `server.json` and the campaign's two, plus the prologue stand-in and story progress. See `05`. |

**The `Game.*` service locator.** `main.gd` sets these during the build, so other systems can find each other without node paths:
`player lasers wing[] radio swarm allies props weapons sword gore bombing defences last_resort chaff sfx boom laser_audio gun_audio zoom sys_voice`

**Floating origin.**
- `Game.recenter(focus)` snaps `Game.origin` once the focus is more than 1 km away. It moves `world_root` to `-origin`, updates the shader global `origin_xz`, and emits `origin_shifted`.
- Game logic always uses world coordinates. `Game.to_render(p)` converts a world position for drawing.

## 3. main.gd: the sortie root

- `main.tscn` is one `Node` with `main.gd` attached (it has no class_name). Everything else is built in code.
- About 20 subsystems get `setup(main)`, keep it as `m`, and read main's members directly (`m.player`, `m.mission_t`, `m.hud`, `m.radio`…).
  - **To find where a system is created, grep for its `setup(self)` call in `_ready`.**
- Other scripts reach main through `get_tree().current_scene`.
  - `BugNote`, `EventLog` and `DevFlags` read fields such as `mission_t`, `player` and `radio` by name, so those field names are effectively an API.

### Build order in `_ready`
`_ready` is a coroutine, with `await LoadingScreen.step()` between stages. Processing and multiplayer polling are paused until the build ends.

1. Parse the arguments (`_parse_args`).
2. Load the mission data: `SortieGen.load_mission(Game.mission_id)`. A debug scene can swap it.
3. `Terrain.set_zone`.
4. Build the world viewport `world_vp`, a low-res SubViewport (854×480) that the cockpit and HUD upscale. Then `terrain_view` and `world_root`.
5. Under `world_root`: Props, Gore, SlideMarks, Bombing, `Swarm` (`authority = Net.is_host()`), LaserNet, Allies, and Defences if the mission has them.
6. The player: `player = PilotMech.new()` and `player_model = MechModel`.
7. The other slots: a `RemotePilot` for each human, and on the host a `Wingman` for each AI slot (`add_wingman` / `make_wingman`).
8. Audio and weapons: Sfx, ExplosionAudio, LaserAudio, GunAudio, Chaff, Weapons.
9. First person and cameras: FpArms, SwordCqb, ShieldBlock, the sensor and chase cameras, Weather, MissionStyle, SkyStyle, the sensor sub-viewports, Cockpit.
10. Extras: SpeedFx, BetaFootfalls, Radio, CockpitAudio, music.
11. UI CanvasLayer: Hud and its children, RadioWheel, PauseMenu, Spectate, FreeCam, WatchFeed.
12. Event helpers: LastResort, BreachScene, FlightRecorder, HatchCam, CockpitDeath.
13. **Exactly one mission driver, chosen in this order:**
    - `Training` if `Training.is_sim`;
    - else `Operation` if the JSON has an `operation` block;
    - else `Story` if it has a `story` block.
    Then Embark, PadService, WeaponsOrder, Misconduct and `DebugScenes.attach`.

### `_physics_process` (60 Hz)
**This order matters. Systems read each other's state from the previous tick.**

1. `mission_t`, input (real keys or a test `_autopilot`), `formation.update`.
2. `player.step(dt)`, then `sword.update` and `shield.update`.
3. Prop collisions and BETA bodies.
4. `lasers.update_player`.
5. For each `Wingman`: `update(dt, lead, lasers)`. Then on the host: `pairs.tick`, `PodCarry`, `WingWatch`, `GroundRide`.
6. `swarm.update(dt, _swarm_targets())`, then `allies.update`, `defences.tick`, `_net_send`.
7. `weapons.update`, `Game.recenter(player.pos)`.
8. The mission driver's update (`training` / `story` / `showcase` / `_mission` + `operation`).
9. `radio.update`, `OrderPace`, `flight_recorder`, the results countdown.

Every stage is wrapped in `_prof("name", t0)` for `--prof`.

### `_process` (each rendered frame)
1. The spectate view and `cockpit.update`.
2. `terrain_view.follow`.
3. **Copy the sim state onto `player_model`** (pose, damage, stance…), placed from `player.render_origin()`.
4. The cameras.
5. `_shots()`, the screenshot and quit scheduler for tests.

### Test flags
- `Game.automated()` is true for any `--auto`, `--quit`, `--shots` or `--*-test` flag. It means never capture the mouse and use the `test_*` save files.
- **If you add an automated flag, add it to `automated()` in game.gd.**
- The test harness scripts are in `tools/*.sh`.

## 4. Multiplayer model
- **Authority.** The host runs the swarm, the AI wingmen, the mission driver, the results and every roll. Clients predict their own mech.
- **Slots.** A solo player flies slot 04. Humans fill 04, 03, 02, then 01. Empty slots are AI.
- **Transport.** All RPCs are in `net.gd` and every send goes through `Net._send()`, which lets `--netsim` and `--netstats` see the traffic. The channels:

  | Traffic | Rate and delivery |
  |---|---|
  | Pilot states | 30 Hz, unreliable |
  | BETA snapshots (host → each client) | 20 Hz, quantised |
  | Events | Reliable, one batch per frame |
  | Allies | About 5 Hz |
  | Lounge state | Its own channel |

- **Clients send hit and splash requests,** and the host applies them. Prop breaks are predicted locally and reconciled by the host.
- **`NET_PROTOCOL`** (net.gd) must be bumped whenever any message changes. A join requires matching version, protocol and lobby type.
- **Spectating** reuses the existing state packets. **Mission Watch** sends about 200 bytes at 2 Hz to lounge terminals.

## 5. Gotchas
- **Never reorder the `_physics_process` stages casually.**
- **Anything in render space must handle `origin_shifted`.** Cameras and render-space nodes live under `world_vp`.
- **Check `Net.is_host()` before host-only logic.** Many systems branch on it.
- **Outside scripts call main's "private" functions,** so their names are API. For example: `_toggle_chase` (22 callers), `_sync_views` (18), `_wingman` (16), `_on_player_hit` (11), `_prof`, `_obstacle_top`, `_return_to_base`, `_results_rows`, `_auto_jet_hop` (called by story.gd in real play).
