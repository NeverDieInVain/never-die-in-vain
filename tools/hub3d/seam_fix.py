"""Seam repairs in a room's PICTURE (the painting the room is built from and the --lobby2d lobby draws): paint-out
joins, GPT patch edges, halos, shadow steps. Configured per room (opt-in) in tools/hub3d/rooms/<room>.json
"seam_fix": [{"n": 1, "name": "...", "box": [x, y, w, h] (where the seam is, for the evidence), "kind": "...",
              "fix": "...", "source": "gpt" | "image", "win": [x, y, w, h] (gpt: the 4x window, 256x384 / 384x256),
              "mask": [[x0, y0, x1, y1], ...] and/or "mask_png": "path" (the pixels rewritten), "image": "path"
              (source "image": the room's own exact pixels, e.g. the undressed painting), "what": "prompt detail"}]

  make            "image" items are applied at once; "gpt" items get a 4x canvas (the mask smudged, as the shell
                  paint-out does) and a job in src/seams/jobs.json (node tools/art_request.mjs <it>)
  apply n=<png>   GPT's edit registered to the canvas (ECC affine, outside the mask), drift-checked outside the mask
                  (rejected over 10 levels mean), its pixels taken ONLY inside the mask -> src/seams/patch_<n>.png
  reapply         every stored patch composed onto the picture again (after a dress.py finish rewrote it)
The first run keeps the picture as it was in src/seams/base.png; every step starts from it plus the stored patches.
Then build_all.py.
usage: HUB3D_ROOM=<room> python tools/hub3d/seam_fix.py make | apply n=<png> ... | reapply
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

OUT = os.path.join(C.SRC, "seams")
ITEMS = {int(it["n"]): it for it in C.CFG.get("seam_fix", [])}
REP_P = os.path.join(OUT, "report.json")


def _rep():
    return json.load(open(REP_P)) if os.path.exists(REP_P) else {}


def _base():
    os.makedirs(OUT, exist_ok=True)
    bp = os.path.join(OUT, "base.png")
    if not os.path.exists(bp):
        Image.open(C.PICTURE).convert("RGB").save(bp)
    return np.asarray(Image.open(bp).convert("RGB"))


def mask_of(it):
    H, W = C.CAM["image"][1], C.CAM["image"][0]
    m = np.zeros((H, W), bool)
    for x0, y0, x1, y1 in it.get("mask", []):
        m[y0:y1, x0:x1] = True
    if it.get("mask_png"):
        m |= np.asarray(Image.open(os.path.join(C.ROOT, it["mask_png"])).convert("L")) > 0
    return m


def compose(save=True):
    pic = _base().copy()
    rep = _rep()
    for n in sorted(ITEMS):
        pp = os.path.join(OUT, "patch_%02d.png" % n)
        if rep.get(str(n), {}).get("accepted") and os.path.exists(pp):
            pt = np.asarray(Image.open(pp).convert("RGBA"))
            on = pt[..., 3] > 0
            pic[on] = pt[on, :3]
    if save:
        Image.fromarray(pic).save(C.PICTURE)
    return pic


def _store(n, pic_new, m, info):
    pt = np.zeros(pic_new.shape[:2] + (4,), np.uint8)
    pt[m, :3] = pic_new[m]
    pt[m, 3] = 255
    Image.fromarray(pt).save(os.path.join(OUT, "patch_%02d.png" % n))
    rep = _rep()
    rep[str(n)] = dict(info, accepted=True, px=int(m.sum()))
    json.dump(rep, open(REP_P, "w"), indent=1)


PROMPT = """EDIT the FIRST image in place ({W}x{H}: a 4x nearest-neighbour enlargement of top-down pixel-art game art of {SCENE}; every 4x4 block is one game pixel).

There are blurry, smudged patches. Repaint ONLY the smudged patches so that the room simply continues through them, exactly as it is around each patch, as crisp pixel art: the floor tiles with their thin dark grid lines running straight and evenly spaced, the painted lane lines straight and unbroken, the wall faces with their trims, the soft lamp light and shadows at the brightness around the patch. {WHAT}

Rules:
- Nothing new: no objects, no furniture, no plants, no signs, no text, no new borders or outlines, no halos.
- Every pixel outside the smudged patches must stay IDENTICAL to the first image: do not move, re-frame, redraw or recolour anything else.
- Keep the 4x4 pixel-art blocks, the palette and the lighting of the first image.
No text, no border."""


def make():
    cur = compose(save=True)
    rep = _rep()
    jobs = {"items": []}
    for n, it in sorted(ITEMS.items()):
        if rep.get(str(n), {}).get("accepted"):
            continue
        m = mask_of(it)
        if it.get("source") in ("image", "row", "lean"):
            new = cur.copy()
            if it["source"] == "lean":  # (a leaning wall face: each pixel from the clean painted rows `band` [ya, yb),
                ya, yb = it["band"]     #  ping-ponged, along the wall's lean (`lean` px of x per px of y))
                ys, xs = np.nonzero(m)
                k_ = (ys - ya) % (2 * (yb - ya))
                sy = np.where(k_ < yb - ya, ya + k_, yb - 1 - (k_ - (yb - ya)))
                sx = np.clip(np.round(xs - float(it["lean"]) * (ys - sy)).astype(int), 0, cur.shape[1] - 1)
                new[ys, xs] = cur[sy, sx]
                it = dict(it, image="lean %s from rows %d..%d" % (it["lean"], ya, yb))
            elif it["source"] == "image":
                src = np.asarray(Image.open(os.path.join(C.ROOT, it["image"])).convert("RGB"))
                new[m] = src[m]
            else:  # (a band uniform along its rows - a wall cap seen front-on: each row from its clean columns
                #  src_x [a, b), ping-ponged)
                a, b = it["src_x"]
                ys, xs = np.nonzero(m)
                k_ = (xs - a) % (2 * (b - a))
                sx = np.where(k_ < b - a, a + k_, b - 1 - (k_ - (b - a)))
                new[ys, xs] = cur[ys, sx]
                it = dict(it, image="rows %d..%d" % (a, b))
            _store(n, new, m, {"source": it["image"]})
            cur = compose(save=True)
            print("%02d %s: %d px from %s" % (n, it["name"], m.sum(), it["image"]))
            continue
        x, y, W, H = it["win"]
        can = cv2.inpaint(np.ascontiguousarray(cur[y:y + H, x:x + W]), (m[y:y + H, x:x + W] * 255).astype(np.uint8), 7, cv2.INPAINT_TELEA)
        base = os.path.join(OUT, "s%02d" % n)
        Image.fromarray(can).resize((W * 4, H * 4), Image.NEAREST).save(base + "_canvas.png")
        Image.fromarray(cur[y:y + H, x:x + W]).resize((W * 4, H * 4), Image.NEAREST).save(base + "_ref.png")
        pr = PROMPT.format(W=W * 4, H=H * 4, SCENE=C.CFG.get("gpt_scene", "a military base's room"), WHAT=it.get("what", ""))
        open(base + "_prompt.txt", "w").write(pr)
        jobs["items"].append({"name": "seam-%s-s%02d" % (C.ROOM, n), "prompt": pr, "size": "%dx%d" % (W * 4, H * 4),
                              "refs": [os.path.relpath(base + "_canvas.png", C.ROOT).replace("\\", "/")]})
        print("%02d %s: gpt window %s, %d px" % (n, it["name"], it["win"], m[y:y + H, x:x + W].sum()))
    json.dump(jobs, open(os.path.join(OUT, "jobs.json"), "w"), indent=1)


def apply(pairs):
    cur = compose(save=False)
    for pr in pairs:
        n, path = pr.split("=", 1)
        n = int(n)
        it = ITEMS[n]
        x, y, W, H = it["win"]
        m = mask_of(it)[y:y + H, x:x + W]
        c4 = np.asarray(Image.open(os.path.join(OUT, "s%02d_canvas.png" % n)).convert("RGB")).astype(np.float32)
        g4 = np.asarray(Image.open(path).convert("RGB").resize((W * 4, H * 4), Image.LANCZOS)).astype(np.float32)
        far = ~cv2.dilate(m.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
        far4 = cv2.resize(far.astype(np.uint8), (W * 4, H * 4), interpolation=cv2.INTER_NEAREST)
        warp = np.eye(2, 3, dtype=np.float32)
        try:
            _, warp = cv2.findTransformECC(cv2.GaussianBlur(c4.mean(2), (0, 0), 2), cv2.GaussianBlur(g4.mean(2), (0, 0), 2),
                                           warp, cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far4, 5)
        except cv2.error:
            pass
        g4w = cv2.warpAffine(g4, warp, (W * 4, H * 4), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
        small = np.asarray(Image.fromarray(np.clip(g4w, 0, 255).astype(np.uint8)).resize((W, H), Image.BOX)).astype(int)
        drift = np.abs(small - cur[y:y + H, x:x + W].astype(int)).max(2)[far]
        info = {"gpt": os.path.basename(path), "drift_mean": float(drift.mean()), "drift_p95": float(np.percentile(drift, 95)),
                "registration": [[round(float(v), 4) for v in r] for r in warp]}
        print("%02d" % n, info)
        if info["drift_mean"] >= 10:
            print("   REJECTED (drift)")
            continue
        if it.get("blend", True):
            # (seamless: GPT's pixels keep their detail, its brightness drift is taken out by a membrane (Laplace)
            #  correction that matches the picture all round the mask's edge)
            import shell_retouch as SR
            D = cur[y:y + H, x:x + W].astype(float) - small.astype(float)
            corr = SR.membrane(D, m, ~m)
            small = np.clip(np.round(small + np.where(m[..., None], corr, 0)), 0, 255).astype(int)
        new = cur.copy()
        sub = new[y:y + H, x:x + W]
        sub[m] = small[m].astype(np.uint8)
        full = np.zeros(cur.shape[:2], bool)
        full[y:y + H, x:x + W] = m
        _store(n, new, full, info)
        cur = new
    compose(save=True)


if __name__ == "__main__":
    step = sys.argv[1]
    if step == "make":
        make()
    elif step == "apply":
        apply(sys.argv[2:])
    elif step == "reapply":
        compose(save=True)
        print("patches recomposed onto", C.CFG["picture"])
