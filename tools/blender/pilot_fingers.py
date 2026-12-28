"""A set 4 pilot's hands made to grip (2026-11-02, the Developer: "hand needs positioning around the cigar cigarette etc",
then "try mitten thumb"). Meshy fuses the four fingers into one block (only the thumb stands free; the lines between
the fingers are painted), and the rig (kagari_meshy_rig.py) left every finger bone at the pack's own offsets and gave
all the hand's skin to hand_<s>. So here, per hand, off its own mesh:

  - the hand's skin (mostly on hand_<s>), in its own frame: F the fingers' way (the wrist to the middle of the hand),
    A across it, N through it; the thumb is the side that sticks out further across;
  - THE THUMB: the skin on the thumb's side beyond the gap to the finger block, past the palm's root; its chain
    (thumb_01..03, the _04 leaf at the tip) laid along it, its root to its tip;
  - THE MITTEN: the four fingers' block beyond the knuckles (KNUCKLE of the hand's length), all four chains laid side by
    side across it (each at its own quarter of the width, so a curl bends the block evenly), joints at JOINTS of its
    length; its skin weighted along the chain by where it lies (a soft band at each joint) and across the four chains
    (a soft spread, so the block holds together if the four curl alike: Set4Hold's grips curl them together);
  - the palm keeps hand_<s>, blended into the finger roots and the thumb's root over a band.

Bones are moved and turned onto the hand (never re-rolled, as the rig does), so the clips' finger rotations curl them
towards the palm as they do on the pack's own hands. Everything else in the file is left as it is.

    blender -b -P tools/blender/pilot_fingers.py -- <in .glb> <out .glb> [--gap=r:0.033] [--gap=l:...]
"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

KNUCKLE = 0.58          # of the hand's length: the fingers' block starts
JOINTS = (0.0, 0.36, 0.68, 1.0)  # the finger joints along the block (root, 2nd, 3rd, tip)
BAND = 0.12             # (of a segment) the soft blend at each joint
SPREAD = 0.6            # across the block: a vertex's weights spread over the chains, in chain widths
FINGERS = ["index", "middle", "ring", "pinky"]  # from the thumb's side

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[0], args[1]
# --gap=<side>:<m> (2026-11-04, the male hardsuit v2's right glove: its thumb lies close along the fingers, so the
# emptiest slots came out past the thumb and no thumb was found): the thumb's gap across the hand set by hand
GAP = {a[6:].split(":")[0]: float(a[6:].split(":")[1]) for a in args if a.startswith("--gap=")}
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
mw = arm.matrix_world
amw_i = mw.inverted()
bodies = [o for o in bpy.data.objects if o.type == "MESH" and "hand_r" in o.vertex_groups]


def place(eb, name, head, tail, palm=None, thumb=False):
    """Bone name moved to head..tail (armature space). With palm (the way it should curl): rolled so that its curl
    axis (the pack's: a finger's local Z, the thumb's local X; a positive turn about it curls the tip that way, as on
    the pack's own hand) is square to it and the bone, so the grips' finger turns curl it into the palm."""
    b = eb[name]
    d1 = (tail - head).normalized()
    b.use_connect = False
    if palm is None:
        d0 = (b.tail - b.head).normalized()
        r = d0.rotation_difference(d1).to_matrix()
        M = (r @ b.matrix.to_3x3())
    else:
        c = d1.cross(palm)  # (+turn about c: d1 swings to palm)
        c = (c - d1 * c.dot(d1)).normalized()
        if thumb:
            x = c
            z = x.cross(d1).normalized()
        else:
            z = c
            x = d1.cross(z).normalized()
        M = Matrix((x, d1, z)).transposed()
    b.matrix = Matrix.Translation(head) @ M.to_4x4()
    b.length = max((tail - head).length, 0.002)


_hands = {}


def side_hand(body, s):
    """The hand's own skin (mostly on hand_<s>, at rest, the armature's frame): only the piece joined to the hand round
    its middle (skin elsewhere on the body with hand weight, where the hand touched the thigh or a strap, came along
    and was stretched into spikes by the fingers)."""
    key = (body.name, s)
    if key in _hands:
        return _hands[key]
    gi = body.vertex_groups["hand_" + s].index
    bw = body.matrix_world
    on = {}
    for v in body.data.vertices:
        w = sum(e.weight for e in v.groups if e.group == gi)
        if w > 0.5:
            on[v.index] = amw_i @ (bw @ v.co)
    if len(on) < 50:
        _hands[key] = ([], [])
        return _hands[key]
    wrist = arm.data.bones["hand_" + s].head_local
    ln = arm.data.bones["hand_" + s].length
    # (the start: the hand's skin nearest a point a little out from the wrist along the hand bone)
    tip = arm.data.bones["hand_" + s].tail_local
    aim = wrist + (tip - wrist).normalized() * max(ln, 0.04)
    start = min(on, key=lambda i: (on[i] - aim).length)
    adj = {i: [] for i in on}
    for e in body.data.edges:
        a, b = e.vertices
        if a in on and b in on:
            adj[a].append(b)
            adj[b].append(a)
    # (Meshy's meshes are split at every UV seam: points at the same place are one point)
    same = {}
    for i, p in on.items():
        same.setdefault((round(p.x, 5), round(p.y, 5), round(p.z, 5)), []).append(i)
    for grp in same.values():
        for i in grp:
            adj[i].extend(j for j in grp if j != i)
    seen, stack = {start}, [start]
    while stack:
        i = stack.pop()
        for j in adj[i]:
            if j not in seen:
                seen.add(j)
                stack.append(j)
    ids = sorted(seen)
    _hands[key] = (ids, [on[i] for i in ids])
    print("FINGERS hand %s %s: %d of %d skin points kept" % (body.name, s, len(ids), len(on)))
    return _hands[key]


plan = {}  # side -> joints, per mesh weights done after the bones
for s in ("r", "l"):
    body = max(bodies, key=lambda o: len(side_hand(o, s)[0]))  # (the body, not the hair: it carries an empty group)
    ids, pts = side_hand(body, s)
    if len(pts) < 50:
        print("FINGERS: no hand on side", s)
        continue
    wrist = arm.data.bones["hand_" + s].head_local.copy()
    rel = [p - wrist for p in pts]
    c = sum(rel, Vector()) / len(rel)
    F = c.normalized()
    L = max(p.dot(F) for p in rel)
    # across: the widest way square to F (36 tries), through: the thinnest
    u = F.cross(Vector((0, 0, 1)) if abs(F.z) < 0.9 else Vector((1, 0, 0))).normalized()
    best, least = (-1, None), (1e9, None)
    for k in range(36):
        d = Matrix.Rotation(math.pi * k / 36, 3, F) @ u
        sp = sum(((p - c).dot(d)) ** 2 for p in rel)
        if sp > best[0]:
            best = (sp, d)
        if sp < least[0]:
            least = (sp, d)
    A, N = best[1], least[1]
    mid = [p for p in rel if 0.25 * L < p.dot(F) < 0.65 * L]
    amin, amax = min(p.dot(A) for p in mid), max(p.dot(A) for p in mid)
    if abs(amin) > abs(amax):  # (the thumb on +A)
        A = -A
        amin, amax = -amax, -amin
    # the gap between the thumb and the block: out at the fingers' end (the hand's far third) the thumb's tip stands
    # clear of the block; the middle of the emptiest run of 4 mm slots on the thumb's side there (nearer the middle,
    # the thumb's root joins the palm and there's no gap)
    far = [p for p in rel if p.dot(F) > 0.62 * L]
    fmin, fmax = min(p.dot(A) for p in far), max(p.dot(A) for p in far)
    slots = {}
    for p in far:
        k = int((p.dot(A) - fmin) / 0.004)
        slots[k] = slots.get(k, 0) + 1
    nk = int((fmax - fmin) / 0.004) + 1
    lo = min(slots.get(k, 0) for k in range(nk // 2, nk - 1))
    run = [k for k in range(nk // 2, nk - 1) if slots.get(k, 0) <= lo]
    a_gap = GAP.get(s, fmin + (sum(run) / len(run) + 0.5) * 0.004)
    # the block: beyond the knuckles, the fingers' side of the gap; the thumb: beyond the gap, past the palm's root
    block = [i for i, p in enumerate(rel) if p.dot(F) > KNUCKLE * L and p.dot(A) < a_gap]
    # the thumb: a slim cylinder from the outer side of its mound (its base) to its free tip (beyond the gap at the
    # fingers' end); a wider pick took the back of the hand by the thumb, which the thumb then lifted off like a flap
    tipv = [p for p in rel if p.dot(A) > a_gap and p.dot(F) > 0.62 * L]
    mound = [p for p in rel if p.dot(A) > a_gap and 0.2 * L < p.dot(F) < 0.4 * L]
    has_thumb = len(tipv) >= 5 and len(mound) >= 5
    if has_thumb:
        m_a = sorted(p.dot(A) for p in mound)[len(mound) // 2]
        outer = [p for p in mound if p.dot(A) >= m_a]
        T_B = sum(outer, Vector()) / len(outer)
        tc_ = sum(tipv, Vector()) / len(tipv)
        tdir = (tc_ - T_B).normalized()
        T_E = max(tipv, key=lambda p: (p - T_B).dot(tdir))
        T_E = T_B + tdir * (T_E - T_B).dot(tdir)
        T_R = 1.4 * sum(((p - tc_) - tdir * (p - tc_).dot(tdir)).length for p in tipv) / len(tipv)

        def in_thumb(p):
            t = (p - T_B).dot(tdir) / max((T_E - T_B).length, 1e-6)
            d = ((p - T_B) - tdir * (p - T_B).dot(tdir)).length
            return -0.1 < t < 1.08 and d < T_R * (1.3 if t < 0.3 else 1.0), t

        thumb = [i for i, p in enumerate(rel) if p.dot(A) > a_gap - 0.004 and in_thumb(p)[0]]
        has_thumb = len(thumb) >= 10
    if not has_thumb:  # (a glove with its thumb fused on too: the four fingers' block alone, the thumb left be)
        a_gap = 1e9
        block = [i for i, p in enumerate(rel) if p.dot(F) > KNUCKLE * L]
        thumb = []
        in_thumb = lambda p: (False, 0.0)  # noqa: E731
        print("FINGERS side %s: no free thumb, the fingers' block alone" % s)
    if len(block) < 20:
        print("FINGERS side %s: block %d: too few, left as it is" % (s, len(block)))
        continue
    bmin = min(rel[i].dot(A) for i in block)
    bmax = max(rel[i].dot(A) for i in block)
    knuck_f = KNUCKLE * L
    # the block's middle line through its thickness at each depth: the chains run there
    nb = sum(rel[i].dot(N) for i in block) / len(block)
    # the palm's side (P): the way the block's end curls (Meshy's fingers bend a little), else the thumb's side of it
    bc = sum((rel[i] for i in block), Vector()) / len(block)
    tips = [rel[i] for i in block if rel[i].dot(F) > 0.9 * L]
    tipc = sum(tips, Vector()) / max(len(tips), 1)
    tc0 = sum((rel[i] for i in thumb), Vector()) / len(thumb) if thumb else bc + A * 0.02
    curl = (tipc - bc).dot(N)
    P = N if (curl if abs(curl) > 0.002 else (tc0 - bc).dot(N)) > 0 else -N
    # the four chains, index on the thumb's side
    chains = {}
    for fi, fn in enumerate(FINGERS):
        a = bmax - (fi + 0.5) * (bmax - bmin) / 4.0
        js = []
        for t in JOINTS:
            f = knuck_f + t * (L - knuck_f)
            js.append(wrist + F * f + A * a + N * nb)
        chains[fn] = (a, js)
    tj = [wrist + T_B.lerp(T_E, t) for t in (0.0, 0.4, 0.72, 1.0)] if has_thumb else None
    plan[s] = {"ids": ids, "rel": rel, "F": F, "A": A, "N": N, "L": L, "a_gap": a_gap, "block": block, "thumb": thumb,
               "chains": chains, "bw": (bmax - bmin) / 4.0, "knuck": knuck_f, "tj": tj, "in_thumb": in_thumb,
               "wrist": wrist, "P": P}
    print("FINGERS side %s: hand %d verts, length %.3f, block %d, thumb %d, gap at %.3f across" % (s, len(pts), L, len(block), len(thumb), a_gap))

# --- the bones
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
for s, P in plan.items():
    for fn, (a, js) in P["chains"].items():
        for j in range(3):
            place(eb, "%s_0%d_%s" % (fn, j + 1, s), js[j], js[j + 1], P["P"])
        leaf = "%s_04_leaf_%s" % (fn, s)
        if leaf in eb:
            place(eb, leaf, js[3], js[3] + (js[3] - js[2]) * 0.3)
    tj = P["tj"]
    if tj is None:
        continue
    tpalm = (P["P"] - P["A"] * 0.8).normalized()  # (the thumb curls in across the palm, towards the fingers)
    for j in range(3):
        place(eb, "thumb_0%d_%s" % (j + 1, s), tj[j], tj[j + 1], tpalm, True)
    leaf = "thumb_04_leaf_" + s
    if leaf in eb:
        place(eb, leaf, tj[3], tj[3] + (tj[3] - tj[2]) * 0.3)
bpy.ops.object.mode_set(mode="OBJECT")


def seg_t(x, joints):  # where along the chain's joints x falls: (segment, 0..1)
    for j in range(len(joints) - 1):
        if x <= joints[j + 1] or j == len(joints) - 2:
            return j, (x - joints[j]) / max(joints[j + 1] - joints[j], 1e-6)
    return len(joints) - 2, 1.0


def along(seg, t, names):
    """Weights along a chain of 3 bones (names) for segment seg at t: a soft band at each joint."""
    w = {names[seg]: 1.0}
    if t < BAND and seg > 0:
        k = 0.5 + 0.5 * t / BAND
        w = {names[seg]: k, names[seg - 1]: 1.0 - k}
    elif t > 1.0 - BAND and seg < len(names) - 1:
        k = 0.5 + 0.5 * (1.0 - t) / BAND
        w = {names[seg]: k, names[seg + 1]: 1.0 - k}
    return w


# --- the weights, on every mesh with hand skin (the same body in each file; hair is on Head and untouched)
for body in bodies:
    vg = body.vertex_groups
    for s, P in plan.items():
        hand_g = vg["hand_" + s]
        ids, pts = side_hand(body, s)
        wrist, F, A, N, L = P["wrist"], P["F"], P["A"], P["N"], P["L"]
        kf = P["knuck"]
        fj = [kf + t * (L - kf) for t in JOINTS]
        for vi, p in zip(ids, pts):
            r = p - wrist
            f, a = r.dot(F), r.dot(A)
            wts = {}
            inside, tt = P["in_thumb"](r)
            if a > P["a_gap"] - 0.004 and inside:  # the thumb
                seg, t = seg_t(tt, [0.0, 0.4, 0.72, 1.0])
                names = ["thumb_01_" + s, "thumb_02_" + s, "thumb_03_" + s]
                wts = along(seg, max(t, 0.0), names)
                if seg == 0 and t < 0.35:  # (its root into the palm)
                    k = max(t, 0.0) / 0.35
                    wts = {n: w * k for n, w in wts.items()}
                    wts["hand_" + s] = 1.0 - k
            elif f > kf - 0.08 * L and a < P["a_gap"]:  # the mitten (and the band over the knuckles)
                seg, t = seg_t(max(f, kf), fj)
                # across: the four chains, softly
                ws = {}
                tot = 0.0
                for fn, (ca, _js) in P["chains"].items():
                    g = math.exp(-((a - ca) / (SPREAD * P["bw"])) ** 2)
                    ws[fn] = g
                    tot += g
                for fn, g in ws.items():
                    names = ["%s_0%d_%s" % (fn, j, s) for j in (1, 2, 3)]
                    for n, w in along(seg, t, names).items():
                        wts[n] = wts.get(n, 0.0) + w * g / tot
                if f < kf + 0.04 * L:  # (the knuckles: palm into the finger roots)
                    k = min(1.0, max(0.0, (f - (kf - 0.08 * L)) / (0.12 * L)))
                    wts = {n: w * k for n, w in wts.items()}
                    wts["hand_" + s] = 1.0 - k
            if not wts:
                continue
            for e in list(body.data.vertices[vi].groups):
                if vg[e.group].name in ("hand_" + s,):
                    vg[e.group].remove([vi])
            for n, w in wts.items():
                g = vg.get(n) or vg.new(name=n)
                g.add([vi], w, "REPLACE")
            gs = [(e.group, e.weight) for e in body.data.vertices[vi].groups if e.weight > 0]
            tot = sum(w for _g, w in gs)
            if tot > 0:
                for g, w in gs:
                    vg[g].add([vi], w / tot, "REPLACE")
    print("FINGERS weighted", body.name)

# --- THE GRIPS, baked here on her own bones (the pack's grips, made on its hand, turned the wrong ways once each
# bone's axes went through the glTF round trip): the four fingers alike, the thumb in; Set4Pilot plays them from the
# model's own animations (Grip_<name>), the right hand. [joint 1, 2, 3] degrees, into the palm.
def _m(f, t):
    return {"index": f, "middle": f, "ring": f, "pinky": f, "thumb": t}


GRIPS = {
    "open": _m([0, 0, 0], [0, 0, 0]),
    "fingers": _m([85, 95, 70], [0, 0, 0]),
    "thumb": _m([0, 0, 0], [40, 35, 25]),
    "fist": _m([85, 95, 70], [40, 35, 25]),
    "can": _m([55, 60, 40], [35, 25, 15]),
    "mug": _m([45, 55, 40], [30, 20, 10]),
    "pinch": _m([30, 40, 30], [40, 35, 25]),  # (a cigarette or a cigar between the thumb and the fingers' sides)
}
if plan:
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    if arm.animation_data is None:
        arm.animation_data_create()
    for g, fs in GRIPS.items():
        act = bpy.data.actions.new("Grip_" + g)
        act.use_fake_user = True
        arm.animation_data.action = act
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = (1, 0, 0, 0)
        for f, js in fs.items():
            for j, deg in enumerate(js):
                n = "%s_0%d_r" % (f, j + 1)
                if n not in arm.pose.bones:
                    continue
                pb = arm.pose.bones[n]
                ax = Vector((1, 0, 0)) if f == "thumb" else Vector((0, 0, 1))  # (place(): the curl axis)
                pb.rotation_quaternion = Matrix.Rotation(math.radians(deg), 3, ax).to_quaternion()
                for fr in (1, 4):
                    pb.keyframe_insert("rotation_quaternion", frame=fr)
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
    bpy.ops.object.mode_set(mode="OBJECT")
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=bool(plan), export_animation_mode="ACTIONS",
                          use_selection=True)
print("FINGERS saved", out)
