"""The lounge's walk tests on the 3D hub and the painted 2D hub (--lobby2d), headless, after a re-import.
usage: run_lounge_tests.py OUTDIR [--no-import]"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GD = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe")
CON = os.path.join(GD, "Godot_v4.7.2-stable_win64_console.exe")
out = os.path.abspath(sys.argv[1])
os.makedirs(out, exist_ok=True)
if "--no-import" not in sys.argv:
    subprocess.run([CON, "--headless", "--path", ROOT, "--import", "--audio-driver", "Dummy", "--", "--x"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600)
jobs = [("lobby-3d", ["--lounge-test-lobby=%s" % out], "LOBBY TEST: "), ("walk-3d", ["--lounge-test-walk=%s" % out], "WALK RESULT"),
        ("lobby-2d", ["--lounge-test-lobby=%s" % out, "--lobby2d"], "LOBBY TEST: "), ("walk-2d", ["--lounge-test-walk=%s" % out, "--lobby2d"], "WALK RESULT")]
procs = []
for name, a, key in jobs:
    f = open(os.path.join(out, name + ".log"), "w")
    procs.append((name, key, f, subprocess.Popen([CON, "--headless", "--path", ROOT, "--audio-driver", "Dummy", "--"] + a,
                                                 stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)))
for name, key, f, p in procs:
    try:
        p.wait(timeout=900)
    except subprocess.TimeoutExpired:
        p.kill()
    f.close()
    lines = [l.strip() for l in open(os.path.join(out, name + ".log"), errors="replace") if key in l or "FAIL" in l or "SCRIPT ERROR" in l]
    print("== %s (exit %s)" % (name, p.returncode))
    for l in lines[-8:]:
        print("  ", l)
