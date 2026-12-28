"""The cockpit's flight sticks (v2, 2026-10-20; straightened and booted 2026-10-20 pm): a bold mech-military HOTAS grip
on a straight shaft, in a two-piece rubber boot.

blender -b --python tools/blender/cockpit_stick.py -- [out.glb]
  writes assets/cockpit/stick_grip.glb (scripts/cockpit.gd): four meshes, vertex-coloured (one material), in the
  stick node's own space (game: Y up, -Z forward; the origin on the console top, the pivot):
    "stick"    one closed piece, on the pivot's axis all the way up: the straight shaft (a yellow / black hazard
               band), a metal collar, the gunmetal grip (finger grooves in front, a gentle palm swell behind; no side
               lumps), and the light grey head cap reaching forward over the index finger with an amber edge line;
               the trigger guard and the dark bezels the buttons sit in (each closed);
    "trigger"  the curved trigger blade, in its own pivot's space (TRIGGER_PIVOT below, the game turns it when firing);
    "boot"     the boot's base (static): a metal ring on the console and a rubber skirt with a lip, closed inside;
    "boot_top" the bellows (rides with the stick): from inside the skirt up to a clamp on the shaft, closed, so the
               shaft never pokes through it and the opening is covered at every deflection (its foot stays inside
               the skirt up to the stick's full travel, ~0.5 rad).
Kept for the game: the hands' grip frame (the stick at y 0.36: the fingers wrap at y 0.34-0.42, the index the
highest), the head's top platform at y 0.436 (the buttons of scripts/cockpit_dress.gd sit on it: the fire button
at z -0.025, the hat / selector at z +0.008..0.012), the left stick mirrored (x -1) by the game.
2026-10-20 (the Developer's playtest #2: "the bulbous bit on the side doesn't look good, the moulded housing on the
lower part is see-through when you pull the joystick back, the stick itself doesn't look straight"): the grip no
longer sweeps forward off the shaft's line, its pinky-shelf flare and inboard thumb bump are gone, the pinched neck
is a straight shaft into a collar, and the static bellows (the shaft cut through its wall when pulled back, and
its open top showed the console through it) is now the skirt + riding bellows above.
"""
import bpy, bmesh, sys, os, math

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = a[0] if a else os.path.join(ROOT, "assets", "cockpit", "stick_grip.glb")
os.makedirs(os.path.dirname(OUT), exist_ok=True)

C_GUN = (0.11, 0.115, 0.13)  # the grip: dark gunmetal
C_GUN2 = (0.075, 0.078, 0.09)  # its grooves
C_CAP = (0.66, 0.68, 0.72)  # the head cap and trim: light grey
C_SHAFT = (0.16, 0.165, 0.18)
C_METAL = (0.36, 0.37, 0.4)
C_BEZEL = (0.04, 0.042, 0.05)
C_RUBBER = (0.05, 0.052, 0.06)
C_YEL = (0.86, 0.66, 0.1)
C_BLK = (0.03, 0.03, 0.035)
C_AMBER = (1.0, 0.55, 0.08)
SIDES = 16
TOP = 0.436
TRIGGER_PIVOT = (0.0, 0.407, -0.05)
SHAFT_R = 0.0175  # the shaft: one radius, straight up the pivot's axis
GRIP0 = 0.29  # the grip's foot (the collar under it)
GROOVES = (0.342, 0.366, 0.391)  # the middle, ring and little fingers (CockpitDress.FINGER_Y)


def bl(p):  # game -> Blender
    return (p[0], -p[2], p[1])


class Builder:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Col")

    def ring_strip(self, rings, colour_of, cap_top=None, cap_bottom=None):
        """rings: [[(x, y, z) * n]]; colour_of(j, k) -> the face's colour (between ring j and j+1, side k)."""
        vs = [[self.bm.verts.new(bl(p)) for p in r] for r in rings]
        n = len(rings[0])
        for j in range(len(rings) - 1):
            for k in range(n):
                k2 = (k + 1) % n
                self._face([vs[j][k], vs[j][k2], vs[j + 1][k2], vs[j + 1][k]], colour_of(j, k))
        if cap_bottom:
            self._fan(vs[0], cap_bottom, True)
        if cap_top:
            self._fan(vs[-1], cap_top, False)

    def _fan(self, ring, c, flip):  # (a cap as a fan round its centre: never a bent n-gon)
        cen = [sum(v.co[i] for v in ring) / len(ring) for i in range(3)]
        cv = self.bm.verts.new(cen)
        n = len(ring)
        for k in range(n):
            f = [ring[k], ring[(k + 1) % n], cv]
            self._face(list(reversed(f)) if flip else f, c)

    def _face(self, verts, c):
        f = self.bm.faces.new(verts)
        for lp in f.loops:
            lp[self.col] = (*c, 1.0)

    def lathe(self, prof, colour_of, n=SIDES):
        """A closed surface of revolution round the y axis: prof [(y, r)] from the bottom's centre (r 0) round to
        the top's (r 0); colour_of(j) for the band between prof[j] and prof[j + 1]."""
        mid = prof[1:-1]
        rings = [circle(0, y, 0, r, n) for y, r in mid]
        self.ring_strip(rings, lambda j, k: colour_of(j + 1), cap_bottom=colour_of(0), cap_top=colour_of(len(prof) - 2))

    def commit(self, smooth=True):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for p in me.polygons:
            p.use_smooth = smooth
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def circle(cx, y, cz, r, n=SIDES, rz=None):
    rz = rz or r
    return [(cx + r * math.cos(2 * math.pi * (k + 0.5) / n), y, cz + rz * math.sin(2 * math.pi * (k + 0.5) / n)) for k in range(n)]


def grip_section(y):
    """The grip's section at height y: (half width, front, back) and the groove depth. Straight: centred on the
    shaft's axis at every height; the palm swells gently behind, the head reaches forward under the cap."""
    t = min(max((y - GRIP0) / (TOP - GRIP0), 0.0), 1.0)
    swell = math.sin(math.pi * t)
    foot = 0.92 + 0.08 * min(1.0, (y - GRIP0) / 0.012)  # (the foot rounded in onto the collar)
    w = (0.033 + 0.003 * swell) * foot
    front = (0.044 + 0.003 * swell + 0.012 * max(0.0, (t - 0.75) / 0.25)) * foot  # (the head reaches forward)
    back = (0.04 + 0.005 * swell) * foot
    groove = 0.0
    for gy in GROOVES:
        groove = max(groove, 0.005 * math.exp(-((y - gy) / 0.007) ** 2))
    return w, front, back, groove


def grip_ring(y):
    w, front, back, groove = grip_section(y)
    pts = []
    for k in range(SIDES):
        th = 2 * math.pi * (k + 0.5) / SIDES
        cx, czz = math.cos(th), math.sin(th)
        e = 2.4
        sx = math.copysign(abs(cx) ** (2 / e), cx)
        sz = math.copysign(abs(czz) ** (2 / e), czz)
        z = (front if czz < 0 else back) * sz
        if czz < 0:
            z += groove * czz * czz
        pts.append((w * sx, y, z))
    return pts


bpy.ops.wm.read_factory_settings(use_empty=True)

# --- the stick: one closed strip, shaft -> collar -> grip -> head cap, then the guard and the bezels ---
S = Builder("stick")
rings, kinds = [], []
for y in [-0.02, 0.12, 0.16, 0.172, 0.184, 0.196, 0.208, 0.22, 0.232, 0.244, 0.256]:
    rings.append(circle(0, y, 0, SHAFT_R))
    kinds.append("shaft")
for y, r in ((0.262, 0.021), (0.278, 0.021), (0.284, 0.024)):  # the collar
    rings.append(circle(0, y, 0, r))
    kinds.append("collar")
gy = [GRIP0 + (0.424 - GRIP0) * k / 18 for k in range(19)]
for y in gy:
    rings.append(grip_ring(y))
    kinds.append("grip")
# the head cap: undercut lip, reaching forward, the amber edge line, flat on top at TOP
for y, sc, dz in ((0.421, 1.02, -0.004), (0.425, 1.14, -0.008), (0.428, 1.16, -0.01), (0.4295, 1.16, -0.01), (0.433, 1.12, -0.009), (TOP, 1.04, -0.008)):
    rings.append([(x * sc, y, z * sc + dz) for x, _, z in grip_ring(0.424)])
    kinds.append("cap")
ycol = [r[0][1] for r in rings]


def stick_col(j, k):
    kd = kinds[j]
    if kd == "shaft":
        return C_YEL if 2 <= j <= 9 and ((k + j) // 2) % 2 == 0 else (C_BLK if 2 <= j <= 9 else C_SHAFT)
    if kd == "collar":
        return C_METAL
    if kd == "grip":
        return C_GUN2 if any(abs(ycol[j] - g) < 0.006 for g in GROOVES) and 5 <= k <= 10 else C_GUN
    return C_AMBER if kinds[j + 1] == "cap" and abs(ycol[j] - 0.428) < 1e-4 else C_CAP


S.ring_strip(rings, stick_col, cap_top=C_CAP, cap_bottom=C_SHAFT)
# the bezels the buttons sit in: the fire button's well and the hat / selector's, dark rings set into the cap (closed)
for c, r in (((0.0, TOP, -0.025), 0.016), ((0.0, TOP, 0.009), 0.013)):
    outer = circle(c[0], TOP - 0.002, c[2], r, 12)
    outer_top = circle(c[0], TOP + 0.004, c[2], r, 12)
    inner_top = circle(c[0], TOP + 0.004, c[2], r * 0.72, 12)
    inner = circle(c[0], TOP + 0.001, c[2], r * 0.72, 12)
    S.ring_strip([circle(c[0], TOP - 0.002, c[2], r * 0.72, 12), outer, outer_top, inner_top, inner], lambda j, k: C_BEZEL, cap_top=C_BLK, cap_bottom=C_BEZEL)
# the trigger guard: a loop from the grip's front below the trigger, forward and up under the cap
gp = [(0.0, 0.372, -0.04), (0.0, 0.372, -0.074), (0.0, 0.392, -0.088), (0.0, 0.415, -0.084), (0.0, 0.424, -0.068)]
guard_rings = []
for i, p in enumerate(gp):
    q = gp[min(i + 1, len(gp) - 1)]
    pp = gp[max(i - 1, 0)]
    dy, dz = q[1] - pp[1], q[2] - pp[2]
    ln = math.hypot(dy, dz)
    ny, nz = -dz / ln, dy / ln  # (the loop's normal in the y-z plane)
    guard_rings.append([(p[0] + sx * 0.0055, p[1] + ny * sn * 0.003, p[2] + nz * sn * 0.003) for sx, sn in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
S.ring_strip(guard_rings, lambda j, k: C_METAL, cap_top=C_METAL, cap_bottom=C_METAL)
stick = S.commit()

# --- the trigger blade (its pivot's space): a curved blade hanging down and forward, a ridged face ---
T = Builder("trigger")
pts = [(0.0, 0.0, 0.0), (0.0, -0.01, -0.008), (0.0, -0.02, -0.011), (0.0, -0.029, -0.009), (0.0, -0.034, -0.004)]
tr = []
for i, p in enumerate(pts):
    hw = 0.0065 - 0.0015 * i / 4
    th = 0.0026
    tr.append([(p[0] - hw, p[1], p[2] - th), (p[0] + hw, p[1], p[2] - th), (p[0] + hw, p[1], p[2] + th), (p[0] - hw, p[1], p[2] + th)])
T.ring_strip(tr, lambda j, k: C_CAP if k == 0 else C_METAL, cap_top=C_METAL, cap_bottom=C_METAL)
T.commit(smooth=False)

# --- the boot's base (static): a metal ring flush on the console, a rubber skirt and its lip, closed inside ---
B = Builder("boot")
skirt = [(-0.004, 0.0), (-0.004, 0.062), (0.003, 0.062), (0.006, 0.056), (0.02, 0.053), (0.03, 0.05), (0.035, 0.046),
         (0.035, 0.0405), (0.026, 0.0395), (0.006, 0.0395), (0.006, 0.0)]
B.lathe(skirt, lambda j: C_METAL if j <= 1 else C_RUBBER)
B.commit()

# --- the bellows (rides with the stick): from inside the skirt up in folds to a clamp ring round the shaft ---
U = Builder("boot_top")
bel = [(0.004, 0.0), (0.004, 0.0365)]
for k in range(1, 9):
    y = 0.004 + 0.066 * k / 8
    bel.append((y, 0.0365 - 0.015 * (k / 8) + (0.0035 if k % 2 else 0.0)))
bel += [(0.072, 0.0205), (0.081, 0.0205), (0.083, 0.0)]  # the clamp (the shaft runs up through its top)
U.lathe(bel, lambda j: C_METAL if j >= len(bel) - 3 else C_RUBBER)
U.commit()

for o in bpy.context.scene.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True)
print("CKSTICK wrote %s: %s" % (OUT, ", ".join("%s %d tris" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in bpy.context.scene.objects)))
