"""The cockpit's little switches (the Developer 2026-11-09: "higher quality little switches for the cockpit but not crazy").

blender -b --python tools/blender/cockpit_switches.py -- [out.glb]
  writes assets/cockpit/switches.glb: one small vertex-coloured mesh per piece, each in its own switch's frame (game axes: y up out
  of the panel, -z forward; the origin where CockpitDress puts that switch's pivot). CockpitDress._kit appends them into its own
  batches (its atlas material, no extra draw calls), so the pods' layout, the throws and the hands' targets are unchanged:
    toggle_collar     washer, hex nut and threaded bushing, on the switch's thin pad
    toggle_lever      a chromed bat handle
    toggle_big        a heavier lever with a yellow grooved grip (weapon select, order, the blades)
    btn_bezel         the ring round a push-button; btn_cap / btn_cap_red its dished cap
    knob              the fluted screen knob, a skirt and a white pointer
    safety_lever      a master-arm lever, its red tip
    safety_cover      its hinged red cover: lid, cheeks, hinge barrel, a finger tab
    sd_collar         the self-destruct's steel ring; sd_button its red mushroom; sd_cover its big faceted cover
    stick_bezel       a small ring on a stick's head; stick_cap the amber reload button in it; stick_tab the red 120 mm tab
  Under 2.5k triangles fitted, all of it.
"""
import bmesh
import bpy
import math
import os
import sys

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "cockpit", "switches.glb"))

# (the cockpit's palette: CockpitDress C_DARK, C_YEL, C_RED)
DARK = (0.1, 0.105, 0.12)
BLACK = (0.035, 0.035, 0.04)
STEEL = (0.42, 0.43, 0.47)
STEEL_D = (0.26, 0.27, 0.3)
CHROME = (0.78, 0.79, 0.83)
BRASS = (0.62, 0.5, 0.26)
WHITE = (0.92, 0.92, 0.86)
YEL = (0.86, 0.68, 0.16)
RED = (0.8, 0.13, 0.1)
RED_D = (0.5, 0.075, 0.06)

bpy.ops.wm.read_factory_settings(use_empty=True)
BM = None
COL = None
OBJS = []


def bl(p):  # game -> Blender
    return (p[0], -p[2], p[1])


def start():
    global BM, COL
    BM = bmesh.new()
    COL = BM.loops.layers.color.new("Col")


def finish(name):
    me = bpy.data.meshes.new(name)
    BM.to_mesh(me)
    BM.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    OBJS.append(ob)
    print("SWITCH %-14s %4d tris" % (name, sum(len(p.vertices) - 2 for p in me.polygons)))


def paint(f, c, smooth=False):
    f.smooth = smooth
    f.normal_update()
    k = 0.9 + 0.12 * f.normal.z  # (a little baked light: tops lighter, as CockpitDress._bx)
    for lp in f.loops:
        lp[COL] = (c[0] * k, c[1] * k, c[2] * k, 1.0)


def lathe(prof, c, sides=8, smooth=True, at=(0.0, 0.0), cap=True, rot=0.0):
    """A ring of faces round y: prof [(r, y), ...] bottom to top; its own vertices (a hard edge against the next piece)."""
    rings = []
    for r, y in prof:
        rings.append([BM.verts.new(bl((at[0] + r * math.cos(rot + i / sides * math.tau), y, at[1] + r * math.sin(rot + i / sides * math.tau)))) for i in range(sides)])
    for j in range(len(rings) - 1):
        for i in range(sides):
            i2 = (i + 1) % sides
            paint(BM.faces.new((rings[j][i2], rings[j][i], rings[j + 1][i], rings[j + 1][i2])), c, smooth)
    if cap:
        paint(BM.faces.new(list(reversed(rings[-1]))), c)
    BM.normal_update()


def hull(pts, c):
    vs = [BM.verts.new(bl(p)) for p in pts]
    r = bmesh.ops.convex_hull(BM, input=vs)
    for g in r.get("geom_interior", []) + r.get("geom_unused", []):
        if isinstance(g, bmesh.types.BMVert):
            BM.verts.remove(g)
    for g in r["geom"]:
        if isinstance(g, bmesh.types.BMFace):
            paint(g, c)


def box(x0, x1, y0, y1, z0, z1, c):
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], c)


def cylx(x0, x1, y, z, r, c, sides=8):
    """A short cylinder along x (the hinges)."""
    pts = []
    for x in (x0, x1):
        for i in range(sides):
            t = i / sides * math.tau
            pts.append((x, y + r * math.cos(t), z + r * math.sin(t)))
    hull(pts, c)


PAD = 0.003  # (the toggles' thin pads: CockpitDress._toggle_pad)
PIVOT = 0.0108  # (the levers swing about this height, in the collar's mouth: CockpitDress.KIT_PIVOT; the lever pieces are authored about it)
SAFE_PIVOT = 0.0165  # (the safety levers': their collar stands on the hazard pad, CockpitDress.KIT_SAFE_PIVOT)


def ball(y, r, c, sides=10):
    """The lever's swivel, seated in the collar."""
    lathe([(0.0001, y - r), (r * 0.7, y - r * 0.7), (r, y), (r * 0.7, y + r * 0.7), (0.0001, y + r)], c, sides, True, cap=False)

start()
lathe([(0.0142, PAD), (0.0142, PAD + 0.0012), (0.013, PAD + 0.0024)], STEEL_D, 14, False)
lathe([(0.0115, PAD + 0.0024), (0.0115, PAD + 0.0062), (0.0102, PAD + 0.0072)], STEEL, 6, False, rot=0.3)
lathe([(0.0088, PAD + 0.0072), (0.0088, 0.0118)], STEEL_D, 12, True, cap=False)
lathe([(0.0088, 0.0118), (0.0072, 0.0122)], STEEL, 12, False, cap=False)
lathe([(0.0072, 0.0122), (0.0, 0.0102)], BLACK, 12, False, cap=False)
finish("toggle_collar")

start()
P = PIVOT
ball(0.0, 0.0062, STEEL)
lathe([(0.0032, 0.0), (0.0032, 0.012 - P), (0.0042, 0.024 - P), (0.0058, 0.036 - P), (0.0056, 0.041 - P), (0.0034, 0.0452 - P), (0.0, 0.0464 - P)], CHROME, 8, True, cap=False)
finish("toggle_lever")

start()
ball(0.0, 0.0068, STEEL)
lathe([(0.0044, 0.0), (0.0044, 0.03 - P)], CHROME, 8, True, cap=False)
lathe([(0.0066, 0.03 - P), (0.0066, 0.0345 - P)], STEEL_D, 10, False, cap=False)
lathe([(0.0066, 0.0345 - P), (0.0105, 0.036 - P), (0.0105, 0.0425 - P)], YEL, 12, True, cap=False)
lathe([(0.0092, 0.0425 - P), (0.0092, 0.0445 - P)], BLACK, 12, False, cap=False)
lathe([(0.0105, 0.0445 - P), (0.0105, 0.05 - P)], YEL, 12, True, cap=False)
lathe([(0.0092, 0.05 - P), (0.0092, 0.052 - P)], BLACK, 12, False, cap=False)
lathe([(0.0105, 0.052 - P), (0.0105, 0.0575 - P), (0.0082, 0.0602 - P)], YEL, 12, True, cap=False)
lathe([(0.0082, 0.0602 - P), (0.0, 0.0606 - P)], BLACK, 12, False, cap=False)
finish("toggle_big")

BB = 0.008  # (the buttons' pads' top)
start()
lathe([(0.0145, BB), (0.0145, BB + 0.0022), (0.0128, BB + 0.0034)], STEEL_D, 12, False, cap=False)
lathe([(0.0128, BB + 0.0034), (0.0106, BB + 0.0034)], STEEL, 12, False, cap=False)
lathe([(0.0106, BB + 0.0034), (0.0106, BB)], BLACK, 12, False)
finish("btn_bezel")


def cap_mesh(name, c):
    start()
    lathe([(0.0098, BB), (0.0098, 0.0164)], c, 12, True, cap=False)
    lathe([(0.0098, 0.0164), (0.0086, 0.0182), (0.0058, 0.0176), (0.0, 0.0172)], c, 12, False, cap=False)
    finish(name)


cap_mesh("btn_cap", (0.62, 0.64, 0.68))
cap_mesh("btn_cap_red", RED)

start()
lathe([(0.0172, BB), (0.0172, BB + 0.0024), (0.0152, BB + 0.0034)], DARK, 16, False)
N = 16
rings = []
for y in (BB + 0.0034, 0.0222):
    rings.append([BM.verts.new(bl((((0.0128 if i % 2 == 0 else 0.0112) * math.cos(i / N * math.tau)), y, ((0.0128 if i % 2 == 0 else 0.0112) * math.sin(i / N * math.tau))))) for i in range(N)])
for i in range(N):
    i2 = (i + 1) % N
    paint(BM.faces.new((rings[0][i2], rings[0][i], rings[1][i], rings[1][i2])), BLACK)
top = [BM.verts.new(bl((0.0098 * math.cos(i / N * math.tau), 0.0248, 0.0098 * math.sin(i / N * math.tau)))) for i in range(N)]
for i in range(N):
    i2 = (i + 1) % N
    paint(BM.faces.new((rings[1][i2], rings[1][i], top[i], top[i2])), DARK)
paint(BM.faces.new(list(reversed(top))), STEEL_D)
box(-0.0014, 0.0014, 0.0248, 0.0254, -0.0102, 0.0, WHITE)
box(-0.0012, 0.0012, BB + 0.0034, BB + 0.004, -0.0168, -0.0134, WHITE)  # (the skirt's index)
finish("knob")

start()
P = SAFE_PIVOT
ball(0.0, 0.0058, STEEL)
lathe([(0.003, 0.0), (0.003, 0.026 - P)], CHROME, 8, True, cap=False)
lathe([(0.003, 0.026 - P), (0.0066, 0.029 - P), (0.0072, 0.035 - P), (0.005, 0.0385 - P), (0.0, 0.0394 - P)], RED, 10, True, cap=False)
finish("safety_lever")

start()  # (its collar, on the hazard pad, whose top is 12 mm up)
lathe([(0.0118, 0.012), (0.0118, 0.0136), (0.0104, 0.0146)], STEEL_D, 12, False, cap=False)
lathe([(0.0092, 0.0146), (0.0092, 0.018)], STEEL, 6, False, cap=False, rot=0.3)
lathe([(0.0104, 0.0146), (0.0092, 0.0146)], STEEL_D, 12, False, cap=False)
lathe([(0.0092, 0.018), (0.0068, 0.0184)], STEEL, 12, False, cap=False)
lathe([(0.0068, 0.0184), (0.0, 0.016)], BLACK, 12, False, cap=False)
finish("safety_collar")

start()
# (the hinge at the origin, at the back edge; the lid runs forward, -z, shut over the lever)
LX, LZ = 0.018, -0.042
hull([(sx * LX, 0.031, z) for sx in (-1, 1) for z in (-0.002, LZ)] + [(sx * (LX - 0.003), 0.0372, z) for sx in (-1, 1) for z in (-0.005, LZ + 0.003)], RED)
for sx in (-1, 1):
    x0, x1 = sx * LX, sx * (LX - 0.0035)
    hull([(x, y, z) for x in (x0, x1) for (y, z) in ((0.031, -0.002), (0.031, LZ), (0.006, LZ + 0.002), (-0.004, -0.006))], RED)
hull([(sx * 0.008, 0.0325, z) for sx in (-1, 1) for z in (LZ, LZ - 0.007)] + [(sx * 0.008, 0.0355, z) for sx in (-1, 1) for z in (LZ, LZ - 0.005)], YEL)  # (the finger tab)
cylx(-LX, LX, 0.0, 0.0, 0.0042, STEEL_D)
finish("safety_cover")

start()
lathe([(0.0245, 0.012), (0.0245, 0.0152), (0.022, 0.0176)], STEEL, 18, False, cap=False)
lathe([(0.022, 0.0176), (0.0195, 0.0176)], STEEL_D, 18, False, cap=False)
lathe([(0.0195, 0.0176), (0.0195, 0.013)], BLACK, 18, False)
finish("sd_collar")

start()
lathe([(0.0092, 0.012), (0.0092, 0.0222)], STEEL, 10, True, cap=False)
lathe([(0.0092, 0.0222), (0.0178, 0.0222), (0.0188, 0.025), (0.0168, 0.0298), (0.0098, 0.0334), (0.0, 0.0344)], RED, 16, True, cap=False)
finish("sd_button")

start()
# (the hinge at the origin, its back edge; shut it stands over the button: y 0 is 12 mm above the pad)
W, D = 0.04, -0.09
hull([(sx * W, 0.0, z) for sx in (-1, 1) for z in (-0.002, D)] + [(sx * (W - 0.006), 0.03, z) for sx in (-1, 1) for z in (-0.004, D + 0.005)] + [(sx * (W - 0.012), 0.05, z) for sx in (-1, 1) for z in (-0.016, D + 0.016)], RED)
box(-W + 0.004, W - 0.004, -0.0006, 0.0, D + 0.004, -0.006, BLACK)  # (its underside, seen when it's up)
for sx in (-0.012, 0.012):  # (two ribs down the top)
    box(sx - 0.002, sx + 0.002, 0.05, 0.0525, D + 0.018, -0.018, RED_D)
hull([(sx * 0.018, 0.012, z) for sx in (-1, 1) for z in (D, D - 0.008)] + [(sx * 0.018, 0.019, z) for sx in (-1, 1) for z in (D, D - 0.006)], YEL)  # (the finger tab)
cylx(-W + 0.004, W - 0.004, 0.003, -0.001, 0.0056, STEEL_D)
finish("sd_cover")

# --- on the sticks' heads (origin on the head's top, y up): the left thumb's RELOAD button, the right thumb's 120 MM tab ---
AMBER = (0.92, 0.6, 0.12)
start()
lathe([(0.0092, -0.001), (0.0092, 0.003), (0.0076, 0.0042)], STEEL_D, 12, False, cap=False)
lathe([(0.0076, 0.0042), (0.0062, 0.0042)], STEEL, 12, False, cap=False)
lathe([(0.0062, 0.0042), (0.0062, 0.0015)], BLACK, 12, False)
finish("stick_bezel")

start()
lathe([(0.0056, 0.0015), (0.0056, 0.0062)], AMBER, 12, True, cap=False)
lathe([(0.0056, 0.0062), (0.0044, 0.0076), (0.0, 0.0072)], AMBER, 12, False, cap=False)
finish("stick_cap")

start()
hull([(sx * 0.0048, 0.0015, sz * 0.0026) for sx in (-1, 1) for sz in (-1, 1)] + [(sx * 0.0048, 0.0098, sz * 0.0017) for sx in (-1, 1) for sz in (-1, 1)], RED)
box(-0.0032, 0.0032, 0.0098, 0.0102, -0.0008, 0.0008, WHITE)
finish("stick_tab")

# --- the keyboard's well (the origin of each: the hole's centre, on the console's top; KW, KD its half size, WELL its depth) ---
KW, KD = 0.094, 0.045
WELL = 0.06
KEY = (0.38, 0.39, 0.43)
KEY2 = (0.5, 0.51, 0.56)
start()  # (fixed to the well: dark walls, the shutter's two rails, the slit it retracts into on the outboard wall)
box(-KW, -KW + 0.001, -WELL, 0.0, -KD, KD, DARK)
box(KW - 0.001, KW, -WELL, 0.0, -KD, KD, DARK)
box(-KW, KW, -WELL, 0.0, -KD, -KD + 0.001, DARK)
box(-KW, KW, -WELL, 0.0, KD - 0.001, KD, DARK)
for sz in (-1, 1):
    box(-KW + 0.001, KW - 0.001, -0.0165, -0.0135, sz * KD - sz * 0.005, sz * KD - sz * 0.001, STEEL)
box(-KW + 0.001, -KW + 0.0022, -0.0135, -0.0035, -KD + 0.001, KD - 0.001, BLACK)
finish("kbd_fit")

start()  # (the keys, on the well's floor: chunky and plain, four rows, a space bar and one red key)
box(-KW + 0.002, KW - 0.002, -WELL - 0.056, -WELL + 0.003, -KD + 0.002, KD - 0.002, STEEL_D)  # (a block: it rises out of the well, so it has sides)
FLOOR = -WELL + 0.003
box(-KW + 0.003, KW - 0.003, FLOOR, FLOOR + 0.0004, -KD + 0.003, KD - 0.003, BLACK)
PX, PZ = 0.0148, 0.0192
for row in range(4):
    z = -0.0288 + row * PZ
    for i in range(12):
        x = -PX * 5.5 + i * PX
        if row == 3 and 3 <= i <= 8:
            continue
        c = RED if (row == 3 and i == 11) else (KEY2 if row == 0 else KEY)
        hull([(x + sx * 0.0064, FLOOR, z + sz * 0.0086) for sx in (-1, 1) for sz in (-1, 1)] + [(x + sx * 0.0052, FLOOR + 0.0075, z + sz * 0.0072) for sx in (-1, 1) for sz in (-1, 1)], c)
z = -0.0288 + 3 * PZ
hull([(sx * 0.0434, FLOOR, z + sz * 0.0086) for sx in (-1, 1) for sz in (-1, 1)] + [(sx * 0.0422, FLOOR + 0.0075, z + sz * 0.0072) for sx in (-1, 1) for sz in (-1, 1)], KEY)
finish("keyboard")

start()  # (the retracting shutter: slats across its travel, a steel pull along the leading edge; it runs in the rails, 5 mm below the console's top)
N = 13
SW = KW - 0.0015  # (13 slats)
SD = KD - 0.0015
FRAME_C = (0.2, 0.21, 0.24)
FRAME_C2 = (0.29, 0.3, 0.34)
box(-SW, SW, -0.0135, -0.011, -SD, SD, BLACK)
for i in range(N):
    x = -SW + (i + 0.5) * (2 * SW / N)
    hw = SW / N * 0.92
    hull([(x + sx * hw, -0.011, sz * SD) for sx in (-1, 1) for sz in (-1, 1)] + [(x + sx * hw * 0.7, -0.0075, sz * SD) for sx in (-1, 1) for sz in (-1, 1)] + [(x + sx * hw * 0.35, -0.0058, sz * SD) for sx in (-1, 1) for sz in (-1, 1)], FRAME_C2 if i % 2 == 0 else FRAME_C)
box(SW - 0.0065, SW, -0.0135, -0.005, -SD, SD, STEEL_D)
box(SW - 0.0052, SW - 0.0014, -0.005, -0.0043, -0.026, 0.026, STEEL)
finish("kbd_shutter")


bpy.ops.object.select_all(action="DESELECT")
for ob in OBJS:
    ob.select_set(True)
bpy.context.view_layer.objects.active = OBJS[0]
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE")
print("SWITCHES wrote", OUT)
