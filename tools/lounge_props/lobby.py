"""SUPERSEDED (2026-10-13) by lobby_v2.py, the layout v2 (docs/lounge_layout_v2.md): running this
would write the OLD strip layout over assets/lounge/lobby.png. Kept for its helpers (lobby_v2.py
imports sign(), furniture_mask(), void_mask(), HALL_CHAIRS) and as the record of the v1 layout.

The continuous lobby: one picture for the lounge's walkable floor, the rooms joined.

  python tools/lounge_props/lobby.py [--debug]

The lobby (2026-10-11, the Developer: "one slightly bigger continuous lobby") is the old hub
(assets/lounge/hub.png, left exactly where it was: x 0..1536, y 0..1024, so every hub coordinate in
the scripts still holds) with the rooms joined on through open gaps, west to east:

  BATH BLOCK  |  DORMITORY (the old quarters corridor, bedrooms 01-08)  |  HUB / MESS  |  REC ROOM  |  LECTURE HALL

  * the bath block (GPT, docs/gpt/images/lounge-bath-block-*.png) behind the dorm's sliding side
    door (the old WASHROOM door: a LoungeDoor drawn in game over the gap cut here);
  * the dorm corridor (assets/lounge/quarters.png) through a wide gap cut in the hub's west wall
    (its LOUNGE side door goes; the hub's old QUARTERS door is walled up under a DORMITORY sign);
  * the rec room (GPT, lounge-rec-room-*.png) through a gap cut in the hub's east wall;
  * the lecture hall (GPT, lounge-lecture-hall-*.png) off the rec room's east gap.
The GPT rooms' stray south gaps are walled up from their own south walls.

Writes assets/lounge/lobby.png (the background, its top-left corner at ORIGIN in lobby coordinates)
and assets/lounge/pool_table.png (the rec room's table, keyed and cut). Needs Pillow, numpy, scipy.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GPT = os.path.join(ROOT, "docs", "gpt", "images")
OUT = os.path.join(ROOT, "assets", "lounge")

VOID = np.array([11, 19, 37], dtype=np.float64)

# Where each room's picture goes, in lobby coordinates (the hub's own pixels).
HUB_AT = (0, 0)
DORM_AT = (-1385, 0)  # quarters.png: its east wall under the hub's west wall
BATH_AT = (-2906, 39)  # its east stub ends on the dorm's west wall, the gap centred on the side door
REC_AT = (1360, 100)  # its west wall on the hub's east wall, its west gap = the hub's east gap
HALL_AT = (2711, 95)  # the lecture hall off the rec room's east gap, a short corridor between

ORIGIN = (BATH_AT[0], 0)
SIZE = (HALL_AT[0] + 1536 - ORIGIN[0], 1130)

# The gaps (lobby coordinates).
HUB_WEST_GAP = (548, 728)  # rows through the hub's west wall into the dorm (clear of the hub's corner plant)
HUB_EAST_GAP = (545, 700)  # rows through the hub's east wall into the rec room (= the rec room's west gap)
DORM_SIDE_DOOR = (596, 712)  # the dorm's west wall: the sliding door to the bath block (quarters.png rows)


def load(path: str) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float64)


def gpt(name: str) -> np.ndarray:
    files = sorted(f for f in os.listdir(GPT) if f.startswith(name + "-") and f.endswith(".png"))
    return load(os.path.join(GPT, files[-1]))


def void_mask(img: np.ndarray, tol: float = 14.0) -> np.ndarray:
    """The flat navy outside a room: void-coloured pixels connected to the picture's border."""
    near = np.abs(img - VOID).max(2) < tol
    lab, n = ndimage.label(near)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    m = np.isin(lab, list(border))
    # (and the dark anti-aliased fringe just outside the walls: one pixel)
    return m


class Canvas:
    def __init__(self):
        self.img = np.zeros((SIZE[1], SIZE[0], 3))
        self.img[:] = VOID

    def paste(self, room: np.ndarray, at, keep=None) -> None:
        """Paste a room's picture at `at` (lobby coordinates), its void left out. keep: an optional
        mask (room-sized) of the pixels to take at all."""
        m = ~void_mask(room)
        if keep is not None:
            m &= keep
        x0, y0 = at[0] - ORIGIN[0], at[1] - ORIGIN[1]
        h, w = room.shape[:2]
        cx0, cy0 = max(0, x0), max(0, y0)
        cx1, cy1 = min(SIZE[0], x0 + w), min(SIZE[1], y0 + h)
        sub = self.img[cy0:cy1, cx0:cx1]
        rs = room[cy0 - y0:cy1 - y0, cx0 - x0:cx1 - x0]
        ms = m[cy0 - y0:cy1 - y0, cx0 - x0:cx1 - x0]
        sub[ms] = rs[ms]

    def rect(self, x0, y0, x1, y1):
        """A view of the canvas over a lobby-coordinate rectangle."""
        return self.img[y0 - ORIGIN[1]:y1 - ORIGIN[1], x0 - ORIGIN[0]:x1 - ORIGIN[0]]

    def save(self, path: str) -> None:
        Image.fromarray(np.clip(self.img, 0, 255).astype(np.uint8)).save(path, optimize=True)


def clone(img: np.ndarray, box, src_xy) -> None:
    """Copy img[box] from the same-sized box at src_xy (x, y top-left) of the same picture."""
    x0, y0, x1, y1 = box
    sx, sy = src_xy
    img[y0:y1, x0:x1] = img[sy:sy + (y1 - y0), sx:sx + (x1 - x0)].copy()


def sign(img: np.ndarray, box, text: str, size: int = 17) -> None:
    """Repaint a wall sign's plate (box: its inner face) with new text in the signs' face."""
    x0, y0, x1, y1 = box
    plate = np.median(img[y0 + 2:y1 - 2, x0 + 2:x0 + 6].reshape(-1, 3), axis=0)
    img[y0:y1, x0:x1] = plate
    font = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", size)
    try:
        font.set_variation_by_name("Bold")
    except Exception:
        pass
    w, h = x1 - x0, y1 - y0
    t = Image.new("L", (w * 4, h * 4), 0)
    d = ImageDraw.Draw(t)
    f4 = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", size * 4)
    try:
        f4.set_variation_by_name("SemiBold")
    except Exception:
        pass
    tb = d.textbbox((0, 0), text, font=f4)
    d.text(((w * 4 - (tb[2] - tb[0])) // 2 - tb[0], (h * 4 - (tb[3] - tb[1])) // 2 - tb[1]), text, fill=255, font=f4)
    a = np.asarray(t.resize((w, h), Image.LANCZOS)).astype(np.float64) / 255.0
    a = np.clip((a - 0.25) / 0.5, 0, 1)[..., None]  # crisp, pixel-ish
    ink = np.array([226, 226, 222], dtype=np.float64)
    img[y0:y1, x0:x1] = img[y0:y1, x0:x1] * (1 - a) + ink * a


def shade(img: np.ndarray, box, k: float) -> None:
    x0, y0, x1, y1 = box
    img[y0:y1, x0:x1] *= k


def threshold(c: "Canvas", x: int, y0: int, y1: int) -> None:
    """A steel threshold plate across a gap where two floors meet (a vertical strip at x)."""
    cols = [(34, 38, 52), (88, 96, 114), (128, 136, 152), (104, 112, 130), (78, 86, 104), (30, 34, 46)]
    v = c.rect(x - 3, y0, x + 3, y1)
    for i, col in enumerate(cols):
        v[:, i] = col
    for y in range(4, y1 - y0 - 2, 18):  # bolts
        v[y, 2:4] = (150, 156, 170)
        v[y + 1, 2:4] = (48, 52, 66)


def end_face(c: "Canvas", x0: int, x1: int, y: int, src_y: int = 830, h: int = 18) -> None:
    """A cut wall's end, seen from the south: a short face (the hub's south wall face) under it and its
    shadow on the floor below."""
    c.rect(x0, y, x1, y + h)[:] = c.rect(x0, src_y, x1, src_y + h).copy()
    c.rect(x0, y + h - 1, x1, y + h)[:] *= 0.5
    sh = c.rect(x0 - 4, y + h, x1 + 4, y + h + 8)
    for i in range(8):
        sh[i] *= 0.78 + 0.22 * i / 8.0


def prep_dorm(dorm: np.ndarray) -> np.ndarray:
    d = dorm.copy()
    # The LOUNGE sign on the floor by the old east side door: floor from two tiles up.
    clone(d, (1364, 558, 1446, 594), (1364, 558 - 94))
    return d


def prep_hub(hub: np.ndarray) -> np.ndarray:
    h = hub.copy()
    # The old QUARTERS door (the dorm is through the west wall now): a locked store room.
    sign(h, (139, 366, 249, 389), "STORES", 17)
    return h


def prep_rec(rec: np.ndarray) -> np.ndarray:
    r = rec.copy()
    # Its south niche (a doorway to nowhere): walled up from the south wall to the west of it.
    clone(r, (650, 812, 896, 975), (650 - 420, 812))
    return r


def prep_hall(hall: np.ndarray) -> np.ndarray:
    l = hall.copy()
    # Its stray south gap: walled up from the south wall to the west of it.
    clone(l, (622, 828, 892, 1000), (622 + 330, 828))
    return l


def build(debug: bool = False) -> Canvas:
    hub = prep_hub(load(os.path.join(OUT, "hub.png")))
    dorm = prep_dorm(load(os.path.join(OUT, "quarters.png")))
    bath = gpt("lounge-bath-block")
    rec = prep_rec(gpt("lounge-rec-room"))
    hall = prep_hall(gpt("lounge-lecture-hall"))
    c = Canvas()
    c.paste(bath, BATH_AT)
    c.paste(dorm, DORM_AT)
    c.paste(hub, HUB_AT)
    # The hub's west gap: the dorm floor carried on through the hub's west wall (tile-aligned, three
    # tiles to the west), its orange edge line and the hub's wall lamp gone with the wall.
    g0, g1 = HUB_WEST_GAP
    c.rect(-6, g0, 108, g1)[:] = c.rect(-6 - 3 * 41, g0, 108 - 3 * 41, g1).copy()
    end_face(c, 52, 112, g0 - 18)
    c.rect(52, g1, 112, g1 + 2)[:] *= 0.45  # the lower wall's top edge
    threshold(c, 108, g0, g1)
    # Rec room: its west wall over the hub's east wall; west of x 1400 the hub's floor stays.
    keep = np.ones(rec.shape[:2], bool)
    keep[:, :1404 - REC_AT[0]] = False
    c.paste(rec, REC_AT, keep)
    e0, e1 = HUB_EAST_GAP
    end_face(c, 1398, 1446, e0 - 18)  # the hub's east wall, cut
    threshold(c, 1404, e0, e1)
    # Lecture hall: its west stub on from the rec room's east gap.
    keep = np.ones(hall.shape[:2], bool)
    keep[:, :2806 - HALL_AT[0]] = False
    c.paste(hall, HALL_AT, keep)
    # The dorm's west wall: the side door's gap through it (the door itself is drawn in game).
    # West of the door line the bath block's pale tiles carry on (from its own stub, two tiles back),
    # east of it the dorm's floor.
    d0, d1 = DORM_SIDE_DOOR
    door_x = DORM_AT[0] + 66
    c.rect(BATH_AT[0] + 1536 - 8, d0, door_x, d1)[:] = c.rect(BATH_AT[0] + 1536 - 8 - 62, d0, door_x - 62, d1).copy()
    c.rect(door_x, d0, DORM_AT[0] + 92, d1)[:] = c.rect(door_x + 123, d0, DORM_AT[0] + 92 + 123, d1).copy()
    return c


# --- seat fronts: furniture drawn again over whoever sits in it (lounge.gd _build_fronts) ---
# [name, lobby rect]: the rec room's sofa back, the lecture hall's chair backs (students face the
# screen, their backs to us: the chair back over their hips).
HALL_CHAIRS = [  # (lecture hall picture) chair centre x per row, and the row's chair top / bottom
    ([493, 630, 858, 975, 1100], 435, 497),
    ([490, 624, 858, 978, 1104], 565, 632),
    ([482, 617, 858, 979, 1109], 700, 772),
]


def fronts_list():
    out = [["rec_sofa", (REC_AT[0] + 905, REC_AT[1] + 398, 290, 58)]]
    for r, (xs, top, bot) in enumerate(HALL_CHAIRS):
        for k, x in enumerate(xs):
            out.append(["hall_chair_%d_%d" % (r, k), (HALL_AT[0] + x - 23, HALL_AT[1] + top + 1, 46, 37)])
    return out


def furniture_mask(px: np.ndarray) -> np.ndarray:
    """The furniture in a front's rectangle, not the floor round it: dark, or warm (wood, brass)."""
    lum = px.mean(2)
    warm = (px[..., 0] - px[..., 2]) > 16
    m = (lum < 80) | warm
    m = ndimage.binary_closing(m, iterations=2)
    m = ndimage.binary_fill_holes(m)
    m = ndimage.binary_opening(m, iterations=1)
    lab, n = ndimage.label(m)
    if n > 1:  # the biggest piece (and anything nearly as big)
        sizes = ndimage.sum(m, lab, range(1, n + 1))
        keep = [i + 1 for i, s in enumerate(sizes) if s >= 0.2 * sizes.max()]
        m = np.isin(lab, keep)
    return m


def write_fronts(cv: Canvas) -> None:
    import json
    items = fronts_list()
    pad = 2
    x = y = row_h = 0
    W = 512
    placed = []
    for name, (rx, ry, rw, rh) in items:
        if x + rw + pad > W:
            x = 0
            y += row_h + pad
            row_h = 0
        placed.append((name, (rx, ry, rw, rh), (x, y)))
        x += rw + pad
        row_h = max(row_h, rh)
    atlas = np.zeros((y + row_h, W, 4), dtype=np.uint8)
    out = []
    for name, (rx, ry, rw, rh), (ax, ay) in placed:
        px = cv.rect(rx, ry, rx + rw, ry + rh)
        m = furniture_mask(px)
        atlas[ay:ay + rh, ax:ax + rw, :3] = np.clip(px, 0, 255).astype(np.uint8)
        atlas[ay:ay + rh, ax:ax + rw, 3] = np.where(m, 255, 0)
        out.append({"name": name, "rect": [rx, ry, rw, rh], "atlas": [ax, ay]})
    Image.fromarray(atlas, "RGBA").save(os.path.join(OUT, "lobby_fronts.png"), optimize=True)
    with open(os.path.join(OUT, "lobby_fronts.json"), "w", encoding="utf-8") as f:
        json.dump({"_doc": "tools/lounge_props/lobby.py: lobby_fronts.png regions, drawn over seated pilots", "fronts": out}, f, indent=1)
    print("lobby_fronts.png", atlas.shape[1], "x", atlas.shape[0], len(out), "fronts")


def write_pool_table() -> None:
    sys.path.insert(0, os.path.dirname(__file__))
    import cut_prop
    files = sorted(f for f in os.listdir(GPT) if f.startswith("lounge-pool-table-") and f.endswith(".png"))
    cut_prop.cut(os.path.join(GPT, files[-1]), os.path.join(OUT, "pool_table.png"), 196, True)


if __name__ == "__main__":
    dbg = "--debug" in sys.argv
    cv = build(dbg)
    cv.save(os.path.join(OUT, "lobby.png"))
    print("lobby.png", SIZE, "origin", ORIGIN)
    write_fronts(cv)
    write_pool_table()
    if dbg:
        sp = sys.argv[sys.argv.index("--debug") + 1] if len(sys.argv) > sys.argv.index("--debug") + 1 else "."
        im = Image.open(os.path.join(OUT, "lobby.png"))
        im.resize((im.width // 4, im.height // 4), Image.LANCZOS).save(os.path.join(sp, "lobby_small.png"))
