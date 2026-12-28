"""An edit demo for any converted room (docs/hub3d_match_test.md "Proof of ease"): props or whole sets moved (and
copied) in the built room, rendered before and after from the room's camera with the exact software rasterizer
(soft_render.py: what the GPU draws, >= 99.99 % within 4 levels of it), so it shows what a move in Blender or a
`position` change in Godot gives: each prop takes its own pixels, its shadow and its glow with it and leaves bare
floor.

usage: HUB3D_ROOM=<room> python tools/hub3d/edit_demo.py OUTDIR EDITS.json
EDITS.json: {"edits": [{"set": "set_<name>" | "prop": "<name>", "move": [dx, dy, dz] (m: X east, Y up, Z south),
                         "copy": false, "about": "..."}, ...],
             "crops": [[name, [x0, y0, x1, y1]], ...]}
Writes OUTDIR/before.png, after.png, changed_pixels.png, edits.json, <crop>_2x.png (before | after).
"""
import json, os, shutil, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import raster
import soft_render


def main(out, edits_path):
    os.makedirs(out, exist_ok=True)
    E = json.load(open(edits_path))
    spec = json.load(open(os.path.join(C.SRC, "mesh_spec.json")))
    T = raster.load_tris()
    before = soft_render.render(T=T, spec=spec)
    # each triangle's prop (props, shadows and glows carry their prop) and that prop's set
    fprop = np.array([f.get("prop") or "" for f in spec["faces"]], object)
    tprop = fprop[T["face"]]
    pset = {p: "set_" + v["set"] for p, v in spec["props"].items()}
    tset = np.array([pset.get(p, "") for p in tprop], object)
    P, keep = T["P"].copy(), []
    extra = []
    for e in E["edits"]:
        sel = (tset == e["set"]) if "set" in e else (tprop == e["prop"])
        assert sel.any(), e
        mv = np.array(e["move"], float)
        if e.get("copy"):
            extra.append((sel, mv))
        else:
            P[sel] = P[sel] + mv
    T2 = dict(T, P=P)
    for sel, mv in extra:  # (a copy: the same triangles again, moved)
        for k in ("UV", "atlas", "face", "obj"):
            T2[k] = np.concatenate([T2[k], T[k][sel]])
        T2["P"] = np.concatenate([T2["P"], T["P"][sel] + mv])
    after = soft_render.render(T=T2, spec=spec)
    Image.fromarray(before).save(os.path.join(out, "before.png"))
    Image.fromarray(after).save(os.path.join(out, "after.png"))
    d = np.abs(after.astype(int) - before.astype(int)).max(2) > 0
    v = (after * 0.45).astype(np.uint8)
    v[d] = (255, 60, 60)
    Image.fromarray(v).save(os.path.join(out, "changed_pixels.png"))
    for name, (x0, y0, x1, y1) in E.get("crops", []):
        w, h, sc = x1 - x0, y1 - y0, 2
        c = Image.new("RGB", (w * sc * 2 + 8, h * sc), (255, 0, 255))
        c.paste(Image.fromarray(before).crop((x0, y0, x1, y1)).resize((w * sc, h * sc), Image.NEAREST), (0, 0))
        c.paste(Image.fromarray(after).crop((x0, y0, x1, y1)).resize((w * sc, h * sc), Image.NEAREST), (w * sc + 8, 0))
        c.save(os.path.join(out, name + "_2x.png"))
    shutil.copy(edits_path, os.path.join(out, "edits.json"))
    print("changed px:", int(d.sum()))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
