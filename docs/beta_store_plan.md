# THE BETA STORE: plan (2026-12-05)

**For:** the native BETA store, to be built by Fable 5.2 with parallel helpers from Sunday 2026-12-07.
**Goal:** cut the per-BETA cost of every fighting BETA so the game holds 60 fps with about 300-350 BETA fighting at once,
instead of about 200 today, on the Developer's i5-12400 (and keep headroom on weaker PCs).
**Diagrams:** [today](beta_store_current.svg), [proposed](beta_store_proposed.svg).

## 1. Why

THE SEAWALL, whole mission, headless with one tick a frame (CPU only; drawing comes on top), seed 4255466422, grade B,
the 2026-12-05 re-run (after the wing routes, gore budget, crowds, pour cap and building-check fixes):

| Phase | Game work per frame | Frames over 16.7 ms | BETA fighting |
|---|---|---|---|
| Takeoff | 6.8 ms | 0% | 0 |
| Flight in | 10.2 ms | 0% | ~75 |
| Town hold | 12.3 ms | 5% | ~110 |
| Surge | 14.8 ms | 22% | ~230 |
| Breach | 16.4 ms | 38% | ~380 |
| Exit | 16.3 ms | 37% | ~400 |

The cost follows the number of BETA fighting: about **10 ms fixed + 2.5 ms per 100 fighting**. The BETA's own simulation
is already C++ (SwarmCore's step is ~0.6 ms a tick even late on). What climbs is everything around it: each BETA is a
GDScript Dictionary that many GDScript systems read and write every tick, and the C++ itself reaches every BETA through
Godot's Variant / Dictionary API.

## 2. The code today

![today](beta_store_current.svg)

- **Swarm** (`scripts/swarm.gd`, class `Swarm`): an 8-file layer chain, ~13,700 lines:
  `swarm_state.gd` (Node3D, the data) -> `swarm_chunks.gd` -> `swarm_damage.gd` -> `swarm_core.gd` -> `swarm_api.gd`
  -> `swarm_net.gd` -> `swarm_debug.gd` -> `swarm.gd`.
- **The records:** `creatures: Array` of Dictionary, one per BETA, with ~143 different keys across the swarm files.
  The most used in the swarm alone: `pos` (231 uses), `id` (220), `alive` (146), `kind` (89), `yaw` (85), `detached` (69),
  `blob` (45), `off` (44), `hp` (30), `idx` (26), `mm` (25), `gz` (22), `swing` (21), `lift` (19), `ffar` (19), `ph`, `fi`,
  `lv`, `ch`, `air`, `wu`, `latched`, `dk`, `v`, `at` ...
- **Already flat:** ~40 packed arrays indexed by BETA id in `swarm_state.gd`: `_ki` (kind), `_fl` (flags), `_bl`
  (formation), `_nd`, `_cd`, `_atk` / `_atk_t`, `_gv` / `_ga` (glide), `_goal`, `_thk`, `_lod`, `_gin` / `_gi` / `_gk`
  (grid), separation scratch (`_sx`, `_sz` ...), per-kind tables (`_kspeed`, `_kr`, `_kh`, `_kturn`). `soa_gen` tells the
  C++ when they were reallocated.
- **C++** (`native/swarm`, ~4,800 lines, built by `tools/build_native.sh`): `SwarmCore` (per-BETA step, separation,
  the sturdy-building tests), `TracerCore` (rounds in flight), `WingGrid` (the wing's BETA lookup), `GhostCore` (allies'
  rounds), `LaserSight`, `FortTrace`. Each reads the Dictionaries through Variant and hands work back to GDScript.
- **Who touches BETA records:** 69 files use BETA-only keys or the swarm's lists (about 125 share the key names, players
  and allies included). The biggest: `swarm_core.gd`, `laser_net.gd`, `swarm_net.gd`, `story_debug.gd`, `swarm_api.gd`,
  `story_sortie.gd`, `wave_director.gd`, `swarm_debug.gd`, `swarm_damage.gd`, `seawall_site.gd`, `stall_watch.gd`,
  `debug_scenes.gd`, `story_route.gd`, `swarm_chunks.gd`, `resupply.gd`, `evac.gd`, `story_groups.gd`, `story.gd`,
  `wingman_helpers.gd`, `other_wing.gd`, `kill_pressure.gd`, `defences.gd`; plus `weapons.gd` (hits), the wingman files,
  `flight_recorder`, `gore`.

## 3. The proposal

![proposed](beta_store_proposed.svg)

A C++ class **`BetaStore`** owns every BETA as a row in flat arrays; everything else refers to a BETA by **id**.

**Fields in the store** (structure of arrays):

- position x / y / z, velocity, yaw, hp, kind, formation (blob), offset in the formation, flags (alive, detached, latched,
  air, swing, down ...), the think / glide / grid fields of today's packed arrays, state timers (`dsw`, `lift`, `wu`, ...).
- Today's ~40 packed arrays move in unchanged (same meaning, same index).

**Not in the store:** rare or structured data (a latch's target, a swing's node, a Destroyer-class charge plan, story tags)
goes in a small side table `Dictionary[id -> Dictionary]` that only those systems read.

**Ids:** stable for a BETA's life, a free list for reuse, and a generation counter per id so a stale reference
(a wingman's old target) can tell its BETA died and the row was reused.

**GDScript API (by id):** `pos(id)`, `set_pos(id, p)`, `alive(id)`, `kind(id)`, `hp(id)`, `hit(id, dmg, from, by)`,
`detach(id)`, `nearest_active(p, r)` ... and bulk getters returning packed arrays for the few GDScript loops left.

**New C++ passes over the store** (each replaces a GDScript loop over hundreds of BETA; each a small class like today's
`sturdy_hits`):

- **HitBatch:** rounds into BETA (today handed back per round to `weapons.gd`), damage applied, kills queued for the
  GDScript's death effects.
- **WingPick:** the wing's target choice (lookup, sight, scoring) from today's `WingGrid`.
- **AreaScan:** the wall's climbers and pour, the evacuation's BETA-near checks, `nearest_active`.
- **DrawFill:** the MultiMesh chunk buffers written straight from the store.
- **The building push applied in C++** (today `sturdy_hits` finds contacts in C++ but `_st_apply` still runs per contact
  in GDScript: 1.5 ms a tick through THE SEAWALL's breach with hundreds of BETA against the town's walls).

## 4. Stages

Each stage lands as its own commit(s), with a **parity check** (run old and new on the same tick, count differences, as
`--tracer-parity` and `--sturdy-parity` do) and a **fallback flag** that keeps the old path for A/B until the stage is
proven. The old path is deleted only at the end of the stage after PASS.

- **Stage 0: Measuring first (half a day).** Commit the whole-mission FPS logger as a real flag (`--fpslog`, every 10 s: mean,
   p50, p99, max, frames over 16.7 ms, beat, BETA fighting; today a scratch hook) and a `sw_full` debug scene (THE
   SEAWALL from takeoff, autopilot, invulnerable). Record the baseline on three missions: THE SEAWALL full run,
   `bench_hl_hold`, `bench_lj_hold`.
- **Stage 1: The store and its hot fields (about a day).** `BetaStore` with id lifecycle; move `pos`, `alive`, `kind`, `yaw`,
   `hp`, `detached`, `blob`, `off` and today's packed arrays into it. The Dictionary keeps every other key for now.
   For each moved field, the store becomes the only source and **every** reader is converted in the same commit;
   `grep -rn '\["pos"\]'` (etc.) over the BETA files must come back empty. SwarmCore reads the store directly.
   Parity: `--swarm-parity` (exists) on the three benches.
   **As built (slice 1a, 2026-12-07):** no separate `BetaStore` object yet: a GDScript call into a native object per read
   would be slower than the Dictionary read it replaces. The store is two packed arrays on Swarm by BETA id, `_pos`
   (PackedVector3Array) and `_alive` (PackedByteArray), grown in `_soa_add` like the other ~40 per-id arrays and read /
   written by the C++ through their buffers (`soa_gen`). Every script goes through the record accessors
   `Swarm.bpos / set_bpos / balive / set_balive` (+ `bpos_or` / `balive_or`), which send a real record (no "pos" /
   "alive" key) to the arrays and leave look-alikes (a Fort-class knee target, a wood target) on their own keys.
   `--store-check` scans for a record that has grown one of the keys back. The class name can wait until a pass needs it.
- **Stage 2: Swarm internals (about a day).** Convert the 8 swarm files' own loops and the remaining hot keys (`idx`, `mm`, `gz`,
   `lift`, `ffar`, `ph`, `fi`, `lv`, `ch`, `air`, `wu`, `dk`, `v`, `at` ...). Move rare keys to the side table.
   **As built (stage 2b, 2026-12-07): the last per-think keys.** Measured first (seawall_breach `--quit=150`, 9,000 ticks,
   the `--swarm-parity` line's new "thinks by kind"): about 130 BETA a tick go through the step's loop and 30-36 think
   (Tank-class 19, Warrior-class 9-10, Grappler-class 2-3.5, Destroyer-class 2-3). Per tick the record cost the C++ one
   `has("inert")` per BETA in the loop, `has("bl")` / `has("lp")` / `has("sp")` per think, about 9 reads and writes per
   Grappler-class think and 5-6 per Destroyer-class think for its charge state: some 300 Variant operations a tick, tens
   of microseconds. **That is not a frame-time gain anyone can measure** (far under section 6's 0.5 ms); the point of 2b
   is that a living BETA's record is now nearly empty, which is what stage 5 needs.
   What moved, all rows by BETA id in a `# STAGE 2b` block (`_soa_add`), read by the C++ through their buffers:
    - **`_fx` (PackedInt32Array), one bit per presence key:** `X_INERT` ("inert"), `X_LP` ("lp", value in `_lpv`),
      `X_SP` ("sp", `_spv`), `X_GB` ("gb"), `X_GST` ("gst"), `X_GG` ("gg"), `X_DWL` ("dwl"), `X_DWU` ("dwu", `_dwu`),
      `X_WU` ("wu", `_wu`), `X_DN` ("dn", `_dn`), `X_BL` ("bl", `_blv`), `X_DCD` ("dcd", `_dcd`), `X_PST` ("pst", `_pst`),
      `X_TV` ("tv", `_gtv`). Each bit is the old `c.has(key)` exactly (set where the key was assigned, cleared where it
      was erased); "wu" / "dn" keep their own bits beside F_WIND / F_DOWN (`_to_mass` erased "wu" without the flag).
    - **"latched", "air": the `F_LATCHED` / `F_AIR` bits of `_fl` are the state.** A test flag (`--mirror-check`, since
      removed) compared key and bit every tick over the breach, the bench and the 14-scene batch: 0 differences. The only
      writes without the bit were two blast throws just before `_die`; they set the bit now.
    - **"cl" (claws lost): `_cl` (PackedByteArray)**, 0 where the key was absent.
   Outside the chain: `Swarm.binert / set_binert`, `blp / set_blp`, `bsp`, `bpst` (value or null), `bfx(c, bit, key)`
   (the plain bits), `bdwu`, `bcl`, `blatched`, `bair / set_bair`; a look-alike record keeps its own keys.
   `--store-check` flags any of the 17 keys on a real record.
   **The side table: what stays on the record**, and why (none is read for every BETA every tick; a BETA still in
   its formation's mass carries little more than `id`, `yj`, `_b`; the families below were sorted by their names
   and comments, not each key audited):
    - `id`, `_b`, `yj`: the record's identity, its marker and its yaw jitter (fixed at birth). Stage 5.
    - `mv`, `mvd`, `mf`, `ffar0`, `db`, `buried`, `sinking`, `hide_at`, `hid_t`: its corpse / mesh variant and burial:
      the drawing code's, written at death and on a chunk migration (`ch` itself is the row `_chv` since stage 4, below).
      `mv` is tested by `place_native` when a braced Grappler-class turns: left with the draw path.
    - `swing` (a Dictionary: the attack's node, target, timings), `chew`, `chew_lim`, `cht`, `cnm`: structured, only
      while a Grappler-class attacks.
    - `lv`: mixed type (a leaping Tank-class's velocity, a Vector3; a broken-off Laser-class's walk speed, a float) and
      rare (the few in the air, the few Laser-class out of their group). `at`, `atop`, `avl`, `alv`, `flung`, `lt0`, `amb`,
      `anp`, `ax`, `rxt`, `rxy`, `rxg`, `rxs`, `rxl`: a leap's / a reaction's / the animation level's state, written on
      the event. (`rxt` is tested once per think for the Tank-class with the hang-back role: the hottest of these.)
    - `dk`, `dd`, `kd`, `by`, `pk`, `hpm`, `_hp_k`, `_mob`: how it was hurt or died: written on a hit, read at death.
    - `chl`, `chr`, `clg`, `gsn`, `gs0`, `gwn`, `gw0`, `gsl`, `glast`, `blt`, `ct`: a Grappler-class's claw health, guard
      counters and bleed timer: on hits (and `gsl` only while its guard is up).
    - The Destroyer-class's charge and gait: `dbk`, `dsw`, `dsd`, `dfv`, `dfy`, `dfh`, `dft`, `dmx`, `dmt`, `dac`, `dtr`,
      `pv`, `pyw`, `gq`, `goff`, `dst`, `hl`, `lps`, `lpp`, `uf`. **Still per Destroyer-class think** (`_d_gait` alone is
      about 14 Variant operations): 2-3 thinks a tick here, so microseconds, but the first to move if a Destroyer-heavy
      mission shows it.
    - The grapple: `gpin`, `g_n`, `g_d`, `g_sh`, `g_gh`, `g_cz`, `g_lp`, `part`, `rel`, `pvs`: only while on a hull.
    - The wall climb and the town (SEAWALL): `wtp`, `wclimb`, `wfall`, `wdraw`, `wface`, `wgc`, `wga`, `wgk`, `wr`, `wsp`,
      `wln`, `wph`, `wtg`, `wpk`, `wgun`, `wlv`, `wfp`, `wfs`, `wram`, `wedged`, `ws`, `feed`, `feed_hold`: a climber's /
      a feeder's own state machine.
    - The shields and the Laser-class: `sgl`, `sgs`, `shk`, `shx`, `shlp`, `sfv`, `lfs`, `lfu`, `lam`, `lre`, `lrt`, `lcd`.
    - Story and the attention budget: `prey`, `sneak`, `rush_on`, `zp`, story tags; `ring`, `rn`, `rm`, `rt`, `tb`, `vq`.
    - Clients and replays: `pi`, `rj_t`, `smv`, `smp`, `dl_t`, `dl_pass`, `dt`.
- **Stage 3: Consumers, in parallel (2-4 days, one helper per group, no two on the same files):**
    - weapons + HitBatch (`weapons.gd`, `tracer_core`), parity `--tracer-parity` extended to hits;
    - wingmen + WingPick (`wingman*.gd`, `wing_grid`), parity: same target picked every tick;
    - missions and SEAWALL (`story*.gd`, `wave_director.gd`, `seawall_site.gd`, `defences.gd`, `kill_pressure.gd`,
      `resupply.gd`) + AreaScan;
    - evacuation (`evac*.gd`) + AreaScan;
    - network, replays, debug (`swarm_net.gd`, `laser_net.gd`, `flight_recorder`, `stall_watch.gd`, `debug_scenes.gd`,
      `story_debug.gd`): messages carry ids, bump NET_PROTOCOL (older builds can't join a
      converted host) unless the Developer wants them to stay compatible.
- **Stage 4: Drawing (half a day).** DrawFill writes the chunk MultiMesh buffers from the store.
   **As built (stage 4, 2026-12-07): the `ch` key moved, DrawFill NOT built (the plan's stop rule: the gain is far under
   0.5 ms a tick).** A BETA's chunk is `Swarm._chv` by id (was `c["ch"]`; `Swarm.bch(c)` outside the chain;
   `SwarmCore.place_native` reads the Array; `--store-check` counts "ch"). No `--draw-parity` / `--draw-gd` flags exist.
   What was measured (temporary counters at every slot write, 50 GDScript sites and 7 C++, not committed; headless):
   - **Calls a tick**, `seawall_breach` at 233-238 fighting: 91-152 transform writes from GDScript + 2-10 custom-data
     writes, 61-228 transform writes from the C++ step + 0-6 custom data + 8 far-box writes: **about 180-400 slot writes
     a tick** (1-1.7 per fighting BETA; most think every 3rd / 6th tick). `bench_hl_hold` at 202-225 fighting: 55-230,
     nearly all C++. `_place` itself (GDScript): 0.3-4 calls, 8-60 us a tick. Chunk migrations: 0.1-1.6 a tick.
   - **Cost of one write** (1 M writes, a 2,048-instance MultiMesh): from GDScript 185 ns with its `_xfm` row, from the
     C++ 85 ns. With `--render-thread separate` (the export's thread model: each call is pushed on the render thread's
     queue) 500 ns and 280 ns. So the whole drawing is **about 0.03-0.05 ms a tick headless and 0.1-0.15 ms in the
     export at ~235 fighting**; scaled to 400 fighting about 0.07 ms / 0.25 ms. (`swarm` as a whole: 1.24 ms a frame
     over that breach run.)
   - **What DrawFill could save:** one `multimesh_set_buffer` per changed chunk instead (a 2,048-instance buffer built
     and set: 25-32 us; the breach has ~420 chunks of ~24 instances, so tens of changed chunks a tick): at best the
     queue pushes, ~0.1 ms a tick in the export, nothing measurable headless.
   - **The headless renderer** (the dummy server) drops every per-instance write: `get_instance_transform` reads back the
     identity and `MultiMesh.buffer` is empty until a `multimesh_set_buffer`, which it stores and returns. So a parity
     test could only compare a built buffer with `_xfm` / `_cdm`, never what the old path gave the renderer, and no
     headless timing shows a real renderer's cost (with physics interpolation on, the real one writes 12 floats into
     the MultiMesh's current buffer per call and uploads the whole chunk each frame either way).
   - **If it is ever built:** `_hide`'s `reset_instance_physics_interpolation` must run after the tick's buffer is set
     (or the hidden slot interpolates from its old place for a tick: the "2 of them" bug), and the far MultiMesh
     (`_ffv`) has no `_xfm`-like row yet (it is written every 10th tick, `_GONE` for a corpse).
- **Stage 5: Remove the Dictionaries (half a day).** `creatures` becomes a list of ids (or goes); the fallback flags and the old
   paths are deleted; docs updated (`docs/native_swarm.md`, `docs/perf_audit.md`).
   **As built (stage 5, 2026-12-07): the record is the side table; the port's fallbacks are deleted.** `creatures` stays
   an Array by id, and each entry is now section 3's side table: `{id, _b, yj}` plus the rare / structured keys listed
   under stage 2b. Turning `creatures` into a bare id list was judged not worth its risk: what is left on the record is
   read on events, by the Destroyer-class's charge (2-3 thinks a tick) and as `c["id"]` once per active BETA a tick,
   tens of microseconds in all, against an edit of about 70 files. Deleted: `--tracer-bld-gd`, `--mask-parity`,
   `--scan-gd` / `--scan-parity`, `--pick-gd` / `--pick-ab` / `--pick-parity`, `--sturdy-apply-gd` /
   `--sturdy-apply-parity` with their reference code, stage 2b's `--mirror-check`, and the C++ names of the moved keys.
   Kept: the GDScript walks that still run (a client's scans, `--swarm=gd`, `--wing-pick=gd`, a wingman kept on a
   look-alike target), the older checks `--swarm-parity`, `--tracer-parity`, `--sturdy-parity`, `--wing-pick-parity`,
   and `--store-check`. The whole-mission result: docs/perf_audit.md, "THE BETA STORE".

**Elapsed:** about a week with other sessions working alongside; 2-3 days if the combat files are frozen meanwhile.

## 5. How to check

- **Parity** per stage (above): 0 differences over at least 6,000 ticks on THE SEAWALL breach debug scene and
  `bench_hl_hold`.
- **The whole mission:** `sw_full` with `--fpslog`, headless, `--fixed-fps 60`, before and after each stage; the table in
  section 1 is the baseline. Target after stage 5: every phase's mean under 12 ms and frames over 16.7 ms under 2%, with
  the breach at its current 400-BETA pour cap; then raise the fighting budget only as far as it holds.
- `tools/regress.py` (the regression gate) and `bash tools/quick_check.sh` after every commit; `tools/perf_guard.py`
  before the last commit of each stage.
- Multiplayer smoke (`mp_sortie_alone`, `mp_sortie_together` in the regression gate) after stage 3.

## 6. Rules for the helpers

- **Headless only** (`--headless --audio-driver Dummy`): never open a window on the Developer's machine.
- **Never swap files for A/B**: use the fallback flags. Other sessions share the checkout.
- **Commit only your own hunks**; files are mixed CRLF / LF: keep each file's line endings (python with `newline=''`, or
  the Edit tool; never `sed -i`).
- **Coordinate:** tell the SEAWALL, lobby and bug-report sessions before stage 3 which files are being converted; ask
  them to hold edits there until the stage lands.
- **Rebuild both dlls** (`tools/build_native.sh`) and commit them with the source.
- **Stop and report** if a stage's parity can't pass or its measured gain is under ~0.5 ms a tick at 300+ fighting.

## 7. Risks

- **Regressions while missions are still changing:** mitigated by parity per stage and the fallback flags.
- **Merge collisions with live sessions:** the freeze in section 6.
- **Stale references:** anything holding a BETA across ticks (wingman targets, latches, story groups, the zoom's promoted)
  must hold `(id, generation)`, not just an id.
- **Network and replays:** ids on the wire must stay stable for a BETA's life; old replays may not play back.
- **Gain is an estimate** (3-5 ms a frame at 400 fighting): stage 1 plus the HitBatch / WingPick passes should show
  whether it holds; reassess after stage 3.

## 8. Meanwhile

Until the store lands, the practical cap is a **fighting budget of about 200 in every phase** (THE SEAWALL's surge and
breach run 230-400 today). The data says that keeps every phase near 12-15 ms. The Developer decides whether to set it.
