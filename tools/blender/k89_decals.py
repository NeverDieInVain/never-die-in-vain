"""The Kagerou's livery decal slots (the Developer 2026-10-14/15: the livery system on the Kagerou). Each
of Livery.SLOTS gets a spot on a flat authored plate, found by casting a ray onto the saved Blender build
(assets/tsf/k89/src/k89_torso.blend, k89_jump.blend: read only, nothing rebuilt or changed): its point, the
plate's facing and the decal's up, in its part's frame (Godot axes). Never the head (the Developer: no head
decals). MechV3.build_decals puts the livery's decals there.

Run: blender -b --python tools/blender/k89_decals.py
Out: assets/tsf/k89/k89_decals.json
"""
import json
import os

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets", "tsf", "k89", "src")
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_decals.json")
LIFT = 0.025  # metres off the plate (no z-fighting)

# slot, part, ray origin, ray direction, the decal's up, its size (metres), in the part's frame. (The jump
# units park exhaust down: their own -z is up.)
SLOTS = [
    # (the shoulders: the pauldron's front face, the one big flat white plate on the shoulder: its outer
    # side is an open arch, and the upper arm's sheath has a navy stripe down its middle)
    ("l_shoulder", "padl", (-0.35, -0.2, -10.0), (0, 0, 1), (0, 1, 0), 0.95),
    ("r_shoulder", "padr", (0.35, -0.2, -10.0), (0, 0, 1), (0, 1, 0), 0.95),
    # (and again on the pauldron's back face, the same emblem seen from behind: the Developer 2026-10-15)
    ("l_shoulder", "padl", (-0.35, 0.35, 10.0), (0, 0, -1), (0, 1, 0), 0.75),
    ("r_shoulder", "padr", (0.35, 0.35, 10.0), (0, 0, -1), (0, 1, 0), 0.75),
    ("chest", "torso", (0.0, 1.75, -10.0), (0, 0, 1), (0, 1, 0), 0.8),
    ("back", "torso", (0.0, 2.6, 10.0), (0, 0, -1), (0, 1, 0), 1.3),
    ("l_leg", "shinl", (-5.0, -2.0, 0.0), (1, 0, 0), (0, 1, 0), 1.0),
    ("r_leg", "shinr", (5.0, -2.0, 0.0), (-1, 0, 0), (0, 1, 0), 1.0),
    # (no "jump": the Developer 2026-10-15, decals on the jump units didn't look right; the slot shows nothing
    # on the Kagerou)
]


def g(v):
    return Vector((v.x, v.z, -v.y))  # (the build wrote Godot (x, y, z) as Blender (x, -z, y))


trees = {}
for blend in ("k89_torso.blend", "k89_jump.blend"):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(SRC, blend))
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        part = o.name.split("_", 1)[0]
        vs = [g(v.co) for v in o.data.vertices]
        trees.setdefault(part, []).append(BVHTree.FromPolygons(vs, [list(p.vertices) for p in o.data.polygons]))

out = []
for slot, part, org, d, up, size in SLOTS:
    best = None
    for tr in trees.get(part, []):
        h = tr.ray_cast(Vector(org), Vector(d).normalized())
        if h[0] is not None and (best is None or h[3] < best[3]):
            best = h
    if best is None:
        raise SystemExit("decal slot %s: no plate on %s" % (slot, part))
    p, n = best[0], best[1].normalized()
    if n.dot(Vector(d)) > 0.0:
        n = -n
    out.append({"slot": slot, "part": part, "pos": [round(c, 4) for c in p + n * LIFT], "nrm": [round(c, 4) for c in n],
                "up": list(up), "size": size})
    print("K89 DECAL %-10s on %-5s at (%.2f, %.2f, %.2f) facing (%.2f, %.2f, %.2f)" % (slot, part, p.x, p.y, p.z, n.x, n.y, n.z))
with open(OUT, "w") as f:
    json.dump(out, f, indent=1)
print("K89 DECALS: %s" % OUT)
