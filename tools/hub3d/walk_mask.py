"""The hub's collision from the 3D model, in the lounge's own coordinates (picture px of the feet).

The lounge keeps every position as the picture pixel of a pilot's feet (its floor point seen from the painting's
camera). So the 3D room's collision becomes a picture-sized mask:
  * walkable floor: where the camera sees the room's floor (the shell rasterized from the solved camera: the floor is
    the nearest surface there), so never behind a wall's cap or under its face, as in the painting; WALL px off the
    walls' feet;
  * blocked: every prop's footprint (its bottom face's picture: a prop pulled toward the camera keeps its picture, and
    so its footprint) grown by the lounge's pilot radius R (14 px, as its block rects are grown), and the lounge's
    2D-only props that have no solid (the MISSION WATCH console) from the layout file.
Out: assets/lounge/hub3d/walk_mask.png (L: 255 = a pilot's feet may stand here; doorways are the lounge's gates).
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

R = 14
WALL = 3  # px kept off the walls' feet
EXTRA_2D = C.CFG.get("walk", {}).get("extra_2d", [])  # (lounge props drawn in 2D only, no solid in the 3D room)
NO_BLOCK = C.CFG.get("walk", {}).get("no_block", [])  # (props a pilot walks over, as in the 2D room: a dropped jacket)


def lounge_layout():
    """The room's lounge layout file with its rects in the picture's px: a room drawn scaled (the hub's bedroom: 0.6,
    at the layout's image origin) is converted back, and a bedroom variant (CFG "variant": n) uses its own floor and
    props."""
    src = json.load(open(C.LAYOUT_FILE))
    v = C.CFG.get("variant")
    if v is not None:
        vd = [x for x in src.get("variants", []) if int(x.get("room", -1)) == int(v)][0]
        src = dict(src, floor=vd.get("floor", src["floor"]), props=vd.get("props", src["props"]))
    sc = float(src.get("scale", 1.0))
    ox, oy = (src.get("image") or [0, 0])[:2] if sc != 1.0 else (0.0, 0.0)

    def rect(r):
        return None if r is None else [(r[0] - ox) / sc, (r[1] - oy) / sc, r[2] / sc, r[3] / sc]
    if sc != 1.0:
        src = dict(src, floor=[rect(f) for f in src["floor"]],
                   props=[dict(p, coll=rect(p.get("coll"))) for p in src["props"]],
                   doors=[dict(d, gate=rect(d.get("gate"))) for d in src["doors"]])
    return src


def poly(mask, pts):
    P = C.project(np.asarray(pts, float))
    cv2.fillPoly(mask, [np.round(P * 16).astype(np.int32)], 255, shift=4)


def main():
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    # walkable: where the camera actually sees the room's floor (the shell alone): never behind a wall's cap or under
    # its face, as the painting shows it; the walls get a small margin (WALL px), the props the pilot's radius
    import quads as Q
    import raster
    qs = Q.quads(lay)
    ts = Q.tris(qs, lambda q: q["kind"] != "prop")
    tri, _, _ = raster.rasterize(ts)
    fidx = np.where(tri >= 0, ts["face"][np.maximum(tri, 0)], -1)
    is_floor = np.array([q["group"] == "floor" or (q["solid"] in C.CFG.get("walk", {}).get("landing", []) and q["face"] == "top") for q in qs] + [False])  # (the stairs' landing is the room's floor level)
    floor = is_floor[fidx].astype(np.uint8) * 255
    floor = cv2.erode(floor, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * WALL + 1, 2 * WALL + 1)))
    # ... and the floor hidden behind something standing SOUTH of it (the HANGAR stair pillars: a pilot walks behind
    # them, hidden by them, as in the 2D lobby): the floor quads, within the layout file's floor rects, where no shell
    # solid stands (each solid's cross-section at the floor, Y = 0, grown WALL px)
    src0 = lounge_layout()
    quad_floor = np.zeros_like(floor)
    for fl in lay["floors"]:
        (x0, _, z0), (x1, _, z1) = fl["min"], fl["max"]
        poly(quad_floor, [(x0, 0, z0), (x1, 0, z0), (x1, 0, z1), (x0, 0, z1)])
    in_rects = np.zeros_like(floor)
    for f in src0["floor"]:
        x, y, w, h = f
        in_rects[int(y):int(y + h), int(x):int(x + w)] = 255
    stands = np.zeros_like(floor)
    for s in lay["solids"]:
        if s.get("prop"):
            continue
        c = np.array(s["corners"], float)
        bot, top = c[:4], c[4:]
        if top[:, 1].max() <= 0.0 or bot[:, 1].min() > 0.05:
            continue
        t = (0.0 - bot[:, 1]) / np.maximum(top[:, 1] - bot[:, 1], 1e-9)
        sec = bot + (top - bot) * np.clip(t, 0, 1)[:, None]
        sec[:, 1] = 0.0
        poly(stands, sec)
    stands = cv2.dilate(stands, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * WALL + 1, 2 * WALL + 1)))
    floor |= quad_floor & in_rects & ~stands
    block = np.zeros_like(floor)
    # (opt-in "footprint_inset": px, or {prop: px, "*": px}: the footprints taken in, as the layout files' rects
    #  were - "art footprint inset 6 px")
    fi = C.CFG.get("walk", {}).get("footprint_inset", 0)
    fi = fi if isinstance(fi, dict) else {"*": fi}
    per = {}
    # (opt-in "footprint_depth": {prop: m, "*": m} - an upright card prop (a flag, a plant, a water cooler: its whole
    #  painting on one front face, so its solid is a few cm deep) stands on a real base that deep: its footprint runs
    #  back (north) from its front face to that depth, along the camera's rays like its sides; a prop already deeper
    #  keeps its own)
    fdep = C.CFG.get("walk", {}).get("footprint_depth", {})
    for s in lay["solids"]:
        if not s.get("prop") or s["prop"] in NO_BLOCK:
            continue
        c = np.array(s["corners"], float)
        bot, top = c[:4], c[4:]
        if top[:, 1].max() - bot[:, 1].min() < 0.03:  # (flat: a rug or mat, even one the build pulled toward the camera)
            continue
        # (opt-in "drop_footprints": true or [props] - a raised table top or seat (the classroom's desks at desk
        #  height) collides where it stands: its outline dropped to the floor, not its bottom face's picture; a prop
        #  pulled toward the camera keeps its picture footprint)
        dr = C.CFG.get("walk", {}).get("drop_footprints", False)
        if (dr is True or (isinstance(dr, list) and s["prop"] in dr)) and not s.get("pulled") and bot[:, 1].min() > 0.05:
            bot = bot.copy()
            bot[:, 1] = 0.0
        fd = fdep.get(s["prop"], fdep.get("*"))
        if fd is not None and float(fd) < 0 and s["name"] == s["prop"]:
            # (a negative depth runs FORWARD (south) from the card: a chair whose painted card is its back, standing
            #  behind a seated character - the seat in front of it, hidden by the desk)
            zb = bot[:, 2].min()
            if bot[:, 2].max() - zb < -float(fd):
                bot = bot.copy()
                d_b, d_s = C.D - zb, C.D - (zb - float(fd))
                for i_f, i_b in ((3, 0), (2, 1)):
                    bot[i_f] = [bot[i_b][0] * d_s / d_b, bot[i_b][1], zb - float(fd)]
        elif fd is not None and s["name"] == s["prop"]:  # (the prop's main solid, not a card standing on it)
            zf = bot[:, 2].max()
            if zf - bot[:, 2].min() < float(fd):
                bot = bot.copy()
                d_f, d_n = C.D - zf, C.D - (zf - float(fd))
                for i_b, i_f in ((0, 3), (1, 2)):  # (back corners from the front ones, along the rays)
                    bot[i_b] = [bot[i_f][0] * d_n / d_f, bot[i_f][1], zf - float(fd)]
        # standing on (or, pulled toward the camera, above) the floor: its bottom face, seen from the camera, is
        # where it stands (the picture points of its foot)
        P = C.project(bot)
        m = per.setdefault(s["prop"], np.zeros_like(floor))
        cv2.fillPoly(m, [np.round(P * 16).astype(np.int32)], 255, shift=4)
    for pn, m in per.items():
        inset = int(fi.get(pn, fi.get("*", 0)))
        if inset:
            m = cv2.erode(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * inset + 1, 2 * inset + 1)))
        block |= m
    # (opt-in "block_solids": [name part, ...]: shell solids standing on the open floor - the QUARTERS pillars'
    #  plinths - keep the pilot's radius off them like furniture, so routes never squeeze past them along the wall)
    for s in lay["solids"]:
        if s.get("prop") or not any(k in s["name"] for k in C.CFG.get("walk", {}).get("block_solids", [])):
            continue
        cv2.fillPoly(block, [np.round(C.project(np.array(s["corners"], float)[:4]) * 16).astype(np.int32)], 255, shift=4)
    src = lounge_layout()
    for p in src["props"]:
        if p["label"] in EXTRA_2D and p.get("coll"):
            x, y, w, h = p["coll"]
            block[int(y):int(y + h), int(x):int(x + w)] = 255
    # (the props' solids are drawn MARGIN px round their measured outline (tools/hub3d/layout.py): their footprints are
    #  grown by R less that, so a pilot keeps R off the furniture itself, as the layout file's rects had it)
    RP = R - 5
    grown = cv2.dilate(block, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * RP + 1, 2 * RP + 1)))
    walk = (floor > 0) & (grown == 0)
    # the doorways: the lounge walks you into a door's gate rect from the floor; where the visible floor stops short
    # of a gate (the HANGAR stairs' top step, the HALL door's sill) the strip up to it stays walkable, as the
    # layout file's floor had it
    old = np.zeros_like(walk)
    for f in src["floor"]:
        x, y, w, h = f
        old[int(y):int(y + h), int(x):int(x + w)] = True
    for d in src["doors"]:
        if d.get("gate"):
            x, y, w, h = d["gate"]
            g = np.zeros_like(walk)
            g[max(0, int(y - 20)):int(y + h + 20), max(0, int(x - 20)):int(x + w + 20)] = True
            walk |= g & old & (grown == 0)
    Image.fromarray((walk * 255).astype(np.uint8)).save(os.path.join(C.HUB3D, "walk_mask.png"))
    ip = os.path.join(C.HUB3D, "walk_mask.png.import")
    if not os.path.exists(ip):
        import depth_map
        open(ip, "w").write(depth_map.IMPORT.replace("{dir}", C.CFG["out"]).replace("room_depth.png", "walk_mask.png"))
    # debug view: walkable green over the picture, the old walk/block rects' walkable outline in red
    T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB")).astype(float)
    v = T * 0.55
    v[walk] = v[walk] * 0.5 + np.array([60, 200, 60]) * 0.5
    old = np.zeros(walk.shape, np.uint8)
    for f in src["floor"]:
        x, y, w, h = f
        old[int(y):int(y + h), int(x):int(x + w)] = 1
    for p in src["props"]:
        if p.get("coll"):
            x, y, w, h = p["coll"]
            old[max(0, int(y - R)):int(y + h + R), max(0, int(x - R)):int(x + w + R)] = 0
    edge = old - cv2.erode(old, np.ones((3, 3), np.uint8))
    v[edge > 0] = (255, 40, 40)
    Image.fromarray(v.astype(np.uint8)).save(os.path.join(C.SRC, "walk_mask_view.png"))
    print("walkable px: 3D %d, old rects %d" % (walk.sum(), old.sum()))


if __name__ == "__main__":
    main()
