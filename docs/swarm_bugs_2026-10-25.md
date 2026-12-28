# The BETA that stand still: root causes and fixes (2026-10-25)

The Developer, 2026-10-25: *"I'm still finding quite a lot of bugs with BETA just hanging out running on the
spot, not updating."* The reports behind this pass:

| Report | Note | Snapshot |
|---|---|---|
| 2026-10-24 #2 | "destroyers are moving through the forest, in reality they should be levelling trees as they move" | 20261024_195527 |
| 2026-10-24 #4 | "some beta bugged here, not moving, not sure if dead" (Kitayama, A, seed 3584997663) | 20261024_201938 |
| 2026-10-24 #5 | "laser class don't appear to ever move, they should try and stick with their groups when possible" (coast) | 20261024_202502 |
| 2026-10-25 #4 | "beta wave not moving right here" (coast, B, seed 3150510982, kill_done) | 20261025_075540 |
| 2026-10-25 #6 | "2 destroyers stopped moving here" (same sortie, exit_sd_hold) | 20261025_080016 |
| 2026-10-25 #7 | "destroyers need collision with each other or something" | 20261025_080039 |

The swarm is `scripts/swarm.gd` (host-authoritative; the clients draw puppets from snapshots). The tunnel swarm
(`scripts/tunnel_swarm.gd`) was not touched.

## How they were found: the stall watch

`scripts/stall_watch.gd` (`--stall-watch`, or the SWARM BEHAVIOUR SOAK scene) samples every creature
`SAMPLE_HZ` (3) times a second, a rotating slice a tick, and flags:

| Cause | What | Thresholds |
|---|---|---|
| `spot` | its gait (the shader's walk / run cycle) plays but it doesn't move or turn | per class: Tank 1.2 m / 3 s, Soldier 1.0 / 3, Grappler 1.5 / 3, Destroyer 3.0 / 2.5; a turn of 0.6 rad counts as a move |
| `goal` | it has somewhere to go, is far from it, and stands | hunt / creep / vanguard: Tank, Soldier, Destroyer 8 s, Grappler 10, Laser 12, further than 45 / 30 / 60 / 90 / 60 m from it; keeping with its herd (or a Laser-class with its group): 20 s further than 60 m from its place; a Grappler behind its claws under fire (or reeling from a parry) 30 s |
| `state` | a passing state that doesn't pass | coiled for a leap 3 s, in the air 8 s, mid-swing 10 s, knocked down 25 s, a Destroyer-class's charge wind-up 3 s |
| `dead` | dead but still in the active list | 2 s |
| `nogoal` | active with nothing to do while there are targets | 6 s |
| `overlap` | a simulated Destroyer-class within 0.55 x D_SPACING (18 m) of another (active, dormant or in a mass) | 1.5 s |
| `ground` | off the terrain by more than 6 m, not in the air, on a hull or mid-swing | at once |
| `lod` | active but not stepped | 1.5 s |
| `dormant` | a statue (not simulated) within 300 m of a pilot while the swarm has room (under WAKE_CROWD) | 6 s |

Allowed: a Laser-class standing (it has no gait of its own here; one left behind by its group is a `goal`), a
creature in its formation's mass (the formation moves it), one keeping with a herd that stands, at its place.

Each flag prints a `STALL` line (id, class, state, goal and how far off, position, how long, its LOD step, its
last four states) and the first flag of each class / cause / goal has its next six thinks printed (`STALLTRACE`:
target, move, place, speed, flags) and its separation pushes. At the end (`Swarm._exit_tree`): `STALL WATCH PASS
/ FAIL` against `--stall-budget=n` (default 0), the worst eight, and `stall_watch.json` / `stall_watch.log` (every
flag) in `--stall-out=<dir>` (default `user://stall_watch/<time>`). Windowed, a red marker floats over every
flagged creature and the first six flags save a screenshot there. A bug note (Delete) filed while the watch is on
lists the BETA stuck right now (BETA section: "Stall watch", and `beta.stalls` in state.json).

Cost: about 3 x creatures / 60 samples a tick (~250 at 5,000 BETA), a handful of dictionary reads each; off unless
asked for.

## The root causes

### 1. Let go mid-stride, they ran on the spot for good (the big one: 864 of 877 `spot` flags on the first replay)
`_activate_forget` lets broken-off individuals far from every pilot (or past MAX_ACTIVE: crowded) go **dormant**:
no longer stepped. Their gait is the shader's, run off the clock from what their last step wrote (the Tank-class's
run level `alv` 0, the Soldier-class's walk, a Grappler's charge cycle `G_RUN_Z`, a Destroyer-class's stride
`gq`), and nothing wrote a standing pose when they were let go: so one let go mid-stride ran on the spot where it
stood, in full view, for as long as it lay dormant. KEEP_R (keep them simulated in a human's sight) only holds
while the swarm isn't crowded (KEEP_CROWD), and in every playtest it was: 1,000+ loose within a kilometre.
A Destroyer-class's flinch (`_d_flinch`, a dormant one shot) also rewrote its gait from `pv`, its last step's
speed: its old stride came back.
**Fix:** `_rest_pose` (the same standing pose as a formation at a stand, `_mass_pose`; a Destroyer-class's speed
and stride zeroed) whenever one goes dormant; the flinch uses its speed `v` (0 at rest). A Grappler woken again
gets its own gait back (`_g_turn` forced).

### 2. A far allied unit "was its target": no herd keeping, Destroyer-class braked for good, the rest thrashing
Target selection (`_behave`): an unclaimed creature may hunt any allied unit (the line's units are everyone's
objective), weighted by distance only. On the coast the nearest unit was 3.8-5.6 km off, so every unclaimed one
"hunted" it instead of keeping with its herd. A Destroyer-class out of its charge's reach (`D_CHARGE_R` 800 m)
brakes to a stand in `_charge` and stood there braked for good (`goal hunt (3801 m off)`, 24 at once). The small
ones walked off alone toward the line, and worse: `_nd` (what `_activate_forget` measures) was the distance to
that far unit, while what woke them (`_activate_dormant`) was the nearest pilot: woken, forgotten 0.2 s later,
woken again... every second (the history column: `active/hunt; dormant; active/hunt; dormant`), each time left
dormant mid-stride (cause 1).
**Fix:** an allied unit further than its kind would go after anything (`D_CHARGE_R` for a Destroyer-class,
`ATTN_LOSE_R` for the rest) is its herd's business: it keeps with its herd (no pilot at all: the far unit stands in
for the "nearest pilot", no creep). `_nd` is then the pilot's distance: wake and forget agree.

### 3. The Soldier-class stood walking past ANIM_R
`_anim_step`: the Soldier-class's standing level (3, searching) was only checked within `anim_r` of the local
pilot; further off a Soldier that stopped (its place in a standing herd, waiting its turn) kept its walk cycle.
The Tank-class had the same check at every range. **Fix:** at every range (the bite / climb levels still only near).

### 4. The Grappler-class at its place in a standing herd kept its charge cycle
A broken-off Grappler's shader z carries `G_RUN_Z` (its charge cycle) whenever it isn't braced against a prey;
keeping with a standing herd it reached its place and stood with its legs running. The same hunting: planted behind its claws under fire (`gg`, the guard: it holds its ground) or reeling
from a parry (`pst`), it doesn't move and its charge cycle ran on. **Fix:** `gst`: at its place (`_herd_move`, no
move) or stopped by its guard / a parry it stands on guard (`G_BRACE_Z`, the braced pose); off again the moment it
moves.

### 4b. Pressed on at its place in a crowd (found by the sweep's replay)
Keeping with a standing herd, a creature walks to its place until within ~0.7 m of it (`want` under 0.4 m/s).
In a crowd the ones at their places round it shoulder it off (`_separate`) a few metres short: it pressed on at
6 m with its legs running, held there for good. **Fix:** `HERD_SETTLE` (Tank 4 m, Soldier 3, Grappler 10, Laser
4; a Destroyer-class has its own `ATTN_D_HOME`): that close to its place, its herd standing, it is there.

### 4c. Let go dormant at its place, its formation walking on through it
`_activate_forget` lets one far from every pilot back into its mass (`_rejoin`) only with no target within
`ACTIVE_R` + 60 m of its place (else `_activate` would break it off again at once); a target 340-400 m off (a unit
on the line) left it dormant where it stood, at its place, and its formation marched on through it (the replay:
a Destroyer-class of formation 8 walking through two it had left dormant at the line). **Fix:** at its place in
an awake formation and kept out of the mass only by that margin, it stays simulated, keeping with its herd (while
the swarm isn't crowded: `KEEP_CROWD`).

### 5. The Laser-class never moved (report #5)
A Laser-class breaks off its formation's mass within `LASER_ACTIVE_R` (520 m) of a pilot. Broken off, `_behave`
gave it no move at all (`KINDS laser speed 0`): it stood where it broke off while its formation marched on (the
report: groups 3.2 km out, their herds at 2.8 km, moving 24 km/h). When the pilots went it was let go dormant,
never back into its mass (`_rejoin_ok` left the Laser-class out). **Fix:** `_laser_follow`: a broken-off Laser-class
walks after its place in its formation's mass (as `_herd_move` keeps with a herd: its place, led by the formation's
travel `av`, at most `LASER_FOLLOW_V` 9 m/s; a herd on the march makes ~7), and stands only while it irradiates
(LaserNet's charge or a beam: `lfs`). It goes back into its mass when no target is within `LASER_ACTIVE_R` + 60 m
of its place and it's within 60 m of it; until then it stays simulated (never a statue: a dozen at most). Its walk
is drawn (`_laser_write`: z from `lv`; a client estimates `lv` from the snapshots' motion). The mass's Laser-class
walk at the formation's measured travel too (a formation a story driver moves by hand has no `vel`: they slid along
standing). LASERJAGD is unchanged: the Laser-class are still the groups' (the SL counts groups), still where their
wave is, only no longer left behind by it.

### 6. Destroyer-class through Destroyer-class (report #7)
`_separate`'s Destroyer pair push was soft: 3/s a side of the overlap, at most `SEP_MAX_V` 24 m/s of movement:
one charging at 50-60 m/s ran ~17 m into another before the push could hold it, at full stride. Only active ones
took part (the mass's and the dormant ones were air), and the six-pushes-a-tick neighbour cap let a packed column's
soft pushes starve the deep ones. **Fix:** a body (`D_BODY` = 2 x 12 m): closer than that the overlap is taken out
at once by their masses (up to `D_HARD_V` 90 m/s), the one closing gives up its closing speed (`c["v"]`: its
stride slows with it, no running on the spot pressed against another), never capped; the standing ones near an
active one (its formation's mass, the dormant) are in the pass as fixed anchors (`_d_anchor_list`, every 0.2 s,
within `D_ANCHOR_R` 90 m). Against an anchor only the body counts: as a spacing partner (the soft 33 m push from
a fixed point) two standing ones 50 m apart held a charge between them nose-on at full stride (the soak's
STALLTRACE: `pair with #990 destroyer (mass 1000, anchor) at 25.8 m`, `separation moves it (-0.31, 0.89)`, every
tick). Two far off on the think-rate LOD (stepped on different ticks) each take the whole overlap on their own
tick (half each let them sink into one another between steps), and the separation pushes each one on the ticks
it is stepped (its think rate as `update()` picks it: by `_lod`, a charging one's own rule; by `_nd` alone a far
charging one was pushed every sixth tick while stepped every third, and pressed against another it strode on the
spot).

### 6b. The vanguard's jam at the line (found by the soak)
The Destroyer-class vanguard (`_activate_destroyers`, `c["lp"]`) runs at a point on the line (`line_pts`, 120 m
apart) and lets it go within 40 m. Several on one point: the first there stands on it, the rest pressed into it
from behind, braked by the body contact each tick and accelerating again in the next step (a stride at ~0.6 m/s
ticking over on the spot: 57 flags on the Kitayama replay, 30 Destroyer-class at once). **Fix:** pressed against
another for `D_BLOCK_T` (1 s) (`c["dbk"]`, counted by the separation pass: a body contact closing, or the crowd's
spacing pushes taking back half its step or more, head on), a Destroyer-class swings `D_BLOCK_SWING`
(0.9 rad) off its way, round the one in front (`_charge`, every goal), and the vanguard's line point counts as
reached within `D_VG_ARRIVE` (160 m) (the line's units draw it on from there, as at 40 m); under 1 m/s its stride
stops (`_d_gait`: q 0).

### 7. A charging Destroyer-class held nose-on by a Grappler (report #6, "2 destroyers stopped moving here")
A Grappler mid-swing or knocked down is an anchor in `_separate` (`M_ANCHOR`, 1,000: it doesn't budge). A
Destroyer-class charging into one was pushed back its whole step every tick, at 61 m/s, its stride running on the
spot for good (STALLTRACE: `move (22.9, -56.7)`, `separation moves it (-0.38, 0.94)`, position unchanged).
**Fix:** a Destroyer-class against a Grappler: their own masses (10 and 4), whatever the Grappler is doing: it gives
way.

### 8. Broken off at the formation's middle height
`_activate`, `_activate_lasers`, `_activate_destroyers` put a creature breaking off at `bp.y`, its formation's
centre height, not the ground where it stands; until its first move it floated or was buried (the `ground` flags:
Destroyer-class winding up 20 m in the air), and a Laser-class's eye was at the wrong height for its sight lines.
**Fix:** `Terrain.height` where it stands.

### 9. The Destroyer-class went through the forest (report #2)
Nothing of the swarm touched the props. The props already had the knock-down path (the TSF's own:
`Props.break_prop`: the stump, the fall the way it was pushed, splinters, the crash; `Net.send_prop_break`: every
client fells the same tree, nothing new on the wire). **Fix:** `Swarm.fell_trees` (host, once a tick from main.gd):
each Destroyer-class on the move fells the trees and poles under its body (`Props.trees_at`: a new query on the
12.5 m sub-cells, `D_FELL_R` 9 m, trunks only, buildings stand), falling the way it goes; an active one every
`D_FELL_EVERY` (3) ticks, one in its formation's mass every `D_FELL_MASS_EVERY` (15). No protocol change.

### 10. A Tank-class hanger waited on an allied unit for good (found by the soak)
A hanger (`ROLE_HANG`) holds off at `HANG_D` (70 m) round its prey till the prey is downed, swamped, close, or it is
hit. An allied unit (a truck, a gun on the line) is never downed or swamped: it waited there for good. **Fix:**
hangers only hang off pilots; at a unit they go in. (Off a pilot the wait is the design: the watch allows it 30 s.)

### 11. The think rate between 80 and 160 m (the FPS helper's 2026-10-25 report #2 find)
At the coast sortie's `find_exact` ~300 broke off at the flight, 200+ within `LOD_NEAR` (160 m) of a pilot, every
one stepped every tick at ~20 us: 3.7-4.7 ms a tick (41 fps on the Developer's machine). **Fix:** between
`LOD_CLOSE` (80 m) and `LOD_NEAR` every second tick, gliding between (THE GLIDE: near a human it moves on at its
last step's velocity, so nothing judders); within 80 m, and any one mid-leap, coiled, swinging or down
(`LOD_BUSY`), every tick as before; a charging Destroyer-class keeps its own rule. The separation pass pushes each on
the ticks it is stepped. The stall watch doesn't flag them (it samples motion over seconds; the soak and both
replays pass with it). Measured on that scene (the find_exact beat, 90 s, `--prof`, the busiest 2 s windows,
the machine loaded by other sessions): creatures stepped per tick per active 0.44 / 0.41 before, 0.28 / 0.41 after
(the second run's crowd was mostly inside 80 m), swarm step 2.71 / 1.93 ms before, 1.62 / 4.93 ms after (that
run had 307 active against 244 / 222: the autopilot's path and the crowd differ run to run). The saving is the
80-160 m band's half: about a third of the stepping when the crowd stands off at 80-160 m.

### 12. A Grappler waiting its turn ran on the spot (the intermittent `spot` in `stall_lj_coast_report`, #1618)
A Grappler-class with a claim on a pilot 38 m off stood with its charge cycle running. 38 m is the second ring of
the attack slots (`_assign_slots`: `SLOT_R` + `SLOT_GAP`, 15.0 + 22.8 m): the Grapplers that don't fit in the first
ring wait their turn on the next, each walked to its own slot (`_rgx` / `_rgz`). At its slot it walked the last
centimetres every tick (`aim.length() / dt`), hunting, so not braced: its charge cycle (`G_RUN_Z`) ran on the spot.
**Fix:** within `G_SLOT_SETTLE` (5 m) of its slot a hunting Grappler is there: it stands on guard (`gst`, as when
planted behind its claws), and moves (its own gait again) once its slot is further than that (its prey moved, or
its turn came). Done in GDScript before the C++ port (docs/native_swarm.md), so the port copies it.

### 13. Found by the C++ port's sweeps (2026-10-26; both steps)
- **Put to sleep mid wind-up** (`ljv2_A_kitayama_4302`, `swarm_soak_1001`, `state`): `sleep_blob` (a formation the
  wing left far behind) let its creatures go dormant without `_rest_pose`, so a Destroyer-class winding up lay in its
  wind-up for good (invariant 2). **Fix:** `_rest_pose` there too.
- **A vanguard column jammed on a standing one** (`ljv2_S_coast_4401`, `spot`, failing on master too: five vanguard
  Destroyer-class at a stand 99 s against a dormant one, strides running): pressed on alternate steps, each free step
  started its time pressed (`dbk`) over, so it never reached `D_BLOCK_T` and never swung off. **Fix:** while free its
  time pressed runs down at `D_BLOCK_DECAY` (half) its rate instead of resetting. Two more on the same roll: pressed,
  its stride was the speed its step gave it (accelerating again every step) while the push held it: now redrawn at
  the speed the push leaves it (`_d_gait` in the separation's pressed branch); and its swing off went to its id's side,
  sometimes into what held it (12 s on a standing one): now away from the side it's pushed from (`dsd`, set by the
  separation, read by `_charge`).
- **The stall watch's own `lod`** (`swarm_soak_2002_coast`, a Laser-class #213, the recurring one of run 10): it had
  gone back into its mass (`_rejoin`) for ten seconds and broken off again; its last think was from before. The watch
  now counts from when it became active again.

## Not changed (and why)
- **"beta wave not moving" (2026-10-25 #4)**: in the replay the loose BETA there were causes 1 and 2 (statues and
  runners kept off their herds). The herd itself was the Laser-class group 3's screen (`ENGAGED, at a stand`): a
  formation halts once a pilot is within `ENGAGE_R` (2.6 km) and holds its ground (vel only moves one not
  engaged); a story driver (advance, creep, streams) moves the rest. Whether the screen of a destroyed Laser-class
  group should march on is a mission-design call, left as it is.
- The Tank-class mob on a downed machine (dozens pressed on one point, shoved off by the hull) churns in place:
  that is a fight, not a stall; the watch leaves a hunter within `AT_PREY` of its prey alone (Tank 12 m, Soldier
  10, Grappler and Destroyer 30).
- A formation's mass walking through a dormant Destroyer-class it isn't the owner of (neither is stepped): the
  watch counts an overlap only when one of the two is simulated. With 4c it no longer happens at a creature's own
  place; one let go far from its place can still be walked through by a formation passing that way.
- One `lod` flag (a Laser-class, active, 29 s without a step) in soak run 10, not seen again; the watch now prints
  where it was (in the active / dormant lists) if it comes back.

## The regression tests (tools/qa_sweep.py)
| Job | What it pins |
|---|---|
| `stall_lj_coast_report` | the 2026-10-25 sortie (coast, B, seed 3150510982, the Developer's picks), 560 s: STALL WATCH PASS |
| `stall_lj_kitayama_report` | the 2026-10-24 #4 sortie (Kitayama, A, seed 3584997663), 420 s: STALL WATCH PASS |
| `swarm_soak_3584997663`, `swarm_soak_1001`, `swarm_soak_2002_coast` | the SWARM BEHAVIOUR SOAK, 8 min each: STALL WATCH PASS |
| `swarm_dforest` | DESTROYER-CLASS THROUGH A FOREST: FELL CHECK PASS (at least 3 trees down) |
| `swarm_dcrowd` | DESTROYER-CLASS CROWDING (30 packed): DSEP CHECK PASS (body contacts, none one inside another) |
| `swarm_laser_march` | LASER-CLASS GROUP ON THE MARCH: LASER FOLLOW CHECK PASS (every broken-off one within 40 m of its place) |

## The SWARM BEHAVIOUR SOAK
SETTINGS > DEBUG SCENES > FPS / PERFORMANCE > SWARM BEHAVIOUR SOAK (`--debug-scene=swarm_soak`): a whole LASERJAGD
on Kitayama (forest, towns, river valleys, slopes), every class (Tank, Soldier, Grappler and Destroyer-class herds,
Laser-class groups in their waves, a Heavy Laser-class and a Fort-class: `strain:both`), the wave director's
hand-offs, the strike package shot down (the hold waves), a relief flight (`extra:help`); the story's autopilot
flies you through it (invulnerable: sim-LOD transitions as you go), the objective finishing mid-wave, and the wing's
machines knocked down (200 s, 320 s) and one ejecting (420 s): targets that go down, get up and go. Seed `--soak-seed=n`,
zone `--soak-zone=coast`. Runs headless (`--quit=480`).

## Soak results
The stall watch over the two playtest replays and the soak's three seeds, run after run as the fixes went in
(creatures flagged; `spot` dominated the first replay: 864 of 877 flags were dormant creatures in their gait):

| Run (what was in) | coast report | Kitayama report | soak 3584997663 | soak 1001 | soak 2002 coast |
|---|---|---|---|---|---|
| 1: no fix, the watch only (the coast seed, auto-rolled picks, died at 177 s) | 812 | - | - | - | - |
| 2: rest pose, far units, Laser-class follow, D-D body, ground height | 176 | - | - | - | - |
| 3: + Soldier / Grappler standing at their place | 12 | 61 | - | - | - |
| 4: + the watch's own false positives (time dormant or in the mass counted as standing) | 5 | 1 | - | - | - |
| 7: + flinch speed, D-G masses | 2 | 6 | 4 (start:pad) | - | - |
| 9: + anchors body only, LOD-split overlap | 3 | 30 | 1 | 5 | 8 |
| 10: + pressed: swing off, the line reached | 0 | 3 | 7 | 0 | 3 |
| 11: + swing held 2.5 s; the watch: reset on a new goal, the mob on its prey, Grappler gait read right | 3 | 7 | 2 | 0 | 2 |
| 12: + the Grappler's guard stands; the watch skips asleep formations | 0 | 0 | 0 | 0 | 0 |
| (the QA sweep's own run of the coast report: 2, a formation walking through Destroyer-class it had left dormant at the line; a replay: 2 Grapplers pressed short of their place) | 2 | 0 | 0 | 0 | 0 |
| 13: + HERD_SETTLE, kept simulated at its place (4b, 4c) | 0 | 0 | 0 | 1 | 0 |
| **14: + the separation at the step's own think rate** | **0** | **0** | **0** | **0** | **0** |

(Run 10's soak 2002 had one `lod` flag on a Laser-class (29 s without a step, active); never seen again in runs 11
and 12, which print the detail if it recurs: listed under not fixed.)

The soak covers the whole sortie each time: start, the push, the find, the guns, the kill, the strike package
shot down, the hold, the recall, the relief check and the way home (21 beats), with the wing knocked down at 200 s
and 320 s and 01 ejecting at 420 s. Found by the soak, not by the reports: the vanguard's jam (6b), the anchors'
spacing push (6), the Grappler guard (4).

## Performance
Measured A/B on the i5-12400, interleaved (mine, base, mine, base: the base is this commit's parent's swarm.gd,
main.gd, props.gd, debug_scenes.gd, bug_note.gd), headless, `--fixed-fps 60 --prof`, each benchmark 60 s after GO.
The machine was busy with other sessions' Godot runs throughout (`tools/perf_guard.py` against its baseline read
3x slow on both sides and timed out listing processes), so the absolute numbers are noisy; the comparison is like
for like. The swarm's own per-tick cost (`SWARM per tick`, the mean of the 2 s lines):

| Benchmark | | CPU frame mean | swarm activate | swarm step | separation |
|---|---|---|---|---|---|
| STRESS: SWARM | base | 15.9 / 21.9 ms | 0.28 / 0.61 ms | 5.07 / 6.83 ms | 0.72 / 0.75 ms |
| | **after** | **14.3 / 12.9 ms** | **0.32 / 0.31 ms** | **3.74 / 3.26 ms** | **0.74 / 0.63 ms** |
| LASERJAGD HOLD WAVE | base | 33.8 / 32.6 ms | 0.96 / 0.47 ms | 4.80 / 4.14 ms | 0.21 / 0.21 ms |
| | **after** | **20.0 / 15.9 ms** | **0.36 / 0.28 ms** | **2.55 / 1.96 ms** | **0.18 / 0.09 ms** |

No per-creature cost worth noting: the new per-think work is two array stores (`_goal`, `_thk`) and one compare
(the far unit); the Destroyer-class's body contacts and anchors ride the existing hash (a few dozen anchors);
`fell_trees` is a fifteenth of the mass's Destroyer-class and the active ones every third tick, each a sub-cell
lookup; the Soldier-class's standing check runs on the active list every animation step (as the Tank-class's
always did). If anything it got cheaper: no more wake / forget thrash (cause 2), fewer creatures cycling through
`_activate`. The stall watch is off unless asked for (`--stall-watch`, the soak); on, it samples ~3 x creatures / 60
a tick.

## The QA sweep
`tools/qa_sweep.py --only "lj_|sd_|refugee|mp_sortie_together$|menu$|dbg_wing_brawl|stall_|swarm_"` (123 jobs), then the
ones that failed again after merging master, on the final code: every job passes but `refugee_pace_sea` (its PACE
AUDIT: the AI wing's worst reaction 11 s against a 10 s limit), which fails on master as well (worst 13 s, run the
same day). Seen once in the long run and passing on the rerun: `lj_coast_55` (EJECTV2 WING 24: a wingman's pod
landed 3.6 m back), `sd_force_groups_few` (the flight withdrew before the last group), `refugee_strain_both` (the
Laser-class window skipped: the last convoy was called first). Two jobs died of script errors in the minutes the
A/B's base files were in the tree (`lj_otherwing_coast`, `refugee_hl_ships`); both pass on the rerun.

## For the C++ port
These are the invariants the tests above pin down; a port must keep every one (run the jobs against it):
1. **No gait without movement.** A creature whose gait is playing (Tank / Soldier run level 0, Grappler charge
   cycle, Destroyer stride `gq` > 0) moves `SPOT_M` or turns 0.6 rad within `SPOT_T` (stall watch `spot`).
2. **Not stepped means standing.** Whenever the host stops stepping a creature (dormant), its drawn state is its
   standing pose and a Destroyer-class's speed is 0; anything that rewrites its look later (a flinch) uses its
   current speed, never a stale one.
3. **Wake and forget measure the same thing.** The distance the forget pass compares (`_nd`) is to what the creature
   is really going for: its hunted target only if it would go after it (within `D_CHARGE_R` / `ATTN_LOSE_R`), else
   the nearest pilot (keeping with its herd). No creature alternates active / dormant faster than the pass.
4. **Far allied units are the herd's.** Beyond its kind's reach an allied unit is never a creature's own target;
   it keeps with its herd.
5. **Every active creature has a goal** while there are targets (`nogoal`), and transient states end (coil 3 s,
   air 8 s, swing 10 s, down 25 s, charge wind-up 3 s).
6. **Destroyer-class bodies don't overlap**: never closer than 3/4 of `D_BODY` (24 m) to another, active, dormant
   or in a mass; the one closing loses its closing speed. A Grappler gives way to a Destroyer-class, whatever it's
   doing.
7. **The Laser-class keep with their group**: broken off, within 40 m of their place in the mass on the march
   (`LASER_FOLLOW_V` 9 m/s), standing only while irradiating; back into the mass when out of every target's
   `LASER_ACTIVE_R` + 60 m and at their place; never left dormant while their formation is awake.
8. **Broken off on the ground**: a creature leaving its mass is at the terrain's height where it stands.
9. **The forest goes down**: a Destroyer-class moving faster than 2 m/s fells every tree and pole within 9 m of it
   (one event per tree on the wire, the props' own).
10. **Settled at its place**: keeping with a standing herd, within `HERD_SETTLE` of its place it stands (the
    Grappler-class braced, `gst`), and one at its place in an awake formation is never left dormant there while
    the swarm has room (it keeps with its herd until it can go back into the mass).
11. **Pressed, it goes round**: a Destroyer-class pressed against another for 1 s swings 0.9 rad off for 2.5 s; a
    vanguard pressed within 160 m of its line point has reached it.
12. **Think rate**: within 80 m of a pilot (or busy: air, coiled, swinging, down) every tick; 80-160 m every
    second, gliding between; the separation on the same ticks as the step.
13. **No dead creature stepped** (`dead`, 2 s), **none off the ground** (`ground`), **none left unstepped**
    while active (`lod`, 1.5 s), **no statue in a pilot's reach** while the swarm has room (`dormant`, 6 s).
