"""THE HQ PROPS, STEP 4: each Meshy model (models-inbox/hq-<prop>.glb, tools/gpt-room/hq_props.mjs) fitted to the
code-built prop it replaces (assets/iso/props/ap_<prop>.glb): the Developer 2026-11-30, "any asset you replaced needed
an equivalent high quality model from meshy not just code". The code model is the measure, the Meshy model the look.

  blender -b --python tools/blender/hq_props.py -- <prop> [<prop> ...]   -> assets/iso/props/hq_<prop>.glb

For each:
  * SQUARED: turned about the vertical so its upright faces' main direction lies on the axes (the old Meshy props sat
    up to 2 degrees round: docs/lobby_audit/AUDIT.md);
  * FACED: of the four quarter turns, the one whose shape from above (a height map) best matches the code model's;
    a tie keeps Meshy's own front (TURN below overrides a prop the tie gets wrong);
  * SIZED: scaled axis by axis to the code model's box and stood where it stands (same footprint, same seat heights),
    each axis within STRETCH of the uniform scale so nothing is squashed;
  * SHARP: its texture kept at Meshy's size down to DENSITY px a metre (the old import cut every prop to 256 px: the
    blur the audit measured), never under MIN_PX; matte.
Prints each prop's size, texel density and how far it was turned and stretched.
"""
import bpy, sys, math, os
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PROPS = os.path.join(ROOT, "assets", "iso", "props")
INBOX = os.path.join(ROOT, "models-inbox")
DENSITY = 140.0
MIN_PX = 512
STRETCH = 0.3
TURN = {}  # prop -> quarter turns (0-3) forced, where the height map can't tell front from back
N = 20


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in [o for o in bpy.data.objects if o not in before and o.type != "MESH"]:
        for c in o.children:
            c.parent = None
    bpy.ops.object.select_all(action="DESELECT")
    for o in new:
        o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    if len(new) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for d in [d for d in bpy.data.objects if d not in before and d.type != "MESH"]:
        bpy.data.objects.remove(d)
    return o


def box(o):
    vs = [v.co for v in o.data.vertices]
    return (Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs))),
            Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs))))


def hmap(o):
    """Its shape from above: the highest point in each cell of an N x N grid over its own box, 0..1."""
    mn, mx = box(o)
    sz = mx - mn
    g = [[0.0] * N for _ in range(N)]
    for v in o.data.vertices:
        i = min(N - 1, int((v.co.x - mn.x) / max(sz.x, 1e-6) * N))
        j = min(N - 1, int((v.co.y - mn.y) / max(sz.y, 1e-6) * N))
        g[j][i] = max(g[j][i], (v.co.z - mn.z) / max(sz.z, 1e-6))
    return g


def rot90(g):
    """The grid turned a quarter turn anticlockwise seen from above (x -> y, y -> -x)."""
    return [[g[i][N - 1 - j] for i in range(N)] for j in range(N)]


def diff(a, b):
    return sum(abs(a[j][i] - b[j][i]) for j in range(N) for i in range(N)) / (N * N)


def dense(o):
    """Subdivided sample of the code model's box faces would be sparse: a height map from its triangles instead."""
    mn, mx = box(o)
    sz = mx - mn
    g = [[0.0] * N for _ in range(N)]
    me = o.data
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        p = [me.vertices[i].co for i in t.vertices]
        for a in range(7):
            for b in range(7 - a):
                u, v = a / 6.0, b / 6.0
                q = p[0] * (1 - u - v) + p[1] * u + p[2] * v
                i = min(N - 1, int((q.x - mn.x) / max(sz.x, 1e-6) * N))
                j = min(N - 1, int((q.y - mn.y) / max(sz.y, 1e-6) * N))
                g[j][i] = max(g[j][i], (q.z - mn.z) / max(sz.z, 1e-6))
    return g


for name in sys.argv[sys.argv.index("--") + 1:]:
    src = os.path.join(INBOX, "hq-%s.glb" % name)
    ref_path = os.path.join(PROPS, "ap_%s.glb" % name)
    if not os.path.exists(src) or not os.path.exists(ref_path):
        print("HQ SKIP", name)
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ref = load(ref_path)
    rmn, rmx = box(ref)
    rg = dense(ref)
    o = load(src)
    me = o.data
    # squared: the upright faces' main direction, folded to a quarter turn
    c4 = s4 = 0.0
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        if abs(t.normal.z) < 0.3:
            th = math.atan2(t.normal.y, t.normal.x)
            c4 += math.cos(4 * th) * t.area
            s4 += math.sin(4 * th) * t.area
    off = math.atan2(s4, c4) / 4.0 if (c4 or s4) else 0.0
    me.transform(Matrix.Rotation(-off, 4, "Z"))
    # faced: the quarter turn whose height map is nearest the code model's
    best, scores = 0, []
    for k in range(4):
        if k:
            me.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
        scores.append(diff(dense(o), rg))
    me.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))  # (back to the start)
    best = min(range(4), key=lambda k: scores[k] + (0.0 if k == 0 else 0.012))  # (a tie keeps Meshy's front)
    best = TURN.get(name, best)
    if best:
        me.transform(Matrix.Rotation(math.pi / 2 * best, 4, "Z"))
    # sized: axis by axis to the code model's box
    mn, mx = box(o)
    sz, rsz = mx - mn, rmx - rmn
    ks = [rsz[i] / max(sz[i], 1e-6) for i in range(3)]
    uni = sorted(ks)[1]
    ks = [min(max(k, uni * (1 - STRETCH)), uni * (1 + STRETCH)) for k in ks]
    me.transform(Matrix.Diagonal((ks[0], ks[1], ks[2], 1.0)))
    mn, mx = box(o)
    me.transform(Matrix.Translation(Vector(((rmn.x + rmx.x) / 2 - (mn.x + mx.x) / 2, (rmn.y + rmx.y) / 2 - (mn.y + mx.y) / 2, rmn.z - mn.z))))
    me.update()
    # sharp: the texture's density
    me.calc_loop_triangles()
    area = sum(t.area for t in me.loop_triangles)
    uvl = me.uv_layers.active.data if me.uv_layers.active else None
    uva = 0.0
    if uvl:
        for t in me.loop_triangles:
            q = [uvl[i].uv for i in t.loops]
            uva += abs((q[1] - q[0]).cross(q[2] - q[0])) * 0.5
    dens = 0.0
    for m in me.materials:
        if not (m and m.use_nodes):
            continue
        bs = m.node_tree.nodes.get("Principled BSDF")
        if bs:
            bs.inputs["Metallic"].default_value = 0.0
            bs.inputs["Roughness"].default_value = 0.9
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image:
                n.interpolation = "Closest"
                img = n.image
                d0 = math.sqrt(uva * img.size[0] * img.size[1] / area) if area > 0 and uva > 0 else 0.0
                if d0 > DENSITY and img.size[0] > MIN_PX:
                    k = max(DENSITY / d0, MIN_PX / float(img.size[0]))
                    img.scale(max(MIN_PX, int(round(img.size[0] * k))), max(MIN_PX, int(round(img.size[1] * k))))
                    d0 = math.sqrt(uva * img.size[0] * img.size[1] / area)
                dens = max(dens, d0)
    bpy.data.objects.remove(ref)
    o.name = "hq_" + name
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    out = os.path.join(PROPS, "hq_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, use_selection=True, export_lights=False,
                              export_cameras=False)
    print("HQ %s: %d tris, %s m, %.0f px/m, squared %.1f deg, turned %d quarter(s) %s, scale %s" % (
        name, len(me.loop_triangles), [round(v, 2) for v in (rmx - rmn)], dens, math.degrees(off), best,
        [round(s, 3) for s in scores], [round(k, 2) for k in ks]))
