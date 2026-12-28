#!/usr/bin/env python3
"""REFUGEE EXTRACTION: what a set of combos.py run logs say (docs/sortie_modules.md, the balance
pass): per DIFFICULTY grade the objective, the civilians out, the wing lost in flight (and what
downed / killed them), the after-action's losses, the player's deaths, convoys lost.

  python tools/sortie/refugee_report.py <combos out dir> [--runs]

Reads each <run>.log: the SORTIE run line (grade, roll), MISSION STATUS, EVAC DEBRIEF (the
ledger), "wingman NN KIA: <cause> (stage, beat)", "DOWNED <cs> (<why>)", PLAYER DIED, the AA lines.
"""
import collections
import glob
import json
import os
import re
import sys


def parse(path):
    txt = open(path, encoding="utf-8", errors="replace").read()
    r = {"name": os.path.basename(path)[:-4]}
    m = re.search(r"SORTIE run: (\S+) \(.*grade (\S+), threat (\d+)", txt)
    r["roll"] = m.group(1) if m else "?"
    r["grade"] = m.group(2) if m else "?"
    r["threat"] = int(m.group(3)) if m else -1
    st = re.search(r"MISSION STATUS \S+: (.*)", txt)
    r["status"] = st.group(1).split("  [")[0].strip() if st else "STALLED"
    r["won"] = r["status"].startswith("VICTORY") or r["status"].startswith("PYRRHIC")
    ev = re.search(r"EVAC DEBRIEF (\{.*\})", txt)
    d = json.loads(ev.group(1)) if ev else {}
    r["total"] = int(d.get("total", 0))
    r["saved"] = int(d.get("saved", 0))
    r["dead"] = int(d.get("dead", 0))
    r["left"] = int(d.get("left", 0))
    r["convoys_lost"] = int(d.get("convoys_lost", 0))
    r["abandoned"] = bool(d.get("abandoned", False))
    died = re.search(r"PLAYER DIED ([0-9.]+): (.*)", txt)
    r["player_died"] = (float(died.group(1)), died.group(2)) if died else None
    t_dead = float(died.group(1)) if died else 1e9
    r["wing_kia"] = []
    for m in re.finditer(r"SORTIE ([0-9.]+) wingman (\d+) KIA: (.*?) \(stage (\w+), beat (\w+)\)", txt):
        r["wing_kia"].append({"t": float(m.group(1)), "slot": m.group(2), "cause": m.group(3), "stage": m.group(4), "after": float(m.group(1)) > t_dead})
    r["downed"] = [m.group(2) for m in re.finditer(r"DOWNED (\S+) \((.*?)\)", txt)]
    aa = re.search(r"AA RESOLVE .*", txt)
    r["aa_kia"] = len(re.findall(r"\d\d KIA \(", aa.group(0))) if aa else 0
    r["ammo_low"] = len(re.findall(r"low on rounds", txt))
    r["rearm_ai"] = len(re.findall(r"rearmed at the ammunition truck", txt))
    return r


def main():
    d = sys.argv[1]
    runs = [parse(p) for p in sorted(glob.glob(os.path.join(d, "*.log")))]
    by = collections.OrderedDict()
    for g in ["D", "C", "B", "A", "S"]:
        rs = [r for r in runs if r["grade"] == g]
        if rs:
            by[g] = rs
    if "--runs" in sys.argv:
        for r in runs:
            wk = ", ".join("%s %s (%s%s)" % (k["slot"], k["cause"], k["stage"], " after you" if k["after"] else "") for k in r["wing_kia"])
            print("%-14s %s %-38s civ %4.0f%% out  wing: %s%s" % (r["name"], r["grade"], r["status"][:38], 100.0 * r["saved"] / max(r["total"], 1), wk or "-",
                  ("  | YOU: %s @%.0f" % (r["player_died"][1], r["player_died"][0])) if r["player_died"] else ""))
    print("| grade | runs | objective done | civilians out (mean) | wing KIA in flight / sortie | + after-action / sortie | the player died | convoys lost / sortie |")
    print("|---|---|---|---|---|---|---|---|")
    causes = collections.Counter()
    downs = collections.Counter()
    for g, rs in by.items():
        n = len(rs)
        won = sum(1 for r in rs if r["won"])
        civ = sum(100.0 * r["saved"] / max(r["total"], 1) for r in rs) / n
        wk = [k for r in rs for k in r["wing_kia"] if not k["after"]]
        pd = sum(1 for r in rs if r["player_died"])
        cl = sum(r["convoys_lost"] for r in rs) / n
        aa = sum(r["aa_kia"] for r in rs) / n
        print("| %s | %d | %d/%d | %.0f%% | %.2f | %.2f | %d/%d | %.1f |" % (g, n, won, n, civ, len(wk) / n, aa, pd, n, cl))
        for k in wk:
            causes["%s (%s)" % (k["cause"], k["stage"])] += 1
        for r in rs:
            for x in r["downed"]:
                downs[x] += 1
    print("wing KIA causes (in flight):", ", ".join("%s x%d" % (k, v) for k, v in causes.most_common()))
    print("DOWNED causes:", ", ".join("%s x%d" % (k, v) for k, v in downs.most_common()))
    pdc = collections.Counter(r["player_died"][1].split(" (")[0] for r in runs if r["player_died"])
    print("player deaths:", ", ".join("%s x%d" % (k, v) for k, v in pdc.most_common()))


if __name__ == "__main__":
    main()
