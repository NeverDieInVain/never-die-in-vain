# ASAGIRI BASIN: the new campaign map (plan for review)

**Status (2026-10-19, evening):** the Developer picked **Option A** ("build it with your best judgement"). It
is now a finished campaign zone, `asagiri`; see **The build** just below. The rest of this document is the
original plan, kept for the reasoning. Kitayama and coast are untouched: every addition is opt-in, and coast
re-bakes byte for byte.

## The build (Option A, 2026-10-19)

**Terrain**
- Version 1 is built by the zone builder.
- The version 2 relief overlay follows docs/terrain_versions.md "Asagiri": satoyama hills, erosion gullies,
  streams, the micro-relief, and the battle-broken band along the line.
- The Yuru-gawa has 6 m levees through the basin (none in the gorge). The Hino-gawa and Nishi-gawa have
  3.5-4 m levees.
- The knolls are rounded domes. The three river terraces have ragged, wooded edges (the builder's `wobble` and
  `wild`).
- The Hozumi gorge and the Ono pass are valleys cut through the range.

**The developed look** (all existing kits)
- Asagiri's core: 560 buildings, a block of flats on almost half the blocks, 13-22 m tall (4-6 storeys), few
  open lots.
- **Asagiri Works**: a new `works` town style of long works sheds and warehouses.
- **The freight yard**: works sheds along the rail line, south of the landmarks' station at Asagiri.
- **Four depots**: the army supply depot, the ammunition dump and the fuel depot are small works yards; the
  freight yard is the fourth.
- Sonohara is denser, with 10 villages and 55 farmsteads.
- **The expressway is paved**: a new `paved` road option draws it as asphalt with lane lines in both terrain
  shaders, and the grass and clutter are kept off it.
- The rail line runs 18.5 km with 17 level crossings. There are 12 bridges, the gorge viaduct, 29 pylons and
  6 shrines, all from the landmarks' rules.

**Military**
- The **Asagiri Line** (scripts/defences.gd) is a zone `defences` block that main.gd builds whenever the mission
  brings no line of its own. It has:
  - 6.5 km of trenches, 2 rows deep, from Kameyama to Kawai;
  - 14 HMGs, 6 autocannon, 3 heavy guns, 6 mortars, 2 rocket launchers, 6 bunkers and 3 pillboxes;
  - strongpoints on the Hachiman, Kameyama, Kawai and Shiroyama knolls;
  - heavy and mortar batteries on the reverse slopes, rockets west of the town and a heavy battery on the
    Minamidai terrace;
  - a skeleton garrison.
- The airfield on the southern terrace uses the base kit: hangars, gantries, the tower, fuel, barracks and the
  launch pad.
- **Sortie support:** the FARP, the Higashi and Hozumi posts, and the sortie role table
  `data/sorties/zones/asagiri.json`:
  - three starts: the airfield, FARP MIZUHO and HOZUMI POST;
  - the RTB routes, THE ASAGIRI LINE, the exit, the batteries and the labels.
  - A LASERJAGD roll on asagiri compiles and flies.

**Performance**
- New per-zone knobs: `cover.farm_items` (0.2) and `cover.ground_detail` (0.35).
- Headless load, empty field: asagiri 11.4 s against kitayama 9.0 s. The difference is the Asagiri Line's
  2.2 s; kitayama's empty field builds no line. Without it, asagiri is about 9.2 s.
- Ground detail and farm fields: 3.6 s against 3.3 s.
- Windowed fly-through, 1600x900, uncapped, 115 s NOE at 30 m, the same chase camera on both:

| | fps mean | median frame | 1% low | draws | prims |
|---|---|---|---|---|---|
| kitayama | 484 | 1.94 ms | 225 | 160-230 | 0.6-1.0 M |
| asagiri | 476 | 1.90 ms | 117* | 160-280 | 0.6-1.4 M |

- \*Asagiri's 7 frames over 25 ms were the 6 screenshot saves (~300 ms each) plus one at the start. Kitayama's
  run took no shots.
- The median frame time is at Kitayama's or below.
- The line's defences tick costs about 1-2 ms a physics tick, the same as any mission's line.

**SEARCH AND DESTROY** (merged from master, docs/sortie_modules.md's spec)
- The `"snd"` block is in `data/sorties/zones/asagiri.json`, written by `tools/sortie/gen_snd.py`'s ZONES:
  - **3 breaches:** the Kameyama gap, the Yuru-gawa bridges, Kawai.
  - **10 targets:** Kawakita, Asagiri, Nishidai, Mizuho, the national road, the west road, the gorge road,
    the Oka and Kawai batteries, FARP Mizuho.
  - **The convoy road:** the national road through Asagiri, 6.6 km.
  - **5 sectors** and **2 cut-offs**.
- The plan's provisional S&D waypoints in the zone JSON are gone; the role table is the only source now.
- The template rolls `{"kitayama": 1, "coast": 1, "asagiri": 3}`, so this map comes up most. The board's MAP
  picker lists Asagiri.
- **Checks:**
  - `--sortie-validate`: PASS, 0 bad on every tier.
  - `--hunt-idle --hunt-speed=3`: every group REACHED its targets (Asagiri, Kawakita, the national road).
  - The QA jobs `sd_asagiri_C/B/A/S/real` all pass.
  - Six extra headless flights (seeds 501/502 on B, A and S) all ended with 0 groups loose and 0 script errors.

**Polish round (2026-10-19, after the Developer's look at the shots)**
- **The town:**
  - Asagiri, Kawakita and Sonohara are "dressed" towns.
    - The lots are painted as lawns, hedged gardens and grey car parks (Terrain's `town_map`) instead of
      orange packed earth.
    - There are fewer blocks of flats and more houses under dark kawara or blue-grey roofs.
    - There are about 740 cosmetic trees: zelkovas along the national road, garden trees, pocket parks.
    - The streets run only as far out as the town is built.
  - An old quarter of curved lanes and wooden houses sits by the station.
  - A temple stands in a cedar grove.
- **The range:** terrain version 3 (`tools/gen_asagiri_v3.gd`) steepens the Higashiyama. The foot and lower
  slopes now rise about twice as steeply, the crests stay at 881 m, and the gorge walls stand about 200 m.
- **"The pale lake" north of the line** was a screenshot artefact. The first shots' player stood at the
  airfield, and the terrain is drawn about 12.7 km round the player, so the scenic cameras far to the north saw
  past the drawn ground into the horizon's mist. In play the camera is the player's, so it never happens.
  - The new shots start the player in Asagiri town. From there the line reads: the churned band, the trench
    rows, the wire.
  - No front-ground shader change was needed, so Kitayama and the coast are untouched.
- **New shots:** `deliverables/new_map/ingame_v2/` (full size, plus `*_before_after.jpg` pairs). There is also a
  7th view of the old quarter and the street trees.

**In-engine shots:** `asagiri/ingame_1..6_*.jpg` (full size in `deliverables/new_map/ingame/`): the town, the
basin from NOE, the line, the airfield, the range and gorge, and the expressway to the Ono pass. They were taken
with the new `--zonecams=` test flag.

The no-man's-land band north of the line reads very pale and wet from low angles: the flat basin's crater pools
reflect the sky. That is THE FRONT's existing look on flat paddy ground, not something new in this zone.

**Where it sits.** This map comes after the Kitayama valley, now that the Minamida Line has fallen. It is the
developed approach to Kyoto, and a prelude to the Kyoto city map. 1998: western Japan is collapsing and Kyoto
still stands. The BETA come in over the **north edge**, out of the Kitayama valley. Kyoto lies **east and
south-east**, beyond the range. The feel draws on the Tamba/Kameoka basin and the Hozu gorge into Kyoto, but
every name is fictional.

**The first mission here is SEARCH AND DESTROY** (the Developer, 2026-10-19). The front line has been
penetrated, and BETA groups are leaking inland through the farmland and villages toward the towns, the
evacuation roads and the depots. All three options mark the breaches, the leak paths, what is at risk and the
search sectors. Option A carries them as real zone points (below).

## The pictures

| file | what |
|---|---|
| `asagiri/option_a_asagiri_plan.jpg` | **Option A (recommended): Asagiri Basin**, the prototype's real baked ground |
| `asagiri/option_b_mitsukawa_plan.jpg` | Option B: Mitsukawa Plain (three rivers) |
| `asagiri/option_c_hinose_plan.jpg` | Option C: Hinose Terraces (stepped basin) |
| `asagiri/asagiri_view_1..4_*.jpg` | Option A from a pilot's height (the preview renderer; not the game's look) |
| `asagiri/gpt_concept_sketch.jpg` | GPT's staff-map sketch of the east-range basin (the brief for Option A) |

Full-size PNGs are in `deliverables/new_map/`. Each plan is a hillshade of the zone's **baked** heights
(2.5x exaggerated, so that the 15-25 m terrace scarps show), tinted by the zone map (paddies, forest, water,
towns). It carries the roads, the rail line, the rivers, the airfield, a scale bar and a world-km grid
(x east, z south, north up).

## Constraints from the pipeline

- **Size: 32 x 32 km, fixed.** `Terrain`, `zone_builder` and `gen_zone` all hard-code N = 1025 and
  SIZE = 32000 (31.25 m cells). The map is the same size as Kitayama and coast. Making it bigger would mean
  changing the engine, and the open question is filling 32 km anyway.
- **The main road runs north-south** (`road_x(z)`), and **the rail line follows it** (landmarks.gd:
  140-440 m to one side, from the home end up to 900 m behind the front). Other roads go any way:
  `road` features are embankments on a smoothed profile, so the expressway is one 13 m wide.
- **No spline meshes for levees or embankments.** Everything is heightmap plus props. A 5-8 m levee would be a
  ~90 m berm that still wouldn't hide an 18 m TSF. So the cover comes from the terrain: knolls, terrace
  scarps, the range, the town blocks (4-6 storey flats near the cores) and the woods.
- **The Laser-class line of sight reads the heightmap alone** (laser_net.gd). Trees and buildings never hide a
  pilot from a laser, only the ground does. That makes knolls, scarps and the range the real NOE cover, and
  the towns cover for the eye and the guns only.

## The GPT consult (main room, 2026-10-19)

GPT gave four concepts: (1) a basin with a mountain block to the north and a gorge exit east, (2) a
three-river plain, (3) a terraced basin with a Kyoto saddle, (4) a Shiga-style alluvial fan with a south
saddle. It also gave a long list of realism tips.

**Taken:**
- The basin plus gorge geography (Concept 1).
- Concept 3's terrace scarps, as *broken, staggered* segments, never one wall.
- Six isolated knolls placed as cover chains, with 0.8-1.5 km exposed crossings between them.
- Linear, fragmented towns: a core plus satellite districts along the roads, with paddies between.
- The industrial district at the rail/bypass junction.
- The rail line straighter than the roads.
- One interchange only.
- Evacuation jams at the bottlenecks (bridges, interchange, gorge mouth, pass), not on every road.
- The defence line anchored on knolls, rivers and the range, not ruler-straight.
- Selective forests for performance.
- Give every 8 x 8 km quadrant a job.

**Rejected or pushed back:**
- **The northern mountain block of Concept 1.** The BETA come from the north, so a northern range would make
  the entry a corridor again (Kitayama's problem). The range goes **east**, between the basin and Kyoto, as
  at the real Kameoka.
- **Spline-mesh levees and embankments.** Not in our pipeline (see above); terrain cover instead.
- **A 4 x 5 km town at 25-40 % built.** Too many breakable buildings. The big town is a ~1.6 km core plus
  three districts (~800 buildings).
- **Concept 2 as the pick.** It is kept as Option B for comparison, but GPT itself flagged it as binary for
  NOE.
- **Concept 4.** A south saddle with Kyoto "east" muddles the strategic arrows. Not drawn.
- **Names on GPT's sketch.** "Ishida" is Kitayama's, and "Sendai" is a real city. Our names are our own.

## Option A (recommended): ASAGIRI BASIN

![Option A](asagiri/option_a_asagiri_plan.jpg)

*Asagiri* (morning mist) is a nod to the Kameoka basin's famous fogs.

**The ground**
- **Basin floor.** A broad farmed basin floor (55-65 m) fills the west and centre: about 70 % of the map.
- **The Higashiyama range** (up to 880 m, forested) fills the east third.
  - The **Hozumi gorge** cuts east through it to Kyoto: the river, the gorge road and a rail/road viaduct.
  - The expressway climbs out over the **Ono pass** in the south-east corner.
- **Six wooded knolls**, 45-75 m over the floor: Tsukayama, Kameyama, Atago-zuka, Shiroyama, Hachiman and Oka.
- **Three ragged river terraces**, with 15-25 m wooded scarps:
  - **Minamidai** (south), with the airfield on it;
  - the west terrace;
  - the Hino terrace (north-east).
- **Low wooded hills** in the south-west and along the south edge.

**The towns** (15 settlements, ~1,500 buildings in them)
- **ASAGIRI** (the big town, ~30k people before the war): an old core of 470 buildings around the station on
  the national road and the rail line, plus three districts:
  - **Kawakita** north of the river;
  - **Asagiri Works**, the industrial district by the gorge road;
  - **Nishidai**, the new suburb by the expressway interchange.
- **SONOHARA** (a market town of ~180 buildings) at the north entrance, on the river, the national road and
  the rail line.
- **Ten villages**: Hino, Mori, Takase, Sakuragi, Nagao, Kawai, Mizuho, Aoba, Toge and Kuze.
- **55 farmsteads.**

**Roads, rail and rivers**
- **The national road** runs north-south through Sonohara and Asagiri, with the **rail line** beside it:
  19.1 km of track, a station at Asagiri and 17 level crossings.
- **The expressway** runs diagonally from the north-west corner, bypasses Asagiri to the west (the
  interchange at Nishidai) and climbs the Ono pass.
- **Prefectural and local roads (13)**: the west road, the range-foot road, the gorge road, the airfield
  road, the posts' tracks and the village roads.
- **Rivers:**
  - the **Yuru-gawa** (60 m wide) in from the north, meandering south and turning east into the gorge;
  - the Hino-gawa off the range;
  - the Nishi-gawa from the west;
  - the Minami-gawa off the terrace.
  - 12 bridges, placed by the landmarks' rules.

**Military**
- The **Asagiri Line**, an east-west line through the middle of the basin, anchored on the Hachiman and
  Kameyama knolls, the Yuru-gawa bridges, Kawai, Shiroyama and the Higashiyama spur.
- The **airfield** on the Minamidai terrace, behind the south-west hills.
- A **FARP** west of Asagiri.
- Two **range posts**: Higashi, overlooking the line, and Hozumi, over the gorge.
- **Artillery** on the reverse slopes of the terrace and the range foot.

**Why it fights well**
- **The whole map is usable.** Open, developed ground runs from the north edge to the terrace and from the
  west edge to the range foot. Even the range has jobs: the posts, flank raids up its valleys, and the gorge
  and the pass.
- **Three NOE routes north from the line** (teal on the plan). Each is a chain of cover with exposed
  crossings between the links:
  - **A:** the west terrace, Tsukayama and Nishi-mori;
  - **B:** the Yuru-gawa banks, the rail embankment and Sonohara;
  - **C:** under Shiroyama, the Hino terrace and Atago-zuka.
- **Laser-class sightlines.** The open paddy between the knolls gives 1-2 km crossings under them. A
  Laser-class on Atago-zuka sees most of the centre of the basin (view 4 shows what the knolls hide). Flat
  open ground is deadly, and the cover is in islands.
- **Every quadrant has a job**: eleven sortie areas, listed on the plan.

**SEARCH AND DESTROY on Option A** (orange and purple on the plan; real points in `data/zones/asagiri.json`)
- **The breaches:**
  - `breach_1` is the west gap: the open west terrace between the Hachiman and Kameyama knolls, the line's
    weakest stretch (flat, no river);
  - `breach_2` is the east gap at Kawai, where the Hino-gawa crosses the line.
  - The leakers mass behind them at `beta_3` and `beta_4`.
- **The leak routes** (`leak_<route>_<n>`):
  - **W:** down the Nishi-gawa past Nagao, to Mizuho and the Mizuho ammunition dump;
  - **C:** through the paddies under Oka, to Nishidai, the jammed interchange and the Nishidai army supply
    depot;
  - **E:** down the Hino-gawa, to the Asagiri Works and the freight yard where the last trains load;
  - **K:** along the range foot, to Kuze, the Kuze fuel depot and the gorge road's queue.
- **At risk:**
  - 8 towns (`at_risk` on the town features): Asagiri, Kawakita, the Works, Nishidai, Nagao, Mizuho, Kuze
    and Aoba.
  - 4 depots (`depot_1..4`), each a levelled, settled yard.
  - 4 evacuation roads (`evac_road_1..4`, with their polylines): the national road south, the expressway to
    the Ono pass, the gorge road and the west road.
- **Search sectors** (`search_1..7`, centre and `r`). They cover everything south of the line: the west
  fields, Oka/Kawakita, the town, the range foot, the terrace, the south-west hills with the airfield, and the
  Ono pass.
- **The hunting.**
  - Villages to sweep on every leak route.
  - Knolls, scarps, the rail embankment and the woods to move under.
  - Long sightlines over the paddies, where a Laser-class group that got through is deadly.
  - The leakers head for things the player cares about: people on the roads, the trains and the depots.
- **These names are PROVISIONAL.** Another helper is writing the zone-agnostic sortie's role table into
  `docs/sortie_modules.md`. When it lands, rename these points to its roles: a data-only change, no re-bake.
  The zone-level note is the JSON's `search_and_destroy` key.

**The views** (`asagiri/asagiri_view_*.jpg`, from tools/map_views.py: a numpy heightfield renderer, woods
as a canopy bump, towns as block bumps; *not* the game's look):
1. NOE (22 m) at the Yuru-gawa bridges, looking north: the open basin and the knolls standing out of it.
2. From Kameyama's top, looking east across the basin to the range and the gap of the gorge.
3. From the expressway west of Asagiri over the terrace to the Ono pass.
4. A Laser-class's-eye view from the north edge: which ground the knolls and scarps shadow.

## Option B: MITSUKAWA PLAIN (three rivers)

![Option B](asagiri/option_b_mitsukawa_plan.jpg)

- **Layout.** The Nishiyama range runs along the west edge, with two passes (the second BETA entry). The rest
  is a flat plain (35-45 m) with three rivers meeting at **Mihara** (~710 buildings across three districts:
  the confluence, the station ward and the interchange works). Kamigori is a second town in the south-west.
  The expressway runs from the north-west across the plain to the east edge (Kyoto), and the Okawa runs out
  south-east.
- **The line** follows the Nishi-gawa to the confluence, then the expressway embankment east.
- **S&D.** Breaches at the Nishi-gawa crossing and the interchange. Leaks across the open plain to Kamigori,
  Mihara's freight yard, Kawamata and the airfield's fuel depot. Five search sectors.
- **For:** the most developed and the most frightening Laser-class map. It suits big lowland battles and
  long-range suppression.
- **Against:**
  - Only three knolls: the plain is one sightline, and NOE is binary (the river bed or nothing).
  - The range is a wall along one edge (dead ground).
  - It repeats the "one long axis" feel.

## Option C: HINOSE TERRACES (stepped basin)

![Option C](asagiri/option_c_hinose_plan.jpg)

- **Layout.** A range fills the north-east, with a low ridge in the south-east. Between them, the
  **Kurogane saddle** leads east to Kyoto (the expressway and a tunnel town). The Hinose-gawa comes in from the
  north-west on the lower floodplain and runs out south. Two ragged river terraces step up to the south-west:
  **Hinose** town stands on the middle terrace, and the airfield on the upper one.
- **The line** runs along the middle terrace's north scarp, anchored on the range.
- **S&D.** Breaches at the scarp and at the river gap. Leaks up onto the terraces to the supply depot, and
  down the river to Sawa's fuel depot. Five search sectors.
- **For:** the terraces give reliable, readable "rooms" of cover, and a clear line on the scarp.
- **Against:**
  - The north-east range eats a third of the north half, right where the BETA come in: the entry is a funnel
    again.
  - The terrace scarps are long walls, which makes for one-way fights.
  - The town stands up on the scarp, away from the river (less believable).

## Recommendation: Option A

It is the only one of the three where the **whole** map works:
- broad open ground everywhere the BETA can come, with cover in islands (knolls and terrace fragments), not
  walls;
- a range that has jobs (the posts, flank valleys, the gorge, the pass) instead of being dead ground;
- two distinct ways to Kyoto, and a real town with districts, a station and a works;
- and it reads like the real Kameoka/Hozu approach.

It also suits SEARCH AND DESTROY best. The leakers have four believable routes to four different kinds of
target, and the sectors tile the whole south half.

## Performance (measured: headless load, `--debug-scene=empty_field`, same build)

| | Kitayama (v3) | Asagiri (prototype, v1) |
|---|---|---|
| map | 32 x 32 km, 1025^2 cells | the same |
| tree props | 136,226 | 119,976 (-12 %) |
| buildings (breakable) | 2,048 | 3,815 (+86 %) |
| landmarks | 33 pylons, 6 bridges, rail 13.0 km | 30 pylons, 12 bridges, rail 19.1 km, 17 crossings, viaduct |
| landmark triangles | 278k | ~360k |
| farm items | ~1,000 (5.4k farmed plots) | ~3,900 (29.7k farmed plots), 81 chunks |
| ground detail | 80.6k instances, 1,341 draw nodes | 114.8k instances, 1,923 draw nodes |
| zone load (props + farm items + ground detail) | ~3.8 s | ~7.1 s |

- **Estimate.** The GPU cost is dominated by the trees, and there are 12 % fewer of them. Buildings are
  batched (`commit_buildings`), so +1,770 of them should cost less than the trees saved. Expect the same
  frame rate as Kitayama, within noise.
- **Not measured.** No windowed run was made: the rules keep helper Godot runs headless. Measure frame rate
  with the zone_builder.md recipe (`--disable-vsync --prof`, a 60 s NOE route tour) before any mission ships.
- **The real costs are load time and breakables.**
  - Farm items and ground detail scale with farmland, and this map has ~5x Kitayama's.
  - Knobs: `cover.farm` (0.72), `farms` (55), the town `houses`, `cover.trees` (0.6).
  - FarmItems/GroundDetail have no per-zone density knob yet. That is worth adding before this ships.
- **Multiplayer.** No new networked state. The props are seeded from the zone, so every machine builds the
  same. `data/landmarks.json`'s zone list now includes `asagiri` (rail, bridges, pylons). A peer whose list
  differs is refused at join, as before.

## What was generated, and how to regenerate it

- **Zone files.** `data/zones/asagiri.json` (the design), `asagiri_h.bin` / `asagiri_map.bin` (baked) and
  `asagiri_points.json` (exported points).
  - Terrain version 1 only. There is no v2 relief overlay yet: `tools/gen_relief.gd -- --zone=asagiri` would
    add the micro-relief and erosion, and needs a look at its `protect` list first.
  - Bake: `godot --headless --path . -s tools/gen_zone.gd -- --zone=asagiri [--preview=PNG]` (~15 s).
- **Option B and C designs.** `docs/maps/options/{mitsukawa,hinose}.json` are not zones. Their bins point at
  a scratch folder. To bake one, copy it into data/zones and fix its `heights`/`map` paths.
- **The planning marks.** `docs/maps/*_overlay.json` (and options/): the line, NOE routes, arrows, artillery,
  Laser-class sites and sortie areas. The S&D marks come from the zone's own points by role.
- **The tools.**
  - `tools/zone_dump.gd`: the bins to raw files.
  - `tools/map_plan.py`: the plan pictures.
  - `tools/map_views.py`: the preview views, with `docs/maps/asagiri_views.json`.

```
godot --headless --audio-driver Dummy --path . -s tools/zone_dump.gd -- --zone=asagiri --out=DIR
python tools/map_plan.py --json data/zones/asagiri.json --raw DIR --overlay docs/maps/asagiri_overlay.json --out deliverables/new_map/option_a_asagiri_plan.png
python tools/map_views.py --json data/zones/asagiri.json --raw DIR --views docs/maps/asagiri_views.json --outdir deliverables/new_map
```

- **Zone builder additions.** All opt-in; coast re-bakes byte for byte, and Kitayama doesn't use the builder.
  docs/zone_builder.md lists them.
  - `"wild"` on `range` and `hills` (true), and on `plateau` (`"all"` or `"edge"`): the feature's slopes are
    never fields, even inside a basin's floor. `"edge"` keeps the terrace top farmed and woods the scarp.
  - `"wobble"` (m) on `plateau`: a ragged rim with lobes and bays (a terrace edge, not a circle).

## Open points for the Developer

1. Option A, B or C? Or A with changes: say what to move. Positions are data; a re-bake takes 15 s.
2. The names (Asagiri, Sonohara, Higashiyama, Hozumi, Ono, Yuru-gawa ...).
3. Should the range be lower or higher? It peaks at 880 m, about Atago-yama's height.
4. Once it's chosen:
   - a v2 relief overlay;
   - the S&D points renamed to the sortie module's roles;
   - a windowed frame-rate check;
   - then wire the first mission.
