"""Solo vs 1,500 BETA (hive beach horde) Short: full-screen 9:16 centre crop, game audio, plain text. No AI art.
"""
import os
import subprocess

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
P = r"C:\Claude Code\Fourth Project"
CLIP = os.path.join(P, "video-inbox", "Soloing horde hivemap showcase1.mp4")
OUTD = P + r"\deliverables\youtube\shorts\solo_horde_hive_beach"
os.makedirs(os.path.join(OUTD, "art"), exist_ok=True)
W, H = 1080, 1920
BAND_H = 608
BAND_Y = (H - BAND_H) // 2 - 40
BAHN = "C:/Windows/Fonts/bahnschrift.ttf"
SERIF = "C:/Windows/Fonts/timesbd.ttf"
WHITE, AMBER, GREY, RED = (245, 246, 240, 255), (232, 186, 64, 255), (205, 208, 198, 255), (205, 30, 30, 255)


def font(size, weight=700, width=75):
    f = ImageFont.truetype(BAHN, size)
    try:
        f.set_variation_by_axes([weight, width])
    except Exception:
        pass
    return f


def shadowed(layer, xy, text, f, fill, blur=8, spread=4):
    sh = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).text(xy, text, font=f, fill=(0, 0, 0, 230), anchor="mm", stroke_width=spread, stroke_fill=(0, 0, 0, 230))
    layer.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)))
    ImageDraw.Draw(layer).text(xy, text, font=f, fill=fill, anchor="mm")


def title(layer, cy, size):
    f = ImageFont.truetype(SERIF, size)
    for shadow in (True, False):
        tgt = Image.new("RGBA", layer.size, (0, 0, 0, 0)) if shadow else layer
        d = ImageDraw.Draw(tgt)
        for row, parts in ((cy, [("NEVER ", WHITE), ("DIE", RED)]), (cy + size * 1.05, [("IN VAIN", WHITE)])):
            chars = [(c, col) for t, col in parts for c in t]
            tot = sum(d.textlength(c, font=f) for c, _ in chars) + 8 * (len(chars) - 1)
            x = W / 2 - tot / 2
            for c, col in chars:
                if shadow:
                    d.text((x, row), c, font=f, fill=(0, 0, 0, 230), anchor="lm", stroke_width=6, stroke_fill=(0, 0, 0, 230))
                else:
                    d.text((x, row), c, font=f, fill=col, anchor="lm")
                x += d.textlength(c, font=f) + 8
        if shadow:
            layer.alpha_composite(tgt.filter(ImageFilter.GaussianBlur(8)))


START, END, DEATH = 9.0, 78.6, 63.0   # boarding from the TSF's foot; the Destroyer charge ~62.5; countdown ends ~78.6
CROP = "crop=810:1440:875:0,scale=1080:1920:flags=lanczos"

hook = Image.new("RGBA", (W, H), (0, 0, 0, 0))
shadowed(hook, (W / 2, 950), "FLIGHT SHOWCASE", font(120), WHITE, blur=12, spread=7)
shadowed(hook, (W / 2, 1100), "vs 1,500 BETA", font(120), AMBER, blur=10, spread=5)
hook.save(os.path.join(HERE, "hv_hook.png"))
low = Image.new("RGBA", (W, H), (0, 0, 0, 0))
shadowed(low, (W / 2, 1660), "ONE F-4J · NO WING", font(66, 700, 80), AMBER)
shadowed(low, (W / 2, 1740), "HIVE BEACH HORDE", font(66, 700, 80), WHITE)
low.save(os.path.join(HERE, "hv_low.png"))
dth = Image.new("RGBA", (W, H), (0, 0, 0, 0))
dth.save(os.path.join(HERE, "hv_death.png"))
card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
title(card, 620, 150)
shadowed(card, (W / 2, 940), "an unofficial, free Muv-Luv fan game", font(50, 600, 85), AMBER)
shadowed(card, (W / 2, 1480), "F-4J model by EXcaliburK117", font(34, 500, 85), GREY, blur=5, spread=3)
shadowed(card, (W / 2, 1528), "sketchfab.com/EXcalibur117", font(34, 600, 85), AMBER, blur=5, spread=3)
shadowed(card, (W / 2, 1590), "Not affiliated with or endorsed by the Muv-Luv rights holders.", font(32, 400, 85), GREY, blur=5, spread=3)
card.save(os.path.join(HERE, "hv_card.png"))

L = END - START
dt = DEATH - START
CARD = 5.0
total = L + CARD
fc = (
    f"[0:v]{CROP},tpad=stop_mode=clone:stop_duration={CARD + 1},fps=60000/1001,format=rgba[v];"
    f"[1:v]format=rgba,fade=t=in:st=0.3:d=0.4:alpha=1,fade=t=out:st=4.5:d=0.5:alpha=1[h];"
    f"[2:v]format=rgba,fade=t=in:st=0.3:d=0.4:alpha=1,fade=t=out:st={dt - 0.6:.3f}:d=0.4:alpha=1[l];"
    f"[3:v]format=rgba,fade=t=in:st={dt + 0.8:.3f}:d=0.4:alpha=1,fade=t=out:st={dt + 6:.3f}:d=0.6:alpha=1[x];"
    f"color=black@0.62:s={W}x{H}:d={total + 1},format=rgba,fade=t=in:st={L:.3f}:d=0.6:alpha=1[dk];"
    f"[4:v]format=rgba,fade=t=in:st={L + 0.4:.3f}:d=0.6:alpha=1[c];"
    "[v][h]overlay=0:0[v1];[v1][l]overlay=0:0[v2];[v2][x]overlay=0:0[v3];[v3][dk]overlay=0:0[v4];[v4][c]overlay=0:0,format=yuv420p[out];"
    f"[0:a]afade=t=in:st=0:d=0.3,afade=t=out:st={L - 0.3:.3f}:d=2.5,apad[a]"
)
out = os.path.join(OUTD, "solo_horde_hive_beach_short.mp4")
cmd = ["ffmpeg", "-y", "-v", "error", "-ss", "%.3f" % START, "-t", "%.3f" % L, "-i", CLIP]
for p in ("hv_hook.png", "hv_low.png", "hv_death.png", "hv_card.png"):
    cmd += ["-loop", "1", "-t", "%.3f" % (total + 1), "-i", os.path.join(HERE, p)]
cmd += ["-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "slow",
        "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
subprocess.run(cmd, check=True)

# thumbnail: a real frame, the F-4J boosting through the swarm
raw = os.path.join(HERE, "hv_tframe.png")
subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", os.environ.get("TT", "59.5"), "-i", CLIP, "-frames:v", "1", "-vf", CROP, raw], check=True)
r = Image.open(raw).convert("RGBA")
t = Image.new("RGBA", (W, H), (0, 0, 0, 0))
shadowed(t, (W / 2, 1560), "FLIGHT SHOWCASE", font(140), WHITE, blur=12, spread=8)
shadowed(t, (W / 2, 1750), "vs 1,500 BETA", font(140), AMBER, blur=10, spread=6)
r.alpha_composite(t)
r.convert("RGB").save(os.path.join(OUTD, "solo_horde_hive_beach_thumbnail.png"), optimize=True)
for tt in (2, 30, dt + 2, total - 1):
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "%.2f" % tt, "-i", out, "-frames:v", "1", "-vf", "scale=270:480",
                    os.path.join(HERE, "hive", "c%d.jpg" % int(tt))], check=True)
print("%.1f s" % total)
