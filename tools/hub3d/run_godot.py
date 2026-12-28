"""Run the hub 3D test scene once, windowed (it has to render), short, out of the way at 1900,600.

usage: run_godot.py OUTDIR [--movie] [-- test args: --walk | --perf | --present=full]
  --import   first re-import the project headless (after the pipeline rewrote the glb / atlases)
  --movie    also record the window (--write-movie OUTDIR/walk.avi, 30 fps)
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GD = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe")
GUI = os.path.join(GD, "Godot_v4.7.2-stable_win64.exe")
CON = os.path.join(GD, "Godot_v4.7.2-stable_win64_console.exe")

args = sys.argv[1:]
out = os.path.abspath(args.pop(0))
test = []
if "--" in args:
    i = args.index("--")
    test, args = args[i + 1:], args[:i]
os.makedirs(out, exist_ok=True)
if "--import" in args:
    subprocess.run([CON, "--headless", "--path", ROOT, "--import", "--audio-driver", "Dummy", "--", "--x"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600)
cmd = [GUI, "--path", ROOT, "--audio-driver", "Dummy", "--position", "1900,600", "--quit-after", "900"]
if "--movie" in args:
    cmd += ["--fixed-fps", "30", "--write-movie", os.path.join(out, "walk.avi")]
cmd += ["res://tools/hub3d_test.tscn", "--", "--out=" + out.replace("\\", "/")] + test
with open(os.path.join(out, "log.txt"), "w") as log:
    r = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, timeout=180)
print("godot exit", r.returncode)
