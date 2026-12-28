"""The room's camera solve, by the tool its config names (tools/hub3d/rooms/<room>.json "camera_tool"):
  cam_solve                    (default) a converging painting: the north vanishing point from its edges, then the
                               floor grid (tools/hub3d/cam_solve.py; "cam_solve" settings)
  cam_parallel                 a painting without convergence (dead-vertical north-south edges, a regular floor grid):
                               the same camera model, far away (tools/hub3d/cam_parallel.py; "cam_parallel" settings)
  rooms/<x>.py                 a room's own (the bedrooms' 45-degree oblique: rooms/bedroom_camera.py; the classroom's
                               measured grid: rooms/classroom_cam.py)
Writes the room's camera.json. Run once per room; the build (build_all.py) reads it.
usage: HUB3D_ROOM=<room> python tools/hub3d/camera.py [OUTDIR]
"""
import os, runpy, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hubcam as C

tool = C.CFG.get("camera_tool", "cam_solve")
path = os.path.join(HERE, tool if tool.endswith(".py") else tool + ".py")
print("camera for %s: %s" % (C.ROOM, os.path.relpath(path, HERE)))
sys.argv = [path] + sys.argv[1:]
runpy.run_path(path, run_name="__main__")
