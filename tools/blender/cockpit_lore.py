"""THE LORE COCKPIT (the Developer 2026-11-18: "a new optional lore-accurate cockpit layout, i like the original so we will
keep it. Model up a new interior based on the lore design, based around the seat, pod etc"; refs art-inbox/cockpit lore/:
the Codex's control unit, the Type-89 Mechanized Infantry Armor Connect Seat, the cockpit front view, the retinal
projection).

blender -b --python tools/blender/cockpit_lore.py -- [out.glb] [--shots=<dir>]
  writes assets/cockpit/lore_pod.glb (and the scene, assets/cockpit/src/cockpit_lore.blend) (scripts/cockpit_lore.gd CockpitLore), in the cockpit's own space (game: Y up,
  -Z forward, the eye at the origin), built round the classic cockpit's fixed points so the pilot's body, hands and
  every gesture land as before: the hips (0, -0.87, 0.14), the knees (+-0.16, -1.05, -0.28), the ankles (+-0.18,
  -1.3, -0.7), the sticks (+-0.72, -1.02, -0.42), the switch pods (+-0.73, -1.0, -0.68), the console tops y -1.025,
  the left console's keyboard well, the pedal rails on the chin slope.

  The pieces (one object each, vertex-coloured):
    pod      the solid kit: the connect seat (grey shell, blue gel pads, the tall headrest, the spine), its shoulder hinge
             pods (three sockets, a cyan lamp) and jointed links down to the console arms (the exoskeleton's master
             units: chunky grey housings, a blue arm rest, the key bank's housing outboard of each stick), the leg
             cradles along the shins, the low centre console, the orange rear bulkhead and the floor rails.
    glow     the lit bits (unshaded in game): the key bank's coloured keys, the cyan lamps, the centre console's dials.
    scr_*    the control unit's inner walls, which the retinal projection paints with the outside (the game puts the
             sensor feed on them, as on the classic screens): front, left, right, top, chin (the chin slope and floor).
"""
import bmesh
import bpy
import math
import os
import sys
import mathutils

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "cockpit", "lore_pod.glb"))
SHOTS = os.path.abspath(next((x.split("=", 1)[1] for x in a if x.startswith("--shots=")), "")) if any(x.startswith("--shots=") for x in a) else ""
os.makedirs(os.path.dirname(OUT), exist_ok=True)

# the lore palette: the seat's grey and blue, the control unit's orange, dark recesses, cyan lamps
C_GREY = (0.40, 0.42, 0.47)
C_GREY2 = (0.30, 0.32, 0.37)
C_DARK = (0.10, 0.11, 0.14)
C_BLUE = (0.22, 0.32, 0.72)
C_BLUE2 = (0.16, 0.23, 0.55)
C_ORANGE = (0.85, 0.38, 0.12)
C_ORANGE2 = (0.62, 0.26, 0.08)
C_METAL = (0.5, 0.52, 0.56)
C_YEL = (0.86, 0.68, 0.16)
C_RED = (0.8, 0.1, 0.08)
G_CYAN = (0.25, 0.9, 1.0)
G_GREEN = (0.3, 1.0, 0.45)
G_WHITE = (0.85, 0.9, 0.95)
G_MAG = (1.0, 0.3, 0.75)
G_PINK = (1.0, 0.55, 0.65)
G_AMBER = (1.0, 0.6, 0.15)
C_WALL = (0.11, 0.1, 0.2)  # (the walls with the projection off: the Codex's dark violet)

bpy.ops.wm.read_factory_settings(use_empty=True)
MESHES = {}


def bm_for(name):
    if name not in MESHES:
        b = bmesh.new()
        MESHES[name] = (b, b.loops.layers.color.new("Col"))
    return MESHES[name]


def bl(p):  # game -> Blender
    return (p[0], -p[2], p[1])


TARGET = "pod"


def hull(pts, c, mirror=False, into=None):
    """A closed convex piece (its hull), flat, one colour; mirror: and its twin at -x."""
    b, col = bm_for(into or TARGET)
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


def box(c0, c1, c, mirror=False, ch=0.0, into=None):
    """An axis box from corner c0 to c1, its edges chamfered by ch."""
    (x0, y0, z0), (x1, y1, z1) = c0, c1
    x0, x1 = min(x0, x1), max(x0, x1)
    y0, y1 = min(y0, y1), max(y0, y1)
    z0, z1 = min(z0, z1), max(z0, z1)
    if ch <= 0.0:
        hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], c, mirror, into)
        return
    pts = []
    for x in (x0, x1):
        for y in (y0, y1):
            for z in (z0, z1):
                dx, dy, dz = (ch if x == x0 else -ch), (ch if y == y0 else -ch), (ch if z == z0 else -ch)
                pts += [(x + dx, y, z), (x, y + dy, z), (x, y, z + dz)]
    hull(pts, c, mirror, into)


def cyl(p0, p1, r, c, n=10, mirror=False, into=None):
    """A closed prism of n sides from p0 to p1 (radius r)."""
    a_ = mathutils.Vector(p0)
    b_ = mathutils.Vector(p1)
    d = (b_ - a_).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    pts = []
    for k in range(n):
        t = 2 * math.pi * (k + 0.5) / n
        o = u * (r * math.cos(t)) + v * (r * math.sin(t))
        pts += [tuple(a_ + o), tuple(b_ + o)]
    hull(pts, c, mirror, into)


def slab(o, u, v, w, h, t, c, mirror=False, into=None, inset=0.0):
    """A thin plate centred on o, spanning u (w) and v (h), t thick along u x v; inset chamfers its front rim."""
    o, u, v = mathutils.Vector(o), mathutils.Vector(u).normalized(), mathutils.Vector(v).normalized()
    n = u.cross(v).normalized()
    pts = []
    for su in (-1, 1):
        for sv in (-1, 1):
            pts.append(tuple(o + u * (su * w * 0.5) + v * (sv * h * 0.5) - n * t * 0.5))
            pts.append(tuple(o + u * (su * (w * 0.5 - inset)) + v * (sv * (h * 0.5 - inset)) + n * t * 0.5))
    hull(pts, c, mirror, into)


def back_z(y):  # (the backrest's front face, as the classic seat: tilted back ~7 degrees from the pan up)
    return 0.34 + (y + 0.95) * 0.12


# ===================================================================================================================
# THE CONNECT SEAT
# ===================================================================================================================
# the pan: a grey tub, a blue gel cushion between raised thigh bolsters (raked down to the knees)
def rk(pts):  # (the bucket raked: 0.36 m down per m forward of z 0.14)
    return [(x, y - max(0.0, 0.14 - z) * 0.36, z) for (x, y, z) in pts]


hull(rk([(x, y, z) for x in (-0.31, 0.31) for (y, z) in ((-1.09, -0.24), (-1.09, 0.4), (-1.0, -0.29), (-0.99, 0.42))]), C_GREY)
for sx in (-1.0, 1.0):
    hull(rk([(sx * x, y, z) for x in (0.29, 0.34) for (y, z) in ((-1.06, -0.22), (-0.97, -0.25), (-0.86, 0.02), (-0.84, 0.38), (-1.06, 0.4))]), C_GREY2)
hull(rk([(x, y, z) for x in (-0.16, 0.16) for (y, z) in ((-1.0, -0.23), (-0.965, -0.19), (-0.95, -0.02), (-0.955, 0.3), (-1.0, 0.33))]), C_BLUE)
hull(rk([(x, y, z) for (x, y, z) in ((0.16, -1.0, -0.25), (0.16, -0.94, -0.2), (0.29, -0.9, -0.15), (0.29, -0.99, -0.27),
                                      (0.16, -0.935, 0.12), (0.29, -0.885, 0.12), (0.16, -0.94, 0.32), (0.29, -0.9, 0.34), (0.29, -1.0, 0.34), (0.16, -1.0, 0.33))]), C_BLUE, mirror=True)
# the gel sensor hubs on the pan's flanks (the Codex's round port beside the hips)
cyl((0.34, -0.99, 0.06), (0.4, -0.99, 0.06), 0.11, C_GREY2, 14, mirror=True)
cyl((0.4, -0.99, 0.06), (0.41, -0.99, 0.06), 0.085, C_DARK, 14, mirror=True)
cyl((0.41, -0.99, 0.06), (0.415, -0.99, 0.06), 0.04, C_METAL, 10, mirror=True)

# the back: a grey shell, a central spine column, blue gel pads either side, wider at the shoulders
BACK = ((-1.0, 0.32), (-0.72, 0.27), (-0.5, 0.29), (-0.34, 0.33), (-0.2, 0.3), (-0.12, 0.2))
for (y0, w0), (y1, w1) in zip(BACK, BACK[1:]):
    hull([(sx * w, y, back_z(y) + dz) for sx in (-1, 1) for (y, w) in ((y0, w0), (y1, w1)) for dz in (0.04, 0.13)], C_GREY)
for (y0, w0), (y1, w1) in zip(BACK, BACK[1:]):  # (the rim turned forward round the ribs)
    hull([(w - d, y, back_z(y) + dz) for (y, w) in ((y0, w0), (y1, w1)) for (d, dz) in ((0.0, 0.04), (0.04, 0.04), (0.0, -0.04), (0.025, -0.04))], C_GREY2, mirror=True)
for (ya, yb), wc in (((-0.9, -0.58), 0.21), ((-0.53, -0.22), 0.24)):
    hull([(x, y, back_z(y) + dz) for x in (0.05, wc) for y in (ya, yb) for dz in (-0.005, 0.04)], C_BLUE, mirror=True)
    hull([(x, y, back_z(y) + dz) for (x, dz) in ((wc, 0.04), (wc, -0.02), (wc + 0.06, -0.06), (wc + 0.06, 0.04)) for y in (ya + 0.02, yb - 0.02)], C_BLUE2, mirror=True)
for y0, y1 in ((-0.96, -0.55), (-0.55, -0.15)):  # the spine column between the pads
    hull([(x, y, back_z(y) + dz) for x in (-0.045, 0.045) for y in (y0, y1) for dz in (-0.03, 0.04)], C_GREY2)
for k in range(6):
    y = -0.88 + k * 0.13
    box((-0.05, y - 0.012, back_z(y) - 0.04), (0.05, y + 0.012, back_z(y) - 0.025), C_DARK)

# the headrest: a tall blue pad, its top curling forward over the head, on a grey yoke
HZ = 0.23
hull([(x, y, z) for x in (-0.14, 0.14) for (y, z) in ((-0.12, HZ + 0.02), (-0.08, HZ), (0.14, HZ), (0.2, HZ + 0.01), (0.2, HZ + 0.1), (-0.12, HZ + 0.1))], C_BLUE)
hull([(x, y, z) for x in (-0.11, 0.11) for (y, z) in ((0.18, HZ + 0.02), (0.27, HZ - 0.04), (0.31, HZ - 0.02), (0.29, HZ + 0.08), (0.2, HZ + 0.1))], C_BLUE)  # the curl
hull([(x, y, z) for x in (0.14, 0.2) for (y, z) in ((-0.1, HZ - 0.01), (0.12, HZ), (0.14, HZ + 0.1), (-0.12, HZ + 0.1))] +
     [(0.14, y, HZ + 0.03) for y in (-0.1, 0.12)], C_BLUE2, mirror=True)  # the wings, behind the eye
hull([(x, y, z) for x in (-0.17, 0.17) for (y, z) in ((-0.16, HZ + 0.1), (0.24, HZ + 0.1), (0.3, HZ + 0.06), (0.32, HZ + 0.16), (-0.12, HZ + 0.17))], C_GREY)
box((-0.07, -0.2, back_z(-0.2) + 0.02), (0.07, -0.1, HZ + 0.15), C_GREY2, ch=0.015)  # its neck to the back
box((-0.05, 0.27, HZ + 0.1), (0.05, 0.33, HZ + 0.15), G_CYAN, into="glow")  # (a lamp on the curl's back)

# the suit's locks at the shoulders and hips (the Codex: back, neck and waist)
for y, x in ((-0.36, 0.3),):
    box((x - 0.04, y - 0.06, back_z(y) - 0.03), (x + 0.05, y + 0.06, back_z(y) + 0.1), C_GREY2, mirror=True, ch=0.015)
    hull([(xx, y + dy, back_z(y) + dz) for xx in (x - 0.03, x + 0.03) for (dy, dz) in ((0.04, -0.02), (0.04, -0.1), (-0.04, -0.02), (-0.04, -0.09))], C_METAL, mirror=True)
box((0.3, -0.93, 0.12), (0.37, -0.81, 0.27), C_GREY2, mirror=True, ch=0.015)
box((0.371, -0.9, 0.15), (0.376, -0.84, 0.24), G_CYAN, mirror=True, into="glow")

# ===================================================================================================================
# THE SHOULDER HINGE PODS AND THE LINKS (the exoskeleton's master arms, folding down to the console arms)
# ===================================================================================================================
HP = (0.56, -0.5, 0.66)  # the hinge pod's centre (its axis along x): low behind the shoulders, clear of the head's view
HR, HX0, HX1 = 0.14, 0.44, 0.66
box((0.24, -0.6, 0.48), (0.46, -0.4, 0.7), C_GREY2, mirror=True, ch=0.02)  # the yoke off the back's shoulders
cyl((HX0, HP[1], HP[2]), (HX1, HP[1], HP[2]), HR, C_GREY, 16, mirror=True)
cyl((HX1, HP[1], HP[2]), (HX1 + 0.02, HP[1], HP[2]), HR - 0.03, C_GREY2, 16, mirror=True)
for k in range(3):  # the three sockets on its outer face
    t = math.radians(90 + k * 120)
    p = (HX1 + 0.02, HP[1] + 0.06 * math.sin(t), HP[2] + 0.06 * math.cos(t))
    cyl(p, (HX1 + 0.027, p[1], p[2]), 0.028, C_DARK, 10, mirror=True)
box((HX0 + 0.03, HP[1] + HR - 0.03, HP[2] - 0.1), (HX1 - 0.03, HP[1] + HR + 0.02, HP[2] - 0.05), C_GREY2, mirror=True)  # the lamp's housing
box((HX0 + 0.05, HP[1] + HR + 0.015, HP[2] - 0.095), (HX1 - 0.05, HP[1] + HR + 0.03, HP[2] - 0.06), G_CYAN, mirror=True, into="glow")
# the links: down from the pod, an elbow joint, on down to the console arm's rear
J1 = (0.86, -0.84, 0.5)
J2 = (0.9, -1.08, 0.26)
hull([(x, y, z) for x in (0.62, 0.72) for (y, z) in ((HP[1], HP[2] - 0.07), (HP[1], HP[2] + 0.07))] + [(x, y, z) for x in (0.8, 0.92) for (y, z) in ((J1[1], J1[2] - 0.07), (J1[1], J1[2] + 0.07))], C_GREY, mirror=True)
cyl((0.78, J1[1], J1[2]), (0.96, J1[1], J1[2]), 0.09, C_GREY2, 12, mirror=True)
cyl((0.96, J1[1], J1[2]), (0.975, J1[1], J1[2]), 0.055, C_DARK, 12, mirror=True)
hull([(x, y, z) for x in (0.82, 0.94) for (y, z) in ((J1[1], J1[2] - 0.06), (J1[1], J1[2] + 0.06), (J2[1], J2[2] - 0.08), (J2[1], J2[2] + 0.08))], C_GREY, mirror=True)
cyl((0.8, J2[1], J2[2]), (0.98, J2[1], J2[2]), 0.09, C_GREY2, 12, mirror=True)

# ===================================================================================================================
# THE CONSOLE ARMS (the master units: the stick, the switch pod and the key bank on top; the classic console's footprint)
# ===================================================================================================================
CZ0, CZ1 = -0.87, 0.3  # (Cockpit.console_z: the classic console's front and back)
TOP = -1.025
KBD = (-0.878, -0.205, -0.69, -0.115)  # (Cockpit.KBD_HOLE: x0, z0, x1, z1 on the left console's top)
for sx in (-1.0, 1.0):
    xi, xo = 0.6 * sx, 1.2 * sx  # inner and outer faces
    # the housing under the top: chunky, its front sloped back, its belly tapering in
    hull([(x, y, z) for x in (xi, xo) for (y, z) in ((TOP - 0.02, CZ0 + 0.04), (TOP - 0.02, CZ1), (-1.4, CZ0 + 0.16), (-1.4, CZ1 - 0.02))] +
         [(x, -1.58, z) for x in (0.66 * sx, 1.12 * sx) for z in (CZ0 + 0.3, CZ1 - 0.08)], C_GREY)
    # the top deck (the left one round the keyboard well)
    if sx < 0:
        x0, z0, x1, z1 = KBD
        for (a0, a1, b0, b1) in ((xo, x0, CZ0, CZ1), (x1, xi, CZ0, CZ1), (x0, x1, CZ0, z0), (x0, x1, z1, CZ1)):
            box((a0, TOP - 0.06, b0), (a1, TOP, b1), C_GREY2)
        box((x0, TOP - 0.065, z0), (x1, TOP - 0.06, z1), C_DARK)  # (the well's floor)
    else:
        box((xi, TOP - 0.06, CZ0), (xo, TOP, CZ1), C_GREY2)
    # the arm rest: a blue gel pad at the back of the deck, under the forearm
    hull([(x, y, z) for x in (0.64 * sx, 0.98 * sx) for (y, z) in ((TOP, -0.06), (TOP, 0.28), (TOP + 0.045, -0.03), (TOP + 0.045, 0.26))], C_BLUE)
    # the inner face: a blue panel and a cyan lamp strip toward the knees
    slab((0.597 * sx, -1.2, -0.3), (0, 0, 1), (0, 1, 0), 0.75, 0.22, 0.012, C_BLUE2)
    box((0.59 * sx, -1.08, -0.62), (0.596 * sx, -1.06, 0.02), G_CYAN, into="glow")
    # the key bank: a raised wedge along the outer front edge, sloping down outboard, its keys in rows
    hull([(x, y, z) for (x, y) in ((0.98 * sx, TOP), (1.2 * sx, TOP - 0.02), (1.24 * sx, TOP - 0.12), (0.98 * sx, TOP + 0.05), (1.2 * sx, TOP + 0.0)) for z in (-0.88, -0.36)], C_DARK)
    ang = math.atan2(0.05, 0.22)
    rt = mathutils.Vector((math.cos(ang) * sx, -math.sin(ang), 0.0))  # (along the wedge's top, outboard and down)
    upn = mathutils.Vector((math.sin(ang) * sx, math.cos(ang), 0.0))
    cols = (G_WHITE, G_WHITE, G_CYAN, G_GREEN, G_MAG, G_PINK)
    for row in range(6):
        for k in range(3):
            c = mathutils.Vector((0.98 * sx, TOP + 0.05, -0.83 + row * 0.085)) + rt * (0.04 + k * 0.07) + upn * 0.004
            slab(tuple(c), tuple(rt), (0, 0, 1), 0.058, 0.07, 0.012, cols[row] if k < 2 or row % 2 == 0 else G_WHITE, into="glow")
    # the front face: a sloped nose with a cyan lamp and two vents
    box((0.75 * sx, -1.2, CZ0 + 0.06), (1.05 * sx, -1.18, CZ0 + 0.075), G_CYAN, into="glow")
    for k in range(2):
        box((0.7 * sx, -1.3 - k * 0.06, CZ0 + 0.09 + k * 0.03), (1.1 * sx, -1.28 - k * 0.06, CZ0 + 0.1 + k * 0.03), C_DARK)
    # the mount under the stick: a ring round the boot
    cyl((0.72 * sx, TOP, -0.42), (0.72 * sx, TOP + 0.012, -0.42), 0.085, C_DARK, 14)

# ===================================================================================================================
# THE LEG CRADLES (the Codex's shin pieces: a grey trough along each shin, the blue gel lining, a cyan lamp at the toe)
# ===================================================================================================================
for sx in (-1.0, 1.0):
    kx, ky, kz = 0.16 * sx, -1.05, -0.28
    ax, ay, az = 0.18 * sx, -1.3, -0.7
    o = 0.13 * sx  # outboard of the shin's axis
    # the outer wall
    hull([(kx + o, ky + 0.08, kz + 0.04), (kx + o, ky - 0.14, kz + 0.06), (ax + o, ay + 0.06, az - 0.02), (ax + o, ay - 0.16, az + 0.02),
          (kx + o + 0.04 * sx, ky + 0.06, kz + 0.04), (kx + o + 0.04 * sx, ky - 0.14, kz + 0.06), (ax + o + 0.04 * sx, ay + 0.04, az - 0.02), (ax + o + 0.04 * sx, ay - 0.16, az + 0.02)], C_GREY)
    # its blue lining
    hull([(kx + o - 0.012 * sx, ky + 0.05, kz + 0.03), (kx + o - 0.012 * sx, ky - 0.1, kz + 0.05), (ax + o - 0.012 * sx, ay + 0.03, az - 0.01), (ax + o - 0.012 * sx, ay - 0.12, az + 0.02),
          (kx + o, ky + 0.05, kz + 0.03), (kx + o, ky - 0.1, kz + 0.05), (ax + o, ay + 0.03, az - 0.01), (ax + o, ay - 0.12, az + 0.02)], C_BLUE)
    # the trough's floor under the calf
    hull([(kx + d * sx, ky - 0.16, kz + 0.06) for d in (-0.08, 0.17)] + [(ax + d * sx, ay - 0.18, az + 0.03) for d in (-0.07, 0.17)] +
         [(kx + d * sx, ky - 0.2, kz + 0.08) for d in (-0.07, 0.16)] + [(ax + d * sx, ay - 0.22, az + 0.05) for d in (-0.06, 0.16)], C_GREY2)
    # the toe block outboard of the pedal, its cyan lamp facing up
    box((ax + 0.12 * sx, ay - 0.2, az - 0.2), (ax + 0.19 * sx, ay + 0.04, az + 0.02), C_GREY, ch=0.015)
    box((ax + 0.13 * sx, ay + 0.04, az - 0.17), (ax + 0.18 * sx, ay + 0.047, az - 0.1), G_CYAN, into="glow")
    # the knee joint, back to the seat's front
    cyl((kx + o, ky - 0.06, kz + 0.06), (kx + o + 0.06 * sx, ky - 0.06, kz + 0.06), 0.07, C_GREY2, 12)

# ===================================================================================================================
# THE CENTRE CONSOLE (the Codex's front of the cockpit: low, between the console arms, the S-11 switch on it)
# ===================================================================================================================
def chin_y(z):  # (the chin slope's top: CockpitDress CHIN_O + CHIN_U s)
    return -1.0 + (z + 1.6) / 0.848 * -0.53


CC = (-1.38, -1.12)  # its back and front z
hull([(x, y, z) for x in (-0.34, 0.34) for (y, z) in ((chin_y(CC[0]) - 0.02, CC[0]), (chin_y(CC[1]) - 0.02, CC[1]), (-1.1, CC[0]), (-1.16, CC[1]))], C_GREY)
slab((0.0, -1.13, sum(CC) * 0.5), (1, 0, 0), (0, 0.22, -1), 0.6, 0.24, 0.02, C_DARK)
nrm = mathutils.Vector((0, 0.22, -1)).normalized().cross(mathutils.Vector((1, 0, 0)))
for k, x in enumerate((-0.22, -0.11, 0.11, 0.22)):  # the dials (the Codex's cyan rings)
    p = mathutils.Vector((x, -1.13, sum(CC) * 0.5)) + nrm * 0.012
    cyl(tuple(p), tuple(p + nrm * 0.004), 0.04 if abs(x) > 0.15 else 0.03, G_CYAN, 12, into="glow")
box((-0.06, -1.135, CC[0] + 0.06), (0.06, -1.1, CC[0] + 0.16), C_YEL)  # the S-11's guard
box((-0.04, -1.1, CC[0] + 0.08), (0.04, -1.085, CC[0] + 0.14), C_RED)
# its spine: down the chin slope under it to the floor and back along the floor to the seat's pedestal (GPT 2026-11-18:
# with the walls showing the outside, the console read as floating)
hull([(x, chin_y(z) + dy, z) for x in (-0.06, 0.06) for z in (CC[1] - 0.02, -0.55) for dy in (0.0, 0.06)], C_GREY2)
box((-0.06, -1.65, -0.58), (0.06, -1.59, -0.08), C_GREY2)
box((-0.03, -1.59, -0.55), (0.03, -1.585, -0.12), G_CYAN, into="glow")

# ===================================================================================================================
# THE CONTROL UNIT: the pedestal and its rails, the rear bulkhead (orange), and the walls the projection paints
# ===================================================================================================================
FLOOR = -1.65
hull([(x, y, z) for (y, w, z0, z1) in ((-1.09, 0.2, -0.1, 0.38), (-1.4, 0.15, 0.0, 0.32), (FLOOR, 0.2, -0.06, 0.4)) for x in (-w, w) for z in (z0, z1)], C_GREY2)
for sx in (-1.0, 1.0):
    box((sx * 0.24 - 0.04, FLOOR - 0.02, -0.5), (sx * 0.24 + 0.04, FLOOR + 0.04, 0.95), C_METAL)  # the guide rails
    box((sx * 0.24 - 0.05, FLOOR + 0.04, 0.3), (sx * 0.24 + 0.05, FLOOR + 0.07, 0.42), C_DARK)
# the rear bulkhead: the control unit's orange end, a dark recess, the four ports
RZ = 0.98
W, YT, YB = 1.55, 1.35, FLOOR - 0.1
oct_ = [(-0.95, YT), (0.95, YT), (W, 0.7), (W, -1.15), (1.05, YB), (-1.05, YB), (-W, -1.15), (-W, 0.7)]
hull([(x, y, z) for (x, y) in oct_ for z in (RZ, RZ + 0.12)], C_ORANGE)
box((-0.75, -1.2, RZ - 0.02), (0.75, 0.9, RZ), C_ORANGE2)
for (x, y) in ((-1.05, 0.95), (1.05, 0.95), (-1.05, -1.25), (1.05, -1.25)):
    cyl((x, y, RZ), (x, y, RZ - 0.04), 0.13, C_GREY2, 14)
    cyl((x, y, RZ - 0.04), (x, y, RZ - 0.05), 0.08, C_DARK, 14)
box((-0.45, 0.95, RZ - 0.1), (0.45, YT, RZ), C_GREY2)  # the overhead spine's root
for k in range(5):
    box((-0.42 + k * 0.21 - 0.05, 0.98, RZ - 0.12), (-0.42 + k * 0.21 + 0.05, 1.3, RZ - 0.1), C_DARK)

# the walls: an octagonal tube from the front (z -1.6) back to the bulkhead, its front-bottom cut along the chin slope
# (the pedal rails lie on it). Faces facing the eye; each one to a screen by where it faces.
ZF = -1.6
tb = bmesh.new()
vs = [tb.verts.new(bl((x, y, z))) for (x, y) in oct_ for z in (ZF, RZ)]
bmesh.ops.convex_hull(tb, input=vs)
# the chin plane: through CHIN_O (0, -1, -1.6), normal CHIN_N (0, 0.848, 0.53): keep what's above it
co = mathutils.Vector(bl((0, -1.0, -1.6)))
no = mathutils.Vector(bl((0, 0.848, 0.53)))
geom = tb.verts[:] + tb.edges[:] + tb.faces[:]
res = bmesh.ops.bisect_plane(tb, geom=geom, plane_co=co, plane_no=no, clear_inner=True)
bmesh.ops.contextual_create(tb, geom=[e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])
bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
for f in list(tb.faces):  # (the rear cap is the bulkhead)
    if f.normal.y < -0.9 and f.calc_center_median().y < -RZ + 0.01:
        tb.faces.remove(f)
for f in tb.faces:
    f.normal_flip()  # (inward)
SCR = {k: bm_for("scr_" + k) for k in ("front", "left", "right", "top", "chin")}
for f in tb.faces:
    n = mathutils.Vector((f.normal.x, f.normal.z, -f.normal.y))  # game space, inward
    if n.z > 0.9:
        k = "front"
    elif n.y < -0.5:
        k = "top"
    elif n.y > 0.3:
        k = "chin"
    else:
        k = "right" if n.x < 0 else "left"
    b, col = SCR[k]
    nf = b.faces.new([b.verts.new(v.co) for v in f.verts])
    for lp in nf.loops:
        lp[col] = (*C_WALL, 1.0)
tb.free()

# ===================================================================================================================
# OUT
# ===================================================================================================================
objs = {}
for name, (b, col) in MESHES.items():
    bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-6)
    if name.startswith("scr_"):  # (the projection walls: cut finer, so the death's bulge has vertices to push)
        bmesh.ops.subdivide_edges(b, edges=b.edges[:], cuts=3, use_grid_fill=True)
    me = bpy.data.meshes.new(name)
    b.to_mesh(me)
    b.free()
    for p in me.polygons:
        p.use_smooth = False
    if me.color_attributes:
        me.color_attributes.active_color = me.color_attributes[0]
    if name.startswith("scr_"):  # (UVs 0..1 across each wall, as the classic screen quads: the feed's bezel and pages use them)
        k = name[4:]
        uvl = me.uv_layers.new(name="UV")

        def proj(co, k=k):  # (game-space (right, up) as the pilot sees that wall)
            x, y, z = co.x, co.z, -co.y
            return {"front": (x, y), "left": (-z, y), "right": (z, y), "top": (x, z), "chin": (x, -z)}[k]
        pts = [proj(v.co) for v in me.vertices]
        u0, u1 = min(p[0] for p in pts), max(p[0] for p in pts)
        v0, v1 = min(p[1] for p in pts), max(p[1] for p in pts)
        for lp in me.loops:
            pu, pv = pts[lp.vertex_index]
            uvl.data[lp.index].uv = ((pu - u0) / (u1 - u0), (pv - v0) / (v1 - v0))  # (glTF flips v: Godot's UV.y down)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    objs[name] = ob
    print("LORE", name, len(me.polygons), "faces")

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
print("WROTE", OUT)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "assets", "cockpit", "src", "cockpit_lore.blend"))  # (src/ is .gdignored)

# ===================================================================================================================
# SHOTS (--shots=<dir>): from the seat (projection off: the walls; and on: a sky on them), a cutaway from outside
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

    def vc_mat(name, emit=False, sky=False):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        if sky:
            tc = nt.nodes.new("ShaderNodeTexCoord")
            sep = nt.nodes.new("ShaderNodeSeparateXYZ")
            nt.links.new(tc.outputs["Window"], sep.inputs[0])
            ramp = nt.nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.elements[0].position = 0.42
            ramp.color_ramp.elements[0].color = (0.25, 0.22, 0.12, 1)
            ramp.color_ramp.elements[1].position = 0.52
            ramp.color_ramp.elements[1].color = (0.45, 0.62, 0.9, 1)
            nt.links.new(sep.outputs["Y"], ramp.inputs[0])
            em = nt.nodes.new("ShaderNodeEmission")
            nt.links.new(ramp.outputs[0], em.inputs[0])
            nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs[0])
            return m
        ca = nt.nodes.new("ShaderNodeVertexColor")
        ca.layer_name = "Col"
        if emit:
            em = nt.nodes.new("ShaderNodeEmission")
            em.inputs[1].default_value = 3.0
            nt.links.new(ca.outputs[0], em.inputs[0])
            nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs[0])
        else:
            nt.links.new(ca.outputs[0], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.6
        return m

    m_vc, m_glow, m_sky = vc_mat("vc"), vc_mat("glow", emit=True), vc_mat("sky", sky=True)
    for n, ob in objs.items():
        ob.data.materials.append(m_glow if n == "glow" else m_vc)
    for p, e, c in (((0, 0.6, -0.3), 120, (0.8, 0.88, 1.0)), ((0, -0.5, -0.3), 60, (1.0, 0.95, 0.9)), ((0, 0.9, 0.6), 60, (0.7, 0.8, 1.0)),
                    ((1.0, -0.6, -1.0), 40, (0.6, 0.9, 1.0)), ((-1.0, -0.6, -1.0), 40, (0.6, 0.9, 1.0))):
        ld = bpy.data.lights.new("l", "POINT")
        ld.energy = e
        ld.color = c
        lo = bpy.data.objects.new("l", ld)
        lo.location = bl(p)
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def shot(name, pos, look, fov=80.0, hide_walls=False, sky=False):
        cam.location = bl(pos)
        d = mathutils.Vector(bl(look)) - mathutils.Vector(bl(pos))
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cd.angle = math.radians(fov)
        for n, ob in objs.items():
            if n.startswith("scr_"):
                ob.hide_render = hide_walls
                ob.data.materials.clear()
                ob.data.materials.append(m_sky if sky else m_vc)
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    shot("eye_walls", (0, 0, 0), (0, -0.35, -1))
    shot("eye_projection", (0, 0, 0), (0, -0.35, -1), sky=True)
    shot("eye_down", (0, 0, 0), (0, -1.1, -0.6), fov=90)
    shot("eye_left", (0, 0, 0), (-1, -0.7, -0.3), fov=90)
    shot("eye_back_right", (0, 0, 0), (1, -0.2, 0.9), fov=90)
    shot("out_front34", (2.6, 1.2, -3.2), (0, -0.7, -0.1), fov=50, hide_walls=True)
    shot("out_side", (3.8, -0.4, -0.3), (0, -0.7, -0.1), fov=50, hide_walls=True)
    shot("out_back34", (-2.4, 1.6, 2.8), (0, -0.7, 0), fov=50, hide_walls=True)
