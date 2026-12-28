"""Trailer v4: an audition reel for Gemini (it can listen to a video's sound): each take on its own
labelled card ("TAKE 07"), a second of silence between, so the model can name the takes it ranks.
    python tools/trailer/audition_reel.py <out.mp4> <take.wav | "REF A=<file>"> [...]
Prints the label -> file table (the reel's key)."""
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

out, files = sys.argv[1], sys.argv[2:]
work = tempfile.mkdtemp(prefix="reel_")
font = ImageFont.truetype(r"C:\Windows\Fonts\arialbd.ttf", 90)
parts = []
n_take = 0
for i, f in enumerate(files, 1):
    if "=" in f and not os.path.exists(f):  # ("REF A=<file>": a labelled reference card instead of a numbered take)
        lab, f = f.split("=", 1)
    else:
        n_take += 1
        lab = "TAKE %02d" % n_take
    png = os.path.join(work, "c%02d.png" % i)
    img = Image.new("RGB", (640, 360), (0, 0, 0))
    d = ImageDraw.Draw(img)
    d.text(((640 - d.textlength(lab, font=font)) / 2, 130), lab, font=font, fill=(255, 255, 255))
    img.save(png)
    seg = os.path.join(work, "s%02d.mp4" % i)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-loop", "1", "-framerate", "10", "-i", png, "-i", f,
                    "-af", "aresample=48000,apad=pad_dur=1.2", "-ac", "2", "-c:v", "libx264", "-preset", "veryfast",
                    "-tune", "stillimage", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-shortest", seg], check=True)
    parts.append(seg)
    print("%s  %s" % (lab, os.path.basename(f)))
lst = os.path.join(work, "list.txt")
with open(lst, "w") as fh:
    for p in parts:
        fh.write("file '%s'\n" % p.replace("\\", "/"))
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", out], check=True)
