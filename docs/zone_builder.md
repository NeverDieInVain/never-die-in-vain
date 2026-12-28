# Zone builder

Maps ("zones") are 32 x 32 km, 1025 x 1025 heightmap cells (31.25 m), x east, z south (north is
-z), metres. A zone is `data/zones/<id>.json` plus what's baked from it:

| file | what |
|---|---|
| `<id>_h.bin` | heights, float32 N*N (row = z), zstd |
| `<id>_map.bin` | zone map, RGBA8 N*N, zstd: **R** flat (detail bumps damped), **G** farmland, **B** water, **A** forest |
| `<id>_points.json` | named places the features export (builder zones only) |

Bake: `godot --headless --path . -s tools/gen_zone.gd -- --zone=<id> [--preview=C:/path/top.png]`
(the preview is a top-down hillshade with every named point marked, coloured by role).

The bins are committed: every machine loads the same bytes (and the bake is deterministic from
the JSON + its `seed` anyway). **Re-bake and commit the bins whenever the JSON's terrain changes.**
These are **terrain version 1**. Version 2 (the relief overhaul: `<id>_v2_h.bin`, `<id>_v2_map.bin`,
the `<id>_v2.json` overlay) is baked from them by `tools/gen_relief.gd`: after re-baking a zone
here, re-bake its v2 too (docs/terrain_versions.md).
Waypoints (and other non-terrain keys) can change without a re-bake.

Two kinds of zone:

- **kitayama** has no `"features"`: `tools/gen_zone.gd` bakes it with its own hand-written path
  (valley, river, basin, airfield, tributaries). Untouched by the builder: re-baking it gives
  byte-identical bins.
- **Builder zones** (`"features": [...]`, e.g. `coast`): `tools/zone_builder.gd` composes the
  ground from archetypes.

## A builder zone's JSON

```jsonc
{
 "id": "coast", "name": "HAMANOURA COAST", "name_ja": "...", "about": "...",
 "heights": "res://data/zones/coast_h.bin", "map": "res://data/zones/coast_map.bin",
 "seed": 4242,                       // every noise and every seeded choice
 "chaff_allowed": true,              // see Chaff below (false: never in this zone)
 "sea": {"level": 0.0, "colour_deep": [r,g,b], "colour_shallow": [r,g,b], "waves": 0.5},  // omit: no sea
 "road": [a1, p1, a2, p2, ph, x0],   // the main road: x = a1 sin(z/p1) + a2 sin(z/p2 + ph) + x0 (asphalt, telegraph line)
 "road_z": [z0, z1],                 // ...drawn, embanked and poled only between these z
 "terrain": {"base": 10, "roll": 6, "rough": 3},   // the ground before any feature
 "cover": {"farm": 0.6, "forest": 0.7, "treeline": 850, "farm_max": 220,
           "trees": 1.0, "tree_near": 140, "tree_mid": 300},  // fields and forest; tree prop density (perf!)
 "base": { ... },                    // an airfield, as kitayama's (flat rect, height, runway, apron); with an "airfield" feature
 "features": [ ... ],
 "farms": 22,                        // farmsteads scattered over the farmland (zone_props.gd)
 "waypoints": { "<name>": {"x", "z", "role", ...}, ... }
}
```

## Archetypes

Stages run in this order whatever the list order (within a stage, list order):
**land** (range, hills, valley, basin, plateau) -> **sea** (coast, bay) -> **isle** (islands) ->
**flat** (town, airfield, farp, post, pad, flatten) -> **road** (the main road, road) ->
**water** (river, delta). So towns and pads level the ground the hills made, roads run over the
levelled ground, rivers cut through the roads (fords).

| type | params | does |
|---|---|---|
| `range` | `pts` spine, `w` half-width, `h` peak, `rough` 0..1, `wild` (true: never fields, even on a basin floor) | a mountain range, ridged noise along it |
| `hills` | `rect` [x0,z0,x1,z1] or `c`+`r`, `h`, `edge` (fade-in), `scale`, `wild` (true: wooded, not fields, on a basin floor) | rolling hills over an area |
| `valley` | `pts`, `w` floor half-width, `floor` [h start, h end], `side` | a valley floor cut down the line (farmable) |
| `basin` | `c`, `r`, `floor`, `side` | a round basin (farmable floor) |
| `plateau` | `c`, `r` top, `h` (absolute), `edge`, `wild` ("all": a wooded knoll; "edge": a river terrace, fields on top, its scarp wooded), `wobble` (m: a ragged rim) | a flat-topped rise / bluff / mesa / river terrace; a small `r` and a wide `edge` make a rounded knoll |
| `coast` | `pts` shoreline (run it past the map edges), `sea` [x,z] any point at sea, `beach` (70), `dunes` (5 m), `dune_w` (260), `plain` (1600: blend back to land), `shelf` (800), `shelf_depth` (7), `depth` (55), `wiggle` (120), `cliffs` [{`c`,`r`,`h`}] | the sea: seabed, shelf and drop-off, swash, sand beach, dunes (no fields) with a black-pine windbreak behind, coastal plain; cliffs instead of beach near each `cliffs` centre (deep water at the foot) |
| `bay` | `c`, `r` (`rz` for an ellipse) | the sea inside it (unioned with the coast) |
| `islands` | `list` [{`c`,`r`,`h`}] and/or `area` + `count` + `r` [min,max] + `h` [min,max] | islands; `h` < 0 = a shoal that far under the surface |
| `town` | `id`, `name`, `c`, `r`, `style` village / city / port / works, `houses`, `level`, `edge`; city / port: `lots` (0.12, open blocks), `flats` (0.30, blocks of flats), `tall` ([11, 19] m, the flats at the edge / centre); works: `long` (the sheds along the grid's z); `export` (true; false: no `town_<id>` point, for yards and depots); city: `dress` (false; true: varied walls and dark kawara roofs, street, garden and pocket-park trees), `gardens` (false; true: its lots painted as lawns, hedges and grey car parks, not packed earth: Terrain town_map), `old` {`c`, `r`} (with dress: an old quarter of curved lanes and wooden houses instead of the grid), `grove` {`c`, `r`} (with dress: a temple in its grove) | levelled footprint; props: a village (as kitayama's), or a street grid of flats / shops (city), plus warehouses, quay, piers, cranes, tanks, boats (port), or long works sheds and warehouses (works: an industrial estate, a freight yard, a depot). Exports `town_<id>` |
| `airfield` | (uses the JSON's `base`) | levels the airfield rect |
| `farp` | `id`, `c`, `r` (110), `level`, `start`, `yaw` | a FARP clearing: two TSF pads, fuel bladders, ammo, tents, mast. Exports `resupply_<id>` (+ `start_<id>`) |
| `post` | `id`, `c`, `r` (55), `level`, `yaw` | a mountain resupply post on a summit: pad, sandbag ring, containers, hut, comms mast. Exports `resupply_<id>`, `overwatch_<id>` |
| `pad` | `id`, `c`, `r` (50), `level`, `yaw` | a landing pad. Exports `start_<id>` |
| `flatten` | `c`, `r`, `level`, `edge`, `settled` | just a levelled patch |
| `road` | `pts`, `w` (9), `paved` (false) | an embankment on the ground's smoothed profile, kept above the sea; gravel, or `paved`: asphalt as the main road (Terrain._build_paved: a signed-distance texture both terrain shaders read; asagiri's expressway) |
| `river` | `pts` (source first), `hw` (18), `depth` (5), `bank` (140), `levee` (0 m), `levee_at` (hw + 110), `levee_w` (30), `levee_span` ([0, 1]) | a channel whose bed only runs downhill; into the sea at the mouth; with `levee`, an embankment either side (crown that high over the water, the flood corridor between) along that share of its length |
| `delta` | `c` mouth, `r` fan, `dir` seaward, `channels` (4), `hw` (14) | a reed marsh just above the sea cut by channels fanning out |

The builder prints every named point with its ground height and **warns** when a dry-land role
(start, front, push excluded, resupply, laser, extract, overwatch, town, help) is in the water,
or a landing beach's `sea` spawn is less than 4 m deep.

## Named points: the roles

The sortie system picks places **by role**, never by a zone's own names. Every zone gives its
points a `"role"` and a standard name, `<role>_<n>` (n from 1), so code can take "a start", "the
line", "a Laser-class site" in any zone:

| role | names | meaning | extra keys |
|---|---|---|---|
| `start` | `start_1`, `start_<id>` | where a sortie can begin (pad, FARP, LZ): on the ground | `yaw` (deg, 0 = facing north, toward the enemy), `ground: true` |
| `front` | `front_1..n` (west to east) | the friendly front line: positions along it | `yaw` (facing the enemy), `line` (which line) |
| `help` | `help_1..n` | allied positions that may need help (help-the-line, refugees) | |
| `push` | `push_<route>_<step>`: `push_a_1, push_a_2 ...` | assault routes through BETA territory, in order from the line to the objective | `route` |
| `laser` | `laser_1..n` | Laser-class sites (dunes, ridges, nests) | |
| `landing` | `landing_1..n` | beaches where BETA come ashore out of the sea | `sea` [x, z]: where a wave spawns under the water; `yaw` (the way they walk) |
| `beta` | `beta_1..n` | where BETA formations gather / come from (offshore ones are under the sea) | |
| `extract` | `extract_1..n` | extraction / exit points | |
| `safe_line` | `safe_1..n` | bombardment safe lines | `line` [[x,z],[x,z]], `side` [x,z] a point on the safe side |
| `resupply` | `resupply_<n or id>` | FARPs, posts, the airfield | `kind` farp / post / airfield |
| `overwatch` | `overwatch_<n or id>` | high ground over the fight | |
| `town` | `town_<id>` | towns and villages (refugee / city sorties); every kitayama village is one too | `r`, `name`, `style` |

Points without a role (`pad`, `base`, `alpha` ..., story places) keep working as before.

API (`Terrain`, scripts/terrain.gd):

```gdscript
Terrain.set_zone("coast")
Terrain.points_by_role("laser")      # ["laser_1", "laser_2", ...] (sorted)
Terrain.point("laser_2")             # {x, z, y (ground), role, note, ...}
Terrain.routes()                     # ["a", "b", "c"]
Terrain.route("b")                   # ["push_b_1", "push_b_2", "push_b_3"]
Terrain.has_sea(); Terrain.sea_level
Terrain.height(x, z)                 # the ground (under the sea: the seabed)
Terrain.surface(x, z)                # max(ground, sea level): what flight holds height over
Terrain.water_depth(x, z)            # metres of sea here (0 on land)
Terrain.chaff_allowed_at(pos)        # see below
Terrain.farm_share(pos, radius)
```

Missions use any of these names wherever they take a zone place (`"start": "start_2"`,
`--start=front_3`, `--auto=route --route=start_1,push_b_1,push_b_2`).

### The two zones' points

- **kitayama**: start_1 (pad), start_2; front_1-3 across the valley north of Kamiyama; help_1-2;
  routes a (up the valley), b (west ridge), c (Ishida / Kita-sawa); laser_1-3 (Laserjagd's nests
  and north of Kitano); beta_1-2 (the valley's head); extract_1-2; safe_1 (z 2000);
  resupply_1 (airfield); overwatch_1; town_<village> for all six villages. No sea, no landings.
- **coast**: start_1 (airstrip pad), start_2 (FARP), start_farp, start_kawabe; front_1-5 along the
  foothills; help_1-3 (Hamamachi, Minato quay, Shimoda); routes a / b / c across the plain to
  the dunes; laser_1-3 on the dunes behind the three beaches, laser_4 on the delta; landing_1-4
  (three beaches and the bay mouth, each with its `sea` spawn); beta_1 (offshore, under the
  sea), beta_2 (the delta); extract_1-3; safe_1 (z -2300); resupply_farp, resupply_takadai;
  overwatch_1-2 (headlands), overwatch_takadai; town_minato (port), town_hamamachi, town_nishihama,
  town_shimoda, town_kawabe.

## The sea

`"sea": {"level": 0.0, ...}` gives a zone a sea. The ground under it is real terrain (the seabed),
so everything that walks on `Terrain.height` (BETA, the swarm shader) walks on the seabed and
comes up out of the water on its own.

- **Look** (scripts/sea.gd, shaders/sea.gdshader): flat clipmap rings at sea level (7 rings, ~45k
  triangles), opaque, one material: a slow swell that dies in the shallows, colour by water depth
  from the heightmap (no depth texture or screen reads), sky at grazing angles, a hard sun glint,
  a foam line at the shore and bands rolling in. The terrain shader draws sand on beaches and
  dunes (below sea level + ~6 m) and wet sand at the waterline.
- **Splashes**: one pooled MultiMesh of 160 billboards (one draw call): TSFs low over the water
  in NOE throw a wake of spray (under 26 m), a TSF going in / wading splashes, BETA walking
  through the shallows splash (a few sampled per frame). `Sea.splash(pos, size, count)` for
  anything else.
- **TSFs**: in NOE and HAF the sea's surface is the floor: terrain follow and the laser ceiling's
  reference hold height over the water; hitting it hard is a crash ("SEA COLLISION"). In jump mode
  the hover assist holds over the surface too, but landing (C) goes into the water and stands on
  the seabed: **wading** in the shallows (water drags at the legs, more the deeper), **deep water**
  (13 m over the feet: the cockpit's under) floods the hull: 7 s and the machine is lost
  ("FLOODED"). The HUD warns (WADING / DEEP WATER - FLOODING - LIFT OFF); the jump units still lift
  it out. AI wingmen hold height over the surface.
- **BETA from the sea**: a formation placed at a `landing_<n>`'s `sea` point spawns on the seabed
  under the water and walks in (formations advance +z, south: put the sea north of the land, as
  the coast zone does); individuals breaking off wade ashore.
- **Laser-class**: put them on the `laser_<n>` sites (dunes / clifftops): dry land.

## Chaff (anti-laser heavy-metal rounds)

The sortie system's artillery prep can use chaff rounds only where command allows them: not where
they'd poison valuable farmland.

- Zone level: `"chaff_allowed": false` in the JSON bans them anywhere in the zone; `true` or absent
  = judge by the land.
- Per area: `Terrain.chaff_allowed_at(pos, radius = 600, max_farm = 0.25)`: allowed when the
  farmland share (the zone map's G) within `radius` m is under `max_farm`.
  `Terrain.farm_share(pos, radius)` gives the share itself.
- In practice: **kitayama** is farmland nearly everywhere on the valley floor (mostly not allowed:
  only forest, ridges, villages, the airfield); **coast**: the sea, beaches, dunes, the delta
  marsh, the port and the towns are allowed; the coastal paddies behind the dunes are not.

## Performance

Measured 2026-10-10 on the Developer's PC, 1280x720 window, `--disable-vsync`, `--prof`
(averages of the 2 s PROF windows), no BETA (`--debug-scene=empty_field --zone=<id>`), a 60 s NOE
route tour at 30 m:

| | fps avg (min) | world GPU ms avg (p90) | draws | triangles | tree / building props |
|---|---|---|---|---|---|
| kitayama: pad, Minamida, alpha, Kamiyama, bravo, Nakamura, charlie | 452 (391) | 0.47 (0.57) | 249 | 1.03 M | 137,148 / 2,045 |
| coast: the line, the plain, the dunes, the beach, out over the sea, Minato | 440-450 (243-333) | 0.39-0.44 (0.53-0.80) | 258-263 | 0.73-0.75 M | 113,552 / 1,561 |
| coast_wave (400 BETA walking out of the sea, splashes) | 347 (238) | 0.65 (0.73) | 221 | 0.34 M | |

With the default sortie's BETA (wing, formations, fights) both zones sat at the 60 fps vsync cap.
The sea itself is ~45k triangles and one draw; splashes one more.

Budget knobs: `cover.trees` / `tree_near` / `tree_mid` (tree props are the biggest cost: before
thinning, the coast had 220k and cost ~40% more GPU than kitayama), town `houses`, `farms`.

## Formations out of the sea (swarm.gd)

Formation keys (a mission's / the sortie system's "formations"):

- `"ashore": true`: the formation walks on, even engaged (formations normally halt 2.6 km from
  the wing), until its centre is on dry land: a wave spawned at a landing's `sea` point walks up
  out of the water instead of waiting under it.
- `"heading": deg`: it advances that way (0 north, 90 east, 180 south: a landing's `yaw`) instead
  of south.
- Its dust cloud doesn't show over the water.

Debug scenes (main menu > SETTINGS > DEBUG SCENES, or `-- --debug-scene=<id>`): `coast_landing`
(a wave wading in at you, Laser-class on the dune crest), `coast_wave` (a herd's mass walking up
out of the sea), `coast_skim` (NOE out over the water), `coast_deep` (hovering over 20 m of sea:
land and the hull floods).

## Zone extras (asagiri, 2026-10-19)

- `"cover": {"farm_items": k, "ground_detail": k}`: density knobs (default 1). farm_items keeps the farm items on a seeded share k of the ~1 km blocks (the rest aren't even summed: load time); ground_detail scales every GROUND DETAIL site's chance. A basin of farmland needs them (asagiri: 0.22 / 0.45).
- `"defences"`: a standing line (scripts/defences.gd's format, as a mission's), built by main.gd when the mission brings no `defences` of its own; `"zone_defences": false` in a mission turns it off.
- `range` / `hills` `wild`, `plateau` `wild` / `wobble`: see the table.

## Adding a zone

1. Write `data/zones/<id>.json` (copy coast.json's shape): seed, sea (or not), terrain, cover,
   features, waypoints with roles.
2. `godot --headless --path . -s tools/gen_zone.gd -- --zone=<id> --preview=C:/tmp/<id>.png`; look
   at the picture and the point list; fix warnings.
3. Fly it: `-- --zone=<id> --start=start_1 --auto=route --route=start_1,push_a_1,laser_1 --prof`.
4. Commit the JSON, the bins and `<id>_points.json`.
