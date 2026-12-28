"""Title screen / YouTube banner / vertical title card from REAL game pictures, no AI art (the Developer 2026-12-09:
"use an actual picture of the F4 rather than an AI one, just apply some filters etc to make it match").

Pieces (all in deliverables/youtube/shared/title_real/art):
  render_f4_alpha.png  the in-engine F-4J (tools/thumb_f15.tscn --style=f4 --scheme="IMPERIAL WHITE" --name=f4 --turn=35
                       --pose=rest --cam=-14,1.0,-50,0,11.5,0)
  cut_horde.png        the in-engine BETA horde (tools/thumb_horde.tscn, 2560x1440)
  the sky: the SEAWALL preview clip at 22 s (sun rays over the mountains), cropped clear of the HUD
Filters: a burning-sunset grade like the old key art, the horde as dark silhouettes in haze, smoke, embers, a painterly
soften, grain and a vignette. Only text: the title, in the title-screen serif (DIE in red).
Outputs: title_screen_1920x1080.png, yt_banner_2560x1440.png, title_vertical_1080x1920.png (+ _notext versions).
"""
import os, subprocess
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
h = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(h[:h.index("START, END, DEATH")])  # P, font, WHITE / RED, SERIF
src = open(os.path.join(HERE, "thumbs_both_template.py"), encoding="utf-8").read()
exec(src[src.index("def serif_line"):src.index("def place")])
D = os.path.join(P, "deliverables", "youtube", "shared", "title_real")
ART = os.path.join(D, "art")
TMP = os.path.join(D, "art", "_sky22.png")
if not os.path.exists(TMP):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "22", "-i", os.path.join(P, "video-inbox", "Seawall Defence preview.mp4"),
                    "-frames:v", "1", TMP], check=True)
SKY = Image.open(TMP).convert("RGB").crop((1500, 140, 2300, 390))  # rays + mountains, clear of the HUD
mech = Image.open(os.path.join(ART, "render_f4_alpha.png")).convert("RGBA")
mech = mech.crop(mech.getbbox())
horde = Image.open(os.path.join(ART, "cut_horde.png")).convert("RGBA")
horde = horde.crop((0, 150, horde.width, horde.height))  # (the FPS readout at the top)
horde = horde.crop(horde.getbbox())
rng = np.random.default_rng(7)


def arr(im):
    return np.asarray(im).astype(np.float32) / 255.0


def to_im(a, mode="RGB"):
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), mode)


def sunset_grade(rgb, sun_xy, W, H, strength=1.0):
    """Luminance mapped onto a dark-violet -> ember -> gold ramp, glow round the sun."""
    lum = rgb @ np.array([0.3, 0.55, 0.15], np.float32)
    lum = np.clip((lum - 0.25) / 0.65, 0, 1) ** 1.25
    stops = np.array([[0.05, 0.05, 0.09], [0.22, 0.08, 0.10], [0.62, 0.18, 0.07], [0.95, 0.45, 0.14], [1.0, 0.82, 0.55]], np.float32)
    x = lum * (len(stops) - 1)
    i = np.clip(x.astype(int), 0, len(stops) - 2)
    f = (x - i)[..., None]
    out = stops[i] * (1 - f) + stops[i + 1] * f
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    g = np.exp(-(((xx - sun_xy[0]) / (W * 0.33)) ** 2 + ((yy - sun_xy[1]) / (H * 0.22)) ** 2))[..., None]
    out = out + g * np.array([0.75, 0.32, 0.08], np.float32) * strength + np.exp(-(((xx - sun_xy[0]) / (W * 0.05)) ** 2 + ((yy - sun_xy[1]) / (H * 0.035)) ** 2))[..., None] * np.array([1.0, 0.85, 0.5], np.float32)
    return out


def noise_clouds(W, H, scale, seed):
    r = np.random.default_rng(seed)
    acc = np.zeros((H, W), np.float32)
    for k, s in enumerate((scale, scale / 2, scale / 4)):
        small = r.random((max(2, int(H / s)), max(2, int(W / s)))).astype(np.float32)
        acc += np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 255 / (k + 1)
    acc /= 1.83
    return np.clip((acc - 0.35) * 2.2, 0, 1)


def build(W, H, horizon, mech_h, mech_cx, mech_foot, sun_x, title=None, horde_k=1.0):
    # sky: the clip's rays and mountains, stretched over the top, graded to a burning sunset
    sky = SKY.resize((W, int(W * SKY.height / SKY.width)), Image.BICUBIC)
    top = Image.new("RGB", (W, H), sky.getpixel((W // 2, 2)))
    sy = horizon - sky.height + int(sky.height * 0.12)
    top.paste(sky, (0, sy))
    if sy > 0:  # fade the plain top into the picture
        m = Image.linear_gradient("L").resize((W, 220))
        band = top.crop((0, sy, W, sy + 220))
        flat = Image.new("RGB", (W, 220), sky.getpixel((W // 2, 2)))
        top.paste(Image.composite(band, flat, m), (0, sy))
    a = sunset_grade(arr(top), (sun_x, horizon - H * 0.02), W, H)
    up = np.clip(np.mgrid[0:H, 0:W][0].astype(np.float32) / horizon, 0, 1)[..., None]
    a = a * (0.28 + 0.72 * up ** 1.8)  # the sky darkens to smoke-black overhead
    # the ground: dark scorched plain under the horizon, lit along the horizon line
    yy = np.mgrid[0:H, 0:W][0].astype(np.float32)
    below = np.clip((yy - horizon) / (H * 0.06), 0, 1)[..., None]
    ground = np.array([0.07, 0.05, 0.06], np.float32) + np.exp(-((yy - horizon) / (H * 0.05)) ** 2)[..., None] * np.array([0.35, 0.12, 0.04], np.float32)
    a = a * (1 - below) + ground * below
    # smoke columns / drifting smoke over the sky
    sm = noise_clouds(W, H, 160, 3)[..., None] * np.clip(1 - np.abs(yy - horizon * 0.7) / (H * 0.5), 0, 1)[..., None]
    a = a * (1 - 0.45 * sm) + np.array([0.06, 0.04, 0.05], np.float32) * 0.45 * sm
    img = to_im(a).convert("RGBA")
    # the horde: two depths, dark silhouettes with a warm haze, the far one smaller and lighter
    for k, (sc, dark, haze, yoff) in enumerate(((0.16, 0.25, 0.40, 0.0), (0.27, 0.12, 0.08, 0.07))):
        hw = int(W * sc * 2.2 * horde_k)
        hh = int(horde.height * hw / horde.width)
        hd = horde.resize((hw, hh), Image.LANCZOS)
        ha = arr(hd)
        lum = ha[..., :3] @ np.array([0.3, 0.55, 0.15], np.float32)
        col = np.array([0.05, 0.03, 0.04], np.float32) * (1 - haze) + np.array([0.50, 0.18, 0.08], np.float32) * haze
        rgb = col + lum[..., None] * dark * np.array([0.9, 0.45, 0.3], np.float32)
        al = ha[..., 3]
        rim = np.clip(al - np.roll(al, max(2, hh // 150), axis=0), 0, 1)  # the sky's light along their backs
        rgb = rgb + rim[..., None] * np.array([0.95, 0.42, 0.12], np.float32) * (0.8 if k == 0 else 0.55)
        hd = to_im(np.concatenate([rgb, ha[..., 3:4]], -1), "RGBA")
        for x0 in range(-hw // 3 + k * hw // 5, W, int(hw * 0.8)):
            img.alpha_composite(hd, (x0, int(horizon - hh * (0.55 if k == 0 else 0.3) + H * yoff)))
    # ground haze over the horde's feet
    hz = np.exp(-((yy - horizon - H * 0.01) / (H * 0.04)) ** 2)[..., None] * 0.35
    hzl = np.concatenate([np.broadcast_to(np.array([0.45, 0.17, 0.07], np.float32), hz.shape[:2] + (3,)), hz], -1)
    img.alpha_composite(to_im(hzl, "RGBA"))
    # the F-4: graded into the light (sunset key from the sun's side, cool shadows), an ember rim on its sun-side edges
    mh = int(mech_h)
    mw = int(mech.width * mh / mech.height)
    m = mech.resize((mw, mh), Image.LANCZOS)
    ma = arr(m)
    lum = ma[..., :3] @ np.array([0.3, 0.55, 0.15], np.float32)
    shade = np.array([0.10, 0.09, 0.14], np.float32)
    light = np.array([1.0, 0.66, 0.45], np.float32)
    lum = np.clip((lum - 0.12) / 0.8, 0, 1) ** 1.4
    rgb = shade * (1 - lum[..., None]) + (ma[..., :3] * 0.55 + 0.45 * lum[..., None]) * light * lum[..., None] * 1.2
    alpha = ma[..., 3]
    side = 1 if sun_x > mech_cx else -1
    shifted = np.roll(alpha, -side * max(3, mw // 90), axis=1)
    rim = np.clip(alpha - shifted, 0, 1)
    rim = np.asarray(Image.fromarray((rim * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2))).astype(np.float32) / 255
    rgb = rgb + rim[..., None] * np.array([1.0, 0.55, 0.2], np.float32) * 0.9
    low = np.clip((np.arange(mh, dtype=np.float32)[:, None] / mh - 0.75) / 0.25, 0, 1)  # its feet into the dark and the haze
    rgb = rgb * (1 - 0.5 * low[..., None])
    mi = to_im(np.concatenate([rgb, alpha[..., None]], -1), "RGBA")
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse((mech_cx - mw * 0.55, mech_foot - mh * 0.03, mech_cx + mw * 0.55, mech_foot + mh * 0.03), fill=(0, 0, 0, 200))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(max(4, mh // 60))))
    img.alpha_composite(mi, (int(mech_cx - mw / 2), int(mech_foot - mh)))
    # foreground smoke along the bottom and embers drifting up
    fs = noise_clouds(W, H, 120, 11) * np.clip((yy - H * 0.72) / (H * 0.28), 0, 1)
    fl = np.concatenate([np.broadcast_to(np.array([0.08, 0.05, 0.06], np.float32), (H, W, 3)), (fs * 0.75)[..., None]], -1)
    img.alpha_composite(to_im(fl, "RGBA"))
    em = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(em)
    for _ in range(int(W * H / 9000)):
        x, y = rng.random() * W, H * (0.35 + 0.65 * rng.random() ** 0.6)
        r = 0.8 + rng.random() * 2.2 * W / 1920
        c = (255, int(120 + 100 * rng.random()), 40, int(120 + 135 * rng.random()))
        d.ellipse((x - r, y - r, x + r, y + r), fill=c)
    img.alpha_composite(em.filter(ImageFilter.GaussianBlur(1.5)))
    img.alpha_composite(em)
    # unify: a light painterly soften, grain, vignette
    rgb = img.convert("RGB").filter(ImageFilter.ModeFilter(3)).filter(ImageFilter.SMOOTH)
    a = arr(rgb)
    a = a + (rng.random(a.shape[:2], np.float32)[..., None] - 0.5) * 0.035
    yy2, xx2 = np.mgrid[0:H, 0:W].astype(np.float32)
    v = 1 - 0.55 * np.clip(((xx2 - W / 2) / (W * 0.62)) ** 2 + ((yy2 - H / 2) / (H * 0.7)) ** 2, 0, 1)
    out = to_im(a * v[..., None]).convert("RGBA")
    clean = out.copy()
    if title:
        cy, size = title[:2]
        serif_line(out, title[2] if len(title) > 2 else W / 2, cy, size)
    return out.convert("RGB"), clean.convert("RGB")


jobs = {
    # the game's menu art (assets/ui/title_bg.png, 1672x941, title painted in): the title kept left of the menu column on the right
    "title_bg_game_1672x941": dict(W=1672, H=941, horizon=560, mech_h=660, mech_cx=330, mech_foot=905, sun_x=1080, title=(200, 76, 720)),
    # the title screen (the game's menu art is 1672x941; this is 16:9 at 1080p): the F-4 left, the sun right of centre
    "title_screen_1920x1080": dict(W=1920, H=1080, horizon=640, mech_h=760, mech_cx=400, mech_foot=1040, sun_x=1240, title=(200, 100)),
    # YouTube banner: 2560x1440, everything that matters in the middle 1546x423 (y 508-931) safe area
    "yt_banner_2560x1440": dict(W=2560, H=1440, horizon=860, mech_h=860, mech_cx=320, mech_foot=1460, sun_x=1700, title=(690, 118), horde_k=0.85),
    # the vertical title card (Shorts end card): title at the top, the F-4 big below
    "title_vertical_1080x1920": dict(W=1080, H=1920, horizon=1150, mech_h=1000, mech_cx=520, mech_foot=1800, sun_x=760, title=(520, 84), horde_k=1.6),
}
for name, kw in jobs.items():
    t, c = build(**kw)
    t.save(os.path.join(D, name + ".png"), optimize=True)
    c.save(os.path.join(D, name + "_notext.png"), optimize=True)
    print("saved", name)
