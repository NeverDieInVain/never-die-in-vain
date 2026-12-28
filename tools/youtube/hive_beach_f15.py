"""HIVE BEACH in the F-15, full length and a Short (the Developer 2026-12-10: "do a video, skip the ending as i crash into invisible
rock", "full length and a short", "me on carrier deck with other TSFs as thumbnail"). Cut at 463.5 s, before the crash (466.7).
No text but the title and the credits; no AI art (both end on a black card). Thumbnails: tools/thumb_carrier.tscn's renders with the
clip's own sky behind and light filters.
    python tools/youtube/hive_beach_f15.py thumbs|full|short|twitter ...
"""
import os, sys, subprocess, tempfile
import numpy as np
from PIL import Image, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])  # font / shadowed helpers, colours, P
t2 = open(os.path.join(HERE, "thumbs_both_template.py"), encoding="utf-8").read()
exec(t2[t2.index("def serif_line"):t2.index("def place")])
TMP = os.path.join(tempfile.gettempdir(), "hive_beach_f15")
os.makedirs(TMP, exist_ok=True)
CLIP = os.path.join(P, "video-inbox", "Hive Beach as F15.mp4")
YT = os.path.join(P, "deliverables", "youtube")
V_DIR, S_DIR = os.path.join(YT, "videos", "hive_beach_f15"), os.path.join(YT, "shorts", "hive_beach_f15")
for d in (V_DIR, S_DIR):
    os.makedirs(os.path.join(d, "art"), exist_ok=True)
CREDITS = ["TSF models by EXcaliburK117  ·  sketchfab.com/EXcalibur117", "additional models by Giovanni Rossi"]
XF, CARD = 0.6, 5.0
CUT = 463.5
JOBS = {  # name: (size, segments (source s, crop x of the 810-wide 9:16 window), file)
    "full": ((1920, 1080), [(0.0, CUT, None)], os.path.join(V_DIR, "hive_beach_f15_full.mp4")),
    "short": ((1080, 1920), [
        (75.0, 80.0, 850),     # the flight launching off the deck
        (83.0, 90.0, 615),     # over the sea
        (110.0, 123.0, 615),   # onto the beach
        (204.0, 214.0, 660),   # under the Fort-class
        (280.0, 292.0, 615),   # the Destroyer charges
        (313.0, 325.0, 615),   # the fight
        (454.0, 462.0, 615),   # past the Fort-class's legs flat out
    ], os.path.join(S_DIR, "hive_beach_f15_short.mp4")),
}

# the Twitter/X copy of the Short (the Developer 2026-12-11): the same cuts in the full 16:9 frame
TW_DIR = os.path.join(P, "deliverables", "twitter", "hive_beach_f15")
os.makedirs(TW_DIR, exist_ok=True)
JOBS["twitter"] = ((1920, 1080), [(a, b, None) for a, b, _ in JOBS["short"][1]], os.path.join(TW_DIR, "hive_beach_f15_twitter.mp4"))


def build(key):
    (w, h), segs, out = JOBS[key]
    n = len(segs)
    L = sum(b - a for a, b, _ in segs) - XF * (n - 1)
    total = L + CARD
    card = Image.new("RGBA", (w, h), (0, 0, 0, 255))
    serif_line(card, w / 2, h * 0.43, 110 if w > h else 86)
    for k, ln in enumerate(CREDITS):
        shadowed(card, (w / 2, h * 0.43 + 170 + k * 50), ln, font(30, 550, 85), GREY, blur=5, spread=3)
    cp = os.path.join(TMP, key + "_card.png")
    card.save(cp)
    cmd = ["ffmpeg", "-y", "-v", "error"]
    for a, b, _ in segs:
        cmd += ["-ss", "%.3f" % a, "-t", "%.3f" % (b - a), "-i", CLIP]
    cmd += ["-loop", "1", "-t", "%.3f" % (CARD + 3), "-i", cp, "-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3")]
    fc = ""
    for i, (a, b, cx) in enumerate(segs):
        crop = "" if cx is None else f"crop=810:1440:{cx}:0,"
        fc += f"[{i}:v]{crop}scale={w}:{h}:flags=lanczos,fps=60000/1001,setpts=PTS-STARTPTS,format=yuv420p[v{i}];[{i}:a]asetpts=PTS-STARTPTS[a{i}];"
    off, pv, pa = 0.0, "v0", "a0"
    for i in range(1, n):
        off += segs[i - 1][1] - segs[i - 1][0] - XF
        fc += f"[{pv}][v{i}]xfade=transition=fade:duration={XF}:offset={off:.3f}[x{i}];[{pa}][a{i}]acrossfade=d={XF}:c1=tri:c2=tri[y{i}];"
        pv, pa = f"x{i}", f"y{i}"
    riff = L - 0.4
    fc += (f"[{pv}]fade=t=out:st={L - 1.6:.3f}:d=1.5,tpad=stop_mode=clone:stop_duration={CARD + 1}[v];"
           f"[{n}:v]fps=60000/1001,format=rgba,fade=t=in:st=0.2:d=1.2:alpha=1,setpts=PTS+{L - 0.4:.3f}/TB[c];"
           "[v][c]overlay=0:0:eof_action=pass,format=yuv420p[out];"
           f"[{pa}]afade=t=out:st={L - 2.0:.3f}:d=2.4,apad[ga];"
           f"[{n + 1}:a]atrim=0:{total - riff + 0.5:.3f},volume=-18dB,afade=t=in:d=0.25,afade=t=out:st={total - riff - 1.6:.3f}:d=1.6,adelay={int(riff * 1000)}:all=1[mu];"
           "[ga][mu]amix=inputs=2:duration=first:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[a]")
    cmd += ["-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264",
            "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
    subprocess.run(cmd, check=True)
    print("%s: %.1f s -> %s" % (key, total, out))


def thumbs():
    fr = os.path.join(TMP, "sky.png")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "62", "-i", CLIP, "-frames:v", "1", fr], check=True)
    plate = Image.open(fr).convert("RGB").crop((250, 216, 1200, 724))  # the clip's sky and hills, clear of the HUD
    for d, art, horizon, ty, ts, name in ((V_DIR, "deck_wide.png", 750, 1000, 84, "full"), (S_DIR, "deck_tall.png", 1160, 1545, 86, "short")):
        r = Image.open(os.path.join(d, "art", art)).convert("RGBA")
        w, h = r.size
        k = max(w / plate.width, horizon / plate.height)
        s = plate.resize((round(plate.width * k), round(plate.height * k)), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.5))
        bg = Image.new("RGBA", (w, h), s.getpixel((5, s.height - 2)) + (255,))
        bg.paste(s, ((w - s.width) // 2, horizon - s.height))
        bg.alpha_composite(r)
        a = np.asarray(bg.convert("RGB")).astype(np.float32) / 255
        lum = (a * [0.299, 0.587, 0.114]).sum(2, keepdims=True)
        a = (a * 0.86 + lum * 0.14) * 0.9
        a = np.clip((a - 0.45) * 1.12 + 0.45, 0, 1) * [0.97, 0.99, 1.03]
        yy, xx = np.mgrid[0:h, 0:w]
        a *= np.clip(1.05 - 0.28 * (((xx - w / 2) / (w * 0.6)) ** 2 + ((yy - h / 2) / (h * 0.6)) ** 2), 0.5, 1)[..., None]
        a += np.random.default_rng(7).normal(0, 0.01, (h, w, 1))
        V = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
        V.alpha_composite(grad((w, h), [(ty, 130 if w > h else 260, 190)]))
        serif_line(V, w / 2, ty, ts)
        V.convert("RGB").save(os.path.join(d, "hive_beach_f15_%s_thumbnail.png" % name), optimize=True)


for k in sys.argv[1:] or ["thumbs", "short", "full"]:
    thumbs() if k == "thumbs" else build(k)
