# LASERJAGD (NEW): the streamlined hunt on the mission director

The Developer, 2026-10-25: *"Just code it, see how it manages. I may bench the current system and go for a more
streamlined approach with far fewer stages to the mission, fewer rolls and less randomness, but easier to audit."*

`data/missions/hunt_laser_v2.json` ("OPERATION: LASERJAGD (NEW)" on the board's SORTIES tab, beside the old one: no
lounge code changed) flies `data/sorties/laserjagd_v2/`. The modular LASERJAGD (`hunt_laser`) is untouched and still
selectable. The spec is docs/MISSION_RULES.md; every rule is met as below and audited every run.

## Built on

- **SortieGen as it is.** A type with `"base": "laserjagd"` (`SortieGen.definition`): LASERJAGD's mission (the
  Laser-class groups and their herds, their march on the line, the allies, the line, the background front, the
  bombers' payoff), its objective, nest sizes and Kuze's close; its own stages, packs, grades and opening.
- **ONE route authority**: `scripts/flight_route.gd` (`FlightRoute`), the lead mode `"plan"` (`Story._plan_move`).
- **ONE wave director**: `scripts/wave_director.gd` (`WaveDirector`), its pool compiled by `SortieGen._director_compile`.
- Reused unchanged: the artillery (`nest_support`, the line guns), the laser ceiling, the supply canisters and the
  convoy (`Resupply`), the relief flight (`relief.json`, a `v2_hold` profile), the bombers and the carpet, every
  recorded line and Kuze's briefing, the supply / bingo / winchester rules, the debrief, mission status and grades,
  the after-action. The other flight is off (no `other_wing.json` for this type).

## The stages (fixed order)

| # | Stage | Beats | The plan ends on | Director pace |
|---|---|---|---|---|
| 1 | LAUNCH AND TRANSIT (`start_pad` / `start_farp`) | stand by, transit, cross the line | the line, then past it | quiet |
| 2 | PUSH (`push_contested`) | push_in | the approach to the wave (moves with it) | `push`: 2 waves, formed up ahead of the flight, rolling at the line |
| 3 | KILL (`kill_assault`, `arty_*` merges into it) | kill_in, kill_done | the nearest living Laser-class group; a post 330 m off it, on the legs | `kill`: 1 wave from beyond them |
| 4 | GET CLEAR (`exit_bomb`) | exit_bomb, exit_bomb_after | the line (the extraction point on the way), an orbit over it | quiet |
| 5 | HOLD (`exit_hold` briefed, `exit_late` the surprise) | back, hold, final, after (recall) | the hold post on the line | `hold`: 4 waves, a lull after two; the set piece at A / S |
| - | RTB | home / abort | home: set down in clear air, else an orbit | quiet |

The exits are written by `tools/sortie/gen_lj2_exits.py` (edit it, run it).

## The rolled grade (2026-10-26)

The Developer: *"if it's 4 rookies there is almost no chance of an S tier roll."* The board offers no DIFFICULTY for
LASERJAGD (NEW): its row reads **THREAT: ROLLED ON LAUNCH** and the header **GRADE: ROLLED ON LAUNCH** (the three
commented lines in lounge.gd: `SortieGen.grade_rolled`). The old LASERJAGD keeps its picker. The leader's prime rolls
the grade (`SortieGen.compiled` -> `SortieGrade.roll_for`, scripts/sortie_grade.gd; data: `sortie.json` "grade_roll"),
and it travels in the prime's roll with the rest (NET_PROTOCOL 81: the roll's "intel" and "grade_roll").

- **The flight's score.** Every pilot in the sortie (my pilot, the other humans by their class from the lounge hello,
  the AI wing as the WING resolves it): `class_pts` (ROOKIE 0, PILOT 1, VETERAN 2, ACE 3, KENSEI 3.5) + 0.5 x
  min(sorties / 20, 1) + 0.25 x min(kills / 600, 1). The flight: (mean + median) / 2, over 3 (0 = fresh rookies,
  1 = aces). One ace among three rookies: 0.20 (four 5-sortie rookies 0.05).
- **The weights**, interpolated by the score (never D):

| score | C | B | A | S |
|---|---|---|---|---|
| 0 (rookies) | 55 % | 38.5 % | 6 % | 0.5 % |
| 0.33 (pilots) | 36 % | 45 % | 17 % | 2 % |
| 0.67 (veterans) | 15 % | 42 % | 33 % | 10 % |
| 1 (aces) | 8 % | 32 % | 40 % | 20 % |

- **Guardrails** (multipliers, then normalised): this sortie's last flight on the base's log was A / S: A x 0.6,
  S x 0.4 (a downweight, not a ban). The base's last sortie lost someone: C x 1.3, A x 0.7, S x 0.5. Pilots in
  their first 3 sorties: A x 0.5, S x 0.2, scaled by the share of the flight that's new. History is the base's
  `sortie_log` (the host's save; each entry now also keeps `final` and `why`).
- **The line**: `GRADE ROLL laserjagd_v2 seed 4201 | flight RKE 5s, ... | score 0.05 | weights C 52.3% B 39.4% A 7.6% S 0.7% | picked B | intel moderate`.
  `--sortie-grade=` still forces the grade ("(forced: --sortie-grade)").
- **Nobody is told the letter** before the debrief: the compiled name has no "- B TIER" (the board, the lounge's
  status reads THREAT ROLLED, the log), the debrief title has it.

### The threat estimate

Kuze's second briefing step (`sortie.json` "intel"): C light, B moderate, A heavy, S very heavy; one level lower 20 %
of the time (never higher, C never lower), with its fact ("INTEL: A MODERATE WAVE EXPECTED"). New lines (HQ, Kuze,
recorded 2026-10-26 with `tools/voice/briefing.mjs`, QC'd with `clip_qc.mjs`; 11 takes for 8 lines: three re-taken
for a misread 群れ / a kana は), each with a `_v2`:

- `sj_b_intel_light`: 情報部の見積もりでは、今回の襲来は小規模だ。だが、レーザー級がいる以上、油断は禁物だ。 / "Intelligence expects a small-scale attack this time, but as long as there are Laser-class out there, you can't afford to be careless."
- `sj_b_intel_light_v2`: 今回の群れは小規模だと見られている。だからといって、楽な任務になるとは思うな。 / "The wave is thought to be a small one this time, but don't take that to mean this will be an easy job."
- `sj_b_intel_moderate`: 情報部は中規模の群れを予想している。通常のレーザーヤークトと同様、気を引き締めて臨め。 / "Intelligence expects a wave of moderate size. Go into it as you would any Laserjagd, and stay sharp."
- `sj_b_intel_moderate_v2`: 見積もりでは、敵の規模は中程度だ。多くはないが、少なくもない。 / "By our estimate the enemy force is moderate in size. It isn't large, but it isn't small either."
- `sj_b_intel_heavy`: 情報部の見積もりでは、今回は大規模な襲来になる。普段以上の数を相手にする覚悟をしておけ。 / "Intelligence expects a large-scale attack this time, so be prepared to face more of them than usual."
- `sj_b_intel_heavy_v2`: 今回は大規模な群れが予想されている。数で押してくるだろうから、足を止めるな。 / "A large wave is expected this time. They'll try to overwhelm you with sheer numbers, so keep moving."
- `sj_b_intel_very_heavy`: 情報部は、これまでにない規模の群れを予想している。正直に言おう、全員が帰れるとは限らん。 / "Intelligence is expecting a wave bigger than anything we've seen. I'll be honest with you: not all of you may come back."
- `sj_b_intel_very_heavy_v2`: 見積もりでは、敵は極めて大規模だ。生きて帰りたければ、一瞬たりとも気を抜くな。 / "By our estimate the enemy force is exceptionally large. If you want to come home alive, don't let your guard down for a moment."

### The final grade (the debrief)

The Developer: *"a B that got the late bombers and an ambush is graded A."* `sortie.json` "hardship": the compile
keeps the roll's bad rolls as reasons (`SortieGrade.hardship_spec`), each real only once its beat was reached in
flight (`Story.beats_seen`); the debrief adds their points (`SortieGrade.final`) and every `step` points (C 2, B 2,
A 3) lifts the grade one letter, up to S. Reasons: BOMBERS LATE (exit late) 1, HELD THE LINE (exit hold) 1, CONVOY
AMBUSHED 1, DESTROYER-CLASS CHARGE (the A / S set piece, 45 s into the hold) 1, THREE LASER-CLASS GROUPS (B only) 0.5,
HEAVY LASER-CLASS / FORT-CLASS 1 each. So B + late + ambush = A; A + hold + charge stays A, with the ambush too S. The
debrief shows "THAT WAS AN A-GRADE SORTIE (ROLLED B, HARDER THAN BRIEFED): BOMBERS LATE / CONVOY AMBUSHED" and the
`FINAL GRADE` line is printed. Promotions and the cosmetic rolls still count the rolled grade (`sortie_tier`).

### The payout

`scripts/sortie_payout.gd`, `data/sortie_payout.json` (shared: any mission listed there pays): commissary credits
(user://bedroom.json "credits", the account's: kept across pilots, the dead don't take them) on each player's own
debrief (`main.gd _payout`; tests pay into a test save). Base by outcome (VICTORY / PYRRHIC 30, WITHDRAWN 15, TOTAL
LOSS 10) + the final grade's bonus (C 10, B 15, A 35, S 60) x the outcome's share (1, 0.6, 0.25, 0.25). A B victory
pays 45 (the median commissary item, 150, is 3.3 of those; the sofa, 600, 13); an S victory 90; a withdrawn C still 18.
The debrief line: "+65 COMMISSARY CREDITS (BALANCE: n)", the grade left out (SHOW_GRADE); the COMMISSARY's header shows the last one.
The old LASERJAGD pays the base only. QA `ljv2_grade_roll` (GRADE ROLL / HARDSHIP / PAYOUT PASS).

## The rolls (data: `sortie.json` "grades")

| Grade | Zone | Start | Laser-class | Artillery | Exit (hold?) | Surprise | Hold | Relief |
|---|---|---|---|---|---|---|---|---|
| C | kitayama 1 : coast 1 | farp 3, pad 1 | 2 groups (8) | guns (AL + HE) | bomb 3, hold 1 | none | 2:00 | 38-48 s in |
| B | same | pad 1, farp 1 | 2 or 3 groups | guns (AL + HE) | bomb 1, hold 1 | none | 2:00 | 42-55 s in |
| A | same | pad 2, farp 1 | 3 groups (12) | guns (AL + HE) | bomb 1, hold 2, late 1 | late (unbriefed hold) or, with a briefed hold, the convoy ambushed 30 % | 2:15 | 50-65 s in, a machine short 30 % |
| S | same | pad | 3 groups (12) | guns (AL + HE) | hold 1, late 1 | as A, ambush 40 % | 2:30 | 58-72 s in, a machine short 50 % (none till 2026-10-27) |

Also seeded, not choices: the Laser-class site (one of the zone's three, the briefing shows the sector), the weather.
Everything is briefed (facts, Kuze's steps) but the one surprise. Every run prints the roll as one line:

`ROLL laserjagd_v2 seed 4201 grade B | zone kitayama | start pad | Laser-class 3 groups (12) | artillery yes (AL + HE) | exit hold | hold yes (briefed) | surprise none | site 1 | weather fog`

Forcing for tests: `--sortie-roll=zone:coast,start:farp,exit:late,ambush:yes` with `--sortie-grade=` / `--sortie-seed=`.

### The artillery and the satellites: always the same (2026-10-25)

The Developer: *"forget the satellites thing. Have it so satellites are tracking ... BETA reveal themselves as soon as
they start firing. Always have artillery firing a mix of anti-laser rounds and high explosive."* The ARTILLERY roll is
always yes: `arty_guns` is the only variant (`arty:none` retired: sortie.json `"retired"`, its pack kept). It now
carries LASERJAGD's fire mission (`"fire"`): armed from the transit (its `"arm"`: the push from the FARP is short, and
armed only there the rounds landed after the flight was already on the Laser-class; the ETA reads the plan's way
still to fly, not the straight line, which had them land ~45 s early), called when the flight's ETA to the approach is the
shells' time of flight, AL (chaff) rounds over the Laser-class area then the guns and rockets with HE (CP's
`st_sj_cp_firemission_al_go`, the fire direction's shot and splash), then the support on the herd being hunted in the
kill and the line's guns in a hold as before. Kuze briefs the satellites tracking the area (`sj_b_track`) and the AL
rounds (`sj_b_al`). REVEAL ON FIRE is inherited from LASERJAGD's story block: a Laser-class group is on the HUD once it
has fired (at the shells, the flight, anything), and the kill's waypoint (`lasers:nest`) is the nearest revealed group,
else the tracked area (docs/sortie_modules.md, FIND AND ARTILLERY, ONE BEHAVIOUR). S gets the guns now too; nothing
else about S changed.

## The director's budget (per grade; `sortie.json` "director", the grade's keys over it)

| Grade | Pool | BETA a wave | Destroyer-class a wave | Escort herds (x 400-430) | Shields a group | Trickle | Push | Kill | Hold | Set piece |
|---|---|---|---|---|---|---|---|---|---|---|
| C | 5 | 240 | 2 | x 0.9 | 3 Grappler-class + 1 Destroyer-class | one every 36 s; refill grind 0.7, strike 0.35 | 2 waves, 35 s apart | 1 | 4, 28 s apart, a 12 s lull after two | none |
| B | 6 | 290 | 3 | x 1.05 | 3 + 1 | every 28 s; 0.85 / 0.4 | as C | as C | as C | none |
| A | 7 | 340 | 4 | x 1.2 | 4 + 2 | every 22 s, 1 Destroyer-class each; 1.0 / 0.5 | as C | as C | as C | 10 Destroyer-class at the line, 50 s into the hold, CP and the line call it first |
| S | 8 | 300 | 5 | x 1.35 | 4 + 2 | every 18 s, 1 each; 1.15 / 0.6 | as C | as C | 3 waves, 32 s apart (a grade's `pace` keys go over the type's, pace by pace) | 14, 45 s in |

**A sea of BETA (2026-10-26 late).** The Developer: *"there's nowhere near enough BETA on the new LASERJAGD. In the old
missions they were endless."* The waves went from 120-220 to 240-340 and 300 at S (460, then 380, at S were tried first: S's hold, with no relief, killed most of a wing), and the Laser-class escort herds from x 0.5-1.0
to x 0.9-1.35 of the type's 400-430, so each group stands in a wall of about 360-580 bodies. All of it is data
(`sortie.json`: each grade's `nest` count and `director` keys). It's still mostly the small classes. The
Destroyer-class shares were trimmed so an escort herd keeps 4 at most, under the cap of 5. The C++ swarm
(`--swarm=cpp`, the default) carries it; the cost is in THE KILL PRESSURE's measured numbers below.

The Laser-class escort herds keep 1-4 Destroyer-class each (the grade's `nest` mix). The pool is fixed (no formation is
ever added at run time), a wave's dead are recycled once it's spent and out of everyone's sight, and the director
waits while 800-850 of its BETA are already within 1.5 km of the target (`max_alive`; 450-480 till 2026-10-26 late). The grade's BETA count / speed
knobs scale the herds, not the waves (those are exact).

## How each MISSION_RULES rule is met, and audited

| Rule | How | Audit (end of every run) |
|---|---|---|
| 1.1 one authority | `FlightRoute` over `FlightPlan.route`: the lead flies it, the HUD's flight plan draws the same route (`Story._plan_show`, `set_plan(rt_in)`), the marker is the beat's waypoint, which is the plan's target. No beat has a route of its own | - |
| 1.2 no sharp turns | Dubins arc + straight legs at radius v^2 / 30 m/s^2 (never under 220 m); a point inside her circle the long way round at speed; a passed / beside via skipped | **PATH AUDIT**: each plan's tightest turn under v^2 / 40 m/s^2; flown turns at NOE at speed under 40 m/s^2 |
| 1.3 right place, moving targets | the plan ends on the live target (Laser-class group, the line, the hold, home) and is built again from her pose when it moves 60 m | **PLACE AUDIT**: never over 150 m off its live target (or on nothing) for over 3 s |
| 1.4 followed | the lead steers along it (`FlightNav.Path`, `FlightNav.steer`); the wing flies its slots off her | **FOLLOW AUDIT**: never over 200 m off the plan shown for over 5 s |
| 1.5 dead targets end at once | `lasers:` targets read the live group; the kill beat ends on `lasers_dead`; `objective_gone` skips a dead objective | **PLACE AUDIT**: a dead target's waypoint gone within 2 s |
| 2.1 / 2.2 full speed near BETA | at NOE with 3+ BETA within 400 m (now or 2.5 s on) never under 115 m/s; orders never brake her there; waiting is an orbit at speed | **SLOW AUDIT**: never under 100 m/s there for over 2 s |
| 2.3 slow only in clear air | `land` (home) eases in only with nothing in reach, else she orbits | SLOW AUDIT |
| 2.5 the HUD says why | `_lead_why`: ORBITING, EASING IN, ON THE LEGS, ORDERS COMING IN | LEAD PACE AUDIT |
| 3.1 / 3.4 a handful of Destroyer-class | each wave's count exact at compile; one set piece at most, A / S only | **DESTROYER CAP** |
| 3.2 spread the attention | waves roll at the line / the hold / the Laser-class (`Story._advancing`), not the player; the swarm's hunters peel off at whoever is near | - |
| 3.3 fair arrivals | every wave forms 2.4-3 km out, at least 1.9 km from every human, the lead and her target; the set piece is called first | DIRECTOR lines |
| 3.5 no stalled BETA | the swarm unchanged | **STALL WATCH** (`--stall-watch`) |
| 4.1 hold ~2 min | the grade's `hold_timer` | **HOLD AUDIT**: within 5 s of it |
| 4.2 backup inside the hold | `relief.json` `v2_hold` | **RELIEF AUDIT**: on station inside the first 60 % of the hold (S too since 2026-10-27) |
| 4.3 the line exists | hold waves are mostly small classes, a handful of Destroyer-class each; the line guns on them when there are guns | DESTROYER CAP |
| 4.4 resupply reachable | the convoy and its frame in every hold, canisters (the guns always fire now) | - |
| 4.5 convoy not always ambushed | ambushed only on A / S's briefed hold, 30 / 40 % | the ROLL line |
| 5 the AI wing | unchanged shared rules (DRY RULE, ORDER PACE, one fate) | HERD / DRY AUDIT |
| 1.3 sensible waypoints (2026-10-26) | the nearest revealed herd with hysteresis (`Story._laser_herd_point`: kept unless another is 30 % and 400 m nearer) | **WAYPOINT AUDIT** (FlightNav): no zig-zag over 60° and back in a beat, no target flapping, never flying off a Laser-class group plainly ahead |
| barks fit (2026-10-26) | every situational line's precondition in `data/bark_context.json`, gated by Radio (`scripts/bark_context.gd`) | **BARK AUDIT**: no aired line broke its precondition (docs/playtest_ljv2_2026-10-26.md) |

## Multiplayer

The roll travels in the prime as every sortie's (its `subs.ambush` too: the dictionary is sent whole). The director
runs on the host only; the waves reach the clients as moving formations (`Net` blobs wake them) and its calls as
`sortie_ev` "say". The reveals (REVEAL ON FIRE) are the host's, sent as `sortie_ev` "lreveal" (NET_PROTOCOL 80).
QA `mp_ljv2_together`.

## The route authority (unified 2026-10-25)

`FlightRoute` is now a target plan on top of the one route builder, `FlightPlan.route` (docs/flight_nav.md "Routes"):
its own arc + straight builder and its `Audit` class are gone. It keeps what's its own (the live target, the rebuild
when it moves, the end modes orbit / post / land / through); the geometry is the shared curvature-limited route (the
HUD draws the very `rt` the lead flies), BETA in reach is `FlightNav.beta_near`, and the audits are FlightNav's single
set (PATH / SLOW / FOLLOW / PLACE, printed once by `Story._exit_tree` for every flown point and every plan; the
plan's own PLACE checks, its end within 150 m of the live target and a dead target's waypoint gone within 2 s, are
`FlightNav.place_plan_sample`).

## THE KILL DOCTRINE (2026-10-26)

The Developer, after the playtest (docs/playtest_ljv2_2026-10-26.md: 13 of 14 wing deaths in `kill_in`, the wing on
its legs in the Laser-class herd, mostly Grappler-class crushes): *"the wing lead can order the basic attack type:
slow and push from a distance, killing anything that gets close, trying to push into the BETA herd; OR a fast hard
dash down, flying over them, chaffing where necessary, staying high but relatively safer. The lead can call their
decision as they approach. They shouldn't just land in the swarm and try to fight."* Lore: docs/lore/laserjagd_doctrine.md.

**One shared behaviour** (`scripts/kill_doctrine.gd`, `KillDoctrine`; `Story.kd`): every beat whose waypoint is a
Laser-class group (`lasers:<group>`), with pilot mode `fight` and a `plan` or `ring` lead, is a doctrine kill. That
covers both LASERJAGDs' `kill_in` (the old one's ring is flown as the plan now); a beat's lead `"doctrine": false`
opts out. The lead flies through the one route authority (FlightRoute / FlightNav), and the wing flies through the
shared Wingman layer (`Wingman.doctrine`). No mission has a copy.

### The approach and the call

1. At the kill beat's start the lead is in at NOE onto the group (a plan, `end: orbit`). If she gets there before
   the call is out, she orbits it at speed. She never goes down onto the legs before the flight knows how it's going
   in.
2. `CALL_AFTER` (1 s) in, the SL (`StorySortie.sl()`: 01, or the acting lead) picks with `KillDoctrine.pick`. Her
   class counts (ROOKIE -0.7, PILOT -0.25, VETERAN +0.15, ACE +0.55) and so does her personality (hothead +0.35,
   nervous -0.4, steady -0.1, ...). The situation counts too:
   - a battered wing (mean hull under 80 %) leans grind, up to -0.5;
   - green wingmates count -0.15 each (two at most);
   - no chaff left counts -0.3;
   - a tank under 45 % counts +0.2;
   - a big herd (over 250) +0.15, a small one (under 100) -0.1;
   - 8+ Laser-class +0.1;
   - noise of ±0.2.
   A positive total strikes.
3. She says it: `st_sj_0<n>_kd_<strike|grind>_<a|b>` (a generated lead: the pool's `sl_kd_strike` / `sl_kd_grind`).
   The order is an OrderPace ticket. She takes it up when it's released (her words over, then the human beat), and
   each wingman follows `OrderPace.STAGGER` after her. A wingmate acks as her words end (`st_sj_0<n>_kd_ack_<doctrine>`;
   a generated mate: the pool's `ack`). The key line changes to STRIKE / GRIND. Emergencies (dodges, the laser dash,
   breakouts) stay instant.
4. **A human SL** picks on the radio wheel (6 > ALL > 0 KILL ORDER > 1 STRIKE / 2 GRIND; docs/radio_wheel.md). The HUD
   prompts for it. Unpicked after `PLAYER_WAIT` (9 s), the AI's suggestion goes. In co-op the host decides: a
   client SL's pick is sent as `kd_pick`, and the host tells the clients its pick as `kd` (NET_PROTOCOL 82).
5. **The switch.** A strike whose runs stop killing (no Laser-class down for `STRIKE_STALE` 45 s, `STRIKE_MIN` 80 s
   in) is called off for the grind: the grind call, paced the same way. A green wing's passes miss too often.

### STRIKE: go in hard

- **The lead.** She flies the plan's ORBIT over the group at `STRIKE_V` (125 m/s, never slower). The orbit is a
  circle through the point, so every lap is a run over the herd: radius v^2 / 30, about 520 m, a lap about 25 s. It
  starts within `STRIKE_ORBIT_R` (1.3 km) of the group (`FlightRoute.start_orbit`). While she orbits, the circle
  follows the marching group (`shift_end`). Only a target somewhere else (over 250 m at once: the next group) ends the
  orbit for a new plan.
- **The wing.** It stays in its NOE slots the whole kill: never jump mode, never the legs, no blade fight.
  - **Height.** It flies at `STRIKE_AGL` (18 m) where the sky's open, above the Grappler-class crown (15 m). Under a
    Laser-class's sight it keeps no lower than the laser floor (`LaserNet.floor_feet`: feet that low are never a
    target), not the floor less the usual 4 m margin.
  - **Targets.** It fires on the pass. The kill's Laser-class come first (`hunt_nest`), picked from `STRIKE_PICK_R`
    (600 m) out.
  - **Chaff.** It chaffs when a sight line opens (`Wingman._exposure`).
- **Not built.** The AI's NOE hard dash: `_hd_think` doesn't run in NOE formation flight (docs/hard_dash.md), so the
  strike's dash is its speed. The grind's jump-mode fight keeps the AI's hard dash (breakouts, the laser dash).

### GRIND: slow and push

- **The lead's post.** It starts `GRIND_SD0` (460 m) off the group. It closes at `GRIND_PUSH` (6 m/s) while the herd's
  edge, the nearest BETA to her, is over `GRIND_GAP` (170 m) away. It gives ground at `GRIND_GIVE` (16 m/s) when a
  Grappler- or Destroyer-class comes within `GRIND_BACK_R` (160 m) of her or a wingman, or the edge is right on her.
  It stays between 150 and 620 m. She goes into jump mode onto the post at `GRIND_V` (32 m/s). `--kdlog` logs the post
  every 2 s.
- **The wing.** It fights in jump mode on its flanks, HOLD / ENGAGE as ever.
  - **Height.** It hovers low on the units (`GRIND_H` 16 m, capped by the ceiling, never under the laser floor). It
    uses its legs only with the tank under `GRIND_FUEL` (12 %).
  - **Position.** Its ENGAGE push is held to `GRIND_PUSH_MAX` (90 m) off its slot, so the formation holds.
  - **The step back.** It kites back at `KITE_V` (48 m/s) from a Grappler- or Destroyer-class inside `KITE_R`
    (140 m), and out of a crowd of 5+ round it, firing as it goes.
  - **No blade** unless it's dry (MeleeAI).

### The audit: WING GROUNDED IN HERD

Every automated run with a doctrine kill prints `WING GROUNDED IN HERD AUDIT PASS / FAIL`. It FAILs an AI wingman of
the flight on the ground (feet under 1.5 m, up, not knocked down or pinned) with 6+ BETA within 120 m for over 2 s in
the kill. Dragged down by a load of clingers (`PilotMech.load_sink`) is counted apart. Each death in the kill is logged
with whether she'd been grounded in the herd in the last 10 s. `--kill-doctrine=old` flies the old kill on the legs,
with the audit only, and FAILS it: the before, seed 5101, four rookies, 5 stretches up to 11.6 s and 3 dead.

### Measured (2026-10-26)

The runs: the playtest's seeds and rosters, 12 runs (both zones; R4, MIX, VET, ACE, BAT with the test kill, and the
forced A). Each was flown four ways:
- the old kill (`--kill-doctrine=old`);
- the AI's own choice;
- STRIKE forced on six of them;
- GRIND forced on the other six.

Two fixes went in first. `--test-flight` now really sets the AI wing's class: it was overwritten by the roster's
class, so the playtest's rosters all flew VETERAN. The strike's orbit got its fix too (below).

| | runs | wing deaths in the kill | grounded in the herd | kill time |
|---|---|---|---|---|
| old kill on the legs (the before) | 12 | **15** (9 Grappler-class or Destroyer-class crushes, 4 eaten, 1 breached, 1 self-destruct) | (old: on the legs throughout) | 34-88 s |
| AI's choice | 12 | **0** | 0 | grind 61-78 s, strike 19-155 s |
| GRIND forced | 6 | **0** | 0 | 44-73 s |
| STRIKE forced | 6 | **0** | 0 (one dragged down by 6 Tank-class: counted apart) | 42-247 s (rookies slowest) |

- **The AI's picks.** Rookie and pilot leads ground (R4, MIX with a rookie in 01, BAT), veterans and aces struck.
- **Whole-sortie wing losses.** These fell from 18 in the old 12 runs to the 2 test kills (`--kia=3@60`).
- **Still hard.** BETA weren't weakened. The kill is still where the herds, the Destroyer-class and the waves are.
  - A forced strike with a green wing is slow, and the switch hands it to the grind when the passes stop killing.
  - The exposure moves elsewhere. The strike lives on speed and the laser floor. The grind lives on the step back.
- **The strike's orbit (fixed).** Before the fix, the plan was rebuilt every time the group marched 60 m. With the
  target inside her turning circle she never got there, and one ace run orbited 1,200 s till bingo (`FlightRoute.stale`
  now leaves an orbit alone while its circle follows the target).
- **Finding, not fixed.** A stress-cracked wingman's RETREAT ran 65 km off the map in one run (02, ACE coast 5401). It's
  the retreat panic's own rule, for a separate look.

## THE KILL PRESSURE (2026-10-26 late)

After the kill doctrine, kill-phase wing deaths went from 15 to 0 in 24 runs. The Developer: *"don't want cheese deaths
from pilots being retarded, but should have some risk"*, and *"maybe have more BETA spawning in during a grind to
replace those that are dying, so you can't just safely kill everything and then finally get to the Laser-class."* Then,
from a playtest: the mission was *"trivially easy"*, two rookies and a veteran killing every Laser-class *"from a safe
distance"*. One shared kill-phase system (`scripts/kill_pressure.gd`, `KillPressure`, `Story.kp`, host / solo) for every
doctrine kill in both LASERJAGDs, plus the shared swarm, director and hit path. The pressure comes from the director and
from the wing's behaviour; no BETA stat changed.

### THE SCREEN: the herd's bodies block TSF rounds

The root of "from a safe distance": rounds aimed at a Laser-class flew over or through its herd. Now BETA bodies stop TSF
rounds at a Laser-class the same way they stop its beam (LaserNet's rule that BETA never shoot through BETA, made
two-way). This is one rule for everyone, in the shared hit path (`Weapons`' tracer step), covering the player's rounds,
the wing's and everyone else's:
- **The rule.** `LaserNet.screened(c, from)` asks whether the line from the Laser-class's eye to where the round was
  fired is masked by the bodies round it (`masked_line`, tight). It checks the broken-off ones and each formation's
  mass, with a cache of 0.4 s per Laser-class and 24 m cell. Inside `SCREEN_NEAR` (90 m) there's no screen: you're on
  top of it.
- **The round.** A screened Laser-class's round goes into a body of the screen instead (`Swarm.screen_body`: the
  broken-off BETA nearest the line within 60 m of it), or into its mass.
- **The AI.** It doesn't pick a screened Laser-class (`Wingman._pick_target`), and it picks none past a sensible range:
  `LZ_PICK_R` 380 m, the strike `STRIKE_PICK_R` 420 m (was 600). From the stand-off the wing shoots the screen. The
  grind thins it and pushes in; the strike passes over the top.
- **Tests.** `--screen=off` gives the old rule. Every run prints `LASER SCREEN: n rounds at a Laser-class taken by its
  screen, m AI picks passed over`.

### THE SHIELDS: bodyguards and a wall (scripts/swarm.gd, both steps)

The Developer: *"some BETA act as SHIELDS for their Laser-class packmates."* Each Laser-class group gets a small, set
number of shields from its own formation (`sortie.json` director `shields`, per grade: C and B have 3 Grappler-class and
1 Destroyer-class, A and S have 4 and 2). Every other BETA behaves as before.
- **The bodyguards (Grappler-class).** They stand on an arc round the group's Laser-class on the side of the nearest
  pilot. Each has its own post, `SHIELD_GAP` (8 m; 5 till 2026-10-27) clear of its neighbours and of the Laser-class, by the real bodies
  (`_RADIUS`, `G_SEP`). On station their claws are up in the guard the whole time: `gg` is kept up and planted
  (`_claw_zone`), `gst` holds the guard stance. The claws take frontal rifle rounds on their backs (`G_GUARD_CLAW` 0.1 of a
  round to the claw, `G_GUARD_PASS` x `CLAW_PASS` through to the body), so a frontal stream takes several seconds to get
  through. The counters are unchanged: flank shots, shots over the claw top, the 120 mm slug, the blade. Each claw hit
  throws chips off its back, and a broken claw comes off in pieces.
- **The wall (Destroyer-class).** At most 2 stand on a ring further out, crests turned to the nearest pilot. A rifle
  round off the front glances; the 120 mm goes through by design.
- **Behaviour.** The posts follow the threat smoothly (the bearing turns at most 0.2 rad/s), and the shields walk to
  them at their own pace, the last 12 m at a walk (`_nx_shield`: round their Laser-class and each other, no slide, no
  jump). A pilot inside 150 m
  makes a bodyguard break off and attack, leaving a gap. That gives the strike a reason to dive in, and the grind a reason
  to thin the screen first. Inside 90 m the wall Destroyer-class charges. When a group's Laser-class are dead, its shields
  go back to the herd.
- **The code.** `_shield_pass` (GDScript, 4 times a second) gives the posts (`c["sp"]`). The shared `_behave` hands a
  shield on post to `_nx_shield`; the C++ step calls the same GDScript function back (docs/native_swarm.md).
- **SHIELD AUDIT** (every run with shields). It FAILs if two shields, or a shield and a Laser-class, overlap for over
  2 s (closer than 0.8 of their two radii), or if a shield on post duty is stuck off its post (over 12 m off, not 2 m nearer and moved under 8 m in
  10 s).

**Grappler-class body spacing, everywhere.** The trailers showed Grapplers clipping into each other. The separation
now takes in every active Grappler-class within `SEP_NEAR` (900 m, was 160) of its prey, plus every shield, at the same
soft push as before (softer than the Destroyer-class's hard contact). The stall watch's `overlap` covers Grappler pairs
and Grapplers with Destroyer-class too (closer than half their separation for 1.5 s, both simulated, inside the
separation's reach).

### THE REINFORCEMENT TRICKLE (scripts/wave_director.gd)

While the objective's Laser-class live (from the push on), the director feeds small formations into the herd round the
Laser-class group nearest the lead (`sortie.json` director `trickle`, per grade):
- **Size.** The pool has 8 formations of 40, mostly small classes; at A and S each carries 1 Destroyer-class.
- **Rate.** One goes every `every` s (C 36, B 28, A 22, S 18). One more goes for every 40 of the herd killed x
  `refill[doctrine]` (the grind 0.7-1.15, the strike 0.35-0.6). A grind that kills from the stand-off sees the herd
  refill at about its kill rate.
- **Where.** The Developer: *"from a distance, not spawned nearby."* Each formation forms up 1.7-2.4 km behind the
  group from the flight (further out, 300 m a try, until it's clear), at least 2.6 km from every pilot, human or AI,
  and out of every human's sight over the land. Where the land gives no fold to hide it, it forms up 3.4 km or more
  away. It runs in at 26 m/s, following the group as it marches.
- **Limits.** None goes while 900 of the director's and the herd's BETA are within 1.2 km of the group. It stops when
  the kill's Laser-class are dead, and the pool recycles like the waves.
- **TRICKLE AUDIT.** It FAILs a formation that formed up within 2.5 km of a pilot or 1.5 km of the herd.

### STRIKE EXPOSURE, ONE CHAFF LOAD

Every run over the herd (a wingman within 230 m of a living Laser-class of the kill) rolls a sight line. The chance is
`P_PASS[grade]` (C 0.10, B 0.12, A 0.16, S 0.15) x the Laser-class within 1.4 km of her / 4 (0.35-1.5) x her class
(rookie 1.45, pilot 1.2, veteran 1, ace 0.75, kensei 0.65), and x2.5 in the strike's surprise.
1. **The warning.** On a sight line she calls it at once (`st_sj_0N_kp_laser`, "Laser warning!") and the Laser-class's
   charge tell shows (its eye flaring) for LaserNet's charge time.
2. **The chaff.** She has one load, and stays at one (the Developer: "keeps it tense"). It goes out `REACT[class]` s
   later (rookie 0.6-2.3, ace 0.25-0.85). It's in time only with 1.6 s left before the shot, while the cloud blooms. An
   ace holds hers when only one Laser-class is left round her.
3. **The shot.** A cloud in time refracts it. Otherwise she ducks under the line (`DODGE`: rookie 0.25 to ace 0.6), or
   loses a limb (half of the rest: an arm or a leg, "I'm hit!"), or loses the machine (`LaserNet.fire_at_wingman`).
The ceiling's own exposure (`Wingman._exposure`, every mission) gets the same warning call when a charge starts on her, and again every 4 s while it lasts.

### THE GRIND: clingers, fuel, rookie mistakes

- **Clingers.** These are the swarm's own Tank-class latch on a machine hovering low on the flanks. She shakes them off
  with the hard dash or the spin, her skill setting how fast (`Wingman._handle_latched`, `_hd_think`). If the load drags
  her down (`PilotMech.load_sink`), she calls it ("They're dragging me down!", `st_sj_0N_kp_drag`).
- **Fuel.** The grind's hover burns the tank at the player's rates. Under 24 % she calls it (`st_sj_0N_kp_fuel`) and
  drops back 320 m behind the lead, away from the herd (`Wingman.kp_back`). She lands there under 12 %, on her legs near
  a herd that's being fed.
- **Rookie mistakes.** A green pilot makes them (`MISTAKE` a second with BETA within 300 m: rookie 0.04, pilot 0.02,
  veteran 0.006; one every 30 s at most). She drifts too low (6 s at 2.5 m, called first: "I'm too low! Pulling up!",
  `st_sj_0N_kp_low`), or breaks late off a Grappler- or Destroyer-class within 160 m (5 s with no step back, called:
  `st_sj_0N_kp_late`). It's survivable if she's covered, and never a silent death.

### ONE FAIR SURPRISE A KILL (A and S)

The surprise comes 22-45 s after the doctrine's taken up, and CP warns 5 s ahead:
- **The grind** gets a Destroyer-class charge through its line (`st_sj_cp_kp_charge`): 3 at A or 4 at S of the herd's
  own Destroyer-class are sent at the flight.
- **The strike** gets a Laser-class sight-line spike (`st_sj_cp_kp_sight`): x2.5 on every pass for 22 s.
- **Not built.** A Heavy Laser-class group joining. Heavy Lasers are placed at a mission's load, one per index on every
  machine, so a runtime one needs network work. It's noted for later.

### THE FAIR DEATH AUDIT (every automated run, every AI wing death of the sortie)

Each death needs a readable cause and a warning or call in the 8 s before it. These count:
- a laser after the warning (kp_laser / chaff);
- a drag-down after a clinger call (onme_ / kp_drag);
- a low-fuel call (kp_fuel / bingo);
- a charge warning, for a Destroyer-class death;
- a hit call (hit_);
- a stress or panic state (panic_ / sd_ / eject_ calls, Wingman.panic, stress over 60);
- knocked down (downed_);
- a Fort-class's stinger (an exception, noted: a 60 m giant in plain sight, with no warning call of its own yet);
- a rookie's own call (kp_low / kp_late).

It FAILs on cheese:
- on her feet in a herd while fuelled and whole (feet under 1.5 m, 6+ BETA within 120 m, tank over 20 %, hull over
  60 %, not down, nothing on her);
- flying into the land or her own side (CRASHED, CAUGHT IN BLAST, CARPET BOMBING; CRASHED INTO THE HERD is the BETA's
  bodies, judged by the calls like any other death);
- killed with no call before;
- a stall (under 3 m/s off the ground for 6 s, not held) or a route bug (over 1.5 km off the lead).

`--kia` test kills are left out. A story's own scripted death (`Story._kill`, the old LASERJAGD's and the story missions' written ends) is logged FAIR as the story's, not judged. Each death logs `FAIRDEATH t callsign (class) cause: FAIR | CHEESE, why`. The end of the
run prints `KILL PRESSURE: ...`, `KILL TIME kill_in DOCTRINE (by): n s ...; the first Laser-class m s in` and `FAIR DEATH
AUDIT PASS / FAIL`.

**The audit's first find (fixed).** A veteran in an S hold walked on her legs to a supply canister that the BETA had
reached, and was crushed: on her feet in the herd for 8.5 s. `FlightNav.Rearm` no longer sends anyone to a supply with
6+ BETA within 120 m of it. Anyone already out to one when they arrive is called back, and isn't sent again for 20 s.

### The kill's clock

The strike gives up for the grind sooner: after 28 s of runs with no Laser-class down (`STRIKE_STALE`, was 45), and not
before 50 s in (`STRIKE_MIN`, was 80). Before, a strike ran 140-250 s.

The grind's post now presses on at `GRIND_CREEP` (2.5 m/s) while the herd's edge is on the lead but nothing big is
close. Before, it closed only while the edge was over 170 m off, and the herd the trickle keeps feeding never thinned
that far: a kill held at its first post for 400 s. The big ones still give the ground back at 16 m/s.
`--grind-standoff` (tests) holds the post where it starts: the stand-off-only grind.

### Small fixes the first runs found

- **The ceiling's charge is called again.** A charge held on a wingman behind a mask can run long. The warning is now
  said again every 4 s while it lasts, so the shot never comes without a fresh one.
- **A sight line opened on a pass runs to its shot on time.** This holds through the strike's switch to the grind.
  Before, three shots were held over the 9 s of the new call and fired at once, with no warning in reach.
- **Every laser death is warned, in every path.** The panic climb's, HAF's and a Heavy Laser-class's charges call the warning too, and `LaserNet.fire_at_wingman` holds a shot that comes with no call in the last 4 s for 1.5 s after calling it (a story's reprieve handing the player's shot on).
- **A stuck shield is swapped out.** A shield on post duty stuck off its post for 10 s (hemmed in by the herd) is let go
  to the herd, and the next nearest takes its place. The SHIELD AUDIT counts the swaps, and FAILs a group whose posts
  6 shields in a row couldn't reach.
- **The last Laser-class's refill eases off.** The trickle's refill for a group scales with its Laser-class left: 4
  give the whole rate, 1 gives a quarter. A rookie wing's grind on a group's last two ran 480 s against a herd refilled
  as fast as it thinned (A, MIX, kitayama 6302). The flight then went bingo and withdrew.
- **No AI wingman stands in the mass (`Wingman._vertical`).** On her legs with 4+ BETA within 60 m, fuelled (over 20 %),
  whole enough to fly, nothing on her and not on the blade, she goes up on the units, `HERD_HOP_H` (16 m) over the ground
  as the grind's hover does, under the ceiling. A hold's wing stood on its feet among a wave and was crushed: the FAIR
  DEATH AUDIT's cheese.
- **A released shield rejoins its mass.** Its Laser-class dead, or every pilot 1.6 km off: out of every human's sight
  (1.5 km), it goes back into its place in its formation's mass. Before, they stood far off their places for minutes:
  the stall watch's `goal`.

### Round two (2026-10-27)

The coordinator's review asked for QA green, the rates on target, and the open cheese fixed.
- **The grind's sight line (C and B were too safe).** Every 10 s, each wingman of a grind within 600 m of a living
  Laser-class of the kill rolls `P_GRIND[grade]` (C 0.025, B 0.05, A and S 0.02). The roll is scaled, as the strike's
  is, by the Laser-class round her and by her class. A hit opens the same called sight line as a strike's pass: her
  "Laser warning!" and the charge tell first, then her one chaff, a duck, a limb or the machine. It's the moment a
  wingman tops a fold close to the group on the push.
- **S gets its relief** (MISSION_RULES 4.2: 2-minute holds with backup). `relief.json` `v2_hold` brings S's relief
  58-72 s into the hold, a machine short half the time; S had none before. The RELIEF AUDIT now holds S to it too.
  The board's S line says so (a thin relief flight, late).
- **THE UNJAM** (`Swarm._d_unjam`, GDScript, once a pass, between the steps: parity unchanged). An active
  Destroyer-class pressed at a crawl against a standing one (dormant, or in its formation's mass) for over 3 s wakes
  that one, and the two shoulder round each other. Before, it swung off, came back onto the statue, and repeated:
  the stall watch's `goal`. A wind-up held over 4 s launches. A Destroyer-class that isn't stepped (dormant, or let
  go) never keeps a wind-up: the stall watch's `state`.
- **A shield let go** (`_shield_let_go`: its Laser-class dead, every pilot gone, or swapped out stuck) rejoins its mass
  out of every human's sight, or, its formation asleep, lies dormant. Before, swapped-out shields stood far off their
  places: the stall watch's `spot`.
- **The SHIELD AUDIT counts shields on post duty.** A bodyguard broken off at a pilot inside 150 m is a Grappler-class
  hunting like any other. `SHIELD_GAP` went from 5 m to 8 m.
- **The retreat's leash** (`Wingman._move_retreat`, the route-bug cheese, S kitayama 6405 / 6403). A cracked
  wingman's retreat ran away from the BETA and toward our side of the front. Deep in their country that took her 1.4
  km off the flight, and she was lased flying back alone. Past 450 m from her lead the retreat now bends back toward
  the flight; past 900 m it heads for it. The audit also doesn't call a wingman's distance from the lead a route bug
  within 45 s of a panic, since a retreat is a stress state of its own.
- **The lift out of the mass uses the audit's own measure.** That's 6+ BETA within 120 m, as well as 3+ within 60 m. A
  rookie on her feet in S's hold with 6 round her at 100 m wasn't lifted; now she is. A dry pilot is lifted too (the
  DRY RULE's up).
- **The 590 s rookie outlier** (A, MIX, kitayama 6302) now kills in 97 s.
- **A bug of mine, found and fixed.** The stall watch's Grappler overlap check (first round) rebuilt the swarm's
  `_dall` with the Grapplers in it. `_dall` is the Destroyer-class list that the separation's anchors come from, so in
  every `--stall-watch` run standing Grappler-class became anchors for the Destroyer-class's hard contact: a
  Destroyer-class jammed nose-on against a Grappler-class. The stall watch now keeps its own list.
- **The wind-up cap is 2 s** (D_WIND_T is 0.7 s; the stall watch's DWU_T is 3 s). The sweep of the not-stepped
  Destroyer-class builds `_dall` itself if the anchors haven't yet.
- **A Destroyer-class lets go of a pilot past its charge** (`ATTN_LOSE_R` for the Destroyer-class: 900 m to 790 m,
  under `D_CHARGE_R` 800 m). One held a claim on a pilot 825 m off, standing still for good: too far to charge, too
  near to let go. That was the stall watch's last `goal` in the ljv2 jobs. It's a constant both steps read, so parity
  is unchanged.
- **The FAIR DEATH stall check skips a hover on a post.** On a doctrine post or in the fight, a hover is her place, not
  a stall. The grind's wingmen hovering on their flank spots were called "stalled" when a laser got them.
- **The strike's S chance is 0.15** (was 0.18): four aces striking at S lost all three twice in a row.
- **Test switches for the A/B:** `--no-unjam` and `--no-herd-hop` (with `--sep-near=` from the first round).
- **WING GROUNDED IN HERD's grace.** For 1.5 s after a drag-down's last clinger is shaken off, she's still getting up,
  not standing in the herd (`KillDoctrine.DRAG_GRACE`). The climb off the ground after a drag-down failed the audit at
  2.2 s once.

### Lines

Recorded 2026-10-26 (`tools/voice/lines.mjs`; GPT human-speech pass in the gpt-room first; `clip_qc.mjs`; `gap_check.py`
clean). The story cast (01, 02, 03) has 15 lines and CP has 2; it took 27 takes for the 17. The pool has `kp_low.a` and
`kp_fuel.a` for the 20 active voices (`pilotgen.mjs`, `pilotgen_qc.mjs`, re-rolled three times). Two never passed and
were dropped from the banks (sawaro's kp_low, tsuki's kp_fuel); the map's alt covers them (`warning`, `sl_joker`). A
generated pilot's kp_laser is the pool's `warning`, kp_late its `grappler`, kp_drag its `onme`. BARK AUDIT rules are in
data/bark_context.json for every one. Examples:
- 03 `st_sj_03_kp_laser`: うそでしょ、レーザーに狙われてる！レーザー警報、レーザー警報！ / "No way, they're targeting me! Laser
  warning, laser warning!"
- 02 `st_sj_02_kp_fuel`: 推進剤がもう尽きる！後退して着地する、援護を頼む！ / "I'm almost out of propellant! I'm falling back to
  land, cover me!"
- CP `st_sj_cp_kp_charge`: 震動反応！突撃級が群れから飛び出した、そちらの編隊に向かっている！進路を空けろ！ / "Seismic contact!
  Destroyer-class have broken from the herd and they're heading for your formation, so get out of their path!"

### Measured (2026-10-26 late)

There were two full batches of 20 autopilot sorties each: every grade (forced), both zones, and five rosters, with the AI's
own doctrine choice and some forced. The rosters were R4 (four rookies), MIX (an ace and three rookies), PIL (four
pilots), VET (four veterans) and ACE (four aces). The player flew invulnerable. Counted per AI wingman per sortie, three a
run:

| Grade | Target | Whole sortie (40 runs) | In the kill | Last batch alone (20 runs) |
|---|---|---|---|---|
| C | 3-5 % | 0 of 24 (0 %) | 0 % | 0 of 12 |
| B | 8-10 % | 2 of 30 (7 %) | 3 % | 0 of 15 |
| A | ~15 % | 6 of 30 (20 %) | 20 % | 3 of 15 |
| S | ~25 % | 21 of 36 (58 %) | 25 % | 8 of 18 |

- **By roster.** At A and S most deaths are strike lasers on the aces' and veterans' runs: A ACE 4 of 6, S ACE 6 of 12.
  Rookie wings grind and die in S's hold: S R4 6 of 6, all of them in the hold with 4 waves of 380 at the line. At C and
  B, rookie wings grind and their mistakes are covered.
- **What it means.** The kill's own pressure is near the target at A and S, and under it at C and B. S's whole-sortie
  number is the hold's, with the bigger waves.
- **The last re-measure** (12 runs: C and B with four rosters each, S with four; after S's waves went to 300 with a
  3-wave hold, the rookie drift was exempted from the lift, and the mistakes were raised):
  - C 0 of 12, B 0 of 12;
  - S 5 of 12 (42 %), 2 of them in the kill;
  - all 5 deaths fair; kills 46-118 s (median 91).

  C and B are still under target. Their AI leads grind, and the grind's risks (clingers, drift, late breaks, the
  trickle) are called and covered: drift and late breaks happened 1-5 times a kill, and no wingman died of one. The next
  lever is fair, called exposure on the grind's push (a sight line when a wingman tops a fold close to the group), not
  more BETA. It isn't built.
- **FAIR DEATH.** In the two batches, 25 deaths were fair and 4 were cheese:
  - two hold wingmen on their feet in a wave: fixed, the lift out of the mass;
  - a panicking pilot's laser death the audit miscounted: fixed, panic counts for a laser too;
  - an ace lased over 1.5 km off the lead in a strike (S, kitayama 6405): **not fixed**. The audit calls it a route bug;
    it's for a look at the strike's orbit and the retreat.

  Earlier runs found a rearm into the herd and three shots held over a switch's call. Both were fixed (listed above).

**Time to the Laser-class: the stand-off can't cheese it.** B, four veterans, the grind forced, the same two seeds
pushed and held at the stand-off (`--grind-standoff`):

| Seed | Pushing in: the kill | Held at the stand-off |
|---|---|---|
| kitayama 4201 | 84 s, then 127 s | never: 1,330 s with Laser-class still alive, all three tanks down to 12 % (three low-fuel calls) |
| coast 4202 | 116 s, then 113 s | 111 s in the first batch (the group marched into the flight), never (1,349 s) in the second |

The first Laser-class kill comes early either way (3-70 s: the AL rounds and a lucky line). It's the whole group that
the stand-off never gets.

**The screen's effect (A/B, `--screen=off`, `--no-shields`).**
- **B, veterans, grind, kitayama 4201.** With the screen and the shields, the kill took 84-127 s. With neither it took
  68 s.
- **S, four aces, coast 6404.** With both, it took 157-176 s and the strike gave up for the grind. With the screen only,
  157 s. With neither, 82 s: the strike killed every Laser-class from range and never switched.
- **The cost.** In the runs with the screen, the AI passed over a screened Laser-class 50-4,000 times a run (`LASER
  SCREEN` lines), and 0-690 rounds went into the screen. Two kills ran long: 395 s before the post's creep went in, and
  590 s once in the last batch (A MIX, a rookie wing that ran dry and was withdrawn).

**Kill-phase durations** (from the doctrine taken up, 40 runs): 51-164 s, median 103 s, plus the one at 590 s. Before,
a strike ran 140-250 s.

**Frame time, the busiest case.** S, coast 6404, the kill and the hold, real time, headless (`--prof`: CPU and
simulation, no GPU), the C++ swarm:

| Preset | Mean fps | 1 % low | Frames over 17.5 ms |
|---|---|---|---|
| default | 138 | 34.5 | 3.6 % |
| POTATO | 131 | 31.2 | 10.5 % |

A windowed measurement, with the GPU's share, is for a run the Developer okays (helpers run headless).

**QA status and open items.** These are recorded in the commit message.

### Measured, round two (2026-10-27)

These are deaths per AI wingman per sortie on the round-two code. Batches: two full 20-run batches, plus 16 C/B runs on new
seeds (7101-7108, 7201-7208) and 7 S/A reruns. The grind's sight-line and strike chances were set from them; the last
nudge (B 0.07 to 0.05 on the grind, 0.14 to 0.12 on the strike) came after.

| Grade | Target | Runs on the settings it ended on | Pooled, all round-two runs |
|---|---|---|---|
| C | 3-5 % | 1 of 24 (4 %, C 0.025) | 1 of 48 |
| B | 8-10 % | 6 of 24 (25 %, B 0.07; trimmed after) | 8 of 54 (15 %) |
| A | ~15 % | 4 of 15 (27 %) | 7 of 30 (23 %) |
| S | ~25-35 % | 3 of 18 (17 %) | 16 of 54 (30 %) |

- **FAIR DEATH.** All 27 deaths on the round-two code were fair, and none was cheese. Two "stalled" verdicts in the
  stand-off test were the audit misreading a grind hover; that's fixed.
- **Time to the Laser-class** (B, veterans, grind).
  - Pushing in, the kill takes 84-150 s.
  - Held at the stand-off on kitayama 4201: never (1,330 s, out of propellant).
  - On coast 4202 the stand-off reached them in 101 s: the group marches into the flight.
- **Kill phase:** 62-233 s, median about 103 s.
- **The rookie outlier** (A MIX kitayama 6302): 97 s.
- **The route-bug seed** (S kitayama 6405): its deaths are now fair warned lasers, inside the flight.
- **Final batch** (32 runs, new seeds 8101-8108, 8201-8216, 8401-8408, on the trimmed B settings): C 1 of 24 (4 %), B 5 of
  48 (10 %), S 2 of 24 (8 %); all 8 deaths fair (warned lasers in the kill). Kill median 99 s (58-242 s). S pooled over
  all round-two runs: 18 of 78 (23 %), under the ~30 % aim on this batch.

### The Destroyer-class stalls (round two, late)

Three causes found in the ljv2 S jobs, all fixed in GDScript between the steps (the C++ step unchanged, parity holds):
- A Destroyer-class woken from dormant and let go four ticks later (before it got its vanguard goal) went dormant and
  awake every pass, crouching to wind up at every waking: WAKE_GRACE (3 s) before a woken one can be let go.
- Its vanguard goal taken away and given back at exactly D_VANGUARD_R: D_VANGUARD_HYST (150 m) keeps it a little past.
  (This last fix went in at the wrap-up and was only covered by the tail of the final sweep.)
- A held wind-up: _d_unjam caps it at D_WIND_MAX for every active Destroyer-class; one let go mid wind-up counts as launched.
- The FAIR DEATH route check no longer measures to a dead lead, nor counts a wingman with a living flight-mate within
  600 m as strayed (the lead had run on ahead of them all).

## Lines

The kill doctrine's lines were recorded 2026-10-26 (QC: clip_qc / pilotgen_qc, gap_check). They are:
- Kagari, Tsukikage and Hayabusa: `st_sj_0N_kd_strike_a/_b`, `_grind_a/_b`, plus the acks `_kd_ack_strike` and
  `_kd_ack_grind`. All 18 passed.
- The pool: `sl_kd_strike.a/.b` and `sl_kd_grind.a/.b` for the 20 active voices. 7 takes never passed and were dropped
  from the banks; every voice has at least one take of each.
- The wheel: `me_rw_strike_a/_b` and `me_rw_grind_a/_b` for the four player voices and h4, with the skips in
  docs/radio_wheel.md.

For example, Kagari's 全機、攻める！最高速で、群れの上を抜けて、通過しながらレーザー級を撃て！地面には、降りるな！ / "All units,
we're going in hard! Full speed over the top of them, shoot the Laser-class on the pass and don't touch the
ground!", and 全機、ゆっくり押すよ！群れの縁から距離を取って、隊形を保て！寄ってきた奴は落とす！ / "All units, we push slowly!
Keep your distance from the edge of the herd and hold the formation! Anything that gets close, we kill it!".
BARK AUDIT rule: `st_sj_0N_kd_*` only with Laser-class alive.

Every line is a recorded one. `st_lj2_cp_late` (CP, EXIT late) was recorded 2026-10-25, with the tracking lines
(`sj_b_track` / `_v2`, `st_sj_cp_tracking`):

- `st_lj2_cp_late` (CP, EXIT late): 全機、こちらCP！攻撃隊の到着が遅れている！防衛線まで後退し、到着まで持ちこたえろ！あと数分だ！補給輸送隊をそちらへ送る！
  / "All units, this is CP! The strike package is running late! Fall back to the line and hold it until they get
  there, it's a few more minutes! I'm sending a supply convoy up to you!"

## Tests

`python tools/qa_sweep.py --only "ljv2"`: `ljv2_<grade>_<zone>_<seed>` (C / B / A / S, both zones, two seeds each;
B / A / S's second seed forces the hold), each must print every audit as PASS (the job's expects); `mp_ljv2_together`.
Since 2026-10-26 every ljv2 job also expects the lead's doctrine call and `WING GROUNDED IN HERD AUDIT PASS`, and
`ljv2_kill_strike` (four aces, coast 4202) and `ljv2_kill_grind` (four rookies, kitayama 4201) force each doctrine:
the call, the order released after it (`--orderlog`), the lead taking it up, every audit PASS.
Since 2026-10-26 late every ljv2 job also expects `FAIR DEATH AUDIT PASS`, `TRICKLE AUDIT PASS`, `SHIELD AUDIT PASS` and
a `KILL TIME kill_in` line. `ljv2_kill_standoff` (four veterans, kitayama 4201, the grind forced with
`--grind-standoff`) holds every audit too; its KILL TIME is the stand-off measure.

Measured 2026-10-25 (`--only "lj_|ljv2|mp_sortie_together$|menu$"`, 67 jobs): 65 OK, every old LASERJAGD job and both
co-op runs among them. Every ljv2 run: PATH, SLOW, FOLLOW, PLACE, DESTROYER CAP, HOLD, RELIEF PASS. Two runs failed on
STALL WATCH only, with swarm-side flags in the Laser-class escort herds (not the director's waves): a Laser-class
"not stepped" 9 s once the whole AI wing was dead (B kitayama 4202), two Soldier-class creeping and standing
(B coast 4202). Both passed when re-run (the swarm isn't deterministic run to run). They're for the swarm's own
stall work (docs/swarm_bugs_2026-10-25.md): the swarm wasn't changed here.

## THE PACKS (2026-10-29, the Developer: "2 wings, attacking at a distance to each other, hunting packs of Laser-class moving up in herds of BETA")
- **The Laser-class:** four small packs of 4-5 (`nest.pk0` / `pk1` on the left of the way in, Taka's; `pk2` / `pk3` on
  the right, Shiden's) and the main wave of 10-15 behind them (`nest.main`): the type's own `nest_formations`, each
  formation's `lasers_roll` seeded from the roll (SortieGen). CP's kill call `st_lj_cp_packs` says so.
- **Shiden** (`other_wing.json`, THE OTHER FLIGHT in formation, always): at the kill it splits for the two packs on its
  side (`formation.split.packs`, OtherWing._split_pick), strikes each in turn (NOE runs round it), then rejoins.
  Its fight is real BETA, seen across the valley.
- **The flight's waypoint** (Story._lhp_eligible): its own packs first (Shiden's left to it while it lives), the main
  wave only once no pack's left to it, then whatever's still standing.
- **The doctrine by size** (`kd_packs.strike_max` 6, Story._kd_pack_choice): a pack, the STRIKE; the main wave, the
  GRIND; called afresh as the flight moves on to each group.
- **The budget:** ~130 BETA round each pack, ~550 round the main wave, smaller director waves (pool 3-5 of 160-220).
  Headless, seed 9104 from kill_in: physics 2.2 ms a frame (LASERJAGD - ANIME's kill 4.2); the whole kill 59 s.
