"""The Laser-class BETA v3 (2026-10-17): the Developer's new Meshy Laser-class (models-inbox/laserclassv3.glb;
"we will do laser class separately, im going a bit out of lore on it"; then "destroyer then laser, do
the full job ... triangle count has to come down, also do the sequential far distance models too"):
one great dark eye in a lopsided cluster of green swellings, black-green tendril fans splayed off its
sides and back, a red veined underbelly, two thin crouched legs on clawed feet. Cut down here to a game
budget with its own texture baked down (tools/blender/grappler_v3.py's pieces), on a new armature
(body, trunk, the eye, the two tendril fans, the legs) with the Laser-class's four cycles - idle,
walk, fire, death - at v2's timings (swarm.gdshader LV_*: idle 3 s, the fire's brace 1.5 s then held,
death 1 s), its LODs, four corpses (the death's end, pieces blown off) and the far stand-in.

  blender -b --python tools/blender/laser_v3.py -- prep                 (the source: SRC_BLEND)
  blender -b --python tools/blender/laser_v3.py -- measure              (height slices, the eye)
  blender -b --python tools/blender/laser_v3.py -- build [--bake <pack>] [--far <pack>]
  blender -b --python tools/blender/laser_v3.py -- render <dir> | cycles <dir> | parts <dir> | v3render <dir> | srcrender <dir>

Frames: Godot metres (x right, y up, front -z) as V(); Blender (vatlib.G). Meshy made it lopsided on
purpose (the eye off to one side): kept as it is, not mirrored.
"""
import json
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
SRC_GLB = os.path.join(ROOT, "models-inbox", "laserclassv3.glb")
SRC_BLEND = os.path.join(ROOT, "models-inbox", "laser_v3_src.blend")
SRC_TEX = os.path.join(ROOT, "models-inbox", "laserclassv3_albedo.png")
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "laser_v3.blend")
TEX_PNG = os.path.join(ROOT, "docs", "art", "beta", "blender", "laser_v3_albedo.png")

HEIGHT = 3.7  # (the Laser-class's in the game: the lineup's, SIZE_K 1)


def V(t):
    return G(*t)


def _points(me, step=1):
    n = len(me.vertices)
    co = [0.0] * (n * 3)
    me.vertices.foreach_get("co", co)
    return [Vector((co[i * 3], co[i * 3 + 1], co[i * 3 + 2])) for i in range(0, n, step)]


def prep():
    """The GLB imported, its texture written out (SRC_TEX), scaled to HEIGHT, its feet on the ground,
    centred over them; saved as SRC_BLEND."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC_GLB)
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
    ob.name = "MeshySrc"
    for o in list(bpy.context.scene.objects):
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if ob.parent:
        par = ob.parent
        mw = ob.matrix_world.copy()
        ob.parent = None
        ob.matrix_world = mw
        bpy.data.objects.remove(par)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    for img in bpy.data.images:
        if img.size[0] > 0:
            img.filepath_raw = SRC_TEX
            img.file_format = 'PNG'
            img.save()
            print("TEXTURE out ->", SRC_TEX, tuple(img.size))
            break
    pts = _points(me)
    zmin = min(p.z for p in pts)
    zmax = max(p.z for p in pts)
    s = HEIGHT / (zmax - zmin)
    feet = [p for p in pts if p.z < zmin + 0.05 * (zmax - zmin)]
    cx = sum(p.x for p in feet) / len(feet)
    cy = sum(p.y for p in feet) / len(feet)
    for v in me.vertices:
        v.co = Vector(((v.co.x - cx) * s, (v.co.y - cy) * s, (v.co.z - zmin) * s))
    me.update()
    pts = _points(me)
    print("SOURCE %d verts %d faces; %.2f wide (x), %.2f deep, %.2f high (m)" % (
        len(me.vertices), len(me.polygons), max(p.x for p in pts) - min(p.x for p in pts),
        max(p.y for p in pts) - min(p.y for p in pts), max(p.z for p in pts)))
    bpy.ops.wm.save_as_mainfile(filepath=SRC_BLEND)
    print("SAVED", SRC_BLEND)


def measure():
    """Height slices (Godot: x, z per cluster), and where the eye's dark is."""
    import grappler_v3 as G3
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    src = bpy.data.objects["MeshySrc"]
    G3.SRC_TEX = SRC_TEX
    col = G3.source_colours(src)
    me = src.data
    P = [Vector(vatlib.to_godot(v.co)) for v in me.vertices]
    for h in [0.1, 0.4, 0.7, 1.0, 1.3, 1.6, 1.9, 2.2, 2.5, 2.8, 3.1, 3.4, 3.65]:
        sl = [p for p in P[::3] if abs(p.y - h) < 0.05]
        cells = {}
        for p in sl:
            cells.setdefault((int(math.floor(p.x / 0.15)), int(math.floor(p.z / 0.15))), []).append(p)
        seen = set()
        out = []
        for k in cells:
            if k in seen:
                continue
            st = [k]
            seen.add(k)
            c = []
            while st:
                kk = st.pop()
                c += cells[kk]
                for dx in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        nk = (kk[0] + dx, kk[1] + dz)
                        if nk in cells and nk not in seen:
                            seen.add(nk)
                            st.append(nk)
            if len(c) > 15:
                out.append("x %.2f..%.2f z %.2f..%.2f" % (min(p.x for p in c), max(p.x for p in c), min(p.z for p in c), max(p.z for p in c)))
        print("SLICE y %.2f: %s" % (h, " | ".join(out)))
    dark = [P[i] for i in range(len(P)) if 0.2126 * col[i][0] + 0.7152 * col[i][1] + 0.0722 * col[i][2] < 0.06]
    front = [p for p in dark if p.z < -0.2]
    if front:
        n = len(front)
        c = Vector((sum(p.x for p in front) / n, sum(p.y for p in front) / n, sum(p.z for p in front) / n))
        print("EYE dark-front %d verts, centre (%.2f, %.2f, %.2f), x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (
            n, c.x, c.y, c.z, min(p.x for p in front), max(p.x for p in front), min(p.y for p in front), max(p.y for p in front),
            min(p.z for p in front), max(p.z for p in front)))
    red = [P[i] for i in range(len(P)) if col[i][0] > 0.4 and col[i][1] < 0.25]
    if red:
        print("RED belly %d verts, y %.2f..%.2f, z %.2f..%.2f" % (len(red), min(p.y for p in red), max(p.y for p in red), min(p.z for p in red), max(p.z for p in red)))


# --- the build: Destroyer v3's way (tools/blender/destroyer_v3.py: the small loose shells out, the rest
# fused into one skin, cut down, unwrapped, Meshy's texture baked on, the crumbs dropped) ------------
import destroyer_v3 as D3  # noqa: E402
G3 = D3.G3

TRIS = int(os.environ.get("L3_TRIS", "3000"))
VOXEL = 0.012  # (m: finer than the tendril fans' blades are thick)
SKIN_THICK = 0.02  # (m: the Destroyer's 0.25 webbed the fans' tendrils into solid sheets at this size)
SMALL_SHELL = 0.0015  # (m2: specks)
SURF_CHITIN, SURF_SKIN, SURF_RIDGE, SURF_ROCK, SURF_PLAIN = 0, 1, 2, 3, 4
# Groups (the corpses' pieces; the LOD chain never collapses across them)
L_BODY, L_EYE, L_FAN_L, L_FAN_R, L_LEG_L, L_LEG_R, L_BELLY = 1, 2, 3, 4, 5, 6, 7

# The joints (Godot metres), off the source's height slices (measure): the feet together under it,
# the legs ~0.25 m either side, crouched, the knees forward, the hips at ~1.3 m under the body; the
# body 1.3 .. 3.7 m, deep behind the legs (z up to +1.0); the eye's dark at (0.18, 2.93, -0.37), a
# little to +x; the tendril fans off the sides and the back.
EYE = (0.18, 2.93, -0.37)
EYE_R = 0.5
BONES = {  # name: (head, tail, parent)
    "root": ((0, 0, 0), (0, 0, -0.4), None),
    "body": ((0, 1.3, 0.25), (0, 2.1, 0.3), "root"),
    "trunk": ((0, 2.1, 0.3), (0, 3.4, 0.15), "body"),
    "eye": ((EYE[0], EYE[1], 0.0), (EYE[0], EYE[1], -0.45), "trunk"),
    "fan.L": ((0.75, 2.3, 0.45), (1.55, 2.4, 0.75), "trunk"),
    "fan.R": ((-0.75, 2.3, 0.45), (-1.45, 2.4, 0.75), "trunk"),
    "fan.B": ((0.0, 2.4, 0.8), (0.0, 2.6, 1.3), "trunk"),
}
LEG = {  # per side (+1: +x): hip, knee, ankle, toe
    1: ((0.26, 1.28, 0.12), (0.33, 0.78, -0.16), (0.3, 0.14, 0.12), (0.32, 0.03, -0.3)),
    -1: ((-0.26, 1.28, 0.2), (-0.3, 0.8, -0.08), (-0.28, 0.14, 0.18), (-0.3, 0.03, -0.24)),
}
FPS = 24
WALK_STRIDE = 1.1
FIRE_T = 1.5
DEATH_T = 1.0


def _is_fan(c):
    """The tendril fans' black-green (dark, green-leaning) against the pale mint body and the red belly."""
    h, s, v = D3._hsv(c)
    return v < 0.32 and 0.2 < h < 0.55


def _is_red(c):
    return c[0] > 0.35 and c[0] > c[1] * 1.6 and c[0] > c[2] * 1.4


def classify(me):
    col = [tuple(d.color) for d in me.color_attributes["Col"].data]
    of, nb = D3.welded_adjacency(me)
    nw = len(nb)
    pos = [None] * nw
    cw = [None] * nw
    for i, v in enumerate(me.vertices):
        pos[of[i]] = Vector(vatlib.to_godot(v.co))
        cw[of[i]] = col[i]
    ec = Vector(EYE)
    out_w = []
    for j in range(nw):
        p = pos[j]
        c = cw[j]
        lum = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        if (p - ec).length < EYE_R and lum < 0.12 and p.z < -0.05:
            out_w.append("eye")
        elif p.y < 1.25 and abs(p.x) < 0.65 and not _is_red(c):
            out_w.append("legL" if p.x >= 0 else "legR")
        elif _is_fan(c) and (abs(p.x) > 1.05 or p.z > 1.0):  # (out past the body: its dark creases are the body's)
            out_w.append("fanB" if p.z > 1.0 and abs(p.x) < 0.6 else ("fanL" if p.x > 0 else "fanR"))
        elif _is_red(c) and p.y < 2.2:
            out_w.append("belly")
        else:
            out_w.append("body")
    # (a stray vertex among the other class: with its neighbours)
    for _ in range(2):
        nxt = list(out_w)
        for j in range(nw):
            if nb[j]:
                cnt = {}
                for k in nb[j]:
                    cnt[out_w[k]] = cnt.get(out_w[k], 0) + 1
                top = max(cnt.items(), key=lambda t: t[1])
                if top[0] != out_w[j] and top[1] >= 0.75 * len(nb[j]):
                    nxt[j] = top[0]
        out_w = nxt
    out = [out_w[of[i]] for i in range(len(me.vertices))]
    counts = {}
    for c in out:
        counts[c] = counts.get(c, 0) + 1
    print("CLASSES", sorted(counts.items()))
    return out, of, nb


def build_armature():
    ad = bpy.data.armatures.new("LaserRig")
    ob = bpy.data.objects.new("LaserRig", ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones

    def bone(name, h, t, parent):
        b = eb.new(name)
        b.head = V(h)
        b.tail = V(t)
        b.roll = 0.0
        b.use_connect = False
        if parent:
            b.parent = eb[parent]
        return b

    for name, (h, t, par) in BONES.items():
        bone(name, h, t, par)
    for s, sn in ((1, "L"), (-1, "R")):
        hip, knee, ank, toe = LEG[s]
        bone("thigh." + sn, hip, knee, "body")
        bone("shin." + sn, knee, ank, "thigh." + sn)
        bone("foot." + sn, ank, toe, "shin." + sn)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob


def weights(me, cls, of, nb, arm):
    """The eye rigid on its bone, a fan on its own bone (blending into the trunk at its root), a leg on
    its three bones, the belly on the body, the rest on body / trunk by height; smoothed (never across
    the eye's or a leg's edge)."""
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
    nw = len(nb)
    pos = [None] * nw
    wc = [None] * nw
    for i, v in enumerate(me.vertices):
        pos[of[i]] = v.co.copy()
        wc[of[i]] = cls[i]

    def near(p, names, sig):
        ws = {}
        for n in names:
            a, b = bones[n]
            d = D2_seg(p, a, b)
            ws[n] = 1.0 / (0.02 + (d / sig) ** 4)
        return ws

    W = []
    fixed = [False] * nw
    for j in range(nw):
        c = wc[j]
        p = pos[j]
        gy = p.z  # (Blender z: height)
        if c == "eye":
            W.append({"eye": 1.0})
            fixed[j] = True
        elif c.startswith("leg"):
            sn = c[3]
            ws = near(p, ["thigh." + sn, "shin." + sn, "foot." + sn], 0.25)
            k = D3.D2.sstep(1.15, 1.35, gy)
            if k > 0:
                ws["body"] = sum(ws.values()) * k * 2.0
            W.append(ws)
        elif c.startswith("fan"):
            fb = "fan." + c[3]
            a, b = bones[fb]
            root = max(0.0, 1.0 - (p - a).length / 0.5)
            W.append({fb: 1.0 - 0.6 * root, "trunk": 0.6 * root + 1e-3})
        elif c == "belly":
            W.append({"body": 1.0})
        else:
            k = D3.D2.sstep(1.8, 2.6, gy)
            W.append({"body": 1.0 - k + 1e-3, "trunk": k + 1e-3})
    for _ in range(3):
        W2 = []
        for j in range(nw):
            if fixed[j]:
                W2.append(W[j])
                continue
            tot = sum(W[j].values()) or 1.0
            acc = {n: w / tot * 0.5 for n, w in W[j].items()}
            ns = [k for k in nb[j] if not (wc[k] == "eye" or wc[k].startswith("leg") != wc[j].startswith("leg"))]
            for k in ns:
                tk = sum(W[k].values()) or 1.0
                for n, w in W[k].items():
                    acc[n] = acc.get(n, 0.0) + 0.5 * w / tk / len(ns)
            if not ns:
                acc = {n: w / tot for n, w in W[j].items()}
            W2.append(acc)
        W = W2
    out = []
    for i in range(len(me.vertices)):
        ws = W[of[i]]
        top = sorted(ws.items(), key=lambda t: -t[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        out.append([(n, w / tot) for n, w in top if w / tot > 0.01])
    return out


def D2_seg(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def finish_object(ob, cls, w, arm):
    me = ob.data
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    vg = {}
    parts, surfs, grps = [], [], []
    gmap = {"body": L_BODY, "eye": L_EYE, "fanL": L_FAN_L, "fanR": L_FAN_R, "fanB": L_BODY, "legL": L_LEG_L, "legR": L_LEG_R, "belly": L_BELLY}
    for i in range(len(me.vertices)):
        for name, wt in w[i]:
            if name not in vg:
                vg[name] = ob.vertex_groups.new(name=name)
            vg[name].add([i], wt, 'REPLACE')
        c = cls[i]
        parts.append(1.0 if c.startswith("leg") else 0.0)
        # (the eye SURF_PLAIN: the swarm shader's eye - glassy, and the flare when it fires (lglow))
        surfs.append(float({"eye": SURF_PLAIN, "fanL": SURF_RIDGE, "fanR": SURF_RIDGE, "fanB": SURF_RIDGE}.get(c, SURF_SKIN)))
        grps.append(gmap[c])
    me.attributes["part"].data.foreach_set("value", parts)
    me.attributes["surf"].data.foreach_set("value", surfs)
    me.attributes["grp"].data.foreach_set("value", grps)


# --- the poses (Godot frame; each bone's rest -> posed rigid transform) -------------------------------
C4 = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def to_bl(M):
    return C4 @ M @ C4


def rot(axis, ang):
    return Matrix.Rotation(ang, 4, Vector(axis).normalized())


def about(p, R):
    p = Vector(p)
    return Matrix.Translation(p) @ R @ Matrix.Translation(-p)


def euler(pitch=0.0, yaw=0.0, roll=0.0):
    """Godot frame: pitch about x (+: the front, -z, up), yaw about y, roll about z."""
    return rot((0, 1, 0), yaw) @ rot((1, 0, 0), pitch) @ rot((0, 0, 1), roll)


def F(h, t, hint):
    return vatlib.frame(Vector(h), Vector(t), Vector(hint))


class Pose:
    def __init__(self):
        self.off = Vector((0, 0, 0))
        self.pitch = self.yaw = self.roll = 0.0
        self.trunk = (0.0, 0.0, 0.0)   # pitch, yaw, roll
        self.eye = (0.0, 0.0)          # pitch (up +), yaw
        self.eye_k = 1.0               # its scale (bulging)
        self.fan = {"L": (0.0, 0.0, 0.0), "R": (0.0, 0.0, 0.0), "B": (0.0, 0.0, 0.0)}  # (spread out, lift, twist)
        self.feet = {}                 # side -> ankle target (Godot)
        self.foot_pitch = {1: 0.0, -1: 0.0}


def solve(p):
    out = {"root": Matrix.Identity(4)}
    Mb = Matrix.Translation(p.off) @ about(BONES["body"][0], euler(p.pitch, p.yaw, p.roll))
    out["body"] = Mb
    Mt = Mb @ about(BONES["trunk"][0], euler(*p.trunk))
    out["trunk"] = Mt
    eh = Vector(BONES["eye"][0]) + Vector((0, 0, -0.25))
    out["eye"] = Mt @ about(eh, euler(p.eye[0], p.eye[1], 0.0) @ Matrix.Diagonal((p.eye_k, p.eye_k, p.eye_k, 1.0)))
    for k in ("L", "R", "B"):
        h = Vector(BONES["fan." + k][0])
        sp, lift, tw = p.fan[k]
        s = 1.0 if k == "L" else (-1.0 if k == "R" else 0.0)
        if k == "B":
            R = euler(-lift, 0.0, tw) @ rot((1, 0, 0), sp)
        else:
            R = rot((0, 1, 0), -s * sp) @ rot((0, 0, 1), s * lift) @ rot((1, 0, 0), tw)
        out["fan." + k] = Mt @ about(h, R)
    for s, sn in ((1, "L"), (-1, "R")):
        hip0, knee0, ank0, toe0 = (Vector(q) for q in LEG[s])
        hip = Mb @ hip0
        ank = p.feet.get(s, ank0)
        la = (knee0 - hip0).length
        lb = (ank0 - knee0).length
        pole = (Vector((0.15 * s, 0.1, -1.0))).normalized()
        knee = vatlib.two_bone_ik(hip, ank, la, lb, pole)
        hint = Vector((1, 0, 0))
        out["thigh." + sn] = F(hip, knee, hint) @ F(hip0, knee0, hint).inverted()
        out["shin." + sn] = F(knee, ank, hint) @ F(knee0, ank0, hint).inverted()
        out["foot." + sn] = Matrix.Translation(ank) @ rot((1, 0, 0), p.foot_pitch[s]) @ Matrix.Translation(-ank0)
    return out


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def snap(t, n, seed):
    x = t * n
    i = math.floor(x)
    f = x - i

    def h(k):
        return (math.sin(k * 12.9898 + seed * 78.233) * 43758.5453) % 1.0
    a = h(i % n) * 2 - 1
    b = h((i + 1) % n) * 2 - 1
    return a + (b - a) * smooth(0.0, 0.18, f)


TAU = math.tau


def pose_idle(t):
    p = Pose()
    br = math.sin(TAU * t)
    p.off = Vector((0.012 * math.sin(TAU * t + 2.0), -0.02 + 0.02 * br, 0))
    p.pitch = 0.015 * math.sin(TAU * t + 0.5)
    p.roll = 0.02 * math.sin(TAU * t * 2 + 1.0)
    p.trunk = (0.04 * math.sin(TAU * t + 1.2), 0.07 * math.sin(TAU * t + 0.3), 0.03 * math.sin(TAU * t * 2 + 1.1))
    p.eye = (0.14 * snap(t, 5, 11.0), 0.3 * snap(t, 4, 3.0))  # (darting about)
    p.eye_k = 1.0 + 0.02 * math.sin(TAU * t * 3)
    for k, ph in (("L", 0.0), ("R", 2.1), ("B", 4.0)):
        p.fan[k] = (0.12 * math.sin(TAU * t + ph), 0.1 * math.sin(TAU * t * 2 + ph), 0.08 * math.sin(TAU * t + ph * 1.7))  # (writhing)
    return p


def stance_swing(ph, d, L, h):
    ph %= 1.0
    if ph < d:
        return -L * 0.5 + L * (ph / d), 0.0
    u = (ph - d) / (1.0 - d)
    return L * 0.5 - L * smooth(0.0, 1.0, u), h * math.sin(math.pi * u)


def pose_walk(t):
    p = Pose()
    for s in (1, -1):
        dz, lift = stance_swing(t + (0.0 if s > 0 else 0.5), 0.55, WALK_STRIDE, 0.3)
        a0 = Vector(LEG[s][2])
        p.feet[s] = Vector((a0.x, a0.y + lift, a0.z + dz))
        p.foot_pitch[s] = -1.0 * lift
    p.off = Vector((0.04 * math.sin(TAU * t), -0.1 + 0.05 * math.cos(2 * TAU * t), 0))
    p.roll = 0.07 * math.sin(TAU * t)
    p.yaw = 0.05 * math.sin(TAU * t + 0.5)
    p.pitch = -0.04 + 0.03 * math.sin(2 * TAU * t)
    p.trunk = (0.06 * math.sin(2 * TAU * t - 1.2), 0.1 * math.sin(TAU * t - 1.0), 0.05 * math.sin(TAU * t - 1.8))
    p.eye = (0.04 * math.sin(2 * TAU * t), 0.1 * snap(t, 2, 9.0))
    for k, ph in (("L", 0.0), ("R", math.pi), ("B", 1.0)):
        p.fan[k] = (-0.1 + 0.12 * math.sin(2 * TAU * t + ph), 0.1 * math.sin(2 * TAU * t + ph + 1.0), 0.06 * math.sin(TAU * t + ph))  # (trailing)
    return p


def pose_fire(t):
    """t in seconds (0 .. FIRE_T): it sinks and braces, rears back, the eye fixed up and bulging, the
    fans splayed stiff; its last frame held (the shader trembles it and flares the eye)."""
    u = t / FIRE_T
    k = smooth(0.0, 0.35, u)
    h = smooth(0.3, 1.0, u)
    qv = math.sin(TAU * u * 9.0) * h
    p = Pose()
    p.off = Vector((0, -0.15 * k, 0.04 * k))
    p.pitch = 0.14 * k + 0.01 * qv
    for s in (1, -1):
        a0 = Vector(LEG[s][2])
        st = smooth(0.0, 0.3, u - (0.0 if s > 0 else 0.08))
        p.feet[s] = Vector((a0.x + s * 0.12 * st, a0.y + 0.14 * math.sin(math.pi * st), a0.z + 0.02 * st))
        p.foot_pitch[s] = -0.4 * math.sin(math.pi * st)
    p.trunk = (0.22 * k + 0.02 * qv, 0.0, 0.0)
    p.eye = (0.4 * k + 0.012 * qv, 0.0)
    p.eye_k = 1.0 + 0.1 * k
    for kk in ("L", "R", "B"):
        p.fan[kk] = (0.4 * k + 0.03 * qv, 0.25 * k, 0.04 * math.sin(TAU * u * 11.0) * h)
    return p


def pose_death(t):
    """t in seconds (0 .. DEATH_T): a spasm, the legs buckle, it topples onto its back."""
    u = t / DEATH_T
    sp = 1.0 - smooth(0.3, 0.6, u)
    fall = smooth(0.12, 0.92, u) ** 1.3
    w = math.sin(TAU * u * 5.0)
    p = Pose()
    p.off = Vector((0.0, -1.15 * fall, 0.75 * fall))
    p.pitch = 1.35 * fall + 0.12 * sp * w
    p.roll = 0.22 * fall + 0.1 * sp * math.sin(TAU * u * 3.0)
    p.trunk = (-0.4 * fall + 0.3 * sp * math.sin(TAU * u * 4.0), 0.25 * sp * math.sin(TAU * u * 3.0), 0.2 * fall)
    for s in (1, -1):
        a0 = Vector(LEG[s][2])
        kick = sp * math.sin(TAU * u * 4.5 + s)
        p.feet[s] = Vector((a0.x + s * 0.35 * fall, a0.y + 0.25 * max(0.0, kick) + 0.1 * fall, a0.z - 0.5 * fall + 0.15 * kick))
        p.foot_pitch[s] = 0.6 * fall
    p.eye = (0.9 * smooth(0.05, 0.45, u), 0.3 * sp * math.sin(TAU * u * 7.0))
    p.eye_k = 1.0 - 0.12 * fall
    for kk, ph in (("L", 0.0), ("R", 1.7), ("B", 3.1)):
        p.fan[kk] = (0.9 * sp * math.sin(TAU * u * 6.0 + ph) - 0.3 * fall, 0.7 * sp * math.sin(TAU * u * 7.0 + ph) - 0.4 * fall, 0.3 * fall)
    return p


CYCLES = [
    # name, fn, frames, loop, extra (cycles.json), arg: (k, n) -> the fn's argument
    ("idle", pose_idle, 72, True, {}),
    ("walk", pose_walk, 24, True, {"stride": WALK_STRIDE}),
    ("fire", pose_fire, 36, False, {"len": FIRE_T}),
    ("death", pose_death, 24, False, {}),
]


def author_actions(arm):
    rig = vatlib.Rig(arm)
    first = 1
    for name, fn, n, loop, extra in CYCLES:
        act = vatlib.new_action(arm, "L_" + name)
        rig.reset()
        for k in range(n + (1 if loop else 0)):
            if loop:
                arg = (k % n) / n
            else:
                arg = (FIRE_T if name == "fire" else DEATH_T) * k / (n - 1)
            for b, M in solve(fn(arg)).items():
                rig.set(b, to_bl(M))
            rig.key(first + k)
        act["vat_first"] = first
        act["vat_frames"] = n
        act["vat_loop"] = loop
        first += n + 8
        print("ACTION", name, n)
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = first


def cycles_for_bake():
    out = []
    for name, fn, n, loop, extra in CYCLES:
        act = bpy.data.actions["L_" + name]
        out.append({"name": name, "action": act, "frames": n, "fps": FPS, "loop": loop, "first": int(act["vat_first"])})
    return out


def build(tris=TRIS):
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    for o in list(bpy.context.scene.objects):
        if o.name != "MeshySrc":
            bpy.data.objects.remove(o)
    src = bpy.data.objects["MeshySrc"]
    G3.SRC_TEX = SRC_TEX
    G3.TEX_PNG = TEX_PNG
    G3.warm_source = lambda s: None
    G3.AO_DIST = 0.12  # (m: its folds at its size)
    D3.SRC_TEX = SRC_TEX
    D3.VOXEL = VOXEL
    D3.SKIN_THICK = SKIN_THICK
    D3.SMALL_SHELL = SMALL_SHELL
    D3.MOUTH = EYE  # (protect: the eye kept the densest)
    big = D3._skin(D3._without_small_shells(src))
    vg = big.vertex_groups.new(name="keep")
    ec = Vector(V(EYE))
    for v in big.data.vertices:
        d = (v.co - ec).length / 0.6
        w = 1.0 - 0.9 * (1.0 - G3.sstep(0.7, 1.2, d))
        if v.co.z < 1.3:  # (Blender z: the thin legs kept round)
            w = min(w, 0.4)
        vg.add([v.index], w, 'REPLACE')
    me = G3.decimate(big, tris)
    bpy.data.objects.remove(big)
    D3.CRUMB_FACES = 8
    D3._drop_crumbs(me)
    col = D3.source_vcols(me, src)
    vc = [0.0] * len(me.vertices)
    me, col, vc, vuv = G3.unwrap_split(me, col, vc)
    me.name = "Laser"
    for p in me.polygons:
        p.use_smooth = True
    arm = build_armature()
    ob = D3.make_object(me, col, vc)
    ob.name = "Laser"
    img = G3.bake_texture(ob, src)
    G3.vcol_from_texture(ob, img)
    cls, of, nb = classify(me)
    w = weights(me, cls, of, nb, arm)
    finish_object(ob, cls, w, arm)
    ob.data.materials.clear()
    ob.data.materials.append(G3.preview_material(img))
    bpy.data.objects.remove(src)
    bpy.data.orphans_purge(do_recursive=True)
    print("MESH verts %d tris %d" % (len(me.vertices), sum(len(p.vertices) - 2 for p in me.polygons)))
    author_actions(arm)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND)


def find():
    return bpy.data.objects["LaserRig"], bpy.data.objects["Laser"]


LODS = [(900, 40.0), (350, 90.0), (160, 170.0)]
FAR_TRIS = 60


def lod_class(grp):
    return grp if grp in (L_EYE, L_FAN_L, L_FAN_R, L_LEG_L, L_LEG_R) else 0


# The corpses (BetaMeshes.laser_dead(v): laser_dead1..4): the death's last pose, pieces blown off.
CORPSES = [("dead1", (L_FAN_L,)), ("dead2", (L_EYE,)), ("dead3", (L_FAN_R, L_LEG_L)), ("dead4", (L_FAN_L, L_FAN_R))]
GORE = (0.32, 0.03, 0.03)


def corpses(pack_dir, lod=None):
    """Static meshes (mesh.json "static", with custom0: textured) of the death's end, each without
    some pieces (their stumps' rim vertices painted gore)."""
    arm, ob = find()
    act = bpy.data.actions["L_death"]
    vatlib.use_action(arm, act)
    bpy.context.scene.frame_set(int(act["vat_first"]) + int(act["vat_frames"]) - 1)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    em = ev.to_mesh()
    P = [Vector(vatlib.to_godot(v.co)) for v in em.vertices]
    em.calc_loop_triangles()
    tris = [tuple(t.vertices) for t in em.loop_triangles]
    if lod:
        # (on the first LOD's triangles - the same vertices: a field of dead at ~900 triangles each)
        tris = [tuple(lod[i:i + 3]) for i in range(0, len(lod), 3)]
    ev.to_mesh_clear()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    col = [tuple(d.color) for d in me.color_attributes["Col"].data]
    part = [d.value for d in me.attributes["part"].data]
    surf = [d.value for d in me.attributes["surf"].data]
    c0 = G3.custom0(ob)
    for name, lose in CORPSES:
        keep = [t for t in tris if not any(grp[i] in lose for i in t)]
        cut = set(i for t in tris if any(grp[i] in lose for i in t) for i in t if grp[i] not in lose)
        used = sorted(set(i for t in keep for i in t))
        idx = {i: k for k, i in enumerate(used)}
        cm = {"p": [P[i] for i in used], "f": [(idx[a], idx[b], idx[c]) for a, b, c in keep]}
        cols = []
        cc0 = []
        for i in used:
            c = GORE if i in cut else col[i]
            cols.extend([round(c[0], 4), round(c[1], 4), round(c[2], 4), 0.2 if i in cut else round(col[i][3], 4)])
            cc0.extend([c0[i * 4], c0[i * 4 + 1], 0.0, 1.0 if i in cut else c0[i * 4 + 3]])
        key = lambda q: (round(q.x * 1000), round(q.y * 1000), round(q.z * 1000))
        acc = {}
        for a, b, c in cm["f"]:
            n = (cm["p"][b] - cm["p"][a]).cross(cm["p"][c] - cm["p"][a])
            for k in (a, b, c):
                acc[key(cm["p"][k])] = acc.get(key(cm["p"][k]), Vector((0, 0, 0))) + n
        nrm = [acc.get(key(q), Vector((0, 1, 0))) for q in cm["p"]]
        nrm = [q.normalized() if q.length > 1e-12 else Vector((0, 1, 0)) for q in nrm]
        data = {"vertex_count": len(used), "static": True,
                "verts": [round(x, 5) for q in cm["p"] for x in q], "normals": [round(x, 4) for q in nrm for x in q],
                "colors": cols, "uv": [x for i in used for x in (part[i], surf[i])], "groups": [0] * len(used),
                "tris": [k for a, b, c in cm["f"] for k in (a, c, b)], "custom0": cc0}
        d = os.path.join(pack_dir, "corpse_" + name)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "mesh.json"), "w") as fh:
            json.dump(data, fh)
        print("CORPSE %s: %d tris" % (name, len(keep)))


def bake(pack_dir):
    arm, ob = find()
    D3.LOD_VOXEL = 0.1  # (m: the far LODs' tunnel-closing pass at its size; destroyer_v3.lod_lists)
    lists = D3.lod_lists(ob, LODS, lod_class)
    for (t, d), idx in zip(LODS, lists):
        print("LOD %d tris (asked %d) at %.0f m" % (len(idx) // 3, t, d))
    info = vatlib.bake_vat(arm, ob, cycles_for_bake(), pack_dir, {"eyes": [list(EYE)], "death_t": DEATH_T},
                           mesh_extra={"custom0": G3.custom0(ob), "lod_lists": lists})
    # (each cycle's own extras - the walk's stride, the fire's length - as v2's pack had them)
    path = os.path.join(pack_dir, "cycles.json")
    info = json.load(open(path))
    for cy in info["cycles"]:
        for name, fn, n, loop, extra in CYCLES:
            if name == cy["name"]:
                cy.update(extra)
    json.dump(info, open(path, "w"), indent=1)
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)
    corpses(pack_dir, lists[0])


def far(pack_dir):
    arm, ob = find()
    G3.FAR_TRIS = FAR_TRIS
    G3.SURF_HUMAN = SURF_SKIN
    G3._decimated_voxel = 0.08
    orig = G3._decimated
    G3._decimated = lambda o, t, voxel=0.0, push=False: orig(o, t, voxel=0.08 if voxel else 0.0, push=push)
    G3.far_pack(ob, pack_dir)
    G3._decimated = orig


def render_views(out_dir, cycles=False):
    """The model from four sides in its idle, a TSF pilot (1.7 m) post beside it; with cycles, eight
    frames of each cycle from the three-quarter front."""
    arm, ob = find()
    cam = vatlib.setup_render((900, 800))
    os.makedirs(out_dir, exist_ok=True)
    idle = bpy.data.actions["L_idle"]
    vatlib.use_action(arm, idle)
    bpy.context.scene.frame_set(int(idle["vat_first"]))
    tgt = G(0, 1.9, 0.2)
    if not cycles:
        for name, eye in (("front", G(0, 2.2, -11)), ("left", G(11, 2.2, 0.2)), ("back", G(0, 2.6, 11)), ("tq", G(-7, 3.6, -8))):
            vatlib.look_at(cam, eye, tgt, 40)
            vatlib.render_still(os.path.join(out_dir, name + ".png"))
        return
    for name, fn, n, loop, extra in CYCLES:
        act = bpy.data.actions["L_" + name]
        vatlib.use_action(arm, act)
        vatlib.look_at(cam, G(-6, 2.8, -8), tgt, 40)
        for k in range(0, n, max(1, n // 8)):
            bpy.context.scene.frame_set(int(act["vat_first"]) + k)
            vatlib.render_still(os.path.join(out_dir, "%s_%03d.png" % (name, k)))


def render_parts(out_dir):
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    pal = {L_BODY: (0.7, 0.85, 0.7), L_EYE: (0.05, 0.05, 0.05), L_FAN_L: (0.9, 0.2, 0.2), L_FAN_R: (0.2, 0.3, 0.95),
           L_LEG_L: (0.95, 0.6, 0.1), L_LEG_R: (0.6, 0.2, 0.9), L_BELLY: (0.95, 0.3, 0.5)}
    ca = me.color_attributes["Col"]
    for i, g in enumerate(grp):
        c = pal.get(g, (1, 1, 1))
        ca.data[i].color = (c[0], c[1], c[2], 1.0)
    ob.data.materials.clear()
    ob.data.materials.append(vatlib.vertex_colour_material())
    cam = vatlib.setup_render((900, 800))
    os.makedirs(out_dir, exist_ok=True)
    tgt = G(0, 1.9, 0.2)
    for name, eye in (("front", G(0, 2.2, -11)), ("left", G(11, 2.2, 0.2)), ("back", G(0, 2.6, 11)), ("tq", G(-7, 3.6, -8))):
        vatlib.look_at(cam, eye, tgt, 40)
        vatlib.render_still(os.path.join(out_dir, "parts_" + name + ".png"))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "build"
    if cmd == "prep":
        prep()
    elif cmd == "measure":
        measure()
    elif cmd == "build":
        build()
        if "--bake" in argv:
            bake(argv[argv.index("--bake") + 1])
        if "--far" in argv:
            far(argv[argv.index("--far") + 1])
    elif cmd == "srcrender":
        bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
        D3.same_views_at = None
        _src_views(argv[1])
    else:
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        if cmd == "bake":
            bake(argv[1])
        elif cmd == "far":
            far(argv[1])
        elif cmd == "render":
            render_views(argv[1])
        elif cmd == "cycles":
            render_views(argv[1], True)
        elif cmd == "parts":
            render_parts(argv[1])


def _src_views(out_dir):
    """The Meshy source from the same four sides as render (the appraisal's pairs)."""
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image:
                    n.image.alpha_mode = 'NONE'
    cam = vatlib.setup_render((900, 800))
    os.makedirs(out_dir, exist_ok=True)
    tgt = G(0, 1.9, 0.2)
    for name, eye in (("front", G(0, 2.2, -11)), ("left", G(11, 2.2, 0.2)), ("back", G(0, 2.6, 11)), ("tq", G(-7, 3.6, -8))):
        vatlib.look_at(cam, eye, tgt, 40)
        vatlib.render_still(os.path.join(out_dir, name + ".png"))


if __name__ == "__main__":
    main()
