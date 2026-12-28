"""THE C.O.'S OFFICE in 3D (2026-10-24, the Developer: "do the other simple rooms using the same rule"). The hub's painting
(assets/lounge/office_dressed.png) rebuilt on the room kit (tools/blender/roomkit.py), reviewed with GPT: the command
tableau on the north wall (the dusk skyline window between the navy and red flags, the executive desk in front, her chair
behind it, a framed emblem to the right); filing cabinets and a sideboard of books on the west wall; the console with its
monitors on the east wall, turned toward the room; the navy emblem rug; the sofa and coffee table to the south-east, clear
of the rim's hidden strip; one south door.

  blender -b --python tools/blender/office.py               -> docs/media/office/office_still.png
  blender -b --python tools/blender/office.py -- --export   -> assets/lounge/office/office.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 8.0, 6.5, 3.2
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "office")


def build():
    S = K.shell(W, D, H, door_w=1.2)
    M = S["mats"]
    F = S["floor"]
    for (a, b) in (((-2.7, -1.55), (2.7, -1.55)), ((-2.7, -1.55), (-2.7, 2.75)), ((2.7, -1.55), (2.7, 2.75))):
        K.floor_line(F, M["paint"], a[0], a[1], b[0], b[1], w=0.06)
    F.quad([(-1.5, -1.45, 0.006), (1.5, -1.45, 0.006), (1.5, 0.0, 0.006), (-1.5, 0.0, 0.006)], K.UV1,  # (bigger: GPT's round 2)
           K.mat_file("rug", os.path.join(ART, "rug.png"), rough=0.95))
    F.obj()
    Wm = K.Mesh("north_pieces")
    fr = lambda p: K.band_uv(0, 2.0, K.B_FRAME)
    # the window: the painting's dusk skyline, glowing, in a deep gunmetal frame
    K.box(Wm, -2.0, 2.0, Y - 0.12, Y, 1.0, 2.42, {"s": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr), "top": (M["trim"], fr)})
    Wm.quad([(-1.9, Y - 0.125, 1.1), (1.9, Y - 0.125, 1.1), (1.9, Y - 0.125, 2.32), (-1.9, Y - 0.125, 2.32)], K.UV1,
            K.mat_file("window_view", os.path.join(ART, "window_view.png"), emit=1.1))
    K.box(Wm, -0.45, 0.45, Y - 0.18, Y - 0.12, 2.62, 2.7, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr)})
    # the framed emblem
    K.box(Wm, 2.55, 3.25, Y - 0.05, Y, 1.55, 2.25, {"s": (M["trim"], fr), "top": (M["trim"], fr)})
    Wm.quad([(2.6, Y - 0.055, 1.6), (3.2, Y - 0.055, 1.6), (3.2, Y - 0.055, 2.2), (2.6, Y - 0.055, 2.2)], K.UV1,
            K.mat_file("emblem_frame", os.path.join(ART, "emblem_frame.png"), emit=0.1))
    Wm.obj()
    K.import_prop("briefing-flag", ("z", 2.2), "flag_navy", at=(-2.35, Y - 0.7, 0))
    K.import_prop("office-flag-red", ("z", 2.2), "flag_red", at=(2.35, Y - 0.7, 0))
    K.import_prop("office-desk", ("x", 2.4), "desk", at=(0, 1.0, 0))  # (the room's dominant mass, as in the painting)
    K.import_prop("office-chair", ("z", 1.15), "her_chair", at=(0, 2.15, 0))
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_l", at=(-3.35, Y - 0.5, 0))
    K.copy_prop(plant, "plant_r", (3.45, Y - 1.25, 0))
    K.import_prop("office-cabinets", ("x", 0.95), "cabinets", at=(-X + 0.32, 1.35, 0), yaw=90)
    K.import_prop("office-sideboard", ("x", 1.2), "sideboard", at=(-X + 0.22, -0.35, 0), yaw=90)
    K.import_prop("office-console", ("x", 1.6), "console", at=(X - 0.5, 1.05, 0), yaw=-60)  # (turned 30 degrees off the wall toward the room: its screens show)
    K.import_prop("testroom-sofa", ("x", 1.8), "sofa", at=(X - 0.48, -0.85, 0), yaw=-90)
    K.import_prop("testroom-table", ("x", 1.0), "coffee_table", at=(X - 1.55, -0.85, 0), yaw=90)
    K.finish("office", W, D, H, sconces=S["sconces"],
             extra_lights=[("AREA", (0, Y - 0.6, 1.7), 45, (0.75, 0.55, 0.85), 3.0), ("POINT", (X - 0.9, 1.0, 1.6), 30, (0.45, 0.6, 1.0), 0.3)])


build()
