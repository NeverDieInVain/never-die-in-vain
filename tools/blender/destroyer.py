"""The ESCORT DESTROYER (2026-11-03, for the fleet off the coast in OPERATION: BEACHHEAD): a ~140 m late-80s/90s
guided-missile destroyer of the same navy as the battleship and the TSF carrier, scenery only. Built in the battleship's
style (tools/blender/battleship.py; the helpers of tools/blender/tsf_carrier.py): a flared bow with sheer, one forward
5 inch gun, a box bridge under a lattice mast and radar, two raked funnels, a missile deck and torpedo tubes amidships,
a hangar and a helipad aft, CIWS domes.

  blender -b --python tools/blender/destroyer.py [-- render <dir>]   -> assets/naval/destroyer/destroyer.glb (+ src/destroyer.blend)

FRAME: Godot's (x right = starboard, y up, -z = the bow), metres, origin at the waterline amidships; deck ~6 m up amidships.
TEXTURES: the battleship's material names (bship_<name>), so the same texture set applies; no images in the glTF.
NODES: Hull, Turret_A (yaw about y; origin on the barbette top) / Guns_A (elevation about x), Radar_1 (spins about y),
       HullNumber (marks atlas cell 0), Ship_LOD (far silhouette).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tsf_carrier as tc  # noqa: E402
import battleship as bs  # noqa: E402  (sets tc.material to the bship_ materials)
from tsf_carrier import Acc, B, beam, box, cyl, dome, smooth  # noqa: E402

ROOT = tc.ROOT
OUT = os.path.join(ROOT, "assets", "naval", "destroyer")
BLEND = os.path.join(OUT, "src", "destroyer.blend")
GLB = os.path.join(OUT, "destroyer.glb")
L_FLOOD, L_AMBER, L_RED, L_GREEN, L_WIN, L_GLASS = 0, 1, 2, 3, 4, 5
cell = bs.cell

LEVELS = [-5.0, -2.2, 0.0, 3.0, None]
ZB = [-56.0, -62.0, -65.0, -67.5, -70.0]
ZS = [58.0, 64.0, 67.0, 69.0, 70.0]
HW = [4.6, 7.0, 8.0, 8.3, 8.4]
TURRET_Z = -48.0


def deck_y(z):
    return 6.0 + 3.2 * (1.0 - smooth(-70.0, -25.0, z)) ** 1.6 + 0.3 * smooth(40.0, 70.0, z)


def hull_pt(li, t):
    k = li / (len(LEVELS) - 1)
    z = ZB[li] + (ZS[li] - ZB[li]) * t
    y = LEVELS[li] if LEVELS[li] is not None else deck_y(z)
    bt = 0.34 - 0.06 * k
    s = min(t / bt, 1.0)
    f = 1.0 - (1.0 - s) ** (2.4 - 0.8 * k)
    st = 1.0 - (0.2 - 0.04 * k) * smooth(0.8, 1.0, t)
    return Vector((max(0.25, HW[li] * f * st), y, z))


def hull_x(y, z):
    for li in range(len(LEVELS) - 1):
        y0 = LEVELS[li]
        y1 = LEVELS[li + 1] if LEVELS[li + 1] is not None else deck_y(z)
        if y0 <= y <= y1:
            k = (y - y0) / (y1 - y0)
            at = lambda l: hull_pt(l, min(max((z - ZB[l]) / (ZS[l] - ZB[l]), 0.0), 1.0)).x
            return at(li) * (1 - k) + at(li + 1) * k
    return HW[-1]


def build_hull(acc, n=34, levels=None):
    levels = levels or list(range(len(LEVELS)))
    ts = [(i / n) ** 1.2 for i in range(n + 1)]
    for a, b in zip(levels[:-1], levels[1:]):
        for i in range(n):
            p00, p01 = hull_pt(a, ts[i]), hull_pt(a, ts[i + 1])
            p10, p11 = hull_pt(b, ts[i]), hull_pt(b, ts[i + 1])
            for side in (1, -1):
                q = [Vector((p.x * side, p.y, p.z)) for p in (p00, p01, p11, p10)]
                acc.face(q if side < 0 else list(reversed(q)), "hull")
    top = levels[-1]
    tr = [hull_pt(l, 1.0) for l in levels]
    acc.face([Vector(p) for p in tr] + [Vector((-p.x, p.y, p.z)) for p in reversed(tr)], "hull")
    bot = [hull_pt(levels[0], t) for t in ts]
    acc.face([Vector(p) for p in bot] + [Vector((-p.x, p.y, p.z)) for p in reversed(bot)], "dark")
    for i in range(n):
        s0, s1 = hull_pt(top, ts[i]), hull_pt(top, ts[i + 1])
        acc.face([Vector((-s0.x, s0.y, s0.z)), Vector((-s1.x, s1.y, s1.z)), Vector((s1.x, s1.y, s1.z)), Vector((s0.x, s0.y, s0.z))], "deck")
    return ts


def build_rails(acc, ts):
    for i in range(0, len(ts) - 1):
        s0, s1 = hull_pt(4, ts[i]), hull_pt(4, ts[i + 1])
        for sx in (-1, 1):
            a = Vector((sx * (s0.x - 0.12), s0.y + 0.9, s0.z))
            b = Vector((sx * (s1.x - 0.12), s1.y + 0.9, s1.z))
            beam(acc, a, b, 0.07, "dark")
            if i % 3 == 0:
                beam(acc, Vector((a.x, a.y - 0.9, a.z)), a, 0.06, "dark")
    for sx in (-1, 1):
        for zc in range(-50, 56, 12):
            x = hull_x(0.5, zc)
            box(acc, (sx * (x + 0.08), 0.6, zc + 6.0), (0.16, 1.4, 12.0), "dark")
        box(acc, (sx * (hull_x(6.0, -62.0) + 0.1), 6.0, -62.0), (0.3, 1.2, 1.2), "dark")  # hawse


def build_turret(hull_acc, obs):
    y = deck_y(TURRET_Z)
    cyl(hull_acc, (0.0, y + 0.3, TURRET_Z), 2.6, 0.6, "grey", seg=14)
    t = Acc("Turret_A")
    lo = [(-2.4, -2.8), (2.4, -2.8), (2.6, 3.0), (-2.6, 3.0)]
    hi = [(-1.7, -2.0), (1.7, -2.0), (1.9, 2.6), (-1.9, 2.6)]
    L = [Vector((x, 0.0, z)) for x, z in lo]
    H = [Vector((x, 2.0, z)) for x, z in hi]
    t.face([H[0], H[3], H[2], H[1]], "grey")
    for i in range(4):
        j = (i + 1) % 4
        t.face([L[i], H[i], H[j], L[j]], "grey")
    box(t, (0.0, 2.15, 1.0), (1.0, 0.3, 1.2), "dark")
    o = t.build()
    o.location = B((0.0, y + 0.6, TURRET_Z))
    obs.append(o)
    g = Acc("Guns_A")
    box(g, (0.0, 0.0, -0.1), (2.0, 1.2, 0.8), "dark")
    cyl(g, (0.0, 0.0, -3.2), 0.19, 6.0, "dark", seg=8, axis="z", r2=0.28)
    cyl(g, (0.0, 0.0, -6.35), 0.26, 0.5, "dark", seg=8, axis="z")
    go = g.build()
    go.parent = o
    go.location = B((0.0, 1.0, -2.6))
    obs.append(go)


def build_super(acc):
    Dm = deck_y(0.0)
    box(acc, (0.0, Dm + 1.5, -12.0), (11.2, 3.0, 48.0), "grey", skip=("bottom",))
    for z in range(-34, 10, 4):
        for sx in (-1, 1):
            box(acc, (sx * 5.65, Dm + 1.7, z), (0.12, 0.7, 1.4), "lights", light=L_WIN if z % 8 else L_GLASS)
    y1 = Dm + 3.0
    box(acc, (0.0, y1 + 1.5, -26.0), (11.0, 3.0, 12.0), "grey", skip=("bottom",))
    box(acc, (0.0, y1 + 3.6, -26.8), (9.4, 2.4, 9.0), "grey", skip=("bottom",))
    box(acc, (0.0, y1 + 3.7, -31.32), (8.6, 1.0, 0.14), "lights", light=L_WIN)
    for sx in (-1, 1):
        box(acc, (sx * 4.72, y1 + 3.7, -26.8), (0.14, 1.0, 7.6), "lights", light=L_GLASS)
        box(acc, (sx * 6.4, y1 + 2.6, -29.0), (3.2, 0.25, 3.0), "grey")
        box(acc, (sx * 7.95, y1 + 3.1, -29.0), (0.07, 0.9, 3.0), "dark")
    box(acc, (0.0, y1 + 5.0, -26.8), (10.0, 0.3, 9.8), "dark")
    # Lattice mast over the bridge's after end, the air search radar on top.
    mz = -22.0
    top = Vector((0.0, y1 + 14.0, mz))
    for lx, lz in ((-1.8, -1.4), (1.8, -1.4), (-1.8, 1.4), (1.8, 1.4)):
        beam(acc, (lx, y1 + 4.9, mz + lz), (lx * 0.2, top.y - 3.0, mz + lz * 0.2), 0.1, "grey")
    box(acc, (0.0, y1 + 9.0, mz), (4.2, 0.2, 1.4), "dark")
    box(acc, (0.0, y1 + 12.0, mz), (7.0, 0.18, 0.18), "dark")
    cyl(acc, (0.0, top.y - 0.5, mz), 0.35, 3.0, "grey", seg=8)
    box(acc, (0.0, y1 + 6.5, mz - 3.2), (2.2, 2.0, 2.0), "dark")
    dome(acc, (0.0, y1 + 7.5, mz - 3.2), 1.15, "grey", seg=10, rings=2)
    cyl(acc, (0.0, top.y + 1.2, mz), 0.12, 0.5, "lights", seg=6, light=L_RED)
    # Raked oval funnels.
    for fz, hh in ((-4.0, 6.5), (8.5, 5.5)):
        seg = 14
        for i in range(seg):
            a0, a1 = i / seg * math.tau, (i + 1) / seg * math.tau
            P = lambda a, yy: Vector((math.cos(a) * 2.2 * (1.0 - 0.1 * (yy - y1) / hh), yy,
                                      fz + math.sin(a) * 3.1 * (1.0 - 0.1 * (yy - y1) / hh) + (yy - y1) * 0.22))
            q = [P(a0, y1), P(a1, y1), P(a1, y1 + hh), P(a0, y1 + hh)]
            acc.face(list(reversed(q)), "grey")
            q2 = [P(a0, y1 + hh), P(a1, y1 + hh), P(a1, y1 + hh + 0.9), P(a0, y1 + hh + 0.9)]
            acc.face(list(reversed(q2)), "dark")
            acc.face([P(a0, y1 + hh + 0.5), P(a1, y1 + hh + 0.5), Vector((0.0, y1 + hh + 0.5, fz + hh * 0.22))], "dark")
    # Missile deck (VLS), torpedo tubes either side, boats.
    vz = 18.0
    box(acc, (0.0, Dm + 0.4, vz), (7.4, 0.8, 8.0), "dark")
    for ix in range(-2, 3):
        for iz in range(-1, 2):
            box(acc, (ix * 1.4, Dm + 0.85, vz + iz * 2.4), (1.0, 0.1, 1.0), "grey")
    for sx in (-1, 1):
        for tz in (14.0, 20.0):
            box(acc, (sx * 6.2, Dm + 0.9, tz), (1.6, 1.8, 3.2), "grey", yaw=sx * -10.0)
            beam(acc, (sx * 6.4, Dm + 1.9, tz - 1.4), (sx * 6.6, Dm + 1.9, tz + 1.4), 0.5, "dark")
        box(acc, (sx * 6.2, Dm + 0.6, 3.0), (2.4, 1.2, 4.4), "grey")
    # Hangar aft with a CIWS on its roof; the helipad behind.
    hz = 33.0
    box(acc, (0.0, Dm + 2.2, hz), (11.0, 4.4, 12.0), "grey", skip=("bottom",))
    box(acc, (0.0, Dm + 2.3, hz + 6.05), (4.2, 3.0, 0.14), "dark")
    cyl(acc, (0.0, Dm + 5.0, hz - 1.5), 0.9, 1.0, "grey", seg=10)
    dome(acc, (0.0, Dm + 5.5, hz - 1.5), 1.0, "grey", seg=10, rings=2)
    py = deck_y(55.0)
    box(acc, (0.0, py + 0.05, 55.0), (13.0, 0.1, 20.0), "dark")
    for zz in (46.0, 64.0):
        for sx in (-1, 1):
            cyl(acc, (sx * 6.2, py + 0.3, zz), 0.15, 0.4, "lights", seg=6, light=L_GREEN)
    cyl(acc, (0.0, deck_y(66.0) + 0.5, 66.5), 0.8, 1.0, "grey", seg=10)
    dome(acc, (0.0, deck_y(66.0) + 1.0, 66.5), 0.9, "grey", seg=10, rings=2)
    for sx in (-1, 1):
        cyl(acc, (sx * 2.0, deck_y(-60.0) + 0.3, -60.0), 0.6, 0.6, "dark", seg=8)
    beam(acc, (0.0, deck_y(-69.5), -69.5), (0.0, deck_y(-69.5) + 4.0, -69.5), 0.1, "dark")
    return Vector((0.0, top.y + 1.5, mz))


def build_hull_number(obs):
    acc = Acc("HullNumber")
    for sx in (-1, 1):
        n = 4
        z0, z1, ya, yb = -50.0, -40.0, 1.6, 5.4
        for k in range(n):
            za, zb = z0 + (z1 - z0) * k / n, z0 + (z1 - z0) * (k + 1) / n
            pts = [Vector((sx * (hull_x(y, z) + 0.12), y, z)) for (z, y) in ((za, ya), (zb, ya), (zb, yb), (za, yb))]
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
    box(acc, (0.0, 0.2, 0.0), (0.4, 0.4, 0.4), "dark")
    box(acc, (0.0, 0.9, 0.0), (4.8, 1.2, 0.5), "grey")
    ob = acc.build()
    ob.location = B(at)
    obs.append(ob)


def build_lod(obs):
    acc = Acc("Ship_LOD")
    build_hull(acc, n=8, levels=[0, 2, 4])
    Dm = deck_y(0.0)
    box(acc, (0.0, Dm + 1.5, -12.0), (11.2, 3.0, 48.0), "grey", skip=("bottom",))
    box(acc, (0.0, Dm + 3.4 + 4.0, -26.0), (10.0, 8.0, 10.0), "grey", skip=("bottom",))
    box(acc, (0.0, Dm + 3.4 + 9.0, -22.0), (1.4, 18.0, 1.4), "grey", skip=("bottom",))
    box(acc, (0.0, Dm + 3.4 + 4.0, 0.0), (6.0, 8.0, 10.0), "grey", skip=("bottom",))
    box(acc, (0.0, Dm + 2.2, 33.0), (11.0, 4.4, 12.0), "grey", skip=("bottom",))
    box(acc, (0.0, deck_y(TURRET_Z) + 2.0, TURRET_Z - 1.5), (4.0, 3.0, 8.0), "dark")
    obs.append(acc.build())
    return acc.tris()


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = []
    hull = Acc("Hull")
    ts = build_hull(hull)
    build_rails(hull, ts)
    radar_at = build_super(hull)
    build_turret(hull, obs)
    obs.insert(0, hull.build())
    build_radar(radar_at, obs)
    nt = build_hull_number(obs)
    lt = build_lod(obs)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs if o.name != "Ship_LOD")
    print("TRIS hull %d, full mesh %d, numbers %d, LOD %d" % (hull.tris(), tris, nt, lt))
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
    bsb = os.path.join(bs.OUT, "src", "battleship.blend")
    with bpy.data.libraries.load(bsb, link=False) as (src, dst):
        dst.objects = [n for n in src.objects]
    bsobs = [o for o in dst.objects if o is not None]
    for o in bsobs:
        sc.collection.objects.link(o)
        if o.parent is None:
            o.location.x += 70.0
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 5000
    bpy.data.objects["Ship_LOD"].hide_render = True  # (the far silhouette sits inside the full mesh)
    shots = (("front", (-30, 12, -120), (0, 14, 0), 0, 1200, 800, False),
             ("side", (-300, 14, 0), (0, 14, 0), 175, 1600, 500, False),
             ("3q", (-120, 45, -150), (0, 12, 0), 0, 1400, 800, False),
             ("compare", (-250, 130, -330), (35, 8, -20), 0, 1800, 800, True))
    for name, pos, look, ortho, rx, ry, with_bs in shots:
        for o in bsobs:
            o.hide_render = (not with_bs) or o.name.startswith("Ship_LOD")
        sc.render.resolution_x, sc.render.resolution_y = rx, ry
        cam.location = B(pos)
        cam.rotation_euler = (B(look) - B(pos)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = ortho or 1
        sc.render.filepath = os.path.join(out_dir, "destroyer_%s.png" % name)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    if argv and argv[0] == "render":
        render(argv[1])
