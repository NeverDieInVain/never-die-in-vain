"""The old key art (the menu's title_bg, now in archive/mothballed/2026-12-09/assets/ui/) with its AI robot swapped for the
real in-engine F-4J (the Developer 2026-12-09: "the old title screen, but replace that robot with this robot"; "dont blur
it quite so much"). The AI robot is masked by hand (a polygon), painted out (OpenCV inpaint), the F-4 render
(deliverables/youtube/shared/title_real/art/render_f4_alpha.png) graded into the picture's light and put in its place,
the pilots in front restored from the original. No blur filter on the result.
Usage: python tools/youtube/title_swap_f4.py [h|v]   -> deliverables/youtube/shared/title_real/title_swap_<h|v>.png
"""
import os, sys
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFilter

P = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
D = os.path.join(P, "deliverables", "youtube", "shared", "title_real")
F4 = Image.open(os.path.join(D, "art", "render_f4_alpha.png")).convert("RGBA")
F4 = F4.crop(F4.getbbox())

JOBS = {
    "h": dict(src=os.path.join(P, "archive", "mothballed", "2026-12-09", "assets", "ui", "title_bg.png"),
              # the AI robot's outline (arms, pods, legs), clockwise from the left arm
              robot=[(188, 330), (195, 200), (225, 138), (300, 148), (352, 168), (362, 145), (385, 160), (440, 185),
                     (452, 235), (520, 232), (568, 258), (574, 300), (558, 345), (545, 365), (548, 460), (538, 535),
                     (500, 545), (492, 520), (488, 560), (507, 600), (512, 700), (520, 760), (522, 825), (470, 848),
                     (440, 805), (428, 700), (418, 600), (392, 485), (362, 560), (332, 645), (312, 760), (292, 835),
                     (258, 855), (198, 845), (192, 790), (218, 720), (238, 640), (252, 560), (258, 480), (242, 425),
                     (240, 470), (228, 530), (198, 528), (192, 470)],
              # the pilots in front (silver hair and right), kept from the original
              front=[(560, 612), (600, 598), (1672, 598), (1672, 941), (528, 941), (518, 800), (521, 700), (535, 650)],
              height=730, cx=372, foot=858, sun=+1, tex_dx=(-300, -240, 440, 520),
              title_box=(480, 170, 640, 250)),
}


def grade(m, sun):
    """The F-4 into the picture's light: cool grey-violet shade, warm sunset light from the right, an ember rim on the
    sun side, its feet darkened into the smoke. Colours kept (white, red), no blur."""
    a = np.asarray(m).astype(np.float32) / 255
    rgb, al = a[..., :3], a[..., 3]
    lum = rgb @ np.array([0.3, 0.55, 0.15], np.float32)
    rgb = rgb * 0.8 + lum[..., None] * 0.2  # a little less saturated, like the painting
    rgb = rgb * 0.8  # down to the painting's exposure (its robot is a mid grey in this light)
    rgb = rgb * np.array([0.93, 0.86, 0.86], np.float32) + (1 - lum[..., None]) * np.array([0.02, 0.0, 0.05], np.float32)
    h, w = al.shape
    xs = (np.arange(w, dtype=np.float32) / w)[None, :, None]
    if sun < 0:
        xs = 1 - xs
    rgb = rgb * (0.86 + 0.22 * xs * np.array([1.0, 0.8, 0.65], np.float32))  # warmer and brighter toward the sun
    sh = max(2, w // 120)
    rim = np.clip(al - np.roll(al, -sun * sh, axis=1), 0, 1)
    rgb = rgb + rim[..., None] * np.array([1.0, 0.5, 0.22], np.float32) * 0.7
    low = np.clip((np.arange(h, dtype=np.float32)[:, None] / h - 0.72) / 0.28, 0, 1)
    rgb = rgb * (1 - 0.55 * low[..., None]) + low[..., None] * 0.55 * np.array([0.10, 0.07, 0.08], np.float32)
    rng = np.random.default_rng(3)
    rgb = rgb + (rng.random(rgb.shape[:2], np.float32)[..., None] - 0.5) * 0.03
    return Image.fromarray((np.clip(np.concatenate([rgb, al[..., None]], -1), 0, 1) * 255).astype(np.uint8), "RGBA")


def run(k):
    j = JOBS[k]
    src = Image.open(j["src"]).convert("RGB")
    W, H = src.size
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon(j["robot"], fill=255)
    mask = mask.filter(ImageFilter.MaxFilter(13))
    front = Image.new("L", (W, H), 0)
    ImageDraw.Draw(front).polygon(j["front"], fill=255)
    m = np.asarray(mask).copy()
    m[np.asarray(front) > 0] = 0  # never paint over the pilots
    bgr = cv2.cvtColor(np.asarray(src), cv2.COLOR_RGB2BGR)
    filled = cv2.cvtColor(cv2.inpaint(bgr, m, 9, cv2.INPAINT_TELEA), cv2.COLOR_BGR2RGB).astype(np.float32)
    # the hole filled with the picture's own texture from beside it (rubble, smoke, the burning treeline), not a smear
    sa = np.asarray(src).astype(np.float32)
    tex = filled.copy()
    ys, xs = np.nonzero(m)
    done = np.zeros(len(ys), bool)
    for dx in j["tex_dx"]:
        sx = xs + dx
        ok = (~done) & (sx >= 0) & (sx < W)
        ok[ok] &= m[ys[ok], sx[ok]] == 0
        tex[ys[ok], xs[ok]] = sa[ys[ok], sx[ok]]
        done |= ok
    edge = np.asarray(Image.fromarray(m).filter(ImageFilter.MinFilter(15)).filter(ImageFilter.GaussianBlur(5))).astype(np.float32)[..., None] / 255
    filled = tex * edge + filled * (1 - edge)
    out = Image.fromarray(np.clip(filled, 0, 255).astype(np.uint8)).convert("RGBA")
    mh = j["height"]
    mw = int(F4.width * mh / F4.height)
    f4 = grade(F4.resize((mw, mh), Image.LANCZOS), j["sun"])
    out.alpha_composite(f4, (int(j["cx"] - mw / 2), int(j["foot"] - mh)))
    out.paste(src, (0, 0), front.filter(ImageFilter.GaussianBlur(1.5)))
    # the title stays in front: its letters (and a soft shadow) put back from the original where the F-4 reaches them
    tb = j.get("title_box")
    if tb:
        reg = np.asarray(src.crop(tb)).astype(np.float32) / 255
        txt = ((reg.max(-1) > 0.62) & ((reg.max(-1) - reg.min(-1)) < 0.25)).astype(np.uint8) * 255
        tm = Image.fromarray(txt).filter(ImageFilter.MaxFilter(3))
        shadow = Image.new("RGBA", tm.size, (0, 0, 0, 0))
        shadow.putalpha(tm.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(4)).point(lambda v: int(v * 0.8)))
        out.alpha_composite(shadow, tb[:2])
        out.paste(src.crop(tb), tb[:2], tm.filter(ImageFilter.GaussianBlur(0.6)))
    name = os.path.join(D, "title_swap_%s.png" % k)
    out.convert("RGB").save(name, optimize=True)
    Image.fromarray(m).save(os.path.join(D, "art", "_mask_%s.png" % k))
    print("saved", name, "F-4", mw, "x", mh)


for k in (sys.argv[1:] or list(JOBS)):
    run(k)
