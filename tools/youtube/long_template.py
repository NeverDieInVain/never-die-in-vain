"""Culling Operation: The Line, full mission video (16:9 1080p60): intro text over the boot, the whole run and its debrief,
a 2 s fade into the landscape title art end card with the main riff."""
import os, subprocess
from PIL import Image, ImageDraw, ImageFilter, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])
W, H = 1920, 1080
CLIP = os.path.join(P, "video-inbox", "Culling Mission daytime.mp4")
OUTD = os.path.join(P, "deliverables", "youtube", "videos", "culling_the_line")
os.makedirs(os.path.join(OUTD, "art"), exist_ok=True)
L = 519.2
CARD = 7.0
total = L + CARD

def serif_title(layer, cy, size, parts, gap=6):
    f = ImageFont.truetype(SERIF, size)
    for shadow in (True, False):
        tgt = Image.new("RGBA", layer.size, (0, 0, 0, 0)) if shadow else layer
        d = ImageDraw.Draw(tgt)
        chars = [(c, col) for t, col in parts for c in t]
        tot = sum(d.textlength(c, font=f) for c, _ in chars) + gap * (len(chars) - 1)
        x = layer.size[0] / 2 - tot / 2
        for c, col in chars:
            if shadow:
                d.text((x, cy), c, font=f, fill=(0, 0, 0, 235), anchor="lm", stroke_width=6, stroke_fill=(0, 0, 0, 235))
            else:
                d.text((x, cy), c, font=f, fill=col, anchor="lm")
            x += d.textlength(c, font=f) + gap
        if shadow:
            layer.alpha_composite(tgt.filter(ImageFilter.GaussianBlur(8)))

hook = Image.new("RGBA", (W, H), (0, 0, 0, 0))
hb = Image.new("L", (1, H))
for y in range(H):
    hb.putpixel((0, y), int(175 * max(0.0, min(1.0, 1.6 - abs(y - 470) / 230))) + int(150 * max(0.0, 1 - abs(y - 930) / 90)))
hook.paste((0, 0, 0, 255), (0, 0), hb.resize((W, H)))
shadowed(hook, (W / 2, 330), "CULLING OPERATION: THE LINE", font(120), WHITE, blur=12, spread=8)
shadowed(hook, (W / 2, 440), "FULL MISSION", font(70, 650, 85), AMBER, blur=8, spread=5)
for k, ln in enumerate(("Go out past the line and thin the BETA wave marching on it.", "The quota is 1,000 kills.")):
    shadowed(hook, (W / 2, 545 + k * 62), ln, font(50, 550, 85), WHITE, blur=7, spread=5)
shadowed(hook, (W / 2, 930), "LIVE GAMEPLAY \u00b7 NOTHING SCRIPTED", font(52, 700, 80), WHITE, blur=10, spread=6)
hook.save(os.path.join(HERE, "cf_hook.png"))

card = Image.open(os.path.join(P, "assets", "ui", "title_bg.png")).convert("RGBA").resize((W, H), Image.LANCZOS)
band = Image.new("L", (1, H))
for y in range(H):
    band.putpixel((0, y), int(170 * max(0.0, 1 - abs(y - 370) / 120)) + int(220 * max(0.0, (y - 930) / 150)))
card.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [band.resize((W, H))]))
shadowed(card, (W / 2, 345), "free Muv-Luv fan game", font(50, 650, 85), AMBER)
shadowed(card, (W / 2, 400), "all live gameplay, nothing scripted", font(40, 600, 85), WHITE, blur=6, spread=4)
shadowed(card, (W / 2, 1010), "F-4J model by EXcaliburK117  \u00b7  sketchfab.com/EXcalibur117", font(30, 550, 85), GREY, blur=5, spread=3)
shadowed(card, (W / 2, 1050), "Not affiliated with or endorsed by the Muv-Luv rights holders.", font(28, 450, 85), GREY, blur=5, spread=3)
card.save(os.path.join(HERE, "cf_card.png"))

PLATES = [102.0, 106.0, 145.0, 303.0, 457.0]  # the Type-92's reactive plates firing on Destroyer charges (HUD plate count)
_m = []
for t in PLATES:
    if _m and t - _m[-1][1] < 2.0:
        _m[-1][1] = t + 3.6
    else:
        _m.append([t, t + 3.6])
note = Image.new("RGBA", (W, H), (0, 0, 0, 0))
shadowed(note, (W / 2, 300), "REACTIVE PLATE FIRED", font(58, 700, 80), AMBER, blur=8, spread=5)
shadowed(note, (W / 2, 360), "it stalled the Destroyer's charge and saved my ass", font(44, 600, 85), WHITE, blur=7, spread=4)
note.save(os.path.join(HERE, "cf_note.png"))
if os.environ.get("CARDS_ONLY"):
    raise SystemExit
RIFF_AT = L - 0.4
cmd = ["ffmpeg", "-y", "-v", "error", "-i", CLIP]
for p in ("cf_hook.png", "cf_card.png"):
    cmd += ["-loop", "1", "-t", "%.3f" % (total + 1), "-i", os.path.join(HERE, p)]
cmd += ["-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3")]
for _ in _m:
    cmd += ["-loop", "1", "-t", "%.3f" % (total + 1), "-i", os.path.join(HERE, "cf_note.png")]
fc = (f"[0:v]scale={W}:{H}:flags=lanczos,fps=60000/1001,tpad=stop_mode=clone:stop_duration={CARD + 1},format=rgba[v];"
      f"[1:v]format=rgba,fade=t=in:st=0.5:d=0.6:alpha=1,fade=t=out:st=8.5:d=0.8:alpha=1[h];"
      f"color=black@0.75:s={W}x{H}:d={total + 1},format=rgba,fade=t=in:st={L - 1.6:.3f}:d=2.0:alpha=1[dk];"
      f"[2:v]format=rgba,fade=t=in:st={L - 0.4:.3f}:d=1.8:alpha=1[c];"
      "[v][h]overlay=0:0[n0];"
      + "".join(f"[{4 + k}:v]format=rgba,fade=t=in:st={t - 0.2:.3f}:d=0.3:alpha=1,fade=t=out:st={e:.3f}:d=0.5:alpha=1[p{k}];[n{k}][p{k}]overlay=0:0[n{k + 1}];" for k, (t, e) in enumerate(_m))
      + f"[n{len(_m)}][dk]overlay=0:0[v2];[v2][c]overlay=0:0,format=yuv420p[out];"
      f"[0:a]afade=t=out:st={L - 2.0:.3f}:d=2.4,apad[ga];"
      f"[3:a]atrim=0:{total - RIFF_AT + 0.5:.3f},volume=-8dB,afade=t=in:d=0.25,afade=t=out:st={total - RIFF_AT - 1.6:.3f}:d=1.6,adelay={int(RIFF_AT * 1000)}:all=1[mu];"
      "[ga][mu]amix=inputs=2:duration=first:normalize=0[a]")
out = os.path.join(OUTD, "culling_the_line_full.mp4")
cmd += ["-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "medium",
        "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
subprocess.run(cmd, check=True)
print("done %.1f s" % total)
