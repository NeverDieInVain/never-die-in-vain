"""The bedrooms' camera (HUB3D_ROOM=bedroom_<n>; instead of cam_solve.py, which needs converging lines).

The eight bedroom paintings (assets/lounge/hub_bedrooms/bedroom_0n.png) are drawn without any convergence: every
north-south edge and every vertical is dead vertical (LSD: |slope| < 0.002 px/px over 600 px), the floor tiles are square
(seams 96.2 px apart across, rows 635.0 / 731.2 apart down: tile_px_x = tile_px_y), so it is an oblique 45-degree view
with parallel rays. The pipeline's camera model (a shift lens, pitch 0) gives that in the limit of a far camera: here
3000 m away, 3000 m up (45 degrees), f = 96.2 px/m x 3000 m. Over the room (7 m deep) its rays converge by 0.0004 px/px:
below anything painted. The world origin: X = 0 under the picture's column 768, Z = 0 the floor at its row 512.
Writes <room>/camera.json and src/cam_solve.json (the measurements).
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C

S = 96.2            # px per metre on the floor, across and down (seams 769.0 / 865.4 / 961.6; rows 635.0 / 731.2)
ROW = 635.0         # a floor seam row
D_REF = 3000.0      # the camera's distance to that row (far: parallel rays)
f = S * D_REF
H = D_REF           # 45 degrees: rows as far apart as columns
cy = ROW - f * H / D_REF
cx = 768.0
D = f * H / (512.0 - cy)
cam = {"f": f, "cx": cx, "cy": cy, "pitch": 0.0, "yaw": 0.0, "roll": 0.0, "C": [0.0, H, D], "image": [1536, 1024],
       "tile_m": 1.0}
os.makedirs(C.SRC, exist_ok=True)
json.dump(cam, open(os.path.join(C.HUB3D, "camera.json"), "w"), indent=1)
json.dump({"model": "oblique 45 degrees, parallel rays: a shift lens 3000 m away", "px_per_m": S, "row": ROW,
           "seams_x": [769.0, 865.4, 961.6], "rows_y": [635.0, 731.2], "camera": cam},
          open(os.path.join(C.SRC, "cam_solve.json"), "w"), indent=1)
print(json.dumps(cam))
