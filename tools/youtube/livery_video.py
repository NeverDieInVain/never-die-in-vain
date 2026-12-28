"""Livery system video (16:9 1080p60, the Developer 2026-12-01: "make it a normal video size"): the same four cuts of the hangar as the Short, uncropped, NDIV-lobby3 under it, the landscape title art end card with the main riff."""
import os, subprocess
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])  # font / shadowed / title helpers, colours
W, H = 1920, 1080
CLIP = os.path.join(P, "video-inbox", "Livery system showcase.mp4")
OUTD = P + r"\deliverables\youtube\videos\livery_system"
os.makedirs(OUTD, exist_ok=True)
CROP = "crop=810:1440:875:0,scale=1080:1920:flags=lanczos"
SEGS = [(3.0, 19.0), (23.0, 33.0), (55.0, 70.0), (71.0, 80.0)]  # loadout, paint, presets, decals
XF = 0.6
CX = [875, 875, 875, 875]
starts, t = [], 0.0
for a, b in SEGS:
    starts.append(t); t += b - a - XF
L = t + XF
CARD = 5.5
total = L + CARD

def layer(name, lines):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for y, text, size, col in lines:
        shadowed(im, (W / 2, y), text, font(size, 700, 80), col, blur=10, spread=6)
    im.save(os.path.join(HERE, name))
hook = Image.new("RGBA", (W, H), (0, 0, 0, 0))
hb = Image.new("L", (1, H))
for y in range(H):
    hb.putpixel((0, y), int(175 * max(0.0, min(1.0, 1.6 - abs(y - 470) / 230))) + int(150 * max(0.0, 1 - abs(y - 930) / 90)))
hook.paste((0, 0, 0, 255), (0, 0), hb.resize((W, H)))
shadowed(hook, (W / 2, 330), "TSF HANGAR SHOWCASE", font(120), WHITE, blur=12, spread=8)
shadowed(hook, (W / 2, 440), "the livery system", font(70, 650, 85), AMBER, blur=8, spread=5)
for k, ln in enumerate(("Pick the weapon for each hand and pylon, then paint your TSF:", "colours, patterns, presets and decals.")):
    shadowed(hook, (W / 2, 545 + k * 62), ln, font(50, 550, 85), WHITE, blur=7, spread=5)
shadowed(hook, (W / 2, 930), "LIVE GAMEPLAY · NOTHING SCRIPTED", font(52, 700, 80), WHITE, blur=10, spread=6)
hook.save(os.path.join(HERE, "lvv_hook.png"))
card = Image.open(os.path.join(P, "assets", "ui", "title_bg.png")).convert("RGBA").resize((W, H), Image.LANCZOS)
band = Image.new("L", (1, H))
for y in range(H):
    band.putpixel((0, y), int(170 * max(0.0, 1 - abs(y - 370) / 120)) + int(220 * max(0.0, (y - 930) / 150)))
card.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [band.resize((W, H))]))
shadowed(card, (W / 2, 345), "free Muv-Luv fan game", font(50, 650, 85), AMBER)
shadowed(card, (W / 2, 400), "all live gameplay, nothing scripted", font(40, 600, 85), WHITE, blur=6, spread=4)
shadowed(card, (W / 2, 1010), "F-4J model by EXcaliburK117  ·  sketchfab.com/EXcalibur117", font(30, 550, 85), GREY, blur=5, spread=3)
shadowed(card, (W / 2, 1050), "Not affiliated with or endorsed by the Muv-Luv rights holders.", font(28, 450, 85), GREY, blur=5, spread=3)
card.save(os.path.join(HERE, "lvv_card.png"))

PLATES = []  # reactive plates fired on Destroyer charges (source times)
PL = []
for t in PLATES:
    for i, (a, b) in enumerate(SEGS):
        if a <= t < b - 0.5:
            PL.append(starts[i] + t - a)
_m = []
for t in PL:
    if _m and t - _m[-1][1] < 2.0:
        _m[-1][1] = t + 3.0
    else:
        _m.append([t, t + 3.0])
note = Image.new("RGBA", (W, H), (0, 0, 0, 0))
shadowed(note, (W / 2, 1430), "REACTIVE PLATE FIRED", font(64, 700, 80), AMBER, blur=8, spread=5)
shadowed(note, (W / 2, 1500), "it stalled the Destroyer's charge", font(50, 600, 85), WHITE, blur=7, spread=4)
shadowed(note, (W / 2, 1560), "and saved my ass", font(50, 600, 85), WHITE, blur=7, spread=4)
note.save(os.path.join(HERE, "lvv_note.png"))
cmd = ["ffmpeg", "-y", "-v", "error"]
for a, b in SEGS:
    cmd += ["-ss", "%.3f" % a, "-t", "%.3f" % (b - a), "-i", CLIP]
n = len(SEGS)
for p in ["lvv_hook.png", "lvv_card.png"] + ["lvv_note.png"] * len(_m):
    cmd += ["-loop", "1", "-t", "%.3f" % (total + 1), "-i", os.path.join(HERE, p)]
RIFF_AT = L - 0.4  # the main riff (neverdieinvain2.mp3 from 16.45 s) flares up as the end card comes in
cmd += ["-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3")]
MUS = n + 2 + len(_m)
LOFI_DB = -21  # the lobby lo-fi under the whole Short instead of the hangar's audio (the Developer 2026-12-01: "maybe one of the lobby lo fi tracks" ... "third one")
cmd += ["-i", os.path.join(P, "audio", "lounge_music", "NDIV-lobby3.mp3")]
fc = ""
for i, (a, b) in enumerate(SEGS):
    d = b - a
    cx = CX[i]
    fc += f"[{i}:v]scale=1920:1080:flags=lanczos,fps=60000/1001,setpts=PTS-STARTPTS,format=yuv420p[v{i}];"
    fc += f"[{i}:a]asetpts=PTS-STARTPTS,anull[a{i}];"
off, prev, aprev = 0.0, "v0", "a0"
for i in range(1, n):
    off += SEGS[i - 1][1] - SEGS[i - 1][0] - XF
    tag = "cv" if i == n - 1 else f"x{i}"
    atag = "ca" if i == n - 1 else f"y{i}"
    fc += f"[{prev}][v{i}]xfade=transition=fade:duration={XF}:offset={off:.3f}[{tag}];"
    fc += f"[{aprev}][a{i}]acrossfade=d={XF}:c1=tri:c2=tri[{atag}];"
    prev, aprev = tag, atag
fc += f"[cv]tpad=stop_mode=clone:stop_duration={CARD + 1},format=rgba[v];"
def ov(idx, st, en, tag):
    return f"[{idx}:v]format=rgba,fade=t=in:st={st:.3f}:d=0.35:alpha=1,fade=t=out:st={en - 0.4:.3f}:d=0.4:alpha=1[{tag}];"
fc += ov(n, 0.3, 7.5, "h")
fc += f"color=black@0.75:s={W}x{H}:d={total + 1},format=rgba,fade=t=in:st={L - 1.6:.3f}:d=2.0:alpha=1[dk];"
fc += f"[{n + 1}:v]format=rgba,fade=t=in:st={L - 0.4:.3f}:d=1.8:alpha=1[c];"
fc += "[v][h]overlay=0:0[q0];" + "".join(f"[{n + 2 + k}:v]format=rgba,fade=t=in:st={t - 0.2:.3f}:d=0.3:alpha=1,fade=t=out:st={e:.3f}:d=0.5:alpha=1[p{k}];[q{k}][p{k}]overlay=0:0[q{k + 1}];" for k, (t, e) in enumerate(_m)) + f"[q{len(_m)}]null[v3];[v3][dk]overlay=0:0[v4];[v4][c]overlay=0:0,format=yuv420p[out];"
fc += f"[ca]anullsink;[{MUS + 1}:a]atrim=0:{L + 0.5:.3f},volume={LOFI_DB}dB,afade=t=in:d=0.5,afade=t=out:st={L - 2.0:.3f}:d=2.4,apad[ga];"
fc += f"[{MUS}:a]atrim=0:{total - RIFF_AT + 0.5:.3f},volume=-18dB,afade=t=in:d=0.25,afade=t=out:st={total - RIFF_AT - 1.6:.3f}:d=1.6,adelay={int(RIFF_AT * 1000)}:all=1[mu];"
fc += "[ga][mu]amix=inputs=2:duration=first:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[a]"
out = os.path.join(OUTD, "livery_system.mp4")
cmd += ["-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "slow",
        "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
subprocess.run(cmd, check=True)
os.makedirs(os.path.join(HERE, "lvvsc"), exist_ok=True)
print("plates at", PL)
for tt in [3.0, 6.8] + [t + 1.0 for t in PL] + [starts[k] + 4 for k in range(1, len(SEGS))] + [total - 1]:
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "%.2f" % tt, "-i", out, "-frames:v", "1", "-vf", "scale=480:270",
                    os.path.join(HERE, "lvvsc", "c%05.1f.jpg" % tt)], check=True)
print("%.1f s" % total)
