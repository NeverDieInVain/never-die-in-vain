"""Builds the lobby pilots' pixel-art heads: assets/sprites/pilot_heads.png (an indexed atlas, see below).

The heads are modelled as tiny signed-distance shapes (skull, jaw, hair volumes, ties, hats...), ray-traced
straight onto the pixel grid at native size (1 unit = 1 sprite pixel) for 5 directions, flat-shaded into a
3-tone ramp, outlined, and then the face is STAMPED on as hand-authored pixel grids (eyes, mouth, blush,
brows), so the face is real pixel art instead of a shrunken 3D face. Target: docs/ref/sprite_target_idle.png.

Atlas layout: one row per head variant (ROWS below), 20 columns = 5 directions x 4 cells:
  dir 0 front, 1 front-3/4, 2 side, 3 back-3/4, 4 back (the face turned to screen RIGHT; the game mirrors);
  cell 0 base, 1 blink, 2 talk (mouth open), 3 the BACK layer (hair that hangs behind the body: drawn under it).
Each cell is W x H with the neck point at ANCHOR. Pixels are palette INDICES, not colours: L = index * 8,
A = 255 (0 = empty). shaders/pixel_head.gdshader looks the index up in a per-look palette (hair, skin, eyes,
accent colours), so one atlas serves every colour combination. Slot meanings: PAL below (keep in sync with
Chibi.head_palette()).

  python tools/pixel_heads/make_heads.py [--preview]     (Pillow only)
"""
import math
import os
import sys

from PIL import Image

W, H = 48, 64
ANCHOR = (24, 38)          # the neck point (top of the 3D neck) in each cell
PITCH = math.radians(10)
SCALE = 1.12              # sprite pixels per model unit (the stamped features stay 1:1)   # the heads are drawn seen a little from above (more frontal than the 3D body)
YAWS = [0.0, 45.0, 90.0, 135.0, 180.0]
OUT = "assets/sprites/pilot_heads.png"

# palette slots
EMPTY, LINE, OUTER = 0, 1, 2
SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP, BLUSH = 3, 4, 5, 6, 7
EYE_W, IRIS_D, IRIS, IRIS_L, SHINE, LASH = 8, 9, 10, 11, 12, 13
MOUTH, TONGUE = 14, 15
HAIR_HI, HAIR, HAIR_SH, HAIR_DEEP = 16, 17, 18, 19
ACC, ACC_D, GOLD, GOLD_D = 20, 21, 22, 23
GREY, WHITE, BLACK, LIP, LIP_D, CREAM, CREAM_D, GLOW = 24, 25, 26, 27, 28, 29, 30, 31

RAMPS = {  # material -> (hi, mid, shade)
    "skin": (SKIN_HI, SKIN, SKIN_SH),
    "hair": (HAIR_HI, HAIR, HAIR_SH),
    "acc": (ACC, ACC, ACC_D),
    "gold": (GOLD, GOLD, GOLD_D),
    "white": (WHITE, WHITE, GREY),
    "black": (BLACK, BLACK, BLACK),
    "lip": (LIP, LIP, LIP_D),
    "cream": (CREAM, CREAM, CREAM_D),
    "glow": (GLOW, GLOW, GLOW),
    "metal": (GREY, GREY, GREY),
    "hair_d": (HAIR_SH, HAIR_SH, HAIR_DEEP),  # (braid segments)
    "acc_d": (ACC_D, ACC_D, ACC_D),           # (cap band, chinstrap)
}

HUMAN_STYLES = ["short", "long", "ponytail", "twin", "bob"]
MEMES = ["frog", "apu", "peepo", "wojak", "doomer", "doge", "chad"]
# Story Mission 1's Hotaru Flight (named characters, matched to assets/portraits/s<n>.png): appended so the
# older rows keep their indices. s1 Tachibana, s2 Morishita, s3 Ogata, s5 Kurosawa, s6 Iwasaki, s7 Fujimura.
CAST = ["s1", "s2", "s3", "s5", "s6", "s7", "s4", "s8"]  # s4: FIREFLIES' premade Hotaru-4, Yuma Kirishima; s8: Hinata Asakura (appended: added later)
# FIREFLIES' funeral (appended): a rifleman of the honour guard in a steel helmet, Colonel Kuze and the silent
# Lieutenant General in peaked dress caps. Helmet / cap cloth = the ACC slots (the look's "suit"), the visor
# BLACK, badge + braid GOLD, the short hair under them HAIR (see extra()).
# "kuze": the Colonel bareheaded (cap off indoors: he briefs the modular sorties from the briefing room lectern),
# the same face and grey crop as kuze_cap (appended).
EXTRAS = ["army_helmet", "kuze_cap", "general_cap", "kuze"]
# THE REFINE TRIAL (the Developer 2026-10-27, one chibi only: Chibi look["refine"]): the same head with a more
# anime, more readable face (the "eye_r" / "mouth_r" stamps). Appended; only the trial pilot's style so far.
REFINE = ["f4r"]
ROWS =[f"f{i}" for i in range(5)] + [f"m{i}" for i in range(5)] + [f"f{i}o" for i in range(5)] \
    + [f"m{i}o" for i in range(5)] + MEMES + CAST + EXTRAS + REFINE


# ------------------------------------------------------------------ SDF helpers
def length3(x, y, z):
    return math.sqrt(x * x + y * y + z * z)


def ellip(x, y, z, rx, ry, rz):
    k = length3(x / rx, y / ry, z / rz)
    return (k - 1.0) * min(rx, ry, rz)


def smin(a, b, k):
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * 0.25


def capsule(x, y, z, a, b, r0, r1):
    """Cone-capsule from a (radius r0) to b (radius r1)."""
    bax, bay, baz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
    pax, pay, paz = x - a[0], y - a[1], z - a[2]
    h = (pax * bax + pay * bay + paz * baz) / (bax * bax + bay * bay + baz * baz)
    h = min(max(h, 0.0), 1.0)
    return length3(pax - bax * h, pay - bay * h, paz - baz * h) - (r0 + (r1 - r0) * h)


def chain(x, y, z, pts, r0, r1):
    """Capsules through a polyline, radius r0 -> r1 along it."""
    n = len(pts) - 1
    d = 1e9
    for i in range(n):
        ra = r0 + (r1 - r0) * i / n
        rb = r0 + (r1 - r0) * (i + 1) / n
        d = min(d, capsule(x, y, z, pts[i], pts[i + 1], ra, rb))
    return d


def rbox(x, y, z, c, hs, r):
    qx = abs(x - c[0]) - hs[0] + r
    qy = abs(y - c[1]) - hs[1] + r
    qz = abs(z - c[2]) - hs[2] + r
    o = length3(max(qx, 0), max(qy, 0), max(qz, 0))
    return o + min(max(qx, qy, qz), 0.0) - r


def tri_wave(v):
    v = v - math.floor(v)
    return 1.0 - abs(v * 2.0 - 1.0)


# ------------------------------------------------------------------ head models
class Model:
    """parts: list of (name, fn(x,y,z)->dist, material). Later parts win ties; first-hit material = closest part."""

    def __init__(self):
        self.parts = []
        self.face = None        # fn for the face surface (stamps are placed on it)
        self.features = []      # (kind, x, y, side) head-space anchors of stamped features
        self.male = False
        self.officer = False
        self.kind = "human"
        self.fringe = None      # x -> y of the fringe's lower edge (hair strand lines)
        self.bang_edges = []    # x of the notches between the bangs (clump creases run up from them)
        self.fringe_base = 6.0
        self.eye = None         # stamp overrides (named cast): eye / mouth / brow base keys
        self.mouth = None
        self.brow = None
        self.brim_shadow = False  # skin right under a helmet brim / cap visor (ACC/BLACK/GOLD) gets a shade line

    def add(self, name, fn, mat):
        self.parts.append((name, fn, mat))

    def sdf(self, x, y, z):
        best = 1e9
        for _, fn, _ in self.parts:
            d = fn(x, y, z)
            if d < best:
                best = d
        return best

    def hit_part(self, x, y, z):
        best, bp = 1e9, None
        for p in self.parts:
            d = p[1](x, y, z)
            if d < best:
                best, bp = d, p
        return bp


def fringe_fn(strands, base):
    """Lower edge of the fringe: hair hangs in pointed strands [(x centre, half width, tip y)] from `base`."""
    def f(x):
        y = base
        for xc, hw, ty in strands:
            u = abs(x - xc) / hw
            if u < 1.0:
                y = min(y, ty + (base - ty) * u)
        return y
    return f


def human(male: bool, style: str, officer: bool) -> Model:
    """An anime chibi head. The hair is built from clumps: a crown cap, a fringe of pointed bangs (a different
    cut per style), tapered locks framing the face and style-specific volumes (pixie tufts, a spiky crop, a blunt
    bob, a layered back curtain, thick tails), shaded per clump in build_cells (creases, a serrated shine band)."""
    m = Model()
    m.male, m.officer = male, officer
    # skull + soft cheeks to a small pointed chin (anime); men: squarer, wider jaw
    jaw = (9.2, 8.6, 7.6) if male else (8.0, 8.4, 7.2)
    jy = -5.2 if male else -5.0

    def face(x, y, z):
        d = ellip(x, y - 1.0, z, 10.4 if not male else 10.8, 11.2, 10.2)
        d = smin(d, ellip(x, y - jy, z - 2.2, *jaw), 3.5)
        d = smin(d, ellip(x, y + 6.8, z - 8.6, 1.0, 1.4, 1.0), 1.0)  # tiny nose (the side profile)
        return d
    m.face = face
    m.add("face", face, "skin")
    for sx in (-1, 1):  # ears (mostly hidden by hair)
        m.add("ear", lambda x, y, z, sx=sx: ellip(x - sx * 9.4, y + 4.0, z + 0.5, 1.4, 2.4, 1.6), "skin")

    # the fringe: pointed bangs [(x centre, half width, tip y)] hanging from `base` (the notches between them)
    if male:
        if style == "bob":  # curtain bangs, parted in the middle
            strands = [(-9.0, 2.4, -1.6), (-6.4, 2.6, -0.6), (-3.4, 2.6, 0.6), (3.4, 2.6, 0.6), (6.4, 2.6, -0.6),
                       (9.0, 2.4, -1.6)]
            base = 5.4
        else:  # spiky clumps
            strands = [(-8.8, 2.4, 1.0), (-5.8, 2.4, -0.4), (-2.6, 2.4, 1.4), (0.6, 2.6, -0.8), (3.8, 2.4, 1.0),
                       (6.8, 2.4, 0.0), (9.4, 2.2, 2.0)]
            base = 6.0
    elif style == "bob":  # blunt-cut bangs (a hime fringe), tiny notches
        strands = [(-9.2 + 2.3 * k, 1.5, -0.6) for k in range(9)]
        base = 0.4
    elif style == "long":  # parted bangs: longer at the temples, a gap at the parting
        strands = [(-9.2, 2.6, -2.6), (-6.4, 2.8, -1.2), (-3.4, 2.8, -0.2), (-0.8, 1.8, 1.2), (2.2, 2.8, -0.4),
                   (5.4, 2.8, -1.0), (8.6, 2.6, -2.6)]
        base = 4.6
    elif style == "short":  # side-swept pixie bangs (long on the screen-left side)
        strands = [(-9.0, 2.6, -2.4), (-6.2, 2.8, -1.8), (-3.2, 2.8, -0.8), (-0.2, 2.8, 0.4), (2.8, 2.6, 1.4),
                   (5.6, 2.4, 2.2), (8.8, 2.4, 0.2)]
        base = 4.8
    else:  # ponytail / twin tails: classic pointed bangs
        strands = [(-8.8, 2.8, -1.6), (-6.0, 2.8, 0.4), (-3.2, 2.8, -0.8), (-0.4, 2.9, 1.0), (2.4, 2.8, -0.8),
                   (5.2, 2.8, 0.4), (8.0, 2.8, -0.8), (10.0, 2.2, -2.2)]
        base = 5.2
    fr = fringe_fn(strands, base)
    m.fringe = fr
    m.bang_edges = [(a[0] + b[0]) / 2.0 for a, b in zip(strands, strands[1:])]
    m.fringe_base = base
    xw = 8.2 if style == "bob" and not male else 8.6

    def window(x, y, z):
        # the face opening cut out of the hair: front half, between the side locks, under the fringe
        w = max(abs(x) - xw, y - fr(x), -z + 0.5)
        # and the cheeks: side hair stays behind the face (so the side view shows the profile)
        return min(w, max(y - base + 1.5, -z - 0.4, xw - 0.6 - abs(x)))

    cap_r = (12.4, 12.8, 11.9) if not male else (12.2, 12.4, 11.7)

    def cap(x, y, z):
        d = ellip(x, y - 2.0, z + 0.6, *cap_r)
        if style == "bob" and not male:  # a round, blunt bob to the jaw
            d = smin(d, max(ellip(x, y + 1.0, z + 0.9, 13.6, 13.0, 12.8), -y - 11.6), 2.0)
        elif style == "long" and not male:  # the back curtain (the locks below carry it down)
            d = smin(d, max(ellip(x, y + 1.0, z + 1.2, 13.0, 12.4, 12.4), -y - 15.0), 2.0)
        else:  # a tidy nape
            d = smin(d, max(ellip(x, y + 0.5, z + 1.4, 12.4, 11.8, 11.8), -y - 5.0), 1.5)
        return max(d, -window(x, y, z))
    m.add("hair", cap, "hair")

    def clump(name, a, b, r0, r1=0.4):
        m.add(name, lambda x, y, z: capsule(x, y, z, a, b, r0, r1), "hair")

    def locks(name, pts, r0, r1=0.4):
        m.add(name, lambda x, y, z: chain(x, y, z, pts, r0, r1), "hair")

    # locks framing the face: (end y, radius, end radius)
    if male:
        frame = {"short": (-7.0, 2.0, 0.4), "long": (-12.0, 2.6, 0.4), "ponytail": (-8.0, 2.2, 0.4),
                 "twin": (-8.0, 2.2, 0.4), "bob": (-9.5, 2.4, 0.4)}[style]
    else:
        frame = {"short": (-8.0, 2.4, 0.4), "long": (-19.0, 3.4, 0.6), "ponytail": (-13.0, 2.4, 0.4),
                 "twin": (-10.0, 2.3, 0.4), "bob": (-11.4, 2.7, 1.5)}[style]
    for sx in (-1, 1):
        e = frame[0]
        curl = 0.6 if style == "bob" and not male else 0.0
        locks("lock", [(sx * 9.4, 5.0, 1.8), (sx * 10.0, -1.0, 1.6), (sx * 9.8, e * 0.6, 1.2), (sx * (9.0 - curl), e, 0.8)],
              frame[1], frame[2])

    if not male and style == "short":  # pixie: pointed tufts at the nape and over the ears
        for sx in (-1, 1):
            clump("tuft", (sx * 9.8, 0.0, -3.0), (sx * 11.6, -7.6, -3.6), 2.6)
            clump("tuft", (sx * 5.4, -1.0, -8.6), (sx * 6.6, -8.6, -9.4), 2.6)
            clump("tuft", (sx * 11.0, 6.0, -2.0), (sx * 13.6, 3.0, -3.0), 2.2)
        clump("tuft", (0.0, -1.0, -9.6), (0.4, -9.4, -10.4), 2.6)
    if male and style in ("short", "twin", "ponytail"):  # spiky crop: clumps sticking out of the crown + nape
        for sx in (-1, 1):
            clump("spike", (sx * 7.0, 9.0, -4.0), (sx * 12.0, 9.6, -7.6), 3.0)
            clump("spike", (sx * 9.4, 4.0, -4.4), (sx * 13.6, 3.0, -6.4), 2.8)
            clump("spike", (sx * 4.4, 7.0, -8.6), (sx * 7.6, 6.0, -13.8), 2.8)
            clump("spike", (sx * 7.0, -1.0, -7.0), (sx * 9.6, -6.6, -9.6), 2.6)
            clump("spike", (sx * 3.0, 11.0, 1.0), (sx * 5.0, 14.6, -1.0), 2.6)
        clump("spike", (0.0, 9.0, -7.0), (0.0, 11.4, -13.6), 3.0)
        clump("spike", (0.0, 1.0, -10.0), (0.0, -5.4, -13.0), 2.8)
    if male and style == "bob":  # shaggy layers to the collar
        for sx in (-1, 1):
            clump("tuft", (sx * 9.6, 2.0, -3.4), (sx * 11.6, -8.6, -4.2), 3.0)
            clump("tuft", (sx * 5.6, 0.0, -8.6), (sx * 7.0, -9.4, -9.6), 3.0)
        clump("tuft", (0.0, 0.0, -10.0), (0.0, -10.0, -10.6), 3.0)
    if male and style == "long":  # a layered wolf cut to the shoulders
        for k, lx in enumerate((-9.0, -4.6, 0.0, 4.6, 9.0)):
            end = (-15.0, -17.0, -18.0, -17.0, -15.0)[k]
            locks("sub", [(lx * 0.9, 0.0, -8.4), (lx * 1.1, -9.0, -8.4), (lx * 1.12, end, -7.4)], 3.4)
    if style == "long" and not male:  # the long fall down the back: broad clumps, pointed tips
        for k, lx in enumerate((-7.6, 0.0, 7.6)):
            end = (-28.0, -31.0, -27.6)[k]
            locks("sub", [(lx * 0.85, -2.0, -8.0), (lx * 1.1, -14.0, -7.8), (lx * 1.04, end, -6.6)], 5.8, 0.6)
        for sx in (-1, 1):  # a second layer beside the face
            locks("lock", [(sx * 10.6, 2.0, -1.6), (sx * 11.4, -8.0, -1.6), (sx * 10.8, -20.0, -1.8), (sx * 9.8, -24.0, -2.0)], 3.6, 0.6)
    if style == "bob" and not male:  # the bob's ends: soft points curling in at the jaw
        for sx in (-1, 1):
            clump("tuft", (sx * 11.2, -6.0, -1.0), (sx * 10.2, -12.6, 0.6), 2.4)
            clump("tuft", (sx * 9.4, -6.0, -6.6), (sx * 8.4, -12.6, -6.8), 2.4)
        clump("tuft", (0.0, -6.0, -10.8), (0.0, -12.0, -10.4), 2.6)

    if style == "ponytail":
        flip = 3.5 if officer else 0.0
        tie = (0.0, 8.5, -11.4)
        m.add("tie", lambda x, y, z: ellip(x - tie[0], y - tie[1], z - tie[2], 2.4, 2.2, 1.8), "acc" if not officer else "gold")
        tl = 0.7 if male else 1.2
        pts = [(0, 9.5, -12.6), (flip * 0.4, 6.4, -17.0), (flip, -4 * tl, -18.0), (flip * 1.5, -15 * tl, -16.0), (flip * 1.8, -23 * tl, -13.4)]
        locks("tail", pts, 4.6, 0.5)
        locks("tail", [(0, 9.0, -13.0), (flip * 0.4 - 1.8, 4.0, -18.4), (flip - 2.6, -8 * tl, -18.4), (flip * 1.5 - 1.6, -18 * tl, -15.6)], 2.6, 0.4)
    if style == "twin":
        for sx in (-1, 1):
            tie = (sx * 11.2, 7.5, -2.8)
            m.add("tie", lambda x, y, z, t=tie: ellip(x - t[0], y - t[1], z - t[2], 1.8, 2.4, 2.2), "acc")
            ln = 0.75 if male else 1.0
            pts = [(sx * 12.6, 7.0, -3.2), (sx * 16.4, 1.0, -3.6), (sx * 17.2, -10 * ln, -3.4), (sx * 16.0, -20 * ln, -2.6),
                   (sx * 13.8, -25 * ln, -1.4)]
            locks("tail", pts, 4.2, 0.5)
            locks("tail", [(sx * 13.4, 5.0, -3.0), (sx * 14.4, -6 * ln, -1.0), (sx * 13.0, -16 * ln, 0.4)], 2.2, 0.4)
    if style in ("short", "twin", "bob") and not officer and (not male or style == "bob"):  # ahoge
        m.add("ahoge", lambda x, y, z: chain(x, y, z, [(0.4, 13.6, 0.0), (1.4, 16.8, 1.2), (3.4, 17.6, 2.4)], 1.0, 0.55), "hair")
    if officer:  # Kurenai's sensor headband: a gold band over the crown, sensor pods at the temples
        def band(x, y, z):
            d = ellip(x, y - 2.0, z + 0.2, 12.9, 13.3, 12.4)
            return max(d, abs(z - 0.6) - 1.0, -y + 4.0)
        m.add("band", band, "gold")
        for sx in (-1, 1):
            m.add("pod", lambda x, y, z, sx=sx: rbox(x, y, z, (sx * 12.6, 3.6, 0.6), (1.6, 2.6, 2.4), 0.8), "acc")
            m.add("sensor", lambda x, y, z, sx=sx: rbox(x, y, z, (sx * 13.9, 3.6, 0.9), (0.6, 1.3, 1.1), 0.3), "glow")

    # stamped features (head-space anchor on the face surface)
    m.features = [("eye", -4.7, -5.1, -1), ("eye", 4.7, -5.1, 1), ("mouth", 0.0, -10.4, 0), ("nose", 0.0, -8.2, 0)]
    if not male:
        m.features += [("blush", -6.8, -8.8, -1), ("blush", 6.8, -8.8, 1)]
    else:
        m.features = [("eye", -4.5, -4.7, -1), ("eye", 4.5, -4.7, 1), ("mouth", 0.0, -10.6, 0), ("nose", 0.0, -8.0, 0),
                      ("brow", -4.8, -1.0, -1), ("brow", 4.8, -1.0, 1)]
    return m


## The Hotaru flight's grey headset band: off (the Developer 2026-10-13). Keep it False: no headsets on any
## character is a standing rule (the Developer 2026-10-25, tools/gpt-room/README.md "Standing art rules").
HEADSET = False


def headset(m: Model):
    """The Hotaru flight's headset (all six portraits): a grey band across the forehead, a lime sensor pod at
    the left temple (screen right)."""
    def band(x, y, z):
        outer = ellip(x, y - 2.0, z + 0.4, 12.9, 13.3, 12.5)
        return max(outer, -ellip(x, y - 2.0, z + 0.4, 11.6, 12.0, 11.2), abs(y - 5.0 + 0.22 * z) - 0.55)
    if not HEADSET:
        return  # (the Developer 2026-10-13: the grey headband off every chibi)
    m.add("band", band, "metal")
    m.add("pod", lambda x, y, z: rbox(x, y, z, (12.9, 4.0, 0.6), (1.6, 3.0, 2.8), 0.8), "metal")
    m.add("sensor", lambda x, y, z: rbox(x, y, z, (14.3, 4.2, 1.2), (0.6, 1.6, 1.4), 0.3), "glow")


def bangs(m: Model, strands, r0=1.5):
    """Fringe strands falling over the headset band (so it doesn't read as a flat cut): [(x0, y0, x1, y1)],
    laid just outside the band's surface."""
    def zs(x, y):
        k = 1.0 - (x / 12.9) ** 2 - ((y - 2.0) / 13.3) ** 2
        return -0.4 + 12.5 * math.sqrt(max(k, 0.0)) + 0.8
    for x0, y0, x1, y1 in strands:
        a = (x0, y0, zs(x0, y0))
        b = (x1, y1, zs(x1, y1) - 0.6)
        m.add("bang", lambda x, y, z, a=a, b=b: capsule(x, y, z, a, b, r0, 0.45), "hair")


def _drop(m: Model, *names):
    m.parts = [p for p in m.parts if p[0] not in names]


def cast(row: str) -> Model:
    """Hotaru Flight, matched to their portraits (hair shape here, colours in Chibi.CAST_LOOKS)."""
    if row == "s1":  # 1st Lt. Tachibana: long dark hair, a thick braid over her right shoulder; a sharp eye, a smirk
        m = human(False, "long", False)
        beads = [(-10.0, -6.0, 3.0), (-11.2, -10.6, 5.2), (-11.8, -15.0, 6.6), (-11.8, -19.4, 7.2), (-11.4, -23.6, 7.2), (-10.8, -27.4, 6.8)]
        for k, b in enumerate(beads):
            r = 3.4 - k * 0.2
            m.add("braid", lambda x, y, z, b=b, r=r: ellip(x - b[0], y - b[1], z - b[2], r, r * 1.25, r), "hair" if k % 2 == 0 else "hair_d")
        m.add("tie", lambda x, y, z: ellip(x + 10.6, y + 30.0, z - 6.6, 1.6, 1.3, 1.6), "acc")
        m.add("tip", lambda x, y, z: chain(x, y, z, [(-10.6, -30.4, 6.6), (-10.2, -33.6, 6.2)], 1.6, 0.6), "hair")
        bangs(m, [(-1.0, 9.0, -6.0, 0.0), (-3.0, 9.0, -8.6, -1.5), (1.0, 9.0, 6.0, 0.0), (3.0, 9.0, 8.6, -1.5), (-5.5, 8.0, -10.0, -2.0)])
        m.eye, m.mouth = "eye_o", "mouth_o"
    elif row == "s2":  # Kaede Morishita: long auburn hair, half up in a little bun at the back
        m = human(False, "long", False)
        m.add("bun", lambda x, y, z: ellip(x - 3.4, y - 12.2, z + 7.8, 5.0, 4.4, 4.6), "hair")
        m.add("tie", lambda x, y, z: ellip(x - 2.8, y - 10.6, z + 4.6, 2.4, 1.4, 2.0), "acc")
        bangs(m, [(-2.0, 9.0, -0.8, -0.5), (-4.0, 9.0, -6.4, -1.0), (2.0, 9.0, 4.0, -0.5), (4.5, 8.5, 8.8, -1.8), (-6.5, 8.0, -9.6, -2.0)])
    elif row == "s3":  # Shun Ogata: spiky black hair, a cocky grin
        m = human(True, "short", False)
        _drop(m, "ahoge", "spike")
        spikes = [((0.0, 10.0, 0.0), (2.0, 15.6, 3.0)), ((-5.6, 9.0, -1.0), (-10.8, 13.6, 0.0)), ((5.6, 9.0, -1.0), (11.0, 13.0, -0.6)),
                  ((-8.8, 5.0, -3.0), (-15.0, 8.6, -4.0)), ((8.8, 5.0, -3.0), (15.2, 8.0, -4.4)), ((-3.0, 8.0, -8.0), (-6.0, 14.0, -13.6)),
                  ((3.0, 8.0, -8.0), (5.4, 13.0, -14.0)), ((-2.0, 9.0, 4.0), (-3.6, 15.0, 7.6)), ((3.6, 9.0, 4.0), (6.6, 14.4, 7.0)),
                  ((-8.0, -2.0, -6.0), (-12.8, -6.0, -9.0)), ((8.0, -2.0, -6.0), (12.8, -6.4, -9.0)), ((0.0, 0.0, -10.0), (0.0, -4.0, -15.6))]
        for a, b in spikes:
            m.add("hair", lambda x, y, z, a=a, b=b: capsule(x, y, z, a, b, 3.6, 0.5), "hair")
        bangs(m, [(-2.0, 10.0, -5.0, -1.0), (1.0, 10.0, 3.0, -1.6), (3.5, 9.5, 7.6, 0.0), (-5.0, 9.0, -9.0, 0.5), (0.0, 10.0, -1.0, 0.0)], 1.8)
        m.eye, m.mouth = "eye_m", "mouth_grin"
    elif row == "s5":  # Rin Kurosawa: a black bob, a cold half-lidded stare, no blush
        m = human(False, "bob", False)
        _drop(m, "ahoge")
        m.features = [f for f in m.features if f[0] != "blush"]
        for sx in (-1, 1):
            m.add("lock", lambda x, y, z, sx=sx: chain(x, y, z, [(sx * 8.6, 2.0, 5.0), (sx * 8.8, -6.0, 5.6), (sx * 8.0, -13.0, 5.0)], 1.8, 0.4), "hair")
        bangs(m, [(-1.5, 9.0, -2.0, -0.8), (1.5, 9.0, 2.4, -0.8), (-4.5, 8.5, -5.2, -0.8), (4.5, 8.5, 5.4, -0.8)], 1.6)
        m.eye = "eye_c"
    elif row == "s6":  # Haruto Iwasaki: messy light-brown hair (shaggy layers), nervous (a sweat drop)
        m = human(True, "bob", False)
        tufts = [((-7.0, 8.0, 2.0), (-12.4, 9.0, 4.4)), ((7.4, 7.0, 1.0), (13.0, 6.0, 3.0)), ((0.0, 4.0, -10.0), (1.0, 0.0, -15.0))]
        for a, b in tufts:
            m.add("hair", lambda x, y, z, a=a, b=b: capsule(x, y, z, a, b, 2.8, 0.5), "hair")
        bangs(m, [(-2.0, 10.0, -4.0, -1.0), (1.0, 10.0, 2.0, -1.8), (3.5, 9.5, 6.4, -0.6), (-5.0, 9.0, -8.4, 0.0), (6.0, 9.0, 9.4, 1.0)], 1.7)
        m.mouth = "mouth_nerv"
        m.features = m.features + [("sweat", 8.0, 1.0, 1)]
    elif row == "s4":  # Yuma Kirishima: neat short dark hair, a straight fringe to the brows, a cowlick; a set, determined stare
        m = human(True, "short", False)
        _drop(m, "spike")
        bangs(m, [(-1.0, 10.0, -1.4, -1.6), (1.6, 10.0, 2.4, -1.6), (-4.0, 9.5, -5.2, -1.2), (4.4, 9.5, 5.8, -1.2), (-7.0, 8.5, -9.2, -0.6), (7.2, 8.5, 9.4, -0.6)], 1.7)
        m.eye = "eye_m"
    elif row == "s8":  # Hinata Asakura: a messy copper tomboy bob, one side pinned back with two yellow clips, a
        # cowlick (the ahoge), a lopsided fang grin, a plaster across her nose, freckles
        m = human(False, "short", False)
        _drop(m, "lock")
        # the open side (screen right): a shaggy lock to the jaw; the pinned side (screen left): short, tucked back
        m.add("lock", lambda x, y, z: chain(x, y, z, [(9.4, 5.0, 1.8), (10.2, -1.0, 1.6), (10.0, -6.0, 1.2), (9.0, -11.0, 0.8)], 2.6, 0.5), "hair")
        m.add("lock", lambda x, y, z: chain(x, y, z, [(-9.6, 5.0, -0.6), (-10.6, 0.0, -1.8), (-10.4, -4.6, -2.6)], 2.2, 0.5), "hair")
        # messy ends at the jaw/nape and a couple of flicks out of the crown
        messy = [((10.8, -2.0, -2.0), (12.6, -10.4, -1.4)), ((9.0, -4.0, -7.0), (10.6, -11.4, -7.8)),
                 ((-9.0, -4.0, -7.0), (-10.4, -10.6, -8.0)), ((0.0, -4.0, -10.4), (1.0, -11.0, -10.6)),
                 ((-6.0, 10.0, -6.0), (-11.4, 12.4, -8.6)), ((6.0, 11.0, -5.0), (10.4, 14.0, -7.4))]
        for a, b in messy:
            m.add("tuft", lambda x, y, z, a=a, b=b: capsule(x, y, z, a, b, 2.6, 0.5), "hair")
        # two yellow clips holding the screen-left side back, above the ear
        for c0, c1 in (((-8.6, 3.4, 7.6), (-10.6, 0.4, 6.0)), ((-10.6, 3.8, 5.6), (-12.0, 0.6, 3.6))):
            m.add("clip", lambda x, y, z, a=c0, b=c1: capsule(x, y, z, a, b, 0.75, 0.75), "gold")
        bangs(m, [(-2.0, 10.0, -6.4, 0.4), (-4.5, 9.5, -9.4, 1.6), (1.0, 10.0, 2.6, -1.4), (3.5, 9.5, 6.4, -0.8), (6.0, 9.0, 9.6, -1.6)], 1.7)
        m.mouth = "mouth_fang"
        m.features = m.features + [("plaster", 0.0, -7.6, 0), ("freckle", -5.6, -7.8, -1), ("freckle", 5.6, -7.8, 1)]
    else:  # s7 Daichi Fujimura: a farm boy's buzz cut, tan, quiet
        m = human(True, "short", False)
        _drop(m, "hair", "lock", "ahoge", "spike", "tuft", "sub")

        def buzz(x, y, z):
            d = ellip(x, y - 1.6, z + 0.2, 11.0, 12.0, 10.8)
            return max(d, -max(y - 5.6 + 0.3 * abs(x) * 0.2, -z - 1.0), -max(y + 2.0, abs(x) - 9.6))
        m.add("hair", buzz, "hair")
        m.mouth = "mouth_smile"
    headset(m)
    return m


def _cropped(m: Model, low_side=-3.0, low_back=-7.0, top=9.0):
    """Short-cropped hair (army regulation): a close shell over the skull, sideburns to the ear tops, a tapered nape;
    the face opening cut out in front. Only the sides / nape show under a helmet or cap."""
    _drop(m, "hair", "lock", "ahoge", "spike", "tuft", "sub")

    def crop(x, y, z):
        d = ellip(x, y - 1.6, z + 0.4, 11.2, 12.2, 11.2)
        d = max(d, -max(y - 4.5, 2.0 - z))                    # the face
        low = low_side + (low_back - low_side) * min(max(-z / 8.0, 0.0), 1.0)
        return max(d, low - y, y - top)                        # (the top stays under the helmet / cap)
    m.add("hair", crop, "hair")


def _peaked_cap(m: Model, general: bool):
    """A dress cap: a flared crown (ACC), a dark band (ACC_D) with a gold chin cord across the front, a gold badge,
    a black visor sloping down over the brow; the general's visor edge is gold (oak-leaf braid) + a double cord."""
    def y_bot(z):
        return 3.4 - 0.07 * z                                 # sits a little lower at the front

    def crown(x, y, z):
        yb = y_bot(z)
        r = 11.9 + 0.26 * max(y - yb - 2.6, 0.0)               # flares out above the band
        zc = -0.4 + 0.08 * max(y - yb - 2.6, 0.0) * 2.0      # the top pushed forward
        cyl = math.sqrt(x * x + (z - zc) * (z - zc)) - r
        top = y - (yb + 9.0 + 0.08 * z)                       # top tilts up at the front
        return max(cyl, top, yb + 2.6 - y)
    m.add("crown", crown, "acc")

    def band(x, y, z):
        yb = y_bot(z)
        cyl = math.sqrt(x * x + (z + 0.4) * (z + 0.4)) - 12.1
        return max(cyl, yb - y, y - (yb + 2.8))
    m.add("band", band, "acc_d")
    # the chin cord across the front of the band (gold); the general has a second one
    for k, dy in enumerate((0.9, 2.0) if general else (1.1,)):
        def cord(x, y, z, dy=dy):
            yb = y_bot(z)
            cyl = math.sqrt(x * x + (z + 0.4) * (z + 0.4)) - 12.35
            return max(cyl, abs(y - (yb + dy)) - 0.42, 3.0 - z)
        m.add("cord", cord, "gold")
    for sx in (-1, 1):  # the cord's buttons at the visor ends
        m.add("button", lambda x, y, z, sx=sx: ellip(x - sx * 10.0, y - (y_bot(6.5) + 1.0), z - 6.9, 0.9, 0.9, 0.9), "gold")
    # the badge on the crown front (above the band)
    m.add("badge", lambda x, y, z: ellip(x, y - (y_bot(12.0) + 4.4), z - 12.2, 1.5, 1.6, 0.9), "gold")

    def visor_d(x, y, z, grow=0.0):
        yb = y_bot(z)
        s = abs(y - (yb + 0.2 - 0.30 * max(z - 6.0, 0.0))) - 0.55 - grow
        disk = math.sqrt(x * x / 1.0 + ((z - 2.0) * 1.12) ** 2) - 14.2
        return max(s, disk, 4.0 - z)
    m.add("visor", visor_d, "black")
    if general:  # gold braid round the visor's edge
        def braid(x, y, z):
            yb = y_bot(z)
            s = abs(y - (yb + 0.2 - 0.30 * max(z - 6.0, 0.0))) - 0.62
            disk = math.sqrt(x * x + ((z - 2.0) * 1.12) ** 2) - 14.2
            return max(s, disk, -(disk + 2.2), 4.0 - z)
        m.add("braid", braid, "gold")
    m.brim_shadow = True


def extra(row: str) -> Model:
    """FIREFLIES' funeral: the honour guard's rifleman and the two senior officers (colours in their looks:
    hair -> HAIR, suit -> ACC = helmet / cap cloth)."""
    m = human(True, "short", False)
    if row == "army_helmet":  # a Japanese army rifleman: a rounded steel helmet with a slight brim, a chinstrap
        _cropped(m, -3.0, -4.6)

        def rim(z):
            return 1.2 + (0.22 * z if z > 0 else 0.34 * z)    # the rim: above the brows, down over the nape

        def shell(x, y, z):
            d = ellip(x, y - 2.6, z + 0.2, 13.4, 13.6, 13.6)
            return max(d, rim(z) - y)
        m.add("helmet", shell, "acc")

        def brim(x, y, z):  # a slight flare all round the rim
            d = ellip(x, y - 2.6, z + 0.2, 14.4, 14.0, 14.6)
            return max(d, abs(y - rim(z) - 0.55) - 0.6)
        m.add("brim", brim, "acc")
        for sx in (-1, 1):  # the chinstrap: from the rim over the ears, under the chin
            m.add("strap", lambda x, y, z, sx=sx: chain(x, y, z, [(sx * 12.6, 1.2, 0.6), (sx * 10.4, -6.0, 2.4),
                                                                (sx * 6.0, -12.6, 4.6), (0.0, -14.4, 5.0)], 0.6, 0.6), "acc_d")
        m.brim_shadow = True
        m.brow = "brow_st"
    elif row == "kuze_cap":  # Colonel Kuze: grey, cropped short, a severe lined face
        _cropped(m, -2.4, -3.6)
        _peaked_cap(m, False)
        m.eye, m.mouth, m.brow = "eye_s", "mouth_set", "brow_st"
        m.features = m.features + [("furrow", 0.0, -1.8, 0), ("fold", -3.6, -9.6, -1), ("fold", 3.6, -9.6, 1)]
    elif row == "kuze":  # Colonel Kuze bareheaded: the same grey crop (now with its top), the same severe face
        _cropped(m, -2.4, -3.6, 99.0)
        m.eye, m.mouth, m.brow = "eye_s", "mouth_set", "brow_st"
        m.features = m.features + [("furrow", 0.0, -1.8, 0), ("fold", -3.6, -9.6, -1), ("fold", 3.6, -9.6, 1)]
    else:  # general_cap: the silent Lieutenant General, older, white-grey
        _cropped(m, -2.4, -3.6)
        _peaked_cap(m, True)
        m.eye, m.mouth, m.brow = "eye_s", "mouth_m", "brow_st"
        m.features = m.features + [("bags", -4.5, -7.0, -1), ("bags", 4.5, -7.0, 1), ("fold", -3.8, -9.8, -1),
                                   ("fold", 3.8, -9.8, 1)]
    return m


def meme(kind: str) -> Model:
    m = Model()
    m.kind = kind
    if kind in ("frog", "apu", "peepo"):
        if kind == "frog":
            # Froge "Ace" Ribbit (2026-10-20; was Pepe, benched): Strike of docs/art/frog_squad_ref.webp: a narrower,
            # angular head tapering to the muzzle, eye bulges on top under heavy lids, a pale yellow-green throat and
            # lower jaw, a thin dark mouth line (no lips)
            head = lambda x, y, z: smin(smin(ellip(x, y + 2.8, z, 12.0, 9.6, 10.0), ellip(x, y + 5.6, z - 3.4, 9.4, 6.2, 7.6), 2.0),
                                        min(ellip(x + 5.0, y - 4.4, z - 3.4, 5.0, 5.0, 5.0), ellip(x - 5.0, y - 4.4, z - 3.4, 5.0, 5.0, 5.0)), 1.8)
            m.add("head", head, "skin")
            m.face = head
            m.add("throat", lambda x, y, z: max(head(x, y, z) - 0.25, y + 8.4, 2.0 - z), "cream")
            m.features = [("aceeye", -5.0, 4.4, -1), ("aceeye", 5.0, 4.4, 1), ("acemouth", 0, -8.0, 0), ("acenose", 0, -2.6, 0)]
        elif kind == "apu":
            # docs/art/apu_ref.png (the Developer's sheet): a big soft round baby-frog head, two eye bulges on top,
            # huge sparkly eyes under heavy sad lids, a small open brown-lipped mouth. No hat.
            head = lambda x, y, z: smin(ellip(x, y + 2.8, z, 12.8, 9.8, 10.6),
                                        min(ellip(x + 5.4, y - 4.6, z - 3.0, 5.8, 5.6, 5.4), ellip(x - 5.4, y - 4.6, z - 3.0, 5.8, 5.6, 5.4)), 1.6)
            m.add("head", head, "skin")
            m.face = head
            m.features = [("apueye", -5.4, 2.6, -1), ("apueye", 5.4, 2.6, 1), ("apumouth", 0.4, -6.8, 0)]
        else:
            head = lambda x, y, z: ellip(x, y + 1.5, z, 12.0, 10.6, 10.4)
            m.add("head", head, "skin")
            m.face = head
            for sx in (-1, 1):
                m.add("eyeball", lambda x, y, z, sx=sx: ellip(x - sx * 4.8, y - 1.5, z - 7.0, 4.6, 4.8, 3.6), "white")
            m.add("cap", lambda x, y, z: max(ellip(x, y - 4.0, z + 0.6, 10.4, 9.4, 10.0), 7.0 - y), "hair")
            m.features = [("peepoeye", -4.8, 1.2, -1), ("peepoeye", 4.8, 1.2, 1), ("smallmouth", 0, -8.0, 0)]
    elif kind in ("wojak", "doomer"):
        head = lambda x, y, z: smin(ellip(x, y - 1.5, z, 10.2, 12.6, 10.4), ellip(x, y + 6.0, z - 2.0, 7.6, 7.4, 7.6), 3.0)
        m.add("head", head, "skin")
        m.face = head
        for sx in (-1, 1):
            m.add("ear", lambda x, y, z, sx=sx: ellip(x - sx * 10.2, y + 1.0, z, 1.8, 3.0, 2.0), "skin")
        m.add("nose", lambda x, y, z: ellip(x, y + 3.6, z - 9.2, 1.4, 2.6, 1.6), "skin")
        m.features = [("sadeye", -4.2, -0.6, -1), ("sadeye", 4.2, -0.6, 1), ("linemouth", 0, -8.0, 0)]
        if kind == "doomer":
            m.add("beanie", lambda x, y, z: max(ellip(x, y - 3.2, z + 0.4, 11.4, 13.0, 11.4), 6.6 - y), "hair")
            m.add("cig", lambda x, y, z: capsule(x, y, z, (1.6, -8.4, 7.0), (2.6, -9.4, 11.6), 0.6, 0.6), "white")
            m.add("ember", lambda x, y, z: ellip(x - 2.7, y + 9.5, z - 12.2, 0.8, 0.8, 0.8), "glow")
            m.features += [("bags", -4.2, -2.4, -1), ("bags", 4.2, -2.4, 1)]
    elif kind == "doge":
        head = lambda x, y, z: smin(ellip(x, y + 0.5, z, 11.6, 10.6, 10.4), ellip(x, y + 4.4, z - 6.4, 5.8, 4.4, 5.6), 2.4)
        m.add("head", head, "skin")
        m.face = head
        m.add("muzzle", lambda x, y, z: max(ellip(x, y + 4.6, z - 7.0, 5.4, 4.0, 5.2), -z + 6.0), "cream")
        m.add("nose", lambda x, y, z: ellip(x, y + 2.4, z - 11.8, 1.8, 1.2, 1.2), "black")
        for sx in (-1, 1):
            m.add("ear", lambda x, y, z, sx=sx: chain(x, y, z, [(sx * 6.4, 7.6, -0.6), (sx * 8.8, 15.2, 0.4)], 3.4, 0.5), "skin")
            m.add("cheek", lambda x, y, z, sx=sx: max(ellip(x - sx * 7.0, y + 4.2, z - 3.6, 4.0, 3.6, 4.6), -z + 4.0), "cream")
        m.features = [("dogeeye", -4.6, 1.6, -1), ("dogeeye", 4.6, 1.6, 1), ("dogemouth", 0, -7.2, 0)]
    elif kind == "chad":
        head = lambda x, y, z: smin(rbox(x, y, z, (0, -6.0, 1.0), (9.0, 6.6, 7.8), 3.4), ellip(x, y - 1.6, z, 10.4, 11.4, 10.2), 2.5)
        m.add("head", head, "skin")
        m.face = head
        m.add("nose", lambda x, y, z: ellip(x, y + 3.2, z - 9.6, 1.4, 2.6, 1.6), "skin")
        m.add("hair", lambda x, y, z: max(smin(ellip(x, y - 4.4, z + 0.4, 11.4, 9.8, 11.4),
                                               ellip(x, y - 8.8, z - 5.6, 7.6, 3.4, 4.6), 2.0), 4.0 - y + 0.4 * z), "hair")
        for sx in (-1, 1):
            m.add("ear", lambda x, y, z, sx=sx: ellip(x - sx * 10.4, y + 0.6, z, 1.6, 2.8, 2.0), "skin")
        m.features = [("chadeye", -4.4, 0.6, -1), ("chadeye", 4.4, 0.6, 1), ("chadmouth", 0, -8.8, 0), ("stubble", 0, -10.4, 0),
                      ("brow", -4.6, 2.4, -1), ("brow", 4.6, 2.4, 1)]
    return m


# ------------------------------------------------------------------ stamps
# legend: L lash/line, D iris dark, I iris, J iris light, H shine, W eye white, s skin shade, d skin deep,
# M mouth, T tongue, B blush, w white, k black, g grey, l lip, c cream, h hair shade, o outline, '.' leave
LEG = {"L": LASH, "D": IRIS_D, "I": IRIS, "J": IRIS_L, "H": SHINE, "W": EYE_W, "s": SKIN_SH, "d": SKIN_DEEP,
       "M": MOUTH, "T": TONGUE, "B": BLUSH, "w": WHITE, "k": BLACK, "g": GREY, "l": LIP, "e": LIP_D, "c": CREAM,
       "h": HAIR_DEEP, "o": LINE, "S": SKIN}

# Eyes are drawn as the screen-LEFT eye (its outer corner on the left); the right eye is mirrored.
STAMPS = {
    # Human eyes are WIDER than tall (cute chibi anime eyes): a thick upper lash line with a flick at the outer
    # corner, a big round iris (dark top, light bottom), a shine at the upper outer side, a bit of eye white at
    # the inner corner. Closed (blink) = a soft downward lash curve.
    # women: 7 x 5, the heavier lash
    "eye_f": ["LLLLLL.",
              ".HHIDWL",
              ".HIDDW.",
              ".IJJIW.",
              "..JJ..."],
    "eye_f_34far": ["LLLLL",
                    "HHIDL",
                    "HIDJ.",
                    ".JJ.."],
    "eye_f_side": ["LLLL",
                   ".HHI",
                   ".IDJ",
                   "..J."],
    "eye_f_blink": [".......", ".......", "L.....L", ".LLLLL.", "......."],
    "eye_f_34far_blink": [".....", "L...L", ".LLL.", "....."],
    "eye_f_side_blink": ["....", "....", "LLL.", "...L"],
    # THE REFINE TRIAL (REFINE rows): a taller anime eye, 7 x 6: the upper lash ARCHED (high over the iris: a flat
    # lid read sleepy) with a wing at the outer corner, a big 2 x 2 shine at the upper outer side, a dark pupil,
    # the light iris pooling at the bottom, eye white at the inner corner, no lower lash (it read as eye bags).
    "eye_r": ["..LLLL.",
              ".LLDDDL",
              "LHHDDIW",
              ".HHkDIW",
              ".DIIIJW",
              "..JJJ.."],
    "eye_r_34far": [".LLL.",
                    "LLDDL",
                    "HHDI.",
                    "HkIJ.",
                    ".JJ.."],
    "eye_r_side": [".LL.",
                   "LLDL",
                   ".HHD",
                   ".IkJ",
                   "..J."],
    "eye_r_blink": [".......", ".......", "L.....L", ".LLLLL.", ".......", "......."],
    "eye_r_34far_blink": [".....", "L...L", ".LLL.", ".....", "....."],
    "eye_r_side_blink": ["....", "....", "LLL.", "...L", "...."],
    # a small soft mouth; talking: open, the tongue showing
    "mouth_r": ["dd"],
    "mouth_r_talk": ["dMMd", ".TT."],
    # men: 6 x 4, a straighter lid
    "eye_m": ["LLLLLL",
              ".HIDWL",
              ".IDDW.",
              ".IJJI.",
              "..JJ.."],
    "eye_m_34far": ["LLLLL",
                    "HIDDL",
                    "IDJI.",
                    ".JJ.."],
    "eye_m_side": ["LLLL",
                   ".HID",
                   ".IJ.",
                   "..J."],
    "eye_m_blink": ["......", "......", "L....L", ".LLLL.", "......"],
    "eye_m_34far_blink": [".....", ".....", "L...L", ".LLL."],
    "eye_m_side_blink": ["....", "....", "LLL.", "...L"],
    # the captain / Tachibana: a sharper, narrower eye with a lower lid line (a confident look)
    "eye_o": ["LLLLLLL",
              ".HHIDWL",
              ".IDJIW.",
              "..sss.."],
    "eye_o_34far": ["LLLLL", "HIDDL", "IDJ..", ".ss.."],
    "eye_o_side": ["LLLL", ".HDL", ".JJ.", "..s."],
    "eye_o_blink": [".......", "LLLLLL.", ".LLLL..", "......."],
    "eye_o_34far_blink": [".....", "LLLLL", ".LLL.", "....."],
    "eye_o_side_blink": ["....", "LLLL", "....", "...."],
    # Kurosawa: a heavy, half-lowered lid and no shine (cold)
    "eye_c": ["LLLLLL.",
              ".LLLLLL",
              ".IDDIW.",
              ".IJJIW.",
              "..JJ..."],
    "eye_c_34far": ["LLLLL", "LLLLL", "DDIJ.", ".JJ.."],
    "eye_c_side": ["LLLL", "LLLL", ".DI.", "...."],
    "eye_c_blink": [".......", ".......", ".......", "LLLLLL.", "......."],
    "eye_c_34far_blink": [".....", ".....", "LLLLL", "....."],
    "eye_c_side_blink": ["....", "....", "LLLL", "...."],
    "mouth_grin": ["...d", "dwwd"],      # Ogata: a lopsided toothy grin
    "mouth_grin_talk": ["...d", "dMTd"],
    "mouth_smile": ["d..d", ".dd."],     # Fujimura: a small, kind smile
    "mouth_smile_talk": ["dMMd", ".TT."],
    "mouth_nerv": [".d.d", "d.d."],      # Iwasaki: a wobbly, nervous mouth
    "mouth_nerv_talk": ["dMd", ".T."],
    "mouth_fang": ["....d", "dwwkd", ".ddd."],  # Asakura: a lopsided toothy grin (the fang: the tooth beside the gap)
    "mouth_fang_talk": ["....d", "dwwkd", "dMTMd", ".ddd."],
    "plaster": ["gccg"],                   # a plaster across the nose
    "freckle": ["d.d"],
    "sweat": [".w", "wg"],
    "mouth": ["dd"],
    "mouth_talk": ["MM", "TT"],
    "mouth_o": [".d", "d."],           # smirk
    "mouth_o_talk": ["MM", "TT"],
    "mouth_m": ["ddd"],
    "mouth_m_talk": ["dMd", ".T."],
    "mouth_side": ["d"],
    "mouth_side_talk": ["M", "T"],
    "nose": ["s"],
    "blush": ["BB"],
    "brow": ["hhh"],
    # the funeral's officers / rifleman: a stern brow (the inner end pulled down), a narrow hard eye with a lower
    # lid and no shine, a set frown, age lines (a furrow between the brows, folds beside the mouth)
    "brow_st": ["hhh.", "..hh"],
    "eye_s": ["LLLLLL",
              ".WDIWL",
              "..ss.."],
    "eye_s_34far": ["LLLLL", "WDIL.", ".ss.."],
    "eye_s_side": ["LLLL", ".DI.", "..s."],
    "eye_s_blink": ["......", "LLLLLL", "..ss.."],
    "eye_s_34far_blink": [".....", "LLLLL", ".ss.."],
    "eye_s_side_blink": ["....", "LLLL", "..s."],
    "mouth_set": ["dddd"],
    "mouth_set_talk": ["dMMd", ".dd."],
    "furrow": ["s.s"],
    "fold": ["s", "s"],
    "brow_side": ["hh"],
    # meme faces
    "frogeye": ["ggggg",
                "wwwww",
                "wwkkw",
                ".www."],
    "frogeye_blink": ["ggggg", "ggggg", "LLLLL", "....."],
    # Ace: a heavy skin lid over the top half, white with a green-gold iris and a dark pupil below it
    "aceeye": ["sssss",
               "LLLLL",
               "WDkIW",
               ".WWW."],
    "aceeye_blink": ["sssss", "sssss", "LLLLL", "....."],
    "acemouth": ["ddddddddddd"],
    "acenose": ["d..d"],
    "acemouth_talk": ["ddMMMMMMMdd", "...MTTTM..."],
    "frogmouth": ["....."],
    "frogmouth_talk": ["kkkkk", ".TTT."],
    # apu: big glossy pupils with two sparkles under a heavy lid that droops to the outer corner (sad + cute)
    "apueye": ["..sss..",
               "sLLLLLL",
               "LkHHkkW",
               "WkHkkkW",
               "WkkkkHW",
               "WWkkkWW",
               ".WWWWW."],
    "apueye_blink": ["..sss..",
                     "sssssss",
                     "sssssss",
                     "sssssss",
                     "sssssss",
                     "LLLLLLL",
                     "......."],
    # side view (face to screen right): a narrow eye, painted on the head only (Chibi side cells)
    "apueye_side": ["sss.",
                    "LLLL",
                    "WkHk",
                    "Wkkk",
                    ".Wkk"],
    "apueye_side_blink": ["sss.",
                          "ssss",
                          "ssss",
                          "LLLL",
                          "...."],
    "apumouth": [".eee.",
                 "lkkkl",
                 ".lll."],
    "apumouth_talk": [".eee.",
                      "lkkkl",
                      "lkTkl",
                      ".lll."],
    "peepoeye": ["wwww",
                 "wkkw",
                 "wkHw",
                 "wwww"],
    "peepoeye_blink": ["LLLL", "LLLL", "....", "...."],
    "smallmouth": ["ll"],
    "smallmouth_talk": ["kk", "TT"],
    "sadeye": ["L....",
               ".LL..",
               "..LLL",
               ".kk.."],
    "sadeye_blink": ["L....", ".LL..", "..LLL", "....."],
    "bags": ["sss"],
    "linemouth": ["dddd"],
    "linemouth_talk": ["dddd", ".MM."],
    "dogeeye": ["kkk.",
                ".kk.",
                "...."],
    "dogeeye_blink": ["....", "kkkk", "...."],
    "dogemouth": ["d..d", ".dd."],
    "dogemouth_talk": ["dMMd", ".TT."],
    "chadeye": ["LLLL", ".kH."],
    "chadeye_blink": ["....", "LLLL"],
    "chadmouth": ["dddd"],
    "chadmouth_talk": ["dMMd"],
    "stubble": ["s.s.s.s", ".s.s.s."],
}


# ------------------------------------------------------------------ rendering
def to_view(p, yaw):
    """head space -> view space (x right, y up, z toward the viewer)."""
    x, y, z = p
    c, s = math.cos(yaw), math.sin(yaw)
    x1 = x * c + z * s
    z1 = -x * s + z * c
    cp, sp = math.cos(PITCH), math.sin(PITCH)
    y2 = y * cp - z1 * sp
    z2 = y * sp + z1 * cp
    return x1, y2, z2


def from_view(v, yaw):
    x2, y2, z2 = v
    cp, sp = math.cos(PITCH), math.sin(PITCH)
    y = y2 * cp + z2 * sp
    z1 = -y2 * sp + z2 * cp
    c, s = math.cos(yaw), math.sin(yaw)
    x = x2 * c - z1 * s
    z = x2 * s + z1 * c
    return x, y, z


NECK = (0.0, -13.6, -1.6)   # head-space point placed on ANCHOR


def render(model: Model, yaw_deg: float):
    """-> (mat grid [name or None], shade [0..2], depth grid, part-name grid, head-space hit points)"""
    yaw = math.radians(yaw_deg)
    nv = to_view(NECK, yaw)
    ox = ANCHOR[0] - nv[0] * SCALE
    oy = ANCHOR[1] + nv[1] * SCALE
    light = (-0.55, 0.62, 0.56)
    ln = length3(*light)
    light = (light[0] / ln, light[1] / ln, light[2] / ln)
    mats = [[None] * W for _ in range(H)]
    shade = [[1] * W for _ in range(H)]
    depth = [[-1e9] * W for _ in range(H)]
    names = [[None] * W for _ in range(H)]
    hits = [[None] * W for _ in range(H)]
    lams = [[0.0] * W for _ in range(H)]
    sdf = model.sdf
    for j in range(H):
        for i in range(W):
            vx = ((i + 0.5) - ox) / SCALE
            vy = (oy - (j + 0.5)) / SCALE
            t = 40.0
            hit = None
            for _ in range(220):
                p = from_view((vx, vy, t), yaw)
                d = sdf(*p)
                if d < 0.04:
                    hit = p
                    break
                t -= max(d * 0.85, 0.06)
                if t < -40.0:
                    break
            if hit is None:
                continue
            part = model.hit_part(*hit)
            e = 0.25
            nx = sdf(hit[0] + e, hit[1], hit[2]) - sdf(hit[0] - e, hit[1], hit[2])
            ny = sdf(hit[0], hit[1] + e, hit[2]) - sdf(hit[0], hit[1] - e, hit[2])
            nz = sdf(hit[0], hit[1], hit[2] + e) - sdf(hit[0], hit[1], hit[2] - e)
            nl = length3(nx, ny, nz) or 1.0
            n = to_view((nx / nl, ny / nl, nz / nl), yaw)
            lam = n[0] * light[0] + n[1] * light[1] + n[2] * light[2]
            mat = part[2]
            if mat == "skin" and model.kind == "human":
                s = 0 if lam > 0.97 else (1 if lam > -0.4 else 2)
            else:
                s = 0 if lam > 0.74 else (1 if lam > 0.12 else 2)
            mats[j][i] = mat
            shade[j][i] = s
            depth[j][i] = t
            names[j][i] = part[0]
            hits[j][i] = hit
            lams[j][i] = lam
    return mats, shade, depth, names, hits, (ox, oy), lams


def project(p, yaw, org):
    v = to_view(p, yaw)
    return org[0] + v[0] * SCALE, org[1] - v[1] * SCALE, v[2]


def face_point(model, x, y):
    """Head-space point on the face surface in front of (x, y)."""
    z = 20.0
    for _ in range(200):
        d = model.face(x, y, z)
        if d < 0.03:
            break
        z -= max(d * 0.8, 0.05)
    return (x, y, z)


def stamp(grid, key, cx, cy, flip, only=None):
    """Stamps STAMPS[key] centred on (cx, cy); flip mirrors it. `only` = set of indices it may paint over."""
    rows = STAMPS[key]
    h = len(rows)
    w = max(len(r) for r in rows)
    x0 = int(round(cx - w / 2.0))
    y0 = int(round(cy - h / 2.0))
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == ".":
                continue
            cc = (w - 1 - c) if flip else c
            x, y = x0 + cc, y0 + r
            if 0 <= x < W and 0 <= y < H:
                if only is not None and grid[y][x] not in only:
                    continue
                grid[y][x] = LEG[ch]


def hair_tone(model: Model, name: str, hp, lam: float) -> int:
    """A human hair pixel's palette index: 3 light tones, clump creases (running up from the lock tips and the
    notches between the bangs, never all the way to the crown) and a serrated anime shine band on the lit side."""
    x, y, z = hp
    idx = HAIR if lam > 0.3 else (HAIR_SH if lam > -0.45 else HAIR_DEEP)
    crease = False
    tri = 0.0
    if name == "hair":
        t = math.atan2(x, z + 2.0) * 1.45 + 0.5
        k = math.floor(t)
        f = t - k
        tri = 1.0 - abs(2.0 * f - 1.0)          # 1 at a lock's middle, 0 at its edges
        top = 2.6 - 4.4 * (((k * 7) % 5) / 5.0)  # each lock's crease starts at its own height
        if z < 5.0 and y < top and tri < 0.12 + 0.12 * min((top - y) / 7.0, 1.0):
            crease = True
        fb = model.fringe_base
        if z > 2.0 and y < fb + 2.4 and model.fringe is not None and y > model.fringe(x) - 0.2:
            # each bang is a clump: dark V creases up from the notches, the clump's lit middle stays mid-tone
            for bx in model.bang_edges:
                if abs(x - bx) < 0.45 + 0.75 * max(fb + 2.4 - y, 0.0) / 3.0:
                    crease = True
            if not crease and idx == HAIR_SH and y < fb:
                idx = HAIR  # (the bangs face the viewer: keep them out of the rim shadow)
    if name in ("hair", "spike", "tuft") and not crease and lam > 0.05:
        if name != "hair":
            tri = 0.6
        lift = 1.6 if model.male else 0.0  # (the men's short fringe sits higher)
        if 8.0 + lift - 2.4 * (0.35 + 0.65 * tri) < y < 8.6 + lift:
            return HAIR_HI
    if name == "tail" and lam > 0.82:
        return HAIR_HI
    if crease:
        idx = HAIR_SH if idx == HAIR else HAIR_DEEP
    return idx


def build_cells(model: Model, yaw_deg: float):
    """-> [base, blink, talk, back] index grids for one direction."""
    yaw = math.radians(yaw_deg)
    mats, shade, depth, names, hits, org, lams = render(model, yaw_deg)
    front = [[EMPTY] * W for _ in range(H)]
    back = [[EMPTY] * W for _ in range(H)]
    human = model.kind == "human"
    for j in range(H):
        for i in range(W):
            m = mats[j][i]
            if m is None:
                continue
            idx = RAMPS[m][shade[j][i]]
            hp = hits[j][i]
            if m == "hair" and human:
                idx = hair_tone(model, names[j][i], hp, lams[j][i])
            # back layer: hair below the chin and behind the head centre (it hangs behind the body)
            vz = to_view(hp, yaw)[2]
            if m == "hair" and hp[1] < -13.5 and vz < -1.5 and yaw_deg < 135:
                back[j][i] = idx
            else:
                front[j][i] = idx
    if human:
        # clump outlines: hair seen behind a nearer lock gets a dark edge (so the locks read as separate clumps)
        for grid in (front, back):
            src = [row[:] for row in grid]
            for j in range(H):
                for i in range(W):
                    if src[j][i] not in (HAIR_HI, HAIR, HAIR_SH):
                        continue
                    for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        x, y = i + di, j + dj
                        if 0 <= x < W and 0 <= y < H and src[y][x] in (HAIR_HI, HAIR, HAIR_SH, HAIR_DEEP) \
                                and depth[y][x] - depth[j][i] > 3.0:
                            grid[j][i] = HAIR_DEEP
                            break
            # lone shine pixels read as noise: keep the band's runs only
            for j in range(H):
                for i in range(W):
                    if grid[j][i] == HAIR_HI and not any(
                            0 <= i + di < W and 0 <= j + dj < H and grid[j + dj][i + di] == HAIR_HI
                            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                        grid[j][i] = HAIR
    # hair edge lines over the face + the fringe's shadow on the forehead
    if human:
        src = [row[:] for row in front]
        for j in range(H):
            for i in range(W):
                if src[j][i] in (HAIR_HI, HAIR, HAIR_SH):
                    if j + 1 < H and src[j + 1][i] in (SKIN_HI, SKIN, SKIN_SH):
                        front[j][i] = HAIR_DEEP
                if src[j][i] in (SKIN_HI, SKIN) and j > 0 and src[j - 1][i] in (HAIR_HI, HAIR, HAIR_SH):
                    front[j][i] = SKIN_SH
    if model.brim_shadow:  # the brim / visor throws a shade line on the forehead / ears under it
        src = [row[:] for row in front]
        for j in range(1, H):
            for i in range(W):
                if src[j][i] in (SKIN_HI, SKIN) and src[j - 1][i] in (ACC, ACC_D, BLACK, GOLD, GOLD_D):
                    front[j][i] = SKIN_SH
    # features
    frames = []
    for fr in ("base", "blink", "talk"):
        g = [row[:] for row in front]
        skin_ok = {SKIN_HI, SKIN, SKIN_SH, HAIR_DEEP} if human else None
        for kind, fx, fy, side in model.features:
            p = face_point(model, fx, fy)
            sx, sy, sz = project(p, yaw, org)
            # visible only if the surface faces the viewer and nothing is in front of it
            pi, pj = int(sx), int(sy)
            if not (0 <= pi < W and 0 <= pj < H):
                continue
            if depth[pj][pi] > sz + 1.2:
                continue
            nrm = to_view((p[0] / 10.0, (p[1] - 1.0) / 11.0, p[2] / 10.0), yaw)
            facing = nrm[2]
            if facing < 0.18:
                continue
            flip = side > 0
            if kind == "eye":
                base = model.eye or ("eye_o" if model.officer and not model.male else ("eye_m" if model.male else "eye_f"))
                if yaw_deg >= 80:
                    key = base + "_side"
                    flip = False
                elif yaw_deg > 20 and side > 0:
                    key = base + "_34far"
                    flip = True
                else:
                    key = base
                if fr == "blink":
                    key += "_blink"
                stamp(g, key, sx, sy, flip, skin_ok)
            elif kind == "mouth":
                key = model.mouth or ("mouth_o" if model.officer and not model.male else ("mouth_m" if model.male else "mouth"))
                if yaw_deg >= 80:
                    key = "mouth_side"
                if fr == "talk":
                    key += "_talk"
                stamp(g, key, sx + (0.5 if yaw_deg >= 80 else 0), sy, False, skin_ok)
            elif kind == "nose":
                if 20 < yaw_deg < 80:
                    stamp(g, "nose", sx + 0.6, sy, False, skin_ok)
            elif kind == "blush":
                if not (yaw_deg > 20 and side > 0):
                    stamp(g, "blush", sx, sy, False, skin_ok)
            elif kind == "brow":
                key = "brow_side" if (yaw_deg > 20 and side > 0) or yaw_deg >= 80 else (model.brow or "brow")
                stamp(g, key, sx, sy, flip, skin_ok)
            else:
                key = kind
                if fr == "blink" and kind + "_blink" in STAMPS:
                    key = kind + "_blink"
                if fr == "talk" and kind + "_talk" in STAMPS:
                    key = kind + "_talk"
                if yaw_deg >= 80 and kind in ("frogeye", "aceeye", "peepoeye", "apueye", "sadeye", "dogeeye", "chadeye"):
                    # side views: a narrower eye (cut the inner half)
                    if kind == "apueye":  # its own narrow side eye, kept inside the head
                        key = "apueye_side" + ("_blink" if fr == "blink" else "")
                        stamp(g, key, sx, sy, False, {SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP})
                        continue
                clip = {SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP} if kind == "apueye" and fr == "blink" else None  # (closed lids stay on the head)
                stamp(g, key, sx, sy, flip if kind not in ("stubble",) else False, clip)
        frames.append(outline(g))
    frames.append(outline(back))
    return frames


def despeckle(g):
    """Removes lone pixels sticking out of the silhouette (at most one filled 4-neighbour)."""
    out = [row[:] for row in g]
    for j in range(H):
        for i in range(W):
            if g[j][i] == EMPTY:
                continue
            n = sum(1 for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1))
                    if 0 <= i + di < W and 0 <= j + dj < H and g[j + dj][i + di] != EMPTY)
            if n <= 1:
                out[j][i] = EMPTY
    return out


def outline(g):
    g = despeckle(g)
    out = [row[:] for row in g]
    for j in range(H):
        for i in range(W):
            if g[j][i] != EMPTY:
                continue
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                x, y = i + di, j + dj
                if 0 <= x < W and 0 <= y < H and g[y][x] not in (EMPTY, OUTER):
                    out[j][i] = OUTER
                    break
    return out


def model_for(row: str) -> Model:
    if row in REFINE:  # the refine trial: the base head, the anime face stamps
        m = model_for(row[:-1])
        m.eye, m.mouth = "eye_r", "mouth_r"
        m.features = [(k, x, y - 0.9 if k == "eye" else y, sd) for k, x, y, sd in m.features]  # (the eyes clear of the fringe)
        return m
    if row in EXTRAS:
        return extra(row)
    if row in CAST:
        return cast(row)
    if row in MEMES:
        return meme(row)
    male = row[0] == "m"
    style = HUMAN_STYLES[int(row[1])]
    return human(male, style, row.endswith("o"))


def main():
    only = [a for a in sys.argv[1:] if not a.startswith("--")]
    atlas = Image.new("LA", (W * 20, H * len(ROWS)), (0, 0))
    if os.path.exists(OUT) and only:
        atlas.paste(Image.open(OUT).convert("LA"), (0, 0))  # (grows to new rows)
    px = atlas.load()
    for r, row in enumerate(ROWS):
        if only and row not in only:
            continue
        model = model_for(row)
        for d, yaw in enumerate(YAWS):
            cells = build_cells(model, yaw)
            for c, g in enumerate(cells):
                for j in range(H):
                    for i in range(W):
                        v = g[j][i]
                        px[(d * 4 + c) * W + i, r * H + j] = (v * 8, 255 if v else 0)
        print("built", row, flush=True)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    atlas.save(OUT)
    print("saved", OUT)


if __name__ == "__main__":
    main()
