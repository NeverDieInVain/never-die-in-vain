#!/usr/bin/env python3
"""Regression check: a short tier of qa_sweep jobs that reports only what NEWLY broke.

  python tools/regress.py --since REV     only the jobs whose areas the files changed since REV touch (Play updates)
  python tools/regress.py --all           the whole tier, perf_guard included (builds)
  python tools/regress.py --list [--since REV | --all]   what would run, and why
  options: --jobs N (parallel, default 3), --no-save (don't move the baseline), --out DIR,
           --seed (the first run: save the baseline even with failures), --only REGEX (a subset of the picked jobs)

The tier, its areas and which changed paths wake which area: data/regress/tier.json. Known gaps that
shouldn't block: data/regress/known.json. The last result of every job: data/regress/baseline.json,
written after a run with no new failures (so it is the last known good, per job, with its commit);
REGRESS_BASE=<path> keeps it elsewhere.

Runs in the checkout it lives in (qa_sweep's ROOT): the Play copy's own tools/regress.py tests the Play copy.
Exit 0: nothing newly broken (known gaps and jobs that already failed at the baseline don't count).
Exit 1: a job that passed at the baseline (or has no baseline) fails now. Exit 2: bad usage.
Prints "REGRESS: PASS" or "REGRESS: FAIL" last.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import qa_sweep as Q  # noqa: E402

ROOT = Q.ROOT
TIER = os.path.join(ROOT, "data", "regress", "tier.json")
KNOWN = os.path.join(ROOT, "data", "regress", "known.json")
# (REGRESS_BASE: the Play copy is a detached checkout that gets reset, so tools/play_update.sh keeps the baseline in the main project)
BASE = os.environ.get("REGRESS_BASE") or os.path.join(ROOT, "data", "regress", "baseline.json")


def git(*a):
    return subprocess.run(["git", "-C", ROOT] + list(a), capture_output=True, text=True, encoding="utf-8").stdout.strip()


def areas_for(paths, rules):
    """{area: [a path that woke it]}; 'all' = every area."""
    woke = {}
    for p in paths:
        hit = None
        for pat, areas in rules:
            if re.search(pat, p):
                hit = areas
                break
        if hit is None:
            hit = "all"
        for a in (["*"] if hit == "all" else hit):
            woke.setdefault(a, p)
    return woke


def pick(tier, since, everything):
    names = list(tier["jobs"].keys())
    if everything:
        return names, {"*": "--all"}
    files = [f for f in git("diff", "--name-only", since + "..HEAD").splitlines() if f]
    files += [f for f in git("diff", "--name-only").splitlines() if f]  # (uncommitted edits count too)
    woke = areas_for(sorted(set(files)), tier["areas"])
    if not woke:
        return [], woke
    if "*" in woke:
        chosen = names
    else:
        chosen = [n for n in names if set(tier["jobs"][n]) & set(woke)]
        if "boot" not in woke:
            chosen = ["menu"] + [n for n in chosen if n != "menu"]  # (anything runnable changed: the game still boots)
    chosen = [n for n in chosen if n not in tier.get("build_only", [])]
    return chosen, woke


def build_jobs(chosen, tier, out):
    sweep = {j["name"]: j for j in Q.jobs(out, False)}
    L, missing = [], []
    for n in chosen:
        if n in tier.get("smoke", {}):
            L.append(Q.J(n, "smoke", list(tier["smoke"][n]), 600, True))
        elif n in sweep:
            L.append(sweep[n])
        else:
            missing.append(n)
    return L, missing


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--since", default="")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--no-save", action="store_true")
    ap.add_argument("--only", default="", help="regex: only the picked jobs whose names match")
    ap.add_argument("--seed", action="store_true", help="first run: save the baseline even with failures (they show as STILL after)")
    ap.add_argument("--out", default="")
    a = ap.parse_args()
    tier = json.load(open(TIER, encoding="utf-8"))
    known = json.load(open(KNOWN, encoding="utf-8")).get("jobs", {})
    base = json.load(open(BASE, encoding="utf-8")) if os.path.exists(BASE) else {"jobs": {}}
    since = a.since or base.get("commit", "")
    if not a.all and not since:
        print("regress: no --since and no baseline commit yet: run --all once (or pass --since REV)")
        sys.exit(2)
    out = os.path.abspath(a.out or os.path.join(ROOT, "recordings", "regress_" + time.strftime("%Y%m%d_%H%M%S")))
    if not a.list:
        os.makedirs(os.path.join(out, "shots"), exist_ok=True)
    chosen, woke = pick(tier, since, a.all)
    if a.only:
        chosen = [n for n in chosen if re.search(a.only, n)]
    head = git("rev-parse", "--short", "HEAD")
    print("REGRESS at %s, %s" % (head, "the whole tier" if a.all else "changes since " + since[:12]))
    for ar, why in sorted(woke.items()):
        print("  area %-7s woken by %s" % ("all" if ar == "*" else ar, why))
    L, missing = build_jobs(chosen, tier, out)
    for n in missing:
        print("  (tier job %s isn't in qa_sweep any more: fix data/regress/tier.json)" % n)
    if a.list:
        for j in L:
            print("  %-24s %s" % (j["name"], " ".join(j["args"] or j["cmd"] or [])[:120]))
        return
    if not L:
        print("REGRESS: PASS (nothing runnable changed)")
        return
    t0 = time.time()
    par = sorted([j for j in L if j["group"] not in ("mp", "perf")], key=lambda j: -j["timeout"])
    ser = [j for j in L if j["group"] == "mp"] + [j for j in L if j["group"] == "perf"]
    print("  %d jobs (%d parallel x%d, %d one at a time) -> %s" % (len(L), len(par), a.jobs, len(ser), out), flush=True)
    results = []

    def done(r):
        results.append(r)
        print("  [%4ds] %-24s %s" % (time.time() - t0, r["name"], r["result"]), flush=True)

    with ThreadPoolExecutor(max_workers=a.jobs) as ex:
        for f in as_completed([ex.submit(Q.run, j, out) for j in par]):
            done(f.result())
    for j in ser:
        done(Q.run(j, out))
    # A job run beside two others that failed an audit with no script error, and wasn't failing before: once more by itself.
    # (2026-12-02: smoke_ljv2 and smoke_hive failed a wing audit in the whole tier and passed 5 of 5 alone: the machine's
    # load, three games at once and the frames long.) Passing alone it counts as passed, and is listed FLAKY.
    flaky = []
    for r in list(results):
        b0 = base["jobs"].get(r["name"])
        if r["result"] == "OK" or r["script_errors"] or r["name"] in known or (b0 and b0["result"] != "OK"):
            continue
        j = next((x for x in par if x["name"] == r["name"]), None)
        if j is None:
            continue
        rout = os.path.join(out, "alone")
        os.makedirs(os.path.join(rout, "shots"), exist_ok=True)
        r2 = Q.run(j, rout)
        print("  [%4ds] %-24s %s (again, alone)" % (time.time() - t0, r2["name"], r2["result"]), flush=True)
        if r2["result"] == "OK":
            flaky.append((r["name"], (r["fails"] or ["?"])[0]))
            results[results.index(r)] = r2
    order = [j["name"] for j in L]
    results.sort(key=lambda r: order.index(r["name"]))
    json.dump(results, open(os.path.join(out, "results.json"), "w"), indent=1)

    new, still, gaps, fixed = [], [], [], []
    for r in results:
        b = base["jobs"].get(r["name"])
        if r["result"] == "OK":
            if b and b["result"] != "OK":
                fixed.append(r["name"])
            continue
        if r["name"] in known:
            gaps.append((r, known[r["name"]]))
        elif b and b["result"] != "OK":
            still.append((r, b))
        else:
            new.append((r, b))
    mins = (time.time() - t0) / 60
    lines = ["", "REGRESS %s: %d jobs in %.1f min" % (head, len(results), mins)]
    for r, b in new:
        lines.append("  NEW FAIL  %-22s %s  (last good: %s)" % (r["name"], r["result"], b["commit"] if b else "never run"))
        for k in list(r["script_errors"])[:3]:
            lines.append("            SCRIPT %s" % k[:150])
        for k in r["fails"][:3]:
            lines.append("            FAIL   %s" % k[:150])
        lines.append("            log: %s" % os.path.join(out, r["name"] + ".log"))
    for r, b in still:
        lines.append("  STILL     %-22s %s  (failing since %s)" % (r["name"], r["result"], b.get("since", b["commit"])))
    for r, why in gaps:
        lines.append("  KNOWN     %-22s %s  (%s)" % (r["name"], r["result"], why))
    for n in fixed:
        lines.append("  FIXED     %s" % n)
    for n, why in flaky:
        lines.append("  FLAKY     %-22s failed beside the others, passed alone: %s" % (n, why[:110]))
    ok = not new
    if a.seed and new:
        lines.append("  (--seed: these become the baseline: fix them, or list them in data/regress/known.json)")
    if (ok or a.seed) and not a.no_save:
        for r in results:
            prev = base["jobs"].get(r["name"], {})
            e = {"result": r["result"], "commit": head, "date": time.strftime("%Y-%m-%d %H:%M")}
            if r["result"] != "OK":
                e["since"] = prev.get("since", prev.get("commit", head)) if prev.get("result", "OK") != "OK" else head
            base["jobs"][r["name"]] = e
        base["commit"] = git("rev-parse", "HEAD")
        base["date"] = time.strftime("%Y-%m-%d %H:%M")
        json.dump(base, open(BASE, "w", encoding="utf-8", newline="\n"), indent=1, sort_keys=True)
        lines.append("  baseline moved to %s (data/regress/baseline.json)" % head)
    lines.append("REGRESS: %s" % ("PASS" if ok else "FAIL"))
    txt = "\n".join(lines)
    open(os.path.join(out, "summary.txt"), "w", encoding="utf-8").write(txt + "\n")
    print(txt)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
