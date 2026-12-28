"""Cuts a keyed GPT prop render (flat magenta background) into a lounge sprite.

  python tools/lounge_props/cut_prop.py <render.png> <out.png> <height px> [all]

"all" also keys magenta pockets the border flood can't reach (e.g. inside a cable loop) and any
dark magenta-tinted shadow: only for renders whose prop has no magenta of its own.

Flood-fills the magenta from the borders (so magenta-ish pixels inside the prop survive),
despills the pink fringe, crops to the prop and downscales to the given height. Needs Pillow.
"""
import sys
from collections import deque

from PIL import Image


def is_bg(p) -> bool:
    r, g, b = p[:3]
    return r > 150 and b > 150 and g < 130 and abs(r - b) < 80


def is_tint(p) -> bool:
    """A magenta-tinted shadow the render painted on the backdrop (dark magenta)."""
    r, g, b = p[:3]
    return r > g + 50 and b > g + 50 and abs(r - b) < 60


def cut(src: str, dst: str, height: int, everywhere: bool = False) -> None:
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)
    q = deque()
    for x in range(w):
        q.append((x, 0)); q.append((x, h - 1))
    for y in range(h):
        q.append((0, y)); q.append((w - 1, y))
    if everywhere:
        q.extend((x, y) for y in range(h) for x in range(w) if is_bg(px[x, y]) or is_tint(px[x, y]))
    while q:
        x, y = q.popleft()
        i = y * w + x
        if seen[i] or not (is_bg(px[x, y]) or (everywhere and is_tint(px[x, y]))):
            continue
        seen[i] = 1
        px[x, y] = (0, 0, 0, 0)
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx]:
                q.append((nx, ny))
    # despill: pixels next to the cut-out lose their pink cast (magenta = r and b over g)
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            edge = any(0 <= x + dx < w and 0 <= y + dy < h and px[x + dx, y + dy][3] == 0
                       for dx in (-2, -1, 0, 1, 2) for dy in (-2, -1, 0, 1, 2))
            if edge and r > g + 40 and b > g + 40:
                m = min(r, b, g + 30)
                px[x, y] = (m, g, m, a)
    im = im.crop(im.getbbox())
    s = height / im.height
    im = im.resize((max(1, round(im.width * s)), height), Image.LANCZOS)
    # hard alpha: pixel art, no half-transparent fringe
    a = im.getchannel("A").point(lambda v: 255 if v >= 128 else 0)
    im.putalpha(a)
    im.save(dst)
    print(dst, im.size)


if __name__ == "__main__":
    cut(sys.argv[1], sys.argv[2], int(sys.argv[3]), len(sys.argv) > 4 and sys.argv[4] == "all")
