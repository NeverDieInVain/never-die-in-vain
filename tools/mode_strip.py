"""The HUD mode figure's poses as one strip, offline (no window needed).

    python tools/mode_strip.py <dump.json> <out.png> [background.png]

<dump.json> comes from a headless run with --modefig-bench --modefig-dump=<dump.json>
(scripts/mode_figure.gd _dump): each state's settled picture as the draw data the HUD hands the
renderer (the triangle list, the backdrop lines, the dust rings). Drawn here the same way - the panel,
the frame and its corner ticks, the lines, the triangles back to front, the caption - at 4x and
scaled down. [background.png]: a game frame to put behind each tile (else a plain dark sky).
"""
import json
import sys

from PIL import Image, ImageDraw, ImageFont

SS = 4  # supersampling
PANEL = (0.02, 0.06, 0.1, 0.62)


def rgba(c, a=None):
    return tuple(int(round(max(0.0, min(1.0, v)) * 255)) for v in (c[0], c[1], c[2], c[3] if a is None else a))


def over(base, draw_fn):
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer))
    return Image.alpha_composite(base, layer)


def tile(st, bg):
    s = int(st["size"])
    S = s * SS
    col = st["col"]
    img = (bg.resize((S, S)) if bg else Image.new("RGBA", (S, S), (58, 66, 78, 255))).convert("RGBA")
    img = over(img, lambda d: d.rectangle([0, 0, S, S], fill=rgba(PANEL)))
    img = over(img, lambda d: d.rectangle([0, 0, S - 1, S - 1], outline=rgba(col, 0.45), width=SS))
    cl = 9.0 * 1.5 * SS

    def corners(d):
        for cx, cy in [(0, 0), (S, 0), (0, S), (S, S)]:
            dx = cl if cx == 0 else -cl
            dy = cl if cy == 0 else -cl
            d.line([cx, cy, cx + dx, cy], fill=rgba(col, 1.0), width=2 * SS)
            d.line([cx, cy, cx, cy + dy], fill=rgba(col, 1.0), width=2 * SS)
    img = over(img, corners)

    def lines(d):
        for a, b, c in st["lines"]:
            d.line([a[0] * SS, a[1] * SS, b[0] * SS, b[1] * SS], fill=rgba(c), width=SS)
        for c, r, cc in st["dust"]:
            d.ellipse([(c[0] - r) * SS, (c[1] - r) * SS, (c[0] + r) * SS, (c[1] + r) * SS], outline=rgba(cc), width=SS)
    img = over(img, lines)
    # Triangles in order (each rim, then its fill: painter's order, as the HUD's one draw call).
    for tri, c in st["tris"]:
        if c[3] <= 0.0:
            continue
        pts = [(p[0] * SS, p[1] * SS) for p in tri]
        img = over(img, lambda d: d.polygon(pts, fill=rgba(c)))
    try:
        font = ImageFont.truetype("bahnschrift.ttf", int(round(11 * 1.5)) * SS)
    except OSError:
        font = ImageFont.load_default()
    cap = st["caption"]
    tw = font.getlength(cap)
    img = over(img, lambda d: d.text(((S - tw) / 2, S - 5 * 1.5 * SS), cap, font=font, fill=rgba(col, 1.0), anchor="ls"))
    return img.resize((s, s), Image.LANCZOS)


def main():
    data = json.load(open(sys.argv[1], encoding="utf-8"))
    bg = Image.open(sys.argv[3]) if len(sys.argv) > 3 else None
    tiles = [tile(st, bg) for st in data]
    gap = 4
    w = sum(t.width for t in tiles) + gap * (len(tiles) - 1)
    strip = Image.new("RGBA", (w, tiles[0].height), (0, 0, 0, 255))
    x = 0
    for t in tiles:
        strip.paste(t, (x, 0))
        x += t.width + gap
    strip.convert("RGB").save(sys.argv[2])
    print("%d poses -> %s" % (len(tiles), sys.argv[2]))


if __name__ == "__main__":
    main()
