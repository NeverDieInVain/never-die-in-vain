"""The game's icon: assets/ui/icon.png (512) and assets/ui/icon.ico (16..256) from tools/icon/emblem_1024.png.

  python tools/icon/make_icon.py

The emblem is the base's own (assets/iso/tex/emblem.png), redrawn large by GPT (2026-12-12). At 16-24 px the three
stars turn to specks, so those sizes leave them out and show the sword and wings larger. Sizes under 256 are stored
as plain bitmaps (every Windows version and Godot read them), 256 as PNG. Used by: export_presets.cfg
(application/icon: NDIV.exe), project.godot (the window and the taskbar), the Play shortcut.
"""
import io, os, struct
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "tools", "icon", "emblem_1024.png")
OUT = os.path.join(ROOT, "assets", "ui")
SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]


def no_stars(im):
    im = im.copy()
    d = ImageDraw.Draw(im)
    for box in ((250, 105, 398, 258), (430, 45, 594, 212), (628, 105, 776, 258)):
        d.rectangle(box, fill=(22, 4, 6))
    return im.crop((52, 112, 972, 1024)).resize((920, 920), Image.LANCZOS)


def frame(im, bare, s):
    r = (bare if s <= 24 else im).resize((s, s), Image.LANCZOS)
    if s <= 48:
        r = ImageEnhance.Brightness(r).enhance(1.12).filter(ImageFilter.UnsharpMask(0.6, 80, 0))
    return r.convert("RGBA")


def entry(im):
    s = im.width
    if s >= 256:
        b = io.BytesIO()
        im.save(b, "PNG")
        return b.getvalue()
    r, g, b, a = im.split()
    px = Image.merge("RGBA", (b, g, r, a)).transpose(Image.FLIP_TOP_BOTTOM).tobytes()
    mask = bytes(((s + 31) // 32) * 4 * s)  # (all opaque)
    return struct.pack("<IiiHHIIiiII", 40, s, s * 2, 1, 32, 0, len(px) + len(mask), 0, 0, 0, 0) + px + mask


def main():
    im = Image.open(SRC).convert("RGB")
    bare = no_stars(im)
    data = [entry(frame(im, bare, s)) for s in SIZES]
    head, at = struct.pack("<HHH", 0, 1, len(SIZES)), 6 + 16 * len(SIZES)
    for s, d in zip(SIZES, data):
        head += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(d), at)
        at += len(d)
    with open(os.path.join(OUT, "icon.ico"), "wb") as f:
        f.write(head + b"".join(data))
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "icon.png"), optimize=True)


if __name__ == "__main__":
    main()
