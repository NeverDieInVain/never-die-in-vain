"""THE HALL OF HEROES' PROPS, AUTHORED (the Developer 2026-11-30: "it needs a proper hall of heroes"; and of the base's
Meshy props: "blurry and mushy and not even 90 degreed"). Every piece here is boxes and flat cards, built square, its
textures (tools/iso/heroes_tex.py) laid at PPM pixels a metre whatever the piece's size, hard pixels.

  blender -b --python tools/blender/heroes_hall.py   -> assets/iso/props/hh_<piece>.glb

The rule that keeps them from clipping (docs/lobby_audit/AUDIT.md): boxes are STACKED or ABUTTED, never nested: no two
faces of a piece lie in one plane facing the same way over the same ground, and nothing sits a hair proud of a face.

Blender x east, y north, z up; a piece's front is -y (the game's +z, into the room); its origin the middle of its
footprint on the floor, but for the wall pieces (banner, pillar): the wall's face, the piece standing out to -y.
  hh_dais      the two granite steps under the wall of names, 7.4 m, a brass nosing to each
  hh_altar     the offering table: walnut, a red cloth over its middle, candles, incense, two vases of lilies
  hh_brazier   the flame: a granite pedestal, a brass band, a bronze bowl, the fire
  hh_bench     a walnut bench at the chibis' size (1.5 m, its seat 0.32 m up)
  hh_case_a/b/c  a display case: walnut cabinet, granite deck, glass in a brass frame; a folded flag / medals on velvet /
               a blade's fragment
  hh_banner_red / hh_banner_navy  a hanging banner on a steel bar, the unit crest
  hh_lantern   a floor lantern: lit paper in a walnut frame
  hh_rope      two brass posts and the red rope between them, 1.6 m
  hh_wreath    a wreath of chrysanthemums on a walnut stand
  hh_pillar    a granite pilaster, brass foot and head, the wall's height
"""
import os, sys
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "assets", "iso", "tex")
PROPS = os.path.join(ROOT, "assets", "iso", "props")
PPM = 112.0  # texture pixels a metre (the kit's walls 105, its floor 126)

# material: (texture, alpha cut-out, emission strength)
MATS = {"granite": ("hh_granite", False, 0.0), "stone": ("hh_stone", False, 0.0), "wood": ("hh_wood", False, 0.0),
        "brass": ("hh_brass", False, 0.0), "bronze": ("hh_bronze", False, 0.0), "steel": ("hh_steel", False, 0.0),
        "red": ("hh_red", False, 0.0), "wax": ("hh_wax", False, 0.0), "velvet": ("hh_velvet", False, 0.0),
        "flame": ("hh_flame", True, 1.6), "fire": ("hh_fire", True, 1.4), "glass": ("hh_glass", True, 0.0),
        "paper": ("hh_paper", False, 1.6), "banner_red": ("hh_banner_red", True, 0.0),
        "banner_navy": ("hh_banner_navy", True, 0.0), "wreath": ("hh_wreath", True, 0.0),
        "flowers": ("hh_flowers", True, 0.0), "relic_flag": ("hh_relic_flag", False, 0.0),
        "relic_medals": ("hh_relic_medals", False, 0.0), "plaque": ("hh_plaque", False, 0.0)}
_mat = {}
_size = {}


def mat(name):
    if name in _mat:
        return _mat[name]
    file, alpha, emit = MATS[name]
    img = bpy.data.images.load(os.path.join(TEX, file + ".png"))
    _size[name] = (img.size[0], img.size[1])
    m = bpy.data.materials.new("hh_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    t.interpolation = "Closest"
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    if alpha:
        nt.links.new(t.outputs["Alpha"], bsdf.inputs["Alpha"])
        m.blend_method = "CLIP"
        m.alpha_threshold = 0.5
        m.use_backface_culling = False
    if emit > 0.0:
        nt.links.new(t.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    _mat[name] = m
    return m


class Piece:
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.uv, self.fm, self.mats = [], [], [], [], []

    def _mi(self, name):
        m = mat(name)
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def quad(self, pts, m, fit=True, uvs=None, axes=None):
        """pts: bottom-left, bottom-right, top-right, top-left as seen from outside. fit: the whole texture on it;
        else tiled at PPM by `axes` (the two world axes that are its u and v)."""
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append((i, i + 1, i + 2, i + 3))
        self.fm.append(self._mi(m))
        if uvs is None:
            if fit:
                uvs = [(0, 0), (1, 0), (1, 1), (0, 1)]
            else:
                w, h = _size[m]
                a, b = axes
                uvs = [(p[a] * PPM / w, p[b] * PPM / h) for p in pts]
        self.uv.append(uvs)

    def box(self, x0, x1, y0, y1, z0, z1, m, faces=None, skip=("bottom",)):
        """A box; `m` its material, tiled at PPM; faces: {"front" / "back" / "east" / "west" / "top": material, or
        (material, "fit")} for a face of its own."""
        F = {"front": ([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], (0, 2)),
             "back": ([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], (0, 2)),
             "east": ([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], (1, 2)),
             "west": ([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], (1, 2)),
             "top": ([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], (0, 1)),
             "bottom": ([(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)], (0, 1))}
        faces = faces or {}
        for k, (pts, axes) in F.items():
            if k in skip:
                continue
            fm = faces.get(k, m)
            if isinstance(fm, tuple):
                self.quad(pts, fm[0], fit=True)
            else:
                mat(fm)
                self.quad(pts, fm, fit=False, axes=axes)

    def card(self, cx, cy, z0, w, h, m, cross=True):
        """An upright cut-out card w x h, its foot's middle at (cx, cy, z0), facing -y; cross: a second at a right
        angle through it (a flame, flowers: read from either wall's side)."""
        mat(m)
        self.quad([(cx - w / 2, cy, z0), (cx + w / 2, cy, z0), (cx + w / 2, cy, z0 + h), (cx - w / 2, cy, z0 + h)], m)
        if cross:
            self.quad([(cx, cy + w / 2, z0), (cx, cy - w / 2, z0), (cx, cy - w / 2, z0 + h), (cx, cy + w / 2, z0 + h)], m)

    def export(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], self.f)
        for m in self.mats:
            me.materials.append(m)
        uvl = me.uv_layers.new(name="UVMap")
        for pi, poly in enumerate(me.polygons):
            poly.material_index = self.fm[pi]
            for k, li in enumerate(poly.loop_indices):
                uvl.data[li].uv = self.uv[pi][k]
        me.update()
        o = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(o)
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        path = os.path.join(PROPS, self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True,
                                  export_lights=False, export_cameras=False)
        bpy.data.objects.remove(o)
        print("exported", os.path.relpath(path, ROOT), len(self.f), "quads")


def dais():
    p = Piece("hh_dais")
    W, D = 3.7, 0.65
    # the lower step: its tread, and a front strip of stone under a brass nosing (abutted, not laid over)
    p.box(-W, W, -D + 0.03, D, 0.0, 0.12, "granite", skip=("bottom", "front"))
    p.box(-W, W, -D, -D + 0.03, 0.0, 0.085, "granite", skip=("bottom", "back", "top"))
    p.box(-W, W, -D, -D + 0.03, 0.085, 0.12, "brass", skip=("bottom", "back"))
    # the upper step, set back 0.4 m and in 0.2 m at each end
    U = W - 0.15
    p.box(-U, U, -D + 0.43, D, 0.12, 0.24, "granite", skip=("bottom", "front"))
    p.box(-U, U, -D + 0.40, -D + 0.43, 0.12, 0.205, "granite", skip=("bottom", "back", "top"))
    p.box(-U, U, -D + 0.40, -D + 0.43, 0.205, 0.24, "brass", skip=("bottom", "back"))
    p.export()


def candle(p, x, y, z, h=0.2):
    p.box(x - 0.05, x + 0.05, y - 0.05, y + 0.05, z, z + 0.015, "brass")
    p.box(x - 0.022, x + 0.022, y - 0.022, y + 0.022, z + 0.015, z + 0.015 + h, "wax")
    p.card(x, y, z + 0.015 + h, 0.06, 0.1, "flame")


def altar():
    p = Piece("hh_altar")
    # (low: with the dais under it nothing on it may stand over 1.12 m, the names' foot, in the wall's straight-on VIEW)
    W, D, H = 1.2, 0.3, 0.4
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, y0 = sx * W - (0.08 if sx > 0 else 0.0), sy * D - (0.08 if sy > 0 else 0.0)
            p.box(x0, x0 + 0.08, y0, y0 + 0.08, 0.0, H, "wood", skip=("bottom", "top"))
    # the aprons between the legs, set in from the legs' outer faces
    for sy in (-1, 1):
        y0 = sy * (D - 0.05) - 0.01
        p.box(-W + 0.08, W - 0.08, y0, y0 + 0.02, H - 0.1, H, "wood", skip=("bottom", "top", "east", "west"))
    for sx in (-1, 1):
        x0 = sx * (W - 0.05) - 0.01
        p.box(x0, x0 + 0.02, -D + 0.08, D - 0.08, H - 0.1, H, "wood", skip=("bottom", "top", "front", "back"))
    # the top: walnut either side, the red cloth over the middle (its own slab) and hanging down the front
    T = H + 0.06
    C = 0.36
    p.box(-W, -C, -D, D, H, T, "wood", skip=("east",))
    p.box(C, W, -D, D, H, T, "wood", skip=("west",))
    p.box(-C, C, -D, D, H, T, "red", skip=("east", "west"))
    p.box(-C, C, -D, -D + 0.012, H - 0.15, H, "red", skip=("top", "bottom"))
    p.box(-C, C, -D, -D + 0.012, H - 0.17, H - 0.15, "brass", skip=("top",))
    p.box(-C, C, D - 0.012, D, H - 0.15, H, "red", skip=("top", "bottom"))
    p.box(-C, C, D - 0.012, D, H - 0.17, H - 0.15, "brass", skip=("top",))
    # the incense burner on the cloth, three sticks
    p.box(-0.1, 0.1, -0.1, 0.1, T, T + 0.03, "bronze")
    p.box(-0.08, 0.08, -0.08, 0.08, T + 0.03, T + 0.1, "bronze")
    for sx in (-0.03, 0.0, 0.03):
        p.box(sx - 0.004, sx + 0.004, -0.004, 0.004, T + 0.1, T + 0.24, "red")
    for x in (-0.92, -0.58, 0.58, 0.92):
        candle(p, x, 0.02, T, 0.2 if abs(x) > 0.7 else 0.14)
    for sx in (-1, 1):  # the vases of lilies at the ends, behind the candles' line
        x = sx * 1.08
        p.box(x - 0.05, x + 0.05, 0.08, 0.18, T, T + 0.14, "bronze")
        p.card(x, 0.13, T + 0.14, 0.24, 0.29, "flowers")
    p.export()


def brazier():
    p = Piece("hh_brazier")
    p.box(-0.34, 0.34, -0.34, 0.34, 0.0, 0.1, "granite")
    p.box(-0.27, 0.27, -0.27, 0.27, 0.1, 0.62, "granite", skip=("bottom", "top"))
    p.box(-0.3, 0.3, -0.3, 0.3, 0.62, 0.69, "brass")
    p.box(-0.27, 0.27, -0.27, 0.27, 0.69, 0.76, "granite", skip=("bottom", "top"))
    p.box(-0.2, 0.2, -0.2, 0.2, 0.76, 0.82, "bronze", skip=("bottom", "top"))
    # the bowl: a bronze rim (four bars) round a dark bed, the fire standing in it
    B, R = 0.36, 0.05
    p.box(-B, B, -B, -B + R, 0.82, 0.98, "bronze", skip=())
    p.box(-B, B, B - R, B, 0.82, 0.98, "bronze", skip=())
    p.box(-B, -B + R, -B + R, B - R, 0.82, 0.98, "bronze", skip=("front", "back"))
    p.box(B - R, B, -B + R, B - R, 0.82, 0.98, "bronze", skip=("front", "back"))
    p.box(-B + R, B - R, -B + R, B - R, 0.82, 0.93, "granite", skip=("front", "back", "east", "west"))
    p.card(0.0, 0.0, 0.93, 0.46, 0.66, "fire")
    p.export()


def bench():
    p = Piece("hh_bench")
    p.box(-0.75, 0.75, -0.19, 0.19, 0.27, 0.32, "wood", skip=())
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, y0 = sx * 0.66 - 0.03, sy * 0.13 - 0.03
            p.box(x0, x0 + 0.06, y0, y0 + 0.06, 0.0, 0.27, "wood", skip=("bottom", "top"))
    for sy in (-1, 1):  # the aprons between the legs, and the low stretcher
        y0 = sy * 0.13 - 0.012
        p.box(-0.63, 0.63, y0, y0 + 0.024, 0.2, 0.27, "wood", skip=("top", "east", "west"))
    for sx in (-1, 1):
        x0 = sx * 0.66 - 0.012
        p.box(x0, x0 + 0.024, -0.1, 0.1, 0.2, 0.27, "wood", skip=("top", "front", "back"))
    p.box(-0.63, 0.63, -0.015, 0.015, 0.07, 0.11, "wood", skip=("east", "west"))
    p.export()


def case(tag):
    p = Piece("hh_case_" + tag)
    W, D = 0.6, 0.3
    p.box(-W, W, -D, D, 0.0, 0.08, "granite")
    p.box(-W + 0.04, W - 0.04, -D + 0.04, D - 0.04, 0.08, 0.72, "granite", skip=("bottom", "top"))
    p.box(-W + 0.02, W - 0.02, -D + 0.02, D - 0.02, 0.72, 0.78, "brass", skip=())
    # the brass plate stood on the foot, leaning on nothing: 4 cm out from the cabinet's face
    p.box(-0.2, 0.2, -D + 0.005, -D + 0.02, 0.08, 0.18, "brass", faces={"front": ("plaque", "fit")})
    p.box(-W, W, -D, D, 0.78, 0.84, "granite", skip=())
    z0, z1 = 0.84, 1.3
    gx, gy = W - 0.06, D - 0.06
    # the frame: four brass posts and a brass lid; the glass between the posts
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, y0 = sx * gx - (0.0 if sx < 0 else 0.02), sy * gy - (0.0 if sy < 0 else 0.02)
            p.box(x0, x0 + 0.02, y0, y0 + 0.02, z0, z1, "brass", skip=("bottom", "top"))
    g = "glass"
    mat(g)
    p.box(-gx, gx, -gy, -gy + 0.02, z1, z1 + 0.02, "brass", skip=())
    p.box(-gx, gx, gy - 0.02, gy, z1, z1 + 0.02, "brass", skip=())
    p.box(-gx, -gx + 0.02, -gy + 0.02, gy - 0.02, z1, z1 + 0.02, "brass", skip=("front", "back"))
    p.box(gx - 0.02, gx, -gy + 0.02, gy - 0.02, z1, z1 + 0.02, "brass", skip=("front", "back"))
    p.quad([(-gx + 0.02, -gy + 0.02, z1 + 0.01), (gx - 0.02, -gy + 0.02, z1 + 0.01), (gx - 0.02, gy - 0.02, z1 + 0.01), (-gx + 0.02, gy - 0.02, z1 + 0.01)], g, fit=False, axes=(0, 1))
    p.quad([(-gx + 0.02, -gy, z0), (gx - 0.02, -gy, z0), (gx - 0.02, -gy, z1), (-gx + 0.02, -gy, z1)], g, fit=False, axes=(0, 2))
    p.quad([(gx, -gy + 0.02, z0), (gx, gy - 0.02, z0), (gx, gy - 0.02, z1), (gx, -gy + 0.02, z1)], g, fit=False, axes=(1, 2))
    p.quad([(-gx, gy - 0.02, z0), (-gx, -gy + 0.02, z0), (-gx, -gy + 0.02, z1), (-gx, gy - 0.02, z1)], g, fit=False, axes=(1, 2))
    # the relic, on a velvet cushion
    p.box(-0.34, 0.34, -0.17, 0.17, z0, z0 + 0.05, "velvet")
    c = z0 + 0.05
    if tag == "a":  # a folded flag
        p.box(-0.22, 0.22, -0.13, 0.13, c, c + 0.08, "wax", faces={"top": ("relic_flag", "fit")})
    elif tag == "b":  # the medals, on a tilted board
        p.box(-0.26, 0.26, -0.12, 0.12, c, c + 0.02, "wood", faces={"top": ("relic_medals", "fit")})
    else:  # a blade's fragment: the broken length, its tang, the guard
        p.box(-0.3, 0.12, -0.035, 0.035, c, c + 0.016, "steel")
        p.box(0.12, 0.15, -0.07, 0.07, c, c + 0.03, "brass")
        p.box(0.15, 0.31, -0.022, 0.022, c, c + 0.024, "wood")
    p.export()


def banner(tag):
    p = Piece("hh_banner_" + tag)
    p.box(-0.46, 0.46, -0.09, -0.05, 2.5, 2.54, "steel", skip=())
    for sx in (-1, 1):
        x0 = sx * 0.46 - (0.05 if sx < 0 else 0.0)
        p.box(x0, x0 + 0.05, -0.1, -0.04, 2.49, 2.55, "brass", skip=())
        # the bracket back to the wall
        xb = sx * 0.3 - 0.015
        p.box(xb, xb + 0.03, -0.05, 0.0, 2.505, 2.535, "steel", skip=("front", "back"))
    m = "banner_" + tag
    mat(m)
    p.quad([(-0.4, -0.07, 0.6), (0.4, -0.07, 0.6), (0.4, -0.07, 2.5), (-0.4, -0.07, 2.5)], m)
    p.export()


def lantern():
    p = Piece("hh_lantern")
    p.box(-0.16, 0.16, -0.16, 0.16, 0.0, 0.06, "wood")
    p.box(-0.13, 0.13, -0.13, 0.13, 0.06, 0.8, "wood", skip=("bottom", "top"),
          faces={k: ("paper", "fit") for k in ("front", "back", "east", "west")})
    p.box(-0.16, 0.16, -0.16, 0.16, 0.8, 0.86, "wood", skip=())
    p.export()


def rope():
    p = Piece("hh_rope")
    for sx in (-1, 1):
        x = sx * 0.72
        p.box(x - 0.1, x + 0.1, -0.1, 0.1, 0.0, 0.03, "brass")
        p.box(x - 0.02, x + 0.02, -0.02, 0.02, 0.03, 0.86, "brass", skip=("bottom", "top"))
        p.box(x - 0.035, x + 0.035, -0.035, 0.035, 0.86, 0.9, "brass", skip=())
    p.box(-0.7, 0.7, -0.015, 0.015, 0.76, 0.79, "red", skip=("east", "west"))
    p.export()


def wreath():
    p = Piece("hh_wreath")
    for sx in (-1, 1):
        x0 = sx * 0.3 - 0.015
        p.box(x0, x0 + 0.03, 0.0, 0.03, 0.0, 1.5, "wood")
        p.box(x0 - 0.04, x0 + 0.07, -0.12, 0.15, 0.0, 0.03, "wood", skip=("bottom",))
    for z in (0.45, 1.42):
        p.box(-0.285, 0.285, 0.005, 0.025, z, z + 0.04, "wood", skip=("east", "west"))
    p.card(0.0, -0.03, 0.72, 0.76, 0.76, "wreath", cross=False)
    p.export()


def pillar():
    p = Piece("hh_pillar")
    p.box(-0.24, 0.24, -0.24, 0.0, 0.0, 0.12, "brass", skip=("bottom", "back"))
    p.box(-0.2, 0.2, -0.2, 0.0, 0.12, 2.58, "granite", skip=("bottom", "top", "back"))
    p.box(-0.24, 0.24, -0.24, 0.0, 2.58, 2.68, "brass", skip=("back",))
    p.box(-0.2, 0.2, -0.2, 0.0, 2.68, 2.8, "granite", skip=("bottom", "back"))
    p.export()


bpy.ops.wm.read_factory_settings(use_empty=True)
dais()
altar()
brazier()
bench()
for t in ("a", "b", "c"):
    case(t)
banner("red")
banner("navy")
lantern()
rope()
wreath()
pillar()
print("HALL PROPS DONE")
