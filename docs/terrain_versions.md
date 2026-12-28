# Terrain versions

The graphics overhaul's relief phase (docs/graphics_overhaul.md, phase 4) reshaped the zones' held
territory. The old ground is kept as **version 1**, byte for byte; the new ground is **version 2**.
One switch picks the version for the whole game.

## The switch

| how | what |
|---|---|
| `data/terrain_version.json` | `{"version": 3}`: what every zone loads (absent: the latest) |
| `--terrain=v1` / `v2` / `v3` | overrides it for one run (tests, comparisons) |
| multiplayer | a client flies the **host's** version, whatever its own file says (below) |

`Terrain.version` is the version asked for; `Terrain.loaded_version` is what the loaded zone is
(1 for a zone without a v2 overlay, and for the corridor, which has no v2).
`Terrain.set_version(v)` reloads the zone.

To go back to the old ground everywhere, set `"version": 1`. To take the whole phase out, revert
its commits (the generator, the data, the switch and micro-relief, the multiplayer handshake).

## What version 2 is

`data/zones/<id>_v2.json` is laid over `<id>.json` when the version is 2. Its keys win, and its
`waypoints` merge over the zone's own name by name:

- `heights`, `map`: `<id>_v2_h.bin` and `<id>_v2_map.bin` (same formats as v1, zstd).
- `rivers`: every river and stream as a polyline, source first. Each has `name`, `kind`
  (river / stream / new_stream / delta) and `hw`, the water's half-width in m. A delta has
  `c` / `r` / `dir` instead of points.
- `valleys`: the biggest dry gullies the erosion cut, as polylines, head first.
- `relief`: the generator's parameters (Terrain ignores it).
- `micro`: optional, `{"terrace": m}`, the paddy terraces' step (default 1.6); `{"off": true}`: no micro-relief at all
  (a zone that never had the relief pass, THE SEAWALL).
- `patch`: optional, `{"rect": [i0, j0, ni, nj], "heights", "map"}` instead of whole `heights` / `map`: a window of cells
  (f32 heights and RGBA8 map, row by row, zstd) written over the zone's own bins as they load (`Terrain._apply_patch`).
  Everything outside the window stays the zone's own, so a re-bake of the rest of the zone shows under the overlay.

Version 1's files (`<id>_h.bin`, `<id>_map.bin`, `<id>.json`, `<id>_points.json`) are only read; so are version 2's once version 3 is baked.

### The relief

Baked by `tools/gen_relief.gd`, which reads the v1 bins and runs `tools/relief_v2.py`:

- **Floor hills.** Satoyama hill masses and lone knolls (20-90 m), with open paddy plains between.
- **Foothills.** The smooth v1 ramp between floor and mountain becomes spurs and side valleys.
- **Mountainsides.** Ridges and gullies, stronger the higher the ground stands over its floor.
- **Erosion.** A stream-power pass (Braun-Willett, half resolution, up to 90 m deep) cuts
  dendritic gullies down to the protected rivers and floors.
- **Streams.** Water in the new gullies that reach a river or the sea without crossing a road.
- **The fronts.** A battle-broken band of low hummocks (±4 m, no hills) along each zone's front:
  kitayama's `front.line` (and, narrower, its `front_*` points); coast's `front_*` points.
  The story missions' trench lines and emplacements get the same band.
- **The zone map.** Redone on the new ground. Farmland stays where it's gentle enough to
  terrace (slope < ~0.15), the new hill crowns get woods, and fields too steep now turn to scrub
  and wood. Settled ground is unchanged.

**What stays exactly v1** (the relief fades out round it, v1's ground in the core):

- villages, towns, the airfield, FARPs, posts, pads and mission clearings;
- every road: the main road, the builder's roads, REFUGEE's convoy routes, the story trucks'
  routes;
- rivers and streams (the v1 water);
- the beaches, dunes and the lowest coastal plain (`sea_fade`);
- every ground point the missions and sorties name: starts, resupply, extract, help, overwatch,
  towns, REFUGEE's musters, lots, districts and army posts, the story missions' points and allies.

The bake prints a CHECK of the largest height change on each of these. It must be 0.00 m.

Re-bake (deterministic; commit the bins and the overlay):

    godot --headless --path . -s tools/gen_relief.gd -- [--zone=kitayama] [--zone=coast] [--preview=DIR]

Tune a zone in its overlay's `relief` block (any key of `DEFAULTS` in relief_v2.py: `hills`,
`mount`, `erode_k`, `front_band`, `protect` ...). `sections` prints height profiles.

### The micro-relief (finer than the 31 m grid)

On in version 2 only (global `relief_k.x`). It lives in two places that must stay identical:
`Terrain.micro` (scripts/terrain.gd, inlined in swarm.gd's step) and `terrain_micro`
(shaders/height.gdshaderinc).

- **Paddy terraces.** The farmland is stepped into level plots `micro.terrace` m apart, each with
  a short bank. The height is quantised continuously: the riser is a smoothstep.
- **Farm tracks.** Along the patchwork's 430 m block edges (terrain.gdshader's `fields()`), a
  raised track (+0.5 m) with a ditch either side.
- **Roadside ditches.** 1.2 m deep, 15-28 m off the main road's centre line, between its drawn
  ends. They never run through settled ground.

`tools/relief_shots.tscn` checks the two agree. It is windowed and self-quitting, and samples
4,096 points over farmland, the road and hills. Its PARITY lines must stay in the millimetres.
The laser line-of-sight trace (laser_net.gd) reads the heightmap alone, as before: the
micro-relief (under 2 m) never hides a pilot from a Laser-class.

## What version 3 is (kitayama only)

`data/zones/kitayama_v3.json` (baked by `tools/gen_kitayama_v3.gd`) is version 2's overlay with
KITAYAMA FORWARD AIRFIELD moved 3650 m east and 500 m south, onto the open valley floor east of the
Kitagawa (the Developer 2026-10-18: FIREFLIES' flight flew in circles round the old site, and the
airfield moves for every mission). The overlay carries the new `base` (runway, apron, flat) and the
airfield's waypoints (`pad`, `base`, `runway_n`, `start_1`, `extract_1`, `resupply_1`).

- **The ground.** Version 2's heights, with the new site levelled the way `gen_zone.gd` levelled
  the old one: one height (72.5 m, the median of the ground under the flat) over the `flat` rect,
  a 320 m smoothstep margin into the ground round it. Every cell outside that margin is version 2's,
  byte for byte. The old site stays the levelled field it was, with nothing built on it.
- **The zone map.** On the new site: flat (no detail), no farmland, no woods, as gen_zone paints an
  airfield.
- **What moves with it.** The airfield's buildings (zone_props `_airfield` reads `base`; the control tower
  stands at the apron's south-east corner here, `base.tower`, clear of the climb-out north-west), one
  farmstead that stood on the new site (re-placed by the same rules; the other 39 are where they
  were), and the landmarks' airfield keep-out (rail masts and rocks round it).
- **The missions.** Every kitayama mission and sortie follows the latest version: their
  airfield-relative points (pads, hangars, the tower routes, RTB) are written for version 3. Version
  1 and 2 stay loadable for terrain comparisons, but a story mission flown on them starts at the old
  airfield's ground with the new airfield's points.

A zone without a v3 overlay (the coast, asagiri) loads its v2 when 3 is asked for (Terrain.set_zone takes the
newest overlay up to the version).

## Asagiri (2026-10-19)

ASAGIRI BASIN (docs/maps/asagiri_plan.md) is built at version 1 (`asagiri.json`, the builder) and has a
version 2 overlay (`asagiri_v2.json`, `asagiri_v2_h.bin`, `asagiri_v2_map.bin`), which the game loads under
the global switch's 3 as the coast's is. Nothing in `data/terrain_version.json` is per zone. Its `relief`
keeps the developed basin open: `hills` 38 (kitayama's default 62), `hills_open` 0.15 (more open paddy
between the satoyama), `beyond` 0.8 (the ground north of the line was held till days ago: little worn down),
`mount_max` 130. The levees (the builder's river `levee`), knolls, terraces, towns, depots, roads and every
named point are v1's exactly (CHECK 0.00 m). Re-bake after any change to `asagiri.json`'s terrain:

    godot --headless --path . -s tools/gen_zone.gd -- --zone=asagiri
    godot --headless --path . -s tools/gen_relief.gd -- --zone=asagiri
    godot --headless --path . -s tools/gen_asagiri_v3.gd

**Asagiri's version 3** (`asagiri_v3.json`, baked by `tools/gen_asagiri_v3.gd` from version 2) steepens the
Higashiyama range. The Developer, 2026-10-19: it rose about 0.1 for 3 km and didn't read as an 880 m range over
the basin.
- **What changes:** east of x 3500, blended in to full by x 6500, each cell's height over the basin floor (62 m)
  is lifted by 1.95 at the foot, falling to 1.05 at the crests.
- **Result:**
  - The lower slopes rise about twice as steeply (0.16-0.22).
  - The crests stay at 881 m at most.
  - The Hozumi gorge's walls stand about 200 m over its floor within 700 m of the river.
- **Safe for everything built on it:**
  - The lift is monotonic, so rivers still run downhill.
  - A level town or post moves up as one.
  - Everything west of x 3500 is version 2's, byte for byte.
- **The zone map:** fields too steep now become wood.
- **Versions 1 and 2** stay loadable (`--terrain=v2`).

## THE SEAWALL (2026-12-09)

THE SEAWALL's zone had no relief pass: until now it loaded version 1 under every switch. `seawall_v2.json` (baked by
`tools/gen_seawall_v2.gd`) is a **patch**, not a whole copy: 27 x 28 cells round the launch hangar's site on the east
mountain's sea cliff (x 6594..7344, z -13500..-12750), laid over `seawall_h.bin` / `seawall_map.bin` as they load. The
Developer, 2026-12-06, of three sharp cones under the hangar's mouth: "remove these and make the terrain look more
sensible"; and "try to make it stick out less in the mountain side, the mountaisdie looks a bit crude and the whole area
could do with some work nicening it".
- **What it changes:** the launch tubes' old carving (the zone's "tubes cutting", "tubes drop" and "tubes crag" flattens: a
  levelled 150 m shelf with three cones left on it, a cliff in three level steps to a dead-flat top) becomes a talus apron
  rising to the cliff's foot, a steep rock band with the mouth in it, buttresses either side of the mouth (the rock now
  stands at or in front of the hangar's frame), and over a shoulder at ~400 m the mountain laid back to a ridge. The map's
  "flat" goes from the apron (the orange), with patches of wood.
- **What it keeps:** every cell outside the window; the gun position at (6900, -13400) and 60 m round it; no mission point,
  route or sortie point stands in the window (the bake's CHECK lists what does: the bunker's pad, unchanged).
- **No micro-relief** (`"micro": {"off": true}`): the zone never had it.
- **Re-bake** after any change to `seawall.json`'s terrain inside the window (the "tubes" features):
  `godot --headless --path . -s tools/gen_seawall_v2.gd`. A re-bake elsewhere in the zone needs nothing.
- **Caches** keyed on the terrain version (zone props, ground detail, farm items, evacuation, tac map) rebuild once.
- `--terrain=v1` is the old ground.

## Multiplayer (NET_PROTOCOL 36)

These carry `tv` (the sender's `Terrain.version`), and a client applies the host's:

- the lounge's `hello` / `hi_back`;
- the host's `mission` and `prime` messages;
- `Net._begin` at launch, as a second argument.

So the sortie compiles on the host's ground, and the group flies it. A version-35 peer is refused
at the handshake, so an old build never silently flies different ground.

## Tests

- `python tools/qa_sweep.py --extra=--terrain=v1 ...` runs any sweep on version 1. `--extra`
  goes to every Godot run, including both copies in the two-process tests.
- `godot --path . --audio-driver Dummy res://tools/relief_shots.tscn -- --shots=DIR [--terrain=v1|v2]`
  gives the same cameras on both zones (NOE and altitude, ground only), each view's terrain GPU
  time, and the PARITY check.
