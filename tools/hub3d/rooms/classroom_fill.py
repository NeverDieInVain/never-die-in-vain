"""CLASSROOM shell repairs from the room's own pixels (after shell_gpt.py apply; marks the windows accepted):

  * the wall-hung pieces on the north wall (w07 the poster and the clock, w08 the crest): GPT re-styled the wall round
    them (drift 12..22 levels, lighter blocks). Each wall is a plain panel there, so every hole pixel is copied from
    the same column further down (the plain wall between the piece and the lamp / lectern below).
  * the four double desks (w03..w06): GPT's floor came out with slanted and broken seams. The painting's floor is an
    exact grid (135 x 74 px tiles: classroom_cam.py), so every floor hole pixel takes the pixel a whole number of tiles
    away (nearest first, same row preferred) that is plain floor: not in any hole, inside the floor.
Writes src/shell_gpt.png and src/shell_gpt_report.json.
usage: HUB3D_ROOM=classroom python tools/hub3d/rooms/classroom_fill.py"""
import json, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C

OUT = os.path.join(C.SRC, "shell_gpt")
wins = json.load(open(os.path.join(OUT, "windows.json")))
p = os.path.join(C.SRC, "shell_gpt.png")
G = np.asarray(Image.open(p).convert("RGB")).copy()
T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
HOLES = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0
rep_p = os.path.join(C.SRC, "shell_gpt_report.json")
rep = json.load(open(rep_p))


def win_holes(n):
    w = wins[n]
    h = np.asarray(Image.open(os.path.join(OUT, "w%02d_holes.png" % n))) > 0
    ys, xs = np.nonzero(h)
    return ys + w["y"], xs + w["x"]


# the wall pieces: copied from lower down the same column
for n, down, band in [(7, 80, 110), (8, 48, 0)]:  # (band: the lit band along the wall's top, ending at that row:
    ys, xs = win_holes(n)                         #  its rows are copied along the row from the nearest clean column)
    assert ys.max() + down < 290, "not a north-wall piece"
    G[ys, xs] = T[ys + down, xs]
    for y, x in zip(ys[ys < band], xs[ys < band]):
        for d in sorted(range(-150, 151), key=abs)[1:]:
            if 1100 <= x + d <= 1255 and not HOLES[y, x + d]:
                G[y, x] = T[y, x + d]
                break
    rep["w%02d" % n] = {"filled": "from the wall %d px below (classroom_fill.py)" % down, "accepted": True}
    print("w%02d: %d px from %d px below" % (n, len(ys), down))

# the desks: whole tiles away
FLOOR = np.zeros(HOLES.shape, bool)
FLOOR[400:850, 300:1250] = True
clean = FLOOR & ~HOLES
shifts = sorted([(k * 135, j * 74) for k in range(-4, 5) for j in range(-3, 4) if (k, j) != (0, 0)],
                key=lambda s: (abs(s[1]) * 3 + abs(s[0]), s))  # (same row first: the lamps light the floor by row)
for n in (3, 4, 5, 6):
    ys, xs = win_holes(n)
    on = FLOOR[ys, xs]
    ys, xs = ys[on], xs[on]
    done = np.zeros(len(ys), bool)
    for sx, sy in shifts:
        y2, x2 = ys + sy, xs + sx
        ok = ~done & (y2 >= 0) & (y2 < G.shape[0]) & (x2 >= 0) & (x2 < G.shape[1])
        ok[ok] &= clean[y2[ok], x2[ok]]
        G[ys[ok], xs[ok]] = T[y2[ok], x2[ok]]
        done |= ok
    assert done.all(), "a floor pixel with no clean tile"
    rep["w%02d" % n] = dict(rep.get("w%02d" % n, {}), filled="floor from whole tiles away (classroom_fill.py)", accepted=True)
    print("w%02d: %d floor px from whole tiles away" % (n, len(ys)))
Image.fromarray(G).save(p)
json.dump(rep, open(rep_p, "w"), indent=1)
