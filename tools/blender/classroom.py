"""THE CLASSROOM in 3D (2026-10-24, the Developer: "do the other simple rooms using the same rule"). The hub's painting
(assets/lounge/hub_classroom_dressed.png) rebuilt on the room kit (tools/blender/roomkit.py), reviewed with GPT: the
enormous dark screen on the north wall (lamps either side), the flag to its left, the lectern to its right with a small gap,
a poster and a clock kept small; four double desks with two chairs each facing the screen; two computer workstations on
each side wall, turned a little toward the room; plants clear of the rim's hidden strip; one south door.

  blender -b --python tools/blender/classroom.py               -> docs/media/classroom/classroom_still.png
  blender -b --python tools/blender/classroom.py -- --export   -> assets/lounge/classroom/classroom.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 9.0, 7.0, 3.2
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "classroom")
DESKS = [(-1.75, 0.75), (1.75, 0.75), (-1.75, -0.95), (1.75, -0.95)]  # (x, y) of each double desk
COMPUTERS = [(-1, 0.95), (-1, -0.75), (1, 0.95), (1, -0.75)]       # (wall side, y)


def build():
    S = K.shell(W, D, H, door_w=1.2)
    M = S["mats"]
    F = S["floor"]
    F.obj()  # (no floor outline: the painting's floor is clean; GPT's round 2: it caged the desks)
    Sm = K.Mesh("north_pieces")
    fr = lambda p: K.band_uv(0, 2.0, K.B_FRAME)
    K.box(Sm, -2.55, 2.55, Y - 0.16, Y, 0.88, 3.02, {"s": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr), "top": (M["trim"], fr)})
    Sm.quad([(-2.38, Y - 0.165, 0.98), (2.38, Y - 0.165, 0.98), (2.38, Y - 0.165, 2.92), (-2.38, Y - 0.165, 2.92)], K.UV1,
            K.mat_file("screen", os.path.join(ART, "screen.png"), emit=0.45))
    for x in (-2.75, 2.75):  # the lamps either side of the screen
        K.box(Sm, x - 0.09, x + 0.09, Y - 0.12, Y, 1.75, 2.1, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr),
              "e": (M["trim"], fr), "w": (M["trim"], fr)})
    Sm.quad([(3.1, Y - 0.01, 2.0), (3.5, Y - 0.01, 2.0), (3.5, Y - 0.01, 2.55), (3.1, Y - 0.01, 2.55)], K.UV1,
            K.mat_file("poster", os.path.join(ART, "poster.png")))
    Sm.quad([(3.62, Y - 0.01, 2.3), (3.9, Y - 0.01, 2.3), (3.9, Y - 0.01, 2.58), (3.62, Y - 0.01, 2.58)], K.UV1,
            K.mat_file("clock", os.path.join(ART, "clock.png")))
    Sm.obj()
    K.import_prop("briefing-flag", ("z", 2.2), "flag", at=(-3.3, Y - 0.8, 0))
    K.import_prop("briefing-lectern", ("z", 1.15), "lectern", at=(2.95, Y - 1.4, 0))  # (out at a teaching spot; front-facing, the Developer 2026-10-25: "not slanted")
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-3.95, -1.95, 0))
    K.copy_prop(plant, "plant_1", (3.95, -1.95, 0))
    K.copy_prop(plant, "plant_2", (4.0, 2.45, 0))
    desk = K.import_prop("class-desk", ("x", 1.4), "desk_0", at=(DESKS[0][0], DESKS[0][1], 0))
    chair = K.import_prop("class-chair", ("z", 0.82), "chair_0", at=(DESKS[0][0] - 0.35, DESKS[0][1] - 0.55, 0), yaw=180)
    n = 0
    for i, (x, y) in enumerate(DESKS):
        if i:
            K.copy_prop(desk, "desk_%d" % i, (x, y, 0))
        for dx in (-0.35, 0.35):
            if n:
                K.copy_prop(chair, "chair_%d" % n, (x + dx, y - 0.55, 0), 180)
            n += 1
    comp = None
    for i, (side, y) in enumerate(COMPUTERS):
        yaw = side * -75  # (facing the wall's opposite way, turned 15 degrees toward the room's south)
        at = (side * (X - 0.62), y, 0)
        if comp is None:
            comp = K.import_prop("class-computer", ("x", 1.0), "computer_0", at=at, yaw=yaw)
        else:
            K.copy_prop(comp, "computer_%d" % i, at, yaw)
    K.finish("classroom", W, D, H, sconces=S["sconces"],
             extra_lights=[("AREA", (0, Y - 0.8, 1.9), 35, (0.45, 0.6, 1.0), 3.5)])


build()
