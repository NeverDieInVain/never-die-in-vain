"""The mission board's pictures, step 2: the in-game photographs of shoot.sh printed as a screenprint poster (the Developer
2026-12-22: "ideally stylised based on real game assets to avoid AI look"). Plain image filters, no AI art: each picture is
cut into a few flat inks by brightness, with halftone between them, an ink line round the shapes, one spot colour kept for
what is red in the game (BETA, the TSFs' trim), the plates a pixel out of register, and paper grain.

  python tools/mission_art/screenprint.py <shots dir> <out dir> [card ...]     -> <out dir>/<card>.png, 1120x400

The board shows a picture as a 560x200 band (mission_board.gd), so the cards are that shape and nothing is cut off. CARDS: card -> its shot, crop and inks.
"""
import os
import sys

import cv2
import numpy as np

W, H, SS = 1120, 400, 2  # (worked at twice the size, then brought down: clean edges)
CARDS = {
    # crop: [x0, y0, x1] as shares of the picture (2.8:1 kept). inks: dark to light. spot: the ink for the game's reds.
    "seawall": {"shot": "ma_seawall_h1", "crop": [0.14, 0.33, 1], "inks": ["#171e26", "#3f6277", "#9fb0a8", "#e9dfc6"], "spot": "#bb4936"},
    "incursion": {"shot": "ma_kunihara_f", "crop": [0, 0.18, 1], "inks": ["#171e26", "#5d6f52", "#c5a560", "#e9dfc6"], "spot": "#b8452f", "gamma": 0.78},
    "hive_beach_horde": {"shot": "ma_hive_a", "crop": [0, 0.12, 1], "inks": ["#171e26", "#5a4458", "#a08d92", "#e9dfc6"], "spot": "#b54a37", "gamma": 0.72},
    "laserjagd_horde": {"shot": "ma_laser_i", "crop": [0, 0.2, 1], "inks": ["#171e26", "#4c6b3f", "#a9b26a", "#e9dfc6"], "spot": "#b8402c"},
    "culling_line": {"shot": "ma_line_a", "crop": [0, 0.05, 1], "inks": ["#171e26", "#7a4a35", "#cf9a5a", "#e9dfc6"], "spot": "#b23a28", "gamma": 0.85, "red": 62},
    "prologue_01": {"shot": "ma_airfield_d", "crop": [0.1, 0.3, 0.8], "inks": ["#171e26", "#4a6a78", "#c2b48a", "#e9dfc6"], "spot": "#b8452f"},
    "tutorial_02": {"shot": "ma_wings_b", "crop": [0.08, 0.28, 0.9], "inks": ["#171e26", "#4f7466", "#b9bf8a", "#e9dfc6"], "spot": "#b8452f"},
    "story_01": {"shot": "ma_fireflies_c", "crop": [0.02, 0.14, 0.88], "inks": ["#171e26", "#4d5a3a", "#b98a4a", "#e9dfc6"], "spot": "#b23a28", "gamma": 1.05},
    "story_02": {"shot": "ma_alarm_b", "crop": [0.1, 0.21, 1], "inks": ["#171e26", "#354a6b", "#8a9aa8", "#e9dfc6"], "spot": "#c0402f", "gamma": 0.75},  # (THE ALARM's)
    "ashfall": {"shot": "ma_ashfall_a", "crop": [0, 0.12, 1], "inks": ["#171e26", "#54504f", "#a89c8c", "#e9dfc6"], "spot": "#c4502a", "gamma": 0.85},
    "sado_island": {"shot": "ma_sado_a", "crop": [0.2, 0.18, 0.9], "inks": ["#171e26", "#3d6a6a", "#a9b8a0", "#e9dfc6"], "spot": "#b8452f"},
    "black_marrow": {"shot": "ma_marrow_a", "crop": [0, 0.12, 1], "inks": ["#171e26", "#574a78", "#c39a6c", "#e9dfc6"], "spot": "#b8402c", "gamma": 1.15},
    # The empty maps (data/missions/open_<zone>.json)
    "open_kitayama": {"shot": "ma_open_kitayama_b", "crop": [0.03, 0.165, 0.96], "inks": ["#171e26", "#4a6b45", "#a9b87a", "#e9dfc6"], "spot": "#b8452f", "gamma": 0.9},
    "open_coast": {"shot": "ma_open_coast_b", "crop": [0.1, 0.215, 0.96], "inks": ["#171e26", "#2f6272", "#9fb79a", "#e9dfc6"], "spot": "#c4502a", "gamma": 0.9},
    "open_asagiri": {"shot": "ma_open_asagiri_b", "crop": [0.2, 0.24, 0.98], "inks": ["#171e26", "#6d6a34", "#c9b765", "#e9dfc6"], "spot": "#b8452f", "gamma": 0.9},
    "open_kunihara": {"shot": "ma_open_kunihara_b", "crop": [0.14, 0.24, 0.94], "inks": ["#171e26", "#3c5648", "#b99f80", "#e9dfc6"], "spot": "#b8452f", "gamma": 1.15},
    "open_sakaigawa": {"shot": "ma_open_sakaigawa_b", "crop": [0.18, 0.26, 0.94], "inks": ["#171e26", "#5e5142", "#ad9f86", "#e9dfc6"], "spot": "#b23a28", "gamma": 0.42},
    "open_seawall": {"shot": "ma_open_seawall_b", "crop": [0.05, 0.155, 0.98], "inks": ["#171e26", "#4c6472", "#cdbf8e", "#e9dfc6"], "spot": "#bb4936", "gamma": 1.0},
    "open_dustbowl": {"shot": "ma_open_dustbowl_a", "crop": [0.0, 0.165, 0.94], "inks": ["#171e26", "#8a5226", "#d6a24e", "#e9dfc6"], "spot": "#a83a24", "gamma": 0.9},
    "open_takane": {"shot": "ma_open_takane_b", "crop": [0.18, 0.24, 0.94], "inks": ["#171e26", "#42604e", "#93a58a", "#e9dfc6"], "spot": "#b8452f", "gamma": 0.62},
    "open_hive_naval": {"shot": "ma_open_hive_naval_a", "crop": [0.0, 0.16, 0.94], "inks": ["#171e26", "#4c4a60", "#9a98a8", "#e9dfc6"], "spot": "#b54a37", "gamma": 0.9},
}
# The charcoal and the paper are the same on every card (Codex's advice), the two inks between them the mission's own.
CUTS = [0.24, 0.50, 0.76]  # where one ink gives way to the next, in the evened-out brightness
SOFT = [0.07, 0.05, 0.02]  # how far each side of a cut the halftone runs: broad in the shadows, next to none in the light
DOT = 11.0  # the halftone's pitch, px at the working size


def ink(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def shift(m, dx, dy):
    return cv2.warpAffine(m, np.float32([[1, 0, dx], [0, 1, dy]]), (m.shape[1], m.shape[0]), borderMode=cv2.BORDER_REPLICATE)


def card(name, shots, out):
    c = CARDS[name]
    img = cv2.imread(os.path.join(shots, c["shot"] + ".png"))
    assert img is not None, c["shot"]
    h, w = img.shape[:2]
    x0, y0, x1 = c["crop"]
    cw = (x1 - x0) * w
    ch = cw * H / W
    assert y0 * h + ch <= h + 1, "%s: the crop runs off the bottom" % name
    img = img[int(y0 * h):int(y0 * h + ch), int(x0 * w):int(x1 * w)]
    w2, h2 = W * SS, H * SS
    img = cv2.resize(img, (w2, h2), interpolation=cv2.INTER_AREA)
    flat = img
    for _ in range(4):  # (texture goes, edges stay)
        flat = cv2.bilateralFilter(flat, 9, 28, 7)
    lab = cv2.cvtColor(flat, cv2.COLOR_BGR2LAB)
    lum = lab[..., 0]
    lum = cv2.createCLAHE(c.get("clahe", 1.6), (4, 3)).apply(lum).astype(np.float32) / 255
    lo, hi = np.percentile(lum, [1, 99])
    lum = np.clip((lum - lo) / (hi - lo), 0, 1) ** c.get("gamma", 1.0)
    # the halftone: a 45 degree dot screen moves each cut by up to its SOFT
    yy, xx = np.mgrid[0:h2, 0:w2].astype(np.float32)
    u, v = (xx + yy) * np.pi / DOT * 0.7071, (xx - yy) * np.pi / DOT * 0.7071
    dots = np.cos(u) * np.cos(v)
    inks = [ink(k) for k in c["inks"]]
    pic = np.ones((h2, w2, 3), np.float32) * inks[-1]
    for i in (2, 1, 0):  # (light to dark, each plate laid over the last, a touch out of register)
        cut = c.get("cuts", CUTS)[i] + dots * SOFT[i]
        m = 1 - smooth(lum, cut - 0.012, cut + 0.012)
        m = shift(m, *[(1.5, -1), (-1, 1), (0, 0)][2 - i])[..., None]
        pic = pic * (1 - m) + inks[i] * m
    # the spot colour: the game's own reds
    a, b = lab[..., 1].astype(np.float32) - 128, lab[..., 2].astype(np.float32) - 128
    red = smooth(a - np.maximum(b - a, 0) * 0.8, c.get("red", 9), c.get("red", 9) + 6)
    red = cv2.morphologyEx(red, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    m = (shift(red, 1.5, 1.5) * smooth(lum, 0.16 + dots * 0.05, 0.19 + dots * 0.05))[..., None]
    pic = pic * (1 - m) + ink(c["spot"]) * m
    # the line: difference of two blurs, the finer the darker
    g = cv2.cvtColor(flat, cv2.COLOR_BGR2GRAY).astype(np.float32) / 255
    d = cv2.GaussianBlur(g, (0, 0), 1.8) - cv2.GaussianBlur(g, (0, 0), 4.0)
    line = smooth(-d, 0.018, 0.034)[..., None]
    pic = pic * (1 - line) + inks[0] * line
    # paper: fibre in the light, ink that didn't take in the dark
    r = np.random.default_rng(sum(map(ord, name)))
    fibre = cv2.GaussianBlur(r.normal(0, 1, (h2, w2)).astype(np.float32), (0, 0), 1.2)
    pic += (fibre * 0.035)[..., None]
    pic = cv2.resize(np.clip(pic, 0, 1), (W, H), interpolation=cv2.INTER_AREA)
    os.makedirs(out, exist_ok=True)
    cv2.imwrite(os.path.join(out, name + ".png"), (pic[..., ::-1] * 255 + 0.5).astype(np.uint8))
    print(name)


if __name__ == "__main__":
    for n in sys.argv[3:] or CARDS:
        card(n, sys.argv[1], sys.argv[2])
