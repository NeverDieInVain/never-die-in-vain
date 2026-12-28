"""Run the live lounge once, windowed (it has to render), short, out of the way at 1900,600.

usage: run_lounge.py LOGFILE [--movie FILE.avi] [--quit-after N] -- <lounge test args, e.g. --lounge-test-runaround=DIR>
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GD = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe")
GUI = os.path.join(GD, "Godot_v4.7.2-stable_win64.exe")

args = sys.argv[1:]
log = args.pop(0)
user = []
if "--" in args:
    i = args.index("--")
    user, args = args[i + 1:], args[:i]
quit_after = "3600"
cmd = [GUI, "--path", ROOT, "--audio-driver", "Dummy", "--position", "1900,600"]
if "--movie" in args:
    cmd += ["--fixed-fps", "30", "--write-movie", args[args.index("--movie") + 1]]
if "--quit-after" in args:
    quit_after = args[args.index("--quit-after") + 1]
cmd += ["--quit-after", quit_after, "--"] + user
os.makedirs(os.path.dirname(os.path.abspath(log)), exist_ok=True)
with open(log, "w") as f:
    r = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=300)
print("godot exit", r.returncode)
