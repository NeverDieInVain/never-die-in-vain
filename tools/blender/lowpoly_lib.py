"""Small bpy / bmesh helpers for the low-poly crowd and army-vehicle models (tools/blender/civilian_v2.py,
tools/blender/army_vehicles.py): faces collected in Godot's frame with their UVs, a second UV set and a vertex
colour, then built into one Blender mesh each and exported to a .glb.

FRAME: written in Godot's frame (x right, y up, -z the model's FRONT), metres, origin on the ground under the model;
B() turns it into Blender's (x, -z, y) and the glTF exporter's +Y-up turns it straight back. A face's points go
counter-clockwise seen from OUTSIDE (Blender's outward normal; the exporter and Godot's importer keep it the front).

UVs: uv = (u, v) in IMAGE space (u right, v DOWN from the top row), as Godot samples them: the exporter flips Blender's
v, so build() stores (u, 1 - v). uv2: a second set (the game's own per-vertex data: part ids, pivots), stored the
same way so Godot's UV2 reads exactly what was given.
Colours: linear floats, exported as they are (FLOAT_COLOR attributes); srgb() converts a design colour.
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector


def B(p):
    return Vector((p[0], -p[2], p[1]))


def V(x, y, z):
    return Vector((x, y, z))


def srgb(c):
    """A design colour (sRGB, 0..1) as the linear value the shaders work in."""
    f = lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return tuple(f(x) for x in c[:3])


def newell(pts):
    n = Vector((0, 0, 0))
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    return n.normalized() if n.length > 1e-12 else Vector((0, 1, 0))


class Model:
    """Faces being collected for one mesh."""

    def __init__(self, name):
        self.name = name
        self.faces = []  # (pts, uvs, uv2s, cols, smooth)

    def face(self, pts, uvs=None, uv2=(0.0, 0.0), col=(1, 1, 1), smooth=False):
        pts = [Vector(p) for p in pts]
        if len(pts) < 3:
            return
        n = len(pts)
        uvs = uvs if uvs is not None else [(0.0, 0.0)] * n
        uv2s = uv2 if isinstance(uv2, list) else [uv2] * n
        cols = col if isinstance(col, list) else [col] * n
        self.faces.append((pts, uvs, uv2s, cols, smooth))

    def tris(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def extend(self, other, xf=None):
        for pts, uvs, uv2s, cols, sm in other.faces:
            if xf is not None:
                pts = [xf @ p for p in pts]
            self.faces.append((pts, uvs, uv2s, cols, sm))

    def build(self, collection=None, sharp_deg=None, merge=1e-5):
        me = bpy.data.meshes.new(self.name)
        bm = bmesh.new()
        uv0 = bm.loops.layers.uv.new("UVMap")
        uv1 = bm.loops.layers.uv.new("UV2")
        col = bm.loops.layers.float_color.new("Col")
        for pts, uvs, uv2s, cols, sm in self.faces:
            vs = [bm.verts.new(B(p)) for p in pts]
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            f.smooth = sm
            for lp, uv, u2, c in zip(f.loops, uvs, uv2s, cols):
                lp[uv0].uv = (uv[0], 1.0 - uv[1])
                lp[uv1].uv = (u2[0], 1.0 - u2[1])
                lp[col] = (c[0], c[1], c[2], c[3] if len(c) > 3 else 1.0)
        if merge:
            # Weld coincident points (smooth faces share normals across their seams; flat faces stay split by the
            # exporter wherever their normals differ).
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
        bm.to_mesh(me)
        bm.free()
        ca = me.color_attributes.get("Col")
        if ca is not None:
            me.color_attributes.active_color = ca
            me.color_attributes.render_color_index = me.color_attributes.find("Col")
        if sharp_deg is not None:
            me.set_sharp_from_angle(angle=math.radians(sharp_deg))
        ob = bpy.data.objects.new(self.name, me)
        (collection or bpy.context.scene.collection).objects.link(ob)
        return ob


# --- primitives (Godot frame) -------------------------------------------------------------------------------------

def ring(cy, hw, hd, n, phase=0.0, cx=0.0, cz=0.0, front_bulge=1.0):
    """n points round an ellipse (half-width hw on x, half-depth hd on z) at height cy, starting at the FRONT (-z)
    and turning towards +x. phase: a fraction of a step to turn the first point by. front_bulge scales the front
    half's depth (a face, a chest)."""
    out = []
    for k in range(n):
        a = (k + phase) / n * math.tau
        z = -math.cos(a) * hd
        if z < 0:
            z *= front_bulge
        out.append(V(cx + math.sin(a) * hw, cy, cz + z))
    return out


def loft(m, rings, us, vs, uv_cell, uv2, col=(1, 1, 1), smooth=True, cap_top=None, cap_bottom=None, fus=None):
    """Faces between successive rings (each a list of n points, same n, going round from the front). us: the u of
    each point round (n + 1 values: the seam's twice); vs: each ring's v. uv_cell (u0, v0, u1, v1) maps (u, v) in
    0..1 into the atlas. cap_top / cap_bottom: None, "flat" (a fan) or a Vector apex (a cone point), with their own
    uv point (cap uv) for the whole cap: ("flat", (u, v)). fus: each face's own (u0, u1) instead of us (a seam
    anywhere)."""
    u0, v0, u1, v1 = uv_cell
    U = lambda u, v: (u0 + (u1 - u0) * u, v1 - (v1 - v0) * v)  # (v up the model: up the picture)
    n = len(rings[0])
    for j in range(len(rings) - 1):
        a, b = rings[j], rings[j + 1]
        for k in range(n):
            k1 = (k + 1) % n
            # Counter-clockwise from outside: the ring goes round clockwise seen from above (front -z to +x).
            pts = [a[k], b[k], b[k1], a[k1]]
            ua, ub = fus[k] if fus else (us[k], us[k + 1])
            uvs = [U(ua, vs[j]), U(ua, vs[j + 1]), U(ub, vs[j + 1]), U(ub, vs[j])]
            m.face(pts, uvs, uv2, col, smooth)
    for cap, rg, top in ((cap_top, rings[-1], True), (cap_bottom, rings[0], False)):
        if cap is None:
            continue
        kind, cuv = cap
        if isinstance(kind, Vector):
            for k in range(n):
                k1 = (k + 1) % n
                pts = [rg[k], kind, rg[k1]] if top else [rg[k1], kind, rg[k]]
                m.face(pts, [cuv] * 3, uv2, col, False)
        else:
            pts = list(reversed(rg)) if top else list(rg)  # (the ring runs clockwise seen from above)
            m.face(pts, [cuv] * n, uv2, col, False)


def box(m, c, s, uv=(0.0, 0.0), uv2=(0.0, 0.0), col=(1, 1, 1), skip=(), xf=None, uvs=None):
    """A box centred on c, size s; faces "top", "bottom", "+x", "-x", "+z", "-z" (skip: left out). uvs: {face:
    [4 uvs]} for faces mapped into the atlas; the rest get the single uv point. xf: a Matrix (4x4) applied."""
    c = Vector(c)
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    P = lambda x, y, z: c + Vector((x, y, z))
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
        if xf is not None:
            f = [xf @ p for p in f]
        m.face(f, uvs.get(k, [uv] * 4), uv2, col)


def hexa(m, c, uv=(0.0, 0.0), uv2=(0.0, 0.0), col=(1, 1, 1), skip=(), uvs=None, cols=None):
    """A hexahedron from 8 corners in cube order (bit 0: +x, bit 1: +y, bit 2: +z): sloped / tapered boxes.
    cols: {face: colour} overrides."""
    c = [Vector(p) for p in c]
    F = {
        "-x": [c[0], c[4], c[6], c[2]],
        "+x": [c[1], c[3], c[7], c[5]],
        "bottom": [c[0], c[1], c[5], c[4]],
        "top": [c[2], c[6], c[7], c[3]],
        "-z": [c[0], c[2], c[3], c[1]],
        "+z": [c[4], c[5], c[7], c[6]],
    }
    uvs = uvs or {}
    cols = cols or {}
    for k, f in F.items():
        if k in skip:
            continue
        # (cube order as ally_meshes.gd: these windings are counter-clockwise seen from outside)
        m.face(f, uvs[k] if k in uvs else [uv] * 4, uv2, cols.get(k, col))


def cyl(m, a, b, r, n, uv=(0.0, 0.0), uv2=(0.0, 0.0), col=(1, 1, 1), cap_a=True, cap_b=True, cap_uv=None, smooth=False,
        cap_col=None, phase=0.5):
    """A cylinder (n sides) from a to b; cap_uv: a function (unit x, unit y) -> uv for the caps (a round decal: a
    wheel's face), else the single uv."""
    a, b = Vector(a), Vector(b)
    ax = (b - a).normalized()
    u = ax.cross(Vector((0, 1, 0)) if abs(ax.y) < 0.9 else Vector((1, 0, 0))).normalized()
    v = ax.cross(u)
    ring_ = []
    for i in range(n):
        t = (i + phase) / n * math.tau
        ring_.append((math.cos(t), math.sin(t)))
    off = [(u * x + v * y) * r for x, y in ring_]
    for i in range(n):
        i1 = (i + 1) % n
        m.face([a + off[i], a + off[i1], b + off[i1], b + off[i]], [uv] * 4, uv2, col, smooth)
    cc = cap_col or col
    if cap_b:
        pts = [b + off[i] for i in range(n)]
        uvs = [cap_uv(*ring_[i]) for i in range(n)] if cap_uv else [uv] * n
        m.face(pts, uvs, uv2, cc)
    if cap_a:
        pts = [a + off[i] for i in reversed(range(n))]
        uvs = [cap_uv(-ring_[i][0], ring_[i][1]) for i in reversed(range(n))] if cap_uv else [uv] * n
        m.face(pts, uvs, uv2, cc)


def export(objects, glb):
    os.makedirs(os.path.dirname(glb), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_attributes=False, export_apply=True,
                              export_materials="NONE", export_yup=True, export_texcoords=True, export_normals=True,
                              export_animations=False, export_skins=False)


def save_png(path, rgba, w, h):
    """rgba: a flat list (top row first) of w*h (r, g, b, a) floats 0..1, written as an 8-bit PNG, no colour
    management (the values are the data)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    flat = []
    for row in range(h - 1, -1, -1):  # (Blender's pixels go bottom row first)
        for px in rgba[row * w:(row + 1) * w]:
            flat.extend(px)
    img.pixels.foreach_set(flat)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
