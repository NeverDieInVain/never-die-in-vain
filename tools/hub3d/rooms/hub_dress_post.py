"""The hub's dressing, finished for the game (after tools/hub3d/dress.py apply / finish; rooms/hub_dress.json).

The hub's picture (assets/lounge/hub_dressed.png, the lounge's `tex` in --lobby2d and what the 3D room reproduces) is
the painted room WITHOUT its two free-standing sprites: the game draws the PEEPMASTER and the JUKEBOX over it as
y-sorted sprites (lobby.json "sprites"; tools/hub3d/target.py composites them back for the 3D build). dress.py works in
the target's space (sprites in), so:

  picture   the dressed picture where the dressing changed it (the new props' regions, the removed props' old places),
            the old painting (hub.png: no sprites) everywhere else; under the new jukebox's own pixels, the bare room
            (the undressed build's clean shell), so the sprite alone carries it
  sprite    the new jukebox's own pixels cut from the dressed picture -> assets/lounge/hub_props/jukebox.png, its
            lobby.json sprite entry (`at` = its feet, `h`) updated
  lobby     the gameplay hookups from the new models' solids (src/dress/new_solids.json), in lobby.json:
            POOL (its footprint on the floor), the six pool `stands` (cue spots) round it, the cue room `keep_clear`
            (84 px walkways), TV (the panel's picture: the TV glow and the TV seats' facing), tv_at, JUKEBOX (its
            footprint) and the JUKEBOX use point in front of it

usage: HUB3D_ROOM=hub python tools/hub3d/rooms/hub_dress_post.py picture|lobby
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import hubcam as C

DD = os.path.join(C.SRC, "dress")
DC = json.load(open(os.path.join(HERE, "hub_dress.json")))
NAMES = [it["name"] for it in DC["new"]]
OLD_PICTURE = os.path.join(C.ROOT, "assets", "lounge", "hub.png")    # the undressed painting (no sprites)
JUKE_PNG = os.path.join(C.ROOT, "assets", "lounge", "hub_props", "jukebox.png")
L = lambda p, m="RGB": np.asarray(Image.open(p).convert(m))


def region(ids, sel=None):
    """dress.py's paint region: the props' visible pixels grown 3 px plus their shadow ring (10 round, 16 down)."""
    m = (ids > 0) if sel is None else np.isin(ids, sel)
    m8 = m.astype(np.uint8)
    g = cv2.dilate(m8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (21, 21)))
    dn = np.zeros_like(g)
    dn[16:] = g[:-16]
    return (g | dn | cv2.dilate(m8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))).astype(bool)


def picture():
    ids = L(os.path.join(DD, "new_ids.png"), "L")
    dressed = L(os.path.join(DD, "dressed.png")).copy()
    base = L(os.path.join(DD, "base.png"))
    before = L(os.path.join(DD, "orig", "target.png"))
    old = L(OLD_PICTURE)
    jk = NAMES.index("jukebox") + 1
    # the new jukebox's own pixels: its silhouette (and GPT's outline round it) where the paint isn't the bare room
    # (GPT paints it a little taller than the clay: its own pixels are those in its paint region that differ from the
    #  bare room by more than a shadow would - a shadow only darkens, every channel by about the same ratio)
    D, Bf = dressed.astype(float), base.astype(float)
    ratio = (D + 4) / (Bf + 4)
    shadow_like = (ratio.max(2) < 0.97) & (ratio.max(2) - ratio.min(2) < 0.1)
    own = region(ids, [jk]) & (np.abs(D - Bf).max(2) > 14) & ~shadow_like
    own = cv2.morphologyEx(own.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
    n, lab, st, _ = cv2.connectedComponentsWithStats(own, connectivity=8)
    own = lab == (1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA])))       # (the jukebox: its one big piece)
    own = cv2.morphologyEx(own.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)).astype(bool)
    hole = ~own.copy()                                                    # (fill its inside: a dark grille stays its)
    ff = hole.astype(np.uint8)
    cv2.floodFill(ff, None, (0, 0), 0)
    own |= ff.astype(bool)
    edge = (np.abs(D - Bf).max(2) > 8) & ~shadow_like   # (its dark outline, thinner than the pieces kept above)
    for _ in range(2):
        own |= cv2.dilate(own.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & edge
    ys, xs = np.nonzero(own)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    spr = np.zeros((y1 - y0, x1 - x0, 4), np.uint8)
    spr[..., :3] = dressed[y0:y1, x0:x1]
    spr[..., 3] = own[y0:y1, x0:x1] * 255
    Image.fromarray(spr).save(JUKE_PNG)
    # the picture: the dressing where it changed the room, the old painting elsewhere
    changed = region(ids) | (np.abs(base.astype(int) - before.astype(int)).max(2) > 4)
    changed = cv2.dilate(changed.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    pic = np.where(changed[..., None], dressed, old)
    shell = L(os.path.join(DD, "orig", "shell.png"))
    pic[own] = shell[own]                      # (under the jukebox sprite: the bare room, the undressed build's clean shell)
    # (the PEEPMASTER sprite stays a sprite: wherever the dressing didn't reach, the picture is hub.png's own)
    Image.fromarray(pic.astype(np.uint8)).save(os.path.join(C.ROOT, DC["picture"]))
    lay = json.load(open(C.LAYOUT_FILE))
    w, h = x1 - x0, y1 - y0
    for sp in lay["sprites"]:
        if sp["label"] == "JUKEBOX":
            sp["h"] = int(h)
            sp["at"] = [float(x0 + w / 2.0), float(y1)]  # (target.py: left = ceil(at.x - w/2 - 0.5) = x0; top = at.y - h)
    json.dump(lay, open(C.LAYOUT_FILE, "w"), indent=1)
    print("picture -> %s (%d px from the dressing); jukebox sprite %dx%d at %s" % (DC["picture"], int(changed.sum()), w, h, (x0, y0)))


def _rect(pts):
    x0, y0 = np.floor(pts.min(0))
    x1, y1 = np.ceil(pts.max(0))
    return [float(x0), float(y0), float(x1 - x0), float(y1 - y0)]


def lobby():
    sol = json.load(open(os.path.join(DD, "new_solids.json")))
    lay = json.load(open(C.LAYOUT_FILE))
    foot = lambda n: C.project(np.array(sol[n])[:4])          # (bottom corners: the footprint on the floor)
    allc = lambda n: C.project(np.array(sol[n]))
    pool = _rect(foot("pool_table"))
    tv = _rect(allc("tv"))
    juke = _rect(foot("jukebox"))
    for pr in lay["props"]:
        if pr["label"] == "POOL":
            pr["rect"] = pr["coll"] = pool
        elif pr["label"] == "TV":
            pr["rect"] = pr["coll"] = tv
        elif pr["label"] == "JUKEBOX":
            pr["rect"] = pr["coll"] = juke
    x, y, w, h = pool
    cx, cy = x + w / 2, y + h / 2
    dx = round(w * 0.23)
    # the cue spots: two along each long side, one at each end (the old table's offsets: 18.5 px off the long rails,
    # 25.5 off the ends)
    lay["stands"] = [s for s in lay["stands"] if s.get("kind") != "pool"] + [
        {"at": [cx - dx, y - 18.5], "kind": "pool"}, {"at": [cx + dx, y - 18.5], "kind": "pool"},
        {"at": [cx - dx, y + h + 18.5], "kind": "pool"}, {"at": [cx + dx, y + h + 18.5], "kind": "pool"},
        {"at": [x - 25.5, cy], "kind": "pool"}, {"at": [x + w + 25.5, cy], "kind": "pool"}]
    for kc in lay["keep_clear"]:
        if kc["label"].startswith("POOL"):
            kc["rect"] = [x - 74.0, y - 78.5, w + 148, h + 157]  # (74 px each side: clear of the SE plant)
    lay["tv_at"] = [tv[0] + tv[2], tv[1] + tv[3] / 2]
    jx, jy, jw, jh = juke
    for u in lay["uses"]:
        if u["label"] == "JUKEBOX":
            u["at"] = [round(jx - 22.0), round(jy + jh * 0.5)]
    json.dump(lay, open(C.LAYOUT_FILE, "w"), indent=1)
    print("lobby.json: POOL %s, TV %s, JUKEBOX %s, keep_clear %s" % (pool, tv, juke, [x - 74.0, y - 78.5, w + 148, h + 157]))


if __name__ == "__main__":
    {"picture": picture, "lobby": lobby}[sys.argv[1]]()
