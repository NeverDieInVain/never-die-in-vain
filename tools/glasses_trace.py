"""TRACE A PAIR OF GLASSES off GPT concept art (2026-11-04, the Developer: "have a go at producing a range of glasses
yourself, you can get GPT to do concept art then you can trace the rough shape from that"): the concept is the pair
alone, an exact front view on a flat white background, the lenses drawn EMPTY (the background showing through), so the
rims are closed loops. From it:

  outer     the frame's outside edge round it, the same N directions and units (a plastic frame's silhouette)
  outline   her LEFT lens's shape (the right of the picture), N (96) points round its middle, in its own half-sizes: u out
            toward the temple, v up (both -1..1)
  aspect    the lens's half-height over its half-width
  rim       the frame's width round the lens, over the lens's half-width: top, bottom, outer, inner
  gap       the gap between the two lenses' inner edges, over a lens's half-width (sets the size on the face)
  bridge    the frame between the lenses at the middle: its top and bottom, v of the lens (up = +)

    python tools/glasses_trace.py <concept.png> <spec.json>   -> merges "trace" into the spec (made if missing)
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

src, spec_path = sys.argv[1], sys.argv[2]
N = 96  # (points round a lens: enough for a cat-eye's wing tip)
im = Image.open(src).convert("RGB")
a = np.asarray(im).astype(float)
h, w = a.shape[:2]
bg = np.median(np.concatenate([a[:8].reshape(-1, 3), a[-8:].reshape(-1, 3)]), axis=0)
frame = np.abs(a - bg).max(axis=2) > 40
# the outside: background reached from the border; the lenses: background it can't reach
lab, n = ndimage.label(~frame)
edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
# the two lenses: the biggest enclosed patch each side (small ones are the light stripe down a drawn wire)
sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
mid = w / 2
best = {}
for i, sz in enumerate(sizes, 1):
    if i in edge or sz < 500:
        continue
    cx_ = np.nonzero(lab == i)[1].mean()
    side = cx_ > mid
    if sz > best.get(side, (0, 0))[0]:
        best[side] = (sz, i)
holes = (lab == best[True][1]) | (lab == best[False][1])
ys, xs = np.nonzero(holes)
right = xs > mid  # (her left lens: the right of the picture, as she faces us)
lx, ly = xs[right], ys[right]
cx, cy = (lx.min() + lx.max()) / 2, (ly.min() + ly.max()) / 2
hw, hh = (lx.max() - lx.min()) / 2, (ly.max() - ly.min()) / 2
lens = np.zeros_like(holes)
lens[ly, lx] = True


def march(x0, y0, dx, dy, inside):
    """Pixels from (x0, y0) along (dx, dy) while `inside` holds."""
    t = 0.0
    while True:
        x, y = int(round(x0 + dx * t)), int(round(y0 + dy * t))
        if not (0 <= x < w and 0 <= y < h) or not inside(x, y):
            return t
        t += 0.5


outline, outer = [], []
for k in range(N):
    th = 2 * math.pi * k / N
    dx, dy = math.cos(th), -math.sin(th)
    r = march(cx, cy, dx, dy, lambda x, y: lens[y, x])
    outline.append([round(dx * r / hw, 4), round(-dy * r / hh, 4)])
    # the frame's outside edge the same way out (not past the middle: the bridge is its own piece)
    r2 = r + march(cx + dx * r, cy + dy * r, dx, dy, lambda x, y: frame[y, x] and x > mid + 2)
    outer.append([round(dx * r2 / hw, 4), round(-dy * r2 / hh, 4)])


# the outside edge smoothed round (a median over 7 neighbours): the drawn hinge stubs and their outlines made steps
rad = [math.hypot(o[0], o[1]) / max(1e-6, math.hypot(i[0], i[1])) for o, i in zip(outer, outline)]
med = [sorted(rad[(k + j) % N] for j in range(-3, 4))[3] for k in range(N)]
outer = [[round(i[0] * m, 4), round(i[1] * m, 4)] for i, m in zip(outline, med)]


def rim_at(dx, dy):
    r = march(cx, cy, dx, dy, lambda x, y: lens[y, x])
    x0, y0 = cx + dx * r, cy + dy * r
    return march(x0, y0, dx, dy, lambda x, y: frame[y, x]) / hw


rim = {"top": rim_at(0, -1), "bottom": rim_at(0, 1), "outer": rim_at(1, 0), "inner": rim_at(-1, 0)}
inner_l = xs[~right].max()
gap = (lx.min() - inner_l) / hw
col = np.nonzero(frame[:, int(mid)])[0]
bridge = {"top": round(float((cy - col.min()) / hh), 3), "bottom": round(float((cy - col.max()) / hh), 3)} if len(col) else None
trace = {"src": os.path.relpath(src).replace("\\", "/"), "outline": outline, "outer": outer, "aspect": round(float(hh / hw), 4),
         "rim": {k: round(float(v), 4) for k, v in rim.items()}, "gap": round(float(gap), 4), "bridge": bridge}
spec = json.load(open(spec_path)) if os.path.exists(spec_path) else {}
spec["trace"] = trace
os.makedirs(os.path.dirname(spec_path) or ".", exist_ok=True)
json.dump(spec, open(spec_path, "w"), indent=1)
print("TRACE", {k: v for k, v in trace.items() if k not in ("outline", "outer")})
