"""Turn a hub3d_test run's captures into the evidence set (docs/media/hub3d/).

usage: evidence.py RUNDIR OUTDIR
  RUNDIR: what tools/hub3d_test.gd --out wrote (full_1to1.png, pan_*.png/json, walk_*.png/json, perf.json, walk.avi)
Writes into OUTDIR:
  full_*            the 1:1 render against target.png (side by side, diff x8, 2x crops, stats)
  full_vs_hubpng_*  the same against plain hub.png (the PEEPMASTER and jukebox sprites then count as differences)
  pan_<edge>_*      the follow-camera's window at each edge of its range against the same window of the target
  walk_<n>.png      2x crops round the pilot: 3D render | the 2D lounge's drawing (target + the same sprite
                    pasted at the feet, as the 2D lounge y-sorts it: over everything) | difference
  walk.gif          the windowed run's movie (the screen at zoom 1.35), if ffmpeg is about
  summary.json      every number
"""
import glob, json, os, shutil, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import compare


def main(run, out):
    os.makedirs(out, exist_ok=True)
    tgt = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
    hub = np.asarray(Image.open(C.PICTURE).convert("RGB"))
    summ = {}
    full = np.asarray(Image.open(os.path.join(run, "full_1to1.png")).convert("RGB"))
    Image.fromarray(full).save(os.path.join(out, "full_render_1to1.png"))
    st, d = compare.stats(tgt, full)
    compare.evidence(tgt, full, d, out, "full")
    summ["full_vs_target"] = st
    st2, d2 = compare.stats(hub, full)
    Image.fromarray(np.clip(d2 * 8, 0, 255).astype(np.uint8)).save(os.path.join(out, "full_vs_hubpng_diff_x8.png"))
    summ["full_vs_hub_png"] = {k: v for k, v in st2.items() if k != "worst_blocks"}
    summ["pan"] = {}
    for p in sorted(glob.glob(os.path.join(run, "pan_*.png"))):
        name = os.path.splitext(os.path.basename(p))[0]
        meta = json.load(open(p[:-4] + ".json"))
        ox, oy, w, h = [int(v) for v in meta["window"]]
        ren = np.asarray(Image.open(p).convert("RGB"))
        # the window may run past the picture's edge by the extra pixel row/column: compare the overlap
        hh, ww = min(h, tgt.shape[0] - oy), min(w, tgt.shape[1] - ox)
        t = tgt[oy:oy + hh, ox:ox + ww]
        r = ren[:hh, :ww]
        s, dd = compare.stats(t, r)
        compare.evidence(t, r, dd, out, name, ox, oy)
        s["window"] = [ox, oy, ww, hh]
        summ["pan"][name] = {k: v for k, v in s.items() if k != "worst_blocks"}
        # the screen itself (the window drawn 1.35x, nearest) against the 2D lounge's drawing of the target with
        # its Camera2D at the same place: screen pixel s shows picture pixel floor(tl + (s + 0.5) / zoom)
        sp = os.path.join(run, name.replace("pan_", "screen_") + ".png")
        if os.path.exists(sp) and "tl" in meta:
            scr = np.asarray(Image.open(sp).convert("RGB"))
            tlx, tly = meta["tl"]
            z = meta["zoom"]
            xs = np.floor(tlx + (np.arange(scr.shape[1]) + 0.5) / z).astype(int)
            ys = np.floor(tly + (np.arange(scr.shape[0]) + 0.5) / z).astype(int)
            ref = tgt[np.clip(ys, 0, 1023)[:, None], np.clip(xs, 0, 1535)[None, :]]
            s2d = os.path.join(run, name.replace("pan_", "screen2d_") + ".png")
            if os.path.exists(s2d):  # Godot's own 2D drawing of the target under the same Camera2D: the real reference
                ref = np.asarray(Image.open(s2d).convert("RGB"))
            s2, d2 = compare.stats(ref, scr)
            Image.fromarray(np.concatenate([ref, scr, np.clip(d2 * 8, 0, 255).astype(np.uint8)], 1)).save(
                os.path.join(out, name.replace("pan_", "screen_") + "_ref_screen_diff.png"))
            summ["pan"][name]["screen_1280x720"] = {k: v for k, v in s2.items() if k != "worst_blocks"}
            # differing pixels explained by a texel-edge tie: the screen shows what the reference shows one screen
            # pixel up / down / left / right (the neighbouring picture pixel), and the whole row / column differs
            diff = np.abs(scr.astype(int) - ref.astype(int)).max(2) > 0
            nb = np.zeros_like(diff)
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                sh = np.roll(np.roll(ref, dy, 0), dx, 1)
                nb |= (scr == sh).all(2)
            tie_rows = diff.mean(1) > 0.3
            tie_cols = diff.mean(0) > 0.3
            on_tie = tie_rows[:, None] | tie_cols[None, :]
            summ["pan"][name]["screen_1280x720"]["differing_px"] = int(diff.sum())
            summ["pan"][name]["screen_1280x720"]["differing_px_explained_by_ties"] = int((diff & nb & on_tie).sum())
            summ["pan"][name]["screen_1280x720"]["tie_rows"] = int(tie_rows.sum())
            summ["pan"][name]["screen_1280x720"]["tie_cols"] = int(tie_cols.sum())
    # walk: the 3D frame against the 2D lounge's way (the sprite pasted on top at its feet)
    summ["walk"] = []
    tiles = []
    import raster
    T = raster.load_tris()
    _, invd, _ = raster.rasterize(T)
    zdep = np.where(invd > 0, 1.0 / np.maximum(invd, 1e-12), np.inf)
    R_CARD = 0.4
    for p in sorted(glob.glob(os.path.join(run, "walk_[0-9][0-9].png"))):
        n = os.path.splitext(os.path.basename(p))[0]
        meta = json.load(open(os.path.join(run, n + ".json")))
        fx, fy = [int(v) for v in meta["feet"]]
        ren = np.asarray(Image.open(p).convert("RGB"))
        card = Image.open(os.path.join(run, n + "_card.png")).convert("RGBA")
        two = Image.fromarray(tgt.copy()).convert("RGBA")
        two.alpha_composite(card, (fx - 40, fy - 120))
        two = np.asarray(two.convert("RGB"))
        # the expected 3D frame: the same sprite, but only where it is nearer than the room (its card sits R in
        # front of the feet, on the camera ray): the depth test done here with the reference rasterizer
        dfeet = C.F * C.H / (fy - C.CY)  # (as tools/hub3d_test.gd _place_card)
        dc = dfeet - R_CARD
        cd = np.asarray(card).astype(float)
        exp = tgt.astype(float).copy()
        ys0, xs0 = fy - 120, fx - 40
        for j in range(cd.shape[0]):
            for_y = ys0 + j
            if not (0 <= for_y < 1024):
                continue
            xs = np.arange(xs0, xs0 + cd.shape[1])
            ok = (xs >= 0) & (xs < 1536)
            xs_ok = xs[ok]
            vis = zdep[for_y, xs_ok] > dc
            al = cd[j, ok, 3:4] / 255.0 * vis[:, None]
            exp[for_y, xs_ok] = cd[j, ok, :3] * al + exp[for_y, xs_ok] * (1 - al)
        exp = np.round(exp).astype(np.uint8)
        x0, y0 = max(fx - 90, 0), max(fy - 150, 0)
        x1, y1 = min(fx + 90, 1536), min(fy + 50, 1024)
        a, b = ren[y0:y1, x0:x1], two[y0:y1, x0:x1]
        dd = np.abs(a.astype(int) - b.astype(int)).max(2)
        de = np.abs(ren.astype(int) - exp.astype(int)).max(2)
        summ["walk"].append({"frame": n, "feet": [fx, fy], "px_differing_from_2d_sprite_on_top": int((dd > 4).sum()),
                             "vs_expected_3d": {"exact_pct": float(100 * (de == 0).mean()), "within4_pct": float(100 * (de <= 4).mean()),
                                                "px_over4": int((de > 4).sum()), "max": int(de.max())}})
        sc = 2
        A = Image.fromarray(a).resize((a.shape[1] * sc, a.shape[0] * sc), Image.NEAREST)
        B = Image.fromarray(b).resize((b.shape[1] * sc, b.shape[0] * sc), Image.NEAREST)
        Dm = Image.fromarray(np.clip(dd * 4, 0, 255).astype(np.uint8)).resize((a.shape[1] * sc, a.shape[0] * sc), Image.NEAREST)
        t = Image.new("RGB", (A.width * 3 + 16, A.height + 18), (20, 20, 24))
        t.paste(A, (0, 18)), t.paste(B, (A.width + 8, 18)), t.paste(Dm.convert("RGB"), (2 * A.width + 16, 18))
        ImageDraw.Draw(t).text((4, 3), "%s feet %s: 3D (depth-sorted) | 2D lounge (sprite on top) | difference" % (n, (fx, fy)), fill=(255, 255, 255))
        t.save(os.path.join(out, n + ".png"))
        tiles.append(t)
    perf = os.path.join(run, "perf.json")
    if os.path.exists(perf):
        summ["perf"] = json.load(open(perf))
    avi = os.path.join(run, "walk.avi")
    ff = shutil.which("ffmpeg")
    if os.path.exists(avi) and ff:
        subprocess.run([ff, "-y", "-loglevel", "error", "-i", avi, "-vf", "fps=15,scale=640:-1:flags=neighbor", os.path.join(out, "walk.gif")])
        subprocess.run([ff, "-y", "-loglevel", "error", "-i", avi, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", os.path.join(out, "walk.mp4")])
    json.dump(summ, open(os.path.join(out, "summary.json"), "w"), indent=1)
    print(json.dumps({"full_vs_target": {k: v for k, v in summ["full_vs_target"].items() if k != "worst_blocks"},
                      "pan": summ["pan"], "perf": summ.get("perf")}, indent=1))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
