# LASERJAGD BEHIND THE LINES (working name: DEEP STRIKE): TAKANE

Status: BUILT 2026-11-21 (the Developer: "build it all using your best judgement"), awaiting a playtest. Template `deep_strike`
("LASERJAGD: DEEP STRIKE"), sortie type `strike` (data/sorties/strike/), written by `tools/sortie/gen_strike.py`; TAKANE's role
table by `tools/gen_takane.py`. The new lines are written, not recorded (`"unvoiced"`: st_sk_* in data/radio_lines_strike.json,
sk_b_* in data/briefing_lines.json); the bombers' and the payoff's are LASERJAGD's own.

## Rework 2026-11-22 (the Developer via the Overnight agent: "a massive horde but quite spread out", "more going on around you,
## rocket salvos landing, artillery, so it's not boring and lonely")
- **The horde:** 1,100-1,300 (S 1,300-1,500) as seven (S eight) herds of ~230 m scattered over 2.6 x 1.6 km (horde "subs",
  "sub_rx"); its Laser-class herds just off them. This replaces the dense blob of the playtest 1 fixes below.
- **The ambient fire** (SortieHunt._ambient_tick, knobs "ambient"): the line's guns (`bg_guns`, 4 SPGs at role:battery.guns,
  19 km reach) fire a 25 s mission every 40-70 s on a herd 1-7 km from the player (Laser-class herds too), never within 900 m of a
  pilot; two long-range launchers (`bg_rockets`) send a salvo over onto the horde every 55-90 s. 02 / 03 call the first of each.
- The screen scene: ~2,000 BETA alive, 360 awake, 60 fps.

## Playtest 1 fixes (the Developer 2026-11-22, reports #18-#24, seed 4019149734)
- **#19 / #24 "tons of tiny boring packs" / "not exactly a horde":** LASERJAGD (NEW)'s layout. Every Laser-class group stands inside a
  herd of its make-up (69 / 26 / 4 / 1): the screen 3 x ~150 with 4-5 each (scattered 4 x ~105, cluster 2 x ~115 + one ~255 with
  8-12). The floor's six to nine small packs became one to three big herds (170-250). The horde dense: 650-760 in 420 x 300 m
  plus its Laser-class herds (110-150 each) inside it, ~1,000 in all (S: 820-950 + 130-170 each). Also fixed: the horde roll's
  `"strike"` knob used to replace the whole strike block, so the horde's size and screen never applied (SortieGen._strike_merge).
  The horde scene: ~1,770 BETA alive, 667 awake, 60 fps.
- **#20 "ai teammates just fucked off":** after the screen, `supply_form` holds the lead for the player (near 600 m or 45 s) before
  the flight goes to the drop together.
- **#23 / #24 the wing standing still:** the drop's `"land"` lead parked the wing (Story's home rule) and nothing unparked it.
  `park false` now runs at the drop, the horde, a failed drop and the bombers.
- **#21 the fairings:** none any more: the shared container (and the fuel tank) flies in bare, only the motor comes off (Resupply).
- **#22 "how do i resupply?":** every RESUPPLY beat's key says how (land by one, stand still). A **fuel tank** comes down with the
  containers (the shared fuel pod, as THE CULL's stop); the planned drop is never a wild miss.
- **#18 the same Laser-class line again and again:** in strike mode every find gets one of CP's six new takes (st_sk_cp_found_1-6,
  recorded on v4) instead of the S&D alarm; 01's warning once.

## As built (what differs from the draft below, and why)
- **The hunt:** SortieHunt's strike knob. Only the Laser-class groups count; phase 1 is the screen, phase 2 the horde's own
  (hunt_phase cue). The packs and the horde are in the way, not the objective.
- **The resupply:** "strike_drop" picks the first sheltered site no living Laser-class group can see (a line from its eye to
  a container 120 m over the site), else the diversion. The diversion is three long-range rocket launchers (data/allies.json
  `mlrs_lr`, range 32 km) at the south edge, 45 s on the Laser-class that see the site, then AL rounds and the containers
  fired into the window. Lost to the lasers: the diversion's turn, then "no resupply".
- **Propellant:** the standard tank (the CULL's light one is too small for 25-30 min) and no refuelling: the containers carry
  ammunition only (lore: refuelling is from the frames).
- **The bombers:** on time or late; the "one flight lost" variant was left out (it needs a Laser-class shooter far in the rear,
  which a cleared map doesn't have). Laser-class alive anywhere (a Fort-class's drop, say) still thins the carpet (Bombing).
- **The way out:** clean, or the pickup moved to the far east hills; "pursued" left out for now (the woken packs and the horde's
  survivors follow anyway).
- **Tests:** debug scenes play_strike, strike_screen, strike_drop (the diversion), strike_horde, strike_bombers;
  `--mission=deep_strike --sortie-validate` (2,592 combinations, all pass).
- **Not checked yet:** a full run's length (aim 25-30 min), the balance, the containers' landing in the gully in a real run,
  the wing's behaviour inside the horde.
Read docs/MISSION_RULES.md first. Shared systems only: SortieHunt (the hunt), SortieGen (layouts, rolls), StrainWatch
(Fort-class drops), Bombing (the carpet), SortieGrade (the hidden grade), the emergency salvo. No per-mission copies.

The Developer, 2026-11-21: "it will be laserjagd but not a desperate front line defence thing just a behind enemy
lines" ... "also consider this would be a search and destroy / patrol option potentially, so keep that flexibility.
There will be no defensive line here".

## The idea
TAKANE is BETA country now: the line is 20 km south. A BETA concentration is massing in the north of the basin for the
next push. The bombers can flatten it, but only once the Laser-class screening it are dead. So one flight goes in
behind the lines, hunts them down across the countryside, waits out the bombing, then gets home.

No line, no army on the map, nothing to defend. The pressure comes from being alone out there:
- **One tank.** Nothing to refuel from (CULLING OPERATION's light tank, `propellant_capacity` 90).
- **The clock.** The bombers are on a schedule.
- **Packs that wake as you pass.**

## How it flies (aim: 25-30 minutes; the Developer 2026-11-21: "we are aiming for a longer mission e.g. 25-30 minutes")
| # | Phase | ~Time | What happens |
|---|---|---|---|
| 0 | Briefing | | Kuze: the concentration, the screen, the bombers' window, no support out there but one supply drop. |
| 1 | The way in | 3 min | ~10 km NOE in from the south edge, low over the south hills: past KAMIOKA's ruins or round them. Packs on the floor stay asleep if you stay low and quick. |
| 2 | The outer screen | 8-10 min | Recon gives circles for the Laser-class groups in the south and middle of the basin (rough: on nobody's map until seen). The lead takes the nearest. Each stands on high ground (a knoll, TAKANE-YAMA's flank, a ruined town's tallest blocks) with a screen of Tank-class and Grappler-class round it. Packs across the floor (BEACHHEAD's spread, MISSION_RULES 3.6) wake as a pilot comes near and come after the flight. |
| 3 | THE RESUPPLY (the reprieve) | 3-4 min | Halfway, low on ammunition and propellant: the drop (below). A breather: the wing lands, rotates through it, talks. |
| 4 | The horde's own Laser-class | 8-10 min | The concentration on the north floor has Laser-class IN it (the Developer 2026-11-21: "also want some lasers in the main horde though as well"): one or two groups inside the mass, the hardest part of the hunt. Go in on the horde's edge, kill them, get out before the mass turns on you. The bombers can't come while any of them stand. |
| 5 | The bombers | 2 min | The last of the horde's Laser-class dies: the bombers are called in (or arrive on the clock). Any Laser-class left alive anywhere shoots bombers down and the strike is thinner. Get clear of the target box. |
| 6 | The payoff | 1 min | The carpet across the concentration, on screen and on the radio (LASERJAGD's payoff: the purpose of the sortie). |
| 7 | The way out | 3-4 min | South to the pickup. The woken packs follow. |
| 8 | RTB | | Home over the south hills. |

### THE RESUPPLY (the Developer 2026-11-21: "a reprieve / restock halfway through, where some supplies are brought in via those rocket pods, ideally somewhere out of LOS of the laser class, or there is a diversionary artillery / rocket attack when they get brought in")
After the outer screen, the shared SUPPLY CONTAINERS (scripts/resupply.gd: the rocket-delivered pods on their retros, the
front panel out on its rail; ammunition, and propellant this once, since there's no other refuelling) come down at a
**drop site out of the Laser-class's sight**. The lead picks it from a short list of sheltered spots on the map:
- the gully on TAKANE-YAMA's south flank
- the dead ground behind the south hills' crest
- KAMIOKA's ruins (low between the walls)

It picks the first one that no Laser-class still alive has a line to. Pods coming down on a lased spot get shot down (they
can be: the shared container dies to the lasers).
If no spot is safe (Laser-class left everywhere, or the roll), the drop comes in under **a diversion**: a rocket and
artillery barrage from the line, fired long at the horde's Laser-class, so they spend their shots on the shells
(LASERJAGD's AL rounds idea). The pods come down in that window, about 40 s. The grade rolls which one it is.
Then a short lull, 60-90 s: landed, restocked, the wing's banter (a talk about how it's going). The hunt then turns north
to the horde.

## Rolls (hidden grade, LASERJAGD's `grade_roll`, never shown)
| Roll | Variants |
|---|---|
| Way in | south-west (past Nishihara and the river) / south (past Kamioka) / south-east (round TAKANE-YAMA) |
| Recon | good (every group circled from the start) / patchy (half; the rest as the recon flights pass) |
| Laser-class | scattered (4-5 small groups of 2-4) / screen (3 groups of 4-6) / cluster (2 small + one big group of 8-12: a real ceiling over that part of the map) |
| Packs | sparse / spread / thick (the floor's sleepers) |
| Fort-class | none / one / two (each may carry Laser-class it drops when woken, the shared `fort_drop`) |
| Heavy Laser-class | none mostly; rare at A/S, on the north foothills: it has to die too |
| The horde's Laser-class | one group / two groups (inside the mass; at S one of them deep in it) |
| The resupply | a safe drop (out of sight) / under a diversion (the barrage draws the lasers; ~40 s window) |
| Bombers | on time / late (hold out longer, alone, low on fuel) / one flight lost on the way in (a second strike, later) |
| Way out | clean / pursued (a pack cuts across the exfil) / pickup moved (a longer run, ~4 km more) |

## Support
- **No artillery in range most of the time.** Instead there's one long-range rocket salvo on call, the shared barrage,
  for one Laser-class group, plus the diversion barrage if the resupply needs one. LASERJAGD always has artillery (the
  Developer 2026-10-19); this is how it's present behind the lines.
- **THE RESUPPLY** halfway (above): ammunition and propellant. The emergency salvo (canisters, ammo only) is still there
  for a bad run.
- **Chaff:** the usual load.

## Keeping it open for S&D / patrol
The map gets one place table (`data/sorties/zones/takane.json`) that any sortie type reads:
- **spots** (where a pack, a Laser-class group or a Fort-class can stand)
- **sectors** (what the lead sweeps with nothing to go on)
- **ways in and out** (insertion and pickup points)
- **towns** (KAMIOKA and NISHIHARA as named places)
- **the target box** (the concentration's floor)

With that table:
- **CULLING OPERATION** runs on TAKANE as a patrol by adding `"takane"` to its zones; nothing else changes.
- **SEARCH AND DESTROY** needs targets to defend, and there's no line here. So a patrol here would be the CULL's hunt
  ("sweep the valley, kill what you find"), not the S&D that leaks through a line.
- **DEEP STRIKE** is the same hunt in a new **strike mode**: only the Laser-class groups count as the objective, then
  the bombers. It's a knob on SortieHunt, as `"cull"` is.

## New work (vs reuse)
| New | Reuses |
|---|---|
| TAKANE's place table | the zone's points |
| SortieHunt "strike" mode (Laser-class groups are the objective; the rest are optional) | SortieHunt's cull mode: recon circles, the lead, the find, the mop-up |
| Bombers called on the last kill / on the clock; lasers alive thin the strike | Bombing (LASERJAGD's carpet) |
| The sortie type (stages above), its generator `tools/sortie/gen_strike.py`, template and lines | SortieGen, StorySortie, the grade roll, the salvo |
| Lines: Kuze's briefing, CP's calls, the bomber net, the wing on the way in and out | radio systems |

## Build order (show after each step)
1. The place table + the skeleton: in, hunt two outer Laser-class groups, the safe resupply, the horde's one group,
   bombers on the last kill, the carpet, out. No rolls.
2. The rolls one at a time (recon, Laser-class layouts, packs, Fort-class, bombers, way out, Heavy Laser).
3. Lines and voice (after approval of the flow).
