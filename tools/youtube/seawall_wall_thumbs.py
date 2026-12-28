"""THE SEAWALL Shorts (2026-12-10), the two thumbnails' art: in-engine renders (tools/thumb_seawall_climb.tscn, the red F-15
in RED ACE on the wall; Tank-classes climbing it for the mission-start Short, the wall clear for the wall Short), the clip's own
overcast sky put in behind, then slight filters to sit them in the clips' rainy light (darker, cooler, a little contrast, faint
rain, grain, vignette). No AI art. Text goes on afterwards (TEXT below, empty until the Developer has tidied it).
    python tools/youtube/seawall_wall_thumbs.py [--plain]
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))
P = os.path.dirname(os.path.dirname(HERE))
SH = os.path.join(P, "deliverables", "youtube", "shorts")
SKY = os.path.join(SH, "seawall_wall_watch", "art", "clip_sky_2s.png")  # the wall clip at 2 s (2560x1440)

SHOTS = [
    ("seawall_mission_start", "render_climb"),
    ("seawall_wall_watch", "render_watch"),
]


def sky_plate():
    fr = Image.open(SKY).convert("RGB")
    # a clean patch: right of the HUD's green line and the reticle, left of the radar, under the top readouts
    s = fr.crop((1600, 130, 2300, 520)).resize((1080, 602), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.6))
    a = np.asarray(s).astype(np.float32)
    top = a[:8].reshape(-1, 3).mean(0)
    out = np.zeros((1920, 1080, 3), np.float32)
    out[:] = top * 1.0
    h0 = 250  # (the patch's bottom, its mountains, just under the wall top's line ~y 800-850: clouds and rays behind the machine)
    out[h0:h0 + 602] = a
    out[h0 + 602:] = a[-1:].mean(1, keepdims=True)
    for y in range(h0, h0 + 220):  # feather the plain top into the patch (no seam)
        k = (y - h0) / 220.0
        out[y] = out[y] * k + top * (1 - k)
    return out


def grade(rgb, mech):
    a = rgb / 255.0
    lum = (a * [0.299, 0.587, 0.114]).sum(2, keepdims=True)
    a = a * 0.82 + lum * 0.18  # a touch desaturated
    a = a * (1 - 0.12 * mech[..., None])  # (the paint a little darker, as in the rain)
    a = np.clip((a - 0.5) * 1.1 + 0.5 - 0.04, 0, 1)  # contrast, a little darker
    a = a * [0.96, 0.99, 1.04]  # cool
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    v = 1 - 0.35 * (((xx - w / 2) / (w * 0.75)) ** 2 + ((yy - h / 2) / (h * 0.7)) ** 2)
    a = a * np.clip(v, 0.55, 1)[..., None]
    rng = np.random.default_rng(7)
    a = a + rng.normal(0, 0.012, a.shape)
    return np.clip(a * 255, 0, 255)


def rain(img):
    r = Image.new("L", img.size, 0)
    rng = np.random.default_rng(3)
    d = np.asarray(r).copy()
    for _ in range(700):
        x, y = rng.integers(0, img.size[0]), rng.integers(0, img.size[1])
        ln = rng.integers(30, 70)
        for t in range(ln):
            xi, yi = x - t // 5, y + t
            if 0 <= xi < img.size[0] and 0 <= yi < img.size[1]:
                d[yi, xi] = 255
    m = Image.fromarray(d).filter(ImageFilter.GaussianBlur(0.8))
    w = Image.new("RGB", img.size, (215, 222, 230))
    return Image.composite(w, img, m.point(lambda v: int(v * 0.16)))


for d, name in SHOTS:
    art = os.path.join(SH, d, "art")
    base = np.asarray(Image.open(os.path.join(art, name + ".png")).convert("RGB")).astype(np.float32)
    cut = np.asarray(Image.open(os.path.join(art, name + "_alpha.png")).convert("RGBA")).astype(np.float32)
    mech = cut[..., 3] / 255.0
    # the render's procedural sky: bluish and not the machine/BETA (the concrete is grey)
    skym = ((base[..., 2] - base[..., 0]) > 22) & (mech < 0.5)
    skym = np.asarray(Image.fromarray((skym * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))) / 255.0
    sk = sky_plate()
    comp = base * (1 - skym[..., None]) + sk * skym[..., None]
    g = Image.fromarray(grade(comp, mech).astype(np.uint8))
    g = rain(g)
    g.save(os.path.join(art, name + "_graded.png"))
    print("saved", os.path.join(art, name + "_graded.png"))
