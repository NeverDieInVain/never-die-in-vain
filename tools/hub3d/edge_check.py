"""How well the blockout's edges land on the painted ones.

The model is rasterized from the solved camera (raster.py); wherever two neighbouring pixels show different
faces, that boundary is a modelled edge (artificial splits are skipped: floor tile rectangles against each
other or the void). The painting's edges are Canny edges of the target (hub.png + the prop sprites). For every modelled edge pixel: the distance
(px) to the nearest painted edge. Reported overall and per object group; drawn as an overlay (green: within 1 px,
yellow: within 2, red: further).

usage: edge_check.py OUTDIR
Writes OUTDIR/edges_overlay.png, edges_overlay_2x_<region>.png, edges_stats.json
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import raster

REGIONS = {"north": (200, 0, 1240, 320), "west": (20, 220, 330, 820), "east": (1180, 220, 1500, 820),
           "south": (20, 700, 1000, 1024), "mess": (620, 370, 910, 650), "sofa": (190, 540, 490, 770)}


def main(outdir):
    os.makedirs(outdir, exist_ok=True)
    spec = json.load(open(os.path.join(C.SRC, "mesh_spec.json")))
    T = raster.load_tris()
    tri, invd, _ = raster.rasterize(T)
    face = np.where(tri >= 0, T["face"][np.maximum(tri, 0)], -1)
    obj = np.array([f["object"] for f in spec["faces"]] + ["none"])
    fobj = obj[face]  # (-1 -> "none")
    art = cv2.imread(os.path.join(C.SRC, "target.png"))  # (hub.png + the prop sprites)
    can = cv2.Canny(cv2.GaussianBlur(art, (3, 3), 0.8), 40, 100) > 0
    dist = cv2.distanceTransform((~can).astype(np.uint8), cv2.DIST_L2, 5)
    H, W = face.shape
    edge = np.zeros((H, W), bool)
    grp = np.full((H, W), "", object)
    for dy, dx in ((0, 1), (1, 0)):
        a = face[:H - dy, :W - dx]
        b = face[dy:, dx:]
        oa, ob = fobj[:H - dy, :W - dx], fobj[dy:, dx:]
        diff = a != b
        artificial = np.isin(oa, ["floor", "void"]) & np.isin(ob, ["floor", "void"])
        m = diff & ~artificial
        edge[:H - dy, :W - dx] |= m
        g = np.where(oa == "floor", ob, oa)
        sub = grp[:H - dy, :W - dx]
        sub[m] = np.where(np.isin(g[m], ["floor", "void"]), ob[m], g[m])
    # the distance from an edge pixel to the painted edge: best of the pixel and its partner across the boundary
    d = dist.copy()
    d[:, :-1] = np.minimum(d[:, :-1], dist[:, 1:])
    d[:-1, :] = np.minimum(d[:-1, :], dist[1:, :])
    ev = d[edge]
    st = {"edge_pixels": int(edge.sum()), "median_px": float(np.median(ev)), "p90_px": float(np.percentile(ev, 90)),
          "within1_pct": float(100 * (ev <= 1.0).mean()), "within2_pct": float(100 * (ev <= 2.0).mean()), "groups": {}}
    for g in sorted(set(grp[edge])):
        m = edge & (grp == g)
        v = d[m]
        st["groups"][g] = {"pixels": int(m.sum()), "median_px": float(np.median(v)), "p90_px": float(np.percentile(v, 90)),
                           "within1_pct": float(100 * (v <= 1).mean()), "within2_pct": float(100 * (v <= 2).mean())}
    json.dump(st, open(os.path.join(outdir, "edges_stats.json"), "w"), indent=1)
    img = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB")).copy()
    dim = (img * 0.55).astype(np.uint8)
    col = np.where((d <= 1)[..., None], [60, 255, 60], np.where((d <= 2)[..., None], [255, 230, 0], [255, 40, 40]))
    dim[edge] = col[edge]
    Image.fromarray(dim).save(os.path.join(outdir, "edges_overlay.png"))
    for k, (x0, y0, x1, y1) in REGIONS.items():
        Image.fromarray(dim[y0:y1, x0:x1]).resize(((x1 - x0) * 2, (y1 - y0) * 2), Image.NEAREST).save(
            os.path.join(outdir, "edges_overlay_2x_%s.png" % k))
    print(json.dumps({k: v for k, v in st.items() if k != "groups"}, indent=1))
    for g, v in st["groups"].items():
        print("  %-8s %6d px  median %.2f  p90 %.2f  <=1px %.1f%%  <=2px %.1f%%" % (g, v["pixels"], v["median_px"], v["p90_px"], v["within1_pct"], v["within2_pct"]))


if __name__ == "__main__":
    main(sys.argv[1])
