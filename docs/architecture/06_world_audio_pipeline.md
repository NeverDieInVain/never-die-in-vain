# 06 — World, rendering, audio and the asset pipeline

Scope: terrain, props and scenery, weather and sky, audio, the tools and pipelines, and the folder map. Line numbers are from 2026-11-15.
Deeper docs: `docs/graphics_overhaul.md`, `docs/terrain_versions.md`, `docs/zone_builder.md`, `docs/perf_audit.md`.

## 1. Terrain

### `Terrain` (autoload, `scripts/terrain.gd`)
- **The heightmap.** A grid of N = 1025 cells over 32 km (about 31 m per cell), held in `heights: PackedFloat32Array`.
- **The default "corridor" map.** It uses `data/terrain.bin` (from `tools/gen_terrain.gd`) and the analytic highway `road_x(z)`.
- **Every other map is a zone.** Each has:
  - `data/zones/<id>.json`;
  - `<id>_h.bin` (heights);
  - `<id>_map.bin` (RGBA: R = flat, G = farm, B = water, A = forest);
  - `<id>_points.json` (waypoints).
- **The zones** are kitayama, asagiri, coast, dustbowl (and dustbowl_flat, its dead flat test ground), seawall, and hive / hive_naval / hive_trunk / hive_tunnels.
- **Terrain versions** (`--terrain=v1|v2|v3`, `data/terrain_version.json`).
  - v2 lays `<id>_v2.json` and its bins over the zone and adds micro-relief. v3 exists for kitayama and asagiri.
  - A multiplayer client always flies the host's version.
- **`set_zone`** parses the zone, merges the overlays, sets the sea level, roads and shader globals, paints the town ground and paved roads, and loads the seawall tubes.
- **Query API:** `ground ground_surface ground_top normal surface zone_at ground_kind water_depth point points_by_role route`. Runtime edits use `clear_land`, `clear_blob` and `apply_clearings`.
- **Gotcha:** `Terrain.height()` must stay identical to `terrain_height()` in `shaders/height.gdshader*`.

### `terrain_view.gd`
- A geometry clipmap of 7 rings × 96 cells, displaced in the shader from the `height_map` global. The rings follow the camera and morph between levels.
- There are two ground materials, CLASSIC (`terrain.gdshader`) and PAINTERLY (`terrain_pl.gdshader`).
- PAINTERLY adds GPU grass and bushes, `FarmLand`, `FarmItems` and `GroundDetail`. `Sea` is added when the map has sea.

### Graphics options (`Game.GFX`, `scripts/game.gd`; the UI is `gfx_options.gd`)
- **Presets:** POTATO (about 480×270), LOW, RETRO (the default), SHARP and NATIVE. There are about 45 knobs, read with `Game.gfx(key)` and saved in `user://settings.cfg`.
- **CLI overrides:** `--quality= --gfx=key:id,… --ground= --mstyle= --skyfx= --look=`. Test runs never save.
- **`AutoConfigLogic`** is the pure cost model behind AUTO-CONFIGURE. `tools/autoconfig_unit.gd` tests it headless.
- **Adding a knob** touches `GFX`, `GFX_ORDER`, the defaults, the presets, `main._apply_quality`, `gfx_options.gd`, and possibly the AutoConfig tables.

## 2. Props and scenery (`props.gd`, class `Props`, reached as `Game.props`)
- **Load chain.** `main.gd` → `Props.build_parts()` returns 5 steps, with a loading-screen breath between them:
  1. `_build_begin`. The corridor gets industry, trees, a bridge and poles. A zone gets `ZoneProps.new(self).build_a()`.
  2. `_build_zone_b`.
  3. `_build_breakage`.
  4. `_build_landmarks` (`Landmarks.attach`, driven by `data/landmarks.json`).
  5. `_build_end` (front ruins, then clearing the roads).
- **`zone_props.gd`** builds the airfield, the hive and seawall sites, villages and features (town, farp, post, pad, industry), and farms. Then come trees, poles and streets.
  - It is seeded from `zd.seed`, so prop ids match on every machine and the network only sends ids.
- **Destructible buildings.**
  - Each building is a prop id stored in parallel arrays (`prop_kind prop_size prop_hx/hz/yaw/hp broken _prop_mm/_prop_inst …`).
  - `add_building` records a building, and `commit_buildings` turns the groups into MultiMeshes.
  - Damage arrives through `trace_building`, `damage`, `splash` or `break_prop`. `_collapse` then animates the fall, places a wreck and dust, and emits `building_collapsed`.
  - Multiplayer packs breaks with `net_code` / `net_decode`.
- **Trees and poles** share `tree_solids` and a 100 m grid with lazy 12.5 m sub-cells. There are 4 species, each with a classic and a painterly mesh.
- **Building LOD** has three tiers (detail to 480 m, plain, and a one-box far mesh to 9 km), using `visibility_range` with hysteresis.
- **`MeshLod`** builds mid-LOD index lists for the swarm and for `MechModel`.
- **`BuildCache`** stores built output on disk in `user://build_cache/`.
  - The key hashes every input plus the builder's `CODE` constant and its script text. **Bump `CODE` when a builder's output changes.**
  - It is used by ground_detail, farm_items, farm_land and defences. Runs with user args use a separate test folder.
- **Procedural mesh files:** `weapon_meshes`, `defence_meshes`, `ally_meshes`, `base_meshes` and `clutter_meshes`.

## 3. Weather, sky and mission style
- **`Weather`.**
  - The mission JSON `"weather"` is a preset (clear, overcast, rain, storm, dusk, dusk_rain, fog) or an object. `--weather=` overrides it.
  - It handles rain streaks, ash, fog, lightning and thunder, and rain on the hull. The `skyfx` tier sets the cloud layers.
  - It is not networked; every machine builds the same weather from the spec.
- **`SkyStyle`** chooses the CLASSIC or PAINTERLY sky.
- **`MissionStyle`** chooses CLASSIC or PAINTED (6 parts: horizon, clutter, ground, grade, light, material).

## 4. Audio
- **Buses are made in code.** World, pilot-own, MeleeHull, JetOwn and Radio.
- **`Sfx.play(name, …)`** picks a random take from `audio/sfx/<name>_<1..8>.{mp3,wav,ogg}`. It round-robins 24 voices, and a missing sound is skipped silently.
  - Loops use `loop_prime` / `loop_on` / `loop_off`.
  - The specialised players are `GunAudio`, `JetAudio`, `ExplosionAudio`, `LaserAudio`, `flesh_audio` and the baked cockpit audio.
- **`Radio`** reads lines from `data/radio_lines*.json`. The voice clips are in `audio/radio/<id>.*` (about 2,870 of them).
  - Lines queue without overlapping, except urgent ones.
  - Formal lines are assembled from callsign clips.
  - The bus is the "squelch" chain.
  - `RadioStation` plays the "Beta Late Than Never" show, synced to the wall clock.
- **Music.** `LobbyMusic` (lounge playlist and jukebox), `victory_music.gd`, and `audio/music` loaded by path.

## 5. Asset and tool pipeline
- **Models.**
  - Blender Python scripts in `tools/blender/` (about 266 files, run headless). The `*_game_export.py` scripts write `.glb` files into `assets/<category>/`.
  - Meshy AI models come through `tools/gpt-room/meshy.mjs` into `models-inbox/` (gitignored). They are cleaned up in Blender before they reach `assets/`.
  - Third-party models are credited in `CREDITS.txt`.
- **Textures and atlases** are made by `tools/bake_*.py` and `tools/make_*_atlas.py`.
- **The GPT room** (`tools/gpt-room/`, Node, OpenRouter) is a web chat with persistent rooms in `docs/rooms/<id>/`.
  - It has art (gpt-image-2 → `art-inbox/`), sound and Gemini listening, Lyria music, voice and PA agents. MCP tools `room_*` front it.
- **Voice** (`tools/voice/`, ElevenLabs v3) covers line recording, radio treatment and QC scripts. Output goes to `audio/radio` and the other folders.
- **Native build.** `tools/build_native.sh [debug|release|clean]` (SCons + MSVC, godot-cpp pinned). Close Godot first.
- **Launchers.**
  - `Play.bat` runs the game with `--render-thread separate`.
  - `LobbyEditor.bat` runs a browser-based layout editor.
  - `ClothingStudio.bat` opens the clothing studio.
  - `tools/godot_path.sh` sets `$G` to the console Godot exe.
- **Release.** `tools/export_release.sh` builds the encrypted export with a custom template (the key lives outside the repo), verifies it, and zips it to `builds/NDIV_<ver>_win64.zip`.

## 6. Folder map

| Folder | What lives there |
|---|---|
| `scripts/` | All game GDScript (466 files). |
| `native/swarm/` | The C++ GDExtension. |
| `shaders/` | About 271 shader files. |
| `scenes/` and root `*.tscn` | Scenes. `menu.tscn` is the main scene, `main.tscn` is the sortie. |
| `data/` | JSON game data: zones, missions, sorties, radio lines, landmarks, loadouts, characters, cosmetics and more. |
| `assets/` | Models and textures by category. |
| `audio/` | Runtime sound. |
| `tools/` | Pipelines, headless test scripts, the GPT room, voice and Blender. |
| `docs/` | Design docs. **This guide is in `docs/architecture/`.** |
| Ignored by Godot (`.gdignore`) | `art-inbox models-inbox sound-inbox music-inbox video-inbox inbox archive builds deliverables docs recordings shots`. |

## 7. Gotchas
- **Prop ids come from a seeded, fixed-order build.** Changing placement order, the RNG or counts in `zone_props` / `props` / `landmarks` desyncs multiplayer.
- **Both CLASSIC and PAINTERLY paths must keep working.**
- **`Props.staged = true` must be set before `add_child`.** `Props.bare` is static and is reset in `_build_end`.
- **Outside code calls Props' underscore helpers.** `zone_props.gd` and `landmarks.gd` use `_box _prism _quad _tri _fc _obox _strut _wreck_mesh`, so keep those names.
- **API keys come only from the environment or the registry,** never the repo.
