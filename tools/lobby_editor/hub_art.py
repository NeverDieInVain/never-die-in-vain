"""The lobby redesign's art in the ORIGINAL hub's look (the Developer 2026-10-20: "I want to keep the look of the
original lobby", assets/lounge/hub.png), composed from a layout editor design.

usage: python tools/lobby_editor/hub_art.py <design> [room ...]       e.g.  complex_b lobby quarters showers bedroom
    -> docs/lobby_designs/<design>/art_hub/<room>.png          the room's static picture (tall props NOT on it)
       docs/lobby_designs/<design>/art_hub/<room>_tall.png/.json  the tall props' atlas + where each goes (y-sorted)
       docs/lobby_designs/<design>/art_hub/<room>_preview.png  the picture with the tall props drawn in, for review

It is tools/lobby_art.py's composer (the H3c build: hub.png's floor tiles, wall faces, navy caps with amber trim,
yellow painted lanes, lit plates, and the accepted hub-style sprites in tools/lobby_art_src/sprites/), with the
redesign's projection (World of Anterra, docs/media/lobby_editor):
  - north walls face_h tall (200 px), each door under a raised portal with a 65%-height doorway;
  - side walls as the hub's dark caps;
  - the south wall a cutaway face hanging BELOW the floor's edge, its exits front doorways whose frames rise above
    the cut;
  - props chosen by label and facing (SPRITES below). The mess table is the hub's own, cut from hub.png
    (tools/lobby_art_src/hub_cuts/).
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lobby_art as LA  # noqa: E402

CUTS = os.path.join(ROOT, "tools", "lobby_art_src", "hub_cuts")
SOUTH_H, SOUTH_RISE, PORTAL_EXTRA = 100, 70, 24
LA.RIM = 0        # (no low rim: the south wall is the cutaway, drawn here)
LA.RIM_FACE = 0
LA.CAP = 30       # the hub's chunky navy wall tops

# label (upper) -> spec, by facing where it matters. s: sprite (lobby_art_src/sprites, "asset:" a game asset,
# "cut:" a hub.png cut); lift: art standing above the footprint (px; None = the prop's height); fit; flip; rot; tall
SPRITES = {
    "BOARD": {"s": "board_console", "fit": "stretch"},
    "WATCH": {"none": True},  # (MissionWatch.Console draws itself in the game)
    "RECRUIT": {"s": "recruit", "fit": "contain"},
    "ARCHIVE": {"s": "archive", "fit": "stretch"},
    "PEEPMASTER": {"s": "asset:assets/lounge/peepmaster.png", "fit": "contain"},
    "WARDROBE": {"E": {"s": "wardrobe_side", "tall": True, "lift": 30, "fit": "stretch"}, "W": {"s": "wardrobe_side", "flip": True, "tall": True, "lift": 30, "fit": "stretch"},
                 "S": {"s": "wardrobe_front", "fit": "contain"}},
    "LOCKERS": {"E": {"s": "lockers_side", "tall": True, "lift": 30, "fit": "stretch"}, "W": {"s": "lockers_side", "flip": True, "tall": True, "lift": 30, "fit": "stretch"}},
    "LOCKER": {"W": {"s": "bed_locker", "flip": True, "fit": "stretch", "lift": 30, "tall": True}, "E": {"s": "bed_locker", "fit": "stretch", "lift": 30, "tall": True},
               "S": {"s": "bed_locker", "fit": "contain"}},
    "COMPUTER": {"E": {"s": "computer_desk", "tall": True, "lift": 18, "fit": "stretch"}},
    "TV": {"E": {"s": "tv_side", "tall": True, "lift": 8, "fit": "stretch"}},
    "COFFEE TABLE": {"s": "low_table", "rot": 90, "fit": "stretch", "lift": 0},
    "ARMCHAIR": {"W": {"s": "sofa4", "fit": "stretch", "lift": 0}},
    "SOFA": {"W": {"s": "sofa4", "fit": "stretch", "lift": 0}},
    "MESS TABLE": {"s": "cut:mess_table", "fit": "exact", "lift": 0, "cut_off": [-15, -15]},  # (the cut's corner vs the hub's table rect)
    "POOL": {"s": "pool_table", "fit": "stretch", "clean_pool": True, "lift": 0},
    "JUKEBOX": {"W": {"s": "jukebox_side", "flip": True, "tall": True, "lift": 40, "fit": "stretch"}},
    "TABLE": {"s": "nook_table", "fit": "stretch", "lift": 0},
    "BENCH": {"E": {"s": "bench2", "fit": "stretch", "lift": 10}, "W": {"s": "bench2", "flip": True, "fit": "stretch", "lift": 10},
              "N": {"s": "bench3", "fit": "stretch", "lift": 10}, "S": {"s": "bench3", "fit": "stretch", "lift": 10}},
    "SHOWER": {"s": "shower", "fit": "stretch"},
    "STALL": {"s": "stall", "fit": "stretch"},
    "BASIN": {"group": "basin_counter"},  # (the three basins share one counter sprite)
    "TOWELS": {"W": {"s": "towel_rack", "tall": True, "lift": 6, "fit": "stretch"}},
    "BED": {"s": "bed", "fit": "stretch", "lift": 0},
    "DESK": {"S": {"s": "bed_desk", "fit": "stretch"}},
    "NOTICE": {"proc": "notice"},
    "PLANT": {"s": "plant", "fit": "contain", "tall": True},
}
DECOR = {"rug": (None, None),  # (the hub marks a lounge corner with its painted lane, not a rug)
         "rag rug": ("rag_rug", "floor"), "insignia": ("floor_insignia", "floor"), "mirror": ("mirror", "face"),
         "poster": ("poster_tsf", "face"), "wall map": ("wall_map", "face")}


def spec_of(p):
    L = p["label"].upper()
    key = next((k for k in SPRITES if L == k or L.startswith(k + " ")), None)
    if key is None:
        return {}
    s = SPRITES[key]
    if any(f in s for f in ("N", "S", "E", "W")):
        return s.get(p.get("facing", "S"), s.get("S", {}))
    return s


def load(name):
    if name.startswith("cut:"):
        p = os.path.join(CUTS, name[4:] + ".png")
        return Image.open(p).convert("RGBA") if os.path.exists(p) else None
    return LA.load_sprite(name)


def prep(spec):
    sp = load(spec["s"])
    if sp is None:
        return None
    if spec.get("flip"):
        sp = sp.transpose(Image.FLIP_LEFT_RIGHT)
    if spec.get("rot"):
        sp = sp.rotate(spec["rot"], expand=True)
    if spec.get("clean_pool"):
        sp = LA.clean_pool(sp)
    return sp


# ---------------------------------------------------------------- geometry from the room file
def segments(floor):
    xs = sorted({v for r in floor for v in (r[0], r[0] + r[2])})
    ys = sorted({v for r in floor for v in (r[1], r[1] + r[3])})
    inside = lambda px, py: any(r[0] <= px <= r[0] + r[2] and r[1] <= py <= r[1] + r[3] for r in floor)
    fill = lambda i, j: 0 <= i < len(xs) - 1 and 0 <= j < len(ys) - 1 and inside((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2)
    segs = []
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if not fill(i, j):
                continue
            x0, x1, y0, y1 = xs[i], xs[i + 1], ys[j], ys[j + 1]
            if not fill(i, j - 1): segs.append(["N", y0, x0, x1])
            if not fill(i, j + 1): segs.append(["S", y1, x0, x1])
    segs.sort()
    out = []
    for s in segs:
        if out and out[-1][0] == s[0] and out[-1][1] == s[1] and out[-1][3] == s[2]:
            out[-1][3] = s[3]
        else:
            out.append(list(s))
    return out


def op_h(c):
    return int(round(max(92, c.face_h * 0.65)))


# ---------------------------------------------------------------- the south cutaway and its doorways
def draw_south(c, segs):
    dr = c.dr
    for side, line, a, b in segs:
        if side != "S":
            continue
        x0, y0 = c.P(a, line)
        x1, _ = c.P(b, line)
        # the cap at the floor's edge, then the face hanging below it (the hub's rim colours, panelled)
        dr.rectangle((x0 - LA.CAP, y0, x1 + LA.CAP, y0 + SOUTH_H), fill=LA.OUT_C + (255,))
        dr.rectangle((x0, y0, x1, y0 + 14), fill=LA.CAP_C + (255,))
        dr.rectangle((x0, y0, x1, y0 + 2), fill=LA.CAP_HI + (255,))
        dr.rectangle((x0, y0 + 7, x1, y0 + 8), fill=tuple(int(v * 0.75) for v in LA.CAP_TRIM) + (255,))
        dr.rectangle((x0, y0 + 14, x1, y0 + SOUTH_H - 8), fill=LA.RIM_C + (255,))
        for px in range(x0 + 48, x1 - 20, 96):  # panel seams and pilasters
            dr.rectangle((px, y0 + 14, px + 2, y0 + SOUTH_H - 8), fill=LA.FACE_DK + (255,))
        dr.rectangle((x0, y0 + 14, x1, y0 + 16), fill=LA.RIM_HI + (255,))
        dr.rectangle((x0, y0 + SOUTH_H - 8, x1, y0 + SOUTH_H), fill=tuple(int(v * 0.55) for v in LA.RIM_C) + (255,))
    c.redraw()


def draw_south_doors(c):
    door_sp = LA.load_sprite("door_front")
    if door_sp is not None:
        door_sp = door_sp.crop((int(door_sp.width * 0.32), int(door_sp.height * 0.16), int(door_sp.width * 0.68), int(door_sp.height * 0.97)))
    for d in c.d["doors"]:
        if d["side"] != "S":
            continue
        w, cx, line = d["w"], d["c"], d["line"]
        x0, y0 = c.P(cx - w / 2, line)
        x1, _ = c.P(cx + w / 2, line)
        top = y0 - SOUTH_RISE
        bot = y0 + SOUTH_H
        heavy = d.get("heavy")
        frame = (214, 168, 40) if heavy else LA.CAP_C
        # the passage: the floor carries on through the doorway, darker outside; a warm spill of light
        c.dr.rectangle((x0, y0, x1, bot), fill=(46, 48, 58, 255))
        if d.get("label") == "MAIN ENTRANCE":  # the hub's stairs down to the bus stop
            for k in range(0, SOUTH_H, 12):
                sh = 118 - k
                c.dr.rectangle((x0, y0 + k, x1, y0 + k + 11), fill=(sh, sh + 2, sh + 10, 255))
                c.dr.line((x0, y0 + k, x1, y0 + k), fill=(160, 162, 172, 255), width=1)
        elif door_sp is not None:  # the leaves, shut, filling the doorway below the cut
            im = door_sp.resize((x1 - x0, SOUTH_H - 4), Image.LANCZOS)
            c.im.paste(im, (x0, y0 + 2), im)
            c.redraw()
        # the frame standing up past the cut (posts + lintel), the lamp on the lintel
        c.dr.rectangle((x0 - 12, top, x0, bot), fill=frame + (255,), outline=(14, 18, 28, 255))
        c.dr.rectangle((x1, top, x1 + 12, bot), fill=frame + (255,), outline=(14, 18, 28, 255))
        c.dr.rectangle((x0 - 12, top - 12, x1 + 12, top), fill=frame + (255,), outline=(14, 18, 28, 255))
        c.dr.rectangle((x0 - 12, top - 12, x1 + 12, top - 10), fill=LA.CAP_HI + (255,))
        if heavy:
            for k in range(x0 - 12, x1 + 12, 16):
                c.dr.polygon([(k, top - 2), (k + 8, top - 12), (k + 14, top - 12), (k + 6, top - 2)], fill=(24, 24, 28, 255))
        g = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
        ImageDraw.Draw(g).ellipse(((x0 + x1) / 2 - 20, top - 26, (x0 + x1) / 2 + 20, top + 4), fill=(255, 200, 120, 90))
        c.im.paste(g, (0, 0), g.filter(ImageFilter.GaussianBlur(8)))
        c.redraw()
        c.dr.rectangle(((x0 + x1) / 2 - 6, top - 9, (x0 + x1) / 2 + 6, top - 4), fill=(255, 200, 110, 255))
        # the threshold on the room's floor (hazard stripes before the blast door)
        if heavy:
            hx0, hy0, hx1, hy1 = c.R((cx - w / 2, line - 24, w, 20))
            for k in range(hx0, hx1, 16):
                c.dr.polygon([(k, hy1), (k + 8, hy0), (k + 16, hy0), (k + 8, hy1)], fill=(214, 168, 40, 230))
        else:
            c.dr.rectangle((x0, y0 - 6, x1, y0), fill=LA.PAINT + (220,))


# ---------------------------------------------------------------- north doors under portals
def draw_north_doors(c):
    door_sp = LA.load_sprite("door_front")
    if door_sp is not None:
        door_sp = door_sp.crop((int(door_sp.width * 0.32), int(door_sp.height * 0.16), int(door_sp.width * 0.68), int(door_sp.height * 0.97)))
    lamp = LA.load_sprite("lamp")
    H = op_h(c)
    placed = []
    for d in c.d["doors"]:
        if d["side"] != "N":
            continue
        w, cx, line = d["w"], d["c"], d["line"]
        pt = max(c.face_h + PORTAL_EXTRA, 165)
        pw = w + 44
        px0, py0, px1, py1 = c.R((cx - pw / 2, line - pt, pw, pt))
        # the portal: a raised block of the wall, the hub's face colours, darker edges, a cap on top
        c.dr.rectangle((px0, py0, px1, py1), fill=LA.FACE_DK + (255,))
        c.dr.rectangle((px0 + 6, py0 + 4, px1 - 6, py1), fill=tuple(v + 10 for v in LA.FACE_DK) + (255,))
        c.dr.rectangle((px0 - 2, py0 - 12, px1 + 2, py0), fill=LA.CAP_C + (255,))
        c.dr.rectangle((px0 - 2, py0 - 12, px1 + 2, py0 - 10), fill=LA.CAP_HI + (255,))
        c.dr.rectangle((px0 - 2, py0 - 5, px1 + 2, py0 - 4), fill=tuple(int(v * 0.75) for v in LA.CAP_TRIM) + (255,))
        x0, y0, x1, y1 = c.R((cx - w / 2, line - H, w, H))
        c.dr.rectangle((x0 - 8, y0 - 8, x1 + 8, y1), fill=(34, 40, 56, 255))
        c.dr.rectangle((x0 - 8, y0 - 8, x1 + 8, y0 - 5), fill=(84, 90, 108, 255))
        if door_sp is not None:
            im = door_sp.resize((x1 - x0, y1 - y0), Image.LANCZOS)
            c.im.paste(im, (x0, y0), im)
            c.redraw()
        if d.get("heavy"):
            for k in range(x0, x1, 16):
                c.dr.polygon([(k, y0), (k + 8, y0), (k + 16, y0 + 8), (k + 8, y0 + 8)], fill=(214, 168, 40, 255))
        c.dr.rectangle((x0, y1 - 2, x1, y1 + 5), fill=LA.PAINT + (220,))  # the threshold strip
        if lamp is not None:  # lamps either side, as hub.png's briefing door (one between two close portals)
            for lx in (px0 - 4, px1 + 4):
                if any(abs(lx - q) < 40 for q in placed):
                    continue
                placed.append(lx)
                q = (lx, y0 + H * 0.25)
                g = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
                ImageDraw.Draw(g).ellipse((q[0] - 26, q[1] - 26, q[0] + 26, q[1] + 26), fill=(255, 200, 120, 55))
                c.im.paste(g, (0, 0), g.filter(ImageFilter.GaussianBlur(10)))
                c.redraw()
                im = lamp.resize((16, 24), Image.LANCZOS)
                c.im.paste(im, (int(q[0] - 8), int(q[1] - 12)), im)
    c.redraw()


# ---------------------------------------------------------------- props, chairs, decor, signs
def draw_props(c):
    basins = [p for p in c.d["props"] if p["label"].upper().startswith("BASIN")]
    if basins:  # one counter across the basins
        x0 = min(p["rect"][0] for p in basins); x1 = max(p["rect"][0] + p["rect"][2] for p in basins)
        y0 = min(p["rect"][1] for p in basins); y1 = max(p["rect"][1] + p["rect"][3] for p in basins)
        sp = LA.load_sprite("basin_counter")
        if sp is not None:
            lift = max(p.get("height", 60) for p in basins) - 10
            im, off = LA.fit(sp, x1 - x0, y1 - y0 + lift, "stretch")
            LA.put(c, im, (x0, y0 - lift))
    for p in c.d["props"]:
        spec = spec_of(p)
        r = p["rect"]
        if spec.get("none") or spec.get("group"):
            continue
        if spec.get("proc") == "notice":
            LA.proc_notice(c, r)
            continue
        sp = prep(spec) if spec.get("s") else None
        if sp is None:
            print("   (no sprite: %s, facing %s)" % (p["label"], p.get("facing")))
            LA.block_art(c, r, p["label"], p.get("kind", "furn"))
            continue
        if spec.get("fit") == "exact":  # a hub.png cut: at its own size, where the cut puts it
            at = (r[0] + spec["cut_off"][0], r[1] + spec["cut_off"][1])
            LA.put(c, sp, at, tall=spec.get("tall", False), sort_y=r[1] + r[3])
            continue
        lift = spec.get("lift")
        if lift is None:
            lift = max(0, p.get("height", 32) - 10)
        box = (r[0], r[1] - lift, r[2], r[3] + lift)
        im, off = LA.fit(sp, box[2], box[3], spec.get("fit", "auto"))
        at = (box[0] + off[0], box[1] + off[1])
        LA.put(c, im, at, tall=spec.get("tall", False), sort_y=r[1] + r[3])
    c.redraw()


def draw_chairs(c):
    """A chair on every seat that isn't on a sofa, bench or table group (the hub's chair sprite, turned to the sitter)."""
    sp = LA.load_sprite("chair")
    for s in c.d["seats"]:
        x, y = s["at"]
        if any(p["rect"][0] - 2 <= x <= p["rect"][0] + p["rect"][2] + 2 and p["rect"][1] - 2 <= y <= p["rect"][1] + p["rect"][3] + 2 for p in c.d["props"]):
            continue
        if s.get("group") == "desk":
            continue  # (the desk sprite has its chair)
        fx, fy = -math.sin(s["face"]), -math.cos(s["face"])
        deg = 0 if fy > 0.5 else (180 if fy < -0.5 else (90 if fx > 0 else -90))
        if sp is not None:
            im = sp.rotate(deg, expand=True).resize((34, 34), Image.LANCZOS)
            LA.put(c, im, (x - 17, y - 17))


def draw_decor(c, phase):
    for dd in c.d.get("decor", []):
        lab, r = (dd.get("label") or "").lower(), dd["rect"]
        name, where = DECOR.get(lab, (None, None))
        if name is None or (where == "floor") != (phase == "floor"):
            continue
        sp = LA.load_sprite(name)
        if sp is None:
            continue
        if where == "face":
            line = LA.nearest_wall_line(c, r)
            x0, _, x1, _ = c.R(r)
            top = c.P(0, line)[1] - c.face_h + 30
            bot = c.P(0, line)[1] - int(c.face_h * 0.42)
            im, off = LA.fit(sp, x1 - x0, bot - top, "stretch" if name in ("mirror",) else "auto", "middle")
            q = (x0 + off[0], top + off[1])
        else:
            x0, y0, x1, y1 = c.R(r)
            im, off = LA.fit(sp, x1 - x0, y1 - y0, "stretch" if name == "rug" else "auto", "middle")
            q = (x0 + off[0], y0 + off[1])
            if name == "floor_insignia":  # painted: let the floor show through
                a = np.array(im); a[..., 3] = (a[..., 3] * 0.55).astype(np.uint8); im = Image.fromarray(a)
        c.im.paste(im, q, im)
    c.redraw()


def draw_lamps(c, segs):
    lamp = LA.load_sprite("lamp")
    for (x, y) in c.d.get("lamps", []):
        if any(d["side"] == "N" and abs(d["c"] - x) < d["w"] / 2 + 90 for d in c.d["doors"]):
            continue  # (a portal has its own lamps either side)
        q = c.P(x, y - c.face_h * 0.62)
        g = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
        ImageDraw.Draw(g).ellipse((q[0] - 34, q[1] - 34, q[0] + 34, q[1] + 34), fill=(255, 200, 120, 60))
        c.im.paste(g, (0, 0), g.filter(ImageFilter.GaussianBlur(14)))
        c.redraw()
        if lamp is not None:
            im = lamp.resize((20, 30), Image.LANCZOS)
            c.im.paste(im, (q[0] - 10, q[1] - 15), im)


def draw_signs(c):
    for s in c.d.get("signs", []):
        k = s.get("kind", "wall")
        if k in ("hang", "blade"):
            continue
        LA.plate(c, list(s["rect"]), s["text"], s.get("colour", "#ffffff"), k)


def write_tall(c, out_dir, room):
    pieces = sorted(c.tall, key=lambda t: -t[0].height)
    W = 2048
    x = y = rowh = 0
    place = []
    for (sp, at, sy) in pieces:
        if x + sp.width > W:
            x = 0; y += rowh + 2; rowh = 0
        place.append((sp, (x, y), at, sy))
        x += sp.width + 2; rowh = max(rowh, sp.height)
    H = max(4, y + rowh)
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out = []
    for (sp, (ax, ay), at, sy) in place:
        atlas.paste(sp, (ax, ay))
        out.append({"atlas": [ax, ay, sp.width, sp.height], "at": [round(at[0], 1), round(at[1], 1)], "sort_y": round(sy, 1)})
    if out:
        atlas.crop((0, 0, max(o["atlas"][0] + o["atlas"][2] for o in out), H)).save(os.path.join(out_dir, room + "_tall.png"), optimize=True)
    json.dump({"tall": out}, open(os.path.join(out_dir, room + "_tall.json"), "w", encoding="utf-8"), indent=1)


def compose(design, room):
    path = os.path.join(ROOT, "docs", "lobby_designs", design, room + ".json")
    d = json.load(open(path, encoding="utf-8"))
    d.setdefault("lamps", []); d.setdefault("plants", []); d.setdefault("zones", []); d.setdefault("floor_marks", [])
    c = LA.Canvas(d)
    c.face_h = d.get("face_h", 200)
    F = LA.floor_mask(c)
    LA.draw_floor(c, F)
    LA.draw_walls(c, F)
    segs = segments(d["floor"])
    draw_south(c, segs)
    LA.draw_paint(c)
    draw_decor(c, "floor")
    draw_decor(c, "face")
    draw_north_doors(c)
    draw_lamps(c, segs)
    draw_chairs(c)
    draw_props(c)
    draw_south_doors(c)
    draw_signs(c)
    out_dir = os.path.join(ROOT, "docs", "lobby_designs", design, "art_hub")
    os.makedirs(out_dir, exist_ok=True)
    c.im.save(os.path.join(out_dir, room + ".png"), optimize=True)
    write_tall(c, out_dir, room)
    prev = c.im.convert("RGBA").copy()
    for (sp, at, sy) in sorted(c.tall, key=lambda t: t[2]):
        prev.paste(sp, c.P(*at), sp)
    prev.convert("RGB").save(os.path.join(out_dir, room + "_preview.png"), optimize=True)
    print("composed %s/%s %s, %d tall" % (design, room, c.im.size, len(c.tall)))


def main():
    design = sys.argv[1]
    rooms = sys.argv[2:] or ["lobby", "quarters", "showers", "bedroom"]
    for r in rooms:
        compose(design, r)


if __name__ == "__main__":
    main()
