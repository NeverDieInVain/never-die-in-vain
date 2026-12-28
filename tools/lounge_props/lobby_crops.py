"""Debug crops of the lobby's junctions: python tools/lounge_props/lobby_crops.py OUTDIR [scale]"""
import os
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.dirname(__file__))
import lobby  # noqa: E402

CROPS = {
    "j_dorm_hub": (-200, 280, 340, 900),
    "j_hub_rec": (1240, 340, 1720, 900),
    "j_rec_hall": (2580, 380, 3060, 860),
    "j_bath_dorm": (-1720, 400, -1240, 860),
    "j_rec_south": (1900, 850, 2300, 1100),
    "j_hall_south": (3150, 850, 3600, 1100),
    "hub_nw": (0, 280, 340, 560),
}

if __name__ == "__main__":
    out = sys.argv[1]
    s = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    im = Image.open(os.path.join(ROOT, "assets", "lounge", "lobby.png"))
    want = sys.argv[3:] or list(CROPS)
    for k in want:
        x0, y0, x1, y1 = CROPS[k]
        c = im.crop((x0 - lobby.ORIGIN[0], y0 - lobby.ORIGIN[1], x1 - lobby.ORIGIN[0], y1 - lobby.ORIGIN[1]))
        if s != 1:
            c = c.resize((c.width * s, c.height * s), Image.NEAREST)
        c.save(os.path.join(out, k + ".png"))
