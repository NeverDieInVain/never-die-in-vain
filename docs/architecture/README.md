# NDIV architecture — how this all works

Start here. This is a map of the codebase: what runs when, which system owns what, and the rules that keep it working. It was written 2026-11-15 from a full survey of the code. Line numbers in the pages will drift, but the names won't.

| Page | Covers |
|---|---|
| [01 Shell and sortie root](01_shell_and_sortie_root.md) | Boot path, autoloads, `main.gd` build and tick order, multiplayer model |
| [02 BETA and combat](02_beta_and_combat.md) | The swarm, the C++ extension, lasers / Fort-class / wave director, weapons → damage → gore, allies |
| [03 Player TSF and wing](03_player_tsf_and_wing.md) | `PilotMech`, `MechModel` and the TSF pipeline, cockpit and HUD, melee, wing AI |
| [04 Missions and story](04_missions_and_story.md) | Mission JSON, the story sequencer, modular sorties, radio, mission modules, cutscenes |
| [05 Lobby and meta](05_lobby_and_meta.md) | Which lobby is live, pilot records, generated pilots, chat and romance, lobby multiplayer |
| [06 World, audio, pipeline](06_world_audio_pipeline.md) | Terrain, props, weather, audio, asset and tool pipelines, folder map |
| [Xinba's mod](XINBA_MOD.md) | The built-in tech tree: switch, layout, saves, tests |
| [Net rules](NET_RULES.md) | Binding rules for RPCs and saves |
| [Script index](SCRIPT_INDEX.md) | Every script and what it says it does (generated) |
| [Newer systems](../handoff/NEWER_SYSTEMS.md) | What was added after this survey |

## The game in one minute
- Godot 4.7, GDScript, with one C++ GDExtension (`native/swarm/`) for the hot BETA loops. About 525k lines in 892 scripts (2026-12-28); the counts further down are from the survey.
- **Two halves:**
  - **The base** (lobby, between sorties). The iso base `chibi_lobby.gd`, where pilots walk, chat, prime missions and brief.
  - **The sortie.** `main.tscn` / `main.gd` builds the whole battle in code.
- **One host runs the world.** The host is authoritative for BETA, AI wingmen, the mission and rolls. Clients predict their own mech, and everything travels through `Net`. Before adding an RPC or anything a guest sends into a save, read [NET_RULES.md](NET_RULES.md); `tools/quick_check.sh` checks the main rule.
- **Systems find each other through `Game.*`.** It is a service locator set up when `main.gd` builds the sortie (`Game.swarm`, `Game.player`, `Game.props`…). About 20 systems also hold a back-reference `m` to main.
- **Content is data.** Missions (`data/missions`, `data/sorties`), zones (`data/zones`), radio lines, allies, awards and pilots are JSON. The rules for missions are in `docs/MISSION_RULES.md`.

```
menu.tscn ──► lobby (iso base, chibi_lobby.gd) ──► LoadingScreen ──► main.tscn (main.gd)
   │                ▲  Mission Board → Net.begin                        │ builds: Terrain zone, Props,
   │                │                                                   │ Swarm, LaserNet, Allies,
   └─ debug scenes ─┼──────────────────────────────────────────────────►│ PilotMech+MechModel, Wingmen,
                    │                                                   │ Weapons, Cockpit, Hud, Radio,
                    └──────────── _return_to_base (writes Pilots) ◄─────┘ Story / Training driver
```

## Rules that keep it maintainable
1. **One shared system per behaviour.** Never make per-mission copies (MISSION_RULES §6.1).
2. **Mirrored code stays in lockstep:**
   - `swarm.gd` ↔ `swarm_core.cpp`: rebuild, then run `--swarm-parity`.
   - `Terrain.height()` ↔ the height shader.
   - `PilotMech` ↔ `Wingman` movement rules.
3. **Determinism for co-op.** Seeded builds for props, sorties and pilot generation. Bump `NET_PROTOCOL` when any message changes.
4. **Names that other files use are API,** including underscore names. Each page lists the ones that matter.
5. **Every test flag** goes into `Game.automated()` and uses the test save files.

## Splitting the big files (done 2026-11-15)
The eight largest scripts (`swarm` 12.4k lines, `story` 9.3k, `main` 8.7k, `mech_model` 7.9k, `wingman` 6.7k, `lounge` 6k, `allies` 5.3k, `props` 5k) are being split. Checkpoint before the work: tag `checkpoint-pre-split-2026-11-15`, plus a full bundle in `C:\Claude Code\Backups\`.

### How: layer chains, with no behaviour change
GDScript has no partial classes. Each big file therefore becomes a chain of scripts, each one `extends` the one below:

```
lounge.gd          (the real script the scene uses; keeps class_name, _ready/_process)
  extends lounge_tests.gd
    extends lounge_hub.gd ... extends lounge_state.gd
      extends Node2D
```

- **Every declaration moves verbatim,** doc comments included. Nothing is rewritten.
- **Callers don't change.** `node.method()`, `Class.CONST`, `Class.static_fn()`, `preload("…/lounge.gd").X` and calls the C++ makes by name all still resolve, because Godot looks members up the chain. Performance is identical.
- **The parser checks it.** A lower layer can't name something in a higher layer; Godot reports that as a parse error (`not found in base self`). So a mistake fails loudly at load and can't misbehave quietly.
- **The tools:**
  - `tools/split_gd.py inspect | plan | apply <file> <plan.json>`. It parses the file, checks the plan's layer order against every name each declaration uses, verifies that every line is accounted for, and writes the files atomically.
  - The plans are kept in `tools/split_plans/<name>.json`. Re-running a plan on the original file reproduces the split exactly.
  - `tools/parse_check.gd` parse-checks a list of scripts headless (`PARSE SUMMARY ok=N fail=M`).
- **The leaf file's header lists its layers,** so you can see where everything went.

### Checks after each split
1. `split_gd.py` reports `plan OK`, and the line check passes: the sorted original lines equal the sorted lines of the new files minus the generated headers.
2. `parse_check.gd` passes on the new files plus every script that references the split file.
3. A short headless boot of the scene or a debug scene shows no new script errors.

### Result (all eight done 2026-11-15)
| File (was) | Files now | Top file | Commit | Where to look |
|---|---|---|---|---|
| `lounge.gd` (6,002) | 8 | 420 | 5c5281223 | state / ui / world / net / flow / hub / tests |
| `props.gd` (4,970) | 8 | 117 | 57f2e90c9 | state / meshes / damage / streets / scenery / buildings / treestyle |
| `story.gd` (9,282) | 13 | 2,303 | f6b570d6a | Top file = the sequencer (`setup`, `update`, `_cue`, `_enter`, `_next`); then state / core / music / route / groups / lead / follow / rescue / deaths / doctrine / endings / debug |
| `swarm.gd` (12,410) | 8 | 1,617 | 474bb549b | Top = `update`, `_behave`, `_separate` (hot); state / chunks / damage / core / api / net / debug. **Note:** `swarm_core.gd` is a GDScript layer; the C++ is `native/swarm/src/swarm_core.cpp` |
| `allies.gd` (5,251) | 7 | 345 | cebe24275 | state / audio / ballistics / mech (A-10 + walkers + shared aim helpers) / units / net |
| `wingman.gd` (6,664) | 7 | 1,199 | bdb7f8245 | Top = `update`, `_think`, the move chain, `_vertical`, `_shoot`, `_pick_target`; state / helpers / damage / tactics / guns / core |
| `mech_model.gd` (7,949) | 9 | 1,823 | 4f6dfe662 | Top = `_process`, `_motion`, `_pose`, `_pose_arms`, `_leg_ik`; state / style / meshes / fx / arms / falls / boarding / core |
| `main.gd` (8,653) | 10 | 1,386 | 0711c6d75 | Top = `_ready`, `_physics_process`, `_process`, input; state / prof / gfx / combat / cameras / debrief / core / net / debug |

**Each top file's header lists its layers.** To find a function, open the top file's header, or run `grep -n "func name" scripts/<stem>*.gd`.

**Next-biggest scripts** (left alone, each well under the old sizes): `pilot_mech` 4.6k, `evac` 4.4k, `swarm_core` 4.3k (layer), `chibi_lobby` 4.2k, `resupply` 4.0k, `seawall_site` 3.9k. The same tool can split any of them.

### Working in split files
- **Put new code where it belongs.** A function may only use what is in its own layer or below. If Godot says `Function "x()" not found in base self`, either the new code is too low or `x` is too high: move one of them. The planner (`split_gd.py plan`) shows the layer order.
- **Re-splitting.** The plans apply to the *original* single file, so they are a record, not something to re-run. To move a function later, cut and paste it between layer files.
- **Performance.** A method call looks the name up layer by layer from the top: about 1.5 ns extra per layer crossed (measured). The hot per-frame functions are kept in the top file for that reason. Benchmarks before and after (`bench_hl_bluff --cpuprof`) showed no change beyond run-to-run noise.
- **Reflection gotcha.** `get_script_constant_map()` / `get_script_method_list()` on a split script only list the top layer's own entries. Use `Script.get("NAME")` or `obj.has_method()`, which see the whole chain. `formation.gd` was the one place that needed this.
- **Build-cache gotcha.** `BuildCache` keys hash script *text* by path. `farm_items.gd` and `ground_detail.gd` list the `props_*` layer files too, so a change in any layer invalidates the cache.

**Coordinating with other sessions.** A session with uncommitted edits to the old single file, or a branch based on it, will conflict. Merge carefully, or redo the change in the right layer file.

## Known stale docs
`docs/lobby3d.md`, `docs/story/base_layout.md` and the comment in `lobby_layout.gd` still describe hub or rooms as the default lobby. The live default is the iso base (`LobbyLayout.iso()`).
