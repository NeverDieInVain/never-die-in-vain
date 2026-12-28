#!/usr/bin/env python3
"""PERF GUARD: the FPS benchmark scenes (scripts/fps_bench.gd) against a committed baseline (data/perf_baseline.json).

  python tools/perf_guard.py [--runs 3] [--scenes bench_flythrough,stress_full_battle,bench_lj_hold] [--secs 45]
                             [--windowed] [--rebaseline] [--wait 300] [--out DIR] [--quality sharp]

Each scene is run --runs times on its fixed seed (headless by default: --fixed-fps 60, one physics tick a frame, so
every run simulates the same seconds; the measure is the CPU frame time, the process pass + the physics ticks,
which vsync, the window and the GPU don't touch) and the MEDIAN of the runs is compared with the baseline:

  cpu_mean_ms      mean CPU frame                     fails over baseline x 1.15 (+0.3 ms)
  cpu_low1_ms      the worst 1% of CPU frames' mean   fails over x 1.25 (+1 ms)
  cpu_low01_ms     the worst 0.1%                     fails over x 1.25 (+8 ms)
  cpu_worst_ms     the worst CPU frame after GO       fails over x 1.25 (+8 ms)  (after the warm-up lock: GO onward)
  cpu_over25/33    CPU frames over 25 / 33 ms         fails over baseline + max(2, 50%)
  load_ms          the mission's build (LOAD line)    fails over x 1.20 (+500 ms)
  mem_static_peak_mb  static memory's peak            fails over x 1.10 (+30 MB)

--windowed: a muted window instead (--audio-driver Dummy, --vsync=off: uncapped), when the GPU matters; it also
compares the frame-time lows (low1_fps / low01_fps, lower is worse) and frame_worst_ms. Its own baseline key.
The baseline is per machine (the CPU's name is in it): on another machine the comparison is skipped (PASS, with a
note) until it's rebaselined there.

Noise: before each run it looks for other Godot / ffmpeg processes (another helper's captures, a game left open):
it waits up to --wait s for them to finish, then runs anyway and marks the result NOISY. A failure on a noisy run is
retried once (another run of each failing scene, judged on the median of all its runs); still failing it's a NOISY
FAIL (exit code 2, not 1).

--rebaseline: run, then write the medians as the new baseline (deliberately: commit the file with the reason). With
--scenes, only those scenes' entries are replaced (the mode's other scenes keep theirs).

--render-thread safe|separate (2026-10-23): the thread model every run uses, passed to Godot (so the player's own
RENDER THREAD choice, override.cfg, never changes a guard run); safe by default (the baseline's), separate
compared with its own baseline key (<mode>_separate).

bench_lj_hold (2026-10-22): the LASERJAGD hold wave the Developer dropped to 43 fps in (report #3): a story moment
(the real sortie, its roll and seed) flown on a fixed route, so it runs its own 60 s (--bench-duration, as the
fly-through: a route, not free play).

Prints PERF GUARD <scene> <metric> lines, then PERF GUARD PASS / FAIL / NOISY FAIL. Exit 0 pass, 1 fail, 2 noisy.
Never kills Godot by image name: only the processes it started (subprocess timeouts kill their own child).
Tests never write real saves (every run is --bench-test: the results file goes to the run's own test folder).
"""
import argparse
import json
import os
import platform
import re
import statistics
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
BASELINE = os.path.join(ROOT, "data", "perf_baseline.json")
SCENES = ["bench_flythrough", "stress_full_battle", "bench_lj_hold"]
ROUTED = {"bench_flythrough", "bench_lj_hold"}  # (an auto route: its own duration ends it, not --bench-end)

# metric -> (direction: +1 higher is worse, -1 lower is worse; ratio; absolute slack)
RULES = {
    "cpu_mean_ms": (1, 1.15, 0.3),
    "cpu_low1_ms": (1, 1.25, 1.0),
    "cpu_low01_ms": (1, 1.25, 8.0),  # (45 s at 60 frames: the 0.1% is the worst 2-3 frames; one hiccup of the PC moves it)
    "cpu_worst_ms": (1, 1.25, 8.0),
    "load_ms": (1, 1.20, 500.0),
    "mem_static_peak_mb": (1, 1.10, 30.0),
}
COUNT_RULES = ["cpu_over25", "cpu_over33"]
WINDOW_RULES = {
    "low1_fps": (-1, 1.0 / 1.25, 2.0),
    "low01_fps": (-1, 1.0 / 1.25, 3.0),
    "frame_worst_ms": (1, 1.25, 5.0),
}


def others():
    """Other Godot / ffmpeg processes and built games (NDIV.exe) running now (name, pid)."""
    out = []
    try:
        if platform.system() == "Windows":
            txt = subprocess.run(["tasklist", "/fo", "csv", "/nh"], capture_output=True, text=True, timeout=30).stdout
            for line in txt.splitlines():
                f = [x.strip('"') for x in line.split('","')]
                if len(f) > 1 and re.search(r"(?i)godot|ffmpeg|^ndiv", f[0]):
                    out.append((f[0], f[1]))
        else:
            txt = subprocess.run(["ps", "-eo", "pid,comm"], capture_output=True, text=True, timeout=30).stdout
            for line in txt.splitlines()[1:]:
                pid, _, name = line.strip().partition(" ")
                if re.search(r"(?i)godot|ffmpeg|^ndiv", name):
                    out.append((name, pid))
    except Exception as e:  # (no process list: assume quiet, say so)
        print("PERF GUARD can't list processes: %s" % e)
    return out


def wait_quiet(wait_s):
    t0 = time.time()
    busy = others()
    while busy and time.time() - t0 < wait_s:
        print("PERF GUARD waiting: %d other Godot/ffmpeg process(es) running (%s)" % (len(busy), ", ".join("%s %s" % b for b in busy[:4])), flush=True)
        time.sleep(15)
        busy = others()
    return busy


def run_once(scene, secs, windowed, out_dir, i, quality="sharp", render_thread="safe"):
    args = [GODOT, "--audio-driver", "Dummy", "--render-thread", render_thread]
    if windowed:
        args += ["--position", "1900,600"]
    else:
        args += ["--headless", "--fixed-fps", "60"]
    end = "--bench-duration=%g" % secs if scene in ROUTED else "--bench-end=%g" % secs
    args += ["--path", ROOT, "--", "--debug-scene=" + scene, "--bench-test", "--bench-warm=5", end, "--quit=%d" % (secs + 120), "--quality=" + quality]
    if windowed:
        args += ["--vsync=off"]
    log = os.path.join(out_dir, "%s_%d.log" % (scene, i))
    t0 = time.time()
    with open(log, "w", encoding="utf-8", errors="replace") as f:
        try:
            subprocess.run(args, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=secs * 4 + 600, cwd=ROOT)
        except subprocess.TimeoutExpired:
            print("PERF GUARD %s run %d timed out" % (scene, i))
            return None
    txt = open(log, encoding="utf-8", errors="replace").read()
    m = re.search(r"^BENCHJSON (\{.*\})$", txt, re.M)
    if not m or "BENCH FLOW PASS" not in txt:
        print("PERF GUARD %s run %d: no BENCHJSON / FLOW PASS (log %s)" % (scene, i, log))
        return None
    d = json.loads(m.group(1))
    lm = re.search(r"^LOAD .*?: build (\d+) ms", txt, re.M)
    d["load_ms"] = float(lm.group(1)) if lm else 0.0
    print("PERF GUARD %s run %d: CPU mean %.2f ms, 1%% %.2f, 0.1%% %.2f, worst %.1f, over 25/33 %d/%d, load %.0f ms, static peak %.0f MB (%.0f s)" % (
        scene, i, d["cpu_mean_ms"], d["cpu_low1_ms"], d["cpu_low01_ms"], d["cpu_worst_ms"], d["cpu_over25"], d["cpu_over33"], d["load_ms"],
        d["mem_static_peak_mb"], time.time() - t0), flush=True)
    return d


def median_of(runs):
    keys = [k for k in runs[0] if isinstance(runs[0][k], (int, float))]
    return {k: statistics.median([r[k] for r in runs]) for k in keys}


def cpu_name():
    if platform.system() == "Windows":
        try:
            import winreg
            k = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0")
            return winreg.QueryValueEx(k, "ProcessorNameString")[0].strip()
        except Exception:
            pass
    return platform.processor() or platform.machine()


def compare(scene, got, base, windowed):
    fails = []
    rules = dict(RULES)
    if windowed:
        rules.update(WINDOW_RULES)
    for k, (sign, ratio, slack) in rules.items():
        if k not in base or k not in got:
            continue
        b, g = float(base[k]), float(got[k])
        if sign > 0:
            limit = b * ratio + slack
            bad = g > limit
        else:
            limit = b * ratio - slack
            bad = g < limit
        print("PERF GUARD %s %-20s %10.2f  baseline %10.2f  limit %10.2f  %s" % (scene, k, g, b, limit, "FAIL" if bad else "ok"))
        if bad:
            fails.append(k)
    for k in COUNT_RULES:
        if k not in base or k not in got:
            continue
        b, g = float(base[k]), float(got[k])
        limit = b + max(2.0, b * 0.5)
        bad = g > limit
        print("PERF GUARD %s %-20s %10.0f  baseline %10.0f  limit %10.0f  %s" % (scene, k, g, b, limit, "FAIL" if bad else "ok"))
        if bad:
            fails.append(k)
    return fails


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=3)
    ap.add_argument("--scenes", default=",".join(SCENES))
    ap.add_argument("--secs", type=float, default=45.0, help="s of benchmark after GO (mission time)")
    ap.add_argument("--windowed", action="store_true")
    ap.add_argument("--rebaseline", action="store_true")
    ap.add_argument("--wait", type=float, default=300.0, help="s to wait for other Godot/ffmpeg processes to finish")
    ap.add_argument("--out", default="")
    ap.add_argument("--quality", default="sharp", help="the graphics preset every run uses (--quality=: never the settings file's)")
    ap.add_argument("--render-thread", default="safe", choices=["safe", "separate"],
                    help="the render thread model (--render-thread: never the RENDER THREAD override.cfg); separate has its own baseline key")
    a = ap.parse_args()
    out = os.path.abspath(a.out or os.path.join(ROOT, "recordings", "perf_" + time.strftime("%Y%m%d_%H%M%S")))
    os.makedirs(out, exist_ok=True)
    mode = ("windowed" if a.windowed else "headless") + ("" if a.quality == "sharp" else "_" + a.quality) + ("" if a.render_thread == "safe" else "_" + a.render_thread)
    base_all = json.load(open(BASELINE, encoding="utf-8")) if os.path.exists(BASELINE) else {}
    me = cpu_name()
    noisy = False
    medians = {}
    all_runs = {}
    for scene in a.scenes.split(","):
        runs = []
        for i in range(a.runs):
            busy = wait_quiet(a.wait)
            if busy:
                noisy = True
                print("PERF GUARD NOISY: running alongside %s" % ", ".join("%s %s" % b for b in busy[:4]))
            d = run_once(scene, a.secs, a.windowed, out, i + 1, a.quality, a.render_thread)
            if d is not None:
                runs.append(d)
        if not runs:
            print("PERF GUARD FAIL: %s produced no results" % scene)
            sys.exit(1)
        medians[scene] = median_of(runs)
        all_runs[scene] = runs
    if a.rebaseline:
        old = base_all.get(mode, {})
        keep = dict(old.get("scenes", {})) if old.get("machine") == me else {}  # (other scenes' entries kept: --scenes rebaselines just those)
        keep.update({s: {k: round(v, 3) for k, v in medians[s].items()} for s in medians})
        base_all[mode] = {"machine": me, "date": time.strftime("%Y-%m-%d %H:%M"), "secs": a.secs, "runs": a.runs, "noisy": noisy,
                          "scenes": keep}
        base_all["_about"] = "tools/perf_guard.py's baseline: the medians of the FPS benchmark scenes per mode (headless: CPU frame times; windowed: also the lows). Rebaseline deliberately: python tools/perf_guard.py --rebaseline [--windowed]."
        json.dump(base_all, open(BASELINE, "w", encoding="utf-8", newline="\n"), indent=1, sort_keys=True)
        print("PERF GUARD REBASELINED %s (%s) -> %s%s" % (mode, me, BASELINE, " (NOISY: other processes ran)" if noisy else ""))
        print("PERF GUARD PASS (rebaseline)")
        return
    base = base_all.get(mode)
    if not base:
        print("PERF GUARD PASS (no %s baseline yet: python tools/perf_guard.py --rebaseline%s)" % (mode, " --windowed" if a.windowed else ""))
        return
    if base.get("machine") != me:
        print("PERF GUARD PASS (baseline from another machine, '%s' here '%s': comparison skipped; rebaseline here)" % (base.get("machine"), me))
        return
    def check():
        out = []
        for scene, got in medians.items():
            b = base["scenes"].get(scene)
            if not b:
                print("PERF GUARD %s: not in the baseline (skipped)" % scene)
                continue
            out += ["%s.%s" % (scene, k) for k in compare(scene, got, b, a.windowed)]
        return out
    fails = check()
    if fails and noisy:
        # Retry: a failure on a busy PC gets another run of each failing scene (after waiting --wait again), the
        # median over every run then judged again.
        print("PERF GUARD retrying (noisy): %s" % ", ".join(fails))
        noisy = False
        for scene in sorted({f.split(".")[0] for f in fails}):
            if wait_quiet(a.wait):
                noisy = True
            d = run_once(scene, a.secs, a.windowed, out, len(all_runs[scene]) + 1, a.quality, a.render_thread)
            if d is not None:
                all_runs[scene].append(d)
                medians[scene] = median_of(all_runs[scene])
        fails = check()
    if fails:
        print("PERF GUARD %s: %s" % ("NOISY FAIL" if noisy else "FAIL", ", ".join(fails)))
        sys.exit(2 if noisy else 1)
    print("PERF GUARD PASS%s" % (" (NOISY: other processes ran)" if noisy else ""))


if __name__ == "__main__":
    main()
