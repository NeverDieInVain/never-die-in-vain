# TSF t89n round 5: the Developer's Meshy model, skinned on the t89n skeleton

The Developer (2026-10-14): "try another go using your skeleton but using the Meshy model I gave you, same process".
Round 4's procedural body (docs/tsf_t89_scratch.md) was judged "pretty terrible". Its skeleton and planted IK gait
stay. The body is now the Developer's own Meshy model of the simplified design, kept as Meshy shaped it.

- **Style:** `MechModel.style == "t89n"`, `--tsf=t89n`. It is still parked in the menu.
- **Source:** `models-inbox/t89n/t89-simplified-splitapart.fbx`. It is not in git. It holds 9 closed parts:
  - the torso, with the shoulder units, pelvis, hip guards and skirt
  - the head
  - the two shoulder caps (the drums)
  - the waist core
  - each arm, with its hand
  - each leg, with its foot
- **Comparison only:** `t89-simplified.fbx` (one mesh).
- **The process:** round 3's (docs/tsf_t89_meshy.md):
  - one skinned mesh on a Skeleton3D
  - every armour plate rigid on one bone
  - the skeleton driven from MechModel's pivots
  - near, mid and far LODs

## Round 8 (the Developer's notes on round 7, then the reviewer's: 6.5/10)

**The Developer's notes.** They come first.

1. **Hollow shoulder pods.** Each pod's outer end is now cut open as an open box (`POD_END`). Seen from the side,
   you look into a thick rim round a deep, dark recess (the pauldron reference). The cut is on Meshy's raw shell,
   before the remesh. The underside cavity and its drum stay. The shoulder decal moved to the pod's front face.
2. **The knee drum was too large and clipped out sideways.**
   - **Hole:** the knee's hole is r 0.7 m (was 0.86).
   - **Width:** the drum's width is measured from the leg's sides in a ring round the hole (the 10th to 90th
     percentile), then inset 0.1 m inside them (`DRUM_INSET`). No drum reaches outside the limb's silhouette, and
     the same check applies to the elbows and ankles.
   - **Faces:** the visible faces are octagonal discs (knee 0.5, elbow 0.36, ankle 0.62 m) with chamfered rims,
     in the joints' mid grey (role `jt`, lit). Each has a hub cap in the armour's colour, standing 0.06 m proud.
3. **The run's jumpiness.** `preview_t89n_skin` now reports per frame:
   - `SMOOTH`: the hips' height and the chest's pitch, the worst frame-to-frame change and its change
   - `FEET`: frames with both feet off the ground, and the strike-to-lift margin

   (`T89N_TRK=1` logs every frame.) It found three causes:
   - **The run's own hip path:** a squat and a float, with kinks at the strike and the take-off. The run now
     shares the walk's periodic, C1 path (sin² vault, wrapped pulse load). `PG_RUN_FLOAT` is 0.
   - **The swing leg hoisting the hips.** It was capped at 70 degrees of knee, so it couldn't reach its planned
     height, and the hips are set by the longest leg's reach. The hips jumped 0.4-0.5 m a frame. Now only the
     planted leg sets them (`_pg_swing`).
   - **The gaussian pulses** (the load, the chest nod, the gun dip, the shoulder nod, the guard flap) weren't
     periodic, so each stepped at the phase wrap. They are now `MechModel.pulse` (wrapped). The run's nod is
     6 degrees over a longer pulse.

   The hips' rise over the planted leg is capped (`PG_BOB` 0.12 / 0.08 of the leg).

   | at 60 fps | before | after |
   |---|---|---|
   | run hips, per frame at most | 0.65 m | 0.18 m |
   | run chest, per frame at most | 6.2 degrees | 1.9 degrees |
   | walk hips, per frame at most | 0.24 m | 0.11 m |

4. **"The front leg needs to be coming down before the back leg starts rising up."**
   - Walk and run stance are 0.58 of the cycle (`PG_BETA`, `PG_RUN_BETA`), with no flight.
   - The run reaches 0.65 of the leg ahead and behind.
   - Walk: 0 frames with both feet off the ground; each strike comes 15-16% of the cycle before the other foot
     lifts.
   - Run: 0 frames off the ground; strike before lift by 7-9%.
   - The run is 2.8 steps a second, 11.8 m a step.

**The reviewer's notes.**
- **Knee front and ankle:** each is now an arc cut (`arc_split`). The upper piece's edge is a concave arc round the
  hinge (r 1.2 knee, 1.05 ankle), and the lower piece's top is the matching convex cradle.
- **Walk posture:** the pelvis rides 0.4 m ahead over the stance foot (`PG_HIP_FWD`; the planted feet held by
  `_pg_dx`). `PG_LEAN` 11 walking. Chest 12-22 degrees walking. Head ahead of the hips 0.8-1.2 m walking, 1.2-1.5 m
  running.
- **Triangles:** near 14.6k (budget `T89N_TRIS` 12000 for the cut pieces, plus the drums and hubs), mid 6.5k, far
  3.5k.
- **Two-tone livery:**
  - the lower armour (hips, skirts, guards, legs, feet) is 0.78 of the main armour's tone
  - the joints' grey sits between the frame and the armour
  - cut faces take the lower tone
- **Hatch:** a chest hatch bone. The breastplate block is cut out as its own piece and driven from MechModel's
  `hatch_pivot` (rig `hatch` (0, 2.3, -1.3)), so boarding opens it.

**The coordinator's note: the skeleton tool drew the skin unposed.**
- **Cause:** tools that pose the pivots by hand with processing off never ran the bone drive.
- **Fix:** a new `MechModel.sync_style_pose()`, called by `preview_t89s.gd` and `preview_ankle.gd`.
  `preview_tsf_skeleton.gd` lets the model pose itself, so it was already right. Other auto_pose-off tools
  (`preview_poses`, `preview_down`, `preview_tsf_v2`, `check_plumes`) don't pose by hand, and in game `_pose`
  always runs the drive.
- **Booleans:** the EXACT solver lost a mirrored foot. It is now checked and falls back to the FLOAT solver.

## Round 7 (the reviewer's round-6 verdict: 6/10; joints ~5.5)

The reviewer saw sawtooth seam shards. Splitting Meshy's triangle soup face by face left zigzag boundaries, and the
dark back-face pass turned every gap into a black slash. Round 7 replaces that approach:

**Clean cut pieces** (`cut_all` in the build).
- Each Meshy part is cut by EXACT booleans against clean cutters, on Meshy's own closed shells (pre-decimated to
  200k), before the remesh:
  - convex cutters made of planes and boxes
  - a cylinder drilled round each hinge
- **Every piece is a closed shell:** flat faces on straight cut edges, and an arc round each hinge.
- **The cuts:**

| part | cut |
|---|---|
| shoulder units | outboard of x 2.12 m, above 15.25 m |
| hip guards | outboard of 1.27 m, below 13.55 m |
| front and rear skirts | boxes |
| chest | above the waist plane |
| hips | the rest |
| hand | square to the forearm at the wrist |
| upper arm | above the plane square to it at the elbow |
| foot | under the cuff's plane |
| toe cap | ahead of its seam |
| thigh | above the knee's plane |

- **Hinge holes:** the knee, elbow and ankle are drilled round their hinge axes (radius 0.86 / 0.44 / 0.56 m).
- **Remesh:** each piece is remeshed on its own (SHARP octree; the remesh drops stray slivers) and decimated to its
  share of `T89N_TRIS` by area.
- **Bones:** every piece is wholly on its bone.
- **The back-face pass is gone** (`shaders/mech_inner.gdshader` deleted).
- **Cut faces:** flat, in the lower armour's tone.

**Modelled drums** (`joint_parts`). Each drum fills its hinge's hole and stands 0.08 m proud of the shells on both
faces, so the hinge reads as a part at any bend:
- **Knee:** the thigh's lower edge is an arc and the shin's top is a matching cradle round the drum.
- **Elbow and ankle:** the same.
- **Hip balls** stay.

**Triangles in game:**

| near | mid | far |
|---|---|---|
| 16.2k (34 pieces, drums included) | 5.6k | 2.7k |

**Posture.**
- `PG_LEAN` (9, 16): the torso leans from the hips.
- Chest lean: 10-14 degrees walking (to 20 on the nod), 20-31 running.
- Head ahead of the hips (measured in the side strip; `preview_t89n_skin` prints it): 0.7-1.1 m walking, 1.1-1.6 m
  running.
- The neck is only 4.15 m above the hips node, so 2-3 m would need a 30-45 degree lean.

**Kneel / get-up:** rig `down_grip` (-20, 35): t89n's rifles lie across the raised thigh and forward, not down
through the legs.

## Round 6 (the reviewer's round-5 verdict: 6/10, capped by the knee)

The reviewer: the look and faithfulness were far better than round 4's (the static A-pose alone ~8.5), but the
joints and deformation were worse.

**1. Rigid pieces everywhere** (`T89N_SPLIT=1`, the default).
- Every face is weighted 1.0 to one bone: its plate's, or for the few plates that run across a joint, the bone its
  centre is on.
- The surface is split along every edge between two bones. Nothing stretches.
- The openings are not capped (`T89N_CAPS=0`): flat caps cut across the visible surface.
- Instead the body's material has a second pass, `shaders/mech_inner.gdshader` (`MechT89N.skin_material`). It
  draws the shells' back faces dark, so an opened seam shows the dark inside of the armour, not the background.

**2. The knee.**
- **Hinge:** back at the kneecap block's level, 7.1 m, as on round 4's skeleton. Thigh 4.931, shin 5.515.
- **Pieces:** the kneecap block and the calf ride the shin whole.
- **Drum (`KNEE_DRUM`):** a modelled drum on the hinge axis, 1.3 m radius and 1.6 m long, inside the leg on the
  thigh bone. It is in the lower armour's tone. It fills the joint: at 0 degrees its ends show in the knee's side
  recess, and at 60-90 degrees the opened front shows the drum.
- **Hip balls (`HIP_BALL`):** a ball in each hip socket.

**3. Posture.**
- The pelvis pitches at most 5 degrees on the move (`PG_PELVIS_MAX`). The rest of the lean is the chest's, so the
  torso leans from the hips as one block.
- Measured: pelvis 5 degrees, chest 8-12 walking (a nod to 18 after each strike), 14-25 running.
- The walk's load is less (`PG_LOAD` 0.055 -> 0.03): the stance knee is 6-9 degrees mid-stance.
- The standing legs are straighter (rig `stand` (-8, 14): thigh 4, knee -6 instead of 12, -20). The knees no
  longer stand bent, which had opened their seams.

**4. The run.**

| | before | now |
|---|---|---|
| `PG_RUN_REACH` | 0.38 / 0.58 | 0.55 / 0.6: the heel lands well ahead of the hips |
| `PG_RUN_SPAN` strike | 0.96 | 0.985 |
| `PG_RUN_FLOAT` | 0.12 | 0.2: the hips rise 1.7 m in the flight |
| `PG_RUN_SQUAT` | 0.05 | 0.045 |

A run step is 26.6 m, 2.4x the walk's 10.9 m.

**5. Gait width.**
- Rig `splay` 6.5 degrees (8 read as a waddle to GPT): the legs always stand out at the hip, walking too.
- Stance `abduct` 6 -> 3.
- `PG_SWAY` 1.9 -> 0.9, `PG_ROLL` 1.3 -> 0.9.
- The feet now land about hip-joint width apart, with no crossing (front strips).

**6. The rear skirt** is its own bone (`RearSkirt`, on the hips at its top edge). It lifts as a thigh swings back
past 5 degrees (70%) and a little as one comes up high in front.

**7. Shading:** sharp edges past 22 degrees (was 40): flat faceted planes.

**Paint:**
- Crease plates the AO found deep had been frame-black and read as cracks. Now only real recesses are dark
  (`FRAME_AO` 0.12), as `dk`.

**Still open:**
- The kneel and get-up keyframes (rifles down beside the legs) are MechModel's shared ones.
- Small dark slivers show where the decimated seams open at a deep ankle or knee bend.

## The build: `tools/blender/t89n_mesh_build.py`

```
blender -b --python tools/blender/t89n_mesh_build.py -- SPLIT.fbx assets/tsf/t89n --work=DIR [--stage=all|reduce|rig]
```

**Reduce.**
- **Scale and axes:** pod tops at 19.2 m, the same scale every t89n measurement uses (x 165). Turned to face +Y in
  Blender (-Z in Godot), with the machine's right on +X.
- **Hands:** cut at the wrists into parts of their own.
- **Remesh, then decimate.**
  - Torso, arms and legs: SHARP octree (depth 9 / 8 / 9). Flat plates stay flat and edges stay hard.
  - Head, caps, waist and hands: VOXEL. The octree's non-manifold pinches stopped their decimation short.
  - Then a quadric decimation to each part's share of `T89N_TRIS` (22000).
- **LODs:** coarser VOXEL remeshes of the raw parts, decimated.

| | near | mid | far |
|---|---|---|---|
| triangles | 21.7k | 5.4k | 2.4k |

**Rig.** Bones, one per MechModel pivot that carries armour, plus MechT89N's own:

| bones | |
|---|---|
| hips, torso, head, skirt | |
| arm, fore, hand | per side |
| block | per side: the shoulder units |
| guard | per side: the hip guards |
| leg, shin, foot, toe | per side |

- **Faces to bones.** Every face goes to a bone by where it sits (`rule`):
  - **Shoulder unit:** outboard of x 2.12 m and above 15.25 m.
  - **Hip guards:** outboard of 1.27 m and under 13.55 m.
  - **Front skirt:** ahead of y 0.8 and narrower than 0.82 m.
  - **Waist:** a band at 13.9 m.
  - **Elbow:** a plane at its ring.
  - **Knee:** the plate seam, from the kneecap's top edge in front (8.05 m) to the calf's top behind (8.75 m).
  - **Foot:** the cuff, under 2.72 m.
  - **Toe cap:** ahead of its seam.
- **Rigid per plate.** The surface splits at its creases (35 degrees) into plates. A plate that is 70% or more on one
  bone is weight 1.0 on it.
- **Result:** 4768 of 4830 plates are rigid, and 32 vertices of 10163 blend.
- **`T89N_SPLIT=1`** splits the surface between bones and caps the openings instead. The bent knee then opened onto
  big flat dark caps, so it is off by default.
- **Paint.**
  - Per plate, a livery role: frame for plates the AO finds deep, lower armour for the hips and legs, main
    armour for the rest. The shoulder caps take the armour's colour.
  - Per vertex, a shade: AO.
  - Both go in the UVs, as in round 3.
- **Export:** `assets/tsf/t89n/t89n_skin.glb` and `rig.json` (the joints in Godot axes).

## The joints (Blender axes, the right side; `rig.json`, `MechModel.RIG_T89N`)

Measured off the model with grid renders and cross-sections (`slices`, `islands`, ortho renders with a metre grid):

| joint | where | m |
|---|---|---|
| hip | the thigh's axis at the hip | (1.5, 0, 11.95) |
| knee | the centre of the thigh's rounded lower end, seated in the shin's cup | (2.33, -0.3, 8.2) |
| ankle | the drum through the foot's cuff (caps on both faces) | (3.39, -1.13, 1.75) |
| toe hinge | the toe cap's seam on the sole | 1.55 ahead of the ankle, 0.35 up |
| shoulder | the shoulder cap's drum (the upper arm's axis runs up into it) | (2.6, -0.55, 16.9) |
| elbow | its ring | (4.0, -0.5, 13.85) |
| grip | the palm | (5.35, -0.3, 9.95) |

**The limbs** are the straightened lengths: thigh 3.853, shin 6.589, ankle 1.75, upper arm 3.356 and elbow to
palm 4.132. `hip_height` is the straight leg's, 12.692. The model's A-pose splays the legs 12.5 degrees and the
arms 24.6. The bind frames straighten them, and the stance puts the splay back.

`MechT89N._frames` warns if `RIG_T89N`'s lengths stop matching `rig.json`.

**The knee was tried at 7.45 m** (thigh 4.6, shin 5.8, nearer equal), in both modes:
- with weights blended across the seam
- with the surface split and capped, plus a "knob on the thigh" rule

At 60-90 degrees both opened the front of the knee, onto shards or flat caps. At 8.2 m the thigh's rounded end
turns about its own centre, and the joint stays seated. The walk didn't read differently between the two (the IK
gait plans the feet, not the angles), so the knee stays where the model hinges.

## In Godot: `scripts/mech_t89n.gd`

- **The skeleton follows the pivots.** As in round 3, the skeleton sits on the hips. `pose_extra` (the end of every
  `_pose`) first sets the extra pivots, then every bone:
  - `ShoulderBlockL/R`: the unit takes 30% of the arm's pitch and nods after each strike.
  - `HipGuardL/R`: 80% of the thigh's forward swing, 25% back, 60% of its splay, and a kick on each strike.
  - `FrontSkirt`: 60% of the leading thigh's swing past 15 degrees.
  - `Toe`: flat on the ground as the heel lifts.
- **The model's hands** ride hand bones. They show when the gun brings no hand of its own, and fold away (scale
  0.001) when it does.
- **The far silhouette** is the far level, skinned on the CPU (`far_arrays`, in `MechModel._bake_silhouette`).
- **Damage:** the skinned meshes take the armour material and the torso's wear (`MechModel._merge_parts`).
- **Hip racks:** on the guards' outer faces (`rack` 0.95, -0.1, 0.35).
- **Decals:** the shoulder units' outer ends.
- **No jump units or pintles yet.**

## The gait on this body (MechModel's planted IK gait, planted_gait styles only: t89n)

The reviewer's notes, and what was changed:

| note | change |
|---|---|
| no back-kick in the run | the swing knee capped at 70 degrees (`PG_SWING_KNEE`; the leg a little longer, the foot lower); the run's swing foot driven through under the hip early (smoothstep 0.08-0.75 of the swing, was 0.3-0.85); the lift peaks as it passes under the hip; `PG_RUN_LIFT` 0.27 -> 0.2 |
| lean 15-20 degrees running | `PG_LEAN.y` 18 -> 10 |
| stance knee ~25 degrees mid-stance running | `PG_RUN_SQUAT` 0.08 -> 0.05 |
| heel strike toe-up 12-15 degrees | `PG_STRIKE` 15 (unchanged) |
| trailing foot flat until ~20 degrees behind vertical | the heel lifts from 82% of the walk's stance (was 70%) |
| a slightly longer walk stride | `PG_REACH` 0.5 -> 0.56 |

**Measured** (`tools/preview_t89n_skin.gd cycle_side`, which now prints the chest's lean too):

| | walk 13 m/s | run 33 m/s |
|---|---|---|
| cadence | 1.19 steps a second | 1.44 steps a second |
| step | 10.9 m | 22.9 m |
| sole slide | 0.18 m on average, 0.34 at most | |
| stance knee | 5-39 degrees | strike 34-52 degrees, mid-stance 12-37 degrees |
| swing knee | 63-67 degrees at most | 70 degrees at most (the cap) |
| chest lean | 8-18 degrees | 13-25 degrees |
| hips lean | | 15-19 degrees |

## Performance

`tools/bench_tsf.gd STYLE 12 600 walk`: 12 machines walking, 1280x720, vsync off, two rounds alternated.

| | frame ms | posing ms | draws |
|---|---|---|---|
| v2 | 1.68 / 1.65 | 0.68 / 0.67 | 39 |
| t89n | 1.65 / 1.62 | 0.89 / 0.87 | 23 |

- **Triangles:** t89n's "visible" count, 33k, includes the mid mesh beside the near one. Only one of them draws
  at a time (visibility ranges).
- **Posing:** pose_extra adds ~0.02 ms a machine.

## Tools

- `tools/preview_t89s.gd`: the turnaround. Its `ref` pose for t89n is now the model's own A-pose.
- `tools/preview_t89s_moves.gd`: every movement.
- `tools/preview_t89n_skin.gd`: cycle strips, `joints`, and `video`. The video camera is now 52 m out and 10 m up,
  so the whole 19.8 m machine is in frame.

## Open

- **Livery:** one slate tone with dark joints. The design's two-tone, and the yellow accents placed per plate,
  aren't there yet.
- **The shoulder unit's underside:** check it against the kit's hollow shell. It is Meshy's shape as it stands.
- **The hatch:** no hatch bone. The stock boarding boxes sit inside the chest.
- **First-person arms:** still the Raijin's.
