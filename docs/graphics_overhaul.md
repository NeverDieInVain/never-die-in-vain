# Graphics overhaul plan

The Developer asked for a large graphics overhaul (2026-10-12), split into areas and planned before building.

The constraints, as always:
- FPS first, then multiplayer latency.
- Looks consistent, nice and reasonably modern (the Developer 2026-11-12; the old PS2-era cap is dropped), textured, with no blank white models.
- GPU cost reasonable and scaled by preset; CPU cost negligible (the CPU simulates the BETA hordes).
- Every phase is benchmarked against the current numbers before it merges.

## 1. Terrain

**Where we start**
- Maps are 32 x 32 km, with one height sample every ~31 m (1025 x 1025).
- A clipmap ground mesh follows the camera.
- One ground shader paints from the zone map (R flat, G farmland, B water, A forest) plus noise.
- Props (`zone_props.gd`) cover the villages, forests, hedgerows and the telegraph line.
- Most play happens at NOE, 10-30 m up at 500-800 km/h. The nearest ~300 m of ground and the skyline matter most.

**Direction (the Developer)**
- Nearly every mission is in human-held territory, so held territory gets the overhaul: hilly, varied and lived-in Japan.
- The flat, dead, grey "BETA-levelled" look (churned earth, craters, rubble, no cover) is saved for future deep-strike missions into BETA land.
- **The front line gets a battle-scarred no man's land** (the Developer). It is a band along each zone's front (`front.c`, the line the sorties already use), torn up by both sides:
  - shell-cratered, churned mud;
  - shattered tree stumps and burnt-out farmhouses;
  - abandoned and destroyed tanks, wrecked TSFs, trench lines and tank traps;
  - smoke columns.
  It shades back into green, lived-in country behind our lines. Built from the same decals and clutter as Phase 2, plus a "front" weight in the zone map.

**Phases**

(2026-10-12: the mountain ring, the clutter, the war-torn front and a ground texture pass are built as MISSION STYLE PAINTED, section 5. Still open: valley mist, billboard far forests, wrecked vehicles and TSF husks, BETA trample trails.)
(2026-10-13: the war-torn front rebuilt for GROUND PAINTERLY, with wrecked vehicles: section 1d.)

1. **Cheap visual wins.** Low risk, no gameplay change.
   - Cloud shadows drifting across the ground.
   - A distant low-poly mountain ring beyond the map edge.
   - Valley haze and ground mist that pools in low ground.
   - A field patchwork:
     - per-field colours and crop rows;
     - flooded rice paddies that reflect the sky;
     - dikes and farm tracks.
2. **Near-camera detail.**
   - Instanced clutter within a few hundred metres, placed from the zone map: grass tufts, rocks, bushes, fence posts, abandoned cars, wrecked tanks and TSF husks.
   - Painted war damage: craters, scorch marks, BETA trample trails.
   - Billboard stand-ins for far forests.
3. **Landmarks** along roads and rivers. **Built** (`scripts/landmarks.gd`, `data/landmarks.json`).
   - Power pylon lines, rivers with bridges, highway overpasses and railways.
   - A dam, shrines and torii gates, ruined towns.

   How it works:
   - **Placed by rules, not coordinates.** Everything comes from the zone data at load:
     - the main road, the zone's roads and the villages' lanes;
     - water from the zone map, plus a v2 zone's `rivers` polylines (each one crossing a road gets a bridge);
     - the valleys (a v2 zone's `valleys` too), the front (`front.c` and its direction), forests and slopes.
   - It follows the terrain version that's loaded (`--terrain=v1|v2`): it reads the heights at load.
   - **Kept clear of what the game uses:**
     - the airfield, and an approach funnel off each runway end (450 m either side, widening to 1.5 km at 5 km out);
     - the way up to the line, where the missions fly low: the main road from home to the front, and each start straight to `front.c` (250 m either side). No pylon, pier, shrine or substation goes there;
     - the starts, pads, FARPs and posts;
     - the towns;
     - REFUGEE EXTRACTION's crowds and convoy roads;
     - every point and route named in the zone's waypoints, its role table, its missions and its debug scenes;
     - each mission's flight from beat to beat (its `to` targets in order), and named sequences like `r01`, `r02`... (200 m either side);
     - pylons also stay 600 m from any named place, and power spans never cross a route.
   - **What goes where:**
     - **Power lines:** up to two lines across our side of the line, kept off the missions' flights (so, today, in the rear and on the valley sides). A substation stands where a line ends inside the map.
     - **Railway:** runs beside the main road from home to ~900 m short of the front. It has an embankment, ballast, rails and catenary, girder bridges over water, a station, its access lane, and level crossings.
     - **Bridges:** wherever a road crosses water.
     - **Expressway viaduct:** about 50 m up across a side valley behind the line, so NOE flight goes under it. It never crosses the main road or a mission's way up: QA showed a pier there kills autopilot transits.
     - **Dam:** a concrete dam, or an earth irrigation dam with its reservoir, across a side valley behind the line.
     - **Shrines:** one at the forest edge above each town, with torii down the approach.
     - **Ruined town:** an evacuated, shelled town in no man's land, 0.15-1.35 km in front of the line.
   - **Collision:**
     - Pylons, decks, piers, the dam, masts, torii and shrines are hard, like the airfield's buildings (`Props.collide`). The autopilots and the formation hop them (`Props.obstacle_top`).
     - The cables are strike damage on your own machine, like a big tree (`main._prop_strikes`). Nothing breaks, so nothing goes over the network.
     - Allied vehicles drive on the bridge decks (`Allies._ground`).
   - **Switch:** set `"enabled": false` in `data/landmarks.json`, or pass `--landmarks=off`, and nothing is built or hooked.
   - **Multiplayer:** every machine builds the same landmarks from the zone seed. The setting has to match to join (NET_PROTOCOL 37; 36 is the terrain version; 38 added the big rocks).
   - **Dev flags:**
     - `--landmarks-map=<png>`: the rules and results from above.
     - `--landmarks-log`: why places were turned down, where things went, and cable strikes.
     - `--landmarks-stats`: in a windowed run, the landmarks' draw calls and triangles in view.
4. **Relief overhaul.** Gameplay-affecting.
   - Regenerate the zones with ridgelines, gullies, river valleys (an erosion pass) and terraced hillsides.
   - Shader micro-relief: embankments, ditches, paddy terraces. The CPU's `height()` must match the shader, or collisions will disagree.
   - Retest everything that depends on the ground: laser line of sight, AI routes, swarm movement, mission waypoints and sortie validation.
   - **Built (2026-10-12) as terrain version 2**, with the old ground kept as version 1 behind one switch
     (data/terrain_version.json, `--terrain=v1|v2`; the host's version in multiplayer). See docs/terrain_versions.md.

## 1a. Ground relief and GROUND DETAIL (2026-10-13; the Developer: no grass layer, too much pop-in)

GRASS (3D tufts) stays OFF by default. Instead:

- **RELIEF** (part of GROUND PAINTERLY; `--ground-relief=off` / `TerrainView.set_relief` for A/B):
  - every swatch gets a relief tile baked from its own brushwork (tools/style/make_ground_relief.py ->
    assets/terrain/painterly_relief.png, a Texture2DArray: normal x/z, height, cavity; band-passed per
    layer: grass tufts, straw strokes, plough ridges and clods, canopy crowns, rock, dirt);
  - shaders/terrain_pl.gdshader samples it with the swatch it belongs to (one tap each where that
    layer paints, near only), tilts the ground's own normal and relights with a soft terminator;
    sunlit bumps go warm and shaded ones cool through the existing tint; cavity darkens the hollows;
  - turf hummocks (~1-3 m) come from the painted clumps' screen derivatives (no taps);
  - it fades with the swatches' own detail (far_k) and the mips, flat on water, asphalt and the
    airfield. No parallax (swims at grazing angles; not worth it).
- **Composition** (GPT review of in-game shots): from height the forest is a broad dark mass
  (canopy at 126 m + a turned 610 m read, sparse lit clusters) instead of the 34 m tile's "scales";
  a huge world-space colour map and height bands; the layers' value and hue drawn together with
  distance; dry swathes biased onto crests and high ground; the shade side a little less saturated.
  The farmland masses' layout is the farm layer's, untouched.
- **GROUND DETAIL** (new option `grounddetail`, ON, effective only with GROUND PAINTERLY like
  GRASS; `--ground-detail=off`): scripts/ground_detail.gd, shaders/ground_detail.gdshader.
  - Boulder clusters (bigger and more on slopes), dry-stone walls along the contour, old fences,
    stumps and logs, ruined wall corners (more toward the front); by the roads:
    hokora, jizo, signposts, a broken-down kei van. ~36k instances on Kitayama, built in ~0.45 s the
    first time it's shown.
  - Deterministic from the zone seed and cell hashes; clear of Landmarks' keep-clear raster (reused:
    the zone's own, or one gathered just for it), roads, water, beaches, buildings, route lanes
    (60 m), the forest (its ground is the canopy) and the fields (the zone map's farmland until the
    farm layer's `TerrainView.landuse_at` exists; `_farm` already calls it if present).
  - **No collision, on purpose**: a per-player graphics option can't change what a machine
    collides with in multiplayer (the landmarks' collision needs Net's join check for that).
  - **Small only** (the Developer, 2026-10-13: "anything large enough to damage a mech can be
    permanently placed and have collision"): rocks under 2.9 m (ROCK_MAX, measured on each
    kind's mesh box), dry-stone walls ~1.2 m, ruined corners under 2.5 m, the van 1.9 m, the
    hokora 1.9 m, signs 2.2 m. The utility pole runs (9 m, thin) stay: a TSF knocks them over or
    snaps them (below).
  - **UTILITY POLES** (the Developer: "they can be snapped off or knocked over based on speed of
    impact"): under SNAP_SPEED (42 m/s, ~150 km/h: walking, a hover push) the pole tips over about
    its foot along the push, falling faster as it goes (~0.7-1 s), with a creak, then a thud and
    dust where it lands, and lies there. Faster (NOE, a jump) it snaps at 1.3 m with a crack and
    concrete chips: the stump stays (shader mode 2: the shaft cut jagged, the crossarm and box
    gone), the top (a slot in a 96-slot ring MultiMesh, mode 3: cut below the break with the same
    jag) flies on along the machine's way, tumbling, and lands lying, with dust and a thud. At most 8
    animate at once (the oldest lands early), from `_physics_process` only while one is falling.
    Nothing networked, no damage, no collision. The pole runs have no wires, so there's nothing to
    drop. Scenes: gd_pole_tip (`--realkeys=W@1+3.2 --shot-cam=-292,10668,5,-280,10707,4`),
    gd_pole_snap (`--keys=C*4@0.1 --shot-cam=-300,10700,5,-285,10743,5`).
  - **SMASH** (client side; scripts/smash_hash.gd): a TSF touching an item (its feet to its
    top, MECH_R 3.5 m either side; skimming over the top leaves it) crushes it on this machine:
    rubble chunks of its colour kicked along the machine's way, grit and a low dust puff
    (Gore.rubble, pooled), a crunch from the existing takes (ground_hit for stone, wood_snap
    for wood, crush_metal for the van and signs; one at a time, 110 ms apart), the faintest
    jolt under your own machine for the bigger stones. Then it's hidden: INSTANCE_CUSTOM.w = 1
    on its MultiMesh slot and the shader folds it away. No damage, nothing networked. Who:
    your machine, your wing and the other players' puppets (main._detail_smash, every physics
    tick while the layer is shown and the machine moves). How: SmashHash, a 24 m cell hash of
    every item's world box built with the meshes; a query is the 1-4 cells under a machine and
    the few boxes in them. FARM ITEMS' small ones (hasa racks, straw stacks, bales, pumps, jizo
    shrines) join it: their id in UV.y, a small R8 texture of hidden flags the farm shader
    reads (one texel and a few KB re-sent per smash). Sheds, tanks, vehicles, tree belts stay.
    Test scenes: tools/style/detail_scenes.json gd_smash (a fence), gd_smash_rocks (boulders),
    gd_smash_farm (straw stacks), each with `--realkeys=W@1+20 --smash-log`.
- **BIG ROCKS** (Landmarks' "rocks" step, `features.rocks` in data/landmarks.json;
  scripts/landmark_rocks.gd): every rock big enough to hurt a TSF is world data, built on every
  machine whatever the graphics settings, with hard collision.
  - Outcrops of 2-4 rocks (main 6-10 m across, the others 0.55-0.8 of it) on slopes and knolls,
    the odd lone field boulder (4.5-6 m across) on open flat ground. Every rock stands at least
    ~0.7 of its width and 3.8 m tall (Kitayama: 3.3-11.2 m, median 5.3 m). A 560 m grid from the zone seed: each cell's steepest /
    most-knoll spot of five tries takes an outcrop at 34% if steep or high enough, a flat one a
    boulder at 3.5%. Clear of Landmarks' raster (named places' 170 m, the airfield and its
    approaches, starts, pads, the missions' way up, routes, towns, the crowds, roads, rail, water,
    hard props, other landmarks; not the pylons' 600 m B_NEAR: rocks are low), the forests,
    farmland, buildings and trees. Kitayama: 46 outcrops + 17 boulders, 153 rocks, mostly out in
    the open hill country either side of the valley (the valley floor is farmland and routes).
  - Collision: an oriented box per rock a little inside its lumps (Landmarks._solid): Props.collide
    stops a TSF (a crash hurts as any hard landmark), it can stand on top, and obstacle_top shows
    them to the autopilots and the formation.
  - Drawn with GROUND DETAIL's boulder meshes once more subdivided (GroundDetail.rock_mesh) and its
    material, in every ground style, one MultiMesh per 2 km chunk, each rock dissolving by its own
    distance by 6 km. GROUND DETAIL scatters scree round each (small rocks, smashable).
  - Multiplayer: NET_PROTOCOL 38 (world data changed; a 37 peer would fly through rocks a 38 host
    collides with). The landmarks setting is already checked at the join. `--landmarks-rocks=off`
    (any `--landmarks-<feature>=off|on`) is a dev flag for A/B, not checked at the join.
  - Scene tools/style/detail_scenes.json gd_big_rocks (a field boulder; `--realkeys=W@1+8` walks
    into it: "LANDMARKS hit: rocks").
- **Smash / big rocks bench** (RTX 4090, 1080p MSAA 2X, every PAINTERLY layer, gd_noe, 50 s,
  detail_bench.sh): GROUND DETAIL off / on 0.610 / 0.669 ms GPU with the rocks, 0.669 / 0.723 ms
  with `--landmarks-rocks=off` (run-to-run noise is bigger than the rocks' +2 draws); frame
  1.97-2.15 ms throughout. The smash's CPU (`--prof` "gdsmash", the player walking through items,
  effects included): 0.01 ms a frame; 0.00 at NOE. Build: the hash adds ~25 ms to GROUND DETAIL's
  first build, the rocks ~115-150 ms to Landmarks' (once, at load).
- **QA** (wingdeath, mp_sortie_together, lj_line_engaged, lj_kitayama_11 / 22, lj_coast_55,
  captain_wing_101, refugee_evac_101, dbg_terrain_flyover; GROUND / PROPS / TREES PAINTERLY): all
  OK, 0 script errors, 0 errors, no "LANDMARKS hit: rocks" in any mission (the autopilots never
  touched one); mission verdicts within their usual spread (mp_sortie_together's start-pad death is
  there with `--landmarks-rocks=off` too; refugee_evac's 1 leak predates this).
  - Drawing: per 2 km chunk one MultiMesh per size class (BIG: boulders, walls, ruins, poles, car,
    shrine; SMALL: rocks, posts, rails, stumps, logs, jizo, signs), each an "uber" mesh of all the
    class's kinds, the instance drawing only its own (the rest collapse). One shared material, lit
    as the painted ground. Each instance dissolves by its own distance (BIG 1.86-3 km, SMALL
    0.68-1.1 km, screen dither); the chunk's visibility range is that plus its box's half-diagonal,
    so a chunk is only culled once every instance in it is gone.
- **Bench** (RTX 4090, 1080p native MSAA 2X, every PAINTERLY layer, GRASS off, configs alternated
  every 4 s for 70 s, tools/style/detail_bench.sh): relief +0.014 ms (hover) / +0.029 ms (NOE);
  GROUND DETAIL +0.085 ms (hover, +20 draws incl. depth prepass, +540k prims mostly collapsed
  uber-mesh vertices) / +0.045 ms (NOE, +10 draws). Frame time unchanged within noise.
- **Pop-in** (tools/style/pop_check.py, 16 s at NOE, ON vs OFF): hills 13591 vs 13746 block
  events, TERRAIN FLYOVER 19570 vs 19624 (middle band 6863 vs 6891): the items add none.
- Sheets: builds/trailer/ground_detail/ (relief_before_after.png, items_before_after.png,
  relief_tiles_swatch_height_lit.png). Tools: tools/style/detail_shots.sh (+ `--shot-cam=x,z,h,tx,tz,th`,
  tools/style/shot_cam.gd), detail_scenes.json, detail_sheets.py, detail_bench.sh; cmp / bench cfgs
  relief_on|off, gdetail_on|off.
- Left: the valley floor is mostly zone-map farmland, so few items there until the farm layer's
  land use frees the non-field ground; the uber mesh could be split (rocks vs built) to cut the
  collapsed vertices if the prims ever matter; GROUND DETAIL has no CLASSIC look (it only exists
  with GROUND PAINTERLY).

## 1c. FARM FIELDS: farmland on part of the land, farmsteads, points of interest (2026-10-13)

The Developer: "a terrain painter for placing farm fields, but don't spam them everywhere, allow a
natural look so only part of the land has farmlands, with farm buildings and other items of
interest to draw the eye." Part of GROUND PAINTERLY (no new option; `--fields=off` and the bench /
cmp configs `fields_on|off` for A/B). CLASSIC is untouched.

- **Where** (scripts/farm_land.gd, `FarmLand`): the zone map's farmland (its G: Kitayama's valley
  floors, the coast's strip) is where fields *can* be. A district score is baked once per zone
  (257 x 257 cells of 125 m, ~0.3 s): a ~2.8 km clustering noise, the farmsteads (each a district's
  heart), the villages and settled ground, flat low ground near water, a little road pull. Only
  **`FarmLand.FARM_SHARE` (0.42, the one tunable)** of the farmland is farmed: the threshold is
  measured on the zone's own plots, so the share is exact. A fallow fringe (old boundaries gone to
  grass, a few hedges left) between the districts and the meadow, scrub and wild grass round them.
  Kitayama: 42% of its farmland farmed = 2.5% of the map; the rest of the valley floor is meadow.
- **Plots**: 430 m blocks (Terrain.micro's raised farm tracks run along their edges: painted as
  tracks with ruts, grass crown and damp ditches), each turned up to 14 degrees, cut into a brick
  layout (columns of uneven width, each column its own rows: no grid, no checkerboard); ~38% warped
  (curved, skewed edges) or split by a slanting line into a trapezoid and a wedge (`PLOT_IRREG`).
  Estates (a few adjacent columns, ~230 m of rows) farm alike: mostly green crop and pasture, some
  ploughed earth, a little gold and hay (`USE`); paddies `PADDY_SHARE` (25%) of the farmed land, only
  on the paddy-fit low wet ground, in blocks.
- **Boundaries**, each shared by the plots either side and intermittent along it: earthen dikes (the
  paddies'), hedgerows (painted bushes, lumpy, broken), irrigation ditches (the sky in them), grass
  strips, plain edges; grass tongues eating into the corners. Anti-aliased from the pixel's own
  footprint and gone before they're sub-pixel; crop rows and furrows fade to their average before they
  can moire (swr). From the air the districts keep the meadow's bush shade off them: open farmland
  bands between the forest masses instead of camo islands.
- **Shader**: shaders/farm_land.gdshaderinc (`gp_farm`), called from a small marked hook in
  gp_ground_tex (`FARM FIELDS hook`); with the fields off, the old soft masses (and their relief).
- **CPU = GPU**: integer hashes (no sin hashes) and texel fetches of the bake and the zone map, so
  `FarmLand.plot` / `landuse_at` agree with what's painted exactly (bar float rounding on a boundary).
- **The query** (for anything placed on the ground): `FarmLand.landuse_at(x, z)` -> OPEN, FALLOW,
  FIELD, PADDY, EDGE (within ~2.5 m of a boundary), TRACK; `FarmLand.is_field(x, z)`;
  `TerrainView.landuse_at(x, z)` -> bool (field, boundary or track: GROUND DETAIL keeps off those, so
  the fallow and meadow inside the districts get their rocks and fences). ~10-30 us a call.
- **Items** (scripts/farm_items.gd, built the first time GROUND PAINTERLY shows with the fields,
  ~0.75 s): bare hasa racks by the paddies, racks hung with straw and straw stacks (nio) on the gold
  and hay, wrapped round bales (white, black, pale green) on hay and pasture, a tin-roofed field shed
  in a corner, water tanks, irrigation pumps at a ditch, an old tractor at a ploughed headland, kei
  trucks on the tracks, jizo shrines (a hokora, three jizo in red bibs) at some track crossings; every
  farmstead's yard dressed (tractor, kei truck, stack, tank, shed); and **tree belts** (yashiki-mori:
  rounded crowns and cedars on the north-west of every farmstead, groves round the villages) so
  farmsteads and villages read as grouped masses from the air (GPT's review). Kitayama: ~1,400
  items, ~430 belt trees. Kept clear of the Landmarks raster (named places, routes, the airfield and
  approaches, towns, starts, crowds' ground, roads, rail, landmarks), water, slopes, buildings.
  - **No collision**, as GROUND DETAIL's: a per-player graphics layer can't change what a machine
    collides with. The belt trees are 8-14 m: a TSF flies through them (GROUND DETAIL's reasoning;
    if they should collide they belong in the zone's props, Net-checked).
  - Drawing: one static mesh per 4 km chunk (4 draw nodes in view at most), shaders/farm_items.gdshader
    (the PROPS STYLE painted set, lit as the props). Each item dissolves on its own over the last 28%
    of its reach (screen dither): jizo 450 m, pumps 500, tanks 800, bales 900, stacks / vehicles
    1000, racks 1150, sheds 1700, belts 3500 m; past it its vertices fold away.
- **Bench** (RTX 4090, 1080p native MSAA 2X, every PAINTERLY layer, GRASS off, fields off / on
  alternated every 4 s for 60 s, tools/style/fields_bench.sh; world GPU ms):
  district from 750 m 0.571 -> 0.604 (+8 draws: 4 chunk meshes, depth prepass + colour), on the
  ground among the items 0.703 -> 0.745 (+2), NOE through the district 0.595 -> 0.583 (noise),
  TERRAIN FLYOVER 0.695 -> 0.722 (+9). Frame time unchanged within noise. Nothing per frame on the
  CPU; load +~1 s (bake 0.13 + shares 0.17, items ~0.75, on Kitayama).
- **Pop-in** (tools/style/pop_check.py, 11 s of 60 fps recordings, fields on vs off): NOE at 28 m
  through the Okumura district 271 vs 269 block events (the worst are trees entering at the screen's
  edge, the same frames in both); 110 m over the district 1 vs 1. Consecutive frames eyeballed: the
  items fade in by dither, no pops.
- **Sheets**: builds/trailer/fields/ (sheet_high_district, high_wild, top_district, noe, noe_chase,
  farmstead, items, flyover, vs_reference). Tools: tools/style/fields_all.sh (every grab + the sheets),
  fields_shots.sh, fields_scenes.json, fields_sheets.py, fields_bench.sh, fields_iter.sh (terrain
  only, fixed cameras, seconds), fields_map.gd (the land use as a map image, headless); `--farm-log`
  (where the items and farmsteads went); `--zonecam=...,2` (heights over the ground at the player).
- Left: the corridor has no zone map, so no districts there yet (its ground is as before); the
  village and farmstead *buildings* still take zone_props' palettes (a palette per cluster would mean
  changing the networked props' colours at load: the props owner's call); ploughed plots have no
  furrow relief yet (the relief tile reads world-aligned, the plots' furrows turn); hasa racks are bare
  frames or straw curtains (no seasonal state).

## 1d. THE FRONT: the war-torn band at the front line (2026-10-13; part of GROUND PAINTERLY and GROUND DETAIL)

The Developer: "did you ever do a front line / mashed up / bombed out texture for front line areas — a better one I
mean". The old one was MISSION STYLE PAINTED's (retired). This is the painterly ground's own, built against a GPT
reference (`docs/art/style/painterly_frontline_ref.png`, made from the painterly concept) and five GPT critique passes,
each against that original reference: 4.5 / 6.9 / 7.7 / 6.5 / 7.0 out of 10 (sheets `builds/trailer/frontline/pass1-5.png`).

- **The line** (scripts/front_band.gd, `FrontBand`): the mission's own trench line if it builds one (its `defences`, the
  longest line: THE MINAMIDA LINE in story_02), else the zone's front from the sorties' role table (`front.line` and
  `front_dir`: THE NAKAMURA LINE on Kitayama). Up to 8 points; the end segments run on (the front crosses the map),
  the band a little lighter past the ends. `--front-log` prints what it picked; `--front-band=off` turns it all off.
- **The band**: 0..1 by the signed distance to the line, its edges ragged (300 m and 110 m noise): war-worn our side
  from ~700 m back (trampled, yellowed, shell holes, ruts), the worst from the line to ~1.1 km out, thinning to ~3.8 km
  toward the enemy; patchy (where the barrages fell). CPU (`FrontBand.war`) and GPU (shaders/front_line.gdshaderinc
  `fb_war`, worked out per vertex in terrain_pl's vertex stage) are the same function.
- **The ground** (shaders/front_band.gdshaderinc `fb_paint`, called from gp_ground_tex before the rivers: the rivers
  still run through):
  - churned mud in GPT's palette (damp 61/54/42, mud 72/59/45, ochre dry crowns, scorch 40/39/34, dead grass,
    spared olive-green patches), a quarter less saturated than the country round it, darker damp bowls and warm crowns;
  - craters in three uneven populations (2-5 m, 4-9 m, 11-18 m across), clustered, warped off round (three angular
    harmonics), bowls offset from their lips, a third with a one-sided spoil fan, a quarter half buried; ~12% hold
    muddy water with the sky in it (more in rain); their slopes lit by the sun (`fb_light`); each size gone into a
    painted mottle before it is ~2 px across;
  - churned heaps and hollows (two warped octaves, lit), painted splinters and planks near the camera, scorch and ash,
    a dark drainage run down the middle of no man's land, tyre and track ruts (supply runs up to the line, an old
    attack's tracks out into it, the lateral track behind the trench);
  - trenches: a zig-zag fire trench just behind the line (dark cut, duckboards and timber revetments near, a sandbag
    parapet, spoil berms both sides, cave-ins, communication trenches back) when the mission doesn't build its own
    (Defences raises real earthworks on its line); an old overrun trench ~520 m out, half filled and flooded in stretches;
  - the main road through it: its paint gone, wet, broken up and swallowed by mud in stretches, craters punched in it.
- **The farms yield**: FarmLand's district score drops to nothing in the band (the fields go fallow toward it, the
  share is made up elsewhere); its bake key includes the line.
- **The zone's trees in the band are burnt out** (the Developer, 2026-10-13: "redone as burned out stumps or burnt
  branches, not just brown reskinned"; `Props.tree_fate`, `Props._burnt_trees`, `GroundDetail.burnt_tree_meshes`):
  in its heart (strength 0.65 and up) shattered stumps 1-4 m (jagged splintered tops) and a quarter tall stripped
  trunks (snapped crowns, 2-4 broken stubs); toward its edges burnt bare trees (forked limbs and twigs, no leaves),
  stumps and trunks; past strength 0.3 the trees stand, scorched (tree_pl.gdshader: the leaves browned and blackened
  in patches, a few dropped). Charred black with ash-grey tops (GROUND DETAIL's material and dissolve: stumps gone by
  750 m, trunks and bare trees by 2 km). World data (the mission and the zone, every machine alike, whatever the
  graphics): a stump has no collision (no prop id); a trunk or bare tree is a breakable with a thin trunk's collider
  (1.8-2.8 m box) instead of the crown's; no leafy colliders left. The forest floor under them is charred litter and
  ash, not canopy. Kitayama: ~7k stumps (prop ids 145,477 -> 138,362). `--front-trees=off` for A/B grabs only.
- **The telegraph line and the utility poles through it are wrecked** (the Developer: "telegraph poles still upright";
  `Props.pole_fate`): in the band's heart gone (a charred snapped base in 3 of 10); toward its edges snapped (the
  lower part standing, the top lying by it), fallen flat, leaning hard, fewer standing the deeper in; back in green
  country normal. Only the standing and leaning ones are breakables with collision; wires only between two standing
  poles. GROUND DETAIL's own pole runs follow the same fate (cosmetic, crushable); its fences don't survive in the band
  (fewer rails toward it), its signs and roadside shrines neither (rubble instead), its cars there burnt out.
  `--front-poles=off` for A/B grabs only.
- **NET_PROTOCOL 40**: the poles and trees above are world data (prop ids, collision): a 39 peer would disagree.
- **The buildings through it are ruined** (2026-10-16). The Developer: "houses in the no man's land area, entire towns,
  perfect, when they should be destroyed at least a bit."
  - **What each building becomes** (`Props.ruin_fate`): standing but scarred, sagging, a burnt-out or bombed roofless
    shell, or a rubble footprint.
    - Scarred: soot-dark and a little racked.
    - Sagging: leaning 5-12 degrees, squashed to 70-85%, its rubble spilt round it.
    - Shell: the kind's wreck shell, charred.
    - Rubble footprint: the wreck flattened.
  - **How much:** it follows `Props.ruin_strength`. That is the band's own strength, rising on past it to all of it over
    the BETA's side. At full strength none is left whole; in the band's middle about one in seven still is.
  - **No new art:** it reuses the zone's own meshes and the breakable-scenery pass's wreck meshes. The standing ones are
    moved and re-tinted in their own MultiMeshes. The wrecks laid at load are batched per 2 km chunk and kind.
  - **Kept whole:** the airfield, the starts / pads / posts and REFUGEE's crowds' ground (Landmarks' raster).
  - **Farm items:** FarmItems' small things thin out the same way. Nobody's farming out there.
  - **World data:** it comes from the mission's front, the zone's seed and the place. A shell or rubble footprint is
    broken (no collision). A sagging building keeps a collider cut to its sagged height. That makes it
    **NET_PROTOCOL 46** (45 was taken by a lobby change made alongside).
  - **Tests and A/B:** `--front-ruins=off` for A/B grabs only. `--ruinlog` / `--ruinlog=x,z` print the line and the
    fates.
- **The farmsteads' and villages' tree belts are the zone's trees** (2026-10-16). The Developer: "old asset trees".
  - **Before:** FarmItems drew them as their own low cones and domes.
  - **Now:** `Props.cosmetic_trees` draws them with the same species meshes, TREES CLASSIC / PAINTERLY like the rest,
    with no collision. They burn in the band as the forests do.
  - **Stumps:** under PAINTERLY, snapped trees' stumps are GROUND DETAIL's splintered stump.
  - **Test:** `--treeaudit` lists every drawn batch by owner and material at `--quit`.
- **Ash** (shaders/ash.gdshader, the Developer: "big and blobby"): fine flakes 4-10 cm, thin, soft-edged and
  fluttering as they tumble, held to ~1.5-5 px at 1080p however near (kept 2 m off the lens, fainter rather than
  smaller far off), slow on the wind, a few faint embers; its amount from the band's strength (Weather._front_k:
  most in no man's land, none in green country); 1,000 flakes (was 1,400 blobs).
- **War items** (GROUND DETAIL, `_front_band`; no collision, smashable like the rest): burnt and splintered stumps,
  snapped trunks and dead stripped trees up to ~13 m (clustered, leaning), Czech hedgehogs (rows in front of the painted
  trench, clusters out in no man's land, some toppled), concertina wire in broken 15-35 m runs (two cards with a drawn
  coil, `GroundDetail.wire_texture`), leaning pickets, sandbag runs on the painted trench's parapet, rubble, asphalt slab
  clusters on the roads through it, burnt-out tanks and trucks, burnt-out farmsteads (charred ruined corners, beams,
  rubble). Three classes of their own (C_WAR / C_WARBIG / C_WRECK), drawn as the rest now are (one MultiMesh per kind
  and chunk, each kind its own mesh: DRAW_GROUPS), in 900 / 1300 / 2000 m chunks (rare kinds in 6 km cells), with short
  per-item reaches (320-850 m, wrecks 1.8 km; a chunk's range is its own items'), each item dissolving by its own
  distance. Kitayama: ~36k items (the low stumps trimmed to ~12k as the least seen; ~8.4k trunks and dead trees, 3.3k 4 m
  wire segments, 1.8k hedgehogs...), built in ~0.5-0.75 s.
- **Cost** (docs/perf_audit.md, after merging the per-kind drawing): NOE through no man's land +0.043 ms world GPU;
  hovering 20 m over the line with the band filling the view +0.095 ms (cockpit) / +0.14 ms (chase), nearly all of it
  the ground (+0.09; the items +0.01-0.04); frame time unchanged; nothing per frame on the CPU; load +~0.5-0.75 s.
- **Tools**: tools/style/front_iter.sh (terrain only, fixed cameras, seconds), front_scenes.json (fl_noe, fl_noe_chase,
  fl_noe_along, fl_hover, fl_hover_line, fl_hover_chase, fl_still), front_shots.sh, front_all.sh (every grab; `before`:
  `--front-band=off`), front_sheets.py, front_bench.sh; MissionStyle cmp / bench cfgs `front_on|front_off|front_ground|
  front_items`; `--front-dbg=N` (parts of the ground off, for timing), `--front-wire=off`.
- **Sheets**: builds/trailer/frontline/ (gpt_reference.png, front_before_after.png: cockpit NOE, chase, hovering in no
  man's land, 30 m over the trench, 160 m up over our side; pass1-5.png, pass3_closeup.png, shots/, pop/).
- Left (GPT's last pass): denser set dressing and hero landmarks (a big ruin, a shattered road as the composition's
  spine) would close more of the gap than another ground pass; smoke wisps not done.

## 1e. ROAD v2: the main road's painted tarmac (2026-10-14; GROUND PAINTERLY)

- **Why**: the Developer, on a low chase shot: "road texture needs redoing, looks rather streaky still", then "needs a
  painterly matching tarmac textured look, if performance allows" and "the lines are a little perfect".
- **What was wrong** (shaders/terrain_pl.gdshader, the old road block):
  - **The streaks**: a painted-wash read stretched 20x along the road (`paint_tex` at `(rdx / 3.5, z / 70)`). Near the
    camera it fanned out into long radial smears.
  - **The "cracks"**: a ridge of value noise stretched along the road (`sdx / 1.6, z / 9`). Its width followed the
    noise's slope, so it drew wide, soft dark blobs instead of lines.
  - **The horizontal seam**: the edge of a repair-patch rectangle (8 x 26 m hash cells with hard, axis-aligned sides),
    seen edge-on at a glancing angle. The cracks also changed character across it.
  - **No grain at all**, so the road read as a flat grey smear.
- **Now**:
  - **Tarmac**: GPT's painted tarmac swatch (`docs/art/style/painterly_src/tarmac_swatch.png`, asked for in the ground
    swatches' brushwork).
    - `tools/style/make_road_textures.py` makes it seamless, flattens it and calibrates it into
      `assets/terrain/painterly_tarmac.png` (512 px, A its grain).
    - It is read in world space at ~6 m a tile, turned 16 deg off the road's line. It is mipmapped and anisotropic:
      the aggregate shows near and its average far, never stretched.
    - The painted wash (210 m) and a brush-sized read (19 m) tone it +/-6%, warm and cool.
    - The wheel paths are a touch paler and polished, with oil between them and the crown a little darker.
  - **Cracks, sealant and patches** come from one 32 x 32 m road-space tile of distance fields
    (`assets/terrain/painterly_road_cracks.png`, 1024 px, also from make_road_textures.py). It is read at
    `(sdx / 32 + 0.5, z / 32)` with the road's own derivatives.
    - **R, open cracks**: longitudinal (the lane joint, the wheel paths, the edges), transverse, their branches, and
      alligator nets in the wheel paths.
      - They are ~3.5 cm wide and crisp: the field's own fwidth anti-aliases them. Here and there they break up into
        the aggregate.
      - Far off they are drawn wider and fainter as the mips blur the field, so the ink stays the same and they never
        break into dashes or shimmer. They are gone by 16 cm a pixel.
      - A 13 x 41 m noise decides which stretches show them.
    - **G, tar-sealed cracks**: dark bands 5-11 cm wide, with the sky faintly in them at a glancing angle. They have
      their own noise.
    - **B, repair patches**: irregular cut shapes of newer, smoother tarmac about 8% darker, with a thin sealed edge.
    - **A, the patch ids**: each patch shows on only ~38% of the tile's repeats, so the tile never reads as a repeat.
  - **Lines**:
    - The paint is faded in long stretches (~25 m), flaked in patches (~3 m) and thinner in the wheel paths.
    - Near, the paint is worn through to the tarmac's grain, crisp. Far, the coverage alone shows, with no sparkle.
    - The edges waver as if painted by hand: +/-6 cm over ~20 m, +/-2 cm at 0.9 m, and a +/-1.7 cm ragged edge at
      0.35 m. The dash ends are uneven.
    - The colour is dirty and varies along the length, and cracks and sealant run through the paint.
    - The positions and widths are unchanged, so the lines still guide navigation.
  - **Edges**: the crumbling edge (its wander, bites and chunks) is as before, with its broken lip now drawn dark.
    - The grit strip is speckled with the tarmac's aggregate, with broken bits of asphalt lying in it (gone by 20 cm a
      pixel).
    - The shoulder, grass tongues and verge are unchanged.
  - **THE FRONT's band** keeps its craters, mud slabs and wet ground, and now:
    - it is cracked all over (the crack gate opens with the band);
    - ash and dirt lie over the asphalt;
    - it has no repair patches;
    - the slabs' edges follow the crack net.
- **Cost** (perf first):
  - The ground under the road (gp_ground_tex) is no longer painted where it can never show (`rdx < 9 m`, outside THE
    FRONT's band). Its derivatives are now taken before the branch.
  - The edge's noise runs only past 8.5 m, and the lines' noise only near the lines.
  - Texture reads on the asphalt: the tarmac, the crack tile, and the 19 m and 210 m wash. The old road read the
    210 m wash and the stretched streak, over the full ground painted underneath.
  - The terrain-only bench (`tools/style/road_bench.gd`: fixed cameras on Kitayama's road, old and new interleaved in
    one process, best of 16 blocks) is 0.02-0.4 ms cheaper.
  - In game, the whole world's cost is unchanged.
  - Numbers: docs/perf_audit.md.
- **Sheets** (builds/trailer/road_v2/):
  - road_v2_all.png: every view, before and after. road_v2_<view>.png: one view with a crop. The views are the low
    chase on the road (the Developer's view), NOE in the seat, 30 m above, a close-up and the front band.
  - crack_tile_preview.png: the crack tile. pop_*.png / pop_*.json: the pop checks.
- **Tools**:
  - `tools/style/make_road_textures.py`.
  - `road_bench.gd`: `-- --quit=999 --out=DIR --tag=T [--alt=res://old.gdshader]`.
  - `road_sheets.py`.
  - The `fl_road_chase` preset in front_scenes.json: NOE up the road into the band.
- **GPT's critique of the first pass** said the cracks were too dense and black, the patches outlined and the lines too
  clean. Applied:
  - crack ink 0.5 -> 0.3, and lost into the grain;
  - crack stretches 0.32-0.6 -> 0.45-0.72;
  - patches 8% darker, with a 3 cm edge at 30%;
  - more flaking;
  - line width varying +/-8%.

## 1b. Trees: CLASSIC / PAINTERLY (2026-10-12, default CLASSIC until the Developer approves)

SETTINGS > GRAPHICS > TREES, or `--trees-style=classic|painterly`. Looks only: the same trees in the same places (zone data, every machine alike), the same collision, strikes, breakage and networking.

- **Art:** GPT's painted tree sheet (`docs/art/style/painterly_src/tree_parts_gpt.png`, from the painterly reference), keyed and repacked by `tools/style/key_trees.py` into `assets/props/painterly_trees.png`: four whole trees (sugi, keyaki, bamboo, red pine) over four foliage cards (a cedar spray, a leaf clump, a cedar crown and a broadleaf crown seen from above).
- **Built on the trees' own MultiMeshes** (`Props.set_tree_style`): only each batch's mesh and material are swapped, so draw calls and instances are unchanged.
  - The species keep their mapping: sugi to sugi, pine to red pine, keyaki to broadleaf, bamboo to bamboo.
- **Near tree** (`Props._pl_mesh`, 60-110 vertices, indexed):
  - a painted low-poly trunk;
  - the whole painted tree crossed 2-4 ways, so the silhouette is the painting's from any side;
  - leafy cards round the crown: drooping cedar tiers tipped back so they read from above, leaf clumps with tipped crowns over them, and flat pine pads.
  - Normals point out from each clump's heart. `shaders/tree_pl.gdshader` is unshaded and does its own per-vertex light with the ground's sun and cloud shadows: warm on the sun side, cool blue-green in shade, darker low in the crown.
  - A gentle sway in the wind, more at the top.
- **No pop-in:** each mesh also holds one far card, turned to the camera about the tree's own up axis. Per instance, by distance, in the same draw:
  - At 230-320 m the near tree dissolves pixel by pixel while the card fills the same pixels (complementary screen dithers).
  - The card then dissolves over 550 m into the painted canopy, ending at `_pl_far()`: VEGETATION less 1,450 m, but at least 60% of it.
  - A batch's visibility range is measured from its 2 km chunk's centre (≤ ~1,420 m from any tree in it), and the batch is drawn to `_pl_far() + 1,450`. Every tree has gone before its batch can stop drawing.
  - CLASSIC instead drops whole 2 km chunks at once at VEGETATION.
  - With GROUND PAINTERLY, the forest canopy in `terrain_pl.gdshader` deepens to the trees' tone across that dissolve (`TerrainView.set_canopy`).
- **Cost** (`tools/style/tree_bench.sh`, 1080p native, MSAA 2X, GROUND PAINTERLY, CLASSIC and PAINTERLY alternated every 4 s for 64 s; world-view GPU):

  | Scene | CLASSIC | PAINTERLY | Draws | Primitives |
  |---|---|---|---|---|
  | 25 m over the forest | 0.81 / 0.74 ms | 0.64 / 0.61 ms | 223 = 223 | 1151k -> 805k |
  | 15 m hover | 0.79 / 0.82 ms | 0.60 / 0.68 ms | 234 = 234 | 1109k -> 787k |
  | NOE, cockpit | 0.92 ms | 0.70 ms | 230 = 230 | 1407k -> 1017k |
  | 300 m up | 0.80 ms | 0.59 ms | 241 = 241 | 1308k -> 895k |

  - Frame time is the same. No per-frame CPU work.
  - Alpha to coverage was dropped: it added an extra pass per batch. The cut-out's alpha is lifted with the mip level instead, so far trees keep their body.
- **Tools:**
  - `tools/style/tree_scenes.json`: Kitayama's forest band west of the airfield (`tools/style/tree_find.gd` finds stands).
  - `tree_shots.sh` and `tree_all.sh` (same-moment CLASSIC / PAINTERLY grabs), then `tree_sheet.py`.
  - `tree_bench.sh`: MSBENCH now also prints draws and primitives.
  - `--trees-extra=m` draws PAINTERLY's trees further, at the cost of more batches.
- **Sheets:** `builds/trailer/trees/`.

## 2. BETA (in progress, 2026-10-12)

The Developer: the general look is right, but they read as toys. The goal is to sell weird alien horror.

- **References:** `docs/art/beta/destroyer_concept.png` and `docs/art/beta/tank_warrior_concept.png`. These are GPT concepts, used as guides and not copied.
- **Revert point:** tag `gfx-beta-baseline`. Each step is its own commit.

**A. Skin** (swarm shader, every kind)
- desaturated, mottled flesh with veins;
- wet sheen;
- light showing through thin parts (legs, lips);
- mud and blood build-up;
- per-instance variation.

**B. Models**
- **Destroyer, per the Developer:**
  - a yellowy-brown, lobed, rock-like body;
  - a crest with a bulbous centre and two sharper, wider blades per side, fanning into a 3D shield.
- **Tank-class:** human teeth, gums and lips; a softer, fleshier body.
- **Then:** Warrior, Grappler and Laser-class.

**C. Motion**
- **Destroyer: a better, heavier charge gallop** (the Developer's particular ask). Keep the bounding run they like, but make it stronger: massive strides, the crest driving and dipping, a weighty settle on each landing;
- an irregular, twitchy gait;
- idle life: chewing, breathing, head twitches.

**E. New animations** (the Developer approved all five, 2026-10-12; start after A-D land, built on the new rigs)
- *Status (2026-10-12):* in: the Soldier-class's reach and strike (on its lore body), the Grappler-class's slam tell and pinning/dragging, the deaths, the Destroyer's charge wind-up (the fallback until its baked animations). Waiting for the rebuilt Tank-class: its three. All driven from each kind's rig pivots (uniforms: BetaMeshes.soldier_rig(), g_*, tank_*, the bound pivots), so a rebuilt mesh reuses them by tagging its parts; clips with tools/preview_beta_anims.gd.
1. **Tank-class:**
   - a pounce, mouth wide open as it lands;
   - frenzied feeding while latched;
   - swarming that climbs over each other.
2. **Warrior-class:**
   - reaching and grabbing with the long arms;
   - the stalk-head rearing back before it strikes.
3. **Grappler-class:**
   - a slam with a visible wind-up tell;
   - dragging or pinning a downed TSF.
4. **Deaths:** thrashing, collapsing and curling up before becoming a corpse.
5. **Destroyer:** a charge wind-up (head down, crest forward, digging in), which is also a fair warning.

**D. Presence**
- contact shadows and dust;
- the far herd in haze;
- wet clicking and chewing sounds.

## 3. Sky, lighting and weather (in progress, 2026-10-12)

The Developer: weather effects, anything for atmosphere, without hurting performance.

**Where we start**
- Godot's basic gradient sky.
- `scripts/weather.gd` presets: clear, overcast, rain, storm, dusk and fog.
- Height fog in the valleys.
- One rain-streak mesh around the camera.
- An unused `wet` hook in the terrain shader.

**Rules**
- Nothing expensive: no volumetric fog, no real-time global illumination (SDFGI), no screen-space reflections.
- Every extra sits behind a graphics-quality tier.
- FPS check each phase.
- Revert tag `gfx-sky-baseline`.

**Phases**
1. **Sky and light.**
   - A custom sky shader: layered drifting clouds, a sun disc with glow, horizon haze, war smoke columns on the horizon.
   - Cloud shadows on the ground.
   - Better tonemapping and a colour grade per weather.
   - Low-quality bloom on lasers, explosions, thrusters and tracers.
2. **Weather you feel in the cockpit.**
   - Rain droplets on the canopy and screens, and rain drumming on the hull.
   - Wet ground sheen and puddles.
   - Storm lightning flashes with delayed thunder.
   - Ash, embers and smoke haze near the front.
   - One shared wind direction.
3. **Time of day and night ops.**
   - Dawn, morning, golden hour and dusk presets.
   - Night: illumination flares, searchlights, tracers lighting the dark, horizon artillery, night vision on the cockpit screens.
   - Night changes gameplay. The Developer (2026-10-12): night ops were already planned for later, so Phase 3 waits; build Phases 1-2 now.

**Built: Phases 1 and 2 (2026-10-12)**
- The SKY / WEATHER FX setting on the graphics page (`--skyfx=low|medium|high`):
  - LOW is the old look and cost.
  - The LOW preset uses LOW; RETRO uses MEDIUM; SHARP and NATIVE use HIGH.
- `shaders/sky.gdshader`:
  - Cloud layers (two at MEDIUM; three with a domain warp at HIGH).
  - The sun disc and halo, horizon haze in the fog colour, and war smoke columns toward the front.
  - It does not use TIME. The clouds drift via the global `cloud_drift`, so the radiance map only rebuilds when the weather changes.
- Cloud shadows (`shaders/weather.gdshaderinc`, one texture sample in the terrain). The sun on the machines also dims under the cloud at the camera.
- Filmic tonemap plus a colour grade per sky, and glow above an HDR threshold (lasers, flashes, tracers, plumes, the sun, embers).
- Weather effects:
  - Rain beads on the sensor screens, and a wet sheen and puddles on the ground.
  - Lightning (an env flash plus delayed thunder), and ash and embers near the zone's front line.
  - One wind per mission, also exposed as the global `wx_wind`.
- Rain drumming on the hull and thunder play at every tier.
- Cost: +0.3 ms (MEDIUM) and +0.4 ms (HIGH) GPU at native 1080p with MSAA 4x, in a storm with ash.
- Tests: `--wx-cycle=SECONDS[:preset+key=v,...]` runs every preset at every tier; `--wx-shot=DIR` saves the world view for each.

## 3b. Anime look test (2026-10-12, default OFF)

A light anime treatment to compare against the current look: SETTINGS > GRAPHICS > ANIME LOOK (OFF / LIGHT / STRONG), or `--anime=off|light|strong`.

- Thin ink lines and softly banded sunlight on the TSFs, vehicles, buildings, props and the cockpit; a glint and a rim light on the machines.
- Never on the BETA, the ground, the sky, effects or the HUD (stencil-marked; `scripts/anime_look.gd`, `shaders/anime_post.gdshader`).
- OFF costs nothing. LIGHT is about +0.15 ms world GPU and +0.12 ms cockpit GPU at 1080p.
- Comparison sheets: `builds/trailer/anime_test/`.

## 4. (next area: to plan)

## 5. Mission style: CLASSIC / PAINTED (2026-10-12, default PAINTED)

The Developer had GPT paint over one of our NOE frames (`docs/art/style/mission_style_target_gpt.webp`; ours: `mission_style_current.png`), and loves the chibi lounge's crisp pixel art (`lobby_style_ref.png`). The brief: blend that in subtly, and "it just looks nice without looking ten-million-4090-GPUs-required nice". The target is an American desert; ours is translated to the Japanese countryside.

SETTINGS > GRAPHICS > MISSION STYLE (a display knob, so the presets leave it alone), or `--mstyle=classic|painted` for a run. Code: `scripts/mission_style.gd`. This builds most of terrain phases 1-2 above: the mountain ring, near-camera clutter, and the no man's land band.

- **CLASSIC** builds nothing, and the `style_*` globals stay at zero. The ground shader takes its old path. Today's look and cost, checked frame against frame.
- **PAINTED** has four parts. Tests can switch any of them off with `--mstyle-parts=horizon,clutter,ground,grade`.
  - **Horizon:** a ring of three forested ridgelines round the camera, beyond the drawn ground, with a hazy apron under them.
    - Hazed into the fog's colour, at least as hazy as the ground that far off, in flat bands with dithered seams.
    - Seeded per zone; it drops away toward the sea.
    - One draw (`shaders/horizon.gdshader`).
  - **Clutter:** everything is placed in the vertex shader (`shaders/clutter.gdshader`). Each kind is a MultiMesh grid of cells that wraps round the camera. What stands in a cell is a hash of the world cell plus the zone map, so:
    - there is no CPU placement and nothing is networked;
    - every machine sees the same things;
    - nothing can be hit.

    The kinds:
    - grass, susuki, reed and wildflower tufts;
    - bushes, a few autumn red or yellow;
    - young cedars, rocks and bamboo groves;
    - rice-straw stacks, and hasa drying racks along the levees of harvested plots;
    - wayside shrines with a small torii at field-block corners;
    - reflector posts along the main road;
    - in no man's land: burnt stumps, snapped trunks, tank traps and rubble.

    Placement:
    - Kept off buildings, hard props, landmarks' boxes, the railway, lanes, the road, the airfield and the water. A 2048² keep-out mask is built at load.
    - The reach follows VEGETATION.
    - The meshes are in `scripts/clutter_meshes.gd`. The atlas is `tools/make_clutter_atlas.py` → `assets/props/clutter_atlas.png`.
  - **Ground:** the painted path in `terrain.gdshader`:
    - a warmer olive palette, pushed through hue-shifted four-shade pixel-art ramps in 1-2 m clusters;
    - worn earth in the open grass, and wildflower specks up close;
    - along a zone's front (the sorties' front line): churned mud, scorch, and shell craters (lit rims, dark pits, some flooded).

    The weather include, the v2 micro-relief and the sky reflections are untouched.
  - **Grade:** warmer, richer, with cooler shadows, on top of the SKY / WEATHER FX grade (`MissionStyle.grade`, called from `Weather.set_tier`).
  - **Light:** soft, slightly stepped diffuse on the TSFs, vehicles, buildings and props. This is the ANIME LOOK's banding post with no ink (AnimeLook level 3), plus a faint sky rim on the machines. It runs only while ANIME LOOK is OFF.
  - **Material:** hand-painted variation on the TSFs (`shaders/mech.gdshader`, global `style_mat`):
    - per-plate hue, and soft gradients down each face;
    - warmer lit tops;
    - soft AO under and low on the machine;
    - contact shading near the ground.

    No geometry, animation or silhouette change.
  - **Tuning:** F10 in a sortie (`scripts/style_tuner.gd`) opens sliders for stylisation, AO, sunlight, fog, bloom, colour grade and SSAO (off by default, the one costly extra).
    - Live, and saved in the settings (`[mstyle]`).
    - `--mstyle-tune=key:v,...` sets them for a run; `--mstyle-tuner` opens the panel.
  - **Edges:** the clutter's cut-outs use alpha to coverage under MSAA. The presets' AA is unchanged: RETRO is hard pixels with no AA, SHARP is MSAA 2x, NATIVE is MSAA 4x.
- **LOOK: ORIGINAL / OVERHAUL** (a display row; `--look=original|overhaul`) is one switch for every visual overhaul option.
  - **ORIGINAL** sets SKY / WEATHER FX LOW, ANIME LOOK OFF, MISSION STYLE CLASSIC, BETA LOOK ORIGINAL, COCKPIT VIEW CLASSIC, SPEED SMEAR STRONG and HUD MODE FIGURE OFF.
  - **OVERHAUL** sets the new defaults.
  - Each option stays adjustable; the row then reads MIXED.
  - The terrain version and the landmarks are the world (the host's in multiplayer), not per-player graphics, so they're left out.
  - BETA LOOK takes effect at the next start: the swarm's shapes are fixed in `Swarm`'s statics.
- **Lighting-layer cost** (RTX 4090, NATIVE, NOE over the herd, chase camera): CLASSIC 0.46 ms, PAINTED 0.62 ms world GPU.
  - Soft light about +0.08 ms.
  - Clutter about +0.08 ms.
  - Material: within noise.
  - SSAO: about +0.03 ms.
- **Tests:**
  - `--mstyle-cmp=DIR:T:classic+painted+painted_light+original+overhaul` grabs the same frozen moment in each config.
  - `--mstyle-bench` takes `painted-light`, `painted-material` and `painted_ssao`.
- **ANIME LOOK** stays its own option. PAINTED + LIGHT is in the comparison sheets. LIGHT adds little to the countryside, because its ink stays off the ground and the clutter (no shimmer). PAINTED does not turn it on.
- **Cost** (RTX 4090, 1080p, world-view GPU, `--mstyle-bench`):
  - **NOE over the herd** (tr3_noe), NATIVE MSAA 4x: 0.50 → 0.58 ms. RETRO: 0.41 → 0.52 ms.
  - **Static field:** 0.32 → 0.42 ms. All of it is the clutter; the ground and the horizon measure as zero.
  - **Frame time:** unchanged. There is no per-frame CPU work beyond a check every half second.
  - **Slower GPUs:** expect several times the clutter's cost. A shorter VEGETATION shrinks its grid.
- **Tests:**
  - `--mstyle-bench=SECS[:classic,painted,painted-clutter,painted+k0k3,...]` cycles the configs live and prints `MSBENCH` GPU and frame times at exit.
  - "MSTYLE built" prints the clutter's verts per kind.
- **Comparison sheets:** `builds/trailer/style_pass/`.

## 6. Props style: CLASSIC / PAINTERLY (graphics layer 3, 2026-10-12, default CLASSIC)

The Developer: the buildings and props each had their own noisy, photo-like texture (a concrete pillar, a pinkish wooden barn, white sheds), matching neither each other nor the land. Brought up to the painterly reference (`docs/art/style/painterly_concept_option3.png`).

SETTINGS > GRAPHICS > PROPS STYLE, or `--props-style=classic|painterly`. LOOK ORIGINAL sets CLASSIC; OVERHAUL sets `Game.PROPS_STYLE_DEFAULT` (CLASSIC until approved). Code: `scripts/props_style.gd`.

- **Why its own option:** it sits beside GROUND (layer 1) and SKY STYLE (layer 2) as the third layer of the painterly look, so each can be judged and approved on its own. It is a display knob: the quality presets leave it alone, since it costs next to nothing.
- **One shared hand-painted texture set:**
  - `assets/props/painterly_props.png` is a Texture2DArray (12 x 512 px, VRAM-compressed, mipmapped). It holds lime plaster, dark cedar shitami, weathered vertical boards, corrugated sheet, cast concrete, vermilion shrine wood, charcoal and blue-grey kawara, rusty tin, thatch, painted steel and dressed stone.
  - `assets/buildings/facade_pl.png` is the facade atlas, in the same layout. It holds painted sash windows, the koshi lattice, the genkan, plank and barn doors, the steel door, shutters, kura doors and school windows. The other tiles are softened into paint.
  - Both come from GPT's sheets (`docs/art/style/painterly_src/props_*.png`, with the reference attached) via `tools/style/make_props_textures.py`. The tool makes the tiles seamless, removes tile-sized blotches, eases chroma, and gives the neutrals the reference's own white balance (measured on its asphalt and kerb). It also prints each layer's mean for the shaders.
- **Applied by a shader swap, nothing else:**
  - The buildings' material and every `PropDetail.vc` / `flat` material get a PAINTERLY twin: `shaders/building_pl.gdshader` and `shaders/prop_detail_pl.gdshader`.
  - Each twin is the same source (`*.gdshaderinc`) with `#define PAINTERLY`, plus `shaders/props_pl.gdshaderinc`. CLASSIC compiles exactly as before.
  - The meshes, draw calls, collision, breakage, wrecks and the network are untouched.
- **Buildings:** each classic surface maps to a painted layer.
  - Plaster walls are pale plaster. Japanese houses get a dark board skirt and corner posts.
  - Timber walls are dark cedar shitami. Concrete is painted concrete. Sheds and works are corrugated.
  - Kawara roofs are charcoal, or blue-grey for the glazed ones. The brown roofs are now thatch (kayabuki).
  - Red and rusty tin roofs are rusty corrugated. The rest are painted tin.
  - Each building keeps part of its own colour, and its face shading, as a ratio to the surface's usual colour.
  - The far box and plain parts take the painted surface's average, so a village far off is the colour it is up close.
  - Streaks and grime noise are gone. What remains is soft grounding at the foot and shade under the eaves.
- **Props** (the works, the airfield's gantries and pad, the telegraph line, the landmarks, the defences, the rear base, the range's plywood targets):
  - They keep their own colours, painted over with the set's light and dark: concrete for "rough", painted steel for "metal", boards for "wood".
  - Vermilion faces (torii, the chimneys' bands) use the shrine wood, and timber-brown faces use the boards. The works' walls are corrugated sheet.
  - A soft painted wash goes over everything, with colours eased toward the painting's.
  - They are lit per pixel.
- **Light:** a softened terminator, the sun side warm and the shade cool (a faint cool fill), as on the painted ground. It is the shaders' own `light()`.
- **Pop-in:**
  - Every mesh's last reach end now dissolves over a band inside its old range, with no extra draws:
    - the buildings' far boxes at 9 km;
    - fences;
    - the telegraph line;
    - the landmarks' concrete, steel and wood chunks at 3-5.5 km.
  - Tier handovers past 1 km crossfade over ~200 m: a group's buildings to their far box at 2.6 km, and the pylons' near and far tiers.
    - Both tiers are drawn only while a group is in that ring.
    - The tier coming in takes exactly the pixels the one going out drops (the same screen dither).
  - The 480 m close-up / plain swap stays a switch: the silhouette is the same, and a crossfade would draw both tiers of every village crossing it.
- **Cost:** RTX 4090, 1920x1080, SHARP (2/3 res, MSAA 2X), vsync off, configs swapped every 4 s (`tools/style/props_bench.sh`). Figures are world GPU / frame time / draws, CLASSIC → PAINTERLY.

  | View | World GPU (ms) | Frame time (ms) | Draws |
  |---|---|---|---|
  | Village, fixed camera | 0.391 → 0.392 | 1.55 → 1.56 | n/a |
  | Over the valley, 120 m up | 0.383 → 0.384 | 1.38 → 1.35 | 126 → 126 |
  | NOE into Minamida | 0.482 → 0.484 | 1.38 → 1.37 | 136 → 138 |
  | Airfield hangars | 0.719 → 0.723 | n/a | n/a |
  | The corridor's works | 0.259 → 0.258 | n/a | n/a |

  - All differences are within noise. No per-frame CPU work.
  - The NOE draw difference is mostly the moving camera sampling different moments: without the fades it reads 136 → 137.
- **Tests:**
  - `--props-nofade` turns off the dissolves.
  - `--mstyle-cmp=DIR:T:props_classic+props_painterly` and `--mstyle-bench=SECS:props_classic,props_painterly`.
  - `tools/style/props_all.sh` grabs every comparison shot, and `tools/style/props_sheets.py` makes the sheets.
- **Sheets:**
  - `builds/trailer/props/final/` (props only, the other layers CLASSIC);
  - `builds/trailer/props/final_fullstack/` (with GROUND and SKY STYLE PAINTERLY, and beside the reference);
  - `builds/trailer/props/swatches_gpt_calibrated_tiled.png`.

## 7. Movement feel: GROUND WASH and SPEED FX (2026-10-13)

The Developer: "exhaust plumes for when hovering very close to the ground, some dirt kicked up / back draft effect
visible from the cockpit to visually cue the player they are in hover mode, not walking." GPT's review: movement feel
at 500-700 km/h (ground streaking, things whipping past, camera vibration, thruster bloom, dust wake, horizon banking),
and the TSF still looking like "a model hovering over the background" (contact and ambient shadowing low on it).

**What was already there** (kept): SpeedFx (scripts/speed_fx.gd) - air streaks and vapour wisps round the sensor head,
the player's sun-cast blob shadow, pass-by whooshes with a jolt, the FOV kick on boost and at speed, SPEED SMEAR on the
sensor screens (OFF / SUBTLE default / STRONG); the cockpit's head spring, g-load and rumble (throttle, speed, scraping,
the BETA's footfalls, NOE ground-effect buffeting under 12 m); the camera rolls with the machine in the cockpit (the
sensor rides the hull: NOE bank-to-turn and Q/E rolls tilt the horizon); the jump units' plumes (shaders/jet_flame.gdshader:
core, shock diamonds, afterburner flare; they already bloom at SKY / WEATHER FX MEDIUM and up); MISSION STYLE PAINTED's
contact shading on the TSFs (style_mat). Missing: anything under a hovering TSF (SpeedFx's jet-wash only ran in NOE
over 40 m/s, a few small brown puffs), any contact shadow for the wing and other players, contact / low AO on the TSFs
outside PAINTED, the chase view's bank, and anything low and fast past the cockpit.

**Added** (scripts/ground_wash.gd `GroundWash`, driven from SpeedFx.update; shaders ground_wash_sheet / ground_wash_puff /
ground_rush):
- **The downwash** on the units (the model's own plume state: out on the legs, lit in the air, hovering, NOE, skimming
  on boost) within 15 m of the ground: full under 3 m, about 60% at 8 m, gone by 15 m; a little more on boost. Every
  TSF in the sortie (yours, the AI wing, other players' machines from their replicated pos / vel / agl / model state:
  nothing new on the network).
  - **A sheet on the ground** under each machine (one MultiMesh, an instance a machine, draped on the terrain in the
    vertex shader with the ground's own height function, pulled a little toward the camera so the ground's triangles
    never cut it): streaks of dust racing outward from under it (polar noise, textureGrad so the seam has no mip line),
    a scoured patch in the middle, the plumes' warm light very low down; at speed the pattern turns into a long wake
    streaming back along the flight line; on water rings of ripples and a white spray.
  - **Billows and flecks** (one MultiMesh of 320 camera-facing quads, aged and drifted on the GPU from their spawn data;
    the CPU writes a few new ones a frame): hovering, a ring of dust billows blown out 30-40 m and rising 6-12 m (the
    cockpit's main view sees them over the ground ahead and between the guns), lumpy-edged (the armour noise eats into
    the soft dot); flung flecks tumbling and falling back; moving, billows dragged along with the air and left behind
    as a wake. What they're made of is read off the zone map where they were born (GPU): pale dust on the meadow, brown
    earth on farmland, grass and leaf flecks, clods, white spray and droplets over rivers (the zone map's B) and the sea
    (flagged by the CPU: the sea isn't in the zone map). Tinted by the sun's colour (dusk, overcast).
  - Hovering low also buffets the cockpit a little (the downwash bouncing back off the ground; not the legs' stomp).
- **Contact shadows**: the same sheet darkens a TSF-footprint ellipse under every machine, standing or flying low
  (fading out by 18 m), and the TSFs' own shader (shaders/mech.gdshader) gets `tsf_ground` (a new global, set only in a
  sortie): contact shading on parts within ~3 m of the ground, a softer ground occlusion up to ~9 m, and darker
  undersides and low parts (legs, jump units) - at any MISSION STYLE (PAINTED's own stays as it was, the stronger wins).
- **SPEED FX** (new display option, `Game.GFX "speedfx"`: OFF / SUBTLE (default; LOOK OVERHAUL) / STRONG; LOOK ORIGINAL
  sets OFF; `--speed-fx=off|subtle|strong`):
  - the near-ground rush: low (under ~16 m) and fast (from ~200 km/h), grass, leaves, straw and grit streaking past in
    the first 3 m over the ground (1,400 world-fixed streaks in a 150 m box wrapped round whichever camera draws,
    draped on the terrain, coloured by the land, spray over water; never under ~1.5 px wide: no sparkle);
  - the hull shuddering low and fast and on boost (Cockpit.speed_rumble, on top of the existing rumble; small:
    the sensor picture moves a fraction of a degree);
  - the chase view banks with the machine (30% of its roll at STRONG, eased) and buffets low and fast.
  - Not touched: SPEED SMEAR (already SUBTLE by default; no ghosting / temporal smear was added anywhere).
- OFF still keeps the downwash and the contact shadows: they're the cue that you're on the units.
- No cockpit gesture: hover already has its own switch and lamp (CockpitDress "hover"); the cue is the dust itself.

**Cost** (RTX 4090, 1080p native, MSAA 2X, every PAINTERLY layer on, GRASS off, tools/style/wash_bench.sh, wash off /
on swapped every 4 s for 60 s; world view GPU ms, frame ms):
| scene | GPU off -> on | frame off -> on | draws |
|---|---|---|---|
| wb_hover (cockpit, 3 m over the river bank) | 0.674 -> 0.681 | 1.888 -> 1.885 | 523 -> 527 |
| wb_hover_chase (chase, a wingman by) | 0.731 -> 0.787 | 1.994 -> 2.072 | 646 -> 651 |
| w_noe (cockpit, ~700 km/h, two wingmen) | 0.681 -> 0.708 | 2.954 -> 3.120 | 684 -> 699 |
CPU (headless, the editor's debug GDScript, --washlog / --prof): GroundWash ~30-45 us a frame with three machines
(SpeedFx's PROF entry 0.05 -> 0.11 ms); no terrain query per machine (each machine's own agl), one per new puff
avoided too (the machine's ground), the water lookup 4 times a second a machine. Three draws per view (sheets, puffs,
rush).

**Captures** (builds/trailer/wash/: `sheet_hover_w_earth|w_grass|w_river|w_earth_chase|w_river_chase.png` (3 / 8 / 15 m,
off | on), `sheet_noe.png` (cockpit and chase at ~700 km/h, off | on), `strip_noe_w_noe|w_noe_chase.png` (four
consecutive 60 fps frames), `before/` (the code before this change, same scenes)). Tools: tools/style/wash_shots.sh
(grabs), wash_sheets.py (sheets), wash_bench.sh, wash_scenes.json; `--washlog` (WASH lines: machines, the player's wash
and height, the rush, the CPU); `--gwash=off`; MissionStyle bench / grab configs `gwash_on|gwash_off`,
`speedfx_off|subtle|strong`. Debug scene **hover_low** (WORLD / TERRAIN): hovering over the Kitayama river, 3 / 8 / 15 m.

**Left / ideas**: heat shimmer (needs the screen texture: a copy per view; not worth it yet); the downwash ignores
buildings and trees (it's drawn on the ground only); the wash's sheet is drawn on the terrain's true height, so over the
paddy terraces' 1.6 m steps it can float or tuck a little at the step (the pull toward the camera hides most of it).

### 7b. COCKPIT MOTION: A / D easing and the NOE lean (2026-10-13)

The Developer: "When A and D keying, the mech movement is fine but the player's view is jerked left and right a bit,
can that be dampened without actually changing the mech's movement" and "Can the mech's orientation from NOE to a more
upright/jump mode be reflected in the cockpit slightly, i.e. there is a slight tilt forward (to NOE)".

- **The jerk**: the pilot's head (Cockpit.update) rolled with the machine's sideways acceleration with no smoothing
  and a 0.12 rad clamp: a hover strafe (55 m/s^2) snapped the view 6.9 degrees over in one frame and back on release
  (`--camlog`: CAMLOG lines, the head's pose a frame). Now (COCKPIT MOTION SUBTLE, the default) the sideways part of the
  acceleration the head reacts to (roll, the head spring, the g-load offset) goes through a critically damped spring
  (11 rad/s: most of a step in ~0.15-0.2 s) and is softened (x0.55, roll at most ~3 degrees); NOE side kicks slam the head
  0.04 m instead of 0.07. FULL keeps the original. Only the head: PilotMech (movement, heading, aim, guns) is untouched,
  and the reticle is projected through the head's camera (Hud._reticle), so it stays on the guns' real aim.
  The chase view had no such jerk (it rides the machine rigidly; it now banks with it under SPEED FX).
- **The lean**: in NOE the head pitches forward 3 degrees (FULL: 5), eased with the machine's own stance (PilotMech.stance,
  ~0.4 s on the mode change), back upright in jump mode, hovering and on the legs. The model's NOE pose leans the body
  40-50 degrees (POSE_GLIDE / POSE_DIVE hips); the head sensor stays near level, so this is a token of it. It's the
  head's pitch, so the reticle sits that much higher on the screen and stays true. The mode switch already has its own
  cockpit gesture (CockpitDress's NOE toggle flips), so no new one.
- **Setting**: COCKPIT MOTION (display page, `Game.GFX "cmotion"`): SUBTLE (default) / FULL; `--cockpit-motion=`.
- **Captures** (builds/trailer/wash/): `plot_cockpit_ad_roll.png` (the view's roll through four A / D taps, FULL vs
  SUBTLE), `strip_cockpit_ad.png` (frames through the taps, FULL above, SUBTLE below), `strip_cockpit_mode.png` (NOE to
  jump at 3 s, back to NOE at 6 s). Scenes c_strafe / c_mode in tools/style/wash_scenes.json; a debug-scene trigger
  `auto` sets the player's autopilot keys (A / D, NOE on / off).

## 8. BETA CLARITY (2026-11-11, trial)

The Developer: "the sand, air and BETA all sit in similar brightness, so the living BETA don't separate or feel
grounded"; keep the bleak overcast mood. Cheap changes only, all behind one QUALITY knob, **BETA CLARITY**
(`Game.GFX "clarity"`, ON in LOW / RETRO / SHARP / NATIVE, OFF in POTATO; `--gfx=clarity:off|on` for an A/B).
The code: `scripts/clarity.gd` (the switch, the global `clarity`), each change in its own shared system:
- **Darker living BETA**: `swarm.gdshader` (albedo x0.82 on the living, the far herd's dust tint 0.6 -> 0.35) and
  `fort.gdshader` (x0.6, its pale rim and sky specular cut).
- **A low side sun behind the cloud**: overcast / rain / storm only, `Weather._clarity` turns the sun's direction to
  32 degrees up from the west-south-west (was ~70). Its strength and colour stay the sky's; the terrain keeps its own
  light (the ground's brightness is unchanged); no shadow maps (SHADOWS is untouched).
- **Thinner near haze**: the height fog's density halved (the veil over the near ground); the distance fog, which
  makes the haze on the wall and the mountains, is unchanged.
- **Contact blobs under the big BETA**: `BetaShadows` (the existing MultiMesh) draws the Grapplers' and Destroyers'
  blobs 1.2x wider and darker with a fuller middle, and one under each Fort-class. The small swarm's are as before.
- **Cloud shadows**: under a grey deck the existing cloud shadow (`cloud_shade`, one texture sample already in the
  terrain) covered nearly all the land evenly; now ~1.5 km patches over about half the ground (SKY / WEATHER FX
  MEDIUM or HIGH only, as before). No extra shader work.
- **Wet sand**: `beach_ground.gdshaderinc` darkens and smooths the sand toward the waterline (its grain and wind
  ripples fade out) with very faint swash ripples up close. Only where the beach paint says wet.
- Cost (the clarity camera, `--prof`, 1280x720 window, RTX 4090): world-view GPU 0.95 -> 0.99 ms at SHARP,
  0.69 -> 0.71 ms at LOW; the frame rate's differences were within run-to-run noise.
- **TONEMAP (TRIAL)** (display knob `tonetrial`, default OFF): AgX instead of filmic, cooler shadows, warmer
  highlights. Judged not better (flatter, near-identical); left OFF.
- Scenes: `seawall_clarity` (hovering 50 m over the beach facing the wall, big BETA held 100-260 m ahead, corpses)
  and `seawall_clarity_sea` (the same, facing the sea). Shots: `docs/shots/clarity_trial/` (before_*, after_*, sbs_*).

## 9. LIGHT SHAFTS (2026-11-11, trial)

The Developer: "what about lighting like godrays or something", then "yes trial it with before after shots". Not
volumetric fog (too heavy, short range) and not screen-space god rays (the sun is hidden under the deck): a few fake,
art-directed beams falling through breaks in a grey deck. QUALITY knob **LIGHT SHAFTS** (`Game.GFX "shafts"`, ON in
RETRO / SHARP / NATIVE, OFF in POTATO / LOW; `--gfx=shafts:off|on` for an A/B). Overcast / storm skies only (storm
x0.7, rain halves them); none under clear, dust or dusk skies.
- **Code**: `scripts/light_shafts.gd` (one `MultiMeshInstance3D`, 6 slots: one draw call, no shadows, no per-frame
  allocation), owned by `Weather` (`Weather._shafts` after every sky / tier / setting change, `Weather.follow` each
  frame); `shaders/light_shaft.gdshader`.
- **Shape**: each beam an open 16-sided cylinder 220-520 m across, slanted along the sun's direction (BETA CLARITY's
  low side sun when on) from its foot to the deck at 1.6 km, a little wider at the top. Unshaded, additive, no
  depth write, no fog. Soft sides from the true (sheared) surface normal against the view (both faces drawn: a soft
  volume, no flat card edges); fades in over its foot and out toward the deck; soft-particle blend where it meets
  the ground (the depth texture); streaks and dust from the existing global `cloud_tex`; a slow breathing.
- **Close fade**: per pixel within ~420 m of the camera, and the whole beam when the camera is within ~400 m of its
  axis: flying through one shows nothing.
- **Where**: procedural from the cloud deck. The deck's frame (world + the wind's drift, the cloud shadows' frame)
  is cut into 1.8 km cells; a seeded 30% hold a break. Every 0.5 s the best 6 within 7.5 km of the viewer are shown
  (lit ground under the break, per `Weather.cloud_shade_at`, scores higher; ahead of the camera and 0.4-7 km away
  better; ones already up kept); joining / leaving beams fade over 4 s. They drift with the clouds (the shader
  subtracts `cloud_drift`). Data: the weather spec's `"shafts"` (strength, 0 none) and `"shafts_at"` ([[x, z]]:
  a map's own beams, always shown in range). `--shaftlog`: SHAFTS lines. Each beam its own strength (0.35-1x) and
  broken up along its length, so never an even row of searchlights.
- Cost (`--prof --shafts-ab`: the beams on and off in turns of 20 frames, the world view's GPU time averaged for
  each; SHARP, 1280x720 window, RTX 4090, ~530 frames each): facing the wall 5.31 off / 5.17 on, facing the sea
  4.55 / 4.62 ms: within noise (under 0.1 ms). One draw call.
- Scenes: `seawall_clarity` / `seawall_clarity_sea` (BETA CLARITY's), `seawall_shafts_fly` (NOE through a beam
  placed by `shafts_at`). Shots: `docs/shots/light_shafts/` (before_*, after_*, sbs_*: cockpit with and without the
  HUD, chase, each scene; sun: a held camera toward the sun; clip_fly_through.mp4). The vertical bands in the
  fly-through are the existing speed effect, not the beams (fly_bands_not_shafts.png: the same frame, shafts off).
- GPT (2 rounds): round 1 "too conspicuous, searchlights" -> fewer, varied, broken up, 20% fainter; round 2
  7/10, no clipping, the brightest beam still a little tubular (a further 20-30% on the strongest is the next tweak).
- **Round 2** (the Developer: "keep going"; round 1 too faint to read as god rays, one pinched to an X seen end-on):
  ~2x stronger on screen; broad diffuse curtains (radius 380-820 m, the top 1.45x the foot, a gentle side fall-off,
  streaks with less contrast), brightest toward the deck with a long fade to the ground; 8 slots, 2 km cells, 40%
  breaks, ahead of the camera favoured more; a beam seen within ~20-40 degrees of its own axis fades out (no X, no
  point at the sea's horizon) and such beams score low in the pick. Cost (`--shafts-ab`, SHARP): 3.20 -> 3.31 ms
  facing the wall, 2.74 -> 2.86 ms facing the sea (~0.11 ms: the bigger beams' overdraw). GPT 8/10: reads as broad
  god rays, no X, hard edges, banding or terrain bleed; the brightest part hugs the deck and the sea view is near
  over-bright there (next tweak: a little more down the beam, a little less at the top).
- **Round 3** (the Developer: "do your suggestions"): each beam brightest in its lower middle (light landing on the
  beach and the sea), a gentle trace under the deck, still soft at the foot; far off, the foot dimmed (no spotlight
  rising out of the horizon); end-on fade from ~60 degrees off the axis; at most 4 beams ahead of the camera
  (`MAX_AHEAD`), 35% breaks, 0.5 strength; the per-beam camera fade only inside the beam (`r * 0.3 .. + 500 m`),
  the per-pixel close fade as before. `seawall_shafts_fly` now flies out to sea toward a beam 2 km off; test arg
  `--shafts-at=x,z[;x,z]`. The lit patch on the ground under a foot was skipped (a terrain-shader change). Cost
  (`--shafts-ab`, SHARP): +0.08 ms facing the wall, +0.20 ms facing the sea (4.50 -> 4.70: the big beams' overdraw).
  GPT 8/10: reads as light coming down to the sea and beach, no painted-streak look, no X, edges, banding or bleed;
  the sea view still leans toward one broad sheet with 2-3 beams separating (next: deeper gaps between them).
- **Round 4** (the Developer: "one more pass then put in play"): higher-contrast streaks (wider spacing, darker gaps)
  and narrower beams (radius 300-680 m) so the sea side reads as separate rays, also close up; the end-on fade
  loosened (0.6-0.9 of the view-to-axis cosine) so the sun view keeps a couple of soft beams. GPT 9/10: separate
  rays, no X, edges, banding or glare. Cost (`--shafts-ab`, SHARP): -0.33 ms wall (noise), +0.04 ms sea.

## 10. MATERIAL DETAIL (2026-11-11)

The Developer, of the "modern graphics leap" list (keeping the PS2-era direction and weak-PC support): "push those 3";
this is (1), material detail: the TSFs' armour and the big BETA answer the light like a newer game, grim used kit, not
shiny plastic. One shared system, no per-model authoring, behind MODEL DETAIL (`Game.GFX "models"`, key `"mat"`):
**STANDARD / FAR / FARTHEST on, SHORTEST / SHORT off** (the old look exactly, no samples taken). `--mat-detail=off|on`
overrides (A/B shots, also in the Grey Room); `--mat-ab` with `--prof` times it (main.gd's A/B, the global `mat_detail`).
- **Code**: `shaders/material_detail.gdshaderinc` (the globals `mat_detail`, `mat_detail_hard`, `mat_detail_organic`;
  a tangent frame from screen derivatives, so no mesh needs tangents; a bump off the screen for smooth heights; a sky
  term for the bent normal so the relief still reads under a grey sky's flat ambient), `scripts/material_detail.gd`
  (the switch), tiles from `tools/material_detail_tex.py` (procedural, seamless, 512 px: `assets/tsf/mat_detail_hard.png`
  RG normal, B roughness, A grime; `assets/beta/mat_detail_organic.png` RG normal, B wetness, A height).
- **TSF armour, round 1** (superseded by round 2 below) (`mech.gdshader`, the per-pixel twin only: MechModel.pp_material near the camera; the vertex-lit
  armour is untouched): the bake's own shape first (its occlusion sunk ~3 cm, its plate edges rounded ~3.5 cm, read a
  mip up: the edges catch the light as a bevel), then the hard tile on the face frame (UV2, metres): a broad sample
  (~6 m, rotated, a mip up) for oil-canning and soft dents, a fine one (1.6 m) for scratches, pits and grain. No panel
  lines (the F-4 stays borderless). Roughness: worn edges smoother, recesses and pits rougher, never under 0.3 (no
  mirror glints off the F-4's gloss). Grime in the tile's pits. Whole to 35 m, gone by 80 m.
- **TSF round 2** (the Developer on round 1: "not a fan of the F4 crumpled, but the beta look much better"; then "the
  texture barely shows on the F4, can we get a shinier metal one for the white bits?"): no tile in the TSF normal at all
  (no dents, warping or scratches); the bake's recess / edge bevel kept, restrained (0.3x on a glossy finish so its
  highlight doesn't sparkle on the bevels), none on bare metal; roughness by the bake plus a faint broad patch, grime in
  the recesses. PAINTED METAL: a glossy machine's (`gloss`: the F-4 only; the J-16 / F-16 have none) light unsaturated
  plain paint (its white, whatever the livery; not the red, the dark composite or the frame) at roughness 0.4 (rougher
  in the recesses), specular 0.68, metallic 0.16, the diffuse lifted 14% back, the worn bake edges a touch brighter: a
  smooth highlight sweeps across the flat plates and the grey sky shows in them. Per-pixel twin only, MODEL DETAIL
  STANDARD up.
- **Lamps, glass** (the Developer: "the LED panelling texture sucks, can you do a better glassy type one"): mech.gdshader's
  lit parts (every armour-shader machine, any setting) drop the LED dot grid for a lamp under a smooth glass cover: the
  light brightest and whiter in the middle, soft falloff to a darker bezel (the bake's occlusion / edges, or a box lamp's
  face edges), a faint reflector ribbing faded by pixel size, the glass dark and smooth (roughness 0.1, specular 0.6:
  the sun and the sky reflect on it) plus the cool grazing sheen; the lights colour and brightness as before. And the
  F-4's glossy facets that mirror the bright sky (its head's top under overcast blew out to chrome) a touch rougher and
  less specular (MODEL DETAIL STANDARD up). Shots: `sbs_f4_lamps_*`.
- **Swarm BETA** (`swarm.gdshader`, the new look): the organic tile (pebbled hide, raised veins, folds, pores) on the
  detail frame (the rest pose's object space), a fine and a broad rotated sample; the bent normal drives the faked wet
  sheen and rim, and (vertex lighting) its own sun and sky terms shade the colour; creases darker and wetter, tops drier;
  a subsurface glow round the flesh's silhouette. Chitin and the ridged shell flatter, eyes and teeth none. Whole to
  9 x detail_m, gone by 18 x (the Destroyer ~108 m, the Grappler ~90 m): the far herds take no samples.
- **Fort-class** (`fort.gdshader`, per-pixel lit): the organic tile on its VAT rest frame (the first frame of the first
  cycle), 1.6 m and 6 m: the real light slides over the hide's relief, creases darker and less rough, a red glow round
  the silhouette. Whole to 120 m, gone by 260.
- **Cost** (`--prof --mat-ab`: on and off in turns of 20 frames over the same 30 s, the world view's GPU time averaged
  for each; 1280x720 window, RTX 4090, other helpers running): seawall_clarity at SHARP, cockpit 1.078 -> 1.085 ms,
  chase 1.128 -> 1.134, close on a Destroyer 1.022 -> 1.029 (+0.006 ms each); LOW ships it off (no samples; forced on
  there it measured -0.001, noise). Two 512 px RGBA8 tiles (~2.7 MB with mips).
- **Shots**: `docs/shots/material_detail/` (sbs_*: before left, after right, same camera and moment): the F-4 and the
  k89 front / side / rear / close / 2x crop in the Grey Room's light and under `--grlight=overcast` (the sortie sky
  with BETA CLARITY's low sun; Grey Room `--grbare --gr=unarmed`); the Destroyer, Grappler and Fort-class close and
  mid, and the cockpit and chase frames, in `seawall_clarity` (`--scene-cam`, `--quit=4`, `--nohud`).
- GPT: TSF round 1 "broad oil-canning too strong, a few sharp glints" -> the broad sample halved, the bevel and the
  specular trimmed; BETA "Fort-class detail a little grainy, dry rather than wet" -> its fine relief cut (still the
  broad veins' read; next tweak if wanted: less of the broad cell network on the Fort).

## 11. IMAGE QUALITY: anti-aliasing and upscaling (2026-11-11, the Developer: "a clean image")

Trial of Godot 4.7's options on the world view (`world_vp`, a SubViewport; the cockpit and its screens are the root
viewport). Settings data in `Game.GFX` "res" / "aa", applied in `main.gd _apply_quality` (one place: a choice's
`fsr` / `s3d` / `sharpen`, `taa`, `ssaa`, `ck_msaa` keys). Shots and a motion clip: `docs/shots/image_quality/`.

- **New choices.** ANTI-ALIASING: SMAA, MSAA 2X + SMAA, TAA. RENDER RESOLUTION: FSR 1 (2/3, sharpened), FSR 2 QUALITY
  (2/3). With FSR 2 the world view's MSAA / TAA / SMAA stand aside (it is its own temporal AA). With TAA / SMAA / FSR 2
  the cockpit keeps MSAA 2x (`ck_msaa`).
- **Presets.** SHARP (the default): MSAA 2X -> **MSAA 2X + SMAA**: SMAA catches what MSAA misses (beaded power lines,
  thin rails, the TSF's antennae), no temporal artefacts, cost within noise (+0.0-0.06 ms). POTATO, LOW, RETRO
  (hard pixels) and NATIVE (MSAA 4x) unchanged. No preset uses TAA or FSR.
- **TAA rejected as a default:** soft, and the BETA ghost and smear badly in motion (noe_beta_ghosting_modes.png, the
  clip): the swarm's legs are animated in the vertex shader, which Godot's motion vectors can't see, so the history
  is reprojected wrong. Fixing it would mean motion vectors for shader-animated multimeshes (not available in Godot).
- **FSR 2 is no FPS win in this game.** GPU world-view ms on the dev PC (seawall_clarity hover, NOE herd pass;
  --world-res to emulate bigger screens): 1080p NATIVE MSAA 2x 1.48, FSR 2 QUALITY 1.44, SHARP 2/3 1.09, RETRO 0.95;
  1440p NATIVE MSAA 2x 1.21, FSR 2 QUALITY 1.34, FSR 2 at 1/2 1.16, FSR 1 0.90, SHARP 2/3 + SMAA 0.84. The PS2-era
  shading is cheap per pixel, so FSR 2's own pass costs about what the lower resolution saves (scaled to the laptop's
  costs in auto_config_logic it is a net loss at 1080p). It also grains the BETA in motion and breaks far wires
  into dashes. Kept as a menu choice only. Weak PCs stay on the pixel modes (RETRO / LOW / POTATO), which are the
  real saving. FSR 1 costs SHARP's and is crisper but harder-edged (over-sharpened jaggies).
- **Mip bias:** left at Godot's defaults (it adds log2(scale) itself under FSR); nothing seen that needed more.
- **Not judged:** Movie Maker's fixed 30 fps captures (no real frame-time variation); timings are from one fast GPU
  with other helpers' Godot runs sharing it; no 1080p+ window (the capture window stays 1280x720).
