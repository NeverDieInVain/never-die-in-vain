#!/usr/bin/env python3
"""THE OVERNIGHT RUNNER (the Developer 2026-11-21, overnight mode: "missions x seeds x skills, sequential, headless").

Flies each job with the story autopilot (--auto=story) under a skill persona (main_debug.gd's PERSONAS: --persona=rookie|
decent|expert), one Godot at a time, headless, muted, --fixed-fps 60 (it runs as fast as the CPU allows), a hard timeout.
Each sortie's log is boiled down into one JSON beside it (recordings/overnight/<date>/<mission>_<seed>_<persona>.json) and
a table of them all (summary.md). It reuses what the game already prints: the beats, PLAYER DIED, the wing's KIA lines,
the director's awake counts, the audits (PASS / FAIL), WINGDUMB, CRASH lines, SCRIPT ERRORs.

  python tools/overnight/run.py [--missions hive_landing_horde,seawall] [--seeds 101,202] [--personas rookie,decent,expert]
                                [--quit 900] [--out DIR] [--only-parse DIR]

Never kills Godot by image name: only the process it started (the subprocess timeout). Test saves only (any user argument).
Headless frame times aren't the game's: FPS isn't measured here (the perf agent's runs are for that).
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))


def run_job(mission, seed, persona, quit_t, out):
    name = "%s_%s_%s" % (mission, seed, persona)
    log = os.path.join(out, name + ".log")
    args = ["--mission=%s" % mission, "--auto=story", "--sortie-seed=%s" % seed, "--quit=%d" % quit_t]
    if persona != "auto":
        args.append("--persona=%s" % persona)
    cmd = [GODOT, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--path", ROOT, "--"] + args
    t0 = time.time()
    timed_out = False
    with open(log, "w", encoding="utf-8", errors="replace") as f:
        try:
            subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT, timeout=quit_t * 3 + 240)
        except subprocess.TimeoutExpired:
            timed_out = True
            f.write("\nOVERNIGHT: TIMED OUT\n")
    wall = time.time() - t0
    s = parse(log)
    s.update({"mission": mission, "seed": seed, "persona": persona, "wall_s": round(wall, 1), "timed_out": timed_out, "args": args})
    with open(os.path.join(out, name + ".json"), "w", encoding="utf-8") as f:
        json.dump(s, f, indent=1)
    return s


def parse(log):
    txt = open(log, encoding="utf-8", errors="replace").read()
    s = {}
    beats = [(float(t), b) for t, b in re.findall(r"^STORY ([0-9.]+) beat (\S+)", txt, re.M)]
    s["beats"] = beats
    s["last_beat"] = beats[-1][1] if beats else None
    s["duration_s"] = max([b[0] for b in beats] + [float(x) for x in re.findall(r"^DIRECTOR ([0-9.]+) ", txt, re.M)] or [0.0])
    m = re.search(r"^PLAYER DIED ([0-9.]+): (.*?) \(beat (\S+)\) at \(([-0-9]+), ([-0-9]+)\) ([-0-9.]+) m agl, ([0-9.]+) m/s", txt, re.M)
    s["death"] = {"t": float(m.group(1)), "cause": m.group(2), "beat": m.group(3), "at": [int(m.group(4)), int(m.group(5))],
                  "agl": float(m.group(6)), "speed_kmh": round(float(m.group(7)) * 3.6)} if m else None
    s["result"] = "KIA" if s["death"] else ("debrief" if re.search(r"STORY [0-9.]+ debrief", txt) else "quit (time limit)")
    kills = re.findall(r"kills by slot ([^;]*);", txt)
    ks = {}
    if kills:
        for a, b in re.findall(r"(\d+):(\d+)", kills[-1]):
            ks[a] = int(b)
    s["kills_by_slot_at_last_beat"] = ks
    s["wing_kia"] = re.findall(r"^OTHERWING [0-9.]+ (.*? KIA: [A-Z :-]+)", txt, re.M) + re.findall(r"DEATH\s+wing (\d+): KIA\s+\(([^)]*)\)", txt)
    s["flight_kia"] = re.findall(r"^STORY [0-9.]+ (\S+ is (?:dead|KIA)[^\n]*)", txt, re.M)[:12]
    aw = [int(a) for a in re.findall(r"\| awake (\d+), near", txt)]
    s["awake"] = {"max": max(aw), "mean": round(sum(aw) / len(aw)), "samples": len(aw)} if aw else None
    s["waves_held"] = len(re.findall(r"wave held", txt))
    s["script_errors"] = sorted(set(re.findall(r"SCRIPT ERROR: (.*)", txt)))[:20]
    s["audits"] = {}
    for name, verdict, rest in re.findall(r"^([A-Z][A-Z ]+? AUDIT) (PASS|FAIL)[: ]?(.*)$", txt, re.M):
        s["audits"][name] = {"pass": verdict == "PASS", "detail": rest[:300]}
    m = re.search(r"^WINGDUMB SUMMARY (.*)$", txt, re.M)
    s["wingdumb"] = m.group(1)[:400] if m else None
    s["crashes"] = len(re.findall(r"^CRASH slot 4:", txt, re.M))
    s["breaches"] = re.findall(r"SEAWALL: (?:segment \d+ BREACHED|the breach forced)[^\n]*", txt)[:12]
    s["resupply"] = (re.findall(r"^RESUPPLY SUMMARY: (.*)$", txt, re.M) or [None])[-1]
    s["otherwing"] = (re.findall(r"^OTHERWING SUMMARY (.*)$", txt, re.M) or [None])[-1]
    ev = re.findall(r"^EVAC ([0-9]+) clock [-0-9.]+: out (\d+), road (\d+), waiting (\d+), in town (\d+), dead (\d+), left (\d+) of (\d+)", txt, re.M)
    s["evac"] = {"t": int(ev[-1][0]), "out": int(ev[-1][1]), "dead": int(ev[-1][5]), "of": int(ev[-1][7])} if ev else None
    s["timed_out_line"] = "OVERNIGHT: TIMED OUT" in txt
    return s


def table(rows):
    out = ["| mission | seed | persona | result | at | cause | last beat | awake max/mean | audits failed | script errors |",
           "|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        d = r.get("death") or {}
        fails = [k for k, v in (r.get("audits") or {}).items() if not v["pass"]]
        aw = r.get("awake") or {}
        out.append("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %d |" % (
            r["mission"], r["seed"], r["persona"], r["result"], ("%.0f s" % d["t"]) if d else "%.0f s" % r.get("duration_s", 0),
            d.get("cause", "-"), r.get("last_beat"), ("%s/%s" % (aw.get("max"), aw.get("mean"))) if aw else "-",
            ", ".join(fails) or "-", len(r.get("script_errors", []))))
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--missions", default="hive_landing_horde")
    ap.add_argument("--seeds", default="101,202")
    ap.add_argument("--personas", default="rookie,decent,expert")
    ap.add_argument("--quit", type=int, default=900)
    ap.add_argument("--out", default="")
    ap.add_argument("--only-parse", default="")
    a = ap.parse_args()
    if a.only_parse:
        rows = []
        for fn in sorted(os.listdir(a.only_parse)):
            if fn.endswith(".log"):
                parts = fn[:-4].rsplit("_", 2)
                r = parse(os.path.join(a.only_parse, fn))
                r.update({"mission": parts[0], "seed": parts[1], "persona": parts[2]})
                rows.append(r)
        print(table(rows))
        return
    out = a.out or os.path.join(ROOT, "recordings", "overnight", datetime.date.today().isoformat())
    os.makedirs(out, exist_ok=True)
    rows = []
    for mission in a.missions.split(","):
        for seed in a.seeds.split(","):
            for persona in a.personas.split(","):
                print("OVERNIGHT %s run %s seed %s persona %s ..." % (time.strftime("%H:%M:%S"), mission, seed, persona), flush=True)
                r = run_job(mission, seed, persona, a.quit, out)
                rows.append(r)
                d = r.get("death") or {}
                print("OVERNIGHT   -> %s%s, last beat %s, %d script errors, %.0f s wall" % (r["result"], (" at %.0f s by %s" % (d["t"], d["cause"])) if d else "",
                                                                                         r["last_beat"], len(r["script_errors"]), r["wall_s"]), flush=True)
                with open(os.path.join(out, "summary.md"), "w", encoding="utf-8") as f:
                    f.write(table(rows) + "\n")
    print(table(rows))


if __name__ == "__main__":
    main()
