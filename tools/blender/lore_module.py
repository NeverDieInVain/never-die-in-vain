"""THE LORE COCKPIT, STAGE 1: THE MODULE'S INNER SHAPE (the Developer 2026-11-18: "lets do it in stages, from scratch.
Start with building the inner shape of the cockpit module"; refs art-inbox/cockpit lore/: the Type-92 control unit
diagram, the cockpit front view and its sketch).

blender -b --python tools/blender/lore_module.py -- [out.glb] [--shots=<dir>]
  writes assets/cockpit/lore_module.glb (the scene: assets/cockpit/src/lore_module.blend), in the cockpit's own space
  (game: Y up, -Z forward, the pilot's eye at the origin; the classic cockpit's sticks at (+-0.72, -1.02, -0.42), the
  hips at (0, -0.87, 0.14), the floor y -1.65), faces turned inward:

  the shell: a long cavity of octagonal section (a flat floor, short lower bevels, upright lower walls where the console
    arms will stand, upper walls leaning in to a narrow ceiling), from the rear bulkhead (z 1.0) forward to z -1.15;
  the front: the section's ring narrowing to a smaller front face at z -1.6 (eight facets, the Codex's faceted front);
    the facets either side and above padded with the orange cushions, the lower ones plain;
  the spine: down the middle of the front from the ceiling, widening low into the centre console's housing;
  the two front windows either side of the spine, trapezoids with their diagonal struts (the glass a separate piece);
  the side walls: panel seams and a rail along each; the rear bulkhead's inner face, orange, with its ports.

  Objects: "shell" (walls, floor, ceiling, front facets), "pads" (the orange cushions), "spine", "frames" (the windows'
  frames and struts), "glass", "bulkhead"; vertex-coloured, flat.
"""
import bmesh
import bpy
import math
import os
import sys
import mathutils

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "cockpit", "lore_module.glb"))
SHOTS = next((os.path.abspath(x.split("=", 1)[1]) for x in a if x.startswith("--shots=")), "")
os.makedirs(os.path.dirname(OUT), exist_ok=True)

C_WALL = (0.17, 0.19, 0.33)  # the Codex's deep blue-violet walls
C_WALL2 = (0.13, 0.145, 0.26)  # floor, seams
C_CEIL = (0.15, 0.17, 0.3)
C_PAD = (0.72, 0.33, 0.1)  # the orange cushions
C_PAD2 = (0.55, 0.24, 0.07)  # their seams
C_SPINE = (0.27, 0.3, 0.44)
C_SPINE2 = (0.2, 0.22, 0.34)
C_FRAME = (0.07, 0.075, 0.1)
C_GLASS = (0.1, 0.2, 0.35)
C_ORANGE = (0.82, 0.37, 0.12)
C_DARK = (0.06, 0.06, 0.08)
C_METAL = (0.42, 0.44, 0.5)
C_SLAB = (0.24, 0.29, 0.52)  # the side housings' padded panels (the Codex's big lit-blue slabs)

bpy.ops.wm.read_factory_settings(use_empty=True)
MESHES = {}


def bm_for(name):
    if name not in MESHES:
        b = bmesh.new()
        MESHES[name] = (b, b.loops.layers.color.new("Col"))
    return MESHES[name]


def bl(p):  # game -> Blender
    return (p[0], -p[2], p[1])


def V(p):
    return mathutils.Vector(p)


def face(pts, c, into, flip=False):
    """One flat polygon (game-space points), wound so its front faces the eye side given by the order."""
    b, col = bm_for(into)
    vs = [b.verts.new(bl(p)) for p in (reversed(pts) if flip else pts)]
    f = b.faces.new(vs)
    for lp in f.loops:
        lp[col] = (*c, 1.0)
    return f


def hull(pts, c, into, mirror=False):
    b, col = bm_for(into)
    for sgn in ((1.0, -1.0) if mirror else (1.0,)):
        tb = bmesh.new()
        vs = [tb.verts.new(bl((sgn * x, y, z))) for (x, y, z) in pts]
        res = bmesh.ops.convex_hull(tb, input=vs)
        bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
        bmesh.ops.dissolve_limit(tb, angle_limit=0.01, verts=tb.verts[:], edges=tb.edges[:])
        bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
        m = {v: b.verts.new(v.co) for v in tb.verts}
        for f in tb.faces:
            nf = b.faces.new([m[v] for v in f.verts])
            for lp in nf.loops:
                lp[col] = (*c, 1.0)
        tb.free()


def pad(quad, c, into, inset=0.05, depth=0.06, seam=None):
    """A cushion on a planar quad of the wall (game points, in order round it): its back on the wall, its face
    `depth` toward the eye, the face inset at the rim (a rolled edge)."""
    q = [V(p) for p in quad]
    cen = sum(q, V((0, 0, 0))) / 4
    n = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
    if n.dot(-cen) < 0:
        n = -n  # (toward the eye)
    pts = [tuple(p) for p in q] + [tuple(p + (cen - p).normalized() * inset + n * depth) for p in q]
    hull(pts, c, into)


# ===================================================================================================================
# THE SECTION: the cavity's octagon (x, y), round from the floor; mirrored in x
# ===================================================================================================================
FLOOR = -1.65
SEC = [(-0.7, FLOOR), (0.7, FLOOR), (0.95, -1.3), (0.95, -0.45), (0.48, 0.45), (-0.48, 0.45), (-0.95, -0.45), (-0.95, -1.3)]  # (the Developer 2026-11-18, against the Codex's control unit: 2.7 m -> 1.9 m wide, the ceiling 0.82 -> 0.45 over the eye)
NAMES = ["floor", "bevel_r", "wall_r", "upper_r", "ceil", "upper_l", "wall_l", "bevel_l"]
ZR, ZM, ZF = 1.0, -1.1, -1.35  # the rear bulkhead, where the front narrowing starts, the front face (-1.6 -> -1.35: nearer the feet)
FK = 0.8  # the front face's size against the section (about its centre)
FC = (0.0, -0.35)  # (the centre it narrows to: a little low, the front face round the windows and the spine)


def front_pt(p):
    return (FC[0] + (p[0] - FC[0]) * FK, FC[1] + (p[1] - FC[1]) * FK)


SEC_F = [front_pt(p) for p in SEC]
FACET_C = {"floor": C_WALL2, "bevel_r": C_WALL2, "bevel_l": C_WALL2, "wall_r": C_WALL, "wall_l": C_WALL, "upper_r": C_WALL, "upper_l": C_WALL, "ceil": C_CEIL}

# the long walls (each section edge from the bulkhead to ZM), facing in
for i in range(8):
    (x0, y0), (x1, y1) = SEC[i], SEC[(i + 1) % 8]
    face([(x0, y0, ZR), (x1, y1, ZR), (x1, y1, ZM), (x0, y0, ZM)], FACET_C[NAMES[i]], "shell")
# the front facets: the section's ring at ZM to the front face's ring at ZF
for i in range(8):
    (x0, y0), (x1, y1) = SEC[i], SEC[(i + 1) % 8]
    (u0, v0), (u1, v1) = SEC_F[i], SEC_F[(i + 1) % 8]
    face([(x0, y0, ZM), (x1, y1, ZM), (u1, v1, ZF), (u0, v0, ZF)], FACET_C[NAMES[i]], "shell")
# the front face
face([(u, v, ZF) for (u, v) in reversed(SEC_F)], C_WALL, "shell")
# (fix every wall's winding so it faces the eye)
b, _ = MESHES["shell"]
b.normal_update()
for f in b.faces:
    if f.normal.dot(-f.calc_center_median()) < 0:
        f.normal_flip()

# ===================================================================================================================
# THE ORANGE CUSHIONS: on the upper and side front facets, two rows each (the Codex's orange quilting round the windows)
# ===================================================================================================================
def lerp(p, q, t):
    return tuple(V(p).lerp(V(q), t))


for i in (2, 3, 5, 6):  # wall_r, upper_r, upper_l, wall_l (the Codex: orange on the diagonals round the windows)
    (x0, y0), (x1, y1) = SEC[i], SEC[(i + 1) % 8]
    (u0, v0), (u1, v1) = SEC_F[i], SEC_F[(i + 1) % 8]
    A, B, C, D = (x0, y0, ZM), (x1, y1, ZM), (u1, v1, ZF), (u0, v0, ZF)
    rows = 1
    cols = 2
    for r in range(rows):
        for k in range(cols):
            t0, t1 = r / rows, (r + 1) / rows  # (from the section ring toward the front face)
            s0, s1 = k / cols, (k + 1) / cols  # (along the edge)
            p00 = lerp(lerp(A, D, t0), lerp(B, C, t0), s0)
            p01 = lerp(lerp(A, D, t0), lerp(B, C, t0), s1)
            p11 = lerp(lerp(A, D, t1), lerp(B, C, t1), s1)
            p10 = lerp(lerp(A, D, t1), lerp(B, C, t1), s0)
            g = 0.012  # (a seam between cushions)
            cen = V(p00).lerp(V(p11), 0.5)
            pad([tuple(V(p) + (cen - V(p)).normalized() * g) for p in (p00, p01, p11, p10)], C_PAD, "pads", inset=0.045, depth=0.07)

# ===================================================================================================================
# THE SPINE: down the front's middle from the ceiling, a ribbed housing, widening low into the centre console's body
# ===================================================================================================================
YC = SEC_F[4][1]  # the front face's top
FS, FCY = 0.7, -0.4  # (the front's instruments, windows and knobs, laid out at the old size, scaled by FS about y FCY in OUT)
TD_TOP = FCY + (0.1 - FCY) * FS  # (the teardrop's top after that)
SP_W, SP_D = 0.1, 0.18  # the narrow upper spine's half width, its depth off the front face (GPT 2026-11-18: narrow, continuous)
hull([(sx * w, y, z) for sx in (-1, 1) for (w, y, z) in ((0.26, SEC[4][1], ZM - 0.05), (0.2, SEC[4][1], ZM + 0.3), (0.13, YC, ZF + 0.02), (0.11, YC - 0.06, ZF + SP_D + 0.05))], C_SPINE, "hood")  # the hood: wide along the ceiling, narrowing down into the spine
hull([(x, y, ZF + dz) for x in (-SP_W * FS, SP_W * FS) for y in (YC + 0.02, TD_TOP - 0.03) for dz in (0.0, SP_D * FS)], C_SPINE, "hood")
y = YC - 0.07
while y > TD_TOP + 0.04:  # its ribs
    hull([(x, y + dy, ZF + dz) for x in (-SP_W * FS - 0.006, SP_W * FS + 0.006) for dy in (-0.011, 0.011) for dz in (0.03, SP_D * FS + 0.006)], C_SPINE2, "hood")
    y -= 0.1
# the teardrop: the spine swelling below the windows' tops, widest at their middle, tapering to a point low on the front
TD = [(0.1, 0.1), (0.17, -0.05), (0.21, -0.3), (0.19, -0.55), (0.12, -0.8), (0.03, -1.0)]  # (half width, y)
for (w0, y0), (w1, y1) in zip(TD, TD[1:]):
    d0, d1 = (SP_D + 0.08 * min(1.0, w0 / 0.2)), (SP_D + 0.08 * min(1.0, w1 / 0.2))
    hull([(sx * w, y, ZF + dz) for sx in (-1, 1) for (w, y, d) in ((w0, y0, d0), (w1, y1, d1)) for dz in (0.0, d)] +
         [(sx * w * 0.6, y, ZF + d + 0.03) for sx in (-1, 1) for (w, y, d) in ((w0, y0, d0), (w1, y1, d1))], C_SPINE, "spine")
# the wings: out from the teardrop's sides under the windows (the Codex's round-dial pods sit on their ends; instruments later)
for sx in (-1.0, 1.0):
    hull([(sx * x, y, ZF + dz) for (x, y) in ((0.15, -0.42), (0.15, -0.66), (0.5, -0.5), (0.5, -0.64)) for dz in (0.0, 0.2)], C_SPINE2, "spine")
    hull([(sx * (0.58 + 0.1 * math.cos(t)), -0.57 + 0.1 * math.sin(t), ZF + dz) for t in [k * math.pi / 12 for k in range(24)] for dz in (0.0, 0.23)], C_SPINE, "spine")  # the dial pod

# the lit instruments (the Codex's front view: a capsule lamp on the teardrop, a fan of glowing slats under it, key blocks
# on the wings, a ring dial on each pod)
G_CYAN, G_PALE = (0.3, 0.75, 1.0), (0.35, 0.62, 0.9)  # (the capsule dimmer: GPT 2026-11-18 blown out)


def td_front(y):  # (the teardrop's ridge: its half width and depth at y)
    for (w0, y0), (w1, y1) in zip(TD, TD[1:]):
        if y1 <= y <= y0:
            t = (y0 - y) / (y0 - y1)
            w = w0 + (w1 - w0) * t
            return w * 0.6, SP_D + 0.08 * min(1.0, w / 0.2) + 0.03
    return 0.05, SP_D


_, dcap = td_front(0.0)
hull([(0.045 * math.cos(t), 0.03 + 0.07 * math.sin(t) * (1.0 if math.sin(t) > 0 else 0.6), ZF + dz) for t in [k * math.pi / 8 for k in range(16)] for dz in (dcap - 0.01, dcap + 0.012)], G_PALE, "glow")
hull([(dx, y, ZF + dz) for dx in (-0.06, 0.06) for y in (-0.07, -0.08) for dz in (dcap - 0.005, dcap + 0.008)], G_CYAN, "glow")
for k in range(9):  # the fan
    a_ = math.radians(-160 + k * 17.5)
    cy = -0.3
    w_, d_ = td_front(cy)
    p0 = (0.05 * math.cos(a_), cy + 0.05 * math.sin(a_))
    p1 = (0.105 * math.cos(a_), cy + 0.105 * math.sin(a_))
    hull([(p[0] + o[0], p[1] + o[1], ZF + dz) for p in (p0, p1) for o in ((0.008 * -math.sin(a_), 0.008 * math.cos(a_)), (-0.008 * -math.sin(a_), -0.008 * math.cos(a_))) for dz in (d_ - 0.01, d_ + 0.006)], G_CYAN, "glow")
for sx in (-1.0, 1.0):
    for r in range(2):
        for k in range(4):
            x0_ = 0.2 + k * 0.065
            y0_ = -0.5 - r * 0.075
            hull([(sx * x, y, ZF + dz) for x in (x0_, x0_ + 0.05) for y in (y0_, y0_ - 0.06) for dz in (0.2, 0.212)], G_CYAN, "glow")
    c_ = (sx * 0.58, -0.57)
    hull([(c_[0] + 0.082 * math.cos(t), c_[1] + 0.082 * math.sin(t), ZF + dz) for t in [k * math.pi / 16 for k in range(32)] for dz in (0.23, 0.235)], G_CYAN, "glow")
    hull([(c_[0] + 0.05 * math.cos(t), c_[1] + 0.05 * math.sin(t), ZF + dz) for t in [k * math.pi / 16 for k in range(32)] for dz in (0.235, 0.24)], C_SPINE2, "spine")
    hull([(c_[0] + dx - sx * 0.04, c_[1] + dy, ZF + dz) for dx in (-0.06, 0.06) for dy in (-0.012, 0.012) for dz in (0.24, 0.26)], C_SPINE, "spine")  # its lever

# ===================================================================================================================
# THE WINDOWS: either side of the spine, trapezoids (the outer edge leaning out), a diagonal strut and a mullion each
# ===================================================================================================================
WIN = [(0.2, -0.44), (0.66, -0.44), (0.56, 0.1), (0.2, 0.16)]  # (smaller, lower: GPT 2026-11-18)  # (x, y) right window: low inner, low outer, top outer, top inner
FW = 0.016  # the frame's half width (thinner: the Developer 2026-11-18 "the bars are still a bit chunky")
for sx in (-1.0, 1.0):
    pts = [(sx * x, y) for (x, y) in WIN]
    face([(x, y, ZF + 0.004) for (x, y) in (pts if sx < 0 else list(reversed(pts)))], C_GLASS, "glass")
    for i in range(4):  # the frame round it
        (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % 4]
        hull([(x0 + dx, y0 + dy, ZF + dz) for dx in (-FW, FW) for dy in (-FW, FW) for dz in (0.0, 0.03)] +
             [(x1 + dx, y1 + dy, ZF + dz) for dx in (-FW, FW) for dy in (-FW, FW) for dz in (0.0, 0.03)], C_FRAME, "frames")
    for (p, q) in ((pts[0], pts[2]), ((sx * 0.42, -0.44), (sx * 0.4, 0.14))):  # the diagonal strut, the mullion
        hull([(p[0] + dx, p[1] + dy, ZF + dz) for dx in (-0.009, 0.009) for dy in (-0.009, 0.009) for dz in (0.0, 0.02)] +
             [(q[0] + dx, q[1] + dy, ZF + dz) for dx in (-0.009, 0.009) for dy in (-0.009, 0.009) for dz in (0.0, 0.02)], C_FRAME, "frames")
    # the round fitting above each window's outer corner (the Codex's knob on a stalk)
    c = (sx * 0.42, 0.34, ZF)
    hull([(c[0] + 0.09 * math.cos(t), c[1] + 0.09 * math.sin(t), ZF + dz) for t in [k * math.pi / 12 for k in range(24)] for dz in (0.0, 0.05)], C_SPINE2, "frames")
    hull([(c[0] + dx, c[1] + dy, ZF + dz) for dx in (-0.075, 0.075) for dy in (-0.007, 0.007) for dz in (0.05, 0.06)], C_DARK, "frames")

# ===================================================================================================================
# THE SIDE WALLS: two seams and a rail along each upright wall, a seam along each upper wall
# ===================================================================================================================
for sx in (-1.0, 1.0):
    x = sx * SEC[3][0]
    for y in (-1.1, -0.85):  # (seams: thin dark strips standing just off the wall)
        hull([(x - sx * dx, y + dy, z) for dx in (0.0, 0.006) for dy in (-0.006, 0.006) for z in (ZM, ZR)], C_WALL2, "shell")
    hull([(x - sx * dx, -0.62 + dy, z) for dx in (0.03, 0.055) for dy in (-0.012, 0.012) for z in (ZM + 0.05, ZR - 0.05)], C_METAL, "shell")  # the grab rail
    for z in (ZM + 0.05, -0.2, 0.75):  # its brackets
        hull([(x - sx * dx, -0.62 + dy, z + dz) for dx in (0.0, 0.045) for dy in (-0.01, 0.01) for dz in (-0.015, 0.015)], C_DARK, "shell")
    (x0, y0), (x1, y1) = SEC[3] if sx > 0 else SEC[6], SEC[4] if sx > 0 else SEC[7]
    m = ((x0 + x1) * 0.5, (y0 + y1) * 0.5)
    nrm = V((-(y1 - y0), x1 - x0)).normalized() * (-sx)
    for z0, z1 in ((ZM, ZR),):
        hull([(m[0] + nrm.x * d + (x1 - x0) * s * 0.02, m[1] + nrm.y * d + (y1 - y0) * s * 0.02, z) for d in (0.0, 0.006) for s in (-1, 1) for z in (z0, z1)], C_WALL2, "shell")

# ===================================================================================================================
# THE SIDE KIT (the Developer 2026-12-09: "theres too much space at the sides", "add a bunch of panels and other bullshit at
# the sides to take up space", "CHECK the references they literally show it": the Codex's art beside the pilot): each side
# filled in from the wall, clear of the seat (it reaches +-0.42): stepped panel blocks low beside the console arm, a
# thick ledge front to back above them, a big angled slab housing high on the wall with a padded panel on its face, and
# odd boxes, vents and conduits jutting off them; front to back from the bulkhead to where the front narrows
# ===================================================================================================================
KZ0, KZ1 = ZR - 0.05, ZM + 0.05  # (the kit's run, rear to front)


def kit_box(x0, x1, y0, y1, z0, z1, c, ch=0.0):
    """A box on the right wall (mirrored), its inner top edge chamfered by ch."""
    pts = []
    for z in (z0, z1):
        pts += [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0 + ch, y1, z), (x0, y1 - ch, z)]
    hull(pts, c, "kit", mirror=True)


def zsegs(z0, z1, n, gap=0.018):
    step = (z0 - z1) / n
    return [(z0 - i * step - gap / 2, z0 - (i + 1) * step + gap / 2) for i in range(n)]


# the lower banks: two tiers of panel blocks, the lower deeper (to x 0.56), the upper stepped back (to x 0.63)
for (za, zb) in zsegs(KZ0, KZ1, 4):
    kit_box(0.56, 0.94, FLOOR + 0.02, -1.08, za, zb, C_SPINE2, ch=0.03)
for (za, zb) in zsegs(KZ0, KZ1, 5):
    kit_box(0.63, 0.94, -1.06, -0.78, za, zb, C_SPINE, ch=0.04)
    kit_box(0.61, 0.64, -1.02, -0.84, za - 0.08, zb + 0.08, C_DARK)  # (a recessed handle / grille strip on each)
# the ledge: a thick rail front to back over them, its face a step in
kit_box(0.6, 0.94, -0.62, -0.5, KZ0, KZ1, C_SPINE2, ch=0.025)
kit_box(0.585, 0.61, -0.6, -0.52, KZ0 - 0.02, KZ1 + 0.02, C_METAL)
# the slab housing: high on the wall, its face leaning in to the top (0.64 at the ledge, 0.5 at its top)
for (za, zb) in zsegs(KZ0, KZ1, 2, gap=0.03):
    hull([(x, y, z) for z in (za, zb) for (x, y) in ((0.64, -0.48), (0.94, -0.48), (0.94, -0.45), (0.72, 0.3), (0.5, 0.24), (0.52, 0.16))], C_SPINE, "kit", mirror=True)
    # its padded panel (the Codex's big rounded slab), a little proud of the face, with two small corner marks
    zm, zl = (za + zb) / 2, (za - zb) / 2 - 0.08
    t0, t1 = 0.16, 0.85  # (along the face, from its foot to its top)

    def fpt(t, d):
        a, b = V((0.64, -0.48)), V((0.52, 0.16))
        q = a.lerp(b, t)
        n = V((-(b.y - a.y), b.x - a.x)).normalized()  # (off the face, toward the pilot)
        if n.x > 0:
            n = -n
        return q + n * d
    hull([(*fpt(t, d), zm + sz * zl * k) for t in (t0, t1) for d in (0.0, 0.03) for sz in (-1, 1) for k in ((0.96, 1.0) if d else (1.0,))], C_SLAB, "kit", mirror=True)
    for (t, sz) in ((t1 - 0.1, -1), (t0 + 0.1, 1)):
        q = fpt(t, 0.032)
        hull([(q.x, q.y + dy, zm + sz * (zl - 0.07) + dz) for (dy, dz) in ((0.0, 0.0), (0.025, 0.0), (0.0, -sz * 0.03))] + [(q.x + 0.003, q.y, zm + sz * (zl - 0.07))], C_FRAME, "kit", mirror=True)
# the bits jutting out: a cable conduit along the slab's foot, junction boxes, a vent block, two hose bundles to the floor
kit_box(0.62, 0.66, -0.47, -0.43, KZ0, KZ1, C_DARK)
for zc in (0.55, -0.25):
    kit_box(0.57, 0.66, -0.44, -0.3, zc + 0.12, zc - 0.12, C_SPINE2, ch=0.02)  # (junction boxes on the conduit)
    kit_box(0.565, 0.575, -0.42, -0.32, zc + 0.08, zc - 0.08, C_DARK)
for zc in (0.25,):
    kit_box(0.54, 0.6, -0.98, -0.82, zc + 0.16, zc - 0.16, C_SPINE2, ch=0.02)  # (a vent block on the upper tier)
    for k in range(5):
        kit_box(0.535, 0.545, -0.96 + k * 0.03, -0.95 + k * 0.03, zc + 0.13, zc - 0.13, C_DARK)
for zc in (0.8, -0.85):
    for dx in (0.0, 0.035):
        hull([(0.6 + dx + 0.012 * math.cos(t), -0.5, zc + 0.012 * math.sin(t)) for t in [k * math.pi / 4 for k in range(8)]] +
             [(0.58 + dx + 0.012 * math.cos(t), FLOOR + 0.02, zc + 0.012 * math.sin(t)) for t in [k * math.pi / 4 for k in range(8)]], C_DARK, "kit", mirror=True)

# ===================================================================================================================
# THE REAR BULKHEAD: the control unit's orange end, from inside; a recess, four ports, the hatch's seam
# ===================================================================================================================
face([(x, y, ZR) for (x, y) in SEC], C_ORANGE, "bulkhead")
b, _ = MESHES["bulkhead"]
b.normal_update()
for f in b.faces:
    if f.normal.dot(-f.calc_center_median()) < 0:
        f.normal_flip()
hull([(x, y, ZR - dz) for x in (-0.35, 0.35) for y in (-1.3, 0.25) for dz in (0.0, 0.02)], C_PAD2, "bulkhead")
for (x, y) in ((-0.6, -0.22), (0.6, -0.22), (-0.66, -1.15), (0.66, -1.15)):
    hull([(x + 0.12 * math.cos(t), y + 0.12 * math.sin(t), ZR - dz) for t in [k * math.pi / 7 for k in range(14)] for dz in (0.0, 0.04)], C_SPINE2, "bulkhead")
    hull([(x + 0.07 * math.cos(t), y + 0.07 * math.sin(t), ZR - dz) for t in [k * math.pi / 7 for k in range(14)] for dz in (0.04, 0.05)], C_DARK, "bulkhead")

# ===================================================================================================================
# OUT
# ===================================================================================================================
for nm in ("spine", "frames", "glass", "glow"):  # (the front's layout down to the smaller front: x, y about FCY, depth off ZF)
    for v in MESHES[nm][0].verts:
        gx, gy, gz = v.co.x, v.co.z, -v.co.y
        v.co = V(bl((gx * FS, FCY + (gy - FCY) * FS, ZF + (gz - ZF) * FS)))
objs = {}
for name, (b, col) in MESHES.items():
    bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-6)
    if name == "glass":
        b.normal_update()
        for f in b.faces:
            if f.normal.dot(-f.calc_center_median()) < 0:
                f.normal_flip()
    me = bpy.data.meshes.new(name)
    b.to_mesh(me)
    b.free()
    for p in me.polygons:
        p.use_smooth = False
    if me.color_attributes:
        me.color_attributes.active_color = me.color_attributes[0]
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    objs[name] = ob
    print("MODULE", name, len(me.polygons), "faces")

# --- the textured body: everything but the glass and the lit bits, one mesh, unwrapped and baked to one map --------
# (the Developer 2026-11-18: "add some textures"): the walls panelled steel (seams on a 0.6 x 0.4 m grid, a mottle, a
# grain), the cushions stitched (a diamond quilt, a fabric grain), the spine and frames brushed, the bulkhead's orange
# paint mottled and scuffed; ambient occlusion over all. assets/cockpit/lore_module_albedo.png; the glb carries the UVs.
TEX = 4096
bpy.ops.object.select_all(action="DESELECT")
body = [n for n in objs if n not in ("glass", "glow")]
for n in body:
    objs[n].select_set(True)
bpy.context.view_layer.objects.active = objs["shell"]
bpy.ops.object.join()
mod = objs["shell"]
mod.name = "module"
mod.data.name = "module"
objs = {"module": mod, "glass": objs["glass"], "glow": objs["glow"]}
me = mod.data
bpy.ops.object.select_all(action="DESELECT")
mod.select_set(True)
bpy.context.view_layer.objects.active = mod
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(40.0), island_margin=0.004, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
col_attr = me.color_attributes[0]
uvl = me.uv_layers.active
ua = wa = 0.0  # (the UVs' scale against the world, for the wall seams' grid: uv units per metre)
for poly in me.polygons:
    uv = [uvl.data[li].uv for li in poly.loop_indices]
    n_ = len(uv)
    ua += abs(sum(uv[i].x * uv[(i + 1) % n_].y - uv[(i + 1) % n_].x * uv[i].y for i in range(n_))) * 0.5
    wa += poly.area
UV_PER_M = math.sqrt(ua / wa)
KIND = {C_WALL: 0, C_CEIL: 0, C_WALL2: 1, C_PAD: 2, C_SPINE: 3, C_METAL: 3, C_SPINE2: 4, C_FRAME: 5, C_DARK: 5, C_ORANGE: 6, C_PAD2: 7, C_SLAB: 9}


def _lin(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def face_kind(poly):
    c = col_attr.data[poly.loop_indices[0]].color
    best, bd = 5, 1e9
    for k, i in KIND.items():
        d = min(sum((c[j] - k[j]) ** 2 for j in range(3)), sum((c[j] - _lin(k[j])) ** 2 for j in range(3)))
        if d < bd:
            best, bd = i, d
    return best


def ramp(nt, src, stops):
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].position, r.color_ramp.elements[0].color = stops[0][0], (stops[0][1],) * 3 + (1,)
    r.color_ramp.elements[1].position, r.color_ramp.elements[1].color = stops[-1][0], (stops[-1][1],) * 3 + (1,)
    for pos, v in stops[1:-1]:
        e = r.color_ramp.elements.new(pos)
        e.color = (v,) * 3 + (1,)
    nt.links.new(src, r.inputs[0])
    return r.outputs[0]


def mul(nt, a_, b_):
    mm = nt.nodes.new("ShaderNodeMixRGB")
    mm.blend_type = "MULTIPLY"
    mm.inputs[0].default_value = 1.0
    nt.links.new(a_, mm.inputs[1])
    nt.links.new(b_, mm.inputs[2])
    return mm.outputs[0]


def noise(nt, tc, scale, detail=2.0, stretch=None):
    src = tc.outputs["Object"]
    if stretch:
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        nt.links.new(src, mp.inputs[0])
        src = mp.outputs[0]
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = detail
    nt.links.new(src, nz.inputs["Vector"])
    return nz.outputs["Fac"]


def pat_wall(nt, tc):  # panelled steel: seams on a grid in the UVs, a soft mottle, a fine grain
    br = nt.nodes.new("ShaderNodeTexBrick")
    br.inputs["Scale"].default_value = 0.5 / (0.6 * UV_PER_M)
    br.inputs["Mortar Size"].default_value = 0.012
    br.inputs["Mortar Smooth"].default_value = 0.3
    br.inputs["Row Height"].default_value = 0.333
    br.offset = 0.0
    nt.links.new(tc.outputs["UV"], br.inputs["Vector"])
    seams = ramp(nt, br.outputs["Fac"], [(0.0, 1.0), (1.0, 0.45)])
    return mul(nt, mul(nt, seams, ramp(nt, noise(nt, tc, 2.5, 4.0), [(0.35, 0.85), (0.65, 1.1)])), ramp(nt, noise(nt, tc, 300.0), [(0.3, 0.94), (0.7, 1.04)]))


def pat_pad(nt, tc):  # stitched cushion: a 12 cm diamond quilt in the UVs (one scale on every panel: GPT 2026-11-18), a fabric grain
    lines = []
    for rot in (0.785, -0.785):
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Rotation"].default_value = (0.0, 0.0, rot)
        mp.inputs["Scale"].default_value = (1.0 / UV_PER_M,) * 3
        nt.links.new(tc.outputs["UV"], mp.inputs[0])
        w = nt.nodes.new("ShaderNodeTexWave")
        w.wave_type = "BANDS"
        w.bands_direction = "X"
        w.inputs["Scale"].default_value = 1.0 / 0.12
        w.inputs["Distortion"].default_value = 0.0
        nt.links.new(mp.outputs[0], w.inputs["Vector"])
        lines.append(ramp(nt, w.outputs["Fac"], [(0.0, 0.8), (0.05, 1.0), (0.95, 1.0), (1.0, 0.8)]))
    return mul(nt, mul(nt, lines[0], lines[1]), mul(nt, ramp(nt, noise(nt, tc, 220.0), [(0.3, 0.9), (0.7, 1.06)]), ramp(nt, noise(nt, tc, 3.0, 3.0), [(0.3, 0.9), (0.7, 1.08)])))


def pat_metal(nt, tc):  # brushed
    return mul(nt, ramp(nt, noise(nt, tc, 50.0, 2.0, (1.0, 1.0, 30.0)), [(0.3, 0.85), (0.7, 1.12)]), ramp(nt, noise(nt, tc, 4.0, 3.0), [(0.35, 0.9), (0.65, 1.06)]))


def pat_paint(nt, tc):  # orange paint: a mottle, scuffs (lighter worn patches)
    scuff = ramp(nt, noise(nt, tc, 14.0, 6.0), [(0.0, 1.0), (0.62, 1.0), (0.7, 1.25), (1.0, 1.25)])
    return mul(nt, mul(nt, scuff, ramp(nt, noise(nt, tc, 3.0, 3.0), [(0.3, 0.85), (0.7, 1.08)])), ramp(nt, noise(nt, tc, 280.0), [(0.3, 0.94), (0.7, 1.04)]))


def pat_plain(nt, tc):
    v = nt.nodes.new("ShaderNodeValue")
    v.outputs[0].default_value = 1.0
    return v.outputs[0]


def bake_mat(name, pattern):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = col_attr.name
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(mul(nt, at.outputs["Color"], pattern(nt, tc)), em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


# THE GPT PANELS (the Developer 2026-11-18: "looks totally untextured" ... "gpt panels"): six seamless tiles from the room
# (assets/cockpit/src/tex/, from docs/gpt/images/lore-pod-*), each laid on in the UVs at its real size (UV_PER_M), the
# darker trims the same tile darkened: (tile, metres per repeat, multiplier) per kind.
TEXDIR = os.path.join(ROOT, "assets", "cockpit", "src", "tex")
TILES = [("wall.png", 1.2, 1.0), ("wall.png", 1.2, 0.6), ("cushion.png", 0.6, 1.0), ("console-metal.png", 0.8, 1.0), ("console-metal.png", 0.8, 0.7),
         ("frame-metal.png", 0.3, 1.0), ("bulkhead.png", 1.5, 1.0), ("bulkhead.png", 1.5, 0.65), ("floor.png", 0.6, 1.0), ("wall.png", 1.2, 1.5)]  # (the last: the side housings' padded slabs, the wall's blue lifted)
_imgs = {}


def tile_mat(i, fname, metres, k):
    m = bpy.data.materials.new("tile%d" % i)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.0 / (UV_PER_M * metres),) * 3
    nt.links.new(tc.outputs["UV"], mp.inputs[0])
    it = nt.nodes.new("ShaderNodeTexImage")
    if fname not in _imgs:
        _imgs[fname] = bpy.data.images.load(os.path.join(TEXDIR, fname))
    it.image = _imgs[fname]
    it.extension = "REPEAT"
    it.interpolation = "Cubic"
    nt.links.new(mp.outputs[0], it.inputs["Vector"])
    mm = nt.nodes.new("ShaderNodeMixRGB")
    mm.blend_type = "MULTIPLY"
    mm.inputs[0].default_value = 1.0
    mm.inputs[2].default_value = (k, k, k, 1.0)
    nt.links.new(it.outputs["Color"], mm.inputs[1])
    nt.links.new(mm.outputs[0], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


mats = [tile_mat(i, *t) for i, t in enumerate(TILES)]
for m in mats:
    me.materials.append(m)
for poly in me.polygons:
    k = face_kind(poly)
    if k in (0, 1) and poly.normal.z > 0.7:  # (the floor: tread plate)
        k = 8
    poly.material_index = min(k, len(mats) - 1)
import numpy as np
sc0 = bpy.context.scene
sc0.render.engine = "CYCLES"
sc0.cycles.device = "CPU"
sc0.cycles.samples = 16
sc0.render.bake.margin = 6


def bake(kind, img):
    for m in mats:
        tn = m.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        m.node_tree.nodes.active = tn
    bpy.ops.object.bake(type=kind)
    for m in mats:
        m.node_tree.nodes.remove(m.node_tree.nodes.active)


emit = bpy.data.images.new("m_emit", TEX, TEX, alpha=False, float_buffer=True)
ao = bpy.data.images.new("m_ao", TEX, TEX, alpha=False, float_buffer=True)
bake("EMIT", emit)
sc0.world = bpy.data.worlds.new("w0")
sc0.world.light_settings.distance = 0.25
bake("AO", ao)
E = np.array(emit.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
A = np.array(ao.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
F = E.copy()
DARK = 0.5  # (the Developer 2026-11-18: "darken it a lot, its not super bright in there")
F[..., :3] = np.clip(E[..., :3] * (0.4 + 0.6 * A[..., :1]) * DARK, 0.0, 1.0)
F[..., :3] = np.where(F[..., :3] <= 0.0031308, F[..., :3] * 12.92, 1.055 * np.power(F[..., :3], 1 / 2.4) - 0.055)  # (linear -> sRGB)
alb = bpy.data.images.new("lore_module_albedo", TEX, TEX, alpha=False)
alb.pixels[:] = F.reshape(-1)
PNG = os.path.join(os.path.dirname(OUT), "lore_module_albedo.png")
alb.filepath_raw = PNG
alb.file_format = "PNG"
alb.save()
print("MODULE texture", PNG)
me.materials.clear()

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
print("WROTE", OUT)
os.makedirs(os.path.join(ROOT, "assets", "cockpit", "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "assets", "cockpit", "src", "lore_module.blend"))

# ===================================================================================================================
# SHOTS: from the eye (ahead, a little down; left; up; behind), and cutaways from outside (the walls' backs culled)
# ===================================================================================================================
if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 1000
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.02, 0.03, 1)
    sc.world = world
    m = bpy.data.materials.new("vc")
    m.use_nodes = True
    m.use_backface_culling = True
    nt = m.node_tree
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    mt = bpy.data.materials.new("tex")
    mt.use_nodes = True
    mt.use_backface_culling = True
    it = mt.node_tree.nodes.new("ShaderNodeTexImage")
    it.image = alb
    mt.node_tree.links.new(it.outputs[0], mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mt.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
    mg = bpy.data.materials.new("glow")
    mg.use_nodes = True
    ng = mg.node_tree
    cg = ng.nodes.new("ShaderNodeVertexColor")
    cg.layer_name = "Col"
    eg = ng.nodes.new("ShaderNodeEmission")
    eg.inputs[1].default_value = 2.5
    ng.links.new(cg.outputs[0], eg.inputs[0])
    ng.links.new(eg.outputs[0], ng.nodes["Material Output"].inputs[0])
    for n, ob in objs.items():
        ob.data.materials.append({"module": mt, "glow": mg}.get(n, m))
    for p, e, c in (((0, 0.25, -0.4), 32, (0.6, 0.72, 1.0)), ((0, -0.9, -0.9), 18, (0.55, 0.72, 1.0)), ((0, 0.25, 0.6), 16, (0.6, 0.7, 1.0)),
                    ((0.6, 0.1, -0.6), 10, (0.5, 0.75, 1.0)), ((-0.6, 0.1, -0.6), 10, (0.5, 0.75, 1.0))):
        ld = bpy.data.lights.new("l", "POINT")
        ld.energy = e
        ld.color = c
        ld.use_shadow = False
        lo = bpy.data.objects.new("l", ld)
        lo.location = bl(p)
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("c")
    cd.clip_start = 0.02
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def shot(name, pos, look, fov=80.0):
        cam.location = bl(pos)
        d = V(bl(look)) - V(bl(pos))
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cd.angle = math.radians(fov)
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    shot("eye_ahead", (0, 0, 0), (0, -0.25, -1))
    shot("eye_left", (0, 0, 0), (-1, -0.2, -0.35), fov=90)
    shot("eye_up", (0, 0, 0), (0, 1, -0.6), fov=90)
    shot("eye_back", (0, 0, 0), (0.3, -0.2, 1), fov=90)
    shot("cut_front34", (3.0, 1.6, -4.2), (0, -0.4, -0.3), fov=45)
    shot("cut_side", (5.0, 0.2, -0.3), (0, -0.4, -0.3), fov=45)
