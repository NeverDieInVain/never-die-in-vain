# Sortie audit 2026-10-16: REFUGEE, the story missions, FIREFLIES, the simulator

Scope: REFUGEE EXTRACTION (`refugee_evac`; every grade and every variant in `data/sorties/refugee`),
`prologue_01`, `tutorial_02`, `story_01` (FIREFLIES and its `ff_*` debug starts), `story_02`, `training`,
`op_three_nests` (flagged obsolete: one run only) and `dev_frontline` (one run). LASERJAGD and THE CAPTAIN'S WING
were covered by the other audit (`7a08509d`).

Build: 36efa442, then master 8833db53 merged in. All runs are headless with `--audio-driver Dummy`, test saves,
and hard timeouts. Single-player runs use `--fixed-fps 60` and 3 jobs in parallel; the two-player runs go one at a
time. The driver uses `tools/qa_sweep.py`'s `run()` / `analyse()`, plus extra log mining: the evacuation ledger and
debrief, wingmate KIA causes, the player's death cause, radio cuts and stale lines by cause, profiler worst frames,
and CRUSHED-to-death timing.

## Ranked bugs

| # | Severity | Bug | Status | Frequency |
|---|---|---|---|---|
| 1 | critical | Wingmates' target pick throws every tick after the BETA rescale | **fixed** `dfd81954` (master landed the same fix, `ff21e452`; the merge keeps master's) | 100% of runs after the merge (5/5 REFUGEE, `story_01`, 2/3 co-op) |
| 2 | high | Cockpit crush cut short; the death is recorded under the wrong cause | fixed on master `69eebf08` (found here too) | 10 of 15 crushes |
| 3 | medium | After-action: CP's last line cut by the debrief | fixed on master `66441156` (found here too) | 18 of 18 after-actions |
| 4 | medium | `tutorial_02`: the airfield control tower stands on the landing approach | reported | 5 of 15 autopilot runs die (COLLISION, beat `land`) |
| 5 | low | "DESTROYED IN THE LOT" alerts over the way home, after the evacuation has closed | **fixed** `538b6bea` | every run with spare convoys burning after the close (0 after the fix, 6 runs) |
| 6 | balance | Minato (the port town) B grade well under the ~40% target | reported | see the grade table |
| 7 | other helper | Panic "escape" climbs into the laser ceiling | reported (master's `9598dbb1` keeps a panicking escape under the ceiling) | 2 of 2 LASER STRIKE wingmate deaths |
| 8 | low (UX) | Lot alerts flood the HUD when the lot is overrun | reported | 25 to 27 alerts in about 45 s (A/S runs) |
| 9 | low (content) | No `react_down_S*` lines for the FIREFLIES cast | reported | 2 to 4 "no line" per `story_01` run, 5/5 |
| 10 | low (tests) | Misconduct `ff_incidental` QA expectation; `--aa-test` never checks | reported | 1 of 2 seeds; every run |
| 11 | low (test tool) | Simulator autopilot crashes in the "assist" step | reported | 5/5 (deterministic, 138.2 s) |
| 12 | trivial | `assets/briefing/beta_sizes.png` is a WebP file | reported | on every import |

### 1. Wingman target pick: `Invalid access to key 'tank'` every tick (FIXED, `dfd81954`)

- **Cause.** Master's BETA rescale (8833db53) turned `Swarm.KINDS` from a `const` into a `static var`
  (`_kinds_scaled()`). `Wingman._HALF_H := _half_heights()` (`scripts/wingman.gd:1820`) is a static snapshot of
  `Swarm.KINDS`, taken when the class loads. When Wingman's statics run before Swarm's, the snapshot is empty and
  `_pick_target` (`wingman.gd:1770`) throws for every creature it looks at.
- **Effect.** The wing picks no targets.
- **Log:** `SCRIPT ERROR: Invalid access to property or key 'tank' on a base object of type 'Dictionary'.`
  `at: Wingman._pick_target (res://scripts/wingman.gd:1770)`. That is 123,160 errors over 6 runs (13 to 43
  thousand a run); co-op hosts had 5,339 and 6,494.
- **Repro (before the fix, on master 8833db53):**
  `--mission=refugee_evac --auto=story --sortie-grade=C --sortie-seed=1303 --radiolog --quit=1800`.
  It reproduces in any mission with BETA near the wing.
- **Fix.** `_HALF_H` now fills on first use in `_pick_target`.
- **Verified.** After the fix: 8 single-player re-runs (REFUGEE C/1303, C/1606, B/1404, S/1606, A/1202, chain A/2101,
  `story_01`, `story_02`) and both failing co-op tests (`mp_rf_5303`, `mpt_refugee_evac`) have 0 script errors.
- **Master.** Master landed the identical fix (`ff21e452`) while this audit ran; the final merge (`9503bb29`) keeps
  master's version.

### 2. Cockpit crush cut short by another kill (fixed on master by the other helper)

- **What happens.** `CRUSHED (grappler) at 446.9 s: dead in 5.0 s` is followed by `PLAYER DIED 447.0: FALL`.
  While CockpitDeath plays, a clinger's bite (OVERRUN) or the downed hull landing on a pintle (FALL,
  `pilot_mech.gd:775`) went straight through `PilotMech.kill`.
- **Frequency.** 10 of 15 crushes (0 to 2.7 s in): rf_A_1202, A_1606, B_1606, C_1202, C_1303, S_1101, S_1606,
  rfv_v1/v4/v6.
- **Status.** I fixed it independently (`0f18d3fd`), then found master's `69eebf08` doing the same and reverted mine
  (`f80135de`) before the merge.
- **Verified on the merged build.** 3 crushes went the full 5 s with the right cause (C/1303 and B/1606 repros, and
  the A/1202 re-run). The `crush_grappler` / `crush_destroyer` debug scenes also pass.

### 3. After-action: CP's last line cut by the debrief (fixed on master by the other helper)

- **What happens.** `RADIOLOG 306.80 CUT st_sj_aa_cp_across with 3.86 s of its clip left (["cut:276", "close:262"])`.
  The 3.5 s tail started with the line, and the radio's close at the debrief cut it.
- **Frequency.** 18 of 18 REFUGEE after-actions (`st_sj_aa_cp_across` / `_nobody`).
- **Status.** I fixed it independently (`f03ff288`: the tail counts from when the air is clear), then reverted mine
  (`c41bea0a`) in favour of master's `66441156` (the end step waits for the air).
- **Verified on the merged build.** No `CUT st_sj_aa_*` in any re-run.

### 4. `tutorial_02`: the Kitayama airfield's control tower on the landing approach (REPORTED: mission routing)

- **What happens.** `PLAYER DIED 490.1: COLLISION (beat land)`, 1 to 3 s into `land`. A debug probe caught the hit:
  pos (-1575, 106, 10848), vel (15, -34, 83), NOE, ground 78 m. The solid is `zone_props.gd:353`'s control tower,
  AABB (-1578, 76, 10852) to 16 × 32 × 16 m, at the apron's north-east corner. It stands between the approach
  (from `haf_end`, the south) and hardstand 04 (`my_spot` (-1655, 11228)).
- **Why.** The `approach` lead route runs at 14 m AGL, and the `land` autopilot flies straight for the spot at
  about 20 m AGL and 83 m/s.
- **Frequency.** 5 of 15 runs (3 in the matrix, 11 debug runs, 1 post-merge). The test pilot dies, and the mission
  ends `FAILURE - WITHDRAWN - 7 OF 8 EXTRACTED`.
- **Repro:** `--mission=tutorial_02 --auto=story --quit=2400` (about 1 in 3).
- **Suggestion.** This is a routing / design call:
  - give `approach` a route point west of x -1600 (or raise its `agl` to about 40), or
  - keep the zone's tower out of the base's approach.
  A human following Hotaru-1 low can hit it too.

### 5. Lot alerts after the evacuation closed (FIXED, `538b6bea`)

- **What happens.** `EVAC 388.1 ALERT CONVOY 7 - TRUCK 3 DESTROYED IN THE LOT` and four more came after
  `EVAC 355.0 CLOSED`, while the flight flew home (rf_C_1606). These were the empty spare convoys burning.
- **Fix.** `evac.gd` `_on_unit_destroyed` skips that alert once `closed` is set (the ammunition truck already did).
- **Repro:** `--mission=refugee_evac --auto=story --sortie-grade=C --sortie-seed=1606 --radiolog --quit=1800`.
- **Verified.** Spares destroyed after the close and no alert (C/1606). Across 6 post-merge runs, the last lot alert
  always comes before the close.

### 6. Grade outcomes vs the Minato targets (REPORTED: balance)

% of the town out, from the debrief ledger (`saved / total`):

| grade | real runs (autopilot can die), 6 seeds | port (Minato) real | chain runs (`--invuln --tough`), port in brackets |
|---|---|---|---|
| D | mean 76 (69 to 85) | (none rolled) | 85, 93 |
| C | mean 37 (0 to 94) | 0 | 29, 55 |
| B | mean 21 (0 to 51) | 0, 12, 44, 8 | 22, 23 (port 23) |
| A | mean 21 (6 to 43) | 10, 6, 28, 11 | 12, 35 (port 12) |
| S | mean 11 (0 to 32), n=5 | 0, 5, 5 | 6, 30 (port 6) |

- **Minato targets:** B about 40%, A at most 20%, S brutal.
- **On the port:**
  - B is well under target: 23% with a pilot who can't die; 0 to 44% (median about 10%) in real runs.
  - A sits at or under 20% (12% chain; real 6 to 28%).
  - S: 0 to 6%.
- **Real runs.** The test pilot died in 20 of 30 grade runs, almost all at C and above. OVERRUN was 12 of those
  deaths, and the evacuation was abandoned with the flight.
- **Forced variants.** Every variant flew at least twice (7 rolls × chain + real), with no stuck stage.
- **Mission length** (mission seconds): real 307 to 785 (median 517); chain 560 to 780.
- **Not fixed.** The difficulty philosophy says never tune toward easy wins, so this is the Developer's call.

### 7. Panic "escape" into the laser ceiling (REPORTED: the other helper's area)

- **What happens.** `PANIC 03: escape (stress 726, 0 BETA within 60 m ...)` at 509.8 s, then `LASERED 03`, then
  `wingman 03 KIA: LASER STRIKE` at 516.3 s (rf_C_1404).
- **Again.** In rfv_v4_chain, `PANIC 02: escape` came just before `LASERED 02`.
- **Frequency.** Both LASER STRIKE wingmate deaths in the matrix (2 of 2) came within seconds of a panic escape.

### 8. Lot alerts flood the HUD (REPORTED: UX)

- When the BETA overrun the lot at grade A/S, each vehicle gets its own alert: 25 to 27 in about 45 s
  (rf_A_1202, rf_S_1606, rfc_A_2101).
- **Suggestion.** One alert per convoy, or "THE LOT IS BURNING".

### 9. FIREFLIES: no reaction lines when a Hotaru goes down (REPORTED: content)

- `RADIOLOG ... no line react_down_S2` (also S3, S5, S6, S7), 2 to 4 per `story_01` run, in 5 of 5 runs.
- `downed_S*` exists; `react_down_S*` (the others shouting "Two's down!") doesn't (`wingman.gd:2674`).
- Either write the lines or alias them.

### 10. Test expectations (REPORTED)

- **`misconduct_ff_incidental` (QA job).**
  - The test prints `MISCONDUCT TEST ff_incidental PASS: warnings 0`, but QA expects
    `friendly-fire warning lifted on my screen`.
  - On seed 101 the score peaked at 3.1, under the first warning step (4.0), so no warning was ever given or lifted.
  - Seed 777 did lift one.
  - The expectation is stricter than the test's own pass rule (warnings ≤ 1).
- **`aa_die_push` with `--aa-test`.**
  - The records check (`main.gd` `_aa_records_check`) only runs on the way back to base.
  - The run sat in the debrief until `--quit`, so the check never ran (no output).
  - Master's `a34baf57` ends autopilot runs 6 s after the debrief, which still doesn't go back to base.

### 11. Simulator autopilot (REPORTED: test tool)

- `training` (5 of 5): `PLAYER DIED 138.2: GROUND COLLISION` in the "assist" step (terrain-follow off, fly by hand).
- The simulator resets the step as designed. All 12 steps then complete, and the debrief comes at 244 s.
- The test autopilot (`Training.autopilot`) doesn't hold height with the assist off.

### 12. `assets/briefing/beta_sizes.png` is a WebP file

- `ERROR: Error importing ... ERR_FILE_CORRUPT` on every import. Nothing references it.

## Checked, not bugs

- `VICTORY - NO LOSSES` with civilians dead: the sub-line counts pilots, not civilians.
- `EVAC DEBRIEF` printed twice: refreshed on purpose at the debrief.
- Convoys listed `wa` after `ALL CONVOYS LOST`: their vehicles burned in the lot, and the state turns `lo` at their
  departure time.
- The last convoy rolls with people still walking in (`evac.gd` `_last_tick` 55 s rule): design. In
  refugee_evac_101 about 700 were walking, and 287 reached the lot 20 s later and were left.
- After-action wipes: after the pilot's death, all three wingmates can be rolled KIA (rf_B_1303: p 0.49 to 0.60).
  That's the design; noted for balance.
- Radio:
  - 120 of 163 cuts are urgent story cues taking the air (`say:503` / `event:776`).
  - The rest are deaths, `mourn`, and the debrief close (#3).
  - Stale lines are only barks (`me_ammo` 16, `hit_*` 11).
  - No missing line ids apart from #9.
- Wing kill share varies by seed: some runs have the player with about 100 kills and the wing near 0 (A_1303,
  S_1303). This looks positional (the wing holds a post while the test pilot roams).
- `ff_first_fight` has no status line: the full story from the first fight reaches the epilogue at 817 s, and
  QA's `--quit=900` ends it before the status. Give it a longer quit.
- Two-player desync: the client's evacuation ledger matched the host's at matching clocks in every co-op run, and
  the wing test passed on both copies.
- Performance:
  - Headless profiler worst frames of 50 to 290 ms are load and 3-parallel-job noise on the dummy renderer.
  - `SMOOTH` hitch rates in the real-time co-op runs also vary run to run (and appear on the host, which has no
    puppets). No real performance signal headless.
- Engine noise: `Initializing already initialized RID` / `Parameter "mem" is null`, once (rf_A_1202, the dummy
  renderer at load).

## Run matrix

| set | runs | pass (no script error, timeout, crash or failed expectation) |
|---|---|---|
| REFUGEE real: D/C/B/A/S × seeds 1101 to 1606 | 30 | 30 |
| REFUGEE chain (`--invuln --tough`): D/C/B/A/S × 2101, 2202 | 10 | 10 |
| REFUGEE forced variants (7 rolls covering every start/town/threat/support/comp/exit, chain + real) | 14 | 14 |
| Misconduct (`ff_army`, `ff_incidental`) × seeds 101, 777 | 4 | 3 (#10) |
| `prologue_01` (3 real + 2 chain) | 5 | 5 |
| `tutorial_02` (3 real + 2 chain) | 5 | 5 (2 test-pilot deaths, #4) |
| `story_01` (3 real + 2 chain) | 5 | 5 |
| `story_02` (3 real + 2 chain) | 5 | 5 |
| FIREFLIES `ff_*` debug starts | 16 | 16 |
| `training` | 5 | 5 |
| `op_three_nests` (obsolete), `dev_frontline` | 2 | 2 |
| baseline: QA's `refugee_evac_101`, `story_story_02_real`, `training` | 3 | 3 |
| **single-player matrix (build 36efa442)** | **104** | **103 (99%)** |
| two-player: REFUGEE co-op through the lounge (`sortie_test.sh together`, seeds 5101/5202/5303) | 3 | 2 → 3 after fix #1 |
| two-player: `mp_test.sh` straight in (`story_02`, `refugee_evac`) | 2 | 1 → 2 after fix #1 |
| post-merge check (13 runs) | 13 | 6 (#1 in all 5 REFUGEE runs and `story_01`; `mc_inc_101` is #10) |
| post-fix re-runs (8 single-player + 2 co-op) | 10 | 10 |
| fix / debug runs (after-action, crush scenes, the `tutorial_02` probe ×11, training steps) | 20 | n/a |
| final merged build (master e9d60e0e + this branch; REFUGEE C/1606, A/1202, `story_02`; after an `--import` for master's new `OrderPace` / `DuelPuppet` classes) | 3 | 3 |

That is about 160 runs in total.

## Commits (this branch)

- `538b6bea` REFUGEE: no lot alerts after the evacuation has closed (#5).
- `f03ff288`, reverted by `c41bea0a`: the after-action tail (#3), in favour of master's `66441156`.
- `0f18d3fd`, reverted by `f80135de`: the crush guard (#2), in favour of master's `69eebf08`.
- `ce1b2b95` merge of master (8833db53).
- `dfd81954` Wingman `_HALF_H` filled on first use (#1); superseded by master's identical `ff21e452` in the
  merge `9503bb29`.
- `0bd3c2d9` the interim report; `9fe657d9` and the commit after it, this report.
