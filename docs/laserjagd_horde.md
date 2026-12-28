# OPERATION: LASERJAGD - HORDE (hunt_laser_horde)

The Developer, 2026-11-18, after the horde playtests: "instead of the odd packs of very densly clustered beta, I want to
try one huge wave, within our budget, that is moving towards the line. Spread out ... It will still have clusters of
laserclass within the general horde at large, but the spreading out will help the laser class target since they get
bodyblocked by their pals so much"; "beta kept at a high level (within budget) with new droves moving in constantly, so
the pressure is on to kill the beta before you deplete resources". A subvariant beside LASERJAGD, not a replacement.

## Built on

`data/sorties/laserjagd_horde/sortie.json`, `"base": "laserjagd_v2"`, which is itself built on `laserjagd`.
`SortieGen.definition` resolves the base chain (up to 4 deep), and `SortieGen.pack` falls back to the base's folder, so
HORDE flies LASERJAGD (NEW)'s stages, story, briefing and bombers. Its own files: `sortie.json` (the horde, the
director, the grades) and `push_contested.json` (the push's fact and briefing text: no push waves here).

## The horde

- `horde_n` (6) slices side by side across the way in (roles `nest.h0`..`nest.h7`, `SortieGen.HORDE_W` 760 m apart,
  every other one `HORDE_STAGGER` 260 m back): one ragged front ~4.5 km wide, ~0.9 km deep.
- Each slice 230 BETA (x the grade's nest count: C 0.9, B 1.0, A 1.05, S 1.08), 3-5 Laser-class (~24 in all) spread
  70 m in their cluster, the shields round them as LASERJAGD's.
- THE MIX ("drop soldiers to like 4 or 5, they are useless ... slices that are slightly different"): about 71 / 19 / 5 / 5
  Tank / Grappler / Destroyer / Soldier-class, each slice its own a little off it. The grades set only the count.
- The whole wave marches on the line (LASERJAGD's march).

## The droves

The director's stream with `"from": "behind"` (`WaveDirector._stream_tick`): one every 12-18 s, formed up
`arrive` 1.6-2.2 km behind the horde's middle, anywhere within `spread` 2 km either side, rolling on the line at
`speed` 7 m/s (into the back of the horde). `sea_ok`: on the coast, where the horde's back is to the sea, they form up
offshore and wade in. Held while the map's awake BETA are at `max_total` (C 1300, B 1450, A 1500, S 1550); the hold's
waves held by the same cap. 170 each, 4 Destroyer-class, cycling four mixes round the horde's (`director.stream.mixes`).
No Laser-class in them ("i dont think so for now"). No push or kill waves, no reinforcement trickle: the horde is the
push. The hold, the flankers, the bombers' follow-on and the carpet as LASERJAGD's.

## v2 (2026-11-18, the Developer: "more dispersed ... triple the spacing so they cover a HUGE area. big laser packs, but also throw in the odd laser into the mix"; "valley floor, but we spread them out more than now so they kinda fill the valley up"; "use 8 TSF's as well not 4. the other 4 can fight further away from us")

- 8 slices of 170 (role nest.h0..h7). A zone's own `"horde"` table places them by hand (SortieGen._horde_slice: each slice's
  centre and spread): Kitayama's two abreast up the valley floor, 4.5-14 km north of Nakamura, ~1.9 x 2.6 km each, 90-96% open
  ground (KITA-SAWA and OKU-GAWA had put the old horde on the wooded slopes); the coast's in two rows across the coastal plain
  between the shore and the line (the old spacing x3 put half of them in the sea). A zone without one: 2280 m apart, every
  other one 780 m back, rx 1140 x rz 990 (the sortie's horde_w / horde_stagger).
- Laser-class: slices h1, h4, h6 a big pack of 6-7 (within ~90 m); the rest 1-2 lone ones anywhere in the slice
  (laser_spread 700): the ceiling over the whole wave, not only round the packs. ~27-32 in all.
- THE OTHER FLIGHT (SHIDEN, data/sorties/laserjagd_horde/other_wing.json): flies with you, splits off at the kill for the three
  groups farthest from the lead (split "pick": "far", OtherWing._split_pick), up the valley, away from your fight.
- kd_packs strike_max 7: the big packs are still a strike.
- Placement sheets: deliverables/laserjagd_horde_placement.png (the options), deliverables/laserjagd_horde_v2_ingame.png (as
  built, from the debug scenes ljh_strike / ljh_strike_coast). Not playtested yet; the bombers' carpet over the spread-out
  wave not checked.

## v3 THE WALL (2026-11-18, the Developer: "it doesnt need to be lots of smaller packs, just a huge dispersed wall that you are trying to navigate through ... with laser class in the middle instead of in the back, in a few clusters"; "clusters but with the odd scattered guy for pressure"; "with the reinforcement system the horde scene used")

- THE WALL: the 8 slices, 155 each, overlapping (Kitayama rx 950 x rz 1500, the coast rx 1400 x rz 800: off the slopes and out of
  the sea), every one with an explicit "lasers" (0 or 1) so the swarm's FORM_SPREAD x1.45 doesn't widen the laser-less ones.
  ~34 BETA a km2 (the horde test scenes ~375).
- THE CLUSTERS: 4 formations of 5-7 Laser-class + 25 escorts (role nest.c0..c3, the zone's "horde_clusters"), in the middle of
  the wall's depth. THE LONE ONES: one in every other slice (laser_spread 800). The hunt: each cluster and each lone one.
- THE TOP-UP (WaveDirector._stream_tick, a stream's "top_up"): every 8 s, 100+ short of max_total, a wave of the shortfall
  (100-strong pool formations, up to 6 at once), 2.2-2.8 km behind the clusters' middle.
- SHIDEN takes the two farthest targets (split packs 2, pick far).
- INSPECT scenes ljh_inspect / ljh_inspect_coast (DebugScenes.inspect): solo, invulnerable, the BETA frozen (no march, no
  speed, no waves), the Laser-class muted. A Destroyer- or Grappler-class next to you may still lunge. --freecam-at=x,y,z,yaw,pitch
  works on story presets (shots). Screenshots: deliverables/laserjagd_horde_v3/.

## v4 (2026-11-18, the Developer: "on horde everyone flies as a massive block of 7 instead of 2 wings"; "I dont want them flying in NOE constantly, they should go to jump mode, and try and blaze away a bit, thin the numbers down"; "adding more laser class in reinforcement waves ... 4 minutes of fighitng")

- TWO WINGS: SHIDEN's station 650 m out, 250 m back off the lead (was 152 m abreast: one block).
- THE GRIND for every group (kd_packs strike_max 0; SHIDEN's split "grind": true): the flights in jump mode, pushing through the wall
  and thinning what's near, NOE only to get there and to break off. A human SL can still order the strike.
- THE LATE LASER-CLASS (WaveDirector._late_tick): three more groups of 2-3 Laser-class (30 escorts each), lurking out of play till
  2:00, 3:30 and 5:00 into the kill (sooner once the rest are dead), then formed up 2.2-2.8 km behind the wall, rolling on the line.
  Counted as still to come (Swarm.late_pending, LaserNet.nest_state), so the kill and the bombers wait for them. --late-k=0.1 for tests.
- Checked (30-75 s debug runs): the grind called and taken up by all 8, the late groups in on time, SHIDEN on its new station.
  Not checked: a whole run's length, deaths under the grind (SHIDEN-4 lost in 48 s on the coast), co-op clients (the late groups'
  Laser-class are made real on the host only).

## Playtested (2026-11-19)

The Developer, after a full run on the coast (grade B, v4 THE GRIND, late Laser-class): "mission is excellent now, its the
perfect balance - you can fly through beta but there are alays some around, and its always pressure and danger". Keep this
balance: the wall's density, the top-up, the late groups and the grind as they are.

## Open

- The push briefing step is subtitle only (LASERJAGD's recorded `sj_b_push2` says "two advance waves").
- First check (coast, seed 7101, B, auto story, invulnerable, 330 s): 1,380 + droves, 1,450-1,560 awake, droves
  held most of the early fight; 59.8 FPS mean, 1% low 37.1 (RTX 4090, in-game). Not playtested.
