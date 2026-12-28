"""Zip a mod folder (mod.json at its root, its files at the game's own paths) into a mod .zip.

    python tools/make_mod_zip.py mods_example/example_callsigns            -> builds/mods/example_callsigns.zip
    python tools/make_mod_zip.py <folder> <out.zip>

The game checks every mod for code before loading it (scripts/mods.gd); see docs/MODDING.md.
"""
import json, os, sys, zipfile

src = sys.argv[1].rstrip("/\\")
man = json.load(open(os.path.join(src, "mod.json"), encoding="utf-8"))
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join("builds", "mods", man["id"] + ".zip")
os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(src):
        for f in sorted(files):
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, src).replace("\\", "/"))
print("MOD ZIP", out, man["id"], man["version"])
