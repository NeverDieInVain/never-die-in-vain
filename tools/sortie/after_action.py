#!/usr/bin/env python3
"""The after-action's test (scripts/after_action.gd, docs/sortie_modules.md "After-action").

Flies LASERJAGD with the test autopilot and kills the test pilot at a chosen stage (--aa-die-at):
early transit (start), the deep push (push), in the nest (kill), after the kill (exit). Each run logs
the snapshot and the real resolution, re-rolls the same snapshot N times (--aa-sweep: the
distribution), plays the sequence to the debrief, goes back to base and checks the records against
the resolution (--aa-test: AA RECORDS PASS / FAIL). Then the story missions with their own endings
(Story Mission 2, FIREFLIES): a death there must not resolve anything (no "AA " lines).

  python tools/sortie/after_action.py [--seeds 101,202,303] [--stages start,push,kill,exit] [--sweep 400] [--jobs 3] [--out DIR]

Prints the table: stage -> % KIA per wing slot, % the flight pressed on, % objective completed by the
wing, % withdrew (some got out, not done), % nobody got out, mean losses; and every run's verdict.
Test saves only (--auto). Never kills Godot by image name: only the processes it started (timeout).
"""
import argparse
import os
import re
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
WHEN = {"start": "start:20", "front": "front:10", "push": "push:25", "find": "find:10", "kill": "kill:20", "exit": "exit:10"}


def run(job):
    name, args, out = job
    log = os.path.join(out, name + ".log")
    cmd = [GODOT, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--path", ROOT, "--"] + args
    t0 = time.time()
    with open(log, "w", encoding="utf-8", errors="replace") as f:
        try:
            subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT, timeout=1100)
        except subprocess.TimeoutExpired:
            f.write("\nAATEST: TIMED OUT\n")
    return name, log, time.time() - t0


def parse(log):
    txt = open(log, encoding="utf-8", errors="replace").read()
    r = {"errors": re.findall(r"SCRIPT ERROR: (.*)", txt)[:3], "timeout": "AATEST: TIMED OUT" in txt}
    m = re.search(r"AA RESOLVE seed (\d+): (.*)", txt)
    r["resolve"] = m.group(2) if m else None
    m = re.search(r"AA SWEEP stage (\w+) n (\d+): (.*?) \| pressed (\d+)% \| objective completed (\d+)% \| withdrew \(some out, not done\) (\d+)% \| nobody out (\d+)% \| mean lost ([0-9.]+) of (\d+)", txt)
    if m:
        r["sweep"] = {"stage": m.group(1), "n": int(m.group(2)), "kia": dict((int(a), int(b)) for a, b in re.findall(r"(\d\d) KIA (\d+)%", m.group(3))),
                      "press": int(m.group(4)), "done": int(m.group(5)), "withdrew": int(m.group(6)), "none": int(m.group(7)),
                      "lost": float(m.group(8)), "wing": int(m.group(9))}
    m = re.search(r"AA RECORDS (PASS|FAIL): (.*)", txt)
    r["records"] = (m.group(1), m.group(2)) if m else None
    r["status"] = (re.findall(r"MISSION STATUS hunt_laser: (.*)", txt) or ["-"])[-1]
    r["radio"] = re.findall(r"AA [0-9.]+ radio (\S+)", txt)
    r["dropped"] = [x for x in re.findall(r"RADIOLOG [0-9.]+ (?:dropped|skipped queued) (\S+)", txt) if "_aa_" in x or x.startswith(("down_0", "lasered_0", "panic_0", "breached_0", "sd_0", "eaten_0"))]
    r["aa_lines"] = len(re.findall(r"^AA ", txt, re.M))
    r["story_debrief"] = bool(re.search(r"STORY [0-9.]+ debrief|MISSION STATUS story_0", txt))
    r["died"] = bool(re.search(r"TEST kia: me|TEST aa:|Four is dead", txt))
    return r


def coop(out, port=7797):
    """Co-op: a host and a client on this machine, both flying LASERJAGD (the same roll), in real time (no --fixed-fps: the host waits for the client in wall-clock seconds). The host dies
    early in the push: the sortie must go on (no after-action) while the client flies; the client dies
    later: then the host resolves it and the client plays the host's resolution."""
    base = ["--mission=hunt_laser", "--auto=story", "--sortie-seed=101", "--tough", "--sortie-ace", "--radiolog", "--quit=420"]
    host = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--host", "--port=%d" % port,
            "--wait=2", "--timeout=90", "--aa-die-at=push:5"] + base
    client = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--join=127.0.0.1", "--port=%d" % port,
              "--aa-die-at=push:45"] + base
    hl, cl = os.path.join(out, "coop_host.log"), os.path.join(out, "coop_client.log")
    with open(hl, "w", encoding="utf-8", errors="replace") as hf, open(cl, "w", encoding="utf-8", errors="replace") as cf:
        h = subprocess.Popen(host, stdin=subprocess.DEVNULL, stdout=hf, stderr=subprocess.STDOUT)
        time.sleep(4)
        c = subprocess.Popen(client, stdin=subprocess.DEVNULL, stdout=cf, stderr=subprocess.STDOUT)
        for p in (h, c):
            try:
                p.wait(timeout=900)
            except subprocess.TimeoutExpired:
                p.kill()  # (our own process only)
    ht = open(hl, encoding="utf-8", errors="replace").read()
    ct = open(cl, encoding="utf-8", errors="replace").read()
    probs = []
    th = re.search(r"TEST aa: the test pilot dies .* at ([0-9.]+) s", ht)
    tc = re.search(r"TEST aa: the test pilot dies .* at ([0-9.]+) s", ct)
    ar = re.search(r"AA RESOLVE seed \d+: (.*)", ht)
    if not th or not tc:
        probs.append("a test pilot never died (host %s, client %s)" % (bool(th), bool(tc)))
    if not ar:
        probs.append("the host never resolved it")
    else:
        t_res = float(re.search(r"AA ([0-9.]+) the after-action begins", ht).group(1))
        if th and t_res < float(th.group(1)) + 20.0:
            probs.append("resolved at %.1f s, the host died at %s: the sortie should have gone on" % (t_res, th.group(1)))
        stages_after = [float(t) for t in re.findall(r"SORTIE ([0-9.]+) stage \w+ beat", ht) if th and float(t) > float(th.group(1))]
        print("  coop: host died at %s, client at %s, host resolved at %.1f; %d beats entered after the host's death" % (
            th.group(1) if th else "-", tc.group(1) if tc else "-", t_res, len(stages_after)))
    cr = re.search(r"AA from the host: (.*)", ct)
    if not cr:
        probs.append("the client never got the host's resolution")
    elif ar and cr.group(1).strip() != ar.group(1).strip():
        probs.append("the client's resolution differs")
    if not re.search(r"AA [0-9.]+ radio st_sj_aa_cp_report", ct):
        probs.append("the client never played the sequence")
    for t, who in ((ht, "host"), (ct, "client")):
        e = re.findall(r"SCRIPT ERROR: (.*)", t)
        if e:
            probs.append("%s script error: %s" % (who, e[0][:100]))
    hs = (re.findall(r"MISSION STATUS hunt_laser: (.*)", ht) or ["-"])[-1]
    cs = (re.findall(r"MISSION STATUS hunt_laser: (.*)", ct) or ["-"])[-1]
    if hs == "-" or hs != cs:
        probs.append("debrief host %s, client %s" % (hs, cs))
    print("  coop       %s\n             host: %s\n             debrief host %s / client %s" % ("PASS" if not probs else "FAIL " + "; ".join(probs), ar.group(1) if ar else "-", hs, cs))
    return not probs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seeds", default="101,202,303")
    ap.add_argument("--stages", default="start,push,kill,exit")
    ap.add_argument("--sweep", type=int, default=400)
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--no-story", action="store_true")
    ap.add_argument("--coop", action="store_true", help="also the co-op run (host + client)")
    ap.add_argument("--coop-only", action="store_true")
    ap.add_argument("--out", default=os.path.join(ROOT, "recordings", "after_action_" + time.strftime("%Y%m%d_%H%M%S")))
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    if a.coop_only:
        ok = coop(a.out)
        print("\nAFTER-ACTION CO-OP TEST %s (logs: %s)" % ("PASS" if ok else "FAIL", a.out))
        return
    jobs = []
    for st in a.stages.split(","):
        for sd in a.seeds.split(","):
            jobs.append(("%s_%s" % (st, sd), ["--mission=hunt_laser", "--auto=story", "--sortie-seed=" + sd, "--tough", "--sortie-ace",
                         "--aa-die-at=" + WHEN.get(st, st + ":10"), "--aa-sweep=%d" % a.sweep, "--aa-test", "--test-rtb-debrief",
                         "--radiolog", "--quit=1500"], a.out))
    if not a.no_story:
        jobs.append(("story_02", ["--mission=story_02", "--auto=story", "--kia=me@90", "--radiolog", "--quit=200"], a.out))
        jobs.append(("story_01", ["--mission=story_01", "--auto=story", "--beat=overrun", "--radiolog", "--quit=600"], a.out))
    res = {}
    with ThreadPoolExecutor(a.jobs) as ex:
        for name, log, secs in ex.map(run, jobs):
            res[name] = parse(log)
            print("ran %s in %.0f s" % (name, secs), flush=True)
    ok = True
    print("\nRUNS")
    for name, _, _ in jobs:
        r = res[name]
        probs = []
        if r["errors"]:
            probs.append("script error: " + r["errors"][0][:100])
        if r["timeout"]:
            probs.append("timed out")
        if name.startswith("story_"):
            if not r["died"]:
                probs.append("the test pilot never died")
            if r["aa_lines"]:
                probs.append("an after-action ran in a story mission")
            if not r["story_debrief"]:
                probs.append("no story debrief")
            print("  %-10s %s  (story: died %s, after-action lines %d, own debrief %s)" % (name, "PASS" if not probs else "FAIL " + "; ".join(probs), r["died"], r["aa_lines"], r["story_debrief"]))
        else:
            if not r["resolve"]:
                probs.append("no resolution")
            if not r["records"] or r["records"][0] != "PASS":
                probs.append("records: %s" % (r["records"][1] if r["records"] else "never checked"))
            if r["dropped"]:
                probs.append("lines dropped: %s" % ",".join(r["dropped"]))
            print("  %-10s %s\n             %s\n             debrief %s; radio %s" % (name, "PASS" if not probs else "FAIL " + "; ".join(probs), r["resolve"], r["status"], " > ".join(r["radio"])))
        ok = ok and not probs
    print("\nDISTRIBUTION (each run's snapshot re-rolled %d times; the stage's runs averaged)" % a.sweep)
    print("| stage | runs | 01 KIA | 02 KIA | 03 KIA | pressed on | objective completed | withdrew | nobody out | mean lost |")
    print("|---|---|---|---|---|---|---|---|---|---|")
    for st in a.stages.split(","):
        sw = [res["%s_%s" % (st, sd)].get("sweep") for sd in a.seeds.split(",")]
        sw = [s for s in sw if s]
        if not sw:
            print("| %s | 0 | - | - | - | - | - | - | - | - |" % st)
            continue
        n = len(sw)
        kia = {}
        for s in sw:
            for k, v in s["kia"].items():
                kia.setdefault(k, []).append(v)
        cell = lambda k: ("%.0f%%" % (sum(kia[k]) / len(kia[k]))) if k in kia else "-"
        avg = lambda key: sum(s[key] for s in sw) / n
        print("| %s | %d | %s | %s | %s | %.0f%% | %.0f%% | %.0f%% | %.0f%% | %.2f of %d |" % (st, n, cell(1), cell(2), cell(3), avg("press"), avg("done"), avg("withdrew"), avg("none"), avg("lost"), sw[0]["wing"]))
    if a.coop:
        print("\nCO-OP")
        ok = coop(a.out) and ok
    print("\nAFTER-ACTION TEST %s (logs: %s)" % ("PASS" if ok else "FAIL", a.out))


if __name__ == "__main__":
    main()
