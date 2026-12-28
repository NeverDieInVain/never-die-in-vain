"""The BATTLESHIP (2026-10-18, the Developer: "add some battleships firing their main cannons at a beta filled shore"):
the fleet's big-gun ship that shells the shore ahead of a TSF landing, built to the GPT concept sheet
docs/art/concept/battleship-concept.png in the TSF carrier's style (tools/blender/tsf_carrier.py, whose helpers this
uses): a 262 m hull with sheer and a flared clipper bow, three triple 46 cm turrets (A and B forward, B superfiring,
C aft), a stepped pagoda tower with its directors and rangefinder, a funnel, a tripod mainmast, six twin secondary
mounts, AA mounts, boats, cranes, a breakwater.

  blender -b --python tools/blender/battleship.py      -> assets/naval/battleship/battleship.glb (+ src/battleship.blend)

FRAME: Godot's (x right = starboard, y up, -z = the bow), metres, the origin at the waterline amidships; the deck is
about 10 m up amidships, 15 at the bow.

TEXTURES: the carrier's GPT-painted set (assets/naval/tsf_carrier/tex/: the same fleet, the same paint), so the glTF
carries no images (export_image_format NONE): scripts/battleship.gd gives each material (bship_<name>) its texture
by name, shared with the carrier's. Its own: tex/marks.png (tools/blender/battleship_tex.py: the hull numbers).

THE RIG (each its own node; Godot drives them):
  Hull                  the ship (static)
  Turret_A / _B / _C    main turrets: yaw about y; origin on the barbette's top, centred; C is built turned aft (yaw pi)
    Guns_<T>            the guns' cradle: elevation about x (+ raises the muzzles); origin on the trunnions
      Barrel_<T>1..3    each barrel: recoil along +z (local); origin on its trunnion, the muzzle 21 m out along -z
  Sec_1..6              twin secondary mounts: yaw; Sec_<n>/SecGuns_<n> elevation (origin on the trunnions)
  Radar_1               the tower's radar: spins about y
  HullNumber            the bow numbers (marks atlas cell 0: Godot shifts the UV a quarter per ship for 11..14)
  Ship_LOD              the far silhouette
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tsf_carrier as tc  # noqa: E402
from tsf_carrier import Acc, B, beam, box, cyl, dome, smooth  # noqa: E402

ROOT = tc.ROOT
OUT = os.path.join(ROOT, "assets", "naval", "battleship")
BLEND = os.path.join(OUT, "src", "battleship.blend")
GLB = os.path.join(OUT, "battleship.glb")
MARKS = os.path.join(OUT, "tex", "marks.png")
L_FLOOD, L_AMBER, L_RED, L_GREEN, L_WIN, L_GLASS = 0, 1, 2, 3, 4, 5

# Turrets: name -> (z, barbette raise above the deck, facing yaw degrees)
TURRETS = {"A": (-80.0, 0.0, 0.0), "B": (-55.0, 4.6, 0.0), "C": (74.0, 0.0, 180.0)}
SECS = [(-9.6, -12.0), (9.6, -12.0), (-9.6, 2.0), (9.6, 2.0), (-9.6, 30.0), (9.6, 30.0)]
BARREL_LEN = 21.0
DECK01 = 3.2  # the 01 level's height over the main deck


# --- Materials: the carrier's texture set, named bship_<name> (Godot fits the textures by name) ---------------
_mats = {}


def material(name):
    if name in _mats:
        return _mats[name]
    tex, _tile, kind = tc.MATS[name]
    m = bpy.data.materials.new("bship_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    img = bpy.data.images.load(MARKS if name == "marks" else os.path.join(tc.TEX, tex), check_existing=True)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    m.use_backface_culling = True
    bsdf.inputs["Roughness"].default_value = 0.82
    if kind == "marks":
        rnd = nt.nodes.new("ShaderNodeMath")
        rnd.operation = "ROUND"
        nt.links.new(tn.outputs["Alpha"], rnd.inputs[0])
        nt.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])
    if kind == "lights":
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 4.0
    _mats[name] = m
    return m


tc.material = material  # (Acc.build looks it up in its module)


def cell(k, u0=0.0, u1=1.0, v0=0.0, v1=1.0):
    """The battleship's marks atlas (4 x 2 cells): corners a b c d (image space) of a sub-rectangle of cell k."""
    cx, cy = (k % 4) / 4.0, (k // 4) / 2.0
    e = 0.004
    U = lambda u: cx + (e + u * (1 - 2 * e)) / 4.0
    Vv = lambda v: cy + (e + v * (1 - 2 * e)) / 2.0
    return [(U(u0), Vv(v0)), (U(u1), Vv(v0)), (U(u1), Vv(v1)), (U(u0), Vv(v1))]


def light(k):
    tc._light_k = k


# --- The hull ---------------------------------------------------------------------------------------------------
LEVELS = [-9.0, -4.0, 0.0, 5.0, None]  # None: the deck (its height follows the sheer)
ZB = [-118.0, -124.0, -127.0, -129.5, -131.0]
ZS = [112.0, 122.0, 127.0, 129.0, 131.0]
HW = [12.5, 16.8, 18.0, 18.3, 18.5]


def deck_y(z):
    """The main deck's height: 10 m amidships, rising to 15.5 at the stem (the sheer), a touch at the stern."""
    return 10.0 + 5.5 * (1.0 - smooth(-131.0, -50.0, z)) ** 1.6 + 0.8 * smooth(80.0, 131.0, z)


def hull_pt(li, t):
    k = li / (len(LEVELS) - 1)
    z = ZB[li] + (ZS[li] - ZB[li]) * t
    y = LEVELS[li] if LEVELS[li] is not None else deck_y(z)
    bt = 0.36 - 0.08 * k
    s = min(t / bt, 1.0)
    f = 1.0 - (1.0 - s) ** (2.5 - 0.9 * k)
    st = 1.0 - (0.62 - 0.12 * k) * smooth(0.74, 1.0, t) ** 1.3
    return Vector((max(0.3, HW[li] * f * st), y, z))


def hull_x(y, z):
    """The half width at height y (below the deck) and z, for things on the side."""
    for li in range(len(LEVELS) - 1):
        y0 = LEVELS[li]
        y1 = LEVELS[li + 1] if LEVELS[li + 1] is not None else deck_y(z)
        if y0 <= y <= y1:
            k = (y - y0) / (y1 - y0)
            at = lambda l: hull_pt(l, min(max((z - ZB[l]) / (ZS[l] - ZB[l]), 0.0), 1.0)).x
            return at(li) * (1 - k) + at(li + 1) * k
    return HW[-1]


def build_hull(acc, n=44, levels=None):
    levels = levels or list(range(len(LEVELS)))
    ts = [(i / n) ** 1.25 for i in range(n + 1)]
    for a, b in zip(levels[:-1], levels[1:]):
        for i in range(n):
            p00, p01 = hull_pt(a, ts[i]), hull_pt(a, ts[i + 1])
            p10, p11 = hull_pt(b, ts[i]), hull_pt(b, ts[i + 1])
            for side in (1, -1):
                q = [Vector((p.x * side, p.y, p.z)) for p in (p00, p01, p11, p10)]
                acc.face(q if side < 0 else list(reversed(q)), "hull")
    top = levels[-1]
    tr = [hull_pt(l, 1.0) for l in levels]
    acc.face([Vector((p.x, p.y, p.z)) for p in tr] + [Vector((-p.x, p.y, p.z)) for p in reversed(tr)], "hull")
    bot = [hull_pt(levels[0], t) for t in ts]
    acc.face([Vector((p.x, p.y, p.z)) for p in bot] + [Vector((-p.x, p.y, p.z)) for p in reversed(bot)], "dark")
    # The deck: strips across between the two sides.
    for i in range(n):
        s0, s1 = hull_pt(top, ts[i]), hull_pt(top, ts[i + 1])
        acc.face([Vector((-s0.x, s0.y, s0.z)), Vector((-s1.x, s1.y, s1.z)), Vector((s1.x, s1.y, s1.z)), Vector((s0.x, s0.y, s0.z))], "hfloor")
    return ts


def build_deck_edge(acc, ts):
    # The deck-edge rail (a top rail on stanchions every few stations) and the bow's bulwark.
    for i in range(len(ts) - 1):
        s0, s1 = hull_pt(4, ts[i]), hull_pt(4, ts[i + 1])
        for sx in (-1, 1):
            a = Vector((sx * (s0.x - 0.15), s0.y + 1.0, s0.z))
            b = Vector((sx * (s1.x - 0.15), s1.y + 1.0, s1.z))
            beam(acc, a, b, 0.09, "dark")
            if i % 2 == 0:
                beam(acc, Vector((a.x, a.y - 1.0, a.z)), a, 0.08, "dark")
            if s0.z < -100.0:  # the bulwark round the bow
                acc.face([Vector((sx * s0.x, s0.y, s0.z)), Vector((sx * s1.x, s1.y, s1.z)), Vector((sx * s1.x, s1.y + 1.3, s1.z)),
                          Vector((sx * s0.x, s0.y + 1.3, s0.z))][::(1 if sx < 0 else -1)], "hull")
    # The armour belt: a slightly proud band along the waterline amidships.
    for sx in (-1, 1):
        for zc in range(-90, 96, 12):
            x = hull_x(1.5, zc)
            box(acc, (sx * (x + 0.15), 1.5, zc + 6.0), (0.3, 4.2, 12.0), "dark")


# --- Main turrets -------------------------------------------------------------------------------------------------
def turret_house(acc):
    """The turret's angular house in its own frame (origin on the barbette's top, the guns toward -z)."""
    lo = [(-7.6, -8.2), (7.6, -8.2), (7.6, 9.0), (-7.6, 9.0)]  # (x, z) at y 0
    hi = [(-6.4, -5.2), (6.4, -5.2), (6.6, 8.4), (-6.6, 8.4)]  # at y 5.6
    L = [Vector((x, 0.0, z)) for x, z in lo]
    H = [Vector((x, 5.6, z)) for x, z in hi]
    acc.face([H[0], H[3], H[2], H[1]], "grey")  # the roof
    for i in range(4):
        j = (i + 1) % 4
        acc.face([L[i], L[j], H[j], H[i]][::-1] if False else [L[i], H[i], H[j], L[j]], "grey")
    # Rangefinder ears at the rear corners, a hatch and periscope hoods on the roof, the vents at the back.
    for sx in (-1, 1):
        box(acc, (sx * 7.9, 3.6, 5.6), (3.4, 1.3, 1.5), "dark")
        box(acc, (sx * 9.4, 3.6, 5.6), (0.4, 1.0, 1.0), "lights", light=L_GLASS)
        box(acc, (sx * 3.4, 5.9, -1.5), (1.4, 0.7, 1.8), "dark")
    box(acc, (0.0, 5.75, 4.5), (3.0, 0.3, 2.4), "dark")
    box(acc, (0.0, 2.6, 9.05), (8.0, 1.4, 0.2), "dark")
    # The "DANGER" band across the rear.
    pts = [Vector((-4.5, 4.2, 8.62)), Vector((4.5, 4.2, 8.62)), Vector((4.5, 5.0, 8.66)), Vector((-4.5, 5.0, 8.66))]
    a, b, c, d = cell(6, 0, 1, 0.33, 0.67)
    acc.face(pts, "marks", [d, c, b, a])


def build_turret(name, z, raise_, yaw, obs):
    y = deck_y(z) + raise_
    # The barbette (part of the hull, it doesn't turn).
    return y


def make_turret_objects(name, z, raise_, yaw, hull_acc, obs):
    y = deck_y(z) + raise_
    cyl(hull_acc, (0.0, y - (raise_ + 1.2) / 2.0 + 0.05, z), 7.4, raise_ + 1.2, "grey", seg=18)
    t_acc = Acc("Turret_" + name)
    turret_house(t_acc)
    t_ob = t_acc.build()
    t_ob.location = B((0.0, y, z))
    t_ob.rotation_euler = (0.0, 0.0, math.radians(yaw))  # (Blender's z is Godot's y: a turn about the vertical)
    obs.append(t_ob)
    g_acc = Acc("Guns_" + name)
    box(g_acc, (0.0, 0.0, -0.4), (9.6, 3.4, 1.0), "dark")  # the mantlet
    for bx in (-2.7, 0.0, 2.7):
        cyl(g_acc, (bx, 0.0, -1.6), 1.15, 2.4, "dark", seg=10, axis="z")  # the blast bags
    g_ob = g_acc.build()
    g_ob.parent = t_ob
    g_ob.location = B((0.0, 2.7, -6.6))
    obs.append(g_ob)
    for k, bx in enumerate((-2.7, 0.0, 2.7)):
        b_acc = Acc("Barrel_%s%d" % (name, k + 1))
        L = BARREL_LEN
        cyl(b_acc, (0.0, 0.0, -L / 2.0 + 1.0), 0.56, L, "dark", seg=10, axis="z", r2=0.82)  # (r: the muzzle end, -z; r2 the breech)
        cyl(b_acc, (0.0, 0.0, -L + 1.2), 0.66, 1.4, "dark", seg=10, axis="z")  # the muzzle swell
        b_ob = b_acc.build()
        b_ob.parent = g_ob
        b_ob.location = B((bx, 0.0, 0.0))
        obs.append(b_ob)
    return [t_ob]


def make_secondaries(hull_acc, obs):
    y0 = deck_y(0.0) + DECK01
    for i, (x, z) in enumerate(SECS):
        cyl(hull_acc, (x, y0 + 0.4, z), 2.2, 0.8, "grey", seg=12)
        s_acc = Acc("Sec_%d" % (i + 1))
        box(s_acc, (0.0, 1.2, 0.3), (4.2, 2.2, 5.2), "grey")
        box(s_acc, (0.0, 2.4, 1.6), (1.6, 0.5, 1.4), "dark")
        s_ob = s_acc.build()
        s_ob.location = B((x, y0 + 0.8, z))
        obs.append(s_ob)
        g_acc = Acc("SecGuns_%d" % (i + 1))
        for bx in (-0.75, 0.75):
            cyl(g_acc, (bx, 0.0, -3.3), 0.15, 6.6, "dark", seg=6, axis="z", r2=0.2)
        box(g_acc, (0.0, 0.0, 0.0), (2.4, 1.0, 0.5), "dark")
        g_ob = g_acc.build()
        g_ob.parent = s_ob
        g_ob.location = B((0.0, 1.3, -2.1))
        obs.append(g_ob)


# --- The superstructure -------------------------------------------------------------------------------------------
def build_superstructure(acc):
    D = deck_y(0.0)
    y1 = D + DECK01
    box(acc, (0.0, D + DECK01 / 2, 0.0), (22.0, DECK01, 72.0), "grey", skip=("bottom",))  # the 01 deckhouse
    for zz in range(-32, 36, 6):  # its lit ports
        for sx in (-1, 1):
            box(acc, (sx * 11.05, D + 1.7, zz), (0.15, 0.8, 1.2), "lights", light=L_WIN if zz % 12 else L_GLASS)
    # The 02 level amidships, between the secondary mounts.
    box(acc, (0.0, y1 + 1.4, 6.0), (13.0, 2.8, 36.0), "grey", skip=("bottom",))
    for zz in range(-10, 24, 5):
        for sx in (-1, 1):
            box(acc, (sx * 6.55, y1 + 1.5, zz), (0.15, 0.7, 1.0), "lights", light=L_WIN if zz % 10 else L_GLASS)
    # The pagoda tower: tiers, each with a wider platform round its top.
    tz = -24.0
    tiers = [(16.0, 18.0, 6.0), (13.5, 14.0, 5.2), (11.5, 11.0, 4.6), (10.0, 9.0, 4.0), (12.5, 8.5, 3.4), (8.5, 7.0, 3.2)]
    y = y1
    for k, (w, d, h) in enumerate(tiers):
        zc = tz - 0.6 * k
        box(acc, (0.0, y + h / 2, zc), (w, h, d), "grey", skip=("bottom",))
        if k == 4:  # the bridge: windows round its front and sides
            box(acc, (0.0, y + 1.8, zc - d / 2 - 0.05), (w - 1.0, 1.2, 0.2), "lights", light=L_WIN)
            for sx in (-1, 1):
                box(acc, (sx * (w / 2 + 0.05), y + 1.8, zc), (0.2, 1.2, d - 1.0), "lights", light=L_GLASS)
                box(acc, (sx * (w / 2 + 1.6), y + 0.15, zc - 2.0), (3.2, 0.3, 3.0), "grey")  # the bridge wings
        else:
            box(acc, (0.0, y + h + 0.15, zc), (w + 2.4, 0.3, d + 2.0), "dark")  # the platform
            for sx in (-1, 1):
                box(acc, (sx * (w / 2 + 1.15), y + h + 0.8, zc), (0.08, 1.0, d + 2.0), "dark")  # its rail
        y += h + (0.3 if k != 4 else 0.0)
    # The main director on top: its drum and the rangefinder's long arms; the mast and the radar over it.
    zc = tz - 3.0
    cyl(acc, (0.0, y + 1.3, zc), 2.6, 2.6, "grey", seg=12)
    box(acc, (0.0, y + 3.1, zc), (12.0, 1.1, 1.4), "dark")
    for sx in (-1, 1):
        box(acc, (sx * 6.1, y + 3.1, zc), (0.4, 0.9, 0.9), "lights", light=L_GLASS)
    for sx in (-1, 1):
        for sz in (-1, 1):
            beam(acc, (sx * 0.9, y + 3.6, zc + sz * 0.9), (sx * 0.4, y + 11.0, zc + sz * 0.4), 0.18, "dark")
    box(acc, (0.0, y + 9.0, zc), (8.0, 0.25, 0.25), "dark")  # the yard
    for sx in (-1, 1):
        cyl(acc, (sx * 3.9, y + 9.4, zc), 0.18, 0.4, "lights", seg=6, light=L_RED)
    radar_at = Vector((0.0, y + 11.2, zc))
    # Secondary directors on the tower's lower tiers.
    for sx in (-1, 1):
        cyl(acc, (sx * 5.0, y1 + 9.9, tz + 3.5), 1.3, 1.6, "grey", seg=10)
        dome(acc, (sx * 5.0, y1 + 10.7, tz + 3.5), 1.3, "grey", seg=10, rings=2)
    # The funnel: raked, oval, capped, soot-dark at its top.
    fz = 4.0
    seg = 14
    for i in range(seg):
        a0, a1 = i / seg * math.tau, (i + 1) / seg * math.tau
        P = lambda a, yy, k: Vector((math.cos(a) * 3.6 * k, yy, fz + math.sin(a) * 5.4 * k + (yy - y1) * 0.12))
        q = [P(a0, y1, 1.0), P(a1, y1, 1.0), P(a1, y1 + 15.0, 0.92), P(a0, y1 + 15.0, 0.92)]
        tc._light_k = 0
        acc.face(list(reversed(q)), "grey")
        q2 = [P(a0, y1 + 15.0, 0.92), P(a1, y1 + 15.0, 0.92), P(a1, y1 + 17.0, 0.92), P(a0, y1 + 17.0, 0.92)]
        acc.face(list(reversed(q2)), "dark")
        acc.face([P(a0, y1 + 16.2, 0.8), P(a1, y1 + 16.2, 0.8), P(a1, y1 + 16.2, 0.0)], "dark")  # the dark inside
    # The tripod mainmast aft of the funnel, its yards and a search radar.
    mz = 20.0
    apex = Vector((0.0, y1 + 22.0, mz))
    for leg in ((0.0, mz - 4.0), (-3.5, mz + 3.0), (3.5, mz + 3.0)):
        beam(acc, (leg[0], y1, leg[1]), apex, 0.55, "grey")
    cyl(acc, (0.0, apex.y + 4.0, mz), 0.25, 8.0, "grey", seg=6)
    box(acc, (0.0, apex.y + 2.0, mz), (10.0, 0.25, 0.25), "dark")
    box(acc, (0.0, apex.y + 5.5, mz), (4.0, 1.4, 0.3), "dark")
    cyl(acc, (0.0, apex.y + 8.2, mz), 0.25, 0.5, "lights", seg=6, light=L_RED)
    # The after deckhouse with its director; boats, cranes, AA mounts.
    box(acc, (0.0, y1 + 2.0, 33.0), (12.0, 4.0, 12.0), "grey", skip=("bottom",))
    cyl(acc, (0.0, y1 + 5.0, 33.0), 2.0, 2.0, "grey", seg=10)
    box(acc, (0.0, y1 + 6.4, 33.0), (7.0, 0.9, 1.1), "dark")
    for sx in (-1, 1):
        for bz in (12.0, 20.0):
            box(acc, (sx * 7.0, y1 + 0.9, bz), (2.4, 1.6, 7.0), "grey")  # the boats on their chocks
            box(acc, (sx * 7.0, y1 + 1.75, bz), (2.0, 0.3, 6.4), "dark")
        beam(acc, (sx * 4.6, y1, 26.0), (sx * 4.6, y1 + 7.0, 26.0), 0.6, "grey")  # the boat crane
        beam(acc, (sx * 4.6, y1 + 7.0, 26.0), (sx * 10.5, y1 + 9.0, 18.0), 0.4, "grey")
        for (ax, az) in ((10.0, -30.0), (10.0, 16.0), (10.4, 40.0)):
            box(acc, (sx * ax, y1 + 0.7, az), (1.8, 1.4, 1.8), "grey")
            for bb in (-0.35, 0.35):
                cyl(acc, (sx * ax + bb, y1 + 1.0, az - 1.6), 0.08, 2.0, "dark", seg=4, axis="z")
    return radar_at


def build_foredeck(acc):
    # The breakwater ahead of A turret, the capstans and the anchor chains, the jack staff.
    zb = -96.0
    yb = deck_y(zb)
    for sx in (-1, 1):
        box(acc, (sx * 4.5, yb + 0.9, zb), (10.0, 1.8, 0.4), "grey", yaw=sx * -28.0)
    for sx in (-1, 1):
        cyl(acc, (sx * 3.0, deck_y(-112.0) + 0.4, -112.0), 0.9, 0.8, "dark", seg=10)
        beam(acc, (sx * 3.0, deck_y(-112.0) + 0.1, -112.0), (sx * 5.5, deck_y(-121.0) + 0.1, -121.0), 0.5, "dark")
        x = hull_x(9.0, -118.0)
        box(acc, (sx * (x + 0.1), 9.0, -118.0), (0.4, 1.8, 1.8), "dark")  # the hawse
    beam(acc, (0.0, deck_y(-130.0), -130.0), (0.0, deck_y(-130.0) + 6.0, -130.0), 0.15, "dark")


def build_hull_number(obs):
    acc = Acc("HullNumber")
    for sx in (-1, 1):
        n = 5
        z0, z1, ya, yb = -112.0, -98.0, 2.5, 11.0
        for k in range(n):
            za, zb = z0 + (z1 - z0) * k / n, z0 + (z1 - z0) * (k + 1) / n
            pts = [Vector((sx * (hull_x(y, z) + 0.2), y, z)) for (z, y) in ((za, ya), (zb, ya), (zb, yb), (za, yb))]
            ua, ub = (1 - k / n, 1 - (k + 1) / n) if sx > 0 else (k / n, (k + 1) / n)
            lo, hi = min(ua, ub), max(ua, ub)
            cu = cell(0, lo, hi, 0, 1)
            la = cu[0][0] if ua < ub else cu[1][0]
            lb = cu[1][0] if ua < ub else cu[0][0]
            vt, vb = cu[0][1], cu[2][1]
            uvs = [(la, vb), (lb, vb), (lb, vt), (la, vt)]
            acc.face(pts if sx < 0 else list(reversed(pts)), "marks", uvs if sx < 0 else list(reversed(uvs)))
    obs.append(acc.build())
    return acc.tris()


def build_radar(at, obs):
    acc = Acc("Radar_1")
    box(acc, (0.0, 0.4, 0.0), (0.8, 0.8, 0.8), "dark")
    box(acc, (0.0, 1.4, 0.2), (5.5, 1.6, 0.25), "grey")
    ob = acc.build()
    ob.location = B(at)
    obs.append(ob)


def build_lod(obs):
    acc = Acc("Ship_LOD")
    build_hull(acc, n=12, levels=[0, 2, 4])
    D = deck_y(0.0)
    box(acc, (0.0, D + 1.6, 0.0), (22.0, 3.2, 72.0), "grey", skip=("bottom",))
    box(acc, (0.0, D + 3.2 + 9.0, -24.0), (14.0, 18.0, 16.0), "grey", skip=("bottom",))
    box(acc, (0.0, D + 3.2 + 8.0, 4.0), (7.0, 16.0, 10.0), "grey", skip=("bottom",))
    for name, (z, r, yaw) in TURRETS.items():
        y = deck_y(z) + r
        box(acc, (0.0, y + 2.8, z), (14.0, 5.6, 16.0), "grey", skip=("bottom",))
        box(acc, (0.0, y + 2.7, z + (-17.0 if yaw == 0 else 17.0)), (8.0, 1.2, 20.0), "dark")
    obs.append(acc.build())
    return acc.tris()


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = []
    hull = Acc("Hull")
    ts = build_hull(hull)
    build_deck_edge(hull, ts)
    radar_at = build_superstructure(hull)
    build_foredeck(hull)
    for name, (z, r, yaw) in TURRETS.items():
        make_turret_objects(name, z, r, yaw, hull, obs)
    make_secondaries(hull, obs)
    obs.insert(0, hull.build())
    build_radar(radar_at, obs)
    nt = build_hull_number(obs)
    lt = build_lod(obs)
    moving = sum(len(o.data.polygons) for o in obs if o.name.startswith(("Turret", "Guns", "Barrel", "Sec", "Radar")))
    print("TRIS hull %d, turrets/guns/secondaries ~%d faces, numbers %d, LOD %d" % (hull.tris(), moving, nt, lt))
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    gd = os.path.join(os.path.dirname(BLEND), ".gdignore")
    if not os.path.exists(gd):
        open(gd, "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_texcoords=True, export_normals=True, export_materials="EXPORT", export_image_format="NONE")
    print("wrote", GLB)


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 5000
    for name, pos, look, ortho in (("side", (-600, 15, 0), (0, 15, 0), 280), ("top", (0, 600, 0.01), (0, 0, 0), 280),
                                   ("quarter", (-160, 70, -170), (0, 12, 0), 0)):
        cam.location = B(pos)
        cam.rotation_euler = (B(look) - B(pos)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = ortho or 1
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    if argv and argv[0] == "render":
        render(argv[1])
