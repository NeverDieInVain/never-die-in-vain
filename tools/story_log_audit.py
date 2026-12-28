"""Story-mission log audit (the prologue audit, 2026-10-20): reads the logs of many runs of PROLOGUE I / II /
FIREFLIES (--auto=story --radiolog [--wingmode-log] [--framelog]; tools/qa_sweep.py's story_* and ff_* jobs write
them) and reports, per mission: each run's status and death; the beat table (each beat's length and start,
mean +-sd [min-max] over the full runs; a beat that ran into its "until" t / "max" cap is marked); per run: radio
silences over 8 s, lines cut, urgent lines cutting others or waiting over 1 s, scripted lines twice, dropped /
skipped / missing lines, story stalls (cues waiting 30 s, drills timed out, lines too late); the scripted lines'
order against the first full run; FIREFLIES' last stand timeline (s from its start); BETA hunting / within 40 m
per beat; WINGMODE verdicts; load times and FRAMELOG lines; unique engine errors (headless noise left out).
A log's mission comes from its file name (prologue_01* / tutorial_02* / story_01* / ff_*).

  python tools/story_log_audit.py LOGDIR [LOGDIR...] [--m=story_01] > report.txt
"""
import glob, json, os, re, statistics as st, sys
from collections import defaultdict, Counter
sys.stdout.reconfigure(encoding="utf-8")
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

BENIGN = [r"save_png", r"p_image", r"get_image", r"viewport texture", r"RID allocations", r"ObjectDB instances",
          r"resources still in use", r"Pages in use", r"Parameter \"t\" is null", r"physics interpolation", r"leaked at exit"]

def mission_of(name):
    for m in ("prologue_01", "tutorial_02", "story_01"):
        if name.startswith(m):
            return m
    if name.startswith("ff_"):
        return "story_01"
    return "?"

def urgent_ids(m):
    d = json.load(open(os.path.join(ROOT, "data/missions/%s.json" % m), encoding="utf-8"))
    u = set()
    def walk(o):
        if isinstance(o, list):
            if len(o) >= 3 and o[1] in ("urgent",) and isinstance(o[2], str):
                u.add(o[2])
            for x in o: walk(x)
        elif isinstance(o, dict):
            for x in o.values(): walk(x)
    walk(d)
    return u

def beat_caps(m):
    d = json.load(open(os.path.join(ROOT, "data/missions/%s.json" % m), encoding="utf-8"))
    caps = {}
    for b in d["story"]["beats"]:
        t = b.get("until", {}).get("t") if isinstance(b.get("until"), dict) else None
        if t: caps[b["id"]] = float(t)
        if b.get("max"): caps[b["id"]] = float(b["max"])
    return caps

def parse(path):
    txt = open(path, encoding="utf-8", errors="replace").read()
    r = {"name": os.path.basename(path)[:-4], "path": path}
    r["mission"] = mission_of(r["name"])
    r["beats"] = [(float(t), b) for t, b in re.findall(r"^STORY ([0-9.]+) beat (\S+)  \(", txt, re.M)]
    r["onair"] = [(float(t), i, s, int(tier), float(w)) for t, i, s, tier, w in re.findall(r"^RADIOLOG ([0-9.]+) on air  (\S+) \((\S+), tier (\d+), waited ([0-9.]+) s\)", txt, re.M)]
    r["clip"] = {}
    for t, i, ln, e in re.findall(r"^RADIOLOG ([0-9.]+) clip  (\S+) ([0-9.]+) s \(audio ends ([0-9.]+)\)", txt, re.M):
        r["clip"].setdefault(i, []).append((float(t), float(e)))
    r["over"] = [(float(t), s, i) for t, s, i in re.findall(r"^RADIO ([0-9.]+) (\S+): (\S+) \(over\)", txt, re.M)]
    r["cut"] = re.findall(r"^RADIOLOG ([0-9.]+) CUT (\S+) with ([0-9.]+) s of its clip left \((.*)\)", txt, re.M)
    r["urgcut"] = re.findall(r"^RADIOLOG ([0-9.]+) (\S+) cuts (\S+) \(urgent\)", txt, re.M)
    r["preempt"] = re.findall(r"^RADIOLOG ([0-9.]+) (\S+) \(critical\) pre-empts (\S+)", txt, re.M)
    r["dropped"] = re.findall(r"^RADIOLOG ([0-9.]+) dropped (\S+) \((.*)\)", txt, re.M)
    r["skipped"] = re.findall(r"^RADIOLOG ([0-9.]+) skipped queued (\S+) \((.*)\)", txt, re.M)
    r["noline"] = re.findall(r"^RADIOLOG ([0-9.]+) no line (\S+)", txt, re.M)
    r["stall"] = re.findall(r"^STORY ([0-9.]+) (cue waited .*|epilogue: cue .*|.*timed out.*|drill .*not done.*|not everyone's down.*|the pilot's still not down.*|THE END: the breach stalled.*|SLAVE OVERRIDE.*|.* dropped: too late to be true.*|lead holding short.*)$", txt, re.M)
    r["death"] = re.findall(r"^STORY ([0-9.]+) Four is dead \((.*?)\) in beat (\S+)", txt, re.M)
    r["gone"] = re.findall(r"^STORY ([0-9.]+) (\S+) gone: ", txt, re.M)
    r["status"] = re.findall(r"MISSION STATUS (\S+): (.*)", txt)
    r["load"] = re.findall(r"^LOAD ([^:]+(?::[^:]+)?): build (\d+) ms", txt, re.M)
    r["frame"] = re.findall(r"^FRAMELOG .*$", txt, re.M)
    r["closing"] = [(float(t), int(a), int(b), int(c)) for t, a, b, c in re.findall(r"^STORY ([0-9.]+) closing: (\d+) BETA within 40 m of you, (\d+) of the flight; (\d+) hunting", txt, re.M)]
    r["wingmode"] = re.findall(r"^WINGMODE .*$", txt, re.M)
    r["errors"] = Counter()
    lines = txt.splitlines()
    for k, l in enumerate(lines):
        if l.startswith("SCRIPT ERROR") or l.startswith("ERROR") or l.startswith("WARNING") or "Parse Error" in l:
            if any(re.search(b, l) for b in BENIGN):
                continue
            at = lines[k + 1].strip() if k + 1 < len(lines) else ""
            r["errors"][(l.strip()[:200] + " | " + at[:120])] += 1
    r["story_lines"] = re.findall(r"^STORY ([0-9.]+) (stray.*|jump_wreck.*|OPEN FIRE.*|fire order.*|THE END.*|gallop.*|epilogue.*|the funeral.*|debrief.*|ending .*|protection .*|the last stand's guard.*)$", txt, re.M)
    r["end_t"] = max([b[0] for b in r["beats"]] + [0.0])
    r["txt"] = txt
    return r

def beat_table(runs):
    # durations per beat (consecutive beat starts)
    d = defaultdict(list)
    starts = defaultdict(list)
    for r in runs:
        b = r["beats"]
        for i in range(len(b)):
            starts[b[i][1]].append(b[i][0])
            if i + 1 < len(b):
                d[b[i][1]].append(b[i + 1][0] - b[i][0])
    order = []
    for r in runs:
        for t, x in r["beats"]:
            if x not in order: order.append(x)
    return order, d, starts

def fmt(xs):
    if not xs: return "-"
    if len(xs) == 1: return "%.1f" % xs[0]
    return "%.1f +-%.1f [%.0f-%.0f] n%d" % (st.mean(xs), st.pstdev(xs), min(xs), max(xs), len(xs))

def gaps(r):
    """silence gaps: between the end of one clip and the next on-air, inside beats."""
    ev = []
    for t, i, s, tier, w in r["onair"]:
        ends = [e for (tt, e) in r["clip"].get(i, []) if abs(tt - t) < 0.2]
        ev.append((t, ends[0] if ends else t + 2.5, i))
    ev.sort()
    out = []
    end = None
    for t, e, i in ev:
        if end is not None and t - end > 8.0:
            beat = [b for (bt, b) in r["beats"] if bt <= end]
            out.append((end, t, t - end, beat[-1] if beat else "-", i))
        end = max(end or 0, e)
    return out

def main(dirs, only=()):
    runs = []
    for d in dirs:
        for p in sorted(glob.glob(os.path.join(d, "*.log"))):
            if os.path.getsize(p) > 0 and (not only or any(os.path.basename(p).startswith(o) for o in only)):
                runs.append(parse(p))
    by_m = defaultdict(list)
    for r in runs:
        by_m[r["mission"]].append(r)
    for m, rs in by_m.items():
        U = urgent_ids(m) if m != "?" else set()
        caps = beat_caps(m) if m != "?" else {}
        print("=" * 100)
        print("MISSION", m, "runs:", len(rs))
        for r in rs:
            print("  %-28s beats %2d last %-12s end %7.1f status %s deaths %s" % (r["name"], len(r["beats"]), r["beats"][-1][1] if r["beats"] else "-", r["end_t"],
                  r["status"][-1] if r["status"] else "-", r["death"]))
        full = [r for r in rs if not r["name"].startswith("ff_")]
        if full:
            order, d, starts = beat_table(full)
            print("  BEAT TABLE (full runs; duration s: mean +-sd [min-max]; start s)")
            for b in order:
                cap = caps.get(b)
                capflag = ""
                if cap and d[b] and max(d[b]) >= cap - 0.5:
                    capflag = "  <-- hit its cap %.0f s in %d runs" % (cap, sum(1 for x in d[b] if x >= cap - 0.5))
                print("    %-14s dur %-34s start %-30s%s" % (b, fmt(d[b]), fmt(starts[b]), capflag))
        for r in rs:
            issues = []
            for g in gaps(r):
                issues.append("GAP %.1f s silence %.1f-%.1f in beat %s (next %s)" % (g[2], g[0], g[1], g[3], g[4]))
            for c in r["cut"]:
                issues.append("CUT %s at %s with %s s left (%s)" % (c[1], c[0], c[2], c[3]))
            for c in r["urgcut"]:
                issues.append("URGENT-CUT %s cuts %s at %s" % (c[1], c[2], c[0]))
            for c in r["preempt"]:
                issues.append("PREEMPT %s pre-empts %s at %s" % (c[1], c[2], c[0]))
            cnt = Counter(i for (_, i, _, _, _) in r["onair"])
            for i, n in cnt.items():
                if n > 1 and (i.startswith(("st_", "p1_", "p2_", "tu2_")) and "_n_" not in i and "nudge" not in i and "moveon" not in i and "_c_" not in i):
                    ts = [t for (t, ii, _, _, _) in r["onair"] if ii == i]
                    issues.append("TWICE %s x%d at %s" % (i, n, ts))
            for t, i, s, tier, w in r["onair"]:
                if i in U and w > 1.0:
                    issues.append("URGENT-LATE %s waited %.2f s (at %.1f)" % (i, w, t))
                elif w > 6.0 and i.startswith(("st_", "p1_", "p2_", "tu2_")):
                    issues.append("LATE %s waited %.2f s (at %.1f)" % (i, w, t))
            for t, i, why in r["dropped"]:
                if i.startswith(("st_", "p1_", "p2_", "tu2_")):
                    issues.append("DROPPED %s at %s (%s)" % (i, t, why))
            for t, i, why in r["skipped"]:
                if i.startswith(("st_", "p1_", "p2_", "tu2_")):
                    issues.append("SKIPPED %s at %s (%s)" % (i, t, why))
            for t, i in r["noline"]:
                issues.append("NOLINE %s at %s" % (i, t))
            for t, s in r["stall"]:
                issues.append("STALL %s %s" % (t, s[:180]))
            for e, n in r["errors"].items():
                issues.append("ERR x%d %s" % (n, e))
            if issues:
                print("  --- %s" % r["name"])
                for x in issues:
                    print("     ", x)
        # line order vs the first full run (scripted lines only, first occurrence)
        ref = next((r for r in rs if not r["name"].startswith("ff_")), None)
        if ref:
            def seq(r):
                s, seen = [], set()
                for t, i, sp, tier, w in r["onair"]:
                    if i.startswith(("st_", "p1_", "p2_", "tu2_")) and "_c_" not in i and "_n_" not in i and i not in seen:
                        seen.add(i); s.append(i)
                return s
            rseq = seq(ref)
            pos = {i: k for k, i in enumerate(rseq)}
            for r in rs:
                if r is ref: continue
                s = [i for i in seq(r) if i in pos]
                inv = [(s[k], s[k + 1]) for k in range(len(s) - 1) if pos[s[k]] > pos[s[k + 1]]]
                missing = [i for i in rseq if i not in set(seq(r))]
                extra = [i for i in seq(r) if i not in pos]
                print("  ORDER %-26s vs %s: %d swaps %s" % (r["name"], ref["name"], len(inv), inv[:12]))
                if not r["name"].startswith("ff_"):
                    print("        missing %s" % missing[:25])
                    print("        extra   %s" % extra[:25])
        # farm stand timeline
        for r in rs:
            ls = [t for (t, b) in r["beats"] if b == "laststand"]
            if not ls: continue
            t0 = ls[0]
            keys = ["st_s5_scope", "st_s5_wait", "st_s5_fire", "st_s2_down", "st_s2_onme", "st_s2_plead", "st_s2_breach", "st_s5_kaede", "st_s5_rage1", "st_s5_rage_end", "st_me_jumps", "st_s5_abandon", "st_me_alone"]
            seen = {}
            for t, i, s, tier, w in r["onair"]:
                if i in keys and i not in seen: seen[i] = t - t0
            ev = []
            for t, s in r["story_lines"]:
                if float(t) >= t0 and s.split(":")[0].split(" ")[0] in ("OPEN", "stray", "jump_wreck", "THE", "epilogue"):
                    ev.append("%.0f:%s" % (float(t) - t0, s[:40]))
            ov = [t - t0 for (t, b) in r["beats"] if b in ("overrun", "epilogue") and t >= t0]
            gn = ["%s@%.0f" % (c, float(t) - t0) for t, c in r["gone"] if float(t) >= t0]
            print("  FARM %-26s %s | gone %s | overrun/epi %s" % (r["name"], " ".join("%s=%.0f" % (k[3:], v) for k, v in seen.items()), gn, ["%.0f" % x for x in ov]))
            for e in ev[:12]:
                print("        ", e)
        # BETA near (closing) per beat
        print("  BETA hunting (max of 'closing' samples) per beat:")
        for r in rs:
            per = defaultdict(list)
            for t, me, fl, hunt in r["closing"]:
                bb = [b for (bt, b) in r["beats"] if bt <= t]
                per[bb[-1] if bb else "-"].append((me, hunt))
            s = " ".join("%s:%d/%d" % (b, max(x[1] for x in v), max(x[0] for x in v)) for b, v in per.items())
            if s: print("    %-26s %s" % (r["name"], s))
        for r in rs:
            for w in r["wingmode"]:
                if "VERDICT" in w or "beat" in w:
                    print("    WM %-24s %s" % (r["name"], w[:160]))
        for r in rs:
            if r["load"]:
                print("    LOAD %-24s %s" % (r["name"], r["load"]))
            for f in r["frame"]:
                if "worst" in f or "frames" in f:
                    print("    FL %-26s %s" % (r["name"], f[:200]))

if __name__ == "__main__":
    ONLY = [a[4:] for a in sys.argv[1:] if a.startswith("--m=")]
    main([a for a in sys.argv[1:] if not a.startswith("--m=")], ONLY)
