"""Export single bedroom items without rebuilding the whole room (2026-11-07: the commissary's radio).
  blender -b --python tools/blender/bedroom_item.py -- radio [more ids]
Uses tools/blender/bedroom.py's import_item (the Meshy model from models-inbox/<model>.glb, fitted to the catalogue's
size, front to the south) and writes assets/lounge/bedroom/items/<id>.glb, as bedroom.py --export does for every item.
"""
import os, sys
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "bedroom.py"), encoding="utf-8").read()
src = src[:src.rindex("\nbuild()")]  # (everything but the room build at the bottom)
__file__ = os.path.join(HERE, "bedroom.py")
exec(compile(src, "bedroom.py", "exec"))

ids = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
bpy.ops.wm.read_factory_settings(use_empty=True)
out = os.path.join(ROOT, "assets", "lounge", "bedroom", "items")
for iid in ids:
    it = CAT["furniture"][iid]
    o = import_item(it["model"], it["fit"], "item_" + iid)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, iid + ".glb"), export_format="GLB", use_selection=True, export_yup=True)
    bb = o.dimensions
    print(f"exported {iid}: {bb.x:.2f} x {bb.y:.2f} x {bb.z:.2f} m, {len(o.data.polygons)} faces")
    bpy.data.objects.remove(o)
