"""REFUGEE EXTRACTION's civilians, v2 (2026-10-23; scripts/evac_crowd.gd draws them, thousands at once in one
MultiMesh, posed in its vertex shader). The Developer: "the civilians' heads clip / see through, needs a quick fix,
maybe a slight pass to make them look a bit better when zoomed in / close up but don't drag performance".

  blender -b --factory-startup --python tools/blender/civilian_v2.py              build + export (+ the texture)
  blender -b --factory-startup --python tools/blender/civilian_v2.py -- render <dir>   ...and check renders

The old figure (GDScript boxes, 132 triangles) was wound inside out (counter-clockwise from outside: Godot's back
faces), so with the shader's cull_back the near side of every box was culled and you looked through the head at the
inside of its far walls and the hair box. These are modelled here, wound outward.

THE FIGURE (near, ~150 triangles): a 1.65 m adult. A six-sided head (a ridge down the face for the nose, a narrow
chin, the crown domed to a point) with the face, brows, ears and hairline painted; a two-band torso (hips, chest,
sloped shoulders); four-sided legs and arms; shoes; hands. Two optional pieces the shader folds away per figure:
long hair down the back, a skirt, and a rucksack (refugees carry what they can). FAR (~50): four-sided boxes, the same
texture, for past NEAR_D (evac_crowd.gd).

Per vertex, for the shader (UV2, read by Godot exactly): x = part + 8 * region; y = the limb's pivot height.
  part   0 body / head, 1 left leg, 2 right leg, 3 left arm, 4 right arm, 5 long hair, 6 rucksack, 7 skirt
  region 0 skin, 1 hair, 2 top, 3 bottom (trousers / skirt), 4 shoes, 5 bag
UV: the atlas (assets/civilians/civilian_tex.png, 256 x 128, linear): R the shading (0.5 = none), G a mask for the
region's second colour (hair on the head, the top's colour on the legs: a dress, a long coat; the shirt under a
jacket), B a skin mask (short sleeves, bare legs under a skirt, the neck). Per-figure styles shift the torso, leg and
arm cells sideways (evac_crowd.gd's shader).
Out: assets/civilians/civilian_v2.glb (civ_near, civ_far), assets/civilians/civilian_tex.png,
assets/civilians/src/civilian_v2.blend.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "civilians")
GLB = os.path.join(OUT, "civilian_v2.glb")
TEX = os.path.join(OUT, "civilian_tex.png")
BLEND = os.path.join(OUT, "src", "civilian_v2.blend")
TW, TH = 256, 128

# --- the atlas cells, in pixels (x0, y0, x1, y1), y down -------------------------------------------------------------
HEAD = (0, 0, 64, 64)
HAIR = (34, 66, 46, 78)       # the crown, long hair: all hair
FLAT = (50, 66, 62, 78)       # plain: hands, shoes, caps
BAG = (32, 80, 64, 112)
TORSO = [(64 + 48 * i, 0, 64 + 48 * (i + 1), 64) for i in range(4)]   # shirt, jacket, sweater, anorak
LEGS = [(64 + 32 * i, 64, 64 + 32 * (i + 1), 128) for i in range(4)]  # trousers, skirt, long coat, turn-ups
ARMS = [(0, 64, 16, 128), (16, 64, 32, 128)]                           # long sleeves, short sleeves
# (the shader's style shifts: torso 48 px, legs 32 px, arms 16 px)


def cell_uv(c, inset=0.75):
    """A cell's (u0, v0, u1, v1), pulled in by inset pixels (no bleed from the next cell across a seam)."""
    return ((c[0] + inset) / TW, (c[1] + inset) / TH, (c[2] - inset) / TW, (c[3] - inset) / TH)


def mid(c):
    return ((c[0] + c[2]) * 0.5 / TW, (c[1] + c[3]) * 0.5 / TH)


def U2(part, region, pivot=0.0):
    return (float(part + 8 * region), pivot)


def ring_us(n):
    return [k / n for k in range(n + 1)]


# --- the near figure -------------------------------------------------------------------------------------------------

# (four-sided pieces, ring phase 0.5: faces right, back, left, front; mapped with the front centred on u 0.5)
FUS4 = [(0.625, 0.875), (0.875, 1.0), (0.125, 0.375), (0.375, 0.625)]
LIMB4 = [(k / 4, (k + 1) / 4) for k in range(4)]


def head(m, far=False):
    if far:
        rs = [L.ring(1.405, 0.085, 0.095, 4, 0.5), L.ring(1.62, 0.09, 0.1, 4, 0.5)]
        L.loft(m, rs, None, [0.0, 1.0], cell_uv(HEAD), U2(0, 0), smooth=False, cap_top=("flat", mid(HAIR)), fus=FUS4)
        return
    n = 6
    rs = [L.ring(1.405, 0.058, 0.066, n),                      # the chin / jaw underside
          L.ring(1.5, 0.086, 0.096, n, front_bulge=1.06),      # cheekbones
          L.ring(1.605, 0.092, 0.104, n, cz=0.006)]            # the crown's rim (the hair's fullness at the back)
    _loft_seam(m, rs, n, [0.0, 0.43, 0.9], cell_uv(HEAD), U2(0, 0))
    # (the domed crown; no chin underside: it sits on the collar, and the camera is above)
    L.loft(m, [rs[-1]], None, [0], cell_uv(HEAD), U2(0, 0), cap_top=(V(0.0, 1.648, 0.014), mid(HAIR)))


def _loft_seam(m, rs, n, vs, cell, uv2, smooth=True):
    """A loft round from the BACK seam: ring point k is at angle k/n from the front, its u = 0.5 + k/n (wrapped),
    the face at u 0.5, the seam behind (u 0 / 1)."""
    u0, v0, u1, v1 = cell
    U = lambda u, v: (u0 + (u1 - u0) * u, v1 - (v1 - v0) * v)
    for j in range(len(rs) - 1):
        a, b = rs[j], rs[j + 1]
        for k in range(n):
            k1 = (k + 1) % n
            ua = (0.5 + k / n) % 1.0
            ub = (0.5 + (k + 1) / n)
            ub = ub if ub <= 1.0 + 1e-9 else ub - 1.0
            if ua > ub:  # (this face crosses the seam: its far side is u 1)
                ub = 1.0
            if abs(ua - 1.0) < 1e-9:
                ua = 0.0
            pts = [a[k], b[k], b[k1], a[k1]]
            uvs = [U(ua, vs[j]), U(ua, vs[j + 1]), U(ub, vs[j + 1]), U(ub, vs[j])]
            m.face(pts, uvs, uv2, (1, 1, 1), smooth)


def torso(m, far=False):
    if far:
        rs = [L.ring(0.8, 0.17, 0.105, 4, 0.5), L.ring(1.4, 0.18, 0.1, 4, 0.5)]
        L.loft(m, rs, None, [0.0, 1.0], cell_uv(TORSO[0]), U2(0, 2), smooth=False, fus=FUS4,
               cap_top=("flat", ((TORSO[0][0] + 10) / TW, 8 / TH)))
        return
    n = 6
    rs = [L.ring(0.8, 0.168, 0.1, n),                       # the hips
          L.ring(1.24, 0.19, 0.112, n, front_bulge=1.08),   # the chest
          L.ring(1.405, 0.162, 0.088, n)]                   # sloped shoulders, round the neck
    _loft_seam(m, rs, n, [0.0, 0.72, 1.0], cell_uv(TORSO[0]), U2(0, 2))
    t = TORSO[0]
    L.loft(m, [rs[-1]], None, [0], cell_uv(t), U2(0, 2), cap_top=("flat", ((t[0] + 10) / TW, (t[1] + 8) / TH)))


def limb(m, part, region, cell, x, y0, y1, w0, d0, w1, d1, pivot, far=False, cap_bottom=False, z=0.0, cap_uv=None):
    """A four-sided limb from y0 (bottom: w0 x d0) up to y1 (w1 x d1) at x."""
    rs = [L.ring(y0, w0, d0, 4, 0.5, cx=x, cz=z), L.ring(y1, w1, d1, 4, 0.5, cx=x, cz=z)]
    L.loft(m, rs, None, [0.0, 1.0], cell_uv(cell), U2(part, region, pivot), smooth=False, fus=LIMB4,
           cap_bottom=("flat", cap_uv or mid(FLAT)) if cap_bottom else None)


def figure(far=False):
    m = L.Model("civ_far" if far else "civ_near")
    head(m, far)
    torso(m, far)
    for s in (-1.0, 1.0):
        leg = 1 if s < 0 else 2
        arm = 3 if s < 0 else 4
        if far:
            limb(m, leg, 3, LEGS[0], s * 0.085, 0.0, 0.84, 0.07, 0.08, 0.075, 0.085, 0.84, far=True)
            limb(m, arm, 2, ARMS[0], s * 0.205, 0.84, 1.38, 0.04, 0.045, 0.05, 0.055, 1.34, far=True)
            continue
        # A leg (hip to ankle, the knee's taper) and a shoe: a wedge, toe forward, its sole not drawn.
        limb(m, leg, 3, LEGS[0], s * 0.088, 0.085, 0.84, 0.052, 0.058, 0.078, 0.086, 0.84)
        sx = s * 0.088
        L.hexa(m, [V(sx - 0.058, 0.0, -0.17), V(sx + 0.058, 0.0, -0.17), V(sx - 0.05, 0.055, -0.15), V(sx + 0.05, 0.055, -0.15),
                   V(sx - 0.058, 0.0, 0.07), V(sx + 0.058, 0.0, 0.07), V(sx - 0.055, 0.11, 0.06), V(sx + 0.055, 0.11, 0.06)],
               uv=mid(FLAT), uv2=U2(leg, 4, 0.84), skip=("bottom",))
        # An arm (shoulder to wrist, a little forward of the side seam) and a hand (closed, a slight taper).
        limb(m, arm, 2, ARMS[0], s * 0.205, 0.86, 1.39, 0.04, 0.045, 0.054, 0.06, 1.34, z=0.005)
        limb(m, arm, 0, FLAT, s * 0.205, 0.75, 0.865, 0.036, 0.045, 0.04, 0.042, 1.34, cap_bottom=True, z=-0.005)
    if not far:
        # Long hair down the back (folded away unless the style has it): a bent panel from the crown to the shoulders.
        hp = [V(-0.085, 1.6, 0.085), V(0.085, 1.6, 0.085), V(0.1, 1.42, 0.115), V(-0.1, 1.42, 0.115), V(0.11, 1.3, 0.1), V(-0.11, 1.3, 0.1)]
        hu = mid(HAIR)
        m.face([hp[0], hp[3], hp[2], hp[1]], [hu] * 4, U2(5, 1))
        m.face([hp[3], hp[5], hp[4], hp[2]], [hu] * 4, U2(5, 1))
        # A skirt (folded away unless the legs' style is the skirt): a flared six-sided tube, hips to the knee, in the
        # bottom colour (the legs' skirt cell, shifted there by the shader like the legs).
        rs = [L.ring(0.455, 0.2, 0.145, 6), L.ring(0.845, 0.172, 0.108, 6)]
        _loft_seam(m, rs, 6, [0.56, 1.0], cell_uv(LEGS[0]), U2(7, 3), smooth=True)
        # A rucksack (folded away unless the figure carries one): five faces on the back, its straps painted.
        b = BAG
        bu = lambda px, py: ((b[0] + px) / TW, (b[1] + py) / TH)
        L.box(m, (0.0, 1.13, 0.175), (0.27, 0.36, 0.13), uv=bu(16, 16), uv2=U2(6, 5), skip=("-z",),
              uvs={"+z": [bu(2, 30), bu(30, 30), bu(30, 2), bu(2, 2)]})
    return m


# --- the atlas -------------------------------------------------------------------------------------------------------

def paint():
    px = [(0.5, 0.0, 0.0, 1.0)] * (TW * TH)

    def put(x, y, r=None, g=None, b=None):
        if 0 <= x < TW and 0 <= y < TH:
            o = px[y * TW + x]
            px[y * TW + x] = (o[0] if r is None else r, o[1] if g is None else g, o[2] if b is None else b, 1.0)

    def rect(x0, y0, x1, y1, **kw):
        for y in range(int(y0), int(y1)):
            for x in range(int(x0), int(x1)):
                put(x, y, **kw)

    def shade(x0, y0, x1, y1, f):
        """R = f(u, v) over a cell (u, v 0..1 across it, v down)."""
        for y in range(int(y0), int(y1)):
            for x in range(int(x0), int(x1)):
                u = (x + 0.5 - x0) / (x1 - x0)
                v = (y + 0.5 - y0) / (y1 - y0)
                put(x, y, r=max(0.0, min(1.0, f(u, v))))

    def noise(x, y, k=1.0):
        h = math.sin(x * 12.9898 + y * 78.233) * 43758.5453
        return (h - math.floor(h) - 0.5) * k

    # HEAD (64 x 64): u round from the back seam (the face at 0.5), v from the crown's rim (top) to the chin.
    x0, y0, x1, y1 = HEAD
    shade(x0, y0, x1, y1, lambda u, v: 0.5 + 0.05 * (v - 0.6) * -1 + noise(u * 64, v * 64, 0.02))
    for y in range(y0, y1):
        for x in range(x0, x1):
            u = (x + 0.5) / 64
            v = (y + 0.5) / 64
            fu = abs(u - 0.5)  # 0 at the nose line
            # hairline: low on the back and sides, a fringe on the brow, a parting's shape
            line = 0.24 + 0.5 * min(1.0, max(0.0, (fu - 0.16) / 0.18)) + 0.03 * math.sin(u * 40.0)
            if v < line:
                put(x, y, g=1.0, r=0.5 + noise(x, y, 0.16) + (0.06 if (x + y) % 5 == 0 else 0.0))
            # the jaw's shade, under the cheekbones, and the chin
            if v > 0.78:
                put(x, y, r=0.42 + noise(x, y, 0.02))
    # eyes (dark, a white glint), brows (hair), the nose's shade, the mouth, the ears
    for s in (-1, 1):
        ex = 32 + s * 5
        rect(ex - 2, 27, ex + 2, 30, r=0.12)
        put(ex + (1 if s > 0 else -2), 27, r=0.75)
        rect(ex - 3, 23, ex + 3, 25, g=1.0, r=0.4)
        ax = 32 + s * 16
        rect(ax - 2, 26, ax + 2, 36, r=0.42, g=0.0)
        rect(ax - 1, 28, ax + 1, 34, r=0.58)
    rect(31, 30, 33, 38, r=0.44)   # the nose's shade
    rect(30, 38, 34, 39, r=0.34)   # under it
    rect(29, 45, 35, 46, r=0.3)    # the mouth
    rect(30, 46, 34, 47, r=0.46)   # the lower lip
    rect(28, 54, 36, 56, r=0.4)    # under the chin
    # HAIR / FLAT / BAG
    rect(*HAIR, g=1.0)
    shade(*HAIR, lambda u, v: 0.5 + noise(u * 13, v * 17, 0.18))
    rect(*FLAT, r=0.5)
    x0, y0, x1, y1 = BAG
    shade(x0, y0, x1, y1, lambda u, v: 0.52 + noise(u * 32, v * 32, 0.04))
    rect(x0 + 2, y0 + 2, x1 - 2, y0 + 5, r=0.36)                       # the lid's seam
    rect(x0 + 8, y0 + 14, x1 - 8, y0 + 26, r=0.44)                     # the pocket
    rect(x0 + 8, y0 + 14, x1 - 8, y0 + 15, r=0.65)
    # TORSO styles (48 x 64): u round from the back seam (the front at 0.5), v the shoulders (top) to the hips.
    styles = ["shirt", "jacket", "sweater", "anorak"]
    for i, (x0, y0, x1, y1) in enumerate(TORSO):
        st = styles[i]

        def base(u, v, st=st):
            r = 0.5 + 0.06 * math.sin(u * math.tau * 3 + v * 4) * (0.6 if st != "sweater" else 0.2)
            r -= 0.08 * max(0.0, v - 0.85) / 0.15  # (the hem's shade)
            r += 0.05 * (1.0 - v) * (0.5 - abs(u - 0.5))  # (the light on the chest)
            return r
        shade(x0, y0, x1, y1, base)
        cx = (x0 + x1) // 2
        if st == "shirt":
            # collar points, a button placket, a belt at the hips (dark)
            for k in range(5):
                rect(cx - 5 + k, y0 + k, cx - 4 + k, y0 + k + 1, r=0.72)
                rect(cx + 4 - k, y0 + k, cx + 5 - k, y0 + k + 1, r=0.72)
            rect(cx - 2, y0, cx + 2, y0 + 3, b=1.0)  # (the neck: skin)
            rect(cx, y0 + 5, cx + 1, y1 - 6, r=0.4)
            for k in range(5):
                put(cx, y0 + 10 + k * 9, r=0.78)
            rect(x0, y1 - 6, x1, y1 - 4, r=0.18)
        elif st == "jacket":
            # lapels into a V (the shirt under it: G = shirt colour), buttons, pockets
            for y in range(y0, y0 + 24):
                w = max(0, int((24 - (y - y0)) * 0.3))
                rect(cx - w, y, cx + w + 1, y + 1, g=1.0, r=0.55)
                put(cx - w - 1, y, r=0.32)
                put(cx + w + 1, y, r=0.32)
            rect(cx - 1, y0, cx + 2, y0 + 3, b=1.0)
            rect(cx - 1, y0 + 4, cx + 2, y0 + 20, r=0.4)  # (a tie)
            for k in range(3):
                put(cx + 2, y0 + 28 + k * 8, r=0.25)
            rect(cx - 14, y0 + 44, cx - 6, y0 + 45, r=0.3)
            rect(cx + 6, y0 + 44, cx + 14, y0 + 45, r=0.3)
            rect(cx, y0 + 26, cx + 1, y1, r=0.35)
        elif st == "sweater":
            rect(cx - 4, y0, cx + 4, y0 + 3, r=0.38)          # the round neck's rib
            rect(cx - 2, y0, cx + 2, y0 + 2, b=1.0)
            rect(x0, y0 + 20, x1, y0 + 26, r=0.68)            # a band across the chest
            rect(x0, y0 + 22, x1, y0 + 24, r=0.32)
            for x in range(x0, x1, 2):
                rect(x, y1 - 7, x + 1, y1, r=0.4)               # the ribbed hem
        else:  # anorak: zip, a hood rolled at the back, a drawstring hem, pockets
            rect(cx, y0, cx + 1, y1, r=0.28)
            rect(x0, y0, x0 + 9, y0 + 8, r=0.4)
            rect(x1 - 9, y0, x1, y0 + 8, r=0.4)
            rect(x0, y0, x0 + 9, y0 + 2, r=0.62)
            rect(x1 - 9, y0, x1, y0 + 2, r=0.62)
            rect(x0, y1 - 5, x1, y1 - 3, r=0.35)
            rect(cx - 13, y0 + 34, cx - 4, y0 + 42, r=0.42)
            rect(cx + 5, y0 + 34, cx + 14, y0 + 42, r=0.42)
    # LEG styles (32 x 64): u round (4 sides: front 0.25..0.5? the far / near legs' first side faces the front-left),
    # v hip (top) to ankle (bottom).
    for i, (x0, y0, x1, y1) in enumerate(LEGS):
        shade(x0, y0, x1, y1, lambda u, v: 0.5 + 0.06 * math.sin(v * 9.0 + u * 2) * 0.5 - 0.08 * max(0.0, v - 0.9) / 0.1)
        if i == 0:  # trousers: the front crease, the knee
            for x in (x0 + 4, x0 + 12, x0 + 20, x0 + 28):
                rect(x, y0, x + 1, y1, r=0.43)
            rect(x0, y0 + 28, x1, y0 + 30, r=0.44)
        elif i == 1:  # a skirt to the knee (its own piece, mapped on these top rows), bare legs below
            for x in range(x0, x1, 4):
                rect(x, y0 + 4, x + 1, y0 + 28, r=0.4)  # pleats
            rect(x0, y0 + 26, x1, y0 + 28, r=0.36)      # the hem
            rect(x0, y0 + 28, x1, y1, b=1.0, r=0.52)
        elif i == 2:  # a long coat over trousers, its hem below the knee
            rect(x0, y0, x1, y0 + 40, g=1.0)
            rect(x0, y0 + 39, x1, y0 + 41, r=0.3)
            rect(x0 + 6, y0, x0 + 7, y0 + 40, r=0.35)
        else:  # trousers with turn-ups and pockets
            rect(x0, y1 - 7, x1, y1 - 4, r=0.62)
            rect(x0, y1 - 4, x1, y1 - 3, r=0.3)
            rect(x0 + 2, y0 + 2, x0 + 7, y0 + 10, r=0.4)
            rect(x1 - 7, y0 + 2, x1 - 2, y0 + 10, r=0.4)
    # ARM styles (16 x 64): v shoulder (top) to wrist (bottom). Short sleeves: skin below the elbow-ish.
    for i, (x0, y0, x1, y1) in enumerate(ARMS):
        shade(x0, y0, x1, y1, lambda u, v: 0.5 + 0.06 * math.sin(v * 12.0) * 0.5 - 0.06 * max(0.0, v - 0.9) / 0.1)
        rect(x0, y1 - 4, x1, y1 - 2, r=0.38)  # (a cuff)
        if i == 1:
            rect(x0, y0 + 24, x1, y1, b=1.0, r=0.5)
            rect(x0, y0 + 22, x1, y0 + 24, r=0.38)
    return px


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    L.reset_scene()
    near = figure(False).build(sharp_deg=70)
    far = figure(True).build(sharp_deg=70)
    print("CIVILIAN near %d tris, far %d" % (sum(len(p.vertices) - 2 for p in near.data.polygons),
                                             sum(len(p.vertices) - 2 for p in far.data.polygons)))
    L.save_png(TEX, paint(), TW, TH)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    gd = os.path.join(os.path.dirname(BLEND), ".gdignore")
    if not os.path.exists(gd):
        open(gd, "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    L.export([near, far], GLB)
    print("CIVILIAN wrote", GLB, TEX)


main()
