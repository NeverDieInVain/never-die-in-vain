"""The cockpit's own UPPER arms (the Developer 2026-10-16: the cockpit arms and wrists audited and redone): in
the streamlined forearm's style (fp_forearm.py: eight-sided, chamfered; off-white armour, a navy plate, dark
frame), a fixed length: FpArms now poses both bones by two-bone IK at their real lengths instead of
stretching a forearm between two points (the "noodle"). Built along +z (Godot axes) from the shoulder at
-LEN/2 to the elbow at +LEN/2, centred on the origin; its end sits in the forearm's elbow drum.

Run: blender -b --python tools/blender/fp_upperarm.py
Out: assets/tsf/fp/fp_upperarm.glb (objects "fpu_<colour>": lt, dk, fr).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "fp", "fp_upperarm.glb")
LEN = 6.8
H = LEN * 0.5
COL = {"lt": (0.84, 0.83, 0.78), "dk": (0.17, 0.2, 0.28), "fr": (0.12, 0.13, 0.16)}
CH = 0.32  # (the chamfer: this share of each half-width cut off the corners)

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


def add(bm, col):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
    for f in bm.faces:
        out += [v.co.copy() for v in f.verts]
    bm.free()


def octa(w, h, y0=0.0):
    """An eight-sided section, half width w, half height h (x, y), its corners chamfered."""
    cw, chh = w * CH, h * CH
    return [(w, y0 + h - chh), (w - cw, y0 + h), (-w + cw, y0 + h), (-w, y0 + h - chh),
            (-w, y0 - h + chh), (-w + cw, y0 - h), (w - cw, y0 - h), (w, y0 - h + chh)]


def loft(sections, col, cap0=True, cap1=True):
    """sections: [(z, [(x, y) ...]), ...] all the same count: one closed skin, capped at both ends."""
    bm = bmesh.new()
    rings = [[bm.verts.new((x, y, z)) for (x, y) in pts] for (z, pts) in sections]
    n = len(rings[0])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new([r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]])
    if cap0:
        bm.faces.new(rings[0][::-1])
    if cap1:
        bm.faces.new(rings[-1])
    add(bm, col)



# The shell: a deltoid swell by the shoulder, tapering to the elbow (a little fuller than the forearm).
SHELL = [(-H + 0.05, 0.9, 0.84), (-H + 0.8, 1.02, 0.94), (-0.4, 0.94, 0.86), (1.4, 0.82, 0.74), (H - 0.55, 0.74, 0.66), (H - 0.3, 0.7, 0.62)]
loft([(z, octa(w, h)) for (z, w, h) in SHELL], "lt")
# The navy plate down the outside face (+y: FpArms turns it out and up).
PLATE = [(-H + 0.7, 0.52), (-0.4, 0.5), (1.4, 0.42), (H - 0.7, 0.36)]
loft([(z, [(w, top + 0.07), (-w, top + 0.07), (-w * 0.85, top - 0.03), (w * 0.85, top - 0.03)])
      for (z, w), top in zip(PLATE, (0.94, 0.86, 0.74, 0.66))], "dk")
# Seam bands (frame showing).
loft([(z, octa(w + 0.015, h + 0.015)) for (z, w, h) in ((-1.25, 0.95, 0.87), (-1.15, 0.95, 0.87))], "fr")
loft([(z, octa(w + 0.015, h + 0.015)) for (z, w, h) in ((1.85, 0.79, 0.71), (1.95, 0.78, 0.7))], "fr")
# The shoulder end: the joint's ball (frame), and the elbow end's collar into the forearm's drum.
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.95)
for v in bm.verts:
    v.co.z += -H
add(bm, "fr")
loft([(z, octa(w, h)) for (z, w, h) in ((H - 0.32, 0.66, 0.6), (H, 0.6, 0.54))], "fr")


# --- Out (Godot (x, y, z) -> Blender (x, -z, y)) ----------------------------------------------------
sc = bpy.context.scene
tris = 0
for col, t in tris_out.items():
    me = bpy.data.meshes.new("fpu_%s" % col)
    vs = [(p.x, -p.z, p.y) for p in t]
    me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
    me.validate()
    for poly in me.polygons:
        poly.use_smooth = False
    m = bpy.data.materials.new(col)
    m.diffuse_color = COL[col] + (1.0,)
    me.materials.append(m)
    o = bpy.data.objects.new(me.name, me)
    o.color = COL[col] + (1.0,)
    sc.collection.objects.link(o)
    tris += len(vs) // 3
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("FP UPPER ARM: %s (%d triangles)" % (OUT, tris))

