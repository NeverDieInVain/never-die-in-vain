"""THE BRIEFING ROOM in 3D (2026-10-24, the Developer: "the mission briefing room, hall of heroes - those will be the same
style, just updated assets to your new method, keep them looking the same"). The hub's painting
(assets/lounge/briefing.png) rebuilt on the room kit (tools/blender/roomkit.py): the big mission screen across the north
wall (the painting's own screen art), the unit flag on its stand to its left, the lectern to its right, two rows of four
briefing chairs facing the screen inside the amber floor outline with the winged emblem before them, plants in the
corners, one south door. Props are Meshy models of GPT concept paintings of the painting's own props.

  blender -b --python tools/blender/briefing.py               -> docs/media/briefing/briefing_still.png
  blender -b --python tools/blender/briefing.py -- --export   -> assets/lounge/briefing/briefing.glb
The game's places (seats, the lectern, the door) are in scripts/briefing3d.gd, in the same numbers (Godot x, z = x, -y).
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 9.0, 7.0, 3.2
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "briefing")
CHAIR_X = (-1.65, -0.55, 0.55, 1.65)
CHAIR_Y = (-0.15, -1.5)   # the two rows (Blender y)


def build():
    S = K.shell(W, D, H, door_w=1.2)
    M = S["mats"]
    F = S["floor"]
    # the floor's amber outline round the seating (open to the screen), and one along the walls (the painting's two)
    for sx in (-1, 1):
        K.floor_line(F, M["paint"], sx * 2.75, -2.15, sx * 2.75, 2.55)
        K.floor_line(F, M["paint"], sx * 4.0, -2.3, sx * 4.0, 2.0)
        K.floor_line(F, M["paint"], sx * 4.0, -2.3, sx * 2.95, -2.3)
    K.floor_line(F, M["paint"], -2.75, -2.15, 2.75, -2.15)  # (all north of ~-2.35: the rim hides the floor behind it)
    m_emb = K.mat_file("emblem", os.path.join(ART, "emblem.png"), alpha=True)
    S["decal"](-1.0, 0.75, 1.0, 2.75, m_emb, z=0.006)
    F.obj()
    # the mission screen: a gunmetal frame on the north wall, the painting's screen glowing in it
    Sm = K.Mesh("screen")
    fr = lambda p: K.band_uv(0, 2.0, K.B_FRAME)
    # (the whole wall between the corner pilasters, the Developer 2026-10-25: "briefing screen needs to be way bigger I
    # cant see it, use the whole wall"; was 4.6 x 1.74 m)
    K.box(Sm, -4.0, 4.0, Y - 0.14, Y, 0.86, 3.04, {"s": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr), "top": (M["trim"], fr)})
    m_scr = K.mat_file("mission_screen", os.path.join(ART, "screen.png"), emit=0.9)
    Sm.quad([(-3.86, Y - 0.145, 0.96), (3.86, Y - 0.145, 0.96), (3.86, Y - 0.145, 2.96), (-3.86, Y - 0.145, 2.96)], K.UV1, m_scr)
    K.box(Sm, -0.5, 0.5, Y - 0.2, Y - 0.14, 3.08, 3.14, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr)})  # the strip light above
    Sm.obj()
    # the props
    K.import_prop("briefing-flag", ("z", 2.2), "flag", at=(-3.9, Y - 1.3, 0))  # (out from the wall, clear of the screen's middle)
    K.import_prop("briefing-lectern", ("z", 1.15), "lectern", at=(3.05, Y - 1.05, 0))  # (front-facing, the Developer: "not slanted")
    chair = K.import_prop("briefing-chair", ("z", 0.85), "chair_0", at=(CHAIR_X[0], CHAIR_Y[0], 0), yaw=180)
    n = 1
    for y in CHAIR_Y:
        for x in CHAIR_X:
            if (x, y) != (CHAIR_X[0], CHAIR_Y[0]):
                K.copy_prop(chair, "chair_%d" % n, (x, y, 0), 180)
                n += 1
    plant = K.import_prop("testroom-plant", ("z", 1.0), "plant_0", at=(-3.95, -2.15, 0))
    K.copy_prop(plant, "plant_1", (3.95, -2.15, 0))
    K.copy_prop(plant, "plant_2", (4.0, 1.65, 0))
    K.finish("briefing", W, D, H, sconces=S["sconces"],
             extra_lights=[("AREA", (0, Y - 0.8, 1.9), 70, (0.45, 0.6, 1.0), 3.5)])


build()
