"""The whole 3D-room pipeline for the room HUB3D_ROOM names (default: the hub), in order (the camera solve is separate,
run once: tools/hub3d/camera.py; every room at once: tools/hub3d/build_rooms.py).

  target.py      hub.png + the prop sprites -> src/target.png (what the 3D has to reproduce)
  layout.py      the measured blockout -> src/layout.json
  shadows.py     the painting split into shell / props' alpha / shadows (needs src/shell_gpt.png: shell_gpt.py)
  scene_mesh.py  quads + UV atlas sizing -> src/mesh_spec.json
  Blender        tools/blender/hub3d_build.py -> src/hub3d.blend, hub3d.glb, src/mesh_dump.json
  bake.py        projection bake + fills -> tex/*.png
  depth_map.py   the room's per-pixel depth (the live lobby's chibis are depth-tested against it) -> room_depth.png
  walk_mask.py   the collision from the model, in the lounge's picture px -> walk_mask.png
  soft_render    reference render from the solved camera, compared with the target

usage: python tools/hub3d/build_all.py [--no-blender]
"""
import os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"


def run(args, **kw):
    print(">", " ".join(os.path.basename(a) if a.endswith(".py") else a for a in args), flush=True)
    subprocess.run(args, check=True, cwd=ROOT, **kw)


sys.path.insert(0, HERE)
import hubcam as C  # (the room: HUB3D_ROOM; its working files in C.SRC)

py = sys.executable
run([py, os.path.join(HERE, "target.py")])
run([py, os.path.join(HERE, "layout.py")], stdout=subprocess.DEVNULL)
run([py, os.path.join(HERE, "shadows.py")], stdout=subprocess.DEVNULL)
run([py, os.path.join(HERE, "scene_mesh.py")])
if "--no-blender" not in sys.argv:
    run([BLENDER, "-b", "--python", os.path.join(ROOT, "tools", "blender", "hub3d_build.py")], stdout=subprocess.DEVNULL)
run([py, os.path.join(HERE, "bake.py")])
run([py, os.path.join(HERE, "depth_map.py")])
run([py, os.path.join(HERE, "walk_mask.py")])
out = os.path.join(C.SRC, "soft_render.png")
run([py, os.path.join(HERE, "soft_render.py"), out])
run([py, os.path.join(HERE, "compare.py"), out, C.SRC, "--label", "soft"],
    stdout=subprocess.DEVNULL)
import json
st = json.load(open(os.path.join(C.SRC, "soft_stats.json")))
print("software render vs target: exact %.4f%%, mean abs %.4f, max %d" % (st["exact_pct"], st["mean_abs"], st["max"]))
