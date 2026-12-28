"""The SIGMOID (2026-10-20): the villain of "Frog Squad", the in-world 1990s kids' anime - a goofy cartoon
parody of the Tank-class BETA. Design authority: docs/art/frog_squad_ep1/sigmoid_sheet.png (and the
episode stills assets/cutscenes/frog_squad_ep1/s03_wall, s04_roar, s06_rears, s07_tackle, s10a_tsf).

  blender -b --factory-startup --python tools/blender/sigmoid.py -- [--render PNG] [--body-tris N]

Writes docs/art/beta/blender/sigmoid.blend and assets/cutscenes/sigmoid/sigmoid.glb; with --render, a
review sheet (front, side, 3/4, the ATTACK pose) to that path.

How: the body is the Tank-class v2's own form builder (tank_v2.build_form: blended metaball ellipsoids,
a negative one cut in, welded) given a cartoon set of masses - one squat oval minibus of a body, a
muzzle, heavy V brow ridges, cheeks - then voxel-remeshed and decimated to budget as tank_v2.body_piece
does. The lower jaw is its own blob (the same builder, a bowl hollowed into its top). Teeth, eyes,
spikes, arms, pincers and legs are simple authored low-poly pieces. Flat materials by part; the body and
belly carry a multiplier vertex colour (mottled spots, darker on top).

Frame: built facing Blender +Y (the glTF exporter's +Y-up conversion turns that into Godot -Z, the
game's forward; the same as tools/blender/ace_meshy_head.py), +Z up, the origin on the ground under its
centre, metres. The creature's left is -X.

Nodes (each object's origin is its pivot; all are children of "body"):
  body                 origin (0, 0, 0) on the ground; the body, brows, muzzle, back spikes
  jaw                  pivot at the hinge at the back of the mouth; open = NEGATIVE rotation about local X
                       (the same sign in Godot: Blender X stays Godot X)
  eyes                 both eyes + pupils (sig_eyes is emissive)
  tongue               child of jaw
  arm_l / arm_r        pivot at the shoulder; claw_l / claw_r children, pivot at the wrist
  leg_fl leg_fr leg_bl leg_br   pivot at the hip

The review sheet's ATTACK pose (attack_pose(); Blender Euler XYZ): jaw X -30; arms X -12, Y +-70 (arm_l +70,
arm_r -70: in Godot that is rotation.z -70 / +70); the claws turned so the prongs point up (computed); the
body pitched 12 deg nose-up about its back feet so the dropped jaw clears the ground. Size after SCALE:
about 6.9 m long, 4.6 m wide (8 m across the claws), the back 3.5 m (spikes to 4.2 m); ~9.3k triangles.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_v2 as T  # noqa: E402  (the Tank-class v2's metaball form builder)

ROOT = T.ROOT
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "sigmoid.blend")
GLB = os.path.join(ROOT, "assets", "cutscenes", "sigmoid", "sigmoid.glb")
BODY_TRIS = int(T._arg("--body-tris", "3600"))
JAW_TRIS = int(T._arg("--jaw-tris", "1400"))
RENDER = T._arg("--render")
RENDER = os.path.abspath(RENDER) if RENDER else None


def V(x, y, z):
    return Vector((x, y, z))


# --- Palette (sRGB, from the sheet) -------------------------------------------------------------------
PAL = {
    "sig_body": ((0.47, 0.25, 0.62), 0.0),     # mottled purple
    "sig_belly": ((0.72, 0.50, 0.78), 0.0),    # lavender-pink belly and muzzle
    "sig_claw": ((0.74, 0.33, 0.52), 0.0),     # pink-purple pincers
    "sig_teeth": ((0.94, 0.90, 0.74), 0.0),    # clean cream
    "sig_mouth": ((0.22, 0.06, 0.15), 0.0),    # dark plum
    "sig_tongue": ((0.80, 0.38, 0.45), 0.0),   # pink
    "sig_eyes": ((0.86, 0.95, 0.20), 3.0),     # glowing yellow-green (emission strength)
    "sig_spikes": ((0.70, 0.32, 0.55), 0.0),   # pink-purple
}


def lin(c):
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


MATS = {}


def make_materials():
    for name, (col, em) in PAL.items():
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bs = nt.nodes["Principled BSDF"]
        bs.inputs["Roughness"].default_value = 0.6 if name not in ("sig_teeth", "sig_tongue") else 0.4
        c = lin(col) + (1.0,)
        if name in ("sig_body", "sig_belly"):
            # base colour x the vertex colour (the mottling): exported as baseColorFactor + COLOR_0
            ca = nt.nodes.new("ShaderNodeVertexColor")
            ca.layer_name = "Col"
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = 'RGBA'
            mx.blend_type = 'MULTIPLY'
            mx.inputs["Factor"].default_value = 1.0
            mx.inputs[6].default_value = c
            nt.links.new(ca.outputs["Color"], mx.inputs[7])
            nt.links.new(mx.outputs[2], bs.inputs["Base Color"])
        else:
            bs.inputs["Base Color"].default_value = c
        if em > 0.0:
            bs.inputs["Emission Color"].default_value = c
            bs.inputs["Emission Strength"].default_value = em
        m.diffuse_color = c
        MATS[name] = m


# --- The mouth's arch (Blender frame, front +Y) --------------------------------------------------------
BITE = 1.55      # the bite line's height at the middle
MW = 1.55        # half the grin's width
FRONT = 3.32     # the grin's front
BACK = 1.05      # the corners this far back round the face
SMILE = 0.26     # and this much up: a grin
AMAX = 1.2
HINGE = V(0.0, 0.55, 1.85)
EYE_Z = 2.5
SCALE = 0.93  # the final uniform scale (everything above is authored at 1/0.93)
NEUTRAL = 0.7  # the vertex-colour multiplier on bare skin (spots up to 1.0, the top darker)


def arc_len(k=1.0, n=40):
    pts = [arch(-1 + 2 * i / n)[0] for i in range(n + 1)]
    return sum((pts[i + 1] - pts[i]).length for i in range(n)) * k


def arch(t, dz=0.0, out=0.0):
    a = t * AMAX
    x = MW * math.sin(a) / math.sin(AMAX)
    y = FRONT - BACK * (1.0 - math.cos(a)) / (1.0 - math.cos(AMAX))
    p = V(x, y, BITE + SMILE * t * t + dz)
    # the outward normal (in plan)
    dx = MW * math.cos(a) * AMAX / math.sin(AMAX)
    dy = -BACK * math.sin(a) * AMAX / (1.0 - math.cos(AMAX))
    n = V(dy, -dx, 0).normalized()
    if n.y < 0:
        n = -n
    return p + n * out, n


# --- The tank builder, fed cartoon masses ---------------------------------------------------------------
def G(b):
    """Blender (front +Y) -> tank_v2's Godot frame (front -Z), so build_form + a half turn land it here."""
    return T.V(-b[0], b[2], -b[1])


def mass(c, r, axis=(1, 0, 0)):
    """c centre, r = (half width x, half height z, half length y) for axis X; Blender frame."""
    return (G(c), G(axis), (r[0], r[1], r[2]))


def form_mesh(masses, cuts, res):
    """tank_v2.build_form, adapted: the same metaball ellipsoids (its MB_K size calibration, its frames,
    threshold and weld), but any number of negative masses cut in; then the half turn to face +Y."""
    mb = bpy.data.metaballs.new("sig_form")
    mb.resolution = res
    mb.render_resolution = res
    mb.threshold = 0.6
    ob = bpy.data.objects.new("sig_form", mb)
    bpy.context.scene.collection.objects.link(ob)

    def add(c, a, r, neg=False, stiff=2.0):
        a_, u, vv = T._frame(a)
        m = Matrix((T.BL(u), T.BL(a_), T.BL(vv))).transposed()
        if m.determinant() < 0:
            m = Matrix((T.BL(-u), T.BL(a_), T.BL(vv))).transposed()
        e = mb.elements.new(type='ELLIPSOID')
        e.co = T.BL(c)
        e.radius = 1.0
        e.size_x, e.size_y, e.size_z = r[1] / T.MB_K, r[0] / T.MB_K, r[2] / T.MB_K
        e.rotation = m.to_quaternion()
        e.stiffness = stiff
        e.use_negative = neg
    for (c, a, r) in masses:
        add(c, a, r)
    for (c, a, r) in cuts:
        add(c, a, r, neg=True, stiff=4.0)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0008)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.transform(Matrix.Rotation(math.pi, 4, 'Z'))
    me.update()
    return me


def remesh_decimate(me, name, target, voxel):
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    vm = ob.modifiers.new("vox", 'REMESH')
    vm.mode = 'VOXEL'
    vm.voxel_size = voxel
    dg = bpy.context.evaluated_depsgraph_get()
    vme = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.remove(vm)
    ob.data = vme
    nt = sum(len(p.vertices) - 2 for p in vme.polygons)
    d = ob.modifiers.new("dec", 'DECIMATE')
    d.ratio = min(1.0, target / max(nt, 1))
    d.use_symmetry = True
    d.symmetry_axis = 'X'
    d.use_collapse_triangulate = True
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    lo = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.remove(d)
    ob.data = lo
    bpy.data.meshes.remove(vme)
    for p in lo.polygons:
        p.use_smooth = True
    return ob


BODY_MASSES = lambda: [
    mass(V(0, -0.45, 2.12), (2.1, 1.36, 2.8)),             # the oval: a squat minibus of a body
    mass(V(0, 0.9, 2.22), (2.08, 1.38, 2.3)),              # the front half fuller (the face)
    mass(V(0, 2.6, 2.22), (1.72, 0.24, 0.92)),             # the upper lip over the grin
    mass(V(0, -2.4, 1.85), (1.5, 0.95, 1.0)),              # the rump
    mass(V(-1.62, 1.8, 1.85), (0.6, 0.62, 0.72)),          # the cheeks behind the grin's corners
    mass(V(1.62, 1.8, 1.85), (0.6, 0.62, 0.72)),
    # the brows: a heavy V over the eyes, the inner ends low (furious), jutting out over them
    mass(V(-0.62, 2.98, EYE_Z + 0.3), (0.64, 0.21, 0.64), axis=(0.95, 0, -0.32)),
    mass(V(0.62, 2.98, EYE_Z + 0.3), (0.64, 0.21, 0.64), axis=(-0.95, 0, -0.32)),
    mass(V(0, 3.05, EYE_Z + 0.12), (0.2, 0.16, 0.42)),     # the knot between them
]


def BODY_CUTS():
    # the grin's channel cut round the face along the arch (the upper teeth hang in it), and the roof
    out = [mass(V(0, 2.1, BITE - 0.05), (1.4, 0.38, 1.1))]
    for t in (-0.85, -0.45, 0.0, 0.45, 0.85):
        p, n = arch(t, out=0.1)
        k = 1.0 - 0.3 * t * t
        out.append(mass(p + V(0, 0, 0.05 - 0.1 * t * t), (0.62 * k, 0.48 * k, 0.5 * k)))
    return out


JAW_MASSES = lambda: [
    mass(V(0, 1.95, 0.85), (1.66, 0.48, 1.55)),            # the chin pouch: the huge lower lip
    mass(V(0, 0.95, 1.3), (1.4, 0.5, 1.0)),                # back towards the hinge
]
JAW_CUTS = lambda: [mass(V(0, 1.75, 1.42), (1.36, 0.42, 1.3))]  # the bowl


def raycast(bvh, o, d):
    hit = bvh.ray_cast(o, d)
    return hit[0], hit[1]


# --- bmesh piece helpers ----------------------------------------------------------------------------------
class Build:
    def __init__(self):
        self.bm = bmesh.new()
        self.mat_names = []

    def mi(self, name):
        if name not in self.mat_names:
            self.mat_names.append(name)
        return self.mat_names.index(name)

    def add(self, verts, faces, mat, smooth=True):
        vs = [self.bm.verts.new(p) for p in verts]
        k = self.mi(mat)
        out = []
        for f in faces:
            try:
                ff = self.bm.faces.new([vs[i] for i in f])
            except ValueError:
                continue
            ff.material_index = k
            ff.smooth = smooth
            out.append(ff)
        return vs, out

    def obj(self, name, pivot=V(0, 0, 0)):
        me = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        for n in self.mat_names:
            me.materials.append(MATS[n])
        me.transform(Matrix.Translation(-pivot))
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = pivot
        return ob


def ellipsoid(b, c, r, mat, seg=10, rings=6, rot=None, dent=None):
    verts, faces = [], []
    for j in range(1, rings):
        th = math.pi * j / rings
        for i in range(seg):
            ph = math.tau * i / seg
            verts.append(V(math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph), math.cos(th)))
    verts.append(V(0, 0, 1))
    verts.append(V(0, 0, -1))
    top, bot = len(verts) - 2, len(verts) - 1
    for j in range(rings - 2):
        for i in range(seg):
            a, bb = j * seg + i, j * seg + (i + 1) % seg
            faces.append((a, bb, bb + seg, a + seg))
    for i in range(seg):
        faces.append((top, (i + 1) % seg, i))
        last = (rings - 2) * seg
        faces.append((bot, last + i, last + (i + 1) % seg))
    out = []
    for p in verts:
        q = V(p.x * r[0], p.y * r[1], p.z * r[2])
        if dent:
            q = dent(q)
        if rot:
            q = rot @ q
        out.append(c + q)
    return b.add(out, faces, mat)


def tube(b, pts, radii, mat, sides=8, tip=False, cap0=True):
    """A swept tube along pts (a parallel-transported ring frame); a point at the end if tip."""
    verts, faces = [], []
    n = len(pts)
    tang = [(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(n)]
    ref = V(0, 0, 1) if abs(tang[0].z) < 0.9 else V(1, 0, 0)
    u = tang[0].cross(ref).normalized()
    rows = n - 1 if tip else n
    for i in range(rows):
        if i > 0:
            u = (u - tang[i] * u.dot(tang[i])).normalized()
        w = tang[i].cross(u).normalized()
        for k in range(sides):
            a = math.tau * k / sides
            verts.append(pts[i] + (u * math.cos(a) + w * math.sin(a)) * radii[i])
    for i in range(rows - 1):
        for k in range(sides):
            a, c = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, c, c + sides, a + sides))
    if tip:
        verts.append(pts[-1])
        t = len(verts) - 1
        base = (rows - 1) * sides
        for k in range(sides):
            faces.append((base + k, base + (k + 1) % sides, t))
    else:
        verts.append(pts[-1])
        t = len(verts) - 1
        base = (rows - 1) * sides
        for k in range(sides):
            faces.append((base + k, base + (k + 1) % sides, t))
    if cap0:
        verts.append(pts[0] - tang[0] * radii[0] * 0.3)
        c0 = len(verts) - 1
        for k in range(sides):
            faces.append(((k + 1) % sides, k, c0))
    return b.add(verts, faces, mat)


def cone(b, base, tip, r, mat, sides=6):
    d = (tip - base).normalized()
    ref = V(0, 0, 1) if abs(d.z) < 0.9 else V(1, 0, 0)
    u = d.cross(ref).normalized()
    w = d.cross(u).normalized()
    vs = [base + (u * math.cos(math.tau * k / sides) + w * math.sin(math.tau * k / sides)) * r for k in range(sides)]
    vs.append(tip)
    vs.append(base - d * r * 0.3)
    t, c = sides, sides + 1
    faces = [(k, (k + 1) % sides, t) for k in range(sides)] + [((k + 1) % sides, k, c) for k in range(sides)]
    return b.add(vs, faces, mat, smooth=False)


def tooth(b, root, tipdir, n, w, h, d, mat="sig_teeth"):
    """A blocky rounded cartoon tooth: its root at root, growing along tipdir, its face out along n."""
    t = tipdir.normalized()
    nn = (n - t * n.dot(t)).normalized()
    s = t.cross(nn).normalized()
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.22, segments=1, affect='EDGES', profile=0.5)
    for v in bm.verts:
        x, y, z = v.co  # x across, y out, z along (0..1 root->tip)
        zt = z + 0.5
        taper = 1.0 - 0.12 * zt
        v.co = root + s * (x * w * taper) + nn * (y * d) + t * (zt * h)
    vs = [v.co.copy() for v in bm.verts]
    fs = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return b.add(vs, fs, mat, smooth=False)


def bez(p0, p1, p2, n):
    return [p0 * (1 - t) ** 2 + p1 * 2 * (1 - t) * t + p2 * t * t for t in (i / (n - 1) for i in range(n))]


# --- Vertex colours: mottling ----------------------------------------------------------------------------
def mottle(ob, top_dark=True, seed=7):
    me = ob.data
    rnd = random.Random(seed)
    mw = ob.matrix_world
    pts = [mw @ v.co for v in me.vertices]
    lo = min(p.z for p in pts)
    hi = max(p.z for p in pts)
    # (the spots centred on the surface itself: a few dozen round blotches, lighter, as on the sheet)
    nsp = max(3, len(pts) // 80)
    spots = [(pts[rnd.randrange(len(pts))], rnd.uniform(0.3, 0.55)) for _ in range(nsp)]
    vc = []
    for p in pts:
        k = NEUTRAL
        if top_dark:
            k *= 1.0 - 0.3 * T.smooth(0.35, 0.85, (p.z - lo) / max(hi - lo, 1e-4))
        for c, r in spots:
            dd = (p - c).length
            if dd < r:
                k = k + (1.0 - k) * T.smooth(1.0, 0.5, dd / r)
                break
        vc.append(min(k, 1.0))
    ca = me.color_attributes.get("Col") or me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    keep = {i for i, m in enumerate(me.materials) if m.name in ("sig_body", "sig_belly")}
    plain = set()
    for pl in me.polygons:
        if pl.material_index not in keep:
            plain.update(pl.loop_indices)
    for li, (lp, d) in enumerate(zip(me.loops, ca.data)):
        k = vc[lp.vertex_index] if li not in plain else 1.0
        # (a linear multiplier on the base colour, 1.0 = the spots' lighter tone)
        d.color = (k, k, k, 1.0)


def assign(ob, fn):
    me = ob.data
    names = [m.name for m in me.materials]
    mw = ob.matrix_world
    for p in me.polygons:
        n = fn(mw @ p.center, (mw.to_3x3() @ p.normal).normalized())
        if n not in names:
            me.materials.append(MATS[n])
            names.append(n)
        p.material_index = names.index(n)


# --- The model ------------------------------------------------------------------------------------------
def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_materials()
    # (the vertex colour is a multiplier <= 1, NEUTRAL on bare skin: the base colours scaled to match)
    for nm in ("sig_body", "sig_belly"):
        m = MATS[nm]
        mx = [n for n in m.node_tree.nodes if n.bl_idname == "ShaderNodeMix"][0]
        c = mx.inputs[6].default_value
        mx.inputs[6].default_value = (min(1, c[0] / NEUTRAL), min(1, c[1] / NEUTRAL), min(1, c[2] / NEUTRAL), 1.0)

    # BODY ----------------------------------------------------------------------------------------------
    me = form_mesh(BODY_MASSES(), BODY_CUTS(), 0.09)
    body = remesh_decimate(me, "body", BODY_TRIS, 0.07)
    body.data.materials.append(MATS["sig_body"])

    def jaw_vol(c, k=1.0):
        # inside the shut jaw's chin pouch (its main mass), in the hinge's frame
        q = c - V(0, 1.95, 0.85)
        return (q.x / (1.66 * k)) ** 2 + (q.y / (1.55 * k)) ** 2 + (q.z / (0.48 * k + 0.3)) ** 2

    def body_mat(c, n):
        ax = abs(c.x)
        # what the jaw covers when shut, and the roof of the mouth: dark plum
        if c.y > HINGE.y - 0.1 and c.z < BITE + 0.1 and jaw_vol(c, 1.12) < 1.0:
            return "sig_mouth"
        if c.y > HINGE.y and c.z < BITE + 0.5 and n.z < -0.45 and ax < MW + 0.1 and c.y < arch(min(ax / MW, 1.0))[0].y + 0.05:
            return "sig_mouth"
        if c.z < 1.0 or (n.z < -0.6 and c.z < 1.5):
            return "sig_belly"
        return "sig_body"
    assign(body, body_mat)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bvh = BVHTree.FromBMesh(bm)
    bm.free()

    # spikes along the back: chunky cartoon cones in the surface, the biggest mid-back
    sp = Build()
    for i, (y, h, r) in enumerate([(2.1, 0.45, 0.3), (1.25, 0.62, 0.38), (0.3, 0.72, 0.42), (-0.7, 0.72, 0.42), (-1.7, 0.64, 0.38), (-2.6, 0.52, 0.32), (-3.25, 0.38, 0.24)]):
        loc, nrm = raycast(bvh, V(0, y, 8), V(0, 0, -1))
        if loc is None:
            continue
        up = (nrm * 0.75 + V(0, -0.3, 1.0) * 0.25).normalized()
        cone(sp, loc - nrm * 0.15, loc + up * h, r, "sig_spikes", 7)
    # the upper teeth: big, clean, blocky, hanging from under the muzzle along the arch
    NT = 12
    for i in range(NT):
        t = -1.0 + (i + 0.5) * 2.0 / NT
        p, n = arch(t, out=0.02)
        size = 1.0 - 0.25 * t * t
        w = arc_len() / NT * (1.0 - 0.1 * t * t)
        tooth(sp, p + V(0, 0, 0.52 * size), V(0, 0, -1), n, w * 0.95, 0.52 * size, 0.27)
    spk = sp.obj("spikes_tmp")
    join(body, [spk])
    mottle(body)
    body.data.name = "body"

    # JAW -----------------------------------------------------------------------------------------------
    jme = form_mesh(JAW_MASSES(), JAW_CUTS(), 0.08)
    jaw = remesh_decimate(jme, "jaw", JAW_TRIS, 0.065)
    jaw.data.materials.append(MATS["sig_belly"])

    def jaw_mat(c, n):
        ax = abs(c.x)
        if n.z > 0.25 and c.z > 1.2 and ax < MW and c.y < arch(min(ax / MW, 1.0))[0].y - 0.12:
            return "sig_mouth"
        if ax > 1.35 and n.z > -0.3 and c.y < 2.4:
            return "sig_body"
        return "sig_belly"
    assign(jaw, jaw_mat)
    jb = Build()
    for i in range(NT):
        t = -1.0 + (i + 0.5) * 2.0 / NT
        p, n = arch(t, out=-0.08)
        size = 1.0 - 0.25 * t * t
        w = arc_len(0.95) / NT * (1.0 - 0.1 * t * t)
        tooth(jb, p - V(0, 0, 0.5 * size), V(0, 0, 1), n, w * 0.94, 0.5 * size, 0.27)
    jt = jb.obj("jaw_teeth_tmp")
    join(jaw, [jt])
    mottle(jaw, top_dark=False, seed=11)
    jaw.data.name = "jaw"
    # tongue: a fat pink tongue with a groove down its middle, lying in the bowl
    tb = Build()

    def groove(q):
        g = 0.05 * math.exp(-(q.x / 0.12) ** 2) if q.z > 0 else 0.0
        return V(q.x, q.y, q.z - g)
    ellipsoid(tb, V(0, 1.7, 1.48), (0.9, 1.15, 0.26), "sig_tongue", 12, 6, dent=groove)
    tongue = tb.obj("tongue", V(0, 0.9, 1.48))

    # EYES ----------------------------------------------------------------------------------------------
    eb = Build()
    for sx in (-1, 1):
        loc, nrm = raycast(bvh, V(sx * 0.62, 8, EYE_Z), V(0, -1, 0))
        # narrow, the inner corners down (the brows press on them), turned with the face's curve
        rot = Matrix.Rotation(math.radians(-17) * sx, 3, 'Y') @ Matrix.Rotation(math.radians(sx * 16), 3, 'Z')
        c = loc + V(0, -0.02, 0)
        ellipsoid(eb, c, (0.34, 0.1, 0.13), "sig_eyes", 12, 6, rot=rot)
        ellipsoid(eb, c + rot @ V(-sx * 0.08, 0.085, -0.005), (0.05, 0.04, 0.055), "sig_mouth", 6, 4)
    eyes = eb.obj("eyes", V(0, 2.9, EYE_Z))

    # LEGS ----------------------------------------------------------------------------------------------
    legs = []
    for nm, sx, y in (("leg_fl", -1, 1.2), ("leg_fr", 1, 1.2), ("leg_bl", -1, -1.9), ("leg_br", 1, -1.9)):
        lb = Build()
        hip = V(sx * 1.6, y, 1.4)
        foot = V(sx * 1.85, y + 0.1, 0.3)
        tube(lb, bez(hip, (hip + foot) * 0.5 + V(sx * 0.1, 0, 0), foot, 3), [0.62, 0.58, 0.55], "sig_body", 10, cap0=True)
        ellipsoid(lb, foot + V(0, 0.12, -0.04), (0.66, 0.74, 0.26), "sig_body", 10, 5)
        for k in (-1, 0, 1):
            ellipsoid(lb, foot + V(k * 0.3 + sx * 0.05, 0.7, -0.16), (0.17, 0.2, 0.14), "sig_belly", 6, 4)
        lo = lb.obj(nm, hip)
        mottle(lo, top_dark=False, seed=sum(map(ord, nm)))
        legs.append(lo)

    # ARMS + PINCERS ------------------------------------------------------------------------------------
    arms = []
    for side, sx in (("l", -1), ("r", 1)):
        ab = Build()
        sh = V(sx * 1.85, 1.55, 1.55)
        el = V(sx * 2.75, 2.05, 1.4)
        wr = V(sx * 3.05, 2.55, 1.6)
        # thick segmented arm: overlapping sausages, a crease at each overlap
        for a_, c_, r in ((sh, el, 0.46), (el, wr, 0.4)):
            for k in range(2):
                p0 = a_.lerp(c_, k / 2.0)
                p1 = a_.lerp(c_, (k + 1) / 2.0)
                d = p1 - p0
                rot = d.to_track_quat('Z', 'Y').to_matrix()
                ellipsoid(ab, (p0 + p1) * 0.5, (r, r, d.length * 0.66), "sig_body", 10, 6, rot=rot)
        arm = ab.obj("arm_" + side, sh)
        mottle(arm, top_dark=False, seed=3 + sx)
        cb = Build()
        # the pincer, standing beside the face: a fat palm over the wrist, a big crescent prong on the
        # outside and a smaller one on the inside, both pointing down and curling to meet (a C opening
        # in towards the body, as the sheet's front view); knobbly cartoon spikes on the outside
        fwd = V(sx * 0.05, 0.3, -0.95).normalized()      # the prongs' way
        inw = V(-sx, 0.12, 0.0).normalized()             # across the opening
        inw = (inw - fwd * inw.dot(fwd)).normalized()
        out = -inw
        palm = wr + V(sx * 0.1, 0.2, 0.55)
        prot = fwd.to_track_quat('Z', 'Y').to_matrix()
        ellipsoid(cb, wr + V(0, 0.08, 0.15), (0.38, 0.38, 0.42), "sig_claw", 8, 5)
        ellipsoid(cb, palm, (0.66, 0.6, 0.78), "sig_claw", 12, 7, rot=prot)
        # the big crescent (outside)
        q0 = palm + fwd * 0.5 + out * 0.3
        lp = bez(q0, q0 + fwd * 1.1 + out * 0.55, q0 + fwd * 1.55 + inw * 0.75, 8)
        tube(cb, lp, [0.46, 0.43, 0.38, 0.31, 0.24, 0.16, 0.08, 0.0], "sig_claw", 8, tip=True, cap0=False)
        # the smaller prong (inside), curling out to meet it
        q1 = palm + fwd * 0.45 + inw * 0.38
        upp = bez(q1, q1 + fwd * 0.75 + inw * 0.4, q1 + fwd * 1.05 - inw * 0.05, 7)
        tube(cb, upp, [0.32, 0.29, 0.25, 0.19, 0.13, 0.06, 0.0], "sig_claw", 8, tip=True, cap0=False)
        for q, dv, h in ((palm + out * 0.6 - fwd * 0.2, out - fwd * 0.5, 0.34), (palm + out * 0.62 + fwd * 0.25, out, 0.32),
                         (palm - fwd * 0.75, -fwd + out * 0.3, 0.3), (lp[3] + out * 0.38, out + fwd * 0.3, 0.3),
                         (lp[5] + out * 0.25 + fwd * 0.05, out + fwd, 0.22), (upp[1] + inw * 0.27, inw - fwd * 0.3, 0.2)):
            dv = dv.normalized()
            cone(cb, q - dv * 0.1, q + dv * h, h * 0.45, "sig_spikes", 6)
        claw = cb.obj("claw_" + side, wr)
        claw["fwd"] = list(fwd)
        link(claw, arm)
        arms.append(arm)

    jaw.data.transform(Matrix.Translation(-HINGE))
    jaw.location = HINGE
    link(tongue, jaw)
    for o in [jaw, eyes] + legs + arms:
        link(o, body)
    # the whole built a touch big: scaled to the brief (~7 m long, ~3.5 m tall at the back, ~4.6 m wide)
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            o.data.transform(Matrix.Scale(SCALE, 4))
            o.location = o.location * SCALE
    bpy.context.view_layer.update()
    return body


def link(child, parent):
    """child under parent, its own origin kept where it is (the parents are unrotated at rest)."""
    w = child.location.copy()
    child.parent = parent
    child.matrix_parent_inverse = Matrix()
    child.location = w - parent.location


def join(target, others):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in others:
        o.select_set(True)
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()


def tri_report():
    tot = 0
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            o.data.calc_loop_triangles()
            n = len(o.data.loop_triangles)
            tot += n
            print("  %-8s %5d tris  pivot %s" % (o.name, n, tuple(round(x, 3) for x in o.matrix_world.translation)))
    print("TRIS total", tot)
    return tot


def bounds():
    lo = V(1e9, 1e9, 1e9)
    hi = V(-1e9, -1e9, -1e9)
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        for v in o.data.vertices:
            p = o.matrix_world @ v.co
            lo = V(min(lo.x, p.x), min(lo.y, p.y), min(lo.z, p.z))
            hi = V(max(hi.x, p.x), max(hi.y, p.y), max(hi.z, p.z))
    return lo, hi


def export():
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o.type == 'MESH')
    bpy.ops.export_scene.gltf(filepath=GLB, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=False, export_materials='EXPORT')
    print("SAVED", GLB)


# --- Review sheet ----------------------------------------------------------------------------------------
ATTACK = {"jaw": -30.0, "arm_raise": 70.0, "arm_back": -12.0, "rear": 12.0}  # degrees, the review's attack pose
REAR_PIVOT = V(0, -1.9, 0.3) * 0.93  # (rearing: the body pitched nose-up about its back feet, so the dropped jaw clears the ground)


def attack_pose(on):
    """The ATTACK pose (the sheet's): jaw dropped, both arms swung up overhead, the pincers turned to point
    up and a little out. Returns {object: Euler XYZ radians} for the report."""
    ob = bpy.data.objects
    res = {}
    ob["jaw"].rotation_euler = (math.radians(ATTACK["jaw"]) if on else 0.0, 0, 0)
    res["jaw"] = tuple(ob["jaw"].rotation_euler)
    body = ob["body"]
    rr = Matrix.Rotation(math.radians(ATTACK["rear"]) if on else 0.0, 3, 'X')
    body.rotation_euler = rr.to_euler()
    body.location = REAR_PIVOT - rr @ REAR_PIVOT
    res["body"] = tuple(body.rotation_euler)
    for nm in ("leg_fl", "leg_fr", "leg_bl", "leg_br"):
        ob[nm].rotation_euler = (-math.radians(ATTACK["rear"]) if on else 0.0, 0, 0)  # (the legs kept upright)
    for side, sx in (("l", -1), ("r", 1)):
        arm, claw = ob["arm_" + side], ob["claw_" + side]
        arm.rotation_euler = (math.radians(ATTACK["arm_back"]) if on else 0, math.radians(-sx * ATTACK["arm_raise"]) if on else 0, 0)
        if on:
            ra = arm.rotation_euler.to_matrix()
            target = V(sx * 0.3, 0.3, 0.9).normalized()
            q = Vector(claw["fwd"]).rotation_difference(ra.inverted() @ target)
            claw.rotation_euler = q.to_euler()
        else:
            claw.rotation_euler = (0, 0, 0)
        res[arm.name] = tuple(arm.rotation_euler)
        res[claw.name] = tuple(claw.rotation_euler)
    bpy.context.view_layer.update()
    return res


def render_sheet(path):
    sc = bpy.context.scene
    for eng in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    W, H = 900, 720
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = 'PNG'
    try:
        sc.view_settings.view_transform = 'Standard'
    except TypeError:
        pass
    w = bpy.data.worlds.new("grey")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.36, 0.37, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    for nm, rot, en in (("key", (50, 0, 30), 3.0), ("fill", (65, 0, -140), 1.0)):
        ld = bpy.data.lights.new(nm, 'SUN')
        ld.energy = en
        ld.angle = math.radians(10)
        lo = bpy.data.objects.new(nm, ld)
        lo.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(lo)
    gme = bpy.data.meshes.new("ground")
    gme.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
    g = bpy.data.objects.new("ground", gme)
    sc.collection.objects.link(g)
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.36, 0.36, 0.37, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    gme.materials.append(gm)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    import vatlib
    shots = [("front", V(0, 17, 2.6), V(0, 0, 1.9), False), ("side", V(-17, 0.4, 2.4), V(0, 0.2, 1.8), False),
             ("three_q", V(-11, 12.5, 6.0), V(0, 0.3, 1.8), False), ("attack", V(-5.5, 15.5, 3.2), V(0, 0.5, 2.4), True)]
    tiles = []
    d = os.path.dirname(path)
    for nm, eye, at, atk in shots:
        r = attack_pose(atk)
        if atk:
            print("ATTACK POSE (Blender Euler XYZ, degrees):", {k: tuple(round(math.degrees(x), 1) for x in v) for k, v in r.items()})
        vatlib.look_at(cam, eye, at, 40)
        p = os.path.join(d, "_sig_" + nm + ".png")
        vatlib.render_still(p)
        img = bpy.data.images.load(p)
        a = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
        tiles.append(a)
        bpy.data.images.remove(img)
        os.remove(p)
    attack_pose(False)
    sheet = np.ones((H * 2, W * 2, 4), dtype=np.float32)
    # (Blender pixel rows run bottom-up: the first two shots on the top row)
    sheet[H:, :W] = tiles[0]
    sheet[H:, W:] = tiles[1]
    sheet[:H, :W] = tiles[2]
    sheet[:H, W:] = tiles[3]
    out = bpy.data.images.new("sheet", W * 2, H * 2, alpha=True)
    out.pixels[:] = sheet.ravel()
    out.filepath_raw = path
    out.file_format = 'PNG'
    out.save()
    for o in (g, cam, bpy.data.objects["key"], bpy.data.objects["fill"]):
        bpy.data.objects.remove(o)
    print("RENDERED", path)


def main():
    build()
    tri_report()
    lo, hi = bounds()
    print("BOUNDS lo %s hi %s size %s" % (tuple(round(x, 2) for x in lo), tuple(round(x, 2) for x in hi), tuple(round(x, 2) for x in hi - lo)))
    export()
    if RENDER:
        render_sheet(RENDER)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND)


if __name__ == "__main__":
    main()
