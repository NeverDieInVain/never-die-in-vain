"""Compare a render of the 3D hub with the target picture: numbers + evidence images.

usage: compare.py RENDER.png OUTDIR [--target hub|target] [--label NAME] [--window ox oy]
  RENDER.png  1536 x 1024 (the solved camera, 1:1) or a window of it at (ox, oy) of its own size
Writes OUTDIR/<label>_sbs.png (target | render), <label>_diff_x8.png (|difference| x 8), <label>_crops.png
(2x crops: the doors, walls, the table, PEEPMASTER, the TV corner, the pool table), and prints / returns
the stats: mean abs error (0..255, over RGB), % of pixels exactly equal, % within 4 levels (all channels), the
worst 64 x 64 blocks.
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

CROPS = [("BRIEFING door", (640, 10, 900, 200)), ("HALL OF HEROES", (260, 780, 520, 1000)),
         ("west wall + TV", (30, 480, 200, 820)), ("mess table", (630, 370, 910, 650)),
         ("PEEPMASTER", (1180, 50, 1380, 330)), ("pool table + OFFICES", (1100, 520, 1500, 820)),
         ("HANGAR stairs", (540, 720, 1000, 1024)), ("sofa corner", (200, 540, 490, 770))]
_crops = C.CFG.get("compare_crops") or C.CFG.get("crops")  # (another room's own crops: rooms/<room>.json
if _crops:                                                   #  "compare_crops" (or "crops"): [[name, [x0, y0, x1, y1]], ...])
    CROPS = [(n, tuple(r)) for n, r in _crops]


def stats(a, b, mask=None):
    d = np.abs(a.astype(int) - b.astype(int))
    if mask is None:
        mask = np.ones(d.shape[:2], bool)
    dm = d[mask]
    out = {"pixels": int(mask.sum()), "mean_abs": float(dm.mean()), "exact_pct": float(100 * (dm.max(1) == 0).mean()),
           "within4_pct": float(100 * (dm.max(1) <= 4).mean()), "max": int(dm.max()) if dm.size else 0}
    # worst blocks
    H, W = d.shape[:2]
    blocks = []
    m = d.max(2) * mask
    for y in range(0, H, 64):
        for x in range(0, W, 64):
            blk = d[y:y + 64, x:x + 64][mask[y:y + 64, x:x + 64]]
            if blk.size:
                blocks.append((float(blk.mean()), x, y, float(100 * (blk.max(1) > 4).mean())))
    blocks.sort(reverse=True)
    out["worst_blocks"] = [{"x": x, "y": y, "mean_abs": round(e, 3), "pct_over4": round(p, 2)} for e, x, y, p in blocks[:6]]
    return out, d


def evidence(tgt, ren, d, outdir, label, ox=0, oy=0):
    H, W = tgt.shape[:2]
    sbs = Image.new("RGB", (W * 2 + 8, H), (255, 0, 255))
    sbs.paste(Image.fromarray(tgt), (0, 0))
    sbs.paste(Image.fromarray(ren), (W + 8, 0))
    sbs.save(os.path.join(outdir, label + "_sbs.png"))
    Image.fromarray(np.clip(d * 8, 0, 255).astype(np.uint8)).save(os.path.join(outdir, label + "_diff_x8.png"))
    tiles = []
    for name, (x0, y0, x1, y1) in C.CFG.get("crops", CROPS):  # (a room's own crops: "crops" in its config)
        x0, x1, y0, y1 = x0 - ox, x1 - ox, y0 - oy, y1 - oy
        if x1 <= 0 or y1 <= 0 or x0 >= W or y0 >= H:
            continue
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, W), min(y1, H)
        a = Image.fromarray(tgt[y0:y1, x0:x1]).resize(((x1 - x0) * 2, (y1 - y0) * 2), Image.NEAREST)
        b = Image.fromarray(ren[y0:y1, x0:x1]).resize(((x1 - x0) * 2, (y1 - y0) * 2), Image.NEAREST)
        c = Image.fromarray(np.clip(d[y0:y1, x0:x1] * 8, 0, 255).astype(np.uint8)).resize(((x1 - x0) * 2, (y1 - y0) * 2), Image.NEAREST)
        t = Image.new("RGB", (a.width * 3 + 16, a.height + 18), (20, 20, 24))
        t.paste(a, (0, 18)), t.paste(b, (a.width + 8, 18)), t.paste(c, (2 * a.width + 16, 18))
        ImageDraw.Draw(t).text((4, 3), "%s  -  target | 3D render | diff x8  (2x)" % name, fill=(255, 255, 255))
        tiles.append(t)
    if tiles:
        Wt = max(t.width for t in tiles)
        sheet = Image.new("RGB", (Wt, sum(t.height + 6 for t in tiles)), (20, 20, 24))
        y = 0
        for t in tiles:
            sheet.paste(t, (0, y))
            y += t.height + 6
        sheet.save(os.path.join(outdir, label + "_crops.png"))


def main():
    args = sys.argv[1:]
    ren_path, outdir = args[0], args[1]
    which = "target"
    label = os.path.splitext(os.path.basename(ren_path))[0]
    ox = oy = 0
    if "--target" in args:
        which = args[args.index("--target") + 1]
    if "--label" in args:
        label = args[args.index("--label") + 1]
    if "--window" in args:
        i = args.index("--window")
        ox, oy = int(args[i + 1]), int(args[i + 2])
    os.makedirs(outdir, exist_ok=True)
    tpath = C.PICTURE if which == "hub" else os.path.join(C.SRC, "target.png")
    tgt = np.asarray(Image.open(tpath).convert("RGB"))
    ren = np.asarray(Image.open(ren_path).convert("RGB"))
    tgt = tgt[oy:oy + ren.shape[0], ox:ox + ren.shape[1]]
    st, d = stats(tgt, ren)
    evidence(tgt, ren, d, outdir, label, ox, oy)
    st["render"] = ren_path.replace("\\", "/").split("/")[-1]
    st["against"] = which
    st["window"] = [ox, oy, ren.shape[1], ren.shape[0]]
    json.dump(st, open(os.path.join(outdir, label + "_stats.json"), "w"), indent=1)
    print(json.dumps(st, indent=1))


if __name__ == "__main__":
    main()
