# THE HIVE: THE TUNNELS' BETA (pathfinding and movement, the swarm test)

**Status (2026-10-25):** a basic working version, approved by the Developer (*"go for it, your best judgement"*). BETA
route through the tunnel network, crawl the walls and ceilings, climb and drop down the shafts, burst out of the sleeper
skins, and the heavies keep to the bores that fit them. The player can fight them. No mission, no objectives, no sortie.

**How to open it:** SETTINGS > DEBUG SCENES:
- **WORLD / TERRAIN > HIVE: TUNNELS, SWARM TEST (PREVIEW)** (`hive_tunnels_swarm`). You stand in a pit chamber at the
  mouth of a cramped bore. Seven waves come at you over about a minute (160 BETA):
  - along a drift, on the floor, the walls and the crown;
  - out of a sleeper skin in the chamber;
  - down the shaft above you, crawling and dropping (the pit's hole is under that shaft, so the droppers fall through
    it to the level below and climb back up);
  - up the shaft from below;
  - three Grappler-class;
  - a Destroyer-class along the trunk and usual bores.
  You can be killed. Back into the cramped bore behind you and the Destroyer-class can't follow (the small ones can).
- **WORLD / TERRAIN > HIVE: TUNNELS, SWARM DOWN THE CHIMNEY (PREVIEW)** (`hive_tunnels_swarm_chimney`). The foot of the
  300 m chimney. BETA burst from a skin 175 m up its wall and come down it, some letting go and dropping; others pour in
  from the tunnels above.
- **FPS / PERFORMANCE > STRESS: HIVE TUNNELS SWARM** (`stress_hive_tunnels`). About 580 BETA at once, in the benchmark's
  warm-up lock, GO and results flow. You are invulnerable.

From the command line: `-- --debug-scene=hive_tunnels_swarm` (add `--invuln` to watch without dying).

**Pictures:** `deliverables/hive_map/tunnel_swarm/`:
- `contact_sheet.jpg` and the shots:
  - 01-03: a drift (floor, walls, crown);
  - 04-05: down the chimney;
  - 06: a Destroyer-class in a trunk bore;
  - 07-08: the cramped bore as refuge;
  - 09: the cockpit fight.
- `drift_swarm.mp4`: 16 s up the drift.
- `captions.txt`.

## 1. The design, as built

| the brief | built |
|---|---|
| **Graph routing, not a navmesh** | The generator now writes the network as a graph (`graph` in `data/zones/hive_tunnels_layout.json`, `tools/gen_hive_tunnels.py graph()`). Its pieces and every other output are byte-for-byte unchanged. **Vertices** (145) are every chamber's ports and every dead end's skin. **Edges** (268) are of two kinds. The **bores** (57) carry their floor centre line through every bend, taper and straight, and the bore's radius at each point. The **chamber links** (211) join each chamber's ports to each other: across the floor between the ports' inner ends, round a pit's hole, or `climb` (30 of them) up and down a shaft's wall. **One distance field per routing group** comes from Dijkstra by length (a binary heap) from the prey. It is rebuilt at most 3.3 times a second, when the prey has moved, and costs 0.4 ms for all the groups. A creature on an edge runs to its end. There it takes the edge that is downhill on the field (`len + D[other end]`). There is no search per creature. |
| **In a tunnel** | A creature is a point on the centre line (edge, distance along it), **an angle round the bore** (0 the floor's middle, ±90° the walls, 180° the crown) and, on a chamber's floor, a lateral place. Floor walkers keep within ±30° (on the flat floor). Its feet stand on the bore's own floor (0.6 r under the axis, as `HiveTunnels.floor_at`), never the heightmap. The prey's own chamber, or its bore within 70 m, is the **FREE** part: straight at it over the floors. A look ahead (every 4 ticks) finds open floor in the open, turning up to ±137° round a hole's lip, a shelf's edge, a pillar or a wall. Every step is checked against a cached floor and the open space (`floor_q`, `HiveTunnels.is_free`). |
| **Climbing** | Each kind has its surfaces (`TunnelNav.SURFACES`). The Tank-class and Soldier-class crawl the walls and hang from the crown. The Grappler-class takes the walls only. The Destroyer-class keeps to the floor. In a bore a crawler eases round to its angle at 1.6 rad/s. Its feet ride the bore's curve at 0.93 r and it stands on the surface's normal: no physics. **Shafts:** the climbing kinds go up and down the shafts' walls (the `climb` links), and a "dropper" lets go at the top and falls. Coming out of a bore into a chamber off the crown, a crawler drops to the floor. Over its prey, a crown crawler drops on it. |
| **Emergence and ambush** | **Spawn points** (66) are in the layout's `graph.spawns`: 21 `skin_drift` (the skin at a dead-end side drift's end), 31 `skin_port` (a skin across a chamber's port), 7 `shaft_top`, 7 `shaft_bottom`. A wave names one (the nth nearest by the field, or a chamber's), or comes in **along the graph** a given distance out (`route`, optionally only in bores of one size). When a skin bursts it throws rock and dust. |
| **Size gating** | Each edge stores `size` (n cramped 16.7 m, m usual 27 m, w trunk 41 m in its middle) and `rmin` (its least radius: a trunk tapers back to 27 at its ends, so it passes what a usual bore does). Each routing group has its least radius and whether it climbs (`TunnelNav.KIND_GROUP`, `NEED_R`, `CLIMBS`). Group 0 (Tank, Soldier, Grappler) goes anywhere and climbs. Group 1 (the Destroyer-class, and the Laser-class should one ever walk) needs 24 m and never climbs. Group 2 (the Fort-class, 66 m) needs 60 m, which no bore has (the Fort-class isn't in this layer yet). So **cramped bores are refuges from the heavies**. A heavy that can't go on **holds** at the mouth (HOLD). Free in a chamber, its look ahead never takes it into a bore too small for it (`HiveTunnels.bore_r_at`). |
| **Performance first** | Everything per creature is in packed arrays (struct of arrays). The far ones (over 380 m from the prey) think every third tick, as do the back of the crowd round the prey. Floors are cached on a 1 m grid. The crowd's separation runs every third tick through a packed spatial hash. The drawing is one MultiMesh per kind, its whole buffer written once a tick (physics-interpolated). The numbers are in section 4. |
| **One shared layer** | `scripts/tunnel_nav.gd` (`TunnelNav`) is the movement layer for any tunnel map. It reads any layout with a `graph` block and asks the space (`HiveTunnels`) for floors and walls. `scripts/tunnel_swarm.gd` (`TunnelSwarm`) is the driver: the waves, the bites and rams, the damage, the drawing. It plugs into the layer as Swarm's own steering does into the terrain. A mission brings the same block (`tunnel_swarm.waves`) a debug scene does. |
| **Fighting** | Rounds and shells stop at the rock, not the heightmap. `HiveTunnels.ray(a, b)` looks at each round's step (its middle and end, then halving to the edge) and the sleeper skins. They meet the tunnels' BETA on the way (`TunnelSwarm.trace` / `hit`, as the Fort-class's). A Destroyer-class's crest turns rifle rounds from its front (sparks, 5% damage). Bursts splash them (`TunnelSwarm.splash`). Kills count on the HUD's tally. The guns' aim point is the BETA or the rock you look at. Gore, the burst's debris and the cases thrown from the guns land on the tunnel's floor (`Terrain.ground`, which is `height()` on every other map: the surface is unchanged). |

### The kinds in the stab

| kind | speed (m/s) | surfaces | its blow | routing |
|---|---|---|---|---|
| Tank-class | 8.5 | floor, walls, crown | legs, 2.5 every ~1.1 s | anywhere, climbs |
| Soldier-class | 13 | floor, walls, crown | legs, 6 every ~1.5 s | anywhere, climbs |
| Grappler-class | 26 | floor, walls | torso, 22 every ~2.5 s | anywhere, climbs |
| Destroyer-class | 36 (its charge held down for the bends) | floor | into a machine at over 10 m/s: trampled (999, as on the surface); else torso 60 every 3 s | usual and trunk bores only, no shafts |

The speeds, sizes and hit points are the surface swarm's (`Swarm.KINDS`), except the Destroyer-class's top speed. They
are drawn with the surface swarm's own meshes and materials: a copy of each material with `own_ground` on
(`shaders/swarm.gdshader`). That stands each one where its transform puts it, turned onto a wall or the crown, never on
the terrain's height. The surface swarm's materials keep `own_ground` 0, and its shader is otherwise unchanged.

### A wave (a debug scene's or a mission's `tunnel_swarm` block)

```json
"tunnel_swarm": {"scale": 1.0, "waves": [
  {"t": 1.0, "from": "route", "dist": 240, "spread": 170, "kinds": {"tank": 24, "warrior": 18}, "crawl": 0.45, "ceiling": 0.45},
  {"t": 2.0, "from": "route", "dist": 1400, "size": "w", "kinds": {"destroyer": 1}},
  {"t": 14.0, "from": "skin_port", "node": "hub_pit_r1_2", "kinds": {"warrior": 10, "tank": 6}, "every": 0.25},
  {"t": 20.0, "from": "skin_drift", "node": "hub_pit_r1_2", "kinds": {"tank": 10}, "crawl": 1.0, "drop": 0.6}
]}
```

- `from`: one of:
  - `route` (`dist` m out along the graph, `spread` m deep, `size` only in bores of that size, `nth` the nth such place);
  - a spawn kind, `skin`, `skin_drift`, `skin_port`, `shaft_top` or `shaft_bottom` (the nth nearest by the field; `node`
    only that chamber's; `min` no nearer than this).
- `crawl`: the share of the climbing kinds on the walls and crown.
- `ceiling`: of those, the share on the crown.
- `drop`: the share that let go of a shaft's wall going down.
- `every`: seconds between each one coming out of a spawn point.
- `scale`, or `--tunnel-swarm-k=<k>`: every wave's small kinds times k (not `laser`).

### The Laser-class (0.7.12, none by default)

`"lasers": [{"at": "spire_basin", "n": 4, "spread": 60, "yaw": 90, "t": 0}]` in the block posts Laser-class on the floor there: `at` a named
point or `[x, y, z]`, `n` 1 to 16 (64 in all the posts), `spread` m round it. They never leave their place. `"laser"` in a wave's `kinds` or in
the pool walks the graph's floors at 6 m/s (no cramped bore) and stands while it has somebody. `--tunnel-lasers=<point>:<n>:<spread>` adds a
post on any tunnel map (tests).

| what | where |
|---|---|
| Who they see and when they fire: LaserNet's rules, by line of sight through the tunnels (rock, pillars, shut gates, BETA) | `scripts/laser_tunnels.gd` |
| Where they stand, their facing, their death, the snapshots (a guest gets every one, at any distance) | `scripts/tunnel_swarm.gd` THE LASER-CLASS DOWN HERE |
| `LASER TUNNEL PASS`: every look against a plain march through the rock, a shot, hiding mid-charge, BETA and gates between, the wing, ordnance, the cost | `tools/laser_tunnel_test.tscn` (scenes `laser_tunnel_spire`, `_stab`, `_trunk`) |
| Two players | `tools/laser_tunnel_coop.tscn` |

## 2. The files

| file | what |
|---|---|
| `scripts/tunnel_nav.gd` | **The shared layer** (TunnelNav). The graph, the fields, the creatures' movement: `step_all`, `_step_edge`, `_arrive`, `_place`, `_goal_check`, `_step_free`, `_step_fall`, `floor_q`, `route_points`, `locate`. |
| `scripts/tunnel_swarm.gd` | **The driver** (TunnelSwarm). The waves, the fight, the hits (`trace`, `hit`, `splash`), the drawing, the tests. |
| `scripts/hive_tunnels.gd` | The space's new queries: `is_free` (the open space as drawn: a bore to its own radius, over its floor), `ray` (a round's step to the first rock), `bore_r_at`, `floor_near`. **`floor_at` fix:** each piece's floor ended square to its own axis, so at every 7.5° bend a wedge of no floor opened on the bend's outside (0.13 m for every metre out from the axis). There a TSF's feet fell for a frame and a BETA found no floor. The floor now runs on that far past its end. |
| `tools/gen_hive_tunnels.py` | `graph()`: the vertices, the bores' lines and radii, the chambers' links (`_inner`, `_pit_leg`, `_well`), the spawn points. |
| `shaders/swarm.gdshader` | `own_ground` (a material uniform, 0 by default). |
| `scripts/weapons.gd` | The rounds' and shells' step against the rock and the tunnels' BETA; bursts' splash; the aim point. |
| `scripts/gore.gd`, `scripts/rifle_fx.gd` | `Terrain.ground(p)` for where things land (the same as `height()` off the tunnels). |
| `scripts/debug_scenes.gd` | The `tunnel_swarm` block. `--chase` / `--zonecam` give a debug scene the chase view from its start (captures). |
| `data/debug_scenes.json` | The three scenes. |

## 3. Tests (`tools/qa_sweep.py`)

| job | checks |
|---|---|
| `dbg_hive_tunnels_swarm`, `dbg_hive_tunnels_swarm_chimney`, `dbg_stress_hive_tunnels` | The scenes boot, no script errors. |
| `hive_tunnel_swarm_check` | `--tunnel-swarm-check=100`, an invulnerable player, 102 s. Twice a second, for every BETA in: its body in the open (never in the rock), one standing on a floor within 3 m of a floor there (never a level off: the levels are 30 m and more apart), a Destroyer-class never in a cramped bore. At the end, at least 60% of the small ones brought to their prey by the graph (into its chamber, or its bore within 70 m), and every heavy there or holding. **TUNNEL SWARM CHECK PASS**: 159 of 159 got there, 0 in the rock, 0 off their floor, 0 heavies in cramped bores, in 22,400 samples. |
| `hive_tunnel_swarm_chimney` | The same down the chimney (84 BETA, 80 s). |
| `hive_tunnel_swarm_fire` | `--tunnel-aim` holds the guns on the nearest one it can see, LMB held. **TUNNEL FIRE PASS** if rounds kill BETA and the rock stops others. (One run: 146 hits, 78 killed, 354 rounds into the rock.) |
| `bench_stress_hive_tunnels` | The benchmark's flow (BENCH FLOW PASS). |
| `hive_tunnels_check`, `hive_tunnels_run` | The TSF in the tunnels, after the floor fix: still PASS. |

Logs: `--tunnel-swarm-log` prints, every 2 s:
- the creatures by mode, how many got there, how many are biting, the kills, hits and rounds into the rock;
- the cost per tick;
- the falls by why;
- where the Destroyer-class is.

`--tunnel-swarm-trace=<i>` follows one creature.

## 4. Performance

**The layer's cost** (headless, per physics tick at 60 Hz):

| situation | cost |
|---|---|
| 43 BETA travelling the bores | 0.13 ms (3 µs each) |
| The swarm test at its peak (160 BETA, all crowding the player) | 1.4-2 ms (nav 0.85, the fight and separation 0.5-1.0, drawing 0.15) |
| 637 BETA (`--tunnel-swarm-k=4`), all crowding the player | 4.1 ms (nav 2.3, fight 1.4, drawing 0.45) |
| The fields | 0.4 ms a rebuild, at most 3.3 times a second |

**The big wave in the tunnels:** STRESS: HIVE TUNNELS SWARM, 579 BETA, windowed 1280x720, default settings, 45 s
after GO with the crowd forming:

| | fps mean | 1% low | 0.1% low | worst frame | frames over 25 ms | physics per frame | primitives |
|---|---|---|---|---|---|---|---|
| vsync on | 59.96 | 41.3 | 37.9 | 26.4 ms | 6 | 4.55 ms | 343 k |
| vsync off | 385 | 94.8 | 76.2 | 14.5 ms | 0 | 0.72 ms | 343 k |

**The surface swarm before and after** (windowed, the same settings):

| | before | after |
|---|---|---|
| STRESS: SWARM, vsync on | 59.93 fps, 1% low 46.0 | 59.95 / 59.96 fps, 1% low 45.8 / 47.3 |
| STRESS: SWARM, vsync off | 366.8 fps, 1% low 177.7 | 368.3 / 371.6 fps, 1% low 194 / 205 |
| BENCHMARK: LASERJAGD HOLD WAVE, vsync off | 182.8 fps, 1% low 77.9 | 183.3 fps, 1% low 82.9 |

The surface swarm is unchanged within the noise.

The tunnels' crowd is GDScript. About 7 µs per creature per tick at the crowd is close to the surface swarm's own
(6-9 µs per thinking individual, `docs/perf_audit.md`). Hundreds at once are fine. Thousands want the C++ port (section 5).

## 5. Porting to C++ (with the swarm's planned GDExtension)

The layer is written to be copied straight across:

- **The graph:** packed arrays already:
  - `vp`, `vnode`;
  - the edges' `ea`, `eb`, `et`, `en`, `esize`, `ermin`, `elen`;
  - the points `pp`, `pr`, `pm`, `pc` with `ep0`;
  - `adj0` / `adje` (CSR);
  - `nwell`.

  A C++ struct of arrays with the same names.
- **The fields:** `build_fields` is Dijkstra with a binary heap over a few hundred vertices. Port it as is, or run it on a
  worker thread.
- **The creatures:** the `a_*` arrays and `step_all`, `_step_edge`, `_arrive`, `_place`, `_goal_check`, `_step_free`,
  `_open_floor`, `_step_fall`, `floor_q`. No dictionaries in the hot path except the floor cache (a hash map in C++).
- **The space:** `HiveTunnels`' volumes are dictionaries today (`_vols`). For C++, compile them to packed structs:
  - type, a, b, r, r2, rw, floor, hole, h, w, l, yaw, y0, y1;
  - the 120 m grid as CSR.

  Then port `floor_at` (13 µs in GDScript: the hottest call), `is_free` (2 µs), `bore_r_at`, `ray` and `collide`. The TSF
  uses the same floor, so it gains too.
- **The driver's hot parts:** `_attack`, `_separate` (the spatial hash), `_write_draw` (one buffer per kind) and `trace`.
- **How it joins the C++ swarm:** the swarm should own its creatures and ask a **movement provider** per zone: the surface
  (the heightmap and the herd's steering) or the tunnels (this layer: edge, s, angle, mode). Bites, hits, deaths, corpses
  and the network then come from the one swarm, not a second driver (section 6).

## 6. Known limits

- **A second driver, not the Swarm's own creatures.** The tunnels' BETA are TunnelSwarm's: simple blows only. They lack
  these surface behaviours:
  - the Tank-class's leap and latch, the Soldier-class's climbing on a downed machine;
  - the Grappler-class's swings and claws;
  - the Destroyer-class's charge physics (turning, overshooting);
  - hit reactions, corpse meshes (the dying plays on the live mesh), blob shadows, footfall audio;
  - radar and HUD markers.

  The sword (SwordCqb) doesn't hit them yet, and the wing neither sees nor shoots them. Folding them into one swarm is the
  C++ port's job (section 5).
- **The prey is the player only** (not the wing, not other humans).
- **The drawn walls are lopsided** (bulges ±, see `hive_tunnels.md`). Crawlers ride an ideal circle at 0.93 r, so in
  places a crawler stands a metre or two off the drawn wall or into it.
- **Chambers:** the links are straight between the ports' inner ends. The halls' columns (fixed 2026-10-25) are simple
  obstacles: the generator puts each hall link's way round any column it would pass through (`_round_columns`), and the
  FREE look ahead never steps into one (`HiveTunnels.in_column`). A body that is pushed by the crowd can still clip one
  for a moment.
- **The pit chamber:**
  - The climb to the upper port runs straight up through the chamber's air between its floor and its dome.
  - Droppers from the shaft above fall through the hole to the level below (the hole is right under that shaft) and climb
    back up. That is realistic, but slow.
- **Fixed 2026-10-25: the pit chambers' lip.** The kit draws the hole and the shaft under it at the same radius (1.25
  bore radii); only the collision well was drawn in (to 1.15), and its floor with it, so a 2.7 m ring round each hole
  had no floor at all and a TSF could drop through the map. The kit's well now has `rf`, its floor's radius, at the drawn
  1.25 (`tools/blender/hive_tunnel_kit.py`, `assets/hive/hive_tunnel_kit.json`); the walls stay drawn in. Stepping off
  the lip, a machine falls down the shaft. `--tunnel-check` tests 288 places in the holes.
- **Fixed 2026-10-25: the main shaft.** The kit has a floorless volume for the shaft past the gallery (its radius
  MAIN_R x 1.06, the middle of its drawn bulge, 430 m down and 490 m up), and the lip's cap is a wall for machines only
  (`"machines": true`). Rounds fired out over the rim fly on to the far wall, or fall away. `--tunnel-check` tests one.
- **Crowds** are kept apart by a simple push. A big wave round one player can't all reach it: the ones at the back
  jostle.
- **Not networked** (a local debug scene; `NET_PROTOCOL` untouched). **For the future:** the host-to-client swarm snapshot
  (`Swarm.snapshot_packets` / `apply_snapshot`) sends x, z, yaw and a leap's lift, and the client stands each on the
  heightmap. In the tunnels it would need y and the surface's normal, or better the creature's edge, s and angle, from
  which the client places it with this layer. Bump `NET_PROTOCOL` then.

## 7. Next steps

1. **The wing in the tunnels** through the flight_nav layer (`docs/flight_nav.md`). Its points route over this graph,
   only bores their size (a TSF fits every bore; the cramped one is walk-only, no hover). `FlightNav`'s steering then gets
   a tunnel mode: the floors from `Terrain.ground`, the walls from `HiveTunnels.collide`, the next point along the graph.
2. **One swarm:** the tunnels' creatures as the Swarm's own, with the leap, latch, swings, charge, corpses, shadows and
   the network, over a movement provider (the C++ port).
3. **A mission's spawns:** the layout's spawn points are ready. A mission's waves name them (skins behind the wing,
   shafts above it).
4. The Fort-class in the halls and the main shaft (its size group is in the data).
