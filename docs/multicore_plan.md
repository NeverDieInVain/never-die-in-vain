# THE GAME ACROSS CORES: plan (2026-12-08)

**For:** the Performance Agent session, after THE BETA STORE (docs/beta_store_plan.md, landed 2026-12-07/08).
**Goal:** take work off the main thread, which carries almost the whole frame today, so THE SEAWALL's breach gets under
12 ms of CPU a frame on the Developer's i5-12400 (6 cores / 12 threads), with headroom for weaker PCs.
**The Developer, 2026-12-08:** "the main bottle neck is being on one core": plan the three moves (the BETA's movement
on worker threads, the swarm's tick beside the rest of the frame, the allied units in threaded C++). Later the same day:
the evacuation's crowds added as stage 3 ("particularly the evac"), then its HUD and the Destroyer-class's razing folded
in ("fold in"); the allied units moved to stage 4.
**Where it ended (2026-12-09):** stages 1, 3 (with 3 E) and 4 are on master; stage 2 is parked on its branch. Threads
paid ~0.14 ms a section and nothing in the frame totals; the gains came from walks over the gone and dead and from C++
(the evacuation 1.24 -> 0.67 ms, the allies ~0.15 ms). The Developer's summary: docs/perf_run_2026-12-09.pdf.
**Final check on master (631f5cd3a, 2026-12-09):** the whole mission with every parity flag at once (swarm, store, wing
pick, allies, crowds, the HUD, the razing): all PASS, 0 different; regress `--since f2dd1265c` PASS (smoke_story_02 STILL,
audit_radio_audio KNOWN, smoke_hive flaky, passed alone); the 14-scene batch rc 0, no SCRIPT ERROR; two players on
THE SEAWALL's breach: host CROWD and ALLY PARITY PASS, guest CROWD PARITY (guest) PASS, no SCRIPT ERROR. Stage 2 stays
parked (the Developer, 2026-12-09).

## 1. Where the frame is today

Headless, one tick a frame (CPU only; drawing runs on the render thread on top), the final BETA STORE build (a88d17a66):

| Where | CPU a frame |
|---|---|
| THE SEAWALL, whole mission, late (480-990 s) | ~12 ms (runs spread 10-13: the wing's survival) |
| The whole mission's breach phase | ~14 ms |
| The breach debug scene (`seawall_breach`, 150 s) | ~11-12 ms |

The whole mission's breach, by system (CPUPROF, 021e82709, from 700 s): mission 2.3 (the evacuation 1.2, its crowds
0.55), swarm 1.9-2.0 (separation 0.36-0.43, nearly all of it the building push; the step 0.41), allies 1.3-1.4 (drive
0.43-0.51), wingmen 0.84-1.03, model 0.67, Fort-class 0.62, weapons 0.60, cockpit 0.51, seawall 0.38.

Today only two swarm passes use other cores: which BETA break off (`_act_scan`) and the Destroyer-class scan
(`_dact_scan`), both WorkerThreadPool group tasks. The render thread draws on a second core. Everything else, the
C++ BETA movement included, runs on the main thread; four cores sit mostly idle.

## 2. What Godot allows

- The scene tree is not thread-safe. Moving nodes, raycasts through a node's world, sounds, spawning, UI: main thread
  (or the node's own thread group, below).
- Plain data is fine on any thread: packed arrays, maths, our C++ (SwarmCore, TracerCore, WingGrid...), as long as no
  two threads write the same thing and nobody reads what another thread is writing.
- Godot 4's thread groups (`process_thread_group = SUB_THREAD`): a branch of nodes runs its `_process` /
  `_physics_process` on a worker. Inside the group it may touch its own nodes; anything outside goes through
  `call_deferred_thread_group` and lands later. Systems that read each other every tick (the wing reads the BETA and the
  allies, the mission reads everything) then work from last tick's picture.
- The rendering server queues calls from any thread (SEPARATE render thread); MultiMesh resources are not thread-safe,
  so workers fill buffers and the main thread hands them over (one `multimesh_set_buffer` a mesh, cheaper than per
  instance anyway).
- Online, only the host runs the BETA, so threads need not match between machines. Single player and the tests still
  want the same result every run of a build: each move below keeps a verify flag that runs the threaded and the
  one-thread paths side by side and compares.

## 3. Stage 0: measure the whole mission's breach by section (first)

The breach debug scene's split is lighter than the whole mission's (its swarm 0.9 ms against ~2 ms), so the targets
come from the whole mission:

- `sw_full --auto=story --cpuprof --cpuprof-all --cpuprof-from=700`, one tick a frame, 3 runs, nothing else running.
  Sub-laps on this time (they inflate the swarm's and the allies' totals a little, but split them).
- Read off: swarm.step / sep.* / swarm.wall / swarm.mf.*, ally.drive / think / place / walker, weap.tr.*.
- Add `--threads=off` (every new threaded path off) before stage 1, so each stage is an A/B in one build.

**As built (2026-12-08, a helper of the Performance Agent; 9f28028df, 3 runs alone, tallied 700-1000 s):** the late mean
(480-990 s) 12.25 / 13.35 / 12.06 ms with the sub-laps on (the wing: 03 lost at 325 s and 02 at 478; 606 and 656; 163 and
327), the breach beat (`town_breach`, 710-850 s) 12.93 / 13.81 / 13.20; from 700 s, process 4.6 + physics 7.8. By
section, ms a frame, the three runs' mean:

| System | ms | Its parts |
|---|---|---|
| mission | 2.05 | the evacuation 1.02 (crowds 0.49, the rest 0.21, pressure 0.20, the bus stops 0.12) |
| swarm | 1.71 | the step 0.36; separation 0.34, nearly all the building push 0.31 (its tests 0.21, its pushes 0.03; the pairs 0.015); activate 0.12; the wall 0.11; blobs 0.07; anim 0.06; rebucket 0.06; the masses' repin / dust / stop 0.10; ~0.5 GDScript between the laps |
| allies | 1.23 | drive 0.42, think 0.20, crew 0.15, weapons 0.13, place 0.06, walker 0.03 |
| wingmen | 0.94 | 0.71-1.11 with the wing's survival |
| the rest | | model 0.71, Fort-class 0.57, weapons 0.56 (the rounds' pass 0.27), cockpit 0.48, seawall 0.33, player 0.28 |

**What that says about stages 1 and 2:** the swarm's C++ passes are 0.8 ms of its 1.7 (step 0.36, building push 0.25,
wall 0.11, pairs 0.015), and under half of that is arithmetic a thread can take. The step's 0.36 is ~0.14 of stepping
(what `--mt-step` puts on the threads: its `swarm.step.fork`, six threads' worth) and ~0.2 that stays on the main
thread whatever is done: the MultiMesh writes, the grid's `_gput`, and one BETA in eight whose step is GDScript's
(a bleed, a contact, a swing, a leap: `swarm.step.replay` 0.17). The building push's tests (0.21) are the one piece
that is nearly all arithmetic. So the whole of section 4 was worth ~0.35 ms at best, not 0.5-0.8.

## 4. Stage 1: the BETA's movement on the worker threads

**What:** SwarmCore's per-tick passes (`step`, `separate`, the building push `sturdy_hits` / `sturdy_apply`, the
wall pass) split over BETA index ranges with `WorkerThreadPool::add_native_group_task` from C++.

**How:**
- Each worker writes only its own BETA's slots in the store's arrays. Separation reads a snapshot of the positions
  taken before the pass (every BETA pushed from the same picture), so the result doesn't depend on the split.
- The step's calls back into GDScript (~20 kinds: `place`, the grid's `gput` / `gdel`, `nx_bite`, `do_swing`,
  `nx_d_hit`, `g_bleed`, `contact`...) go into a queue per worker, replayed on the main thread in BETA order after the
  join. The few whose answer the step needs at once (`under_foot`, `in_zoom`, `fly`, `tank_coiled`) are answered in C++
  from data the main thread hands over before the pass, or that BETA's step stays on the main thread that tick.
- MultiMesh transforms: written into per-mesh buffers by the workers, one `multimesh_set_buffer` per mesh after.
- `--swarm-thread-verify`: both paths every tick, positions / yaw / flags compared exactly; plus the existing
  `--swarm-parity` and `--store-check`.

**Expected:** ~0.5-0.8 ms at the whole mission's breach (about 1 ms of C++ passes there, over 5 workers, less the
queue replay); ~0.2-0.3 ms in the breach scene. **Risk:** low to medium (the callback queue is most of the work).
**Optional 1b:** TracerCore's pass the same way (weap.tr.pass ~0.3 ms in the breach scene): ~0.2 ms.

**As built (2026-12-08, 9f7c72dad; docs/native_swarm.md "THE GAME ACROSS CORES, stage 1" for the code):**

- **On by default: the building push split** (`SwarmCore.sturdy_push_mt`: the tests and the pushes in one, the sturdy
  cells in small ranges). **Built, verified and left off: the step split** (`SwarmCore.step_mt`, `--mt-step`).
  `--threads=off`: neither. The wall's pass (0.11 ms, most of it BETA skipped in three reads), the pairs (0.015) and
  the rounds' pass (1b: its rounds are flown in order, each on what the one before left) were not split.
- **The queue is as planned:** a worker never calls GDScript, touches a MultiMesh or writes a creature's Dictionary;
  `_gput` / `_gdel` / `_place`, the MultiMesh writes and the Dictionary writes are queued per range and replayed on the
  main thread in the pass's order (per instance, as before: no per-mesh buffers). In the step, a BETA whose step would
  call GDScript for anything else is put back (its slots, its queue) and stepped on the main thread in the replay;
  the targets are read from a snapshot and its random draws are its own (id, tick), so the split step is the same
  however it is cut, and is not the unsplit step tick for tick. `--swarm-thread-verify` runs each split pass again as
  one range on the main thread from the same state and compares every queued call and every BETA's slots exactly.
- **Not Godot's WorkerThreadPool:** its wake and join cost 0.1-0.2 ms a pass, more than these passes take. The swarm
  has a few threads of its own (half the logical cores, at most 6 with the main thread; none under 6 logical cores).
  A pass's ranges are taken one at a time by whoever is free, the calling thread included, so nothing waits for a
  thread to wake; the threads sleep between passes (with `--mt-step` they are woken a few lines before the step and
  spin until the building push is done: ~0.5 ms a thread a tick of spinning, the price of having them there on time).
- **Three things made a split pass several times slower than the whole until found** (each a count, up and down, on
  one object from every thread, a cache line going round the cores): the engine copies the key on every Dictionary
  read (each thread now reads with Strings of its own); a BETA's story prey read as a Variant and looked up with
  `Array.find` (found by which object it is, read in place); a target or a formation's Dictionary copied per BETA
  (the snapshot's rows; one read a run of BETA). The step by BETA id instead of the active list's order made no
  difference (the arrays' cache lines were not the problem) and was taken out.

**Checks (9f7c72dad):** quick_check PASS; `seawall_breach --quit=150 --swarm-parity --store-check --wing-pick-parity`:
SWARM PARITY PASS (239,982 thinks, 0 divergences), STORE CHECK PASS, WING PICK PARITY PASS; `--swarm-thread-verify`
on the breach scene: SWARM MT VERIFY PASS, 3,960 split building pushes compared, and with `--mt-step` 11,880 passes,
0 different; the whole mission with `--swarm-thread-verify --mt-step`: PASS, 85,445 split passes compared (9.25 million
BETA steps, 1.1 million of them left to the main thread), 0 different. No SCRIPT ERROR in any run.

**Measured, the whole mission** (sub-laps on, tallied 700-1000 s, one run at a time, A B B A C A B B A; A `--threads=off`,
B the default, C `--mt-step`; ms a frame):

| | the building push (`sep.sturdy`) | the step (`swarm.step`) | swarm | late 480-990 | the breach beat | the wing lost in 480-990 (pilots) |
|---|---|---|---|---|---|---|
| A, 4 runs | 0.329 (0.305-0.365) | 0.451 (0.398-0.512) | 1.877 (1.70-1.96) | 13.10 | 14.06 | 1.78 |
| B, 4 runs | 0.185 (0.146-0.212) | 0.380 (0.361-0.396) | 1.596 (1.57-1.61) | 13.29 | 14.47 | 0.94 |
| C, 1 run | 0.127 | 0.347 (fork 0.136, replay 0.170) | 1.600 | 12.44 | 13.56 | 1.20 |
| the 3 stage-0 runs (9f28028df) | 0.305 | 0.358 | 1.708 | 12.56 | 13.31 | 1.80 |

- **The building push: -0.14 ms a frame** (0.33 -> 0.19; it runs every second tick, so ~0.3 ms off those ticks), every
  B run under every A run. Its split part is `sep.st_fork` 0.10 (the threads start asleep: the calling thread works
  alone for the first tens of microseconds); with the threads already awake (C) 0.05.
- **The swarm's section is 0.28 lower in B than in A**, twice the push's own lap; the step's lap is 0.07 lower with
  the same step code in both. Not explained (the push's churn of a few-thousand-entry Array is gone in B; the runs'
  own spread is 0.1); against the stage-0 runs, made in the morning on the build before, B's section is 0.11 lower.
- **The frame's total can't show it:** the B runs kept more of their wing (0.8 ms a pilot, section 1), and the late
  mean and the breach beat came out 0.2-0.4 higher in B. The sections are the measure here.
- **The split step is no gain** in the whole mission (0.347 against 0.36-0.40 unsplit: `swarm.step.fork` 0.136 on six
  threads + `.replay` 0.170 + the snapshot) and a loss in the breach scene (below), and it wants the threads kept
  spinning. Hence off.

**Measured, the breach scene** (`seawall_breach`, 150 s):

- Unprofiled, the 150 s mean, A B B A A B B A C C: A 12.22 ms (11.81 / 11.90 / 11.99 and one 13.19), B 12.02 (11.75-12.38),
  C 11.79 (12.03, 11.54). No difference to be seen at this scene's size: its building push is 0.1 ms a frame in all.
- By section (sub-laps on, single runs while it was built): the building push 0.093-0.105 unsplit, 0.074-0.099 split;
  the step 0.21-0.22 unsplit, 0.25-0.30 split (`swarm.step.fork` 0.075-0.11 + `.replay` 0.12-0.14 + the snapshot), and
  the swarm's section 0.97-0.99 against 1.13-1.22 with the step split: the loss that keeps `--mt-step` off.

**Under the plan's 0.5-0.8 ms.** The building push stays on by default (a gain in the whole mission by its own lap
and the swarm's section, no loss in the breach scene); the split step stays off.

## 5. Stage 2: the swarm's tick beside the rest of the frame

**What:** the main thread starts the swarm's C++ tick on a worker at the top of the physics tick and carries on with
the other systems (allies, wing, mission, models, cockpit); it joins the swarm only where something needs this tick's
BETA.

**How:**
- The store's position / alive arrays double-buffered: everyone else reads last tick's copy while the swarm writes the
  new one; swapped at the join.
- Hits, kills and grabs that other systems make during the overlap (weapons, allies, wing, mission) go into a queue
  applied at the join, in a fixed order. The BETA STORE made this possible: a BETA's state is all arrays now, no
  Dictionary for two threads to touch.
- Needs stage 1's callback queue (the step can't call GDScript off the main thread).
- What changes for the player: some reactions a tick (1/60 s) later. Online the host already sends the BETA a tick or
  more behind.

**Expected:** hides most of the swarm's C++ share: ~0.8-1.2 ms at the whole mission's breach. **Risk:** medium (order
of events changes; the verify flag can't compare against the old order, so this one is judged by the parity of the
swarm's own thinking plus whole-mission runs and playtests).

**As built (2026-12-08, 05e99e258): behind `--swarm-async`, off by default. Not on master: the Developer took stage 1 only (2026-12-08); stage 2's code is parked on the branch `parked/multicore-stage2`.**

- **What runs beside the frame:** stage 1's two split passes, the building push and then the step (the step as
  `--mt-step` runs it: the targets from a snapshot, its own random draws, a BETA whose step is GDScript's left to the
  main thread). `SwarmCore.async_start` hands them to a thread of the swarm's own, which opens them and works ranges
  with the passes' threads; `async_finish` joins and replays their queues. Not beside the frame: the slots and the
  pairs, the wall's pass, the animation and all the swarm's GDScript (they need the main thread or come after it).
- **Where in the frame** (not as planned: found by the verify): started after EVERY node's physics tick, not at the
  end of main.gd's (a node under it with the last physics priority, `Swarm.AsJoin`); joined straight after main.gd's
  `_process`, not at the top of the next tick. The frame code of the nodes under main.gd writes BETA: the wall's site
  fires its guns, feeds and sets story prey in its `_process`, the swarm settles its corpses in its own, a debug
  scene's physics tick moves BETA after main.gd's. So the passes are out while main.gd's own `_process` runs (the
  cockpit, the cameras, the view: ~0.5-1 ms, the passes take 0.1-0.2) and nothing else. If two ticks run with no
  frame between, main.gd joins at the top of the second (no gain that tick, nothing lost).
- **The tick's head moved with it:** what break off and wake, the clock, the targets' cache and the attention budget
  (`Swarm._tick_head`, cut out of `update()`) run at the end of the tick, for the next tick's step. `update()`, in the
  middle of that tick, goes straight to the slots and the pairs. So the step runs on the targets as the tick before
  left them (a tick, 1/60 s, staler than before), its bites and swings land at the join instead of mid-tick, and the
  building push is applied after the rest of the tick instead of inside the swarm's (a pushed BETA is drawn where
  the push put it a tick later than before).
- **Whatever must touch a BETA while the passes are out joins first** (`Swarm._as_sync`, one `if _as_busy` in `hit`,
  `_die`, `_place`, `_gput`, `_gdel`, `mass_strike`, `kill_latched`, `story_prey`, `_soa_add` and the store's
  setters). That is the safety net, not the design: a script that writes a BETA's array row or Dictionary directly
  from the window is not caught (a worker reading a Dictionary the main thread is adding a key to can crash). Host
  only, and off while guests are connected (their calls land between the ticks).
- **`--swarm-thread-verify` for it:** at the join both passes are run again as one range on the main thread from the
  state they began on and compared exactly, and everything they read that is not theirs to write (the formations, the
  BETA's other rows, the targets' cache, the grid, every active BETA's Dictionary) is summed at the start and again at
  the join: `SWARM ASYNC: joined early N times ...; joins at which what the passes read had changed under them: ...`,
  with the caller's stack for the first early joins and the keys of a Dictionary written. This is what found the three
  intruders above; it is the check to run on any mission before turning the flag on for it.

**Checks (05e99e258):** quick_check PASS; `seawall_breach --swarm-parity --store-check --wing-pick-parity` PASS all
three (with and without the flag: the parity run steps in GDScript); `--swarm-thread-verify` without the flag PASS
(3,960 split building pushes); with `--swarm-async`: the breach scene PASS (12,957 passes run again, 0 different, 0
early joins, nothing changed under them), the whole mission PASS (87,021 passes, 9.3 million BETA steps, 0 different,
0 early joins, nothing changed), `gun_range_beta`, `play_seawall`, `ff_first_fight` PASS. `play_beachhead`,
`play_laserjagd` and `play_intro_sim` ran 45 s without a BETA breaking off: **no other mission's fight has been run
under the verify.** No SCRIPT ERROR and no crash in any run of this build.

**Measured (05e99e258; B the default, D `--swarm-async`; one run at a time):**

| The whole mission, sub-laps on, 700-1000 s, D B D D B D | swarm | physics + process | late 480-990 | the breach beat | the wing lost in 480-990 (pilots) |
|---|---|---|---|---|---|
| D, 4 runs | 1.358 (1.27-1.44) | 6.25 + 4.57 | 12.33 (12.01-12.99) | 12.99 | 1.46 |
| B, the 2 runs between them | 1.496 (1.47, 1.52) | 6.99 + 4.15 | 12.02 (11.93, 12.10) | 12.41 | 1.69 |
| (stage 1's runs, earlier in the day: B 4 runs / A 4 runs) | 1.596 / 1.877 | 7.88 + 4.94 / 8.24 + 4.70 | 13.29 / 13.10 | 14.47 / 14.06 | 0.94 / 1.78 |

- **The swarm's section: -0.14 ms a frame** against the default the same evening (every D run under both B runs).
  In D it is the head 0.49 (`swarm.as.head`: what break off, the targets' cache, the attention budget: the half
  millisecond of GDScript that was between the laps in stage 0's table), the start 0.10 (`swarm.as.start`: the
  buffers, the snapshot, the push's cells), the join 0.17 (`swarm.as.join`: all of it the replay, `swarm.as.wait`
  0.000: the passes were always done by the join) and the rest of update() as before. The passes themselves are
  0.19 ms a tick on the swarm's threads (`swarm.as.job`).
- **The frame's total shows no gain.** The whole mission: the late mean and the breach beat are 0.3-0.6 higher in D
  than in the two B runs, inside the runs' spread (D 12.0-13.0) and with two B runs to stand against. The breach scene
  unprofiled, the 150 s mean, 15 runs of the three side by side: A (`--threads=off`) 11.08 (10.89 / 10.90 / 11.46), B
  10.89 (six runs, median 10.70), D 10.93 (six runs, median 10.89). So D is level with the default there, B about 0.2
  under A. With the sub-laps on, the same scene: the swarm's section A 1.00, B 0.95, D 0.78 (one run each).
- **Why the section's 0.14-0.17 does not reach the total** was not measured. What moved: the replay and the head are
  still the main thread's; and every row the passes wrote is in another core's cache when the main thread's own
  systems read the BETA next (stage 1 measured that from the other side: the split step's ranges 2-3 times slower in
  their memory-bound parts).

**So: built, verified where it was run, and not a measured gain in frame time; it stays off.** What it would take to
turn it on: a gain shown in the totals (more runs here, and a run on a weak PC, which is who it is for and was not
tried), the verify run through every mission's fight, and a look at the two things that changed for the player (the
step a tick staler on its targets; a pushed BETA drawn a tick later).

## 6. Stage 3: the evacuation (its crowds in C++, its HUD and the razing made cheaper)

Stage 0's whole-mission profile at the breach (the helper's 3 runs, `--cpuprof-all` from 700 s): the evacuation 1.0 ms
a frame = the crowds 0.49 (their walking ~0.35, the bus stops' queues and buses ~0.15), `evac.rest` 0.21 (the HUD),
`evac.pressure` 0.20 (`evp.raze` 0.14 of it), the Fort-class in the town 0.06, everything else ~0.03.

**What:** the crowds' per-tick work leaves GDScript: Evac._crowds_tick's loop over the clumps (the walk along each
path, the far crowds' skipped ticks, the timers, the check for BETA close by) and EvacCrowd's figure writes (the cheap
shift and the full re-lay into the MultiMesh buffer, in its `_process`). The clumps' hot fields go into packed arrays
(a small crowd store, as THE BETA STORE did), a C++ pass runs over them, and the main thread replays what came out.

**Measure first** (stage 0's whole-mission profile, or a run of its own): `evac.crowds` holds the bus stops too
(`evac.stops_up` / `stops_queue` / `stops_bus`: the queues and the buses, which are allied vehicles), so the crowd
loop's own share is `evac.crowds` less those; the figure writes are EvacCrowd's `prof_ms()` (`--prof`), outside the
CPUPROF sections. If the loop and the figure writes together come to under ~0.25 ms, stop here.

**How:**
- Accessors first, then the hot fields (position, yaw, state, path index, speed, the timers, latched, people) into
  arrays; each clump's path into one flat array with offsets.
- The C++ pass: the step, the skipped ticks, the timers, the BETA check against EvacStops' grid of the BETA (handed over
  as arrays: no calls into Swarm from C++), and the figure buffer.
- What it can't settle alone goes into a queue, replayed on the main thread in clump order: arrived (at the stop, the
  square, down the stair), ran from BETA (the new path: `_run_from` / `stops.run_to` stay GDScript), gnawed
  (`_crowd_hit`), trapped (`_trapped_tick`), the square breaking. Most ticks most crowds just walk: the queue is short.
- The crowds' entries in the allies' registry (the `Crowd` proxies the BETA go for) take their positions from the
  arrays in the same replay loop.
- `--crowd-parity`: both paths every tick, positions / yaw / states / the figure buffer compared exactly.
- Then onto a worker beside the frame, as stage 2 (the crowds read last tick's BETA). Most of the gain is the C++
  itself; the worker is the extra.
- Online: unchanged (the host runs the crowds; guests get `_live()`'s picture).

**Expected:** ~0.3-0.5 ms at the whole mission's breach, to be fixed by the measurement above (the 0.55 ms there
includes the buses). **Risk:** low to medium (the arrivals and flights have many branches). **Effort:** small to medium:
one loop of ~250 lines and the figure writes; much less than the allies'.

**The evacuation's other two big parts** (the Developer, 2026-12-08: "fold in"). No threads; they can go first.
- **The HUD (`evac.rest`, 0.21 ms):** every tick `_hud()` builds the evacuation panel's Dictionary afresh (~20 entries:
  `_road_aboard()`, `_walking_people()`'s walk of every clump, `_next_convoy()`, `sq_name()`) and moves the crowd murmur
  to the nearest stop (`stops.focus` / `stops.near`); `_board_hud()` walks the clumps again and formats the BOARDING
  note. Those numbers change a few times a second at most: rebuild at ~10 Hz (or when a count changes), one walk of the
  clumps for both (the crowd store keeps the count), the murmur at the same rate. Sub-laps first (`evac.hud` /
  `evac.board` / `evac.smoke`) to confirm where the 0.21 goes. The words on screen stay as they are. Expected ~0.1-0.15
  ms.
- **The Destroyer-class razing the town (`evp.raze`, 0.14 ms, worst 2.5):** each Destroyer-class near the town, on its
  own tick every 0.5 s, takes the props under it (`Game.props.hits`), then calls `hits` again for each standing building
  inside that loop (`Game.props.hits(p, BAT_REACH, 120.0).has(id)`: once, before the loop), then tests every clump with
  a string match on its state (the crowd store's arrays instead); the twice-a-second gather reads each Destroyer-class
  through its Dictionary (the store's `_cur` arrays instead). Expected ~0.05-0.1 ms and a lower worst tick.
- The evacuation panel's share of `hud_draw_over` / `hud_draw_static` (0.5 ms between them, every HUD element) to be
  measured too; nothing planned for it yet.

**Stage 3 in all:** ~0.45-0.75 ms at the whole mission's breach.

**As built (2026-12-09, branch worktree-agent-a8f06506ef6c8c9f4: ddb7497cf A, 676d0c8a4 B, 9f3bb4575 C, af348a838 D).**
Each part on by default with its own switch back to the old code: `--evac-hud-every=0`, `--raze-old`,
`--crowd-list=off`, `--crowd-native=off`.
- **A, the sections:** `evac.rest` split into `evac.smoke` / `evac.hud` / `evac.board`; `evac.cloop` (the clumps' loop),
  `evac.cchk` (its BETA checks), `evac.figs` / `evac.lod` (EvacCrowd's writes and LOD choice), `evac.cs_step` /
  `evac.cs_defer`. Starting split at the breach (5 runs): the loop 0.34, the figure writes 0.16, the HUD 0.21, the
  razing 0.19.
- **B, the HUD:** the walked counts (people on foot, aboard, the sea line, the murmur's stop) every 0.1 s or at once
  when a ledger number moves; the clocks, the alert and its age, `next` and `lull` per tick as before; one walk for the
  panel and the BOARDING note. No text changed. `--evac-hud-parity`.
- **C, the razing:** the gather off the store's arrays by id; `hits(p, BAT_REACH)` once per go; the crowds from the
  list of those still in play with a square test first. `--raze-parity`.
- **D, the crowds:** the finding was that `Evac.clumps` never shrinks (430 of 460 gone by the breach, every walk still
  visiting them): the crowd tick, the HUD count and EvacCrowd's writes now walk only the clumps in play. Then
  `CrowdStep` (native/swarm/src/crowd_step.cpp): one call a tick over packed rows mirroring the clumps' Dictionaries
  does the skipped far ticks, the standing queues and the plain steps; any tick that draws a random number, makes a
  path or moves the ledger is handed back and runs as before (`Evac._clump_tick`, the old loop body), in clump order.
  The Dictionaries still hold everything other code reads; code that writes a clump outside its tick must call
  `Evac._touch(c)` (`--crowd-parity` catches a miss, a normal run does not). Not done: the plan's full crowd store, a
  worker thread, the figure writes in C++.
- **E, the leftovers (a9d4b84d3):** a guest found each of the host's crowds once a second by a walk of every clump (late
  in THE SEAWALL ~30 live of ~460, so ~13k reads, a spike once a second); now an index by id. The last call's and the
  quay's counts of people on foot walk the list of clumps in play. `--crowd-list=off` / `--crowd-parity` as D; not timed.
  `_fort_one` (every 0.5 s) and `_stomp_tick` (human feet down) still walk every clump: too rare to matter.

**Measured** (the whole mission, `--cpuprof-all` from 700 s, run alone and alternating; 5 runs old paths, 4 new):

| ms a frame | old | new |
|---|---|---|
| the evacuation, its sections summed | 1.24 | 0.67 |
| `evac.cloop` / `evac.hud` / `evp.raze` / `evac.figs` | 0.34 / 0.21 / 0.19 / 0.16 | 0.17 / 0.03 / 0.10 / 0.04 |
| `mission` | 2.14 | 1.69 |
| the frame less the wingmen and the model | 10.73 | 10.15 |
| late mean (480-990 s) / the breach beat (710-850 s) | 12.82 / 13.91 | 12.76 / 13.41 |

The frame totals move less than the wing's survival does (the `model` section alone 0.59-1.39 ms between runs). The
breach debug scene, unprofiled, 4 runs each: 11.48 / 11.50 ms, no change (the evacuation is small there).

**Checks (af348a838):** quick_check PASS; `seawall_breach --swarm-parity --store-check --wing-pick-parity` PASS; the
whole mission with `--crowd-parity --evac-hud-parity --raze-parity` PASS (1.29 million clump ticks answered in C++
and compared, 0 different); the same three on every evacuation kind, 0 different: by bus stop (seawall_breach,
seawall_evac_stops, seawall_evac_close, seawall_overrun), the muster (refugee_town_hold, refugee_two_fronts,
refugee_bridge, refugee_last_convoy), by sea (refugee_minato_ships); the 14-scene batch rc 0, no SCRIPT ERROR;
regress `--since 5e9b59afc` PASS (smoke_story_02 STILL). Left: the guests' path is unchanged by construction; all
runs headless (the MultiMesh upload costs nothing headless); what remains in `evac.cloop` is mostly the ticks handed
back (BETA checks, arrivals, paths); `_last_tick`, `_stomp_tick`, `_fort_one`, `_walking_near` and `evac.stops_bus`
(0.13) still walk every clump.

## 7. Stage 4: the allied units (planned as threaded C++; built as cheaper walks, no threads, no C++)

**What:** the allied units' per-unit work (`ally.drive` ~0.5 ms, `think` ~0.25, `place` ~0.1, `walker` ~0.1) moves into
packed arrays (an ally store, like the BETA's) and a C++ pass over all units across the workers; the main thread then
applies the results to the units' nodes in one loop.

**How:** the same steps as THE BETA STORE, smaller: accessors first, then the hot fields into arrays, then the C++ pass,
each with a parity flag against the GDScript path. Target picking is already C++ (AllyPick). Weapons, crews, sounds
and effects stay GDScript on the main thread.

**Expected:** ~0.6-0.9 ms at the breach. **Risk:** medium; **effort:** the largest of the four (a port).

**As built (2026-12-09, branch worktree-agent-a5ebf75dc5cfabb6f: 72a0915af A, 33495204d B; C not built).** No threads
and, in the end, no C++ (C, below). B's walks are on by default, each with its own switch back to the old code:
`--ally-targets=old`, `--ally-crew=old`, `--ally-cling=old`, `--ally-solids=old`, `--ally-loop=old`; `--ally-old` all of
them.
- **A, the sections:** sub-laps in the tick: `ally.dr.parked` / `ally.dr.move` (the `_drive` calls of the parked and of
  the moving; the movers' `ally.dr.shoulder` / `ally.dr.ground` / `ally.dr.up`), `ally.guns` (the second loop; its
  wrecks `ally.wreck`), `ally.solids`, `ally.clingers` / `ally.al` / `ally.proj` / `ally.arty` (of `ally.misc`) and
  `ally.targets` (`swarm_targets`, charged to the swarm's section; `clinger_points` is in `net`'s). `--ally-census`:
  every 20 s who is there (alive, parked, moving, never moving, asleep, LOD, wrecks still burning, the registry's slots
  by kind) and each type's us a tick (brain, drive moving / parked, guns). `--cpuprof-nosub`: `--cpuprof` with the
  top-level sections only. The sub-laps cost ~0.35 ms of the allies' ~1.35 by themselves, so the A/B's totals come from
  runs without them.
  Who, at the whole mission's breach: ~117 vehicles alive, 81-84 parked (35-37 of them THE SEAWALL's posts), 22-24 that
  never move, 9-14 on the move (mostly the evacuation's cars and supply trucks), ~60 buses, cars and trucks with no gun;
  the registry's ~700-750 slots half empty (crowds long gone). Per tick (`--ally-census`, old paths, 720-840 s): the
  brains 0.20 ms (10 calls), the movers' `_drive` 0.14 (6 calls, ~25 us each), the parked 0.05 (49), the guns' calls
  0.50 (55 calls: the posts 0.14, the buses, cars and trucks with no gun 0.17, the tanks and IFVs 0.09, the A-10 0.09).
- **B, the walks:**
  - targets: `swarm_targets` walks the registry's living entries (`_tg_list`, made again only when the registry
    changes), each one's kind settled once (a vehicle, a defence's or the wall's unit: typed reads), not every slot
    with an `is` and an `in`.
  - crew: `_crew` walks the vehicles and, of each one's figures, only those due this tick, not every figure.
  - cling: `_clingers` / `clinger_points` walk the A-10s and the vehicles with Tank-class on them (`_cl_ids`, kept by
    `Unit.latched`'s setter).
  - solids: from the vehicles that have one (`_solid_ids`).
  - loop: `update()`'s two loops walk `_act`, the vehicles with anything to do (alive and awake, or a wreck still
    burning), made again when one is added, destroyed, put to sleep or woken; a parked one's `_drive` (its one line)
    inline; a vehicle with no gun, no weapon and no legs (`plain`: a bus, a car, a truck) skips the guns' calls and is
    only placed when it moved.
  `--ally-parity`: every old walk beside its new one, every tick, compared exactly; a parked vehicle's real `_drive`
  and a plain one's guns' calls run as well and must change nothing. ALLY PARITY at exit.
- **C, C++ for the per-unit maths: not built.** After B, what it would take is under the ~0.2 ms bar at the whole
  mission's breach, even with the sub-laps' own cost in the figures. The movers' `_drive` is 0.16 ms (~6 calls a tick,
  ~26 us each): the ground under them 0.07 (`ally.dr.ground` / `ally.dr.up`: `_ground` each step and four more every
  fourth tick for the tilt, the heightmap, THE SEAWALL's walkway, the bridges' decks, the carriers' pads and the
  landing craft, all GDScript, which C++ can't take without porting all of those), so C++ would get the steering and
  the shoulder test, ~0.09 with the sub-laps' cost in it. The armed vehicles' guns' calls (`_aim_guns`, `_weapons`'
  timers, `_place`: 25-35 calls a tick) are 0.19 together, and packed rows for them would mirror ~15 of a Unit's fields
  written by the brain, the firing, the damage and the wrecks: the upkeep would take back a third to a half of what
  C++ saves. The rest of the allies' ~0.9 ms is spread thin: the brains 0.20 (their BETA walks C++ already,
  AllyPick), the registry walk 0.13, the crew 0.13 (presentation only, the figures already in packed arrays: the
  likeliest C++ next, ~0.1 to gain).

**Measured** (the whole mission, run alone and alternating, nothing else running; 4 runs old paths and 3 new with the
top-level sections only, 2 and 2 with every sub-lap; a fourth new run had other Godot runs beside it and is left out):

| ms a frame | old | new |
|---|---|---|
| `allies`, top-level sections only | 1.02 | 0.90 |
| `net` (`clinger_points`) | 0.031 | 0.013 |
| with every sub-lap: `allies` / `ally.targets` (of `swarm`) | 1.37 / 0.19 | 1.09 / 0.13 |
| ... `ally.guns` / `ally.drive` / `ally.crew` / `ally.misc` | 0.53 / 0.51 / 0.15 / 0.10 | 0.37 / 0.48 / 0.13 / 0.05 |
| the frame less the wingmen and the model, top-level only | 9.72 | 9.85 |
| late mean (480-990 s) / the breach beat (710-850 s), top-level only | 12.02 / 12.76 | 11.75 / 12.79 |

The wing lost 2, 2, 1, 0 pilots in the old runs and 2, 2, 3 in the new; the frame totals move with that and with the
model section (0.58-1.53 ms between runs), not with the allies. Counted without the sub-laps, B saves ~0.15 ms at the
breach (`allies` 0.13, `net` 0.02, the registry walk a few hundredths more), against the plan's 0.6-0.9 for the port:
the allies' cost is GDScript spread over many small calls, with no hot spot for C++ to take. The breach debug scene,
unprofiled, 4 runs each: 11.22 / 11.06 ms (runs 10.35-12.24, no pilot lost). `play_line_cull` and `play_beachhead`
(2 runs each, top-level sections from 20 s): `allies` 0.48 / 0.48 and 0.66 / 0.67, no change (few vehicles, all awake
and armed: the walks were never their cost).

**Checks (33495204d):** quick_check PASS; `seawall_breach --swarm-parity --store-check --wing-pick-parity
--ally-parity` PASS (ALLY PARITY 9,000 ticks of each walk, 405k parked drives and 273k plain guns' calls, 0
different); `--ally-parity` on the whole mission (60,001 ticks, 2.86 million parked drives, 1.81 million plain, 0
different) and on lj_line_engaged, play_beachhead, play_line_cull, refugee_two_fronts: PASS; the 14-scene batch rc 0,
no SCRIPT ERROR; regress `--since f2dd1265c` PASS (smoke_story_02 STILL, audit_radio_audio KNOWN, smoke_hive flaky:
passed alone); two players on THE SEAWALL's breach (`--beat=town_breach` on both): ALLY PARITY PASS on the host, no
SCRIPT ERROR on either. Only the host runs the allies' brains; the guests' puppets are unchanged.

## 8. Not threaded

- Fort-class (0.6 ms): a handful of units; the cost is animating their bodies, nothing to split.
- Cockpit (0.5 ms): screens, gauges, animation: drawing work.
- Weapon effects and sounds: scene work by nature.
- The evacuation's other parts (convoys, buses, the escort, alerts, radio): scene work, and small (~0.15 ms together).
- The wing (~0.9-1.5 ms, `wing.all_updates`): a candidate for later, not planned here. Each wingman's update is one
  function that mixes the decisions, the scans, the move, sight traces, shooting, effects and the model's pose, reading
  and writing the leader, the BETA, the bombing and its model in the same tick; threading it means untangling that
  first. The way in is per part (its `wing.*` sub-sections) into C++, as the picking already is (WingPick, WingGrid).

## 9. Order and checks

1. Stage 0 (half a day). 2. Stage 1 (+1b). 3. Stage 2. 4. Stage 3 (the crowds). 5. Stage 4 (the allies).

Each stage: quick_check; `seawall_breach --swarm-parity --store-check --wing-pick-parity`; its own verify flag; the
14-scene batch; regress; then the A/B run alone and alternating builds (the breach scene and the whole mission's late
part, 4+ runs each, with each run's wing survival noted: it moves a run by ~0.8 ms a pilot).

**All four together:** ~2.5-3.5 ms off the whole mission's breach (14 -> ~10.5-11.5 ms), more on PCs with more cores
than the main thread can use today.
