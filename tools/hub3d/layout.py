"""The room's blockout: runs tools/hub3d/rooms/<room>_layout.py (the room's measured solids, written with the toolkit
in blockout.py) for the room HUB3D_ROOM names (default: hub). Output: <the room's dir>/src/layout.json.
A dressed room (config "dressed": true, tools/hub3d/dress.py) then gets its dressing applied: props moved / removed /
copied, the new props' solids added."""
import os, runpy, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), C.CFG["layout_module"]), run_name="__main__")
if C.CFG.get("dressed"):
    import dress
    dress.apply_layout()
if C.CFG.get("shape"):  # (a room with a new shape: tools/hub3d/shape_apply.py)
    import shape_apply
    shape_apply.apply_layout()
