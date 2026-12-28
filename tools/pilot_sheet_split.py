"""Split a pilot three-view sheet (front | side | back, 1536 x 1024, two thin divider lines) into three square views
padded in the sheet's own background grey, for Meshy multi-image to 3D (front first).

    python tools/pilot_sheet_split.py <sheet.png> <out_dir> <name> [--gaps]   ->  <out_dir>/<name>_{front,side,back}.png
(--gaps: a sheet without divider lines, cut in the empty background between the figures)
"""
import sys
from pathlib import Path
from PIL import Image

sheet, out, name = Image.open(sys.argv[1]).convert("RGB"), Path(sys.argv[2]), sys.argv[3]
w, h = sheet.size
grey = sheet.convert("L")
bg = sheet.getpixel((8, h // 2))
if "--gaps" in sys.argv:
    # no divider lines (set 3 sheets): cut in the middle of the two widest empty background runs between the figures
    def busy(x):
        return any(sum(abs(a - b) for a, b in zip(sheet.getpixel((x, y)), bg)) > 40 for y in range(0, h, 3))
    runs, x = [], 0
    while x < w:
        if busy(x):
            x += 1
            continue
        x0 = x
        while x < w and not busy(x):
            x += 1
        if x0 > 0 and x < w:
            runs.append((x - x0, (x0 + x) // 2))
    d1, d2 = sorted(c for _, c in sorted(runs, reverse=True)[:2])
else:
    # the divider lines: the brightest columns in the middle thirds (thin and lighter than the background)
    col = [sum(grey.getpixel((x, y)) for y in range(0, h, 4)) for x in range(w)]
    d1 = max(range(w // 4, w // 2 - 40), key=lambda x: col[x])
    d2 = max(range(w // 2 + 100, 3 * w // 4 + 60), key=lambda x: col[x])
out.mkdir(parents=True, exist_ok=True)
for view, (x0, x1) in zip(("front", "side", "back"), ((0, d1 - 3), (d1 + 3, d2 - 3), (d2 + 3, w))):
    panel = sheet.crop((x0, 0, x1, h))
    s = max(panel.size)
    sq = Image.new("RGB", (s, s), bg)
    sq.paste(panel, ((s - panel.width) // 2, (s - panel.height) // 2))
    sq.save(out / f"{name}_{view}.png")
print("dividers", d1, d2)
