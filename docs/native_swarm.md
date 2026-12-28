# The native swarm (C++): the host's BETA step as a GDExtension

The Developer approved this on 2026-10-25. The goal is frame rate on weak PCs: in GDScript each BETA near a pilot
cost about 20 us a tick to step, so 200+ of them near the player cost 4-5 ms a frame. The surface swarm's hot
per-creature step now also exists in C++ (`native/swarm`, the `SwarmCore` class), behind a switch, and gives the
same results as the GDScript step, bit for bit.

## What is in C++ (the line)

Profiled first (`--prof`, `--cpuprof`): the per-tick cost is the loop over the active individuals (`update()`)
with `_behave` in it, then the separation (`_separate`). Everything else is either per-pass (every 0.2-0.25 s:
activation, the attention budget), per-event, or for the clients.

| In C++ (`native/swarm/src/swarm_core.cpp`) | Stays in GDScript (`scripts/swarm.gd`) |
|---|---|
| `update()`'s loop over the active list: the think-rate LOD (`every`), the glide, the step's rewind | setup, spawning, the formations, chunks and MultiMesh building |
| `_behave`: targeting (the attention budget's claims, far units, story prey), herd keeping (`_herd_move`, the creep), the Destroyer-class's charge (`_charge`, its stride `_d_gait`, the vanguard, the block-swing), the Tank-class's hunt and its leap roll, the Soldier / Grappler hunt (slots, the guard, the parry, `G_SLOT_SETTLE`), the Laser-class following (`_laser_follow`), `_role_aim`, `_hanging`, `_attn_flank`, the Grappler's turn signal (`_g_turn`), `_set_lift` | activation (`_activate*`, the dormant wake / forget passes), `_rejoin`, `_rest_pose`, the attention budget's pass (`_attend`, 4 times a second) |
| moving it: the ground height (`Terrain.height` / `Terrain.micro`, inlined, through the movement provider), the MultiMesh write, the grid's cell test | the rare branches, called back from C++ (below) |
| the separation pass (`_separate`, `_sep_pair`, `_d_contact`: the Destroyer-class bodies and anchors, the slots' shuffle, the Tank-class spread) and its `_place(c, false)` in the chunk | the slots' assignment (`_assign_slots`, 4 times a second), `_sep_lists`, `_d_anchor_list` |
| | `_anim_step` (every 0.1 s, and the clients'), `fell_trees`, the wave / director / story hooks, the network (snapshots, puppets), the stall watch, debug and the logs |

**The rare branches are GDScript's own functions, called from C++** (both steps call the same code for them):
`_g_bleed`, `_do_swing`, `_down_step`, `_fly`, `_tank_coiled` (a Tank-class coiled), `_nx_wind` (the leap's
wind-up), `_nx_bite`, `_nx_g_attack` (a Grappler's swing or dash, called only when one could start), `_contact`
(a small one in reach of a machine), `_nx_d_hit` (a Destroyer-class's body meeting its prey), `_under_foot`, `_d_wind`,
`_place` (a creature leaving its chunk), `_gput` / `_gdel` (a grid cell change), `_trace_think` and `_dlog_charge`
(debug), and `_nx_shield` (2026-10-26: THE SHIELDS, a Laser-class group's Grappler-class bodyguards and Destroyer-class
wall on their posts, `c["sp"]`; the posts themselves come from `_shield_pass`, GDScript, 4 times a second;
docs/laserjagd_v2.md "THE KILL PRESSURE"). The shields also always take part in the separation, wherever their pilot
is, and `SEP_NEAR` (the Grapplers' reach into it) is 900 m since 2026-10-26 (was 160: the trailers' herds clipped):
both are the same test on both sides, the constant read at bind. `_d_top` is asked once per creature (a pure function of its id).

**State.** Nothing is copied. Since THE BETA STORE (2026-12-07, below) a BETA's hot fields are per-id packed arrays
on Swarm, and the creature Dictionary keeps only its id and rare state; the C++ reads the rest through the Dictionary
API. The struct-of-arrays (`_fl`, `_nd`, `_lod`, `_cd`, `_goal`, `_thk`, `_gv`,
`_ga`, the target cache, the terrain's arrays ...) are read and written through their buffers in place: fetched
once a tick (`begin_tick`) and again after any call back into GDScript that might resize one. GDScript holds the
only reference to each, so nothing is copied on write; `check_arrays()` (every 120 ticks) reports one that was
copied under the step anyway (`SWARM NATIVE: the array _x was copied ...`).

**The constants** are read from swarm.gd once, at bind (`_native_params()`): tuning a number in swarm.gd needs no
rebuild. Changing the *logic* of a mirrored function does (below).

**The tunnels.** The tunnel swarm (`scripts/tunnel_swarm.gd`, `tunnel_nav.gd`) stays GDScript while its design
changes. The C++ step asks a movement provider (`native/swarm/src/movement.h`: the ground under a creature and its
up vector) instead of the heightmap directly; the surface's is the heightmap (`HeightfieldMover`). The tunnels
plug in later as their own per-creature data plus a provider of their own (the floor of the level it's on, or the
wall / ceiling it clings to, and that surface's normal).

**Multiplayer.** Only the host steps the swarm; the clients draw puppets from snapshots, as before. Nothing new
goes on the wire: NET_PROTOCOL is unchanged. A client never loads the C++ step.

## The trace (2026-11-04)

Weapons' rounds in flight (20-60 at once, each traced every tick) go through `Swarm.trace` (the 32 m grid walk:
`_trace_cell`, `_trace_one`, `_d_enter`) and, low down, `_trace_mass` (the tall kinds still in their formation's mass).
Both walks are in C++ too (`SwarmCore.trace` / `trace_mass`, bound with `trace_bind(_native_trace_params())`): the same
tests, in the same order, with the same float types, so the same creature is hit at the same point. The GDScript still
works out the segment (`b - a`, its length and direction) and, for the mass, the candidate formations (`_mass_cands`:
the coarse grid, remade every 30 frames); `_mass_index` (a formation's index not finished yet) and `Terrain.height`
(a mass creature's "pos" set where it's drawn) are called back. It runs with the native step (`native_on`); `--trace=gd`
keeps the GDScript's walk (and `--swarm=gd` everything). **`--trace-parity`**: every call runs both and compares the
creature hit and how far along, exactly: `TRACE PARITY PASS / FAIL` at the end.

**The Fort-class's round test (2026-11-05)** is in the same dll as its own class, `FortTrace` (src/fort_trace.cpp):
`FortClass.trace_all`'s world-space skip and `trace()`'s leg / knee / hide tests, on the caches the GDScript keeps
(`_tr_xi`, `_tr_kf`, `_tr_lr`); Geometry3D's three functions are the engine's code copied. On whenever the swarm mode
is `cpp` and the class exists; `--fort-trace=gd` (or `--swarm=gd`) the GDScript's. `--fort-trace-parity` runs both on
every call (`--fort-trace-fuzz=N`: N random segments a frame round the Fort-class): `FORT TRACE PARITY PASS / FAIL`.

**The tracers' pass (2026-11-05)**, `TracerCore` (src/tracer_core.cpp): Weapons._move_tracers' rounds, one call a tick,
flying every round that only flies and handing the first that hits or might hit back to `Weapons._tracer_step` (then
`resume`); needs the native trace (`Swarm._nx_tr`). `--tracers=gd` (or `--swarm=gd`) the GDScript loop;
`--tracer-parity` the GDScript loop with the pass predicting every round (`TRACER PARITY PASS / FAIL`);
`--tracer-stats` the hand-over reasons. docs/perf_audit.md "The tracers' pass in C++".

**The Laser-class and the ordnance (2026-12-24)**, `LaserSight.ic_*` (src/laser_sight.cpp): which charged Laser-class burns a shell, rocket or
container (`LaserNet.intercept`): the nearest ones, their rest, busy, asleep, the sight line and the BETA in the way. The host's only (it reads
the host's grid); a guest, `--intercept=gd`, or a dll without `ic_bind`: the script's `_pick_gd`. The swarm's arrays are read afresh each pick;
rests and busy marks are told as they change. The chaff stays in the script. `--intercept-parity`: both, compared. Check:
`tools/laser_ordnance_test.tscn` (6,000 shells, 128 Laser-class: the same one and the same reasons; ~22 us a shell against ~160).

**The Laser-class's sight (2026-11-05)**, `LaserSight` (src/laser_sight.cpp): `LaserNet.ceiling_from`'s sight-line trace
(TRACE_N samples over `_cover` / `Terrain.heights`, the Earth's bulge, the eye's and target's own ground, the envelope,
the range fade) and `near_d`. `_ceiling` (behind `feet_both` / `feet_ceiling` / `feet_burn` / `ceiling_at`: the player's
ceiling, the wing's every 0.25 s, the HUD's) asks for every site at once (`ceil_all`, the sites packed in `_sites_pk`,
rebuilt in `_place`); `site_ceiling` / `site_burn` (`shooter_at`'s loop, the holo, the shells) one at a time
(`ceil_one`). Not `Terrain.height`: the trace reads the bilinear height field itself, as the GDScript does. The chaff
(`Game.chaff.blocks`, a pure query) is applied in GDScript after the trace; which ceiling is which, the confirmed
groups, the floor, `masked_line` and every firing decision stay GDScript. Everything passed per call (the height
field, max_range / earth_k / far_from / far_elev / near_skim_r): nothing to go stale. `--laser-sight=gd` (or
`--swarm=gd`) the GDScript's (`_ceiling_from_gd`, `_near_d_gd`: the old bodies); `--laser-sight-parity` both on every
call, compared bit for bit (`LASER SIGHT PARITY PASS / FAIL`). Works on any machine (no swarm state): clients too.

**The wing's BETA grid (2026-11-05)**, `WingGrid` (src/wing_grid.cpp): `Wingman._pg_fresh`'s rebuild and `_pg_near` /
`_pg_nearest` (the target pick's pool, the think's scan, the herd / crowd counts, formation.gd, story.gd, main.gd).
A mirror of the GDScript grid (150 m cells, rebuilt every 15 ticks, the same membership and walk order), NOT the
swarm's own 32 m grid: that one is live and keeps its cells in swap-remove order, so the pool, its PICK_CAP sample
(a randf draw on the pool's order) and the ties between equal scores would all differ (docs/perf_audit.md). The
scoring, the screen, the sight traces and the pick stay GDScript, on the same pool. `--wing-pick=gd` (or
`--swarm=gd`) the GDScript grid; `--wing-pick-parity` both grids, every query compared creature for creature in order
(`WING PICK PARITY PASS / FAIL`, printed by main.gd at exit).

**Refetching the buffers.** After a call back into GDScript the step used to fetch every array's buffer again
(~37 property reads). Now `Swarm.soa_gen` counts the reallocations (`_soa_add`, `_cache_targets`, `_attend`'s `_ag`):
the step fetches again only if it moved. A new resize / clear / append of an array the core reads must bump it.

**`--prof`**: `SWARM NATIVE PROF per tick` (with `SWARM per tick`): the step's calls back by name, the refetches, the
pilots' property reads, `behave` and `begin_tick`, each ms per tick (calls, us each).

## THE SEAWALL's pass (2026-11-12)

`SeawallSite.swarm_pass` (every BETA against the wall every tick: the skip, the segment lookup, the faces, the pour, the
Destroyer-class's ram and headbutt, and the Tank-class climbing it, on the walkway and leaping off it) is in C++ too:
`SwarmCore.wall_pass` (native/swarm/src/wall_pass.cpp), bound once with `wall_bind(site, SeawallSite._nw_params())`.
`SeawallSite.wall_pass` picks it when the native step runs (`--wall-gd`: the GDScript pass for an A/B); the first tick
logs `SEAWALL PASS: native (C++)` or `GDScript`. Unlike the step it is **not a parity port** (the Vector2 math in
doubles): the two share the creature state (the same Dictionary keys, so either can take over a creature mid-climb) and
the rare things (`_nw_first`, `_nw_climb`, `_nw_wreck`, `_nw_maul`, `_tank_landed`, `_nw_ram`, `_nw_butt`, the swarm's
`_end_wind` / `release_climber`); only the skip, the pressed-to-a-face and the segment caches live in C++, by creature
id. An edit to the wall's behaviour is an edit to both files (seawall_site.gd says which functions).

## THE BETA STORE (2026-12-07)

The plan and each stage's "As built" note: docs/beta_store_plan.md. In short:

- **A BETA is its id** (`creatures.size()` at birth, stable for its life, never reused, so no generation counter).
  Its hot fields live in per-id packed arrays on Swarm (swarm_state.gd), grown in `_soa_add` beside the older ones:
  `_pos`, `_alive`, `_yaw`, `_hp`, `_det`, `_off`, kind (`_ki`), formation (`_bl`), the draw slot (`_mmv`, `_idx`,
  `_ffv`, `_fi`, `_ph`), its chunk (`_chv`), `_v` / `_vhas`, `_gz`, `_lift`, and the stage-2b keys (the plan says
  which). The C++ reads them through their buffers (`soa_gen` bumps when one reallocates).
- **The record** (`creatures[id]`) is `{yj, id, _b: true}` plus the rare / structured state that stays there as the
  plan's side table (a swing, a Destroyer-class's charge, a grapple, the wall climb, story tags: the list is in the plan).
- **Outside the swarm's own files a record is read and written only through the static accessors**
  `Swarm.bpos / set_bpos`, `balive`, `byaw`, `bhp`, `bdet`, `bkind`, `bblob`, `boff`, `bmm`, `bidx`, `bph_or`, `bch`,
  `bv`, `bgz`, `blift` ... (+ `set_` / `_or` forms). A real record (`"_b"`) goes to the arrays; a look-alike target
  (a Fort-class's knee, a Heavy Laser's eye, a wood target) keeps its own keys and works through the same calls.
  `Swarm._cur` is the live swarm for bulk reads (`Swarm._cur._pos[id]`). **In a per-BETA loop over real records**
  (`_active`, a formation's creatures, a chunk's list) read the arrays by id, not the accessors: an accessor call is
  ~5x the old Dictionary read (2,600 a tick at THE SEAWALL's breach cost ~0.5 ms until the hot loops read directly,
  2026-12-08, docs/perf_audit.md "THE BETA STORE"); never hold a local copy of an array in a loop that writes it
  (copy on write). Writing `c["pos"] = ...` on a real record
  would shadow the store: `--store-check` scans for a record that grew a moved key back (PASS / FAIL at the end).
- **New C++ passes over the store (stage 3):** `TracerCore`'s building test (the rounds' pass, weapons.gd);
  `AreaScan` (native/swarm/src/area_scan.cpp, GDScript face `Scan` in scripts/area_scan.gd: the missions', the wall's
  and the evacuation's questions about the BETA, host only); WINGPICK (`WingGrid.pick_*` and `AllyPick`, wing_pick.cpp:
  the wing's and the allied units' target walks); `SwarmCore.sturdy_apply` (the building push, stage 2).
  The GDScript walks they replaced stay only where something still runs them: a client (`Scan.on()` is false there),
  `--swarm=gd`, `--wing-pick=gd`, and a wingman kept on a look-alike target.
- **Kept checks:** `--swarm-parity`, `--tracer-parity` (a run of its own), `--sturdy-parity` (a run of its own),
  `--wing-pick-parity`, `--store-check`. The port's own A/B and parity flags were deleted at stage 5 once proven.
  (`--sturdy-parity` and `--sturdy-gd` run the unsplit building push: the split one is checked by `--swarm-thread-verify`.)
- **Stage 4 (DrawFill)** was measured and not built: the per-slot MultiMesh writes cost about 0.1 ms a tick at 235
  fighting in the export (the plan has the numbers and what to watch if it is ever built).

## THE GAME ACROSS CORES, stage 1 (2026-12-08)

The plan, what was measured and what was left unbuilt: docs/multicore_plan.md. What is in the code:

- **The building push is split over threads** (`SwarmCore.sturdy_push_mt`: `sturdy_hits` + `sturdy_apply` in one; on by
  default with the native step). The sturdy cells are cut into small ranges; the swarm's own few threads (`mp_*` in
  swarm_core.cpp, half the logical cores at most 6, none on a PC with under 6) and the calling thread take them one at a
  time until none is left, so the pass never waits for a thread to wake. The threads sleep between passes.
- **The step can be split the same way** (`SwarmCore.step_mt`, `--mt-step`). Off by default: it measured a loss (the plan
  has the numbers). With it on, a BETA whose step would call into GDScript (a bite, a swing, a leap, a contact, a bleed)
  is put back as it was and stepped on the main thread after the join; the others read the targets from a snapshot
  (`Swarm._tagl` / `_tpy` / `_tst`, filled in `_cache_targets`) and draw their own random numbers (by id and tick), so
  the split step is not the unsplit one tick for tick: it is the same whatever the split.
- **The rule for a worker** (swarm_core.cpp "THE GAME ACROSS CORES"): it writes only its own BETA's slots in the arrays;
  it never calls GDScript, never touches a MultiMesh, never writes a creature's Dictionary. `_gput` / `_gdel` / `_place`,
  the MultiMesh writes (with `_xfm` / `_cdm`) and the Dictionary writes are queued (`q_gput`, `q_place`, `q_xf`, `q_cd`,
  `dset` / `derase`) and replayed on the main thread in the pass's order. The same functions make the call directly on the
  main thread: `step()` and `sturdy_apply()` go through them too (`step_one`, `st_apply_one`), unchanged in what they do.
- **A worker must also keep off what every thread shares by count:** a Dictionary read copies its key (a count on the
  key's String: `tkey`, each thread's own keys), a Variant of an object or a formation's Dictionary copied per BETA is a
  count on the one object (the targets' rows, `mt_blob`, a story prey found by which object it is). Each of these made a
  split pass several times slower than the whole before it was found; a new read in a worker's path needs the same care.
- **Flags:** `--threads=off` every pass unsplit, as before (the A/B inside one build); `--mt-step` the step split too;
  `--mt-chunks=<n>` the threads; `--swarm-thread-verify` runs each split pass again as one range on the main thread from
  the same state and compares every queued call and every BETA's slots exactly (`SWARM MT VERIFY PASS / FAIL` at the
  end, beside the older `SWARM THREAD VERIFY` of the per-formation scans). With `--cpuprof`: `sep.st_mt` (`st_fork` the
  split to the join, `st_replay` the queue), `swarm.step.fork` / `.replay`, and a `SWARM MT` line at the end (ranges a
  pass, the ranges' own time over the threads, the main thread's share and its wait).
- The first tick logs `SWARM THREADS: on, the building push over up to N threads` (or `off`).

**Stage 2, `--swarm-async`: the swarm's tick beside the frame. Not on master: parked on the branch `parked/multicore-stage2` (the Developer took stage 1 only, 2026-12-08); as it was built there:** The building push and the next
tick's step (split as above) are started after the physics tick on a thread of the swarm's own
(`SwarmCore.async_start`, from `Swarm.tick_end`) and joined straight after main.gd's `_process`
(`Swarm.AsJoin`, the first node under main.gd's; `async_finish` replays their queues), or at the top of the next
tick if no frame came between. The tick's head (`Swarm._tick_head`: what break off, the clock, the targets' cache,
the attention budget) runs at the end of the tick for the next one; `update()` then starts at the slots and the pairs.
While the passes are out nothing else may write a BETA, the grid or a chunk: `hit`, `_die`, `_place`, `_gput`,
`_gdel`, `mass_strike`, `kill_latched`, `story_prey`, `_soa_add` and the store's setters join first
(`Swarm._as_sync`); **new code that writes a BETA's row or Dictionary from a node's own `_process` or physics tick
must do the same, or go through one of those.** `--swarm-thread-verify` with the flag checks it: the passes are run
again at the join and compared, what they read is summed before and after, and the `SWARM ASYNC` line at the end
counts the early joins and the changes (docs/multicore_plan.md section 5 has what it found and the numbers).

## CrowdStep (THE EVACUATION, stage 3, 2026-12-09)

`native/swarm/src/crowd_step.cpp`: the evacuation's crowds (scripts/evac.gd `_cs_tick`). One `step()` a tick over the
list of clumps in play (`Evac._ix`) and packed rows mirroring their Dictionaries (place, the next point of the way,
speed, timers, state, head count, latched). It answers each clump: gone, stepped, or handed back (anything that draws
a random number, makes a path or moves the ledger), and the handed-back ticks run in GDScript (`Evac._clump_tick`) in
clump order. A clump written outside its tick must go through `Evac._touch(c)` so its row is read again.
`--crowd-native=off` the GDScript's tick for every clump; `--crowd-parity` both, compared (docs/multicore_plan.md
section 6).

## The switch

| How | What |
|---|---|
| `--swarm=gd` / `--swarm=cpp` | this run |
| `user://settings.cfg` `[perf] swarm="gd"` or `"cpp"` | the default for this machine |
| `Swarm.SWARM_DEFAULT` | otherwise (`"cpp"` since the parity below; was `"gd"`) |

The first tick prints which one runs: `SWARM NATIVE: on, the C++ step runs`, or `SWARM NATIVE: off, the GDScript
step runs (why)`. **If the dll is missing** (or a `--nosep` run), the GDScript step runs, cleanly. `Swarm.native_on`
says which (tests).

## Parity: the contract

The C++ mirrors the GDScript's types and order: a GDScript `float` is a double, a `Vector3`'s components floats
(each `Vector3 * float` rounds the float to single first), `int()` truncates, `minf` / `clampf` / `lerpf` /
`smoothstep` / `angle_difference` / `snappedf` / `fposmod` are the engine's own definitions, and `sin`, `cos`,
`atan2` are the engine's (`UtilityFunctions`), so the C++ gives the same bits whichever C runtime either was built
with. The random draws are the engine's global RNG at the same points (including `c.get("dcd", randf_range(...))`'s
draw every think: GDScript evaluates a default argument every time). MSVC `/fp:precise` (x64: no FMA contraction).

**Test it: `--swarm-parity`.** The GDScript step runs as ever. Before each creature's think, the C++ step runs on
the same state in a shadow (no call back into GDScript: a creature whose think would call back is noted, "deferred",
and left to the GDScript), is snapshotted, the state put back and the global RNG re-seeded to the same seed; then
the GDScript think runs and the two are compared: every key of the creature's Dictionary and its slots in the arrays
(`_fl`, `_thk`, `_goal`, `_nd`, `_lod`, `_cd`), exactly. The same for the think rate (`every`) and for each separation
pass (every participant's position, speed, block timer, and the contact counts). At the end: `SWARM PARITY PASS /
FAIL` with the counts and the first divergence (tick, creature, the field, both values). Not compared: a
Destroyer-class's stride phase (`goff`, `gz`: read off the wall clock by design, a drawing matter) and, when the
shadow only noted its `_place`, the chunk keys the GDScript's migration changed.

Why in-process: the game isn't deterministic run to run (threads, the wall clock in places, sounds drawing the
global RNG on timers), so two runs on one seed drift apart within seconds whichever step runs; comparing in lockstep
on the same state each think is exact.

QA: the `parity` group (`tools/qa_sweep.py --only parity_`): the stall suite's two report sorties and three soaks, a
LASERJAGD (grade B), a LASERJAGD (NEW) with its hold, the Destroyer-class forest / crowd scenes, the Laser-class march,
NOE over Grapplers and the hold-wave bench, each `expect="SWARM PARITY PASS"`. The whole suite with the C++ step
for real: `--extra=--swarm=cpp`.

## Building

Edit `native/swarm/src/*` (or a swarm.gd function it mirrors: change both), then:

    tools/build_native.sh            # both dlls (about 10-20 s after the first build)
    tools/build_native.sh debug      # the one the game and the tests load from the project folder
    tools/build_native.sh release    # the one the export ships
    tools/build_native.sh clean      # a full rebuild next time

Then run the parity test (`--swarm-parity` on a scene, or the `parity_` QA jobs).

- Needs Python with SCons (`pip install scons`) and Visual Studio 2022's C++ tools (MSVC). Both are on the
  Developer's machine (the custom export template is built with them: `C:/Claude Code/godot-src`).
- godot-cpp is fetched once into `native/swarm/godot-cpp` (git-ignored) at the commit pinned in
  `tools/build_native.sh` (`api_version=4.7`); on this machine from the local clone in `C:/Claude Code/godot-src`.
  The first build compiles it (about 4 minutes per target); after that only the swarm's own files.
- **Close the game first**: a running Godot (the game, the editor, a test) holds the dll open and Windows won't
  replace it (the script says so).
- **The dlls are committed** (`native/swarm/bin/swarm_native.windows.template_{debug,release}.x86_64.dll`, ~0.4 MB
  each): a checkout runs the C++ step without a compiler (the Play copy, other helpers' worktrees). Commit them with
  the source change that made them. The object files, godot-cpp and the link leftovers are git-ignored.
- `native/swarm/swarm_native.gdextension` maps `windows.debug.x86_64` (the editor build and the project run from its
  folder) and `windows.release.x86_64` (the exported game) to them.

## VoxField (2026-12-24)

`src/vox_field.{h,cpp}`: the voxel hive's distance field and floors (`VoxelTunnels.nat`, `TunnelNav.vf`): sdf, normal, floor_at, ray, push,
in_column. Bound to the script's own arrays at load. No dll or `--voxel-gd`: the script's versions run. `--voxel-test --voxel-parity` compares them.

## The export

`tools/export_release.sh` checks the release dll is there before exporting, and after: the dll is beside `NDIV.exe`
(the GDExtension export copies it; the `.gdextension` itself is inside the encrypted pack and points at it), and the
exported game runs a scene with `SWARM NATIVE: on`. The pack stays encrypted (its checks unchanged). The preset
(`export_presets.cfg`) includes `native/swarm/swarm_native.gdextension` and leaves out `native/swarm/src` and
`native/swarm/godot-cpp`.

## Measured

See "The native swarm" in docs/perf_audit.md for the table (STRESS: SWARM, the LASERJAGD hold wave, the coast
`find_exact` sortie, POTATO).

## Open (2026-10-26)

- The C++ step still costs ~8 us a stepped creature (was ~19): the Dictionary and pilot-property reads through the
  engine API dominate. (2026-12-07: done as THE BETA STORE, above; its whole-mission numbers are in docs/perf_audit.md.)
- The attention pass (`_attend`, 0.012-0.015 ms a frame), activation and `_anim_step` stay GDScript (measured: not
  worth it).
- The tunnel swarm: port it when its design settles, as data plus a `MovementProvider` (movement.h).
- Seen once in a C++ sweep (`ljv2_S_coast_4402`): three Tank-class flagged `spot` for 5-6 s in a mob on a pilot just
  before their claim dropped. The step's logic is the GDScript's (parity); not seen in the gd runs so far.
