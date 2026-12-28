# Sortie audit 2026-10-16: LASERJAGD (`hunt_laser`) and THE CAPTAIN'S WING (`captain_wing`)

Headless, muted (`--headless --audio-driver Dummy --fixed-fps 60`), hard timeouts, test saves only; runner
built on `tools/qa_sweep.py`'s `run()` / `analyse()`, 4 jobs in parallel. REFUGEE / story / training
were another helper's scope.

## Run matrix

| set | runs | seeds | what | result |
|---|---|---|---|---|
| LJ real | 24 | 1001-1024 | both zones alternating, grades C/B/A/S rotating, `--radiolog --prof` | 24 ended with a status but 1 (seed 1010: bug 4) |
| LJ chain | 24 | 2000-2023 | `--invuln --tough --sortie-ace`, every variant of every stage forced once (start 3, front 3, push 5, find 4, arty 3, exit 4, extra 2), zone and grade rotating | 24/24 to `rtb_end` (12 victory, 12 pyrrhic) |
| CW real | 24 | 3001-3024 | both zones, grades D/C | 24/24 ended: 20 victory, 1 pyrrhic, 3 withdrawn |
| CW chain | 17 | 4000-4016 | every variant forced once (start 3, main 7, comp 4, extra 3), D/C, both zones | 17/17 victory |
| CW recall | 7 | 5000-5006 | every job, `--captain-hurt-at=90` | 7/7 `FAILURE - WITHDRAWN - RECALLED BY CAPT. KURENAI` |
| reruns after the fixes | 16 + 12 + 3 | the failing and crushed seeds; seed 1010 x12 | | all ended; the crushes ran their 5 s; no cut AA line |
| perf (`--hitchlog`) | 4 | 2007, 2010, 4007 (x2) | chain runs | see bug 6 |
| after the master merge | 8 | 1101-1104, 2101, 3101, 3102, 5101 | new seeds, every type | 8/8, no script errors |
| two-player (`tools/sortie_test.sh -m together`, HEADLESS) | 5 | CW 818, CW 919 coast lasers, CW 1212 kitayama charge, LJ 4242 kitayama, LJ 4343 coast | host + client, `--tough --invuln`, RTB at 120-300 s | 5/5 wing PASS on both machines; identical beat sequences; client beats within 0.6 s of the host's; no script errors |

Seeds: 57 LASERJAGD, 52 CAPTAIN'S WING. Every zone (kitayama, coast), every grade each type allows
(LJ C/B/A/S; D is not offered; CW D/C), every variant of both templates.

**Pass rate** (no script error, no crash, no timeout, a mission status reached): 95/96 in the main batch
(the one miss: bug 4), 100% after the fixes. Zero `SCRIPT ERROR` lines in ~150 runs. No TREE STRIKE or
pole strike, no wingmate stuck or lost in transit, no desync, no NaN.

Outcomes with the test autopilot (it is a poor pilot: these are not balance numbers):

| | D | C | B | A | S |
|---|---|---|---|---|---|
| LJ real | - | 1 victory, 2 pyrrhic, 1 withdrawn, 1 total loss, 1 no status | 2 withdrawn, 4 total loss | 4 withdrawn, 2 total loss | 2 withdrawn, 4 total loss |
| CW real | 10 victory, 1 pyrrhic, 1 withdrawn | 10 victory, 2 withdrawn | - | - | - |

## Bugs, ranked

### FIXED

1. **The cockpit crush cut short, the wrong cause on the record** (high: the death scene and the debrief).
   `LastResort.crushed` starts CockpitDeath's 5 s crush and defers the kill, but any other `kill()` meanwhile
   went through: a clinger's bite on a torso already at 0 (`main.gd` bite_parts, "OVERRUN") or the hull
   landing on a pintle (`PilotMech._down_step` -> `_hit_part(side, PINTLE_ROLL, "FALL")`).
   **10 of 11 crushes** in the main batch ended 0.2-4 s in; the debrief read OVERRUN or FALL instead of
   GRAPPLER-CLASS / DESTROYER-CLASS. Repro: `--mission=captain_wing --auto=story --sortie-roll=zone:coast --sortie-grade=C --sortie-seed=3016 --quit=1800`
   (`CRUSHED (destroyer) at 191.0 s: dead in 5.0 s` / `PLAYER DIED 192.5: FALL`), or LJ seeds 1005, 1008, 1013, 1018, 1021, 1023, 1024.
   Fix: `LastResort.crushing()`; `PilotMech.kill` waits for it (self-destruct aside). Rerun: 7/7 crushes ran 5.0 s with their cause. **69eebf08**

2. **The after-action's last line cut by the debrief** (medium: every LJ after-action).
   The sequence ends `say <last line>`, `pause tail` (3.5 s), `end`; the tail ran from the line's start,
   so CP's `st_sj_aa_cp_nobody` (5.9 s) and `st_sj_aa_cp_across` were cut by the radio closing
   (`RADIOLOG 196.00 CUT st_sj_aa_cp_nobody with 5.12 s of its clip left (["cut:276", "close:262"])`).
   **6 of the first 8 LJ real runs, every LJ after-action that ended on that line.** Repro: LJ coast B seed 1004.
   Fix: `after_action.gd` the `end` step waits for the air like a line does (never past `wait_max`). Rerun: 0 cuts. **66441156**

3. **The mop-up's mass removal: a 46 ms frame** (medium, perf).
   `Story._mop_tick` removed every out-of-reach BETA in one tick: CW `extra_hold`'s second wave, 121 at once
   (`HITCH 38755 645.90 mission 46.4`). Repro: `--mission=captain_wing --sortie-roll=zone:coast,main:breach --sortie-grade=C --sortie-seed=4007 --invuln --tough --sortie-ace --hitchlog`.
   Fix: at most 12 a burst (`MOP_GONE_MAX`): done in 1.7 s, worst frame there 15 ms. **b62409d7**

4. **Test softlock: the legless autopilot stands on its stumps forever** (medium for QA, harness only).
   LJ coast C seed 1010: the test pilot's legs smashed in NOE transit (~128 s); in the kill beat
   `_ap_fight` forced jump mode, it landed legless (`PilotMech`: "it sits where it settled") and walked
   into nothing until `--quit`. **3 of 6 reruns of seed 1010**, 1 of 24 LJ reals. A human has NOE,
   eject and the self-destruct; the autopilot had none. Fix: legless with jump units, `_ap_fight` flies NOE.
   Rerun x6: all end. **4bfa4790**

5. **Test runs sat on a stopped debrief until `--quit`** (low, harness): with `--quit=1800`, `_stopped_tick`
   never moved `quit_at` earlier, so a run whose test pilot died early idled to 1800 s game time (~5 min
   wall time each). Now 6 s after the debrief: the LJ reals went from ~300 s to ~100 s. **a34baf57**

Merge of master: **14a8d734**.

### REPORTED (not fixed: another helper's area, design / balance, or content)

6. **Wingman self-destruct: a 43 ms frame** (perf; wingmate self-destruct area). LJ coast S seed 2007 chain
   with `--hitchlog`: `HITCH ... 326.65 wingmen 43.1` at `TSF BREAKUP ... 45 pieces, 17 clingers flung dead`
   (55 Tank-class on the hull). The blast, the breakup and the clingers in one frame.

7. **The cockpit engine audio: 20-28 ms spikes** (perf, likely headless-only). `cockpit_audio.gd` synthesises
   per sample in GDScript; after any stall the generator wants a large buffer and the loop runs long
   (`HITCH engine_audio 27.9` at 136 s in CW 4007; 20-23 ms in LJ 2010). With the Dummy driver; worth a
   look on real hardware (`--hitchlog` in a windowed run).

8. **Story lines cut by other lines** (low-medium, radio content/timing). 167 story lines cut in 72 of 96
   runs (the after-action close excluded). Most cut: `st_sj_cp_kill` x18 (by the SL's group count
   `st_sj_0N_lzg`, urgent by design: mostly in ace chain runs), `st_cw_ln_probe` x13 (by
   `st_cw_cp_probe` / `st_cw_cp_grapplers` 5 s later), `st_cw_02_tease` x8 (by `st_cw_cp_call`),
   `st_sj_ln_quiet_g` x8, `st_sj_cp_push` x6 (by `weapons_free_01`). Cutters: `weapons_free` (tier 1) x23,
   `onme` barks (tier 1) x15, `me_laser` x9. A tier-1 "on me" bark cutting CP's
   `st_sj_cp_compromised` (the way out, 9 s left) is the costly kind.

9. **Kagari calls the roll while Kurenai leads** (low, content). The CW job packs' done beats say
   `st_sj_01_ok` ("Everyone still breathing? Sound off."), slot 01's line, while the captain leads
   (`tools/sortie/gen_captain.py` lines 235-360; 30 of 48 CW runs). Probably meant to be hers.

10. **THE CAPTAIN'S WING may be easier than the philosophy wants** (balance, report only). With the test
    autopilot, 20 of 24 real D/C runs were VICTORY - NO LOSSES; Kurenai's hull never went below 75%, the
    recall never fired in a real run (only under `--captain-hurt-at`). LJ C with the same pilot: 1 clean win in 6.

11. **A panicking wingmate's escape jump, lasered** (wingmate panic area). CW coast D seed 3018: 03 lost both
    legs, `PANIC 03: escape (0 BETA within 60 m)`, jumped above the 84 m ceiling and a far Laser-class group
    (unconfirmed until then) shot it. The only laser death in a CW run.

12. **The test pilot leaves the wing on CW's flank job** (harness). Kitayama flank, seeds 3011 / 3013: in
    `main_fl_fight` the autopilot walks at `group:fl` while the flight holds 1-1.5 km back; it dies alone
    (`0 wingmates near`). The two CW D/C "failures" are this, not the sortie.

13. **Noise, no action**: `CAPTAIN setup: KU (slot 11) MISSING` in every CW run (she's made after the setup;
    armed on the first tick as the comment says); engine RID errors at load in 2 runs (dummy renderer);
    `CRASH previous session ... ended uncleanly` once (parallel test processes share `user://crash_test`);
    stale `hit_0N` / `onme` / `me_latched` barks (by design).

## Not seen

Script errors, crashes, NaN positions, stuck beats (longest beat under 300 s outside bug 4), spawns
inside props or terrain, tree / pole strikes, wingmates lost or flying into terrain, recall misfires
(7/7 with the test, 0 false in 48 runs), an impossible S, a desync in two-player.

## Reproducing

`<godot> --headless --audio-driver Dummy --fixed-fps 60 --path . -- --mission=<hunt_laser|captain_wing> --auto=story --sortie-roll=zone:<kitayama|coast>[,<stage>:<variant>] --sortie-grade=<D..S> --sortie-seed=<n> --radiolog --quit=1800`
(chain: add `--invuln --tough --sortie-ace`; recall: `--captain-hurt-at=90`; perf: `--hitchlog`).
Headless story runs are only nearly deterministic: a crush or a lost leg moves between reruns of a seed.
