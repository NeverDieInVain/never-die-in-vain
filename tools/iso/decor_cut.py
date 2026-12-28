"""ROOM DECOR (2026-10-29, the Developer: "decorate the room a bit more so it's not so sparse"): Sunburst's sheets of
wall fittings and floor details (docs/art/iso_style/decor/*_sheet.png, items on flat magenta in a grid) cut into one
texture each, sized to the kit's density (64 texels a metre) at each item's real width and cut to its own colours
(kit_tex.snap), hard alpha. data/iso_rooms/<room>.json "decals" place them (scripts/iso_room.gd).

  python tools/iso/decor_cut.py   -> assets/iso/decor/<name>.png
"""
import os, sys
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit_tex import snap, PX_PER_M  # noqa: E402

SRC = os.path.join(ROOT, "docs", "art", "iso_style", "decor")
OUT = os.path.join(ROOT, "assets", "iso", "decor")
## sheet: (columns, rows, [(name, width in metres, "ghost" = a faint flat mark) ...] row by row)
SHEETS = {
    "wall_sheet": (5, 2, [("lamp", 0.2, False), ("lamp_b", 0.2, False), ("vent", 0.45, False), ("noticeboard", 0.95, False),
                          ("clock", 0.34, False), ("extinguisher", 0.32, False), ("intercom", 0.18, False), ("crest", 0.5, False),
                          ("poster", 0.62, False), ("pipes", 1.1, False)]),
    "floor_sheet": (4, 2, [("grate", 0.55, False), ("grate_long", 1.0, False), ("hatch", 0.62, False), ("hazard_tape", 1.0, False),
                           ("cables", 0.7, False), ("stain", 0.9, True), ("floor_panel", 0.62, False), ("scuffs", 0.8, True)]),
    # (2026-10-29: the other rooms' walls: classroom, rec room, washroom, corridor, office, hangar)
    "wall2_sheet": (5, 3, [("chalkboard", 1.8, False), ("worldmap", 1.2, False), ("window", 1.1, False), ("dartboard", 0.5, False),
                           ("menuboard", 0.75, False), ("mirror", 0.55, False), ("towel_hooks", 0.6, False), ("nameplate", 0.32, False),
                           ("squad_photo", 0.62, False), ("certificate", 0.42, False), ("hazard_sign", 1.2, False), ("number_03", 2.2, False),
                           ("phone", 0.22, False), ("medals", 0.6, False), ("radar_screen", 0.75, False)]),
    # (2026-10-29: the hangar made a hangar, the rec room's rug; the poster left out: too like a real robot show's)
    "hangar_sheet": (5, 2, [("shutter", 6.4, False), ("floodlight", 0.7, False), ("pegboard", 1.3, False), ("fusebox", 0.7, False),
                            ("pipes_tall", 0.9, False), ("hazard_band", 2.0, False), ("chevron", 1.3, False), ("oil", 1.3, True),
                            ("rug", 2.8, False), (None, 0, False)]),
}


def is_bg(c):
    r, g, b = c[:3]
    return r > 170 and b > 170 and g < 120  # (magenta, and the pink haze the model left round soft items)


## sheets whose items don't keep to the grid (the shutter spills into the next column): cut by each item's own outline,
## row by row, left to right
BLOBS = ("hangar_sheet",)


def blobs(im, rows):
    import numpy as np
    from scipy import ndimage
    a = np.asarray(im.convert("RGB")).astype(int)
    fg = ~((a[..., 0] > 170) & (a[..., 2] > 170) & (a[..., 1] < 120))
    lab, n = ndimage.label(ndimage.binary_dilation(fg, iterations=22))
    sl = [s for s in ndimage.find_objects(lab) if (s[0].stop - s[0].start) * (s[1].stop - s[1].start) > 900]
    rh = im.height / rows
    sl.sort(key=lambda s: (int(((s[0].start + s[0].stop) / 2) // rh), s[1].start))
    return [(s[1].start, s[0].start, s[1].stop, s[0].stop) for s in sl]


def main():
    os.makedirs(OUT, exist_ok=True)
    for sheet, (cols, rows, items) in SHEETS.items():
        im = Image.open(os.path.join(SRC, sheet + ".png")).convert("RGBA")
        cw, ch = im.width / cols, im.height / rows
        boxes = blobs(im, rows) if sheet in BLOBS else None
        for i, (name, w_m, ghost) in enumerate(items):
            if name is None:
                continue
            if boxes:
                cell = im.crop(boxes[i])
            else:
                cell = im.crop((int((i % cols) * cw), int((i // cols) * ch), int((i % cols + 1) * cw), int((i // cols + 1) * ch)))
            px = cell.load()
            for y in range(cell.height):
                for x in range(cell.width):
                    c = px[x, y]
                    if is_bg(c):
                        px[x, y] = (0, 0, 0, 0)
                    elif ghost:  # (soft marks: one flat dark grey, see-through: they darken the floor, no pink)
                        px[x, y] = (38, 40, 45, 255)
            cell = cell.crop(cell.getbbox())
            w = max(2, round(w_m * PX_PER_M))
            h = max(2, round(w * cell.height / cell.width))
            small = cell.resize((w, h), Image.BOX)
            a = small.getchannel("A").point(lambda v: 255 if v >= 110 else 0)
            out = snap(small.convert("RGB").convert("RGBA"), 12 if not ghost else 2)
            out.putalpha(a if not ghost else a.point(lambda v: 70 if v else 0))
            out.save(os.path.join(OUT, name + ".png"))
            print(name, out.size)


if __name__ == "__main__":
    main()
