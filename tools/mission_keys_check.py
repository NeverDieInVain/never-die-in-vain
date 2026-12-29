"""THE MISSION KEYS (an event's "when": {"key": n}, scripts/story_events.gd): a host and a guest fly tools/mission_keys_op.json, and only
the guest presses the keys, as real key events. Every event has to fire the same on both, and none it shouldn't:

    python tools/mission_keys_check.py [--port 7844]

MISSIONKEYS PASS, or FAIL with why. Headless, muted. Stops only the two copies it started.
"""
import argparse, os, re, subprocess, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = re.search(r'^G="(.*)"', open(os.path.join(ROOT, "tools", "godot_path.sh"), encoding="utf8").read(), re.M).group(1)
G = re.sub(r"^/([a-z])/", lambda m: m.group(1).upper() + ":/", G)
ap = argparse.ArgumentParser()
ap.add_argument("--port", type=int, default=7844)
a = ap.parse_args()
out = tempfile.mkdtemp(prefix="mission_keys_")
both = ["--port=%d" % a.port, "--op-file=tools/mission_keys_op.json", "--invuln", "--storylog"]


def run(name, args):
    f = open(os.path.join(out, name + ".log"), "wb")
    return subprocess.Popen([G, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--"] + args + both, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT)


ps = [run("host", ["--host", "--wait=2", "--timeout=300", "--auto=full", "--solo", "--quit=85"]),
      run("guest", ["--join=127.0.0.1", "--realkeys=Kp 1~7@5-70,Kp 2~9@5-70", "--quit=65"])]
bad = []
for p in reversed(ps):  # (the guest leaves first: left behind by its host it would go to its menu and fly on alone)
    try:
        p.wait(270)
    except subprocess.TimeoutExpired:
        subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)
        bad.append("a copy didn't finish")
fires = {}
for n in ["host", "guest"]:
    t = open(os.path.join(out, n + ".log"), encoding="utf8", errors="replace").read()
    fires[n] = {}
    for at, e in re.findall(r"^EVENTS ([\d.]+) (\w+) fires", t, re.M):
        fires[n].setdefault(e, []).append(float(at))
    if "SCRIPT ERROR" in t:
        bad.append("a script error on the " + n)
    f = fires[n]
    if {e: len(x) for e, x in f.items()} != {"orders": 1, "call": 2, "chained": 1, "late": 1}:
        bad.append("%s fired %s" % (n, f))
    elif not (f["chained"][0] - f["call"][0] > 2 and f["call"][1] - f["call"][0] >= 19 and f["late"][0] - f["orders"][0] >= 39):
        bad.append("%s fired too soon: %s" % (n, f))  # (one press set off two in a chain, or one came before its time)
print("MISSIONKEYS " + ("PASS" if not bad else "FAIL: " + "; ".join(bad)), "(logs: %s)" % out)
raise SystemExit(1 if bad else 0)
