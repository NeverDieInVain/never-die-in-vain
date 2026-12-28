"""THE FACE'S POINTS for eyewear (2026-11-03, the Developer: "build a basic glasses model that can be used as the
blueprint for other models size/rigging wise"): per set 4 body, off its own mesh at rest:

  eyes   the two iris centres (the vertices whose texture falls in the body's iris mask, masks/<body>_iris.png), and
         how far forward the eye's surface comes
  ears   where a glasses arm rests on each side (the head's widest point a little under the eyes, behind them)
  bridge half way between the eyes, at the eye surface: the point every pair of glasses is built round

    blender -b -P tools/blender/face_points.py   -> assets/wardrobe/eyes/face_points.json {prefix: {...}} (the glTF
                                                    frame: y up, z her front; metres of the model file)
"""
import json
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SET4 = os.path.join(ROOT, "assets", "pilots", "set4")
OUT = os.path.join(ROOT, "assets", "wardrobe", "eyes", "face_points.json")
# the hat-hair models (one per body: its face is the body's) and their iris masks
BODIES = {"master_": "master_cap", "hs_": "hs_cap", "hsd_": "hsd_cap", "fu_": "fu_cap", "m_": "m_cap",
          "mhs_": "mhs_cap", "mu_": "mu_cap"}
MASKS = {"master_": "master_cap", "hs_": "hs_cap", "hsd_": "hsd_cap", "fu_": "female_uniform_rigged",
         "m_": "male_casual_rigged", "mhs_": "male_hardsuit_rigged", "mu_": "male_uniform_rigged"}


def gl(v):
    return Vector((v.x, v.z, -v.y))


out = {}
for pre, f in BODIES.items():
    src = os.path.join(SET4, f + ".glb")
    mpath = os.path.join(SET4, "masks", MASKS[pre] + "_iris.png")
    if not (os.path.exists(src) and os.path.exists(mpath)):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = max((o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("hair")),
               key=lambda o: len(o.data.vertices))
    img = bpy.data.images.load(mpath)
    w, h = img.size
    px = img.pixels[:]
    uv = body.data.uv_layers.active.data
    mw = body.matrix_world
    iris = set()
    for lp in body.data.loops:
        u, v = uv[lp.index].uv
        x, y = int((u % 1.0) * (w - 1)), int((v % 1.0) * (h - 1))
        if px[(y * w + x) * 4] > 0.5:
            iris.add(lp.vertex_index)
    pts = [gl(mw @ body.data.vertices[i].co) for i in iris]
    left = [p for p in pts if p.x > 0]
    right = [p for p in pts if p.x < 0]
    if len(left) < 3 or len(right) < 3:  # (its mask doesn't match this texture: no eyewear points for it)
        print("FACE", pre, "no irises found (%d / %d)" % (len(left), len(right)))
        continue
    el = sum(left, Vector()) / len(left)
    er = sum(right, Vector()) / len(right)
    front = max(p.z for p in pts)
    hb = next(b for b in arm.data.bones if b.name.lower() == "head")
    hg = body.vertex_groups[hb.name].index
    head = [gl(mw @ v.co) for v in body.data.vertices if any(g.group == hg and g.weight > 0.5 for g in v.groups)]
    ey = (el.y + er.y) / 2
    ez = (el.z + er.z) / 2
    band = [p for p in head if ey - 0.05 < p.y < ey - 0.005 and ez - 0.16 < p.z < ez - 0.04]
    ear_l = max((p for p in band if p.x > 0), key=lambda p: p.x)
    ear_r = min((p for p in band if p.x < 0), key=lambda p: p.x)
    out[pre] = {"eye_l": list(el), "eye_r": list(er), "eye_front": front,
                "bridge": [0.0, ey, front], "ear_l": list(ear_l), "ear_r": list(ear_r),
                "head": list(gl(arm.matrix_world @ hb.head_local)), "iris_verts": len(pts)}
    print("FACE", pre, {k: ([round(x, 4) for x in v] if isinstance(v, list) else v) for k, v in out[pre].items()})
os.makedirs(os.path.dirname(OUT), exist_ok=True)
json.dump(out, open(OUT, "w"), indent=1)
