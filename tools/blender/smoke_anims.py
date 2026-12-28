"""THE SMOKING ANIMATION, re-rigged from scratch (2026-11-03, the Developer: "rerig the smoking animation entirely, get gpt
to help with what the arm skeleton would look like, and hand skelly"). GPT's key-pose table in the room (and its sheet,
docs/gpt/images/smoking-keyposes-skeleton-*.png) as joint angles, posed straight onto the right arm of the pack's own
skeleton (Quaternius UAL1), the arm reaching each placement, so the clips play on every set 4 body as the pack's do
(the game's Set4Reach then lands the filter on her lips at the drag):

  REST     the forearm low across the belly, the hand just right of the navel, palm in and a little up
  RAISE    halfway, the hand beside the upper chest, outside the face, the elbow leading out
  AT LIPS  the hand off to her right of the mouth, knuckles at the lower lip, the filter in the mouth's right corner
  LOWER    the hand beside the right shoulder, the smoke angled away (the exhale)

The fingers aren't posed here: the set 4 models curl their own (Set4Pilot.own_grip). Clips (right arm only):

  Smoke_Rest   REST, held (looped)
  Smoke_Drag   REST -> RAISE -> AT LIPS (a drag) -> LOWER (held, the exhale) -> REST, once

    blender -b -P tools/blender/smoke_anims.py      -> assets/quaternius/hand/UAL_Smoke.glb
"""
import math
import os

import bpy
from mathutils import Quaternion, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "quaternius", "ual", "UAL1_Standard.glb")
OUT = os.path.join(ROOT, "assets", "quaternius", "hand", "UAL_Smoke.glb")
FPS = 30
# GPT's angles (the room, 2026-11-03), posed straight, put the hand 40 cm out at eye height at the drag (they were
# rough), so its PLACEMENTS are what's kept: the wrist reaches each by IK (the elbow leading out, a pole out to her right
# and down), and the hand is turned about its length (palm in to the body / the cheek, thumb up) by TWIST degrees.
# Wrist targets, the pack's frame (her front -Y, her right -X, up Z; its head at z 1.57, its mouth about (0, -0.10, 1.50))
POSES = {
    "REST": (Vector((-0.13, -0.17, 1.08)), 60.0),   # the forearm low across the belly, the hand just right of the navel
    "RAISE": (Vector((-0.24, -0.17, 1.27)), 70.0),  # beside the upper chest, outside the face
    "LIPS": (Vector((-0.17, -0.10, 1.40)), 80.0),   # off to her right of the mouth, the knuckles at the lower lip
    "LOWER": (Vector((-0.32, -0.10, 1.25)), 70.0),  # beside the right shoulder, the smoke angled away
}
POLE = Vector((-0.65, 0.25, 0.95))
DRAG = [(1, "REST"), (9, "RAISE"), (17, "LIPS"), (25, "LIPS"), (37, "LOWER"), (72, "LOWER"), (92, "REST")]  # (at the lips briefly: the mitten fist covers her mouth there)
ARM = ["clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = FPS
bpy.ops.import_scene.gltf(filepath=SRC)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
for o in list(bpy.data.objects):
    if o.type == "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
idle = bpy.data.actions.get("Idle_Loop") or [a for a in bpy.data.actions if a.name.startswith("Idle")][0]
arm.animation_data.action = idle
bpy.context.scene.frame_set(1)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")
tgt = bpy.data.objects.new("ik_target", None)
pole = bpy.data.objects.new("ik_pole", None)
for o in (tgt, pole):
    bpy.context.scene.collection.objects.link(o)
pole.location = POLE
ik = arm.pose.bones["lowerarm_r"].constraints.new("IK")
ik.target = tgt
ik.pole_target = pole
ik.pole_angle = math.radians(-90)
ik.chain_count = 2


def _fcurves(act):
    if hasattr(act, "fcurves") and len(act.fcurves):
        return act.fcurves
    out = []
    for ly in getattr(act, "layers", []):
        for st in ly.strips:
            for cb in st.channelbags:
                out.extend(cb.fcurves)
    return out


def clip(name, keys):
    tgt.animation_data_clear()
    for fr, pn in keys:
        tgt.location = POSES[pn][0]
        tgt.keyframe_insert("location", frame=fr)
    arm.animation_data.action = idle  # (the spine as the idle has it while the arm is solved)
    for pb in arm.pose.bones:
        pb.select = pb.name in ARM
    length = keys[-1][0]
    bpy.ops.nla.bake(frame_start=1, frame_end=length, only_selected=True, visual_keying=True,
                     clear_constraints=False, use_current_action=False, bake_types={"POSE"})
    act = arm.animation_data.action
    act.name = name
    act.use_fake_user = True
    # the hand turned about its length, eased from key to key
    fc = {c.array_index: c for c in _fcurves(act) if c.data_path == 'pose.bones["hand_r"].rotation_quaternion'}
    if len(fc) == 4:
        for f in range(1, length + 1):
            prev = max([k for k in keys if k[0] <= f], key=lambda k: k[0], default=keys[0])
            nxt = min([k for k in keys if k[0] >= f], key=lambda k: k[0], default=keys[-1])
            t = 0.0 if nxt[0] == prev[0] else (f - prev[0]) / (nxt[0] - prev[0])
            t = t * t * (3 - 2 * t)
            tw = POSES[prev[1]][1] + (POSES[nxt[1]][1] - POSES[prev[1]][1]) * t
            q = Quaternion([fc[i].evaluate(f) for i in range(4)]) @ Quaternion(Vector((0, 1, 0)), math.radians(tw))
            for i in range(4):
                fc[i].keyframe_points.insert(f, q[i], options={"FAST", "REPLACE"})
    return act


made = [clip("Smoke_Rest", [(1, "REST"), (10, "REST")]), clip("Smoke_Drag", DRAG)]
for name in POSES:  # (each key pose alone, for checking: Pose_<name>)
    made.append(clip("Pose_" + name, [(1, name), (4, name)]))
bpy.ops.object.mode_set(mode="OBJECT")
for a in list(bpy.data.actions):
    if a not in made:
        bpy.data.actions.remove(a)
for o in (tgt, pole):
    bpy.data.objects.remove(o, do_unlink=True)
arm.animation_data.action = None
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS",
                          export_skins=True, export_morph=False)
print("SMOKE ANIMS", OUT, [a.name for a in made])
