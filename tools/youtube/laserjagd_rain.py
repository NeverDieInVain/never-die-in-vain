"""LASERJAGD in the rain (horizontal video, 2560x1440): the run as played, the usual opening title and frog corner,
fading into the title art end card with the main riff. Thumbnail: the F-4J over a rendered BETA horde (in-game models:
tools/thumb_cutouts.tscn, tools/thumb_horde.tscn), no anime art.

  python tools/youtube/laserjagd_rain.py <cutouts_dir> [thumb|video|all]
"""
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])  # font / shadowed helpers, P, colours
W, H = 2560, 1440
CUTS = sys.argv[1]
MODE = sys.argv[2] if len(sys.argv) > 2 else "all"
CLIP = os.path.join(P, "video-inbox", "Laserjagd in the rain.mp4")
NAME = "laserjagd_in_the_rain"
OUTD = os.path.join(P, "deliverables", "youtube", "videos", NAME)
WORK = os.path.join(CUTS, "work")
os.makedirs(os.path.join(OUTD, "art"), exist_ok=True)
os.makedirs(WORK, exist_ok=True)
CJK = "C:/Windows/Fonts/msyh.ttc"


def frame(t, path):
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "%.2f" % t, "-i", CLIP, "-frames:v", "1", path], check=True)
    return Image.open(path).convert("RGBA")


def serif_title(layer, cx, cy, size, spacing):
    f = ImageFont.truetype(SERIF, size)
    for shadow in (True, False):
        tgt = Image.new("RGBA", layer.size, (0, 0, 0, 0)) if shadow else layer
        d = ImageDraw.Draw(tgt)
        chars = [(c, col) for t, col in (("NEVER ", WHITE), ("DIE", RED), (" IN VAIN", WHITE)) for c in t]
        tot = sum(d.textlength(c, font=f) for c, _ in chars) + spacing * (len(chars) - 1)
        x = cx - tot / 2
        for c, col in chars:
            if shadow:
                d.text((x, cy), c, font=f, fill=(0, 0, 0, 235), anchor="lm", stroke_width=6, stroke_fill=(0, 0, 0, 235))
            else:
                d.text((x, cy), c, font=f, fill=col, anchor="lm")
            x += d.textlength(c, font=f) + spacing
        if shadow:
            layer.alpha_composite(tgt.filter(ImageFilter.GaussianBlur(8)))


def rain(size, n, seed, alpha=60, length=(40, 110)):
    rng = np.random.default_rng(seed)
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y = rng.uniform(-200, size[0]), rng.uniform(-200, size[1])
        ln = rng.uniform(*length)
        d.line((x, y, x + ln * 0.28, y + ln), fill=(225, 232, 240, int(rng.uniform(0.35, 1.0) * alpha)), width=2)
    return im.filter(ImageFilter.GaussianBlur(0.6))


def thumbnail():
    TW, TH = 2560, 1440
    bg = frame(450.0, os.path.join(WORK, "bg.png")).resize((TW, TH))
    bg = bg.filter(ImageFilter.GaussianBlur(14))
    grade = Image.new("RGBA", (TW, TH), (70, 82, 96, 120))
    bg.alpha_composite(grade)
    horde = Image.open(os.path.join(CUTS, "cut_horde.png")).convert("RGBA")
    horde = horde.resize((TW, int(horde.size[1] * TW / horde.size[0])), Image.LANCZOS)
    # (the far ranks into the rain haze, the near ones full)
    haze = Image.new("L", (1, horde.size[1]))
    for y in range(horde.size[1]):
        haze.putpixel((0, y), int(70 * max(0.0, 1 - (y - 380) / 420.0)) if y < 800 else 0)
    hz = Image.new("RGBA", horde.size, (150, 162, 176, 0))
    hz.putalpha(Image.composite(haze.resize(horde.size), Image.new("L", horde.size, 0), horde.getchannel("A")))
    horde.alpha_composite(hz)
    bg.alpha_composite(horde, (0, TH - horde.size[1] + 40))
    f4 = Image.open(os.path.join(CUTS, "cut_f4.png")).convert("RGBA")
    f4 = f4.crop(f4.getbbox())
    s = 1180 / f4.size[1]
    f4 = f4.resize((int(f4.size[0] * s), 1180), Image.LANCZOS)
    sh = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    fx, fy = 120, TH - 1180 + 30
    sh.paste((0, 0, 0, 200), (fx, fy), f4.getchannel("A").filter(ImageFilter.MaxFilter(15)))
    bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(28)))
    bg.alpha_composite(f4, (fx, fy))
    bg.alpha_composite(rain((TW, TH), 900, 3, alpha=55))
    # (a dark band behind the words, top right)
    band = Image.new("L", (TW, TH), 0)
    ImageDraw.Draw(band).rectangle((900, 0, TW, 640), fill=150)
    band = band.filter(ImageFilter.GaussianBlur(120))
    bg.alpha_composite(Image.merge("RGBA", [Image.new("L", (TW, TH), 0)] * 3 + [band]))
    t = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    shadowed(t, (1720, 190), "LASERJAGD", font(250), WHITE, blur=14, spread=9)
    shadowed(t, (1720, 400), "IN THE RAIN", font(170), AMBER, blur=12, spread=8)
    # (the game's name big, on a dark band so it stands off the red Tank-class: the Developer 2026-11-20)
    low = Image.new("L", (TW, TH), 0)
    ImageDraw.Draw(low).rectangle((760, 1080, TW, TH), fill=215)
    bg.alpha_composite(Image.merge("RGBA", [Image.new("L", (TW, TH), 6)] * 3 + [low.filter(ImageFilter.GaussianBlur(70))]))
    serif_title(t, 1765, 1225, 140, 6)
    shadowed(t, (1765, 1360), "unofficial fan game by Cigar Frog", font(70, 650, 85), GREY, blur=8, spread=5)
    bg.alpha_composite(t)
    out = bg.convert("RGB").resize((1280, 720), Image.LANCZOS)
    out.save(os.path.join(OUTD, NAME + "_thumbnail.png"), optimize=True)
    out.resize((640, 360)).save(os.path.join(CUTS, "thumb_preview.jpg"))
    for f in ("cut_horde.png", "cut_f4.png"):
        Image.open(os.path.join(CUTS, f)).save(os.path.join(OUTD, "art", f))
    print("thumbnail ok")


# --- the video -------------------------------------------------------------------------------------------------------
SEGS = [(3.0, 11.6), (15.0, 450.0)]  # the apron (to the boot screen), then the seat, the run, the bombers and the tally
XF = 0.6
CARD = 8.0


def overlays(L):
    # The opening title, lower left as the earlier videos.
    hook = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    g = Image.new("L", (W, H), 0)
    ImageDraw.Draw(g).rectangle((0, 900, 1500, H), fill=140)
    hook.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [g.filter(ImageFilter.GaussianBlur(110))]))
    d = ImageDraw.Draw(hook)
    for xy, text, f, col in (((120, 1010), "LASERJAGD IN THE RAIN", font(128), WHITE),
                             ((124, 1112), "LASERJAGD \u00b7 HORDE", font(62, 650, 80), AMBER),
                             ((124, 1186), "Fight through the horde and kill every Laser-class, so the bombers can flatten the valley.", font(46, 550, 85), WHITE)):
        sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(sh).text(xy, text, font=f, fill=(0, 0, 0, 230), anchor="ls", stroke_width=5, stroke_fill=(0, 0, 0, 230))
        hook.alpha_composite(sh.filter(ImageFilter.GaussianBlur(8)))
        d.text(xy, text, font=f, fill=col, anchor="ls")
    hook.save(os.path.join(WORK, "hook.png"))
    # The frog in the corner (keyed off its magenta).
    fr = np.asarray(Image.open(os.path.join(P, "deliverables", "youtube", "shared", "cigar-frog-corner-peek-20261113202721.png")).convert("RGB")).astype(np.float32) / 255
    mag = np.minimum(fr[..., 0], fr[..., 2]) - fr[..., 1]
    al = np.clip(1 - (mag - 0.25) / 0.3, 0, 1)
    rgb = fr.copy()
    rgb[..., 2] = np.where(al < 0.98, np.minimum(rgb[..., 2], rgb[..., 1] + 0.05), rgb[..., 2])
    frog = Image.fromarray((np.dstack([rgb, al]) * 255).astype(np.uint8), "RGBA")
    frog = frog.crop(frog.getbbox()).resize((230, int(230 * frog.crop(frog.getbbox()).size[1] / frog.crop(frog.getbbox()).size[0])), Image.LANCZOS)
    corner = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    corner.alpha_composite(frog, (W - frog.size[0] - 6, 0))
    corner.save(os.path.join(WORK, "frog.png"))
    # The end card: the title art, the studio line, the credit.
    card = Image.open(os.path.join(P, "art-inbox", "Maintitle.png")).convert("RGBA").resize((W, H), Image.LANCZOS)
    g = Image.new("L", (W, H), 0)
    ImageDraw.Draw(g).rectangle((1820, 700, W, H), fill=175)
    ImageDraw.Draw(g).rectangle((980, 480, 1580, 560), fill=120)
    card.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [g.filter(ImageFilter.GaussianBlur(90))]))
    shadowed(card, (W * 0.5 + 40, 520), "unofficial fan game by Cigar Frog", font(54, 700, 80), AMBER, blur=8, spread=5)
    cx = 2150
    shadowed(card, (cx, 860), "F-4J Phantom / Gekishin model by", font(40, 600, 85), WHITE, blur=6, spread=4)
    shadowed(card, (cx, 940), "EXcaliburK117", font(84), WHITE, blur=8, spread=5)
    shadowed(card, (cx, 1012), "\u65e0\u6536\u5165\u7684\u5496\u55b1\u68d2", ImageFont.truetype(CJK, 40), WHITE, blur=6, spread=4)
    shadowed(card, (cx, 1076), "sketchfab.com/EXcalibur117", font(46, 650, 85), AMBER, blur=6, spread=4)
    shadowed(card, (cx, 1180), "Never Die In Vain is an unofficial, free fan game.", font(30, 500, 85), GREY, blur=5, spread=3)
    shadowed(card, (cx, 1226), "Not affiliated with or endorsed by the Muv-Luv rights holders.", font(30, 500, 85), GREY, blur=5, spread=3)
    card.save(os.path.join(WORK, "card.png"))
    Image.open(os.path.join(WORK, "card.png")).convert("RGB").resize((960, 540)).save(os.path.join(CUTS, "card_preview.jpg"))
    Image.open(os.path.join(WORK, "hook.png")).save(os.path.join(CUTS, "hook_preview.png"))


def video():
    L = sum(b - a for a, b in SEGS) - XF * (len(SEGS) - 1)
    total = L + CARD
    overlays(L)
    cmd = ["ffmpeg", "-y", "-v", "error", "-stats"]
    for a, b in SEGS:
        cmd += ["-ss", "%.3f" % a, "-t", "%.3f" % (b - a), "-i", CLIP]
    n = len(SEGS)
    for p in ("hook.png", "card.png"):  # (no frog corner: the Developer 2026-11-20 "just remove it")
        cmd += ["-loop", "1", "-framerate", "60000/1001", "-t", "%.3f" % (total + 1), "-i", os.path.join(WORK, p)]
    RIFF_AT = L - 0.4
    cmd += ["-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3")]
    fc = ""
    for i in range(n):
        fc += f"[{i}:v]fps=60000/1001,setpts=PTS-STARTPTS,format=yuv420p[v{i}];[{i}:a]asetpts=PTS-STARTPTS[a{i}];"
    off = SEGS[0][1] - SEGS[0][0] - XF
    fc += f"[v0][v1]xfade=transition=fade:duration={XF}:offset={off:.3f}[cv];[a0][a1]acrossfade=d={XF}:c1=tri:c2=tri[ca];"
    fc += f"[cv]tpad=stop_mode=clone:stop_duration={CARD + 1},format=rgba[v];"
    fc += f"[{n}:v]format=rgba,fade=t=in:st=1.0:d=0.6:alpha=1,fade=t=out:st=9.0:d=0.8:alpha=1[h];"
    fc += f"color=black@0.8:s={W}x{H}:r=60000/1001:d={total + 1},format=rgba,fade=t=in:st={L - 1.8:.3f}:d=2.2:alpha=1[dk];"
    fc += f"[{n + 1}:v]format=rgba,fade=t=in:st={L - 0.4:.3f}:d=1.8:alpha=1[c];"
    fc += "[v][h]overlay=0:0[v3];[v3][dk]overlay=0:0[v4];[v4][c]overlay=0:0,format=yuv420p[out];"
    fc += audio_tail(n + 2, L, total, RIFF_AT)
    out = os.path.join(OUTD, NAME + ".mp4")
    cmd += ["-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "medium",
            "-crf", "18", "-pix_fmt", "yuv420p", "-r", "60000/1001", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
    subprocess.run(cmd, check=True)
    print("video ok %.1f s" % total)


# (the recording is quiet, about -37 LUFS: the game lifted 20 dB toward YouTube's -14, the riff with it, a limiter on top)
GAME_DB, RIFF_DB = 20.0, 4.0


def audio_tail(mi, L, total, RIFF_AT):
    fc = f"[ca]volume={GAME_DB}dB,afade=t=out:st={L - 2.0:.3f}:d=2.4,apad[ga];"
    fc += f"[{mi}:a]atrim=0:{total - RIFF_AT + 0.5:.3f},volume={RIFF_DB}dB,afade=t=in:d=0.25,afade=t=out:st={total - RIFF_AT - 1.8:.3f}:d=1.8,adelay={int(RIFF_AT * 1000)}:all=1[mu];"
    return fc + "[ga][mu]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.89:level=false[a]"


def remux_audio():
    """Only the sound again, the rendered picture copied."""
    L = sum(b - a for a, b in SEGS) - XF * (len(SEGS) - 1)
    total = L + CARD
    RIFF_AT = L - 0.4
    out = os.path.join(OUTD, NAME + ".mp4")
    tmp = os.path.join(OUTD, NAME + "_remux.mp4")
    cmd = ["ffmpeg", "-y", "-v", "error", "-i", out]
    for a, b in SEGS:
        cmd += ["-ss", "%.3f" % a, "-t", "%.3f" % (b - a), "-i", CLIP]
    cmd += ["-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3")]
    fc = "[1:a]asetpts=PTS-STARTPTS[a0];[2:a]asetpts=PTS-STARTPTS[a1];"
    fc += f"[a0][a1]acrossfade=d={XF}:c1=tri:c2=tri[ca];" + audio_tail(3, L, total, RIFF_AT)
    cmd += ["-filter_complex", fc, "-map", "0:v", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
            "-movflags", "+faststart", tmp]
    subprocess.run(cmd, check=True)
    os.replace(tmp, out)
    print("audio remuxed")


if MODE == "audio":
    remux_audio()
if MODE in ("thumb", "all"):
    thumbnail()
if MODE in ("overlays",):
    overlays(sum(b - a for a, b in SEGS) - XF)
if MODE in ("video", "all"):
    video()
