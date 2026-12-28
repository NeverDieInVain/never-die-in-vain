# The skinned pilot: the default outfit on Meshy's rig (2026-10-13)

The Developer approved the hybrid plan of `docs/pilot_meshy_rig.md`: the default pilot outfit
(`"meshy_gel_full"`, and `"meshy_gel"`: the same gel body with our head) is now one skinned mesh on
Meshy's auto-rigged skeleton, two animation drivers on it. `"meshy"` / `"meshy_full"` (the concept
body), `"fortified"` and `"harness"` keep the rigid pieces; army infantry (`scripts/infantry.gd`) is
untouched. `--pilot-rigid` (or `PilotFigure.force_rigid`) puts the gel outfits back on the rigid pieces.

Code: `scripts/pilot_figure.gd` (the "skinned body" section). Assets: `assets/pilots/rigged/gel_<sex>.glb`
(+ `.json`, `_gel.png`). Pipeline: `tools/gpt-room/rig_pilots.mjs gel_female gel_male` (Meshy) then
`tools/blender/meshy_rig_pilot.py` (Blender). Sheets: `builds/trailer/pilots/rig_mix/`
(`tools/preview_pilot_rig_mix.gd`). Bench: `tools/bench_skinned_pilot.gd`.

## The hardsuit (2026-10-19: the default, outfit `"hardsuit"`)

The PILOT HARDSUIT (the original radio portraits' suit; sheets
`docs/gpt/images/v1-hardsuit-design-sheet-20261019084130.png`, `v1-hardsuit-male-sheet-20261019085008.png`)
is a **repaint** of this body: the same mesh, UVs, skeleton, clips, proportions and Meshy heads as
`"meshy_gel_full"`, only a new material. `PilotFigure.DEFAULT_OUTFIT` is `"hardsuit"`;
`"meshy_gel_full"` (the v1 gel suit) and the rest stay selectable (`--pilot-outfit=`). Officers and a
unit's own suit (look `"officer"`, `"suit_base"`: Hotaru Flight, the army) keep the gel suit
(`UNIT_OUTFIT`). Cosmetics stay lobby-only (look `"cos"` is never read here).

- **Textures** (`tools/blender/hardsuit_tex.py <sex>`, Blender headless, reads `gel_<sex>.glb`, writes
  only PNGs): `assets/pilots/rigged/hardsuit_<sex>.png` (albedo, the chibi's palette since the Developer found all-black hard to read in game: navy suit
  #262e40 with a modest sheen and NO chest plate (the gel panel painted out), grey-blue #56627a knee,
  elbow and shin armour and segmented spine plates with the back hardpoint, light grey #8f97a6 shoulder
  plates, #7d8596 neckline / back collar with segment grooves, a small red knee light, near-black gloves
  and boots, grey wrist cuffs; the gel suit's panel lines kept faintly as shading) and
  `hardsuit_<sex>_mask.png` (R the piping, G the shoulder plates: 0.1 + 0.9 u across the plate from the
  shoulder outward, B the gloss or, on the plates, v front to back). Every texel
  is placed by a rest-pose map of the mesh (its UV triangles rasterised: position, normal, skin weights),
  so the paint runs on across UV seams; regions come from the joints, the piping from lines laid round
  the torso's measured width and at fixed angles round each limb (~6-7 mm wide, ~1.8-2 mm a texel).
  `DEBUG=1` paints the regions in flat colours, `PREVIEW=1` bakes red trim and three bars in (checks).
- **Shader** `shaders/pilot_hardsuit.gdshader`: one material a sex (`_hardsuit_mat`), one draw a figure as
  before; per figure **instance uniforms** (`_hardsuit_look`): `trim` (look `"trim"` from
  `ChibiOutfits.TRIMS`, else the pilot's colour, look `"suit"`), `bars` / `gold` / `mark` from look
  `"rank"` (`ChibiOutfits.RANK_MARKS`: CADET bare, ROOKIE / PILOT / VETERAN 1-3 bars across the
  plates in dark #15151b; ACE one gold bar, KENSEI a gold bar and a red one; the plates themselves always
  light grey, flat, with a darker bevel line, defined per mesh face). Knee lights glow (the albedo's pure red), the
  piping faintly. Textures VRAM-compressed with mipmaps (the mask BC7).
- No headgear. The ear units are taken off the Meshy heads (`tools/blender/meshy_gel_head.py` step 0, `ears_off`;
  `EARS=keep` rebuilds the old head): the unit found from its blue panel, deleted, its base kept as the side of
  the head (pressed flat, smoothed, repainted in the surrounding skin or hair). Meshy fused the units
  into the cheek (his especially), so the patch where they were is rough: a hand fix in Blender would
  do better. Every other vertex of the face and hair is exactly where it was.
- Not covered: a high collar in front (the gel body's neckline is open and the head brings its own
  neck: only the neckline rim, the shoulders' yoke and the back collar are grey); `--pilot-rigid`
  (the rigid gel pieces have other UVs: a hardsuit look wears the gel suit there).
- Renders: `docs/art/suits/pilot3d_hardsuit_female.png`, `_male.png`, `_plates.png`, `_vs_gel.png`
  (`tools/preview_pilot3d.gd -- <out> fem:hardsuit/red/VETERAN,man:hardsuit//KENSEI,... turn`).

## Two drivers, one skeleton

- **Meshy's clips** for idle / walk / run / sit (`CLIP_OF`): Idle 1 (`idle_alt`), Quick Walk
  (`walk_quick`), Run 2 (`run`), Chair Sit Idle F / M (`sit`). Also in the GLB, unused: Idle,
  Casual Walk, Walking Woman (her), Run Fast. The GLB's AnimationPlayer is stepped by PilotFigure
  (manual callback): clip to clip cross-fades 0.3 s; the walk and run play at the figure's own speed
  (`speed_scale` = its speed / the clip's, 0.6-1.8). At load (`_skin_src`, once per sex) each clip is
  looped, its hips' mean turn about the vertical taken out (Meshy's idles stand 25 degrees turned or
  swing 80), the hips centred over the origin, and the whole clip lowered so the grafted flat boots'
  soles touch the ground at the cycle's lowest (the clips were made for Meshy's heeled feet). The
  clips are in place (no root motion); each one's speed is measured from the planted foot's slide.
  Tracks that only hold a bone at rest, scale tracks and the unweighted end bones' are dropped.
- **Our procedural pose** for everything else: climb, squirm, dead (and any mode without a clip).
  `_pose` is unchanged and still moves the pivots `hips`, `torso`, `head`, `arm_l` ... but on the
  skinned figure they are detached (out of the tree); `_skin_pose` turns each bone by its pivot
  (`BONE_DRIVER`: the spine shares the torso's turn 0.35 / 0.7 / 1, the neck half the head's, hands
  and feet ride the forearm and shin), in the skeleton's space, the arms through a correction from
  Meshy's A-pose rest (about 45 degrees out) to our rest hanging straight down. The squirm's
  `squirm_k` / `squirm_seed`, `squirm_effort` and `noise1` work as before.
- A switch between a clip and our pose fades over 0.25 s (`SKIN_FADE`).

## The API (callers unchanged)

`PilotFigure.make(look)`, `anim`, `height`, `squirm_k`, `footsteps`, `parts`, `visible`, `prewarm` as
before. `parts` holds the same keys (`body`, `hips`, `torso`, `head`, `arm_l/r`, `elbow_l/r`,
`leg_l/r`, `knee_l/r`, the hair's `tail_a/b`): pivots placed where the rigid figure's are (the head's
exactly, so the heads and the neck join seat as before), on BoneAttachment3Ds:
- the head's pivot rides the `Head` bone from the start (it carries the head);
- the others wait at their rest places on the body and go onto their bones (`bind_part`) the moment
  something is added under them. Eleven BoneAttachment3Ds a figure (each re-placed every skeleton
  update) were a third of a skinned figure's frame cost, and nothing but the head carries anything
  today. A caller wanting a limb pivot's moving position calls `bind_part(name)` first.
- **Bitten limbs** (BreachScene hides `parts["leg_l"]` etc.): the pivot's `visibility_changed` collapses
  that bone (pose scale 0.001, with everything below it) into its joint, and a stump (a short torn
  sleeve of the suit, red at its end) appears on the parent bone at the joint. Shown again: put back.
- `preview_pose(mode, u)` (tools): the figure held still at u of a clip or our pose.

## Kept from the rigid gel figure

- **The same figure space** (`meshy_pilot.py`'s G, the gel JSON: the sole at 0, facing -Z, women
  1.61 m, men 1.70 m): the GLB carries a scene -> figure transform in its JSON (`root_basis`,
  `root_origin`), so `meshy_gel_<sex>.json` (pivots, the bust's centre, the neck seal) still holds.
- **Heads**: the Meshy heads (`meshy_gel_<sex>_head.glb`, the neck join into the seal), our
  procedural head and hair (`"meshy_gel"`), meme heads: on the head pivot, at their scales.
  Cosmetics stay lobby-only (nothing here adds any).
- **Flat boots** (never heels): grafted after rigging, the male concept body's armoured boot, its skin
  weights from the old heeled foot.
- **The gel**: only the chest panel (the rest of the purple repainted navy), its gloss mask
  (`gel_<sex>_gel.png`: R the gel, G roughness) as clear coat and roughness in the one material.
- **The bust** (women, 0..1, `bust_of`): a blend shape on the shared mesh, the rigid body's
  `_bust_mesh` push at bust 1 about the same centre; each figure sets its weight. Same 4.4 to 9.4 cm.
- **LOD**: the near mesh (her 4.31k, him 4.28k tris) and a far mesh (700 tris, the same texture, the
  same skin) swapped by visibility range at `FAR_M` (26 m); the face is not decimated (the Meshy
  heads as they were: near ~4.1k / 4.8k, far ~400). Near in all: her 8.4k, him 9.1k (the rigid gel
  figure: 8.2k / 9.3k).
- Footsteps, `--pilotcam`, `auto` mode thresholds: unchanged.

## Cost (`tools/bench_skinned_pilot.gd`, RTX 4090, Forward+, 4.7.2, windowed 1280x720, 600 frames)

All walking, the same view (a grid 10-20 m from the camera). `anim` = PilotFigure's own step
(`_process`, timed); `frame` = the whole uncapped frame (the empty scene's ~0.56 ms included);
`uni` = one look, `mix` = both sexes, Meshy heads, our heads, meme heads, mixed busts.
`skinned` = the default (clips stepped every frame within 10 m, every 2nd to 26 m, every 4th past);
`skinfull` = skinned with every clip stepped every frame.

| N | kind | anim µs/fig | frame ms | draws | prims |
|---|---|---|---|---|---|
| 1 | rigid (before) | 15.0 | 0.42 | 11 | 8.1k |
| 1 | skinned | 20.3 | 0.42 | 2 | 8.4k |
| 32 | rigid uni / mix | 7.7 / 7.9 | 1.51 / 1.60 | 12 / 50 | 255k / 240k |
| 32 | skinned uni / mix | 8.7 / 9.0 | **1.24 / 1.31** | 33 / 44 | 270k / 252k |
| 32 | skinfull uni | 14.2 | 1.86 | 33 | 270k |
| 64 | rigid uni / mix | 8.8 / 8.2 | 3.41 / 3.21 | 12 / 52 | 508k / 475k |
| 64 | skinned uni / mix | 9.1 / 9.2 | **2.45 / 2.52** | 65 / 76 | 540k / 502k |
| 64 | skinfull uni | 14.6 | 3.75 | 65 | 540k |

(Headless, the anim step alone: rigid 8.7, skinned 9.9, skinfull 14.5 µs a figure at N=64.)
- With the distance tiers the frame is 20-25 % cheaper than the rigid figures at 32 and 64. Every
  clip stepped every frame it is ~10 % dearer (the skeleton update: ~30 µs a figure all told); a
  close crowd (all within 10 m) is the worst case, rare (hangar rookies, a few ejected wingmen).
- Draws: 1 a figure for the body (skinned meshes can't instance), the heads instance as before
  (one draw per distinct head). The rigid figure's 10 body pieces instanced across same looks (12
  draws for 64 alike) but grew toward ~1 per look-piece with mixed looks.
- What cost what (N=64, every frame): the eleven BoneAttachment3Ds ~1 ms (now only the head's),
  the bust blend shape ~0.1 ms, the GPU skinning ~0.1 ms; the rest is the clip step and the bone
  update.

## Limits / notes

- The sit clip assumes a chair at its height (nothing uses `sit` today).
- Limb pivots other than the head sit at their rest places until bound (see above).
- The idle is Meshy's "Idle 1" (a steady, slightly wide stance); "Idle" turned the whole body
  through 80 degrees and was dropped.
- Meshy's hands are rigid mitts (no finger bones): the hands can't close (as before).

## Rerun

1. `node tools/gpt-room/rig_pilots.mjs gel_female gel_male` (the raw gel models
   `models-inbox/gel-<sex>-faithful.glb`; ~45 credits a sex with the clips; outputs in
   `models-inbox/meshy_rig/gel_<sex>_*`, git-ignored).
2. Per sex: `blender -b --python tools/blender/meshy_rig_pilot.py -- <sex> models-inbox/meshy_rig/gel_<sex>_rigged.glb models-inbox/gel-<sex>-faithful.glb assets/pilots/rigged/gel_<sex>.glb idle=..._anim_idle.glb idle_alt=..._anim_idle_1.glb walk=..._anim_casual_walk.glb walk_quick=..._anim_quick_walk.glb run=..._anim_run.glb run_fast=..._anim_run_fast.glb sit=..._anim_sit_<f|m>.glb [walk_woman=...]`
   (needs `pilot-male-concept.glb` beside the raw model: the boot donor). Env BODY_TRIS (4200),
   FAR_TRIS (700), TEX (1024). Then `godot --headless --path . --import`.
3. `godot --path . --resolution 1280x720 -s tools/preview_pilot_rig_mix.gd -- <out_dir> [all|vs]` (windowed, muted, ~5 s).
4. `godot --path . --resolution 1280x720 -s tools/bench_skinned_pilot.gd -- 1,32,64 [frames] [kinds]` (windowed for frame/draws).
