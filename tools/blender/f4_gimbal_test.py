"""The F-4 rig's jump unit gimbals tested (the Developer 2026-11-10: "add bones to the jump units ... then test their gimble posing
ranges"): each ball joint swept on its own about each axis, 10 degrees a step, the machine standing; at every angle the unit's
parts are checked against the rest of the machine (BVH overlap), the touches it already has standing left out. The clean range on
each axis is the run of angles either side of 0 with no new touch. Also renders the extremes.

Run: blender -b <out>/f4_excalibur_rig.blend -P tools/blender/f4_gimbal_test.py -- <out dir>
Out: <out>/gimbal_ranges.json, <out>/gimbal_<bone>_<axis>.png (the clean range's two ends side by side)
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
sc = bpy.context.scene
rig = bpy.data.objects["f4_excalibur_rig"]
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.location, pb.rotation_quaternion = Vector(), Quaternion()
for o in bpy.data.objects:
    if o.type == "MESH" and o.parent_bone.startswith("gun"):
        o.hide_render = True
dg = bpy.context.evaluated_depsgraph_get()
MESH = [o for o in bpy.data.objects if o.type == "MESH" and o.parent_bone and not o.parent_bone.startswith("gun") and o.name.split(".")[0] != "Plane"]
MESH = [o for o in MESH if o.data.polygons and o.dimensions.length > 0.01 and o.location.z > -1 or True]


def tree(o):
    bpy.context.view_layer.update()
    dg2 = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(o, dg2, deform=False, cage=False, epsilon=0.0) if False else _bvh(o)


def _bvh(o):
    me = o.data
    vs = [o.matrix_world @ v.co for v in me.vertices]
    return BVHTree.FromPolygons(vs, [list(p.vertices) for p in me.polygons], epsilon=0.0)


def touches(side):
    unit_bones = ("unit_mount." + side, "unit." + side)
    mine = [o for o in MESH if o.parent_bone in unit_bones]
    rest = [o for o in MESH if o.parent_bone not in unit_bones and o.parent_bone not in ("pelvis",) or (o.parent_bone == "pelvis")]
    rest = [o for o in rest if o.parent_bone not in unit_bones]
    bm = {o.name: _bvh(o) for o in mine}
    out = set()
    for r in rest:
        rb = _bvh(r)
        for n, t in bm.items():
            if t.overlap(rb):
                out.add((n, r.name))
    return out


AX = {"pitch": Vector((1, 0, 0)), "roll": Vector((0, 1, 0)), "yaw": Vector((0, 0, 1))}


def turn(name, axis, deg):
    pb = rig.pose.bones[name]
    r = rig.data.bones[name].matrix_local.to_3x3().to_quaternion()
    pb.rotation_quaternion = r.inverted() @ Quaternion(AX[axis], math.radians(deg)) @ r
    bpy.context.view_layer.update()


res = {}
side = "L"
bpy.context.view_layer.update()
base = touches(side)
print("GIMBAL standing touches (allowed):", len(base))
for bone in ("unit_mount." + side, "unit." + side):
    res[bone] = {}
    for axis in AX:
        clean = {}
        for sign in (1, -1):
            last = 0
            for k in range(1, 19):
                deg = sign * 10 * k
                turn(bone, axis, deg)
                new = touches(side) - base
                if new:
                    clean[sign] = (last, sorted({b for _, b in new})[:4])
                    break
                last = deg
            else:
                clean[sign] = (last, [])
            turn(bone, axis, 0)
        res[bone][axis] = {"min": clean[-1][0], "max": clean[1][0], "hits_past_min": clean[-1][1], "hits_past_max": clean[1][1]}
        print("GIMBAL", bone, axis, "clean %+d .. %+d" % (clean[-1][0], clean[1][0]), "| past min hits", clean[-1][1], "| past max hits", clean[1][1])
json.dump(res, open(os.path.join(OUT, "gimbal_ranges.json"), "w"), indent=1)

# pictures: each axis at its two clean ends, three-quarter from behind on the unit's side
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "MATERIAL"
sc.render.resolution_x, sc.render.resolution_y = 640, 640
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.62, 0.63, 0.66)
cd = bpy.data.cameras.new("c")
cd.lens = 35
cam = bpy.data.objects.new("c", cd)
sc.collection.objects.link(cam)
sc.camera = cam
cam.location = (24, 20, 14)
cam.rotation_euler = (Vector((2, 1, 8)) - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
for bone in res:
    for axis in AX:
        for end in ("min", "max"):
            turn(bone, axis, res[bone][axis][end])
            sc.render.filepath = os.path.join(OUT, "gimbal_%s_%s_%s.png" % (bone.replace(".", ""), axis, end))
            bpy.ops.render.render(write_still=True)
            turn(bone, axis, 0)
print("GIMBAL done")
