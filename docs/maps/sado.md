# Sado Island

For a **custom mission**, choose **Developer Menu → Mission Builder → Mission → Sado Island**. Standard starts at the Kuninaka reserve pad. Use **Rules → Opening → Start → Orbital Drop** for an orbital insertion. An existing Sado operation keeps its ground start until you change this rule.

**Sado Island - Orbital Drop** is an editable [example](../../data/operations/sado_orbital_drop.json). Open it from **Custom Missions → Examples** or the builder’s **Open a Custom Mission** list. In **Units**, drag the start point to change where the flight lands. The example starts at the reserve pad facing Mano, with no enemies or objectives. The landing point marks the centre of the formation, so leave room on both sides. Save a copy to build a mission around it.

**V** changes the camera and **Enter** skips to touchdown. In online co-op everyone drops together and only the host can skip, for everyone. PvP uses its own deployment. For Claude or other mission authors, the packaged kit includes `examples/sado-orbital-drop.json`. Set `changes.insertion` to `"orbital"` in an `ndiv.variant.1` operation. Omit that key for a ground start.

See the [builder handoff and earlier baseline audit](sado_audit.md). The town layout has since changed.

Choose **Playtesting → Maps → Sado Island**. Each start loads the same island in clear weather with a hovering TSF. Start at Mano Bay to see the whole retreat in order. The four stops are also available directly with `--debug-scene=<id>`.

![Sado flight chart with four starts](sado_chart.png)

| Start | ID | What to try |
| --- | --- | --- |
| 01 · Mano Bay | `sado_walls` | Fly northeast over the beach. Touch down on either 66 m wall, then try the gun road between them. The decks are 705 m apart at the centre of the bay. |
| 02 · Mano Avenues | `sado_city` | Follow the 90 m avenue into town. Try crossing blocks via roofs and turning into the 32 m side streets. The city starts intact. |
| 03 · Kinpoku Shelter | `sado_retreat` | Fly north between the red and white towers over the bus queues. Turn right beyond the shelters and follow the foothills east to the western approach to Ryotsu. |
| 04 · Ryotsu Port | `sado_port` | Follow the shore east with Lake Kamo on your right. Turn left for the three ferry piers. The recovery pad is on the lake side of the road. |

## Crossing the island

Three routes leave the inland side of Mano. The **left** avenue climbs to the shelter. The **centre** expressway is the fastest route to the fallback barricades outside Ryotsu. The **right** avenue takes the longer route around Lake Kamo to the eastern end of the docks. The orchard and eastern links let a covering flight switch between roads before the port.

This is a free-flight map. The parked buses and ferries show the scale and direction of the evacuation. A later sortie can use `landing_1…3`, `front_1…6`, `help_1`, `help_2`, `extract_1…3` and `recovery` in `data/zones/sado.json`. The map has no attack waves, moving refugee convoy or timed embarkation.

## Map detail

Mano’s bay front has tiled houses, shops and narrow service lanes inside the larger blocks. The shrine’s vermilion gate marks the civic quarter. At Ryotsu the fire lookout marks the approach to the freight yards and ferry road. The two towns have 200 blocks and 150 T-junctions. The smaller lanes are scenery and access to yards. The through streets retain 32 m of road, rising to 90 m for the avenues.

The larger buildings take a cue from Ashfall’s skyline. A tall wing steps down into lower ones around a shared forecourt. Mano has eight of these groups, including the bay hotel, library and clinic. The lower halls behind the shrine keep the gate visible. Ryotsu has six groups, including the ferry hotel, fish auction and lake stores. The two glass hotels carry ホテル signs. Elsewhere, 186 street buildings use a mix of horizontal windows, brick and gridded facades.

White parking bays and amber loading hatches follow the ground inside the lots. The plan moves 24 of the existing 223 parked cars into public forecourts. The paint has no collision and stays on the ground after a collapse. Roof signs, entrance canopies and piers move and disappear with their own building. Each wing can take damage separately.

The new low-rise streets add 403 houses and shops along existing blocks in Mano and 103 in Ryotsu. A further 309 buildings line the diagonal lanes and fill out the back yards. Groups of three to six properties change angle at side gaps. On 1,647 homes and shops, walls, clipped hedges, noren curtains and projecting signs share the parent building’s damage state.

The avenues carry two groups of three lanes around the existing traffic paths. Flush central paving and planting leave gaps for crossing between them. Shop access, short red loading pockets and marked parking break up the edges. There are 566 parked hatchbacks and delivery vans and 692 small verge trees. They use the same scenery rules as the cars on driveways and the trees in yards. They have no collider or damage state. All 90 m remain open to TSFs.

The smaller streets have green edge strips and turning pockets. The road shader draws the pedestrian refuges, stop bars, bay markings, drainage channels and grates. The 608 signal masts stand on the pavement and break like utility poles. Their coloured lenses are scenery. They do not control traffic. The four free-flight starts use a clear sky without distant battle smoke. Missions can set their own weather.

The road planner keeps the same centre lines, widths and grades. The Sado renderer samples the graded surface on a 9 m grid and batches segments and junctions in 960 m tiles. This lets the camera skip streets outside the view. The indexed roads use 139,640 triangles across both towns, down from 434,205.

The three terminal roofs are numbered west to east to match `extract_1` through `extract_3`. The roof marks, harbour lights, bus bays and crane silhouettes stay visible at every detail level. **Building Detail** controls finer features on the two shelter pads, three berths and four breakwater sections. Each batch uses its bounding radius plus 160, 260, 520 or 900 metres, with 32 metres of hysteresis. These settings leave collision surfaces and traffic unchanged.

## Destruction and graphics settings

Both cities start intact. The standard Destroyer contact rules apply to the 2,812 planned buildings and three landmarks. A charge can take down 2,138 light structures immediately. Another 632 structures need sustained contact. The 45 tallest blocks resist ramming. A collapse clears collision and roof support, then updates the affected cells in the flight’s route grid. The same ground quad that darkened the base of the building now shows dust pushed in the direction of impact. A broken utility pole takes its attached spans down with it.

Wrecks share preallocated batches by neighbourhood and building type. **Model Detail** on Low or Potato selects one rubble shape per type in each neighbourhood at load and simplifies posts and sagging wires. Potato uses tree cards throughout. **Building Detail** adjusts the visibility ranges of these batches in flight. **Particles** reduces dust and debris. The Potato preset skips lingering collapse smoke. These settings leave the damage thresholds and route geometry unchanged.

The 47 fitted building fronts share ten batches. The 48th wing uses the standard apartment balconies. Forecourt paint uses eight batches and 3,746 triangles. Live **Building Detail** changes their draw distances. These geometry counts cover both towns before distance culling.

| Detail | Low and Potato models | Full models |
| --- | ---: | ---: |
| Civic and harbour fronts | 5,280 | 9,820 |
| Home and shop details | 101,370 | 186,890 |
| Signal masts and plates | 50,464 | 127,680 |
| Parked bay vehicles | 22,640 | 47,544 |
| Utility lines and posts | 30,152 | 89,788 |
| Rubble at full capacity | 2,707,795 | 8,145,059 |

The 2,815 local rubble slots start with zero visible instances. The last row describes the full pool, well beyond the damage a Destroyer can do to the ram-resistant towers.

## Active triangle budget

Compare Sado against Seawall in Godot 4.7.2 using **Playtesting → Sado Island → Mano Avenues** and the **Shiomi** preview. The table records peak visible primitives in the main world viewport. Godot reports submitted primitives, a practical measure of active triangle load for this triangle-based scene. These counts include the terrain, scenery and other geometry drawn in free flight.

| Preset | Internal resolution | Seawall | Sado | Below Seawall |
| --- | ---: | ---: | ---: | ---: |
| Potato | 427 × 240 | 5,382,672 | 3,047,461 | 43.4% |
| Low | 640 × 360 | 5,881,708 | 3,586,476 | 39.0% |
| Retro | 854 × 480 | 6,939,168 | 3,733,038 | 46.2% |
| Sharp | 1280 × 720 | 6,941,352 | 3,733,374 | 46.2% |
| Native | 1280 × 720 | 6,941,352 | 3,733,374 | 46.2% |

Godot also counts all primitive submissions for each frame across viewports. Both counters passed on each preset. Each reference run used eight positions and eight bearings on Seawall. Sado used twenty positions and eight bearings, including low residential streets, the shrine approach, walls, inland plain, lake and docks. Each 70° view settled for seven frames, then the check kept the highest count over three frames.

Run the reference and Sado with the same preset, resolution and clear weather. Substitute `low`, `retro`, `sharp` or `native` for `potato` to check another preset.

```sh
godot --path . res://tools/map_triangles.tscn --windowed --resolution 1280x720 --audio-driver Dummy -- --auto=stand --no-zero --notag --nohud --nocomms --mute-radio --invuln --loadscreen=off --quality=potato --gfx=fps:off --debug-scene=seawall_shiomi --chase
godot --path . res://tools/map_triangles.tscn --windowed --resolution 1280x720 --audio-driver Dummy -- --auto=stand --no-zero --notag --nohud --nocomms --mute-radio --invuln --loadscreen=off --quality=potato --gfx=fps:off --debug-scene=sado_city --chase
```

The reference run prints both peaks. The Sado run checks both against the recorded Seawall limits in `tools/map_triangles.gd` and exits with a failure on an overrun. The limits apply to these sampled intact free-flight views. Other camera angles, resolution overrides, damage, mission units and effects can change the counts. These checks used an RTX 4090. Frame rates on low-end hardware remain untested.

## Filming the route

For the short island fly-through, use `--la-file=res://tools/map_shots/sado_preview.json` and omit `--la-shots` from the command below. The opening camera dives from the whole island to Mano Bay. The remaining shots cover the wall, shops, Kinpoku and Ryotsu. This camera route is separate from the playable orbital descent.

The capture tool follows the same free-flight map. It places a second camera over the running game and moves the fine terrain and water rings with it. Only the distant aerial views use thinner haze. For the whole-island shot the capture tool extends the coarse outer rings beyond the capes. The regular play cameras and the geometry audit keep their standard ranges.

Run this from the Godot project directory, substituting an absolute output folder. The proof pass produces a start, middle and end image for each selected shot.

```sh
godot --path . res://tools/map_shots/sado_tour.tscn --fixed-fps 30 --disable-vsync --windowed --resolution 640x360 --audio-driver Dummy -- --auto=stand --no-zero --notag --nohud --nocomms --mute-radio --invuln --loadscreen=off --quality=native --gfx=fps:off --debug-scene=sado_city --chase --la-file=res://tools/map_shots/sado_tour.json "--la-out=<output>" --la-shots=Island,West,Ramparts,City,Shops,Veranda --tour-proof
```

Use `--tour-stills` in place of `--tour-proof` for 2560 × 1440 PNGs. Omit both flags for a numbered 1920 × 1080 JPEG sequence per shot at 30 fps. To record the inland route, choose `North,Orchard,Kinpoku,Buses,Lake`. For the harbour use `Ryotsu,Quay,Piers,Canal,Ferries`.

## Geography and references

[Episode 1](https://muv-luv-alternative-anime.com/news/detail.php?id=1094546) depicts the fall of the Sado base. The [linked battle video](https://www.youtube.com/watch?v=B4pZvzGCqUI) is a reference for the mission concept. The roads, fortifications, buildings and port layout are original gameplay designs.

North is up. The two mountain ranges, low central plain and opposite bays follow [Sado's geography](https://www.visitsado.com/en/about-sado/). The island fits a 32 × 32 km game zone. The distant capes are compressed more than the central plain. Relief is scaled, the beach and port are reshaped, and the main roads and staging areas are graded for play. The scale bar measures game distance.

## Checking and rebuilding

All runtime data is included. From the Godot project root, check the installed map without rewriting it.

```sh
godot --headless --path . -s tools/check_sado.gd -- --surfaces --builder --ram --quality=potato
```

The optional `--ram` check runs the game’s Destroyer contact handler on a temporary copy of the map. It checks eight collapses including a shop and a civic wing with fitted fronts, a resistant tower, a wired pole, a crossing signal and rubble capacity. It compares local route updates with a full grid rebuild. Omit `--headless` to verify renderer data for the moving facade, wires, dust and wrecks. These checks do not run a battle or measure frame rate.

The `--surfaces` audit checks for duplicate road and city triangles. It also checks the forecourt markings against the loaded pavement. The current layout gives 10,168 samples between 64 and 66 mm above the concrete. The separate `--bldlod=break` debug view removes an example building in each group for visual checks.

For a separate visibility sweep, add `--bldlod=audit`. The Potato sweep checked 130 groups at 687,440 positions per pass, first intact and then with one building down per group. The distance checks found no gaps or double-drawn building models in either pass.

For a visual regression check, view the bay market from `sado_city` on Potato. The camera offset in the capture tool’s start frame is `[16,16,302]`, looking at `[-100,5,80]` with a 64° field of view. The buildings on the right should remain visible as the camera moves 24 m either way along the avenue. At the old transition the cars and shadows remained while the houses disappeared. The Sado town batches now share exact cutoffs with no hysteresis between models.

To regenerate just the city plans, run `python tools/gen_sado.py --towns-only`. This leaves the terrain and mission markers intact.

For a terrain rebuild, put the two compressed Skadi tiles [N37E138](https://s3.amazonaws.com/elevation-tiles-prod/skadi/N37/N37E138.hgt.gz) and [N38E138](https://s3.amazonaws.com/elevation-tiles-prod/skadi/N38/N38E138.hgt.gz) in a scratch directory. Substitute that directory for `<tiles>`. Python needs NumPy and SciPy. The optional chart also uses Matplotlib.

```sh
python tools/gen_sado.py "<tiles>"
godot --headless --path . -s tools/check_sado.gd -- "--survey=<tiles>/sado.raw"
python tools/sado_chart.py "<tiles>"
```

The first command rewrites the two city plans and zone JSON. The second bakes height, cover, beach and points, then tests the zone. Use this survey-aware command for Sado. The generic zone generator creates procedural terrain. The last command writes `sado_chart.png` in the scratch folder for review before copying it here.

## Terrain credits

[Mapzen Terrain Tiles on AWS](https://registry.opendata.aws/terrain-tiles/) accessed on 20 December 2026. Global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey. Global ETOPO1 terrain data from the U.S. National Oceanic and Atmospheric Administration. See [Tilezen source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md).
