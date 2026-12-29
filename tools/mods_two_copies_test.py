#!/usr/bin/env python3
"""TWO COPIES OF THE GAME ON ONE PC, started together with the same folder mod and different mod settings (scripts/mods.gd
built_dir(), 2026-12-28): each must load its own. Then what ended copies left in mods_built is cleared, and what a running one
holds isn't. Own profile (a temporary APPDATA). Headless, two Godots at a time.
  python tools/mods_two_copies_test.py [--rounds 4] [--godot EXE] [--races-only]"""
import argparse, os, re, shutil, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument("--rounds", type=int, default=4)
ap.add_argument("--godot", default=os.environ.get("GODOT", ""))
ap.add_argument("--races-only", action="store_true")
a = ap.parse_args()
if not a.godot:
    sys.exit("give --godot or set GODOT")
home = tempfile.mkdtemp(prefix="ndiv_two_")
env = dict(os.environ, APPDATA=home)
env.pop("OPENROUTER_API_KEY", None)
built = os.path.join(home, "Godot", "app_userdata", "NDIV", "mods_built")
FLIP = ["--mod-setting=example_settings/hard_rounds=off", "--mod-setting=example_settings/cheap_hats=on"]
bad = 0


def check(ok, what):
    global bad
    bad += not ok
    print("%s  %s" % ("ok  " if ok else "FAIL", what), flush=True)


def start(tag, extra):
    log = open(os.path.join(home, tag + ".log"), "wb")
    return subprocess.Popen([a.godot, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/mod_settings_check.tscn", "--",
                             "--xinba=off", "--mods-dir=" + os.path.join(ROOT, "mods_example").replace("\\", "/"), "--mods=example_settings"] + extra,
                            stdout=log, stderr=subprocess.STDOUT, env=env), log.name


def end(p, until):
    try:
        p.wait(max(0.1, until - time.time()))
    except subprocess.TimeoutExpired:
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)


def text(f):
    return open(f, encoding="utf-8", errors="replace").read()


try:
    held = []
    for r in range(a.rounds):
        until = time.time() + 120
        two = [start("r%d_%s" % (r, n), x) for n, x in (("asis", []), ("flipped", FLIP))]
        while any(p.poll() is None for p, _ in two):  # (what's in mods_built while they run)
            if os.path.isdir(built):
                now = [d for d in os.listdir(built) if os.path.exists(os.path.join(built, d, "in_use"))]
                held = now if len(now) > len(held) else held
            time.sleep(0.1)
            if time.time() > until or any("SCRIPT ERROR: Parse Error" in text(f) for _, f in two):
                until = 0  # (a hang, or a game that can't start)
                break
        for p, _ in two:
            end(p, until)
        for (p, f), n in zip(two, ("as it comes", "flipped")):
            t = text(f)
            if "SCRIPT ERROR: Parse Error" in t:
                sys.exit("the game's scripts don't start here: import the project first (%s)" % f)
            check("MODSETTINGS PASS" in t and "SCRIPT ERROR" not in t, "round %d, %s: %s" % (r + 1, n, "; ".join(re.findall(r"MODS: refused.*|MODSETTINGS FAIL .*", t)[:3]) or t.strip()[-160:].replace("\n", " | ")))
    if not a.races_only:
        check(len(held) >= 2, "two copies running: a folder each, at once (%s)" % held)
        for d, lock in (("99999991", True), ("99999992", False), ("99999993", True)):
            os.makedirs(os.path.join(built, d))
            open(os.path.join(built, d, "old.zip"), "wb").close()
            if lock:
                open(os.path.join(built, d, "in_use"), "wb").close()
        for n, days in (("loose_old.zip", 2), ("loose_new.zip", 0)):
            open(os.path.join(built, n), "wb").close()
            os.utime(os.path.join(built, n), (time.time() - days * 86400,) * 2)
        with open(os.path.join(built, "99999993", "in_use"), "ab"):  # (held open, as a running copy holds its own)
            p, f = start("clear", [])
            end(p, time.time() + 120)
            left = sorted(os.listdir(built))
        check("MODSETTINGS PASS" in text(f), "a launch over leftovers passes")
        check("99999991" not in left and "99999992" not in left and "loose_old.zip" not in left, "ended copies' folders and an old loose zip are cleared: %s" % left)
        check(os.path.exists(os.path.join(built, "99999993", "old.zip")) and "loose_new.zip" in left, "a running copy's folder and a new loose zip are left alone")
        check(len([d for d in left if d.isdigit()]) == 2, "nothing piles up: only this launch's own and the held one")
finally:
    print("TWO COPIES: %s   logs: %s" % ("PASS" if not bad else "%d FAILED" % bad, home if bad else "removed"))
    if not bad:
        shutil.rmtree(home, ignore_errors=True)
sys.exit(1 if bad else 0)
