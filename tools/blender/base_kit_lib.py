"""The base kit's modelling helpers (Blender bpy / bmesh): tools/blender/base_kit.py builds every model with these.

FRAME: written in Godot's frame (x right, y up, -z the model's FRONT), metres, the origin on the ground at the
model's footprint centre; B() turns it into Blender's (x, -z, y) and the glTF exporter's +Y-up turns it back.

Every face carries:
  a layer      (tools/blender/base_kit_layers.py: concrete, corr_wall, olive, facade, marks...)
  its UVs      the tiling layers: projected on the face's plane at the layer's tile size (or given axes); the atlases
               (facade, marks, lamps): a cell's corners
  emission     0 (most) or how bright a lit face glows (windows, lamps, beacons): UV2.y
  a shade      the vertex colour: the face's tint (the paint of the 'paint' layer, a container's colour) times a
               baked ambient term: grime at the foot of the walls (darker in the first 1.5 m), undersides dark,
               and an 'inside' factor for interiors seen through a door.
The marks layer (stencils with alpha) goes on its own material, "kit_cut": Godot gives it the alpha-scissor twin of
the shader, so the main surface stays opaque.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base_kit_layers import LAYERS  # noqa: E402


def B(p):
    return Vector((p[0], -p[2], p[1]))


def V(x, y, z):
    return Vector((x, y, z))


def rot_y(deg):
    return Matrix.Rotation(math.radians(deg), 3, "Y")


def cell_uv(layer, k, u0=0.0, u1=1.0, v0=0.0, v1=1.0, grid=None):
    """Corners (a, b, c, d: bottom-left, bottom-right, top-right, top-left of the picture) of cell k of an atlas layer,
    in image space (v down). A quad's points go bottom-left, bottom-right, top-right, top-left too."""
    n = grid or (8 if layer == "lamps" else 4)
    cx, cy = (k % n) / n, (k // n) / n
    e = 0.006
    U = lambda u: cx + (e + u * (1 - 2 * e)) / n
    W = lambda v: cy + (e + v * (1 - 2 * e)) / n
    return [(U(u0), W(v1)), (U(u1), W(v1)), (U(u1), W(v0)), (U(u0), W(v0))]


def lamp_uv(k):
    u, v = ((k % 8) + 0.5) / 8, ((k // 8) + 0.5) / 8
    return [(u, v)] * 4


class Acc:
    """A model being built: faces with a layer, UVs, emission and a shade."""

    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []  # (idx, layer, uvs, emit, tint, ao)
        self.inside = False  # (faces added while True are an interior seen through a door: darker)

    # --- faces ---
    def face(self, pts, layer, uvs=None, emit=0.0, tint=(1, 1, 1), ao=1.0, uvax=None, uoff=(0.0, 0.0)):
        pts = [Vector(p) for p in pts]
        if len(pts) < 3:
            return
        if uvs is None:
            uvs = self.project(pts, layer, uvax, uoff)
        base = len(self.verts)
        self.verts += pts
        if self.inside:
            ao *= 0.4
        self.faces.append((list(range(base, base + len(pts))), layer, uvs, emit, tint, ao))

    @staticmethod
    def normal(pts):
        n = Vector((0, 0, 0))
        for i in range(len(pts)):  # (Newell: robust for any polygon)
            a, b = pts[i], pts[(i + 1) % len(pts)]
            n.x += (a.y - b.y) * (a.z + b.z)
            n.y += (a.z - b.z) * (a.x + b.x)
            n.z += (a.x - b.x) * (a.y + b.y)
        return n.normalized() if n.length > 1e-12 else Vector((0, 1, 0))

    def project(self, pts, layer, uvax=None, uoff=(0.0, 0.0)):
        _, tu, tv, _ = LAYERS[layer]
        if tu == 0.0:
            raise ValueError("atlas layer %s needs explicit UVs (%s)" % (layer, self.name))
        if uvax is None:
            n = self.normal(pts)
            ax = max(range(3), key=lambda i: abs(n[i]))
            sg = 1.0 if n[ax] >= 0 else -1.0
            if ax == 1:
                U, W = V(1, 0, 0), V(0, 0, 1)
            elif ax == 0:
                U, W = V(0, 0, -sg), V(0, -1, 0)
            else:
                U, W = V(sg, 0, 0), V(0, -1, 0)
        else:
            U, W = Vector(uvax[0]), Vector(uvax[1])
        return [(p.dot(U) / tu + uoff[0], p.dot(W) / tv + uoff[1]) for p in pts]

    def quad(self, a, b, c, d, layer, **kw):
        self.face([a, b, c, d], layer, **kw)

    def tris(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    # --- build ---
    def build(self, collection=None):
        me = bpy.data.meshes.new(self.name)
        bm = bmesh.new()
        uv0 = bm.loops.layers.uv.new("UVMap")
        uv1 = bm.loops.layers.uv.new("UV2")
        col = bm.loops.layers.float_color.new("Col")
        bv = [bm.verts.new(B(p)) for p in self.verts]
        mats = []
        for idx, layer, uvs, emit, tint, ao in self.faces:
            try:
                f = bm.faces.new([bv[i] for i in idx])
            except ValueError:
                continue
            m = "kit_cut" if layer == "marks" else "kit"
            if m not in mats:
                mats.append(m)
            f.material_index = mats.index(m)
            nrm = self.normal([self.verts[i] for i in idx])
            under = 0.55 if nrm.y < -0.6 else (0.85 if nrm.y < -0.2 else 1.0)
            for lp, uv, i in zip(f.loops, uvs, idx):
                lp[uv0].uv = (uv[0], 1.0 - uv[1])
                lp[uv1].uv = (float(LAYERS[layer][0]), 1.0 - emit)  # (the glTF exporter flips v: Godot reads emit)
                y = self.verts[i].y
                g = 1.0 if emit > 0 else (0.74 + 0.26 * min(max(y / 1.6, 0.0), 1.0)) if abs(nrm.y) < 0.6 else 1.0
                s = ao * under * g if emit == 0 else 1.0
                lp[col] = (tint[0] * s, tint[1] * s, tint[2] * s, 1.0)
        bm.to_mesh(me)
        bm.free()
        ca = me.color_attributes.get("Col")
        if ca is not None:
            me.color_attributes.active_color = ca
            me.color_attributes.render_color_index = me.color_attributes.find("Col")
        for m in mats:
            me.materials.append(material(m))
        ob = bpy.data.objects.new(self.name, me)
        (collection or bpy.context.scene.collection).objects.link(ob)
        return ob


_MATS = {}


def material(name):
    if name not in _MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        # (Godot replaces it: scripts/base_kit.gd puts shaders/base_kit.gdshader on every surface. The vertex
        # colour shown in Blender's viewport for checking.)
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        if name == "kit_cut":
            m.blend_method = "CLIP" if hasattr(m, "blend_method") else m.blend_method
        _MATS[name] = m
    return _MATS[name]


# --- primitives (Godot frame) -------------------------------------------------------------------------------------

def box(acc, c, s, layer, yaw=0.0, pitch=0.0, roll=0.0, skip=(), top=None, bottom=None, sides=None, tint=(1, 1, 1),
        ao=1.0, emit=0.0, uvs=None):
    """A box centred on c, size s, turned yaw (about y), pitch (x), roll (z) degrees. top / sides: a different
    layer for those faces; uvs: {face: uvs} for atlas faces; skip: faces left out."""
    c = Vector(c)
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    rot = rot_y(yaw) @ Matrix.Rotation(math.radians(pitch), 3, "X") @ Matrix.Rotation(math.radians(roll), 3, "Z")
    P = lambda x, y, z: c + rot @ Vector((x, y, z))
    F = {
        "top": [P(-hx, hy, hz), P(hx, hy, hz), P(hx, hy, -hz), P(-hx, hy, -hz)],
        "bottom": [P(-hx, -hy, -hz), P(hx, -hy, -hz), P(hx, -hy, hz), P(-hx, -hy, hz)],
        "+x": [P(hx, -hy, hz), P(hx, -hy, -hz), P(hx, hy, -hz), P(hx, hy, hz)],
        "-x": [P(-hx, -hy, -hz), P(-hx, -hy, hz), P(-hx, hy, hz), P(-hx, hy, -hz)],
        "+z": [P(-hx, -hy, hz), P(hx, -hy, hz), P(hx, hy, hz), P(-hx, hy, hz)],
        "-z": [P(hx, -hy, -hz), P(-hx, -hy, -hz), P(-hx, hy, -hz), P(hx, hy, -hz)],
    }
    uvs = uvs or {}
    for k, f in F.items():
        if k in skip:
            continue
        ly = layer
        if k == "top" and top:
            ly = top
        elif k == "bottom" and bottom:
            ly = bottom
        elif k not in ("top", "bottom") and sides:
            ly = sides
        fu = uvs.get(k)
        if fu is None and LAYERS[ly][1] == 0.0:
            ly = "paint"  # (an atlas face with no cell given: plain paint in the tint)
        acc.face(f, ly, uvs=fu, tint=tint, ao=ao, emit=emit)


def beam(acc, a, b, w, layer, h=None, tint=(1, 1, 1), skip_ends=False, emit=0.0):
    """A square bar w (x h) from a to b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    ln = d.length
    if ln < 1e-6:
        return
    yaw = math.degrees(math.atan2(d.x, d.z))
    pitch = -math.degrees(math.asin(max(-1.0, min(1.0, d.y / ln))))
    box(acc, (a + b) / 2, (w, h or w, ln), layer, yaw, pitch, tint=tint, skip=("+z", "-z") if skip_ends else (), emit=emit)


def cyl(acc, c, r, h, layer, seg=8, cap=True, r2=None, tint=(1, 1, 1), bottom_cap=None, emit=0.0, u_tiles=None, ao=1.0,
        a0=0.0, a1=None, inside=False, lampk=0):
    """A vertical cylinder (or cone: r2 the top radius) from c (its bottom centre) up h. u_tiles: how many times the
    layer tiles round it (default: by its circumference); a0 / a1: an arc (radians); inside: faces in."""
    c = Vector(c)
    r2 = r if r2 is None else r2
    a1 = math.tau if a1 is None else a1
    _, tu, tv, _ = LAYERS[layer]
    circ = (a1 - a0) * max(r, r2)
    nu = u_tiles if u_tiles is not None else (max(1, round(circ / tu)) if tu else 1)
    P = lambda rr, a, yy: c + Vector((math.cos(a) * rr, yy, math.sin(a) * rr))
    for i in range(seg):
        t0, t1 = a0 + (a1 - a0) * i / seg, a0 + (a1 - a0) * (i + 1) / seg
        q = [P(r, t1, 0), P(r, t0, 0), P(r2, t0, h), P(r2, t1, h)]
        if inside:
            q = [q[1], q[0], q[3], q[2]]
        if tu:
            u0, u1 = nu * (seg - i) / seg, nu * (seg - i - 1) / seg
            uvs = [(u1, 0.0), (u0, 0.0), (u0, -h / tv), (u1, -h / tv)]
            uvs = [(u, 1.0 + v) for u, v in uvs]
            if inside:
                uvs = [uvs[1], uvs[0], uvs[3], uvs[2]]
        else:
            uvs = lamp_uv(lampk) if layer == "lamps" else None
        acc.face(q, layer, uvs=uvs, tint=tint, emit=emit, ao=ao)
    full = a1 - a0 >= math.tau - 1e-6
    capuv = (lambda n: [lamp_uv(lampk)[0]] * n) if not tu else (lambda n: None)
    if cap and full:
        top = [P(r2, -i / seg * math.tau, h) for i in range(seg)]
        acc.face(top, layer, uvs=capuv(seg), tint=tint, emit=emit, ao=ao)
    if bottom_cap and full:
        bot = [P(r, i / seg * math.tau, 0) for i in range(seg)]
        acc.face(bot, layer, uvs=capuv(seg), tint=tint, ao=ao)


def tube(acc, a, b, r, layer, seg=6, tint=(1, 1, 1), caps=False, emit=0.0):
    """A round bar (pipe) from a to b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    ln = d.length
    if ln < 1e-6:
        return
    z = d / ln
    x = z.cross(Vector((0, 1, 0)))
    if x.length < 1e-4:
        x = z.cross(Vector((1, 0, 0)))
    x.normalize()
    y = x.cross(z)
    _, tu, tv, _ = LAYERS[layer]
    for i in range(seg):
        t0, t1 = i / seg * math.tau, (i + 1) / seg * math.tau
        o0 = x * math.cos(t0) * r + y * math.sin(t0) * r
        o1 = x * math.cos(t1) * r + y * math.sin(t1) * r
        q = [a + o0, a + o1, b + o1, b + o0]
        if tu:
            uvs = [(i / seg, 0), ((i + 1) / seg, 0), ((i + 1) / seg, ln / tv), (i / seg, ln / tv)]
        else:
            uvs = lamp_uv(0)
        acc.face(q, layer, uvs=uvs, tint=tint, emit=emit)
    if caps:
        ring = lambda e, k: [e + x * math.cos(i / seg * math.tau) * r * k + y * math.sin(i / seg * math.tau) * r for i in range(seg)]
        for e, sgn in ((b, 1), (a, -1)):
            pts = ring(e, 1)
            if (Acc.normal(pts).dot(z) > 0) != (sgn > 0):
                pts.reverse()
            acc.face(pts, layer, uvs=None if tu else [lamp_uv(0)[0]] * seg, tint=tint, emit=emit)


def rect(acc, o, u, v, w, h, layer, cell=None, emit=0.0, tint=(1, 1, 1), off=0.0, sub=(0, 1, 0, 1), ao=1.0, uvs=None):
    """A flat rectangle: corner o, along unit u for w and unit v for h, pushed off its plane by off along u x v
    (its front). cell: an atlas cell (facade / marks / lamps) mapped onto it."""
    o, u, v = Vector(o), Vector(u), Vector(v)
    n = u.cross(v).normalized()
    o = o + n * off
    pts = [o, o + u * w, o + u * w + v * h, o + v * h]
    if cell is not None:
        uvs = lamp_uv(cell) if layer == "lamps" else cell_uv(layer, cell, *sub)
    acc.face(pts, layer, uvs=uvs, emit=emit, tint=tint, ao=ao)


def wall_x(acc, x0, x1, y0, y1, z, front, layer, **kw):
    """A wall in the x-y plane at z, its front facing -z (front=-1) or +z (front=+1)."""
    if front < 0:
        acc.face([V(x1, y0, z), V(x0, y0, z), V(x0, y1, z), V(x1, y1, z)], layer, **kw)
    else:
        acc.face([V(x0, y0, z), V(x1, y0, z), V(x1, y1, z), V(x0, y1, z)], layer, **kw)


def wall_z(acc, z0, z1, y0, y1, x, front, layer, **kw):
    """A wall in the z-y plane at x, its front facing +x (front=+1) or -x."""
    if front > 0:
        acc.face([V(x, y0, z1), V(x, y0, z0), V(x, y1, z0), V(x, y1, z1)], layer, **kw)
    else:
        acc.face([V(x, y0, z0), V(x, y0, z1), V(x, y1, z1), V(x, y1, z0)], layer, **kw)


def tower_legs(acc, c, half0, half1, h, w, layer, rungs, tint=(1, 1, 1), xbrace=True):
    """A four-legged lattice tower: legs from the corners of a square (half size half0 at the ground, half1 at the
    top) up h; horizontal rungs and X bracing on each face every h/rungs."""
    c = Vector(c)
    cs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    P = lambda k, y: c + V(cs[k % 4][0] * (half0 + (half1 - half0) * y / h), y, cs[k % 4][1] * (half0 + (half1 - half0) * y / h))
    for k in range(4):
        beam(acc, P(k, 0), P(k, h), w, layer, tint=tint)
    for j in range(rungs):
        y0, y1 = h * j / rungs, h * (j + 1) / rungs
        for k in range(4):
            beam(acc, P(k, y1), P(k + 1, y1), w * 0.6, layer, tint=tint, skip_ends=True)
            if xbrace:
                beam(acc, P(k, y0), P(k + 1, y1), w * 0.4, layer, tint=tint, skip_ends=True)


def export(objects, glb):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_attributes=False, export_apply=True,
                              export_materials="EXPORT", export_yup=True)
