"""Builds the iso kit end to end: the props' raw textures out of Blender, every texture cut to the kit's density and
colours (kit_tex.py), then every piece and prop exported (tools/blender/iso_kit.py).

  python tools/iso/build.py
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
KIT = os.path.join(ROOT, "tools", "blender", "iso_kit.py")


def run(args):
    r = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
    for l in (r.stdout + r.stderr).splitlines():
        if "exported" in l or "Error" in l or "Traceback" in l or l.startswith("  File"):
            print(l)
    if r.returncode != 0:
        sys.exit("failed: %s" % " ".join(args[-3:]))


run([BLENDER, "-b", "--python", KIT, "--", "--props-raw"])
run([sys.executable, os.path.join(ROOT, "tools", "iso", "kit_tex.py")])
run([sys.executable, os.path.join(ROOT, "tools", "iso", "doors.py")])  # (the 2026-10-30 doors over kit_tex's old ones)
run([BLENDER, "-b", "--python", KIT])
