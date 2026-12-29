"""MODS THAT DON'T MATCH over a real connection on this PC: hosts and guests with test mods of their own, joining through the
server list's code (--net-test=join) or by address, and what each side says. The page itself: tools/mods_diff_test.gd.

    python tools/mods_join_test.py [--port 7861] [--out folder] [--sortie]

Headless, muted, test saves only; the mods are made in the output folder with names of their own, so the player's mods folder
and settings are never read. Stops only the copies it started. Exit 1 on a failure.
--sortie: also the usual two-player start (--host --wait=2, --join) with the same mods, into the mission.
"""
import argparse, glob, json, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = re.search(r'^G="(.*)"', open(os.path.join(ROOT, "tools", "godot_path.sh"), encoding="utf8").read(), re.M).group(1)
G = re.sub(r"^/([a-z])/", lambda m: m.group(1).upper() + ":/", G)
ap = argparse.ArgumentParser()
ap.add_argument("--port", type=int, default=7861)
ap.add_argument("--out", default=os.path.join(ROOT, "recordings", "modmatch_" + time.strftime("%H%M%S")))
ap.add_argument("--sortie", action="store_true")
a = ap.parse_args()
a.out = os.path.abspath(a.out)
GUN = "data/equipment/guns/amws21.json"
TAG = "mmt%d" % os.getpid()  # (folder mods are zipped by folder name into one shared place: never two runs' alike)
procs, bad = [], 0


def mod(side, name, version, rate, key="rate"):
    d = os.path.join(a.out, side, "%s_%s_%s" % (TAG, side, name))
    mid = "%s_%s" % (TAG, name)
    p = os.path.join(d, "patches", mid, GUN)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    json.dump({"id": mid, "name": "Test " + name, "version": version, "game_version": "0.7"}, open(os.path.join(d, "mod.json"), "w"))
    json.dump({"stats": {key: rate}}, open(p, "w"))
    return mid


def run(name, side, mods, args):
    os.makedirs(os.path.join(a.out, side), exist_ok=True)
    f = open(os.path.join(a.out, name + ".log"), "wb")
    p = subprocess.Popen([G, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--mods-dir=" + os.path.join(a.out, side), "--port=%d" % a.port,
        "--settings-file=" + TAG + name] + (["--mods=" + ",".join(mods)] if mods else []) + args, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT)
    procs.append(p)
    return p


def text(name):
    return open(os.path.join(a.out, name + ".log"), encoding="utf8", errors="replace").read()


def stop(p):
    if p.poll() is None:
        subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)


def wait(name, what, secs):
    end = time.time() + secs
    while time.time() < end:
        if what in text(name):
            return True
        time.sleep(0.5)
    return False


def check(name, pattern, what):
    global bad
    ok = re.search(pattern, text(name)) is not None
    bad += not ok
    print("%s  %s%s" % ("PASS" if ok else "FAIL", what, "" if ok else "   (%s.log)" % name))


def guest(name, mods, how):
    p = run(name, "guest", mods, how)
    try:
        p.wait(90)
    except subprocess.TimeoutExpired:
        stop(p)


LIST = ["--net-test=join:127.0.0.1:%d:-" % a.port]
try:
    one, two, extra = mod("host", "one", "1.0", 20), mod("host", "two", "2.0", 2, "dmg"), mod("guest", "extra", "1.0", 9)
    mod("guest", "one", "1.0", 20)
    mod("guest", "two", "1.9", 3, "dmg")
    host = run("host", "host", [one, two], ["--net-test=host:600", "--host-password=sesame"])
    if not wait("host", "TEST nethost: hosting", 90):
        print("FAIL  the host didn't start")
        sys.exit(1)
    guest("nothing", [], LIST)
    check("nothing", r"TEST join: REJECTED Mods differ: ", "a guest with no mods is turned away, with the old line too (and no password asked)")
    check("nothing", r'MODS don\'t match the host\'s: \{ "on": 1, "version": 1 \}', "... and is shown one it has switched off, one of another version")
    check("host", r"NET rejected a pilot: Their mods don't match yours. They don't have: Test one, Test two\.", "... and the host is told why")
    guest("several", [one, two, extra], LIST)
    check("several", r'MODS don\'t match the host\'s: \{ "version": 1, "off": 1 \}, 1 the same', "another version, one too many, one the same")
    check("host", r"They have another copy of: Test two\. They have 1 mod you don't\.", "... and the host's line")
    check("host", r"MODS: 2 of 2 loaded count for multiplayer \(read in [\d.]+ ms\)", "the host read its own mods as it began to host: " + "".join(re.findall(r"read in [\d.]+ ms", text("host"))[:1]))
    mod("guest", "two", "2.0", 2, "dmg")
    guest("same", [one, two], ["--net-test=join:127.0.0.1:%d:sesame" % a.port])
    check("same", r"TEST join: OK slot 3", "the same mods, from another folder: in")
    stop(host)
    time.sleep(1)
    if a.sortie:
        common = ["--timeout=300", "--auto=cruise", "--quit=20"]
        host = run("sortie_host", "host", [one], ["--host", "--wait=2", "--shots=" + os.path.join(a.out, "s")] + common)
        time.sleep(6)
        p = run("sortie_none", "none", [], ["--join=127.0.0.1", "--shots=" + os.path.join(a.out, "n")] + common)
        wait("sortie_none", "rejected by the host", 90)
        stop(p)
        check("sortie_none", r"TEST client: rejected by the host: Mods differ", "--join without the mod: turned away")
        check("sortie_none", r'MODS don\'t match the host\'s: \{ "get": 1 \}', "... and shown the mod it hasn't got")
        run("sortie_same", "guest", [one], ["--join=127.0.0.1", "--shots=" + os.path.join(a.out, "g")] + common)
        wait("sortie_host", "TEST host: starting the sortie", 90)
        check("sortie_host", r"TEST host: starting the sortie with 2 pilot", "--join with it: the sortie starts with both")
    for n in sorted(os.listdir(a.out)):
        if n.endswith(".log"):
            check(n[:-4], r"(?s)^(?!.*SCRIPT ERROR)", n + ": no script errors")
finally:
    for p in procs:
        stop(p)
    for z in glob.glob(os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "NDIV", "mods_built", "*", TAG + "_*.zip")):
        os.remove(z)  # (this run's own, zipped by the game)
print("MODS JOIN TEST: %s   logs: %s" % ("PASS" if not bad else "%d FAILED" % bad, a.out))
sys.exit(1 if bad else 0)
