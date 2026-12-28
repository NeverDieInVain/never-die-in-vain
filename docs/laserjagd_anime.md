# LASERJAGD - ANIME: the plan (2026-10-27, not built yet)

> **ABANDONED 2026-10-29** (the Developer: "it was just not doable FPS wise"). In a kill ~7,000 BETA were active and the
> game logic took 15-18 ms a frame on the Developer's PC: 26-30 fps. The mission and its sortie data stay in the repo,
> unplayed. What it built in the shared systems stays in use everywhere: the shield (one laser strike then the
> husk, the Destroyer-class shove, no gun in its hand), pintles with melee, one-cut swords on Grappler-class, the claws'
> mild cover, the slave / formation-lock danger release, no Destroyer-class guarding the Laser-class.

The Developer, 2026-10-27: a full flight of 8 TSF flying together. Start at a rear position, fly over THE NAKAMURA LINE
in a tight formation with BETA streaming in at it, push north while the satellites fix the main Laser-class cluster and the artillery fires ahead of the flight
(AL, then HE), kill the Laser-class, withdraw to the line for the carpet. The Laser-class are lethal up close: the
last approach is on foot or skimming the surface, and a flyby is for an ace who's willing to die for it.

Built on LASERJAGD (NEW) (docs/laserjagd_v2.md): the same SortieGen type base (`"base": "laserjagd"`), FlightRoute,
the WaveDirector, the kill doctrine and kill pressure, the herd guard, the line posts, the bombers' payoff. No
mission-specific copies of any of them: everything new below is a data switch on a shared system, off by default,
so every other mission plays exactly as now. docs/MISSION_RULES.md holds throughout.

The map is KITAYAMA as it stands (deliverables/laserjagd_layout.png): the line, the three push routes (west /
valley / east), the Laser search sector, the guns and rockets behind the line. No terrain carved, no new zones.

## 1. The flight of 8

- Two wings of four, one formation, one lead (01). The second element (05-08) is the old LASERJAGD's
  OTHER FLIGHT machinery (`scripts/other_wing.gd`, its callsign pool) flown in formation instead of on its own
  route: element B's lead takes her slot off 01 and her three fly their slots off her.
- Humans fill element A first (as now); element B is AI. Orders from the SL go to all 8 ("ALL"), and the wheel's
  existing element targeting covers each four.
- The doctrine's lead call covers the whole flight.
- **The loadout (the Developer, 2026-10-27), per wing of four, fixed for the mission:**
  - 2 FRONT LINERS: the Type-92 shield on one arm, an AC Type 87 in the other hand; a pylon sword on the pintle over
    the gun arm, an 87 on the pintle over the shield arm.
  - 2 REAR LINERS: an 87 in each hand, an 87 on each pintle.
  - Slots: in each wing 01/02 are front, 03/04 rear (05/06 front, 07/08 rear). A human takes the slot's loadout.
    It's data (`data/loadouts.json` entries, the mission's per-slot pick), using the existing shield, pintle and
    pylon sword systems as they are.
- Perf: 4 more AI mechs plus their nav. Measure it headless against the 37.7 fps 1% low before anything else is tuned.

## 2. The flow (stages, fixed order)

| # | Stage | What happens | Director |
|---|---|---|---|
| 1 | LAUNCH AND CROSS THE LINE | the 8 start at a rear position (the airfield, FARP Kamiyama or the Hill 512 post, rolled as v2's start), form up and fly over the Nakamura Line in a clean formation (the shared formation slots, at speed, no hairpins); thin Tank-class streams are already coming down the valley at the line, and the line's guns are working on them | `stream`: light, steady, Tank-class, at the line |
| 2 | PUSH | the push order, north up the briefed route (west / valley / east, rolled); the satellites FIX the main cluster on a set timer during the push (a scripted beat, no roll, no search sweep: MISSION_RULES 1b.1); the guns fire the AL then the HE on the fix, timed off the plan's ETA as now | `push`: the main waves, Tank + Grappler-class, Destroyer packs |
| 3 | KILL | the close-in fight under the new near-field rule (section 4); REVEAL ON FIRE unchanged | `kill` + the trickle |
| 4 | GET CLEAR / HOLD | back to the line, the carpet; v2's exits and hold as they are, unless the Developer changes them | as v2 |
| - | RTB | as v2 | quiet |

## 3. The BETA

- **Mostly Tank-class** (the Developer 2026-10-27: "the majority should be Tank-class", not no Soldier-class at all).
  Soldier-class stay at about 1 % of a mix (the Developer: "more like 1%"). They cost the most per body.
- **The streams at the line:** Tank-class almost entirely, thin and steady, never a thick wave.
- **The main waves:** Tank-class with Grappler-class.
- **Destroyer packs:** about 2-5 Destroyer-class each (the MISSION_RULES cap holds), given one of two goals. They ram
  the nearest TSF, or they run down the line. Some waves are Destroyer packs, but never every wave.
- **Hunter-killer packs:** a Grappler and Tank-class pack with 1-2 Destroyer-class whose target is the flight, not
  the line. They're occasional and arrive with a clear tell (MISSION_RULES 3.2 / 3.3: the player is never a magnet
  for every BETA).
- Numbers go up through wave and pool sizes, not `max_alive` (800-850 now). `max_alive` is what drives the 1% low.

## 3b. The Laser-class cluster (the Developer, 2026-10-27)

- **One big pack.** One main cluster of 15-20 Laser-class (rolled), in place of v2's 2-3 groups of 4. It sits in the
  search sector, inside its escort herd and shields. The satellites fix it during the push.
- **Why the artillery is meagre.** At this count the cluster shoots the shells down faster than they arrive. That
  comes out of the existing AL rule (Allies.fire_al: real shells, each one shot at), and no special case is added.
  The odd AL round gets through and bursts into a cloud, and the odd HE round lands. The salvo and its count stay
  as data, so it's easy to tune.
- **A Heavy Laser-class (a hidden roll):** proposed 35 %.
- **Then a Fort-class (its own hidden roll):** proposed 15 %.
- Both are placed at the mission's load, the way Heavy Lasers are now. There's no runtime spawn, so no net work.
  Both are briefed as possible, and the satellites confirm them on the fix. Each one raises the debrief's rating (section 3c).
- **Perf:** 15-20 Laser-class means 15-20 sites in the ceiling and sight checks (`ceiling_from`, `screened`), plus
  the near field. Measure the kill phase headless against the 1 % low before the counts are locked.

## 3c. No grades: one mission, hidden dice (the Developer, 2026-10-27)

"War is random." There are no C / B / A / S missions and no grade roll. There's one mission, and each factor is its
own hidden dice roll at launch. The flight's experience doesn't weight any of them.
- **What's rolled:** the start, the push route, the cluster's size (15-20), the Heavy Laser-class, the Fort-class,
  the wave strength, the Destroyer packs and hunter-killers, the weather, and the exit (bombers on time / late
  with a hold / convoy ambushed).
- **Briefed or hidden:** Kuze briefs what intelligence would know, at its usual vagueness (the "intel" estimate).
  The satellites' fix confirms the cluster, and a Heavy Laser-class or Fort-class if there is one. The rest is
  found in flight.
- **The rating:** it's worked out in the debrief from what was actually rolled and met, as v2's hardship points
  (`Story.beats_seen`). A big cluster, the Heavy Laser-class, the Fort-class, late bombers or an ambush each push it
  up. A Fort-class counts the most. The debrief shows the letter and why ("AN S-GRADE SORTIE: FORT-CLASS, BOMBERS
  LATE"). The payout and promotions read that rating.
- The director's numbers no longer scale per grade. They come from the wave-strength roll.

## 4. The Laser-class near field (LaserNet, a mission data switch)

Today: feet under `FLOOR` (10 m) are never a target, and the ceiling never comes lower than `CEIL_FLOOR` (20 m
over the ground at the machine's top).

ANIME adds a near field round every living Laser-class (data: `"laser_near": {"skim_r": ..., "kill_r": ...}`):
- **Outside `skim_r`:** the ceiling as now, so the flight NOEs over the Tank-class waves.
- **Inside `skim_r` (proposed 1.5 km):** the ceiling closes down to skimming height (feet a few metres over the
  ground). Anything higher is in the ceiling. This is the final approach: on foot, or skimming the surface.
- **Inside `kill_r` (100 m since 2026-10-28; 200 m before, the Developer after the distance shots):** no floor, so a TSF on its feet can be shot.
- **Cover in both bands:** line of sight (terrain, and BETA bodies: the FF rule), chaff, and the existing warning
  and charge tell. All of it is the shared LaserNet path; nothing is per mission.
- **The displayed ceiling** (HUD CEIL, ladder, minimap) shows the near field, so the player sees the bubble. The AI
  wing obeys the same displayed ceiling as now.

**BUILT 2026-10-27** (step 1). It's in `LaserNet`: `near_skim_r` / `near_kill_r` / `near_skim_feet`, read from a
mission's or a debug scene's `"laser_near"` (Story.setup, DebugScenes), and off without it. `envelope` is faded
out inside skim_r (over its last `NEAR_EDGE` 300 m) and `floor_at(x, z, top)` replaces `floor_feet` wherever a
place is known (the player's two ceilings, `feet_both` for the AI wing's exposure, the wing's doctrine cap, the
ceiling hologram's sheet per cell). Measured with `--ceillog` (Kitayama, 3 Laser-class; ceiling in m over the ground):

| Where | Off | Near field (1500 / 200 / 3) |
|---|---|---|
| standing, 150 m off | 10 (safe) | -1 (a target: irradiated) |
| standing, 1 km off | - | 3 (safe, "IN SIGHT - HOLD LOW") |
| 20 m up, 1 km off | 80 (safe) | 3 (irradiated) |

On the ground in the kill range, the warning says TAKE COVER / 遮蔽物へ instead of DESCEND, and the call is the
plain laser warning, not "descend now". Shots: deliverables/laser_near_field/near_field_hud.png.

What it changes downstream (shared code, gated by the same switch):
- **The doctrine pick:** the strike becomes near-suicidal, so the AI lead strikes only as an ace or kensei with a
  hothead's lean; everyone else grinds. A human SL can still call it.
- **The grind:** it goes on foot or skims inside `skim_r`. Its 16 m hover is in the ceiling there.
- **The audits:** WING GROUNDED IN HERD and the FAIR DEATH "on her feet in a herd" cheese are re-scoped inside
  `skim_r`, where on foot is the doctrine. Being crushed there is judged by its calls, like any other death.

**AI side BUILT 2026-10-27** (shared code, only with the near field on: `LaserNet.in_near(x, z)`):
- **The pick:** `KillDoctrine.pick(..., near)` gives GRIND under an ace or kensei lead. An ace or kensei needs a
  score over `NEAR_STRIKE` (0.95): a steady ace never reaches it, and a hothead ace with a big herd usually does.
- **The grind:** inside the near field the grind's wingmen go in on their legs (`Wingman`, want_y = the ground).
  The lift out of the mass is capped by the ceiling, so it becomes a skim at about 2.5 m.
- **The audits:** WING GROUNDED IN HERD and the FAIR DEATH "on her feet in the herd" cheese skip the near field.
- **Tests:** `--laser-near=skim,kill[,feet]` turns it on for any story. Checked on LASERJAGD (NEW) B, kitayama
  4201, from `kill_in`, 75 s:
  - four veterans: GRIND (no strike under an ace), on the legs at 0 m under a 3 m ceiling, kill 64 s, 0 deaths,
    both audits PASS;
  - four aces at the old 0.75 bar: STRIKE (+0.86), 01 crushed by a Destroyer-class skimming the herd (FAIR,
    called), kill 64 s. That's why the bar went up to 0.95.

## 4a. On the ground: the formation (the Developer, 2026-10-27)

When the flight is on its legs (the near field, the grind), each wing of four forms with its two shield front
liners up front and its two machine gunners behind them, covering past them.
- It's a shared formation shape (the Wingman slots / the grind's flank posts), picked by loadout (shield = front), not
  by slot number. If a front liner loses her shield, she still keeps the front slot.
- **Everyone still fights their own fight**, by skill: dodging a Destroyer-class charge, taking on a Grappler-class near
  them, stepping back from a crowd (the existing kite, the step back, the hard dash). The formation is where they
  return to, not a rail. Rookies drift from it more and return slower; aces hold it and break it on purpose.
- A human in a slot isn't held to it. The AI around them forms up relative to them.

## 4b. The shield against a laser (the Developer, 2026-10-27)

The Type-92 can take ONE Laser-class shot, and the shot melts it.
- **When it saves you.** You're blocking (LMB held, ShieldBlock's active block) and the beam comes from anywhere but
  behind. Laser-class shots get a generous arc of their own (the Developer: "doesn't have to be directly in front"):
  up to about 110 deg either side of straight ahead, and the whole shield side. It's wider than the blow's
  FRONT_COS. The shot then does no damage to the machine.
- **What happens to it.** The shield glows, slumps and is thrown off at once (auto discard). It falls as a
  smoking slag prop, and the arm is empty. The pilot calls it, and the radio bark is covered by BARK AUDIT.
- **No block, or a beam from behind.** The shot lands as now.
- **The AI front liners** use the same rule. On a laser warning, a front liner who still has her shield turns it
  toward the Laser-class and blocks. This joins her existing chaff / duck reaction, so the shield is a third
  answer and is used up once. The FAIR DEATH audit counts a shield save as a warned laser.
- **One shared path.** The check sits in LaserNet's hit on a pilot (the player's `_fire` and `fire_at_wingman`), it
  calls ShieldBlock, and it works on every mission that fits a shield, not only ANIME. The discard goes over
  the net (SHIELD_BIT's sibling flag), so co-op clients see the shield fall.
- **Later (the Developer's note):** the block may become automatic. It's a ShieldBlock switch, not a rewrite.
- **The empty arm (the Developer, 2026-10-27).** The hand stays free; the 87 stays on its pintle and keeps firing
  from there. That free hand is for the sword: **5** draws the pylon sword into the free hand by default, a
  sword-and-gun grip (CQB module's sword + gun loadout), with the 87 kept in the other hand. Today, 5 alone draws
  the right pylon's sword two-handed when nothing is out (sword_cqb.gd `toggle`). I'll check how that behaves with
  one hand already full, and make the free hand the default if it isn't already.
- **A pylon sword goes to any hand (the Developer, 2026-10-27).** Whichever hand is free takes it, on either side.
  A front liner's grips through a sortie:
  - **shield + gun:** the start;
  - **gun + sword:** the shield melted, 5 puts the sword in the freed hand;
  - **shield + sword:** the hand gun dry with nothing left to reload (the pintle 87s too), so the dry gun is
    dropped and 5 puts the sword in that hand;
  - **sword, two-handed:** shield gone and dry, so the sword takes both hands.
  The rear liners carry no sword, so they keep the Type-65 knife for close work. The AI front liners move through
  the same grips: as a hand frees up, the sword goes into it.
- **The AI prefers the sword to the knife.** A pilot with a sword on a pylon draws the sword, not the Type-65 knife,
  for close work and for clingers (MeleeAI `_clingers` goes for the knife whenever nothing is drawn). It's one shared
  rule: any machine with a pylon sword prefers it.

## Built: the mission entry (2026-10-27, step 2)

`data/missions/hunt_laser_anime.json` ("OPERATION: LASERJAGD - ANIME" on the SORTIES board, Kitayama only) flies
`data/sorties/laserjagd_anime/`: a copy of LASERJAGD (NEW)'s type (its stages, packs, director, exits, relief), with:
- **THE NEAR FIELD on:** `"laser_near"` (1500 / 200 / 3) goes to the story (`SortieGen.compile`, then Story.setup).
- **One cluster:** `"laser_cluster": [15, 20]`, each grade's `nest_groups` 1. The compile sets the objective group's
  Laser-class count from the roll's seed (so co-op compiles the same) and widens its spread with the count. The ROLL
  line prints it: `Laser-class 1 groups (17)`.
- **Mostly Tank-class:** every `mix` in the type's data has its `warrior` (Soldier-class) share cut to 1 %, the
  rest moved to Tank-class, and every grade's `beta.mix_cap` holds warrior at 0.01. That catches anything inherited (the base's
  formations).
- **The hidden grade:** `grade_roll` is flat at every experience (C 30 / B 35 / A 23 / S 12 %), with no guardrails.
  The debrief's final grade still adds the hardship, so a Fort-class lifts it.
- **Heavy / Fort:** `data/sorties/strains.json` `laserjagd_anime`, the same at every grade: a Heavy Laser-class 35 %,
  a Fort-class 15 %, independent.
- Parse-boot: seeds 9101-9106 compile and fly 12-20 s headless, every audit PASS. Not flown further.

Not in yet: the flight of 8 with the loadouts, the Destroyer packs / hunter-killers, the satellite fix beat, the
stream at the line, the shield's laser block, the sword-to-any-hand rule. The briefing's lines still talk about
groups (the v2 recordings).

## Built: the flight of 8 (2026-10-27, step 3)

- **Wing B is THE OTHER FLIGHT IN FORMATION.** `data/sorties/laserjagd_anime/other_wing.json` has `"formation"`
  and chance 1. `OtherWing` gets a formation mode with no route, waves or search of its own:
  - It parks beside the flight, launches 1.5 s after it moves, and its lead keeps a station off the story's lead.
    That's the flight's lead, so there's still one route authority. The station is `station` and `station_kill`, both
    [152, 0, 0] now: abreast, as the formation below.
  - Its pace is the lead's plus the gap closed in 6 s, aimed `lv / k` ahead so FlightNav's ease-in doesn't leave it
    100 m behind.
  - It never withdraws on its own. `--beat=` starts it on station.
  - Logs: `OTHERWING STATION`, every 5 s. On seed 9104 up the valley it was 5-13 m off at 145 m/s.
- **The doctrine:** `Story._kd_wing` takes wing B's machines in, so the one call covers all 8 (`21..24 takes up
  GRIND`). The pick counts their green pilots too.
- **The loadouts:**
  - The mission's `"slot_loadouts"`: 01 / 02 STORM VANGUARD, 03 / 04 GUN SWEEPER (`main.gd _slot_loadout`, a human in
    the slot too).
  - Wing B's `"loadouts"`: the same per slot.
  - STORM VANGUARD already is the front liner (the Type-92 on the left, an 87 in the right, the 87-P on the left
    pylon, the Type-79 on the right). GUN SWEEPER is the rear liner.
- **Perf** (kill_in, seed 9104, 60 s headless `--prof`, one sample each): 8 machines 128 fps mean / 30.0 1 % low;
  4 machines (`--other-wing=off`) 111 / 18.9. No cost seen; the sample is noisy.
- **Shot:** `deliverables/laser_near_field/flight_of_8_crossing.png`: SHIDEN's diamond in trail of the flight over
  the line.
- **The formation (the Developer's sketch, 2026-10-27):** two wings abreast. In each, the two shield front liners
  sit abreast up front and the two gunners 72 m behind and wide on the flanks:
  - TAKA 01 (0, 0), 02 (-69, 0), 03 (-114, 72), 04 (48, 72);
  - SHIDEN 1-4 off 01: (152, 0), (221, 0), (107, 72), (270, 72) (x right, z behind, m).
  - The data: the mission's `"formation"` (`slots`, `flanks`; main.gd `slot_off` and `Wingman.flank_table`;
    SortieGen puts them into the story's `flight_slots` / `flight_flanks`; formation.gd gives a human their slot's
    place), and other_wing.json's `station` [152, 0, 0] and `slots` / `flanks`.
  - The same shape is the fight's flank posts (the grind), so shields are up front on the ground too.
  - Shot: `deliverables/laser_near_field/flight_of_8_formation.png` (top down). On the test autopilot, 04 (the
    player) doesn't take the lock, so it trails.
  - `"callsign": "flight", "number_from": 5` in other_wing.json's formation would fly it as TAKA 5-8. The Developer
    kept SHIDEN 1-4.
- **On the ground (the grind), facing the BETA:** the fight's flank spots used to be laid out on the lead's
  heading, which swings about on a grind post. They now face the Laser-class group being hunted (`Wingman.face_at`,
  set by `Story._kd_tick`), so the shields are toward the BETA. `--kdlog` prints `KDFORM` every 5 s: each machine in
  that frame and which carry a shield. Seed 9104 from kill_in: the shields 0-36 m forward of the lead, the gunners
  75-90 m behind, both wings. On the legs (agl 0-2) inside the near field, a 16 m hover outside it. Shot:
  `deliverables/laser_near_field/flight_of_8_grind_top.png`.
- **NOT GLUED: THE FRAY** (the Developer 2026-10-27: "the AI doesn't have to be GLUED to formation ... formations
  get messed up the longer fighting goes on, people move out of position"). The formation is where they go back to,
  not a rail. In a doctrine kill each machine's push off its spot (`GRIND_PUSH_MAX`, 90 m) grows by `FRAY_M` (45 m)
  a minute, up to `FRAY_MAX` (160 m) more, x by class (rookie 1.5, pilot 1.2, veteran 1, ace 0.6, kensei 0.5).
  Dodging, kiting back, taking on a Grappler-class near them and the rookies' drift all work as before. A
  human is never held to a slot.
- **Watch:** on seed 9104 the cluster of 20 was dead 30 s after the grind started (eight guns on one place).
  Tune when the numbers go up.
- **Not yet:** the radio between the two wings, and the
  HUD roster showing wing B's machines one by one (it shows "SHIDEN FLIGHT 4/4").

## Built: the Destroyer packs and hunter-killers (2026-10-27, step 4)

`WaveDirector` THE PACKS (shared: any director with a `"packs"` block), compiled by `SortieGen._director_compile`
into pool formations of kind `pack_<type>`. Data: `data/sorties/laserjagd_anime/sortie.json` director `packs`.
- **Types:**
  - **ram:** 3 Destroyer-class at 22 m/s, re-aimed every second at the TSF nearest them. CP's
    `st_sj_cp_kp_charge` at 1.8 km.
  - **line:** 4 Destroyer-class at 20 m/s, running down at the line, past the flight.
  - **hunt (the hunter-killers):** 40 BETA (Tank-class 69 %, Grappler-class 30 %) with 2 Destroyer-class at
    18 m/s, at the nearest TSF the same way. 02's `st_sj_02_contact` at 3 km.
- **Pace:**
  - push: 25 s in, every 40 s, 3 at most (ram, hunt, line);
  - kill: 25 s, every 45 s, 2 at most (hunt, ram);
  - hold: 20 s, every 40 s, 2 at most (line, ram).
- **The rules:**
  - They form up where the waves do, over the horizon and clear of every human (MISSION_RULES 3.3).
  - The calls wait till the pack is close enough to see (the BARK AUDIT's rules).
  - Each pack's Destroyer-class count toward DESTROYER CAP (its line lists `packs`).
  - The swarm's own hunters still peel off at whoever's near (3.2).
- **Checked** (seed 9104 from push_in, 170 s headless): a ram pack 2.8 km out, called at 1.66 km; two hunter-killers
  3.4-3.8 km out, called at about 3 km. DESTROYER CAP / BARK / FAIR DEATH PASS, 0 deaths. The kill ended before its
  second pack, and the push before its line pack.

## Tuned: the kill (2026-10-27)

One cluster of 20 had one group's escort, about 470 BETA, and 4 shields. The eight on foot killed it in 30 s.
The Developer: "there should be a lot of BETA, hence the need to kill the Laser-class and do a bombing run."
- **The cluster's herd grows with it:** `"laser_cluster_herd": 0.85`, the count x (cluster / 4)^0.85 and the
  ellipse x (cluster / 4)^0.425. About 1,800 round a cluster of 20.
- **Shields:** `director.shields` 10 Grappler-class + 2 Destroyer-class (C / B), 12 + 2 (A / S).
- **Waves** x 1.35 (C 324, B 392, A 459, S 405). **The trickle** every x 0.7 (C 25 s ... S 12.6 s), 60 BETA a
  formation.
- **Measured** (seed 9104 B, from kill_in, 200 s headless `--prof`, one sample each):

| | herd | kill | 1 % low | mean fps |
|---|---|---|---|---|
| before | 469 | 30 s | 30.0 | 128 |
| herd x 0.6, 10 shields | 1,207 | 44 s | 32.4 | 126 |
| herd x 0.85, waves x 1.35, trickle x 0.7 | 1,799 | 101 s (first Laser-class 31 s in) | 28.5 | 126 |

  0 deaths in each, FAIR DEATH PASS. `max_alive` unchanged (the 1 % low's lever).

## Built: the satellite fix (2026-10-27, step 5)

`StorySortie._sat_tick` (shared: any story with a `"sat_fix"`). The type's `"sat_fix"`: `{"at": [18, 35],
"line": "st_aj_cp_satfix"}`, the time seeded from the roll by SortieGen.compile.
- **When:** at that many seconds into the PUSH stage, or at once if the story starts past it. It's a timed beat,
  not a roll (MISSION_RULES 1b.1).
- **What:** the satellites fix the main cluster. Its herds are revealed as `"satellite"` (LaserNet.reveal_blob: the
  HUD, the waypoint; to the clients as `lreveal`) and CP says so. The REVEAL AUDIT counts a satellite reveal as
  allowed, like contact.
- **The guns:** the fire plan (AL rounds, then HE, timed off the flight's ETA as v2's) is armed only from the fix.
- **The line:** `st_aj_cp_satfix` (CP, recorded 2026-10-27 with tools/voice/lines.mjs, clip_qc 10/10):
  衛星が主力のレーザー級集団を捕捉した。数は十五から二十、一か所に固まっている。座標を送るぞ。砲兵が先に撃ち込むが、あの数では
  大半が撃ち落とされる。当てにするな。 / "The satellites have fixed the main Laser-class cluster. There are fifteen to
  twenty of them, all bunched in one place, and I'm sending you the coordinates now. The guns will fire on it ahead
  of you, but with that many, most of the shells will be shot down. Don't count on them." (The GPT human-speech pass
  was skipped for this one line.)
- **Checked** (seed 9104 from push_in, 150 s headless): the fix 24 s into the push, CP's line on air at 28.5 s, the
  fire mission called 3 s after the fix (the shells land 6 s before the flight gets there). The AL salvo: 14 shells,
  13 shot down by the cluster, 1 through, as the Developer wanted. The guns' first mission: 109 rounds, 37 burned,
  19 landed. REVEAL / AL / BARK AUDIT PASS.

## Perf: the 1 % low (2026-10-27)

Profiled from kill_in (`--hitchlog --cpuprof`, the profiling laps `mission.*` / `mission.sortie.*` now in the
story and sortie ticks).
- **Most of a headless run's 1 % low is the runner.** Window-less, the engine idles between frames, then runs two
  or three physics ticks back to back.
- **The real spikes:**
  - The AI wing's target picks and its 0.3 s think each walked every active BETA (2,000+) in GDScript: 3-7 ms a
    pick, two picks a tick.
  - THE OTHER FLIGHT's slots 21-24 thought on the same ticks as 1-3.
- **Fixed:**
  - THE WING'S BETA GRID (`Wingman._pg_near` / `_pg_nearest`): one 150 m grid of the active BETA, rebuilt at most
    every 15 ticks and shared by the wing, for the picks, the think's scan and the crowd and herd checks.
  - The think's phase now comes from the order the machines were made (`_think_seq`), so no two are within 2 ticks.
- **Results:**

| run (150 s from kill_in) | ms per physics tick | wing per tick | fps mean | 1 % low | frames over 17.5 ms |
|---|---|---|---|---|---|
| before, seed 9104 | 4.56 | 1.01 | 131.5 | 31.5 | 6.7 % |
| after, seed 9104 | 3.79 | 0.76 | 142.3 | 55.6 | 0.4 % |
| after, seed 9105 | 3.6 | 0.71 | 143.7 | 54.5 | 0.4 % |

  The kill and the wing are as they were: 98 / 101 s, one fair (warned) death, every audit PASS.
- **Left as it is:** the formations' advance (`mission.advance`, up to 4.6 ms). Near a human a mass moves every tick
  on purpose, or it lurches (the LURCH count). A 5-6 ms `mission` tick every 0.5 s also remains. The headless
  numbers have no GPU in them: a short windowed run says what a player sees.

### Windowed (2026-10-27, after the grid; the Developer's PC, 80 s from kill_in, seed 9104, `--cpuprof`)

| preset | fps mean | 1 % low | 0.1 % low | over 25 ms | over 33 ms | CPU per frame (process + physics) | render + wait |
|---|---|---|---|---|---|---|---|
| saved settings | 58.0 | 29.1 | 21.0 | 3.2 % | 0.4 % | 2.9 + 5.5 ms | 8.5 ms |
| POTATO | 59.9 | 37.3 | 28.7 | 0.7 % | 0.05 % | 2.5 + 4.9 ms | 9.1 ms |

- Locked to 60 Hz (median frame 16.4-16.8 ms). Most frames "over 17.5 ms" (32-40 %) are a frame just missing a vsync,
  not a stutter.
- In a window the game's CPU work per tick is about 1.5x headless (the render thread shares the cores): the wing
  1.0-1.3 ms a tick, the mission 1.0, the swarm 0.8, the weapons 0.7.
- The worst single ticks: the swarm 17.8 ms and the weapons 14.7 ms (one-offs: a formation woken, a big burst of
  rounds through the screen checks); the mission up to 12.3 ms (a beat change).

### The rare spikes, forced in debug scenes (2026-10-27)

Two debug scenes (FPS / PERFORMANCE), each run once with `--hitchlog --cpuprof --cpuprof-from=1`:
- **PERF: A CLINGER LOAD:**
  - The bites took every part's damage for everyone on one tick, 13-15 ms in the windowed kill. Fixed with THE
    BITE QUEUE (main.gd): two parts a tick. Latch effects now peak at 0.2 ms with 28 on you and 20 on the wing.
  - Latching costs about 0.1-0.4 ms per Tank-class. The scene's 14 ms is 20 forced on in one call.
- **PERF: A KILL'S HERD ON THE FLIGHT** (1,700 active on a tough wing of three):
  - THE SHAKE-OFF QUEUE (Swarm): a load shaken off died all in one tick, 12 ms for a dozen with corpses and gore.
    Now 3 deaths a tick; they're off the hull and out of the fight at once.
  - A tough pilot's Destroyer-class checks while down ran every tick from going down. Now only after 4 s, 4 times
    a second.
  - The pick in a crowd scored 1,000+ candidates. Now `PICK_CAP` 240: everyone within 120 m, plus an even sample.
  - Results: wingmen's worst tick 21.8 -> 4.2 ms, wing.shoot 8.6 -> 3.1, getting up 11.9 -> 2.5. 0.1 % low 40.6 ->
    53.2 fps, min 34.9 -> 51.3 (headless).
- **Left:** the C++ swarm step, about 5.6 ms worst with 1,700 active (swarm 8.8 ms in all). It's native and wasn't
  chased.

## THE SEA (2026-10-27, after the Developer's playtest: "not very fun ... the beta are one big blob rather than a huge
## dispersed as far as the eye can see wave"; "is there envelopment")

`WaveDirector._sea_*` (shared: any story with a `"sea"`); `SortieGen.compile` makes the bands.
- **The bands:** 44 loose bands of 60-160 BETA (Tank-class 85 %, Grappler-class 12 %, Destroyer-class 2 %, Soldier-class
  1 %), seeded from the roll. They run down the valley from 2.5 km past the Nakamura Line to 1.5 km past the cluster,
  2.2 km across round the road, each marching on the line at 4-7 m/s.
- **Cheap far off:** distant bands are drawn as masses, and near a pilot a band breaks up and hunts. They're laid out
  and woken 3 a second, nearest the line first (all at once was one 300 ms frame).
- **ENVELOPMENT:** a band within 1.8 km of the flight's lead, if its roll is under 40 %, swings out to its own
  bearing on a ring 450 m round the flight, off a flank or the rear, at 1.6x its pace, then closes in. The rest keep
  on at the line (MISSION_RULES 3.2).
- **The tide:** a spent band, or one at the line, goes back to the far end once nobody can see it.
- **Dust:** a formation's `"dust"` scale (Swarm). Bands 0.3, the director's waves 0.5; at full, 36 bands made one
  brown wall that hid the sea.
- **The cluster's own herd** is down to x (cluster / 4)^0.3, about 730: the sea is its screen now.
- **Checked:** seed 9104 from push_in, windowed, 40 s: 59.5 fps mean, 1 % low 27. The two 340 ms frames in the first
  windowed run were the screenshots' PNG saves. Bands enveloped every 5-15 s. Shot:
  `deliverables/laser_near_field/the_sea_push.png`.

### THE SEA's cost (2026-10-28, the Developer: "my fps has been NUKEd", 30 fps in the kill)

- **Cause:** with the sea and the split, ~8,900 BETA alive, and every formation within 1.2 km of a human rolled every
  tick, each roll re-placing everyone that had left its mass and its dead: ~30,000 re-placements a second by the end.
  The director also counted every BETA in the sea once a second (8 ms spikes).
- **Fixed:** a band's head count a quarter of the bands a tick; a band broken up (under 25 % of its living in its mass)
  or worn down (under 60 % alive) stops rolling; rolls every tick within 500 m of a human, every 2nd to 1.2 km, every
  3rd to 3 km, every 9th beyond; one band woken a tick; one recycled a tick.
- **Headless, seed 1411471118 from kill_in, 60 s:** physics 5.08 -> 4.21 ms a frame (3.81 with no sea), mission.advance
  0.78 -> 0.44, the mission's worst tick 16.6 -> 14.4 (a one-off), 1 % low 30.9 -> 37.6.
- **Also found:** stale headless helper runs from 2026-10-25 still running (one a full core for three days) and other
  sessions' preview windows open, all eating CPU while the Developer plays.

## Balance (2026-10-27)

- **The 120 mm stops on a Destroyer-class's crest** (Weapons._penetrate): no damage, sparks and the clang. The legs,
  flank, belly and back still die to it. This reverses 10-25's "even kill destroyers front on".
- **CLAWS PROOF** (Swarm, `CLAW_RIFLE_BIT`): a 36 mm round on a Grappler-class's claw does nothing, to the claw or
  through it. The 120 mm, the blade and blasts still break them; the gap between the clubs, the flanks and the back
  as ever.
- **Destroyer-class doubled** through the packs: waves 4 / 5 / 5 / 5 (cap 5), twice the packs a stage, twice as
  often.

## THE SPLIT (2026-10-28, the Developer: "splitting up the two wings so they are a bit further apart, hunting 2 (or 3)
## big groups of Laser-class. Still get that big battle feeling")

- **Two Laser-class groups** of 9-11 each (`laser_cluster` [9, 11] per group, `nest_groups` 2), each with its own
  escort herd and shields, in the sea. The ROLL line prints the total (`2 groups (20)`).
- **SHIDEN's split** (`OtherWing._split_tick`, other_wing.json formation `"split"`):
  - It's on station over the line and up the push.
  - At THE SATELLITE FIX it claims the group furthest from the flight's lead and goes in at NOE to `hold_r` 1.7 km
    short of it, outside the near field, orbiting there at speed.
  - When the flight's kill starts it goes into its own kill: its lead on a post `post` 450 m off the group, its
    machines grinding it, facing it (`face_at`, THE FRAY).
  - Its group down: back abreast to help.
  - Its herd watch is on, so it calls its kills and "Taka-1, this is Shiden-1. Group down!" over the net.
- **The flight's waypoint** (`Story._laser_herd_point`) leaves SHIDEN's claimed group alone while SHIDEN lives and
  there's another group. When theirs is the last left, or SHIDEN's gone, everyone's on it.
- **The fix's line** is now `st_aj_cp_satfix2` (CP, clip_qc 10/10; "2,000 metres", since the first take misread
  二キロ as 20 km): 衛星がレーザー級を捕捉した。二つの集団に分かれていて、それぞれ十体ほど、二千メートルほど離れている。タカは手前の
  集団を、シデンは奥の集団を叩け。... / "The satellites have fixed the Laser-class. They're split into two clusters of
  about ten each, a couple of kilometres apart. Taka, you take the near one; Shiden, the far one. ..."
- **Checked once** (seed 4220423842 B, from push_in, `--invuln`, 260 s headless):
  - The split at the fix (25 s), the attack at the kill (73 s), the flight's point on herd 0.
  - Hard: at 240 s 15 of 20 Laser-class still alive; TAKA 01 and 02 and SHIDEN-2 lasered; the AI's rounds low
    (03 17 %, SHIDEN-1 empty). The test's autopilot player was left 8 km behind (a test artifact), so the flight
    fought a gun short.
  - Not yet: the optional third group (the race), and a windowed perf check of two kills at once.

## 5. Order of work (each step shown and committed before the next)

1. The near-field rule in LaserNet behind its switch, with a CEILGRID / `--ceillog` printout and a screenshot of
   the HUD bubble.
2. The mission entry (`hunt_laser_anime.json`, `data/sorties/laserjagd_anime/`) cloned from v2's data; the
   at-the-line start; the no-Soldier mixes; the stream pace.
3. The flight of 8 (element B in formation), with a perf check.
4. The Destroyer packs' two goals and the hunter-killer packs (the swarm's attention rules, shared).
5. The satellite fix beat during the push, with the artillery timed off it.
6. Parse-boot each step; the Developer says when to fly it.
