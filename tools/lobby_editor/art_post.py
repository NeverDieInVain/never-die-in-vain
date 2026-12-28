"""Lettering for a lobby room render (tools/blender/lobby_room.py): every sign's text drawn crisp, on the art-pixel grid.

usage: python tools/lobby_editor/art_post.py <room.json> <render.png> [scale] [pix]

3D text turns to mush at this size, so the render carries only the sign plates; here each wall / hanging sign gets its
lit lettering and each floor sign its painted name, placed from the same room file (a sign's rect is already in
picture coordinates: world x, and y - height). Text is drawn at 1 / pix resolution and scaled up with hard pixels,
like the rest of the art. Writes the render's path; the unlettered render is kept beside it as <name>.base.png.
"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

FONT = "C:/Windows/Fonts/arialbd.ttf"  # (bahnschrift's O reads as D at these sizes)


def main():
    room, png = sys.argv[1], sys.argv[2]
    scale = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
    pix = int(sys.argv[4]) if len(sys.argv) > 4 else 2
    d = json.load(open(room, encoding="utf-8"))
    base = png[:-4] + ".base.png"  # (the unlettered render, kept so the lettering can be redone without re-rendering)
    if not os.path.exists(base) or os.path.getmtime(png) > os.path.getmtime(base) + 1:  # (a fresh render)
        Image.open(png).save(base)
    im = Image.open(base).convert("RGBA")
    X0, Y0 = d["image"][0], d["image"][1]
    k = scale / pix  # world px -> lettering-layer px
    layer = Image.new("RGBA", (im.width // pix, im.height // pix), (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer)
    dr.fontmode = "1"  # (no anti-aliasing: hard pixels)
    for sg in d.get("signs", []):
        r, t = sg["rect"], sg.get("text", "")
        if not t:
            continue
        col = tuple(int(sg.get("colour", "#ffffff")[i:i + 2], 16) for i in (1, 3, 5))
        x, y, w, h = (r[0] - X0) * k, (r[1] - Y0) * k, r[2] * k, r[3] * k
        size = max(6, int(h * 0.72))
        f = ImageFont.truetype(FONT, size)
        while f.getlength(t) > w * 0.92 and size > 6:
            size -= 1
            f = ImageFont.truetype(FONT, size)
        cx, cy = x + w / 2, y + h / 2
        if sg.get("kind") == "floor":  # painted on the floor: the colour, a little worn
            dr.text((cx, cy), t, font=f, fill=(*col, 200), anchor="mm")
        else:  # lit lettering on its plate, with a faint glow
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                dr.text((cx + dx, cy + dy), t, font=f, fill=(*col, 60), anchor="mm")
            dr.text((cx, cy), t, font=f, fill=(*col, 255), anchor="mm")
    layer = layer.resize((layer.width * pix, layer.height * pix), Image.NEAREST)
    im.alpha_composite(layer.crop((0, 0, im.width, im.height)) if layer.size != im.size else layer)
    im.convert("RGB").save(png)
    import time
    t = time.time()
    os.utime(base, (t, t)); os.utime(png, (t, t))  # (same stamp: only a new render makes the picture newer than its base)
    print("lettered", png)


if __name__ == "__main__":
    main()
