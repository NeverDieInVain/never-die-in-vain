"""The Destroyer-class BETA, rebuilt in Blender (2026-10-12): a long, low, lobed, rock-like
SIX-LEGGED body under a streamlined crest shell (a bike / aero helmet), on a real hexapod
skeleton, with authored gaits baked to a vertex animation texture (VAT) for the swarm.

  blender -b --python tools/blender/destroyer_v2.py -- build            # model + rig + actions -> .blend
  blender -b --python tools/blender/destroyer_v2.py -- render <outdir> [cycle,cycle|none]
  blender -b --python tools/blender/destroyer_v2.py -- bake <packdir>   # the VAT pack (tools/vat_import.gd)
  blender -b --python tools/blender/destroyer_v2.py -- clipcheck        # anything poking through the crest?
  (any command: --blend <path> works on another .blend than the committed one)
  blender -b --python tools/blender/destroyer_crestcheck.py -- <blend>  # plates fighting / crossing?

(`build` also renders and bakes when given --render <dir> [cycles] / --bake <dir>.) The .blend lands
in docs/art/beta/blender/destroyer_v2.blend.

Authority: the anime Destroyer (docs/art/beta/refs/destroyer_ref_*.webp) and the Developer's
paint-over of the first v2 (docs/art/beta/refs/destroyer_paintover_dev.png): "the lore, they have 6
LEGS ... the crest is too splayed outwards, it's more STREAMLINED, like a BIKE HELMET". So: one
smooth swept-back shell hugging the front, a domed, bulbous middle with a pointed prow low at the
front, two panels a side lying flat along it, tucked in and overlapping like a helmet's (no
outward spikes); a long, low body, the lobed ochre back one rounded hump line from behind the shell
to the tail; six short legs (three pairs) set close under it so it hugs the ground. Earlier notes
kept: yellowy-brown/ochre bulging, knobbly, boulder-like lobes, wet dark-red flesh in the creases
and gaps; teal-green to bruised-purple chitin (the swarm shader paints the magenta-ringed spots on
vertex alpha 0.5); human lips and teeth peeking out from under the prow.

Later passes with the Developer (paint-overs docs/art/beta/refs/destroyer_paintover_front_dev*.png,
anime ref 2): angular lobed plates with ribbed tissue bands in the seams and a jagged crown of
triangular fins flaring up at the back; the front a downward V shield to a point near the ground,
the mouth behind it (pink lip corners peeking); about a TSF tall (CREST_SCALE, BODY_WIDE, BODY_LOW);
the crest an outer shell skirting the front legs, six short thick stubby legs, the pale weak-point
shoulders low under its front edges; nothing pokes through the crest in any frame (`clipcheck`).

v11 (2026-10-13), the Developer's Meshy model (models-inbox/destroyer-meshy.fbx: "it shows you the overall
size and scale of the creature including its crest") and paintings (art-inbox/destroyer), both only
measured / looked at, never imported: the crest redrawn as a narrow arrowhead of pointed leaves (a keeled
prow leaf, an upper and a lower leaf a side) rising to a crown of tips standing up over a hump behind it,
the prow a hooked beak; the legs set back, longer and ringed; flank shards; the paintings' sea-green and
magenta. Same in-game size, rig, cycles and budgets (docs/art/beta/vat_pipeline.md, v11).

v12 (2026-10-14), the Developer: "copy the destroyer mesh exactly; yes 6 legs"; at our 20.15 m height,
the reference's proportions (~35 x 23.5 m). The shape is the reference's, measured (never imported):
tools/blender/destroyer_ref_sample.py + tools/destroyer_ref_fit.py -> docs/art/beta/destroyer_ref_fit.json
(FIT): the crest's plates as point grids on its surface (the lens' two halves, an upper and a lower leaf
and a blade a side, each side its own), the body as spheres packing its volume, the six leg columns.
Built here: each plate our own closed slab on its grid (plate_grids, build_crest), the body our lobes
on the spheres (body_lobes), the rig's legs on the columns (LEGDEF per side), our face under the crest.

Gaits (authored here from animal gait timing, nothing downloaded). Legs FL FR ML MR HL HR (L = the
creature's left, +x), footfall phases as fractions of a stride:
  walk    a metachronal ripple, front to back down each side (eerie, gliding), the sides half a
          stride apart: FL 0, ML 1/6, HL 1/3, FR 1/2, MR 2/3, HR 5/6; duty .5
  trot    alternating tripods (FL MR HL / FR ML HR), duty .3
  gallop  the pair bound: the hind pair drives and slams down (HL .66, HR .71), the middle pair
          (.83, .88), the front pair (0, .05) - ba-da-dum - each foot down ~.17, then the long
          gathered suspension; the body pitches onto the front, drives up and off the ground. (The
          Destroyer's old bounding character, the Developer's favourite, kept: pairs landing close
          together, a big heave.)
The in-place cycles move each foot back at the body's speed while it's down: a cycle plays without
slip at its reference speed (STRIDE: metres per stride, Swarm._stride_rate's at that speed). Every
cycle's phase 0 is FL's plant, so the game's blends between them by speed line up.
"""
import json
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
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "destroyer_v2.blend")

# --- palette (game COLOR values: sRGB, alpha 0.5 = chitin) -----------------------------------
# (2026-10-13, the Developer's paintings art-inbox/destroyer 1.png / 2.png: a warmer, lighter tan
# body with umber creases; a sea-green crest washed magenta-purple toward its lower edges, the
# swarm shader painting its purple spots with orange-red centres and the fine streaks; dark
# green-black bristles; rows of dark green scale-shards on the flanks)
OCHRE = [(0.78, 0.56, 0.32), (0.68, 0.47, 0.26), (0.82, 0.62, 0.38), (0.62, 0.42, 0.23), (0.74, 0.52, 0.29)]
OCHRE_DARK = (0.38, 0.23, 0.11)
CREASE = (0.27, 0.06, 0.035)  # wet dark umber-red (the BETA family's wet creases, browner: the paintings)
CREASE2 = (0.2, 0.045, 0.03)
CORE = (0.24, 0.05, 0.035)
TOE = (0.24, 0.16, 0.09)
HAIR = (0.05, 0.075, 0.065)
SHARD = (0.1, 0.24, 0.2)  # the flank shards: dark green (SURF_RIDGE: the swarm shader keeps their colour)
SHARD2 = (0.07, 0.17, 0.15)
TEAL = (0.36, 0.56, 0.47)  # sea-green
TEAL2 = (0.44, 0.63, 0.54)
BRUISE = (0.55, 0.2, 0.56)  # magenta-purple
BRUISE2 = (0.27, 0.09, 0.3)
RIM = (0.15, 0.11, 0.15)
LIP = (0.6, 0.27, 0.26)
LIP_C = (0.76, 0.44, 0.41)  # (the lips' corners, pinker: what peeks out from behind the shield)
GUM = (0.74, 0.47, 0.46)
TOOTH = (0.7, 0.66, 0.55)
MOUTH = (0.12, 0.01, 0.02)

SURF_CHITIN, SURF_SKIN, SURF_RIDGE, SURF_ROCK, SURF_PLAIN, SURF_TOOTH, SURF_GUM, SURF_LIP, SURF_HUMAN = range(9)
# corpse damage groups (BetaMeshes D_*): legs D_LEG + pair * 2 + side (pair 0 front, 1 middle,
# 2 hind; side 0 -x, 1 +x)
D_BODY, D_FRILL, D_SPINE, D_FACES, D_LEG = 1, 2, 3, 4, 10

# --- the reference fit (v12) -------------------------------------------------------------------
# (v12, 2026-10-14, the Developer: "copy the destroyer mesh exactly; yes 6 legs"; the coordinator: at
# our 20.15 m height, the reference's proportions: ~36 x 23 m.) The shape comes from the Developer's
# Meshy model, measured (never imported: its triangles are not ours) by
# tools/blender/destroyer_ref_sample.py + tools/destroyer_ref_fit.py into FIT_PATH: the crest's plates
# as grids of points on the reference's surface (each plate built here as our own closed slab), the
# body as spheres packing the reference's volume (built here as lobes, voxel-remeshed and decimated
# as before), the legs' columns (the rig's joints). The reference is asymmetric: so is this.
FIT_PATH = os.path.join(ROOT, "docs", "art", "beta", "destroyer_ref_fit.json")
FIT = json.load(open(FIT_PATH))


def axis_y(z):
    """The fit's axis (the plates' outward directions are radial from it)."""
    zs, ys = FIT["axis_z"], FIT["axis_y"]
    if z <= zs[0]:
        return ys[0]
    for k in range(len(zs) - 1):
        if z <= zs[k + 1]:
            t = (z - zs[k]) / (zs[k + 1] - zs[k])
            return ys[k] + (ys[k + 1] - ys[k]) * t
    return ys[-1]


# --- the skeleton (Godot coordinates: x right, y up, z back; front -z) ------------------------
# Leg joints: hip (S), wrist / hock (W), toe (T), each side its own (the reference's legs are not
# mirror images); the knee is solved from the segment lengths and which way it bends (front and
# middle: back; hind: forward). parent: the spine bone it hangs from.


def _legdef():
    """From the fit's six leg columns (sorted front to back, -x before +x): the hip at the column's
    top under the body, the wrist at 1.6 m, the toe ahead of the foot (the reference's feet are blunt
    columns: the toe is the stride's pivot, 1 m forward of the foot's middle)."""
    legs = FIT["legs"]
    out = {}
    for pair, key in enumerate("FMH"):
        two = sorted(legs[pair * 2:pair * 2 + 2], key=lambda L: L["foot"][0])
        S, W, T = {}, {}, {}
        for side, L in ((-1, two[0]), (1, two[1])):
            col = L["column"]
            top = col[-1]
            lowc = [c for c in col if c[1] <= 2.0]
            w = lowc[-1] if lowc else col[0]
            S[side] = (top[0], top[1] + 0.6, top[2])
            W[side] = (w[0], 1.6, w[2])
            T[side] = (L["foot"][0], 0.15, L["foot"][2] - 1.0)
        d = max(math.dist(S[s], W[s]) for s in (-1, 1))
        out[key] = {"S": S, "W": W, "T": T, "la": 0.56 * d, "lb": 0.52 * d,
                    "pole": (0.5, 0.1, -0.9 if key == "H" else 0.9),
                    "parent": {"F": "chest", "M": "spine1", "H": "pelvis"}[key], "pair": pair}
    return out


LEGDEF = _legdef()
SPINE = {
    # (v12: the reference's body, 36 m: its back highest behind the crest (~16 m), a blunt rump at
    # z ~+17; the face under the crest's lens at z ~-10)
    "body": ((0, 9.0, 2.0), (0, 9.0, -2.0)),
    "pelvis": ((0, 9.0, 2.0), (0, 9.0, 12.5)),
    "tail1": ((0, 9.0, 13.5), (0, 8.6, 16.0)),
    "tail2": ((0, 8.6, 16.0), (0, 8.0, 17.6)),
    "spine1": ((0, 9.0, 2.0), (0, 9.4, -4.0)),
    "chest": ((0, 9.4, -4.0), (0, 8.2, -5.0)),
    "neck": ((0, 8.2, -5.0), (0, 6.6, -6.0)),
    "head": ((0, 6.6, -6.0), (0, 4.6, -8.4)),
    "jaw": ((0, 5.4, -5.8), (0, 4.6, -8.4)),
    "crest": ((0, 12.0, 2.0), (0, 12.6, -6.0)),
}
# The plates: the fit's, built in this order (the dome, the lens over the prow, last: it lies over
# the upper leaves' front tips); thickness (m) of each slab.
PLATE_THICK = {"dome": 0.8, "panelU": 0.6, "panelL": 0.55, "panelB": 0.35, "lensU": 0.5}  # (panelB: the low blades under the lower leaves, on their bone; lensU: the lens' belly behind the upper leaves' points, on the crest's)
PLATE_INFO = {}  # name.side -> its bone (head, tail) and hinge (point, axis): filled by build_crest

# Reference stride per gait (m per stride at its reference speed; Swarm._stride_rate's
# mix(9, 46, v / 56)): walk 6 m/s, trot 18 m/s, gallop 44 m/s.
STRIDE = {"walk": 12.96, "trot": 20.9, "gallop": 38.1}
LEGS = ["FL", "FR", "ML", "MR", "HL", "HR"]


def V(t):
    return G(*t)


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def sstep(a, b, x):
    return smooth((x - a) / (b - a))


def bump(u, c, w):
    """A smooth periodic bump centred on phase c, half-width w (u, c in cycles)."""
    d = (u - c + 0.5) % 1.0 - 0.5
    if abs(d) >= w:
        return 0.0
    return 0.5 + 0.5 * math.cos(math.pi * d / w)


def mix(a, b, t):
    return tuple(a[k] + (b[k] - a[k]) * t for k in range(3))


# --- mesh building ----------------------------------------------------------------------------

class Builder:
    """Vertices (Blender frame) and faces with per-vertex colour, part, surface, group, and either
    a rigid bone, ("near", body vertex) or None (weights worked out later)."""

    def __init__(self):
        self.v = []
        self.f = []
        self.col = []
        self.part = []
        self.surf = []
        self.grp = []
        self.bone = []
        # the crest's own levels of detail (triangles over these same vertices: tools/vat_import.gd
        # takes them in place of its grid clustering for the crest group)
        self.crest_lod = {"mid": [], "low": []}

    def add(self, co, col, surf, grp, bone, part=0, a=1.0):
        self.v.append(co.copy())
        self.col.append((col[0], col[1], col[2], a))
        self.surf.append(float(surf))
        self.grp.append(grp)
        self.bone.append(bone)
        self.part.append(float(part))
        return len(self.v) - 1

    def face(self, *idx):
        self.f.append(list(idx))


def _sphere_into(bm, centre, radii, rot, seed, amp, useg=14, vseg=9):
    m = Matrix.Translation(centre) @ rot.to_4x4() @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    ret = bmesh.ops.create_uvsphere(bm, u_segments=useg, v_segments=vseg, radius=1.0, matrix=m)
    off = Vector((seed * 3.17, seed * 1.91, seed * 2.43))
    for v in ret["verts"]:
        d = v.co - centre
        if d.length > 1e-6:
            n = noise.noise(v.co * 0.42 + off)
            v.co += d.normalized() * amp * n


def leg_joints(L, side):
    """Rest joints (Blender vectors) of a leg on `side` (+1: +x): each side its own (v12)."""
    S, W, T = V(L["S"][side]), V(L["W"][side]), V(L["T"][side])
    pole = V((L["pole"][0] * side, L["pole"][1], L["pole"][2]))
    E = two_bone_ik(S, W, L["la"], L["lb"], pole)
    return S, E, W, T, pole


class Lobe:
    def __init__(self, c, r, rot, kind, col, seed):
        self.c = c
        self.r = Vector(r)
        self.rot = rot
        self.kind = kind  # body / core / toe / flesh
        self.col = col
        self.seed = seed
        self.inv = (rot.to_4x4() @ Matrix.Diagonal((r[0], r[1], r[2], 1.0))).inverted()

    def q(self, p):
        return (self.inv.to_3x3() @ (p - self.c)).length


def plate_grids():
    """The fit's plates as Godot-frame point grids (each column from the plate's upper / inner edge)."""
    return [(p["name"], p["side"], [[Vector(q) for q in row] for row in p["grid"]]) for p in FIT["plates"]]


def _plates_bvh():
    """A BVH of the plates' outer faces (Blender frame): what the body is kept clear of."""
    from mathutils.bvhtree import BVHTree
    verts, faces = [], []
    for name, side, g in plate_grids():
        base = len(verts)
        rows, cols = len(g), len(g[0])
        verts += [V(tuple(q)) for row in g for q in row]
        for i in range(rows - 1):
            for j in range(cols - 1):
                faces.append((base + i * cols + j, base + i * cols + j + 1, base + (i + 1) * cols + j + 1, base + (i + 1) * cols + j))
    return BVHTree.FromPolygons(verts, faces)


BODY_CLEAR = 0.35  # (m) the body's least gap under a plate's inner face (its slab ~0.6 under its outer face)


def body_lobes():
    """The lobes of the body and legs (Blender frame): v12, the fit's spheres (the reference's volume
    less its crest), each kept BODY_CLEAR under the plates' inner faces; our face's lobes under the
    lens."""
    rng = random.Random(7)
    lobes = []
    I3 = Matrix.Identity(3)
    bvh = _plates_bvh()
    shrunk = 0
    for x, y, z, r in FIT["spheres"]:
        c = V((x, y, z))
        hit = bvh.find_nearest(c)
        if hit[0] is not None:
            room = hit[3] - 0.6 - BODY_CLEAR
            if room < r:
                shrunk += 1
                if room < 0.5:
                    continue
                r = room
        r = min(r, y + 0.1)  # (nothing below the ground)
        lobes.append(Lobe(c, (r, r, r * 0.95), I3, "body", rng.randrange(len(OCHRE)), len(lobes) + 1))
    # the legs' columns as measured (thick, ringed: a lobe at each height, a ring between), the feet
    for L in FIT["legs"]:
        col = L["column"]
        for k, (x, h, z, r) in enumerate(col):
            r = max(r, 1.05)
            c_ = V((x, max(h, r * 0.8), z))
            hit = bvh.find_nearest(c_)
            if hit[0] is not None:
                r = min(r, hit[3] - 0.7)  # (the legs: clear of the blades and leaves beside them)
            if h <= 3.6:
                r = max(r, 1.0)  # (the column itself always: the foot never left floating)
            if r < 0.6:
                continue
            lobes.append(Lobe(V((x, max(h, r * 0.8), z)), (r, r, min(r, 1.4) * 0.8), I3, "body", rng.randrange(len(OCHRE)), len(lobes) + 1))
        fx, _, fz = L["foot"]
        lobes.append(Lobe(V((fx, 0.75, fz)), (1.25, 1.25, 0.75), I3, "body", 3, len(lobes) + 1))
    # our face (the reference's is broken): under the crest behind the gap under the lens (the side
    # view's hole: hidden from the side by the leaves, seen from the front between them)
    for c, r in [((0, 7.2, -5.4), (2.6, 2.2, 2.2)), ((0, 6.0, -5.9), (2.0, 1.5, 1.4))]:
        lobes.append(Lobe(V(c), (r[0], r[2], r[1]), I3, "body", 1, len(lobes) + 1))
    print("BODY lobes %d (%d kept under the plates)" % (len(lobes), shrunk))
    return lobes


def build_body(lobes, target_tris):
    bm = bmesh.new()
    for lb in lobes:
        amp = 0.0 if lb.kind in ("core", "toe") else 0.12 * min(lb.r) ** 0.5  # (v12: the silhouette is the reference's)
        _sphere_into(bm, lb.c, lb.r, lb.rot, lb.seed, amp, 12 if lb.kind == "toe" else 16, 8 if lb.kind == "toe" else 11)
    me = bpy.data.meshes.new("body_src")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("body_src", me)
    bpy.context.scene.collection.objects.link(ob)
    rm = ob.modifiers.new("remesh", 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = 0.28
    rm.adaptivity = 0.0
    sm = ob.modifiers.new("smooth", 'SMOOTH')
    sm.factor = 0.5
    sm.iterations = 2
    dg = bpy.context.evaluated_depsgraph_get()
    hi = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    # knobbly: a little more noise along the normals at the remeshed resolution
    for v in hi.vertices:
        n = noise.noise(v.co * 0.9 + Vector((3.1, 7.7, 1.3)))
        v.co += v.normal * 0.1 * n
    ob2 = bpy.data.objects.new("body_hi", hi)
    bpy.context.scene.collection.objects.link(ob2)
    ntri = sum(len(p.vertices) - 2 for p in hi.polygons)
    dm = ob2.modifiers.new("dec", 'DECIMATE')
    dm.ratio = min(1.0, target_tris / max(ntri, 1))
    dg = bpy.context.evaluated_depsgraph_get()
    lo = bpy.data.meshes.new_from_object(ob2.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.objects.remove(ob2)
    print("BODY remeshed %d tris -> %d" % (ntri, sum(len(p.vertices) - 2 for p in lo.polygons)))
    return lo


def colour_body(me, lobes, B):
    """The decimated body into the builder, coloured by which lobe owns each vertex: ochre, lit
    from above, dark wet red where two lobes meet (the creases) and in the core's gaps."""
    base = len(B.v)
    for v in me.vertices:
        p = v.co
        qs = sorted(((lb.q(p), i) for i, lb in enumerate(lobes)), key=lambda t: t[0])
        q1, i1 = qs[0]
        q2 = qs[1][0]
        lb = lobes[i1]
        n = v.normal
        cr = 1.0 - sstep(0.0, 0.16, q2 - q1)
        if lb.kind == "toe":
            col = TOE
            surf = SURF_ROCK
        elif lb.kind == "core":
            col = CORE
            surf = SURF_SKIN
        elif lb.kind == "pale":
            h = noise.noise(p * 0.7 + Vector((5.0, 3.0, 1.0)))
            up = 0.6 + 0.4 * max(-1.0, min(1.0, n.z))
            col = mix((0.5, 0.36, 0.3), (0.86, 0.74, 0.64), up * (0.8 + 0.2 * h))
            col = mix(col, CREASE, (cr ** 1.4) * 0.85)
            surf = SURF_HUMAN
        elif lb.kind == "flesh":
            h = noise.noise(p * 0.6 + Vector((2.0, 1.0, 5.0)))
            col = mix(CREASE, (0.42, 0.06, 0.07), 0.35 + 0.35 * h) if n.z > -0.2 else CREASE2
            col = mix(col, CREASE2, cr)
            surf = SURF_SKIN
        else:
            c0 = OCHRE[lb.col]
            up = 0.55 + 0.45 * max(-1.0, min(1.0, n.z))
            col = tuple(OCHRE_DARK[k] + (c0[k] - OCHRE_DARK[k]) * up for k in range(3))
            if p.z < 2.0:  # (mud-dark low down)
                col = tuple(col[k] * (0.75 + 0.125 * p.z) for k in range(3))
            crc = CREASE if (i1 + qs[1][1]) % 3 else CREASE2
            col = mix(col, crc, cr ** 1.4)
            surf = SURF_SKIN
        B.add(p, col, surf, D_BODY, None)
    for poly in me.polygons:
        B.face(*[base + i for i in poly.vertices])
    return base, len(B.v)


def sheet(B, rows, cols, fn, col_fn, thick_fn, bone, grp, surf, a):
    """A thick curved plate: fn(s, t) -> point on its outer face, the inner face offset by the
    face's normal x thickness; separate rim quads so its edges read hard. s rows, t columns."""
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
    front = [[B.add(P[i][j], col_fn(i / (rows - 1), j / (cols - 1), True), surf, grp, bone, 0, a) for j in range(cols)] for i in range(rows)]
    backp = [[P[i][j] - N[i][j] * thick_fn(i / (rows - 1), j / (cols - 1)) for j in range(cols)] for i in range(rows)]
    back = [[B.add(backp[i][j], col_fn(i / (rows - 1), j / (cols - 1), False), surf, grp, bone, 0, a) for j in range(cols)] for i in range(rows)]
    for i in range(rows - 1):
        for j in range(cols - 1):
            B.face(front[i][j], front[i][j + 1], front[i + 1][j + 1], front[i + 1][j])
            B.face(back[i][j], back[i + 1][j], back[i + 1][j + 1], back[i][j + 1])
    ring = [(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)] + [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)]
    rf = [B.add(P[i][j], RIM, surf, grp, bone, 0, a) for i, j in ring]
    rb = [B.add(backp[i][j], RIM, surf, grp, bone, 0, a) for i, j in ring]
    n = len(ring)
    for k in range(n):
        k2 = (k + 1) % n
        B.face(rf[k], rb[k], rb[k2], rf[k2])
    return P


def _tri(B, ids, want):
    """A triangle wound so its normal faces along `want` (both sides of the crest are built from
    the same grids, mirrored: without this, one side's faces came out wound inward)."""
    a, b, c = (B.v[i] for i in ids)
    if (b - a).cross(c - a).dot(want) < 0.0:
        ids = (ids[0], ids[2], ids[1])
    B.face(*ids)
    return ids


def _farthest_hit(bvh, o, d, length):
    """The farthest distance along o + d t (0 < t < length) at which the ray meets bvh's surface
    (-1: none)."""
    far = -1.0
    t = 0.0
    while t < length:
        h = bvh.ray_cast(o + d * t, d, length - t)
        if h[0] is None:
            break
        t += h[3] + 1e-3
        far = t
    return far


PLATE_CLEAR = 0.14  # (m) the least gap between a plate and the plate it lies over
PUSH_CAP = 0.35  # (m) the most a plate is lifted: past that (fins crossing at the back) it stays the authored shape


def plate(B, rows, cols, fn, col_fn, thick, bone, grp, surf, a, out_fn, under=None, clear=PLATE_CLEAR, taper=None, keel=False):
    """An angular plate: fn(i, j) -> its outer face's point at row i, column j (Blender frame);
    out_fn(i, j): the way out there (the shell's normal: orients the faces). A closed slab: the
    outer face's facets each with their own vertices (flat-shaded: hard creases), the inner face
    `thick` behind it along the plate's own surface normal (the old one was pulled in toward the
    plate's middle, so near its ends and up its fins it lay in the outer face's own plane: two
    surfaces at one depth, flickering), a rim round its edge. Every face wound outward.
    under: a BVH of the plates already built (the ones this one lies over): wherever this one's
    inner face would come nearer than `clear` to them (or pass through them), it's lifted off
    along its normal. Returns the grids (positions, normals, vertex ids) for its seams and LODs."""
    P = [[fn(i, j) for j in range(cols)] for i in range(rows)]

    def normals(P):
        N = []
        for i in range(rows):
            nr = []
            for j in range(cols):
                a1 = P[min(i + 1, rows - 1)][j] - P[max(i - 1, 0)][j]
                b1 = P[i][min(j + 1, cols - 1)] - P[i][max(j - 1, 0)]
                n = a1.cross(b1)
                o = out_fn(i, j)
                n = n.normalized() if n.length > 1e-8 else o.copy()
                if n.dot(o) < 0.0:
                    n = -n
                if keel and (j == 0 or abs(P[i][j].x) < 1e-3):
                    # (the dome's keels, over the top and (the beak's) underneath: both halves
                    # share them, so the normal lies in the middle plane: the halves' inner faces
                    # meet there exactly, no slit, no two rims side by side fighting)
                    n = Vector((0.0, n.y, n.z)).normalized()
                nr.append(n)
            N.append(nr)
        return N

    N = normals(P)
    if under is not None:
        # Sampled over each quad of its inner face (not only at its corners: a flat facet spans a
        # curved plate below), the quad's corners lifted by what its worst sample needs; a few
        # rounds, as each lift turns the normals a little.
        reach = 5.0
        K = 4
        total = [[0.0] * cols for _ in range(rows)]
        for _ in range(4):
            push = [[0.0] * cols for _ in range(rows)]
            for i in range(rows - 1):
                for j in range(cols - 1):
                    need = 0.0
                    for ka in range(K + 1):
                        for kb in range(K + 1):
                            u, v = ka / K, kb / K
                            p = (P[i][j] * (1 - u) * (1 - v) + P[i + 1][j] * u * (1 - v) + P[i][j + 1] * (1 - u) * v + P[i + 1][j + 1] * u * v)
                            n = (N[i][j] * (1 - u) * (1 - v) + N[i + 1][j] * u * (1 - v) + N[i][j + 1] * (1 - u) * v + N[i + 1][j + 1] * u * v).normalized()
                            o = p - n * (thick + reach)
                            h = _farthest_hit(under, o, n, reach + thick + 0.3)  # (only what it would cut into: not a fin overhanging it)
                            if h > reach - clear:
                                need = max(need, h - (reach - clear) + 0.02)
                    for i2, j2 in ((i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)):
                        push[i2][j2] = max(push[i2][j2], need)
            if max(max(r) for r in push) < 0.01:
                break
            # (eased into the neighbours: no kinks where one point was lifted)
            push = [[max(push[i][j], 0.5 * max(push[i2][j2] for i2 in (max(i - 1, 0), i, min(i + 1, rows - 1))
                                                for j2 in (max(j - 1, 0), j, min(j + 1, cols - 1))))
                     for j in range(cols)] for i in range(rows)]
            push = [[min(push[i][j], max(0.0, PUSH_CAP - total[i][j])) for j in range(cols)] for i in range(rows)]
            total = [[total[i][j] + push[i][j] for j in range(cols)] for i in range(rows)]
            P = [[P[i][j] + N[i][j] * push[i][j] for j in range(cols)] for i in range(rows)]
            N = normals(P)
    tk = [thick * (taper(i / (rows - 1)) if taper else 1.0) for i in range(rows)]
    # (behind the outer face along its normal, and drawn in toward the plate's middle as the old
    # one was: the rims bevelled, the plates reading as tapered blades, not slabs)
    cen0 = Vector((0, 0, 0))
    for row in P:
        for q in row:
            cen0 += q
    cen0 /= rows * cols

    def _in(i, j):
        n = N[i][j]
        d = cen0 - P[i][j]
        d -= n * d.dot(n)
        d = d.normalized() if d.length > 1e-6 else d
        if keel and (j == 0 or abs(P[i][j].x) < 1e-3):
            d = Vector((0.0, 0.0, 0.0))  # (straight in under the keel: the two halves' inner edges meet)
        return P[i][j] - n * (0.6 * tk[i]) + d * (0.5 * tk[i])
    inner = [[_in(i, j) for j in range(cols)] for i in range(rows)]
    outer_id = [[None] * cols for _ in range(rows)]
    for i in range(rows - 1):
        for j in range(cols - 1):
            q = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            want = N[i][j] + N[i][j + 1] + N[i + 1][j + 1] + N[i + 1][j]
            col = col_fn((i + 0.5) / (rows - 1), (j + 0.5) / (cols - 1))
            # each quad split into two facets along its diagonal (a crease of its own)
            for tri in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                ids = [B.add(P[r][c], col, surf, grp, bone, 0, a) for r, c in tri]
                for (r, c), vid in zip(tri, ids):
                    if outer_id[r][c] is None:
                        outer_id[r][c] = vid
                _tri(B, ids, want)
    ii = [[B.add(inner[i][j], mix(BRUISE2, TEAL, 0.25), surf, grp, bone, 0, a) for j in range(cols)] for i in range(rows)]
    for i in range(rows - 1):
        for j in range(cols - 1):
            want = -(N[i][j] + N[i][j + 1] + N[i + 1][j + 1] + N[i + 1][j])
            _tri(B, (ii[i][j], ii[i][j + 1], ii[i + 1][j + 1]), want)
            _tri(B, (ii[i][j], ii[i + 1][j + 1], ii[i + 1][j]), want)
    ring = [(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)] + [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)]
    cen = Vector((0, 0, 0))
    for row in P:
        for q in row:
            cen += q
    cen /= rows * cols
    rf = [B.add(P[i][j], RIM, surf, grp, bone, 0, a) for i, j in ring]
    rb = [B.add(inner[i][j], RIM, surf, grp, bone, 0, a) for i, j in ring]
    n = len(ring)
    for k in range(n):
        k2 = (k + 1) % n
        (i1, j1), (i2, j2) = ring[k], ring[k2]
        mid = (P[i1][j1] + P[i2][j2] + inner[i1][j1] + inner[i2][j2]) * 0.25
        edge = P[i2][j2] - P[i1][j1]
        nn = N[i1][j1] + N[i2][j2]
        side = edge.cross(nn)  # (in the plate's surface, across its edge)
        if side.dot(mid - cen) < 0.0:
            side = -side
        _tri(B, (rf[k], rb[k], rb[k2]), side)
        _tri(B, (rf[k], rb[k2], rf[k2]), side)
    return {"P": P, "N": N, "inner": inner, "outer_id": outer_id, "inner_id": ii, "rows": rows, "cols": cols}


def plate_lod(B, pl, rows_keep, cols_keep, back):
    """A plate's level of detail over its own vertices: its outer face on a coarser grid (rows /
    columns kept from its own), with (back) or without its inner face; no rims, no seam tissue.
    Returns triangles (vertex triples)."""
    tris = []
    O, I, N = pl["outer_id"], pl["inner_id"], pl["N"]
    for a in range(len(rows_keep) - 1):
        for b in range(len(cols_keep) - 1):
            i0, i1 = rows_keep[a], rows_keep[a + 1]
            j0, j1 = cols_keep[b], cols_keep[b + 1]
            want = N[i0][j0] + N[i1][j1]
            for grid, w in ((O, want),) + (((I, -want),) if back else ()):
                for t in ((grid[i0][j0], grid[i0][j1], grid[i1][j1]), (grid[i0][j0], grid[i1][j1], grid[i1][j0])):
                    p0, p1, p2 = (B.v[q] for q in t)
                    tris.append(t if (p1 - p0).cross(p2 - p0).dot(w) >= 0.0 else (t[0], t[2], t[1]))
    return tris


# (m) each plate's edges drawn in (first column, last column): where two plates meet at a crease
# enough that their slabs keep apart; a free edge (the silhouette's) hardly
EDGE_INSET = {"dome": (0.0, 0.2), "panelU": (0.2, 0.2), "panelL": (0.2, 0.06), "panelB": (0.2, 0.1), "lensU": (0.2, 0.15)}
# (m) each leaf's upper / inner edge (its first column) rolled under the plate lying over it there
# (the lens over the upper leaves' points, the upper leaves over the lower, those over the blades,
# the two upper leaves meeting down the middle behind the lens): toward the axis, under that plate's
# slab, so the two never lie side by side in one surface (they crossed and z-fought at every seam)
EDGE_TUCK = {"dome": 0.0, "panelU": 0.0, "panelL": 0.0, "panelB": 0.0, "lensU": 0.0}  # (off: the shared rows keep the seams apart)
LEG_CLEAR_Z = -7.5  # (local z: behind this the front legs swing under the leaves)
TIP_WIDTH = 0.7  # (m) a leaf's point kept this wide: a collapsed row's outer and inner faces met (z-fighting)


def build_crest(B):
    """The crest (v12): the fit's plates, each our own closed slab on the reference's surface: the
    prow lens' two halves (the dome, keeled), an upper and a lower leaf a side (each side its own,
    as the reference). Every face wound outward; each plate's own levels of detail; the hinges
    along each leaf's upper / inner edge (PLATE_INFO, for the armature and the Poser)."""
    for name, side, g in plate_grids():
        rows, cols = len(g), len(g[0])
        Gp = [[q.copy() for q in row] for row in g]
        # (the dome's rear point, collapsed to one: dropped, its last full row the end)
        if name == "dome" and (Gp[-1][0] - Gp[-1][-1]).length < 0.05:
            Gp = Gp[:-1]
            rows -= 1
        for row in Gp:
            for (a, b), ins in zip(((0, 1), (len(row) - 1, len(row) - 2)), EDGE_INSET[name]):
                if name == "dome" and abs(row[a].x) < 1e-3:
                    continue  # (a keel: the other half meets it exactly)
                d = row[b] - row[a]
                if ins > 0 and d.length > 1e-4:
                    row[a] = row[a] + d.normalized() * min(ins, 0.35 * d.length)
            if EDGE_TUCK[name] > 0:
                q = row[0]
                rad = q - Vector((0.0, axis_y(q.z), q.z))
                if rad.length > 1e-4:
                    row[0] = q - rad.normalized() * min(EDGE_TUCK[name], 0.35 * rad.length)
        # (the lower leaves' and blades' lowest edges over the front legs (z > LEG_CLEAR_Z) kept up
        # off them: the reference's drape down beside the legs, which swing into them in the gallop)
        if name in ("panelL", "panelB"):
            floor_y = {"panelL": 6.4, "panelB": 3.2}[name]
            for row in Gp:
                for q in row:
                    if q.z > LEG_CLEAR_Z and abs(q.x) > 5.0 and q.y < floor_y:
                        q.y = floor_y
        # (a leaf's point (a row collapsed, or nearly): spread across to TIP_WIDTH, along the row
        # next to it, so its slab keeps its thickness to the end)
        for i, row in enumerate(Gp):
            w = (row[0] - row[-1]).length
            if w < TIP_WIDTH and name != "dome":
                ref = Gp[i - 1] if i > 0 else Gp[i + 1]
                across = (ref[-1] - ref[0])
                across = across.normalized() if across.length > 1e-6 else Vector((1, 0, 0))
                mid = sum(row, Vector((0, 0, 0))) / cols
                for j in range(cols):
                    row[j] = mid + across * TIP_WIDTH * (j / (cols - 1) - 0.5)

        def pt(i, j, Gp=Gp):
            return V(tuple(Gp[i][j]))

        def out_fn(i, j, Gp=Gp):
            q = Gp[i][j]
            d = q - Vector((0.0, axis_y(q.z), q.z))
            d = d.normalized() if d.length > 1e-6 else Vector((0, 1, 0))
            return V(tuple(d))

        def colf(s, u, name=name, side=side):
            # (the paintings: sea-green, washed magenta-purple toward each leaf's lower edge and its
            # front point (the dome: toward its underside and the beak); the swarm shader reads the
            # purple wash from these and paints the spots and streaks on top)
            h = noise.noise(Vector((s * 3.0 + side, u * 3.0, 1.7 if name == "dome" else 2.9)))
            if name == "dome":
                g_ = max(0.0, min(1.0, -0.15 + 0.75 * u + 0.25 * (1 - s) * u + 0.25 * h))
                return mix(TEAL2 if s > 0.3 else TEAL, BRUISE, g_)
            g_ = max(0.0, min(1.0, -0.05 + 0.6 * u ** 1.5 + 0.25 * (1.0 - sstep(0.0, 0.3, s)) + 0.25 * h))
            return mix(TEAL, BRUISE, g_)

        sn = "L" if side > 0 else "R"
        bone = "crest" if name in ("dome", "lensU") else "%s.%s" % ("panelL" if name == "panelB" else name, sn)
        pl = plate(B, rows, cols, pt, colf, PLATE_THICK[name], bone, D_FRILL, SURF_ROCK, 0.5, out_fn, None,
                   taper=(lambda s: 0.35 + 0.65 * sstep(0.0, 0.25, s)) if name == "dome" else None, keel=name == "dome")
        mid_rows = sorted(set(list(range(0, rows - 1, 2)) + [rows - 1]))
        mid_cols = sorted({0, cols // 2, cols - 1}) if cols > 3 else list(range(cols))
        low_rows = sorted({0, rows // 3, (2 * rows) // 3, rows - 1})
        low_cols = sorted({0, cols // 2, cols - 1}) if name == "dome" else [0, cols - 1]
        B.crest_lod["mid"] += plate_lod(B, pl, mid_rows, mid_cols, True)
        B.crest_lod["low"] += plate_lod(B, pl, low_rows, low_cols, False)
        P = pl["P"]
        mc = cols // 2
        PLATE_INFO["%s.%s" % (name, sn)] = {"bone": (P[0][mc].copy(), P[rows - 1][mc].copy()),
                                            "hinge": (P[1][0].copy(), (P[rows - 2][0] - P[1][0]).normalized())}


def _nearest_on(pts, p):
    """The nearest point to p on the polyline pts."""
    best = pts[0]
    bd = (p - best).length
    for a, b in zip(pts, pts[1:]):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
        q = a + ab * t
        if (p - q).length < bd:
            best, bd = q, (p - q).length
    return best.copy()


def _bvh(B, faces):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons(B.v, faces)


def build_mouth(B):
    """Under the shell's prow: a human fold of lips over rows of human teeth."""
    def VM(t):
        return V((t[0], t[1] + 3.9, t[2] + 11.6))  # (v12: the face at z ~-7.2, ~5.5 m up, between the lower leaves, over the blades)

    def tube(path, radii, segs, col, surf, bone):
        rings = []
        for k, (p, r) in enumerate(zip(path, radii)):
            d = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
            a = d.cross(Vector((0, 0, 1))).normalized()
            b = a.cross(d).normalized()
            ring = []
            for s in range(segs):
                ang = math.tau * s / segs
                ring.append(B.add(p + (a * math.cos(ang) + b * math.sin(ang)) * r, col, surf, D_FACES, bone))
            rings.append(ring)
        for k in range(len(rings) - 1):
            for s in range(segs):
                s2 = (s + 1) % segs
                B.face(rings[k][s], rings[k][s2], rings[k + 1][s2], rings[k + 1][s])
        for ring in (rings[0], rings[-1]):
            B.face(*ring)

    def lip_path(y, z, w, sag):
        pts = []
        for k in range(9):
            u = k / 8 * 2 - 1
            # (the corners drawn out wide and down: below the shield's lower edges, the only part
            # of the mouth that peeks out from behind it)
            pts.append(VM((u * w, y - sag * (1 - u * u) + 0.22 * u * u - 0.3 * u ** 4, z + 0.8 * u * u - 1.2 * u ** 4)))  # (v12: the corners droop less: the blades are close under)
        return pts

    tube(lip_path(2.95, -18.8, 2.4, -0.12), [0.62, 0.5, 0.34, 0.37, 0.38, 0.37, 0.34, 0.5, 0.62], 6, LIP_C, SURF_LIP, "head")
    tube(lip_path(1.65, -18.4, 2.2, 0.16), [0.66, 0.55, 0.42, 0.47, 0.48, 0.47, 0.42, 0.55, 0.66], 6, LIP_C, SURF_LIP, "jaw")
    for y0, y1, z, bone in ((2.85, 2.4, -18.5, "head"), (1.8, 2.15, -18.1, "jaw")):
        g = [B.add(VM((x, y0, z + 0.22 * (x / 2.0) ** 2)), GUM, SURF_GUM, D_FACES, bone) for x in (-2.0, -1.0, 0, 1.0, 2.0)]
        g2 = [B.add(VM((x, y1, z + 0.35 + 0.22 * (x / 2.0) ** 2)), GUM, SURF_GUM, D_FACES, bone) for x in (-2.0, -1.0, 0, 1.0, 2.0)]
        for j in range(4):
            B.face(g[j], g[j + 1], g2[j + 1], g2[j])
    ins = [B.add(VM(p), MOUTH, SURF_SKIN, D_FACES, b) for p, b in (((-1.9, 2.6, -18.0), "head"), ((1.9, 2.6, -18.0), "head"),
                                                                  ((1.7, 1.95, -17.7), "jaw"), ((-1.7, 1.95, -17.7), "jaw"))]
    B.face(*ins)
    rng = random.Random(11)
    for row, (y, h, bone, z0) in enumerate(((2.6, 0.42, "head", -18.6), (2.15, 0.38, "jaw", -18.25))):
        n = 9
        for k in range(n):
            x = (k - (n - 1) / 2) * 0.4
            w = 0.33 + rng.uniform(-0.04, 0.04)
            hh = h * rng.uniform(0.85, 1.1)
            z = z0 + 0.2 * (x / 1.8) ** 2 + rng.uniform(-0.04, 0.04)
            col = mix(TOOTH, (0.55, 0.48, 0.34), rng.uniform(0, 0.5))
            yc = y - hh / 2 if row == 0 else y + hh / 2
            corners = []
            for c in range(8):
                dx = (w / 2) * (1 if c & 1 else -1)
                dy = (hh / 2) * (1 if c & 2 else -1)
                dz = 0.14 * (1 if c & 4 else -1)
                corners.append(B.add(VM((x + dx, yc + dy, z + dz)), col, SURF_TOOTH, D_FACES, bone))
            for f in ((0, 2, 6, 4), (1, 5, 7, 3), (0, 4, 5, 1), (2, 3, 7, 6), (0, 1, 3, 2), (4, 6, 7, 5)):
                B.face(*[corners[i] for i in f])


def build_bristles(B, body_range):
    """Dark bristles along the top of the back behind the shell (thin three-sided spikes)."""
    rng = random.Random(5)
    # (v11: thicker over the hump behind the crest and down the back to the rump, the paintings')
    tops = [i for i in range(*body_range) if B.v[i].z > 9.0 and B.v[i].y > 8.0 and B.col[i][0] > 0.4]
    rng.shuffle(tops)
    for i in tops[:42]:
        base = B.v[i]
        d = Vector((rng.uniform(-0.35, 0.35), rng.uniform(0.3, 0.8), 1.0)).normalized()
        L = rng.uniform(1.3, 2.6)
        a = d.orthogonal().normalized()
        b = d.cross(a)
        ring = []
        for k in range(3):
            ang = math.tau * k / 3
            ring.append(B.add(base + (a * math.cos(ang) + b * math.sin(ang)) * 0.13 - d * 0.2, HAIR, SURF_PLAIN, D_SPINE, ("near", i)))
        tip = B.add(base + d * L, HAIR, SURF_PLAIN, D_SPINE, ("near", i))
        for k in range(3):
            B.face(ring[k], ring[(k + 1) % 3], tip)


def build_shards(B, body_range, n=48):
    """Rows of dark green scale-shards on the flanks and the legs' upper flanks (the paintings):
    flattened three-sided blades lying back along the body, their base sunk into it. Plain surface
    (gone in the LODs, as the bristles; the swarm shader keeps their own colour)."""
    rng = random.Random(9)
    me_n = {}
    for f in B.f:  # (vertex normals of the body: summed face normals)
        if f[0] < body_range[0] or f[0] >= body_range[1]:
            continue
        a, b, c = (B.v[k] for k in f[:3])
        fn = (b - a).cross(c - a)
        for k in f:
            me_n[k] = me_n.get(k, Vector((0, 0, 0))) + fn
    cand = []
    for i in range(*body_range):
        p = B.v[i]
        nn = me_n.get(i)
        if nn is None or nn.length < 1e-9 or B.col[i][0] < 0.4:
            continue
        nn = nn.normalized()
        # (the flanks behind the front shoulders, mid-height; the legs' outer upper faces)
        # (under the crest only below its skirt: nothing standing out through its plates)
        if abs(p.x) > 4.0 and 4.5 < p.z < (11.0 if p.y > 7.0 else 6.5) and -4.0 < p.y < 17.0 and abs(nn.x) > 0.55 and nn.z > -0.3:
            cand.append((i, nn))
    rng.shuffle(cand)
    placed = []
    for i, nn in cand:
        p = B.v[i]
        if any((p - q).length < 1.9 for q in placed):
            continue
        placed.append(p.copy())
        # lying back (Blender +y) and a little up, out from the surface
        d = (nn * 0.5 + Vector((0, 1.0, 0.3))).normalized()
        a = d.cross(nn).normalized()
        L = rng.uniform(1.3, 2.1)
        w = rng.uniform(0.38, 0.55)
        col = SHARD if rng.random() < 0.6 else SHARD2
        ids = [B.add(p - d * 0.3 + a * w, col, SURF_PLAIN, D_SPINE, ("near", i)),
               B.add(p - d * 0.3 - a * w, col, SURF_PLAIN, D_SPINE, ("near", i)),
               B.add(p - nn * 0.35 - d * 0.1, col, SURF_PLAIN, D_SPINE, ("near", i)),
               B.add(p + d * L + nn * 0.25, col, SURF_PLAIN, D_SPINE, ("near", i))]
        cen = (B.v[ids[0]] + B.v[ids[1]] + B.v[ids[2]] + B.v[ids[3]]) * 0.25
        for t in ((0, 1, 3), (1, 2, 3), (2, 0, 3)):
            q = (B.v[ids[t[0]]] + B.v[ids[t[1]]] + B.v[ids[t[2]]]) / 3.0
            _tri(B, tuple(ids[k] for k in t), q - cen)
        if len(placed) >= n:
            break
    print("SHARDS", len(placed))


# --- the armature ---------------------------------------------------------------------------

DEFORM = ["pelvis", "tail1", "tail2", "spine1", "chest", "neck", "head", "jaw", "crest",
          "panelU.L", "panelL.L", "panelU.R", "panelL.R"]
for _p in "FMH":
    for _s in ("L", "R"):
        DEFORM += ["upper%s.%s" % (_p, _s), "lower%s.%s" % (_p, _s), "foot%s.%s" % (_p, _s)]


def build_armature():
    ad = bpy.data.armatures.new("DestroyerRig")
    ob = bpy.data.objects.new("DestroyerRig", ad)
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

    bone("root", V((0, 0, 0)), V((0, 0, -4)), deform=False)
    bone("body", V(SPINE["body"][0]), V(SPINE["body"][1]), "root", deform=False)
    for name, par in (("pelvis", "body"), ("tail1", "pelvis"), ("tail2", "tail1"), ("spine1", "body"), ("chest", "spine1"),
                      ("neck", "chest"), ("head", "neck"), ("jaw", "head"), ("crest", "chest")):
        bone(name, V(SPINE[name][0]), V(SPINE[name][1]), par)
    for side, sn in ((1, "L"), (-1, "R")):
        for name in ("panelU", "panelL"):
            a, b = PLATE_INFO["%s.%s" % (name, sn)]["bone"]  # (down the leaf's middle, front to back)
            bone("%s.%s" % (name, sn), a, b, "crest")
        for key, L in LEGDEF.items():
            S, E, W, T, _ = leg_joints(L, side)
            gname = "girdle%s.%s" % (key, sn)
            bone(gname, V((2.6 * side, L["S"][side][1] + 2.0, L["S"][side][2])), S, L["parent"], deform=False)
            bone("upper%s.%s" % (key, sn), S, E, gname)
            bone("lower%s.%s" % (key, sn), E, W, "upper%s.%s" % (key, sn))
            bone("foot%s.%s" % (key, sn), W, T, "lower%s.%s" % (key, sn))
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


SIGMA = {"pelvis": 6.0, "tail1": 3.0, "tail2": 2.4, "spine1": 6.0, "chest": 5.5, "neck": 4.0, "head": 3.2,
         "upper": 2.8, "lower": 2.1, "foot": 1.8}


def _base(n):
    b = n.split(".")[0]
    for k in ("upper", "lower", "foot"):
        if b.startswith(k):
            return k
    return b


def body_weights(B, rng_body, arm):
    """Skin weights for the body's vertices: inverse distance to each deform bone (its own reach),
    legs only on their own side and below the back, smoothed over the mesh."""
    bones = {}
    for b in arm.data.bones:
        if b.name in DEFORM and not b.name.startswith("panel") and b.name not in ("jaw", "crest"):
            bones[b.name] = (b.head_local.copy(), b.tail_local.copy())
    names = list(bones)
    lo, hi = rng_body
    W = {}
    for i in range(lo, hi):
        p = B.v[i]
        ws = {}
        for n in names:
            base = _base(n)
            a, b = bones[n]
            if "." in n:
                side = 1 if n.endswith(".L") else -1
                if p.x * side < 1.5:
                    continue
                if p.z > 8.0:
                    continue  # (the back over a leg stays with the body)
            if base in ("tail1", "tail2") and p.y < 13.0:
                continue
            if base == "head" and p.y > -5.0:  # (v12: the face, z ~-6 .. -8.5)
                continue
            d = _seg_dist(p, a, b)
            ws[n] = 1.0 / (0.02 + (d / SIGMA[base]) ** 4)
        W[i] = ws
    nb = {i: set() for i in range(lo, hi)}
    for f in B.f:
        if f[0] < lo or f[0] >= hi:
            continue
        for k in range(len(f)):
            a, b = f[k], f[(k + 1) % len(f)]
            nb[a].add(b)
            nb[b].add(a)
    for _ in range(4):
        W2 = {}
        for i in range(lo, hi):
            tot = sum(W[i].values()) or 1.0
            acc = {n: w / tot * 0.5 for n, w in W[i].items()}
            ns = nb[i]
            for j in ns:
                tj = sum(W[j].values()) or 1.0
                for n, w in W[j].items():
                    acc[n] = acc.get(n, 0.0) + 0.5 * w / tj / len(ns)
            W2[i] = acc
        W = W2
    out = {}
    for i, ws in W.items():
        top = sorted(ws.items(), key=lambda t: -t[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        out[i] = [(n, w / tot) for n, w in top if w / tot > 0.01]
    return out


def make_object(B, arm, body_w):
    me = bpy.data.meshes.new("Destroyer")
    me.from_pydata([tuple(v) for v in B.v], [], B.f)
    me.validate()
    n = len(me.vertices)
    assert n == len(B.v), "validate() dropped vertices"
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", [c for col in B.col for c in col])
    pa = me.attributes.new("part", 'FLOAT', 'POINT')
    sa = me.attributes.new("surf", 'FLOAT', 'POINT')
    ga = me.attributes.new("grp", 'INT', 'POINT')
    ob = bpy.data.objects.new("Destroyer", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    vg = {name: ob.vertex_groups.new(name=name) for name in DEFORM}
    parts = []
    grps = []
    for i in range(n):
        b = B.bone[i]
        if b is None:
            ws = body_w[i]
        elif isinstance(b, tuple):
            ws = body_w[b[1]]
        else:
            ws = [(b, 1.0)]
        for name, w in ws:
            vg[name].add([i], w, 'REPLACE')
        top = max(ws, key=lambda t: t[1])[0]
        tb = top.split(".")[0]
        leg = tb[-1] if _base(top) in ("upper", "lower", "foot") else ""
        part = 1.0 if leg in ("F", "M") else (2.0 if leg == "H" else 0.0)
        g = B.grp[i]
        if g == D_BODY and leg:
            g = D_LEG + LEGDEF[leg]["pair"] * 2 + (1 if top.endswith(".L") else 0)
        parts.append(part)
        grps.append(g)
    pa.data.foreach_set("value", parts)
    sa.data.foreach_set("value", B.surf)
    ga.data.foreach_set("value", grps)
    ob.data.materials.append(vatlib.vertex_colour_material())
    return ob


# --- the animation --------------------------------------------------------------------------

class Poser:
    """Works out every bone's rigid transform for a pose described in the creature's terms."""

    def __init__(self, arm):
        self.rig = vatlib.Rig(arm)
        self.bones = arm.data.bones
        self.legs = {}
        for side, sn in ((1, "L"), (-1, "R")):
            for key, L in LEGDEF.items():
                S, E, W, T, pole = leg_joints(L, side)
                pr = E - S
                d = (W - S).normalized()
                self.legs[key + sn] = {"S": S, "E": E, "W": W, "T": T, "la": L["la"], "lb": L["lb"],
                                       "pole": (pr - d * pr.dot(d)).normalized(), "side": side, "fore": key != "H", "pair": key,
                                       "names": ["%s%s.%s" % (n, key, sn) for n in ("upper", "lower", "foot")],
                                       "girdle": "girdle%s.%s" % (key, sn), "parent": L["parent"]}
        # The side panels' hinges: along each one's upper edge (where it tucks under the plate
        # above), so lifting it raises its lower edge off the shell and never drives the upper
        # edge in through the plate above (it used to swing about its middle line).
        self.hinge = {}
        for side, sn in ((1, "L"), (-1, "R")):
            for name in ("panelU", "panelL"):
                self.hinge["%s.%s" % (name, sn)] = PLATE_INFO["%s.%s" % (name, sn)]["hinge"]

    def head(self, name):
        return self.bones[name].head_local.copy()

    def pose(self, p):
        """p: dict of body offsets / angles (radians, metres): dy, dz (back +), dx, pitch, roll,
        yaw, flex (spine), neck, neck_yaw, neck_roll, head, head_yaw, head_roll (the mouth), crest
        (the shell's pitch about its tail; by default following neck + head), crest_fwd (the shell
        thrust forward), crest_roll, crest_yaw, blades (the side panels lifting off the shell),
        blade_tremble, jaw, tail, tail_yaw, breathe, feet: {key: (toe pos (Blender, armature
        space), foot rot Matrix3, pivot 'toe'|'wrist', pole or None)}."""
        R = self.rig
        R.reset()
        g = p.get
        Tb = Matrix.Translation(Vector((g("dx", 0.0), g("dz", 0.0), g("dy", 0.0)))) @ rot_about(self.head("body"), euler3(g("pitch", 0.0), g("yaw", 0.0), g("roll", 0.0)))
        R.set("root", Matrix.Identity(4))
        R.set("body", Tb)
        flex = g("flex", 0.0)
        br = g("breathe", 0.0)
        sc = Matrix.Diagonal((1 + br, 1.0, 1 + br * 0.7))
        Tp = Tb @ rot_about(self.head("pelvis"), euler3(-flex * 0.8, 0, 0))
        R.set("pelvis", Tp @ rot_about(self.head("pelvis"), sc))
        Ts = Tb @ rot_about(self.head("spine1"), euler3(-flex * 0.5, 0, 0))
        R.set("spine1", Ts @ rot_about(self.head("spine1"), sc))
        Tc = Ts @ rot_about(self.head("chest"), euler3(-flex * 0.6, 0, 0))
        R.set("chest", Tc)
        Tn = Tc @ rot_about(self.head("neck"), euler3(g("neck", 0.0), g("neck_yaw", 0.0), g("neck_roll", 0.0)))
        R.set("neck", Tn)
        Th = Tn @ rot_about(self.head("head"), euler3(g("head", 0.0), g("head_yaw", 0.0), g("head_roll", 0.0)))
        R.set("head", Th)
        R.set("jaw", Th @ rot_about(self.head("jaw"), euler3(g("jaw", 0.0), 0, 0)))
        cp = g("crest", 0.8 * (g("neck", 0.0) + g("head", 0.0)))
        cf = g("crest_fwd", g("head_fwd", 0.0))
        Tcr = Tc @ Matrix.Translation(Vector((0, -cf, -0.15 * cf))) @ rot_about(self.head("crest"), euler3(cp, g("crest_yaw", 0.5 * g("neck_yaw", 0.0)), g("crest_roll", 0.6 * (g("neck_roll", 0.0) + g("head_roll", 0.0)))))
        R.set("crest", Tcr)
        for sn, side in (("L", 1), ("R", -1)):
            for bn, k in (("panelU", 0.6), ("panelL", 1.0)):
                name = "%s.%s" % (bn, sn)
                hp, ax = self.hinge[name]
                flare = g("blades", 0.0) * k + g("blade_tremble", 0.0) * math.sin(k * 7.0 + side)
                # (lifting its lower edge off the shell: about its upper edge)
                R.set(name, Tcr @ rot_about(hp, Matrix.Rotation(-flare * side, 3, ax)))
        Tt1 = Tp @ rot_about(self.head("tail1"), euler3(g("tail", 0.0), g("tail_yaw", 0.0), 0))
        R.set("tail1", Tt1)
        R.set("tail2", Tt1 @ rot_about(self.head("tail2"), euler3(g("tail2", g("tail", 0.0) * 1.3), g("tail2_yaw", g("tail_yaw", 0.0) * 1.4), 0)))
        par = {"chest": Tc, "spine1": Ts, "pelvis": Tp}
        feet = g("feet", {})
        for key, L in self.legs.items():
            Tpar = par[L["parent"]]
            R.set(L["girdle"], Tpar)
            S = Tpar @ L["S"]
            toe, frot, pivot, pole = feet.get(key, (L["T"], Matrix.Identity(3), "toe", None))
            if pivot == "toe":
                Tf = Matrix.Translation(toe) @ frot.to_4x4() @ Matrix.Translation(-L["T"])
            else:  # 'wrist': the unrotated foot carried along, flexed about its wrist / hock
                Wp = toe + (L["W"] - L["T"])
                Tf = Matrix.Translation(Wp) @ frot.to_4x4() @ Matrix.Translation(-L["W"])
            W = Tf @ L["W"]
            pv = pole if pole is not None else (Tpar.to_3x3() @ L["pole"])
            E = two_bone_ik(S, W, L["la"], L["lb"], pv)
            hint_r = (L["E"] - L["S"]).cross(L["W"] - L["E"]).normalized()
            hint_p = (E - S).cross(W - E)
            hint_p = hint_p.normalized() if hint_p.length > 1e-6 else Tpar.to_3x3() @ hint_r
            R.set(L["names"][0], vatlib.frame(S, E, hint_p) @ vatlib.frame(L["S"], L["E"], hint_r).inverted())
            R.set(L["names"][1], vatlib.frame(E, W, hint_p) @ vatlib.frame(L["E"], L["W"], hint_r).inverted())
            R.set(L["names"][2], Tf)
        return R


SWING_CARRY = 0.3  # (how much of the stance's speed the swing keeps at lift-off / touchdown)


def foot_cycle(P, key, u, plant, duty, sweep, lift, z_off=0.0, x_off=0.0, reach=0.0, dig=0.0):
    """One foot's path through an in-place stride: down from `plant` for `duty` of the cycle,
    sliding back `sweep` metres (the body's travel), then swung forward through the air."""
    L = P.legs[key]
    T = L["T"]
    s = (u - plant) % 1.0
    base = Vector((T.x + x_off * L["side"], T.y + z_off, 0.15))
    if s < duty:
        k = s / duty
        pos = base + Vector((0, -sweep * 0.5 + sweep * k, 0))
        a = (0.55 if L["fore"] else 0.45) * sstep(0.7, 1.0, k)  # (rolling off the toe)
        pos.z -= dig * math.sin(math.pi * k)
        return (pos, Matrix.Rotation(a, 3, 'X'), "toe", None)
    k = (s - duty) / (1.0 - duty)
    e = smooth(k)
    # The swing carries on from the stance's speed (a Hermite curve, not an ease from rest): the
    # foot leaves the ground still travelling back, flicks up behind and whips forward, then
    # slows into the reach before it plants - no dead stop at toe-off or touchdown (stilted).
    m = SWING_CARRY * sweep * (1.0 - duty) / max(duty, 1e-3)
    k2, k3 = k * k, k * k * k
    y = (2 * k3 - 3 * k2 + 1) * sweep * 0.5 + (k3 - 2 * k2 + k) * m + (-2 * k3 + 3 * k2) * (-sweep * 0.5) + (k3 - k2) * m * 0.5
    y -= reach * math.sin(math.pi * e)
    h = lift * math.sin(math.pi * min(1.0, k ** 0.85 * 1.06)) ** 0.8
    fl = (1.2 if L["fore"] else 0.7) * math.sin(math.pi * k) ** 0.7
    return (base + Vector((0, y, h)), Matrix.Rotation(fl, 3, 'X'), "wrist", None)


GAIT = {
    "walk": {"plants": {"FL": 0.0, "ML": 1 / 6, "HL": 2 / 6, "FR": 0.5, "MR": 4 / 6, "HR": 5 / 6}, "duty": 0.5, "lift": 1.3},
    "trot": {"plants": {"FL": 0.0, "MR": 0.0, "HL": 0.0, "FR": 0.5, "ML": 0.5, "HR": 0.5}, "duty": 0.3, "lift": 1.8},
    "gallop": {"plants": {"HL": 0.66, "HR": 0.71, "ML": 0.83, "MR": 0.88, "FL": 0.0, "FR": 0.05}, "duty": 0.17, "lift": 2.4},
}


def gait_feet(P, gait, u, z_off=None, reach=0.4, dig=0.0):
    gt = GAIT[gait]
    L = STRIDE[gait]
    feet = {}
    for key in LEGS:
        zo = (z_off or {}).get(key[0], 0.0)
        feet[key] = foot_cycle(P, key, u, gt["plants"][key], gt["duty"], gt["duty"] * L, gt["lift"] * {"F": 0.72, "M": 1.0, "H": 0.85}[key[0]],
                               z_off=zo, reach=reach, dig=dig)
    return feet


def pose_walk(P, u):
    w = math.tau * u
    return {"feet": gait_feet(P, "walk", u, {"F": -0.3, "M": -0.3, "H": -0.4}), "dy": -0.1 + 0.08 * math.cos(6 * w), "pitch": 0.008 * math.sin(2 * w),
            "roll": 0.02 * math.sin(w), "dx": 0.18 * math.sin(w), "yaw": 0.018 * math.sin(w + 0.4), "flex": 0.01 * math.sin(2 * w),
            "neck": -0.02 + 0.03 * math.sin(2 * w - 1.2), "neck_yaw": 0.03 * math.sin(w), "head": 0.02 * math.sin(2 * w - 1.8),
            "tail": -0.05 + 0.04 * math.sin(2 * w + 1.0), "tail_yaw": 0.14 * math.sin(w - 1.0), "jaw": 0.03, "breathe": 0.012 * math.sin(w)}


def pose_trot(P, u):
    w = math.tau * u
    return {"feet": gait_feet(P, "trot", u, {"F": -0.5, "M": -0.5, "H": -0.6}, reach=0.6, dig=0.08),
            "dy": -0.15 - 0.35 * (0.5 + 0.5 * math.cos(2 * w - math.tau * 0.3)), "pitch": -0.015 + 0.015 * math.sin(2 * w),
            "roll": 0.035 * math.sin(w - math.tau * 0.15), "dx": 0.12 * math.sin(w - 0.5), "flex": 0.012 * math.sin(2 * w + 0.5),
            "neck": -0.05 - 0.03 * math.cos(2 * w - math.tau * 0.4), "head": -0.02 - 0.02 * math.cos(2 * w - math.tau * 0.46),
            "crest": -0.012 * math.cos(2 * w - math.tau * 0.45), "crest_roll": -0.015 * math.sin(w - math.tau * 0.27),
            "crest_fwd": 0.25 * (0.5 + 0.5 * math.cos(2 * w - math.tau * 0.35)),
            "tail": -0.02 + 0.06 * math.sin(2 * w - 2.0), "tail2": 1.3 * (-0.02 + 0.07 * math.sin(2 * w - 2.8)),
            "tail_yaw": 0.1 * math.sin(w - 1.5), "tail2_yaw": 0.15 * math.sin(w - 2.1), "jaw": 0.05,
            "blade_tremble": 0.01 * math.sin(2 * w - 2.2)}


def _gallop_body(u):
    """The bound's body motion at u (counted from the hind landing): height, pitch, spine flex,
    roll, surge. Smooth periodic curves: each landing sinks the body into the legs that took it
    (the haunches, then the middle, then the chest) and it springs back up off them; the drive off
    the front pair lifts it into the gathered suspension."""
    lift = bump(u, 0.78, 0.26)  # (the suspension: up and over)
    land = 0.55 * bump(u, 0.1, 0.11) + 0.5 * bump(u, 0.27, 0.11) + 0.7 * bump(u, 0.45, 0.12)  # (sinking into each pair)
    dy = -0.25 + 1.45 * lift - land
    pitch = (-0.035 + 0.055 * bump(u, 0.14, 0.14)  # (nose up as the haunches take it)
             - 0.075 * bump(u, 0.42, 0.16)  # (onto the chest as the front pair lands)
             + 0.06 * bump(u, 0.64, 0.14))  # (the drive off the front: nose up into the leap)
    flex = 0.075 * bump(u, 0.92, 0.17) - 0.06 * bump(u, 0.36, 0.15)  # (gathered in the air, stretched on the drive)
    roll = 0.03 * math.sin(math.tau * (u - 0.08)) + 0.012 * math.sin(math.tau * 2 * (u - 0.05))  # (the staggered pairs: onto the leading foot)
    surge = 0.45 * math.sin(math.tau * (u - 0.18))  # (thrust forward on the drive, held back on the landings)
    return dy, pitch, flex, roll, surge


def pose_gallop(P, u):
    # The wave bound: hind pair lands (0), middle (.17), front (.34), off the front pair into the
    # gathered suspension (~.56-1.0): each landing the body takes on the pair that's down - the
    # haunches, then the middle, then the chest - so the weight rolls forward through it. (The
    # cycle's phase 0 is the left front foot's plant, as in the walk and trot, so the blends
    # between them by speed line up; the body's timing below counts from the hind landing.)
    # Flow (the Developer: "still stilted"): the heavy parts follow the body a beat late and
    # carry on past it - the crest and head lag its pitch and overshoot as it turns, the tail's
    # two halves trail it in a wave (the tip later and wider), the side panels judder after the
    # front landing - so its weight reads through it instead of everything moving as one block.
    uf = u
    u = (u - 0.66) % 1.0
    dy, pitch, flex, roll, surge = _gallop_body(u)
    lag_c = _gallop_body((u - 0.06) % 1.0)  # (the crest: a beat behind)
    lag_h = _gallop_body((u - 0.045) % 1.0)  # (the head)
    lag_t1 = _gallop_body((u - 0.1) % 1.0)  # (the tail's root ...)
    lag_t2 = _gallop_body((u - 0.19) % 1.0)  # (... and its tip, later still)
    # follow-through: the lagged pitch, plus a little of how fast it was changing (overshoot)
    d_c = lag_c[1] - _gallop_body((u - 0.11) % 1.0)[1]
    return {"feet": gait_feet(P, "gallop", uf, {"F": -0.8, "M": -0.6, "H": -0.5}, reach=1.2, dig=0.15), "dy": dy, "pitch": pitch, "flex": flex,
            "roll": roll, "yaw": 0.012 * math.sin(math.tau * (u - 0.3)), "dz": surge,
            # head down behind the shell, nodding a beat after the body; the shield's prow rides
            # level against the body's pitch (it reaches the ground), a beat late, overshooting
            "neck": -0.9 * lag_h[1] - 0.02 - 0.03 * bump(u, 0.5, 0.13) + 0.02 * bump(u, 0.8, 0.15),
            "head": -0.03 - 0.045 * bump(u, 0.54, 0.13) + 0.5 * (pitch - lag_h[1]),
            "crest": -0.9 * pitch + 0.55 * (pitch - lag_c[1]) + 0.5 * d_c - 0.012 * bump(u, 0.5, 0.12),
            "crest_fwd": 0.7 * bump(u, 0.34, 0.2) - 0.22 * bump(u, 0.55, 0.12),
            "crest_roll": 0.5 * (roll - lag_c[3]),
            "blades": 0.02 * bump(u, 0.5, 0.1) + 0.01 * bump(u, 0.15, 0.08),
            "blade_tremble": 0.016 * bump(u, 0.5, 0.12) * math.sin(math.tau * 3.0 * u),
            # the tail: lifted by the drive, flung down after the landings, its tip a wave behind
            "tail": 0.05 + 1.6 * lag_t1[1] - 0.12 * bump(u, 0.18, 0.16) + 0.1 * bump(u, 0.74, 0.16),
            "tail2": 1.3 * (0.05 + 1.6 * lag_t2[1] - 0.12 * bump((u - 0.09) % 1.0, 0.18, 0.16) + 0.1 * bump((u - 0.09) % 1.0, 0.74, 0.16)),
            "tail_yaw": 0.09 * math.sin(math.tau * (u - 0.38)), "tail2_yaw": 0.14 * math.sin(math.tau * (u - 0.5)),
            "jaw": 0.1 + 0.08 * bump(u, 0.5, 0.11),
            "breathe": 0.02 * bump(u, 0.88, 0.2) + 0.012 * bump(u, 0.5, 0.1)}


def pose_idle(P, u):
    w = math.tau * u
    br = 0.5 + 0.5 * math.sin(2 * w)  # two slow breaths a cycle
    feet = {}
    for key in LEGS:
        L = P.legs[key]
        feet[key] = (Vector((L["T"].x, L["T"].y, 0.15)), Matrix.Identity(3), "toe", None)
    # (a middle foot shifted now and then: lifted and set down)
    k = sstep(0.62, 0.7, u) - sstep(0.74, 0.82, u)
    L = P.legs["ML"]
    feet["ML"] = (Vector((L["T"].x, L["T"].y - 0.5 * k, 0.15 + 0.8 * k)), Matrix.Rotation(0.4 * k, 3, 'X'), "wrist", None)
    return {"feet": feet, "dy": -0.08 + 0.15 * br - 0.08 * k, "breathe": 0.03 * br, "flex": 0.015 * br,
            "dx": 0.15 * math.sin(w), "roll": 0.015 * math.sin(w),
            "neck": -0.02 + 0.03 * math.sin(w + 1.0), "neck_yaw": 0.08 * math.sin(w + 0.5) + 0.03 * math.sin(3 * w),
            "head": 0.02 * math.sin(2 * w), "head_yaw": 0.03 * math.sin(w - 0.4), "crest": 0.012 * math.sin(w + 1.0),
            "tail": -0.05 + 0.04 * math.sin(w), "tail_yaw": 0.18 * math.sin(w * 2 + 0.7),
            "blades": 0.015 * br, "jaw": 0.04 + 0.05 * bump(u, 0.45, 0.06)}


WINDUP_T = 0.8


def pose_windup(P, t):
    """The charge's wind-up (WINDUP_T s): it drops low, the shell's prow down at the ground and
    thrust forward, its side panels lifting off the shell, the middle and hind feet stepped back
    and dug in, a front foot pawing the ground like a bull; trembling."""
    a = sstep(0.0, 0.32, t)
    trem = sstep(0.3, 0.45, t)
    feet = {}
    for key in LEGS:
        L = P.legs[key]
        T = L["T"]
        if key[0] in ("H", "M"):
            st0 = {"HL": 0.04, "HR": 0.1, "ML": 0.12, "MR": 0.18}[key]
            st = sstep(st0, st0 + 0.16, t)
            back = 1.5 if key[0] == "H" else 1.1
            feet[key] = (Vector((T.x + 0.35 * L["side"] * st, T.y + back * st, 0.15 + 0.7 * math.sin(math.pi * st))),
                         Matrix.Rotation(0.2 * math.sin(math.pi * st), 3, 'X'), "toe", None)
        else:
            feet[key] = (Vector((T.x + 0.7 * L["side"] * a, T.y - 0.5 * a, 0.15)), Matrix.Identity(3), "toe", None)
    # the paw: the right front foot raised, raked back along the ground, set down again
    pw = sstep(0.34, 0.44, t) - sstep(0.62, 0.72, t)
    rake = sstep(0.44, 0.62, t)
    L = P.legs["FR"]
    T = L["T"]
    if pw > 0.0:
        feet["FR"] = (Vector((T.x - 0.7 * a, T.y - 0.5 * a - 1.5 * pw + 2.2 * rake * pw, 0.15 + 1.2 * pw * (1.0 - 0.75 * rake))),
                      Matrix.Rotation(0.6 * pw * (1 - rake), 3, 'X'), "wrist", None)
    tr = trem * (math.sin(t * math.tau * 9.0) * 0.6 + math.sin(t * math.tau * 13.0 + 1.0) * 0.4)
    return {"feet": feet, "dy": -0.6 * a + 0.05 * tr, "pitch": -0.04 * a, "dz": 0.9 * a, "flex": 0.03 * a,
            "roll": 0.015 * pw, "neck": -0.02 * a + 0.01 * tr, "head": -0.03 * a, "crest": 0.035 * a + 0.006 * tr, "crest_fwd": 0.6 * a,
            "blades": 0.07 * a + 0.015 * tr, "blade_tremble": 0.02 * tr,
            "jaw": 0.3 * a + 0.04 * tr, "tail": 0.25 * a, "tail_yaw": 0.06 * tr, "breathe": 0.03 * a}


def pose_skid(P, u):
    """Bleeding off speed: the front and middle feet braced out ahead and dug in, sat back on its
    haunches, juddering."""
    feet = {}
    jd = math.sin(math.tau * 2 * u)
    for key in LEGS:
        L = P.legs[key]
        T = L["T"]
        fwd = {"F": 2.8, "M": 1.6, "H": 0.6}[key[0]]
        feet[key] = (Vector((T.x + 0.5 * L["side"], T.y - fwd + (0.2 * jd if key[0] == "F" else 0.0), 0.15)),
                     Matrix.Rotation(-0.12 if key[0] != "H" else 0.0, 3, 'X'), "toe", None)
    return {"feet": feet, "dy": -0.7 + 0.15 * jd, "pitch": 0.07 + 0.01 * jd, "dz": 1.0, "flex": -0.03,
            "neck": 0.06 + 0.02 * jd, "head": 0.04, "crest": 0.05 + 0.01 * jd, "blades": 0.03, "blade_tremble": 0.02 * jd,
            "tail": 0.2, "jaw": 0.12, "roll": 0.01 * math.sin(math.tau * u)}


DEATH_T = 2.5


def pose_death(P, t):
    """Killed: a stagger, the front legs buckle and the shell's prow ploughs in, the middle and
    hind ones go, it rolls a little onto its side, thrashes (legs paddling, tail whipping, the jaw
    gaping), then lies still in the pose its corpse keeps (BetaMeshes.destroyer_dead builds the
    corpses from the last frame)."""
    jerk = bump(t / DEATH_T, 0.05, 0.05)
    give = {"F": sstep(0.15, 0.75, t), "M": sstep(0.35, 0.95, t), "H": sstep(0.5, 1.15, t)}
    flat = sstep(0.7, 1.3, t)
    thr = sstep(1.0, 1.2, t) * (1.0 - sstep(1.9, 2.25, t))
    tt = t * math.tau
    feet = {}
    for key in LEGS:
        L = P.legs[key]
        T = L["T"]
        side = L["side"]
        k = give[key[0]]
        # (v11: the front pair folds under, not out: the narrower crest's skirt is right over it)
        out = Vector((T.x + side * (-1.4 if key[0] == "F" else 2.6), T.y + {"F": 0.4, "M": 0.4, "H": 1.6}[key[0]], 0.25))
        p = Vector((T.x, T.y, 0.15)).lerp(out, k)
        p.z += 1.0 * math.sin(math.pi * k)
        ph = {"FL": 0.0, "FR": 2.1, "ML": 3.3, "MR": 5.0, "HL": 4.0, "HR": 1.1}[key]
        amp = {"FL": 1.0, "FR": 0.55, "ML": 0.8, "MR": 0.4, "HL": 1.2, "HR": 0.6}[key]
        p += Vector(((0.1 if key[0] == "F" else 0.35) * side * math.sin(tt * 2.6 + ph), 1.3 * math.sin(tt * 2.2 + ph), 0.9 * max(0.0, math.sin(tt * 2.2 + ph + 0.8)))) * thr * amp
        pole = Vector((side * (0.3 if key[0] == "F" else 0.8), 0.0, 1.0)) if k > 0.3 else None
        frot = Matrix.Rotation((0.8 if L["fore"] else 0.5) * k, 3, 'X') @ Matrix.Rotation(-0.5 * side * k, 3, 'Y')
        feet[key] = (p, frot, "wrist", pole)
    plough = 4.0 * sstep(0.0, 1.0, t)
    sh = 0.03 * math.sin(tt * 7.0) * thr
    fr = give["F"]
    hi = give["H"]
    return {"feet": feet,
            "dz": -plough + 0.3 * fr,
            "dy": -1.0 * fr - 1.6 * hi + 0.6 * jerk + 0.2 * math.sin(tt * 3.1) * thr - 0.2 * flat,
            "pitch": 0.08 * jerk - 0.08 * fr * (1 - hi) - 0.02 * flat + 0.02 * math.sin(tt * 2.0) * thr,
            "roll": 0.09 * flat + 0.03 * math.sin(tt * 1.6) * thr, "yaw": 0.06 * flat,
            "flex": -0.03 * flat,
            "neck": 0.18 * jerk - 0.08 * fr + 0.06 * math.sin(tt * 1.9 + 0.5) * thr,
            "neck_yaw": 0.1 * flat + 0.08 * math.sin(tt * 1.3) * thr,
            "head": -0.06 * fr + 0.04 * math.sin(tt * 2.3) * thr,
            "crest": 0.08 * jerk - 0.03 * fr + 0.02 * flat + 0.015 * math.sin(tt * 2.1) * thr, "crest_roll": 0.04 * flat,
            "jaw": 0.15 * jerk + 0.35 * thr * (0.5 + 0.5 * math.sin(tt * 3.3)) + 0.18 * flat,
            "blades": 0.04 * fr + sh, "blade_tremble": sh * 2,
            "tail": 0.2 * jerk - 0.25 * flat + 0.3 * math.sin(tt * 2.8) * thr, "tail_yaw": 0.25 * flat + 0.5 * math.sin(tt * 2.4) * thr,
            "breathe": 0.04 * math.sin(tt * 4.0) * thr - 0.03 * flat}


# [name, pose fn, frames, fps (None: a stride cycle), loop]
CYCLES = [
    ("idle", pose_idle, 32, 8, True),
    ("walk", pose_walk, 36, None, True),
    ("trot", pose_trot, 24, None, True),
    ("gallop", pose_gallop, 28, None, True),
    ("windup", pose_windup, 25, 30, False),
    ("skid", pose_skid, 16, 32, True),
    ("death", pose_death, 61, 24, False),
]
DURATION = {"windup": WINDUP_T, "death": DEATH_T}


def author_actions(arm):
    P = Poser(arm)
    sc = bpy.context.scene
    first = 1
    for name, fn, n, fps, loop in CYCLES:
        act = vatlib.new_action(arm, "D_" + name)
        for k in range(n + (1 if loop else 0)):  # (a loop's last key repeats its first: it plays round smoothly)
            arg = (k % n) / n if loop else DURATION[name] * k / (n - 1)
            P.pose(fn(P, arg))
            P.rig.key(first + k)
        act["vat_first"] = first
        act["vat_frames"] = n
        act["vat_loop"] = loop
        act["vat_fps"] = fps or 0
        first += n + 8
        print("ACTION", name, n)
    sc.frame_start = 1
    sc.frame_end = first
    sc.render.fps = 24


# The body's share of the 3900-triangle budget (the rest: crest, mouth, bristles, shards)
BODY_TRIS = 1970


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lobes = body_lobes()
    me = build_body(lobes, BODY_TRIS)
    B = Builder()
    body_range = colour_body(me, lobes, B)
    build_crest(B)
    build_mouth(B)
    build_bristles(B, body_range)
    build_shards(B, body_range)
    arm = build_armature()
    bw = body_weights(B, body_range, arm)
    ob = make_object(B, arm, bw)
    ob["crest_lod_mid"] = [i for t in B.crest_lod["mid"] for i in t]
    ob["crest_lod_low"] = [i for t in B.crest_lod["low"] for i in t]
    print("CREST LOD tris mid %d low %d" % (len(B.crest_lod["mid"]), len(B.crest_lod["low"])))
    ntri = sum(len(f) - 2 for f in B.f)
    print("MESH verts %d tris %d (body %d verts)" % (len(B.v), ntri, body_range[1] - body_range[0]))
    author_actions(arm)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


def find():
    return bpy.data.objects["DestroyerRig"], bpy.data.objects["Destroyer"]


def cycles_for_bake():
    out = []
    for name, fn, n, fps, loop in CYCLES:
        act = bpy.data.actions["D_" + name]
        out.append({"name": name, "action": act, "frames": n, "fps": fps or 0, "loop": loop, "first": int(act["vat_first"])})
    return out


def bake(pack_dir):
    arm, ob = find()
    feet = {k: [GAIT[k]["plants"][f] for f in LEGS] for k in GAIT}
    duty = {k: GAIT[k]["duty"] for k in GAIT}
    info = vatlib.bake_vat(arm, ob, cycles_for_bake(), pack_dir,
                           {"stride": STRIDE, "feet": feet, "duty": duty, "windup_t": WINDUP_T, "death_t": DEATH_T,
                            "feet_order": LEGS, "feet_note": "F front, M middle, H hind pair; L the creature's left (+x)"},
                           mesh_extra={"crest_lod": [list(ob.get("crest_lod_mid", [])), list(ob.get("crest_lod_low", []))], "crest_group": D_FRILL})
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)


# --- review renders ---------------------------------------------------------------------------

def tsf_standin(at):
    """An 18 m TSF silhouette (grey blocks: legs, hips, torso, shoulder blocks, head) for scale."""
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


def render(out_dir, only=None):
    os.makedirs(out_dir, exist_ok=True)
    arm, ob = find()
    cam = vatlib.setup_render((1000, 750))
    sc = bpy.context.scene
    if "Ground" not in bpy.data.objects:
        bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
        gp = bpy.context.active_object
        gp.name = "Ground"
        gm = bpy.data.materials.new("ground")
        gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.19, 0.17, 1)
        gp.data.materials.append(gm)
    tgt = G(0, 6.5, 0.0)
    idle = bpy.data.actions["D_idle"]
    vatlib.use_action(arm, idle)
    sc.frame_set(int(idle["vat_first"]))
    views = {
        "front": (G(0, 8.0, -72), 38, tgt),
        "three_quarter": (G(-48, 20, -50), 38, tgt),
        "side": (G(-74, 8.0, 0.0), 36, tgt),
        "top": (G(0.01, 85, 0.0), 34, tgt),
        "back_three_quarter": (G(42, 24, 52), 38, tgt),
        "mouth_closeup": (G(-5, 4.2, -24), 70, G(0, 4.2, -7.8)),
    }
    for name, (eye, lens, t) in views.items():
        vatlib.look_at(cam, eye, t, lens)
        vatlib.render_still(os.path.join(out_dir, "model_%s.png" % name))
    # for scale: an 18 m TSF stand-in (MechModel: "about 18 m tall") beside it
    tsf = tsf_standin(G(-21.0, 0.0, 2.0))
    vatlib.look_at(cam, G(-9, 10, -150), G(-9, 10, 0), 40, ortho=52.0)  # (orthographic: true heights side by side)
    vatlib.render_still(os.path.join(out_dir, "model_scale_tsf.png"))
    tsf.hide_render = True
    cam_side = (G(-58, 10, -14), G(0, 6.5, 0.0), 40)
    for name, fn, n, fps, loop in CYCLES:
        if only is not None and name not in only:
            continue
        act = bpy.data.actions["D_" + name]
        vatlib.use_action(arm, act)
        d = os.path.join(out_dir, "frames_" + name)
        os.makedirs(d, exist_ok=True)
        vatlib.look_at(cam, *cam_side)
        for k in range(n):
            sc.frame_set(int(act["vat_first"]) + k)
            vatlib.render_still(os.path.join(d, "%03d.png" % k))
    # the gallop from the front too (the crest over the front legs: nothing poking through)
    if only is None or "gallop" in only:
        act = bpy.data.actions["D_gallop"]
        vatlib.use_action(arm, act)
        d = os.path.join(out_dir, "frames_gallop_front")
        os.makedirs(d, exist_ok=True)
        vatlib.look_at(cam, G(-14, 8, -66), G(0, 6.5, -2), 40)
        for k in range(int(act["vat_frames"])):
            sc.frame_set(int(act["vat_first"]) + k)
            vatlib.render_still(os.path.join(d, "%03d.png" % k))
    print("RENDERED ->", out_dir)


def clipcheck(verbose=True):
    """Poke-through check: in every baked frame of every cycle, each non-crest vertex (legs,
    shoulders, body, bristles) that lies outside the crest, seen from the body's middle line: the
    segment from (0, its height, its z) out to it crosses a crest plate. Prints each cycle's worst
    frame and the parts poking; returns the total."""
    from mathutils.bvhtree import BVHTree
    arm, ob = find()
    grp = [d.value for d in ob.data.attributes["grp"].data]
    surf = [d.value for d in ob.data.attributes["surf"].data]
    crest_polys = [list(p.vertices) for p in ob.data.polygons if grp[p.vertices[0]] == D_FRILL and surf[p.vertices[0]] == SURF_ROCK]
    test = [i for i in range(len(grp)) if grp[i] != D_FRILL and grp[i] != D_FACES]
    total = 0
    sc = bpy.context.scene
    for name, act, first, n in [(c["name"], c["action"], c["first"], c["frames"]) for c in cycles_for_bake()]:
        vatlib.use_action(arm, act)
        worst = (0, -1, {})
        for k in range(n):
            sc.frame_set(first + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            me = ev.to_mesh()
            co = [v.co.copy() for v in me.vertices]
            ev.to_mesh_clear()
            bvh = BVHTree.FromPolygons(co, crest_polys)
            hits = 0
            parts = {}
            for i in test:
                v = co[i]
                a = Vector((0.0, v.y, v.z))  # (Blender: x across, y along (back +), z up)
                d = v - a
                L = d.length
                if L < 0.5:
                    continue
                h = bvh.ray_cast(a, d / L, L - 0.05)
                if h[0] is not None:
                    hits += 1
                    g = grp[i]
                    key = "leg%d" % (g - D_LEG) if g >= D_LEG else {D_BODY: "body", D_SPINE: "bristle"}.get(g, str(g))
                    parts[key] = parts.get(key, 0) + 1
                    pk = parts.setdefault(key + "@", [0.0, 0.0, 0.0])
                    pk[0] += v.x
                    pk[1] += v.z
                    pk[2] += v.y
            if hits > worst[0]:
                worst = (hits, k, parts)
        total += worst[0]
        if verbose:
            wp = worst[2]
            desc = ", ".join("%s %d at (%.1f, %.1f, %.1f)" % (kk, wp[kk], wp[kk + "@"][0] / wp[kk], wp[kk + "@"][1] / wp[kk], wp[kk + "@"][2] / wp[kk])
                             for kk in wp if not kk.endswith("@"))
            print("CLIP %-7s worst frame %3d: %4d vertices outside the crest: %s (Godot x, y, z means)" % (name, worst[1], worst[0], desc))
    print("CLIP total (worst frames summed): %d" % total)
    return total


def main():
    global BLEND
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--blend" in argv:  # (another .blend than the committed one: experiments)
        i = argv.index("--blend")
        BLEND = os.path.abspath(argv[i + 1])
        argv = argv[:i] + argv[i + 2:]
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
        clipcheck()


if __name__ == "__main__":  # (importable: destroyer_v3.py / laser_v3.py reuse its parts)
    main()
