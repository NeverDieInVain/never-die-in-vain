"""Dressing a room: rearrange its props and add new ones made to the "new standard" (a Blender model, rendered from
the room's game camera, painted by GPT over that render), then rebuild the room from the dressed picture.
docs/hub3d_room_pipeline.md "Dressing a room".

The room's dress config: tools/hub3d/rooms/<room>_dress.json
  {"models": "rooms/<room>_dress_models.py",          (MODELS = {name: build(params) -> [dresslib parts]})
   "picture": "assets/lounge/<room>_dressed.png",     (where the dressed picture goes: the room's new painting)
   "move":   {prop: {"by": [dx, dy]} | {"to": [x, y]} | {"d": [dX, dZ]}, "rot": deg?},   (picture px of its foot
                                                       point on the floor, or metres)
   "remove": [prop, ...],
   "copy":   {new: {"of": prop, "by"|"to"|"d": ...}},
   "new":    [{"name", "model", "at": [x, y] (its foot on the floor, picture px) | "on": [x, y, Y] (on a surface
               at height Y, e.g. a mug on a table), "rot": deg, "params": {...}, "set": group, "wall": bool,
               "prompt": what GPT should paint}],
   "style_ref": [x, y, w, h]?,                         (a crop of the room's best painting, sent for style)
   "windows": [[x, y, w, h], ...]?}                    (GPT windows, else made round the new props)

Steps (HUB3D_ROOM=<room> python tools/hub3d/dress.py <step>):
  base      the room as built, with the moves / removes / copies applied, rendered by soft_render (exact: the props
            are their own objects with their own shadows; the shell under them is clean)  -> src/dress/base.png.
            The first run snapshots the undressed build (src/dress/orig/): every later run starts from it.
  clay      the new props modelled and rendered in Blender from the painting camera (tools/blender/hub3d_dress.py),
            depth-tested against the room -> src/dress/canvas.png (the room with the clay props in it), the props'
            masks, their solids
  make      GPT jobs (4x nearest crops of the canvas, the props' masks) -> src/dress/jobs.json
            (run: node tools/art_request.mjs <room dir>/src/dress/jobs.json)
  apply n=<png> ...   GPT's paint registered to the canvas (ECC), drift-checked outside the props, taken only inside
            each prop's mask plus its shadow ring -> src/dress/dressed.png (+ dress_report.json)
  look      before | after of the whole room and per window -> src/dress/look_*.png
  finish    the dressed picture becomes the room's painting (config "picture"), the clean shell of the undressed
            build becomes the shell paint-out, the new / moved solids go into the layout (layout.py calls
            apply_layout()); then run build_all.py
"""
import glob, json, os, shutil, subprocess, sys
import numpy as np
import cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hubcam as C

DCFG_P = os.path.join(HERE, "rooms", C.ROOM + "_dress.json")
DC = json.load(open(DCFG_P)) if os.path.exists(DCFG_P) else {}
DD = os.path.join(C.SRC, "dress")
SNAP = os.path.join(DD, "orig")
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
W, Hh = C.CAM["image"] if C.CAM else (1536, 1024)


def _img(p, mode="RGB"):
    return np.asarray(Image.open(p).convert(mode))


def _save(a, p):
    Image.fromarray(a).save(p)


# ------------------------------------------------------------------------------------------------ the snapshot
def snapshot():
    """The undressed build, kept once: the base render and the clean shell come from it."""
    if os.path.exists(os.path.join(SNAP, "mesh_dump.json")):
        return
    os.makedirs(os.path.join(SNAP, "tex"), exist_ok=True)
    for f in ("mesh_dump.json", "mesh_spec.json", "layout.json", "shell.png", "shell_gpt.png", "shell_holes.png",
              "target.png"):
        if os.path.exists(os.path.join(C.SRC, f)):
            shutil.copy2(os.path.join(C.SRC, f), os.path.join(SNAP, f))
    for f in glob.glob(os.path.join(C.HUB3D, "tex", "*.png")):
        shutil.copy2(f, os.path.join(SNAP, "tex"))
    print("snapshot of the undressed build:", SNAP)


def _snap_layout():
    return json.load(open(os.path.join(SNAP, "layout.json")))


def foot(prop, lay):
    """The middle of a prop's footprint on the floor (Godot axes), from its measured solids."""
    cs = np.array([c for s in lay["solids"] if s.get("prop") == prop for c in s["corners"][:4]])
    assert len(cs), "no prop %r in the layout" % prop
    m = cs.mean(0)
    return np.array([m[0], 0.0, m[2]])


def delta(spec, f0):
    """A move's world offset (X, 0, Z) for a prop whose foot is at f0."""
    if "d" in spec:
        return np.array([spec["d"][0], 0.0, spec["d"][1]])
    p0 = C.project(f0)[0]
    p1 = np.array(spec["to"], float) if "to" in spec else p0 + np.array(spec.get("by", [0, 0]), float)
    w1 = C.on_height(p1[0], p1[1], 0.0)
    return np.array([w1[0] - f0[0], 0.0, w1[2] - f0[2]])


def _turn(P, about, deg):
    if not deg:
        return P
    a = np.radians(deg)
    c, s = np.cos(a), np.sin(a)
    Q = P - about
    # (counter-clockwise seen from above, as in hub3d_dress.py: Godot X east, Z south)
    return np.c_[c * Q[:, 0] + s * Q[:, 2], Q[:, 1], -s * Q[:, 0] + c * Q[:, 2]] + about


def _moves():
    """{prop: (delta, rot)} for moved props, the removed set, {copy: (of, delta, rot)} - in the true (measured) frame."""
    lay = _snap_layout()
    props = {s.get("prop") for s in lay["solids"]}
    mv = {}
    for p, m in DC.get("move", {}).items():
        if p in props:
            mv[p] = (delta(m, foot(p, lay)), float(m.get("rot", 0.0)))
        else:  # (a set: all its props move together, by the offset of the set's first prop... the same offset)
            members = sorted({s["prop"] for s in lay["solids"] if s.get("set") == p and s.get("prop")})
            assert members, "no prop or set %r" % p
            d = delta(m, foot(members[0], lay))
            for q in members:
                mv[q] = (d, 0.0)
    cp = {n: (m["of"], delta(m, foot(m["of"], lay)), float(m.get("rot", 0.0))) for n, m in DC.get("copy", {}).items()}
    return mv, set(DC.get("remove", [])), cp


# ------------------------------------------------------------------------------------------------ base
def base():
    import raster
    import soft_render as SR
    snapshot()
    lay = _snap_layout()
    spec = json.load(open(os.path.join(SNAP, "mesh_spec.json")))
    T = raster.load_tris(json.load(open(os.path.join(SNAP, "mesh_dump.json"))))
    fprop = np.array([f.get("prop") or "" for f in spec["faces"]], object)
    tp = fprop[T["face"]]
    mv, rm, cp = _moves()
    P = T["P"].copy()
    keep = ~np.isin(tp, list(rm))
    # a moved prop's shadow decals on walls stay behind no more: only its floor decal (plane y0) goes with it
    wall_dec = np.array([f["kind"] == "shadow" and not f["name"].endswith("/y0.000") for f in spec["faces"]])
    keep &= ~(np.isin(tp, list(mv) + [c[0] for c in cp.values()]) & wall_dec[T["face"]])
    moved = np.zeros(len(P), bool)

    def shifted(p, d, rot, Pp):
        # the built prop may stand pulled toward the camera along the rays (shadows.py: painted over the shell);
        # move it so its picture moves as the measured one would: scale the offset by its depth ratio
        f0 = foot(p, lay)
        o = np.array(spec["props"][p]["origin"])
        k = (C.D - o[2]) / (C.D - f0[2])
        about = np.array([o[0], 0.0, o[2]])
        return _turn(Pp, about, rot) + d * k
    for p, (d, rot) in mv.items():
        m = tp == p
        P[m] = shifted(p, d, rot, T["P"][m].reshape(-1, 3)).reshape(P[m].shape)
        moved |= m
    extra = []
    for n, (of, d, rot) in cp.items():
        m = tp == of
        extra.append((shifted(of, d, rot, T["P"][m].reshape(-1, 3)).reshape(T["P"][m].shape), m))
    T2 = {k: (v[keep] if isinstance(v, np.ndarray) and len(v) == len(keep) else v) for k, v in T.items()}
    T2["P"] = P[keep]
    for Pc, m in extra:
        for k, v in T.items():
            if isinstance(v, np.ndarray) and len(v) == len(m):
                T2[k] = np.concatenate([T2[k], Pc if k == "P" else v[m]])
    img, depth = SR.render(T=T2, spec=spec, texdir=os.path.join(SNAP, "tex"), with_depth=True)
    os.makedirs(DD, exist_ok=True)
    gi = os.path.join(DD, ".gitignore")  # (what is made again by the steps: not kept in git)
    if not os.path.exists(gi):
        open(gi, "w").write("base_depth.npy\nlook_*.png\nw*_canvas.png\nw*_ref.png\nw*_style.png\nw*_ids.png\nclay_tris.json\n")
    _save(img, os.path.join(DD, "base.png"))
    np.save(os.path.join(DD, "base_depth.npy"), depth.astype(np.float32))
    # where the moved / copied props now show (their new silhouettes: the shell there must come from the clean shell)
    sel = np.isin(T2["face"], np.nonzero(np.isin(fprop, list(mv) + [c[0] for c in cp.values()]))[0])
    Ts = {k: (v[sel] if isinstance(v, np.ndarray) and len(v) == len(sel) else v) for k, v in T2.items()}
    tri, _, _ = raster.rasterize(Ts)
    _save(((tri >= 0) * 255).astype(np.uint8), os.path.join(DD, "moved_mask.png"))
    before = _img(os.path.join(SNAP, "target.png"))
    print("base.png: %d moved, %d removed, %d copied props; %.2f%% of pixels changed" %
          (len(mv), len(rm), len(cp), 100 * (np.abs(img.astype(int) - before).max(2) > 4).mean()))


# ------------------------------------------------------------------------------------------------ clay
def placements():
    items = []
    for it in DC.get("new", []):
        if "on" in it:
            x, y, Y = it["on"]
            f = C.on_height(x, y, Y)
        elif "on_wall" in it:  # (hung on the north wall's face: `on_wall` is the picture point of its middle bottom)
            wn = [s for s in _snap_layout()["solids"] if s["name"] == DC.get("wall_solid", "north wall")][0]
            Zw = max(c[2] for c in wn["corners"])
            f = C.on_z(it["on_wall"][0], it["on_wall"][1], Zw)
        elif "on_prop" in it:  # (standing on a prop's top: `at` is the picture point on that top)
            Y = max(c[1] for s in _snap_layout()["solids"] if s.get("prop") == it["on_prop"] for c in s["corners"])
            f = C.on_height(it["at"][0], it["at"][1], Y)
        else:
            f = C.on_height(it["at"][0], it["at"][1], 0.0)
        items.append(dict(it, foot=[float(v) for v in f], scale=float(it.get("scale", DC.get("scale", 1.0)))))
    return {"models": DC["models"], "items": items}


def clay():
    import raster
    os.makedirs(DD, exist_ok=True)
    json.dump(placements(), open(os.path.join(DD, "placements.json"), "w"), indent=1)
    env = dict(os.environ, HUB3D_ROOM=C.ROOM)
    r = subprocess.run([BLENDER, "-b", "--python", os.path.join(C.ROOT, "tools", "blender", "hub3d_dress.py")],
                       env=env, capture_output=True, text=True)
    if r.returncode != 0 or "dress:" not in r.stdout:
        print(r.stdout[-3000:], r.stderr[-3000:])
        raise SystemExit("blender failed")
    tris = json.load(open(os.path.join(DD, "clay_tris.json")))
    names = [it["name"] for it in DC.get("new", [])]
    Pl, F = [], []
    for k, n in enumerate(names):
        for t in tris[n]:
            Pl.append(t)
            F.append(k)
    T = {"P": np.array(Pl, float), "UV": np.zeros((len(Pl), 3, 2)), "atlas": np.array([""] * len(Pl)),
         "face": np.array(F), "obj": np.array(F)}
    tri, invd, _ = raster.rasterize(T, cull=False)
    idn = np.where(tri >= 0, T["face"][np.maximum(tri, 0)], -1)
    dn = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
    bd = np.load(os.path.join(DD, "base_depth.npy"))
    # (an item marked "over" - standing on a prop the build pulled toward the camera - is not depth-tested)
    over = np.array([bool(it.get("over")) for it in DC.get("new", [])] + [False])
    vis = (idn >= 0) & ((dn < bd - 1e-4) | over[np.where(idn >= 0, idn, -1)])
    clay_rgba = _img(os.path.join(DD, "clay.png"), "RGBA").astype(float)
    a = clay_rgba[..., 3:] / 255.0
    base_img = _img(os.path.join(DD, "base.png")).astype(float)
    canvas = np.where(vis[..., None], clay_rgba[..., :3] * a + base_img * (1 - a), base_img)
    _save(np.clip(np.round(canvas), 0, 255).astype(np.uint8), os.path.join(DD, "canvas.png"))
    ids = np.where(vis, idn + 1, 0).astype(np.uint8)
    _save(ids, os.path.join(DD, "new_ids.png"))
    # (check: Blender's silhouettes against the rasterizer's - they must agree, or the camera is off)
    ab = clay_rgba[..., 3] > 127
    iou = (ab & (idn >= 0)).sum() / max(1, (ab | (idn >= 0)).sum())
    print("clay: %d props, %d visible px, Blender vs raster silhouette IoU %.3f" % (len(names), int(vis.sum()), iou))
    for k, n in enumerate(names):
        print("  %-24s %6d px" % (n, int((ids == k + 1).sum())))


# ------------------------------------------------------------------------------------------------ GPT
def _region(ids, sel=None):
    """The pixels GPT may paint for these props: their visible pixels grown 3 px, plus the shadow ring (grown 10 px
    round, 16 more down: the soft floor shadows)."""
    m = (ids > 0) if sel is None else np.isin(ids, sel)
    m8 = m.astype(np.uint8)
    g = cv2.dilate(m8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (21, 21)))
    dn = np.zeros_like(g)
    dn[16:] = g[:-16]
    near = cv2.dilate(m8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    return (g | dn | near).astype(bool)


def windows(ids):
    """GPT windows (384 x 256 or 256 x 384 px, painted at 4x), each with the props it paints: props are grouped
    greedily while their regions (the prop plus its shadow ring) still fit one window with a margin."""
    names = [it["name"] for it in DC.get("new", [])]
    if "windows" in DC:
        return [dict(x=w[0], y=w[1], w=w[2], h=w[3], items=w[4] if len(w) > 4 else names) for w in DC["windows"]]
    boxes = []
    for k, n in enumerate(names):
        r = _region(ids, [k + 1])
        if r.any():
            ys, xs = np.nonzero(r)
            boxes.append([n, xs.min(), ys.min(), xs.max() + 1, ys.max() + 1])
    boxes.sort(key=lambda b: (b[1], b[2]))
    wins = []
    for n, x0, y0, x1, y1 in boxes:
        for win in wins:
            X0, Y0, X1, Y1 = min(win["b"][0], x0), min(win["b"][1], y0), max(win["b"][2], x1), max(win["b"][3], y1)
            if any(X1 - X0 <= ww - 24 and Y1 - Y0 <= hh - 24 for ww, hh in ((384, 256), (256, 384))):
                win["b"] = [X0, Y0, X1, Y1]
                win["items"].append(n)
                break
        else:
            assert any(x1 - x0 <= ww - 24 and y1 - y0 <= hh - 24 for ww, hh in ((384, 256), (256, 384))), \
                "a prop too big for one window: %s" % n
            wins.append(dict(b=[x0, y0, x1, y1], items=[n]))
    out = []
    for win in wins:
        X0, Y0, X1, Y1 = win["b"]
        ww, hh = (384, 256) if (X1 - X0 <= 360 and Y1 - Y0 <= 232 and (X1 - X0) >= (Y1 - Y0)) or Y1 - Y0 > 360 else (256, 384)
        if not (X1 - X0 <= ww - 24 and Y1 - Y0 <= hh - 24):
            ww, hh = hh, ww
        cx, cy = (X0 + X1) / 2, (Y0 + Y1) / 2
        x0 = int(np.clip(round(cx - ww / 2), 0, W - ww))
        y0 = int(np.clip(round(cy - hh / 2), 0, Hh - hh))
        out.append(dict(x=x0, y=y0, w=ww, h=hh, items=win["items"]))
    return out


PROMPT = """This is a crop of a finished top-down pixel-art game room (a military mech-pilot base, 2D pixel art drawn at {S}x{S} pixel blocks, warm amber wall lamps, cool grey floor tiles). Some objects in it are still UNPAINTED: flat untextured grey-and-tinted 3D clay renders (smooth shading, no pixel texture). Paint every clay object into finished pixel art in exactly the style of the rest of the picture, as the same artist would have drawn it:

{ITEMS}

Rules:
- Keep each clay object's exact silhouette, size, position and perspective: paint ON it, do not move, grow, shrink, re-angle or replace it. Add the small details described (folds, labels, stitching, scuffs, highlights) inside its shape.
- Give each object a soft contact shadow on the floor / wall right under and beside it, like the shadows of the other furniture in the picture.
- Everything that is already finished pixel art (the floor, walls, doors, the other furniture) must stay IDENTICAL: do not redraw, recolour, re-frame or shift anything else. Nothing new beyond the listed objects.
- The same {S}x{S} pixel blocks, palette, outline weight and lighting as the surrounding art: crisp, readable, lived-in and warm, not a plain block.
{STYLE}No text, no border, no frame."""


def make():
    ids = _img(os.path.join(DD, "new_ids.png"), "L")
    clay_canvas = _img(os.path.join(DD, "canvas.png"))
    before = _img(os.path.join(SNAP, "target.png"))
    wins = windows(ids)
    names = [it["name"] for it in DC.get("new", [])]
    # (the canvas as it stands: the props painted so far, the clay of the rest - windows are painted in turn)
    rep_p = os.path.join(DD, "dress_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    done = set(rep.get("items", {}))  # (the props whose paint is in dressed.png)
    canvas = compose().copy()
    todo = np.isin(ids, [names.index(n) + 1 for n in names if n not in done])
    canvas[todo] = clay_canvas[todo]
    jobs = {"items": []}
    sty = DC.get("style_ref")
    for n, w in enumerate(wins):
        x0, y0, ww, hh = w["x"], w["y"], w["w"], w["h"]
        if all(i in done for i in w["items"]):
            continue
        sub = ids[y0:y0 + hh, x0:x0 + ww]
        here = [names.index(i) for i in w["items"] if i not in done]
        up = lambda a: Image.fromarray(a).resize((ww * 4, hh * 4), Image.NEAREST)
        b = os.path.join(DD, "w%02d" % n)
        up(canvas[y0:y0 + hh, x0:x0 + ww]).save(b + "_canvas.png")
        up(before[y0:y0 + hh, x0:x0 + ww]).save(b + "_ref.png")
        refs = [b + "_canvas.png"]
        st = ""
        if sty:
            sx, sy, sw, sh = sty
            up2 = Image.fromarray(before[sy:sy + sh, sx:sx + sw]).resize((sw * 4, sh * 4), Image.NEAREST)
            up2.save(b + "_style.png")
            refs.append(b + "_style.png")
            st = "The SECOND image is another part of the same room's finished art: match its detail, outlines and finish. "
        items = "\n".join("- %s" % DC["new"][k]["prompt"] for k in here)
        pr = PROMPT.format(S=4, ITEMS=items, STYLE=st)
        open(b + "_prompt.txt", "w").write(pr)
        _save((np.isin(sub, [k + 1 for k in here]) * 255).astype(np.uint8), b + "_ids.png")
        jobs["items"].append({"name": "dress-%s-w%02d" % (C.ROOM, n), "prompt": pr, "size": "%dx%d" % (ww * 4, hh * 4),
                              "refs": [os.path.relpath(r, C.ROOT).replace("\\", "/") for r in refs]})
    json.dump(jobs, open(os.path.join(DD, "jobs.json"), "w"), indent=1)
    json.dump(wins, open(os.path.join(DD, "windows.json"), "w"), indent=1)
    print("%d windows" % len(wins))
    for n, w in enumerate(wins):
        print(" w%02d" % n, w["x"], w["y"], w["w"], w["h"], w["items"])


def _patch_p(name):
    return os.path.join(DD, "paint", name + ".png")


def compose():
    """dressed.png = the base render with every accepted prop's paint over it (src/dress/paint/<prop>.png, RGBA, with
    the picture point of its foot when painted); a prop moved since it was painted (its "at" changed) has its paint
    shifted by its foot's picture offset - exact sideways at the same row, near enough a few rows up or down."""
    out = _img(os.path.join(DD, "base.png")).copy()
    rep_p = os.path.join(DD, "dress_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    feet = {it["name"]: C.project(it["foot"])[0] for it in placements()["items"]}
    for name, info in rep.get("items", {}).items():
        if name not in feet or not os.path.exists(_patch_p(name)):
            continue
        pt = _img(_patch_p(name), "RGBA")
        dx, dy = np.round(feet[name] - np.array(info.get("foot_px", feet[name]))).astype(int)
        pt = np.roll(pt, (dy, dx), (0, 1))
        own = pt[..., 3] == 255  # (the prop's own pixels: its paint)
        out[own] = pt[own, :3]
        rp = _patch_p(name)[:-4] + "_k.png"  # (its shadow ring: a light multiplier on whatever floor is under it now,
        ring = (pt[..., 3] > 0) & ~own        #  stored k * 127)
        if os.path.exists(rp) and ring.any():
            k = np.roll(_img(rp).astype(np.float32) / 127.0, (dy, dx), (0, 1))
            out[ring] = np.clip(np.round(out[ring] * k[ring]), 0, 255).astype(np.uint8)
        else:
            out[ring] = pt[ring, :3]
    _save(out, os.path.join(DD, "dressed.png"))
    return out


def apply(pairs):
    wins = json.load(open(os.path.join(DD, "windows.json")))
    ids = _img(os.path.join(DD, "new_ids.png"), "L")
    names = [it["name"] for it in DC.get("new", [])]
    feet = {it["name"]: C.project(it["foot"])[0] for it in placements()["items"]}
    rep_p = os.path.join(DD, "dress_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    os.makedirs(os.path.join(DD, "paint"), exist_ok=True)
    for pr in pairs:
        n, path = pr.split("=", 1)
        force = n.endswith("!")  # ("3!=take.png": repaint the window's props even if accepted before)
        n = int(n.rstrip("!"))
        w = wins[n]
        x0, y0, ww, hh = w["x"], w["y"], w["w"], w["h"]
        # (only the window's props not painted yet: a re-run for one prop leaves its accepted neighbours alone)
        todo_items = w["items"] if force else ([i for i in w["items"] if i not in rep.get("items", {})] or w["items"])
        sel = [names.index(i) + 1 for i in todo_items]
        allreg = _region(ids)[y0:y0 + hh, x0:x0 + ww]
        g = Image.open(path).convert("RGB")
        assert g.size == (ww * 4, hh * 4), (g.size, ww, hh)
        cv4 = Image.open(os.path.join(DD, "w%02d_canvas.png" % n)).convert("RGB")
        t = np.asarray(cv4)[::4, ::4].astype(int)
        far = ~cv2.dilate(allreg.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
        g4 = np.asarray(g).astype(np.float32)
        c4 = np.asarray(cv4).astype(np.float32)
        far4 = cv2.resize(far.astype(np.uint8), (ww * 4, hh * 4), interpolation=cv2.INTER_NEAREST)
        warp = np.eye(2, 3, dtype=np.float32)
        try:
            _, warp = cv2.findTransformECC(cv2.GaussianBlur(c4.mean(2), (0, 0), 2), cv2.GaussianBlur(g4.mean(2), (0, 0), 2),
                                           warp, cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far4, 5)
        except cv2.error:
            pass
        g4w = cv2.warpAffine(g4, warp, (ww * 4, hh * 4), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
        small = np.asarray(Image.fromarray(np.clip(g4w, 0, 255).astype(np.uint8)).resize((ww, hh), Image.BOX)).astype(int)
        drift = np.abs(small - t).max(2)[far]
        # (the props painted: how much GPT left the clay as it was - a plain block - inside each prop's own pixels)
        own = np.isin(ids[y0:y0 + hh, x0:x0 + ww], sel)
        unpainted = float((np.abs(small - t).max(2)[own] < 6).mean()) if own.any() else 0.0
        r = {"gpt": os.path.basename(path), "items": todo_items, "drift_mean": float(drift.mean()),
             "drift_p95": float(np.percentile(drift, 95)), "unpainted_frac": unpainted,
             "registration": [[round(float(v), 4) for v in row] for row in warp]}
        r["accepted"] = r["drift_mean"] < 10 and unpainted < 0.5
        rep["w%02d %s" % (n, os.path.basename(path))] = r
        print("w%02d" % n, {k: v for k, v in r.items() if k != "registration"})
        if r["accepted"]:
            for i in todo_items:
                reg = np.zeros((Hh, W), bool)
                reg[y0:y0 + hh, x0:x0 + ww] = _region(ids, [names.index(i) + 1])[y0:y0 + hh, x0:x0 + ww]
                own = cv2.dilate((ids == names.index(i) + 1).astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool) & reg
                pt = np.zeros((Hh, W, 4), np.uint8)
                pt[y0:y0 + hh, x0:x0 + ww, :3] = small.astype(np.uint8)
                pt[..., 3] = np.where(own, 255, np.where(reg, 128, 0))
                pt[~reg, :3] = 0
                _save(pt, _patch_p(i))
                # the ring as a multiplier of the canvas under it (so a moved prop's shadow lands on its new floor)
                k = np.ones((Hh, W, 3), np.float32)
                tt = np.zeros((Hh, W, 3), np.float32)
                tt[y0:y0 + hh, x0:x0 + ww] = t
                k[reg] = np.clip(pt[reg, :3].astype(np.float32) / np.maximum(tt[reg], 1.0), 0.0, 2.0)
                _save(np.clip(np.round(k * 127), 0, 255).astype(np.uint8), _patch_p(i)[:-4] + "_k.png")
                rep.setdefault("items", {})[i] = {"gpt": os.path.basename(path), "foot_px": [float(v) for v in feet[i]]}
    json.dump(rep, open(rep_p, "w"), indent=1)
    compose()


def reset(names):
    """Take props' paint out again (they show as clay in the next make) so they can be modelled / painted again."""
    rep_p = os.path.join(DD, "dress_report.json")
    rep = json.load(open(rep_p))
    for n in names:
        rep.get("items", {}).pop(n, None)
        for f in (_patch_p(n), _patch_p(n)[:-4] + "_k.png"):
            if os.path.exists(f):
                os.remove(f)
    json.dump(rep, open(rep_p, "w"), indent=1)
    compose()
    print("reset", names)


def look():
    """before | after, the whole room and each window at 2x."""
    before = _img(os.path.join(SNAP, "target.png"))
    after = _img(os.path.join(DD, "dressed.png"))
    sbs = np.concatenate([before, np.full((Hh, 8, 3), 255, np.uint8), after], 1)
    _save(sbs, os.path.join(DD, "look_room.png"))
    _save(after, os.path.join(DD, "look_after.png"))
    for n, w in enumerate(json.load(open(os.path.join(DD, "windows.json")))):
        x0, y0, ww, hh = w["x"], w["y"], w["w"], w["h"]
        a = Image.fromarray(before[y0:y0 + hh, x0:x0 + ww]).resize((ww * 2, hh * 2), Image.NEAREST)
        b = Image.fromarray(after[y0:y0 + hh, x0:x0 + ww]).resize((ww * 2, hh * 2), Image.NEAREST)
        im = Image.new("RGB", (ww * 4 + 8, hh * 2), "white")
        im.paste(a, (0, 0))
        im.paste(b, (ww * 2 + 8, 0))
        im.save(os.path.join(DD, "look_w%02d.png" % n))
    print("look_room.png + %d windows" % (n + 1))


# ------------------------------------------------------------------------------------------------ finish
def finish():
    """The dressed picture becomes the room's painting; the undressed build's clean shell is the shell paint-out
    (complete: the shell is the same room), the holes grown round every prop where it now stands."""
    dressed = _img(os.path.join(DD, "dressed.png"))
    pic = os.path.join(C.ROOT, DC["picture"])
    _save(dressed, pic)
    shutil.copy2(os.path.join(SNAP, "shell.png"), os.path.join(C.SRC, "shell_gpt.png"))
    holes = _img(os.path.join(SNAP, "shell_holes.png"), "L") > 0
    ids = _img(os.path.join(DD, "new_ids.png"), "L") > 0
    moved = _img(os.path.join(DD, "moved_mask.png"), "L") > 0
    grow = cv2.dilate((ids | moved).astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (29, 29)))
    dn = np.zeros_like(grow)
    dn[16:] = grow[:-16]
    _save(((holes | grow.astype(bool) | dn.astype(bool)) * 255).astype(np.uint8), os.path.join(C.SRC, "shell_holes.png"))
    # the lounge's layout file: the dressed picture, and the 3D build's collision for the painted (--lobby2d) lobby too
    lf = C.LAYOUT_FILE
    raw = open(lf, encoding="utf-8").read()
    lay = json.loads(raw)
    tgt = lay
    if "variant" in C.CFG and lay.get("variants"):  # (a bedroom: its variant)
        tgt = [v for v in lay["variants"] if int(v["room"]) == int(C.CFG["variant"])][0]
    if not tgt.get("tex_undressed"):
        tgt["tex_undressed"] = tgt.get("tex", "")
    tgt["tex"] = "res://" + DC["picture"]
    tgt["walk_mask"] = "res://" + C.CFG["out"].replace("\\", "/") + "/walk_mask.png"
    open(lf, "w", encoding="utf-8").write(json.dumps(lay, indent=1, ensure_ascii=False) + ("\n" if raw.endswith("\n") else ""))
    print("dressed picture ->", DC["picture"], "; set the room config's \"picture\" to it and \"dressed\": true, then build_all.py")


def apply_layout(path=None):
    """layout.py: the measured layout with the dressing applied (moves, removes, copies, the new props' solids)."""
    path = path or os.path.join(C.SRC, "layout.json")
    lay = json.load(open(path))
    mv, rm, cp = _moves()
    out = []
    for s in lay["solids"]:
        p = s.get("prop")
        if p in rm:
            continue
        if p in mv:
            d, rot = mv[p]
            cs = np.array(s["corners"])
            s = dict(s, corners=(_turn(cs, foot(p, lay), rot) + d).tolist())
        out.append(s)
    for n, (of, d, rot) in cp.items():
        for s in lay["solids"]:
            if s.get("prop") == of:
                cs = np.array(s["corners"])
                out.append(dict(s, name=s["name"].replace(of, n), prop=n, set=n, corners=(_turn(cs, foot(of, lay), rot) + d).tolist()))
    sol = json.load(open(os.path.join(DD, "new_solids.json")))
    for it in DC.get("new", []):
        cs = np.array(sol[it["name"]], float)
        # (opt-in "solid_trim_n": metres off the solid's north side - a fern's fronds spread far behind its pot, where
        #  the box would stand in front of a painted neighbour's edge; the painted fronds stay the prop's pixels
        #  only where its trimmed box is in front)
        tn = float(it.get("solid_trim_n", 0.0))
        if tn:
            z0 = cs[:, 2].min()
            cs[:, 2] = np.maximum(cs[:, 2], z0 + tn)
        # grown a little round (blockout.MARGIN px at its depth), as the measured props are: the painted outline and
        # its soft edge are the prop's own pixels (the alpha trims the rest)
        m = 4.0 * (C.D - cs[:, 2].mean()) / C.F
        mid = cs.mean(0)
        for k in (0, 2):
            cs[:, k] = mid[k] + (cs[:, k] - mid[k]) * (1 + m / max(1e-6, np.ptp(cs[:, k]) / 2))
        cs[4:, 1] += m
        s = dict(name=it["name"], group="props", corners=cs.tolist(), prop=it["name"], set=it.get("set", it["name"]))
        if it.get("wall"):
            s["wall"] = True
        out.append(s)
    lay["solids"] = out
    json.dump(lay, open(path, "w"), indent=1)
    print("layout: dressing applied (%d moved, %d removed, %d copied, %d new)" % (len(mv), len(rm), len(cp), len(DC.get("new", []))))


if __name__ == "__main__":
    step = sys.argv[1]
    if step in ("apply", "reset"):
        (apply if step == "apply" else reset)(sys.argv[2:])
    else:
        {"base": base, "clay": clay, "make": make, "look": look, "finish": finish, "layout": apply_layout,
         "compose": compose}[step]()
