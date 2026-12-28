"""THE FAMILY HOME: downstairs, the kitchen and living room (the intro, docs/story/intro_sequence.md scene 2: "Goes downstairs,
brief dialogue with parents (concerned mother, proud father, younger sibling)"). The room kit in its domestic dress: the
kitchen run along the north wall (the mother at the hob), the dining table with four chairs (the father with his paper,
the sibling), the sofa and the CRT TV to the east, the stairs coming down at the north-east corner (where the pilot comes
in), the shoe cabinet by the front door on the south rim (out to the bus).

  blender -b --python tools/blender/home_living.py               -> docs/media/home_living/home_living_still.png
  blender -b --python tools/blender/home_living.py -- --export   -> assets/lounge/home_living/home_living.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 8.0, 6.0, 2.6
X, Y = W / 2, D / 2
G = K.IMG
STAIR = (3.0, 3.95)   # the stairs' x span (against the east wall), rising north


def build():
    S = K.shell(W, D, H, door_w=1.0, wall_file=os.path.join(G, "home-wall-20261024221924.png"),
                floor_file=os.path.join(G, "home-floor-20261024222135.png"), floor_rough=0.55,
                trim_file=os.path.join(G, "home-floor-20261024222135.png"), door_file=os.path.join(G, "home-door-20261024222317.png"),
                threshold=False, grime=False, pilasters=False)
    M = S["mats"]
    F = S["floor"]
    F.quad([(-0.6, -2.95, 0.006), (0.6, -2.95, 0.006), (0.6, -2.05, 0.006), (-0.6, -2.05, 0.006)], K.UV1,  # the genkan's step-down tiles
           K.mat_file("genkan", os.path.join(G, "washroom-floor-20261024184036.png"), rough=0.6))
    F.quad([(0.6, -1.4, 0.006), (3.0, -1.4, 0.006), (3.0, 0.3, 0.006), (0.6, 0.3, 0.006)], K.UV1,
           K.mat_file("rug", os.path.join(K.ROOT, "tools", "lobby_art_src", "home", "rug_oval.png"), rough=0.95, alpha=True))
    F.obj()
    St = K.Mesh("stairs")  # the stairs down from the bedrooms, against the east wall: eight steps rising north into the ceiling
    wd = lambda p: K.band_uv(0, 1.0, (0.1, 0.9))
    m_riser = K.mat_file("riser", K.baked_value("home-floor-20261024222135.png", 0.55), rough=0.6)  # (darker risers: the steps read)
    for i in range(8):
        y0 = 0.4 + i * 0.3
        K.box(St, STAIR[0], STAIR[1], y0, Y, 0, (i + 1) * 0.29, {"s": (m_riser, wd), "top": (M["floor"], wd), "w": (m_riser, wd)})
    K.box(St, STAIR[0] - 0.05, STAIR[0], 0.4, Y, 0, 2.4, {"w": (M["trim"], wd), "top": (M["trim"], wd)})  # the rail post
    St.obj()
    K.import_prop("home-kitchen", ("x", 3.0), "kitchen", at=(-2.2, Y - 0.35, 0))
    K.import_prop("home-dining", ("x", 1.4), "dining", at=(-1.6, 0.25, 0))
    K.import_prop("home-sofa", ("x", 1.6), "sofa", at=(1.8, -0.55, 0), yaw=180)
    K.import_prop("home-tv", ("x", 1.1), "tv", at=(1.8, 1.55, 0))  # (facing the sofa)
    K.import_prop("home-shoes", ("x", 0.9), "shoes", at=(-1.3, -2.35, 0), yaw=90)
    plant = K.import_prop("testroom-plant", ("z", 0.9), "plant_0", at=(-3.6, -2.2, 0))
    K.finish("home_living", W, D, H, ceiling=60, target=(0, 0.05, 1.0),
             extra_lights=[("AREA", (-2.2, Y - 0.7, 2.3), 60, (1.0, 0.88, 0.7), 2.5), ("AREA", (-1.6, 0.25, 2.4), 70, (1.0, 0.85, 0.65), 1.5)])


build()
