"""Floorplan options for a room's ARCHITECTURE (the Developer: "not just boxes": the room itself, not its props).

Each option (tools/hub3d/rooms/<room>_plans.py: PLANS = {key: option}) changes the room's measured shell: removes
shell solids, adds new ones (walls, bays, piers, a pit, a platform, partitions ...), cuts holes in the floor. For each:
  <key>_plan.png    a top-down plan (metres; doors, seats, side doors marked)
  <key>_clay.png    the clay blockout from the game camera (Blender: tools/blender/hub3d_plan.py)
  <key>_canvas.png  the room's painting with the changed parts as clay (what GPT paints over)
  then GPT paints the canvas (jobs.json) -> <key>_paint.png (the concept from the game camera)
An option entry: {"title", "about", "remove": [solid names], "add": [{"name", "corners" | "box": [[x0, y0, z0],
[x1, y1, z1]], "col"}], "holes": [box ...] (cut out of the floor), "labels": [[text, X, Z]], "prompt": what GPT paints}
usage: HUB3D_ROOM=<room> python tools/hub3d/plans.py [render | jobs | paint key=<png> ... | sheet] [keys ...]
"""
import json, os, runpy, subprocess, sys
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
MOD = runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "rooms", C.ROOM + "_plans.py"))
PLANS = MOD["PLANS"]
OUT = os.path.join(C.ROOT, "docs", "media", "rooms3d", MOD.get("MEDIA", C.ROOM), "plans")
WORK = os.path.join(C.SRC, "plans")
FLOOR_COL = (0.66, 0.65, 0.62)
WALL_COL = (0.36, 0.38, 0.44)


def corners(s):
    if "corners" in s:
        return s["corners"]
    (x0, y0, z0), (x1, y1, z1) = s["box"]
    return [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], [x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]]


def scene(opt):
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    rm = set(opt.get("remove", [])) if opt else set()
    sol = []
    for f in lay["floors"]:
        (x0, _, z0), (x1, _, z1) = f["min"], f["max"]
        sol.append({"name": "floor", "corners": corners({"box": [[x0 - 3, -0.3, z0 - 3], [x1 + 3, 0.0, z1 + 3]]}), "col": FLOOR_COL, "cut": True})
    for s in lay["solids"]:
        if s["name"] in rm or s.get("prop") in rm:
            continue
        if s.get("prop"):  # (the props stay as painted unless the option removes them: they hide what's behind them)
            sol.append({"name": "prop " + s["name"], "corners": s["corners"], "col": (0.55, 0.5, 0.45)})
            continue
        cs = [list(c) for c in s["corners"]]
        if "south" in s["group"] or "south" in s["name"]:  # (the low south wall is modelled from its visible face down;
            for c in cs[:4]:                                #  for the plans it stands on the floor, hiding what's behind)
                c[1] = 0.0
        sol.append({"name": s["name"], "corners": cs, "col": WALL_COL, "cut": s["name"] in (opt or {}).get("cut_solids", [])})
    for a in (opt or {}).get("add", []):
        sol.append({"name": a["name"], "corners": corners(a), "col": a.get("col", WALL_COL), "cut": a.get("cut", False)})
    holes = [{"corners": corners({"box": h}) if isinstance(h, list) else corners(h)} for h in (opt or {}).get("holes", [])]
    import zlib
    for s in sol:
        h = zlib.crc32(s["name"].encode())
        s["idcol"] = [((h >> 16) & 255) / 255.0, ((h >> 8) & 255) / 255.0, (h & 255) / 255.0]
    return sol, holes


def render_one(key, opt):
    os.makedirs(WORK, exist_ok=True)
    sol, holes = scene(opt)
    meta = json.load(open(os.path.join(C.HUB3D, "room3d.json"))) if os.path.exists(os.path.join(C.HUB3D, "room3d.json")) else {}
    j = {"camera": C.CAM, "near": meta.get("near", 1.0), "far": meta.get("far", 1000.0), "solids": sol, "holes": holes,
         "out": os.path.join(WORK, key + "_clay.png"), "id_out": os.path.join(WORK, key + "_id.png"), "blend": os.path.join(WORK, key + ".blend")}
    jp = os.path.join(WORK, key + ".json")
    json.dump(j, open(jp, "w"))
    r = subprocess.run([BLENDER, "-b", "--python", os.path.join(C.ROOT, "tools", "blender", "hub3d_plan.py")],
                       env=dict(os.environ, PLAN_JSON=jp), capture_output=True, text=True)
    if "plan rendered" not in r.stdout:
        print(r.stdout[-2000:], r.stderr[-2000:])
        raise SystemExit("blender failed for " + key)


def plan_png(key, opt):
    sol, holes = scene(opt)
    S = 26.0
    xs = [c[0] for s in sol if s["name"] != "floor" for c in s["corners"]]
    zs = [c[2] for s in sol if s["name"] != "floor" for c in s["corners"]]
    X0, X1, Z0, Z1 = min(xs) - 1, max(xs) + 1, min(zs) - 1, max(zs) + 1
    W, H = int((X1 - X0) * S), int((Z1 - Z0) * S) + 60
    im = Image.new("RGB", (W, H), (26, 30, 40))
    d = ImageDraw.Draw(im)
    P = lambda x, z: ((x - X0) * S, (z - Z0) * S + 50)
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    for f in lay["floors"]:
        (x0, _, z0), (x1, _, z1) = f["min"], f["max"]
        d.rectangle([P(x0, z0), P(x1, z1)], fill=(150, 148, 140))
    for h in holes:
        cs = h["corners"]
        d.polygon([P(c[0], c[2]) for c in cs[:4]], fill=(95, 92, 88), outline=(60, 58, 55))
    for s in sorted(sol, key=lambda s: max(c[1] for c in s["corners"])):
        if s["name"] == "floor":
            continue
        top = max(c[1] for c in s["corners"])
        bot = min(c[1] for c in s["corners"])
        cs = s["corners"]
        if top <= 0.05 and bot < 0:  # (steps down into a pit)
            fill = (120, 116, 108)
        elif top < 1.0:  # (low: a platform, a step, a bench-height block)
            fill = (110, 140, 170) if bot >= -0.01 else (120, 116, 108)
        elif top < 2.6:  # (furniture-height partitions, lockers)
            fill = (90, 100, 120)
        else:
            fill = (52, 56, 68)
        d.polygon([P(c[0], c[2]) for c in cs[:4]], fill=fill, outline=(20, 22, 28))
    try:
        fnt = ImageFont.truetype("arial.ttf", 15)
        fbig = ImageFont.truetype("arialbd.ttf", 20)
    except OSError:
        fnt = fbig = ImageFont.load_default()
    for t, x, z in opt.get("labels", []):
        px, py = P(x, z)
        d.text((px, py), t, fill=(255, 210, 90), font=fnt, anchor="mm")
    # 1 m grid ticks along the bottom
    for x in range(int(X0) + 1, int(X1)):
        px, _ = P(x, Z1)
        d.line([(px, H - 6), (px, H - 1)], fill=(120, 120, 120))
    d.text((10, 12), "%s  -  %s   (top-down plan, 1 tick = 1 m; north up; camera looks from the south)" % (key, opt["title"]), fill=(255, 255, 255), font=fbig)
    im.save(os.path.join(OUT, key + "_plan.png"))


def _srgb(v):
    return v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055


def _key(s_):
    r, g, b_ = [int(round(_srgb(v) * 255)) for v in s_["idcol"]]
    return r * 65536 + g * 256 + b_


def auto_removed(k, opt, cur):
    """The props of which 25 % or more of their pixels now show one of the option's new solids (it stands in or over
    them), or which a new solid's footprint overlaps on the floor plan."""
    idk = np.asarray(Image.open(os.path.join(WORK, k + "_id.png")).convert("RGBA")).astype(int)
    kc = cur[..., 0] * 65536 + cur[..., 1] * 256 + cur[..., 2]
    ko = idk[..., 0] * 65536 + idk[..., 1] * 256 + idk[..., 2]
    sol_cur, _ = scene(None)
    sol_opt, _ = scene(opt)
    new_keys = [_key(s_) for s_ in sol_opt if s_["name"] in {a_["name"] for a_ in opt.get("add", [])}]
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    gone = []
    for s_ in sol_cur:
        if not s_["name"].startswith("prop "):
            continue
        prop = next((x.get("prop") for x in lay["solids"] if "prop " + x["name"] == s_["name"]), None)
        if not prop or prop in opt.get("remove", []) or prop in gone or prop in opt.get("keep", []):
            continue
        m = kc == _key(s_)
        if m.sum() < 10:
            continue
        if np.isin(ko[m], new_keys).mean() >= 0.25:
            gone.append(prop)
    return gone


def render(keys):
    os.makedirs(OUT, exist_ok=True)
    if not os.path.exists(os.path.join(WORK, "current_id.png")):
        render_one("current", None)
    pic = np.asarray(Image.open(C.PICTURE).convert("RGB")).astype(int)
    cur = np.asarray(Image.open(os.path.join(WORK, "current_id.png")).convert("RGBA")).astype(int)
    for k in keys or list(PLANS):
        opt = PLANS[k]
        render_one(k, opt)
        if opt.get("auto_remove"):  # (props the new architecture covers or stands in: taken out, then rendered again)
            gone = auto_removed(k, opt, cur)
            if gone:
                print("  auto-removed:", gone)
                opt["remove"] = list(opt.get("remove", [])) + gone
                render_one(k, opt)
            json.dump(opt.get("remove", []), open(os.path.join(WORK, k + "_remove.json"), "w"))  # (shape_apply.py)
        cl = np.asarray(Image.open(os.path.join(WORK, k + "_clay.png")).convert("RGBA")).astype(int)
        idk = np.asarray(Image.open(os.path.join(WORK, k + "_id.png")).convert("RGBA")).astype(int)
        ch = (np.abs(idk - cur).max(2) > 2).astype(np.uint8)
        ch = cv2.morphologyEx(ch, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
        ch = cv2.dilate(ch, np.ones((3, 3), np.uint8)).astype(bool)
        a = cl[..., 3:] / 255.0
        clay_on = (cl[..., :3] * a + pic * (1 - a))
        can = np.where(ch[..., None], clay_on, pic).astype(np.uint8)
        # where the only change is a prop taken away (the floor or wall now seen there is the room's own), the room's
        # clean shell shows, not clay
        sol_cur, _ = scene(None)
        sol_opt, _ = scene(opt)
        srgb = lambda v: (v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055)  # (the render's view transform)
        idc = {tuple(int(round(srgb(v) * 255)) for v in s_["idcol"]): s_["name"] for s_ in sol_cur + sol_opt}
        shell = np.asarray(Image.open(os.path.join(C.SRC, "shell.png")).convert("RGB"))
        nm_cur = np.vectorize(lambda r, g, b_: idc.get((r, g, b_), ""), otypes=[object])
        key_c = cur[..., 0] * 65536 + cur[..., 1] * 256 + cur[..., 2]
        key_o = idk[..., 0] * 65536 + idk[..., 1] * 256 + idk[..., 2]
        lut = {k_[0] * 65536 + k_[1] * 256 + k_[2]: n_ for k_, n_ in idc.items()}
        was_prop = np.isin(key_c, [k_ for k_, n_ in lut.items() if n_.startswith("prop ")])
        now_shell = np.isin(key_o, [k_ for k_, n_ in lut.items() if not n_.startswith("prop ") and n_ in {x["name"] for x in sol_cur}])
        rev = ch & was_prop & now_shell
        print("  props removed -> shell px:", int(rev.sum()), "; ids known: %.1f%% / %.1f%%" % (
            100 * np.isin(key_c, list(lut)).mean(), 100 * np.isin(key_o, list(lut)).mean()))
        can[rev] = shell[rev]
        Image.fromarray(can).save(os.path.join(OUT, k + "_canvas.png"))
        Image.fromarray((ch * 255).astype(np.uint8)).save(os.path.join(WORK, k + "_changed.png"))
        plan_png(k, opt)
        print(k, "changed %.1f%% of the picture" % (100 * ch.mean()))


PROMPT = """This is a top-down pixel-art game room (a military mech-pilot base's dormitory or one of its small bedrooms, drawn at 1 pixel = 1 pixel, viewed from high above at a slight angle, warm amber wall lamps, cool grey floor tiles, navy-grey metal walls). Parts of it have been REBUILT and are still UNPAINTED: flat untextured grey 3D clay shapes (smooth shading, no pixel texture). Paint every clay part into finished pixel art in exactly the style, materials, palette, lighting and detail of the painted parts of the same picture, so the whole room reads as ONE painting by the same artist:

{WHAT}

Rules:
- Keep each clay shape's exact silhouette, position and perspective: walls stay where they are, floors stay floors, steps stay steps. Paint ON the clay, do not move, add or remove structures.
- Walls get the same navy-grey panelled metal and dark caps as the existing walls; floors the same grey tiles with thin seams (the grid continuing straight, the same tile size); bedroom doors exactly like the existing numbered doors (keep their numbers in order 01..08 as labelled in the clay positions, the keypads and lamps beside them).
- Everything already painted (not clay) stays IDENTICAL: do not redraw, recolour, re-frame or shift it.
- Crisp pixel art, the same outline weight. No text other than door numbers and the existing signs, no border."""


def jobs(keys):
    j = {"items": []}
    for k in keys or list(PLANS):
        p = os.path.join(OUT, k + "_canvas.png")
        pr = PROMPT.format(WHAT=PLANS[k]["prompt"])
        refs = [os.path.relpath(p, C.ROOT).replace("\\", "/")]
        W, H = C.CAM["image"]
        for t in ("", "b"):
            j["items"].append({"name": "plan-%s-%s%s" % (C.ROOM, k, t), "prompt": pr, "size": "%dx%d" % (W, H), "refs": refs})
    json.dump(j, open(os.path.join(WORK, "jobs.json"), "w"), indent=1)
    print(len(j["items"]), "jobs:", os.path.join(WORK, "jobs.json"))


def paint(pairs):
    for pr in pairs:
        k, path = pr.split("=", 1)
        Image.open(path).convert("RGB").save(os.path.join(OUT, k + "_paint.png"))


if __name__ == "__main__":
    step = sys.argv[1] if len(sys.argv) > 1 else "render"
    rest = sys.argv[2:]
    {"render": render, "jobs": jobs, "paint": paint}[step](rest)
