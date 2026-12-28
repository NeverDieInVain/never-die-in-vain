# HIVE BEACH: HORDE (BEACHHEAD's horde variant), design draft

Status: BUILT 2026-11-18 (all stages, text-only lines; not playtested; see As built). Map: THE HIVE (COAST) (zone hive_naval). Read docs/MISSION_RULES.md first.
The existing BEACHHEAD (docs/missions/hive_landing_design.md) stays as it is; this is a variant built beside it.

## The Developer's brief (2026-11-18, verbatim where quoted)
"rework the hive mission, try it as Hive Beach: Horde variant. I want the mechanics from the debug horde scene"
(debug scene horde_1500_hive_beach_a10).

1. **The pitched battle (thinning).** "a good amount of beta e.g. 1000 if budget allows in our area of the beach,
   quite spread out though, the initial part of the attack is a thinning operation like a nice pitched battle."
   - The Wadatsumi (A-6) help at the start; the A-10s fly in a bit later.
2. **Deploying.** "Once beach is secure, assets begin deploying properly like reloading frames, tanks, make it look
   interesting and gradually populated with military stuff."
3. **Optional reload.** "optional reload at the frames pointed out to us (not mandatory but advisable)".
4. **The Heavy Laser-class (LASERJAGD-type).** "heavy laser class appear, our job is to kill them before they sink the
   entire fleet". Placement: "in a spot nearby quite far into the map so its a flight through the trench maybe HL
   should be on a good firing position somewhere" (the trench run to the west / left).
   - "give them a fort class near, and some smaller laser class as guardians".
5. **The push to the gate.** "we support the push to the gate, suppressing the steady streams of beta that trickle
   out, and kill any fort class in the nearby AO. Battleships could be targetting the fort class especially once the
   laser class have been thinned out dramatically (probably still the odd ones emerging every so often)".

## Open
- The Heavy Laser-class site: candidates on deliverables/hive_map/horde/heavy_laser_spots.png (default: the
  recommended one at the trench's far end until the Developer picks).

## The map (deliverables/hive_map/horde/heavy_laser_spots.png, 2026-11-18)
World x east, z south; the spire (0, 0); the shoreline z ~8,000 (+-500); the bluff top (~30 m) z 6,500-7,000; the old
river bed z 5,200-6,400; the plain (~100 m) north of z ~5,500; the carrier (0, 12,600), side carriers (-6,800, 13,600)
and (7,400, 13,900). Firebases fb_b1/b2/b3 (-5,400, 5,700) (0, 6,100) (5,400, 5,700); arty_b1/b2 (+-3,800, 6,300);
stage_beach (0, 7,100); the FOB unloads ~(150..480, 7,700); landing craft ashore (-1,500..1,800, 7,980).
Gates: g05 (-903, 5,121) the nearest; g02 the drift mouth (1,735, 2,068), the push's gate.
**The west trench** (crater extraction trench, bearing 205): mouth (-1,820, 3,900) floor ~91 m, level with the plain;
exit into the bowl (-420, 900) floor ~41 m; 3.7 km, 120-140 m wide, 15 m deep at the mouth to 170-192 m through the rim.
**Heavy Laser-class site (default A1 + A2)**: A1 (-1,219, 1,281) ground 333 m, A2 (-625, 1,656) ground 300 m, on the
crater rim either side of where the trench cuts it; both see all three carriers and the strand (terrain LOS, eye 18 m).
The run: strand (-1,600, 7,980) > bluff (-1,750, 6,500) > trench mouth (-1,820, 3,900) > up the trench > pop up ~(-640,
1,400) between them. Alternates B (-1,562, 750), C (-1,750, 62), D (1,250, 1,250), E (1,500, 2,000).
Only the rim's south face sees the fleet; the plain at ~100 m doesn't.

## Build plan (2026-11-18)
A new mission beside BEACHHEAD, LASERJAGD: HORDE's way (docs/laserjagd_horde.md, commit 83e86ef3b):
- data/missions/hive_landing_horde.json (title HIVE BEACH: HORDE; "sortie": "hive_landing_horde"), and
  data/sorties/hive_landing_horde/sortie.json with "base": "hive_landing" (SortieGen.definition inherits the rest;
  SortieGen.pack falls back to the base's pack files). Its own generator tools/sortie/gen_hive_horde.py (never touch
  gen_hive_landing.py's output folder: it deletes every json in it). Copy relief.json / other_wing.json (looked up per
  type, no base fallback). Radio lines text-only for now, prefix st_hh_*, in their own file added to radio.gd
  EXTRA_LINES (never through an "over" cue: text-only overs are dropped).
- Stages:
  1. start: the base's carrier launch, unchanged.
  2. beach (THE PITCHED BATTLE): ~1,000 BETA in our sector (the strand to the plain edge, x ~-3,500..3,500,
     z ~5,500..7,800), quite spread out (MISSION_RULES 3.6: thin cells + scatter packs, "drift" 0, a few loose
     columns, no dense herds), mostly Tank / Grappler / Soldier with the usual few Destroyer-class; a small Laser-class
     presence on the plain as the base's apron. The director keeps it topped up modestly from the plain while thinning;
     awake BETA never over the budget (max_total ~1,450). The A-6 Wadatsumi (allies_later "a6") ashore at the start;
     the A-10s ("a10") called in ~90-120 s later, ally_order go along the beach. Ends on thinning (cleared fraction /
     kills, with a time cap), then BEACH SECURE.
  3. deploy (THE BEACH FILLS UP): landing craft waves, tanks, IFVs, SPGs, trucks, the FOB convoy's rig frames ("reload
     frames") driving up and setting up, staged over ~2 min so the beach visibly populates; a light trickle to keep the
     flight busy on the line posts.
  4. reload (OPTIONAL): the frames pointed out (marker on the FOB); "not mandatory but advisable": ends on
     flight_rearmed or a short timer / moving on.
  5. heavy (LASERJAGD-type): heavy_raise at A1 + A2 (the Heavy Laser-class open fire on the fleet: FleetDamage),
     a Fort-class near them, a guard of ordinary Laser-class (lurked, unlurk as the flight comes up) round the site;
     the run up the west trench (waypoints / lead plan through it). Until heavy_dead, with escalating urgent calls
     as ships are hit (FleetDamage). No mission fail on ships lost for now (open: a ships_sunk until-key).
  6. push (THE GATE): support the army's push to g02; steady streams trickling out of the gates (stream cue / director
     pace), kill the Fort-class in the AO (fort_go / fort_down); the battleships shell the Fort-class (fleet_forts,
     a bigger share once the Laser-class are thinned); the odd Laser-class still emerging every so often (small
     unlurk groups on a timer).
  7. rtb: the base's.
- Checks: short debug-scene checks only (one per stage, ~30 s, screenshots), quick_check, perf within the budget.

## As built (2026-11-18)
Generator tools/sortie/gen_hive_horde.py -> data/sorties/hive_landing_horde/ (sortie.json "base": "hive_landing"; beach_pitched,
deploy_frames, reload_fob, heavy_trench, push_gate; relief.json and other_wing.json copied), data/missions/hive_landing_horde.json,
data/radio_lines_horde.json (st_hh_*, text only, in radio.gd EXTRA_LINES), briefing lines hh_b_* (data/briefing_lines.json), debug
scenes (data/debug_scenes.json). It reads BEACHHEAD's generated sortie.json (mission, director, grades) and changes it here; it never
writes into data/sorties/hive_landing/. The start (deck launch, run in) and rtb (deck landing) packs are BEACHHEAD's, by the base.

| Stage | Beats | What happens |
|---|---|---|
| start carrier | start_carrier | BEACHHEAD's (A-6s in at 1 s, the A-10s on their deck carrier). |
| beach pitched | hh_beach, hh_secure | ~1,080 BETA (B) in our sector: thin cells (hh_bluff 3x70, hh_strand 2x70, hh_plain 3x40), packs (120 / 90 / 90), three loose columns of 75 (hh_cols, rolled on the flight at 12 m/s at 50 s), beach_l (6 lurking packs, 15 Laser-class). Director "hh_beach": the stream tops it up off the plain's tunnels at max_total 1,450, two bursts (120 s, 240 s), rampage packs (3 at most); the second surge hh_cols2 (2x90) woken and rolled in from 2.4 km at 170 s; A/S the Destroyer-class set piece at 150 s. A-10s ordered ashore at 100 s. Ends on the beach's groups down to 30 %, 1,100 kills or 7 min; BEACH SECURE (mop-up of the strand). |
| deploy frames | hh_deploy | Landing craft: hh_wave1 (tanks 1, IFVs 1, eta 60 s), hh_wave2 (tanks 2 + 3, IFVs 2, 85 s), hh_wave3 (howitzers, trucks, MLRS, SPGs, 110 s), the FOB's four craft (45 s), convoy_call at 48 s (the rig frames up by the water line); A-6s to the FOB and the line, the far A-6s to the line's flanks. Director "hh_trickle". ~150 s. |
| reload fob | hh_reload, hh_reload_done | REARM AT THE FOB (OPTIONAL): CP points out the frames ("It isn't an order, but I'd take it"), frame_all at 12 s; ends on flight_rearmed, the FOB lost, or 120 s. |
| heavy trench | hh_heavy_alarm, hh_trench, hh_heavy_kill, hh_heavy_done | heavy_raise A1 (-1219, 1281) first charge 14 s with a Fort-class at (-1420, 1800) (awake within 900 m), A2 (-625, 1656) 34 s; heavy_ship cool 60 s, 2 hits. The trench's packs (hh_trench, 4 x ~28) woken. The lead's plan: west along the strand, the bluff, (-1850, 5000), the trench mouth, up the trench to (-812, 1740); the fleet's AL rounds over the lz and apron Laser-class at 6 s. Up top: hl_guard (4 lurking packs, 10 Laser-class) unlurked; until heavy_dead within 900 m of (-922, 1468) or 300 s (then heavy_kill_rest: "the fleet's guns finished the last one"). Urgent calls at 75 s (trench), 50 s and 120 s (site). |
| push gate | hh_push_lasers, hh_push_lift, hh_push_gate, hh_gate_hold, hh_done | (Reworked 2026-12-13, the Developer: the Fort-class objective never updated; "just start a push up to the tunnel like in the non-horde version", with the army, "a bit of a breather".) Kill the apron's Laser-class (lasers_dead apron, or 95 s); the ceiling's up, the army's tanks and IFVs, the A-10s and the A-6s go up the plain (arrive 900 m, or 60 s); TAKE THE DRIFT MOUTH: the GUARD, 300 BETA spread before it, woken as you come (cleared to 35%, or 140 s); then hold it 60 / 75 / 75 / 90 s (C / B / A / S), light streams only (one every 16-24 s, at most 200 up, 1,300 in all, no waves); hunt_done. |
| rtb fleet | rtb_fleet | BEACHHEAD's. |

Changed from BEACHHEAD's mission: no INLAND or SHORE_FAR packs, the far beaches' groups 80 each (was 220), the west Laser-class
group (lz) moved to (-3500, 4100) out of the trench's way, the three front Fort-class by the trench's run dropped, no engineers or
drift ambush, grades' BETA count 0.9 / 1.0 / 1.05 / 1.08.

Shared additions: StoryRoute's "fort:marching" waypoint; SortieGen.check no longer crashes on a supply until's number thresholds (the
crash had hidden every later check for BEACHHEAD) and passes "@waypoint".

### Checks (2026-11-18, debug scenes, ~35 s each, grade B, seed 4242, invulnerable; in-game PROF, this machine)
- hh_beach_battle: awake 1,392-1,451 (the stream held at the cap), PROF fps 59 mean (47 at worst), FRAMELOG mean 58.2 (its 1% low
  is the load's). Kills 140+ in 35 s from the flight; five Fort-class of the front woke within 1.6 km.
- hh_deploy: awake 1,091-1,165; the craft running in, the convoy up. hh_reload: the frames deploying at 22 s, the flight sent through.
- hh_trench_run / hh_heavy_site: awake 1,237-1,321; both Heavy Laser-class up, the first charge at 14 s crippled a battleship at 26 s
  (FleetDamage); the guard out (10 Laser-class), the Fort-class awake.
- THE BIGGER HORDE, a trial, off (the Developer 2026-12-14: "is it possible to go nuts on the number of beta present now that weve modified the waking
  system"): "beta_trials" {"big": {"k": 2.2, "keep": ["gate"]}} (SortieGen._beta_trial), flown by beta:big in a roll; scenes play_hive_horde_big (PLAYTESTING)
  and hh_beach_battle_big. 2.2x the formations, the stream and the awake counts held; Laser-, Fort-, Destroyer-class as they are. hh_beach_battle, 62 s,
  1600x900, --vsync=off --prof --cpuprof, two runs each, alternated: awake 1,876 -> 4,134; FPS mean 61.2 -> 53.7, 1% low 22.4 -> 19.2, frames over 25 ms
  ~265 -> ~710. About +2.2 ms a frame of scripts, spread about: bullets' hits +0.5, swarm +0.46, wingmen +0.4, allies +0.2.
- THE DRIFT MOUTH MADE CLEAR (the Developer 2026-12-14: "make sure the drift mouth has clearer markings for where to go, and clearer objectives"):
  every push beat to it has GATE_MARK: "marker_goal" [95 m up, x, z of the arch] (Hud.set_goal: the named diamond, its distance and a column of
  chevrons over the arch, up inside the 600 m area too) and "plan_label" (the route said PUSH over it). "tally_cleared" on hh_push_gate: the objective
  counts the guard down (n / 190). The guard is woken at the START of the push: at 10 s into hh_push_gate the flight was inside clear_spot's 1,200 m, so every
  formation was put ~1 km away and stood there (1 of 190 down after a minute). Now: lift 0 s, gate 15.6 s, hold 54-60 s (headless and windowed).
  It is a real fight now, not a breather: one windowed run lost two wingmen at the mouth. Thin GUARD's 300 if it's too much.
- THE STONE (the Developer 2026-12-14: "proper textures (optimised)"): hive_site.gd _mouth_stone (funnels, drift mouth, burrows: the loose rocks' stone) and
  hive_slate's cut faces (the slate tile laid on the face). No new textures; ~0.04 ms GPU at 2560x1440. --no-hive-stone: as before. Photos:
  tools/map_shots/shoot.sh hive_naval <out> hive_pieces (SHOT_ARGS=--la-gpu=300 prints each view's GPU time).
- hh_push_forts: gone 2026-12-13 (it only passed when three particular Fort-class were dead, or at 300 s). hh_push_gate, headless: lift 0 s, gate 15.6 s, hold 82.5 s, hunt_done and home by 176 s.
- --sortie-validate: one remaining problem, shared with BEACHHEAD (now visible): "stage start/carrier wants noe, the one before
  leaves ground" (the deck start's pack).
- Screenshots: deliverables/hive_map/horde/hh_1..hh_6_*.png.

### Open
- Not playtested end to end (no full runs by the rules). The beach's length (thinning vs 1,100 kills vs 7 min) and the two Heavy
  Laser-class's 60 s cool against the run's length (a battleship crippled 12 s after the first charge) want the Developer's playtest.
- Does the west trench really hide a TSF from A1 / A2 and the plain's Laser-class at NOE? In the trench check the player (hovering
  ~24 m up near the shallow mouth) got a LASER WARNING. Check LOS along its floor; maybe a ceiling note or the lead lower (agl 10).
- In the pitched battle five of BEACHHEAD's front Fort-class wake round the beach (wake_r 1.6 km): a lot on top of ~1,400 BETA.
- The voice: all st_hh_* and hh_b_* lines are text only (record them, the voice script process).
- The validator's deck-start mismatch (above).
- The battleships' share on the Fort-class isn't logged (ZoneFleet.aim_forts); seen only as shells.

### The orbital divers (2026-12-13)

scripts/orbital_divers.gd, data/orbital_divers.json; on for a mission whose "mission" block has `"reinforce": {"kind": "orbital", "own_lost": 2, "stages": [...]}`. Once a mission: the other flight (Taka 5-8) has no machine left up and two or more of your own flight are down. CP calls it (the clock starts when the call is on the air), 30 s on the HUD, then four reentry shells (tools/blender/orbital_pod.py, from the Developer's REENTRY SHELL sheet) come down on the thickest BETA 260-1,400 m from you that is clear of every friendly. At 450 m they blow apart: nine pieces each, the toe as a 46 cm shell, the spine, crown and front plates as lesser ones; about 40-50 BETA in the test scene. The four TSFs (UN blue, F-15, all ACE) brake out of the middle, hold the ground 12 s, then fly 300 m off your left and fight. They stay behind when the flight goes home. Co-op: the host picks the zone and sends it (sortie event "orb", NET_PROTOCOL 105); not flown in co-op yet. Debug scene: orbital_divers.
