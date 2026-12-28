"""THE BASE'S PROPS, AUTHORED (the Developer 2026-11-30: "a lot of models made in meshy are blurry and mushy and not even
90 degreed ... the TSF gantry doesnt size the TSF properly ... a crap wall pipe texture"; docs/lobby_audit/AUDIT.md).
Each Meshy prop of the base rebuilt square from boxes, cards and plain prisms (tools/blender/authored_lib.py), at the
old prop's footprint and facing so the rooms' layouts stand, its textures (tools/iso/authored_tex.py) at 112 px a metre.

  blender -b --python tools/blender/authored_props.py [-- name ...]   -> assets/iso/props/ap_<prop>.glb

IsoRoom.prop_path takes ap_<prop>.glb where there is one (the PROPS style "authored", the default; "toon" / "classic"
the older sets). Seat heights are IsoRoom.SEAT_Y's: a chair's seat is built at that height.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import authored_lib as A

for n in ("steel", "steel_dark", "olive", "office_grey", "office_green", "navy", "tool_red", "yellow", "rubber", "chrome",
          "pipe", "pipe_red", "beige", "white", "black", "glass_dark", "leather", "fabric_olive", "fabric_navy",
          "fabric_blue", "fabric_tan", "felt", "bronze", "gold", "clay", "soil", "cardboard", "laminate", "wood", "wood_light",
          "wood_red", "tub_wood", "crate", "hazard", "deck", "grille", "locker", "locker_navy", "drawers_grey",
          "drawers_green", "drawers_red", "drawers_wood", "drawers_steel", "books", "books_b", "keys", "panel",
          "panel_olive", "whiteboard", "pool_top", "pingpong_top", "gauges", "ops_board", "water", "mirror", "ext_label",
          "arcade_side", "tile_white"):
    A.reg(n, "ap_" + n)
for n in ("leaves", "flag_jp", "flag_red", "wheel", "valve", "ladder", "papers"):
    A.reg(n, "ap_" + n, alpha=True)
for n in ("crt_green", "crt_amber", "screen_teal", "screen_blue", "arcade_screen", "tv_screen"):
    A.reg(n, "ap_" + n, emit=1.2)
A.reg("granite", "hh_granite")
A.reg("brass", "hh_brass")
A.reg("red", "hh_red")
A.reg("velvet", "hh_velvet")

FIT = "fit"
NOTOP = ("bottom", "top")
P = A.Piece


def pipe_run(p, x, y, z0, z1, r, m, flanges=(), fm="steel_dark"):
    """An upright pipe from z0 to z1, a flange (a wider collar, 5 cm) at each height given: built in lengths, the pipe
    never running through a collar."""
    z = z0
    for f in sorted(flanges):
        p.prism((x, y, z), (x, y, f - 0.025), r, m, caps=False)
        p.prism((x, y, f - 0.025), (x, y, f + 0.025), r + 0.025, fm)
        z = f + 0.025
    p.prism((x, y, z), (x, y, z1), r, m)


# --- the hangar ---------------------------------------------------------------------------------------------------------

def gantry():
    """THE TSF'S GANTRY, built to the machine as it stands in the bay (MechModel at 0.42: 5.7 m across the shoulders,
    7.7 m tall, its body within 2.1 m of the centre line below the shoulders; scripts/iso_audit.gd's slices). Two steel
    towers 8.3 m tall, their inner faces 3.4 m either side of the centre line (the widest of the machine is 3.16), three
    decks each (legs 2.4 m, waist 4.6, shoulders 6.6) with yellow rails on the three outer sides and a ladder up the
    outer face; a bracing arm to the waist and a gangway to the shoulder from each tower, stopping short of the hull; a
    bridge over the head (clear of it by 0.13 m) with the hoist. The old gantry was 7.5 m tall and 2.9 m deep at 11 px a
    metre, and the machine stood through it."""
    p = P("ap_gantry")
    H = 8.3
    decks = (2.4, 4.6, 6.6)
    for sx in (-1, 1):
        x0, x1 = (3.4, 4.6) if sx > 0 else (-4.6, -3.4)
        xin, xout = (x0, x1) if sx > 0 else (x1, x0)
        for lx in (x0, x1 - 0.2):
            for ly in (-1.1, 0.9):
                p.box(lx - 0.1, lx + 0.3, ly - 0.1, ly + 0.3, 0.0, 0.06, "hazard")
                p.box(lx, lx + 0.2, ly, ly + 0.2, 0.06, H, "steel")
        for L in decks + (H,):
            top = L == H
            # the ring of girts between the legs at this level, the deck's plate inside it
            p.box(x0 + 0.2, x1 - 0.2, -1.1, -0.9, L - 0.14, L, "steel_dark", skip=("east", "west"))
            p.box(x0 + 0.2, x1 - 0.2, 0.9, 1.1, L - 0.14, L, "steel_dark", skip=("east", "west"))
            p.box(x0, x0 + 0.2, -0.9, 0.9, L - 0.14, L, "steel_dark", skip=("front", "back"))
            p.box(x1 - 0.2, x1, -0.9, 0.9, L - 0.14, L, "steel_dark", skip=("front", "back"))
            if not top:
                p.box(x0 + 0.2, x1 - 0.2, -0.9, 0.9, L - 0.08, L, "deck", skip=("front", "back", "east", "west"))
                # the rails: front, back and the outer side, between the legs
                r = L + 1.0
                p.box(x0 + 0.2, x1 - 0.2, -1.03, -0.97, r, r + 0.06, "yellow", skip=("east", "west"))
                p.box(x0 + 0.2, x1 - 0.2, 0.97, 1.03, r, r + 0.06, "yellow", skip=("east", "west"))
                xo = xout - 0.13 if sx > 0 else xout + 0.07
                p.box(xo, xo + 0.06, -0.9, 0.9, r, r + 0.06, "yellow", skip=("front", "back"))
        # the ladder up the outer face, modelled (2026-12-01 report "TSF gantries ladders are all distorted, you might
        # need to do this one in code then texture it"; was a cut-out card): two stiles 0.42 m apart standing 0.12 m
        # off the tower, a rung every 0.3 m, a bracket back to the tower at each deck
        def xs(a, b):
            return (min(xout + a * sx, xout + b * sx), max(xout + a * sx, xout + b * sx))
        top = decks[-1] + 1.0
        for y in (-0.24, 0.18):
            p.box(*xs(0.1, 0.16), y, y + 0.06, 0.0, top, "yellow", skip=("bottom",))
        z = 0.3
        while z < top - 0.05:
            p.box(*xs(0.115, 0.145), -0.18, 0.18, z, z + 0.03, "yellow", skip=("front", "back"))
            z += 0.3
        for L in decks:
            for y in (-0.24, 0.18):
                p.box(*xs(0.0, 0.1), y + 0.01, y + 0.05, L - 0.1, L - 0.06, "steel_dark", skip=())
        # the waist's bracing arm, hung under the waist deck's inner girt; its pad short of the hull
        xa0, xa1 = (2.34, xin) if sx > 0 else (xin, -2.34)
        p.box(xa0, xa1, -0.12, 0.12, 4.22, 4.46, "steel", skip=())
        xp0 = 2.24 if sx > 0 else -2.34
        p.box(xp0, xp0 + 0.1, -0.3, 0.3, 4.1, 4.58, "yellow", skip=())
        # the shoulder's gangway, level with the top deck
        xg0, xg1 = (2.8, xin) if sx > 0 else (xin, -2.8)
        p.box(xg0, xg1, -0.45, 0.45, 6.52, 6.6, "deck", skip=())
        for ly in (-0.45, 0.39):
            p.box(xg0, xg1, ly, ly + 0.06, 7.5, 7.56, "yellow", skip=())
            xq = xg0 if sx > 0 else xg1 - 0.06
            p.box(xq, xq + 0.06, ly, ly + 0.06, 6.6, 7.5, "yellow", skip=NOTOP)
    # the bridge over the head: two beams between the towers' inner legs, the hoist's trolley across them
    for ly in (-1.1, 0.9):
        p.box(-3.4, 3.4, ly, ly + 0.2, H - 0.3, H, "steel", skip=("east", "west"))
    p.box(-0.45, 0.45, -1.1, 1.1, H, H + 0.1, "yellow", skip=())
    p.box(-0.2, 0.2, -0.2, 0.2, H - 0.5, H - 0.3, "steel_dark", skip=())  # (the hoist's block, hung between the beams)
    p.box(-0.03, 0.03, -0.03, 0.03, H - 0.3, H, "steel_dark", skip=NOTOP)
    p.export()


def pipes(name, h):
    """The wall's pipes, modelled (the flat "pipes" / "pipes_tall" stickers, the Developer 2026-11-30: "a crap wall pipe
    texture"): three pipes up the wall on steel brackets, collars along them, a red main with a hand wheel. A wall
    piece: the wall's face at y 0."""
    p = P(name)
    n = max(2, int(h // 1.6))
    zs = [h * (i + 0.5) / n for i in range(n)]
    for z in zs:  # the brackets: a bar across behind the pipes, a foot to the wall each end
        p.box(-0.34, 0.34, -0.035, 0.0, z - 0.03, z + 0.03, "steel_dark", skip=("back",))
    fl = [z + 0.35 for z in zs]
    pipe_run(p, -0.2, -0.115, 0.0, h, 0.08, "pipe", fl)
    pipe_run(p, 0.02, -0.095, 0.0, h, 0.06, "pipe_red", fl[:1] + [1.5])
    pipe_run(p, 0.2, -0.085, 0.0, h, 0.05, "pipe", fl)
    # the red main's valve: its stem out from the pipe, the hand wheel on it
    p.box(0.0, 0.04, -0.24, -0.155, 1.15, 1.19, "steel_dark", skip=("back",))
    p.card(0.02, -0.245, 1.05, 0.24, 0.24, "valve", cross=False)
    p.export()


def pipes_run():
    """A short run of pipes along a wall under the ceiling (the flat "pipes" sticker's place): two pipes 1.1 m long on two
    brackets. A wall piece, placed at its height ("y")."""
    p = P("ap_pipes_run")
    for x in (-0.4, 0.34):
        p.box(x, x + 0.06, -0.035, 0.0, -0.16, 0.16, "steel_dark", skip=("back",))
    p.prism((-0.55, -0.105, 0.07), (0.55, -0.105, 0.07), 0.07, "pipe")
    p.prism((-0.55, -0.085, -0.09), (0.55, -0.085, -0.09), 0.05, "pipe_red")
    p.export()


def forklift():
    p = P("ap_forklift")
    # wheels (their axles across y), the chassis between them, the body over them
    for x, r in ((-0.6, 0.27), (0.78, 0.23)):
        for sy in (-1, 1):
            y0, y1 = (0.42, 0.62) if sy > 0 else (-0.62, -0.42)
            p.prism((x, y0, r), (x, y1, r), r, "rubber", seg=10)
    p.box(-0.95, 1.1, -0.4, 0.4, 0.14, 0.56, "steel_dark")
    p.box(-0.95, 0.35, -0.6, 0.6, 0.56, 0.8, "yellow", skip=("east",))
    p.box(0.35, 1.25, -0.6, 0.6, 0.56, 1.05, "yellow")  # (the engine cover and counterweight)
    p.box(1.25, 1.33, -0.5, 0.5, 0.3, 0.9, "steel_dark", skip=("west",))
    p.box(-0.2, 0.3, -0.25, 0.25, 0.8, 0.9, "leather", skip=("bottom",))  # the seat, its back
    p.box(0.22, 0.3, -0.25, 0.25, 0.9, 1.3, "leather", skip=("bottom",))
    p.box(-0.62, -0.56, -0.03, 0.03, 0.8, 1.2, "steel_dark", skip=("bottom",))  # the column, the wheel
    p.box(-0.66, -0.52, -0.16, 0.16, 1.2, 1.24, "rubber", skip=())
    # the overhead guard: four posts, a grating roof
    for x in (-0.9, 0.3):
        for y in (-0.56, 0.5):
            p.box(x, x + 0.06, y, y + 0.06, 0.8 if x < 0 else 1.05, 2.02, "steel_dark", skip=NOTOP)
    p.box(-0.9, 0.36, -0.56, 0.56, 2.02, 2.08, "deck", skip=())
    # the mast, the carriage, the forks
    for y in (-0.38, 0.3):
        p.box(-1.08, -0.98, y, y + 0.08, 0.08, 2.2, "steel_dark")
    p.box(-1.14, -1.08, -0.46, 0.46, 0.28, 0.86, "steel", skip=())
    for y in (-0.34, 0.22):
        p.box(-2.02, -1.14, y, y + 0.12, 0.05, 0.1, "steel", skip=("east",))
        p.box(-1.14, -1.08, y, y + 0.12, 0.05, 0.28, "steel", skip=("top",))
    p.box(1.0, 1.2, -0.1, 0.1, 1.05, 1.13, "hazard", skip=("bottom",))  # (the beacon's base)
    p.export()


def simpod():
    """A simulator pod: a black capsule on a steel plinth, a dark canopy over the seat, a hazard band, a step up, the
    umbilical's trunk behind. Its hatch faces the front."""
    p = P("ap_simpod")
    p.box(-0.92, 0.92, -0.78, 0.78, 0.0, 0.22, "steel_dark")
    p.box(-0.5, 0.5, -1.05, -0.78, 0.0, 0.12, "deck", skip=("bottom", "back"))
    p.box(-0.8, 0.8, -0.66, 0.66, 0.22, 1.0, "black", skip=NOTOP)
    p.box(-0.8, 0.8, -0.66, 0.66, 1.0, 1.12, "hazard", skip=NOTOP)
    p.box(-0.72, 0.72, -0.58, 0.58, 1.12, 2.05, "black", skip=NOTOP,
          faces={"front": ("glass_dark")})
    p.box(-0.8, 0.8, -0.66, 0.66, 2.05, 2.17, "steel", skip=())
    p.box(-0.3, 0.3, -0.3, 0.3, 2.17, 2.3, "steel_dark")
    p.box(0.82, 0.9, -0.2, 0.2, 0.4, 0.9, "steel", skip=("west",), faces={"east": ("panel", FIT)})
    p.box(-0.25, 0.25, 0.66, 0.78, 0.22, 1.6, "steel_dark", skip=("front", "bottom"))  # (the trunk up its back)
    p.export()


def hangar_machine():
    """The ground power unit: an olive housing on a steel skid, its panel and grille on the front, a stack, the cable
    reel at its east end."""
    p = P("ap_hangar_machine")
    p.box(-1.3, 1.3, -0.6, 0.6, 0.0, 0.12, "steel_dark")
    p.box(-1.25, 0.55, -0.55, 0.55, 0.12, 1.1, "olive", skip=NOTOP)
    p.box(-1.25, 0.55, -0.55, 0.55, 1.1, 1.16, "steel_dark", skip=())
    p.box(-1.15, -0.45, -0.58, -0.55, 0.45, 0.9, "olive", skip=("back",), faces={"front": ("panel_olive", FIT)})
    p.box(-0.3, 0.45, -0.58, -0.55, 0.3, 0.95, "olive", skip=("back",), faces={"front": "grille"})
    p.prism((-0.9, 0.2, 1.16), (-0.9, 0.2, 1.3), 0.09, "steel_dark")
    # the reel: its drum across y between two flanges, on a frame
    p.box(0.6, 1.25, -0.5, -0.42, 0.12, 0.7, "steel", skip=("bottom",))
    p.box(0.6, 1.25, 0.42, 0.5, 0.12, 0.7, "steel", skip=("bottom",))
    p.prism((0.92, -0.42, 0.62), (0.92, -0.36, 0.62), 0.42, "steel_dark", seg=10)
    p.prism((0.92, -0.36, 0.62), (0.92, 0.36, 0.62), 0.3, "rubber", seg=10, caps=False)
    p.prism((0.92, 0.36, 0.62), (0.92, 0.42, 0.62), 0.42, "steel_dark", seg=10)
    p.export()


def crate(p, x0, x1, y0, y1, z0, z1, m="crate", lid="steel_dark"):
    p.box(x0, x1, y0, y1, z0, z1 - 0.04, m, skip=NOTOP)
    p.box(x0 - 0.015, x1 + 0.015, y0 - 0.015, y1 + 0.015, z1 - 0.04, z1, lid, skip=())


def drum(p, x, y, z0, m="yellow", h=0.88, r=0.29):
    p.prism((x, y, z0), (x, y, z0 + 0.04), r + 0.012, "steel_dark", seg=10)
    p.prism((x, y, z0 + 0.04), (x, y, z0 + h - 0.04), r, m, seg=10, caps=False)
    p.prism((x, y, z0 + h - 0.04), (x, y, z0 + h), r + 0.012, "steel_dark", seg=10)


def crates():
    p = P("ap_crates")
    crate(p, -0.64, 0.1, -0.3, 0.3, 0.0, 0.5)
    crate(p, 0.14, 0.64, -0.28, 0.24, 0.0, 0.4, "olive")
    crate(p, -0.5, -0.02, -0.24, 0.22, 0.5, 0.92, "olive")
    p.export()


def drums():
    p = P("ap_drums")
    drum(p, -0.2, 0.12, 0.0)
    drum(p, 0.22, -0.12, 0.0, "steel")
    p.export()


def clutter_a():
    """Stores: a pallet's worth of cases and a gas bottle in its stand."""
    p = P("ap_clutter_a")
    crate(p, -0.6, 0.2, -0.6, 0.1, 0.0, 0.6, "steel")
    crate(p, -0.55, 0.05, 0.14, 0.6, 0.0, 0.45, "olive")
    crate(p, -0.5, 0.1, -0.5, 0.0, 0.6, 1.0, "olive")
    crate(p, 0.24, 0.6, -0.6, -0.2, 0.0, 0.5, "tool_red", "steel")
    p.prism((0.4, 0.3, 0.0), (0.4, 0.3, 0.06), 0.2, "steel_dark")
    p.prism((0.4, 0.3, 0.06), (0.4, 0.3, 1.3), 0.14, "pipe", caps=False)
    p.prism((0.4, 0.3, 1.3), (0.4, 0.3, 1.42), 0.08, "steel_dark")
    p.prism((0.4, 0.3, 1.42), (0.4, 0.3, 1.52), 0.1, "pipe_red")
    p.export()


def clutter_b():
    """Stores on a pallet: cases two high, a drum."""
    p = P("ap_clutter_b")
    for y in (-0.5, -0.05, 0.4):
        p.box(-1.05, 1.05, y, y + 0.1, 0.0, 0.1, "wood_light")
    p.box(-1.05, 1.05, -0.5, 0.5, 0.1, 0.13, "wood_light", skip=())
    crate(p, -1.0, -0.2, -0.45, 0.2, 0.13, 0.6, "olive")
    crate(p, -0.95, -0.3, -0.4, 0.1, 0.6, 1.0, "steel")
    crate(p, -0.14, 0.44, -0.45, 0.05, 0.13, 0.55, "tool_red", "steel")
    crate(p, -0.1, 0.4, -0.4, 0.0, 0.55, 0.9, "olive")
    drum(p, 0.74, 0.12, 0.13, "steel_dark")
    p.export()


def workbench():
    """The fitters' bench: a steel frame, a wooden top, drawers, a back board with shelves, a red tool box and a vice."""
    p = P("ap_workbench")
    for x in (-0.94, 0.86):
        for y in (-0.5, 0.42):
            p.box(x, x + 0.08, y, y + 0.08, 0.0, 0.82, "steel_dark", skip=NOTOP)
    p.box(-0.86, -0.1, -0.44, 0.42, 0.3, 0.82, "steel", skip=NOTOP, faces={"front": ("drawers_steel", FIT)})
    p.box(-0.94, 0.94, -0.5, 0.5, 0.82, 0.9, "wood", skip=())
    p.box(-0.94, 0.94, 0.42, 0.5, 0.9, 1.4, "steel_dark", skip=("bottom",))
    p.box(-0.9, 0.9, 0.2, 0.42, 1.12, 1.15, "steel", skip=("back",))
    p.box(-0.8, -0.4, 0.22, 0.4, 1.15, 1.32, "tool_red", skip=("bottom",))
    p.box(0.2, 0.7, -0.3, 0.05, 0.9, 1.08, "tool_red", skip=("bottom",))
    p.box(0.26, 0.64, -0.24, -0.01, 1.08, 1.12, "steel_dark")
    p.box(-0.75, -0.55, -0.48, -0.3, 0.9, 1.02, "steel", skip=("bottom",))  # the vice: its body, its jaw
    p.box(-0.72, -0.58, -0.56, -0.48, 0.94, 1.06, "steel_dark", skip=("back",))
    p.export()


def toolchest():
    p = P("ap_toolchest")
    for x in (-0.66, 0.56):
        for y in (-0.3, 0.2):
            p.box(x, x + 0.1, y, y + 0.1, 0.0, 0.1, "rubber", skip=NOTOP)
    p.box(-0.7, 0.7, -0.34, 0.34, 0.1, 0.94, "tool_red", skip=NOTOP, faces={"front": ("drawers_red", FIT)})
    p.box(-0.72, 0.72, -0.36, 0.36, 0.94, 0.98, "steel", skip=())
    p.box(-0.4, -0.05, -0.15, 0.1, 0.98, 1.06, "black", skip=("bottom",))
    p.export()


def hangar_terminal():
    """The TSF TERMINAL: a steel pedestal, its screen housing on top, the keys on a shelf before it."""
    p = P("ap_hangar_terminal")
    p.box(-0.6, 0.6, -0.5, 0.5, 0.0, 0.1, "steel_dark")
    p.box(-0.55, 0.55, -0.3, 0.45, 0.1, 0.85, "navy", skip=NOTOP)
    p.box(-0.6, 0.6, -0.5, 0.5, 0.85, 0.9, "steel", skip=())
    p.box(-0.5, 0.5, -0.46, -0.16, 0.9, 0.93, "steel_dark", skip=("bottom",), faces={"top": ("keys", FIT)})
    p.box(-0.55, 0.55, -0.1, 0.45, 0.9, 1.4, "navy", skip=("bottom",), faces={"front": ("screen_teal", FIT)})
    p.export()


def crt(p, x, y, z, w=0.4, face="screen_teal", body="beige", yaw=0):
    """A CRT monitor, its screen to the front: a foot, the tube's box, the picture set in its face."""
    d = w * 0.95
    p.box(x - w * 0.3, x + w * 0.3, y - d * 0.25, y + d * 0.25, z, z + 0.04, body)
    p.box(x - w / 2, x + w / 2, y - d / 2, y + d / 2, z + 0.04, z + 0.04 + w * 0.82, body, skip=("bottom", "front"))
    b = w * 0.07
    z0, z1 = z + 0.04, z + 0.04 + w * 0.82
    # the bezel round the picture, the picture itself (all in the face's plane, side by side)
    p.box(x - w / 2, x + w / 2, y - d / 2, y - d / 2 + 0.001, z0, z0 + b, body, skip=("back", "top", "bottom", "east", "west"))
    p.box(x - w / 2, x + w / 2, y - d / 2, y - d / 2 + 0.001, z1 - b, z1, body, skip=("back", "top", "bottom", "east", "west"))
    p.box(x - w / 2, x - w / 2 + b, y - d / 2, y - d / 2 + 0.001, z0 + b, z1 - b, body, skip=("back", "top", "bottom", "east", "west"))
    p.box(x + w / 2 - b, x + w / 2, y - d / 2, y - d / 2 + 0.001, z0 + b, z1 - b, body, skip=("back", "top", "bottom", "east", "west"))
    p.quad([(x - w / 2 + b, y - d / 2, z0 + b), (x + w / 2 - b, y - d / 2, z0 + b), (x + w / 2 - b, y - d / 2, z1 - b), (x - w / 2 + b, y - d / 2, z1 - b)], face)


def keyboard(p, x, y, z, w=0.4):
    p.box(x - w / 2, x + w / 2, y - 0.075, y + 0.075, z, z + 0.025, "beige", faces={"top": ("keys", FIT)})


def desk(p, w, d, h, top="laminate", body="office_grey", front="drawers_grey", ped=0.42, both=False, t=0.05):
    """A pedestal desk: a top, a drawer pedestal at the east end (both: one each end), a leg panel at the other, a
    modesty board behind the knees."""
    p.box(-w / 2, w / 2, -d / 2, d / 2, h - t, h, top, skip=())
    p.box(w / 2 - ped, w / 2 - 0.02, -d / 2 + 0.03, d / 2 - 0.03, 0.0, h - t, body, skip=NOTOP, faces={"front": (front, FIT)})
    if both:
        p.box(-w / 2 + 0.02, -w / 2 + ped, -d / 2 + 0.03, d / 2 - 0.03, 0.0, h - t, body, skip=NOTOP, faces={"front": (front, FIT)})
        p.box(-w / 2 + ped, w / 2 - ped, d / 2 - 0.07, d / 2 - 0.04, 0.2, h - t, body, skip=("top", "east", "west"))
    else:
        p.box(-w / 2 + 0.02, -w / 2 + 0.06, -d / 2 + 0.03, d / 2 - 0.03, 0.0, h - t, body, skip=NOTOP)
        p.box(-w / 2 + 0.06, w / 2 - ped, d / 2 - 0.07, d / 2 - 0.04, 0.2, h - t, body, skip=("top", "east", "west"))


def terminal_desk():
    """The simulators' control desk: a steel desk, three monitors, the keys."""
    p = P("ap_terminal_desk")
    desk(p, 2.0, 0.9, 0.76, "laminate", "steel", "drawers_steel", both=True)
    for x, f in ((-0.6, "screen_teal"), (0.0, "crt_green"), (0.6, "screen_teal")):
        crt(p, x, 0.15, 0.76, 0.46, f)
    keyboard(p, 0.0, -0.28, 0.76, 0.44)
    p.box(-0.75, -0.45, -0.36, -0.14, 0.76, 0.78, "white", skip=("bottom",))  # (a stack of forms)
    p.export()


def legs(p, w, d, z0, z1, t=0.05, m="steel_dark", inset=0.0):
    """Four square legs at the corners of a w x d footprint."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0 = sx * (w / 2 - inset) - (t if sx > 0 else 0.0)
            y0 = sy * (d / 2 - inset) - (t if sy > 0 else 0.0)
            p.box(x0, x0 + t, y0, y0 + t, z0, z1, m, skip=NOTOP)


# --- the washroom ---------------------------------------------------------------------------------------------------------

def toilets():
    """Three stalls: grey partitions on steel feet, a door to each, the pans and cisterns inside (seen over the top)."""
    p = P("ap_toilets")
    W = 1.08
    xs = [-1.5 * W - 0.02, -0.5 * W - 0.02, 0.5 * W - 0.02, 1.5 * W - 0.02]
    for x in xs:  # the dividers, each on two feet
        p.box(x, x + 0.04, -0.9, 0.95, 0.15, 2.0, "office_grey", skip=())
        for y in (-0.86, 0.87):
            p.box(x, x + 0.04, y, y + 0.04, 0.0, 0.15, "steel_dark", skip=NOTOP)
    p.box(xs[0] + 0.04, xs[3], 0.95, 0.99, 0.15, 2.0, "office_grey", skip=("east", "west"))
    for i in range(3):
        x0, x1 = xs[i] + 0.04, xs[i + 1]
        p.box(x0 + 0.03, x1 - 0.03, -0.94, -0.9, 0.2, 1.9, "office_green", skip=())  # the door
        p.box(x1 - 0.14, x1 - 0.1, -0.97, -0.94, 1.0, 1.08, "chrome", skip=("back",))
        cx = (x0 + x1) / 2
        p.box(cx - 0.19, cx + 0.19, 0.25, 0.75, 0.0, 0.4, "white")  # the pan, its seat, the cistern
        p.box(cx - 0.21, cx + 0.21, 0.23, 0.77, 0.4, 0.43, "black", skip=())
        p.box(cx - 0.2, cx + 0.2, 0.77, 0.95, 0.43, 0.85, "white", skip=("back",))
    p.box(xs[0], xs[3] + 0.04, -0.96, -0.9, 2.0, 2.05, "steel_dark", skip=())  # the head rail over the doors
    p.export()


def lockers():
    """Six steel lockers in a bank on a plinth: each door its vents, handle and label."""
    p = P("ap_lockers")
    W, D, n = 2.7, 0.6, 6
    p.box(-W / 2 + 0.03, W / 2 - 0.03, -D / 2 + 0.03, D / 2, 0.0, 0.1, "steel_dark", skip=NOTOP)
    p.box(-W / 2, W / 2, -D / 2, D / 2, 0.1, 1.9, "office_grey", skip=("front",))
    dw = W / n
    for i in range(n):
        x0 = -W / 2 + i * dw
        p.quad([(x0, -D / 2, 0.1), (x0 + dw, -D / 2, 0.1), (x0 + dw, -D / 2, 1.9), (x0, -D / 2, 1.9)], "locker")
    p.export()


def basin(p, x, y, z):
    """A basin stood on the counter: a white rim round a bowl of water, a tap behind."""
    w, d, h, r = 0.5, 0.36, 0.1, 0.04
    p.box(x - w / 2, x + w / 2, y - d / 2, y - d / 2 + r, z, z + h, "white", skip=("bottom",))
    p.box(x - w / 2, x + w / 2, y + d / 2 - r, y + d / 2, z, z + h, "white", skip=("bottom",))
    p.box(x - w / 2, x - w / 2 + r, y - d / 2 + r, y + d / 2 - r, z, z + h, "white", skip=("bottom", "front", "back"))
    p.box(x + w / 2 - r, x + w / 2, y - d / 2 + r, y + d / 2 - r, z, z + h, "white", skip=("bottom", "front", "back"))
    p.box(x - w / 2 + r, x + w / 2 - r, y - d / 2 + r, y + d / 2 - r, z, z + 0.03, "water", skip=("bottom", "front", "back", "east", "west"))
    p.box(x - 0.02, x + 0.02, y + d / 2 + 0.02, y + d / 2 + 0.06, z, z + 0.14, "chrome", skip=("bottom", "top"))
    p.box(x - 0.02, x + 0.02, y + d / 2 - 0.1, y + d / 2 + 0.06, z + 0.14, z + 0.18, "chrome", skip=())


def basins():
    p = P("ap_basins")
    p.box(-1.25, 1.25, -0.3, 0.4, 0.0, 0.8, "office_grey", skip=NOTOP)
    p.box(-1.27, 1.27, -0.34, 0.42, 0.8, 0.85, "black", skip=())
    for x in (-0.8, 0.0, 0.8):
        basin(p, x, -0.06, 0.85)
    p.export()


def shower():
    """A shower's place: the riser and head on the wall behind, the valve (its stall's partitions are the room's own
    dividers, divider() below; the white slab this had to its east, half a stall from the next divider, taken off
    2026-12-01)."""
    p = P("ap_shower")
    p.prism((-0.1, 0.44, 0.95), (-0.1, 0.44, 2.02), 0.025, "chrome", caps=False)
    p.box(-0.125, -0.075, 0.2, 0.465, 2.02, 2.06, "chrome", skip=())
    p.box(-0.2, 0.0, 0.08, 0.2, 1.98, 2.06, "chrome", skip=())
    p.box(-0.15, -0.05, 0.4, 0.5, 1.05, 1.15, "chrome", skip=("back",))
    p.export()


def divider():
    """A shower stall's partition (2026-12-01 report "wall dividers in showers are low quality"; was the kit's plain
    slab, assets/iso/kit/divider.glb): 1.3 m out from the wall (its origin on the wall's face, running out along -y),
    a tiled panel held off the floor on chrome feet, a chrome channel up the wall, a chrome post down its front edge and
    a capping rail over it."""
    p = P("ap_divider")
    p.box(-0.025, 0.025, -1.27, -0.03, 0.14, 2.04, "tile_white", skip=())
    p.box(-0.035, 0.035, -0.03, 0.0, 0.0, 2.1, "chrome", skip=("bottom", "back"))
    p.box(-0.04, 0.04, -1.32, -1.27, 0.0, 2.12, "chrome", skip=("bottom",))
    p.box(-0.04, 0.04, -1.32, 0.0, 2.04, 2.12, "chrome", skip=("back",))
    for y in (-0.9, -0.4):
        p.box(-0.02, 0.02, y, y + 0.04, 0.0, 0.14, "chrome", skip=NOTOP)
    p.box(-0.05, 0.05, -1.33, -1.26, 0.0, 0.02, "steel_dark", skip=("bottom",))
    p.export()


def bench():
    """A changing bench (seat 0.45 m): three slats on two steel frames."""
    p = P("ap_bench")
    for y in (-0.19, -0.055, 0.08):
        p.box(-1.05, 1.05, y, y + 0.11, 0.41, 0.45, "wood_light", skip=())
    for x in (-0.85, 0.79):
        p.box(x, x + 0.06, -0.19, 0.19, 0.37, 0.41, "steel_dark", skip=("top",))
        for y in (-0.19, 0.13):
            p.box(x, x + 0.06, y, y + 0.06, 0.0, 0.37, "steel_dark", skip=NOTOP)
    p.export()


def bin_():
    p = P("ap_bin")
    p.prism((0, 0, 0.0), (0, 0, 0.5), 0.17, "steel_dark", caps=False)
    p.prism((0, 0, 0.5), (0, 0, 0.54), 0.19, "steel")
    p.export()


def plant():
    """A potted plant: a clay planter, the soil, broad leaves (cut-out cards crossed)."""
    p = P("ap_plant")
    p.box(-0.24, 0.24, -0.24, 0.24, 0.0, 0.34, "clay", skip=NOTOP)
    p.box(-0.27, 0.27, -0.27, 0.27, 0.34, 0.4, "clay", skip=("top",))
    R = 0.05
    p.box(-0.27, 0.27, -0.27, -0.27 + R, 0.4, 0.42, "clay", skip=("bottom",))
    p.box(-0.27, 0.27, 0.27 - R, 0.27, 0.4, 0.42, "clay", skip=("bottom",))
    p.box(-0.27, -0.27 + R, -0.27 + R, 0.27 - R, 0.4, 0.42, "clay", skip=("bottom", "front", "back"))
    p.box(0.27 - R, 0.27, -0.27 + R, 0.27 - R, 0.4, 0.42, "clay", skip=("bottom", "front", "back"))
    p.box(-0.27 + R, 0.27 - R, -0.27 + R, 0.27 - R, 0.4, 0.41, "soil", skip=("bottom", "front", "back", "east", "west"))
    # (GPT's look-over 2026-11-30: "needs more foliage and greater height": three crossed pairs, the tallest 0.95 m)
    p.card(0.0, 0.0, 0.41, 0.84, 0.95, "leaves")
    p.card(-0.1, 0.08, 0.41, 0.62, 0.7, "leaves")
    p.card(0.11, -0.09, 0.41, 0.56, 0.6, "leaves")
    p.export()


# --- the rec room ---------------------------------------------------------------------------------------------------------

def lsofa():
    """The L sofa (the layout's seats and footprint: three places along its long back side facing the front, one on its
    east leg facing west; seats 0.42 m up): olive cloth, each cushion its own block, on dark feet."""
    p = P("ap_lsofa")
    F = "fabric_olive"
    # the long part: x -1.37..1.37, y 0.14..1.09, its back along the north; the leg: x 0.34..1.37, y -1.09..0.14
    p.box(-1.32, 1.32, 0.19, 1.04, 0.0, 0.1, "black", skip=NOTOP)
    p.box(0.39, 1.32, -1.04, 0.19, 0.0, 0.1, "black", skip=NOTOP + ("back",))
    # (GPT's look-over 2026-11-30: "a giant rectangular slab with no readable cushions or arms": a darker frame, each
    # seat cushion and back cushion its own lighter block with a gap to the next, the arms lower than the back)
    C = "fabric_tan"
    p.box(-1.17, 1.17, 0.14, 0.89, 0.1, 0.3, F, skip=NOTOP)  # the long part's seat frame, its cushions on it
    for i in range(3):
        x0 = -1.17 + i * 0.67
        p.box(x0 + 0.025, x0 + 0.645, 0.16, 0.87, 0.3, 0.42, C, skip=("bottom",))
        p.box(x0 + 0.025, x0 + 0.645, 0.75, 0.89, 0.42, 0.7, C, skip=("bottom", "back"))
    p.box(0.86, 1.15, 0.16, 0.87, 0.3, 0.42, C, skip=("bottom",))  # (the corner's seat cushion)
    p.box(-1.37, -1.17, 0.14, 1.09, 0.1, 0.56, F, skip=("bottom",))  # the west arm
    p.box(-1.17, 1.37, 0.89, 1.09, 0.1, 0.74, F, skip=("bottom",))  # the long back
    p.box(1.17, 1.37, -1.09, 0.89, 0.1, 0.74, F, skip=("bottom",))  # the leg's back, along the east
    p.box(0.34, 1.17, -0.89, 0.14, 0.1, 0.3, F, skip=NOTOP)  # the leg's seat frame
    for i in range(2):
        y0 = -0.89 + i * 0.52
        p.box(0.36, 1.15, y0 + 0.02, y0 + 0.5, 0.3, 0.42, C, skip=("bottom",))
        p.box(1.03, 1.17, y0 + 0.02, y0 + 0.5, 0.42, 0.7, C, skip=("bottom", "east"))
    p.box(0.34, 1.17, -1.09, -0.89, 0.1, 0.56, F, skip=("bottom",))  # the leg's end arm
    p.export()


def ball(p, x, y, z, m):
    """A pool ball: a small eight-sided prism (2.9 cm across), reads as a ball at the base's scale."""
    p.prism((x, y, z), (x, y, z + 0.05), 0.029, m)


def pool_table():
    p = P("ap_pool_table")
    W, D = 1.3, 0.72
    legs(p, 2 * W, 2 * D, 0.0, 0.36, 0.14, "wood", inset=0.1)
    p.box(-W, W, -D, D, 0.36, 0.56, "wood_red", skip=NOTOP)
    R = 0.1
    p.box(-W, W, -D, -D + R, 0.56, 0.66, "wood", skip=("bottom",))
    p.box(-W, W, D - R, D, 0.56, 0.66, "wood", skip=("bottom",))
    p.box(-W, -W + R, -D + R, D - R, 0.56, 0.66, "wood", skip=("bottom", "front", "back"))
    p.box(W - R, W, -D + R, D - R, 0.56, 0.66, "wood", skip=("bottom", "front", "back"))
    p.box(-W + R, W - R, -D + R, D - R, 0.56, 0.61, "felt", skip=("bottom", "front", "back", "east", "west"), faces={"top": ("pool_top", FIT)})
    # the rack: five rows of balls at the foot, the cue ball at the head, a cue laid on the cloth
    cols = ["yellow", "tool_red", "fabric_blue", "black", "office_green", "tool_red", "yellow", "fabric_navy", "tool_red", "yellow",
            "fabric_blue", "office_green", "yellow", "tool_red", "fabric_navy"]
    k = 0
    for row in range(5):
        for j in range(row + 1):
            ball(p, 0.55 + row * 0.062, (j - row / 2.0) * 0.066, 0.61, cols[k])
            k += 1
    ball(p, -0.7, 0.0, 0.61, "white")
    p.box(-0.95, 0.15, -0.42, -0.4, 0.61, 0.63, "wood_light", skip=("bottom",))
    p.export()


def pingpong():
    p = P("ap_pingpong")
    legs(p, 2.0, 1.2, 0.0, 0.7, 0.05, "steel_dark")
    p.box(-1.1, 1.1, -0.7, 0.7, 0.7, 0.74, "felt", skip=(), faces={"top": ("pingpong_top", FIT), "bottom": "steel_dark"})
    p.box(-0.01, 0.01, -0.7, 0.7, 0.74, 0.9, "grille", skip=("bottom",))
    for y in (-0.72, 0.7):
        p.box(-0.02, 0.02, y, y + 0.02, 0.74, 0.92, "steel_dark", skip=("bottom",))
    for x, y in ((-0.75, 0.3), (0.7, -0.35)):  # a paddle each end: the red blade, its handle; a ball
        p.box(x - 0.08, x + 0.08, y - 0.08, y + 0.08, 0.74, 0.755, "tool_red", skip=("bottom",))
        p.box(x - 0.015, x + 0.015, y - 0.18, y - 0.08, 0.74, 0.755, "wood_light", skip=("bottom", "back"))
    p.prism((-0.4, -0.2, 0.74), (-0.4, -0.2, 0.775), 0.02, "white")
    p.export()


def square_table():
    """The card table: a baize top in a wooden edge."""
    p = P("ap_square_table")
    W = 0.62
    legs(p, 2 * W, 2 * W, 0.0, 0.72, 0.07, "wood", inset=0.04)
    R = 0.08
    p.box(-W, W, -W, -W + R, 0.72, 0.78, "wood", skip=())
    p.box(-W, W, W - R, W, 0.72, 0.78, "wood", skip=())
    p.box(-W, -W + R, -W + R, W - R, 0.72, 0.78, "wood", skip=("front", "back"))
    p.box(W - R, W, -W + R, W - R, 0.72, 0.78, "wood", skip=("front", "back"))
    p.box(-W + R, W - R, -W + R, W - R, 0.72, 0.775, "felt", skip=("front", "back", "east", "west"))
    # the deck in the middle, a hand before each of four places, two stacks of chips
    p.box(-0.045, 0.045, -0.06, 0.06, 0.775, 0.8, "white", skip=("bottom",))
    for x, y in ((0.0, -0.36), (0.0, 0.36), (-0.36, 0.0), (0.36, 0.0)):
        for d in (-0.07, 0.0, 0.07):
            cx, cy = (x + d, y) if x == 0.0 else (x, y + d)
            p.box(cx - 0.028, cx + 0.028, cy - 0.04, cy + 0.04, 0.775, 0.781, "white", skip=("bottom",))
    p.prism((0.2, 0.2, 0.775), (0.2, 0.2, 0.81), 0.025, "tool_red")
    p.prism((-0.22, -0.2, 0.775), (-0.22, -0.2, 0.8), 0.025, "yellow")
    p.export()


def chair(name, w, d, seat, back, cloth, frame="steel_dark", tablet=False):
    """A four-legged chair, its seat `seat` m up (IsoRoom.SEAT_Y), facing the front."""
    p = P(name)
    legs(p, w, d, 0.0, seat - 0.05, 0.035, frame)
    p.box(-w / 2, w / 2, -d / 2, d / 2, seat - 0.05, seat, cloth, skip=())
    for sx in (-1, 1):
        x0 = sx * (w / 2) - (0.035 if sx > 0 else 0.0)
        p.box(x0, x0 + 0.035, d / 2 - 0.035, d / 2, seat, back - 0.22, frame, skip=NOTOP)
    p.box(-w / 2, w / 2, d / 2 - 0.04, d / 2, back - 0.22, back, cloth, skip=())
    if tablet:  # (the classroom's: a writing arm on the right)
        p.box(w / 2 - 0.035, w / 2, -d / 2, -d / 2 + 0.035, seat, seat + 0.2, frame, skip=NOTOP)
        p.box(w / 2 - 0.2, w / 2 + 0.06, -d / 2 - 0.08, -d / 2 + 0.2, seat + 0.2, seat + 0.225, "laminate", skip=())
    p.export()


def office_chair():
    """A swivel chair (seat 0.52 m): black leather on a column and a cross foot."""
    p = P("ap_office_chair")
    p.box(-0.3, 0.3, -0.04, 0.04, 0.0, 0.06, "steel_dark", skip=("bottom",))
    p.box(-0.04, 0.04, -0.3, -0.04, 0.0, 0.06, "steel_dark", skip=("bottom", "back"))
    p.box(-0.04, 0.04, 0.04, 0.3, 0.0, 0.06, "steel_dark", skip=("bottom", "front"))
    p.prism((0, 0, 0.06), (0, 0, 0.44), 0.035, "chrome", caps=False)
    p.box(-0.26, 0.26, -0.26, 0.26, 0.44, 0.52, "leather", skip=())
    p.box(-0.03, 0.03, 0.26, 0.31, 0.44, 0.62, "steel_dark", skip=())
    p.box(-0.25, 0.25, 0.24, 0.31, 0.62, 1.12, "leather", skip=())
    for sx in (-1, 1):
        x0 = sx * 0.3 - (0.05 if sx > 0 else 0.0)
        p.box(x0, x0 + 0.05, -0.16, 0.2, 0.68, 0.72, "leather", skip=())
        p.box(x0, x0 + 0.05, 0.0, 0.05, 0.52, 0.68, "steel_dark", skip=NOTOP)
    p.export()


def armchair():
    """An easy chair (seat 0.45 m): blue cloth, a cushion between two arms, on dark feet."""
    p = P("ap_armchair")
    F = "fabric_blue"
    p.box(-0.45, 0.45, -0.35, 0.36, 0.0, 0.1, "black", skip=NOTOP)
    p.box(-0.32, 0.32, -0.4, 0.22, 0.1, 0.45, F, skip=("bottom",))
    for sx in (-1, 1):
        x0 = sx * 0.5 - (0.18 if sx > 0 else 0.0)
        p.box(x0, x0 + 0.18, -0.4, 0.41, 0.1, 0.62, F, skip=("bottom",))
    p.box(-0.32, 0.32, 0.22, 0.41, 0.1, 0.85, F, skip=("bottom",))
    p.export()


def arcade():
    """The arcade cabinet: its side art, the lit screen, the control deck, a marquee."""
    p = P("ap_arcade")
    S = "arcade_side"
    p.box(-0.38, 0.38, -0.3, 0.45, 0.0, 0.9, "black", skip=NOTOP, faces={"east": (S, FIT), "west": (S, FIT)})
    p.box(-0.38, 0.38, -0.45, 0.45, 0.9, 1.0, "black", skip=(), faces={"top": ("panel", FIT)})  # the control deck
    p.box(-0.38, 0.38, -0.2, 0.45, 1.0, 1.52, "black", skip=NOTOP, faces={"front": ("arcade_screen", FIT), "east": "steel_dark", "west": "steel_dark"})
    p.box(-0.38, 0.38, -0.3, 0.45, 1.52, 1.74, "yellow", skip=(), faces={"front": "hazard"})
    p.export()


def crt_desk():
    """The rec room's computer: a grey desk, the monitor, keys, the tower beside it."""
    p = P("ap_crt_desk")
    desk(p, 1.4, 0.72, 0.72)
    crt(p, -0.15, 0.1, 0.72, 0.42, "crt_green")
    keyboard(p, -0.15, -0.22, 0.72, 0.42)
    p.box(0.3, 0.5, -0.1, 0.3, 0.72, 1.1, "beige", skip=("bottom",))
    p.box(0.12, 0.17, -0.26, -0.18, 0.72, 0.745, "beige", skip=("bottom",))  # (the mouse)
    p.box(-0.62, -0.42, -0.25, 0.0, 0.72, 0.735, "white", skip=("bottom",))  # (print-outs)
    p.prism((-0.52, 0.2, 0.72), (-0.52, 0.2, 0.81), 0.04, "tool_red")  # (a mug)
    p.export()


def tv():
    """The television: a wooden cabinet, the set on it, its picture lit."""
    p = P("ap_tv")
    p.box(-0.48, 0.48, -0.3, 0.36, 0.0, 0.5, "wood", skip=NOTOP, faces={"front": ("drawers_wood", FIT)})
    p.box(-0.5, 0.5, -0.32, 0.38, 0.5, 0.54, "wood_red", skip=())
    crt(p, 0.0, 0.03, 0.54, 0.74, "tv_screen", "black")
    p.export()


def coffee_table():
    p = P("ap_coffee_table")
    legs(p, 0.94, 0.68, 0.0, 0.44, 0.06, "wood")
    p.box(-0.41, 0.41, -0.28, 0.28, 0.14, 0.17, "wood", skip=())
    p.box(-0.5, 0.5, -0.36, 0.36, 0.44, 0.49, "wood_red", skip=())
    p.box(-0.2, 0.1, -0.15, 0.08, 0.49, 0.505, "white", skip=("bottom",))
    p.box(-0.16, 0.06, -0.11, 0.04, 0.505, 0.515, "tool_red", skip=("bottom",))  # (a magazine on the papers)
    p.prism((0.3, 0.12, 0.49), (0.3, 0.12, 0.58), 0.04, "white")  # (a mug)
    p.export()


def watercooler():
    p = P("ap_watercooler")
    p.box(-0.18, 0.18, -0.18, 0.18, 0.0, 0.9, "white", skip=NOTOP)
    p.box(-0.2, 0.2, -0.2, 0.2, 0.9, 0.94, "office_grey", skip=())
    p.prism((0, 0, 0.94), (0, 0, 1.0), 0.07, "fabric_blue", caps=False)
    p.prism((0, 0, 1.0), (0, 0, 1.3), 0.14, "fabric_blue")
    p.box(-0.08, -0.04, -0.23, -0.18, 0.62, 0.66, "chrome", skip=("back",))
    p.box(0.04, 0.08, -0.23, -0.18, 0.62, 0.66, "tool_red", skip=("back",))
    p.box(-0.14, 0.14, -0.24, -0.18, 0.5, 0.52, "steel_dark", skip=("back",))
    p.export()


def bookshelf():
    """Steel shelving: four shelves of books and boxes."""
    p = P("ap_bookshelf")
    W, D = 0.75, 0.28
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, y0 = sx * W - (0.05 if sx > 0 else 0.0), sy * D - (0.05 if sy > 0 else 0.0)
            p.box(x0, x0 + 0.05, y0, y0 + 0.05, 0.0, 1.8, "steel_dark")
    for k, z in enumerate((0.15, 0.6, 1.05, 1.5)):
        p.box(-W + 0.05, W - 0.05, -D, D, z, z + 0.04, "wood", skip=("east", "west"))
        if k == 1:
            crate(p, -0.6, -0.15, -0.2, 0.2, z + 0.04, z + 0.34, "cardboard", "cardboard")
            p.box(0.0, 0.6, -0.2, 0.18, z + 0.04, z + 0.3, "black", skip=("bottom",), faces={"front": ("books_b", FIT)})
        else:
            p.box(-0.64, 0.5 if k else 0.64, -0.2, 0.18, z + 0.04, z + 0.32, "black", skip=("bottom",), faces={"front": ("books" if k % 2 else "books_b", FIT)})
    p.export()


def sideboard():
    """A walnut bookcase: three shelves of books in its frame, a clock and a trophy on top."""
    p = P("ap_sideboard")
    W, D = 0.75, 0.3
    p.box(-W, W, -D, D, 0.0, 0.1, "wood", skip=NOTOP)
    for sx in (-1, 1):
        x0 = sx * W - (0.06 if sx > 0 else 0.0)
        p.box(x0, x0 + 0.06, -D, D, 0.1, 1.05, "wood", skip=NOTOP)
    p.box(-W + 0.06, W - 0.06, D - 0.04, D, 0.1, 1.05, "wood", skip=("east", "west", "top", "bottom"))
    for z in (0.1, 0.42, 0.74):
        p.box(-W + 0.06, W - 0.06, -D + 0.02, D - 0.04, z, z + 0.04, "wood", skip=("east", "west", "back"))
        p.box(-W + 0.1, W - 0.1, -D + 0.06, D - 0.06, z + 0.04, z + 0.3, "black", skip=("bottom", "back"), faces={"front": ("books" if z != 0.42 else "books_b", FIT)})
    p.box(-W - 0.02, W + 0.02, -D - 0.02, D + 0.02, 1.05, 1.1, "wood_red", skip=())
    p.box(-0.5, -0.3, -0.08, 0.04, 1.1, 1.3, "wood", skip=("bottom",), faces={"front": ("gauges", FIT)})
    p.prism((0.35, 0.0, 1.1), (0.35, 0.0, 1.14), 0.09, "wood")
    p.prism((0.35, 0.0, 1.14), (0.35, 0.0, 1.3), 0.05, "gold")
    p.export()


# --- the office, the classroom, the ready room -----------------------------------------------------------------------------

def office_desk():
    """The C.O.'s desk: green steel under a red-wood top, a banker's lamp, the telephone, papers."""
    p = P("ap_office_desk")
    desk(p, 1.55, 0.85, 0.76, "wood_red", "office_green", "drawers_green", both=True)
    p.box(-0.62, -0.42, 0.1, 0.24, 0.76, 0.79, "brass", skip=("bottom",))  # the lamp: foot, stem, shade
    p.box(-0.535, -0.505, 0.155, 0.185, 0.79, 1.05, "brass", skip=NOTOP)
    p.box(-0.68, -0.36, 0.08, 0.26, 1.05, 1.15, "felt", skip=())
    p.box(0.35, 0.57, 0.0, 0.2, 0.76, 0.83, "black", skip=("bottom",))  # the telephone, its handset across
    p.box(0.33, 0.59, 0.07, 0.13, 0.83, 0.87, "black", skip=("bottom",))
    p.box(-0.2, 0.12, -0.3, -0.08, 0.76, 0.775, "white", skip=("bottom",))
    p.box(0.2, 0.44, -0.34, -0.14, 0.76, 0.79, "cardboard", skip=("bottom",))  # (a file)
    p.prism((-0.3, 0.2, 0.76), (-0.3, 0.2, 0.86), 0.035, "black")  # (the pen stand)
    p.export()


def office_console():
    """The comms rack: a dark console with its panel, three blue screens on the frame over it."""
    p = P("ap_office_console")
    p.box(-0.6, 0.6, -0.34, 0.34, 0.0, 0.75, "steel_dark", skip=NOTOP, faces={"front": ("drawers_steel", FIT)})
    p.box(-0.62, 0.62, -0.36, 0.36, 0.75, 0.8, "steel", skip=(), faces={"top": ("panel", FIT)})
    for sx in (-1, 1):
        x0 = sx * 0.6 - (0.05 if sx > 0 else 0.0)
        p.box(x0, x0 + 0.05, 0.25, 0.3, 0.8, 1.7, "steel_dark", skip=("bottom",))
    for k in range(3):
        z = 0.86 + k * 0.28
        p.box(-0.55, 0.55, 0.2, 0.25, z, z + 0.24, "black", skip=(), faces={"front": ("screen_blue", FIT)})
    p.export()


def cabinets():
    """Two four-drawer filing cabinets side by side."""
    p = P("ap_cabinets")
    for x0 in (-0.52, 0.01):
        p.box(x0, x0 + 0.51, -0.27, 0.27, 0.0, 1.3, "office_grey", skip=("bottom",), faces={"front": ("drawers_grey", FIT)})
    p.export()


def watch_console():
    """The radio watch desk: grey steel, two sets, the keys."""
    p = P("ap_watch_console")
    desk(p, 1.6, 0.68, 0.74, "office_grey", "office_grey", "drawers_grey", both=True)
    p.box(-0.75, 0.75, 0.1, 0.32, 0.74, 0.86, "steel_dark", skip=("bottom",), faces={"front": ("panel", FIT)})
    crt(p, -0.4, 0.2, 0.86, 0.3, "crt_green", "office_grey")
    crt(p, 0.35, 0.2, 0.86, 0.3, "crt_amber", "office_grey")
    keyboard(p, -0.1, -0.15, 0.74, 0.4)
    p.export()


def ops_board():
    """The operations board on its stand: the map and the sortie state."""
    p = P("ap_ops_board")
    for x in (-1.1, 1.04):
        p.box(x, x + 0.06, -0.03, 0.03, 0.04, 0.3, "steel_dark", skip=NOTOP)
        p.box(x - 0.02, x + 0.08, -0.14, 0.14, 0.0, 0.04, "steel_dark", skip=("bottom",))
    p.box(-1.2, 1.2, -0.04, 0.04, 0.3, 1.45, "olive", skip=(), faces={"front": ("ops_board", FIT)})
    p.export()


def lectern():
    p = P("ap_lectern")
    p.box(-0.36, 0.36, -0.3, 0.3, 0.0, 0.08, "wood", skip=NOTOP)
    p.box(-0.3, 0.3, -0.22, 0.24, 0.08, 1.0, "wood", skip=NOTOP)
    p.box(-0.16, 0.16, -0.26, -0.22, 0.5, 0.82, "brass", skip=("back",))
    p.box(-0.38, 0.38, -0.3, 0.3, 1.0, 1.06, "wood_red", skip=())
    p.box(-0.38, 0.38, 0.2, 0.3, 1.06, 1.14, "wood_red", skip=("bottom",))
    p.box(-0.2, 0.2, -0.2, 0.1, 1.06, 1.075, "white", skip=("bottom",))
    p.export()


def whiteboard():
    """The classroom's board on its wheeled frame: the tactics drawn on it."""
    p = P("ap_whiteboard")
    for x in (-0.98, 0.92):
        p.box(x, x + 0.06, -0.03, 0.03, 0.08, 1.8, "steel_dark", skip=("bottom",))
        p.box(x, x + 0.06, -0.35, 0.35, 0.04, 0.08, "steel_dark", skip=())
        for y in (-0.35, 0.29):
            p.box(x, x + 0.06, y, y + 0.06, 0.0, 0.04, "rubber", skip=NOTOP)
    p.box(-0.92, 0.92, -0.02, 0.02, 0.66, 1.72, "white", skip=("east", "west"), faces={"front": ("whiteboard", FIT)})
    p.box(-0.92, 0.92, -0.09, 0.02, 0.62, 0.66, "steel", skip=("east", "west"))
    p.export()


def class_desk():
    """A two-place school desk: a pale wooden top on a steel frame, the book shelf under."""
    p = P("ap_class_desk")
    legs(p, 1.44, 0.6, 0.0, 0.69, 0.04, "steel_dark")
    p.box(-0.68, 0.68, -0.26, 0.26, 0.5, 0.53, "steel", skip=())
    p.box(-0.75, 0.75, -0.36, 0.36, 0.69, 0.74, "wood_light", skip=())
    p.export()


def class_computer():
    """A classroom computer place: a grey desk, the amber monitor, the keys."""
    p = P("ap_class_computer")
    desk(p, 1.1, 0.7, 0.72)
    crt(p, -0.1, 0.1, 0.72, 0.42, "crt_amber")
    keyboard(p, -0.1, -0.2, 0.72, 0.4)
    p.export()


def flag(name, cloth):
    """A colour on its stand: a gold foot, the staff, the cloth hung from a cross bar."""
    p = P(name)
    p.prism((0, 0, 0.0), (0, 0, 0.06), 0.2, "gold")
    p.prism((0, 0, 0.06), (0, 0, 2.1), 0.02, "wood", caps=False)
    p.prism((0, 0, 2.1), (0, 0, 2.2), 0.04, "gold")
    p.box(-0.33, 0.33, -0.045, -0.02, 2.02, 2.05, "gold", skip=())
    p.card(0.0, -0.033, 1.12, 0.6, 0.9, cloth, cross=False)
    p.export()


def extinguisher():
    """A fire point: the red bottle on its foot, the hose, the sign's plate on a post behind."""
    p = P("ap_extinguisher")
    p.box(-0.2, 0.2, 0.08, 0.12, 0.0, 1.05, "steel_dark", skip=("bottom",))
    p.box(-0.14, 0.14, 0.04, 0.08, 0.72, 1.0, "tool_red", skip=("back",), faces={"front": ("ext_label", FIT)})
    p.prism((0, -0.06, 0.0), (0, -0.06, 0.04), 0.1, "steel_dark")
    p.prism((0, -0.06, 0.04), (0, -0.06, 0.5), 0.085, "tool_red", caps=False)
    p.prism((0, -0.06, 0.5), (0, -0.06, 0.56), 0.05, "tool_red")
    p.box(-0.03, 0.03, -0.09, -0.03, 0.56, 0.62, "black", skip=("bottom",))
    p.export()


BUILD = [gantry, lambda: pipes("ap_pipes", 2.7), lambda: pipes("ap_pipes_tall", 8.2), pipes_run, forklift, simpod, hangar_machine,
         crates, drums, clutter_a, clutter_b, workbench, toolchest, hangar_terminal, terminal_desk,
         toilets, lockers, basins, shower, divider, bench, bin_, plant,
         lsofa, pool_table, pingpong, square_table, office_chair, armchair, arcade, crt_desk, tv, coffee_table, watercooler,
         bookshelf, sideboard, office_desk, office_console, cabinets, watch_console, ops_board, lectern, whiteboard,
         class_desk, class_computer, extinguisher,
         lambda: chair("ap_chair", 0.44, 0.44, 0.35, 0.72, "fabric_navy"),
         lambda: chair("ap_mess_chair", 0.46, 0.46, 0.42, 0.82, "fabric_navy"),
         lambda: chair("ap_class_chair", 0.42, 0.44, 0.49, 0.85, "fabric_navy"),  # (no writing arm: they sit at the desks, and it stood in the desk's frame)
         lambda: flag("ap_flag", "flag_jp"), lambda: flag("ap_flag_red", "flag_red")]

if __name__ == "__main__":
    A.reset()
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for f in BUILD:
        f()
    print("AUTHORED PROPS DONE")
