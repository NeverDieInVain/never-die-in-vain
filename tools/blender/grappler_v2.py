"""The Grappler-class BETA, rebuilt in Blender (2026-10-12) after the Developer's authority art
(docs/art/beta/refs/grappler_ref_dev.png, followed faithfully: "match GPT's art closely"), with the
Developer's two changes: the HEAD STALK rises from the REAR (where the old model's segmented
abdomen / ovipositor left the body) and the OVIPOSITOR hangs BELOW MID-TORSO (the pale tusk under
the body in the picture). Rigged and animated here, baked to a vertex animation texture (VAT) for
the swarm (tools/blender/vatlib.py; docs/art/beta/vat_pipeline.md).

  blender -b --python tools/blender/grappler_v2.py -- build [--bake <pack>] [--render <dir> [cycles]]
  blender -b --python tools/blender/grappler_v2.py -- render <dir> [cycle,cycle|none]
  blender -b --python tools/blender/grappler_v2.py -- bake <pack>

The .blend lands in docs/art/beta/blender/grappler_v2.blend; then
  "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- \
      --pack=<pack> --out=res://assets/beta/vat/grappler --lods=700:115,200:280

The thing (Godot metres, front -z, the creature's +x the game's "R" claw: Swarm.CLAW_BIT_R):
a hunched, crab-like body of raw pink-red flayed muscle, bulging pale cream bone masses over the
shoulders and back, sharp cream horn spikes with black tips sticking up and black rock spikes
along the back; the FACE on the front of the body: an overhanging cream brow shell in two swept
wings over a pink muscle beak, under it layered maws of teeth (a side maw under each wing, the
big central maw, a smaller one under it) and long black-tipped mandible fangs; two HUGE black
cracked rock CLUBS held forward on short thick arms; four splayed pillar legs on black hoof
caps; the tall fleshy STALK rising from the rear to a pale brain-like bulb with a horizontal
mouth of yellow human teeth; the pale tusk of an ovipositor hanging under the middle.
15.6 m to the top of the bulb (Swarm.KINDS h), clubs out to about 10 m either side.

Mesh conventions (BetaMeshes / swarm.gdshader): Col (sRGB game colours, alpha 0.5 chitin), part
(UV.x: 0 the lower body, 1 the upper body and face, 2 an arm, 3 its club, 4 the stalk and bulb,
5 the ovipositor, 10 + k leg k: 10 front, 11 rear on each side), surf (UV.y: BetaMeshes.SURF_*),
grp (the corpse damage groups GV_* below, BetaMeshes.GV_*).

Cycles (CYCLES; fps 30; the game's timings): idle (breathing, the stalk swaying, maws working),
walk (the scuttle: diagonal pairs), charge (low, driving), pin (braced over a downed machine,
the clubs hooked into it, hauling), swipe_r / swipe_l (Swarm SWIPE_*: 0.42 s cocked back out, the
sweep across its front, the recovery; 0.95 s), slam (Swarm SLAM_*: the rear-up from 0.1 s, claws
raised high and spread, body arched back, straining - the tell from ~0.5 s - down at 1.2 s, the
impact at 1.34 s, the recovery to 2.0 s), death (2.5 s: stagger, collapse, thrash, still: the
corpses are built from its last frame, BetaMeshes.grappler_dead).
Nothing downloaded: built and animated by this script.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G, rot_about, euler3, two_bone_ik  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v2.blend")
TANK_BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "tank_v2.blend")

SURF_CHITIN, SURF_SKIN, SURF_RIDGE, SURF_ROCK, SURF_PLAIN, SURF_TOOTH, SURF_GUM, SURF_LIP, SURF_HUMAN = range(9)

# Corpse damage groups (BetaMeshes.GV_*). >= 10 get finer LOD cells (tools/vat_import.gd), 2 a
# little finer (the bone plates: the silhouette).
GV_BODY, GV_PLATES, GV_FACE, GV_SPIKES, GV_STALK, GV_BULB, GV_OVI, GV_ARM_L, GV_ARM_R = 1, 2, 3, 4, 5, 6, 7, 8, 9
GV_LEG = 10  # + (0 front, 1 rear) + (0 -x, 2 +x)
GV_CLUB_L, GV_CLUB_R = 20, 21

# --- palette (game COLOR values: sRGB) -------------------------------------------------------
MUSCLE = (0.66, 0.29, 0.28)
MUSCLE_HI = (0.8, 0.48, 0.44)
MUSCLE_DK = (0.46, 0.15, 0.16)
STREAK = (0.86, 0.72, 0.56)  # (the cream tendon streaks through the muscle)
CREASE = (0.24, 0.04, 0.05)
CREAM = (0.93, 0.87, 0.66)
CREAM_SH = (0.78, 0.68, 0.48)
CREAM_DK = (0.6, 0.48, 0.32)
MAW = (0.12, 0.015, 0.02)
GUM = (0.55, 0.16, 0.17)
TOOTH = (0.92, 0.86, 0.62)
YTOOTH = (0.86, 0.66, 0.24)  # (the bulb's yellow human teeth)
ROCK = (0.11, 0.1, 0.095)
ROCK_HI = (0.22, 0.21, 0.2)
ROCK_DK = (0.06, 0.055, 0.05)
OCHRE = (0.42, 0.27, 0.11)  # (the cracks in the rock)
HOOF = (0.07, 0.065, 0.06)
TIP = (0.06, 0.055, 0.05)

# --- the skeleton's joints (Godot metres) -------------------------------------------------------
PIV_BODY = (0.0, 6.0, 0.5)
PIV_CHEST = (0.0, 6.8, 0.8)
MAW_HINGE = (0.0, 6.1, -2.8)
# (The bulb's top stands at ~17 m: the art's tall stalk; Swarm.KINDS h stays 15.6, the body's
# gameplay height.)
# Everything but the legs below the hips is authored here LIFT m lower than it stands (the body
# was raised on longer legs to the art's proportions): Builder.add lifts it, VL() the joints.
LIFT = 0.6
STALK = [(0.0, 8.1, 4.5), (0.0, 10.3, 4.65), (0.0, 12.0, 4.3), (0.0, 13.2, 3.6)]
BULB_C = (0.0, 14.75, 3.05)
BULB_R = (1.15, 1.6, 1.1)  # (x, y, z half-sizes)
MOUTH = (0.0, 14.0, 1.98)  # (the bulb's mouth: its middle, on the front)
BULB_JAW = (0.0, 14.08, 2.5)
OVI = [(0.0, 4.3, -0.7), (0.0, 3.0, -1.5), (0.0, 1.95, -2.0), (0.0, 1.2, -2.05)]
SHOULDER = (4.6, 6.7, -2.5)  # (x: +-)
WRIST = (7.6, 5.9, -2.6)
LEGDEF = {  # hip, knee hint, foot (hoof's bottom middle) for the -x side; mirrored for +x
    "F": {"H": (-3.6, 5.2, -0.6), "K": (-6.8, 3.9, -1.6), "F": (-9.6, 0.0, -2.4), "pole": (-0.7, 1.0, -0.1)},
    "B": {"H": (-3.5, 5.3, 4.5), "K": (-6.5, 4.0, 6.6), "F": (-8.8, 0.0, 9.0), "pole": (-0.7, 1.0, 0.3)},
}
HOOF_H = 1.75
LEGS = ["FL", "FR", "BL", "BR"]  # (L: -x, R: +x)


def V(t):
    return G(*t)


# The Developer (2026-10-12): "make the Grappler LONGER, he's currently very short and crab-like
# ... his legs clip through his claws". The body is authored as before and stretched front to
# back as it's built (wz): everything ahead of LONG_Z0 (the face, the arms and clubs) moved
# forward LONG_F m, everything behind LONG_Z1 (the rear hump, the stalk) back LONG_R m, the
# middle (the torso, the ovipositor under it) stretched between: the body ~12.5 m -> ~16.1 m
# (+29 %). The legs are placed where they stand (LEGDEF: their hips in the long middle, the
# front pair behind the clubs).
LONG_Z0 = -2.0
LONG_Z1 = 2.0
LONG_F = -1.4
LONG_R = 2.2


def wz(z):
    """An authored (Godot) z where it stands on the long body."""
    if z <= LONG_Z0:
        return z + LONG_F
    if z >= LONG_Z1:
        return z + LONG_R
    k = (z - LONG_Z0) / (LONG_Z1 - LONG_Z0)
    return LONG_Z0 + LONG_F + k * (LONG_Z1 + LONG_R - LONG_Z0 - LONG_F)


def uwz(z):
    """wz's inverse."""
    if z <= LONG_Z0 + LONG_F:
        return z - LONG_F
    if z >= LONG_Z1 + LONG_R:
        return z - LONG_R
    k = (z - LONG_Z0 - LONG_F) / (LONG_Z1 + LONG_R - LONG_Z0 - LONG_F)
    return LONG_Z0 + k * (LONG_Z1 - LONG_Z0)


def body_pt(co):
    """An authored body point (Blender vector, LIFT low, short) where it stands."""
    return Vector((co.x, wz(co.y), co.z + LIFT))


def VL(t):
    """A body point (authored LIFT low and short) where it stands."""
    return G(t[0], t[1] + LIFT, wz(t[2]))


def VF(t):
    """A point given where it stands but LIFT low (the legs' hips)."""
    return G(t[0], t[1] + LIFT, t[2])


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def sstep(a, b, x):
    if a == b:
        return 1.0 if x >= b else 0.0
    return smooth((x - a) / (b - a))


def bump(u, c, w):
    d = (u - c + 0.5) % 1.0 - 0.5
    if abs(d) >= w:
        return 0.0
    return 0.5 + 0.5 * math.cos(math.pi * d / w)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[k] + (b[k] - a[k]) * t for k in range(3))


def mirror_x(t, s):
    return (t[0] * s, t[1], t[2])


# --- mesh building ----------------------------------------------------------------------------

class Builder:
    """Vertices (Blender frame) and faces with per-vertex colour, part, surface, group, and either
    a bone name (rigid), a [(bone, w)] list, or None (the body: weights worked out later)."""

    def __init__(self):
        self.v, self.f, self.col, self.part, self.surf, self.grp, self.bone = [], [], [], [], [], [], []
        self.lift = True  # (body parts: lifted LIFT; the legs are built where they stand)

    def add(self, co, col, surf, grp, bone, part=0, a=1.0):
        self.v.append(body_pt(co) if self.lift else co.copy())
        self.col.append((col[0], col[1], col[2], a))
        self.surf.append(float(surf))
        self.grp.append(grp)
        self.bone.append(bone)
        self.part.append(float(part))
        return len(self.v) - 1

    def face(self, *idx):
        self.f.append(list(idx))

    def tris(self):
        return sum(len(f) - 2 for f in self.f)


class Lobe:
    def __init__(self, c, r, rot, kind, seed):
        self.c = V(c)
        self.r = Vector((r[0], r[2], r[1]))  # (Blender order)
        self.rot = rot
        self.kind = kind
        self.seed = seed
        self.inv = (rot.to_4x4() @ Matrix.Diagonal((self.r[0], self.r[1], self.r[2], 1.0))).inverted()

    def q(self, p):
        return (self.inv.to_3x3() @ (p - self.c)).length


def _rot(pitch=0.0, yaw=0.0, roll=0.0):
    return euler3(pitch, yaw, roll)


def body_lobes():
    """The flesh body (one surface): torso, face masses, the bone plates over it, the hip and
    shoulder roots, the stalk's root; each an ellipsoid (Godot centre, radii x y z)."""
    L = []

    def add(c, r, kind="flesh", rot=None, sym=True):
        for s in ((-1, 1) if sym and abs(c[0]) > 0.01 else (1,)):
            rr = rot if rot is not None else (0.0, 0.0, 0.0)
            m = _rot(rr[0], rr[1] * s, rr[2] * s)
            L.append(Lobe(mirror_x(c, s), r, m, kind, len(L) + 1))

    # the torso: broad, hunched, low at the front
    add((0, 7.0, 0.6), (4.3, 2.6, 4.4))
    add((0, 5.6, 0.2), (3.2, 1.4, 3.2))  # the belly
    add((0, 7.7, 3.6), (3.3, 2.2, 2.6))  # the rear hump (the stalk rises off it)
    add((3.7, 7.8, -1.2), (2.4, 2.2, 2.6))  # the shoulders' meat
    add((3.8, 6.4, 2.4), (2.2, 1.8, 2.2))  # the flanks
    add((4.0, 5.4, -0.75), (1.4, 1.2, 1.0))  # the front hip roots (where wz puts them: LEGDEF)
    add((3.9, 5.5, 2.3), (1.4, 1.2, 1.3))  # the rear hip roots
    add((4.6, 6.6, -2.6), (1.5, 1.4, 1.5))  # the shoulder roots (the arms)
    # the face: a muscle mass hanging off the front, cheeks, the lower jaw
    add((0, 6.7, -3.6), (3.2, 1.9, 1.9), "face")
    add((2.9, 6.0, -3.7), (1.6, 1.5, 1.6), "face")
    add((0, 5.0, -3.6), (2.2, 1.3, 1.6), "jaw")
    add((0, 4.2, -2.6), (1.5, 0.9, 1.2), "jaw")
    # the maws' dark wet insides (under the brow, under each wing, under the main maw)
    add((0, 5.95, -4.9), (2.3, 0.75, 0.75), "maw")
    add((3.4, 6.35, -4.55), (1.25, 0.5, 0.8), "maw", rot=(0.0, -0.4, 0.2))
    add((0, 4.6, -4.75), (1.1, 0.55, 0.6), "maw")
    # the stalk's root on the rear hump
    add((0, 8.55, 4.55), (2.05, 1.55, 2.05))  # (the stalk's root: a bulging muscular collar)
    add((0, 9.3, 4.55), (1.4, 1.2, 1.4))
    # the bone plates: bulging pale slabs over the shoulders and back, raw muscle between them
    add((4.2, 8.8, -0.9), (2.7, 1.45, 2.7), "plate", rot=(0.1, 0.15, -0.5))
    add((5.4, 7.6, 0.9), (1.3, 1.1, 1.8), "plate", rot=(0.0, 0.2, -0.8))
    add((1.8, 8.95, 1.0), (1.45, 1.1, 2.3), "plate", rot=(0.0, 0.0, -0.2))
    add((3.2, 8.35, 3.4), (1.8, 1.05, 1.7), "plate", rot=(-0.1, 0.0, -0.4))
    add((1.9, 8.6, -2.7), (1.8, 1.05, 1.5), "plate", rot=(0.4, 0.0, -0.15))
    # knobbles half sunk into the plates
    rng = random.Random(11)
    big = [lb for lb in L if lb.kind == "plate"]
    for k in range(8):
        lb = big[k % len(big)]
        a = rng.uniform(0, math.tau)
        e = rng.uniform(0.2, 0.9)
        d = Vector((math.cos(a) * math.sqrt(1 - e * e), math.sin(a) * math.sqrt(1 - e * e), e))  # (Blender: z up)
        p = lb.c + Vector((d.x * lb.r.x, d.y * lb.r.y, d.z * lb.r.z)) * 0.85
        s = rng.uniform(0.45, 0.7)
        gx, gy, gz = p.x, p.z, p.y
        if abs(gx) < 0.4:
            continue
        for sg in (-1, 1):
            if sg * gx < 0:
                continue
            L.append(Lobe((gx, gy, gz), (s, s * 0.8, s), Matrix.Identity(3), "plate", len(L) + 1))
            L.append(Lobe((-gx, gy, gz), (s, s * 0.8, s), Matrix.Identity(3), "plate", len(L) + 1))
    return L


def _sphere_into(bm, lb, amp, useg=16, vseg=11):
    m = Matrix.Translation(lb.c) @ lb.rot.to_4x4() @ Matrix.Diagonal((lb.r[0], lb.r[1], lb.r[2], 1.0))
    ret = bmesh.ops.create_uvsphere(bm, u_segments=useg, v_segments=vseg, radius=1.0, matrix=m)
    off = Vector((lb.seed * 3.17, lb.seed * 1.91, lb.seed * 2.43))
    for v in ret["verts"]:
        d = v.co - lb.c
        if d.length > 1e-6:
            q = Vector((abs(v.co.x), v.co.y, v.co.z))  # (symmetric across x)
            v.co += d.normalized() * amp * noise.noise(q * 0.5 + off * 0.0 + Vector((1.3, 2.1, 0.7)))


def build_body(lobes, target_tris):
    bm = bmesh.new()
    for lb in lobes:
        amp = {"plate": 0.12, "maw": 0.0}.get(lb.kind, 0.2)
        _sphere_into(bm, lb, amp)
    me = bpy.data.meshes.new("body_src")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("body_src", me)
    bpy.context.scene.collection.objects.link(ob)
    rm = ob.modifiers.new("remesh", 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = 0.22
    rm.adaptivity = 0.0
    sm = ob.modifiers.new("smooth", 'SMOOTH')
    sm.factor = 0.5
    sm.iterations = 3
    dg = bpy.context.evaluated_depsgraph_get()
    hi = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    # muscle: ropy relief along the fibres (stretched noise), plates smoother
    for v in hi.vertices:
        p = v.co
        q = Vector((abs(p.x), p.y, p.z))
        n = noise.noise(Vector((q.x * 1.1, q.y * 1.1, q.z * 0.35)) + Vector((3.1, 7.7, 1.3)))
        v.co += v.normal * 0.14 * n
    ob2 = bpy.data.objects.new("body_hi", hi)
    bpy.context.scene.collection.objects.link(ob2)
    ntri = sum(len(p.vertices) - 2 for p in hi.polygons)
    dm = ob2.modifiers.new("dec", 'DECIMATE')
    dm.ratio = min(1.0, target_tris / max(ntri, 1))
    dm.use_symmetry = True
    dm.symmetry_axis = 'X'
    dm.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    lo = bpy.data.meshes.new_from_object(ob2.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.objects.remove(ob2)
    print("BODY remeshed %d tris -> %d" % (ntri, sum(len(p.vertices) - 2 for p in lo.polygons)))
    return lo


def colour_body(me, lobes, B):
    """The decimated body into the builder, coloured by the lobe that owns each vertex: raw
    pink-red muscle with pale tendon streaks, cream bone plates, dark wet creases where lobes of
    different kinds meet, the maws' insides near-black red."""
    base = len(B.v)
    me.calc_loop_triangles()
    for v in me.vertices:
        p = v.co
        qs = sorted(((lb.q(p), i) for i, lb in enumerate(lobes)), key=lambda t: t[0])
        q1, i1 = qs[0]
        lb = lobes[i1]
        q2, i2 = qs[1]
        other = lobes[i2]
        n = v.normal
        up = max(-1.0, min(1.0, n.z))
        a = Vector((abs(p.x), p.y, p.z))
        cr = (1.0 - sstep(0.0, 0.22, q2 - q1)) if other.kind != lb.kind else 0.0
        h = noise.noise(a * 0.55 + Vector((5.0, 3.0, 1.0)))
        surf = SURF_SKIN
        grp = GV_BODY
        part = 0
        gz = p.y  # (Godot z)
        gy = p.z
        if lb.kind == "plate":
            col = mix(CREAM_SH, CREAM, 0.55 + 0.45 * up + 0.2 * h)
            col = mix(col, CREAM_DK, max(0.0, -h) * 0.5)
            col = mix(col, MUSCLE_DK, (cr ** 1.2) * 0.9)
            surf = SURF_HUMAN
            grp = GV_PLATES
        elif lb.kind == "maw":
            col = mix(MAW, (0.25, 0.03, 0.04), 0.4 + 0.3 * h)
            grp = GV_FACE
        else:
            # muscle: bundles running along it (fibre noise stretched along z), tendon streaks
            f = noise.noise(Vector((a.x * 1.8, a.y * 0.4, a.z * 1.8)) + Vector((9.0, 1.0, 4.0)))
            col = mix(MUSCLE_DK, MUSCLE, 0.55 + 0.35 * up + 0.3 * f)
            col = mix(col, MUSCLE_HI, max(0.0, f) * 0.6)
            st = sstep(0.42, 0.62, noise.noise(Vector((a.x * 0.9, a.y * 0.25, a.z * 0.9)) + Vector((2.0, 8.0, 3.0))))
            col = mix(col, STREAK, st * 0.55)
            if gy < 4.0:
                col = mix(col, MUSCLE_DK, 0.3)  # (the underside, in shadow and filthy)
            col = mix(col, CREASE, (cr ** 1.4) * 0.85)
            if lb.kind in ("face", "jaw"):
                grp = GV_FACE
        if lb.kind == "jaw" or (gz < -2.6 and gy < 5.6 and abs(p.x) < 2.6):
            part = 1
        elif gy > 6.6 or gz < -1.5:
            part = 1
        if gy > 8.6 and gz > 3.2 and abs(p.x) < 1.7:
            part = 4  # (the stalk's root: it sways with it)
        if gz > 2.8 and gy > 8.2 and Vector((p.x, gz - 4.55)).length < 2.2:
            # (the collar the stalk grows out of: its flesh, blending into the back)
            col = mix(col, mix(MUSCLE, STREAK, 0.25), 0.55 * (1.0 - sstep(1.4, 2.2, Vector((p.x, gz - 4.55)).length)))
        B.add(p, col, surf, grp, None, part)
    for poly in me.polygons:
        B.face(*[base + i for i in poly.vertices])
    return base, len(B.v)


def bone_outer(B, rings, pts, out, k0=0.1, k1=0.55, fade_from=0):
    """The Developer (2026-10-12): the outer limb area reads bone, like the plates. Recolour a
    limb tube's rings: the faces turned out (`out`: a Blender direction, up and away from the
    body) pale cream, the raw pink-red left in the creases and on the inner / under sides
    (rings before `fade_from` blend in, where the limb leaves the body)."""
    for i, ring in enumerate(rings):
        f = 1.0 if i >= fade_from else (i + 1.0) / (fade_from + 1.0)
        for vi in ring:
            off = B.v[vi] - (body_pt(pts[i]) if B.lift else pts[i])
            if off.length < 1e-6:
                continue
            k = sstep(k0, k1, off.normalized().dot(out)) * f
            h = noise.noise(B.v[vi] * 0.9 + Vector((2.0, 5.0, 1.0)))
            cream = mix(CREAM_SH, CREAM, 0.55 + 0.35 * h)
            old = B.col[vi]
            c = mix(old[:3], cream, k)
            B.col[vi] = (c[0], c[1], c[2], old[3])
            if k > 0.5:
                B.surf[vi] = float(SURF_HUMAN)


def frame_at(d, hint=Vector((0, 0, 1))):
    d = d.normalized()
    u = hint - d * hint.dot(d)
    if u.length < 1e-4:
        u = Vector((1, 0, 0)) - d * d.x
    u.normalize()
    w = d.cross(u).normalized()
    return u, w


def tube(B, pts, radii, sides, colfn, surf, grp, bonefn, part, cap_end=True, cap_start=False, a=1.0, rad2=None, hint=Vector((0, 0, 1)), jit=0.0, seed=0):
    """A tube along pts (Blender vectors), rings of `sides`; colfn(i_ring, k_side, ring_count) -> col;
    bonefn(i_ring) -> bone spec; rad2: a second radius (elliptical: radii across, rad2 up)."""
    rings = []
    rng = random.Random(seed)
    n = len(pts)
    for i in range(n):
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)])
        u, w = frame_at(d, hint)
        ring = []
        for k in range(sides):
            ang = math.tau * k / sides
            r1 = radii[i] * (1.0 + jit * (rng.random() - 0.5))
            r2 = (rad2[i] if rad2 else radii[i]) * (1.0 + jit * (rng.random() - 0.5))
            co = pts[i] + u * math.cos(ang) * r1 + w * math.sin(ang) * r2
            ring.append(B.add(co, colfn(i, k, n), surf, grp, bonefn(i), part, a))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            B.face(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])
    if cap_end:
        e = rings[-1]
        B.face(*list(reversed(e)))
    if cap_start:
        B.face(*rings[0])
    return rings


def cone(B, base, tip, r, sides, col_base, col_tip, split, surf, grp, bone, part, a_tip=1.0, surf_tip=None):
    """A horn: a ring at the base, a ring at `split` along it (colour change: two rings there,
    hard), the tip."""
    d = tip - base
    u, w = frame_at(d)
    r0 = []
    r1 = []
    r2 = []
    mid = base + d * split
    rm = r * (1.0 - split) ** 0.8
    for k in range(sides):
        ang = math.tau * k / sides
        off = u * math.cos(ang) + w * math.sin(ang)
        r0.append(B.add(base + off * r, col_base, surf, grp, bone, part))
        r1.append(B.add(mid + off * rm, col_base, surf, grp, bone, part))
        r2.append(B.add(mid + off * rm, col_tip, surf_tip if surf_tip is not None else surf, grp, bone, part, a_tip))
    t = B.add(tip, col_tip, surf_tip if surf_tip is not None else surf, grp, bone, part, a_tip)
    for k in range(sides):
        k2 = (k + 1) % sides
        B.face(r0[k], r0[k2], r1[k2], r1[k])
        B.face(r2[k], r2[k2], t)


def tooth(B, base, tip, w, col, surf, grp, bone, part, across=None):
    """A small tooth: a flat-ish three-sided spike."""
    d = tip - base
    u, ww = frame_at(d, across if across is not None else Vector((1, 0, 0)))
    a = B.add(base + u * w, col, surf, grp, bone, part)
    b = B.add(base - u * w + ww * w * 0.6, col, surf, grp, bone, part)
    c = B.add(base - u * w - ww * w * 0.6, col, surf, grp, bone, part)
    t = B.add(tip, col, surf, grp, bone, part)
    B.face(a, b, t)
    B.face(b, c, t)
    B.face(c, a, t)


def sheet(B, rows, cols, fn, colfn, thick, surf, grp, bonefn, part, rim, out=None):
    """A thick curved plate: fn(s, t) -> outer point; the inner face offset back along its normal;
    hard rim quads."""
    P = [[fn(i / (rows - 1), j / (cols - 1)) for j in range(cols)] for i in range(rows)]
    N = []
    for i in range(rows):
        nr = []
        for j in range(cols):
            a1 = P[min(i + 1, rows - 1)][j] - P[max(i - 1, 0)][j]
            b1 = P[i][min(j + 1, cols - 1)] - P[i][max(j - 1, 0)]
            n = b1.cross(a1)
            nr.append(n.normalized() if n.length > 1e-8 else Vector((0, -1, 0)))
        N.append(nr)
    if out is not None and sum((N[i][j].dot(out) for i in range(rows) for j in range(cols))) < 0.0:
        N = [[-n for n in nr] for nr in N]
    front = [[B.add(P[i][j], colfn(i / (rows - 1), j / (cols - 1), True), surf, grp, bonefn(P[i][j]), part) for j in range(cols)] for i in range(rows)]
    bp = [[P[i][j] - N[i][j] * thick for j in range(cols)] for i in range(rows)]
    back = [[B.add(bp[i][j], colfn(i / (rows - 1), j / (cols - 1), False), surf, grp, bonefn(bp[i][j]), part) for j in range(cols)] for i in range(rows)]
    for i in range(rows - 1):
        for j in range(cols - 1):
            B.face(front[i][j], front[i][j + 1], front[i + 1][j + 1], front[i + 1][j])
            B.face(back[i][j], back[i + 1][j], back[i + 1][j + 1], back[i][j + 1])
    ring = [(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)] + [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)]
    rf = [B.add(P[i][j], rim, surf, grp, bonefn(P[i][j]), part) for i, j in ring]
    rb = [B.add(bp[i][j], rim, surf, grp, bonefn(bp[i][j]), part) for i, j in ring]
    for k in range(len(ring)):
        k2 = (k + 1) % len(ring)
        B.face(rf[k], rb[k], rb[k2], rf[k2])
    return P, N


def catmull(pts, t):
    """A point along a Catmull-Rom curve through pts (Vectors) at t 0..1."""
    n = len(pts) - 1
    f = max(0.0, min(0.9999, t)) * n
    i = int(f)
    u = f - i
    p0 = pts[max(i - 1, 0)]
    p1 = pts[i]
    p2 = pts[min(i + 1, n)]
    p3 = pts[min(i + 2, n)]
    return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u)


# --- the parts -----------------------------------------------------------------------------------

def build_brow(B):
    """The overhanging cream brow shell: two swept wings meeting over the middle (a notch there,
    where the pink muscle beak points down between them), each curling down and back at its
    outer end; under them the side maws."""
    for s in (-1, 1):
        sn = "R" if s > 0 else "L"
        front = [V((0.55 * s, 7.45, -5.35)), V((2.0 * s, 7.15, -5.75)), V((3.6 * s, 6.65, -5.55)), V((4.9 * s, 5.85, -4.75)), V((5.6 * s, 5.0, -3.7))]
        back = [V((0.6 * s, 8.75, -3.9)), V((2.1 * s, 8.85, -4.2)), V((3.7 * s, 8.45, -3.9)), V((5.0 * s, 7.6, -3.2)), V((5.7 * s, 6.5, -2.4))]

        def fn(si, ti, front=front, back=back, s=s):
            a = catmull(front, si)
            b = catmull(back, si)
            p = a.lerp(b, ti)
            # bulging outward (up and forward) in the middle of the band
            bul = math.sin(math.pi * ti) * (0.75 - 0.25 * si)
            p += Vector((0.15 * s * si, -0.35, 1.0)).normalized() * bul
            # the lower edge curled under
            p += Vector((0, 0.15, -0.35)) * (1.0 - sstep(0.0, 0.25, ti))
            return p

        def colfn(si, ti, outer):
            if not outer:
                return MUSCLE_DK
            h = noise.noise(Vector((si * 6.0, ti * 4.0, 2.0 + s)))
            c = mix(CREAM_SH, CREAM, 0.45 + 0.6 * ti + 0.2 * h)
            return mix(c, CREAM_DK, max(0.0, -h - 0.25) + (1.0 - sstep(0.0, 0.15, ti)) * 0.35)

        sheet(B, 7, 3, fn, colfn, 0.5, SURF_HUMAN, GV_FACE, lambda p: "chest", 1, CREAM_DK, V((0.0, 1.0, -0.8)))
        # the side maw under the wing: teeth hanging from under its lower edge, and a lower row
        for k in range(6):
            t = 0.38 + 0.11 * k
            a = catmull(front, t) + Vector((0, 0.35, -0.25))
            tip = a + Vector((0.05 * s, -0.05, -0.75 - 0.25 * math.sin(k * 1.7)))
            tooth(B, a, tip, 0.13, TOOTH, SURF_TOOTH, GV_FACE, "chest", 1)
    # the beak: a pink muscle ridge pointing down between the wings
    tip = V((0, 6.25, -6.0))
    pts = [V((0, 8.9, -4.3)), V((-0.75, 7.9, -5.0)), V((0.75, 7.9, -5.0)), V((0, 7.5, -4.4))]
    ids = [B.add(p, MUSCLE if i < 3 else MUSCLE_DK, SURF_SKIN, GV_FACE, "chest", 1) for i, p in enumerate(pts)]
    it = B.add(tip, MUSCLE_DK, SURF_SKIN, GV_FACE, "chest", 1)
    B.face(ids[0], ids[1], it)
    B.face(ids[0], it, ids[2])
    B.face(ids[1], ids[3], it)
    B.face(ids[2], it, ids[3])


def build_maws(B):
    """The central maw under the brow (teeth down from its upper edge, up from its lower lip), a
    smaller maw under it, long black-tipped mandible fangs hanging round them."""
    for k in range(9):
        x = -2.0 + 0.5 * k
        y = 6.55 - 0.18 * abs(x)
        z = -5.45 + 0.12 * abs(x)
        ln = 0.75 + 0.3 * math.cos(k * 2.3)
        tooth(B, V((x, y, z)), V((x * 0.95, y - ln, z - 0.12)), 0.14, TOOTH, SURF_TOOTH, GV_FACE, "chest", 1)
    for k in range(8):
        x = -1.75 + 0.5 * k
        y = 5.2 + 0.1 * abs(x)
        z = -5.25 + 0.1 * abs(x)
        tooth(B, V((x, y, z)), V((x, y + 0.6 + 0.15 * math.sin(k * 1.9), z - 0.1)), 0.13, TOOTH, SURF_TOOTH, GV_FACE, "maw", 1)
    for k in range(7):
        a = math.pi * (0.1 + 0.8 * k / 6.0)
        p = V((math.cos(a) * 0.95, 4.65 + math.sin(a) * 0.25, -5.25))
        tooth(B, p, p + V((0, -0.45, -0.05)), 0.1, TOOTH, SURF_TOOTH, GV_FACE, "maw", 1)
    # gum ridges along the maws' edges
    for y0, z0, half, bone in ((6.62, -5.3, 2.3, "chest"), (5.12, -5.1, 2.0, "maw")):
        pts = [V((x, y0 - 0.15 * abs(x), z0 + 0.12 * abs(x))) for x in [-half + 2 * half * k / 6 for k in range(7)]]
        tube(B, pts, [0.2] * 7, 3, lambda i, k, n: GUM, SURF_GUM, GV_FACE, lambda i, b=bone: b, 1, cap_end=False)
    # the mandible fangs: pink roots, black tips, curving down and in
    for s in (-1, 1):
        for x0, y0, z0, x1, y1, z1, bone in ((1.55, 5.5, -5.1, 1.2, 3.35, -5.95, "maw"), (2.9, 5.7, -4.75, 3.15, 3.6, -5.7, "maw"),
                                            (4.4, 5.6, -4.2, 4.9, 4.1, -5.0, "chest")):
            cone(B, V((x0 * s, y0, z0)), V((x1 * s, y1, z1)), 0.33, 5, MUSCLE_HI, TIP, 0.62, SURF_SKIN, GV_FACE, bone, 1, 0.5, SURF_CHITIN)


def build_spikes(B):
    """Cream horn spikes with black tips sticking up off the plates, and black rock spikes along
    the back's sides."""
    horns = [((4.6, 9.9, -1.2), (5.9, 14.6, -2.0), 0.48), ((3.0, 10.2, 0.5), (3.5, 13.4, 0.1), 0.38),
             ((1.5, 9.5, -2.5), (2.3, 12.6, -3.7), 0.36), ((-4.6, 10.1, -0.3), (-6.1, 14.0, -0.8), 0.45),
             ((-5.5, 9.1, 2.1), (-7.0, 12.2, 2.4), 0.38)]
    for b, t, r in horns:
        cone(B, V(b), V(t), r, 5, CREAM, TIP, 0.58, SURF_HUMAN, GV_SPIKES, "chest", 1, 0.5, SURF_CHITIN)
    for s in (-1, 1):
        for b, t, r in (((5.0, 8.4, 1.8), (6.6, 11.6, 3.0), 0.85), ((4.6, 8.2, 3.6), (6.0, 11.0, 5.6), 0.8),
                        ((3.6, 8.3, 5.0), (4.2, 10.4, 7.2), 0.65)):
            cone(B, V(mirror_x(b, s)), V(mirror_x(t, s)), r, 4, ROCK, ROCK_DK, 0.5, SURF_ROCK, GV_SPIKES, "chest", 1)


def build_stalk(B):
    """The stalk off the rear hump: flayed muscle with pale streaks, thick at its root, thinning
    up its length; the bulb: a pale brain-like mass (gyri in its colours and relief), a
    horizontal mouth on its front of yellow human teeth, pale lips pulled back off them."""
    pts = [V(STALK[0]), V((0, 9.2, 4.6)), V(STALK[1]), V((0, 11.2, 4.55)), V(STALK[2]), V((0, 12.65, 4.0)), V(STALK[3]), V((0, 13.6, 3.35))]
    radii = [1.55, 1.05, 0.76, 0.64, 0.6, 0.6, 0.66, 0.8]
    names = ["stalk1", "stalk2", "stalk3", "bulb"]
    seg_of = [0, 0, 1, 1, 2, 2, 3, 3]

    def bones(i):
        s = seg_of[i]
        if i == 0:
            return [("body", 0.75), ("stalk1", 0.25)]  # (its root rides the body: no tear at the collar)
        if i == 1:
            return [("body", 0.3), ("stalk1", 0.7)]
        if i in (2, 4, 6):  # (a joint: half each side)
            return [(names[s - 1], 0.5), (names[s], 0.5)]
        return names[s]

    def col(i, k, n):
        st = 0.5 + 0.5 * math.sin(k * 2.1 + i * 0.7)
        c = mix(MUSCLE, MUSCLE_HI, 0.3 + 0.3 * math.sin(k * 1.3 + i))
        return mix(c, STREAK, 0.45 * st * st)

    tube(B, pts, radii, 9, col, SURF_SKIN, GV_STALK, bones, 4, cap_end=False)
    # the bulb: an upright egg, gyri in its relief and colours
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=11, radius=1.0)
    c = V(BULB_C)
    me = bpy.data.meshes.new("bulb_tmp")
    bm.to_mesh(me)
    bm.free()
    base = len(B.v)
    mc = V(MOUTH)
    for v in me.vertices:
        d = v.co.copy()
        p = Vector((d.x * BULB_R[0], d.y * BULB_R[2], d.z * BULB_R[1] * (1.0 + 0.08 * d.z)))
        g = noise.noise(Vector((abs(d.x), d.y, d.z)) * 2.2 + Vector((4.0, 1.0, 7.0)))
        gyr = abs(g)
        if d.z > -0.6:
            p += d * (0.16 - 0.32 * gyr)
        w = c + p
        # the mouth: the front low on it pushed in
        md = w - mc
        m2 = Vector((md.x / 0.95, md.y / 0.6, md.z / 0.45)).length
        if m2 < 1.0 and d.y < -0.2:
            w = w + Vector((0, 0.4, 0)) * (1.0 - m2)
        if d.z > -0.6:
            col = mix(CREAM, CREAM_DK, sstep(0.0, 0.35, 0.3 - gyr))
            col = mix(col, (0.72, 0.56, 0.44), max(0.0, -d.z - 0.1) * 0.6)
            surf = SURF_HUMAN
        else:
            col = mix(MUSCLE, STREAK, 0.4)
            surf = SURF_SKIN
        B.add(w, col, surf, GV_BULB, "bulb", 4)
    for poly in me.polygons:
        B.face(*[base + i for i in poly.vertices])
    bpy.data.meshes.remove(me)
    # the mouth: a dark slot, two rows of square yellow teeth clenched, pale lips round it
    mx, my, mz = MOUTH
    slot = [V((-0.85, my + 0.3, mz + 0.18)), V((0.85, my + 0.3, mz + 0.18)), V((0.85, my - 0.3, mz + 0.18)), V((-0.85, my - 0.3, mz + 0.18))]
    ids = [B.add(p, MAW, SURF_SKIN, GV_BULB, "bulb", 4) for p in slot]
    B.face(ids[3], ids[2], ids[1], ids[0])
    for row, (yc, bone) in enumerate(((my + 0.13, "bulb"), (my - 0.13, "bulbjaw"))):
        for k in range(8):
            x = -0.7 + 0.2 * k
            zf = mz + 0.02 + 0.16 * (x / 0.8) ** 2
            hw = 0.088
            hh = 0.12
            q = [V((x - hw, yc - hh, zf)), V((x + hw, yc - hh, zf)), V((x + hw, yc + hh, zf)), V((x - hw, yc + hh, zf))]
            q = [p + Vector((0, 0.03 * math.cos(k * 1.7 + row), 0)) for p in q]
            tc = mix(YTOOTH, (0.95, 0.82, 0.45), 0.5 + 0.5 * math.sin(k * 2.9 + row))  # (each its own shade)
            ti = [B.add(p, tc, SURF_TOOTH, GV_BULB, bone, 4) for p in q]
            B.face(ti[3], ti[2], ti[1], ti[0])
    for k, (dy, bone) in enumerate(((0.32, "bulb"), (-0.32, "bulbjaw"))):
        pts = [V((x, my + dy + (0.05 if k == 0 else -0.05) * (1 - (x / 0.95) ** 2), mz - 0.02 + 0.2 * (x / 0.95) ** 2)) for x in [-0.98 + 1.96 * i / 6 for i in range(7)]]
        tube(B, pts, [0.11, 0.14, 0.15, 0.16, 0.15, 0.14, 0.11], 4, lambda i, kk, n: CREAM_SH, SURF_HUMAN, GV_BULB, lambda i, b=bone: b, 4, cap_end=False)


def build_ovipositor(B):
    """The pale horn-like ovipositor hanging under the middle of the body, curving forward to a
    pinkish, slightly open tip."""
    pts = [V(OVI[0]) + V((0, 0.6, 0.35)), V(OVI[0]), V(OVI[1]), V(OVI[2]), V(OVI[3])]
    radii = [0.85, 0.78, 0.55, 0.32, 0.12]
    names = ["ovi1", "ovi1", "ovi2", "ovi2", "ovi2"]

    def col(i, k, n):
        return mix(mix(CREAM, CREAM_SH, 0.5 + 0.5 * math.sin(k * 1.9)), (0.86, 0.55, 0.5), sstep(2.0, 4.0, i))

    tube(B, pts, radii, 7, col, SURF_HUMAN, GV_OVI, lambda i: names[i], 5)
    tip = V(OVI[3]) + V((0, -0.35, -0.12))
    tooth(B, V(OVI[3]), tip, 0.12, (0.6, 0.15, 0.15), SURF_SKIN, GV_OVI, "ovi2", 5)


def club_path(s):
    """The club's spine (-x side mirrored by s): a crescent of rock off the wrist, curving
    forward and in to a blunt point low in front."""
    pts = [(8.2, 6.6, -2.8), (8.9, 5.9, -5.0), (8.1, 5.0, -7.2), (6.3, 4.0, -8.8), (4.1, 3.1, -9.7), (1.8, 2.4, -10.0)]
    rv = [1.7, 2.2, 2.2, 1.9, 1.35, 0.45]  # up-down
    rh = [1.4, 1.8, 1.9, 1.65, 1.15, 0.4]  # across
    return [V(mirror_x(p, s)) for p in pts], rh, rv


def build_club(B, s, sn):
    """One HUGE black rock club: a lumpy faceted crescent (rings pushed in and out at random),
    near-black, lighter on the raised facets, thin ochre cracks; a crust of rock shards along its
    top edge. Rigid on its own bone (it breaks off whole: Swarm GRAPPLER CLAWS)."""
    pts, rh, rv = club_path(s)
    grp = GV_CLUB_R if s > 0 else GV_CLUB_L
    bone = "club." + sn
    # (resample the spine finer)
    sp = [catmull(pts, t / 10.0) for t in range(11)]
    rhs = [rh[min(int(t / 10.0 * 5), 5)] * (1 - (t / 10.0 * 5 % 1)) + rh[min(int(t / 10.0 * 5) + 1, 5)] * (t / 10.0 * 5 % 1) for t in range(11)]
    rvs = [rv[min(int(t / 10.0 * 5), 5)] * (1 - (t / 10.0 * 5 % 1)) + rv[min(int(t / 10.0 * 5) + 1, 5)] * (t / 10.0 * 5 % 1) for t in range(11)]
    rng = random.Random(41)
    sides = 8
    rings = []
    for i, c in enumerate(sp):
        d = sp[min(i + 1, 10)] - sp[max(i - 1, 0)]
        u, w = frame_at(d, Vector((0, 0, 1)))
        ring = []
        for k in range(sides):
            ang = math.tau * (k + 0.25 * (rng.random() - 0.5)) / sides
            bmp = 0.72 + 0.5 * rng.random()
            if i in (0, 10):
                bmp = 0.9
            co = c + (u * math.cos(ang) * rhs[i] + w * math.sin(ang) * rvs[i]) * bmp + d.normalized() * (rng.random() - 0.5) * 0.4
            # rock colour: raised facets lighter, a few ochre cracks
            crack = rng.random() < 0.06
            col = OCHRE if crack else (ROCK_HI if bmp > 1.05 else (ROCK if bmp > 0.85 else ROCK_DK))
            ring.append(B.add(co, col, SURF_ROCK, grp, bone, 3))
        rings.append(ring)
    for i in range(10):
        for k in range(sides):
            k2 = (k + 1) % sides
            B.face(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])
    # blunt end caps
    for e, back in ((0, 1), (10, 9)):
        d = (sp[e] - sp[back]).normalized()
        t = B.add(sp[e] + d * (0.8 if e == 0 else 0.35), ROCK_DK, SURF_ROCK, grp, bone, 3)
        for k in range(sides):
            k2 = (k + 1) % sides
            if e == 0:
                B.face(rings[e][k2], rings[e][k], t)
            else:
                B.face(rings[e][k], rings[e][k2], t)
    # the crust: rock shards jutting off the club's top and outer edge
    for t, out, up, ln in ((0.12, 0.3, 1.0, 2.2), (0.3, 0.6, 0.8, 1.9), (0.5, 0.8, 0.4, 1.4), (0.22, 1.0, -0.1, 1.3)):
        c = catmull(pts, t)
        r = rhs[int(t * 10)]
        b = c + Vector((s * out * r * 0.8, 0, up * r * 0.75))
        tip = b + Vector((s * out * 0.6, 0.25, up * 0.8)).normalized() * ln
        cone(B, b, tip, 0.65, 4, ROCK, ROCK_DK, 0.55, SURF_ROCK, grp, bone, 3)


def build_arm(B, s, sn):
    """The short thick arm off the shoulder to the club's wrist."""
    S = V(mirror_x(SHOULDER, s))
    W = V(mirror_x(WRIST, s))
    pts = [S, S.lerp(W, 0.5) + Vector((0.3 * s, 0, 0.25)), W]

    def col(i, k, n):
        return mix(MUSCLE, STREAK if k % 3 == 0 else MUSCLE_HI, 0.3 + 0.1 * i)

    rings = tube(B, pts, [1.35, 1.3, 1.15], 7, col, SURF_SKIN, GV_ARM_R if s > 0 else GV_ARM_L, lambda i, sn=sn: "arm." + sn, 2, cap_end=False)
    bone_outer(B, rings, pts, Vector((0.75 * s, 0.0, 0.66)), 0.0, 0.5, 1)


def leg_joints(key, s):
    L = LEGDEF[key[0]]
    H = VF(mirror_x(L["H"], s))
    F = V(mirror_x(L["F"], s))
    K0 = V(mirror_x(L["K"], s))
    axis = (K0 - F).normalized()
    A = F + axis * HOOF_H  # (the hoof's top: the ankle)
    la = (K0 - H).length
    lb = (A - K0).length
    pole = V(mirror_x(L["pole"], s))
    K = two_bone_ik(H, A, la, lb, pole)
    return H, K, A, F, la, lb, pole


def build_leg(B, key, s):
    """A splayed pillar leg (thick flayed thigh, the shin tapering) on a black hoof cap."""
    sn = "R" if s > 0 else "L"
    name = key + sn
    H, K, A, F, la, lb, pole = leg_joints(key, s)
    grp = GV_LEG + (0 if key == "F" else 1) + (2 if s > 0 else 0)
    part = 10 if key == "F" else 11
    pts = [H, H.lerp(K, 0.5), K, K.lerp(A, 0.5), A]
    radii = [1.5, 1.3, 1.1, 0.96, 0.86]
    bones = ["thigh." + name, "thigh." + name, [("thigh." + name, 0.5), ("shin." + name, 0.5)], "shin." + name, "shin." + name]

    def col(i, k, n):
        c = mix(MUSCLE, MUSCLE_HI, 0.25 + 0.25 * math.sin(k * 1.7 + i))
        c = mix(c, STREAK, 0.5 if (k + i) % 4 == 0 else 0.1)
        return mix(c, MUSCLE_DK, 0.25 * (i / 4.0))

    rings = tube(B, pts, radii, 6, col, SURF_SKIN, grp, lambda i: bones[i], part, cap_end=False)
    bone_outer(B, rings, pts, Vector((0.8 * s, 0.0, 0.6)), -0.1, 0.45, 1)
    # the hoof: a black cylinder cap, a little flared at the ground
    axis = (A - F).normalized()
    u, w = frame_at(axis, Vector((1, 0, 0)))
    rings = []
    for j, (h, r) in enumerate(((HOOF_H + 0.1, 0.92), (HOOF_H * 0.5, 1.0), (0.0, 1.1))):
        ring = []
        for k in range(7):
            ang = math.tau * k / 7
            co = F + axis * h + (u * math.cos(ang) + w * math.sin(ang)) * r
            co.z = max(co.z, 0.0) if j == 2 else co.z
            ring.append(B.add(co, HOOF if j else (0.14, 0.12, 0.11), SURF_CHITIN, grp, "hoof." + name, part, 0.5))
        rings.append(ring)
    for j in range(2):
        for k in range(7):
            k2 = (k + 1) % 7
            B.face(rings[j][k], rings[j][k2], rings[j + 1][k2], rings[j + 1][k])
    B.face(*list(reversed(rings[2])))


# --- the armature ------------------------------------------------------------------------------

def build_armature():
    ad = bpy.data.armatures.new("GrapplerRig")
    ob = bpy.data.objects.new("GrapplerRig", ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones

    def bone(name, h, t, parent=None, deform=True):
        b = eb.new(name)
        b.head = h
        b.tail = t
        b.roll = 0.0
        b.use_connect = False
        b.use_deform = deform
        if parent:
            b.parent = eb[parent]
        return b

    bone("root", V((0, 0, 0)), V((0, 0, -3)), deform=False)
    bone("body", VL(PIV_BODY), VL((0, 6.0, -2.5)), "root")
    bone("chest", VL(PIV_CHEST), VL((0, 7.6, -3.2)), "body")
    bone("maw", VL(MAW_HINGE), VL((0, 4.6, -5.0)), "chest")
    bone("stalk1", VL(STALK[0]), VL(STALK[1]), "body")
    bone("stalk2", VL(STALK[1]), VL(STALK[2]), "stalk1")
    bone("stalk3", VL(STALK[2]), VL(STALK[3]), "stalk2")
    bone("bulb", VL(STALK[3]), VL((0, 16.4, 2.9)), "stalk3")
    bone("bulbjaw", VL(BULB_JAW), VL((0, 13.6, 2.0)), "bulb")
    bone("ovi1", VL(OVI[0]), VL(OVI[1]), "body")
    bone("ovi2", VL(OVI[1]), VL(OVI[3]), "ovi1")
    for s, sn in ((-1, "L"), (1, "R")):
        S = VL(mirror_x(SHOULDER, s))
        W = VL(mirror_x(WRIST, s))
        bone("arm." + sn, S, W, "chest")
        pts, _, _ = club_path(s)
        bone("club." + sn, W, body_pt(pts[-1]), "arm." + sn)
        for key in ("F", "B"):
            H, K, A, F, la, lb, pole = leg_joints(key, s)
            name = key + sn
            bone("thigh." + name, H, K, "body")
            bone("shin." + name, K, A, "thigh." + name)
            bone("hoof." + name, A, F, "shin." + name)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob


DEFORM = None


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def body_weights(B, rng_body, arm):
    """The body surface's weights: the lower face on the maw, the stalk's root on stalk1, round
    the hips on the thighs, round the shoulders on the arms, the rest split between the body
    (low, rear) and the chest (high, front); smoothed over the mesh."""
    lo, hi = rng_body
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
    W = {}
    for i in range(lo, hi):
        p = B.v[i]
        gx, gy, gz = p.x, p.z - LIFT, uwz(p.y)
        ws = {}
        wm = sstep(6.2, 5.1, gy) * sstep(-2.3, -3.5, gz) * sstep(3.0, 1.8, abs(gx))
        if wm > 0:
            ws["maw"] = wm
        st = sstep(2.4, 1.0, _seg_dist(p, *bones["stalk1"])) * sstep(8.6, 10.0, gy) * 0.8
        if st > 0:
            ws["stalk1"] = st
        side = "R" if gx > 0 else "L"
        for key in ("F", "B"):
            h, t = bones["thigh." + key + side]
            wl = sstep(2.2, 0.9, (p - h).length) * 0.7
            if wl > 0:
                ws["thigh." + key + side] = wl
        h, t = bones["arm." + side]
        wa = sstep(2.0, 0.8, (p - h).length) * 0.6
        if wa > 0:
            ws["arm." + side] = wa
        rest = max(0.0, 1.0 - sum(ws.values()))
        # (the rear hump and the stalk's collar stay on the body: the chest arches about its own
        # middle, and the stalk rides the body)
        wc = min(1.0, sstep(5.4, 7.6, gy) * 0.75 * (1.0 - sstep(0.8, 3.2, gz)) + sstep(0.0, -3.0, gz) * 0.6)
        ws["chest"] = ws.get("chest", 0.0) + rest * wc
        ws["body"] = rest * (1.0 - wc) + 1e-4
        W[i] = ws
    nb = {i: set() for i in range(lo, hi)}
    for f in B.f:
        if f[0] < lo or f[0] >= hi:
            continue
        for k in range(len(f)):
            a, b = f[k], f[(k + 1) % len(f)]
            nb[a].add(b)
            nb[b].add(a)
    for _ in range(2):
        W2 = {}
        for i in range(lo, hi):
            tot = sum(W[i].values()) or 1.0
            acc = {n: w / tot * 0.5 for n, w in W[i].items()}
            ns = nb[i]
            for j in ns:
                tj = sum(W[j].values()) or 1.0
                for n, w in W[j].items():
                    acc[n] = acc.get(n, 0.0) + 0.5 * w / tj / max(len(ns), 1)
            W2[i] = acc
        W = W2
    out = {}
    for i, ws in W.items():
        top = sorted(ws.items(), key=lambda t: -t[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        out[i] = [(n, w / tot) for n, w in top if w / tot > 0.01]
    return out


def make_object(B, arm, body_w):
    me = bpy.data.meshes.new("Grappler")
    me.from_pydata([tuple(v) for v in B.v], [], B.f)
    me.validate()
    n = len(me.vertices)
    assert n == len(B.v), "validate() dropped vertices"
    # (faces wound outward, piece by piece: the game lights per vertex from these normals)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    assert len(me.vertices) == n
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", [c for col in B.col for c in col])
    pa = me.attributes.new("part", 'FLOAT', 'POINT')
    sa = me.attributes.new("surf", 'FLOAT', 'POINT')
    ga = me.attributes.new("grp", 'INT', 'POINT')
    ob = bpy.data.objects.new("Grappler", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    vg = {b.name: ob.vertex_groups.new(name=b.name) for b in arm.data.bones if b.use_deform}
    for i in range(n):
        b = B.bone[i]
        if b is None:
            ws = body_w[i]
        elif isinstance(b, list):
            ws = b
        else:
            ws = [(b, 1.0)]
        for name, w in ws:
            vg[name].add([i], w, 'REPLACE')
    pa.data.foreach_set("value", B.part)
    sa.data.foreach_set("value", B.surf)
    ga.data.foreach_set("value", B.grp)
    ob.data.materials.append(vatlib.vertex_colour_material())
    return ob


# --- the animation --------------------------------------------------------------------------

class Poser:
    """Every bone's rigid transform for a pose described in the creature's terms."""

    def __init__(self, arm):
        self.rig = vatlib.Rig(arm)
        self.bones = arm.data.bones
        self.legs = {}
        for s, sn in ((-1, "L"), (1, "R")):
            for key in ("F", "B"):
                H, K, A, F, la, lb, pole = leg_joints(key, s)
                self.legs[key + sn] = {"H": H, "K": K, "A": A, "F": F, "la": la, "lb": lb, "pole": pole, "side": s, "front": key == "F",
                                       "names": ["thigh." + key + sn, "shin." + key + sn, "hoof." + key + sn]}

    def head(self, name):
        return self.bones[name].head_local.copy()

    def pose(self, p):
        """p: body dx dy dz (m, Godot axes) pitch roll yaw; chest c_pitch c_yaw c_roll; maw (open,
        rad); breathe; stalk [(pitch, roll)] x 3 + bulb (b_pitch, b_roll), bulbjaw; ovi (pitch,
        roll); arms {L/R: (raise, out, roll, flex)}; feet {key: Godot position of the hoof's
        bottom, or None (rest)}, hoof_tilt {key: rad}."""
        R = self.rig
        R.reset()
        g = p.get
        piv = VL(PIV_BODY)
        Tb = Matrix.Translation(Vector((g("dx", 0.0), g("dz", 0.0), g("dy", 0.0)))) @ rot_about(piv, euler3(g("pitch", 0.0), g("yaw", 0.0), g("roll", 0.0)))
        br = g("breathe", 0.0)
        R.set("root", Matrix.Identity(4))
        R.set("body", Tb @ rot_about(piv, Matrix.Diagonal((1 + br, 1 + br * 0.5, 1 + br))))
        pc = VL(PIV_CHEST)
        Tc = Tb @ rot_about(pc, euler3(g("c_pitch", 0.0), g("c_yaw", 0.0), g("c_roll", 0.0)))
        R.set("chest", Tc @ rot_about(pc, Matrix.Diagonal((1 + br * 0.7, 1 + br * 0.4, 1 + br * 0.7))))
        R.set("maw", Tc @ rot_about(VL(MAW_HINGE), euler3(-g("maw", 0.0), 0, 0)))
        st = g("stalk", [(0.0, 0.0)] * 3)
        T = Tb
        for k, name in enumerate(("stalk1", "stalk2", "stalk3")):
            T = T @ rot_about(self.head(name), euler3(st[k][0], 0.0, st[k][1]))
            R.set(name, T)
        Tbu = T @ rot_about(self.head("bulb"), euler3(g("b_pitch", 0.0), g("b_yaw", 0.0), g("b_roll", 0.0)))
        R.set("bulb", Tbu)
        R.set("bulbjaw", Tbu @ rot_about(VL(BULB_JAW), euler3(-g("bulbjaw", 0.0), 0, 0)))
        ov = g("ovi", (0.0, 0.0))
        To = Tb @ rot_about(self.head("ovi1"), euler3(ov[0], 0.0, ov[1]))
        R.set("ovi1", To)
        R.set("ovi2", To @ rot_about(self.head("ovi2"), euler3(ov[0] * 1.3, 0.0, ov[1] * 1.3)))
        arms = g("arms", {})
        for s, sn in ((-1, "L"), (1, "R")):
            raise_, out, roll, flex = arms.get(sn, (0.0, 0.0, 0.0, 0.0))
            S = self.head("arm." + sn)
            W = self.head("club." + sn)
            pts, _, rv = club_path(s)
            low = [body_pt(p) - Vector((0, 0, 0.85 * r)) for p, r in zip(pts, rv)]
            for _ in range(60):
                Ta = Tc @ rot_about(S, euler3(raise_, out * s, roll * s))
                Tcl = Ta @ rot_about(W, euler3(flex, 0.0, 0.0))
                if min((Tcl @ q).z for q in low) >= 0.2:
                    break
                raise_ += 0.025  # (the club rests on the ground, never through it)
            R.set("arm." + sn, Ta)
            R.set("club." + sn, Tcl)
        feet = g("feet", {})
        tilt = g("hoof_tilt", {})
        for key, L in self.legs.items():
            R.set("root", Matrix.Identity(4))
            H = Tb @ L["H"]
            f = feet.get(key)
            Fp = V(f) if f is not None else L["F"]
            off = Fp - L["F"]
            ta = tilt.get(key, 0.0)
            Th = Matrix.Translation(off) @ rot_about(L["F"], Matrix.Rotation(ta, 3, 'X'))
            A = Th @ L["A"]
            pole = Tb.to_3x3() @ L["pole"]
            K = two_bone_ik(H, A, L["la"], L["lb"], pole)
            hint_r = (L["K"] - L["H"]).cross(L["A"] - L["K"])
            hint_r = hint_r.normalized() if hint_r.length > 1e-6 else Vector((1, 0, 0))
            hint_p = (K - H).cross(A - K)
            hint_p = hint_p.normalized() if hint_p.length > 1e-6 else Tb.to_3x3() @ hint_r
            R.set(L["names"][0], vatlib.frame(H, K, hint_p) @ vatlib.frame(L["H"], L["K"], hint_r).inverted())
            R.set(L["names"][1], vatlib.frame(K, A, hint_p) @ vatlib.frame(L["K"], L["A"], hint_r).inverted())
            R.set(L["names"][2], Th)
        return R


def rest_feet(P):
    return {k: None for k in P.legs}


def foot_at(P, key, dx=0.0, dy=0.0, dz=0.0):
    F = P.legs[key]["F"]
    return (F.x + dx, max(0.0, F.z + dy), F.y + dz)


def stalk_sway(t, amp=1.0, ph=0.0):
    """The stalk's segments swaying, each lagging the one below (rad: pitch, roll)."""
    out = []
    for k in range(3):
        out.append((amp * (0.05 * math.sin(t * 1.3 + ph - k * 0.6) - 0.02),
                    amp * (0.07 * math.sin(t * 0.9 + ph - k * 0.7) + 0.03 * math.sin(t * 2.3 - k))))
    return out


IDLE_T = 3.2


def pose_idle(P, u):
    w = math.tau * u
    br = 0.5 + 0.5 * math.sin(w)  # one slow heaving breath a cycle
    t = w
    maw = 0.06 + 0.12 * (0.5 + 0.5 * math.sin(2 * w + 0.4)) + 0.08 * bump(u, 0.62, 0.08)
    feet = rest_feet(P)
    k = bump(u, 0.75, 0.09)  # (a front foot shifted, set down again)
    feet["FL"] = foot_at(P, "FL", 0.0, 0.7 * k, -0.4 * k)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (0.05 * math.sin(w + sg) + 0.03 * math.sin(3 * w + sg * 2), 0.04 * math.sin(w * 2 + sg), 0.0,
                    0.12 * bump(u, 0.3 if sg > 0 else 0.55, 0.07))  # (a club flexed at the wrist now and then)
    return {"feet": feet, "dy": -0.1 + 0.18 * br, "breathe": 0.025 * br, "pitch": 0.01 * math.sin(w), "roll": 0.012 * math.sin(w + 0.7),
            "c_pitch": 0.02 * br, "c_yaw": 0.03 * math.sin(w), "maw": maw, "arms": arms,
            "stalk": stalk_sway(t, 1.6), "b_pitch": 0.08 * math.sin(t * 1.0 + 1.0), "b_yaw": 0.15 * math.sin(t * 1.0 - 0.6),
            "b_roll": 0.05 * math.sin(t * 2.0),
            "bulbjaw": 0.05 + 0.08 * max(0.0, math.sin(4 * w)) ** 2,  # (the teeth working, grinding)
            "ovi": (0.06 * math.sin(w + 0.4), 0.05 * math.sin(2 * w))}


# The gaits: in-place cycles, diagonal pairs (FL + BR, FR + BL), the feet sliding back at the
# body's speed while down. STRIDE (m a cycle), DUTY.
WALK = {"stride": 4.2, "duty": 0.6, "lift": 1.4, "period": 1.1}
CHARGE = {"stride": 9.0, "duty": 0.42, "lift": 1.9, "period": 0.78}
PLANT = {"FL": 0.0, "BR": 0.04, "FR": 0.5, "BL": 0.54}


def gait_feet(P, u, gt):
    feet = {}
    tilt = {}
    for key in P.legs:
        s = (u - PLANT[key]) % 1.0
        sw = gt["stride"]
        front = P.legs[key]["front"]
        # (the front pair under the clubs' reach: a shorter step, set back, swung out wide and low:
        # clipcheck_legs)
        z0 = 0.0
        if front:
            sw *= 0.6
            z0 = 0.25 * sw
        if s < gt["duty"]:
            k = s / gt["duty"]
            dz = z0 - sw * 0.5 + sw * k  # (Godot z: back +)
            feet[key] = foot_at(P, key, 0.0, 0.0, dz)
            tilt[key] = 0.0
        else:
            k = (s - gt["duty"]) / (1.0 - gt["duty"])
            e = smooth(k)
            dz = z0 + sw * 0.5 - sw * e
            h = gt["lift"] * (0.7 if front else 1.0) * math.sin(math.pi * k) ** 0.8
            side = P.legs[key]["side"]
            feet[key] = foot_at(P, key, (0.6 if front else -0.5) * side * math.sin(math.pi * k), h, dz)
            tilt[key] = 0.35 * math.sin(math.pi * k)
    return feet, tilt


def pose_walk(P, u):
    w = math.tau * u
    feet, tilt = gait_feet(P, u, WALK)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (0.06 + 0.05 * math.sin(w + (0 if sg > 0 else math.pi)), 0.05 * math.sin(w + sg), 0.04 * math.sin(w), 0.05 * math.sin(2 * w + sg))
    return {"feet": feet, "hoof_tilt": tilt, "dy": -0.15 + 0.22 * abs(math.sin(w)), "roll": 0.05 * math.sin(w), "pitch": 0.025 * math.cos(2 * w),
            "yaw": 0.03 * math.sin(w), "c_pitch": 0.03 * math.cos(2 * w), "c_roll": -0.03 * math.sin(w), "maw": 0.1 + 0.06 * math.sin(2 * w),
            "arms": arms, "stalk": [(0.04 * math.cos(2 * w - k * 0.8) - 0.03, 0.08 * math.sin(w - 0.6 - k * 0.7)) for k in range(3)],
            "b_pitch": 0.06 * math.cos(2 * w - 2.4), "b_roll": 0.06 * math.sin(w - 2.6), "bulbjaw": 0.06 + 0.07 * max(0.0, math.sin(3 * w)) ** 2,
            "ovi": (0.12 * math.cos(2 * w - 0.6), 0.1 * math.sin(w - 0.8))}


def pose_charge(P, u):
    """Low and driving: the body pitched forward, the clubs held forward and low like rams, the
    stalk swept back and whipping, the maws gaping."""
    w = math.tau * u
    feet, tilt = gait_feet(P, u, CHARGE)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (-0.12 + 0.08 * math.sin(w + (0 if sg > 0 else math.pi)), -0.04, 0.05 * math.sin(w), -0.1)
    return {"feet": feet, "hoof_tilt": tilt, "dy": -0.55 + 0.45 * abs(math.sin(w)), "dz": -0.3, "roll": 0.07 * math.sin(w),
            "pitch": -0.09 + 0.05 * math.cos(2 * w), "yaw": 0.04 * math.sin(w), "c_pitch": -0.04 + 0.04 * math.cos(2 * w),
            "c_roll": -0.05 * math.sin(w), "maw": 0.3 + 0.1 * math.sin(2 * w), "arms": arms,
            "stalk": [(-0.14 + 0.08 * math.cos(2 * w - 0.8 - k * 0.9), 0.12 * math.sin(w - 0.8 - k * 0.8)) for k in range(3)],
            "b_pitch": 0.1 * math.cos(2 * w - 3.0), "b_roll": 0.1 * math.sin(w - 3.0), "bulbjaw": 0.25 + 0.15 * math.sin(4 * w),
            "ovi": (0.25 + 0.15 * math.cos(2 * w - 0.6), 0.15 * math.sin(w - 1.0))}


PIN_T = 3.0


def pose_pin(P, u):
    """Braced over a downed machine: the clubs hooked down onto it in front, low, and hauling back
    on it - the body leaning back with each heave, the legs dug in, the maws working at it."""
    w = math.tau * u
    pull = max(0.0, math.sin(w)) ** 1.5
    feet = rest_feet(P)
    for key in feet:
        L = P.legs[key]
        feet[key] = foot_at(P, key, 0.5 * L["side"], 0.0, 0.6 if L["front"] else 1.0)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (-0.2 + 0.12 * pull + 0.03 * math.sin(3 * w + sg), -0.12 + 0.05 * pull, 0.0, -0.45 - 0.2 * pull)
    return {"feet": feet, "dy": -0.7 - 0.2 * pull, "dz": 0.4 * pull, "pitch": -0.08 + 0.09 * pull, "c_pitch": -0.12 + 0.12 * pull,
            "roll": 0.02 * math.sin(w * 2), "maw": 0.25 + 0.2 * (0.5 + 0.5 * math.sin(3 * w)), "arms": arms,
            "stalk": [(0.08 - 0.05 * pull - 0.02 * k, 0.05 * math.sin(w - k * 0.8)) for k in range(3)], "b_pitch": -0.15,
            "bulbjaw": 0.2 + 0.2 * max(0.0, math.sin(5 * w)), "ovi": (0.1 - 0.1 * pull, 0.0), "breathe": 0.02 * pull}


SWIPE_T = 0.95  # Swarm SWIPE_END
SWIPE_WIND = 0.42
SWIPE_STRIKE = 0.16


def pose_swipe(P, t, side):
    """The lateral swipe with the club on `side` (+1 the +x club): cocked back and out, the upper
    body wound away (the tell, 0.42 s), the wide flat sweep across its front, the recovery."""
    # (it arcs up over the brow and the other club as it crosses, and the other club is drawn
    # back out and up out of its way: clipcheck_swipe; the blow lands mid-sweep as before)
    if t < SWIPE_WIND:
        e = sstep(0.0, SWIPE_WIND, t)
        out, raise_, twist, flex, lean = 1.05 * e, 0.3 * e, -0.3 * e, 0.3 * e, 0.06 * e
    elif t < SWIPE_WIND + SWIPE_STRIKE:
        k = (t - SWIPE_WIND) / SWIPE_STRIKE
        k = k * k * (3 - 2 * k)
        out, raise_, twist, flex, lean = 1.05 - 1.9 * k, 0.3 + 0.6 * math.sin(math.pi * k) - 0.15 * k, -0.3 + 0.72 * k, 0.3 - 0.3 * k, 0.06 - 0.14 * k
    else:
        k = sstep(SWIPE_WIND + SWIPE_STRIKE, SWIPE_T, t)
        out, raise_, twist, flex, lean = -0.85 * (1 - k), 0.1 * (1 - k), 0.42 * (1 - k), 0.0, -0.08 * (1 - k)
    sn = "R" if side > 0 else "L"
    on = "L" if side > 0 else "R"
    clear = sstep(0.25, SWIPE_WIND, t) * (1.0 - sstep(SWIPE_WIND + SWIPE_STRIKE + 0.05, SWIPE_T, t))
    arms = {sn: (raise_, out, 0.15 * out, flex), on: (0.1 + 0.35 * clear, 0.6 * clear, 0.0, 0.2 * clear)}
    feet = rest_feet(P)
    fk = "F" + sn
    st = sstep(0.0, 0.35, t) - sstep(0.6, 0.9, t)
    feet[fk] = foot_at(P, fk, 0.5 * (1 if side > 0 else -1), 0.0, 0.8 * st)  # (braced back, out of the club's path)
    return {"feet": feet, "arms": arms, "c_yaw": twist * side, "yaw": 0.25 * twist * side, "c_pitch": lean, "dy": -0.25 * st,
            "roll": -0.04 * twist * side, "maw": 0.15 + 0.4 * sstep(0.3, 0.5, t) * (1 - sstep(0.6, 0.9, t)),
            "stalk": [(0.03 * k, -0.12 * twist * side * (1 + k * 0.4)) for k in range(3)], "b_roll": -0.15 * twist * side, "bulbjaw": 0.3 * st,
            "ovi": (0.1 * st, 0.2 * twist * side)}


def clipcheck_swipe(verbose=True):
    """Through every frame of swipe_r / swipe_l: the striking club's vertices inside the other club
    or the body and face (a ray's hit count, odd: inside). Prints each cycle's worst frame; returns
    the total of the worst frames."""
    from mathutils.bvhtree import BVHTree
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    polys = [list(pl.vertices) for pl in me.polygons]
    total = 0
    sc = bpy.context.scene
    for c in cycles_for_bake():
        if not c["name"].startswith("swipe"):
            continue
        mine = GV_CLUB_R if c["name"] == "swipe_r" else GV_CLUB_L
        other = GV_CLUB_L if mine == GV_CLUB_R else GV_CLUB_R
        test = [i for i in range(len(grp)) if grp[i] == mine]
        targets = {"club": [pl for pl in polys if all(grp[v] == other for v in pl)],
                   "body": [pl for pl in polys if all(grp[v] in (GV_BODY, GV_PLATES, GV_FACE) for v in pl)]}
        vatlib.use_action(arm, c["action"])
        worst = (0, -1, {})
        for k in range(c["frames"]):
            sc.frame_set(c["first"] + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            m2 = ev.to_mesh()
            co = [v.co.copy() for v in m2.vertices]
            ev.to_mesh_clear()
            hits = {}
            for name, pl in targets.items():
                bvh = BVHTree.FromPolygons(co, pl)
                n_in = 0
                for i in test:
                    o = co[i]
                    cnt = 0
                    d = Vector((0.0123, 0.0217, 1.0)).normalized()
                    for _ in range(12):
                        h = bvh.ray_cast(o, d, 200.0)
                        if h[0] is None:
                            break
                        cnt += 1
                        o = h[0] + d * 0.01
                    if cnt % 2 == 1:
                        n_in += 1
                hits[name] = n_in
            n = sum(hits.values())
            if n > worst[0]:
                worst = (n, k, hits)
        total += worst[0]
        if verbose:
            print("CLIPSWIPE %-8s worst frame %d: %d club vertices inside %s" % (c["name"], worst[1], worst[0], worst[2]))
    print("CLIPSWIPE total %d" % total)
    return total


SLAM_T = 2.0  # Swarm SLAM_END
SLAM_WIND = 1.2
SLAM_HIT = 1.2 + 0.2 * 0.7  # (the blow lands: Swarm _do_swing, Story._blow_tick)


def pose_slam(P, t):
    """The overhead slam: rearing up on its hind legs from ~0.1 s, the claws raised high and spread
    wide, cocked back at the wrists, the body arched back, straining and trembling (the tell,
    readable well before the blow); then both clubs brought down together in front of it (the
    impact at SLAM_HIT, the clubs in the dirt ~12 m ahead, the body pitched down over them), a
    shudder, and the recovery to the guard (a miss holds the impact frame: the game's)."""
    up = sstep(0.08, 0.75, t)
    trem = sstep(0.35, 0.6, t) * (1 - sstep(SLAM_WIND, SLAM_WIND + 0.05, t))
    tr = trem * (math.sin(t * math.tau * 7.0) * 0.6 + math.sin(t * math.tau * 11.0 + 1.0) * 0.4)
    down = sstep(SLAM_WIND, SLAM_HIT, t)
    down = down ** 1.6
    rec = sstep(1.55, SLAM_T, t)
    shud = bump(min(1.0, max(0.0, (t - SLAM_HIT) / 0.4)), 0.25, 0.25) if t > SLAM_HIT else 0.0
    hold = (1 - rec)
    # (raise: + the clubs up over its head; at the impact well down in front)
    raise_ = (1.35 * up + 0.04 * tr) * (1 - down) + (-0.22) * down * hold
    out = 0.3 * up * (1 - down) + 0.05 * down * hold
    flex = 0.55 * up * (1 - down) - 0.35 * down * hold
    pitch = (0.2 * up + 0.01 * tr) * (1 - down) - 0.16 * down * hold
    c_pitch = (0.24 * up + 0.015 * tr) * (1 - down) - 0.22 * down * hold
    dy = (0.9 * up) * (1 - down) - 0.75 * down * hold + 0.1 * shud
    dz = 0.7 * up * (1 - down) - 0.6 * down * hold
    feet = rest_feet(P)
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            fl = sstep(0.1, 0.5, t) * (1 - down)
            feet[key] = foot_at(P, key, 1.0 * L["side"] * fl, 0.45 * fl * (1 - down), 2.0 * fl)  # (stepped back and out from under the clubs)
        else:
            feet[key] = foot_at(P, key, 0.4 * L["side"] * up, 0.0, 0.6 * up * (1 - down))
    arms = {sn: (raise_, out, 0.0, flex) for sn in ("L", "R")}
    return {"feet": feet, "arms": arms, "pitch": pitch, "c_pitch": c_pitch, "dy": dy, "dz": dz, "roll": 0.012 * tr,
            "maw": 0.15 + 0.45 * up * (1 - down) + 0.3 * shud + 0.03 * tr, "breathe": 0.02 * up * (1 - down),
            "stalk": [(-0.12 * up * (1 - down) + 0.18 * down * hold - 0.02 * k + 0.01 * tr, 0.03 * tr) for k in range(3)],
            "b_pitch": -0.2 * up * (1 - down) + 0.2 * down * hold, "bulbjaw": 0.35 * up * (1 - down) + 0.2 * shud,
            "ovi": (-0.2 * up * (1 - down) + 0.25 * down * hold, 0.02 * tr)}


DEATH_T = 2.5


def pose_death(P, t):
    """Killed: a jerk, the clubs drop, the legs give (front, then back) and slide out, the body
    crashes onto its belly, the stalk flops over to one side and thrashes, legs kicking; then
    still, in the pose its corpses keep (BetaMeshes.grappler_dead builds them from the last frame)."""
    jerk = bump(min(1.0, t / 0.5), 0.3, 0.3)
    gf = sstep(0.12, 0.7, t)
    gb = sstep(0.35, 0.95, t)
    flat = sstep(0.6, 1.1, t)
    thr = sstep(0.9, 1.1, t) * (1.0 - sstep(1.8, 2.3, t))
    tt = t * math.tau
    feet = {}
    tilt = {}
    for key in P.legs:
        L = P.legs[key]
        side = L["side"]
        k = gf if L["front"] else gb
        ph = {"FL": 0.0, "FR": 2.1, "BL": 4.0, "BR": 1.1}[key]
        kick = thr * (0.6 if L["front"] else 1.0)
        feet[key] = foot_at(P, key, side * (2.4 * k + 0.4 * math.sin(tt * 2.3 + ph) * kick), 0.0 + 0.7 * max(0.0, math.sin(tt * 2.1 + ph)) * kick,
                            (0.9 if L["front"] else 1.4) * k + 0.8 * math.sin(tt * 1.9 + ph) * kick)
        tilt[key] = -0.9 * k * (1 if L["front"] else -1)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (0.25 * jerk - 0.12 * gf + 0.08 * math.sin(tt * 1.7 + sg) * thr, 0.35 * flat + 0.06 * math.sin(tt * 2.1 + sg) * thr, -0.1 * flat, -0.3 * gf)
    sl = 1.0 if True else -1.0
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms,
            "dy": 0.35 * jerk - 1.15 * gf - 1.6 * gb + 0.15 * math.sin(tt * 3.0) * thr, "dz": 0.4 * gf,
            "pitch": 0.08 * jerk - 0.12 * gf + 0.16 * gb + 0.02 * math.sin(tt * 2.0) * thr,
            "roll": 0.1 * flat * sl + 0.04 * math.sin(tt * 1.6) * thr, "yaw": 0.05 * flat,
            "c_pitch": 0.15 * jerk - 0.12 * flat + 0.03 * math.sin(tt * 2.4) * thr,
            "maw": 0.25 + 0.4 * jerk + 0.35 * thr * (0.5 + 0.5 * math.sin(tt * 3.3)) + 0.2 * flat,
            # (the stalk flops over to its side across the back, draped down onto the ground beside it)
            "stalk": [(0.12 * jerk - 0.12 * flat + 0.12 * math.sin(tt * 2.6 - k) * thr,
                       (0.62 - 0.1 * k) * flat * sl + 0.22 * math.sin(tt * 2.1 - k * 0.9) * thr) for k in range(3)],
            "b_pitch": -0.1 * flat, "b_roll": 0.35 * flat * sl, "bulbjaw": 0.35 * flat + 0.3 * thr * max(0.0, math.sin(tt * 4.0)),
            "ovi": (0.9 * gf, 0.4 * flat * sl + 0.2 * math.sin(tt * 2.5) * thr),
            "breathe": 0.03 * math.sin(tt * 4.0) * thr - 0.02 * flat}


# [name, pose fn, frames, fps, loop, duration (s, one-shots) or period (s, loops)]
CYCLES = [
    ("idle", pose_idle, 32, 10, True, IDLE_T),
    ("walk", pose_walk, 24, 0, True, WALK["period"]),
    ("charge", pose_charge, 20, 0, True, CHARGE["period"]),
    ("pin", pose_pin, 30, 10, True, PIN_T),
    ("swipe_r", lambda P, t: pose_swipe(P, t, 1.0), 29, 30, False, SWIPE_T),
    ("swipe_l", lambda P, t: pose_swipe(P, t, -1.0), 29, 30, False, SWIPE_T),
    ("slam", pose_slam, 61, 30, False, SLAM_T),
    ("death", pose_death, 51, 20, False, DEATH_T),
]


def author_actions(arm):
    P = Poser(arm)
    sc = bpy.context.scene
    first = 1
    for name, fn, n, fps, loop, dur in CYCLES:
        act = vatlib.new_action(arm, "G_" + name)
        for k in range(n + (1 if loop else 0)):
            arg = (k % n) / n if loop else dur * k / (n - 1)
            P.pose(fn(P, arg))
            P.rig.key(first + k)
        act["vat_first"] = first
        act["vat_frames"] = n
        act["vat_loop"] = loop
        act["vat_fps"] = fps
        act["vat_len"] = dur
        first += n + 8
        print("ACTION", name, n)
    sc.frame_start = 1
    sc.frame_end = first
    sc.render.fps = 30


def far_block():
    """Not built here: BetaMeshes.grappler_v2_far (boxes) - the pack has no far block."""


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lobes = body_lobes()
    me = build_body(lobes, 880)
    B = Builder()
    body_range = colour_body(me, lobes, B)
    nb = B.tris()
    build_brow(B)
    build_maws(B)
    nf = B.tris()
    build_spikes(B)
    ns = B.tris()
    build_stalk(B)
    nst = B.tris()
    build_ovipositor(B)
    for s, sn in ((-1, "L"), (1, "R")):
        build_arm(B, s, sn)
        build_club(B, s, sn)
        B.lift = False
        for key in ("F", "B"):
            build_leg(B, key, s)
        B.lift = True
    arm = build_armature()
    bw = body_weights(B, body_range, arm)
    make_object(B, arm, bw)
    print("MESH verts %d tris %d (body %d, face %d, spikes %d, stalk+bulb %d, rest %d)" % (len(B.v), B.tris(), nb, nf - nb, ns - nf, nst - ns, B.tris() - nst))
    author_actions(arm)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


def find():
    return bpy.data.objects["GrapplerRig"], bpy.data.objects["Grappler"]


def cycles_for_bake():
    out = []
    for name, fn, n, fps, loop, dur in CYCLES:
        act = bpy.data.actions["G_" + name]
        out.append({"name": name, "action": act, "frames": n, "fps": fps, "loop": loop, "first": int(act["vat_first"])})
    return out


def anchors(ob):
    """The vertex each arm's stump shrinks onto (a shoulder: the arm's first ring's nearest to
    its joint), Godot -x then +x (BetaMeshes.grappler_setup: g_anchor)."""
    out = []
    part = [d.value for d in ob.data.attributes["part"].data]
    for s in (-1, 1):
        S = VL(mirror_x(SHOULDER, s))
        best = min((i for i in range(len(part)) if abs(part[i] - 2.0) < 0.1 and ob.data.vertices[i].co.x * s > 0),
                   key=lambda i: (ob.data.vertices[i].co - S).length)
        out.append(best)
    return out


def bake(pack_dir):
    arm, ob = find()
    lens = {name: dur for name, fn, n, fps, loop, dur in CYCLES}
    info = vatlib.bake_vat(arm, ob, cycles_for_bake(), pack_dir,
                           {"len": lens, "walk_stride": WALK["stride"], "charge_stride": CHARGE["stride"], "death_t": DEATH_T,
                            "slam_hit": SLAM_HIT, "anchors": anchors(ob),
                            "note": "len: a loop's period / a one-shot's length (s); anchors: the arms' stump vertices (-x, +x)"})
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)


# --- review renders ---------------------------------------------------------------------------

def tsf_standin(at):
    """An 18 m TSF silhouette (grey blocks) for scale (as destroyer_v2.py's)."""
    bm = bmesh.new()
    parts = [((0, 0, 4.5), (3.0, 2.2, 9.0), 2.2), ((0, 0, 9.6), (5.0, 3.0, 2.2), 0.0), ((0, 0, 12.6), (5.4, 3.4, 4.2), 0.0),
             ((0, 0, 15.6), (1.6, 1.8, 1.8), 0.0), ((0, 0, 13.6), (2.2, 2.6, 2.6), 4.0), ((0, 0, 10.0), (1.4, 1.6, 6.0), 4.2),
             ((0, 0, 17.3), (1.2, 1.4, 1.4), 0.0)]
    for c, sz, off in parts:
        for sx in ((-1, 1) if off > 0 else (0,)):
            m = Matrix.Translation(at + Vector((c[0] + sx * off * (0.5 if sz[2] == 9.0 else 1.0), c[1], c[2]))) @ Matrix.Diagonal((sz[0], sz[1], sz[2], 1.0))
            bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    me = bpy.data.meshes.new("TSF_standin")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("TSF_standin", me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new("tsf")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.37, 0.4, 1)
    me.materials.append(mat)
    return ob


def tank_for_scale(at):
    """The Tank-class v2 (its .blend) beside it, for scale."""
    if not os.path.exists(TANK_BLEND):
        return []
    with bpy.data.libraries.load(TANK_BLEND, link=False) as (src, dst):
        dst.objects = [n for n in src.objects]
    out = []
    for o in dst.objects:
        if o is None:
            continue
        if o.type in ('MESH', 'ARMATURE'):
            bpy.context.scene.collection.objects.link(o)
            out.append(o)
    roots = [o for o in out if o.parent is None]
    for o in roots:
        o.location = o.location + at
    for o in out:
        if o.type == 'MESH' and o.parent is None and o.name.lower().startswith(("lod", "corpse", "hand")):
            o.hide_render = True
    print("TANK for scale:", [o.name for o in out])
    return out


def render(out_dir, only=None):
    os.makedirs(out_dir, exist_ok=True)
    arm, ob = find()
    cam = vatlib.setup_render((1000, 750), bg=(0.82, 0.82, 0.83))
    sc = bpy.context.scene
    if "Ground" not in bpy.data.objects:
        bpy.ops.mesh.primitive_plane_add(size=600, location=(0, 0, 0))
        gp = bpy.context.active_object
        gp.name = "Ground"
        gm = bpy.data.materials.new("ground")
        gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.72, 0.73, 1)
        gp.data.materials.append(gm)
    tgt = G(0, 7.0, -1.0)
    idle = bpy.data.actions["G_idle"]
    vatlib.use_action(arm, idle)
    sc.frame_set(int(idle["vat_first"]))
    views = {
        "ref_match": (G(15.0, 9.0, -40.0), 48, G(-0.6, 7.4, -1.0)),
        "front": (G(0, 8.0, -52), 40, tgt),
        "three_quarter": (G(-36, 16, -38), 40, tgt),
        "side": (G(-54, 8.0, 0.0), 38, tgt),
        "back_three_quarter": (G(34, 18, 40), 40, tgt),
        "top": (G(0.01, 70, 0.5), 40, G(0, 0, 0.5)),
        "face_closeup": (G(-5, 6.5, -21), 55, G(0, 6.4, -5.0)),
        "bulb_closeup": (G(-3.5, 14.2, -8.5), 62, G(0, 13.6, 2.4)),
    }
    for name, (eye, lens, t) in views.items():
        if only is not None and name not in only and "stills" not in only:
            continue
        vatlib.look_at(cam, eye, t, lens)
        vatlib.render_still(os.path.join(out_dir, "model_%s.png" % name))
    if only is None or "scale" in only or "stills" in only:
        tsf = tsf_standin(G(24.0, 0.0, 2.0))
        tank = tank_for_scale(G(-17.0, 0.0, -2.0))
        vatlib.look_at(cam, G(1.5, 9, -170), G(1.5, 9, 0), 40, ortho=60.0)
        vatlib.render_still(os.path.join(out_dir, "model_scale.png"))
        tsf.hide_render = True
        for o in tank:
            o.hide_render = True
    cam_side = (G(-34, 12, -30), G(0, 7.0, -2.0), 40)
    for name, fn, n, fps, loop, dur in CYCLES:
        if only is not None and name not in only:
            continue
        act = bpy.data.actions["G_" + name]
        vatlib.use_action(arm, act)
        d = os.path.join(out_dir, "frames_" + name)
        os.makedirs(d, exist_ok=True)
        vatlib.look_at(cam, *cam_side)
        for k in range(n):
            sc.frame_set(int(act["vat_first"]) + k)
            vatlib.render_still(os.path.join(d, "%03d.png" % k))
    print("RENDERED ->", out_dir)


def clipcheck_legs(verbose=True):
    """The Developer: "the Grappler's legs clip through his claws". Through every frame of every
    cycle: the legs' vertices inside a club (a ray's hit count, odd: inside) or inside an arm (within
    its radius of the posed arm bone). Prints each cycle's worst frame; returns the total of the
    worst frames."""
    from mathutils.bvhtree import BVHTree
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    polys = [list(pl.vertices) for pl in me.polygons]
    legs = [i for i in range(len(grp)) if GV_LEG <= grp[i] <= GV_LEG + 3]
    clubs = [pl for pl in polys if all(grp[v] in (GV_CLUB_L, GV_CLUB_R) for v in pl)]
    total = 0
    sc = bpy.context.scene
    d = Vector((0.0123, 0.0217, 1.0)).normalized()
    for c in cycles_for_bake():
        vatlib.use_action(arm, c["action"])
        worst = (0, -1, 0, 0)
        for k in range(c["frames"]):
            sc.frame_set(c["first"] + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            m2 = ev.to_mesh()
            co = [v.co.copy() for v in m2.vertices]
            ev.to_mesh_clear()
            bvh = BVHTree.FromPolygons(co, clubs)
            n_club = 0
            for i in legs:
                # (inside: behind the nearest club face, against its outward normal; the faces are
                # wound outward: make_object. A ray's hit count is fooled by the crust's open cones.)
                h = bvh.find_nearest(co[i], 2.5)
                if h[0] is not None and (co[i] - h[0]).dot(h[1]) < -0.02:
                    n_club += 1
            n_arm = 0
            for sn in ("L", "R"):
                pb = arm.pose.bones["arm." + sn]
                a = arm.matrix_world @ pb.head
                b = arm.matrix_world @ pb.tail
                n_arm += sum(1 for i in legs if _seg_dist(co[i], a, b) < 1.15)
            if n_club + n_arm > worst[0]:
                worst = (n_club + n_arm, k, n_club, n_arm)
        total += worst[0]
        if verbose:
            print("CLIPLEGS %-8s worst frame %3d: %d leg vertices inside the clubs (%d) / arms (%d)" % (c["name"], worst[1], worst[0], worst[2], worst[3]))
    print("CLIPLEGS total %d" % total)
    return total


STALK_SHOTS = {"idle": [0, 8, 16, 24], "walk": [0, 6, 12, 18], "charge": [0, 5, 10, 15], "pin": [0, 7, 15, 22],
               "swipe_r": [0, 12, 15, 28], "swipe_l": [12, 15], "slam": [0, 22, 36, 40, 45, 60], "death": [0, 15, 30, 50]}


def stalkcheck(out_dir=None):
    """The stalk's root against the body in every cycle: for each frame, how far the stalk's
    lowest ring stands off the body surface round it (its vertices' distance to the nearest body
    vertex: a gap opening shows as a jump), and (out_dir) a close-up of the root at STALK_SHOTS."""
    from mathutils.kdtree import KDTree
    arm, ob = find()
    me = ob.data
    part = [d.value for d in me.attributes["part"].data]
    grp = [d.value for d in me.attributes["grp"].data]
    body = [i for i in range(len(part)) if grp[i] in (GV_BODY, GV_PLATES) and part[i] < 4.5]
    root = VL(STALK[0])
    ring = sorted((i for i in range(len(part)) if grp[i] == GV_STALK), key=lambda i: (me.vertices[i].co - root).length)[:9]
    sc = bpy.context.scene
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
        cam = vatlib.setup_render((640, 480), bg=(0.82, 0.82, 0.83))
    worst = 0.0
    for c in cycles_for_bake():
        vatlib.use_action(arm, c["action"])
        cw = 0.0
        for k in range(c["frames"]):
            sc.frame_set(c["first"] + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            m2 = ev.to_mesh()
            co = [v.co.copy() for v in m2.vertices]
            ev.to_mesh_clear()
            kd = KDTree(len(body))
            for n, i in enumerate(body):
                kd.insert(co[i], n)
            kd.balance()
            gap = max(kd.find(co[i])[2] for i in ring)
            cw = max(cw, gap)
            if out_dir and k in STALK_SHOTS.get(c["name"], []):
                mid = sum((co[i] for i in ring), Vector()) / len(ring)
                vatlib.look_at(cam, mid + Vector((-7.5, 6.5, 3.0)), mid + Vector((0, 0, 0.6)), 45)
                vatlib.render_still(os.path.join(out_dir, "%s_%03d.png" % (c["name"], k)))
        worst = max(worst, cw)
        print("STALKROOT %-8s the root ring's worst stand-off from the body: %.2f m" % (c["name"], cw))
    print("STALKROOT worst %.2f m" % worst)
    return worst


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "build"
    if cmd == "build":
        build()
        if "--bake" in argv:
            bake(argv[argv.index("--bake") + 1])
        if "--render" in argv:
            i = argv.index("--render")
            render(argv[i + 1], argv[i + 2].split(",") if len(argv) > i + 2 and not argv[i + 2].startswith("--") else None)
    elif cmd == "render":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        render(argv[1], argv[2].split(",") if len(argv) > 2 else None)
    elif cmd == "bake":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        bake(argv[1])
    elif cmd == "clipcheck":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        clipcheck_swipe()
        clipcheck_legs()
    elif cmd == "clipswipe":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        clipcheck_swipe()
    elif cmd == "stalkcheck":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        stalkcheck(argv[1] if len(argv) > 1 else None)


main()
