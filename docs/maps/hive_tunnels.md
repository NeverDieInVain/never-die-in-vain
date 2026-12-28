# THE HIVE: THE TUNNELS (the stab): structure and environment

**Status (2026-10-24, round 5):** a preview with no mission. The Developer chose option A in `hive_plan.md` 5.1: the
tunnels are their own map behind a loading screen. Their brief: *"don't build the mission yet, let's just get the
structure and environs done"*. So there are no objectives, no sortie, no BETA and no scripted spawns.

Round 1 (the first build) was reviewed as *"not bad, not looking bad"*. Round 2 added what the Developer
asked for next (section 1). Their guiding intent: *"good to throw the player off with this bizarre alien
architecture"*. The tunnels are disorienting on purpose, through the architecture and the lighting alone, and the way
in stays findable.

**How to open it:** SETTINGS > DEBUG SCENES > WORLD / TERRAIN:
- **HIVE: TUNNELS (PREVIEW)**: through gate g05's mouth, cockpit view, the gate's daylight behind you.
- **HIVE: TUNNELS, A DEEP HALL (PREVIEW)**: at the entrance of the deeper processing hall.
- **HIVE: TUNNELS, THE CHIMNEY (PREVIEW)**: at the foot of a vertical space ~300 m tall, joining four levels.
- **HIVE: TUNNELS, A CAVERN (PREVIEW)**: at the mouth of a large cavern.
- **HIVE: TUNNELS, THE MAIN SHAFT'S RIM (PREVIEW)**: the end of the way in.

You are invulnerable. Walk, run, jump and hover as anywhere else. The walls and ceilings stop you.

From the command line: `-- --debug-scene=hive_tunnels` (or `hive_tunnels_hall`, `_chimney`, `_cavern`, `_rim`).

**Pictures:** round 5: `deliverables/hive_map/tunnels_e/` (round 4 vs round 5 comparisons 20-24, the pulse clip `hall_pulse.mp4`). Round 4: `deliverables/hive_map/tunnels_d/` (round 3 vs round 4 comparisons 23-27). Round 3: `deliverables/hive_map/tunnels_c/` (contact sheet, the shots, texture close-ups 16-19, the round-2 against round-3 comparisons 23 and 24, the texture array 25).
- Round 2: `deliverables/hive_map/tunnels_b/`. It has `contact_sheet.jpg`, 15 shots, the kit render, the layout
  diagram, the side view of the levels (`18_side_view_levels.jpg`), a before/after of the middle-tier drift
  (`19_mid_drift_before_after.jpg`) and `captions.txt`.
- Round 1: `deliverables/hive_map/tunnels/`.

## 1. What the Developer asked for, and how it's met

### Round 1

| the Developer's note | built |
|---|---|
| A separate map behind a loading screen (option A) | Its own zone, `data/zones/hive_tunnels.json`, loaded through the usual mission loading screen. Its coordinates are the surface map's own, so the tunnels lie under the ground they belong to. |
| The gate's mouth the same on both sides of the load | The map opens at the bottom of gate g05's funnel. The funnel's profile, its lining's rib rings, the lip broken down to the ramp, and the teeth are copied from the surface gate (`hive_kit.py` `gate()`), at g05's 90 m mouth, with dusty daylight above. An elbow takes the throat round into the first tunnel. |
| As much machine as organic: mineral, ceramic, metallic, grey, graphite, bone-white; not wet flesh | Machined ribs, faceted plates, a hard sheen; no reds, nothing wet. |
| A G-element factory: drifts are conveyor roads, halls are processing chambers | The hall is a vaulted chamber with a central spindle of stacked faceted drums, columns, and dark storage hollows low on the walls (dormant BETA are stored in halls). |
| Bare rock near the gates, more alien deeper in | Section 3. |
| A chaotic network that trends inward and down: findable, not obvious, not a grid; nothing marks the way | Section 4. No trails or wear point toward the shaft. |
| End at the main shaft's rim | A gallery breaks out through the main shaft's wall, 200 m across, under the monument and 515 m below the plain. The main hall and the reactor are not built (section 7). |

### Round 2

| the Developer's note | built |
|---|---|
| **No symmetry, no straight lines.** The bores were perfect circles with evenly spaced round ribs (like a subway), and the drifts were dead straight. | **Sections:** lopsided. Low harmonics of the angle round the bore drift along it, so no section is a circle or matches the next. **Ribs:** unevenly spaced, each tilted its own way across the bore and pushed off the bore's centre its own way (never concentric), of uneven depth, some fading out on one side. **Drifts:** four module variants whose centre line wanders sideways and a little up and down, so a run of modules meanders. **Chambers:** walls bulge unevenly, rib rows tilt, the dome's crown is off centre. **The hall:** the vault bulges one-sidedly, the arches lean, the columns stand where they grew (no mirrored pairs, each leaning), and the spindle is off centre and leaning. **Joints stay seamless:** every piece's end ring is one shared irregular *end profile*, even left-right so mirrored pieces meet it too. **Collision stays correct:** the walls the game allows are drawn in to 0.72 of the bore's radius, inside every bulge and wander. The rule holds in every tier. |
| **The floor rougher and earthy:** uneven, broken dirt and rubble, not a smooth walkway; still walkable | Floors broken into faceted, uneven ground (within ~1 m of the flat floor the game walks on), earthy browns mixed through the rock (through graphite and ash deeper in), lumps of spoil scattered, dirt banked against the walls' feet. `Terrain.ground` still walks on it. |
| **No green glow:** remove every seam, lane and bar; at most a slight mineral shine; keep it readable | No emission at all except the gate's daylight. The crystalline and ceramic faces (ribs, plates, crystals, the shafts' channels) get a **mineral shine**: a cool, neutral specular sheen that catches the TSF's lamps, stronger the deeper you go. The chambers' lights are neutral and dim. The lamp and the ambient are lifted a little (lamp 16 to 21, ambient 0.32 to 0.42) so the hall stays readable. |
| **Verticality** | Shafts between levels (81, 108, 135 m). **The chimney**: a vertical space 62 m across and ~300 m tall, joining four levels, each higher level's floor jutting into it as a shelf, so hover and short jumps matter. **Pit chambers**: junctions whose floor breaks into a hole dropping 120 m to a lower level, with an opening in the dome rising 135 m to a higher one. **Stacked chambers**: one 170-230 m over or under another. Climbs and drops up to 30 degrees. The levels run from +173 m down to -351 m and don't line up (a +-90 m wander per chamber). Side view: `18_side_view_levels.jpg`. |
| **Vary the sizes:** semi-cavernous spaces and tight cramped tunnels | Three bore sizes, mixed by the generator: **cramped** (34 m: walk-only; a standing TSF is ~16-18 m tall and 8 m across, so the crown 27 m over the floor leaves no room to hover over anything; it fits and turns: the QA check stands a TSF along every bore's axis), **usual** (54 m) and **trunk** (82 m). Lopsided **taper** pieces make the transitions. **Caverns** sit between a drift and the hall in size: small (140 x 150 m, 65 m high) and large (200 x 216 m, 90 m high), with crystal outcrops at odd angles. Squeeze and open space alternate along the way in. |
| **Disorienting on purpose** (the guiding principle) | Tunnels fold back to earlier chambers. Levels don't line up. Openings appear high in walls, in ceilings and in floors. The way in sometimes climbs before it drops, so "up" is not reliably the way out. No tricks: no teleports, nothing done to the controls. |

### Round 3 (the review of round 2)

| the note | built |
|---|---|
| **The drifts still read as concentric rings** (a telescope, a bullseye) | **No rhythm:** 62% of the rib places stay empty, others hold fused pairs, and the gaps range from a sliver to a whole module or more, so a run can go a bore's length or two with no rib. **Partial arcs:** 90% of the ribs die into the wall somewhere (arcs of 60 to 210 degrees). **Diagonals:** 38% run diagonally, spiralling along the bore as they go round. **Wall shapes between them:** 3 to 6 per piece, a mix of bulges, recessed plates and ledges running along the wall. **Spoil:** heaps of it banked against the walls. The look down a drift: shots 03 and 14, and the round-2 against round-3 comparison `23_drift_round2_vs_round3.jpg`. |
| **Texture it** (as for the monument) | One **detail texture array**, `assets/hive/tex/tunnel_detail.png`, made by `tools/gen_hive_tunnel_textures.py`. It is 512 x 512 x 4 slices, tileable, mipmapped, VRAM-compressed (0.7 MB imported). The slices: **bored rock** (grain, wavy strata bands, pits), **scored stone** (fine tool scoring, deep grooves), **ceramic plates** (an irregular plate pattern, chipped dark seams, grain) and **dirt** (clods, pebbles, grit). `shaders/hive_tunnel.gdshader` samples them **triplanar in world space** (no UVs needed):<br>- the walls blend rock to scored to ceramic with depth;<br>- up-facing ground takes the dirt;<br>- the seams and chips kill the mineral shine, which stays.<br>It costs 3 to 9 texture taps, with no normal maps. The vertex colours are softened so the texture carries the grain, with no checkerboard. Close-ups: shots 16 to 19; the array itself: `25_texture_array.jpg`. |
| **Frame pacing: under 5% of frames over 17.5 ms** | Three fixes:<br>- **The real cause:** HiveTunnels set the Environment's fog and ambient **every frame**, which pushed the whole environment to the renderer every frame. Now they are only re-applied when something else has changed them.<br>- **Fewer, bigger draws:** the pieces are drawn as **MultiMeshes**, one per mesh per 320 m cell (489 groups for 1,159 pieces), each frustum- and distance-culled. Each piece's refinement goes in its instance data. Mirrored pieces use a mirrored copy of the mesh, made at load, because a MultiMesh can't flip its culling per instance.<br>- **No far LOD for small pieces:** drift modules, bends, tapers and skins have no far LOD; past 420 m the fog has them.<br>Portal culling was not needed (section 6). |

### Round 4 ("tidy it up so it's not so checkerboard")

The patchwork came from three causes, and each is fixed:

| cause | fix |
|---|---|
| **Per-face and per-panel random tones** (a hash per face or panel in every colour function: rock, plates, ribs, chamber rows, shafts, skins, the funnel) | Gone. Each material has one colour (rock, graphite, inner ceramic, earth, bone ribs). Tone changes come from a **tone pass** (`tone_pass` in the kit), a smooth function of position varying over tens of metres (0.84 to 1.16). On bore pieces it depends on x and y only, so joints stay seamless. The shader adds a very broad, soft **macro variation** (the rock slice's blotches sampled at about 230 m), so the tone drifts instead of patching and the texture tiles never repeat in step. |
| **Flat shading** | **Smooth shading:** shared normals on bore walls and chamber shells, built with `sharp_deg=38` so only real creases stay hard: ribs, ledges, the plate-ring creases, crystals, column facets. |
| **Grid-aligned "plates"** (bone and graphite alternating by segment index) | The plates are now the **texture's**: irregular Voronoi plates with dark chipped seams, never on a grid. Their tile is larger (37 m, so plates are about 6 m). The geometric plate rings bend smoothly instead of alternating. |

**The ring rhythm:** 72% of rib places are now empty and fused pairs are rarer. Comparisons, round 3 against round 4:
`tunnels_d/23` (chimney), `24` (main shaft rim), `25` (hall), `26` (junction), `27` (mid drift).

### Round 5 ("more weirdness further in: seams of colour and pulsing light etc.")

This partly reverses round 2's "no glow", but only deep down. The gate and the outer tier stay plain rock. Everything
is in `shaders/hive_tunnel.gdshader`. There is no light per seam, and the strength follows depth.

**The gradient:**
- **Outer tier and the gate:** nothing. Plain rock.
- **Middle tier:** occasional thin mineral veins with a faint colour, barely glowing.
- **Inner tier, plus the hall, the chimney, the shafts and the pit chambers:** clearly alien wherever they lie. The
  runtime gives these pieces a WEIRDNESS of 1.35 in their instance data.
- **The main shaft's rim:** the strongest, at weirdness 1.9.

**The veins:**
- **Where they run:** along the ceramic plates' own seams and cracks, which are the texture's branching Voronoi
  network sampled at a larger scale (52 m tiles). A broad mask over the walls decides where veins are on: rare in the
  middle tier, most places deeper in. Never on the floor.
- **Colour:** an iridescent mineral palette, cycling deep violet, cold cyan, sickly amber and magenta. The hue drifts
  along a seam and over time, like oil on water.
- **Movement:** a slow, uneven breathing, plus two sets of travelling pulses running across the walls at different
  speeds and directions. Where a pulse crosses a vein, the light runs along the seam.
- **Restraint:** it stays mostly dark, so the veins are accents. A seam is darker where it isn't lit, and the TSF's lamp
  still matters.

**Nodes:** crystals, plus new organ-like nodules and ports, throb, each on its own beat. The kit marks them in UV.x,
the node mask.

**Subtly wrong:**
- **Ripples:** some deep walls ripple slowly. The vertex shader moves the surface along its normal by a few tenths of
  a metre, in broad patches.
- **Shimmer:** a shimmer crawls over some ceramic plates.
- **Mesh oddities** (`oddity()`), scattered through the inner tier, the chambers, the hall, the vertical shafts and
  most of all the main shaft's walls:
  - clusters of glassy nodules;
  - ports: dark throats inside a throbbing collar;
  - plates standing proud of the wall at the wrong angle.

They stay machine-mineral, never fleshy.

**Lights:** the deep chambers' few existing lights take the seams' drifting colours and breathe. That covers the deep
hubs, the hall, the shafts, the chimney, the pit chambers and the main shaft. No light is added.

**Cost:** 3 more texture taps for the veins and 1 for the vein mask. It is inside the same frame budget (section 6).

**The clip:** `deliverables/hive_map/tunnels_e/hall_pulse.mp4`, 8 s of the hall breathing and pulsing.

## 2. The kit (`tools/blender/hive_tunnel_kit.py`)

Everything is modelled in Blender (bpy). The script writes three things:
- `assets/hive/hive_tunnel_kit.glb`: every piece, named `<piece>_<tier>_lod<n>`.
- `assets/hive/hive_tunnel_kit.json`: the manifest. It gives each piece's ports, collision volumes, columns, lights,
  tiers and triangle counts. The generator reads it.
- `assets/hive/src/hive_tunnel_kit.blend`.

Add `-- render=DIR` for the kit render.

**Unit space.** Every piece is built for a bore of radius 1, and the placement scales it: 27 m for the usual bore at
g05, which is the surface gate's throat. A piece's origin is the floor centre of its entry port, and it heads -z. Ports
are on a 7.5-degree lattice. Triangle counts are LOD0 (outer / mid / inner) and then LOD1:

| piece | what | LOD0 (outer / mid / inner); LOD1 |
|---|---|---|
| `drift_v0..v3` | The module, 1.5 long, in four wandering variants. Sheared by its placement to any grade and a slight skew, at the tunnel's size. | 656-672 / 672-1212 / 672-1212 (round 3); no far LOD drawn |
| `wedge` | A 7.5-degree level bend. Left-hand bends are mirrored. | 228 / 228 / 228; no far LOD drawn |
| `taper_n`, `taper_w` | The bore narrowing to the cramped one (x0.62) or widening to the trunk (x1.52), lopsidedly. | 656-672 / 836-1032 / 836-1032; no far LOD drawn |
| `hub_a`, `hub_b`, `hub_c` | Junction chambers with 5, 6 or 3 ports at irregular angles. | 2.3-3.0k / 2.7-3.6k / 2.7-3.6k; 0.5-0.6k |
| `hub_pit` | A junction with a hole in its floor down to a port 4.5 radii below, and an opening in its dome up to a port 5 above. Inner tier. | 5.0k; 1.0k |
| `chimney` | The tall vertical space: ports at 0, 3.5, 6.5 and 10 radii up, the higher floors running into it as shelves, crystals grown down the walls. Inner tier. | 5.8k; 0.7k |
| `well3`, `well4`, `well5` | Shafts between two levels; the top port's floor runs out as a shelf over the drop. Inner tier. | 2.1-2.6k; 0.35-0.43k |
| `cavern_s`, `cavern_l` | Semi-cavernous widenings: no columns, crystal outcrops at odd angles. | 4.8-5.3k; 0.15-0.2k |
| `hall` | The processing hall (270 x 238 x 92 m): the leaning spindle and six irregular columns. Inner tier. | 6.9k; 0.26k |
| `main_shaft` | The main shaft's rim: 200 m across, its walls drawn 430 m down and 490 m up, eleven other drifts' lopsided mouths, teeth round the gallery's lip. The strongest mineral shine. | 7.2k; 1.1k |
| `skin` | A sleeper drift's seal: its outline is the end profile, its crown off centre, faceted mineral plates with crystalline veins. | 210; 36 |
| `gate` | The gate's mouth from inside. | 2.3k; 0.8k |

## 3. The depth gradient

Each piece gets a *refinement* k = 0.62 x (how far in, 0 at the gate to 1 at the shaft) + 0.38 x (how deep).
- **outer** (k < 0.3): rough bored rock, spalled, tool scars and cutting bands, rock browns and greys, no ribs.
- **mid** (k < 0.62): machined, with tilted off-centre rib rings, graphite and ash.
- **inner**: grown ceramic. Deep bone-white ribs, and faceted plates between them in irregular courses, with
  crystalline mineral seams.

The vertical pieces, the hall and the main shaft are inner tier.

`shaders/hive_tunnel.gdshader` carries the finish continuously over k: from dull and rough to harder, smoother, a
metallic sheen and a cool cast at grazing angles, with the crystalline faces glinting in the lamps. **Nothing glows.**

The shots show the progression: 01 (the gate) to 03 (a middle-tier drift) to 05/06 (the hall) to 07/08 (the main
shaft).

## 4. The network (`tools/gen_hive_tunnels.py`)

Run `python tools/gen_hive_tunnels.py [--seed=N] [--diagram=DIR]`. It is seeded and deterministic. It writes:
- `data/zones/hive_tunnels_layout.json`: every piece's transform, its k, the volumes, caps, columns and lights.
- `data/zones/hive_tunnels_points.json`: the named points: `gate_mouth`, `hall_1/2`, `junction_1/2`, `chimney_base`,
  `pit`, `cavern`, `well_top`, `mid_drift`, `narrow`, `wide` and `shaft_rim` (the `_c` points are camera references).

It places the kit's pieces; it never makes geometry. To grow or reshape the network, change the seed or the parameters
and re-run.

**How it is built:**
1. **The ends.** The gate sits under g05's real mouth (5.2 km out, on its true bearing in). The main shaft's rim is
   under the monument.
2. **The chambers.** 9 rows in between. Each row's kinds are drawn from a plan so that tight junctions, caverns, halls
   and vertical pieces alternate. They sit at the descent's depth with a +-90 m wander, turned to random lattice
   angles. In five rows another chamber is stacked over or under one of them. No chamber's top comes within 85 m of
   the plain.
3. **The tunnels.** Each one is: wedges out of the first port, a straight run (up to 30 degrees, skewed up to 4.6),
   wedges into the second port.
   - Its size is drawn: cramped 33%, usual 40%, trunk 27%. Tapers come after the first bends and before the last.
   - It is rejected if it would pass too close to another tunnel or chamber (their radii plus 10 m of rock).
4. **The way in.** It is built first. Each row is reached from the last row's chamber, or else from any chamber
   already reached (so it may double back and climb). Then the rest is added: links forward, loops sideways, long
   links skipping a row, links folding back, and every port of the vertical pieces joined where it can be.
5. **Leftover ports.** Every port left over gets a sleeper skin, often after a dead-end drift.

**This seed (1616):**
- 1,159 pieces, 32 chambers, 57 tunnels (21 of them dead ends), 52 skins, 28 km of tunnel.
- Chambers: 2 halls, 2 large and 7 small caverns, 3 pit chambers, the chimney, 3 shafts, 12 junctions, the gate and
  the rim.
- Tunnel sizes: 10 cramped, 37 usual, 10 trunk. 20 tunnels climb; 5 are steeper than 18 degrees.
- Levels from +173 m to -351 m.
- 0.78 M triangles at LOD0 in all (1.06 M in round 2: the dropped ribs). Only what is near and in view is drawn.

## 5. Moving in it (shared systems, no copies)

- **The floors.** The one shared call is `Terrain.ground(p)` (and `ground_surface`, `ground_top`). It is `height()` on
  every other zone. Here it asks `HiveTunnels.floor_at(p)`: the highest floor among the volumes over (x, z) that is no
  more than 7 m above the feet. Tunnels cross over and under each other, and a heightmap can't hold that.
  - The callers are `PilotMech`, the spawn, the debug scenes' placing and the TSFs' feet.
  - A taper's floor follows its changing size.
  - A pit chamber's floor has its hole; the shaft below it has the floor there.
- **The walls.** These go through `Props.collide`, the path every machine already takes:
  - the bores' walls (`rw`, drawn in from the bore's radius; a taper's growing or shrinking);
  - the chambers, vaults and shafts;
  - the caps (the skins, the main shaft's lip);
  - the columns.
- **The dark.** No sky, sun, terrain or weather. A dark dusty fog, a little cold ambient, neutral dim lights in the
  chambers, the gate's daylight, and the TSF's lamps (a spot along the view and a fill round the machine).
- **No `NET_PROTOCOL` bump.** The map is only reachable from local debug scenes. *Bump it when the tunnels join a
  sortie.*
- **The stub hook:** `HiveSite.tunnel_entry("g05")` returns this zone and `gate_mouth`. Nothing calls it.

## 6. Performance (round 3; windowed 1280x720, the default graphics settings, `--prof`, 16 s each, no screenshots during the run)

**Under vsync** (the same measurement as before):

| where | fps mean | median frame | world GPU | frames over 17.5 ms | over 25 ms |
|---|---|---|---|---|---|
| **The largest cavern**, cockpit at its mouth | 60.0 | 16.68 ms | 2.7-2.9 ms | **9.9%** (round 2: 37%) | 0 |
| The largest cavern, wide | 60.0 | 16.68 ms | 2.5-2.6 ms | 8.3% (round 2: 28%) | 0 |
| **The deep hall**, cockpit | 60.0 | 16.69 ms | 1.0-2.4 ms | **12.2%** (round 2: 25%) | 5 |
| The hall, wide | 59.9 | 16.68 ms | 0.3-2.6 ms | 10.2% | 5 |
| A dense junction | 60.0 | 16.68 ms | ~0.9 ms | 6.0% | 0 |
| The chimney | 59.9 | 16.68 ms | 0.3-5.4 ms | 11.9% | 3 |
| The gate | 60.0 | 16.68 ms | 0.9-4.4 ms | 9.1% | 0 |
| **For comparison: EMPTY FIELD** (the plainest debug scene), the same session | 59.9 | 16.68 ms | 0.5-3.8 ms | **7.3%** | 0 |

**The 5% target is not met under vsync,** and the table shows why:
- The plainest scene in the game, EMPTY FIELD, misses it too: 7.3% in this session, and 11%, 21% and 42% in earlier runs.
- The same tunnel scene ran at 5.4% in one run and 44.5% in the next.

Windowed vsync timing on this PC jitters by about a millisecond round 16.7 ms, so this measure is dominated by the
display and the compositor, not by what is drawn. In this session, after the fix, the tunnels are within about 2 to 5
points of that baseline.

**Uncapped** (`--vsync=off`) measures the content alone:

| where | fps mean | 1% low | slowest frame | frames over 17.5 ms |
|---|---|---|---|---|
| The largest cavern, cockpit | 460 | 221 | 6.1 ms | 0 |
| The largest cavern, wide | 608 | 339 | 4.3 ms | 0 |
| The deep hall | 524 | 280 | 6.2 ms | 0 |
| EMPTY FIELD | 549 | 302 | 4.4 ms | 0 |

No frame in any tunnel run takes over about 6 ms, so a weak PC has close to a 3x margin under a 60 fps frame. The cheap
fixes are in (section 1, round 3). If a vsync stall ever shows up on a real weak PC, the next steps are portal
culling (the chambers' adjacency is in the layout) and merging each cell's small pieces into one mesh.

- The map builds in ~0.5 s.
- It draws in 489 MultiMesh groups for 1,159 pieces (2,318 MeshInstances in round 2).
- No BETA were present in these runs.

### Round 4 (the tidy-up): frame times hold or improve

Uncapped (`--vsync=off`), the content alone:

| where | fps mean | 1% low | slowest frame | round 3 |
|---|---|---|---|---|
| The largest cavern, cockpit | 559 | 307 | 4.1 ms | 460 fps, 6.1 ms |
| The largest cavern, wide | 582 | 305 | 5.4 ms | 608 fps, 4.3 ms |
| The deep hall | 568 | 294 | 4.5 ms | 524 fps, 6.2 ms |
| The chimney | 567 | 286 | 6.4 ms | — |
| EMPTY FIELD | 483 | 264 | 5.1 ms | 549 fps, 4.4 ms |

No tunnel run had a frame over 17.5 ms. The map is 0.76 M triangles at LOD0 (0.78 M in round 3).

Under vsync, the noise floor again:
- In the first pass, the cavern (cockpit), cavern (wide) and hall measured 44.9%, 47.2% and 46.8%. The repeat ten
  minutes later gave the cavern (cockpit) 14.9%, the hall 1.7% and the cavern (wide) 1.4%.
- The junction, chimney and gate came in at 12-16%.
- EMPTY FIELD came in at 9.4% and 6.9%.

### Round 5 (the seams and the pulses): frame times hold

Uncapped (`--vsync=off`):

| where | fps mean | 1% low | slowest frame | round 4 |
|---|---|---|---|---|
| The largest cavern, cockpit | 597 | 339 | 4.4 ms | 559 fps |
| The deep hall | 596 | 314 | 5.7 ms | 568 fps |
| The hall, wide (the most seams in view) | 571 | 263 | 14.6 ms (one frame) | — |
| The chimney | 513 | 248 | 5.1 ms | 567 fps |
| The main shaft's rim, looking down | 555 | 292 | 6.7 ms | — |
| EMPTY FIELD | 482 | 242 | 8.2 ms | 483 fps |

No frame went over 17.5 ms. Under vsync (the noise floor again):
- tunnels 6-12%: cavern 9.7%, hall 8.9%, hall wide 7.7%, chimney 6.2%, rim 12.3%, rim looking down 7.3%;
- EMPTY FIELD 13.5% in the same session.

The world GPU is 0.3-3.2 ms. The map is 0.79 M triangles at LOD0, with the oddities added.

## 7. Next steps (not built)

- **The main hall and the reactor**, at the main shaft's bottom. The rim piece leaves room for them, and the generator
  can carry the network on from the rim.
- **A mission** (the guard-rail: no captured reactor in 1998).
- **BETA in the stab:** a basic version is built (2026-10-25, `hive_tunnel_swarm.md`). The graph is in the layout,
  the shared movement layer is `scripts/tunnel_nav.gd`, and rounds and shells stop at the rock. The wing's AI in the
  tunnels is next, through the flight_nav layer.
- **The threshold beat** at g05 on the surface, through `HiveSite.tunnel_entry`.
- **A cockpit map of the tunnels explored so far: a possible later idea only.**

## 8. Known limits

- A shelf's underside (in the chimney, the shafts and the pit) is not a ceiling. A machine hovering up under one can
  pop up onto it.
- The chase camera and a few effects still look at the heightmap.
- The TSF's feet are fitted to the player's own level.
- The rough floor is up to ~1 m off the flat floor the feet stand on.
- (Fixed 2026-10-25, `hive_tunnel_swarm.md`: at every 7.5-degree bend a wedge of no floor opened on the outside, each
  piece's floor ending square to its own axis. `floor_at` now runs each floor on that far past its end.)
- (Fixed 2026-10-25, `hive_tunnel_swarm.md` section 6: a 2.7 m ring round each pit chamber's hole had no floor, the
  collision well's floor drawn in with its walls. The well's floor is now at the hole's drawn radius. The main shaft also
  has a volume past the gallery, so rounds fly on out over the rim.)

## 9. Open questions for the Developer

1. Is the asymmetry strong enough, or too strong? Are the ribs disorienting enough?
2. The cramped bore is walk-only. Should some be tighter still, where a TSF has to crouch (NOE posture)?
3. Should the chimney's shelves be reachable by jump mode alone, or keep needing hover?
4. Is the dark right without the glow? The lamp and the faint mineral sheen are all the light there is.
5. The network is now ~28 km of tunnel. Keep it, or trim it for the preview?
6. Should sleeper skins be breakable later as short-cuts, or stay walls?
