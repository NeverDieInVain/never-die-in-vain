"""Pop-in check for a fast flythrough recording (MISSION STYLE work; docs/graphics_overhaul.md 6).

python tools/style/pop_check.py VIDEO.avi OUT_PREFIX [start_s] [secs]

Decodes the frames (ffmpeg, 640 px wide, greyscale), then for every frame t the one-frame event map
  e_t = | d_t - (d_{t-1} + d_{t+1}) / 2 |,  d_t = | f_{t+1} - f_t |
Smooth motion (the ground streaming past at 500-800 km/h) changes d slowly from frame to frame; a
thing appearing or vanishing in one step is a spike in d at one frame only. Blocks of 16 x 16 px whose
mean e is over a threshold count as pop events. Prints the event count, the worst frames, and writes
OUT_PREFIX_strip.png (the six frames round the worst event, the block outlined) and OUT_PREFIX.json.
The HUD-free trailer cameras (--trcam / --zonecam) are the ones to record.
"""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw

video, prefix = sys.argv[1], sys.argv[2]
start = float(sys.argv[3]) if len(sys.argv) > 3 else 4.0
secs = float(sys.argv[4]) if len(sys.argv) > 4 else 9.0
W, H = 640, 360
raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-ss", str(start), "-t", str(secs), "-i", video,
                      "-vf", "scale=%d:%d" % (W, H), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True).stdout
frames = np.frombuffer(raw, np.uint8).reshape(-1, H, W, 3)
g = frames.astype(np.float32).mean(axis=3)
d = np.abs(np.diff(g, axis=0))
e = np.abs(d[1:-1] - 0.5 * (d[:-2] + d[2:]))  # e[i] is about the step frames i+1 -> i+2
B = 16
eb = e[:, :H // B * B, :W // B * B].reshape(e.shape[0], H // B, B, W // B, B).mean(axis=(2, 4))
TH = 22.0
events = []
for i in range(eb.shape[0]):
    ys, xs = np.nonzero(eb[i] > TH)
    for y, x in zip(ys, xs):
        events.append((float(eb[i, y, x]), i + 1, int(x), int(y)))
events.sort(reverse=True)
n_frames = eb.shape[0]
frames_with = len(set(ev[1] for ev in events))
print("POP %s: %d frames, %d block events over %.0f, in %d frames; mean e %.2f, p99.9 block e %.1f" % (
    os.path.basename(prefix), n_frames, len(events), TH, frames_with, float(e.mean()), float(np.percentile(eb, 99.9))))
bands = [sum(1 for ev in events if lo <= ev[3] * B < hi) for lo, hi in [(0, 120), (120, 240), (240, 360)]]
print("  by screen band (top / middle / bottom third): %s" % bands)
heat = (np.clip(eb.max(axis=0) / 40.0, 0, 1) * 255).astype(np.uint8)
Image.fromarray(heat).resize((W, H), Image.NEAREST).save(prefix + "_heat.png")
for ev in events[:8]:
    print("  e %.1f at frame %d (t %.2f s) block (%d, %d)" % (ev[0], ev[1], start + ev[1] / 60.0, ev[2] * B, ev[3] * B))
# a strip round the worst event (or the middle if none)
c = events[0][1] if events else n_frames // 2
strip = Image.new("RGB", (W * 3, H * 2))
for k, f in enumerate(range(max(0, c - 2), min(len(frames), c + 4))):
    im = Image.fromarray(frames[f])
    if events and f in (c, c + 1):
        dr = ImageDraw.Draw(im)
        x, y = events[0][2] * B, events[0][3] * B
        dr.rectangle([x - 8, y - 8, x + B + 8, y + B + 8], outline=(255, 0, 255), width=2)
    strip.paste(im, ((k % 3) * W, (k // 3) * H))
strip.save(prefix + "_strip.png")
json.dump({"frames": n_frames, "events": len(events), "frames_with_events": frames_with, "bands": bands, "worst": events[:200]}, open(prefix + ".json", "w"))
