"""Grappler v4 try (the Developer 2026-11-14): their new Meshy body ("Horned Mawfiend", models-inbox/grappler/mawfiend, its
claws clean of the legs but banana-shaped) with its bananas cut off, its black cables to the chest kept as the claws' joints,
and the v3 long blade (the original Meshy +x pincer, as option B) set on each cable end, mirrored for -x.
Saves models-inbox/grappler/mawfiend/grappler_new_claws.blend.  blender -b --python tools/blender/grappler_v4_claws.py
"""
import bpy, sys, os, bmesh, math
sys.path.insert(0, r"C:/Claude Code/Fourth Project/tools/blender")
sys.argv = [sys.argv[0]]
import grappler_v3 as g, vatlib
from mathutils import Vector, Matrix
OUTB = r"C:/Claude Code/Fourth Project/models-inbox/grappler/mawfiend/grappler_new_claws.blend"
bpy.ops.wm.read_factory_settings(use_empty=True)
# 1) the old long blade (+x) off the original Meshy model, in the game frame
old = g.load_source(); oc = g.source_colours(old)
spine = [g.V(q) for q in g.CLAW[1]]
keep = set(v.index for v in old.data.vertices if g.is_dark(oc[v.index]) and v.co.z > 0.4 and g._poly_dist(v.co, spine) < g.CLAW_REACH)
bm = bmesh.new(); bm.from_mesh(old.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context='VERTS')
# keep only the biggest connected piece (drops stray specks)
bm.verts.ensure_lookup_table()
seen = {}; best = None
for v in bm.verts:
    if v in seen: continue
    st = [v]; seen[v] = 1; mem = []
    while st:
        a = st.pop(); mem.append(a)
        for e in a.link_edges:
            b = e.other_vert(a)
            if b not in seen: seen[b] = 1; st.append(b)
    if best is None or len(mem) > len(best): best = mem
bs = set(best)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in bs], context='VERTS')
bm.to_mesh(old.data); bm.free()
old.name = "claw_R"
print("SWAP old claw verts", len(old.data.vertices))
wrist = g.V(g.WRIST[1])
# 2) the new model, stood the same way
g.SRC_FBX = r"C:/Claude Code/Fourth Project/models-inbox/grappler/mawfiend/Meshy_AI_Horned_Mawfiend_20261114_texture_fbx/Meshy_AI_Horned_Mawfiend_20261114_texture.fbx"
g.SRC_TEX = r"C:/Claude Code/Fourth Project/models-inbox/grappler/mawfiend/Meshy_AI_Horned_Mawfiend_20261114_texture_fbx/Meshy_AI_Horned_Mawfiend_20261114_texture.png"
g.YAW = 0.0; g.MIRROR_X = 0.0
new = g.load_source(); nc = g.source_colours(new); new.name = "body_new"
me = new.data
bases = {}
for sx in (1, -1):
    claw = [v for v in me.vertices if g.is_dark(nc[v.index]) and v.co.x * sx > 5.2 and v.co.z > 6.6 and v.co.y < 0.5]
    low = sorted(claw, key=lambda v: v.co.z)[:200]
    b = sum((v.co for v in low), Vector()) / max(1, len(low))
    bases[sx] = b
    print("SWAP side", sx, "banana verts", len(claw), "base", tuple(round(x, 2) for x in b))
bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
seed = [bm.verts[i] for i in range(len(bm.verts)) if g.is_dark(nc[i]) and abs(bm.verts[i].co.x) > 5.2 and bm.verts[i].co.z > 6.6 and bm.verts[i].co.y < 0.5]
TEND_X, TEND_Z = 5.6, 8.2  # (the black cables from the chest to the claw: kept, the claw's joint at their ends)
prot = lambda v: abs(v.co.x) < TEND_X and v.co.z < TEND_Z
ok = lambda v: g.is_dark(nc[v.index]) and v.co.z > 6.5 and (abs(v.co.x) > 3.0 or v.co.z > 9.0) and not prot(v)
seed = [v for v in seed if not prot(v)]
cs = set(seed); st = list(seed)
while st:
    a = st.pop()
    for e in a.link_edges:
        b = e.other_vert(a)
        if b not in cs and ok(b):
            cs.add(b); st.append(b)
cut = list(cs)
for sx in (1, -1):
    ends = [v.co.copy() for v in bm.verts if v not in cs and g.is_dark(nc[v.index]) and 4.6 < v.co.x * sx < TEND_X and 5.5 < v.co.z < TEND_Z and v.co.y < 0.5]
    if ends:
        bases[sx] = sum(ends, Vector()) / len(ends)
    print('SWAP cable end', sx, len(ends), tuple(round(x, 2) for x in bases[sx]))
print("SWAP cut verts", len(cut))
bmesh.ops.delete(bm, geom=cut, context='VERTS')
bm.to_mesh(me); bm.free()
# 3) the blade on each side: lengthened as v3's (CLAW_LEN from the wrist), its wrist on the banana's base; mirrored for -x
for sx in (1, -1):
    ob = old if sx == 1 else old.copy()
    if sx == -1:
        ob.data = old.data.copy(); ob.name = "claw_L"; bpy.context.scene.collection.objects.link(ob)
    for v in ob.data.vertices:
        p = wrist + (v.co - wrist) * g.CLAW_LEN if sx == 1 else v.co
        if sx == 1:
            v.co = p - wrist + bases[1]
    if sx == -1:
        for v in ob.data.vertices:
            v.co = Vector((-v.co.x, v.co.y, v.co.z))
        b2 = bmesh.new(); b2.from_mesh(ob.data); bmesh.ops.reverse_faces(b2, faces=b2.faces); b2.to_mesh(ob.data); b2.free()
        # (the mirror of the +x placement; nudged to the -x base if the two bases aren't mirror images)
        d = bases[-1] - Vector((-bases[1].x, bases[1].y, bases[1].z))
        for v in ob.data.vertices:
            v.co += d
    ob.data.update()
bpy.ops.wm.save_as_mainfile(filepath=OUTB)
print("SWAP saved", OUTB)
