"""SHIOMI CASTLE (THE SEAWALL's city, docs/missions/seawall_design.md, the Developer 2026-11-03: "a big town roughly in the
middle, behind the wall, make it interesting, a proper urban environment"): the old castle in the city's heart, its park
round it.

Round 2 (the Developer 2026-11-12: the castle "looks suss": three stacked boxes under pyramid caps on a straight wedge of
stone, an island in its moat with no way in): the ishigaki curves in as it rises (the musha-gaeshi), a five-storey keep with
rows of windows and a dark timber band on each floor, layered hipped roofs with their eaves flaring out, chidori-hafu gables
on the long sides, an irimoya roof on top with gold shachihoko at the ridge's ends; a small corner turret on two corners of
the ishigaki, plastered walls along its rim, stone steps up it; the moat crossed by a timber bridge to a gatehouse in the
outer rampart on the town's side (Blender -Y: the game's +z, south). Low-poly, the same material names (zone_props.gd's
_castle_detail lays the painterly set's stone, kawara and plaster on them). Origin: the ground at its centre.

    blender -b -P tools/blender/seawall_castle.py

Writes assets/seawall/castle.glb. zone_props.gd's landmark "castle" places it.
"""
import bpy
import bmesh
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "castle.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)
mats = {}


def mat(name, rgb, rough=0.9):
    if name not in mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*rgb, 1.0)
        b.inputs["Roughness"].default_value = rough
        mats[name] = m
    return mats[name]


stone = mat("stone", (0.42, 0.40, 0.36))
plaster = mat("plaster", (0.90, 0.89, 0.85), 0.8)
roof = mat("roof", (0.22, 0.27, 0.26), 0.7)
wood = mat("wood", (0.20, 0.16, 0.13))
water = mat("moat", (0.10, 0.17, 0.18), 0.15)
gold = mat("gold", (0.70, 0.55, 0.22), 0.4)
gravel = mat("gravel", (0.46, 0.43, 0.37))  # (darker, earthier: the bright island read as fake, GPT 2026-11-12)
dark = mat("dark", (0.05, 0.05, 0.06), 0.9)  # (windows, the gate's opening)

# Everything goes into one bmesh per material (one draw each), then one object per material.
bms = {}


def bm_of(m):
    if m.name not in bms:
        bms[m.name] = (bmesh.new(), m)
    return bms[m.name][0]


def quad(m, a, b, c, d):
    bm = bm_of(m)
    vs = [bm.verts.new(p) for p in (a, b, c, d)]
    bm.faces.new(vs)


def tri(m, a, b, c):
    bm = bm_of(m)
    vs = [bm.verts.new(p) for p in (a, b, c)]
    bm.faces.new(vs)


def frustum(x0, y0, x1, y1, z0, z1, m, cx=0.0, cy=0.0, top=True, bottom=False, side_m=None):
    """A box narrowing from half-sizes (x0, y0) at z0 to (x1, y1) at z1 round (cx, cy)."""
    lo = [(cx + sx * x0, cy + sy * y0, z0) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    hi = [(cx + sx * x1, cy + sy * y1, z1) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for i in range(4):
        j = (i + 1) % 4
        quad(side_m or m, lo[i], lo[j], hi[j], hi[i])
    if top:
        quad(m, hi[0], hi[1], hi[2], hi[3])
    if bottom:
        quad(m, lo[3], lo[2], lo[1], lo[0])


def box(x0, y0, z0, x1, y1, z1, m, top=True):
    frustum((x1 - x0) / 2, (y1 - y0) / 2, (x1 - x0) / 2, (y1 - y0) / 2, z0, z1, m, (x0 + x1) / 2, (y0 + y1) / 2, top)


def irimoya(hw, hd, z, flare, rise, m, cx=0.0, cy=0.0, ridge_x=True, gable_m=None):
    """A hipped-and-gabled roof over a hw x hd tier at height z: the eaves flaring `flare` out past the walls and down a little,
    hipped up to a short ridge (along x if ridge_x), the gable's triangles at its ends (gable_m)."""
    e = 0.35
    ex, ey = hw + flare, hd + flare
    # The eave: a thin flared skirt (its underside dark), then the hips.
    frustum(ex, ey, ex - 0.6, ey - 0.6, z - e, z + 0.25, m, cx, cy, top=False, bottom=True)
    rx, ry = (hw * 0.55, 0.15) if ridge_x else (0.15, hd * 0.55)
    gx, gy = (hw * 0.55, hd * 0.45) if ridge_x else (hw * 0.45, hd * 0.55)
    zr = z + 0.25 + rise
    zg = z + 0.25 + rise * 0.55
    b = [(cx - (ex - 0.6), cy - (ey - 0.6)), (cx + (ex - 0.6), cy - (ey - 0.6)), (cx + (ex - 0.6), cy + (ey - 0.6)), (cx - (ex - 0.6), cy + (ey - 0.6))]
    z0 = z + 0.25
    if ridge_x:
        r0, r1 = (cx - rx, cy, zr), (cx + rx, cy, zr)
        # the long slopes (front, back), the hips (the ends' lower trapezoids) up to the gables
        quad(m, (*b[0], z0), (*b[1], z0), r1, r0)
        quad(m, (*b[2], z0), (*b[3], z0), r0, r1)
        quad(m, (*b[1], z0), (*b[2], z0), (cx + gx, cy + gy, zg), (cx + gx, cy - gy, zg))
        quad(m, (*b[3], z0), (*b[0], z0), (cx - gx, cy - gy, zg), (cx - gx, cy + gy, zg))
        for sx in (-1, 1):
            tri(gable_m or m, (cx + sx * gx, cy - gy, zg), (cx + sx * gx, cy + gy, zg), (cx + sx * rx, cy, zr))
    else:
        r0, r1 = (cx, cy - ry, zr), (cx, cy + ry, zr)
        quad(m, (*b[1], z0), (*b[2], z0), r1, r0)
        quad(m, (*b[3], z0), (*b[0], z0), r0, r1)
        quad(m, (*b[0], z0), (*b[1], z0), (cx + gx, cy - gy, zg), (cx - gx, cy - gy, zg))
        quad(m, (*b[2], z0), (*b[3], z0), (cx - gx, cy + gy, zg), (cx + gx, cy + gy, zg))
        for sy in (-1, 1):
            tri(gable_m or m, (cx - gx, cy + sy * gy, zg), (cx + gx, cy + sy * gy, zg), (cx, cy + sy * ry, zr))
    # the ridge's cap
    box(r0[0] - 0.3, r0[1] - 0.3, zr - 0.1, r1[0] + 0.3, r1[1] + 0.3, zr + 0.45, m)
    return zr


def chidori(cx, cy, z, w, h, depth, out_y):
    """A chidori-hafu: a triangular gable standing out of a roof slope on the long side (out_y +-1), its white face, its two little
    roof slopes running back into the roof."""
    y0 = cy + out_y * 0.0
    y1 = cy - out_y * depth
    a, b, c = (cx - w, y0, z), (cx + w, y0, z), (cx, y0, z + h)
    tri(plaster, a, b, c) if out_y < 0 else tri(plaster, b, a, c)
    quad(roof, (cx - w - 0.5, y0 + out_y * 0.6, z - 0.3), (cx, y0 + out_y * 0.6, z + h + 0.3), (cx, y1, z + h + 0.3), (cx - w - 0.5, y1, z - 0.3))
    quad(roof, (cx, y0 + out_y * 0.6, z + h + 0.3), (cx + w + 0.5, y0 + out_y * 0.6, z - 0.3), (cx + w + 0.5, y1, z - 0.3), (cx, y1, z + h + 0.3))


def windows(hw, hd, z, h, bay=3.2, ww=1.3, wh=1.2, sill=0.45):
    """A row of dark windows round a tier hw x hd from z, h tall (their sills at sill of the storey), one a bay."""
    zc = z + h * sill
    for sx in (-1, 1):
        n = max(1, int(2 * hd / bay))
        for i in range(n):
            y = -hd + (i + 0.5) * 2 * hd / n
            box(sx * hw - 0.08 if sx > 0 else -hw - 0.02, y - ww / 2, zc, sx * hw + 0.02 if sx > 0 else -hw + 0.08, y + ww / 2, zc + wh, dark, top=False)
    for sy in (-1, 1):
        n = max(1, int(2 * hw / bay))
        for i in range(n):
            x = -hw + (i + 0.5) * 2 * hw / n
            box(x - ww / 2, sy * hd - 0.08 if sy > 0 else -hd - 0.02, zc, x + ww / 2, sy * hd + 0.02 if sy > 0 else -hd + 0.08, zc + wh, dark, top=False)


def tier(hw, hd, z, h, cx=0.0, cy=0.0):
    """A plastered storey with its dark timber band and windows."""
    frustum(hw, hd, hw, hd, z, z + h, plaster, cx, cy, top=False)
    frustum(hw + 0.12, hd + 0.12, hw + 0.12, hd + 0.12, z, z + 0.6, wood, cx, cy, top=False)  # (the sill beam)
    frustum(hw + 0.1, hd + 0.1, hw + 0.1, hd + 0.1, z + h - 0.7, z + h, wood, cx, cy, top=False)  # (under the eaves)


# --- the moat, the rampart, the gate and the bridge --------------------------------------------------------------------------
GATE = 7.0  # half the gate's gap in the rampart (on -Y, the town's side)
frustum(78, 70, 78, 70, -0.4, 0.15, water)  # (the water: one sheet under the bailey and the rampart's foot)
# The rampart: stone, a plastered wall with a tiled cap along its top; open at the gate.
for (x0, y0, x1, y1) in ((-92, 72, 92, 84), (-92, -84, -GATE, -72), (GATE, -84, 92, -72), (-92, -72, -80, 72), (80, -72, 92, 72)):
    box(x0, y0, -1.0, x1, y1, 5.0, stone)
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    hx, hy = (x1 - x0) / 2, (y1 - y0) / 2
    if hx > hy:
        box(x0, my - 0.45, 5.0, x1, my + 0.45, 7.0, plaster, top=False)
        frustum(hx, 0.9, hx, 0.15, 7.0, 7.7, roof, mx, my)
    else:
        box(mx - 0.45, y0, 5.0, mx + 0.45, y1, 7.0, plaster, top=False)
        frustum(0.9, hy, 0.15, hy, 7.0, 7.7, roof, mx, my)
# The gatehouse (yagura-mon) over the gap: its posts, the storey above, its roof.
for sx in (-1, 1):
    box(sx * GATE - 0.8, -84, -1.0, sx * GATE + 0.8, -72, 6.0, wood)
box(-GATE - 2.0, -84.5, 6.0, GATE + 2.0, -71.5, 10.5, plaster, top=False)
box(-GATE - 2.1, -84.6, 6.0, GATE + 2.1, -71.4, 6.6, wood, top=False)
windows(GATE + 2.0, 6.5, 6.0, 4.5, bay=3.0)
irimoya(GATE + 2.0, 6.5, 10.5, 1.8, 3.6, roof, 0, -78, ridge_x=True, gable_m=plaster)
box(-GATE + 0.8, -84.2, 0.15, GATE - 0.8, -71.8, 4.8, dark, top=False)  # (the gateway's shadowed opening)
# The bridge across the moat, the gate to the bailey: a timber deck on piers, its rails.
box(-4.0, -72.0, 0.7, 4.0, -41.5, 1.3, wood)
for y in (-66, -58, -50):
    for sx in (-1, 1):
        box(sx * 3.2 - 0.4, y - 0.4, -0.6, sx * 3.2 + 0.4, y + 0.4, 0.7, wood, top=False)
for sx in (-1, 1):
    box(sx * 4.0 - 0.15, -72.0, 1.3, sx * 4.0 + 0.15, -41.5, 2.3, wood)

# --- the bailey and the ishigaki ---------------------------------------------------------------------------------------------
frustum(48, 42, 48, 42, -1.0, 0.3, gravel)
# The ishigaki: concave, steep at the top and flaring at the foot (the musha-gaeshi), 14 m.
H = 14.0
BX, BY, TX, TY = 31.0, 27.0, 24.0, 20.0
steps = 6
for i in range(steps):
    t0, t1 = i / steps, (i + 1) / steps
    k0, k1 = (1 - t0) ** 2, (1 - t1) ** 2
    frustum(TX + (BX - TX) * k0, TY + (BY - TY) * k0, TX + (BX - TX) * k1, TY + (BY - TY) * k1, -1.0 + (H + 1.0) * t0, -1.0 + (H + 1.0) * t1,
            stone, top=(i == steps - 1))
# Steps up it on the gate's side: from the bailey's edge to the top, a solid flight.
for k in range(14):
    box(-3.0, -41.0 + k * 1.5, -1.0, 3.0, -TY + 0.5, 0.3 + (k + 1) * (H - 0.3) / 14.0, stone)
# The rim: a plastered wall with its tiled cap round the ishigaki's top, broken at the steps.
for (x0, y0, x1, y1) in ((-TX, TY - 0.8, TX, TY), (-TX, -TY, -3.5, -TY + 0.8), (3.5, -TY, TX, -TY + 0.8), (-TX, -TY, -TX + 0.8, TY), (TX - 0.8, -TY, TX, TY)):
    box(x0, y0, H, x1, y1, H + 1.8, plaster, top=False)
    mx, my, hx, hy = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    frustum(hx + 0.4, hy + 0.4, hx, hy, H + 1.8, H + 2.3, roof, mx, my)
# A turret (sumi-yagura) on the two back corners.
for sx in (-1, 1):
    cx, cy = sx * (TX - 4.2), TY - 4.2
    tier(3.8, 3.4, H, 4.2, cx, cy)
    irimoya(3.8, 3.4, H + 4.2, 1.4, 2.8, roof, cx, cy, ridge_x=False, gable_m=plaster)

# --- the keep (tenshu): five storeys, a roof over each of the lower four, the irimoya on top ----------------------------------
z = H
TIERS = ((19.0, 15.0, 7.5), (17.0, 13.5, 6.5), (13.0, 10.0, 5.5), (11.5, 8.5, 5.0), (8.0, 6.5, 5.5))  # (an uneven taper: not a stepped pagoda)
for n, (hw, hd, h) in enumerate(TIERS):
    tier(hw, hd, z, h)
    windows(hw, hd, z, h, bay=3.0 if n < 3 else 2.6)
    z += h
    if n < len(TIERS) - 1:
        nhw, nhd = TIERS[n + 1][0], TIERS[n + 1][1]
        flare = 2.6 - n * 0.3
        e = 0.35
        ex, ey = hw + flare, hd + flare
        frustum(ex, ey, ex - 0.6, ey - 0.6, z - e, z + 0.25, roof, top=False, bottom=True)
        frustum(ex - 0.6, ey - 0.6, nhw + 0.1, nhd + 0.1, z + 0.25, z + 1.8, roof, top=False)
        if n in (0, 2):  # chidori-hafu on the long sides
            for sy in (-1, 1):
                chidori(0.0, sy * (hd + flare * 0.4), z + 0.25, min(7.0, hw * 0.45), 3.6, 3.6, sy)
        if n == 1:  # a pair of small ones
            for sy in (-1, 1):
                for sx in (-1, 1):
                    chidori(sx * hw * 0.45, sy * (hd + flare * 0.4), z + 0.25, 2.4, 1.8, 2.4, sy)
        z += 1.8
top = irimoya(TIERS[-1][0], TIERS[-1][1], z, 2.2, 4.2, roof, ridge_x=True, gable_m=plaster)
# The shachihoko: gold fish rearing at the ridge's ends.
for sx in (-1, 1):
    x = sx * TIERS[-1][0] * 0.55
    frustum(0.45, 0.35, 0.2, 0.25, top + 0.4, top + 2.4, gold, x, 0.0)
    frustum(0.35, 0.3, 0.1, 0.1, top + 2.4, top + 3.0, gold, x - sx * 0.3, 0.0)

# --- objects, one per material -----------------------------------------------------------------------------------------------
for name, (bm, m) in bms.items():
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True)
tris = sum(len(o.data.polygons) for o in bpy.context.scene.collection.objects)
print("wrote", OUT, "top %.1f m, %d faces" % (top + 3.0, tris))
