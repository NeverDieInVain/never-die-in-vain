"""The lobby rooms' art, built in Blender straight from a room file of the lobby layout editor (2026-10-20).

  blender -b --python tools/blender/lobby_room.py -- <room.json> <out.png> [scale]

The projection is the editor's (World of Anterra style): the floor seen straight from above at 1 px per world px,
north walls upright, east / west walls edge-on, the south wall a cutaway face hanging below the floor's edge. That is an
oblique parallel projection, i.e. a real orthographic camera tilted 45 degrees (looking north and down) whose picture is
stretched by sqrt(2) vertically, so the render lines up pixel for pixel with the layout (collision, seats, doors):
a world point (x, y, height z) lands at picture (x - X0, y - z - Y0).

World px -> Blender: 1 px = 1 cm; game x -> +X, game y (south) -> -Y, height -> +Z. Everything is modelled from the room
file: the floor, the walls (north faces with door portals, edge-on side walls, the south cutaway with front doorways),
and every prop by its label / kind, footprint, facing and height (the editor's fields). Out: the picture, sized
exactly to the room file's "image" rect (the export's picture rect) times [scale].
"""
import json, math, os, sys
import bpy
import bmesh
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "assets", "base", "src", "gpt")
U = 0.01  # metres per world px
SOUTH_H, SOUTH_RISE, SIDE, PORTAL_EXTRA = 100, 70, 64, 24
PIX = 2  # art pixel size in world px (the chibi sprites are rendered small and drawn with nearest filtering)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
MODE = "depth" if "--depth" in argv else "glb" if "--glb" in argv else "art"
argv = [a for a in argv if not a.startswith("--")]
ROOM_JSON, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SCALE = float(argv[2]) if len(argv) > 2 else 1.0
# modes (2026-10-23, the two lobby prototypes):
#   (default) the art render, as before
#   --depth   the room's NEARNESS map for the painted prototype: per picture pixel, y + z (world px) of the nearest
#             surface (how close it is to the camera), packed 16-bit as round(n * 10) in R (high) and G (low);
#             0 = nothing there. Same camera, rendered straight at the picture's size (pixel aspect, no resampling)
#   --glb     the room as one mesh for the full-3D prototype, UV-mapped by projecting every vertex through the same
#             oblique camera onto the painted picture (world x, y - z -> the picture), so the painting wraps it
D = json.load(open(ROOM_JSON, encoding="utf-8"))
FH = D.get("face_h", 200)


def P(x, y, z=0.0):
    return Vector((x * U, -y * U, z * U))


# ---------------------------------------------------------------- materials
MATS = {}


def mat(name, col, rough=0.6, metal=0.0, emit=0.0, tex=None, tex_scale=1.0, alpha=1.0, bump=0.0, brick=None):
    key = name
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    c = (*[v / 255 for v in col], 1.0)
    base = None
    if brick:  # floor tiles: Blender's brick texture, tile size in px
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (1 / (brick * U), 1 / (brick * U), 1)
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        bt = nt.nodes.new("ShaderNodeTexBrick")
        bt.offset = 0.0
        bt.inputs["Scale"].default_value = 1.0
        bt.inputs["Mortar Size"].default_value = 0.025
        bt.inputs["Brick Width"].default_value = 1.0
        bt.inputs["Row Height"].default_value = 1.0
        bt.inputs["Color1"].default_value = c
        bt.inputs["Color2"].default_value = (c[0] * 0.93, c[1] * 0.93, c[2] * 0.95, 1)
        bt.inputs["Mortar"].default_value = (c[0] * 0.55, c[1] * 0.55, c[2] * 0.6, 1)
        nt.links.new(mp.outputs["Vector"], bt.inputs["Vector"])
        base = bt.outputs["Color"]
        bmp = nt.nodes.new("ShaderNodeBump")
        bmp.inputs["Strength"].default_value = 0.35
        nt.links.new(bt.outputs["Fac"], bmp.inputs["Height"])
        nt.links.new(bmp.outputs["Normal"], b.inputs["Normal"])
    if tex:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (tex_scale, tex_scale, tex_scale)
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        it = nt.nodes.new("ShaderNodeTexImage")
        it.image = bpy.data.images.load(os.path.join(TEX, tex + ".png"), check_existing=True)
        it.projection = "BOX"
        it.projection_blend = 0.3
        nt.links.new(mp.outputs["Vector"], it.inputs["Vector"])
        # normalise the tile to a mid brightness: it brings detail, not darkness (the dark-steel tile averages ~26%)
        import numpy as np
        mean = float(np.array(it.image.pixels[:], dtype=np.float32).reshape(-1, 4)[:, :3].mean()) or 0.5
        norm = nt.nodes.new("ShaderNodeVectorMath")
        norm.operation = "SCALE"
        norm.inputs["Scale"].default_value = 0.8 / mean
        nt.links.new(it.outputs["Color"], norm.inputs[0])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        sock = lambda col, ident: next(x for x in col if x.identifier == ident)  # (5.x: "A"/"B" alone are the float sockets)
        sock(mix.inputs, "Factor_Float").default_value = 1.0
        if base is not None:  # a brick pattern under the texture (the floor's panels)
            nt.links.new(base, sock(mix.inputs, "A_Color"))
        else:
            sock(mix.inputs, "A_Color").default_value = c
        nt.links.new(norm.outputs["Vector"], sock(mix.inputs, "B_Color"))
        base = sock(mix.outputs, "Result_Color")
        if bump:
            bmp = nt.nodes.new("ShaderNodeBump")
            bmp.inputs["Strength"].default_value = bump
            nt.links.new(it.outputs["Color"], bmp.inputs["Height"])
            nt.links.new(bmp.outputs["Normal"], b.inputs["Normal"])
    if base is not None:
        nt.links.new(base, b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = c
    if emit:
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = emit
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
    MATS[key] = m
    return m


M = {}


def setup_mats():
    M["floor"] = mat("floor", (170, 166, 160), 0.75, brick=100, tex="base-apron", tex_scale=0.35)
    M["mortar"] = mat("mortar", (90, 88, 92))
    M["wall"] = mat("wall", (112, 118, 134), 0.8, tex="base-concrete-wall", tex_scale=0.6, bump=0.15)
    M["dado"] = mat("dado", (70, 92, 128), 0.6, tex="base-prefab-panel", tex_scale=0.8, bump=0.2)
    M["base"] = mat("base", (38, 42, 54), 0.5)
    M["cap"] = mat("cap", (22, 28, 42), 0.7)
    M["trim"] = mat("trim", (200, 150, 80), 0.4, metal=0.1)
    M["steel"] = mat("steel", (150, 158, 170), 0.5, metal=0.05, tex="base-dark-steel", tex_scale=1.2)  # (painted steel: real metal mirrors the dark void)
    M["darksteel"] = mat("darksteel", (92, 100, 116), 0.55, metal=0.05, tex="base-dark-steel", tex_scale=1.2)
    M["door"] = mat("door", (170, 178, 190), 0.45, metal=0.05, tex="base-dark-steel", tex_scale=1.5)
    M["doorway"] = mat("doorway", (14, 16, 20), 0.9)
    M["hazard"] = mat("hazard", (210, 160, 30), 0.5)
    M["wood"] = mat("wood", (122, 88, 58), 0.55)
    M["woodlite"] = mat("woodlite", (160, 120, 80), 0.5)
    M["fabric_olive"] = mat("fabric_olive", (88, 96, 70), 0.9)
    M["fabric_navy"] = mat("fabric_navy", (52, 62, 92), 0.9)
    M["fabric_red"] = mat("fabric_red", (120, 52, 48), 0.9)
    M["felt"] = mat("felt", (34, 104, 64), 0.95)
    M["white"] = mat("white", (215, 220, 224), 0.3)
    M["tile_wall"] = mat("tile_wall", (180, 196, 204), 0.3, brick=20)
    M["glass"] = mat("glass", (150, 190, 210), 0.1, alpha=0.35)
    M["screen_cyan"] = mat("screen_cyan", (60, 170, 210), 0.3, emit=1.2)
    M["screen_amber"] = mat("screen_amber", (240, 170, 70), 0.3, emit=2.0)
    M["screen_green"] = mat("screen_green", (90, 220, 110), 0.3, emit=2.0)
    M["screen_map"] = mat("screen_map", (54, 96, 150), 0.3, emit=0.6)
    M["paper"] = mat("paper", (225, 220, 200), 0.8)
    M["leaf"] = mat("leaf", (60, 130, 66), 0.8)
    M["pot"] = mat("pot", (96, 70, 52), 0.7)
    M["rug"] = mat("rug", (110, 60, 54), 0.95)
    M["lamp"] = mat("lamp", (255, 220, 150), 0.2, emit=6.0)
    M["pink"] = mat("pink", (190, 80, 140), 0.5)


# ---------------------------------------------------------------- geometry helpers
def box(name, x0, y0, x1, y1, z0, z1, m, bevel=0.0):
    """A box spanning world px x0..x1, y0..y1 (game y), heights z0..z1."""
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.active_object
    o.name = name
    o.scale = ((x1 - x0) * U, (y1 - y0) * U, (z1 - z0) * U)
    o.location = P((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        bv = o.modifiers.new("bevel", "BEVEL")
        bv.width = bevel * U
        bv.segments = 2
        bv.limit_method = "ANGLE"
    o.data.materials.append(m)
    return o


def cyl(name, x, y, r, z0, z1, m, seg=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r * U, depth=(z1 - z0) * U, location=P(x, y, (z0 + z1) / 2))
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    return o


def sphere(name, x, y, z, r, m):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r * U, location=P(x, y, z))
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    return o


def text(body, x, y, z, size, m, vertical=True, align="CENTER"):
    cu = bpy.data.curves.new("t", "FONT")
    cu.body = body
    cu.size = size * U
    cu.align_x = align
    cu.align_y = "CENTER"
    o = bpy.data.objects.new("text_" + body[:10], cu)
    bpy.context.collection.objects.link(o)
    o.location = P(x, y, z)
    if vertical:
        o.rotation_euler = (math.radians(90), 0, 0)
    o.data.materials.append(m)
    return o


def local_frame(r, facing):
    """For a prop footprint r [x, y, w, h] and its facing: (front-to-back depth axis) helpers.
    Returns a function f(a0, a1, d0, d1, z0, z1, m) building a box in the prop's own frame: a = across (left->right
    as seen from the front), d = depth from the FRONT edge (0) toward the back, both in px."""
    x, y, w, h = r
    def f(name, a0, a1, d0, d1, z0, z1, m, bevel=0.0):
        if facing == "S":   # front edge = south (y + h); across = +x
            return box(name, x + a0, y + h - d1, x + a1, y + h - d0, z0, z1, m, bevel)
        if facing == "N":   # front = north (y); across = -x (seen from the north)
            return box(name, x + w - a1, y + d0, x + w - a0, y + d1, z0, z1, m, bevel)
        if facing == "E":   # front = east (x + w); across = -y... (seen from the east: left = north)
            return box(name, x + w - d1, y + a0, x + w - d0, y + a1, z0, z1, m, bevel)
        return box(name, x + d0, y + h - a1, x + d1, y + h - a0, z0, z1, m, bevel)  # W
    across = w if facing in "NS" else h
    depth = h if facing in "NS" else w
    return f, across, depth


# ---------------------------------------------------------------- props by label / kind
def prop(p):
    label, kind, r = p["label"], p.get("kind", "furn"), p["rect"]
    f = p.get("facing", "S")
    H = p.get("height", 32)
    b, A, Dp = local_frame(r, f)
    L = label.upper()
    if L == "MESS TABLE":  # the hub's table group: the top inside the footprint (its chairs are built at its seats)
        b("top", 45, A - 45, 42, Dp - 42, H - 5, H, M["woodlite"], 2)
        b("base", A / 2 - 20, A / 2 + 20, Dp / 2 - 20, Dp / 2 + 20, 0, H - 5, M["darksteel"])
        return
    if L in ("TABLE", "COFFEE TABLE") or label == "table":
        top = max(18, H)
        b("top", 0, A, 0, Dp, top - 5, top, M["woodlite"], 2)
        for (a, d) in ((8, 8), (A - 8, 8), (8, Dp - 8), (A - 8, Dp - 8)):
            b("leg", a - 3, a + 3, d - 3, d + 3, 0, top - 5, M["darksteel"])
        return
    if L in ("SOFA", "ARMCHAIR"):
        cush = M["fabric_navy"] if L == "SOFA" else M["fabric_olive"]
        b("base", 0, A, 0, Dp, 0, H * 0.45, cush, 3)
        b("seat", 6, A - 6, 4, Dp - 18, H * 0.45, H * 0.62, cush, 3)
        b("back", 0, A, Dp - 18, Dp, H * 0.45, H, cush, 4)
        b("armL", 0, 8, 0, Dp, H * 0.45, H * 0.8, cush, 3)
        b("armR", A - 8, A, 0, Dp, H * 0.45, H * 0.8, cush, 3)
        return
    if L == "BENCH":
        b("frame", 2, A - 2, 2, Dp - 2, 0, H * 0.8, M["darksteel"])
        b("seat", 0, A, 0, Dp, H * 0.8, H, M["wood"], 1)
        return
    if L == "BED":
        b("frame", 0, A, 0, Dp, 0, H * 0.5, M["darksteel"], 1)
        b("mattress", 3, A - 3, 3, Dp - 3, H * 0.5, H * 0.85, M["white"], 3)
        b("blanket", 2, A - 2, 2, Dp * 0.68, H * 0.8, H, M["fabric_olive"], 3)
        b("pillow", 10, A - 10, Dp - 34, Dp - 8, H * 0.85, H * 1.05, M["white"], 4)
        return
    if L == "DESK":
        b("top", 0, A, 0, Dp, H - 4, H, M["woodlite"], 1)
        b("drawers", A - 50, A - 4, 4, Dp - 4, 0, H - 4, M["darksteel"])
        b("monitor", A * 0.25, A * 0.55, Dp - 18, Dp - 12, H, H + 30, M["screen_cyan"])
        return
    if L in ("LOCKER", "LOCKERS", "WARDROBE"):
        b("body", 0, A, 0, Dp, 0, H, M["steel"] if L != "WARDROBE" else M["darksteel"], 1)
        n = max(1, int(A // 40))
        for k in range(1, n):
            b("seam", k * A / n - 1, k * A / n + 1, -0.5, 1, 4, H - 4, M["cap"])
        for k in range(n):
            b("vent", k * A / n + 8, k * A / n + A / n - 8, -0.5, 1, H - 20, H - 14, M["cap"])
        if L == "WARDROBE":
            b("mirror", A * 0.2, A * 0.8, -0.5, 1, H * 0.3, H * 0.8, M["glass"])
        return
    if L == "BOARD":
        b("console", 0, A, 0, Dp, 0, 34, M["darksteel"], 1)
        b("deck", 10, A - 10, 2, Dp - 8, 34, 38, M["screen_cyan"])
        b("frame", 0, A, Dp - 6, Dp, 38, H + 60, M["darksteel"])
        b("map", 8, A - 8, Dp - 7, Dp - 6, 46, H + 52, M["screen_map"])
        return
    if L == "POOL":
        b("body", 10, A - 10, 10, Dp - 10, 0, H * 0.75, M["wood"], 2)
        b("felt", 10, A - 10, 10, Dp - 10, H * 0.75, H * 0.9, M["felt"])
        for (a0, a1, d0, d1) in ((0, A, 0, 10), (0, A, Dp - 10, Dp), (0, 10, 0, Dp), (A - 10, A, 0, Dp)):
            b("rail", a0, a1, d0, d1, H * 0.75, H, M["wood"], 1)
        return
    if L == "TV":
        b("stand", A * 0.2, A * 0.8, 6, Dp - 6, 0, 22, M["darksteel"])
        b("screen", 0, A, Dp * 0.4, Dp * 0.6, 22, H + 40, M["cap"])
        b("glass", 4, A - 4, Dp * 0.4 - 0.5, Dp * 0.4, 26, H + 36, M["screen_cyan"])
        return
    if L.startswith("SHOWER"):
        b("tray", 0, A, 0, Dp, 0, 4, M["white"])
        b("back", 0, A, Dp - 6, Dp, 4, H, M["tile_wall"])
        b("sideL", 0, 5, 0, Dp, 4, H, M["tile_wall"])
        b("sideR", A - 5, A, 0, Dp, 4, H, M["tile_wall"])
        b("door", 5, A - 5, 0, 3, 4, H - 10, M["glass"])
        b("head", A / 2 - 6, A / 2 + 6, Dp - 30, Dp - 6, H - 30, H - 24, M["steel"])
        return
    if L.startswith("STALL"):
        b("back", 0, A, Dp - 6, Dp, 0, H, M["tile_wall"])
        b("sideL", 0, 5, 0, Dp, 0, H, M["steel"])
        b("sideR", A - 5, A, 0, Dp, 0, H, M["steel"])
        b("door", 5, A - 5, 0, 4, 8, H - 8, M["steel"])
        b("latch", A - 20, A - 12, -1, 0, H * 0.5, H * 0.5 + 6, M["screen_green"])
        return
    if L.startswith("BASIN"):
        b("counter", 0, A, 0, Dp, 0, H * 0.75, M["white"], 1)
        b("bowl", A * 0.2, A * 0.8, 6, Dp - 10, H * 0.75 - 2, H * 0.75 + 1, M["steel"])
        b("tap", A / 2 - 3, A / 2 + 3, Dp - 10, Dp - 4, H * 0.75, H, M["steel"])
        return
    if label == "plant":
        x, y, w, h = r
        cyl("pot", x + w / 2, y + h / 2, min(w, h) * 0.42, 0, 22, M["pot"])
        for k, (dx, dy, dz) in enumerate(((0, 0, 40), (-8, 4, 32), (8, 4, 34), (0, -6, 30))):
            sphere("leaf", x + w / 2 + dx, y + h / 2 + dy, dz + max(0, H - 50), 12, M["leaf"])
        return
    if L == "TOWELS":
        b("rack", 0, A, 0, Dp, 0, H, M["steel"])
        for k, mm in enumerate((M["white"], M["fabric_navy"], M["white"])):
            b("towel", 4 + k * A / 3, (k + 1) * A / 3 - 2, -4, 0, H * 0.3, H * 0.9, mm)
        return
    if L == "NOTICE":
        b("board", 0, A, 0, Dp, 40, 40 + H, M["wood"])
        for k in range(4):
            b("note", 10 + k * (A - 20) / 4, 6 + (k + 1) * (A - 20) / 4 - 6, -1, 0, 60 + (k % 2) * 14, 84 + (k % 2) * 14, M["paper"])
        return
    # interactable cabinets / terminals (WATCH, ARCHIVE, COMPUTER, RECRUIT, PEEPMASTER, JUKEBOX, ...) and anything else
    scr = {"RECRUIT": M["pink"], "PEEPMASTER": M["screen_green"], "JUKEBOX": M["screen_amber"], "WATCH": M["screen_amber"]}.get(L, M["screen_cyan"])
    body = M["darksteel"] if kind in ("use", "new", "tv") else M["wood"]
    if kind in ("use", "new"):
        b("body", 0, A, 0, Dp, 0, H, body, 2)
        b("screen", A * 0.12, A * 0.88, -0.5, 1, H * 0.45, H * 0.85, scr)
        b("panel", A * 0.12, A * 0.88, -0.5, 1, H * 0.12, H * 0.32, M["cap"])
        b("top", 0, A, 0, Dp, H, H + 3, M["cap"])
        return
    b("body", 0, A, 0, Dp, 0, H, body, 2)


def chair(x, y, face):
    """A mess chair at seat point (x, y), the sitter looking along face (0 = north)."""
    fx, fy = -math.sin(face), -math.cos(face)  # (game px: +y south)
    s = 13
    box("seat", x - s, y - s, x + s, y + s, 18, 22, M["fabric_navy"], 1)
    for (dx, dy) in ((-10, -10), (10, -10), (-10, 10), (10, 10)):
        box("leg", x + dx - 1.5, y + dy - 1.5, x + dx + 1.5, y + dy + 1.5, 0, 18, M["darksteel"])
    bx, by = x - fx * 12, y - fy * 12
    if abs(fx) > abs(fy):
        box("back", bx - 2, by - s, bx + 2, by + s, 22, 46, M["darksteel"], 1)
    else:
        box("back", bx - s, by - 2, bx + s, by + 2, 22, 46, M["darksteel"], 1)


# ---------------------------------------------------------------- architecture
def outline(floor):
    xs = sorted({v for r in floor for v in (r[0], r[0] + r[2])})
    ys = sorted({v for r in floor for v in (r[1], r[1] + r[3])})
    inside = lambda px, py: any(r[0] <= px <= r[0] + r[2] and r[1] <= py <= r[1] + r[3] for r in floor)
    fill = lambda i, j: 0 <= i < len(xs) - 1 and 0 <= j < len(ys) - 1 and inside((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2)
    segs = []
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if not fill(i, j):
                continue
            x0, x1, y0, y1 = xs[i], xs[i + 1], ys[j], ys[j + 1]
            if not fill(i, j - 1): segs.append(["N", y0, x0, x1])
            if not fill(i + 1, j): segs.append(["E", x1, y0, y1])
            if not fill(i, j + 1): segs.append(["S", y1, x0, x1])
            if not fill(i - 1, j): segs.append(["W", x0, y0, y1])
    segs.sort()
    out = []
    for s in segs:
        if out and out[-1][0] == s[0] and out[-1][1] == s[1] and out[-1][3] == s[2]:
            out[-1][3] = s[3]
        else:
            out.append(list(s))
    return out


def gaps(doors, side, line, a, b):
    g = sorted((d["c"] - d["w"] / 2, d["c"] + d["w"] / 2, d) for d in doors if d["side"] == side and abs(d["line"] - line) < 1 and a <= d["c"] <= b)
    return g


def build_room():
    d = D
    for r in d["floor"]:
        o = box("floor", r[0], r[1], r[0] + r[2], r[1] + r[3], -2, 0, M["floor"])
    segs = outline(d["floor"])
    doors = d["doors"]
    for side, line, a, b in segs:
        g = gaps(doors, side, line, a, b)
        if side == "N":
            x = a
            for g0, g1, dr in g + [(b, b, None)]:
                if g0 > x:
                    box("wallN", x, line - 30, g0, line, 0, FH, M["wall"])
                    # (the panels stand a hair proud of the wall face: coplanar faces shadow each other black in Cycles)
                    box("dado", x, line, g0, line + 0.8, 0, FH * 0.38, M["dado"])
                    box("baseN", x, line, g0, line + 1.6, 0, 7, M["base"])
                    box("trimN", x, line, g0, line + 1.4, FH * 0.38, FH * 0.38 + 3, M["trim"])
                    box("capN", x, line - 30, g0, line, FH, FH + 10, M["cap"])
                if dr:
                    opH = max(92, FH * 0.65)
                    pt = max(FH + PORTAL_EXTRA, 165)
                    pw = dr["w"] + 44
                    c = dr["c"]
                    box("doorway", g0, line - 40, g1, line, 0, opH, M["doorway"])
                    box("lintel", g0, line - 30, g1, line, opH, FH, M["wall"])
                    box("portal", c - pw / 2, line - 30, c + pw / 2, line + 6, opH, pt, M["steel"], 1)
                    box("postL", c - pw / 2, line - 30, g0, line + 6, 0, pt, M["steel"], 1)
                    box("postR", g1, line - 30, c + pw / 2, line + 6, 0, pt, M["steel"], 1)
                    box("portal_cap", c - pw / 2, line - 30, c + pw / 2, line + 6, pt, pt + 10, M["cap"])
                    mm = M["hazard"] if dr.get("heavy") else M["door"]
                    box("leafL", g0, line - 5, c - 1, line - 2, 0, opH, mm, 1)
                    box("leafR", c + 1, line - 5, g1, line - 2, 0, opH, mm, 1)
                    box("windowL", c - dr["w"] * 0.3, line - 2, c - dr["w"] * 0.18, line - 1.5, opH * 0.55, opH * 0.8, M["screen_map"])
                    box("windowR", c + dr["w"] * 0.18, line - 2, c + dr["w"] * 0.3, line - 1.5, opH * 0.55, opH * 0.8, M["screen_map"])
                    box("lamp", c - 6, line + 4, c + 6, line + 7, pt - 14, pt - 8, M["screen_amber"])
                    box("sill", g0, line, g1, line + 8, -1.5, 0.5, M["steel"])
                x = max(x, g1)
        elif side == "S":
            x = a
            for g0, g1, dr in g + [(b, b, None)]:
                if g0 > x:  # the cutaway face hangs below the floor's edge
                    box("wallS", x, line, g0, line + 16, -SOUTH_H, 0, M["dado"])
                    box("capS", x, line, g0, line + 16, -1, 0.5, M["cap"])
                    for px in range(int(x) + 60, int(g0) - 20, 120):
                        box("postS", px, line + 15, px + 8, line + 18, -SOUTH_H + 8, -2, M["base"])
                if dr:
                    c = dr["c"]
                    col = M["hazard"] if dr.get("heavy") else M["steel"]
                    if MODE == "art":  # (outside the painting: in the 3D room it would wear the wrong part of it)
                        box("passage", g0, line, g1, line + 200, -SOUTH_H - 2, -SOUTH_H, M["floor"])
                    box("postSL", g0 - 12, line + 4, g0, line + 16, -SOUTH_H, SOUTH_RISE, col, 1)
                    box("postSR", g1, line + 4, g1 + 12, line + 16, -SOUTH_H, SOUTH_RISE, col, 1)
                    box("lintelS", g0 - 12, line + 4, g1 + 12, line + 16, SOUTH_RISE, SOUTH_RISE + 12, col, 1)
                    box("lampS", c - 5, line + 16, c + 5, line + 18, SOUTH_RISE + 2, SOUTH_RISE + 8, M["screen_amber"])
                    box("sillS", g0, line - 6, g1, line, -1.5, 0.5, M["hazard"] if dr.get("heavy") else M["steel"])
                x = max(x, g1)
        else:  # E / W: edge-on walls
            W = side == "W"
            x0, x1 = (line - SIDE, line) if W else (line, line + SIDE)
            top = a - 30 if any(s[0] == "N" and abs(s[1] - a) < 1 and (abs(s[2] - line) < 1 or abs(s[3] - line) < 1) for s in segs) else a
            box("wallEW", x0, top, x1, b, 0, FH, M["wall"])
            box("capEW", x0, top, x1, b, FH, FH + 10, M["cap"])
            box("lipEW", line - 2 if W else line, top, line if W else line + 2, b, FH - 2, FH + 10.5, M["trim"])
    # lamps along the north walls, and real lights
    for (lx, ly) in d.get("lamps", []):
        box("lamp", lx - 10, ly + 1, lx + 10, ly + 6, FH - 26, FH - 18, M["lamp"])
    # props, decor, chairs
    for p in d["props"]:
        prop(p)
    for dc in d.get("decor", []):
        r = dc["rect"]
        lab = (dc.get("label") or "").lower()
        on_wall = any(s[0] == "N" and abs(r[1] - s[1]) < 24 and s[2] <= r[0] <= s[3] for s in segs)
        if on_wall:
            nl = min((s[1] for s in segs if s[0] == "N" and s[2] <= r[0] <= s[3]), key=lambda v: abs(v - r[1]))
            m = M["glass"] if lab == "mirror" else M["screen_map"] if lab == "wall map" else M["pink"] if lab == "poster" else M["screen_map"]
            box("wall_decor", r[0], nl - 1, r[0] + r[2], nl + 1, FH * 0.45, FH * 0.85, m)
        elif lab == "insignia":
            cyl("insignia", r[0] + r[2] / 2, r[1] + r[3] / 2, min(r[2], r[3]) / 2, 0, 0.6, M["trim"], 32)
        else:
            box("rug", r[0], r[1], r[0] + r[2], r[1] + r[3], 0, 0.6, M["rug"])
    props = d["props"]
    for s in d["seats"]:
        x, y = s["at"]
        if any(p["label"].upper() != "MESS TABLE" and p["rect"][0] - 2 <= x <= p["rect"][0] + p["rect"][2] + 2 and p["rect"][1] - 2 <= y <= p["rect"][1] + p["rect"][3] + 2 for p in props):
            continue
        chair(x, y, s["face"])
    # signs: wall signs as lit plates on the facade, floor signs painted
    for sg in d.get("signs", []):
        r = sg["rect"]
        col = tuple(int(sg.get("colour", "#ffffff")[i:i + 2], 16) for i in (1, 3, 5))
        tm = mat("sign_" + sg.get("colour", "#fff"), col, 0.3, emit=3.0)
        if sg.get("kind") == "wall":
            seg = min((s for s in segs if s[0] == "N" and s[2] <= r[0] + r[2] / 2 <= s[3]), key=lambda s: abs(s[1] - (r[1] + FH)), default=None)
            nl = seg[1] if seg else 0
            ztop = nl - r[1]
            box("plate", r[0], nl + 6, r[0] + r[2], nl + 8, ztop - r[3], ztop, M["cap"])  # (lettering: art_post.py)


def lights():
    w = bpy.context.scene.world or bpy.data.worlds.new("world")
    bpy.context.scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.055, 0.07, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    xs = [v for r in D["floor"] for v in (r[0], r[0] + r[2])]
    ys = [v for r in D["floor"] for v in (r[1], r[1] + r[3])]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    # ceiling panels: big soft area lights in a grid, a little warm
    nx, ny = max(1, round((x1 - x0) / 450)), max(1, round((y1 - y0) / 400))
    for i in range(nx):
        for j in range(ny):
            cx, cy = x0 + (i + 0.5) * (x1 - x0) / nx, y0 + (j + 0.5) * (y1 - y0) / ny
            L = bpy.data.lights.new("ceil", "AREA")
            L.size = 2.2
            L.energy = 70
            L.color = (1.0, 0.95, 0.88)
            o = bpy.data.objects.new("ceil", L)
            bpy.context.collection.objects.link(o)
            o.location = P(cx, cy, 300)
    # a frontal fill from the camera's side (south, above), so the upright faces the camera sees are lit
    sun = bpy.data.lights.new("fill", "SUN")
    sun.energy = 1.6
    sun.angle = math.radians(40)
    sun.color = (0.92, 0.95, 1.0)
    o = bpy.data.objects.new("fill", sun)
    bpy.context.collection.objects.link(o)
    o.rotation_euler = (math.radians(50), 0, math.radians(12))


def camera():
    img = D["image"]  # [x, y, w, h] in world px: the oblique picture's rect
    X0, Y0, Wp, Hp = img
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.sensor_fit = "HORIZONTAL"
    cam.ortho_scale = Wp * U
    o = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(o)
    sc.camera = o
    t = math.radians(45)
    o.rotation_euler = (t, 0, 0)
    cx, cv = X0 + Wp / 2, Y0 + Hp / 2  # the picture's centre: oblique v = y - z
    fwd = Vector((0, math.sin(t), -math.cos(t)))
    o.location = P(cx, cv, 0) - fwd * 40.0
    cam.clip_end = 200
    ss = 2.0 / PIX  # (rendered at 2x the art-pixel grid, stepped down to it, then up with hard pixels: the chibis' treatment)
    sc.render.resolution_x = int(round(Wp * SCALE * ss))
    sc.render.resolution_y = int(round(Hp / math.sqrt(2) * SCALE * ss))
    sc.render.resolution_percentage = 100
    return (int(round(Wp * SCALE)), int(round(Hp * SCALE)))


def finish(src, dst, size):
    """The sqrt(2) stretch to the oblique picture, with hard pixels: first to the art-pixel grid (size / PIX, smooth),
    then up to the world-px size by nearest neighbour."""
    import numpy as np
    im = bpy.data.images.load(src)
    w, h = size[0] // PIX, size[1] // PIX
    im.scale(w, h)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    a = np.repeat(np.repeat(a, PIX, axis=0), PIX, axis=1)
    out = bpy.data.images.new("out", w * PIX, h * PIX, alpha=True)
    out.pixels = a.ravel()
    out.filepath_raw = dst
    out.file_format = "PNG"
    out.save()


def apply_all():
    """Every modifier applied, every object a mesh (for the depth / glb modes)."""
    bpy.ops.object.select_all(action="SELECT")
    for o in bpy.context.scene.objects:
        if o.type in ("MESH", "CURVE", "FONT"):
            bpy.context.view_layer.objects.active = o
            break
    bpy.ops.object.convert(target="MESH")


def depth_main():
    apply_all()
    sc = bpy.context.scene
    X0, Y0, Wp, Hp = D["image"]
    # nearness n = y + z (world px) = (-Y + Z) / U, as an emission colour everywhere (no lighting, no AA)
    m = bpy.data.materials.new("nearness")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    sub = nt.nodes.new("ShaderNodeMath"); sub.operation = "SUBTRACT"
    nt.links.new(sep.outputs["Z"], sub.inputs[0]); nt.links.new(sep.outputs["Y"], sub.inputs[1])
    mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"; mul.inputs[1].default_value = 1.0 / U
    nt.links.new(sub.outputs[0], mul.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.0
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(mul.outputs[0], comb.inputs[0]); comb.inputs[1].default_value = 1.0
    nt.links.new(comb.outputs[0], em.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    sc.view_layers[0].material_override = m
    w = sc.world or bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 1
    sc.cycles.use_denoising = False
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.filter_width = 0.01
    sc.cycles.max_bounces = 0
    sc.render.resolution_x, sc.render.resolution_y = int(Wp), int(Hp)
    sc.render.pixel_aspect_x, sc.render.pixel_aspect_y = math.sqrt(2.0), 1.0  # (the oblique stretch, straight)
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "OPEN_EXR"
    sc.render.image_settings.color_depth = "32"
    tmp = OUT + ".exr"
    sc.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    import numpy as np
    im = bpy.data.images.load(tmp)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(int(Hp), int(Wp), 4)
    n = a[..., 0]
    hit = a[..., 1] > 0.5  # (G = 1 wherever a surface is: the background stays 0)
    q = np.where(hit, np.clip(np.round(n * 10.0), 1, 65535), 0).astype(np.uint32)
    rgba = np.zeros((int(Hp), int(Wp), 4), np.float32)
    rgba[..., 0] = (q >> 8) / 255.0
    rgba[..., 1] = (q & 255) / 255.0
    rgba[..., 3] = 1.0
    o = bpy.data.images.new("depth", int(Wp), int(Hp), alpha=True)
    o.colorspace_settings.name = "Non-Color"
    o.pixels = rgba.ravel()
    o.filepath_raw = OUT
    o.file_format = "PNG"
    o.save()
    os.remove(tmp)
    print("lobby_room depth", OUT, (int(Wp), int(Hp)), "n range", float(n[hit].min()), float(n[hit].max()))


def glb_main():
    apply_all()
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    X0, Y0, Wp, Hp = D["image"]
    me = o.data
    uv = me.uv_layers.new(name="painting") if not me.uv_layers else me.uv_layers[0]
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            x, y, z = v.x / U, -v.y / U, v.z / U
            uv.data[li].uv = ((x - X0) / Wp, 1.0 - ((y - z) - Y0) / Hp)
    me.materials.clear()
    pm = bpy.data.materials.new("painting")
    me.materials.append(pm)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_materials="EXPORT", export_yup=True)
    print("lobby_room glb", OUT, len(me.polygons), "faces")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_mats()
    build_room()
    if MODE != "art":
        camera()
        return depth_main() if MODE == "depth" else glb_main()
    lights()
    size = camera()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.film_transparent = False
    sc.render.filter_size = 0.8
    sc.render.use_freestyle = True  # dark outlines round every shape, as the chibis' outline shader
    sc.render.line_thickness_mode = "ABSOLUTE"
    sc.render.line_thickness = 1.0
    vl = sc.view_layers[0]
    vl.use_freestyle = True
    fs = vl.freestyle_settings
    ls = fs.linesets[0] if fs.linesets else fs.linesets.new("lines")
    ls.select_by_visibility = True
    ls.select_by_edge_types = True
    ls.select_silhouette = True
    ls.select_border = True
    ls.select_crease = True
    fs.crease_angle = math.radians(120)
    if ls.linestyle is None:
        ls.linestyle = bpy.data.linestyles.new("outline")
    ls.linestyle.color = (0.04, 0.045, 0.07)
    ls.linestyle.thickness = 2.0  # (one art pixel after the 2x step down)
    ls.linestyle.alpha = 0.85
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.view_settings.exposure = -0.3
    tmp = OUT + ".raw.png"
    sc.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    # the sqrt(2) stretch to the oblique picture (and the supersample down)
    finish(tmp, OUT, size)
    os.remove(tmp)
    print("lobby_room rendered", OUT, size)


main()
