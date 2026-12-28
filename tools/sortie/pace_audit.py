"""REFUGEE EXTRACTION's pace and the AI flight's reactions, from --pace-audit logs (scripts/story_sortie.gd
PACEAUDIT lines, once a second; the Developer 2026-10-21: "boring with nothing happening, then confusing and
unclear about what's happening; your squad needs to be a lot more aggressive and reactive with threats").

Per log, over the town's defence (the threat / comp / exit beats; not the transit, the fall-back or the RTB):
  - the longest stretch with no CONTACT (a kill by anyone, awake BETA within CONTACT_R of the player or the AI
    wing, or within CIV_R of the civilians) and no EVENT (a beat or objective change, an evacuation alert, an
    urgent radio call): the dead air;
  - the AI wing's REACTION: each time awake BETA come within REACT_R of an AI wingman (after REACT_QUIET s
    with none that close), the seconds until the AI wing's next kill;
  - the civilians' COVER: each time awake BETA come within CIV_R of the civilians (the muster, the lot, a
    convoy on the road), the seconds until an AI wingman is within COVER_R of that point.
And the SQUAD (the Developer 2026-10-22, "the squad needs to be a lot more aggressive and reactive"): the AI wing's
kills and the player's, the share of seconds with any of the AI wing shooting (ENGAGED) and with BETA near and none of
them shooting (IDLE UNDER THREAT), how far the furthest wingman is from the flight lead (SPREAD: glued or out on a job),
the second element's jobs (EL: its intercepts (CUT / PUSH) and flanks, the seconds on each job), the AI wing's radio calls, its losses over the
whole run (SORTIE ... wingman NN KIA) and the town's ledger at the end (out / dead / left behind; SAVED = out and on
the road, the debrief's share: VICTORY from the sortie's min_saved 0.6, else PYRRHIC). Several logs: a SQUAD TOTALS line
over them. With the second element on (its EL column): SQUAD SPLIT PASS / FAIL (it took at least one CUT / PUSH / FLANK job and
the furthest wingman was SPLIT_P90 m or more off the SL for a tenth of the time).
Verdict per log: PACE AUDIT PASS / FAIL (gap <= MAX_GAP, the worst reaction <= MAX_REACT, the median cover
<= MAX_COVER).

  python tools/sortie/pace_audit.py LOG [LOG...] [--max-gap=45] [--max-react=10]
  python tools/sortie/pace_audit.py --run=OUT.log [--timeout=1500] -- --mission=refugee_evac --auto=story ...   (run, then audit)
"""
import re
import statistics as st
import sys

sys.stdout.reconfigure(encoding="utf-8")
CONTACT_R = 400.0
CIV_R = 300.0
REACT_R = 700.0
REACT_QUIET = 10.0
COVER_R = 450.0
MAX_GAP = 45.0
MAX_REACT = 10.0
MAX_COVER = 30.0
VERBOSE = "--verbose" in sys.argv
AUDITED = re.compile(r"^(threat_|comp_|exit_)")
NOT_AUDITED = re.compile(r"(_end|exit_fb_go)$")

PA = re.compile(r"^PACEAUDIT (\d+) beat=(\S*) kp=(\d+) kw=(\d+) np=(\d+) nw=(\d+) nc=(\d+) wc=(-?\d+) fight=(\d+)/(\d+)(?: eng=(\d+) spread=(\d+) el=(\S+))? obj=(.*?) \| (.*)$")
RADIO = re.compile(r"^RADIOLOG ([\d.]+) on air\s+(\S+) \((\S+),")
CLOSE = re.compile(r"^EVAC ([\d.]+) (ABANDONED|CLOSED): out (\d+), on the road (\d+), dead (\d+), left behind (\d+) of (\d+)")
KIA = re.compile(r"^SORTIE ([\d.]+) wingman (0[123]) KIA: (.*?) \(")
WING = ("01", "02", "03")
TOTALS = []
MIN_SAVED = 0.6
SPLIT_P90 = 300.0
EV = re.compile(r"^(?:EVAC ([\d.]+) ALERT|RADIOLOG ([\d.]+) on air .*tier [01]\b|STORY ([\d.]+) beat )")


def audit(path, max_gap, max_react):
    rows = []
    events = []
    radio = []  # (radio t, id, speaker)
    close = None
    kia = []  # (t, callsign, cause)
    for line in open(path, encoding="utf-8", errors="replace"):
        line = line.rstrip("\n")
        mm = PA.match(line)
        if mm:
            g = mm.groups()
            rows.append({"t": float(g[0]), "beat": g[1], "kp": int(g[2]), "kw": int(g[3]), "np": float(g[4]), "nw": float(g[5]),
                         "nc": float(g[6]), "wc": float(g[7]), "fight": int(g[8]), "wing": int(g[9]),
                         "eng": int(g[10]) if g[10] is not None else -1, "spread": float(g[11]) if g[11] is not None else -1.0,
                         "el": g[12] if g[12] is not None else "-", "obj": g[13], "note": g[14]})
            continue
        mr = RADIO.match(line)
        if mr:
            radio.append((float(mr.group(1)), mr.group(2), mr.group(3)))
            continue
        mc = CLOSE.match(line)
        if mc:
            close = mc.groups()
            continue
        mk = KIA.match(line)
        if mk:
            kia.append((float(mk.group(1)), mk.group(2), mk.group(3)))
            continue
        me = EV.match(line)
        if me:
            events.append(float(next(x for x in me.groups() if x)))
    allrows = rows
    rows = [r for r in rows if AUDITED.match(r["beat"]) and not NOT_AUDITED.search(r["beat"])]
    name = path.replace("\\", "/").split("/")[-1]
    if len(rows) < 10:
        print("PACE AUDIT %s: no audited beats (%d lines): SKIP" % (name, len(rows)))
        return True
    t0, t1 = rows[0]["t"], rows[-1]["t"]
    ev = sorted(t for t in events if t0 <= t <= t1)
    # contact / event seconds
    marks = []
    prev = None
    for r in rows:
        contact = r["np"] < CONTACT_R or r["nw"] < CONTACT_R or r["nc"] < CIV_R
        if prev is not None and (r["kp"] + r["kw"] > prev["kp"] + prev["kw"] or r["obj"] != prev["obj"] or r["beat"] != prev["beat"]):
            contact = True
        if contact:
            marks.append(r["t"])
        prev = r
    allm = sorted(marks + ev + [t0, t1])
    gap, gap_at = 0.0, t0
    for a, b in zip(allm, allm[1:]):
        if b - a > gap:
            gap, gap_at = b - a, a
    nocontact = 0.0
    cm = sorted(marks + [t0, t1])
    nc_at = t0
    for a, b in zip(cm, cm[1:]):
        if b - a > nocontact:
            nocontact, nc_at = b - a, a
    # reactions
    reacts = []
    quiet_since = t0
    i = 0
    while i < len(rows):
        r = rows[i]
        if r["nw"] >= REACT_R:
            i += 1
            continue
        if r["t"] - quiet_since >= REACT_QUIET:
            kw0 = r["kw"]
            dt = None
            for q in rows[i:]:
                if q["kw"] > kw0:
                    dt = q["t"] - r["t"]
                    break
                if q["t"] - r["t"] > 60.0:
                    break
            # (a contact in the window's last 60 s with no kill yet isn't a miss: the log ends before the 60 s are up.
            # refugee_pace_play 2026-10-22: one 2 s before the window closed failed the run)
            if dt is not None or rows[-1]["t"] - r["t"] > 60.0:
                reacts.append((r["t"], dt))
        # (skip on through this contact)
        while i < len(rows) and rows[i]["nw"] < REACT_R:
            i += 1
        quiet_since = rows[i - 1]["t"]
    covers = []
    i = 0
    while i < len(rows):
        r = rows[i]
        if r["nc"] >= CIV_R or r["wc"] < 0:
            i += 1
            continue
        dt = None
        for q in rows[i:]:
            if 0 <= q["wc"] <= COVER_R:
                dt = q["t"] - r["t"]
                break
            if q["t"] - r["t"] > 90.0:
                break
        covers.append((r["t"], dt))
        while i < len(rows) and rows[i]["nc"] < CIV_R:
            i += 1
    rv = [d for _, d in reacts if d is not None]
    worst = max(rv) if rv else 0.0
    missed = [t for t, d in reacts if d is None]
    cv = [d if d is not None else 90.0 for _, d in covers]
    cov_med = st.median(cv) if cv else 0.0
    beats = []
    for r in rows:
        if not beats or beats[-1][0] != r["beat"]:
            beats.append([r["beat"], r["t"], r["t"]])
        beats[-1][2] = r["t"]
    print("PACE AUDIT %s: %.0f-%.0f s (%s)" % (name, t0, t1, ", ".join("%s %.0f s" % (b, e - s) for b, s, e in beats)))
    print("  dead air (no contact, no event): longest %.0f s at %.0f; no contact at all: longest %.0f s at %.0f" % (gap, gap_at, nocontact, nc_at))
    print("  AI reaction (BETA within %.0f m of the wing -> the wing's next kill): %d times, median %.1f s, worst %.1f s%s" % (
        REACT_R, len(reacts), st.median(rv) if rv else 0.0, worst, ("; no kill within 60 s at %s" % ", ".join("%.0f" % t for t in missed)) if missed else ""))
    print("  civilians' cover (BETA within %.0f m of them -> a wingman within %.0f m): %d times, median %.1f s, %d never (90 s)" % (
        CIV_R, COVER_R, len(covers), cov_med, len([1 for _, d in covers if d is None])))
    ok = gap <= max_gap and worst <= max_react and not missed and cov_med <= MAX_COVER
    if VERBOSE:
        print("  reactions: %s" % ", ".join("%.0f:%s" % (t, "-" if d is None else "%.0f" % d) for t, d in reacts))
        print("  covers: %s" % ", ".join("%.0f:%s" % (t, "-" if d is None else "%.0f" % d) for t, d in covers))
    squad(name, allrows, rows, radio, close, kia)
    print("PACE AUDIT %s %s" % ("PASS" if ok else "FAIL", name))
    return ok


def squad(name, allrows, rows, radio, close, kia):
    """The squad's aggression over the audited beats (see the docstring), and its losses / the ledger over the run."""
    n = len(rows)
    kw = rows[-1]["kw"] - rows[0]["kw"]
    kp = rows[-1]["kp"] - rows[0]["kp"]
    has = rows[0]["eng"] >= 0
    eng_s = len([r for r in rows if r["eng"] > 0]) if has else -1
    threat = [r for r in rows if r["nw"] < REACT_R or r["nc"] < CIV_R]
    idle = len([r for r in threat if r["eng"] == 0]) if has else -1
    spreads = sorted(r["spread"] for r in rows) if has else [0.0]
    p90 = spreads[min(len(spreads) - 1, int(len(spreads) * 0.9))]
    jobs = {}
    icpt = 0
    flanks = 0
    prev = "-"
    for r in rows:
        job = r["el"].split(":")[0]
        jobs[job] = jobs.get(job, 0) + 1
        if job in ("cut", "push") and job != prev.split(":")[0]:
            icpt += 1
        if job == "flank" and prev.split(":")[0] != "flank":
            flanks += 1
        prev = r["el"]
    t0, t1 = rows[0]["t"], rows[-1]["t"]
    # (the radio's clock isn't the mission's: the wing's calls over the whole run, per minute of it)
    wcalls = [x for x in radio if x[2] in WING]
    run_min = max((allrows[-1]["t"] - allrows[0]["t"]) / 60.0, 1.0) if allrows else 1.0
    w0 = allrows[0]["wing"] if allrows else 0
    w1 = allrows[-1]["wing"] if allrows else 0
    saved = (int(close[2]) + int(close[3])) / max(int(close[6]), 1) if close else -1.0
    led = ("saved %.0f%% %s (out %s, road %s, dead %s, left %s of %s, %s)" % (100.0 * saved, "VICTORY" if saved >= MIN_SAVED else "PYRRHIC", close[2], close[3],
           close[4], close[5], close[6], close[1])) if close else "no ledger (the run ended first)"
    print("  squad: AI wing kills %d (player %d) over %.0f s; engaged %s; idle under threat %s; spread median %.0f m, p90 %.0f m" % (
        kw, kp, t1 - t0, ("%d%% of seconds" % round(100.0 * eng_s / n)) if has else "n/a", ("%d of %d s" % (idle, len(threat))) if has else "n/a",
        st.median(spreads), p90))
    print("  squad: second element %s; intercepts %d, flanks %d; wing radio calls %d (%.1f a minute); wing KIA %d%s; the town: %s" % (
        ", ".join("%s %d s" % (k, v) for k, v in sorted(jobs.items(), key=lambda x: -x[1])), icpt, flanks, len(wcalls), len(wcalls) / run_min, len(kia),
        (" (" + ", ".join("%s %s at %.0f" % (c, why, t) for t, c, why in kia) + ")") if kia else "", led))
    if has and any(r["el"] != "-" for r in rows):
        ok = icpt + flanks > 0 and p90 >= SPLIT_P90
        print("SQUAD SPLIT %s %s (intercepts %d, flanks %d, spread p90 %.0f m)" % ("PASS" if ok else "FAIL", name, icpt, flanks, p90))
    TOTALS.append({"name": name, "kw": kw, "kp": kp, "eng": eng_s / n if has else 0.0, "idle": idle / max(len(threat), 1) if has else 0.0,
                   "spread": st.median(spreads), "icpt": icpt, "flanks": flanks, "calls": len(wcalls) / run_min, "lost": len(kia), "saved": saved,
                   "out": int(close[2]) if close else -1, "dead": int(close[4]) if close else -1, "left": int(close[5]) if close else -1,
                   "total": int(close[6]) if close else -1})


def run(log, game_args, timeout):
    """--run=LOG -- game args...: one headless Godot run (--pace-audit added), its log to LOG (QA: tools/qa_sweep.py)."""
    import os
    import subprocess
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    godot = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
    cmd = [godot, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--path", root, "--"] + game_args + ["--pace-audit"]
    with open(log, "w", encoding="utf-8", errors="replace") as f:
        try:
            subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=timeout)
        except subprocess.TimeoutExpired:
            print("PACE AUDIT: the run timed out (%d s)" % timeout)


def main():
    argv = sys.argv[1:]
    if "--" in argv:
        i = argv.index("--")
        argv, game = argv[:i], argv[i + 1:]
    else:
        game = []
    o = dict(x[2:].split("=", 1) for x in argv if x.startswith("--") and "=" in x)
    a = [x for x in argv if not x.startswith("--")]
    if "run" in o:
        run(o["run"], game, int(o.get("timeout", "1500")))
        a = [o["run"]]
    ok = True
    for p in a:
        ok = audit(p, float(o.get("max-gap", MAX_GAP)), float(o.get("max-react", MAX_REACT))) and ok
    if len(TOTALS) > 1:
        T = TOTALS
        k = len(T)
        led = [x for x in T if x["total"] > 0]
        tot = max(sum(x["total"] for x in led), 1)
        print("SQUAD TOTALS over %d runs: AI wing kills %.0f a run (player %.0f); engaged %.0f%%; idle under threat %.0f%%; spread median %.0f m; "
              "intercepts %.1f a run, flanks %.1f; wing calls %.1f a minute; wingmen KIA %d (%.2f a run, %d runs with a loss); civilians out %.0f%%, dead %.0f%%, left %.0f%%; "
              "saved %.0f%% a run, %d of %d VICTORY (%d ledgers)" % (
                  k, sum(x["kw"] for x in T) / k, sum(x["kp"] for x in T) / k, 100.0 * sum(x["eng"] for x in T) / k, 100.0 * sum(x["idle"] for x in T) / k,
                  st.median(x["spread"] for x in T), sum(x["icpt"] for x in T) / k, sum(x["flanks"] for x in T) / k, sum(x["calls"] for x in T) / k, sum(x["lost"] for x in T),
                  sum(x["lost"] for x in T) / k, len([x for x in T if x["lost"] > 0]), 100.0 * sum(x["out"] for x in led) / tot,
                  100.0 * sum(x["dead"] for x in led) / tot, 100.0 * sum(x["left"] for x in led) / tot,
                  100.0 * sum(x["saved"] for x in led) / max(len(led), 1), len([x for x in led if x["saved"] >= MIN_SAVED]), len(led), len(led)))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
