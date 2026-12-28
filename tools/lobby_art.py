#!/usr/bin/env python3
"""Composes the lobby build's room art from the layout data (assets/lounge/h3c/<room>.json, tools/lobby_export.py):
the art is PLACED from the same data the game's collision comes from, so the two can't drift apart.

    python tools/lobby_art.py              # every room
    python tools/lobby_art.py lobby hangar # some rooms
    python tools/lobby_art.py --debug      # also docs/media/lobby_build/<room>_collision_over_art.png: the collision,
                                           # walk area, doorways, triggers, E radii, seats and standing spots over the art

Per room it writes (assets/lounge/h3c/):
  <room>.png        the static picture, ONE texture (one draw): floor, walls (north faces, side caps, the low south
                    rim), the painted zone lines, floor names and wayfinding, wall plates and lamps, the door faces,
                    and every prop a pilot can never stand behind (tables, rugs, sofas and benches, everything flush
                    against a north wall);
  <room>_tall.png   an atlas of the TALL props (art standing up above their footprint that a pilot can walk behind:
                    the jukebox, the computer desk, the lockers, plants...), drawn by the game as y-sorted sprites
                    (all from the one atlas texture, so they batch);
  <room>_tall.json  where each atlas piece goes: [atlas rect, world top-left, sort y].

The style is hub.png's (assets/lounge/hub.png): top-down, north wall faces showing, side walls as dark caps, south
walls as low rims; warm grey floor tiles; navy wall caps with amber trim; lit plates. Props are the accepted
generated sprites in tools/lobby_art_src/sprites/ (tools/lobby_art_src/sprites.py: each made once with hub.png as the
reference, checked, kept), fitted to their layout rect by PLACE below; the PEEPMASTER is the old sprite, as is.
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
H3C = os.path.join(ROOT, "assets", "lounge", "h3c")
SPR = os.path.join(ROOT, "tools", "lobby_art_src", "sprites")
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
if not os.path.exists(FONT):
    FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

DOOR_H = 84       # a north door's face (LoungeDoor cuts its leaves from the picture)
CAP = 26          # the wall tops (dark navy) round the room
RIM = 16          # the low south rim's top
RIM_FACE = 12     # and its little outer face

OUT_C = (11, 17, 30)
CAP_C = (27, 33, 50); CAP_HI = (63, 70, 90); CAP_TRIM = (150, 112, 62)
FACE_C = (100, 104, 120); FACE_DK = (66, 70, 86); FACE_HI = (132, 135, 150)
FLOOR_C = (132, 126, 128); GROUT = (100, 96, 102)
RIM_C = (78, 84, 104); RIM_HI = (112, 118, 136)
PAINT = (206, 160, 62)


def font(sz):
    return ImageFont.truetype(FONT, sz)


class Canvas:
    def __init__(s, data):
        s.d = data
        x, y, w, h = data["image"]
        s.ox, s.oy, s.w, s.h = x, y, w, h
        s.face_h = data.get("face_h", 110)
        s.im = Image.new("RGB", (w, h), OUT_C)
        s.dr = ImageDraw.Draw(s.im, "RGBA")
        s.tall = []  # (sprite image RGBA, world top-left, sort y)
        s.checks, s.disagree = [], []  # the art vs collision check (art_check)

    def P(s, x, y):
        return (int(round(x - s.ox)), int(round(y - s.oy)))

    def R(s, r):
        a = s.P(r[0], r[1])
        return (a[0], a[1], a[0] + int(round(r[2])), a[1] + int(round(r[3])))

    def redraw(s):
        s.dr = ImageDraw.Draw(s.im, "RGBA")


# ---------------------------------------------------------------- floor and walls
def floor_mask(c):
    m = np.zeros((c.h, c.w), bool)
    for r in c.d.get("art_floor") or c.d["floor"]:
        x0, y0, x1, y1 = c.R(r)
        m[max(0, y0):y1, max(0, x0):x1] = True
    return m


def noise(h, w, seed, scale=1.0):
    rng = np.random.default_rng(seed)
    return rng.normal(0, 1, (h, w)) * scale


def lamp_light(c, h, w):
    yy, xx = np.mgrid[0:h, 0:w]
    light = np.zeros((h, w))
    for (lx, ly) in c.d["lamps"]:
        px, py = lx - c.ox, ly - c.oy + 50
        light += np.exp(-(((xx - px) ** 2 + (yy - py) ** 2) / (2 * 140.0 ** 2)))
    return np.clip(light, 0, 1.3)


def draw_floor(c, F):
    h, w = F.shape
    yy, xx = np.mgrid[0:h, 0:w]
    wx, wy = xx + c.ox, yy + c.oy
    img = np.zeros((h, w, 3), float)
    img[:] = FLOOR_C
    # 32 px tiles, each a touch lighter or darker, a lit top-left edge and a dark grout line, as hub.png's
    tx, ty = np.floor(wx / 32).astype(int), np.floor(wy / 32).astype(int)
    rng = np.random.default_rng(7)
    tv = rng.normal(0, 1.7, (int(ty.max() - ty.min()) + 3, int(tx.max() - tx.min()) + 3))
    img += tv[ty - ty.min(), tx - tx.min()][..., None]
    img += noise(h, w, 3, 1.4)[..., None]
    mx, my = wx % 32, wy % 32
    img[(mx == 0) | (my == 0)] = np.array(GROUT)
    img[((mx == 1) | (my == 1)) & ~((mx == 0) | (my == 0))] += 7
    img[((mx == 31) | (my == 31))] -= 5
    # worn patches and scuffs
    blot = ndimage.gaussian_filter(noise(h, w, 9, 1.0), 18)
    img += (blot * 60.0)[..., None]
    light = lamp_light(c, h, w)
    edge = ndimage.distance_transform_edt(F)
    dark = np.clip(1.0 - edge / 150.0, 0, 1)
    img *= (1.0 - 0.2 * dark)[..., None]
    img += (light * 17)[..., None] * np.array([1.0, 0.82, 0.55])
    out = np.array(c.im).astype(float)
    out[F] = img[F]
    c.im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    c.redraw()


def wall_parts(c, F):
    """Masks for the wall pieces round the floor F: the north FACE (with each pixel's height above the floor line),
    the CAP (the wall tops all round), the south RIM top and its outer face."""
    h, w = F.shape
    FH = c.face_h
    below = np.full((h, w), 10 ** 6)
    nxt = np.full(w, 10 ** 6)
    for y in range(h - 1, -1, -1):
        nxt = np.where(F[y], 0, nxt + 1)
        below[y] = nxt
    face = (~F) & (below >= 1) & (below <= FH)
    above = np.full((h, w), 10 ** 6)
    prv = np.full(w, 10 ** 6)
    for y in range(h):
        prv = np.where(F[y], 0, prv + 1)
        above[y] = prv
    rim = (~F) & (~face) & (above >= 1) & (above <= RIM)
    rimf = (~F) & (~face) & (above > RIM) & (above <= RIM + RIM_FACE)
    solid = F | face
    near = ndimage.distance_transform_edt(~solid) <= CAP
    cap = near & ~solid & ~rim & ~rimf
    return face, below, cap, rim, rimf


def draw_walls(c, F):
    face, below, cap, rim, rimf = wall_parts(c, F)
    FH = c.face_h
    h, w = F.shape
    yy, xx = np.mgrid[0:h, 0:w]
    wx = xx + c.ox
    img = np.array(c.im).astype(float)
    # north faces: tall panels with seams, pilasters, a trim line high up, a dark skirting, lit from the lamps
    f = np.zeros((h, w, 3)); f[:] = FACE_C
    k = below.astype(float)
    f += (np.clip((k - 10) / FH, 0, 1) * 12)[..., None]
    f += noise(h, w, 11, 1.3)[..., None]
    f += (ndimage.gaussian_filter(noise(h, w, 21, 1.0), 10) * 30.0)[..., None]
    seam = (wx % 96) < 2
    f[seam] = FACE_DK
    pil = ((wx % 288) >= 140) & ((wx % 288) < 154)
    f[pil] = np.array(FACE_DK) + 4
    f[pil & ((wx % 288) < 143)] = FACE_HI
    hseam = (k % 44 == 0) & (k > 12)
    f[hseam] = FACE_DK
    trim = (k >= FH - 20) & (k <= FH - 16)
    f[trim] = np.array(FACE_DK) - 10
    f[(k > FH - 16)] = np.array(FACE_C) - 14
    f[(k <= 8)] = np.array(FACE_DK) - 22
    f[(k > 8) & (k <= 10)] = FACE_HI
    light = lamp_light(c, h, w)
    f += (light * 14)[..., None] * np.array([1.0, 0.85, 0.6])
    img[face] = f[face]
    capc = np.zeros((h, w, 3)); capc[:] = CAP_C
    capc += noise(h, w, 13, 1.2)[..., None]
    dist_solid = ndimage.distance_transform_edt(~(F | face))
    img[cap] = capc[cap]
    img[cap & (dist_solid <= 3)] = CAP_HI
    img[cap & (dist_solid > 7) & (dist_solid <= 9)] = np.array(CAP_TRIM) * 0.75
    img[cap & (dist_solid > CAP - 2)] = np.array(CAP_C) * 0.6
    rc = np.zeros((h, w, 3)); rc[:] = RIM_C
    rc += noise(h, w, 17, 1.2)[..., None]
    img[rim] = rc[rim]
    img[rim & (np.roll(F, 1, axis=0) | np.roll(F, 2, axis=0))] = RIM_HI
    img[rimf] = np.array(RIM_C) * 0.55
    # the wall's shadow on the floor at the foot of each north face
    shade = F & (np.roll(face, 1, axis=0) | np.roll(face, 4, axis=0) | np.roll(face, 8, axis=0))
    img[shade] *= 0.82
    c.im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    c.redraw()


# ---------------------------------------------------------------- paint on the floor
def draw_paint(c):
    for z in c.d["zones"]:
        x0, y0, x1, y1 = c.R(z["rect"])
        c.dr.rectangle((x0, y0, x1, y1), outline=PAINT + (150,), width=6)
        c.dr.rectangle((x0 + 2, y0 + 2, x1 - 2, y1 - 2), outline=(240, 200, 110, 50), width=1)
    for m in c.d["floor_marks"]:
        x, y = m["at"]; dr = m["dir"]
        vx, vy = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}[dr]
        px_, py_ = -vy, vx
        for k in range(2):
            tip = (x + vx * (34 + k * 18), y + vy * (34 + k * 18))
            bl = (tip[0] - vx * 18 + px_ * 22, tip[1] - vy * 18 + py_ * 22); br = (tip[0] - vx * 18 - px_ * 22, tip[1] - vy * 18 - py_ * 22)
            c.dr.line([c.P(*bl), c.P(*tip), c.P(*br)], fill=PAINT + (180,), width=8, joint="curve")
        t = m["text"]
        f = font(16)
        tw = c.dr.textlength(t, font=f)
        q = c.P(x, y)
        if vx > 0: at = (q[0] - tw - 12, q[1] - 10)
        elif vx < 0: at = (q[0] + 12, q[1] - 10)
        else: at = (q[0] - tw / 2, q[1] + (16 if vy < 0 else -30))
        c.dr.text(at, t, font=f, fill=PAINT + (190,))


def plate(c, r, text, col, kind):
    """A lit sign plate: dark plate, the room's colour on its border and lettering, a faint glow."""
    x0, y0, x1, y1 = c.R(r)
    rgb = tuple(int(col[i:i + 2], 16) for i in (1, 3, 5))
    if kind == "floor":
        f = font(18)
        tw = c.dr.textlength(text, font=f)
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        c.dr.text((cx - tw / 2, cy - 12), text, font=f, fill=PAINT + (205,))
        for s in (-1, 1):  # chevrons pointing out
            ax = cx + s * (tw / 2 + 22)
            c.dr.line([(ax - 9, cy - 5), (ax, cy + 4), (ax + 9, cy - 5)], fill=PAINT + (190,), width=4)
        return
    glow = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rectangle((x0 - 3, y0 - 3, x1 + 3, y1 + 3), fill=rgb + (70,))
    glow = glow.filter(ImageFilter.GaussianBlur(4))
    c.im.paste(glow, (0, 0), glow)
    c.redraw()
    if kind == "hang":
        for hx in (x0 + 12, x1 - 12):
            c.dr.line((hx, y0 - 30, hx, y0), fill=(40, 46, 60, 255), width=3)
    if kind == "blade":
        c.dr.line((x0 + 8, y0 - 18, x0 + 8, y0), fill=(40, 46, 60, 255), width=3)
    c.dr.rectangle((x0, y0, x1, y1), fill=(14, 22, 40, 255), outline=rgb + (255,), width=2)
    f = font(15)
    tw = c.dr.textlength(text, font=f)
    c.dr.text(((x0 + x1) / 2 - tw / 2, (y0 + y1) / 2 - 10), text, font=f, fill=rgb + (255,))


# ---------------------------------------------------------------- sprites
def load_sprite(name):
    if name.startswith("asset:"):
        p = os.path.join(ROOT, name[6:])
    else:
        p = os.path.join(SPR, name + ".png")
    return Image.open(p).convert("RGBA") if os.path.exists(p) else None


def fit(sp, w, h, mode="auto", valign="bottom"):
    """The sprite into a w x h box: stretched when its shape is close (within 25%), else scaled to fit inside and
    set on the box's bottom (a thing stands on its footprint) and centred across."""
    w, h = max(1, int(round(w))), max(1, int(round(h)))
    ar_s, ar_b = sp.width / sp.height, w / h
    if mode == "stretch" or (mode == "auto" and 0.8 < ar_s / ar_b < 1.25):
        return sp.resize((w, h), Image.LANCZOS), (0, 0)
    s = min(w / sp.width, h / sp.height)
    nw, nh = max(1, int(sp.width * s)), max(1, int(sp.height * s))
    im = sp.resize((nw, nh), Image.LANCZOS)
    return im, ((w - nw) // 2, (h - nh) if valign == "bottom" else (h - nh) // 2)


def shadow(c, at, sp, off=(4, 6), a=90):
    al = np.array(sp)[..., 3]
    sh = Image.fromarray((al > 20).astype(np.uint8) * a, "L").filter(ImageFilter.GaussianBlur(3))
    black = Image.new("RGBA", sp.size, (0, 0, 0, 255))
    q = c.P(at[0] + off[0], at[1] + off[1])
    c.im.paste(black, q, sh)


def put(c, sp, at, tall=False, sort_y=0.0, shade=True):
    if tall:
        c.tall.append((sp, at, sort_y))
        return
    if shade:
        shadow(c, at, sp)
    c.im.paste(sp, c.P(*at), sp)


# Props: (room, label, (x, y) of the rect or None for any) -> spec
#   s: sprite; lift: art standing above the footprint; pad: [l, t, r, b] more art round it; flip / rot (deg, ccw);
#   crop: [x0, y0, x1, y1] fractions of the sprite; tall: drawn y-sorted over pilots behind it; none: nothing drawn
#   (something in the game draws it); fit: auto | stretch | contain
PLACE = [
    ("lobby", "WATCH", None, {"none": True}),  # (MissionWatch.Console, the live terminal, draws itself)
    ("lobby", "BOARD", None, {"s": "board_console", "lift": 100, "crop": [0, 0.0, 1, 1], "fit": "stretch"}),
    ("lobby", "RECRUIT", None, {"s": "recruit", "lift": 70}),
    ("lobby", "ARCHIVE", None, {"s": "archive", "lift": 60}),
    ("lobby", "furn", (1340, 300), {"s": "bench4", "lift": 16, "fit": "stretch"}),
    ("lobby", "COMPUTER", None, {"s": "computer_desk", "lift": 18, "tall": True}),
    ("lobby", "WARDROBE", None, {"s": "wardrobe_front", "lift": 70, "fit": "contain"}),
    ("lobby", "TV", None, {"s": "tv_side", "lift": 8, "tall": True}),
    ("lobby", "table", None, {"s": "low_table", "fit": "stretch"}),
    ("lobby", "furn", (410, 840), {"s": "sofa4"}),
    ("lobby", "BETA-BASH", None, {"s": "card_table"}),
    ("lobby", "JUKEBOX", None, {"s": "jukebox_side", "flip": True, "lift": 40, "tall": True}),
    ("lobby", "PEEPMASTER", None, {"s": "asset:assets/lounge/peepmaster.png", "lift": 75, "pad": [6, 0, 6, 0], "fit": "contain"}),
    ("lobby", "POOL", None, {"s": "pool_table", "fit": "stretch", "clean_pool": True}),
    ("quarters", "furn", (790, 270), {"s": "bench2", "fit": "stretch"}),
    ("quarters", "furn", (1150, 270), {"s": "bench2", "flip": True, "fit": "stretch"}),
    ("quarters", "table", None, {"s": "nook_table"}),
    ("quarters", "LOCKERS", None, {"s": "lockers_side", "lift": 30, "tall": True}),
    ("quarters", "WARDROBE", None, {"s": "wardrobe_side", "lift": 30, "tall": True}),
    ("quarters", "NOTICE", None, {"proc": "notice"}),
    ("quarters", "furn", (80, 700), {"s": "bench2", "fit": "stretch"}),
    ("quarters", "furn", (1860, 700), {"s": "bench2", "flip": True, "fit": "stretch"}),
    ("showers", "SHOWER", None, {"s": "shower", "lift": 66, "fit": "stretch"}),
    ("showers", "STALL", None, {"s": "stall", "lift": 60, "fit": "stretch"}),
    ("showers", "BASIN COUNTER", None, {"s": "basin_counter", "lift": 30, "fit": "stretch"}),
    ("showers", "furn", (560, 560), {"s": "bench3", "fit": "stretch"}),
    ("showers", "towels", None, {"s": "towel_rack", "tall": True, "lift": 6}),
    ("hangar", "TSF", None, {"proc": "tsf_pad"}),
    ("hangar", "gantry", None, {"s": "gantry", "fit": "stretch"}),
    ("hangar", "TSF TERMINAL", None, {"s": "terminal_desk", "fit": "stretch"}),
    ("hangar", "crates", (200, 260), {"s": "crates", "fit": "stretch"}),
    ("hangar", "crates", (1400, 600), {"s": "crates", "flip": True, "fit": "stretch"}),
    ("hangar", "workbench", None, {"s": "workbench", "fit": "stretch"}),
    ("hangar", "tool racks", None, {"s": "tool_racks", "flip": True, "fit": "stretch"}),
    ("briefing", "PODIUM", None, {"s": "podium", "lift": 40, "fit": "stretch"}),
    ("briefing", "pillar", None, {"s": "plant", "lift": 30, "tall": True, "fit": "stretch"}),
    ("office", "bookcase", None, {"s": "bookcase", "fit": "stretch"}),
    ("office", "cabinets", None, {"s": "cabinets", "fit": "stretch"}),
    ("office", "flag", None, {"s": "flag", "fit": "stretch"}),
    ("office", "plant", None, {"s": "plant", "tall": True}),
    ("office", "chair", None, {"s": "chair", "rot": 180, "fit": "stretch"}),
    ("office", "DESK", None, {"s": "exec_desk", "lift": 30, "fit": "stretch", "tall": True}),
    ("office", "her chair", None, {"s": "exec_chair", "fit": "stretch"}),
    ("office", "map table", None, {"s": "map_console", "flip": True, "fit": "stretch"}),
    ("office", "coffee table", None, {"s": "low_table", "fit": "stretch"}),
    ("office", "sofa", None, {"s": "sofa4", "fit": "stretch"}),
    ("office", "dead floor", None, {"none": True}),
    ("hall", "BENCH", None, {"s": "hall_bench", "fit": "stretch"}),
    ("bedroom", "DESK", None, {"s": "bed_desk", "lift": 50}),
    ("bedroom", "LOCKER", None, {"s": "bed_locker", "flip": True, "fit": "stretch"}),
]
# Decor (no collision): label -> (sprite, where): "face" = on the north wall's face over the rect's x span; "floor" =
# flat on the floor in its rect; "wall" = exactly its rect
DECOR = {"wall map": ("wall_map", "skip"), "window strip": ("window_strip", "face"), "mirror": ("mirror", "face"),
         "apron door": ("apron_door", "face_full"), "projector screen": ("briefing_screen", "wall"), "flag": ("flag", "wall"),
         "rug": ("rug", "floor"), "banner navy": ("banner_navy", "wall"), "banner red": ("banner_red", "wall"),
         "memorial shelf": ("memorial_shelf", "wall"), "bed": ("bed", "floor"), "pinboard": ("pinboard", "wall"), "shelf": (None, "shelf")}


def spec_for(room, p):
    for (rm, label, xy, spec) in PLACE:
        if rm != room:
            continue
        if not (p["label"] == label or (label in ("SHOWER", "STALL") and p["label"].startswith(label + " "))):
            continue
        if xy is not None and (round(p["rect"][0]) != xy[0] or round(p["rect"][1]) != xy[1]):
            continue
        return spec
    return None


def prep(spec):
    sp = load_sprite(spec["s"])
    if sp is None:
        return None
    if spec.get("crop"):
        x0, y0, x1, y1 = spec["crop"]
        sp = sp.crop((int(sp.width * x0), int(sp.height * y0), int(sp.width * x1), int(sp.height * y1)))
    if spec.get("flip"):
        sp = sp.transpose(Image.FLIP_LEFT_RIGHT)
    if spec.get("rot"):
        sp = sp.rotate(spec["rot"], expand=True)
    if spec.get("clean_pool"):
        sp = clean_pool(sp)
    return sp


def clean_pool(sp):
    """The pool table art came with balls racked and a cue on it; the game draws the balls (PoolRack, PoolGame), so
    the felt is cleaned: everything on the cloth that isn't felt-green is painted over with the felt."""
    a = np.array(sp).astype(np.int32)
    h, w = a.shape[:2]
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    felt = (g > r + 18) & (g > b + 4) & (g > 70)
    # the cloth's extent: the bounding box of the felt
    ys, xs = np.where(felt)
    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
    inner = np.zeros_like(felt)
    m = int(min(h, w) * 0.16)  # (keep the pockets and rails: only well inside the cloth)
    inner[y0 + m // 2:y1 - m // 2, x0 + m:x1 - m] = True
    bad = inner & ~felt
    bad = ndimage.binary_dilation(bad, iterations=3) & inner
    med = np.median(a[felt][:, :3], axis=0)
    noise_ = np.random.default_rng(5).normal(0, 3, (h, w, 1))
    a[..., :3] = np.where(bad[..., None], np.clip(med + noise_, 0, 255), a[..., :3])
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def block_art(c, r, label, kind):
    """A shaded stand-in block (only for a prop with no accepted sprite)."""
    x0, y0, x1, y1 = c.R(r)
    base = (74, 80, 98)
    c.dr.rectangle((x0 + 3, y0 + 5, x1 + 3, y1 + 5), fill=(0, 0, 0, 70))
    c.dr.rectangle((x0, y0, x1, y1), fill=base + (255,), outline=(20, 24, 34, 255), width=2)


def proc_notice(c, r):
    """The notice board on the quarters' east wall, seen from above: a dark board edge with papers' corners."""
    x0, y0, x1, y1 = c.R(r)
    c.dr.rectangle((x0, y0, x1, y1), fill=(54, 40, 30, 255), outline=(24, 18, 14, 255), width=2)
    rng = np.random.default_rng(3)
    for k in range(9):
        py = y0 + 8 + k * (y1 - y0 - 16) / 9
        c.dr.rectangle((x0 + 3, py, x1 - 4, py + 10), fill=(230, 226, 210, 255) if k % 3 else (240, 200, 120, 255))
        c.dr.rectangle((x0 + 4, py + 2, x0 + 6, py + 4), fill=(200, 40, 40, 255))


def proc_tsf_pad(c, r):
    """The TSF's pad on the hangar floor: a hazard-striped square round the machine's feet."""
    x0, y0, x1, y1 = c.R((r[0] - 40, r[1] + r[3] - 120, r[2] + 80, 160))
    c.dr.rectangle((x0, y0, x1, y1), fill=(70, 72, 80, 255))
    for k in range(x0, x1, 18):
        c.dr.polygon([(k, y0), (k + 9, y0), (k + 18, y0 + 9), (k + 9, y0 + 9)], fill=(210, 168, 40, 255))
        c.dr.polygon([(k, y1 - 9), (k + 9, y1 - 9), (k + 18, y1), (k + 9, y1)], fill=(210, 168, 40, 255))
    c.dr.rectangle((x0, y0, x1, y1), outline=(30, 30, 34, 255), width=3)
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2 + 10
    c.dr.ellipse((cx - 50, cy - 26, cx + 50, cy + 26), outline=(210, 168, 40, 160), width=4)


def draw_props(c, room):
    for p in c.d["props"]:
        spec = spec_for(room, p) or {}
        r = p["rect"]
        if spec.get("none"):
            continue
        if spec.get("proc") == "notice":
            proc_notice(c, r); continue
        if spec.get("proc") == "tsf_pad":
            proc_tsf_pad(c, r); continue
        sp = prep(spec) if spec.get("s") else None
        if sp is None:
            print("   (no sprite yet: %s %s)" % (room, p["label"]))
            block_art(c, r, p["label"], p["kind"])
            continue
        lift = spec.get("lift", 0)
        pad = spec.get("pad", [0, 0, 0, 0])
        box = (r[0] - pad[0], r[1] - lift - pad[1], r[2] + pad[0] + pad[2], r[3] + lift + pad[1] + pad[3])
        im, off = fit(sp, box[2], box[3], spec.get("fit", "auto"))
        at = (box[0] + off[0], box[1] + off[1])
        coll = p["coll"]
        put(c, im, at, tall=spec.get("tall", False), sort_y=coll[1] + coll[3])
        art_check(c, p, im, at)
    c.redraw()


def art_check(c, p, im, at):
    """Does the collision agree with the art? The share of the collision rect the art covers (opaque pixels):
    collision with no art over it is an invisible wall; it should be (nearly) all covered."""
    al = np.array(im)[..., 3] > 40
    cx, cy, cw, ch = p["coll"]
    x0, y0 = int(round(cx - at[0])), int(round(cy - at[1]))
    x1, y1 = int(round(cx + cw - at[0])), int(round(cy + ch - at[1]))
    sub = al[max(0, y0):max(0, y1), max(0, x0):max(0, x1)]
    area = max(1, (x1 - x0) * (y1 - y0))
    cover = float(sub.sum()) / area
    c.checks.append({"prop": p["label"], "rect": p["rect"], "coll_covered_by_art": round(cover, 3)})
    if cover < 0.65:
        c.disagree.append("%s at %s: only %d%% of its collision has art over it (an invisible wall)" % (p["label"], [round(v) for v in p["rect"]], cover * 100))


def chair_facing(c, r):
    cx, cy = r[0] + r[2] / 2, r[1] + r[3] / 2
    for s in c.d["seats"]:
        if abs(s["at"][0] - cx) < 6 and abs(s["at"][1] - cy) < 6:
            return s["face"]
    return math.pi


def draw_decor(c, phase):
    """phase "floor": rugs and things flat on the floor (under everything); "wall": things on the walls."""
    for dd in c.d["decor"]:
        l, r = dd["label"], dd["rect"]
        if l is None:  # a chair beside a table or a desk: turned the way its sitter faces
            if phase != "floor":
                continue
            sp = load_sprite("chair")
            if sp is None:
                x0, y0, x1, y1 = c.R(r)
                c.dr.rounded_rectangle((x0, y0, x1, y1), 6, fill=(56, 62, 80, 255), outline=(24, 28, 38, 255), width=2)
                continue
            a = chair_facing(c, r)  # (the chair sprite's sitter faces south: turn it to the seat's facing)
            deg = {0: 180}.get(0, 0)
            fx, fy = -math.sin(a), -math.cos(a)
            deg = 0 if fy > 0.5 else (180 if fy < -0.5 else (90 if fx > 0 else -90))
            im = sp.rotate(deg, expand=True).resize((int(r[2]), int(r[3])), Image.LANCZOS)
            put(c, im, (r[0], r[1]))
            continue
        name, where = DECOR.get(l, (None, None))
        if where == "skip":
            continue
        if (where == "floor") != (phase == "floor"):
            continue
        if where == "shelf":  # (the bedroom's medal shelf: two planks the medals sit on, lounge.gd _draw_overlay)
            x0, y0, x1, y1 = c.R(r)
            for py in (y0 + 19, y0 + 42):
                c.dr.rectangle((x0, py, x1, py + 4), fill=(92, 70, 48, 255), outline=(40, 30, 20, 255))
                c.dr.rectangle((x0 + 4, py + 4, x0 + 7, py + 9), fill=(60, 60, 66, 255))
                c.dr.rectangle((x1 - 7, py + 4, x1 - 4, py + 9), fill=(60, 60, 66, 255))
            continue
        sp = load_sprite(name) if name else None
        if where in ("face", "face_full"):
            x0, _, x1, _ = c.R(r)
            line = c.P(0, r[1] + r[3] / 2 if where == "face" else r[1])[1]
            line = c.P(0, nearest_wall_line(c, r))[1]
            top = line - c.face_h + (14 if where == "face" else 2)
            bot = line - (16 if where == "face" else 0)
            box = (x0, top, x1 - x0, bot - top)
        else:
            x0, y0, x1, y1 = c.R(r)
            box = (x0, y0, x1 - x0, y1 - y0)
        if sp is None:
            c.dr.rectangle((box[0], box[1], box[0] + box[2], box[1] + box[3]), fill=(60, 70, 100, 255), outline=(20, 24, 34, 255), width=3)
            continue
        im, off = fit(sp, box[2], box[3], "stretch" if name in ("window_strip", "mirror", "apron_door", "briefing_screen", "rug", "bed") else "auto", "middle")
        q = (box[0] + off[0], box[1] + off[1])
        if where == "floor":
            c.im.paste(im, q, im)
        else:
            sh = Image.fromarray((np.array(im)[..., 3] > 20).astype(np.uint8) * 80, "L").filter(ImageFilter.GaussianBlur(2))
            c.im.paste(Image.new("RGBA", im.size, (0, 0, 0, 255)), (q[0] + 3, q[1] + 4), sh)
            c.im.paste(im, q, im)
    c.redraw()


def nearest_wall_line(c, r):
    """The y of the north wall line under a wall decoration's rect (the top edge of the floor below it)."""
    xs = r[0] + r[2] / 2
    best = None
    for f in c.d.get("art_floor") or c.d["floor"]:
        if f[0] <= xs <= f[0] + f[2]:
            if best is None or abs(f[1] - r[1]) < abs(best - r[1]):
                best = f[1]
    return best if best is not None else r[1]


# ---------------------------------------------------------------- doors, lamps, plants, signs
def draw_doors(c):
    door_sp = load_sprite("door_front")
    if door_sp is not None:  # (the generated door came in its own frame, lamps and vents: just its two leaves)
        door_sp = door_sp.crop((int(door_sp.width * 0.32), int(door_sp.height * 0.16), int(door_sp.width * 0.68), int(door_sp.height * 0.97)))
    for d in c.d["doors"]:
        if d["kind"] == "front":
            fx, fy, fw, fh = d["face"]
            x0, y0, x1, y1 = c.R((fx, fy, fw, fh))
            c.dr.rectangle((x0 - 10, y0 - 10, x1 + 10, y1), fill=(34, 40, 56, 255))
            c.dr.rectangle((x0 - 10, y0 - 10, x1 + 10, y0 - 7), fill=(84, 90, 108, 255))
            if door_sp is not None:
                im = door_sp.resize((x1 - x0, y1 - y0), Image.LANCZOS)
                c.im.paste(im, (x0, y0), im)
            else:
                c.dr.rectangle((x0, y0, x1, y1), fill=(70, 76, 92, 255))
            c.dr.rectangle((x0, y1 - 2, x1, y1 + 5), fill=PAINT + (220,))  # the threshold strip on the floor
            kx = x1 + 14
            if kx + 10 < c.w:  # the keypad beside it
                c.dr.rectangle((kx, y0 + 30, kx + 10, y0 + 46), fill=(24, 30, 44, 255), outline=(60, 66, 82, 255))
                c.dr.rectangle((kx + 2, y0 + 33, kx + 8, y0 + 37), fill=(90, 200, 240, 255))
        elif d["kind"] == "rim":
            w = d["w"]
            x0, y0, x1, y1 = c.R((d["c"] - w / 2 - w * 0.5, d["line"], w * 2.0, RIM + RIM_FACE))
            c.dr.rectangle((x0, y0 - 2, x1, y1), fill=(30, 34, 46, 255))  # the slot the slabs run in
            ox0, _, ox1, _ = c.R((d["c"] - w / 2, 0, w, 1))
            if d["id"] == "entrance" or d["label"] == "MAIN ENTRANCE":  # the hub's stairs, down to the bus stop
                for k in range(0, 96, 12):
                    shade = 120 - k
                    c.dr.rectangle((ox0, y0 + k, ox1, y0 + k + 11), fill=(shade, shade + 2, shade + 10, 255))
                    c.dr.line((ox0, y0 + k, ox1, y0 + k), fill=(160, 162, 172, 255), width=1)
                c.dr.rectangle((ox0 - 8, y0, ox0, y0 + 96), fill=(40, 46, 60, 255))
                c.dr.rectangle((ox1, y0, ox1 + 8, y0 + 96), fill=(40, 46, 60, 255))
            else:
                c.dr.rectangle((ox0, y0, ox1, y1 + 60), fill=(18, 22, 32, 255))  # the doorway, into the dark beyond
                g = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
                ImageDraw.Draw(g).rectangle((ox0, y0 + 2, ox1, y0 + 50), fill=(255, 190, 90, 40))
                c.im.paste(g, (0, 0), g.filter(ImageFilter.GaussianBlur(6)))
                c.redraw()
            if d.get("heavy"):  # hazard stripes on the floor plate before the blast door
                hx0, hy0, hx1, hy1 = c.R((d["c"] - w / 2, d["line"] - 24, w, 20))
                for k in range(hx0, hx1, 16):
                    c.dr.polygon([(k, hy1), (k + 8, hy0), (k + 16, hy0), (k + 8, hy1)], fill=(214, 168, 40, 230))
        elif d["kind"] == "side":
            fx, fy, fw, fh = d["face"]
            x0, y0, x1, y1 = c.R((fx, fy, fw, fh))
            c.dr.rectangle((x0, y0, x1, y1), fill=(14, 18, 28, 255))
            tx = x1 if d["dir"][0] < 0 else x0 - 6
            c.dr.rectangle((tx, y0 + 12, tx + 5, y1 - 12), fill=PAINT + (210,))


def on_north_wall(c, x, y):
    """Is (x, y) on a north wall line (floor just below it, wall above)?"""
    for f in c.d.get("art_floor") or c.d["floor"]:
        if f[0] <= x <= f[0] + f[2] and abs(y - f[1]) < 4:
            inside_other = any(g[0] <= x <= g[0] + g[2] and g[1] < y - 4 <= g[1] + g[3] for g in (c.d.get("art_floor") or c.d["floor"]))
            if not inside_other:
                return True
    return False


def draw_points(c):
    """Wall lamps (on a north wall's face; on a side wall, a sconce on the cap) and plants (tall: y-sorted)."""
    lamp = load_sprite("lamp")
    for (x, y) in c.d["lamps"]:
        if on_north_wall(c, x, y):
            q = c.P(x, y - c.face_h * 0.55)
        else:
            q = c.P(x, y)
        g = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
        ImageDraw.Draw(g).ellipse((q[0] - 34, q[1] - 34, q[0] + 34, q[1] + 34), fill=(255, 200, 120, 60))
        c.im.paste(g, (0, 0), g.filter(ImageFilter.GaussianBlur(14)))
        c.redraw()
        if lamp is not None:
            im = lamp.resize((20, 30), Image.LANCZOS)
            c.im.paste(im, (q[0] - 10, q[1] - 15), im)
        else:
            c.dr.rectangle((q[0] - 5, q[1] - 8, q[0] + 5, q[1] + 8), fill=(255, 214, 140, 255), outline=(60, 50, 40, 255))
    plant = load_sprite("plant")
    for (x, y) in c.d["plants"]:
        if plant is not None:
            im, off = fit(plant, 52, 72, "contain")
            c.tall.append((im, (x - 26 + off[0], y - 56 + off[1]), y + 12))
        else:
            q = c.P(x, y)
            c.dr.ellipse((q[0] - 18, q[1] - 18, q[0] + 18, q[1] + 18), fill=(60, 120, 60, 255), outline=(30, 60, 30, 255))


def draw_signs(c):
    for s in c.d["signs"]:
        k = s["kind"]
        r = list(s["rect"])
        if k == "wall":  # on the wall face above the door
            d = next((d for d in c.d["doors"] if d["label"] == s["text"] and d["kind"] == "front"), None)
            if d is not None:
                r = [r[0], d["line"] - DOOR_H - 26, r[2], 22]
        if k in ("hang", "blade"):
            # hung from the ceiling: drawn over everyone below it (a y-sorted piece far down the sort, H3c "hanging sign")
            m = Canvas.__new__(Canvas)
            m.ox, m.oy = r[0] - 8, r[1] - 40
            m.w, m.h = int(r[2] + 16), int(r[3] + 52)
            m.im = Image.new("RGBA", (m.w, m.h), (0, 0, 0, 0))
            m.redraw()
            plate(m, r, s["text"], s["colour"], k)
            c.tall.append((m.im, (m.ox, m.oy), r[1] + r[3] + 400))
            continue
        plate(c, r, s["text"], s["colour"], k)


# ---------------------------------------------------------------- outputs
def write_tall(c, room):
    """The tall props' atlas: one texture, the pieces packed in rows; and where each goes."""
    pieces = sorted(c.tall, key=lambda t: -t[0].height)
    W = 2048
    x = y = rowh = 0
    place = []
    for (sp, at, sy) in pieces:
        if x + sp.width > W:
            x = 0; y += rowh + 2; rowh = 0
        place.append((sp, (x, y), at, sy))
        x += sp.width + 2; rowh = max(rowh, sp.height)
    H = max(4, y + rowh)
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out = []
    for (sp, (ax, ay), at, sy) in place:
        atlas.paste(sp, (ax, ay))
        out.append({"atlas": [ax, ay, sp.width, sp.height], "at": [round(at[0], 1), round(at[1], 1)], "sort_y": round(sy, 1)})
    p = os.path.join(H3C, room + "_tall.png")
    if out:
        atlas = atlas.crop((0, 0, max(o["atlas"][0] + o["atlas"][2] for o in out), H))
        atlas.save(p, optimize=True)
    elif os.path.exists(p):
        os.remove(p)
    with open(os.path.join(H3C, room + "_tall.json"), "w", encoding="utf-8") as f:
        json.dump({"tall": out}, f, indent=1)


def debug_overlay(c, room):
    im = c.im.convert("RGBA").copy()
    for (sp, at, sy) in c.tall:
        im.paste(sp, c.P(*at), sp)
    dr = ImageDraw.Draw(im, "RGBA")
    for p in c.d["props"]:
        dr.rectangle(c.R(p["coll"]), outline=(255, 40, 40, 255), width=2)
    for r in c.d["floor"]:
        dr.rectangle(c.R(r), outline=(60, 220, 100, 255), width=2)
    for d in c.d["doors"]:
        dr.rectangle(c.R(d["gate"]), outline=(255, 200, 40, 255), width=2)
        dr.rectangle(c.R(d["trigger"]), outline=(255, 140, 40, 180), width=1)
    for u in c.d["uses"]:
        q = c.P(*u["at"])
        dr.ellipse((q[0] - 80, q[1] - 80, q[0] + 80, q[1] + 80), outline=(255, 210, 60, 160), width=1)
        dr.ellipse((q[0] - 5, q[1] - 5, q[0] + 5, q[1] + 5), fill=(255, 210, 60, 255))
    for s in c.d["seats"]:
        q = c.P(*s["at"]); a = c.P(*s["approach"])
        dr.ellipse((q[0] - 6, q[1] - 6, q[0] + 6, q[1] + 6), fill=(120, 150, 220, 255))
        dr.line((q, a), fill=(120, 150, 220, 255), width=2)
    for s in c.d["stands"]:
        q = c.P(*s["at"])
        dr.polygon([(q[0], q[1] - 6), (q[0] + 6, q[1]), (q[0], q[1] + 6), (q[0] - 6, q[1])], outline=(40, 220, 200, 255))
    os.makedirs(os.path.join(ROOT, "docs", "media", "lobby_build"), exist_ok=True)
    im.convert("RGB").save(os.path.join(ROOT, "docs", "media", "lobby_build", room + "_collision_over_art.png"), optimize=True)


def compose(room, debug=False):
    with open(os.path.join(H3C, room + ".json"), encoding="utf-8") as f:
        data = json.load(f)
    c = Canvas(data)
    F = floor_mask(c)
    draw_floor(c, F)
    draw_walls(c, F)
    draw_paint(c)
    draw_decor(c, "floor")
    draw_decor(c, "wall")
    draw_doors(c)
    draw_props(c, room)
    draw_points(c)
    draw_signs(c)
    c.im.save(os.path.join(H3C, room + ".png"), optimize=True)
    write_tall(c, room)
    with open(os.path.join(H3C, room + "_artcheck.json"), "w", encoding="utf-8") as f:
        json.dump({"disagree": c.disagree, "props": c.checks}, f, indent=1)
    for d in c.disagree:
        print("   ART vs COLLISION %s: %s" % (room, d))
    if room == "briefing":  # the chair on every briefing seat (lounge.gd MAPS "chair": drawn in front of its sitter, who faces the screen)
        ch = load_sprite("brief_chair")
        if ch is not None:
            ch = ch.rotate(180, expand=True)  # (its back towards the camera: the sitter faces north, the screen)
            im, off = fit(ch, 56, 54, "contain")
            out = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
            out.paste(im, (4 + off[0], off[1]), im)
            out.save(os.path.join(H3C, "brief_chair.png"))
    if debug:
        debug_overlay(c, room)
    print("composed %s %s, %d tall pieces" % (room, c.im.size, len(c.tall)))
    return c


def main():
    rooms = [a for a in sys.argv[1:] if not a.startswith("--")] or ["lobby", "quarters", "showers", "hangar", "briefing", "office", "hall", "bedroom"]
    for r in rooms:
        compose(r, "--debug" in sys.argv)


if __name__ == "__main__":
    main()
