#!/usr/bin/env python
"""The trunk's hazards, their collision measured from the meshes themselves (the Developer 2026-11-06: "collision needs to be a bit
stricter, the hitboxes dont match the models, i was hitting stuff that visually i was still quite far from ... mostly the decoration
pieces"). One fat cylinder a prop stood well clear of a lean or a taper; here each prop is cut into height bands and each band's real
outline is filled with circles that stay INSIDE it, so what stops you is always something you can see.

  python tools/fit_prop_collision.py     reads assets/hive/trunk/hive_trunk_props.glb, writes hive_trunk_props_hull.json
                                         (per prop: [{"c": [x, z], "r": r, "y0": y0, "y1": y1}, ...] in the prop's own space)

Run it again after re-exporting the props, then tools/gen_hive_trunk.py.
"""
import json
import os
import struct

import numpy as np
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KITS = {"hive_trunk_props": ("column", "spindle", "slab", "arches", "ovoids"),
        "hive_factory_props": ("crusher", "conveyor", "lattice", "tower", "vats", "conduits", "pustules", "turret")}
GRID = 1.5  # m a cell of the outline
BAND = 10.0  # m a height band
SLICE = 2.5  # m either side of a band's edge: the thin cut measured there
COVER = 0.9  # stop filling a band at this much of its area
MIN_R = 3.0  # a nub thinner than a limb isn't worth a circle
MAX_CIRCLES = 10


def load(kit):
    b = open(os.path.join(ROOT, "assets", "hive", "trunk", kit + ".glb"), "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    data = b[20 + jl + 8:]

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        n = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        t = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
        return np.frombuffer(data, dtype=t, count=a["count"] * n, offset=off).reshape(-1, n).astype(np.float64)

    out = {}
    for nd in j["nodes"]:
        name = nd.get("name", "")
        if "mesh" in nd and name.endswith("_lod0") and name[:-5] in KITS[kit]:
            assert not any(k in nd for k in ("translation", "rotation", "scale")), name
            tris = []
            for pr in j["meshes"][nd["mesh"]]["primitives"]:
                v = acc(pr["attributes"]["POSITION"])
                tris.append(v[acc(pr["indices"]).astype(np.int64).reshape(-1, 3)])
            out[name[:-5]] = np.concatenate(tris)
    return out


def surface_points(tris):
    """Points all over the triangles, no further apart than a cell."""
    pts = []
    for t in tris:
        n = int(max(np.linalg.norm(t[1] - t[0]), np.linalg.norm(t[2] - t[0]), np.linalg.norm(t[2] - t[1])) / (GRID * 0.5)) + 1
        i, k = np.meshgrid(np.arange(n + 1), np.arange(n + 1))
        keep = i + k <= n
        a = i[keep][:, None] / n
        c = k[keep][:, None] / n
        pts.append(t[0] + a * (t[1] - t[0]) + c * (t[2] - t[0]))
    return np.concatenate(pts)


def outline(p, x0, z0, nx, nz):
    """A thin cut through the prop, solid inside."""
    m = np.zeros((nx, nz), bool)
    if len(p):
        m[((p[:, 0] - x0) / GRID).astype(int), ((p[:, 2] - z0) / GRID).astype(int)] = True
    return ndimage.binary_fill_holes(ndimage.binary_closing(m, iterations=2))


def fit_band(m, x0, z0, nx, nz):
    """The largest circles that fit in the band's outline."""
    if not m.any():
        return []
    dist = ndimage.distance_transform_edt(m) * GRID
    xs, zs = np.meshgrid(np.arange(nx), np.arange(nz), indexing="ij")
    left = m.copy()
    area = float(m.sum())
    circles = []
    while left.sum() > area * (1.0 - COVER) and len(circles) < MAX_CIRCLES:
        d = np.where(left, dist, 0.0)
        ci, cj = np.unravel_index(np.argmax(d), d.shape)
        r = float(d[ci, cj])
        if r < MIN_R:
            break
        cx, cz = x0 + (ci + 0.5) * GRID, z0 + (cj + 0.5) * GRID
        circles.append([cx, cz, r])
        left &= np.hypot(xs - ci, zs - cj) * GRID > r
    return circles


def main():
    for kit in KITS:
        fit_kit(kit)


def fit_kit(kit):
    result = {}
    for name, tris in load(kit).items():
        pts = surface_points(tris)
        lo, hi = pts.min(0), pts.max(0)
        x0, z0 = lo[0] - 6 * GRID, lo[2] - 6 * GRID
        nx = int((hi[0] - x0) / GRID) + 7
        nz = int((hi[2] - z0) / GRID) + 7
        n = max(1, round((hi[1] - lo[1]) / BAND))
        step = (hi[1] - lo[1]) / n
        parts = []
        for b in range(n):
            y0 = lo[1] + b * step
            y1 = y0 + step
            # (only what's solid at BOTH edges of the band: on a gentle slope a band's outline at its foot is far outside its top, and a
            # circle fitted to the foot would be a hitbox hanging in the air above the slope)
            m = outline(pts[np.abs(pts[:, 1] - min(y0 + SLICE, y1)) <= SLICE], x0, z0, nx, nz) & outline(pts[np.abs(pts[:, 1] - max(y1 - SLICE, y0)) <= SLICE], x0, z0, nx, nz)
            for cx, cz, r in fit_band(m, x0, z0, nx, nz):
                # (a circle that hardly changes from the band below just grows that one taller: fewer to test)
                for q in parts:
                    if abs(q["y1"] - round(y0, 1)) < 0.2 and np.hypot(q["c"][0] - cx, q["c"][1] - cz) < 2.0 and abs(q["r"] - r) < 2.0:
                        q["y1"] = round(y1, 1)
                        q["r"] = round(min(q["r"], r), 1)
                        break
                else:
                    parts.append({"c": [round(cx, 1), round(cz, 1)], "r": round(r, 1), "y0": round(y0, 1), "y1": round(y1, 1)})
        result[name] = parts
        print(name, len(parts), "circles")
    with open(os.path.join(ROOT, "assets", "hive", "trunk", kit + "_hull.json"), "w", encoding="utf8", newline="\n") as f:
        f.write("{\n" + ",\n".join(' "%s": %s' % (k, json.dumps(v, separators=(",", ":"))) for k, v in result.items()) + "\n}\n")


main()
