# Native TSF posing: plan (2026-11-29) and what the probe found

**Why:** at the Developer's settings (MODEL DETAIL FARTHEST, EFFECTS & ANIMATION HIGH) THE SEAWALL poses about 2 TSFs fully per
frame at about 0.55 ms each, 1.1-1.5 ms a frame. The `mdl.*` sections under `--cpuprof` (c8d170098) show the cost spread
evenly, with no single hot spot:

| part | ms a pose |
|---|---|
| arms (`_pose_arms`) | 0.14 |
| leg angles (the per-leg loop) | 0.10 |
| gait setup (stride, IK plan) | 0.09 |
| pintles (`_pose_pintles`) | 0.08 |
| finger hands (`TsfHands.update`) | 0.07 |
| jump units, motion, the rest | ~0.07 |

**The code:** about 1,700 lines over 15 functions (`_pose` 598, `_pose_arms` 248, `_brace_pose` 186, `_down_anim` 163,
`_motion` 122, `_pose_pintles` 112, `_pg_ik` 104 ...), hundreds of state fields (springs, eases, phases), and calls into
MechV3, TsfHands, SwordMocap / SwordGround, Terrain and the rig dictionaries. It ends in 40-60 Node3D transform writes a pose.

**The catch:** this is the most actively changed code in the game (Pose Lab, the sword mocap, finger hands, the gaits). In
C++ every tweak is a native rebuild, and a GDScript copy and a C++ copy drift apart. So port only what's stable, and only
after measuring that it's the maths, not the node writes.

## Steps

1. **Probe (about an hour, no behaviour change).** Time the node transform writes apart from the maths in one pose (a
   `--cpuprof` section around the writes). If the writes are most of the 0.55 ms, a native port won't help much: go to step
   1b instead.
   - 1b. Fewer writes: skip writing parts that can't be seen at a model's distance (hand fingers, fins, gimbals past
     MODEL DETAIL's mid range), and parts whose value didn't change since the last pose.
2. **Port the stable kernel: the legs and gait** (`_gait_leg`, `_pg_ik`, `_plant_phase`, `_leg_h`, `_leg_ik`, the per-leg
   loop's maths). These haven't changed since the gait checkpoint (tag checkpoint-gait-v4-2026-10-18). Add a `PoseCore` class
   to the existing native extension (native/swarm, built by tools/build_native.sh). GDScript keeps the weights and the
   decisions; the C++ returns the leg angles, and GDScript still writes the nodes. Expected about 0.19 -> 0.04 ms a pose.
3. **Parity check, as the tracers had:** `--pose-parity` runs both paths each pose and counts any joint angle more than
   0.01 degree apart; PASS needed on a walk, run, NOE, landing and fall debug scene. `--pose-gd` keeps the GDScript path for
   A/B and as the fallback when the dll lacks the class.
4. **Measure** on the SEAWALL hold bench (docs: memory seawall-bench-2026-11-28) and the `mdl.*` sections, repeated runs.
5. **Only if that pays and the Developer wants more:** the arms' IK maths (`arm_ik`, the aim basis), the same way. Leave the
   sword, hands, braces and falls in GDScript: they change too often.

**Not doing:** a full port of `_pose`. Too large, too often changed, and the node writes stay either way.

**Expected total:** steps 1-2 about 0.15-0.25 ms a pose, 0.3-0.5 ms a frame at the Developer's settings. A full port might
reach 1 ms a frame but at the cost above.

## Results (2026-11-29: steps 1-2 measured, the port not done)

- **Step 1, the probe** (`--pose-probe`): a pose changes about 24-27 parts, and writing them all again costs 0.011-0.014 ms of
  a 0.55-0.69 ms pose: **2%**. The node writes are not the cost, so step 1b (fewer writes) can't help either.
- **The legs are used**: 76% of THE SEAWALL's poses are on the legs (standing or walking on the wall), so the gait code runs.
- **Step 2's kernel is small**: `mdl.kernel` (`_gait_leg`, `_pg_ik`, `_leg_h` as called in the pose) is **about 3%** of a
  pose. Porting it would save ~0.02 ms a pose: not worth a second copy of the code in C++.
- **Where the time is**: spread over the whole of `_pose` and its helpers, a few hundred GDScript statements a pose (arms
  ~25%, the rest of the legs' loop and the gait setup ~30%, pintles ~13%, hands ~11%, catch-up poses on top). Only a port of
  most of `_pose` would cut it, the full port judged above as too costly to keep up while the animation is still changing.

**So:** not porting. Left in for later: `--pose-probe` and the `mdl.*` / `mdl.kernel` sections. If the animation work settles
(the release plan's polish phase), the full port is the lever: about 0.4-0.5 ms a pose saved, ~1 ms a frame at the
Developer's settings. Meanwhile EFFECTS & ANIMATION (CPU) STANDARD instead of HIGH is the cheap one.

## 2026-12-13: posing every 2nd frame tried instead

Full poses every 2nd frame, the parts eased between in C++: 0.15 ms a frame in third person, nothing from the cockpit; taken out.
Most of what `model` showed was the sword trail, now in C++: docs/half_rate.md.

## 2026-12-15: the gait and legs in C++ (THE NATIVE POSE), built, OFF, for 0.7.6

The Developer: "Yes, C++ pose"; then "this will go into 0.7.6 as its a big job". `PoseCore.legs` (native/swarm/src/pose_core.cpp)
is `_pose`'s "jump mode" block and the legs' loop with their helpers (`_plant_phase`, `_gait_leg`, `_pg_ik`, `_pg_hip`,
`_pendulums`, the rig's run / move tables, DynPose's part), line for line; `PoseNative` (scripts/pose_native.gd) packs the
model's numbers, the C++ returns the joints and the changed state, the script writes them and carries on (jump units, back
guns, arms, the rest: `_pose_units` and `_pose_tail`, split out of `_pose` so both paths share them). The layout of the
hand-over is generated (tools/gen_pose_native.py); the tuning constants are read from MechModel, one copy.

- **On only with `--native-pose=1`.** Used for poses whose feet aren't laid on the ground (THE DISTANT POSE's, the crude
  tiers', anything off the legs); not for the NOE skate pose or a sword move's own feet.
- **Parity** (`--pose-parity`, tsff_15, NEAR): 18,000 poses, 5 with a value apart, the worst 0.12 degree on a knee (not
  traced; thought to be the script's own once-a-frame cache of the hips' height); a second run 16,000 poses, none apart.
- **What it saves** (same run, the same poses, sub timers on so both read high): the script's gait and legs 153 us a pose,
  the C++ 72 us: its sums 8.5 us, **packing 34.5 and unpacking 29**. So the arithmetic is ~18 times quicker and the
  hand-over eats most of it: about 0.08 ms off a ~0.56 ms pose, ~0.3 ms a frame at 15 TSFs. Whole-frame A/B runs on a
  loaded machine couldn't show it (model 3.7 / 4.2 on, 4.6 / 3.4 off).
- **The lesson for 0.7.6:** the cost is now moving ~170 numbers each way through GDScript, not the sums. The next step is
  the pose's state living in the C++ object (one per machine) so only the inputs that changed cross over, and the arms
  (`_pose_arms`' aim branch) and `_motion`'s springs going with it. Not looked at on screen; no Play copy.

## 2026-12-15, later: the leg state kept in C++ (PoseBody), and what the joints' writes cost

The Developer: "Yes, carry on". Each machine now has a `PoseBody` in the extension: it keeps the leg state between poses (the
springs, the gait's phase, the last leg pose) and writes the hips, chest, head and leg joints itself. A pose hands over 65
numbers (was 169) and takes back 26 (was 118). While it does (`MechModel._np_live`) the script's copies of that state are
stale; `PoseNative.pull` takes them back before the script's own gait and legs run (the next pose near the camera, a kneel,
THE LATCH, a fall). Still OFF unless `--native-pose=1`.

- **Check** (`--native-pose=check`: every pose also packed whole by the script, compared with what the PoseBody kept),
  tsff_15, twice: 18,000 poses, 0 values apart. **Parity** of the sums again: 18,000 poses, 3 apart, worst 0.85 degree on a
  knee (rare, not traced; thought to be the script's once-a-frame cache of the hips' height going stale on a catch-up pose).
- **It did not pay by itself.** `--native-pose=time`, a pose's gait and legs: 68.7 us (the test 7.2, pack 15.7, the C++ call
  41.7, unpack 4.1) against 65 before. Inside the C++: finding the joints 2.2, the sums 4.0, **writing the ten joints 28.7**.
- **The finding: a write to a joint walks every part under it.** A test tree (tools: scratch): a node with 186 under it,
  2.7 us a write whether the value changed or not; a leaf 0.11 us. The engine's `_propagate_transform_changed` has no
  early-out. The probe of 2026-11-29 wrote each changed part once and read 2%: the pose writes the hips 3-4 times and the
  chest up to 5 (`torso.rotation.x -= ...` is a whole write).
- **Taken at once, in the script's own pose too (ON, every pose):** the hips, chest and head written once each in the gait
  block (the same values): the script's gait and legs 149 -> 122 us a pose in the same scene.
- **Leads:** (1) the same one-write rule through the rest of the pose (the arms' chest turns, `hips.position.y`, the units,
  the back guns); (2) an early-out in the engine's `Node3D::_propagate_transform_changed` when the node is already marked
  (our own engine build): every write after the hips' would stop at once; needs care over the change notifications
  (a part whose notification was sent but whose transform nobody read stays marked); (3) the arms and `_motion` into the
  PoseBody, now that it holds the state.

## 2026-12-15, afternoon: the engine early-out tried and dropped; what a joint's write really costs

The Developer: "ok proceed with all 3 if you think suitable" (the one-write rule through the rest of the pose; the engine
early-out; more of the pose in C++).

- **One-write rule, the rest of the pose: nothing worth taking.** After the morning's change a pose writes the hips twice
  (the transform, then the height) and the chest once. Folding the height in would move what the near pose's feet read for
  about 1%.
- **The engine early-out: built, measured, dropped.** A copy of the engine source (C:/Claude Code/godot-src/godot-ndiv-xform,
  branch ndiv-xform-earlyout off ndiv-4.7.2-d3d12; the release tree untouched): `Node3D::_propagate_transform_changed`
  returns at once for a node that marked its subtree since the change list was last flushed and is still marked, with a
  counter of the tree's flushes and the hazards covered (a node leaving the list, wanting notifications, ignoring them, the
  interpolation pass). An editor build with counters and an off switch (NDIV_XFORM_STAT / NDIV_XFORM_OFF), tsff_15:
  the parts visited fell 38.4 M -> 22.3 M over the run (the whole game walks only ~7,000 parts a frame), and the pose's ten
  leg-joint writes cost **19.8 us off, 18.3 on**. Nothing to ship. The branch stays as the record.
- **Why:** in a loop on a real machine a write costs 3.0 us on the hips (182 parts under them), 2.2 on the chest (137),
  0.07-0.12 on the head, a leg, a foot: ~6 us for the leg block's ten. In a real pose the same ten cost ~30 us, from the
  script or from the extension alike, early-out or not. A test tree written once a frame shows no first-write or
  interpolation cost (0.29 us first, 0.16 second, the same with interpolation off). What is left is the parts' memory being
  cold: the first walk of a machine's ~180 parts in a frame pays for fetching them, later walks don't. Not proven further.
- **The C++ path now hands the joints back** and the script writes them (PoseBody keeps the state only): a pose's gait and
  legs 73 us (the test 7.8, pack 16.1, the C++ 11.6, unpack and the joints 37.8) against the script's 122. Check mode:
  18,000 poses, 0 kept values apart. Still OFF unless `--native-pose=1`.
- **Where that leaves it:** a posed TSF costs its ~180 parts being walked, whoever does the sums. The lever that is left is
  fewer parts on a distant machine (a merged body for the tiers past ~60 m, as the far silhouette is one mesh), not more C++.
  More of the pose in C++ (arms, `_motion`) is not worth doing before that.

## 2026-12-15: a few-part body for distant TSFs, scoped and not worth building for the CPU

The Developer: "yes look at it next, it wont go in 0.7.5". Measured before building anything (`--tsf-parts`, `--tsf-pad=N`,
scripts/tsf_parts.gd; tsff_15, NEAR tiers, headless).

What a machine is made of (16 machines, the Type-77 with two pylon guns): about 180 parts. 53 move in a fight. 127 are fixed:
76 meshes shown, 9 hidden, 37 empties, 6 that only hold a moving part. 97 of the fixed ones hang off the chest: the two gun
pylon arms (about 13 nested pieces each, with the gun), the two empty pylons, the boarding pole (16), the hatch and cockpit block.

What a part costs: N dummy fixed parts (half empties, half small meshes) hung on every chest, in and out by turns every 120
frames in one run, the pose timed apart for the two.

| Extra parts a machine | A pose, out | A pose, in | Whole frame, out | in |
|---|---|---|---|---|
| 90  | 463 us | 483 us | 13.1 ms | 13.6 ms |
| 180 | 480 us | 502 us | 13.5 ms | 14.7 ms |

Doubling a machine's parts adds about 20 us to a 480 us pose (4%). So the 97 fixed chest parts are worth 10 to 20 us a pose,
2 to 4%, and at most about 0.5 ms of a 13 ms frame with 16 machines (the frame figure includes moving the dummies in and out,
so it is an upper bound). The earlier reading in this file, that a pose pays for its ~180 parts being walked, is wrong: parts
are cheap. A merged distant body is not a CPU lever.

Not measured: drawing. A headless run draws nothing, so what 76 meshes a machine cost the renderer between 60 m and the far
silhouette is unknown here; that needs a windowed run.

A first try, taking the fixed parts out of the tree (`--tsf-strip`), was void: the game reaches for them (the pylon guns'
flashes, the damage display, the hands) and threw thousands of errors. Removed.
