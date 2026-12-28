"""Wireframe of the blockout (layout.json, or the Blender export mesh_dump.json) projected through the solved
camera onto hub.png: every camera-facing face's outline. Writes the full picture and optional zoomed crops.

usage: wire_overlay.py OUT.png [crop x0 y0 x1 y1 scale OUTCROP.png]... [--mesh mesh_dump.json]
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

GROUP_COL = {"mess": (255, 60, 60), "sofa": (255, 160, 0), "wall": (0, 255, 255), "north": (0, 255, 255),
             "south": (0, 200, 255), "west": (80, 255, 160), "east": (80, 255, 160), "props": (255, 0, 255),
             "floor": (255, 255, 0), "stairs": (160, 120, 255)}


# hexahedron faces (corner indices, counter-clockwise seen from outside)
HEX_FACES = [(3, 2, 6, 7), (7, 6, 5, 4), (0, 3, 7, 4), (2, 1, 5, 6), (1, 0, 4, 5), (0, 1, 2, 3)]


def faces_of_box(b):
    c = np.array(b["corners"])
    out = []
    for f in HEX_FACES:
        p = c[list(f)]
        n = np.cross(p[1] - p[0], p[2] - p[0]) + np.cross(p[2] - p[0], p[3] - p[0])
        out.append((n, p))
    return out


def visible(n, pts):
    c = np.mean(pts, 0)
    cam = np.array([0.0, C.H, C.D])
    return np.dot(n, cam - c) > 1e-9


def draw(path_out, crops, mesh=None):
    base = Image.open(C.PICTURE).convert("RGB")
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    polys = []  # (colour, [image points])
    if mesh is None:
        for b in lay["solids"]:
            col = GROUP_COL.get(b["group"], (255, 255, 255))
            for n, pts in faces_of_box(b):
                if np.linalg.norm(n) > 1e-12 and visible(np.array(n, float), np.array(pts)):
                    polys.append((col, C.project(pts)))
    else:
        md = json.load(open(mesh))
        for o in md["objects"]:
            col = GROUP_COL.get(o.get("group", ""), (255, 255, 255))
            V = np.array(o["verts"])
            for f in o["faces"]:
                pts = V[f]
                n = np.cross(pts[1] - pts[0], pts[2] - pts[0])
                if visible(n, pts):
                    polys.append((col, C.project(pts)))
    full = base.copy()
    d = ImageDraw.Draw(full)
    for col, P in polys:
        d.line([tuple(p) for p in P] + [tuple(P[0])], fill=col)
    full.save(path_out)
    for (x0, y0, x1, y1, sc, out) in crops:
        im = base.crop((x0, y0, x1, y1)).resize(((x1 - x0) * sc, (y1 - y0) * sc), Image.NEAREST)
        dd = ImageDraw.Draw(im)
        for col, P in polys:
            Q = [((p[0] - x0) * sc, (p[1] - y0) * sc) for p in P]
            dd.line(Q + [Q[0]], fill=col, width=1)
        im.save(out)


if __name__ == "__main__":
    args = sys.argv[1:]
    mesh = None
    if "--mesh" in args:
        i = args.index("--mesh")
        mesh = args[i + 1]
        args = args[:i] + args[i + 2:]
    out = args[0]
    crops = []
    rest = args[1:]
    while rest:
        assert rest[0] == "crop"
        crops.append((int(rest[1]), int(rest[2]), int(rest[3]), int(rest[4]), int(rest[5]), rest[6]))
        rest = rest[7:]
    draw(out, crops, mesh)
