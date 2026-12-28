"""THE BASE'S FURNITURE: every piece modelled properly as its own asset (2026-10-24, the Developer: "redo new assets e.g.
tables, chairs etc properly, get GPT to review them. Don't reuse stuff as you seem to chop it in and it doesn't look
quite right"). No hub sprites pasted on boxes: real geometry (bevelled parts, cylinders, spheres, leaf blades) and the
asset's own materials, with small generated textures (wood grain, fabric, felt, cork, brushed steel, the screens).

  blender -b --python tools/blender/furniture.py -- [--render DIR] [asset ...]

Writes tools/blender/assets/furniture.blend (one object per asset, named asset_<name>; tools/blender/lobby3d_props.py
places instances of them at the room files' props) and, with --render, review pictures (the game's camera, and a 3/4
view) into DIR.

Scale: 1 unit = 1 cm while modelling (scaled to metres at the end); furniture is sized for the game's 1.15 m chibis
(a seat at 23 cm, a table at 45 cm). Each asset: origin at the centre of its floor footprint, its front towards -Y
(south: the game's camera side), across = X, depth = Y.
"""
import math, os, sys
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = ""
ONLY = []
i = 0
while i < len(argv):
    if argv[i] == "--render":
        RENDER = argv[i + 1]; i += 2
    else:
        ONLY.append(argv[i]); i += 1
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LIB = os.path.join(ROOT, "tools", "blender", "assets", "furniture.blend")
CM = 0.01
rng = np.random.default_rng(1998)


# ---------------------------------------------------------------- textures (generated, packed into the .blend)
def _img(name, rgb, alpha=None):
    h, w = rgb.shape[:2]
    if name in bpy.data.images:
        bpy.data.images.remove(bpy.data.images[name])
    im = bpy.data.images.new(name, w, h, alpha=True)
    a = np.ones((h, w, 1), np.float32) if alpha is None else alpha[..., None]
    px = np.concatenate([np.clip(rgb, 0, 1), a], axis=2)[::-1].astype(np.float32)
    im.pixels.foreach_set(px.ravel())
    im.pack()
    return im


def _hex(c):
    c = c.lstrip("#")
    return np.array([int(c[k:k + 2], 16) / 255.0 for k in (0, 2, 4)], np.float32)


def _noise(h, w, scale=1.0, octaves=3):
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    for o in range(octaves):
        s = max(2, int(4 * (2 ** o) * scale))
        small = rng.random((s + 1, s + 1)).astype(np.float32)
        yi = np.linspace(0, s, h, dtype=np.float32)
        xi = np.linspace(0, s, w, dtype=np.float32)
        y0, x0 = np.floor(yi).astype(int).clip(0, s - 1), np.floor(xi).astype(int).clip(0, s - 1)
        fy, fx = (yi - y0)[:, None], (xi - x0)[None, :]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)  # (smooth, not blocky)
        a00, a01 = small[y0][:, x0], small[y0][:, x0 + 1]
        a10, a11 = small[y0 + 1][:, x0], small[y0 + 1][:, x0 + 1]
        big = (a00 * (1 - fx) + a01 * fx) * (1 - fy) + (a10 * (1 - fx) + a11 * fx) * fy
        out += big * amp
        amp *= 0.5
    return out / out.max()


def tex_wood(name, base, dark):
    """Straight grain (GPT review: the wavy grain looked procedural): fine lines along u, a slight drift, boards."""
    h = w = 128
    y = np.arange(h)[:, None].astype(np.float32) * np.ones((1, w), np.float32)
    n = _noise(h, w, 2.0, 2)
    lines = 0.5 + 0.5 * np.sin((y + n * 3.0) * 1.7)
    streak = rng.random((h, 1)).astype(np.float32) * np.ones((1, w), np.float32)
    k = (lines * 0.45 + streak * 0.35 + n * 0.2)[..., None]
    rgb = _hex(base) * (1 - k * 0.3) + _hex(dark) * (k * 0.3)
    rgb[::32] *= 0.7  # board edges
    return _img(name, rgb)


def tex_noise(name, base, amount=0.12, scale=2.0, weave=False):
    h = w = 128
    n = _noise(h, w, scale)
    k = (n - 0.5)[..., None] * amount * 2
    rgb = _hex(base) * (1 + k)
    if weave:
        yy, xx = np.mgrid[0:h, 0:w]
        rgb *= (1.0 - 0.06 * ((xx + yy) % 4 < 2))[..., None]
    return _img(name, rgb)


def tex_brushed(name, base):
    h = w = 128
    streak = rng.random((h, 1)).astype(np.float32) * np.ones((1, w), np.float32)
    k = (streak - 0.5)[..., None] * 0.12
    return _img(name, _hex(base) * (1 + k))


def tex_cork(name):
    h = w = 128
    n = rng.random((h, w)).astype(np.float32)
    rgb = _hex("#a8794a") * (0.85 + 0.25 * n[..., None])
    rgb[n > 0.93] = _hex("#5e3e22")
    return _img(name, rgb)


def tex_crt(name):
    """A TV picture: a sky, a horizon, a figure-ish block; scanlines."""
    h, w = 96, 128
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rgb = np.zeros((h, w, 3), np.float32)
    sky = yy < h * 0.55
    rgb[sky] = _hex("#5a8fd0") * (0.7 + 0.3 * (1 - yy[sky][:, None] / (h * 0.55)))
    rgb[~sky] = _hex("#3f6a3a")
    rgb[(xx > 70) & (xx < 92) & (yy > 30) & (yy < 70)] = _hex("#d6d4c7")  # a TSF-ish block
    rgb[(xx > 76) & (xx < 86) & (yy > 22) & (yy < 32)] = _hex("#d6d4c7")
    rgb *= (0.8 + 0.2 * (yy % 3 < 2))[..., None]
    v = 1.0 - 0.5 * (((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    return _img(name, rgb * np.clip(v, 0.4, 1)[..., None])


def tex_vend(name):
    """A vending machine's window: four shelves of snack packets in colours, a spiral under each."""
    h, w = 160, 112
    rgb = np.ones((h, w, 3), np.float32) * _hex("#1a1f2c")
    cols = ["#d23a2a", "#e0a020", "#3a9a5a", "#2c6ac0", "#e88aa8", "#c0c4cc", "#8a4ac0"]
    for r in range(5):
        y0 = 8 + r * 30
        rgb[y0 + 24:y0 + 27, 4:w - 4] = _hex("#9aa0a8")  # shelf edge
        for c in range(5):
            x0 = 6 + c * 21
            col = _hex(cols[(r * 3 + c) % len(cols)])
            rgb[y0 + 2:y0 + 23, x0:x0 + 16] = col
            rgb[y0 + 5:y0 + 9, x0 + 3:x0 + 13] = 1.0  # the packet's label
    return _img(name, rgb)


def tex_juke(name):
    """The jukebox's lit arch (GPT review 2: it read empty): warm gradient, four bubble tubes, a grid of title cards in
    the middle, the record turning low in the window with its gold label."""
    h, w = 128, 96
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = yy / h
    rgb = _hex("#ffd27a") * (1 - t[..., None]) + _hex("#e0602a") * t[..., None]
    for x in (6, 16, 75, 85):
        rgb[:, x:x + 5] = _hex("#fff0b8")
        rgb[(yy.astype(int) % 9 == 0) & (xx >= x) & (xx < x + 5)] = _hex("#ff9a3a")
    for r in range(4):
        for c in range(3):
            y0, x0 = 18 + r * 12, 28 + c * 14
            rgb[y0:y0 + 9, x0:x0 + 12] = _hex("#fff8e8")
            rgb[y0 + 3:y0 + 4, x0 + 2:x0 + 10] = _hex("#8a3a1a")
    cy, cx = 98, 48
    rr = np.hypot(xx - cx, yy - cy)
    rgb[rr < 18] = _hex("#141210")
    rgb[(rr < 18) & (rr % 3 < 1)] = _hex("#2a2420")
    rgb[rr < 6] = _hex("#d4a246")
    return _img(name, rgb)

def tex_map(name):
    """A tactical map for the mission board: sea, coast and land from noise, a grid, a red route, markers."""
    h, w = 128, 256
    n = _noise(h, w, 1.2, 4)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    land = (n + (xx / w) * 0.45) > 0.78
    rgb = np.ones((h, w, 3), np.float32) * _hex("#2c5aa0")
    rgb[land] = _hex("#cbb98a")
    rgb[land & (n > 0.9)] = _hex("#9a8a5a")
    rgb[(xx % 32 == 0) | (yy % 32 == 0)] *= 0.75
    for k in range(60):  # the route
        t = k / 59
        x, y = int(30 + t * 190), int(100 - t * 70 + math.sin(t * 6) * 8)
        rgb[max(0, y - 1):y + 2, max(0, x - 1):x + 2] = _hex("#e0302a")
    for (x, y) in ((40, 98), (120, 62), (215, 30)):
        rgb[y - 4:y + 4, x - 4:x + 4] = _hex("#ffcf3a")
    return _img(name, rgb)


def tex_radar(name):
    h = w = 96
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.hypot(xx - w / 2, yy - h / 2) / (w / 2)
    rgb = np.zeros((h, w, 3), np.float32) + _hex("#06140a")
    ring = (np.abs(r - 0.33) < 0.02) | (np.abs(r - 0.66) < 0.02) | (np.abs(r - 0.97) < 0.02)
    rgb[ring] = _hex("#2f8a4a")
    ang = np.arctan2(yy - h / 2, xx - w / 2)
    sweep = (ang > 0.2) & (ang < 0.9) & (r < 0.97)
    rgb[sweep] = _hex("#3fd06a") * 0.6
    for (x, y) in ((60, 30), (30, 60), (70, 66)):
        rgb[y - 2:y + 2, x - 2:x + 2] = _hex("#ffcf3a")
    return _img(name, rgb)


def tex_records(name):
    """A records terminal's screen: blue, a header bar, rows of text lines, a little photo box."""
    h, w = 64, 96
    rgb = np.ones((h, w, 3), np.float32) * _hex("#0e2a4a")
    rgb[2:8, 2:w - 2] = _hex("#4fb0e0")
    for r in range(8):
        y = 12 + r * 6
        rgb[y:y + 2, 30:30 + int(20 + (r * 37) % 50)] = _hex("#9fd8f8")
    rgb[12:40, 4:26] = _hex("#3a6a9a")
    rgb[::3] *= 0.85
    return _img(name, rgb)


def tex_papers(name):
    """Pinned paperwork: lined sheets, a photo, a printed form."""
    h, w = 64, 48
    rgb = np.ones((h, w, 3), np.float32) * _hex("#efe9d6")
    rgb[6:h - 6:5, 5:w - 5] = _hex("#9aa0b0")
    rgb[2:5, 4:30] = _hex("#2a2f3a")
    return _img(name, rgb)


# ---------------------------------------------------------------- materials
MATS = {}


def mat(name, color="#808080", tex=None, emit=0.0, rough=0.7, metal=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (*[c ** 2.2 for c in _hex(color)], 1.0)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    if tex is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = tex
        tn.interpolation = "Closest"
        nt.links.new(tn.outputs["Color"], bs.inputs["Base Color"])
        if emit > 0:
            nt.links.new(tn.outputs["Color"], bs.inputs["Emission Color"])
    elif emit > 0:
        bs.inputs["Emission Color"].default_value = (*[c ** 2.2 for c in _hex(color)], 1.0)
    if emit > 0:
        bs.inputs["Emission Strength"].default_value = emit
    MATS[name] = m
    return m


# ---------------------------------------------------------------- geometry
class Asset:
    """Parts in one bmesh: boxes (bevelled), cylinders, spheres, blades; each face's material and a world-scale UV."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def _finish(self, geom_faces, m, tile, xf=None):
        mi = self._mi(m)
        for f in geom_faces:
            f.material_index = mi
            n = f.normal
            ax = max(range(3), key=lambda k: abs(n[k]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            for lp in f.loops:
                co = lp.vert.co
                lp[self.uv].uv = (co[a] / tile, co[b] / tile)

    def box(self, x0, x1, y0, y1, z0, z1, m, bevel=0.0, tile=64.0, rot=None, pivot=None):
        """A box from x0..x1, y0..y1, z0..z1 (cm), its edges bevelled by `bevel` cm; rot = (axis, degrees) about pivot."""
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
        bmesh.ops.scale(tmp, vec=(sx, sy, sz), verts=tmp.verts)
        bmesh.ops.translate(tmp, vec=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), verts=tmp.verts)
        if bevel > 0:
            bw = min(bevel, sx * 0.45, sy * 0.45, sz * 0.45)
            bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=bw, segments=1, affect="EDGES", profile=0.5)
        if rot is not None:
            ax, deg = rot
            pv = Vector(pivot) if pivot else Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
            R = Matrix.Rotation(math.radians(deg), 4, ax)
            bmesh.ops.rotate(tmp, verts=tmp.verts, cent=pv, matrix=R)
        self._merge(tmp, m, tile)

    def cyl(self, cx, cy, z0, z1, r, m, seg=12, r2=None, axis="Z", tile=64.0, caps=True):
        """A cylinder (a cone with r2) from z0 to z1 along `axis`. Along Z it stands at (cx, cy); along X it runs x z0..z1
        at (y = cy, z = cx); along Y it runs y z0..z1 at (x = cx, z = cy)."""
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=caps, cap_tris=False, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=z1 - z0)
        if axis == "X":
            bmesh.ops.rotate(tmp, verts=tmp.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 4, "Y"))
        elif axis == "Y":
            bmesh.ops.rotate(tmp, verts=tmp.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 4, "X"))
        c = (cx, cy, (z0 + z1) / 2) if axis == "Z" else ((z0 + z1) / 2, cy, cx) if axis == "X" else (cx, (z0 + z1) / 2, cy)
        bmesh.ops.translate(tmp, vec=c, verts=tmp.verts)
        self._merge(tmp, m, tile)

    def sphere(self, cx, cy, cz, r, m, seg=8):
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=seg, v_segments=max(4, seg // 2), radius=r)
        bmesh.ops.translate(tmp, vec=(cx, cy, cz), verts=tmp.verts)
        self._merge(tmp, m, 16.0)

    def blade(self, base, direction, length, width, droop, m, segs=4):
        """A leaf: a strip from `base` along `direction` (xy), arching up then drooping (two-sided via the shader)."""
        tmp = bmesh.new()
        d = Vector((direction[0], direction[1], 0)).normalized()
        side = Vector((-d.y, d.x, 0))
        rows = []
        for k in range(segs + 1):
            t = k / segs
            p = Vector(base) + d * (length * t) + Vector((0, 0, length * 0.9 * math.sin(t * math.pi * 0.62) - droop * t * t))
            w = width * (0.35 + math.sin(t * math.pi) * 0.65) * (1 - 0.7 * t) + 0.3
            rows.append((tmp.verts.new(p - side * w / 2), tmp.verts.new(p + side * w / 2)))
        for k in range(segs):
            tmp.faces.new((rows[k][0], rows[k][1], rows[k + 1][1], rows[k + 1][0]))
        self._merge(tmp, m, 16.0)

    def quad(self, pts, m, uvs=((0, 0), (1, 0), (1, 1), (0, 1))):
        """A single textured quad (a screen, a sign): uvs mapped 0..1 over the image."""
        vs = [self.bm.verts.new(p) for p in pts]
        f = self.bm.faces.new(vs)
        f.material_index = self._mi(m)
        for lp, uv in zip(f.loops, uvs):
            lp[self.uv].uv = uv

    def _merge(self, tmp, m, tile):
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        before = set(self.bm.faces)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        self.bm.faces.ensure_lookup_table()
        new = [f for f in self.bm.faces if f not in before]
        self.bm.normal_update()
        self._finish(new, m, tile)

    def object(self):
        me = bpy.data.meshes.new("asset_" + self.name)
        bmesh.ops.scale(self.bm, vec=(CM, CM, CM), verts=self.bm.verts)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        o = bpy.data.objects.new("asset_" + self.name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


# ---------------------------------------------------------------- the palette (the base's: navy, steel, warm wood, amber)
def P():
    t = {}
    # (GPT review 1: broader value / hue separation between metal, paint, wood, fabric, plastic - at game distance only
    # the albedo reads; straighter, finer wood grain laid per board)
    t["wood"] = mat("wood", "#8a5e36", tex_wood("t_wood", "#946640", "#5a3820"))
    t["wood_dark"] = mat("wood_dark", "#4a3020", tex_wood("t_wood_dark", "#583822", "#2e1c10"))
    t["laminate"] = mat("laminate", "#8a7048", tex_wood("t_laminate", "#8e744c", "#6a5436"))
    ins = bpy.data.images.load(os.path.join(ROOT, "tools", "lobby_art_src", "sprites", "floor_insignia.png"), check_existing=True)
    ins.pack()
    t["insignia"] = mat("insignia", "#d4a246", ins)
    t["insignia"].blend_method = "CLIP" if hasattr(t["insignia"], "blend_method") else None
    _a = t["insignia"].node_tree.nodes
    t["insignia"].node_tree.links.new(_a["Image Texture"].outputs["Alpha"], _a["Principled BSDF"].inputs["Alpha"])
    t["steel"] = mat("steel", "#9aa3b6", tex_brushed("t_steel", "#9aa3b6"), metal=0.3, rough=0.5)
    t["steel_dark"] = mat("steel_dark", "#3a404f", tex_brushed("t_steel_dark", "#3a404f"), metal=0.3, rough=0.5)
    t["paint_grey"] = mat("paint_grey", "#7d8494", tex_noise("t_paint_grey", "#7d8494", 0.04))
    t["chrome"] = mat("chrome", "#dde2ea", metal=0.6, rough=0.3)
    t["black"] = mat("black", "#141519", rough=0.8)
    t["seam"] = mat("seam", "#20160e")
    global a_seam
    a_seam = t["seam"]
    t["navy"] = mat("navy", "#2b3350", tex_noise("t_navy", "#2b3350", 0.06))
    t["fabric"] = mat("fabric", "#323e66", tex_noise("t_fabric", "#323e66", 0.18, 3.0, weave=True))
    t["fabric_dark"] = mat("fabric_dark", "#28325c", tex_noise("t_fabric_dark", "#28325c", 0.16, 3.0, weave=True))
    t["piping"] = mat("piping", "#1c2240")
    t["vinyl"] = mat("vinyl", "#243058", tex_noise("t_vinyl", "#243058", 0.04, 1.5), rough=0.45)
    t["seat_vinyl"] = mat("seat_vinyl", "#2c313f", tex_noise("t_seat_vinyl", "#2c313f", 0.05, 1.5), rough=0.45)
    t["felt"] = mat("felt", "#2f8a4c", tex_noise("t_felt", "#2f8a4c", 0.08, 4.0))
    t["rubber"] = mat("rubber", "#246a3a", rough=0.9)
    t["amber"] = mat("amber", "#d4a246", metal=0.4, rough=0.4)
    t["cork"] = mat("cork", "#a8794a", tex_cork("t_cork"))
    t["paper"] = mat("paper", "#efe9d6", tex_papers("t_papers"))
    t["white"] = mat("white", "#e8ebee", tex_noise("t_white", "#e8ebee", 0.03))
    t["bottle"] = mat("bottle", "#dcedf8", rough=0.2, emit=0.15)
    t["water"] = mat("water", "#4f8fd0", rough=0.2)
    t["pot"] = mat("pot", "#6a4a38", tex_noise("t_pot", "#6a4a38", 0.08))
    t["soil"] = mat("soil", "#3a2a1e", tex_noise("t_soil", "#3a2a1e", 0.2, 4.0))
    t["stem"] = mat("stem", "#6a5a3a")
    t["leaf"] = mat("leaf", "#3e5a3a", tex_noise("t_leaf", "#3e5a3a", 0.10, 2.0))
    t["leaf_hi"] = mat("leaf_hi", "#5a7448", tex_noise("t_leaf_hi", "#5a7448", 0.10, 2.0))
    t["red"] = mat("red", "#c0281e", rough=0.5)
    t["crt"] = mat("crt", "#5a8fc0", tex_crt("t_crt"), emit=1.2)
    t["vend"] = mat("vend", "#ffffff", tex_vend("t_vend"), emit=0.4)
    t["juke"] = mat("juke", "#ffcf6a", tex_juke("t_juke"), emit=0.45)
    t["map"] = mat("map", "#2c5aa0", tex_map("t_map"), emit=0.6)
    t["radar"] = mat("radar", "#3fd06a", tex_radar("t_radar"), emit=1.5)
    t["records"] = mat("records", "#4fb0e0", tex_records("t_records"), emit=1.2)
    t["sconce"] = mat("sconce", "#ffb860", emit=3.0)
    t["lamp_g"] = mat("lamp_g", "#6fe08a", emit=3.0)
    t["lamp_a"] = mat("lamp_a", "#ffb347", emit=3.0)
    t["lamp_r"] = mat("lamp_r", "#ff5a4a", emit=3.0)
    t["glass"] = mat("glass", "#9cc6e0", rough=0.1)
    t["mug"] = mat("mug", "#e8e2d0")
    t["folder"] = mat("folder", "#c9a227")
    t["tray"] = mat("tray", "#8c96a8", metal=0.3)
    t["cream"] = mat("cream", "#a8903c", emit=0.12)
    return t


# ---------------------------------------------------------------- the assets (cm; origin = floor footprint centre; front -Y)
def legs4(a, x, y, inset, s, z1, m, bevel=0.6):
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * (x - inset - s / 2), sy * (y - inset - s / 2)
            a.box(cx - s / 2, cx + s / 2, cy - s / 2, cy + s / 2, 0, z1, m, bevel)


def boards(a, x0, x1, y0, y1, z, n, along="X"):
    """Dark seams on a wooden top: n boards along X (or Y)."""
    for k in range(1, n):
        if along == "X":
            y = y0 + (y1 - y0) * k / n
            a.box(x0 + 1, x1 - 1, y - 0.25, y + 0.25, z, z + 0.08, a_seam)
        else:
            x = x0 + (x1 - x0) * k / n
            a.box(x - 0.25, x + 0.25, y0 + 1, y1 - 1, z, z + 0.08, a_seam)


a_seam = None


def mess_table(t):
    """The mess table for eight (the hub's centrepiece, 2.6 m square, chibi scale): a laminated top with a hardwood edge
    strip and the squadron's winged emblem inlaid in amber, a deep steel apron, four square steel legs with stretchers;
    papers, a mug and a datapad left on it."""
    a = Asset("mess_table")
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * 112, sy * 112
            a.box(cx - 6, cx + 6, cy - 6, cy + 6, 0, 40, t["steel_dark"], 0.8)
            a.box(cx - 8, cx + 8, cy - 8, cy + 8, 0, 2, t["black"], 0.6)
    for k in (-1, 1):
        a.box(-106, 106, k * 112 - 2, k * 112 + 2, 9, 13, t["steel_dark"], 0.4)
    a.box(-124, 124, -124, 124, 34, 44, t["steel_dark"], 0.8)
    a.box(-130, 130, -130, 130, 44, 47.5, t["wood_dark"], 1.0)
    a.box(-126, 126, -126, 126, 47.5, 48, t["laminate"], 0.0, tile=60)
    a.quad([(-80, 47, 48.1), (80, 47, 48.1), (80, -47, 48.1), (-80, -47, 48.1)][::-1], t["insignia"],
           uvs=((0, 0), (1, 0), (1, 1), (0, 1)))                              # the emblem (its star to the north)
    for (x, y, r) in ((-70, 70, 14), (-48, 82, -8)):                          # papers
        a.box(x - 15, x + 15, y - 20, y + 20, 48, 48.4, t["paper"], 0.0, rot=("Z", r), pivot=(x, y, 48))
    a.cyl(40, 76, 48, 55, 4, t["mug"], 10)                                    # a mug
    a.box(70, 100, 66, 86, 48, 50, t["black"], 0.6)                           # a datapad
    a.quad([(73, 69, 50.1), (97, 69, 50.1), (97, 83, 50.1), (73, 83, 50.1)], t["radar"])
    return a

def mess_chair(t):
    """The hub's mess chair (the sitter faces -Y): dark steel legs, a padded charcoal seat and a high padded back with an
    amber piping line."""
    a = Asset("mess_chair")
    legs4(a, 16, 16, 1, 2.6, 21, t["steel_dark"], 0.3)
    a.box(-15.5, 15.5, -15.5, 15.5, 20, 22, t["steel_dark"], 0.3)
    a.box(-14.5, 14.5, -14.5, 13.5, 22, 26, t["seat_vinyl"], 1.6)
    for sx in (-1, 1):
        a.box(sx * 13.5 - 1.5, sx * 13.5 + 1.5, 12, 15.6, 21, 52, t["steel_dark"], 0.3)
    a.box(-13, 13, 12.5, 16.5, 28, 51, t["seat_vinyl"], 1.6, rot=("X", -6), pivot=(0, 14, 28))
    a.box(-12, 12, 11.8, 12.4, 46, 47.2, t["amber"], 0.1, rot=("X", -6), pivot=(0, 14, 28))
    return a

def pool_table(t):
    """A pool table (2.4 x 1.3 m): a heavy underframe (thick square legs, a stretcher frame), a panelled wooden cabinet,
    the bed recessed under thick rubber cushions, hardwood rails with sights, six pocket openings with their leather
    drops, the balls racked, the cue ball and a cue (GPT review: thicker cushions, recessed bed, real pockets)."""
    a = Asset("pool_table")
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * 96, sy * 44
            a.box(cx - 8, cx + 8, cy - 8, cy + 8, 0, 18, t["wood_dark"], 1.0)
            a.box(cx - 10, cx + 10, cy - 10, cy + 10, 0, 2.5, t["black"], 0.6)
    a.box(-96, 96, -3, 3, 5, 9, t["wood_dark"], 0.6)                        # the stretcher
    for sx in (-1, 1):
        a.box(sx * 96 - 3, sx * 96 + 3, -44, 44, 5, 9, t["wood_dark"], 0.6)
    a.box(-113, 113, -58, 58, 16, 28, t["wood_dark"], 1.2, tile=40)        # the cabinet
    for k in range(4):                                                     # its panels
        x = -84 + k * 56
        a.box(x - 22, x + 22, -58.6, -57.8, 18, 26, t["wood"], 0.4)
    for (x0, x1, y0, y1) in ((-120, 120, -65, -55), (-120, 120, 55, 65), (-120, -110, -55, 55), (110, 120, -55, 55)):
        a.box(x0, x1, y0, y1, 28, 33, t["wood"], 1.0, tile=40)             # rails (a frame round the bed)
    a.box(-104, 104, -49, 49, 28.5, 30.2, t["felt"], 0.0, tile=48)         # the bed, recessed
    for (x0, x1, y0, y1) in ((-104, 104, -55, -49), (-104, 104, 49, 55), (-110, -104, -49, 49), (104, 110, -49, 49)):
        a.box(x0, x1, y0, y1, 30, 33.6, t["rubber"], 1.0)                  # cushions
    for (px, py) in ((-106, -51), (0, -53), (106, -51), (-106, 51), (0, 53), (106, 51)):
        a.cyl(px, py, 29.5, 33.9, 5.2, t["black"], 14)                    # the pocket mouths, round
        a.cyl(px, py * 1.05, 22, 29.5, 4.5, mat("leather", "#3a2416"), 8)  # their drops
    cols = ["#e0c020", "#2c5aa0", "#c0392b", "#6a3a9a", "#e08a20", "#2f7a46", "#7a2a1a", "#17181d"]
    k = 0
    r = 2.6
    for row in range(5):
        for j in range(row + 1):
            x = 50 + row * r * 1.75
            y = (j - row / 2) * r * 2.05
            a.sphere(x, y, 30.2 + r, r, mat("ball%d" % (k % 8), cols[k % 8]), 8)
            k += 1
    a.sphere(-60, 0, 30.2 + r, r, t["white"], 8)
    a.cyl(31.2, 14, -90, 60, 1.0, t["wood"], 6, r2=0.6, axis="X")
    return a


def sofa(t, seats=3, width=180, name="sofa", upright=False):
    """A lounge sofa: short dark legs, a wooden plinth, piped fabric seat cushions (one per place), back cushions
    leaning on the vinyl frame, padded arms with a rolled top."""
    a = Asset(name)
    W, Dp = width / 2, 36
    arm = 10
    legs4(a, W, Dp, 4, 6, 6, t["black"], 0.6)
    a.box(-W + 1, W - 1, -Dp + 1, Dp - 1, 6, 15, t["wood_dark"], 1.0)
    a.box(-W + arm, W - arm, -Dp + 2, Dp - 2, 15, 18, t["vinyl"], 0.8)
    w = (2 * W - 2 * arm) / seats
    for k in range(seats):
        x0 = -W + arm + k * w
        a.box(x0 + 1, x0 + w - 1, -Dp + (8 if upright else 2), Dp - 20, 18, 27, t["fabric"], 2.6, tile=40)
        yf = -Dp + (8 if upright else 2)
        a.box(x0 + 1.5, x0 + w - 1.5, yf - 0.6, yf + 0.2, 25.6, 26.6, t["piping"])            # piping, the seat's front
        a.box(x0 + 1.5, x0 + w - 1.5, Dp - 21, Dp - 9, 24, 46, t["fabric_dark"], 2.6, tile=40,
              rot=("X", -4 if upright else -12), pivot=(0, Dp - 15, 24))
    a.box(-W + arm, W - arm, Dp - 9, Dp - 1, 15, 42, t["vinyl"], 1.2)
    for sx in (-1, 1):
        x0, x1 = (-W, -W + arm) if sx < 0 else (W - arm, W)
        top = 28 if upright else 32
        a.box(x0, x1, -Dp + (6 if upright else 1), Dp - 1, 15, top, t["vinyl"], 1.4)
        a.cyl((x0 + x1) / 2, top, -Dp + (6 if upright else 1), Dp - 1, arm / 2 + 0.5, t["vinyl"], 10, axis="Y", tile=40)
    return a


def armchair(t):
    """One place (GPT review: it read as a one-person sofa): 66 cm wide, a deeper back cushion."""
    return sofa(t, 1, 66, "armchair", upright=True)


def coffee_table(t):
    """A low table (1.4 x 0.7 m): three boards on a frame with an edge strip, four tapered legs, a lower shelf with
    magazines, a mug and an ashtray."""
    a = Asset("coffee_table")
    for sx in (-1, 1):
        for sy in (-1, 1):
            a.cyl(sx * 62, sy * 28, 0, 22, 2.6, t["wood_dark"], 8, r2=3.2)
    a.box(-64, 64, -30, 30, 6, 8, t["wood_dark"], 0.5)
    for k, col in enumerate(("#c0392b", "#e8e2d0", "#2c6ac0")):                # a stack of magazines on the shelf
        a.box(-52, -22, -14, 10, 8 + k * 1.4, 9.3 + k * 1.4, mat("mag%d" % k, col), 0.2, rot=("Z", 6 - k * 5), pivot=(-37, -2, 8))
    a.box(-66, 66, -31, 31, 19, 22, t["wood_dark"], 0.6)                   # the frame
    a.box(-70, 70, -35, 35, 22, 25, t["wood"], 0.8, tile=40)               # the top
    boards(a, -70, 70, -35, 35, 25, 3, "X")
    a.cyl(30, 10, 25, 31, 3.2, t["mug"], 10)
    a.cyl(-35, -12, 25, 26.5, 5, t["steel"], 10)
    return a


def tv_unit(t):
    """The 1998 TV corner (2.2 m along the wall): a low wooden cabinet (two panelled doors, an open shelf with a VCR
    and tapes), a deep CRT set on top with its screen on, rabbit-ear aerials."""
    a = Asset("tv_unit")
    W, Dp = 110, 25
    a.box(-W, W, -Dp + 2, Dp, 0, 4, t["black"], 0.5)
    a.box(-W, W, -Dp, Dp, 4, 40, t["steel_dark"], 1.0, tile=40)          # a steel cabinet (the hub's: military issue)
    for (x0, x1) in ((-W + 4, -40), (40, W - 4)):                          # its doors
        a.box(x0, x1, -Dp - 0.6, -Dp + 1, 8, 36, t["navy"], 0.6)
        a.box(x0 + 4, x1 - 4, -Dp - 1.0, -Dp - 0.4, 30, 32, t["amber"], 0.2)
    a.box(-38, 38, -Dp - 0.2, -Dp + 18, 8, 36, t["black"], 0.3)            # the open shelf
    a.box(-30, 30, -Dp + 1, -Dp + 16, 12, 19, t["steel_dark"], 0.5)        # the VCR
    a.box(10, 18, -Dp + 0.6, -Dp + 1.2, 15, 17, t["lamp_g"])
    for k in range(5):                                                     # tapes
        a.box(-32 + k * 6, -27 + k * 6, -Dp + 2, -Dp + 16, 22, 34, mat("tape%d" % (k % 3), ["#2a2a30", "#d8d0b8", "#3a4a8a"][k % 3]), 0.3)
    for x in (-44, 44):
        a.box(x - 1.5, x + 1.5, -Dp - 2, -Dp - 0.6, 20, 26, t["amber"], 0.3)
    a.box(-46, 46, -22, 22, 40, 97, t["steel_dark"], 5.0, tile=60)
    a.box(-44, 44, -24, -18, 42, 95, t["black"], 3.0)
    a.quad([(-38, -24.2, 48), (32, -24.2, 48), (32, -24.2, 89), (-38, -24.2, 89)], t["crt"])
    for k in range(3):
        a.box(36, 41, -24.6, -23.8, 79 - k * 7, 83 - k * 7, t["steel"])
    a.box(37, 40, -24.6, -23.8, 49, 52, t["lamp_r"])
    a.cyl(0, 0, 97, 99, 8, t["black"], 10)
    for s in (-1, 1):
        a.box(-0.4, 0.4, -0.4, 0.4, 99, 139, t["chrome"], rot=("Y", s * 28), pivot=(0, 0, 99))
    return a


def bench(t):
    """A waiting bench (2.4 m): three steel U frames, four wooden slats."""
    a = Asset("bench")
    W = 120
    for x in (-108, 0, 108):
        for sy in (-1, 1):
            a.box(x - 2, x + 2, sy * 15 - 2, sy * 15 + 2, 0, 20, t["steel_dark"], 0.4)
        a.box(x - 2, x + 2, -17, 17, 18, 20, t["steel_dark"], 0.4)
    for k in range(4):
        y0 = -18 + k * 9.5
        a.box(-W, W, y0, y0 + 7.5, 20, 23.5, t["wood"], 1.0, tile=40)
    return a


def plant(t):
    """A potted dracaena (GPT review: broader clusters, varied emergence, no radial pattern): a tapered pot with a rim,
    soil, three canes of different heights each ending in a rosette of broad arching leaves, and a few low leaves."""
    a = Asset("plant")
    a.cyl(0, 0, 0, 26, 16, t["pot"], 14, r2=20)
    a.cyl(0, 0, 24, 29, 21.5, t["pot"], 14)
    a.cyl(0, 0, 27, 27.6, 19, t["soil"], 14)
    canes = [(-6, 4, 52), (7, -3, 84), (1, 7, 66)]
    k = 0
    for (cx, cy, top) in canes:
        a.cyl(cx, cy, 27, top, 1.6, t["stem"], 6)
        n = 7
        for j in range(n):
            ang = j * (2 * math.pi / n) + (k * 0.9)
            L = 22 + ((j * 7 + k * 3) % 5) * 3
            droop = 16 + ((j * 5) % 3) * 6
            d = (math.cos(ang), math.sin(ang))
            a.blade((cx + d[0] * 2.5, cy + d[1] * 2.5, top - 1), d, L, 9.0, droop, t["leaf"] if (j + k) % 2 else t["leaf_hi"], 5)
        k += 1
    return a


def water_cooler(t):
    """A water cooler (40 x 50 cm, 1.35 m): a white body with a recessed front, red and blue taps over a drip tray, and
    the bottle seated upside down in its collar: pale plastic with a shoulder and neck, the water line showing."""
    a = Asset("water_cooler")
    a.box(-17, 17, -20, 22, 0, 4, t["steel_dark"], 0.6)
    a.box(-17, 17, -20, 22, 4, 96, t["white"], 2.0)
    a.box(-12, 12, -21, -19, 50, 80, t["paint_grey"], 0.6)
    a.box(-8, -3, -24, -20, 68, 72, mat("tap_b", "#3a6ed0"), 0.4)
    a.box(3, 8, -24, -20, 68, 72, t["red"], 0.4)
    a.box(-11, 11, -26, -19, 52, 54, t["steel_dark"], 0.4)
    a.cyl(0, 1, 96, 100, 9, t["paint_grey"], 12)                            # the collar
    a.cyl(0, 1, 100, 104, 3.5, t["bottle"], 10)                             # the neck
    a.cyl(0, 1, 104, 108, 4, t["water"], 12, r2=11)                          # the shoulder, wide
    a.cyl(0, 1, 108, 112, 11, t["water"], 14, r2=15)
    a.cyl(0, 1, 112, 122, 15, t["water"], 16)                                # the water (upside down: at the neck end)
    a.cyl(0, 1, 122, 122.8, 15.4, t["white"], 16)                            # the water line
    a.cyl(0, 1, 122.8, 134, 15, t["bottle"], 16)                             # the empty plastic above
    a.cyl(0, 1, 134, 137, 15, t["bottle"], 16, r2=12)
    return a


def archive(t):
    """The ARCHIVE (1.3 m along the wall): three steel filing cabinets (four drawers each, pulls and label cards) under
    an open shelf unit of labelled binders and archive boxes, a back panel and a top (GPT review: no loose books, no
    lamp)."""
    a = Asset("archive")
    W, Dp = 65, 35
    for k in range(3):
        x0 = -W + k * (2 * W / 3)
        x1 = x0 + 2 * W / 3 - 1
        a.box(x0, x1, -Dp + 2, Dp, 0, 100, t["paint_grey"], 1.0)
        for j in range(4):
            z0 = 4 + j * 24
            a.box(x0 + 2.5, x1 - 2.5, -Dp + 0.8, -Dp + 2.2, z0 + 1.5, z0 + 22, t["paint_grey"], 0.6)
            cx = (x0 + x1) / 2
            a.box(cx - 6, cx + 6, -Dp - 0.8, -Dp + 0.8, z0 + 8, z0 + 10, t["chrome"], 0.3)
            a.box(cx - 4.5, cx + 4.5, -Dp - 0.2, -Dp + 0.8, z0 + 13, z0 + 18, t["paper"], 0.1)
    a.box(-W, W, -Dp + 8, Dp, 100, 102, t["steel_dark"], 0.5)              # the shelf unit: its floor
    a.box(-W, W, Dp - 2, Dp, 102, 150, t["steel_dark"], 0.5)               # back
    for x in (-W, -1, W - 2):
        a.box(x, x + 2, -Dp + 8, Dp, 102, 150, t["steel_dark"], 0.5)       # sides and the divider
    a.box(-W, W, -Dp + 8, Dp, 150, 152, t["steel_dark"], 0.5)              # top
    cols = ["#2f4f7a", "#6b4a32", "#4d5638", "#7a6a30", "#2f4f7a", "#5a3f70"]
    for k in range(7):                                                     # binders, left bay
        x = -W + 3 + k * 8.6
        a.box(x, x + 7.6, -Dp + 10, Dp - 4, 102, 132, mat("file%d" % (k % 6), cols[k % 6]), 0.5)
        a.box(x + 2, x + 5.6, -Dp + 9.6, -Dp + 10, 118, 126, t["paper"])
    for k in range(3):                                                     # archive boxes, right bay
        x = 3 + k * 20.5
        a.box(x, x + 19, -Dp + 10, Dp - 4, 102, 122, mat("abox", "#c2a87a"), 0.6)
        a.box(x + 5, x + 14, -Dp + 9.6, -Dp + 10, 108, 114, t["paper"])
    return a


def notice_board(t):
    """A cork notice board on the wall (2 m), on a wall cleat: a thick wooden frame, the cork, paperwork pinned."""
    a = Asset("notice_board")
    W = 100
    a.box(-W + 10, W - 10, 13, 15, 186, 192, t["steel_dark"], 0.3)          # the wall cleat
    a.box(-W, W, 9, 15, 90, 190, t["wood_dark"], 1.0)                      # the frame (6 cm deep)
    a.box(-W + 5, W - 5, 8.4, 9, 95, 185, t["cork"], 0.0, tile=60)
    for (x, z, w, h) in ((-88, 120, 30, 42), (-50, 145, 26, 32), (-14, 112, 34, 48), (28, 140, 28, 36), (64, 104, 24, 32), (66, 150, 26, 30)):
        a.quad([(x, 8.2, z), (x + w, 8.2, z), (x + w, 8.2, z + h), (x, 8.2, z + h)], t["paper"])
        a.box(x + w / 2 - 1.2, x + w / 2 + 1.2, 7.2, 8.2, z + h - 4, z + h - 1.6, t["red"])
    return a


def jukebox(t):
    """The jukebox (GPT review: rebuild its face): a narrow waisted lower cabinet, a wide arched top with a big lit
    arched window (bubble tubes, the record seen through it), a chrome perimeter arch, the selector strip, the grille."""
    a = Asset("jukebox")
    Dp = 26
    a.box(-28, 28, -Dp, Dp, 0, 6, t["black"], 0.6)
    a.box(-25, 25, -Dp + 1, Dp, 6, 40, t["wood_dark"], 2.0, tile=40)        # the narrow waist
    a.box(-32, 32, -Dp, Dp, 40, 68, t["wood"], 2.0, tile=40)                # the upper cabinet
    a.cyl(0, 68, -Dp, Dp, 32, t["wood"], 20, axis="Y", tile=40)             # the arch
    # the lit arched window: a fan of quads following the arch, plus the rectangle under it
    R, cz, y = 26.0, 68.0, -Dp - 0.5
    a.quad([(-R, y, 44), (R, y, 44), (R, y, cz), (-R, y, cz)], t["juke"], uvs=((0, 0), (1, 0), (1, 0.4), (0, 0.4)))
    n = 10
    for k in range(n):
        a0, a1 = math.pi * k / n, math.pi * (k + 1) / n
        p0 = (R * math.cos(a0), y, cz + R * math.sin(a0))
        p1 = (R * math.cos(a1), y, cz + R * math.sin(a1))
        uv = lambda p: (0.5 + p[0] / (2 * R), 0.4 + 0.6 * (p[2] - cz) / R)
        a.quad([(0, y, cz), p0, p1, (0, y, cz)], t["juke"], uvs=(uv((0, y, cz)), uv(p0), uv(p1), uv((0, y, cz))))
    for k in range(n):                                                     # the chrome perimeter arch
        a0 = math.pi * (k + 0.5) / n
        x, z = (R + 2.5) * math.cos(a0), cz + (R + 2.5) * math.sin(a0)
        a.box(x - 3, x + 3, -Dp - 1.5, -Dp, z - 1.4, z + 1.4, t["chrome"], 0.3, rot=("Y", -math.degrees(a0) + 90), pivot=(x, -Dp, z))
    for sx in (-1, 1):
        a.box(sx * (R + 2.5) - 1.4, sx * (R + 2.5) + 1.4, -Dp - 1.5, -Dp, 42, cz, t["chrome"], 0.3)
    a.box(-28, 28, -Dp - 3, -Dp, 38, 44, t["chrome"], 0.6)                  # the selector strip (bigger)
    for k in range(10):
        a.box(-25 + k * 5.2, -21.4 + k * 5.2, -Dp - 4, -Dp - 3, 39.2, 42.8, t["amber"] if k % 3 else t["white"], 0.4)
    a.box(-23, 23, -Dp, -Dp + 1.2, 8, 38, t["chrome"], 1.0)                 # the lower front: a chrome surround,
    a.box(-20, 20, -Dp - 0.4, -Dp, 10, 36, mat("juke_cream", "#f2e6c8"), 0.6)  # a cream panel,
    for k in range(5):                                                      # the speaker's chrome bars, tapering
        hw = 16 - k * 1.2
        a.box(-hw, hw, -Dp - 1.2, -Dp - 0.4, 13 + k * 4.4, 15 + k * 4.4, t["chrome"], 0.3)
    return a


def vending(t):
    """The PEEPMASTER vending machine (1 x 0.7 m, 1.5 m): a red steel cabinet, a lit glass window of snacks in a chrome
    frame, the control column (keypad, coin slot, a little display), the bin, and the branded crown: a lit cream header
    with an abstract mascot badge (GPT review: make it the PEEPMASTER, no readable text)."""
    a = Asset("vending")
    W, Dp = 50, 35
    a.box(-W, W, -Dp + 2, Dp, 0, 136, mat("vend_green", "#3d5a38", tex_noise("t_vend_green", "#3d5a38", 0.08)), 2.0)
    a.quad([(-44, -Dp + 0.4, 34), (18, -Dp + 0.4, 34), (18, -Dp + 0.4, 126), (-44, -Dp + 0.4, 126)], t["vend"])
    for (x0, x1, z0, z1) in ((-46, 20, 32, 34.5), (-46, 20, 125.5, 128), (-46, -43.5, 32, 128), (17.5, 20, 32, 128)):
        a.box(x0, x1, -Dp - 1, -Dp + 2, z0, z1, t["chrome"], 0.3)
    a.box(24, 46, -Dp - 0.6, -Dp + 2, 50, 124, t["black"], 0.6)
    a.box(27, 43, -Dp - 1.0, -Dp, 108, 120, mat("vend_lcd", "#6fe08a", emit=1.5), 0.2)
    for r in range(4):
        for c in range(3):
            a.box(28 + c * 5, 31.5 + c * 5, -Dp - 1.2, -Dp, 82 + r * 5.5, 85.5 + r * 5.5, t["steel"], 0.2)
    a.box(32, 38, -Dp - 1.2, -Dp, 66, 74, t["chrome"], 0.4)
    a.box(-40, 14, -Dp - 0.8, -Dp + 2, 8, 26, t["black"], 0.8)
    a.box(-W - 1, W + 1, -Dp - 2, Dp, 136, 158, t["cream"], 2.0)            # the crown
    a.box(-W - 1.5, W + 1.5, -Dp - 2.5, Dp + 0.5, 134, 137, t["chrome"], 0.4)
    a.cyl(-30, 147, -Dp - 2.6, -Dp - 2, 8, t["red"], 14, axis="Y")           # the mascot badge: a red disc
    a.cyl(-30, 149, -Dp - 3.0, -Dp - 2.6, 3, t["white"], 10, axis="Y")       # its eye
    for k in range(4):                                                      # and the brand stripes
        a.box(-16 + k * 16, -4 + k * 16, -Dp - 2.6, -Dp - 2, 142, 152, t["red"], 0.3, rot=("Y", 12), pivot=(-10 + k * 16, -Dp - 2.3, 147))
    return a


def mission_board(t):
    """The MISSION BOARD on the wall (4.2 m), on two heavy wall brackets: a navy back box, an amber-lined bezel, the lit
    tactical map, orders and photos at its sides, status lamps, a control shelf on brackets with a keyboard and a CRT."""
    a = Asset("mission_board")
    W = 210
    Dp = 17
    for x in (-150, 150):                                                  # the wall brackets behind it
        a.box(x - 8, x + 8, Dp - 4, Dp, 120, 230, t["steel_dark"], 0.6)
    a.box(-W, W, Dp - 24, Dp - 4, 55, 285, t["navy"], 1.0)
    for (x0, x1, z0, z1) in ((-W, W, 271, 285), (-W, W, 55, 69), (-W, -W + 14, 55, 285), (W - 14, W, 55, 285)):
        a.box(x0, x1, Dp - 32, Dp - 24, z0, z1, t["navy"], 0.8)
    a.box(-W + 14, W - 14, Dp - 32.6, Dp - 32, 264, 267, t["amber"])
    a.quad([(-150, Dp - 24.5, 80), (150, Dp - 24.5, 80), (150, Dp - 24.5, 262), (-150, Dp - 24.5, 262)], t["map"])
    for (x, z) in ((-192, 200), (-192, 110), (160, 210), (160, 120)):
        a.quad([(x, Dp - 24.6, z), (x + 32, Dp - 24.6, z), (x + 32, Dp - 24.6, z + 44), (x, Dp - 24.6, z + 44)], t["paper"])
    for k, lm in enumerate(("lamp_a", "lamp_g", "lamp_a", "lamp_r", "lamp_g")):
        x = -120 + k * 60
        a.box(x - 6, x + 6, Dp - 33, Dp - 32, 274, 281, t[lm])
    a.box(-170, 170, -Dp, Dp - 24, 56, 62, t["steel_dark"], 0.6)
    for x in (-130, 130):
        a.box(x - 3, x + 3, -Dp + 2, Dp - 24, 34, 56, t["steel_dark"], 0.4)
    a.box(-60, 30, -Dp + 2, -Dp + 14, 62, 64, t["black"], 0.4)
    a.box(50, 90, -Dp + 2, -Dp + 26, 62, 92, t["steel_dark"], 2.0)
    a.quad([(54, -Dp + 1.6, 66), (86, -Dp + 1.6, 66), (86, -Dp + 1.6, 88), (54, -Dp + 1.6, 88)], t["radar"])
    return a


def mission_watch(t):
    """The MISSION WATCH console (GPT review: usable controls): a steel cabinet with a wrist-rest work surface, a deck
    tilted 25 degrees with big chibi-sized keys and switches, the monitor in its own housing on a neck, lamps."""
    a = Asset("mission_watch")
    W, Dp = 35, 25
    a.box(-W, W, -Dp + 8, Dp, 0, 50, t["steel_dark"], 1.2)
    a.box(-W - 1, W + 1, -Dp, -Dp + 10, 48, 51, t["paint_grey"], 0.8)      # the work surface / wrist rest
    pv = (0, -Dp + 9, 50)
    a.box(-W, W, -Dp + 9, Dp - 6, 50, 56, t["paint_grey"], 0.8, rot=("X", 25), pivot=pv)  # the deck, tilted 25 degrees
    # its controls, grouped (GPT review 2), built flat and tilted with the deck: the radar cluster (a trackball in a
    # ring of four keys), a row of comms toggles, two big guarded action switches
    a.box(-27, -13, -Dp + 11, -Dp + 25, 56, 57, t["black"], 0.5, rot=("X", 25), pivot=pv)
    a.sphere(-20, -Dp + 18, 57.8, 3.2, t["amber"], 8)
    for (dx, dy) in ((0, 5.5), (0, -5.5), (5.5, 0), (-5.5, 0)):
        a.box(-20 + dx - 1.6, -20 + dx + 1.6, -Dp + 18 + dy - 1.6, -Dp + 18 + dy + 1.6, 57, 58.4, t["paint_grey"], 0.3, rot=("X", 25), pivot=pv)
    for k in range(5):
        x = -8 + k * 4.5
        a.box(x, x + 2, -Dp + 13, -Dp + 17, 56, 57, t["black"], 0.2, rot=("X", 25), pivot=pv)
        a.box(x + 0.5, x + 1.5, -Dp + 14, -Dp + 15.5, 57, 60, t["chrome"], 0.1, rot=("X", 25), pivot=pv)
    for k, m in enumerate((t["red"], t["amber"])):
        x = 16 + k * 10
        a.box(x - 4, x + 4, -Dp + 12, -Dp + 22, 56, 57.2, t["steel"], 0.4, rot=("X", 25), pivot=pv)
        a.box(x - 2.5, x + 2.5, -Dp + 14, -Dp + 20, 57.2, 60.5, m, 0.6, rot=("X", 25), pivot=pv)
    a.box(-4, 4, 6, 14, 56, 66, t["steel_dark"], 0.6)                      # the neck
    a.box(-26, 26, -4, Dp, 66, 112, t["steel_dark"], 3.0)                  # the monitor housing
    a.box(-24, 24, -5.5, -3.5, 68, 110, t["black"], 1.5)
    a.quad([(-20, -5.8, 72), (20, -5.8, 72), (20, -5.8, 106), (-20, -5.8, 106)], t["radar"])
    for k, lm in enumerate(("lamp_a", "lamp_a", "lamp_g", "lamp_a")):
        a.box(-26 + k * 8, -21 + k * 8, -Dp + 7.4, -Dp + 8.2, 40, 45, t[lm])
    return a


def wall_clock(t):
    """A wall clock (30 cm), 2.1 m up the wall (its back at +Y): a black rim, a cream face, hour marks, two hands."""
    a = Asset("wall_clock")
    a.cyl(0, 210, 10, 15, 15, t["black"], 20, axis="Y")
    a.cyl(0, 210, 9.4, 10, 13, mat("clock_face", "#f2ead6"), 20, axis="Y")
    for k in range(12):
        ang = k * math.pi / 6
        x, z = math.sin(ang) * 11, 210 + math.cos(ang) * 11
        a.box(x - 0.6, x + 0.6, 9.0, 9.4, z - 1.2, z + 1.2, t["black"], rot=("Y", -math.degrees(ang)), pivot=(x, 9.2, z))
    a.box(-0.6, 0.6, 8.6, 9.0, 210, 217, t["black"], rot=("Y", -60), pivot=(0, 8.8, 210))   # the hour hand
    a.box(-0.4, 0.4, 8.4, 8.8, 210, 220, t["black"], rot=("Y", 110), pivot=(0, 8.6, 210))   # the minute hand
    return a


def floor_lamp(t):
    """A standard lamp: a weighted round base, a thin pole, a warm lit drum shade."""
    a = Asset("floor_lamp")
    a.cyl(0, 0, 0, 2.5, 11, t["steel_dark"], 14)
    a.cyl(0, 0, 2.5, 120, 1.2, t["steel_dark"], 8)
    a.cyl(0, 0, 112, 136, 13, mat("lampshade", "#e8c890", emit=0.55), 16, r2=10)
    return a


def duffel(t):
    """A pilot's duffel bag on the floor: an olive canvas roll, end caps, two webbing straps, a handle (no markings)."""
    a = Asset("duffel")
    canvas = mat("canvas", "#5a6040", tex_noise("t_canvas", "#5a6040", 0.14, 3.0, weave=True))
    a.cyl(14, 0, -26, 26, 13, canvas, 12, axis="X")
    for x in (-26, 26):
        a.cyl(14, 0, x - 1, x + 1, 12, mat("canvas_dark", "#454a30"), 12, axis="X")
    for x in (-10, 10):
        a.cyl(14, 0, x - 1.5, x + 1.5, 13.4, t["black"], 12, axis="X")
    a.box(-9, 9, -2, 2, 26.5, 29, t["black"], 0.6)
    return a


def archive_desk(t):
    """The hub's ARCHIVE: a long steel desk (2.6 m) with three CRT monitors showing records, a keyboard, document trays
    and a small bookcase of binders at its right end. Its back against the wall (+Y)."""
    a = Asset("archive_desk")
    W, Dp = 130, 37
    for x in (-W + 4, W - 74):
        a.box(x, x + 4, -Dp + 4, Dp - 4, 0, 34, t["steel_dark"], 0.4)
    a.box(-W, W - 70, -Dp, Dp, 34, 37, t["paint_grey"], 0.6)                    # the desk top
    a.box(-W + 4, -40, -Dp + 6, Dp - 2, 12, 34, t["steel"], 0.6)                 # drawers
    for k in range(3):
        a.box(-W + 8, -44, -Dp + 5.4, -Dp + 6, 15 + k * 6.4, 19.5 + k * 6.4, t["paint_grey"], 0.2)
    for k, x in enumerate((-92, -36, 20)):                                        # three monitors
        a.box(x - 22, x + 22, -6, Dp - 4, 37, 70, t["steel_dark"], 2.0)
        a.box(x - 20, x + 20, -7, -5.5, 39, 68, t["black"], 1.0)
        a.quad([(x - 17, -7.3, 42), (x + 17, -7.3, 42), (x + 17, -7.3, 65), (x - 17, -7.3, 65)], t["records"])
    a.box(-80, 0, -Dp + 4, -Dp + 16, 37, 38.6, t["black"], 0.4)                  # a keyboard
    a.box(30, 52, -Dp + 4, -Dp + 22, 37, 41, t["folder"], 0.4)                   # trays of papers
    a.box(W - 68, W, -10, Dp, 0, 110, t["steel_dark"], 0.8)                      # the bookcase
    cols = ["#2f4f7a", "#6b4a32", "#4d5638", "#7a2a1a", "#2f4f7a", "#5a3f70"]
    for r in range(3):
        a.box(W - 66, W - 2, -11, Dp - 2, 4 + r * 35, 6 + r * 35, t["steel"], 0.2)
        for k in range(7):
            x = W - 64 + k * 9
            a.box(x, x + 7.5, -9, Dp - 4, 6 + r * 35, 32 + r * 35, mat("file%d" % (k % 6), cols[k % 6]), 0.4)
    return a


def pilaster(t):
    """A structural wall pilaster (the hub's): a 40 cm steel column proud of the wall, its caps and a riveted plate, an
    amber sconce lamp at 1.9 m. Its back against the wall (+Y); full room height (3.8 m)."""
    a = Asset("pilaster")
    a.box(-20, 20, -2, 18, 0, 380, t["navy"], 1.5)
    a.box(-23, 23, -5, 18, 0, 22, t["steel_dark"], 1.0)
    a.box(-23, 23, -5, 18, 350, 380, t["steel_dark"], 1.0)
    a.box(-14, 14, -2.6, -2, 60, 150, t["steel_dark"], 0.4)
    for z in (66, 144):
        for x in (-10, 10):
            a.cyl(x, -2.8, z, z + 1, 1.2, t["chrome"], 6, axis="Y")
    a.box(-9, 9, -12, -2, 180, 206, t["steel_dark"], 1.0)                        # the sconce
    a.box(-7, 7, -13, -11, 183, 203, t["sconce"], 0.6)
    return a


def vent(t):
    """A floor vent grate (50 x 30 cm): a steel frame and dark slats."""
    a = Asset("vent")
    a.box(-25, 25, -15, 15, 0, 0.8, t["steel_dark"], 0.3)
    for k in range(7):
        y = -12 + k * 4
        a.box(-22, 22, y, y + 2, 0.8, 1.2, t["black"])
    return a


def waste_bin(t):
    """A steel waste bin (30 cm) with crumpled paper in it."""
    a = Asset("waste_bin")
    a.cyl(0, 0, 0, 34, 13, t["steel_dark"], 12, r2=15)
    a.cyl(0, 0, 33, 35, 15.5, t["steel"], 12)
    for (x, y) in ((-4, 3), (5, -3), (0, -6)):
        a.sphere(x, y, 31, 4.5, t["paper"], 6)
    return a


def supply_crates(t):
    """Two olive supply crates stacked, a third beside: stencil bands, steel corners, rope handles."""
    a = Asset("supply_crates")
    ol = mat("crate_olive", "#4d5638", tex_noise("t_crate_olive", "#4d5638", 0.1))
    for (x0, x1, y0, y1, z0, z1) in ((-45, 15, -25, 25, 0, 38), (-40, 10, -22, 22, 38, 72), (20, 50, -20, 22, 0, 30)):
        a.box(x0, x1, y0, y1, z0, z1, ol, 1.2)
        a.box(x0 - 0.4, x1 + 0.4, y0 - 0.4, y0 + 2, z0 + (z1 - z0) * 0.4, z0 + (z1 - z0) * 0.55, mat("crate_band", "#c9a03a"), 0.2)
        for (cx, cy) in ((x0, y0), (x1, y0)):
            a.box(cx - 1.5, cx + 1.5, cy - 1.5, cy + 1.5, z0, z1, t["steel_dark"], 0.3)
    return a


def radio_set(t):
    """A field radio on a short stand: an olive box with dials, a handset on its hook, a whip aerial."""
    a = Asset("radio_set")
    a.box(-22, 22, -12, 12, 0, 50, t["steel_dark"], 1.0)                       # the stand
    a.box(-24, 24, -14, 14, 50, 78, mat("radio_olive", "#4a5236"), 1.4)
    for k in range(3):
        a.cyl(-14 + k * 10, -14.6, 62, 63.5, 3, t["black"], 8, axis="Y")
    a.box(10, 20, -15, -14, 58, 70, t["lamp_g"])
    a.box(-20, -8, -18, -12, 54, 76, t["black"], 1.0)                          # the handset
    a.box(18, 19, 8, 9, 78, 150, t["black"])                                   # the aerial
    return a


ASSETS = {"waste_bin": waste_bin, "supply_crates": supply_crates, "radio_set": radio_set, "archive_desk": archive_desk, "pilaster": pilaster, "vent": vent, "duffel": duffel, "wall_clock": wall_clock, "floor_lamp": floor_lamp, "mess_table": mess_table, "mess_chair": mess_chair, "pool_table": pool_table, "sofa": sofa, "armchair": armchair,
          "coffee_table": coffee_table, "tv_unit": tv_unit, "bench": bench, "plant": plant, "water_cooler": water_cooler,
          "archive": archive, "notice_board": notice_board, "jukebox": jukebox, "vending": vending,
          "mission_board": mission_board, "mission_watch": mission_watch}


# ---------------------------------------------------------------- review pictures
def render(objs, out_dir):
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except Exception:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x, sc.render.resolution_y = 640, 480
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.33, 0.36, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sc.world = w
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(so)
    floor_me = bpy.data.meshes.new("floor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=6.0)
    bm.to_mesh(floor_me)
    floor = bpy.data.objects.new("floor", floor_me)
    floor_me.materials.append(mat("floor_r", "#8a8c92"))
    sc.collection.objects.link(floor)
    cam_d = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for o in objs:
        for p in objs:
            p.hide_render = p is not o
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
        size = max((max(v[k] for v in bb) - min(v[k] for v in bb)) for k in range(3))
        ctr = sum(bb, Vector()) / 8
        for view in ("game", "three_quarter"):
            if view == "game":  # the game's camera: orthographic, 38 degrees down, from the south
                cam_d.type = "ORTHO"
                cam_d.ortho_scale = size * 1.5
                t = math.radians(38)
                cam.location = ctr + Vector((0, -math.cos(t), math.sin(t))) * 20
                cam.rotation_euler = (math.radians(90 - 38), 0, 0)
            else:
                cam_d.type = "PERSP"
                cam_d.lens = 50
                d = size * 2.1
                cam.location = ctr + Vector((d * 0.6, -d * 0.75, d * 0.45))
                direction = ctr - cam.location
                cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(out_dir, "%s_%s.png" % (o.name[6:], view))
            bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    t = P()
    objs = []
    names = ONLY or list(ASSETS)
    for k, n in enumerate(names):
        o = ASSETS[n](t).object()
        o.location = (0, 0, 0)
        objs.append(o)
        print("asset", n, len(o.data.polygons), "faces")
    os.makedirs(os.path.dirname(LIB), exist_ok=True)
    if not ONLY:
        bpy.ops.wm.save_as_mainfile(filepath=LIB, compress=True)
        print("furniture library ->", LIB)
    if RENDER:
        os.makedirs(RENDER, exist_ok=True)
        render(objs, RENDER)
        print("renders ->", RENDER)


main()
