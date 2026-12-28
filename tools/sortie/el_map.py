"""REFUGEE EXTRACTION's second element on the map, from a --eltrace log (scripts/evac.gd ELMAP / ELTRACE lines; the
Developer 2026-10-22: "the squad needs to be a lot more aggressive and reactive"). Headless runs draw nothing, so this
draws the moments top-down instead: the town (its post, the square, the road out), the awake BETA, the convoys on the
road, the SL's point and the player (the first element), Two and Three (the second) with their point and the threat
they were sent at.

  python tools/sortie/el_map.py LOG OUT_DIR [--at=t1,t2,...] [--n=6] [--r=1100]

Without --at: the moments a few seconds into each of the pair's jobs (CUT / PUSH first, then the rest), up to --n.
Writes OUT_DIR/el_<t>.png each and OUT_DIR/el_sheet.png (all of them on one sheet).
"""
import os
import re
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

KV = re.compile(r"(\w+)=(\S+)")
COL = {"bg": "#14171c", "town": "#3a3f48", "road": "#6b6f78", "beta": "#e0483a", "lead": "#f2f2f2", "player": "#4ad0ff",
       "pair": "#ffae2b", "pt": "#ffae2b", "cv": "#5fd068", "sq": "#ffe066", "thr": "#ff7a5c"}


def xz(s):
    if s in ("-", ""):
        return None
    a, b = s.split(",")
    return float(a), float(b)


def parse(path):
    town = None
    rows = []
    for line in open(path, encoding="utf-8", errors="replace"):
        if line.startswith("ELMAP "):
            town = dict(KV.findall(line))
        elif line.startswith("ELTRACE "):
            d = dict(KV.findall(line))
            d["t"] = float(d["t"])
            rows.append(d)
    return town, rows


def moments(rows, n):
    picks = []
    prev = None
    for i, r in enumerate(rows):
        job = r["job"] + ":" + r["key"]
        if job != prev and r["job"] != "with":
            # (a few seconds in: the pair's on its way or there)
            # (once the pair's taken the order up and is on its way: 12 s in, or the last second of the job before then)
            for q in rows[i:]:
                if (q["t"] - r["t"] >= 12.0 and q.get("on", "0") != "0") or q["job"] != r["job"]:
                    picks.append((0 if r["job"] in ("cut", "push", "flank", "cover") else 1, q["t"]))
                    break
        prev = job
    picks.sort()
    return sorted(t for _, t in picks[:n])


def draw(ax, town, r, rad):
    ax.set_facecolor(COL["bg"])
    c = xz(r["pt"]) or xz(r["el"]) or xz(town["centre"])
    centre = xz(town["centre"])
    # frame on the pair and the town both
    cx = (c[0] + centre[0]) / 2.0
    cz = (c[1] + centre[1]) / 2.0
    span = max(rad, abs(c[0] - centre[0]) / 2.0 + 500.0, abs(c[1] - centre[1]) / 2.0 + 500.0)
    ax.set_xlim(cx - span, cx + span)
    ax.set_ylim(cz + span, cz - span)  # (north up: -z)
    ax.set_aspect("equal")
    ax.tick_params(colors="#888888", labelsize=6)
    route = [xz(p) for p in town.get("route", "").split(";") if p]
    if route:
        ax.plot([p[0] for p in route], [p[1] for p in route], color=COL["road"], lw=2.0, zorder=1, label="road out")
    ax.add_patch(plt.Circle(centre, 330, color=COL["town"], alpha=0.5, zorder=0))
    sq = xz(town["muster"])
    ax.scatter([sq[0]], [sq[1]], s=90, marker="o", facecolors="none", edgecolors=COL["sq"], lw=1.5, zorder=3, label="the square (%s waiting)" % r.get("sq", "?"))
    hold = xz(town["hold"])
    ax.scatter([hold[0]], [hold[1]], s=70, marker="s", facecolors="none", edgecolors=COL["lead"], lw=1.0, zorder=3, label="the post")
    bs = [xz(p) for p in r.get("b", "-").split(";") if p and p != "-"]
    if bs:
        ax.scatter([p[0] for p in bs], [p[1] for p in bs], s=4, color=COL["beta"], zorder=2, label="BETA (awake)")
    cvs = [p.split(":") for p in r.get("cv", "-").split(";") if p and p != "-"]
    for cid, pos in cvs:
        p = xz(pos)
        ax.scatter([p[0]], [p[1]], s=60, marker="s", color=COL["cv"], zorder=4)
        ax.annotate("convoy " + cid, p, color=COL["cv"], fontsize=6, xytext=(5, 5), textcoords="offset points")
    lead = xz(r["lead"])
    ax.scatter([lead[0]], [lead[1]], s=110, marker="D", facecolors="none", edgecolors=COL["lead"], lw=1.2, zorder=5, label="SL's point")
    pl = xz(r.get("p", "-"))
    if pl:
        ax.scatter([pl[0]], [pl[1]], s=50, marker="^", color=COL["player"], zorder=6, label="you")
    for w in r.get("w", "-").split(";"):
        if w in ("-", ""):
            continue
        cs, pos, tac = w.split(":")
        p = xz(pos)
        col = COL["pair"] if cs in ("02", "03") else COL["lead"]
        ax.scatter([p[0]], [p[1]], s=55, marker="o", color=col, zorder=6)
        ax.annotate("%s %s" % (cs, tac.upper()), p, color=col, fontsize=7, xytext=(5, -9), textcoords="offset points")
    if r["job"] != "with":
        pt = xz(r["pt"])
        thr = xz(r["thr"])
        if pt:
            ax.scatter([pt[0]], [pt[1]], s=120, marker="x", color=COL["pt"], lw=2.0, zorder=7, label="the pair's point")
        if pt and thr:
            ax.annotate("", xy=thr, xytext=pt, arrowprops=dict(arrowstyle="->", color=COL["thr"], lw=1.2), zorder=7)
    ax.set_title("T+%d:%02d  %s   second element: %s %s%s" % (int(r["t"]) // 60, int(r["t"]) % 60, r.get("beat", ""), r["job"].upper(),
                 "" if r["key"] in ("-", r["job"]) else r["key"], "" if r.get("on", "0") != "0" else " (ordered)"), color="#dddddd", fontsize=8)


def main():
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    o = dict(x[2:].split("=", 1) for x in sys.argv[1:] if x.startswith("--") and "=" in x)
    town, rows = parse(a[0])
    out = a[1]
    os.makedirs(out, exist_ok=True)
    if town is None or not rows:
        print("EL MAP: no ELMAP / ELTRACE lines in %s (run with --eltrace)" % a[0])
        sys.exit(1)
    rad = float(o.get("r", 1100))
    ts = [float(t) for t in o["at"].split(",")] if "at" in o else moments(rows, int(o.get("n", 6)))
    picked = []
    for t in ts:
        r = min(rows, key=lambda q: abs(q["t"] - t))
        picked.append(r)
        fig, ax = plt.subplots(figsize=(6.4, 6.4), dpi=110)
        fig.patch.set_facecolor(COL["bg"])
        draw(ax, town, r, rad)
        ax.legend(loc="lower left", fontsize=6, facecolor="#22262d", edgecolor="#444", labelcolor="#cccccc")
        p = os.path.join(out, "el_%04d.png" % int(r["t"]))
        fig.savefig(p, facecolor=fig.get_facecolor(), bbox_inches="tight")
        plt.close(fig)
        print("EL MAP %s" % p)
    if picked:
        n = len(picked)
        cols = 3 if n > 4 else n
        rws = (n + cols - 1) // cols
        fig, axs = plt.subplots(rws, cols, figsize=(5.0 * cols, 5.0 * rws), dpi=100, squeeze=False)
        fig.patch.set_facecolor(COL["bg"])
        for i, ax in enumerate(axs.flat):
            if i < n:
                draw(ax, town, picked[i], rad)
            else:
                ax.axis("off")
        fig.suptitle("REFUGEE EXTRACTION, %s: the second element (Two and Three, orange) on its own jobs" % town.get("town", "").replace("_", " "),
                     color="#eeeeee", fontsize=11)
        p = os.path.join(out, "el_sheet.png")
        fig.savefig(p, facecolor=fig.get_facecolor(), bbox_inches="tight")
        plt.close(fig)
        print("EL MAP %s" % p)


if __name__ == "__main__":
    main()
