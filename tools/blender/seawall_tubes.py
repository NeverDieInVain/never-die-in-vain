"""THE SEAWALL's launch tubes, v4 (the Developer 2026-11-08: "I want a solo tunnel look, with some kind of catapault platform
propelling you forward, quite long, a door at the far end that opens as you rapidly get closer, then it shoots you out the
end out the side of the mountain", then, with art-inbox/launch-tube-cylinder-ref.webp: "abit more cylindrical like this
with a cylindrical end", "nice and long too"; concept: art-inbox/seawall-launch-tube-concept-20261108131441.png).

FOUR SOLO BORES, PITCH m apart, LENGTH m into the east mountain's sea cliff: each a round tube (radius R, its axis YC over
the deck, a flat deck along the bottom chord), panelled, steel ribs every RIB m (every third striped), two rows of light
strips high up and a row of lamps low down (SeawallSite sequences them: tube_strip / tube_lamp), pipe runs along both
walls, the catapult's rails and slot down the middle; at the flight's spot (START_D) catwalks with yellow railings, the
lane numbers, amber beacons; the back a round end wall with its hatch (the reference's). At the mouth end a ROUND BLAST
DOOR of two half leaves (objects door_L<k> / door_R<k>, SeawallSite slides them apart as the shuttle comes), then the
throat out through the PORTAL: one concrete face in the bluff with the four round mouths in steel collars.
The CATAPULT SLED (object "sled", at the origin): SeawallSite puts one in each bore at the flight's spot and runs the
player's down the rail under its feet.

Textures (GPT, assets/seawall/tubes/): lining.png (the bores' steel lining panels, 2 x 2 of 6 m a tile), wall.png (the portal), floor.png, steel.png, grating.png,
pipe.png, signs.png (a 4 x 2 sheet: 01-04, keep clear, blast area, exit, launch tubes).

    blender -b -P tools/blender/seawall_tubes.py

Godot axes: the bores run along +z into the mountain (the mouth line at z 0, the back at z +LENGTH), x across, y up;
Blender y = -Godot z. Origin: the deck at the middle of the portal's mouth line. Writes assets/seawall/launch_tubes.glb;
scripts/seawall_site.gd places it at the zone's "gallery" feature and keeps these sizes (TUBE_* there).
"""
import bpy
import bmesh
import math
import os
import random

F = 10.0  # the portal's thickness (its face at z -F)
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "launch_tubes.glb")
TEX = os.path.join(ROOT, "assets", "seawall", "concrete.png")
TD = os.path.join(ROOT, "assets", "seawall", "tubes")
LENGTH = 1400.0
PITCH = 30.0
N_B = 4
CX = [(-1.5 + k) * PITCH for k in range(N_B)]  # -45, -15, 15, 45
R = 13.0  # the bore's radius
YC = 10.0  # its axis over the deck
TH = math.acos(-YC / R)  # the deck's edge, as an angle from the top (rad)
HW = math.sqrt(R * R - YC * YC)  # the deck's half width (8.3)
BH = YC + R  # the crown over the deck (23)
RIB = 12.0
START_D = 1340.0  # the flight's spot
DOOR_Z = -F + 0.4  # the round blast door: flush in the cliff's face (the Developer 2026-11-08: "the doors should be right on the outer segment of the mountain")
DOOR_T = 2.4
PORTAL_W = 86.0
ROW_DY = 40.0  # the upper row's deck over the lower's
ROWS = [0.0, ROW_DY]  # (the flight's own four: the upper row)
PORTAL_H = ROW_DY + 23.0 + 17.0  # the face's top (80)
HALL = 60.0
NSEG = 32  # facets round a bore
RNG = random.Random(7)

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgb, rough=0.9, emit=0.0, tex=None, tile=24.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emit > 0.0:
        b.inputs["Emission Color"].default_value = (*rgb, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(tex)
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    m["tile"] = tile
    return m


conc = mat("concrete", (0.55, 0.55, 0.54), tex=TEX)
portal_m = mat("portal", (1, 1, 1), tex=os.path.join(TD, "portal_concrete_light.png"), tile=20.0)  # (GPT's poured fortification concrete, made seamless: the Developer 2026-11-08 "make the textures seamless / borderless")
frame_m = mat("portal_frame", (1, 1, 1), tex=os.path.join(TD, "portal_concrete.png"), tile=20.0)  # (the same concrete a tone down: the rims, cornice, plinth, sides and corbels, so the block has edges in the sea face's flat shade)
wallm = mat("tube_wall", (1, 1, 1), 0.7, tex=os.path.join(TD, "lining.png"), tile=12.0)  # (GPT's lining panels, 2 x 2 of 6 m a tile)
wallm["keep_uv"] = True  # (the bores' shells: UVs unrolled round them, smooth)
floorm = mat("tube_floor", (1, 1, 1), 0.8, tex=os.path.join(TD, "floor.png"), tile=16.0)
steelm = mat("tube_steel", (1, 1, 1), 0.6, tex=os.path.join(TD, "steel.png"), tile=6.0)
signs_m = mat("tube_signs", (1, 1, 1), 0.7, tex=os.path.join(TD, "signs.png"))
dark = mat("dark", (1, 1, 1), 0.7, tex=os.path.join(TD, "dark_steel.png"), tile=6.0)
rail = mat("rail", (1, 1, 1), 0.45, tex=os.path.join(TD, "rail_steel.png"), tile=6.0)
door = mat("door", (0.22, 0.23, 0.21), 0.6, tex=os.path.join(TD, "steel.png"), tile=6.0)
door_c = mat("door_metal", (1, 1, 1), 0.6, tex=os.path.join(TD, "door_plate.png"), tile=16.0)  # (the blast doors: riveted steel plate, the Developer 2026-11-08 "doors also need to match maybe give them a metal texture")
strip = mat("tube_strip", (1.0, 0.97, 0.9), 0.4, emit=3.0)  # (sequenced: SeawallSite's TUBE_SEQ shader)
lamp = mat("tube_lamp", (1.0, 0.95, 0.85), 0.4, emit=2.0)  # (sequenced too)
amber = mat("lamp_amber", (1.0, 0.62, 0.12), 0.4, emit=3.0)
red = mat("lamp_red", (1.0, 0.14, 0.06), 0.4, emit=3.5)
hazard = mat("hazard", (1, 1, 1), 0.8, tex=os.path.join(TD, "hazard_yellow.png"), tile=6.0)
hazard_k = mat("hazard_k", (1, 1, 1), 0.8, tex=os.path.join(TD, "hazard_black.png"), tile=6.0)
pipe_y = mat("pipe_yellow", (1, 1, 1), 0.6, tex=os.path.join(TD, "pipe.png"))
pipe_r = mat("pipe_red", (1, 1, 1), 0.6, tex=os.path.join(TD, "pipe.png"))
pipe_g = mat("pipe_grey", (1, 1, 1), 0.5, tex=os.path.join(TD, "pipe.png"))
for _pm in (pipe_y, pipe_r, pipe_g):
    _pm["keep_uv"] = True
grating = mat("tube_grating", (1, 1, 1), 0.6, tex=os.path.join(TD, "grating.png"), tile=2.5)
panel_light = mat("panel_light", (1.0, 0.92, 0.7), 0.4, emit=0.9)

# (parts merged by object and material: the bores in "tubes"; the sled and each door leaf their own objects)
_parts = {}
_obj = ["tubes"]
Y0 = [0.0]  # (the row being built: every part's y lifted by it)


def _bm(m):
    return _parts.setdefault((_obj[0], m.name), (bmesh.new(), m))[0]


def box(x0, x1, y0, y1, z0, z1, m):
    """Godot-axes box: x0..x1 across, y0..y1 up, z0..z1 along (z +: into the mountain)."""
    r = bmesh.ops.create_cube(_bm(m), size=1.0)
    for v in r["verts"]:
        v.co.x = x0 + (v.co.x + 0.5) * (x1 - x0)
        gz = z0 + (v.co.y + 0.5) * (z1 - z0)
        v.co.y = -gz
        v.co.z = Y0[0] + y0 + (v.co.z + 0.5) * (y1 - y0)
    bm = _bm(m)
    uvl = bm.loops.layers.uv.verify()
    tile = float(m.get("tile", 24.0))
    for f in {f for v in r["verts"] for f in v.link_faces}:
        f.normal_update()
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            co = l.vert.co
            u, w = (co.x, co.y) if ax == 2 else ((co.x, co.z) if ax == 1 else (co.y, co.z))
            l[uvl].uv = (u / tile, w / tile)


def G(x, y, z):
    return (x, -z, y + Y0[0])  # Godot -> Blender (the row's lift)


def quad_uv(m, pts, uvs, inward_to):
    bm = _bm(m)
    vs = [bm.verts.new(G(*p)) for p in pts]
    f = bm.faces.new(vs)
    f.normal_update()
    c = f.calc_center_median()
    t = G(*inward_to)
    if (t[0] - c.x) * f.normal.x + (t[1] - c.y) * f.normal.y + (t[2] - c.z) * f.normal.z < 0:
        f.normal_flip()
    uvl = bm.loops.layers.uv.verify()
    lut = {id(v): uv for v, uv in zip(vs, uvs)}
    for l in f.loops:
        l[uvl].uv = lut[id(l.vert)]


def P(cx, r, th, z, yc=YC):
    return (cx + r * math.sin(th), yc + r * math.cos(th), z)


def th_lim(r):
    """The angle (from the top) where a circle of radius r about the axis meets the deck."""
    return math.acos(max(-1.0, min(1.0, -YC / r)))


def arc(cx, r, th0, th1, z0, z1, m, n=None, tile=12.0):
    """A strip of the cylinder radius r between th0..th1, z0..z1, facing the axis, its UVs unrolled (m keep_uv)."""
    n = n or max(1, int(abs(th1 - th0) / (2 * TH) * NSEG + 0.999))
    for i in range(n):
        a = th0 + (th1 - th0) * i / n
        b = th0 + (th1 - th0) * (i + 1) / n
        pts = [P(cx, r, a, z0), P(cx, r, b, z0), P(cx, r, b, z1), P(cx, r, a, z1)]
        uvs = [(r * a / tile, z0 / tile), (r * b / tile, z0 / tile), (r * b / tile, z1 / tile), (r * a / tile, z1 / tile)]
        quad_uv(m, pts, uvs, (cx, YC, (z0 + z1) / 2))


def ring_side(cx, r0, r1, z, m, face, th_a=None, th_b=None):
    """The flat face of a ring between radii r0 < r1 at z, facing -z (face -1) or +z (face 1)."""
    ta = th_a if th_a is not None else -th_lim(r1)
    tb = th_b if th_b is not None else th_lim(r1)
    n = NSEG
    for i in range(n):
        a = ta + (tb - ta) * i / n
        b = ta + (tb - ta) * (i + 1) / n
        pa0, pb0 = P(cx, r0, a, z), P(cx, r0, b, z)
        pa1, pb1 = P(cx, r1, a, z), P(cx, r1, b, z)
        pts = [pa0, pb0, pb1, pa1]
        if min(p[1] for p in pts) < -0.01:
            pts = [(p[0], max(p[1], 0.0), p[2]) for p in pts]
        quad_uv(m, pts, [(p[0] / 6, p[1] / 6) for p in pts], (cx, YC, z + face * 5.0))


PIPE_TILE = 4.0


def _wrap_uv(bm, verts, along, around, rad):
    uvl = bm.loops.layers.uv.verify()
    faces = set()
    for v in verts:
        faces.update(v.link_faces)
    for f in faces:
        angs = [around(l.vert) for l in f.loops]
        if max(angs) - min(angs) > math.pi:
            angs = [a + 2 * math.pi if a < 0 else a for a in angs]
        for l, a in zip(f.loops, angs):
            l[uvl].uv = (along(l.vert) / PIPE_TILE, a * rad / PIPE_TILE)


def pipe(x, y, z0, z1, rad, m, seg=10):
    bm = _bm(m)
    r = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=rad, radius2=rad, depth=1.0)
    for v in r["verts"]:
        u = v.co.z + 0.5
        px, py = v.co.x, v.co.y
        v.co.x, v.co.y, v.co.z = x + px, -(z0 + u * (z1 - z0)), Y0[0] + y + py
    yy = Y0[0] + y
    _wrap_uv(bm, r["verts"], lambda v: -v.co.y, lambda v: math.atan2(v.co.z - yy, v.co.x - x), rad)


SIGN_CELLS = [
    (40, 86, 394, 492), (418, 86, 757, 492), (781, 86, 1122, 492), (1145, 86, 1495, 492),
    (40, 517, 394, 921), (418, 517, 757, 921), (781, 517, 1122, 921), (1145, 517, 1495, 921)]
_signs = []


def lane_cell(k, row):
    """The sign-sheet cell of the bore k (0..3) of row: 01-04 the upper row, 05-08 the lower, left to right as seen from the sea (CX runs the other way)."""
    return (3 - k) if row == 1 else 8 + (3 - k)


def sign(cell, x, y, z, w, h, face=1.0):
    _signs.append((cell, x, y + Y0[0], z, w, h, face))
    box(x - w / 2 - 0.2, x + w / 2 + 0.2, y - h / 2 - 0.2, y + h / 2 + 0.2, z - 0.25 * face - 0.1, z - 0.25 * face + 0.1, dark)


def sign_x(cell, x, y, z, w, h, face=1.0):
    _signs.append((cell, x, y + Y0[0], z, w, h, face, "x"))
    box(x - 0.25 * face - 0.1, x - 0.25 * face + 0.1, y - h / 2 - 0.2, y + h / 2 + 0.2, z - w / 2 - 0.2, z + w / 2 + 0.2, dark)


# ============================================================================================================
# THE BORES
for row, ry in enumerate(ROWS):
    Y0[0] = ry
    for k, cx in enumerate(CX):
        # the shell, round from deck edge to deck edge, the portal's face to the back
        z = -F
        while z < LENGTH:
            z1 = min(z + RIB, LENGTH)
            arc(cx, R, -TH, TH, z, z1, wallm, n=NSEG)
            z = z1
        box(cx - HW - 0.5, cx + HW + 0.5, -2.0, 0.0, DOOR_Z + 0.2, LENGTH, floorm)  # the deck (from the door back: nothing showing in the mouth)
        box(cx - 0.7, cx + 0.7, 0.0, 0.08, DOOR_Z + DOOR_T, LENGTH - 6.0, dark)  # the shuttle's slot (from behind the door)
        for sx in (-1.0, 1.0):
            box(cx + sx * 2.2 - 0.25, cx + sx * 2.2 + 0.25, 0.0, 0.32, DOOR_Z + DOOR_T, LENGTH - 6.0, rail)  # the rails
            box(cx + sx * (HW - 1.4) - 0.15, cx + sx * (HW - 1.4) + 0.15, 0.0, 0.07, DOOR_Z + DOOR_T, LENGTH - 4.0, hazard)  # the deck's edge lines
        for gz in range(30, int(LENGTH) - 20, 40):
            for sx in (-1.0, 1.0):
                box(cx + sx * 4.8 - 0.9, cx + sx * 4.8 + 0.9, 0.0, 0.07, gz, gz + 1.8, dark)  # drain grates
        # the ribs: steel rings standing in from the shell, every third striped either side; the light strips and lamps between
        ri = R - 0.9
        zr = 4.0
        j = 0
        while zr < LENGTH - 4.0:
            arc(cx, ri, -th_lim(ri), th_lim(ri), zr, zr + 1.3, steelm, n=NSEG, tile=6.0)
            ring_side(cx, ri, R, zr, steelm, -1.0)
            ring_side(cx, ri, R, zr + 1.3, steelm, 1.0)
            if j % 3 == 0:
                for sgn in (-1.0, 1.0):
                    for s in range(6):
                        a = sgn * math.radians(62 + s * 5)
                        b = sgn * math.radians(62 + (s + 1) * 5)
                        arc(cx, ri - 0.1, min(a, b), max(a, b), zr - 0.06, zr + 1.36, hazard if s % 2 == 0 else hazard_k, n=1, tile=6.0)
            j += 1
            zr += RIB
        for sgn in (-1.0, 1.0):
            # the strips high up (two to a bay), the lamps low down (one a bay)
            zl = 6.5
            while zl < LENGTH - 6.0:
                a = sgn * math.radians(36)
                arc(cx, R - 0.3, min(a, a + sgn * 0.09), max(a, a + sgn * 0.09), zl - 0.2, zl + 3.4, dark, n=1, tile=6.0)
                arc(cx, R - 0.6, min(a, a + sgn * 0.07), max(a, a + sgn * 0.07), zl, zl + 3.2, strip, n=1, tile=6.0)
                zl += 6.0
            zl = 9.0
            while zl < LENGTH - 6.0:
                a = sgn * math.radians(116)
                arc(cx, R - 0.4, min(a, a + sgn * 0.05), max(a, a + sgn * 0.05), zl, zl + 1.2, lamp, n=1, tile=6.0)
                zl += RIB
            # the pipe runs along the wall
            for (deg, rad, m) in ((98, 0.42, pipe_r), (104, 0.3, pipe_g), (92, 0.22, pipe_g)):
                p = P(cx, R - 0.75, sgn * math.radians(deg), 0.0)
                pipe(p[0], p[1], DOOR_Z + DOOR_T + 1.5, LENGTH - 2.0, rad, m)  # (from behind the door: they ran through it)
        # THE FLIGHT'S SPOT: catwalks either side with yellow railings, the lane number and LAUNCH TUBES on the walls, beacons
        WY = 9.0
        wx = math.sqrt(R * R - (WY - YC) ** 2) - 0.2  # the wall's offset at the deck's height
        za, zb = START_D - 70.0, START_D + 30.0
        for sx in (-1.0, 1.0):
            xa, xb = sorted((cx + sx * wx, cx + sx * (wx - 3.4)))
            box(xa, xb, WY - 0.12, WY, za, zb, grating)
            box(xa, xb, WY - 0.6, WY - 0.12, za, zb, dark)
            xr = cx + sx * (wx - 3.4)
            pipe(xr, WY + 1.1, za, zb, 0.07, pipe_y)
            pipe(xr, WY + 0.55, za, zb, 0.05, pipe_y)
            zp = za
            while zp <= zb:
                box(xr - 0.06, xr + 0.06, WY, WY + 1.15, zp - 0.06, zp + 0.06, hazard)
                box(xr - 0.08, xr + 0.08, WY - 2.4, WY - 0.6, zp - 0.08, zp + 0.08, steelm)  # the bracket's leg
                zp += 2.5
            sign_x(lane_cell(k, row), cx + sx * (wx + 0.05), 15.0, START_D - 18.0, 5.0, 5.8, -sx)
            sign_x(7, cx + sx * (wx + 0.05), 15.0, START_D - 34.0, 5.0, 5.8, -sx)
            sign_x(4, cx + sx * (wx + 0.05), WY + 2.6, START_D + 6.0, 3.0, 3.4, -sx)  # keep clear, by the catwalk's door
            for bz in (START_D - 8.0, START_D - 60.0):
                p = P(cx, R - 0.6, sx * math.radians(52), bz)
                box(p[0] - 0.5, p[0] + 0.5, p[1] - 0.5, p[1] + 0.5, bz - 0.5, bz + 0.5, amber)
        # the back: a round end wall, its frame ring and the hatch in it (the reference's)
        zb = LENGTH
        n = NSEG
        for i in range(n):
            a = -TH + 2 * TH * i / n
            b = -TH + 2 * TH * (i + 1) / n
            pts = [(cx, YC, zb), P(cx, R, a, zb), P(cx, R, b, zb)]
            pts = [(p[0], max(p[1], 0.0), p[2]) for p in pts]
            bm = _bm(door)
            vs = [bm.verts.new(G(*p)) for p in pts]
            f = bm.faces.new(vs)
            f.normal_update()
            if f.normal.y < 0:  # (Blender -y is Godot +z: it must face -z, toward the mouth)
                pass
            else:
                f.normal_flip()
        ring_side(cx, R - 2.0, R, zb - 1.2, steelm, -1.0)
        arc(cx, R - 2.0, -th_lim(R - 2.0), th_lim(R - 2.0), zb - 1.2, zb, steelm, n=NSEG, tile=6.0)
        for rr in (5.6, 3.2):
            ring_side(cx, rr - 0.5, rr, zb - 0.6, steelm, -1.0, -math.pi, math.pi)
        for s in range(16):
            a, b = -math.pi + s * math.pi / 8, -math.pi + (s + 1) * math.pi / 8
            ring_side(cx, 6.1, 6.9, zb - 0.15, hazard if s % 2 == 0 else hazard_k, -1.0, a, b)
        box(cx - 0.35, cx + 0.35, 0.0, BH - 1.0, zb - 0.9, zb, steelm)  # the hatch's cross
        box(cx - R + 1.0, cx + R - 1.0, YC - 0.35, YC + 0.35, zb - 0.9, zb, steelm)
        for sx in (-1.0, 1.0):
            p = P(cx, R - 3.0, sx * math.radians(60), zb - 0.7)
            box(p[0] - 0.6, p[0] + 0.6, p[1] - 0.6, p[1] + 0.6, zb - 1.0, zb - 0.6, red)
Y0[0] = 0.0

# THE ROUND BLAST DOORS (the Developer 2026-11-08: "have the door a biface so it splits across the middle both halves moving
# open"): two half leaves to a bore, split on its axis; each its own object, door_T<i> / door_B<i> (i = the bore + 4 x its row):
# SeawallSite lifts the upper into the rock over the bore and drops the lower into the pit under the deck.
def leaf(cx, top):
    RD = R + 0.4
    tl = th_lim(RD)
    if top:
        outline = [P(cx, RD, -math.pi / 2 + math.pi * i / NSEG, 0)[:2] for i in range(NSEG + 1)]
    else:
        outline = [P(cx, RD, math.pi / 2 + (tl - math.pi / 2) * i / 8, 0)[:2] for i in range(9)]
        outline += [(cx + math.sqrt(RD * RD - YC * YC) * f, 0.0) for f in (0.5, 0.0, -0.5)]
        outline += [P(cx, RD, -tl + (tl - math.pi / 2) * i / 8, 0)[:2] for i in range(9)]
    outline = [(x, max(y, 0.0)) for (x, y) in outline]
    mx = sum(p[0] for p in outline) / len(outline)
    my = sum(p[1] for p in outline) / len(outline)
    for zz, face in ((DOOR_Z, -1.0), (DOOR_Z + DOOR_T, 1.0)):
        bm = _bm(door_c)
        vs = [bm.verts.new(G(x, y, zz)) for (x, y) in outline]
        f = bm.faces.new(vs)
        f.normal_update()
        if (f.normal.y > 0) != (face < 0):
            f.normal_flip()
        uvl = bm.loops.layers.uv.verify()
        for l in f.loops:
            l[uvl].uv = (l.vert.co.x / 16.0, l.vert.co.z / 16.0)
    for i in range(len(outline)):
        (xa, ya), (xb, yb) = outline[i], outline[(i + 1) % len(outline)]
        ox, oy = (xa + xb) / 2, (ya + yb) / 2
        quad_uv(door_c, [(xa, ya, DOOR_Z), (xb, yb, DOOR_Z), (xb, yb, DOOR_Z + DOOR_T), (xa, ya, DOOR_Z + DOOR_T)],
                [(0, 0), (1, 0), (1, 0.4), (0, 0.4)], (2 * ox - mx, 2 * oy - my, DOOR_Z + DOOR_T / 2))  # (facing out of the leaf)
    # the meeting edge striped across both faces; ribs on the sea face
    y0, y1 = (YC, YC + 0.9) if top else (YC - 0.9, YC)
    for j in range(14):
        xa = cx - RD + 2 * RD * j / 14
        mm = hazard if j % 2 == 0 else hazard_k
        box(xa, xa + 2 * RD / 14, y0, y1, DOOR_Z - 0.12, DOOR_Z, mm)
        box(xa, xa + 2 * RD / 14, y0, y1, DOOR_Z + DOOR_T, DOOR_Z + DOOR_T + 0.12, mm)
    for dx in (-6.0, 0.0, 6.0):
        h = math.sqrt(max(RD * RD - dx * dx, 0.0))
        ya, yb = (YC + 1.2, YC + h - 1.0) if top else (0.6, YC - 1.2)
        box(cx + dx - 0.4, cx + dx + 0.4, ya, yb, DOOR_Z - 0.5, DOOR_Z, door_c)


for row, ry in enumerate(ROWS):
    Y0[0] = ry
    for k, cx in enumerate(CX):
        for side, top in (("T", True), ("B", False)):
            _obj[0] = "door_%s%d" % (side, k + 4 * row)
            leaf(cx, top)
Y0[0] = 0.0
_obj[0] = "tubes"

# ============================================================================================================
# THE OUTCROP (the Developer 2026-11-08, after the rock patch: "the wall is still clipping, have a concrete manmade outcrop with the
# doors clear and not clipping anything, in a proper light concrete texture"): one plain block of light concrete standing out of the
# cliff. Its front stands ~15 m clear of the hill at every height it covers (the hill at the rows' heights is at z +5..+25), so
# no terrain can reach the face or the doors; its sides and deck run back into the hill (to z +40, buried) and it stands on two
# stepped corbels with straight edges, so the hill only ever meets it behind those. TerrainView's cut sits wholly inside the block.
MID = (BH + ROW_DY) / 2  # (between the rows)
FZ = -F  # the face's plane
OX = 72.0  # the block's half width
CH = 2.0  # its front corners' chamfer
OB, OT = -14.0, 82.0  # its bottom and its top (the parapet's)
DECK = OT - 0.5  # the deck, behind the parapet
FACE_B, FACE_T = OB + 5.0, OT - 4.0  # the face's own height, between the plinth and the cornice
BACK = 40.0  # how far back its sides and deck run (buried)
RIM = R + 1.6  # a rim's outer radius
RIM_D = 0.7  # how far it stands proud


def tri_uv(m, pts, toward):
    """A flat polygon facing the point toward (Godot axes), its UVs planar along its main axis at the material's tile."""
    bm = _bm(m)
    vs = [bm.verts.new(G(*q)) for q in pts]
    f = bm.faces.new(vs)
    f.normal_update()
    c = f.calc_center_median()
    t = G(*toward)
    if (t[0] - c.x) * f.normal.x + (t[1] - c.y) * f.normal.y + (t[2] - c.z) * f.normal.z < 0:
        f.normal_flip()
    uvl = bm.loops.layers.uv.verify()
    T = float(m["tile"])
    ax = max(range(3), key=lambda i: abs(f.normal[i]))
    for l in f.loops:
        co = l.vert.co
        u, w = (co.x, co.y) if ax == 2 else ((co.x, co.z) if ax == 1 else (co.y, co.z))
        l[uvl].uv = (u / T, w / T)


def ring_fill(cx, yc, hole, x0, x1, y0, y1, m):
    """The plane z = FZ between a closed hole outline (around (cx, yc)) and the rectangle x0..x1, y0..y1 round it."""
    def to_rect(q):
        dx, dy = q[0] - cx, q[1] - yc
        ts = []
        if dx > 1e-6: ts.append(((x1 - cx) / dx, 1))
        if dx < -1e-6: ts.append(((x0 - cx) / dx, 3))
        if dy > 1e-6: ts.append(((y1 - yc) / dy, 0))
        if dy < -1e-6: ts.append(((y0 - yc) / dy, 2))
        t, e = min(ts)
        return (cx + dx * t, yc + dy * t), e
    corners = {(0, 1): (x1, y1), (1, 0): (x1, y1), (1, 2): (x1, y0), (2, 1): (x1, y0), (2, 3): (x0, y0), (3, 2): (x0, y0), (3, 0): (x0, y1), (0, 3): (x0, y1)}
    front = (cx, yc, FZ - 10.0)
    n = len(hole)
    for i in range(n):
        a, b = hole[i], hole[(i + 1) % n]
        (oa, ea), (ob, eb) = to_rect(a), to_rect(b)
        tri_uv(m, [(a[0], a[1], FZ), (b[0], b[1], FZ), (ob[0], ob[1], FZ)], front)
        tri_uv(m, [(a[0], a[1], FZ), (ob[0], ob[1], FZ), (oa[0], oa[1], FZ)], front)
        if ea != eb and (ea, eb) in corners:
            c = corners[(ea, eb)]
            tri_uv(m, [(oa[0], oa[1], FZ), (ob[0], ob[1], FZ), (c[0], c[1], FZ)], front)


# the face: each bore's cell round its mouth, then the strips either side of the four columns
FX = OX - CH
for row, ry in enumerate(ROWS):
    for k, cx in enumerate(CX):
        yc = ry + YC
        hole = []
        for i in range(NSEG + 1):
            a = -TH + 2 * TH * i / NSEG
            q = P(cx, R, a, FZ)
            hole.append((q[0], q[1] + ry))
        for i in range(1, 8):
            hole.append((cx + HW - 2 * HW * i / 8, ry))
        y0, y1 = (FACE_B, MID) if row == 0 else (MID, FACE_T)
        ring_fill(cx, yc, hole, cx - PITCH / 2, cx + PITCH / 2, y0, y1, portal_m)
FRONT_PT = (0.0, 30.0, FZ - 40.0)  # (a point out in front)
for sx in (-1.0, 1.0):
    xa, xb = sx * (CX[-1] + PITCH / 2), sx * FX
    tri_uv(portal_m, [(xa, FACE_B, FZ), (xb, FACE_B, FZ), (xb, FACE_T, FZ), (xa, FACE_T, FZ)], FRONT_PT)
    # the corner's chamfer, the side back into the hill, the foot's side
    tri_uv(frame_m, [(xb, FACE_B, FZ), (sx * OX, FACE_B, FZ + CH), (sx * OX, FACE_T, FZ + CH), (xb, FACE_T, FZ)], (sx * 400.0, 30.0, FZ - 300.0))
    tri_uv(frame_m, [(sx * OX, OB, FZ + CH), (sx * OX, OB, BACK), (sx * OX, DECK, BACK), (sx * OX, DECK, FZ + CH)], (sx * 400.0, 30.0, 10.0))
tri_uv(portal_m, [(-OX, DECK, FZ + 3.0), (OX, DECK, FZ + 3.0), (OX, DECK, BACK), (-OX, DECK, BACK)], (0.0, 500.0, 10.0))  # the deck
box(-OX - 1.5, OX + 1.5, FACE_T, OT, FZ - 1.4, FZ + 3.0, frame_m)  # the cornice
box(-OX - 1.5, OX + 1.5, OB, FACE_B, FZ - 1.0, FZ + 3.0, frame_m)  # the plinth
# the corbels it stands on: each step narrower and set further back, straight-edged, their backs in the hill
for i, (hw, y0, y1, z0) in enumerate([(66.0, -24.0, OB, FZ + 2.0), (58.0, -34.0, -24.0, FZ + 4.0)]):  # (two: a third reached the hill)
    box(-hw, hw, y0, y1, z0, BACK, frame_m)

def rim_ring(cx, r0, r1, z, m):
    """A ring's front between radii r0 < r1 down to the deck's level on BOTH its edges (each radius its own end angle), so its
    inner edge meets the sleeve's vertices exactly: no gap at the sill, no cracks along the seam."""
    l0, l1 = th_lim(r0), th_lim(r1)
    for i in range(NSEG):
        f0, f1 = -1.0 + 2.0 * i / NSEG, -1.0 + 2.0 * (i + 1) / NSEG
        pts = [P(cx, r0, f0 * l0, z), P(cx, r0, f1 * l0, z), P(cx, r1, f1 * l1, z), P(cx, r1, f0 * l1, z)]
        quad_uv(m, pts, [(q[0] / float(m["tile"]), q[1] / float(m["tile"])) for q in pts], (cx, YC, z - 5.0))


# THE RIMS: one clean concrete ring a mouth, standing just proud (RIM_D), its inner sleeve back to the door; a yellow lip band
for row, ry in enumerate(ROWS):
    Y0[0] = ry
    for k, cx in enumerate(CX):
        rim_ring(cx, R - 0.25, RIM, FZ - RIM_D, frame_m)
        rim_ring(cx, R + 0.3, R + 0.75, FZ - RIM_D - 0.12, hazard)
        arc(cx, R - 0.25, -th_lim(R - 0.25), th_lim(R - 0.25), FZ - RIM_D, DOOR_Z, frame_m, n=NSEG, tile=20.0)
        _bw = math.sqrt(RIM * RIM - YC * YC)  # (the ring meets the deck's level here)
        box(cx - _bw, cx + _bw, -1.6, 0.0, FZ - RIM_D, DOOR_Z, frame_m)  # the rim's bottom bar, closing the ring: flush with its front, its top the sill up to the door
        tr = th_lim(RIM)
        for i in range(NSEG):  # its outer edge, facing out
            a = -tr + 2 * tr * i / NSEG
            b = -tr + 2 * tr * (i + 1) / NSEG
            pa, pb = P(cx, RIM, a, FZ - RIM_D), P(cx, RIM, b, FZ - RIM_D)
            quad_uv(frame_m, [pa, pb, (pb[0], pb[1], FZ + 0.2), (pa[0], pa[1], FZ + 0.2)], [(0, 0), (1, 0), (1, 0.05), (0, 0.05)],
                    (cx + 3.0 * (pa[0] + pb[0] - 2 * cx), YC + 3.0 * (pa[1] + pb[1] - 2 * YC), FZ - 0.3))
    Y0[0] = 0.0
for row, ry in enumerate(ROWS):  # every mouth numbered, 01-04 along the top and 05-08 below, left to right from the sea
    for k, cx in enumerate(CX):
        sign(lane_cell(k, row), cx, ry + YC + RIM + 4.5, FZ - 0.3, 5.0, 5.8, -1.0)

# ============================================================================================================
# THE CATAPULT SLED (one, at the origin; SeawallSite instances it): the shuttle on the rails, the foot clamps, the push
# frame up behind the machine's back to the hook at its hips
_obj[0] = "sled"
box(-3.4, 3.4, 0.3, 1.7, -5.5, 5.5, steelm)
box(-3.5, 3.5, 0.32, 0.9, -5.6, 5.6, dark)
for sx in (-1.0, 1.0):
    box(sx * 2.2 - 0.45, sx * 2.2 + 0.45, 0.05, 0.45, -5.0, 5.0, rail)  # its shoes on the rails
    for j in range(8):
        z0 = -5.5 + j * 11.0 / 8.0
        box(sx * 3.42 - 0.05, sx * 3.42 + 0.05, 0.95, 1.65, z0, z0 + 11.0 / 16.0, hazard)
    box(sx * 1.6 - 1.0, sx * 1.6 + 1.0, 1.7, 2.6, -2.2, 1.8, steelm)  # the foot clamps
    box(sx * 1.6 - 1.15, sx * 1.6 + 1.15, 2.6, 3.0, -2.4, -1.6, hazard)
    box(sx * 1.6 - 1.15, sx * 1.6 + 1.15, 2.6, 3.0, 1.2, 2.0, hazard)
    box(sx * 1.4 - 0.35, sx * 1.4 + 0.35, 1.7, 9.4, 4.0, 4.8, steelm)  # the push frame's posts
box(-1.9, 1.9, 8.6, 9.6, 3.6, 5.0, steelm)  # its crossbar: the hook
box(-0.6, 0.6, 8.8, 9.4, 2.6, 3.6, hazard)
box(-0.7, 0.7, 0.0, 0.3, -4.5, 4.5, dark)  # the shuttle's dog in the slot
for sx in (-1.0, 1.0):
    box(sx * 3.0 - 0.3, sx * 3.0 + 0.3, 1.7, 2.1, 4.6, 5.2, red)  # its lamps
_obj[0] = "tubes"


# ============================================================================================================
SIGN_CELLS = list(SIGN_CELLS) + [(c[0], c[1] + 1024, c[2], c[3] + 1024) for c in SIGN_CELLS[:4]]  # (cells 8-11: the sheet's third row, 05-08)


def finish_signs():
    me = bpy.data.meshes.new("signs")
    verts, faces, uvs = [], [], []
    for s in _signs:
        cell, x, y, z, w, h, face = s[:7]
        along_x = len(s) > 7
        u0, v0, u1, v1 = SIGN_CELLS[cell]
        U = (u0 / 1536.0, u1 / 1536.0)
        V = (1.0 - v1 / 1536.0, 1.0 - v0 / 1536.0)
        b = len(verts)
        if not along_x:
            pts = [(x - w / 2 * face, y - h / 2), (x + w / 2 * face, y - h / 2), (x + w / 2 * face, y + h / 2), (x - w / 2 * face, y + h / 2)]
            for (px, py) in pts:
                verts.append((px, -(z + 0.02 * face), py))
        else:
            pts = [(z + w / 2 * face, y - h / 2), (z - w / 2 * face, y - h / 2), (z - w / 2 * face, y + h / 2), (z + w / 2 * face, y + h / 2)]
            for (pz, py) in pts:
                verts.append((x + 0.05 * face, -pz, py))
        faces.append((b, b + 1, b + 2, b + 3))
        uvs += [(U[0], V[0]), (U[1], V[0]), (U[1], V[1]), (U[0], V[1])]
    me.from_pydata(verts, [], faces)
    me.materials.append(signs_m)
    uv = me.uv_layers.new(name="UVMap")
    for i, l in enumerate(me.loops):
        uv.data[i].uv = uvs[i]
    for p in me.polygons:
        p.use_smooth = False
    me.update()
    bake_light(me, "signs")
    ob = bpy.data.objects.new("signs", me)
    bpy.context.scene.collection.objects.link(ob)


UNLIT_SKIP = ("concrete", "portal", "portal_frame", "door_metal", "tube_strip", "tube_lamp", "panel_light", "lamp_red", "lamp_amber")


def bake_light(me, name):
    """THE BORE'S OWN LIGHT, baked (a sunset turned the inside of the mountain orange): a shade per face corner from its normal
    and height, as a vertex colour; Godot draws the interior unshaded with it. Lit from the strips high up either side."""
    col = me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    if name in UNLIT_SKIP:
        for c in col.data:
            c.color = (1.0, 1.0, 1.0, 1.0)  # (white: joined into one object with the baked parts, glTF's vertex colour would turn them black)
        return
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            n = me.vertices[vi].normal if poly.use_smooth else poly.normal
            y = me.vertices[vi].co.z
            y = y - ROW_DY if y > ROW_DY - 3.0 else y  # (in its own row)
            up = n.z
            side = abs(n.x)
            k = 0.6 + 0.3 * max(up, 0.0) - 0.2 * max(-up, 0.0) + 0.08 * side
            k *= 0.78 + 0.26 * min(max(y / BH, 0.0), 1.0)
            if y < 0.6 and up < 0.5:
                k *= 0.8
            k = min(max(k, 0.2), 1.0)
            col.data[li].color = (k, k, k, 1.0)


def finish():
    objs = {}
    for (oname, mname), (bm, m) in _parts.items():
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)  # (welded: no cracks or shading seams between the pieces)
        bm.loops.layers.uv.verify()
        me = bpy.data.meshes.new(oname + "_" + mname)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(m)
        for poly in me.polygons:
            poly.use_smooth = bool(m.get("keep_uv"))
        bake_light(me, mname)
        ob = bpy.data.objects.new(oname + "_" + mname, me)
        bpy.context.scene.collection.objects.link(ob)
        objs.setdefault(oname, []).append(ob)
    for oname, obs in objs.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        obs[0].name = oname
        obs[0].data.name = oname
    finish_signs()


finish()
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_vertex_color="ACTIVE")
print("wrote", OUT)
