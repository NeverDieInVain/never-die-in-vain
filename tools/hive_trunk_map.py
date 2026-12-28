#!/usr/bin/env python
"""A map of the Hive's trunk from data/zones/hive_trunk_layout.json: from above, and a side view of the descent.

  python tools/hive_trunk_map.py [out.png]     default deliverables/hive_map/tunnels_v2/trunk_map.png
"""
import json
import math
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker
from matplotlib.patches import Circle, Polygon
from matplotlib.collections import PolyCollection

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
L = json.load(open(os.path.join(ROOT, "data", "zones", "hive_trunk_layout.json"), encoding="utf8"))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "deliverables", "hive_map", "tunnels_v2", "trunk_map.png")
BG, INK, DIM = "#0c0f14", "#e6e8ec", "#8b93a1"
TUNNEL, SIDE, CAVERN, CORE = "#8a8f99", "#9b7bd0", "#3f7dff", "#39d0bd"
WEST = "#d29a4e"  # (2026-11-11: the west way down; SIDE is the east way's, on from the Kiln)
COL = {"foundry": CAVERN, "refinery": CAVERN, "kiln": CAVERN, "mill": CAVERN, "smelter": CAVERN, "core": CORE, "side": SIDE, "side_down": SIDE, "east": SIDE, "east_down": SIDE,
       "west": WEST, "west_down": WEST}
NAMES = {"outer": "OUTER", "middle": "MIDDLE", "fork": "JUNCTION", "throat": "THROAT", "deep": "THE HALL", "side": "EAST WAY", "descent1": "DESCENT 1", "foundry": "THE FOUNDRY",
         "descent2": "DESCENT 2", "refinery": "THE REFINERY", "descent3": "DESCENT 3", "core": "THE CORE", "side_down": "", "kiln": "THE KILN",
         "fork2": "SECOND FORK", "west": "WEST WAY", "mill": "THE MILL", "west_down": "", "east": "", "smelter": "THE SMELTER", "east_down": ""}
BIG = ("foundry", "refinery", "kiln", "core", "mill", "smelter")
RIGHT = ("core", "kiln", "throat", "deep", "side", "smelter")
ports = L["ports"]
fig = plt.figure(figsize=(17, 11), facecolor=BG)
ax = fig.add_axes([0.02, 0.02, 0.58, 0.9], facecolor=BG)
ax2 = fig.add_axes([0.63, 0.5, 0.35, 0.42], facecolor=BG)
leg = fig.add_axes([0.63, 0.05, 0.35, 0.38], facecolor=BG)
leg.axis("off")

for sec in L["nav"]["sections"]:
    v = sec["verts"]
    polys = [[(v[int(i)][0], -v[int(i)][2]) for i in p] for p in sec["polys"]]
    ax.add_collection(PolyCollection(polys, facecolors=COL.get(sec["name"], TUNNEL), edgecolors="none", alpha=0.95))
    xs = [q[0] for p in polys for q in p]
    zs = [q[1] for p in polys for q in p]
    if NAMES.get(sec["name"]):
        big = sec["name"] in BIG
        side = 1 if sec["name"] in RIGHT else -1
        cx, cz = sum(xs) / len(xs), sum(zs) / len(zs)
        ax.annotate(NAMES[sec["name"]], (cx, cz), xytext=(cx + side * (900 if big else 480), cz + {"side": -420, "fork": 280}.get(sec["name"], 0)), color=COL.get(sec["name"], INK) if big else DIM, fontsize=12 if big else 9, fontweight="bold" if big else "normal",
                    ha="left" if side > 0 else "right", va="center", arrowprops=dict(arrowstyle="-", color="#3a4150", lw=0.8)) if sec["name"] != "core" else             ax.annotate(NAMES["core"], (cx, cz), xytext=(cx + 2600, cz + 900), color=CORE, fontsize=12, fontweight="bold", ha="left", va="center", arrowprops=dict(arrowstyle="-", color="#3a4150", lw=0.8))

for p in L["defences"]:
    k = p["kind"] == "pustule"
    ax.plot(p["p"][0], -p["p"][2], "o" if k else "^", color="#d6dd2e" if k else "#ff5a48", ms=5 if k else 6, mec=BG, mew=0.4, zorder=5)
for h in L["holes"]:
    ax.plot(h["p"][0], -h["p"][2], ".", color="#c7a07a", ms=3, zorder=4)
for g in L["gates"]:
    o = g["closed"]["o"]
    ax.plot(o[0], -o[2], "s", color="#ffffff" if g.get("open") else "#6b7280", ms=7, mec=BG, zorder=6)
sp = L["superior"]
ax.add_patch(Circle((sp["p"][0], -sp["p"][2]), sp["r"], fc="#bfeee8", ec=INK, lw=1.0, zorder=6))
ax.annotate("THE SUPERIOR", (sp["p"][0] - sp["r"], -sp["p"][2]), xytext=(sp["p"][0] - 1250, -sp["p"][2]), color="#bfeee8", fontsize=11, ha="right", va="center", fontweight="bold", zorder=7, arrowprops=dict(arrowstyle="-", color="#bfeee8", lw=0.8))
s0 = ports["outer.in"]["p"]
ax.annotate("START", (s0[0], -s0[2]), xytext=(s0[0] - 650, -s0[2]), color=INK, fontsize=11, fontweight="bold", ha="right", va="center", arrowprops=dict(arrowstyle="->", color=INK))
ax.set_aspect("equal")
ax.autoscale()
ax.margins(0.1)
ax.set_xticks([]); ax.set_yticks([])
for s in ax.spines.values():
    s.set_visible(False)
xl = ax.get_xlim()
yl = ax.get_ylim()
bx, by = xl[0] + 200, yl[0] + 250
ax.plot([bx, bx + 1000], [by, by], color=INK, lw=2)
ax.text(bx + 500, by + 110, "1 km", color=INK, ha="center", fontsize=10)
fig.text(0.03, 0.935, "From above: the tunnel floors. Gaps are obstacles.", color=DIM, fontsize=12)

# the side view: each way down from the start, to scale
RUNS = [("Main", TUNNEL, [("outer", "out"), ("middle", "out"), ("fork", "out"), ("throat", "out"), ("deep", "out"), ("fork2", "out"), ("descent1", "out"), ("foundry", "out"),
                          ("descent2", "out"), ("refinery", "out"), ("descent3", "out")]),
        ("West", WEST, [("outer", "out"), ("middle", "out"), ("fork", "out"), ("throat", "out"), ("deep", "out"), ("fork2", "side"), ("west", "out"), ("mill", "out"), ("west_down", "out")]),
        ("East", SIDE, [("outer", "out"), ("middle", "out"), ("fork", "side"), ("side", "out"), ("side_down", "out"), ("kiln", "out"), ("east", "out"), ("smelter", "out"), ("east_down", "out")])]
d_max = 0.0
for rname, rcol, run in RUNS:
    d = 0.0
    xs, ys = [0.0], [0.0]
    for name, way in run:
        if name + ".in" not in ports:
            continue
        a, b = ports[name + ".in"]["p"], ports[name + "." + way]["p"]
        d += math.hypot(b[0] - a[0], b[2] - a[2])
        xs.append(d)
        ys.append(b[1])
        if name in BIG:
            ax2.text(d - 400, b[1] - 120, NAMES[name], color=COL[name], ha="center", fontsize=8, fontweight="bold", va="top")
    ax2.plot(xs, ys, color=rcol, lw=2.0, label=rname)
    ax2.plot([xs[-1]], [ys[-1]], "o", color=CORE, ms=7)
    d_max = max(d_max, d)
d = d_max
ax2.legend(loc="lower left", facecolor=BG, edgecolor="#3a4150", labelcolor=INK, fontsize=9)
ax2.set_xlim(0, d)
ax2.set_ylim(-1700, 200)
ax2.set_title("The three ways down, side on (to the core's floor)", color=INK, fontsize=12, loc="left")
ax2.tick_params(colors=DIM, labelsize=9)
ax2.set_xlabel("km along the run", color=DIM)
ax2.set_ylabel("m from the start's floor", color=DIM)
ax2.xaxis.set_major_formatter(matplotlib.ticker.FuncFormatter(lambda v, _: "%d" % (v / 1000)))
for s in ax2.spines.values():
    s.set_color("#3a4150")

items = [("s", "#ffffff", "Sealer (shoot it open)"), ("^", "#ff5a48", "Stinger turret (%d)" % sum(p["kind"] == "turret" for p in L["defences"])),
         ("o", "#d6dd2e", "Acid pustules (%d)" % sum(p["kind"] == "pustule" for p in L["defences"])), (".", "#c7a07a", "Burrows, BETA come out (%d)" % len(L["holes"]))]
for i, (m, c, t) in enumerate(items):
    leg.plot(0.03, 0.9 - i * 0.11, m, color=c, ms=9)
    leg.text(0.08, 0.9 - i * 0.11, t, color=INK, fontsize=11, va="center")
for i, (c, t) in enumerate([(TUNNEL, "Main way"), (WEST, "West way"), (SIDE, "East way"), (CAVERN, "Factory caverns"), (CORE, "The core's room")]):
    leg.add_patch(plt.Rectangle((0.56, 0.87 - i * 0.11), 0.05, 0.06, fc=c))
    leg.text(0.64, 0.9 - i * 0.11, t, color=INK, fontsize=11, va="center")
leg.text(0.03, 0.26, "%.1f km of tunnel, %d pieces, %d m deep at the core" % (L["stats"]["m"] / 1000.0, L["stats"]["pieces"], -ports["core.out"]["p"][1]), color=INK, fontsize=12, fontweight="bold")
leg.text(0.03, 0.15, "Not on the map yet: the surface, the main shaft, and the link from them\ndown to the start. A separate map, for now.", color=DIM, fontsize=10, va="top")
leg.set_xlim(0, 1); leg.set_ylim(0, 1)
fig.suptitle("THE HIVE: THE TRUNK, DOWN TO THE CORE", color=INK, fontsize=16, fontweight="bold", x=0.03, ha="left", y=0.985)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
fig.savefig(OUT, dpi=110, facecolor=BG)
print("map:", OUT)
