"""The clean shell: the hub with its loose furniture (and the furniture's shadows) painted out by GPT.

  make   the mask of what to remove (every prop's silhouette from the solved camera, grown by its shadow: 12 px
         round, 12 more downward (the painted shadows are hard-edged pixel art: all of them must be repainted); wall-hung pieces 3 px), split into GPT-sized windows (384 x 256 or 256 x 384 picture
         px, sent 4x nearest-enlarged: 1536 x 1024 / 1024 x 1536, every 4 x 4 block one game pixel). Per window: the
         canvas (the target with the holes filled flat magenta), references (the same window of hub.png with its
         furniture, and of hub_orig.png), the prompt. Writes src/shell_gpt/<n>_canvas.png ... and jobs.json for
         tools/art_request.mjs.
  apply  GPT's edits, shrunk 4x by box filter (the lobby helper's gpt_patch way), taken ONLY inside the holes; every
         other pixel stays the target's. Each edit's drift outside its holes is measured and reported; an edit that
         drifted is rejected (re-request it). Writes src/shell_gpt.png and src/shell_gpt_report.json.

usage: shell_gpt.py make | apply <n>=<gpt png> ...
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

OUT = os.path.join(C.SRC, "shell_gpt")
HEX_FACES = [(3, 2, 6, 7), (7, 6, 5, 4), (0, 3, 7, 4), (2, 1, 5, 6), (1, 0, 4, 5), (0, 1, 2, 3)]


def prop_silhouettes(lay):
    """{prop: bool mask} of each prop's solids' outlines in the picture (whatever is in front of them)."""
    out = {}
    for s in lay["solids"]:
        if s["group"] != "props":
            continue
        c = np.array(s["corners"])
        m = out.setdefault(s["prop"], np.zeros((C.CAM["image"][1], C.CAM["image"][0]), np.uint8))
        for f in HEX_FACES:
            pts = C.project(c[list(f)])
            cv2.fillPoly(m, [np.round(pts * 16).astype(np.int32)], 1, shift=4)
    return {k: v.astype(bool) for k, v in out.items()}


# signs on the walls just above props: never repainted (GPT garbles lettering)
PROTECT = [tuple(r) for r in C.CFG.get("shell_protect", [])]


def hole_mask(lay):
    sil = prop_silhouettes(lay)
    wall = {s["prop"] for s in lay["solids"] if s.get("wall")}
    M = np.zeros((C.CAM["image"][1], C.CAM["image"][0]), np.uint8)
    for p, m in sil.items():
        m8 = m.astype(np.uint8)
        if p in wall:
            M |= cv2.dilate(m8, np.ones((7, 7), np.uint8))
        else:  # ("hole_grow": px round, or [px round, px more downward]; "hole_down": px more downward)
            hg = C.CFG.get("hole_grow", 12)
            gr, dn = (int(hg[0]), int(hg[1])) if isinstance(hg, list) else (int(hg), int(C.CFG.get("hole_down", 12)))
            g = cv2.dilate(m8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * gr + 1, 2 * gr + 1)))
            down = np.zeros_like(g)
            down[dn:] = g[:-dn]
            M |= g | down
    for x0, y0, x1, y1 in PROTECT:
        M[y0:y1, x0:x1] = 0
    return M.astype(bool), sil


def windows(M):
    """GPT windows over the holes: a list of {x, y, w, h, holes (full-picture bool), after}. A hole too big for one
    window (the mess table with its chairs) is cut in two along its long side; the second half's canvas is made
    from the first half's accepted result (`after`).
    A room's config can give the windows instead ("gpt_windows": [[x, y, w, h, scale], ...], w x h picture px, sent
    scale x enlarged): each takes the holes inside it (2 px in from its edge) not taken by an earlier one, each made
    from the previous one's accepted result. One big 2x window keeps a whole floor in one consistent paint."""
    if C.CFG.get("gpt_windows"):
        wins, left = [], M.copy()
        for x0, y0, W, H, sc in C.CFG["gpt_windows"]:
            r = np.zeros_like(M)
            r[y0 + 2:y0 + H - 2, x0 + 2:x0 + W - 2] = True
            hm = left & r
            left &= ~r
            w = {"x": x0, "y": y0, "w": W, "h": H, "holes": hm, "after": len(wins) - 1 if wins else None}
            if sc != 4:
                w.update(scale=sc, fill="smudge")
            wins.append(w)
        assert not left.any(), ("holes outside the configured gpt_windows", np.argwhere(left)[:3])
        return wins
    n, lab, st, _ = cv2.connectedComponentsWithStats(M.astype(np.uint8))
    comps = sorted(range(1, n), key=lambda i: -st[i, cv2.CC_STAT_AREA])
    done, wins = set(), []

    def place(x, y, w, h):
        W, H = (384, 256) if w + 8 > 256 or w >= h else (256, 384)
        return W, H, int(np.clip(x + w / 2 - W / 2, 0, C.CAM["image"][0] - W)), int(np.clip(y + h / 2 - H / 2, 0, C.CAM["image"][1] - H))

    for i in comps:
        if i in done:
            continue
        x, y, w, h = st[i, :4]
        comp = lab == i
        if w + 8 <= 384 and h + 8 <= 256 or w + 8 <= 256 and h + 8 <= 384:
            W, H, x0, y0 = place(x, y, w, h)
            hm = np.zeros_like(comp)
            for j in comps:
                if j in done:
                    continue
                a, b, c, d = st[j, :4]
                IW_, IH_ = C.CAM["image"]
                # (inside the window, 2 px clear of its edges; or running off the picture where the window meets it)
                if (a >= x0 + 2 or x0 == 0) and (b >= y0 + 2 or y0 == 0) and (a + c <= x0 + W - 2 or x0 + W == IW_ and a + c == IW_)                         and (b + d <= y0 + H - 2 or y0 + H == IH_ and b + d == IH_):
                    hm |= lab == j
                    done.add(j)
            wins.append({"x": x0, "y": y0, "w": W, "h": H, "holes": hm, "after": None})
        elif not ((w + 8 <= 768 and h + 8 <= 512) or (w + 8 <= 512 and h + 8 <= 768)):
            # too big even for a 2x window (the HALL OF HEROES' memorial table with its crates, plants and banners:
            # 1200 px wide): 4x windows over a grid of cells of it, painted in turn (each cell's canvas carries the
            # cells before it as accepted: `after`), so the seams between them are GPT's own continuation
            kx, ky = int(np.ceil((w + 8) / 360.0)), int(np.ceil((h + 8) / 240.0))
            ex, ey = np.linspace(x, x + w, kx + 1), np.linspace(y, y + h, ky + 1)
            for sy in range(ky):
                for sx in range(kx):
                    a, b = int(round(ex[sx])), int(round(ex[sx + 1]))
                    c, d = int(round(ey[sy])), int(round(ey[sy + 1]))
                    hm = np.zeros_like(comp)
                    hm[c:d, a:b] = comp[c:d, a:b]
                    if not hm.any():
                        continue
                    W, H = 384, 256
                    x0 = int(np.clip((a + b) / 2 - W / 2, 0, C.CAM["image"][0] - W))
                    y0 = int(np.clip((c + d) / 2 - H / 2, 0, C.CAM["image"][1] - H))
                    prev = len(wins) - 1 if wins and wins[-1].get("cells") == i else None
                    wins.append({"x": x0, "y": y0, "w": W, "h": H, "holes": hm, "after": prev, "cells": i})
            done.add(i)
        else:  # too big for a 4x window (the mess table with its chairs): one 2x window, 768 x 512 (512 x 768 for a
            # tall one: the hangar's crate stacks along its walls)
            W, H = (512, 768) if (w + 8 <= 512 and h + 8 <= 768 and h > w) else (768, 512)
            x0 = int(np.clip(x + w / 2 - W / 2, 0, C.CAM["image"][0] - W))
            y0 = int(np.clip(y + h / 2 - H / 2, 0, C.CAM["image"][1] - H))
            wins.append({"x": x0, "y": y0, "w": W, "h": H, "holes": comp, "after": None, "scale": 2, "fill": "smudge"})
            done.add(i)
    return wins


SCENE = C.CFG.get("gpt_scene", C.CFG.get("shell_room_words", "a military base's lounge"))  # (what the room is, in the prompts: rooms/<room>.json "gpt_scene"; "shell_room_words" is the same, older name)

PROMPT = """EDIT the FIRST image in place ({W}x{H}: a {S}x nearest-neighbour enlargement of top-down pixel-art game art of {SCENE}; every {S}x{S} block is one game pixel).

The flat MAGENTA areas are holes where loose furniture, props and their drop shadows have been removed. Paint ONLY inside the magenta areas: the bare room as it is underneath. Continue exactly what surrounds each hole: the floor tiles with their grid lines, colours, wear and grime, the yellow lane lines and painted floor markings, the wall faces, trims and skirting, and the soft pools of lamp light on the floor and walls, at the same brightness as just outside the hole.

Rules:
- NO furniture, NO objects, NO plants, NO posters, NO lamps, NO clocks, NO machines, NO pillars, NO shadows of objects inside the holes: empty floor and bare wall only.
- Every pixel outside the magenta areas must stay IDENTICAL to the first image. Do not move, redraw, sharpen or recolour anything else.
- No magenta may remain. Keep the {S}x{S} pixel-art blocks, the palette, the lighting and the outline weight of the first image.
- Keep every line that runs into a hole running straight on through it (lane lines, mat borders, tile seams, wall trims) unless the surroundings show it turning.
- The SECOND image is the same area before the removal (only so you know what was there: do not copy any furniture from it). The THIRD image is the original game art of this area, for style.
No text, no border."""


PROMPT_SMUDGE = """EDIT the FIRST image in place ({W}x{H}: a {S}x nearest-neighbour enlargement of top-down pixel-art game art of {SCENE}; every {S}x{S} block is one game pixel).

There are blurry, smudged patches where loose furniture and props (and their shadows) were removed. Repaint ONLY the smudged patches so that the room simply continues through them, exactly as it is around each patch: the floor tiles and floor mats with their thin dark grid lines running straight and evenly spaced, the yellow lane lines and painted markings, the wall faces (plain flat wall panels with thin vertical seams) with their trims and skirting at the same height as beside the patch, the wear and grime, and the soft lamp light, at the brightness around the patch.

Rules:
- Nothing new: NO furniture, NO objects, NO plants, NO posters, NO lamps, NO clocks, NO machines, NO pillars, NO shutters, NO doors, NO benches or counters, NO steps, NO raised or sunken areas, NO new borders or outlines, NO shadows of objects.
- Every pixel outside the smudged patches must stay IDENTICAL to the first image: do not move, re-frame, redraw or recolour anything else.
- Keep the {S}x{S} pixel-art blocks, the palette and the lighting of the first image.
- The SECOND image is the same area with the furniture still there (only so you know what was removed: do not copy any of it). The THIRD image is the original game art, for style.
No text, no border."""


def make():
    os.makedirs(OUT, exist_ok=True)
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    M, sil = hole_mask(lay)
    tgt = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
    cur_p = os.path.join(C.SRC, "shell_gpt.png")
    cur = np.asarray(Image.open(cur_p).convert("RGB")) if os.path.exists(cur_p) else tgt
    rep_p = os.path.join(C.SRC, "shell_gpt_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    hub = np.asarray(Image.open(C.PICTURE).convert("RGB"))
    orig = np.asarray(Image.open(C.ORIGINAL).convert("RGB"))
    wins = windows(M)
    # every hole not yet painted shows magenta in every canvas (GPT never sees half a table to "complete")
    todo = M.copy()
    for n, w in enumerate(wins):
        if rep.get("w%02d" % n, {}).get("accepted"):
            todo &= ~w["holes"]
    Image.fromarray((M * 255).astype(np.uint8)).save(os.path.join(C.SRC, "shell_holes.png"))
    jobs = {"items": []}
    for n, w in enumerate(wins):
        x0, y0, W, H = w["x"], w["y"], w["w"], w["h"]
        holes = w.pop("holes")[y0:y0 + H, x0:x0 + W]
        w["holes_px"] = int(holes.sum())
        Image.fromarray((holes * 255).astype(np.uint8)).save(os.path.join(OUT, "w%02d_holes.png" % n))
        done = rep.get("w%02d" % n, {}).get("accepted")
        ready = w["after"] is None or rep.get("w%02d" % w["after"], {}).get("accepted")
        if done or not ready:
            continue
        sc = w.get("scale", 4)
        can = cur[y0:y0 + H, x0:x0 + W].copy()
        td = todo[y0:y0 + H, x0:x0 + W]
        if w.get("fill", "smudge") == "smudge":  # (a flat magenta hole reads as a structure to GPT: show a smudge to clean)
            can = cv2.inpaint(np.ascontiguousarray(can), (td * 255).astype(np.uint8), 9, cv2.INPAINT_TELEA)
        else:
            can[td] = (255, 0, 255)
        up = lambda a: Image.fromarray(a).resize((W * sc, H * sc), Image.NEAREST)
        base = os.path.join(OUT, "w%02d" % n)
        up(can).save(base + "_canvas.png")
        up(hub[y0:y0 + H, x0:x0 + W]).save(base + "_ref_hub.png")
        up(orig[y0:y0 + H, x0:x0 + W]).save(base + "_ref_orig.png")
        pr = (PROMPT_SMUDGE if w.get("fill", "smudge") == "smudge" else PROMPT).format(W=W * sc, H=H * sc, S=sc, SCENE=SCENE)
        pr += C.CFG.get("shell_prompt_extra", {}).get("w%02d" % n, "")  # (what this window's architecture is, when GPT needs telling)
        open(base + "_prompt.txt", "w").write(pr)
        jobs["items"].append({"name": "hub3d-shell-w%02d" % n, "prompt": pr, "size": "%dx%d" % (W * sc, H * sc),
                              "refs": [os.path.relpath(base + s, C.ROOT).replace("\\", "/") for s in ("_canvas.png", "_ref_hub.png", "_ref_orig.png")]})
    json.dump(jobs, open(os.path.join(OUT, "jobs.json"), "w"), indent=1)
    json.dump(wins, open(os.path.join(OUT, "windows.json"), "w"), indent=1)
    print("%d windows, %d hole px" % (len(wins), int(M.sum())))
    for n, w in enumerate(wins):
        print(" w%02d" % n, w["x"], w["y"], w["w"], w["h"], w["holes_px"])


def apply(pairs):
    wins = json.load(open(os.path.join(OUT, "windows.json")))
    tgt = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
    prev = os.path.join(C.SRC, "shell_gpt.png")
    shell = np.asarray(Image.open(prev).convert("RGB")).copy() if os.path.exists(prev) else tgt.copy()
    rep_path = os.path.join(C.SRC, "shell_gpt_report.json")
    rep = json.load(open(rep_path)) if os.path.exists(rep_path) else {}
    for pr in pairs:
        n, path = pr.split("=", 1)
        n = int(n)
        w = wins[n]
        x0, y0, W, H = w["x"], w["y"], w["w"], w["h"]
        g = Image.open(path).convert("RGB")
        sc = w.get("scale", 4)
        assert g.size == (W * sc, H * sc), (g.size, W, H)
        holes = np.asarray(Image.open(os.path.join(OUT, "w%02d_holes.png" % n))) > 0
        cv4 = Image.open(os.path.join(OUT, "w%02d_canvas.png" % n)).convert("RGB")
        t = np.asarray(cv4)[::sc, ::sc].astype(int)  # (the canvas this edit was made on, outside its holes)
        magc = (t[..., 0] > 250) & (t[..., 1] < 5) & (t[..., 2] > 250)
        allh = os.path.join(C.SRC, "shell_holes.png")  # (every window's holes: the others' show smudged in this canvas too)
        allh = (np.asarray(Image.open(allh)) > 0)[y0:y0 + H, x0:x0 + W] if os.path.exists(allh) and not w.get("repair") else holes
        far = ~cv2.dilate((holes | allh | magc).astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)  # (away from the holes)
        # GPT tends to re-frame the whole picture slightly (a few px of shift or scale): register its edit to the
        # canvas on the untouched parts (OpenCV ECC, affine, at 4x) before taking anything from it
        g4 = np.asarray(g).astype(np.float32)
        c4 = np.asarray(cv4).astype(np.float32)
        far4 = cv2.resize(far.astype(np.uint8), (W * sc, H * sc), interpolation=cv2.INTER_NEAREST)
        warp = np.eye(2, 3, dtype=np.float32)
        try:
            _, warp = cv2.findTransformECC(cv2.GaussianBlur(c4.mean(2), (0, 0), 2), cv2.GaussianBlur(g4.mean(2), (0, 0), 2),
                                           warp, cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far4, 5)
        except cv2.error:
            pass
        g4w = cv2.warpAffine(g4, warp, (W * sc, H * sc), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
        small = np.asarray(Image.fromarray(np.clip(g4w, 0, 255).astype(np.uint8)).resize((W, H), Image.BOX)).astype(int)
        drift = np.abs(small - t).max(2)[far]
        mag = (small[..., 0] > 200) & (small[..., 1] < 80) & (small[..., 2] > 200) & holes
        r = {"gpt": os.path.basename(path), "drift_mean": float(drift.mean()), "drift_p95": float(np.percentile(drift, 95)),
             "drift_over16_pct": float(100 * (drift > 16).mean()), "magenta_left_px": int(mag.sum()),
             "registration": [[round(float(v), 4) for v in row] for row in warp]}
        r["accepted"] = r["drift_mean"] < 15 and r["magenta_left_px"] < 20
        rep["w%02d" % n] = r
        print("w%02d" % n, r)
        if r["accepted"]:
            sub = shell[y0:y0 + H, x0:x0 + W]
            sub[holes] = small[holes].astype(np.uint8)
    Image.fromarray(shell).save(prev)
    json.dump(rep, open(rep_path, "w"), indent=1)


# Second pass (the Developer's review of the clean shell, 2026-10-17: "fix or look at the red circled areas"):
# repaint parts of the shell that still read wrong, only inside the original holes (pixels GPT painted before):
# (name, window x, y, w, h, repair rect x0 y0 x1 y1, what the architecture is)
REPAIRS = [
    ("poster nook", 60, 140, 384, 256, (117, 236, 241, 322),
     "This is the small poster nook: its back wall is a plain flat wall panel with thin vertical seams, lit evenly, "
     "with its skirting along the bottom; nothing hangs on it."),
    ("quarters alcove", 40, 250, 384, 256, (85, 316, 302, 506),
     "This is the QUARTERS alcove: a warm-lit recess. Its back wall is one plain flat wall panel with the wall lamp on "
     "the left and a soft horizontal orange glow band across it at the lamp's height, the same all the way across; "
     "the wall comes down to a dark skirting line, then a narrow strip of floor tiles meets the alcove's front edge."),
    ("ne nook", 1150, 40, 256, 384, (1225, 95, 1345, 330),
     "This is a small corridor nook: at its back a closed grey rolling shutter door with fine horizontal slats fills "
     "the opening between the two side walls, from the floor up to the lintel; in front of it plain floor tiles."),
    ("sw wall", 20, 540, 256, 384, (40, 560, 145, 815),
     "This is the room's west wall seen from above, leaning: a dark metal wall top (cap) on the left, its inner face "
     "running down to the floor, plain panels with a small amber wall light; then plain floor tiles and the yellow "
     "lane line running straight down beside the wall."),
    # round 3 (the Developer approved, coordinator 2026-10-17: "the smeared, streaky code panel" / "the busy west wall")
    ("quarters alcove wall", 40, 250, 384, 256, (150, 330, 262, 506),
     "This is the QUARTERS alcove: a warm-lit recess. Its back wall is one plain flat wall panel, the same panel as the "
     "part left of the smudge (with the wall lamp): thin vertical panel seams, a soft horizontal orange glow band at "
     "the lamp's height running straight across, then a dark skirting at the bottom where the wall meets a narrow "
     "strip of floor at the alcove's front edge. There is NO bench, NO seat, NO sofa, NO plant, NO notice board in "
     "this alcove: an earlier attempt drew a bench here and was REJECTED. Do NOT draw a bench. Bare wall only."),
    ("west wall lower", 20, 560, 256, 384, (40, 640, 135, 815),
     "This is the lower part of the room's west wall seen from above, leaning: a dark metal wall top (cap) on the "
     "left, then the wall's inner face. Continue the inner face exactly as it looks just above the smudge: the same "
     "plain dark panels with thin trim lines, nothing mounted on it: NO screen, NO TV, NO plant, NO orange or red "
     "stripes. Then plain floor tiles beside it."),
]


# another room's repairs: its config's "repairs" ([name, x, y, w, h, [x0, y0, x1, y1], what] each)
if C.ROOM != "hub":
    REPAIRS = [tuple(r[:5]) + (tuple(r[5]), r[6]) for r in C.CFG.get("repairs", [])]


def repair_make():
    """Canvases for REPAIRS (appended to windows.json as windows 100 + i): the current shell, the repair region's
    hole pixels smudged."""
    wins = json.load(open(os.path.join(OUT, "windows.json")))
    wins = [w for w in wins if not w.get("repair")]
    shell = np.asarray(Image.open(os.path.join(C.SRC, "shell.png")).convert("RGB"))
    HG = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0
    hub = np.asarray(Image.open(C.PICTURE).convert("RGB"))
    orig = np.asarray(Image.open(C.ORIGINAL).convert("RGB"))
    jobs = {"items": []}
    only = sys.argv[2:]
    for i, (name, x0, y0, W, H, (rx0, ry0, rx1, ry1), what) in enumerate(REPAIRS):
        if only and name not in only:
            continue
        n = len(wins)
        m = np.zeros_like(HG)
        m[ry0:ry1, rx0:rx1] = True
        holes = (m & HG)[y0:y0 + H, x0:x0 + W]
        can = cv2.inpaint(np.ascontiguousarray(shell[y0:y0 + H, x0:x0 + W]), (holes * 255).astype(np.uint8), 9, cv2.INPAINT_TELEA)
        base = os.path.join(OUT, "w%02d" % n)
        up = lambda a: Image.fromarray(a).resize((W * 4, H * 4), Image.NEAREST)
        up(can).save(base + "_canvas.png")
        up(hub[y0:y0 + H, x0:x0 + W]).save(base + "_ref_hub.png")
        up(orig[y0:y0 + H, x0:x0 + W]).save(base + "_ref_orig.png")
        Image.fromarray((holes * 255).astype(np.uint8)).save(base + "_holes.png")
        pr = PROMPT_SMUDGE.format(W=W * 4, H=H * 4, S=4, SCENE=SCENE) + "\n\n" + what
        open(base + "_prompt.txt", "w").write(pr)
        wins.append({"x": x0, "y": y0, "w": W, "h": H, "after": None, "repair": name, "holes_px": int(holes.sum())})
        jobs["items"].append({"name": "hub3d-shellfix-w%02d" % n, "prompt": pr, "size": "%dx%d" % (W * 4, H * 4),
                              "refs": [os.path.relpath(base + s, C.ROOT).replace("\\", "/") for s in ("_canvas.png", "_ref_hub.png", "_ref_orig.png")]})
        print("w%02d %s: %d px" % (n, name, int(holes.sum())))
    json.dump(wins, open(os.path.join(OUT, "windows.json"), "w"), indent=1)
    jobs["items"] += [dict(j, name=j["name"].replace("shellfix-", "shellfixb-")) for j in jobs["items"]]
    json.dump(jobs, open(os.path.join(OUT, "jobs_repair.json"), "w"), indent=1)


if __name__ == "__main__":
    if sys.argv[1] == "make":
        make()
    elif sys.argv[1] == "repair":
        repair_make()
    else:
        apply(sys.argv[2:])
