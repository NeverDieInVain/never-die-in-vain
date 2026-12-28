"""Seam fixes in a room's PICTURE (the painting the 3D room reproduces): GPT repaints a small rect round a seam over a
4x canvas of the picture with the rect smudged, registered (ECC) and drift-checked outside the rect, then pasted in.
The room is rebuilt from the fixed picture (build_all.py). Evidence: before/after crops at 2x per fix.

Config: tools/hub3d/rooms/<room>.json "picfix": [[name, x, y, w, h, [rx0, ry0, rx1, ry1], what it should look like], ...]
  (x, y, w, h: the GPT window, 384 x 256 or 256 x 384 picture px; the rect: what is repainted)
usage: HUB3D_ROOM=<room> python tools/hub3d/picfix.py make [name ...]     -> src/picfix/jobs.json (node tools/art_request.mjs)
                                                    apply <name>=<png> ...
                                                    sheet                 -> docs/media/<room>/seams/ crops + seams.json
"""
import json, os, shutil, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

OUT = os.path.join(C.SRC, "picfix")
FIXES = {f[0]: f for f in C.CFG.get("picfix", [])}
BEFORE = os.path.join(OUT, "picture_before.png")
PROMPT = """This is a crop of a finished top-down pixel-art game room (a military mech-pilot base; pixel art drawn at {S}x{S} pixel blocks). One patch of it is SMUDGED: a botched earlier repair left a visible seam there. Repaint ONLY the smudged patch so it joins its surroundings seamlessly, continuing every line, tile seam, edge, colour and the lighting exactly as they run outside the patch:

{WHAT}

Rules: every pixel outside the smudged patch must stay IDENTICAL (do not move, re-frame, redraw or recolour anything else); nothing new: no objects, signs, marks or text that are not described above; the same {S}x{S} pixel blocks, palette and lighting. No text, no border."""


def _pic():
    return np.asarray(Image.open(C.PICTURE).convert("RGB"))


def make(names):
    os.makedirs(OUT, exist_ok=True)
    if not os.path.exists(BEFORE):
        shutil.copy2(C.PICTURE, BEFORE)
    P = _pic()
    jobs = {"items": []}
    for f in FIXES.values():
        name, x, y, w, h, (rx0, ry0, rx1, ry1), what = f[:7]
        if names and name not in names:
            continue
        m = np.zeros(P.shape[:2], np.uint8)
        m[ry0:ry1, rx0:rx1] = 255
        can = cv2.inpaint(np.ascontiguousarray(P[y:y + h, x:x + w]), np.ascontiguousarray(m[y:y + h, x:x + w]), 9, cv2.INPAINT_TELEA)
        if len(f) > 7:  # (a placement guide: a dark polygon where a structure must go, picture px)
            cv2.fillPoly(can, [np.array(f[7], np.int32) - np.array([x, y])], (34, 38, 48))
        b = os.path.join(OUT, name.replace(" ", "_"))
        Image.fromarray(can).resize((w * 4, h * 4), Image.NEAREST).save(b + "_canvas.png")
        pr = PROMPT.format(S=4, WHAT=what)
        open(b + "_prompt.txt", "w").write(pr)
        for t in ("", "b"):
            jobs["items"].append({"name": "picfix-%s-%s%s" % (C.ROOM, name.replace(" ", "_"), t), "prompt": pr,
                                  "size": "%dx%d" % (w * 4, h * 4), "refs": [os.path.relpath(b + "_canvas.png", C.ROOT).replace("\\", "/")]})
    json.dump(jobs, open(os.path.join(OUT, "jobs.json"), "w"), indent=1)
    print("%d jobs" % len(jobs["items"]))


def apply(pairs):
    P = _pic().copy()
    rep_p = os.path.join(OUT, "report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    for pr in pairs:
        name, path = pr.split("=", 1)
        _, x, y, w, h, (rx0, ry0, rx1, ry1), _w = FIXES[name][:7]
        g4 = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
        assert g4.shape[:2] == (h * 4, w * 4), g4.shape
        c4 = np.asarray(Image.open(os.path.join(OUT, name.replace(" ", "_") + "_canvas.png")).convert("RGB")).astype(np.float32)
        t = c4[::4, ::4].astype(int)
        inner = np.zeros((h, w), bool)
        inner[max(0, ry0 - y):ry1 - y, max(0, rx0 - x):rx1 - x] = True
        far = ~cv2.dilate(inner.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
        far4 = cv2.resize(far.astype(np.uint8), (w * 4, h * 4), interpolation=cv2.INTER_NEAREST)
        warp = np.eye(2, 3, dtype=np.float32)
        try:
            _, warp = cv2.findTransformECC(cv2.GaussianBlur(c4.mean(2), (0, 0), 2), cv2.GaussianBlur(g4.mean(2), (0, 0), 2),
                                           warp, cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far4, 5)
        except cv2.error:
            pass
        g4w = cv2.warpAffine(g4, warp, (w * 4, h * 4), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
        small = np.asarray(Image.fromarray(np.clip(g4w, 0, 255).astype(np.uint8)).resize((w, h), Image.BOX)).astype(int)
        drift = np.abs(small - t).max(2)[far]
        r = {"gpt": os.path.basename(path), "drift_mean": float(drift.mean()), "drift_p95": float(np.percentile(drift, 95))}
        r["accepted"] = r["drift_mean"] < 10
        rep[name] = r
        print(name, r)
        if r["accepted"]:
            sub = P[y:y + h, x:x + w]
            sub[inner] = small[inner].astype(np.uint8)
    Image.fromarray(P).save(C.PICTURE)
    json.dump(rep, open(rep_p, "w"), indent=1)


def sheet(outdir=None):
    """Before / after crops at 2x per fix (the rect with 40 px round it) and seams.json."""
    outdir = outdir or os.path.join(C.ROOT, "docs", "media", "hub3d" if C.ROOM == "hub" else "rooms3d/" + C.ROOM, "seams")
    os.makedirs(outdir, exist_ok=True)
    B = np.asarray(Image.open(BEFORE).convert("RGB"))
    A = _pic()
    rep = json.load(open(os.path.join(OUT, "report.json")))
    items = []
    for n, f in enumerate(FIXES.values()):
        name, x, y, w, h, (rx0, ry0, rx1, ry1), what = f[:7]
        if not rep.get(name, {}).get("accepted"):
            continue
        H, W = A.shape[:2]
        b = (max(0, rx0 - 40), max(0, ry0 - 40), min(W, rx1 + 40), min(H, ry1 + 40))
        cw, ch = b[2] - b[0], b[3] - b[1]
        im = Image.new("RGB", (cw * 4 + 8, ch * 2), "white")
        im.paste(Image.fromarray(B[b[1]:b[3], b[0]:b[2]]).resize((cw * 2, ch * 2), Image.NEAREST), (0, 0))
        im.paste(Image.fromarray(A[b[1]:b[3], b[0]:b[2]]).resize((cw * 2, ch * 2), Image.NEAREST), (cw * 2 + 8, 0))
        fn = "seam_%02d_%s.png" % (n, name.replace(" ", "_"))
        im.save(os.path.join(outdir, fn))
        items.append({"room": C.ROOM, "n": n, "name": name, "box": [rx0, ry0, rx1 - rx0, ry1 - ry0], "kind": "painting seam",
                      "fix": "GPT repaint of the patch, registered, drift %.1f" % rep[name]["drift_mean"], "image": fn})
    json.dump(items, open(os.path.join(outdir, "seams.json"), "w"), indent=1)
    print(len(items), "seam crops ->", outdir)


if __name__ == "__main__":
    s = sys.argv[1]
    if s == "make":
        make(sys.argv[2:])
    elif s == "apply":
        apply(sys.argv[2:])
    else:
        sheet()
