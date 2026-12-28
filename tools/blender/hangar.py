"""THE HANGAR in 3D (2026-10-24, the Developer: "hangar id keep similar to the way it was, slightly zoomed out vs other
rooms, mech visible but not truly to scale"). The hub's painting (assets/lounge/hangar.png) rebuilt on the room kit
(tools/blender/roomkit.py), reviewed with GPT: the big open hangar door in the north wall with the apron at dusk beyond, the
TSF and A-12 HANGAR BAY signs either side; the maintenance gantry framing the central service bay (the TSF stands in it in
the game, ~7.2 m tall: deliberately not to scale, scripts/room3d.gd); the side walls lined with crates, tanks and tool carts;
STAND CLEAR, the emblem and A-12 on the floor, the bay's hazard edge; the workbench and the TSF terminal; the entrance:
stairs coming up through the south rim between two lamp posts.

  blender -b --python tools/blender/hangar.py               -> docs/media/hangar/hangar_still.png
  blender -b --python tools/blender/hangar.py -- --export   -> assets/lounge/hangar/hangar.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 16.0, 12.0, 6.5
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "hangar")
DOOR = (-3.0, 3.0, 0.0, 5.4)   # the hangar door: x0, x1, z0, z1
BAY_Y = 3.6                     # the gantry's middle (Blender y); the TSF stands at its south side, 2.4
STAIR_W = 3.0


def build():
    S = K.shell(W, D, H, door_w=STAIR_W, door="none", north_hole=DOOR, view_file=os.path.join(ART, "door_view.png"), view_emit=1.0)
    M = S["mats"]
    F = S["floor"]
    P = M["paint"]
    for sx in (-1, 1):  # the lanes either side of the bay, the bay's edge
        K.floor_line(F, P, sx * 5.2, -4.4, sx * 5.2, Y - 0.6, w=0.1)
        K.floor_line(F, P, sx * 2.2, -4.6, sx * 2.2, -2.4, w=0.1)
    F.quad([(-3.6, BAY_Y - 1.75, 0.005), (3.6, BAY_Y - 1.75, 0.005), (3.6, BAY_Y - 1.45, 0.005), (-3.6, BAY_Y - 1.45, 0.005)], K.band_uv(0, 7.2 / 0.6, K.B_HAZARD), P)
    for sx in (-1, 1):
        F.quad([(sx * 3.6 - 0.15, BAY_Y - 1.45, 0.005), (sx * 3.6 + 0.15, BAY_Y - 1.45, 0.005), (sx * 3.6 + 0.15, Y - 0.05, 0.005), (sx * 3.6 - 0.15, Y - 0.05, 0.005)],
               [(0, K.B_HAZARD[0]), (0, K.B_HAZARD[1]), (4, K.B_HAZARD[1]), (4, K.B_HAZARD[0])], P)
    # the maintenance pad under the bay: darker, the hazard edge in front (GPT's round 2: ground the TSF and gantry)
    F.quad([(-4.7, BAY_Y - 1.75, 0.003), (4.7, BAY_Y - 1.75, 0.003), (4.7, Y, 0.003), (-4.7, Y, 0.003)],
           [(-4.7 / 2.4, (BAY_Y - 1.75) / 2.4), (4.7 / 2.4, (BAY_Y - 1.75) / 2.4), (4.7 / 2.4, Y / 2.4), (-4.7 / 2.4, Y / 2.4)],
           K.mat_file("pad", K.baked_value(K.TEX["floor"], 0.6), rough=0.7))
    dec = lambda x0, y0, x1, y1, f: F.quad([(x0, y0, 0.006), (x1, y0, 0.006), (x1, y1, 0.006), (x0, y1, 0.006)], K.UV1, K.mat_file(f, os.path.join(ART, f + ".png"), alpha=True))
    dec(-2.2, 0.85, 2.2, 1.55, "stand_clear")
    dec(-1.4, -1.6, 1.4, 1.2, "emblem_grey")
    dec(4.0, -1.25, 6.0, -0.45, "a12")
    F.obj()
    Wm = K.Mesh("north_pieces")
    fr = lambda p: K.band_uv(0, 2.0, K.B_FRAME)
    for (xc, f, w, z0, z1) in ((-5.6, "sign_tsf", 1.9, 3.6, 4.75), (5.6, "sign_a12", 1.9, 3.75, 4.75)):
        # (mounted: a gunmetal backing plate bolted to the wall, the sign on its face, and a lamp over it)
        K.box(Wm, xc - w / 2 - 0.08, xc + w / 2 + 0.08, Y - 0.06, Y, z0 - 0.08, z1 + 0.08, {k: (M["trim"], fr) for k in ("s", "e", "w", "top")})
        Wm.quad([(xc - w / 2, Y - 0.065, z0), (xc + w / 2, Y - 0.065, z0), (xc + w / 2, Y - 0.065, z1), (xc - w / 2, Y - 0.065, z1)], K.UV1, K.mat_file(f, os.path.join(ART, f + ".png"), emit=0.12))
        K.box(Wm, xc - 0.35, xc + 0.35, Y - 0.22, Y - 0.06, z1 + 0.1, z1 + 0.18, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr)})
    for x in (-3.55, 3.55):  # the door's lamps and its red warning lights
        K.box(Wm, x - 0.12, x + 0.12, Y - 0.14, Y, 4.0, 4.45, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr)})
        K.box(Wm, x - 0.08, x + 0.08, Y - 0.1, Y, 5.6, 5.76, {"s": (K.mat("warn", color=(0.9, 0.1, 0.08, 1), emit=3.0), lambda p: K.UV1)})
    for x in (-6.8, 6.8):
        K.box(Wm, x - 0.3, x + 0.3, Y - 0.12, Y, 2.6, 2.85, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr)})
    Wm.obj()
    # the stairs: down through the south rim's gap (only their top shows; the treads in trim gunmetal)
    St = K.Mesh("stairs")
    for i in range(7):
        y0 = -Y - K.T - i * 0.3
        z = -(i + 1) * 0.2
        St.quad([(-STAIR_W / 2, y0, z), (STAIR_W / 2, y0, z), (STAIR_W / 2, y0 + 0.3, z), (-STAIR_W / 2, y0 + 0.3, z)], K.band_uv(0, STAIR_W / 1.5, K.B_FRAME), M["trim"])
        St.quad([(-STAIR_W / 2, y0 + 0.3, z), (STAIR_W / 2, y0 + 0.3, z), (STAIR_W / 2, y0 + 0.3, z + 0.2), (-STAIR_W / 2, y0 + 0.3, z + 0.2)], K.band_uv(0, STAIR_W / 1.5, K.B_HAZARD) if i == 0 else K.band_uv(0, STAIR_W / 1.5, K.B_FRAME), M["paint"] if i == 0 else M["trim"])
    St.quad([(-STAIR_W / 2, -Y - K.T, 0), (STAIR_W / 2, -Y - K.T, 0), (STAIR_W / 2, -Y, 0), (-STAIR_W / 2, -Y, 0)], K.band_uv(0, STAIR_W / 1.5, K.B_FRAME), M["trim"])
    St.obj()
    # the props
    K.import_prop("hangar-gantry", ("x", 9.0), "gantry", at=(0, BAY_Y, 0))  # (its crossbeam ~7.5 m: clear of the 6.8 m TSF)
    ca = K.import_prop("hangar-clutter-a", ("x", 1.8), "clutter_a0", at=(-X + 0.55, 3.6, 0), yaw=90)
    cb = K.import_prop("hangar-clutter-b", ("x", 1.8), "clutter_b0", at=(-X + 0.55, 1.5, 0), yaw=90)
    K.copy_prop(ca, "clutter_a1", (-X + 0.55, -0.6, 0), 90)
    K.copy_prop(cb, "clutter_b1", (X - 0.55, 4.0, 0), -90)
    mach = K.import_prop("hangar-machine", ("x", 2.6), "machine_0", at=(X - 0.7, 1.6, 0), yaw=-90)  # (larger service masses)
    K.copy_prop(mach, "machine_1", (-X + 0.7, -2.6, 0), 90)
    K.copy_prop(cb, "clutter_b2", (X - 0.55, -0.4, 0), -90)
    cr = K.import_prop("hall-crates", ("x", 0.9), "crates_0", at=(-4.6, Y - 0.6, 0))
    K.copy_prop(cr, "crates_1", (4.7, Y - 0.6, 0), 180)
    K.import_prop("hangar-workbench", ("x", 2.2), "workbench", at=(4.9, -4.1, 0))
    K.import_prop("hangar-terminal", ("x", 1.0), "tsf_terminal", at=(2.9, 0.1, 0), yaw=-15)
    post = K.import_prop("hangar-stairpost", ("z", 1.4), "stairpost_l", at=(-STAIR_W / 2 - 0.35, -Y + 0.35, 0))
    K.copy_prop(post, "stairpost_r", (STAIR_W / 2 + 0.35, -Y + 0.35, 0))
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-6.9, -4.3, 0))
    K.copy_prop(plant, "plant_1", (6.9, -4.3, 0))
    K.finish("hangar", W, D, H, sconces=S["sconces"], ceiling=160, target=(0, 0.3, 2.4),
             extra_lights=[("AREA", (0, Y + 0.5, 3.0), 300, (0.85, 0.6, 0.75), 6.0), ("POINT", (2.9, 0.4, 1.4), 20, (0.45, 0.6, 1.0), 0.2),
                           ("POINT", (-6.8, Y - 0.6, 2.7), 80, (1.0, 0.75, 0.45), 0.3), ("POINT", (6.8, Y - 0.6, 2.7), 80, (1.0, 0.75, 0.45), 0.3)])


build()
