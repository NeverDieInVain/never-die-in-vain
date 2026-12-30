# THE SEAWALL: new map and mission type, design draft

Status: DRAFT for the Developer's approval (2026-11-03). Nothing built yet.
Read docs/MISSION_RULES.md first. Every behaviour below uses the shared systems (Swarm, WaveDirector, Defences,
LinePosts, FortClass, HeavyLaser, LaserNet, Allies, Evac/EvacCrowd, TownVoices, StorySortie). Nothing is a per-mission copy.

The Developer's brief (2026-11-03, sketch `art-inbox/newmapdesign1.png`):
- The inspiration is episode 1 of the anime: BETA come up out of the sea onto a fortified beach.
- There are mountains either side, and a huge concrete curtain wall across the beach.
  - The wall is really tall and thick, about a Fort-class high (66 m).
  - TSFs land on top of it and shoot down.
- Heavy guns and rocket emplacements are everywhere.
- Behind the wall are towns, industry, farmland: people.
- The mountains are fortified:
  - launch tubes the player launches from;
  - a flat top with an elevator down to a fortified hangar to refuel.
- Sirens, comms noise, fleeing civilians, crews firing. Lots of ambience and dread.
- The escalation:
  1. Destroyer-class ram and headbutt the wall.
  2. Fort-class get close and acid it.
  3. Grapplers can do little until it's breached.
  4. Tank-class climb it and wreck the emplacements.
  5. A Fort-class deploys Laser-class, lowering the ceiling. They shoot the emplacements and infrastructure.
  6. Finally the Heavy Laser arrives. It blasts holes in the wall and reaches most of the defences.
- **The beach and the wall take about the top third of the map.**
- The mission is like LASERJAGD: the rolls and the grade are hidden.

## 1. The map: zone "seawall" (working name; the place name is TBD, fictional, Sea of Japan coast, 1998)
A standard 32 x 32 km zone with its own generator, `tools/gen_seawall.gd` (as `gen_hive.gd` and `gen_asagiri_v3.gd` are). North is the sea.
Layout sketch: `deliverables/seawall/plan_v0.png`.

| Band (north → south) | Depth | What's there |
|---|---|---|
| Sea | ~4 km | Open water. The BETA come out of it. |
| The beach | ~1.5-2.5 km | A wide bay of sand and shingle, curving between the headlands. It has tank traps, wire, mines and wreckage from earlier landings, and it's cratered. It's the killing ground. |
| **THE WALL** | — | It runs in an arc along the back of the beach, from headland to headland, about **9 km** long, in sections of about 400 m. |
| Behind the wall | ~1 km | Its support zone: rocket batteries and heavy guns on raised pads, ammo bunkers, roads along the wall, and stair and lift towers up it. |
| The mountains (east and west) | each ~8 km wide | They run north into headlands that pin the wall's ends. They're fortified: bunkers and casemate guns in the seaward faces, the **launch tubes** (west) and **THE LIFT PAD** (east, with the hangar under it). |
| The south two-thirds | ~20 km | A coastal plain and valley: two or three towns, an industrial zone (refinery tanks, a works, rail yards), and farmland and paddies, with the main road and rail running south (**the evac route**). |

**The wall** (the heart of the map):
- **Size:** 66 m tall, 40 m thick at the top with a flat walkway. The seaward face is sloped and buttressed, the back stepped.
- **Where TSFs stand:** on the walkway, with firing positions along the top (LinePosts already does "on the line").
- **What it carries:** heavy turrets in casemates in the face, autocannon and HMG mounts on the parapet, and rocket batteries on the walkway every few hundred metres.
- **How it's built:** an authored mesh made in Blender, modular: a section, a joint tower and a breach piece (Blender-authoritative rule).
  - It's also raised in the heightmap under the mesh, so the TSFs, their landing and the lasers' sight lines all meet it, the way the Hive monument's cone works.
  - The swarm can't simply walk up that raised ground; see 3.

**Perf:** the wall is about 25 sections, so a few draws per section with LODs. The guns use the existing per-kind MultiMeshes (Defences). Towns and props reuse ZoneProps.

## 2. The mission: "SEAWALL DEFENCE" (working name)
It's a hidden-grade sortie (SortieGrade `grade_roll`, like LASERJAGD and REFUGEE EXTRACTION). Two wings: TAKA (the player's) and SHIDEN (AI, once built).

| # | Phase | What happens |
|---|---|---|
| 0 | Alert | The flight is in the west mountain's bunker. Air-raid sirens, CP and coastal-defence chatter: sonar contacts at sea. |
| 1 | **The launch** | Each TSF is shot up a **launch tube** out of the mountain's flank (a new shared sequence, built like CarrierLaunch), clears the ridge, and flies to the wall. |
| 2 | Landfall | The sea boils. The Destroyer-class come ashore first and charge the wall to ram it. The beach guns open up. |
| 3 | The siege | Waves keep coming up the beach (WaveDirector), with escalations (section 4) and lulls. TSFs fight from the walkway, or drop onto the beach and get back up. |
| 4 | The end | **Open question for the Developer.** Hold for X minutes until the evac south is done? Hold until reinforcements arrive? Or one fixed ending: the wall falls and they fall back? |
| 5 | RTB | To the east mountain's lift pad. |

**Rearm:** at **THE LIFT PAD**, a flat cut in the east mountain's top. A TSF lands, the platform lowers into the hangar for refuel and rearm, then brings it back up (a scripted cycle, a new shared system; the AI uses it too, MISSION_RULES 4.4).

**Ambience:**
- The siren bed, coastal-defence radio chatter and gun crews' calls.
- Civilians fleeing south on the roads behind (EvacCrowd and CivTraffic).
- Searchlights, smoke over the towns, the beach guns' constant roar.
- TownVoices gets a new set of lines for the wall crews and civil defence.

## 3. The wall as a thing that can fall (new shared system: `Bulwark`)
- **Integrity:** each wall section has hit points (HP) and a damage state: whole, cracked, crumbling, breached. The HUD shows the wall's integrity as a bar (and per section on the map).
- **What blocks the BETA:** the BETA treat the wall as a barrier. A section stops them unless it is **breached**. Tank-class are the exception: they **climb** it.
  - This needs a barrier test in the swarm's movement step, so the native C++ swarm is rebuilt with the GD fallback kept (the build rule: close Godot first).
- **What damages it:**

| BETA | What it does to the wall |
|---|---|
| Destroyer-class | **Ram:** the first charge hits hard, a big chunk. Then it **headbutts**: steady small damage while it stands at the face. |
| Fort-class | Walks up to the face and sprays **acid mist**, melting a section fast. It must be killed or crippled before it reaches the wall. |
| Grappler-class | Nothing to the wall. They wait at the face, then pour through a breach. |
| Tank-class | **Climb** the face in streams (its existing climb animation) and spill onto the walkway. They hit the parapet guns and the TSFs standing there, and once over they go for the guns behind. |
| Laser-class | Shoot the guns, the rocket batteries, the towers and the infrastructure behind. Not the wall itself. |
| Heavy Laser-class | **Burns holes:** a few shots breach a section outright. It also reaches most of the defences. |

- **A breach:** the section's mesh swaps to the broken piece, with a rubble ramp both sides, and the swarm can pour through it.
  - That's when the mission turns: BETA behind the wall go for the towns and the evac (EvacCrowd and the gore pass already exist).

## 4. Escalation and the hidden rolls
Each escalation arrives in order. The rolls (hidden) decide how many arrive and how hard they are.

1. **Destroyer landfall.** Every grade gets it: the opening ram.
2. **Fort-class.** One or more walk out of the surf mid-mission, heading for the wall.
3. **The Laser-class deployment.** A Fort-class carries Laser-class and drops them on the beach. It's a new behaviour for FortClass: a group set down at its feet.
   - The ceiling falls as they settle in (the falling-ceiling system from REFUGEE EXTRACTION, ceiling_fall).
   - Kill the carrier early and there are fewer Laser-class.
4. **The Heavy Laser.** Late, at the higher rolls. It comes ashore well back on the beach, or on a headland:
   - It burns holes in the wall.
   - It picks off the gun batteries one by one, with about 45 s between shots (the REFUGEE setting).
   - The flight decides whether to go out over the beach to kill it.

The rolls are like REFUGEE's (walls, lz, fort, heavy), with odds per hidden grade.

## 5. Build order (show after each step)
1. **The map, a plan render first:** terrain only (sea, beach, the wall's ground, mountains, the plain), with screenshots. No mission yet.
2. **The wall's look:** the Blender modular sections, the emplacements on and behind it, the towns and industry behind.
3. **Bulwark:** wall HP, the swarm barrier, Destroyer rams and headbutts, and breaches, in a debug scene.
4. **The mission skeleton:** launch tubes → the wall → waves → the end → the lift pad. Then the ambience pass.
5. **The escalations, one at a time:** Tank-class climbing, then the Fort acid, then the Fort's Laser-class drop, then the Heavy Laser burning holes.
6. **Hidden rolls and balance**, then the gore and dread pass.

## The Developer's decisions (2026-11-03)
1. **The launch tubes: cockpit only.** The player is catapulted out of the side of the mountain to deploy.
2. **The end is always a defeat.** It's a fighting withdrawal in slow motion:
   - The flights rearm at the frames on the mountain's lift pad, but the supplies run out in the end.
   - The Fort-class come in numbers too great to stop.
   - If the players somehow hold that long, the Heavy Laser is the death knell.
   - The mission is about how long you hold and what it costs, not about winning.
3. **Two flights of 8, rotating.** One fights while the other rearms, refuels and rests.
   - Everyone is ROOKIE or PILOT, so attrition is high once the fighting really starts.
   - It's built on OtherWing and the relief system, and needs a ROTATION order: the flight off the wall goes to the lift pad.

## Status
- **Step 1, the terrain: BUILT 2026-11-03.**
  - `data/zones/seawall.json`, baked by `tools/gen_zone.gd --zone=seawall`.
  - A new zone-builder feature, `wall` (`tools/zone_builder.gd` `_f_wall`): the wall's envelope sits 0.8 m under the walkway; its "apron" cuts the bay's floor down to a sand slope.
- **The wall block-out:**
  - One 100 m grey section (`tools/blender/seawall_kit.py` → `assets/seawall/wall_section.glb`), lined along the wall by `scripts/seawall_site.gd`: 182 sections, about 18 km of arc.
  - Debug scenes: SEAWALL: RUN TO THE WALL and SEAWALL: ON THE WALL (PREVIEW).
  - Shots: `deliverables/seawall/scale_sheet_v1.jpg`.
- **Scale notes:**
  - The beach is ~3 km deep at the middle (the shore at z -11 850, the wall at -8 800).
  - The walkway is 66 m, about 64 m above the sand.
  - From the waterline the wall is a low grey band on the horizon; from 500 m it's a cliff.
- **THE CITY, SHIOMI: BUILT 2026-11-03.** It's the BETA's target.
  - **Where:** in the middle, behind the wall at [0, -3700], r 1250 m, all `at_risk`.
  - **Its rings** (zone_props "urban" blocks, a new shared option for dressed towns):
    - a downtown core of office towers up to ~60 m over shop podiums (r 380);
    - a ring of solid perimeter blocks (to r 820);
    - then the dressed town: houses, flats and parks.
  - **The rest of it:** an old quarter with its temple grove; SHIOMI CASTLE in its park, with a moat (`tools/blender/seawall_castle.py`, landmark "castle"); schools, masts and water towers. Two suburbs (Nishi and Minami) and the works on its east edge.
  - **Size:** about 6,100 buildings.
  - **Cost:** BENCHMARK: SHIOMI holds 60 fps, CPU 1.9 ms, GPU 4.6 ms.
  - Shots: `deliverables/seawall/city_sheet_v2.jpg`.
- **THE RE-LAYOUT, 2026-11-03** (the Developer: "too big", "town right by the wall like the anime", "D day style", "a proper beach ... the only landing point"):
  - **The beach:** 1.2 km deep (was 3 km). The bay is ~25% narrower: the wall spans x ±5800 and is ~13.6 km of arc.
  - **Shiomi:** pulled up to the wall's back. Its north edge is ~150 m behind it, with the wall road between.
  - **The highway:** an asphalt EXPRESSWAY carries the evacuation south.
  - **The headlands:** sheer cliffs (coast "cliffs") and bare rock. **The beach is the only landing** (the mission must keep the BETA's landfall on it).
  - **The beach paint** (new, shared: a zone's "beach_paint", `shaders/beach_ground.gdshaderinc`, baked by zone_builder): pale sand with ripples, wet sand at the waterline, shingle and boulders at the ends, rock on the cliffs.
  - **The flanks' fortifications:** the zone's "defences", 30 positions placed on the bluffs (30-310 m, on gentle enough ground, sea side of the wall), each on a cleared terrace. Over each gun position sits a TSF-scale concrete casemate (`tools/blender/seawall_casemate.py`, SeawallSite), because the army's own pieces are infantry scale.
  - **The walkway:** a real floor for TSFs (Terrain.deck: SeawallSite.top_at). The heightmap's envelope sits lower and inside the battered concrete, so no ground shows on the wall.
  - Debug scene SEAWALL: THE WEST FLANK'S GUNS.
- **THE HEADLANDS, 2026-11-03** (the Developer: "make sure the landing zone is beach, the sides are rocky and impassable as they meet the water, no trees etc on beach"):
  - The wall feature's "headland" (140 m): every shore past the beach's ends is a sheer rock face out of deep water, bare (cleared, rock paint).
  - Check: no cell 0-8 m above the sea with a slope under 0.35 outside the sand.
  - The beach: sand only, cleared (no trees, no fields).
  - The coast's shelf is shortened (220 m) so the surf band at the waterline is narrower.
- **THE WALL KIT AND SEGMENTS, 2026-11-03** (the Developer: "give the concrete wall proper segments with hp and a look with texture ... get meshy to block up a simple one maybe, a modular kit"):
  - `tools/blender/seawall_kit.py` builds `wall_section.glb`: the battered profile with buttresses and a crenellated parapet, UV'd at world scale with GPT's seamless formwork-panel concrete (`assets/seawall/concrete.png`).
  - It also builds `wall_breach.glb`: Meshy's breach, decimated to 6k triangles and fitted to the same footprint. Meshy's straight section came back a thin pale block and wasn't used.
  - SeawallSite: 136 segments, one per 100 m piece, each with HP (the feature's "hp", 1000).
    - `damage(at, amount)` darkens a segment as it goes and breaches it at 0: the piece swaps to the breach, its walkway stops holding a TSF, and `breached` fires.
    - `integrity()` gives the whole wall's share left.
    - `SeawallSite.current` exposes it for the BETA and the mission. `--wall-damage-test` shows the states.
  - Still to come with the mission (step 3): the swarm blocked by standing segments, through breaches, Tank-class climbing, host-to-client sync.
- **AFTER THE ANIME REFERENCES, 2026-11-03** (art-inbox/Sea Wall Mission/; the Developer: "yes all six"):
  1. The wall's faces are sheer and the wall is 60 m thick. Its terrain envelope is a bare one-cell ridge (wall "env_hw" 0, "env_run" 30), inside the concrete.
  2. Huge square merlons (8 x 6 x 12 m, every 12.5 m) each have a recessed panel. A 15 m recessed panel sits every 25 m down the sea face.
  3. Dark gun turrets every 25 m on the walkway's sea edge, a second surface the damage tint leaves alone.
  4. GPT's plain, light, smooth concrete texture (a tile per 40 m).
  5. Shiomi is 120 m closer to the wall. A continuous dense band of 12 "wallside" urban districts (~800 buildings each) runs along the wall's back from x -4500 to 4500. With them, BENCHMARK: SHIOMI holds 60 fps (CPU 2.2 ms, GPU 2.8 ms).
  6. A Destroyer-class wedged in the breach it made: with the BETA-vs-wall step.
- **THE BETA AT THE WALL (step 3), first pass, 2026-11-03** (SeawallSite, the "THE BETA AT THE WALL" block):
  - **The barrier:** swarm_pass runs after the swarm's step, native or not, so the C++ is untouched.
  - **Formations:** stopped 60 m off a standing segment's face in Swarm.move_formation and the marching path ("walled"). BREAK then sends their members in.
  - **The wall as prey:** a WallUnit every 200 m, exposed within 350 m of a formation.
  - **Destroyer-class:** ram 120 at full charge, then a headbutt of 10 every 3 s. The breaching one stays wedged (inert, still killable) in a burst of dust.
  - **Tank-class:** climb (9 s up the face, over the walkway, down).
  - **Grapplers:** wait at the foot.
  - **Fort-class:** acid at 45/s within 90 m.
  - **Segments:** 2000 HP each. The heightmap envelope is now a 10 m footing ("env_top"), so through a breach they walk at ground level.
  - **Test:** debug scene SEAWALL: LANDFALL AT THE WALL (TEST), `--wall-log`. Verified headless: all three kinds reach the wall, and the Destroyer-class wear it down and breach.
  - **Not yet:**
    - The Tank-class climb and the Fort-class acid aren't confirmed on screen.
    - Clients don't see the damage (no net sync).
    - AI wingmen still stand on the 10 m footing, not the walkway (they use Terrain.height).
    - Laser sight lines ignore the wall now.
    - The stall watch may flag BETA pinned at the wall.
- **Turrets:** Meshy's coastal gun turret, decimated and fitted, one every 50 m (half as many; the Developer 2026-11-03).
- **Still to do on the look:** the beach reads as the painterly sand-and-grass; it needs a real sand pass with the wall kit.


## THE MISSION AS BUILT (2026-11-03)
`tools/sortie/gen_seawall.py` → `data/sorties/seawall/` + `data/missions/seawall.json` (board: THE SEAWALL, hidden grade):
1. **THE LAUNCH**: the flight on the launch gallery's rails in the west mountain; the radio; the CATAPULT (story cue) out of
   the mountain at ~400 km/h, NOE to the wall.
2. **THE WALL**: Shiomi's ~4,800 people go out south down the expressway by convoy the whole hold (Evac, road). The
   director's waves out of the sea along the wall (WaveDirector ring "line"); a Destroyer-class LANDFALL at 25 s; the
   Fort-class marches at 5 min (strain), drops its Laser-class 900 m out (the ceiling falls); the Heavy Laser-class burns
   segments and batteries from ~11 min (strain "both" at the higher grades). The lift pad's RELOADING FRAME (finite stock).
   Lulls (Evac's) between waves. The hold ends when 7 segments are breached, the town's empty, or at 18 min.
3. **THE WITHDRAWAL**: one more minute for the last convoys, then south down the expressway.
4. **RTB** to the rear FARP; the evacuation's verdict (who got out) on the radio and in the debrief.
Voice: the st_sw_ set (51 lines).
**Since (2026-11-03, "build the rest"):**
- **SHIDEN:** the other flight in formation, holding its own stretch of the wall 1.4 km from the lead, toward the middle.
- **The rotation:** both flights' AI rearm one by one at the lift pad's frames.
- **The walkway guns:** 272 Meshy turrets fire suppressing shells at the beach. Tank-class on the walkway wreck them, and a breach or a Heavy Laser burn takes them.
- **The lasers:** they can't see through standing segments (LaserNet's cover).
- **The waves:** they form at the waterline.
- **The debrief:** the wall's record (first breach, sections down, guns left).
- **The lift pad (2026-11-03 polish):** a fortified lift tower on the east mountain (tools/blender/seawall_lift.py; SeawallSite LIFT_*).
  Its roof is the landing deck; the frame stands on the 76 m platform. A TSF standing in a bay takes the platform 36 m down into the
  hangar (fuel tanks, ammunition, the trucks parked in its side bay through the east door); the arms clamp only once it's down; it
  rises when no bay is busy, and the AI walk off only once it's up. Test scene: SEAWALL: THE LIFT RIDE (TEST).
- **Debug scene:** SEAWALL: THE LIFT PAD (PREVIEW).
- **THE RIDGES' INSTALLATIONS (2026-11-04)** (the Developer: "add in defences like mountain gun batteries, radar toweres and
  comm towers etc, laser class can fire on these as per lore (they target advanced tech)", "as long as its LOS"):
  - **What and where:** the zone's `defences.ridge` sites, 9 a side: 4 **gun batteries** on the shoulders over the beach
    (x ±6950-8450, 335-585 m up, each on the levellest ground within 200 m), 2 **radars** (a lattice mast on a concrete hut, the reflector turning) and 3 **relay
    masts** (64 m, red-and-white banded, microwave drums) on the crests, 740-1020 m up. All in sight of the beach.
    Meshes: `tools/blender/seawall_towers.py` → `assets/seawall/ridge_battery*.glb`, `radar_tower.glb`, `radar_dish.glb`,
    `comm_tower.glb` (vertex-coloured steel, the wall's concrete texture; 150-2,100 triangles each). Placed by
    `scripts/seawall_towers.gd` (SeawallTowers, from SeawallSite.attach): on the ground at load, a mast moved to the highest
    ground within 100 m; one MultiMesh a part a kind.
  - **The batteries fire:** a heavy shell (28 dmg, 12 m burst) every 9-15 s at the nearest active BETA on their half of the
    beach, the turret laid on it first; the streak, flash and burst through the defences' fx.
  - **The Laser-class on them** (a new shared hook, LaserNet's **tech sources**: any installation can register): every
    0.5 s the host looks at 3 live, charged Laser-class in turn. A group fires on our machines once every 12-20 s,
    whatever its size, its first shot 3-8 s after it's first seen, and never while it's charging on the player. It
    takes the first installation in range whose top it SEES (above `site_ceiling`: the terrain, the woods, the wall's
    standing segments, its firing floor, the chaff) with no BETA in the beam's way. That Laser-class recharges as after
    any shot. **2 beams down a mast, 3 a battery:** the mast topples and is gone; the battery's turret is knocked askew;
    both burn, with a smoke column for a minute. Clients follow (the "ridge" / "ridgegun" fx). The first battery lost
    plays st_sw_bat_lost / st_sw_cp_silent; the rest is logged ("SEAWALL: the Laser-class burn out the radar on the east ridge").
  - **Debug scenes:** SEAWALL: THE RIDGES' GUNS AND MASTS (PREVIEW); SEAWALL: LASER-CLASS ON THE RIDGES (TEST)
    (`--tech-log`, `--tech-gap=3`). `--no-ridges` builds none.
  - **Not yet:** the Heavy Laser-class doesn't pick them; the BETA on foot don't go for them; no HUD/map marks.

## THE BEATS (2026-11-04)
The Developer: "launching from the mountain hangar out the launch tubes, the first waves of beta attack (destroyers), the
gradual ramping of difficulty. Other flights being involved, a divert flight to go resupply at frames and have a short
breather, then the final surge with fort class, laser class, maybe heavy laser class etc, the wall getting breached and
whatever happens after that"; "give us a landing on the mountain base top bit where the elevator is, re-arm and refuel at
the frames there, go back out, do the breach where beta pour into the city and start killing and eating and levelling it
(if destroyers)". Built in `tools/sortie/gen_seawall.py` (the beats) on shared pieces:

| Beat | What happens |
|---|---|
| THE LAUNCH | as before: the catapult out of the west mountain, NOE to the wall |
| HOLD THE WALL (`town_hold`, 8 min) | LANDFALL at 25 s (the Destroyer-class line), then THE SIEGE: the director's pace "town" builds slowly (tier 0 to 2). One Fort-class at 5 min when two or more are rolled (`fort_go` keeping one back), no Laser-class with it |
| THE DIVERT (`town_divert`) | SHIDEN holds the wall where TAKA was (story `ow_hold`, OtherWing.hold_at); CP sends TAKA to the lift pad; Resupply `frame_all`: every flight AI takes a bay once within 700 m of the frame, whatever it needs; the lift down to the hangar and back up is the breather (music out, pace "lull"). Ends on `flight_rearmed` (all AI through, lift up; a human who hasn't is waited for 40 s), or 5 min |
| BACK OUT (`town_back`) | NOE back to the wall, music back |
| THE SURGE (`town_surge`) | pace "surge" (tier 2-3, every 22-30 s); the rest of the Fort-class march, the first carrying the Laser-class (SeawallSite.lz_carrier); at 90 s `heavy_go` lets the Heavy Laser-class loose (its strain "first" is held at 99999); the wall can go from 120 s, but only by the BETA's own doing (until 2026-12-29 `breach_force` broke it at 300 s). Still up at 480 s (the HUD's countdown): THE WALL HELD |
| THE WALL HELD (`town_wall_held`, 2026-12-29) | the Developer: "Add a held ending. BETA must break it themselves; survive to a set time and you win". The evacuation closes with the town held (`evac_close`, true: the ~86 % still waiting are SAFE BEHIND THE WALL, not left behind, so it's no PYRRHIC VICTORY), CP's `st_sw_cp_held`, then `rtb_held` (RTB without 01's grief or the evacuation's verdict). THE BREACH and THE WITHDRAWAL are skipped |
| THE BREACH (`town_breach`) | `pour`: every hole puts out a LURE (SeawallSite: an Allies prey point that walks inland ahead of the BETA to Evac's muster and districts); BETA pressed against the face within 8 segments slide along it to the hole; wall prey near a hole is hidden; formations by a hole broken off 4 x as fast; most new waves aimed at a hole (WaveDirector, POUR_FOCUS). `raze`: every Destroyer-class within 6 km of the town levels the buildings it runs through (EvacPressure, shared), killing those sheltering inside; the rest kill and feed on the crowds as ever. The flight fights in the streets (`line_posts`: false). Ends at 6 segments down, the town empty, or 5 min |
| THE WITHDRAWAL, RTB | the last minute at `sw_city`, then south down the expressway |

Any breach before THE SURGE jumps straight to THE BREACH (`breach_to`). The evacuation runs 1500 s (was 960) so there are
people in the city when the BETA get in. New lines: st_sw_cp_divert / back / surge / city, st_sw_01_divert / back / surge /
city, st_sw_ev_city (one take per speaker, Gemini piece QC pass). Debug scenes: SEAWALL: THE DIVERT TO THE LIFT PAD (TEST),
SEAWALL: THE BREACH INTO THE CITY (TEST) (`--breach-at=x,z` puts the hole there). Fixed on the way: the wall's guns were
indexed per segment as two each since they went to every third slot (a breach wrecked the wrong guns; a Tank-class on the
walkway threw an index error).
Not yet: the test autopilot doesn't step into a bay on the lift deck (the beat moves on after its grace); the breach's
fight not tuned (with the flight right at the hole few get through).

## THE GRIND (2026-11-04, the Developer: "no difficulty grades ... a sort of hopeless last stand ... Slow but constant grinding down")
- **No grades:** every grade is one tuning (`GRIND` in gen_seawall.py: the A waves, the S landfall, the Laser-class always, the lift pad's stock short). No lulls.
- **No REFUGEE leftovers:** Evac's `"plain"` (no ammunition truck, convoy escort, sector calls, road watch, defend detours, pair jobs, square / lot / exit marks).
- **THE FOCUS** (WaveDirector ring "focus"): the waves open on the wall where it curves in nearest the city (the middle, 0.5 of its length) and spread outward wave by wave (width 0.015 + 0.012 a wave, to 0.3): one stretch under attack grows into a long siege.
- **Fort-class:** seven always, waiting on the sand at the waterline across the bay; the nearest the city marches first. One at 5 min, then story `fort_keep` keeps n marching (siege 1, surge 2 then 3, the breach 3), a lost one replaced 45-90 s later. The first of the surge's carries the Laser-class. The Heavy Laser-class is always there and held for the surge.
- **Tank-class on the walkway:** each makes for the nearest living gun within 4 segments, tears it off (5 s), then goes down the land side; a lure from that foot leads them into the city to the people (`_climb_lure`). Test scene: SEAWALL: TANK-CLASS ON THE WALKWAY (TEST).
- **The HUD:** no flight plan lines, no Fort-class / Heavy Laser-class marks (story `strain_marks`: false). Marks only for the frames (the divert's, the resupply's own) and the wall: SeawallSite's red "WALL UNDER ATTACK" over each stretch hurt in the last 8 s (the biggest three) and "THE WALL IS BREACHED" over each run of holes. The withdrawal and RTB keep their waypoint (where to go).

## THE BOX HANGAR (2026-12-04, the Developer: "id like to go back to the basic rectangular box hanger and a quicker sequecne, the tubes can go to a space mission one day")
His words in full: "sewall defence mission, the tube is cool, but id like to go back to the basic rectangular box hanger and a
quicker sequecne, the tubes can go to a space mission one day in the future. Just basic room, blast directors, room for 4 TSFs
to launch at a time. Mission starts with 4 TSfs going, then we move into position and launch shortly after"; then, of the
anime frame he sent: "note the rails on the ground, launch catapult platforms for each foot I think we step on".

- **The switch.** `SeawallSite.launch_kind`: `"hangar"` (THE SEAWALL's own now) or `"tube"`. It follows the sortie's start
  variant: `start:hangar` (`data/sorties/seawall/start_hangar.json`, weight 1) or `start:farp` (the tubes, weight 0: only when
  forced, `--sortie-roll=start:farp` or the debug scene SEAWALL: THE LAUNCH TUBES: THE LAUNCH). A preview scene asks with
  `"launch": "tube"`. Nothing of the tubes was removed: model, shader, sled, sequence, the operator's clips.
- **The hall** (`scripts/seawall_hangar.gd`, built in code from boxes, its light baked into vertex colours, three shadowless
  lamps): at the tubes' own site (the zone's `gallery` feature: mouth line at 7000, -13125, level 300 m, facing west over the
  sea), behind a headwall block as wide as the tubes' (144 m) but lower (48 m, not 80: one row, not two; the terrain shader's
  cut is lowered to match for this kind, `TerrainView._zone_params`, so the hill shows again over it). The heightmap is not
  touched. 128 m wide, 34 m high, 200 m deep; the mouth 122 x 31 m, opening over the drop on a 12 m lip. Four lanes 30 m apart (the bores' own places). In each: two foot tracks
  with rails from the launch spot (95 m in) to the mouth, a catapult plate on each track, a blast deflector hinged in the
  floor 16 m behind the spot. The second row stands 140 m in, behind the deflectors. Walls, back and roof are Props solids.
- **The plates and the stance.** Each lane's two plates slide across their tracks to the stance of the machine about to step on
  them (measured off its model's feet standing: 1.7 to 2.5 m from the middle on today's machines; the tracks take 1.6 to 3.5).
  No reloading frames, trucks or crew in the hall (the start's `service` is `none`).
- **Stepping on.** The player walks their own machine up their lane (chevrons painted up it to their spot's box). Standing
  within 3.2 m of the spot's middle, on the legs (walking or at a run, not on the units), the plates take it: slid square over 0.5 s, the clamps bang
  left then right, held till the shot. Short of that, off to one side or in another lane, nothing takes it. The flight goes
  when everyone still in the hall is on their plates, or after 75 s without whoever isn't; a machine stepping on after that is
  shot by itself 1.2 s after its clamps. Flying out of the mouth on your own units also counts as launched.
- **The sequence** (seed 1, the test pilot walking on as soon as it can): 0 s the alarm, deflectors up, SHIDEN on the plates
  with units idling; 6.0 s SHIDEN's four shot down the rails (60 m/s/s to 110 m/s, 1.8 s), out at 7.8 to 8.1 s; 8.6 s the
  deflectors drop and the plates run back up the rails (home by 10.3 s), 8.8 s CP's order to move up; the test pilot's plates
  take it at 10.5 s; the AI wing walks after the order's been said (14.7 s), on its plates by 20.8 s; the
  clearance (deflectors up, CP's "cleared to launch", 5.6 s); 26.4 s the shot, the flight out of the mouth at 28.2 s. Then
  the tubes' own TO THE WALL beat, unchanged (its cues now run from the shot, not from 12 s before the portal).
- **Who runs what** (co-op): the host drives the AI machines (`Wingman.park_drive`); each pilot's own machine is its own
  (`StorySortie._hangar_tick`, as the tubes' sled); the plates, glow and lamps follow what the machines are seen doing; the
  cue `hangar_seq` runs on every machine. The host waits for every pilot still in the hall to stand on their spot.
- **Lines needing a take** (text on the radio pane till then): `st_sw_sd_launch` (SD: "Shiden Flight, launching! See you on
  the wall, Taka!"), `st_sw_cp_moveup` (CP: "Taka Flight, move up onto the catapults. Feet on the plates.").
- **The generator.** `tools/sortie/gen_seawall.py --only-hangar` writes the hangar's module and its two keys into sortie.json
  and other_wing.json. A full run would write over hand edits in the mission's other files (the board art, `urgent_heard`,
  the first Fort-class's cues, town_large): bring the script level with the data first.
- Debug scenes: SEAWALL: THE BOX HANGAR: THE LAUNCH (`seawall_hangar_launch`), THE BOX HANGAR'S MOUTH / INSIDE (previews),
  THE LAUNCH TUBES: THE LAUNCH (`seawall_tube_launch`). Test flags: `--auto=story` walks the test pilot on; `--hangar-stay`
  it doesn't; `--hangar-off=<m>` it stops that far to the side.

### The hangar's second pass (2026-12-06, the Developer: "texture everything and check for Z fighting, generally improve the ambience of the launch room, and tidy up the outside it curently looks very odd and artificial (the cliff face)")
- **Textures.** Every surface carries one of the launch tubes' own tiles (assets/seawall/launch_tubes_*: floor, wall_face, wall,
  lining, portal_concrete, steel, dark_steel, rail_steel, grating, pipe, door_plate, hazard_yellow, signs) or the ground's
  mountain rock (assets/terrain/mountain_rock.png). No new art. They are laid in metres by position in the shaders
  (`shaders/seawall_hangar.gdshader`, `_floor`, `seawall_portal`; shared code in `seawall_hangar.gdshaderinc`): no UVs.
  Against repetition: every tile is turned over or shaded by its own number (`hg_tile`), a second layer of the same tile 4.4 times
  larger and turned, stains (runs from the top of a wall, dirt at its foot), oil and scorch on the floor.
- **No stacked faces.** The floor is ONE surface with holes cut for the four deflector pits; the lane lines, track beds, spot
  boxes, hold line, lane numbers, the local pilot's chevrons, the scorch and a launch's heat glow are all drawn in its shader.
  Fittings are real boxes that leave out any face lying in another's plane. `--hangar-zaudit` lists every pair of flat faces
  looking the same way within 6 cm and overlapping: it found 40 on the first build (brackets and lamps in the piers' faces, the
  jambs' and the lip's undersides, the deflector's ribs) and none now. Proof by picture: two frames a centimetre apart from five
  viewpoints, differenced (recordings/seawall_hangar/v2/zdiff_*): no patches. The first pass's white apron fought its floor
  from 2 km (zdiff_before_o2k).
- **Light and air.** The hall's light is worked out in the shaders (`hall_light`): cool ambient, corner shade, the day through
  the mouth as a pool on the floor and a slanting edge up the walls, pools under the roof strips, glow by the wall strips, a red
  sweep through the alarm; a haze through the hall's depth (`hall_haze`). Added geometry: the day's shaft (five additive
  sheets), eight warning beacons with turning beams (alarm and shot only), steam along a lane after a launch (GPU particles),
  heat on the deflector's face, a signal lamp and number board a lane. LIGHT SHAFTS off drops the shaft and the beacons'
  beams; PARTICLES scales the steam (none at LOWEST).
- **Fittings.** Roof beams, lamp housings, ducts on hangers, a crane (runway girders, bridge, trolley, hook), three pipes and a
  cable tray on brackets along each wall, piers, a control cabin with a lit window, its landing and stair, doors with lamps,
  warning boards (the tubes' sign sheet), the back door in its frame, the deflectors' pits with grating floors and two rams
  each, crates, drums, a bottle rack against the walls behind the second row. Some strip lights are out or dim.
- **Sound.** Room tone (carrier_hangar_amb) and wind at the mouth (fs_wind) while the local pilot is inside; the deflectors'
  rams (rs_servo) and their seating (popup_clank); steam after a launch (carrier_steam). Already there: the klaxon, the clamps
  (rs_clamp), the charge (tube_charge), the shot (catapult_launch). Not found in the project: a sound for the plates running
  back up the rails.
- **Outside.** The cliff here is near sheer and passes about 11 m BEHIND the mouth line, so the old headwall stood out of it
  as a box. Now: a weathered concrete frame and lintel, the floor's lip with a hazard nose, lamps and lane numbers on the
  lintel, set 3.5 m back in a skirt of rock (`_make_rock`) that follows the real ground column by column (read off the
  heightmap), lies 2.5 m under it at its edges and swells out round the mouth. It is painted and lit exactly as the ground's
  own rock (same texture and mapping, the same painted sun and tint, kept level twice a second), and covers the terrain
  shader's cut. No terrain was changed. With GROUND CLASSIC the ground uses another paint: the skirt was only matched to
  PAINTERLY.
- **The "pyramids"** at the cliff's foot are heightmap leftovers: the tube site's first 300 m apron (the zone's "tubes cutting"
  flattens) was later taken down to a 150 m shelf by "tubes drop" discs of 35 m radius 50 to 60 m apart, which left the old
  apron's west rim standing between them (peaks to 273 m at x 6750). Proposal, not applied:
  recordings/seawall_hangar/v2/terrain_proposal_pyramids.png.

### The hangar's third pass (2026-12-09, the Developer: "now refine the hangar from the seawall mission as discussed")
The asks: "better textures in the hangar etc, so the same tile isnt repeating"; klaxons and alarm lights; the pyramid peaks
gone and the terrain sensible; the hangar sticking out less; the mountainside less crude and the area nicer.
- **No repeating tile.** Each tile is now fetched twice at offsets chosen by a slow noise and blended (`hg_norep`: Inigo
  Quilez's "texture repetition" no. 3), so no cell of it repeats; a second sheet is laid over it in broad patches (`hg_patch`:
  floor and walls portal_concrete, panels portal_concrete_light, roof concrete, beams wall_face), the wall bays tinted bay by
  bay, and the floor's slabs given joints (every 12.5 m down the hall, between the lanes).
- **Beacons and klaxon.** 18 amber rotating beacons: five a wall every 40 m (the one by the control cabin on its roof) and one
  each side of each lane at the hold line, on brackets or posts with a hazard collar. Lamps glow and flash, their beams turn
  (one MultiMesh, each lamp's phase in its custom data), and the light they throw sweeps round the walls and floor in the hall
  shaders (`hg_beacons`, the same places and phases: `SeawallHangar.beacon_spots`). On in `hangar_seq` 1 and 3, off in 2 and
  4: with the klaxon (carrier_klaxon_1, looped) and the red sweep. On the test run: from 0.0 s (the alarm) to 8.6 s (the first
  four gone), and from the clearance (20.8 s) to `start_farp_go`'s seq 4 (30.7 s), the shot at 26.4 s. LIGHT SHAFTS off drops
  the beams, not the lamps or the light on the walls.
- **The terrain** (terrain version 2, `tools/gen_seawall_v2.gd`, docs/terrain_versions.md): a patch of 27 x 28 cells over the
  zone's own ground. The cones and the stepped cliff are gone: a talus apron with woods, a steep rock band with the mouth in
  it, buttresses either side, gullies, and over a shoulder at ~400 m the mountain laid back to its ridge.
- **Sticks out less.** The rock skirt is a collar now (it falls back under the hill within 14 m of the frame); the terrain's
  cut stops at the frame's top (TerrainView._zone_params) with a rock-faced cap over the hall's front behind the lintel, and
  the hill comes over it. Rock in front of the frame's face (x 6997; minus = the frame stands proud), either side of the
  mouth at the floor / mid-height / the frame's top: before 12 to 19 m proud; now 7.5 to 17.5 m in front at the floor, 0 to
  10.5 m in front at mid-height, the frame's top corners still up to 7 m proud by the jambs (the collar covers them).
- **Outside dressing.** A soot fan on the face over the mouth. A comm tower was left out: the Laser class would take it as a
  target.
- **Stills:** recordings/seawall_hangar/v3/ (BEFORE / AFTER: inside, beacons on, 2 km up, the look back flying out, 300 m
  off, from the foot, the hillshade).
- **Round two, the same day** (the Developer: the floor "still looks tiled and repeating"; outside "needs blending more"):
  - The floor's tile grid itself is gone: hex tiling (`hg_hex`, three fetches), each cell reading the tile at its own offset,
    turned end for end or not and leant up to 17 degrees, blended at the cell edges. The tile's strongest marks are softened
    (`hg_soft`) and the stains come from world-space noise at ~40 / 14 / 5 m (`hg_grime`), plus scuffing down each lane's
    middle and along the track beds' rails. Walls and roof use the same hex tiling without the turn (their runs stay
    vertical). `--hangar-tiling=1` shows the earlier tiling, for comparison.
  - Outside: the collar is lit with the ground's own normal toward its edge (each vertex carries it and how much of the
    collar is there) and its rock pattern fades to the broad tone, so there is no rim and no ledge catching the sun white;
    the soot fan stops with the collar, its lower edge ragged; the frame is darker, dirtied, streaked down from the lintel,
    darkened over its outer metres into the rock. The "pointed tan shape" under the mouth was a lone sunlit fir from the
    talus woods: none grow within 110 m of the mouth's line now.
- **Round three, the same day** (the Developer on the v3b stills: "the floor of the hangar is still ugly, lights are blocky
  squares"; the anime frame's floor: clean, blue-grey, a soft sheen):
  - The floor is a sealed deck: one designed blue-grey tone, the tile's grain faint in it (still hex-tiled), each slab (a
    lane wide, 12.5 m long) a shade of its own, crisp sawn joints that fade with distance, bold clean lane paint, a third
    of the old grime, the scorch heaviest behind the plates. A sheen: the eye's ray mirrored in the floor picks up the roof's
    strip-light rows (streaked along the ray) and the day through the mouth, stronger at a grazing look. No extra texture
    reads (`--hangar-tiling=1` still shows the old floor).
  - The light fittings are shapes now (`_lathe`: turned meshes, 10 to 12 sides): the roof's lamps 11 m linear fittings with
    a round opal diffuser in a steel housing and end plates, the walls' lamps round diffusers in back boxes, the door lamps
    bulkhead domes, the beacons a round base, an amber domed lens and four guard bars. A lamp's glass glows brightest
    facing the eye and softer to its rim (so it reads round); out or dim lamps glow less. The beacons' beams start thin at
    the lens and fade edge on; their old glowing box head is gone.

### Round four (2026-12-09)

- Frame rate: the hall's looks A/B'd in one windowed run (`--hangar-gpulog --hangar-gpuab=now,old,nosheen,nohex,flat`:
  the configurations switch every 90 frames so the GPU's clock state is the same for all). The new floor, its sheen and the
  hex tiling cost nothing measurable against the old looks (wide inside: 6.4 ms now vs 6.9 ms old; low lane view 5.4 vs
  5.8; POTATO 3.8 vs 3.8). The 16 ms seen earlier on the overlay was the GPU's clocks, not the hall: separate runs of the
  same view gave anything from 2.9 to 6.5 ms. The floor's sheen is off anyway with LIGHT SHAFTS off (LOW, POTATO), as the
  beacons' beams already were.
- The beacons turn and never blink: the lens lit steadily through the alarm.
- The hall's haze thinner (0.6 -> 0.36 at most, over 320 m), so the far floor and the mouth stay clear.
- The lane beacons up on slim 3.4 m posts (a warning beacon, not a fire extinguisher).
- The ground crew's kit (`_dressing`): two fuel bowsers and a crew truck (the army's own trucks from AllyMeshes, in the
  hall's light, olive drab) along the walls, a tow tug and a cart by the back wall, a forklift with a pallet, two hose
  reels, drums and crates; all out of the lanes (|x| > 54) and merged into the hall's meshes. The vehicles' amber roof
  lights blink through the alarm.
- CLIFF STRATA (`--cliff-strata`, a trial, OFF by default, every map): steep rock in the painted ground gets strata bands,
  sunlit ledges, dark lines under them and broken vertical cracks (shaders/terrain_pl.gdshader `cliff_strata`, compiled
  in only with the flag: TerrainView._build_pl prepends `#define CLIFF_STRATA`; off, the ground's shader is unchanged).
  The hangar's own rock collar (seawall_portal.gdshader, the big face round the mouth) gets the same with the flag.
  Only ground painted as rock gets it: TAKANE's and KITAYAMA's slopes are grass and forest, THE DUSTBOWL has its own paint.
