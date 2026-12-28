"""THE WASHROOM in 3D (2026-10-24, the Developer: "take care with washroom that things are scaled sensibly (no showers for
10 ft tall giants)"). The hub's painting (assets/lounge/washroom.png) rebuilt on the room kit (tools/blender/roomkit.py),
reviewed with GPT, at real adult fixture sizes (the pilot is a short adult, ~1.57 m): the north wall split into four
shower bays on the left (0.9 m wide, 2.0 m partitions, heads at 2.0 m, rails at 1.93 m, curtains part drawn) and three
toilet stalls on the right (2.0 m partitions over a 0.16 m floor gap, 1.84 m doors, 1.5 m deep), a clock between them;
lockers (1.8 m) with a bench on the west wall; the basin counter (0.85 m) and mirror (1.08 to 1.82 m) on the east wall;
a bench across the middle (east-west); cream tile walls with a navy band, a pale tile floor; one south door.

  blender -b --python tools/blender/washroom.py               -> docs/media/washroom/washroom_still.png
  blender -b --python tools/blender/washroom.py -- --export   -> assets/lounge/washroom/washroom.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 8.0, 6.0, 3.2
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "washroom")
IMG = K.IMG
SHOWER_W, SHOWER_D, PART_H = 0.9, 0.95, 2.0
SHOWER_X0 = -3.75                     # the four shower bays: x from -3.75 to -0.15
STALL_W, STALL_D = 1.0, 1.5
STALL_X0 = 0.65                       # the three stalls: x from 0.65 to 3.65
GAP = 0.16                            # the stalls' floor gap


def build():
    S = K.shell(W, D, H, door_w=1.2, wall_file=os.path.join(IMG, "washroom-wall-20261024183820.png"),
                floor_file=os.path.join(IMG, "washroom-floor-20261024184036.png"), floor_rough=0.45)
    M = S["mats"]
    F = S["floor"]
    m_line = K.mat("floor_line", "trims")  # (the trim sheet's navy band: the painting's blue-grey floor lines)
    def blue(x0, y0, x1, y1):
        F.quad([(x0, y0, 0.004), (x1, y0, 0.004), (x1, y1, 0.004), (x0, y1, 0.004)], K.band_uv(0, max(abs(x1 - x0), abs(y1 - y0)) / 1.6, K.B_COLUMN), m_line)
    blue(SHOWER_X0, Y - SHOWER_D - 0.3, -0.15, Y - SHOWER_D - 0.24)     # along the shower fronts
    blue(STALL_X0, Y - STALL_D - 0.3, STALL_X0 + 3 * STALL_W, Y - STALL_D - 0.24)
    blue(2.99, -1.7, 3.05, 1.2)                                         # round the basins
    F.obj()
    P = K.Mesh("cubicles")
    pan = lambda p: [(0, K.B_COLUMN[0]), (0, K.B_COLUMN[1]), (1.2, K.B_COLUMN[1]), (1.2, K.B_COLUMN[0])]
    fr = lambda p: K.band_uv(0, 1.0, K.B_FRAME)
    # the shower bays: navy partitions, a low curb, rails, curtains part drawn, a fixture in each
    m_cur = K.mat_file("curtain", K.baked_value("washroom-curtain-20261024184845.png", 1.12), rough=0.8)
    m_tray = K.mat_file("tray", K.baked_value("washroom-floor-20261024184036.png", 1.35), rough=0.35)  # (no flat colours: the floor tile, lighter)
    m_back = K.mat_file("shower_back", K.baked_value("washroom-wall-20261024183820.png", 1.25), rough=0.4)
    for i in range(5):
        x = SHOWER_X0 + i * SHOWER_W
        K.box(P, x - 0.025, x + 0.025, Y - SHOWER_D, Y, 0, PART_H, {"s": (M["trim"], fr), "e": (M["trim"], pan), "w": (M["trim"], pan), "top": (M["trim"], fr)})
    for i in range(4):
        x0 = SHOWER_X0 + i * SHOWER_W + 0.025
        x1 = x0 + SHOWER_W - 0.05
        K.box(P, x0, x1, Y - SHOWER_D - 0.04, Y - SHOWER_D + 0.04, 0, 0.05, {"s": (M["trim"], fr), "top": (M["trim"], fr)})  # curb
        K.box(P, x0, x1, Y - SHOWER_D - 0.015, Y - SHOWER_D + 0.015, 1.92, 1.95, {"s": (M["trim"], fr), "top": (M["trim"], fr)})  # rail
        cw = 0.32 if i % 2 == 0 else 0.28  # (part drawn: a bunch at one side, the bay well open)
        cx0, cx1 = (x0, x0 + cw) if i % 2 == 0 else (x1 - cw, x1)
        P.quad([(cx0, Y - SHOWER_D, 0.14), (cx1, Y - SHOWER_D, 0.14), (cx1, Y - SHOWER_D, 1.9), (cx0, Y - SHOWER_D, 1.9)], K.UV1, m_cur)
        P.quad([(cx1, Y - SHOWER_D + 0.002, 0.14), (cx0, Y - SHOWER_D + 0.002, 0.14), (cx0, Y - SHOWER_D + 0.002, 1.9), (cx1, Y - SHOWER_D + 0.002, 1.9)], K.UV1, m_cur)
        # each bay a proper cubicle (the Developer 2026-10-25: "need a shower cubicle drawn"): a raised white tray with a
        # drain, a pale tile back panel to the partitions' height, a soap shelf, the curb's front lip
        K.box(P, x0, x1, Y - SHOWER_D + 0.04, Y - 0.02, 0, 0.06, {"top": (m_tray, lambda q: K.UV1), "s": (m_tray, lambda q: K.UV1)})
        K.box(P, (x0 + x1) / 2 - 0.06, (x0 + x1) / 2 + 0.06, Y - SHOWER_D / 2 - 0.06, Y - SHOWER_D / 2 + 0.06, 0.06, 0.064, {"top": (M["trim"], fr)})
        P.quad([(x0, Y - 0.015, 0.06), (x1, Y - 0.015, 0.06), (x1, Y - 0.015, PART_H), (x0, Y - 0.015, PART_H)], [(0, 0), (1.4, 0), (1.4, 3), (0, 3)], m_back)
        K.box(P, x1 - 0.22, x1 - 0.02, Y - 0.14, Y - 0.015, 1.25, 1.28, {"top": (M["trim"], fr), "s": (M["trim"], fr)})
    # the toilet stalls: partitions and fronts over the floor gap, the numbered doors, pilasters
    for i in range(4):
        x = STALL_X0 + i * STALL_W
        K.box(P, x - 0.03, x + 0.03, Y - STALL_D, Y, GAP, PART_H, {"s": (M["trim"], fr), "e": (M["trim"], pan), "w": (M["trim"], pan), "top": (M["trim"], fr)})
        K.box(P, x - 0.035, x + 0.035, Y - STALL_D - 0.03, Y - STALL_D + 0.03, 0, PART_H + 0.02, {"s": (M["trim"], fr), "top": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr)})
    for i in range(3):
        x0 = STALL_X0 + i * STALL_W + 0.035
        x1 = x0 + STALL_W - 0.07
        dw = 0.75
        d0 = x0 + (x1 - x0 - dw) / 2
        for (a, b) in ((x0, d0), (d0 + dw, x1)):  # the front panel either side of the door
            K.box(P, a, b, Y - STALL_D - 0.02, Y - STALL_D + 0.02, GAP, PART_H, {"s": (M["trim"], pan), "top": (M["trim"], fr)})
        K.box(P, d0, d0 + dw, Y - STALL_D - 0.02, Y - STALL_D + 0.02, GAP + 1.84, PART_H, {"s": (M["trim"], pan), "top": (M["trim"], fr)})
        P.quad([(d0, Y - STALL_D - 0.025, GAP), (d0 + dw, Y - STALL_D - 0.025, GAP), (d0 + dw, Y - STALL_D - 0.025, GAP + 1.84), (d0, Y - STALL_D - 0.025, GAP + 1.84)], K.UV1,
               K.mat_file("stall_%d" % (i + 1), os.path.join(ART, "stall_%d.png" % (i + 1))))
    # the clock between the bays, the mirror over the basins
    P.quad([(0.12, Y - 0.01, 2.15), (0.42, Y - 0.01, 2.15), (0.42, Y - 0.01, 2.45), (0.12, Y - 0.01, 2.45)], K.UV1,
           K.mat_file("clock", os.path.join(K.ROOT, "tools", "lobby_art_src", "classroom", "clock.png")))
    P.quad([(X - 0.01, -0.95, 1.08), (X - 0.01, 0.95, 1.08), (X - 0.01, 0.95, 1.82), (X - 0.01, -0.95, 1.82)], K.UV1,
           K.mat_file("mirror", os.path.join(ART, "mirror.png"), rough=0.2))
    P.obj()
    for i in range(4):
        K.import_prop("wash-shower", ("z", 0.95), "shower_%d" % i, at=(SHOWER_X0 + (i + 0.5) * SHOWER_W, Y - 0.1, 1.05)) if i == 0 else \
            K.copy_prop(bpy.data.objects["shower_0"], "shower_%d" % i, (SHOWER_X0 + (i + 0.5) * SHOWER_W, Y - 0.1, 1.05))
    # the lockers against the west wall, facing east (the Developer 2026-10-25: "remove the front facing lockers and make
    # them at the side of the room"; was a freestanding bank across the shower fronts), and only the middle bench
    # ("remove one of the benches")
    K.import_prop("wash-lockers", ("z", 1.8), "lockers", at=(-X + 0.29, 0.3, 0), yaw=90)
    Lc = K.Mesh("locker_lid")  # (Meshy left the bank's top open: from this camera the top is what shows)
    K.box(Lc, -X + 0.02, -X + 0.56, 0.3 - 1.02, 0.3 + 1.02, 1.76, 1.81, {"top": (M["trim"], lambda p: K.band_uv(0, 1.4, K.B_FRAME)),
          "e": (M["trim"], lambda p: K.band_uv(0, .3, K.B_FRAME)), "n": (M["trim"], lambda p: K.band_uv(0, .3, K.B_FRAME)),
          "s": (M["trim"], lambda p: K.band_uv(0, .3, K.B_FRAME))})
    Lc.obj()
    bench = K.import_prop("hall-bench", ("z", 0.44), "bench", at=(1.4, -0.35, 0))
    bench.scale = (1, 1.4, 1)  # (deeper: it read as one thin plank)
    K.import_prop("wash-basins", ("z", 0.85), "basins", at=(X - 0.29, 0.0, 0), yaw=-90)
    plant = K.import_prop("testroom-plant", ("z", 0.9), "plant_0", at=(-3.6, -1.6, 0))
    K.copy_prop(plant, "plant_1", (3.6, -1.6, 0))
    K.finish("washroom", W, D, H, sconces=S["sconces"], ceiling=70)


import bpy
build()
