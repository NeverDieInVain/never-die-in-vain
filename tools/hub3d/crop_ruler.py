"""Debug: a zoomed crop of an image with a pixel ruler (ticks every 10 px, labels every 50), optional overlays.
usage: crop_ruler.py IMG OUT x0 y0 x1 y1 scale [overlay.json]
overlay.json: {"lines": [[x0,y0,x1,y1,"#rrggbb"], ...], "points": [[x,y,"#rrggbb"], ...]} in image px."""
import sys, json
from PIL import Image, ImageDraw

img, out = sys.argv[1], sys.argv[2]
x0, y0, x1, y1, sc = [int(v) for v in sys.argv[3:8]]
im = Image.open(img).convert("RGB").crop((x0, y0, x1, y1)).resize(((x1 - x0) * sc, (y1 - y0) * sc), Image.NEAREST)
d = ImageDraw.Draw(im)
if len(sys.argv) > 8:
    ov = json.load(open(sys.argv[8]))
    for x_0, y_0, x_1, y_1, c in ov.get("lines", []):
        d.line([((x_0 - x0) * sc, (y_0 - y0) * sc), ((x_1 - x0) * sc, (y_1 - y0) * sc)], fill=c, width=1)
    for x, y, c in ov.get("points", []):
        X, Y = (x - x0) * sc, (y - y0) * sc
        d.ellipse([X - 2, Y - 2, X + 2, Y + 2], outline=c)
for u in range((x0 // 10 + 1) * 10, x1, 10):
    X = (u - x0) * sc
    big = u % 50 == 0
    d.line([(X, 0), (X, 14 if big else 6)], fill=(255, 40, 40) if big else (255, 255, 0))
    if big:
        d.text((X + 2, 14), str(u), fill=(255, 80, 80))
for v in range((y0 // 10 + 1) * 10, y1, 10):
    Y = (v - y0) * sc
    big = v % 50 == 0
    d.line([(0, Y), (14 if big else 6, Y)], fill=(255, 40, 40) if big else (255, 255, 0))
    if big:
        d.text((16, Y + 2), str(v), fill=(255, 80, 80))
im.save(out)
