"""THE SEAWALL mission start, a Twitter/X copy (the Developer 2026-12-10: "can i have the start one for twitter format, as a separate
copy"): the full 16:9 frame at 1920x1080, trimmed to fit X's 2:20 limit for non-Premium accounts (gameplay 0-134 s plus the end card),
fading to black with NEVER DIE IN VAIN (the title-screen lettering) and the credits over the riff, -14 LUFS. No art on the
end card (the Developer: "trim the end card too (people hate AI art)"), no other text.
    python tools/youtube/seawall_twitter.py
"""
import os, subprocess, tempfile
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])  # font / shadowed helpers, colours, P
t2 = open(os.path.join(HERE, "thumbs_both_template.py"), encoding="utf-8").read()
exec(t2[t2.index("def serif_line"):t2.index("def place")])
TMP = os.path.join(tempfile.gettempdir(), "seawall_twitter")
os.makedirs(TMP, exist_ok=True)
CLIP = os.path.join(P, "video-inbox", "Seawall mission start.mp4")
OUTD = os.path.join(P, "deliverables", "twitter", "seawall_mission_start")
os.makedirs(OUTD, exist_ok=True)
CREDITS = ["TSF models by EXcaliburK117  ·  sketchfab.com/EXcalibur117", "additional models by Giovanni Rossi"]
LW, LH = 1920, 1080
L = 134.0  # gameplay (X: 140 s max)
CARD = 5.0
total = L + CARD

card = Image.new("RGBA", (LW, LH), (0, 0, 0, 255))
serif_line(card, LW / 2, 470, 110)
for k, ln in enumerate(CREDITS):
    shadowed(card, (LW / 2, 640 + k * 50), ln, font(30, 550, 85), GREY, blur=5, spread=3)
cp = os.path.join(TMP, "card.png")
card.save(cp)

RIFF_AT = L - 0.4
fc = (f"[0:v]scale={LW}:{LH}:flags=lanczos,fps=60000/1001,setpts=PTS-STARTPTS,tpad=stop_mode=clone:stop_duration={CARD + 1},format=rgba[v];"
      f"color=black@0.75:s={LW}x{LH}:d={total + 1},format=rgba,fade=t=in:st={L - 1.6:.3f}:d=2.0:alpha=1[dk];"
      f"[1:v]format=rgba,fade=t=in:st={L - 0.4:.3f}:d=1.8:alpha=1[c];"
      "[v][dk]overlay=0:0[v4];[v4][c]overlay=0:0,format=yuv420p[out];"
      f"[0:a]asetpts=PTS-STARTPTS,afade=t=out:st={L - 2.0:.3f}:d=2.4,apad[ga];"
      f"[2:a]atrim=0:{total - RIFF_AT + 0.5:.3f},volume=-18dB,afade=t=in:d=0.25,afade=t=out:st={total - RIFF_AT - 1.6:.3f}:d=1.6,adelay={int(RIFF_AT * 1000)}:all=1[mu];"
      "[ga][mu]amix=inputs=2:duration=first:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[a]")
out = os.path.join(OUTD, "seawall_mission_start_twitter.mp4")
cmd = ["ffmpeg", "-y", "-v", "error", "-ss", "0", "-t", "%.3f" % L, "-i", CLIP,
       "-loop", "1", "-t", "%.3f" % (total + 1), "-i", cp,
       "-ss", "16.45", "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3"),
       "-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total,
       "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-maxrate", "16M", "-bufsize", "32M", "-profile:v", "high",
       "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out]
subprocess.run(cmd, check=True)
print("%.1f s -> %s" % (total, out))
