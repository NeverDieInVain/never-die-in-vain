"""Rebuild the full-3D lobby from its layout files (after a relayout in the lobby editor, or a new room).

usage: python tools/lobby3d_build.py [--base] [room ...]   (default: every room file in docs/lobby_designs/lobby3d/;
       --base: the connected base, docs/lobby_designs/base/ -> assets/lounge/base3d/)

For each room: tools/blender/lobby3d_room.py (floor, walls, portals, door leaves, sconces) -> <room>.glb and
tools/blender/lobby3d_props.py (the prop kit, lanes, decals) -> <room>_props.glb, both in assets/lounge/lobby3d/.
Then run Lobby3D.bat. A new room also needs its name in scripts/lobby3d.gd ROOMS (and doors leading to it).
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
DESIGN = os.path.join(ROOT, "docs", "lobby_designs", "lobby3d")
OUT = os.path.join(ROOT, "assets", "lounge", "lobby3d")


def run(script, src, dst):
    r = subprocess.run([BLENDER, "-b", "--python", os.path.join(ROOT, "tools", "blender", script), "--", src, dst],
                       capture_output=True, text=True)
    ok = [l for l in r.stdout.splitlines() if l.startswith("lobby3d_")]
    bad = [l for l in (r.stdout + r.stderr).splitlines() if "Error" in l or "Traceback" in l or "no recipe" in l]
    print("  %s: %s%s" % (script, ok[-1] if ok else "FAILED", ("\n    " + "\n    ".join(bad)) if bad else ""))


def main():
    global DESIGN, OUT
    args = sys.argv[1:]
    if args and args[0] == "--base":
        args = args[1:]
        DESIGN = os.path.join(ROOT, "docs", "lobby_designs", "base")
        OUT = os.path.join(ROOT, "assets", "lounge", "base3d")
    os.makedirs(OUT, exist_ok=True)
    rooms = args or sorted(f[:-5] for f in os.listdir(DESIGN) if f.endswith(".json"))
    for room in rooms:
        src = os.path.join(DESIGN, room + ".json")
        print(room)
        run("lobby3d_room.py", src, os.path.join(OUT, room + ".glb"))
        run("lobby3d_props.py", src, os.path.join(OUT, room + "_props.glb"))


if __name__ == "__main__":
    main()
