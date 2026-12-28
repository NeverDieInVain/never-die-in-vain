"""The room kit: everything a base room shares, to the approved test room's standard (docs/design/room_art_reference.md).

GPT-painted surfaces (the test room's wall, floor, door and trim sheet, docs/gpt/images/testroom-*), Meshy props from GPT
concept paintings (models-inbox/), the shell (a north wall full height, straight side walls, a 0.9 m south cutaway rim
with its door cut at the rim), soft grime along the wall feet, the navy corner pilasters with their amber sconces, and the
render / export. Each room is its own script that builds on this (tools/blender/briefing.py, hall.py).

Conventions: metres; Blender x east, y north, z up; the room's floor is x in -W/2..W/2, y in -D/2..D/2. A prop's front
faces -Y (south, the camera) before it's turned. The glb's door leaves are named door_leaf (one) or door_L / door_R (two).
"""
import math, os, sys
import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
IMG = os.path.join(ROOT, "docs", "gpt", "images")
TEX = {"wall": "testroom-wall-20261024111429.png", "floor": "testroom-floor-20261024111707.png",
       "door": "testroom-door-20261024111926.png", "trims": "testroom-trims-20261024112243.png"}
TEST_ART = os.path.join(ROOT, "tools", "lobby_art_src", "testroom")
RIM = 0.9     # the south wall's cutaway height
T = 0.3       # wall thickness
# the trim sheet's bands (v ranges, Blender v = 0 at the image's bottom)
B_FRAME = (0.80, 0.97)   # gunmetal frame trim
B_COLUMN = (0.52, 0.73)  # navy column face (laid sideways)
B_AMBER = (0.32, 0.45)   # amber floor paint
B_HAZARD = (0.02, 0.24)  # hazard stripes
EXPORT = "--export" in sys.argv
UV1 = [(0, 0), (1, 0), (1, 1), (0, 1)]


def _bsdf(m):
    return m.node_tree.nodes["Principled BSDF"]


def mat(name, img=None, emit=0.0, rough=0.85, color=None, value=1.0):
    """A material on one of the test room's painted textures (value < 1 darkens it, e.g. a darker floor)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = _bsdf(m)
    bs.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bs.inputs:
        bs.inputs["Specular IOR Level"].default_value = 0.2
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(IMG, TEX[img]), check_existing=True)
        out = t.outputs["Color"]
        if value != 1.0:
            hs = nt.nodes.new("ShaderNodeHueSaturation")
            hs.inputs["Value"].default_value = value
            nt.links.new(out, hs.inputs["Color"])
            out = hs.outputs["Color"]
        nt.links.new(out, bs.inputs["Base Color"])
        if emit:
            nt.links.new(out, bs.inputs["Emission Color"])
            bs.inputs["Emission Strength"].default_value = emit
    if color:
        bs.inputs["Base Color"].default_value = color
        if emit:
            bs.inputs["Emission Color"].default_value = color
            bs.inputs["Emission Strength"].default_value = emit
    return m


def mat_file(name, path, emit=0.0, alpha=False, rough=0.9):
    """A material from an art file (a crop of a painting, a GPT piece); alpha = cut out / blended by its alpha."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = _bsdf(m)
    bs.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bs.inputs:
        bs.inputs["Specular IOR Level"].default_value = 0.1
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path, check_existing=True)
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


def baked_value(file, value):
    """A copy of a docs/gpt/images texture with its brightness scaled (tools/lobby_art_src/_baked/), for the game."""
    import numpy as np
    out = os.path.join(ROOT, "tools", "lobby_art_src", "_baked", "%s_v%02d.png" % (os.path.splitext(file)[0], round(value * 100)))
    if not os.path.exists(out):
        os.makedirs(os.path.dirname(out), exist_ok=True)
        src = bpy.data.images.load(os.path.join(IMG, file), check_existing=True)
        px = np.empty(len(src.pixels), dtype=np.float32)
        src.pixels.foreach_get(px)
        px = px.reshape(-1, 4)
        px[:, :3] *= value
        dst = bpy.data.images.new("baked", src.size[0], src.size[1], alpha=True)
        dst.pixels.foreach_set(px.ravel())
        dst.filepath_raw = out
        dst.file_format = "PNG"
        dst.save()
    return out


def mat_paint(name):
    """The floor paint: the trim sheet's amber and hazard bands, desaturated and darkened (worn, not fresh)."""
    m = mat(name, "trims")
    nt = m.node_tree
    t = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
    hs = nt.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Saturation"].default_value = 0.72
    hs.inputs["Value"].default_value = 0.82
    nt.links.new(t.outputs["Color"], hs.inputs["Color"])
    nt.links.new(hs.outputs["Color"], _bsdf(m).inputs["Base Color"])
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


def wall_quad(M, m, pts, a0, a1, z0, z1, H):
    """A wall face, its UVs in metres along the wall (a) and up it (z), the wall art 3 m to a repeat."""
    M.quad(pts, [(a0 / 3.0, z0 / H), (a1 / 3.0, z0 / H), (a1 / 3.0, z1 / H), (a0 / 3.0, z1 / H)], m)


def import_prop(model, fit, name, at=(0, 0, 0), yaw=0.0):
    """A Meshy model (models-inbox/<model>.glb), joined, centred on its footprint at the floor, scaled so its fit axis
    (x width, y depth, z height) has that length; front to -Y; then placed at `at`, turned `yaw` degrees."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models-inbox", model + ".glb"))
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
    if fit[0] == "xy":  # (the longer of its width and depth: a table whose height the model gets wrong)
        k = fit[1] / max(mx.x - mn.x, mx.y - mn.y)
    else:
        ax = {"x": 0, "y": 1, "z": 2}[fit[0]]
        k = fit[1] / (mx[ax] - mn[ax])
    o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))))
    o.rotation_mode = "XYZ"
    o.name = name
    for m in o.data.materials:
        if m and m.use_nodes:
            bs = m.node_tree.nodes.get("Principled BSDF")
            if bs:
                bs.inputs["Metallic"].default_value = 0.0
                bs.inputs["Roughness"].default_value = 0.85
    for d in [d for d in bpy.data.objects if d not in before and d.type != "MESH"]:
        bpy.data.objects.remove(d)
    o.location = at
    o.rotation_euler = (0, 0, math.radians(yaw))
    return o


def copy_prop(src, name, at, yaw=0.0):
    """Another of a prop (shares the mesh)."""
    o = src.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    o.location = at
    o.rotation_euler = (0, 0, math.radians(yaw))
    return o


def shell(W, D, H, door_w=1.2, double=False, floor_value=1.0, floor_rough=0.85, pilasters=True, wall_file=None, floor_file=None,
          door="leaf", north_hole=None, view_file=None, view_emit=0.9, side_doors=(), trim_file=None, door_file=None,
          threshold=True, grime=True, view_dist=0.8, south_doors=None):
    """wall_file / floor_file: a room's own painted wall (3 m x H to a repeat) and floor (2.4 m to a repeat) instead of the
    test room's; door: "leaf" (one or, with double, two leaves) or "none" (an open gap: the room adds its stairs);
    north_hole: (x0, x1, z0, z1) an opening through the north wall with a gunmetal reveal and view_file beyond it.
    trim_file: a texture for the trim instead of the gunmetal trim sheet (a home: wood); door_file: the leaf's art;
    threshold=False: no hazard strip at the door; grime=False: no grime decals (a clean home).
    south_doors: [(name, x centre, width)]: several doors cut in the south rim (a corridor's), each a single leaf
    "door_S_<name>" (sliding sideways in the game); replaces the one middle door.
    side_doors: (side, y0, y1, h): a doorway through the west (side -1) or east (+1) wall, a gunmetal reveal, a dark void
    beyond and a sliding leaf named door_W / door_E (the camera sees side walls almost edge-on: the room adds a sign)."""
    """The room's shell: the floor (tiles, grime at the wall feet and the door), the north and side walls, the south rim
    with the door's frame and its leaf / leaves, the corner pilasters with sconces. Returns {"floor": the floor Mesh
    (still open: the room adds its paint and decals, then .obj()), "mats": the shared materials, "sconces": [(x, y, z)]}."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    X, Y = W / 2, D / 2
    m_wall = mat_file("wall", wall_file, rough=0.6) if wall_file else mat("wall", "wall")
    m_trim = mat_file("trims", trim_file, rough=0.6) if trim_file else mat("trims", "trims")
    if floor_file:
        m_floor = mat_file("floor", floor_file, rough=floor_rough)
    elif floor_value != 1.0:  # a darker floor, baked into its own texture (glTF carries no colour nodes to the game)
        m_floor = mat_file("floor", baked_value(TEX["floor"], floor_value), rough=floor_rough)
    else:
        m_floor = mat("floor", "floor", rough=floor_rough)
    m_lamp = mat_file("sconce", os.path.join(TEST_ART, "sconce.png"), emit=0.7)
    m_paint = mat_paint("floor_paint")
    m_gw = mat_file("grime_wall", os.path.join(TEST_ART, "grime_wall.png"), alpha=True)
    m_gd = mat_file("grime_door", os.path.join(TEST_ART, "grime_door.png"), alpha=True)
    M = {"wall": m_wall, "floor": m_floor, "trim": m_trim, "lamp": m_lamp, "paint": m_paint}
    # ------------------------------------------------ the floor (2.4 m to a tile repeat)
    F = Mesh("floor")
    F.quad([(-X, -Y, 0), (X, -Y, 0), (X, Y, 0), (-X, Y, 0)], [(-X / 2.4, -Y / 2.4), (X / 2.4, -Y / 2.4), (X / 2.4, Y / 2.4), (-X / 2.4, Y / 2.4)], m_floor)
    if threshold:
        F.quad([(-door_w / 2, -Y + 0.02, 0.004), (door_w / 2, -Y + 0.02, 0.004), (door_w / 2, -Y + 0.24, 0.004), (-door_w / 2, -Y + 0.24, 0.004)],
               band_uv(0, door_w / 0.6, B_HAZARD), m_paint)

    def decal(x0, y0, x1, y1, m, rot=0, z=0.005):
        uv = UV1[rot:] + UV1[:rot]
        F.quad([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], uv, m)
    x = -X if grime else X
    while x < X - 0.01:  # the grime: soft darkening along the north wall's foot ...
        x1 = min(x + 2.0, X)
        decal(x, Y - 0.45, x1, Y, m_gw, 2)
        x = x1
    y = -Y if grime else Y
    while y < Y - 0.01:  # ... and the side walls'
        y1 = min(y + 2.0, Y)
        decal(-X, y, -X + 0.4, y1, m_gw, 3)
        decal(X - 0.4, y, X, y1, m_gw, 1)
        y = y1
    if grime:
        decal(-door_w / 2 - 0.3, -Y + 0.05, door_w / 2 + 0.3, -Y + 1.1, m_gd)
    # ------------------------------------------------ the walls
    Wm = Mesh("walls")
    if north_hole:  # the north wall round its opening: a gunmetal reveal through the wall, the view beyond
        hx0, hx1, hz0, hz1 = north_hole
        for (x0, x1, z0, z1) in ((-X - T, hx0, 0, H), (hx1, X + T, 0, H), (hx0, hx1, 0, hz0), (hx0, hx1, hz1, H)):
            if x1 - x0 > 1e-3 and z1 - z0 > 1e-3:
                wall_quad(Wm, m_wall, [(x0, Y, z0), (x1, Y, z0), (x1, Y, z1), (x0, Y, z1)], x0, x1, z0, z1, H)
        for pts in ([(hx0, Y, hz0), (hx0, Y + T, hz0), (hx0, Y + T, hz1), (hx0, Y, hz1)],
                    [(hx1, Y + T, hz0), (hx1, Y, hz0), (hx1, Y, hz1), (hx1, Y + T, hz1)],
                    [(hx1, Y, hz1), (hx1, Y + T, hz1), (hx0, Y + T, hz1), (hx0, Y, hz1)]):
            Wm.quad(pts, band_uv(0, 1.0, B_FRAME), m_trim)
        if hz0 > 0.01:
            Wm.quad([(hx0, Y, hz0), (hx1, Y, hz0), (hx1, Y + T, hz0), (hx0, Y + T, hz0)], band_uv(0, 1.0, B_FRAME), m_trim)
        if view_file:
            vd = view_dist
            dz = (T + vd) * math.tan(math.radians(38))  # (the camera looks down through the hole: it sees this much lower behind)
            vw, vh = (hx1 - hx0) * 0.35, (hz1 - hz0) * 0.3
            vb = hz0 - max(vh, dz + 0.1)
            vt = min(hz1 + vh, H - dz)  # (kept below where the camera sees past the wall's top)
            v0 = 0.0 if vh >= dz + 0.1 else 1.0 - (hz1 + vh - vb) / ((hz1 + vh) - (hz0 - vh)) * 1.0
            Wm.quad([(hx0 - vw, Y + T + vd, vb), (hx1 + vw, Y + T + vd, vb), (hx1 + vw, Y + T + vd, vt),
                     (hx0 - vw, Y + T + vd, vt)], [(0, 0), (1, 0), (1, 1), (0, 1)], mat_file("view", view_file, emit=view_emit))
    else:
        wall_quad(Wm, m_wall, [(-X - T, Y, 0), (X + T, Y, 0), (X + T, Y, H), (-X - T, Y, H)], -X - T, X + T, 0, H, H)
    Wm.quad([(-X - T, Y, H), (X + T, Y, H), (X + T, Y + T, H), (-X - T, Y + T, H)], band_uv(0, (W + 2 * T) / 1.5, B_FRAME), m_trim)
    for sg in (-1, 1):
        xb = sg * X
        def side_quad(ya, yb, z0, z1, m=m_wall, uv=None):
            pts = [(xb, ya, z0), (xb, yb, z0), (xb, yb, z1), (xb, ya, z1)] if sg > 0 else [(xb, yb, z0), (xb, ya, z0), (xb, ya, z1), (xb, yb, z1)]
            Wm.quad(pts, uv or [(ya / 3.0, z0 / H), (yb / 3.0, z0 / H), (yb / 3.0, z1 / H), (ya / 3.0, z1 / H)], m)
        sd = [d for d in side_doors if d[0] == sg]
        if sd:
            _, y0, y1, dh = sd[0]
            side_quad(-Y, y0, 0, H)
            side_quad(y1, Y, 0, H)
            side_quad(y0, y1, dh, H)
            xo = xb + sg * T
            for (ya, out) in ((y0, 1), (y1, -1)):  # the jambs, the head, the dark beyond
                Wm.quad([(xb, ya, 0), (xo, ya, 0), (xo, ya, dh), (xb, ya, dh)][::(1 if out * sg > 0 else -1)], band_uv(0, 1.0, B_FRAME), m_trim)
            Wm.quad([(xb, y0, dh), (xo, y0, dh), (xo, y1, dh), (xb, y1, dh)][::(-1 if sg > 0 else 1)], band_uv(0, 1.0, B_FRAME), m_trim)
            m_void = mat("void_%d" % sg, color=(0.01, 0.012, 0.02, 1))
            Wm.quad([(xo, y0, 0), (xo, y1, 0), (xo, y1, dh), (xo, y0, dh)][::(1 if sg > 0 else -1)], UV1, m_void)
            Lf = Mesh("door_" + ("E" if sg > 0 else "W"))
            m_cd = mat_file("side_door_%d" % sg, os.path.join(IMG, "corridor-door-20261024184435.png"), rough=0.7)
            xm = xb + sg * T * 0.5
            for f in (1, -1):
                Lf.quad([(xm, y0, 0.02), (xm, y1, 0.02), (xm, y1, dh), (xm, y0, dh)][::f], UV1 if f > 0 else [(1, 0), (0, 0), (0, 1), (1, 1)], m_cd)
            Lf.obj()
        else:
            side_quad(-Y, Y, 0, H)
        Wm.quad([(xb, -Y, H), (xb + sg * T, -Y, H), (xb + sg * T, Y, H), (xb, Y, H)][::sg], band_uv(0, D / 1.5, B_FRAME), m_trim)
        Wm.quad([(xb, -Y, 0), (xb + sg * T, -Y, 0), (xb + sg * T, -Y, H), (xb, -Y, H)][::sg], band_uv(0, 1.0, B_FRAME), m_trim)
    gaps = [(n, xc, w) for (n, xc, w) in south_doors] if south_doors else [("", 0.0, door_w)]
    edges = [-X - T]
    for (_, xc, w) in sorted(gaps, key=lambda g: g[1]):
        edges += [xc - w / 2 - 0.12, xc + w / 2 + 0.12]
    edges.append(X + T)
    for k in range(0, len(edges), 2):  # the south rim between the doors
        x0, x1 = edges[k], edges[k + 1]
        if x1 - x0 < 1e-3:
            continue
        box(Wm, x0, x1, -Y - T, -Y, 0, RIM, {
            "s": (m_wall, lambda p, x0=x0, x1=x1: [(x0 / 3, 0), (x1 / 3, 0), (x1 / 3, RIM / H), (x0 / 3, RIM / H)]),
            "n": (m_wall, lambda p, x0=x0, x1=x1: [(-x1 / 3, 0), (-x0 / 3, 0), (-x0 / 3, RIM / H), (-x1 / 3, RIM / H)]),
            "top": (m_trim, lambda p, x0=x0, x1=x1: band_uv(0, (x1 - x0) / 1.5, B_FRAME))})
    for (_, xc, w) in gaps:
        for (x0, x1) in ((xc - w / 2 - 0.12, xc - w / 2), (xc + w / 2, xc + w / 2 + 0.12)):  # the door's frame posts
            box(Wm, x0, x1, -Y - T - 0.04, -Y + 0.04, 0, RIM + 0.06, {k: (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)) for k in ("s", "n", "e", "w", "top")})
        box(Wm, xc - w / 2, xc + w / 2, -Y - T, -Y, 0, 0.02, {"top": (m_trim, lambda p, w=w: band_uv(0, w / 1.5, B_FRAME))})
    Wm.obj()
    # ------------------------------------------------ corner pilasters with their sconces
    sconces = []
    if pilasters:
        for x in (-X + 0.25, X - 0.25):
            pilaster(M, x, Y, H)
            sconces.append((x, Y - 0.7, 2.2))
    # ------------------------------------------------ the door: its art's lower part showing below the rim
    if south_doors:
        m_door = mat_file("door", door_file or os.path.join(ROOT, "tools", "lobby_art_src", "bedroom", "door.png"))
        for (nm, xc, w) in south_doors:
            Lm = Mesh("door_S_" + nm)
            y0, y1 = -Y - T / 2 - 0.04, -Y - T / 2 + 0.04
            z0, z1 = 0.02, RIM - 0.02
            vtop = (RIM - 0.02) / 2.2
            x0, x1 = xc - w / 2, xc + w / 2
            Lm.quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(0, 0), (1, 0), (1, vtop), (0, vtop)], m_door)
            Lm.quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(1, 0), (0, 0), (0, vtop), (1, vtop)], m_door)
            Lm.quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], band_uv(0, 0.7, B_FRAME), m_trim)
            Lm.obj()
    elif door == "none":
        pass
    elif double:
        m_door = mat("door", "door", rough=0.7)
        for half in (-1, 1):
            Lm = Mesh("door_" + ("L" if half < 0 else "R"))
            x0, x1 = (-door_w / 2, 0.0) if half < 0 else (0.0, door_w / 2)
            u0, u1 = (0.0, 0.5) if half < 0 else (0.5, 1.0)
            y0, y1 = -Y - T / 2 - 0.04, -Y - T / 2 + 0.04
            z0, z1 = 0.02, RIM - 0.02
            vtop = (RIM - 0.02) / 2.4
            Lm.quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(u0, 0), (u1, 0), (u1, vtop), (u0, vtop)], m_door)
            Lm.quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(u1, 0), (u0, 0), (u0, vtop), (u1, vtop)], m_door)
            Lm.quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], band_uv(0, 0.7, B_FRAME), m_trim)
            Lm.obj()
    else:
        m_door = mat_file("door", door_file or os.path.join(ROOT, "tools", "lobby_art_src", "bedroom", "door.png"))
        Lm = Mesh("door_leaf")
        y0, y1 = -Y - T / 2 - 0.04, -Y - T / 2 + 0.04
        z0, z1 = 0.02, RIM - 0.02
        vtop = (RIM - 0.02) / 2.2
        x0, x1 = -door_w / 2, door_w / 2
        Lm.quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(0, 0), (1, 0), (1, vtop), (0, vtop)], m_door)
        Lm.quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(1, 0), (0, 0), (0, vtop), (1, vtop)], m_door)
        Lm.quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], band_uv(0, 0.7, B_FRAME), m_trim)
        Lm.obj()
    return {"floor": F, "decal": decal, "mats": M, "sconces": sconces, "W": W, "D": D, "H": H}


def pilaster(M, x, y_wall, H, sconce=True, name=None):
    """A navy column against the north wall at x, an amber sconce on its face."""
    Pm = Mesh(name or "pilaster_%.2f" % x)
    col = lambda p: [(0, B_COLUMN[0]), (0, B_COLUMN[1]), (H / 1.6, B_COLUMN[1]), (H / 1.6, B_COLUMN[0])]
    box(Pm, x - 0.2, x + 0.2, y_wall - 0.18, y_wall, 0, H, {"s": (M["trim"], col), "e": (M["trim"], col), "w": (M["trim"], col),
        "top": (M["trim"], lambda p: band_uv(0, 0.3, B_FRAME))})
    if sconce:
        box(Pm, x - 0.1, x + 0.1, y_wall - 0.26, y_wall - 0.18, 1.86, 2.22, {"s": (M["lamp"], lambda p: UV1),
            "e": (M["trim"], lambda p: band_uv(0, .1, B_FRAME)), "w": (M["trim"], lambda p: band_uv(0, .1, B_FRAME)),
            "top": (M["trim"], lambda p: band_uv(0, .1, B_FRAME))})
    return Pm.obj()


def north_door(M, xc, Y, w, h, name, sign_file=None, door_file=None, lamp=True, emit_sign=0.4):
    """A door in the north wall at xc (a corridor's): a gunmetal frame, the dark beyond (the wall must have a hole there:
    shell(north_hole=...) or draw it over a solid wall), a leaf "door_N_<name>" (it slides sideways in the game), a sign
    plate over it, and keypad/lamp boxes either side."""
    D = Mesh("north_door_" + name)
    fr = lambda p: band_uv(0, 1.0, B_FRAME)
    x0, x1 = xc - w / 2, xc + w / 2
    D.quad([(x0, Y - 0.006, 0), (x1, Y - 0.006, 0), (x1, Y - 0.006, h), (x0, Y - 0.006, h)], UV1, mat("void_" + name, color=(0.01, 0.012, 0.02, 1)))  # (on the wall: the leaf covers it shut)
    for (a, b) in ((x0 - 0.12, x0), (x1, x1 + 0.12)):
        box(D, a, b, Y - 0.1, Y, 0, h + 0.12, {k: (M["trim"], fr) for k in ("s", "e", "w", "top")})
    box(D, x0 - 0.12, x1 + 0.12, Y - 0.1, Y, h, h + 0.12, {"s": (M["trim"], fr), "top": (M["trim"], fr)})
    if sign_file:
        D.quad([(xc - 0.5, Y - 0.012, h + 0.2), (xc + 0.5, Y - 0.012, h + 0.2), (xc + 0.5, Y - 0.012, h + 0.42), (xc - 0.5, Y - 0.012, h + 0.42)],
               UV1, mat_file("sign_" + name, sign_file, emit=emit_sign))
    if lamp:
        box(D, x1 + 0.2, x1 + 0.34, Y - 0.08, Y, 1.0, 1.25, {"s": (M["lamp"], lambda p: UV1), "top": (M["trim"], fr)})
    D.obj()
    Lf = Mesh("door_N_" + name)
    m_cd = mat_file("ndoor_" + name, door_file or os.path.join(IMG, "corridor-door-20261024184435.png"), rough=0.7)
    Lf.quad([(x0, Y - 0.02, 0.02), (x1, Y - 0.02, 0.02), (x1, Y - 0.02, h), (x0, Y - 0.02, h)], UV1, m_cd)
    Lf.obj()


def stairs_down(M, x0, x1, y_rim, steps=7):
    """Stairs going down through a gap in the south rim (only their top shows): treads in gunmetal trim, the first
    riser hazard-striped, a landing in the rim's thickness."""
    St = Mesh("stairs")
    w = x1 - x0
    for i in range(steps):
        y0 = y_rim - T - i * 0.3
        z = -(i + 1) * 0.2
        St.quad([(x0, y0, z), (x1, y0, z), (x1, y0 + 0.3, z), (x0, y0 + 0.3, z)], band_uv(0, w / 1.5, B_FRAME), M["trim"])
        St.quad([(x0, y0 + 0.3, z), (x1, y0 + 0.3, z), (x1, y0 + 0.3, z + 0.2), (x0, y0 + 0.3, z + 0.2)],
                band_uv(0, w / 1.5, B_HAZARD if i == 0 else B_FRAME), M["paint"] if i == 0 else M["trim"])
    St.quad([(x0, y_rim - T, 0), (x1, y_rim - T, 0), (x1, y_rim, 0), (x0, y_rim, 0)], band_uv(0, w / 1.5, B_FRAME), M["trim"])
    return St.obj()


def floor_line(F, m_paint, x0, y0, x1, y1, w=0.08, z=0.004):
    """A painted line on the floor (the trim sheet's amber band) from (x0, y0) to (x1, y1)."""
    d = Vector((x1 - x0, y1 - y0, 0))
    L = d.length
    n = Vector((-d.y, d.x, 0)).normalized() * (w / 2)
    a, b = Vector((x0, y0, z)), Vector((x1, y1, z))
    F.quad([a - n, b - n, b + n, a + n], band_uv(0, L / 0.6, B_AMBER), m_paint)


def finish(room, W, D, H, extra_lights=(), sconces=(), ceiling=60.0, target=(0, 0.05, 1.25)):
    """--export: the whole room to assets/lounge/<room>/<room>.glb. Else: lights, the room's camera, a still to
    docs/media/<room>/<room>_still.png and the .blend to tools/blender/assets/<room>.blend."""
    sc = bpy.context.scene
    if EXPORT:
        out = os.path.join(ROOT, "assets", "lounge", room)
        os.makedirs(out, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, room + ".glb"), export_format="GLB", export_yup=True, export_lights=False, export_cameras=False)
        print(room, "exported")
        return
    w = bpy.data.worlds.new("world")
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    bg.inputs[0].default_value = (0.16, 0.19, 0.27, 1)
    bg.inputs[1].default_value = 0.45
    void = nt.nodes.new("ShaderNodeBackground")
    void.inputs[0].default_value = (0.012, 0.016, 0.03, 1)
    lp = nt.nodes.new("ShaderNodeLightPath")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(bg.outputs[0], mix.inputs[1])
    nt.links.new(void.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes["World Output"].inputs[0])
    sc.world = w

    def light(kind, loc, energy, color, size=0.1):
        ld = bpy.data.lights.new("L", kind)
        ld.energy = energy
        ld.color = color
        if kind == "AREA":
            ld.size = size
        else:
            ld.shadow_soft_size = size
        lo = bpy.data.objects.new("L", ld)
        lo.location = loc
        sc.collection.objects.link(lo)
    light("AREA", (0, 0.2, H - 0.1), ceiling, (0.82, 0.88, 1.0), size=max(W, D) * 0.6)
    for s in sconces:
        light("POINT", s, 95, (1.0, 0.62, 0.3), size=0.3)
    for e in extra_lights:
        light(*e)
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = W + 2.3
    cam = bpy.data.objects.new("cam", cd)
    t = math.radians(38)
    target = Vector(target)
    cam.location = target + Vector((0, -math.cos(t), math.sin(t))) * 25
    cam.rotation_euler = (math.radians(90 - 38), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except Exception:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x = 1500
    sc.render.resolution_y = int(1500 * (D * math.sin(t) + H * math.cos(t) + 1.6) / (W + 2.3))
    sc.view_settings.view_transform = "Standard"
    ee = sc.eevee
    for k, v in (("use_gtao", True), ("gtao_distance", 0.6), ("use_shadows", True), ("shadow_ray_count", 2), ("use_raytracing", True)):
        if hasattr(ee, k):
            setattr(ee, k, v)
    outd = os.path.join(ROOT, "docs", "media", room)
    os.makedirs(outd, exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools", "blender", "assets", room + ".blend"), compress=True)
    sc.render.filepath = os.path.join(outd, room + "_still.png")
    bpy.ops.render.render(write_still=True)
    print(room, "done")
