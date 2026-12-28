"""THE 6 x 6 m TEST ROOM (2026-10-24, the Developer: "Scrap everything. Build just one 6 x 6 metre test room in Blender,
using the new orthographic camera but the original military-base / industrial art style from the original lobby.
Utilise GPT and Meshy where necessary ... make sure everything is textured to the same standard and style, i.e. no
solid sheer colors. Give the room one south door that is animated").

  blender -b --python tools/blender/testroom.py -- [--anim]

Every surface wears GPT-painted art in the hub's style (docs/gpt/images/testroom-*.png: wall, floor, door, trim sheet,
mission board); the furniture is Meshy image-to-3D from GPT concept paintings (models-inbox/testroom-*.glb), so its
textures are the paintings themselves. The camera is the game's: orthographic, 38 degrees down, from the south.
Walls: the north full height; the east / west straight, read as the hub's dark wall strips; the south is a
cutaway rim (0.9 m) with the door in it - a double sliding blast door whose leaves part into the rim, flanked by two
pilasters with amber beacons that spin while it moves.
Out: tools/blender/assets/testroom.blend, docs/media/testroom/testroom_still.png, and with --anim the door's frames
(docs/media/testroom/frames/) and testroom_door.gif.
Units: metres. x east, y north, z up; the room's floor is x, y in -3..3.
"""
import math, os, sys
import bpy
import bmesh
from mathutils import Vector

ANIM = "--anim" in sys.argv
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
IMG = os.path.join(ROOT, "docs", "gpt", "images")
OUT = os.path.join(ROOT, "docs", "media", "testroom")
TEX = {"wall": "testroom-wall-20261024111429.png", "floor": "testroom-floor-20261024111707.png",
       "door": "testroom-door-20261024111926.png", "trims": "testroom-trims-20261024112243.png",
       "board": "testroom-board-20261024112439.png"}
H = 3.2       # wall height
T = 0.3       # wall thickness
RIM = 0.9     # the south wall's cutaway height
LEAN = 0.0    # the side walls stand straight (leaning, their south ends read as slanted slabs: tried, dropped)
DOOR_W = 2.0  # the south door's opening
POST = 1.55   # the door's beacon posts (low: they stand between the camera and the room)
# the trim sheet's bands (v ranges, Blender v = 0 at the image's bottom)
B_FRAME = (0.80, 0.97)   # gunmetal frame trim
B_COLUMN = (0.52, 0.73)  # navy column face (laid sideways)
B_AMBER = (0.32, 0.45)   # amber floor paint
B_HAZARD = (0.02, 0.24)  # hazard stripes


def mat(name, img=None, emit=0.0, rough=0.85, color=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bs.inputs:
        bs.inputs["Specular IOR Level"].default_value = 0.2
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(IMG, TEX[img]), check_existing=True)
        t.interpolation = "Linear"
        nt.links.new(t.outputs["Color"], bs.inputs["Base Color"])
        if emit:
            nt.links.new(t.outputs["Color"], bs.inputs["Emission Color"])
            bs.inputs["Emission Strength"].default_value = emit
    if color:
        bs.inputs["Base Color"].default_value = color
        if emit:
            bs.inputs["Emission Color"].default_value = color
            bs.inputs["Emission Strength"].default_value = emit
    return m


ART = os.path.join(ROOT, "tools", "lobby_art_src", "testroom")


def mat_art(name, file, emit=0.0, alpha=False):
    """A material from a cropped GPT art piece (tools/lobby_art_src/testroom/): decals use its alpha."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value = 0.9
    if "Specular IOR Level" in bs.inputs:
        bs.inputs["Specular IOR Level"].default_value = 0.1
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(ART, file), check_existing=True)
    t.interpolation = "Linear"
    nt.links.new(t.outputs["Color"], bs.inputs["Base Color"])
    if emit:
        nt.links.new(t.outputs["Color"], bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value = emit
    if alpha:
        nt.links.new(t.outputs["Alpha"], bs.inputs["Alpha"])
        if hasattr(m, "blend_method"):
            m.blend_method = "BLEND"
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = "BLENDED"
    return m


def mat_paint(name):
    """The floor paint: the trim sheet's amber and hazard bands, desaturated and darkened (worn, not fresh)."""
    m = mat(name, "trims")
    nt = m.node_tree
    t = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
    hs = nt.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Saturation"].default_value = 0.72
    hs.inputs["Value"].default_value = 0.82
    nt.links.new(t.outputs["Color"], hs.inputs["Color"])
    nt.links.new(hs.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    return m


class Mesh:
    def __init__(s, name):
        s.name, s.bm, s.mats = name, bmesh.new(), []
        s.uv = s.bm.loops.layers.uv.new("UVMap")

    def quad(s, pts, uvs, m):
        if m not in s.mats:
            s.mats.append(m)
        f = s.bm.faces.new([s.bm.verts.new(p) for p in pts])
        f.material_index = s.mats.index(m)
        for lp, uv in zip(f.loops, uvs):
            lp[s.uv].uv = uv
        return f

    def obj(s, parent=None):
        me = bpy.data.meshes.new(s.name)
        s.bm.normal_update()
        s.bm.to_mesh(me)
        s.bm.free()
        for m in s.mats:
            me.materials.append(m)
        o = bpy.data.objects.new(s.name, me)
        bpy.context.scene.collection.objects.link(o)
        if parent:
            o.parent = parent
        return o


def band_uv(u0, u1, band):
    v0, v1 = band
    return [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]


def box(M, x0, x1, y0, y1, z0, z1, faces):
    """faces: {"n","s","e","w","top"}: (material, uv function(face) -> 4 uvs) for each face built."""
    P = {
        "s": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
        "n": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
        "e": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
        "w": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
        "top": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
    }
    for k, (m, uvf) in faces.items():
        M.quad(P[k], uvf(P[k]), m)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    m_wall, m_floor, m_trim, m_board = mat("wall", "wall"), mat("floor", "floor"), mat("trims", "trims"), mat("board", "board", 0.35)
    m_door = mat("door", "door", rough=0.7)
    m_lamp = mat_art("sconce", "sconce.png", emit=0.7)
    m_beacon = mat_art("beacon", "beacon.png", emit=0.0)
    m_paint = mat_paint("floor_paint")
    m_vent, m_panel = mat_art("vent", "vent.png"), mat_art("panel", "panel.png", emit=0.15)
    m_pl_board, m_pl_arch = mat_art("plaque_board", "plaque_board.png"), mat_art("plaque_archive", "plaque_archive.png")
    m_gw, m_gd = mat_art("grime_wall", "grime_wall.png", alpha=True), mat_art("grime_door", "grime_door.png", alpha=True)
    m_gk, m_gs = mat_art("grime_desk", "grime_desk.png", alpha=True), mat_art("grime_spots", "grime_spots.png", alpha=True)
    # ------------------------------------------------ the floor: the hub's tiles (60 cm, 4 to the texture)
    F = Mesh("floor")
    F.quad([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [(-3 / 2.4, -3 / 2.4), (3 / 2.4, -3 / 2.4), (3 / 2.4, 3 / 2.4), (-3 / 2.4, 3 / 2.4)], m_floor)
    # the hub's floor language (GPT review): every zone a closed outline with clipped corners; the door's approach lane
    # with a chevron pointing in; a hazard band at the threshold. All in worn, duller floor paint.
    def stripe(x0, y0, x1, y1, w=0.1, m=None):
        L = math.hypot(x1 - x0, y1 - y0)
        dx, dy = (x1 - x0) / L, (y1 - y0) / L
        nx, ny = -dy * w / 2, dx * w / 2
        F.quad([(x0 - nx, y0 - ny, 0.003), (x1 - nx, y1 - ny, 0.003), (x1 + nx, y1 + ny, 0.003), (x0 + nx, y0 + ny, 0.003)],
               band_uv(0, L / 1.0, B_AMBER), m or m_paint)
    def zone(x0, y0, x1, y1, c=0.25):
        pts = [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]
        for k in range(8):
            stripe(*pts[k], *pts[(k + 1) % 8])
    zone(-2.85, -0.25, -0.2, 2.4)    # the lounge
    zone(0.3, 1.2, 2.85, 2.9)        # the workstation
    for x in (-1.1, 1.1):
        stripe(x, -2.95, x, -1.0)    # the door's approach lane
    for k in range(2):               # its chevron, pointing in
        y = -2.1 + k * 0.32
        stripe(-0.45, y, 0.0, y + 0.3, 0.09)
        stripe(0.0, y + 0.3, 0.45, y, 0.09)
    F.quad([(-1.0, -2.98, 0.004), (1.0, -2.98, 0.004), (1.0, -2.7, 0.004), (-1.0, -2.7, 0.004)], band_uv(0, 2.0 / 0.6, B_HAZARD), m_paint)
    # the grime (GPT decals): along the north and side walls' feet, the door's traffic, the desk's chair, the lounge
    def decal(x0, y0, x1, y1, m, rot=0, z=0.005):
        uv = [(0, 0), (1, 0), (1, 1), (0, 1)]
        uv = uv[rot:] + uv[:rot]
        F.quad([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], uv, m)
    for x in (-3.0, -1.0, 1.0):
        decal(x, 2.55, x + 2.0, 3.0, m_gw, 2)          # (its dark edge against the north wall)
    for y in (-3.0, -1.0, 1.0):  # (the side walls: three 2 m runs each, not one stretched strip)
        decal(-3.0, y, -2.6, y + 2.0, m_gw, 3)  # (the strip's dark edge against the wall)
        decal(2.6, y, 3.0, y + 2.0, m_gw, 1)
    decal(-1.3, -2.95, 1.3, -1.6, m_gd)
    decal(0.75, 1.3, 2.35, 2.1, m_gk)
    decal(-1.9, -0.05, -0.6, 0.6, m_gs)
    # floor vents (GPT art, top-down)
    for (vx, vy) in ((0.9, -0.6), (-2.4, -1.7)):
        F.quad([(vx - 0.3, vy - 0.2, 0.006), (vx + 0.3, vy - 0.2, 0.006), (vx + 0.3, vy + 0.2, 0.006), (vx - 0.3, vy + 0.2, 0.006)],
               [(0, 0), (1, 0), (1, 1), (0, 1)], m_vent)
    F.obj()
    # ------------------------------------------------ the walls
    W = Mesh("walls")
    wuv = lambda a0, a1, z0, z1: [(a0 / 3.0, z0 / H), (a1 / 3.0, z0 / H), (a1 / 3.0, z1 / H), (a0 / 3.0, z1 / H)]
    cap = lambda pts: band_uv(0, max(abs(pts[1][0] - pts[0][0]), abs(pts[1][1] - pts[0][1])) / 1.5, B_FRAME)
    # north: full height, its inner face the wall art, its top a gunmetal cap
    W.quad([(-3 - T, 3, 0), (3 + T, 3, 0), (3 + T, 3, H), (-3 - T, 3, H)][::1], wuv(-3 - T, 3 + T, 0, H), m_wall)
    W.quad([(-3 - T, 3, H), (3 + T, 3, H), (3 + T, 3 + T, H), (-3 - T, 3 + T, H)], band_uv(0, 6.6 / 1.5, B_FRAME), m_trim)
    # east / west: leaning in at the top (the inner face, the cap, the end on the south rim)
    for sg in (-1, 1):
        xb = sg * 3.0
        xt = sg * (3.0 - LEAN)
        y0, y1 = -3.0, 3.0
        inner = [(xb, y0 if sg > 0 else y1, 0), (xb, y1 if sg > 0 else y0, 0), (xt, y1 if sg > 0 else y0, H), (xt, y0 if sg > 0 else y1, H)]
        a0, a1 = (y0, y1) if sg > 0 else (-y1, -y0)
        W.quad(inner, wuv(a0, a1, 0, H), m_wall)
        W.quad([(xt, y0, H), (xt + sg * T, y0, H), (xt + sg * T, y1, H), (xt, y1, H)][::sg], band_uv(0, 6.0 / 1.5, B_FRAME), m_trim)
        # the wall's south end: a cut face down to the rim
        W.quad([(xb, y0, 0), (xb + sg * T, y0, 0), (xt + sg * T, y0, H), (xt, y0, H)][::sg], band_uv(0, 1.0, B_FRAME), m_trim)
    # south: the cutaway rim either side of the door, its top a cut cap, its outer face the wall art's lower band
    for (x0, x1) in ((-3 - T, -DOOR_W / 2 - 0.12), (DOOR_W / 2 + 0.12, 3 + T)):
        box(W, x0, x1, -3 - T, -3, 0, RIM, {
            "s": (m_wall, lambda p, x0=x0, x1=x1: wuv(x0, x1, 0, RIM)),
            "n": (m_wall, lambda p, x0=x0, x1=x1: wuv(-x1, -x0, 0, RIM)),
            "top": (m_trim, lambda p, x0=x0, x1=x1: band_uv(0, (x1 - x0) / 1.5, B_FRAME))})
    # the door's frame: posts either side of the opening and the threshold
    for (x0, x1) in ((-DOOR_W / 2 - 0.12, -DOOR_W / 2), (DOOR_W / 2, DOOR_W / 2 + 0.12)):
        box(W, x0, x1, -3 - T - 0.04, -3 + 0.04, 0, RIM + 0.06, {
            "s": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)), "n": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)),
            "e": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)), "w": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)),
            "top": (m_trim, lambda p: band_uv(0, 0.3, B_FRAME))})
    box(W, -DOOR_W / 2, DOOR_W / 2, -3 - T, -3, 0, 0.02, {"top": (m_trim, lambda p: band_uv(0, DOOR_W / 1.5, B_FRAME))})
    for yy in (-3 - T / 2 - 0.07, -3 - T / 2 + 0.05):   # the track the leaves run in: two rails in the sill
        box(W, -DOOR_W / 2, DOOR_W / 2, yy, yy + 0.02, 0.02, 0.035, {"top": (m_trim, lambda p: band_uv(0, 2.0, B_HAZARD)),
            "s": (m_trim, lambda p: band_uv(0, 2.0, B_FRAME)), "n": (m_trim, lambda p: band_uv(0, 2.0, B_FRAME))})
    for sg in (-1, 1):                                   # inner jambs: a second, recessed layer either side
        xj = sg * (DOOR_W / 2 - 0.05)
        box(W, min(xj, xj + sg * 0.05), max(xj, xj + sg * 0.05), -3 - T + 0.02, -3 - 0.02, 0.02, RIM, {
            "e" if sg < 0 else "w": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)), "top": (m_trim, lambda p: band_uv(0, 0.2, B_FRAME))})
    walls = W.obj()
    # ------------------------------------------------ pilasters: the hub's navy columns, amber sconces, beacons by the door
    def pilaster(name, x, y, facing, sconce=True, beacon=False):
        Pm = Mesh(name)
        hw, d = 0.2, 0.18
        col = lambda p: [(0, B_COLUMN[0]), (0, B_COLUMN[1]), (H / 1.6, B_COLUMN[1]), (H / 1.6, B_COLUMN[0])]  # (the band sideways)
        if facing == "S":
            box(Pm, x - hw, x + hw, y - d, y, 0, H, {"s": (m_trim, col), "e": (m_trim, col), "w": (m_trim, col),
                                                    "top": (m_trim, lambda p: band_uv(0, 0.3, B_FRAME))})
            if sconce:
                box(Pm, x - 0.1, x + 0.1, y - d - 0.08, y - d, 1.86, 2.22, {"s": (m_lamp, lambda p: [(0, 0), (1, 0), (1, 1), (0, 1)]), "e": (m_trim, lambda p: band_uv(0, .1, B_FRAME)),
                                                                     "w": (m_trim, lambda p: band_uv(0, .1, B_FRAME)), "top": (m_trim, lambda p: band_uv(0, .1, B_FRAME))})
        else:  # facing N (the door's pilasters, on the rim: seen from behind and above)
            box(Pm, x - hw, x + hw, y, y + d, 0, POST, {"n": (m_trim, col), "s": (m_trim, col), "e": (m_trim, col), "w": (m_trim, col),
                                                          "top": (m_trim, lambda p: band_uv(0, 0.3, B_FRAME))})
        o = Pm.obj()
        if beacon:  # an amber beacon on top: a dome and a lamp that spin while the door moves
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.09, depth=0.08, location=(x, y + d / 2, POST + 0.04))
            base = bpy.context.object
            base.data.materials.append(m_trim)
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.075, depth=0.12, location=(x, y + d / 2, POST + 0.14))
            dome = bpy.context.object
            dome.data.materials.append(m_beacon)  # (the lens art wraps it: the cylinder's own UVs)
            return o, dome
        return o, None
    for (x, sc_) in ((-2.95 + 0.2, True), (2.95 - 0.2, True), (0.05, True)):
        pilaster("pilaster_n%.1f" % x, x, 3.0, "S", sc_)
    _, dome_l = pilaster("pilaster_door_l", -DOOR_W / 2 - 0.32, -3.0, "N", beacon=True)
    _, dome_r = pilaster("pilaster_door_r", DOOR_W / 2 + 0.32, -3.0, "N", beacon=True)
    # ------------------------------------------------ the mission board (GPT art), on the north wall's west half
    B = Mesh("board")
    bx0, bx1, bz0, bz1 = -2.55, -0.4, 0.95, 0.95 + 2.15 / 1.5
    box(B, bx0 - 0.04, bx1 + 0.04, 2.92, 3.0, bz0 - 0.04, bz1 + 0.04, {"s": (m_trim, lambda p: band_uv(0, 1.4, B_FRAME)),
        "e": (m_trim, lambda p: band_uv(0, .1, B_FRAME)), "w": (m_trim, lambda p: band_uv(0, .1, B_FRAME)), "top": (m_trim, lambda p: band_uv(0, 1.4, B_FRAME))})
    B.quad([(bx0, 2.915, bz0), (bx1, 2.915, bz0), (bx1, 2.915, bz1), (bx0, 2.915, bz1)], [(0, 0), (1, 0), (1, 1), (0, 1)], m_board)
    def wallplate(x0, x1, z0, z1, m, y=2.985):
        B.quad([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], [(0, 0), (1, 0), (1, 1), (0, 1)], m)
    wallplate(-1.95, -1.0, 2.5, 2.5 + 0.95 * 148 / 470, m_pl_board, 2.91)   # MISSION BOARD over the board
    wallplate(1.1, 2.0, 2.3, 2.3 + 0.9 * 143 / 419, m_pl_arch)              # ARCHIVE over the terminal
    wallplate(0.42, 0.42 + 0.34, 1.35, 1.35 + 0.34 * 467 / 268, m_panel)    # a service panel
    B.obj()
    # ------------------------------------------------ the door: two leaves (the door art's halves), cut at the rim
    leaves = []
    for half in (-1, 1):
        Lm = Mesh("door_" + ("L" if half < 0 else "R"))
        x0, x1 = (-DOOR_W / 2, 0.0) if half < 0 else (0.0, DOOR_W / 2)
        u0, u1 = (0.0, 0.5) if half < 0 else (0.5, 1.0)
        vtop = (RIM - 0.02) / 2.4  # (the art is a 2.4 m door: its lower part shows below the cut)
        y0, y1 = -3 - T / 2 - 0.04, -3 - T / 2 + 0.04
        z0, z1 = 0.02, RIM - 0.02
        Lm.quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(u0, 0), (u1, 0), (u1, vtop), (u0, vtop)], m_door)
        Lm.quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(u1, 0), (u0, 0), (u0, vtop), (u1, vtop)], m_door)
        Lm.quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], band_uv(0, 0.7, B_FRAME), m_trim)
        o = Lm.obj()
        leaves.append(o)
    # ------------------------------------------------ the furniture: Meshy models of GPT's paintings
    def meshy(name, width, at, yaw, height=None, depth=None):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models-inbox", name + ".glb"))
        new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        for o in [o for o in bpy.data.objects if o not in before and o.type != "MESH"]:
            for c in o.children:
                c.parent = None
        bpy.ops.object.select_all(action="DESELECT")
        for o in new:
            o.select_set(True)
        bpy.context.view_layer.objects.active = new[0]
        if len(new) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bb = [Vector(c) for c in o.bound_box]
        mn = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
        mx = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
        k = (height / (mx.z - mn.z)) if height else (width / (mx.x - mn.x))
        o.data.transform(__import__("mathutils").Matrix.Translation(-Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))))
        o.scale = (k, (depth / (mx.y - mn.y)) if depth else k, k)  # (depth: a model Meshy made too deep, squashed to it)
        o.rotation_mode = "XYZ"  # (glTF imports come in quaternion mode: euler rotations were ignored)
        o.rotation_euler = (0, 0, math.radians(yaw))
        o.location = (at[0], at[1], 0)
        o.name = name
        for m in o.data.materials:
            if m and m.use_nodes:
                bs = m.node_tree.nodes.get("Principled BSDF")
                if bs:
                    bs.inputs["Metallic"].default_value = 0.0
                    bs.inputs["Roughness"].default_value = 0.85
        for d in [d for d in bpy.data.objects if d not in before and d.type != "MESH"]:
            bpy.data.objects.remove(d)
        return o
    meshy("testroom-terminal", 2.2, (1.55, 2.5), 0, depth=0.9)
    meshy("testroom-sofa", 2.0, (-1.4, 1.75), 0)
    meshy("testroom-table", 1.05, (-1.4, 0.75), 0)
    meshy("testroom-plant", None, (-2.62, 2.62), 0, height=1.1)
    meshy("testroom-plant", None, (2.55, -2.45), 30, height=1.0)
    # ------------------------------------------------ light: cool dim ambient, warm sconce pools, a soft overhead
    w = bpy.data.worlds.new("world")
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    bg.inputs[0].default_value = (0.16, 0.19, 0.27, 1)  # (the ambient light: cool)
    bg.inputs[1].default_value = 0.45
    void = nt.nodes.new("ShaderNodeBackground")  # (what the camera sees past the room: the hub's dark void)
    void.inputs[0].default_value = (0.012, 0.016, 0.03, 1)
    lp = nt.nodes.new("ShaderNodeLightPath")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(bg.outputs[0], mix.inputs[1])
    nt.links.new(void.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes["World Output"].inputs[0])
    sc.world = w
    def light(kind, loc, energy, color, size=0.1, rot=None):
        ld = bpy.data.lights.new("L", kind)
        ld.energy = energy
        ld.color = color
        if kind == "AREA":
            ld.size = size
        else:
            ld.shadow_soft_size = size
        lo = bpy.data.objects.new("L", ld)
        lo.location = loc
        if rot:
            lo.rotation_euler = rot
        sc.collection.objects.link(lo)
        return lo
    light("AREA", (0, 0.2, 3.1), 70, (0.82, 0.88, 1.0), size=4.0)
    for x in (-2.75, 0.05, 2.75):
        light("POINT", (x, 2.3, 2.2), 95, (1.0, 0.62, 0.3), size=0.3)
    light("POINT", (1.55, 1.9, 1.2), 12, (0.5, 0.75, 1.0), size=0.3)  # (the terminal's screens)
    beacons = [light("SPOT", (x, -3.0 + 0.09, POST + 0.1), 0, (1.0, 0.55, 0.12), size=0.05) for x in (-DOOR_W / 2 - 0.32, DOOR_W / 2 + 0.32)]
    for b in beacons:
        b.data.spot_size = math.radians(70)
    # ------------------------------------------------ the camera: the game's (orthographic, 38 degrees down, from the south)
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = 8.3
    cam = bpy.data.objects.new("cam", cd)
    t = math.radians(38)
    target = Vector((0, 0.05, 1.25))
    cam.location = target + Vector((0, -math.cos(t), math.sin(t))) * 20
    cam.rotation_euler = (math.radians(90 - 38), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    # ------------------------------------------------ render settings
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except Exception:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x, sc.render.resolution_y = 1400, 1200
    sc.view_settings.view_transform = "Standard"
    ee = sc.eevee
    for k, v in (("use_gtao", True), ("gtao_distance", 0.6), ("use_shadows", True), ("shadow_ray_count", 2), ("use_raytracing", True)):
        if hasattr(ee, k):
            setattr(ee, k, v)
    # ------------------------------------------------ the door's animation: opens, holds, closes (beacons spin and glow)
    sc.frame_start, sc.frame_end = 1, 72
    sc.render.fps = 24
    def key_leaves(frame, open_):
        for o, sg in zip(leaves, (-1, 1)):
            o.location.x = sg * open_ * (DOOR_W / 2 - 0.04)
            o.keyframe_insert("location", index=0, frame=frame)
    for f, op in ((1, 0), (10, 0), (28, 1), (46, 1), (64, 0), (72, 0)):
        key_leaves(f, op)
    for o in leaves:
        for fc in o.animation_data.action.fcurves if hasattr(o.animation_data.action, "fcurves") else []:
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
    for b in beacons:  # spin the spot round, glowing only while the door moves
        b.rotation_euler = (math.radians(90), 0, 0)
        b.keyframe_insert("rotation_euler", index=2, frame=1)
        b.rotation_euler = (math.radians(90), 0, math.radians(360 * 5))
        b.keyframe_insert("rotation_euler", index=2, frame=72)
        for f, e in ((1, 0), (8, 0), (10, 25), (64, 25), (68, 0), (72, 0)):
            b.data.energy = e
            b.data.keyframe_insert("energy", frame=f)
    bs = m_beacon.node_tree.nodes["Principled BSDF"]
    for f, e in ((1, 0.15), (8, 0.15), (10, 1.6), (64, 1.6), (68, 0.15), (72, 0.15)):
        bs.inputs["Emission Strength"].default_value = e
        bs.inputs["Emission Strength"].keyframe_insert("default_value", frame=f)
    # ------------------------------------------------ out
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(os.path.join(ROOT, "tools", "blender", "assets"), exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools", "blender", "assets", "testroom.blend"), compress=True)
    sc.frame_set(1)
    sc.render.filepath = os.path.join(OUT, "testroom_still.png")
    bpy.ops.render.render(write_still=True)
    sc.frame_set(37)
    sc.render.filepath = os.path.join(OUT, "testroom_door_open.png")
    bpy.ops.render.render(write_still=True)
    if ANIM:
        fr = os.path.join(OUT, "frames")
        os.makedirs(fr, exist_ok=True)
        sc.render.resolution_percentage = 100  # (full size: the half-size frames came out soft)
        for f in range(1, 73, 2):
            sc.frame_set(f)
            sc.render.filepath = os.path.join(fr, "f%03d.png" % f)
            bpy.ops.render.render(write_still=True)
    print("testroom done")


build()
