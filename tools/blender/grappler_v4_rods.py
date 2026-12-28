"""Grappler v4 try: the thin pale cables from the rear lower legs up to the body cut out (the Developer 2026-11-14:
"on the rear legs there are two pink cables going from lower leg to the body, remove those"): surface thinner than 0.55 m
(a ray in from each vertex), in pieces taller than 2 m, behind the middle. On models-inbox/grappler/mawfiend/grappler_new_claws.blend
(after tools/blender/grappler_v4_claws.py).  blender -b --python tools/blender/grappler_v4_rods.py -- mark|cut
"""
import bpy, sys, os, bmesh, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
MODE = sys.argv[sys.argv.index("--") + 1]  # mark | cut
B = r"C:/Claude Code/Fourth Project/models-inbox/grappler/mawfiend/grappler_new_claws.blend"
bpy.ops.wm.open_mainfile(filepath=B)
ob = bpy.data.objects["body_new"]; me = ob.data
bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
bvh = BVHTree.FromBMesh(bm)
def thick(v):
    n = v.normal
    if n.length < 0.5: return 99
    hit = bvh.ray_cast(v.co - n * 0.01, -n, 3.0)
    return (hit[3] + 0.01) if hit[0] is not None else 99
cand = [v for v in bm.verts if v.co.y > 2.5 and 0.8 < v.co.z < 8.0]
thin = set(v for v in cand if thick(v) < 0.55)
print("RODS candidates", len(cand), "thin", len(thin))
# connected thin pieces; keep the long ones (cables: tall in z), drop little ridges
seen = set(); pieces = []
for v in thin:
    if v in seen: continue
    st = [v]; seen.add(v); mem = []
    while st:
        a = st.pop(); mem.append(a)
        for e in a.link_edges:
            b = e.other_vert(a)
            if b in thin and b not in seen: seen.add(b); st.append(b)
    zs = [m.co.z for m in mem]; ys = [m.co.y for m in mem]; xs = [m.co.x for m in mem]
    pieces.append((max(zs) - min(zs), len(mem), mem, (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))))
pieces.sort(key=lambda p: -p[0])
for p in pieces[:10]:
    print("RODS piece span %.1f n %d box x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f" % ((p[0], p[1]) + p[3]))
rods = set()
for p in pieces:
    if p[0] > 2.0 and p[1] > 200:
        rods |= set(p[2])
print("RODS chosen verts", len(rods))
if MODE == "mark":
    red = bpy.data.materials.new("red"); red.use_nodes = True
    red.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (1, 0, 0, 1)
    me.materials.append(red); ri = len(me.materials) - 1
    for f in bm.faces:
        if sum(1 for v in f.verts if v in rods) >= 2: f.material_index = ri
    bm.to_mesh(me)
    sys.path.insert(0, r"C:/Claude Code/Fourth Project/tools/blender"); import vatlib
    OUT = os.path.expanduser("~/AppData/Local/Temp/claude/a90240717aec6a5f/c38d61d2-914f-4f98-87af-b2bc96593089/scratchpad/rods")
    os.makedirs(OUT, exist_ok=True)
    cam = vatlib.setup_render((1000, 750), bg=(0.82, 0.82, 0.83))
    for n, e in {"side_l": (-40, 4, 6), "side_r": (40, 4, 6), "back": (0, 45, 8)}.items():
        vatlib.look_at(cam, Vector(e), Vector((0, 5, 4)), 40); vatlib.render_still(os.path.join(OUT, n + ".png"))
else:
    faces = [f for f in bm.faces if sum(1 for v in f.verts if v in rods) >= 2]
    bmesh.ops.delete(bm, geom=faces, context='FACES')
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(me); me.update()
    bpy.ops.wm.save_as_mainfile(filepath=B)
    print("RODS cut faces", len(faces))
