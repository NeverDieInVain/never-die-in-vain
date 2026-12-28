#!/usr/bin/env python
"""Where the voxel hive's rock is torn or jagged: python tools/hive_rough.py [mesh.bin] [how many]

Every edge of the nearest mesh, by how sharply the surface turns over it: the metres of edge over 45 and 70 degrees for each 1000 m2 of rock,
and the worst 48 m blocks (the world's x, y, z), to go and look at."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hive_slim  # noqa: E402

CELL = 48.0


def main():
    p = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "zones", "hive_voxel_mesh.bin")
    top = int(sys.argv[2]) if len(sys.argv) > 2 else 12
    area, m45, m70, cells = 0.0, 0.0, 0.0, {}
    for _sec, lod, (c, _r, v, _n, _cu, ix) in hive_slim.read_mesh(hive_slim.unpack(open(p, "rb").read())):
        if lod:
            continue
        f = ix.reshape(-1, 3).astype(np.int64)
        fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        a = np.linalg.norm(fn, axis=1)
        area += a.sum() * 0.5
        ok = a > 0.4  # (slivers lean any way at all)
        fn = fn / np.maximum(a, 1e-9)[:, None]
        e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
        t = np.tile(np.arange(len(f)), 3)
        key = e[:, 0] * len(v) + e[:, 1]
        o = np.argsort(key, kind="stable")
        key, e, t = key[o], e[o], t[o]
        s = np.nonzero(key[1:] == key[:-1])[0]
        t0, t1 = t[s], t[s + 1]
        k = ok[t0] & ok[t1]
        s, t0, t1 = s[k], t0[k], t1[k]
        cosv = np.einsum("ij,ij->i", fn[t0], fn[t1])
        ln = np.linalg.norm(v[e[s, 0]] - v[e[s, 1]], axis=1)
        m45 += ln[cosv < 0.7071].sum()
        m70 += ln[cosv < 0.342].sum()
        bad = cosv < 0.6
        mid = (v[e[s[bad], 0]] + v[e[s[bad], 1]]) * 0.5 + np.array(c)
        for q, l in zip(map(tuple, np.floor(mid / CELL).astype(int)), ln[bad]):
            cells[q] = cells.get(q, 0.0) + float(l)
    print("%.2f km2 of rock; sharp edge a 1000 m2: %.2f m over 45 degrees, %.2f m over 70" % (area / 1e6, m45 / area * 1e3, m70 / area * 1e3))
    for q, l in sorted(cells.items(), key=lambda x: -x[1])[:top]:
        print("  %.0f m at %.0f, %.0f, %.0f" % (l, *[(i + 0.5) * CELL for i in q]))


if __name__ == "__main__":
    main()
