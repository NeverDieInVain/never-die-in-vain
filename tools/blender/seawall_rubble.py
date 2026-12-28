"""THE SEAWALL's breach rubble (the Developer 2026-11-08: "have the breach be more rubble than a clean break"): five shattered
reinforced-concrete chunks, each a block cut by random planes into a faceted shard, rebar rods bristling out of its broken
faces. scripts/seawall_site.gd heaps them in a broken segment's gap (big leaning slabs at the stubs, a scree down both sides),
scaled and turned per piece; the concrete is mapped from the world there (the wall's own texture), so UVs here don't matter.

    blender -b -P tools/blender/seawall_rubble.py

Godot axes (Blender y = -Godot z). Each chunk about 1 m across at the origin (scaled up in the game), its own object
"chunk0".."chunk4". Writes assets/seawall/rubble_chunks.glb.
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "rubble_chunks.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(4417)


def mat(name, rgb, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = rough
    return m


conc = mat("concrete", (0.6, 0.6, 0.57), 0.95)
rebar = mat("rebar", (0.22, 0.12, 0.07), 0.7)


def shard(name, sx, sy, sz, cuts):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
    # (broken faces: planes through the block near its surface, the outside thrown away; then the corners knocked about)
    for _ in range(cuts):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.7, 1))).normalized()
        d = rng.uniform(0.18, 0.42) * min(sx, sy, sz) * 2.0
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=n * d, plane_no=n, clear_outer=True)
        edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.edgeloop_fill(bm, edges=edges)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.55], cuts=1, use_grid_fill=True)
    for v in bm.verts:
        v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.035
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    # (the rebar: rods out of the broken faces, a few bent)
    faces = sorted(bm.faces, key=lambda f: -f.calc_area())[:3]
    rods = []
    for f in faces:
        for _ in range(rng.randint(0, 2)):
            c = f.calc_center_median()
            off = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.12
            nrm = (f.normal + Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35)))).normalized()
            rods.append((c + off - f.normal * 0.15, nrm, rng.uniform(0.08, 0.2), rng.random() < 0.4))
    uv = bm.loops.layers.uv.new("UVMap")
    for fc in bm.faces:
        fc.material_index = 0
        for lp in fc.loops:
            lp[uv].uv = (lp.vert.co.x + lp.vert.co.z, lp.vert.co.y + lp.vert.co.z)
    for (base, d, ln, bent) in rods:
        segs = [(base, base + d * ln)]
        if bent:
            k = (d + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), -0.6))).normalized()
            segs.append((segs[0][1], segs[0][1] + k * ln * 0.6))
        for (a, b) in segs:
            ax = (b - a)
            L = ax.length
            q = ax.to_track_quat("Z", "Y")
            r = bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.007, radius2=0.007, depth=L)
            for v in r["verts"]:
                v.co = q @ v.co + (a + b) * 0.5
            for f in {f for v in r["verts"] for f in v.link_faces}:
                f.material_index = 1
    bm.to_mesh(me)
    bm.free()
    me.materials.append(conc)
    me.materials.append(rebar)
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# (a slab, a block, a wedge, a long beam piece, a flat plate: Godot y up = Blender z)
shard("chunk0", 0.9, 0.55, 0.28, 5)
shard("chunk1", 0.6, 0.6, 0.55, 7)
shard("chunk2", 0.8, 0.45, 0.45, 6)
shard("chunk3", 1.0, 0.3, 0.3, 5)
shard("chunk4", 0.75, 0.7, 0.18, 6)
for o in bpy.context.scene.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, use_selection=True)
print("wrote", OUT)
