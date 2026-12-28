# CULLING OPERATION v2: THE GREAT CULL (design, 2026-11-22)

Read docs/MISSION_RULES.md first. v1 (docs/missions/culling_op.md) is what this replaces: same template id
(`culling_op`), same sortie type (`cull`), same generator (`tools/sortie/gen_cull.py`), same map (THE DUSTBOWL).

## The Developer's brief (2026-11-22)
"It kinda sucks and is a bit boring with not much happening. I want you to make it a GIGA fun mission, ask GPT for help
where needed, a good reference point is the laser jagd horde since I think thats really fun (albeit a bit short).
Something like move to a huge herd, land in the middle with your TSF buds, blast apart the swarm, vary the make up so
some packs are just tanks and grapplers, some are destroyer walls moving, some are mixed herds requiring more care,
sometimes there are laser packs. Use the dynamic game director guy for pacing, add in some combined arms e.g. maybe
there are other TSF's as part of the mission in the far background, you could go help them, maybe some are injured and
need a rescue etc." Then: "any other interesting ideas you have add em". GPT was asked for archetypes, pacing and side
events (room main, 2026-11-22); its archetypes are the basis below.

## What was wrong with v1
6-9 small packs (80-130) standing still, asleep until you were 950 m off: fly, kill 100 BETA, fly 3 km, repeat. No
pressure between fights, nothing moving, nobody else on the map.

## v2 in one line
4-6 HUGE herds (250-550 each, BEACHHEAD-dispersed), each a different ARCHETYPE, some of them on the move; the flight
drops into each one and grinds it while the DIRECTOR feeds droves into that fight from beyond it; SHIDEN flight hunts
its own herds across the basin (and calls for help when it gets into trouble); the army's in the basin too and gets
cut off; the background battle never stops.

## The herds (archetypes)
Each herd is a hunt group (SortieHunt) made of 2-4 formations spread over ~0.8-1.4 km (BEACHHEAD's thin cells, not a
blob), a "herd" label the HUD and CP use, and a behaviour.

| Archetype | Label | Size (B) | Mix T / G / D / W / L | Behaviour |
|---|---|---|---|---|
| STAMPEDE | TANK-CLASS STAMPEDE | 300-420 | 75 / 25 / 0 / 0 / 0 | Fast surge (11 m/s) the moment it wakes: a sea of small stuff, grinding fodder. The "blast apart the swarm" herd. |
| CRUSHER KNOT | GRAPPLER-CLASS HERD | 180-260 | 50 / 50 / 0 / 0 / 0 | In the gullies / canyon spots: close-combat trap, punishes landing badly. |
| MIGRATION | MIXED HERD | 380-520 | 55 / 22 / 3 / 18 / 1-2 lone L | On the move across the basin (3-4 m/s along a route of spots). Needs care: a lone Laser-class or two inside. |
| LASER HERD | LASER-CLASS HERD | 220-300 | 60 / 25 / 0 / 15 + 5-7 L | On high ground; the Laser-class spread through the screen (not one clump). Stay low, go in under. |
| DESTROYER WALL | DESTROYER-CLASS WALL | 28-40 D + 120 T screen | set piece | MARCHING on an army position (the gun line in the basin) at 6 m/s, abreast. One per sortie at most (MISSION_RULES 3.1), B 50 %, A/S 75 %, C never. CP warns first; the guns fire on it. If it reaches the guns: the guns are lost (no more artillery on the herds). |

Placed totals ~1,600-2,300 (asleep and hidden till woken: cheap); awake held at the budget by the director (max_total).

## The fight: drop in and grind
- The lead flies NOE to a herd, calls the drop ("TAKA, we're going down into them!"), and the flight lands INSIDE its
  edge (ring standoff 140 m, "fight": the wing on its own kill picks, jump mode / legs as they choose).
- The herd's mass surges at the flight (as v1) but bigger and spread: always something to shoot, never one blob.
- **THE DROVES (director pace "cull")**: while the flight is fighting a herd, droves of 90-120 form up 2.2-2.8 km
  BEYOND the herd (the far side from the flight, over the horizon) and roll into it at 8 m/s: a herd fight stays big for
  2-4 minutes instead of melting in 40 s. Held at max_total (C 1,250 / B 1,400 / A 1,450 / S 1,450). Between herds
  (the transit) the director goes quiet: THE LULL is the walk/fly to the next herd.
- **ESCALATION**: each herd destroyed raises the droves' cap and rate a step (the "ramp" by herds down), so the late
  herds are heavier than the first.
- The herd counts as culled at 12 % left (v1's rule); the droves stop the moment it's culled (the mop-up takes the rest).

## Combined arms
1. **SHIDEN FLIGHT (real, 4 TSFs)**: launches with TAKA, then hunts its OWN herds across the basin (OtherWing hunt mode
   "cull": the nearest found herd at least 2.5 km from TAKA's lead; it grinds it). Its kills count. When it's in
   trouble (two down, or one pilot ejected), it calls for help: THE DISTRESS CALL (below).
2. **THE ARMY IN THE BASIN**: a gun line (howitzers + MLRS) and a tank platoon at a firebase in the basin, firing on the
   herds the flight is fighting (AL + HE, MISSION_RULES 1b). The Destroyer wall marches on it.
3. **THE BACKGROUND WAR** (front_life "flights", cosmetic): other flights fighting over the far basin, now and then one
   burned down by a Laser-class beam; batteries thumping from the rim.

## The events (one or two a sortie, rolled; GPT's list, trimmed to what our systems carry)
1. **SHIDEN IN TROUBLE** (always possible; emergent): SHIDEN lead calls "TAKA, we're pinned, we need help!"; the lead
   takes it as her next job (first priority, like v1's convoy/cut-off). Ignored: its machines go down on the radio.
2. **THE CUT-OFF PLATOON** (rolled, ~50 %): an A-6 Wadatsumi pair / tank platoon on a recon push, cut off at a spot with a
   herd closing on it (SND's "cutoff" twist, reused). Saved: CP thanks you, the guns get spotting (a bigger share of AL
   on the next herd). Lost: overrun on the radio.
3. **A PILOT DOWN** (emergent): any ejected pilot (TAKA's or SHIDEN's) is collected by the army's recovery tank
   (GroundRide, `ride_home` the firebase): cover it on the way.
4. **THE FORT-CLASS DROP** (v1's, kept): a Fort-class with a herd may let Laser-class out when you near it.

## Extra ideas (mine)
- **THE NOISE** (the herds hear the guns): a fight is loud. Every 45 s of a herd fight, the nearest sleeping herd within
  3.5 km wakes and starts walking toward the noise (4 m/s): stay too long and a second herd joins, so kill fast. One at
  a time, never the wall.
- **THE TALLY**: CP calls milestones of the flight's kills (500, 1,000, 2,000, 3,000: "That's a thousand. Keep going.").
  The debrief names the total.
- **THE LAST HERD**: when one herd's left, it isn't standing still: it's moving off toward the massif (escape), so the
  end is a chase.

## Pacing arc (B, ~25-30 min)
0-3 transit (quiet; the background war on the horizon) -> herd 1 (usually a stampede or a crusher: easy-ish, 2-3 min with
droves) -> lull -> herd 2 (mixed / migration) with THE NOISE likely -> an event (cut-off / SHIDEN) -> salvo -> herd 3-4
(laser herd; the wall if rolled, at its own time: it's marching from the start, the warning at ~9-14 min) -> the last
herd running -> RTB. The clock (recall) as v1's.

## Rules check
- Waypoints: the hunt's one point (SortieHunt), unchanged. The droves never form up within 1,900 m of a pilot (the
  director's CLEAR_R) and arrive over the horizon (3.3).
- Destroyer-class: herds carry a handful at most; the wall is THE set piece (one, B+).
- Not easier: more BETA, more pressure, scarcer fuel unchanged.

## As built (2026-11-22)
Code (shared systems, no per-mission copies):
- `SortieGen._cull_herds` (scripts/sortie_gen.gd): THE HERDS, THE FIREBASE (a hunt target + its allies from the role table's
  `cull.firebase`), THE WALL, THE CUT-OFF (the table's `cull.cutoffs`). Used when the knobs have `archetypes`; THE STRIKE and
  v1-style knobs are untouched.
- `SortieHunt` (scripts/sortie_hunt.gd): per-group `arch` / `surge` / `route` (migrating herds) / `wall` / `call_at`; the lead's pick
  without the ETA term in the cull, SHIDEN's herd +400 unless it called for help (-700), THE WALL within 5 km of the guns -900, the
  herd she's in -120; `ring_standoff` 150; the `hunt_fight` point (the lead within 3 km of her herd, or ringing it) for the director;
  `_herd_tick`: THE WALL's call, THE CUT-OFF at `at_t`, THE NOISE (every 90 s of a fight, 2 a sortie, under 1,100 awake), SHIDEN's
  distress, THE LAST HERD (moves off for the massif's foot), THE TALLY. The 75 s stall rule only for a herd in a fight. The surge goes
  for the nearest pilot (SHIDEN's herd turns on SHIDEN). Debrief: "HERDS CULLED: n OF m - BETA KILLED: k - FIREBASE HAGANE HELD/OVERRUN".
- `WaveDirector` (scripts/wave_director.gd): `toward: "hunt"`, `from: "beyond"` (formed up on the herd's far side from the lead),
  a stream `ramp` by herds culled, `per_fight` (droves into one herd at most, then it's left to collapse).
- `OtherWing` (scripts/other_wing.gd): `ow_mode "cull"` (`_cull_tick`, `cull_trouble()`): SHIDEN's own herds, never THE WALL or a
  herd with Laser-class in it.
- Test flag `--cull-k=k`: x THE WALL's call, THE CUT-OFF's moment, THE NOISE's gap.

Data: tools/sortie/gen_cull.py writes data/sorties/cull/ (stages START, RECON, THE HERDS brawl/mixed/heavy, EVENTS quiet/wall/
cutoff/both, LASER-CLASS, FORT-CLASS, HUNT, END, RTB; other_wing.json from LASERJAGD: HORDE's with a cull station), the template, the
zone's role table (firebase, cutoffs), the lines (text only) and Kuze's briefing (cl_b_how, cl_b_army new). THE BACKGROUND WAR is
the sortie's `front_life` (3 far flights, the odd one lased down; no batteries of its own). Stale v1 pack files mothballed.

GPT's critique of the first build (room main, 2026-11-22), taken: per-herd drove cap; THE NOISE rarer; THE WALL before SHIDEN's
distress; five lines reworded. Not taken: pausing the wall during a rescue (the lead's priority settles it instead).

### Checks (headless debug scenes, 120-200 s each, invulnerable player idle; no FPS numbers: headless)
- `--sortie-validate`: 864 combinations over 9 stages, 0 bad.
- cull_herd_fight (B, seed 7300): five herds 238-499, the wall (136, 26-34 Destroyer-class) 6.6 km off the firebase when called;
  SHIDEN culled its Grappler-class herd in ~96 s; the lead stayed on the moving mixed herd with droves rolling in (awake held
  1,000-1,200); with `--cull-k=0.12` THE NOISE, the wall's call and THE CUT-OFF fired (platoon saved 4 of 4), the lead back to her
  herd after. An earlier run: SHIDEN lost two on a Laser-class herd + Fort-class drop and called for help (now it skips those).
- cull_stampede (A, seed 4411): the background war up (11 far TSFs, ~0.07 ms a frame), herds 218-554.
- The AI flight takes real losses in herd fights (arms lost, one wingman killed in the cut-off): watch this in the playtest.

### Open
- Not playtested. Length (aim 25-30 min), the herds' sizes, the droves' caps and the ring at 150 m are first numbers.
- FPS not measured on a real GPU (awake held under LASERJAGD: HORDE's 1,450).
- All st_cl_* v2 lines and cl_b_* are text only: voice after approval.
- The ejected-pilot rescue is GroundRide with `ride_home` at the firebase: only tanks within 150 m pick a pilot up, so in practice
  rarely; a real "go and get them" rescue would be a follow-up.

### Pacing fixes after the perf test (2026-11-22)
The 35 min perf run (seed 7300, B) showed: Taka's AI flight dead by 6 min (crashed into the herd, crushed, lased) and the
invulnerable test pilot dry by 7.5 min, so only the guns and two SHIDEN machines were killing: the wall took 9 min, a Laser-class
herd never died, and the stall rule wrote off a 457 herd with 347 left. Fixed:
- The 75 s stall rule only for leftovers (35 % or less of the herd).
- `_cull_aim`: the lead goes 320 m behind THE WALL along its march (the soft backs), and at a Laser-class herd down to 3 of
  them (or 35 % of its body) for the nearest one still standing, not the herd's empty middle.
- The ring 260 m into a herd (was 150: the AI flight crashed into it), droves per herd 2 for the first (C 1).
Same seed after (headless, --cull-k=0.4, 15 sim min): 3 herds and the Laser-class herd culled by 4:10, the wall broken 74 s after
the lead reached it, Taka's first loss at 6:41 (was 3:38), SHIDEN called for help once. The cut-off platoon was lost while the lead
dealt with the wall (the wall outranks it): a real choice for the player. Taka's flight still all down by 9 min in that run (AI-only,
the test pilot dry): the AI wing's attrition in herd fights is the thing to judge in a real playtest.

### The Developer's first playtest (2026-11-22, report player-debug_2026-11-22_13-44-08, seed 545940322, B)
"touched a fort class got fucked up, no laser ceiling on map, teammates suck and died quickly". Taka-1 was killed by a Fort-class
stinger 8 s into the first herd (Fort-class stood 160-260 m off a herd: inside the lead's ring), Taka-2 swiped down by Grapplers a
second later; the player's shield melted to a laser before the herd was even found. Fixed:
- Fort-class stand 650-900 m off a herd (knobs "fort_off"), and the lead's point is FortClass.safe_spot'd out of an awake one's reach.
- Every Laser-class but a Fort-class's cargo is on the map from the start (knobs "lasers_known", story lasers_secret false): their
  ceiling shows; Kuze's cl_b_lasers and THE RULES say so.
- Taka's wingmen take THE GRIND in a herd fight (SortieHunt._wing_grind), as SHIDEN does. Check after (240 s, seed 7300): no machine
  lost to the herd's Grapplers or Tank-class; two lost to Laser-class at point-blank inside Laser-class herds (fair by the rules).
Also from the same session, the F-4's 120 mm "virtually impossible to hit the fort class legs": Weapons._find_aim_point didn't trace
Fort-class, so the guns converged on the ground behind it (or 600 m out) and a round from a muzzle off the sight line passed beside the
leg. Now the nearer of the BETA and a Fort-class (FortClass.trace_all: legs, knees, hide) is the point. --aimlog prints what it's on.

### The Developer's second playtest (2026-11-22, report player-debug_2026-11-22_18-27-40, seed 582754250, B)
Reports #1, #2 and #4-#8 (#3, G on the pintles in AUTO, was cross-mission and handled elsewhere). Fixed:
- #1 / #2 "doubled laser class line", "voice lines are a total mess from CP": with lasers_known every Laser-class group was confirmed
  at the hunt's start and each one's "found" said st_sd_cp_lasers (three times in 13 s), then CP's tasking and "recon has located the
  herds" said the same thing twice. Now a group found by "laser" in the hunt's first 5 s is silent (known from the brief), the
  Laser-class warning has a 45 s gap and rotates takes (_take: st_sd_cp_lasers_b / _c join once recorded, DEEP STRIKE's note too),
  and the cull's first recon batch has no call of its own (the tasking line covers it).
- #4 / #8 "is wasabi out of fuel?", "add proper stops for resupply and refuel using the new container for fuel": both flights were at
  0 % propellant by 14 min. RESUPPLY STOPS (SortieHunt._stop_tick, Resupply.stop_drop): a herd down with Taka's lowest tank under
  knobs "stop_prop" (55 %) or the rounds low, or the lowest anywhere under 22 %: CP drops 2 ammunition canisters and 2 fuel tanks on a
  rally spot clear of the herds and out of the Laser-class' reach; the lead takes the flight there, the wingmen hold a perimeter and
  take turns at the canisters and the tanks (Resupply._ai_drops now walks a wingman to a fuel tank for propellant), and the hunt goes
  on once everyone's filled (or 170 s). Up to 4 a sortie ("stops"); SHIDEN gets its own under 30 % between its herds. The HUD: SUPPLY
  DROP while it's inbound, then a small FUEL TANK pad. Briefing, Kuze's cl_b_fuel and CP's tasking say so now. Check
  (cull_herd_fight, --rs-drain-wing --rs-drain-prop=15): the stop called at once, drops down ~55 s later, all three wingmen rearmed
  and refuelled 32 % -> 100 %.
- #5 "whats happening": the lead left the wall for the cut-off herd with nothing on the HUD but the objective changing. The
  objective note now says why (an army unit cut off / SHIDEN in trouble / the wall marching on the firebase).
- #6 "stop with the obnoxious ground markers everywhere, the big circles": the cull's herd waypoints are route points now (edge
  arrow and distance, the herd on the map), no 400 m ground ring.
- #7 "what now" (ejected, on foot, objective still "CULL THE WALL"): on foot the objective is "ON FOOT - GET TO FIREBASE HAGANE"
  with its waypoint (GroundRide's home, where the army's vehicles will pick the pilot up).
Not fixed: Taka-1 was killed by a Laser-class at 66 s on the way in (the log doesn't reach back that far); the lead's transit path
doesn't route round the known Laser-class ceilings yet.
