# THE SAKAIGAWA LINE: the map, LASERJAGD - THE LINE, CULLING OPERATION: THE LINE

Status: BUILT 2026-11-27, awaiting the Developer's playtest. Read docs/MISSION_RULES.md first.

The Developer, 2026-11-27: "New map and mission. Using the city builder for placing a few destroyed and bombed out town, with a
front line laid down across the map around its halfway line. The idea is behind the line, forests are still green, maybe a few
tiny intact towns etc, roads still driveable. Beyond the front line, its bombed out, forests bare, land pitted and cratered,
towns and roads destroyed, landscape wrecked. Have the LOD to one side show the sea ... the layout should be North south (...
beta coming from west). We want a front line as established with trenches from other maps, but also more fortifications, gun
emplacements, radar towers etc ... lots of missiles and artillery in staggered salvos etc. Then Like in laserjagd horde, a
similar beta placement, they gradually move across the map towards the line. This faciliates two missions, a laserjagd on this
map and a more general culling type mission, where the goal is to just kill large numbers of beta instead of just laser class".

## The map (zone `sakaigawa`, tools/gen_sakaigawa.py: edit that, re-run, re-bake)
- THE LINE north-south at x ~ 0, from the KITA-MINE range (north edge) to the shore; the front faces WEST (`front_dir [-1, 0]`).
- West, theirs: the wrecked country. The zone's `"front_band": {"deep": 0.62}` (FrontBand.deep, new) keeps the war-torn band
  from thinning out on the enemy's side: craters, bare dead trees, fallow fields, broken roads to the west edge. The towns
  KANDA (on the old national road, in the horde's way), ONO and NISHIMURA are city-planner towns with `ruin`.
  The Sakaigawa river runs down no man's land; knolls TENJIN / KOJIN / INARI / MYOKEN / SENGEN; the OGAMI ridge far out.
- East, ours: green. Tiny intact towns YASUDA, MINOSE, FUKUDA (parked cars, no traffic), the lateral road, the national road,
  FARP MINOSE, the forward airfield pad 12 km back.
- South: the sea (a real `coast` feature + the sea clipmap past the map's edge; the painted horizon flattens there by itself).
- Behind the line: the zone's `defences.ridge` sites (SeawallTowers, now with `ridge_front` / `ridge_reach`): 6 twin-gun
  batteries that fire over the trenches, 3 radar masts, 4 relay towers. Laser-class shoot at them when they have a line.
- Top-down: docs/maps/sakaigawa/top_v2.png. Shots: docs/maps/sakaigawa/shots_*.

## West-to-east: what had to change in shared code (north-facing maps unchanged)
- `SortieGen._from_side`: "the side the flight comes from" follows `front.front_dir` (was always +6 km south).
- `SortieGen._front_face`: allied groups placed at `role:front...` / `role:battery...` get the front's yaw added to `face`.
- Swarm formation key `"face": [dx, dz]` (set by SortieGen for nest formations when the front isn't north): the herd's
  Destroyer-class edge and its facing turn toward the line.
- The role table is hand-written (derive_roles sorts a front west to east). Horde slices: `rx` is depth, `rz` width.
- Not changed: the heavy bombers of `Bombing.start_multi` still fly due north (cosmetic).

## LASERJAGD - THE LINE (template `hunt_laser_line`, sortie `laserjagd_line`, tools/sortie/gen_line.py)
LASERJAGD - HORDE as it is (its wall of 8 slices, 4 Laser-class clusters, lone ones, top-up droves, late groups, the grind,
SHIDEN, the grades, the bombers) on this map only. Its own: a three-row core trench with about double the guns, the role
table's fortifications (5 strongpoints, 4 mortar batteries, 4 heavy batteries, 3 rocket batteries, a command post), thin flank
trenches to 7 km north and south, and a busier background front (front_life: 9 batteries, 6 rocket sites, firing 1.8x as often).
The wall starts 5-7 km west of the line, ~6.7 km wide, and marches east at LASERJAGD - HORDE's speeds.

## CULLING OPERATION: THE LINE (template `line_cull`, sortie `line_cull`, same generator)
The same wall and line. The objective is the flights' kill count: 1,000 (QUOTA in gen_line.py; Story's `until: {"kills": n}`).
No bombers and no GET CLEAR stage: count made, CP calls it, back behind the line, RTB. The Laser-class are still in the wave
(the ceiling) but aren't the objective. New lines are text only (`unvoiced`): st_lc_* (data/radio_lines_line.json), lc_b_*.

## Checks (2026-11-27)
- quick check passes. `--sortie-validate`: every grade's combinations compile for both (the validator's own "nest:3" probe
  reports the same two notes it reports for LASERJAGD - HORDE at HEAD).
- ljl_strike, 72 s windowed: the wave's centre x -5953 -> -5726 (east), the first drove formed up at x -8571 (behind it, west),
  3 lines / 39 sectors / 154 structures / 3,154 soldiers built in 2.2 s, 6 batteries + 3 radars + 4 relay towers placed.
- lcull_done headless: kill_done -> rtb_home -> "ending A, the hunt DONE".
- Debug scenes: ljl_inspect, ljl_strike, play_line, lcull_fight, lcull_done, play_line_cull.

## Thinned garrison (the Developer 2026-11-27: "thin out the literal soldiers it doesnt need tons of little guys, abstract it with
more gun emplacements and tanks / IFV's")
Every trench on a skeleton garrison (3,154 -> 1,205 soldiers), the guns up (core 30 HMG / 20 autocannon / 8 heavy / 12 mortar /
6 rockets; structures 154 -> 193), and 8 tank pairs + 7 IFV pairs dug in along the core behind the trench (gen_line.py armour()).
The armour's placement and facing not yet seen in a shot.

## The sea moved north; streams onto the line (the Developer 2026-11-27: "Move it north"; "The goal should be without me doing
anything, to stand on the line, as streams of beta make their way in, and get blasted to death by the line, it should be very
cinematic")
- The map is mirrored north-south on the way out of gen_sakaigawa.py (flip()): the sea is the NORTH edge, the range (now
  MINAMI-MINE) the south. Coordinates elsewhere in this note that mention north / south are from before the flip.
- THE FIRST STREAMS: six columns of 50 already 0.9-2.9 km out at the start, driven at the trench. THE STREAMS AFTER: the director's
  waves in the push and the kill, ~90 each every 16 s, formed up 2.6-3.2 km out anywhere along 6.4 km of line (a pace's own
  "spread", new in WaveDirector), at a run to 700 m; at most 280 near the line. The wall's slices 155 -> 120 and its top-up cap
  -250 to pay for them.
- Checked (ljl_strike headless, 150 s): 9 streams launched, 1 refused; the first was 34 of 88 at 1.2 km and dead before the
  trench; awake 1,560-1,590 (LASERJAGD - HORDE: 1,450). Not seen: how it looks from the trench (my shot missed), a stream
  reaching the wire, the start beats before the push (which pace runs there).

## THE WAR ROUND US (the Developer 2026-11-27: "a war not centered around us. Beta attack the line, in constant never ending slow
streams ... We go in with our mission, but the backdrop is a greater war going on"; "the attack might be happening in a more
localised region, we still need a good laserjagd-horde blob"; "cheap attacks down in the far distance thats fine")
This replaces the streams of the section above.
- THE WAVE: LASERJAGD - HORDE's wall, clusters, late groups and top-up droves from behind, unchanged (slices back to 155).
- THE STREAMS: columns of 45 walking in at 7.5 m/s, one every 14 s while the pool of 8 has one free, formed up 2.2-2.9 km out
  along ~3 km of line in front of our sector, each straight at the line in front of it; in EVERY beat from the first second
  (WaveDirector "default_pace": the pace of a beat that names none, and after the bombers), not only our push and kill.
  Six more already in no man's land at the start. The far line: front_life's cosmetic fire.
- Shared code: WaveDirector default_pace, a pace's own "spread" and "speed" for its waves; SortieGen passes default_pace.
- The hold's waves are the director's same thin formations now (more of them, sooner: the same BETA a minute).
- Checked (play_line headless, 7 min from the start): pace "line" from 1 s, streams launched through start, push and kill;
  quick check passes. Seen in that run (before the attack was narrowed): the streams are slow to die: most were still 20-43
  strong and 1.5-3.5 km out at 7 min, members breaking off to hunt. The line wearing down over time: nothing built.

## FPS check (the Developer 2026-11-27: "check FPS first and improve where necessary")
RTX 4090, 1600x900, --prof, 100 s of ljl_strike vs ljh_strike_coast (LASERJAGD - HORDE on the coast). Both sit at the 60 fps cap, so
the costs are what compare (averages; GPU ms varied run to run by ~2 ms and showed no clear change).

| | HORDE, coast | THE LINE before | THE LINE after |
|---|---|---|---|
| triangles (max) | 1.15 M (2.4 M) | 4.02 M (6.5 M) | 2.35 M (3.5 M) |
| draw calls | 524 | 807 | 801 |
| swarm ms | 1.18 | 1.26 | 1.13 |
| allies ms | 0.45 | 0.79 | 0.63 |
| defences ms | 0.24 | 0.54 | 0.51 |
| BETA awake | 1,390 | 1,665 | 1,650 |

- THE RUINED TOWNS' wrecks (shared, Props): ruin_now at load now lays its wrecks into _front_ruins' RUIN_CHUNK batches (bounds + a
  draw range) instead of the world-wide wreck MultiMesh, which has neither: 547 wrecks were drawn from anywhere on the map.
  The empty map away from the towns 2.21 M -> 0.75 M; TAKANE's empty baseline 2.05 M -> 1.13 M. Wrecks from collapses in play
  are as they were.
- KANDA at village size (341 -> ~125 buildings): it stands where the wave is fought and was ~1.7 M triangles from 1 km.
- The line's armour 15 pairs -> 8 pairs over the sector under attack (15 cost ~0.47 ms a frame).
- Left: draw calls (+280: the three trench lines' sectors and the towns), defences +0.27 ms, ~250 more BETA awake than HORDE
  (the streams). Not measured: a weak GPU / the POTATO preset, a full sortie, the hold.

## OUT OF THE FIGHT: far units asleep (the Developer 2026-11-27: "can you drop them out but if we did wander that way and get witin a
few km, they are simulated again?")
Shared (every mission): Allies._sleep_tick: a ground vehicle holding its place, every pilot 4.5 km or more off and no awake BETA
formation within 3 km, isn't simulated (live again with a pilot inside 4 km or BETA inside 3 km; looked at twice a second).
Defences._gun_lod: the same for a line gun, BETA "near" meaning inside its own reach + 700 m. --ally-sleep=off turns both off;
--ailodlog prints how many sleep.
- ljl_strike: 53-68 of 193 guns asleep, falling as the streams close on the line; 0 vehicles (the core's armour has BETA within
  3 km from the start, the batteries are on fire-mission orders and never sleep).
- Saving: none measurable (allies 0.64 vs 0.68 ms, defences 0.54 vs 0.56 ms, sleep on vs off: inside the run-to-run noise). An
  earlier try (far units stepping every 6th tick) also saved nothing and was reverted. The profiler: aim + fire is 0.05 ms of the
  allies' 0.68; drive 0.19, misc 0.09, A-10 walkers 0.08, crew 0.08. Defences' 0.5 ms isn't in the guns' ticks; not broken down.
- Not tested: a pilot flying up to a sleeping flank (the wake by distance).

## Playtest 1 (the Developer 2026-11-27, player-debug_2026-11-27_13-38-22, 14 reports: 3 on LASERJAGD - THE LINE, 11 on the cull)
"pretty good id say even had anoher godot running in the background, all id maybe say is the culling one is very similiar to
laserjagd, could we start our fight close to the front line, so its more of a pushing back the beta as we cull, rather than
flying in the middle like for laserjagd". Frame times in the reports: 59-60 fps average, 1% lows 22-33 fps (2560x1440, MSAA 4x,
a second Godot running), one 2.2 s hitch at report #10.

THE CULL AT THE LINE (gen_line.py CULL_*): the cull's wave is placed by hand close in (front row 2 km from the line, back row
3.5 km, clusters between; LASERJAGD's stays 5-7 km out), its push ends in front of the wire (role:front.cross), and the kill is
three posts: in front of the wire ([-700, 0], 350 kills), then 1 km out (350), then 2 km out (300), 01 calling each move
(st_lc_01_push1 / _push2, text only), then back behind the line. Checked headless (lcull_fight, 4 min, nobody flying): the wave
3.1 km out at the start, its front herds on the line's wire at ~2.5 min; no errors; the first post's 350 not reached by the AI
alone in that time, so the push steps weren't seen to fire.
Report #1: no sunset here: both missions' weathers are clear / overcast / rain (LASERJAGD's dusk left out).
The reports' other notes, worked through 2026-11-27 (shared systems, every mission; each checked in short headless runs only,
none looked at on screen or flown):
- #2 Z zooms in the chase view: the zoom inset now shows there too (zoom_view.gd).
- #4 BETA on the ejected pod drawn: up to 3 clingers on the pod block (eject_pod.gd set_clingers). Only the player's own pod.
- #5 the radio in the pod: 6 opens a small ring: MAYDAY (me_down), and THEY'RE GETTING IN (me_breach) with BETA at the pod
  (radio_wheel.gd). Voice only: it doesn't bring a rescue.
- #6 the eaten sequence from the chase view: the head is squared when the view goes into the seat (hatch_cam.gd).
- #7 wingmates' tag in the chase view: the HUD scans along the chase reticle's own ray (hud.gd _iff_tag). The fire inhibit still
  checks the cockpit's line in third person (weapons.gd, not changed).
- #8 CP's fire mission: three calmer takes (st_sj_cp_firemission_al_go__b / __c / __d, radio_lines_variants.json), recorded.
- #9 CP doubling after a granted withdrawal: an abort beat's CP line is skipped when CP's own word on the withdrawal is under 20 s
  old (StorySortie.cp_doubled). "no instant skip to debrief in this case": the prompt WAS up at once in that report (the event
  ring), so read as an instruction: after an abort the skip is offered only once the wind-down's minimum (30 s) has passed.
- #10 02's "contact" at the pad: st_sj_02_found held while the beat's stage is "start" (bark_context "launched"); the HUD toast
  still shows. (It was a Laser-class group giving itself away firing at the line's shells, not the streams.)
- #11 the lead's launch line: intro_lead.e / .f / .g for all 16 voices (48 clips; .a-.d were there since 2026-11-22).
- #14 "did we get a proper recall order?": CP's st_lc_cp_done is recorded now (GPT's wording); a line with no audio holds on the
  pane at reading pace (1 s + 0.045 s a character; it was ~3 s for 113 characters); the cull's lead lines have pilot-pool
  stand-ins (gen_line.py POOL_MAP: a generated 01 said nothing for them). The count itself was on time (1,066 by the flights'
  slots at 462 s; the HUD's 1,886 counts everything).
- #1 Destroyer-class from the back / side, #12 aces and Destroyer-class fronts, #14 one reactive plate a charge: see the commit.
- The Developer's answers (2026-11-27, asked): #9 "Don't offer it yet" (the skip after an abort appears after the wind-down's
  minimum: as built); #14 one plate "Kill it" (as built); #1 the back / side change applies to "Everything" (as built).
- #12 the flanking half: an ACE / KENSEI in the jump-mode fight goes round a standing Destroyer-class she passed over (the nearer
  side, never across its nose, 9 s to get there, one try) and kills it from the flank (Wingman._cf_think, docs/wing_ai.md 5b).
  Test scene: 4.1 s to kill it, a VETERAN head-on 25.3 s. Its give-up paths and a real herd fight not exercised.
- The Radio error for the other flight's slots (21-24) fixed: Radio._name_other names them from their own label on the net
  ("SHIDEN-3!"), PilotRadio._slot_addr uses that flight's clip. Reproduced and clean in two 90 s runs.
- Seen on screen (docs/bugs/notes_2026-11-27/): the chase view's Z zoom inset with the wingmate tag; three BETA on the pod.

## Playtest 2 (the Developer 2026-11-27, player-debug_2026-11-27_15-40-23: the cull after THE CULL AT THE LINE)
#1 "bizarre waypointing just happened"; #2 "beta need to be moved up, i didnt say we literally stand on the line and fight, i just
said we fight closer to the line instead of flying ages into the middle of the beta horde away from the line"; then: "I didnt
say 'a static fight on the front line', because now we looped back around, stand on the line where nothing is happening. I just
meant the fight takes place CLOSER to the front line, nearer our allies vs laserjagd flying deep into beta formation".
What I had got wrong: the first post was 700 m from the trench. The report's log: "plan (kill_in: the line's posts) ... end
(66, 57)", re-planned every 0.8 s: the line's own hold rule (LinePosts) took the lead back onto the trench's posts.
Now (gen_line.py CULL_*): the wave's front row 3 km from the line, its back row 4.5 km; the push runs straight out to the first
post 2.2 km out (the wave's front edge, inside the line's guns' reach), then 3.0 km and 3.8 km as the count climbs.
Checked headless (play_line_cull from the start, 200 s): push_in one plan to (-2200, 0), kill_in one plan there, no "line's
posts" plan, no re-plans, no script errors. Not flown.

## Playtest 3 (the Developer 2026-11-27, player-debug_2026-11-27_15-48-57) and what followed
- #1 "isntant death here whilst standing" / "the destroyer hit should ahve resulted in a knock down, or a crush death, not just
  instinct static deathscreen": three Destroyer-class blows in 8 s (a ram in flight, a shove 0.1-0.2 s after getting up, the
  killing ram 0.9 s later); the ram applied its damage before the knock-flat, so the plain death fired. Now a killing
  Destroyer-class blow on a machine on its feet knocks it down and plays the cockpit crush (PilotMech.kill, CRUSH_DOWN_AGL).
- "fix the destroyer warning": there was none. Swarm.destroyer_charge_on + Hud._d_warn_*: "DESTROYER CHARGE n s" with the
  bearing, clock position, distance and how many, chevrons on it in view, an arrow and a red edge when it's off screen, the
  Fort-class warning's tone pitched down; from the wind-up inside ~80 m, else from ~2.5-3.5 s out. Both views. The bug note
  now has a "Destroyer-class charging you" line. Shots: docs/bugs/notes_2026-11-27/destroyer_warning/.
- "if you have reactive plates they should stop the shiled being knocked aside maybe until used up": a shove on a carried
  shield spends one plate and the shield is not knocked aside (ShieldBlock.shove_plate, player and AI); no plates: knocked aside
  3 s as before. The plate does nothing to the Destroyer-class on a shove (the braced block still kills it). The shove now throws
  the machine across its path, not down its lane (shove_dir read a key the creatures don't have).
- #2 "tank sounds get clipped off when firing ... rocket launchers could do with sounds": the allied heavy guns' and the trench
  guns' own voice pools; firing sounds' own queue places; a launch sound per MLRS rocket (ally_mlrs_1-3). Not judged by ear.
- #3 "did you do alternate takes for CP for this line": recorded but never imported, so the base line played; imported.
- "give me wingmates their own loadouts": data/loadouts.json wing_loadouts (1 and 2 shield + gun, 3 sword + gun, 4 two guns,
  pintles for all); "For AI, gun and sword, keep him gunning": MeleeAI._gun_first / _guard_cut (docs/wing_ai.md 5c).
- Report note #12 again: aces now flank the Destroyer-class that has just charged past them (docs/wing_ai.md 5b).
- Open from the investigation, not decided: a grace against Destroyer-class after getting up from a knock-flat.

## Open
- Not playtested; no FPS numbers (the bigger line: 3,154 soldiers, 519 units vs LASERJAGD's 1,733 / 214).
- The quota (1,000), a kill counter on the HUD, CP milestone calls: none yet.
- A script error when a SHIDEN pilot dies in a breach scene (Radio._name with slot 21-24, radio.gd:1569): seen here, not
  from this work; it will happen on any mission with the other flight.
- The towers and batteries weren't caught close-up in the shots; KANDA's ruin reads pale from a distance.
- Voice for st_lc_* / lc_b_* after approval.
