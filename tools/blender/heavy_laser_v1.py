"""The Heavy Laser-class BETA (重光線級; the Developer 2026-10-18: their concept, art-inbox/heavy-laser/, through Meshy:
models-inbox/heavy-laser.glb). The lore (Muv-Luv wiki, BETA/Strains): 21 m tall excluding its cooling wings, 15 m
long, 11 m wide; one giant eye, its laser good past 100 km against anything under ~500 m up, needing time to reach
full output; 120 mm for a quick kill. The Developer: it stands still (no walk), "a cool charging up animation like
undulating body or straining, pose tensing and stiffening", a 45 s cooldown, ultra long ranged.

Its body a cluster of glowing green sacs on two human legs, the great black eye on top in a ring of red flesh, red
tendrils (the cooling wings) streaming off its head and sides, a scaled tail curling down behind. Cut down here
(laser_v3 / destroyer_v3's way: small shells out, the rest one skin, decimated, unwrapped, Meshy's texture baked
on), on its own armature (body, sac cluster, head, eye, the eyelid, the wing fans, the tail, the legs), with its
cycles - idle (breathing, the sacs swelling in turn, the wings stirring, the eye roving), charge (CHARGE_T: it
plants and stiffens, the sacs heaving, the wings flaring out and quivering, the eye opening wide and bulging),
fire (FIRE_T: locked rigid, straining, shuddering), vent (VENT_T: it sags, the wings drooping to shed the heat,
the eye narrowing) and death; its LODs and far stand-in. The sacs' heaving is a Displace on the sac group (its
noise's coords keyed through each cycle: vatlib bakes the evaluated mesh, modifiers and all).

  blender -b --python tools/blender/heavy_laser_v1.py -- prep | measure
  blender -b --python tools/blender/heavy_laser_v1.py -- build [--bake <pack>] [--far <pack>]
  blender -b --python tools/blender/heavy_laser_v1.py -- render <dir> | cycles <dir> | parts <dir> | clip <dir>
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G  # noqa: E402
import laser_v3 as L3  # noqa: E402

ROOT = L3.ROOT
SRC_GLB = os.path.join(ROOT, "models-inbox", "heavy-laser.glb")
SRC_BLEND = os.path.join(ROOT, "models-inbox", "heavy_laser_src.blend")
SRC_TEX = os.path.join(ROOT, "models-inbox", "heavy-laser_albedo.png")
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "heavy_laser_v1.blend")
TEX_PNG = os.path.join(ROOT, "docs", "art", "beta", "blender", "heavy_laser_v1_albedo.png")

HEIGHT = 21.0  # (m: the lore's, the eye's top; the wings reach a little past it)


def prep():
    L3.SRC_GLB = SRC_GLB
    L3.SRC_BLEND = SRC_BLEND
    L3.SRC_TEX = SRC_TEX
    L3.HEIGHT = HEIGHT
    L3.prep()


def measure():
    """Height slices (Godot: x, z per cluster), the eye's dark, the red tendrils, the tail."""
    import grappler_v3 as G3
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    src = bpy.data.objects["MeshySrc"]
    G3.SRC_TEX = SRC_TEX
    col = G3.source_colours(src)
    me = src.data
    P = [Vector(vatlib.to_godot(v.co)) for v in me.vertices]
    for h in [0.5, 2, 4, 6, 7, 8, 9, 10, 12, 14, 16, 17, 18, 19, 20, 20.8]:
        sl = [p for p in P[::2] if abs(p.y - h) < 0.25]
        cells = {}
        for p in sl:
            cells.setdefault((int(math.floor(p.x / 0.8)), int(math.floor(p.z / 0.8))), []).append(p)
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
                out.append("x %.1f..%.1f z %.1f..%.1f" % (min(p.x for p in c), max(p.x for p in c), min(p.z for p in c), max(p.z for p in c)))
        print("SLICE y %.1f: %s" % (h, " | ".join(out)))
    lum = [0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] for c in col]
    dark = [P[i] for i in range(len(P)) if lum[i] < 0.05 and P[i].y > 12.0]
    if dark:
        n = len(dark)
        c = sum(dark, Vector()) / n
        print("EYE dark %d verts centre (%.2f, %.2f, %.2f) x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f" % (n, c.x, c.y, c.z,
            min(p.x for p in dark), max(p.x for p in dark), min(p.y for p in dark), max(p.y for p in dark), min(p.z for p in dark), max(p.z for p in dark)))
    green = [P[i] for i in range(len(P)) if col[i][1] > col[i][0] * 1.25 and col[i][1] > 0.35]
    print("GREEN %d verts y %.1f..%.1f" % (len(green), min(p.y for p in green), max(p.y for p in green)))
    red = [P[i] for i in range(len(P)) if col[i][0] > col[i][1] * 1.3 and col[i][0] > 0.3]
    print("RED %d verts y %.1f..%.1f z %.1f..%.1f" % (len(red), min(p.y for p in red), max(p.y for p in red), min(p.z for p in red), max(p.z for p in red)))
    back = [p for p in P if p.z > 3.0]
    if back:
        print("BACK (tail?) %d verts x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f" % (len(back), min(p.x for p in back), max(p.x for p in back),
            min(p.y for p in back), max(p.y for p in back), min(p.z for p in back), max(p.z for p in back)))


# --- the build (laser_v3 / destroyer_v3's way, at its size) ----------------------------------------------
D3 = L3.D3
G3 = L3.G3

TRIS = int(os.environ.get("HL_TRIS", "7000"))  # (one of these on a field, not a herd: it can afford the shape)
VOXEL = 0.07  # (m: the Laser-class's 0.012 at 5.7x the size)
SKIN_THICK = 0.11
SMALL_SHELL = 0.05  # (m2)
SURF_SKIN, SURF_RIDGE, SURF_PLAIN = L3.SURF_SKIN, L3.SURF_RIDGE, L3.SURF_PLAIN
H_BODY, H_EYE, H_WING_L, H_WING_R, H_LEG_L, H_LEG_R, H_TAIL, H_WING_B = 1, 2, 3, 4, 5, 6, 7, 8

# The joints (Godot metres, front -z), off measure: the legs ~1 m either side of the middle, the thighs' tops at
# ~7 m; the sac cluster 7 .. 17 m, x +-6.5, z -6 .. +7; the eye high on the front to its left (-x), its pupil's
# dark at (-1.5, 19.6, -3.9); the tail off the back, sweeping out to +x, its tip ~(9.5, 16, 13.5).
EYE = (-1.4, 18.9, -3.0)
EYE_R = 2.9
BODY_C = (0.0, 12.3, 1.0)
BODY_R = (6.8, 6.2, 7.2)  # (the sac cluster's ellipsoid: outside it, red strands are the wings)
TAIL = [(0.8, 15.5, 4.0), (3.0, 17.2, 7.5), (5.8, 17.8, 10.5), (8.6, 16.9, 12.8), (9.8, 15.2, 13.9)]
BONES = {  # name: (head, tail, parent)
    "root": ((0, 0, 0), (0, 0, -2.0), None),
    "body": ((0, 7.0, 0.8), (0, 12.0, 1.0), "root"),
    "trunk": ((0, 12.0, 1.0), (0, 17.0, 0.0), "body"),
    "head": ((-0.6, 16.5, -0.5), (-1.0, 20.5, -2.0), "trunk"),
    "eye": ((EYE[0], EYE[1], EYE[2] + 1.0), (EYE[0], EYE[1], EYE[2] - 2.5), "head"),
    "wing.L": ((3.5, 17.0, 0.5), (8.5, 17.5, 2.0), "head"),
    "wing.R": ((-4.0, 17.0, 0.0), (-9.0, 17.5, 1.5), "head"),
    "wing.B": ((0.0, 18.0, 2.5), (0.0, 18.5, 7.0), "head"),
}
LEG = {  # per side (+1: +x): hip, knee, ankle, toe
    1: ((1.1, 7.0, 0.8), (1.0, 3.6, 1.5), (1.2, 0.6, 0.5), (1.35, 0.1, -0.9)),
    -1: ((-0.9, 7.0, 0.8), (-0.75, 3.6, 1.1), (-1.2, 0.6, 0.1), (-1.4, 0.1, -1.1)),
}
FPS = 24
IDLE_T = 4.0
CHARGE_T = 4.0  # (the laser coming to full output: "requiring some time")
FIRE_T = 3.0
VENT_T = 3.0
DEATH_T = 3.0


def _red(c):
    return c[0] > c[1] * 1.18 and c[0] > 0.18


def _in_body(p):
    q = Vector(((p.x - BODY_C[0]) / BODY_R[0], (p.y - BODY_C[1]) / BODY_R[1], (p.z - BODY_C[2]) / BODY_R[2]))
    return q.length


def _tail_d(p):
    best = 1e9
    bt = 0.0
    for i in range(len(TAIL) - 1):
        a, b = Vector(TAIL[i]), Vector(TAIL[i + 1])
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        d = (a + ab * t - p).length
        if d < best:
            best = d
            bt = (i + t) / (len(TAIL) - 1)
    return best, bt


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
        td, tt = _tail_d(p)
        if (p - ec).length < EYE_R and p.z < EYE[2] + 1.2:
            out_w.append("eye")
        elif (p - ec).length < EYE_R * 1.75:
            out_w.append("head")  # (the eye's ring of red flesh and the brow: the head's, never a wing's)
        elif p.y < 7.0 and abs(p.x) < 3.0:
            out_w.append("legL" if p.x >= 0.1 else "legR")
        elif (td < 5.5 - 3.6 * tt and p.z > 2.5) or (p.z > 7.0 and p.y > 11.0 and p.x > -2.5):  # (thick at its root, ~5 m, tapering; anything that far back)
            out_w.append("tail")
        elif _in_body(p) > 1.0 and _red(c) and p.y > 8.0:
            out_w.append("wingB" if p.z > 4.0 else ("wingL" if p.x > 0 else "wingR"))
        elif _in_body(p) > 1.05 and p.y > 8.0:
            out_w.append("wingB" if p.z > 4.0 else ("wingL" if p.x > 0 else "wingR"))  # (the wings' green tips)
        else:
            out_w.append("body")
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
    ad = bpy.data.armatures.new("HLRig")
    ob = bpy.data.objects.new("HLRig", ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones

    def bone(name, h, t, parent):
        b = eb.new(name)
        b.head = G(*h)
        b.tail = G(*t)
        b.roll = 0.0
        b.use_connect = False
        if parent:
            b.parent = eb[parent]
        return b

    for name, (h, t, par) in BONES.items():
        bone(name, h, t, par)
    prev = "trunk"
    for i in range(len(TAIL) - 1):
        bone("tail%d" % i, TAIL[i], TAIL[i + 1], prev)
        prev = "tail%d" % i
    for s, sn in ((1, "L"), (-1, "R")):
        hip, knee, ank, toe = LEG[s]
        bone("thigh." + sn, hip, knee, "body")
        bone("shin." + sn, knee, ank, "thigh." + sn)
        bone("foot." + sn, ank, toe, "shin." + sn)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob


def weights(me, cls, of, nb, arm):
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
            d = L3.D2_seg(p, a, b)
            ws[n] = 1.0 / (0.02 + (d / sig) ** 4)
        return ws

    tails = ["tail%d" % i for i in range(len(TAIL) - 1)]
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
            ws = near(p, ["thigh." + sn, "shin." + sn, "foot." + sn], 1.4)
            k = D3.D2.sstep(6.2, 7.6, gy)
            if k > 0:
                ws["body"] = sum(ws.values()) * k * 2.0
            W.append(ws)
        elif c == "tail":
            ws = near(p, tails, 2.0)
            W.append(ws)
        elif c.startswith("wing"):
            fb = "wing." + c[4]
            a, b = bones[fb]
            root = max(0.0, 1.0 - (p - a).length / 3.0)
            W.append({fb: 1.0 - 0.6 * root, "head": 0.6 * root + 1e-3})
        elif c == "head":
            W.append({"head": 1.0})
        else:
            k = D3.D2.sstep(10.5, 14.0, gy)
            kh = D3.D2.sstep(15.5, 17.5, gy)
            W.append({"body": 1.0 - k + 1e-3, "trunk": k * (1.0 - kh) + 1e-3, "head": kh + 1e-3})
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


def finish_object(ob, cls, w, arm):
    me = ob.data
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    vg = {}
    parts, surfs, grps = [], [], []
    gmap = {"head": H_BODY, "body": H_BODY, "eye": H_EYE, "wingL": H_WING_L, "wingR": H_WING_R, "wingB": H_WING_B, "legL": H_LEG_L, "legR": H_LEG_R, "tail": H_TAIL}
    sacs = ob.vertex_groups.new(name="sacs")
    for i in range(len(me.vertices)):
        for name, wt in w[i]:
            if name not in vg:
                vg[name] = ob.vertex_groups.new(name=name)
            vg[name].add([i], wt, 'REPLACE')
        c = cls[i]
        if c == "body":
            z = me.vertices[i].co.z
            sacs.add([i], D3.D2.sstep(6.5, 8.5, z) * (1.0 - D3.D2.sstep(16.0, 18.0, z)), 'REPLACE')
        parts.append(1.0 if c.startswith("leg") else 0.0)
        surfs.append(float({"eye": SURF_PLAIN, "wingL": SURF_RIDGE, "wingR": SURF_RIDGE, "wingB": SURF_RIDGE}.get(c, SURF_SKIN)))
        grps.append(gmap[c])
    me.attributes["part"].data.foreach_set("value", parts)
    me.attributes["surf"].data.foreach_set("value", surfs)
    me.attributes["grp"].data.foreach_set("value", grps)
    # The sacs' heaving: a Displace after the Armature, its noise's coords on an Empty keyed through each
    # cycle (heave_at: the cycle's swell, how fast it rolls), its strength keyed with it.
    tex = bpy.data.textures.new("heave", 'CLOUDS')
    tex.noise_scale = 2.8
    tex.noise_depth = 1
    em = bpy.data.objects.new("HeaveCoords", None)
    bpy.context.scene.collection.objects.link(em)
    dm = ob.modifiers.new("Heave", 'DISPLACE')
    dm.texture = tex
    dm.texture_coords = 'OBJECT'
    dm.texture_coords_object = em
    dm.vertex_group = "sacs"
    dm.mid_level = 0.5
    dm.strength = 0.0


# --- the poses (Godot frame; each bone's rest -> posed rigid transform) ------------------------------------
rot, about, euler, F, smooth, snap, TAU = L3.rot, L3.about, L3.euler, L3.F, L3.smooth, L3.snap, L3.TAU


class Pose:
    def __init__(self):
        self.off = Vector((0, 0, 0))
        self.pitch = self.yaw = self.roll = 0.0
        self.trunk = (0.0, 0.0, 0.0)
        self.head = (0.0, 0.0, 0.0)
        self.eye = (0.0, 0.0)
        self.eye_k = 1.0
        self.wing = {"L": (0.0, 0.0, 0.0), "R": (0.0, 0.0, 0.0), "B": (0.0, 0.0, 0.0)}  # (spread out, lift, twist)
        self.tail = (0.0, 0.0)  # (curl down +, sweep)
        self.feet = {}
        self.foot_pitch = {1: 0.0, -1: 0.0}
        self.heave = (0.0, 0.0, 0.0)  # (strength m, phase - its noise's coords along a loop)


def solve(p):
    out = {"root": Matrix.Identity(4)}
    Mb = Matrix.Translation(p.off) @ about(BONES["body"][0], euler(p.pitch, p.yaw, p.roll))
    out["body"] = Mb
    Mt = Mb @ about(BONES["trunk"][0], euler(*p.trunk))
    out["trunk"] = Mt
    Mh = Mt @ about(BONES["head"][0], euler(*p.head))
    out["head"] = Mh
    eh = Vector(EYE)
    out["eye"] = Mh @ about(eh, euler(p.eye[0], p.eye[1], 0.0) @ Matrix.Diagonal((p.eye_k, p.eye_k, p.eye_k, 1.0)))
    for k in ("L", "R", "B"):
        h = Vector(BONES["wing." + k][0])
        sp, lift, tw = p.wing[k]
        s = 1.0 if k == "L" else (-1.0 if k == "R" else 0.0)
        if k == "B":
            R = euler(-lift, 0.0, tw) @ rot((1, 0, 0), sp)
        else:
            R = rot((0, 1, 0), -s * sp) @ rot((0, 0, 1), s * lift) @ rot((1, 0, 0), tw)
        out["wing." + k] = Mh @ about(h, R)
    Mp = Mt
    for i in range(len(TAIL) - 1):
        k = (i + 1) / (len(TAIL) - 1)
        R = rot((1, 0, 0), p.tail[0] * (0.4 + 0.6 * k)) @ rot((0, 1, 0), p.tail[1] * (0.5 + 0.5 * k))
        Mp = Mp @ about(TAIL[i], R)
        out["tail%d" % i] = Mp
    for s, sn in ((1, "L"), (-1, "R")):
        hip0, knee0, ank0, toe0 = (Vector(q) for q in LEG[s])
        hip = Mb @ hip0
        ank = p.feet.get(s, ank0)
        la = (knee0 - hip0).length
        lb = (ank0 - knee0).length
        mid = (hip0 + ank0) * 0.5
        pole = (knee0 - mid).normalized() if (knee0 - mid).length > 1e-3 else Vector((0, 0, -1))  # (its legs' own bend: the rest pose unchanged)
        knee = vatlib.two_bone_ik(hip, ank, la, lb, pole)
        hint = Vector((1, 0, 0))
        out["thigh." + sn] = F(hip, knee, hint) @ F(hip0, knee0, hint).inverted()
        out["shin." + sn] = F(knee, ank, hint) @ F(knee0, ank0, hint).inverted()
        out["foot." + sn] = Matrix.Translation(ank) @ rot((1, 0, 0), p.foot_pitch[s]) @ Matrix.Translation(-ank0)
    return out


def pose_idle(u):
    """u 0..1 a loop (IDLE_T): breathing, the sacs swelling in turn, the wings stirring, the eye roving."""
    p = Pose()
    br = math.sin(TAU * u)
    p.off = Vector((0.0, -0.35 + 0.35 * br, 0.0))
    p.pitch = 0.012 * math.sin(TAU * u + 0.5)
    p.roll = 0.01 * math.sin(TAU * u * 2 + 1.0)
    p.trunk = (0.02 * math.sin(TAU * u + 1.2), 0.03 * math.sin(TAU * u + 0.3), 0.015 * math.sin(TAU * u * 2 + 1.1))
    p.head = (0.03 * math.sin(TAU * u + 2.0), 0.05 * math.sin(TAU * u + 0.7), 0.0)
    p.eye = (0.08 * snap(u, 4, 11.0), 0.18 * snap(u, 3, 3.0))
    p.eye_k = 1.0 + 0.015 * math.sin(TAU * u * 3)
    for k, ph in (("L", 0.0), ("R", 2.1), ("B", 4.0)):
        p.wing[k] = (0.06 * math.sin(TAU * u + ph), 0.05 * math.sin(TAU * u * 2 + ph), 0.04 * math.sin(TAU * u + ph * 1.7))
    p.tail = (0.04 * math.sin(TAU * u + 0.8), 0.05 * math.sin(TAU * u + 2.2))
    p.heave = (0.22, u, 1.0)
    return p


def _strain(t, a, b):
    """a tremble growing a .. b (0..1 how hard), a fast shudder."""
    return math.sin(t * 61.0) * 0.6 + math.sin(t * 37.0 + 1.3) * 0.4


def pose_charge(t):
    """t s (0 .. CHARGE_T): it plants itself - sinks, the legs set wider, locking stiff; the sacs heave harder and
    faster as the charge builds; the wings flare out and up, quivering; the tail curls up tight; it rears back a
    little, the head lifting, the eye opening wide and bulging, fixed; at the end straining, shuddering."""
    u = t / CHARGE_T
    plant = smooth(0.0, 0.25, u)
    build = smooth(0.1, 0.95, u)
    strain = smooth(0.55, 1.0, u)
    sh = _strain(t, 0, 1) * strain
    p = Pose()
    rise = smooth(0.35, 0.8, u)
    p.off = Vector((0.15 * sh, -1.2 * plant * (1.0 - rise) + 0.5 * rise + 0.12 * sh, 0.3 * plant))  # (a crouch, then up stiff)
    p.pitch = 0.12 * build + 0.012 * sh
    p.roll = 0.01 * sh
    for s in (1, -1):
        a0 = Vector(LEG[s][2])
        st = smooth(0.0, 0.2, u - (0.0 if s > 0 else 0.06))
        p.feet[s] = Vector((a0.x + s * 0.7 * st, a0.y + 1.0 * math.sin(math.pi * st), a0.z - 0.2 * st))
        p.foot_pitch[s] = -0.3 * math.sin(math.pi * st)
    p.trunk = (0.1 * build + 0.015 * sh, 0.0, 0.0)
    p.head = (0.18 * build + 0.02 * sh, 0.0, 0.0)
    p.eye = (0.15 * build, 0.0)
    p.eye_k = 1.0 + 0.22 * build + 0.02 * sh
    q = 0.05 * math.sin(t * 43.0) * build
    for k, ph in (("L", 0.0), ("R", 1.3), ("B", 2.6)):
        p.wing[k] = (0.8 * build + q * math.sin(ph + t * 7.0), 0.7 * build + q, 0.1 * math.sin(t * 29.0 + ph) * build)
    p.tail = (-0.5 * build + 0.03 * sh, 0.0)
    # (the heave: its phase speeding up, its swell growing)
    p.heave = (0.3 + 0.6 * build, t / CHARGE_T * (1.0 + 3.0 * build), 1.0)
    return p


def pose_fire(t):
    """t s (0 .. FIRE_T): locked rigid at full stretch, every part straining, shuddering hard; the sacs pulsing
    quick and tight; the wings rigid, buzzing."""
    u = t / FIRE_T
    end = pose_charge(CHARGE_T)
    sh = _strain(t + CHARGE_T, 0, 1) * (1.0 - 0.3 * smooth(0.85, 1.0, u))
    p = Pose()
    p.off = end.off + Vector((0.18 * sh, 0.15 * sh, 0.0))
    p.pitch = end.pitch + 0.02 * sh
    p.roll = 0.015 * sh
    p.feet = end.feet
    p.foot_pitch = end.foot_pitch
    p.trunk = (end.trunk[0] + 0.012 * sh, 0.0, 0.006 * sh)
    p.head = (end.head[0] + 0.015 * sh, 0.0, 0.0)
    p.eye = end.eye
    p.eye_k = end.eye_k + 0.02 * sh
    for k, ph in (("L", 0.0), ("R", 1.3), ("B", 2.6)):
        b = end.wing[k]
        p.wing[k] = (b[0] + 0.03 * math.sin(t * 71.0 + ph), b[1] + 0.03 * math.sin(t * 53.0 + ph), 0.05 * math.sin(t * 67.0 + ph))
    p.tail = (end.tail[0] + 0.02 * sh, 0.0)
    p.heave = (0.8 + 0.25 * math.sin(t * 18.0), 4.0 + t * 1.6, 1.0)
    return p


def pose_vent(t):
    """t s (0 .. VENT_T): spent - it sags, the sacs slackening, the wings drooping to shed the heat, the eye
    narrowing, the tail dropping; then gathering itself back to the idle's first pose."""
    u = t / VENT_T
    a = pose_fire(FIRE_T)
    z = pose_idle(0.0)
    sag = math.sin(math.pi * smooth(0.0, 1.0, u)) * (1.0 - smooth(0.7, 1.0, u)) + 0.0
    back = smooth(0.0, 1.0, u)
    p = Pose()
    p.off = a.off.lerp(z.off, back) + Vector((0, -0.9 * sag, 0.2 * sag))
    p.pitch = a.pitch + (z.pitch - a.pitch) * back - 0.08 * sag
    for s in (1, -1):
        p.feet[s] = a.feet[s].lerp(Vector(LEG[s][2]), smooth(0.4, 0.9, u))
        p.foot_pitch[s] = 0.0
    p.trunk = (a.trunk[0] * (1 - back) - 0.08 * sag, 0.0, 0.0)
    p.head = (a.head[0] * (1 - back) - 0.12 * sag, 0.0, 0.0)
    p.eye = (a.eye[0] * (1 - back), 0.0)
    p.eye_k = a.eye_k + (z.eye_k - a.eye_k) * back - 0.08 * sag
    for k in ("L", "R", "B"):
        b = a.wing[k]
        e = z.wing[k]
        p.wing[k] = (b[0] + (e[0] - b[0]) * back - 0.15 * sag, b[1] + (e[1] - b[1]) * back - 0.4 * sag, 0.0)
    p.tail = (a.tail[0] * (1 - back) + 0.3 * sag, 0.0)
    p.heave = (0.8 * (1 - back) + 0.22 * back - 0.2 * sag, 6.0 + t * 0.4, 1.0)
    return p


def pose_death(t):
    """t s (0 .. DEATH_T): a convulsion, the legs buckle, it slumps forward and over onto the sacs, the eye
    sagging, the wings flopping."""
    u = t / DEATH_T
    sp = 1.0 - smooth(0.25, 0.55, u)
    fall = smooth(0.15, 0.9, u) ** 1.4
    w = math.sin(TAU * u * 4.0)
    p = Pose()
    p.off = Vector((0.6 * fall, -5.5 * fall, -1.5 * fall))
    p.pitch = -0.55 * fall + 0.06 * sp * w
    p.roll = 0.35 * fall + 0.05 * sp * math.sin(TAU * u * 3.0)
    p.trunk = (-0.2 * fall + 0.1 * sp * math.sin(TAU * u * 4.0), 0.1 * sp * math.sin(TAU * u * 3.0), 0.1 * fall)
    p.head = (-0.35 * fall, 0.15 * sp * w, 0.1 * fall)
    for s in (1, -1):
        a0 = Vector(LEG[s][2])
        p.feet[s] = Vector((a0.x + s * 1.4 * fall, a0.y, a0.z + 1.2 * fall))
        p.foot_pitch[s] = 0.5 * fall
    p.eye = (-0.5 * fall, 0.2 * sp * math.sin(TAU * u * 6.0))
    p.eye_k = 1.0 - 0.15 * fall
    for kk, ph in (("L", 0.0), ("R", 1.7), ("B", 3.1)):
        p.wing[kk] = (0.4 * sp * math.sin(TAU * u * 5.0 + ph) - 0.3 * fall, 0.4 * sp * math.sin(TAU * u * 6.0 + ph) - 0.6 * fall, 0.2 * fall)
    p.tail = (0.6 * fall, 0.3 * fall)
    p.heave = (0.5 * sp, u * 3.0, 1.0)
    return p


CYCLES = [
    # name, fn, frames, loop, length (s) (one-shots: fn takes seconds)
    ("idle", pose_idle, int(IDLE_T * FPS), True, IDLE_T),
    ("charge", pose_charge, int(CHARGE_T * FPS), False, CHARGE_T),
    ("fire", pose_fire, int(FIRE_T * FPS), False, FIRE_T),
    ("vent", pose_vent, int(VENT_T * FPS), False, VENT_T),
    ("death", pose_death, int(DEATH_T * FPS), False, DEATH_T),
]


def _heave_key(ob, em, frame, heave):
    """The Displace's strength and its noise's coords (a loop through the noise: phase 0..1 comes back round)."""
    s, ph, _ = heave
    dm = ob.modifiers["Heave"]
    dm.strength = s
    dm.keyframe_insert("strength", frame=frame)
    a = TAU * ph
    em.location = Vector((math.cos(a) * 3.0, math.sin(a) * 3.0, math.sin(a * 2.0) * 1.5))
    em.keyframe_insert("location", frame=frame)


def author_actions(arm, ob):
    rig = vatlib.Rig(arm)
    em = bpy.data.objects["HeaveCoords"]
    first = 1
    for name, fn, n, loop, length in CYCLES:
        act = vatlib.new_action(arm, "HL_" + name)
        rig.reset()
        for k in range(n + (1 if loop else 0)):
            arg = (k % n) / n if loop else length * k / (n - 1)
            pz = fn(arg)
            for b, M in solve(pz).items():
                rig.set(b, L3.to_bl(M))
            rig.key(first + k)
            _heave_key(ob, em, first + k, pz.heave)
        act["vat_first"] = first
        act["vat_frames"] = n
        act["vat_loop"] = loop
        first += n + 8
        print("ACTION", name, n)
    for fc in (em.animation_data.action.fcurves if em.animation_data and hasattr(em.animation_data.action, "fcurves") else []):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = first


def cycles_for_bake():
    out = []
    for name, fn, n, loop, length in CYCLES:
        act = bpy.data.actions["HL_" + name]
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
    G3.TEX = 2048
    G3.warm_source = lambda s: None
    G3.AO_DIST = 0.7  # (m: its folds at its size)
    D3.SRC_TEX = SRC_TEX
    D3.VOXEL = VOXEL
    D3.SKIN_THICK = SKIN_THICK
    D3.SMALL_SHELL = SMALL_SHELL
    D3.MOUTH = EYE
    big = D3._skin(D3._without_small_shells(src))
    vg = big.vertex_groups.new(name="keep")
    ec = G(*EYE)
    for v in big.data.vertices:
        d = (v.co - ec).length / (EYE_R * 1.2)
        w = 1.0 - 0.9 * (1.0 - G3.sstep(0.7, 1.2, d))
        if v.co.z < 7.0:  # (Blender z: the legs kept round)
            w = min(w, 0.4)
        vg.add([v.index], w, 'REPLACE')
    me = G3.decimate(big, tris)
    bpy.data.objects.remove(big)
    D3.CRUMB_FACES = 8
    D3._drop_crumbs(me)
    col = D3.source_vcols(me, src)
    vc = [0.0] * len(me.vertices)
    me, col, vc, vuv = G3.unwrap_split(me, col, vc)
    me.name = "HeavyLaser"
    for p in me.polygons:
        p.use_smooth = True
    arm = build_armature()
    ob = D3.make_object(me, col, vc)
    ob.name = "HeavyLaser"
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
    author_actions(arm, ob)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND)


def find():
    return bpy.data.objects["HLRig"], bpy.data.objects["HeavyLaser"]


LODS = [(2600, 120.0), (1100, 300.0), (450, 700.0)]
FAR_TRIS = 120


def lod_class(grp):
    return grp if grp in (H_EYE, H_LEG_L, H_LEG_R, H_TAIL) else 0


def bake(pack_dir):
    arm, ob = find()
    D3.LOD_VOXEL = 0.5
    lists = D3.lod_lists(ob, LODS, lod_class)
    for (t, d), idx in zip(LODS, lists):
        print("LOD %d tris (asked %d) at %.0f m" % (len(idx) // 3, t, d))
    lens = {name: length for name, fn, n, loop, length in CYCLES}
    info = vatlib.bake_vat(arm, ob, cycles_for_bake(), pack_dir, {"eyes": [list(EYE)], "len": lens},
                           mesh_extra={"custom0": G3.custom0(ob), "lod_lists": lists})
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)


def far(pack_dir):
    arm, ob = find()
    G3.FAR_TRIS = FAR_TRIS
    G3.SURF_HUMAN = SURF_SKIN
    orig = G3._decimated
    G3._decimated = lambda o, t, voxel=0.0, push=False: orig(o, t, voxel=0.45 if voxel else 0.0, push=push)
    G3.far_pack(ob, pack_dir)
    G3._decimated = orig


VIEWS = (("front", (0, 12, -62)), ("left", (62, 12, 1)), ("back", (0, 16, 62)), ("tq", (-38, 22, -46)))
TGT = (0, 11, 1)


def render_views(out_dir):
    """Four sides in its idle, a TSF-sized (18 m) post beside it."""
    arm, ob = find()
    cam = vatlib.setup_render((900, 900))
    os.makedirs(out_dir, exist_ok=True)
    _post()
    idle = bpy.data.actions["HL_idle"]
    vatlib.use_action(arm, idle)
    bpy.context.scene.frame_set(int(idle["vat_first"]))
    for name, eye in VIEWS:
        vatlib.look_at(cam, G(*eye), G(*TGT), 40)
        vatlib.render_still(os.path.join(out_dir, name + ".png"))


def _post():
    """An 18 m post (a TSF's height) 14 m to its side: the scale."""
    if bpy.data.objects.get("Post"):
        return
    bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=18.0, location=G(-14, 9.0, 0))
    po = bpy.context.active_object
    po.name = "Post"
    m = bpy.data.materials.new("post")
    m.diffuse_color = (0.15, 0.3, 0.8, 1)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.15, 0.3, 0.8, 1)
    po.data.materials.append(m)


def render_parts(out_dir):
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    pal = {H_BODY: (0.7, 0.85, 0.7), H_EYE: (0.05, 0.05, 0.05), H_WING_L: (0.9, 0.2, 0.2), H_WING_R: (0.2, 0.3, 0.95), H_WING_B: (0.95, 0.9, 0.1),
           H_LEG_L: (0.95, 0.6, 0.1), H_LEG_R: (0.6, 0.2, 0.9), H_TAIL: (0.95, 0.3, 0.5)}
    ca = me.color_attributes["Col"]
    for i, g in enumerate(grp):
        c = pal.get(g, (1, 1, 1))
        ca.data[i].color = (c[0], c[1], c[2], 1.0)
    ob.data.materials.clear()
    ob.data.materials.append(vatlib.vertex_colour_material())
    cam = vatlib.setup_render((900, 900))
    os.makedirs(out_dir, exist_ok=True)
    for name, eye in VIEWS:
        vatlib.look_at(cam, G(*eye), G(*TGT), 40)
        vatlib.render_still(os.path.join(out_dir, "parts_" + name + ".png"))


def render_clip(out_dir):
    """The sequence the game will play: idle, charge, fire, vent, idle - from the three-quarter front, each
    frame; then ffmpeg it (out_dir/heavy_laser_cycle.mp4). The eye's glow keyed on its material for the
    review (the game's own is the shader's)."""
    import subprocess
    arm, ob = find()
    cam = vatlib.setup_render((960, 960))
    _post()
    vatlib.look_at(cam, G(-22, 9, -30), G(0, 11.0, 2), 32)
    fr = os.path.join(out_dir, "frames")
    os.makedirs(fr, exist_ok=True)
    seq = [("idle", 1), ("charge", 1), ("fire", 1), ("vent", 1), ("idle", 1)]
    k = 0
    for name, reps in seq:
        act = bpy.data.actions["HL_" + name]
        vatlib.use_action(arm, act)
        n = int(act["vat_frames"])
        for _ in range(reps):
            for i in range(n):
                bpy.context.scene.frame_set(int(act["vat_first"]) + i)
                vatlib.render_still(os.path.join(fr, "f%04d.png" % k))
                k += 1
    mp4 = os.path.join(out_dir, "heavy_laser_cycle.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(fr, "f%04d.png"),
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", mp4])
    print("CLIP", mp4, k, "frames")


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
    else:
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        if cmd == "bake":
            bake(argv[1])
        elif cmd == "far":
            far(argv[1])
        elif cmd == "render":
            render_views(argv[1])
        elif cmd == "parts":
            render_parts(argv[1])
        elif cmd == "clip":
            render_clip(argv[1])


if __name__ == "__main__":
    main()
