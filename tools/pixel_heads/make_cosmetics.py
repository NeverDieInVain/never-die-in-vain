"""Builds the WARDROBE's pixel art (data/cosmetics.json, scripts/cosmetics.gd) with make_heads.py's ray-traced
SDF pipeline, so the cosmetics are drawn exactly like the heads they sit on:

  * assets/sprites/pilot_hair_cos.png   the cosmetic HAIRSTYLES: whole human head rows (women + men), the same
                                        cell layout and palette slots as pilot_heads.png (20 cells per row).
  * assets/sprites/pilot_cosmetics.png  the head-attached OVERLAYS (hats, eyewear, face, headphones, the halo):
                                        one ENTRY per item x head CLASS (CLASSES: the human head and each meme
                                        head, so a hat sits right on a frog, a doge, a wojak...), 5 cells per
                                        entry (one per direction, like the heads' dirs), CW x CH each, the neck
                                        point at CANCHOR. Each item is ray-traced together with its class's head
                                        (the head occludes it), and only the item's own pixels are kept, with an
                                        outline on the silhouette and a brim shade over the head under a hat.
                                        Pixels: palette INDEX * 8 in L (COS palette below, recoloured live by
                                        shaders/pixel_cosmetic.gdshader), A = 255; a hat with "clip" also marks the
                                        head pixels above its band (A = 128, no colour): the head shader drops
                                        them, so hair never pokes through a cap.
  * data/cosmetics_atlas.json           where everything is: overlay entry index per item and class, hair rows.

  python tools/pixel_heads/make_cosmetics.py [--jobs N] [--preview] [--only id,id] [--classes human,frog]

(Pillow only. --preview writes shots/cosmetics_preview*.png: every item on every head, coloured.)
"""
import json
import math
import os
import sys
from multiprocessing import Pool

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_heads as mh  # noqa: E402
from make_heads import ellip, smin, capsule, chain, rbox, Model  # noqa: E402

CW, CH = 48, 56
CANCHOR = (24, 50)        # 12 px more headroom than a head cell (crowns, top hats, the halo)
COLS = 20                 # cells per atlas row (4 entries of 5 directions)
OVER_OUT = "assets/sprites/pilot_cosmetics.png"
HAIR_OUT = "assets/sprites/pilot_hair_cos.png"
INDEX_OUT = "data/cosmetics_atlas.json"
CATALOGUE = "data/cosmetics.json"
CLASSES = ["human", "frog", "apu", "peepo", "wojak", "doge", "chad"]  # (Cosmetics.head_class: doomer -> wojak)

# --- the COS palette (keep in sync with shaders/pixel_cosmetic.gdshader) ---
EMPTY, LINE, OUTER = 0, 1, 2
A_HI, A, A_SH, B_HI, B, B_SH = 3, 4, 5, 6, 7, 8
GOLD_HI, GOLD, GOLD_SH, METAL_HI, METAL, METAL_SH = 9, 10, 11, 12, 13, 14
WHITE, WHITE_SH, BLACK, BLACK_HI = 15, 16, 17, 18
GLOW, GLOW_HI, LENS, LENS_HI = 19, 20, 21, 22
SKIN, SKIN_SH, HAIR, HAIR_SH = 23, 24, 25, 26
GEM, GEM_HI, SHADE, GEM2 = 27, 28, 29, 30
CLIP = -1

CRAMPS = {
    "a": (A_HI, A, A_SH), "b": (B_HI, B, B_SH), "gold": (GOLD_HI, GOLD, GOLD_SH), "metal": (METAL_HI, METAL, METAL_SH),
    "white": (WHITE, WHITE, WHITE_SH), "black": (BLACK_HI, BLACK, BLACK), "glow": (GLOW_HI, GLOW, GLOW),
    "lens": (LENS_HI, LENS, LENS), "cskin": (SKIN, SKIN, SKIN_SH), "chair": (HAIR, HAIR, HAIR_SH), "gem": (GEM_HI, GEM, GEM),
    "gem2": (GEM2, GEM2, GEM2), "a_flat": (A, A, A), "b_flat": (B, B, B), "black_flat": (BLACK, BLACK, BLACK),
    "glow_flat": (GLOW, GLOW, GLOW),
}


# ------------------------------------------------------------------ head classes (the fit)
def ref_model(cls):
    if cls == "human":
        m = mh.human(False, "ponytail", False)
        mh._drop(m, "tail", "tie")
        return m
    return mh.meme(cls)


DOMES = {  # (centre, radii) of the part of the head a hat wraps, and the brim line (y at the front)
    "human": ((0.0, 2.0, -0.6), (12.6, 13.0, 12.1), 5.0),
    "frog": ((0.0, 0.2, -3.4), (12.2, 9.2, 9.2), 4.6),
    "apu": ((0.0, 0.0, -3.6), (12.0, 9.0, 9.2), 4.2),
    "peepo": ((0.0, 3.0, -0.6), (11.4, 10.6, 10.6), 7.2),
    "wojak": ((0.0, 2.6, -0.3), (11.0, 13.4, 11.0), 6.2),
    "doge": ((0.0, 1.2, -0.6), (11.6, 10.0, 10.4), 4.8),
    "chad": ((0.0, 3.0, -0.4), (11.8, 11.8, 11.6), 5.4),
}
EYES = {"human": (4.7, -5.1), "frog": (5.4, 4.6), "apu": (5.4, 2.6), "peepo": (4.8, 1.4), "wojak": (4.2, -0.6),
        "doge": (4.6, 1.6), "chad": (4.4, 0.6)}
MOUTHS = {"human": -10.4, "frog": -8.6, "apu": -6.8, "peepo": -8.0, "wojak": -8.0, "doge": -6.8, "chad": -8.8}


def zsurf(model, x, y, z0=30.0):
    z = z0
    for _ in range(300):
        d = model.sdf(x, y, z)
        if d < 0.03:
            return z
        z -= max(d * 0.8, 0.05)
        if z < -30:
            break
    return 0.0


def zback(model, x, y, z0=-30.0):
    """Head-space z of the back of the head behind (x, y)."""
    z = z0
    for _ in range(300):
        d = model.sdf(x, y, z)
        if d < 0.03:
            return z
        z += max(d * 0.8, 0.05)
        if z > 30:
            break
    return 0.0


class Fit:
    def __init__(self, cls):
        self.cls = cls
        self.ref = ref_model(cls)
        c, r, brim = DOMES[cls]
        self.c, self.r, self.brim = c, r, brim
        self.top = c[1] + r[1]
        self.k = r[0] / 12.6
        ex, ey = EYES[cls]
        self.ex, self.ey = ex, ey
        self.ez = max(zsurf(self.ref, ex, ey), zsurf(self.ref, -ex, ey))
        self.my = MOUTHS[cls]
        self.mz = zsurf(self.ref, 0.0, self.my)
        # the ear: the head's side at the eye line, a little behind the face
        x = 25.0
        for _ in range(300):
            d = self.ref.sdf(x, min(ey + 0.5, c[1] + 1.0), c[2] - 1.0)
            if d < 0.03:
                break
            x -= max(d * 0.8, 0.05)
        self.ax = x
        self.ay = min(ey + 0.5, c[1] + 1.0)
        self.az = c[2] - 1.0

    def dome(self, x, y, z, g=0.0, gy=None):
        c, r = self.c, self.r
        gy = g if gy is None else gy
        return ellip(x - c[0], y - c[1], z - c[2], r[0] + g, r[1] + gy, r[2] + g)

    def on_face(self, x, y, lift=0.25):
        """Head-space z of the face surface in front of (x, y), lifted a little."""
        return zsurf(self.ref, x, y) + lift


def shell(f, g0, g1, ylo=None, yhi=None):
    """A layer over the dome between growths g0..g1, optionally only between heights."""
    def d(x, y, z):
        o = max(f.dome(x, y, z, g1), -f.dome(x, y, z, g0))
        if ylo is not None:
            o = max(o, ylo(z) - y if callable(ylo) else ylo - y)
        if yhi is not None:
            o = max(o, y - (yhi(z) if callable(yhi) else yhi))
        return o
    return d


# The frog and apu wear their eyes on top: a band at the usual brim line sits behind the bulges (invisible from the
# front), so their bands go higher and hug the whole head, bulges and all (the Rambo look).
BAND_HUG = {"frog": 7.4, "apu": 6.8}


def hug_band(f, lo, hi, g=0.9):
    """A band hugging the class's whole head surface (f.ref) between heights lo(z)..hi(z)."""
    def d(x, y, z):
        e = f.ref.sdf(x, y, z)
        return max(e - g, -e - 0.6, lo(z) - y, y - hi(z))
    return d


def slab_on_face(f, pts, r, lift=0.3):
    """A capsule chain laid on the face surface through head-space (x, y) points."""
    p3 = [(x, y, f.on_face(x, y, lift)) for x, y in pts]
    return lambda x, y, z: chain(x, y, z, p3, r, r)


# ------------------------------------------------------------------ the items (head space; +z = the face)
def s_forage(f):
    c, t, k = f.c, f.top, f.k
    zc = c[2] + 0.4
    def cap(x, y, z):
        return max(ellip(x - 0.8 * k, y - (t - 1.6), z - zc, 7.4 * k, 4.0, f.r[2] * 0.86), (t - 3.6) - y)
    def crease(x, y, z):
        return max(cap(x, y, z) - 0.12, abs(x - 0.8 * k) - 0.5, (t + 0.6) - y)
    return [("cap", cap, "a"), ("crease", crease, "b"),
            ("badge", lambda x, y, z: ellip(x - 3.6 * k, y - (t - 1.6), z - (zc + f.r[2] * 0.62), 1.1, 1.2, 0.8), "gold")]


def s_beanie(f):
    b = f.brim
    def lo(z):
        return b - 0.8 - (0.12 * -z if z < 0 else 0.0)
    return [("crown", shell(f, -3.0, 1.1, lo), "a"),
            ("cuff", shell(f, -3.0, 1.8, lo, lambda z: lo(z) + 3.0), "b")]


def s_ballcap(f):
    b, c, r = f.brim, f.c, f.r
    def lo(z):
        return b - 0.3 - (0.1 * -z if z < 0 else 0.0)
    def visor(x, y, z):
        yv = b - 0.2 - 0.25 * max(z - (c[2] + r[2] * 0.55), 0.0)
        s = abs(y - yv) - 0.6
        disk = math.sqrt(x * x + ((z - c[2] - 2.0) * 1.05) ** 2) - (r[0] * 0.92 + 4.4)
        return max(s, disk, (c[2] + r[2] * 0.45) - z, abs(x) - r[0] * 0.78)
    return [("crown", shell(f, -3.0, 0.9, lo), "a"), ("visor", visor, "b"),
            ("button", lambda x, y, z: ellip(x - c[0], y - (f.top + 0.7), z - c[2], 1.3, 0.8, 1.3), "b")]


def s_bandana(f):
    b = BAND_HUG.get(f.cls, f.brim)
    mk = hug_band if f.cls in BAND_HUG else (lambda f_, lo, hi: shell(f_, -2.5, 0.9, lo, hi))
    band = mk(f, lambda z: b - 1.4 - 0.08 * max(-z, 0), lambda z: b + 2.2 - 0.08 * max(-z, 0))
    yk = b - 1.6
    zb = zback(f.ref, 1.5, yk) - 0.4 if f.cls in BAND_HUG else f.c[2] - f.r[2] - 0.4
    knot = lambda x, y, z: ellip(x - 1.5, y - yk, z - zb, 1.8, 1.6, 1.4)
    tails = lambda x, y, z: min(capsule(x, y, z, (1.5, yk, zb), (4.5, yk - 6.0, zb - 1.6), 1.5, 0.7),
                                capsule(x, y, z, (1.5, yk, zb), (-0.8, yk - 6.6, zb - 1.4), 1.5, 0.7))
    dots = lambda x, y, z: max(band(x, y, z) - 0.15, abs(math.sin(x * 0.9) * math.sin(y * 1.4 + z * 0.4)) - 0.25)
    return [("band", band, "a"), ("dots", dots, "b"), ("knot", knot, "a"), ("tails", tails, "a")]


def s_beret(f):
    c, r, b, t = f.c, f.r, f.brim, f.top
    def puff(x, y, z):
        d = ellip(x - (c[0] + 2.4 * f.k), y - (t - 2.4), z - (c[2] - 0.4), r[0] * 1.06, 4.4, r[2] * 1.02)
        return max(d, (b + 0.6 - 0.1 * max(-z, 0)) - y)
    band = shell(f, -3.0, 1.0, lambda z: b + 0.2 - 0.1 * max(-z, 0), lambda z: b + 1.6 - 0.1 * max(-z, 0))
    return [("puff", puff, "a"), ("band", band, "a"),
            ("badge", lambda x, y, z: ellip(x + 4.0 * f.k, y - (b + 2.2), z - (c[2] + f.r[2] * 0.86), 1.3, 1.5, 0.9), "b"),
            ("stalk", lambda x, y, z: capsule(x, y, z, (c[0] + 2.4 * f.k, t + 1.6, c[2]), (c[0] + 2.8 * f.k, t + 3.0, c[2] - 0.4), 0.7, 0.5), "a")]


def s_helmet(f):
    b = f.brim
    def rim(z):
        return b - 3.6 + (0.18 * z if z > 0 else 0.3 * z)
    def sh(x, y, z):
        return max(f.dome(x, y, z, 1.4), rim(z) - y)
    def flare(x, y, z):
        return max(f.dome(x, y, z, 2.2, 1.2), abs(y - rim(z) - 0.55) - 0.6)
    def strap(x, y, z):  # the cover's elastic band round the shell
        return max(f.dome(x, y, z, 1.75), -f.dome(x, y, z, 0.0), abs(y - rim(z) - 3.6) - 0.65)
    return [("shell", sh, "a"), ("flare", flare, "a"), ("strap", strap, "b")]


def s_aviator(f):
    b, c, r = f.brim, f.c, f.r
    def lo(z):
        return b - 2.0 + (0.0 if z > 0 else 0.2 * z)
    flaps = lambda x, y, z: max(f.dome(x, y, z, 1.4), abs(x) - r[0] - 2.0, r[0] * 0.55 - abs(x), y - (b - 1.0), (f.ey - 4.5) - y,
                                z - (c[2] + 3.0), (c[2] - 5.0) - z)
    gy = b + 2.4
    gz = f.on_face(0.0, gy, 0.0) if f.cls == "human" else c[2] + r[2] * 0.75
    gz = max(gz, c[2] + r[2] * 0.7) + 1.4
    parts = [("cap", shell(f, -3.0, 1.0, lo), "a"), ("flaps", flaps, "a"),
             ("strapg", shell(f, -2.0, 1.5, gy - 1.0, gy + 1.0), "b_flat")]
    for sx in (-1, 1):
        cx = sx * 3.6 * f.k
        parts.append(("gog", (lambda x, y, z, cx=cx: max(ellip(x - cx, y - gy, z - gz, 2.6, 2.4, 1.6), gz - 1.2 - z)), "metal"))
        parts.append(("glass", (lambda x, y, z, cx=cx: ellip(x - cx, y - gy, z - (gz + 0.6), 1.7, 1.6, 1.2)), "gold"))
    return parts


def s_party(f):
    c, t = f.c, f.top
    base = (c[0] + 1.6 * f.k, t - 2.2, c[2] + 0.6)
    tip = (base[0] + 1.2, t + 8.6, base[2] - 0.6)
    def cone(x, y, z):
        return capsule(x, y, z, base, tip, 4.8 * f.k, 0.4)
    def stripe(x, y, z):
        return max(cone(x, y, z) - 0.1, abs(((y - base[1]) * 0.42) % 2.0 - 1.0) - 0.45, y - (tip[1] - 1.2))
    return [("cone", cone, "a"), ("stripe", stripe, "b"),
            ("pom", lambda x, y, z: ellip(x - tip[0], y - tip[1] - 0.8, z - tip[2], 1.8, 1.8, 1.8), "white"),
            ("elastic", lambda x, y, z: capsule(x, y, z, (base[0] + 4.4 * f.k, base[1] - 0.6, base[2]), (f.ax, f.ay - 3.0, f.az + 1.0), 0.35, 0.35), "white")]


def s_peaked(f):
    c, r, b, k = f.c, f.r, f.brim, f.k
    def y_bot(z):
        return b - 1.4 - 0.07 * z
    R = r[0] * 0.95
    def crown(x, y, z):
        yb = y_bot(z)
        rr = R + 0.26 * max(y - yb - 2.6, 0.0)
        zc = c[2] + 0.16 * max(y - yb - 2.6, 0.0)
        cyl = math.sqrt(x * x + (z - zc) ** 2) - rr
        return max(cyl, y - (yb + 8.4 + 0.08 * z), yb + 2.6 - y)
    def band(x, y, z):
        yb = y_bot(z)
        return max(math.sqrt(x * x + (z - c[2]) ** 2) - (R + 0.2), yb - y, y - (yb + 2.8))
    def cord(x, y, z):
        yb = y_bot(z)
        return max(math.sqrt(x * x + (z - c[2]) ** 2) - (R + 0.45), abs(y - (yb + 1.1)) - 0.42, c[2] + 3.0 - z)
    def visor(x, y, z):
        yb = y_bot(z)
        s = abs(y - (yb + 0.2 - 0.3 * max(z - c[2] - 6.0, 0.0))) - 0.55
        disk = math.sqrt(x * x + ((z - c[2] - 2.0) * 1.12) ** 2) - (R + 2.4)
        return max(s, disk, c[2] + 4.0 - z)
    zf = c[2] + R + 0.4
    return [("crown", crown, "a"), ("band", band, "b"), ("cord", cord, "gold"), ("visor", visor, "black"),
            ("badge", lambda x, y, z: ellip(x, y - (y_bot(zf) + 4.6), z - zf, 1.6, 1.7, 1.0), "gold")]


def s_catears(f):
    c, r, t = f.c, f.r, f.top
    zb = c[2] + (3.4 if f.cls == "doge" else 1.0)  # (the doge's own ears would hide them: worn in front)
    band = lambda x, y, z: max(f.dome(x, y, z, 1.2), -f.dome(x, y, z, 0.0), abs(z - zb) - 0.9, (f.brim - 1.0) - y)
    parts = [("band", band, "black")]
    for sx in (-1, 1):
        k = 0.36 if f.cls == "doge" else 0.5
        bx = sx * r[0] * k
        by = c[1] + r[1] * math.sqrt(max(1 - k * k, 0)) - 0.6
        tip = (sx * r[0] * (k + 0.22), by + 7.2, zb - 0.4)
        parts.append(("ear", (lambda x, y, z, bx=bx, by=by, tip=tip: max(capsule(x, y, z, (bx, by, zb), tip, 3.4, 0.4), abs(z - zb + 0.2) - 1.4)), "a"))
        tip2 = (tip[0] * 0.95, tip[1] - 2.2, zb + 1.0)
        parts.append(("inner", (lambda x, y, z, bx=bx, by=by, tip2=tip2: max(capsule(x, y, z, (bx * 0.98, by + 0.8, zb + 1.0), tip2, 2.0, 0.3), abs(z - zb - 1.0) - 0.5)), "b"))
    return parts


def s_tophat(f):
    c, t = f.c, f.top
    x0, z0 = c[0] + 0.6 * f.k, c[2] - 0.4
    R = 6.4 * f.k
    yb = t - 3.0
    def tube(x, y, z):
        return max(math.sqrt((x - x0) ** 2 + (z - z0) ** 2) - R - 0.12 * (y - yb), yb - y, y - (yb + 11.0))
    def brim(x, y, z):
        return max(math.sqrt((x - x0) ** 2 + ((z - z0) * 1.1) ** 2) - R * 1.62, abs(y - yb - 0.2 - 0.04 * (x - x0) ** 2 * 0.25) - 0.6)
    def band(x, y, z):
        return max(math.sqrt((x - x0) ** 2 + (z - z0) ** 2) - R - 0.45 - 0.12 * (y - yb), yb + 0.6 - y, y - (yb + 3.0))
    return [("tube", tube, "a"), ("brim", brim, "a"), ("band", band, "b")]


def s_bicorne(f):
    c, t = f.c, f.top
    y0 = t - 0.6
    def body(x, y, z):
        d = ellip(x, y - y0, z - c[2], f.r[0] * 1.55, 6.5, 2.6)
        return max(d, (t - 3.6) - y)
    rx = f.r[0] * 1.55
    def trim(x, y, z):
        d = ellip(x, y - y0, z - c[2], rx, 6.5, 2.6)
        edge = y0 + 6.5 * math.sqrt(max(1.0 - (x / rx) ** 2, 0.0)) - 1.3
        return max(d - 0.15, edge - y, (t - 3.6) - y)
    return [("body", body, "a"), ("trim", trim, "b"),
            ("cockade", lambda x, y, z: ellip(x + 3.2 * f.k, y - (y0 + 1.2), z - (c[2] + 2.4), 1.8, 1.8, 0.8), "gem"),
            ("button", lambda x, y, z: ellip(x + 3.2 * f.k, y - (y0 + 1.2), z - (c[2] + 3.0), 0.8, 0.8, 0.6), "gold")]


def s_kabuto(f):
    c, r, b, t = f.c, f.r, f.brim, f.top
    def bowl(x, y, z):
        return max(f.dome(x, y, z, 1.3), (b - 1.0 - 0.1 * max(-z, 0)) - y)
    def neck(x, y, z):  # the shikoro: a flared skirt round the sides and back
        yy = b - 1.0 - 0.1 * max(-z, 0)
        return max(f.dome(x, y, z, 3.2, 1.0), -f.dome(x, y, z, 0.0), y - yy - 0.4, (yy - 4.2) - y, z - (c[2] + r[2] * 0.35))
    zf = c[2] + r[2] + 1.0
    ys = b + 1.6
    crest = lambda x, y, z: min(capsule(x, y, z, (0.0, ys, zf), (-7.0 * f.k, t + 4.0, zf - 2.4), 1.2, 0.5),
                                capsule(x, y, z, (0.0, ys, zf), (7.0 * f.k, t + 4.0, zf - 2.4), 1.2, 0.5))
    return [("bowl", bowl, "a"), ("neck", neck, "a"),
            ("cord", lambda x, y, z: max(f.dome(x, y, z, 1.65), -f.dome(x, y, z, 0.0), abs(y - (b - 0.4 - 0.1 * max(-z, 0))) - 0.6), "b"),
            ("crest", crest, "gold"), ("disc", lambda x, y, z: ellip(x, y - ys, z - zf, 1.8, 1.8, 0.8), "gold")]


def s_crown(f):
    c, t = f.c, f.top
    x0, z0 = c[0], c[2] - 0.4
    R = 6.6 * f.k
    yb = t - 3.6  # (seated on the hair: at t - 2.6 it hovered a pixel or two over the flatter-topped styles)
    def ring(x, y, z):
        return max(math.sqrt((x - x0) ** 2 + (z - z0) ** 2) - (R + 0.1 * (y - yb)), -(math.sqrt((x - x0) ** 2 + (z - z0) ** 2) - (R - 1.0)),
                   yb - y, y - (yb + 3.4))
    parts = [("ring", ring, "gold"),
             ("velvet", lambda x, y, z: max(ellip(x - x0, y - (yb + 1.6), z - z0, R - 0.6, 4.4, R - 0.6), yb - y), "a")]
    pts = []
    for i in range(8):
        a = i * math.pi / 4.0 + math.pi / 8.0
        pts.append((x0 + math.sin(a) * (R + 0.2), z0 + math.cos(a) * (R + 0.2)))
    def spikes(x, y, z):
        d = 1e9
        for px, pz in pts:
            d = min(d, capsule(x, y, z, (px, yb + 2.6, pz), (px * 1.08, yb + 6.4, pz + (pz - z0) * 0.08), 1.3, 0.35))
        return d
    def balls(x, y, z):
        d = 1e9
        for px, pz in pts:
            d = min(d, ellip(x - px * 1.08, y - (yb + 6.9), z - (pz + (pz - z0) * 0.08), 0.9, 0.9, 0.9))
        return d
    def gems(x, y, z):
        d = 1e9
        for i in range(4):
            a = i * math.pi / 2.0
            d = min(d, ellip(x - (x0 + math.sin(a) * (R + 0.2)), y - (yb + 1.6), z - (z0 + math.cos(a) * (R + 0.2)), 1.2, 1.2, 1.0))
        return d
    def gems2(x, y, z):
        d = 1e9
        for i in range(4):
            a = i * math.pi / 2.0 + math.pi / 4.0
            d = min(d, ellip(x - (x0 + math.sin(a) * (R + 0.2)), y - (yb + 1.6), z - (z0 + math.cos(a) * (R + 0.2)), 0.9, 0.9, 0.8))
        return d
    parts += [("spikes", spikes, "gold"), ("balls", balls, "white"), ("gems", gems, "gem"), ("gems2", gems2, "gem2"),
              ("cross", lambda x, y, z: min(capsule(x, y, z, (x0, yb + 4.4, z0), (x0, yb + 8.4, z0), 0.7, 0.7),
                                            capsule(x, y, z, (x0 - 1.6, yb + 7.0, z0), (x0 + 1.6, yb + 7.0, z0), 0.6, 0.6)), "gold")]
    return parts


def s_hachimaki(f):
    b = BAND_HUG.get(f.cls, f.brim)
    mk = hug_band if f.cls in BAND_HUG else (lambda f_, lo, hi: shell(f_, -2.5, 0.9, lo, hi))
    band = mk(f, lambda z: b - 1.2 - 0.08 * max(-z, 0), lambda z: b + 1.8 - 0.08 * max(-z, 0))
    zf = f.c[2] + f.r[2]
    sun = lambda x, y, z: max(band(x, y, z) - 0.15, ellip(x, y - (b + 0.3), 0.0, 1.9, 1.6, 1.0), 0.5 - z)
    yk = b - 0.6
    zb = zback(f.ref, 0.6, yk) - 0.4 if f.cls in BAND_HUG else f.c[2] - f.r[2] - 0.4
    tails = lambda x, y, z: min(capsule(x, y, z, (0.6, yk, zb), (4.0, yk - 5.0, zb - 2.6), 1.3, 0.8),
                                capsule(x, y, z, (0.6, yk, zb), (-2.4, yk - 5.6, zb - 2.0), 1.3, 0.8))
    return [("band", band, "a"), ("sun", sun, "b"), ("knot", lambda x, y, z: ellip(x - 0.6, y - yk, z - zb, 1.6, 1.4, 1.2), "a"),
            ("tails", tails, "a")]


# --- eyewear
def _eyes(f):
    return [(-f.ex, f.ey), (f.ex, f.ey)]


def lens_pair(f, hw, hh, frame, frame_mat, lens_mat, round_=False, z_off=1.0, bridge=True, arms=True):
    parts = []
    z0 = f.ez + z_off
    for ex, ey in _eyes(f):
        if round_:
            ring = (lambda x, y, z, ex=ex, ey=ey: max(abs(ellip(x - ex, y - ey, 0.0, hw, hh, 1.0)) - frame * 0.5,
                                                      abs(z - z0) - 0.45))
            glass = (lambda x, y, z, ex=ex, ey=ey: max(ellip(x - ex, y - ey, 0.0, hw - frame * 0.5, hh - frame * 0.5, 1.0), abs(z - z0) - 0.3))
        else:
            ring = (lambda x, y, z, ex=ex, ey=ey: max(rbox(x, y, z, (ex, ey, z0), (hw, hh, 0.45), 0.6),
                                                      -rbox(x, y, z, (ex, ey, z0), (hw - frame, hh - frame, 2.0), 0.4)))
            glass = (lambda x, y, z, ex=ex, ey=ey: rbox(x, y, z, (ex, ey, z0), (hw - frame * 0.6, hh - frame * 0.6, 0.3), 0.4))
        parts.append(("frame", ring, frame_mat))
        if lens_mat:
            parts.append(("glass", glass, lens_mat))
    if bridge:
        parts.append(("bridge", lambda x, y, z: capsule(x, y, z, (-f.ex + hw - 0.4, f.ey + hh * 0.3, z0), (f.ex - hw + 0.4, f.ey + hh * 0.3, z0), 0.45, 0.45), frame_mat))
    if arms:
        for sx in (-1, 1):
            parts.append(("arm", (lambda x, y, z, sx=sx: capsule(x, y, z, (sx * (f.ex + hw - 0.3), f.ey + hh * 0.4, z0 - 0.3),
                                                               (sx * (f.ax + 0.2), f.ay + 1.0, f.az + 0.5), 0.45, 0.45)), frame_mat))
    return parts


def s_range(f):
    return lens_pair(f, 3.4, 2.4, 0.9, "a", "lens")


def s_roundspecs(f):
    return lens_pair(f, 3.0, 3.0, 1.0, "a", "lens", round_=True)


def s_goggles(f):
    parts = []
    z0 = f.ez + 1.4
    for ex, ey in _eyes(f):
        parts.append(("rim", (lambda x, y, z, ex=ex, ey=ey: max(ellip(x - ex, y - ey, z - z0, 3.6, 3.4, 1.8), z0 - 1.6 - z)), "a"))
        parts.append(("glass", (lambda x, y, z, ex=ex, ey=ey: ellip(x - ex, y - ey, z - (z0 + 1.0), 2.5, 2.3, 1.0)), "lens"))
    parts.append(("strap", lambda x, y, z: max(f.dome(x, y, z, 0.9), -f.dome(x, y, z, -0.6), abs(y - (f.ey + 0.6)) - 1.1), "a_flat"))
    return parts


def s_aviators(f):
    parts = []
    z0 = f.ez + 1.0
    for ex, ey in _eyes(f):
        sx = 1 if ex > 0 else -1
        s2 = (lambda x, y, ex=ex, ey=ey, sx=sx: min(ellip(x - ex - sx * 0.4, y - ey + 0.8, 0.0, 3.2, 2.8, 1.0),
                                                    rbox(x, y, 0.0, (ex, ey + 0.8, 0.0), (3.2, 1.3, 1.0), 0.5)))
        parts.append(("frame", (lambda x, y, z, s2=s2: max(abs(s2(x, y) + 0.1) - 0.32, abs(z - z0) - 0.45)), "gold"))
        parts.append(("glass", (lambda x, y, z, s2=s2: max(s2(x, y) + 0.1, abs(z - z0) - 0.3)), "black"))
    parts.append(("bridge", lambda x, y, z: capsule(x, y, z, (-f.ex + 2.6, f.ey + 1.6, z0), (f.ex - 2.6, f.ey + 1.6, z0), 0.4, 0.4), "gold"))
    for sx in (-1, 1):
        parts.append(("arm", (lambda x, y, z, sx=sx: capsule(x, y, z, (sx * (f.ex + 3.2), f.ey + 1.4, z0 - 0.3), (sx * (f.ax + 0.2), f.ay + 1.0, f.az + 0.5), 0.45, 0.45)), "gold"))
    return parts


def s_patch(f):
    ex, ey = -f.ex, f.ey
    z0 = f.on_face(ex, ey, 0.6)
    patch = lambda x, y, z: max(ellip(x - ex, y - ey + 0.4, z - z0, 3.4, 3.0, 1.2), z0 - 0.8 - z)
    def strap(x, y, z):
        # a diagonal band round the head: through the patch, up over the far temple
        n = (0.0, 1.0, 0.0)
        ux, uy = 0.42, 1.0
        dpl = (uy * (x - ex) - ux * (y - ey)) / math.hypot(ux, uy)
        return max(abs(dpl) - 0.45, f.dome(x, y, z, 0.6), -f.dome(x, y, z, -0.9))
    return [("patch", patch, "a"), ("strap", strap, "a_flat")]


def s_cinema(f):
    parts = lens_pair(f, 3.4, 2.4, 0.9, "white", None, arms=True)
    z0 = f.ez + 1.0
    for ex, ey in _eyes(f):
        parts.append(("glass", (lambda x, y, z, ex=ex, ey=ey: rbox(x, y, z, (ex, ey, z0), (2.9, 1.9, 0.3), 0.4)), "a_flat" if ex < 0 else "b_flat"))
    return parts


def s_shutter(f):
    parts = lens_pair(f, 3.6, 2.6, 0.9, "a", None)
    z0 = f.ez + 1.0
    for ex, ey in _eyes(f):
        parts.append(("slats", (lambda x, y, z, ex=ex, ey=ey: max(rbox(x, y, z, (ex, ey, z0), (3.1, 2.1, 0.3), 0.3),
                                                                abs(((y - ey + 2.1) % 1.4) - 0.7) - 0.36)), "a"))
        parts.append(("gap", (lambda x, y, z, ex=ex, ey=ey: rbox(x, y, z, (ex, ey, z0 - 0.15), (3.1, 2.1, 0.2), 0.3)), "black"))
    return parts


def s_monocle(f):
    ex, ey = -f.ex, f.ey  # (the eye nearer the viewer in the 3/4 views: on the other one it was cut at the cheek)
    z0 = f.ez + 1.0
    ring = lambda x, y, z: max(abs(ellip(x - ex, y - ey, 0.0, 3.0, 3.0, 1.0)) - 0.5, abs(z - z0) - 0.45)
    glass = lambda x, y, z: max(ellip(x - ex, y - ey, 0.0, 2.6, 2.6, 1.0), abs(z - z0) - 0.3)
    chain_ = lambda x, y, z: chain(x, y, z, [(ex - 2.0, ey - 2.3, z0), (ex - 3.2, ey - 6.0, z0 - 0.6), (ex - 4.6, ey - 9.4, z0 - 2.0)], 0.4, 0.4)
    return [("ring", ring, "gold"), ("glass", glass, "lens"), ("chain", chain_, "gold")]


def s_visor(f):
    z0 = f.ez + 1.2
    span = f.ex + 3.8
    def band(x, y, z, g=0.0):
        cz = z0 - 6.0
        cyl = math.sqrt(x * x + (z - cz) ** 2) - (6.0 + 0.4 + g)
        return max(abs(cyl) - 0.45 - g, abs(y - f.ey) - 2.2 - g, abs(x) - span - g, cz + 1.0 - z)
    pods = []
    for sx in (-1, 1):
        pods.append(("pod", (lambda x, y, z, sx=sx: rbox(x, y, z, (sx * (span + 0.4), f.ey, z0 - 3.2), (1.0, 2.6, 2.4), 0.6)), "a"))
    return [("visor", band, "glow"), ("rim", lambda x, y, z: max(band(x, y, z, 0.4), abs(abs(y - f.ey) - 2.4) - 0.35), "a")] + pods + [
        ("strap", lambda x, y, z: max(f.dome(x, y, z, 0.8), -f.dome(x, y, z, -0.8), abs(y - f.ey) - 0.9), "a_flat")]


def s_laser(f):
    parts = []
    z0 = f.ez + 1.2
    for ex, ey in _eyes(f):
        parts.append(("rim", (lambda x, y, z, ex=ex, ey=ey: max(ellip(x - ex, y - ey, z - z0, 3.4, 3.0, 1.6), z0 - 1.4 - z)), "a"))
        parts.append(("lens", (lambda x, y, z, ex=ex, ey=ey: ellip(x - ex, y - ey, z - (z0 + 1.0), 2.5, 2.1, 1.0)), "glow_flat"))
        parts.append(("core", (lambda x, y, z, ex=ex, ey=ey: ellip(x - ex, y - ey, z - (z0 + 1.6), 1.1, 1.0, 0.8)), "white"))
    parts.append(("strap", lambda x, y, z: max(f.dome(x, y, z, 0.9), -f.dome(x, y, z, -0.6), abs(y - (f.ey + 0.4)) - 1.0), "a_flat"))
    return parts


# --- face
def s_plaster(f):
    cx, cy = f.ex + 0.6, f.ey - 3.4
    return [("plaster", slab_on_face(f, [(cx - 2.6, cy + 0.7), (cx + 2.6, cy - 0.7)], 1.5, 0.4), "a"),
            ("pad", slab_on_face(f, [(cx - 0.4, cy + 0.1), (cx + 0.4, cy - 0.1)], 0.9, 0.9), "b_flat")]


def s_xplaster(f):
    cx, cy = f.ex + 0.4, f.ey - 3.0
    a = slab_on_face(f, [(cx - 1.8, cy + 1.8), (cx + 1.8, cy - 1.8)], 0.8)
    b = slab_on_face(f, [(cx - 1.8, cy - 1.8), (cx + 1.8, cy + 1.8)], 0.8, 0.45)
    return [("pa", a, "a"), ("pb", b, "a")]


def s_mask(f):
    top = f.ey - 2.4
    bot = f.my - 4.0
    def m(x, y, z):
        d = f.ref.face(x, y, z) - 0.7 if f.ref.face else 1e9
        return max(d, y - top, bot - y, 0.6 - z, abs(x) - (f.ex + 4.0))
    straps = []
    for sx in (-1, 1):
        straps.append(("loop", (lambda x, y, z, sx=sx: capsule(x, y, z, (sx * (f.ex + 3.6), top - 1.0, f.ez - 2.0), (sx * f.ax, f.ay, f.az + 0.6), 0.4, 0.4)), "white"))
    return [("mask", m, "white")] + straps


def s_camo(f):
    parts = []
    for ex, ey in _eyes(f):
        parts.append(("bar", slab_on_face(f, [(ex - 2.2, ey - 2.6), (ex + 2.4, ey - 2.9)], 0.75, 0.15), "a"))
        parts.append(("bar2", slab_on_face(f, [(ex - 1.6, ey - 4.4), (ex + 2.2, ey - 4.7)], 0.7, 0.15), "b"))
    parts.append(("nose", slab_on_face(f, [(-1.0, f.ey - 1.2), (1.0, f.ey - 1.4)], 0.7, 0.15), "b"))
    return parts


def s_scar(f):
    ex, ey = f.ex, f.ey
    return [("scar", slab_on_face(f, [(ex - 1.8, ey + 4.0), (ex + 0.2, ey + 0.2), (ex + 1.8, ey - 4.2)], 0.55, 0.12), "a")]


def s_stache(f):
    y = (f.ey + f.my) * 0.5 - 0.6 if f.cls == "human" else f.my + 2.6
    parts = []
    for sx in (-1, 1):
        pts = [(0.0, y), (sx * 2.4, y - 0.6), (sx * 4.4, y - 0.2), (sx * 5.2, y + 1.4), (sx * 4.4, y + 2.2)]
        parts.append(("stache", slab_on_face(f, pts, 0.85, 0.5), "a"))
    return parts


def s_oni(f):
    top = f.my + 2.6 if f.cls == "human" else f.my + 2.2
    bot = f.my - 4.6
    def m(x, y, z):
        d = f.ref.face(x, y, z) - 0.9
        return max(d, y - top, bot - y, 0.4 - z, abs(x) - (f.ex + 4.6))
    parts = [("guard", m, "a")]
    for sx in (-1, 1):
        parts.append(("fang", (lambda x, y, z, sx=sx: capsule(x, y, z, (sx * 1.8, f.my + 0.6, f.mz + 1.4), (sx * 1.6, f.my - 2.0, f.mz + 1.6), 0.8, 0.3)), "white"))
        parts.append(("cheek", (lambda x, y, z, sx=sx: max(m(x, y, z) - 0.2, abs(x - sx * (f.ex + 1.6)) - 0.6, abs(y - (f.my + 0.2)) - 1.6)), "gold"))
    parts.append(("mouthline", lambda x, y, z: max(m(x, y, z) - 0.2, abs(y - (f.my - 0.4)) - 0.35, abs(x) - 3.0), "black"))
    return parts


def s_kitsune(f):
    # worn pushed to the side of the head, on the temple (screen right in the front view), facing out
    c, r = f.c, f.r
    nx, ny, nz = 0.66, 0.22, 0.72
    nl = math.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / nl, ny / nl, nz / nl
    t = 30.0  # march in along n to the head's (or its hair's) surface, then sit on it
    for _ in range(300):
        d = f.ref.sdf(c[0] + nx * t, c[1] + ny * t, c[2] + nz * t)
        if d < 0.05:
            break
        t -= max(d * 0.8, 0.05)
    t += 2.2
    px, py, pz = c[0] + nx * t, c[1] + ny * t, c[2] + nz * t
    qx, qz = nz, -nx  # across the mask
    sx_, sy_, sz_ = px + nx * 2.4, py - 1.6, pz + nz * 2.4
    def face(x, y, z):
        d = ellip(x - px, y - py, z - pz, 3.2, 3.8, 3.2)
        return smin(d, ellip(x - sx_, y - sy_, z - sz_, 1.6, 1.5, 1.6), 1.2)
    parts = [("mask", face, "a")]
    for s_ in (-1, 1):
        ex, ez = px + qx * s_ * 1.9, pz + qz * s_ * 1.9
        parts.append(("ear", (lambda x, y, z, ex=ex, ez=ez: capsule(x, y, z, (ex, py + 2.6, ez), (ex + qx * 0.4, py + 5.8, ez), 1.3, 0.3)), "a"))
        mx, mz = px + qx * s_ * 1.3 + nx * 3.0, pz + qz * s_ * 1.3 + nz * 3.0
        parts.append(("mark", (lambda x, y, z, mx=mx, mz=mz: ellip(x - mx, y - (py + 0.9), z - mz, 1.0, 0.6, 1.0)), "b"))
    parts.append(("nose", lambda x, y, z: ellip(x - (sx_ + nx * 1.4), y - sy_, z - (sz_ + nz * 1.4), 0.6, 0.5, 0.6), "black"))
    parts.append(("string", lambda x, y, z: max(f.dome(x, y, z, 0.6), -f.dome(x, y, z, -0.5), abs(y - py) - 0.25), "b"))
    return parts


# --- head accessories
def s_headphones(f):
    c, r = f.c, f.r
    band = lambda x, y, z: max(f.dome(x, y, z, 1.8), -f.dome(x, y, z, 0.4), abs(z - (c[2] - 0.2)) - 1.3, (f.ay + 2.6) - y)
    parts = [("band", band, "a")]
    for sx in (-1, 1):
        parts.append(("cup", (lambda x, y, z, sx=sx: max(ellip(x - sx * (f.ax + 1.6), y - f.ay, z - f.az, 2.2, 4.0, 3.8), -(sx * x) + f.ax - 0.4)), "b"))
        parts.append(("cap", (lambda x, y, z, sx=sx: max(ellip(x - sx * (f.ax + 2.4), y - f.ay, z - f.az, 1.4, 3.2, 3.0), -(sx * x) + f.ax + 2.0)), "a"))
    return parts


def s_halo(f):
    c, t = f.c, f.top
    y0 = t + 4.2
    R = 6.4 * f.k + 0.6
    def ring(x, y, z):
        q = math.sqrt(x * x + (z - c[2] + 0.6) ** 2) - R
        yy = y - (y0 + 0.12 * (z - c[2]))
        return math.sqrt(q * q + (yy / 0.7) ** 2) - 0.85
    return [("ring", ring, "glow")]


SHAPES = {
    "forage": s_forage, "beanie": s_beanie, "ballcap": s_ballcap, "bandana": s_bandana, "beret": s_beret, "helmet": s_helmet,
    "aviator": s_aviator, "party": s_party, "peaked": s_peaked, "catears": s_catears, "tophat": s_tophat, "bicorne": s_bicorne,
    "kabuto": s_kabuto, "crown": s_crown, "hachimaki": s_hachimaki,
    "range": s_range, "roundspecs": s_roundspecs, "goggles": s_goggles, "aviators": s_aviators, "patch": s_patch, "cinema": s_cinema,
    "shutter": s_shutter, "monocle": s_monocle, "visor": s_visor, "laser": s_laser,
    "plaster": s_plaster, "xplaster": s_xplaster, "mask": s_mask, "camo": s_camo, "scar": s_scar, "stache": s_stache, "oni": s_oni,
    "kitsune": s_kitsune, "headphones": s_headphones, "halo": s_halo,
}
OUTLINED = {"plaster", "xplaster"}  # face items drawn with an outline over the skin
HATS = {"hat"}  # slots whose bottom edge throws a shade line over the head


# ------------------------------------------------------------------ overlay rendering
_FITS = {}


def fit(cls):
    if cls not in _FITS:
        _FITS[cls] = Fit(cls)
    return _FITS[cls]


def _set_overlay_grid():
    mh.W, mh.H, mh.ANCHOR = CW, CH, CANCHOR


def _set_head_grid():
    mh.W, mh.H, mh.ANCHOR = 48, 64, (24, 38)


def overlay_entry(task):
    item, cls = task
    _set_overlay_grid()
    f = fit(cls)
    parts = SHAPES[item["shape"]](f)
    m = Model()
    m.kind = "cos"
    m.parts = list(f.ref.parts) + [("cos_" + n, fn, mat) for n, fn, mat in parts]
    alone = None
    if item.get("clip"):  # the hat by itself: fills what the head hid of it inside the clip (that head is dropped)
        alone = Model()
        alone.kind = "cos"
        alone.parts = [("cos_" + n, fn, mat) for n, fn, mat in parts]
    cells = []
    for d_, yaw in enumerate(mh.YAWS):
        mats, shade, depth, names, hits, org, lams = mh.render(m, yaw)
        g = [[EMPTY] * CW for _ in range(CH)]
        for j in range(CH):
            for i in range(CW):
                n = names[j][i]
                if n is not None and n.startswith("cos_"):
                    g[j][i] = CRAMPS[mats[j][i]][shade[j][i]]
        g = mh.despeckle(g)
        out = [row[:] for row in g]
        for j in range(CH):
            for i in range(CW):
                if g[j][i] != EMPTY:
                    continue
                nb = [(i + di, j + dj) for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1))
                      if 0 <= i + di < CW and 0 <= j + dj < CH and g[j + dj][i + di] not in (EMPTY,)]
                if not nb:
                    continue
                if mats[j][i] is None:
                    out[j][i] = OUTER  # the silhouette against the background
                elif item["slot"] in HATS and j > 0 and g[j - 1][i] != EMPTY:
                    out[j][i] = SHADE  # the brim's shade on the head under it
                elif item["shape"] in OUTLINED:
                    out[j][i] = OUTER  # a pale patch on pale skin needs its edge drawn to read at sprite size
        if item["slot"] == "eyes" and d_ == 1:
            # 3/4: the far lens would stick out past the cheek into the air (the art's stamped eyes sit further in
            # than a round 3D head's): cut the eyewear at the face's silhouette (the face looks screen-right)
            for j in range(CH):
                hx = [i for i in range(CW) if mats[j][i] is not None and not names[j][i].startswith("cos_")]
                if not hx:
                    continue
                for i in range(max(hx) + 1, CW):
                    if out[j][i] != EMPTY:
                        out[j][i] = EMPTY
            out = mh.despeckle(out)
        if item.get("clip"):
            amats, ashade, _, anames = mh.render(alone, yaw)[:4]
            for i in range(CW):
                rows = [j for j in range(CH) if g[j][i] != EMPTY]
                if not rows:
                    continue
                b = max(rows)
                for j in range(b):
                    if out[j][i] in (EMPTY, SHADE) and anames[j][i] is not None:
                        out[j][i] = CRAMPS[amats[j][i]][ashade[j][i]]
                    elif out[j][i] == EMPTY:
                        out[j][i] = CLIP
        cells.append(out)
    return item["id"], cls, cells


# ------------------------------------------------------------------ cosmetic hairstyles (whole head rows)
def _locks(m, name, pts, r0, r1=0.4):
    m.add(name, lambda x, y, z: chain(x, y, z, pts, r0, r1), "hair")


def _clump(m, name, a, b, r0, r1=0.4):
    m.add(name, lambda x, y, z: capsule(x, y, z, a, b, r0, r1), "hair")


def hair_model(shape, male):
    H = mh.human
    if shape == "crop":
        m = H(male, "short", False)
        mh._cropped(m, -3.0, -6.0, 99.0)
        return m
    if shape == "sidepart":
        m = H(male, "short", False)
        mh._drop(m, "ahoge", "spike", "tuft")
        mh.bangs(m, [(2.0, 10.6, -3.0, 5.6), (-1.0, 10.4, -6.6, 4.0), (-4.0, 10.0, -9.4, 2.4), (5.0, 10.0, 3.0, 8.0)], 1.9)
        return m
    if shape == "bedhead":
        m = H(male, "short", False)
        mh._drop(m, "ahoge")
        for a, b in [((-4, 12, 2), (-9, 17, 4)), ((3, 12, 0), (7.4, 17.4, -2)), ((0, 12, -5), (1, 16.4, -11)), ((-8, 8, -4), (-14, 11, -6)),
                     ((8, 8, -3), (14.4, 10, -4)), ((5, 10, 6), (9.4, 13, 9)), ((-2, 13, 4), (-3.4, 17, 8.4)), ((-6, 2, -8), (-10, -3, -12)),
                     ((6, 1, -8), (11, -2, -11))]:
            _clump(m, "spike", a, b, 2.7, 0.5)
        return m
    if shape == "buns":
        m = H(male, "bob" if male else "short", False)
        mh._drop(m, "ahoge")
        for sx in (-1, 1):
            m.add("bun", lambda x, y, z, sx=sx: ellip(x - sx * 7.6, y - 11.6, z + 3.0, 4.6, 4.4, 4.4), "hair")
            m.add("tie", lambda x, y, z, sx=sx: ellip(x - sx * 6.2, y - 8.6, z + 2.4, 2.2, 1.4, 2.2), "acc")
        return m
    if shape == "braid":
        m = H(male, "long" if not male else "short", False)
        mh._drop(m, "ahoge", "spike")
        beads = [(-10.0, -6.0, 3.0), (-11.2, -10.6, 5.2), (-11.8, -15.0, 6.6), (-11.8, -19.4, 7.2), (-11.4, -23.6, 7.2), (-10.8, -27.4, 6.8)]
        if male:
            beads = beads[:5]
        for k, b in enumerate(beads):
            r = 3.4 - k * 0.2
            m.add("braid", lambda x, y, z, b=b, r=r: ellip(x - b[0], y - b[1], z - b[2], r, r * 1.25, r), "hair" if k % 2 == 0 else "hair_d")
        e = beads[-1]
        m.add("tie", lambda x, y, z: ellip(x - e[0], y - e[1] + 3.0, z - e[2], 1.6, 1.3, 1.6), "acc")
        m.add("tip", lambda x, y, z: chain(x, y, z, [(e[0], e[1] - 3.4, e[2]), (e[0] + 0.4, e[1] - 6.6, e[2] - 0.4)], 1.6, 0.6), "hair")
        return m
    if shape == "mohawk":
        m = H(male, "short", False)
        mh._cropped(m, -3.0, -5.0, 5.0)
        # shaved sides: the crop's band round the head read as a blindfold in the side views; only a strip under the
        # crest is kept (the stubble-dark base of the mohawk)
        mh._drop(m, "hair")
        m.add("hair", lambda x, y, z: max(ellip(x, y - 1.6, z + 0.4, 11.4, 12.4, 11.4), abs(x) - 2.8, 3.0 - y), "hair")
        for k in range(7):
            a = math.radians(25 + k * 22)
            base = (0.0, 1.0 + 11.0 * math.sin(a), 10.0 * math.cos(a) - 0.6)
            tip = (0.0, base[1] + 6.4 * math.sin(a) + 1.0, base[2] + 6.4 * math.cos(a) - 2.6)
            _clump(m, "spike", base, tip, 2.6, 0.5)
        _locks(m, "spike", [(0.0, 5.0, 9.6), (0.0, 12.2, 3.0), (0.0, 12.0, -4.0), (0.0, 5.0, -11.0)], 2.4, 2.2)
        return m
    if shape == "drills":
        m = H(male, "twin", False)
        mh._drop(m, "tail")
        for sx in (-1, 1):
            n = 6 if not male else 4
            for k in range(n):
                y = 4.0 - k * 4.4
                r = 4.4 - k * 0.45
                m.add("drill", lambda x, y_, z, sx=sx, y0=y, r=r: ellip(x - sx * (14.6 - 0.2 * 0), y_ - y0, z + 3.2, r, 2.6, r),
                      "hair" if k % 2 == 0 else "hair_d")
            yt = 4.0 - n * 4.4
            m.add("drill", lambda x, y_, z, sx=sx, yt=yt: capsule(x, y_, z, (sx * 14.6, yt + 2.4, -3.2), (sx * 14.4, yt - 1.6, -3.0), 1.8, 0.4), "hair")
        return m
    if shape == "pompadour":
        m = H(male, "short", False)
        mh._cropped(m, -2.5, -5.0, 7.0)
        m.add("hair", lambda x, y, z: max(ellip(x, y - 8.0, z + 1.4, 11.8, 7.6, 11.6), 6.0 - y), "hair")
        m.add("spike", lambda x, y, z: smin(ellip(x, y - 13.0, z - 4.0, 8.6, 5.0, 8.4), ellip(x, y - 13.6, z - 10.4, 6.6, 4.2, 4.6), 2.0), "hair")
        return m
    if shape == "hime":
        m = H(male, "bob", False)
        mh._drop(m, "ahoge")
        fall = (-28.0, -31.0, -27.6) if not male else (-18.0, -20.0, -18.0)
        for k, lx in enumerate((-7.6, 0.0, 7.6)):
            _locks(m, "sub", [(lx * 0.85, -2.0, -8.0), (lx * 1.1, -14.0, -7.8), (lx * 1.04, fall[k], -6.6)], 5.8, 3.2)
        for sx in (-1, 1):
            m.add("lock", lambda x, y, z, sx=sx: rbox(x, y, z, (sx * 9.8, -7.0, 3.2), (1.7, 8.6 if not male else 6.0, 2.2), 0.7), "hair")
        return m
    if shape == "flame":
        m = H(male, "short", False)
        mh._drop(m, "spike", "ahoge", "tuft", "lock")
        for bx, bz in [(-8, 2), (-4, 4.5), (0, 5.5), (4, 4.5), (8, 2), (-10, -3), (-5, -2), (0, -1), (5, -2), (10, -3), (-6, -8), (0, -9), (6, -8)]:
            base = (bx, 8.0 + 0.1 * bz, bz)
            tip = (bx * 1.45, 18.6 - abs(bx) * 0.28 - max(-bz, 0) * 0.2, bz - 3.6)
            _clump(m, "spike", base, tip, 3.2, 0.4)
        for sx in (-1, 1):
            _clump(m, "spike", (sx * 9.8, 2.0, -1.0), (sx * 13.6, 6.0, -3.0), 2.4, 0.4)
        return m
    if shape == "starlight":
        m = H(male, "long", False)
        mh._drop(m, "ahoge")
        for lx, end in ((-9.0, -33.0), (-3.0, -35.0), (3.0, -35.0), (9.0, -33.0)):
            _locks(m, "sub", [(lx * 0.9, -2.0, -8.4), (lx * 1.15, -16.0, -8.6), (lx * 1.2, end, -7.6)], 5.0, 0.6)
        for sx in (-1, 1):
            _locks(m, "lock", [(sx * 10.4, 3.0, -0.6), (sx * 11.4, -10.0, -1.0), (sx * 11.6, -24.0, -1.6), (sx * 10.6, -31.0, -2.0)], 3.0, 0.6)
        return m
    raise ValueError(shape)


def hair_row(task):
    item, male = task
    _set_head_grid()
    model = hair_model(item["shape"], male)
    cells = []
    for yaw in mh.YAWS:
        cells += mh.build_cells(model, yaw)
    return item["id"], male, cells


# ------------------------------------------------------------------ main
def load_items():
    return json.load(open(CATALOGUE, encoding="utf-8"))["items"]


def main():
    args = sys.argv[1:]
    jobs = os.cpu_count() or 4
    only = None
    classes = CLASSES
    for i, a in enumerate(args):
        if a == "--jobs":
            jobs = int(args[i + 1])
        if a == "--only":
            only = set(args[i + 1].split(","))
        if a == "--classes":
            classes = args[i + 1].split(",")
    items = load_items()
    over = [it for it in items if it.get("render") == "overlay"]
    hairs = [it for it in items if it.get("render") == "hair"]
    index = {"overlay": {"cell": [CW, CH], "anchor": [CW // 2, CANCHOR[1]], "cols": COLS, "classes": CLASSES, "entries": {}},
             "hair": {"cell": [48, 64], "rows": {}}}
    # stable layout: every overlay item x every class, in catalogue order
    entries = []
    for it in over:
        for cls in CLASSES:
            index["overlay"]["entries"].setdefault(it["id"], {})[cls] = len(entries)
            entries.append((it, cls))
    hair_tasks = []
    for it in hairs:
        for male in (False, True):
            index["hair"]["rows"][it["id"] + ("_m" if male else "_f")] = len(hair_tasks)
            hair_tasks.append((it, male))
    n_rows = (len(entries) * 5 + COLS - 1) // COLS
    atlas = Image.new("LA", (CW * COLS, CH * n_rows), (0, 0))
    hatlas = Image.new("LA", (48 * 20, 64 * max(len(hair_tasks), 1)), (0, 0))
    partial = only is not None or classes != CLASSES
    if partial:
        if os.path.exists(OVER_OUT):
            old = Image.open(OVER_OUT).convert("LA")
            atlas.paste(old.crop((0, 0, min(old.width, atlas.width), min(old.height, atlas.height))), (0, 0))
        if os.path.exists(HAIR_OUT):
            old = Image.open(HAIR_OUT).convert("LA")
            hatlas.paste(old.crop((0, 0, min(old.width, hatlas.width), min(old.height, hatlas.height))), (0, 0))
    todo_o = [e for e in entries if (only is None or e[0]["id"] in only) and e[1] in classes]
    todo_h = [t for t in hair_tasks if only is None or t[0]["id"] in only]
    with Pool(jobs) as pool:
        ap = atlas.load()
        for iid, cls, cells in pool.imap_unordered(overlay_entry, todo_o):
            e = index["overlay"]["entries"][iid][cls]
            for d, g in enumerate(cells):
                k = e * 5 + d
                ox, oy = (k % COLS) * CW, (k // COLS) * CH
                for j in range(CH):
                    for i in range(CW):
                        v = g[j][i]
                        ap[ox + i, oy + j] = (0, 128) if v == CLIP else (v * 8, 255 if v else 0)
            print("overlay", iid, cls, flush=True)
        hp = hatlas.load()
        for iid, male, cells in pool.imap_unordered(hair_row, todo_h):
            r = index["hair"]["rows"][iid + ("_m" if male else "_f")]
            for c, g in enumerate(cells):
                for j in range(64):
                    for i in range(48):
                        v = g[j][i]
                        hp[c * 48 + i, r * 64 + j] = (v * 8, 255 if v else 0)
            print("hair", iid, "m" if male else "f", flush=True)
    os.makedirs(os.path.dirname(OVER_OUT), exist_ok=True)
    atlas.save(OVER_OUT)
    hatlas.save(HAIR_OUT)
    with open(INDEX_OUT, "w", encoding="utf-8") as fh:
        json.dump(index, fh, indent=1)
    print("saved", OVER_OUT, atlas.size, HAIR_OUT, hatlas.size, INDEX_OUT)


if __name__ == "__main__":
    main()
