"""AUTHORED PROPS: the builder (the Developer 2026-11-30, of the base's Meshy props: "blurry and mushy and not even 90
degreed"; docs/lobby_audit/AUDIT.md). A prop is boxes, flat cards and plain prisms, built square, its textures laid at
PPM pixels a metre whatever its size (the kit's walls are 105, its floor 126; the Meshy props were 11-100), hard pixels.

The rule that keeps a prop from clipping: boxes are STACKED or ABUTTED, never nested: no two faces lie in one plane
facing the same way over the same ground, and nothing sits a hair proud of a face.

Blender x east, y north, z up; a prop's front is -y (the game's +z, into the room); its origin the middle of its
footprint on the floor, or for a wall piece the wall's face, the piece standing out to -y.

  import authored_lib as A
  A.reg("steel", "ap_steel")                 # a material: its texture in assets/iso/tex, [alpha cut-out, emission]
  p = A.Piece("ap_thing"); p.box(...); p.export()
"""
import math, os
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "assets", "iso", "tex")
PROPS = os.path.join(ROOT, "assets", "iso", "props")
PPM = 112.0

MATS = {}  # name -> (texture file, alpha cut-out, emission strength)
_mat = {}
_size = {}


def reg(name, file=None, alpha=False, emit=0.0):
    MATS[name] = (file or name, alpha, emit)


def mat(name):
    if name in _mat:
        return _mat[name]
    file, alpha, emit = MATS[name]
    img = bpy.data.images.load(os.path.join(TEX, file + ".png"))
    _size[name] = (img.size[0], img.size[1])
    m = bpy.data.materials.new("ap_" + name)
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


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mat.clear()
    _size.clear()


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
        mat(m)
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(i, i + len(pts))))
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
        """A box; `m` its material, tiled at PPM; faces: {"front" / "back" / "east" / "west" / "top" / "bottom":
        material, or (material, "fit")} for a face of its own; skip: faces left out (hidden ones)."""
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
                self.quad(pts, fm, fit=False, axes=axes)

    def cbox(self, cx, cy, w, d, z0, z1, m, **kw):
        """A box by its footprint's middle and size."""
        self.box(cx - w / 2, cx + w / 2, cy - d / 2, cy + d / 2, z0, z1, m, **kw)

    def card(self, cx, cy, z0, w, h, m, cross=True):
        """An upright cut-out card w x h, its foot's middle at (cx, cy, z0), facing -y; cross: a second at a right
        angle through it (a flame, flowers: read from either wall's side)."""
        self.quad([(cx - w / 2, cy, z0), (cx + w / 2, cy, z0), (cx + w / 2, cy, z0 + h), (cx - w / 2, cy, z0 + h)], m)
        if cross:
            self.quad([(cx, cy + w / 2, z0), (cx, cy - w / 2, z0), (cx, cy - w / 2, z0 + h), (cx, cy + w / 2, z0 + h)], m)

    def prism(self, a, b, r, m, seg=8, caps=True):
        """A plain prism (a pipe, a drum, a leg) of `seg` flat sides and radius r from point a to point b, along one of
        the axes; its sides tiled at PPM round and along it."""
        mat(m)
        ax = max(range(3), key=lambda i: abs(b[i] - a[i]))
        if b[ax] < a[ax]:
            a, b = b, a
        u, v = [i for i in range(3) if i != ax]
        w, h = _size[m]
        ring = []
        for k in range(seg):
            t = math.tau * (k + 0.5) / seg
            ring.append((math.cos(t) * r, math.sin(t) * r))
        if ax == 1:  # (keep the winding outward whichever axis it runs along)
            ring = ring[::-1]

        def P(end, k):
            q = [0.0, 0.0, 0.0]
            q[ax] = end[ax]
            q[u] = a[u] + ring[k % seg][0]
            q[v] = a[v] + ring[k % seg][1]
            return tuple(q)
        side = 2.0 * r * math.sin(math.pi / seg)
        L = b[ax] - a[ax]
        for k in range(seg):
            u0, u1 = k * side * PPM / w, (k + 1) * side * PPM / w
            self.quad([P(a, k), P(a, k + 1), P(b, k + 1), P(b, k)], m,
                      uvs=[(u0, a[ax] * PPM / h), (u1, a[ax] * PPM / h), (u1, (a[ax] + L) * PPM / h), (u0, (a[ax] + L) * PPM / h)])
        if caps:
            for end, order in ((b, range(seg)), (a, range(seg - 1, -1, -1))):
                pts = [P(end, k) for k in order]
                self.quad(pts, m, uvs=[(q[u] * PPM / w, q[v] * PPM / h) for q in pts])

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
        print("exported", os.path.relpath(path, ROOT), len(self.f), "faces")
