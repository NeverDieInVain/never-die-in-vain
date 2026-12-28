"""THE MAIN LOBBY in 3D (2026-10-24, the Developer's layout: the hub, its north door to the briefing room, south to the
hangar, west to the dorm corridor, east to the entry corridor; "main lobby should contain old lobby stuff, redone in your
workflow / pipeline to match the other rooms ... i.e. a dope looking peepmaster vending machine"). The old hub painting's
amenities (assets/lounge/hub_dressed.png) on the room kit (tools/blender/roomkit.py):
  north wall: the BRIEFING double door between lamp pilasters and plants; the MISSION BOARD (the painting's map board)
  with its console, the MISSION WATCH cabinet at the west end; the ARCHIVE desk, a clock; the PEEPMASTER showpiece in the
  north-east corner. The middle: the mess table with eight chairs on a painted zone. South-west: the sofa corner (sofa,
  armchair, coffee table, the CRT TV turned to the room). South-east: the pool table, the jukebox. West and east: real
  doorways through the side walls (QUARTERS, OFFICES) with blade signs facing the camera. South: the hangar stairs down
  through the rim between two lamp posts.

  blender -b --python tools/blender/lobby.py               -> docs/media/lobby/lobby_still.png
  blender -b --python tools/blender/lobby.py -- --export   -> assets/lounge/lobby/lobby.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 15.0, 11.0, 3.6  # (GPT's review: 14 x 10 was cramped for all this; ~2 m routes round the table, 5 x 4 m for the pool)
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "lobby")
DOOR_N = (-1.0, 1.0, 0.0, 2.4)          # the briefing door through the north wall
SIDE_Y = (0.3, 1.9, 2.3)               # the side doorways: y0, y1, height
TABLE = (0.0, 0.6)                      # the mess table's middle
STAIR_W = 3.0


def build():
    S = K.shell(W, D, H, door_w=STAIR_W, door="none", north_hole=DOOR_N,
                side_doors=((-1, SIDE_Y[0], SIDE_Y[1], SIDE_Y[2]), (1, SIDE_Y[0], SIDE_Y[1], SIDE_Y[2])))
    M = S["mats"]
    F = S["floor"]
    P = M["paint"]
    # the floor: the mess zone, the lanes in from the four doors, the briefing emblem
    for (a, b) in (((-2.9, -1.3), (2.9, -1.3)), ((-2.9, 2.5), (2.9, 2.5)), ((-2.9, -1.3), (-2.9, 2.5)), ((2.9, -1.3), (2.9, 2.5))):
        K.floor_line(F, P, a[0], a[1], b[0], b[1])
    for sx in (-1, 1):
        K.floor_line(F, P, sx * 1.5, -4.2, sx * 1.5, -1.3, w=0.07)               # from the stairs
        K.floor_line(F, P, sx * 1.1, 2.5, sx * 1.1, Y - 0.35, w=0.07)            # to the briefing door
        for yy in (SIDE_Y[0] - 0.1, SIDE_Y[1] + 0.1):                            # from the side doors
            K.floor_line(F, P, sx * (X - 0.05), yy, sx * 2.9, yy, w=0.07)
    # GPT's render review: the exits unmistakable (lit threshold strips running in from each doorway), chevrons on the
    # spurs toward all four exits, one shared zone round the pool table and the jukebox
    for sx in (-1, 1):
        xw = sx * X
        F.quad([(xw, SIDE_Y[0], 0.005), (xw - sx * 0.8, SIDE_Y[0], 0.005), (xw - sx * 0.8, SIDE_Y[1], 0.005), (xw, SIDE_Y[1], 0.005)][::sx],
               [(0, K.B_HAZARD[0]), (2.7, K.B_HAZARD[0]), (2.7, K.B_HAZARD[1]), (0, K.B_HAZARD[1])], P)
    def chevron(cx, cy, dx, dy, s=0.35):
        nx, ny = -dy, dx
        for k in (0.0, 0.32):
            tx, ty = cx + dx * k, cy + dy * k
            K.floor_line(F, P, tx - nx * s - dx * s, ty - ny * s - dy * s, tx, ty, w=0.09)
            K.floor_line(F, P, tx, ty, tx + nx * s - dx * s, ty + ny * s - dy * s, w=0.09)
    chevron(0, 2.75, 0, 1)                       # to the briefing door
    chevron(0, -3.4, 0, -1)                      # to the hangar stairs
    for sx in (-1, 1):
        chevron(sx * 5.6, (SIDE_Y[0] + SIDE_Y[1]) / 2, sx, 0)   # to the side doors
    for (a, b) in (((2.9, -3.55), (7.15, -3.55)), ((2.9, -0.55), (7.15, -0.55)), ((2.9, -3.55), (2.9, -0.55))):
        K.floor_line(F, P, a[0], a[1], b[0], b[1], w=0.07)
    S["decal"](-0.7, 3.0, 0.7, 4.4, K.mat_file("emblem", os.path.join(K.ROOT, "tools", "lobby_art_src", "briefing", "emblem.png"), alpha=True), z=0.006)
    F.obj()
    # the north wall: the briefing door's leaves, its dark beyond, its frame and sign; the boards and signs
    Nw = K.Mesh("north_pieces")
    fr = lambda p: K.band_uv(0, 2.0, K.B_FRAME)
    x0, x1, z0, z1 = DOOR_N
    Nw.quad([(x0, Y + K.T, 0), (x1, Y + K.T, 0), (x1, Y + K.T, z1), (x0, Y + K.T, z1)], K.UV1, K.mat("void_n", color=(0.01, 0.012, 0.02, 1)))
    for (a, b) in ((x0 - 0.14, x0), (x1, x1 + 0.14)):
        K.box(Nw, a, b, Y - 0.08, Y, 0, z1 + 0.14, {k: (M["trim"], fr) for k in ("s", "e", "w", "top")})
    K.box(Nw, x0 - 0.14, x1 + 0.14, Y - 0.08, Y, z1, z1 + 0.14, {"s": (M["trim"], fr), "top": (M["trim"], fr)})
    sign = lambda xc, zc, w, h, f, e=0.0: Nw.quad([(xc - w / 2, Y - 0.012, zc - h / 2), (xc + w / 2, Y - 0.012, zc - h / 2), (xc + w / 2, Y - 0.012, zc + h / 2),
                                                 (xc - w / 2, Y - 0.012, zc + h / 2)], K.UV1, K.mat_file(f, os.path.join(ART, f + ".png"), emit=e))
    sign(0, z1 + 0.42, 2.0, 0.4, "sign_briefing", 0.6)
    K.box(Nw, -5.98, -3.02, Y - 0.06, Y, 1.22, 2.77, {"s": (M["trim"], fr), "top": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr)})
    Nw.quad([(-5.9, Y - 0.065, 1.3), (-3.1, Y - 0.065, 1.3), (-3.1, Y - 0.065, 2.69), (-5.9, Y - 0.065, 2.69)], K.UV1,
            K.mat_file("mission_board", os.path.join(ART, "mission_board.png"), emit=0.12))
    sign(-4.5, 3.03, 2.0, 0.3, "sign_board")
    sign(3.8, 2.95, 1.5, 0.3, "sign_archive")
    sign(-2.4, 1.95, 0.4, 0.58, "poster")
    sign(2.5, 1.95, 0.4, 0.56, "poster2")
    Nw.quad([(5.25, Y - 0.012, 2.55), (5.55, Y - 0.012, 2.55), (5.55, Y - 0.012, 2.85), (5.25, Y - 0.012, 2.85)], K.UV1,
            K.mat_file("clock", os.path.join(K.ROOT, "tools", "lobby_art_src", "classroom", "clock.png")))
    # the blade signs over the side doorways, facing the camera
    for (sx, f) in ((-1, "sign_quarters"), (1, "sign_offices")):
        xa, xb = (-X, -X + 1.05) if sx < 0 else (X - 1.05, X)  # (fixed to the side wall)
        m = K.mat_file(f + "_blade", os.path.join(ART, f + ".png"), emit=0.5)
        K.box(Nw, xa, xb, SIDE_Y[1] + 0.12, SIDE_Y[1] + 0.17, 2.45, 2.65, {"s": (m, lambda p: K.UV1), "n": (m, lambda p: [(1, 0), (0, 0), (0, 1), (1, 1)]),
              "top": (M["trim"], fr), "e" if sx < 0 else "w": (M["trim"], fr)})
    Nw.obj()
    for half in (-1, 1):  # the briefing door's two leaves (they part in the game)
        Lm = K.Mesh("door_N_" + ("L" if half < 0 else "R"))
        a, b = (x0, 0.0) if half < 0 else (0.0, x1)
        yd = Y + K.T * 0.5
        mcd = K.mat_file("door_n_" + ("l" if half < 0 else "r"), os.path.join(K.IMG, "corridor-door-20261024184435.png"), rough=0.7)
        Lm.quad([(a, yd, 0.02), (b, yd, 0.02), (b, yd, z1), (a, yd, z1)], K.UV1, mcd)
        Lm.obj()
    for x in (-1.45, 1.45):  # lamp pilasters either side of the briefing door
        K.pilaster(M, x, Y, H)
    K.stairs_down(M, -STAIR_W / 2, STAIR_W / 2, -Y)
    # the props
    K.import_prop("lobby-mission-watch", ("z", 1.7), "mission_watch", at=(-6.85, Y - 0.38, 0))
    K.import_prop("lobby-board-console", ("x", 1.3), "board_console", at=(-4.5, Y - 0.55, 0))
    K.import_prop("lobby-archive-desk", ("x", 2.2), "archive_desk", at=(3.8, Y - 0.5, 0))
    K.import_prop("lobby-peepmaster", ("z", 1.9), "peepmaster", at=(5.9, Y - 0.62, 0), yaw=-12)  # (just east of the ARCHIVE, facing the room: GPT)
    tx, ty = TABLE
    K.import_prop("lobby-mess-table", ("x", 2.2), "mess_table", at=(tx, ty, 0))
    ch = K.import_prop("lobby-mess-chair", ("z", 0.9), "chair_0", at=(tx - 0.5, ty + 1.45, 0))
    seats = [(tx + 0.5, ty + 1.45, 0), (tx - 0.5, ty - 1.45, 180), (tx + 0.5, ty - 1.45, 180),
             (tx - 1.5, ty + 0.58, 90), (tx - 1.5, ty - 0.58, 90), (tx + 1.5, ty + 0.58, -90), (tx + 1.5, ty - 0.58, -90)]
    for i, (x, y, yaw) in enumerate(seats):
        K.copy_prop(ch, "chair_%d" % (i + 1), (x, y, 0), yaw)
    K.import_prop("testroom-sofa", ("x", 2.0), "sofa", at=(-4.6, -1.6, 0), yaw=-90)
    K.import_prop("testroom-table", ("x", 1.0), "coffee_table", at=(-5.55, -1.6, 0), yaw=90)
    K.import_prop("lobby-armchair", ("x", 0.9), "armchair", at=(-5.55, -2.75, 0), yaw=165)
    K.import_prop("lobby-tv", ("x", 1.1), "tv", at=(-6.65, -1.6, 0), yaw=68)
    K.import_prop("lobby-pool-table", ("x", 2.5), "pool_table", at=(4.6, -2.0, 0))
    K.import_prop("lobby-jukebox", ("z", 1.55), "jukebox", at=(6.6, -1.05, 0), yaw=-50)  # (by the pool table's north-east corner)
    post = K.import_prop("hangar-stairpost", ("z", 1.4), "stairpost_l", at=(-STAIR_W / 2 - 0.35, -Y + 0.35, 0))
    K.copy_prop(post, "stairpost_r", (STAIR_W / 2 + 0.35, -Y + 0.35, 0))
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-1.95, Y - 0.45, 0))
    for i, at in enumerate(((1.95, Y - 0.45, 0), (-7.0, -3.9, 0), (7.05, 2.75, 0), (-7.0, 2.8, 0))):
        K.copy_prop(plant, "plant_%d" % (i + 1), at)
    K.finish("lobby", W, D, H, sconces=S["sconces"] + [(-1.45, Y - 0.7, 2.2), (1.45, Y - 0.7, 2.2)], ceiling=110, target=(0, 0.2, 1.4),
             extra_lights=[("POINT", (5.7, Y - 1.6, 1.3), 40, (0.7, 1.0, 0.75), 0.3), ("POINT", (3.8, Y - 1.2, 1.2), 25, (0.45, 0.6, 1.0), 0.3),
                           ("POINT", (-6.5, -1.5, 1.0), 15, (0.45, 0.6, 1.0), 0.2), ("POINT", (6.2, -1.2, 1.2), 25, (1.0, 0.7, 0.35), 0.2),
                           ("POINT", (-X + 0.6, 1.1, 2.0), 45, (1.0, 0.75, 0.4), 0.3), ("POINT", (X - 0.6, 1.1, 2.0), 45, (1.0, 0.75, 0.4), 0.3)])


build()
