"""The FROG SQUAD family house (2026-10-20): the late-1990s Japanese two-storey house whose living room
the Sigmoid bursts into in the Frog Squad episode-1 cutscene. Look authority: the episode stills
assets/cutscenes/frog_squad_ep1/s01_livingroom.png (the room, the TV, the kids on their cushions), s02_mother,
s05_kenta, s09_points (more of the same room, the fusuma, the calendar, the photo).

  blender -b --factory-startup --python tools/blender/fs_house.py -- [--render PNG] [--round2 PNG]

Writes docs/art/frog_squad_ep1/blender/fs_house.blend and assets/cutscenes/house/fs_house.glb; with --render,
a review sheet (the interior from behind the cushions at the TV, the interior at the breakable wall, the
exterior from the street, the breakable wall's chunks exploded inward) to that path; with --round2, the gash
sheet (the intact street view, the same with the wall + gash chunks gone, a close 3/4 of the open gash, and the
look-up from the living-room floor out through it at a render-only 18 m stand-in figure 20 m out in the street).

Frame: metres, +Z up, built facing Blender +Y (the street side), which the glTF exporter's +Y-up
conversion turns into Godot -Z (the game's forward). Godot (x, y, z) = Blender (x, z, -y). The origin is on
the ground at the house's footprint centre. Footprint X -5..5, Y -4..4 (10 x 8 m); the ridge at 8.5 m.

Layout (Blender coordinates):
  ground floor level FL = 0.45 (raised timber floor over a concrete foundation), tatami top TT = 0.505,
  the living-room ceiling at 2.85.
  LIVING ROOM (the front-right of the ground floor): X -0.85..4.88, Y -0.895..3.88: a 15-mat kyoma room
  (1.91 x 0.955 mats). Seen from the cushions facing the TV you look along -X:
    far wall (X = -0.85): the CRT on its cabinet in the left corner, a post, the tansu, the fusuma pair
      ("fusuma_l"/"fusuma_r") closing the doorway to the kitchen corridor behind (X -3.3..-0.97);
    left wall (Y = -0.895): four shoji (warm window light: their paper is emissive);
    RIGHT wall (Y = 3.88..4.0): the BREAKABLE WALL - the house's street wall, plain plaster inside and
      cream plaster outside, built as Voronoi chunks "wall_chunk_00".. (each a prism through the wall: an
      interior plaster skin, an earth core with the timber studs where they pass, the exterior skin; the
      skirting is part of the chunks). The chunks share edges exactly, so the intact wall is seamless.
      The game flings them inward = Blender -Y = Godot +Z.
    behind you (X = 4.88): plain plaster, a post.
  EXTERIOR: cream plaster, dark timber trim, grey kawara roofs: a lean-to eave over the ground floor (deep
  over the front and right where the upper floor is set back, a narrow pent on the left and back) and a hip
  roof over the upper floor (X -5..3, Y -4..2).

Nodes (glTF; every object's origin is its pivot):
  fs_house (root empty)
    room (empty): room_tatami, room_walls (walls, posts, beams, skirting), room_ceiling, shoji_1..4,
      fusuma_l, fusuma_r (origins at their centres: slide along Blender Y = Godot -Z), tansu, wall_deco
      (calendar, framed photos), tv_cabinet (with the VCR and tapes)
    tv (origin at the bottom centre of the set) > tv_screen (flat quad in front of the curved glass, material
      "tv_screen", UVs 0..1 upright as seen from the room)
    chabudai > tea_cup_1, tea_cup_2, mikan_bowl, newspaper, remote
    cushion_1 (blue), cushion_2 (red): origins on the tatami at their centres (a seated child at +0.09 up)
    lamp: origin at the ceiling hook (swing it about there); cord + shade (material "lamp_shade", emissive)
    kitchen: the dim corridor kitchen behind the fusuma
    breakable_wall (empty at the origin) > wall_chunk_00 .. wall_chunk_NN (origins at their own centres)
    breakable_roof (empty at the origin) > gash_chunk_00 .. gash_chunk_19 (origins at their own centres): THE GASH,
      the front of the house above the living room (X -0.85..4.88, Y 1.38 out to the lean-to's eave at 4.7):
      00-02 the ceiling's front strip (boards, battens, front cornice, a beam above), 03-04 the street wall's head
      over the breakable wall, 05-06 the upper floor's slab, 07-12 the upper front wall (Voronoi; its two windows
      and trim ride on them), 13-19 the lean-to over it (tiles on rafters, flashing, the hip). With them gone the
      opening is finished: room/gash_edges (closing faces, cut wall + roof edges, splintered board/joist/rafter
      ends, all hidden inside the intact chunks) and room/upper_room (the upper-floor room behind).
    exterior (empty): exterior_walls, exterior_trim, exterior_roof, exterior_windows (the shell: hide it or
      switch its shadows off for interior shots, it closes the room in)

Materials: flat vertex colour, or a tiny procedural texture (tatami weave, plaster, wood grain, kawara,
shoji, fusuma bamboo painting, the decal atlas, windows, kitchen tile) multiplied by the vertex colour.
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def _arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


BLEND = os.path.join(ROOT, "docs", "art", "frog_squad_ep1", "blender", "fs_house.blend")
GLB = os.path.join(ROOT, "assets", "cutscenes", "house", "fs_house.glb")
RENDER = _arg("--render")
RENDER = os.path.abspath(RENDER) if RENDER else None
ROUND2 = _arg("--round2")
ROUND2 = os.path.abspath(ROUND2) if ROUND2 else None


def V(x, y, z):
    return Vector((x, y, z))


def lin(c):
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


# --- Dimensions --------------------------------------------------------------------------------------------
FL = 0.45            # ground-floor level (top of the foundation / underside of the tatami)
TT = 0.505           # tatami top
CEIL = 2.85          # living-room ceiling
KAMOI = 2.25         # door-head rail bottom (top of shoji / fusuma)
X0, X1 = -0.85, 4.88   # living room interior
Y0, Y1 = -0.895, 3.88
YO = 4.0             # the street wall's outside face
WALL_T = 0.12
MAT_L, MAT_W = 1.91, 0.955
HX0, HX1, HY0, HY1 = -5.0, 5.0, -4.0, 4.0     # house footprint
UX0, UX1, UY0, UY1 = -5.0, 3.0, -4.0, 2.0     # upper floor footprint
GF_TOP = 3.26        # ground-floor street/right wall top (under the lean-to)
LR_IN = 4.0          # lean-to height where it meets the upper walls
LR_K = 0.33          # lean-to slope
LR_O = 0.7           # lean-to overhang
UP_TOP = 6.36        # upper wall top (under the hip roof)
RIDGE = 8.5
HIP_O = 0.6
# the GASH (breakable_roof): the front of the house above the living room
GY0 = Y1 - 2.5       # its back edge (Blender Y); it runs out to the lean-to's eave
UPF = 3.35           # upper floor level
UCEIL = 5.9          # upper room ceiling = top of the gash in the upper front wall
UWX1 = UX1 - 0.12    # the upper front wall's gash ends at the corner board
CBT = 0.03           # ceiling board thickness

# --- Palette (sRGB) ----------------------------------------------------------------------------------------
C = {
    "white": (1, 1, 1),
    "plaster_in": (0.88, 0.78, 0.58),
    "plaster_ext": (0.90, 0.86, 0.74),
    "plaster_kit": (0.72, 0.68, 0.58),
    "plaster_up": (0.84, 0.80, 0.70),
    "mud": (0.50, 0.40, 0.28),
    "stud": (0.66, 0.50, 0.31),
    "wood_dark": (0.33, 0.21, 0.12),
    "wood_post": (0.40, 0.26, 0.15),
    "wood_ceil": (0.58, 0.40, 0.24),
    "wood_table": (0.38, 0.21, 0.12),
    "wood_cab": (0.45, 0.29, 0.16),
    "wood_light": (0.70, 0.55, 0.36),
    "wood_ext": (0.27, 0.19, 0.13),
    "heri": (0.10, 0.14, 0.13),
    "floor_gap": (0.20, 0.17, 0.10),
    "roof": (0.30, 0.32, 0.37),
    "roof_ridge": (0.22, 0.23, 0.27),
    "soffit": (0.36, 0.27, 0.19),
    "concrete": (0.56, 0.56, 0.54),
    "alum": (0.66, 0.66, 0.64),
    "alum_dark": (0.32, 0.30, 0.28),
    "metal_dark": (0.22, 0.22, 0.23),
    "tv_body": (0.24, 0.24, 0.26),
    "tv_bezel": (0.15, 0.15, 0.16),
    "tv_glass": (0.10, 0.13, 0.14),
    "black": (0.06, 0.06, 0.06),
    "vcr": (0.20, 0.20, 0.21),
    "cush_blue": (0.18, 0.25, 0.50),
    "cush_blue_d": (0.12, 0.16, 0.34),
    "cush_red": (0.58, 0.24, 0.30),
    "cush_red_d": (0.40, 0.15, 0.20),
    "cup": (0.92, 0.92, 0.88),
    "cup_blue": (0.30, 0.40, 0.62),
    "tea": (0.55, 0.50, 0.20),
    "mikan": (0.95, 0.50, 0.08),
    "leaf": (0.25, 0.45, 0.15),
    "paper": (0.86, 0.85, 0.80),
    "file_blue": (0.25, 0.42, 0.62),
    "basket": (0.55, 0.38, 0.20),
    "fusuma_back": (0.85, 0.80, 0.68),
    "fusuma_edge": (0.12, 0.08, 0.06),
    "kit_cab": (0.80, 0.73, 0.60),
    "kit_counter": (0.72, 0.73, 0.75),
    "kit_floor": (0.55, 0.40, 0.25),
    "kit_tile": (0.86, 0.86, 0.82),
    "fridge": (0.86, 0.86, 0.84),
    "lamp_wood": (0.45, 0.30, 0.16),
    "cord": (0.15, 0.13, 0.12),
    "aircon": (0.88, 0.88, 0.86),
}
BATTENS = [Y0 + 0.45 * k for k in range(1, 20) if Y0 + 0.45 * k < Y1 - 0.2]
CEIL_UV = (lambda p, n: (p.y / 0.32, p.x / 1.9))
LINC = {k: lin(v) + (1.0,) for k, v in C.items()}


def col(name, mul=1.0):
    c = LINC[name]
    return (c[0] * mul, c[1] * mul, c[2] * mul, 1.0)


# --- Procedural textures (numpy, tileable, sRGB, built top-down) --------------------------------------------
RNG = np.random.default_rng(1998)


def blur(a, r):
    for ax in (0, 1):
        acc = np.zeros_like(a)
        for k in range(-r, r + 1):
            acc += np.roll(a, k, ax)
        a = acc / (2 * r + 1)
    return a


def tnoise(h, w, r, passes=2):
    a = RNG.random((h, w))
    for _ in range(passes):
        a = blur(a, r)
    a -= a.min()
    return a / max(1e-6, a.max())


IMAGES = {}


def mkimg(name, rgb):
    h, w = rgb.shape[:2]
    a = np.ones((h, w, 4), dtype=np.float32)
    a[..., :3] = np.clip(rgb[..., :3], 0, 1)
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.pixels.foreach_set(np.flipud(a).ravel())
    img.file_format = 'PNG'
    img.pack()
    IMAGES[name] = img
    return img


def seg_mask(h, w, p0, p1, rad):
    """antialiased mask of a thick segment (pixel coords x, y top-down)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    p0 = np.array(p0, np.float32)
    p1 = np.array(p1, np.float32)
    d = p1 - p0
    L2 = max(1e-6, float(d @ d))
    t = np.clip(((xx - p0[0]) * d[0] + (yy - p0[1]) * d[1]) / L2, 0, 1)
    dx = xx - (p0[0] + t * d[0])
    dy = yy - (p0[1] + t * d[1])
    dist = np.sqrt(dx * dx + dy * dy)
    return np.clip(rad + 0.5 - dist, 0, 1)


def make_textures():
    # plaster: luminance detail (the vertex colour carries the hue)
    n = 0.90 + 0.07 * tnoise(128, 128, 6) + 0.03 * tnoise(128, 128, 1, 1)
    mkimg("tx_plaster", np.repeat(n[..., None], 3, 2))
    # wood grain along v (rows), a plank seam on the u = 0 column
    h, w = 256, 64
    warp = tnoise(h, w, 10)
    xx = np.mgrid[0:h, 0:w][1].astype(np.float32)
    g = 0.84 + 0.08 * np.sin(2 * np.pi * (xx / w * 5 + 0.8 * warp))
    fine = RNG.random((h, w))
    fine = blur(fine[:, :], 0)
    fine = sum(np.roll(fine, k, 0) for k in range(-6, 7)) / 13.0
    g = g + 0.10 * (fine - 0.5)
    g[:, 0:2] *= 0.55
    mkimg("tx_wood", np.repeat(g[..., None], 3, 2))
    # tatami: 64 across x 128 along the mat; columns 0..5 = the heri (border cloth)
    h, w = 128, 64
    base = np.array(C["white"], np.float32)
    t = np.zeros((h, w, 3), np.float32)
    mat = np.array((0.80, 0.70, 0.42), np.float32)
    yy, xx = np.mgrid[0:h, 0:w]
    lum = 0.93 + 0.07 * tnoise(h, w, 3)
    lum = lum * np.where(yy % 3 == 0, 0.86, 1.0)          # the weave rows across the mat
    lum = lum * np.where(xx % 8 == 0, 0.95, 1.0)          # faint warp threads
    t[:] = mat * lum[..., None]
    heri = np.array(C["heri"], np.float32)
    t[:, :6] = heri * (0.9 + 0.2 * ((yy[:, :6] // 4) % 2))[..., None]
    mkimg("tx_tatami", t * base)
    # kawara roof tiles: 4 x 4 tiles per texture
    h, w = 128, 128
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    row = (yy % 32) / 32.0
    lum = 0.60 + 0.28 * row                    # each course darker at its top, under the course above
    lum *= 0.80 + 0.20 * (0.5 + 0.5 * np.sin(2 * np.pi * xx / 32.0))
    lum[(yy % 32) < 2] *= 0.6
    lum *= 0.94 + 0.06 * tnoise(h, w, 2)
    mkimg("tx_roof", np.repeat(lum[..., None], 3, 2))
    # shoji paper (the panel above its koshi): lattice + paper; and the emission (paper only)
    h, w = 256, 128
    yy, xx = np.mgrid[0:h, 0:w]
    bars = np.zeros((h, w), bool)
    for x in (42, 85):
        bars |= abs(xx - x) <= 2
    for k in range(1, 6):
        bars |= abs(yy - k * h / 6.0) <= 2
    paper = np.array((0.96, 0.82, 0.58), np.float32) * (0.95 + 0.05 * tnoise(h, w, 4))[..., None]
    rgb = np.where(bars[..., None], np.array((0.42, 0.28, 0.15), np.float32), paper)
    mkimg("tx_shoji", rgb)
    glow = np.array((1.0, 0.70, 0.36), np.float32) * (0.85 + 0.15 * (yy / h))[..., None]
    rgbe = np.where(bars[..., None], np.array((0.03, 0.02, 0.01), np.float32), glow)
    mkimg("tx_shoji_emit", rgbe)
    # fusuma pair (both panels, 0..0.5 left, 0.5..1 right): cream paper + an ink-wash bamboo painting
    h, w = 256, 256
    paper = np.array((0.90, 0.84, 0.68), np.float32) * (0.95 + 0.05 * tnoise(h, w, 3))[..., None]
    ink = np.zeros((h, w), np.float32)
    rnd = random.Random(5)
    for sx in (150, 172, 205, 228):
        top = rnd.uniform(120, 160)
        ink = np.maximum(ink, seg_mask(h, w, (sx, 256), (sx + rnd.uniform(-6, 6), top), 1.2))
        for k in range(5):
            ly = rnd.uniform(top, 240)
            ang = rnd.uniform(-2.6, -0.5) if rnd.random() < 0.5 else rnd.uniform(0.5, 2.6)
            L = rnd.uniform(12, 20)
            ink = np.maximum(ink, seg_mask(h, w, (sx, ly), (sx + math.cos(ang) * L * 1.3, ly - abs(math.sin(ang)) * L * 0.6), 1.6) * 0.9)
    for sx in (40, 70):
        ink = np.maximum(ink, seg_mask(h, w, (sx, 256), (sx + 3, 205), 1.0) * 0.6)
    green = np.array((0.52, 0.60, 0.44), np.float32)
    rgb = paper * (1 - 0.75 * ink[..., None]) + green * 0.75 * ink[..., None]
    mkimg("tx_fusuma", rgb)
    # decal atlas 256 x 256 (pixel rects top-down): calendar, photo, newspaper, VCR front, spines
    a = np.zeros((256, 256, 3), np.float32) + 0.5
    # calendar x 0..96, y 0..160
    a[0:160, 0:96] = (0.95, 0.94, 0.90)
    a[6:66, 6:90] = (0.45, 0.62, 0.78)                 # sky
    yy, xx = np.mgrid[0:60, 0:84]
    hills = 40 - 14 * np.sin(xx / 14.0) - 6 * np.sin(xx / 5.0)
    a[6:66, 6:90][yy > hills] = (0.33, 0.50, 0.28)
    for r in range(5):
        for c in range(7):
            y0, x0 = 80 + r * 15, 8 + c * 12
            a[y0:y0 + 3, x0:x0 + 5] = (0.25, 0.25, 0.25) if c else (0.75, 0.2, 0.2)
    a[70:74, 30:66] = (0.2, 0.2, 0.2)
    # photo x 100..196, y 0..72: two smiling figures
    a[0:72, 100:196] = (0.62, 0.70, 0.62)
    for cx, sh in ((128, (0.30, 0.35, 0.55)), (166, (0.85, 0.70, 0.50))):
        yy, xx = np.mgrid[0:72, 0:96]
        head = (xx + 100 - cx) ** 2 + (yy - 28) ** 2 < 100
        body = (abs(xx + 100 - cx) < 14) & (yy > 40)
        a[0:72, 100:196][body] = sh
        a[0:72, 100:196][head] = (0.93, 0.78, 0.64)
        hair = ((xx + 100 - cx) ** 2 + (yy - 24) ** 2 < 110) & (yy < 24)
        a[0:72, 100:196][hair] = (0.10, 0.08, 0.07)
    # newspaper x 100..228, y 80..160
    a[80:160, 100:228] = (0.85, 0.84, 0.79)
    a[84:96, 104:224] = (0.15, 0.15, 0.15)
    for r in range(100, 158, 4):
        for c0 in (104, 146, 188):
            a[r:r + 2, c0:c0 + 36] = (0.45, 0.45, 0.44)
    a[100:128, 146:180] = (0.55, 0.55, 0.55)
    # VCR front x 0..128, y 170..200
    a[170:200, 0:128] = (0.16, 0.16, 0.17)
    a[178:184, 8:70] = (0.05, 0.05, 0.05)              # the cassette slot
    a[178:186, 84:112] = (0.10, 0.30, 0.18)            # the clock
    a[180:184, 88:108] = (0.30, 0.90, 0.45)
    for k in range(5):
        a[190:194, 10 + k * 12:18 + k * 12] = (0.45, 0.45, 0.46)
    # spines x 130..256, y 170..256
    cols = [(0.70, 0.20, 0.18), (0.20, 0.35, 0.60), (0.85, 0.75, 0.30), (0.25, 0.50, 0.35), (0.90, 0.88, 0.80),
            (0.15, 0.15, 0.17), (0.55, 0.30, 0.55), (0.80, 0.45, 0.20)]
    x = 130
    k = 0
    while x < 256:
        wd = 6 + (k * 7) % 9
        a[170:256, x:min(256, x + wd)] = cols[k % len(cols)]
        a[180:184, x + 1:min(256, x + wd - 1)] = (0.95, 0.95, 0.9)
        x += wd + 1
        k += 1
    mkimg("tx_decal", a)
    # window glass 64 x 128 (two sashes), and a lit, curtained one
    h, w = 128, 64
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    g = np.zeros((h, w, 3), np.float32)
    top = np.array((0.36, 0.42, 0.50), np.float32)
    bot = np.array((0.14, 0.16, 0.20), np.float32)
    f = (yy / h)[..., None]
    g[:] = top * (1 - f) + bot * f
    streak = np.clip(1 - abs((xx + yy * 0.5) % 64 - 20) / 6.0, 0, 1)
    g += 0.12 * streak[..., None]
    g[:, 30:34] = (0.62, 0.62, 0.60)
    mkimg("tx_window", g)
    lit = np.array((1.0, 0.80, 0.50), np.float32) * (0.75 + 0.25 * np.sin(xx / 3.0) ** 2)[..., None]
    lit[:, 30:34] = (0.35, 0.33, 0.30)
    mkimg("tx_window_lit", lit)
    # kitchen tile
    t = np.ones((64, 64), np.float32) * 0.95
    t[(np.arange(64) % 16) < 1, :] = 0.62
    t[:, (np.arange(64) % 16) < 1] = 0.62
    mkimg("tx_tile", np.repeat(t[..., None], 3, 2))


# --- Materials ---------------------------------------------------------------------------------------------
MATS = {}


def make_mat(name, tex=None, vcol=True, emit=None, emit_tex=None, emit_strength=1.0, rough=0.85, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    src = None
    if tex:
        it = nt.nodes.new("ShaderNodeTexImage")
        it.image = IMAGES[tex]
        it.interpolation = 'Linear'
        src = it.outputs["Color"]
    if vcol:
        ca = nt.nodes.new("ShaderNodeVertexColor")
        ca.layer_name = "Col"
        if src is not None:
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = 'RGBA'
            mx.blend_type = 'MULTIPLY'
            mx.inputs["Factor"].default_value = 1.0
            nt.links.new(src, mx.inputs[6])
            nt.links.new(ca.outputs["Color"], mx.inputs[7])
            src = mx.outputs[2]
        else:
            src = ca.outputs["Color"]
    if src is not None:
        nt.links.new(src, bs.inputs["Base Color"])
    if emit_tex:
        et = nt.nodes.new("ShaderNodeTexImage")
        et.image = IMAGES[emit_tex]
        nt.links.new(et.outputs["Color"], bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value = emit_strength
    elif emit:
        bs.inputs["Emission Color"].default_value = lin(emit) + (1.0,)
        bs.inputs["Emission Strength"].default_value = emit_strength
        if not vcol and not tex:
            bs.inputs["Base Color"].default_value = lin(emit) + (1.0,)
    MATS[name] = m
    return m


def make_materials():
    make_mat("fs_flat")
    make_mat("fs_plaster", "tx_plaster", rough=0.95)
    make_mat("fs_wood", "tx_wood", rough=0.7)
    make_mat("fs_tatami", "tx_tatami", rough=0.9)
    make_mat("fs_roof", "tx_roof", rough=0.9)
    make_mat("fs_shoji", "tx_shoji", vcol=False, emit_tex="tx_shoji_emit", emit_strength=1.0, rough=0.9)
    make_mat("fs_fusuma", "tx_fusuma", rough=0.9)
    make_mat("fs_decal", "tx_decal", vcol=False, rough=0.6)
    make_mat("fs_glass", rough=0.15)
    make_mat("fs_window", "tx_window", vcol=False, rough=0.2)
    make_mat("fs_window_lit", "tx_window_lit", vcol=False, emit_tex="tx_window_lit", emit_strength=1.0)
    make_mat("fs_tile", "tx_tile", rough=0.4)
    make_mat("lamp_shade", vcol=False, emit=(1.0, 0.82, 0.55), emit_strength=1.0, rough=0.6)
    m = make_mat("tv_screen", vcol=False, emit=(0.10, 0.13, 0.16), emit_strength=1.0, rough=0.2)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((0.08, 0.10, 0.12)) + (1.0,)


# --- Mesh builder ------------------------------------------------------------------------------------------
def newell(pts):
    n = Vector((0, 0, 0))
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    return n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))


def uv_planar(s=1.0, su=None, sv=None):
    su = su or s
    sv = sv or s

    def f(p, n):
        ax = max(range(3), key=lambda i: abs(n[i]))
        if ax == 2:
            return (p.x / su, p.y / sv)
        if ax == 0:
            return (p.y / su, p.z / sv)
        return (p.x / su, p.z / sv)
    return f


def uv_grain(axis, su=0.4, sv=1.6):
    """wood: the grain (texture v) along world axis `axis` wherever the face contains it."""
    def f(p, n):
        ax = max(range(3), key=lambda i: abs(n[i]))
        if ax == axis:
            o = [i for i in range(3) if i != ax]
            return (p[o[0]] / su, p[o[1]] / su)
        other = [i for i in range(3) if i not in (ax, axis)][0]
        return (p[other] / su, p[axis] / sv)
    return f


class MB:
    def __init__(self):
        self.verts = []
        self.faces = []     # (idx tuple, mat, [colors], [uvs], smooth)

    def add(self, verts, faces, mat, color=(1, 1, 1, 1), uv=None, smooth=False, outward_from=None, hint=None,
            colf=None):
        base = len(self.verts)
        self.verts.extend(Vector(v) for v in verts)
        for fc in faces:
            pts = [self.verts[base + i] for i in fc]
            n = newell(pts)
            ctr = sum(pts, Vector()) / len(pts)
            want = None
            if hint is not None:
                want = Vector(hint)
            elif outward_from is not None:
                want = ctr - Vector(outward_from)
            if want is not None and n.dot(want) < 0:
                fc = tuple(reversed(fc))
                n = -n
            pts = [self.verts[base + i] for i in fc]
            cols = [colf(p, n) if colf else color for p in pts]
            uvs = [uv(p, n) for p in pts] if callable(uv) else (
                [uv[i] for i in fc] if uv is not None else [(0.0, 0.0)] * len(fc))
            self.faces.append((tuple(base + i for i in fc), mat, cols, uvs, smooth))

    def quad(self, pts, mat, color, hint, uv=None):
        self.add(pts, [tuple(range(len(pts)))], mat, color, uv or uv_planar(), hint=hint)

    def box(self, lo, hi, mat, color, uv=None, M=None):
        lo, hi = Vector(lo), Vector(hi)
        vs = [V(x, y, z) for z in (lo.z, hi.z) for y in (lo.y, hi.y) for x in (lo.x, hi.x)]
        ctr = (lo + hi) / 2
        if M is not None:
            vs = [M @ v for v in vs]
            ctr = M @ ctr
        fs = [(0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)]
        self.add(vs, fs, mat, color, uv or uv_planar(), outward_from=ctr)

    def beam(self, a, b, w, h, mat, color, up=(0, 0, 1), uv=None):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        side = d.cross(Vector(up))
        if side.length < 1e-6:
            side = d.cross(Vector((1, 0, 0)))
        side.normalize()
        upv = side.cross(d).normalized()
        vs = []
        for p in (a, b):
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                vs.append(p + side * sx * w / 2 + upv * sz * h / 2)
        fs = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add(vs, fs, mat, color, uv or uv_planar(), outward_from=(a + b) / 2)

    def revolve(self, prof, segs, c, mat, color, sign=1, smooth=True, cap_top=False, cap_bot=False, phase=0.0,
                uv=None):
        """prof: [(r, z)], c: centre (x, y, base z). sign +1: faces point away from the axis."""
        c = Vector(c)
        n = len(prof)
        vs = []
        for i in range(segs):
            a = 2 * math.pi * i / segs + phase
            for r, z in prof:
                vs.append(V(c.x + r * math.cos(a), c.y + r * math.sin(a), c.z + z))
        base = len(self.verts)
        fs = []
        hints = []
        for i in range(segs):
            j = (i + 1) % segs
            for k in range(n - 1):
                fs.append((i * n + k, j * n + k, j * n + k + 1, i * n + k + 1))
        self.verts.extend(vs)
        for fc in fs:
            pts = [self.verts[base + q] for q in fc]
            ctr = sum(pts, Vector()) / 4
            radial = V(ctr.x - c.x, ctr.y - c.y, 0) * sign
            nrm = newell(pts)
            if nrm.dot(radial) < 0 and radial.length > 1e-9:
                fc = tuple(reversed(fc))
                nrm = -nrm
            pts = [self.verts[base + q] for q in fc]
            uvs = [uv(p, nrm) for p in pts] if uv else [(0.0, 0.0)] * 4
            self.faces.append((tuple(base + q for q in fc), mat, [color] * 4, uvs, smooth))
        if cap_top:
            ring = [base + i * n + (n - 1) for i in range(segs)]
            self._cap(ring, mat, color, V(0, 0, 1), uv)
        if cap_bot:
            ring = [base + i * n for i in range(segs)]
            self._cap(ring, mat, color, V(0, 0, -1), uv)

    def _cap(self, ring, mat, color, hint, uv):
        pts = [self.verts[i] for i in ring]
        n = newell(pts)
        if n.dot(hint) < 0:
            ring = list(reversed(ring))
            n = -n
        pts = [self.verts[i] for i in ring]
        uvs = [uv(p, n) for p in pts] if uv else [(0.0, 0.0)] * len(ring)
        self.faces.append((tuple(ring), mat, [color] * len(ring), uvs, False))

    def prism(self, poly, z0, z1, mat, color, uv=None, top=True, bottom=True, sidecol=None):
        """vertical prism over an XY polygon."""
        n = len(poly)
        vs = [V(x, y, z0) for x, y in poly] + [V(x, y, z1) for x, y in poly]
        cx = sum(p[0] for p in poly) / n
        cy = sum(p[1] for p in poly) / n
        fs = []
        if bottom:
            self.add(vs, [tuple(range(n))], mat, color, uv or uv_planar(), hint=(0, 0, -1))
        if top:
            self.add(vs, [tuple(range(n, 2 * n))], mat, color, uv or uv_planar(), hint=(0, 0, 1))
        for i in range(n):
            j = (i + 1) % n
            fs.append((i, j, n + j, n + i))
        self.add(vs, fs, mat, sidecol or color, uv or uv_planar(), outward_from=V(cx, cy, (z0 + z1) / 2))

    def wall(self, origin, U, Vv, w, h, holes, mat, color, hint, uv=None):
        """a wall rectangle origin + U*u + V*v (u in 0..w, v in 0..h) minus rectangular holes
        [(u0, u1, v0, v1)], as a grid of quads."""
        O, U, Vv = Vector(origin), Vector(U), Vector(Vv)
        us = sorted(set([0.0, w] + [x for hh in holes for x in hh[:2] if 0 < x < w]))
        vs = sorted(set([0.0, h] + [x for hh in holes for x in hh[2:] if 0 < x < h]))
        for i in range(len(us) - 1):
            for j in range(len(vs) - 1):
                cu, cv = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
                if any(hh[0] < cu < hh[1] and hh[2] < cv < hh[3] for hh in holes):
                    continue
                p = [O + U * us[i] + Vv * vs[j], O + U * us[i + 1] + Vv * vs[j],
                     O + U * us[i + 1] + Vv * vs[j + 1], O + U * us[i] + Vv * vs[j + 1]]
                self.quad(p, mat, color, hint, uv)

    def tri_count(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def build(self, name, origin=(0, 0, 0), parent=None):
        origin = Vector(origin)
        # compact: keep only used vertices
        used = sorted(set(i for f in self.faces for i in f[0]))
        remap = {o: k for k, o in enumerate(used)}
        verts = [tuple(self.verts[i] - origin) for i in used]
        faces = [tuple(remap[i] for i in f[0]) for f in self.faces]
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        mats = []
        for f in self.faces:
            if f[1] not in mats:
                mats.append(f[1])
        for m in mats:
            me.materials.append(MATS[m])
        me.polygons.foreach_set("material_index", [mats.index(f[1]) for f in self.faces])
        me.polygons.foreach_set("use_smooth", [bool(f[4]) for f in self.faces])
        uvl = me.uv_layers.new(name="UVMap")
        uvs = [c for f in self.faces for uv in f[3] for c in uv]
        uvl.data.foreach_set("uv", uvs)
        ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
        cols = [c for f in self.faces for cc in f[2] for c in cc]
        ca.data.foreach_set("color", cols)
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = origin
        if parent is not None:
            set_parent(ob, parent)
        return ob


def empty(name, loc=(0, 0, 0), parent=None):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.3
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    if parent is not None:
        set_parent(e, parent)
    return e


def world_loc(o):
    """world position from the location chain (nothing in the house is rotated at rest)."""
    p = Vector(o.location)
    while o.parent is not None:
        o = o.parent
        p += Vector(o.location)
    return p


def set_parent(child, parent):
    """child (given in world coordinates, unparented) under parent, its world position kept."""
    w = Vector(child.location)
    child.parent = parent
    child.matrix_parent_inverse = Matrix()
    child.location = w - world_loc(parent)


# --- Tatami layout: dominoes on the 6 x 5 half-mat grid, no four corners meeting --------------------------
def tatami_tiling(W=6, H=5):
    grid = [[-1] * W for _ in range(H)]
    mats = []

    def bad_corner():
        for j in range(1, H):
            for i in range(1, W):
                a = {grid[j - 1][i - 1], grid[j - 1][i], grid[j][i - 1], grid[j][i]}
                if -1 not in a and len(a) == 4:
                    return True
        return False

    def solve():
        for j in range(H):
            for i in range(W):
                if grid[j][i] == -1:
                    for di, dj in ((1, 0), (0, 1)) if (i + j) % 2 == 0 else ((0, 1), (1, 0)):
                        i2, j2 = i + di, j + dj
                        if i2 < W and j2 < H and grid[j2][i2] == -1:
                            k = len(mats)
                            grid[j][i] = grid[j2][i2] = k
                            mats.append((i, j, di, dj))
                            if not bad_corner() and solve():
                                return True
                            grid[j][i] = grid[j2][i2] = -1
                            mats.pop()
                    return False
        return True
    assert solve(), "no tatami tiling"
    return mats


# --- The room ------------------------------------------------------------------------------------------------
def build_room(parent):
    room = empty("room", parent=parent)
    # tatami
    mb = MB()
    u = MAT_W
    ins = 0.003
    for (i, j, di, dj) in tatami_tiling():
        x0, y0 = X0 + i * u, Y0 + j * u
        x1, y1 = x0 + u * (1 + di), y0 + u * (1 + dj)
        x0, y0, x1, y1 = x0 + ins, y0 + ins, x1 - ins, y1 - ins
        along_x = di == 1
        hb = 0.03   # heri width along the long edges
        if along_x:
            strips = [(y0, y0 + hb, True), (y0 + hb, y1 - hb, False), (y1 - hb, y1, True)]
            for a, b, her in strips:
                pts = [V(x0, a, TT), V(x1, a, TT), V(x1, b, TT), V(x0, b, TT)]
                if her:
                    uvs = [(0.02, (p.x - x0) / 0.4) for p in pts]
                else:
                    uvs = [(0.1 + 0.9 * (p.y - y0 - hb) / (y1 - y0 - 2 * hb), (p.x - x0) / (x1 - x0)) for p in pts]
                mb.add(pts, [(0, 1, 2, 3)], "fs_tatami", col("white"), uv=uvs, hint=(0, 0, 1))
        else:
            strips = [(x0, x0 + hb, True), (x0 + hb, x1 - hb, False), (x1 - hb, x1, True)]
            for a, b, her in strips:
                pts = [V(a, y0, TT), V(b, y0, TT), V(b, y1, TT), V(a, y1, TT)]
                if her:
                    uvs = [(0.02, (p.y - y0) / 0.4) for p in pts]
                else:
                    uvs = [(0.1 + 0.9 * (p.x - x0 - hb) / (x1 - x0 - 2 * hb), (p.y - y0) / (y1 - y0)) for p in pts]
                mb.add(pts, [(0, 1, 2, 3)], "fs_tatami", col("white"), uv=uvs, hint=(0, 0, 1))
        # mat sides (shown in the gaps)
        for (a, b, h) in (((x0, y0), (x1, y0), (0, -1, 0)), ((x1, y0), (x1, y1), (1, 0, 0)),
                          ((x1, y1), (x0, y1), (0, 1, 0)), ((x0, y1), (x0, y0), (-1, 0, 0))):
            mb.quad([V(a[0], a[1], TT - 0.03), V(b[0], b[1], TT - 0.03), V(b[0], b[1], TT), V(a[0], a[1], TT)],
                    "fs_flat", col("mat_side") if "mat_side" in LINC else col("heri", 2.5), h)
    mb.quad([V(X0, Y0, TT - 0.02), V(X1, Y0, TT - 0.02), V(X1, Y1, TT - 0.02), V(X0, Y1, TT - 0.02)],
            "fs_flat", col("floor_gap"), (0, 0, 1))
    mb.build("room_tatami", parent=room)

    # walls, posts, beams, skirting
    mb = MB()
    pl = col("plaster_in")
    puv = uv_planar(1.6)
    H = CEIL - FL
    door = (1.55, 3.37)        # fusuma doorway (Y)
    shoji = (X0 + 0.1, 2.09)   # shoji opening (X)
    hole_top = KAMOI + 0.04 - FL
    # far wall X = X0 (room side), u along +Y
    mb.wall(V(X0, Y0, FL), V(0, 1, 0), V(0, 0, 1), Y1 - Y0, H,
            [(door[0] - Y0, door[1] - Y0, 0, hole_top)], "fs_plaster", pl, (1, 0, 0), puv)
    # left wall Y = Y0, u along +X
    mb.wall(V(X0, Y0, FL), V(1, 0, 0), V(0, 0, 1), X1 - X0, H,
            [(shoji[0] - X0, shoji[1] - X0, 0, hole_top)], "fs_plaster", pl, (0, 1, 0), puv)
    # back wall X = X1
    mb.wall(V(X1, Y0, FL), V(0, 1, 0), V(0, 0, 1), Y1 - Y0, H, [], "fs_plaster", pl, (-1, 0, 0), puv)
    # the breakable opening's reveals (seen once the chunks are gone): jambs, head, sill
    rev = col("mud")
    mb.quad([V(X0, Y1, FL), V(X0, YO, FL), V(X0, YO, CEIL), V(X0, Y1, CEIL)], "fs_plaster", rev, (1, 0, 0), puv)
    mb.quad([V(X1, Y1, FL), V(X1, YO, FL), V(X1, YO, CEIL), V(X1, Y1, CEIL)], "fs_plaster", rev, (-1, 0, 0), puv)
    mb.box((X0, Y1, FL - 0.1), (X1, YO, FL), "fs_wood", col("wood_dark"), uv_grain(0))   # sill (dodai)
    wd = col("wood_post")
    g = uv_grain(2)
    # corner posts
    for (cx, cy) in ((X0, Y0), (X0, Y1), (X1, Y0), (X1, Y1)):
        sx = 1 if cx == X0 else -1
        sy = 1 if cy == Y0 else -1
        mb.box((min(cx, cx + sx * 0.11), min(cy, cy + sy * 0.11), FL), (max(cx, cx + sx * 0.11), max(cy, cy + sy * 0.11), CEIL),
               "fs_wood", wd, g)
    # far-wall posts (through the wall, 3 cm proud of the plaster)
    for yc in (0.55, door[0] - 0.06, door[1] + 0.06):
        mb.box((X0 - WALL_T, yc - 0.06, FL), (X0 + 0.03, yc + 0.06, CEIL), "fs_wood", wd, g)
    mb.box((shoji[1], Y0 - WALL_T, FL), (shoji[1] + 0.12, Y0 + 0.03, CEIL), "fs_wood", wd, g)   # shoji-end post
    mb.box((X1 - 0.03, 1.43, FL), (X1, 1.55, CEIL), "fs_wood", wd, g)                           # back-wall post
    # kamoi (door-head rail) + nageshi band: far, left, back walls
    gx, gy = uv_grain(0), uv_grain(1)
    kc = col("wood_post")
    mb.box((X0 - WALL_T, Y0, KAMOI), (X0 + 0.03, Y1, KAMOI + 0.04), "fs_wood", kc, gy)
    mb.box((X0, Y0 - WALL_T, KAMOI), (X1, Y0 + 0.03, KAMOI + 0.04), "fs_wood", kc, gx)
    mb.box((X1 - 0.03, Y0, KAMOI), (X1, Y1, KAMOI + 0.04), "fs_wood", kc, gy)
    mb.box((X0, Y0, KAMOI + 0.04), (X0 + 0.025, Y1, KAMOI + 0.14), "fs_wood", kc, gy)
    mb.box((X0, Y0, KAMOI + 0.04), (X1, Y0 + 0.025, KAMOI + 0.14), "fs_wood", kc, gx)
    mb.box((X1 - 0.025, Y0, KAMOI + 0.04), (X1, Y1, KAMOI + 0.14), "fs_wood", kc, gy)
    # ceiling cornice (mawaribuchi) round all four walls
    cc = col("wood_dark")
    mb.box((X0, Y0, CEIL - 0.05), (X0 + 0.05, Y1, CEIL), "fs_wood", cc, gy)
    mb.box((X1 - 0.05, Y0, CEIL - 0.05), (X1, Y1, CEIL), "fs_wood", cc, gy)
    mb.box((X0, Y0, CEIL - 0.05), (X1, Y0 + 0.05, CEIL), "fs_wood", cc, gx)
    # (the front cornice along Y1 rides with the gash's ceiling chunks)
    # skirting (habaki), not on the breakable wall (its chunks carry their own)
    sk = col("wood_dark")
    for a, b in ((Y0, door[0] - 0.12), (door[1] + 0.12, Y1)):
        mb.box((X0, a, TT), (X0 + 0.012, b, TT + 0.05), "fs_wood", sk, gy)
    mb.box((shoji[1] + 0.12, Y0, TT), (X1, Y0 + 0.012, TT + 0.05), "fs_wood", sk, gx)
    mb.box((X1 - 0.012, Y0, TT), (X1, Y1, TT + 0.05), "fs_wood", sk, gy)
    # thresholds (shikii) under the fusuma and the shoji
    mb.box((X0 - WALL_T, door[0], FL), (X0, door[1], TT), "fs_wood", col("wood_light"), gy)
    mb.box((shoji[0], Y0 - WALL_T, FL), (shoji[1], Y0, TT), "fs_wood", col("wood_light"), gx)
    mb.build("room_walls", parent=room)

    # ceiling: boards + battens
    mb = MB()
    # (only the back part: the front strip Y GY0..Y1 is the gash's ceiling chunks)
    mb.quad([V(X0, Y0, CEIL), V(X1, Y0, CEIL), V(X1, GY0, CEIL), V(X0, GY0, CEIL)], "fs_wood", col("wood_ceil"),
            (0, 0, -1), CEIL_UV)
    for y in BATTENS:
        if y < GY0:
            mb.box((X0, y - 0.015, CEIL - 0.03), (X1, y + 0.015, CEIL), "fs_wood", col("wood_post"), gx)
    mb.build("room_ceiling", parent=room)

    # shoji: four panels in two tracks
    pw = (shoji[1] - shoji[0]) / 4.0
    for k in range(4):
        mb = MB()
        xa, xb = shoji[0] + k * pw, shoji[0] + (k + 1) * pw
        track = (Y0 - 0.035, Y0 - 0.005) if k % 2 == 0 else (Y0 - 0.075, Y0 - 0.045)
        ya, yb = track
        z0, z1 = TT, KAMOI
        fw = 0.03
        fr = col("wood_light")
        mb.box((xa, ya, z0), (xa + fw, yb, z1), "fs_wood", fr, g)
        mb.box((xb - fw, ya, z0), (xb, yb, z1), "fs_wood", fr, g)
        mb.box((xa, ya, z1 - fw), (xb, yb, z1), "fs_wood", fr, gx)
        mb.box((xa, ya, z0), (xb, yb, z0 + 0.04), "fs_wood", fr, gx)
        kz = z0 + 0.30
        mb.box((xa + fw, ya + 0.008, z0 + 0.04), (xb - fw, yb - 0.008, kz), "fs_wood", col("wood_cab"), gx)   # koshi
        mb.box((xa, ya, kz), (xb, yb, kz + fw), "fs_wood", fr, gx)
        yp = (ya + yb) / 2
        pts = [V(xa + fw, yp, kz + fw), V(xb - fw, yp, kz + fw), V(xb - fw, yp, z1 - fw), V(xa + fw, yp, z1 - fw)]
        mb.add(pts, [(0, 1, 2, 3)], "fs_shoji", col("white"), uv=[(0, 0), (1, 0), (1, 1), (0, 1)], hint=(0, 1, 0))
        ctr = V((xa + xb) / 2, yp, (z0 + z1) / 2)
        mb.build("shoji_%d" % (k + 1), ctr, parent=room)

    # fusuma pair, the painting spanning both
    for nm, (ya, yb), (xa, xb), (u0, u1) in (("fusuma_l", (door[0], door[0] + 0.92), (X0 - 0.07, X0 - 0.045), (0.0, 0.5)),
                                             ("fusuma_r", (door[1] - 0.92, door[1]), (X0 - 0.035, X0 - 0.01), (0.5, 1.0))):
        mb = MB()
        z0, z1 = TT, KAMOI
        mb.box((xa, ya, z0), (xb, yb, z1), "fs_flat", col("fusuma_edge"))
        # the painted front (room side, +X), just proud of the box
        fx = xb + 0.001
        f = 0.022
        pts = [V(fx, ya + f, z0 + f), V(fx, yb - f, z0 + f), V(fx, yb - f, z1 - f), V(fx, ya + f, z1 - f)]
        uvs = [(u0, 0), (u1, 0), (u1, 1), (u0, 1)]
        mb.add(pts, [(0, 1, 2, 3)], "fs_fusuma", col("white"), uv=uvs, hint=(1, 0, 0))
        bx = xa - 0.001
        mb.quad([V(bx, ya + f, z0 + f), V(bx, yb - f, z0 + f), V(bx, yb - f, z1 - f), V(bx, ya + f, z1 - f)],
                "fs_flat", col("fusuma_back"), (-1, 0, 0))
        # hikite (the round recessed pull) near the outer edge, both faces
        hy = ya + 0.09 if nm == "fusuma_l" else yb - 0.09
        for sx, x in ((1, fx + 0.002), (-1, bx - 0.002)):
            ring = [V(x, hy + 0.035 * math.cos(a), 0.505 + 0.80 + 0.035 * math.sin(a)) for a in
                    [2 * math.pi * i / 8 for i in range(8)]]
            mb.add(ring, [tuple(range(8))], "fs_flat", col("black"), hint=(sx, 0, 0))
            ring2 = [V(x + sx * 0.0005, hy + 0.022 * math.cos(a), 0.505 + 0.80 + 0.022 * math.sin(a)) for a in
                     [2 * math.pi * i / 8 for i in range(8)]]
            mb.add(ring2, [tuple(range(8))], "fs_flat", col("wood_dark"), hint=(sx, 0, 0))
        mb.build(nm, V((xa + xb) / 2, (ya + yb) / 2, (z0 + z1) / 2), parent=room)

    # wall decorations: calendar, framed photo (far wall), photo + basket on the tansu
    mb = MB()
    dx = X0 + 0.003

    def decal(x, y0_, y1_, z0, z1, px, hint=(1, 0, 0)):
        """quad on a +X-facing wall from atlas pixel rect px = (x0, y0, x1, y1) top-down."""
        a0, b0, a1, b1 = px
        pts = [V(x, y0_, z0), V(x, y1_, z0), V(x, y1_, z1), V(x, y0_, z1)]
        uvs = [(a0 / 256, 1 - b1 / 256), (a1 / 256, 1 - b1 / 256), (a1 / 256, 1 - b0 / 256), (a0 / 256, 1 - b0 / 256)]
        mb.add(pts, [(0, 1, 2, 3)], "fs_decal", col("white"), uv=uvs, hint=hint)
    decal(dx, 0.86, 1.18, 1.58, 2.11, (0, 0, 96, 160))                     # calendar
    mb.box((X0, 1.01, 2.11), (X0 + 0.01, 1.03, 2.16), "fs_flat", col("black"))  # its nail + string
    mb.box((X0, 0.08, 1.77), (X0 + 0.025, 0.36, 2.0), "fs_wood", col("wood_cab"), gy)   # photo frame
    decal(X0 + 0.0265, 0.105, 0.335, 1.795, 1.975, (100, 0, 196, 72))
    mb.build("wall_deco", parent=room)

    build_tansu(room)
    build_tv_cabinet(room)
    return room


def build_tansu(room):
    mb = MB()
    y0, y1 = 0.64, 1.40
    x0, x1 = X0 + 0.005, X0 + 0.42
    z0, z1 = TT, TT + 0.92
    wc = col("wood_cab")
    gy = uv_grain(1)
    mb.box((x0, y0, z0), (x1, y0 + 0.025, z1), "fs_wood", wc, uv_grain(2))
    mb.box((x0, y1 - 0.025, z0), (x1, y1, z1), "fs_wood", wc, uv_grain(2))
    mb.box((x0, y0, z1 - 0.025), (x1 + 0.01, y1, z1), "fs_wood", wc, gy)
    mb.box((x0, y0, z0), (x1, y1, z0 + 0.04), "fs_wood", col("wood_dark"), gy)
    mb.box((x0, y0, z0), (x0 + 0.02, y1, z1), "fs_wood", col("wood_dark", 0.8), gy)
    # three drawers below
    zz = z0 + 0.04
    for k in range(3):
        mb.box((x1 - 0.02, y0 + 0.03, zz + 0.005), (x1, y1 - 0.03, zz + 0.125), "fs_wood", col("wood_cab", 1.1), gy)
        mb.box((x1, (y0 + y1) / 2 - 0.04, zz + 0.055), (x1 + 0.015, (y0 + y1) / 2 + 0.04, zz + 0.075), "fs_flat",
               col("black"))
        zz += 0.13
    mb.box((x0, y0, zz), (x1, y1, zz + 0.02), "fs_wood", wc, gy)   # shelf
    # blue file boxes in the open niche
    for k, (a, b) in enumerate(((y0 + 0.04, y0 + 0.36), (y0 + 0.39, y1 - 0.04))):
        mb.box((x0 + 0.05, a, zz + 0.02), (x1 - 0.03, b, zz + 0.02 + 0.16), "fs_flat", col("file_blue", 0.9 + 0.1 * k))
        mb.box((x1 - 0.031, (a + b) / 2 - 0.04, zz + 0.12), (x1 - 0.025, (a + b) / 2 + 0.04, zz + 0.15), "fs_flat",
               col("paper"))
    mb.box((x0, y0, zz + 0.2), (x1, y1, zz + 0.22), "fs_wood", wc, gy)
    # on top: a small photo frame and a basket
    tz = z1
    mb.box((x0 + 0.12, y0 + 0.08, tz), (x0 + 0.15, y0 + 0.24, tz + 0.2), "fs_wood", col("wood_dark"), uv_grain(2))
    pts = [V(x0 + 0.152, y0 + 0.095, tz + 0.015), V(x0 + 0.152, y0 + 0.225, tz + 0.015),
           V(x0 + 0.152, y0 + 0.225, tz + 0.185), V(x0 + 0.152, y0 + 0.095, tz + 0.185)]
    mb.add(pts, [(0, 1, 2, 3)], "fs_decal", col("white"),
           uv=[(100 / 256, 1 - 72 / 256), (196 / 256, 1 - 72 / 256), (196 / 256, 1.0), (100 / 256, 1.0)], hint=(1, 0, 0))
    mb.box((x0 + 0.08, y0 + 0.34, tz), (x0 + 0.3, y0 + 0.6, tz + 0.09), "fs_wood", col("basket"), uv_grain(1, 0.1, 0.1))
    mb.build("tansu", V((x0 + x1) / 2, (y0 + y1) / 2, TT), parent=room)


TV = {}


def build_tv_cabinet(room):
    mb = MB()
    x0, x1 = X0 + 0.005, X0 + 0.45
    y0, y1 = -0.84, 0.40
    z0, z1 = TT, TT + 0.48
    TV["cab_top"] = z1
    wc = col("wood_cab")
    gy, gz = uv_grain(1), uv_grain(2)
    mb.box((x0, y0, z1 - 0.03), (x1 + 0.015, y1, z1), "fs_wood", wc, gy)            # top
    mb.box((x0, y0, z0), (x1, y1, z0 + 0.05), "fs_wood", col("wood_dark"), gy)       # plinth
    mb.box((x0, y0, z0), (x1, y0 + 0.025, z1), "fs_wood", wc, gz)                   # ends
    mb.box((x0, y1 - 0.025, z0), (x1, y1, z1), "fs_wood", wc, gz)
    mb.box((x0, y0, z0), (x0 + 0.015, y1, z1), "fs_wood", col("wood_dark", 0.7), gy)  # back
    ym = y0 + 0.74
    mb.box((x0, ym - 0.012, z0), (x1, ym + 0.012, z1), "fs_wood", wc, gz)            # divider
    # left: a drawer on top, the VCR shelf, tapes + books below
    mb.box((x1 - 0.02, y0 + 0.03, z1 - 0.13), (x1, y0 + 0.30, z1 - 0.035), "fs_wood", col("wood_cab", 1.1), gy)
    mb.box((x1, y0 + 0.13, z1 - 0.09), (x1 + 0.012, y0 + 0.2, z1 - 0.075), "fs_flat", col("black"))
    zs = z0 + 0.21
    mb.box((x0, y0, zs - 0.02), (x1, ym, zs), "fs_wood", wc, gy)                     # shelf
    # VCR
    vx0, vx1 = x0 + 0.06, x1 - 0.04
    mb.box((vx0, y0 + 0.08, zs), (vx1, y0 + 0.50, zs + 0.09), "fs_flat", col("vcr"))
    pts = [V(vx1 + 0.001, y0 + 0.08, zs), V(vx1 + 0.001, y0 + 0.50, zs), V(vx1 + 0.001, y0 + 0.50, zs + 0.09),
           V(vx1 + 0.001, y0 + 0.08, zs + 0.09)]
    mb.add(pts, [(0, 1, 2, 3)], "fs_decal", col("white"),
           uv=[(0, 1 - 200 / 256), (128 / 256, 1 - 200 / 256), (128 / 256, 1 - 170 / 256), (0, 1 - 170 / 256)], hint=(1, 0, 0))
    # tapes/books on the bottom shelf: one box with the spine strip
    bx1 = x1 - 0.05
    mb.box((x0 + 0.1, y0 + 0.04, z0 + 0.05), (bx1, ym - 0.05, zs - 0.035), "fs_flat", col("paper", 0.8))
    pts = [V(bx1 + 0.001, y0 + 0.04, z0 + 0.05), V(bx1 + 0.001, ym - 0.05, z0 + 0.05),
           V(bx1 + 0.001, ym - 0.05, zs - 0.035), V(bx1 + 0.001, y0 + 0.04, zs - 0.035)]
    mb.add(pts, [(0, 1, 2, 3)], "fs_decal", col("white"),
           uv=[(130 / 256, 0), (1.0, 0), (1.0, 1 - 170 / 256), (130 / 256, 1 - 170 / 256)], hint=(1, 0, 0))
    # right: a cupboard door
    mb.box((x1 - 0.02, ym + 0.015, z0 + 0.06), (x1, y1 - 0.03, z1 - 0.04), "fs_wood", col("wood_cab", 1.05), gz)
    mb.box((x1, ym + 0.05, z0 + 0.25), (x1 + 0.012, ym + 0.065, z0 + 0.32), "fs_flat", col("alum"))
    mb.build("tv_cabinet", V((x0 + x1) / 2, (y0 + y1) / 2, TT), parent=room)


def build_tv(parent):
    mb = MB()
    zb = TV["cab_top"]
    yc = -0.24                  # set centre (Y)
    fx = X0 + 0.48              # front face of the bezel
    W, Hh = 0.80, 0.64
    y0, y1 = yc - W / 2, yc + W / 2
    z0, z1 = zb, zb + Hh
    tb = col("tv_body")
    # front shell (bezel block)
    mb.box((fx - 0.12, y0, z0), (fx, y1, z1), "fs_flat", tb)
    # tapered rear (the tube housing)
    bx = X0 + 0.04
    r0 = [V(fx - 0.12, y0 + 0.02, z0 + 0.02), V(fx - 0.12, y1 - 0.02, z0 + 0.02), V(fx - 0.12, y1 - 0.02, z1 - 0.02),
          V(fx - 0.12, y0 + 0.02, z1 - 0.02)]
    r1 = [V(bx, yc - 0.20, z0 + 0.05), V(bx, yc + 0.20, z0 + 0.05), V(bx, yc + 0.20, z1 - 0.14), V(bx, yc - 0.20, z1 - 0.14)]
    vs = r0 + r1
    ctr = sum(vs, Vector()) / 8
    mb.add(vs, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)], "fs_flat", col("tv_body", 0.85),
           outward_from=ctr)
    # screen: a dark inner bezel, the bulged glass
    sy0, sy1 = yc - 0.315, yc + 0.315
    sz0, sz1 = z0 + 0.13, z1 - 0.045
    bz = col("tv_bezel")
    mb.box((fx, sy0 - 0.02, sz0 - 0.02), (fx + 0.012, sy1 + 0.02, sz0), "fs_flat", bz)
    mb.box((fx, sy0 - 0.02, sz1), (fx + 0.012, sy1 + 0.02, sz1 + 0.02), "fs_flat", bz)
    mb.box((fx, sy0 - 0.02, sz0), (fx + 0.012, sy0, sz1), "fs_flat", bz)
    mb.box((fx, sy1, sz0), (fx + 0.012, sy1 + 0.02, sz1), "fs_flat", bz)
    N, M = 6, 5
    gv = []
    for j in range(M + 1):
        for i in range(N + 1):
            u, v = i / N * 2 - 1, j / M * 2 - 1
            bulge = 0.022 * (1 - 0.6 * u * u) * (1 - 0.6 * v * v)
            gv.append(V(fx + 0.004 + bulge, sy0 + (sy1 - sy0) * i / N, sz0 + (sz1 - sz0) * j / M))
    gf = [(j * (N + 1) + i, j * (N + 1) + i + 1, (j + 1) * (N + 1) + i + 1, (j + 1) * (N + 1) + i)
          for j in range(M) for i in range(N)]
    mb.add(gv, gf, "fs_glass", col("tv_glass"), smooth=True, hint=(1, 0, 0))
    # control strip: buttons, a power lamp, speaker slots, the brand plate
    for k in range(5):
        yy = sy1 - 0.03 - k * 0.04
        mb.box((fx, yy - 0.012, z0 + 0.04), (fx + 0.01, yy + 0.012, z0 + 0.065), "fs_flat", col("tv_bezel", 1.4))
    mb.box((fx, sy0 + 0.02, z0 + 0.05), (fx + 0.006, sy0 + 0.035, z0 + 0.06), "fs_flat", col("cush_red"))
    for k in range(6):
        zz = z0 + 0.03 + k * 0.012
        mb.box((fx, yc - 0.1, zz), (fx + 0.003, yc + 0.06, zz + 0.005), "fs_flat", col("black"))
    mb.box((fx, yc - 0.05, sz0 - 0.035), (fx + 0.004, yc + 0.05, sz0 - 0.024), "fs_flat", col("alum"))
    origin = V((bx + fx) / 2, yc, z0)
    tv = mb.build("tv", origin, parent=parent)
    # tv_screen: flat quad just in front of the glass's apex, UVs 0..1 upright from the room
    sx = fx + 0.004 + 0.022 + 0.004
    m = 0.008
    mb = MB()
    pts = [V(sx, sy1 - m, sz0 + m), V(sx, sy0 + m, sz0 + m), V(sx, sy0 + m, sz1 - m), V(sx, sy1 - m, sz1 - m)]
    # seen from +X looking -X: screen-left is +Y, so u runs from +Y (u=0) to -Y (u=1)
    mb.add(pts, [(0, 1, 2, 3)], "tv_screen", col("white"), uv=[(0, 0), (1, 0), (1, 1), (0, 1)], hint=(1, 0, 0))
    scr = mb.build("tv_screen", V(sx, yc, (sz0 + sz1) / 2), parent=tv)
    TV["screen"] = V(sx, yc, (sz0 + sz1) / 2)
    TV["screen_size"] = ((sy1 - sy0) - 2 * m, (sz1 - sz0) - 2 * m)
    return tv


# --- Chabudai, cushions, lamp ---------------------------------------------------------------------------------
CHAB = V(2.3, -0.28, TT)
CUSH = {"cushion_1": (V(1.42, 0.50, TT), "cush_blue", "cush_blue_d", -14.0),
        "cushion_2": (V(1.50, 1.18, TT), "cush_red", "cush_red_d", -6.0)}


def build_chabudai(parent):
    mb = MB()
    c = CHAB
    R = 0.45
    H = 0.32
    tw = col("wood_table")
    tuv = lambda p, n: (p.x / 0.5, p.y / 0.9)
    mb.revolve([(R, H - 0.03), (R, H)], 18, c, "fs_wood", tw, smooth=False, cap_top=True, cap_bot=True, uv=tuv)
    mb.revolve([(R - 0.06, H - 0.08), (R - 0.06, H - 0.03)], 14, c, "fs_wood", col("wood_table", 0.8), smooth=False)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        px, py = c.x + (R - 0.1) * math.cos(a), c.y + (R - 0.1) * math.sin(a)
        mb.box((px - 0.025, py - 0.025, c.z), (px + 0.025, py + 0.025, c.z + H - 0.03), "fs_wood", col("wood_table", 0.9),
               uv_grain(2))
    tab = mb.build("chabudai", c, parent=parent)
    top = c.z + H
    TV["chab_top"] = top

    def cup(name, x, y):
        mb = MB()
        b = V(x, y, top)
        mb.revolve([(0.03, 0.0), (0.036, 0.075)], 10, b, "fs_flat", col("cup"), cap_bot=True)
        mb.revolve([(0.026, 0.008), (0.032, 0.075)], 10, b, "fs_flat", col("cup", 0.85), sign=-1)
        mb.revolve([(0.031, 0.05), (0.037, 0.06)], 10, b, "fs_flat", col("cup_blue"))
        ring = [V(x + 0.03 * math.cos(a), y + 0.03 * math.sin(a), top + 0.055) for a in
                [2 * math.pi * i / 10 for i in range(10)]]
        mb.add(ring, [tuple(range(10))], "fs_flat", col("tea"), hint=(0, 0, 1))
        mb.revolve([(0.055, 0.0), (0.055, 0.006)], 10, V(x, y, top), "fs_wood", col("wood_dark"), smooth=False,
                   cap_top=True)   # coaster
        return mb.build(name, V(x, y, top), parent=tab)
    cup("tea_cup_1", c.x - 0.22, c.y + 0.24)
    cup("tea_cup_2", c.x - 0.30, c.y + 0.02)
    # bowl of mikan
    mb = MB()
    bx, by = c.x - 0.12, c.y - 0.18
    b = V(bx, by, top)
    prof = [(0.05, 0.0), (0.10, 0.03), (0.135, 0.075), (0.15, 0.10)]
    mb.revolve(prof, 12, b, "fs_flat", col("cup"), cap_bot=True)
    mb.revolve([(0.04, 0.01), (0.09, 0.035), (0.125, 0.075), (0.142, 0.10)], 12, b, "fs_flat", col("cup", 0.9), sign=-1)
    mb.revolve([(0.12, 0.05), (0.14, 0.08)], 12, b, "fs_flat", col("cup_blue"))
    for k, (ox, oy, oz) in enumerate(((0, 0, 0.075), (0.06, 0.04, 0.09), (-0.06, 0.035, 0.09), (0.0, -0.065, 0.09),
                                      (0.01, 0.0, 0.14))):
        r = 0.04
        sc = V(bx + ox, by + oy, top + oz)
        prof = [(r * math.sin(t), -r * 0.85 * math.cos(t)) for t in [math.pi * i / 4 for i in range(5)]]
        prof[0] = (0.0005, prof[0][1])
        prof[-1] = (0.0005, prof[-1][1])
        mb.revolve(prof, 8, sc, "fs_flat", col("mikan", 0.92 + 0.04 * (k % 3)), phase=k * 0.4)
        mb.box((sc.x - 0.006, sc.y - 0.006, sc.z + r * 0.8), (sc.x + 0.006, sc.y + 0.006, sc.z + r * 0.85 + 0.006),
               "fs_flat", col("leaf"))
    mb.build("mikan_bowl", b, parent=tab)
    # folded newspaper (near side) and the remote
    mb = MB()
    nx, ny = c.x + 0.18, c.y - 0.14
    Mr = Matrix.Translation(V(nx, ny, top)) @ Matrix.Rotation(math.radians(20), 4, 'Z')
    mb.box((-0.13, -0.19, 0), (0.13, 0.19, 0.018), "fs_flat", col("paper"), M=Mr)
    pts = [Mr @ V(-0.125, -0.185, 0.0185), Mr @ V(0.125, -0.185, 0.0185), Mr @ V(0.125, 0.185, 0.0185),
           Mr @ V(-0.125, 0.185, 0.0185)]
    mb.add(pts, [(0, 1, 2, 3)], "fs_decal", col("white"),
           uv=[(100 / 256, 1 - 160 / 256), (228 / 256, 1 - 160 / 256), (228 / 256, 1 - 80 / 256), (100 / 256, 1 - 80 / 256)],
           hint=(0, 0, 1))
    mb.build("newspaper", V(nx, ny, top), parent=tab)
    mb = MB()
    rx, ry = c.x + 0.24, c.y + 0.16
    Mr = Matrix.Translation(V(rx, ry, top)) @ Matrix.Rotation(math.radians(-35), 4, 'Z')
    mb.box((-0.09, -0.025, 0), (0.09, 0.025, 0.018), "fs_flat", col("black", 2.0), M=Mr)
    for k in range(4):
        mb.box((-0.06 + k * 0.035, -0.012, 0.018), (-0.045 + k * 0.035, 0.012, 0.022), "fs_flat",
               col("alum") if k else col("cush_red"), M=Mr)
    mb.build("remote", V(rx, ry, top), parent=tab)
    return tab


def build_cushion(name, parent):
    c, cname, dname, yaw = CUSH[name]
    mb = MB()
    sx, sy, h = 0.60, 0.56, 0.11
    N = 4
    Mr = Matrix.Translation(c) @ Matrix.Rotation(math.radians(yaw), 4, 'Z')
    top = []
    for j in range(N + 1):
        for i in range(N + 1):
            u, v = i / N * 2 - 1, j / N * 2 - 1
            z = h * (0.55 + 0.45 * (1 - u ** 4) * (1 - v ** 4))
            top.append(Mr @ V(u * sx / 2, v * sy / 2, z))
    tf = [(j * (N + 1) + i, j * (N + 1) + i + 1, (j + 1) * (N + 1) + i + 1, (j + 1) * (N + 1) + i)
          for j in range(N) for i in range(N)]

    def cf(p, n):
        q = Mr.inverted() @ p
        e = max(abs(q.x) / (sx / 2), abs(q.y) / (sy / 2))
        return col(cname, 1.0 if e < 0.99 else 0.75)
    mb.add(top, tf, "fs_flat", smooth=True, hint=(0, 0, 1), colf=cf)
    # sides: the top's border ring down to a slightly inset bottom
    ring = [(i, 0) for i in range(N)] + [(N, j) for j in range(N)] + [(N - i, N) for i in range(N)] + \
           [(0, N - j) for j in range(N)]
    rv = []
    for i, j in ring:
        u, v = i / N * 2 - 1, j / N * 2 - 1
        rv.append(Mr @ V(u * sx / 2, v * sy / 2, h * 0.62))
        rv.append(Mr @ V(u * sx / 2 * 1.03, v * sy / 2 * 1.03, h * 0.32))
        rv.append(Mr @ V(u * sx / 2 * 0.96, v * sy / 2 * 0.96, 0.0))
    n = len(ring)
    sf = []
    for k in range(n):
        q = (k + 1) % n
        sf.append((3 * k, 3 * q, 3 * q + 1, 3 * k + 1))
        sf.append((3 * k + 1, 3 * q + 1, 3 * q + 2, 3 * k + 2))
    mb.add(rv, sf, "fs_flat", col(dname), smooth=True, outward_from=c + V(0, 0, h * 0.3))
    # the corner tufts (a little centre tie on top, like the stills)
    tz = Mr @ V(0, 0, h + 0.004)
    mb.box((tz.x - 0.015, tz.y - 0.015, tz.z - 0.006), (tz.x + 0.015, tz.y + 0.015, tz.z + 0.004), "fs_flat", col(dname))
    return mb.build(name, c, parent=parent)


LAMP_HOOK = V((X0 + X1) / 2, (Y0 + Y1) / 2, CEIL)


def build_lamp(parent):
    mb = MB()
    h = LAMP_HOOK
    mb.revolve([(0.06, -0.025), (0.06, 0.0)], 10, h, "fs_flat", col("cup"), smooth=False, cap_bot=True)  # ceiling rose
    L = 0.55
    mb.box((h.x - 0.005, h.y - 0.005, h.z - L), (h.x + 0.005, h.y + 0.005, h.z - 0.025), "fs_flat", col("cord"))
    s = V(h.x, h.y, h.z - L)
    # shade: a wooden cap ring, then the glowing dome
    mb.revolve([(0.04, 0.0), (0.09, -0.02), (0.09, 0.0)], 12, s, "fs_wood", col("lamp_wood"), smooth=False, cap_top=True)
    prof = [(0.09, -0.02), (0.18, -0.06), (0.26, -0.13), (0.29, -0.19), (0.29, -0.21)]
    mb.revolve(prof, 16, s, "lamp_shade", col("white"), smooth=True)
    mb.revolve([(r - 0.005, z) for r, z in prof], 16, s, "lamp_shade", col("white"), sign=-1, smooth=True)
    mb.revolve([(0.29, -0.215), (0.295, -0.205)], 16, s, "fs_wood", col("lamp_wood"), smooth=False)
    ring = [V(s.x + 0.12 * math.cos(a), s.y + 0.12 * math.sin(a), s.z - 0.09) for a in [2 * math.pi * i / 10 for i in range(10)]]
    mb.add(ring, [tuple(range(10))], "lamp_shade", col("white"), hint=(0, 0, -1))
    # pull cord
    mb.box((s.x + 0.06 - 0.003, s.y - 0.003, s.z - 0.45), (s.x + 0.06 + 0.003, s.y + 0.003, s.z - 0.09), "fs_flat", col("cord"))
    mb.box((s.x + 0.06 - 0.01, s.y - 0.01, s.z - 0.48), (s.x + 0.06 + 0.01, s.y + 0.01, s.z - 0.45), "fs_flat", col("cup_blue"))
    return mb.build("lamp", h, parent=parent)


# --- Kitchen corridor (behind the fusuma) ----------------------------------------------------------------------
KX0, KX1, KY0, KY1 = -3.3, X0 - WALL_T, 0.75, 3.88


def build_kitchen(parent):
    mb = MB()
    pk = col("plaster_kit")
    puv = uv_planar(1.6)
    H = CEIL - FL
    door = (1.55, 3.37)
    mb.quad([V(KX0, KY0, FL), V(KX1, KY0, FL), V(KX1, KY1, FL), V(KX0, KY1, FL)], "fs_wood", col("kit_floor"), (0, 0, 1),
            lambda p, n: (p.y / 0.3, p.x / 1.6))
    mb.quad([V(KX0, KY0, CEIL), V(KX1, KY0, CEIL), V(KX1, KY1, CEIL), V(KX0, KY1, CEIL)], "fs_flat", col("plaster_kit", 0.9),
            (0, 0, -1))
    mb.wall(V(KX1, KY0, FL), V(0, 1, 0), V(0, 0, 1), KY1 - KY0, H,
            [(door[0] - KY0, door[1] - KY0, 0, KAMOI + 0.04 - FL)], "fs_plaster", pk, (-1, 0, 0), puv)
    mb.wall(V(KX0, KY0, FL), V(0, 1, 0), V(0, 0, 1), KY1 - KY0, H, [], "fs_plaster", pk, (1, 0, 0), puv)
    mb.wall(V(KX0, KY0, FL), V(1, 0, 0), V(0, 0, 1), KX1 - KX0, H, [], "fs_plaster", pk, (0, 1, 0), puv)
    mb.wall(V(KX0, KY1, FL), V(1, 0, 0), V(0, 0, 1), KX1 - KX0, H, [], "fs_plaster", pk, (0, -1, 0), puv)
    # tiled splash-back
    mb.quad([V(KX0 + 0.002, 1.45, FL + 0.85), V(KX0 + 0.002, 3.8, FL + 0.85), V(KX0 + 0.002, 3.8, FL + 1.45),
             V(KX0 + 0.002, 1.45, FL + 1.45)], "fs_tile", col("kit_tile"), (1, 0, 0), uv_planar(0.6))
    # base cabinets + counter + sink + stove
    cx1 = KX0 + 0.6
    mb.box((KX0, 1.45, FL), (cx1, 3.8, FL + 0.82), "fs_flat", col("kit_cab"))
    mb.box((KX0, 1.42, FL + 0.82), (cx1 + 0.02, 3.83, FL + 0.86), "fs_flat", col("kit_counter"))
    mb.box((KX0, 1.45, FL), (cx1 + 0.002, 3.8, FL + 0.08), "fs_flat", col("wood_dark"))
    y = 1.45
    while y < 3.75:
        mb.box((cx1, y + 0.01, FL + 0.1), (cx1 + 0.012, y + 0.44, FL + 0.78), "fs_flat", col("kit_cab", 1.05))
        mb.box((cx1 + 0.012, y + 0.36, FL + 0.66), (cx1 + 0.02, y + 0.40, FL + 0.69), "fs_flat", col("alum"))
        y += 0.47
    mb.box((KX0 + 0.12, 2.45, FL + 0.861), (cx1 - 0.08, 3.05, FL + 0.865), "fs_flat", col("metal_dark"))   # sink
    mb.box((KX0 + 0.05, 2.7, FL + 0.86), (KX0 + 0.08, 2.74, FL + 1.12), "fs_flat", col("alum"))           # tap
    mb.box((KX0 + 0.05, 2.7, FL + 1.09), (KX0 + 0.25, 2.74, FL + 1.12), "fs_flat", col("alum"))
    mb.box((KX0 + 0.08, 1.6, FL + 0.86), (cx1 - 0.05, 2.2, FL + 0.95), "fs_flat", col("metal_dark", 1.3))  # stove
    mb.revolve([(0.09, 0.0), (0.08, 0.16)], 8, V(KX0 + 0.3, 1.75, FL + 0.95), "fs_flat", col("cush_red"), cap_top=True,
               smooth=False)   # kettle
    # upper cabinets
    mb.box((KX0, 1.45, FL + 1.5), (KX0 + 0.35, 3.8, FL + 2.15), "fs_flat", col("kit_cab"))
    y = 1.45
    while y < 3.75:
        mb.box((KX0 + 0.35, y + 0.01, FL + 1.52), (KX0 + 0.362, y + 0.57, FL + 2.13), "fs_flat", col("kit_cab", 1.05))
        y += 0.59
    # jars on the counter, a fridge
    for k in range(4):
        mb.revolve([(0.045, 0.0), (0.045, 0.14)], 8, V(KX0 + 0.12, 3.2 + k * 0.12, FL + 0.86), "fs_flat",
                   col(("cup", "file_blue", "basket", "mikan")[k], 0.8), cap_top=True, smooth=False)
    mb.box((KX0, 0.8, FL), (KX0 + 0.68, 1.38, FL + 1.75), "fs_flat", col("fridge"))
    mb.box((KX0 + 0.68, 0.82, FL + 1.1), (KX0 + 0.69, 1.36, FL + 1.12), "fs_flat", col("alum_dark"))
    mb.box((KX0 + 0.68, 1.3, FL + 1.2), (KX0 + 0.71, 1.33, FL + 1.5), "fs_flat", col("alum"))
    # a ceiling fluorescent box (off)
    mb.box((-2.4, 1.8, CEIL - 0.08), (-1.6, 2.0, CEIL), "fs_flat", col("cup", 0.9))
    return mb.build("kitchen", V((KX0 + KX1) / 2, (KY0 + KY1) / 2, FL), parent=parent)


# --- The breakable wall ----------------------------------------------------------------------------------------
SKIN = 0.025
STUDS = [(0.55, 0.655), (2.55, 2.655)]   # X ranges of the timber studs inside the wall
N_CHUNKS_X, N_CHUNKS_Z = 4, 3


def clip(poly, n, d):
    """keep the part of convex poly with n . p <= d (2D)."""
    out = []
    m = len(poly)
    for i in range(m):
        a, b = poly[i], poly[(i + 1) % m]
        da = n[0] * a[0] + n[1] * a[1] - d
        db = n[0] * b[0] + n[1] * b[1] - d
        if da <= 0:
            out.append(a)
        if (da < 0 < db) or (db < 0 < da):
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    clean = []
    for p in out:
        if not clean or abs(p[0] - clean[-1][0]) + abs(p[1] - clean[-1][1]) > 1e-7:
            clean.append(p)
    if len(clean) > 1 and abs(clean[0][0] - clean[-1][0]) + abs(clean[0][1] - clean[-1][1]) < 1e-7:
        clean.pop()
    return clean if len(clean) >= 3 else []


def voronoi_cells():
    rnd = random.Random(1998)
    w, h = X1 - X0, CEIL - FL
    seeds = []
    for j in range(N_CHUNKS_Z):
        for i in range(N_CHUNKS_X):
            sx = X0 + (i + 0.5) / N_CHUNKS_X * w + rnd.uniform(-0.28, 0.28) * w / N_CHUNKS_X
            sz = FL + (j + 0.5) / N_CHUNKS_Z * h + rnd.uniform(-0.3, 0.3) * h / N_CHUNKS_Z
            seeds.append((sx, sz))
    rect = [(X0, FL), (X1, FL), (X1, CEIL), (X0, CEIL)]
    cells = []
    for k, s in enumerate(seeds):
        poly = rect
        for m, t in enumerate(seeds):
            if m == k:
                continue
            n = (t[0] - s[0], t[1] - s[1])
            mid = ((s[0] + t[0]) / 2, (s[1] + t[1]) / 2)
            poly = clip(poly, n, n[0] * mid[0] + n[1] * mid[1])
            if not poly:
                break
        if poly:
            cells.append(poly)
    return cells


def chunk_prism(mb, poly, core_col, ya, yb, face_in_col, face_out_col, skin=SKIN):
    """a prism through the wall over an XZ polygon: interior face at ya (facing -Y), exterior at yb (+Y);
    side faces in three bands (interior skin, core, exterior skin)."""
    puv = uv_planar(1.6)
    n = len(poly)
    cx = sum(p[0] for p in poly) / n
    cz = sum(p[1] for p in poly) / n
    fin = [V(x, ya, z) for x, z in poly]
    fout = [V(x, yb, z) for x, z in poly]
    mb.add(fin, [tuple(range(n))], "fs_plaster", face_in_col, puv, hint=(0, -1, 0))
    mb.add(fout, [tuple(range(n))], "fs_plaster", face_out_col, puv, hint=(0, 1, 0))
    bands = [(ya, ya + skin, face_in_col, "fs_plaster"), (ya + skin, yb - skin, core_col[0], core_col[1]),
             (yb - skin, yb, face_out_col, "fs_plaster")]
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        en = V(b[1] - a[1], 0, -(b[0] - a[0]))
        mid = V((a[0] + b[0]) / 2 - cx, 0, (a[1] + b[1]) / 2 - cz)
        if en.dot(mid) < 0:
            en = -en
        for y0, y1, cc, mt in bands:
            pts = [V(a[0], y0, a[1]), V(b[0], y0, a[1] * 0 + b[1]), V(b[0], y1, b[1]), V(a[0], y1, a[1])]
            mb.quad(pts, mt, cc, en, uv_grain(2) if mt == "fs_wood" else puv)


def build_breakable_wall(parent):
    grp = empty("breakable_wall", parent=parent)
    cells = voronoi_cells()
    chunks = []
    cin, cout = col("plaster_in"), col("plaster_ext")
    for k, cell in enumerate(cells):
        mb = MB()
        # split along X at the stud edges: timber core inside a stud's range, earth core elsewhere
        xs = sorted(set([x for st in STUDS for x in st]))
        cuts = [-1e9] + xs + [1e9]
        for i in range(len(cuts) - 1):
            sub = clip(clip(cell, (-1, 0), -cuts[i]), (1, 0), cuts[i + 1])
            if not sub:
                continue
            mx = sum(p[0] for p in sub) / len(sub)
            timber = any(a <= mx <= b for a, b in STUDS)
            core = (col("stud"), "fs_wood") if timber else (col("mud"), "fs_plaster")
            chunk_prism(mb, sub, core, Y1, YO, cin, cout)
        # skirting strip on the interior face
        sk = clip(clip(cell, (0, 1), TT + 0.05), (0, -1), -TT)
        if sk:
            n = len(sk)
            vs = [V(x, Y1 - 0.012, z) for x, z in sk] + [V(x, Y1, z) for x, z in sk]
            cx = sum(p[0] for p in sk) / n
            cz = sum(p[1] for p in sk) / n
            mb.add(vs, [tuple(range(n))], "fs_wood", col("wood_dark"), uv_grain(0), hint=(0, -1, 0))
            fs = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
            mb.add(vs, fs, "fs_wood", col("wood_dark"), uv_grain(0), outward_from=V(cx, Y1 - 0.006, cz))
        xs_ = [p[0] for p in cell]
        zs_ = [p[1] for p in cell]
        ctr = V((min(xs_) + max(xs_)) / 2, (Y1 + YO) / 2, (min(zs_) + max(zs_)) / 2)
        chunks.append(mb.build("wall_chunk_%02d" % k, ctr, parent=grp))
    return grp, chunks


# --- Exterior shell -----------------------------------------------------------------------------------------------
def roof_slab(mb, poly, zf, t, eave_dir, slope_dir, k, side_edges, mat="fs_roof"):
    """a roof slab over XY polygon `poly`: top z = zf(x, y), underside t lower; sides only on side_edges."""
    n = len(poly)
    top = [V(x, y, zf(x, y)) for x, y in poly]
    bot = [V(x, y, zf(x, y) - t) for x, y in poly]
    ed, sd = Vector(eave_dir), Vector(slope_dir)
    stretch = math.sqrt(1 + k * k)

    def ruv(p, nn):
        return (p.dot(ed) / 1.2, -p.dot(sd) * stretch / 1.2)
    mb.add(top, [tuple(range(n))], mat, col("roof"), ruv, hint=(0, 0, 1))
    mb.add(bot, [tuple(range(n))], "fs_wood", col("soffit"), uv_grain(0 if abs(ed.x) > 0.5 else 1), hint=(0, 0, -1))
    cx = sum(p[0] for p in poly) / n
    cy = sum(p[1] for p in poly) / n
    for i in side_edges:
        j = (i + 1) % n
        pts = [bot[i], bot[j], top[j], top[i]]
        mid = (top[i] + top[j]) / 2
        h = V(mid.x - cx, mid.y - cy, 0)
        mb.quad(pts, "fs_flat", col("roof_ridge"), h)


def window(mb, axis, sign, plane, a0, a1, z0, z1, lit=False, grille=False, frame="alum"):
    """a sliding aluminium window on an exterior wall: axis 'x' = wall at X = plane (span along Y), 'y' = wall
    at Y = plane (span along X); sign = the outward direction."""
    out = 0.035

    def P(a, z, d):
        return V(plane + sign * d, a, z) if axis == 'x' else V(a, plane + sign * d, z)
    hint = (sign, 0, 0) if axis == 'x' else (0, sign, 0)
    fr = col(frame)
    w = 0.04

    def bx(aa0, aa1, zz0, zz1, d0, d1, c):
        p0, p1 = P(aa0, zz0, d0), P(aa1, zz1, d1)
        mb.box((min(p0.x, p1.x), min(p0.y, p1.y), min(p0.z, p1.z)), (max(p0.x, p1.x), max(p0.y, p1.y), max(p0.z, p1.z)),
               "fs_flat", c)
    bx(a0 - w, a1 + w, z1, z1 + w, 0, out, fr)
    bx(a0 - w, a1 + w, z0 - w, z0, 0, out + 0.03, fr)
    bx(a0 - w, a0, z0, z1, 0, out, fr)
    bx(a1, a1 + w, z0, z1, 0, out, fr)
    pts = [P(a0, z0, 0.015), P(a1, z0, 0.015), P(a1, z1, 0.015), P(a0, z1, 0.015)]
    mb.add(pts, [(0, 1, 2, 3)], "fs_window_lit" if lit else "fs_window", col("white"),
           uv=[(0, 0), (1, 0), (1, 1), (0, 1)], hint=hint)
    if grille:
        nb = int((a1 - a0) / 0.06)
        for i in range(1, nb):
            a = a0 + (a1 - a0) * i / nb
            bx(a - 0.012, a + 0.012, z0, z1, 0.04, 0.065, col("wood_ext"))
        bx(a0, a1, (z0 + z1) / 2 - 0.015, (z0 + z1) / 2 + 0.015, 0.04, 0.07, col("wood_ext"))


LEANTO = {}
# the upper front wall's trim band, split round the windows and at the gash's edges
BAND_SEGS = [(UX0, -4.34), (-2.26, X0), (X0, -0.59), (1.09, 1.36), (2.44, UWX1), (UWX1, UX1)]
UPPER_WINDOWS = [(-0.55, 1.05, 4.35, 5.6, True), (1.4, 2.4, 4.9, 5.6, False)]   # (x0, x1, z0, z1, lit) on Y = UY1
UPPER_POST = (1.18, 1.30)


def _on_orig_edge(a, b):
    """is this roof-polygon edge part of the lean-to's original outline (eave, end, wall junction, hip)?"""
    ex, ey = HX1 + LR_O, HY1 + LR_O
    tests = (lambda p: abs(p[1] - UY1) < 1e-6, lambda p: abs(p[0] - UX1) < 1e-6, lambda p: abs(p[1] - ey) < 1e-6,
             lambda p: abs(p[0] - ex) < 1e-6, lambda p: abs(p[0] - (HX0 - 0.6)) < 1e-6,
             lambda p: abs(p[1] - (HY0 - 0.6)) < 1e-6, lambda p: abs((p[1] - p[0]) - (UY1 - UX1)) < 1e-6)
    return any(f(a) and f(b) for f in tests)


def roof_piece(mb, poly, zf, t, eave_dir, slope_dir, k, mat="fs_roof"):
    """a lean-to slab piece: tiled top, soffit underside, sides on every edge (cut edges in raw broken timber)."""
    n = len(poly)
    top = [V(x, y, zf(x, y)) for x, y in poly]
    bot = [V(x, y, zf(x, y) - t) for x, y in poly]
    ed, sd = Vector(eave_dir), Vector(slope_dir)
    stretch = math.sqrt(1 + k * k)
    mb.add(top, [tuple(range(n))], mat, col("roof"), lambda p, nn: (p.dot(ed) / 1.2, -p.dot(sd) * stretch / 1.2),
           hint=(0, 0, 1))
    mb.add(bot, [tuple(range(n))], "fs_wood", col("soffit"), uv_grain(0 if abs(ed.x) > 0.5 else 1), hint=(0, 0, -1))
    cx = sum(p[0] for p in poly) / n
    cy = sum(p[1] for p in poly) / n
    for i in range(n):
        j = (i + 1) % n
        mid = (top[i] + top[j]) / 2
        orig = _on_orig_edge(poly[i], poly[j])
        mb.quad([bot[i], bot[j], top[j], top[i]], "fs_flat" if orig else "fs_wood",
                col("roof_ridge") if orig else col("stud"), V(mid.x - cx, mid.y - cy, 0), uv_grain(2))


def spike(mb, a, d, w, h, length, color, rnd):
    """a splinter: a tapering point from the end of a member at a, along unit d."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-6:
        side = Vector((1, 0, 0))
    side.normalize()
    up = side.cross(d).normalized()
    base = [a + side * sx * w / 2 + up * sz * h / 2 for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    tip = a + d * length + side * rnd.uniform(-w, w) * 0.4 + up * rnd.uniform(-h, h) * 0.3
    vs = base + [tip]
    mb.add(vs, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "fs_wood", color, uv_grain(2), outward_from=(a + tip) / 2)


def stub_member(mb, zf, t, start, d, length, w=0.07, h=0.08, rnd=None):
    """a rafter / purlin under a lean-to slab from start (x, y) along d (XY), ending in a splinter."""
    rnd = rnd or random.Random(int(start.x * 100 + start.y * 37))
    d = Vector(d).normalized()
    a2 = Vector((start.x, start.y))
    b2 = a2 + Vector((d.x, d.y)) * length
    a = V(a2.x, a2.y, zf(a2.x, a2.y) - t - h / 2 - 0.005)
    b = V(b2.x, b2.y, zf(b2.x, b2.y) - t - h / 2 - 0.005)
    mb.beam(a, b, w, h, "fs_wood", col("wood_post"), uv=uv_grain(0 if abs(d.x) > 0.5 else 1))
    spike(mb, b, (b - a).normalized(), w * 0.9, h * 0.9, rnd.uniform(0.06, 0.18), col("stud"), rnd)


def span_at(poly, axis, v):
    """the (lo, hi) of the other coordinate where the line coord[axis] = v crosses convex poly."""
    o = 1 - axis
    hits = []
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        if (a[axis] - v) * (b[axis] - v) <= 0 and abs(a[axis] - b[axis]) > 1e-9:
            t = (v - a[axis]) / (b[axis] - a[axis])
            hits.append(a[o] + (b[o] - a[o]) * t)
    return (min(hits), max(hits)) if len(hits) >= 2 else None


def xz_prism(mb, poly, y0, y1, mat, color, uv=None):
    """extrude an XZ polygon through Y y0..y1 (all faces)."""
    n = len(poly)
    vs = [V(x, y0, z) for x, z in poly] + [V(x, y1, z) for x, z in poly]
    cx = sum(p[0] for p in poly) / n
    cz = sum(p[1] for p in poly) / n
    uv = uv or uv_planar(1.6)
    mb.add(vs, [tuple(range(n))], mat, color, uv, hint=(0, -1, 0))
    mb.add(vs, [tuple(range(n, 2 * n))], mat, color, uv, hint=(0, 1, 0))
    fs = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    mb.add(vs, fs, mat, color, uv, outward_from=V(cx, (y0 + y1) / 2, cz))


def rect_cells(x0, x1, z0, z1, nx, nz, seed, jit=0.28):
    """Voronoi cells of a jittered nx x nz grid of seeds over a rectangle."""
    rnd = random.Random(seed)
    w, h = x1 - x0, z1 - z0
    seeds = [(x0 + (i + 0.5) / nx * w + rnd.uniform(-jit, jit) * w / nx,
              z0 + (j + 0.5) / nz * h + rnd.uniform(-jit, jit) * h / nz) for j in range(nz) for i in range(nx)]
    rect = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    cells = []
    for k, sd in enumerate(seeds):
        poly = rect
        for m, tt in enumerate(seeds):
            if m != k:
                nn = (tt[0] - sd[0], tt[1] - sd[1])
                mid = ((sd[0] + tt[0]) / 2, (sd[1] + tt[1]) / 2)
                poly = clip(poly, nn, nn[0] * mid[0] + nn[1] * mid[1])
                if not poly:
                    break
        if poly:
            cells.append(poly)
    return cells


def clip_rect(poly, x0, x1, z0, z1):
    for nn, d in (((-1, 0), -x0), ((1, 0), x1), ((0, -1), -z0), ((0, 1), z1)):
        if not poly:
            return []
        poly = clip(poly, nn, d)
    return poly


def inside(poly, p):
    s0 = None
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        c = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
        if abs(c) < 1e-12:
            continue
        if s0 is None:
            s0 = c > 0
        elif (c > 0) != s0:
            return False
    return True


def mb_centre(mb):
    used = set(i for f in mb.faces for i in f[0])
    lo = V(min(mb.verts[i].x for i in used), min(mb.verts[i].y for i in used), min(mb.verts[i].z for i in used))
    hi = V(max(mb.verts[i].x for i in used), max(mb.verts[i].y for i in used), max(mb.verts[i].z for i in used))
    return (lo + hi) / 2, lo, hi


GASH = {}


def build_breakable_roof(parent):
    """the GASH: the front of the house above the living room, as gash_chunk_* under the empty breakable_roof:
    the ceiling's front strip, the wall head over the breakable wall, the upper floor's slab, the upper front
    wall (with its windows) and the lean-to over them."""
    grp = empty("breakable_roof", parent=parent)
    chunks = []
    box_lo = [1e9, 1e9, 1e9]
    box_hi = [-1e9, -1e9, -1e9]

    def emit(mb):
        c, lo, hi = mb_centre(mb)
        for i in range(3):
            box_lo[i] = min(box_lo[i], lo[i])
            box_hi[i] = max(box_hi[i], hi[i])
        chunks.append(mb.build("gash_chunk_%02d" % len(chunks), c, parent=grp))
    gx = uv_grain(0)
    # 1. the ceiling's front strip: boards (cut edges raw), battens, the front cornice, a beam above
    cols_x = [X0, 1.0, 3.0, X1]
    for a, b in zip(cols_x[:-1], cols_x[1:]):
        mb = MB()
        mb.quad([V(a, GY0, CEIL), V(b, GY0, CEIL), V(b, Y1, CEIL), V(a, Y1, CEIL)], "fs_wood", col("wood_ceil"),
                (0, 0, -1), CEIL_UV)
        mb.prism([(a, GY0), (b, GY0), (b, Y1), (a, Y1)], CEIL, CEIL + CBT, "fs_wood", col("stud"), uv_grain(0),
                 bottom=False)
        for y in BATTENS:
            if y >= GY0:
                mb.box((a, y - 0.015, CEIL - 0.03), (b, y + 0.015, CEIL), "fs_wood", col("wood_post"), gx)
        mb.box((a, Y1 - 0.05, CEIL - 0.05), (b, Y1, CEIL), "fs_wood", col("wood_dark"), gx)
        mb.box((a, 2.95, CEIL + CBT), (b, 3.10, CEIL + CBT + 0.15), "fs_wood", col("wood_post"), gx)
        emit(mb)
    # 2. the street wall's head over the breakable wall (up to the lean-to), with its trim band
    for a, b in ((X0, 2.0), (2.0, X1)):
        mb = MB()
        chunk_prism(mb, [(a, CEIL), (b, CEIL), (b, GF_TOP), (a, GF_TOP)], (col("mud"), "fs_plaster"), Y1, YO,
                    col("plaster_in"), col("plaster_ext"))
        mb.box((a, YO, GF_TOP - 0.16), (b, YO + 0.025, GF_TOP), "fs_wood", col("wood_ext"), gx)
        emit(mb)
    # 3. the upper floor's slab over the front strip (joists + boards: the upper room's floor on top)
    for a, b in ((X0, 1.1), (1.1, UX1)):
        mb = MB()
        mb.prism([(a, GY0), (b, GY0), (b, UY1), (a, UY1)], CEIL + CBT, UPF, "fs_wood", col("wood_light"),
                 lambda p, n: (p.x / 0.3, p.y / 1.6) if abs(n.z) > 0.5 else (p.x / 0.4 + p.y / 0.4, p.z / 0.4),
                 sidecol=col("stud"))
        emit(mb)
    # 4. the upper front wall: Voronoi chunks, the trim clipped per chunk, each window on the chunk under its centre
    cells = rect_cells(X0, UWX1, UPF, UCEIL, 3, 2, 77)
    trims = [(a, b, 4.95, 5.05) for a, b in BAND_SEGS if a >= X0 - 1e-6 and b <= UWX1 + 1e-6]
    trims.append((UPPER_POST[0], UPPER_POST[1], UPF, UCEIL))
    for cell in cells:
        mb = MB()
        chunk_prism(mb, cell, (col("mud"), "fs_plaster"), UY1 - WALL_T, UY1, col("plaster_up"), col("plaster_ext"))
        for (a, b, z0, z1) in trims:
            q = clip_rect(cell, a, b, z0, z1)
            if q:
                xz_prism(mb, q, UY1, UY1 + 0.025, "fs_wood", col("wood_ext"), uv_grain(0))
        for (wx0, wx1, wz0, wz1, lit) in UPPER_WINDOWS:
            if inside(cell, ((wx0 + wx1) / 2, (wz0 + wz1) / 2)):
                window(mb, 'y', 1, UY1, wx0, wx1, wz0, wz1, lit=lit)
        emit(mb)
    # 5. the lean-to over the gash (tiles on rafters)
    L = LEANTO
    front, right, zf_front, zf_right, t = L["front"], L["right"], L["zf_front"], L["zf_right"], L["t"]
    fg = clip(clip(front, (-1, 0), -X0), (1, 0), X1)
    rr = col("roof_ridge")
    for a, b in zip(cols_x[:-1], cols_x[1:]):
        col_poly = clip(clip(fg, (-1, 0), -a), (1, 0), b)
        for ya, yb in ((None, 3.35), (3.35, None)):
            piece = col_poly
            if piece and ya is not None:
                piece = clip(piece, (0, -1), -ya)
            if piece and yb is not None:
                piece = clip(piece, (0, 1), yb)
            if not piece:
                continue
            mb = MB()
            roof_piece(mb, piece, zf_front, t, (1, 0, 0), (0, 1, 0), LR_K)
            x = X0 + 0.22
            while x < X1:
                if a + 0.04 < x < b - 0.04:
                    sp = span_at(piece, 0, x)
                    if sp and sp[1] - sp[0] > 0.1:
                        ya_, yb_ = sp[0] + 0.02, min(sp[1] - 0.02, YO - 0.05)
                        mb.beam(V(x, ya_, zf_front(x, ya_) - t - 0.045), V(x, yb_, zf_front(x, yb_) - t - 0.045), 0.07,
                                0.08, "fs_wood", col("wood_post"), uv=uv_grain(1))
                x += 0.45
            if ya is None and a < UX1:      # the flashing where the lean-to met the upper wall
                mb.beam(V(max(a, X0), UY1 + 0.05, LR_IN), V(min(b, UX1), UY1 + 0.05, LR_IN), 0.12, 0.1, "fs_flat", rr)
            emit(mb)
    rg = clip(clip(right, (0, -1), -GY0), (1, 0), X1)
    mb = MB()
    roof_piece(mb, rg, zf_right, t, (0, 1, 0), (1, 0, 0), LR_K)
    y = GY0 + 0.22
    while y < Y1:
        sp = span_at(rg, 1, y)
        if sp and sp[1] - sp[0] > 0.1:
            xa, xb = sp[0] + 0.02, sp[1] - 0.02
            mb.beam(V(xa, y, zf_right(xa, y) - t - 0.045), V(xb, y, zf_right(xb, y) - t - 0.045), 0.07, 0.08, "fs_wood",
                    col("wood_post"), uv=uv_grain(0))
        y += 0.45
    hy1 = X1 - (UX1 - UY1)
    mb.beam(V(UX1, UY1, LR_IN + 0.02), V(X1, hy1, zf_front(X1, hy1) + 0.02), 0.16, 0.1, "fs_flat", rr)
    mb.beam(V(UX1 + 0.05, GY0, LR_IN), V(UX1 + 0.05, UY1, LR_IN), 0.12, 0.1, "fs_flat", rr)
    emit(mb)
    GASH["lo"], GASH["hi"] = V(*box_lo), V(*box_hi)
    GASH["n"] = len(chunks)
    return grp, chunks


def build_gash_edges(room):
    """what the gash leaves standing, finished: closing faces between the floors, the cut wall and roof edges,
    splintered board and joist ends (all hidden inside the intact chunks)."""
    mb = MB()
    L = LEANTO
    zf_front, zf_right, t = L["zf_front"], L["zf_right"], L["t"]
    raw, mud = col("stud"), col("mud")
    puv = uv_planar(1.6)
    g2 = uv_grain(2)
    # x = X0 side (facing +X, into the gash): below the upper floor, under the lean-to, the cut upper wall
    mb.quad([V(X0, GY0, CEIL), V(X0, UY1, CEIL), V(X0, UY1, UPF), V(X0, GY0, UPF)], "fs_wood", raw, (1, 0, 0), g2)
    mb.add([V(X0, UY1, CEIL), V(X0, YO, CEIL), V(X0, YO, zf_front(X0, YO) - t), V(X0, UY1, zf_front(X0, UY1) - t)],
           [(0, 1, 2, 3)], "fs_plaster", mud, puv, hint=(1, 0, 0))
    mb.quad([V(X0, UY1 - WALL_T, UPF), V(X0, UY1, UPF), V(X0, UY1, UCEIL), V(X0, UY1 - WALL_T, UCEIL)], "fs_plaster",
            mud, (1, 0, 0), puv)
    # x = X1 side (facing -X)
    hy1 = X1 - (UX1 - UY1)
    mb.add([V(X1, GY0, CEIL), V(X1, YO, CEIL), V(X1, YO, zf_front(X1, YO) - t), V(X1, hy1, zf_right(X1, hy1) - t),
            V(X1, GY0, zf_right(X1, GY0) - t)], [(0, 1, 2, 3, 4)], "fs_plaster", mud, puv, hint=(-1, 0, 0))
    # y = GY0, the back of the gash (facing +Y): the cut floor slab; the roof space beside the upper storey
    mb.quad([V(X0, GY0, CEIL), V(UX1, GY0, CEIL), V(UX1, GY0, UPF), V(X0, GY0, UPF)], "fs_wood", raw, (0, 1, 0),
            uv_grain(0))
    mb.add([V(UX1, GY0, CEIL), V(HX1, GY0, CEIL), V(HX1, GY0, zf_right(HX1, GY0) - t),
            V(UX1, GY0, zf_right(UX1, GY0) - t)], [(0, 1, 2, 3)], "fs_plaster", mud, puv, hint=(0, 1, 0))
    # the cut upper wall: its corner end (facing -X) and the header over the hole (facing down)
    mb.quad([V(UWX1, UY1 - WALL_T, UPF), V(UWX1, UY1, UPF), V(UWX1, UY1, UCEIL), V(UWX1, UY1 - WALL_T, UCEIL)],
            "fs_plaster", mud, (-1, 0, 0), puv)
    mb.quad([V(X0, UY1 - WALL_T, UCEIL), V(UWX1, UY1 - WALL_T, UCEIL), V(UWX1, UY1, UCEIL), V(X0, UY1, UCEIL)],
            "fs_wood", col("wood_post"), (0, 0, -1), uv_grain(0))
    mb.box((UPPER_POST[0], UY1, UCEIL), (UPPER_POST[1], UY1 + 0.025, UP_TOP), "fs_wood", col("wood_ext"), g2)
    # splintered ends: ceiling boards and floor joists sticking out of the y = GY0 cut
    rnd = random.Random(9)
    x = X0 + 0.05
    while x < X1 - 0.2:
        w = rnd.uniform(0.18, 0.4)
        if rnd.random() < 0.7:
            Lb = rnd.uniform(0.04, 0.22)
            x1 = min(x + w, X1 - 0.02)
            mb.box((x, GY0 - 0.05, CEIL + 0.004), (x1, GY0 + Lb, CEIL + 0.024), "fs_wood", col("wood_ceil"), uv_grain(1))
            spike(mb, V((x + x1) / 2, GY0 + Lb, CEIL + 0.014), (0, 1, 0), (x1 - x) * 0.6, 0.018, rnd.uniform(0.05, 0.15),
                  raw, rnd)
        x += w + 0.02
    x = X0 + 0.25
    while x < UX1 - 0.1:
        Lj = rnd.uniform(0.12, 0.42)
        a = V(x, GY0 - 0.25, 3.1)
        b = V(x, GY0 + Lj, 3.1)
        mb.beam(a, b, 0.08, 0.2, "fs_wood", col("wood_post"), uv=uv_grain(1))
        spike(mb, b, (0, 1, 0), 0.07, 0.17, rnd.uniform(0.08, 0.2), raw, rnd)
        x += 0.45
    return mb.build("gash_edges", parent=room)


def build_upper_room(room):
    """the upper-floor room seen through the gash: plain, lived in (a desk, a bookcase, a folded futon)."""
    mb = MB()
    pu = col("plaster_up")
    puv = uv_planar(1.6)
    yb = -1.0
    H = UCEIL - UPF
    yf = UY1 - WALL_T
    mb.quad([V(X0, yb, UPF), V(UWX1, yb, UPF), V(UWX1, GY0, UPF), V(X0, GY0, UPF)], "fs_wood", col("wood_light"),
            (0, 0, 1), lambda p, n: (p.x / 0.3, p.y / 1.6))
    mb.wall(V(X0, yb, UPF), V(1, 0, 0), V(0, 0, 1), UWX1 - X0, H, [], "fs_plaster", pu, (0, 1, 0), puv)
    mb.wall(V(X0, yb, UPF), V(0, 1, 0), V(0, 0, 1), yf - yb, H, [], "fs_plaster", pu, (1, 0, 0), puv)
    mb.wall(V(UWX1, yb, UPF), V(0, 1, 0), V(0, 0, 1), yf - yb, H, [], "fs_plaster", pu, (-1, 0, 0), puv)
    mb.quad([V(X0, yb, UCEIL), V(UWX1, yb, UCEIL), V(UWX1, yf, UCEIL), V(X0, yf, UCEIL)], "fs_wood",
            col("wood_ceil", 1.1), (0, 0, -1), CEIL_UV)
    gy = uv_grain(1)
    mb.box((X0, yb, UPF + 2.0), (X0 + 0.025, yf, UPF + 2.04), "fs_wood", col("wood_post"), gy)
    mb.box((UWX1 - 0.025, yb, UPF + 2.0), (UWX1, yf, UPF + 2.04), "fs_wood", col("wood_post"), gy)
    mb.box((X0, yb, UPF + 2.0), (UWX1, yb + 0.025, UPF + 2.04), "fs_wood", col("wood_post"), uv_grain(0))
    # a desk, a bookcase, a folded futon
    mb.box((-0.2, yb, UPF), (0.9, yb + 0.6, UPF + 0.7), "fs_wood", col("wood_cab"), uv_grain(0))
    mb.box((UWX1 - 0.35, yb + 0.1, UPF), (UWX1, yb + 1.3, UPF + 1.8), "fs_wood", col("wood_cab"), uv_grain(2))
    bx = UWX1 - 0.351
    pts = [V(bx, yb + 0.15, UPF + 0.2), V(bx, yb + 1.25, UPF + 0.2), V(bx, yb + 1.25, UPF + 1.7), V(bx, yb + 0.15, UPF + 1.7)]
    mb.add(pts, [(0, 1, 2, 3)], "fs_decal", col("white"),
           uv=[(130 / 256, 0), (1.0, 0), (1.0, 1 - 170 / 256), (130 / 256, 1 - 170 / 256)], hint=(-1, 0, 0))
    mb.box((1.3, yb + 0.05, UPF), (2.3, yb + 0.75, UPF + 0.45), "fs_flat", col("cush_blue", 1.2))
    mb.box((1.32, yb + 0.07, UPF + 0.45), (2.28, yb + 0.73, UPF + 0.55), "fs_flat", col("cup"))
    return mb.build("upper_room", V((X0 + UWX1) / 2, (yb + UY1) / 2, UPF), parent=room)


def build_exterior(parent):
    ext = empty("exterior", parent=parent)
    # walls ---------------------------------------------------------------------------------------------------
    mb = MB()
    pc = col("plaster_ext")
    puv = uv_planar(1.6)
    # front (street) Y = 4: the breakable chunks fill the living-room hole
    mb.wall(V(HX0, HY1, FL), V(1, 0, 0), V(0, 0, 1), HX1 - HX0, GF_TOP - FL,
            [(X0 - HX0, X1 - HX0, 0, GF_TOP - FL)], "fs_plaster", pc, (0, 1, 0), puv)   # (wall chunks + gash head)
    # right X = 5
    mb.wall(V(HX1, HY0, FL), V(0, 1, 0), V(0, 0, 1), HY1 - HY0, GF_TOP - FL, [], "fs_plaster", pc, (1, 0, 0), puv)
    # back Y = -4 (full height to X = 3, ground floor only beyond)
    mb.wall(V(HX0, HY0, FL), V(1, 0, 0), V(0, 0, 1), UX1 - HX0, UP_TOP - FL, [], "fs_plaster", pc, (0, -1, 0), puv)
    mb.wall(V(UX1, HY0, FL), V(1, 0, 0), V(0, 0, 1), HX1 - UX1, GF_TOP - FL, [], "fs_plaster", pc, (0, -1, 0), puv)
    # left X = -5
    mb.wall(V(HX0, HY0, FL), V(0, 1, 0), V(0, 0, 1), UY1 - HY0, UP_TOP - FL, [], "fs_plaster", pc, (-1, 0, 0), puv)
    mb.wall(V(HX0, UY1, FL), V(0, 1, 0), V(0, 0, 1), HY1 - UY1, GF_TOP - FL, [], "fs_plaster", pc, (-1, 0, 0), puv)
    # upper floor front Y = 2 and right X = 3
    z_up0 = LR_IN - 0.15
    # (from the upper floor level: the part under the lean-to shows once the gash is open)
    mb.wall(V(UX0, UY1, UPF), V(1, 0, 0), V(0, 0, 1), UX1 - UX0, UP_TOP - UPF,
            [(X0 - UX0, UWX1 - UX0, 0, UCEIL - UPF)], "fs_plaster", pc, (0, 1, 0), puv)   # (the gash's upper wall chunks)
    mb.wall(V(UX1, UY0, UPF), V(0, 1, 0), V(0, 0, 1), UY1 - UY0, UP_TOP - UPF, [], "fs_plaster", pc, (1, 0, 0), puv)
    mb.quad([V(UWX1, GY0, UPF), V(UX1, GY0, UPF), V(UX1, UY1, UPF), V(UWX1, UY1, UPF)], "fs_plaster", col("mud"), (0, 0, -1), puv)
    # foundation (2 cm proud)
    cc = col("concrete")
    f = 0.02
    mb.quad([V(HX0 - f, HY1 + f, 0), V(HX1 + f, HY1 + f, 0), V(HX1 + f, HY1 + f, FL), V(HX0 - f, HY1 + f, FL)], "fs_plaster", cc, (0, 1, 0), puv)
    mb.quad([V(HX1 + f, HY0 - f, 0), V(HX1 + f, HY1 + f, 0), V(HX1 + f, HY1 + f, FL), V(HX1 + f, HY0 - f, FL)], "fs_plaster", cc, (1, 0, 0), puv)
    mb.quad([V(HX0 - f, HY0 - f, 0), V(HX1 + f, HY0 - f, 0), V(HX1 + f, HY0 - f, FL), V(HX0 - f, HY0 - f, FL)], "fs_plaster", cc, (0, -1, 0), puv)
    mb.quad([V(HX0 - f, HY0 - f, 0), V(HX0 - f, HY1 + f, 0), V(HX0 - f, HY1 + f, FL), V(HX0 - f, HY0 - f, FL)], "fs_plaster", cc, (-1, 0, 0), puv)
    for nm, quad, h in (("vent", None, None),):
        pass
    for xv in (-4.0, -0.3, 2.2):   # foundation vents
        mb.box((xv - 0.15, HY1 + f, 0.15), (xv + 0.15, HY1 + f + 0.005, 0.3), "fs_flat", col("metal_dark"))
    mb.build("exterior_walls", parent=ext)

    # trim -----------------------------------------------------------------------------------------------------
    mb = MB()
    wt = col("wood_ext")
    d = 0.025
    gz = uv_grain(2)
    gx, gy = uv_grain(0), uv_grain(1)
    # ground-floor corner boards
    for (x, y) in ((HX0, HY1), (HX1, HY1), (HX1, HY0), (HX0, HY0)):
        top = GF_TOP if (x, y) != (HX0, HY0) else UP_TOP
        sx = 1 if x == HX1 else -1
        sy = 1 if y == HY1 else -1
        mb.box((min(x, x + sx * d) - (0.12 if sx < 0 else 0) * 0 - (0.0), min(y, y + sy * d) - 0, FL),
               (max(x, x + sx * d), max(y, y + sy * d), top), "fs_wood", wt, gz)
        mb.box((min(x, x - sx * 0.12), min(y, y + sy * d), FL), (max(x, x - sx * 0.12), max(y, y + sy * d), top), "fs_wood", wt, gz)
        mb.box((min(x, x + sx * d), min(y, y - sy * 0.12), FL), (max(x, x + sx * d), max(y, y - sy * 0.12), top), "fs_wood", wt, gz)
    # vertical posts on the street face (beside the breakable wall, the genkan)
    for xv in (X0 - 0.14, -3.05, -1.35):
        mb.box((xv, HY1, FL), (xv + 0.12, HY1 + d, GF_TOP), "fs_wood", wt, gz)
    # mizukiri strip on the foundation top, the band under the eave
    mb.box((HX0 - 0.04, HY1, FL - 0.05), (HX1 + 0.04, HY1 + 0.045, FL), "fs_flat", col("alum_dark"))
    mb.box((HX1, HY0 - 0.04, FL - 0.05), (HX1 + 0.045, HY1 + 0.04, FL), "fs_flat", col("alum_dark"))
    mb.box((HX0 - 0.045, HY0 - 0.04, FL - 0.05), (HX0, HY1 + 0.04, FL), "fs_flat", col("alum_dark"))
    mb.box((HX0 - 0.04, HY0 - 0.045, FL - 0.05), (HX1 + 0.04, HY0, FL), "fs_flat", col("alum_dark"))
    mb.box((HX0, HY1, GF_TOP - 0.16), (X0, HY1 + d, GF_TOP), "fs_wood", wt, gx)
    mb.box((X1, HY1, GF_TOP - 0.16), (HX1, HY1 + d, GF_TOP), "fs_wood", wt, gx)   # (the middle: gash head chunks)
    mb.box((HX1, HY0, GF_TOP - 0.16), (HX1 + d, HY1, GF_TOP), "fs_wood", wt, gy)
    # the floor-line band on the left and back (under the pent)
    mb.box((HX0 - d, HY0, 3.38), (HX0, HY1, 3.52), "fs_wood", wt, gy)
    mb.box((HX0, HY0 - d, 3.38), (HX1, HY0, 3.52), "fs_wood", wt, gx)
    # upper floor: corner boards + posts + top band
    for (x, y, sx, sy) in ((UX0, UY1, -1, 1), (UX1, UY1, 1, 1), (UX1, UY0, 1, -1)):
        mb.box((min(x, x + sx * d), min(y, y - sy * 0.12), z_up0), (max(x, x + sx * d), max(y, y - sy * 0.12), UP_TOP), "fs_wood", wt, gz)
        mb.box((min(x, x - sx * 0.12), min(y, y + sy * d), z_up0), (max(x, x - sx * 0.12), max(y, y + sy * d), UP_TOP), "fs_wood", wt, gz)
    for xv in (-2.0,):   # (the post at x 1.18 rides on a gash chunk)
        mb.box((xv, UY1, z_up0), (xv + 0.12, UY1 + d, UP_TOP), "fs_wood", wt, gz)
    mb.box((UX0, UY1, UP_TOP - 0.18), (UX1, UY1 + d, UP_TOP), "fs_wood", wt, gx)
    mb.box((UX1, UY0, UP_TOP - 0.18), (UX1 + d, UY1, UP_TOP), "fs_wood", wt, gy)
    mb.box((UX0 - d, UY0, UP_TOP - 0.18), (UX0, UY1, UP_TOP), "fs_wood", wt, gy)
    mb.box((UX0, UY0 - d, UP_TOP - 0.18), (UX1, UY0, UP_TOP), "fs_wood", wt, gx)
    for a, b in BAND_SEGS:
        if b <= X0 or a >= UWX1:
            mb.box((a, UY1, 4.95), (b, UY1 + d, 5.05), "fs_wood", wt, gx)
    # futon railing on the lower roof in front of the left upper window
    for xv in [-4.4 + i * 0.44 for i in range(6)]:
        mb.box((xv - 0.015, UY1 + 0.42, 3.86), (xv + 0.015, UY1 + 0.45, 4.85), "fs_flat", col("alum_dark"))
    mb.box((-4.42, UY1 + 0.40, 4.82), (-2.18, UY1 + 0.47, 4.86), "fs_flat", col("alum_dark"))
    mb.box((-4.42, UY1 + 0.41, 4.3), (-2.18, UY1 + 0.46, 4.33), "fs_flat", col("alum_dark"))
    # genkan: step, canopy, lamp, nameplate, the aircon unit on the right
    mb.box((-2.95, HY1, 0), (-1.45, HY1 + 0.6, 0.22), "fs_plaster", col("concrete", 1.05), puv)
    mb.box((-3.1, HY1, 2.62), (-1.3, HY1 + 0.75, 2.7), "fs_flat", col("alum_dark"))
    mb.box((-1.25, HY1, 1.85), (-1.13, HY1 + 0.08, 2.0), "lamp_shade", col("white"))
    mb.box((-3.0, HY1, 1.5), (-2.98 + 0.0, HY1 + 0.03, 1.5), "fs_flat", col("wood_dark"))
    mb.box((-1.15, HY1, 1.4), (-1.0, HY1 + 0.02, 1.6), "fs_flat", col("wood_dark"))
    mb.box((HX1, -2.9, 0.15), (HX1 + 0.3, -2.1, 0.75), "fs_flat", col("aircon"))
    mb.box((HX1 + 0.3, -2.75, 0.25), (HX1 + 0.302, -2.25, 0.65), "fs_flat", col("metal_dark"))
    mb.box((HX1, -2.2, 0.6), (HX1 + 0.08, -2.15, 2.4), "fs_flat", col("aircon", 0.9))
    mb.build("exterior_trim", parent=ext)

    # windows + doors -----------------------------------------------------------------------------------------
    mb = MB()
    window(mb, 'y', 1, HY1, -2.95, -1.45, FL + 0.05, 2.45, lit=True)     # genkan sliding doors (lit frosted)
    window(mb, 'y', 1, HY1, -4.6, -3.55, 1.35, 2.3, grille=True)        # lattice-screened window
    window(mb, 'y', 1, UY1, -4.3, -2.3, 4.35, 5.6)
    # (the two upper front windows over the living room ride on the gash's upper wall chunks: UPPER_WINDOWS)
    window(mb, 'x', 1, UX1, -2.5, -0.9, 4.4, 5.6)
    window(mb, 'x', 1, HX1, -3.4, -3.0, 1.4, 2.3)
    window(mb, 'x', -1, HX0, -2.6, -1.0, 4.4, 5.6)
    window(mb, 'x', -1, HX0, -1.0, 0.2, 1.4, 2.3, grille=True)
    window(mb, 'y', -1, HY0, -4.0, -2.2, 4.4, 5.6, lit=True)
    window(mb, 'y', -1, HY0, 0.2, 2.0, 4.4, 5.6)
    window(mb, 'y', -1, HY0, -1.0, 1.6, FL + 0.1, 2.3)
    mb.build("exterior_windows", parent=ext)

    # roofs ----------------------------------------------------------------------------------------------------
    mb = MB()
    t = 0.09
    k = LR_K
    zf_front = lambda x, y: LR_IN - (y - UY1) * k
    zf_right = lambda x, y: LR_IN - (x - UX1) * k
    ex, ey = HX1 + LR_O, HY1 + LR_O
    # the lean-to's front plane and right plane meet on a hip from (3, 2) to the eave corner
    hipx = UX1 + (ey - UY1)
    front = [(HX0 - 0.6, UY1), (UX1, UY1), (hipx, ey), (HX0 - 0.6, ey)]
    right = [(UX1, HY0 - 0.6), (ex, HY0 - 0.6), (ex, UY1 + (ex - UX1)), (UX1, UY1)]
    LEANTO.update(front=front, right=right, zf_front=zf_front, zf_right=zf_right, t=t, hipx=hipx, ey=ey)
    # the parts outside the gash (the gash's own pieces are gash_chunk_*); cut edges show splintered ends
    f_left = clip(front, (1, 0), X0)
    f_right = clip(front, (-1, 0), -X1)
    r_back = clip(right, (0, 1), GY0)
    r_stub = clip(clip(right, (0, -1), -GY0), (-1, 0), -X1)
    for poly, zf, ed, sd in ((f_left, zf_front, (1, 0, 0), (0, 1, 0)), (f_right, zf_front, (1, 0, 0), (0, 1, 0)),
                             (r_back, zf_right, (0, 1, 0), (1, 0, 0)), (r_stub, zf_right, (0, 1, 0), (1, 0, 0))):
        if poly:
            roof_piece(mb, poly, zf, t, ed, sd, k)
    rnd = random.Random(41)
    y = UY1 + 0.25
    while y < YO - 0.1:        # (members stay inside the walls: the intact eaves look unchanged) purlins of the left part sticking out of the x = X0 cut
        stub_member(mb, zf_front, t, V(X0 - 0.6, y, 0), V(1, 0, 0), 0.6 + rnd.uniform(0.08, 0.35))
        y += 0.45
    y = GY0 + 0.22
    while y < X1 - (UX1 - UY1) - 0.05:   # right-plane rafters sticking out of the x = X1 cut (below the hip)
        stub_member(mb, zf_right, t, V(HX1 - 0.05, y, 0), V(-1, 0, 0), HX1 - 0.05 - X1 + rnd.uniform(0.08, 0.35))
        y += 0.45
    x = UX1 + 0.3
    while x < HX1 - 0.1:       # purlins of the back part sticking out of the y = GY0 cut
        stub_member(mb, zf_right, t, V(x, GY0 - 0.6, 0), V(0, 1, 0), 0.6 + rnd.uniform(0.08, 0.35))
        x += 0.45
    rr = col("roof_ridge")
    hx1 = X1 + 0.0
    mb.beam(V(hx1, hx1 - (UX1 - UY1), zf_front(hx1, hx1 - (UX1 - UY1)) + 0.02), V(hipx, ey, zf_front(hipx, ey) + 0.02),
            0.16, 0.1, "fs_flat", rr)
    mb.beam(V(HX0 - 0.6, UY1 + 0.05, LR_IN + 0.0), V(X0, UY1 + 0.05, LR_IN + 0.0), 0.12, 0.1, "fs_flat", rr)
    mb.beam(V(UX1 + 0.05, HY0 - 0.6, LR_IN), V(UX1 + 0.05, GY0, LR_IN), 0.12, 0.1, "fs_flat", rr)
    # upper hip roof
    ox0, ox1, oy0, oy1 = UX0 - HIP_O, UX1 + HIP_O, UY0 - HIP_O, UY1 + HIP_O
    hy = (oy1 - oy0) / 2
    ry = (oy0 + oy1) / 2
    rx0, rx1 = ox0 + hy, ox1 - hy
    s = (RIDGE - (UP_TOP - 0.31)) / hy
    s = (RIDGE - 6.05) / hy
    roof_slab(mb, [(ox0, oy1), (ox1, oy1), (rx1, ry), (rx0, ry)], lambda x, y: RIDGE - (y - ry) * s, t, (1, 0, 0), (0, 1, 0),
              s, [0])
    roof_slab(mb, [(ox1, oy0), (ox0, oy0), (rx0, ry), (rx1, ry)], lambda x, y: RIDGE - (ry - y) * s, t, (-1, 0, 0),
              (0, -1, 0), s, [0])
    roof_slab(mb, [(ox1, oy1), (ox1, oy0), (rx1, ry)], lambda x, y: RIDGE - (x - rx1) * s, t, (0, -1, 0), (1, 0, 0), s, [0])
    roof_slab(mb, [(ox0, oy0), (ox0, oy1), (rx0, ry)], lambda x, y: RIDGE - (rx0 - x) * s, t, (0, 1, 0), (-1, 0, 0), s, [0])
    ze = RIDGE - hy * s
    mb.beam(V(rx0 - 0.1, ry, RIDGE + 0.04), V(rx1 + 0.1, ry, RIDGE + 0.04), 0.26, 0.18, "fs_flat", rr)
    for (a, b) in (((rx0, ry), (ox0, oy0)), ((rx0, ry), (ox0, oy1)), ((rx1, ry), (ox1, oy0)), ((rx1, ry), (ox1, oy1))):
        mb.beam(V(a[0], a[1], RIDGE + 0.03), V(b[0], b[1], ze + 0.03), 0.2, 0.12, "fs_flat", rr)
    for xe in (rx0 - 0.1, rx1 + 0.1):   # onigawara end blocks
        mb.box((xe - 0.06, ry - 0.16, RIDGE - 0.05), (xe + 0.06, ry + 0.16, RIDGE + 0.3), "fs_flat", rr)
    # wall-top soffit plates (close the gap between wall top and roof underside)
    mb.build("exterior_roof", parent=ext)
    return ext


# --- Build, report, export ---------------------------------------------------------------------------------------
def build():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    make_textures()
    make_materials()
    root = empty("fs_house")
    build_room(root)
    tv = build_tv(root)
    build_chabudai(root)
    for nm in ("cushion_1", "cushion_2"):
        build_cushion(nm, root)
    build_lamp(root)
    build_kitchen(root)
    build_breakable_wall(root)
    build_exterior(root)
    build_breakable_roof(root)
    room = bpy.data.objects["room"]
    build_gash_edges(room)
    build_upper_room(room)
    bpy.context.view_layer.update()
    return root


def godot(p):
    return (round(p.x, 3), round(p.z, 3), round(-p.y, 3))


def tri_report():
    tot = 0
    rows = []
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            o.data.calc_loop_triangles()
            n = len(o.data.loop_triangles)
            tot += n
            rows.append((o.name, n, godot(o.matrix_world.translation)))
    for r in sorted(rows):
        print("  %-18s %5d tris  pivot(godot) %s" % r)
    print("TRIS total", tot)
    return tot


def key_positions():
    print("KEY POSITIONS (Godot, relative to the house origin):")
    rc = V((X0 + X1) / 2, (Y0 + Y1) / 2, TT)
    print("  living room centre (tatami top):", godot(rc), " size X %.2f x Z %.2f, ceiling y %.2f" % (X1 - X0, Y1 - Y0, CEIL))
    for nm, (c, *_r) in CUSH.items():
        print("  %s centre on the tatami: %s, seat top y %.3f, yaw %s deg (Blender Z)" % (nm, godot(c), TT + 0.10, _r[2]))
    print("  tv_screen centre:", godot(TV["screen"]), "size (w, h)", TV["screen_size"], "facing Godot +X")
    print("  lamp hook:", godot(LAMP_HOOK))
    print("  chabudai centre / top:", godot(CHAB), TV["chab_top"])
    print("  breakable wall: interior face Godot z = %.3f, exterior face z = %.3f, x %.2f..%.2f, y %.2f..%.2f; outward = Godot -Z"
          % (-Y1, -YO, X0, X1, FL, CEIL))
    lo, hi = GASH["lo"], GASH["hi"]
    print("  GASH (breakable_roof, %d chunks): Godot x %.2f..%.2f, y %.2f..%.2f, z %.2f..%.2f" %
          (GASH["n"], lo.x, hi.x, lo.z, hi.z, -hi.y, -lo.y))
    print("  gash throw point (impact on the street face, about wall height):", godot(V((X0 + X1) / 2, YO + 0.3, 2.6)))


def export():
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o.type in ('MESH', 'EMPTY'))
    bpy.ops.export_scene.gltf(filepath=GLB, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=False, export_materials='EXPORT', export_normals=True,
                              export_texcoords=True)
    print("SAVED", GLB)


# --- Review sheet ---------------------------------------------------------------------------------------------------
def look_at(cam, eye, target, lens):
    cam.location = eye
    d = (target - eye).normalized()
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.clip_start = 0.05
    cam.data.clip_end = 500


def explode(on):
    rnd = random.Random(3)
    wc = V((X0 + X1) / 2, (Y1 + YO) / 2, (FL + CEIL) / 2)
    for o in bpy.data.objects:
        if o.name.startswith("wall_chunk_"):
            if "rest" not in o:
                o["rest"] = list(o.location)
            rest = Vector(o["rest"])
            if on:
                w = rest + o.parent.matrix_world.translation
                rad = V(w.x - wc.x, 0, w.z - wc.z)
                o.location = rest + rad * 0.35 + V(0, -0.5 - rnd.uniform(0, 0.6), 0)
                o.rotation_euler = (rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), rnd.uniform(-0.3, 0.3))
            else:
                o.location = rest
                o.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()


SHOTS_ROUND1 = [
    # (name, eye, target, lens, lighting "in"/"out"/"both", wall exploded, wall + gash chunks hidden)
    ("tv", V(3.35, 2.65, 1.3), V(-0.85, 0.45, 0.98), 26, "in", False, False),
    ("wall", V(0.15, -0.55, 1.35), V(2.6, 3.88, 1.35), 20, "in", False, False),
    ("street", V(-1.5, 15.5, 1.7), V(0.6, 0.0, 3.6), 32, "out", False, False),
    ("exploded", V(2.0, -0.6, 1.5), V(2.0, 3.6, 1.55), 18, "in", True, False),
]
SHOTS_ROUND2 = [
    ("street", V(-1.5, 15.5, 1.7), V(0.6, 0.0, 3.6), 32, "out", False, False),
    ("street_gash", V(-1.5, 15.5, 1.7), V(0.6, 0.0, 3.6), 32, "out", False, True),
    ("gash_close", V(7.5, 11.0, 5.0), V(2.0, 2.0, 3.0), 28, "both", False, True),
    ("look_up", V(2.0, 1.0, 0.9), V(2.0, 24.0, 8.5), 20, "both", False, True),
]
REF_FIGURE_Y = 24.0   # the stand-in 18 m TSF in the street (render only), 20 m out from the street wall


def ref_figure():
    """a blocky 18 m stand-in figure (render only, never exported)."""
    mb = MB()
    c = col("tv_body", 1.6)
    y = REF_FIGURE_Y
    for sx in (-1, 1):
        mb.box((2.0 + sx * 1.6 - 0.8, y - 0.9, 0), (2.0 + sx * 1.6 + 0.8, y + 0.9, 8.2), "fs_flat", c)      # legs
        mb.box((2.0 + sx * 4.1 - 0.7, y - 0.8, 8.0), (2.0 + sx * 4.1 + 0.7, y + 0.8, 14.8), "fs_flat", c)    # arms
        mb.box((2.0 + sx * 4.1 - 1.2, y - 1.0, 14.0), (2.0 + sx * 4.1 + 1.2, y + 1.0, 15.8), "fs_flat", c)   # shoulders
    mb.box((0.0 - 0.8, y - 1.3, 8.0), (4.0 + 0.8, y + 1.3, 15.4), "fs_flat", c)                              # torso
    mb.box((1.2, y - 0.9, 15.4), (2.8, y + 0.9, 17.0), "fs_flat", c)                                         # head
    mb.box((1.95, y - 0.2, 17.0), (2.05, y + 0.2, 18.0), "fs_flat", col("cush_red"))                          # antenna
    return mb.build("_ref_figure")


def render_sheet(path, shots=None):
    shots = shots or SHOTS_ROUND1
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    W, H = 960, 640
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    try:
        sc.eevee.taa_render_samples = 32
    except Exception:
        pass
    try:
        sc.view_settings.view_transform = 'Standard'
    except TypeError:
        pass
    w = bpy.data.worlds.new("dusk")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    temp = []

    def light(nm, kind, loc, rot, energy, color, size=None):
        ld = bpy.data.lights.new(nm, kind)
        ld.energy = energy
        ld.color = color
        if size and kind == 'AREA':
            ld.size = size[0]
            ld.shape = 'RECTANGLE'
            ld.size_y = size[1]
        if kind == 'POINT':
            ld.shadow_soft_size = 0.15
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        lo.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(lo)
        temp.append(lo)
        return lo
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    temp.append(cam)
    gme = bpy.data.meshes.new("ground")
    gme.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
    g = bpy.data.objects.new("ground", gme)
    sc.collection.objects.link(g)
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.18, 0.18, 1)
    gme.materials.append(gm)
    temp.append(g)
    ext = [o for o in bpy.data.objects if o.name.startswith("exterior_")]
    # interior lights (the cutscene's stand-ins: lamp glow, the shoji's evening light, ambient)
    li = [light("lamp_pt", 'POINT', LAMP_HOOK - V(0, 0, 0.75), (0, 0, 0), 60, (1.0, 0.85, 0.65)),
          light("shoji_area", 'AREA', V(0.65, Y0 + 0.15, 1.45), (-90, 0, 0), 60, (1.0, 0.66, 0.36), (2.8, 1.6)),
          light("fill", 'POINT', V(3.6, 2.8, 2.3), (0, 0, 0), 25, (1.0, 0.9, 0.8))]
    sun = light("sun", 'SUN', V(0, 0, 10), (62, 0, 205), 3.0, (1.0, 0.82, 0.62))
    tiles = []
    d = os.path.dirname(path)
    if shots is SHOTS_ROUND2:
        temp.append(ref_figure())
    breakables = [o for o in bpy.data.objects if o.name.startswith(("wall_chunk_", "gash_chunk_"))]
    for nm, eye, at, lens, mode, exp, gone in shots:
        explode(exp)
        for o in breakables:
            o.hide_render = gone
        inside = mode == "in"
        for o in li:
            o.hide_render = mode == "out"
        sun.hide_render = inside
        bg.inputs[0].default_value = (0.20, 0.17, 0.14, 1) if inside else (0.55, 0.45, 0.40, 1)
        bg.inputs[1].default_value = 0.6 if inside else 1.0
        for o in ext:
            o.hide_render = False
        look_at(cam, eye, at, lens)
        p = os.path.join(d, "_fs_" + nm + ".png")
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(p)
        a = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
        tiles.append(a)
        bpy.data.images.remove(img)
        os.remove(p)
    explode(False)
    for o in breakables:
        o.hide_render = False
    sheet = np.ones((H * 2, W * 2, 4), dtype=np.float32)
    sheet[H:, :W] = tiles[0]
    sheet[H:, W:] = tiles[1]
    sheet[:H, :W] = tiles[2]
    sheet[:H, W:] = tiles[3]
    out = bpy.data.images.new("sheet", W * 2, H * 2, alpha=True)
    out.pixels[:] = sheet.ravel()
    out.filepath_raw = path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)
    for o in temp:
        bpy.data.objects.remove(o)
    print("RENDERED", path)


def main():
    build()
    tri_report()
    key_positions()
    export()
    if RENDER:
        render_sheet(RENDER)
    if ROUND2:
        render_sheet(ROUND2, SHOTS_ROUND2)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND)


if __name__ == "__main__":
    main()
