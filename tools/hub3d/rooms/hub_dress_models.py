"""The hub's new-standard props (tools/hub3d/rooms/hub_dress.json; built in Blender by tools/blender/hub3d_dress.py with
tools/blender/dresslib.py; GPT paints over their render from the hub's painting camera: tools/hub3d/dress.py).

Units: the hub's own metres. The painted hub draws furniture about twice life size across the floor and a little under
life size in height (the sofa is 5 m long with its seat at 0.36 m), so these models are sized to the hub, not to life:
the dress config's scale is 1. Each model stands round its origin on the floor (Z = 0), facing south (-Y, the camera),
Blender axes (X east, Y north, Z up).

  tv          a big flat-screen TV hung on a leaning wall (the hub's west wall: its face leans back `lean` m per m of
              height); the panel follows the lean (never straightened), on a wall bracket, a soundbar under it and a
              cable run down the wall to a floor box. Its origin is the wall face's foot (the floor line).
  pool_table  a full-size 8-ball table: mahogany frame and rails, green felt, six leather pockets with brass caps,
              four turned legs on a stretcher frame, rail sights, balls racked, the cue ball, a cue on the felt and
              chalk on the rail.
  jukebox     a classic arched jukebox: the cabinet, the arched hood with its bubble-tube light bands, the glass
              record window, the selector strip, the speaker grille, chrome trim and feet.
"""
import math
from dresslib import ball, box, cyl, torus, tube

BLACK = (0.06, 0.06, 0.07)
DARK = (0.14, 0.15, 0.17)
STEEL = (0.55, 0.57, 0.6)
CHROME = (0.78, 0.8, 0.84)
BRASS = (0.78, 0.6, 0.28)
MAHOG = (0.36, 0.17, 0.1)
MAHOG_D = (0.24, 0.11, 0.07)
FELT = (0.12, 0.42, 0.27)
FELT_D = (0.09, 0.33, 0.21)
LEATHER = (0.1, 0.07, 0.06)
WHITE = (0.92, 0.91, 0.86)
SCREEN = (0.35, 0.6, 0.95)
SCREEN_LIT = (0.55, 0.75, 0.95)
WALNUT = (0.45, 0.27, 0.14)
AMBER = (1.0, 0.62, 0.18)
RED = (0.85, 0.2, 0.12)
CREAM = (0.92, 0.85, 0.66)
BALLS = [(0.95, 0.8, 0.15), (0.15, 0.25, 0.75), (0.8, 0.15, 0.12), (0.4, 0.15, 0.55), (0.95, 0.5, 0.12),
         (0.12, 0.5, 0.25), (0.5, 0.15, 0.1), (0.05, 0.05, 0.05)]


def _tilt(base, local, a):
    """A point `local` (x, y, z) of a part tilted by `a` degrees about X round `base`, in the model's frame."""
    r = math.radians(a)
    x, y, z = local
    return (base[0] + x, base[1] + y * math.cos(r) - z * math.sin(r), base[2] + y * math.sin(r) + z * math.cos(r))


def tv(p):
    """The wall-hung TV on an articulating arm. Params: lean (m back per m up of the wall face: the panel keeps that
    pitch, never straightened), w (along the wall), h, z0 (bottom height), arm (how far the arm holds it off the
    wall), swivel (degrees the panel is turned on the arm, negative toward the room's south: the camera; its north end
    swings out). Flush on the wall (swivel 0) the panel is a 5 px sliver from the camera: it reads as a TV turned out."""
    import bpy
    from mathutils import Matrix, Vector
    lean = float(p.get("lean", 0.145))
    w, h, d = float(p.get("w", 2.3)), float(p.get("h", 0.82)), 0.07
    z0, arm, sw = float(p.get("z0", 0.46)), float(p.get("arm", 0.48)), float(p.get("swivel", -20.0))
    a = -math.degrees(math.atan(lean))          # (the panel tilts back with the wall: its top toward +Y)
    wall_y = lambda z: lean * z                  # the wall face at height z
    zc = z0 + h * 0.5
    py = wall_y(zc) - arm                        # the arm's swivel head (the panel's back, at its middle)
    b = (0.0, py - d / 2 - 0.03 + lean * (zc - z0), z0)  # the panel's bottom centre (its back on the head, pitched)
    panel = [box(w, d, h, b, BLACK, bevel=0.012, rx=a, name="tv_panel"),
             box(w - 0.09, 0.012, h - 0.09, _tilt(b, (0, -d / 2 - 0.004, 0.045), a), SCREEN, rx=a, name="tv_screen"),
             box(0.6, 0.012, 0.012, _tilt(b, (0.5, -d / 2 - 0.008, h - 0.16), a), SCREEN_LIT, rx=a),   # (a sheen)
             box(0.12, 0.014, 0.025, _tilt(b, (0, -d / 2 - 0.006, 0.005), a), STEEL, rx=a),         # the logo plate
             box(0.03, 0.014, 0.012, _tilt(b, (w / 2 - 0.08, -d / 2 - 0.006, 0.012), a), RED, rx=a),  # standby lamp
             box(0.3, 0.05, 0.22, (0.0, py + 0.045, zc - 0.11), DARK, rx=a)]                          # the VESA plate
    bpy.context.view_layer.update()
    piv = Vector((0.0, py, 0.0))
    turn = Matrix.Translation(piv) @ Matrix.Rotation(math.radians(sw), 4, "Z") @ Matrix.Translation(-piv)
    for ob in panel:
        ob.matrix_world = turn @ ob.matrix_world
    # the wall plate (on the leaning wall) and the two-link arm out to the swivel head
    parts = panel + [box(0.34, 0.03, 0.46, (0.0, wall_y(zc - 0.23) - 0.015, zc - 0.23), DARK, rx=a, name="tv_wallplate")]
    ex = 0.28                                    # (the elbow, off to one side as a folded arm's is)
    parts.append(tube([(0.0, wall_y(zc) - 0.03, zc), (ex, wall_y(zc) - arm * 0.5, zc), (0.0, py + 0.02, zc)], r=0.04, col=STEEL))
    parts.append(cyl(0.06, 0.1, (ex, wall_y(zc) - arm * 0.5, zc - 0.05), DARK, n=10))         # the elbow joint
    parts.append(cyl(0.06, 0.12, (0.0, py, zc - 0.06), DARK, n=10))                           # the swivel head
    # a soundbar on the wall under it, and the cable run down the wall (following its lean) into a box by the skirting
    zs = z0 - 0.2
    parts.append(box(1.5, 0.11, 0.09, (0.0, wall_y(zs) - 0.06, zs), DARK, bevel=0.02, rx=a, name="tv_soundbar"))
    parts.append(box(1.36, 0.008, 0.05, _tilt((0.0, wall_y(zs) - 0.06, zs), (0, -0.059, 0.02), a), (0.24, 0.25, 0.27), rx=a))
    cx = -0.1
    pts = [(cx, py + 0.05, zc - 0.1), (cx, wall_y(zc) - 0.05, zc - 0.25), (cx, wall_y(zs + 0.1) - 0.02, zs + 0.1),
           (cx - 0.45, wall_y(0.25) - 0.02, 0.25), (cx - 0.45, wall_y(0.1) - 0.02, 0.1)]
    parts.append(tube(pts, r=0.018, col=BLACK))
    parts.append(box(0.16, 0.06, 0.12, (cx - 0.45, wall_y(0.04) - 0.03, 0.0), (0.6, 0.6, 0.58), rx=a))
    return parts


def pool_table(p):
    """The 8-ball table, long axis east-west. Params: L, W (overall), H (top of the rails)."""
    L, W, H = float(p.get("L", 4.35)), float(p.get("W", 2.5)), float(p.get("H", 0.58))
    rail, cush = 0.2, 0.07
    fz = H - 0.07                                 # the felt's surface
    parts = []
    # the frame: the apron (the table's body) under the rails, a moulding at its foot
    parts.append(box(L - 0.12, W - 0.12, 0.2, (0, 0, fz - 0.21), MAHOG, bevel=0.02, name="pool_apron"))
    parts.append(box(L - 0.06, W - 0.06, 0.04, (0, 0, fz - 0.23), MAHOG_D, bevel=0.01))
    # the felt bed
    parts.append(box(L - 2 * rail + 0.02, W - 2 * rail + 0.02, 0.02, (0, 0, fz - 0.02), FELT, name="pool_felt"))
    # the rails (wood) and their cushions (felt) round the bed
    for sx, sy, lw, ld in [(0, -(W - rail) / 2, L, rail), (0, (W - rail) / 2, L, rail),
                           (-(L - rail) / 2, 0, rail, W - 2 * rail), ((L - rail) / 2, 0, rail, W - 2 * rail)]:
        parts.append(box(lw, ld, 0.08, (sx, sy, fz - 0.01), MAHOG, bevel=0.02))
    for sx, sy, lw, ld in [(0, -(W / 2 - rail - cush / 2), L - 2 * rail - 0.2, cush), (0, W / 2 - rail - cush / 2, L - 2 * rail - 0.2, cush),
                           (-(L / 2 - rail - cush / 2), 0, cush, W - 2 * rail - 0.2), (L / 2 - rail - cush / 2, 0, cush, W - 2 * rail - 0.2)]:
        parts.append(box(lw, ld, 0.045, (sx, sy, fz), FELT_D))
    # the six pockets: leather cups under brass-capped corners and middles
    for px, py in [(-1, -1), (0, -1), (1, -1), (-1, 1), (0, 1), (1, 1)]:
        x = px * (L / 2 - rail * 0.75)
        y = py * (W / 2 - rail * 0.75)
        parts.append(cyl(0.12, 0.1, (x, y, fz - 0.06), LEATHER, n=14))
        parts.append(cyl(0.095, 0.012, (x, y, fz + 0.075), BLACK, n=14))                 # the pocket's mouth
        parts.append(box(0.24 if px == 0 else 0.26, 0.05, 0.08, (x, y + py * 0.1, fz - 0.01), BRASS, bevel=0.01))
        if px:
            parts.append(box(0.05, 0.26, 0.08, (x + px * 0.1, y, fz - 0.01), BRASS, bevel=0.01))
    # rail sights (mother-of-pearl diamonds)
    for k in (-3, -2, -1, 1, 2, 3):
        for y in (-(W - rail) / 2, (W - rail) / 2):
            parts.append(box(0.04, 0.04, 0.006, (k * (L - 2 * rail) / 8, y, fz + 0.07), WHITE))
    for k in (-1, 1):
        for x in (-(L - rail) / 2, (L - rail) / 2):
            parts.append(box(0.04, 0.04, 0.006, (x, k * (W - 2 * rail) / 4, fz + 0.07), WHITE))
    # the legs: four turned legs and a stretcher frame between them
    lx, ly = L / 2 - 0.42, W / 2 - 0.36
    for x in (-lx, lx):
        for y in (-ly, ly):
            parts.append(cyl(0.12, 0.06, (x, y, 0), MAHOG_D, n=12))                       # the foot
            parts.append(cyl(0.1, fz - 0.27, (x, y, 0.06), MAHOG, n=12, r2=0.13))        # the turned leg
            parts.append(torus(0.115, 0.022, (x, y, fz * 0.45), MAHOG_D))                 # a ring on it
    parts.append(box(2 * lx, 0.08, 0.08, (0, -ly, 0.12), MAHOG_D))
    parts.append(box(2 * lx, 0.08, 0.08, (0, ly, 0.12), MAHOG_D))
    parts.append(box(0.08, 2 * ly, 0.08, (0, 0, 0.12), MAHOG_D))
    # the balls: a rack at the foot spot (east), the cue ball at the head (west), the cue on the felt, chalk on a rail
    r = 0.055
    fx = (L / 2 - rail) * 0.5
    k = 0
    for row in range(5):
        for j in range(row + 1):
            x = fx + row * r * 1.74
            y = (j - row / 2) * r * 2.02
            col = BALLS[7] if (row, j) == (2, 1) else BALLS[k % 7]
            parts.append(ball(r, (x, y, fz + r), col))
            if (row, j) != (2, 1):
                k += 1
    parts.append(ball(r, (-fx, 0.05, fz + r), WHITE))
    parts.append(cyl(0.022, 2.6, (-1.6, -(W / 2 - rail - 0.16), fz + 0.03), WALNUT, n=8, r2=0.012, ry=90, rz=-4))  # (the cue: its butt at the west, its tip at x 1.0)
    parts.append(box(0.06, 0.06, 0.05, (L / 2 - rail * 0.5 - 0.5, -(W - rail) / 2, fz + 0.07), (0.25, 0.45, 0.8)))
    return parts


def jukebox(p):
    """A classic arched jukebox. Params: w, d, body (the cabinet's height under the arch)."""
    w, d, hb = float(p.get("w", 1.0)), float(p.get("d", 0.62)), float(p.get("body", 0.72))
    R = w / 2
    sz = float(p.get("arch", 0.8))                # (the arch squashed a little: the hub's heights)
    parts = [box(w, d, hb, (0, 0, 0.06), WALNUT, bevel=0.03, name="juke_cabinet")]
    # the arched hood: a half-cylinder along the depth, then its bubble-tube light bands round the front
    hood = cyl(R, d, (0, d / 2, hb + 0.06), WALNUT, n=24, rx=90)
    hood.scale = (1.0, sz, 1.0)                    # (local Z of the rotated cylinder is the depth; Y the height)
    parts.append(hood)
    for rr, col, y in [(R + 0.01, AMBER, -d / 2 + 0.02), (R - 0.09, RED, -d / 2 - 0.02), (R - 0.18, AMBER, -d / 2 - 0.02)]:
        arc = [(rr * math.cos(math.pi * i / 16), y, hb + 0.06 + sz * rr * math.sin(math.pi * i / 16)) for i in range(17)]
        parts.append(tube(arc, r=0.035, col=col))
    # the side pilasters (light tubes running down the cabinet's front edges)
    for x in (-R + 0.06, R - 0.06):
        parts.append(box(0.08, 0.04, hb - 0.06, (x, -d / 2 - 0.02, 0.1), AMBER, bevel=0.015))
    # the record window (glass over the mechanism), the selector strip, the grille
    parts.append(box(w - 0.36, 0.03, 0.28, (0, -d / 2 - 0.005, hb - 0.2), (0.55, 0.62, 0.7), bevel=0.02))
    parts.append(cyl(0.11, 0.01, (0, -d / 2 + 0.02, hb - 0.08), BLACK, n=20, rx=90))      # a record on the turntable
    parts.append(box(w - 0.3, 0.06, 0.07, (0, -d / 2 - 0.02, hb - 0.32), CREAM, bevel=0.01))  # title strips
    for i in range(8):
        parts.append(box(0.04, 0.03, 0.03, (-0.28 + i * 0.08, -d / 2 - 0.04, hb - 0.37), CHROME))  # selector keys
    parts.append(box(w - 0.32, 0.03, 0.3, (0, -d / 2 - 0.005, 0.12), (0.3, 0.2, 0.12), bevel=0.02))  # the grille
    for i in range(5):
        parts.append(box(w - 0.4, 0.035, 0.015, (0, -d / 2 - 0.012, 0.15 + i * 0.055), CHROME))
    # chrome trim, the coin slot, feet
    parts.append(box(w + 0.02, d + 0.02, 0.03, (0, 0, hb + 0.04), CHROME))
    parts.append(box(0.08, 0.03, 0.12, (R - 0.16, -d / 2 - 0.02, hb - 0.48), CHROME))
    for x in (-R + 0.1, R - 0.1):
        for y in (-d / 2 + 0.1, d / 2 - 0.1):
            parts.append(box(0.1, 0.1, 0.06, (x, y, 0), DARK))
    return parts


MODELS = {"tv": tv, "pool_table": pool_table, "jukebox": jukebox}
