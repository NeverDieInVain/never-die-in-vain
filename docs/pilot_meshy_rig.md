# Meshy auto-rigging for the pilots: evaluation and prototype (2026-10-13)

**Done (2026-10-13): the Developer approved the hybrid; the default outfit is now skinned: see
`docs/pilot_skinned.md`.** (Below: the evaluation as it was; its bench used the hybrid `meshy` figure.)

The Developer: "meshy can do skeletons and auto rigging for humans - maybe use this for pilots?"
(The army men, `scripts/infantry.gd`, stay as they are.) This is the evaluation and a one-figure
prototype; nothing in the game uses it yet. Today's figure: `docs/pilot_hybrid.md`.

## The API (docs.meshy.ai: /api/rigging, /api/animation, /api/animation-library)

- `POST /openapi/v1/rigging` `{input_task_id | model_url, height_meters (default 1.7), texture_image_url?}`
  -> task id; `GET /openapi/v1/rigging/{id}`. `model_url` takes a public URL **or a data URI** of a
  `.glb` (<= 100 MB, the character facing +Z). Humanoid and textured only; <= 300k faces.
  **Our raw GLBs went up as data URIs and were accepted** (no need to re-run image-to-3D).
  Result: `rigged_character_glb_url` / `_fbx_url`, and `basic_animations`: walking and running
  (`*_glb_url`, `*_fbx_url`, `*_armature_glb_url`). 5 credits, ~25 s.
- `POST /openapi/v1/animations` `{rig_task_id, action_id | action_ids (1-10, merged), post_process?}`
  -> `animation_glb_url` / `animation_fbx_url`. 3 credits per action, ~8 s.
  `post_process: {operation_type: "change_fps", fps: 24|25|30|60}` (also `fbx2usdz`, `extract_armature`).
- `GET /openapi/v1/animations/library` (free): 678 clips. Useful ids: 0 Idle (11, 12, 243-254 more
  idles), 1 Walking_Woman, 30 Casual_Walk, 14 Run_02, 16 RunFast, 32/33 Chair_Sit_Idle_F/M,
  57 Stand_to_Sit, 438 Ladder_Climb_Loop, 434 Fast_Ladder_Climb, 441 Climb_Stairs, 111 Injured_Walk,
  555-558 Limping_Walk, 340 Crawl_and_Look_Back, 391 Head_Hold_in_Pain, 177 Gunshot_Reaction,
  490 Fall_Down, 420 Left_Hand_Bitten_Step_Back, 511 Rifle_Charge. No "being dragged" or salute.
  The full list: `models-inbox/meshy_rig/animation_library.json`.

Code: `tools/gpt-room/meshy.mjs` `rig()`, `animate()`, `animationLibrary()`; the driver
`tools/gpt-room/rig_pilots.mjs`. Run: both pilots rigged, 11 clips: 43 credits in all, ~2.5 min.

## What came back

| | female | male |
|---|---|---|
| rigged mesh | 30.9k tris, 33.9k verts, 1 material, 2048 px texture, 5.5 MB GLB | 31.0k tris, 33.3k verts, 2048 px |
| skeleton | 24 bones, Mixamo-style names | the same 24 |

Skeleton: `Hips > Spine02 > Spine01 > Spine > neck > Head (+ head_end, headfront leaves)`;
`Spine > Left/RightShoulder > Arm > ForeArm > Hand`; `Hips > Left/RightUpLeg > Leg > Foot > ToeBase`.
A clean humanoid, already trimmed: **no finger, face, hair or twist bones** (nothing to trim: 24,
23 carrying weight; `Spine` has none). The hands are rigid mitts; the hair rides the head bone.
Skinning: 4 influences max; 26% of verts 1 bone, 30% 2, 15% 3, 29% 4 (wide, smooth blends).
The pauldrons are weighted mostly to the shoulder bones (8k verts each), so they ride the shoulder.
Clips are 24-30 fps with root motion on Hips (the walk travels forward; strip or use in place).
Meshy kept the female's heels (the raw model's), so the prototype grafts flat boots as the hybrid
pipeline does (below). An extra unskinned `Icosphere` rides in each rigged GLB (dropped).

## The prototype: `assets/pilots/rig_proto/meshy_female_rigged.glb` (1.05 MB)

`blender -b --python tools/blender/meshy_rig_proto.py -- female <meshy_rig/female_rigged.glb> <out.glb> walk=<female_walking.glb> run_basic=... idle=... walk_woman=... casual_walk=... run=... sit=... ladder=...`

The rigged mesh welded; flat boots grafted (the male raw model's boot, x0.92, placed by mapping
the raw bbox onto the rigged one; their skin weights by Data Transfer from the old heeled foot);
UVs dropped, decimated in two vertex-group passes (body ~3.0k, head ~3.0k: the face keeps more;
the Decimate modifier interpolates the vertex groups, so the weights survive), re-unwrapped, the
colour baked from the full mesh (1024 px; the bake distances scaled by the mesh's 0.01 unit scale:
Meshy's mesh is in cm under the armature). A far LOD (550 tris, 256 px) skinned to the same
skeleton. All 8 clips as actions on the armature, exported in one GLB (Godot: one
AnimationPlayer with `walk`, `walk_woman`, `casual_walk`, `run_basic`, `run`, `idle`, `sit`, `ladder`).
Near **6.0k tris** (the hybrid `meshy`: 5.7-6.0k; `meshy_full`: ~10k), 1 material, 1 draw.
Caveats: the boots' soles sit 1 cm up; it faces +Z (turn 180 for our -Z figure space).

## Animation: Meshy vs ours

Sheets: `builds/trailer/pilots/meshy_rig/` (`tools/preview_meshy_rig.gd`):
`meshy_rig_vs_procedural.png` (walk 0/25/50/75 %, idle x2, run, sit, climb; Meshy row vs
PilotFigure row), `meshy_rig_anims.png` (all 8 Meshy clips), `meshy_rig_joints.png` (shoulder,
elbow, hip, knee close-ups at the deepest bends).

- **Walk / run / idle: Meshy's are clearly better.** Mocap-like: heel strike and toe-off, hip sway
  and counter-rotation, shoulders and arms loose, weight shifting in the idle. Ours is a clean
  sine on 11 pivots: readable, but stiff and puppet-like next to it.
- **Deformation: skinned wins.** Knees, hips and shoulders bend continuously. Ours opens seams and
  shards at the hips in run and sit (the documented rigid-piece limit). The skinned costs: armour
  plates bend with the limb (a hip plate stretches in the sit), the hands can't close.
- **Sit and ladder** are Meshy's generic clips: the sit needs a chair at its height, the ladder has
  root motion and arm reach tuned to a ladder, not our mech's climb points.
- **Squirm, dead, the bitten states**: no Meshy clip; ours are procedural (noise-driven bursts that
  BreachScene / SoldierInCam steer through `squirm_k`). These must stay procedural.

## Cost in Godot (`tools/bench_skinned_pilot.gd`, RTX 4090, Forward+, 4.7.2)

All walking, same view, the far LOD past 26 m. `anim` = the animation step timed alone (skinned:
`AnimationPlayer.advance` + `Skeleton3D.force_update_all_bone_transforms`; ours: PilotFigure's
GDScript `_process`). `frame` = whole uncapped frame, windowed, minus the empty scene (0.54 ms).

| N | skinned anim µs/fig | ours anim µs/fig | skinned frame | ours frame | skinned draws | ours draws |
|---|---|---|---|---|---|---|
| 1 | 34 | 20 | 0.43 ms | 0.40 ms | 1 | 12 |
| 8 | 17 | 12 | 0.57 ms | 0.85 ms | 8 | 12 |
| 32 | 17 | 15 | 1.45 ms (29 µs/fig) | 2.92 ms (75 µs/fig) | 32 | 12 |
| 64 | 17 | 14 | 2.46 ms (30 µs/fig) | 5.07 ms (71 µs/fig) | 64 | 12 |

(Headless, the anim step alone: skinned 14-19 µs/fig, ours 9-13 µs/fig.)
- The bone update + AnimationPlayer is ~17 µs a figure: a little dearer than our GDScript pose.
- But the whole frame is **about half the cost per figure skinned** (30 vs ~70 µs): ours moves
  11 pivots carrying ~22 MeshInstances (near + far) a figure, every one a transform pushed to the
  RenderingServer and culled; the skinned figure is 2 instances. GPU skinning (Forward+ does it in
  a compute pass, 6k verts) didn't show on this GPU.
- Draw calls: ours auto-instances (identical looks share meshes: 12 draws for 64 figures);
  skinned can't (each has its own skeleton): 1 draw a figure. With different looks (heads, hair,
  bust copies) ours goes up toward 12 a figure; skinned stays 1-2. For our crowd sizes (a hangar of
  rookies, a few ejected wingmen: 4-16) both are well under budget.
- Prims at N=64: 387k skinned vs 377k ours (the same budget).
- Per-figure memory: the skinned mesh is shared; each instance only a skeleton (24 bones).

## Compatibility with our uses

| Use | Today (rigid pivots) | Skinned rig |
|---|---|---|
| walk / idle / run (hangar, lounge, ejected wingmen, `LastResort.figure_node`) | `anim` auto from speed | Better: Meshy clips, an AnimationTree blend on speed. Strip Hips root motion (or drive it). |
| Embark lift + climb (`embark.gd`, `hangar_base.gd`: `anim = "climb"`, script moves the figure) | climb pose on pivots | Ladder clip in place (strip root motion) or keep our climb pose on bones (below). |
| BreachScene drag-out + bitten-off limbs (hides `parts["leg_l"]` etc.) | hide a pivot: the limb is gone, clean | Bone scale to ~0 at `LeftUpLeg` / `LeftArm` (a SkeletonModifier3D after the animation) collapses the limb into the joint; add a rigid stump/gore cap via BoneAttachment3D. Workable, a little more code. |
| squirm (BreachScene, SoldierInCam), dead | procedural pose | Drive the same `_pose` angles onto bones (`set_bone_pose_rotation`): our pose code becomes a bone driver. Needs the per-bone rest-frame mapping (A-pose rest; arms ~45 deg down). |
| SoldierInCam grips (the soldier holds the whole figure, `fig_rot`) | whole node | Same: unchanged. |
| sit (`anim = "sit"`) | pose | Meshy sit clip (needs a chair at its height) or our pose on bones. |
| our procedural head / hair / eyes / skin, meme heads | head pivot | BoneAttachment3D on `Head`; split Meshy's head off into its own surface (hidden) in the Blender step. Easy. |
| bust (baked per look) | per-look torso copy | Same trick on the skinned mesh (a per-look mesh copy) or a blend shape. |
| cosmetics lobby-only, the hybrid head scale (1.12x) | pivot scale | BoneAttachment scale. |
| far LOD | visibility range per piece | a second skinned mesh, visibility range: done in the prototype. |

## Recommendation: hybrid, one figure, two drivers

Switch the pilot body to the skinned Meshy rig, and keep the PilotFigure API (`anim`, `parts`,
`squirm_k`, `visible`) on top of it:
- **walk / idle / run / sit** (the hangar, lounge, ejected wingmen, Embark's walk): Meshy clips via
  an AnimationTree. This is where the look gains most and where most figures are on screen.
- **climb, squirm, dead, the bitten states** (Embark, BreachScene, SoldierInCam): our procedural
  pose code driving the bones (rotations on the 11 matching bones), the bitten limbs as bone
  collapse plus a rigid stump.
- `parts` becomes BoneAttachment3D nodes (head, arms, legs) so callers keep working.
Why: better motion and no hip/shoulder seams; per-figure frame cost halves at 32+ figures; 1-2
draws a figure whatever the look. Cost: ~17 µs a figure of animation CPU (fine at our counts), a
second Blender step for the male (the same script), and the bone-driver port of `_pose`
(retargeting the A-pose rest) — the bulk of the work. Not recommended: keeping pure rigid pieces
for everything (the stiff walk and seams stay); or a full switch to Meshy clips only (no squirm,
no bites, no climb that fits the mech).

## Rerun

1. `node tools/gpt-room/rig_pilots.mjs female male` (and `library`): outputs in
   `models-inbox/meshy_rig/` (git-ignored; task ids in `<sex>_tasks.json`).
2. `blender -b --python tools/blender/meshy_rig_proto.py -- female models-inbox/meshy_rig/female_rigged.glb assets/pilots/rig_proto/meshy_female_rigged.glb walk=models-inbox/meshy_rig/female_walking.glb ...`
   (env BODY_TRIS, HEAD_TRIS, FAR_TRIS, TEX); then `godot --headless --path . --import`.
3. `godot --path . --resolution 1280x720 -s tools/preview_meshy_rig.gd -- <out_dir>` (windowed, ~5 s).
4. `godot [--headless] --path . -s tools/bench_skinned_pilot.gd -- 1,8,32,64` (draws/frame need a window).
