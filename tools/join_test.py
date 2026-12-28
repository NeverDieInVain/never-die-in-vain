"""JOIN IN PROGRESS, tested on this PC: a host flies an operation, a second copy joins it later, and what the two have is set side by side.

    python tools/join_test.py [--op tools/mission_kit/op_examples/kitayama-hold-the-post.json] [--at 60] [--for 45] [--port 7801]
                              [--host "extra args"] [--guest "extra args"] [--again] [--no-switch] [--quit-loading 20] [--out folder]
                              [--three joiner|first] [--first "extra args"] [--press]

--at: the host's mission clock when the second copy starts (--when "text": once the host's log says that); --for: how long it stays after it's in; --again: when it has left, it joins once more.
--three: a third copy, a guest in from the start; after --for, the joiner (or that first guest) leaves and the two others fly on for --after.
--press: the joiner presses JOIN on the server list's row instead of dialling the address.
Headless, muted, test saves only. Stops only the copies it started. Exit code 0: it got in and nothing differs.
The rows compared are the JOINSTATE lines (scripts/join_run.gd, --joinlog).
"""
import argparse, json, os, re, shlex, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = re.search(r'^G="(.*)"', open(os.path.join(ROOT, "tools", "godot_path.sh"), encoding="utf8").read(), re.M).group(1)
G = re.sub(r"^/([a-z])/", lambda m: m.group(1).upper() + ":/", G)

ap = argparse.ArgumentParser()
ap.add_argument("--op", default="tools/mission_kit/op_examples/kitayama-hold-the-post.json")
ap.add_argument("--at", type=float, default=60)
ap.add_argument("--when", default="", help="the second copy starts when the host's log says this, not at --at")
ap.add_argument("--for", dest="stay", type=float, default=45)
ap.add_argument("--port", type=int, default=7801)
ap.add_argument("--host", default="")
ap.add_argument("--guest", default="")
ap.add_argument("--auto", default="full")
ap.add_argument("--again", action="store_true")
ap.add_argument("--no-switch", action="store_true", help="the host's switch off")
ap.add_argument("--quit-loading", type=float, default=0, help="the first guest is stopped this many seconds into its load")
ap.add_argument("--three", choices=["joiner", "first"], help="who leaves")
ap.add_argument("--first", default="", help="the first guest's extra args")
ap.add_argument("--after", type=float, default=20)
ap.add_argument("--press", action="store_true")
ap.add_argument("--limit", type=float, default=1500, help="seconds of real time, all in")
ap.add_argument("--out", default=os.path.join(ROOT, "recordings", "join_" + time.strftime("%H%M%S")))
a = ap.parse_args()
a.out = os.path.abspath(a.out)
os.makedirs(a.out, exist_ok=True)


def run(name, args):
    f = open(os.path.join(a.out, name + ".log"), "wb")
    return subprocess.Popen([G, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--"] + args, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT)


def text(name):
    p = os.path.join(a.out, name + ".log")
    return open(p, encoding="utf8", errors="replace").read() if os.path.exists(p) else ""


def stop(p):
    if p is not None and p.poll() is None:
        subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)


def states(name):
    out = {}
    for l in text(name).splitlines():
        if l.startswith("JOINSTATE "):
            try:
                d = json.loads(l[10:])
                out[int(d["t"])] = d
            except ValueError:
                pass
    return out


def clock():
    return max([int(x) for x in re.findall(r"^STORY (\d+)\.\d ", text("host"), re.M)] + list(states("host")), default=0)


def wait(why, test, t_end, *procs):
    while time.time() < t_end:
        if test():
            return True
        if any(p.poll() is not None for p in procs):
            print("a copy ended while waiting for " + why)
            return False
        time.sleep(1)
    print("out of time waiting for " + why)
    return False


end = time.time() + a.limit
ok = False
guest = None
first = None
names = []
common = ["--port=%d" % a.port, "--joinlog", "--auto=" + a.auto, "--quit=100000", "--invuln"]
host = run("host", ["--host", "--port=%d" % a.port, "--wait=%d" % (2 if a.three else 1), "--timeout=300", "--auto=" + a.auto, "--shots=" + os.path.join(a.out, "s"), "--quit=100000", "--op-file=" + a.op, "--joinlog", "--invuln"] + ([] if a.no_switch else ["--join-running"]) + shlex.split(a.host))
try:
    if a.three:
        names.append("first")
        time.sleep(6)
        first = run("first", ["--join=127.0.0.1", "--op-file=" + a.op, "--shots=" + os.path.join(a.out, "f")] + common + shlex.split(a.first))
    if wait("the host's clock", lambda: a.when in text("host") if a.when else clock() >= a.at, end, host):
        for n in range(2 if a.again or a.quit_loading else 1):
            name = "guest%d" % (n + 1)
            names.append(name)
            guest = run(name, (["--net-test=row:127.0.0.1:%d" % a.port, "--settings-file=jointest"] if a.press else ["--join=127.0.0.1", "--join-run"]) + ["--shots=" + os.path.join(a.out, "g")] + common + shlex.split(a.guest))
            if n == 0 and a.quit_loading:
                wait("the guest to load", lambda: "JOINRUN joining" in text(name) or "rejected by the host" in text(name), end, host, guest)
                time.sleep(a.quit_loading)
                stop(guest)
                print("the first guest was stopped while it loaded")
                wait("the host to give up on it", lambda: "didn't make it" in text("host"), end, host)
                continue
            if not wait("the guest to be in", lambda: "I'm in:" in text(name) or "rejected by the host" in text(name), end, host, guest):
                break
            if "I'm in:" not in text(name):
                break
            t_in = time.time()
            t0 = max(states("host"))
            ok = wait("the time together", lambda: max(states("host")) >= t0 + a.stay, end, host, guest)
            if a.three:
                stop(guest if a.three == "joiner" else first)
                print("%s left at %d" % ("the joiner" if a.three == "joiner" else "the first guest", clock()))
                t1 = clock()
                ok = wait("the time after", lambda: max(states("host")) >= t1 + a.after, end, host, first if a.three == "joiner" else guest) and ok
            stop(guest)
            if n == 0 and a.again:
                time.sleep(max(8, t_in + 125 - time.time()))  # (JoinRun: 120 s between two joins from one address)
finally:
    stop(guest)
    stop(first)
    stop(host)

for n in ["host"] + names:
    print("--- " + n)
    seen = {}
    for l in text(n).splitlines():
        if re.search(r"JOINRUN|JOINREFUSAL|TEST row|TEST join|SCRIPT ERROR|^ERROR|rejected|^\s+at: .*\.gd", l):
            seen[l] = seen.get(l, 0) + 1
    for l, k in list(seen.items())[:45]:
        print("  " + l[:220] + (" x%d" % k if k > 1 else ""))

h = states("host")
for n in names:
    g = states(n)
    both = [t for t in sorted(g) if t in h and (n != "first" or t >= a.at)]
    print("--- %s against the host: %d rows" % (n, len(both)))
    for t in both:
        x, y = h[t], g[t]
        diff = []
        dead = sum(abs(p - q) for p, q in zip(x["blobs"], y["blobs"]))
        diff.append("BETA %d/%d (apart %d in %d formations)" % (sum(x["blobs"]), sum(y["blobs"]), dead, sum(p != q for p, q in zip(x["blobs"], y["blobs"]))))
        dx, dy = set(x["down"]), set(y["down"])
        diff.append("props %d/%d (host only %d, guest only %d)" % (len(dx), len(dy), len(dx - dy), len(dy - dx)))
        for k in ["beat", "mark", "fired", "pods", "squads", "guns", "allies", "heavy", "forts", "kills"]:
            if x[k] != y[k] and isinstance(x[k], list) and len(x[k]) == len(y[k]):
                diff.append("%s %d of %d differ, first %s" % (k, sum(p != q for p, q in zip(x[k], y[k])), len(x[k]), next("#%d %s / %s" % (i, p, q) for i, (p, q) in enumerate(zip(x[k], y[k])) if p != q)))
            elif x[k] != y[k]:
                diff.append("%s %s / %s" % (k, str(x[k])[:90], str(y[k])[:90]))
        if abs(x["beat_t"] - y["beat_t"]) > 1.0:
            diff.append("beat_t %s / %s" % (x["beat_t"], y["beat_t"]))
        diff.append("wing %s / %s" % (x["wing"], y["wing"]))
        if sorted(x["group"]) != sorted(y["group"]):
            diff.append("group %s / %s" % (x["group"], y["group"]))
        for k in ["trucks", "legs"]:
            if x[k] and [len(i) for i in x[k]] == [len(i) for i in y[k]]:
                if k == "legs":
                    x[k], y[k] = sorted(x[k]), sorted(y[k])
                    if [i[:3] for i in x[k]] != [i[:3] for i in y[k]]:
                        diff.append("Fort-class legs %s / %s" % (x[k], y[k]))
                    far = [((p[3] - q[3]) ** 2 + (p[4] - q[4]) ** 2) ** 0.5 for p, q in zip(x[k], y[k]) if len(p) == 5 == len(q)]
                else:
                    far = [((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2) ** 0.5 for i, j in zip(x[k], y[k]) for p, q in zip(i, j)]
                diff.append("%s at most %d m apart" % ("allies" if k == "trucks" else "Fort-class", max(far, default=0)))
            elif x[k] or y[k]:
                diff.append("%s counts %s / %s" % (k, [len(i) for i in x[k]], [len(i) for i in y[k]]))
        for s in sorted(set(x["pilots"]) | set(y["pilots"])):
            p, q = x["pilots"].get(s), y["pilots"].get(s)
            if p is None or q is None:
                diff.append("slot %s only on the %s" % (s, "host" if p else "guest"))
            else:
                diff.append("slot %s %d m apart, %s" % (s, ((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2) ** 0.5, "same paint and model" if p[2:] == q[2:] else "PAINT %s / %s" % (p[2:], q[2:])))
        print("  t=%d  " % t + "; ".join(diff))

# where each pilot is drawn on the others' machines, against where they were on their own at that moment
tracks = {}  # copy -> (its slot, [(time, {slot: [x, z]})])
for n in ["host"] + names:
    rows = [(float(q[1]), q[2], json.loads(q[3])) for q in re.finditer(r"^JOINPOS ([\d.]+) (\d+) (\{.*\})\s*$", text(n), re.M)]
    if rows:
        tracks[n] = (rows[0][1], [(t, d) for t, _, d in rows])
for n, (slot, own) in tracks.items():
    for o, (_, seen) in tracks.items():
        if o == n:
            continue
        gaps = []
        for t, d in seen:
            near = [(abs(u - t), e[slot]) for u, e in own if abs(u - t) < 0.4]
            if slot in d and near:
                p = min(near)[1]
                gaps.append(((p[0] - d[slot][0]) ** 2 + (p[1] - d[slot][1]) ** 2) ** 0.5)
        if gaps:
            late = gaps[8:] or gaps
            print("--- %s (slot %s) as %s draws it: %d looks, usually %.1f m from its own place, after the first 2 s at most %.0f m" % (n, slot, o, len(gaps), sorted(gaps)[len(gaps) // 2], max(late)))
sys.exit(0 if ok else 1)
