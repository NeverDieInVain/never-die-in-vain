"""A PILOT'S BEDROOM (2026-10-24, the Developer: "use this room but instead make it into a military base bedroom, so bed on
the left, a small window (looking out onto the base), a small desk with a chunky CRT computer, door south facing but a
single panel door; the bedroom editable by the player"). Built to the approved test room's standard
(docs/design/room_art_reference.md): the same shell, GPT art on every surface, Meshy furniture from GPT paintings.

  blender -b --python tools/blender/bedroom.py               -> docs/media/bedroom/bedroom_still.png (the default layout)
  blender -b --python tools/blender/bedroom.py -- --export   -> assets/lounge/bedroom/bedroom.glb (the shell) and
                                                                assets/lounge/bedroom/items/<id>.glb (each item alone)
The items, their sizes and the default layout: data/bedroom_catalog.json (the game's edit mode and shop use it too).
"""
import json, math, os, sys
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
DOOR_W = 1.2  # the south door's opening (the bedroom: one leaf)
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


CAT = json.load(open(os.path.join(ROOT, "data", "bedroom_catalog.json"), encoding="utf-8"))
BART = os.path.join(ROOT, "tools", "lobby_art_src", "bedroom")
WIN = (0.45, 1.55, 1.15, 2.15)  # the window in the north wall: x0, x1, z0, z1
OUTB = os.path.join(ROOT, "docs", "media", "bedroom")
EXPORT = "--export" in sys.argv


def mat_b(name, file, emit=0.0, alpha=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value = 0.9
    if "Specular IOR Level" in bs.inputs:
        bs.inputs["Specular IOR Level"].default_value = 0.1
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(BART, file), check_existing=True)
    nt.links.new(t.outputs["Color"], bs.inputs["Base Color"])
    if emit:
        nt.links.new(t.outputs["Color"], bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value = emit
    return m


def import_item(model, fit, name):
    """A Meshy model, joined, centred on its footprint at the floor, scaled so its fit axis (x width, y depth, z height)
    has the catalogue's length; front to -Y (south)."""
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
    ax = {"x": 0, "y": 1, "z": 2}[fit[0]]
    k = fit[1] / (mx[ax] - mn[ax])
    from mathutils import Matrix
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
    return o


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    m_wall, m_floor, m_trim = mat("wall", "wall"), mat("floor", "floor"), mat("trims", "trims")
    m_door = mat_b("door", "door.png")
    m_view = mat_b("window_view", "window_view.png", emit=0.9)
    m_lamp = mat_art("sconce", "sconce.png", emit=0.7)
    m_paint = mat_paint("floor_paint")
    m_vent, m_panel = mat_art("vent", "vent.png"), mat_art("panel", "panel.png", emit=0.15)
    m_gw, m_gd = mat_art("grime_wall", "grime_wall.png", alpha=True), mat_art("grime_door", "grime_door.png", alpha=True)
    m_gs = mat_art("grime_spots", "grime_spots.png", alpha=True)
    # ------------------------------------------------ the floor
    F = Mesh("floor")
    F.quad([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [(-3 / 2.4, -3 / 2.4), (3 / 2.4, -3 / 2.4), (3 / 2.4, 3 / 2.4), (-3 / 2.4, 3 / 2.4)], m_floor)
    F.quad([(-DOOR_W / 2, -2.98, 0.004), (DOOR_W / 2, -2.98, 0.004), (DOOR_W / 2, -2.76, 0.004), (-DOOR_W / 2, -2.76, 0.004)],
           band_uv(0, DOOR_W / 0.6, B_HAZARD), m_paint)
    def decal(x0, y0, x1, y1, m, rot=0, z=0.005):
        uv = [(0, 0), (1, 0), (1, 1), (0, 1)]
        uv = uv[rot:] + uv[:rot]
        F.quad([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], uv, m)
    for x in (-3.0, -1.0, 1.0):
        decal(x, 2.55, x + 2.0, 3.0, m_gw, 2)
    for y in (-3.0, -1.0, 1.0):
        decal(-3.0, y, -2.6, y + 2.0, m_gw, 3)
        decal(2.6, y, 3.0, y + 2.0, m_gw, 1)
    decal(-0.9, -2.95, 0.9, -1.9, m_gd)
    decal(0.3, -0.6, 1.5, 0.3, m_gs)
    F.quad([(1.9, 1.3, 0.006), (2.5, 1.3, 0.006), (2.5, 1.7, 0.006), (1.9, 1.7, 0.006)], [(0, 0), (1, 0), (1, 1), (0, 1)], m_vent)
    F.obj()
    # ------------------------------------------------ the walls: the north wall round its window
    W = Mesh("walls")
    wuv = lambda a0, a1, z0, z1: [(a0 / 3.0, z0 / H), (a1 / 3.0, z0 / H), (a1 / 3.0, z1 / H), (a0 / 3.0, z1 / H)]
    wx0, wx1, wz0, wz1 = WIN
    for (x0, x1, z0, z1) in ((-3 - T, wx0, 0, H), (wx1, 3 + T, 0, H), (wx0, wx1, 0, wz0), (wx0, wx1, wz1, H)):
        W.quad([(x0, 3, z0), (x1, 3, z0), (x1, 3, z1), (x0, 3, z1)], wuv(x0, x1, z0, z1), m_wall)
    W.quad([(-3 - T, 3, H), (3 + T, 3, H), (3 + T, 3 + T, H), (-3 - T, 3 + T, H)], band_uv(0, 6.6 / 1.5, B_FRAME), m_trim)
    # the window: a gunmetal reveal through the wall's thickness, a sill, the frame and a mullion, the view beyond
    for (pts, L) in (([(wx0, 3, wz0), (wx0, 3 + T, wz0), (wx0, 3 + T, wz1), (wx0, 3, wz1)], 1.0),
                     ([(wx1, 3 + T, wz0), (wx1, 3, wz0), (wx1, 3, wz1), (wx1, 3 + T, wz1)], 1.0),
                     ([(wx0, 3, wz1), (wx0, 3 + T, wz1), (wx1, 3 + T, wz1), (wx1, 3, wz1)][::-1], 1.0),
                     ([(wx0, 3, wz0), (wx1, 3, wz0), (wx1, 3 + T, wz0), (wx0, 3 + T, wz0)], 1.0)):
        W.quad(pts, band_uv(0, L, B_FRAME), m_trim)
    box(W, wx0 - 0.06, wx1 + 0.06, 2.9, 3.0, wz0 - 0.08, wz0, {"s": (m_trim, lambda p: band_uv(0, 1.2, B_FRAME)),
        "top": (m_trim, lambda p: band_uv(0, 1.2, B_FRAME)), "e": (m_trim, lambda p: band_uv(0, .1, B_FRAME)), "w": (m_trim, lambda p: band_uv(0, .1, B_FRAME))})
    for (x0, x1, z0, z1) in ((wx0 - 0.05, wx0, wz0, wz1), (wx1, wx1 + 0.05, wz0, wz1), (wx0 - 0.05, wx1 + 0.05, wz1, wz1 + 0.05),
                             ((wx0 + wx1) / 2 - 0.025, (wx0 + wx1) / 2 + 0.025, wz0, wz1)):
        box(W, x0, x1, 2.97, 3.02, z0, z1, {"s": (m_trim, lambda p: band_uv(0, .5, B_FRAME)), "top": (m_trim, lambda p: band_uv(0, .3, B_FRAME))})
    W.quad([(wx0 - 1.2, 3 + T + 0.6, wz0 - 1.1), (wx1 + 1.2, 3 + T + 0.6, wz0 - 1.1), (wx1 + 1.2, 3 + T + 0.6, wz1 + 0.5),
            (wx0 - 1.2, 3 + T + 0.6, wz1 + 0.5)], [(0, 0), (1, 0), (1, 1), (0, 1)], m_view)
    # side walls, the south rim and the door's frame (one leaf: it slides west into the rim)
    for sg in (-1, 1):
        xb = sg * 3.0
        y0, y1 = -3.0, 3.0
        inner = [(xb, y0 if sg > 0 else y1, 0), (xb, y1 if sg > 0 else y0, 0), (xb, y1 if sg > 0 else y0, H), (xb, y0 if sg > 0 else y1, H)]
        a0, a1 = (y0, y1) if sg > 0 else (-y1, -y0)
        W.quad(inner, wuv(a0, a1, 0, H), m_wall)
        W.quad([(xb, y0, H), (xb + sg * T, y0, H), (xb + sg * T, y1, H), (xb, y1, H)][::sg], band_uv(0, 6.0 / 1.5, B_FRAME), m_trim)
        W.quad([(xb, y0, 0), (xb + sg * T, y0, 0), (xb + sg * T, y0, H), (xb, y0, H)][::sg], band_uv(0, 1.0, B_FRAME), m_trim)
    for (x0, x1) in ((-3 - T, -DOOR_W / 2 - 0.12), (DOOR_W / 2 + 0.12, 3 + T)):
        box(W, x0, x1, -3 - T, -3, 0, RIM, {
            "s": (m_wall, lambda p, x0=x0, x1=x1: wuv(x0, x1, 0, RIM)),
            "n": (m_wall, lambda p, x0=x0, x1=x1: wuv(-x1, -x0, 0, RIM)),
            "top": (m_trim, lambda p, x0=x0, x1=x1: band_uv(0, (x1 - x0) / 1.5, B_FRAME))})
    for (x0, x1) in ((-DOOR_W / 2 - 0.12, -DOOR_W / 2), (DOOR_W / 2, DOOR_W / 2 + 0.12)):
        box(W, x0, x1, -3 - T - 0.04, -3 + 0.04, 0, RIM + 0.06, {
            "s": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)), "n": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)),
            "e": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)), "w": (m_trim, lambda p: band_uv(0, 0.5, B_FRAME)),
            "top": (m_trim, lambda p: band_uv(0, 0.3, B_FRAME))})
    box(W, -DOOR_W / 2, DOOR_W / 2, -3 - T, -3, 0, 0.02, {"top": (m_trim, lambda p: band_uv(0, DOOR_W / 1.5, B_FRAME))})
    W.obj()
    # corner pilasters with their sconces, and a service panel by the door
    for x in (-2.75, 2.75):
        Pm = Mesh("pilaster_%.1f" % x)
        col = lambda p: [(0, B_COLUMN[0]), (0, B_COLUMN[1]), (H / 1.6, B_COLUMN[1]), (H / 1.6, B_COLUMN[0])]
        box(Pm, x - 0.2, x + 0.2, 2.82, 3.0, 0, H, {"s": (m_trim, col), "e": (m_trim, col), "w": (m_trim, col), "top": (m_trim, lambda p: band_uv(0, 0.3, B_FRAME))})
        box(Pm, x - 0.1, x + 0.1, 2.74, 2.82, 1.86, 2.22, {"s": (m_lamp, lambda p: [(0, 0), (1, 0), (1, 1), (0, 1)]), "e": (m_trim, lambda p: band_uv(0, .1, B_FRAME)),
            "w": (m_trim, lambda p: band_uv(0, .1, B_FRAME)), "top": (m_trim, lambda p: band_uv(0, .1, B_FRAME))})
        Pm.obj()
    # ------------------------------------------------ the door: one leaf, the door art's lower part showing below the rim
    Lm = Mesh("door_leaf")
    y0, y1 = -3 - T / 2 - 0.04, -3 - T / 2 + 0.04
    z0, z1 = 0.02, RIM - 0.02
    vtop = (RIM - 0.02) / 2.2
    x0, x1 = -DOOR_W / 2, DOOR_W / 2
    Lm.quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(0, 0), (1, 0), (1, vtop), (0, vtop)], m_door)
    Lm.quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(1, 0), (0, 0), (0, vtop), (1, vtop)], m_door)
    Lm.quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], band_uv(0, 0.7, B_FRAME), m_trim)
    leaf = Lm.obj()
    # ------------------------------------------------ the items (exported one by one; placed by the default layout for the render)
    items = {}
    for iid, it in CAT["furniture"].items():
        if iid == "shelf2":
            continue
        items[iid] = import_item(it["model"], it["fit"], "item_" + iid)
    lay = CAT["default_layout"]
    placed = []
    for f in lay["furniture"]:
        o = items[f["item"]]
        o.location = (f["x"], -f["z"], 0)   # (Godot x, z -> Blender x, -y)
        o.rotation_euler = (0, 0, math.radians(f["yaw"]))
        placed.append(f["item"])
    for iid, o in items.items():
        if iid not in placed:
            o.location = (100, 100, 0)  # (owned later: kept off stage in the render)
    # rugs and posters: flat quads (the game makes its own from the catalogue; these are the render's)
    R = Mesh("rugs")
    for r in lay["rugs"]:
        it = CAT["rugs"][r["item"]]
        w, d = it["size"]
        R.quad([(r["x"] - w / 2, -r["z"] - d / 2, 0.007), (r["x"] + w / 2, -r["z"] - d / 2, 0.007), (r["x"] + w / 2, -r["z"] + d / 2, 0.007),
                (r["x"] - w / 2, -r["z"] + d / 2, 0.007)], [(0, 0), (1, 0), (1, 1), (0, 1)], mat_b("rug_" + r["item"], it["image"] + ".png"))
    R.obj()
    Pp = Mesh("posters")
    for slot, pid in zip(CAT["poster_slots"], lay["posters"]):
        if not pid:
            continue
        x, zc, k = slot
        hw, hh = 0.3 * k, 0.45 * k
        Pp.quad([(x - hw, 2.98, zc - hh), (x + hw, 2.98, zc - hh), (x + hw, 2.98, zc + hh), (x - hw, 2.98, zc + hh)],
                [(0, 0), (1, 0), (1, 1), (0, 1)], mat_b("poster_" + pid, CAT["posters"][pid]["image"] + ".png"))
    Pp.obj()
    if EXPORT:
        out = os.path.join(ROOT, "assets", "lounge", "bedroom")
        os.makedirs(os.path.join(out, "items"), exist_ok=True)
        for iid, o in items.items():  # each item alone, at the origin, facing south
            bpy.ops.object.select_all(action="DESELECT")
            o.location = (0, 0, 0)
            o.rotation_euler = (0, 0, 0)
            o.select_set(True)
            bpy.ops.export_scene.gltf(filepath=os.path.join(out, "items", iid + ".glb"), export_format="GLB", use_selection=True, export_yup=True)
        for o in list(items.values()) + [bpy.data.objects["rugs"], bpy.data.objects["posters"]]:
            bpy.data.objects.remove(o)
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, "bedroom.glb"), export_format="GLB", export_yup=True, export_lights=False, export_cameras=False)
        print("bedroom exported")
        return
    # ------------------------------------------------ light and camera (as the test room)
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
    light("AREA", (0, 0.2, 3.1), 60, (0.82, 0.88, 1.0), size=4.0)
    for x in (-2.75, 2.75):
        light("POINT", (x, 2.3, 2.2), 95, (1.0, 0.62, 0.3), size=0.3)
    light("POINT", (1.0, 2.2, 1.3), 25, (1.0, 0.7, 0.4), size=0.2)    # the desk lamp
    light("AREA", ((wx0 + wx1) / 2, 2.6, 1.7), 40, (0.55, 0.62, 0.95), size=1.0)  # dusk light through the window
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
    os.makedirs(OUTB, exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools", "blender", "assets", "bedroom.blend"), compress=True)
    sc.render.filepath = os.path.join(OUTB, "bedroom_still.png")
    bpy.ops.render.render(write_still=True)
    print("bedroom done")


build()
