# Sado Island · Mission Builder handoff

Tested 20 December 2026 in Godot 4.7.2, from the development checkout.

Open **Developer Menu → Mission Builder → Choose Map → Sado Island → Sado Island → Edit Map**. The first selection is the map. The second is a blank operation which starts Taka Flight on the Kuninaka reserve pad. On the mission board it is on the CUSTOM MISSIONS tab, under OPEN MAPS (since 0.7.11). Choose Units to add forces and Events to set their orders, objectives and ending. The stationary buses and ferries are scenery. A live evacuation still needs mission logic.

| Interface | Data |
| --- | --- |
| Game Operations (current Mission Builder) | `ndiv.variant.1`, base `sado_island`, zone `sado`, grade `B`. Put placements and events inside `changes`. [Test operation](../../tools/sado_operation_test.json) |
| Mission Kit plan editor | `ndiv.plan.1`, map `sado`, 29 named positions in [maps.json](../../tools/mission_kit/maps.json). [Two-column test plan](../../tools/sado_convoy_test.json) |
| Manual flight | [Map notes and four starts](sado.md) · [Flight chart](sado_chart.png) |

The editor draws both walls, the ferry piers, intercity roads and city outlines. Zoom in to place units along the avenues and side roads. The following are world coordinates in metres, positive X east, positive Z south. Use numeric pairs in Game Operations. The names are also accepted by Mission Kit plans.

| Location | X, Z | Plan key |
| --- | --- | --- |
| Reserve pad | −35, 3350 | `reserve_pad` |
| Central beach | −5868, 4101 | `landing_2` |
| Outer wall centre | −5604, 3903 | `front_2` |
| Inner wall centre | −5040, 3480 | `front_5` |
| Mano crossroads | −3900, 2625 | `mano_centre` |
| Shelter road exit | −3800, 675 | `mano_west` |
| Shelter | −2200, −700 | `help_1` |
| Orchard turn | −1590, −930 | `orchard` |
| Last line | 2500, −2410 | `help_2` |
| Ferry approach | 3500, −4500 | `quay_road` |
| Three staging lanes | 3850 / 4600 / 5350, −4670 | `extract_1` through `extract_3` |

Use the front markers as deck references. The tops stand at 66 m. For ground vehicles approaching the port, turn off the shore road at the chosen pier's X, Z = −4500. The ferry markers are on the apron.

## Acceptance checks

- The current editor selected the island, opened the map, then launched a seeded placement test with a two-tank group at the last line. The objective event fired. The base stayed off the regular board.
- The builder catalogue and Mission Kit registry matched. Seven templates on Sado passed, and 105 template round trips passed across all maps. The convoy check reached the orchard and the second berth's arrival radius in 83.8 simulated seconds. It had four F-15s, seven tanks and 32 BETA. All events fired.
- The city planner reported zero conflicts across 248 blocks and 1,721 buildings. Collision checks covered two wall lines, eight ramps, the gun road, site clearance, pier decks, three berths and the turning basin. Steepest sampled grade was 6.5%.
- Fixed two overlapping shelter apron faces, six canopy edges and two breakwater corners. The original intercity mesh had 30 triangle centres with less than 25 mm terrain clearance, reaching 134 mm below ground. The terrain-fitting road mesh, gate grading and western turning basin fixed the exposed surfaces. Final checks found zero coincident same-facing box overlaps among 489 site boxes and zero duplicate faces or sub-threshold centres among 702,074 nonvertical city and road triangles. Minimum sampled asphalt clearance was 190 mm in Mano, 178 mm in Ryotsu and 52 mm on connecting roads.
- Reviewed 16 views at 2560 × 1440 with MSAA 4× and TAA disabled. Re-shot Mano and Ryotsu after terrain corrections. Closest checks covered the road seam, kerb, canopy, junction and western breakwater. The geometric checks sample terrain at triangle centres and compare face positions. They cannot rule out every depth or LOD artefact at all camera positions.

## Performance

Intel i5-12400, GeForce RTX 4090, Vulkan Forward+, windowed 1280 × 720 native, MSAA 4×, painterly ground, shadows off, audio driver Dummy, uncapped, VSync off. Fixed seed 1337, 5 s warm-up. FPS and 1% lows are the game's benchmark readings.

| Run | Average FPS | 1% low FPS | p99 frame ms | Worst ms | Mean draw calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| Mano, initial | 67.8 | 40.0 | 20.65 | 43.66 | 526 |
| Mano, revised | 118.6 | 72.3 | 12.78 | 26.38 | 511 |
| Island crossing, initial | 70.6 | 43.3 | 19.98 | 58.66 | 453 |
| Island crossing, revised | 98.8 | 65.5 | 14.26 | 30.45 | 443 |
| Mano contact, revised | 82.4 | 51.8 | 17.94 | 29.48 | 643 |
| Mano contact, final bake 1 | 35.6 | 22.0 | 41.57 | 58.45 | 679 |
| Mano contact, final bake 2 | 37.1 | 21.2 | 41.38 | 63.00 | 668 |

Mano follows the main avenue for 24 s. Crossing accelerates through the island in 48 s to stress streaming. Contact adds 320 requested BETA in four groups, three wingmen and four MBTs along the Mano flight. The revised runs preceded the last two local terrain corrections. Both final contact runs used the corrected bake and identical settings on a shared machine. Other rows have one sample each. Use the results as local samples. The full FPS change cannot be attributed to the map edits.

During the repeat, another Godot instance was present. Its contribution to the timing is unknown. The repeat measured 19.86 ms CPU and 7.06 ms GPU world view. Both final runs dropped below 60 FPS under combat load. The earlier faster sample is not a reliable planning target. Keep wave concurrency adjustable during authoring and measure with the editor and other game instances closed before setting the release budget.

The slowest contact run spent 20.79 ms per frame on the CPU, including 11.95 ms in physics, against 7.04 ms for the GPU world view. Wingmen, models, weapons and swarm processing were the largest measured game sections. The first and second combat tests drew a similar number of primitives (3.94 M and 3.97 M). Active enemy counts differed. Exterior geometry alone does not explain the variation. For a large mission, benchmark again at the peak simultaneous wave and convoy count before setting a frame-rate target.

The port used to spawn 400 ambient vehicles on 37.4 km of lanes, the same as Mano on 149.9 km. Sado now has 103 at the port and 400 in Mano. Distant traffic meshes cull beyond the city radius plus 2.4 km. The simulation continues. The 44 stationary buses use two batches, and the three scenery sites cull separately. Traffic uses its own render-time interpolation. Headless runs skip the HUD texture warm-up. Godot still reports ObjectDB and resource cleanup diagnostics at shutdown.

## Reproduction

From the project root with Godot available on PATH, run the following. Add `--editor` after the last command's double dash to include the editor UI.

```sh
godot --headless --path . -s tools/check_sado.gd -- --builder --surfaces
godot --windowed --path . --resolution 1280x720 --audio-driver Dummy -- --debug-scenes-file=res://tools/sado_audit.json --debug-scene=sado_audit_contact --bench-test --bench-spikes=24 --quality=native --vsync=off --loadscreen=off --mute-radio --chase
godot --headless --path . -s tools/check_sado_operation.gd -- --auto=stand --loadscreen=off --mute-radio
```

Other routes use `sado_audit_mano` and `sado_audit_crossing`. The camera definitions are in [tools/map_shots/sado.json](../../tools/map_shots/sado.json) for [the capture tool](../../tools/loading_art/shoot.gd). The test scenes and fixtures stay under tools and are not installed as player missions.
