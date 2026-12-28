# THE SEAWALL's civilians: what exists and why (2026-12-05)

One ledger, 15,000 people (data/sorties/seawall/town_large.json "evac", places in data/sorties/zones/seawall.json "evac.large"). Owner: scripts/evac.gd (Evac). Everyone is in exactly one bucket: IN TOWN, WALKING, WAITING, ON THE ROAD, OUT, DEAD, LEFT.

| Kind | Spawns | Goes to | Killed by / saved by | Drawn by | Script |
|---|---|---|---|---|---|
| **In town (hidden count)** | the whole town at load | walking clumps to the nearest shelter during the air raid, then hidden below (`in_town`) | Destroyer-class raze / sinking ships kill from this count only while it's above 0 (after the shelters empty it's 0, so falling buildings kill nobody) | nothing (a number) | evac.gd, evac_pressure.gd (raze) |
| **Shelters** | one in place of a house near each district and half way from each district to the square (needs a house within 220 m) | open at `evac_start`; people run out of the doors in clumps for the square | – | assets/seawall/shelter.glb | evac.gd `_shelters_build` |
| **Walking crowds ("clumps")** | 40-120 people, `k` people a figure (20 here) at a shelter door | the square along the street paths worked out at setup; run 35-70 m from BETA within 150 m, then on to the square | each BETA blow (Allies registry, `_crowd_hit`), Fort-class underfoot, your own feet/rounds (misconduct); reaching the square = WAITING | EvacCrowd MultiMesh figures; dead figures stay as corpses; BetaFeed lifts one to eat | evac.gd, evac_crowd.gd, beta_feed.gd |
| **The square's crowd (WAITING)** | `clumps[0]`, at the muster | boards the convoys at the lot | BETA at the square; panic bolts 30 % of it 160 m away (comes back) | same MultiMesh | evac.gd |
| **Convoy riders (ON THE ROAD)** | buses/trucks in the lot | the expressway to the exit (1400, 2000) | a vehicle destroyed kills all aboard; at the exit = OUT. Still on the road at the end = saved (b95b3a9ba) | Allies vehicles | evac.gd (convoys), allies |
| **Left behind** | at the close every walker/waiter still on foot | stays where it is | BETA blows move them LEFT -> DEAD | their figures keep standing (even once the ledger reaches 0) | evac.gd `_close`, `_left_hit` |
| **Fleeing cars** | car park, burst by the `civ_cars` cue | down `traffic.route` | the roadblock group; not on the ledger | Allies cars | civ_traffic.gd |
| Sound only | screams/panics where people die, the wails bed, building screams, megaphones, the civilians on the army net | – | – | – | evac_pressure.gd, town_voices.gd, army_net |

## Why they ended up in fields and forests
Shiomi was scaled down on 2026-11-21 (9fea92aaf: the town now x -818..942, z -8771..-7270) but the evac places weren't moved:
- **The square and bus lot were at (1185, -6330): ~1 km out in farmland among trees**, past the town's back gate. Every survivor walked 1-2.5 km across open ground to it (the west shelter 2,566 m, 442 s at a run, longer than the 360 s evacuation) and was eaten on the way; after the close the left crowd stood there, which is the crowd seen on the RTB leg (#17). **Fixed today: square at the EXPRESSWAY gate (800, -7430), lot just outside it (880, -7300), routes via the old (1100, -6300).**
- **Two of the four districts are still in the fields** ((-700, -7000), (600, -6900)). They make no shelter themselves, but the BETA's pour/lure points (seawall_site.gd `pour_pts`: the square + districts) and the half-way shelters come from them. Not changed (balance: see below).
- The square's panic bolt ran 160 m straight away from the BETA, so out of an edge square into the fields. Fixed: it now picks the nearest turn back toward the town.

## Duplications / contradictions
- The zone doc says "convoys from the muster downtown", but the square was out of town (fixed).
- Left-behind figures and the ledger separate: once LEFT reaches 0 the figures still stand and still get "killed" (no count). Same for the square's figures after the close.
- Raze/building screams only count `in_town`, which is empty once the shelters empty, so the city's fall kills and screams nobody, while the crowds die elsewhere.
- Scream players were a fixed pool shared by every death in the town, so faraway deaths filled it and nearby ones went silent (fixed: a nearer cry takes the farthest player).
- Figures stood on the heightmap, not the city's raised streets (0.2-0.37 m sunk), and kept their spawn height the whole walk (fixed).
- Moving the square shortens walks: 6 shelters now (3 before, all 1.2-2.6 km out). More people can reach the buses. The Developer should judge the balance.

## Rehaul: shelter -> bus stop -> bus (BUILT 2026-12-05: scripts/evac_stops.gd, cfg "stops")
What was built (the plan below is kept for the why): 6 stops, one on the street outside each shelter (`EvacStops._kerb`, within 80 m of its door); the people come up a door at a time from `evac_start` (none while BETA are within 70 m of it) and walk straight to their stop; each queue is one Evac clump (state "stop", 6-20 figures, the dead dropping figures that the queue closes up over); BETA within 60 m and 30 % of the queue dashes 30 m back toward the door, back after it clears (15 s at most). 24 buses (90 aboard): 2 at each stop's bays, 12 staged outside the gate and sent to the stops with queues; one route per stop at setup (stop -> gate -> drop-off 2.6 km down the expressway, build-cached), driven by EvacStops itself (not Allies.drive). The last call empties the shelters 3x faster; the close leaves the queues (left behind, still killable) and sends the loaded buses. The pour's lures go to the stops (`Evac.city_pts`). The old square, its crowd, the shelter-to-square paths and the convoy queue are not used by THE SEAWALL (REFUGEE still runs them). Debug scenes: seawall_evac_stops (the load), seawall_evac_close (the last minute; `--evac-stops-drop=<m>`, `--evac-burn-at=<s>`). Log: EVAC STOPS lines, the LEDGER check every 20 s, EVAC CHORUS.
Not as planned: the stops aren't on the zone's role table (placed by code at each shelter), the districts weren't moved, no per-stop HUD panel (the alert line says "STOP n - BETA ON THE QUEUE"). A bus at 54 km/h takes ~4-5 min for its first leg, so in THE SEAWALL's ~3.5 min window most make one trip; whoever is aboard at the end counts as saved.
The Developer's direction (2026-12-05): people come up out of the EVAC shelters, walk a short way to a nearby bus collection point and try to get on a bus. One bus holds ~90 (a Japanese city bus crush-loaded; 100 at a squeeze).

**Counts.** 15,000 / 90 = ~167 bus-loads to empty the town. The town won't have that: plan ~24 buses in service (2 bays at each of ~6 stops, 2 more waiting behind each stop), each making 2-3 trips in the evacuation's window, so ~50-70 loads (4,500-6,300 people) at best. "Much too late for most" stays true, and you can see why: not enough buses, BETA on the stops.

**Kept.** Shelters (`_shelters_build`, the shelter.glb, a house removed for each); the ledger (in_town, saved, dead, left, on the road; road counts as saved, b95b3a9ba); the Allies bus vehicles, their damage and "a bus destroyed kills all aboard"; EvacCrowd's MultiMesh figures and corpses; BetaFeed, the screams (with the voice stealing), gore, the panics; the Allies registry proxy as the BETA's target; the HUD bar and the evac control lines; civ_traffic cars as they are.

**Removed.** The single muster square and its `clumps[0]` crowd; the town-wide walking clumps and their street paths (`_town_paths`, `_shelter_out`, `_walk_muster`, `_run_from`); the panic bolt; the six-convoy queue in the lot (`_plan_convoys` queue rows, the last-convoy standing-room rule); the districts as crowd starts (keep them only for placing shelters).

**Stops.** One per shelter, on the nearest street a vehicle can reach within ~80 m of its door (EvacPaths `snap(.., true)` plus `spot_clear`), with 2 bays along the kerb. Put them on the zone's role table next to the shelters so they can be placed by hand.

**Buses.** Each bus has one route worked out once at setup: stop -> the town's streets -> the EXPRESSWAY gate (873, -7339) -> a drop-off ~3 km south (an army checkpoint near (1100, -6300) to (1500, -4500)), where they unload (OUT), turn and come back. A round trip is ~7 km, about 7-8 min at 50-60 km/h, plus ~40 s to load. A bus leaves when it's full or its stop is empty. One path per bus, per route, at setup; nothing per person. A bus lost on the road leaves its stop short of buses.

**Queues.** Each shelter releases its people into its stop's queue over time (the doors open at `evac_start`). Draw the queue as one small cluster (6-20 figures, each a share of the people waiting, e.g. queue / 12) walking the 50-80 m from the door and standing at the bays. Boarding takes figures off at the bus door. No other walking. Walk the ~60 m in a straight line from door to stop, so no grid search is needed at all.

**Deaths you can see.** A BETA reaching a stop queue or a shelter door: figures fall at the stop (corpses, gore, scream at the stop, BetaFeed lifts one), and the queue scatters back toward the shelter door and returns after (a 30 m run, not 160 m). A bus hit on the street or the expressway: aboard killed, fire, a scream burst. A Destroyer-class through a stop flattens the queue. All of it happens at ~6 known points the flight can defend and see, not spread over 2 km of fields.

**Cheap.** ~6 queue clusters plus ~24 buses (Allies vehicles, already budgeted); figure count capped well under today's ~750; no per-person or per-crowd pathfinding at runtime; queues stepped every few ticks when far; screams through the stolen-voice pool.

**Steps.**
1. Role table: shelters + stops placed by hand inside the town (and the districts moved into town).
2. Evac: a stop record {pos, bays, queue, buses}; shelters feed queues; remove the muster square, clumps and the walking paths.
3. Buses: per-bus route (stop -> gate -> drop-off -> back), load/leave/return loop on Allies.drive; ledger hooks (aboard -> road -> out).
4. EvacCrowd: queue clusters (figures = queue / share), the short door-to-stop walk, boarding.
5. Deaths: `_crowd_hit` on a queue; scatter/return; bus hit kills aboard (already there).
6. HUD and lines: per-stop status ("STOP 3 - BETA ON THE QUEUE"), the drop-off count.
7. Debug scenes: one stop under attack, one bus hit on the expressway; then a SEAWALL breach run headless for the ledger.
