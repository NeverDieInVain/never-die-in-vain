"""TSF hand skeleton: the shared finger layout and hand poses (the Developer 2026-11-11: "is it worth putting a proper finger
skeleton on the hand of the Gekishin (we'd just reuse it for other mechs)").

Every TSF rigged by tools/blender/f4_excalibur_rig.py has the same hand: the palm on "hand.<S>", five fingers of three segments each
on "finger<f>_<k>.<S>" (k 0 at the knuckle). Which chain is which finger is read off the geometry (the thumb the chain whose base
sits highest; the other four front to back: index, middle, ring, pinky), so a model whose chains come in another order still maps.

Each finger bends in one plane: its HINGE is the axis its segments turn about at rest (the curled fan models), the same at all three
joints; for posing (planes) the two hands' hinges are made to mirror and the thumb's is the fingers' reversed. A pose (data/tsf_hand_poses.json, shared by every TSF) gives each finger's CURL at each joint in degrees, absolute: 0 the
segment straight on from the one before (the first from the palm's line), 90 a right angle toward the palm. The model's own curl
at rest is measured here, so a pose means the same on any model. The thumb's base also SWINGS across the palm (about the axis
square to its hinge and its first segment) by "swing" degrees.

Used by tools/blender/f4_game_export.py (the hands' table for the game: <model>_hands.json) and here for renders of the poses:
  blender -b <rig blend> -P tools/blender/tsf_hands.py -- --render <dir> [--poses open,gun,...] [--side R]
The game's TsfHands (scripts/tsf_hands.gd) does the same sums on its skeleton.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
POSES = os.path.join(ROOT, "data", "tsf_hand_poses.json")
NAMES = ["thumb", "index", "middle", "ring", "pinky"]


def load_poses():
    with open(POSES, encoding="utf-8") as f:
        return json.load(f)


def signed(a, b, axis):
    """The angle from a to b about axis (both projected square to it), radians."""
    a = (a - axis * a.dot(axis)).normalized()
    b = (b - axis * b.dot(axis)).normalized()
    return math.atan2(axis.dot(a.cross(b)), a.dot(b))


def layout(rig, side):
    """This side's hand in the armature's frame: the palm and each finger's bones, hinge, swing axis and rest curls."""
    B = rig.data.bones
    hand = B["hand." + side]
    wrist, hend = hand.head_local.copy(), hand.tail_local.copy()
    palm_dir = (hend - wrist).normalized()
    chains = []
    f = 0
    while ("finger%d_0.%s" % (f, side)) in B:
        chains.append(["finger%d_%d.%s" % (f, k, side) for k in range(3)])
        f += 1
    thumb = max(chains, key=lambda ch: B[ch[0]].head_local.z)
    rest = sorted((ch for ch in chains if ch is not thumb), key=lambda ch: B[ch[0]].head_local.y)
    fingers = {}
    hinges = []
    for name, ch in zip(NAMES, [thumb] + rest):
        dirs = [(B[n].tail_local - B[n].head_local).normalized() for n in ch]
        h = dirs[0].cross(dirs[1]) + dirs[1].cross(dirs[2])
        fingers[name] = {"bones": ch, "dirs": dirs, "hinge": h}
        if name != "thumb":
            hinges.append(h)
    # (a finger near straight at rest has no plane of its own: the other fingers' mean)
    hmean = sum(hinges, Vector()).normalized()
    for name, fd in fingers.items():
        h = fd["hinge"]
        h = h.normalized() if h.length > 0.2 else hmean
        if name != "thumb" and h.dot(hmean) < 0.0:
            h = -h
        prev = palm_dir
        curls = []
        for d in fd["dirs"]:
            curls.append(math.degrees(signed(prev, d, h)))
            prev = d
        if sum(curls) < 0.0:  # (curled toward the palm is positive: the fan models' fists)
            h = -h
            curls = [-c for c in curls]
        fd["hinge"] = h
        fd["rest"] = curls
        fd["swing_axis"] = h.cross(fd["dirs"][0]).normalized()
    return {"wrist": wrist, "palm_dir": palm_dir, "fingers": fingers}


def planes(rig, side):
    """Each finger's bending plane and rest for posing (the game's TsfHands._plane, the same sums): the hinges made to mirror between
    the two hands (each the mean of its own and the other hand's, mirrored across x), the thumb's the fingers' own reversed (it closes
    round the same bar from the other side: the F-4's left thumb was modelled curling in another plane). Per finger: "h", "r0" (the
    palm's line in its plane), "a" (the rest's angle from r0 at each segment, summed down the finger), "fix" (the turn laying each
    rest segment into the plane)."""
    lay = layout(rig, side)
    other = layout(rig, "R" if side == "L" else "L")
    hs = {}
    hf = Vector()
    for nm in NAMES[1:]:
        h = lay["fingers"][nm]["hinge"].normalized()
        ho = other["fingers"][nm]["hinge"].normalized()
        ho = Vector((ho.x, -ho.y, -ho.z))  # (an axis seen in the mirror across x)
        h = (h + ho * (1.0 if ho.dot(h) >= 0.0 else -1.0)).normalized()
        hs[nm] = h
        hf += h
    hs["thumb"] = -hf.normalized()
    P = lay["palm_dir"]
    out = {}
    for nm in NAMES:
        h = hs[nm]
        r0 = (P - h * P.dot(h)).normalized()
        a, fix = [], []
        prev, acc = r0, 0.0
        for d in lay["fingers"][nm]["dirs"]:
            dp = (d - h * d.dot(h)).normalized()
            acc += signed(prev, dp, h)
            a.append(acc)
            fix.append(d.rotation_difference(dp))
            prev = dp
        out[nm] = {"h": h, "r0": r0, "a": a, "fix": fix, "bones": lay["fingers"][nm]["bones"], "swing_axis": lay["fingers"][nm]["swing_axis"]}
    return lay, out


def joint_rotations(rig, side, pose):
    """bone -> its turn (a Quaternion) at its head, local to the bone before, in the armature's rest frame: each segment laid into its
    finger's plane and turned in it to the pose's curls (absolute: from the palm's line, summed down the finger), the thumb's base
    swung first (the game's TsfHands.pose_quats)."""
    lay, pl = planes(rig, side)
    out = {}
    for nm in NAMES:
        f = pl[nm]
        p = pose.get(nm, {})
        curl = p.get("curl")
        sw = Quaternion(f["swing_axis"], math.radians(p["swing"])) if p.get("swing") else Quaternion()
        parent = Quaternion()
        acc = 0.0
        for k, bn in enumerate(f["bones"]):
            acc += math.radians(curl[k]) if curl else f["a"][k] - (f["a"][k - 1] if k else 0.0)
            g = sw @ Quaternion(f["h"], acc - f["a"][k]) @ f["fix"][k]
            out[bn] = parent.inverted() @ g
            parent = g
    return lay, out


def apply_pose(rig, side, pose):
    """Set the rig's finger bones to a pose (the rest of the rig left as it is)."""
    lay, rots = joint_rotations(rig, side, pose)
    B = rig.data.bones
    posed = {}  # bone -> its armature-space delta (posed @ rest^-1)
    for fd in lay["fingers"].values():
        parent_delta = Matrix.Identity(4)
        for bn in fd["bones"]:
            head = B[bn].head_local
            delta = parent_delta @ Matrix.Translation(head) @ rots[bn].to_matrix().to_4x4() @ Matrix.Translation(-head)
            posed[bn] = delta
            parent_delta = delta
    for bn, delta in posed.items():
        rig.pose.bones[bn].matrix = delta @ B[bn].matrix_local
        bpy.context.view_layer.update()
    return lay


def _render(out_dir, names, side):
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name.endswith("_excalibur_rig"))
    if rig.animation_data:
        rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.location, pb.rotation_quaternion = Vector(), Quaternion()
    bpy.context.view_layer.update()
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = not (o.parent_bone in ("hand." + side, "forearm." + side) or (o.parent_bone.startswith("finger") and o.parent_bone.endswith("." + side)))
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "SINGLE"
    sc.display.shading.single_color = (0.55, 0.57, 0.62)
    sc.display.shading.show_cavity = True
    sc.render.resolution_x = sc.render.resolution_y = 420
    lay = layout(rig, side)
    for nm in NAMES:
        fd = lay["fingers"][nm]
        print("HANDS %s %-6s %s rest curl %s" % (side, nm, fd["bones"][0], [round(c) for c in fd["rest"]]))
    c = lay["wrist"] + lay["palm_dir"] * 1.0
    cd = bpy.data.cameras.new("hands_cam")
    cd.lens = 70
    cam = bpy.data.objects.new("hands_cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    s = 1.0 if side == "L" else -1.0
    poses = load_poses()["poses"]
    for pn in names:
        for pb in rig.pose.bones:
            if pb.name.startswith("finger"):
                pb.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()
        if pn != "rest":
            apply_pose(rig, side, poses[pn])
        for vn, d in (("out", Vector((s, -0.3, 0.1))), ("front", Vector((0.2 * s, -1, 0.1))), ("in", Vector((-s, -0.5, -0.3)))):
            cam.location = c + d.normalized() * 6.5
            cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(out_dir, "%s_%s.png" % (pn, vn))
            bpy.ops.render.render(write_still=True)


if __name__ == "__main__" and "--render" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    out_dir = a[a.index("--render") + 1]
    names = a[a.index("--poses") + 1].split(",") if "--poses" in a else ["rest"] + list(load_poses()["poses"])
    _render(out_dir, names, a[a.index("--side") + 1] if "--side" in a else "R")
