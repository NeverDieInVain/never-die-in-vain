"""THE HATS (2026-11-03, the Developer: "I need more goodies, can you try some hats ... Beanies, caps of various brands,
cowboy hat etc"; "id make the hats generously proportioned and thick to help clipping issues"). GPT's sheet
(docs/gpt/images/set4-hats-sheet-*.png) -> one Meshy image-to-3D each (models-inbox/hats/hat_<id>.glb, 4k tris, upright
and facing front as Meshy builds them) -> here: each hat's crown BAND found off its outside, slice by slice (the lowest
slice that runs round to the back: a cap's peak dips below it; a brim's top where the slices narrow to the crown; a
brim curled up its sides by hand, BAND_AT), the origin put at that band's middle, and the crown's half-widths there (to the sides; to the back) and the crown's depth written beside the hats, so the
game (Set4Hat) can size any hat to any head and hair.

    blender -b -P tools/blender/hat_prep.py -- <id> [<id> ...]
      -> assets/wardrobe/hats/hat_<id>.glb, assets/wardrobe/hats/hats.json {id: {front, side, depth}} (glTF metres: the
         raw Meshy units, the game scales them)
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "models-inbox", "hats")
OUT = os.path.join(ROOT, "assets", "wardrobe", "hats")
META = os.path.join(OUT, "hats.json")
## where the crown starts, as a fraction of the hat's height, where the slices can't tell (a brim curled up its sides)
BAND_AT = {"cowboy": 0.45}
## cut off below the band by this much of the height (the boonie's chin cord)
DROP_BELOW = {"boonie": 0.06}
## turned on its own axis (degrees) where Meshy built it facing away (the peaked cap's peak to her front)
TURN = {"peakcap": 180.0}

os.makedirs(OUT, exist_ok=True)
meta = json.load(open(META)) if os.path.exists(META) else {}
for hid in sys.argv[sys.argv.index("--") + 1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, "hat_%s.glb" % hid))
    o = [ob for ob in bpy.data.objects if ob.type == "MESH"][0]
    for ob in bpy.context.selected_objects:
        ob.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    o.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = o.data
    if hid in TURN:
        me.transform(Matrix.Rotation(math.radians(TURN[hid]), 4, "Z"))
        me.update()
    lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
    hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
    top = [v.co for v in me.vertices if v.co.z > lo.z + (hi.z - lo.z) * 0.75]  # (the crown's top: a cap's peak, a brim, a cord don't pull it off)
    ax = Vector((sum(p.x for p in top) / len(top), sum(p.y for p in top) / len(top), 0))
    # the outside, slice by slice: w = the half-width to the sides (a cap's peak is to her front: not in it)
    N = 40
    H = hi.z - lo.z
    sl = [[] for _ in range(N)]
    for v in me.vertices:
        sl[min(N - 1, int((v.co.z - lo.z) / H * N))].append(v.co)
    w = [max(abs(p.x - ax.x) for p in s_) if len(s_) > 8 else 0.0 for s_ in sl]
    ref = w[int(N * 0.4)]
    im = max(range(int(N * 0.4)), key=lambda k: w[k])
    brim = w[im] > 1.4 * ref  # (a brim: the crown starts where it ends; a beanie's cuff is no brim)
    if brim:
        kb = next(k for k in range(im, N) if 0 < w[k] < 1.15 * ref)
    else:  # (the crown's lowest slice that runs round to her back: a cap's peak dips below it)
        kb = next(k for k in range(N) if any(p.y > ax.y + 0.5 * ref for p in sl[k]))
    if hid in BAND_AT:
        kb, brim = int(BAND_AT[hid] * N), True
    z = lo.z + H * kb / N
    band = [p for k in range(kb + (1 if brim else 0), min(N, kb + (4 if brim else 2))) for p in sl[k]]
    if brim:  # (the crown alone: its own width, not the brim's)
        band = [p for p in band if Vector((p.x - ax.x, p.y - ax.y, 0)).length < 1.2 * ref]
    side = max(abs(p.x - ax.x) for p in band)
    front = max(p.y - ax.y for p in band)  # (to the back: her front is -y, where a cap's peak is)
    c = Vector((ax.x, ax.y, z))
    if hid in DROP_BELOW:  # (what hangs under the brim: a chin cord across her face once worn)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < z - DROP_BELOW[hid] * H], context="VERTS")
        bm.to_mesh(me)
        bm.free()
        lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
    me.transform(__import__("mathutils").Matrix.Translation(-Vector((c.x, c.y, z))))
    me.update()
    meta[hid] = {"front": round(front, 4), "side": round(side, 4), "depth": round(hi.z - z, 4), "below": round(z - lo.z, 4)}
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "hat_%s.glb" % hid), export_format="GLB", export_animations=False)
    print("HAT", hid, meta[hid])
json.dump(meta, open(META, "w"), indent=1, sort_keys=True)
