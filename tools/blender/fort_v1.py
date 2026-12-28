"""The Fort-class BETA (2026-10-17, the Developer: "start work on the fort class beta, ive dropped a model
from meshy in your inbox. Its HUGE, check the reference png for size, walks on 8 legs, a rippling
insectile walk, and it can raise the legs up to stab things on or near the ground. Also has that weird
prehensile tail stinger thing in its abdomen that can lash out and whip round"): the Meshy model
(models-inbox/fort/*/*.fbx) cut down with its own texture baked on (tools/blender/grappler_v3.py's
pieces), on its own skeleton (body and head; four pairs of stilt legs, each pivoting where it passes
through the body's flank, a knee low on the shaft; the abdomen curled under it and its tail to the red
stinger), with its cycles authored here and baked to a VAT pack (docs/art/beta/vat_pipeline.md).

  blender -b --python tools/blender/fort_v1.py -- prep            (the source: levelled, 66 m, SRC_BLEND)
  blender -b --python tools/blender/fort_v1.py -- measure <dir>   (orthographic views on a 5 m grid)

Size: the lore chart (art-inbox/beta/rescale.png): 要塞級 66 m, the raised leg spikes' tips. Frames:
Godot metres (x right, y up, front -z) as V(); Blender (vatlib.G).
"""
import glob
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC_DIR = glob.glob(os.path.join(ROOT, "models-inbox", "fort", "*"))[0] if glob.glob(os.path.join(ROOT, "models-inbox", "fort", "*")) else ""
SRC_FBX = (glob.glob(os.path.join(SRC_DIR, "*.fbx")) or [""])[0]
SRC_TEX = os.path.join(ROOT, "models-inbox", "fort", "fort_albedo.png")
SRC_BLEND = os.path.join(ROOT, "models-inbox", "fort", "fort_src.blend")
HEIGHT = 66.0


def V(t):
    return G(*t)


def _pts(me):
    n = len(me.vertices)
    co = [0.0] * (n * 3)
    me.vertices.foreach_get("co", co)
    return [Vector((co[i * 3], co[i * 3 + 1], co[i * 3 + 2])) for i in range(n)]


def _feet(P, band):
    """Clusters of the points within `band` of the lowest: (x, y, min z, count) each."""
    zmin = min(p.z for p in P)
    low = [p for p in P if p.z < zmin + band]
    cells = {}
    cs = band * 1.5
    for p in low:
        cells.setdefault((int(math.floor(p.x / cs)), int(math.floor(p.y / cs))), []).append(p)
    seen = set()
    out = []
    for k in cells:
        if k in seen:
            continue
        st = [k]
        seen.add(k)
        cl = []
        while st:
            a = st.pop()
            cl += cells[a]
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    nk = (a[0] + dx, a[1] + dy)
                    if nk in cells and nk not in seen:
                        seen.add(nk)
                        st.append(nk)
        if len(cl) > 20:
            out.append((sum(p.x for p in cl) / len(cl), sum(p.y for p in cl) / len(cl), min(p.z for p in cl), len(cl)))
    return out


def prep():
    """The FBX imported, its texture written out, stood level on its eight feet (Meshy made it rolled:
    the +x feet ~2.5 m off the ground), HEIGHT tall, centred on its feet; saved as SRC_BLEND."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SRC_FBX)
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
    ob.name = "MeshySrc"
    for o in list(bpy.context.scene.objects):
        if o != ob and o.type != 'MESH':
            bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if ob.parent:
        mw = ob.matrix_world.copy()
        ob.parent = None
        ob.matrix_world = mw
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    for img in bpy.data.images:
        if img.size[0] > 0 and "metallic" not in img.name and "roughness" not in img.name and "normal" not in img.name.lower():
            img.filepath_raw = SRC_TEX
            img.file_format = 'PNG'
            img.save()
            print("TEXTURE", img.name, "->", SRC_TEX)
            break
    P = _pts(me)
    s = HEIGHT / (max(p.z for p in P) - min(p.z for p in P))
    zmin = min(p.z for p in P)
    cx = (min(p.x for p in P) + max(p.x for p in P)) / 2
    cy = (min(p.y for p in P) + max(p.y for p in P)) / 2
    P = [Vector(((p.x - cx) * s, (p.y - cy) * s, (p.z - zmin) * s)) for p in P]
    # level: roll about y (the feet's height across x) and pitch about x (along y), fitted to the feet
    for it in range(3):
        f = _feet(P, 4.0)
        if len(f) < 3:
            break
        import numpy as np
        A = np.array([[x, y, 1.0] for x, y, z, n in f])
        b = np.array([z for x, y, z, n in f])
        a, bb, c = np.linalg.lstsq(A, b, rcond=None)[0]
        R = (Matrix.Rotation(math.atan(a), 3, 'Y') @ Matrix.Rotation(-math.atan(bb), 3, 'X'))
        P = [R @ p for p in P]
        zmin = min(p.z for p in P)
        P = [Vector((p.x, p.y, p.z - zmin)) for p in P]
        print("LEVEL pass %d: slope x %.4f, y %.4f, %d feet" % (it, a, bb, len(f)))
    s2 = HEIGHT / max(p.z for p in P)
    P = [p * s2 for p in P]
    f = _feet(P, 2.0)
    fx = sum(x for x, y, z, n in f) / len(f)
    fy = sum(y for x, y, z, n in f) / len(f)
    P = [Vector((p.x - fx, p.y - fy, p.z)) for p in P]
    me.vertices.foreach_set("co", [c for p in P for c in p])
    me.update()
    for x, y, z, n in sorted(_feet(P, 2.0), key=lambda t: (t[0] > 0, t[1])):
        print("FOOT x %6.2f y(ahead -) %6.2f z %.2f (%d)" % (x, y, z, n))
    print("SOURCE %d verts; %.1f wide, %.1f long, %.1f high" % (len(P), max(p.x for p in P) - min(p.x for p in P),
          max(p.y for p in P) - min(p.y for p in P), max(p.z for p in P)))
    bpy.ops.wm.save_as_mainfile(filepath=SRC_BLEND)


def measure(out_dir):
    """Orthographic views (front, side from -x, top) with a 5 m grid of lines behind, for the rig's joints."""
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    ob = bpy.data.objects["MeshySrc"]
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image:
                    n.image.alpha_mode = 'NONE'
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = 1400
    sc.render.resolution_y = 1400
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.9, 0.92, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.2
    ld = bpy.data.lights.new("k", 'SUN')
    ld.energy = 2.5
    lo = bpy.data.objects.new("k", ld)
    lo.rotation_euler = (math.radians(40), 0, math.radians(-30))
    sc.collection.objects.link(lo)
    gm = bpy.data.materials.new("grid")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.1, 0.2, 0.7, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (0.1, 0.2, 0.7, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 1.0
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 76
    os.makedirs(out_dir, exist_ok=True)
    views = {"side": ((-150, 0, 33), (0, 0, 33), 'x'), "front": ((0, -150, 33), (0, 0, 33), 'y'), "top": ((0, 0.01, 200), (0, 0, 0), 'z')}
    for name, (e, t, ax) in views.items():
        grid = []
        for k in range(-40, 45, 5):
            for horiz in (True, False):
                bm = bmesh.new()
                th = 0.12 if k % 10 else 0.25
                if ax == 'x':
                    size = (0.1, 90, th) if horiz else (0.1, th, 90)
                    loc = (60, 0, k + 33) if horiz else (60, k, 33)
                elif ax == 'y':
                    size = (90, 0.1, th) if horiz else (th, 0.1, 90)
                    loc = (0, 60, k + 33) if horiz else (k, 60, 33)
                else:
                    size = (90, th, 0.1) if horiz else (th, 90, 0.1)
                    loc = (0, k, -1) if horiz else (k, 0, -1)
                bmesh.ops.create_cube(bm, size=1.0)
                for v in bm.verts:
                    v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(loc)
                gme = bpy.data.meshes.new("g")
                bm.to_mesh(gme)
                bm.free()
                go = bpy.data.objects.new("g", gme)
                gme.materials.append(gm)
                sc.collection.objects.link(go)
                grid.append(go)
        cam.location = Vector(e)
        cam.rotation_euler = (Vector(t) - Vector(e)).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        for go in grid:
            bpy.data.objects.remove(go)
    print("MEASURE", out_dir)


# --- the build ---------------------------------------------------------------------------------------
import grappler_v3 as G3  # noqa: E402
import destroyer_v3 as D3  # noqa: E402

TRIS = int(os.environ.get("FORT_TRIS", "12000"))  # (one or two on the field: the biggest budget)
TEX = 2048
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "fort_v1.blend")
TEX_PNG = os.path.join(ROOT, "docs", "art", "beta", "blender", "fort_v1_albedo.png")

# The legs (Blender frame, metres; y ahead -), measured off the levelled source (maroon slices): each
# leg's foot (on the ground) and a point up its shaft (z 26); the shaft runs on up through a pink fleshy
# ring - the knee (the Developer 2026-10-17: "a slight joint in the leg visible as a pink fleshy bit ...
# the leg could articulate around that and be a good weak spot") - to the hip in the body's flank and on
# above it as the spike. Name: side L (+x... Godot's -x: Blender x is Godot x) / R, pair 0 front .. 3 rear.
LEGS = {
    "L0": ((-34.8, -14.3, 0.0), (-24.1, -13.9, 26.0)),
    "L1": ((-34.1, -2.9, 0.0), (-25.6, -5.7, 26.0)),
    "L2": ((-29.4, 6.0, 0.0), (-23.9, 2.4, 26.0)),
    "L3": ((-26.6, 13.4, 0.0), (-24.3, 9.9, 26.0)),
    "R0": ((26.9, -15.3, 0.0), (15.2, -16.7, 26.0)),
    "R1": ((32.4, -2.9, 0.0), (19.2, -7.8, 26.0)),
    "R2": ((32.5, 2.8, 0.0), (21.7, -0.5, 26.0)),
    "R3": ((32.8, 11.5, 0.0), (24.3, 8.2, 26.0)),
}
KNEE_Z = 30.0
KNEE_MAX = 40.0  # (deg: the knee's whole range - "not a super mobile joint", the Developer 2026-10-17)
HIP_Z = 42.0
TOP_Z = 62.0
# The abdomen and its tail, curled under the body to the stinger (root to tip; Blender frame)
TAIL = [(0.0, 3.0, 36.0), (0.0, -1.0, 21.0), (0.0, -9.0, 13.5), (-2.0, -17.0, 15.0), (-6.0, -22.0, 23.0), (-9.0, -27.0, 31.0), (-10.0, -34.0, 42.0)]
BODY = ((0.0, 16.0, 46.0), (0.0, -14.0, 48.0))
HEAD = ((0.0, -14.0, 48.0), (0.0, -34.0, 48.0))


def leg_line(name):
    f, u = (Vector(t) for t in LEGS[name])
    d = (u - f).normalized()
    return f, d


def leg_at(name, z):
    f, d = leg_line(name)
    return f + d * ((z - f.z) / d.z)


def maroon(c):
    return 0.15 < c[0] < 0.62 and c[1] < 0.22 and c[2] < 0.22 and c[0] > c[1] * 1.5


def _seg(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length, t


def classify(me, src_col_fn):
    """Per vertex: 'leg' + name, 'tail' + segment index, 'head', 'body'."""
    P = [v.co.copy() for v in me.vertices]
    col = src_col_fn
    out = []
    lines = {n: leg_line(n) for n in LEGS}
    tail = [Vector(t) for t in TAIL]
    for i, p in enumerate(P):
        best, bd = None, 1e9
        for n, (f, d) in lines.items():
            top = leg_at(n, TOP_Z)
            dd, t = _seg(p, f, top)
            if dd < bd:
                bd, best = dd, n
        r = 3.4 if p.z < HIP_Z - 4 else 2.6
        if bd < r and (maroon(col[i]) or p.z < 34.0 or p.z > 52.0):
            out.append("leg" + best)
            continue
        tb, ti = 1e9, 0
        for k in range(len(tail) - 1):
            dd, t = _seg(p, tail[k], tail[k + 1])
            if dd < tb:
                tb, ti = dd, k
        # (the abdomen's own: near its chain - tighter round the rising end by the head, the jaw not taken)
        if p.z < 40.0 and tb < (11.0 if ti < 3 else 6.5) and p.y > -36 and not (p.z > 34.0 and p.y < -14.0 and not (col[i][0] > 0.6 and col[i][1] < 0.3)):
            out.append("tail%d" % ti)
        elif p.y < -15.0 and p.z > 36.0:
            out.append("head")
        else:
            out.append("body")
    counts = {}
    for c in out:
        counts[c] = counts.get(c, 0) + 1
    print("CLASSES", sorted(counts.items()))
    return out


def build_armature():
    ad = bpy.data.armatures.new("FortRig")
    ob = bpy.data.objects.new("FortRig", ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones

    def bone(name, h, t, parent=None):
        b = eb.new(name)
        b.head = Vector(h)
        b.tail = Vector(t)
        b.use_connect = False
        if parent:
            b.parent = eb[parent]
        return b

    bone("root", (0, 0, 0), (0, -6, 0))
    bone("body", BODY[0], BODY[1], "root")
    bone("head", HEAD[0], HEAD[1], "body")
    prev = "body"
    for k in range(len(TAIL) - 1):
        bone("tail%d" % k, TAIL[k], TAIL[k + 1], prev)
        prev = "tail%d" % k
    for n in LEGS:
        hip = leg_at(n, HIP_Z)
        knee = leg_at(n, KNEE_Z)
        foot = Vector(LEGS[n][0])
        bone("thigh." + n, hip, knee, "body")
        bone("shin." + n, knee, foot, "thigh." + n)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob


def weights(me, cls, arm):
    """The legs: the spike and the shaft down to the knee on the thigh bone, below the knee on the shin
    (a short blend over the pink ring); the tail by segment (blended along); the head; the body."""
    out = []
    tail = [Vector(t) for t in TAIL]
    for i, v in enumerate(me.vertices):
        c = cls[i]
        p = v.co
        if c.startswith("leg"):
            n = c[3:]
            k = G3.sstep(KNEE_Z - 1.5, KNEE_Z + 1.5, p.z)
            out.append([("thigh." + n, k), ("shin." + n, 1.0 - k)])
        elif c.startswith("tail"):
            # (along the chain: this segment and its neighbour by where along it the vertex is)
            best = (1e9, 0, 0.0)
            for s in range(len(tail) - 1):
                dd, t = _seg(p, tail[s], tail[s + 1])
                if dd < best[0]:
                    best = (dd, s, t)
            _, s, t = best
            ws = [("tail%d" % s, 1.0)]
            if t < 0.3 and s > 0:
                ws = [("tail%d" % s, 0.5 + t / 0.6), ("tail%d" % (s - 1), 0.5 - t / 0.6)]
            elif t > 0.7 and s < len(tail) - 2:
                ws = [("tail%d" % s, 0.5 + (1 - t) / 0.6), ("tail%d" % (s + 1), 0.5 - (1 - t) / 0.6)]
            if s == 0:
                kb = 1.0 - G3.sstep(0.0, 0.4, t)
                ws = [(n_, w * (1 - 0.6 * kb)) for n_, w in ws] + [("body", 0.6 * kb)]
            out.append(ws)
        elif c == "head":
            kh = G3.sstep(-20.0, -14.0, p.y)
            out.append([("head", 1.0 - kh), ("body", kh)] if kh > 0.0 else [("head", 1.0)])
        else:
            out.append([("body", 1.0)])
    return out


def build():
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    src = bpy.data.objects["MeshySrc"]
    G3.SRC_TEX = SRC_TEX
    G3.TEX_PNG = TEX_PNG
    G3.TEX = TEX
    G3.AO_DIST = 2.0
    G3.warm_source = lambda s: None
    vg = src.vertex_groups.new(name="keep")
    for v in src.data.vertices:  # (the face, the knees' rings and the stinger kept denser)
        p = v.co
        w = 1.0
        if p.y < -26 and p.z > 38:
            w = 0.35
        if abs(p.z - KNEE_Z) < 3.0:
            w = min(w, 0.5)
        vg.add([v.index], w, 'REPLACE')
    me = G3.decimate(src, TRIS)
    for pl in me.polygons:
        pl.use_smooth = True
    D3._drop_crumbs(me)
    D3.SRC_TEX = SRC_TEX
    col = D3.source_vcols(me, src)
    vc = [0.0] * len(me.vertices)
    me, col, vc, vuv = G3.unwrap_split(me, col, vc)
    me.name = "Fort"
    for pl in me.polygons:
        pl.use_smooth = True
    ob = D3.make_object(me, col, vc)
    ob.name = "Fort"
    img = G3.bake_texture(ob, src)
    G3.vcol_from_texture(ob, img)
    # (the classes from the source's colours: nearest source vertex)
    scol = G3.source_colours(src)
    kd = KDTree(len(src.data.vertices))
    for i, v in enumerate(src.data.vertices):
        kd.insert(v.co, i)
    kd.balance()
    near_col = [scol[kd.find(v.co)[1]] for v in me.vertices]
    cls = classify(me, near_col)
    arm = build_armature()
    w = weights(me, cls, arm)
    ob.parent = arm
    md = ob.modifiers.new("Armature", 'ARMATURE')
    md.object = arm
    groups = {}
    grp = []
    for i, ws in enumerate(w):
        for n, wt in ws:
            if n not in groups:
                groups[n] = ob.vertex_groups.new(name=n)
            groups[n].add([i], wt, 'REPLACE')
        c = cls[i]
        grp.append(10 + list(LEGS).index(c[3:]) if c.startswith("leg") else (3 if c.startswith("tail") else (2 if c == "head" else 1)))
    me.attributes["grp"].data.foreach_set("value", grp)
    me.attributes["part"].data.foreach_set("value", [1.0 if c.startswith("leg") else (2.0 if c.startswith("tail") else 0.0) for c in cls])
    me.attributes["surf"].data.foreach_set("value", [3.0] * len(cls))
    ob.data.materials.clear()
    ob.data.materials.append(G3.preview_material(img))
    bpy.data.objects.remove(src)
    bpy.data.orphans_purge(do_recursive=True)
    print("MESH verts %d tris %d" % (len(me.vertices), sum(len(p.vertices) - 2 for p in me.polygons)))
    author_actions(arm)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND)


def enhance_source(src):
    """Meshy's flat colours given the paintings' surface (art-inbox/Fort; the Developer 2026-10-17: "do an
    improved texture for fort class"), in 3D on the source before the bake (no UV seams): the cream hide
    mottled and stippled with fine brown dots, warmer in places; the maroon legs and purple plates
    streaked along their length, lighter and darker."""
    for m in src.data.materials:
        if not m or not m.use_nodes:
            continue
        nt = m.node_tree
        bsdf = [n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'][0]
        if not bsdf.inputs["Base Color"].links:
            continue
        base = bsdf.inputs["Base Color"].links[0].from_socket
        N = nt.nodes.new
        L = nt.links.new
        tc = N("ShaderNodeTexCoord")
        lum = N("ShaderNodeRGBToBW")
        L(base, lum.inputs[0])
        sep = N("ShaderNodeSeparateColor")
        L(base, sep.inputs[0])
        cream = N("ShaderNodeMapRange")
        cream.inputs["From Min"].default_value = 0.32
        cream.inputs["From Max"].default_value = 0.5
        L(lum.outputs[0], cream.inputs["Value"])
        rg = N("ShaderNodeMath")
        rg.operation = 'SUBTRACT'
        L(sep.outputs[0], rg.inputs[0])
        L(sep.outputs[1], rg.inputs[1])
        maroon = N("ShaderNodeMapRange")
        maroon.inputs["From Min"].default_value = 0.05
        maroon.inputs["From Max"].default_value = 0.12
        L(rg.outputs[0], maroon.inputs["Value"])
        br = N("ShaderNodeMath")
        br.operation = 'SUBTRACT'
        L(sep.outputs[2], br.inputs[0])
        L(sep.outputs[0], br.inputs[1])
        purple = N("ShaderNodeMapRange")
        purple.inputs["From Min"].default_value = 0.02
        purple.inputs["From Max"].default_value = 0.1
        L(br.outputs[0], purple.inputs["Value"])
        # mottling (~6 m blotches) over everything
        nz = N("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 0.16
        nz.inputs["Detail"].default_value = 4.0
        L(tc.outputs["Object"], nz.inputs["Vector"])
        mot = N("ShaderNodeMapRange")
        mot.inputs["To Min"].default_value = 0.62
        mot.inputs["To Max"].default_value = 1.18
        L(nz.outputs["Fac"], mot.inputs["Value"])
        c1 = N("ShaderNodeMix")
        c1.data_type = 'RGBA'
        c1.blend_type = 'MULTIPLY'
        c1.inputs["Factor"].default_value = 1.0
        L(base, c1.inputs[6])
        L(mot.outputs[0], c1.inputs[7])
        # stipple: fine brown dots on the cream (~0.5 m apart), in patches
        vo = N("ShaderNodeTexVoronoi")
        vo.inputs["Scale"].default_value = 3.0
        L(tc.outputs["Object"], vo.inputs["Vector"])
        dot = N("ShaderNodeMapRange")
        dot.inputs["From Min"].default_value = 0.22
        dot.inputs["From Max"].default_value = 0.08
        L(vo.outputs["Distance"], dot.inputs["Value"])
        nz2 = N("ShaderNodeTexNoise")
        nz2.inputs["Scale"].default_value = 0.6
        L(tc.outputs["Object"], nz2.inputs["Vector"])
        dens = N("ShaderNodeMapRange")
        dens.inputs["From Min"].default_value = 0.35
        dens.inputs["From Max"].default_value = 0.65
        L(nz2.outputs["Fac"], dens.inputs["Value"])
        dm = N("ShaderNodeMath")
        dm.operation = 'MULTIPLY'
        L(dot.outputs[0], dm.inputs[0])
        L(dens.outputs[0], dm.inputs[1])
        dm2 = N("ShaderNodeMath")
        dm2.operation = 'MULTIPLY'
        L(dm.outputs[0], dm2.inputs[0])
        L(cream.outputs[0], dm2.inputs[1])
        dm3 = N("ShaderNodeMath")
        dm3.operation = 'MULTIPLY'
        dm3.inputs[1].default_value = 0.85
        L(dm2.outputs[0], dm3.inputs[0])
        c2 = N("ShaderNodeMix")
        c2.data_type = 'RGBA'
        c2.inputs[7].default_value = (0.36, 0.17, 0.09, 1.0)
        L(c1.outputs[2], c2.inputs[6])
        L(dm3.outputs[0], c2.inputs["Factor"])
        # the cream warmer (an orange wash, as the paintings' shading) where the mottling is low
        wm = N("ShaderNodeMapRange")
        wm.inputs["From Min"].default_value = 0.7
        wm.inputs["From Max"].default_value = 0.3
        L(nz.outputs["Fac"], wm.inputs["Value"])
        wm2 = N("ShaderNodeMath")
        wm2.operation = 'MULTIPLY'
        L(wm.outputs[0], wm2.inputs[0])
        L(cream.outputs[0], wm2.inputs[1])
        wm3 = N("ShaderNodeMath")
        wm3.operation = 'MULTIPLY'
        wm3.inputs[1].default_value = 0.75
        L(wm2.outputs[0], wm3.inputs[0])
        c3 = N("ShaderNodeMix")
        c3.data_type = 'RGBA'
        c3.blend_type = 'MULTIPLY'
        c3.inputs[7].default_value = (1.0, 0.68, 0.42, 1.0)
        L(c2.outputs[2], c3.inputs[6])
        L(wm3.outputs[0], c3.inputs["Factor"])
        # the legs and plates streaked along their length
        mp = N("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (2.5, 2.5, 0.12)
        L(tc.outputs["Object"], mp.inputs["Vector"])
        st = N("ShaderNodeTexNoise")
        st.inputs["Scale"].default_value = 1.2
        st.inputs["Detail"].default_value = 6.0
        L(mp.outputs[0], st.inputs["Vector"])
        stm = N("ShaderNodeMapRange")
        stm.inputs["To Min"].default_value = 0.5
        stm.inputs["To Max"].default_value = 1.6
        L(st.outputs["Fac"], stm.inputs["Value"])
        mrm = N("ShaderNodeMath")
        mrm.operation = 'MAXIMUM'
        L(maroon.outputs[0], mrm.inputs[0])
        L(purple.outputs[0], mrm.inputs[1])
        sm = N("ShaderNodeMix")
        sm.data_type = 'FLOAT'
        sm.inputs[2].default_value = 1.0
        L(stm.outputs[0], sm.inputs[3])
        L(mrm.outputs[0], sm.inputs[0])
        c4 = N("ShaderNodeMix")
        c4.data_type = 'RGBA'
        c4.blend_type = 'MULTIPLY'
        c4.inputs["Factor"].default_value = 1.0
        L(c3.outputs[2], c4.inputs[6])
        L(sm.outputs[0], c4.inputs[7])
        L(c4.outputs[2], bsdf.inputs["Base Color"])
    print("ENHANCED the source's material")


# --- the poses ----------------------------------------------------------------------------------------
def rot_about(p, R):
    p = Vector(p)
    return Matrix.Translation(p) @ R.to_4x4() @ Matrix.Translation(-p)


def eul(pitch=0.0, yaw=0.0, roll=0.0):
    """Blender frame: pitch about x (+: the front, -y, up), yaw about z, roll about y."""
    return Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(-pitch, 3, 'X') @ Matrix.Rotation(roll, 3, 'Y')


def sstep(a, b, x):
    return G3.sstep(a, b, x)


class Poser:
    def __init__(self, arm):
        self.rig = vatlib.Rig(arm)
        self.legs = {}
        for n in LEGS:
            hip = leg_at(n, HIP_Z)
            knee = leg_at(n, KNEE_Z)
            foot = Vector(LEGS[n][0])
            side = -1.0 if n[0] == "L" else 1.0
            self.legs[n] = {"H": hip, "K": knee, "F": foot, "la": (knee - hip).length, "lb": (foot - knee).length, "side": side}

    def pose(self, p):
        """p: dz, dy, dx (m), pitch, roll, yaw; head (pitch, yaw); tail [(pitch, yaw)] per segment; feet
        {name: Blender position of the foot} (default: rest); knee_out {name: extra pole outward}."""
        R = self.rig
        R.reset()
        g = p.get
        piv = Vector(BODY[0]).lerp(Vector(BODY[1]), 0.5)
        Tb = Matrix.Translation(Vector((g("dx", 0.0), g("dy", 0.0), g("dz", 0.0)))) @ rot_about(piv, eul(g("pitch", 0.0), g("yaw", 0.0), g("roll", 0.0)))
        R.set("root", Matrix.Identity(4))
        R.set("body", Tb)
        hp, hy = g("head", (0.0, 0.0))
        R.set("head", Tb @ rot_about(HEAD[0], eul(hp, hy, 0.0)))
        T = Tb
        ts = g("tail", [(0.0, 0.0)] * (len(TAIL) - 1))
        for k in range(len(TAIL) - 1):
            pk, yk = ts[k] if k < len(ts) else (0.0, 0.0)
            T = T @ rot_about(TAIL[k], eul(pk, yk, 0.0))
            R.set("tail%d" % k, T)
        feet = g("feet", {})
        bend = g("bend", ())
        for n, L in self.legs.items():
            H = Tb @ L["H"]
            Fp = Vector(feet.get(n, L["F"]))
            # (and to take up a change of level - a foot asked well inside the leg's reach: higher ground,
            # the body sunk: the Developer 2026-10-17, "or when changing level and it looks appropriate")
            if n in bend:
                # (a stiff joint: KNEE_MAX at most - the foot held out to the reach that allows)
                la, lb = L["la"], L["lb"]
                dmin = math.sqrt(la * la + lb * lb + 2 * la * lb * math.cos(math.radians(KNEE_MAX)))
                if (Fp - H).length < dmin:
                    Fp = H + (Fp - H).normalized() * dmin
                # (the knee works only to stab: the Developer 2026-10-17)
                pole = (Vector((L["side"], 0.0, 0.0)) * (1.0 + g("knee_out", {}).get(n, 0.0)) + Vector((0, 0, -0.3))).normalized()
                K = vatlib.two_bone_ik(H, Fp, L["la"], L["lb"], pole)
            else:
                # Stiff, straight as a stilt (the Developer 2026-10-17: "walk using its legs mostly as
                # straight legged things"): pivoting at the hip only, its full length toward the target.
                # (the whole red leg one rigid shaft from the body: the Developer 2026-10-17, "walk from
                # the body segment like the whole red leg thing is stiff and unarticulated" - so its foot
                # lies on the sphere round the hip; one lifts by swinging out, and comes down swinging in)
                Lt = L["la"] + L["lb"]
                hz = Vector((Fp.x - H.x, Fp.y - H.y, 0.0))
                r = min(hz.length, Lt * 0.999)
                hz = hz.normalized() * r if hz.length > 1e-6 else Vector((0, 0, 0))
                Fp = H + hz + Vector((0, 0, -math.sqrt(Lt * Lt - r * r)))
                d = (Fp - H).normalized()
                K = H + d * L["la"]
            hint = Vector((0.0, 1.0, 0.0))
            R.set("thigh." + n, vatlib.frame(H, K, hint) @ vatlib.frame(L["H"], L["K"], hint).inverted())
            R.set("shin." + n, vatlib.frame(K, Fp, hint) @ vatlib.frame(L["K"], L["F"], hint).inverted())
        return R


def foot(P, n, dx=0.0, dy=0.0, dz=0.0):
    F = P.legs[n]["F"]
    return (F.x + dx * P.legs[n]["side"], F.y + dy, max(0.0, F.z + dz))


def bump(u, c, w):
    d = (u - c + 0.5) % 1.0 - 0.5
    return 0.0 if abs(d) >= w else 0.5 + 0.5 * math.cos(math.pi * d / w)


IDLE_T = 6.0
WALK = {"stride": 13.0, "duty": 0.66, "lift": 3.5, "swing_out": 8.0, "period": 2.6}
# the ripple: down each side from rear to front, the two sides half a beat apart
PHASE = {"L3": 0.0, "L2": 0.12, "L1": 0.24, "L0": 0.36, "R3": 0.5, "R2": 0.62, "R1": 0.74, "R0": 0.86}


def tail_rest_sway(u, amp=1.0):
    """The abdomen alive (the Developer 2026-10-17: "the abdomen moving around"): slow rolling waves down
    it, swinging side to side, the stinger end flexing more than the root."""
    w = math.tau * u
    n = len(TAIL) - 1
    # (the Developer 2026-11-28: "vary the sway ... so its not so rhymic": it was one sine a cycle. Now three whole beats a
    # cycle (it still loops), unequal and out of step down the chain: a slow drift, a roll over it, a quicker flick)
    out = []
    for k in range(n):
        pk = 0.55 * math.sin(w - k * 0.8) + 0.32 * math.sin(2 * w + 1.9 - k * 0.5) + 0.24 * math.sin(3 * w + 4.1 - k * 1.1)
        yk = 0.5 * math.sin(w + 1.3 - k * 0.7) + 0.36 * math.sin(2 * w + 0.4 - k * 1.0) + 0.25 * math.sin(3 * w + 2.6 - k * 0.4)
        out.append((amp * (0.05 + 0.04 * k / n) * pk, amp * (0.06 + 0.1 * k / n) * yk))
    return out


def head_look(u, amp=1.0):
    """The head turning slowly, looking about, a little nod (whole beats a cycle: it loops)."""
    w = math.tau * u
    return (amp * (0.05 * math.sin(w + 0.4) + 0.025 * math.sin(2 * w + 1.1)), amp * (0.16 * math.sin(w) + 0.05 * math.sin(3 * w + 0.6)))


def pose_idle(P, u):
    w = math.tau * u
    feet = {}
    k = bump(u, 0.6, 0.1)
    feet["L1"] = foot(P, "L1", 0.0, -0.8 * k, 1.2 * k)  # (a leg shifted, set down again)
    return {"dz": 0.35 * math.sin(w), "pitch": 0.008 * math.sin(w), "roll": 0.006 * math.sin(w + 0.7), "head": head_look(u),
            "tail": tail_rest_sway(u, 1.3), "feet": feet}


def gait(P, u, gt):
    feet = {}
    for n in P.legs:
        s = (u - PHASE[n]) % 1.0
        sw = gt["stride"]
        if s < gt["duty"]:
            k = s / gt["duty"]
            feet[n] = foot(P, n, 0.0, -sw * 0.5 + sw * k, 0.0)
        else:
            k = (s - gt["duty"]) / (1.0 - gt["duty"])
            e = k * k * (3 - 2 * k)
            feet[n] = foot(P, n, gt["swing_out"] * math.sin(math.pi * k), sw * 0.5 - sw * e, 0.0)  # (lifted by swinging out: a stiff leg)
    return feet


def pose_walk(P, u):
    w = math.tau * u
    return {"feet": gait(P, u, WALK), "dz": -0.3 + 0.35 * math.cos(w * 4), "roll": 0.012 * math.sin(w), "yaw": 0.01 * math.sin(w),
            "pitch": 0.005 * math.sin(2 * w), "head": head_look(u, 0.8), "tail": tail_rest_sway(u, 1.6)}


STAB_T = 2.2
STAB_WIND = 1.0  # (the tell: the leg hoisted high, the spike's point down over its target)


def pose_stab(P, t, n):
    """One front leg raised high and forward, pointed down (the tell), then driven down into the ground
    ahead (the blow at STAB_WIND + 0.15), held, pulled out, set back."""
    up = sstep(0.0, STAB_WIND * 0.8, t)
    down = sstep(STAB_WIND, STAB_WIND + 0.18, t)
    out_ = sstep(STAB_WIND + 0.55, STAB_T, t)
    L = P.legs[n]
    raised = Vector(foot(P, n, 4.0, -16.0, 24.0))
    struck = Vector(foot(P, n, -2.0, -20.0, 0.0))
    rest = Vector(foot(P, n))
    pos = rest.lerp(raised, up)
    pos = pos.lerp(struck, down)
    pos = pos.lerp(rest, out_)
    feet = {n: tuple(pos)}
    other = n[0] + "1"
    feet[other] = foot(P, other, 1.0 * up * (1 - out_), 2.0 * up * (1 - out_), 0.0)  # (braced)
    lean = (0.04 * up - 0.07 * down) * (1 - out_)
    tr = 0.006 * math.sin(t * 40.0) * up * (1 - down)
    return {"feet": feet, "bend": (n,), "pitch": -lean + tr, "roll": 0.03 * up * (1 - out_) * (-L["side"]), "dz": -0.8 * down * (1 - out_),
            "head": (-0.08 * down * (1 - out_), -0.12 * L["side"] * up * (1 - out_)), "tail": tail_rest_sway(t / STAB_T, 0.5)}


LASH_T = 2.4
LASH_WIND = 1.0


def pose_lash(P, t):
    """The tail: drawn back and coiled tighter (the tell), then lashed out forward - uncurling, the
    stinger whipping up and round in front of it - and recoiled."""
    coil = sstep(0.0, LASH_WIND, t) * (1.0 - sstep(LASH_WIND, LASH_WIND + 0.12, t))
    strike = sstep(LASH_WIND, LASH_WIND + 0.25, t) * (1.0 - sstep(LASH_WIND + 0.7, LASH_T, t))
    whip = sstep(LASH_WIND + 0.15, LASH_WIND + 0.45, t) * (1.0 - sstep(LASH_WIND + 0.8, LASH_T, t))
    n = len(TAIL) - 1
    tail = []
    for k in range(n):
        # (+ curls it tighter under, -: swings it out forward: the root swung out and down, the tip
        # curled up like a scorpion's, the stinger thrust ahead of the head)
        pk = 0.12 * coil + strike * (-0.34 if k < 3 else 0.14) + 0.12 * whip * math.sin(k * 0.9 + t * 9.0) * (k / n)
        yk = 0.3 * whip * (k / n) * math.sin(t * 6.0 + k * 0.6)
        tail.append((pk, yk))
    return {"tail": tail, "pitch": 0.03 * coil - 0.04 * strike, "dz": -0.6 * coil, "head": (0.05 * coil - 0.08 * strike, 0.0)}


SLAP_T = 1.9
SLAP_WIND = 0.65  # (the tell: the tail wound round to one side, the body turned away; FortClass SLAP_WIND)
SLAP_SWEEP = 0.3


def pose_slap(P, t, side):
    """The tail slap (the Developer 2026-10-30: "a slap ... if you get slapped you get damaged (pretty heavily if
    near the barb) but it's not a 1 shot"): the body under the cord the game swings - wound away to `side`
    (+1 its +x), crouched and braced, the tail curled round that way (the tell); then the whole body throws
    itself round the other way behind the sweep, the tail lashing through, and settles."""
    coil = sstep(0.0, SLAP_WIND * 0.85, t) * (1.0 - sstep(SLAP_WIND, SLAP_WIND + 0.12, t))
    swing = sstep(SLAP_WIND, SLAP_WIND + SLAP_SWEEP, t) * (1.0 - sstep(SLAP_WIND + 0.65, SLAP_T, t))
    tr = 0.005 * math.sin(t * 38.0) * sstep(0.3, SLAP_WIND, t) * (1.0 - swing)
    n = len(TAIL) - 1
    tail = [(0.06 * coil - 0.05 * swing, side * (0.15 * coil - 0.22 * swing) * (0.4 + 0.6 * k / n)) for k in range(n)]  # (gentle: the cord's root is on its tip)
    feet = {}
    for nm, L in P.legs.items():
        if L["side"] * side < 0:  # (the legs on the far side from the wind-up: braced out to take the throw)
            feet[nm] = foot(P, nm, 2.5 * (coil + swing), 0.0, 0.0)
    return {"feet": feet, "yaw": side * (0.1 * coil - 0.16 * swing) + tr, "roll": side * (0.035 * coil - 0.05 * swing),
            "dz": -1.2 * coil - 0.5 * swing, "pitch": 0.015 * coil,
            "head": (-0.04 * coil, -side * (0.18 * coil - 0.2 * swing)), "tail": tail}


ACID_T = 3.8
ACID_WIND = 0.7  # (the tell: the head drawn up and back, the throat working; FortClass ACID_WIND)
ACID_SPRAY = 2.2  # (the mist: the head thrust out and down over its target, sweeping a little side to side)


def pose_acid(P, t):
    """The acid mist (the Developer 2026-10-30: "some kind of acid attack where it mists acid from its head ... used
    for eventually melting defensive walls"): the head drawn up and back (the tell), then thrust out and down, the
    body leaning in behind it, trembling, sweeping slowly across what it's dousing; then it draws back."""
    up = sstep(0.0, ACID_WIND, t) * (1.0 - sstep(ACID_WIND, ACID_WIND + 0.25, t))
    spray = sstep(ACID_WIND, ACID_WIND + 0.25, t) * (1.0 - sstep(ACID_WIND + ACID_SPRAY, ACID_T, t))
    tr = 0.006 * math.sin(t * 47.0) * spray
    sweep = 0.12 * math.sin((t - ACID_WIND) * 2.6) * spray
    feet = {n: foot(P, n, 1.5 * spray, 0.0, 0.0) for n in ("L0", "R0")}  # (the front legs set out to lean on)
    return {"feet": feet, "pitch": 0.02 * up - 0.05 * spray + tr, "dz": 0.8 * up - 1.6 * spray, "yaw": 0.25 * sweep,
            "head": (0.22 * up - 0.42 * spray + 2.0 * tr, sweep), "tail": tail_rest_sway(t / ACID_T, 0.6)}


DEATH_T = 3.5


def pose_death(P, t):
    """The legs buckle - the front first, then the rear - it crashes onto its belly, the tail flops."""
    g = sstep(0.2, 2.6, t)
    feet = {}
    for n, L in P.legs.items():
        k = sstep(0.2 + 0.3 * int(n[1]), 2.4 + 0.2 * int(n[1]), t)
        feet[n] = foot(P, n, 10.0 * k, 4.0 * k * (1 if int(n[1]) > 1 else -1), 0.0)
    tail = [(-0.1 * g - 0.05 * k, 0.15 * g * math.sin(k)) for k in range(len(TAIL) - 1)]
    return {"feet": feet, "dz": -26.0 * g, "pitch": 0.05 * g, "roll": 0.06 * g, "tail": tail, "head": (-0.25 * g, 0.2 * g),
            "knee_out": {n: 2.0 * g for n in LEGS}, "bend": tuple(LEGS)}


CYCLES = [
    ("idle", pose_idle, 64, 16, True, IDLE_T),
    ("walk", pose_walk, 48, 0, True, WALK["period"]),
    ("stab_l", lambda P, t: pose_stab(P, t, "L0"), 44, 20, False, STAB_T),
    ("stab_r", lambda P, t: pose_stab(P, t, "R0"), 44, 20, False, STAB_T),
    ("lash", pose_lash, 48, 20, False, LASH_T),
    ("death", pose_death, 56, 16, False, DEATH_T),
    ("slap_r", lambda P, t: pose_slap(P, t, 1.0), 38, 20, False, SLAP_T),
    ("slap_l", lambda P, t: pose_slap(P, t, -1.0), 38, 20, False, SLAP_T),
    ("acid", pose_acid, 46, 12, False, ACID_T),
]


def author_actions(arm):
    P = Poser(arm)
    first = 1
    for name, fn, n, fps, loop, dur in CYCLES:
        act = vatlib.new_action(arm, "F_" + name)
        for k in range(n + (1 if loop else 0)):
            arg = (k % n) / n if loop else dur * k / (n - 1)
            P.pose(fn(P, arg))
            P.rig.key(first + k)
        act["vat_first"] = first
        act["vat_frames"] = n
        act["vat_loop"] = loop
        act["vat_len"] = dur
        first += n + 8
        print("ACTION", name, n)
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = first


def render(out_dir):
    """The cycles from a three-quarter view, a TSF stand-in (18 m) beside it for scale."""
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    arm = bpy.data.objects["FortRig"]
    for img in bpy.data.images:
        img.alpha_mode = 'NONE'
    cam = vatlib.setup_render((640, 520), bg=(0.82, 0.83, 0.85))
    sc = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=800)
    bpy.ops.mesh.primitive_cylinder_add(radius=3.0, depth=18.0, location=(-48, -10, 9))
    os.makedirs(out_dir, exist_ok=True)
    steps = {"idle": [0], "walk": [0, 12, 24, 36], "stab_l": [0, 16, 20, 24, 36], "lash": [0, 20, 24, 28, 34], "death": [55]}
    for name, frames in steps.items():
        act = bpy.data.actions["F_" + name]
        vatlib.use_action(arm, act)
        for f in frames:
            sc.frame_set(int(act["vat_first"]) + f)
            for vn, e in (("tq", (-120, -120, 70)), ("side", (-170, -10, 30))):
                if vn == "side" and name not in ("walk", "stab_l", "lash"):
                    continue
                cam.location = Vector(e)
                cam.rotation_euler = (Vector((0, -4, 28)) - Vector(e)).to_track_quat('-Z', 'Y').to_euler()
                cam.data.lens = 40
                sc.render.filepath = os.path.join(out_dir, "%s_%02d_%s.png" % (name, f, vn))
                bpy.ops.render.render(write_still=True)
    print("RENDERED", out_dir)


# --- the bake, the stinger's tentacle ---------------------------------------------------------------
def cycles_for_bake():
    out = []
    for name, fn, n, fps, loop, dur in CYCLES:
        act = bpy.data.actions["F_" + name]
        out.append({"name": name, "action": act, "frames": n, "fps": fps, "loop": loop, "first": int(act["vat_first"])})
    return out


def strays(save):
    """Stray tail vertices (the Developer 2026-11-09, art-inbox/beta/fort/thisspike.png): the tail's vertices were picked by
    distance from its bone chain, which leaves a few alone in the middle of the body's surface; when the tail strikes each
    pulls a long spike out of the belly. Only tail vertices in tiny islands with no other tail vertex round them move, onto
    their neighbours' weights: nothing that is really part of the abdomen is touched (a wider reweight tore it, 2026-11-08)."""
    ob = bpy.data.objects["Fort"]
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    n = len(me.vertices)
    wt = []
    for v in me.vertices:
        wt.append({names[g.group]: g.weight for g in v.groups if g.weight > 1e-4})
    dom = [max(w, key=w.get) if w else "" for w in wt]
    # (welded by position: the UV seams split the vertices, the surface doesn't)
    key = {}
    weld = [0] * n
    for i, v in enumerate(me.vertices):
        k = (round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))
        weld[i] = key.setdefault(k, len(key))
    members = [[] for _ in key]
    for i in range(n):
        members[weld[i]].append(i)
    adj = [set() for _ in key]
    for e in me.edges:
        a, b = weld[e.vertices[0]], weld[e.vertices[1]]
        if a != b:
            adj[a].add(b)
            adj[b].add(a)
    is_tail = [any(dom[i].startswith("tail") for i in m) for m in members]
    seen = [False] * len(key)
    moved = []
    for s0 in range(len(key)):
        if seen[s0] or not is_tail[s0]:
            continue
        seen[s0] = True
        isle = [s0]
        for v in isle:
            for u in adj[v]:
                if is_tail[u] and not seen[u]:
                    seen[u] = True
                    isle.append(u)
        if len(isle) > STRAY_MAX:
            continue
        ring = set(u for v in isle for u in adj[v] if not is_tail[u])
        if not ring or any(dom[members[u][0]].startswith("leg") for u in ring):
            continue
        new = {}
        for u in ring:
            for k, x in wt[members[u][0]].items():
                new[k] = new.get(k, 0.0) + x
        tot = sum(new.values())
        new = {k: x / tot for k, x in new.items()}
        for v in isle:
            for i in members[v]:
                moved.append(i)
                for g in ob.vertex_groups:
                    g.remove([i])
                for k, x in new.items():
                    ob.vertex_groups[k].add([i], x, 'REPLACE')
                head = max(new, key=new.get) == "head"
                me.attributes["grp"].data[i].value = 2 if head else 1
                me.attributes["part"].data[i].value = 0.0
        c = me.vertices[members[isle[0]][0]].co
        print("STRAY island of %d at x %.1f, up %.1f, y %.1f -> %s" % (len(isle), c.x, c.z, c.y, max(new, key=new.get)))
    print("STRAYS moved %d vertices" % len(moved))
    if save:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)

TAIL_BAND = 6.0  # m along the surface each side of the abdomen's join over which its weights blend
TAIL_SOFT = 4  # passes softening the abdomen's own segment to segment blend


def tail_smooth(save, band=TAIL_BAND):
    """The abdomen's join (the Developer 2026-11-28: "the fort class moves its ... whole abdomen thing in a sway and it looks
    pretty bad ... a lot of vertex problems / stretching"): its vertices were picked by distance from the tail's chain, so
    along that line a vertex wholly on a tail bone sat beside one wholly on the body, and the edge between them stretched
    6-10x in the idle and the walk (25x in the lash). No vertex changes sides here (the reclassifying of 2026-11-08 tore
    it): the weights are spread along the mesh's own surface, `band` m each side of that line (the harmonic blend between
    what's beyond it either side), then the abdomen's segments softened into each other. The legs' vertices are left."""
    import heapq
    ob = bpy.data.objects["Fort"]
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    n = len(me.vertices)
    wt = [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in me.vertices]
    key = {}
    weld = [0] * n
    for i, v in enumerate(me.vertices):
        weld[i] = key.setdefault((round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3)), len(key))
    m = len(key)
    rep = [0] * m
    members = [[] for _ in range(m)]
    for i in range(n):
        rep[weld[i]] = i
        members[weld[i]].append(i)
    co = [me.vertices[rep[a]].co for a in range(m)]
    adj = [dict() for _ in range(m)]
    for e in me.edges:
        a, b = weld[e.vertices[0]], weld[e.vertices[1]]
        if a != b:
            d = max((co[a] - co[b]).length, 0.02)
            adj[a][b] = d
            adj[b][a] = d
    w = [dict(wt[rep[a]]) for a in range(m)]
    leg = [any(k.startswith("thigh") or k.startswith("shin") for k in w[a]) for a in range(m)]
    tsum = [sum(x for k, x in w[a].items() if k.startswith("tail")) for a in range(m)]
    # (the joins: an edge with the abdomen one end, the body or the head the other; and the head's own with the body,
    # a hard line across the throat just over the abdomen, 5-9x)
    cat = [max((tsum[a], "t"), (w[a].get("head", 0.0), "h"), (w[a].get("body", 0.0), "b"))[1] for a in range(m)]
    dist = {}
    heap = []
    for a in range(m):
        if leg[a]:
            continue
        for b in adj[a]:
            if not leg[b] and cat[a] != cat[b]:
                dist[a] = 0.0
                heap.append((0.0, a))
                break
    heapq.heapify(heap)
    while heap:
        d, a = heapq.heappop(heap)
        if d > dist.get(a, 1e9):
            continue
        for b, l in adj[a].items():
            if leg[b] or d + l >= band:
                continue
            if d + l < dist.get(b, 1e9):
                dist[b] = d + l
                heapq.heappush(heap, (d + l, b))
    free = sorted(dist)
    for _ in range(400):
        for a in free:
            acc = {}
            tot = 0.0
            for b, l in adj[a].items():
                k = 1.0 / l
                tot += k
                for g, x in w[b].items():
                    acc[g] = acc.get(g, 0.0) + x * k
            w[a] = {g: x / tot for g, x in acc.items() if x / tot > 1e-4}
    # (the abdomen's own segments into each other)
    soft = [a for a in range(m) if not leg[a] and (a in dist or tsum[a] > 0.0)]
    for _ in range(TAIL_SOFT):
        new = {}
        for a in soft:
            acc = {g: x for g, x in w[a].items()}
            tot = 1.0
            for b, l in adj[a].items():
                if leg[b]:
                    continue
                k = 1.0 / len(adj[a])
                tot += k
                for g, x in w[b].items():
                    acc[g] = acc.get(g, 0.0) + x * k
            new[a] = {g: x / tot for g, x in acc.items() if x / tot > 1e-4}
        for a, x in new.items():
            w[a] = x
    changed = 0
    for a in set(free) | set(soft):
        tot = sum(w[a].values())
        for i in members[a]:
            changed += 1
            for g in ob.vertex_groups:
                g.remove([i])
            for k, x in w[a].items():
                ob.vertex_groups[k].add([i], x / tot, 'REPLACE')
    print("TAIL SMOOTH: %d vertices in the band (%.1f m), %d softened, %d written" % (len(free), band, len(soft), changed))
    if save:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)


LEG_BAND = 4.0  # m along the surface each side of a leg's join with the body (or with the next leg's spike over the back)


def leg_smooth(save, band=LEG_BAND):
    """The legs' joins (the Developer 2026-11-28: "then fix the legs"): where a leg passes through the body's flank and where
    the spikes' tops meet over the back, a vertex wholly on one leg sat beside one wholly on the body, the head or the next
    leg: edges 9-18x in the walk. As tail_smooth: the weights spread along the surface `band` m each side of those lines
    (the harmonic blend between what's beyond), no vertex changing sides; a leg's own thigh and shin as they were."""
    import heapq
    ob = bpy.data.objects["Fort"]
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    n = len(me.vertices)
    wt = [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in me.vertices]
    key = {}
    weld = [0] * n
    for i, v in enumerate(me.vertices):
        weld[i] = key.setdefault((round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3)), len(key))
    m = len(key)
    rep = [0] * m
    members = [[] for _ in range(m)]
    for i in range(n):
        rep[weld[i]] = i
        members[weld[i]].append(i)
    co = [me.vertices[rep[a]].co for a in range(m)]
    adj = [dict() for _ in range(m)]
    for e in me.edges:
        a, b = weld[e.vertices[0]], weld[e.vertices[1]]
        if a != b:
            d = max((co[a] - co[b]).length, 0.02)
            adj[a][b] = d
            adj[b][a] = d
    w = [dict(wt[rep[a]]) for a in range(m)]

    def cat(a):
        by = {}
        for k, x in w[a].items():
            c = k.split(".")[1] if "." in k else "o"
            by[c] = by.get(c, 0.0) + x
        return max(by, key=by.get) if by else "o"
    cats = [cat(a) for a in range(m)]
    dist = {}
    heap = []
    for a in range(m):
        if any(cats[b] != cats[a] for b in adj[a]):
            dist[a] = 0.0
            heap.append((0.0, a))
    heapq.heapify(heap)
    while heap:
        d, a = heapq.heappop(heap)
        if d > dist.get(a, 1e9):
            continue
        for b, l in adj[a].items():
            if d + l < band and d + l < dist.get(b, 1e9):
                dist[b] = d + l
                heapq.heappush(heap, (d + l, b))
    free = sorted(dist)
    for _ in range(400):
        for a in free:
            acc = {}
            tot = 0.0
            for b, l in adj[a].items():
                k = 1.0 / l
                tot += k
                for g, x in w[b].items():
                    acc[g] = acc.get(g, 0.0) + x * k
            w[a] = {g: x / tot for g, x in acc.items() if x / tot > 1e-4}
    for a in free:
        tot = sum(w[a].values())
        for i in members[a]:
            for g in ob.vertex_groups:
                g.remove([i])
            for k, x in w[a].items():
                ob.vertex_groups[k].add([i], x / tot, 'REPLACE')
    print("LEG SMOOTH: %d vertices in the band (%.1f m)" % (len(free), band))
    if save:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)


def spike_tops(save):
    """The legs' spike tops (the Developer 2026-11-18: "the tops of their leg spikes seem attached to the body, noticeable
    especially when they are dead and fall to the ground"): classify() measured each leg against a line drawn from its
    foot and a point at z 26 (LEGS), which runs wide of the real shaft up top, and stopped at TOP_Z; the spikes rising
    above the back (up to 66 m) were left on the body or the head. Each leg's real line is fitted to its own thigh
    vertices (z 32-62), and every body/head vertex above SPIKE_Z0 within SPIKE_R of one goes onto that leg's thigh,
    blended in over SPIKE_Z0..SPIKE_Z1 (no tear where the spike leaves the back). Nothing below SPIKE_Z0 is touched."""
    ob = bpy.data.objects["Fort"]
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    wt = [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in me.vertices]
    dom = [max(w, key=w.get) if w else "body" for w in wt]
    fits = {}
    for n in LEGS:
        P = [me.vertices[i].co.copy() for i in range(len(wt)) if dom[i] == "thigh." + n and 32.0 < me.vertices[i].co.z < 62.0]
        c = sum(P, Vector()) / len(P)
        M = Matrix(((0, 0, 0), (0, 0, 0), (0, 0, 0)))
        for p in P:
            d = p - c
            for a in range(3):
                for b in range(3):
                    M[a][b] += d[a] * d[b]
        ax = Vector((0.2, 0.1, 1.0)).normalized()
        for _ in range(60):
            ax = (M @ ax).normalized()
        if ax.z < 0:
            ax = -ax
        fits[n] = (c, ax)
    moved = 0
    for i, v in enumerate(me.vertices):
        p = v.co
        if p.z <= SPIKE_Z0 or dom[i] not in ("body", "head"):
            continue
        best, bn = 1e9, None
        for n, (c, ax) in fits.items():
            d = p - c
            r = (d - ax * d.dot(ax)).length
            if r < best:
                best, bn = r, n
        if best > SPIKE_R:
            continue
        k = sstep(SPIKE_Z0, SPIKE_Z1, p.z)
        new = {g: x * (1.0 - k) for g, x in wt[i].items()}
        new["thigh." + bn] = new.get("thigh." + bn, 0.0) + k
        for g in ob.vertex_groups:
            g.remove([i])
        for g, x in new.items():
            if x > 1e-4:
                if g not in ob.vertex_groups:
                    ob.vertex_groups.new(name=g)
                ob.vertex_groups[g].add([i], x, 'REPLACE')
        if k > 0.5:
            me.attributes["grp"].data[i].value = 10 + list(LEGS).index(bn)
            me.attributes["part"].data[i].value = 1.0
        moved += 1
    print("SPIKE TOPS moved %d vertices onto the legs" % moved)
    if save:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)


SPIKE_Z0 = 50.0  # (m: below it, the back; the spikes clear it by 54)
SPIKE_Z1 = 54.0
SPIKE_R = 8.0  # (m from the leg's line: the spikes' bases are wide; the back's hump lies 10+ m off)



STRAY_MAX = 3


def bake(pack_dir):
    """The VAT pack (tools/vat_import.gd; its texture's uv in custom0), the cycles' lengths, and where the
    tail's tip is at rest (the tentacle's root: Godot frame)."""
    arm = bpy.data.objects["FortRig"]
    ob = bpy.data.objects["Fort"]
    lens = {name: dur for name, fn, n, fps, loop, dur in CYCLES}
    tip = Vector(TAIL[-1])
    info = vatlib.bake_vat(arm, ob, cycles_for_bake(), pack_dir,
                           {"len": lens, "walk_stride": WALK["stride"], "tail_tip": [tip.x, tip.z, tip.y],
                            "hip_y": HIP_Z, "knee_y": KNEE_Z, "stab_t": STAB_T, "stab_wind": STAB_WIND, "lash_t": LASH_T, "death_t": DEATH_T, "slap_t": SLAP_T, "slap_wind": SLAP_WIND, "acid_t": ACID_T, "acid_wind": ACID_WIND},
                           mesh_extra={"custom0": G3.custom0(ob)})
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)


TENT_LEN = 40.0  # (m at rest: the game stretches it to its target, up to ~2.4x)
TENT_BONES = 14
CREAM = (0.86, 0.66, 0.5)
CREAM_DK = (0.6, 0.4, 0.28)
PURPLE = (0.26, 0.2, 0.52)
STING = (0.82, 0.05, 0.05)
STING_DK = (0.35, 0.02, 0.03)


def _stinger_bm(bm, base, length, r0, col_fn):
    """The red stinger: a curved, faceted horn with serrated barbs up its back, along +Y from `base`."""
    rings = []
    n = 10
    sides = 8
    for i in range(n + 1):
        t = i / n
        r = r0 * (1.0 - t) ** 0.85 + 0.03
        c = Vector((0.0, base.y + length * t, base.z + 1.6 * t * t * length / 10.0))  # (curving up toward the tip)
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            bulge = 1.0 + (0.35 if (k == 2 and i % 2 == 1 and t < 0.8) else 0.0)  # (a barb)
            ring.append(bm.verts.new(c + Vector((math.cos(a) * r * bulge, 0.0, math.sin(a) * r * bulge * 0.8))))
        rings.append(ring)
    tip = bm.verts.new(Vector((0.0, base.y + length * 1.08, base.z + 1.6 * 1.17 * length / 10.0)))
    faces = []
    for i in range(n):
        for k in range(sides):
            k2 = (k + 1) % sides
            faces.append(bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])))
    for k in range(sides):
        faces.append(bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip)))
    return [v for r in rings for v in r] + [tip], faces


SPIKE_AT = TENT_LEN - 0.5  # (y on the cord where the model's spike is set on, base first)


def model_spike(bm):
    """The Fort's own red abdomen spike (fort_v1.blend "Fort": the tail's vertices whose colour is the spike's
    red), cut out of the model and set on the end of the cord, base at y SPIKE_AT, its point along +Y (the
    Developer 2026-10-17: "make the barbs match"): the faces mostly red at their corners, the open base
    capped. Its colours are the model's (linear). -> (new verts, their colours, the point's y)."""
    with bpy.data.libraries.load(BLEND) as (df, dt):
        dt.objects = ["Fort"]
    src = dt.objects[0]
    me = src.data
    ca = me.color_attributes["Col"]
    grp = me.attributes["grp"]
    red = set()
    for i, v in enumerate(me.vertices):
        c = ca.data[i].color
        if grp.data[i].value == 3 and c[0] > 0.25 and c[1] < 0.06 and c[2] < 0.06:
            red.add(i)
    # (its red is painted, not modelled apart, with red veins about the tail: cut it out by shape instead -
    # the tail beyond a plane across the red's base, near its axis, the piece joined to the point)
    rc = sum((me.vertices[i].co for i in red), Vector()) / len(red)
    pt = min(red, key=lambda i: me.vertices[i].co.z)  # (it hangs point-down)
    ax = (me.vertices[pt].co - rc).normalized()
    ts = [(me.vertices[i].co - rc).dot(ax) for i in red]
    t0 = sorted(ts)[len(ts) // 10]  # (the red's base, its stray flecks below the tenth left out)
    rad = sorted(((me.vertices[i].co - rc) - ax * (me.vertices[i].co - rc).dot(ax)).length for i in red)[int(len(red) * 0.9)] + 0.4
    keep = set()
    for i, v in enumerate(me.vertices):
        d = v.co - rc
        if grp.data[i].value == 3 and d.dot(ax) >= t0 and (d - ax * d.dot(ax)).length <= rad:
            keep.add(i)
    cand = [p for p in me.polygons if all(i in keep for i in p.vertices)]
    # the piece joined to the point
    by_v = {}
    for p in cand:
        for i in p.vertices:
            by_v.setdefault(i, []).append(p)
    seen = set()
    stack = [p for p in by_v.get(pt, [])]
    faces = []
    while stack:
        p = stack.pop()
        if p.index in seen:
            continue
        seen.add(p.index)
        faces.append(p)
        for i in p.vertices:
            stack.extend(q for q in by_v.get(i, []) if q.index not in seen)
    used = sorted({i for p in faces for i in p.vertices})
    ecount = {}
    for p in faces:
        for e in p.edge_keys:
            ecount[e] = ecount.get(e, 0) + 1
    rim = [e for e, n in ecount.items() if n == 1]
    rim_v = {i for e in rim for i in e}
    base = sum((me.vertices[i].co for i in rim_v), Vector()) / max(len(rim_v), 1)
    tip_i = max(used, key=lambda i: (me.vertices[i].co - base).length)
    axis = (me.vertices[tip_i].co - base).normalized()
    q = axis.rotation_difference(Vector((0, 1, 0)))
    to = lambda co: q @ (co - base) + Vector((0, SPIKE_AT, 0))
    new = {}
    cols = []
    for i in used:
        new[i] = bm.verts.new(to(me.vertices[i].co))
        c = ca.data[i].color
        cols.append((c[0], c[1], c[2]))
    for p in faces:
        try:
            bm.faces.new([new[i] for i in p.vertices])
        except ValueError:
            pass
    cap = bm.verts.new(Vector((0, SPIKE_AT, 0)))
    dark = min(cols, key=lambda c: c[0] + c[1] + c[2])
    cols.append(dark)
    for a, b in rim:
        try:
            bm.faces.new((new[b], new[a], cap))
        except ValueError:
            pass
    tip_y = to(me.vertices[tip_i].co).y
    print("SPIKE %d verts, %d faces, length %.2f m, point at y %.2f" % (len(used), len(faces), tip_y - SPIKE_AT, tip_y))
    bpy.data.objects.remove(src)
    return [new[i] for i in used] + [cap], cols, tip_y


SPIKE_TIP_Y = 47.71  # (the point: fort_class.gd STING_LEN / cockpit_death.gd TENT_TIP_Y - the reach unchanged)


def authored_spike(bm):
    """The cord's barb, the Fort's own red abdomen spike drawn clean (2026-10-24, the Developer: "the base model's
    flatter, simpler barb"; his earlier "the stinger thing is a bit weird looking front on" was model_spike's
    cut of it, a twisted off-axis sliver with cream shards). The body's barb (fort_v1.blend "Fort", red verts):
    a flat blade ~10 m long, a broad notched shoulder tapering to a long point, ~2 m thick, faceted flat, red.
    This one: the same blade built properly - a lozenge section (flat, edges to the sides, a keel front and
    back), a swept shoulder at the base, a long taper to the point at SPIKE_TIP_Y on the axis, and three
    ratchet barbs on each edge (steep underside, long slope back to the blade). Faceted (flat faces), outward
    normals, base at y SPIKE_AT - 0.3 along +Y, its width along x, its thickness along z, linear colours.
    -> (new verts in creation order, their colours, the point's y)."""
    def lin(c):
        return tuple(x ** 2.2 for x in c)
    c_edge = lin((0.74, 0.09, 0.05))
    c_face = lin((0.58, 0.04, 0.03))
    c_base = lin((0.34, 0.02, 0.03))
    y0 = SPIKE_AT - 0.3
    y1 = SPIKE_TIP_Y
    L = y1 - y0
    W0 = 2.0  # (half width at the shoulder)

    def shaft(t):  # (half width of the blade between the barbs)
        if t < 0.08:
            return W0 * (0.8 + 0.2 * t / 0.08)
        return W0 * max(0.0, 1.0 - (t - 0.08) / 0.92) ** 0.85
    barbs = [(0.26, 1.15), (0.49, 0.95), (0.70, 0.7)]  # (t of the barb's point, how far it stands out)
    ts = [(0.0, 0.0)]
    for t in (0.05, 0.12):
        ts.append((t, 0.0))
    for tb, out in barbs:
        ts.extend([(tb - 0.015, 0.0), (tb, out), (tb + 0.09, 0.0)])
    ts.append((0.93, 0.0))
    verts = []
    cols = []
    secs = []
    for t, out in ts:
        w = shaft(t) + out
        h = min(0.85, 0.42 * shaft(t))
        y = y0 + L * t
        if out > 0.0:
            h *= 0.55  # (the barb's thin edge)
        ring = []
        for (x, z, c) in ((-w, 0.0, c_edge), (0.0, h, c_face), (w, 0.0, c_edge), (0.0, -h, c_face)):
            v = bm.verts.new(Vector((x, y, z)))
            verts.append(v)
            cols.append(c_base if t == 0.0 else c)
            ring.append(v)
        secs.append(ring)
    tip = bm.verts.new(Vector((0.0, y1, 0.0)))
    verts.append(tip)
    cols.append(c_edge)
    faces = []
    for i in range(len(secs) - 1):
        for k in range(4):
            k2 = (k + 1) % 4
            faces.append(bm.faces.new((secs[i][k], secs[i][k2], secs[i + 1][k2], secs[i + 1][k])))
    for k in range(4):
        faces.append(bm.faces.new((secs[-1][k], secs[-1][(k + 1) % 4], tip)))
    capf = bm.faces.new(tuple(reversed(secs[0])))
    # outward: away from the axis (the base cap down the cord); faces flat, the facets showing
    bm.normal_update()
    for f in faces:
        c = f.calc_center_median()
        radial = Vector((c.x, 0.0, c.z))
        if f.normal.dot(radial) < 0.0:
            f.normal_flip()
    capf.normal_update()
    if capf.normal.y > 0.0:
        capf.normal_flip()
    allf = faces + [capf]
    for f in allf:
        f.smooth = False
    bmesh.ops.triangulate(bm, faces=allf)
    bm.normal_update()
    ntri = sum(1 for f in bm.faces if all(v in set(verts) for v in f.verts))
    print("SPIKE (authored) %d verts, %d tris, length %.2f m, point at y %.2f" % (len(verts), ntri, y1 - y0, y1))
    return verts, cols, y1


def tentacle(out_dir):
    """The stinger's tentacle as its own skinned model (the Developer 2026-10-17: "it should shoot out
    and be able to move around in a front arc"): a ridged, segmented fleshy cord - cream above, purple
    bands beneath, as the abdomen - tapering to the red stinger, on a chain of TENT_BONES bones along +Y
    (the game drives the chain along a curve to its target, stretching it); and the stinger alone (the
    cockpit's impale). Vertex-coloured, exported as GLB."""
    import bmesh as _bm
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = _bm.new()
    seg = TENT_LEN / TENT_BONES
    sides = 10
    rings = []
    cols = []
    rows = TENT_BONES * 3
    for i in range(rows + 1):
        t = i / rows
        y = TENT_LEN * t
        ph = (i % 3) / 3.0
        r = (2.5 - 1.4 * t) * (1.0 + 0.16 * math.sin(math.pi * ph))  # (each segment swollen, a groove between)
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            ring.append(bm.verts.new(Vector((math.cos(a) * r, y, math.sin(a) * r))))
            under = -math.sin(a)  # (the underside: purple bands)
            c = PURPLE if (under > 0.45 and ph < 0.5) else (CREAM_DK if (ph == 0.0 or under > 0.6) else CREAM)
            cols.append(c)
        rings.append(ring)
    for i in range(rows):
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((rings[i][k2], rings[i][k], rings[i + 1][k], rings[i + 1][k2]))
    cap0 = bm.verts.new(Vector((0, 0, 0)))
    cols.append(CREAM_DK)
    for k in range(sides):
        bm.faces.new((rings[0][k], rings[0][(k + 1) % sides], cap0))
    n_cord = len(cols)
    sv, scol, tip_y = authored_spike(bm)  # (the body's flat barb drawn clean: 2026-10-24; model_spike's cut was a twisted blade)
    for c in scol:
        cols.append((c[0] ** (1 / 2.2), c[1] ** (1 / 2.2), c[2] ** (1 / 2.2)))  # (linear already: undone by the ** 2.2 below)
    me = bpy.data.meshes.new("fort_tentacle")
    bm.to_mesh(me)
    bm.free()
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    for i, c in enumerate(cols):
        ca.data[i].color = (c[0] ** 2.2, c[1] ** 2.2, c[2] ** 2.2, 1.0)
    for p in me.polygons:
        p.use_smooth = all(i < n_cord for i in p.vertices)  # (the cord smooth; the barb faceted, as the body's)
    # The barb's mask (2026-10-24): UV u 1 on the barb, 0 on the cord - the game's shaders (fort_tentacle /
    # fort_stinger_wet) shade the barb as the body's resting spike (no rim lift, no glow) and only the cord wet.
    # (By vertex, not by y: the barb's base sits 0.8 m inside the cord's end.)
    uvl = me.uv_layers.new(name="mask")
    for p in me.polygons:
        for li in p.loop_indices:
            uvl.data[li].uv = (1.0 if me.loops[li].vertex_index >= n_cord else 0.0, 0.0)
    ob = bpy.data.objects.new("fort_tentacle", me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new("tentacle")
    mat.use_nodes = True
    vcn = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    vcn.layer_name = "Col"
    bs = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(vcn.outputs["Color"], bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value = 0.45
    me.materials.append(mat)
    # the chain
    ad = bpy.data.armatures.new("TentRig")
    arm = bpy.data.objects.new("TentRig", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    prev = None
    for b in range(TENT_BONES):
        eb = ad.edit_bones.new("t%02d" % b)
        eb.head = Vector((0, seg * b, 0))
        eb.tail = Vector((0, seg * (b + 1), 0))
        if prev:
            eb.parent = prev
            eb.use_connect = True
        prev = eb
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.parent = arm
    md = ob.modifiers.new("arm", 'ARMATURE')
    md.object = arm
    groups = [ob.vertex_groups.new(name="t%02d" % b) for b in range(TENT_BONES)]
    for v in me.vertices:
        f = max(0.0, min(TENT_BONES - 1e-4, v.co.y / seg - 0.5))
        b0 = int(f)
        w = f - b0
        b1 = min(b0 + 1, TENT_BONES - 1)
        groups[b0].add([v.index], 1.0 - w, 'REPLACE')
        if b1 != b0:
            groups[b1].add([v.index], w, 'ADD')
    os.makedirs(out_dir, exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o in (arm, ob))
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "fort_tentacle.glb"), use_selection=True, export_skins=True,
                              export_animations=False, export_vertex_color='ACTIVE')
    print("TENTACLE", len(me.vertices), "verts", sum(len(p.vertices) - 2 for p in me.polygons), "tris", "point at y %.2f" % tip_y)
    # the spike alone (authored_spike), its base at y SPIKE_AT, along +Y
    bm = _bm.new()
    sv, scol, tip_y = authored_spike(bm)
    me2 = bpy.data.meshes.new("fort_stinger")
    bm.to_mesh(me2)
    bm.free()
    ca = me2.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    for i, c in enumerate(scol):
        ca.data[i].color = (c[0], c[1], c[2], 1.0)
    uvl = me2.uv_layers.new(name="mask")  # (all barb: u 1, as the tentacle's)
    for lp in uvl.data:
        lp.uv = (1.0, 0.0)
    me2.materials.append(mat)
    ob2 = bpy.data.objects.new("fort_stinger", me2)
    bpy.context.scene.collection.objects.link(ob2)
    for o in bpy.context.scene.objects:
        o.select_set(o == ob2)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "fort_stinger.glb"), use_selection=True, export_vertex_color='ACTIVE')
    print("STINGER exported")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "prep"
    if cmd == "prep":
        prep()
    elif cmd == "measure":
        measure(argv[1])
    elif cmd == "build":
        build()
    elif cmd == "render":
        render(argv[1])
    elif cmd == "retex":
        # (the texture alone, rebaked onto the saved mesh's UVs from the enhanced source)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        ob = bpy.data.objects["Fort"]
        with bpy.data.libraries.load(SRC_BLEND) as (df, dt):
            dt.objects = ["MeshySrc"]
        src = dt.objects[0]
        bpy.context.scene.collection.objects.link(src)
        G3.SRC_TEX = SRC_TEX
        G3.TEX_PNG = TEX_PNG
        G3.TEX = TEX
        G3.AO_DIST = 2.0
        G3.AO_K = 0.9
        G3.warm_source = enhance_source
        mods = list(ob.modifiers)
        for m in mods:
            m.show_viewport = False
            m.show_render = False
        img = G3.bake_texture(ob, src)
        G3.vcol_from_texture(ob, img)
        for m in mods:
            m.show_viewport = True
            m.show_render = True
        ob.data.materials.clear()
        ob.data.materials.append(G3.preview_material(img))
        bpy.data.objects.remove(src)
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    elif cmd == "bake":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        bake(argv[1])
    elif cmd == "strays":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        strays(len(argv) > 1 and argv[1] == "apply")
    elif cmd == "tailsmooth":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        tail_smooth(len(argv) > 1 and argv[1] == "apply")
    elif cmd == "legsmooth":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        leg_smooth(len(argv) > 1 and argv[1] == "apply")
    elif cmd == "spiketops":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        spike_tops(len(argv) > 1 and argv[1] == "apply")
    elif cmd == "tentacle":
        tentacle(argv[1])
    elif cmd == "reanimate":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm = bpy.data.objects["FortRig"]
        for act in list(bpy.data.actions):
            if act.name.startswith("F_"):
                bpy.data.actions.remove(act)
        author_actions(arm)
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)


if __name__ == "__main__":
    main()
