# 02 — The BETA swarm and the battlefield simulation

Scope: `swarm.gd` (class `Swarm`, reached as `Game.swarm`), the C++ extension `native/swarm/`, lasers, the Fort-class, the wave director, weapons and damage, and allies.
Line numbers are from 2026-11-15 and will drift.
Deeper docs: `docs/native_swarm.md`, `docs/beta_attention.md`, `docs/MISSION_RULES.md` §3, and the tail of `docs/perf_audit.md`.

## 1. The swarm

> **Split 2026-11-15.** `swarm.gd` is the top of a layer chain: `swarm_state`, `swarm_chunks`, `swarm_damage`, `swarm_core` (GDScript, not the C++ file of the same name), `swarm_api`, `swarm_net`, `swarm_debug`. `allies.gd` likewise has `allies_state`, `allies_audio`, `allies_ballistics`, `allies_mech`, `allies_units`, `allies_net`. "In swarm.gd" below means "in the swarm chain".

### Data layout
- **Formations.** `blobs: Array` of Dictionaries (`node pos vel rx rz engaged asleep still av nest …`). Each formation moves as one mass. It is re-grounded in `update()` only when it has moved.
- **Creatures.**
  - `creatures: Array` of Dictionaries (`kind blob off pos hp alive detached yaw id mm idx ch …`). The Dictionary is the record that other scripts read, and `id` is its index.
  - Kinds are tank, warrior (Soldier), grappler, destroyer and laser. They are listed in `KINDS`, `KINDS_MODEL`, `SIZE_K`, `K_*` and `KIND_I`.
- **Hot per-creature state lives in packed arrays indexed by `id`.**
  - The arrays are `_ki _bl _cd _nd _lod _rgx/_rgz _atk _atk_t _goal _thk _fl _gv _ga _idx _rc`, plus the MultiMesh slot caches `_mmv _xfm _cdm`.
  - `_fl` holds the flag bits `F_LATCHED F_SWING F_AIR F_WIND F_PREY F_DOWN`.
  - **Bump `soa_gen` whenever you resize, clear or append to an array that the C++ reads.**
- **Subsets.**
  - `_active`: creatures that broke off from their formation. Capped at `MAX_ACTIVE` = 320 within `ACTIVE_R` = 340 m of a pilot; the nearest first, and full, far idle ones swap with near ones (`_refresh_active`).
  - `_dormant`: creatures that are left behind.
  - `lasers` and `_lurking`: the Laser-class, and the hidden ones.
  - `_grid`: a 32 m spatial grid. Its swap-remove order matters for parity.
  - `latched`: creatures clinging to a slot.
- **Targets.** These are the pilots plus the allied units that are in contact. `_cache_targets` flattens them into `_tpx _tpz _tw _twd _tm _tpil _tslot _tlk` every tick.

### The tick (`update`, called from `main.gd` as `swarm.update(dt, _swarm_targets())`)
1. **Queues.** `_die_q_tick _tumble _rebucket _bury_tick _sink_tick`.
2. **Formations.** Engage test (`ENGAGE_R`), move, re-ground, then dust, facing and repin.
3. **Slow cadence work.**
   - Every 0.2 s, activation: `_activate`, `_activate_destroyers` (its scan runs on `WorkerThreadPool`), `_activate_dormant` and `_activate_forget`.
   - `_line_watch` wakes and sleeps the broad-front sections.
   - Every 0.25 s: `_attend` (the attention budget) and `_shield_pass`.
   - `_assign_slots` gives out the Grappler attack slots.
4. **Per-creature step.** This is native (`_nx.begin_tick(); _nx.step(dt)`) or the GDScript loop over `_active`. The loop thinks less often with distance (every 1, 3 or 6 ticks), glides between thinks, and calls `_behave`.
5. **Separation** (`_separate` / `_nx.separate`). Only Grapplers near their prey, active Destroyers and shields take part.
6. **Animation and checks.** `_anim_step` every 0.1 s, then `stall_watch.tick`.
7. **Last.** `_laser_anim`, then the seawall passes (`SeawallSite.swarm_pass` / `wall_pass`).

### C++ versus GDScript
- **`SwarmCore`** (`swarm_core.cpp`) runs `update()`'s loop, `_behave`, separation, `trace` / `trace_mass`, and the seawall `wall_pass`.
  - It reads the Dictionaries and packed arrays in place and copies nothing.
  - Constants are read once at bind, through `_native_params()` and `_native_trace_params()`. **Changing a number needs no rebuild; changing logic does.**
  - Rare branches call back into GDScript by name: `_g_bleed _do_swing _down_step _fly _tank_coiled _nx_* _contact _under_foot _d_wind _place _gput _gdel _trace_think _dlog_charge _nx_shield`, plus `_d_top`. **Never rename these.**
- **The other native classes.**
  - `FortTrace`: the round test against the Fort-class.
  - `TracerCore`: flies every round, and hands any round that hits or might hit back to `Weapons._tracer_step`.
  - `LaserSight`: the trace for `LaserNet`'s ceiling.
  - `WingGrid`: the wing's 150 m BETA grid.
- **Still in GDScript:** setup and spawning, activation, `_attend`, `_rejoin`, `_anim_step`, the network, the wave and story hooks, and the tunnel swarm.
- **Switches.**
  - `--swarm=gd|cpp` chooses the swarm step. The default is cpp; if the dll is missing, it falls back to GDScript. `Swarm.native_on` reports which one is running.
  - `--trace=gd --fort-trace=gd --tracers=gd --laser-sight=gd --wing-pick=gd --wall-gd` do the same for the other native classes.
- **Parity tests.**
  - `--swarm-parity` runs a shadow C++ think, restores the state, runs the GDScript think, and compares every slot.
  - The others are `--trace-parity`, `--fort-trace-parity`, `--tracer-parity`, `--laser-sight-parity` and `--wing-pick-parity`.
  - `tools/qa_sweep.py --only parity_` runs them all.
- **Contract:** the C++ and GDScript must give the same answers to the bit. Same float rounding, `int()` truncation, RNG drawn at the same points, MSVC `/fp:precise`.
- **Build:** run `tools/build_native.sh` with Godot closed. The dlls are committed.

### Rendering
- Creatures of one kind are drawn in 700 m chunk cells, one MultiMesh per cell, each with a near node and a low node. The shader animates them from VAT packs (`vat.gd`, `beta_meshes.gd`).
- A creature that leaves its cell migrates to the right chunk (`_migrate`). The last instance in the old chunk fills the gap.
- Corpses get their own chunks for each variant.
- **Never read a MultiMesh slot back.** It stalls the render thread; use the `_xfm` / `_cdm` caches instead.
- The Destroyer, Fort-class, Heavy Laser-class and Alpha tank are standalone skinned or VAT nodes.

### How the BETA pick targets (the attention budget)
- **Default behaviour.** A creature with no claim keeps with its herd (`_herd_move`). Far stragglers rejoin the mass (`_rejoin`).
- **Claims.** `_attend` runs every 0.25 s.
  - Each pilot gets a cap for each kind, set by exposure tier (`ATTN_CAP`, `_attn_tier`: EXPOSED / GROUND / LOW / FAST / HIGH).
  - A creature is assigned only if its kind can reach the pilot's height (`ATTN_REACH`).
  - The nearest unclaimed creature is picked. Claims are sticky and are lost at `ATTN_LOSE_R`.
- **Allied units have no budget:** any creature may take them (slot ≥ `Allies.SLOT_BASE` = 100).
- **Claimants hunt "keen":** they rush, flank from every side (`_attn_flank`) and take Grappler slots.
- **Overrides:** Laser-class follow their group, story prey uses `story_prey` / `F_PREY`, and shields make Grapplers and Destroyers guard a Laser group.

## 2. Lasers, Fort-class and the wave director
- **Laser-class are ordinary swarm creatures.**
  - `laser_net.gd` (`LaserNet`) owns their fire. It traces the sight line over the heightmap, Earth curvature and BETA bodies to make the displayed ceiling and the burn ceiling.
  - Its entry points are `ceiling_at`, `update_player`, `fire_at_wingman`, `intercept` and `beam`.
  - `_sites_pk` is re-packed in `Swarm._place`: **any new writer of `sites` must re-pack it.**
- **The big creatures are standalone, not swarm members.**
  - `heavy_laser.gd`, `fort_class.gd` and `alpha_tank.gd`.
  - Rounds hit them through `Weapons._tracer_step` → `FortClass.trace_all` → `hit`.
- **`wave_director.gd`** (`WaveDirector`, RefCounted, host only) is created and ticked by `story_sortie.gd`.
  - `SortieGen._director_compile` builds a fixed pool of sleeping formations parked far out.
  - A beat's `"director": push|kill|hold` and the pace of the grade decide delay, gap, count, a cap, and the destination. Waves arrive from over the horizon, and spent waves are revived.
  - Audits print `DESTROYER CAP`, `HOLD AUDIT` and `RELIEF AUDIT`.
- **`kill_pressure.gd`** adds pressure during a Laser kill grind. `Story.kp` owns it.
- **`stall_watch.gd`** is the stuck-BETA watchdog (`--stall-watch`, `--stall-budget`).
- **The rules for any wave work are in MISSION_RULES §3:** Destroyer walls are rare set pieces, attention is spread out, arrivals must be telegraphed, change the mix rather than just the numbers, and the stall watch must be clean.

## 3. Weapons → hits → damage → gore
1. **Spawning a round.** `Weapons._shoot` (and `wingman_fire`, `ai_fire`, `remote_shot`, allies, `A10Guns`) call `_spawn`, which adds a round Dictionary to `_tracers`.
2. **Moving rounds.** `_move_tracers` (or `_move_tracers_nx` with TracerCore) flies them. Only rounds that hit or might hit are handed to `_tracer_step`, which checks in turn:
   - world tests (rock, buildings, trees, props);
   - `swarm.trace` / `trace_mass`;
   - `FortClass.trace_all`.
   It sets `swarm.hit_cause` and `swarm.round_ctx` first.
3. **`swarm.hit(c, dmg, dir, by, at)` is the damage authority.**
   - It handles weak points, the Destroyer's armour zones (`d_damage`, `d_zone`, `frontal`, `_armour`), reactions, claws and guard, wounds, and finally `_die`.
   - Area damage goes through `splash_hit`, `mass_strike` / `_mass_round` / `_mass_burst`, `blast_kill`, `vaporise` and `vaporise_groups`.
4. **`_die`** credits `Game.add_stat(by, "kills")` (host only), builds the corpse (tumble, bury, sink), and calls `Game.gore.*`. Gore is local cosmetics only: pooled, on a budget, never networked. `mute_kills` silences bulk kills.
5. **Network.**
   - The host is authoritative. Clients send hits (`remote_*`, `predict_hit`), and the host sends snapshots (`snapshot_packets` / `apply_snapshot`).
   - The swarm's signals are `killed`, `player_hit` and `latched_changed`. `main.gd` routes slots ≥ 100 to `Allies.on_swarm_hit` / `on_swarm_latched`.

## 4. Allies (`allies.gd`, class `Allies`)
- **Registry.** `register(unit)` gives each unit a slot of 100 or more. Any duck-typed object with `slot pos sim_pos vel agl alive` and `ally_hit()` qualifies. The inner classes are `Unit`, `Kit` and `Ring`, and `Defences` registers its `DefUnit`s the same way.
- **What the swarm sees.** `main._swarm_targets()` is the pilots plus `allies.swarm_targets(out)`. That list holds only units in contact: within 700 m of a formation edge, with clingers on, or attacked in the last 4 s.
- **Damage back.** The swarm's `player_hit` → `Allies.on_swarm_hit` → `Unit.ally_hit` → `_hurt` → `_destroy` / `_wreck`.
- **Unit types** are defined in `data/allies.json`: mbt, eng, ifv, jeep, truck, bus, mlrs, a6 walker, a10 mech, howitzer, spg and civilian cars.
- **Brains** run on the host at 5 Hz.
  - `_think` / `_scan` / `_target_for` read a per-tick BETA cache. `_drive` moves the unit. `_aim_guns`, `_weapons`, `_fire` and `_round` shoot.
  - Direct fire goes through `Weapons._spawn`. Shells go through `_launch` → `_projectiles` → `_impact`.
  - The A-10 mech has its own block (`_mech_*`).
- **Orders API:** `spawn_group spawn_mission order drive halt retire kill_group rearm group_state`.
- **Multiplayer.** The host runs every brain and sends state at 5 Hz (11 bytes per unit) plus batched events. Clients dead-reckon the units.
- **Related scripts.**
  - `bombing.gd`: the finale carpet. Every machine drops the same bombs.
  - `bombardment.gd`: the battleship salvos.
  - `infantry.gd`: friendly infantry.
  - `army_net.gd`: radio ambience.
  - `tunnel_swarm.gd`: the tunnel BETA, still GDScript.

## 5. Data
- `data/allies.json`.
- `data/missions/*.json`: formations, defences, allies and params.
- `data/sorties/*`: beats, zones and strains, compiled by SortieGen.
- `data/debug_scenes*.json`.
- Most swarm tuning (`KINDS`, `ATTN_CAP`, `FORMATIONS`, `SHIELD_*`) is constants in `swarm.gd`, not JSON.

## 6. Gotchas
- **A mirrored function lives in two places,** `swarm.gd` and `swarm_core.cpp`. After changing one, rebuild and run `--swarm-parity` plus the `parity_` QA group.
- **Bump `soa_gen` on array changes.** Keep the grid's swap-remove order and the RNG draw points as they are.
- **Default arguments draw RNG.** A GDScript default argument that calls `randf_range` draws on every call, and the C++ reproduces that draw.
- **Round Dictionaries are stale while a round is flying** (TracerCore holds pos/vel/life/age). Never read `t["pos"]` of a flying round.
- **MultiMesh slots move on migration.** Always go through `_migrate`, `_chunk_out` or `_place`.
- **The seawall pass is not a parity port.** A wall change means editing both `seawall_site.gd` and `wall_pass.cpp`.
- **Keep the step port-ready:** no new per-tick Dictionary lookups or allocations in `_behave`, `_separate` or the trace walks.
