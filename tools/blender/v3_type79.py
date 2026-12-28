"""V3's sword: the Type-79 CQB blade (the Developer 2026-10-14, their concept art-inbox/type79-cqb-sword.webp),
modelled in Blender as its own object. A single-edged curved sabre, the edge on the convex (lower) side, a
clipped point; a forte with four holes, the TYPE-79-CQB plate and a fuller under the spine; a heavy hilt with
a slotted clamp band, a hooked upper arm, the grip raked back off the blade's line (ribbed collar, wrapped
handle, a pommel cap), a rounded finger notch under the grip and a flat prong running back under it.

Size (lore, roughly): a TSF close-combat blade between the Type-65 knife and the Type-74 long sword:
9.6 m overall (the 18 m machine's hip height or so), the blade 6.2 m, the grip 2.3 m (two TSF fists).
Traced off the concept: 1 px = SCALE m.

Frame: metres, Godot's axes, the grip's axis along y (the pommel down, -y), the fist's middle at the
origin, the blade's flat across x, the edge facing -z (forward, the fingers' side). The blade rises out of
the top of the fist, leaning back over the wrist by the hilt's rake (as drawn).

Run: blender -b --python tools/blender/v3_type79.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_type79.blend, assets/tsf/v3/v3_type79.glb (one mesh "sword", UV-mapped, its
     material the baked albedo), assets/tsf/v3/v3_type79_albedo.png (the bake, 1024 px).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_type79.glb")
SCALE = 0.005  # m per px of the concept (2000 x 667)
COL = {"steel": (0.37, 0.35, 0.32), "plate": (0.28, 0.27, 0.25), "edge": (0.6, 0.6, 0.58),
       "grip": (0.07, 0.07, 0.08), "line": (0.05, 0.05, 0.05)}

# The grip's axis in the concept (its root by the hook, the pommel's end) and the fist's middle on it.
G_ROOT = Vector((1510.0, 238.0))
G_END = Vector((1962.0, 88.0))
FIST = 0.43  # (fraction along the grip: about x 1705 in the concept)
_ga = Vector((G_END.x - G_ROOT.x, -(G_END.y - G_ROOT.y))).normalized()  # (u right, v up)
_org = G_ROOT.lerp(G_END, FIST)
_th = -(math.pi / 2.0 + math.atan2(_ga.y, _ga.x))  # turns the grip's axis to point down
_c, _s = math.cos(_th), math.sin(_th)


BLADE_LEN = 1.15  # (the Developer 2026-10-27: the blade 15% longer, the hilt and grip as they were)
BLADE_ROOT = 1196.0  # (the concept's px where the hilt starts: the blade runs from here to the tip at px 35)


def P(px, py, x=0.0):
    """A concept pixel (and a thickness x, m) -> Blender coords (Godot (x, y, z) -> Blender (x, -z, y))."""
    if px < BLADE_ROOT:
        px = BLADE_ROOT - (BLADE_ROOT - px) * BLADE_LEN
    u, v = (px - _org.x) * SCALE, -(py - _org.y) * SCALE
    a, y = _c * u - _s * v, _s * u + _c * v
    return Vector((x, -a, y))


bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


def add(bm, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
    for f in bm.faces:
        out += [v.co.copy() for v in f.verts]  # (copies: the bmesh is freed)


def _finish(bm, col, bevel, angle=0.5):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > angle]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


def slab(prof, x0, x1, col, bevel=0.0, holes=()):
    """A concept-pixel outline (may be concave) extruded across x0 .. x1 (m); hole outlines cut through."""
    def obj(name, p, a, b):
        bm = bmesh.new()
        va = [bm.verts.new(P(px, py, a)) for (px, py) in p]
        vb = [bm.verts.new(P(px, py, b)) for (px, py) in p]
        bm.faces.new(va)
        bm.faces.new(vb[::-1])
        for k in range(len(p)):
            bm.faces.new([va[k], vb[k], vb[(k + 1) % len(p)], va[(k + 1) % len(p)]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if not holes:
            return bm
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o
    if not holes:
        _finish(obj("_s", prof, x0, x1), col, bevel)
        return
    body = obj("_body", prof, x0, x1)
    cutters = []
    for k, h in enumerate(holes):
        c = obj("_cut%d" % k, h, x0 - 0.3, x1 + 0.3)
        cutters.append(c)
        mod = body.modifiers.new("cut%d" % k, "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = c
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_object(body, dg)
    for o in [body] + cutters:
        bpy.data.objects.remove(o)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    _finish(bm, col, bevel, 1.2)  # (not the holes' facets)


def both(prof, inner, outer, col, bevel=0.0):
    """A thin plate on both faces: x from inner to outer (m) on +x and mirrored on -x."""
    slab(prof, inner, outer, col, bevel)
    slab(prof, -outer, -inner, col, bevel)


def circle(cx, cy, r, n=12):
    return [(cx + r * math.cos(2 * math.pi * k / n), cy + r * math.sin(2 * math.pi * k / n)) for k in range(n)]


def interp(tbl, px):
    for (x0, y0), (x1, y1) in zip(tbl, tbl[1:]):
        if x0 <= px <= x1:
            return y0 + (y1 - y0) * (px - x0) / (x1 - x0)
    return tbl[0][1] if px < tbl[0][0] else tbl[-1][1]


# --- The blade: lofted stations from the clipped point back into the hilt. Section: a flat spine on top,
# flat faces down to the edge bevel, the bevel closing to the edge. ---------------------------------
SPINE = [(35, 356), (60, 350), (100, 357), (180, 374), (260, 387), (340, 400), (420, 410), (500, 416), (580, 418),
         (660, 413), (740, 407), (820, 398), (900, 390), (980, 375), (1060, 359), (1140, 343), (1190, 336), (1300, 330)]
EDGE = [(35, 360), (60, 400), (100, 440), (140, 452), (180, 464), (220, 475), (260, 485), (340, 496), (380, 503),
        (420, 511), (500, 520), (580, 521), (660, 521), (740, 522), (820, 517), (900, 510), (980, 501), (1060, 489),
        (1140, 475), (1220, 461), (1300, 447)]
T_SPINE = 0.075  # half thickness at the spine (m)
T_EDGE = 0.008
BEVEL_PX = 30.0  # the edge bevel's height (px), the sheet's bright band
stations = [35, 42, 60, 100, 140, 180, 220, 260, 300, 340, 380, 420, 460, 500, 560, 620, 680, 740, 800, 860, 920,
            980, 1040, 1100, 1160, 1220, 1280]
bm = bmesh.new()
rings = []
for px in stations:
    top, bot = interp(SPINE, px), interp(EDGE, px)
    h = bot - top
    tip = min(1.0, (px - 35) / 70.0)  # (the point thins to nothing)
    ts, bev = T_SPINE * (0.25 + 0.75 * tip), min(BEVEL_PX, h * 0.45)
    sec = [(-ts, top), (ts, top), (ts, bot - bev), (T_EDGE, bot), (-T_EDGE, bot), (-ts, bot - bev)]
    rings.append([bm.verts.new(P(px, py, x)) for (x, py) in sec])
for r0, r1 in zip(rings, rings[1:]):
    for k in range(6):
        bm.faces.new([r0[k], r0[(k + 1) % 6], r1[(k + 1) % 6], r1[k]])
bm.faces.new(rings[0][::-1])
bm.faces.new(rings[-1])
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0005)
_finish(bm, "steel", 0.0)

# The edge bevel's bright band (a skin just over the bevel faces).
bm = bmesh.new()
rings = []
for px in stations[1:]:
    top, bot = interp(SPINE, px), interp(EDGE, px)
    h = bot - top
    tip = min(1.0, (px - 35) / 70.0)
    ts, bev = T_SPINE * (0.25 + 0.75 * tip), min(BEVEL_PX, h * 0.45)
    rings.append([bm.verts.new(P(px, py, x)) for (x, py) in
                  ((ts + 0.006, bot - bev), (T_EDGE + 0.004, bot), (-T_EDGE - 0.004, bot), (-ts - 0.006, bot - bev))])
for r0, r1 in zip(rings, rings[1:]):
    for k in range(3):
        bm.faces.new([r0[k], r0[k + 1], r1[k + 1], r1[k]])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
for f in bm.faces:  # (outward: away from the blade's middle plane)
    c = f.calc_center_median()
    if f.normal.x * c.x < 0.0:
        f.normal_flip()
add(bm, "edge")
bm.free()

# The fuller: a dark groove under the spine from the forte to a third of the way from the point.
FUL = [(px, interp(SPINE, px) + 9) for px in range(230, 1180, 50)] + \
      [(px, interp(SPINE, px) + 20) for px in range(1130, 180, -50)]
both(FUL, T_SPINE - 0.012, T_SPINE + 0.004, "line")
# A long panel line down the blade's middle, from the hilt to the "//" mark.
MID = [(px, interp(EDGE, px) - 44) for px in range(560, 1250, 60)] + \
      [(px, interp(EDGE, px) - 38) for px in range(1220, 530, -60)]
both(MID, T_SPINE - 0.01, T_SPINE + 0.003, "line")
# The TYPE-79-CQB plate (a darker inset plate; the lettering is the livery's job) and the "//" ticks.
both([(595, 470), (870, 466), (888, 485), (612, 490)], T_SPINE - 0.01, T_SPINE + 0.012, "plate", 0.008)
both([(553, 470), (566, 470), (552, 486), (539, 486)], T_SPINE - 0.01, T_SPINE + 0.006, "line")
both([(575, 470), (588, 470), (574, 486), (561, 486)], T_SPINE - 0.01, T_SPINE + 0.006, "line")

# --- The hilt: one thick plate from the forte up through the clamp and the hook, round the finger notch,
# along the prong to its slanted end, back along the lower edge (the blade's convex line runs on into it).
HILT = [(1196, 336), (1230, 318), (1270, 296), (1285, 268), (1284, 243), (1318, 193), (1346, 190),
        (1360, 200), (1430, 135), (1447, 128), (1460, 135), (1478, 162), (1470, 174), (1456, 182), (1455, 196),
        (1475, 205), (1505, 203), (1530, 262), (1500, 276), (1475, 281), (1463, 296), (1468, 318), (1490, 336),
        (1525, 343), (1562, 340), (1578, 313), (1650, 297), (1752, 269), (1828, 385), (1800, 398), (1750, 412),
        (1700, 422), (1600, 433), (1500, 437), (1400, 439), (1300, 447), (1262, 454)]
T_HILT = 0.11
HOLES = [circle(917, 455, 10), circle(987, 450, 10), circle(1131, 423, 10), circle(1206, 410, 10)]
slab(HILT, -T_HILT, T_HILT, "steel", 0.025)
# The forte's four holes (in front of the hilt plate): dark plugs through the blade (the blade is a loft), a rim round each.
for h in HOLES:
    slab(h, -T_SPINE - 0.02, T_SPINE + 0.02, "line")  # (proud of the rim: the dark hole shows)
    both([(x, y) for (x, y) in circle(h[0][0] - 10, sum(p[1] for p in h) / len(h), 15)], T_SPINE - 0.01, T_SPINE + 0.014, "plate", 0.006)
# Bolt heads and the stepped panel along the forte (the sheet's circuit-like seam).
for (bx, by) in ((880, 487), (952, 482), (1095, 462), (1240, 438), (1015, 470), (1170, 445)):
    both(circle(bx, by, 6, 8), T_SPINE - 0.005, T_SPINE + 0.022, "plate")
SEAM = [(840, 470), (900, 468), (930, 452), (1040, 448), (1060, 432), (1150, 428), (1175, 404), (1300, 392),
        (1300, 398), (1180, 411), (1156, 434), (1065, 438), (1045, 454), (934, 458), (904, 474), (840, 476)]
both(SEAM, T_SPINE - 0.01, T_SPINE + 0.008, "line")
# The curved groove from the forte round under the notch and out along the prong (two lines), and the
# three cross grooves by the prong's slanted end.
for off in (0.0, 14.0):
    G = [(1210, 392 + off), (1330, 360 + off), (1430, 352 + off), (1500, 356 + off), (1600, 352 + off), (1760, 330 + off)]
    both(G + [(x, y + 5) for (x, y) in G[::-1]], T_HILT - 0.01, T_HILT + 0.006, "line")
# (each parallel to the slanted end, run from the prong's top edge to its bottom edge, a little inside both)
_END = Vector((1828 - 1752, 385 - 269)).normalized()


def _cross(a0, a1, b0, b1):
    """Where the line a0-a1 meets the line b0-b1 (concept px)."""
    a0, a1, b0, b1 = (Vector(v) for v in (a0, a1, b0, b1))
    da, db = a1 - a0, b1 - b0
    t = ((b0 - a0).x * db.y - (b0 - a0).y * db.x) / (da.x * db.y - da.y * db.x)
    return a0 + da * t


for k in range(3):
    o = 14 + 12 * k  # px in from the slanted end, along the prong
    top = _cross((1650, 297), (1752, 269), (1752 - o, 269), (1752 - o + _END.x, 269 + _END.y))
    bot = _cross((1700, 422), (1828, 385), top, top + _END)
    top, bot = top + _END * 5, bot - _END * 5
    n = Vector((_END.y, -_END.x)) * 2.5  # (the groove's half width, across it)
    both([tuple(top - n), tuple(top + n), tuple(bot + n), tuple(bot - n)], T_HILT - 0.01, T_HILT + 0.006, "line")

# The clamp band (the slotted block) and the upper arm's block: raised over the hilt plate.
CLAMP = [(1283, 245), (1318, 192), (1346, 190), (1362, 205), (1350, 236), (1338, 300), (1298, 300), (1286, 280)]
slab(CLAMP, -T_HILT - 0.07, T_HILT + 0.07, "plate", 0.02)
both([(1300, 238), (1322, 203), (1330, 206), (1308, 242)], T_HILT + 0.05, T_HILT + 0.075, "line")  # the slot
ARM = [(1362, 205), (1430, 137), (1447, 130), (1460, 137), (1476, 162), (1440, 190), (1418, 222), (1405, 262),
       (1380, 285), (1345, 296), (1350, 236)]
slab(ARM, -T_HILT - 0.04, T_HILT + 0.04, "steel", 0.02)
both([(1395, 225), (1420, 220), (1425, 255), (1400, 268), (1388, 250)], T_HILT + 0.03, T_HILT + 0.055, "plate", 0.008)  # the knuckle cap

# --- The grip: a round loft along the raked axis: the ribbed collar out of the hook, the wrapped
# handle, the pommel cap. (centreline y, half height) per concept x. ------------------------------
GRIP = [(1505, 238, 36, "steel"), (1528, 232, 40, "steel"), (1540, 228, 33, "steel"), (1556, 222, 42, "steel"),
        (1572, 216, 33, "steel"), (1588, 210, 42, "steel"), (1606, 202, 36, "steel"), (1625, 190, 44, "grip"),
        (1660, 172, 44, "grip"), (1700, 156, 40, "grip"), (1740, 146, 37, "grip"), (1780, 139, 38, "grip"),
        (1820, 130, 40, "grip"), (1862, 117, 43, "grip"), (1880, 110, 42, "steel"), (1910, 100, 40, "steel"),
        (1940, 92, 30, "steel"), (1958, 86, 17, "steel"), (1964, 85, 6, "steel")]
N = 10
_cos_rake = math.cos(math.atan2(_ga.y, _ga.x))
for (x0, y0, h0, c0), (x1, y1, h1, c1) in zip(GRIP, GRIP[1:]):
    bm = bmesh.new()
    rs = []
    for (px, py, hh) in ((x0, y0, h0), (x1, y1, h1)):
        ctr = P(px, py)
        r = hh * _cos_rake * SCALE
        ax = (P(G_END.x, G_END.y) - P(G_ROOT.x, G_ROOT.y)).normalized()
        side = Vector((1.0, 0.0, 0.0))
        up = ax.cross(side).normalized()
        rs.append([bm.verts.new(ctr + side * (r * 0.85 * math.cos(2 * math.pi * (k + 0.5) / N)) + up * (r * math.sin(2 * math.pi * (k + 0.5) / N))) for k in range(N)])
    for k in range(N):
        bm.faces.new([rs[0][k], rs[0][(k + 1) % N], rs[1][(k + 1) % N], rs[1][k]])
    bm.faces.new(rs[0][::-1])
    bm.faces.new(rs[1])
    _finish(bm, c0, 0.0)
# The pommel's bolt and the latch on the cap.
both(circle(1928, 86, 9, 8), 0.12, 0.17, "line")
both([(1882, 100), (1900, 95), (1903, 112), (1886, 117)], 0.13, 0.18, "plate")


# --- Out ----------------------------------------------------------------------------------------
# One mesh "sword" (the parts' colours as a colour attribute), UV-unwrapped, with a baked albedo (the
# Developer 2026-10-15, as the Type-87's): the colours, GPT's bare-steel tile box-projected over them
# (assets/tsf/v3/src/t79_steel_tile.png: grain along the blade, fine scratches, pits, light grime),
# bright worn edges, fine scratches, grime and AO in the recesses.
TEX = 1024
sc = bpy.context.scene
tris = 0
parts = []
for col, t in tris_out.items():
    me = bpy.data.meshes.new("sword_%s" % col)
    me.from_pydata([tuple(v) for v in t], [], [(i, i + 1, i + 2) for i in range(0, len(t), 3)])
    me.validate()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in ca.data:
        d.color = COL[col] + (1.0,)
    o = bpy.data.objects.new(me.name, me)
    sc.collection.objects.link(o)
    parts.append(o)
    tris += len(t) // 3
for o in sc.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
sword = bpy.context.view_layer.objects.active
sword.name = sword.data.name = "sword"
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0005)  # (welded: the bake's AO and edges see one surface)
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.006, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for poly in sword.data.polygons:
    poly.use_smooth = False

img = bpy.data.images.new("t79_albedo", TEX, TEX, alpha=False)
mat = bpy.data.materials.new("t79")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
N = nt.nodes.new
L = nt.links.new


def math_(op, a, b=None, clamp=False):
    n = N("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


def mix(a, b, t):
    """a + (b - a) * t on colours (vector maths: no version-dependent mix sockets)."""
    d = N("ShaderNodeVectorMath")
    d.operation = "SUBTRACT"
    for i, v in enumerate((b, a)):
        if isinstance(v, tuple):
            d.inputs[i].default_value = v
        else:
            L(v, d.inputs[i])
    sc_ = N("ShaderNodeVectorMath")
    sc_.operation = "SCALE"
    L(d.outputs[0], sc_.inputs[0])
    if isinstance(t, (int, float)):
        sc_.inputs["Scale"].default_value = t
    else:
        L(t, sc_.inputs["Scale"])
    ad = N("ShaderNodeVectorMath")
    ad.operation = "ADD"
    L(sc_.outputs[0], ad.inputs[0])
    if isinstance(a, tuple):
        ad.inputs[1].default_value = a
    else:
        L(a, ad.inputs[1])
    return ad.outputs[0]


vc = N("ShaderNodeVertexColor")
vc.layer_name = "Col"
col = vc.outputs["Color"]
tc = N("ShaderNodeTexCoord")
# Edges: where the bevelled normal leaves the face's own normal: worn bright steel.
bev = N("ShaderNodeBevel")
bev.inputs["Radius"].default_value = 0.03
bev.samples = 8
geo = N("ShaderNodeNewGeometry")
dot = N("ShaderNodeVectorMath")
dot.operation = "DOT_PRODUCT"
L(bev.outputs[0], dot.inputs[0])
L(geo.outputs["Normal"], dot.inputs[1])
edge = math_("MULTIPLY", math_("SUBTRACT", 1.0, dot.outputs["Value"]), 9.0, clamp=True)
lum = N("ShaderNodeRGBToBW")
L(col, lum.inputs[0])
edge = math_("MULTIPLY", edge, math_("GREATER_THAN", lum.outputs[0], 0.15))  # (no wear on the black grip's facets or the dark grooves)
ao = N("ShaderNodeAmbientOcclusion")
ao.inputs["Distance"].default_value = 0.4
ao.samples = 16


def noise(scale, sx=1.0, sy=1.0, sz=1.0, detail=4.0):
    mp = N("ShaderNodeMapping")
    L(tc.outputs["Object"], mp.inputs["Vector"])
    mp.inputs["Scale"].default_value = (sx, sy, sz)
    nz = N("ShaderNodeTexNoise")
    L(mp.outputs[0], nz.inputs["Vector"])
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = detail
    return nz.outputs["Fac"]


grime = math_("MULTIPLY", math_("SUBTRACT", noise(1.4), 0.45), 2.0, clamp=True)
# (scratches stretched along the blade: the sword frame's z is the grip's and roughly the blade's axis)
scr = math_("MULTIPLY", math_("SUBTRACT", noise(10.0, 6.0, 6.0, 0.25, 8.0), 0.66), 9.0, clamp=True)
# GPT's bare-steel tile, box-projected (a tile every 2 m), turned so its grain (the image's horizontal)
# runs along the blade on the flats; its tone about its mean multiplied into the colours.
tile = bpy.data.images.load(os.path.join(os.path.dirname(OUT), "src", "t79_steel_tile.png"))
tile.colorspace_settings.name = "Non-Color"
mp = N("ShaderNodeMapping")
L(tc.outputs["Object"], mp.inputs["Vector"])
mp.inputs["Rotation"].default_value = (math.radians(90.0), 0.0, 0.0)
mp.inputs["Scale"].default_value = (0.5, 0.5, 0.5)
ti = N("ShaderNodeTexImage")
ti.image = tile
ti.projection = "BOX"
ti.projection_blend = 0.3
ti.extension = "REPEAT"
L(mp.outputs[0], ti.inputs["Vector"])
bw = N("ShaderNodeRGBToBW")
L(ti.outputs["Color"], bw.inputs[0])
tf = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", math_("DIVIDE", bw.outputs[0], 0.444), 1.0), 2.2), 1.0)
tf = math_("MINIMUM", math_("MAXIMUM", tf, 0.65), 1.7)
mul = N("ShaderNodeVectorMath")
mul.operation = "SCALE"
L(col, mul.inputs[0])
L(tf, mul.inputs["Scale"])
col = mul.outputs[0]
# Wear: bright worn edges, scratches, grime and AO.
col = mix(col, (0.72, 0.71, 0.68), math_("MULTIPLY", edge, 0.6))
col = mix(col, (0.62, 0.61, 0.58), math_("MULTIPLY", scr, 0.3))
col = mix(col, (0.12, 0.1, 0.08), math_("MULTIPLY", grime, 0.25))
aod = math_("POWER", ao.outputs["AO"], 1.6)
col = mix((0.02, 0.02, 0.02), col, math_("ADD", math_("MULTIPLY", aod, 0.75), 0.25))
# (the colours above are authored as sRGB, as the game's vertex colours were: to linear for the bake)
spc = N("ShaderNodeSeparateColor")
L(col, spc.inputs[0])
cmb = N("ShaderNodeCombineColor")
for i in range(3):
    L(math_("POWER", spc.outputs[i], 2.2), cmb.inputs[i])
em = N("ShaderNodeEmission")
L(cmb.outputs[0], em.inputs["Color"])
out = N("ShaderNodeOutputMaterial")
L(em.outputs[0], out.inputs["Surface"])
it = N("ShaderNodeTexImage")
it.image = img
nt.nodes.active = it
it.select = True
sword.data.materials.clear()
sword.data.materials.append(mat)
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.device = "CPU"
bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
PNG = os.path.join(os.path.dirname(OUT), "v3_type79_albedo.png")
img.filepath_raw = PNG
img.file_format = "PNG"
img.save()
# The exported material: just the baked texture (Godot reads it from the glb).
nt.nodes.clear()
bsdf = N("ShaderNodeBsdfPrincipled")
bsdf.inputs["Metallic"].default_value = 0.6
bsdf.inputs["Roughness"].default_value = 0.45
it = N("ShaderNodeTexImage")
it.image = img
L(it.outputs["Color"], bsdf.inputs["Base Color"])
out = N("ShaderNodeOutputMaterial")
L(bsdf.outputs[0], out.inputs["Surface"])
sword.data.color_attributes.remove(sword.data.color_attributes["Col"])
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_type79.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
allv = [v for t in tris_out.values() for v in t]
lo = Vector([min(v[i] for v in allv) for i in range(3)])
hi = Vector([max(v[i] for v in allv) for i in range(3)])
print("V3 TYPE-79: %s (%d triangles) bounds %s .. %s, tip %s, overall %.2f m" % (
    OUT, tris, tuple(round(c, 2) for c in lo), tuple(round(c, 2) for c in hi), tuple(round(c, 2) for c in P(35, 356)),
    (P(35, 356) - P(1964, 85)).length))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    # (lit, so the baked texture reads: a sun from the upper front left and a soft grey sky)
    sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.5, 0.52, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-120))
    sc.collection.objects.link(sun)
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1500, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    os.makedirs(shots, exist_ok=True)
    mid = (P(35, 356) + P(1964, 85)) * 0.5
    # "sheet": the concept's view (the +x flat, the blade to the left, as drawn): the camera on +x,
    # rolled so the concept's horizontal lies across the frame.
    for view, d, ortho in (("sheet", Vector((-1, 0, 0)), 10.5), ("back", Vector((1, 0, 0)), 10.5),
                           ("q34", Vector((-0.8, -0.45, 0.35)), 10.5), ("edge", Vector((0, -1, 0)), 10.5)):
        cam.location = mid + d.normalized() * 30.0
        cam.data.ortho_scale = ortho
        horiz = (P(1964, 300) - P(35, 300)).normalized()  # the concept's +x, in Blender
        upv = d.normalized().cross(horiz).normalized() * -1.0 if view != "edge" else Vector((0, 0, 1))
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        if view != "edge":
            # roll so the concept's up (P(0,-1) direction) is the image's up
            from mathutils import Matrix
            z = d.normalized()
            up_c = (P(1000, 0) - P(1000, 600)).normalized()
            up_c = (up_c - z * up_c.dot(z)).normalized()
            x = up_c.cross(z)
            cam.matrix_world = Matrix((x, up_c, z)).transposed().to_4x4() @ Matrix.Identity(4)
            cam.location = mid + z * 30.0
        sc.render.filepath = os.path.join(shots, "t79_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("V3 TYPE-79 SHOTS: %s" % shots)
