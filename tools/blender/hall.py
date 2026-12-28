"""THE HALL OF HEROES in 3D (2026-10-24, the Developer: "the mission briefing room, hall of heroes - those will be the same
style, just updated assets to your new method, keep them looking the same"). The hub's painting
(assets/lounge/hall.png) rebuilt on the room kit (tools/blender/roomkit.py): the wall of names across the north wall
under its HALL OF HEROES sign and four little lamps, the two banners either side, the memorial table (wreath, lilies,
candles) along the wall between stacked crates and plants, the bench facing it, two floor lanterns, the double door with a
lantern on each post. A darker, polished floor (candlelight in it). The wall of names is a plain panel ("plaque_field")
the game draws the plaques and names on (scripts/hall3d.gd).

  blender -b --python tools/blender/hall.py               -> docs/media/hall/hall_still.png
  blender -b --python tools/blender/hall.py -- --export   -> assets/lounge/hall/hall.glb
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

W, D, H = 9.0, 5.5, 3.6
X, Y = W / 2, D / 2
ART = os.path.join(K.ROOT, "tools", "lobby_art_src", "hall")
FIELD = (-2.6, 2.6, 1.15, 2.51)  # the wall of names: x0, x1, z0, z1 (the bare wall's 870 x 228 art)
DOOR_W = 1.8


def build():
    S = K.shell(W, D, H, door_w=DOOR_W, double=True, floor_value=0.58, floor_rough=0.4)
    M = S["mats"]
    S["floor"].obj()
    Wm = K.Mesh("names_wall")
    fx0, fx1, fz0, fz1 = FIELD
    fr = lambda p: K.band_uv(0, 2.0, K.B_FRAME)
    for (x0, x1, z0, z1) in ((fx0 - 0.08, fx1 + 0.08, fz0 - 0.08, fz0), (fx0 - 0.08, fx1 + 0.08, fz1, fz1 + 0.08),
                             (fx0 - 0.08, fx0, fz0, fz1), (fx1, fx1 + 0.08, fz0, fz1)):
        K.box(Wm, x0, x1, Y - 0.05, Y, z0, z1, {"s": (M["trim"], fr), "top": (M["trim"], fr)})
    Wm.obj()
    Pf = K.Mesh("plaque_field")  # (the game draws the plaques and the names on it)
    Pf.quad([(fx0, Y - 0.02, fz0), (fx1, Y - 0.02, fz0), (fx1, Y - 0.02, fz1), (fx0, Y - 0.02, fz1)], K.UV1,
            K.mat_file("plaque_field", os.path.join(ART, "wall_bare.png")))
    Pf.obj()
    Sg = K.Mesh("sign")
    K.box(Sg, -1.08, 1.08, Y - 0.06, Y, 2.72, 3.24, {"s": (M["trim"], fr), "top": (M["trim"], fr), "e": (M["trim"], fr), "w": (M["trim"], fr)})
    Sg.quad([(-1.0, Y - 0.065, 2.77), (1.0, Y - 0.065, 2.77), (1.0, Y - 0.065, 3.19), (-1.0, Y - 0.065, 3.19)], K.UV1,
            K.mat_file("sign", os.path.join(ART, "sign.png"), emit=0.15))
    for x in (-2.0, -0.7, 0.7, 2.0):  # the little lamps over the names
        K.box(Sg, x - 0.07, x + 0.07, Y - 0.16, Y, 2.56, 2.66, {"s": (M["lamp"], lambda p: K.UV1), "top": (M["trim"], fr),
              "e": (M["trim"], fr), "w": (M["trim"], fr)})
    Sg.obj()
    Bn = K.Mesh("banners")
    for (xc, file, w) in ((-3.3, "banner_l.png", 1.12), (3.3, "banner_r.png", 1.0)):
        Bn.quad([(xc - w / 2, Y - 0.03, 1.25), (xc + w / 2, Y - 0.03, 1.25), (xc + w / 2, Y - 0.03, 3.3), (xc - w / 2, Y - 0.03, 3.3)], K.UV1,
                K.mat_file("banner_" + file[7], os.path.join(ART, file), alpha=True))
    Bn.obj()
    # the props
    K.import_prop("hall-memorial-table", ("x", 3.0), "memorial_table", at=(0, Y - 0.38, 0))
    cr = K.import_prop("hall-crates", ("x", 0.8), "crates_l", at=(-2.25, Y - 0.38, 0))
    K.copy_prop(cr, "crates_r", (2.25, Y - 0.38, 0))
    cr_r = __import__("bpy").data.objects["crates_r"]
    cr_r.scale = (-1, 1, 1)  # (mirrored: the small crate on the outside both sides)
    plant = K.import_prop("testroom-plant", ("z", 1.05), "plant_l", at=(-3.4, Y - 0.42, 0))
    K.copy_prop(plant, "plant_r", (3.4, Y - 0.42, 0))
    K.import_prop("hall-bench", ("x", 1.9), "bench", at=(0, 0.05, 0))
    lan = K.import_prop("hall-lantern", ("z", 0.6), "lantern_l", at=(-3.7, -1.2, 0))
    K.copy_prop(lan, "lantern_r", (3.7, -1.2, 0))
    for sx in (-1, 1):  # a lantern on each door post
        o = K.copy_prop(lan, "post_lantern_%s" % ("l" if sx < 0 else "r"), (sx * (DOOR_W / 2 + 0.06), -Y - K.T / 2, K.RIM + 0.06))
        o.scale = (0.55, 0.55, 0.55)
    candles = [("POINT", (x, Y - 0.4, 0.95), 18, (1.0, 0.68, 0.32), 0.1) for x in (-0.5, 0.58)]
    lamps = [("SPOT", (x, Y - 0.35, 2.55), 40, (1.0, 0.78, 0.5), 0.05) for x in (-2.0, -0.7, 0.7, 2.0)]
    lanterns = [("POINT", (sx * 3.7, -1.2, 0.4), 25, (1.0, 0.8, 0.5), 0.15) for sx in (-1, 1)]
    K.finish("hall", W, D, H, sconces=S["sconces"], extra_lights=candles + lamps + lanterns, ceiling=35)


build()
