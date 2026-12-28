"""The Kagerou's TWO-FINGER SALUTE right hand (the Developer 2026-10-20: the cheesy-hero salute): the
bare right hand from tools/blender/k89_torso.py (its "handr_*" objects in assets/tsf/k89/src/k89_torso.blend,
the same geometry, colours and bake UVs) with its finger pieces re-posed about their knuckles: the index
and middle finger straight and together, the ring and little finger curled into the palm, the thumb
folded across them (its root swung about a pivot inside the palm too: THUMB_CMC). Nothing new modelled; each piece is moved rigidly (its UVs into k89_bake.png kept).

Frame: exactly the existing right hand's mesh frame (the "handr" part as MechV3 reads it: Godot's axes,
metres; the grip point 0.2 above the origin (k89_torso.py OFFS: the bare hands hang 0.2 lower), +x the
back of the hand (outboard), -x the palm, -y down the fingers, -z the front (the thumb's side)). So it
goes on MechModel.hands[1] with an identity transform, in place of the handr mesh.

Run (after k89_torso.py, whose .blend it reads):
    blender -b --python tools/blender/k89_salute_hand.py [-- --shots=<png>]
Out: assets/tsf/k89/src/k89_salute_hand.blend and assets/tsf/k89/k89_salute_hand.glb: ONE mesh object
     "hand_salute_r", three surfaces whose materials name the Kagerou colour key ("fr", "dk", "groove": the
     same keys as handr_fr / handr_dk / handr_groove, MechV3 paints them from the livery).
     -- --shots=<png>: the comparison render (columns: back, palm side, thumb side; top row the normal
     right hand, bottom row the salute), default docs/art/tsf/k89_salute_hand.png.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC_BLEND = os.path.join(ROOT, "assets", "tsf", "k89", "src", "k89_torso.blend")
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_salute_hand.glb")
SHOT = os.path.join(ROOT, "docs", "art", "tsf", "k89_salute_hand.png")
NAME = "hand_salute_r"
OFF_Y = 0.2  # (k89_torso.py OFFS["handr"]: the mesh's vertices sit 0.2 below the hand's modelling frame)

# The pose. Finger j (0 index .. 3 little, k89_torso.py's order, at z -0.36 / -0.12 / 0.12 / 0.36); each
# finger's three segments' target directions, degrees from straight down (-y) curling toward the palm (-x).
STRAIGHT = (0.0, 0.0, 0.0)
CURLED = (100.0, 190.0, 245.0)
POSE = {0: STRAIGHT, 1: STRAIGHT, 2: CURLED, 3: CURLED}
SPLAY = {0: -2.0, 1: 2.0}  # (degrees about x at the knuckle: the index and middle tips drawn together)
# The thumb (the modelling frame). Its whole length (~0.8) can't reach across the curled fingers from its
# base joint where it is, so first the base swings about THUMB_CMC (inside the palm by the wrist: the thumb's
# own root, as a real thumb opposes) from k89_torso.py's (-0.04, 0.22, -0.4) to THUMB_BASE, out over the palm
# face; then its base segment aims at THUMB_MID and its tip segment at THUMB_TIP, laid over the curled ring
# finger's middle segment (the little finger tucked in beside it).
THUMB_CMC = Vector((0.05, 0.3, -0.15))
THUMB_BASE = Vector((-0.17, 0.18, -0.23))
THUMB_MID = Vector((-0.5, -0.18, -0.13))
THUMB_TIP = Vector((-0.67, -0.35, 0.1))

FZ = (-0.36, -0.12, 0.12, 0.36)
FF = (1.04, 1.0, 0.97, 0.88)


def chain(f):
    """k89_torso.py's finger centre line (x, y) for length factor f, in the modelling frame."""
    return [(0.0, -0.52), (-0.04, -0.52 - 0.38 * f), (-0.06, -0.93 * f - 0.02), (-0.17, -0.93 * f - 0.28 * f),
            (-0.19, -1.24 * f), (-0.33, -1.24 * f - 0.17 * f)]


def g2b(v):  # Godot (x, y, z) -> Blender (x, -z, y)
    return Vector((v.x, -v.z, v.y))


def b2g(v):
    return Vector((v.x, v.z, -v.y))


def about(p, rot):
    """A rotation about the point p (Godot frame, 4x4)."""
    return Matrix.Translation(p) @ rot.to_4x4() @ Matrix.Translation(-p)


# --- The pieces' transforms (the modelling frame: +0.2 on y over the mesh's).
def finger_xf(j):
    """[T_seg0, T_seg1, T_seg2] for finger j, and the joint points (x, y) J0..J2 (rest)."""
    c = chain(FF[j])
    z = FZ[j]
    joints = [Vector((0.0, -0.5, z)), Vector(((c[1][0] + c[2][0]) * 0.5, (c[1][1] + c[2][1]) * 0.5, z)),
              Vector(((c[3][0] + c[4][0]) * 0.5, (c[3][1] + c[4][1]) * 0.5, z))]
    xs = []
    acc = Matrix.Identity(4)
    if j in SPLAY:
        acc = about(joints[0], Matrix.Rotation(math.radians(SPLAY[j]), 3, "X"))
    turned = 0.0  # (what the segments above have already turned this one by)
    for a in range(3):
        (x0, y0), (x1, y1) = c[a * 2], c[a * 2 + 1]
        rest = math.atan2(-(x1 - x0), -(y1 - y0))  # (from -y toward -x)
        d = math.radians(POSE[j][a]) - rest - turned
        turned += d
        jn = acc @ joints[a]
        acc = about(jn, Matrix.Rotation(-d, 3, "Z")) @ acc  # (CCW about z turns -y toward +x: so -d)
        xs.append(acc.copy())
    return xs, joints


FINGERS = {j: finger_xf(j) for j in range(4)}
T0 = Vector((-0.04, 0.22, -0.4))  # the thumb's base joint (k89_torso.py)
T1 = Vector((-0.21, -0.2, -0.61))  # its tip joint
T1_END = Vector((-0.33, -0.5, -0.68))
_rc = (T0 - THUMB_CMC).rotation_difference(THUMB_BASE - THUMB_CMC)
THUMBC = about(THUMB_CMC, _rc.to_matrix())  # (the base joint and everything on it)
_t0n = THUMBC @ T0
_r0 = (THUMBC.to_3x3() @ (T1 - T0)).rotation_difference(THUMB_MID - _t0n)
THUMB0 = about(_t0n, _r0.to_matrix()) @ THUMBC
_t1n = THUMB0 @ T1
_r1 = (THUMB0.to_3x3() @ (T1_END - T1)).rotation_difference(THUMB_TIP - _t1n)
THUMB1 = about(_t1n, _r1.to_matrix()) @ THUMB0


def piece_xf(col, c):
    """The transform for a piece (its colour key, its centroid in the modelling frame); None: it stays."""
    if col == "dk":
        return None
    if (c.z < -0.45 and c.y < 0.4) or (col == "groove" and (c - T0).length < 0.08):  # the thumb (its two segments, its two joint drums)
        if col == "groove" and (c - T0).length < 0.08:
            return THUMBC  # (its base joint)
        if col == "groove" and (c - T1).length < 0.08:
            return THUMB0
        return THUMB0 if c.y > -0.19 else THUMB1
    j = min(range(4), key=lambda i: abs(FZ[i] - c.z))
    if abs(FZ[j] - c.z) > 0.06 or c.y > -0.45:
        return None  # the palm, the wrist, the knuckle guard
    xs, joints = FINGERS[j]
    if col == "groove":  # a finger joint drum: the knuckle's stays, the others ride with the segment below them
        a = min(range(3), key=lambda i: (Vector((c.x, c.y, FZ[j])) - joints[i]).length)
        return None if a == 0 else xs[a]
    ys = [-0.52 - 0.19 * FF[j], -0.93 * FF[j] - 0.16, -1.24 * FF[j] - 0.09]  # (the segments' mid heights)
    a = min(range(3), key=lambda i: abs(ys[i] - c.y))
    return xs[a]


def components(bm):
    """Groups of faces sharing vertex positions (the soup's convex pieces)."""
    key = {}
    par = list(range(len(bm.faces)))

    def find(i):
        while par[i] != i:
            par[i] = par[par[i]]
            i = par[i]
        return i
    for f in bm.faces:
        for v in f.verts:
            k = tuple(round(x, 4) for x in v.co)
            if k in key:
                a, b = find(key[k]), find(f.index)
                if a != b:
                    par[a] = b
            else:
                key[k] = f.index
    groups = {}
    for f in bm.faces:
        groups.setdefault(find(f.index), []).append(f)
    return list(groups.values())


bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
sc = bpy.context.scene
srcs = [bpy.data.objects["handr_" + c] for c in ("fr", "dk", "groove")]
for o in list(sc.objects):
    if o not in srcs:
        bpy.data.objects.remove(o, do_unlink=True)

COL = {"fr": (0.2, 0.21, 0.23), "dk": (0.12, 0.15, 0.24), "groove": (0.08, 0.08, 0.09)}
mats = []
for col in ("fr", "dk", "groove"):  # (plain materials named by the colour key: the bake's node trees stay out)
    m = bpy.data.materials[col]
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bs.inputs["Base Color"].default_value = COL[col] + (1.0,)
    nt.links.new(bs.outputs["BSDF"], nt.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    m.diffuse_color = COL[col] + (1.0,)
    mats.append(m)

# The normal hand (for the comparison render) and the salute: one bmesh each, the three colours as
# material indices, the vertices in the mesh frame (Blender axes), the objects at the origin.
out = {}
moved = 0
for label, pose in (("normal", False), (NAME, True)):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    for mi, o in enumerate(srcs):
        sb = bmesh.new()
        sb.from_mesh(o.data)
        suv = sb.loops.layers.uv.active
        sb.faces.ensure_lookup_table()
        col = o.name.split("_")[1]
        for grp in components(sb):
            vs = {v for f in grp for v in f.verts}
            cen = sum((b2g(v.co) for v in vs), Vector()) / len(vs) + Vector((0.0, OFF_Y, 0.0))
            xf = piece_xf(col, cen) if pose else None
            if xf is not None:
                moved += 1
            for f in grp:
                nv = []
                for v in f.verts:
                    g = b2g(v.co) + Vector((0.0, OFF_Y, 0.0))
                    if xf is not None:
                        g = xf @ g
                    nv.append(bm.verts.new(g2b(g - Vector((0.0, OFF_Y, 0.0)))))
                nf = bm.faces.new(nv)
                nf.material_index = mi
                nf.smooth = f.smooth
                for lo, sl in zip(nf.loops, f.loops):
                    lo[uv].uv = sl[suv].uv
        sb.free()
    me = bpy.data.meshes.new(label)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(label, me)
    sc.collection.objects.link(ob)
    out[label] = ob
for o in srcs:
    bpy.data.objects.remove(o, do_unlink=True)
tris = len(out[NAME].data.polygons)
print("SALUTE: %d pieces moved, %d triangles (normal %d)" % (moved, tris, len(out["normal"].data.polygons)))

# Save and export (only the salute).
nrm = out["normal"]
sc.collection.objects.unlink(nrm)
os.makedirs(os.path.join(os.path.dirname(OUT), "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "src", "k89_salute_hand.blend"))
bpy.ops.object.select_all(action="DESELECT")
out[NAME].select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True,
                          export_normals=True, export_materials="EXPORT", export_texcoords=True)
print("K89 SALUTE HAND: %s (%d triangles)" % (OUT, tris))

# --- The comparison render.
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shot = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), SHOT)
if shot:
    import numpy as np
    sc.collection.objects.link(nrm)
    pal = {"fr": (0.62, 0.63, 0.66), "dk": (0.16, 0.22, 0.42), "groove": (0.09, 0.09, 0.1)}  # (brighter: a white livery's metal)
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    for col in ("fr", "dk", "groove"):
        bpy.data.materials[col].diffuse_color = pal[col] + (1.0,)  # (after the export: the render's colours only)
    W, H = 520, 640
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.film_transparent = False
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.75
    mid = g2b(Vector((-0.1, -0.62, -0.1)))
    views = {"back": Vector((1, 0, 0)), "palm": Vector((-1, 0, 0)), "thumb": g2b(Vector((0, 0, -1)))}
    tmp = os.path.join(os.path.dirname(shot), "_salute_tmp")
    os.makedirs(tmp, exist_ok=True)
    tiles = {}
    for vn, d in views.items():
        cam.location = mid + d * 10.0
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        for ln, ob in out.items():
            for o in out.values():
                o.hide_render = o is not ob
            p = os.path.join(tmp, "%s_%s.png" % (vn, ln))
            sc.render.filepath = p
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(p)
            tiles[(vn, ln)] = np.array(im.pixels[:]).reshape(H, W, 4)
            bpy.data.images.remove(im)
            os.remove(p)
    os.rmdir(tmp)
    gap = 8
    grid = np.full((2 * H + gap, 3 * W + 2 * gap, 4), 1.0)
    for ci, vn in enumerate(views):
        for ri, ln in enumerate(("normal", NAME)):  # (pixels run bottom up: the normal hand's row on top)
            y0 = (1 - ri) * (H + gap)
            grid[y0:y0 + H, ci * (W + gap):ci * (W + gap) + W] = tiles[(vn, ln)]
    img = bpy.data.images.new("salute_cmp", grid.shape[1], grid.shape[0])
    img.pixels = grid.ravel()
    img.filepath_raw = shot
    img.file_format = "PNG"
    img.save()
    print("SALUTE SHOT: %s" % shot)
