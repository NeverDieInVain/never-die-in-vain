"""THE AUDIT'S LESSER TEXTURE FAULTS (docs/lobby_audit/AUDIT.md section 3; the Developer 2026-11-30: "all the assets and
textures need checking and probably redoing"). Run again any time: each step leaves a finished file alone.

  python tools/iso/texture_fixes.py

  * the floor's oil, stain and scuff decals were smooth blots on a pixel floor: their soft alpha is cut to four hard
    steps on a 2 px grid (the original kept beside it as <name>_soft.png the first time);
  * the hangar's floor stamp (tyre arcs, splats) repeated plainly every 2 m, every slab laid the same way round: each
    slab of hangar.json turned a quarter-turn at random about its own middle (seeded: the same every run);
  * the bedroom corridors' walls banded a shade lighter and darker each metre ("vary" 0.07): 0.025 there.
"""
import json, os, random
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DECOR = os.path.join(ROOT, "assets", "iso", "decor")
ROOMS = os.path.join(ROOT, "data", "iso_rooms")

for name in ("oil", "stain", "scuffs"):
    src = os.path.join(DECOR, name + ".png")
    soft = os.path.join(DECOR, name + "_soft.png")
    if os.path.exists(soft):
        continue
    im = Image.open(src).convert("RGBA")
    im.save(soft)
    w, h = im.size
    small = im.resize((max(1, w // 2), max(1, h // 2)), Image.BOX)
    px = small.load()
    for y in range(small.size[1]):
        for x in range(small.size[0]):
            r, g, b, a = px[x, y]
            a = (0, 70, 130, 190)[min(3, a * 4 // 256)] if a < 250 else 255
            px[x, y] = (r // 12 * 12, g // 12 * 12, b // 12 * 12, a)
    small.resize((w, h), Image.NEAREST).save(src)
    print("hard-edged", name)


def save(n, d):
    p = os.path.join(ROOMS, n + ".json")
    json.dump(d, open(p + ".tmp", "w"), indent=1)
    os.replace(p + ".tmp", p)


hg = json.load(open(os.path.join(ROOMS, "hangar.json")))
if not hg.get("floor_turned"):
    rng = random.Random(3)
    off = {0: (0, 0), 90: (0, 2), 180: (2, 2), 270: (2, 0)}  # a slab's corner from its low corner, by its yaw
    for p in hg["pieces"]:
        if not p["p"].startswith("floor_hangar"):
            continue
        yaw = int(round(float(p.get("yaw", 0)))) % 360
        # (IsoRoom turns a piece about its origin: at yaw 90 it lies from x..x+2, z-2..z, and so on round)
        lo = {0: (p["at"][0], p["at"][1]), 90: (p["at"][0], p["at"][1] - 2), 180: (p["at"][0] - 2, p["at"][1] - 2),
              270: (p["at"][0] - 2, p["at"][1])}[yaw]
        new = rng.choice((0, 90, 180, 270))
        p["yaw"] = new
        p["at"] = [lo[0] + off[new][0], lo[1] + off[new][1]]
    hg["floor_turned"] = True
    save("hangar", hg)
    print("hangar floor slabs turned")

for n in ("bedhall", "wing1", "wing2"):
    d = json.load(open(os.path.join(ROOMS, n + ".json")))
    if float(d.get("vary", 0)) > 0.025:
        d["vary"] = 0.025
        save(n, d)
        print("less banding:", n)
