"""BETA density + spacing comparison maps from --beta-dump CSVs (scripts/swarm.gd).

  godot --headless --audio-driver Dummy --path . -- --debug-scene=<id> --beta-dump=<file.csv>[,<seconds>]
  python tools/beta_density_map.py out.png label1=dump1.csv:zone label2=dump2.csv:zone ...

Row 1: BETA per km^2 (250 m cells), one colour scale for every panel, the zone's front line, Laser-class in red.
Row 2: the densest 1 km square of each, every BETA as a dot (same scale: the spacing you'd fly over).
Row 3: spacing: nearest-neighbour distance between BETA, and between formations (centroid to nearest centroid).
"""
import json
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from scipy.spatial import cKDTree

COLS = {"tank": "#c9a227", "grappler": "#7a9a3a", "warrior": "#8a6fb0", "destroyer": "#3d6fb6", "laser": "#d63a2f"}
CELL = 250.0


def load(path):
    rows = [l.strip().split(",") for l in open(path, encoding="utf-8").read().splitlines()[1:] if l.strip()]
    xy = np.array([[float(r[0]), float(r[1])] for r in rows])
    kind = np.array([r[2] for r in rows])
    blob = np.array([int(r[3]) for r in rows])
    asleep = np.array([len(r) > 4 and r[4] == "1" for r in rows])
    # the staged reserves (asleep: not placed on the field yet) are left out, counted in the title
    return xy[~asleep], kind[~asleep], blob[~asleep], int(asleep.sum())


def front(zone):
    try:
        d = json.load(open("data/sorties/zones/%s.json" % zone, encoding="utf-8"))
        return np.array(d["front"]["line"], dtype=float)
    except Exception:
        return None


def main():
    out = sys.argv[1]
    sets = []
    for a in sys.argv[2:]:
        label, rest = a.split("=", 1)
        path, zone = rest.rsplit(":", 1)
        sets.append((label, zone) + load(path))
    n = len(sets)
    fig, ax = plt.subplots(3, n, figsize=(6.2 * n, 17), gridspec_kw={"height_ratios": [1.15, 1.0, 0.62]})
    fig.patch.set_facecolor("white")
    # one window per map around its wall and front line, every window the same size, and one colour scale
    boxes = []
    for s in sets:
        pts = s[2]
        fl = front(s[1])
        if fl is not None:
            pts = np.vstack([pts, fl])
        boxes.append((pts.min(axis=0), pts.max(axis=0)))
    side = max(float((b[1] - b[0]).max()) for b in boxes) + 2000.0
    dens = []
    wins = []
    for s, b in zip(sets, boxes):
        xy = s[2]
        c0 = (b[0] + b[1]) / 2
        x0, x1, z0, z1 = c0[0] - side / 2, c0[0] + side / 2, c0[1] - side / 2, c0[1] + side / 2
        wins.append((x0, x1, z0, z1))
        bx = np.arange(np.floor(x0 / CELL) * CELL, x1 + CELL, CELL)
        bz = np.arange(np.floor(z0 / CELL) * CELL, z1 + CELL, CELL)
        H, _, _ = np.histogram2d(xy[:, 0], xy[:, 1], bins=[bx, bz])
        dens.append((bx, bz, H / (CELL * CELL / 1e6)))
    vmax = max(np.percentile(d[2][d[2] > 0], 99) for d in dens)
    for i, (label, zone, xy, kind, blob, n_res) in enumerate(sets):
        bx, bz, D = dens[i]
        a = ax[0, i]
        Dm = np.ma.masked_where(D.T == 0, D.T)
        im = a.pcolormesh(bx, bz, Dm, cmap="magma_r", vmin=0, vmax=vmax, shading="flat")
        fl = front(zone)
        if fl is not None:
            a.plot(fl[:, 0], fl[:, 1], color="#1f77b4", lw=2.2, label="front line")
        las = xy[kind == "laser"]
        a.scatter(las[:, 0], las[:, 1], s=14, c=COLS["laser"], edgecolors="white", linewidths=0.4, zorder=5, label="Laser-class")
        # densest 1 km square
        T = cKDTree(xy)
        cnt = np.array([len(T.query_ball_point(p, 564.0)) for p in xy])
        c = xy[int(np.argmax(cnt))]
        a.add_patch(plt.Rectangle((c[0] - 500, c[1] - 500), 1000, 1000, fill=False, ec="#00a0a0", lw=1.8))
        a.set_aspect("equal")
        a.set_xlim(wins[i][0], wins[i][1])
        a.set_ylim(wins[i][3], wins[i][2])  # z south: north up
        a.set_title("%s\n%s  -  %d BETA on the field, %d formations\n(+%d staged in reserve 12-15 km back, not shown)" % (label, zone.upper(), len(xy), len(set(blob)), n_res), fontsize=11, weight="bold")
        a.set_xlabel("x (m, east)")
        a.set_ylabel("z (m, south)")
        a.legend(loc="lower left", fontsize=8)
        a.grid(alpha=0.2)
        # zoom
        z = ax[1, i]
        m = (np.abs(xy[:, 0] - c[0]) < 500) & (np.abs(xy[:, 1] - c[1]) < 500)
        for k, col in COLS.items():
            mk = m & (kind == k)
            if mk.any():
                z.scatter(xy[mk, 0] - c[0], xy[mk, 1] - c[1], s=9 if k != "destroyer" else 26, c=col, label="%s (%d)" % (k, mk.sum()))
        z.set_xlim(-500, 500)
        z.set_ylim(500, -500)
        z.set_aspect("equal")
        z.set_title("densest 1 km square (teal box above): %d BETA" % m.sum(), fontsize=11)
        z.set_xlabel("m")
        z.legend(loc="upper right", fontsize=8, markerscale=1.5)
        z.grid(alpha=0.25)
        # spacing
        h = ax[2, i]
        d1, _ = T.query(xy, k=2)
        nn = d1[:, 1]
        cents = np.array([xy[blob == b].mean(axis=0) for b in sorted(set(blob))])
        dc, _ = cKDTree(cents).query(cents, k=2)
        gnn = dc[:, 1]
        h.hist(np.clip(nn, 0, 120), bins=60, range=(0, 120), color="#555")
        h.set_xlabel("distance to nearest BETA (m)")
        h.set_ylabel("BETA")
        h.set_xlim(0, 120)
        txt = ("BETA to BETA: median %.0f m, mean %.0f m\n"
               "formation to nearest formation: median %.0f m, mean %.0f m\n"
               "ground covered: %.1f km^2, %.0f BETA per covered km^2"
               % (np.median(nn), nn.mean(), np.median(gnn), gnn.mean(), (D > 0).sum() * CELL * CELL / 1e6,
                  len(xy) / ((D > 0).sum() * CELL * CELL / 1e6)))
        h.set_title(txt, fontsize=9.5, loc="left")
        h.grid(alpha=0.25)
    cb = fig.colorbar(im, ax=list(ax[0, :]), orientation="horizontal", fraction=0.03, pad=0.08)
    cb.set_label("BETA per km^2 (250 m cells, same scale on every map)")
    fig.suptitle("BETA density and spacing on the field at the fight (kill_in beat, seed 7102, grade B)", fontsize=15, weight="bold", y=0.995)
    fig.savefig(out, dpi=110, bbox_inches="tight")
    print("wrote", out)


if __name__ == "__main__":
    main()
