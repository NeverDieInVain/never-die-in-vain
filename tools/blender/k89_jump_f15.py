"""The Kagerou's F-15J jump unit (the Developer 2026-11-09: "try and reproduce it based on the reference"): hand-built from
art-inbox/kagerou/jumpunitslineart.webp and "jump units.png" (the kit), with the Developer's Meshy (meshy_f15_jumpunit_split.fbx) for the
rough layout only. FLAT: a wide thin paddle, not a pod: a core, a long blade each side running from a tall tip at the top down past the
nozzle, a delta wing each side, four tail surfaces in an X reaching past the nozzle, the nozzle recessed between them. The gimbal: a stalk
from a bracket on the body-side face to a ball on the pivot (art-inbox/kagerou/gimble attachment point.png).

Built straight in MechModel's unit frame, the right unit: metres, the pivot at the origin, z down the unit (+z the exhaust), +x outboard,
-y toward the body. CY: the unit's centre plane. The old pod is tools/blender/k89_jump.py.
Run: blender -b --python tools/blender/k89_jump_f15.py -- [--shots=<dir>]
Out: assets/tsf/k89/k89_jump_f15.glb (unitl / unitr, "<part>_<colour>"), src/k89_jump_f15.blend. The nozzle's mouth: MechV3.UNIT_NOZZLE_F15.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_jump_f15.glb")
CY = 1.5  # the centre plane, behind the pivot (0.8 until the Developer 2026-11-09: "a longer connecting strut to the body so they can gimbal without clipping")
NOZZLE_Z = 2.15  # the nozzle's mouth
INNER_K = 0.84  # the inboard wing and tails shorter: the two units hang 3.1 m apart
LEN = 1.25  # (the Developer 2026-11-09: "make the whole thing about 25% longer": the numbers below are as first drawn, add() stretches them about the pivot)

bpy.ops.wm.read_factory_settings(use_empty=True)
tris = []  # (colour, [x y z ...])
z_scale = LEN


def add(bm, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = []
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        for p in (a, c, b):  # (Godot's winding)
            out += [p.x, p.y, p.z * z_scale]
    tris.append((col, out))


def hull(pts, col):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


def lathe(profile, c, col, sides=12, inward=False):
    """Round the z axis through c (x, y): profile [(r, z)...]."""
    bm = bmesh.new()
    rings = [[bm.verts.new((c[0] + r * math.cos(2 * math.pi * k / sides), c[1] + r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)] for (r, z) in profile]
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            q = [a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]]
            f = bm.faces.new(q)
            f.normal_update()
            mid = sum((v.co for v in q), Vector()) / 4.0
            if (f.normal.dot(Vector((mid.x - c[0], mid.y - c[1], 0.0))) < 0.0) != inward:
                f.normal_flip()
    add(bm, col)
    bm.free()


def disc(r, c, z, col, sides=12):
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((c[0] + r * math.cos(2 * math.pi * k / sides), c[1] + r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)])
    f.normal_update()
    if f.normal.z < 0.0:  # (faces down the unit, out of the nozzle)
        f.normal_flip()
    add(bm, col)
    bm.free()


def cyl(a, b, r, col, sides=10):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    hull([p + (u * math.cos(2 * math.pi * k / sides) + v * math.sin(2 * math.pi * k / sides)) * r for p in (a, b) for k in range(sides)], col)


def ball(c, r, col):
    pts = []
    for la in (-60, -20, 20, 60):
        for k in range(8):
            t = math.pi * k / 4.0 + (0.39 if la in (-20, 60) else 0.0)
            e = math.radians(la)
            pts.append((c[0] + r * math.cos(e) * math.cos(t), c[1] + r * math.sin(e), c[2] + r * math.cos(e) * math.sin(t)))
    pts += [(c[0], c[1] - r, c[2]), (c[0], c[1] + r, c[2])]
    hull(pts, col)


def sec(z, cx, hw, t, cy=CY):
    """A flat hexagonal section: edges at +-hw, the faces +-t over the middle 72%."""
    return [(cx - hw, cy, z), (cx - hw * 0.72, cy + t, z), (cx + hw * 0.72, cy + t, z), (cx + hw, cy, z), (cx + hw * 0.72, cy - t, z), (cx - hw * 0.72, cy - t, z)]


def loft(stations, col):
    """Station by station (z, cx, hw, t): each pair a convex piece, so the outline can waist."""
    for a, b in zip(stations, stations[1:]):
        hull(sec(*a) + sec(*b), col)


def plate(outline, y, t, col, chamfer=0.05):
    """A flat convex plate: outline [(x, z)...] centred on the plane y, half thickness t, its edges chamfered down to a blade."""
    cx = sum(p[0] for p in outline) / len(outline)
    cz = sum(p[1] for p in outline) / len(outline)
    pts = []
    for (x, z) in outline:
        pts.append((x, y, z))
        dx, dz = cx - x, cz - z
        d = math.hypot(dx, dz) or 1.0
        for sy in (-1.0, 1.0):
            pts.append((x + dx / d * chamfer, y + sy * t, z + dz / d * chamfer))
    hull(pts, col)


def tilted(outline, deg, x0, y0, t, col, chamfer=0.05):
    """A flat plate turned deg about the z axis through (x0, y0): an outline's x its distance out from there."""
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    cx = sum(p[0] for p in outline) / len(outline)
    cz = sum(p[1] for p in outline) / len(outline)
    pts = []
    for (r, z) in outline:
        for off, h in ((0.0, 0.0), (chamfer, t), (chamfer, -t)):
            dr, dz = cx - r, cz - z
            d = math.hypot(dr, dz) or 1.0
            rr = r + dr / d * off
            pts.append((x0 + rr * c - h * s, y0 + rr * s + h * c, z + dz / d * off))
    hull(pts, col)




def conform(outline, lift, col, n=5, m=3):
    """A panel lying on the core's rounded face: the convex outline [(x, z)...] cut into cells, each raised lift off the surface."""
    xs = [p[0] for p in outline]
    x0, x1 = min(xs), max(xs)

    def zr(x):
        zz = []
        for (ax, az), (bx, bz) in zip(outline, outline[1:] + outline[:1]):
            if min(ax, bx) - 1e-6 <= x <= max(ax, bx) + 1e-6:
                if abs(bx - ax) < 1e-6:
                    zz += [az, bz]
                else:
                    zz.append(az + (bz - az) * (x - ax) / (bx - ax))
        return min(zz), max(zz)

    for i in range(n):
        xa, xb = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        (a0, a1), (b0, b1) = zr(xa), zr(xb)
        for j in range(m):
            ka, kb = j / m, (j + 1) / m
            cell = [(xa, a0 + (a1 - a0) * ka), (xa, a0 + (a1 - a0) * kb), (xb, b0 + (b1 - b0) * ka), (xb, b0 + (b1 - b0) * kb)]
            hull([(x, core_y(x, z) + lift, z) for x, z in cell] + [(x, core_y(x, z) - 0.05, z) for x, z in cell], col)



# --- The core: flat, tapering to the top, narrowing toward the nozzle ----------------------------
# (the Developer 2026-11-09: "reads a bit too pancake, the central bit should be more rounded with depth": a rounded section, deep on the
# outer face; the body side shallower, the gimbal's room. Stations: z, half width, depth out, depth in)
CORE = [(-2.28, 0.15, 0.11, 0.1), (-2.05, 0.33, 0.28, 0.24), (-1.75, 0.5, 0.46, 0.34), (-1.3, 0.62, 0.64, 0.4), (-0.2, 0.67, 0.74, 0.42), (1.05, 0.62, 0.66, 0.4), (1.7, 0.46, 0.46, 0.34), (2.02, 0.4, 0.36, 0.3)]


def core_at(z):
    if z <= CORE[0][0]:
        return CORE[0][1:]
    for p, q in zip(CORE, CORE[1:]):
        if z <= q[0]:
            k = (z - p[0]) / (q[0] - p[0])
            return tuple(p[i] + (q[i] - p[i]) * k for i in range(1, 4))
    return CORE[-1][1:]


def core_y(x, z):
    """The core's outer face at (x, z)."""
    hw, out, _ = core_at(z)
    return CY + out * math.sqrt(max(0.0, 1.0 - (x / hw) ** 2))


def core_sec(z, hw, out, inn, sides=14):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * k / sides
        pts.append((hw * math.cos(t), CY + (out if math.sin(t) > 0.0 else inn) * math.sin(t), z))
    return pts


for p_, q_ in zip(CORE, CORE[1:]):
    hull(core_sec(*p_) + core_sec(*q_), "lt")

# --- The long blades each side: a tall tip at the top (the outboard taller), down the whole unit and on past the nozzle ---------------
for sx, top, tail in ((1.0, -2.95, 4.95), (-1.0, -2.55, 4.6)):
    loft([(top, 0.76 * sx, 0.015, 0.012), (-2.1, 0.72 * sx, 0.2, 0.15), (-1.15, 0.8 * sx, 0.33, 0.27), (0.25, 0.8 * sx, 0.33, 0.27),
          (1.25, 0.7 * sx, 0.25, 0.2), (2.1, 0.64 * sx, 0.14, 0.11)], "lt")
    # (the control surface: its own piece from the blade's end, narrow, on past the nozzle)
    plate([(0.5 * sx, 1.72), (0.86 * sx, 1.9), (0.8 * sx, 3.7), (0.68 * sx, tail), (0.6 * sx, 3.9)], CY, 0.07, "dk", 0.05)

# --- The delta wings (flat, the widest part of the unit) ------------------------------------------
WING_DOWN = 0.66  # (the Developer 2026-11-09: "move the entire left and right wing structures down by 25%": a quarter of the wing's own 2.65 m)
for sx, k in ((1.0, 1.0), (-1.0, INNER_K)):
    # (the lower root further in: the blade narrows down there, so it stays seated)
    o = [(0.96, -1.5 + WING_DOWN), (1.58 * k, -0.5 + WING_DOWN), (1.66 * k, 0.05 + WING_DOWN), (0.72, 1.15 + WING_DOWN)]
    plate([(x * sx, z) for x, z in o], CY, 0.08, "lt", 0.09)
    # its navy tip panel
    plate([(1.3 * k * sx, -0.86 + WING_DOWN), (1.56 * k * sx, -0.47 + WING_DOWN), (1.63 * k * sx, 0.04 + WING_DOWN), (1.3 * k * sx, 0.46 + WING_DOWN)], CY, 0.093, "dk", 0.03)

# --- The four tail surfaces in an X, down past the nozzle -----------------------------------------
TAIL = [(0.0, 1.5), (1.0, 2.35), (1.1, 3.5), (0.72, 4.7), (0.14, 3.25)]  # (out from the blade, down: the pentagon of the line art)
for sx, k in ((1.0, 1.0), (-1.0, INNER_K)):
    for sy, kk in ((1.0, 1.0), (-1.0, 0.8)):  # (the body-side pair shorter: clear of the thighs)
        o = [(r * k * kk, 1.45 + (z - 1.45) * (0.78 + 0.22 * kk)) for r, z in TAIL]
        a = sy * 28.0
        if sx < 0.0:
            a = 180.0 - a
        tilted(o, a, 0.5 * sx, CY + 0.06 * sy, 0.045, "lt", 0.05)

PLAIN_N = len(tris)  # (the shape so far: the stand-in for range, k89_jump_f15_plain.glb, MechV3 JUMP_PLAIN)
# --- The face: stepped plates, an intake, the seams (the line art's layered panels) -------------------
conform([(-0.32, -1.2), (0.32, -1.2), (0.47, -0.72), (0.47, 0.34), (0.3, 0.92), (-0.3, 0.92), (-0.47, 0.34), (-0.47, -0.72)], 0.02, "dk", 6, 4)
conform([(-0.2, -0.86), (0.2, -0.86), (0.34, -0.52), (0.34, -0.06), (0.2, 0.24), (-0.2, 0.24), (-0.34, -0.06), (-0.34, -0.52)], 0.05, "lt", 4, 3)
conform([(-0.26, 0.42), (0.26, 0.42), (0.1, 0.82), (-0.1, 0.82)], 0.045, "lt", 3, 1)
# the intake's hex, up where the core narrows: a frame, the dark mouth, each one clean piece following the face (cells read jagged there)
# ("bay": the game's near-black; "fr" and "groove" on a unit are its bright heat-weathered metal)
for col, r, lift in (("dk", 0.23, 0.025), ("bay", 0.15, 0.05)):
    hx = [(r * math.cos(math.pi * k / 3.0 + math.pi / 6.0), -1.52 + r * 1.25 * math.sin(math.pi * k / 3.0 + math.pi / 6.0)) for k in range(6)]
    hull([(x, core_y(x, z) + lift, z) for x, z in hx] + [(x, core_y(x, z) - 0.06, z) for x, z in hx], col)
# the seams across the blades
for sx in (1.0, -1.0):
    for z in (-1.0, 0.1):
        hull([(x * sx, y, zz) for x in (0.58, 1.02) for y in (CY + 0.265, CY + 0.285) for zz in (z - 0.02, z + 0.02)], "groove")
    # the vent slots on the blade's face, a short row
    for k in range(3):
        z = 0.42 + k * 0.17
        hull([(x * sx, y, zz) for x in (0.64, 0.92) for y in (CY + 0.2, CY + 0.272) for zz in (z - 0.04, z + 0.04)], "groove")

# --- The nozzle, recessed between the tails -------------------------------------------------------
NR = 0.36
C = (0.0, CY)
lathe([(NR * 1.08, 1.92), (NR * 1.06, NOZZLE_Z - 0.02), (NR, NOZZLE_Z)], C, "fr", 12)
lathe([(NR, NOZZLE_Z), (NR * 0.82, NOZZLE_Z - 0.09), (NR * 0.6, NOZZLE_Z - 0.17)], C, "groove", 12, inward=True)
disc(NR * 0.62, C, NOZZLE_Z - 0.17, "groove", 12)
lathe([(NR * 0.6, NOZZLE_Z - 0.166), (NR * 0.38, NOZZLE_Z - 0.166)], C, "glow", 12)
lathe([(NR * 0.38, NOZZLE_Z - 0.166), (NR * 0.3, NOZZLE_Z - 0.11), (0.01, NOZZLE_Z - 0.04)], C, "fr", 12)

# --- The retro vents (the Developer 2026-11-09: "dont have the retro nozzle protruding... front and rear flat pancake style vents"): a flat
# slit each face on the core's shoulder, where the skin already slopes up to the nose, near flush. The jets: MechV3.UNIT_RETRO_F15.
def core_y_in(x, z):
    """The core's body-side face at (x, z)."""
    hw, _, inn = core_at(z)
    return CY - inn * math.sqrt(max(0.0, 1.0 - (x / hw) ** 2))


for surf, sy in ((core_y, 1.0), (core_y_in, -1.0)):
    for col, hx, z0, z1, lift in (("dk", 0.27, -2.03, -1.87, 0.015), ("bay", 0.22, -2.0, -1.9, 0.03)):
        o = [(-hx, (z0 + z1) * 0.5), (-hx + 0.05, z0), (hx - 0.05, z0), (hx, (z0 + z1) * 0.5), (hx - 0.05, z1), (-hx + 0.05, z1)]
        hull([(x, surf(x, z) + sy * lift, z) for x, z in o] + [(x, surf(x, z) - sy * 0.06, z) for x, z in o], col)

# --- The gimbal: the bracket on the body-side face, the stalk, the ball on the pivot -------------------
z_scale = 1.0  # (the gimbal keeps its shape)
BK = CY - 0.4
hull([(x, y, z) for x in (-0.4, 0.4) for y in (BK - 0.03, BK + 0.14) for z in (-0.52, 0.52)], "dk")
for sx in (-1.0, 1.0):  # (the yoke's cheeks)
    hull([(sx * x, y, z) for x in (0.2, 0.32) for y in (BK - 0.2, BK) for z in (-0.26, 0.26)], "fr")
hull([(x, y, z) for x in (0.32, 0.345) for y in (BK - 0.12, BK - 0.02) for z in (-0.08, 0.08)], "hazard")
cyl((0, BK - 0.02, 0), (0, 0.12, 0), 0.15, "fr")
cyl((0, BK - 0.02, 0), (0, BK - 0.45, 0), 0.19, "dk")  # (the strut's sleeve at the unit end)
cyl((0, 0.3, 0), (0, 0.17, 0), 0.2, "groove")
ball((0, 0.06, 0), 0.24, "fr")

# --- Into Blender: right as built, left mirrored ------------------------------------------------
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07), "glow": (1.0, 0.55, 0.25), "hazard": (0.95, 0.72, 0.1), "bay": (0.03, 0.035, 0.04)}
sc = bpy.context.scene
mats = {}


def export(src, path):
    for ob in list(sc.objects):
        bpy.data.objects.remove(ob)
    for me_ in list(bpy.data.meshes):  # (the names free: the game reads the colour off "<part>_<colour>", a ".001" would lose it)
        bpy.data.meshes.remove(me_)
    count = 0
    for name, side in (("unitl", -1.0), ("unitr", 1.0)):
        by_col = {}
        for col, t in src:
            o = by_col.setdefault(col, [])
            for i in range(0, len(t), 9):
                tri = [(side * t[i + 3 * j], t[i + 3 * j + 1], t[i + 3 * j + 2]) for j in range(3)]
                if side < 0.0:
                    tri = [tri[0], tri[2], tri[1]]
                for p in tri:
                    o += list(p)
        for col, t in by_col.items():
            me = bpy.data.meshes.new("%s_%s" % (name, col))
            vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
            me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
            me.validate()
            if col not in mats:
                mats[col] = bpy.data.materials.new(col)
                mats[col].diffuse_color = COL[col] + (1.0,)
            me.materials.append(mats[col])
            ob = bpy.data.objects.new(me.name, me)
            ob.color = COL[col] + (1.0,)
            sc.collection.objects.link(ob)
            count += len(vs) // 3
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
    print("K89 JUMP F15: %s (%d triangles a unit)" % (path, count // 2))


full = list(tris)
del tris[PLAIN_N:]
z_scale = LEN
disc(NR, C, NOZZLE_Z, "groove", 8)  # (the stand-in's nozzle: a dark disc)
export(list(tris), OUT.replace(".glb", "_plain.glb"))
export(full, OUT)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "k89_jump_f15.blend"))
print("K89 JUMP F15 nozzle (0, %.3f, %.4f); retro vents z %.4f" % (CY, NOZZLE_Z * LEN, -1.95 * LEN))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    # (Blender's frame here: x the unit's x, -y its z, so the top of the unit is +y; z its y, so the outer face looks up +z)
    for o in list(sc.objects):
        if o.name.startswith("unitl"):
            o.hide_render = True
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 700, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 11.0
    os.makedirs(shots, exist_ok=True)
    target = Vector((0.0, -1.2, CY))
    for view, d in (("outer", (0, 0, 1)), ("outer34", (0.6, -0.15, 1)), ("side", (1, 0, 0.001)), ("body", (0, 0, -1)), ("bottom34", (0.35, -1, 0.6)), ("top34", (0.35, 1, 0.6))):
        back = Vector(d).normalized()
        cam.location = target + back * 20.0
        right = Vector((0, 1, 0)).cross(back).normalized()
        up = back.cross(right)
        cam.rotation_euler = Matrix((right, up, back)).transposed().to_4x4().to_euler()
        sc.render.filepath = os.path.join(shots, "f15_%s.png" % view)
        bpy.ops.render.render(write_still=True)
