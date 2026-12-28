"""THE SEAWALL, two Shorts from the 2026-12-10 clips (the Developer: "two new seawall videos in, can you format them for two shorts"):
each clip whole, 9:16 crop kept on the TSF, a fade into the vertical title art with the riff, -14 LUFS.
NO TEXT but the title and the credits (the Developer 2026-12-10: "no text other than Never Die In Vain for the title, and the
credits, include nemo's name"; Nemo is credited as Giovanni Rossi, his asked-for name).
Thumbnails: the graded in-engine renders (seawall_wall_thumbs.py) with the title. No AI art.
    python tools/youtube/seawall_two_shorts.py [mission_start|wall_watch] [--thumbs]
"""
import os, sys, subprocess, tempfile
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])  # font / shadowed / title helpers, W, H, colours, P
t2 = open(os.path.join(HERE, "thumbs_both_template.py"), encoding="utf-8").read()
exec(t2[t2.index("def serif_line"):t2.index("def place")])
TMP = os.path.join(tempfile.gettempdir(), "seawall_two_shorts")
os.makedirs(TMP, exist_ok=True)
SH = os.path.join(P, "deliverables", "youtube", "shorts")

SHORTS = {
    "mission_start": {
        "clip": "Seawall mission start.mp4", "segs": [(0.0, 144.0)], "cx": [650],
        "dir": "seawall_mission_start", "thumb_art": "render_climb_graded.png",
    },
    "wall_watch": {
        "clip": "Seawall ontop wall ambience.mp4", "segs": [(0.0, 43.7)], "cx": [705],
        "dir": "seawall_wall_watch", "thumb_art": "render_watch_graded.png",
    },
}
CREDITS = ["TSF models by EXcaliburK117  ·  sketchfab.com/EXcalibur117", "additional models by Giovanni Rossi"]
XF = 0.6
CARD = 5.5


def build(key):
    S = SHORTS[key]
    OUTD = os.path.join(SH, S["dir"])
    CLIP = os.path.join(P, "video-inbox", S["clip"])
    SEGS, CX = S["segs"], S["cx"]
    n = len(SEGS)
    L = sum(b - a for a, b in SEGS) - XF * (n - 1)
    total = L + CARD
    card = Image.open(os.path.join(SH, "..", "shared", "title_art_vertical.png")).convert("RGBA").resize((W, H), Image.LANCZOS)
    band = Image.new("L", (1, H))
    for y in range(H):
        band.putpixel((0, y), int(150 * max(0.0, 1 - abs(y - 690) / 190)) + int(210 * max(0.0, (y - 1720) / 200)))
    card.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [band.resize((W, H))]))
    for k, ln in enumerate(CREDITS):
        shadowed(card, (W / 2, 1800 + k * 50), ln, font(32, 550, 85), GREY, blur=5, spread=3)
    card.save(os.path.join(TMP, key + "_card.png"))

    cmd = ["ffmpeg", "-y", "-v", "error"]
    for a, b in SEGS:
        cmd += ["-ss", "%.3f" % a, "-t", "%.3f" % (b - a), "-i", CLIP]
    for p in [key + "_card.png"]:
        cmd += ["-loop", "1", "-t", "%.3f" % (total + 1), "-i", os.path.join(TMP, p)]
    RIFF_AT = L - 0.4
    cmd += ["-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3")]
    MUS = n + 1
    fc = ""
    for i, (a, b) in enumerate(SEGS):
        fc += f"[{i}:v]crop=810:1440:{CX[i]}:0,scale=1080:1920:flags=lanczos,fps=60000/1001,setpts=PTS-STARTPTS,format=yuv420p[v{i}];"
        fc += f"[{i}:a]asetpts=PTS-STARTPTS,anull[a{i}];"
    if n == 1:
        fc += "[v0]null[cv];[a0]anull[ca];"
    off, prev, aprev = 0.0, "v0", "a0"
    for i in range(1, n):
        off += SEGS[i - 1][1] - SEGS[i - 1][0] - XF
        tag = "cv" if i == n - 1 else f"x{i}"
        atag = "ca" if i == n - 1 else f"y{i}"
        fc += f"[{prev}][v{i}]xfade=transition=fade:duration={XF}:offset={off:.3f}[{tag}];"
        fc += f"[{aprev}][a{i}]acrossfade=d={XF}:c1=tri:c2=tri[{atag}];"
        prev, aprev = tag, atag
    fc += f"[cv]tpad=stop_mode=clone:stop_duration={CARD + 1},format=rgba[v];"
    fc += f"color=black@0.75:s={W}x{H}:d={total + 1},format=rgba,fade=t=in:st={L - 1.6:.3f}:d=2.0:alpha=1[dk];"
    fc += f"[{n}:v]format=rgba,fade=t=in:st={L - 0.4:.3f}:d=1.8:alpha=1[c];"
    fc += "[v][dk]overlay=0:0[v4];[v4][c]overlay=0:0,format=yuv420p[out];"
    fc += f"[ca]afade=t=out:st={L - 2.0:.3f}:d=2.4,apad[ga];"
    fc += f"[{MUS}:a]atrim=0:{total - RIFF_AT + 0.5:.3f},volume=-18dB,afade=t=in:d=0.25,afade=t=out:st={total - RIFF_AT - 1.6:.3f}:d=1.6,adelay={int(RIFF_AT * 1000)}:all=1[mu];"
    fc += "[ga][mu]amix=inputs=2:duration=first:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[a]"
    out = os.path.join(OUTD, S["dir"] + "_short.mp4")
    cmd += ["-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "slow",
            "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
    if not THUMBS_ONLY:
        subprocess.run(cmd, check=True)
    print("%s: %.1f s -> %s" % (key, total, out))

    # the thumbnail: the graded render, the title low over a dark band (inside y 300-1620)
    V = Image.open(os.path.join(OUTD, "art", S["thumb_art"])).convert("RGBA")
    V.alpha_composite(grad((1080, 1920), [(1530, 260, 190), (1920, 330, 200)]))
    serif_line(V, 540, 1530, 86)  # (the title alone, low: the machine has the top)
    V.convert("RGB").save(os.path.join(OUTD, S["dir"] + "_thumbnail.png"), optimize=True)


THUMBS_ONLY = "--thumbs" in sys.argv  # (the thumbnails alone, no video encode)
for k in ([a for a in sys.argv[1:] if not a.startswith("--")] or list(SHORTS)):
    build(k)
