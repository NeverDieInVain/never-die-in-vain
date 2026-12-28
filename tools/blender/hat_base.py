"""THE HAT LAYER (2026-11-03, the Developer: "bald hair is gonna be required, make a generic hat layer that sits a few mm
over the bald hair that can be used for all other hat meshes"): under any hat every pilot wears hat hair (the body's
<prefix>cap.glb, tools/blender/pilot_cap_hair.py: a smooth scalp shell in the hair colour); this lays one more shell
OFFSET over that, per body: the surface every hat is fitted to (tools/blender/hat_fit.py fits each hat once, by hand,
on the reference body's layer; the game carries that fit to any other body by the two layers' middles and sizes).

    blender -b -P tools/blender/hat_base.py
      -> assets/wardrobe/hats/base/hat_base_<prefix>.glb   the layer (glTF frame: y up, z her front; metres of the
                                                           model file, from the model's origin)
         assets/wardrobe/hats/base/hat_bases.json          per prefix: head (the Head bone's head), centre and size
                                                           (x across, y up, z along) of the layer, its rim's front and
                                                           back heights
"""
import json
import os

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "pilots", "set4")
OUT = os.path.join(ROOT, "assets", "wardrobe", "hats", "base")
OFFSET = 0.004  # m (pack scale, as the hat hair's LIFT) over the hat hair
PREFIXES = ["master_", "hs_", "hsd_", "fu_", "m_", "mhs_", "mu_"]


def gl(v):  # Blender (z up, -y her front) -> glTF (y up, +z her front)
    return Vector((v.x, v.z, -v.y))


os.makedirs(OUT, exist_ok=True)
out = {}
for pre in PREFIXES:
    src = os.path.join(SRC, pre + "cap.glb")
    if not os.path.exists(src):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    cap = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("hair_cap"))
    S = arm.matrix_world.to_scale().z
    hb = next(b for b in arm.data.bones if b.name.lower() == "head")
    head = arm.matrix_world @ hb.head_local
    mw = cap.matrix_world
    bm = bmesh.new()
    bm.from_mesh(cap.data)
    bm.transform(mw)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005 * S)  # (Meshy's seams: one surface to push out)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * OFFSET * S
    me = bpy.data.meshes.new("hat_base")
    bm.to_mesh(me)
    bm.free()
    # into the glTF frame, from the model's origin
    for v in me.vertices:
        v.co = gl(v.co)
    pts = [v.co.copy() for v in me.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    # the rim: the layer's open edge (its hairline at the brow, its nape behind), not the dome's bulges
    import bmesh as _bm
    b2 = _bm.new()
    b2.from_mesh(me)
    edge = [v.co.copy() for v in b2.verts if v.is_boundary and abs(v.co.x) < 0.02 * S]
    b2.free()
    rim_front = max(edge, key=lambda p: p.z)
    rim_back = min(edge, key=lambda p: p.z)
    out[pre] = {"head": list(gl(head)), "centre": list((lo + hi) / 2), "size": list(hi - lo),
                "front": list(rim_front), "back": list(rim_back)}
    # the layer itself, to look at and model hats on (back to Blender's frame: the export turns it to glTF's)
    for v in me.vertices:
        v.co = Vector((v.co.x, -v.co.z, v.co.y))
    ob = bpy.data.objects.new("hat_base", me)
    bpy.context.scene.collection.objects.link(ob)
    for o in bpy.data.objects:
        o.select_set(o is ob)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "hat_base_%s.glb" % pre.rstrip("_")), export_format="GLB",
                              use_selection=True)
    print("BASE", pre, {k: [round(x, 4) for x in v] for k, v in out[pre].items()})
json.dump(out, open(os.path.join(OUT, "hat_bases.json"), "w"), indent=1)
