"""Trailer tooling: contact sheets.
    python tools/trailer/contact.py clip <video> <out.jpg> [step_s] [cols]      frames every step_s s, time-stamped
    python tools/trailer/contact.py cut <video> <cut.json> <out.jpg> [cols]    one frame from the middle of each
                                                                                piece of an edit.py cut list
"""
import json
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

FONT = ImageFont.truetype(r"C:\Windows\Fonts\arialbd.ttf", 22)
TW, TH = 384, 216


def grab(video, t, path):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "%.3f" % t, "-i", video, "-frames:v", "1",
                    "-vf", "scale=%d:%d" % (TW, TH), path], check=True)


def duration(video):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", video],
                       capture_output=True, text=True)
    return float(r.stdout.strip())


def sheet(items, out, cols):
    rows = (len(items) + cols - 1) // cols
    img = Image.new("RGB", (cols * TW, rows * TH), (0, 0, 0))
    d = ImageDraw.Draw(img)
    for i, (path, label) in enumerate(items):
        x, y = (i % cols) * TW, (i // cols) * TH
        if os.path.exists(path):
            img.paste(Image.open(path), (x, y))
        d.rectangle((x, y, x + d.textlength(label, font=FONT) + 10, y + 28), fill=(0, 0, 0))
        d.text((x + 5, y + 2), label, font=FONT, fill=(255, 230, 120))
    img.save(out, quality=88)


def main():
    mode = sys.argv[1]
    work = tempfile.mkdtemp(prefix="contact_")
    if mode == "clip":
        video, out = sys.argv[2], sys.argv[3]
        step = float(sys.argv[4]) if len(sys.argv) > 4 else 1.0
        cols = int(sys.argv[5]) if len(sys.argv) > 5 else 6
        L = duration(video)
        items = []
        t = step / 2
        while t < L:
            p = os.path.join(work, "f%04d.jpg" % len(items))
            grab(video, t, p)
            items.append((p, "%.1f" % t))
            t += step
        sheet(items, out, cols)
    else:
        video, cut, out = sys.argv[2], sys.argv[3], sys.argv[4]
        cols = int(sys.argv[5]) if len(sys.argv) > 5 else 8
        plan = json.load(open(cut, encoding="utf8"))
        ix = {"shot": 3, "card": 2, "black": 1, "title": 1, "titleseq": 1, "ph": 2, "menu": 3, "portraits": 1}
        items = []
        run_t = 0.0
        for c in plan["cuts"]:
            v = c[ix[c[0]]]
            if isinstance(v, str):  # (v4/v5: "@<s>" / "@b<bar>": the piece runs until that point of the edit)
                v = v.lstrip("@")
                end = plan["grid"]["b0"] + float(v[1:]) * plan["grid"]["bar"] if v.startswith("b") else float(v)
                L = end - run_t
            else:
                L = float(v)
            p = os.path.join(work, "f%04d.jpg" % len(items))
            grab(video, run_t + L / 2, p)
            name = c[1] if c[0] in ("shot", "card", "ph", "menu") else c[0]
            items.append((p, "%d:%05.2f %s" % (int(run_t // 60), run_t % 60, str(name)[:22])))
            run_t += L
        sheet(items, out, cols)
    print(out)


if __name__ == "__main__":
    main()
