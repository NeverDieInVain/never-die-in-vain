"""THE FAMILY HOME: the pilot's old bedroom upstairs (the intro, docs/story/intro_sequence.md scene 1: "Player wakes in their
room, civilian home. Walks around their bedroom, customises appearance in a mirror"). The room kit (tools/blender/roomkit.py)
in a domestic dress: cream wallpaper over wood skirting, honey floorboards, wood trim, no hazard paint, no grime; a window
onto the suburb in the morning (the war a faint convoy and two jets on the horizon); the bed, the study desk under the window
(a TSF model kit), a bookshelf, the full-length mirror (the appearance editor), a rug, a TSF poster; the door south (downstairs).

  blender -b --python tools/blender/home_bedroom.py               -> docs/media/home_bedroom/home_bedroom_still.png
  blender -b --python tools/blender/home_bedroom.py -- --export   -> assets/lounge/home_bedroom/home_bedroom.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 5.0, 4.5, 2.6
X, Y = W / 2, D / 2
G = K.IMG
WIN = (-0.35, 1.05, 1.0, 1.95)   # the window: x0, x1, z0, z1


def build():
    S = K.shell(W, D, H, door_w=0.9, wall_file=os.path.join(G, "home-wall-20261024221924.png"),
                floor_file=os.path.join(G, "home-floor-20261024222135.png"), floor_rough=0.55,
                trim_file=os.path.join(G, "home-floor-20261024222135.png"), door_file=os.path.join(G, "home-door-20261024222317.png"),
                threshold=False, grime=False, pilasters=False, north_hole=WIN,
                view_file=os.path.join(G, "home-window-view-20261024222519.png"), view_emit=0.8, view_dist=0.45)
    M = S["mats"]
    F = S["floor"]
    F.quad([(-1.0, -1.2, 0.006), (1.0, -1.2, 0.006), (1.0, 0.2, 0.006), (-1.0, 0.2, 0.006)], K.UV1,
           K.mat_file("rug", os.path.join(K.ROOT, "tools", "lobby_art_src", "bedroom", "rug.png"), rough=0.95))
    F.obj()
    Wm = K.Mesh("north_pieces")
    wd = lambda p: K.band_uv(0, 1.0, (0.1, 0.9))
    x0, x1, z0, z1 = WIN
    for (a, b, c, d) in ((x0 - 0.06, x0, z0, z1), (x1, x1 + 0.06, z0, z1), (x0 - 0.06, x1 + 0.06, z1, z1 + 0.06),
                         ((x0 + x1) / 2 - 0.025, (x0 + x1) / 2 + 0.025, z0, z1)):
        K.box(Wm, a, b, Y - 0.04, Y + 0.02, c, d, {"s": (M["trim"], wd), "top": (M["trim"], wd)})
    K.box(Wm, x0 - 0.1, x1 + 0.1, Y - 0.12, Y, z0 - 0.05, z0, {"s": (M["trim"], wd), "top": (M["trim"], wd)})  # the sill
    Wm.quad([(1.45, Y - 0.01, 1.05), (1.95, Y - 0.01, 1.05), (1.95, Y - 0.01, 1.8), (1.45, Y - 0.01, 1.8)], K.UV1,
            K.mat_file("poster", os.path.join(K.ROOT, "tools", "lobby_art_src", "bedroom", "poster_tsf.png")))
    Wm.obj()
    K.import_prop("home-bed", ("x", 2.0), "bed", at=(-1.95, Y - 1.05, 0), yaw=90)  # (the model lies along x: turned, head to the north wall)
    K.import_prop("home-desk", ("x", 1.1), "desk", at=(0.35, Y - 0.35, 0))
    K.import_prop("bedroom-shelf", ("x", 0.95), "shelf", at=(1.85, Y - 0.22, 0))  # (the approved bedroom shelf: both home-shelf Meshy runs smeared shards across the front)
    K.import_prop("home-mirror", ("z", 1.7), "mirror", at=(X - 0.42, -0.35, 0), yaw=-55)
    K.finish("home_bedroom", W, D, H, ceiling=55, target=(0, 0.05, 1.0),
             extra_lights=[("AREA", ((x0 + x1) / 2, Y - 0.6, 1.5), 110, (1.0, 0.86, 0.66), 1.4), ("POINT", (0.6, Y - 0.4, 1.1), 15, (1.0, 0.8, 0.55), 0.2)])


build()
