# TSF t89n: the Type-89 on a new skeleton (Meshy test)

A separate test the Developer asked for, next to the procedural Type-89 (`t89`, docs/tsf_t89.md): build the
Type-89 Kagerou through Meshy, cut it up in Blender, give it a skeleton of its own and put it in the game as
`MechModel.style == "t89n"`.

- **Menu:** PARKED (hidden from Options, TSF MODEL, since 2026-10-13) until the Developer approves.
- **Per run:** `--tsf=t89n` (every machine built in that run: the player's, the wing's, MP peers' local copies).
- **v1, v2 and t89 are unchanged.** They keep the Raijin's rig (`MechModel.RIG`).

## Round 3c (2026-10-14): the knees and ankles re-placed, the shin guard plate removed

Round 3's proportions defeated the procedural gait, which is built for near-equal thigh and shin:
- **Knee at 8.0 m:** thigh 3.6 m against a 5.6 m shin.
- **Ankle at 2.7 m:** the foot rode a stilt.
- **Reference:** v2's legs are 4.4 m thigh, 4.6 m shin, 1.2 m ankle. The Developer's own Meshy auto-rig of this
  body has the knee at 6.5 m and the ankle at 1.9 m.

**The new joints (`J` in `tools/blender/t89n_skin_build.py`, `MechT89N.J`):**

| | round 3 | round 3c |
|---|---|---|
| knee | 8.0 m | (3.26, 6.8) m, in the knee block below its seam with the thigh |
| ankle | 2.7 m | (4.8, 2.1) m, in the foot's collar under the ankle ball |
| thigh | 3.6 m | 4.84 m |
| shin | 5.6 m | 4.95 m |

**`RIG_T89N`:**

| | |
|---|---|
| hip_height | 12.388 m |
| thigh_l | 4.8415 m |
| shin_l | 4.9469 m |
| ankle_h | 2.1 m |
| toe | 2.96 m (unchanged) |
| heel | 2.41 m (unchanged) |

The knee is a little above the Meshy rig's 6.5 m and the ankle a little above its 1.9 m: they sit at this mesh's
own knee block and ankle ball.

**Weights at the knee.** The leg's plates split at the knee's PLATE SEAM, not at the hinge:
- the seam is at 8.1 m in front (the knee block's top edge) and 9.45 m behind (the calf, tucked under the
  thigh's back plate)
- everything below it, the knee block and the whole calf, rides the shin whole; everything above rides the thigh
- only a 0.2 m blend across the seam itself
- no plate runs across the seam band (`fkey` in `stage_rig`), so no plate bends at the knee

**The shin guard plate is removed.** The Developer: "ditch the shin guard thing that comes up above the knee
toward the thigh ... it looks a bit odd anyway, can always re-add later".
- **What it was:** the tall plate that stood up from the knee block in front of the thigh, from 8.1 m to 11 m,
  standing off the thigh to y 1.8.
- **How it goes:** in `stage_reduce`, before the remesh, every face of it is deleted (`guard_squash`: above
  `GUARD_Z0` 8.1 m and ahead of the thigh's front surface), on both legs and all LODs. The hole is left open and
  the part's sharp remesh closes it into the thigh's front.
- **Tried first:** a cap filled in by hand came out as a wedge the plate's shape, and pressing the plate flat
  (`SHIN_GUARD_MODE=press`) left a fin.
- **Re-adding it:** `SHIN_GUARD=1` keeps the plate.

**Checks** (master's IK gait on the new lengths):

| | step | slide per footfall |
|---|---|---|
| walk 13 m/s | 1.95 steps a second, 6.7 m a step | 0.10 m average, 0.11 m at most |
| run 33 m/s | 2.40 steps a second, 13.7 m a step | 0.09 m average, 0.11 m at most |

QA, plain and with `--tsf=t89n`: all OK, 0 errors.

**Sheets in `builds/trailer/tsf/t89n_v3/`:**
- `t89n_r3c_skeleton_vs_v2.png`: the skeleton, t89n against v2
- `t89n_r3c_knee_plate_before_after.png`: the knee, before and after the plate came off
- `t89n_r3c_knee_weights.png`: the knee's weights
- `t89n_r3c_joints.png`: the knee at 0, 30, 60 and 90 degrees and the ankle at +/-30 (`preview_t89n_skin.gd joints`)
- `t89n_r3c_walk_run.png`: walk and run strips
- `t89n_r3c_legs_side.mp4`: in game, `--auto=legsside`

## Round 3 (2026-10-13): one skinned mesh on a TSF skeleton

Rounds 1 and 2 cut one Meshy surface into RIGID parts per limb. That sliced armour plates and left ragged
edges at the thighs, knees, wrists and shoulders, and the bent-knee stance made the rigid pieces slide against
each other. Round 3 cuts nothing. The model is ONE skinned mesh on an armature. Every armour plate rides one
bone whole, and only the undersuit across a joint blends.

### The source

The Developer's new Meshy model (in `models-inbox/t89n/`, not in git):

- `Meshy_AI__1013203426_part-segmentation.fbx`: Meshy's own segmentation into 9 parts (1.75M triangles), each
  a closed shell:
  - the torso, with the head and pelvis
  - the two hip guards
  - the two legs (thigh and shin, one part each)
  - the two feet
  - the two arms, each with its shoulder block
- `..._generate.fbx`: the full model (1.58M triangles), used only to compare against. It is a separate
  generation: it has an antenna and slimmer limbs that the segmented one lacks.
- No textures, no UVs. The colours come from the livery.

Jump units and pintle mounts are left off, as the Developer asked ("get walking and running sorted first").

### The build: `tools/blender/t89n_skin_build.py`

```
blender -b --python tools/blender/t89n_skin_build.py -- SEG.fbx assets/tsf/t89n --work=DIR [--stage=all|reduce|rig]
```

**Reduce.**
- **Scale and axes:** x155 (18.6 m tall), facing +Y in Blender (-Z in Godot), the machine's right on +X.
- **Hands:** cut off at the wrists by a plane square to the forearm, and the hole capped. The rifle carries
  the TSF's hand.
- **Remesh, then decimate.** A straight quadric decimation of Meshy's noisy surface to ~1% came out lumpy
  (sheet `t89n_r3_reduced_vs_raw.png`). So each part is first rebuilt on a grid:
  - **SHARP octree** (depth 8; depth 7 for the guards) for the torso, arms, legs and guards. It keeps flat
    plates flat and hard edges hard.
  - **Fine VOXEL** (3.5 cm) for the feet. The sharp remesh shattered their tangle of small pieces.
  - Then a weld, small specks dropped, and a quadric decimation to the part's budget.
- **Triangle budget:** torso 5.2k, arms 3.1k, legs 3.0k, feet 1.8k, guards 0.7k each. Near 22.4k in all.
- **LODs:** the mid (5.1k) and far (2.2k) meshes are coarser VOXEL remeshes of the raw parts, decimated. The
  octree surface has non-manifold pinches that stop a decimation short of the LOD budget.
- **Detail:** the Developer said "less sculpted detail is fine". The greebles go, the plates stay.

**Rig.** Seventeen bones, one per MechModel pivot that carries armour:

| bones | |
|---|---|
| hips, torso, head | |
| leg, shin, foot | per side |
| arm, fore | per side |
| block | per side: the shoulder blocks |
| guard | per side: the hip guards |

- **The joints (`J`):** fitted to this model's own joints by grid renders and cross-sections.
- **Faces to bones.** Every face goes to a bone by where it sits (`rule`):
  - planes across the waist, knee and elbow
  - a height for the head
  - the block, above its underside and off the upper arm's tube
  - two explicit leg regions:
    - the CALF, behind the knee and below the thigh's back plate, rides the SHIN whole
    - the thigh's tall FRONT PLATE rides the THIGH, down to its bottom edge
- **Rigid per plate.** The surface splits at its creases into plates (35 degrees, within a part). A plate never
  runs across a line a rule draws. A plate that is 72% or more on one bone is weight 1.0 on it. A vertex on any
  rigid plate goes wholly with the biggest one.
- **Blends.** Only the plates that run across a joint keep a smooth blend (waist 0.35 m, knee 0.3, elbow 0.3).
- **Result:** 5,727 plates, 5,715 of them rigid (99.8%).
- **Paint.**
  - Per plate, a livery role: frame (dark) for plates the AO finds deep, lower armour for the hips and legs,
    main armour for the rest.
  - Per vertex, a shade: AO by ray casts against the whole machine.
  - Both go in the UVs (u role, v shade).
- **Export:** `assets/tsf/t89n/t89n_skin.glb` (the armature with the near, mid and far meshes, skinned) and
  `rig.json` (the joints in Godot axes).
- **The detail map (Meshy's surface baked to a texture) is experimental and off** (`T89N_DETAIL`). The
  remeshed surface's UVs packed into thousands of slivers (9-21% of the texture used), and the bake missed much
  of it.

### In Godot: `scripts/mech_t89n.gd`

- **The skeleton follows the pivots.** MechModel poses its pivots exactly as for every style: stand, walk, run,
  jump, hover, NOE, HAF, aim, recoil, reload, knock-down and get-up, limb loss. After every `_pose`,
  `MechT89N.pose_skin` turns each bone to its pivot, in the hips' frame (the Skeleton3D sits on the hips).
- **Bind poses** (`_bind`, from `J`) map Meshy's A-pose onto MechModel's rest. Every limb hangs straight down
  its node's -Y, and the knee and elbow hinge on the node's X. So the mesh's splayed legs and arms straighten at
  rest, and the stance and the rig's `splay` give the splay back.
- **Two extra pivots:**
  - the shoulder blocks, on the torso: level, taking 18% of the arm's pitch
  - the hip guards, on the hips: taking 62% of the thigh's forward swing, 12% of its backward swing and 55% of
    its splay, so a thigh swung forward doesn't go through its guard
- **Lost limbs** (a hidden arm, shin or head) fold their bones up into the joint (pose scale 0.001). The plates
  weighted to them go with them.
- **Draws:** the near (22.4k) and mid (5.1k) meshes are two MeshInstance3Ds on one Skin, switched by visibility
  range at `NEAR_M` (110 m). Past `lod_far` the far mesh, posed on the CPU (`far_arrays`), is the usual
  one-draw silhouette.
- **Damage:** the skinned body is in the torso's damage list (one mesh: its wear scorches all of it).
- **Debris:** TsfDebris flings only the rifles. The body isn't in `_part_mis`.
- **Jump units and pintles:** `MechModel.no_units` / `no_pintles` hide them for good. Their posing is skipped
  (gimbals, plumes, flames, smoke, the guns' barrels). The pintle deploy servo still runs for whatever waits on
  it.

**`RIG_T89N`:**

| | |
|---|---|
| hips (rest, legs straight) | 12.36 m |
| waist over hips | 1.2 m |
| head on torso | 3.5 m |
| shoulders | +/-3.2 m, 3.2 m up |
| upper arm, forearm to grip | 2.86, 4.05 m |
| thigh, shin, ankle | 3.58, 5.58, 2.7 m |
| sole (toe, heel) | 2.96, 2.41 m |
| splay | 4 degrees |
| stance `t89n` | abduct 6, toe-out 3 |

The knee was first at 7.3 m, in the middle of the calf. It bent like rubber, "a bit duck waddle" (the
Developer). It is now at 8.0 m, where the thigh's front plate meets the shin and the calf tucks under the
thigh's back plate. Sheet: `t89n_r3_knee_before_after.png`.

### Feet planted: `MechModel.planted_gait` (t89n only)

**Why v2's feet skate.** Every style's walk cycle runs on `stride`, which whoever drives the model advances at
speed / 7 m a radian: a 44 m cycle. The legs' own steps cover far less than that. A planted v2 foot slides
7.4 m a footfall walking (13 m/s) and 4.8 m running (33 m/s).

**What planted_gait does:**
- **Its own phase (`_plant_phase`).** A cycle is D / beta metres. D is how far the ankle runs back under the
  hip from the strike to the toe-off, worked out from the gait and this rig's leg lengths.
- **The stance thigh (`_plant_thigh`).** On the ground, the thigh is solved each frame so the ankle runs back at
  an even rate.
- **The sway is taken out of the stance leg.** The hips' side sway is removed from the leg on the ground.
- **Less rock.** The hips' yaw swing is cut to 30% and their side rock to 45%. That is the "duck waddle" fix,
  together with the knee.
- **Boost skimming** keeps the old rate.

**Measured** (`tools/preview_t89n_skin.gd cycle_side`, the flat sole's slide while it is down):

| | walk 13 m/s | run 33 m/s |
|---|---|---|
| v2 | 7.36 m average, 10.2 m at most | 4.80 m, 6.75 m at most |
| t89n | 0.24 m, 0.86 m at most | 0.59 m, 1.15 m at most |

**Gait angles.** The joint angles are v2's own gait (the GAIT tables, the left leg by eighths of its cycle):

| | stance knee | swing knee | thigh |
|---|---|---|---|
| walk | -24 to -31 | to -64 | -8 to +36 |
| run | -26 to -42 | to -92 | -19 to +50 |

**Hips:** side sway +/-0.17 m and roll +/-1.3 degrees walking (v2: +/-0.39 m, +/-2.9 degrees).

**Footsteps:** the cockpit's footstep sounds still follow the pilot's `stride`, so with t89n they don't match the
drawn steps in a chase view. If the Developer likes the planted feet, the pilots' stride rate can switch to the
same cycle for every style.

### Animation LOD (every style)

The Developer: "other TSFs don't have to be calculated if they aren't visible to the player(s), and even if
they are, they can be simulated more crudely." `MechModel._process` now poses by the machine's height on screen
(`ANIM_PX`):

| on-screen height | posed | crude pose |
|---|---|---|
| 110 px or more | every frame | no |
| 55-110 px | every 2nd frame | no |
| 26-55 px | every 4th frame | yes |
| under 26 px | every 8th frame | yes |
| past `lod_far` | not posed (the silhouette, as before) | |

- **Crude pose:** no foot IK on the ground and no plume clearance.
- **Off screen** (the bounding sphere outside the camera's frustum): not posed at all.
- **Skipping machines** step their springs with the time gathered. They are staggered (`_anim_n` starts at a
  random count), so no frame takes them all.
- **Catching up.** Coming back on screen, the machine gets one full pose at once, before the frame draws. Any
  gameplay read gets one too, before the read: rifle_muzzle, rifle_bore, pintle_bore, pintle_muzzle,
  rifle_port, nearest_rifle and part_world. The hidden player model keeps its 60 Hz cap.
- **Off switch:** `--anim-lod=off`.

### Performance (RTX 4090, windowed 1920x1080, vsync off, `--cpuprof --prof --vsync=off`; shared PC, runs alternated)

**Per machine.**

| | draws | full-detail triangles |
|---|---|---|
| v2 | ~34-36 | ~10.5k |
| t89n | 7 (the body, the two rifles, the hip racks, decals) | the body 22.4k |

- **Mid and far:** t89n's mid mesh is 5.1k, its far silhouette 2.2k (v2: ~2.3k mid, 5.3k far).
- **The detail map is off,** so t89n has no textures.
- **Skinning** is the GPU's: one skinned surface a machine.

**The whole wing on t89n against the whole wing on v2** (`--tsf=` applies to every machine built), with the
animation LOD on and off (`--anim-lod=off`). Two runs each:

- **lj_line_engaged** (`--auto=live`): 4 machines in a LASERJAGD fight. Medians of the PROF lines, PERF at the
  end.
- **wing_brawl** (`--auto=legs`): the player walking then running in the chase view, the wing fighting a herd
  round them.

| scene | style | anim LOD | fps (PROF median) | fps mean / 1% low | draws | prims M | world GPU ms | model CPU ms a frame |
|---|---|---|---|---|---|---|---|---|
| lj_line_engaged | v2 | off | 174 / 171 | 167 / 30, 169 / 56 | 474 / 480 | 1.26 | 1.02 / 0.98 | 0.420 / 0.426 |
| lj_line_engaged | v2 | on | 172 / 176 | 167 / 60, 178 / 61 | 478 / 476 | 1.27 | 0.92 / 0.98 | 0.079 / 0.073 |
| lj_line_engaged | t89n | off | 171 / 176 | 176 / 57, 184 / 63 | 480 / 476 | 1.26-1.27 | 0.96 / 0.99 | 0.347 / 0.337 |
| lj_line_engaged | t89n | on | 179 / 181 | 163 / 51, 185 / 60 | 479 / 476 | 1.27-1.28 | 0.95 / 1.01 | 0.072 / 0.062 |
| wing_brawl | v2 | off | 210 / 245 | 216 / 79, 244 / 94 | 338 / 346 | 1.05-1.06 | 0.70 / 0.77 | 0.624 / 0.583 |
| wing_brawl | v2 | on | 242 / 237 | 244 / 96, 234 / 76 | 340 / 345 | 1.02-1.06 | 0.75 / 0.68 | 0.288 / 0.281 |
| wing_brawl | t89n | off | 231 / 255 | 230 / 83, 248 / 92 | 316 / 321 | 1.08-1.09 | 0.85 / 0.75 | 0.537 / 0.529 |
| wing_brawl | t89n | on | 276 / 271 | 271 / 104, 270 / 97 | 311 / 312 | 1.06-1.10 | 0.73 / 0.74 | 0.262 / 0.229 |

**8 and 12 machines.** MP-sized, from `tools/bench_tsf.gd` with `walk`: a grid of machines walking 6 m circles,
1920x1080, two rounds alternated. All of them are near and on screen, the animation LOD's worst case.

| machines | | frame ms | posing ms | draws |
|---|---|---|---|---|
| 8 | v2 | 1.76 / 1.69 | 0.81 / 0.79 | 37 |
| 8 | t89n | 1.44 / 1.51 | 0.71 / 0.75 | 17 |
| 12 | v2 | 2.88 / 2.39 | 1.35 / 1.17 | 37 |
| 12 | t89n | 2.22 / 1.85 | 1.13 / 0.99 | 21 |

With the animation LOD off: 8 machines 2.02 / 1.64 (v2) and 1.65 / 1.62 ms (t89n); 12 machines 2.64 / 2.59 and
2.36 / 2.00 ms.

**Reading it:**
- **Draws and frame time.** t89n draws 5x fewer meshes a machine, and its frame time is lower than v2's at 4, 8
  and 12 machines.
- **GPU.** World GPU time is the same within the noise (the skinning pays for its 2x triangles).
- **Posing.** pose_skin and the planted gait add ~0.01 ms a machine. That is under the ~0.1 ms of MechModel's
  own posing, which the merged-part styles pay too.
- **The animation LOD** halves the model CPU in the brawl and cuts it 5x in the fight (most of the wing is off
  screen or small there), for every style.
- **The bench** puts every machine near, in view and full detail, so the LOD saves little there.

**Pop check** (`tools/style/pop_check.py` on `brawl_front.mp4`, 2-13 s, against the same with
`--anim-lod=off`). The battle isn't deterministic (the smoke and the explosions differ run to run), so the counts
don't compare one for one: 22.9k against 17.1k block events, with the worst events in both being explosions and
smoke. No machine pops visibly in either capture when it comes into view or changes rate.

### Sheets: `builds/trailer/tsf/t89n_v3/`

- `t89n_r3_reduced_vs_raw.png`: the raw full model, the raw 9-part segmentation and the game's near mesh
  (front, 3/4, side, back).
- `t89n_r3_lods.png`: the near, mid and far meshes.
- `t89n_r3_skeleton.png`: the skeleton overlay.
- `t89n_r3_weights.png` and `t89n_r3_knee_weights.png`: the plates coloured by bone, and the knee close up.
- `t89n_r3_walk_run.png`: walk (13 m/s) and run (33 m/s), side and front, 8 frames over one cycle each
  (`tools/preview_t89n_skin.gd cycle_side|cycle_front SPEED`).
- `t89n_r3_knee_before_after.png`: the legs close up, before and after the knee fix.
- `t89n_r3_joints_bent.png`: knees (deep crouch), hips, elbows and shoulder bent, in game.
- `t89n_r3_standing.png`: standing, in game.
- `t89n_r3_poses.png`: idle, walk, NOE, HAF, fire, reload, knock-down, and broken (head, left arm and right shin
  lost) (`tools/preview_tsf_v2.gd`).
- **In game,** Movie Maker captures (`--auto=legs` / `legsfront`: a slow walk to 6 s, then the run):
  - `t89n_legs_chase.mp4` and `t89n_legs_front.mp4`: the chase and front-chase views, each with `_tiles.png`
  - `brawl_front.mp4`: wing_brawl front chase, the whole wing on t89n

**QA** (`tools/qa_sweep.py --jobs 2 --only "wingdeath$|dbg_board_tsf|pause-mission|mp_sortie_together$"`):
plain and with `--extra=--tsf=t89n`, all 4 jobs OK, with 0 script errors, errors, warnings and leaks.

### Left to do

- **Paint:** the colour roles are coarse (AO-picked frame plates, a two-tone body). A clean detail map needs UVs
  made for it (a plate-wise unwrap, not a smart project of the remeshed surface).
- **Jump units and pintle mounts:** for this body. The Developer's references for the jump unit are in
  `art-inbox/kagerou/`.
- **The hatch:** the chest hatch is not a bone yet. The boarding hatch, cockpit block and lift are the stock
  boxes inside the chest.
- **Debris:** split the far mesh by bone for TsfDebris.
- **Running feet:** the slide is 0.6 m (walking 0.24 m). A foot lock (IK to the planted point) would take it
  to zero.
- **First-person arms:** `fp_arms.gd` is still the Raijin's.

## Round 2 (superseded by round 3): the Developer's own Meshy model

(Its game assets, `assets/tsf/t89n/t89n_parts.glb` and `t89n_detail.png`, were removed in round 3. They are in
the git history, and `tools/blender/t89n_build.py` still rebuilds them.)

The Developer judged round 1 "a mess" (a lumpy surface, broken-up parts) and made their own, cleaner Meshy
model: `models-inbox/dev/t89_dev.glb`. It is not in git. Everything in the game now comes from that model;
sections 1 to 6 below describe round 1 and are kept for the record.

### The Developer's edits first: `tools/blender/t89n_dev_edit.py`

```
blender -b --python tools/blender/t89n_dev_edit.py -- t89_dev.glb t89_dev_edit.glb
```

The edits follow the Developer's notes and their rough edit of the side view. They are smooth, weighted moves of
the welded surface, so nothing is cut or torn:

- **Thigh guards** (the "US" boxes and the panels under them): scaled to 78% about their hinge at the hip.
- **Chest / cockpit block:** its projection ahead of the chest's front line kept at 35%.
- **Codpiece and the guards' faces:** pressed back toward the thighs' front line (40% of the projection kept).

Sheets: `t89n_dev_edit_before_after.png` (front, 3/4, side) and `t89n_dev_edit_closeup.png`.

### The build: `tools/blender/t89n_build.py`

```
blender -b --python tools/blender/t89n_build.py -- t89_dev_edit.glb assets/tsf/t89n
```

1. **Weld and decimate.** Weld the surface and cut the hands off. Then decimate it once, as a whole and
   symmetric: 51k to 20k triangles (`T89N_TRIS`). It is not decimated harder, to keep it clean.
2. **Cut at the joints.** The knee, elbow, ankle, wrist, waist, neck, hip line and shoulder line each get a
   real plane cut through the faces round them.
3. **Keep plates whole.** The surface is split into armour patches at its creases (`T89N_SEAM`, 35 degrees).
   A patch that lies mostly in one part goes to that part whole, so a plate is not sliced by a joint's plane.
4. **Legs.** The legs are NOT straightened. They keep the model's own splay, and only their pivots run straight
   down the hip joint's line. The walk, crouch and NOE swing the legs about X, which is the same about any point
   along the knee's axis. Straightening them in round 1 opened every knee and ankle.
5. **Arms.** The upper arm and forearm are straightened as before.
6. **Shoulder blocks.** The blocks are their own parts (`block_l` / `block_r`) on the torso, so they stay level
   while the arm swings under them.
7. **Smoothing.** Smooth shading with sharp edges past 50 degrees.

### Paint

- **Roles.** Each face gets a livery role (main, lower, dark, frame or accent) in its second UV, with a
  majority filter so no speckles are left.
- **Detail map.** Meshy's texture becomes `assets/tsf/t89n/t89n_detail.png` (`tools/t89n_detail.py`): a
  grey multiplier on the livery paint, through Meshy's own UVs. It carries the panel lines and soft shading.
- **Markings removed.** The markings (the roundel, "AF 33 021" and "US") are filled in. The game's own decals
  go on the shoulder blocks: the number and the shoulder mark.
- **Shader.** `shaders/mech.gdshader` has a `use_detail` switch, on only for the t89n material
  (`MechT89N.material`). `MechV2.append_mesh` carries a part mesh's UVs.

### In the game

- **Joint fillers.** A dark drum sits inside each knee and each hip so a bent joint shows no daylight.
- **Units, cannons and LOD.** Jump units come from v2, cannons from the shared mount pylon. The mid LOD and
  the far silhouette both use the 1 m vertex-clustered LOD (`MechT89N.with_lods`).
- **The new skeleton (`RIG_T89N`).** Hips 11.72 m. Thigh 4.19, shin 4.39 and ankle 2.65 m. Shoulders at
  ±4.19 m, 1.27 m above the waist. Upper arm 2.35, forearm to grip 3.07 m.
- **Stance.** The `t89n` stance is almost unsplayed (abduct 1, toe-out 4), because the mesh already stands
  splayed.

### Checks

- **Views and poses.** All views and poses render: NOE, HAF, walk, fire, reload, hatch, fallen, broken and
  deploy.
- **In game.** Standing, walking, a wingmate, NOE (F3 front) and pintles deployed and firing all work.
- **QA.** `qa_sweep --only "wingdeath|dbg_board_tsf|pause|mp_sortie_together"`: all 10 jobs OK with 0 errors,
  both plain and with `--tsf=t89n`.

**GPT's critique against the reference:** cleanliness 7.2/10, faithfulness 8.3/10, "substantially cleaner
than Round 1". It still sees:

- thin slivers on the outer thigh-guard corners
- shards round the knee caps and at the top of the shins
- ragged wrist and rifle-hand edges
- shoulder blocks angled up rather than horizontal

### Perf (per machine)

| | v2 | t89 | t89n |
|---|---|---|---|
| armour parts | 21 draws, 5.3k tris | 19 draws, 8.5k tris | 21 draws, 23.5k tris |
| all visible meshes | ~36 draws | 34 draws, 14.1k tris | 36 draws, 29.1k tris |
| mid LOD | 2.3k | 3.3k | 2.0k |
| far silhouette (1 draw) | 5.3k | 8.5k | 2.0k |

**Over budget on purpose.** The full-detail triangle count is over the ~13k target, as the Developer allowed
for a clean surface. Draws are the same as v2, and the mid and far LODs are cheaper than v2's.

### Sheets: `builds/trailer/tsf/t89n/`

- `t89n_r2_vs_raw.png`: the game model beside the raw (edited) Meshy model in Godot. Front, 3/4, side, back,
  plus legs and chest close-ups.
- `t89n_r2_ingame.png`: the in-game shots.

## 1. Meshy and the GPT approval gate

**The Developer's rule:** no Blender or rig work until GPT approves the Meshy model as a faithful match. Each
attempt was rendered (front, 3/4, side, back: `glb_turnaround.py`, widened so the shoulders fit) next to the
references and sent to GPT in its own room (`docs/rooms/tsf-t89n/chatlog.jsonl`).

**Mid-task change from the Developer:** the Developer added `art-inbox/type 89 - reference.webp`, a clean
front 3/4 view of the canonical machine. It is third-party art, so it is not in the repo. It became the
PRIMARY input and the gate's yardstick, because the concept sheet was too "busy". The concept sheet
(`docs/art/tsf/type89_kagerou_concept.png`) is now used only for styling: the colours.

| # | Meshy input (multi-image-to-3d, `meshy-7.1`, 50k remesh) | GPT | Verdict |
|---|---|---|---|
| 1 | concept front + side + back (background removed, 4x) | 8.2 / 10 | approved against the concept, superseded by the reference |
| 2 | concept front only (image-to-3d) | 6.2 / 10 | not approved: invented side and back |
| 3 | the reference alone | 8.4 / 10 | approved |
| 4 | the reference first, then concept front + back | 7.7 / 10 | not approved: the concept thinned the legs |
| 5 | **the reference alone, `pose_mode: a-pose`** | **8.6 / 10** | **approved; GPT: "build from attempt 5"** |

- **The built source:** attempt 5 (Meshy task `01a13603-3f11-77f0-98ae-fd9fe7d7f05c`; raw GLB in
  `models-inbox/t89n/b3_ref_apose.glb`, which is not in git).
- **Why the A-pose:** the limbs stand clear of the body, which makes cutting them cleaner.
- **Cost:** 30 credits a generation.
- **Tooling:** `tools/gpt-room/meshy.mjs` now has `makeModelMulti` (1-4 views, the first is the front).
- **GPT's follow-up on the finished in-game model:** 8.2 / 10, "still reads clearly as the reference Type-89
  in motion". Its top three fixes are listed under "Left to do".

## 2. Blender: `tools/blender/t89n_build.py`

```
blender -b --python tools/blender/t89n_build.py -- models-inbox/t89n/b3_ref_apose.glb assets/tsf/t89n [--sheet=DIR]
```

1. **Clean.** Weld the vertices, cut the hands off (the rifle carries the TSF's hand, as on every TSF),
   then decimate the whole surface once, symmetric, to `T89N_TRIS` (7400). Make the normals
   consistent, because the game culls back faces. Decimating each part after the cut tore every cut edge.
2. **Cut.** Every face goes to a part by its centre (`classify`: distances to the bones plus a few hard
   rules). The parts:
   - head, torso, chest hatch and pelvis (with the "US" hip armour)
   - per side: shoulder block with upper arm, forearm, thigh, shin and foot

   Shards are dropped. Every cut is capped with a dark "frame" cap, so no joint shows the inside.
3. **Rest pose.** MechModel's limbs hang straight down their node's -Y, so the A-pose limbs are rotated
   onto it:
   - the upper arm about the shoulder, the forearm about the elbow
   - the thigh about the hip, the shin about the knee
   - the foot and the shoulder block keep their angles

   The scale is 9.75 m per Meshy unit: 18.6 m tall.
4. **Paint.** Each face's texture becomes a livery role (main, lower, dark, frame or accent) plus a shade
   (the panel lines and tones), carried in its UV. `MechT89N` turns them into vertex colours from the
   machine's own livery. The stock paint is the Kagerou's slate, charcoal and yellow (`Livery.for_kagerou`),
   and any other scheme works too. A camo scheme gets its base colour, since there are no pattern UVs.
5. **Output.** `assets/tsf/t89n/t89n_parts.glb` holds one object per part, with its origin on its pivot.
   `rig.json` holds the pivots, which are copied into `MechModel.RIG_T89N`.

## 3. The new skeleton

`MechModel.RIG` is the Raijin's skeleton, kept exactly as it was. `MechModel.RIGS` gives a style its own; only
`t89n` has one. A model copies its rig once in `_init`, and everything that used the shared constants now
reads it:

- **Nodes:** the hips, torso, head, arms, elbows, the rifle grip, the hip joints, knees and ankles, the jump
  units and the back fins.
- **Leg IK and stance:** `_leg_ik`, `_leg_h` and `_stance_of` are per model now, and the stance cache is keyed
  per rig. The sole length comes from the rig's toe and heel.
- **Hip height:** the hips' height in the air and on the ground (`_hip_h`, `_hip_j`), and the knock-down's
  standing height.
- **Reload:** the reach is two-bone IK from this rig's shoulder on its arm lengths, to its hip racks. The racks
  move with the rig (`rack`).
- **Rifle and pintles:** the rifle node sits at the rig's grip; the pintle mount is the rig's `pintle`.
- **Boarding:** the hatch is at the rig's hinge. The cockpit block, its lift and the bay move by the rig's
  `cockpit` offset, so the block sits inside the narrow chest.

| | Raijin (v1, v2, t89) | t89n |
|---|---|---|
| hips (rest) | 10.35 m | 12.35 m |
| thigh, shin, ankle | 4.4, 4.6, 1.2 m | 4.33, 5.52, 2.21 m |
| sole (toe, heel) | 1.4, 2.6 | 2.4, 2.2 |
| waist over hips | 0.6 | 1.27 |
| shoulders | +/-3.0, 3.9 up | +/-3.75, 2.63 up, 0.49 back |
| upper arm, forearm to grip | 3.4, 3.3 | 2.41, 3.78 |
| head on torso | 5.05 up | 2.54 up |
| stance | "wide" | its own `t89n`: the reference's planted A-frame (abduct 8, toe-out 10) |

**What works unchanged:**
- the standing stance, walk, run and bounding stride
- the leg jump, the hover legs and the NOE, dive, flare and HAF poses
- feet on uneven ground
- aiming and recoil, the reload at the hip
- the pintles: deploy, aim, fire, jam and torn-off stump
- the jump units: gimbals, plume clearance and smoke
- the hatch, cockpit block and lift
- knock-downs and get-ups, limb loss and damage wear
- decals, clingers, the far silhouette and the flight recorder

**From v2:** the jump units are v2's (`MechV2.build_units`), because the Meshy model has none. The pintle
mast, yoke and cannon are MechModel's.

**Mid LOD:** `MechT89N.with_lods` clusters vertices on a 1 m grid. `MeshLod.with_mid` is built for box parts
and tore the Meshy surface, and so did Godot's own simplifier: every face has its own vertices.

## 4. Sheets: `builds/trailer/tsf/t89n/`

- `t89n_meshy_attempts.png`: the 5 attempts, each with GPT's score, beside the reference and the concept.
- `t89n_approved_vs_reference.png`: attempt 5 against the reference and the concept.
- `t89n_cut_parts.png`: the parts, whole and exploded, with the pivots.
- `t89n_skeleton_old_vs_new.png`: the skeleton overlays, Raijin against t89n
  (`tools/preview_tsf_skeleton.gd --tsf=...`; the tool now lets the pose settle before it draws).
- `t89n_model_vs_reference.png`: the model as built in game (front, 3/4, side, back) against the
  references.
- `t89n_poses.png`: NOE, HAF, walk, fire, reload, pintles deployed, hatch, fallen and broken
  (`tools/preview_tsf_v2.gd`).
- `t89n_ingame.png`: Movie Maker captures (`tools/trailer/capture.sh ... --tsf=t89n --nohud`):
  - standing and walking: `--auto=walk --chase`
  - a wingmate: `--debug-scene=tr3_hands --trcam=2:front:26`
  - NOE: `--auto=front`, the F3 front chase
  - the pintles: `--pintlesweep=2`
- `t89n_v2_t89_t89n.png`: v2, t89 and t89n side by side.

## 5. Performance

Per machine, full detail, counting every visible mesh (rifles and pintles included):

| | draws | triangles |
|---|---|---|
| v2 | 36 | 10,516 |
| t89 | 36 | 12,800 |
| t89n | 34 | 14,066 (+10% on t89) |

| | v2 | t89 | t89n |
|---|---|---|---|
| armour parts (merged, one draw each) | 21 / 5,048 tris | 21 / 7,332 | 19 / 8,598 (incl. v2's units) |
| mid LOD | 2,177 | 2,905 | 1,976 |
| far silhouette | 1 draw | 1 draw | 1 draw |

- **Per-frame cost:** the same posing code; the rig values are instance variables instead of constants.
- **Build:** the GLB is loaded once and each paint's meshes are cached. The Blender parts total 7,950
  triangles. `T89N_TRIS` trades looks against triangles; 7400 was chosen to stay near the ~13k target.

## 6. QA (2026-10-13)

`tools/qa_sweep.py --jobs 2 --only "wingdeath|dbg_board_tsf|pause|mp_sortie_together"`:

- **With `--game-args=--tsf=t89n`:** all 10 jobs OK, with 0 script errors, errors and warnings.
- **Plain (v2):** all OK except wingdeath-gen. It failed once on the known luck case (03 eaten with no clip,
  see docs/tsf_t89.md) and passed on a re-run.

The in-game captures logged no script errors.

## Left to do

GPT's top three fixes:

1. **Shoulder blocks:** lay them flatter and more horizontal at rest. They sweep up like wings; the
   reference's blocks are near-horizontal boxes. The block could also ride a pivot of its own, apart from the
   upper arm.
2. **Feet:** broader, heavier wedge feet. The decimated Meshy feet read curled and fragmented.
3. **Waist:** a longer exposed waist. Shorten the chest underside and the pointed front plate that bridges
   chest and pelvis.

Other work:
- The forearms are thin after the hands were cut off.
- The cut caps and the "frame" role leave some dark faceted patches; a cleaner role map would help.
- The first-person arms (`fp_arms.gd`) are still the Raijin's.
- The per-face roles give flat colour patches. A painterly re-bake (`meshy_clean.py`-style) would look softer.
