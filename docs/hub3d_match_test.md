# Hub 3D match test

Can the lobby's painted hub (`assets/lounge/hub.png`, round-2 art) become a real 3D room that still looks exactly
like the painting? This is a standalone test. The live lobby, `lounge.gd` and the hub layout are unchanged, and
nothing touches multiplayer.

**Result.** In Godot, the 3D room rendered through the solved camera gives the same picture as the target. That
target is hub.png with the PEEPMASTER and jukebox sprites drawn where the game draws them.

| check (Godot 4.7.2, Forward+, windowed) | exact pixels | within 4 levels | mean abs |
|---|---|---|---|
| 1:1 render of the whole picture | **100.000 %** | 100 % | 0.000 |
| follow-camera window at 5 pan positions (picture pixels) | **100.000 %** each | 100 % | 0.000 |
| on-screen 1280x720 at zoom 1.35, `--present=full` | **100.000 %** at all 5 | 100 % | 0.000 |
| on-screen 1280x720 at zoom 1.35, frustum-offset window (default) | 94.5 to 100 % | 98.1 to 100 % | ≤ 0.35 |
| walking pilot, 21 + 33 frames, against the expected depth-sorted composite | ≥ 99.99 % | **100 %** | max 1 level |

The window mode only differs at texel-edge ties: rows and columns where a screen pixel centre lands exactly on the
border between two picture pixels. See pass 5.

Evidence: `docs/media/hub3d/`. The pass log is at the end of this file.

## 1. The camera solve (`tools/hub3d/cam_solve.py`)

The painting is a single perspective view, but it is not a tilted camera:

- Every true vertical is drawn vertical (±0.02 px/px, with no consistent sign).
- The north-south lines converge to a vanishing point far above the picture.

That combination is a **pinhole whose image plane is vertical (pitch 0), with its principal point shifted far above
the picture**: a shift lens. In Godot that is `Camera3D.PROJECTION_FRUSTUM` with a `frustum_offset`.

The solve has two stages:

1. **North vanishing point.** It comes from 53 long north-south edges (wall tops, wall bases, long floor seams).
   They were found by an LSD line detector, filtered by slope, and fitted with a robust least-squares fit weighted
   by length. This gives `cx`, and `cy` (the horizon).
2. **Focal length and camera position.** These come from the floor grid:
   - 649 dense samples of the east-west seams, measured by the model with an integer row index;
   - 286 samples of the north-south seams in three clean runs of 7 tiles, each run with a free X phase (the painted
     columns don't line up across the mats).

   Yaw and roll are fixed at 0: the east-west seams are horizontal to 0.0002 px/px at every row.

**Solved camera** (`assets/lounge/hub3d/camera.json`; 1 floor tile = 1 m, world origin under the camera's line of
sight, X east, Y up, Z south):

| | value | ±1σ |
|---|---|---|
| focal length f | 13833.8 px | 39 |
| principal point (cx, cy) | (780.5, −11571.7) px | (12, 277) |
| rotation | none: looks along −Z, image plane vertical | — |
| position | (0, 306.0, 350.3) m: 306 m up, 350 m south of the picture's centre floor point | — |
| field of view | 6.36° across the 1536 px picture (4.24° vertical) | — |
| image | 1536 × 1024 | — |
| Godot | `PROJECTION_FRUSTUM`, `KEEP_HEIGHT`, near 300, far 420. For a picture window with top-left `tl` and size `w×h`: `size = h·near/f`, `frustum_offset = ((tl.x + w/2 − cx)·near/f, −(tl.y + h/2 − cy)·near/f)` | — |
| Blender (`hub_painting_camera` in `src/hub3d.blend`) | lens 324.23 mm on a 36 mm sensor, shift_x −0.0082, shift_y −7.867, rotation (90°, 0, 0) | — |

**Reprojection error:**

| marked set | n | RMS | median | max |
|---|---|---|---|---|
| north-south structure edges (endpoints) | 106 | **0.52 px** | 0.26 | 1.44 |
| verticals (check only, not fitted) | 96 | **0.41 px** | 0.23 | 1.17 |
| east-west floor seams | 649 | 1.53 px | 0.42 | 6.0 |
| north-south floor seams | 286 | 2.40 px | 1.65 | 5.4 |

The structure is under 1 px RMS. The floor grid is not, because the painting is not one exact perspective:

- Painted tiles vary from 35 to 44 px wide in a single row.
- Fitted alone, the row spacing puts the horizon at y = −5844, where the walls' convergence puts it at −11572.

`camera_solve_data.png` shows every measurement: cyan for the north-south edges, magenta for the verticals, green
and yellow dots for the floor samples.

## 2. The pipeline

```
python tools/hub3d/cam_solve.py . <scratch>     (once: camera.json)
python tools/hub3d/build_all.py                 (target -> layout -> UV sizing -> Blender -> bake -> reference check)
python tools/hub3d/run_godot.py <out> --import --movie -- --walk      (windowed, short, at 1900,600)
python tools/hub3d/evidence.py <out> docs/media/hub3d/window_mode
python tools/hub3d/edge_check.py docs/media/hub3d/edges
```

- **`target.py`** writes hub.png with the hub's prop sprites over it (`src/target.png`). hub_fronts.png is a cut-out
  of hub.png itself, so it adds nothing.
- **`layout.py`** holds the measured blockout: 72 solids, the floor rectangles and the void. Each solid is lifted
  from image measurements through the camera:
  - the bottom row of its front face gives depth;
  - the top row of its front face gives height;
  - the back row of its top gives the back face.

  There are two kinds of solid:
  - **Architecture** is true boxes. The walls *are* painted converging, so the camera makes them lean.
  - **Loose furniture** (tables, chairs, sofa, board, desk, plants, PEEPMASTER, jukebox, pool table, stair pillars)
    is "ray-aligned" solids: the east and west faces lie along the camera's rays. The painter drew furniture without
    the room's convergence, so its outline is an image rectangle. This is the only geometry that lands on those
    edges.

  Levels:
  - room floor 0;
  - north wall 3.64 m;
  - south wall top 1.47 m;
  - outside level −1.17 m, found from the five HANGAR risers (rows taken from a luminance profile).
- **`scene_mesh.py`** turns every face into a quad with its own atlas rectangle. Texel counts come from the face's
  projection, checked with the Jacobian on a 7×7 grid, so the nearest texel centre is always under 0.45 px from the
  pixel centre in x and in y. With that, a nearest-filtered render from the solved camera can only land on a texel
  baked from that same pixel.

  Sizes:
  - one 4096×2048 atlas, 6.9 M texels;
  - the void quad, parallel to the picture, is texel-for-pixel 1536×1024.
- **`tools/blender/hub3d_build.py`** builds the meshes in Blender (Godot axes mapped to Z-up), with materials and the
  painting camera. It writes:
  - `src/hub3d.blend`;
  - `hub3d.glb`, one object per group per atlas, `hub3d_<group>_a<k>`;
  - `src/mesh_dump.json`, the exported triangles that the bake uses.
- **`bake.py`** handles each texel in turn:
  1. Its world point (from the face's own triangle) is projected to a pixel and takes that pixel's colour, nearest.
  2. Texels the camera doesn't see are filled:
     - **Seen** means the face shows at the pixel or one of its 8 neighbours, or lies within 2 cm of the nearest
       surface there (coplanar faces).
     - Hidden floor is patched by whole-tile shifts taken only from plain floor.
     - Everything else is inpainted (OpenCV Telea).
     - Unseen faces get the object's median colour.

  `atlas_and_seen_mask.png` shows the atlas with its seen mask (white).
- **`raster.py` / `soft_render.py`** are an exact software rasterizer. Perspective-correct, nearest. It does the
  bake's visibility and gives a reference render: **100.000 %** against the target.
- **Godot** (`tools/hub3d_test.tscn` / `.gd`):
  - Unshaded `StandardMaterial3D`, nearest, no mipmaps. The atlases are imported lossless with
    `detect_3d/compress_to=0`: Godot would otherwise silently VRAM-compress textures used in 3D.
  - The SubViewport has MSAA, screen-space AA, TAA and debanding off, `mesh_lod_threshold = 0`, and a linear
    tonemap.
- **Panning** reproduces the hub's Camera2D: on the pilot, zoom 1.35, held inside the picture, smoothing 8. The 3D
  camera never moves or rotates.
  - **Default, `window`:** only the frustum offset shifts. The 3D renders the picture window at whole-pixel
    positions into a 950×535 SubViewport. That is drawn as a Sprite2D at the window's position under the lounge's
    own Camera2D transform, nearest.
  - **`--present=full`:** renders the whole picture once per frame, with the frustum fixed, into a 1536×1024
    SubViewport. It is drawn exactly as the lounge draws hub.png, so the 2D stage is identical.
- **The pilot** is the lounge's own ChibiSprite (80×132, outline shader, shadow), rendered into a small 2D viewport:
  - It sits on an upright quad facing the camera, which is frontoparallel because the pitch is 0.
  - The quad is on the camera ray through the feet, 0.4 m in front of them: the lounge's 14 px footprint radius, so
    the shadow isn't cut by the floor.
  - It is scaled so 1 texel = 1 picture pixel at every depth: the same on-screen size as now.
  - It is depth-tested and depth-writing against the room.
  - `tools/hub3d_card.gdshader` blends its semi-transparent pixels in sRGB the way the 2D canvas does, by reading the
    opaque pass as a screen texture.

## 3. The numbers

All figures are from `docs/media/hub3d/*/summary.json`.

**Static camera, 1:1:**
- 100.000 % exact against target.png: mean abs 0, max 0. See `window_mode/full_sbs.png`, `full_diff_x8.png` (all
  black) and `full_crops.png`, 2x crops of the BRIEFING door, HALL OF HEROES, west wall + TV, mess table,
  PEEPMASTER, pool table + OFFICES, the stairs and the sofa corner.
- Against plain hub.png, 99.07 % exact. The only differences are the PEEPMASTER and jukebox sprites, which the game
  draws and hub.png lacks (`full_vs_hubpng_diff_x8.png`).

**Panning:**
- Windows at the NW, NE, SW and SE limits and the middle: 100.000 % each (`pan_*_crops.png`, `pan_*_diff_x8.png`).
- The final 1280×720 screen was compared with Godot's own drawing of the target under the same Camera2D:
  - `--present=full`: 100.000 % at all five positions.
  - window mode: 94.5 to 100 %, max error = the difference between two neighbouring picture pixels. 98.7 to 100 %
    of the differing pixels are whole tie rows or columns showing the neighbouring pixel
    (`window_mode/screen_*_ref_screen_diff.png`: reference | screen | diff).

**Walk:** `walk_window_mode.mp4`, the windowed run recorded with `--write-movie` at 30 fps; frames in
`*_mode/walk_*.png` show 3D | 2D lounge | difference.
- Every frame is 100 % within 4 levels (max 1 level) of the expected depth-sorted composite.
- Against the 2D lounge's "sprite on top" drawing, the only differing frame is where the pilot passes behind the
  west HANGAR stair pillar (`window_mode/walk_21.png`, `full_mode/walk_32.png`). The pillar now hides its legs: the
  real 3D occlusion.
- Behind the mess table and behind the sofa (`walk_09`, `walk_14`), 3D and 2D agree pixel for pixel. With this
  camera (30° to 40° down) the painted furniture is low: a standing pilot north of it only overlaps it with the
  shadow strip below the feet, which stays in front. That is exactly the 2D y-sort.

**Blockout edges:** `edges/`, using `edge_check.py`. Model silhouettes are compared with Canny edges of the target.
- Overall: median 0 px, **82.4 % within 1 px, 88.1 % within 2 px**, 90th percentile 3 px.
- By group:

  | group | within 1 px | within 2 px |
  |---|---|---|
  | stairs | 97 % | 99 % |
  | north | 86 % | 91 % |
  | props | 86 % | 92 % |
  | east | 86 % | 92 % |
  | south | 77 % | 82 % |
  | west | 75 % | 82 % |
  | sofa | 75 % | 80 % |
  | mess | 74 % | 84 % |

- Wireframes: `wireframe_overlay.png`, plus 3x crops of BRIEFING, the mess table and the sofa.

**Performance:** RTX 4090, vsync off, 600 frames, the whole test app including its two evidence viewports.

| | frame time mean | frame time p95 | GPU for the 3D view |
|---|---|---|---|
| window mode | 1.10 ms | 3.3 ms | 0.14 ms |
| full mode | 1.31 ms | 4.5 ms | 0.17 ms |

The scene is 732 triangles. The textures take about 25 to 40 MB of VRAM, uncompressed (lossless):
- atlas 4096×2048;
- void 1536×1024.

## 4. What is NOT a perfect match, and why

1. **The painting is not one consistent perspective.** The look is still exact, because the painting is projected
   onto the geometry, but the geometry has to be "painting-true":
   - **Floor.** Row spacing implies a horizon at −5844 against −11572 from the walls, so rows sit up to 6 px off a
     true grid. Tile widths vary ±3 px.
   - **Furniture** is drawn without convergence, so it is modelled as ray-aligned solids. These are slightly
     trapezoidal in plan: at the sofa, 0.1 m over 1 m.
   - **The NE corridor's side walls** are drawn dead vertical (x 1226 and 1340) where the room's convergence would
     lean them 0.04 px/px. They are ray-aligned too.
   - **The east wall's room face** (GPT's OFFICES rebuild) is drawn about 30 px wide where a vertical 1.5 m wall
     would show 4 px. It is modelled as a sloped (battered) face.
   - **Heights follow the drawing.** The mess table's front face is 4 px, so the table is 0.10 m. Doors are 2.2 to
     2.4 tiles tall. The pilot sprite is about 3 tiles tall.
2. **Edges.** 12 % of silhouette pixels sit more than 2 px from a painted edge:
   - rounded or soft painted outlines (sofa, chairs);
   - multi-part painted shapes modelled as one box (stair pillars, the HALL block, the nooks' trims);
   - plant foliage, modelled as a box.

   These only move where a pilot's occlusion starts. They do not affect the look.
3. **Window-mode ties.** At zoom 1.35 = 27/20, some screen pixel centres fall exactly on a texel edge. The GPU breaks
   those ties per quad, so a window-sized quad can double the other neighbouring pixel there. A sub-pixel nudge fixed
   some positions and broke others (pass 4), so it is not used. `--present=full` is bit-exact.
4. **Hidden-surface fills** are only seen if the view ever changes. With frustum-offset panning it never does. They
   are rough: tile shifts plus inpainting, with the painted shadows around furniture left on the floor.
5. **Not reproduced in the test:**
   - the lounge's dynamic 2D layers: door open sprites, the MISSION WATCH screen, the BETA-BASH cards, the TV;
   - seated pilots, which need their card behind the seat rather than 0.4 m forward;
   - lamp glows, which aren't needed because they are painted in.
6. **The pilot doesn't shrink with distance.** It keeps the 2D size by design; in true perspective it would vary ±4 %
   between the north and south of the room.

## 5. Converting the other rooms

Each painted room (quarters, briefing, office, hall, hangar, offices, classroom) has its own camera and needs:

1. **A camera solve.** Re-run `cam_solve.py` with the room's N-S edges and two or three hand-read seam runs: about
   an hour. Check that the verticals are vertical. If a room shows converging verticals, free the pitch: the code
   supports it.
2. **A `layout.py`-style blockout:** about 30 to 80 measurements per room, half a day each, checked with
   `edge_check.py`.
3. **`build_all.py` as is.** The bake and the exactness guarantees don't depend on the room.

A shared "hub3d room" scene can then load each room's `camera.json` and glb. The room's collision, fronts and seats
can come from the solids' floor footprints instead of hand-measured rectangles: that is the fix for the layout
drift.

## 6. Authoring new props or doors in this pipeline

1. **Model it in Blender** in `src/hub3d.blend`, in real units and on the floor. The room's solids are there; keep
   its height consistent with the painted neighbours. Then add its measured solid to `layout.py`, or build it in the
   .blend and export.
2. **Render a canvas** from `hub_painting_camera`: 1536×1024, Standard view transform. Use a clay or flat render over
   the current hub.png, so GPT sees the exact silhouette and placement.
3. **Paint over it with GPT**, as the hub art was done: an edit of the 4x canvas with a mask round the prop, then
   shrunk back. Reject drift outside the mask, and check silhouette alignment with `edge_check.py`.
4. **Re-bake.** Composite the accepted paint into the target and run `build_all.py`. The paint was made over a
   render from the same camera, so the geometry and the painting agree by construction: no measuring.

For a door's open state, paint a second state the same way and swap or cross-fade the door leaf's atlas region, or
a separate quad with its own texture.

## 7. Recommendation

- **Look.** The 3D hub can be a pixel-perfect stand-in for the painting at the game's camera: proved in Godot at 1:1,
  while panning, and with a walking pilot.
- **Where it pays.** It doesn't change the look at all. Its value is one model that the art, the occlusion and the
  collision all agree with:
  - it fixes the drift between the hand-measured layout and the art;
  - tall solids (pillars, PEEPMASTER, plants) now hide pilots correctly.
- **What it costs.**
  - A measured blockout per room.
  - Geometry that is "painting-true" rather than clean architecture, because GPT's paintings bend perspective in
    places (§4).
  - About 30 MB of uncompressed textures per room.
- **Next step if adopted.** Use `--present=full` for bit-exact screens; window mode for rooms much larger than the
  screen. Then derive the hub's collision rectangles and fronts from `src/layout.json`, and do seated pilots (card
  behind the seat) before wiring it into the lobby.

## Pass log

Pass 0 was the software reference render. Passes 1 to 5 and the final pass were Godot renders: windowed,
`--position 1900,600`, `--quit-after`, then compared with the target.

| pass | 1:1 exact / within 4 / mean abs | panning | walk | worst regions → what changed |
|---|---|---|---|---|
| 0a (software) | 99.924 % / 99.971 % / 0.0046 | — | — | Worst: NW poster nook, archive, east wall OFFICES, west wall: sheared faces where texel sizing by edge length let the nearest texel drift > 0.5 px. **Fix:** size texels with the projection's Jacobian, sum of \|d/du\| + \|d/dv\| ≤ 0.9. |
| 0b (software) | 99.9915 % / 99.993 % / 0.0011 | — | — | Worst: archive desk side faces. Furniture sides are edge-on: they got 2×2 texels, yet pixel centres fell exactly on them. **Fix:** full-size rectangles for edge-on faces; the rasterizer, like a GPU, skips zero-area triangles. Result: 100.000 %. |
| 1 | 99.933 % / 99.947 % / 0.0085 | windows 99.79 to 100 % | 2D sprite capture a frame off; shadow lighter | Worst: (1216, 448) NE nook plant, and the north wall beside the BRIEFING bay. Coplanar faces of two solids (plant pot vs nook pillar, bay side walls vs north wall) z-fight on the GPU, and the bake had filled the loser. **Fix:** removed the overlaps; the bake counts texels level with the nearest surface as seen. |
| 2 | **100.000 % / 100 % / 0** | windows 100 %; screen vs an idealised nearest formula 50 to 95 % | — | The formula, not Godot, was the wrong reference. **Fix:** draw the window with a Camera2D like the lounge, and render Godot's own 2D reference of the target under the same camera. Pose frozen for walk captures. |
| 3 | 100.000 % | screens 94.5 to 100 % exact; every differing pixel in whole tie rows/columns | ~360 px/frame off the expected composite, max 33 levels: the shadow | The Sprite3D blends in the linear 3D buffer while 2D blends sRGB values. **Fix:** card quad with `hub3d_card.gdshader`, mixing in sRGB with the screen texture. |
| 4 | 100.000 % | tried a −1/256 px nudge to match the lounge's tie-break: SW went 100 → 92.9 %, others mixed | **100 % within 4, max 1 level** | Tie-break depends on the quad, not on a fixed direction: nudge reverted. |
| 5 | 100.000 % | window mode as pass 3; **`--present=full`: 100.000 % at all 5 positions** | 100 % within 4 | Added the full-picture presentation: 3D frustum fixed, drawn exactly like hub.png. |
| final | 100.000 % / 100 % / 0 | same as pass 5 | 21 frames (window) + 33 (full): 100 % within 4, max 1 | Floor fills now copy only plain floor (no ghost chairs). Doesn't change the solved-camera render. |

---

# Phase 2: a modular room (easy to change)

In phase 1 the look was one painting projected over everything. A prop's shadow, and the floor under it, were baked
into the floor and walls, so moving a prop left its shadow behind and exposed the rough fills. Phase 2 keeps the
look and makes it modular.

Note: `docs/media/hub3d/window_mode/` and `full_mode/` hold phase 1's evidence (the single-projection build); the
phase 2 evidence is in `modular/`, `edit_demo/` and `run_around.mp4`.

## The pieces

- **A clean shell** (`src/shell.png`, `docs/media/hub3d/modular/clean_shell.png`): the floor, walls, doors and fixed
  architecture with no loose furniture and no furniture shadows. The room's lighting, the lamp pools on the floor and
  the wall grime stay.
- **36 props**, each its own object `prop_<name>` with its own texture `tex/prop_<name>.png`. They cover the mess
  table and 8 chairs, sofa, armchair, coffee table, mission board, board console, archive desk (with its monitors),
  archive chair, bookshelf, PEEPMASTER, jukebox, pool table, 8 plants, TV, 2 posters, 2 rosters, the clock and the
  2 benches.
  - Each prop's visible faces carry the painted pixels, with alpha (`modular/props_own_pixels.png`).
  - Hidden faces (backs, far sides, sides along the camera's rays) are filled plausibly: inpainted from the face's
    seen texels, or given the prop's front face (mirrored for the back), so a turned or moved prop is never missing a
    side.
- **Each prop's soft shadow** is its own object `shadow_<name>`, parented to the prop: quads 3 mm proud of the floor
  or wall under it, with texture `tex/shadow_<name>.png`. It is a light multiplier, drawn with
  `tools/hub3d_shadow.gdshader` (`blend_mul`, no depth writes).
  - The shadow is the painting's own, pixel for pixel: k = painting / bare room (`modular/shadow_multipliers.png`).
  - So its hard pixel-art edge and the props' contact lines move with the prop, and the shell under it is the bare
    room.
- **Sets** (empties `set_<name>`) group props that move together: `mess` (the table and its 8 chairs),
  `sofa_corner` (sofa, armchair, coffee table), `mission` (board and console), `archive` (desk, chair, bookshelf), and
  one set per remaining prop.
  - Each prop's origin is the middle of its footprint on the floor.
  - In the .blend: collection `shell` (`shell_<group>_a<k>`, `shell_void`) and collection `props`
    (`set_* > prop_* > shadow_*`).
  - The glb has the same hierarchy; Godot binds the textures by name (`objects.json`).
  - Moving a prop or a group is a drag in Blender or a `position` change in Godot.
- **Lamp glows** stay in the shell. None of the painted lamps spills across a piece of furniture. The QUARTERS nook's
  orange band lies on the wall behind the bench, and the bench's own pixels carry the light that falls on it.

## How the shell was made (`tools/hub3d/shell_gpt.py`, `shadows.py`)

1. **The holes.** Every prop's silhouette from the solved camera is grown 12 px round and 12 px more downward to
   cover its painted shadow (3 px for wall-hung pieces). The MISSION BOARD and ARCHIVE signs are kept out of the
   holes: GPT garbles lettering. Result: 382 k pixels, 24 % of the picture.
2. **GPT paints the bare room** in 13 windows, using the lobby helper's exact-integer route:
   - Each window is cut from the current hub and enlarged exactly 4x nearest (2x for the 768×512 mess-table window).
     Every 4×4 block is one game pixel.
   - The holes are filled with a soft inpaint "smudge" for GPT to clean. Flat magenta made GPT invent structures:
     shutters, steps, a sunken T-shaped pit.
   - References: the same window of hub.png (with furniture) and of hub_orig.png.
   - The prompt forbids new objects, lamps, shutters, steps and borders.
   - GPT's edit is shrunk back by box filter, after an affine registration (ECC) to undo GPT's small re-framing.
3. **Drift control by construction.** Only pixels inside the holes are ever taken from GPT. Every pixel outside them
   stays the current hub's, exactly. Drift outside the holes is still measured, and an edit is rejected above
   15 levels mean (`src/shell_gpt_report.json`).
   - Accepted edits: mean drift 2.3 to 9.5 levels.
   - Rejected and re-requested: GPT's first passes with shutters on the walls, a pit and steps on the mess mat, and
     the QUARTERS nook wall turned into floor tiles.
   - Kept edits: `src/shell_gpt/picked/`.
4. **Poisson blend.** Inside the shadow region, a seamless-cloning solve makes the bare room match the painting
   exactly at the region's edge. It follows GPT's detail in the holes and the painting's fine detail elsewhere, so
   GPT's own brightness drift and the props' soft shadows both drop out.
5. **The split** (`shadows.py`):
   - A prop's pixels: its outline, less the bare room seen round and between its parts. For plants, its leaves and
     pot.
   - The shadow: k = painting / bare room where darker.
   - The shell: the bare room there.
   - Composed back (shell × k, props over), it reproduces the painting **exactly** (100.000 %, max error 0).

`build_all.py` runs the rest (layout → shadows → UV sizing → Blender → bake → software check).

## Look check: everything in its original place

Godot 4.7.2, windowed, the solved camera at 1:1, against target.png (`modular/summary.json`):

| check | exact | within 4 levels | mean abs |
|---|---|---|---|
| whole picture 1:1 | **99.82 %** | **99.987 %** | 0.0045 |
| follow-camera windows at 5 pan positions | 99.76 to 99.89 % | ≥ 99.98 % | — |
| on-screen 1280×720 at zoom 1.35, `--present=full` | 99.76 to 99.88 % | 99.96 to 100 % | — |
| walking pilot vs the expected depth-sorted composite (21 frames) | — | ≥ 99.97 % | — |

Window-mode screens add the zoom tie rows and columns described in phase 1.

Crops and diffs: `modular/full_crops.png` (BRIEFING, HALL, west wall + TV, mess table, PEEPMASTER, pool + OFFICES,
stairs, sofa: target | 3D | diff ×8), `modular/full_sbs.png` and `modular/full_diff_x8.png`. At 1:1 and 2x they are
visually indistinguishable.

**Worst regions** (64-px blocks):
- **(640, 64), 1.05 % of pixels over 4 levels.** A one-pixel column where the BRIEFING bay's side wall meets the
  north wall: a texel from the neighbouring face (texel rounding at a face seam).
- **(1344, 448) and (1280, 448), 1 to 2 %.** The NE nook bench's underside. A few dark pixels below the bench's
  measured box remain in the shell as "lighter than the bare room" pixels, which the shadow multiplier cannot
  brighten.
- **Everything else:** up to 0.3 % of pixels, small k quantization (8-bit multipliers in dark shadows).

## Proof of ease: moving things (`--edit-demo`, `docs/media/hub3d/edit_demo/`)

Three edits, each just a node's `position` in Godot (`edits.json`):
- **the sofa corner** (sofa, armchair, coffee table and their shadows) slid one floor tile east (+1 m);
- **the pool table** moved 1.5 m west and 1 m north;
- **the plant west of the BRIEFING door** duplicated onto open floor.

Before and after:
- whole pictures: `before.png` and `after.png`;
- 2x crops: `sofa_corner_2x.png`, `pool_table_2x.png`, `plant_copy_2x.png`;
- every changed pixel in red: `changed_pixels.png`.

The old places show bare floor and mat, with **no shadow and no hole left behind**. The moved pieces bring their own
shadows.

**What isn't clean when moving:**
- **Props painted overlapping keep the overlap.** A prop that overlapped another in the painting carries the bit of
  the other it hid. The SE plant stands in front of the jukebox's foot, so moving that plant alone shows a strip of
  jukebox. Fix: move both, or repaint that prop alone with GPT.
- **Wall-hung shadows.** A prop standing against a wall has part of its shadow on the wall. That decal moves with the
  prop and, moved into open floor, shows as a small dark patch in mid-air: the plant copy's lower left in
  `plant_copy_2x.png`. Fix: drop or regenerate the wall part for props that leave the wall.
- **Plants against the sloped west wall.** `plant_sw` is partly hidden by the battered wall face, and the hidden part
  stays painted in the shell.
- **Flat props.** The props are blocks with the painting on them, so a big turn (more than about 20°) shows their
  flatness. They are fine for slides and small turns.

## Adding, moving or removing a prop: the workflow

- **Move:** in Blender (`src/hub3d.blend`), drag `set_<name>` (a group) or `prop_<name>`; its shadow follows as a
  child. Then export the glb. To make the move permanent in the pipeline, change the prop's numbers in `layout.py`
  and run `build_all.py` instead. In Godot, move the node; the test scene's collision reads the moved meshes.
- **Remove:** hide or delete `set_<name>`. Its floor is already clean.
- **Add a copy:** duplicate the set.
- **Add a new prop or door:**
  1. Model it in Blender in real units on the floor, near the camera's view (`hub_painting_camera`).
  2. Render a canvas from the game camera: 1536×1024, Standard view transform, a clay or flat render composited over
     the current hub.png.
  3. GPT paints over it like the hub art: a 4x crop, a mask round the prop, references for style. Check the
     silhouette (`edge_check.py`) and reject drift.
  4. Add its solid to `layout.py` as a `P(...)` prop and paste the accepted paint into `src/target.png` (a new prop:
     the shell under it is already clean).
  5. Run `shadows.py` and `build_all.py`. Its texture, alpha and shadow are split out and baked like the rest.

## Playable test and the video

`--play`: WASD or arrows walk at the lounge's own speeds (WALK 150 / RUN 270 picture px/s, Shift runs) with its walk
animation and facing.
- **Collision** comes from the 3D model as it stands: the floor object's triangles are the walkable area, and the
  foot of every vertical face of the shell and the props blocks (pilot radius 0.32 m). Moved props collide where they
  now are.
- **The camera** is the lounge's follow-camera (smoothing 8, zoom 1.35, clamped), done by shifting the frustum.

`--run` drives the same code with a scripted input path.
`docs/media/hub3d/run_around.mp4` is that run: 23 s, 1280×720, `--write-movie` at 30 fps, windowed at 1900,600. It
covers:
- past the sofa corner and behind the armchair;
- along the south wall and behind the HANGAR stair pillar;
- round the pool table;
- round the mess table;
- up to the BRIEFING door.

## Performance (modular build)

- **Scene:** 79 objects, 948 triangles, 74 textures (6.5 MB of PNG).
- **Speed:** RTX 4090, vsync off, 600 frames of the whole test app: 1.28 ms mean frame, 4.3 ms p95. The 3D view
  itself costs 0.09 ms GPU.
- **Cost of the props:** the alpha-scissored props and the 36 multiply-blended shadow quads cost nothing measurable.

## Phase 2 pass log

| pass | static 1:1 (Godot / software) | worst → change |
|---|---|---|
| 6a (software) | 84.5 % exact | Props drawn at the wrong place: Blender parenting with a stale parent inverse moved every prop by its set's offset. **Fix:** parent, then restore `matrix_world`. |
| 6b (software) | 98.83 % / 99.13 % within 4 | Shell pixels in front of props (the poster beside the NW wall, the SW plant behind the sloped wall face) had been given to the prop. **Fix:** a prop owns a pixel only where no shell face is in front of it. |
| 6c (software) | 99.29 % | Overlapping shadows (mess chairs) applied only once. **Fix:** every shadow multiplies (blend_mul, no depth writes), and the reference renderer does the same. |
| 6d (software) | 99.71 % / 99.89 % | Hard outlines of props left in the shell (ghost table legs after a move). **Fix:** shadows are the exact ratio painting / bare room, not a smoothed one; props' solids grown 4 px so their painted outline is theirs. |
| 7 (Godot) | **99.82 % / 99.987 % / 0.0045** | Edit demo: the plant copy brought wall pixels with it. **Fix:** plants' pixels = leaves and pot. |
| 8 (Godot) | **99.43 % / 99.998 % / 0.0037** | The Developer's 6 circled areas: see the next section. |

## Shell fix after the Developer's review (6 circled areas)

The Developer circled 6 areas of the clean shell (`docs/media/hub3d/modular/developer_marked_shell.webp`).
`docs/media/hub3d/shell_fix/before_regions.png` and `after_regions.png` show each one at 2x, shell only | with props.
Whole shells: `clean_shell_before.png` and `clean_shell_after.png`.

| circle | what was wrong | fix |
|---|---|---|
| 1 NW corner nook | a sliver of the nook poster left in the shell; the nook's back wall half repainted | the NW wall's solid stopped short of the poster nook, so the poster is no longer "hidden behind the wall"; the nook's back wall repainted by GPT (window w13) |
| 2 QUARTERS alcove top | a band where the roster's shadow and the alcove's edge were half removed | QUARTERS alcove wall rebuilt (below) |
| 3 QUARTERS alcove floor | a bench bar and plant leaves left in the shell | the bench's and plant's pixels that the measured geometry put "behind" the alcove wall now belong to the props (see below); the alcove's back wall rebuilt row by row as a plain lamp-lit panel (`shell_rowfill.py`: GPT kept redrawing the bench and a lighter roster patch) |
| 4 NE nook (PEEPMASTER) | a grey slab/ramp and an unfinished back wall | GPT repainted the nook (w15): a closed rolling shutter at its back, the same as the NE corridor's, and clean floor |
| 5 east alcove | a bench shadow line and a leaf of the NE nook plant | the plant's leaves now belong to the plant (below); the bench's dark under-edge is in its shadow decal (below) |
| 6 SW corner | TV and plant slivers on the west wall, broken wall pieces | GPT repainted the west wall strip (w16); the plant's and TV's pixels belong to them (below) |

**The general cause and fix.** Wherever the measured shell geometry stood in front of a prop, the prop's pixels had
been left in the shell. This covered plants and benches painted over pillars and the sloped west wall face, and the
nook poster over the NW wall. Two changes:
- Such a prop is now pulled toward the camera along the camera's rays: a uniform scale about the camera, which
  leaves its picture unchanged. It moves just far enough to be in front of that wall (0.2 to 4 m; for example
  `plant_sw` 1.7 m, `bench_ne_nook` 0.75 m; listed in `src/shadows_report.json`). All of its painted pixels are then
  the prop's.
- The shadow multiplier now ranges 0 to 2 (stored k × 127 / 255; the shader doubles it). Any painted bit of a prop
  that lies outside its solid, like a dark under-edge or a light rim, moves with the prop's shadow instead of staying
  in the shell.

Plants are now thin upright cards, so the whole painted plant sits on their front face. GPT repaint passes: w13 (poster
nook), w15 (NE nook), w16 (west wall). The QUARTERS alcove (w14) was rejected twice for redrawing the bench, and is
row-filled instead. Pixels outside the repaired areas stay exact.

**Look check afterwards** (Godot, all props in place, `modular/summary.json`):
- whole picture 1:1: **99.43 % exact, 99.998 % within 4 levels**, mean abs 0.0037;
- pan windows: 99.23 to 99.71 % exact;
- walking pilot: ≥ 99.97 % within 4.

Exactness dropped slightly, from 99.82 % to 99.43 %, because the 0..2 shadow multiplier is stored with half the
precision (±1 level). Pixels within 4 levels went up, from 99.987 % to 99.998 %. Worst block: (640, 64), the BRIEFING
bay seam, 0.9 % of its pixels.

`edit_demo/` and `run_around.mp4` are re-rendered with the fixed shell. The playable test's collision takes a pulled
prop's own lowest point as its floor.

---

# Phase A and B: the shell nits, and the 3D hub in the live lobby

## Phase A: the three shell nits

Before/after crops are in `docs/media/hub3d/shell_fix/round3_*.png`; the whole shell is `clean_shell_round3.png`.

1. **The QUARTERS alcove's back wall** was a smeared, streaky code panel. GPT redrew a bench or a lighter
   roster-shaped patch in all four attempts, even when told not to. The wall is now rebuilt from the hub's own
   painting:
   - each hole row is row-copied from the alcove's painted wall in the same row (lamp excluded), so the glow band and
     texture run straight on;
   - the skirting and floor strip come from the east alcove's clean painted ones, at this alcove's brightness
     (`tools/hub3d/shell_rowfill.py`).
2. **The busy west wall below the QUARTERS sign** was repainted by GPT (window w14, drift 2.6 levels; the lane line
   kept): clean wall panels, no TV or plant slivers.
3. **The two dark dots under the mess table's shadow** were spots in GPT's paint. They are cleaned
   (`tools/hub3d/shell_spots.py`), so the table's shadow decal now carries that darkness.

Composite with every prop in place (Godot): 99.43 % exact, **99.998 % within 4 levels**.

## Phase B: the hub in the live lobby

**Nothing in the lounge's own logic changed.** It works in picture pixels as before: positions, seats, doors, NPC
routes, the camera. What changed:

- **The picture** (`scripts/hub3d_room.gd`, `Hub3DRoom`). The hub's 3D room (shell, 36 props, shadows) is rendered
  through the solved camera into a 1536×1024 viewport, once per visit (`UPDATE_ONCE`: the room is static). The lounge
  draws it exactly where it drew hub.png: the bit-exact present mode, with the lounge's own Camera2D panning and
  zooming over it. Every 2D layer sits on top as before:
  - door leaves and the side doors' open crossfade (cut from the painted picture, which is identical);
  - the fronts that draw the table over seated laps, and the PEEPMASTER and jukebox sprites;
  - the BETA-BASH cards, the MISSION WATCH, the TV view;
  - chibis, labels, prompts, chat bubbles.
- **Collision from the model** (`Hub3DRoom.walkable`, `assets/lounge/hub3d/walk_mask.png`, `tools/hub3d/walk_mask.py`).
  It replaces the layout file's walk/block rects for the area:
  - walkable is where the camera sees the room's floor, plus floor hidden behind something south of it (behind the
    HANGAR stair pillars), plus a strip up to each door's gate;
  - blocked is every prop's footprint (its bottom face's picture) grown by the pilot's radius, plus the 2D-only
    MISSION WATCH console;
  - view: `docs/media/hub3d/live/collision_from_model.png` (green = walkable, red = the old rects' outline).
- **Depth.** Every chibi is depth-tested against the room's depth picture (`room_depth.png`,
  `shaders/chibi_room.gdshader`, the outline shader plus the test): pillars, plants, walls and chair backs in front
  of a pilot hide it. This only adds occlusion: the 2D fronts still draw the table over seated laps.
- **`--lobby2d`** (or `[display] lobby3d = false`) keeps the painted hub. Both are in the QA sweep:
  `lounge-lobby-2d` / `lounge-walk-2d`.
- **No NET bump.** Seats, coordinates and area codes are unchanged; the 3D room only changes local collision and
  drawing.

**Evidence** (`docs/media/hub3d/live/`):

- **`live_room_1to1_*`**: the live lobby's 3D picture against the target. **99.43 % exact, 99.998 % within 4.**
- **`lounge_hub3d_<n>_<spot>_2d_3d_diff.png`**: the live lounge at 6 poses, `--lobby2d` | 3D | diff ×8.
  - Within 4 levels or a 1-px tie: 99.1 to 99.9 % (`live_compare.json`).
  - The rest is not the room. The lounge camera's sub-pixel position differs with frame timing (physics
    interpolation; the zoom-1.35 tie rows). The NPCs' TV glow at the sofa pose is random: their seating differs run
    to run.
- **`live_lobby_run_around.mp4`**: the live lobby in 3D with real input (`--lounge-test-runaround`, 21 s). It runs:
  - past the sofa corner and along the south wall, behind the HANGAR stair pillar;
  - round the pool table, the HALL door opening as it passes;
  - into a mess-table seat and up again;
  - up to the BRIEFING door, through it into the briefing room.

**Tests:**
- `--lounge-test-lobby` and `--lounge-test-walk`: **PASS on the 3D hub and on `--lobby2d`**.
- `qa_sweep --groups lounge`: 61 jobs, all OK except two. `lounge-hangar` and `lounge-tour` hit a script error at
  `lounge.gd:5759`: `Livery.PINTLE_NAMES` has no `"dualsword"`. That comes from master's dual-sword CQB work, not from
  this branch.
- `tools/lobby_mp_test.sh` (two pilots online: seen, door, seated, jukebox, quarters, shower): **PASS**.

Fixes made to pass the tests:
- the NE nook's west wall was trimmed to the round-2 widened nook, so the PEEPMASTER is reachable;
- the stairs' landing counts as floor;
- the props' grown margin is taken off their collision, so the pool's south cue spots are reachable.

## Phase C: every other room

The pipeline is per room now: `HUB3D_ROOM` plus `tools/hub3d/rooms/<room>.json`, a blockout module, and the toolkit.
The game picks every converted room up by itself. The recipe, written so separate rooms can go to parallel helpers,
is `docs/hub3d_room_pipeline.md`.

### All 14 rooms, integrated (2026-10-17)

Four helpers converted the other 13 rooms in parallel; their branches are merged and their shared-code changes
unified into one version:
- one near/far rule (room3d.json, written by depth_map.py);
- one test-spots file per room (`test_spots.json`);
- one camera entry point (`tools/hub3d/camera.py`, picking the room's `camera_tool`).

Every room was then rebuilt with the unified code (`python tools/hub3d/build_rooms.py`).

One fix was needed. The bedrooms' "a prop behind a see-through prop owns those pixels" rule (shadows.py, bake.py) had
lowered the match for the quarters, showers, offices, office, classroom and hall. It is now opt-in
(`"see_through_props": true`, the bedrooms only). With that, every room matches as well as before or better.

Live Godot 1:1 is the room's own picture against its painting (`--lounge-test-hub3dshots`). Soft is the software
render. "w4" means within 4 levels.

| room | live 1:1 exact | live 1:1 w4 | helper reported (live w4) | soft w4 (was → now) |
|---|---|---|---|---|
| hub | 99.43 % | **99.996 %** | 99.998 % | 99.879 → 99.996 % |
| hangar | 99.26 % | **99.995 %** | 99.991 % | 99.972 → 99.995 % |
| hall | 99.72 % | **100 %** | 100 % | 99.993 → 100 % |
| briefing | 99.87 % | **99.9997 %** | 99.9997 % | 99.989 → 100 % |
| quarters | 99.60 % | **100 %** | 100 % | 100 → 100 % |
| showers | 99.78 % | **100 %** | 100 % | 100 → 100 % |
| bedroom_1 | 99.66 % | **99.9986 %** | 99.9986 % | 99.999 → 99.999 % |
| bedroom_2 | 99.68 % | **99.9984 %** | 99.9984 % | 99.998 → 99.998 % |
| bedroom_3 | 99.67 % | **99.9983 %** | 99.998 % | 99.998 → 99.998 % |
| bedroom_4 | 99.74 % | **100 %** | 100 % | 100 → 100 % |
| bedroom_5 | 99.70 % | **99.9987 %** | 99.999 % | 99.999 → 99.999 % |
| bedroom_6 | 99.71 % | **99.9993 %** | 99.999 % | 99.999 → 99.999 % |
| bedroom_7 | 99.67 % | **99.9984 %** | 99.998 % | 99.998 → 99.998 % |
| bedroom_8 | 99.74 % | **100 %** | 100 % | 100 → 100 % |
| offices | 99.89 % | **100 %** | 100 % | 100 → 100 % |
| office | 98.90 % | **99.9996 %** | 100 % | 100 → 100 % |
| classroom | 99.55 % | **99.9999 %** | 99.9999 % | 100 → 100 % |

Notes on the table:
- The office's live figure is a few pixels short of its reported 100 %: GPU texel ties on the west wall at x 128.
- The hub's worst block is still the BRIEFING door at (640, 64) (fixed since: "New-standard props: the hub" below).

The walkthrough, real input through every room's doors (`--lounge-test-walkthrough=DIR`, 73 s), is in
`docs/media/hub3d/live/walkthrough_all_rooms.mp4`. Its route: hub → quarters → bedroom 02 (claimed with E) →
quarters → washroom → quarters → hub → hangar → hub → offices → classroom → offices → C.O. office → offices → hub →
hall → hub → briefing.

## Round 2: the OFFICES corridor, the C.O. OFFICE, the CLASSROOM and the WASHROOM (2026-10-17)

### Fixes

Before/after crops: `docs/media/rooms3d/<room>/fixes/` (`shell_*.png` the clean shell, `collision_walk_mask.png` the
collision, `geometry_side.png` a side elevation of every solid).

- **Shell leftovers**, retouched from each room's own painted floor (`tools/hub3d/shell_retouch.py`, config `retouch`):
  - office: the lighter rectangle where GPT filled under the desk (GPT's own tile size and light pool), and the soft
    ghosts in the wide shadow rings (the cabinets' long shadow band, the console, sofa, coffee table and the strip
    under the north wall). The floor there is rebuilt as the painting's tile grid (its measured seams) from clean
    painted cells, keeping only their fine detail; the light comes from the painting's own unshadowed floor round it
    (a quadratic fit, or a high-percentile "envelope" that lifts the shadows out);
  - classroom: the light ghosts at the desks' and chairs' outlines (the exact 135 x 74 px grid, rebuilt the same
    way), and the smudge round the NE poster and clock (each wall row from the plain panel between them; the pillar
    edge from below);
  - washroom: the GPT repair behind the west plant, continued down the wall's own lean from the painted rows above
    it, so the stripe and the tile lines run on with no join.
- **Collision from the model for every prop** (`walk_mask.py`, opt-in per room):
  - `walk.footprint_depth` {prop: m}: an upright card prop (flags, plants, the water cooler, the notice board, the
    classroom's planters) stands on a real base that deep, back from its front face along the camera's rays; a
    negative depth runs forward (the C.O.'s chair: the card is its back, the seat is in front of it, under the desk);
  - `walk.drop_footprints`: a raised top (the classroom's desks and seats) collides where it stands, its outline
    dropped to the floor.
  - Every 2D rect is gone from these rooms' collision but the office's "dead floor" nook.
- **Painting-true heights** (layouts; `blockout.side_wall_sloped`): the south walls are low cut-away walls (66 px at
  their depth, about half a pilot: 1.32 / 1.5 / 1.77 / 0.49 m in the office / corridor / washroom / classroom
  units) with their caps on the painted rows, and the side walls' caps fall from the north wall's height to them
  (a 3D line on the sloped cap still projects to the painted line). Hidden floor behind the south walls went from
  4-5 m to about 1.5 m, and the props along them are pulled far less toward the camera (corridor bench and plant
  4.1 → 1.3 m, washroom west plant 5.0 → 1.8 m, classroom planters 4.7 → 0.9 m, office bookcase 4.0 → 1.1 m). The
  classroom's desks stand at desk height (0.43 of the ~1 m pilot: the painted 6 px edge is the top's thickness, on a
  modesty panel the top hides) and the chairs and stools at seat height, tucked under them as drawn.

### New-standard props: offices, office, classroom, washroom

Every prop, its verdict and what was done. "Redone" = a Blender model rendered from the game camera and painted by GPT
over that render (`tools/hub3d/dress.py`), then a layout solid from the model.

| room | prop | verdict | action |
|---|---|---|---|
| offices | bench (2 seats) | fine | kept (its seats are gameplay) |
| offices | water_cooler | fine | kept; moved to the SW corner in the rearrangement proposal |
| offices | plant | fine | kept |
| offices | notice_board | fine (a free-standing board, drawn steeply) | kept |
| offices | poster_stores, crest_office | fine | kept |
| office | desk (monitors, lamp, papers) | fine | kept; real footprint |
| office | chair_co (her seat) | fine | kept; real footprint (seat forward under the desk) |
| office | flag_w, flag_e | fine | kept; real footprint (1 m base) |
| office | plant_nw, plant_ne | fine | kept; real footprint |
| office | cabinets | fine | kept (a sliver of the old bookcase it carried is cleaned off) |
| office | bookcase | **mushy, flattened against the wall** | **redone**: a low dark-wood bookcase with books, photo, clock and model aircraft |
| office | map_console + screens | fine | kept |
| office | coffee_table, sofa | fine | kept |
| office | crest_frame | fine | kept |
| classroom | desk_1..4 (class seats) | fine | kept; now at desk height |
| classroom | chair_1a..4b | fine | kept; now at seat height |
| classroom | computer_1..4 (E: the CRT) | fine | kept; at desk height |
| classroom | stool_1..4 | plain but readable at their size | kept; at seat height |
| classroom | flag | fine | kept; real footprint |
| classroom | lectern (LectureProjector) | fine | kept |
| classroom | plant_ne | fine | kept; real footprint |
| classroom | plant_sw, plant_se | **mushy (a smeared soft fringe round the leaves)** | **redone**: steel planter boxes with brass trim and ferns |
| classroom | crest, poster, clock | fine | kept |
| washroom | bench_mid (2 seats) | fine (plain slats) | kept |
| washroom | lockers, bench_w | fine | kept |
| washroom | plant_w, plant_se | fine | kept (plant_se moved out of the exit corridor in the rearrangement proposal) |

Hookups unchanged: the C.O.'s seat and card, the 8 class seats, the 4 CRT computers (E), the lectern and its
LectureProjector, the showers / curtains / stalls / basins, the two benches' seats. No seat or coordinate moved.

The OFFICES corridor and the WASHROOM rearrangements (GPT's plans built with 7 + 7 new props; the benches stay):
`docs/media/rooms3d/{offices,showers}/rearrange/` (`*_before_after.png`, per-window crops, `plan.md`). They wait for
the Developer's approval and are not in the rooms yet.

### Match

| room | live 1:1 exact | live 1:1 w4 | software w4 | software w4 vs the previous picture outside the redone props |
|---|---|---|---|---|
| offices | 99.89 % | **100 %** | 100 % | (nothing redone) |
| office | 99.68 % | **99.9999 %** | 99.9998 % | **100 %** |
| classroom | 99.76 % | **99.957 %** | 100 % | **100 %** |
| washroom (showers) | 99.78 % | **99.9999 %** | 100 % | (nothing redone) |

The classroom's live figure is lower than before (99.9999 %): GPU texel ties along the raised desks' thin edges.

### New-standard props: hangar, hall, briefing

Every painted prop of the three rooms looked at in a 2x contact sheet of the picture (2026-10-17). "Redone" means
removed from the painting and replaced by a Blender model rendered from the game camera and painted by GPT over that
render (`tools/hub3d/dress.py`; configs `tools/hub3d/rooms/hangar_dress.json`, models `hangar_dress_models.py`).

**HANGAR** (45 props)

| prop | verdict | action |
|---|---|---|
| cart_nw, cart_ne (the red carts by the gantries) | mushy: soft, smeared, no readable shape | redone: `red_cart` (shelves, castors, handle, toolbox, hose) as cart_nw2 / cart_ne2 |
| reel_nw | mushy: reads as a flat floor decal | redone: `cable_reel` (a wound reel on its stand, the cable run out) as reel_nw2 |
| crates_w_mid, crates_e_mid (rows by the stairs) | mushy: washed out, half transparent | redone: `case_row` (strapped olive / steel / dark cases) as cases_w / cases_e |
| ghost_sw, ghost_se, crate_b1 .. b4 (the foreground row on the picture's bottom edge) | low quality: drawn faded on purpose (out of the room, below the south lane) | kept: their feet are below the picture (no floor to model them on); leftover |
| tsf_desk | low quality (a plain slab) | kept: the lounge's TSF TERMINAL sprite stands on it and covers it |
| cage_nw, crate_nw_blue, console_ne, stack_ne, stack_w1, stack_e1, crate_e_*, cab_e_*, cabs_e_wall, crates_e_pair, crates_e_small, crates_w_green, crate_s1 .. s5, crate_sw, crates_s_e, rack_w, pallet_sw | fine (crisp, in style) | kept; stacks measured crate by crate (edge check) |
| cart_w, cart_e | fine | kept (cart_e slid 28 px west in the dressing) |
| tank_w, tank_e | fine | kept |
| plant_sw, plant_se, plant_s_w, plant_s_e | fine | kept |
| workbench | fine (tools, vice, case) | kept |

**HALL** (21 props)

| prop | verdict | action |
|---|---|---|
| memorial_table, wreath, lilies_* (4), candles_* (4) | fine | kept; the candles' floor reflections are now their glow decals |
| crate_w_big/small, crate_e_big/small | fine | kept |
| plant_w, plant_e, banner_w, banner_e | fine | kept |
| bench | fine | kept (its 3 seats) |
| lantern_w, lantern_e | fine | kept; their floor pools are now their glow decals |

**BRIEFING** (5 props: flag, podium, plant_ne, plant_se, plant_sw): all fine, kept. No rearrangement (as asked).

New props (the rearrangements): the hall's 7 tributes and the hangar's 6 crew scenes, all new-standard (models in
`hall_dress_models.py`, `hangar_dress_models.py`); see `docs/media/rooms3d/<room>/rearrange/plan.md`.

---

# New-standard props: the hub

The hub's round of fixes and new-standard props (2026-10-17). Crops: `docs/media/hub3d/fixes/`.

## Leftovers fixed

| leftover | cause | fix | evidence |
|---|---|---|---|
| BRIEFING door seam, block (640, 64): one column, x 645, rows 85..121, off by up to 100 levels | not the bay's wall: the BRIEFING poster's right edge was measured at x 645.5, a pixel centre, so the GPU and the rasterizer tied between the poster and the wall behind it all down the column | `wall_panel("poster_briefing", 613, 646, 81, 129)`: whole columns and rows | `briefing_seam_before_after.png` |
| row 966, x 560..580 (the west apron's front edge) | the same tie: the apron's top edge at y 966.5 | 967 (both aprons) | `apron_w_row966_before_after.png` |
| NE nook bench: stray pixels | the bench's shadow decal carried the nook's lit pillar edges (x 1302 and 1400: the shell there was GPT's softer copy, and k = painting / shell put the difference in the decal), so a moved bench took two strips of wall with it; its top's back edge was on a half row (433.5) | `shell_keep` in rooms/hub.json (opt-in, shadows.py): the pillar edges beside the bench stay the painting's, outside every prop's outline, so no decal carries them; the bench's top edge on row 437 | `ne_bench_removed_before_after.png` (the room with the bench taken away), `ne_bench_shadow_before_after.png` |

After these fixes (before the props were redone): software and live 1:1 both **99.99975 % within 4** (was 99.9962 %);
the four pixels left are single-pixel vertex ties (x 1337..1339 row 176, x 946 row 208).

## The audit

Every prop in `tools/hub3d/rooms/hub_layout.py` and the 2D sprites the lounge draws over the hub
(`assets/lounge/hub_props/`).

| prop | verdict | action |
|---|---|---|
| mess table + 8 chairs | fine (painted with the room, crisp, the right perspective) | kept |
| sofa, armchair, coffee table | fine | kept |
| MISSION BOARD, board console | fine | kept |
| ARCHIVE desk (monitors), archive chair, bookshelf | fine | kept |
| **pool table** | **off-style**: pure top-down and flat, no apron or legs, no perspective, small | **redone** (new standard) |
| **TV** (west wall) | **low quality**: a blue neon bar standing at the wall, nothing that reads as a TV | **redone** (new standard) |
| PEEPMASTER (sprite, 99x145) | fine: crisp lettering and cans, on-style; drawn front-on with no floor shadow, like the painted MISSION BOARD | kept (use point unchanged) |
| **JUKEBOX** (sprite, 28x58) | **low quality / mis-scaled**: a small brown box with an orange strip, unreadable as a jukebox, no floor shadow | **redone** (new standard, still a y-sorted sprite) |
| 8 plants | fine | kept |
| BRIEFING poster, nook poster, 2 rosters, clock | fine | kept (the poster's edges re-measured: above) |
| QUARTERS bench, NE nook bench | fine | kept (the NE bench's decal and edge fixed: above) |
| `hub_props/tv.png` (22x90) | unused leftover of the 2D lobby build's TV sprite (no layout file draws it) | left as is |
| `hub_props/side_door_*_open.png` | fine (the side doors' open cross-fades) | kept |

## The redone props (`tools/hub3d/dress.py`)

Config `tools/hub3d/rooms/hub_dress.json`, models `tools/hub3d/rooms/hub_dress_models.py` (Blender, dresslib), the game
side `tools/hub3d/rooms/hub_dress_post.py`. The old TV, pool table and jukebox are removed and the new ones added. The
hub is `"dressed": true`; its picture is now `assets/lounge/hub_dressed.png` (`picture_undressed`: hub.png).

- **The TV**: a 2.3 m flat panel with a slim bezel, logo and standby light, on a two-link wall arm from a plate on the
  west wall, a soundbar under it and the cable run down the wall to a box at the skirting. The panel keeps the west
  wall's lean (pitched back 8.3 deg; the wall is never straightened) and is turned 20 deg on the arm toward the room:
  flush on that wall it is a 5 px sliver from the game camera. GPT painted it switched on (a news anchor, a blue glow).
- **The pool table**: 4.35 x 2.5 m (the old one 3.9 x 2.3), mahogany frame and rails, green felt, six leather pockets
  with brass caps, rail sights, four turned legs on a stretcher, the balls racked, the cue ball, a cue and chalk. Its
  footprint grew west and south only, so the SE plant and the NE nook's plant keep their 84 px walkways.
- **The jukebox**: a classic arched cabinet turned 65 deg into the room by the east wall: amber and red light bands
  round the hood and down its corners, the record window, title cards and selector keys, the speaker grille. It stays
  the game's y-sorted sprite: `hub_dress_post.py picture` cuts its painted pixels into `hub_props/jukebox.png`
  (58x90, was 28x58) and leaves the bare room under it in the picture (and the PEEPMASTER out of it, as before).

GPT takes: two per window. The first pair (sent with a style crop of the sofa corner) copied the sofa corner into the
pool window and re-drew the TV window's whole room: rejected. Accepted: the TV (drift 4.1 levels outside the prop), and
the pool table and jukebox window sent with the canvas only (drift 3.3). Crops: `redo_tv_before_after.png`,
`redo_pool_table_before_after.png`, `redo_jukebox_before_after.png`.

**Gameplay hookups, from the models' solids** (`hub_dress_post.py lobby`, `assets/lounge/hub/lobby.json`):
- POOL [1108, 611, 177, 89] (was [1127, 603, 149, 83]); its six cue spots (`stands`) 18.5 px off the long rails and
  25.5 off the ends, as before; the cue room `keep_clear` [1034, 532.5, 325, 246];
- TV [97, 616, 41, 132] (the TV glow and the TV seats' facing: seat 11 faces it 1 deg off), `tv_at` [138, 682];
- JUKEBOX [1379, 734, 46, 46], its use point [1357, 757], the sprite's `at` [1401, 778], h 90.
Seats are unchanged. No NET_PROTOCOL bump: seats and every networked coordinate are the same; these are local prompts
and collision.

**Moving them** (`redo_removable_*.png`: the built room with the prop taken out): the pool table leaves clean floor.
The jukebox's foot and the TV's foot are painted behind the SE and SW plants; those pixels belong to the plants' cards
and stay behind if the jukebox or the TV is moved alone (the old caveat for overlapping props: move both, or repaint).

## The look rule

Outside the redone props (their paint and shadow regions and the old props' places: all but 2.6 % of the picture),
against the previous picture (`fixes/redone_props_match.json`):

| | within 4 | exact |
|---|---|---|
| the new target | 100 % | 100 % |
| software render | **100 %** | 99.88 % |
| live Godot 1:1 | **100 %** | 99.61 % |

Whole picture against the new target: software **100 % within 4** (99.879 % exact, max 4 levels), live 1:1 **100 %**
(99.61 % exact; `docs/media/hub3d/live/live_room_1to1_*`). Live poses, 2D | 3D: `docs/media/hub3d/live/lounge_hub3d_*`
(the north pose's lower figure is the lounge camera's sub-pixel offset between the two runs, not the room).

**Shared code**: `shadows.py` gained `shell_keep` (opt-in per room config; only the hub sets it).

## Seams (2026-10-18)

The Developer's verdict on the round above was that it "added clutter rather than fixing the poor seams". This round
fixes every visible seam in the painting, judged in the live view with all props in place. They were found two ways:
- by eye: the live 1:1 render and the picture at 2x, quadrant by quadrant, also contrast-stretched;
- automatically: the edges of the earlier GPT edits, where a step appears that the original doesn't have. That covers
  hub.png against `assets/lounge/orig/hub_orig.png` (21.8 % of the picture) and the dressing against hub.png.

The tool is `tools/hub3d/rooms/hub_seams.py`, configured by `rooms/hub_seams.json`: the seams with their boxes, kinds
and fixes, plus what was checked and judged not a seam. Each GPT repaint is:
- registered (ECC);
- drift-checked outside its mask (2.97 to 5.27 levels mean);
- pasted with only its broad brightness offset evened out against the painting round it, so nothing is smeared.

hub.png, the dressed picture and the dress tool's dressed.png are patched alike.

| n | seam | fix |
|---|---|---|
| 1 | NW lamp alcove floor: a blurred, hard-edged block | GPT repaint |
| 2 | QUARTERS nook back wall: horizontal streaks, a lighter panel | GPT repaint |
| 3 | NE (PEEPMASTER) nook: a flat wall band, a lighter floor block cutting the lane | GPT repaint (the lane now turns the corner) |
| 4 | west wall by the TV: a horizontal paste edge at y 746 | GPT repaint |
| 5 | strip north of the sofa corner: a brightness step and a doubled grid line at y 545 | GPT repaint |
| 6, 7 | mess mat: ghost blocks, stripes and chair-leg marks left by the old, bigger table | GPT repaint |
| 8 | HALL OF HEROES apron: a smear with no tile grid | GPT repaint |
| 9 | east wall base by the jukebox: a lighter, soft-edged rectangle | GPT repaint |
| 10 | west walkway: a lighter repainted strip with hard edges | GPT repaint |

Evidence is in `docs/media/hub3d/seams/`:
- `seam_<nn>_<name>.png`: before | after, the live view, 2x;
- `not_<nn>_*.png`: places checked and judged not a seam;
- `seams.json`.

Match against the fixed picture: software **100 % within 4** (99.82 % exact), live 1:1 **100 %** (99.53 % exact).


## Seams: offices, office, classroom, washroom (2026-10-18)

The Developer's verdict on the rearrangement round was no pass. The OFFICES and WASHROOM rearrangements stay committed but
are not in the game. This round fixes the seams in the four rooms, in the live view with every prop in place.

Found by eye (the live 1:1 render and the pictures at 2x, quadrant by quadrant) and by an automatic pass: edges the
room's earlier pictures don't have, along the borders of every earlier edit (git history of each picture) and of the
redone props. Fixed in the room's picture (`tools/hub3d/seam_fix.py`, config `seam_fix`): the room's own exact pixels
where they exist (an earlier version of the painting, a wall continued along its own lean, a plain band row by row),
else GPT inside a mask, registered (ECC), drift-checked (rejected over 10 levels) and membrane-blended to the picture
round the mask. Before/after crops (the live view) and `seams.json` per room in `docs/media/rooms3d/<room>/seams/`.

| room | seam | fix |
|---|---|---|
| offices | the lane jogs 4 px at the LOUNGE side door's GPT patch, a pale ghost lane beside it | the lane strip from the painting before that patch (exact) |
| offices | the old LOUNGE plate's remnant beside the sign | GPT (2 takes straightened the lane / smeared blue: rejected; a third kept) |
| offices | streaks under the side door's panel | the panel continued down the wall's lean (exact) |
| office | a brightness step round the new bookcase (the old one's shadow taken out beside the cabinets' kept one) | the painting's own floor and shadow (exact) |
| office | lighter / darker blocks on the south wall's cap | the painting's own cap (exact) |
| office | the west wall jogs at the old bookcase's top | GPT band, membrane-blended |
| classroom | a lighter notch and a hard shadow step round both new planters | GPT ring repaint, membrane-blended (one SW pair redrew the fern: rejected) |
| classroom | dark blotches at the north wall's foot (an earlier floor fix) | rows from the plain wall foot beside them, the grid lines continued up (exact) |
| washroom | none found (checked: the clock edit, the west wall behind the plant, the bench, the SE plant, the fronts) | - |

Match (within 4 levels, against the fixed pictures): live 1:1 offices 100 %, office 99.9999 %, classroom 99.957 %,
washroom 99.9999 %; software 100 % in all four.
