# Converting a painted lounge room to 3D: the per-room pipeline

**Purpose.** This is the recipe for turning one of the lounge's painted rooms into the same kind of 3D room as the
lobby's hub (see `docs/hub3d_match_test.md`). It is written so a helper can take one room alone.

**Status.** All 14 rooms are 3D and live (2026-10-17): the hub, hangar, hall, briefing, quarters, showers, bedrooms 1-8, offices, office and classroom. `--lobby2d` turns them all back to the paintings.

## What "done" means for a room

1. **The look.** Rendered through the room's solved camera, the 3D room matches the room's picture: **≥ 99.9 % of
   pixels within 4 levels**, and visually indistinguishable in 1:1 and 2x crops.
2. **Modular.** The fixed shell is repainted with no loose furniture and no furniture shadows (GPT, drift-guarded).
   Every loose prop is its own object with its own texture and its own shadow decal, so moving one leaves nothing
   behind.
3. **Live at full parity.** The lounge picks the room up automatically and everything works as before: doors, seats,
   terminals, NPCs, remote players. Collision and chibi depth come from the model. The room's own tests pass on both
   `--lobby2d` and 3D.
4. **Evidence:** the match numbers, before/after crops, an edit demo, and a short live video.

## The rooms

All are in the hub lobby; layout files live in `assets/lounge/hub/<file>.json`.

| room (HUB3D_ROOM) | lounge area (key) | picture | layout file | parity to keep |
|---|---|---|---|---|
| hub (done) | lounge | assets/lounge/hub.png | lobby.json | (reference) |
| quarters | quarters | assets/lounge/quarters.png | quarters.json | 8 bedroom doors (claim / occupied / sealed), WARDROBE, washroom and lounge side doors |
| bedroom_1 .. bedroom_8 | bedroom:1 .. bedroom:8 | assets/lounge/hub_bedrooms/*.png (variants; mirrored ones may share a blockout) | bedroom.json `variants` | bed, desk, door; the picture is drawn at scale 0.6 (origin/scale are handled) |
| showers | showers | assets/lounge/washroom.png | showers.json | showers (curtain, steam), stalls (lock, OCCUPIED), basins |
| hangar | hangar | assets/lounge/hangar.png | hangar.json | the TSF bay, the TSF terminal, the stairs |
| offices | offices | assets/lounge/hub_offices.png | offices.json | C.O. OFFICE door, CLASSROOM door, STORES (locked) |
| office | office | assets/lounge/office.png | office.json | the captain's desk, the C.O. |
| classroom | classroom | assets/lounge/hub_classroom.png | classroom.json | desks, 4 CRT computers (E), the lectern and big screen (LectureProjector) |
| hall | hall | assets/lounge/hall.png | hall.json | the wall of names, the memorial flower |
| briefing | briefing | assets/lounge/briefing.png | briefing.json | the screen (projector), the chairs, the podium |

Check each layout file's `tex` before starting. It is the authority for which picture the lounge draws.

## Files per room

- **`tools/hub3d/rooms/<room>.json`**, the config (copy `hub.json`):
  - `room`, `area`: the lounge area, or the key `bedroom:<n>`.
  - `picture`, `original`, `layout_file`.
  - `out`: `assets/lounge/rooms3d/<room>`.
  - `layout_module`: `rooms/<room>_layout.py`.
  - `target_sprites`: true when the layout file has free-standing prop `sprites` to composite into the target.
  - `shell_protect`: rects GPT must never repaint, such as signs and lettering.
  - `walk`: `extra_2d` (2D-only props with collision but no solid), `landing` (solids whose top counts as floor).
  - `camera_tool`: which camera solve `tools/hub3d/camera.py` runs: `cam_solve` (default; a converging painting),
    `cam_parallel` (a painting without convergence: the hall, briefing), or a room's own `rooms/<x>.py`
    (`rooms/bedroom_camera.py`, `rooms/classroom_cam.py`).
  - `cam_solve`: `vp_guess`, `guess`, `phase_guess`, `floor_box`, `mats`, `exclude`, `seam_runs`, `row_range`;
    `cam_parallel`: its settings.
  - `cam_near` / `cam_far` (optional): the live camera's clip planes; see "Near and far" below.
- **`tools/hub3d/rooms/<room>_layout.py`**, the measured blockout. It uses `tools/hub3d/blockout.py`; its docstring
  documents `front`, `front_h`, `P`, `side_wall`, `slab`, `wall_panel`, `box`, `raybox` and `write`. Copy the
  structure of `rooms/hub_layout.py`.
- **Output in `assets/lounge/rooms3d/<room>/`:**
  - committed: `camera.json`, `room3d.json`, `hub3d.glb`, `objects.json`, `tex/*.png`, `room_depth.png`,
    `walk_mask.png` (+ `.import`s), `test_spots.json` (the live test spots and run-around path: below);
  - working files in `src/` (`.gdignore`d, committed): `hub3d.blend` (Blender: authoritative), `layout.json`,
    `target.png`, `shell_gpt.png`, `shell.png`, `shell_gpt/picked/`.

Every pipeline script reads the room from the environment: `HUB3D_ROOM=<room>`. The default is `hub`.

## Steps

All commands run from the repo root. In bash: `export HUB3D_ROOM=quarters`.

### 1. Camera solve: `python tools/hub3d/camera.py` (runs the room's `camera_tool`; cam_solve.py below)

- **The model** is a pinhole with a vertical image plane (pitch 0) and the principal point shifted far above the
  picture. The verticals must be vertical; check that first. If a room's verticals converge, the camera has pitch:
  extend `cam_solve.py` (`camlib.Cam` supports it) rather than forcing pitch 0.
- **Stage 1** finds the north vanishing point from the long north-south edges (LSD). Give a rough `vp_guess`: the
  picture centre x, and a y far above.
- **Stage 2** fits focal length and position to the floor seams. Read 2 or 3 `seam_runs` of 6 or 7 consecutive
  north-south seams off 4x crops (`tools/hub3d/crop_ruler.py`). Put `exclude` round anything that isn't plain floor,
  and `mats` round floor mats with their own grid phase.
- **Target:** under 1 px RMS on the structure edges. Floor seams may be worse: GPT's grids aren't one perspective.
  Report both.
- **Output:** `camera.json` and `src/cam_solve_data.png` (the measurements on the picture: check it).

### 2. Blockout: `rooms/<room>_layout.py`, then `python tools/hub3d/layout.py`

- Measure every edge on 4x crops and lift it with the toolkit:
  - architecture: true boxes (`ray=False`); the camera leans them, so **never straighten a leaning wall**;
  - loose furniture: `P()` (ray-aligned, grown `MARGIN`);
  - wall-hung things: `wall_panel`.
- **Floors** are rectangles at Y = 0 in `write(floors)`. Lower levels (stairs, aprons) are slabs.
- **Check:**
  - `python tools/hub3d/wire_overlay.py OUT.png crop ...`: the wireframe on the picture;
  - `python tools/hub3d/edge_check.py OUTDIR`: model silhouettes against painted edges. Aim for 85 % or more within
    1 px.

### 3. Shell paint-out: `python tools/hub3d/shell_gpt.py make`, GPT, then `apply`

1. `make` writes the holes (props plus their shadows) and GPT windows into `src/shell_gpt/`, and `jobs.json`.
2. Run the jobs with `node tools/art_request.mjs <out>/src/shell_gpt/jobs.json`. Make 2 takes each: duplicate the
   items with a `b` name.
3. `apply <n>=<art-inbox png> ...` takes GPT's pixels **only inside the holes**, after an ECC re-registration. Drift
   above 15 levels mean is rejected.
4. **Check every accepted window by eye.** Reject invented structures (shutters, steps, pits, benches, lighter
   rectangles where a poster hung) and re-request with a sharper prompt. `REPAIRS` and `repair` add targeted
   repaints.
5. **Without GPT:** `tools/hub3d/shell_rowfill.py` (row-copying a painted panel) and `shell_spots.py` (small spots
   left by GPT).

### 4. Build: `python tools/hub3d/build_all.py` (every room: `python tools/hub3d/build_rooms.py [room ...]`)

The steps run in order:
1. `target.py`;
2. `layout.py`;
3. `shadows.py` splits the picture into shell, props' alpha and shadow multipliers, and pulls props painted over
   the shell toward the camera;
4. `scene_mesh.py`;
5. Blender: `tools/blender/hub3d_build.py` writes `src/hub3d.blend` (collections `shell` and `props`,
   `set_* > prop_* > shadow_*`) and `hub3d.glb`;
6. `bake.py`;
7. `depth_map.py`;
8. `walk_mask.py`;
9. the software render, compared with the target.

**Target:** software render ≥ 99.9 % within 4 levels.

`tools/blender/hub3d_build.py` reads `HUB3D_ROOM` too (its `out`).

### 5. Live

- The lounge finds `assets/lounge/rooms3d/*/room3d.json` (`Hub3DRoom.rooms()`) and uses the room for its area or key.
  `--lobby2d` turns every 3D room off. The picture is drawn exactly where the painted one was, so the lounge's 2D
  layers (doors, fronts, sprites, chibis, labels) stay as they are.
- `Hub3DRoom.walkable()` replaces the layout file's walk/block rects for the area. Check that every door's gate is
  reachable (`walk_mask.py` keeps a strip up to each gate), and every seat, stand and use point.
- **Tests:**
  - `python tools/hub3d/run_lounge_tests.py OUTDIR`: lobby and walk tests, 3D and 2D; both must pass;
  - the room's own lounge tests (`--lounge-test-hangar`, `--lounge-test-seats`, `--lounge-test-wardrobe`,
    `--lounge-test-hall`, briefing tests ...);
  - `python tools/qa_sweep.py --groups lounge`.
- **Evidence** (windowed, short, `--position 1900,600`, `--quit-after`):
  - `tools/hub3d/run_lounge.py` with a `LoungeHub3DTest`-style shots and run-around for the room;
  - `tools/hub3d/live_compare.py`: 2D | 3D | diff.
- **Test spots** (`assets/lounge/rooms3d/<room>/test_spots.json`, one convention for every room):
  `{"area", "bedroom" (bedrooms only), "enter": [x, y], "spots": [[name, feet, camera hold], ...],
  "path": [[[x, y], run], ["sit"], ...]}` in picture px. `scripts/lounge_hub3d_test.gd` reads it for
  `--lounge-test-hub3dshots=DIR` and `--lounge-test-runaround=DIR`; the room comes from `--hub3d-room=<area>`
  (`--runaround-room=` and `--lounge-test-room3d=` are the same). Older spellings still load: a `runaround.json`, or a
  `"test"` block in room3d.json. `--lounge-test-walkthrough=DIR` walks every room through its doors with real input.
- **Near and far** (one rule): depth_map.py writes `near` / `far` into room3d.json: the room's `cam_near` / `cam_far`
  if its config sets them; otherwise, for any room but the hub, from its nearest surface (`depth_base`) to just past
  the void quad. Hub3DRoom reads room3d.json's, else camera.json's, else the hub's 300 .. 420.
- **NET_PROTOCOL:** no bump if seats and coordinates don't change. The 3D room only changes local collision and
  drawing.

### 6. Dressing a room: new-standard props and rearranging (`tools/hub3d/dress.py`)

The Developer's bar: "nice lived in spaces not just boxes". A built room can be rearranged (its props moved, removed,
copied) and dressed with new props made to the new standard: a Blender model with a real silhouette, rendered from
the room's game camera, painted by GPT over that render, so it reads as the same painted room and stays correct when
moved. The same route redoes a weak old prop: remove it, add its new-standard replacement.

- **Config:** `tools/hub3d/rooms/<room>_dress.json` (`models`, `picture`, `scale`, `style_ref`, `move`, `remove`,
  `copy`, `new`: each new prop's `model`, where it stands (`at` on the floor / `on_prop` / `on` / `on_wall`), `rot`,
  `params`, `set`, `over`, and a rich `prompt`). The models: `tools/hub3d/rooms/<room>_dress_models.py`
  (`MODELS = {name: build(params)}`) built with `tools/blender/dresslib.py` (box, cyl, ball, torus, cloth with folds
  and drapes, tube, plane): metres, round the origin, facing south. The painted rooms draw furniture bigger than life:
  `scale` sizes the models to them (1.8 in the QUARTERS corridor, 1.3 in the bedrooms).
- **Steps** (`HUB3D_ROOM=<room> python tools/hub3d/dress.py <step>`, on a built room):
  1. `base`: the undressed build is snapshotted once (`src/dress/orig/`); the room re-rendered from it with the
     moves / removes (soft_render: exact, each prop with its own shadow; a moved prop's wall decals stay behind).
  2. `clay`: Blender (`tools/blender/hub3d_dress.py`) builds the models and renders them from the painting camera;
     the rasterizer depth-tests them against the room -> `canvas.png`, the props' masks, their solids (oriented
     bounding boxes). It checks Blender's silhouettes against its own (IoU ~0.99).
  3. `make`: GPT windows (384 x 256 or 256 x 384, painted at 4x) round groups of props; `node tools/art_request.mjs
     <room>/src/dress/jobs.json`. Two takes per window; take b without the style crop.
  4. `apply n=<take>`: ECC registration, drift guard outside the props (mean < 10 levels), not left as clay; each
     prop's paint is kept on its own (`src/dress/paint/<prop>.png`, its shadow ring as a multiplier `_k.png`), so a
     prop can still be nudged after painting (its paint moves with it) and `reset` takes one out again.
     **Look at every take**: reject re-framing, inventions, names or text, plain blocks.
  5. `look`: before | after of the room and each window -> `src/dress/look_*.png`.
  6. `finish` (after the Developer's look): the dressed picture becomes the room's painting, the layout file points
     at it and at the 3D build's `walk_mask.png` (the painted `--lobby2d` lobby collides with the model too), and the
     undressed build's clean shell becomes the shell paint-out. Set the room config's `"picture"` to the dressed
     picture (the old one kept as `"picture_undressed"`) and `"dressed": true`: layout.py applies the dressing (moves,
     removes, the new solids grown by the blockout margin) and shadows.py takes the clean shell as it is. Rebuild.
- **Limits:** a prop painted over another carries the overlap (a guitar carrying rug pixels; a rug's part hidden under
  a table is transparent): such props are redone, not moved. Things placed on props that the build pulled toward the
  camera need `"over": true`. Interactables never go on south walls; walkways stay 84 px or wider.

## Gotchas learned on the hub

- **GPT is a re-framer and an inventor.** Always register, always guard drift, always look. Signs: protect them.
- **Coplanar faces z-fight on the GPU.** Don't let two solids share a face plane: plants against pillars, a bay wall
  against the wall.
- **Things painted over the shell** (a plant against a pillar the blockout put in front) leave remnants in the shell.
  `shadows.py` pulls such props toward the camera along the rays, which doesn't change the picture.
- **Collision is in the lounge's picture px.** A prop's footprint is its bottom face's picture. Floor hidden behind
  something south of it (pillars) stays walkable, behind the pillar's depth.
- **The live picture is rendered once per visit.** `Hub3DRoom.refresh()` re-renders if props move at runtime.
- **Headless runs have no renderer.** Logic tests are fine headless; looks need a windowed run.

## Notes from the OFFICES corridor, the C.O. OFFICE and the CLASSROOM

New per-room settings (all opt-in; a room without them builds as the hub did):

| key (tools/hub3d/rooms/<room>.json) | used by | what |
|---|---|---|
| `cam_solve.vert_min_dx` | cam_solve.py | how far from the picture's centre a segment must be to count as a vertical (default 350) |
| `cam_solve.tile_px: [y, w]` | cam_solve.py | square floor tiles w px wide at row y, instead of `seam_runs` (GPT floors whose N-S seams are irregular: the office) |
| `hole_grow: [round, down]` | shell_gpt.py | the props' holes grown more than 12 / 12 px; big holes become 512x768 or a grid of 2x windows |
| `shadow_ring: [round, down]` | shadows.py | the shadow ring grown more (wide soft shadows round a desk); wall-hung pieces keep 12 px |
| `shell_neumann: [rects]` | shadows.py | mats (the office rug) stay the painting's and give the ring's Poisson solve no edge values |
| `walk.footprint_inset: px or {prop: px, "*": px}` | walk_mask.py | footprints taken in, as the layout files' rects were (the office's coffee table / sofa gap) |
| `crops` (or `compare_crops`) | compare.py | the room's own evidence crops |
| `retouch: [ops]` | shell_retouch.py (run after layout.py, before the build; skipped once a room is dressed) | the shell's floor round and under props rebuilt from the room's own painted tile cells (measured `cols` / `rows`, clean `src` cells, light by `fit` / `envelope` / `membrane`, `lanes` kept, `beyond_h` for shadows wider than the ring); `op: "wall"` a plain wall panel row by row; `op: "lean"` a leaning wall face continued along its lean |
| `walk.footprint_depth: {prop: m}` | walk_mask.py | an upright card prop's real base: its footprint runs back that deep (negative: forward, a chair whose card is its back) |
| `walk.drop_footprints: true / [props]` | walk_mask.py | a raised top (desks, seats) collides where it stands: its outline dropped to the floor |
| new dress item `solid_trim_n: m` | dress.py | the new prop's solid trimmed on its north side (a fern's fronds spreading behind its pot over a neighbour's edge) |
| `see_through_props: true` | shadows.py, bake.py | a prop behind a see-through one (a plant on a chest) owns and is baked through those pixels (the bedrooms; off elsewhere, where it cost match) |

Also:
- **Low south walls** (2026-10-17): a cut-away room's south wall stands about half a pilot high (66 px at its depth),
  its cap on the painted rows; `blockout.side_wall_sloped` lets the side walls' caps fall from the north wall's
  height to it with their edges still on the painted lines. The floor stops at the south wall's outer face.
- **The camera's clip range** is per room (see "Near and far" above). The corridor sits at 64..121 m, the office at 155..216, the classroom at
  4990..5045: without this the GPU clipped the whole room.
- **A parallel painting** (the classroom: dead-vertical side walls, an exact floor grid): its camera comes from
  `rooms/classroom_cam.py` (the same pinhole 5000 m away), not cam_solve.py (`"camera_tool"`). The hall and briefing
  use the general `cam_parallel.py`.
- **Face edges on half-pixel rows** (a cap's edge measured at y 168.5) make GPU texel ties along the whole row: measure
  edges to whole rows.
- **soft_render.py** applies each shadow decal on its own (one prop's floor and wall-cap decals can overlap, and the
  GPU applies both).
- **Seated characters**: a chair someone sits in facing south (the C.O.'s) is pushed back along the camera's rays
  behind the sitter's card (rooms/office_layout.py), or the chair back hides her.
- **Live checks per room**: `--lounge-test-hub3dshots=DIR --hub3d-room=<area>` (and `--lounge-test-runaround`)
  use the room's `test_spots.json`; `tools/hub3d/live_compare.py` takes them.

## Glow decals, floor markings, door gaps (the HALL, HANGAR and BRIEFING round, 2026-10-17)

All opt-in per room config (`tools/hub3d/rooms/<room>.json`); a room without them builds exactly as before.

### Glow decals: a prop's light on the floor (`"glows"`)

A lamp's pool or a candle's reflection painted on the floor belongs to the prop that throws it, like its shadow: an
**additive** decal, a quad 3 mm over the floor under the light, parented to the prop (`glow_<prop>` under
`prop_<prop>`), so it moves, copies and disappears with it. The shell under it is plain floor.

- **Config:** `"glows": [{"prop": "<prop>", "rect": [x0, y0, x1, y1]}, ...]`: the picture rect where that prop's light
  lies (an earlier entry keeps a shared pixel). Optional `"glow_min"` (default 1.04: how much brighter than the bare
  floor a pixel must be) and `"glow_sigma"` (1.0).
- **The bare floor under the light** must be in the paint-out: give the rect a `shell_marks.py` `"fill"` step with
  `"under": true, "relight": false` (plain floor from the painting's own tiles, the light left out). The rects count
  as holes in `shell_marks.py` and `shadows.py`.
- **The split** (`shadows.py`): L = the painting's local light / the bare floor's (per channel, >= 1); the shell is the
  painting / L (its own grain and seams kept), the glow g = painting - shell in linear light. Shell + g = the painting
  exactly. Outputs `src/glow_g.png` (g, stored sRGB-encoded so the faint end keeps its precision), `src/glow_id.png`,
  `shadows.json` `"glows"`.
- **Mesh / Blender / bake:** `scene_mesh.py` makes `glow` faces (atlas `glow_<prop>`), `tools/blender/hub3d_build.py`
  parents them to the prop (an add-shader material in the .blend), `bake.py` fills them from `glow_g.png` (0 = no light
  off its own pixels). `objects.json` kind `"glow"`.
- **Live:** `scripts/hub3d_room.gd` gives kind `"glow"` `shaders/hub3d_glow.gdshader` (`blend_add`, no depth writes,
  the texture as `source_color`). `soft_render.py` adds them the same way (the GPU matches it within 1 level).
- **New props with light** (`tools/hub3d/dress.py`): GPT paints the light into the dressed picture with the prop (the
  hall's vigil candles); add a `"glows"` entry for the new prop and its fill step before the rebuild.
- The HALL uses it for the 6 candle groups' reflections in front of the memorial table and the 2 floor lanterns' pools
  (`docs/media/rooms3d/hall/fixes/glow_demo/`: a lantern and a candle group moved, their light goes with them).

### Floor markings in the paint-out (`"marks"`, `tools/hub3d/shell_marks.py`)

GPT's paint-out loses floor markings that ran under or beside props, and sometimes invents lanes, tints and ghost
shadows. `shell_marks.py` restores them from the painting's own pixels into the hole pixels of `src/shell_gpt.png`. It
keeps GPT's original as `src/shell_gpt_premarks.png` and always starts from it, so the steps can be re-tuned. Steps:
- `keep`: markings in the shadow ring, the shadow divided out (`"k"` fixed, `"groups"` a shell group only);
- `copy`: a line run on along `d` under a prop;
- `fill`: plain floor whole tiles away along the row, or `"dir": "depth"` along its own N-S line;
- `paint`: a line with nothing left to copy.

The script's docstring has the details. Run it after `shell_gpt.py apply` and before `build_all.py`. The HANGAR's 18
steps restore its lane lines, partition strips, base lines, hazard strips, the gantries' service lanes and the storage
arrow, and replace GPT's invented diagonal lane, purple tints and ghost shadows.

### A south door's opening never hides a pilot (`"depth_gaps"`)

`"depth_gaps": [[x0, y0, x1, y1], ...]`: `depth_map.py` writes "nothing in front" there, so a pilot stepping into a
south door's opening through its gate is not hidden by the 3D door leaf, lintel and sill (the 2D lounge draws the pilot
over them there). Used by the HALL (660, 762 .. 874, 1024) and the BRIEFING (690, 826 .. 846, 1024).

### Seams in the painting itself (`"picture_repairs"`, `tools/hub3d/picture_gpt.py`; `"picture_marks"`)

The room's picture is GPT art too, and earlier edits left seams in it (a flat patch where the hangar's partition was,
ghosted crate rows, the briefing room's removed chair rows). They are fixed in the picture (so `--lobby2d` gets them too),
then the room is rebuilt from it:
- `python tools/hub3d/shell_marks.py --picture` keeps the pre-fix picture once (`assets/lounge/orig/<room>_preseams.png`),
  rebuilds the picture from it with the room's `"picture_marks"` steps (the same steps as `"marks"`) and then the
  accepted GPT patches, so the fix is always reproducible from the pre-fix picture.
- `picture_gpt.py make [name ...]`: per `"picture_repairs"` entry (`win` [x, y, w, h] at `scale` 4 or 2, `mask` rects,
  `keep` rects, `keep_props`, `floor_only`, `keep_marks`, `smudge` (false: a clean-up of what is in view, e.g. a halo
  round crates), `ref` "none", `what`) a canvas and `src/seams/jobs.json`; run with `node tools/art_request.mjs`.
- `picture_gpt.py apply name=<png> ...`: registered (ECC), drift outside the mask checked (rejected above 10 levels),
  taken inside the mask only and Poisson-matched to the painting at the mask's edge; then the picture is recomposed.
- Look at every take: reject brightened or recoloured floors (the hangar's crate row took three requests).

### Edit demo for any room (`tools/hub3d/edit_demo.py`)

`HUB3D_ROOM=<room> python tools/hub3d/edit_demo.py OUTDIR EDITS.json` moves or copies sets or props in the built room
and renders before and after exactly (soft_render), with crops and the changed pixels. The HANGAR's is in
`docs/media/rooms3d/hangar/edit_demo/`.
