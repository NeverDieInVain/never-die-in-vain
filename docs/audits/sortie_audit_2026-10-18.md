# Sortie audit 2026-10-18: every sortie and the non-FIREFLIES missions after the airfield move

Scope: OPERATION: LASERJAGD (`hunt_laser`), THE CAPTAIN'S WING (`captain_wing`), REFUGEE EXTRACTION
(`refugee_evac`), THE MINAMIDA LINE (`story_02`), the simulator (`training`), and every variant of the sortie
modules. Out of scope: the FIREFLIES prologues (`prologue_01`, `tutorial_02`, `story_01`).

The build is master `b1ca5f3d` (TERRAIN v3: KITAYAMA FORWARD AIRFIELD moved 3650 m east and 500 m south and levelled;
NET_PROTOCOL 50) plus the three fixes below. Every run was headless with `--audio-driver Dummy`, test saves and a hard
timeout. Single-player runs used `--fixed-fps 60` and 3 jobs in parallel; two-player runs went one at a time. The
driver uses `tools/qa_sweep.py`'s `run()` / `analyse()`, plus log mining: the player's start point (`--wplog`), the
player's death and where, wingmate KIA causes, radio cuts, `--hitchlog` frames over 30 ms, and the REFUGEE ledger.

## Summary

- **The airfield move broke every sortie's pad start on kitayama (fixed).** The sortie role table still had the old
  field. LASERJAGD, CAPTAIN'S WING and REFUGEE flights with a pad start began on the empty levelled site 3.7 km west of
  the new airfield, with the ground crew, the bowsers and CP's "cleared" call on a bare field. The pad start is the
  most likely start at LJ B/A/S and REFUGEE A/S.
- **THE MINAMIDA LINE's new last RTB turn led the run-in through the maintenance gantries (fixed).** The test pilot
  hung on a gantry 294 m short of the pad for the whole landing beat.
- **The simulator's autopilot flew into the ground in every run (fixed, harness only).**
- Across the matrix: **99 runs (83, then 16 after the fixes), 0 script errors, 0 crashes, 0 timeouts, 0 NaN, 0 stuck beats**. Pad starts
  were checked on the new pad in 40 runs. The landing at the new field was checked in 7 story_02 chain runs. Four
  two-player co-op runs (LJ, CW, REFUGEE x2 on kitayama) passed the wing test on both copies, with identical beat
  sequences and matching ledgers.
- **Balance and test-tool reports (not changed):** the test autopilot died in 24 of 24 real LASERJAGD runs, most of
  them meeting the push's advance wave. This is the same on terrain v2, so the airfield move isn't the cause.
  THE CAPTAIN'S WING is still 10 of 12 victories at D/C.

## Ranked issues

| # | severity | issue | status |
|---|---|---|---|
| 1 | high | Sortie pad starts and the pad's way home on kitayama still at the old airfield | **fixed** `2ffb15c4` |
| 2 | medium | THE MINAMIDA LINE: the run-in to the pad crosses the TSF gantries; the test pilot stuck there | **fixed** `0b9fe7d6` |
| 3 | low (harness) | Simulator autopilot: GROUND COLLISION at 138.9 s in every run (2026-10-16 #11) | **fixed** `45d41f32` |
| 4 | balance / harness | LASERJAGD real runs: the test pilot died 24/24, mostly to the push's advance wave (C: 8/8 at ~96 s) | reported |
| 5 | balance | THE CAPTAIN'S WING: real D/C 10 of 12 VICTORY - NO LOSSES | reported (as on 2026-10-16) |
| 6 | perf (unconfirmed) | Headless hitches: `model` (MechModel._process) 20-34 ms spikes, one 109 ms; `engine_audio` 74 ms | reported |
| 7 | low (radio) | Story lines cut by urgent cues: `st_sj_01_line` in 10 LJ runs (front_hit); Kurenai's eject order went stale; `st_ml_01_outpost` (authored) | **fixed** `e92120de` (follow-up) |
| 8 | low | Two TREE STRIKE deaths of the test pilot (boosting to catch up at 3-10 m AGL) | reported |
| 9 | low (MP) | One co-op REFUGEE run: the client's beats drifted to 4.6 s behind the host's | reported |
| 10 | process | NET_PROTOCOL stays 50: a protocol-50 build from before `2ffb15c4` compiles a different pad start | reported |
| 11 | low (harness) | `--auto=cruise` in the co-op tests leaves the pad early; GROUND COLLISION in `mp_sortie_together_bugnote` (coast) | reported |

### 1. Sortie pad starts at the old airfield (FIXED, `2ffb15c4`)

- **What.** `data/sorties/zones/kitayama.json` is the hand-tuned role table every kitayama sortie compiles from
  (SortieGen reads it verbatim; it doesn't take the zone's waypoints). It still had:
  - `start.pad` at (-1650, 11300);
  - `rtb.pad` through (-1600, 9800), the old field's approach;
  - REFUGEE's `evac.large.via.pad` and `evac.small.via.pad` legs through the same point.

  The terrain overlay (`kitayama_v3.json`) moved the zone's own `pad` waypoint, and the story missions follow it. The
  sorties didn't.
- **Effect.**
  - `WPLOG 10 start_pad ... lead (-1650, 11300)`: the flight, the pad service (4 bowsers, 2 ammo trucks, 14 crew) and
    the launch all happened on the bare levelled field.
  - The real airfield stood 3.7 km east.
  - The way home and the out-leg of `start_pad` (`rtb.pad.out`) went to the old site.
- **How likely.** The pad start's weight in each grade's roll:

  | sortie | grades and weight |
  |---|---|
  | LJ | B 3/7, A 3/6, S 2/5 |
  | CW | D 1/7, C 2/6 |
  | REFUGEE | C 1/6, B 2/5, A 3/5, S 3/4 |

- **Fix.** The pad and its approach point moved by the airfield's own offset (+3650, +500):
  - `start.pad` is now (2000, 11800), the overlay's pad;
  - the approach point is now (2050, 10300), in `rtb.pad` and both `via.pad` lists.

  The legs to the line stay on the valley floor (terrain 69-101 m along every new leg).
- **Verified.** 40 runs started on (2000, 11800):
  - LJ 8 real and 6 chain;
  - CW 7 real and 2 chain;
  - REFUGEE 6 real and 3 chain;
  - story_02 10;
  - plus 3 co-op runs.

  There was no collision on the pad or in the climb-out (the tower stands at the apron's south-east corner).
- **Repro (before):**
  `--mission=hunt_laser --auto=story --sortie-roll=zone:kitayama,start:pad --sortie-seed=1 --wplog --quit=40`.

### 2. THE MINAMIDA LINE: the run-in through the gantries (FIXED, `0b9fe7d6`)

- **What.** The airfield move set `rtb_d` to (300, 12450). The `rtb5` leg from there to the pad runs 21 degrees off
  due west. It crosses the apron's west edge about 120 m south of the pad, through the row of four TSF maintenance
  gantries (`zone_props._airfield`, apron x0 + 30, solid to about 22 m).
- **Effect.** In `s2_chain_1` the test pilot hung at (1708, 11770) against the first gantry. It sat 294 m short of
  the pad for the whole `land` beat (96 s, until its 120 s cap). This happened in 1 of 2 chain runs. A human
  following Kurenai at 12 m AGL meets the same steel.
- **Fix.** `rtb_d` is now the old turn moved by the airfield's offset: (-2700, 12400) + (3650, 500) = (950, 12900).
  That gives the same south-west run-in the old field had. It crosses the apron edge south of the gantries, at 283 m
  from the pad. Terrain is 65-75 m on the leg; the tower and the fuel farm are clear.
  - The long way home through the western hills is unchanged. It is written as "the long way, for practice", with
    the talk timed to it.
- **Verified.** In 5 of 5 chain runs (3 + 2), `land` took 13-19 s and `home` followed. 4 real runs had no regression.
- **Repro (before):** `--mission=story_02 --auto=story --invuln --tough --wplog --quit=2400` (about 1 in 2).

### 3. Simulator autopilot ground collision (FIXED, `45d41f32`; test harness only)

- **What.** In `assist` phase 0 (terrain-follow off) the test autopilot kept `_fly`'s cruise: the boost lit, and C
  held whenever nothing stood ahead. It flew into the ground at about 240 m/s at 138.9 s in every run (5 of 5). The
  step restarted, and the debrief came at 245 s.
- **Fix.** Phase 0 holds height by hand, without the boost or C.
- **Verified.** 3 of 3 runs are clean to the debrief at 226 s.
- The simulator doesn't use the airfield, and its range is unaffected. The "training flight" with Hangar Four and the
  range north of the runway is `tutorial_02`, which is out of scope.

### 4. LASERJAGD: the test pilot dies in every real run (REPORTED: balance / test autopilot)

- **Numbers.** 24 real runs (kitayama 20, coast 4), every grade:

  | outcome | runs |
  |---|---|
  | FAILURE - WITHDRAWN | 14 |
  | TOTAL LOSS | 10 |
  | any victory | 0 |

  The test pilot died in all 24:
  - 16 in a `push_*` beat, meeting the advance wave;
  - 5 at the kill;
  - 3 in the find.

  By cause: 17 GRAPPLER-CLASS, 3 OVERRUN, 3 DESTROYER-CLASS, 1 TREE STRIKE.
- **At C**, all 6 runs died in `push_valley1_2`, 2-9 s after the `push_w1` wave (about 250 hunting) met the flight:
  - kitayama FARP starts at 96-99 s, at about (-700, -3900);
  - kitayama pad starts at 155-156 s, at the same place;
  - the coast run at 132 s.

  The pilot was on the ground, 0-13 m/s, with 8-38 BETA within 40 m.
- **Not the airfield.** The same seeds on `--terrain=v2` (18001-18004) died the same way at 92-98 s in 3 of 4. The
  fourth survived the wave and died at the kill.
- **Why the test pilot.** In `follow` beats (the push) the story autopilot (`story.gd` `autopilot`) holds formation
  NOE and never fights or climbs away from BETA. The AI wingmates survive the same wave. The chain runs
  (`--invuln --tough --sortie-ace`) all finish: 5 victory, 5 pyrrhic in 10.
- **Comparison.** The 2026-10-16 audit had LJ real C at 1 victory and 2 pyrrhic of 6. Since then the Grappler-class
  was reworked (2026-10-17: fights from 15 m, new swings), and 17 of the 24 deaths here are Grapplers.
- **Suggestion.** The Developer should try LJ C by hand. If a human also can't get through the C wave, it's a
  balance question; otherwise it's only the autopilot. This audit doesn't change the difficulty.

### 5. THE CAPTAIN'S WING may still be easy (REPORTED: balance, as 2026-10-16 #10)

- Real D: 4 VICTORY, 2 FAILURE. Both failures are the known flank-job autopilot problem (2026-10-16 #12):
  `main_fl_fight` at 198 s and 179 s, the test pilot alone.
- Real C: 6 of 6 VICTORY - NO LOSSES. Chain: 7 of 7 victory. The recall test ends RECALLED BY CAPT. KURENAI.

### 6. Hitches (REPORTED: perf; unconfirmed headless)

These come from `--hitchlog` in the chain runs (LJ 5, CW 7, REFUGEE 6+2, story_02 2), on a busy machine (3 jobs and
another helper's runs).

- **Most frames over 30 ms are stalls.** Several unrelated sections spike in the same frame, for example `weapons`
  60 / `cockpit` 49 / `swarm` 48 ms all at 104.2 s in `ljch_k_3`. That is the machine, not the game (hitch.gd's own
  note).
- **Worth a windowed check:**
  - **`model` (`MechModel._process`).** It shows repeated 20-34 ms single-section spikes in `rfch_0` (112 lines
    over 3 ms; worst 109.4 ms at 250.58 s, in a heavy close fight), in `ljch_k_3` and in `s2_chain_2`. The section
    is mostly posing, clinger chewing and the sword trail.
  - **`engine_audio`.** It spiked to 74 ms at 1027.65 s (`s2_chain_1`) and 59 ms in `rfch_0`. This is the GDScript
    synth after a stall (2026-10-16 #7).
- **Repro:** `--mission=refugee_evac --sortie-roll=start:pad,town:small,threat:one,support:both,comp:none,exit:last
  --sortie-grade=D --sortie-seed=18600 --auto=story --invuln --tough --sortie-ace --hitchlog`. Use a windowed build
  to judge.

### 7. Story lines cut by urgent cues (FIXED in the follow-up, `e92120de`)

**The resolution:**

- **`st_sj_01_line`.** `front_hit_contact`'s `st_sj_ln_contact` is now said, not urgent. It goes out the moment
  Kagari's line is over, 0.3-0.8 s after it. 4 of 4 front_hit runs (FARP, post, pad, coast) had no cut.
- **Kurenai's orders.** Her orders when Four is disabled (`st_ml_ku_fourdown`, `st_ml_ku_eject`) and her slave line
  (`st_ml_ku_slave`, which an `onme_` bark cut) are story commands: story_02's `radio_command` feeds
  `Radio.commands`.
  - Like CP's lines, only the player's own emergency cuts one, and an urgent line waits behind it.
  - A later line of their tier never passes one in the queue.
  - None of them goes stale.

  With `--down=me@520`, both orders went out in order. With `--down=me@650`, the player's death still cut them.
- **`st_ml_01_outpost` is unchanged.** Its cut is authored: the `interrupt` cue has Kurenai cut Kagari off
  mid-sentence ("Captain, the outpost—"), so it's not a bug.

**The original finding:**

There were 280 cuts in 99 runs. 199 of them are urgent story cues taking the air (`say:570` / `event:886`); the rest
are deaths (`mourn`), the debrief close and scripted `cut` cues. These recur every time:

- **`st_ml_01_outpost`.** Cut by Kurenai's urgent `st_ml_ku_see` 2.05 s before its end, in 9 of 9 story_02 runs that
  reached it.
- **`st_sj_01_line`.** Kagari's "Keep your heads down" in `front_hit` is cut 3.3-3.6 s early by the line officer's
  urgent `st_sj_ln_contact`, in 10 LJ runs. Both cues are in `front_hit.json`, and the arrival at `front.c` comes
  quickly from the post or the FARP. It reads as an interruption; probably fine.
- **`st_ml_ku_eject`.** In one story_02 ending R, it queued behind the critical `down_four_b` and went stale
  (16.5 s) without playing.

### 8. TREE STRIKE deaths (REPORTED: low)

- `lj_k_A_18023`: `find_vague` at (1128, -7625), 3 m AGL, 134 m/s.
- `rf_C_18513` (coast): `rtb_wind` at (-434, -435), 10 m AGL, 121 m/s.

In both, the test pilot was boosting to catch up 2 s into a new beat. Neither is near the airfield.

### 9. Co-op beat drift (REPORTED: low)

- In `rf_kfarp` (REFUGEE, kitayama FARP, small town) the client's beats fell further behind the host's: 0.5 s, then
  1.6, 2.2, 4.0 and 4.6 s.
- The other three co-op runs stayed within 0.5 s.
- Both copies ran unthrottled on a loaded machine, so this is likely the client's game clock slowing under load.
  The beat sequence and the ledger agree. Worth one more look on two real machines.

### 10. NET_PROTOCOL (REPORTED: process)

- Fix #1 changes what a kitayama sortie compiles to (the pad start and its legs), and both machines compile it from
  their own data.
- If any build from between the v3 commit (`f218d500`, protocol 50) and `2ffb15c4` reached testers, it would fly a
  different pad start to a fixed build at the same protocol.
- Bump NET_PROTOCOL if such a build exists. Not done here, to avoid clashing with other branches.

### 11. The cruise autopilot leaves the pad early in the co-op tests (REPORTED: low, test harness)

- In `mp_sortie_together_bugnote` (coast, pad start), both copies died at 17.9 s and 18.7 s: GROUND COLLISION in
  `start_pad`, 2.2 km from the pad, at 1 m AGL and 159 m/s.
- `sortie_test.sh` flies `--auto=cruise`, which ignores the pad hold. The kitayama runs (`mp_death_*`) also leave the
  pad at about 155 m/s by 15 s.
- The test still passes (its checks are the bug note's). This is the coast zone and the harness, not the airfield.

## Checked, not bugs

- **Airfield points.**
  - Every other kitayama role (posts, FARP, fronts, pushes, nests, exits, batteries, REFUGEE's towns, lots, routes,
    musters and army posts) is 3.5 km or more from the old and the new field.
  - A scan of `data/sorties/**`, the in-scope missions, `data/*.json` and `scripts/*.gd` for coordinates within
    900 m of the old field found only #1's four points.
  - The debug scenes `ground_patch*` / `terrain_flyover` sit at x -500, not on the field.
- **Resupply.** The airfield's `resupply_1` and `extract_1` moved in the overlay.
- **BETA and the front.** The fronts and the BETA approach lines run along z 1500 to -10000, 10 km or more north of
  the new field. Nothing routes through it.
- **REFUGEE.** No town, lot, convoy route or exit touches the base.
- **Co-op ledgers.** In the co-op REFUGEE runs (`rf_kpad`, `rf_kfarp`) the client's ledger matched the host's final
  row (out, road, waiting, dead). Mid-run differences come from the client's snapshot arriving about 1 s after a
  convoy loads.
- **Crushes.** All 35 crushes ran their 5.0 s with the right cause (2026-10-16 #1 holds).
- **Exit noise.** `ERROR: 4 resources still in use at exit` and `ObjectDB instances leaked`: the dummy renderer at
  exit.
- **Engine noise.** `Attempting to initialize the wrong RID` / `Parameter "mem" is null` appeared once, at load
  (dummy renderer).

## Completion by mission and grade

V victory, P pyrrhic victory, F failure (withdrawn), T total loss. "Real" runs fly the test autopilot, who can die.
"Chain" runs are `--invuln --tough` (the pilot can't die; `--sortie-ace` for the sorties).

| mission | runs | grade | n | V | P | F | T | test pilot died |
|---|---|---|---|---|---|---|---|---|
| LASERJAGD | real | C | 6 | 0 | 0 | 4 | 2 | 6 |
| | real | B | 6 | 0 | 0 | 3 | 3 | 6 |
| | real | A | 6 | 0 | 0 | 2 | 4 | 6 |
| | real | S | 6 | 0 | 0 | 5 | 1 | 6 |
| | chain | C / B / A / S | 3 / 3 / 2 / 2 | 3 / 1 / 1 / 0 | 0 / 2 / 1 / 2 | 0 | 0 | 0 |
| CAPTAIN'S WING | real | D | 6 | 4 | 0 | 2 | 0 | 2 |
| | real | C | 6 | 6 | 0 | 0 | 0 | 0 |
| | chain | D / C | 4 / 4 | 4 / 3 | 0 | 0 / 1 (the recall test) | 0 | 0 |
| REFUGEE | real | D | 3 | 3 | 0 | 0 | 0 | 0 |
| | real | C | 5 | 3 | 1 | 1 | 0 | 2 |
| | real | B | 5 | 0 | 3 | 2 | 0 | 2 |
| | real | A | 5 | 0 | 0 | 5 | 0 | 5 |
| | real | S | 5 | 0 | 1 | 3 | 1 | 4 |
| | chain | D / C / B / A / S | 2 / 1 / 3 / 1 / 1 | 1 / 0 / 0 / 0 / 0 | 1 / 1 / 2 / 0 / 1 | 0 / 0 / 1 / 1 / 0 | 0 | 0 |
| THE MINAMIDA LINE | real | - | 5 | 4 | 0 | 1 | 0 | 1 (ending R in 2 of the 4 V) |
| | chain | - | 4 (+3 landing tests) | 4 | 0 | 0 | 0 | 0 |
| simulator | - | - | 5 | (no status) | | | | 3 before fix #3, 0 after |

**REFUGEE: % of the town out**, from the debrief ledger:

| grade | real runs | chain runs |
|---|---|---|
| D | 90, 87, 74 | 93, 67 |
| C | 32, 77, 73 (pad), 67 (kitayama pad) | 35 |
| B | 51, 52, 51, 8 (pad, Hamamachi), 37 (kitayama pad) | 22 (Minato), 63, 47 (kitayama pad, large / small) |
| A | 11 (Minato), 13, 15, 11 (Minato), 30 (kitayama pad) | 27 |
| S | 0 (Minato), 6 (Minato), 0 (Minato), 23 (kitayama pad) | 30 |

The Minato B target (about 40%) is still unmet where Minato rolled (22% chain). See 2026-10-16 #6.

## Run matrix

| set | runs | seeds | what | result |
|---|---|---|---|---|
| LJ real, kitayama | 12 | 18001-18033 | C/B/A/S x 3, natural rolls, `--radiolog` | 12 OK (no script error, crash or timeout) |
| LJ real, kitayama pad | 8 | 18004-18035 | `start:pad` forced, C/B/A/S x 2, `--wplog` | 8 OK, all from (2000, 11800) |
| LJ real, coast | 4 | 18100-18103 | C/B/A/S | 4 OK |
| LJ chain | 6 + 4 | 18200-18210, 18720-18723 | every variant of every stage at least once (5 rolls on kitayama, 1 on the coast), `--hitchlog`; 4 kitayama pad chains C-S | 10 OK, 10 completed |
| CW real | 12 | 18301-18315, 18390-18391 | D/C x 5 kitayama (2 pad each) + 1 coast each, `--wplog` | 12 OK |
| CW chain | 7 + 1 | 18400-18406, 18450 | every start / main / comp / extra variant, `--hitchlog`; the recall test | 8 OK |
| REFUGEE real | 15 + 4 + 4 | 18501-18544, 18700-18703 | D-S x 3; `start:pad` C-S (landed on the coast); kitayama pad C-S | 23 OK |
| REFUGEE chain | 6 + 2 | 18600-18605, 18710-18711 | every start / town / threat / support / comp / exit variant; kitayama pad large / small | 8 OK |
| THE MINAMIDA LINE | 5 + 4 + 3 | - | real x 3 + 2 after fix #2; chain x 2 + 2 after; 3 landing tests after the fix | all OK |
| simulator | 3 + 1 + 2 | - | before fix #3; the fix; after | all OK |
| terrain v2 vs v3 | 1 + 1 + 6 | 18001-18004 | LJ C on `--terrain=v2` and v3 (#4) | same deaths on both |
| two-player (`tools/sortie_test.sh -m together`, HEADLESS) | 4 | 18801-18804 | LJ kitayama pad (RTB 240 s), REFUGEE kitayama pad large (330 s), CW kitayama pad (240 s), REFUGEE kitayama FARP small (330 s); `--tough --invuln --wplog` | 4/4 wing PASS on both copies, 0 script errors, identical beats, ledgers agree |
| final `qa_sweep.py --jobs 3 --only 'lj_\|refugee\|captain\|story_02\|story_story_02\|training\|mp_\|wingdeath'` (build 0b9fe7d6) | 58 | QA's own | LJ rolls and grades, REFUGEE / CW rolls, story_02 chain + real, the simulator, misconduct, debug scenes, romance flows, briefings, wing death, validate, every `mp_` two-process test | **58/58 OK** (0 script errors, 0 timeouts) |

That makes about 125 runs.

## Reproducing

    <godot> --headless --audio-driver Dummy --fixed-fps 60 --path . -- --mission=<hunt_laser|captain_wing|refugee_evac>
        --auto=story --sortie-roll=zone:kitayama[,start:pad,<stage>:<variant>] --sortie-grade=<D..S>
        --sortie-seed=<n> --radiolog --wplog --quit=1800

- Chain runs: add `--invuln --tough --sortie-ace`.
- Perf: add `--hitchlog`.
- Terrain comparison: add `--terrain=v2`.
- Story_02: `--mission=story_02 --auto=story [--invuln --tough] --wplog --quit=2400`.
- Co-op: `HEADLESS=1 PORT=<p> MAXT=420 SORTIE_EXTRA="--sortie-test-mission=<id> --sortie-test-rtb=240
  --sortie-seed=<n> --sortie-roll=zone:kitayama,start:pad --auto=story --tough --invuln --wplog"
  tools/sortie_test.sh -m together`.

Headless story runs are only nearly deterministic.

## Commits (this branch)

- `2ffb15c4`: sorties on kitayama start and come home at the moved airfield (#1).
- `45d41f32`: the simulator autopilot flies the assist step by hand (#3).
- `0b9fe7d6`: THE MINAMIDA LINE's last RTB turn moved with the airfield (#2).
- This report.
