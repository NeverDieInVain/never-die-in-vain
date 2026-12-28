"""Loading screen art, step 2: the in-game pictures of shoot.gd painted over with plain filters (the Developer 2026-12-12:
"generic TSF images in various settings (from the game then filtered) like for title screen"). No AI art: a Kuwahara brush,
a colour grade per picture, haze, glow, embers, grain and a vignette, as tools/youtube/title_real.py does the title screen.

  python tools/loading_art/filter.py <shots dir> <out dir> [name ...]     -> <out dir>/<name>.jpg, 2048x1152
LOOKS: name -> the shot it comes from and its grade. The text and the tip sit bottom left (loading_screen.gd): the subject
stays in the middle or on the right, and the ground goes dark.
"""
import os
import sys

import cv2
import numpy as np

W, H = 2048, 1152
DEFAULTS = {
    "crop": None,  # [x0, y0, x1] as shares of the picture's width / height (16:9 kept)
    "flip": False,
    "brush": 3,  # px: the Kuwahara window's radius (small: "dont blur it quite so much", the title screen's round)
    "detail": 0.45,  # share of the sharp picture kept on top of the brushwork
    "clarity": 0.75,  # local contrast: the machines' plates and the clouds' edges stand out
    "grit": 0.5,  # soot and scratches worked into everything, as the title screen's
    "gain": 1.0, "gamma": 1.0, "sat": 0.9, "contrast": 0.55,
    "shadow": (0.06, 0.05, 0.10), "light": (1.0, 0.80, 0.58), "tint": 0.4,  # split toning: dark and bright ends (RGB), how much
    "smoke": 0.0, "smoke_at": 0.35, "smoke_c": (0.07, 0.05, 0.07),  # dark smoke drifting over the sky: how much, where (0 top .. 1), colour
    "glow": 0.3, "glow_at": 0.66,  # bloom: how much, from which brightness
    "haze": (0.0, 0.6, (0.6, 0.4, 0.35)),  # (how much, where down the picture 0..1, colour): drifting haze over the far ground
    "embers": 0, "ember": (1.0, 0.5, 0.16),
    "sun": None,  # (x, y, reach, how much, colour): the low sun's light spreading through the air
    "floor": 0.45,  # how far the bottom of the picture is darkened
    "grain": 0.014, "vignette": 0.55,
}
LOOKS = {
    "dusk_street": {"shot": "la_city_b", "embers": 150, "smoke": 0.45, "smoke_at": 0.12, "gamma": 1.12, "haze": (0.45, 0.64, (0.85, 0.42, 0.25)), "sat": 0.85,
        "light": (1.0, 0.72, 0.42), "sun": (0.46, 0.60, 0.30, 0.55, (1.0, 0.5, 0.2))},
    "dusk_shore": {"shot": "la_beach_b", "embers": 110, "smoke": 0.4, "smoke_at": 0.06, "gamma": 1.12, "haze": (0.35, 0.78, (0.8, 0.45, 0.32)),
        "light": (1.0, 0.74, 0.45), "sun": (0.923, 0.404, 0.22, 0.8, (1.0, 0.55, 0.22))},
    "storm": {"shot": "la_storm_b4", "gain": 1.5, "gamma": 1.25, "sat": 0.75, "shadow": (0.03, 0.06, 0.10), "light": (0.72, 0.84, 1.0), "tint": 0.5, "smoke": 0.35,
        "smoke_c": (0.04, 0.05, 0.07), "haze": (0.35, 0.72, (0.36, 0.44, 0.52)), "glow_at": 0.5},
    "open_country": {"shot": "la_fields_d2", "gamma": 0.95, "sat": 0.8, "shadow": (0.05, 0.08, 0.12), "light": (1.0, 0.90, 0.70), "tint": 0.4, "smoke": 0.0,
        "haze": (0.3, 0.6, (0.75, 0.72, 0.62)), "glow": 0.25},
    "carrier_night": {"shot": "la_carrier_deck2", "gain": 1.6, "gamma": 1.35, "sat": 0.9, "shadow": (0.03, 0.06, 0.12), "light": (1.0, 0.86, 0.62), "tint": 0.4,
        "smoke": 0.3, "smoke_c": (0.05, 0.07, 0.11), "haze": (0.0, 0.35, (0.16, 0.22, 0.32)), "glow": 0.6, "glow_at": 0.5, "floor": 0.3},
    "sea_wall": {"shot": "la_wall_c", "gain": 1.1, "gamma": 1.0, "sat": 0.8, "shadow": (0.06, 0.07, 0.09), "light": (1.0, 0.82, 0.60), "tint": 0.5,
        "smoke": 0.4, "embers": 60, "haze": (0.3, 0.7, (0.62, 0.52, 0.44)), "sun": (0.16, 0.50, 0.35, 0.45, (1.0, 0.62, 0.34))},
    "hangar_four": {"shot": "la_hangar_b", "gain": 1.15, "gamma": 1.15, "sat": 0.75, "shadow": (0.04, 0.06, 0.09), "light": (1.0, 0.80, 0.52), "tint": 0.5,
        "smoke": 0.25, "smoke_c": (0.10, 0.09, 0.08), "haze": (0.2, 0.7, (0.55, 0.46, 0.34)), "glow": 0.5, "glow_at": 0.6, "floor": 0.6},
}


def box(a, r):
    return cv2.blur(a, (r, r), borderType=cv2.BORDER_REFLECT)


def kuwahara(img, r):
    """The brush: every pixel takes the mean of the calmest of eight overlapping windows round it (edges stay, texture goes)."""
    k = r + 1
    lum = img @ np.array([0.3, 0.59, 0.11], np.float32)
    mean = box(img, k)
    ml = box(lum, k)
    var = np.maximum(box(lum * lum, k) - ml * ml, 0.0)
    h, w = lum.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    acc = np.zeros_like(img)
    tot = np.zeros((h, w, 1), np.float32)
    d = r * 0.5
    for i in range(8):
        a = i * np.pi / 4
        mx, my = xx + np.float32(np.cos(a) * d * 1.3), yy + np.float32(np.sin(a) * d * 1.3)
        m = cv2.remap(mean, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
        v = cv2.remap(var, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
        wt = (1.0 / (1e-5 + v)) ** 3
        wt = wt[..., None].astype(np.float32)
        acc += m * wt
        tot += wt
    return acc / tot


def noise(scale, seed, octaves=4):
    r = np.random.default_rng(seed)
    out = np.zeros((H, W), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        s = max(2.0, scale / 2 ** o)
        small = r.random((int(H / s) + 3, int(W / s * 0.6) + 3)).astype(np.float32)  # (wider than tall: it drifts)
        out += cv2.resize(small, (W, H), interpolation=cv2.INTER_CUBIC) * amp
        total += amp
        amp *= 0.55
    return np.clip(out / total, 0, 1)


def load(path, look):
    img = cv2.imread(path, cv2.IMREAD_COLOR)
    assert img is not None, path
    img = img[..., ::-1]
    h, w = img.shape[:2]
    if look["crop"]:
        x0, y0, x1 = look["crop"]
        cw = (x1 - x0) * w
        ch = cw * 9 / 16
        img = img[int(y0 * h):int(y0 * h + ch), int(x0 * w):int(x1 * w)]
        assert img.shape[0] >= int(ch) - 1, "%s: the crop runs off the bottom" % path
    img = cv2.resize(img, (W, H), interpolation=cv2.INTER_AREA if img.shape[1] >= W else cv2.INTER_CUBIC)
    if look["flip"]:
        img = img[:, ::-1]
    return img.astype(np.float32) / 255.0


def paint(name, shots, out):
    look = dict(DEFAULTS, **LOOKS[name])
    a = load(os.path.join(shots, look["shot"] + ".png"), look)
    seed = sum(map(ord, name))
    # the brush: broad, then finer strokes on top, a little of the sharp picture back for the machine's edges
    broad = kuwahara(kuwahara(a, look["brush"] + 3), look["brush"])
    fine = kuwahara(a, max(2, look["brush"] - 2))
    edge = cv2.GaussianBlur(np.abs(a - cv2.GaussianBlur(a, (0, 0), 3)).max(-1), (0, 0), 2)
    k = np.clip(edge * 9.0, 0, 1)[..., None]
    p = broad * (1 - k) + fine * k
    p = p * (1 - look["detail"]) + a * look["detail"]
    sharp = p + (p - cv2.GaussianBlur(p, (0, 0), 1.4)) * 0.9
    l0 = sharp @ np.array([0.3, 0.59, 0.11], np.float32)
    local = l0 - cv2.GaussianBlur(l0, (0, 0), 28)
    sharp = sharp + (local * look["clarity"])[..., None] * (1 - np.abs(2 * np.clip(l0, 0, 1) - 1) ** 2)[..., None]
    if look["grit"]:
        soot = noise(90, seed + 5, 6)
        scr = np.random.default_rng(seed + 6).normal(0, 1, (H, W)).astype(np.float32)
        scr = cv2.GaussianBlur(scr, (0, 0), sigmaX=0.7, sigmaY=5.0) + cv2.GaussianBlur(scr, (0, 0), sigmaX=6.0, sigmaY=0.7) * 0.7
        tooth = np.clip(1 - np.abs(soot - 0.5) * 5, 0, 1) * 0.10 + np.clip(scr * 1.6, -1, 1) * 0.05
        sharp = sharp * (1 - look["grit"] * tooth[..., None])
    # the grade
    c = np.clip(sharp * look["gain"], 0, 1) ** (1.0 / look["gamma"])
    lum = (c @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    c = np.clip(lum + (c - lum) * look["sat"], 0, 1)
    s_curve = c * c * (3 - 2 * c)
    c = c * (1 - look["contrast"]) + s_curve * look["contrast"]
    lum = np.clip((c @ np.array([0.3, 0.59, 0.11], np.float32))[..., None], 0, 1)
    tone = np.array(look["shadow"], np.float32) * (1 - lum) + np.array(look["light"], np.float32) * lum
    soft = np.where(tone < 0.5, 2 * c * tone + c * c * (1 - 2 * tone), np.sqrt(np.maximum(c, 0)) * (2 * tone - 1) + 2 * c * (1 - tone))
    c = c * (1 - look["tint"]) + (soft * 0.55 + tone * lum * 0.45 + np.array(look["shadow"], np.float32) * (1 - lum) * 0.5) * look["tint"]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    if look["smoke"]:  # (over the sky, thinner in front of anything dark: the machines stay clear)
        sm = np.clip((noise(520, seed + 9, 6) - 0.42) * 3.2, 0, 1) * np.clip(1 - np.abs(yy / H - look["smoke_at"]) / 0.42, 0, 1)
        sky = np.clip((cv2.GaussianBlur(lum[..., 0], (0, 0), 9) - 0.16) / 0.25, 0, 1)
        sm = (sm * sky * look["smoke"])[..., None]
        c = c * (1 - sm) + np.array(look["smoke_c"], np.float32) * sm
    # haze lying over the far ground, in drifts
    amount, at, colour = look["haze"]
    if amount > 0:
        band = np.exp(-(((yy / H) - at) / 0.13) ** 2) * (0.45 + 0.9 * noise(420, seed))
        band = np.clip(band * amount, 0, 1)[..., None]
        c = c * (1 - band) + np.array(colour, np.float32) * band
    if look["sun"]:
        sx, sy, reach, k, sc = look["sun"]
        r2 = ((xx / W - sx) * 16 / 9) ** 2 + (yy / H - sy) ** 2
        g = np.exp(-np.sqrt(r2) / reach) * k * 0.6 + np.exp(-r2 / (reach * 0.22) ** 2) * k * 0.5
        c = 1 - (1 - np.clip(c, 0, 1)) * (1 - np.clip(g[..., None] * np.array(sc, np.float32), 0, 1))
    # glow: the bright parts bleeding into the air
    hot = np.clip(c - look["glow_at"], 0, 1)
    bloom = cv2.GaussianBlur(hot, (0, 0), 14) * 0.9 + cv2.GaussianBlur(hot, (0, 0), 60) * 1.4
    c = 1 - (1 - np.clip(c, 0, 1)) * (1 - np.clip(bloom * look["glow"] * 1.6, 0, 1))
    # embers / motes, the near ones soft and bigger
    if look["embers"]:
        r = np.random.default_rng(seed + 1)
        layer = np.zeros((H, W), np.float32)
        for i in range(int(look["embers"])):
            x, y = int(r.random() * W), int((0.15 + 0.85 * r.random() ** 0.7) * H)
            size = float(r.choice([0.8, 1.1, 1.5, 2.2, 4.0], p=[0.4, 0.3, 0.17, 0.1, 0.03]))
            ang, ln = -0.5 + r.random() * 0.5, size * (1.5 + 3 * r.random())
            spot = np.zeros((41, 41), np.float32)
            cv2.line(spot, (int(20 - np.cos(ang) * ln), int(20 - np.sin(ang) * ln)), (int(20 + np.cos(ang) * ln), int(20 + np.sin(ang) * ln)), 1.0, max(1, int(size)), cv2.LINE_AA)
            spot = cv2.GaussianBlur(spot, (0, 0), 0.6 + size * 0.35)
            spot *= (0.35 + 0.65 * r.random()) * (0.5 if size > 3 else 1.0) / max(spot.max(), 1e-4)
            y0, y1, x0, x1 = max(0, y - 20), min(H, y + 21), max(0, x - 20), min(W, x + 21)
            layer[y0:y1, x0:x1] = np.maximum(layer[y0:y1, x0:x1], spot[y0 - y + 20:y1 - y + 20, x0 - x + 20:x1 - x + 20])
        halo = layer + cv2.GaussianBlur(layer, (0, 0), 6) * 0.9
        c = 1 - (1 - np.clip(c, 0, 1)) * (1 - np.clip(halo[..., None] * np.array(look["ember"], np.float32), 0, 1))
    # the bottom darkens (the text's side), the corners fall off, and a canvas's grain over it all
    c = c * (1 - look["floor"] * np.clip((yy / H - 0.62) / 0.38, 0, 1) ** 1.3)[..., None]
    d = np.sqrt(((xx / W - 0.54) * 1.12) ** 2 + ((yy / H - 0.47) * 1.0) ** 2)
    c = c * (1 - look["vignette"] * np.clip((d - 0.30) / 0.45, 0, 1) ** 1.6)[..., None]
    r = np.random.default_rng(seed + 2)
    g = cv2.GaussianBlur(r.normal(0, 1, (H, W)).astype(np.float32), (0, 0), 0.8) * 1.6
    weave = (noise(7, seed + 3, 2) - 0.5) * 0.035
    c = np.clip(c * (1 + weave[..., None]) + g[..., None] * look["grain"], 0, 1)
    path = os.path.join(out, name + ".jpg")
    cv2.imwrite(path, (c[..., ::-1] * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 90])
    print("%s  %d KB" % (path, os.path.getsize(path) // 1024))


if __name__ == "__main__":
    shots, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for n in sys.argv[3:] or LOOKS:
        paint(n, shots, out)
