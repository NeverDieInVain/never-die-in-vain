# The AI wing: picture, watchdog, decision, movement limits

The Developer approved this on 2026-11-07: "ok start work on it let me know when done and ready for me to test".

## Why

Most of the Developer's bug reports are the wing doing something no pilot would:
- flying into Destroyer-class;
- hairpin turns and slowing down over BETA;
- 01 sitting out a mission after losing his legs;
- the flight recalled with full pintles.

Each one was patched, and new versions kept appearing. The behaviour was a pile of separate rules in
`scripts/wingman.gd` (plus `kill_doctrine.gd`, `story_sortie.gd`, `other_wing.gd`, `line_posts.gd`). Each rule
looked at the world for itself, and they clashed.

This is a rebuild **in place**, one piece at a time, keeping the behaviour that works. Nothing was rewritten from
scratch: months of the Developer's tuning live in that code.

Read first, as for any wing work: `docs/MISSION_RULES.md`, `docs/laserjagd_v2.md` (the kill doctrine),
`docs/hard_dash.md` (the AI's dash).

## The four pieces, in order

### 1. The picture (`scripts/wing_picture.gd`, `WingPicture`)

Each wingman builds one short summary of its situation once a think (every 0.3 s, `Wingman.pic`), right after
`_scan` and `_check_calm`:
- the threats: the nearest BETA to it and its lead, the nearest one its guns could engage, the crowd round it,
  Destroyer-class on its line or charging it, the tall body it's answering (`_dza_mode`);
- the sky: the laser ceiling over it, the room under it, whether a Laser-class has it in sight;
- itself: rounds in the hands, on the pylons and the 120 mm, dry or not, propellant, thrust, hull, legs;
- the flight: wingmates up, wingmates in trouble (down, pinned, swamped) and the nearest of those;
- the order: fighting or in formation, weapons free, a post, rearming, going home, panic, doctrine, the story beat.

It is cheap: nearly every field is a value the think already worked out. Its only walk of its own is over the
flight (a dozen machines). Nothing in it runs per frame.

Rules then read from the picture instead of querying the world themselves. Moving a rule onto it must not change
that rule's behaviour.

Rules reading it so far:
- the dry rule (`Wingman._dry_think`: dry, the room under the ceiling, the tank, the thrust);
- the watchdog (all its checks);
- the decision step (below).

### 2. The watchdog (`scripts/wing_watch.gd`, `WingWatch`)

One shared monitor in every mission. `main.gd` ticks it after the wing's updates (host only). Every 0.5 s it reads
each AI wingman's picture. Each catch is one episode: a `WINGDUMB` line when it starts, counted once.

Where the counts show:
- the player's bug report, at the end of the WING section ("WATCHDOG ...");
- a `WINGDUMB SUMMARY` line at the end of any `--quit` test run.

The checks:

| Check | What it catches |
|---|---|
| RAM | A body contact with a Destroyer- or Grappler-class it flew into at speed (30 m/s+ of its own, not swamped, not down). |
| IDLE | Weapons free, rounds left, BETA within 300 m (its pick's own reach round it), and no round fired for 6 s in reach. The line lists why its guns held (react, aim, arc, nosight, bore, notarget) and how often its target switched. |
| SLOW | In NOE within 400 m of BETA and under 60 % of its lead's speed, or under 25 m/s whatever the lead does, for 2 s (MISSION_RULES 2). |
| WIDEARC | A skilled pilot (PILOT CLASS hd 0.6+: VETERAN and up) with the tank and units for it, in NOE formation flight with its slot behind it for 1.5 s, flying the big arc when THE TURN BURN was the obvious move. A deliberate sharp turn is never flagged; the route's own hairpins are FlightNav's PATH AUDIT. (This replaced a HAIRPIN check on 2026-11-07, after the Developer said sharp turns are fine.) |
| SATOUT | Able to fight (armed, flying, weapons free, no post to hold) with BETA within 800 m, and for 60 s no round fired and no 100 m nearer the fight. |
| DEADTGT | Its order's focus (OtherWing's hunt, THE SEAWALL's rear job) is dead. |
| ORBIT | It has a post to hold and is circling off it at speed in NOE for 10 s (MISSION_RULES 2.2). |
| DRYIDLE | Out of rounds, standing on the ground, BETA within 400 m (MISSION_RULES 5.1). |
| HOMEARMED | Counted apart, not a fault: a legless pilot going home (the 2026-11-03 rule) with rounds still to fire. |

`--wingdumb-quiet` keeps the counts and drops the lines.

Debug-scene triggers for tests (`scripts/debug_scenes.gd`):
- `ammo` sets a wingman's load (`rifle`, `mags`, `cannon`, `he`);
- `wingdumb` prints `WINGDUMBTEST <scene> <tag> PASS | FAIL` against `max` / `min` counts per check.

### 3. Measuring: the Developer's seeds

The replays (a few minutes each, the player on `--auto=story --invuln`, the wing mortal):
- `--mission=hunt_laser_v2 --sortie-tier=brutal --sortie-grade=A --sortie-seed=3887067618 --sortie-roll=zone:coast,start:farp,push:contested,arty:guns,kill:assault,exit:hold,rtb:home --quit=360`
- `--mission=hive_landing --sortie-tier=hard --sortie-grade=C --sortie-seed=885678994 --sortie-roll=zone:hive_naval,start:carrier,beach:guns,supply:drop,push:counter,rtb:fleet --quit=360`

Both come from `player-debug_2026-11-07_19-08-50.txt`.

Baseline (before any behaviour moved; the first IDLE measure counted from the last round, not from BETA coming into
reach, so its first catch of each pilot was false):

| Seed | Total | RAM | IDLE | SLOW | HAIRPIN | SATOUT | DEADTGT | ORBIT | DRYIDLE |
|---|---|---|---|---|---|---|---|---|---|
| LASERJAGD 3887067618 | 37 | 8 | 25 | 4 | 0 | 0 | 0 | 0 | 0 |
| BEACHHEAD 885678994 | 49 | 9 | 28 | 12 | 0 | 0 | 0 | 0 | 0 |

With the watchdog as it stands (IDLE within 300 m, counted from BETA coming into reach; SATOUT 800 m, not on a post;
the replays aren't deterministic, so two runs each). Before = the commits before step 2; after = 227abfefe.

| Run | LASERJAGD total | RAM | IDLE | SLOW | BEACHHEAD total | RAM | IDLE | SLOW |
|---|---|---|---|---|---|---|---|---|
| before, run 1 | 11 | 7 | 1 | 3 | 21 | 6 | 4 | 11 |
| before, run 2 | 10 | 6 | 3 | 1 | 22 | 7 | 1 | 14 |
| after, run 1 | 9 | 5 | 4 | 0 | 10 | 3 | 3 | 4 |
| after, run 2 | 10 | 5 | 5 | 0 | 10 | 5 | 2 | 3 |

(WIDEARC, SATOUT, DEADTGT, ORBIT, DRYIDLE: 0 in every run after.) BEACHHEAD's count halved, mostly SLOW. LASERJAGD's
SLOW went to 0; its RAMs (the strike's NOE passes over Destroyer-class, mostly ROOKIEs: THE TALL BODY's skill-based
read, kept as the Developer asked) and its IDLEs (mostly ROOKIEs with nothing inside the NOE arc) barely moved.

### 5. The movement limits (`Wingman._move_limits`, after the move step, every frame)

Whatever the move step chose (formation flight, the fight, HOLD / ENGAGE, the retreat, the way home), the same limits:
1. **Never into a body.** THE TALL BODY IN THE PATH (`_dza_think` / `_dza_steer`, commit 5f2ab97de) now also runs in jump
   mode: the jink round it, the hop over its back (in `_vertical`), the last resort over the cap. On BEACHHEAD's seed
   the RAMs were jump-mode machines at 60-200 m/s flying into Grappler-class.
2. **Sharp turns the player's way, not big looping arcs.** The Developer, 2026-11-07: "they can hairpin if the
   situation is suitable, use q+D, double S to brake, alt + dash as well, depending on their skill, so they dont just
   fly around in big looping arcs all the time". THE TURN BURN: in NOE formation flight with its slot well behind it
   (120 degrees off its course, 150 m+ away, at 70 m/s+) a pilot may whip the hull round (the rotation burn: 180 in
   `PilotMech.PIVOT_T`, 85 % of the speed kept, `PIVOT_PROP` of the tank), fly on backwards with the units braking it,
   boost out the new way (90 m/s^2) and rejoin. At most 3.5 s, 4 s between them, never under 15 % propellant. Skill
   decides: from hd 0.3 up, the chance a think rises from 15 % to 85 % with hd; a ROOKIE (hd 0.15) flies the arc.
   The jump-mode rotation burn (`_turn_hull`) now costs the player's `PIVOT_PROP` too (it was free). The hard dash
   is unchanged (docs/hard_dash.md).
3. **Never slow near BETA** (MISSION_RULES 2). In NOE with a live BETA within 400 m: never under 60 m/s, or 85 % of
   its lead's speed if that's more, picking up at 60 m/s^2 (the player's Shift). It keeps its course and comes round
   to its slot at speed. Not during a turn burn (MISSION_RULES 2.6).

The vertical limits stay in `_vertical`, run straight after: the laser ceiling's cap (`_laser_cap`, the kill
doctrine's floor), never under the ground, the hop over a body's back. `--wing-limits=off` gives the old movement
for before / after tests. `--turnburn-log` prints TURNBURN lines.

Debug scenes (each fails with `--wing-limits=off` and passes without):
- `wing_rejoin_slow`: the wing rejoining you in NOE past a held herd (SLOW 0);
- `wing_jump_bodies`: ACEs in jump mode under a 12 m cap with Grappler-class in their way (RAM 0; new trigger
  `wingcap`);
- `wing_turn_burn`: you turn about at speed (new trigger `reverse`); the VETERAN and ACE take the turn burn, the
  ROOKIE flies the arc (WIDEARC 0).

### 4. The decision step (`scripts/wing_decide.gd`, `WingDecide`)

One place where a wingman chooses, each option scored from its picture, skill (PILOT CLASS "hd") shaping it.
Behaviours move in one at a time, worst first; what hasn't moved still lives in Wingman's own rules.

Moved so far:
- **Shooting what's in reach (the IDLE fix).** The watchdog's IDLE lines on both seeds said "switch 10, react 10": the
  target changed every half second and each change restarted the pilot's reaction time, so it never fired. A forced
  NOE fly-past (`wing_keep_target`) showed why: at NOE speed the Tank-class beside it left the guns' arc in 0.4 s, the
  next one along was picked, and so on. Three choices fix it, all in `WingDecide`:
  - `noe_ahead`: in NOE, a target ahead along the hull scores up to 880 more (2.2 a metre, 400 m at most): it stays in
    the arc long enough to shoot.
  - `react_k`: a new target within 35 degrees of where the guns already point is walking the fire, not a new sighting:
    its reaction time x 0.6 (green) .. 0.25 (the best).
  - `keep_target`: the one it's on, in sight, is always weighed (a herd's sampled pool used to drop it at random) and
    kept unless another is worth 40 x hd more on top of the old stick bonus (a Laser-class, a mate's attackers and a
    close Grappler-class all clear that).
  `--wing-keep=off` gives the old pick. `--wingpick-log` prints every target change (WINGPICK).
- **The supply choice** (`WingDecide.supply`): home (the legless rule, always first), withdraw (nothing left to fight
  with, or dry under a low ceiling / short of propellant), hold (dry under an open sky: up over their reach), rearm
  (sent to a supply), fight. The same rules as before (`_maybe_break`, `_dry_think`), now one scored choice reading
  the picture: rounds in the hands, on the pylons and the 120 mm all count, so a pilot with full pylons and empty
  hands fights on.

Debug scenes:
- `wing_keep_target`: a NOE fly-past of held Tank-class (IDLE 0; fails with `--wing-keep=off`);
- `wing_dry_choice`: empty hands with full pylons fights on; then empty pylons under an open sky goes up (PANICTEST,
  new check key `dry_up`).

Balance note: the wing now fires on fly-pasts where it used to hold its fire, so it kills more on NOE runs (the
LASERJAGD strike's passes, BEACHHEAD's beach runs). That is fixing stupidity, but the Developer should feel whether
LASERJAGD (locked at 4851af92) got easier.

### THE FLIGHT LEAD'S ORDERS (`scripts/lead_orders.gd`, 2026-12-22)

A human flying as lead can order the AI of their own flight on the radio wheel (6 > 0 > 0). No order is the default and
changes nothing. An order moves nobody itself: it gives a wingman a lead to fly on (`order_lead`), a spot on it
(`order_flank`) and how far from that spot its own fight may take it (`order_push`; with no order 160-420 m). HOLD /
ENGAGE, formation flight and the limits do the rest.

| Order | Lead | Spot | Reach |
|---|---|---|---|
| FOLLOW ME | the human | 70-75 m either side and behind | 70 m |
| DEFEND THAT POINT | a point flown there (`WingElement.fly`) | 50-55 m round it | 70 m |
| STAY IN FORMATION | the human | its NOE slot | 0; no blade fights |
| SPLIT IN TWO | THE PAIRS, drawn in (`SPLIT_*` in wing_pairs.gd) | second element 150 m across from the lead, 190 at most; each wingman 45 m from their lead | 80 m |

- **Comes before an order:** a supply trip, a panic or withdrawal, going home, a mission's own post, hunt, focus or other
  lead, the kill doctrine. The order picks up again after. Rescues, the pod carry, dodges and the laser ceiling run as
  ever under it. A LINE POST is the exception: the order lifts it, and it's given back when the order ends.
- **Ends:** a new order, NO ORDER, the lead dead or out of the machine, the flight sent home. DEFEND also ends with the
  point in a Laser-class's sight for 2 s, or the lead 2500 m from it.
- **An overrun point:** 30+ BETA within 120 m and they hold 200 m short of it, on the lead's side, till it's under 15.
- **When they go:** 0.5-0.9 s after the last word of the call (its voice, not the subtitle, which stays up 2 s more), then
  one by one: the first about 1.1 s after the call, the last about 1.6 s. The call itself is ~4 s with the callsigns. An
  order given over a story line, CP or another call waits for the air first, 10 s at most.
- **In NOE** SPLIT IN TWO is one formation on the lead, as THE PAIRS always are.
- **Cost** (2026-12-22, headless): 3-8 us a frame, DEFEND 23-45 us, with 3 or 7 AI; nothing with no order.
- Tests: `--lead-order=<mode>@<s>[:<right>:<ahead>]` (you lead, whatever your slot), `--lead-order-log`, `--lead-order-cost`.

### 5b. The Destroyer-class's crest: saved rounds and the flank (2026-11-27)

The Developer's playtest 2026-11-27, report #12: "aces are shooting ad destroyers head on probably ab it too much, more
flanking? or not wasting bullets". Two halves, ACE and KENSEI only (`Wingman.CREST_SAVE_CLS`), every mission:
- **Not wasting bullets** (`Wingman._crest_waste`, in the pick): she never picks a Destroyer-class she'd hit inside its
  frontal arc (`Swarm.frontal`, 65 degrees either side of its nose) unless it's charging with a pilot in its lane, it's
  the order's focus, or she's berserk. WingWatch doesn't call that IDLE.
- **More flanking** (`Wingman._cf_think`, every think after `_tac_think`; which one: `_cf_blocks`; state in
  `wingman_core.gd` and beside the rule): in the jump-mode fight's ENGAGE (never in NOE formation flight / transit, on a
  line post or story post, on a rescue, idle, latched or in a panic), with or without a target of her own, she takes
  the flank of
  - one she's already off the crest of, within 400 m (`CF_R_TAIL`), at any speed (in a fight: the one that has just
    charged by her), else
  - one whose front the pick has just passed over within 400 m (`CF_R`) that isn't charging (under
    `Swarm.D_TRAMPLE_V`: standing, marching with its herd, braked and swinging round).

  The nearer side, never across its nose, at the range she had (150-300 m), her ENGAGE spot stepped 60 degrees round it
  at a time so `_move_tac` takes her there with its own moves (boost-skim, the jump units where the sky's open). At
  112 degrees round from its nose (`CF_DONE`) the pick's side / back score takes it (+150 on top, `CF_PICK`: it's hers
  from there) and she keeps that flank at 125 degrees, following it as it turns, till it's dead, 10 s at most
  (`CF_HOLD_S`). A charging one's front is never gone round (the dodge's and the head-on rule's). While the one she's
  on is charging: her way (inside 35 degrees of its nose, `CF_AT`), given up; not her way, no chase on the units
  through the others' charges, only a step on the legs (her spot 60 m from her at most, `CF_CHASE`) with her guns on
  its flank while it's in reach.
- **Bounded:** 9 s to get round (`CF_TRY_S`), one side only, 20 s between tries (`CF_GAP`), 30 s before the same one
  again. Given up, and left for another target as before, when it charges her way, turns its nose past her or its
  front back on her (inside 75 degrees), her guns are on another for 3 s (`CF_OFF_S`), she's 550 m off it or her spot
  650 m from the lead, or she can't (out of the fight, a rescue, latched ...). Never into a herd for it: no flank, and
  one under way given up, if more than 4 live BETA stand within 70 m of where she'd stand (`CF_CLEAR_N` / `CF_CLEAR_R`,
  the spots on the way round at the start, her next spot every think).
- VETERAN and under: unchanged (its front -500 in the pick: shot head on when there's nothing better).
- `--wingtac-log` prints `WINGFLANK ... START / ROUND / END` (who, side, its speed, why it ended, her hull) and, every
  30 s a pilot, `WINGFLANK TALLY`: each think with no flank on, why (`flank: ...` for one she's off the crest of,
  `front: ...` for a slow one passed over; `only:` when it's the one thing in the way), her picks' Destroyer-class by
  aspect and speed (`pick: D ...`) and her Destroyer-class targets that died by where she stood to them
  (`D dead: ...`). WingWatch's IDLE isn't counted on the way round.
- **Why the first version never fired in a fight** (the tally, 2026-11-27, three ACE): a Destroyer-class near a pilot is
  charging. LASERJAGD - HORDE (`ljh_strike_coast`, the flight alive ~100 s): of the thinks with a passed-over front in
  reach (83 / 76 / 123 a pilot) it was charging in 74 / 71 / 118, 44-46 m/s on average; 4 moves started, each ended
  "it's on the move" 0.6-3 s later. A marching wave rolled on the flight (a custom scene, 300 s): charging in 176 of
  194, the 18 slow ones all refused for "has a target, it isn't the nearest threat"; the herd guard refused 28 (all
  charging ones). CULLING OPERATION: THE LINE (`lcull_fight`, as it was that
  afternoon, fought from the trench): the flight on its line posts (HOLD 95-99 % of the run, no flank there by design)
  and not one Destroyer-class in any of its picks in 300 s. And the kills
  already come from the flank without a move: in a run of the marching scene where one move started, the aces'
  Destroyer-class targets died from off the crest 28 to 1 (off its line she has its flank as it goes by, and the pick
  takes it there).
- Checked headless 2026-11-27. One pilot, one Destroyer-class ~115 m off, facing her: ACE round in 3.3 s, dead at
  4.2 s; VETERAN head on, dead at 25.1 s (32.8 s after the wingmates' own kits went in that evening, 8ed5ad2ad: not
  this rule); ACE with one charging the player: head on from 3.9 s, dead at 9.8-11.9 s (four runs; 20.0 s once), onto
  its flank as it goes by; a live one held in place facing her: "it's charging her way" at 1.3 s, then head on; one
  377 m off: round in 6.0 s, dead at 10.4 s. Three ACE, 300 s each:
  - CULLING OPERATION: THE LINE (`lcull_fight`, fought at the wave's front since d17a5cd6e): 7 moves (0 / 5 / 2: 03
    held her post), 5 ended with it dead (all her target), 1 "it's charging her way", 1 "BETA where she'd stand";
    WINGDUMB 1 (IDLE, a ROOKIE of the other flight); 01 lost to a Laser-class 7.5 s after a move had ended (two were
    lost the same way in a run with no move at all).
  - LASERJAGD - HORDE (`ljh_strike_coast`): 12 moves in the 211 s the flight lived (5 / 3 / 4), 5 ended with it dead
    (4 her target), 3 broken off for a rescue, 1 "it's charging her way", 1 "it turned its nose past her", 2 cut short
    by the pilot's own death (Laser-class, the beam on her before the move began; the flight dies to them in that
    scene without the rule too, by 105 s); WINGDUMB RAM 4, three the other flight's, one during a move (02 into a body
    on the boost-skim round a slow one, hull 92 %).
  - The marching scene: 6 moves in the first minute (all its Destroyer-class come then), 5 dead (4 her target), 1
    broken off for formation; WINGDUMB 2 (an IDLE and a RAM, both in NOE formation flight, not on a move); no loss.

  An earlier cut that let her chase a charging one on the units flew a pilot into a Destroyer-class's back (RAM at
  120 m/s, flat 4.4 s): hence `CF_CHASE`. Seen besides: "it turned its front back on her",
  "BETA where she'd stand". Not seen: "it kept its front to her" (the 9 s), "long enough on it", "out of reach",
  "her guns are on another", "too far from the lead"; a pilot not on HOLD / ENGAGE (a story's scripted pilot,
  `--wingtac-off`: no flank, holds fire as before).

### 6. Rescue, covering fire and the pod carry (2026-11-08)

The Developer: "AI also needs rules for trying to rescue downed team mates as a priority, covering fire, maybe grabbing
an ejected pod by freeing a hand up etc".

**Who's in trouble** (the picture's `mate_help_obj` / `mate_help_kind`, its own flight only): knocked down (legless on
the ground included), pinned, swamped (2+ clingers), or sat in a landed pod. The player and co-op humans count.

**The decision** (`WingDecide.rescue_score`, `Wingman._rescue_think`, once a think):
- score = 110 - the threat round the mate (within 100 m: a Tank- or Soldier-class 1, a Grappler-class 4, a
  Destroyer-class 8, x 2.4) - the distance / 25 - its own state (dry 60 unless it's a pod, under 20 % propellant 40,
  under 35 % hull 30, can't fly 200, a pod under a low ceiling 10) + the partner's bonus (the romance: the player's
  partner, 30 + 15 x level: "a partner fights fiercer for you");
- a green pilot misreads the threat by up to +-70 % x (1 - hd), one way for the whole downing (rash or timid);
- over 45 it goes in, after the radio beat (1.5 s: the mate's own "I'm down!" and the wing's "X's down!" first, then its
  place in the order) and its hesitation (about 3 s green, 0.2 s the best); under 15 it calls it off and covers;
- **one pilot goes in per mate** (`WingDecide.claim`: the best score; a clearly better read takes it over, the other
  covers). The rest **cover**: what's at the mate is first in their pick (`_pick_target`'s mate list), from where
  they are. That fire is a reaction, at once.

**Going in** (`_move_rescue`, jump mode, overriding a post): to a downed mate's side (30 m off, away from the crowd),
fighting from over it, shooting the clingers off it one at a time (`peel_shot` / `Swarm.shake_off`, every 1.6 s green ..
0.6 s the best: not an aimbot). To a pod: a low swoop (down to 5 m, slowing near it) and the grab.

**The pod carry** (`scripts/pod_carry.gd`, `PodCarry`, one shared mechanic):
- free a hand (its gun to the hip, `MechModel.holster_hand`); grab a landed pod within 16 m of the hand, the carrier
  under 18 m up and under 45 m/s;
- carry it in that hand (the other hand and the pintles still fire; no HAF), home in NOE (`_move_carry`);
- set it down within 160 m of the carrier's home (where its flight started) or near a friendly ground unit: the pilot
  is **saved** (`pod_saved`: alive, ejected, out of the fight: one fate);
- the carrier knocked down, pinned, out or dead: the pod **drops** and falls, its pilot back on their own;
- a pod's pilot now sits tight in the pod for a pickup (up to 60 s) while someone of its flight can still come, instead
  of climbing straight out on foot (`Wingman._pod_wait`);
- **the player's own pod** (the Developer 2026-11-09: "do so the AI can grab my pod and save me"): landed with the
  player still in it, it's a rescue target like any AI pilot's (the same score, partner's bonus, swoop, grab and radio).
  In the hand: `LastResort.pod_taken` (clingers off; not grounded, so no siege, no hatch, the HUD's ALT readout; the seat
  and PodFeed carry on). Dropped: `pod_dropped`, a plain fall, back on their own at the armour it had. Set down:
  `pod_set_down`, safe (`pod_safe`): alive and EJECTED as any pod that survived, and the mission goes on to its own end
  (no new ending). J still opens the pod once it's set down. Only a pilot in the pod: on foot, GroundRide's tanks are the
  way home;
- **the player** can do it too: with an empty hand (H + click puts that hand's gun on the hip), the hand's grab (hold
  LMB / RMB) takes a pod in reach first (`HandGrab._start`), with the cockpit's hand gesture; set down the same way.
- Co-op (NET_PROTOCOL 92; the Developer 2026-11-09: "finish for coop"): the host decides grab, carry, drop and set
  down. A guest's landed pod (a `RemotePilot` on the host) is a rescue target like any other, for the AI wing or the host's
  own hand. A guest's empty-hand grab asks the host (fx `podg`), its hand and cockpit gesture moving at once. Every change is
  one reliable fx `podc` (owner's slot, carrier's slot, hand, stage) into `PodCarry.held`; each screen then draws the pod
  in the hand of the carrier it already sees, and a guest's game moves its own pod from that hand, so nothing new goes
  per frame. The carrying hand's gun stays on the hip on other screens from the same list. Tests: `--podnet=<mode>`
  (`scripts/pod_net_test.gd`, through `tools/mp_test.sh`).
- **Freeing the hand** (the Developer 2026-11-09): an empty hand is used as it is. An AI pilot with a gun in both hands
  drops the carrying hand's gun: it falls, lies there 90 s and is gone for that pilot for the mission
  (`Wingman.gun_lost`: no rounds, mags or 120 mm in that hand, no resupply for it, `ammo_frac` counts one gun). One gun
  (a Type-92 or a sword in the other hand): it goes on the hip and comes back. The player frees their own hand. "podc" carries the drop.
- **The pose:** the carrying arm comes in by IK (`MechModel.set_carry`, `CARRY_PALM`, the same override as any scripted reach),
  the forearm rolled palm up, on every screen. The sarcophagus lies along the forearm, its foot out past the fingers, the
  palm on the keel's deepest point under its centre of mass and the fingers along the rails (`carry_xform`, `CARRY_SEAT`,
  `CARRY_PITCH`, measured off the shell); the model places it after its own pose each frame, so it can't lag the hand. In the
  attack glide the palm comes up (`CARRY_PALM_NOE`) to keep it off the thigh. Debug scenes `pod_carry_pose`, `pod_carry_pose_player`; shots in docs/shots/pod_carry/.
- A human's delivery point is now where that pilot started (`PodCarry._hstart`); it was the place of the grab, so a
  player's grab was "delivered" at once.
- `--pod-carry=off`, `--wing-rescue=off`: the old wing.

**Fight or formation** moved into the decision step too (`WingDecide.fight_or_formation`: the same rules, one place).

**The watchdog's new checks:**

| Check | What it catches |
|---|---|
| IGNORED | A mate in trouble with nobody of the flight within 120 m for 12 s, the threat at it under 40 (a rescue could work), and an able AI pilot (armed, fuelled, whole) within 1 km. |
| SUICIDE | Two or more of the flight knocked down, pinned or lost within 150 m of a mate in trouble inside 40 s: the whole flight into a rescue that couldn't work. |
| PODLEFT | A pod with its pilot in it, grabbable, left 20 s with nothing within 150 m of it, and an able AI pilot within 1 km. |

`RESCUE SUMMARY` (in the debug scenes' WINGDUMBTEST lines): pods grabbed / saved / dropped, and by PILOT CLASS:
commits, hesitations, aborts, mates cleared, mates lost, pods saved.

**Debug scenes** (each fails on the old wing and passes on the new):
- `wing_rescue_legless`: 02 knocked down legless among a pack (IGNORED 0; old: IGNORED 1);
- `wing_rescue_player`: you pinned under eight Tank-class (free by 20 s; old: still pinned);
- `wing_player_pod_grab`: your pod landed, a wingman carries it home (a pod saved, PODLEFT 0);
  `wing_player_pod_drop`: the carrier knocked down with it in hand: dropped, down again, J opens it;
- `wing_pod_grab` (under a 12 m cap) and `wing_pod_grab_open`: 02's pod grabbed and carried home (a pod saved,
  PODLEFT 0; old: 02 climbs out on foot, none saved);
- `wing_rescue_hopeless`: 02 down in a big herd with Grappler- and Destroyer-class (SUICIDE 0).

**The radio lines** (recorded 2026-11-08; `_say_if` still skips an id that isn't in `Radio.EVENTS`). Per AI callsign `<cs>`:
- `rescue_<cs>`: going in ("I'm going in! As long as I can still fly, nobody gets left behind!");
- `cover_<cs>`: covering the one going in ("I've got you covered! Go, get them out of there!");
- `rescue_abort_<cs>`: calling it off ("I can't reach them, there's too many! I'm sorry, I have to pull back!");
- `podgrab_<cs>`: the pod in hand ("I've got the pod! I'm bringing them back, cover me!");
- `podsafe_<cs>`: set down ("The pod's down safe! Thank God, they're alive!").

Where they live:
- Zero wing (01 Kagari, 02 Tsukikage, 03 Hayabusa): their own takes in `data/radio_lines.json` (`rescue_01` ..
  `podsafe_03`), a second take of `rescue_` and `cover_` in `data/radio_lines_variants.json` (`__b`); these ids are
  also what puts the calls in `Radio.EVENTS` for slots 01-03.
- A generated pilot in slots 01-03: the pool's map (`data/pilot_pool.json` "map": `rescue_0{n}` -> `rescue_go`,
  `cover_0{n}` -> `rescue_cover`, `rescue_abort_0{n}` -> `rescue_abort`, `podgrab_0{n}` -> `pod_grab`,
  `podsafe_0{n}` -> `pod_safe`), three takes a category (`.a` everyone, `.b` hothead / grim / steady, `.c` nervous /
  joker), recorded in every active pool voice (`audio/pilots/<voice>`).
- The other flight (slots 21+): `_say_if` lets them through and `OtherWing._on_call` turns the id into its pilot's
  pool category (as an event call: urgent for going in, calling it off and the grab).

Delivery: every take shouted, breathless and frightened, `podsafe` raw shaky relief (the Developer 2026-11-08: "try
to stop these apathetic meeh salaryman / bored meeting deliveries"). The voices' settings weren't the cause of flat
reads (every pool and Zero wing sheet already runs eleven_v3 at stability 0.0, its most expressive); the tags and
the text were: `[commanding]` / `[determined]` alone and comma-chopped kana read as a calm briefing, so the re-rolls use
`[yelling over gunfire] [desperate] [out of breath]`-strength tags and flowing kana. `tools/voice/pilotgen_qc.mjs`
now REJECTs a flat, calm, polite or monotone read on these combat categories (and a yawn on any line). Five pool
voices still read them calm after two re-rolls (sawaro, piropiro, ishibashi, tsuki, ryu): they carry
`"boost_combat": "[yelling over gunfire] [loud] [intense]"`, added in front of the tags of a line marked `"combat": true`
only (the rescue lines), so their other lines and their locked identity are untouched. Takes that still failed were
dropped from the banks (sawaro has no `pod_grab` take: his grab goes unsaid). The rescue_ and podgrab_ calls are
urgent on the radio (main.gd's wingman hook), so they don't go stale behind routine chatter; a rescue call can still go
stale behind the flight's "X's down!" burst (wing_rescue_legless).

### 7. The pairs (`scripts/wing_pairs.gd`, `WingPairs`, 2026-11-14)

The Developer: "a wing could be more loose since they always stay very close, so they fight a bit more independently or
pick a wingmate so it's a group of 2 and another group of 2, instead of one big blob of 4"; "generally follow their lead
but also prioritise their own movement".

- **Two elements.** The flight's head (you leading, or the AI One on the story's lead point) with the next of the flight;
  the other two, the lower slot leading. You're always in one: not with the head, you lead the second (its AI wingman
  follows you), as long as you're with the flight: a human more than 800 m off the flight's lead (`AWAY_R`; back within 500 m,
  `BACK_R`), dead or out of the machine is in no pair and the AI all stay with the flight (2026-12-16, "They shat themselves the
  moment we split": Three flew formation on a player kilometres off, then was called back each time the lead took off, alone
  across the BETA. BEACHHEAD, the player left behind, Three in the fight 16 of 214 s -> 123 and 173 of ~216).
- **The second element's own fight.** In the jump-mode fight with no order's focus (a focus, a hunted Laser-class group,
  the kill doctrine, a post, the story's own flight all keep everyone on the one target), an AI second-element lead gets
  its own point (a `Story.Lead`, the third user of `WingElement` after REFUGEE's and THE CAPTAIN'S WING's elements, which
  keep their jobs): once a second, 260 m (150-400) across the line from the lead to the nearest BETA, on the flank with
  BETA to fight and not a swarm, the side kept unless the other is clearly better; pulled in under the Laser-class's open
  ground; walked in toward the nearest when it's had nothing in sight for 3 s.
- **Loose wingmen.** Each element's wingman 40 m (green) .. 80 m (the best) off its lead, on its back quarter
  (`Wingman.pair_flank`, only where the mission set no flank). The dodges, THE TALL BODY, the engage out to a firing range
  and the step back from a crowd come first, as before; the lead is where it drifts back to.
- **Orders.** There is no separate regroup / focus command: NOE formation flight (the lead going NOE) is the regroup, the
  whole flight tight on the lead as ever; any order's focus or post turns the pairs off, so both elements fight the one
  target.
- Host only, nothing new on the wire. One `WingElement.scan` or two a second; every frame only the point's move.
- `--wing-pairs=off` the old flight; `--pairs-log` PAIRS / PAIRSPOS lines; shots `docs/shots/wing_pairs/`.
- **Measured** (headless, 40-50 s): `wing_brawl` WINGDUMB 0 before and after (before: all three within 45-75 m of you; after:
  your wingman ~65 m off your back quarter, the second pair 150-300 m out on a flank). SEAWALL `town_surge` 0 / 0 (the wing
  holds the line's posts there: the pairs stay off, by MISSION_RULES 2.2). LASERJAGD `kill_in`: the strike is NOE
  under the kill doctrine, so the pairs stay off; its counts are the strike's own (rookie RAMs).
- Not yet: radio lines for the split ("Three, with me!"): it happens without a call; the jump-mode fight only (NOE transit
  keeps the formation, MISSION_RULES 1.4).

## What's left

- **Still in Wingman's own rules:** the dodges (`_d_esc`, `_dz_read`, `_hd_think`: evade; they're instant
  reactions, scored by skill already) and the kill doctrine's own choices.
- **Delivered, the player waits in the pod** at home till the mission ends: there is no early end for an ejected pilot
  (nor was there for a pod that just survived). The story cast (`scripted`) don't rescue, so a story's own pickup
  (`disabled`, `_pod_guard`) is untouched.
- **The rescue's new radio lines** (listed above) aren't recorded.
- **The hopeless-rescue scene's herd** spreads out before the wing reads it, so its threat reads lower than the herd
  placed; the skilled pilots' abort is shown in the logic and the scene keeps SUICIDE at 0, but a denser forced case
  would show the abort itself.
- **RAM on LASERJAGD's strike (fixed 2026-11-14,** the Developer: "make AI wing rebuild fix them"). The kill_in RAMs, in
  `Wingman._dza_think` / `_dza_scan` / `_dza_steer` (THE TALL BODY IN THE PATH, the one shared system):
  - **WHERE IT WILL BE** (`_dza_lead`): the bodies that hit were Destroyer-class out of the mass charging across the line
    (up to 56 m/s), read where they stood. Each is now read, and steered round, where it will be when the machine passes.
  - **BESIDE THE LINE** (`DZA_WIDE`): a body within 0.2 s of drift off the line is read too; already clear of it, the jink
    holds the pilot out ("held off it") so the slot's pull can't draw it in.
  - **THE NEXT ONE BEHIND IT**: once out of a body's line (or past its middle), the next one is read, not only after the
    first one's tail is past; going over a small one, a bigger one behind is read too. A body still alongside keeps its
    hold unless the next one needs a move.
  - **THE OPEN LANE**: the jink goes the side whose line past the body is open (a green pilot may not look); never the
    long way round when it's already clear, or when the long way can't make it in time.
  - The last resort ("over") now pulls up *and* out along the jink's side.
  - A green pilot's read stays late (0.6 s look-ahead, 35 % a think): the Developer, "rookies are bad at flying" (a 1.0 s /
    50 % trial was reverted the same day). Misjudged jinks and panic hops stay.
  - The watchdog no longer counts a story-scripted or berserk pilot's contact (FIREFLIES' Kurosawa, run down by the
    gallop the story sends at her).
  Left: a Destroyer-class *charging into* a pilot (`ram`, `destroyer_ram` in the RAM line) is the dodge's job (`_d_esc`),
  not the flight path's; they still count now and then.
- **IDLE on a Laser-class (fixed 2026-11-14).** In jump mode the pick took a Laser-class hidden from the ground but in
  sight from a hop (the pop-up) even when the pop couldn't go (the charge on it past POP_EXPOSE, a slow jump, clingers, a
  Destroyer-class line): it held its fire on a target it couldn't see, re-picked every look, with BETA in reach. The
  pop-up target is now taken only when `_pop_can()` (`_vertical`'s own gate); otherwise the next one it can see.
- **IDLE "notarget" (fixed 2026-11-14, BREAK TO SHOOT,** the Developer: "no 2 sounds like it needs fixing"). In NOE
  formation the hull follows the flight path and the guns bear 60 degrees either side, so BETA in reach only off that arc
  were never shot. Now (`Wingman._brk_think` / `_brk_steer`, in `_move_formation`): weapons free, BETA within 300 m and
  nothing in its arc for `BRK_WAIT` (1.5 s green .. 0.5 s the best), it leans its flight path toward the nearest (not one
  past ~110 degrees behind) at `BRK_ACC` 70 m/s^2 x 0.8 .. 1.0 by skill, up to `BRK_T` 3.5 s; once a target's picked it
  holds its course on it till it fires (`BRK_HOLD` 2 s at most), then the slot's pull brings it back. A turn at speed,
  never a brake; the Destroyer-class dodge and THE TALL BODY IN THE PATH go on top. One `_pg_near` look a think, only
  after the wait. `--wing-break=off` the old flight; `--wingpick-log` prints WINGBREAK lines. LASERJAGD kill_in: IDLE 1-2
  a run before, 0 after.
- **Watchdog checks not yet catching anything on these seeds:** DEADTGT, ORBIT, DRYIDLE, SATOUT. They're in for the
  missions that weren't replayed (THE SEAWALL, REFUGEE, Search & Destroy).
- **`Wingman.ammo_frac()`** (used by resupply, story_sortie's supply watch, melee) still counts a torn-off arm's rounds
  and drops an empty drum's load from its total: it should use the picture's usable-guns rule (suggested as its own
  task).
- **Fixed 2026-11-09:** both legs lost while the wingman stood on them knocked it down (`knock_down("LEGS")`) and it
  bailed out. With lift left it now takes off on the units and pulls out for home (`Wingman._lifts_off`, `LEGLESS_H`,
  debug scene `wing_legless_ground`); no lift, or a real Destroyer-class blow, still puts it down.

## 5c. A gun and a sword: a gunner first
The Developer 2026-11-27: "For AI, gun and sword, keep him gunning the sword is more for if stuff gets close he can kill it /
sword keeps grapplers off etc". An AI pilot with a hand-carried Type-79 in one hand and a loaded gun in the other
(`MeleeAI._gun_first`: the wing's `wing_sword` slot 3; loaded = `ammo_frac() >= 0.02`, hand gun or pintles) never takes up the
blade's fight: no closing at 60 m (`HAND_R`, retired), no lunge, Wingman's own target picking, movement and guns throughout. The
sword is defensive (`MeleeAI._guard_cut`): a BETA that gets within the blade's no-lunge reach of him on the ground
(`_want_range_for + GUARD_PAD` 2 m; Grappler-class first, never a Destroyer-class) is cut where he stands, a quick cut inside
`GUARD_ARC` (0.9 rad) of the nose, the spin for what is beside or behind or small at the feet, the gun hand firing on. Dry, with
no gun hand (two-handed, dual, shield + sword), or under the BLADES order, the blade's fight is as before. Log: `GUARD CUT` /
`GUARD SPIN` (`--meleelog`), stat `guard_cuts`. Checked 2026-11-27 (headless): four close-fight scenes, alive at 40 s in each,
firing throughout, no engage or lunge, one guard cut (a Grappler-class killed); the spin never came up. docs/cqb_module.md's line
on the hand-sword pilot closing within 60 m is out of date for a pilot who also has a gun.
