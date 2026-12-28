# Black Marrow · Codex Hive Spire

Open **Developer Menu → Debug Scenes → World / Terrain → Codex / Hive Spire** or double-click a launcher at the project root. All three starts use the same collision field and connected routes. The debug presets run outside the campaign with no save or payout.

| Start | Launcher | Objective |
| --- | --- | --- |
| Full Descent | `Black Marrow - Codex - Full.cmd` | Fly from the landing shelf to any perimeter cut. Kill the Superior with the wing or other pilots. |
| Orbital Drop | `Black Marrow - Codex - Orbital Drop.cmd` | Ride the standard orbital descent to the landing shelf, then fly Full Descent. Enter skips to touchdown. |
| Tunnel Only (Solo) | `Black Marrow - Codex - Tunnel Only.cmd` | Begin alone, about 197 m below the landing shelf in the southeast passage. Shoot through the sealers and destroy the Superior. |

[Launch](../../deliverables/hive_spire/Marrow_Orbit.png) · [Separation over the crater](../../deliverables/hive_spire/Marrow_Drop.png) · [Touchdown](../../deliverables/hive_spire/Marrow_Landing.png)

Use the same Orbital Drop launcher on each machine for a network flight. The host controls the skip. The standard operation controller waits for the wing at launch and touchdown. The tunnel director and defences stay paused during insertion. By default, offline flights use four TSFs. Slots five through eight are reserved for human pilots. Pass `--no-drop` to start on the rim.

The solo run has no AI wing or surface attacks. It has 170 pooled BETA, four smaller ambushes and longer quiet intervals. Destroying the Superior marks **Hive silenced** and shows elapsed mission time. The simulation continues. Press F9 to retry or Esc twice to leave. The other three presets inspect the rim, nursery and core.

[Surface](../../deliverables/hive_spire/surface_plan.png) · [All tunnels](../../deliverables/hive_spire/floor_plan.png) · [Six depth bands](../../deliverables/hive_spire/level_plans.png) · [Two vertical projections](../../deliverables/hive_spire/depth_sections.png)

## The descent

![Route card from the baked BETA graph](hive_spire_routes.svg)

Twenty clusters of fractured plates break up the surface. Twelve shallow cliff burrows release nearby BETA in bursts. The host runs one burst at a time from the existing pool. These burrows end inside the cliff. Only the four open ramps lead underground.

The solid spire sits in a shallow depression. The four entries lie 1.87–1.89 km from its centre. Their nearest open edges are about 1.4 km from the outer plates. The marker picks the nearest entrance as you move around the rim. The southern pair circle the buried foot. The two northern cuts enter behind them, joining the same passages below ground. Follow the diamond down through the rock. You can take either branch. The marker follows once you commit. Each approach has its own living gate. The 13 gates cover the whole network, with at least six to breach on the way to the core. Outer irises have a calcified, sandstone-coloured rim. Deeper ones have more folds and blue vessels. When the marker changes to **Fire to breach**, shoot the membrane until it retracts. The same breach opens the route for BETA. Check the roof for Tanks. A crouch precedes the leap. Breaking through a seal is a good time to regroup.

* The first split leads through shale on the west or a wider curve to the east. Both feed the basin, where two long intake beds feed crushers and rows of storage sacs. The outer west bypass skips that chamber and rejoins at the narrows.
* After the climb on the west side of the narrows, drop more than 220 m between the pillars. Beyond the long turn, two routes lead into the suspended nursery. Stay low under the glowing tissue. The south passage winds back under the upper galleries.
* Both arms rise after the last fork, then pitch steeply down into the core. The Superior occupies the central column under the impact site. The boss bar appears in the chamber. Destroying the Superior completes the debug mission. The simulation continues without a campaign payout or extraction screen.

[Upper excavation](../../deliverables/hive_spire/Excavation.jpg) · [Transition](../../deliverables/hive_spire/Transition.jpg) · [Lower gallery](../../deliverables/hive_spire/Lower_Gallery.jpg)

The shallow banks have folded earth, broken rake marks and clods. Below 440 m the walls transition into repeated arched recesses, cords and ribbed channels. The change is complete near 1,110 m. Both reliefs are projected onto the existing voxel walls, leaving the floor and collision field unchanged.

## The living factory

[Watch the 44.5-second Godot tour](../../deliverables/hive_spire/Black_Marrow_Descent.mp4). This is a sequence of camera cuts. Distances below follow the shortest graph route from the southeast lip through the processing basin, with floor depth measured from the landing shelf.

| Landmark | Route distance | Floor depth | What to look for |
| --- | ---: | ---: | --- |
| First fork | 2.67 km | 246 m | Dry rock and a closed, contracting seal on the way in |
| Basin | 4.61 km | 447 m | Staggered feeding cycles and pulsing growth vats |
| Narrows | 5.84 km | 647 m | The bypass rejoins before the climb and drop |
| Long turn | 7.79 km | 942 m | Vascular walls and increasingly blue light |
| Nursery | 10.13 km | 1,228 m | Suspended glands, moving filaments and small corded pods |
| Last fork | 12.94 km | 1,595 m | A return gallery below the earlier passages |
| Superior | 15.82 km | 2,028 m | Breathing shell and moving light under its surface |

Each feed bed carries six loads. The muscle under a load pushes it up into the crusher, where the two sets of jaws rotate in opposite directions and contract. Each line cycles every four seconds, with a 1.88 second offset between them. UV.y packs the motion group in increments of two, retaining the longitudinal weight within each tube. Both mesh levels use the same phase. The work runs on the GPU with no per-load simulation or network packets. Exact cycle timing is local to each client. Loads, moving teeth and wall pulses are visual. The fixed collision envelopes, navigation and host-controlled gate state remain authoritative.

For an offline 24 fps capture, add `--spire-film=<absolute-output-folder>` to the windowed full descent audit. Run with `--fixed-fps 24` on the engine side and `--spire-shot=breached --spire-paths --quit=63` on the game side. The capture writes 1,068 numbered JPEGs plus four approach checks before the gate and path tests. Use an empty output directory.

## The Superior

[Watch the cockpit tear open with sound](../../deliverables/hive_spire/Black_Marrow_Torn_Open.mp4) · Classic at 00:00 · Lore at 00:15.5

A lethal grab or final breach starts a five-second cockpit collapse. Classic loses its individual displays. Lore loses retinal projection, exposing the inner hull. Six fine tendrils curl over the split edges of the front display or liner. They peel the two sides apart in stages before the larger hooked arms force their way through. The pilot screams on the first hard pull, using the in-seat voice pool and the Voice Acting setting. The sound cuts out at signal loss. Disabling death scenes skips the collapse. Escaping or surviving the damage keeps the TSF in play.

The offline recording starts with 23 torso HP and invulnerability disabled so the first hit leaves 11 HP. To reproduce it, run the cockpit reel with `--spire-seat --spire-fatal --death-scenes=on` and either `--ck-layout=classic` or `--ck-layout=lore` at 30 fps. To test immediate death and survivable damage, add `--spire-fatal-test --death-scenes=off` to the solo dodge test below.

[Watch from inside the TSF](../../deliverables/hive_spire/Black_Marrow_Under_Strain.mp4) · [Hook and fracture detail](../../deliverables/hive_spire/Marrow_Hook_Pull.jpg)

The first hold runs to completion. On the second hold the pilot alternates strafe to free the machine. This offline capture stages the attacks with invulnerability on and uses the classic cockpit, live HUD, mission damage timer and normal escape input. The exterior view below predates the hooked clubs.

[Watch the sweep, breach, wing rescue and strafe escape with sound](../../deliverables/hive_spire/Black_Marrow_Breach.mp4). This is a staged Godot capture with an invulnerable test pilot. The camera follows scripted attack selections and real hit, weapon and input handling. The sweep and rescue impacts play at half speed. Lighting views begin at 00:26.

The [BETA class reference](https://w.atwiki.jp/wiki9_alternative/pages/9.html) distinguishes ordinary hive reactors from the Heavy Brain that communicates with them in the Original Hive. That source and a [second account](https://plan13th.blogspot.com/2011/10/blog-post.html) list its dimensions as unknown. This mission uses a standalone, smaller interpretation of the supplied Tier 6 image. The 135 m dome is solid and takes damage. The sensory stalk rises to about 183 m. Those dimensions and the two attack patterns are gameplay choices.

[Coiling](../../deliverables/hive_spire/Marrow_Coil.jpg) · [Scale beside a TSF](../../deliverables/hive_spire/Marrow_Scale.jpg) · [Constricting grip](../../deliverables/hive_spire/Marrow_Grip.jpg)

The chamber has nominal spans of 1,640 by 1,776 m and a height of 795 m. Its long axis is offset toward the entry to preserve rock behind both final gates. The electronic warning follows the pilot inside the chamber. Use `--spire-audit --spire-dodge-test --invuln --quit=75` with the offline solo preset to check missed attacks, a boost-distance break, alternating input, sustained input and the host contribution rules. Use `--spire-audit --spire-wing-test --invuln --quit=48` on the offline full descent to test an AI rescue, two Type-79 cuts and a kill during a hold.

Fire into the shell. A real round contacting its voxel surface removes 20 HP. The starting budget is 12,000 HP for one pilot plus 6,600 per additional human, up to 58,200 HP for eight. The boss alternates two prehensile arms and attacks faster below 45% HP. Watch the brackets around the attacking tip.

* **Incoming sweep** gives a 1.22 s wind-up. The arm locks its aim 0.35 s before the swing. Move across the sweep path or use cover. A flexible pad sweeps across the last target position in 0.57 s. Each TSF that comes within 19 m of the moving pad takes 24 torso damage once per swing. The blow throws machines sideways and stuns grounded machines for 0.96 seconds. Spread out before the swing.
* **Coil lock** takes 1.85 s. The arm winds up and flashes amber. Move off the locked point during the last 0.35 s or the 0.46 s lunge. A grab within 18 m does 12 initial damage. The coil pulls against unpowered lateral motion as orange filaments work into the TSF’s armour seams. At 3.6 seconds the breach deals 44 more torso damage. All damage values are before defence.
* **Break free** by reversing strafe direction four times, landing two active blade strokes or combining the two. Holding a direction or a guard gives no repeated credit. Boosting over 44 m from the locked point or breaking sight also releases the machine.
* **Cover a teammate** by firing eight rounds into the Superior’s solid shell. Each hit contributes one eighth of the escape meter. Nearby AI wingmates can fire a rescue burst at the loop from within 130 m if their rifles are loaded, in arc and clear of rock. The hold ends immediately when the escape meter fills or the Superior dies.

Each arm uses a smooth spiral and a travelling release. The flared club has two rows of hooked suckers, smaller outer cups and a flexible web. It turns its gripping surface inward on contact. Clients reconstruct the movement from the Hive events. The host resolves attacks and HP on the Hive defence channel. Guests batch shell contacts at 0.12 s intervals. Use matching builds. The host checks the sender, shell position, range, sight and shot budget. The original Hive's eight tails remain the default outside this map.

When the local TSF is held, the head sensor shows a coil wrapping around the rim. Two barbs catch at separate points. The arm stretches away from each planted tooth, and the glass bows under each pull. Fine tendrils trace the same branching paths used to draw the cracks. The pilot hears metal straining through the hull and feels the blows through the cockpit's shake setting. The marks disappear on release. The mesh moves with the hull so the pilot can look around it. These effects are cosmetic and use the normal grab timer. Other pilots see the external arm and filaments. Recreate the two takes in Godot Movie Maker at 30 fps and 1920×1080 with the full descent debug scene, `--ck-layout=classic --cockpit-view=new --invuln --spire-audit --spire-audio-test --spire-seat --spire-reel=<output-folder>` after the engine's `--` separator. Create the output folder first.

## Lighting and sound

[Lower tunnel walls](../../deliverables/hive_spire/Marrow_Ducts.jpg) · [Approach to the nursery](../../deliverables/hive_spire/Marrow_Nursery.jpg)

In the long lower passages, raised longitudinal folds divide dark green muscular tissue into bands with recessed pores. The ribbed chambers return at the nursery and at the core. Run `python -B tools/spire_relief.py` to bake the three surface layers, and `python -B tools/spire_crown.py` for the crown and hooked club. The updated `hive_spire_relief.bin` contains three 1024×1024 RGBA layers and requires the matching map script.

[Upper passage](../../deliverables/hive_spire/Marrow_Light_Upper.jpg) · [Brood approach](../../deliverables/hive_spire/Marrow_Light_Deep.jpg) · [Core](../../deliverables/hive_spire/Marrow_Light_Core.jpg) · [Breach](../../deliverables/hive_spire/Marrow_Light_Breach.jpg)

The open wasteland retains daylight. Underground the headlamp picks out rough banks in a narrower cone. Amber pools mark upper seals and the presses. Teal light follows the lower membranes, brood sacs and the back of the core. Two short-range, shadowless lights pick out the plinth. Each active hold uses one instanced bundle of twelve filaments and a small orange light that goes out on release.

The outer apron is a flat, wind-scoured waste. Three scattered outcrops break the horizon in the sky pass. Enter a cut to hear rock air, breathing and calls from nearby burrow positions. Deeper in, the pulse accelerates and the nursery rustles. The two presses share their audio clock with the jaw and floor shaders. Killing the Superior fades the living layers.

The 12 ElevenLabs SFX v2 takes used by this level are listed in `tools/spire_cues.json`. Raw takes live under `sound-inbox/sfx_gen/black_marrow_*_1.mp3`. Run `python -B tools/spire_audio.py` from the project root to rebuild the 32 kHz bank offline. The bite is mixed into the press, yielding 11 PCM streams in `data/zones/hive_spire_audio.bin`. Include this file with the other zone binaries. Gameplay uses the World bus and requires no API key.

## Flying together

All machines need the same Godot project and baked files. Use the game's direct launch from the project directory. For example, for a flight of eight, run the following on the host.

```bat
"Black Marrow - Codex - Full.cmd" --host --wait=8 --timeout=240
```

Each joining pilot uses the same launcher with the host's LAN address, for example `"Black Marrow - Codex - Full.cmd" --join=192.168.1.20`. Change the host's wait count for a smaller flight. This uses the existing test lobby and eight-slot network protocol. Full Descent offline gives the pilot three AI wingmates. The launcher sets the join limit with `--wing-size=8`.

The host's director uses small, medium and large burrows, changes pressure with pilot count and recent damage, and answers rushing or stopping at a seal. Four fixed ambushes supplement a reusable pool of 354 BETA. Tanks use the voxel graph's wall profiles and the existing leap and latch system. Remote machines receive the game's nearby swarm snapshots. The terrain, section visibility, scattered shale and fine hanging filaments are local. No map stream or per-pilot terrain generation is required.

## Build and check

Run `python -B tools/gen_hive_spire.py` with the dependencies for `tools/gen_hive_voxel.py` (NumPy, SciPy, scikit-image and the compression and mesh dependencies of `hive_slim`). The generator uses that module's carve, graph, navigation and pack functions in its own process. It writes the nine `data/zones/hive_spire_*` files and regenerates the route card. Do not launch this zone during a bake. The 4 m voxel field is static. A shared double-sided iris mesh takes its opening animation from the standard host-controlled sealer. Its throat contracts through the wall thickness, leaving a hollow ring after a breach. The chips and threads use section-culled MultiMeshes. The meshes have three distance levels and precomputed per-section visibility. Fine drooping threads are cosmetic. The support glands and spire scales are solid. The 15 cm brain pods hang on threads in banks of 192 and use three mesh levels. The procedural factory meshes share the established collision envelopes, so teeth and other fine details are cosmetic. Run `python -B tools/spire_survey.py` with Matplotlib installed to regenerate the four plans.

For the built-in path, floor and shot tests plus the spawn and query checks, run the following from the Godot project with a Godot 4.7 executable on PATH.

```bat
godot --headless --path . --fixed-fps 30 -- --debug-scene=hive_spire --voxel-test --spire-audit --quit=10
```

The voxel test opens all sealers. For closed and open gate views, replace `--headless` with `--windowed`, `--voxel-test` with `--spire-paths` and `--quit=10` with `--quit=29`. Add `--spire-surface-test` for an offline scripted encounter at the first burrow. This renders twenty-one views under `deliverables/hive_spire` before testing paths. Use `--quit=34` when including the burrow encounter. To capture a single view, use `--spire-audit --spire-shot=superior --quit=6` in a windowed full descent. Replace `superior` with another shot name as needed. Run `python -B tools/spire_measure.py` to verify entrance distances, shortest routes and seal coverage on the packed field. Use `--hive-director-log` for pressure changes. The optional `--tunnel-swarm-log` shows leap counts, though its wing-target debug print can report recursive dictionaries during combat. The query timing measures only floor, collision and ray queries in one process.

For a contact test at the first fork, replace `--debug-scene=hive_spire` with `--debug-scenes-file=res://tools/spire_stress.json --debug-scene=spire_stress`. It starts a fixed ambush and shortens the director's intervals. `--spire-audit` also times encoding nearby BETA for seven receivers if enemies are active. This measures packet construction only. To check actual replication, use the same test preset on host and clients with `--tunnel-net-test` in a private test. This test automates shots and a hit. Keep it off for regular play.

For a solo smoke test, use `--debug-scene=hive_spire_solo --invuln --spire-audit --quit=16`. The audit checks for a covered start with no wing, moves the pilot to the first fork to trigger contact, then to the core to check the boss objective, the last 20 HP and the killing shot. This skips normal flight. Do not pass the audit flag for regular play.

For a scripted encounter and isolated sound capture, run the full preset windowed with `--spire-audit --spire-audio-test --invuln --quit=48`. This moves the camera, opens a gate, then moves the pilot to the core, fires test rounds and verifies both attacks and the kill. The offline capture writes to `deliverables/hive_spire`.

## Checks on 24 December 2026

The four shortest routes on the BETA graph run 15.18–15.83 km. The core floor sits 2,028 m below the rim. Each disc covers its flight opening in the 2 m cross-section test.

Godot 4.7.2 passed 78 paths among 13 waypoints, 2,348 BETA graph samples, 32 formation placements and 12 burrow exits. Of 132,784 navmesh vertices, 111 required hull correction of at most 2 m. All 13 gates cover their apertures. In the headless skip test, eight floor, collision and ray queries took a median 42 µs per batch and p95 of 80 µs. The four-machine flight completed both the full insertion and the skip at the same ground height. A live eight-human network flight was not tested.

The solo smoke test started with no wing under cover at Y = −159.27 m. It recorded 26 active BETA at the first fork and the original recon marker at the core before the boss update. The scripted jumps skip normal travel. In a separate headless ambush with 45 BETA active, the median time to encode snapshots for seven simulated receivers was 0.331 ms, totalling 5,138 bytes per update. This excludes transport, latency and client processing.

### Surface and tissue materials

The terrain, growth meshes, gates and Superior use a common material library specific to Black Marrow. The three 1,024 px tileable materials represent fractured stone, worn cuticle and soft tissue. Red and green encode slope, blue modulates the pigment, and alpha stores wear or vessel coverage. Each prop also has a 32-direction accessibility bake. The vertex shader decodes this from the fractional part of the material tag. The fourth texture stores contact shadows in separate channels for the surface, intake hall, nursery and core. Movable and destructible props are excluded from this floor bake.

To bake just the wall reliefs or the sensory crown, run `python -B tools/spire_relief.py` or `python -B tools/spire_crown.py`. Both scripts are also called by the full bake. The wall images add two layers to the existing texture array. The crown is a single indexed mesh. The two gripping pads share one mesh, and each uses its own grip animation.

Run `python -B tools/spire_growth.py` to regenerate the material maps and all 21 mesh variants in `hive_spire_growth.bin` from the existing layout. The full zone bake also runs this step after placing the machinery. The HSG2 file and the matching map script must be deployed together. The animated file is 18.8 MiB, including 16 MiB for the four raw images. Godot builds mipmaps once at load. Additional plates, teeth, roots and tendrils are visual detail within and around the existing collision shapes.

[Material pass measurements](../../deliverables/hive_spire/materials_benchmark.csv) compare the common 18 camera positions and list the three extra inspection shots separately. Average primitives rose by 1.24% from 381,232 to 385,964 and average draw calls rose from 319 to 321. The median of the 18 per-view median intervals was 16.67 ms before and 16.68 ms after. These are timed camera views with fixed stepping. Live combat, HUD and effects can change the counts. The final material pass cleared the 78 route tests, all 12 surface burrow checks and all 13 gate checks.

[Cliff burrow](../../deliverables/hive_spire/emergence.png) · [Processing hall](../../deliverables/hive_spire/factory.png) · [Crusher](../../deliverables/hive_spire/intake.png) · [Vats](../../deliverables/hive_spire/vat.png) · [Inner iris](../../deliverables/hive_spire/inner_seal.png) · [Pod detail](../../deliverables/hive_spire/brain_pods.png) · [Superior](../../deliverables/hive_spire/heart.png)

### Render and CPU checks before the material pass

[Per-view results](../../deliverables/hive_spire/benchmark.csv)

The same 18 camera positions were sampled before and after the visibility, mesh distance and pod changes. Both runs used Forward+, 1440 × 900 on an RTX 4090 with `--fixed-fps 30 --disable-vsync --spire-audit --spire-surface-test --spire-paths --cpuprof --cpuprof-all --tunnel-sec-log --quit=29`. Counts include the rest of the scene and moving enemies. The seven exterior views and eleven tunnel views are equally weighted within each group.

| Metric | Before | After |
| --- | ---: | ---: |
| Mean surface primitives | 570,132 | 452,242 |
| Mean surface draw calls | 523 | 441 |
| Mean underground primitives | 416,732 | 336,043 |
| Mean underground draw calls | 242 | 242 |
| Nursery primitives | 511,706 | 311,614 |
| Median surface tile switch after initial load | 2.797 ms | 0.004 ms |
| Median underground tile switch | 3.978 ms | 0.522 ms |
| Mean hive tunnel CPU time per rendered frame | 0.113 ms | 0.044 ms |
| Mean tunnel swarm CPU time per rendered frame | 0.186 ms | 0.186 ms |

Median sampled frame intervals stayed near 16.7 ms. Fixed stepping, camera jumps, live combat and PNG writes make this unsuitable for estimating gameplay FPS. The scripted full run reported 45 retained ObjectDB instances and four resources at exit. Eight networked pilots and a full human playthrough remain unverified.
