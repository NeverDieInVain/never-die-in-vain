#!/usr/bin/env python3
"""XINBA'S MOD, BUILT IN: what it costs. The FPS benchmark scenes flown with it off and on, in turn, on a quiet PC.
  python tools/xinba_speed.py [--runs 2] [--scenes a,b] [--windowed] [--cases off,on,su47e,t94p3,f47]
Cases: off (the plain game), on (it on, our F-4J flown), or one of his machines (it on). --windowed draws (his lighting works only there)."""
import argparse, json, os, re, statistics, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf_guard as pg

ap = argparse.ArgumentParser()
ap.add_argument("--runs", type=int, default=2)
ap.add_argument("--secs", type=float, default=45.0)
ap.add_argument("--scenes", default=",".join(pg.SCENES))
ap.add_argument("--cases", default="off,on,su47e,t94p3")
ap.add_argument("--extra", default="", help="more user args for every run, e.g. --extra=--xb-light=off")
ap.add_argument("--windowed", action="store_true")
ap.add_argument("--out", default=os.path.join(pg.ROOT, "recordings", "xinba_speed"))
a = ap.parse_args()
os.makedirs(a.out, exist_ok=True)
KEYS = ["gpu_world_ms", "cpu_mean_ms", "cpu_low1_ms", "cpu_low01_ms", "cpu_worst_ms", "mem_static_peak_mb"]
res = {}
for scene in a.scenes.split(","):
    for i in range(a.runs):
        for case in a.cases.split(","):
            pg.wait_quiet(1800)
            cmd = [pg.GODOT, "--audio-driver", "Dummy", "--render-thread", "safe"] + (["--position", "1900,600"] if a.windowed else ["--headless", "--fixed-fps", "60"])
            end = "--bench-duration=%g" % a.secs if scene in pg.ROUTED else "--bench-end=%g" % a.secs
            cmd += ["--path", pg.ROOT, "res://tools/xinba_sortie.tscn", "--", "--xinba=" + ("off" if case == "off" else "on"), "--xb-bench=1", "--xb-tsf=" + (case if case not in ("off", "on") else "f4"),
                    "--debug-scene=" + scene, "--bench-test", "--bench-warm=5", end, "--quit=%d" % (a.secs + 120), "--quality=sharp"] + (["--vsync=off"] if a.windowed else []) + a.extra.split()
            log = os.path.join(a.out, "%s_%s_%s%d.log" % (scene, case, "win" if a.windowed else "", i + 1))
            with open(log, "w", encoding="utf-8", errors="replace") as f:
                try:
                    subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=a.secs * 4 + 600, cwd=pg.ROOT)
                except subprocess.TimeoutExpired:
                    pass
            txt = open(log, encoding="utf-8", errors="replace").read()
            m = re.search(r"^BENCHJSON (\{.*\})$", txt, re.M)
            if not m:
                print("XBSPEED %s %s run %d: no result (%s)" % (scene, case, i + 1, log), flush=True)
                continue
            d = json.loads(m.group(1))
            res.setdefault((scene, case), []).append(d)
            print("XBSPEED %s %-6s run %d: %s  script errors %d" % (scene, case, i + 1, "  ".join("%s %.2f" % (k, d[k]) for k in d if k in KEYS or "fps" in k), txt.count("SCRIPT ERROR")), flush=True)
print("XBSPEED medians")
for (scene, case), runs in res.items():
    ks = [k for k in runs[0] if isinstance(runs[0][k], (int, float)) and (k in KEYS or "fps" in k)]
    print("XBSPEED = %-20s %-6s %s" % (scene, case, "  ".join("%s %.2f" % (k, statistics.median(r[k] for r in runs)) for k in ks)), flush=True)
