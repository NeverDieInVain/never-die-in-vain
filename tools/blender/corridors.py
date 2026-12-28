"""THE CORRIDORS of the Developer's base layout (2026-10-25: "Wire the new 3D rooms into the game's lounge, with the doors as
loading-screen transitions per my layout"), on the room kit (tools/blender/roomkit.py):
  dorm   the DORM CORRIDOR (lounge area "quarters"): the lobby east (a side doorway), the washroom west (a side doorway),
         bedroom doors 01-04 on the north wall with the stem up to QUARTERS B in the middle (locked for now: the lounge
         keeps eight rooms), 05-08 in the south rim; the WARDROBE in the north-west corner.
  entry  the ENTRY CORRIDOR (lounge area "offices"): the lobby west (a side doorway), the C.O.'s OFFICE and the CLASSROOM
         on the north wall, the HALL OF HEROES and the way on TO BASE (locked: not built yet) in the south rim.

  blender -b --python tools/blender/corridors.py -- dorm|entry|upper [--export]
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

SIGNS = os.path.join(K.ROOT, "tools", "lobby_art_src", "corridors")
WHICH = next((a for a in sys.argv[sys.argv.index("--") + 1:] if not a.startswith("--")), "dorm") if "--" in sys.argv else "dorm"
SIDE = (-0.3, 1.3, 2.3)  # the side doorways: y0, y1, height


def sign(name):
    return os.path.join(SIGNS, "sign_%s.png" % name)


def blade(M, X, sx, y, name):
    """A blade sign over a side doorway, facing the camera."""
    Bm = K.Mesh("blade_" + name)
    m = K.mat_file("blade_" + name, sign(name), emit=0.5)
    xa, xb = (-X, -X + 1.05) if sx < 0 else (X - 1.05, X)  # (fixed to the side wall)
    K.box(Bm, xa, xb, y + 0.12, y + 0.17, 2.45, 2.65, {"s": (m, lambda p: K.UV1), "top": (M["trim"], lambda p: K.band_uv(0, 1, K.B_FRAME))})
    Bm.obj()


def rim_sign(Y, xc, nm, w=1.2):
    """A sign on the south rim's outer face over a rim door, facing the camera."""
    Sg = K.Mesh("rimsign_" + nm)
    Sg.quad([(xc - w / 2, -Y - K.T - 0.02, 1.0), (xc + w / 2, -Y - K.T - 0.02, 1.0), (xc + w / 2, -Y - K.T - 0.02, 1.0 + w * 0.18),
             (xc - w / 2, -Y - K.T - 0.02, 1.0 + w * 0.18)], K.UV1, K.mat_file("rimsign_" + nm, sign(nm), emit=0.4))
    Sg.obj()


def dorm():
    W, D, H = 14.0, 5.0, 3.2
    X, Y = W / 2, D / 2
    S = K.shell(W, D, H, side_doors=((-1, SIDE[0], SIDE[1], SIDE[2]), (1, SIDE[0], SIDE[1], SIDE[2])),
                south_doors=[("r5", -5.0, 1.0), ("r6", -2.6, 1.0), ("r7", 2.6, 1.0), ("r8", 5.0, 1.0)])
    M = S["mats"]
    F = S["floor"]
    K.floor_line(F, M["paint"], -X + 0.9, 0.5, X - 0.9, 0.5, w=0.08)
    K.floor_line(F, M["paint"], -X + 0.9, -1.4, X - 0.9, -1.4, w=0.08)
    F.obj()
    for (nm, xc) in (("r1", -5.4), ("r2", -3.6), ("r3", 3.6), ("r4", 5.4)):
        K.north_door(M, xc, Y, 1.1, 2.2, nm, sign_file=sign(nm))
    K.north_door(M, 0.0, Y, 1.6, 2.4, "quarters_b", sign_file=sign("quarters_b"), lamp=False)  # (the stem up to QUARTERS B: bedrooms 09-13)
    blade(M, X, -1, SIDE[1], "washroom")
    blade(M, X, 1, SIDE[1], "lobby")
    for (nm, xc) in (("r5", -5.0), ("r6", -2.6), ("r7", 2.6), ("r8", 5.0)):
        rim_sign(Y, xc, nm, w=0.6)
    # (no wardrobe under the WASHROOM sign any more, the Developer 2026-10-25: the WARDROBE terminal is your bedroom's wardrobe)
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-1.6, Y - 0.4, 0))
    K.copy_prop(plant, "plant_1", (1.6, Y - 0.4, 0))
    K.copy_prop(plant, "plant_2", (6.55, Y - 0.4, 0))
    K.finish("dorm", W, D, H, sconces=S["sconces"])


def upper():
    """QUARTERS B (lounge area "quarters_b"): up the stem from the dorm corridor, bedrooms 09-13 on its north wall, the stem
    back down in the middle of the south rim."""
    W, D, H = 11.0, 4.5, 3.2
    X, Y = W / 2, D / 2
    S = K.shell(W, D, H, south_doors=[("quarters", 0.0, 1.4)])
    M = S["mats"]
    F = S["floor"]
    K.floor_line(F, M["paint"], -X + 0.9, 0.3, X - 0.9, 0.3, w=0.08)
    F.obj()
    for (i, xc) in enumerate((-4.2, -2.1, 0.0, 2.1, 4.2)):
        nm = "r%d" % (i + 9)
        K.north_door(M, xc, Y, 1.1, 2.2, nm, sign_file=sign(nm))
    rim_sign(Y, 0.0, "quarters")
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-5.0, Y - 0.4, 0))
    K.copy_prop(plant, "plant_1", (5.0, Y - 0.4, 0))
    K.finish("upper", W, D, H, sconces=S["sconces"])


def entry():
    W, D, H = 11.0, 5.0, 3.2
    X, Y = W / 2, D / 2
    S = K.shell(W, D, H, side_doors=((-1, SIDE[0], SIDE[1], SIDE[2]),),
                south_doors=[("hall", -2.0, 1.2), ("base", 4.0, 1.2)])
    M = S["mats"]
    F = S["floor"]
    K.floor_line(F, M["paint"], -X + 0.9, 0.5, X - 0.9, 0.5, w=0.08)
    K.floor_line(F, M["paint"], -X + 0.9, -1.4, X - 0.9, -1.4, w=0.08)
    F.obj()
    K.north_door(M, -1.5, Y, 1.2, 2.3, "office", sign_file=sign("office"))
    K.north_door(M, 2.5, Y, 1.2, 2.3, "classroom", sign_file=sign("classroom"))
    blade(M, X, -1, SIDE[1], "lobby")
    for (xc, nm) in ((-2.0, "hall"), (4.0, "base")):  # the south doors' signs over the rim, facing the camera
        rim_sign(Y, xc, nm)
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-4.8, Y - 0.4, 0))
    K.copy_prop(plant, "plant_1", (0.5, Y - 0.4, 0))
    K.copy_prop(plant, "plant_2", (4.9, Y - 0.4, 0))
    K.import_prop("hall-bench", ("x", 1.6), "bench", at=(4.6, 1.1, 0), yaw=90)
    K.finish("entry", W, D, H, sconces=S["sconces"])


{"dorm": dorm, "entry": entry, "upper": upper}[WHICH]()
