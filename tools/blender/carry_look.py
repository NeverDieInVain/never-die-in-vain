"""Pictures of a carry as the GAME posed it (the "support_carry_glb" trigger's .glb), from outside, no window needed.
  blender -b -P tools/blender/carry_look.py -- <file.glb> <out dir> [views,...]
Views: back, front, side, quarter, backq, low."""
import bpy, sys, os, math
from mathutils import Vector
A = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=A[0])
sc = bpy.context.scene
COL = [(0.45, 0.58, 0.75, 1), (0.55, 0.68, 0.52, 1), (0.7, 0.5, 0.7, 1)]
figs = {}
for o in bpy.data.objects:
    q, part = o, None
    while q is not None and not (q.name[0] == "M" and q.name[1].isdigit()):
        if part is None and q.name.startswith("J_"):
            part = q.name[2:].split(".")[0]
        q = q.parent
    if o.type == 'MESH' and q is not None:
        if "FLAME" in o.name:
            o.hide_render = "flames" not in A[3:]
            continue
        figs.setdefault(q, []).append((o, part or "hips"))
me = min(figs, key=lambda q: abs(q.matrix_world.translation.x))  # (the middle one)
if len(figs) == 2:
    me = min(figs, key=lambda q: q.matrix_world.translation.length)
k = 0
parts = {}
bpy.context.view_layer.update()
for q in sorted(figs, key=lambda q: q.name):
    mat = bpy.data.materials.new(q.name)
    mat.diffuse_color = (0.86, 0.6, 0.28, 1) if q == me else COL[k % 3]
    k += 0 if q == me else 1
    for o, part in figs[q]:
        n = max(1, len(o.data.materials))
        o.data = o.data.copy()
        o.data.materials.clear()
        for i in range(n):
            o.data.materials.append(mat)
        parts.setdefault(q, {}).setdefault(part, []).append(o)
# what's through what: each part of one machine against each part of another, the share of its corners inside the other
from mathutils.bvhtree import BVHTree
import bmesh
def tree(obs):
    vs, fs = [], []
    for o in obs:
        b = len(vs)
        vs += [o.matrix_world @ v.co for v in o.data.vertices]
        fs += [[b + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(vs, fs), vs, fs
T = {q: {p: tree(o) for p, o in d.items()} for q, d in parts.items()}
qs = list(T)
for i in range(len(qs)):
    for j in range(i + 1, len(qs)):
        for p1, t1 in T[qs[i]].items():
            for p2, t2 in T[qs[j]].items():
                hit = t1[0].overlap(t2[0])
                if hit:
                    c = [sum((t1[1][v] for v in t1[2][a]), Vector()) / len(t1[2][a]) for a, _ in hit]
                    size = max(max(x[k] for x in c) - min(x[k] for x in c) for k in range(3))
                    if size > 0.25:
                        print("CLIP %s %s / %s %s: over %.1f m, about (%.1f, %.1f, %.1f)" % (qs[i].name, p1, qs[j].name, p2, size, *(sum(c, Vector()) / len(c))))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 50
sc.render.engine = 'BLENDER_WORKBENCH'
s = sc.display.shading
s.light, s.show_cavity, s.show_shadows, s.color_type, s.background_type, s.background_color = 'STUDIO', True, True, 'MATERIAL', 'VIEWPORT', (0.75, 0.78, 0.82)
sc.render.resolution_x, sc.render.resolution_y = 800, 640
V = {"back": (0, -44, 4), "front": (0, 44, 4), "side": (44, 0, 2), "quarter": (-28, 30, 12), "backq": (24, -32, 14), "low": (20, 30, -8)}
os.makedirs(A[1], exist_ok=True)
names = A[2].split(",") if len(A) > 2 else ["back", "front", "side", "quarter", "backq", "low"]
for n in names:
    look = Vector((0, 0, 10.5))
    cam.location = look + Vector(V[n])
    cam.rotation_euler = (look - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = os.path.join(A[1], n + ".png")
    bpy.ops.render.render(write_still=True)
