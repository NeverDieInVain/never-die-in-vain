import json, sys
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Circle

d = json.load(open("data/zones/seawall.json", encoding="utf-8"))
F = d["features"]
wall = np.array([f for f in F if f["type"] == "wall"][0]["pts"], float)
out = sys.argv[1]
fig, ax = plt.subplots(figsize=(13, 9.5), dpi=110)
ax.set_facecolor("#cfdcae")

def P(pts):  # world [x, z] -> plot (x, -z): sea up
    return [(x, -z) for x, z in pts]

def wall_z(x):
    return np.interp(x, wall[:, 0], wall[:, 1])

def band(x0, x1, a, b, n=24):
    """a polygon between a m and b m inland of the wall (z grows inland), x0..x1"""
    xs = np.linspace(x0, x1, n)
    top = [(x, wall_z(x) + a) for x in xs]
    bot = [(x, wall_z(x) + b) for x in xs[::-1]]
    return top + bot

def zone(pts, col, label, fs=9, alpha=0.9, lc="black", z=2):
    poly = Polygon(P(pts), closed=True, fc=col, ec="#333", lw=0.6, alpha=alpha, zorder=z)
    ax.add_patch(poly)
    c = np.mean(np.array(P(pts)), axis=0)
    if label:
        ax.text(c[0], c[1], label, ha="center", va="center", fontsize=fs, color=lc, zorder=10, linespacing=1.15)

# sea + beach
xs = np.linspace(-6500, 6500, 60)
ax.fill_between(xs, [-wall_z(min(max(x, -5800), 5800)) for x in xs], 14000, color="#e8d9a8", zorder=1)
ax.fill_between(xs, [max(-wall_z(min(max(x, -5800), 5800)) + 1200, 10000) for x in xs], 14000, color="#6d98c4", zorder=1)
ax.text(0, 9700, "THE BEACH (killing ground)", ha="center", fontsize=10)

# edges: fields allowed up to the wall
zone(band(-5600, -4400, 120, 1900), "#b9cf86", "EDGE FIELDS\n+ paddies,\nfarm hamlets\n(fields to the\nwall road OK)", 8)
zone(band(4400, 5600, 120, 1900), "#b9cf86", "EDGE FIELDS\n+ paddies,\nfarm hamlets", 8)

# the wall service strip
zone(band(-4400, 4400, 60, 230), "#8f8f8f", "", 7)
ax.text(0, -wall_z(0) - 145, "WALL SERVICE STRIP: wall road, gun/ammo depots, barracks, motor pools, stair towers (no fields)", ha="center", fontsize=7.5, color="white", zorder=11)

# industry belts to the sides, behind the strip
zone(band(-4400, -1700, 230, 1050), "#b48b62", "WEST INDUSTRIAL BELT\nsteel, cement, heavy works,\nwall warehouses, tank farm", 8)
zone(band(1700, 4400, 230, 1050), "#b48b62", "EAST INDUSTRIAL BELT\nfactories, chemical works,\nfreight yards, fuel tanks", 8)
# freight rail behind them
for s in (-1, 1):
    xx = np.linspace(s * 1500, s * 4400, 30)
    ax.plot(xx, [-(wall_z(x) + 1080) for x in xx], color="#333", lw=2.2, ls=(0, (6, 2)), zorder=6)
# green buffer + workers' estates
zone(band(-4300, -1700, 1110, 1260), "#9fc27a", "green buffer / river park", 7)
zone(band(1700, 4300, 1110, 1260), "#9fc27a", "green buffer / river park", 7)
zone(band(-4200, -1700, 1260, 2000), "#e2c79a", "WORKERS' ESTATES\ndanchi slabs, shops, schools", 8)
zone(band(1700, 4200, 1260, 2000), "#e2c79a", "WORKERS' ESTATES\ndanchi slabs, shops, schools", 8)

# the town, centre, from the strip inland
zone(band(-1700, 1700, 230, 2700), "#efe3c8", "", 8)
zone(band(-1100, 1100, 230, 520), "#d6b3a0", "WALLSIDE QUARTER: dense mid-rise, shops, the old port street", 7.5)
zone([(x, z) for x, z in band(-900, 900, 520, 1350)], "#c98f86", "DOWNTOWN\ntowers over shop podiums,\nstation square, shotengai", 9)
ax.add_patch(Circle((0, -(wall_z(0) + 1150)), 70, fc="white", ec="black", zorder=8))
ax.text(150, -(wall_z(0) + 1150), "SHIOMI STN", fontsize=7.5, va="center", zorder=11)
zone(band(-1700, -900, 520, 1600), "#e6cfae", "MANSHON\nRING", 8)
zone(band(900, 1700, 520, 1600), "#e6cfae", "MANSHON\nRING", 8)
ax.add_patch(Circle((-700, 6770), 260, fc="#a9c98c", ec="#333", zorder=7))
ax.text(-1250, 6250, "OLD QUARTER + CASTLE PARK (kept)", ha="center", va="center", fontsize=7, zorder=11)
ax.add_patch(Circle((-1050, 6420), 85, fc="#5f8f4f", ec="#333", zorder=7))
zone(band(-1700, 1700, 1600, 2700), "#efe7d4", "", 8)
ax.text(750, -(wall_z(0) + 2300), "SUBURBS: houses, small flats,\nschools, temple, parks\n(loosening into fields\nat the back)", ha="center", va="center", fontsize=7.5, zorder=11)
# passenger line through the station, parallel to the wall
xx = np.linspace(-5200, 5200, 60)
ax.plot(xx, [-(wall_z(x) + 1150) if abs(x) < 1700 else -(wall_z(x) + 1080 + (1150 - 1080) * max(0, 1 - (abs(x) - 1700) / 400)) for x in xx], color="black", lw=1.4, zorder=6)
# outer suburbs
for t in F:
    if t["type"] == "town" and t["id"] in ("shiomi_west", "shiomi_south"):
        ax.add_patch(Circle((t["c"][0], -t["c"][1]), t["r"], fc="none", ec="#7a5", lw=1.2, ls="--", zorder=7))
        ax.text(t["c"][0], -t["c"][1] - t["r"] - 120, t["name"] + " (today: folded into the suburbs)", ha="center", fontsize=6.5, color="#363", zorder=11)
# roads
for f in F:
    if f["type"] == "road":
        p = np.array(f["pts"], float)
        ax.plot(p[:, 0], -p[:, 1], color="#555" if f["name"] != "EXPRESSWAY" else "#1f4e9a", lw=2.6 if f["name"] == "EXPRESSWAY" else 1.4, zorder=5)
ax.text(1700, 4300, "EXPRESSWAY\n(evac south)", color="#1f4e9a", fontsize=8, zorder=11)
# the wall
ax.plot(wall[:, 0], -wall[:, 1], color="#222", lw=5, zorder=9)
ax.text(-5600, 10900, "THE WALL", fontsize=9, fontweight="bold")
# today's town outline
ax.add_patch(Circle((0, 7470), 1250, fc="none", ec="red", lw=1.3, ls=":", zorder=12))
ax.text(1000, 6150, "today's round Shiomi", color="red", fontsize=7, zorder=12)
ax.set_xlim(-6200, 6200)
ax.set_ylim(3600, 11400)
ax.set_aspect("equal")
ax.set_title("SHIOMI RE-LAYOUT, plan v1 (to scale, m; sea up). Proposal only", fontsize=12)
ax.set_xlabel("x (m)")
ax.set_ylabel("-z (m)")
plt.tight_layout()
plt.savefig(out)
print(out)
