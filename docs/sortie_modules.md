# Modular sorties ("pick 'n' mix", built 2026-10-09)

The Developer: *"Bits of the mission could be changed each time…"* A sortie is a sequence of
**stages**; each stage has **variants**, rolled when the sortie is primed. LASERJAGD
(`hunt_laser`) is the first sortie built this way. The system is general: convoy escort, recon,
refugee protection are future types (a new folder of packs, no new engine).

**LASERJAGD (NEW)** (`hunt_laser_v2`, 2026-10-25): a streamlined trial beside this one, five fixed stages, a handful of
rolls, one route authority and one wave director: docs/laserjagd_v2.md. A type may now build on another (`"base"`).

## How it works

```
data/missions/hunt_laser.json        the TEMPLATE ("sortie": "laserjagd"; its keys override the type's "mission")
data/sorties/laserjagd/sortie.json   the type: stages + variants, tiers, the base story / mission blocks, the briefing's open and close
data/sorties/laserjagd/<stage>_<variant>.json   one beat pack per variant
data/sorties/zones/kitayama.json     places by ROLE on the Kitayama zone
scripts/sortie_gen.gd   SortieGen: roll(), compile(), validate_all(), the rolls per template
scripts/story_sortie.gd StorySortie: the sortie's extras on the story sequencer
scripts/story.gd        Story in sortie mode (the story block's "sortie": true)
scripts/mission_status.gd  MissionStatus: the grade every mission gets
```

1. **The roll** (`SortieGen.roll`, seeded): at the **DIFFICULTY grade** the leader picked on the board
   (below; default B), one variant per stage, each weighted by the grade's table (`sortie.json`
   `grades.<G>.weights.<stage>.<variant>`; a stage it doesn't list: the pack's own `"weight"` for the
   grade's tier word). The variants' `"threat"` must land in the grade's band (`min_threat`..`max_threat`)
   or it draws again (40 tries, the closest kept): **never easy**. A variant's `"excludes"` bans later picks (`exit:hold` excludes
   `extra:help`: the same job twice). A variant a zone can't have becomes its stand-in (`"needs"` /
   `"else"`; a grade's own `"else"` wins over the pack's). A type's `"retired"` map (`SortieGen.unretire`) turns
   a retired variant a roll names (a forced roll, a debug scene, a trailer shot) into what flies now. Sub-rolls:
   the nest's site (and the old vague fix's error / no-fix sweep order, still drawn so seeds keep their other rolls).
   Sub-roll `nest_groups`: the nest's size (below).
2. **The compile** (`SortieGen.compile`): the picked packs become one ordinary story mission: beats
   concatenated in stage order, formations / allies / defences merged (each `"group"` name becomes a
   swarm nest index), briefing steps and params in order, facts collected. Placeholders: `@next` (the
   next stage's entry beat), `@stage:<id>`, `@prev_exit` (where the previous stage's variant ends: its
   `"exit"."at"`), `role:<path>` (a place). Same seed + same picks = the same mission everywhere.
3. **The run**: `Story` in sortie mode. The flight is the base's own wing (AI wingmen made by main.gd
   flying the roster: Zero wing, then generated pilots; co-op humans), formed on the story's lead point;
   nothing is scripted to die (KIA is for good, as in any sortie). `StorySortie` adds the cues and exits
   below, supply, bingo, the artillery, the bombers, reveals and the network sync.

### DIFFICULTY: D / C / B / A / S (the board, 2026-10-10)
The MISSION BOARD's DIFFICULTY row (`lounge.gd _board_grade`): the type's `grades.order`, a grade with
`"allowed": false` greyed out with its `"why"` as the tooltip (LASERJAGD's D: "Laserjagd is never easy"),
the chosen grade's `"desc"` under the row. Whoever primes picks (`SortieGen.choose_grade`: a different
grade forgets the kept roll); primed, it's read-only for everyone (cancel to change). The roll keeps
`"tier"` (hard / harder / brutal: older readers, the after-death outcome) and adds `"grade"` (the letter)
and `subs.nest_groups`; it travels in the prime (**NET_PROTOCOL 18**), so clients show the leader's grade.

| Grade (tier word) | Threat band | Laser-class | Variants allowed (weights) | BETA |
|---|---|---|---|---|
| D | - | - | not offered: "Laserjagd is never easy" | - |
| C (hard) | 7-11 | 8 (2 groups) | start farp 3 / post 1; front quiet; push valley1; find tracked; arty al; exit bomb 5 delayed 1; extra none 9 / help 1 | count x0.85, Destroyer-class capped at 2 % everywhere; nest herds x0.5 (1 % Destroyer); recharge 18 s, charge 3.0 s; 90 s of support on the nest |
| B (harder) **default** | 8-14 | 8 or 12 (2:1, 3:1) | start pad 3 post 2 farp 2; front quiet 3 engaged 2 hit 2; push valley1 3 valley2 3 east2 2 west2 2; find tracked; arty al; exit bomb 3 delayed 3 shotdown 2 straggler 1 resupply 1; extra none 3 help 1 | x1, Destroyer-class capped at 4 %; nest herds x0.5 (1.2 %); recharge 15 s, charge 2.75 s; 45 s of support where the guns are |
| A (brutal) | 10+ | 12 (3 groups) | start pad 3 post 2 farp 1; front quiet 1 engaged 3 hit 3; push valley2/east2/west2 2, valley3 3; find tracked; arty al; exit bomb 1 delayed 2 shotdown 3 straggler 3 resupply 2; extra none 2 help 2 | x1 (nest as built: 3 % Destroyer); recharge 12 s, charge 2.5 s; no support |
| S (brutal) | 13+ | 16 (3 briefed + a hidden reserve) | start pad 2 / post 3; front engaged / hit; push valley3; find tracked; arty al; exit delayed 1 shotdown 2 straggler 2; extra none / help | count x1.1, pace x1.08, line assaults x1.15; nest 4 % Destroyer; recharge 10 s, charge 2.2 s |

Why B is the default: the old roll was a hidden 50 % hard / 30 % harder / 20 % brutal draw; B is that
middle (the old hard and harder weights, floor 10, no valley3 and a ceiling of 16), and the old brutal
tail now lives in A / S, where the pilot chooses it.

**The nest's size** (`sortie.json` `"nest_groups"`): the mission's nest formations carry `"nest_slot"`;
those below the rolled size fly (2: g0 + g1; 3: all three herds; 4: plus the reserve at
`role:nest.reserve`, 650 m behind the nest unless the site names its own `"reserve"`). Each size has
`"names"` (`{nest_label}`: the kill briefing's objective label), `"alias"` (the CP lines that count them:
`st_sj_cp_kill_8`, `st_sj_cp_sat_exact_8`, `st_sj_cp_kill_16`) and `"facts"` (briefed "NEST: 8
LASER-CLASS (2 GROUPS)"; S's "A RESERVE GROUP: 16 LASER-CLASS" is revealed only at `kill_in`).

**On the record**: the compiled `"name"` gets `tier_name` ("OPERATION: LASERJAGD - A TIER": the debrief
header LASERJAGD - A TIER, PA, ticker, MISSION WATCH, the base's `sortie_log` mission), `"sortie_tier"`
(the letter): `sortie_log` entries' `"tier"`, the pilot's `tier_grades` ({tier: {grade: n}}) and
`last_tier`, the Hall entry's `"tier"`, the `MISSION STATUS ... [A TIER]` log line. No reward yet: a
future hook scales by tier x grade.

### The MAP and the board's tabs (2026-10-19)
The Developer: *"for sorties, need an option to choose which map the mission takes place on"*. The board's MAP row sits
under the DIFFICULTY: **RANDOM** (the default: the template's `"zones"` weights) or one of the maps the game has
(`SortieGen.MAP_ZONES`: kitayama, coast, asagiri once it lands; a zone without `data/zones/<id>.json` isn't listed). A map
the template doesn't fly (its `"zones"`), or one without the type's places (SEARCH AND DESTROY: no `"snd"` table), is greyed
with the reason as its tooltip and a line under the row. The pick forces the roll's zone (the same `zone` key
`--sortie-roll` takes; `SortieGen.choose_map`, a different pick forgets the kept roll) and everything else stays seeded and
weighted. The roll carries `"map"` (the pick; "" = RANDOM) in the prime: the lobby sees the leader's, read-only
(NET_PROTOCOL 57). Kept per sortie for the session (`SortieGen.maps`, as the DIFFICULTY's `grades`). Tests: `--sortie-map=<zone>`
(the host's board pick before the prime); the board test (`--lounge-test-board`) picks every map of every sortie through
its button and checks the compiled zone (MAP TEST lines, BOARD TEST: PASS); `mp_sortie_map` (co-op: the client's "MAP coast,
zone coast").
The board's lists are three tabs: **STORY**, **TRAINING** (Capt. Kurenai's simulator: `"category": "training"`) and
**SORTIES**; mouse or Q / E; the last picked is remembered (`board_tab_last`).

### Every variant has a defined entry and exit
`"entry": {"mode": "ground" | "noe" | "any"}`, `"exit": {"mode": ..., "at": role}`. The next stage's
first beat picks the flight up wherever it is (the lead's route is joined from the lead's position;
`"start"`: `@prev_exit` for `--beat` skips and debug scenes). `--sortie-validate` checks every
combination's modes chain.

### Places by role (`data/sorties/zones/<zone>.json`)
`start.pad|post|farp`, `front.line|c|cross|approach|hold|hold_watch|assault|assault_far|front_dir`,
`push.<route>.<0-2>`, `push_waves.<route>.<0-2>`, `nest_sites[]` (each: `c`, three `groups`, `search`),
`search_sector`, `exit.safe_line|extract|extract_alt|divert_from`, `battery.guns|rockets`,
`rtb.<start>` (the way home from the front side, home not in it). Computed: `start.this`,
`rtb.<start>.out|back|first`, `rtb.this.*`, `nest.c|g0|g1|g2|search|sector|approach|aim|sweep|sweep_end`.
A list of places used inside a list of places is spliced in (`"via": ["role:rtb.pad.out"]`).
Labels that name places are `{front_name}`, `{post_name}`, `{farp_name}`, `{alt_name}`,
`{route_valley|east|west}` (+ `_ja`), from the table's `"names"`.

**Which table**: Kitayama has a hand-tuned one (`data/sorties/zones/kitayama.json`). Any other zone's
is **derived from the zone's own role points** (docs/zone_builder.md: `start_*`, `front_*`,
`push_<route>_<n>`, `laser_*`, `safe_*`, `resupply_*` / `overwatch_*`) by `SortieGen.derive_roles`
(the crossing is the front point nearest the routes; the trench line the front points within 2.6 km of
it; three herds round each of the first three laser sites; the battery 6.5 km behind the line...).
A partial table with `"extends_derived": true` adds what the points can't say (the coast's
`data/sorties/zones/coast.json`: the ways from its starts round the coastal range). A derived zone also
swaps the lines that name Kitayama's places for place-free takes (`sortie.json` `"generic_alias"`).

**The map is rolled** (the template's `"zones": {"kitayama": 3, "coast": 2}`; `--sortie-roll=zone:coast,...`).

`"chaff_allowed"` (the zone JSON's own flag, else the role table's; default false): may command fire AL
(heavy-metal chaff) rounds here? LASERJAGD no longer asks (2026-10-25: the Developer decided AL is always used, so
the old "AL refused over farmland" stand-in, `al_refused`, is retired). The flag and `Terrain.chaff_allowed_at(pos)`
(farmland share near a point) stay for a future variant.

## LASERJAGD as built

| Stage | Variants (threat) | Briefed? |
|---|---|---|
| START | `pad` base airfield, ~13 km on the deck (2) · `post` Hill 512 ridge post: short, but the ridge is in the nest's sight (2) · `farp` FARP Kamiyama, shortest (1) | yes |
| FRONT | `quiet` the line digging in (1) · `engaged` already under attack, over the fight (3) · `hit` briefed quiet, hit as you cross (2) | quiet / engaged yes; *hit* is a surprise |
| PUSH | `valley1` (2), `valley2` (3), `east2` Ishida valley (3), `west2` western slopes (3), `valley3` (5): route + 1-3 advance waves rolling on the flight | yes |
| FIND | `tracked` only (0): the satellites track the Laser-class area; the flight goes straight there; each group is revealed the moment it fires (FIND AND ARTILLERY, ONE BEHAVIOUR below). Retired: `exact`, `vague`, `late`, `none` | yes: Kuze briefs the tracking (`sj_b_track`), CP sends the area in flight |
| ARTILLERY | `al` only (0): the fire mission, AL (chaff) rounds then HE, on every zone and grade. Retired: `none`, `conventional`, `al_refused` | yes (how effective it is: no) |
| KILL | `assault`: jump mode into the herds, every Laser-class (groups of four by the grade: C 8, B 8 or 12, A 12, S 12 + a reserve = 16) | yes (S's reserve: no) |
| EXIT | every one ends in the bombing run (THE ENDINGS below): `bomb` on time: withdraw past the extraction point, the carpet up the valley (1) · `delayed` the package held up: hold the line 180 s, may slip once (+120 s), then the bombers (2) · `shotdown` the package lased out of the sky from deep in their rear: hold 210 s for the second, a supply convoy (3) · `straggler` shot down by a Laser-class group the hunt never knew of: hunt it, then the second package (4) · `resupply` the bombers late: the long hold with the convoy and canisters, then the bombers (4) · retired, weight 0 (a forced roll flies them): `hold`, `compromised` | all briefed as the bombing run but `resupply` (Kuze: the bombers will be late); the delay, the loss and the missed group are surprises |
| ADDITIONAL ORDER | `none` (0) · `help`: after a successful hunt CP sends them to help the line (2) | no (comes up in flight) |
| RTB | `home` (the debrief comes up on the way home); `rtb_abort` is the withdrawal path | - |

Plus the MAP: Kitayama or the HAMANOURA COAST. 270 distinct combinations per zone, 540 in all (3,240 per zone
while FIND and ARTILLERY were rolled, until 2026-10-25).

### Honest briefing, hidden roll (multiplayer: nobody sees the roll)
- The leader's machine rolls when the sortie is first loaded (the board, the prime); the roll is kept
  until the sortie has been flown (`SortieGen.forget` at the return), so cancelling and re-priming never
  re-rolls. It travels in the lounge's "prime" message; every machine compiles the same sortie.
- The board shows the template only ("VARIABLE..."); once the briefing has started, "BRIEFED: ..." with
  what Kuze said. Col. Kuze briefs (briefer `hq`), only what's known: each variant's `"facts"` with
  `"when": "brief"` and its `"briefing"` steps.
- In flight a fact with `"when": "beat:<id>"` is revealed as that beat begins (`Game.sortie_revealed`):
  the ticker ("MISSION IN PROGRESS - ... - LINE QUIET / ROUTE: ... / NO SAT FIX") and MISSION WATCH's
  "REPORTS:" line show what's been revealed, nothing more (Net watch_text "facts", the announcement's
  "facts").

### Artillery: real Laser-class, real shells
- Every Laser-class shot (at a TSF, a wingman, a shell) costs that Laser-class its **recharge**
  (`LaserNet.recharge`, one number for everything in a mission: 12 s, `LaserNet.RECHARGE`, unless the
  DIFFICULTY grade's `"laser"` says otherwise: C 18 s, B 15 s, A 12 s, S 10 s; its `"charge"` is the
  charge-up before a shot, `LaserNet.charge_time`: C 3.0 s, B 2.75 s, A 2.5 s, S 2.2 s). While
  recharging it can't fire and isn't part of the ceiling (the sky over it is open): the classic
  doctrine's window.
- The corps battery is real allied units behind the line (8 x 155 mm SPG, 3 MLRS: `battery_guns`,
  `battery_rockets`, guns cold: order `"silent"`). The `barrage` cue lays each gun on its own point near
  the aim (`role:nest.aim`: the wave the satellites are tracking, moving with it) for N seconds.
- Each shell is checked once near its apex (`Allies._laser_intercept` -> `LaserNet.intercept`): the
  nearest charged Laser-class that can see it (its own sight line, at most 4 traced) burns it down and
  recharges. 12 Laser-class kill ~12 shells per 12 s: a barrage that outpaces that saturates them and
  the rest land and kill for real. Killing Laser-class reduces interception for later barrages. Beams go
  over the network as before (`Net.send_fx("beam")`), and every machine marks the shooter recharging.
- AL rounds: chaff clouds (`Chaff`) over the target block the sight lines (`Chaff.blocks`): far fewer
  intercepts, and the ceiling rises under them for about a minute.
- Readable: the HUD's objective note says **LASERS RECHARGING n/12** while any of the objective's are
  cycling; the ceiling hologram rises on its own (recharging Laser-class drop out of the ceiling);
  the `window` exit moves the arty beat on to **"They're recharging! NOW!"** (the SL) and CP's call.

### FIND AND ARTILLERY, ONE BEHAVIOUR (2026-10-25)
The Developer: *"forget the satellites thing. Have it so satellites are tracking. Whether they fix a Laser-class group
or not is irrelevant, since arty rounds are going in anyway. BETA reveal themselves as soon as they start firing. Always
have artillery firing a mix of anti-laser rounds and high explosive. That simplifies the need for excessive waypointing."*
And: *"I crashed out hard earlier because it was so lengthy and unfair."*

- **FIND: `tracked`, no roll.** Kuze briefs it honestly (`sj_b_track` / `_v2`: the satellites track the wave, they
  can't place each group, it doesn't matter because the guns hit the whole area, and a group that fires gives itself
  away). In flight (`find_tracked`) CP sends the area (`st_sj_cp_tracking`) and the lead goes straight to the approach
  (`role:nest.approach`, the existing route lead: no sweep, no search area, no site-by-site hunt).
- **REVEAL ON FIRE** (`LaserNet.reveal_on_fire`, the story block's `"lasers_reveal": "fire"`; LASERJAGD (NEW) inherits
  it). The groups still count as reported for the ceiling (the satellites have them), but a group is on the HUD (the
  radar triangle, the tactical map, the priority diamond, the target designator: `LaserNet.blob_shown` / `site_shown`)
  only once it has fired: at a shell (`intercept`), at the flight or the wing (`_confirm_site`), at a bomber or anything
  else (every beam: `_fired_near`), or a pilot is within 1.5 km of it (`REVEAL_CONTACT_R`, in plain sight: nearer, a group never seen firing switched the kill's waypoint so late that the lead turned 5-8 g). The reveal
  is the host's (solo: this machine) and goes to the clients as `sortie_ev` "lreveal" (NET_PROTOCOL 80). On a reveal:
  the HUD toast (LASER-CLASS GROUP FIRING - MARKED) and Two's "Got them! Laser-class, confirmed!" (`st_sj_02_found`,
  at most every 20 s).
- **Waypoints**: `tracked:<group>` (the find and arty beats) and `lasers:<group>` (the kill) read the same point
  (`Story._laser_herd_point`): the nearest revealed group's living Laser-class, else the tracked area (the middle of the
  group's herds that still have living Laser-class). One target each, no extra waypoints; the route authority flies to it.
- **ARTILLERY: `al`, always.** The fire plan (`arty_al`'s `"fire"`, timed to the run in by `StorySortie._fire_watch`)
  fires AL rounds over the area, then the guns and rockets with HE (`st_sj_cp_firemission_al_go`, `st_sj_fd_shot`,
  `st_sj_fd_splash`, `st_sj_03_beams`; Kuze's `sj_b_al`). The shells are real: the Laser-class burn what they can see,
  recharge, and reveal themselves doing it; the chaff blinds the groups under it. The window beat (`arty_al_call`:
  half the Laser-class recharging or blind under the chaff) is as before. The grades' nest support is on `al`.
- **Retired** (sortie.json `"retired"`; their packs kept, weight 0): FIND `exact` / `vague` / `late` / `none` ->
  `tracked`, ARTILLERY `none` / `conventional` / `al_refused` -> `al`. The QA jobs and debug scenes that forced them
  name the new picks (`lj_nofix` is now SATELLITES TRACKING (REVEAL ON FIRE)).
- **Grades**: FIND and ARTILLERY add no threat now (they added about 0-1 at C, 2 at B, 4 at A and 6 at S), so the
  threat floors came down by as much (B 8-14, A 10+, S 13+; C unchanged): the other stages' odds per grade are as
  they were (checked on 4,000 rolls a grade and zone). No difficulty was added anywhere else; the grade descriptions
  no longer promise "no fix" or "no guns".
- **QA** `lj_reveal_on_fire`: REVEAL AUDIT PASS (no group on the HUD before it fired, at least one held off it, at
  least one revealed by its own fire), the fire mission called, `find_tracked` and `kill_in` reached.

### Supply: joker, bingo, winchester (any stage)
- Measured every 2 s on the **flight's lowest tank** (nobody gets left behind): the player's
  propellant, each AI wingman's estimate (`Wingman.propellant`: the player's own burn rates for NOE
  cruise / hover, scaled by the mission's tank; it doesn't fly them, it's for the checks), each human's
  report (Net "supply").
- **BINGO = max(5 %, propellant to reach the extraction point at a 100 m/s NOE transit x 1.25)**;
  **JOKER = BINGO + 5 %**. The Developer suggested ~5 %; the transit term makes sure the call is
  never too late to get home from deep in BETA country (e.g. 15 km out: ~10 %).
- **WINCHESTER**: the flight's mean under 12 % of a load, or the player under 6 % while nobody else in
  the flight has 25 % of theirs (`OTHERS_LOAD`: the player alone dry is not the flight dry; until
  2026-10-10 it aborted the hunt with the wing at 60-90 %) (AI rifle rounds are tracked:
  `Wingman.ammo` + spare magazines).
- The SL (slot 01; dead: the lowest living slot acts) calls JOKER once, then at BINGO or WINCHESTER
  the withdrawal. An AI SL calls it itself (`st_sj_01_bingo` / `_winchester`, CP acks); if the acting
  SL is another AI, CP orders it. A **human SL** gets the HUD prompt **"BINGO FUEL - O: CALL RTB"** and
  the call is theirs (O; a client sends it to the host); CP orders it after 45 s if they don't.
- Before the nest falls: the hunt is **aborted** (`rtb_abort`, FAILURE - WITHDRAWN). After it, during a
  supply watch (help the line, hold the line): **recalled** ("pointless with no ammo"). Help the line is
  only ordered if the flight isn't already dry or bingo (else the SL / CP recall exchange instead).

### The flight lead (SL) and its pace
- **Slot 01 is the SL** everywhere: `Radio.leader_slot`, the follow block's `"who"`, WEAPONS HOLD/FREE,
  the supply calls, and the **formation lock** (`Formation.commander()` in sortie mode: whoever flies
  01, an AI wingman, a co-op human or you). 01 dead: the lowest living slot is the **acting SL** for the
  supply calls (`StorySortie.sl`), but has **no link authority**: no formation lock, no slave override
  (FIREFLIES' rule). The HUD shows `LEAD <callsign>` (or `NO FLIGHT LEAD - LINK DOWN`) beside the F chip.
- **Lead speeds** (m/s, the beat's `lead.speed`; raised 2026-10-10, the Developer: "very slowly, about
  360"): transits ~ the player's NOE cruise (top ~150 without boost): pad transit 145, post / FARP way
  out 130, push 145 (all routes), exit 140-145, divert 160, RTB 140, help-the-line 140; where it's a dash,
  160 (`arty_*_go`, the window); slower where the stage needs it: the line crossing 110-120 (out of it
  140), the exact fix 120, the search sweeps 55-60 (found: 110), join-ups 70-100, recalls 60.
  Wingmen hold formation to 235 m/s (`Wingman.FORMATION_TOP`); burn per km is about the same at 100
  and 145 m/s (`Wingman._burn_estimate`), so BINGO's 100 m/s transit term stays conservative.

### The laser ceiling is the AI's law too
- `Wingman._exposure`: an AI wingman with its feet above the Laser-class line of sight (the same
  `feet_ceiling` as the player's, the 10 m floor and recharging Laser-class out of it) is charged
  (`CHARGE_TIME`) and burned down (`fire_at_wingman`: a real KIA). Back under, the charge bleeds off.
  Story-scripted flights keep their scripted fates.
- They obey it: NOE height is capped 4 m under the ceiling, and the ceiling `CEIL_AHEAD` (0.6 s) ahead
  counts too (a ridge crest). Chaff: one load each, fired toward the Laser-class 0.6 s into a charge
  (`chaff_0<n>` call: no take recorded yet).
- Tests: `--wingceillog` (WINGCEIL: each wingman's height against the ceiling once a second, exposures,
  chaff, beams), `--wingceil-nofire` (the old behaviour, logged), `--wing-climb=<slot>@<s>` (forced climb
  to 150 m: it gets lasered).

### The nest assault (balance and feel pass, 2026-10-10)
**Terminology** (the Developer, 2026-10-10: "I don't like calling them nests... they are a mobile wave"):
the player never hears or reads "nest" / 巣. The Laser-class come in **groups** (a herd's four; JA 群: 第四群,
2群) and the whole concentration a Laserjagd hunts is a mobile **wave** (JA レーザー級の群れ; on the board
TARGET: 8 LASER-CLASS (2 GROUPS) / 目標：レーザー級8体（2群）, LASER-CLASS WAVE (REPORTED); objectives FIND THE
LASER-CLASS, LASER-CLASS LOCATED / DESTROYED). "Nest" survives only in code and data ids (`nest_groups`,
`role:nest.*`, `group:nest`, `Swarm` blob `"nest"`), these docs, the retired OPERATION: THREE NESTS and the
lore's Hive ("an underground nest": a Hive, not Laser-class).

The Developer: missions should be *"a fun, enjoyable and cinematic experience that is challenging and
rewarding"*; C *"a comfy-as-possible run with full support and minimal Laser-class targets"*, B *"a bit
of randomness, getting harder"*, A *"dangerous, random, death likely"*, S *"shit's fucked, aces only"*.
Before this pass the autopilot never finished the hunt at any tier and the AI wing never shot a
Laser-class. **What was wrong** (all fixed):
- `kill_in`'s waypoint was `group:nest`, the middle of the nest's herds: with two or three herds 650 m
  apart that is empty ground between them, and the lead's ring held 300 m off it: every Laser-class was
  400+ m from the flight.
- Laser-class only broke off a herd's mass within `Swarm.ACTIVE_R` (340 m) of a pilot, and the AI can
  only target a broken-off creature: nobody was that close, so nobody could shoot them.
- A Laser-class in a fold of the ground is out of sight from jump mode on the legs, and nothing ever
  looked from higher (the wing kept under the ceiling cap; so did its Destroyer hop: crushed).
- WINCHESTER aborted the hunt when the player alone was dry (the wing at 60-90 %).
- `kill_done` held the flight 12 s inside the awake herds; `exit_bomb` parked it on the safe line, 700 m
  from the valley route's advance wave (300 BETA, 7 % Destroyer-class) while the bombers came in.

**How the nest plays now**
- Waypoint `"lasers:<group>"` (`Story._laser_herd_point`): the living Laser-class of the herd nearest the
  lead, one herd at a time. The ring (`lead.mode` ring, standoff 330 m) closes on it, and presses in at
  `RING_PRESS` 6 m/s (to 110 m) when no Laser-class has died for 12 s (`Story.ring_standoff_now`).
- `Swarm.LASER_ACTIVE_R` 520 m: Laser-class break off within a rifle's reach (the flight stands off and
  shoots them out of the middle of the herd; the screen still eats rounds and charges).
- The pop-up (`Wingman.POP_H` 16 m): a Laser-class hidden from the ground but in sight from a hop is a
  target; the wingman hops over the line for a burst and drops before the charge on it reaches
  `POP_EXPOSE` (55 %) of a full one (`POP_GAP` 2.5 s between). Recharging Laser-class are out of the
  ceiling, so pops in the window are safe. A Destroyer's charge near a nest is hopped the same way.
- Fire support (grade `"nest_support"`: `{arty: [the arty picks that have guns], secs, r, back, danger}`;
  `kill_in`'s cue `nest_support`): the battery fires on the far side of the hunted herd (`back` m beyond
  its Laser-class, `r` m round), re-laid every 12 s; check fire while the lead or the player is within
  `danger` m of the aim. The Laser-class burn what they can see and recharge: **LASERS RECHARGING**, the
  SL's "They're recharging! NOW!" (`_hud_window`), and what lands thins the herd.
- `kill_done` breaks out NOE (a route to `nest.approach`, 8 s); `exit_bomb` withdraws past the safe line and
  the extraction point to the line and on home (no parking: the play-test pass below).
- The autopilot (tests) hunts like a pilot (`Story._ap_fight`, waypoint `lasers:`): Laser-class first (in
  sight, 500 m), the screen only inside 150 m, the pop-up while the charge is under 35 % (down at 45 %),
  hops capped under the ceiling, a sidestep off a Destroyer's line (`Swarm.destroyer_escape`; APDODGE log).
- The grade's knobs, compiled by `SortieGen.compile`: `"nest": {"mix", "count"}` (the nest formations'
  screen), `"laser": {"recharge", "charge"}` (-> the story's `"laser"`, `LaserNet.recharge` /
  `charge_time` set by `Story.setup`), `"nest_support"`, `"beta": {"mix_cap": {kind: share}}` (every
  formation's mix capped, the rest Tank-class).

**Readable and cinematic** (`StorySortie._kill_calls`, every machine)
- The kill beat's NEAR marker is the hunted herd, labelled **LASER-CLASS xN** (left in it); a finished
  herd and the marker flashes up on the next.
- **The SL counts GROUPS, not kills** (the Developer, 2026-10-10: "Ditch CP countdown, just have the SL bark
  the number of laser groups left"). When a group (a herd's four) is wiped out and others remain, the flight
  lead barks the groups left: `st_sj_0<n>_lzg_3` / `_2` / `_1` ("One group down! Two left!", "...the last
  group!"). The SL is `sl()`: slot 01, or the acting lead (02 / 03, the lowest slot still flying) when 01 is
  down; only an AI SL counts (a human SL keeps his own count; CP never counts: the old `st_sj_cp_lz_*`
  countdown, half and herd calls and the SL's per-kill `st_sj_01_lz_*` are gone, takes deleted). A generated
  SL speaks its own take: pool map `st_sj_0{n}_lzg_<k>` -> category `sl_lzg_<k>` (every active voice). A count
  is urgent and a newer one drops a stale one still waiting.
- A single kill gets at most the wingman's own shout (`st_sj_02_lzkill` / `st_sj_03_lzkill`; a generated pilot:
  its own `kill` bark), and sparse: `LZ_CALL_GAP` 20 s per pilot, `LZ_WING_GAP` 9 s across the wing, never in
  the breath of a group count.
- The last one: CP's `st_sj_cp_lasers_down` ("The sky is open!"), the SL's `st_sj_01_skyopen` ("That's all
  of them! The sky's open! All units, break off!"), `st_sj_03_did`; the ceiling hologram lifts away
  (`CeilingHolo.open_sky`: the last sheet drawn rises 650 m over 4.5 s and fades; shader uniform `lift`).
- Takes: the wing's kill shouts and sky-open lines (Bella / Jessica / Laura, v3, stability 0, style 1.0,
  `[panting] [shouting]`); the group counts: Kagari / Tsukikage / Hayabusa x3 each (Gemini QC 9/9 PASS) and
  `sl_lzg_*` for the 24 active pool voices (Gemini QC, fresh context per sheet; "ゲキハ" in katakana: v3
  reads げきは as "gekiwa").
- Log: `NEST t lasers n: hK n(out, rech) | you d | 01 d target hp ...` every 5 s of the kill stage;
  `SORTIE t Laser-class down (by slot s): n of N left, g groups left (a group finished) -> line`; `SORTIE t nest support ...`.

**Measured** (`python tools/sortie/combos.py --survive N` and `--survive N --survive-ace`; the autopilot is
weaker than a human, above all against Destroyer-class charges, which kill on contact: read the shape).
"Wing KIA" = AI wingmen killed in flight before the player died or the debrief; the after-action roll's
losses after the player's death are apart.

| `--survive` (real) | before: alive | done | wing KIA (at the nest) | after: alive | done | wing KIA / sortie (at the nest) | the player died in |
|---|---|---|---|---|---|---|---|
| C | 2/4 | 0/4 (2 stalled at the nest) | 2 (2) | 12/12 | 12/12 | 0.25 (0) | - |
| B | 0/4 | 0/4 | 8 (8) | 5/14 | 5/14 | 0.7 (5 in 14) | kill 7, push 2 |
| A | 0/4 | 0/4 | 3 (3) | 0/6 | 0/6 | 0.33 (2) | push 3, kill 2, find 1 |
| S | 0/4 | 0/4 | 0 | 0/6 | 0/6 | 0.5 (3) | push 5, kill 1 |

| `--survive-ace` (a Laser-class near the pilot dies every 3 s) | before: alive | done | after: alive | done | wing KIA / sortie |
|---|---|---|---|---|---|
| C | 1/4 | 4/4 | 3/4 | 4/4 | 0.25 |
| B | 1/4 | 1/4 | 3/4 | 3/4 | 1.25 |
| A | 0/4 | 0/4 | 1/4 | 1/4 | 0 |
| S | 0/4 | 0/4 | 0/4 | 0/4 | 0 |

(After: C pools two runs of six, B one of eight and one of six (4/8 and 1/6: the sim isn't deterministic run
to run). Kill-stage-only runs (`--beat=kill_in`) at C: every Laser-class dead in 55-65 s, 5 or 6 of 6
with no wing losses; before, the flight never killed one. A and S still die mostly on the push
(valley3's waves, 7 % Destroyer-class) before the nest: by design.)


## The play-test pass (2026-10-10): a moving wave, the guns on time, the way home
The Developer flew a LASERJAGD and reported eight things; what each became:
1. **The guns arrive before you do** (`StorySortie._fire_watch`): the arty pick's `"fire"` (compiled to the
   story's `"fire_plan"`: its cues in s after the call; `battery` / `approach` / `aim_at` for the ETA; `lead` s)
   is called when the flight's ETA to the go point (`role:nest.approach`, where the wave is now: the lead's turn
   points + its "to" + on to the go point, at 135 m/s) is the shells' time of flight (`Allies._flight_time`,
   guns to aim) + 4 s to lay + `lead` (6): the shells land a little before the flight gets there and the
   Laser-class are recharging as it arrives. Armed with an exact fix from the push on; with a vague fix or none
   once they're found (the lead's "to" is the approach). The arty beat's `fire_mission` cue is the fallback (a
   --beat skip). The arty beat no longer parks the flight: the lead creeps in (`"stop"`: a route that halts
   short, 1 km off the wave) until the window. New CP takes `st_sj_cp_firemission_go` / `_al_go`. Log: `SORTIE t
   fire plan armed ...`, `SORTIE t FIRE MISSION called (ETA ...)`.
2. **The window is the SL's call** (`StorySortie.sl_window`, cue `sl_window`): the AI SL (01, or the acting lead
   02 / 03: new `st_sj_02_gonow` / `st_sj_03_gonow`; generated: map `st_sj_0{n}_gonow` -> `sl_gonow`), a human SL
   a HUD cue; CP's `st_sj_cp_window` stays on disk, out of play (`--sortie-validate` fails a chain that says it).
3. **The SL's follow calls are throttled** (`Story._fo`, every sortie): `FOL_SORTIE_EVERY` 25 s between calls,
   none while the gap shrinks faster than `FOL_CLOSING` 10 m/s (already on the way back), and the calls start
   over from the mild one after `FOL_SORTIE_RESET` 20 s back in formation (the sharper ones only for a pilot who
   keeps drifting). Log: `STORY t follow: ... closing at n m/s: no call`.
4. **No hovering while the bombers come in**: `exit_bomb` withdraws on the deck past the safe line and the
   extraction point to the line (110 m/s: the bombs fall as it gets there; a zoom inset shows them), then on
   home; `exit_compromised` keeps moving after the divert. The break-out (`kill_done`) and the withdrawal
   fly at 30 m (the sky is open: over the Tank-class' leaps, as the old climb kept the wing out of them). The AI wing climbs over a bombing run only when bombs
   are due near it (`Bombing.threat_near`: within 25 s and 500 m of a target box). Before, `Bombing.active` (true
   for ever once called) held every wingman at 260 m, upright, from the call to the end of the mission.
5. **The wave marches** (the type's `"march"`, the grade's over it; `Story._march_tick`, its doc in story.gd).
   From the start every herd of the group walks on `toward` (`role:front.c`) at `speed` (C 5, B 5.5, A 6, S 6.5
   m/s: ~25-30 min to the line), moved as a mass (`Swarm.move_formation` every 0.5 s; a far herd with many
   broken-off / dead stepped less often); every place that belongs to the wave (`SortieGen._moving`: its herds,
   the approach, the fix's search area and the guns' aim, the true site in the no-fix sweep) moves with it
   (`Story.pt`; the lead's "to" / "via" looked up again as it goes). Within `surge_r` (1.4 km; S 1.6) of the
   flight a herd surges at it (`surge_speed` C 6 ... S 9 m/s, to `surge_stop` 600 m, short of the flight's own ring; the individuals and the
   Laser-class break off and fire as ever); the hunt done, no more surging; the bombers called, it halts where
   the bombs will fall; within `line_r` (2.2 km) of the line it assaults it (`Defences.add_assault`; CP's
   `st_sj_cp_wave_line` and the line's `st_sj_ln_engaged`; revealed THE WAVE HAS REACHED THE LINE). The
   briefing map shows the march. Log: `MARCH` lines. `--sortie-validate` checks the march's group and places.
   Measured (B and A covering rolls on Kitayama, `--tough --invuln --sortie-ace`, 8 runs each): wing KIA 12 with
   the march, 8 with `--march-off` (noisy run to run): the surging wave is somewhat deadlier; the knobs are
   `surge_speed` / `surge_stop`.
6. **Home facing the way they fly**: the stuck bombing hold above was the cause (upright, the hull on its last
   bearing); a wingman in jump mode with nothing to shoot now also faces its direction of travel.
7. **The way home is flown and talked down** (`StorySortie._winddown_*`; the RTB beats' `winddown` cue and
   until, both sortie types): the lead flies home (`"land"`: there, the flight sets down rather than hover), the
   player with it; once nothing's within 1.2 km the outcome's steps go out when the air is quiet (clean / loss /
   withdraw): the SL's `st_sj_wd_0N_<outcome>`, a wingmate's (after a loss a generated pilot names the dead: pool
   `wd_named`, `to: name`), the generated pilots' banter for the moment (`PilotRadio.winddown_banter`), CP's
   grade line last (`MissionStatus.LINES`, moved here from the debrief); over after 30-45 s; **R** skips (the
   host). New takes: Zero wing `st_sj_wd_0{1,2,3}_{clean,loss,withdraw}`; pool `wd_clean`, `wd_named`, `wd_loss`,
   `wd_withdraw` (every active voice, Gemini QC). Log: `SORTIE t WINDDOWN ...`.
8. **The debrief stops the world** (`main.gd _stop_world`, any mission end): `Radio.close()` (nothing more goes on
   the air), `MissionHush` fades every world bus out with the picture, and 2.2 s later (the fade done) the
   simulation stops (`_stopped_tick`: the clock and the test hooks only). Per machine; the co-op debrief flow
   (Net results, back to base) is untouched. Log: `DEBRIEF t: ...`, `RADIO t closed: the debrief`.

## The sense audit (2026-10-11)
The Developer: *"run play tests of all the sortie missions to audit 'sense', e.g. do waypoints match what is
happening, are events triggering correctly and/or in sequence"*. Seeded autopilot runs of every LASERJAGD
variant, every grade and both zones (`--senselog`: every 5 s the beat, objective, waypoint and marker, the lead
and whether it closes on the waypoint, the player, BETA hunting, Laser-class alive, and props in a parked or
holding machine's footprint; `--sortie-dump` now lists the briefing as Kuze gives it). What didn't make sense:
- **WEAPONS FREE on the pad**: the AI SL's "objective within 2.5 km" test read the marker riding the lead (or the
  start's departure heading): free at take-off. Now on contact, or near a real objective (`WeaponsOrder._objective_marker`).
- **The arty beat**: waited for half the Laser-class to be recharging, up to 80 s parked 1 km off the surging wave,
  then the SL called "They're recharging! NOW!" with none recharging. An exact fix fires from the push, so the
  shells are burned before the beat begins; under AL clouds the shells aren't seen at all. Now the window is
  recharging **or blind under the chaff** (`StorySortie.window_state`), or the barrage spent (`Allies.shells_unchecked`);
  the SL's call only when a quarter are recharging. Found by eye, the fire mission waits for "Got them!" and is
  laid on the wave where it was found (it fell on the search area / sector middle, 0.6-2.7 km off).
- **Holds without a fight**: the hold / resupply / help waves came 2-4 km at 12-18 m/s and reached the line as the
  timer ran out; the help wave was never woken (its wake sat in a 0 s beat). They roll in from 1-1.3 km out when
  woken (an `advance` with `from`); the hold marker is where the SL holds (`front.hold`, not 1 km out in front of the
  trench); the engaged line's assault starts in front of the wire.
- **Radio order**: urgent story lines queue last-in-first-out, so the kill_done calls jumped and cut CP's "All
  Laser-class confirmed down!": chained now (`+`). A `+` cue holds every cue after it: world cues (the compromised
  exit's ambush wake, reveals) no longer sit behind lines. The help order's talk finishes before the fight's.
  Stock lines that contradicted the sortie are gone from it (`bombers_inbound` "thirty seconds out, climb",
  `bombing_done` "Return to base" + the player's RTB). The fire plan's timed lines expire (8 s; FD "shot" 20 s);
  Three's "They're shooting every shell down" only when the barrage drew beams; at the hunt's end the plan's and
  the nest support's pending calls are dropped; the support's CP call is the run-in one.
- **The late fix found by eye** goes to "LASER-CLASS LOCATED" (`find_late_found`, until `found_to`), not CP's
  "Second pass got an exact fix... sorry it's late".
- **The found beats** route to the go point 1.8 km short of the wave: found from 500 m, the SL turned and flew a
  kilometre away from the wave it had just marked. The lead's `"no_retreat"` holds it where it is when it's already
  nearer the beat's waypoint than its "to"; the found talk finishes first (`all_cues`), and the fire mission's CP
  call follows a story line on the air rather than cutting it.
- **The HUD key names the acting lead**: "FOLLOW TAKA-2" when 01 is down or empty (co-op with 01 left empty read
  FOLLOW HAYATE-1 all sortie). Host and client showed the same objective, marker and label in every beat of a
  co-op run (`tools/sortie_test.sh -m together` with `--senselog` on both: waypoints within 20 m).
- **The briefing**: EXIT resupply mutes the close's "No resupply. One tank, one load." (`"briefing_mute"`, a silent
  step) and says what PROPELLANT is. The coast's help order no longer names the Nakamura Line (`st_sj_cp_helpline_g`).
- **The drop** holds 75 s for the Laser-class (at 120 s the canisters came down as relief arrived); CP's "One more
  minute" a minute before. The wind-down's last line isn't cut by the debrief.
- Left as they are (judgement calls, reported): flavour lines dropped when a short beat ends (front crossings) or
  the radio is full of a death.
- **Fixed after the audit (the Developer approved three):**
  - **The coast's hold in forest** (the whole strip behind its trench is): the type's `"clearings"` (sortie.json, per
    zone; `SortieGen.compile` -> the mission's `"clearings"` -> `Terrain.apply_clearings` before the props, every
    machine alike) clear an irregular, lobed patch round the coast's hold point, the line's middle (the bomb /
    compromised exits hold there) and the reloading frame's stand (`Terrain.clear_blob`: the radius wanders with
    the angle, seeded, feathered over `edge` m so the trees thin out at the rim; a mission's old
    `[x0, z0, x1, z1, edge]` rectangles still work). `lj_probe.gd` makes them first (`trees r60` per place);
    `--senselog` says once per holding beat how many trees stand within 60 / 150 m of the hold (coast: 0 / 0).
  - **No guns, no canisters**: ARTILLERY none's pack says `"guns": false`; EXIT resupply's `"with": {"arty:none":
    {...}}` (`SortieGen.with_picks`: a pack's keys replaced when another stage rolled that variant) flies the
    convoy and frame alone: Kuze's own take `sj_b_resupply_conv` ("With the guns gone, the only supply is a
    convoy"), no canister area, PROPELLANT without canisters, no drop config / pack, the `supply_drop` cue
    stripped (`"strip_cues"`). `SortieGen._check_guns` (in `--sortie-validate`): with a no-guns pick, no drop and
    nothing briefed, shown or said mentions canisters or supply rounds.
  - **The hunt team**: when the guns hold the supply rounds for the hold wave's Laser-class (the drop's `"team"`),
    an AI SL (slot 01) keeps the line and sends the player and one wingman (an AI, 02 first; co-op: the
    highest-slot human not leading, then another human): "Four, Two, take those Laser-class, we'll hold here!"
    (`st_rs_01_team`, a PAIR call: `to: "pair"`, `Radio.pair`, two to-clips then the body; a generated SL's take
    is the pool's `sl_team`). The wingman's post rides the Laser-class (230 m short, on the line's side) and
    they're its targets first (`Wingman.hunt_nest`); the bays and the convoy escort leave it alone. The player's
    marker, objective and key are the Laser-class (`Story.set_detour`: a detour inside the beat: "TAKE DOWN THE
    LASER-CLASS - THE GUNS ARE HOLDING" / "WITH TAKA-2 - THE FLIGHT HOLDS THE LINE"; the test pilot goes for them
    before a bay). Dead (or the beat over, or the player down): the post back, the detour off, the SL's "Down on
    the line!". Clients get it as `rs` "team" (the pair for the call, their own detour). Logs: `RESUPPLY ... TEAM`
    (every 5 s: the pair's distances, the wingman's post and target), `RESUPPLY ... <group>'s Laser-class down by
    slot NN`. The line's guns often kill the hold's two Laser-class before the drop is due, so the guns seldom
    hold; `--rs-clear-hp=K` (tests) makes them K x tougher and nearly proof against the line's fire (not the
    pilots') to fly it.

## The endings: every one pays off with the bombing (2026-10-19)
The Developer: *"the whole point of the laser hunt is this risky sortie to kill the Laser-class so the BETA can be bombed.
Have the hard variants be 'bombers delayed / shot down, new ones en route', so you have to hold longer than planned"*; and
*"once the bombers arrive the ENTIRE valley north of the extraction point gets carpet-bombed, both on screen and over the radio"*.

**The payoff** (every EXIT variant, on time or late; `StorySortie.call_bombers` -> `Bombing.start_multi` + `start_carpet`):
the heavies on the wave's herds; then the stream of 13 bombers abreast comes from our side, over the line (`"toward"`:
in view 34 s before its first release, white contrails hanging behind it at altitude, DefenceFx puffs), and the carpet walks
**away** up the valley: the broad front's ranks and `"valley"` rows every 900 m (`wave_line.valley_gap`) from the extraction
point to the far side of the search sector (`SortieGen._wave_line`; Kitayama: 9 rows, ~126-141 bombs), each a flash, smoke
columns and a dust wall that hangs ~40 s (the horizon goes brown), the BETA under it vaporised; the end sweep takes the wave's
groups, a pack's `"carpet_sweep"` (the long holds' waves on the line) and **every formation beyond the extraction point**, bar
what's fighting a pilot (SPARE_R). Pooled and laid at the call (DefenceFx: no per-frame cost); the dearest blast's sweep 0.45-0.75
ms, the end sweep 0.5-3.6 ms (`--prof`, headless). **Danger close** (hard, never a power fantasy): a carpet bomb within 300 m of
a TSF under 150 m kills it (as before); beyond the extraction point (`wave_line.safe`) a blast within 560 m tears at the torso,
arms, legs and jump units (each machine its own pilot; the host its AI wing); CP's `st_sj_cp_danger` ("You're still north of the
extraction point! Danger close!") 28 s before the carpet and again as it lands, and the HUD box's line. The radio (story queue:
never over an order or CP; stale after 12 s): the exit beat's CP call and the SL's, the strike lead's check-in
`st_sj_bl_checkin` ("The sky's clear, thanks to you!"), CP clearing the run `st_sj_cp_cleared` ("Everything north of the
extraction point, burn it!"), the strike lead's `st_sj_bl_away` (the heavies' release: the stock CP "Bombs away" is off in a
sortie), the line's `st_sj_ln_valley` (the carpet's first rows: the inset), `st_sj_bl_hits` (done), then CP's payoff, the SL's
"nobody died in vain", Two's `st_sj_02_bled` ("That's what we bled for"), Three's. The debrief's note: THE BOMBERS CARPETED THE
FRONT: n BETA DESTROYED (the first package lost: says so); CP's grade line in the wind-down `st_sj_cp_grade_victory_bomb` /
`_pyrrhic_bomb`; the after-action's note says the bombers came when the objective was done.

**The variants** (beats; times from the beat's start):
- `bomb` (on time): `exit_bomb` the bombers (75 s), the withdrawal on the deck via the safe line and the extraction point to the
  line (110 m/s), CP / SL / check-in / clearance -> `exit_bomb_after` the payoff.
- `delayed`: `exit_dl` (CP `st_sj_cp_late` "Three more minutes!", the line, the SL, Three) back to the hold -> `exit_dl_hold`
  (180 s; three waves' worth of BETA from 1-1.4 km out; the corps guns on each wave, `line_guns`, FD `st_sj_fd_line`) -> at 40 s
  left a seeded even chance (`until "slip"`, `--bomb-slip=yes|no`) -> `exit_dl_slip` (CP "Two more minutes!", Three, a third wave,
  120 s) -> `exit_dl_final` (the bombers, 40 s; check-in, clearance, the line takes cover) -> `exit_dl_after`; dry: `exit_dl_recall`
  (R; the bombers still come).
- `shotdown`: `exit_sd` withdraw as on time; the package inbound (the HUD's countdown) and 48 s in, LOST_SHORT 2.6 km short of the
  wave, beams from deep in their rear (`role:nest.deep`, 7.5 km past the nest) find the three bombers in turn (the strike lead's
  scream `st_sj_bl_hit`, an inset, each burning and falling ~15 s to a huge fireball; STRIKE PACKAGE LOST) -> `exit_sd_down` (CP
  "the bombers are down!", Three "they're falling", the line, CP "New package, four minutes! A supply convoy is on its way!", the
  SL) -> `exit_sd_hold` (210 s, the convoy and reloading frame, three waves, the guns) -> `exit_sd_final` -> `exit_sd_after`.
- `straggler`: as `shotdown`, but the shooter is a group of four Laser-class at another site (`role:nest.straggler`) that was
  never there for anyone (a `"lurk"` formation: asleep and out of `Swarm.lasers` (no ceiling, no sight lines, not counted)
  until it fires: `Swarm.unlurk`, on every machine); then it's confirmed and shapes the ceiling -> `exit_st_order` (CP: "A group
  we never knew was there! Find it and kill it!", the SL turns the flight back in, low) -> `exit_st_kill` (the ring, every one
  dead) -> `exit_st_clear` (CP: "second package cleared in, eighty seconds! Get south of the extraction point!": withdraw before
  the carpet walks up the valley behind you) -> the payoff.
- `resupply`: the long delay (Kuze briefs it: `sj_b_resupply_late` / `_conv_late`), CP `st_sj_cp_rs_late`, the hold 210 s with
  the convoy and canisters as built -> `exit_rs_final` -> the payoff. Its first wave's two Laser-class living, the heavies come but
  no carpet (it needs every Laser-class down).

Engine: `Bombing.start_lost` (the lost package: from the seed and the clock, the cue `bombers_lost` runs on every machine), HUD
BOMBERS INBOUND / STRIKE PACKAGE LOST, StorySortie cues `bombers_lost`, `unlurk`, `line_guns` (the corps battery on a wave
coming at the line, re-laid every 10 s, check fire inside 450 m of the hold or the flight; stripped with ARTILLERY none, as
`say:st_sj_fd_line`: a `strip_cues` entry may name one cue's argument), untils `package_lost`, `slip`; a pack's
`carpet_sweep`; roles `nest.straggler`, `nest.straggler_away`, `nest.deep`, `{straggler_name}`. NET_PROTOCOL 54 (the roll's new
picks). Debug: `--bomb-run` (straight to the exit's bombing beat, the Laser-class down, the bombers 30 s out), debug scenes
LASERJAGD: THE BOMBING RUN (THE PAYOFF) / THE BOMBERS SHOT DOWN / HOLD THE LINE (BOMBERS DELAYED). Voices: `st_sj_*` new lines,
the strike lead BL (Army (Shimura), out of the pool), recorded v3 stability 0 (the grade lines 0.5).

## The flow fixes (the Developer's playtests 2026-10-24 / 25)
Shared code only (the director, the movement layer, the Laser-class), never one module's copy:
- **The objective already down** (2026-10-25 #3, "laser class are dead but still a waypoint here"): the objective group's
  Laser-class all dead before the kill stage (the push's fight, an exact fix's barrage) -> straight on to the kill's own way
  out (the beat after the one waiting on `lasers_dead`: `kill_done`). `StorySortie.objective_gone`, checked first in
  `Story._next` from the front, push, find and arty stages (host). Test flag `--nest-dead-at=<s>`; QA `lj_nest_dead_early`.
- **The flight's pace** (2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN"): the root cause was the kill beat's `ring` lead: its
  `speed` (32 m/s, the ring's shuffle) was the whole run in from ~1 km out, after `arty_none` had already cut the flight to 60
  m/s and stopped it 1 km short. A ring now closes at the transit pace at NOE (`FlightNav.ring_speed`: `RING_CLOSE_V` 120 m/s,
  braking at `STOP_A` to the ring's pace by `RING_SLOW_R`, onto the legs inside `RING_NOE_R`); `arty_none` runs in at 120.
  Whenever the lead is slower than her leg's pace there's a reason, shown under FORMATION LOCKED (`LEAD: HOLDING OFF THE HERD`,
  `EASING IN: THE LEG ENDS HERE`, `HOLDING SHORT OF THE TARGET`, `ORDERS COMING IN`, `WAITING FOR YOU TO CATCH UP`, `ON THE
  LEGS: INTO THE FIGHT`, `HOLDING POSITION`...: `Story._lead_why`, `hud.lead_pace`; a `STORY t lead pace:` line each change).
  `FlightNav.Audit.pace`: LEAD PACE AUDIT PASS / FAIL at the end (the lead under 50 m/s over 500 m from her point with no
  reason for over 6 s); QA `lj_lead_pace`. (The HUD reason is the host's / solo: a client's lock has none.)
- **The bombers' hold, paced** (2026-10-24 #6 "nothing's happening, we cleared the wave", #7 "burn what, everything's dead"):
  on an EXIT hold waiting for the bombers, `StorySortie._hold_pace_tick` never lets the line sit quiet: after `HP_QUIET` (8 s)
  with nothing coming (no formation of 15+ in its mass rolling at the hold or within 1.5 km, no fight within 700 m) the beat's
  next wave is brought on now (its `wake` / `advance` / `line_guns` cues run at once: `Story.cue_done`; their radio keeps its
  own time on every machine; Three calls it, `st_sj_03_more`), and with no wave left in the beat the next one forms in the
  distance: the nearest awake formation still standing within 9 km (the valley's own first) rolls at the line from 2.6 km
  out. The streams halt when the bombers are called (where the bombs fall). `--hold-pace-log`: HOLDPACE lines, HOLDPACE DEAD
  AIR PASS / FAIL (the longest quiet stretch); QA `lj_hold_pace`. No new network messages (the herds travel as ever; the
  call reaches clients through the existing `say` event).
- **The woods are cover** (2026-10-24 #1, "the laser ceiling basically went to nothing despite there being tons of trees"):
  see `LaserNet` COVER: the sight-line trace reads the heightmap with the canopy on it (built once at load from the zone's
  standing trees, ~100-140 ms; the same reads per sample, measured equal). The ceiling is per Laser-class (a far nest
  clustered), the lowest wins; BETA bodies are not in it (they move: the old BETA_WALL creased the field) but a Laser-class
  never fires through its own kind (`masked_line`, per shot: MASKED BY BETA, the slow beep). Near a group the firing
  envelope itself comes down (13 m over its eye at 100 m): there, as ever, only the ground hides you. QA `lj_cover`
  (COVERTEST: the ceiling lifted behind woods, the trace's cost both ways); `--cover=off` for a before / after.

## The artillery barrages, seen and heard again (2026-10-19)
The fire missions were rolled, called and fired (81-136 rounds a sortie) but hardly showed: (1) the Laser-class almost never
burned a shell: since the BETA masking rule (2026-10-10) the escort standing a few metres from a Laser-class counted as in the
beam's path (the 3 m margins round every body at its own eye height): 170 of 175 looks "masked", 2-6 beams a barrage. Shells now
use the `tight` check (a body masks only what truly passes through it): ~8 beams in a barrage's first 10 s, a real recharge
window. (2) A 155 mm shell or rocket landing used the tank shell's sound (far 700 m): 2-3 km off it was ~-28 dB: now ExplosionAudio
`"arty"` (ref 200 m, far 2.6 km, a rolling tail). (3) The impact gained a taller fireball and a hanging column of earth. (4) The
long holds bring the guns onto the waves coming at the line (`line_guns`). Logs: `--artylog` (ARTY: rounds landed, near you, in your
sight, burned; with `--interceptlog` why the Laser-class let shells by).

## Mission status (every mission)
`MissionStatus.grade(objective_done, lost, extracted, size)`:
VICTORY (done, no losses) · PYRRHIC VICTORY (done, n lost; NO SURVIVORS when nobody came back: still
completed) · FAILURE - WITHDRAWN (failed or aborted, n of N / all extracted) · TOTAL LOSS (failed,
nobody back). Lost = KIA (AI included); extracted = alive at the debrief (an ejected pilot alive was
picked up). Objective: a sortie's own (the nest dead); a story's `"status_objective"` (FIREFLIES:
false: TOTAL LOSS whatever ending) else its `success()`; an operation: every nest and no abort; the
demo sortie: the Laser-class dead. Shown on the debrief in its colour under the title (CP's line per
grade in a sortie), in MISSION WATCH's recent results, recorded on the pilot (`grades`, `last_grade`,
the Hall entry's `grade`), the base (`server.sortie_log`, last 40) and a story's record
(`last_grade`). **Unlocking story progress is unchanged**: a story's `success()` (played to an ending)
still unlocks what follows (FIREFLIES must, and Pilots.finish_prologue still fires). There is no reward
hook yet; the grade and the roll's `threat`/`tier` are recorded for one (cosmetic only, never
monetised).

## After-action: when you die, the rest of the sortie is resolved (2026-10-10)
The Developer: *"If you die in a sortie, the game can simulate or roll for an outcome, with KIA of other
teammates, or withdrawal"*. Before, the AI wing simply survived whatever state it was in.
`scripts/after_action.gd` (`AfterAction`), tuned in `data/after_action.json`.

- **When**: the LAST human pilot of a sortie dies (solo: you; co-op: while another human still flies, the
  sortie goes on for real: the host keeps running the beats with its own pilot dead, `Story.update`; the
  after-action comes when the last of them is gone, `main.gd _aa_check`). Also leaving while going down
  (ABANDON SORTIE): the roll is made and recorded without the sequence. **Never** a story mission with its
  own ending (FIREFLIES, the Minamida Line: `AfterAction.applies`), the simulator or a premade pilot's
  prologue. Only sorties: a modular sortie, an operation, the demo sortie.
- **The snapshot** (`AfterAction.snapshot`, the moment of death): the stage (how deep: `stage_depth`), per
  living AI wingman its hull (mean part health), jump units lost, downed / pinned, Tank-class on the hull,
  out of the machine, an armed self-destruct, propellant against the run back to the line (`points.line`:
  the zone's `front.c`, added by the compile), rounds, BETA within 350 m, inside a formation, Destroyers
  near, the km past the line; the objective's Laser-class left of the total, the threat tier, the pilot's
  sorties (Zero wing count as veterans), whether slot 01 lives.
- **The roll** (`AfterAction.resolve(snap, seed)`, pure): the flight's call first: break off, or (rare:
  `press.chance` per stage x the share of Laser-class already dead x the wing's size; never with someone at
  bingo) press on. Then each wingman, the most exposed first: risk = base + depth + km past the line + hull
  + jump units + downed / pinned + clingers + ejected (x depth) + fuel shortfall + rounds + BETA density +
  inside a formation + Destroyers + Laser-class alive (x depth) + tier - experience + `cascade` per loss
  already rolled (+ `alone` for the last one, + `leaderless` without slot 01) (+ `press.risk` pressing),
  clamped 3-97 %. A KIA gets a cause weighted by what was round them (LASER STRIKE, OVERRUN, BREACHED,
  DESTROYER-CLASS, OUT OF PROPELLANT, JUMP UNIT LOST, SELF-DESTRUCT; out of the machine: EATEN ALIVE) and,
  60 % of the time, their own scream on the radio (else CP calls them and gets nothing). Pressing on, the
  objective falls if anyone's left and a roll under (0.1 + 0.15 x survivors) x (share dead)^1.5 (max 75 %).
  **The fairer roll** (the `fair` block, the Developer 2026-12-16: "fairer roll with chance for kills"; your flight only,
  Flight 2 keeps the old odds): the summed risk x `scale`, its own `cascade` and `max`, and the pilot's CLASS off it
  (`class`: ROOKIE nothing .. KENSEI -20 points); an armed self-destruct keeps the old maximum. Each wingman's last stand
  (`_last_stand`) also rolls kills, rounds and hits by class, BETA near and rounds left, less if downed or killed; only a
  LASER STRIKE, OUT OF PROPELLANT or JUMP UNIT LOST death can come with rounds left and nothing killed. They go on the debrief row and the
  pilot's record. The kills have their own draws: tuning them never changes who lives. No `fair` block: the old odds, no kills.
  The seed: the sortie's seed and the moment (`--aa-seed=` forces it). The wing is frozen out of the
  world's fight from then on (its fate is the roll's, not 30 more seconds of simulation on top).
- **The sequence** (after SIGNAL LOST and CP's call, ~6 s): an AFTER-ACTION datalink board over the black
  (`hud.aa`: each slot IN CONTACT / WITHDRAWING / PRESSING THE ATTACK / SIGNAL LOST - cause / EXTRACTED),
  and the radio: CP `st_sj_aa_cp_report` ("Taka, this is CP. Report! What's your status?!"), the acting
  lead's call (`st_sj_01_recall` / `st_sj_aa_0N_fallback`, CP's `st_sj_cp_ack_rtb`; or
  `st_sj_aa_0N_press` "Four does NOT die for nothing!"), each loss (their `lasered_ / panic_ / breached_ /
  sd_ / eaten_0N` scream, or CP's `st_sj_aa_cp_callN` "Taka-2, report... respond!" into silence; then
  `down_0N` for Zero wing by name, `st_sj_aa_cp_lostN` "Taka-3, ...signal lost." for a generated pilot),
  the objective's word if they pressed (`st_sj_cp_lasers_down` / `st_sj_cp_abort`), and the end:
  `st_sj_aa_cp_across` (survivors back across the line) or `st_sj_aa_cp_nobody`. Backspace skips to the debrief.
  Generated pilots say the wing lines in their own voice (`sl_gonow` / `sl_recall` categories).
- **The debrief**: each wingman's fate (KIA + cause; EXTRACTED), the grade from the resolution
  (`main.aa_objective` -> `_objective_done`; a modular sortie's `hunt_done` set when they finished it),
  the note "AFTER-ACTION: the flight broke off and withdrew; lost: 02 overrun". The KIA are real: the
  wingman dies (`PilotGen.on_died`, `Net.send_died`), so `PilotGen.finish_sortie` puts them on the Hall of
  Heroes, off the roster (recruits per the roster rules), Zero wing's record.
- **Multiplayer**: the host resolves and sends it (`Net.sortie_ev` "after_action", NET_PROTOCOL 16); every
  machine plays the sequence from it; the deaths travel as any death; the debrief rows are the host's.

### Tuning (data/after_action.json; `python tools/sortie/after_action.py`)
**Before the fairer roll** (2026-12-16; the same snapshots now lose about a third fewer: kill stage, 40 BETA near, all three
lost 69 % -> 25 % ROOKIE / 17 % VETERAN / 13 % ACE). Healthy Zero wing, no BETA within 350 m of them at the moment of death (the test autopilot's runs;
in play the wing is usually in contact, and every hit, clinger or empty tank pushes it up):

| died in | runs | 01 KIA | 02 KIA | 03 KIA | pressed on | objective completed | withdrew (some out) | nobody out | mean lost |
|---|---|---|---|---|---|---|---|---|---|
| start (early transit, our side) | 3 | 3% | 4% | 3% | 0% | 0% | 100% | 0% | 0.10 of 3 |
| push (2.7-3 km past the line) | 3 | 32% | 35% | 30% | 0% | 0% | 95% | 6% | 0.96 of 3 |
| kill (at the nest, 9-12 Laser-class left) | 3 | 62% | 44% | 60% | 19% | 1% | 62% | 37% | 1.50 of 3 |
| exit (after the kill)* | 3 | 46% | 22% | 49% | 10% | 0% | 67% | 33% | 1.10 of 3 |

(Each run's real snapshot re-rolled 400 times, the stage's 3 runs averaged; seeds 101/202/303. *One of
the three "exit" runs died for real in the kill stage first, with a wingman down and out of the machine:
97 % for those two, which pulls that row up; the two clean exit runs alone are ~20 % per wingman.)

## Multiplayer (NET_PROTOCOL 16; 17: the flight callsign; 18: the roll's DIFFICULTY grade)
The host runs the beats (`Story._next`) and sends each beat it enters (`Net.sortie_ev` "beat"); a
client enters it on arrival and runs only the radio / HUD / music cues (`StorySortie.cue_here`): the
host's world (BETA, wingmen, guns, bombers' seed, AL clouds) reaches it as before. Also "reveal",
"bombers", "al", "end", "prompt" (to a human SL); client -> host "supply" and "call". Humans park on
the start beside the AI (`Story.start_of(mission, slot)`).

## Voice
- `data/radio_lines_sortie.json` (`st_sj_*`, 101 lines): CP, the SL (`01`), `02` / `03`, the line's
  company commander (`LN`), the Hill 512 post (`PT`), the FARP (`FP`), the artillery net (`FD`).
  Free-form takes: `STABILITY=0.5 node tools/voice/lines.mjs --prefix st_sj_`; the calls (CP to all
  units, the SL to the player: callsign clips + bodies, any wing and slot): `node tools/voice/callsigns.mjs
  bodies --prefix st_sj_` (and `clips --wing TAKA --needed st_sj_`).
- Kuze's briefing: `data/briefing_lines.json` `sj_b_*` (speaker HQ): `node tools/voice/briefing.mjs <ids>`.
- Generated pilots: the SL / wing lines map to bark categories (`data/pilot_pool.json` "map"); new
  categories `sl_gonow, sl_search, sl_hold, sl_joker, sl_bingo, sl_winchester, sl_recall` (each with an
  `alt` fallback): `node tools/voice/pilotgen.mjs record --only lines --cats sl_... && ... bank`.

## Tests
- `python tools/sortie/after_action.py [--seeds 101,202,303] [--stages start,push,kill,exit] [--sweep 400]`:
  the after-action: the test pilot dies at each stage (`--aa-die-at=<stage>[:<s>]`), the real
  resolution, the same snapshot re-rolled `--aa-sweep=N` times (the table above), the sequence to the
  debrief, back to base and the records checked (`--aa-test`: AA RECORDS PASS / FAIL: the debrief's rows,
  the hall, the roster, the sortie log's grade); then Story Mission 2 and FIREFLIES with a death in them
  (no after-action, their own debrief).
- `--sortie-validate` (main.tscn, `--mission=hunt_laser`): every combination compiled and checked
  (`SortieGen.check`: links, groups, placeholders, every stage reached, the debrief reached, the abort
  path, entry / exit modes). Prints `SORTIE VALIDATE PASS: 6480 combinations ...` (both zones; every radio and briefing line id checked to exist, no place name left unfilled).
  Then every DIFFICULTY grade's own space (its allowed variants and stand-ins, each nest size it rolls, its
  BETA knobs) compiled at that grade and checked (the nest's Laser-class = 4 x the groups rolled, the name
  and `sortie_tier` carry it), and its threat band shown reachable: `SORTIE VALIDATE TIER C: 8
  combinations, 0 bad, threat 7..11 (8 inside the band), nest groups 2` (~3.5 min in all).
- `python tools/sortie/combos.py --tiers all [--jobs 3]`: each grade's covering set (every variant the
  grade allows, on each zone: 24 runs), flown at that grade (`--sortie-grade=G`), the same PASS rule plus
  `grade G` on the SORTIE run line and `[G TIER]` on MISSION STATUS. `--survive N`: N rolled sorties per
  grade flown for real (no `--invuln`/`--tough`/`--sortie-ace`): `SURVIVE G TIER: player alive a/N,
  objective done b/N, wingmen KIA ...` (the autopilot is no ace: read it as relative, not absolute).
- The board test (`res://lounge.tscn -- --lounge-test-board=<dir>`): `GRADE TEST` lines (D greyed with its
  tooltip, B default, D refused, C picked and primed with the roll and the name carrying it, read-only
  while primed, S primed with 16 Laser-class).
- `python tools/sortie/combos.py [--jobs 3]`: flies a covering set (every variant, and every pair of
  variants of adjacent stages: 21 runs per zone, 42) plus the withdrawals (bingo before the nest, dry on the push,
  dry on the line) with `--auto=story --tough --invuln --sortie-ace` (the test pilot can't die: a crash on the ridge post's slope or a beam at the nest would end the chain test early; those deaths are real in play).
- Flags: `--sortie-roll=start:pad,front:hit,...` (force; the rest rolled), `--sortie-seed=n`,
  `--sortie-grade=C|B|A|S` (the DIFFICULTY; `--sortie-tier=hard|harder|brutal`: the first grade on that tier word), `--sortie-dump` (the compiled chain), `--sortie-ace` (tests: a
  Laser-class near the player dies every 3 s in the kill stage), `--sortie-bingo-at=<s>`,
  `--sortie-dry-at=<stage>[:<s>]`, `--interceptlog` (every shell burned: INTERCEPT lines).
- Debug scenes (SETTINGS > DEBUG SCENES): LASERJAGD: THE LINE UNDER ATTACK, NO SATELLITE FIX, THE
  BARRAGE AND THE WINDOW, THE NEST, HOLD THE LINE (`"story": {"mission": "hunt_laser", "roll": ...}`).

## Adding a sortie type
1. `data/sorties/<type>/sortie.json` (stages, tiers, min_threat, base story / mission, briefing
   open / close) and one pack per variant. Beat ids unique across the type (prefix them with the stage).
2. A template mission JSON with `"sortie": "<type>"`.
3. Roles it needs in the zone's role table.
4. Its lines in a lines file (st_ prefix), its objective (`"objective"`), and `--sortie-validate`.

Engine features a type can use (all generic, added for REFUGEE EXTRACTION):
- `"needs"`: `chaff_allowed`, `evac:<kind>` (the zone has that kind of town), `town:<place>` (the
  rolled town has that place, e.g. `town:axes.sea`, `town:port`); `"else"` flies otherwise.
- A pack with `"town": "<kind>"` picks the town: `role:town.<path>` reads the zone role table's
  `"evac".<kind>`; labels `{town_name}`, `{town_name_ja}`, `{axis_<name>}`; the town's `"lines"`
  are per-town takes of generic lines (aliases).
- `"merge": {"<tag>": [cues]}` in a pack, `"merge": "<tag>"` on a beat: a stage with no beats of
  its own (SUPPORT) puts its cues into other stages' beats, in time order.
- `"tier_knobs"` per tier: `beta_k` scales every formation's count (the compile); the rest go to the
  mission (`sortie_knobs`, and the evac block's `knobs`). `"allowed_tiers"` lists what a type offers.
- `"abort_stages"`: the stages in which bingo / winchester aborts the sortie (default LASERJAGD's).
- `"prop_start"` (a pack): the flight's tanks at the start (already flying a while).
- `"intro"` (a start pack): the mission-start intro every human plays locally (scripts/embark.gd,
  main.gd `_want_intro`): `"board"` (at base: the lift ride up, boarding, the boot, ~10.5 s) or
  `"boot"` (in the field: the start-up only, the head down at the pods and the hands on the
  switches, ~4 s). Skippable after 1 s (Space / G); off in autopilot tests unless `--embark`.
- `"service"` (a start pack): the ground crew round the flight at the start (scripts/pad_service.gd):
  `{"kind": "pad"}` bowsers hosed to the TSFs and ammunition trucks; `"farp"` / `"post"` a reloading
  frame round each TSF, a bowser feeding it, an ammunition truck; `"none"` nothing round the flight;
  `"waiting": "role:..."` a row of bowsers parked waiting there. They pull away and park as the
  local intro ends. Cosmetic and local (not Allies units).
- An `"evac"` block (the type's, deep-merged with the packs'): handed to scripts/evac.gd.

## REFUGEE EXTRACTION (built 2026-10-10)

The Developer: *"Refugee extraction: hold off advancing BETA whilst a town evacuates ... fun,
enjoyable and CINEMATIC."* `data/missions/refugee_evac.json` (`"sortie": "refugee"`, both zones),
`data/sorties/refugee/` written by `tools/sortie/gen_refugee.py` (edit that, re-run it), the towns
by `tools/sortie/gen_refugee_towns.py` (the zone role tables' `"evac"` block; check the ground with
`tools/sortie/evac_probe.gd`), the lines by `tools/sortie/gen_refugee_lines.py`.

| Stage | Variants (threat) | Briefed? |
|---|---|---|
| START | `pad` the airfield, the long run (2) · `farp` short (1) · `station` already over the town, tanks at 82 % (0) | yes |
| TOWN | `large` Nakamura, 1,800 (2) · `small` Kamiyama (the line breaking north of it), 1,000 (1) · `port` Minato, 2,400, **by sea**: ship after ship from the quay, no buses (3; coast only, else `large`). On the coast (`"evac_by": "sea"`) every roll is Minato: large / small need `evac_road` (else `port`); Hamamachi and Nishihama stay in the table, unrolled | yes |
| THREAT | `one` waves down the main axis, then the tide, a Destroyer-class charge for the road (1) · `two` main + flank, the flank's second wave goes for the road (3) · `sea` briefed as one; a wave walks in along the seabed behind the town (3; coast only, else `two`) | one / two yes; the sea is a surprise |
| SUPPORT | `both` armour on the outskirts + a 155 mm battery (0) · `army` (1) · `guns` (2) · `none` (3); no beats: its cues merge into the hold beats (`hold`, `hold2`) | yes |
| COMPLICATION | `none` (0) · `breakdown` a full convoy stalls on the road; repairs only while nothing's on it (2; by road, else `trapped`) · `bridge` a Destroyer-class charge takes the bridge, the convoys detour (2; by road, else `grapplers`) · `lasers` five Laser-class on the high ground (3) · `trapped` a street cut off; freed when it's clear 5 s (2) · `grapplers` a pack in the streets, going for the square (3) | **no** (in flight) |
| EXIT | `last` everyone left on the last convoy; escort it out (2; by road, else `ships`) · `ships` hold Minato's quay until the last ships cast off (2; port only, else `last`) · `fallback` hold until the last convoys go, then fall back: whoever's left stays (1; by road, else `ships`) | yes |
| RTB | `home`; `rtb_abort` = the town abandoned (bingo / dry with the truck gone / ordered out); `rtb_lost` = every convoy lost | - |

DIFFICULTY grades (the board's row, `"grades"` in sortie.json as LASERJAGD's): all five offered,
default B. **D** (hard; threat 2-8) the gentle one: station / FARP, the small town mostly, one axis,
army + guns, little going wrong, BETA x0.65, civilians x0.85, time x0.9. **C** (hard; 4-10) support
likely, one axis mostly, x0.85. **B** (harder; 7-13) anything, x1.0. **A** (brutal; 10-16) the big
towns, two axes / the sea, little help, Laser-class / Grappler-class, x1.2, civilians x1.1, time
x1.08. **S** (brutal; 12+) no help, the worst of everything, x1.45 (speed x1.05), civilians x1.2, time
x1.15. A grade's `"evac"` knobs (civ_k, time_k) reach scripts/evac.gd. 2,088 distinct combinations
over both zones; per grade D 96, C 792, B 2,088, A 1,305, S 112 (`--sortie-validate`, all clean).
The after-action (the last human down): the objective is the people still to go; the flight breaking
off abandons the town, pressing on and holding it sees 45-80 % of them out (seeded).

### The evacuation (scripts/evac.gd)
- **Every civilian counted**: in town -> (crowds walking to the muster) -> waiting -> on the road
  (aboard a convoy) -> out (past the exit, behind the line); or killed; or left behind (the evac
  closed or abandoned with them still there). HUD: the EVACUATION panel (OUT n / N, the bar, NEXT
  CONVOY, the alert under it); the debrief's civilians ledger (Hud.debrief_evac).
- **Crowds** (scripts/evac_crowd.gd): clumps of 40-120 released from the districts over ~72 % of the
  evacuation's length, walking to the muster; each figure stands for k people (k = total / 760); one
  MultiMesh (1,400 figures max, ~80 triangles, limbs swung in the vertex shader, clothes from a
  palette); the dead fall and stay (dark, face down). Each clump and the waiting crowd is a target in
  Allies' registry (`exposed` when BETA are near): a hit kills people (a Soldier-class bite 1, a
  Grappler-class claw 6, a Destroyer-class trample 20; clinging Tank-class one a second). A crowd
  runs from BETA within 150 m; a square under attack scatters 30 % into the streets (they come back).
- **Convoys**: 2 buses + an army truck each (Allies vehicles: the new `bus`, 60 seats; `truck` 40),
  queued in rows on the road out (EvacPaths, below); each leaves on its time (spread over the evac's length) with
  whoever's waiting (full enough, or 25 s late with anyone), drives the route at 15 m/s to the exit
  (the last at 16), parks and is retired from the registry (the BETA stop hunting it). A vehicle
  destroyed: everyone aboard is killed (a datalink inset on the first of a convoy, the driver's
  scream, the coordinator, the wing; the music drops away for a breath). The last convoy (or every
  convoy still parked) takes everyone left, standing room only.
- **Ships** (Minato): three at the quay; `evac_ships` loads whoever's on the quay (up to 420 each),
  the horn, they sail the bay out; counted out ~700 m off.
- **Sectors**: each axis' edge of town, the square and the road, once a second: BETA within 230 m =
  BREAKING (EVAC CONTROL calls the side, the SL rallies the flight, the HUD flashes it; the streets
  there start to burn); `evac_hot` (a beat's waypoint) follows the worst. `spot_road`: the first
  Destroyer-class within 520 m of the road is called (DESTROYER-CLASS CHARGE - THE ROAD).
- **The ammunition truck** ~650 m down the road out: land beside it, stand still 5 s, rearmed (45 s apart); AI
  wingmen under 35 % top up within 1.2 km when nothing's at it. While it lives, running dry is not a
  recall (StorySortie._dry); its loss is called.
- **Cinematic, never a cutscene**: the town's siren and the crowd's noise (3D, at the muster), smoke
  columns where they come from, the arrival flown slow over the square with an EVAC CONTROL datalink
  inset, music (NDIV-Battle3 for the hold, running_out_of_time_2 for the climax, swelling), insets on
  the key moments (scripts/event_cam.gd: the death cams' style, one at a time, never over a death cam).
- Cues: `evac_start`, `evac_cam`, `evac_alerts`, `evac_breakdown`, `evac_bridge`, `evac_trapped`,
  `evac_last` [`ships`], `evac_ships`, `evac_follow` (the lead escorts the last convoy), `evac_close`,
  `evac_abandon`, `spot_road`, `evac_verdict[_bd|_tr|_last|_ships]`. Untils: `evac_released`,
  `evac_t`, `convoy_rolling`, `convoy_out`, `ships_out`, `trapped_done`, `breakdown_done`,
  `town_empty`.
- **Objective** (`"kind": "evac", "min_saved": 0.6`): the evac run to its end with the flight still
  there (not withdrawn, not abandoned). VICTORY: 60 % out and nobody lost; PYRRHIC VICTORY: anyone lost,
  or under 60 % out ("PYRRHIC VICTORY - 48% SAVED", MissionStatus.grade's `short`); FAILURE -
  WITHDRAWN / TOTAL LOSS only for a withdrawal or the after-action breaking off.
- **Facts for other systems** (the generated pilots' banter, records): `Game.sortie_live` (once a
  second: town, total, saved, dead, left, road, waiting, in_town, clock, last_convoy, ships,
  abandoned, complete, picks, the current alert) and `Game.sortie_outcome` at the debrief (the
  ledger, convoys out / lost, the last convoy's fate, the ships, abandoned, the picks, the zone).
- **Multiplayer**: the host runs it; clients get Net.sortie_ev `evac` once a second (the counts, the
  crowds, the ships, the waypoints) and `evac_fx` (lines, alerts, insets, the ships); vehicles are
  Allies'. Each machine rearms its own pilot at the truck. NET_PROTOCOL 19 (20: the debrief's faces).

### The polish pass (2026-10-10): streets, the truck, the faces, the run out, balance
**The town's real ground** (scripts/evac_paths.gd `EvacPaths`, built at the evacuation's setup, ~0.2-0.4 s,
the same on every machine): every building's turned footprint, fences, trees, poles and a port's
cranes / tanks, the water, and the streets (Props now records its lanes; the main road; the builder's
roads) rasterised onto two AStarGrid2D grids over the town (3 m cells; WALK keeps 2.5 m off walls,
DRIVE 3.6 m; streets cost 1, open ground 1.7 on foot / 3 for a bus); paths are string-pulled, and a
crowd on a street keeps to it. `EvacPaths.plan` lays the evacuation out: the square (the nearest point
with 13 m open all round the authored muster), the roads out (driven round the buildings inside the
grid, along the zone's road polylines outside it, stepping round any tree or farm building in the
way), the convoy queue (a row per convoy across the road OUT from the lot: the first away furthest
down it, the last at the lot; each spot on clear ground; a convoy leaves from where it's queued), the
districts (the street in front of the homes nearest each authored district) and the truck's spot.
Crowds walk A* paths, re-plan after running from BETA, and walk as a column down the street
(`EvacCrowd.COLUMN_W` 3.2 m either side). Check: `godot --headless --path . -s
tools/sortie/evac_layout.gd -- --out=<dir> [--old]` draws every town (footprints dark red, trees
green, streets tan; roads out cyan / orange, crowd walks magenta, the queue yellow, the square white)
and checks every path (EVAC LAYOUT PASS). Before (`--old`, the authored straight lines): Nakamura 13 of
33 queued vehicles in buildings, 76 m of crowd lines through them; Minato 288 m; Hamamachi 187 m and 4
vehicles; Nishihama 63 m of road. After: 0 (a few metres of road edge-clipping a tree, out of town).
`--evaccam=crowd` (tests): a low orbit over a crowd walking in.

### Playtest fixes (2026-10-11): the roads, the convoy defence, the flight home, the music
- **The roads out keep to the roads.** "They were going through the forest, not on a road": outside the
  town's grid a leg was straight unless both its ends lay within 45 m of one road, and the coast's
  routes were authored across country. Now each leg outside the grid is `EvacPaths.country`: an A* over
  the zone map's cells (~31 m) weighted road / lane 1, open ground 7, forest +60 x its density, a ford
  90, deep water impassable; its road points are laid back onto the road's own line (corners kept).
  The alt route (the bridge down) keeps BRIDGE_AVOID 160 m off the bridge: a short field detour round
  it and back onto the road. The coast towns' routes, exits, bridges and breakdowns were re-placed on
  the coast road / the main road (tools/sortie/gen_refugee_towns.py; Nishihama's lot moved to the
  town's north edge, by the coast road). Check: `tools/sortie/evac_roads.gd` (EVAC ROADS: % of each
  route on roads, % off-road in forest; main >= 80 %, alt >= 60 %, forest <= 2 %). The rest of a main
  route is the coast towns' streets-to-road link over open fields (no road there on the map).
- **The convoy under attack** (evac.gd `_defend_tick`, Story.set_detour): while the flight holds the
  town, a convoy on the road with BETA within 280 m of a vehicle (within 3.5 km of the lead): EVAC
  CONTROL "BETA on the road!", the SL "cover both sides of the convoy!", the objective PROTECT THE
  CONVOY with the marker on its lead vehicle, the lead in at NOE and fighting over it; clear for 10 s
  (the driver: "road's clear!"), out, lost, or 120 s: back to the town's post. A town quiet 45 s with a
  convoy on the road: the flight sweeps the road with it (COVER THE CONVOYS ON THE ROAD) until there's
  contact at the town. The breakdown point is the main route's nearest point. NET_PROTOCOL 33 (the
  evac state's "df"; 33 after the merges).
- **The second element** (evac.gd `_element_tick` / `_element_move`, 2026-10-22; the Developer: "the squad
  needs to be a lot more aggressive and reactive"): while the flight holds the town, Two and Three (AI, both
  flying, the SL not one of them) fly on a point of their own (`Evac.el_lead`, handed out by `Story.leader_for`;
  their usual HOLD / ENGAGE fight round it) and take jobs the SL's element (her and the player) isn't on, once a
  second by priority: COVER (one of them down / pinned / swarmed: at once), CUT (BETA within 700 m of a convoy,
  the square's crowd, a crowd walking in, or a way into the town 550 m+ from the SL: in at NOE to 140 m out from
  the people; 12 s committed before a worse one; 18+ BETA on their point: back onto the people), PUSH (a
  broken-off BETA out from the post, 550 m+ from the SL, out of the mass), FLANK (the SL in contact: 240 m out to
  her town side, raking them), TOWN (the SL off on a detour: her post), SCREEN (the town quiet: out with the
  nearest convoy), WITH. The Laser-class's open ground at their point: back on the SL at once. Orders go by ORDER
  PACE: the spotter's contact call, the SL's order (`st_rf_01_split`, `st_rf_01_pair_road` / `_square` /
  `_town`), Two's "On it! Three, with me!" (`st_rf_02_on_it`), then the beat and the stagger; back on the SL,
  Two's `st_rf_02_rejoin`. The SL's convoy detour leaves a convoy they're on to them (one she's gone for before
  they got there is hers: they hold her post). One of the two dead or out
  of the machine: the pair is done for the sortie. Host only, nothing on the wire. `--wingel=off`: the old single
  flight. Logs: EVAC ELEMENT; `--eltrace` + `tools/sortie/el_map.py`: top-down maps of the moments
  (deliverables/refugee_aggression/). The A/B (12 seeded autopilot runs each, `--wingel=off` vs on): the AI wing's
  kills 295 -> 471 a run (the player's 141 -> 125; 125-156 over three runs of the set), any of it shooting 32 % -> 53 %
  of the town's defence, BETA near and none of it shooting 59 % -> 29 %, the furthest wingman off the SL 100 -> 275 m
  (median), 4.8 intercepts and 3.9 flanks a run, the wing's calls 3.0 -> 4.0 a minute; the cost: wingmen KIA 0.08 ->
  0.42 a run (3 runs of 12 lost someone; 0.4-0.6 over the three); the town the same (saved 62 % -> 60 %, VICTORY 5 of
  12 both): no BETA retune.
- **RTB - <home>**: ON STATION's home is the airfield pad (it was the town's exit: the flight was home
  already and stood about); `rtb.this` falls back to the pad's way for a start with none of its own;
  the objective names it ({home_name}); home and down, the wing parks beside the lead.
- **The music**: the climax (running_out_of_time_2) came in at +6 dB over a -2 dB hold, ~9 dB louder
  as mastered; now -1 dB, and a sortie's music trim is capped at Story.SORTIE_MUSIC_MAX (0 dB).

**The ammunition truck**: always on the minimap (`Hud.radar_marks`: a green crate; blinking and
named under 40 % of your rounds); low, a landing spot beside it (its own WaypointMarker); the first
time anyone in the flight is under 35 % (the host: the player, the AI wing, the humans' reports) the
SL says where it is (`st_rf_01_ammo`; CP's `st_rf_cp_ammo` when 01 isn't the Zero wing's AI).

**The debrief's faces**: each row carries the pilot's FACE (row[9]; NET_PROTOCOL 20); the dead drawn
as the Hall of Heroes now draws them (`PilotPortrait.draw_memorial`: dimmed, a black mourning ribbon
across the top corners). The civilians' ledger stays under the table.

**The last convoy's run** (`Evac._escort_tick`, by the share of its road behind it): from 10 %
BETA on the road ahead stop it (the flight's lead and the marker go ahead; 2.5 s clear and it goes;
22 s at most, then it pushes through slowly, and isn't stopped again for 15 s); 28 % a pack
(`last_ambush`) out of the fields onto the road 380 m ahead; 45 % evacuation control's halfway; 56 %
the lead bus stalls (14 s of repairs while nothing's within 90 m); from 68 % an open road (nothing
within 320 m) and they floor it (21 m/s); 86 % the line in sight (EV, CP). Grade knobs
`escort_ambush`, `escort_stall`. EVAC ... ESCORT log lines.

**The road home**: the RTB beat waits for the road to clear (`road_clear`, at most 120 s): people
still on the road at the debrief used to count as not saved (a fallback run: 54 % out with 320 on the
road, FAILURE).

**The post gives ground**: the lead's hold in front of the town can carry `"give": {"to", "standoff"}`
(Story): while a formation's mass is within 260 m, or its broken-off ones close, it slides back toward
the town centre (and creeps forward again when clear); before, the wing on its flanks was walked over
by the waves (one wingman swamped with 24 on the hull, 1.3 km from the player).

**Why the wing died, and the fixes** (30 rolled sorties, D-S, before): 17 of 19 wing losses in flight
and 15 of the autopilot's 19 deaths were Destroyer-class. A wingman's answer to a charge was a 26 m
hop, and the town's laser ceiling (the rear guard's Laser-class) caps it under the Destroyer's 17 m
back; the autopilot's laser warning pushed it down into the next one's path. Now a wingman jinks off
the charge's line flat out where the ceiling caps the hop (hops where the sky's open: a jink along a
line of them only meets the next), and the autopilot doesn't descend into a charge while the beam's
charge is young. The grades' Destroyer-class share and the rear guard went into the tuning below.

**Per-grade knobs** (`grades.<G>.beta` / `.evac`; SortieGen's new generic `beta.groups`:
{group: {count x, lasers n, mix}}, applied after `count` / `mix_cap`):

| grade | BETA x | Destroyer-class cap (waves) | the charges | rear guard Laser-class | buses' hp | escort ambush / stall |
|---|---|---|---|---|---|---|
| D | 0.65 | 1.5 % (Grappler 4 %) | x0.6, 25 % Destroyer | 0 | x1.6 | x0.6 / none |
| C | 0.8 | 2 % (Grappler 5 %) | x0.6, 32 % | 1 | x1.3 | x0.8 / yes |
| B | 1.0 | 3 % | x0.8 (45 %) | 3 | x1.0 | x1.0 / yes |
| A | 1.2 | as built (5 %) | as built | 3 | x0.9 | x1.3 / yes |
| S | 1.45 (pace x1.05) | as built | as built | 3 | x0.8 | x1.6 / yes |

**Measured** (`python tools/sortie/combos.py --type refugee --survive 6 [--survive-ace]`, the same 30
rolls before and after (the seeds come from the run names); `python tools/sortie/refugee_report.py <dir>`.
The test autopilot is no ace, above all against Destroyer-class charges: read the shape. "Wing KIA in
flight" = AI wingmen killed before the player died or the debrief; "+ after-action" = the wing's
losses rolled after the player's death. Before: the build as merged (ac1c2e4). "Objective done" here is
the old rule, 60 % out; under the new grading a completed evacuation short of it is a PYRRHIC VICTORY.)

| `--survive` | objective done before / after | civilians out before / after | wing KIA in flight before / after | + after-action before / after | the player died before / after |
|---|---|---|---|---|---|
| D | 4/6 / **6/6** | 69 % / **88 %** | 0.00 / 0.00 | 0.00 / 0.00 | 0/6 / 0/6 |
| C | 2/6 / **3/6** | 36 % / **55 %** | 0.33 / **0.00** | 0.00 / 0.50 | 3/6 / 2/6 |
| B | 0/6 / 0/6 | 16 % / 16 % | 0.67 / **0.50** | 0.83 / 1.17 | 5/6 / 6/6 |
| A | 0/6 / 0/6 | 8 % / 12 % | 1.00 / **0.50** | 1.17 / 0.50 | 6/6 / 5/6 |
| S | 0/6 / 0/6 | 6 % / 9 % | 1.00 / **0.50** | 0.00 / 0.17 | 5/6 / 6/6 |

| `--survive-ace` (the test pilot kept in rounds, the high ground's Laser-class killed) | objective before / after | civilians out before / after | wing KIA in flight before / after | + after-action before / after | the player died before / after |
|---|---|---|---|---|---|
| D | 3/6 / **5/6** | 54 % / **77 %** | 0.17 / 0.17 | 0.00 / 0.00 | 1/6 / 1/6 |
| C | 1/6 / **4/6** | 35 % / **69 %** | 0.17 / **0.00** | 0.17 / **0.00** | 2/6 / **0/6** |
| B | 1/6 / 0/6 | 31 % / 20 % | 0.67 / 1.50 | 0.67 / 0.00 | 3/6 / 3/6 |
| A | 0/6 / 0/6 | 11 % / 15 % | 0.83 / 0.17 | 1.17 / 1.00 | 6/6 / 4/6 |
| S | 0/6 / 0/6 | 6 % / 13 % | 1.00 / 0.50 | 0.00 / 0.67 | 5/6 / 5/6 |

Read: at **D** the flight comes home and the town gets out (every run a VICTORY, 75-100 % out). At **C**
every run where the test pilot lived was a VICTORY or near it (69-96 % out; one 42 %) with **no wing
losses in flight**: the C losses are the after-action's, after the autopilot was run down by a
charge. **B and up** stay about the autopilot dying to Destroyer-class charges (14 of 19 of its deaths;
3 more are the S pad start's transit lasered at 138 s, the same before), which decides those runs (the
wing is frozen to the after-action's roll). A human pilot who sidesteps a charge does far better than
these numbers. The wing's own losses in flight dropped at B-S with `--survive` (0.67-1.0 to 0.5 a
sortie); with `--survive-ace` B's rose (1.5: the pilot lives longer, the wing fights longer under the
rear guard's ceiling, where a jink is all it has). Not reached: B as "harder but survivable"
for the autopilot; a pilot who dies at B leaves a 16-20 % town.

### Minato's own grade knobs (2026-10-11)
The Developer's targets for Minato (the share saved, a competent flight): **B ~40 %, A ~20 % or less, S
brutal** (very low, pilots lost; a near-perfect run can still save a few). Minato's districts are 450-650 m
from the square on the quay (the other towns' 200-410 m) and its road out is ~4.7 km: four or five
minutes on foot through where the sea wave comes ashore, then five minutes on the road. Before, at every
grade the walkers mostly died, and a run's save sat on `waiting0` (the 22 % already at the square, out on
the first convoys before the waves): S saved as much as A.
- A TOWN pack's `"evac"` can carry `"grade_knobs": {"<grade>": {...}}`, laid over the grade's evac knobs
  (SortieGen.compile; tools/sortie/gen_refugee.py writes Minato's). New evac knobs (scripts/evac.gd):
  `waiting0` (the share at the square at the start; the town's own as before), `release_k` (the share of
  the evacuation's length the town empties over; 0.72) and `walk_k` (the crowds' pace; 1.0).
- Minato: **B** waiting0 0.22, release_k 0.65, walk_k 1.1 (they've been moving a while, they hurry);
  **A** waiting0 0.12, walk_k 1.1 (caught late); **S** waiting0 0.06 (caught in their homes: the first
  convoys go near empty and nearly everyone has to be got through the streets). Other towns, D and C: as
  they were. The pressure is the readable kind: crowds in the streets the flight can fight for.
- Measured (`--sortie-roll=zone:coast,town:port --invuln --tough`, the test pilot kept alive so the
  evacuation runs to its end, the wing real, its default VETERANs; 8 seeds a grade, the share of Minato
  saved, before / after): B 38.8 % / 40.6 %, A 26.1 % / 17.6 %, S 27.1 % / 6.6 %; C ~65 %, D ~68 %.
  An all-ACE wing (`--wing-class=ACE`, same seeds): A 17.3 % vs 14.1 %, S 11.9 % vs 6.6 % (one S run 24 %)
  and almost no losses; ROOKIEs lose ~1-2 of the wing a sortie at S. Seed to seed the spread is wide
  (B 22-58 %): the rolls (sea / one axis, support, the complication) decide more than the knobs.

### By sea on the coast (the Developer's 0.6.7 reports #6-#9, 2026-10-22)
*"The refugee mission by the coast is nonsensical, there is a bus exporting people, but also the
ship, so for this map I think they should just go by ship, and we get clearer markers to reflect
that."* The coast's role table says `"evac_by": "sea"` (tools/sortie/gen_refugee_towns.py), and
`SortieGen.needs_ok("evac_road")` keeps the road-only packs off it: the large / small towns (else
`port`: Hamamachi and Nishihama have no quay, so the coast always rolls Minato), `breakdown` (else
`trapped`), `bridge` (else `grapplers`, harder), `last` / `fallback` (else `ships`). Kitayama is
unchanged (buses, convoys, the last convoy).
- **Evac BY SEA** (`"by": "sea"` in the port's evac block; scripts/evac.gd `_sea_*`): no convoys, no
  buses. The crowds walk from the districts down to the quay (the muster: four or five minutes on
  foot); ship after ship lies alongside the harbour's three piers (ZoneProps._harbour's layout, bow
  in), takes them up its gangways (SEA_BOARD 1.6 people a second a ship; BETA within 95 m of the quay
  stop the boarding: BOARDING STOPPED, EV `st_rf_ev_gangway`), and sails full (or SEA_PART full on its
  time, nobody on the quay, another ship for its berth): it backs off its pier, turns for the sea and
  is OUT 300 m off (EV `st_rf_ev_ship_full` / `_ship_out`, SHIP n CASTING OFF on the panel); the next for that
  berth comes in from 850 m out (`st_rf_ev_ship_in`, SHIP n ALONGSIDE). EV calls the boarding 15 s in (`st_rf_ev_ships`). total / 420 + 2 sailings. The last call (`evac_last` "ships"): faster
  boarding, standing room (x1.25), no early sailing; `evac_ships` casts the last ships off, a ship
  still coming in within 250 m takes what it can for 15 s and goes too; one further out turns back. The ammunition truck stands by the lot.
- **Markers** (reports #7 / #9): every evacuation place named, cyan (friendly; the waypoint amber, the
  BETA red), from Evac._marks_tick (Hud.line_marks / radar_lines tagged "evac"): THE QUAY - EVAC POINT
  (a bracket in the world, the minimap, the tactical map), the way down to it (an arrow), the ships
  alongside / coming in with their loads (tactical map), the way out to sea; by road THE SQUARE -
  WAITING FOR THE BUSES (world), THE LOT - THE BUSES, EXIT - SAFE BEHIND THE LINE and the road out. The
  waypoint's diamond, its edge arrow and its minimap dot carry its name. The EVACUATION panel by sea:
  NEXT SHIP IN, ABOARD / ON THE QUAY, and under it the ships' loading line (LOADING: SHIP 4 212/420 ...).
- **Words**: the type's `evac_names` by road, Minato's own `names` by sea ({hold_obj} HOLD THE WAY TO THE
  QUAY, {hold2_obj} HOLD THE QUAY - THEY'RE COMING HARDER, {evac_watch}, {evac_guard} THE QUAY - DON'T LET
  THEM AT THE SHIPS, {hold_label}, {trapped_key}); its `lines` swap EV's "the square!" for "the quay!",
  CP's town order for `st_rf_cp_quay`, the SL's posts / pair calls for the quay's (on the air too: the
  compiled story's alias). Kuze's port briefing re-recorded: the road's no good, ship after ship.
- **The squad's second element** works as by road: CUT toward the crowds walking down and the quay
  (the "square" job is the quay), FLANK, PUSH, COVER; no SCREEN (no convoy on a road).
- **As hard** (never easier): by road the convoys died on a 4.7 km road past the herds; by sea nobody's
  on a road, so Minato's own packs go for the people: two into the streets down to the quay, two onto
  the quay, one out of the bay at the ships (town_port's `merge` into the hold beats), and the last
  ships' rushes doubled (SEA_PACKS 160 / 190 / 210 / 240 / 180 before the grade's knob). Measured
  (`--sortie-grade=B --sortie-roll=zone:coast --invuln --tough`, the test pilot kept alive, seeds
  3971566141 11 22 33 44 55 66 77, the share saved): the bus baseline (commit 388ff412, `town:port`
  forced) mean 34.6 % (25-43 %); by sea pass 1 52.7 % (army rolls ~95 %, the rest 22-41 %, half
  withdrawn winchester: the truck by the lot burned), pass 2 42.6 %, pass 3 (shipped) 36.0 %: six of
  eight at 22 % (only the 528 already on the quay got out: everyone walking down died), the armour
  rolls 66 % / 90 %. As hard on the mean, all-or-nothing by the roll: the armour on the outskirts
  decides more than by road. A playtest call. Minato's armour stands on the outskirts now
  (6000, -3150) / (4150, -3420); its street packs come up out of the bay (`role:town.bay`) past it.
  The Destroyer-class charge goes for `role:town.strike` (the road out's first stretch; by sea the way
  down to the quay).
- QA: `refugee_coast_ship` (EVAC SEA VERDICT PASS: no bus or truck, people walked in to the quay, ships
  out with them, an objective naming the quay, the element's jobs), `refugee_squad_two_coast`,
  `python tools/sortie/refugee_coop.py --roll zone:coast,...` (the client sees the ships alongside and
  out: EVAC CLIENT SEA lines). NET_PROTOCOL 69.
- **Report #6 by road**: the buses already drove the main road (tools/sortie/evac_roads.gd: 99-100 %, now
  95 % required and every turn point on a road, job `refugee_evac_roads`), but THE FRONT's band painted
  the asphalt over as mud and craters; it now takes 40 % of the band's damage (shaders/terrain_pl.gdshader).
  The bridge's detour stays a field track by design (its complication).
- **Report #8** ("can't shoot tanks off the buses"): Allies.clinger_points puts the vehicles' clingers on
  Game.clingers; a round at one kills it (Swarm.shake_off on the vehicle's slot), a miss hits the bus
  (friendly fire). `--conduct-test=bus_clingers`, job `refugee_bus_clingers`.

### REFUGEE v3: faster people, lulls, events, the screams, inland only (the Developer's playtest, 2026-10-23)
*"refugee is a mix of kind of cool and kind of underwhelming: they are just too slow and take forever to board; BETA show
up by the water in HUGE numbers making it impossible even on C difficulty; maybe more ambient screams of the dying would
be cool; let up the pressure for a brief window every now and then so the refugees can board; throw in stuff like a laser
window appearing, a small destroyer pack coming (needs killing or it will level the town), allied mechanised units rocking
up to help; there isn't enough military presence."* scripts/evac_pressure.gd (`EvacPressure`, Evac's child) and the packs
(tools/sortie/gen_refugee.py, gen_refugee_towns.py; the lines: tools/sortie/add_refugee_v3_lines.py, see Voices).

- **Faster people, faster boarding** (scripts/evac.gd): the crowds walk at 3.3 m/s (2.4) and run at 5.8 (4.8); the town lets
  its streets go over 60 % of the evacuation (72 %; Minato B 55 %). By road the next convoy in line leaves as soon as it's
  full (EARLY_GAP 18 s after the one before at least), not on its time with a full square waiting. By sea a ship takes 4.2
  people a second up its gangways (1.6: a full ship was four and a half minutes), the last call 7.5 (3.4), and a ship "on its
  time" (SEA_WAIT 100 s, 150) waits while a crowd is still coming down the street within 320 m of the quay (report: the
  first ships cast off part-empty with 744 people walking down to them).
- **The coast job's failure** (`refugee_coast_ship`, "walked in to the quay 0" on master after POTATO; flaky before): at 2.4 m/s
  the crowds took four or five minutes down the 700 m of streets to the quay, the first ships cast off part-full on their
  time with 744 still walking down to them, and the sea packs camped on the quay killed everyone on the way. Faster people,
  the ships waiting for a crowd that's coming, and no packs out of the bay: PASS again (CROWD DENSITY QUARTER, POTATO: the
  same people, a quarter of the figures drawn, at least one a crowd: they still walk and board). Two finds on the way: the
  quay's crowd was killed past the number really waiting there (its figure count is refreshed only now and then while the
  ships board: the dead came out over the town's total), now capped at `waiting`; the paddies' way in kept 875 m off the
  ammunition truck by the coast road (from the north-west it ran past it, burned it, and the flight went winchester).
- **Inland only on the coast**: Minato's ways in are land fronts, THE HEADLAND (from the east, along the ridge) and THE
  PADDIES (from the west); the town has no "sea" axis any more, so THREAT "sea" (the seabed wave) falls back to "two" there
  (its `needs: town:axes.sea`), and Minato's own packs come overland from those two ways in, never up out of the bay (they
  were `role:town.bay`, in the water by the piers, and the sea axis' near point). Smaller too (SEA_PACKS 110 / 130 / 140 /
  150 / 110, were 160-240). (Another helper's "BETA from the sea" bug fix touches the same thing: this is the design side
  of it; merge on these axes.)
- **THE LULLS** (EvacPressure): once the town has seen a peak (40+ BETA within 1.1 km since the last lull) and `lull_every`
  s have gone by, CP: "They've stopped, they're regrouping! Get them aboard NOW!" (st_rf_cp_regroup / _b), evacuation control
  "Now! Run, everyone run!", the SL the first time ("now's our chance, change magazines"). For `lull_s` s the tide holds
  (Story.lull_until: nothing rolls in; every rolling formation further than 1.1 km from the town stands where it is), the
  gangways / the convoys load `lull_board` x faster (a convoy goes at 40 % full), the crowds run (x1.3) and the next street
  lets go at once. What's already in among the houses is still there. Then "Here they come again!" (st_rf_cp_again). Never
  in the last call or with a Destroyer-class pack in the town. The HUD's EVACUATION panel: REGROUPING - BOARD NOW 0:ss.
- **THE EVENTS** (rolled per sortie from the roll's seed, the same on every machine; `--evac-events=a,b|none` forces them):
  - *lasers* - A LASER WINDOW: the town pack's `ev_lz` (3-5 Laser-class by the grade, a screen of 30) wakes on the high
    ground; CP's call, an inset; 150 s, then what's left moves off (put back to sleep). By sea it can see the ships: every
    28 s one in its sight is burned (12 % of those aboard die, "fire aboard", EV st_rf_ev_ship_burn).
  - *destroyers* - A SMALL DESTROYER PACK: `ev_dd` (2 / 2 / 3 / 4 / 4 Destroyer-class D to S) charges from the flank's far point
    at the town at 30 m/s; broken off (Swarm's vanguard), its goal is the town's streets one after another (a Destroyer-class
    with nothing in reach used to stand where it broke off). One that gets in levels it as it goes (a test run at S, nobody
    stopping it: 22 houses down, 132 killed in their homes): Props.splash on the buildings in its path every 0.5 s
    (the houses come down on every machine), DD_KILL_PER (6) of the people still in their homes die a building, and it
    tramples the crowds. CP "stop them or they'll flatten it", the SL "Two, Three, with me", EV "they're crushing the houses",
    03; "town's still standing" if they die outside it. No lull while one's in the town.
  - *relief* - ALLIED MECHANISED UNITS: a column (2nd Armoured "KUROGANE": two tanks, two IFVs with their infantry, a jeep:
    Allies, spawned parked 1.7 km down the road out at the evacuation's setup, every machine) drives up it 55-85 s in (CP's
    word, then its CO, RC: "two minutes, hold on!"), stops 380 m short of the lot (clear of the convoys queued on the rest of
    the road: it used to sit behind them for two minutes) and pulls off 50 m toward the way in furthest from the flight's
    post, and holds there ("Kurogane in position!", 02 "Tanks! Our people are here!"; ~100 s up the road); on Evac's army
    watch from then (half of it gone: overrun, its CO's last call st_rf_rc_lost). At B / A a smaller column (one tank,
    two IFVs, a jeep: knob `relief`); with the full one every B / A test by sea saved 95-100 %.

  | grade | events | weights (relief / destroyers / lasers) | lull: every / length / first / boarding x |
  |---|---|---|---|
  | D | 1 | 4 / 1 / - | 85 / 40 / 70 s / x2.0 |
  | C | 1-2 | 3 / 2 / 1 | 95 / 34 / 75 s / x1.9 |
  | B | 1-2 | 1 / 3 / 2 | 110 / 28 / 80 s / x1.8 |
  | A | 2-3 | 0.5 / 4 / 3 | 130 / 18 / 90 s / x1.5 |
  | S | 2 | - / 3 / 3 (S: "no help", the relief never comes) | 150 / 13 / 100 s / x1.4 |

  A and S also let their people out later (release_k 0.66 / 0.72). By sea Minato's own grade knobs slow the gangways
  (`board_k`: C 0.9, B 0.7, A 0.55, S 0.45 of the 4.2 a second; still faster than the old 1.6) and the walk (B 1.0, A 0.95,
  S 0.9): pass 2 had Minato at C 100 / B 80 / A 71 / S 44 % saved (the old ~79 / 31 / 14 / 6).

  The laser window never with COMPLICATION lasers (already a group up there). First event 95-140 s into the evacuation,
  then 85-125 s apart (the relief called 40 s earlier: its two minutes up the road). Not into a lull (5 s after it); after
  the last call only the Destroyer-class.
- **MORE ARMY** (the SUPPORT packs): wherever the army's still here (ARMY AND GUNS, ARMY, GUNS ONLY) a checkpoint at the lot
  (an IFV and its infantry, two jeeps: the military police keeping the crowds moving) and a strongpoint dug in 260 m out on
  the main way in (Defences "strongpoint": a bunker, two HMG nests, wire, its section: role `town.axes.<ax>.post` / `.front`);
  with the armour AND the guns one on the flank's way in too (ARMY alone: the main only; with both, Minato at B with the
  armour and one axis lost nobody). NOTHING stays nothing. SortieGen now merges a pack's "defences" (positions,
  lines) onto the type's.
- **THE SCREAMS** (every machine, from the crowds it sees die): a scream where people die (rf_scream_1-6: wordless, at a
  distance, women and men), at most one per 120 m cell every 2.6 s, louder the more died; many at once and a crowd's panic
  (rf_panic_1-2); a bed of far wailing over the town (rf_wails_loop) that swells with the last minute's dead and falls away
  when it's quiet. Generated with tools/sfx_gen.mjs (ElevenLabs), each listened to by Gemini (tools/sfx_qc.mjs: words,
  music, comedy, gore are rejects; 9 of 20 takes kept), trimmed and levelled (-18 / -20 / -24 LUFS) into audio/sfx/.
  Tasteful: screams and panic, no gore.
- **Multiplayer** (NET_PROTOCOL 74): the evac state's "pr" (the lull's clock, the events' states, the houses lost), the
  ships' sink in "sh", evac_fx "beam" (a ship burned), the relief column's Allies units (spawned the same everywhere, driven
  by the host). The lines and alerts through Evac's own.
- **Voices** (28 lines, each QC'd by Gemini for a high-stress combat delivery: tools/voice/clip_qc.mjs, the rejects
  re-taken with new salts or re-worded until they passed): CP st_rf_cp_regroup / _regroup_b / _again (the lulls),
  _lz_window / _lz_ships / _lz_gone, _dd / _dd_dead, _relief, _hl; EV st_rf_ev_lull / _dd_in / _ship_hit / _ship_burn; RC
  (new speaker KUROGANE, Army (Kanda)) st_rf_rc_coming / _in / _heavy / _lost; 01 st_rf_01_lull / _dd, 02 st_rf_02_relief,
  03 st_rf_03_dd_town (the generated pilots' stand-ins in pilot_pool.json's map); the strains' st_sx_* (below). Kuze's
  sx_b_* and rf_b_town_port re-said. Their words are in tools/sortie/gen_refugee_lines.py; tools/sortie/add_refugee_v3_lines.py
  merges ONLY these ids into the data (the generator itself would undo the QC passes' hand edits since).
- **Logs**: EVAC PRESSURE (setup, LULL n, EVENT kind, the report), EVAC LULL VERDICT, EVAC EVENT VERDICT <kind>.
- **Measured** (the share of the town saved, the test pilot kept alive: `--invuln --tough`, the real AI wing; read it as
  relative - a human who dies does worse). Before: the build as merged (5196b686), seeds 11-66 a grade, the zone as rolled
  (seed 44 rolls the coast): D 88 / C 80 / B 60 / A 52 / S 39 %; the coast's one seed 98 / 79 / 31 / 14 / 6. After pass 2
  (the same seeds, before the last A / S and coast knobs): D 89 / C 88 / B 65 / A 61 / S 46 %; with the last knobs, Kitayama
  S (4 seeds) 52 % (46 before), and the coast (Minato, 4 seeds a grade, strain none) C 95 / B 76 / A 56 / S 23 % - B's
  two 100 % rolls are the armour on the outskirts against one axis (the ARMY's flank strongpoint since taken out). Wing
  losses about as before (1-3 a sortie from B up); the FAILURE - WITHDRAWN runs are winchester with the ammunition truck
  burned. C is winnable, S is a massacre by sea.
- **QA**: `refugee_v3_lull`, `refugee_ev_lasers` / `_destroyers` / `_relief`, `refugee_hl_ships`, `mp_refugee_v3`.

### Voices
`data/radio_lines_refugee.json`: CP, the flight (01-03; generated pilots' stand-ins in
data/pilot_pool.json's map), EV (EVAC CONTROL, Tachibana (Ayame)), AO (the armour, Army (PapaJi)),
DR (a convoy's driver, Army (Goro), Kansai), FD; cv_* the civilians on the army net (four voices,
tools/voice/armynet.py). Kuze: rf_b_*. Record: `STABILITY=0.5 node tools/voice/lines.mjs --prefix
st_rf_` (screams again at 0 with --force), `node tools/voice/briefing.mjs rf_b_...`, QC
`node tools/voice/lines_qc.mjs --tone "..." <ids>` (Gemini).

### Tests
`--mission=refugee_evac --sortie-validate`; `python tools/sortie/combos.py --type refugee` (every
variant and every adjacent pair on both zones, 48 runs, + a bingo withdrawal); debug scenes REFUGEE:
HOLD THE TOWN / TWO FRONTS, NOBODY ELSE / THE BRIDGE GOES / THE LAST CONVOY / MINATO - THE SHIPS;
`--evaccam=muster|lot|road|ships|crowd|convoy` (a camera on the town; convoy: the one the flight is defending); `--evac-attack-at=<s>` (a pack brought at the first convoy on the road at that evacuation clock: a convoy attack on cue); EVAC log lines (always on in a refugee run);
`tools/sortie/evac_layout.gd` (the towns' ground plans, checked); `python tools/sortie/refugee_report.py <combos out>`
(per grade: objective, civilians out, the wing lost in flight and after, the player's deaths, convoys lost, causes).

### The sense audit (2026-10-11): every line true when it's said
Seeded play-throughs of every variant on both zones at every grade (`--auto=story --radiolog --wplog`:
`WPLOG` lines, the marker against where the lead flies, every 10 s). The rule since: a line about
something is said when it happens (the first convoy, a breakdown, the bridge: scripts/evac.gd says
them at the event), or gated on it being true (`evac_calm` "it's gone quiet", `evac_left_say` "there are
still people", `evac_boarding_say` "the last of them are boarding"; the ships' and the trapped street's
verdicts). Evac lines said together keep their order. The bridge goes when the Destroyer charge
reaches it (`evac_bridge` group cap). The last convoy holds 10 s for its call and never leaves empty
while people are walking in; the RTB beat says its talk before the road-clear wait can end it; the
wind-down follows the abort's talk and is never cut mid-line. Evac's quiet / clear tests count only
formations that still hold anyone (Swarm.nearest counts wiped-out ones).

**Every convoy lost** (2026-10-11): when the last convoy that could take anyone burns (in the lot or on the
road) with people still in the town, the ships (their exit) sailed or none, `Evac.lost_all` is set (checked
every frame; host, sent to clients as "la") and StorySortie._convoys_lost_out withdraws the flight from
whatever beat of the evacuation it was in (the fallback's "hold two more minutes, that gets the last
convoys out" used to play on over a lot of burning buses): the queue cleared, `rtb_lost` (a scream on
the army net, cv_8, and then the net goes dead; the music cut; EV `st_rf_ev_none` "...That was the last of
the trucks. There's nothing... nothing left to hold for...", CP `st_rf_cp_none`, the SL `st_rf_01_pullback`
"Pull back. ...Pull back...!", 03 `st_rf_03_burning`, 02 `st_rf_02_sorry`; the generated pilots' stand-ins
sl_recall / protest), the town abandoned, the wind-down's withdraw talk. The debrief: FAILURE - WITHDRAWN,
"THE CONVOYS WERE LOST - ..." (TOTAL LOSS if nobody came back), CP's withdrawn grade line; the ledger
counts convoys burned in the lot as lost ("LOST 9 (9 IN THE LOT)", "EVERY CONVOY LOST"). Test:
`--evac-burn-at=<mission s>` (or `<beat>:<s into it>`, e.g. `exit_fb_hold:8`) burns every convoy vehicle not yet out
then; co-op: `python tools/sortie/refugee_coop.py --extra "--evac-burn-at=threat_one_1:45"` (both machines
in rtb_lost, both debriefs THE CONVOYS WERE LOST). Not after the last convoy has rolled (whoever missed it was
left behind by it; its own verdict) unless the last call found nothing to put anyone on. A closed evacuation's
ammunition truck going up is no longer called ("no more rearming!" over the way home).

## RESUPPLY: the supply convoy and its reloading frame, the supply drop (built 2026-10-11)

The Developer: *"a TSF reloading / supply asset base, because future longer missions will need it. A truck
convoy drives to your point with fuel, ammo etc, some kind of reloading frame that restocks your gear and
fuel. A second class which is crude artillery-delivered ammo drop ... they get lasered out of the sky, or miss
their mark and you have to fight to secure them."* `scripts/resupply.gd` (`Resupply`), its meshes
`scripts/resupply_meshes.gd` (the frame, the canister, the canopy) and the trucks in `scripts/ally_meshes.gd`
(`supply_frame` / `supply_ammo` / `supply_fuel`, types in `data/allies.json`). Two reusable modules: any story
mission's cues call them; a sortie pack's `"resupply"` block configures them (merged by `SortieGen.compile`,
places `role:resupply.*`); `Story.setup` makes the node on every machine when the mission uses them
(`Resupply.wanted`), so the trucks get the same Allies ids everywhere.

**Resupply is never free safety**: it costs time standing still, away from the fight (the frame stands ~550 m
behind the hold point, beside the road), the line's guns while you're in a bay, and exposure (a pack goes for
the convoy, BETA are drawn to a landed canister, the Laser-class burn canisters). While the convoy is coming,
its frame has stock or canisters are coming / down, running dry is not a recall (`StorySortie._dry`): the
flight stays and fights.

### Placed containers (MISSION BUILDER, 2026-12-23)
`"supply_pods"`: up to `PODS_MAX` (8) containers or fuel tanks on the ground and intact from the start
(`_place_pods`, made before any drop so every machine numbers them the same). With `"refill_s"` (30-1800 s) the
first thing taken starts a clock on the host (`_pod_used`, `dr_cd`); what's left can still be had; at its end the
load and the rack are whole again (`_pod_full`, `dr_full`), for ever. The supply panel shows FULL AGAIN IN m:ss.
Without it they're used once. They don't count for `drop_secured`. Tests: `--rs-visit=x,z@from-to;...`.

### (a) The convoy and the reloading frame
- **The road** (`Resupply.road_graph`): the zone's main road (`x = road_x(z)`) and the builder's road features,
  resampled every 80 m, joined where they meet; A* (`AStar2D`) from the convoy's start to the rendezvous.
  `Resupply.plan(zone, anchor, back)`: the frame 550 m behind the anchor (the hold point), snapped to the road,
  36 m off it on the anchor's side, facing the anchor; the start 2 km back; three parking spots; the ambush's
  flank (520 m off the road's middle, the far side). The same numbers at compile and in flight.
- **The trucks** (Allies vehicles, real and vulnerable: the BETA hunt them like any allied unit): the frame
  carrier, the ammunition truck, the propellant bowser, waiting at the start. Each carries its STOCK
  (`TRUCK_STOCK`: frame 3 magazines of 2,000 + 0.5 pintle loads; ammo 10 + 3.0; fuel 260 % of a tank). A truck destroyed
  takes its load with it (partial loads); the frame carrier lost before the frame is up, or every truck: the
  convoy is LOST (CP's call; the rest turn back).
- `convoy_call`: up the road (14 m/s, `"speed"`); CP "two minutes out" and "one minute out"; the `"ambush"`
  (`{group, at: share of the road, ahead m, speed}`) wakes a pack onto the road ahead of the lead truck (CP
  "the convoy's under attack", the SL sends 03 back to cover the trucks: its post rides the lead truck, 60 s
  at most). In, parked: the frame unfolds (`DEPLOY_S` 16 s; FP "Frame's up! One machine at a time!", the SL
  "Rotate through it").
- **A bay** (`bays`, 2 by default; one TSF each, the rest wait): walk onto the stand mark and stand still
  (within 9 m, on the ground, under 4 m/s). CLAMP (2.2 s: the arms swing in, servos, the clamps) > MAGAZINES
  (1.6 s each: a magazine slides down each arm onto the hip racks) > PINTLE ROUNDS (4 s: the arms rise to the
  shoulders) > PROPELLANT (6 % a second: the boom lowers its hose, the pump runs) > RELEASE (1.6 s). What it
  plans is what the pilot is missing and the trucks still have (reserved); **leaving the bay stops it**: what's
  loaded stays loaded, the rest goes back on the trucks. HUD: the RESUPPLY panel (top centre: the bay, the
  steps, the bar, the trucks' stock, STAND STILL - LEAVE THE BAY TO ABORT); the minimap's green crates (the
  convoy, the frame, canisters); a landing-spot marker on the nearest free bay when you're low; a line saying
  where the nearest supply is ("RELOADING FRAME 214 / 640 M").
- **The cockpit**: a new SUPPLY switch on the left pod (rear, outboard) with its LINK lamp. As a bay clamps on
  (or a canister connects) the left hand throws it; back off when it lets go (`Game.supply_link`: 0 off, 1
  connected, 2 loading: the lamp blinks while loading).
- **The AI wing**: a wingman under 55 % of its rounds or tank, with nothing within 220 m and something on the
  trucks it needs, walks to a free bay (no human within 60 m of it) and back to its post after (75 s at most).
- `convoy_pack`: the frame folds up (8 s) and the convoy drives home (retired after 60 s); also when the
  trucks are empty (FP "That's everything we had").

### (b) The artillery-delivered supply drop
- `supply_drop` place | `"flight"` (where the flight is when the guns fire), n canisters (default
  `"rounds"` 3), after `"delay"` s (CP "Supply rounds in forty seconds! ... Clear the Laser-class or they'll
  burn them!"). `"clear"`: a group whose Laser-class the guns wait on, up to `"max_hold"` s past the time
  (default 120 s). Holding, CP says so ("Guns are holding the supply rounds! Laser-class still up! Take them down!"),
  reminds them a minute before they fire (when the hold is longer than 70 s: "One more minute, then they fire,
  Laser-class or not!") and the HUD reads GUNS HOLDING THE
  SUPPLY ROUNDS - n LASER-CLASS UP - TAKE THEM DOWN  s; the last of them dead: "Laser-class down! Guns free! Canisters
  inbound!" and they fire under an open sky; the time up: "Out of time! ... Grab them before they burn!" and they fire
  into the beams (`--rs-kill-lasers=<group>@s` tests both). FD "supply rounds, shot".
- **Each canister** (`_fire`, the host): an aiming error (`"sigma"` 60 m, x(1 + wind / 12)), a `"wild"` chance
  (18 %: 3-5.5 sigma, well off), the wind (2-7 m/s, a random way) and the fire control's guess at it (x0.6-1.4:
  it pops the chute upwind by the guess, the rest is drift). A lob from the battery (`"battery"`, else 6.5 km
  back) to its chute point `"chute_agl"` (300 m) up (a smoke trail), the whistle as it comes in, the canopy
  (`"fail"` 6 %: it fails, the canister falls at 38 m/s and is smashed; `"torn"` 10 %: 17 m/s, a hard landing),
  9 m/s under a good canopy drifting on the real wind. Every number is sent to the clients (`dr_fire`), so every
  machine flies the same salvo.
- **The Laser-class** (`LaserNet.intercept`: the real ones, their ceiling, sight lines, recharge and chaff): a
  canister is checked once past 45 % of its lob (the shells' rule) and every 0.5 s under its canopy. In the lob:
  burned, gone. Under the canopy: half the time the canopy burns and it falls (smashed: 30 % of its load, a
  hazard where it lands). CP "They're lasing the canisters!", 03 "They burned the canister!"; every canister
  burned: CP "Every canister burned. That's all the guns can spare."
- **Landed**: a green smoke beacon (Allies' smoke ring: no nodes), a red blinking light and a beacon tone; the SL
  "Canister's down! Secure it!"; the first of a salvo draws BETA (`"pack"`: that group woken and sent at it; the SL
  "They're going for the drop!"); one 260 m+ off the aim: CP "One came down wide!". Coming down within 8 m of a
  TSF hits it (6 / 16 / 55 damage by its state; each machine its own pilot, the host the AI) and crushes BETA.
- **Opening**: stand at it (15 m, still) 4 s: CONNECT > BLOW BOLTS > LOAD (the HUD panel, the SUPPLY switch);
  its load (`CANISTER_LOAD`: 4 magazines of 2,000, two guns' full load, 0.6 pintle loads, 50 % of a tank of propellant (none from 2026-11-19 to 2026-12-15), x 1.0 intact / 0.7 hard landing /
  0.3 smashed) goes to the opener, what they don't need stays in it for the next (2 s). A low tank alone is reason enough: for
  the prompts, an AI wingman's walk to one, a flight's own call for the salvo and how long its rally lasts.

### Multiplayer (NET_PROTOCOL 26)
Host-authoritative. The trucks are Allies units (their motion and deaths reach everyone as any vehicle's).
`Net.sortie_ev` "rs" events from the host: `cv_go`, `cv_frame` (where), `cv_state`, `bays` (each bay's
occupant, step and plan, the stock: 2 Hz while busy), `snd` (a bay's servo / clamp / magazine), `restock`
({slot, mags, shells, prop}: the client loads its own pilot), `dr_fire` (each canister's flight), `dr_burn`,
`dr_land` (where, its state), `dr_open`, `say` (the lines, on every machine). Clients report what they're
missing every 1.5 s while resupply is live (their "supply" report with `mm` / `ms`). The host decides who
stands in a bay (from the remote pilots' positions) and how much each gets.

### Using it
- A sortie pack: `"resupply": {"convoy": {"frame": "role:resupply.frame", "yaw": "role:resupply.yaw",
  "route": "role:resupply.route", "park": "role:resupply.park", "bays": 2, "speed": 14, "trucks": [...],
  "ambush": {...}, "stock_k": 1.0}, "drop": {"rounds", "delay", "sigma", "wild", "fail", "torn", "chute_agl",
  "battery", "pack", "clear", "max_hold", "gap"}}`; cues `[t, "convoy_call"]`, `[t, "convoy_pack"]`,
  `[t, "supply_drop", "flight" | place, n]`; untils `convoy_open`, `convoy_done`, `convoy_lost` (-> beat),
  `drop_landed`, `drop_secured` (n). A story mission without a block: `convoy_call`'s own `{anchor, back_dir,
  back, from_back}` plans it from where it's told. `--sortie-validate` checks it (`Resupply.check`: the frame and
  route resolved, the groups exist, every line it says is recorded).
- **The demonstration: LASERJAGD's EXIT `resupply`** ("HOLD THE LINE - RESUPPLY FORWARD", threat 4; B weight 1,
  A 2; not at C or S; excludes `extra:help` as `hold` does). No bombers and relief is late: back to the line and
  hold it 210 s (`hold`: 150 s) against three waves (`hold`: two), the first bringing two Laser-class of its own.
  The convoy is called on the way back (an ambush pack on the road); the drop is called 10 s into the hold (fired at 45 s, or when the wave's Laser-class die)
  (`clear: hold_wave`: the guns wait up to 75 s on its Laser-class, CP calling it; at 120 s they came down as relief arrived, the
  SL's "Canister's down! Secure it!" over the line's "Relief's here... go home"). Kuze briefs it (`sj_b_resupply`: "Count on
  neither... While you reload, you are standing still."); the board's map shows the convoy's road, the frame
  and the canisters' scatter. 6,480 combinations (5,400 before).
- Lines: `data/radio_lines_resupply.json` (`st_rs_*`, 25: CP, FD, FP, 01-03), written by
  `tools/sortie/gen_resupply_lines.py`; recorded high-stress (v3, stability 0), Gemini QC 25/25 PASS (redos:
  `st_rs_cp_drop_warn` salt 2, `st_rs_cp_guns_free` salt 3); Kuze's `sj_b_resupply` QC PASS. Sounds (ElevenLabs sound effects, processed by
  `tools/sortie/resupply_sfx.py`): `rs_truck_arrive`, `rs_servo`, `rs_clamp`, `rs_mag_feed`, `rs_pump` (loop),
  `rs_whistle`, `rs_chute`, `rs_canister_land`, `rs_canister_crash`, `rs_canister_open`, `rs_beacon`; the
  trucks' engines are the Allies' truck engine.

### Tests
- RESUPPLY log lines (always on; clients RESUPPLY CLIENT): the convoy, each bay visit (the pilot's rounds,
  magazines, pintle rounds and tank before and after, what was loaded, the stock left), each canister (its
  error, the wind and the guess, the chute, LASED, LANDED: m off the aim and the drift under the canopy,
  OPENED with the load), RESUPPLY SUMMARY at the end.
- Debug scenes: LASERJAGD: THE SUPPLY CONVOY AND THE RELOADING FRAME (`lj_resupply_convoy`), THE SUPPLY DROP
  (`lj_resupply_drop`); a scene's `"resupply"` block: `convoy_ago`, `drop_delay`, `drop_ago`, `no_drop`,
  `no_convoy`, `drain`, `nest_down` (the hunt flown).
- Flags: `--rs-test=convoy|drop|both`, `--rs-drain` / `--rs-drain-wing` / `--rs-drain-prop=N`, `--rs-nolase`,
  `--rs-nodrop`, `--rs-noconvoy`, `--rs-kill-truck=<frame|ammo|fuel>@s`, `--rs-off` (A/B its cost), captures
  `--rscam=frame|drop`, `--rscam-cockpit=a-b,...`, `--rscam-inbay`, `--rs-ago=s`, `--rs-drop-ago=s`,
  `--rs-chute=m`, `--rs-nest-keep=n`, `--rs-nest-down-at=s`.
- Two processes: `python tools/sortie/resupply_coop.py --mode convoy|drop` (the host's bay / canister record of
  the client's slot against what the client loaded; the same canisters, the same landings to the metre).
- `--prof`: `PROF ... resupply n ms` (the module's tick).

## THE CAPTAIN'S WING (built 2026-10-11)

The Developer: *"a multiplayer sortie built like the Minamida Line, with the captain taking a wing out
and flying with them (an easier class of mission, no A or S rank options). Limited to D and C ... she
only gets damaged enough to order a recall early which fails mission ... sometimes it's a destroyer
charge coming, sometimes it's just a general probe ... sometimes something else is afoot ... sometimes
laser class are moving up requiring us to do a mini laserjagd."* `data/missions/captain_wing.json`
(`"sortie": "captain"`, both zones), `data/sorties/captain/` written by `tools/sortie/gen_captain.py`,
the lines by `tools/sortie/gen_captain_lines.py` (`data/radio_lines_captain.json` st_cw_*, Kurenai's
briefing `cw_b_*`), Kurenai's extras in `scripts/sortie_captain.gd` (`SortieCaptain`).

| Stage | Variants (threat) | Briefed? |
|---|---|---|
| START | `pad` scramble off the airfield, the long run (1) · `farp` a short hop (0) · `patrol` already walking the line with her, Minamida-style; the call comes in flight, tanks at 86 % (0) | yes |
| THE JOB | `charge` the screen hits the line, then a Destroyer-class charge: FROM HERE / DON'T LET THEM REACH HERE, round their flank NOE, come about onto their backs, thin it before the trench (reached: a breach, finished inside the line at the army's cost) (3) · `probe` help the army throw back a probe: three waves into the wire beside the trench (2) · `lasers` Laser-class moving up to the high ground: a short Laserjagd under their sight (D 4, C 8 Laser-class) (4) · afoot, all briefed as a probe: `flank` the probe was a feint, a group goes round the end of the line (3) · `breach` the sector breaks on the way in: plug the gap (3) · `cutoff` a tank platoon cut off beyond the wire: a timed hold till recovery (2) · `grapplers` Grappler-class at the probe's head (4) | charge / probe / lasers yes; the afoot ones are a surprise |
| COMPLICATION | `none` (0) · `second` another wave, same sector (2) · `leak` a pack slips through to the guns behind the line (1) · `charge2` a late Destroyer-class pack (2) | no (in flight) |
| ADDITIONAL ORDER | `none` (0) · `hold` hold the sector till relieved, supply-watched (2) · `sweep` one low pass across the slope (1) | no (in flight) |
| RTB | `home` (Kurenai first in the wind-down); `rtb_abort` bingo / no ammo before the job's done; `rtb_captain` her recall before it; `rtb_captain_ok` her recall after it | - |

**Places** are `role:rel.<name>`: `[ahead, right]` metres from the zone's line (`front.c`, toward
`front.front_dir`), the type's `"rel_places"` (`SortieGen._rel_role`), mirrored by the roll's `"side"`
sub-roll (which end of the line it happens at): the same packs fly Kitayama's Nakamura Line and the
coast's derived line. **Combinations**: 252 per zone x 2 zones = 504 (`--sortie-validate` PASS, every
D and C combination), x 2 sides x 3 skies (overcast / dusk / fog, rolled and briefed) = 3,024 distinct sorties.

**DIFFICULTY**: D (default) and C only; B / A / S greyed on the board ("The captain flies these with
you: D and C only"). D: threat 1-7, BETA x0.62, Destroyer-class capped 2 % (the charge x0.6, 16 % Destroyer-class), the
afoot / Laser-class / Grapplers rarer, Laser-class recharge 18 s. C: threat 4-10, x0.85 (the charge x0.75, 24 %), every variant
even, recharge 15 s. Rewards: the existing D / C tier table (Cosmetics).

**Kurenai** is the story's cast pilot (story `"flight"`: slot 11, KU, livery 4, `tough`: scripted, never
killed; knocked down she gets up; a part never below `Wingman.STORY_FLOOR`). She flies the lead point
and leads (`Formation.commander`: the story's `"commander_slot"`, whoever flies slot 01: a human there flies under her; `StorySortie.sl()` names her SL while she's up, so the bingo / winchester / after-action call is hers, the rest acknowledge), makes
the follow calls and the slave override (her Minamida takes), the supply calls (`st_cw_ku_joker`,
`_bingo`), opens the wind-down. **The recall** (`SortieCaptain`, host): her hull (mean of her parts)
watched twice a second; hits land at the grade's `dmg_k`, and BETA allowed onto her wear it
(`press_k` a second per BETA within 110 m, Grappler x3, knocked down +4, capped at 10: D ~90 s, C ~40 s of being swarmed to the recall;
the flight keeping them off her keeps her flying). At `warn_at` (D 74 %, C 78 %) she says she's hit
and the roster shows her hull; at `recall_at` (D 50 %, C 55 %) she orders the recall: before the job's
done FAILURE - WITHDRAWN with the reason "RECALLED BY CAPT. KURENAI" (`MissionStatus.grade`'s new
`reason`, `StorySortie.objective_reason`), `rtb_captain` (her recall, CP, the wing's protest, the line left
on its own, the wind-down with her `wd_recall`); after it `rtb_captain_ok` (the objective stands).
The after-action never rolls her. Co-op: the host flies her; a client draws her as a puppet
(`Story.setup` makes a `RemotePilot` in slot 11; the host sends every AI Wingman's state). Her hull
travels as `Net.sortie_ev` "captain" once warned; the recall as its beat.

**Out of ammo** (2026-10-11): the winchester withdrawal is hers while she leads (`SortieCaptain.leads()`):
`st_cw_ku_winchester` / `_winchester2` (one take picked per sortie: a captain `"lines"` value may be a list),
then the first of `"winchester_ack"` (`st_cw_02_wack`, `st_cw_01_wack`) whose speaker can talk
(`SortieCaptain.ack_line`; bingo gets the same ack), then CP's ack as before. Slot 01 / CP only call it
once she's down.

**Ambient chatter** (`scripts/sortie_chatter.gd`, `SortieChatter`; the captain block's `"chatter"`; lines
`st_cw_amb_*` in `gen_captain_lines.py`'s CHATTER pool; the Developer, 2026-10-11: the probe fights sat
60-117 s with nothing on the radio, the waves dying in the army's wire). In a fight beat (`"beats"`: id ->
tags, e.g. `main_pr_fight: [line, probe]`; never the charge's), after `"after"` (17-22 s, rolled per gap) of
nothing on the air (pane, over the top, queued), one pool entry whose `"when"` holds goes out: the line's
gunners / sergeant / medic (MD) / a frightened private (PV), the company commander, the sector's armour
(AO), the battery's fire missions (FD), CP's sector updates, the FARP, Kurenai's calls and her sound-off
(each wingman answers with their own rounds: full / half / low), the wing's exchanges between waves.
Conditions (`SortieChatter._ok`): `tag:`, `awake:` / `asleep:` / `pending` (the beat's groups), `thin` /
`thick`, `holding` / `bending` (soldiers lost / positions destroyed in the last 40 s; a breach bends),
`army_lost:<n>`, `wing_lost`, `ku_hurt`, `ammo_low`, `allies:` / `allies_lost:<group>`,
`pick:<stage>=<a|b>`, `beat_t:<s>`. Each line once a sortie; a generated wingman speaks only where the
map has a fitting category (the sound-off's low answers, the humour pair), else the entry is skipped.
Low priority: `Radio.low` (tier 0: dropped under a story line) and `Radio.chatter` (any tier 1+ call cuts a
chatter line off); never started with the story's queue waiting or a beat cue / timer call due within
6 s; an exchange's next line waits for the air and is dropped if anything else took it; the story's
quiet clock ignores it. Every machine runs its own (no network). Log: `CHATTER` lines (`--radiolog` or
`--chatterlog`: each pick with the state, every fight silence of 10 s+ when it ends, the end summary);
`--chatter-off` for the old silence. Measured (same rolls and seeds, D, `--radiolog`, the longest silence in
the job / complication / extra stages): probe 110.7 -> 22.6 s, grapplers + second wave 107.1 -> 22.5 s,
flank 39.2 -> 20.8 s, breach + hold 73.4 -> 21.7 s; no silence over 25 s in any of them.

**New generic pieces**: `role:rel.*` and the `"side"` sub-roll; formations' `"column": [role, length]`;
the type's `"captain"` block (with the grade's knobs) -> the compiled `"captain"`; StorySortie cues
`line_marks` (the HUD's FROM HERE / DON'T LET THEM REACH HERE brackets and minimap) and `ally_order`
(an allies group's orders: the cut-off platoon falls back); the HUD roster's per-slot hull
(`Hud.roster_hull`); a mission's `"board_art"` (the MISSION BOARD's art card: `assets/board/`);
`front_life`'s `"arty"` / `"front_pick"` from the type when it has no such stages.

**The charge's pass** (the 2026-10-11 sense audit): `main_ch_behind` / `comp_c2_behind` chase with `"round": "near"`
(StoryFront: round the end of the columns nearest the lead in the columns' own frame, `"clear"` m off their side, level
with their tails (`"tail"`: the column length behind the heads), then `"behind"` m behind the heads: never across the
Destroyer-class flank; the old straight line to 600 m behind the heads cut across the tails and the AI wing was run down
in the come-about), Kurenai's "we're past them" waits for `when:behind:<group>:<m>` (Prologue.when: the lead that far
behind the heads), and the come-about / fight ring holds off their backs (`"ring_dir": "back"`: the waypoint group's
column back vector). The 2 km / too-close calls are dropped once the charge is thinned or in the trench
(`[t, "dist_call_off", group]`). Go / run-in beats carry `"all_cues"` (the flight is often there already: the talk
that says what's happening still goes out), and a fight beat's opening call is timed `"+0.3"` (after the run-in's,
never cutting it). Measured, 10 forced C charges (charge + charge2, both zones, seeds 301-305): before 22 wingmen
lost, 7 of them in the come-about, 6 of 10 sorties recalled; after 13 lost, none in the come-about, 0 recalled.
**`--auditlog`** (story.gd): every 3 s and on each beat one AUDIT line (objective, waypoint, the lead's mode /
position / goal, the player, the flight, each BETA group's living count and middle and its distance from the
waypoint), and once every fixed place the beats send the flight to (`AUDIT place`: height, ground, OFF THE MAP,
IN THE SEA).

**Tests**: `--mission=captain_wing --sortie-validate`; `python tools/sortie/combos.py --type captain
[--tiers all] --jobs 1` (+ `abort_bingo`, `captain_recall_D`, `captain_recall_C`: `--captain-hurt-at=<s>[:<hull>]`
knocks her machine down at mission time s); `--captain-off` (no recall); CAPTAIN log lines (every 10 s
her hull, the wing's and yours; the pressure; the warning; the recall; the end); qa_sweep `cw_*`,
`briefing-captain_wing`, `sortie_validate_captain`, `mp_sortie_captain` (`tools/sortie_test.sh -m together`
with `SORTIE_EXTRA="--sortie-test-mission=captain_wing --sortie-test-rtb=120 --auto=story --tough --invuln"`, `MAXT=260`).

**Measured** (after the merge with master, 2026-10-11; `combos.py --type captain`, the autopilot):
- `--tiers all` (each grade's covering set on both zones, `--tough --invuln --sortie-ace`): 28/28 PASS,
  every stage entered in order, 0 script errors; 25 VICTORY, 2 PYRRHIC (an AI wingman run down in a
  charge), 1 FAILURE - WITHDRAWN (C, the coast's charge: the AI wing run down by Destroyer-class in the
  come-about, the charge swarmed Kurenai and she ordered the recall: the mechanic firing for real).
  Missions run 4.5-11 minutes of mission time.
- Withdrawals: `abort_bingo` FAILURE - WITHDRAWN (ending X); `captain_recall_D` / `_C` FAILURE - WITHDRAWN -
  RECALLED BY CAPT. KURENAI (ending K).
- `--survive 6` (real: the test pilot can die): D player alive 5/6, objective 5/6, wing KIA 0; C alive 3/6,
  objective 4/6, wing KIA 0. Every D death and two of the three C deaths are the autopilot flying into the
  coast's woods at NOE on the way to the line (TREE STRIKE at ~64 s: an autopilot weakness, not the
  fight); the third is a Destroyer-class at C.
- Co-op (`tools/sortie_test.sh -m together`, `--sortie-test-mission=captain_wing`): host and client fly the
  same roll beat for beat, Kurenai a puppet on the client moving with the host's state, her hull and her
  recall reaching the client; both debrief the same status (FAILURE - WITHDRAWN - RECALLED BY CAPT. KURENAI,
  or VICTORY after an early RTB).
- `--prof` (headless, the same 330 s of mission time; CPU per frame, process + physics): story_02 2.50 ms
  (p95 2.93), the charge 2.89 ms (p95 3.81), the probe 2.58 ms (p95 3.24); the charge's extra is the
  fifth machine's model and the army's guns (models +0.09, weapons +0.08, mission +0.04 ms).

**Round 2** (the Developer's playtest 2026-10-20, kitayama C, seed 2204321233; **NET_PROTOCOL 64**):
- Banter that isn't true: a pool take's `need: "hurt"` (`PilotRadio.slot_hurt`: the speaker's own machine
  really hit), on "Shot my machine full of holes again".
- Grapplers: every fighting wave carries a few (`gen_captain.py with_grapplers`: ~2 at C, 1 at D).
- The army calls the flight by its FLIGHT CALLSIGN (`to: flight` calls in ARMOUR's and the line's voices:
  `callsigns.mjs clips --wing <each> --needed <ids>`, then `bodies`), never "TSF,".
- CP's voice sheet (`data/radio_lines.json speakers.CP.sheet`, applied by `tools/voice/voice_sheet.mjs`):
  alarmed, urgent, clipped; never panicked.
- The leak's battery: named, marked (`line_marks` THE BATTERY), shown (`zoom_show`) and firing once saved
  (cue `battery_watch`: short missions every 30 s on the reported, awake formation nearest the flight).
- The hold: the fight-hold beats post Kurenai at `rel.sector`, inside the HOLD ring; the intercept skips a
  formation already wiped out (`--holdpos-log`: HOLDPOS VERDICT).
- The Destroyer-class vanguard (`Swarm.D_VANGUARD_R` 1.4 km: at a pilot or the line's trench,
  `Swarm.line_pts`); a halted formation's mass stands (`Swarm._herd_still_tick`, `--stilllog`); the zoom's
  own individuals (`Swarm._zoom_promote`, `--zoomlog`).
- QA jobs: `cw_holdpos`, `cw_holdpos_flank`, `cw_dcharge_line`, `cw_zoom_promote`, `cw_herd_still`;
  `radio_gating` checks the gate, CP's sheet and the calls to the flight.

**The second element** (`scripts/captain_element.gd`, `CaptainElement`, 2026-10-22; the Developer's 0.6.7
report #2, coast C seed 2307273102: "like refugees, captain's squad needs to be more proactive"). Before, in a
hold fight the whole flight flew on Kurenai's one point and the rookies held their flank spots round it,
engaging from `Wingman.ENGAGE_STANDOFF` (330 m): all three sat ~300 m back shooting Warrior-class at range (that
sortie's main fight: the player 43 kills, Kurenai 24, the rookies 5 / 5 / 4). Now, in a hold fight (the lead
`hold`, the pilot `fight`, stage main / comp / extra: the probe, the Grappler-class push, the breach, the
cut-off platoon, the flank, the second wave, the hold), Kurenai splits the wing: she holds the post with 01 and
the player; **Two and Three** (AI, both flying; co-op puts the humans in 04 and 03, so with a human in 03 and none in 01 / 02 the element is
**One and Two**: Kurenai's `_12` takes, 01's `st_cw_01_el_on_it` / `_rejoin`; any other mix of humans: no element) fly on a point of their own
(`Story.leader_for`; their usual HOLD / ENGAGE round it). Once a second (host), the job by priority:
- COVER (one of the two down / pinned / knocked flat / swarmed: the other stands over them, at once) and LOW (the
  Laser-class's open ground at their point: back on her at once, her `st_cw_ku_el_low`);
- LINE: a stretch of the army's trench being overrun (`Defences` sections: Tank-class in it x2, men lost
  lately, BETA at its parapet; pressure 2+) 450 m+ from her and within 1.8 km of the post: 70 m behind its parapet;
- LEAK: 3+ BETA through the line (within 450 m of a point 500 m behind the post's trench), not by her: run down;
- GRAPPLER: 2+ Grappler-class within 1.1 km of the post, not on her: 180 m off the nearest toward the trench;
- FLANK: a herd rolling in (edge within 2 km of the post) or standing within 1 km: 140 m off its side, level with
  its front half (the side nearer the pair; never into the mass or the lasers' open ground), drawing them out
  while she meets it head on; over when it's neither rolling in nor in contact (650 m) for 6 s, then that herd
  is left 60 s;
- WITH: back on her.
A job is held 12 s (from the take-up) before a higher one takes over, 100 s at most; then 8 s on her before the
next. Overwhelmed (18+ within 180 m of their point): halfway back to her till it thins. Under 18 % rounds: no new
job. The threat gone before they've taken the order up: stood down (nobody moved). **Orders** (ORDER PACE):
Kurenai gives it (`st_cw_ku_el_flank` / `_grapplers` / `_line` / `_leak`), Two acks (`st_rf_02_on_it`, REFUGEE's
"On it! Three, with me!"), both at the front of the story's queue (stale after 8 s); each wingman takes it up after
its turn (`Wingman.order`) AND only once every line of it is off the air plus a beat (`WingElement.took_check`:
re-checked even when OrderPace's MAX_WAIT releases a ticket whose words are stuck behind talk); back on her,
Two's `st_rf_02_rejoin`. **No buffs**: the machines are as ever; they fight closer, away from her. **Perf**: one
walk of the awake BETA a second for every query (`WingElement.scan`), the army's sections near the post cached per
post, the awake herds; per frame only the point's move; nothing in the swarm. **Shared**: `scripts/wing_element.gd`
(`WingElement`: scan, the lasers' open ground, the point's lead-from and fly, the take-up proof) is REFUGEE's
element's too. **Net**: host only; its lines reach the clients as the `"captain"` sortie event's `"say"`
(`SortieCaptain.from_net`): **NET_PROTOCOL 69**. `hold_pos_watch` doesn't count a wingman on the element's point.
**Voice**: the five orders recorded as one continuous take (`tools/voice/onetake.mjs` now takes radio line ids:
`STABILITY=0 node tools/voice/onetake.mjs ku_cwel=st_cw_ku_el_flank,...`), split (`onetake_split.py`), radio-treated
(`radioize.mjs`); take 23 of 8: all five PASS (6-9/10) in a relative listening QC against her approved combat takes
(the absolute fresh-context QC rejects her approved takes too), words checked against the scribe transcript. The
One-and-Two set (`st_cw_ku_el_*_12`) the same way, 12 takes over three sessions: no one take passed all five, so each
piece is the best-rated (6-9/10) from a one-take session (flank / grapplers / line take 44, leak take 34 trimmed at its
last word, low take 25). Gemini's ratings are noisy (the same installed clip scored 4 and 9 in two sessions; the
first set's take 23 re-scored 4-9): worth the Developer's ear. 01's two lines and REFUGEE's st_rf_02 / 01 pair lines
are subtitle-only for Zero wing voices (their Bella / Jessica takes were rejected); generated pilots speak them through
their stand-ins (`data/pilot_pool.json` map). Co-op checked by hand (`tools/sortie_test.sh -m together`, kitayama probe
seed 919, `--sortie-test-rtb=420`): the host's element is One and Two, the client hears every order and ack.
In-flight orders to her own numbers, as REFUGEE's `st_rf_01_pair_*`: no callsign `to`. **Logs**: CWEL lines (each
job and why, every 10 s on a job, each take-up with whether its lines were over, the summary); `--cwel=off` the old
flight; `--pace-audit` PACEAUDIT `el=` shows the job. **QA**: `cw_element_play` (the playtest roll),
`cw_element_probe` (kitayama probe / leak / hold), with `--cwel-verdict`: `CWEL VERDICT PASS` (a job taken, the pair's point 100 m+ from
her, no take-up before its words were over).
**Measured** (the A/B, 6 rolls at C, `--invuln --tough` for the test pilot only, element on vs `--cwel=off`, the kills
before the RTB): Two + Three 50.7 -> 103.3 a run (every roll up: 29 -> 59 on the playtest's, 24 -> 147 on the Kitayama
probe), the whole AI wing engaged 18 % -> 28 % of the hold fights' seconds, idle with BETA within 700 m 23 % -> 15 %;
01 and Kurenai about the same (21 -> 23, 57 -> 58), the test pilot's own 46 -> 27 (the pair takes its share); wingmen
KIA 0 -> 1 (01 in a Destroyer-class charge, not the element). Every take-up after its lines (0 early in 6 runs +
the co-op run); orders take ~10 s from the call to the move (her 6-7 s order, the ack, the beat).

## THE OTHER FLIGHT (LASERJAGD, built 2026-10-19)

The Developer: a second flight of four Type-89 Kagerou in LASERJAGD, fully AI, pushing up one of the other
routes and hunting Laser-class groups on its own; it shares the search, its kills count, it can fail.
`scripts/other_wing.gd` (`OtherWing`), its knobs in `data/sorties/laserjagd/other_wing.json`, CP's lines in
`data/radio_lines_otherwing.json` (`st_ow_cp_*`), Col. Kuze's briefing word `sj_b_ow_<callsign>`.

**A modifier, not a stage.** `SortieGen.roll` draws `subs.other_wing` (1 / 0) after every other draw, so no
other pick or sub-roll of a seed changes with it; weighted per grade (`"chance"`: C 0.3, B 0.35, A 0.35,
S 0.25). Forced: `--sortie-roll=...,wing:on|off` (the `wing` key is not a stage) or `--other-wing=on|off`.
It travels in the prime with the roll (**NET_PROTOCOL 54**). `SortieGen.compile` hands it to
`OtherWing.compile_into`: its route, its waves (before the grade's knobs, as every formation), the briefing's
step after the push (its route on the map in the allies' colour, Kuze's line) and a briefed fact
("SHIDEN FLIGHT: THE WESTERN SLOPES"). The broad front (`_wave_line`) leaves a gap where its route crosses a
rank too: its own waves are its crossing. `--sortie-validate` compiles every third combination with it on.

**Who.** Its FLIGHT CALLSIGN is the first of `"callsigns"` (SHIDEN, OBORO) that isn't the player's flight:
both are board choices, so every pool voice has their to- / from-clips and CP its to-clips (never ZERO or
HOTARU). Four pilots from `PilotGen.generate` (seeded by the roll; clear of the generated pilots flying in
the player's flight: no shared voice or callsign; not on the base's roster, never on the Hall), PILOT
CLASS by grade (`"classes"`: a VETERAN lead, PILOT / ROOKIE wingmen: outmatched by design). Slots 21-24 in
`Game.wing`: the BETA hunt them, the Laser-class burn them, the radar draws them in the other wings' pale
violet, the HUD's tags read SHIDEN-2  KESTREL; the roster shows one line (SHIDEN FLIGHT 3/4).
**Every flight-wide reading skips them** (`OtherWing.owns`): supply / bingo / winchester, the acting SL, the
wind-down's losses, the flight tally, the debrief's and the base log's losses, WEAPONS HOLD (its guns are
its own), the squad on the death record, the reloading frame, the after-action (slots past 4 never rolled).

**How it flies** (host; its own `Story.Lead`, `Story.leader_for`):
park (a second row behind the player's flight) -> launches `launch_after` s after the player's flight
moves -> transit to its crossing of the line (the line's point nearest its route) -> push up its route
(the route on the wave's side: of the routes not the player's, the one whose end is nearest the rolled
site), its waves woken within `wake_r` and rolled on it (re-aimed every second) -> find: an exact fix it
knows; vague / late: the search area; none: every site's search point, nearest first. Within `find_r` of a
living Laser-class while the player's flight is still searching it **finds them**: its lead's call, CP's
`st_ow_cp_found_<cs>`, and the player's FIND ends on it (`StorySortie._found`; Two's "Got them!" silenced:
it would be a lie) -> approach; with guns in the roll a hold `hold.r` short of the wave until the fire
mission (+`fire_after`) or the player's KILL stage, `hold.max` at most -> its lead's go (the order said
first: it goes in when it's out) -> attack: a ring on its share of the herds (half of them, at least one:
those nearest its route's end), the lead going for the Laser-class first (`Wingman.hunt_nest`), the ring
pressing in when no Laser-class has died for a while; its share down, it helps on the rest once the player's
flight is in the kill; **the last living group is always the player's flight's to take** before their KILL
stage (their hunt's own end) -> screen (standing off the wave) -> withdraw (the hunt done, the abort, the
player's EXIT) back down its route, over the line, down at its row and parked; out of the world (not drawn,
not simulated) once over the line and `retire.far` from every human.
The wave's herds within `surge.r` of it surge at it (as the march's do at the player's flight) while the
player's flight is away. A mate down / pinned / swamped near the lead: it halts over them on its legs
(`cover.max` s, then it leaves them). **It breaks off**: `broken` losses (2), stalled (`stall.n` BETA within
`stall.r` of a lead that isn't moving for `stall.max` s in all), bingo / dry; everyone lost: **lost**.
Its groups then fall to the player's flight (the kill stage hunts every living group).

**The radio** (sparse; the existing rules): its pilots speak the pool's categories in their own voices
(`PilotRadio.pick`: no repeats), as calls where it fits ("Taka-1, this is Shiden-1. Group down! Two
left!": its lead's count of the groups left over the net, the SL's tally from the other flight:
`StorySortie._kill_calls` stays quiet for a group of theirs); its chatter (contact, kills, hits, clingers)
one at most every `radio.gap` s and never over the player's flight's own story (tier 0); a death's own
scream always, the other trouble calls one every 7 s, a mate's grief for the first two; orders (the go, the
recall) said before they move. CP: across / contact (tier 0, only on a quiet air), found, a loss (once),
pinned / broken, back across the line; the wipe-out: CP calls them into silence on their own callsign
("Shiden, report! What's your status?!" ... "Report... Respond! Do you read?!", the after-action's
name-free bodies behind CP's `cs/cp_<cs>_to_*` clip), then "...We've lost contact with Shiden. All of them.
Every group left is yours." (`gone`, or `gone_late` after the hunt). Co-op clients hear the same lines (the
host's assembled parts over `Net.sortie_ev` "ow"). Takes: CP's 18 bodies (`node tools/voice/callsigns.mjs
bodies --prefix st_ow_`) and Kuze's two (`node tools/voice/briefing.mjs sj_b_ow_shiden sj_b_ow_oboro`), Gemini
QC PASS (`tools/voice/clip_qc.mjs`; redos: contact x2 too calm, loss read "ikkyuu", two stray syllables).

**Performance** (AI LOD; `--ow-lod-off` the A/B): kilometres from every human its machines step every 2nd
(> 1.2 km) or 3rd (> 2.6 km) tick with that many ticks' time (`Wingman.lod_every`), their prop strikes at
the same rate, and the BETA round them think at the swarm's further-off rates (`Wingman.lod_k` ->
`Swarm._tlk`: the think-rate LOD's distance multiplier per target, 1.5 / 2; up close every tick still).
Measured (headless `--cpuprof`, the same B roll, seed 4242, farp / valley1 / exact / conventional, 330 s of
mission): physics pass 1.94 ms/frame with it off, 2.52 on (+0.58: wingmen +0.30, swarm +0.13, weapons +0.07,
mission +0.07), 2.64 on with `--ow-lod-off`; in the kill stage (both flights fighting, the other flight near
the player: no LOD) 3.17 -> 5.57 ms. Uncapped headless fps 231 -> 204.
**Tuning seen** (`--invuln --tough` test pilot, the other flight real; 16 runs over C-S and both zones):
C 4/4 home with its group; B from 4/4 + a group to wiped out after two groups (coast) or broken with
none; A / S mostly broken (1 home) with 0-1 group; one S roll lost all four (the Hill 512 transit, fixed
since: it flies the start's own way out now).

**Multiplayer.** Host-run: its Wingmen's state goes out with every AI wingman's; clients draw RemotePilot
puppets in slots 21-24 (names, livery, the radar); `Net.sortie_ev` "ow": `say` (the parts of the host's
assembled line: the client joins the same clips), `ev` (a CP line), `alias`, `died`, `retire`, `init` (the
four pilots, from the host).

**Tests.** `--other-wing=on`, `--owlog` (its LOD changes, kills, surges), OTHERWING lines (phases, waves,
groups, losses, a status line every 10 s, OTHERWING SUMMARY at the end); qa_sweep `lj_otherwing_*` (B / A /
C / S / the coast, expect OTHERWING SUMMARY) and `mp_sortie_otherwing` (co-op). The map: a run with
`--ow-map=DIR/map` (its places and the zone's heights; `--owlog --wplog` for the tracks flown), then
`python tools/sortie/other_wing_map.py DIR/map --log run.log`.
`--follow-cam=21` follows its lead.

## SEARCH AND DESTROY (built 2026-10-19)

The Developer: *"build a search and destroy mission based in the new map, logic being the front lines have been
penetrated and beta are advancing further inland, this mission is a search and destroy"*. 1998: the Minamida Line
has fallen and the line has been broken again; BETA groups have leaked through it and are walking inland through the
farms and villages toward the towns, the evacuation road, the depots and the guns. Nobody knows exactly where they
are. The flight finds them and kills them before they get there. `data/missions/search_destroy.json`
(`"sortie": "snd"`, both zones), `data/sorties/snd/` written by `tools/sortie/gen_snd.py` (edit that, re-run it; it
also writes each zone's `"snd"` role table), the lines by `tools/sortie/gen_snd_lines.py` (`data/radio_lines_snd.json`
`st_sd_*`, Col. Kuze's briefing `sd_b_*`), the hunt itself in `scripts/sortie_hunt.gd` (`SortieHunt`, StorySortie's
`hunt`), laid out at the compile by `SortieGen._hunt_layout`.

| Stage | Variants (threat) | Briefed? |
|---|---|---|
| START | `pad` the airfield, the long way out (2) · `farp` the FARP, close to the breach (0) · `post` the forward post on the breach's flank (1) | yes |
| INTEL | `good` army observers: tight circles (r 900 -> 350), every ~70 s (0) · `vague` seismic and the odd sighting: r 1800 -> 600, ~105 s, half a circle's error (2) · `poor` the army net down: civilians and smoke, the first report 90-200 s in, r 2200 -> 800, one group never reported at all (3) | yes; no beats (its knobs go to the hunt) |
| GROUPS | `few` two groups of 200-260 (1) · `many` three or four of 130-180 (2) · `big` two, the first x1.5 with 15 % Grappler-class (3) · `lasers` two or three plus a Laser-class group (3 / 4 / 6 Laser-class by grade, a screen of ~80) (4) | yes (lasers is briefed as `many`: the Laser-class group is the surprise) |
| HUNT | `sweep`: the hunt (below) | - |
| TWIST | `none` (0) · `split` part of a group already destroyed broke away and has been walking since (2) · `leak` the line broken again: two more groups at the breaches furthest from the flight (3) · `convoy` an evacuation convoy (2 buses, a truck) drives the road out and a group is closing on it: escort it off (3) · `cutoff` an army unit (2 tanks, 2 IFVs) cut off with a group on it (2) | no (in flight) |
| END | `rtb` every group down: home (0) · `recall` the hunt's clock: after `recall_after` s of hunting CP recalls the flight, groups still loose or not (2) · `divert` a group hitting a position behind the flight (the guns, a depot, the FARP, the post): full speed there (3) | no |
| RTB | `home`; `rtb_abort` = bingo / winchester with groups still loose (FAILURE - WITHDRAWN) | - |

Plus the map (Kitayama or the coast) and the sky (clear 3, overcast 4, dusk 2, rain 1, fog 1: the sight range below).
1,080 distinct combinations per the B table (`--sortie-validate`: C 192, B 1,080, A 648, S 72, all clean).

**DIFFICULTY** (D greyed: "Search and destroy is never easy"; default B):

| Grade (tier) | Threat | Weights | The hunt |
|---|---|---|---|
| C (hard) | 2-7 | start farp 3 post 2 pad 1; intel good 4 vague 1; groups few 4 many 1; twist none 4 split / convoy / cutoff 1; end rtb 5 divert 1 | walk 3.2-4.0 m/s, 5-25 % of the way there already, groups x0.75, sight x1.15, no Destroyer-class, Laser-class recharge 18 s |
| B (harder) | 4-11 | start 2 / 2 / 2; intel good 2 vague 3 poor 1; groups few 2 many 3 big 2 lasers 1; twist none 2 split 2 leak 1 convoy 2 cutoff 2; end rtb 3 recall 1 divert 2 | 4.0-5.0 m/s, 15-40 %, x1.0, 3 Laser-class, recall at 840 s, Destroyer-class capped 2 % |
| A (brutal) | 8+ | start pad 3 post 2 farp 1; intel good 1 vague 3 poor 3; groups many 3 big 2 lasers 3; twist split 2 leak 3 convoy 2 cutoff 2; end rtb 2 recall 2 divert 3 | 4.8-6.0 m/s, 30-55 %, x1.15, 4 Laser-class, recall at 720 s, sight x0.95, BETA pace x1.05 |
| S (brutal) | 11+ | start pad 2 post 1; intel poor; groups lasers 2 many 1 big 1; twist leak 2 split 1 convoy 1; end recall 1 divert 1 | 5.6-6.8 m/s, 40-65 %, x1.3, 6 Laser-class, recall at 600 s, sight x0.9, BETA pace x1.08 |

### The hunt (scripts/sortie_hunt.gd)
- **The start**: off the pad / FARP / post and out to the hunting ground round the hills (`start_<x>_go`, the rtb way out);
  the clock, the reports and CP's tasking start there; the first hunt beat takes the lead from where it arrives.
- **The layout** (`SortieGen._hunt_layout`, seeded from the roll: every machine the same): each group gets a breach
  (different ones while there are), a spawn area behind it (never within `start_clear` 1.9 km of the start; a
  Laser-class group never within 2.9 km: LaserNet.SPOT_R), a target (kind-weighted: town 3, road 2, depot 2, guns 1.5,
  FARP 1.5, post 1; 1.8-7.5 km walk; a target already taken only at a fifth of its weight), how far along the way it
  is (`progress`), its speed and its report schedule (INTEL's sources, radii and errors). The twist's groups are laid
  out asleep; the convoy and the cut-off unit are real Allies groups from the start, off the BETA's prey list until the
  twist (`SortieHunt._hide_units`: a group walking past mustn't wipe out a unit nobody knows is in trouble yet).
- **Roaming**: each group's mass walks to its target (`Swarm.move_formation` every 0.5 s; past 4 km of every pilot every
  4th tick, four times the step: the march's throttle), asleep (not drawn, not simulated) until a pilot is within
  `WAKE_R` 2.6 km, **hidden** until found (`Swarm.set_hidden`: off the radar, the radar's rim ticks and the tactical
  map; a client doesn't wake a hidden formation because the host moved it). A pilot within `ENGAGE_R` 950 m turns it on
  the flight (Story._advancing, its mass stopping 300 m off; the individuals come on as ever); 1.6 km behind, it walks on.
- **Finding**: a pilot (the player, the AI wing, a co-op human) within the sight range with a clear line over the ground
  (8 height samples), any of it broken off hunting someone, or (a Laser-class group) LaserNet confirming it. Sight:
  clear 1,600 m, overcast 1,350, dusk 1,100, rain 950, fog 600, x the grade's `sight_k`. Then it's on the sensors and
  marked (a red bracket over it, "BETA GROUP 2 xN"), the finder calls it (`st_sd_0N_found`), CP says where it's
  going (`st_sd_cp_found_<kind>`), or for Laser-class CP's and the SL's warning cut in.
- **Reports**: on schedule a source (army observation post, police, civilians, seismic, a village burning: smoke over
  the farmstead it went through) gives a circle: where the group WAS plus the error. A newer report replaces the old,
  tighter. Circles on the minimap and the tactical map (amber, "CONTACT REPORT"). The group walks on: old circles go
  stale; the lead sweeping one with nothing in sight drops it ("Nothing here! The report's old, they've moved on!").
- **The lead** (an AI SL, host; a hunt beat's `"hunt": true`): the found group soonest to its target (the convoy's or the
  cut-off's attacker first, one killing people now next), NOE to 650 m short of it then a ring (280 m); with none found,
  the freshest circle; with none, the sectors in turn; with the convoy driving and nothing on it, alongside the convoy.
  The player's waypoint, marker, objective and key are the lead's choice (`Story.set_detour`, pilot-only). A hunt beat
  is `"no_follow"`: the player isn't called in or slaved: splitting off to search another circle alone is their call.
- **Destroyed**: a group down to 12 % (at least 6 left): the mop-up takes the rest; the SL calls it, CP counts on.
- **The cost**: a group within its target's radius x0.8: CP's call (`st_sd_cp_hit_<kind>`), the place's own voice (a
  girl in the street, the convoy driver, the guns, the FARP, the depot), the wing's (`st_sd_03_hit` / `02_hit`), a fact
  (KAMIYAMA HIT), smoke over it, casualties counted while it's there (100 s), then on to the nearest target not hit.
  The convoy lost (or vehicles lost), the cut-off unit lost: hits too.
- **The record**: the objective is every group destroyed and the flight not withdrawn. Anything hit: PYRRHIC VICTORY at
  best ("2 TARGETS HIT"); recalled with groups loose: FAILURE - WITHDRAWN - RECALLED - n GROUPS STILL LOOSE. The debrief's
  note: BETA GROUPS DESTROYED: 3 OF 4 - HIT: KAMIYAMA, THE CONVOY (~520 CIVILIANS AND SOLDIERS KILLED).
- **Radio** (keep it uncrowded): every hunt line goes through the story's queue (20 s life), each kind throttled (a
  report 25 s, swept 45 s, a group down 8 s, CP's count 20 s); only the Laser-class warning and the hits cut in.
- **Multiplayer**: the host runs it; `Net.sortie_ev` "hunt" once a second (each group's found / dead / awake, its centre,
  the circles, the hits, the fires, the waypoint and objective) and "hunt_fx" (a line to say). NET_PROTOCOL 56.
- Log: `HUNT` lines (setup, each report, find, kill, hit, twist, the lead's choice, every 10 s the state; `--hunt-log`
  every 5 s). Tests: `--hunt-idle` (the lead never hunts: the groups get where they're going), `--hunt-speed=k`,
  `--hunt-reveal` (every group found at the start).

### Voices
`data/radio_lines_snd.json` (68 lines, tools/voice/lines.mjs, eleven_v3, stability 0 for the combat acting, 0.4 the quiet
ones): CP (Lily), the wing 01 / 02 / 03 (generated pilots: `data/pilot_pool.json` map, their own barks), new speakers PO
(PREFECTURAL POLICE, Army (Shimura)), AW (OBSERVATION POST, Army (Ryusei)), DE (SUPPLY DEPOT, Army (Hirano)); the existing
CV1 / CV2 / CV4 civilians, DR the convoy driver, AO the cut-off armour, FD the guns, FP the FARP, PT the post. Col. Kuze's
briefing `sd_b_*` (HQ, Kuze (Masafumi)). Gemini QC (tools/voice/lines_qc.mjs): see the commit for the re-takes.

### Tests
`--mission=search_destroy --sortie-validate`; qa_sweep `sd_<zone>_<grade>` (each grade on both zones, the chain),
`sd_<zone>_real`, `sd_force_<stage>_<variant>` (every variant forced, each with the HUNT line that proves it ran),
`sd_cost` (`--hunt-idle --hunt-speed=3`: "the cost begins"), `sd_recall_loose` (recalled with groups loose:
"RECALLED - "), `sortie_validate_snd`, `briefing-search_destroy`, `mp_sortie_snd` (co-op: `tools/sortie_test.sh -m
together`, 150 s).

### Measured (2026-10-19, the autopilot: read it as relative)
- qa_sweep `sd_*` (36 jobs: each grade on both zones, every variant forced, the cost, the recall, validate, the briefing):
  36 / 36 OK, 0 script errors. Chains: C / B / A VICTORY on both zones (S: Kitayama PYRRHIC, 1 TARGET HIT, 3 LOST; the coast
  WITHDRAWN: WINCHESTER at the divert, ~1,600 BETA in six groups ran the flight dry). `sd_cost`: groups reach the evacuation
  road, the guns, the depot, then walk on to Minamida; `sd_recall_loose`: FAILURE - WITHDRAWN - RECALLED - 2 GROUPS STILL
  LOOSE. Real runs (the test pilot can die), B: VICTORY on both zones once the start's transit went round the hills (before,
  the autopilot flew into Hill 512 / the coastal range at 130-160 m/s: the `start_<x>_go` beat).
- Co-op (`mp_sortie_snd`): 4 PASS; the client compiles the same layout and gets the finds and reveals.
- Regressions: `sortie_validate` (LASERJAGD), `sortie_validate_captain`, `mp_sortie_together`, `mp_sortie_captain`, LASERJAGD /
  captain / refugee runs: OK, 0 script errors.
- `--prof` (headless, B, Kitayama, four groups and a second leak, 600 s): the hunt 0.01-0.03 ms a tick mean; one-off hitches of
  2-3 ms the tick a group is found (waking and unhiding its formation, the reveal, the radio) or the lead re-plans. The frame:
  median 3.32 ms, 1 % low 59 fps, 0.4 % over 17.5 ms (THE CAPTAIN'S WING's probe the same way: 3.83 ms). The log is batched
  (LogBatch): a print() is a ~2 ms flush headless.

### SEARCH AND DESTROY: what a zone must provide (for the new map)
The hunt is zone-agnostic: everything comes from the zone's role table, `data/sorties/zones/<zone>.json`. A new zone
needs the usual sortie roles plus a `"snd"` block. World metres, `[x, z]` (x east, z south: north is -z). Write them by
hand in the role table (as Kitayama's, the coast's and Asagiri's are, by `tools/sortie/gen_snd.py`'s `ZONES`), or add the zone to
`ZONES` and re-run the script. Then `--mission=search_destroy --sortie-validate` and add the zone to the template's
`"zones"`.

**The usual roles it uses** (a builder zone derives these from its role points; docs/zone_builder.md):
- `start.pad`, `start.farp`, `start.post`: each `{x, z, yaw, ground, name}`: where the flight starts (all three: START
  rolls them). On our side of the line.
- `rtb.pad`, `rtb.farp`, `rtb.post`: the way home from the hunting ground to each start, the start itself not in it.
- `front.line` (the line's points, for the briefing map; a broken line is fine), `front.front_dir` ([dx, dz] toward the
  enemy).

**The `"snd"` block:**
- `breaches`: 3 or more. `{"id", "name" (the briefing's label: "BREACH: THE ROAD"), "at": [x, z] (on the line where it
  broke), "spawn": [[x, z], ...] (1-3 areas 700-1,200 m behind the line on our side, open ground, where the leaked groups
  are when the sortie starts; at least 1.9 km from each start, or the layout moves them along)}`. Spread them along the
  line: a second leak comes through the one furthest from the flight.
- `targets`: 5 or more, what the groups walk to. `{"id", "kind", "name", "name_ja", "at": [x, z], "r" (m: within 0.8 r
  the group is there and the cost begins), "pop" (the people there: the casualty count)}`. Kinds: `town` (the towns and
  villages: the main targets), `road` (a point on an evacuation road where the refugee column is), `depot` (a supply
  depot), `guns` (the corps artillery), `farp` (a FARP), `post` (a supply post / garrison). 1.8-7.5 km from the breaches'
  spawns (a group picks within that walk); at least two towns; a road; one of guns / depot / farp / post (the END divert
  picks from those). Towns and roads on the new map: its real towns and road network.
- `roads`: 1 or more evacuation roads (the TWIST convoy). `{"id", "name" ({road_name} in the convoy's objective),
  "name_ja", "pts": [[x, z], ...] (on the road, from the town near the front to the rear: the convoy drives first to last;
  5-7 km; the points the road's own, the bus drives them straight), "threat": [x, z] (the side the attacking group comes
  from: it starts 1.4 km off the road's middle toward it)}`.
- `sectors`: 3-5 search sectors over the rear the groups roam through (the lead sweeps them with no report to go on; the
  briefing map shows them). `{"name" (SECTOR WEST...), "c": [x, z], "r": m (1,300-1,700)}`. Together they should cover
  the ground between the breaches and the targets.
- `cutoffs`: 1 or more places an army unit can be cut off (the TWIST cutoff: 2 tanks and 2 IFVs spawn there).
  `{"name" ({cutoff_name}), "name_ja", "at": [x, z] (open, flat ground: the unit parks there all sortie), "from": [x, z]
  (the way the group comes: it starts 900 m out toward it)}`.
- Ground: every place on the map (not in the sea, not off its edge); spawns, cut-offs and road points on open ground.
  The groups walk straight lines (masses don't path round hills), so a river between a spawn and a target is crossed;
  a high ridge between them is walked over, slower to look at but no different in play.
- Check: `tools/sortie/lj_probe.gd`-style placement isn't needed; run `--mission=search_destroy --sortie-roll=zone:<zone>
  --auto=story --invuln --tough --hunt-log` and read the HUNT lines (where each group starts, where it heads, the lead's
  sweeps), then `--hunt-idle --hunt-speed=3` (every target reachable: "REACHED").

## THE NEW STRAINS across the sorties (2026-10-23)
The Developer: *"throw in the new beta strains: heavy laser class (ship killers), fort class (these on the higher /
highest difficulty and used sparingly), across sorties"*. The Heavy Laser-class (scripts/heavy_laser.gd) and the
Fort-class (scripts/fort_class.gd), until now only in debug scenes, come in the modular sorties' rolls.

- **The roll** (`SortieGen.strain_roll`, data/sorties/strains.json): a sub-roll `strain` (none / heavy / fort / both, at
  most one of each: never two Fort-class), drawn after every other pick and sub-roll (no existing seed's roll changes),
  with `strain_side` (which side of the line) and `strain_j` (its seeded wander). `--sortie-roll=...,strain:heavy|fort|both|none`
  forces it. It travels in the prime (NET_PROTOCOL 74): every machine compiles the same.
- **The odds** (per type and DIFFICULTY grade; a grade not listed: never):

  | type | B | A | S |
  |---|---|---|---|
  | LASERJAGD | heavy 10 % | heavy 24 %, fort 5 % | heavy 30 %, fort 10 %, both 5 % |
  | SEARCH AND DESTROY | heavy 8 % | heavy 20 %, fort 6 % | heavy 28 %, fort 12 %, both 5 % |
  | REFUGEE EXTRACTION | heavy 8 % | heavy 24 %, fort 4 % | heavy 32 %, fort 10 %, both 4 % |
  | THE CAPTAIN'S WING | (C: heavy 6 %; B / A / S rows ready, those grades not offered yet) | heavy 22 %, fort 5 % | heavy 28 %, fort 10 %, both 4 % |

  D and C never (but THE CAPTAIN'S WING's C, its top grade today, rarely). Checked by `--strain-odds` (main.gd ->
  tools/sortie/strain_odds.gd: 400 seeds a grade, within a binomial margin; a compiled roll has its strain placed, its
  fact and its briefing step): STRAIN ODDS PASS, job `sortie_strain_odds`.
- **Where they stand** (a role place + `ahead` m toward the enemy along front_dir + `side` m along the line, mirrored by
  `strain_side`, + up to `jitter` m): LASERJAGD the Heavy Laser-class beside the nest (`nest.c`, 1.1 km along the line, 350 m
  on), the Fort-class 900 m short of it; SEARCH AND DESTROY / THE CAPTAIN'S WING out past the line (`front.c` +2.6-2.8 km /
  +0.9-1.3 km); REFUGEE the Heavy Laser-class on the town's high ground (`town.high`: at Minato the headland over the bay),
  the Fort-class out on the main way in (`town.axes.main.fire`). The compile can't see the water (the lounge compiles
  before the map loads): main.gd walks a place in the sea back toward the story's start until it's dry (`_strain_dry`, the
  same on every machine).
- **Briefed** ("HEAVY LASER SIGNATURE REPORTED" / "FORT-CLASS SIGHTED", a fact on the board): Kuze's step after the
  type's own (sx_b_heavy, by sea sx_b_heavy_ships: "if it gets a ship in its sights, the whole ship goes down"; sx_b_fort),
  a red area round where it's *reported* (its centre off the true place by up to a third of its radius).
- **In flight** (scripts/strain_watch.gd, StorySortie's, every machine, the host's say over sortie_ev "strain"): the
  Heavy Laser-class confirmed at its first charge or a pilot of the flight within 3.6 km (CP st_sx_cp_hl_spot, by sea
  st_rf_cp_hl "it's targeting the ships! Kill it, top priority!"; the SL st_sx_01_hl "don't climb, keep to the ground");
  the Fort-class at 2.6 km or awake (st_sx_cp_fort_spot "go for the knee joints!", st_sx_01_fort); the ticker's fact
  ("... CONFIRMED"), its red mark and name on the maps (Hud.line_marks "strain"), its brackets at any range
  (HeavyLaser.marked); CP's word when it's killed (st_sx_cp_hl_dead / st_sx_cp_fort_dead).
- **The ship killer** (REFUGEE by sea, `HeavyLaser.ship_src` = the evacuation's EvacPressure): from 100 s into the
  evacuation a ship in its sight is the target it wants after a TSF above the deck (the most aboard first): a 12 s charge
  (the warning and the bar on every HUD, "HEAVY LASER-CLASS CHARGING ON SHIP n - HIT IT!", CP the first time), 30 damage
  into it meanwhile spoils the shot (it vents, 20 s), else the beam and the ship goes down with everyone aboard (settling
  by the stern, listing, under: the next for its berth comes in), 160 s before the next (at 110 s an unchallenged one sank
  six of a sortie's eight). Its charge's warning: everyone's screen. (The AI wing doesn't fight it: it's the humans' job,
  the flight keeps the herd off them.)
- **The deck is the AI's law too**: a confirmed Heavy Laser-class's deck (30 m, a NOE machine's top) is the DISPLAYED ceiling
  wherever its eye can see (LaserNet._ceiling: the HUD's CEIL and what the AI wing keeps under; its sight cached on a 120 m
  grid per Heavy Laser-class, the ground doesn't move). Before that (wingmen hopping over the town were burned from 2.7 km:
  two of three lost in one test). A sortie's first charge not before 60 s ("first"): the flight's way in.
- **The Fort-class in a sortie**: asleep (standing, breathing) until a pilot is within `wake_r` (2.4-2.6 km), then it walks
  at the nearest as in its debug scenes. **Networked now** (it was host-only): the host's place, state, target, legs and
  death every 0.2 s (fx "ft"); a client's rounds, cuts and splash on it go to the host (fx "fthit"); its blows land on
  another human's machine (fx "ftk": impaled / slammed); a client's pilot is prey.
- **Cost**: one of each at most, drawn on their own (VAT packs, far stand-ins). `bench_lj_hold_strains` (the hold-wave
  benchmark with `strain:both`) against `bench_lj_hold`: see Measured.
- **QA**: `sortie_strain_odds`, `lj_strain_heavy`, `sd_strain_fort`, `cw_strain_heavy`, `refugee_strain_both`, `refugee_hl_ships`,
  `mp_refugee_v3` (a Fort-class in co-op), `bench_bench_lj_hold_strains`; every `--sortie-validate` compiles the strains in
  three of four combinations.

## THE DESTROYER BUDGET, THE GENERAL ATTACK, THE CONVOY'S AMBUSH (2026-10-25)

The Developer's playtest (LASERJAGD, coast, A, seed 901723055): *"all the destroyers are after me at this point, they
should proceed with a general attack not ALL chase me"*; *"there are FAR TOO MANY DESTROYERS by an insane margin. A
destroyer charge as a large wave can be there, but not EVERY single wave"*; *"a normal wave has only a HANDFUL: roughly
2-5"*; holding the line *"there is no line, because it's totally swarmed by a gazillion destroyers"*; *"why does the
convoy ALWAYS get ambushed by Grapplers"*.

**Where the Destroyer-class came from.** Every one is a formation's `mix` share x its `count` (`Swarm`: `int(count x
share)` per kind): the modules' waves (LASERJAGD's push / front / hold / help waves 6-8 %, the nest 3 %, THE OTHER
FLIGHT's 7 %; REFUGEE's main and flank waves 5 %, its charges 25-45 %, the bridge 80 %; THE CAPTAIN'S WING's 4 %, its
charges 34 %; SEARCH AND DESTROY's groups 1-5 %), scaled by the grade (`beta.count`, `beta.groups`, `beta.mix_cap`, which
only LASERJAGD's C and B and the lower grades elsewhere had: A and S had no cap at all), REFUGEE's `ev_dd` pack (100 %,
2-4). Nothing else adds any: the strains don't, the story's `story_bring` only moves one already there, the vanguard
rule only sends the ones a formation has. With 300-450 BETA a wave, 7 % is a wall of 21-32 in **every** wave.

**Before** (`--destroyer-census --census-raw`, 40 seeds a grade; per sortie mean (max) | per wave mean (max)):

| type | grade | per sortie | per wave | waves over 5 |
|---|---|---|---|---|
| LASERJAGD | C / B / A / S | 10 (24) / 71 (104) / 182 (241) / 246 (312) | 3.8 / 11.3 / 24.2 (36) / 30.0 (63) | 7 / 91 / 97 / 100 % |
| REFUGEE | D / C / B / A / S | 13 / 22 / 51 / 100 / 126 | 2.5 / 3.8 / 7.7 / 13.8 / 16.7 (28) | 0 / 23 / 85 / 86 / 87 % |
| CAPTAIN'S WING | D / C | 10 (25) / 37 (89) | 3.9 (20) / 12.2 (53) | 14 / 41 % |
| SEARCH AND DESTROY | B / A / S | 6 / 8 / 11 | 1.6 / 1.9 / 2.5 (10) | 2 / 6 / 6 % |

**The budget** (`SortieGen._destroyer_budget`, the last word on every compiled sortie's formations, every type):
per WAVE (a group, its formations together) a handful, each wave its own number from two under the grade's up to it
(`D_BUDGET` "wave": D 2, C 3, B 4, A 5, S 5); each one over comes back as two smaller BETA (55 % Tank-class, 30 %
Soldier-class, 15 % Grappler-class): the wave keeps its weight, the line still there to hold and plenty to shoot. A
CHARGE (a wave built as one: 15 % Destroyer-class or more) is the sortie's **set-piece**: only the first in stage order,
kept a wall on the grade's odds (D 10 %, C 20 %, B 40 %, A 60 %, S 75 %; at most 10 / 14 / 18 / 24 / 28 strong), marked
`d_charge`; otherwise it's a wave like the rest. With no charge rolled, on the grade's `promote` odds (B 10 %, A 25 %,
S 40 %) one of the type's `d_budget.wall_groups` (LASERJAGD: the crossing waves, the line assaults, the help wave; never
a hold wave or the nest) keeps its full Destroyer-class: the occasional wall. A grade's own `d_budget` overrides. Hold
waves: only their Destroyer-class share changed (to the handful). LASERJAGD's help wave 400 -> 480 (without its
Destroyer-class it was cleared ~5 s sooner, before the relief flight came: `lj_relief_B`). Seeded: every machine compiles the same; no wire change.

**After** (`--destroyer-census`, 120 seeds a grade):

| type | grade | per sortie | per wave (max) | set-piece in |
|---|---|---|---|---|
| LASERJAGD | C / B / A / S | 5 / 20 / 33 / 41 | 1.8 / 3.0 / 3.9 / 4.0 (5) | 0 / 10 / 28 / 46 % (biggest 15 / 23 / 28) |
| REFUGEE | D / C / B / A / S | 8 / 12 / 26 / 42 / 50 | 1.4 / 2.0 / 3.0 / 4.0 / 4.0 (5) | 10 / 27 / 52 / 68 / 82 % |
| CAPTAIN'S WING | D / C | 4 / 7.5 | 1.4 / 2.0 (3) | 3 / 13 % |
| SEARCH AND DESTROY | B / A / S | 5 / 8 / 10 | 1.3 / 1.7 / 2.2 (5) | - |

**The general attack** (`Swarm._d_goal`, THE GENERAL ATTACK there): the vanguard's goal was the nearest of the pilots
and the line within 1.4 km, so once a pilot was nearer than the line every Destroyer-class in reach (and every one broken
off without a claim, re-armed each pass) ran at that one pilot. Now each presses the objective by its own lot (fixed
by its id): the nearest line point or allied unit (the trench, the depot's / town's units, the trucks); 1 in 5 (1 in 3
in the open field, with no objective in reach) goes for the flight instead: a pilot drawn by its lot among those in
reach (spread over the flight, not the nearest), aiming at its own spot 50-140 m round it; the rest with no objective
keep with their herd, which marches on its own objective. Close in, the attention budget still lets 1-2 a pilot peel
off at it (`ATTN_CAP`). A goal someone else gave it (the town's streets: `evac_pressure`) is no longer dropped when its
lot is the herd (`c["lps"]`: the vanguard's own goal).

**The convoy's ambush** (`SortieGen._convoy_ambush`): the root cause, every resupply pack (EXIT resupply, shotdown)
carried one fixed `resupply.convoy.ambush`, and `Resupply._ambush_tick` fires whenever there is one: the same 60-strong
pack (15 % Grappler-class) sent at the trucks every time they were 40 % up the road. Now it's rolled per sortie
(seeded): whether (D 12 %, C 20 %, B 30 %, A 40 %, S 50 %; none and the convoy gets through unless the fight finds the
road), what (leakers 4, a Soldier-class pack 2, a few Grappler-class with an escort 1.5, the old mixed pack 1, at A / S
one Destroyer-class that broke through with its runners 1), where (BETA that slipped through the line: on the front's
side of the road, off a stretch 30-70 % of the way in, lying up 280-460 m off it, sprung a fifth of the road before the
trucks get there). `--convoy-ambush`: one every time (tests).

**No pop-in** (report 2026-10-25 15-33-28 #6, coast B seed 1703121201, *"destroyers appeared out of nowhere here"*): a
sleeping formation isn't drawn, and the story's `advance` with a "from" puts it that far out from its target in one step
(the hold waves 1,100-1,300 m out from the line). The flight had gone 650 m out from its post to meet the last wave (the
intercept), so the wave was put down ~450 m off it, its Destroyer-class front 190 m off: there in a blink. Now
`Swarm.clear_spot` (the story's `wake` and `advance`-from, every type) pushes the spot on, away from the target, until
the formation's near edge is 1,200 m from every human: it comes in from over the horizon. On that seed two of the three
hold waves were being put down close (one 336 m off); now none.

**The checks, on the Developer's seeds**: `DGOAL CHECK` (`--dgoal-check`: once a second, the Destroyer-class broken off
within 1.4 km of a human, and how many of them are after a human: a claim, or a vanguard goal on one; at most 35 %) and
`POPIN CHECK` (a formation drawn, or put down, inside 900 m of a human). Coast A seed 901723055: 23 % (41 % with
`--dgoal-old`, the old nearest-pilot rule: FAIL). Coast B seed 1703121201: POPIN PASS (FAIL with `--pop-clear=off`).
Jobs `lj_dev_magnet`, `lj_dev_popin`.

**QA**: `destroyer_census` (`--destroyer-census --n=150`: fails on a non-set-piece wave over 5, two set-pieces in a
sortie, a set-piece over 40; prints the convoy ambush odds and make-ups per grade). One sortie's waves:
`--destroyer-census --census-one --mission=hunt_laser --sortie-seed=<n> --sortie-grade=<g> --sortie-roll=<...>`.
