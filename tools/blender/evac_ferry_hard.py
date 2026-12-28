"""The evacuation ferry, hand-built (the Developer 2026-11-09: Meshy's "looks melted"): flat hard-edged hull and deck blocks with
GPT's side elevation (assets/naval/evac_ship/src/ferry_elevation.png, 20.48 px a metre) projected on their sides.

  python tools/blender/evac_ferry_hard.py                              (the atlas)
  blender -b --python tools/blender/evac_ferry_hard.py -- <out.glb>

75 m long, the waterline at the origin, the bow towards the game's -z (scripts/evac.gd). Object EvacShip_0.
"""
import math
import os
import sys

try:
    import bmesh
    import bpy
    from mathutils import Vector
    IN_BLENDER = True
except ImportError:  # (plain Python: the atlas, which needs Pillow; run that first)
    import numpy as np
    from PIL import Image
    IN_BLENDER = False

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "assets", "naval", "evac_ship", "src")
PPM = 20.48
WATER = 680.0  # the painting's row of the waterline
CROP_TOP = 270
AW, AH = 1536, 768  # the atlas: the elevation's rows from CROP_TOP, the flat patches below
PATCH_Y = 456
PATCHES = {"deck": (0, 700), "funnel": (700, 860), "orange": (860, 1000), "steel": (1000, 1200), "white": (1200, 1536)}


def make_atlas():
    el = np.asarray(Image.open(os.path.join(SRC, "ferry_elevation.png")).convert("RGB")).astype(np.float32)
    a = np.zeros((AH, AW, 3), np.float32)
    a[:PATCH_Y] = el[CROP_TOP:CROP_TOP + PATCH_Y]
    tile = np.asarray(Image.open(os.path.join(ROOT, "assets", "props", "detail_hull.png")).convert("L").resize((AW, AH))).astype(np.float32) / 255.0
    g = tile[PATCH_Y:] / tile[PATCH_Y:].mean()
    g = g[..., None]
    H = AH - PATCH_Y

    def fill(name, col):
        x0, x1 = PATCHES[name]
        a[PATCH_Y:, x0:x1] = np.array(col, np.float32) * g[:, x0:x1]
    fill("deck", (98, 104, 100))
    fill("funnel", (24, 24, 26))
    fill("orange", (206, 92, 28))
    fill("steel", (118, 122, 124))
    fill("white", (214, 214, 206))
    x0, x1 = PATCHES["funnel"]
    for v0, v1 in ((0.22, 0.42), (0.58, 0.78)):
        a[PATCH_Y + int(H * v0):PATCH_Y + int(H * v1), x0:x1] = np.array((206, 164, 38), np.float32) * g[int(H * v0):int(H * v1), x0:x1]
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")
    p = os.path.join(SRC, "ferry_atlas.png")
    im.save(p, optimize=True)
    return p


faces = []  # (verts [(x, up, z game)], uvs [(u, v image)])


def world(px, py, x):
    return (x, (WATER - py) / PPM, px / PPM - 37.5)


def side_uv(px, py):
    return (px / AW, (py - CROP_TOP) / AH)


def add(pts, uvs, out):
    pts = [Vector(p) for p in pts]
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    if n.length < 1e-9 and len(pts) > 3:
        n = (pts[2] - pts[1]).cross(pts[3] - pts[1])
    if n.dot(Vector(out)) < 0:
        pts.reverse()
        uvs = list(reversed(uvs))
    faces.append((pts, uvs))


def patch_uv(name, u, v):
    x0, x1 = PATCHES[name]
    return ((x0 + 2 + (x1 - x0 - 4) * u) / AW, (PATCH_Y + 2 + (AH - PATCH_Y - 4) * v) / AH)


def patch(name, pts, out, scale=None):
    """A face on a flat patch: u, v from its two longest axes (the first two corners' edge is u)."""
    u0, u1, v0, v1 = 0.0, 1.0, 0.0, 1.0
    if scale is not None:
        u0, u1, v0, v1 = scale
    q = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    add(pts, [patch_uv(name, *c) for c in q[:len(pts)]], out)


STATIONS = [(0, 0.0), (40, 1.7), (82, 3.1), (150, 4.5), (220, 5.5), (310, 6.4), (420, 6.9), (520, 7.0), (1400, 7.0), (1500, 6.6), (1536, 6.1)]


def hb(px):
    for (a, ba), (b, bb) in zip(STATIONS, STATIONS[1:]):
        if a <= px <= b:
            return ba + (bb - ba) * (px - a) / (b - a)
    return STATIONS[-1][1]


HULL_PX = [0, 40, 82, 150, 220, 310, 420, 520, 700, 900, 1100, 1300, 1400, 1500, 1536]
FORE = 310


def top_of(px, aft):
    return 507.0 if (px > FORE or (px == FORE and aft)) else 480.0


def bottom_of(px):
    return 480.0 + (px / 82.0) * 240.0 if px < 82 else 720.0


def hull():
    for s0, s1 in zip(HULL_PX, HULL_PX[1:]):
        t0, t1 = top_of(s0, True), top_of(s1, False)
        b0, b1 = bottom_of(s0), bottom_of(s1)
        h0, h1 = hb(s0), hb(s1)
        m0, m1 = min(620.0, (t0 + b0) * 0.5 if s0 < 82 else 620.0), min(620.0, (t1 + b1) * 0.5 if s1 < 82 else 620.0)
        # (the stem's edge in the painting borders its white: the UVs kept a little inside the ship there)
        u0, u1 = s0 + (24 if s0 <= 82 else 0), s1 + (24 if s1 <= 82 else 0)
        for sd in (-1, 1):
            add([world(s0, t0, sd * h0), world(s1, t1, sd * h1), world(s1, m1, sd * h1 * 0.98), world(s0, m0, sd * h0 * 0.98)],
                [side_uv(u0, t0 + 2), side_uv(u1, t1 + 2), side_uv(u1, m1), side_uv(u0, m0)], (sd, 0, 0))
            k0, k1 = 0.0 if s0 <= 82 else 0.6, 0.0 if s1 <= 82 else 0.6  # (the two sides meet on the stem)
            add([world(s0, m0, sd * h0 * 0.98), world(s1, m1, sd * h1 * 0.98), world(s1, b1, sd * h1 * k1), world(s0, b0, sd * h0 * k0)],
                [side_uv(u0, m0), side_uv(u1, m1), side_uv(u1, b1 - 2), side_uv(u0, b0 - 2)], (sd, 0, 0))
        patch("deck", [world(s0, t0, -h0), world(s0, t0, h0), world(s1, t1, h1), world(s1, t1, -h1)], (0, 1, 0))
    # The forecastle's step down to the main deck; the transom.
    h = hb(FORE)
    patch("white", [world(FORE, 480, -h), world(FORE, 480, h), world(FORE, 507, h), world(FORE, 507, -h)], (0, 0, 1))
    h = hb(1536)
    tl = [(-h, 507), (h, 507), (h * 0.98, 620), (-h * 0.98, 620)]
    add([world(1536, y, x) for x, y in tl], [side_uv(1400 + 60 * (x / h + 1), y) for x, y in tl], (0, 0, 1))
    tl = [(-h * 0.98, 620), (h * 0.98, 620), (h * 0.6, 720), (-h * 0.6, 720)]
    add([world(1536, y, x) for x, y in tl], [side_uv(1400 + 60 * (x / h + 1), y) for x, y in tl], (0, 0, 1))


def block(px0, px1, ptop, pbot, h, front_px, rear_px):
    """A deck block: the elevation on its sides; a crop of it (windows and all) on its ends; the deck on top."""
    w = 2.0 * h * PPM
    for sd in (-1, 1):
        add([world(px0, ptop, sd * h), world(px1, ptop, sd * h), world(px1, pbot, sd * h), world(px0, pbot, sd * h)],
            [side_uv(px0, ptop), side_uv(px1, ptop), side_uv(px1, pbot), side_uv(px0, pbot)], (sd, 0, 0))
    for px, fp, out in ((px0, front_px, -1), (px1, rear_px, 1)):
        add([world(px, ptop, -h), world(px, ptop, h), world(px, pbot, h), world(px, pbot, -h)],
            [side_uv(fp, ptop), side_uv(fp + w, ptop), side_uv(fp + w, pbot), side_uv(fp, pbot)], (0, 0, out))
    patch("deck", [world(px0, ptop, -h), world(px0, ptop, h), world(px1, ptop, h), world(px1, ptop, -h)], (0, 1, 0))


def lip(px0, px1, py, h):
    """The deck edge's overhang: a thin white ledge round the block's top."""
    t, b = py, py + 5
    e = h + 0.35
    for sd in (-1, 1):
        patch("white", [world(px0, t, sd * e), world(px1, t, sd * e), world(px1, b, sd * e), world(px0, b, sd * e)], (sd, 0, 0))
        patch("white", [world(px0, b, sd * e), world(px1, b, sd * e), world(px1, b, sd * h), world(px0, b, sd * h)], (0, -1, 0))
        patch("deck", [world(px0, t, sd * h), world(px1, t, sd * h), world(px1, t, sd * e), world(px0, t, sd * e)], (0, 1, 0))
    for px, out in ((px0, -1), (px1, 1)):
        patch("white", [world(px, t, -e), world(px, t, e), world(px, b, e), world(px, b, -e)], (0, 0, out))


def beam(a, b, w, name, tint=None):
    """A square bar from a to b (game coordinates)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    u = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized() * w * 0.5
    v = d.cross(u).normalized() * w * 0.5
    cs = [u + v, u - v, -u - v, -u + v]
    for i in range(4):
        c0, c1 = cs[i], cs[(i + 1) % 4]
        patch(name, [a + c0, a + c1, b + c1, b + c0], (c0 + c1))
    patch(name, [b + c for c in cs], d)


def prism_y(c, rx, rz, y0, y1, name, seg, top, rx2=None, rz2=None):
    """A tapered upright prism; its sides run v 0 (top) .. 1 (foot) down the patch."""
    rx2 = rx if rx2 is None else rx2
    rz2 = rz if rz2 is None else rz2
    for i in range(seg):
        a0, a1 = 2 * math.pi * i / seg, 2 * math.pi * (i + 1) / seg
        pts = [(c[0] + rx2 * math.cos(a0), y1, c[1] + rz2 * math.sin(a0)), (c[0] + rx2 * math.cos(a1), y1, c[1] + rz2 * math.sin(a1)),
               (c[0] + rx * math.cos(a1), y0, c[1] + rz * math.sin(a1)), (c[0] + rx * math.cos(a0), y0, c[1] + rz * math.sin(a0))]
        am = (a0 + a1) * 0.5
        patch(name, pts, (math.cos(am), 0, math.sin(am)), scale=(i / seg, (i + 1) / seg, 0.0, 1.0))
    ring = [(c[0] + rx2 * math.cos(2 * math.pi * i / seg), y1, c[1] + rz2 * math.sin(2 * math.pi * i / seg)) for i in range(seg)]
    add(ring, [patch_uv(top, 0.5 + 0.4 * math.cos(2 * math.pi * i / seg), 0.02) for i in range(seg)], (0, 1, 0))


def lifeboat(x, z, y):
    L, W, H = 3.8, 1.2, 1.1
    secs = [(-L, 0.25), (-L * 0.72, 0.8), (L * 0.72, 0.8), (L, 0.25)]
    for (z0, k0), (z1, k1) in zip(secs, secs[1:]):
        for sd in (-1, 1):
            patch("orange", [(x + sd * W * k0, y + 0.5, z + z0), (x + sd * W * k1, y + 0.5, z + z1), (x + sd * W * k1 * 0.72, y, z + z1), (x + sd * W * k0 * 0.72, y, z + z0)], (sd, -0.4, 0))
            patch("orange", [(x + sd * W * k0 * 0.8, y + H, z + z0), (x + sd * W * k1 * 0.8, y + H, z + z1), (x + sd * W * k1, y + 0.5, z + z1), (x + sd * W * k0, y + 0.5, z + z0)], (sd, 0.5, 0))
        patch("orange", [(x - W * k0 * 0.8, y + H, z + z0), (x + W * k0 * 0.8, y + H, z + z0), (x + W * k1 * 0.8, y + H, z + z1), (x - W * k1 * 0.8, y + H, z + z1)], (0, 1, 0))
    for zz, out in ((-L, -1), (L, 1)):
        patch("orange", [(x - W * 0.2, y + H, z + zz), (x + W * 0.2, y + H, z + zz), (x + W * 0.2, y + 0.1, z + zz), (x - W * 0.2, y + 0.1, z + zz)], (0, 0, out))
    # The davits, a cradle under her.
    for dz in (-2.3, 2.3):
        sd = 1 if x > 0 else -1
        beam((x - sd * 1.6, y - 2.6, z + dz), (x - sd * 1.6, y + 1.9, z + dz), 0.3, "steel")
        beam((x - sd * 1.6, y + 1.9, z + dz), (x + sd * 0.4, y + 2.2, z + dz), 0.26, "steel")
        beam((x, y + 2.2, z + dz), (x, y + H, z + dz), 0.08, "steel")


def rail(a, b, n):
    a, b = Vector(a), Vector(b)
    beam(a + Vector((0, 1.1, 0)), b + Vector((0, 1.1, 0)), 0.07, "steel")
    for i in range(n + 1):
        p = a.lerp(b, i / n)
        beam(p, p + Vector((0, 1.1, 0)), 0.06, "steel")


def build():
    hull()
    # px0, px1, top, foot, half beam, front crop, rear crop: read off the painting.
    block(297, 1510, 437, 507, 6.6, 400, 1000)
    lip(297, 1510, 437, 6.6)
    block(327, 1272, 362, 437, 5.8, 380, 900)
    lip(327, 1272, 362, 5.8)
    block(360, 692, 277, 362, 4.8, 380, 600)
    lip(360, 692, 277, 4.8)
    block(692, 855, 290, 362, 4.4, 700, 700)
    # The funnel on the upper deck; the mast and radar behind the bridge.
    y = (WATER - 362) / PPM
    zf = 1095 / PPM - 37.5
    prism_y((0, zf), 1.7, 2.7, y, y + 9.0, "funnel", 8, "funnel", 1.45, 2.3)
    y2 = (WATER - 277) / PPM
    zm = 610 / PPM - 37.5
    prism_y((0, zm), 0.32, 0.32, y2, y2 + 7.5, "steel", 6, "steel", 0.14, 0.14)
    beam((-1.5, y2 + 5.2, zm), (1.5, y2 + 5.2, zm), 0.16, "steel")
    beam((-1.6, y2 + 7.5, zm), (1.6, y2 + 7.5, zm), 0.28, "steel")
    # Lifeboats on the deck, both sides.
    yb = (WATER - 437) / PPM + 3.2
    for px in (940, 1200):
        for sd in (-1, 1):
            lifeboat(sd * 5.4, px / PPM - 37.5, yb)
    # Rails: the foredeck's edge and the deck walkways.
    yf = (WATER - 480) / PPM
    z0, z1 = 60 / PPM - 37.5, FORE / PPM - 37.5
    for sd in (-1, 1):
        rail((sd * hb(60), yf, z0), (sd * hb(FORE), yf, z1), 6)
        for (py, h, a, b, n) in ((437, 6.8, 300, 1505, 18), (362, 6.0, 330, 1268, 14)):
            yy = (WATER - py) / PPM
            rail((sd * h, yy, a / PPM - 37.5), (sd * h, yy, b / PPM - 37.5), n)


def export(path, atlas):
    me = bpy.data.meshes.new("EvacShip_0")
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    for pts, uvs in faces:
        vs = [bm.verts.new((p.x, -p.z, p.y)) for p in pts]
        try:
            f = bm.faces.new(vs)
        except ValueError:
            continue
        f.smooth = False
        for lp, uv in zip(f.loops, uvs):
            lp[uvl].uv = (uv[0], 1.0 - uv[1])
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("EvacShip_0", me)
    bpy.context.collection.objects.link(ob)
    mat = bpy.data.materials.new("ferry")
    mat.use_nodes = True
    nt = mat.node_tree
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = bpy.data.images.load(atlas)
    tn.image.name = "Image_0"
    bsdf = nt.nodes["Principled BSDF"]
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    me.materials.append(mat)
    me.update()
    print("FERRY tris", sum(len(p.vertices) - 2 for p in me.polygons))
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=90, export_apply=True)


if not IN_BLENDER:
    print("atlas", make_atlas())
    sys.exit(0)
out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
build()
export(out, os.path.join(SRC, "ferry_atlas.png"))
