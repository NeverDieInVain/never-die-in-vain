"""The full-3D lobby's PROP KIT: every prop of a layout-editor room file, modelled in Blender (2026-10-23).

  blender -b --python tools/blender/lobby3d_props.py -- <room.json> <out.glb>

Each prop is built from its label (the recipes below), its footprint (rect), facing and height, at its place, so a
relayout in the editor is a rebuild. The look is the ORIGINAL lobby's: the accepted hub-style sprites
(tools/lobby_art_src/sprites/, made with hub.png as the reference) are the textures - a FRONT-view sprite on the face
that looks out (desks are split into the desk and an upright back panel, so they have depth), a TOP-view sprite on
the top - and the hub's own mess table (tools/lobby_art_src/hub_cuts). Sofas and chairs are modelled; plants and
flags are cut-out planes (alpha). Also: the painted floor lanes (the room's zones) and floor decals.
The TSF in the hangar is NOT here: the game places its real MechModel (scripts/lobby3d.gd).

World px -> Blender: 1 px = 1 cm; game x -> +X, game y -> -Y, height -> +Z (glTF Y-up: Godot (x, height, y) / 100).
Images are packed into the .glb; materials use Closest interpolation (the game also sets nearest filtering).
"""
import json, math, os, sys
import bpy
import bmesh
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOM_JSON, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
D = json.load(open(ROOM_JSON, encoding="utf-8"))
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SPR = os.path.join(ROOT, "tools", "lobby_art_src", "sprites")
U = 0.01
FH = D.get("face_h", 200)


def P(x, y, z):
    return (x * U, -y * U, z * U)


# ---------------------------------------------------------------- images and materials
IMG = {}


def image(path):
    """(bpy image, uv bbox of its opaque pixels (u0, v0, u1, v1)), loaded once."""
    if path in IMG:
        return IMG[path]
    im = bpy.data.images.load(path, check_existing=True)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[..., 3]
    ys, xs = np.where(a > 0.5)
    bb = (xs.min() / w, ys.min() / h, (xs.max() + 1) / w, (ys.max() + 1) / h) if len(xs) else (0, 0, 1, 1)
    IMG[path] = (im, bb)
    return IMG[path]


def spr(name):
    if name.startswith("asset:"):
        return os.path.join(ROOT, name[6:])
    if name.startswith("cut:"):
        return os.path.join(ROOT, "tools", "lobby_art_src", "hub_cuts", name[4:] + ".png")
    return os.path.join(SPR, name + ".png")


MATS = {}


def mat_img(path, alpha=False):
    key = "img:" + os.path.basename(path)
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = image(path)[0]
    t.interpolation = "Closest"
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if alpha:
        nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        m.blend_method = "CLIP" if hasattr(m, "blend_method") else None
    b.inputs["Roughness"].default_value = 0.9
    MATS[key] = m
    return m


def mat_col(hexc, emit=0.0):
    key = "col:%s:%s" % (hexc, emit)
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = tuple(int(hexc[i:i + 2], 16) / 255.0 for i in (1, 3, 5))
    lin = tuple((v / 12.92) if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)
    b.inputs["Base Color"].default_value = (*lin, 1.0)
    b.inputs["Roughness"].default_value = 0.85
    if emit:
        b.inputs["Emission Color"].default_value = (*lin, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    MATS[key] = m
    return m


# ---------------------------------------------------------------- one mesh for the whole room's props
class Mesh:
    def __init__(s):
        s.bm = bmesh.new()
        s.uv = s.bm.loops.layers.uv.new("UVMap")
        s.mats = []

    def mi(s, m):
        if m not in s.mats:
            s.mats.append(m)
        return s.mats.index(m)

    def quad(s, pts, uvs, m):
        """pts: 4 world-px points; the face is wound so its normal points away from `inside` (set by caller order)."""
        vs = [s.bm.verts.new(P(*p)) for p in pts]
        f = s.bm.faces.new(vs)
        f.material_index = s.mi(m)
        for loop, uv in zip(f.loops, uvs):
            loop[s.uv].uv = uv
        return f


MESH = Mesh()


class Frame:
    """A prop's own frame: a = across (left -> right seen from its front), d = depth from its FRONT edge back, z up."""

    def __init__(s, r, facing):
        s.x, s.y, s.w, s.h = r
        s.f = facing
        s.A = s.w if facing in "NS" else s.h
        s.D = s.h if facing in "NS" else s.w

    def world(s, a, d, z):
        x, y, w, h = s.x, s.y, s.w, s.h
        if s.f == "S": return (x + a, y + h - d, z)
        if s.f == "N": return (x + w - a, y + d, z)
        if s.f == "E": return (x + w - d, y + a, z)
        return (x + d, y + h - a, z)  # W

    def box(s, a0, a1, d0, d1, z0, z1, mats, uvs=None):
        """mats / uvs: per local face: front (d0), back (d1), left (a0), right (a1), top, bottom. A material is a
        material; a uv entry is 4 (u, v) for the face's corners in the order built here."""
        W = s.world
        faces = {
            "front": [W(a0, d0, z0), W(a1, d0, z0), W(a1, d0, z1), W(a0, d0, z1)],
            "back": [W(a1, d1, z0), W(a0, d1, z0), W(a0, d1, z1), W(a1, d1, z1)],
            "left": [W(a0, d1, z0), W(a0, d0, z0), W(a0, d0, z1), W(a0, d1, z1)],
            "right": [W(a1, d0, z0), W(a1, d1, z0), W(a1, d1, z1), W(a1, d0, z1)],
            "top": [W(a0, d0, z1), W(a1, d0, z1), W(a1, d1, z1), W(a0, d1, z1)],
            "bottom": [W(a0, d1, z0), W(a1, d1, z0), W(a1, d0, z0), W(a0, d0, z0)],
        }
        cen = W((a0 + a1) / 2, (d0 + d1) / 2, (z0 + z1) / 2)
        for k, pts in faces.items():
            m = mats.get(k) if isinstance(mats, dict) else mats
            if m is None:
                continue
            uv = (uvs or {}).get(k, [(0, 0), (1, 0), (1, 1), (0, 1)])
            # make sure the normal points outward (frames mirror for some facings)
            p0, p1, p2 = [np.array(P(*q)) for q in pts[:3]]
            nrm = np.cross(p1 - p0, p2 - p0)
            if np.dot(nrm, np.array(P(*pts[0])) - np.array(P(*cen))) < 0:
                pts = pts[::-1]
                uv = uv[::-1]
            MESH.quad(pts, uv, m)


def bb_uv(path, sub=(0, 0, 1, 1)):
    """The 4 corner UVs (bl, br, tr, tl) of a sub-rectangle (fractions of the sprite's opaque bbox, from its
    bottom-left) of a sprite."""
    _, (u0, v0, u1, v1) = image(path)
    # (image rows: Blender v = 0 at the bottom; numpy rows above are top-down, so flip v)
    V0, V1 = 1 - v1, 1 - v0
    a0, b0, a1, b1 = sub
    uu0, uu1 = u0 + (u1 - u0) * a0, u0 + (u1 - u0) * a1
    vv0, vv1 = V0 + (V1 - V0) * b0, V0 + (V1 - V0) * b1
    return [(uu0, vv0), (uu1, vv0), (uu1, vv1), (uu0, vv1)]


def top_uv(path, native, sub=(0, 0, 1, 1)):
    """UVs for a top face (corners front-left, front-right, back-right, back-left in the prop's frame) from a TOP-view
    sprite drawn facing `native` (S: front at the image bottom, N: top, E: right, W: left)."""
    bl, br, tr, tl = bb_uv(path, sub)
    return {"S": [bl, br, tr, tl], "N": [tr, tl, bl, br], "E": [br, tr, tl, bl], "W": [tl, bl, br, tr]}[native]


def colour_of(path):
    im, (u0, v0, u1, v1) = image(path)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    m = a[..., 3] > 0.5
    c = a[m][:, :3].mean(axis=0) if m.any() else np.array([0.3, 0.3, 0.35])
    c = np.clip(c * 0.8, 0, 1)
    return "#%02x%02x%02x" % tuple(int(v * 255) for v in c)


# ---------------------------------------------------------------- recipes
NAVY, NAVY_D, AMBER, STEEL, STEEL_D, WOOD, OLIVE = "#2b3350", "#1a2033", "#c9973f", "#6c7488", "#3b4152", "#6b4a32", "#4d5638"


def front_box(F, H, sprite, split=None, back_h=None, top_col=None, depth_desk=None):
    """A FRONT-view sprite on the prop's front. split: the sprite's height fraction where a desk ends (the part
    above goes on an upright back panel standing at the back of the desk, back_h tall)."""
    p = spr(sprite)
    m = mat_img(p)
    side = mat_col(colour_of(p))
    top = mat_col(top_col or colour_of(p))
    if split is None:
        F.box(0, F.A, 0, F.D, 0, H, {"front": m, "back": side, "left": side, "right": side, "top": top},
              {"front": bb_uv(p)})
        return
    desk_h = H * split if back_h is None else H - back_h
    F.box(0, F.A, 0, F.D, 0, desk_h, {"front": m, "back": side, "left": side, "right": side, "top": top},
          {"front": bb_uv(p, (0, 0, 1, split))})
    F.box(0, F.A, F.D - 8, F.D, desk_h, H, {"front": m, "back": side, "left": side, "right": side, "top": side},
          {"front": bb_uv(p, (0, split, 1, 1))})


def top_box(F, H, sprite, native, sides=None, legs=False, top_t=4):
    p = spr(sprite)
    m = mat_img(p)
    side = mat_col(sides or colour_of(p))
    if legs:
        F.box(0, F.A, 0, F.D, H - top_t, H, {"top": m, "front": side, "back": side, "left": side, "right": side, "bottom": side},
              {"top": top_uv(p, native)})
        for (a, d) in ((6, 6), (F.A - 10, 6), (6, F.D - 10), (F.A - 10, F.D - 10)):
            F.box(a, a + 4, d, d + 4, 0, H - top_t, mat_col(STEEL_D))
    else:
        F.box(0, F.A, 0, F.D, 0, H, {"top": m, "front": side, "back": side, "left": side, "right": side},
              {"top": top_uv(p, native)})


def sofa(F, H, colour=NAVY, arms=True):
    c, cd = mat_col(colour), mat_col(NAVY_D)
    seat = H * 0.55
    F.box(0, F.A, 0, F.D, 0, seat * 0.6, cd)
    a0, a1 = (10, F.A - 10) if arms else (0, F.A)
    n = max(1, round((a1 - a0) / 55))
    for k in range(n):  # the seat cushions, with a seam between
        F.box(a0 + k * (a1 - a0) / n + 1, a0 + (k + 1) * (a1 - a0) / n - 1, 2, F.D - 16, seat * 0.6, seat, c)
    F.box(0, F.A, F.D - 16, F.D, seat * 0.6, H, c)  # the backrest
    if arms:
        F.box(0, 10, 0, F.D, seat * 0.6, seat + 8, c)
        F.box(F.A - 10, F.A, 0, F.D, seat * 0.6, seat + 8, c)


def chair_at(x, y, face, colour=NAVY, w=30, high=False):
    """A chair at a seat point, its sitter looking along face (0 = north). Back opposite the sitter's view."""
    if "mess_chair" in ASSETS:
        return place("mess_chair", x, y, math.degrees(face) + 180.0)  # (the base: the modelled chair, facing as the sitter)
    if D.get("plan") == "base":
        return chair2(x, y, face, FABRIC if colour == NAVY else colour, w, high)  # (the base: the modelled chair)
    fx, fy = -math.sin(face), -math.cos(face)
    facing = "N" if fy < -0.5 else "S" if fy > 0.5 else ("E" if fx > 0 else "W")
    F = Frame([x - w / 2, y - w / 2, w, w], facing)
    c, cd, tr = mat_col(colour), mat_col(NAVY_D), mat_col(AMBER)
    F.box(2, F.A - 2, 2, F.D - 2, 0, 16, cd)
    F.box(0, F.A, 0, F.D - 4, 16, 22, c)
    F.box(0, F.A, F.D - 6, F.D, 16, 48 if high else 40, c)
    F.box(0, F.A, F.D - 7, F.D - 6, 30, 32, tr)


def plant(F, H, small=False):
    p = spr("plant")
    m = mat_img(p, alpha=True)
    pot = mat_col("#3b4152")
    cx, cy = F.A / 2, F.D / 2
    r = min(F.A, F.D) * 0.42
    F.box(cx - r, cx + r, cy - r, cy + r, 0, 20, {"front": pot, "back": pot, "left": pot, "right": pot, "top": mat_col("#3a2a1e")})
    # two crossed cut-out planes with the plant sprite (both sides), standing on the pot
    hgt = max(50, H) * (0.9 if small else 1.2)
    wid = hgt * 0.95
    uv = bb_uv(p)
    for k in range(2):
        ang = math.radians(45 + 90 * k)
        dx, dy = math.cos(ang) * wid / 2, math.sin(ang) * wid / 2
        X, Y, _ = F.world(cx, cy, 0)
        pts = [(X - dx, Y - dy, 4), (X + dx, Y + dy, 4), (X + dx, Y + dy, hgt), (X - dx, Y - dy, hgt)]
        MESH.quad(pts, uv, m)
        MESH.quad(pts[::-1], uv[::-1], m)


def banner(F, H, sprite="banner_navy"):
    p = spr(sprite)
    m = mat_img(p, alpha=True)
    pole = mat_col("#b08a3a")
    cx, cy = F.A / 2, F.D / 2
    F.box(cx - 2, cx + 2, cy - 2, cy + 2, 0, H, pole)
    F.box(cx - 10, cx + 10, cy - 10, cy + 10, 0, 4, pole)
    X, Y, _ = F.world(cx, cy, 0)
    w2 = min(70, max(F.A, F.D) * 0.45)
    # the banner faces the prop's front
    a0, a1 = cx - w2, cx + w2
    pts = [F.world(a0, cy - 3, H * 0.35), F.world(a1, cy - 3, H * 0.35), F.world(a1, cy - 3, H * 0.98), F.world(a0, cy - 3, H * 0.98)]
    uv = bb_uv(p)
    MESH.quad(pts, uv, m)
    MESH.quad(pts[::-1], uv[::-1], m)


def wall_panel(r, line, z0, z1, sprite, alpha=False):
    """A flat thing on a north wall (screen, window, poster): spans r's x, standing 2 px proud of the wall line."""
    p = spr(sprite)
    m = mat_img(p, alpha)
    x0, x1 = r[0], r[0] + r[2]
    pts = [(x0, line + 2, z0), (x1, line + 2, z0), (x1, line + 2, z1), (x0, line + 2, z1)]
    MESH.quad(pts, bb_uv(p), m)


def crates(F, H):
    p = spr("crates")
    m = mat_img(p)
    ol, old = mat_col(OLIVE), mat_col("#363d27")
    n = max(1, round(F.A / 60))
    for k in range(n):
        a0, a1 = k * F.A / n + 2, (k + 1) * F.A / n - 2
        h = H * (0.8 + 0.2 * ((k * 7) % 3) / 2)
        F.box(a0, a1, 2, F.D - 2, 0, h, {"top": m, "front": ol, "back": old, "left": old, "right": old},
              {"top": top_uv(p, "S", (0, 0, 1, 0.5) if k % 2 else (0, 0.5, 1, 1))})
        F.box(a0, a1, 1, 3, h * 0.45, h * 0.55, mat_col(AMBER))


def mess_table(F):
    """The hub's own table group: its top is the cut's table top (the wing emblem, papers, mug, tablet), on a base;
    the chairs are built at the table's seats."""
    p = spr("cut:mess_table")
    m = mat_img(p)
    # (the cut spans the group with its chairs: the table top is its middle ~ 19%..81% x, 15%..80% y)
    sub = (0.19, 0.20, 0.81, 0.85)
    F.box(42, F.A - 42, 40, F.D - 40, 26, 31, {"top": m, "front": mat_col(WOOD), "back": mat_col(WOOD), "left": mat_col(WOOD),
          "right": mat_col(WOOD), "bottom": mat_col(WOOD)}, {"top": top_uv(p, "S", sub)})
    F.box(F.A / 2 - 22, F.A / 2 + 22, F.D / 2 - 22, F.D / 2 + 22, 0, 26, mat_col(STEEL_D))


def tsf_pad(F):
    hz, dk = mat_col("#d6a828"), mat_col("#3a3d46")
    F.box(-30, F.A + 30, -20, F.D + 10, 0, 1.5, {"top": dk})
    for k in range(int(F.A + 60) // 24):
        a = -30 + k * 24
        F.box(a, a + 12, -20, -12, 1.5, 2.5, {"top": hz})


def gantry(F, H):
    y, yd = mat_col("#c9a227"), mat_col("#2f343f")
    for (a, d) in ((0, 0), (F.A - 12, 0), (0, F.D - 12), (F.A - 12, F.D - 12)):
        F.box(a, a + 12, d, d + 12, 0, H, y)
    for z in (H * 0.35, H * 0.7, H - 8):
        F.box(0, F.A, 0, F.D, z, z + 8, {"top": yd, "front": y, "back": y, "left": y, "right": y, "bottom": yd})
    for k in range(int(H / 24)):  # a ladder on its front
        F.box(F.A * 0.4, F.A * 0.6, -3, 0, k * 24, k * 24 + 3, yd)


def lane(r, width=6):
    """A painted floor lane round a zone's rect (the hub's yellow lines)."""
    m = mat_col("#c9a03a")
    x0, y0, x1, y1 = r[0], r[1], r[0] + r[2], r[1] + r[3]
    for (a, b, c, d) in ((x0, y0, x1, y0 + width), (x0, y1 - width, x1, y1), (x0, y0, x0 + width, y1), (x1 - width, y0, x1, y1)):
        MESH.quad([(a, d, 0.6), (c, d, 0.6), (c, b, 0.6), (a, b, 0.6)], [(0, 0), (1, 0), (1, 1), (0, 1)], m)


def decal(r, sprite, alpha=0.6):
    p = spr(sprite)
    m = mat_img(p, alpha=True)
    x0, y0, x1, y1 = r[0], r[1], r[0] + r[2], r[1] + r[3]
    MESH.quad([(x0, y1, 0.5), (x1, y1, 0.5), (x1, y0, 0.5), (x0, y0, 0.5)], bb_uv(p), m)



# ---------------------------------------------------------------- the base's recipes (2026-10-23, the connected base)
def mission_board(F):
    """The mission board as GPT specified it: a wall-mounted operations cabinet (4.2 x 2.3 m, 0.22 m deep, its foot
    0.55 m up) - a navy back box against the wall, a raised bezel with the lobby's amber trim, the map inset and
    backlit behind it with papers pinned on it, status lamps, and a control shelf on brackets with a little CRT."""
    A, Dp = F.A, F.D
    navy, navyd, amber, steel = mat_col(NAVY), mat_col(NAVY_D), mat_col(AMBER), mat_col(STEEL_D)
    z0, z1 = 55, 285
    F.box(0, A, Dp - 22, Dp, z0, z1, navyd)                          # the back box against the wall
    for (a0, a1, b0, b1) in ((0, A, z1 - 14, z1), (0, A, z0, z0 + 14), (0, 14, z0, z1), (A - 14, A, z0, z1)):  # the bezel
        F.box(a0, a1, Dp - 30, Dp - 22, b0, b1, navy)
    F.box(14, A - 14, Dp - 30.5, Dp - 30, z1 - 18, z1 - 15, amber)  # its amber line
    p = spr("wall_map")
    mp = mat_img(p)
    W = F.world
    m = mat_col("#9ab8d8", 0.0)
    pts = [W(18, Dp - 23, z0 + 18), W(A - 18, Dp - 23, z0 + 18), W(A - 18, Dp - 23, z1 - 18), W(18, Dp - 23, z1 - 18)]
    MESH.quad(pts, bb_uv(p), mp)                                     # the map, inset behind the bezel
    for k, (a, z, w, h) in enumerate(((40, 200, 46, 58), (A - 96, 190, 50, 64), (A - 150, 92, 44, 54), (60, 90, 40, 50))):
        F.box(a, a + w, Dp - 24.5, Dp - 23.5, z, z + h, mat_col("#e8e2cc"))  # orders / photographs pinned on it
    for k in range(5):                                               # status lamps along the top bezel
        F.box(60 + k * 70, 72 + k * 70, Dp - 31, Dp - 30, z1 - 11, z1 - 4, mat_col(["#ffb347", "#6fe08a", "#ffb347", "#ff5a4a", "#6fe08a"][k], 2.5))
    # the control shelf: 0.62 m up, projecting 0.3 m, on two brackets; keys on its top, a small CRT on it
    keys = spr("board_console")
    F.box(50, A - 50, 0, Dp - 22, 56, 62, {"top": mat_img(keys), "front": steel, "back": steel, "left": steel, "right": steel, "bottom": steel},
          {"top": top_uv(keys, "S", (0.2, 0.0, 0.8, 0.3))})
    for a in (90, A - 100):
        F.box(a, a + 10, 4, Dp - 22, 20, 56, steel)
    F.box(A / 2 - 36, A / 2 + 36, 4, 30, 62, 106, mat_col(NAVY_D))   # a small CRT in a dark bezel on a stand
    F.box(A / 2 - 28, A / 2 + 28, 3, 4, 70, 100, mat_col("#3d7fa8", 0.5))


def mess_table_single(F):
    """The mess table: one square table wearing the hub table's own top (the wing emblem, papers, mug, tablet)."""
    p = spr("cut:mess_table")
    m = mat_img(p)
    w = mat_col(WOOD)
    F.box(0, F.A, 0, F.D, 40, 46, {"top": m, "front": w, "back": w, "left": w, "right": w, "bottom": w}, {"top": top_uv(p, "S", (0.19, 0.20, 0.81, 0.85))})
    F.box(F.A / 2 - 30, F.A / 2 + 30, F.D / 2 - 30, F.D / 2 + 30, 0, 40, mat_col(STEEL_D))
    F.box(F.A / 2 - 70, F.A / 2 + 70, F.D / 2 - 70, F.D / 2 + 70, 0, 4, mat_col(STEEL_D))


def desk_row(F, H):
    """A briefing desk row: four modular sections, each its own desk (a gap between), modesty panel, legs, terminal."""
    top, panel = mat_col("#8a6a4a"), mat_col(STEEL)
    n, gap = 4, 14
    w = (F.A - gap * (n - 1)) / n
    for k in range(n):
        a0 = k * (w + gap)
        F.box(a0, a0 + w, 0, F.D + 14, H - 4, H, top)
        F.box(a0 + 4, a0 + w - 4, 0, 6, 8, H - 4, panel)
        for a in (a0 + 6, a0 + w - 16):
            F.box(a, a + 10, 4, F.D + 10, 0, H - 4, mat_col(STEEL_D))
    for k in range(4):                                               # a little lamp / terminal per place
        a = F.A * (k + 0.5) / 4
        F.box(a - 14, a + 14, F.D - 22, F.D - 6, H, H + 16, {"front": mat_col("#4fb0e0", 1.2), "top": mat_col(STEEL_D), "back": mat_col(STEEL_D), "left": mat_col(STEEL_D), "right": mat_col(STEEL_D)})


def comms_rack(F, H):
    dk, st = mat_col("#23283a"), mat_col(STEEL_D)
    F.box(0, F.A, 0, F.D, 0, H, {"front": dk, "back": st, "left": st, "right": st, "top": st})
    rows = int((H - 20) // 14)
    for r in range(rows):
        z = 12 + r * 14
        F.box(6, F.A - 6, -1, 0, z, z + 9, mat_col("#2e3448"))
        F.box(8 + (r * 7) % (F.A - 20), 14 + (r * 7) % (F.A - 20), -1.5, -1, z + 2, z + 6, mat_col(["#6fe08a", "#ffb347", "#4fb0e0"][r % 3], 2.0))


def plinth(F):
    stone, bronze = mat_col("#6f7380"), mat_col("#8a6a2e")
    F.box(0, F.A, 0, F.D, 0, 12, mat_col("#555a66"))
    F.box(10, F.A - 10, 10, F.D - 10, 12, 40, stone)
    p = spr("crest_plaque")
    F.box(30, F.A - 30, 25, F.D - 25, 40, 46, {"top": mat_img(p), "front": bronze, "back": bronze, "left": bronze, "right": bronze}, {"top": top_uv(p, "S")})
    for a in (16, F.A - 26):                                          # two candles
        F.box(a, a + 10, F.D / 2 - 5, F.D / 2 + 5, 40, 58, mat_col("#efe6c8"))
        F.box(a + 3, a + 7, F.D / 2 - 2, F.D / 2 + 2, 58, 64, mat_col("#ffcf6a", 4.0))


def plaques(F, H):
    p = spr("memorial_shelf")
    m = mat_img(p)
    frame = mat_col("#3a2e22")
    n = max(1, round(F.A / 200))
    for k in range(n):
        a0 = k * F.A / n + 10
        a1 = (k + 1) * F.A / n - 10
        F.box(a0, a1, F.D - 10, F.D, 40, 40 + H * 0.8, {"front": m, "back": frame, "left": frame, "right": frame, "top": frame}, {"front": bb_uv(p)})


def fountain(F):
    w, st = mat_col("#d8dce0"), mat_col(STEEL)
    F.box(0, F.A, 0, F.D, 0, 60, w)
    F.box(6, F.A - 6, 4, F.D - 10, 60, 64, st)


def fire_door(F, H):
    fr = mat_col("#596071")
    F.box(0, F.A, 0, 16, 0, H * 0.75, fr)
    F.box(0, F.A, F.D - 16, F.D, 0, H * 0.75, fr)
    F.box(0, F.A, 0, F.D, H * 0.75, H * 0.75 + 16, fr)
    F.box(0, F.A, -1, 0, H * 0.75 + 4, H * 0.75 + 12, mat_col("#b8261e"))


def cart(F):
    y, dk = mat_col("#c9a227"), mat_col(STEEL_D)
    F.box(0, F.A, 0, F.D, 14, 60, y)
    F.box(4, F.A - 4, 4, F.D - 4, 60, 64, dk)
    for (a, d) in ((8, 8), (F.A - 22, 8), (8, F.D - 22), (F.A - 22, F.D - 22)):
        F.box(a, a + 14, d, d + 14, 0, 14, mat_col("#15171c"))


def security_desk(F, H):
    front_box(F, H, "terminal_desk")


def screen_wall(F, H):
    p = spr("cut:briefing_map")
    m = mat_img(p)
    st = mat_col(NAVY_D)
    F.box(0, F.A, F.D - 20, F.D, 30, H, {"front": st, "back": st, "left": st, "right": st, "top": st})
    W = F.world
    MESH.quad([W(14, F.D - 21, 44), W(F.A - 14, F.D - 21, 44), W(F.A - 14, F.D - 21, H - 14), W(14, F.D - 21, H - 14)], bb_uv(p), m)


def sim_pod(F, H):
    """A simulator pod open at the back (where its seat is): side walls, a front wall with the screen, a roof."""
    sh, dk = mat_col("#3a4256"), mat_col("#1c2130")
    F.box(0, F.A, 0, F.D, 0, 10, dk)
    F.box(0, 14, 0, F.D, 10, H, sh)
    F.box(F.A - 14, F.A, 0, F.D, 10, H, sh)
    F.box(0, F.A, F.D - 16, F.D, 10, H, sh)
    F.box(0, F.A, 0, F.D, H, H + 10, sh)
    F.box(20, F.A - 20, F.D - 17, F.D - 16, H * 0.35, H * 0.8, mat_col("#4fb0e0", 1.6))
    F.box(F.A / 2 - 30, F.A / 2 + 30, F.D * 0.5, F.D * 0.62, 10, 40, mat_col(STEEL_D))


def counter(F, H):
    st, top = mat_col(STEEL), mat_col("#c7ccd2")
    F.box(0, F.A, 0, F.D, 0, H - 6, st)
    F.box(0, F.A, 0, F.D, H - 6, H, top)
    for k in range(int(F.A // 80)):
        F.box(k * 80 + 10, k * 80 + 70, -1, 0, 12, H - 16, mat_col(STEEL_D))


def fridge(F, H):
    w = mat_col("#9aa3ae")
    F.box(0, F.A, 0, F.D, 0, H, w)
    F.box(F.A - 14, F.A - 8, -3, 0, H * 0.4, H * 0.7, mat_col(STEEL_D))
    F.box(4, F.A - 4, -1, 0, H * 0.62, H * 0.63, mat_col("#9aa0a8"))


def rack(F, H):
    st = mat_col(STEEL_D)
    for (a, d) in ((0, 0), (F.A - 6, 0), (0, F.D - 6), (F.A - 6, F.D - 6)):
        F.box(a, a + 6, d, d + 6, 0, H, st)
    cols = ["#4d5638", "#6b4a32", "#2f4f7a", "#7a6a30", "#5a3f70", "#3f6a45"]
    levels = max(2, int(H // 60))
    for l in range(levels):
        z = 10 + l * (H - 20) / levels
        F.box(0, F.A, 0, F.D, z, z + 4, mat_col(STEEL))
        n = max(1, int(F.A // 70))
        for k in range(n):
            if (k + l) % 3 == 2:
                continue
            a = k * F.A / n + 8
            F.box(a, a + F.A / n - 16, 6, F.D - 6, z + 4, z + 4 + min(46, (H - 20) / levels - 10), mat_col(cols[(k * 5 + l) % len(cols)]))


def laundry(F, H):
    w, dk = mat_col("#e4e7ea"), mat_col("#2a2f3a")
    n = max(1, round(F.A / 80))
    for k in range(n):
        a0, a1 = k * F.A / n + 3, (k + 1) * F.A / n - 3
        F.box(a0, a1, 0, F.D, 0, H, w)
        c = (a0 + a1) / 2
        F.box(c - 18, c + 18, -2, 0, H * 0.3, H * 0.3 + 36, dk)


def container(F, H):
    p = os.path.join(ROOT, "assets", "base", "src", "gpt", "base-corr-wall.png")
    corr = mat_img(p)
    ol = mat_col(OLIVE)
    uv = {"front": [(0, 0), (F.A / 200, 0), (F.A / 200, H / 200), (0, H / 200)], "back": [(0, 0), (F.A / 200, 0), (F.A / 200, H / 200), (0, H / 200)]}
    F.box(0, F.A, 0, F.D, 0, H, {"front": corr, "back": corr, "left": ol, "right": ol, "top": ol}, uv)
    F.box(F.A - 4, F.A + 1, 4, F.D - 4, 8, H - 8, mat_col("#3f472c"))


def cage(F, H):
    st = mat_col("#596071")
    for k in range(int(F.A // 40) + 1):
        a = min(k * 40, F.A - 4)
        F.box(a, a + 4, 0, 4, 0, H, st)
        F.box(a, a + 4, F.D - 4, F.D, 0, H, st)
    for d in range(int(F.D // 40) + 1):
        dd = min(d * 40, F.D - 4)
        F.box(0, 4, dd, dd + 4, 0, H, st)
        F.box(F.A - 4, F.A, dd, dd + 4, 0, H, st)
    F.box(0, F.A, 0, F.D, H - 4, H, st)
    F.box(20, F.A - 20, F.D - 70, F.D - 20, 0, H * 0.6, mat_col("#6b4a32"))


def tractor(F, H):
    y, dk = mat_col("#d6a828"), mat_col("#15171c")
    F.box(0, F.A, 0, F.D, 20, 60, y)
    F.box(F.A * 0.5, F.A * 0.95, 10, F.D - 10, 60, H, {"front": mat_col("#6a8aa8"), "back": y, "left": y, "right": y, "top": y})
    for (a, d) in ((10, -6), (F.A - 50, -6), (10, F.D - 14), (F.A - 50, F.D - 14)):
        F.box(a, a + 40, d, d + 20, 0, 40, dk)


def fire_point(F, H):
    r = mat_col("#b8261e")
    F.box(0, F.A, 0, F.D, 40, H, r)
    F.box(F.A * 0.3, F.A * 0.7, -6, 0, 10, 60, mat_col("#d23a2a"))


def crane(F, H):
    st, y = mat_col("#3a3f4c"), mat_col("#d6a828")
    for a in (0, F.A - 40):                                          # two rails along the hangar
        F.box(a, a + 40, 0, F.D, H - 40, H, st)
    d = F.D * 0.45
    F.box(0, F.A, d, d + 80, H - 100, H - 40, y)                     # the bridge
    F.box(F.A * 0.4, F.A * 0.4 + 120, d - 20, d + 100, H - 170, H - 100, mat_col("#c9a227"))  # the hoist
    F.box(F.A * 0.4 + 56, F.A * 0.4 + 64, d + 36, d + 44, 900, H - 170, mat_col("#1a1a1e"))   # its cable
    F.box(F.A * 0.4 + 40, F.A * 0.4 + 80, d + 20, d + 60, 860, 900, mat_col("#d23a2a"))       # the hook block


def booth(F, H):
    """The hangar's control booth (GPT review 2): a deck 5.2 m up on four braced columns, a glazed cab, railings, and
    a wide stair with handrails running down along the wall beside it."""
    st, dk, gl, yel = mat_col(STEEL_D), mat_col("#2f343f"), mat_col("#5f7f96", 0.12), mat_col("#d6a828")
    top = 520
    F.box(0, F.A, 0, F.D, top - 18, top, st)                         # the deck
    for (a, d) in ((0, 0), (F.A - 30, 0), (0, F.D - 30), (F.A - 30, F.D - 30)):
        F.box(a, a + 30, d, d + 30, 0, top - 18, dk)                 # columns
    for z in (180, 360):                                             # ties between them
        F.box(0, F.A, 6, 24, z, z + 14, dk)
        F.box(6, 24, 0, F.D, z, z + 14, dk)
        F.box(F.A - 24, F.A - 6, 0, F.D, z, z + 14, dk)
    F.box(0, F.A, 0, 5, top, top + 100, yel)                         # front railing
    F.box(40, F.A - 40, 60, F.D - 10, top, top + 14, dk)             # the cab
    F.box(40, F.A - 40, 60, 66, top + 14, top + 170, gl)
    F.box(40, 46, 60, F.D - 10, top + 14, top + 170, gl)
    F.box(F.A - 46, F.A - 40, 60, F.D - 10, top + 14, top + 170, gl)
    F.box(40, F.A - 40, 60, F.D - 10, top + 170, top + 184, dk)
    F.box(90, F.A - 90, 70, 110, top + 14, top + 100, mat_col("#3a4256"))  # its console, screens lit
    F.box(110, F.A - 110, 69, 70, top + 70, top + 96, mat_col("#4fb0e0", 1.0))
    n = 20                                                           # the stair: 20 risers of 26 cm, 28 cm treads
    for k in range(n):
        z = max(0, top - 18 - (k + 1) * 26)
        a0 = F.A + k * 28
        F.box(a0, a0 + 30, F.D - 130, F.D - 10, z, z + 8, st)
        F.box(a0, a0 + 30, F.D - 134, F.D - 128, z + 92, z + 100, yel)   # handrail on the open side
        if k % 4 == 0:
            F.box(a0, a0 + 5, F.D - 134, F.D - 128, z, z + 100, yel)


def bay(F, H, p):
    """A TSF maintenance bay (GPT review 2): the machine stands in the middle (its TSF prop), the floor round its feet
    clear. A U of grated service decks wraps its back and sides at knee, hip, cockpit and shoulder height (4.5, 9,
    13, 15.5 m) on heavy columns, rails on the inner edges, short bridges in to the chest at the cockpit deck. Behind
    it a lift (two columns, a car, a machinery house, cables) lands on every deck. Hose reels at the back."""
    yel, grate, dk, rail = mat_col("#d6a828"), mat_col("#4a505c"), mat_col("#2c313d"), mat_col("#e0b23a")
    lad = mat_col("#9a7a22")
    r = p["rect"]
    lane([r[0] + 20, r[1] + 20, r[2] - 40, r[3] - 40], width=14)
    A, D = F.A, F.D
    ca, cd = A / 2, D / 2                                            # where the machine stands
    a_in, a_out = 360, 500                                           # side arms: from ca +- a_in to ca +- a_out
    d0, d1 = cd - 350, cd + 650                                      # the U from the chest line to behind the back
    back0, back1 = cd + 450, cd + 650
    decks = (450, 900, 1300, 1550)
    for z in decks:
        for s in (-1, 1):                                            # the side arms
            lo, hi = sorted((ca + s * a_in, ca + s * a_out))
            F.box(lo, hi, d0, d1, z - 12, z, grate)
            e0, e1 = sorted((ca + s * a_in, ca + s * (a_in + 5)))    # the rail on the inner (machine) edge
            F.box(e0, e1, d0, back0, z, z + 100, rail)
            F.box(lo, hi, d0, d0 + 5, z, z + 100, rail)              # and across the arm's open end
        F.box(ca - a_out, ca + a_out, back0, back1, z - 12, z, grate)  # the back strip
        F.box(ca - a_in, ca + a_in, back0, back0 + 5, z, z + 100, rail)
    for s in (-1, 1):                                                # short bridges in to the chest at the cockpit deck
        lo, hi = sorted((ca + s * a_in, ca + s * 230))
        F.box(lo, hi, cd - 120, cd + 40, 1288, 1300, grate)
        F.box(lo, hi, cd - 120, cd - 115, 1300, 1390, rail)
        F.box(lo, hi, cd + 35, cd + 40, 1300, 1390, rail)
    top = decks[-1] + 100
    cols = [(ca - a_out, d0), (ca + a_out - 40, d0), (ca - a_out, back1 - 40), (ca + a_out - 40, back1 - 40),
            (ca - a_out, cd + 100), (ca + a_out - 40, cd + 100)]
    for (a, d) in cols:                                              # heavy columns (40 cm)
        F.box(a, a + 40, d, d + 40, 0, top, yel)
    for z in (225, 675, 1100):                                       # ties along the arms under the decks
        for s in (-1, 1):
            lo, hi = sorted((ca + s * a_in, ca + s * a_out))
            F.box(lo + 10, hi - 10, d0, back1, z, z + 16, dk)
    for a in (ca - a_out - 50, ca + a_out + 10):                     # caged ladders up the front columns
        F.box(a, a + 40, d0, d0 + 4, 0, decks[-1], lad)
        for z in range(250, decks[-1], 250):
            F.box(a - 4, a + 44, d0 - 40, d0 + 4, z, z + 6, lad)
    l0, l1 = ca - 160, ca + 160                                      # the lift, centred behind the back strip
    m0, m1 = back1, min(D - 20, back1 + 260)
    for a in (l0, l1 - 50):
        F.box(a, a + 50, m0 + 100, m0 + 160, 0, top + 200, dk)       # its two columns
    F.box(l0 + 60, l1 - 60, m0 + 20, m1 - 20, 1288, 1300, grate)     # the car, at the cockpit deck
    F.box(l0 + 60, l1 - 60, m1 - 24, m1 - 20, 1300, 1400, rail)
    F.box(l0 + 60, l0 + 64, m0 + 20, m1 - 20, 1300, 1400, rail)
    F.box(l1 - 64, l1 - 60, m0 + 20, m1 - 20, 1300, 1400, rail)
    F.box(l0 - 20, l1 + 20, m0, m1, top + 200, top + 360, mat_col("#3c4458"))  # the machinery house
    for a in (ca - 40, ca + 30):
        F.box(a, a + 6, m0 + 120, m0 + 126, 1400, top + 200, mat_col("#15171c"))  # cables
    for z in decks:                                                  # landings from the lift to the back strip
        F.box(l0 + 60, l1 - 60, back1 - 5, m0 + 20, z - 12, z, grate)
    for a in (ca - 300, ca + 240):                                   # hose reels on the floor at the back
        F.box(a - 30, a + 30, D - 80, D - 40, 0, 60, mat_col("#8a2a22"))



def shower_stall(F, H):
    """A shower: the hub's shower sprite on its back wall, a tiled tray, two partitions; open at the front."""
    tile, tray = mat_col("#c9d3d8"), mat_col("#e6ecee")
    H = max(H, 200)
    F.box(0, F.A, 0, F.D, 0, 6, tray)
    F.box(0, 6, 0, F.D, 6, H, tile)
    F.box(F.A - 6, F.A, 0, F.D, 6, H, tile)
    p = spr("shower")
    W = F.world
    MESH.quad([W(6, F.D - 1, 6), W(F.A - 6, F.D - 1, 6), W(F.A - 6, F.D - 1, H), W(6, F.D - 1, H)], bb_uv(p), mat_img(p))


def wc_stall(F, H):
    """A toilet stall: partitions either side, its door (the hub's stall sprite) on the front, raised off the floor."""
    pan = mat_col("#7d8a96")
    H = max(H, 200)
    F.box(0, 5, 0, F.D, 15, H, pan)
    F.box(F.A - 5, F.A, 0, F.D, 15, H, pan)
    F.box(0, F.A, F.D - 5, F.D, 15, H, pan)
    p = spr("stall")
    F.box(5, F.A - 5, 0, 4, 15, H, {"front": mat_img(p), "back": pan, "left": pan, "right": pan, "top": pan}, {"front": bb_uv(p)})
    F.box(F.A / 2 - 20, F.A / 2 + 20, F.D - 60, F.D - 8, 0, 42, mat_col("#eef2f4"))



# ---------------------------------------------------------------- the lobby's furniture, modelled (2026-10-23, the Developer:
# "a lot of the furniture is placeholder and looks wrong": room by room, the lobby first)
FABRIC, FABRIC_HI, FABRIC_LO = "#34406a", "#46548a", "#232b48"
LEG, WOOD_HI = "#1c1f27", "#8a6444"


def _legs(F, inset, size, z1, mat, a0=0.0, a1=None, d0=0.0, d1=None):
    a1 = F.A if a1 is None else a1
    d1 = F.D if d1 is None else d1
    for (a, d) in ((a0 + inset, d0 + inset), (a1 - inset - size, d0 + inset), (a0 + inset, d1 - inset - size), (a1 - inset - size, d1 - inset - size)):
        F.box(a, a + size, d, d + size, 0, z1, mat)


def sofa2(F, H, seats=None):
    """A lounge sofa: dark legs, a plinth, the seat cushions (one per place, a seam between, their fronts a shade
    darker), a back cushion per place leaning on the frame, padded arms with a rolled top, a piping line."""
    top, side, low, leg = mat_col(FABRIC_HI), mat_col(FABRIC), mat_col(FABRIC_LO), mat_col(LEG)
    S = {"top": top, "front": side, "back": low, "left": side, "right": side, "bottom": low}
    H = max(H, 40)
    arm = 14
    n = seats or max(1, round((F.A - 2 * arm) / 62))
    _legs(F, 6, 6, 6, leg)
    F.box(2, F.A - 2, 2, F.D - 2, 6, 16, {"top": low, "front": low, "back": low, "left": low, "right": low})       # the plinth
    w = (F.A - 2 * arm) / n
    for k in range(n):                                                                                           # seat cushions
        a0 = arm + k * w + 1.5
        F.box(a0, a0 + w - 3, 4, F.D - 22, 16, 26, S)
        F.box(a0 + 1, a0 + w - 4, 3, 5, 17, 25, {"front": low})                                                  # the cushion's rolled front
    F.box(arm, F.A - arm, F.D - 22, F.D - 4, 16, H * 0.55, S)                                                    # the frame behind
    for k in range(n):                                                                                           # back cushions
        a0 = arm + k * w + 2
        F.box(a0, a0 + w - 4, F.D - 22, F.D - 12, 26, H + 6, S)
    for a in (0, F.A - arm):                                                                                     # the arms
        F.box(a, a + arm, 2, F.D - 2, 16, 32, S)
        F.box(a + 1, a + arm - 1, 1, F.D - 3, 32, 35, {"top": top, "front": side, "back": side, "left": side, "right": side})
    F.box(arm, F.A - arm, 3.5, 4, 25.5, 26.5, mat_col("#c9973f"))                                                 # piping


def armchair2(F, H):
    sofa2(F, H, seats=1)


def chair2(x, y, face, colour=FABRIC, w=32, high=False):
    """A mess / office chair at a seat point: four legs, a padded seat, a framed back (opposite the sitter's view)."""
    fx, fy = -math.sin(face), -math.cos(face)
    facing = "N" if fy < -0.5 else "S" if fy > 0.5 else ("E" if fx > 0 else "W")
    F = Frame([x - w / 2, y - w / 2, w, w], facing)
    frame, pad, padhi = mat_col(LEG), mat_col(colour), mat_col(FABRIC_HI)
    _legs(F, 2, 3, 18, frame)
    F.box(1, F.A - 1, 1, F.D - 2, 18, 21, frame)
    F.box(2, F.A - 2, 2, F.D - 4, 21, 25, {"top": padhi, "front": pad, "back": pad, "left": pad, "right": pad})
    F.box(1, 3, F.D - 4, F.D - 1, 18, 50 if high else 44, frame)                                                 # back posts
    F.box(F.A - 3, F.A - 1, F.D - 4, F.D - 1, 18, 50 if high else 44, frame)
    F.box(3, F.A - 3, F.D - 4, F.D - 1, 28, 46 if high else 42, {"top": padhi, "front": pad, "back": frame, "left": pad, "right": pad})


def crt_tv(F, H):
    """The lobby's TV (1998): a low wooden cabinet with a VCR on its shelf, a deep CRT set on top, its screen lit."""
    wood, woodhi, blk, grey = mat_col(WOOD), mat_col(WOOD_HI), mat_col("#18191e"), mat_col("#3a3d46")
    W = {"top": woodhi, "front": wood, "back": wood, "left": wood, "right": wood}
    F.box(0, F.A, 4, F.D - 4, 0, 6, blk)                                                                         # plinth
    F.box(0, F.A, 2, F.D - 2, 6, 44, W)                                                                          # the cabinet
    F.box(4, F.A - 4, 1, 2, 10, 24, {"front": blk})                                                              # its open shelf
    F.box(F.A * 0.25, F.A * 0.75, 2, 18, 12, 20, {"top": grey, "front": blk, "left": blk, "right": blk})          # the VCR
    F.box(F.A * 0.62, F.A * 0.7, 1.5, 2, 15, 17, mat_col("#6fe08a", 2.0))                                         # its clock
    for a in (F.A * 0.25, F.A * 0.5):                                                                           # cabinet doors' handles
        F.box(a - 2, a + 2, 1, 2, 30, 34, mat_col("#c9973f"))
    a0, a1 = F.A * 0.12, F.A * 0.88
    F.box(a0, a1, 6, F.D - 2, 44, 104, {"top": grey, "front": blk, "back": grey, "left": grey, "right": grey})    # the CRT
    F.box(a0 + 6, a1 - 6, 5, 6, 50, 96, mat_col("#5a8fc0", 1.4))                                                  # its screen
    F.box(a1 - 20, a1 - 8, 5.5, 6, 52, 60, mat_col("#ff5a4a", 1.5))                                               # the power lamp


def coffee_table2(F, H):
    """A low table: the hub's table top (papers, a mug), four legs, a lower shelf with magazines."""
    p = spr("low_table")
    wood, woodhi, leg = mat_col(WOOD), mat_col(WOOD_HI), mat_col(LEG)
    H = max(H, 26)
    _legs(F, 3, 5, H - 4, leg)
    F.box(4, F.A - 4, 4, F.D - 4, 7, 9, {"top": wood, "front": wood, "back": wood, "left": wood, "right": wood})  # the shelf
    F.box(10, F.A * 0.6, 8, F.D * 0.5, 9, 11, mat_col("#c8bba0"))                                                 # magazines
    F.box(0, F.A, 0, F.D, H - 4, H, {"top": mat_img(p), "front": woodhi, "back": wood, "left": wood, "right": wood},
          {"top": top_uv(p, "S")})


def notice2(F, H):
    """A cork notice board on the wall (2.0 m x 1.0 m, 10 cm deep): a wooden frame, the cork, pinned papers."""
    frame, cork = mat_col(WOOD), mat_col("#a8794a")
    z0, z1 = 90, 190
    F.box(0, F.A, F.D - 6, F.D, z0, z1, frame)
    F.box(5, F.A - 5, F.D - 7, F.D - 6, z0 + 5, z1 - 5, cork)
    papers = [(12, 120, 32, 40, "#efe9d6"), (52, 150, 28, 30, "#f2e3a0"), (90, 110, 36, 46, "#efe9d6"), (134, 140, 30, 36, "#cfe0f0"),
              (170, 105, 24, 30, "#efe9d6")]
    for (a, z, w, h, col) in papers:
        if a + w < F.A - 6:
            F.box(a, a + w, F.D - 7.5, F.D - 7, z, min(z + h, z1 - 6), mat_col(col))
            F.box(a + w / 2 - 1.5, a + w / 2 + 1.5, F.D - 8.5, F.D - 7.5, min(z + h, z1 - 6) - 5, min(z + h, z1 - 6) - 2, mat_col("#d23a2a"))


def archive2(F, H):
    """The ARCHIVE: a bank of steel filing cabinets (one per 45 cm), four drawers each with a pull and a label card,
    box files and a lamp on top."""
    body, top, dark, card = mat_col("#6c7488"), mat_col("#8a93a8"), mat_col("#3b4152"), mat_col("#efe9d6")
    H = max(H, 110)
    n = max(1, round(F.A / 45))
    w = F.A / n
    for k in range(n):
        a0 = k * w + 1
        F.box(a0, a0 + w - 2, 0, F.D - 4, 0, H, {"top": top, "front": body, "back": dark, "left": dark, "right": dark})
        for j in range(4):
            z = 6 + j * (H - 10) / 4
            F.box(a0 + 3, a0 + w - 5, -1, 0, z + 2, z + (H - 10) / 4 - 2, mat_col("#7c859a"))
            F.box(a0 + w / 2 - 6, a0 + w / 2 + 4, -2, -1, z + (H - 10) / 8 - 1, z + (H - 10) / 8 + 1, dark)
            F.box(a0 + w / 2 - 5, a0 + w / 2 + 3, -1.5, -1, z + (H - 10) / 8 + 3, z + (H - 10) / 8 + 7, card)
    cols = ["#2f4f7a", "#6b4a32", "#4d5638", "#7a6a30"]
    for k in range(int(F.A // 14)):  # box files along the top
        if k % 5 == 4:
            continue
        a = 4 + k * 14
        F.box(a, a + 11, 6, F.D - 10, H, H + 26, mat_col(cols[k % len(cols)]))


def water_cooler(F, H):
    """A water cooler: a white body, a blue bottle upside down on top, two taps, a drip tray."""
    body, blue, grey = mat_col("#e4e7ea"), mat_col("#6fa8d8", 0.3), mat_col("#9aa0a8")
    F.box(2, F.A - 2, 2, F.D - 2, 0, 95, {"top": body, "front": body, "back": grey, "left": body, "right": body})
    F.box(F.A * 0.2, F.A * 0.8, F.D * 0.2, F.D * 0.8, 95, 135, blue)
    F.box(F.A * 0.3, F.A * 0.45, -2, 2, 70, 75, mat_col("#3a6ed0"))
    F.box(F.A * 0.55, F.A * 0.7, -2, 2, 70, 75, mat_col("#d23a2a"))
    F.box(F.A * 0.25, F.A * 0.75, -4, 4, 55, 57, grey)

# label -> builder(F, H, prop)
# ---------------------------------------------------------------- the modelled furniture (tools/blender/furniture.py)
# (the Developer 2026-10-24: "redo new assets ... properly, get GPT to review them. Don't reuse stuff as you seem to
# chop it in"): in the base, a label with a modelled asset places an instance of it (its mesh shared) at the prop's
# footprint centre, turned to its facing (and its "turn", degrees, for the TV corner's arc).
LIB = os.path.join(ROOT, "tools", "blender", "assets", "furniture.blend")
ASSET_OF = {"MESS TABLE": "mess_table", "POOL": "pool_table", "SOFA": "sofa", "ARMCHAIR": "armchair",
            "COFFEE TABLE": "coffee_table", "TV": "tv_unit", "BENCH": "bench", "PLANT": "plant", "FOUNTAIN": "water_cooler",
            "ARCHIVE": "archive_desk", "NOTICE": "notice_board", "JUKEBOX": "jukebox", "PEEPMASTER": "vending",
            "BOARD": "mission_board", "WATCH": "mission_watch", "PILASTER": "pilaster", "VENT": "vent", "BIN": "waste_bin",
            "SUPPLY CRATES": "supply_crates", "RADIO": "radio_set", "CLOCK": "wall_clock", "FLOOR LAMP": "floor_lamp", "DUFFEL": "duffel"}
YAW = {"S": 0.0, "N": 180.0, "E": 90.0, "W": -90.0}
ASSETS = {}


def load_assets():
    if D.get("plan") != "base" or not os.path.exists(LIB):
        return
    with bpy.data.libraries.load(LIB, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("asset_")]
    for o in dst.objects:
        if o is not None:
            ASSETS[o.name[6:]] = o


def place(asset, cx, cy, yaw_deg):
    src = ASSETS[asset]
    o = bpy.data.objects.new("%s_%d" % (asset, len(bpy.context.scene.objects)), src.data)
    o.location = P(cx, cy, 0)
    o.rotation_euler = (0.0, 0.0, math.radians(yaw_deg))
    bpy.context.scene.collection.objects.link(o)
    return o


def build_prop(p):
    L = p["label"].upper()
    F = Frame([float(v) for v in p["rect"]], p.get("facing", "S"))
    H = float(p.get("height", 40))
    if ASSET_OF.get(L) in ASSETS:
        r = p["rect"]
        o = place(ASSET_OF[L], r[0] + r[2] / 2, r[1] + r[3] / 2, YAW.get(p.get("facing", "S"), 0.0) + float(p.get("turn", 0.0)))
        if p.get("sx"):
            o.scale = (float(p["sx"]), 1.0, 1.0)  # (a model fitted along its width to the footprint)
        return o
    if D.get("plan") == "base":  # (the base's modelled furniture, room by room: the lobby's first)
        if L == "TV": return crt_tv(F, H)
        if L == "SOFA": return sofa2(F, H)
        if L == "ARMCHAIR": return armchair2(F, H)
        if L in ("COFFEE TABLE", "TABLE"): return coffee_table2(F, H)
    if L == "MESS TABLE": return mess_table_single(F) if D.get("plan") == "base" else mess_table(F)
    if L == "BOARD": return mission_board(F) if D.get("plan") == "base" else front_box(F, max(H, 150), "board_console", split=0.36)
    if L == "ARCHIVE": return archive2(F, H) if D.get("plan") == "base" else front_box(F, max(H, 110), "archive", split=0.42)
    if L == "RECRUIT": return front_box(F, max(H, 120), "recruit")
    if L == "PEEPMASTER": return front_box(F, max(H, 140), "asset:assets/lounge/peepmaster.png")
    if L == "WATCH": return front_box(F, max(H, 120), "asset:assets/lounge/mission_watch.png")
    if L == "JUKEBOX": return front_box(F, max(H, 110), "asset:assets/lounge/jukebox.png")
    if L == "PODIUM": return front_box(F, max(H, 110), "podium")
    if L == "DESK":
        if D["room"] == "office" or D.get("plan") != "base":
            return front_box(F, max(H, 95), "exec_desk", split=0.62)
        return front_box(F, max(H, 60), "bed_desk")
    if L == "DESK ROW": return desk_row(F, H)
    if L == "COMMS": return comms_rack(F, max(H, 60))
    if L == "PLINTH": return plinth(F)
    if L == "PLAQUES": return plaques(F, H)
    if L == "FOUNTAIN": return water_cooler(F, H) if D.get("plan") == "base" else fountain(F)
    if L == "FIRE DOOR": return fire_door(F, H)
    if L == "CART": return cart(F)
    if L == "SECURITY DESK": return front_box(F, max(H, 70), "terminal_desk")
    if L == "CARD TABLE": return top_box(F, max(H, 40), "card_table", "S", legs=True)
    if L == "SCREEN": return screen_wall(F, H)
    if L == "SIM": return sim_pod(F, H)
    if L == "COUNTER": return counter(F, H)
    if L == "FRIDGE": return fridge(F, H)
    if L == "RACK": return rack(F, H)
    if L == "LAUNDRY": return laundry(F, H)
    if L == "CONTAINER": return container(F, H)
    if L == "CAGE": return cage(F, H)
    if L == "TRACTOR": return tractor(F, H)
    if L == "FIRE": return fire_point(F, H)
    if L == "BOOTH": return booth(F, H)
    if L == "CRANE": return crane(F, H)
    if L == "BAY": return bay(F, H, p)
    if L == "NOTICE" and D.get("plan") == "base": return notice2(F, H)
    if L == "BED": return top_box(F, max(H, 40), "bed", "S" if F.f in "NS" else ("W" if F.f == "E" else "E"))
    if L in ("SOFA",): return sofa(F, max(H, 40))
    if L in ("ARMCHAIR",): return sofa(F, max(H, 40))
    if L in ("COFFEE TABLE", "TABLE"): return top_box(F, max(H, 22), "low_table", "S", legs=True)
    if L == "POOL": return top_box(F, max(H, 32), "pool_table", "S", sides=WOOD)
    if L == "TV":
        c, k = mat_col("#14161c"), mat_col("#3a6fd0", 1.6)
        F.box(F.A * 0.15, F.A * 0.85, 0, F.D, 0, 20, c)
        F.box(0, F.A, F.D * 0.45, F.D * 0.6, 20, 20 + max(H, 60), c)
        F.box(4, F.A - 4, F.D * 0.45 - 1, F.D * 0.45, 24, 16 + max(H, 60), k)
        return
    if L == "PLANT": return plant(F, H)
    if L == "PILLAR": return plant(F, 90)
    if L == "COLUMN":  # a structural column: the walls' navy, an amber band, a steel foot
        F.box(0, F.A, 0, F.D, 0, 14, mat_col(STEEL_D))
        F.box(4, F.A - 4, 4, F.D - 4, 14, max(H, 300), mat_col(NAVY))
        F.box(2, F.A - 2, 2, F.D - 2, 150, 158, mat_col(AMBER))
        return
    if L == "FLAG": return banner(F, max(H, 170), "flag" if F.A < 90 else "banner_navy")
    if L == "BOOKCASE":
        c = mat_col(WOOD)
        F.box(0, F.A, 0, F.D, 0, max(H, 170), c)
        cols = ["#7a3b30", "#2f4f7a", "#7a6a30", "#3f6a45", "#5a3f70"]
        for sh in range(5):
            z = 16 + sh * (max(H, 170) - 24) / 5
            for k in range(int(F.A // 9)):
                F.box(4 + k * 9, 4 + k * 9 + 7, -1, 4, z, z + 24, mat_col(cols[(k * 3 + sh) % 5]))
        return
    if L == "CABINETS":
        c, dk = mat_col(STEEL), mat_col(STEEL_D)
        F.box(0, F.A, 0, F.D, 0, max(H, 110), c)
        n = max(1, round(F.A / 50))
        for k in range(n):
            F.box(k * F.A / n + 2, (k + 1) * F.A / n - 2, -1, 0, 6, max(H, 110) - 6, dk)
            F.box(k * F.A / n + F.A / n / 2 - 6, k * F.A / n + F.A / n / 2 + 6, -2, -1, max(H, 110) * 0.7, max(H, 110) * 0.72, mat_col(AMBER))
        return
    if L == "CHAIR":
        r = p["rect"]
        return chair_at(r[0] + r[2] / 2, r[1] + r[3] / 2, {"S": math.pi, "N": 0.0, "E": -math.pi / 2, "W": math.pi / 2}[F.f], NAVY, 34)
    if L == "HER CHAIR":
        r = p["rect"]
        return chair_at(r[0] + r[2] / 2, r[1] + r[3] / 2, math.pi, "#1c1c22", 46, high=True)
    if L == "MAP TABLE": return top_box(F, max(H, 45), "map_console", "E", legs=False)
    if L == "WORKBENCH": return top_box(F, max(H, 45), "workbench", "E" if F.f == "E" else "S", sides=STEEL_D)
    if L == "TSF TERMINAL":
        top_box(F, max(H, 45), "terminal_desk", "S", sides=STEEL_D, legs=True)
        F.box(F.A * 0.3, F.A * 0.7, F.D * 0.55, F.D * 0.75, max(H, 45), max(H, 45) + 34, {"front": mat_col("#4fb0e0", 1.4), "back": mat_col(STEEL_D),
              "left": mat_col(STEEL_D), "right": mat_col(STEEL_D), "top": mat_col(STEEL_D)})
        return
    if L == "CRATES": return crates(F, max(H, 50))
    if L == "CUE RACK":
        F.box(0, F.A, F.D - 8, F.D, 40, H, mat_col(WOOD))
        for k in range(6):
            a = 16 + k * (F.A - 32) / 5
            F.box(a - 2, a + 2, F.D - 12, F.D - 8, 50, H - 10, mat_col("#c9a46a"))
        return
    if L == "STAIR POST":
        c, k = mat_col(STEEL_D), mat_col("#ffd27a", 3.0)
        F.box(F.A / 2 - 8, F.A / 2 + 8, F.D / 2 - 8, F.D / 2 + 8, 0, 70, c)
        F.box(F.A / 2 - 9, F.A / 2 + 9, F.D / 2 - 9, F.D / 2 + 9, 70, 80, k)
        return
    if L == "LOCKERS": return front_box(F, max(H, 170), "lockers_side")
    if L == "LOCKER": return front_box(F, max(H, 150), "bed_locker")
    if L == "WARDROBE": return front_box(F, max(H, 180), "wardrobe_front")
    if L == "BENCH": return top_box(F, max(H, 40), "bench3", "S" if F.A >= F.D else "E", legs=True)
    if L.startswith("SHOWER"): return shower_stall(F, H)
    if L.startswith("STALL"): return wc_stall(F, H)
    if L.startswith("BASIN"): return front_box(F, max(H, 85), "basin_counter")
    if L == "TSF": return tsf_pad(F)
    if L == "GANTRY": return gantry(F, max(H, 300))
    if L in ("DEAD FLOOR", "INSIGNIA"):
        return
    # anything else: a plain cabinet in the hub's steel
    F.box(0, F.A, 0, F.D, 0, max(H, 30), mat_col(STEEL))
    print("   (no recipe: %s)" % p["label"])


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    load_assets()
    for p in D["props"]:
        build_prop(p)
    props = D["props"]
    for s in D["seats"]:  # chairs on the seats that aren't on a sofa or bench (the mess table's are built here)
        x, y = s["at"]
        on = [p for p in props if p["rect"][0] - 2 <= x <= p["rect"][0] + p["rect"][2] + 2 and p["rect"][1] - 2 <= y <= p["rect"][1] + p["rect"][3] + 2]
        if on and on[0]["label"].upper() != "MESS TABLE":
            continue
        brief = s.get("group") == "brief"
        chair_at(x, y, s["face"], NAVY, 40 if brief else 32, high=brief)
    for z in D.get("zones", []):
        lane(z["rect"], 9 if D.get("plan") == "base" else 6)
    for dc in D.get("decor", []):
        lab = (dc.get("label") or "").lower()
        if lab == "insignia":
            decal(dc["rect"], "floor_insignia")
        elif lab in ("projector screen", "briefing screen"):
            # the hub briefing art's own screen: OPERATION IRONWALL, the tactical map (hub_cuts/briefing_map.png)
            r0 = dc["rect"]; line = dc.get("line", r0[1] + r0[3])
            F = Frame([r0[0] - 10, line, r0[2] + 20, 6], "S")
            F.box(0, F.A, 0, 6, FH * 0.22, FH * 0.92, mat_col("#1a2033"))
            wall_panel([r0[0], 0, r0[2], 0], line + 6, FH * 0.26, FH * 0.88, "cut:briefing_map")
        elif lab == "grime":  # a soft dark strip along a wall's foot (side: the wall it fades from)
            r = dc["rect"]
            p = os.path.join(ROOT, "tools", "lobby_art_src", "base", "grime.png")
            uv = {"N": [(0, 0), (1, 0), (1, 1), (0, 1)], "S": [(0, 1), (1, 1), (1, 0), (0, 0)],
                  "W": [(0, 0), (0, 1), (1, 1), (1, 0)], "E": [(1, 0), (1, 1), (0, 1), (0, 0)]}[dc.get("side", "N")]
            MESH.quad([(r[0], r[1] + r[3], 0.4), (r[0] + r[2], r[1] + r[3], 0.4), (r[0] + r[2], r[1], 0.4), (r[0], r[1], 0.4)],
                      uv, mat_img(p, alpha=True))
        elif lab == "zone":  # the hub's darker floor panel inside a zone's amber lines
            r = dc["rect"]
            x0, y0, x1, y1 = r[0] + 9, r[1] + 9, r[0] + r[2] - 9, r[1] + r[3] - 9
            T = 256.0  # (the floor's own tiles, darker: in step with the room's)
            MESH.quad([(x0, y1, 0.45), (x1, y1, 0.45), (x1, y0, 0.45), (x0, y0, 0.45)],
                      [(x0 / T, -y1 / T), (x1 / T, -y1 / T), (x1 / T, -y0 / T), (x0 / T, -y0 / T)],
                      mat_img(os.path.join(ROOT, "tools", "lobby_art_src", "base", "floor_dark.png")))
        elif lab == "chevron":  # an amber chevron pointing north (the hub's, in front of the briefing doors)
            r = dc["rect"]
            m = mat_col("#c9a03a")
            cx, w, h = r[0] + r[2] / 2, r[2] / 2, r[3]
            for k in range(2):
                y = r[1] + r[3] - k * h * 0.55
                for sg in (-1, 1):
                    MESH.quad([(cx, y - h * 0.45, 0.62), (cx, y - h * 0.45 + 12, 0.62), (cx + sg * w, y + 12 - h * 0.05, 0.62),
                               (cx + sg * w, y - h * 0.05, 0.62)][::(1 if sg > 0 else -1)], [(0, 0), (1, 0), (1, 1), (0, 1)], m)
        elif lab == "runner" and D.get("plan") == "base":  # (GPT: dark woven runner with ochre edges)
            r = dc["rect"]
            p = os.path.join(ROOT, "tools", "lobby_art_src", "base", "runner.png")
            reps = max(1.0, r[3] / max(1.0, r[2]) / 4.0)
            MESH.quad([(r[0], r[1] + r[3], 0.5), (r[0] + r[2], r[1] + r[3], 0.5), (r[0] + r[2], r[1], 0.5), (r[0], r[1], 0.5)],
                      [(0, 0), (1, 0), (1, reps), (0, reps)], mat_img(p))
        elif lab in ("wear", "mat") and D.get("plan") == "base":  # floor decals: traffic wear at the doors, a mat
            r = dc["rect"]
            p = os.path.join(ROOT, "tools", "lobby_art_src", "base", lab + ".png")
            MESH.quad([(r[0], r[1] + r[3], 0.55), (r[0] + r[2], r[1] + r[3], 0.55), (r[0] + r[2], r[1], 0.55), (r[0], r[1], 0.55)],
                      [(0, 0), (1, 0), (1, 1), (0, 1)], mat_img(p, alpha=(lab == "wear")))
        elif lab == "runner":  # a restrained darker strip down a main route
            r = dc["rect"]
            Frame([r[0], r[1], r[2], r[3]], "S").box(0, r[2], 0, r[3], 0.4, 0.6, {"top": mat_col("#59607a")})
        elif lab == "rug" and D.get("plan") == "base":  # (the base: its own rug, tools/lobby_art_src/base)
            r = dc["rect"]
            p = os.path.join(ROOT, "tools", "lobby_art_src", "base", dc.get("img", "rug") + ".png")
            MESH.quad([(r[0], r[1] + r[3], 0.6), (r[0] + r[2], r[1] + r[3], 0.6), (r[0] + r[2], r[1], 0.6), (r[0], r[1], 0.6)],
                      [(0, 0), (1, 0), (1, 1), (0, 1)], mat_img(p))
        elif lab == "poster":  # a poster on a wall (side N / W / E): from a0 to a1 along it, z0..z1 up it
            p = os.path.join(ROOT, "tools", "lobby_art_src", "base", dc["img"] + ".png")
            a0, a1, z0, z1, ln = dc["a0"], dc["a1"], dc["z0"], dc["z1"], dc["line"]
            if dc["side"] == "N":
                pts = [(a0, ln + 2, z0), (a1, ln + 2, z0), (a1, ln + 2, z1), (a0, ln + 2, z1)]
            elif dc["side"] == "W":
                pts = [(ln + 2, a1, z0), (ln + 2, a0, z0), (ln + 2, a0, z1), (ln + 2, a1, z1)]
            else:
                pts = [(ln - 2, a0, z0), (ln - 2, a1, z0), (ln - 2, a1, z1), (ln - 2, a0, z1)]
            MESH.quad(pts, [(0, 0), (1, 0), (1, 1), (0, 1)], mat_img(p))
        elif lab in ("rug", "rag rug"):
            decal(dc["rect"], "rug" if lab == "rug" else "rag_rug")
        elif lab == "window strip":
            wall_panel(dc["rect"], dc.get("line", dc["rect"][1] + dc["rect"][3]), FH * 0.35, FH * 0.85, "window_strip")
        elif lab == "banner navy":
            wall_panel(dc["rect"], dc.get("line", dc["rect"][1] + dc["rect"][3]), FH * 0.3, FH * 0.9, "banner_navy", alpha=True)
    me = bpy.data.meshes.new("props")
    MESH.bm.to_mesh(me)
    MESH.bm.free()
    for m in MESH.mats:
        me.materials.append(m)
    o = bpy.data.objects.new("props", me)
    bpy.context.collection.objects.link(o)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_image_format="AUTO")
    print("lobby3d_props built", OUT, len(me.polygons), "faces,", len(MESH.mats), "materials")


build()
