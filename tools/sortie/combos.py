#!/usr/bin/env python3
"""The modular sortie's combination test (docs/sortie_modules.md).

Every combination of LASERJAGD's variants is too many to fly (2,700 on Kitayama: ~3 min each
headless), so this flies a COVERING SET: every variant at least once and every pair of variants of
two ADJACENT stages together at least once (chaining is between neighbours: what one stage leaves,
the next picks up), plus the withdrawal paths (bingo before the nest, no ammo on the line). The full
product is checked statically first (--sortie-validate: every combination compiled, its beat chain
walked). Each run: the autopilot (--auto=story) with --tough and --sortie-ace (a test pilot that
survives and a Laser-class that dies every few seconds near it: chaining, not difficulty), forced to
the combination with --sortie-roll. PASS = every stage with beats entered, in order, the debrief
reached (MISSION STATUS), no script error; the abort runs must end FAILURE - WITHDRAWN.

  python tools/sortie/combos.py [--out DIR] [--jobs 3] [--only N] [--list]

Never kills Godot by image name: only the processes it started, by their own handles (timeout).
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
TYPE = "laserjagd"
MISSION = {"laserjagd": "hunt_laser", "refugee": "refugee_evac", "captain": "captain_wing"}


def load(p):
    return json.load(open(os.path.join(ROOT, p), encoding="utf-8"))


def chaff_allowed(zone):
    z = load("data/zones/%s.json" % zone)
    if "chaff_allowed" in z:
        return bool(z["chaff_allowed"])
    try:
        return bool(load("data/sorties/zones/%s.json" % zone).get("chaff_allowed", False))
    except OSError:
        return False


def zone_evac(zone):
    try:
        return load("data/sorties/zones/%s.json" % zone).get("evac", {})
    except OSError:
        return {}


def zone_needs_ok(pk, zone):
    """The zone-level "needs" (SortieGen.needs_ok): chaff_allowed, evac:<kind>. town:<place> is per row (fix_row)."""
    need = pk.get("needs", "")
    if need == "chaff_allowed":
        return chaff_allowed(zone)
    if need.startswith("evac:"):
        return need[5:] in zone_evac(zone)
    return True


def fix_row(row, stages, zone):
    """A row's town-dependent stand-ins (needs town:<place>: the rolled town hasn't got it): as the roll would fly it."""
    town = None
    for i, (sid, _) in enumerate(stages):
        pk = load("data/sorties/%s/%s_%s.json" % (TYPE, sid, row[i]))
        if "town" in pk:
            town = zone_evac(zone).get(pk["town"], {})
        need = pk.get("needs", "")
        if need.startswith("town:") and pk.get("else"):
            cur = town or {}
            for q in need[5:].split("."):
                cur = cur.get(q) if isinstance(cur, dict) else None
            if cur is None:
                row[i] = pk["else"]
    return row


def has_beats(sid, v):
    return bool(load("data/sorties/%s/%s_%s.json" % (TYPE, sid, v)).get("beats"))


def stages_and_rules(zone):
    d = load("data/sorties/%s/sortie.json" % TYPE)
    stages = []
    excl = set()
    for st in d["stages"]:
        vs = []
        for v in st["variants"]:
            pk = load("data/sorties/%s/%s_%s.json" % (TYPE, st["id"], v))
            if not zone_needs_ok(pk, zone) and pk.get("else"):
                v = pk["else"]  # (the zone's stand-in: what the roll would fly)
                pk = load("data/sorties/%s/%s_%s.json" % (TYPE, st["id"], v))
            if v not in vs:
                vs.append(v)
            for x in pk.get("excludes", []):
                excl.add(("%s:%s" % (st["id"], v), x))
        stages.append((st["id"], vs))
    return stages, excl


def ok(row, stages, excl):
    have = set("%s:%s" % (stages[i][0], row[i]) for i in range(len(stages)) if row[i] is not None)
    return not any(a in have and b in have for a, b in excl)


def covering(stages, excl):
    """Greedy: every adjacent pair (and so every variant) at least once."""
    need = set()
    for i in range(len(stages) - 1):
        for a in stages[i][1]:
            for b in stages[i + 1][1]:
                if ok_pair(stages, excl, i, a, b):
                    need.add((i, a, b))
    rows = []
    while need:
        i0, a0, b0 = sorted(need)[0]
        row = [None] * len(stages)
        row[i0], row[i0 + 1] = a0, b0
        # Fill outwards from the fixed pair, each time the value covering most still-needed pairs.
        for i in list(range(i0 + 2, len(stages))) + list(range(i0 - 1, -1, -1)):
            best, bs = None, -1
            for v in stages[i][1]:
                trial = list(row)
                trial[i] = v
                if not ok(trial, stages, excl):
                    continue
                sc = 0
                if i > 0 and row[i - 1] is not None and (i - 1, row[i - 1], v) in need:
                    sc += 1
                if i < len(stages) - 1 and row[i + 1] is not None and (i, v, row[i + 1]) in need:
                    sc += 1
                if sc > bs:
                    best, bs = v, sc
            row[i] = best
        if not ok(row, stages, excl):
            need.discard((i0, a0, b0))
            continue
        for i in range(len(stages) - 1):
            need.discard((i, row[i], row[i + 1]))
        rows.append(row)
    return rows


def ok_pair(stages, excl, i, a, b):
    x, y = "%s:%s" % (stages[i][0], a), "%s:%s" % (stages[i + 1][0], b)
    return (x, y) not in excl and (y, x) not in excl


def grade_stages(zone, g):
    """A DIFFICULTY grade's own space on a zone: each stage's variants its weights allow (a stage it
    doesn't list: the packs' weight for its tier), the grade's stand-ins first."""
    d = load("data/sorties/%s/sortie.json" % TYPE)
    gs = d["grades"][g]
    chaff = chaff_allowed(zone)
    stages, excl = [], set()
    for st in d["stages"]:
        vs = []
        for v in st["variants"]:
            pk = load("data/sorties/%s/%s_%s.json" % (TYPE, st["id"], v))
            if st["id"] in gs.get("weights", {}):
                w = gs["weights"][st["id"]].get(v, 0)
            else:
                w = pk.get("weight", 1)
                w = w.get(gs.get("tier", "hard"), w.get("all", 1)) if isinstance(w, dict) else w
            if w <= 0:
                continue
            if not zone_needs_ok(pk, zone) and pk.get("else"):
                v = gs.get("else", {}).get("%s:%s" % (st["id"], v), pk["else"])
                pk = load("data/sorties/%s/%s_%s.json" % (TYPE, st["id"], v))
            if v not in vs:
                vs.append(v)
            for x in pk.get("excludes", []):
                excl.add(("%s:%s" % (st["id"], v), x))
        stages.append((st["id"], vs))
    return stages, excl


def variant_cover(stages, excl):
    """Every variant of every stage at least once (row k: each stage's k-th variant, wrapping; an
    exclusion moves the later stage on to its next variant)."""
    rows = []
    for k in range(max(len(vs) for s, vs in stages)):
        row = []
        for i, (s, vs) in enumerate(stages):
            for j in range(len(vs)):
                v = vs[(k + j) % len(vs)]
                if ok(row + [v] + [None] * (len(stages) - i - 1), stages, excl):
                    break
            row.append(v)
        rows.append(row)
    return rows


def run(job):
    name, roll, extra, expect, out = job
    log = os.path.join(out, name + ".log")
    test_pilot = [] if expect == "survive" else ["--tough", "--invuln", "--sortie-ace"]  # (survive: the real thing, the autopilot can die)
    forced = ["--sortie-roll=" + roll] if roll else []
    args = [GODOT, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--path", ROOT, "--", "--mission=" + MISSION[TYPE], "--auto=story"] + forced + [
            "--sortie-seed=%d" % (sum(ord(c) * (i + 1) for i, c in enumerate(name + roll)) % 100000)] + test_pilot + ["--quit=1600"] + extra
    t0 = time.time()
    with open(log, "w", encoding="utf-8", errors="replace") as f:
        try:
            subprocess.run(args, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT, timeout=900 if TYPE == "laserjagd" else 1600)
        except subprocess.TimeoutExpired:
            f.write("\nCOMBOS: TIMED OUT\n")
    grade = next((x.split("=", 1)[1].upper() for x in extra if x.startswith("--sortie-grade=")), "")
    return name, roll, verdict(log, roll, expect, grade), time.time() - t0


def verdict(log, roll, expect, grade=""):
    txt = open(log, encoding="utf-8", errors="replace").read()
    probs = []
    if "SCRIPT ERROR" in txt:
        probs.append("script error: " + re.search(r"SCRIPT ERROR: (.*)", txt).group(1)[:120])
    seen = []
    for st in re.findall(r"SORTIE [0-9.]+ stage (\w+) beat", txt):
        if not seen or seen[-1] != st:
            seen.append(st)
    run_line = re.search(r"SORTIE run: (\S+) \(.*grade (\S+), threat (\d+).*nest groups (\d+)\)", txt)
    if not roll and run_line:
        roll = run_line.group(1)  # (a rolled run: what it rolled)
    picks = [p.split(":") for p in roll.split(",")] if roll else []
    want = [s for s, v in picks if s != "zone" and not (s == "extra" and v == "none") and has_beats(s, v)]
    status = re.search(r"MISSION STATUS %s: (.*)" % MISSION[TYPE], txt)
    died = re.search(r"PLAYER DIED ([0-9.]+): (.*)", txt)
    if grade:
        if run_line is None or run_line.group(2) != grade:
            probs.append("not flown at %s TIER (%s)" % (grade, run_line.group(2) if run_line else "no SORTIE run line"))
        if status is not None and ("[%s TIER]" % grade) not in status.group(1):
            probs.append("the status doesn't carry the tier")
    if expect == "survive":
        pass  # (dying is allowed: the run must still reach the debrief cleanly)
    elif expect == "full":
        missing = [s for s in want if s not in seen]
        if missing:
            probs.append("stages never entered: %s" % ",".join(missing))
        order = [s for s in seen if s in want]
        if order != [s for s in want if s in order]:
            probs.append("out of order: %s" % ">".join(seen))
    else:
        if "WITHDRAW (" not in txt:
            probs.append("no withdrawal")
        if expect == "abort" and (status is None or "WITHDRAWN" not in status.group(1)):
            probs.append("expected FAILURE - WITHDRAWN")
        if expect == "recall" and "recalled" not in txt:
            probs.append("expected a recall")
    if expect == "captain":
        # THE CAPTAIN'S WING: her machine knocked past the recall (--captain-hurt-at): she orders it,
        # the sortie fails with her reason.
        probs = [q for q in probs if q != "no withdrawal"]
        if "CAPTAIN" not in txt or " RECALL: " not in txt:
            probs.append("Kurenai never ordered the recall")
        if status is None or "RECALLED BY CAPT. KURENAI" not in status.group(1):
            probs.append("expected FAILURE - WITHDRAWN - RECALLED BY CAPT. KURENAI")
    if status is None and expect == "survive":
        status = re.match(r"(.*)", "STALLED - the autopilot never finished the stage (%s)" % (seen[-1] if seen else "-"))  # (not a script failure: the autopilot is no ace)
    elif status is None:
        probs.append("no debrief (MISSION STATUS)")
    if "COMBOS: TIMED OUT" in txt:
        probs.append("timed out")
    return {"ok": not probs, "problems": probs, "stages": ">".join(seen), "status": status.group(1) if status else "-",
            "kia": len(re.findall(r"wingman \d+ KIA", txt)), "end": (re.search(r"the end: ending (\w)", txt) or [None, "-"])[1],
            "roll": roll, "threat": int(run_line.group(3)) if run_line else -1, "nest": int(run_line.group(4)) if run_line else -1,
            "died": ("%s s: %s" % (died.group(1), died.group(2))) if died else ""}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "recordings", "sortie_combos_" + time.strftime("%Y%m%d_%H%M%S")))
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--only", type=int, default=0)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--names", default="", help="only these runs (e.g. kitayama_c05,abort_bingo)")
    ap.add_argument("--type", default="laserjagd", help="the sortie type: laserjagd | refugee | captain")
    ap.add_argument("--zones", default="")
    ap.add_argument("--tiers", default="", help="instead: each DIFFICULTY grade's covering set (every variant the grade allows, on every zone, flown at that grade), e.g. C,B,A,S or all")
    ap.add_argument("--survive", type=int, default=0, help="instead: N rolled sorties per grade (--tiers) flown for real (no --invuln/--tough/--sortie-ace): who lives")
    ap.add_argument("--survive-ace", action="store_true", help="--survive with --sortie-ace (a Laser-class near the pilot dies every 3 s at the nest: the autopilot can't finish the hunt alone; the route, the line and the way out stay real)")
    a = ap.parse_args()
    global TYPE
    TYPE = a.type
    if not a.zones:
        a.zones = ",".join(load("data/missions/%s.json" % MISSION[TYPE]).get("zones", {"kitayama": 1}).keys())
    jobs = []
    gt = load("data/sorties/%s/sortie.json" % TYPE).get("grades", {})
    tiers = [g for g in gt.get("order", []) if gt[g].get("allowed", True)] if a.tiers in ("all", "") else a.tiers.upper().split(",")
    if a.tiers or a.survive:
        for g in tiers:
            if a.survive:
                for k in range(a.survive):
                    jobs.append(["survive_%s_%02d" % (g, k), "", ["--sortie-grade=" + g] + (["--sortie-ace"] if a.survive_ace else []), "survive"])
                continue
            for zone in a.zones.split(","):
                stages, excl = grade_stages(zone, g)
                for k, row in enumerate(variant_cover(stages, excl)):
                    row = fix_row(list(row), stages, zone)
                    roll = "zone:%s," % zone + ",".join("%s:%s" % (stages[i][0], row[i]) for i in range(len(stages)))
                    jobs.append(["%s_%s_v%02d" % (g, zone, k), roll, ["--sortie-grade=" + g], "full"])
        print("COMBOS tiers %s: %d runs" % (",".join(tiers), len(jobs)))
    for zone in ([] if a.tiers or a.survive else a.zones.split(",")):
        stages, excl = stages_and_rules(zone)
        rows = covering(stages, excl)
        for k, row in enumerate(rows):
            row = fix_row(list(row), stages, zone)
            roll = "zone:%s," % zone + ",".join("%s:%s" % (stages[i][0], row[i]) for i in range(len(stages)))
            jobs.append(["%s_c%02d" % (zone, k), roll, [], "full"])
    stages, excl = stages_and_rules("kitayama")
    rows = covering(stages, excl)
    base = "zone:kitayama," + ",".join("%s:%s" % (s, vs[0]) for s, vs in stages)
    if not (a.tiers or a.survive):
        if TYPE == "laserjagd":
            jobs.append(["abort_bingo", base, ["--sortie-bingo-at=150"], "abort"])
            jobs.append(["recall_dry", base.replace("extra:none", "extra:help").replace("exit:hold", "exit:bomb"), ["--sortie-dry-at=extra:20"], "recall"])
            jobs.append(["abort_dry", base, ["--sortie-dry-at=push:10"], "abort"])
        elif TYPE == "captain":
            # The withdrawal (bingo in the job: FAILURE - WITHDRAWN) and Kurenai's recall (her machine knocked
            # past the threshold in the job: FAILURE - WITHDRAWN, RECALLED BY CAPT. KURENAI).
            jobs.append(["abort_bingo", base, ["--sortie-bingo-at=110"], "abort"])
            jobs.append(["captain_recall_D", base, ["--captain-hurt-at=100", "--sortie-grade=D"], "captain"])
            jobs.append(["captain_recall_C", base.replace("main:charge", "main:probe"), ["--captain-hurt-at=80", "--sortie-grade=C"], "captain"])
        else:
            # The withdrawal: bingo in the middle of the hold (the town abandoned: FAILURE - WITHDRAWN).
            jobs.append(["abort_bingo", base, ["--sortie-bingo-at=240"], "abort"])
    total = 1
    for s, vs in stages:
        total *= len(vs)
    print("COMBOS %d stages, %d variants, the full product %d (before exclusions); covering set %d runs + the withdrawal runs" % (
        len(stages), sum(len(v) for s, v in stages), total, len(rows)))
    if a.list:
        for j in jobs:
            print(j[0], j[1], " ".join(j[2]))
        return
    if a.only:
        jobs = jobs[:a.only]
    if a.names:
        jobs = [j for j in jobs if j[0] in a.names.split(",")]
    os.makedirs(a.out, exist_ok=True)
    for j in jobs:
        j.append(a.out)
    results = []
    with ThreadPoolExecutor(a.jobs) as ex:
        for name, roll, v, secs in ex.map(run, jobs):
            results.append([name, roll, v, secs])
            print("COMBO %s %s (%.0f s): %s  [%s]  %s, ending %s, %d KIA%s%s" % (name, "PASS" if v["ok"] else "FAIL", secs, v["roll"], v["stages"], v["status"], v["end"], v["kia"],
                  (", PLAYER DIED at " + v["died"]) if v["died"] else "", ("  -- " + "; ".join(v["problems"])) if v["problems"] else ""), flush=True)
    if a.survive:
        for g in tiers:
            rs = [r[2] for r in results if r[0].startswith("survive_%s_" % g)]
            if rs:
                alive = sum(1 for v in rs if not v["died"])
                won = sum(1 for v in rs if v["status"].startswith("VICTORY") or v["status"].startswith("PYRRHIC"))
                print("SURVIVE %s TIER: player alive %d/%d, objective done %d/%d, wingmen KIA %d over %d sorties (%.1f each)" % (
                    g, alive, len(rs), won, len(rs), sum(v["kia"] for v in rs), len(rs), sum(v["kia"] for v in rs) / len(rs)))
    bad = [r for r in results if not r[2]["ok"]]
    print("COMBOS %s: %d runs, %d failed (logs in %s)" % ("PASS" if not bad else "FAIL", len(results), len(bad), a.out))
    json.dump(results, open(os.path.join(a.out, "summary.json"), "w"), indent=1)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
