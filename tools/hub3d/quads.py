"""The scene as quads straight from layout.json (before Blender): every solid's faces (no bottoms), the floor rectangles
and the void, with their kind (shell / prop / void) and owner. Plus a rasterizer input built from them, for the
steps that run before the Blender build (the shell's holes, the props' alpha, the shadows).
"""
import json, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

HEX_FACES = [(3, 2, 6, 7), (7, 6, 5, 4), (0, 3, 7, 4), (2, 1, 5, 6), (1, 0, 4, 5)]  # front, top, west, east, back
FACE_NAMES = ["front", "top", "west", "east", "back"]


def load_layout():
    return json.load(open(os.path.join(C.SRC, "layout.json")))


def quads(lay=None):
    lay = lay or load_layout()
    out = []
    for s in lay["solids"]:
        c = np.array(s["corners"], float)
        prop = s.get("prop")
        for fi, f in enumerate(HEX_FACES):
            out.append({"kind": "prop" if prop else "shell", "group": s["group"], "prop": prop, "set": s.get("set"),
                        "solid": s["name"], "face": FACE_NAMES[fi], "corners": c[list(f)]})
    for fl in lay["floors"]:
        (x0, _, z0), (x1, _, z1) = fl["min"], fl["max"]
        out.append({"kind": "shell", "group": "floor", "prop": None, "set": None, "solid": fl["name"], "face": "top",
                    "corners": np.array([(x0, 0, z1), (x1, 0, z1), (x1, 0, z0), (x0, 0, z0)], float)})
    out.append({"kind": "void", "group": "void", "prop": None, "set": None, "solid": "void", "face": "front",
                "corners": np.array(lay["void"]["corners"], float)})
    return out


def tris(qs, keep=lambda q: True):
    """raster.py input from quads (UVs unused); 'face' = the quad's index in qs."""
    P, F = [], []
    for i, q in enumerate(qs):
        if not keep(q):
            continue
        c = q["corners"]
        for t in ((0, 1, 2), (0, 2, 3)):
            P.append(c[list(t)])
            F.append(i)
    n = len(P)
    return {"P": np.array(P), "UV": np.zeros((n, 3, 2)), "atlas": np.zeros(n, int), "face": np.array(F), "obj": np.zeros(n, int)}


def glow_regions(shape=None):
    """The room's glow decals (opt-in: tools/hub3d/rooms/<room>.json "glows": [{"prop": name, "rect": [x0, y0, x1,
    y1]}, ...]): light a prop throws on the floor (a candle's reflection, a lantern's pool), painted in the picture.
    Returns [(prop, mask)] (the rect as a picture-sized bool mask; an earlier entry keeps a shared pixel)."""
    W, H = C.CAM["image"] if shape is None else (shape[1], shape[0])
    out, taken = [], np.zeros((H, W), bool)
    for g in C.CFG.get("glows", []):
        m = np.zeros((H, W), bool)
        x0, y0, x1, y1 = g["rect"]
        m[y0:y1, x0:x1] = True
        m &= ~taken
        taken |= m
        out.append((g["prop"], m))
    return out


def plane_of(q):
    """(unit normal, offset) of a planar quad: n . P = off."""
    c = q["corners"]
    n = np.cross(c[1] - c[0], c[2] - c[0]) + np.cross(c[2] - c[0], c[3] - c[0])
    n = n / np.linalg.norm(n)
    return n, float(n @ c[0])
