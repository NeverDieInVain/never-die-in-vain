# Crude isometric view of the hub relayout plan (base_plan.py's rooms), camera from the south-east as in game:
# north / west walls full height, south / east walls cut to stubs. Draft for the Developer.
import importlib.util, math, os, sys
from PIL import Image, ImageDraw, ImageFont

spec = importlib.util.spec_from_file_location("plan", os.path.join(os.path.dirname(__file__), "base_plan.py"))
out = sys.argv[1]
YAW = math.radians(float(sys.argv[2]) if len(sys.argv) > 2 else 45.0)  # 45 = the game's diagonal; 0 = from due south, north up
sys.argv = [sys.argv[0], os.path.join(os.path.dirname(out) or ".", "_plan_tmp.png")]
plan = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plan)

S = 16
W, H = 1150, 760
CX, CY = 0.0, 0.0
CAM = (math.sin(YAW), math.cos(YAW))  # towards the camera, in plan


def D(x, z):  # depth: larger = nearer the camera
    return x * math.sin(YAW) + z * math.cos(YAW)


def P(x, z, y=0.0):
    return (CX + (x * math.cos(YAW) - z * math.sin(YAW)) * 1.22 * S, CY + D(x, z) * 0.71 * S - y * S)


def shade(c, k):
    c = c.lstrip("#")
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(int(c[i:i + 2], 16) * k))) for i in (0, 2, 4))


pts = [P(x, z) for _, x0, z0, x1, z1, _c in plan.ROOMS for x in (x0, x1) for z in (z0, z1)]
CX = 40 - min(p[0] for p in pts)
CY = 90 - min(p[1] for p in pts)
W = int(max(p[0] for p in pts) - min(p[0] for p in pts) + 80)
H = int(max(p[1] for p in pts) - min(p[1] for p in pts) + 160)
img = Image.new("RGB", (W, H), "#151515")
d = ImageDraw.Draw(img)
f = ImageFont.truetype("arialbd.ttf", 15)
rooms = [r for r in plan.ROOMS]
rooms.append(("", 24, 26, 27, 30, "#e6d8b8"))  # entrance stub

for n, x0, z0, x1, z1, c in rooms:
    d.polygon([P(x0, z0), P(x1, z0), P(x1, z1), P(x0, z1)], fill=c, outline="#333")
for x0, z0, x1, z1 in plan.DOORS:
    d.polygon([P(x0, z0), P(x1, z0), P(x1, z1), P(x0, z1)], fill="#ff8a1e")

items = []  # (depth, kind, data)
for n, x0, z0, x1, z1, c in rooms:
    hi = 4.0 if n.startswith("HANGAR") else 2.2
    lo = 0.35
    wc = "#8a8478" if n.startswith("HANGAR") else "#b8ab92"
    # each wall is full height on the far side of the room, a stub on the side nearest the camera (as in game)
    for a, b, nrm, k in (((x0, z0), (x1, z0), (0, -1), 0.9), ((x0, z0), (x0, z1), (-1, 0), 0.75),
                         ((x0, z1), (x1, z1), (0, 1), 0.6), ((x1, z0), (x1, z1), (1, 0), 0.5)):
        near = nrm[0] * CAM[0] + nrm[1] * CAM[1] > 0.01
        items.append((D((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), "wall", (a, b, lo if near else hi, shade(wc, k))))
# a few big props so the rooms read
BOX = [  # x0, z0, x1, z1, height, colour
    (12, 5, 15, 8, 4.6, "#5d6b55"),  # the TSF in its gantry
    (4.5, 11.5, 6, 13, 1.2, "#7a8a96"), (6.5, 11.5, 8, 13, 1.2, "#7a8a96"), (8.5, 11.5, 10, 13, 1.2, "#7a8a96"),  # sim pods
    (21.6, 2.3, 28.4, 2.6, 1.9, "#2f8a86"),  # the plotter screen
    (19.1, 16.1, 23.2, 16.4, 1.8, "#6b3e1e"), (19.1, 16.1, 19.4, 20.3, 1.8, "#6b3e1e"),  # memorial boards
    (36, 24, 38, 26, 0.8, "#2e6b3a"),  # pool table
    (40, 26, 42, 27, 0.75, "#2e4f8a"),  # ping-pong
    (33, 27.2, 36, 28.2, 0.7, "#7a4a30"),  # sofa
    (21.5, 10.4, 28.5, 10.9, 1.9, "#55705c"),  # lockers
]
for b in BOX:
    items.append((D((b[0] + b[2]) / 2, (b[1] + b[3]) / 2), "box", b))
items.sort(key=lambda t: t[0])


def wall(a, b, h, col):
    q = [P(a[0], a[1]), P(b[0], b[1]), P(b[0], b[1], h), P(a[0], a[1], h)]
    d.polygon(q, fill=col, outline="#222")


for _, k, v in items:
    if k == "wall":
        wall(*v)
    else:
        x0, z0, x1, z1, h, c = v
        wall((x0, z1) if CAM[1] > 0 else (x0, z0), (x1, z1) if CAM[1] > 0 else (x1, z0), h, shade(c, 0.8))
        wall((x1, z0) if CAM[0] > 0 else (x0, z0), (x1, z1) if CAM[0] > 0 else (x0, z1), h, shade(c, 0.6))
        d.polygon([P(x0, z0, h), P(x1, z0, h), P(x1, z1, h), P(x0, z1, h)], fill=c, outline="#222")

for n, x0, z0, x1, z1, c in rooms:
    if n and not n.startswith("BED"):
        lab = "BEDROOM HALL" if n == "CORRIDOR" else n
        cz = 8 if n == "CORRIDOR" else (z0 + z1) / 2
        x, y = P((x0 + x1) / 2, cz)
        d.text((x, y), lab, fill="white", font=f, anchor="mm", stroke_width=3, stroke_fill="black")
d.text(P(34, -1), "BEDROOM WING 1", fill="white", font=f, anchor="mm", stroke_width=3, stroke_fill="black")
d.text(P(34, 8), "BEDROOM WING 2", fill="white", font=f, anchor="mm", stroke_width=3, stroke_fill="black")
d.text(P(25.5, 31), "to the rest of base", fill="#aaa", font=f, anchor="mm")
d.text((20, H - 30), "Crude iso view, camera yaw %d deg (45 = the game's now). Orange = doors." % round(math.degrees(YAW)), fill="#ccc", font=f)
img.save(out)
