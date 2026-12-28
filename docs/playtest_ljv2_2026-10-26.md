# LASERJAGD (NEW) playtest, 2026-10-26

18 autopilot runs of `--mission=hunt_laser_v2 --auto=story`, plus two new audits (BARK, WAYPOINT).

## Summary

- **Fun-shaped: yes.** Every run reads as push, kill, then bombers or the hold, then home. A rolled S plays very
  differently from a C: 640 kills against 130, with the late bombers and the Destroyer-class charge.
- **Fast enough: yes.** A sortie takes 5.3 to 10.2 minutes. The kill stage takes 40 to 95 s. The longest radio
  silence is about 50 s, in the pad transit (the army net plays under it).
- **Fair: mostly.** The one real problem is the kill on the legs. 14 wing deaths in 18 runs, and 13 of them came in
  `kill_in`. The lead (01) died most often. Even four aces lost the whole AI wing once (finding 1). I left it alone:
  it's difficulty, not stupidity, so it's your call.
- **The audits:** across the 18 runs, no bark broke its precondition, and there was no zig-zag, no target flapping and
  no flying off a visible Laser-class group. The one false zig-zag (a beat change at RTB) was fixed in the audit.

## The runs

Rosters (`--test-flight`, the player first): **R4** four rookies; **MIX** an ace and three rookies; **VET** four
veterans; **ACE** four aces; **BAT** four PILOTs with a loss on the base's last sortie (`--test-history=loss`) and
Three killed at 60 s (`--kia=3@60`). "inv" means the player was invulnerable (`--invuln --tough`); "vuln" means not.

| Run | Roster | Zone | Seed | Player | Score | Grade roll | Final grade (reasons) | Outcome | Time | Kills | Wing lost (when, cause) | Audits | Chits |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| p01 | R4 | kitayama | 5101 | inv | 0.02 | B (rolled) | B (3 groups) | VICTORY | 366 s | 195 | none | all PASS | 45 |
| p02 | R4 | coast | 5102 | inv | 0.02 | **A** (rolled, 4.2 %) | A | PYRRHIC | 320 s | 167 | 01 at 128 s, Grappler crush | all PASS | 51 |
| p03 | R4 | kitayama | 5103 | vuln | 0.02 | B (rolled) | B | VICTORY | 352 s | 130 | none | all PASS | 45 |
| p04 | MIX | kitayama | 5201 | inv | 0.17 | C (rolled) | C | VICTORY | 357 s | 177 | none | all PASS | 40 |
| p05 | MIX | coast | 5202 | inv | 0.17 | **S** (rolled, 0.8 %) | S (late bombers, Destroyer charge) | PYRRHIC | 529 s | 639 | 01 at 189 s, Grappler crush | all PASS | 66 |
| p06 | MIX | coast | 5203 | inv | 0.17 | C (rolled) | C (held the line) | VICTORY | 494 s | 224 | none | all PASS | 40 |
| p07 | VET | kitayama | 5301 | inv | 0.89 | B (rolled) | B | VICTORY | 340 s | 160 | none | all PASS | 45 |
| p08 | VET | coast | 5302 | inv | 0.89 | B (rolled) | B (held, 3 groups) | VICTORY | 511 s | 174 | none | all PASS | 45 |
| p09 | ACE | kitayama | 5401 | inv | 1.00 | S (rolled) | S (late, charge) | VICTORY | 613 s | 644 | none | all PASS | 90 |
| p10 | ACE | coast | 5402 | inv | 1.00 | C (rolled) | C | PYRRHIC | 338 s | 169 | 02 at 118 s, Grappler crush | all PASS | 36 |
| p11 | ACE | coast | 5403 | vuln | 1.00 | A (rolled) | A | PYRRHIC, 3 lost | 355 s | 297 | 03 at 176 s, Destroyer crush; 01 at 199 s, eaten; 02 at 207 s, self-destruct | WAYPOINT FAIL (fixed) | 51 |
| p12 | BAT | kitayama | 5501 | inv | 0.40 | B (rolled, loss guardrail) | B | PYRRHIC, 2 lost | 399 s | 163 | 03 (test kill); 01 at 220 s, Destroyer crush | WAYPOINT FAIL (fixed) | 39 |
| p13 | BAT | coast | 5502 | inv | 0.40 | B (rolled, loss guardrail) | B (held) | PYRRHIC, 3 lost | 487 s | 216 | 03 (test kill); 02 at 127 s, Grappler crush; 01 at 146 s, self-destruct | STALL WATCH FAIL (swarm) | 39 |
| p14 | ACE | coast | 5601 | inv | 1.00 | S (forced) | S (held, ambush, charge) | PYRRHIC | 571 s | 597 | 03 at 191 s, Grappler crush | all PASS | 66 |
| p15 | VET | kitayama | 5602 | inv | 0.89 | A (forced, exit late) | A (late, charge) | PYRRHIC, 2 lost | 595 s | 477 | 01 at 219 s, Grappler crush; 03 at 230 s, breached | all PASS | 51 |
| p16 | R4 | coast | 5603 | vuln | 0.02 | C (forced) | C (held) | VICTORY | 474 s | 158 | none | all PASS | 40 |
| p17 | none (test save) | kitayama | 4201 | inv | 0.00 | B (forced), **gate off** | B (3 groups) | PYRRHIC, 2 lost | 415 s | 317 | 03 at 204 s, self-destruct; 02 at 219 s, Destroyer crush | **BARK FAIL (expected)** | 39 |
| p18 | MIX | kitayama | 5604 | inv | 0.17 | B (forced, exit hold) | B (held, 3 groups) | VICTORY | 527 s | 155 | none | all PASS | 45 |

"All PASS" covers PATH, SLOW, FOLLOW, PLACE, LOOP, WAYPOINT, BARK, REVEAL, DESTROYER CAP, HERD, DRY, LEAD PACE,
STALL WATCH, and HOLD and RELIEF on a hold. The two WAYPOINT FAILs were audit false positives (finding 6), fixed and
re-checked by the QA sweep. Logs are in the scratchpad `runs/p01.log` to `runs/p18.log` and are not in the repo.

## Findings, worst first

1. **HIGH (not fixed: difficulty, your call): the AI wing dies on the legs in the kill.** There were 14 deaths in 18
   runs (not counting the test kills). 13 of them were in `kill_in`: 6 Grappler-class crushes, 3 Destroyer-class
   crushes, 3 self-destructs, 1 eaten, 1 breached. 01 died 6 times, more than anyone, because she's first down at her
   post (`STORY 158.2 plan: the lead down on the legs at her post (kill_in, 259 m)`). Rank barely helped: four aces
   lost all three (p11, seed 5403: 03 at 175.6 s, 01 at 198.5 s, 02 at 207.2 s). In p11 the vulnerable autopilot
   player held back about 1.6 km (`NEST 177 ... you 1605m`), so the wing fought the escort alone. Whether this is too
   punishing is a design question. If it is, the lever is the post (its standoff, how long she stays on the legs),
   not the BETA.
2. **MEDIUM (fixed): "One's down! Hold on!" after she was dead.** `react_down_<cs>` is queued when a mate is knocked
   down and could go out after she had been killed. With the gate off (p17, seed 4201):
   `BARK 222.4 BROKE react_down_02 (01): 02 is dead, not down`. With the gate on it was held back: p05
   `BARK 191.5 held react_down_01 (02, air): 01 is dead, not down` and p10 `BARK 121.2 held react_down_02`. The
   baseline run before the fix had it after CP's "signal lost": `212.65 down_01 (CP): Kagari... signal lost.` and then
   `215.48 react_down_01 (02): One's down! Cover her, quickly!`.
3. **MEDIUM (fixed): "WE'RE IN THEM!" with nothing near.** `main.gd _mission` said `inside` whenever the player was
   inside a formation's ellipse (`swarm.nearest() < 0`), and a marching herd's ellipse is kilometres across. It now
   needs 6+ BETA within 300 m, and it ends ("we're through") once fewer than 3 are within 450 m. That keeps one
   straggler from flicking it on and off. LASERJAGD's story radio doesn't play this line, so it showed in none of these
   runs. The report most likely came from a mission that uses the stock calls.
4. **LOW (fixed): kill shouts after the kill.** `st_sj_03_lzkill` ("Yes! Laser-class down!") could wait in the queue
   and go out 14 s or more after the kill, in the middle of the next fight (p10, `BARK 130.0 held st_sj_03_lzkill
   (03, air)`). It's now held back when it's that late. A first version of the tracker missed same-frame kills; that
   was fixed before these runs.
5. **LOW: "I'm hit!" from a machine that wasn't hit.** In the first test runs a wingman's `hit_` came 6 s or more after
   the blow. The hit tracker now uses the moment of the blow (`Wingman/PilotMech.take_damage`), so tough and
   invulnerable test machines count too, with an 8 s window. No false hit calls in the 18 runs.
6. **LOW (audit fixed): a false zig-zag at RTB.** p11 (`324.5 the waypoint swung 74° and back within 21 s
   (rtb_home)`) and p12 (`368.4 ... 85°`) were beat changes (exit_bomb, then exit_bomb_after, then home), which is the
   mission moving on. Zig-zags now count only within one beat. Target changes count only when they're a flap: the same
   beat, off a target that's still alive. A herd killed or the area handing over to the first herd revealed doesn't
   count.
7. **LOW (swarm, known): a stalled Tank-class.** p13 (coast 5502) failed STALL WATCH with one Tank-class creeping
   (`STALL goal #343 Tank ... state active/creep | goal creep (750 m off)`). This is the swarm's own stall work
   (docs/swarm_bugs_2026-10-25.md), not the director's waves.
8. **INFO: the rare rolls do fire.** Four rookies rolled A (p02, 4.2 %) and an ace with three rookies rolled S (p05,
   0.8 %). I checked the draw: the first `randf` over 5000 grade-roll seeds is flat, with 248 over 0.95 (the expected
   number is 250). So it's luck, not a bug. Both survived with one loss.
9. **INFO (tests only?): without `--test-flight`, a test save's roll sees only the player** (`flight RKE 0s`). In a
   fresh test save, `PilotGen.assign` returns nobody, so the AI wing isn't scored. It's probably fine on a real base
   with a roster, but worth one look on your save's GRADE ROLL line.
10. **INFO: payouts are consistent.** C victory 40, B victory 45, A pyrrhic 51, S pyrrhic 66, S victory 90, pyrrhic B
    39, pyrrhic C 36.

No pop-ins, Destroyer walls, stalls of the lead, unexplained slowdowns or hairpins were seen. DESTROYER CAP, SLOW,
PATH, FOLLOW and PLACE passed in all 18 runs. The holds' HOLD and RELIEF audits passed in every hold run.

## What was built and fixed (Part A)

- **THE BARK CONTEXT.** All the preconditions live in one place, `data/bark_context.json`; the code is
  `scripts/bark_context.gd`. 30 rules cover every situational family:
  - BETA in reach: contact, close, in them, main herd, the director's wave calls, deep in the herd, over the top;
  - all clear: through, quiet, banter;
  - Destroyer-class and Grappler-class near;
  - the laser ceiling calls (only with Laser-class alive);
  - a Laser-class beam just now: the shells burned, "they're recharging";
  - a Laser-class just killed: the kill shouts, "the sky's open";
  - hit just now: the player and each wingmate;
  - really low on rounds: the player and each wingmate;
  - latched, or got off: "they're on me" and "got them off";
  - the bombers really coming;
  - the mate in "she's down" still alive.

  `Radio` gates each line when it's queued and again just before it goes out, on the pane or over the top. A line that
  fails is dropped, or its `alt` is said if that fits. The player's own radio wheel is never gated.
- **THE BARK AUDIT.** It runs in every automated run and prints `BARK AUDIT PASS / FAIL`. It logs each aired line that
  has a rule; with `--barklog` it logs the full context snapshot. `--bark-gate=off` shows the old behaviour, and the
  audit fails it (p17).
- **THE WAYPOINT AUDIT**, in FlightNav's flight audits and printed with PATH, SLOW, FOLLOW, PLACE and LOOP. It fails
  on three things:
  - a zig-zag: over 60° and back within 25 s or 2.5 km, in one beat;
  - target flapping: more than 4 flaps a minute;
  - flying off a revealed or visible Laser-class group: one within 3.5 km and 45° of her heading, while the waypoint is
    on none of them and points more than 70° away, for over 6 s.
- **Fixes:** the `inside` trigger (finding 3). Hysteresis on the nearest-herd rule (`Story._laser_herd_point`): she
  keeps her herd unless another is 30 % and 400 m nearer, so two herds at about the same range can't swap the waypoint.
  The hit and kill trackers (findings 4 and 5). `LaserNet.last_beam_t`.
- **Test hooks:** `--test-flight=CLASS[/sorties[/kills]],...` (the roll's flight, and the AI wing's skill),
  `--test-history=loss`.
- **QA:** `WAYPOINT AUDIT PASS` and `BARK AUDIT PASS` were added to the `flight_audit_*` and `ljv2_*` expectations.
  The sweep (`ljv2|flight_audit|lj_grade_B|mp_ljv2_together|mp_sortie_together$|menu$|audit_`, 41 jobs) now passes.
  Its first pass found one bug of mine, a script error on a co-op client (a human's puppet has no `hostile`), fixed.
  It also had two flakes that passed when re-run: STALL WATCH on ljv2_A_coast_4302 (a Destroyer-class, swarm side)
  and FOLLOW on flight_audit_n5_kitayama_C (the other flight, 5.2 s against a 5.0 s limit).
- **The radio rule is unchanged.** The gate only drops lines, so the AI still waits for an order to finish, and only
  emergencies are instant. Nothing sent to clients changed: no NET_PROTOCOL bump.

## Still open

- Finding 1, the wing's deaths on the legs in the kill: your call.
- Finding 7, the swarm's creeping Tank-class: swarm work.
- Finding 9: check your base's GRADE ROLL line lists the AI wing.
