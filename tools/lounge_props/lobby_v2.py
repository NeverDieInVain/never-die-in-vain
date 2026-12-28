"""The lounge v2: one picture for the "lounge" area, laid out to the Developer's hand-drawn plan.

  python tools/lounge_props/lobby_v2.py [--preview OUT.png]

docs/lounge_layout_v2.md has the plan; the rectangles are in lobby_v2_layout.py. Built from the
existing art, cut and re-laid:
  * the HALL in the hub's kit: the old hub picture's north wall (board, briefing door, archive) and its
    mess table pasted where they were; floor tiles, walls, lamps drawn from the hub's own pixels;
  * the CORRIDORS and the BARRACKS in the dorm's kit (quarters.png): its floor, wall, door units;
  * props cut from the rec room picture and two new GPT renders (the kitchen run, the TV unit);
  * the BATH BLOCK and the CLASSROOM (the old lecture hall) pasted whole below the plan, their gaps
    walled up and a door let into each south wall (reached through the corridor's doors).

Writes assets/lounge/lobby.png, lobby_fronts.png/.json (seat fronts), lobby_v2.json (the geometry the
game reads: walk/block rects, doors, seats, points; scripts/lounge_lobby.gd), and the prop sprites
tv_unit.png and (re-cut) pool_table.png. Needs Pillow, numpy, scipy.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(__file__))
import lobby as V1  # noqa: E402  (sign(), furniture_mask(), the GPT picture loader)
import lobby_v2_layout as LY  # noqa: E402

ROOT = V1.ROOT
OUT = V1.OUT
GPT = V1.GPT
VOID = V1.VOID
OX, OY = LY.ORIGIN
W, H = LY.SIZE
RNG = np.random.default_rng(7)


def load(p):
    return V1.load(p)


def gpt_file(name):
    files = sorted(f for f in os.listdir(GPT) if f.startswith(name + "-") and f.endswith(".png"))
    return os.path.join(GPT, files[-1])


# ---------------------------------------------------------------- canvas

class Canvas:
    def __init__(self):
        self.img = np.zeros((H, W, 3))
        self.img[:] = VOID
        self.floor = np.zeros((H, W), bool)  # floor pixels (lit at the end)
        self.kit = np.zeros((H, W), np.int8)  # 1 hub floor, 2 quarters floor
        self.lamps = []  # (x, y, strength, radius)

    def v(self, x0, y0, x1, y1):
        return self.img[y0 - OY:y1 - OY, x0 - OX:x1 - OX]

    def m(self, arr, x0, y0, x1, y1):
        return arr[y0 - OY:y1 - OY, x0 - OX:x1 - OX]

    def put(self, src, at, mask=None):
        """src (h, w, 3) at lobby (x, y); mask (h, w) bool: only those pixels."""
        x, y = at
        h, w = src.shape[:2]
        x0, y0 = max(x, OX), max(y, OY)
        x1, y1 = min(x + w, OX + W), min(y + h, OY + H)
        if x1 <= x0 or y1 <= y0:
            return
        s = src[y0 - y:y1 - y, x0 - x:x1 - x]
        d = self.v(x0, y0, x1, y1)
        if mask is None:
            d[:] = s
            self.m(self.floor, x0, y0, x1, y1)[:] = False
        else:
            mm = mask[y0 - y:y1 - y, x0 - x:x1 - x]
            d[mm] = s[mm]
            self.m(self.floor, x0, y0, x1, y1)[mm] = False

    def save(self, path):
        Image.fromarray(np.clip(self.img, 0, 255).astype(np.uint8)).save(path, optimize=True)


# ---------------------------------------------------------------- kits

HUB = None
QRT = None
REC = None


def straighten(strip, void_right=True):
    """A slanted side-wall band (rows of a picture): each row shifted so the wall's outer edge (where
    the void starts) is one column. Returns the straightened strip and the edge column."""
    h, w = strip.shape[:2]
    near = np.abs(strip - VOID).max(2) < 18
    edges = []
    for r in range(h):
        row = near[r]
        if void_right:
            idx = np.where(~row)[0]
            edges.append(idx.max() + 1 if idx.size else w)
        else:
            idx = np.where(~row)[0]
            edges.append(idx.min() if idx.size else 0)
    edges = np.array(edges, float)
    fit = np.polyval(np.polyfit(np.arange(h), edges, 1), np.arange(h))
    e0 = int(round(fit.min()))
    out = np.zeros_like(strip)
    out[:] = VOID
    for r in range(h):
        sh = int(round(fit[r])) - e0
        if sh > 0:
            out[r, :w - sh] = strip[r, sh:]
        else:
            out[r] = strip[r]
    return out, e0


def floor_tiles(x0, y0, x1, y1, base, tw, th, grout, rng_seed):
    """Procedural floor tiles in a kit's colours (global grid: tiles line up wherever they're drawn)."""
    ys, xs = np.mgrid[y0:y1, x0:x1]
    tx = np.floor(xs / tw).astype(int)
    ty = np.floor(ys / th).astype(int)
    hsh = ((tx * 73856093) ^ (ty * 19349663) ^ rng_seed) & 0xFFFF
    jit = (hsh / 65535.0 - 0.5) * 7.0  # each tile a shade lighter or darker
    img = np.empty((y1 - y0, x1 - x0, 3))
    img[:] = base
    img += jit[..., None]
    n = RNG.normal(0, 1.6, (y1 - y0, x1 - x0))
    n = ndimage.uniform_filter(n, 3) * 2.2  # mottling
    img += n[..., None]
    gx = (xs % tw) == 0
    gy = (ys % th) == 0
    img[gx | gy] -= grout
    hx = (xs % tw) == 1
    hy = (ys % th) == 1
    img[(hx | hy) & ~(gx | gy)] += grout * 0.25
    return img


HUB_FLOOR = np.array([100.0, 100.0, 112.0])
QRT_FLOOR = np.array([124.0, 118.0, 120.0])
AMBER = np.array([196.0, 150.0, 62.0])


def draw_floor(c, r, kit):
    x0, y0, x1, y1 = r
    if kit == 1:
        t = floor_tiles(x0, y0, x1, y1, HUB_FLOOR, 34, 36, 16.0, 11)
    else:
        t = floor_tiles(x0, y0, x1, y1, QRT_FLOOR, 41, 47, 15.0, 23)
    c.v(x0, y0, x1, y1)[:] = t
    c.m(c.floor, x0, y0, x1, y1)[:] = True
    c.m(c.kit, x0, y0, x1, y1)[:] = kit


def amber_rect(c, x0, y0, x1, y1, w=5, gaps=()):
    """An amber guide line round a rectangle (the floors' painted walkway lines). gaps: [(side, a, b)]."""
    def seg(ax0, ay0, ax1, ay1):
        v = c.v(ax0, ay0, ax1, ay1)
        fm = c.m(c.floor, ax0, ay0, ax1, ay1)
        v[fm] = v[fm] * 0.25 + AMBER * 0.75
    sides = {"n": (x0, y0, x1, y0 + w), "s": (x0, y1 - w, x1, y1), "w": (x0, y0, x0 + w, y1), "e": (x1 - w, y0, x1, y1)}
    for k, (a, b, cc, d) in sides.items():
        cut = [g for g in gaps if g[0] == k]
        if not cut:
            seg(a, b, cc, d)
            continue
        if k in "ns":
            xs = [a] + sum([[g[1], g[2]] for g in cut], []) + [cc]
            for i in range(0, len(xs), 2):
                if xs[i + 1] > xs[i]:
                    seg(xs[i], b, xs[i + 1], d)
        else:
            ys = [b] + sum([[g[1], g[2]] for g in cut], []) + [d]
            for i in range(0, len(ys), 2):
                if ys[i + 1] > ys[i]:
                    seg(a, ys[i], cc, ys[i + 1])


# --- the hub kit: north wall profile (rows from the cap's top edge to the floor line) ---
HUB_CAP = 54  # in the hub picture: the north wall's cap top ...
HUB_FLOORLINE = 200  # ... and the floor line under it


def hub_profile():
    a = HUB
    top = a[HUB_CAP:86, 1138:1146].mean(1)  # the cap and the light lip under it
    face = a[86:140, 1190:1202].mean(1) * 1.1  # the upper face
    n = HUB_FLOORLINE - 140
    low = np.empty((n, 3))
    low[:] = (84, 84, 96)  # the lower panel ...
    low[0:2] = (52, 56, 70)  # (its seam)
    low[2] = (104, 102, 112)
    low[n - 22:n - 6] = (58, 61, 75)  # ... the skirting
    low[n - 22] = (40, 44, 58)
    low[n - 6:] = (32, 36, 48)  # and the shadow line at the floor
    for i in range(3, n - 22):  # (a little darker toward the floor)
        low[i] *= 1.0 - 0.12 * i / n
    return np.concatenate([top, face, low], 0)


def north_wall_hub(c, x0, x1, floor_y, pilasters=True, lamps=True):
    prof = hub_profile()
    h = prof.shape[0]
    y0 = floor_y - h
    v = c.v(x0, y0, x1, floor_y)
    v[:] = prof[:, None, :]
    n = ndimage.uniform_filter(RNG.normal(0, 1.4, v.shape[:2]), 2) * 1.8
    v += n[..., None]
    # panel seams in the upper face, every 82 px
    for x in range(x0 - x0 % 82 + 82, x1, 82):
        c.v(x, y0 + 31, x + 1, floor_y - 58)[:] *= 0.86
        c.v(x + 1, y0 + 31, x + 2, floor_y - 58)[:] *= 1.06
    c.m(c.floor, x0, y0, x1, floor_y)[:] = False
    if pilasters:
        pil = HUB[HUB_CAP - 2:HUB_FLOORLINE + 2, 1211:1229]
        for x in range(x0 + 140, x1 - 30, 330):
            c.put(pil, (x, y0 - 2))
    if lamps:
        lamp = HUB[104:152, 1244:1270]
        lm = (lamp.max(2) > 150) | (lamp.mean(2) < 45)
        lm = ndimage.binary_closing(ndimage.binary_fill_holes(ndimage.binary_closing(lm, iterations=2)), iterations=1)
        for x in range(x0 + 230, x1 - 40, 330):
            c.put(lamp, (x, y0 + 50), lm)
            c.lamps.append((x + 13, floor_y + 10, 1.0, 190.0))
    return y0


def south_wall_hub(c, x0, x1, floor_y):
    strip = HUB[804:936, 1273:1353]
    h, w = strip.shape[:2]
    x = x0
    k = 0
    while x < x1:
        s = strip if k % 2 == 0 else strip[:, ::-1]
        ww = min(w, x1 - x)
        c.put(s[:, :ww], (x, floor_y))
        x += ww
        k += 1
    joint = HUB[804:936, 1234:1262]
    for x in range(x0 + 300, x1 - 60, 360):
        c.put(joint, (x, floor_y))
    vent = HUB[882:912, 1404:1462]
    for x in range(x0 + 120, x1 - 80, 360):
        c.put(vent, (x, floor_y + 78))
    return floor_y + h


def side_band(c, src_strip, x_inner, y0, y1, side, kit_floor_y=None):
    """A side wall band from a straightened strip: side 'e' (wall east of the floor, x_inner = the
    floor's east edge) or 'w' (mirrored)."""
    s = src_strip if side == "e" else src_strip[:, ::-1]
    h, w = s.shape[:2]
    y = y0
    while y < y1:
        hh = min(h, y1 - y)
        if side == "e":
            c.put(s[:hh], (x_inner, y))
        else:
            c.put(s[:hh], (x_inner - w, y))
        y += hh


# --- the quarters kit ---
Q_CAP = 168
Q_FLOORLINE = 376


def q_profile():
    """The dorm's wall, cap to floor: its cap and skirting from a plain column, the lit panel between
    them a smooth warm gradient (the picture's own panel is washed by its lamps)."""
    col = QRT[Q_CAP:Q_FLOORLINE, 409:412].mean(1)
    prof = col.copy()
    a, m, b = np.array([96.0, 90.0, 92.0]), np.array([124.0, 110.0, 100.0]), np.array([114.0, 101.0, 92.0])
    for y in range(204, 330):
        t = (y - 204) / 56.0
        prof[y - Q_CAP] = a + (m - a) * t if y < 260 else m + (b - m) * ((y - 260) / 70.0)
    prof[204 - Q_CAP] = (70, 64, 62)
    prof[205 - Q_CAP] = (132, 120, 112)
    return prof


def north_wall_q(c, x0, x1, floor_y, units=None, lamps=True, doors=()):
    """The dorm's north wall: its profile, a pilaster every unit (157 px), a lamp in each panel.
    units: {unit index: door stamp kind}."""
    prof = q_profile()
    h = prof.shape[0]
    y0 = floor_y - h
    v = c.v(x0, y0, x1, floor_y)
    v[:] = prof[:, None, :]
    v += (ndimage.uniform_filter(RNG.normal(0, 1.4, v.shape[:2]), 2) * 1.8)[..., None]
    c.m(c.floor, x0, y0, x1, floor_y)[:] = False
    pil = QRT[Q_CAP - 2:Q_FLOORLINE, 255:276]
    lamp = QRT[254:290, 278:297]
    U = 157
    xs = list(range(x0, x1 - 20, U))
    for i, x in enumerate(xs):
        c.put(pil, (x, y0 - 2))
        if lamps and not any(abs(x + 34 - d) < 80 for d in doors):  # (none half under a door unit: doors=its centres)
            c.put(lamp, (x + 25, y0 + 86))
            c.lamps.append((x + 34, floor_y + 12, 0.9, 170.0))
    c.put(pil, (x1 - 21, y0 - 2))
    return y0, xs


def q_door_unit(c, x, floor_y, number_box=None, plate=None):
    """A dorm door unit (frame, door, keypads; quarters door 02) with its left edge at x. The door
    face rect (lobby) is returned; plate: a sign repainted over the door's number."""
    src = QRT[Q_CAP:Q_FLOORLINE, 289:410].copy()  # left keypad .. right keypad
    src[252 - Q_CAP:292 - Q_CAP, 0:8] = q_profile()[252 - Q_CAP:292 - Q_CAP, None, :]  # (the lamp beside it: not this door's)
    h = src.shape[0]
    y0 = floor_y - h
    if plate:
        # the number "02" and the wing emblem: painted over with the door's own grey, a plate on it
        door = src[60:192, 24:92]
        grey = np.median(door[10:20, 5:15].reshape(-1, 3), 0)
        src[70:150, 35:81] = grey + RNG.normal(0, 1.2, (80, 46, 1))
    c.put(src, (x, y0))
    face = (x + 24, y0 + 60, 68, 132)
    if plate:
        V1.sign(c.img, (x + 2 - OX, y0 + 28 - OY, x + 119 - OX, y0 + 48 - OY), plate, 11 if len(plate) > 10 else 13)
    return face


def q_south_wall(c, x0, x1, floor_y):
    strip = QRT[826:904, 300:460]
    h, w = strip.shape[:2]
    x = x0
    while x < x1:
        ww = min(w, x1 - x)
        c.put(strip[:, :ww], (x, floor_y))
        x += ww
    return floor_y + h


# ---------------------------------------------------------------- stamps (props on the floor)

def obj_mask(px, floor_ref, tol=20.0, grow=1):
    """Pixels of a stamp that aren't plain floor. Floor: greyish (low chroma, not dark) or the amber
    guide lines, in pieces that touch the box's border (the floor round the thing), or close to the
    floor's colour anywhere."""
    lum = px.mean(2)
    chroma = px.max(2) - px.min(2)
    amber = (px[..., 0] - px[..., 2] > 50) & (px[..., 1] - px[..., 2] > 25) & (lum > 110)
    floorish = ((chroma < 26) & (lum > 64)) | amber
    lab, n = ndimage.label(floorish)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    fl = np.isin(lab, list(border)) | (np.abs(px - floor_ref).max(2) <= tol) | amber
    m = ~fl
    m = ndimage.binary_opening(m, iterations=1)
    m = ndimage.binary_closing(m, iterations=2)
    m = ndimage.binary_fill_holes(m)
    lab, n = ndimage.label(m)
    if n:
        sizes = ndimage.sum(m, lab, range(1, n + 1))
        m = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= 60])
    if grow:
        m = ndimage.binary_dilation(m, iterations=grow)
    return m


def stamp(c, src, box, at, floor_ref=None, tol=20.0, grow=1, shadow=True, mask=None):
    x0, y0, x1, y1 = box
    px = src[y0:y1, x0:x1]
    if floor_ref is None:  # the box's own border: the floor round the thing
        bd = np.concatenate([px[0], px[-1], px[:, 0], px[:, -1]], 0)
        floor_ref = np.median(bd, 0)
    m = obj_mask(px, floor_ref, tol, grow) if mask is None else mask
    if shadow:  # a soft contact shadow under it, on the floor
        sh = ndimage.binary_dilation(m, iterations=3) & ~m
        sh = np.roll(sh, 4, axis=0)
        v = c.v(at[0], at[1], at[0] + px.shape[1], at[1] + px.shape[0])
        if v.shape[:2] == sh.shape:
            v[sh] *= 0.9
    c.put(px, at, m)
    return m


def keyed(path, scale):
    """A magenta-keyed GPT prop render: (rgb, alpha mask) cropped and scaled (nearest, pixel art)."""
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(np.float64)
    key = (a[..., 0] > 150) & (a[..., 2] > 150) & (a[..., 1] < 130) & (np.abs(a[..., 0] - a[..., 2]) < 80)
    lab, n = ndimage.label(key)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border))
    # despill the pink fringe
    edge = ndimage.binary_dilation(bg, iterations=2) & ~bg
    sp = edge & (a[..., 0] > a[..., 1] + 40) & (a[..., 2] > a[..., 1] + 40)
    m = np.minimum(np.minimum(a[..., 0], a[..., 2]), a[..., 1] + 30)
    a[sp, 0] = m[sp]
    a[sp, 2] = m[sp]
    ys, xs = np.where(~bg)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    alpha = (~bg)[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    rgba = np.dstack([a, alpha * 255.0]).astype(np.uint8)
    img = Image.fromarray(rgba, "RGBA")
    img = img.resize((max(1, round(img.width * scale)), max(1, round(img.height * scale))), Image.LANCZOS)
    r = np.asarray(img).astype(np.float64)
    return r[..., :3], r[..., 3] >= 128


# ---------------------------------------------------------------- the build

def build():
    global HUB, QRT, REC
    HUB = load(os.path.join(OUT, "hub.png"))
    QRT = load(os.path.join(OUT, "quarters.png"))
    REC = load(gpt_file("lounge-rec-room"))
    c = Canvas()
    geo = {"walk": [], "block": [], "doors": {}, "points": {}, "seats": [], "fronts": [], "zones": LY.zones(), "cam": LY.cam_regions()}
    hx0, hy0, hx1, hy1 = LY.HALL
    WB = LY.HALL_WALL

    # ---------------- HALL
    draw_floor(c, (hx0, hy0, hx1, hy1), 1)
    geo["walk"].append([hx0, hy0, hx1 - hx0, hy1 - hy0])
    # north wall: procedural both sides of the hub's own band
    north_wall_hub(c, hx0 - 4, LY.HUB_BAND[0], hy0)
    north_wall_hub(c, LY.HUB_BAND[1], hx1 + 4, hy0)
    band = HUB[0:HUB_FLOORLINE, LY.HUB_BAND[0]:LY.HUB_BAND[1]]
    keep = ~V1.void_mask(HUB)[0:HUB_FLOORLINE, LY.HUB_BAND[0]:LY.HUB_BAND[1]]
    # (its bottom rows: the hub's own floor out, ours under it, so the floor has no seam at the wall)
    draw_floor(c, (LY.HUB_BAND[0], 184, LY.HUB_BAND[1], hy0), 1)
    low = band[184:]
    floorish = ((low.max(2) - low.min(2)) < 26) & (low.mean(2) > 70)
    keep[184:] &= ~floorish
    c.put(band, (LY.HUB_BAND[0], 0), keep)
    # the hub's floor-standing things along that wall (board desk, plants, archive desk, chair, shelf)
    stamp(c, HUB, (330, 192, 600, 300), (330, 192), tol=22)
    stamp(c, HUB, (598, 192, 662, 262), (598, 192), tol=22)
    stamp(c, HUB, (880, 192, 942, 262), (880, 192), tol=22)
    stamp(c, HUB, (942, 192, 1200, 330), (942, 192), tol=22)
    c.lamps += [(270, 230, 1.0, 200), (677, 230, 1.0, 200), (874, 230, 1.0, 200), (1258, 230, 0.9, 190)]
    # the mess table (and its rug), as it was
    rug = (568, 330, 982, 702)
    c.v(*rug)[:] *= 0.86
    amber_rect(c, rug[0], rug[1], rug[2], rug[3], 5)
    stamp(c, HUB, (590, 335, 960, 690), (590, 335), tol=14)
    # the hub's sofa nook (west of the table)
    nook = (150, 540, 460, 760)
    c.v(nook[0] + 6, nook[1] + 6, nook[2] - 6, nook[3] - 6)[:] *= 0.9
    amber_rect(c, *nook, 5)
    stamp(c, HUB, (185, 545, 450, 750), (185, 545), tol=14)
    # guide lines: the walkway in front of the north wall, round the rec areas
    amber_rect(c, 100, hy0 + 140, 1250, 800, 5, gaps=[("n", 690, 860)])

    # side walls (straightened from the hub's east wall), the corridor gaps
    estrip, ee = straighten(HUB[655:735, 1400:1520])
    estrip = estrip[:, :ee - 0]
    inner = 1425 - 1400  # the hub's floor edge in the strip
    est = estrip[:, inner:]
    side_band(c, est, hx1, hy0 - 146, LY.EAST_GAP[0], "e")
    side_band(c, est, hx1, LY.EAST_GAP[1], hy1 + 4, "e")
    side_band(c, est, hx0, hy0 - 146, LY.WEST_GAP[0], "w")
    side_band(c, est, hx0, LY.WEST_GAP[1], hy1 + 4, "w")
    slamp = HUB[600:660, 1425:1460]
    slm = (slamp.max(2) > 150) | (slamp.mean(2) < 40)
    slm = ndimage.binary_fill_holes(ndimage.binary_closing(slm, iterations=2))
    for y in (330, 900):
        c.put(slamp, (hx1 + 8, y), slm)
        c.put(slamp[:, ::-1], (hx0 - 8 - slamp.shape[1], y), slm[:, ::-1])
        c.lamps += [(hx1 - 20, y + 30, 0.8, 170), (hx0 + 20, y + 30, 0.8, 170)]
    # south wall, the hangar stairs (the hub's, moved down)
    south_wall_hub(c, hx0 - est.shape[1], hx1 + est.shape[1], hy1)
    sy = LY.STAIRS_SHIFT
    stairs = HUB[770:1024, 590:950]
    keep = ~ndimage.binary_dilation(V1.void_mask(HUB)[770:1024, 590:950], iterations=2)  # (its anti-aliased edge into the void out too)
    keep[0:30, 0:24] = False  # (the hub's stray bits west of the stairs' pillar)
    c.put(stairs, (590, 770 + sy), keep)
    geo["walk"].append([680, 800 + sy - 6, 175, 101])  # down the stairs (the doorway's floor)
    geo["doors"]["hangar"] = {"face": None, "dir": [0, 1], "gate": [680, 800 + sy, 175, 95], "to": "hangar", "to_door": "lounge"}
    geo["block"] += [[590, 1020, 92, 60], [853, 1020, 97, 60]]  # the stair heads' pillars
    for x in (hx0 + 60, 1010):  # plants: the south-west corner, beside the hangar stairs (the south-east is the dance floor)
        stamp(c, QRT, (1236, 735, 1320, 842), (x - 42, hy1 - 104))
        geo["block"].append([x - 25, hy1 - 50, 50, 50])

    # ---------------- KITCHEN (north wall, east end)
    krgb, ka = keyed(gpt_file("lounge-kitchen-counter"), 0.42)
    kx = hx1 - krgb.shape[1] - 8
    ky = hy0 - round((418 - 215) * 0.42)  # (the counter's back edge on the wall's floor line)
    c.put(krgb, (kx, ky), ka)
    geo["block"].append([kx, hy0, krgb.shape[1], ky + krgb.shape[0] - hy0 - 6])
    geo["points"]["kitchen"] = [kx + krgb.shape[1] * 0.5, ky + krgb.shape[0] + 30]
    c.lamps += [(kx + 120, hy0 + 150, 0.9, 210), (kx + 420, hy0 + 150, 0.9, 210)]
    # the PEEPMASTER (a sprite: lounge.gd) at the kitchen's west end
    geo["points"]["peep_feet"] = [kx - 62, hy0 + 92]
    geo["block"].append([kx - 112, hy0, 100, 98])
    geo["points"]["peep"] = [kx - 62, hy0 + 150]
    # the breakfast bar and its three stools (the rec room's bar, cut)
    bar_box = (1020, 580, 1345, 795)
    bar_at = (kx + 40, hy0 + 205)
    stamp(c, REC, bar_box, bar_at, tol=18)
    rb = lambda p: [p[0] - bar_box[0] + bar_at[0], p[1] - bar_box[1] + bar_at[1]]  # noqa: E731
    geo["block"] += [rb((1025, 625)) + [315, 122], rb((1072, 745)) + [190, 32]]
    geo["seats"] += [{"kind": "bar", "hips": rb((x, 726)), "face": 0.0, "approach": rb((x, 800))} for x in (1092.0, 1170.0, 1240.0)]
    c.lamps.append((bar_at[0] + 160, bar_at[1] + 120, 0.7, 200))

    # ---------------- GAMES CORNER (north wall, west end): arcade, darts, cue rack, posters
    def wall_item(box, at, src=None):
        src = REC if src is None else src
        x0, y0, x1, y1 = box
        px = src[y0:y1, x0:x1]
        ref = np.median(np.concatenate([px[0], px[:, 0], px[:, -1]], 0), 0)
        m = obj_mask(px, ref, 24, 1)
        c.put(px, at, m)
    rec_floor = 255  # the rec room's north wall floor line
    dy = hy0 - rec_floor
    wall_item((372, 118, 520, 204), (hx0 + 230, 118 + dy + 8))  # dart board + score board
    geo["points"]["darts_board"] = [hx0 + 230 + (415 - 372), 160 + dy + 8]
    geo["points"]["darts"] = [hx0 + 230 + (415 - 372), hy0 + 46]
    wall_item((538, 108, 630, 245), (hx0 + 390, 108 + dy + 2))  # cue rack
    wall_item((668, 108, 840, 212), (hx0 + 470, 108 + dy + 10))  # posters
    stamp(c, REC, (236, 120, 322, 292), (hx0 + 60, 120 + dy + 4), tol=22)  # the arcade cabinet
    geo["block"] += [[hx0 + 64, hy0 - 10, 75, 52]]
    geo["points"]["arcade"] = [hx0 + 60 + (277 - 236), hy0 + 60]

    # ---------------- REC AREA 1 (south-west): the TV and the couch facing it
    trgb, ta = keyed(gpt_file("lounge-tv-unit"), 0.44)
    sofa_box = (895, 292, 1312, 482)  # coffee table, sofa, armchair (rec room)
    set_at = (hx0 + 50, hy1 - (482 - 292) - 70)  # (a lane behind the couch: you sit down from it)
    rs = lambda p: [p[0] - sofa_box[0] + set_at[0], p[1] - sofa_box[1] + set_at[1]]  # noqa: E731
    tv_cx = rs((1070, 0))[0]
    tv_at = (int(tv_cx - trgb.shape[1] / 2), set_at[1] - trgb.shape[0] + 4)
    rug = (set_at[0] - 20, tv_at[1] + trgb.shape[0] - 40, set_at[0] + (sofa_box[2] - sofa_box[0]) + 20, hy1 - 6)
    c.v(*rug)[:] *= 0.9
    amber_rect(c, *rug, 4)
    sh = ndimage.binary_dilation(ta, iterations=3) & ~ta
    c.v(tv_at[0], tv_at[1] + 4, tv_at[0] + trgb.shape[1], tv_at[1] + 4 + trgb.shape[0])[np.roll(sh, 0, 0)] *= 0.75
    c.put(trgb, tv_at, ta)
    stamp(c, REC, sofa_box, set_at, tol=18)
    # the TV's screen (RecTV draws on it): measured on the keyed render
    scr = np.array([360, 298, 680, 458]) - np.array([275, 240, 275, 240])
    geo["points"]["tv_screen"] = [tv_at[0] + scr[0] * 0.44, tv_at[1] + scr[1] * 0.44, (scr[2] - scr[0]) * 0.44, (scr[3] - scr[1]) * 0.44]
    geo["block"] += [[tv_at[0] + 4, tv_at[1] + trgb.shape[0] - 70, trgb.shape[1] - 8, 66]]
    geo["block"] += [rs((970, 180 + 120)) + [200, 58], rs((900, 350)) + [298, 112], rs((1200, 296)) + [110, 132]]
    geo["seats"] += [{"kind": "sofa", "hips": rs((x, 428)), "face": 0.0, "approach": rs((x, 484))} for x in (975.0, 1047.0, 1117.0)]
    geo["seats"].append({"kind": "armchair", "hips": rs((1252, 362)), "face": 0.9, "approach": rs((1258, 446))})
    geo["fronts"].append(["rec_sofa", rs((905, 398)) + [290, 58]])
    c.lamps.append((tv_cx, set_at[1] + 60, 0.6, 260))

    # ---------------- REC AREA 2 (south-east): the compact pool table, the dance floor, the jukebox
    PS = 0.56  # (the Developer: compact, "doesn't dominate")
    pool_feet = [hx1 - 450, hy1 - 66]
    geo["points"]["pool_feet"] = pool_feet
    geo["points"]["pool_scale"] = PS
    mid = [pool_feet[0], pool_feet[1] - 98 * PS]
    geo["points"]["pool"] = mid
    geo["points"]["pool_spots"] = [[mid[0], mid[1] - 112 * PS - 2], [mid[0], mid[1] + 120 * PS + 4], [mid[0] - 222 * PS - 4, mid[1] + 2], [mid[0] + 222 * PS + 4, mid[1] + 2]]
    geo["block"].append([pool_feet[0] - 194 * PS, pool_feet[1] - 186 * PS, 388 * PS, 180 * PS])
    prug = (pool_feet[0] - 175, pool_feet[1] - 175, pool_feet[0] + 175, hy1 - 8)
    c.v(*prug)[:] *= 0.88
    amber_rect(c, *prug, 4)
    dance = [hx1 - 250, hy1 - 214, 230, 198]
    geo["points"]["dance_rect"] = dance
    juke = [dance[0] + 115, dance[1] - 6]
    geo["points"]["juke_feet"] = juke
    geo["points"]["jukebox"] = [juke[0] - 70, juke[1] + 6]
    geo["block"].append([juke[0] - 42, juke[1] - 40, 84, 44])
    c.lamps += [(mid[0], mid[1], 0.8, 230), (dance[0] + 115, dance[1] + 100, 0.6, 200)]

    # ---------------- WEST CORRIDOR (dorm kit)
    cx0, cy0, cx1, cy1 = LY.WEST_CORR
    draw_floor(c, (cx0, cy0, cx1, cy1), 2)
    draw_floor(c, (cx1, cy0, hx0, cy1), 2)  # through the hall's west wall
    draw_floor(c, (LY.SPINE[2], cy0, cx0, cy1), 2)  # and the spine's east wall
    geo["walk"].append([cx0 - 10, cy0, hx0 + 20 - (cx0 - 10), cy1 - cy0])  # (on into the hall)
    north_wall_q(c, cx0, cx1, cy0, doors=(LY.BATH_DOOR_X,))
    bath_face = q_door_unit(c, LY.BATH_DOOR_X - 58, cy0, plate="BATHROOM")
    sw_bot = q_south_wall(c, cx0, cx1, cy1)
    amber_rect(c, cx0 + 20, cy0 + 24, cx1 + 30, cy1 - 24, 4, gaps=[("e", 0, 99999)])
    c.lamps += [(cx0 + 200, cy0 + 60, 0.8, 170), (cx1 - 120, cy0 + 60, 0.8, 170)]
    # the hall's west doorway: a steel threshold where the floors meet
    V1_threshold(c, hx0, cy0, cy1)
    geo["doors"]["bath"] = {"face": list(bath_face), "dir": [0, -1], "gate": [bath_face[0] + 6, bath_face[1] + 70, bath_face[2] - 12, 98],
                            "to": "lounge", "to_door": "bath_out"}
    cls = heroes_door(c, LY.CLASS_DOOR_X, cy1, "CLASSROOM")
    geo["doors"]["classroom"] = dict(cls, to="lounge", to_door="class_out")

    # ---------------- BARRACKS spine (dorm kit)
    sx0, sy0, sx1, sy1 = LY.SPINE
    SW = LY.SPINE_WALL
    draw_floor(c, (sx0, sy0, sx1, sy1), 2)
    geo["walk"].append([sx0, sy0, sx1 - sx0, sy1 - sy0])
    geo["walk"].append([sx1 - 10, cy0, SW + 30, cy1 - cy0])  # into the corridor
    north_wall_q(c, sx0 - 4, sx1 + 4, sy0, lamps=False)
    c.put(QRT[254:290, 278:297], (sx0 + 128, sy0 - 208 + 86))
    c.lamps.append((sx0 + 140, sy0 + 20, 0.9, 200))
    q_south_wall(c, sx0 - SW, sx1 + SW, sy1)
    qstrip, qe = straighten(QRT[560:680, 1420:1536])
    qin = 1446 - 1420
    qst = qstrip[:, qin:qe]
    side_band(c, qst, sx1, sy0 - 208, cy0, "e")
    side_band(c, qst, sx1, cy1, sy1 + 2, "e")
    side_band(c, qst, sx0, sy0 - 208, sy1 + 2, "w")
    # the corridor's own walls meet the spine's band
    amber_rect(c, sx0 + 22, sy0 + 26, sx1 - 22, sy1 - 22, 4, gaps=[("e", cy0 - 10, cy1 + 10)])
    for k, y in enumerate(LY.BED_Y):  # the bedroom doors: side doors (LoungeDoor draws them), numbered
        for side, n in (("w", k + 1), ("e", k + 5)):
            if side == "w":
                face = [sx0 - 30, y - 58, 28, 116]
                gate = [sx0 - 34, y - 46, 58, 92]
                d = [-1, 0]
                plate = (sx0 - 52, y - 92, sx0 - 8, y - 74)
            else:
                face = [sx1 + 2, y - 58, 28, 116]
                gate = [sx1 - 24, y - 46, 58, 92]
                d = [1, 0]
                plate = (sx1 + 8, y - 92, sx1 + 52, y - 74)
            geo["doors"]["r%d" % n] = {"face": face, "dir": d, "gate": gate, "to": "bedroom", "to_door": "door", "room": n}
            c.lamps.append((sx0 + 30 if side == "w" else sx1 - 30, y, 0.5, 120))
    # the north end: lockers and the WARDROBE (a sprite: lounge.gd) against the wall
    lk = QRT[716:842, 360:536]
    lum = lk.mean(2)
    lm = ((lk[..., 2] - lk[..., 0] > 6) & (lum > 60)) | (lum < 70) | ((lk[..., 0] - lk[..., 2]) > 40)  # (blue-grey steel, its dark seams, the red emblem)
    lm = ndimage.binary_fill_holes(ndimage.binary_closing(lm, iterations=3))
    lab, n = ndimage.label(lm)
    if n:
        sizes = ndimage.sum(lm, lab, range(1, n + 1))
        lm = lab == (int(np.argmax(sizes)) + 1)
    c.put(lk, (sx0 + 6, sy0 - 36), lm)  # the lockers
    geo["block"].append([sx0 + 8, sy0, 172, 84])
    geo["points"]["wardrobe_feet"] = [sx1 - 52, sy0 + 76]
    geo["points"]["wardrobe"] = [sx1 - 52, sy0 + 128]
    geo["block"].append([sx1 - 90, sy0, 76, 82])
    # the south end: the two benches (seats), a plant
    for bx, (b0, b1), xs in (((sx0 + 4), (212, 356), (255.0, 315.0)), ((sx0 + 150), (942, 1074), (978.0, 1038.0))):
        stamp(c, QRT, (b0, 756, b1, 838), (bx, sy1 - 82), tol=20)
        geo["block"].append([bx + 4, sy1 - 72, b1 - b0 - 8, 66])
        for x in xs:
            hips = [bx + x - b0, sy1 - 82 + 797 - 756]
            geo["seats"].append({"kind": "dorm", "hips": hips, "face": 0.0, "approach": [hips[0], hips[1] - 52]})

    # ---------------- CAPTAIN'S CORRIDOR (dorm kit)
    kx0, ky0, kx1, ky1 = LY.CAPT_CORR
    draw_floor(c, (kx0, ky0, kx1, ky1), 2)
    draw_floor(c, (hx1, ky0, kx0, ky1), 2)  # through the hall's east wall
    geo["walk"].append([kx0 - 60, ky0, kx1 - kx0 + 60, ky1 - ky0])
    north_wall_q(c, kx0, kx1, ky0, doors=(LY.HEROES_DOOR_X, LY.OFFICE_DOOR_X))
    q_south_wall(c, kx0, kx1 + LY.CAPT_END_WALL, ky1)
    side_band(c, qst, kx1, ky0 - 208, ky1 + 2, "e")
    hf = q_door_unit(c, LY.HEROES_DOOR_X - 58, ky0, plate="HALL OF HEROES")
    of = q_door_unit(c, LY.OFFICE_DOOR_X - 58, ky0, plate="C.O. OFFICE")
    geo["doors"]["hall"] = {"face": list(hf), "dir": [0, -1], "gate": [hf[0] + 6, hf[1] + 70, hf[2] - 12, 98], "to": "hall", "to_door": "lounge"}
    geo["doors"]["office"] = {"face": list(of), "dir": [0, -1], "gate": [of[0] + 6, of[1] + 70, of[2] - 12, 98], "to": "office", "to_door": "lounge"}
    amber_rect(c, kx0 - 30, ky0 + 22, kx1 - 20, ky1 - 22, 4, gaps=[("w", 0, 99999)])
    V1_threshold(c, hx1, ky0, ky1)
    stamp(c, QRT, (1236, 735, 1320, 842), (kx1 - 90, ky1 - 104))  # a plant at the end
    geo["block"].append([kx1 - 86, ky1 - 50, 76, 48])

    # ---------------- the rooms behind doors: the BATH BLOCK and the CLASSROOM
    bath = load(gpt_file("lounge-bath-block"))
    bath = prep_bath(bath)
    c.put(bath, LY.BATH_AT, ~V1.void_mask(bath))
    for (px, py) in ((1290, 520), (1290, 690)):  # plants by the walled-up stub
        stamp(c, QRT, (1236, 735, 1320, 842), (LY.BATH_AT[0] + px - 30, LY.BATH_AT[1] + py))
    b = heroes_door(c, LY.BATH_AT[0] + 1190, LY.BATH_AT[1] + 842, "CORRIDOR", draw_only=False)
    geo["doors"]["bath_out"] = dict(b, to="lounge", to_door="bath")
    lect = load(gpt_file("lounge-lecture-hall"))
    lect = prep_lecture(lect)
    c.put(lect, LY.CLASS_AT, ~V1.void_mask(lect))
    stamp(c, QRT, (1236, 735, 1320, 842), (LY.CLASS_AT[0] + 232, LY.CLASS_AT[1] + 470))
    cl = heroes_door(c, LY.CLASS_AT[0] + 744, LY.CLASS_AT[1] + 842, "CORRIDOR")
    geo["doors"]["class_out"] = dict(cl, to="lounge", to_door="classroom")

    light(c)
    return c, geo


def V1_threshold(c, x, y0, y1):
    cols = [(34, 38, 52), (88, 96, 114), (128, 136, 152), (104, 112, 130), (78, 86, 104), (30, 34, 46)]
    v = c.v(x - 3, y0, x + 3, y1)
    for i, col in enumerate(cols):
        v[:, i] = col
    for y in range(4, y1 - y0 - 2, 18):
        v[y, 2:4] = (150, 156, 170)
        v[y + 1, 2:4] = (48, 52, 66)


def heroes_door(c, cx, floor_y, text, draw_only=False):
    """The hub's HALL OF HEROES door (a door in a south wall, its landing and sign below) at door
    centre x, its wall's top on floor_y; the sign repainted. Returns {face, dir, gate}."""
    src = HUB[792:1000, 270:500].copy()
    keep = ~V1.void_mask(HUB)[792:1000, 270:500]
    x = int(cx - (393 - 270))
    y = int(floor_y - 4)
    c.put(src, (x, y), keep)
    V1.sign(c.img, (x + 52 - OX, y + 146 - OY, x + 198 - OX, y + 170 - OY), text, 15)
    face = [x + 333 - 270, y + 830 - 792, 120, 90]
    gate = [x + 348 - 270, y + 795 - 792 - 4, 90, 79]
    return {"face": face, "dir": [0, 1], "gate": gate}


def prep_bath(b):
    b = b.copy()
    # its east stub (to the old dorm's side door): the stub gone, the wall carried up over the gap
    # from its plain stretch below, straightened (plants hide the join: build())
    b[500:740, 1392:] = VOID
    st, e0 = straighten(b[740:830, 1300:1536], void_right=True)
    for y in range(560, 740, 90):
        n = min(90, 740 - y)
        b[y:y + n, 1340:1300 + e0] = st[:n, 40:e0]
        b[y:y + n, 1300 + e0:] = VOID
    return b


def prep_lecture(l):
    l = l.copy()
    # its west stub (to the old rec room): the stub gone, the wall carried up over the gap
    l[420:620, :150] = VOID
    st, e0 = straighten(l[700:780, 60:232], void_right=False)
    for y in range(436, 612, 80):
        n = min(80, 612 - y)
        l[y:y + n, 60 + e0:232] = st[:n, e0:]
        l[y:y + n, :60 + e0] = VOID
    return l


def light(c):
    """Warm pools under the lamps on the floor, the floor a shade darker away from them."""
    ys, xs = np.mgrid[0:H, 0:W]
    acc = np.zeros((H, W))
    for (x, y, s, r) in c.lamps:
        x0, x1 = int(max(0, x - OX - 2.5 * r)), int(min(W, x - OX + 2.5 * r))
        y0, y1 = int(max(0, y - OY - 2.5 * r)), int(min(H, y - OY + 2.5 * r))
        if x1 <= x0 or y1 <= y0:
            continue
        dx = xs[y0:y1, x0:x1] - (x - OX)
        dy = (ys[y0:y1, x0:x1] - (y - OY)) * 1.3
        acc[y0:y1, x0:x1] += s * np.exp(-(dx * dx + dy * dy) / (r * r))
    acc = np.clip(acc, 0, 1.4)
    f = c.floor
    warm = np.array([22.0, 15.0, 4.0])
    c.img[f] = c.img[f] * (0.92 + 0.1 * acc[f])[:, None] + warm * acc[f][:, None]


def write_fronts(c, geo):
    """Seat fronts (lounge.gd _build_fronts): the couch's back and the classroom's chair backs, cut
    out again (lobby_fronts.png) and drawn over whoever sits in them."""
    items = [[n, tuple(int(round(v)) for v in r)] for n, r in geo["fronts"]]
    for r, (xs, top, bot) in enumerate(V1.HALL_CHAIRS):
        for k, x in enumerate(xs):
            items.append(["hall_chair_%d_%d" % (r, k), (LY.CLASS_AT[0] + x - 23, LY.CLASS_AT[1] + top + 1, 46, 37)])
    pad, Wd = 2, 512
    x = y = row_h = 0
    placed = []
    for name, (rx, ry, rw, rh) in items:
        if x + rw + pad > Wd:
            x = 0
            y += row_h + pad
            row_h = 0
        placed.append((name, (rx, ry, rw, rh), (x, y)))
        x += rw + pad
        row_h = max(row_h, rh)
    atlas = np.zeros((y + row_h, Wd, 4), dtype=np.uint8)
    out = []
    for name, (rx, ry, rw, rh), (ax, ay) in placed:
        px = c.v(rx, ry, rx + rw, ry + rh)
        m = V1.furniture_mask(px)
        atlas[ay:ay + rh, ax:ax + rw, :3] = np.clip(px, 0, 255).astype(np.uint8)
        atlas[ay:ay + rh, ax:ax + rw, 3] = np.where(m, 255, 0)
        out.append({"name": name, "rect": [rx, ry, rw, rh], "atlas": [ax, ay]})
    Image.fromarray(atlas, "RGBA").save(os.path.join(OUT, "lobby_fronts.png"), optimize=True)
    with open(os.path.join(OUT, "lobby_fronts.json"), "w", encoding="utf-8") as f:
        json.dump({"_doc": "tools/lounge_props/lobby_v2.py: lobby_fronts.png regions, drawn over seated pilots", "fronts": out}, f, indent=1)
    print("lobby_fronts.png", atlas.shape[1], "x", atlas.shape[0], len(out), "fronts")


def rnd(v):
    if isinstance(v, (list, tuple)):
        return [rnd(x) for x in v]
    if isinstance(v, dict):
        return {k: rnd(x) for k, x in v.items()}
    if isinstance(v, (float, np.floating)):
        return round(float(v), 1)
    if isinstance(v, np.integer):
        return int(v)
    return v


def main():
    c, geo = build()
    prev = None
    if "--preview" in sys.argv:
        prev = sys.argv[sys.argv.index("--preview") + 1]
    if prev:
        im = Image.fromarray(np.clip(c.img, 0, 255).astype(np.uint8))
        if "--crop" in sys.argv:
            x0, y0, x1, y1 = map(int, sys.argv[sys.argv.index("--crop") + 1].split(","))
            im = im.crop((x0 - OX, y0 - OY, x1 - OX, y1 - OY))
        sc = float(sys.argv[sys.argv.index("--scale") + 1]) if "--scale" in sys.argv else 0.25
        im.resize((int(im.width * sc), int(im.height * sc)), Image.LANCZOS if sc < 1 else Image.NEAREST).save(prev)
        print("preview", prev, im.size)
        return
    c.save(os.path.join(OUT, "lobby.png"))
    print("lobby.png", (W, H), "origin", (OX, OY))
    write_fronts(c, geo)
    geo["origin"] = [OX, OY]
    geo["_doc"] = "tools/lounge_props/lobby_v2.py: the lounge v2's geometry (lobby px), read by scripts/lounge_lobby.gd"
    with open(os.path.join(OUT, "lobby_v2.json"), "w", encoding="utf-8") as f:
        json.dump(rnd(geo), f, indent=1)
    print("lobby_v2.json:", len(geo["walk"]), "walk,", len(geo["block"]), "block,", len(geo["doors"]), "doors,", len(geo["seats"]), "seats")


if __name__ == "__main__":
    main()
