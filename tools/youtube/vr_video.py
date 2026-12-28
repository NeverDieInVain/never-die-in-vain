"""VR Attempt prototype video (16:9 1080p60), the Developer 2026-12-06: no fancy thumbnail, no text but the title and a disclaimer
that it's a very first test attempt at VR with errors in the build; the last seconds (the laser death) cut. Plain frame thumbnail."""
import os, subprocess
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])
W, H = 1920, 1080
CLIP = os.path.join(P, "video-inbox", "VR.mp4")
OUTD = os.path.join(P, "deliverables", "youtube", "videos", "vr_attempt_prototype")
os.makedirs(OUTD, exist_ok=True)
END = 168.0  # the laser hit at ~169 s and the static after it, cut
txt = Image.new("RGBA", (W, H), (0, 0, 0, 0))
band = Image.new("L", (1, H))
for y in range(H):
    band.putpixel((0, y), int(165 * max(0.0, min(1.0, 1.5 - abs(y - 545) / 185))))
txt.paste((0, 0, 0, 255), (0, 0), band.resize((W, H)))
shadowed(txt, (W / 2, 470), "VR Attempt prototype", font(110), WHITE, blur=12, spread=8)
shadowed(txt, (W / 2, 575), "A very first test attempt at VR. Various errors are present in this build.", font(44, 550, 85), WHITE, blur=7, spread=5)
shadowed(txt, (W / 2, 635), "It runs at 60 FPS on the desktop, but the headset renders much slower. I haven't figured out why yet.", font(40, 550, 85), WHITE, blur=7, spread=5)
txt.save(os.path.join(HERE, "vr_text.png"))
out = os.path.join(OUTD, "vr_attempt_prototype.mp4")
fc = (f"[0:v]scale={W}:{H}:flags=lanczos,fade=t=in:d=0.6,fade=t=out:st={END - 1.5}:d=1.5,format=rgba[v];"
      "[1:v]format=rgba,fade=t=in:st=0.4:d=0.6:alpha=1,fade=t=out:st=9.0:d=0.8:alpha=1[t];"
      "[v][t]overlay=0:0,format=yuv420p[out];"
      f"[0:a]afade=t=in:d=0.6,afade=t=out:st={END - 1.5}:d=1.5,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[a]")
subprocess.run(["ffmpeg", "-y", "-v", "error", "-t", str(END), "-i", CLIP, "-loop", "1", "-t", str(END), "-i", os.path.join(HERE, "vr_text.png"),
                "-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", str(END), "-c:v", "libx264", "-preset", "slow", "-crf", "18",
                "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out], check=True)
# thumbnail: a plain frame (133 s: the laser beams over the field) and the title, nothing else
th = os.path.join(HERE, "vr_th.png")
subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "133", "-i", CLIP, "-frames:v", "1", "-vf", "scale=1280:720:flags=lanczos", th], check=True)
im = Image.open(th).convert("RGBA")
shadowed(im, (640, 110), "VR Attempt prototype", font(96), WHITE, blur=12, spread=8)
im.convert("RGB").save(os.path.join(OUTD, "vr_attempt_prototype_thumbnail.png"), optimize=True)
