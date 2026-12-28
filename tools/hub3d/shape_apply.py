"""A room's new SHAPE (its architecture: tools/hub3d/plans.py option "shape", e.g. rooms/bedroom_<n>_plans.py) made
real: GPT's paint-over taken into the room's painting, and the room's build switched to the new architecture.

  HUB3D_ROOM=<room> python tools/hub3d/shape_apply.py paint <take.png>
      GPT's paint-over of the plan canvas, registered (ECC) to the canvas outside the changed area and drift-checked,
      taken ONLY inside the changed area (grown 6 px, a 3 px feathered edge) into the room's picture; the old picture
      kept (config "picture_box"). The shell paint-out (src/shell_gpt.png) follows the new picture wherever it changed,
      so the new walls and furniture are the shell's own, not a prop's.
  HUB3D_ROOM=<room> python tools/hub3d/shape_apply.py config
      the room config's "shape": true (layout.py then applies the option to the measured layout: apply_layout()), the
      new furniture blocks (walk "block_solids"), the lounge layout file's variant: the desk's use point (from
      "desk_at"), "walk_mask" (the painted --lobby2d room collides with the model too).
Then build_all.py.
"""
import json, os, runpy, shutil, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

WORK = os.path.join(C.SRC, "plans")


def option():
    o = runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "rooms", C.ROOM + "_plans.py"))["PLANS"]["shape"]
    rp = os.path.join(WORK, "shape_remove.json")  # (with the props plans.py took out automatically)
    if os.path.exists(rp):
        o["remove"] = sorted(set(o.get("remove", [])) | set(json.load(open(rp))))
    return o


def paint(take):
    MOD = runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "rooms", C.ROOM + "_plans.py"))
    out = os.path.join(C.ROOT, "docs", "media", "rooms3d", MOD.get("MEDIA", C.ROOM), "plans")
    can = np.asarray(Image.open(os.path.join(out, "shape_canvas.png")).convert("RGB")).astype(np.float32)
    ch = np.asarray(Image.open(os.path.join(WORK, "shape_changed.png")).convert("L")) > 0
    g = np.asarray(Image.open(take).convert("RGB").resize((can.shape[1], can.shape[0]), Image.LANCZOS)).astype(np.float32)
    far = ~cv2.dilate(ch.astype(np.uint8), np.ones((25, 25), np.uint8)).astype(bool)
    warp = np.eye(2, 3, dtype=np.float32)
    try:
        _, warp = cv2.findTransformECC(cv2.GaussianBlur(can.mean(2), (0, 0), 1.5), cv2.GaussianBlur(g.mean(2), (0, 0), 1.5), warp,
                                       cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far.astype(np.uint8), 5)
    except cv2.error:
        pass
    gw = cv2.warpAffine(g, warp, (can.shape[1], can.shape[0]), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
    drift = np.abs(gw - can).max(2)[far]
    print("registration", np.round(warp, 4).tolist(), "drift mean %.2f p95 %.1f" % (drift.mean(), np.percentile(drift, 95)))
    if drift.mean() > 10:
        raise SystemExit("drift too high: rejected")
    m = cv2.dilate(ch.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))).astype(np.float32)
    a = cv2.GaussianBlur(m, (0, 0), 1.5)[..., None]
    a = np.clip((a - 0.02) / 0.96, 0, 1) * m[..., None] + (1 - m[..., None]) * 0
    a = np.maximum(a, cv2.dilate(ch.astype(np.uint8), np.ones((5, 5), np.uint8))[..., None].astype(np.float32))
    old = np.asarray(Image.open(C.PICTURE).convert("RGB")).astype(np.float32)
    box = C.CFG.get("picture_box") or C.CFG["picture"].replace(".png", "_box.png")
    if not os.path.exists(os.path.join(C.ROOT, box)):
        shutil.copy2(C.PICTURE, os.path.join(C.ROOT, box))
    new = np.clip(np.round(old * (1 - a) + gw * a), 0, 255).astype(np.uint8)
    Image.fromarray(new).save(C.PICTURE)
    # the shell paint-out: the new picture wherever the picture changed (new walls, the new furniture)
    gp = os.path.join(C.SRC, "shell_gpt.png")
    G = np.asarray(Image.open(gp).convert("RGB")).copy()
    d = cv2.dilate((np.abs(new.astype(int) - old.astype(int)).max(2) > 8).astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    G[d] = new[d]
    Image.fromarray(G).save(gp)
    print("picture: %d px changed; old kept as %s" % (int(d.sum()), box))
    return box


def config(box=None):
    opt = option()
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "rooms", C.ROOM + ".json")
    s = open(p, "rb").read().decode()
    c = json.loads(s)
    c["shape"] = True
    c["picture_box"] = box or c.get("picture_box") or c["picture"].replace(".png", "_box.png")
    walk = c.setdefault("walk", {})
    bl = [a["name"] for a in opt.get("add", []) if a["box"][0][1] < 0.05 and a["box"][1][1] > 0.3]
    walk["block_solids"] = sorted(set(walk.get("block_solids", []) + bl))
    nl = "\r\n" if "\r\n" in s else "\n"
    open(p, "wb").write(json.dumps(c, indent=1).replace("\n", nl).encode())
    # the lounge's layout file: the variant's desk use point and its collision from the model
    lf = C.LAYOUT_FILE
    raw = open(lf, encoding="utf-8").read()
    lay = json.loads(raw)
    tgt = lay
    if "variant" in C.CFG and lay.get("variants"):
        tgt = [v for v in lay["variants"] if int(v["room"]) == int(C.CFG["variant"])][0]
    tgt["walk_mask"] = "res://" + C.CFG["out"].replace("\\", "/") + "/walk_mask.png"
    if "desk_at" in opt:
        x, z = opt["desk_at"]
        px = C.project([x, 0.0, z])[0]
        sc = float(lay.get("scale", 1.0))
        o = (lay.get("image") or [0, 0])[:2]
        tgt["desk"] = [round(o[0] + px[0] * sc, 1), round(o[1] + px[1] * sc, 1)]
        print("desk use point:", tgt["desk"])
    open(lf, "w", encoding="utf-8").write(json.dumps(lay, indent=1, ensure_ascii=False) + ("\n" if raw.endswith("\n") else ""))
    print("config: shape on; block_solids", walk["block_solids"])


def apply_layout(path=None):
    """layout.py: the option applied to the measured layout: solids removed (by name or prop), solids cut by the
    option's holes split round them (in X), the new solids added (group "shape"), the new floor rects."""
    path = path or os.path.join(C.SRC, "layout.json")
    lay = json.load(open(path))
    opt = option()
    rm = set(opt.get("remove", []))
    out = []
    holes = opt.get("holes", [])
    for s in lay["solids"]:
        if s["name"] in rm or (s.get("prop") and s["prop"] in rm):
            continue
        if s["name"] in opt.get("cut_solids", []) and holes:
            cs = np.array(s["corners"], float)
            x0, x1 = cs[:, 0].min(), cs[:, 0].max()
            for (hx0, _, _), (hx1, _, _) in holes:
                for a, b in ((x0, hx0), (hx1, x1)):
                    if b - a > 0.01:
                        c2 = cs.copy()
                        c2[:, 0] = np.where(np.isclose(cs[:, 0], x0), a, np.where(np.isclose(cs[:, 0], x1), b, cs[:, 0]))
                        out.append(dict(s, name="%s %.2f" % (s["name"], a), corners=c2.tolist()))
            continue
        out.append(s)
    for a in opt.get("add", []):
        (x0, y0, z0), (x1, y1, z1) = a["box"]
        cs = [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], [x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]]
        out.append({"name": a["name"], "group": "shape", "corners": cs})
    lay["solids"] = out
    for x0, z0, x1, z1 in opt.get("floors", []):
        lay["floors"].append({"name": "floor shape", "min": [x0, 0.0, z0], "max": [x1, 0.0, z1]})
    json.dump(lay, open(path, "w"), indent=1)
    print("layout: shape applied (%d removed, %d added)" % (len(rm), len(opt.get("add", []))))


if __name__ == "__main__":
    if sys.argv[1] == "paint":
        b = paint(sys.argv[2])
        config(b)
    elif sys.argv[1] == "config":
        config()
    else:
        apply_layout()
