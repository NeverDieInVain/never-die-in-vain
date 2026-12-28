#!/usr/bin/env python3
"""THE OTHER FLIGHT's top-down map (scripts/other_wing.gd): the zone's hillshade, the line, the player's flight's
push route and the other flight's crossing and route, both flights' waves, the Laser-class sites, the start; with a
run's log (--log), the tracks actually flown: the other flight's lead (OTHERWING status lines, every 10 s) and the
player's flight's lead (WPLOG lines: run it with --wplog), and where the other flight lost machines.

  godot --headless --audio-driver Dummy --path . -- --mission=hunt_laser --sortie-roll=...,wing:on --ow-map=DIR/map --quit=2
      (OtherWing._dump_map: DIR/map.json + DIR/map_h.bin; or add --ow-map to a whole run with --owlog --wplog)
  python tools/sortie/other_wing_map.py DIR/map [--log run.log] [--out DIR/map.png]
"""
import argparse
import json
import re

import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Ellipse

ap = argparse.ArgumentParser()
ap.add_argument("base")
ap.add_argument("--log")
ap.add_argument("--out")
a = ap.parse_args()
d = json.load(open(a.base + ".json", encoding="utf-8"))
w, h = d["w"], d["h"]
hs = np.fromfile(a.base + "_h.bin", dtype=np.float32).reshape(h, w)
x0, x1, z0, z1 = d["extent"]
step = d["step"]
# Hillshade (light from the north-west), tinted by height.
gz, gx = np.gradient(hs, step)
nx, ny, nz = -gx, np.ones_like(hs), -gz
n = np.sqrt(nx * nx + ny * ny + nz * nz)
L = np.array([-0.55, 0.65, -0.52])
L = L / np.linalg.norm(L)
shade = np.clip((nx * L[0] + ny * L[1] + nz * L[2]) / n, 0, 1)
hn = (hs - hs.min()) / max(hs.max() - hs.min(), 1.0)
rgb = np.stack([0.30 + 0.35 * hn, 0.36 + 0.30 * hn, 0.28 + 0.28 * hn], -1) * (0.45 + 0.55 * shade[..., None])
if d.get("sea") is not None:
    rgb[hs < d["sea"]] = [0.12, 0.2, 0.32]
fig, ax = plt.subplots(figsize=(8, 8 * (z1 - z0) / (x1 - x0) * 0.62 + 1.2), dpi=130)
ax.imshow(np.clip(rgb, 0, 1), extent=[x0, x1, z1, z0], origin="upper", interpolation="bilinear")
ax.set_xlim(x0, x1)
ax.set_ylim(z1, z0)  # north (-z) up
ax.set_aspect("equal")


def path(pts):
    p = np.array(pts, dtype=float)
    return p[:, 0], p[:, 1]


lx, lz = path(d["line"])
ax.plot(lx, lz, color="#ffd060", lw=2.5, label="the line (the army's trench)")
cs = d["callsign"].capitalize()
px, pz = path(d["player_route"])
ax.plot(px, pz, color="#40d8ff", lw=2.2, ls="--", marker="o", ms=4, label="player's flight: push route (%s)" % d["player_route_name"])
ox, oz = path(d["other_route"])
ax.plot(ox, oz, color="#b49cff", lw=2.2, ls="--", marker="o", ms=4, label="%s Flight: its crossing and route (%s)" % (cs, d["other_route_name"]))
for who, col in (("player", "#40d8ff"), ("other", "#b49cff")):
    for i, wv in enumerate(d["waves"][who]):
        ax.add_patch(Ellipse((wv[0], wv[1]), wv[2] * 2, wv[3] * 2, fc=(1, 0.15, 0.1, 0.35), ec=col, lw=1.5))
        ax.annotate("%s wave %d (%d)" % ("player's" if who == "player" else cs + "'s", i + 1, wv[4]), (wv[0], wv[1]), xytext=(8, -8), textcoords="offset points", fontsize=6.5, color="white")
for i, s in enumerate(d["sites"]):
    c = s["c"]
    hit = i == d["site"]
    ax.plot([c[0]], [c[1]], marker="^", ms=11 if hit else 7, color="#ff3020" if hit else "#a05040", mec="white" if hit else "none")
    ax.annotate(s.get("name", s.get("id", "")) + (" (the Laser-class)" if hit else ""), (c[0], c[1]), xytext=(9, 3), textcoords="offset points", fontsize=7, color="white")
ax.plot([d["start"][0]], [d["start"][1]], marker="s", ms=8, color="#40d8ff", mec="white")
ax.annotate(d.get("start_name", "start"), (d["start"][0], d["start"][1]), xytext=(9, 3), textcoords="offset points", fontsize=7, color="white")
if a.log:
    ow, tk, kia = [], [], []
    for ln in open(a.log, encoding="utf-8", errors="replace"):
        m = re.match(r"OTHERWING \d+ \w+ \w+ lead \((-?\d+), (-?\d+)\)", ln)
        if m:
            ow.append((float(m.group(1)), float(m.group(2))))
        m = re.match(r"WPLOG \S+ \S+ wp \([^)]*\) lead \((-?\d+), (-?\d+)\)", ln)
        if m:
            tk.append((float(m.group(1)), float(m.group(2))))
        m = re.match(r"OTHERWING ([\d.]+) \w+-(\d) \S+ KIA: (.*?) \(phase", ln)
        if m and ow:
            kia.append((ow[-1], m.group(2), m.group(3)))
    if tk:
        x, z = path(tk)
        ax.plot(x, z, color="#40d8ff", lw=1.3, alpha=0.9, label="player's flight: flown (lead)")
    if ow:
        x, z = path(ow)
        ax.plot(x, z, color="#d8c8ff", lw=1.3, alpha=0.95, label="%s Flight: flown (lead)" % cs)
    for (p, n_, why) in kia:
        ax.plot([p[0]], [p[1]], marker="x", ms=9, mew=2, color="#ff4040")
        ax.annotate("%s-%s KIA (%s)" % (cs, n_, why.lower()), p, xytext=(8, 8), textcoords="offset points", fontsize=6.5, color="#ffb0b0")
ax.set_title("LASERJAGD with %s Flight (%s, grade %s)\n%s" % (cs, d["zone"], d["grade"], d["roll"]), fontsize=8)
ax.legend(loc="lower left", fontsize=6.5, framealpha=0.7)
ax.set_xlabel("x (m, east)")
ax.set_ylabel("z (m, south)")
fig.tight_layout()
out = a.out or (a.base + ".png")
fig.savefig(out)
print("wrote", out)
