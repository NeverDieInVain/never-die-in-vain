"""Top-down PLAN picture of a zone-builder zone, for layout reviews (docs/maps/asagiri_plan.md).

Reads the zone's heights and zone map as RAW dumps (float32 N*N and RGBA8 N*N, the zstd bins
decompressed: tools/zone_dump.gd), the zone's JSON (towns, roads, rivers, the airfield, posts,
FARPs, the main road) and an optional overlay JSON of planning marks (the defence line, the BETA's
approach, the ways to Kyoto, artillery, NOE routes, sortie areas). Draws a hillshaded relief
tinted by the zone map, the features, the marks, a km grid in world coordinates (x east, z south,
north up), a scale bar and a legend.

    python tools/map_plan.py --json data/zones/asagiri.json --raw DIR --overlay docs/maps/asagiri_overlay.json --out deliverables/new_map/asagiri_plan.png

DIR holds <id>_heights.raw and <id>_map.raw.
"""
import argparse
import json
import math
import os

import numpy as np
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import patheffects as pe

N = 1025
HALF = 16000.0
CELL = 32000.0 / (N - 1)


def load(raw_dir, zid):
    h = np.fromfile(os.path.join(raw_dir, f"{zid}_heights.raw"), dtype="<f4").reshape(N, N)
    m = np.fromfile(os.path.join(raw_dir, f"{zid}_map.raw"), dtype=np.uint8).reshape(N, N, 4).astype(np.float32) / 255.0
    return h, m


def relief_rgb(h, m):
    gz, gx = np.gradient(h * 2.5, CELL)  # 2.5x exaggerated: the 15-25 m terrace scarps show
    nrm = np.dstack([-gx, np.ones_like(h), -gz])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    light = np.array([-0.5, 0.75, -0.45])
    light /= np.linalg.norm(light)
    lit = np.clip(nrm @ light, 0, 1)
    lo, hi = np.percentile(h, 1), np.percentile(h, 99.5)
    t = np.clip((h - lo) / max(hi - lo, 1.0), 0, 1)[..., None]
    low = np.array([0.80, 0.78, 0.66])
    high = np.array([0.62, 0.55, 0.45])
    col = low * (1 - t) + high * t
    farm = m[..., 1:2]
    forest = m[..., 3:4]
    water = m[..., 2:3]
    settled = (m[..., 0:1] > 0.6) & (farm < 0.2) & (water < 0.2) & (forest < 0.2)
    col = col * (1 - farm * 0.75) + np.array([0.74, 0.80, 0.52]) * farm * 0.75
    col = col * (1 - forest * 0.85) + np.array([0.30, 0.42, 0.26]) * forest * 0.85
    col = np.where(settled, col * 0.6 + np.array([0.70, 0.68, 0.64]) * 0.4, col)
    shade = (0.55 + 0.6 * lit)[..., None]
    col = np.clip(col * shade, 0, 1)
    col = col * (1 - water) + np.array([0.33, 0.52, 0.70]) * water
    return col


def road_x(road, z):
    a1, p1, a2, p2, ph, x0 = road
    return a1 * math.sin(z / p1) + a2 * math.sin(z / p2 + ph) + x0


def km(p):
    return p[0] / 1000.0, p[1] / 1000.0


def line(ax, pts, **kw):
    xs = [p[0] / 1000.0 for p in pts]
    zs = [p[1] / 1000.0 for p in pts]
    return ax.plot(xs, zs, **kw)


HALO = [pe.withStroke(linewidth=3, foreground="white")]


def text(ax, x, z, s, size=8, color="black", weight="normal", ha="center", va="center", style="normal"):
    ax.text(x / 1000.0, z / 1000.0, s, fontsize=size, color=color, weight=weight, ha=ha, va=va, style=style,
            path_effects=HALO, zorder=20)


def draw(zd, h, m, ov, out):
    fig = plt.figure(figsize=(13.5, 12.6), dpi=130)
    ax = fig.add_axes([0.05, 0.05, 0.70, 0.86])
    ax.imshow(relief_rgb(h, m), extent=[-16, 16, 16, -16], interpolation="bilinear", zorder=0)
    ax.set_xlim(-16, 16)
    ax.set_ylim(16, -16)
    ax.set_aspect("equal")
    ticks = list(range(-16, 17, 4))
    ax.set_xticks(ticks)
    ax.set_yticks(ticks)
    ax.set_xticklabels([f"{t}" for t in ticks], fontsize=8)
    ax.set_yticklabels([f"{t}" for t in ticks], fontsize=8)
    ax.set_xlabel("x (km, east)", fontsize=8)
    ax.set_ylabel("z (km, south; north is up)", fontsize=8)
    ax.grid(True, color="black", alpha=0.12, lw=0.6)
    # Contours every 10 m on the low ground (terraces, knolls, embankments), 50 m (thin) and 200 m above.
    xs = np.linspace(-16, 16, N)
    lv0 = np.arange(40, 150, 10)
    ax.contour(xs, xs, h, levels=lv0, colors="#6a5a40", linewidths=0.2, alpha=0.35, zorder=1)
    lv = np.arange(150, max(160, float(h.max())), 50)
    if len(lv):
        ax.contour(xs, xs, h, levels=lv, colors="#5a4a35", linewidths=0.25, alpha=0.45, zorder=1)
    lv2 = np.arange(200, max(210, float(h.max())), 200)
    if len(lv2):
        ax.contour(xs, xs, h, levels=lv2, colors="#4a3a25", linewidths=0.6, alpha=0.55, zorder=1)

    feats = zd.get("features", [])
    # Rivers.
    for f in feats:
        if f["type"] == "river":
            lw = max(1.0, float(f.get("hw", 18)) / 9.0)
            line(ax, f["pts"], color="#2f6fa8", lw=lw, zorder=3, solid_capstyle="round")
    # Roads: the main road (and the rail beside it), builder roads; the expressway thick.
    if "road" in zd:
        z0, z1 = zd.get("road_z", [-16000, 16000])
        zz = np.arange(z0, z1 + 1, 100.0)
        pts = [[road_x(zd["road"], z), z] for z in zz]
        line(ax, pts, color="#5b3b1a", lw=2.6, zorder=5)
        line(ax, pts, color="#f2d36b", lw=1.5, zorder=5)
        rail = [[road_x(zd["road"], z) + 260.0, z] for z in zz]
        line(ax, rail, color="black", lw=1.3, zorder=5)
        line(ax, rail, color="white", lw=0.6, zorder=5, dashes=(3, 3))
    for f in feats:
        if f["type"] != "road":
            continue
        nm = f.get("name", "")
        if "EXPRESSWAY" in nm.upper():
            line(ax, f["pts"], color="#7a1f1f", lw=3.6, zorder=6)
            line(ax, f["pts"], color="#e8875a", lw=2.2, zorder=6)
        else:
            w = float(f.get("w", 7))
            line(ax, f["pts"], color="#4a4a4a", lw=0.6 + w / 6.0, zorder=4)
            line(ax, f["pts"], color="#f4f1e8", lw=0.2 + w / 10.0, zorder=4)
    # The airfield.
    if "base" in zd and any(f["type"] == "airfield" for f in feats):
        b = zd["base"]
        fl = b["flat"]
        ax.add_patch(plt.Rectangle((fl[0] / 1000, fl[1] / 1000), (fl[2] - fl[0]) / 1000, (fl[3] - fl[1]) / 1000,
                                   fill=False, ec="#1d3557", lw=1.2, zorder=7))
        rw = b["runway"]
        ax.plot([rw["x"] / 1000] * 2, [rw["z0"] / 1000, rw["z1"] / 1000], color="#222", lw=3.2, zorder=7)
        text(ax, fl[0] - 250, (fl[1] + fl[3]) / 2, b.get("name", "AIRFIELD").replace(" ", "\n", 1), 7.5, "#1d3557", "bold", ha="right")
    # Towns.
    for f in feats:
        if f["type"] != "town":
            continue
        c = f["c"]
        r = float(f["r"])
        city = f.get("style", "village") != "village"
        ax.add_patch(plt.Circle((c[0] / 1000, c[1] / 1000), r / 1000, color="#6b5b55" if city else "#8a7a70",
                                alpha=0.55 if city else 0.45, zorder=8, lw=0))
        nm = f.get("name", f["id"])
        if city:
            text(ax, c[0], c[1] - r - 260, nm, 9 if r >= 600 else 7.5, "#3b1f1f", "bold")
        else:
            text(ax, c[0], c[1] - r - 200, nm.title(), 6.5, "#3b2f2f")
    # FARPs, posts, pads.
    for f in feats:
        if f["type"] in ("farp", "post", "pad"):
            c = f["c"]
            mk = {"farp": "s", "post": "^", "pad": "o"}[f["type"]]
            ax.plot(c[0] / 1000, c[1] / 1000, marker=mk, ms=7, mfc="#1d3557", mec="white", zorder=12)
            text(ax, c[0] + 300, c[1] + 350, f"{f['type'].upper()} {f['id']}".replace("POST", "POST"), 6.5, "#1d3557", ha="left")

    # --- SEARCH AND DESTROY: the zone's own points by role (breach, leak routes, depots, evac roads, search) ---
    wps = zd.get("waypoints", {})
    by_role = {}
    for name, w in wps.items():
        by_role.setdefault(w.get("role", ""), []).append((name, w))
    for name, w in sorted(by_role.get("search", [])):
        ax.add_patch(plt.Circle((w["x"] / 1000, w["z"] / 1000), float(w.get("r", 2000)) / 1000, fill=True, fc=(0.42, 0.0, 0.66, 0.07),
                                ec=(0.42, 0.0, 0.66, 0.85), lw=1.5, ls=(0, (5, 3)), zorder=2))
        text(ax, w["x"], w["z"] + float(w.get("r", 2000)) * 0.8, "search " + name.split("_")[-1], 7, "#6a00a8", "bold")
    for name, w in by_role.get("evac_road", []):
        line(ax, w["pts"], color="#e76f51", lw=2.4, zorder=13, dashes=(1.2, 1.6))
    for f in feats:
        if f["type"] == "town" and f.get("at_risk"):
            ax.add_patch(plt.Circle((f["c"][0] / 1000, f["c"][1] / 1000), (float(f["r"]) + 180) / 1000, fill=False, ec="#d62828", lw=1.6, zorder=9))
    breaches = [(w["x"], w["z"]) for _, w in by_role.get("breach", [])]
    routes = {}
    for name, w in by_role.get("leak", []):
        routes.setdefault(w.get("route", "?"), []).append((int(name.split("_")[-1]), w))
    for rt, steps in routes.items():
        steps.sort(key=lambda s: s[0])
        pts = [[s[1]["x"], s[1]["z"]] for s in steps]
        if breaches:
            b = min(breaches, key=lambda q: (q[0] - pts[0][0]) ** 2 + (q[1] - pts[0][1]) ** 2)
            pts.insert(0, [b[0], b[1]])
        line(ax, pts[:-1] + [pts[-1]], color="#f77f00", lw=2.4, zorder=14, alpha=0.95)
        (x0, z0), (x1, z1) = pts[-2], pts[-1]
        ax.annotate("", xy=(x1 / 1000, z1 / 1000), xytext=(x0 / 1000 + (x1 - x0) / 1000 * 0.6, z0 / 1000 + (z1 - z0) / 1000 * 0.6), zorder=15,
                    arrowprops=dict(arrowstyle="-|>,head_width=0.45,head_length=0.8", lw=2.4, color="#f77f00"))
        mid = pts[len(pts) // 2]
        text(ax, mid[0] + 350, mid[1], f"leak {rt.upper()}", 7, "#b35c00", "bold", ha="left")
    for name, w in by_role.get("breach", []):
        ax.plot(w["x"] / 1000, w["z"] / 1000, marker="X", ms=17, mfc="#d62828", mec="white", mew=1.5, zorder=18)
        text(ax, w["x"], w["z"] - 650, "BREACH", 8, "#d62828", "bold")
    for name, w in by_role.get("depot", []):
        ax.plot(w["x"] / 1000, w["z"] / 1000, marker="s", ms=10, mfc="#8d5524", mec="white", mew=1.2, zorder=17)
        text(ax, w["x"], w["z"] + 520, w.get("name", name).title().replace("Army", "army"), 6.5, "#5c3310", "bold")

    # --- the planning marks ---
    for d in ov.get("lines", []):
        style = d.get("style", "defence")
        if style == "defence":
            line(ax, d["pts"], color="#c1121f", lw=2.6, zorder=14, dashes=(6, 3))
        elif style == "noe":
            line(ax, d["pts"], color=d.get("color", "#2a9d8f"), lw=2.0, zorder=13, dashes=(2, 2), alpha=0.95)
        elif style == "evac":
            line(ax, d["pts"], color="#e76f51", lw=1.6, zorder=13, dashes=(1, 2))
        if d.get("label"):
            p = d.get("label_at", d["pts"][len(d["pts"]) // 2])
            text(ax, p[0], p[1], d["label"], d.get("size", 7.5), d.get("label_color", "#c1121f"), "bold")
    for a in ov.get("arrows", []):
        (x0, z0), (x1, z1) = a["from"], a["to"]
        col = a.get("color", "#c1121f")
        ax.annotate("", xy=(x1 / 1000, z1 / 1000), xytext=(x0 / 1000, z0 / 1000), zorder=15,
                    arrowprops=dict(arrowstyle="-|>,head_width=0.6,head_length=1.0", lw=a.get("lw", 4), color=col, alpha=0.9))
        if a.get("label"):
            p = a.get("label_at", [x0, z0])
            text(ax, p[0], p[1], a["label"], a.get("size", 8.5), col, "bold")
    for p in ov.get("artillery", []):
        ax.plot(p[0] / 1000, p[1] / 1000, marker="P", ms=8, mfc="#c1121f", mec="white", zorder=16)
    if ov.get("artillery"):
        p = ov["artillery"][0]
        text(ax, p[0], p[1] + 450, "ARTY", 6.5, "#c1121f", "bold")
    for p in ov.get("lasers", []):
        ax.plot(p[0] / 1000, p[1] / 1000, marker="*", ms=12, mfc="#ffd60a", mec="#7a0000", zorder=16)
    for s in ov.get("sorties", []):
        ax.plot(s["at"][0] / 1000, s["at"][1] / 1000, marker="o", ms=15, mfc="none", mec="#6a00a8", mew=1.6, zorder=17)
        text(ax, s["at"][0], s["at"][1], s["n"], 7.5, "#6a00a8", "bold")
    for t in ov.get("labels", []):
        text(ax, t["at"][0], t["at"][1], t["text"], t.get("size", 8), t.get("color", "#2b2b2b"), t.get("weight", "bold"), style=t.get("style", "italic"))

    # Scale bar (bottom left) and north arrow.
    sx, sz = -15.2, 15.0
    for i in range(4):
        ax.add_patch(plt.Rectangle((sx + i, sz), 1.0, 0.25, color="black" if i % 2 == 0 else "white", ec="black", lw=0.6, zorder=18))
    for i in range(5):
        ax.text(sx + i, sz - 0.25, f"{i}", fontsize=7, ha="center", va="bottom", zorder=18, path_effects=HALO)
    ax.text(sx + 4.3, sz + 0.13, "km", fontsize=7, va="center", zorder=18, path_effects=HALO)
    ax.annotate("N", xy=(-15.0, -15.4), xytext=(-15.0, -13.6), ha="center", fontsize=11, weight="bold", zorder=18,
                arrowprops=dict(arrowstyle="-|>", lw=2, color="black"), path_effects=HALO)

    # Title, the side panel: legend and the rationale.
    fig.text(0.05, 0.955, ov.get("title", zd.get("name", "")), fontsize=17, weight="bold")
    fig.text(0.05, 0.928, ov.get("subtitle", ""), fontsize=9.5, style="italic")
    from matplotlib.lines import Line2D
    handles = [
        Line2D([], [], color="#f2d36b", lw=3, path_effects=[pe.Stroke(linewidth=4.5, foreground="#5b3b1a"), pe.Normal()], label="national road (main road)"),
        Line2D([], [], color="black", lw=1.3, label="rail line (beside the main road)"),
        Line2D([], [], color="#e8875a", lw=3, path_effects=[pe.Stroke(linewidth=5, foreground="#7a1f1f"), pe.Normal()], label="expressway (embanked)"),
        Line2D([], [], color="#f4f1e8", lw=1.5, path_effects=[pe.Stroke(linewidth=3, foreground="#4a4a4a"), pe.Normal()], label="prefectural / local roads"),
        Line2D([], [], color="#2f6fa8", lw=2.5, label="rivers"),
        Line2D([], [], color="#c1121f", lw=2.5, dashes=(6, 3), label="defence line"),
        Line2D([], [], color="#2a9d8f", lw=2, dashes=(2, 2), label="NOE routes (cover chains)"),
        Line2D([], [], color="#e76f51", lw=1.6, dashes=(1, 2), label="evacuation flow"),
        Line2D([], [], marker="o", ls="", ms=10, mfc="#6b5b55", mec="none", alpha=0.6, label="town / village"),
        Line2D([], [], marker="*", ls="", ms=11, mfc="#ffd60a", mec="#7a0000", label="likely Laser-class site"),
        Line2D([], [], marker="P", ls="", ms=8, mfc="#c1121f", mec="white", label="artillery"),
        Line2D([], [], marker="o", ls="", ms=11, mfc="none", mec="#6a00a8", mew=1.5, label="sortie area (see list)"),
        Line2D([], [], marker="X", ls="", ms=12, mfc="#d62828", mec="white", label="S&D: breach in the line"),
        Line2D([], [], color="#f77f00", lw=2.4, label="S&D: leak paths inland"),
        Line2D([], [], marker="o", ls="", ms=12, mfc="none", mec="#d62828", mew=1.6, label="S&D: town at risk"),
        Line2D([], [], marker="s", ls="", ms=9, mfc="#8d5524", mec="white", label="S&D: depot"),
        Line2D([], [], color="#e76f51", lw=2.4, dashes=(1.2, 1.6), label="S&D: evacuation road"),
        Line2D([], [], marker="o", ls="", ms=14, mfc=(0.42, 0, 0.66, 0.08), mec="#6a00a8", label="S&D: search sector"),
        Line2D([], [], marker="s", ls="", ms=11, mfc=(0.74, 0.80, 0.52), mec="none", label="farmland (paddies)"),
        Line2D([], [], marker="s", ls="", ms=11, mfc=(0.30, 0.42, 0.26), mec="none", label="forest"),
    ]
    fig.legend(handles=handles, loc="upper left", bbox_to_anchor=(0.765, 0.915), fontsize=7.5, frameon=False)
    notes = ov.get("notes", [])
    fig.text(0.767, 0.43, "\n".join(notes), fontsize=7.3, va="top", wrap=True, family="DejaVu Sans")
    fig.savefig(out, dpi=130)
    print("wrote", out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", required=True)
    ap.add_argument("--raw", required=True)
    ap.add_argument("--overlay")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    zd = json.load(open(a.json, encoding="utf-8"))
    h, m = load(a.raw, zd["id"])
    ov = json.load(open(a.overlay, encoding="utf-8")) if a.overlay else {}
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    draw(zd, h, m, ov, a.out)


if __name__ == "__main__":
    main()
