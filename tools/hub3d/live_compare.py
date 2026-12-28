"""The live lobby, 3D hub against the painted 2D hub: the same poses (LoungeHub3DTest.shots) screenshot twice, once
as is and once with --lobby2d. Side-by-sides (2D | 3D | difference x8), and the numbers per pose: pixels exact,
within 4 levels, and where they differ.

usage: live_compare.py DIR3D DIR2D OUTDIR
"""
import glob, json, os, sys
import numpy as np
from PIL import Image, ImageDraw


def main(d3, d2, out):
    os.makedirs(out, exist_ok=True)
    res = {}
    for p3 in sorted(glob.glob(os.path.join(d3, "lounge_*3d_*.png"))):
        name = os.path.basename(p3)
        p2 = os.path.join(d2, name)
        if not os.path.exists(p2):
            continue
        a = np.asarray(Image.open(p2).convert("RGB")).astype(int)
        b = np.asarray(Image.open(p3).convert("RGB")).astype(int)
        d = np.abs(a - b).max(2)
        # a pixel that differs but shows what the other shows one screen pixel up / down / left / right: the zoom's
        # texel-edge ties (the lounge camera's sub-pixel position differs with frame timing: physics interpolation)
        nb = np.zeros(d.shape, bool)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nb |= (np.abs(np.roll(np.roll(a, dy, 0), dx, 1) - b).max(2) <= 4)
        res[name[:-4]] = {"exact_pct": float(100 * (d == 0).mean()), "within4_pct": float(100 * (d <= 4).mean()),
                          "within4_or_1px_tie_pct": float(100 * ((d <= 4) | nb).mean()), "max": int(d.max())}
        H, W = d.shape
        sbs = Image.new("RGB", (W * 3 + 16, H + 20), (20, 20, 24))
        sbs.paste(Image.fromarray(a.astype(np.uint8)), (0, 20))
        sbs.paste(Image.fromarray(b.astype(np.uint8)), (W + 8, 20))
        sbs.paste(Image.fromarray(np.clip(d * 8, 0, 255).astype(np.uint8)).convert("RGB"), (2 * W + 16, 20))
        ImageDraw.Draw(sbs).text((6, 4), "%s - live lobby: painted 2D hub (--lobby2d) | 3D hub | difference x8   exact %.2f %%, within 4: %.2f %%"
                                 % (name[:-4], res[name[:-4]]["exact_pct"], res[name[:-4]]["within4_pct"]), fill=(255, 255, 255))
        sbs.save(os.path.join(out, name[:-4] + "_2d_3d_diff.png"))
    json.dump(res, open(os.path.join(out, "live_compare.json"), "w"), indent=1)
    print(json.dumps(res, indent=1))


if __name__ == "__main__":
    main(*sys.argv[1:4])
