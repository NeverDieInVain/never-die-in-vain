# Top-down plan of the hub relayout (the Developer's sketch 2026-10-30 + GPT's tweaks), in metres. Draft for review.
from PIL import Image, ImageDraw, ImageFont
import sys

S = 20  # px per metre
OX, OZ = 2, 6  # world origin offset (m) so negative z fits
W, H = 52, 40

ROOMS = [  # name, x0, z0, x1, z1, fill
    ("HANGAR + SIM PODS", 3, 2, 21, 16, "#c9c4b8"),
    ("MISSION BRIEFING", 21, 2, 29, 10, "#b9c8d6"),
    ("READY ROOM", 21, 10, 29, 16, "#b9d6c0"),
    ("CENTRAL LOBBY", 19, 16, 32, 26, "#e6d8b8"),
    ("CLASSROOM", 9, 16, 19, 23, "#d6cdb9"),
    ("OFFICE", 11, 23, 19, 29, "#d6cdb9"),
    ("REC ROOM", 32, 21, 44, 29, "#e3c4a8"),
    ("SHOWERS / WC", 32, 15, 41, 21, "#bcd9da"),
    ("CORRIDOR", 29, -4, 32, 16, "#d0d0d0"),
    ("", 32, 3, 48, 6, "#d0d0d0"),  # wing 1 corridor
    ("", 32, 12, 48, 15, "#d0d0d0"),  # wing 2 corridor
]
for i in range(4):
    ROOMS.append(("BED %d" % (i + 1), 32 + i * 4, -3, 36 + i * 4, 3, "#e8e0d0"))
    ROOMS.append(("BED %d" % (i + 5), 32 + i * 4, 6, 36 + i * 4, 12, "#e8e0d0"))

DOORS = [  # x0, z0, x1, z1 (thin rects on walls)
    (23.5, 9.8, 26.5, 10.2),  # ready -> briefing
    (20.8, 11.5, 21.2, 14.5),  # ready -> hangar (3 m)
    (23.5, 15.8, 26.5, 16.2),  # lobby -> ready
    (29.3, 15.8, 31.7, 16.2),  # lobby -> bedroom corridor (threshold door)
    (18.8, 20.5, 19.2, 22.0),  # classroom
    (18.8, 24.0, 19.2, 25.5),  # office
    (31.8, 22.5, 32.2, 25.0),  # rec
    (31.8, 17.5, 32.2, 18.8),  # showers (lobby)
    (37.0, 14.8, 38.5, 15.2),  # showers back door from wing 2
    (24.0, 25.8, 27.0, 26.2),  # south entrance
    (31.8, 3.4, 32.2, 5.6), (31.8, 12.4, 32.2, 14.6),  # wings
]
for i in range(4):
    DOORS.append((33.2 + i * 4, 2.8, 34.8 + i * 4, 3.2))
    DOORS.append((33.2 + i * 4, 11.8, 34.8 + i * 4, 12.2))


def P(x, z):
    return (int((x + OX) * S), int((z + OZ) * S))


img = Image.new("RGB", (W * S, H * S), "white")
d = ImageDraw.Draw(img)
try:
    f = ImageFont.truetype("arialbd.ttf", 15)
    fs = ImageFont.truetype("arial.ttf", 12)
except OSError:
    f = fs = ImageFont.load_default()
# 1 m grid
for x in range(-OX, W - OX):
    d.line([P(x, -OZ), P(x, H - OZ)], fill="#f0f0f0")
for z in range(-OZ, H - OZ):
    d.line([P(-OX, z), P(W - OX, z)], fill="#f0f0f0")
# rest of base strip
d.rectangle([P(6, 30), P(46, 33)], outline="#999", width=2)
d.text(P(18, 30.8), "REST OF BASE (not built yet)", fill="#999", font=f)
d.rectangle([P(24, 26), P(27, 30)], fill="#e6d8b8", outline="black", width=2)
for n, x0, z0, x1, z1, c in ROOMS:
    d.rectangle([P(x0, z0), P(x1, z1)], fill=c, outline="black", width=3)
    if n:
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        big = n.startswith("BED") is False
        label = n if not big else "%s\n%g x %g m" % (n, x1 - x0, z1 - z0)
        if n == "CORRIDOR":
            d.multiline_text(P(cx, 7.5), "BED-\nROOM\nHALL\n3 m", fill="black", font=fs, anchor="mm", align="center")
            continue
        d.multiline_text(P(cx, cz), label, fill="black", font=f if big else fs, anchor="mm", align="center")
# sim bay, mech, memorial, lane
d.rectangle([P(4, 11), P(10, 15)], outline="#c06000", width=2)
d.text(P(7, 13), "sim bay\n3 pods + console", fill="#c06000", font=fs, anchor="mm", align="center")
d.rectangle([P(11, 4), P(16, 9)], outline="#555", width=2)
d.text(P(13.5, 6.5), "TSF\ngantry", fill="#555", font=fs, anchor="mm", align="center")
d.rectangle([P(19.1, 16.1), P(19.8, 20.3)], fill="#6b3e1e")  # west wall (name boards)
d.rectangle([P(19.1, 16.1), P(23.2, 16.8)], fill="#6b3e1e")  # north wall, left of the ready door
d.polygon([P(19.8, 16.8), P(21.2, 16.8), P(19.8, 18.2)], fill="#d8a040")  # candle table in the corner
d.text(P(20.3, 19.2), "memorial\ncorner", fill="#6b3e1e", font=fs, anchor="lm")
d.line([P(25.5, 26), P(25.5, 16)], fill="#c06000", width=2)
d.text(P(25.8, 23.5), "open lane", fill="#c06000", font=fs, anchor="lm")
for x0, z0, x1, z1 in DOORS:
    d.rectangle([P(x0, z0), P(x1, z1)], fill="#ff8a1e", outline="#c05000")
d.text(P(-1.5, 34), "1 grid square = 1 m.  Orange = doors.  North is up.", fill="black", font=fs)
img.save(sys.argv[1])
