"""Seams in a room's PAINTING fixed by a GPT repaint (opt-in: tools/hub3d/rooms/<room>.json "picture_repairs"), with
registration and a drift guard: the room's own picture is repainted only inside each repair's mask; everything else stays
the painting's, exactly. docs/hub3d_room_pipeline.md "Seams in the painting".

  "picture_repairs": [{"name": "w_strip", "win": [x, y, w, h] (a 384 x 256 or 256 x 384 window, painted at 4x),
                       "mask": [[x0, y0, x1, y1], ...] (picture px: what may be repainted), "keep_props": true
                       (never a prop's own painted pixel: the built room's prop alpha), "what": "what is there"}]

  make [name ...]    the windows from the current picture (after shell_marks.py --picture): the mask smudged (an
                     inpaint, as for the shell: flat colour makes GPT invent), the original as a reference
                     -> src/seams/<name>_canvas.png, _ref.png, _mask.png, jobs.json (node tools/art_request.mjs ...)
  apply name=<png> ...   GPT's take registered to the canvas (ECC, affine, on the pixels away from the mask), its drift
                     outside the mask measured (rejected above 10 levels mean), shrunk to 1x, taken inside the mask only,
                     Poisson-matched to the painting at the mask's edge (no step: GPT's brightness drift goes, its
                     detail stays) -> src/seams/<name>.png (RGBA patch) + seams_report.json
  compose            the room's picture = itself with every accepted patch (shell_marks.py --picture calls this after
                     its steps, so the steps and the patches always rebuild from the pre-fix picture)
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

OUT = os.path.join(C.SRC, "seams")
REPS = {r["name"]: r for r in C.CFG.get("picture_repairs", [])}
PROMPT = """This is a crop of a finished top-down pixel-art game room ({SCENE}), drawn at {S}x{S} pixel blocks. Part of it is SMUDGED (soft blurred colour): repaint ONLY the smudged part, as the same artist would, so it joins the finished art around it seamlessly: the floor tiles' grid lines continue straight across at the same spacing and phase as just outside the smudge, painted lines (lane lines, borders) continue at the same width and colour, the same lighting and the same grain.

{WHAT}

Everything outside the smudge must stay IDENTICAL: do not redraw, recolour, re-frame or shift anything else, and add nothing new: no objects, no shadows of things that are not there, no text. The SECOND image is the same place before (for the style; it may show things that are gone). No border, no frame."""

PROMPT_CLEAN = """This is a crop of a finished top-down pixel-art game room ({SCENE}), drawn at {S}x{S} pixel blocks. It has a few editing flaws to clean up, as the same artist would fix them:

{WHAT}

Keep every object exactly where it is, the same size, shape and colours: only remove the flaws described and repaint the floor and the soft contact shadows there cleanly, the floor tiles' grid lines continuing straight at the same spacing and phase. Do not re-frame, shift or recolour the picture, add nothing new, no text. The SECOND image is the same place in an earlier version (for the style only). No border, no frame."""


def mask_of(r):
    m = np.zeros((C.CAM["image"][1], C.CAM["image"][0]), bool)
    for x0, y0, x1, y1 in r["mask"]:
        m[y0:y1, x0:x1] = True
    for x0, y0, x1, y1 in r.get("keep", []):  # (left exactly as painted: an emblem, a sign)
        m[y0:y1, x0:x1] = False
    if r.get("keep_props", True):
        A = np.asarray(Image.open(os.path.join(C.SRC, "prop_alpha.png"))) > 0
        m &= ~cv2.dilate(A.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    if r.get("floor_only"):  # (only where the room's floor is the front surface: never a gantry's post or hook)
        import shell_marks
        m &= shell_marks.shell_group() == "floor"
    if r.get("keep_marks"):  # (the painted floor markings stay exactly: GPT paints round them)
        import shell_marks
        pic = np.asarray(Image.open(C.PICTURE).convert("RGB"))
        m &= ~cv2.dilate(shell_marks.yellow(pic).astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    return m


def make(only):
    os.makedirs(OUT, exist_ok=True)
    pic = np.asarray(Image.open(C.PICTURE).convert("RGB"))
    orig = np.asarray(Image.open(C.ORIGINAL).convert("RGB"))
    jobs = {"items": []}
    scene = C.CFG.get("gpt_scene", C.CFG.get("shell_room_words", "a military base room"))
    for name, r in REPS.items():
        if only and name not in only:
            continue
        x, y, w, h = r["win"]
        K = int(r.get("scale", 4))  # (4: a 384 x 256 window; 2: 768 x 512)
        m = mask_of(r)[y:y + h, x:x + w]
        can = np.ascontiguousarray(pic[y:y + h, x:x + w])
        if r.get("smudge", True):  # (off: a clean-up of things left in view - the crates stay, their halo goes)
            can = cv2.inpaint(can, (m * 255).astype(np.uint8), 9, cv2.INPAINT_TELEA)
        up = lambda a: Image.fromarray(a).resize((w * K, h * K), Image.NEAREST)
        b = os.path.join(OUT, name)
        up(can).save(b + "_canvas.png")
        up(orig[y:y + h, x:x + w]).save(b + "_ref.png")
        Image.fromarray((m * 255).astype(np.uint8)).save(b + "_mask.png")
        pr = PROMPT.format(SCENE=scene, S=K, WHAT=r["what"]) if r.get("smudge", True) else \
            PROMPT_CLEAN.format(SCENE=scene, S=K, WHAT=r["what"])
        sfx = ("_canvas.png", "_ref.png")
        if r.get("ref", "original") == "none":  # (an original that shows what is gone - the old partition - misleads)
            sfx = sfx[:1]
            pr = pr.split(" The SECOND image")[0] + " No border, no frame."
        jobs["items"].append({"name": "seam-%s-%s" % (C.ROOM, name), "prompt": pr, "size": "%dx%d" % (w * K, h * K),
                              "refs": [os.path.relpath(b + s, C.ROOT).replace("\\", "/") for s in sfx]})
        print(name, int(m.sum()), "px")
    json.dump(jobs, open(os.path.join(OUT, "jobs.json"), "w"), indent=1)


def apply(pairs):
    import shadows
    rep_p = os.path.join(OUT, "seams_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    for pr in pairs:
        name, path = pr.split("=", 1)
        r = REPS[name]
        x, y, w, h = r["win"]
        K = int(r.get("scale", 4))
        b = os.path.join(OUT, name)
        m = np.asarray(Image.open(b + "_mask.png")) > 0
        c4 = np.asarray(Image.open(b + "_canvas.png").convert("RGB")).astype(np.float32)
        g4 = np.asarray(Image.open(path).convert("RGB").resize((w * K, h * K), Image.LANCZOS)).astype(np.float32)
        far = ~cv2.dilate(m.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
        far4 = cv2.resize(far.astype(np.uint8), (w * K, h * K), interpolation=cv2.INTER_NEAREST)
        warp = np.eye(2, 3, dtype=np.float32)
        try:
            _, warp = cv2.findTransformECC(cv2.GaussianBlur(c4.mean(2), (0, 0), 2), cv2.GaussianBlur(g4.mean(2), (0, 0), 2), warp,
                                           cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far4, 5)
        except cv2.error:
            pass
        g4w = cv2.warpAffine(g4, warp, (w * K, h * K), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
        small = np.asarray(Image.fromarray(np.clip(g4w, 0, 255).astype(np.uint8)).resize((w, h), Image.BOX))
        t = c4[::K, ::K].astype(int)
        drift = np.abs(small.astype(int) - t).max(2)[far]
        res = {"gpt": os.path.basename(path), "drift_mean": float(drift.mean()), "drift_p95": float(np.percentile(drift, 95)),
               "registration": [[round(float(v), 4) for v in row] for row in warp]}
        res["accepted"] = res["drift_mean"] < 10
        print(name, res)
        rep[name] = res
        if res["accepted"]:
            # Poisson-matched at the mask's edge to the painting (the window's own pixels): no step, GPT's detail
            pic = np.asarray(Image.open(C.PICTURE).convert("RGB"))[y:y + h, x:x + w]
            fixed = shadows.poisson(small, pic, m, m)
            patch = np.dstack([fixed, (m * 255).astype(np.uint8)])
            Image.fromarray(patch, "RGBA").save(b + ".png")
    json.dump(rep, open(rep_p, "w"), indent=1)
    compose()


def compose():
    rep_p = os.path.join(OUT, "seams_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    pic = np.asarray(Image.open(C.PICTURE).convert("RGB")).copy()
    n = 0
    for name, r in REPS.items():
        p = os.path.join(OUT, name + ".png")
        if not (rep.get(name, {}).get("accepted") and os.path.exists(p)):
            continue
        x, y, w, h = r["win"]
        pt = np.asarray(Image.open(p).convert("RGBA"))
        on = pt[..., 3] > 0
        pic[y:y + h, x:x + w][on] = pt[..., :3][on]
        n += 1
    Image.fromarray(pic).save(C.PICTURE)
    print("picture: %d GPT seam patches" % n)


if __name__ == "__main__":
    if sys.argv[1] == "make":
        make(sys.argv[2:])
    elif sys.argv[1] == "apply":
        apply(sys.argv[2:])
    else:
        compose()
