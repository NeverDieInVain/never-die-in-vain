"""A PAIR OF GLASSES FROM A SPEC (2026-11-04, the Developer: "have a go at producing a range of glasses yourself, you
can get GPT to do concept art then you can trace the rough shape from that? Keep it simple e.g. flat lenses, see
through textures for non sunglasses"): every pair is built round the reference face (master_,
assets/wardrobe/eyes/face_points.json), its origin at the bridge, the way the aviators are (tools/blender/
aviators_model.py), from tools/blender/glasses_specs/<id>.json:

  trace       the concept's shape (tools/glasses_trace.py): the lens outline, aspect, rim widths, the gap between the
              lenses (which sets the size: the lenses centred on her eyes, that gap apart), the bridge's height
  style       "wire" (round metal tube, radius `wire` m), "plastic" (a flat ring the traced rim widths wide and
              `depth` m deep, `rim_mult` x the traced widths) or "browline" (plastic brows where the traced band is
              over brow_min thick, and down the outer side to v brow_to, brow_side x W wide there, over a full wire rim and wire bridge in metal_frame {"hex"})
  bridge      "arch" (arched between the rims, its crown at the traced height, its feet arch_drop x the lens's height
              lower) or "bar" (a flat plastic bar at the traced height)
  top_bar     a straight bar over the bridge too (aviator-style)
  frame       {"hex": "#..", "metal": bool, "rough": f, "tex": png}; lens {"hex": "#..", "alpha": f}
  bridge_v    [top, bottom] of the bridge, v of the lens (else traced); end: a plastic end piece [across, up, back] m;
              arm: a plastic arm's [half width, half height] m
  wing        plastic: how much further the silhouette's upper-outer corner reaches (a cat-eye's points), 0..1
  size        x the traced size (1.0); aspect_mult x its height; lens_out m in front of the eye (0.020)

    blender -b -P tools/blender/glasses_build.py -- <spec.json>
      -> assets/wardrobe/eyes/glasses_<id>.glb, assets/wardrobe/eyes/src/glasses_<id>.blend (with the head)
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EYES = os.path.join(ROOT, "assets", "wardrobe", "eyes")
BODY = os.path.join(ROOT, "assets", "pilots", "set4", "master_cap.glb")
CLEAR = 0.006  # m: an arm off the head

spec_path = sys.argv[sys.argv.index("--") + 1]
SP = json.load(open(spec_path))
ID = os.path.splitext(os.path.basename(spec_path))[0]
TR = SP["trace"]
STYLE = SP.get("style", "wire")


def lin(h):  # sRGB hex -> linear rgb
    c = [int(h.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]


def gl2bl(v):  # glTF (y up, z front) -> Blender (z up, -y front)
    return Vector((v[0], -v[2], v[1]))


def link(name, me):
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def tube(name, pts, r, cyclic=False):
    """A round tube along glTF points."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 2
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        q = gl2bl(p)
        sp.points[i].co = (q.x, q.y, q.z, 1.0)
    sp.use_cyclic_u = cyclic
    return link(name, cu)


def bar(name, pts, a, b):
    """A rectangular bar along glTF points: a half its width across (sideways of the path), b half its height; the
    section carried along without twisting (rotation-minimising)."""
    bm = bmesh.new()
    pts = [Vector(p) for p in pts]
    ts = [(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(len(pts))]
    up = Vector((0, 1, 0)) if abs(ts[0].y) < 0.9 else Vector((0, 0, 1))
    n = (up - ts[0] * up.dot(ts[0])).normalized()
    rings = []
    for i, p in enumerate(pts):
        if i:
            n = Quaternion(ts[i - 1].cross(ts[i]).normalized(), ts[i - 1].angle(ts[i])) @ n if ts[i - 1].cross(ts[i]).length > 1e-6 else n
        side = ts[i].cross(n).normalized()
        rings.append([bm.verts.new(gl2bl(p + side * sa * a + n * sb * b)) for sa, sb in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new([r0[k], r0[(k + 1) % 4], r1[(k + 1) % 4], r1[k]])
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    return link(name, me)


def block(name, centre, size):
    """A box (glTF centre, size across / up / along z)."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=gl2bl(centre))
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(scale=True)
    bev = ob.modifiers.new("b", "BEVEL")
    bev.width = min(size) * 0.18
    bev.segments = 2
    return ob


bpy.ops.wm.read_factory_settings(use_empty=True)
fp = json.load(open(os.path.join(EYES, "face_points.json")))["master_"]
bpy.ops.import_scene.gltf(filepath=BODY)
body = max((o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("hair")), key=lambda o: len(o.data.vertices))
dg = bpy.context.evaluated_depsgraph_get()
bvh = BVHTree.FromObject(body, dg)
bmw, bmi = body.matrix_world, body.matrix_world.inverted()


def head_x(y, z):
    best = 0.0
    for s in (1, -1):
        o = bmi @ gl2bl((0.4 * s, y, z))
        d = (bmi.to_3x3() @ gl2bl((-s, 0, 0))).normalized()
        h = bvh.ray_cast(o, d, 1.0)
        if h[0] is not None:
            best = max(best, abs((bmw @ h[0]).x))
    return best


bridge_pt = Vector(fp["bridge"])
eyes = {"l": Vector(fp["eye_l"]), "r": Vector(fp["eye_r"])}
eye_y = (eyes["l"].y + eyes["r"].y) / 2 + SP.get("raise", 0.0)
spread = eyes["l"].x - eyes["r"].x
W = spread / (TR["gap"] + 2) * SP.get("size", 1.0)  # (a lens's half-width: the traced gap between them on her eyes)
H = W * TR["aspect"] * SP.get("aspect_mult", 1.0)
z_lens = fp["eye_front"] + SP.get("lens_out", 0.020)
RIM = {k: v * W * SP.get("rim_mult", 1.0) for k, v in TR["rim"].items()}
WIRE = SP.get("wire", 0.0025)
DEPTH = SP.get("depth", 0.006)
out_pts = [Vector(p) for p in TR["outline"]]


def lens_pts(side, s):
    c = Vector((eyes[side].x, eye_y))
    return [Vector((c.x + s * u * W, c.y + v * H)) for u, v in out_pts]


def rim_width(u, v):
    du, dv = u * u, v * v
    t = du + dv or 1.0
    return ((RIM["outer"] if u > 0 else RIM["inner"]) * du + (RIM["top"] if v > 0 else RIM["bottom"]) * dv) / t


def ring(name, side, s, brow=False):
    """A flat plastic rim round the lens: the lens's outline inside, out by the traced widths, DEPTH deep. brow: only
    where the traced band is thick (a browline's plastic top; the thin rest is its wire)."""
    pts = lens_pts(side, s)
    c = Vector((eyes[side].x, eye_y))
    bm = bmesh.new()
    n = len(pts)
    loops = []
    for i, p in enumerate(pts):
        t = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        nrm = Vector((t.y, -t.x))
        if nrm.dot(p - c) < 0:
            nrm = -nrm
        u, v = out_pts[i]
        lo = p - nrm * 0.0012  # (a lip over the lens's edge)
        if "outer" in TR:  # (the traced silhouette: cat-eye wings and all)
            ou, ov = TR["outer"][i]
            wing = SP.get("wing", 0.0) * max(0.0, ou) * max(0.0, ov)  # (the upper-outer corner pulled further out)
            ou, ov = u + (ou - u) * (1 + wing * 2.5), v + (ov - v) * (1 + wing * 2.5)
            hi = Vector((c.x + s * ou * W * SP.get("rim_mult", 1.0) + s * u * W * (1 - SP.get("rim_mult", 1.0)), c.y + ov * H * SP.get("rim_mult", 1.0) + v * H * (1 - SP.get("rim_mult", 1.0))))
        else:
            hi = p + nrm * rim_width(u, v)
        if brow and u > 0.5 and v > SP.get("brow_to", 9.0):  # (the brow carried down the outer side this far)
            hi2 = p + nrm * SP.get("brow_side", 0.12) * W
            if (hi2 - p).length > (hi - p).length:
                hi = hi2
        zf, zb = z_lens + DEPTH * 0.5, z_lens - DEPTH * 0.5
        loops.append([bm.verts.new(gl2bl((q.x, q.y, z))) for q, z in ((lo, zf), (hi, zf), (hi, zb), (lo, zb))])
    keep = [True] * n
    if brow:
        thick = [math.hypot(*TR["outer"][i]) - math.hypot(*out_pts[i]) for i in range(n)]
        keep = [t > SP.get("brow_min", 0.12) or (out_pts[i][0] > 0.5 and out_pts[i][1] > SP.get("brow_to", 9.0)) for i, t in enumerate(thick)]
    for i in range(n):
        if not (keep[i] and keep[(i + 1) % n]):
            continue
        a_, b_ = loops[i], loops[(i + 1) % n]
        for k in range(4):
            bm.faces.new([a_[k], b_[k], b_[(k + 1) % 4], a_[(k + 1) % 4]])
    for i in range(n):  # (the brow's cut ends capped)
        if keep[i] and (not keep[i - 1] or not keep[(i + 1) % n]):
            bm.faces.new(loops[i])
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(name, me)


frame_parts, metal_parts, lenses = [], [], []
PLASTIC = STYLE in ("plastic", "browline")  # (browline: plastic brows over a wire rim, its bridge wire too)
for side, s in (("l", 1), ("r", -1)):
    pts = lens_pts(side, s)
    if STYLE == "wire":
        frame_parts.append(tube("rim_" + side, [(p.x, p.y, z_lens) for p in pts], WIRE, cyclic=True))
        k = 0.985
    elif STYLE == "browline":
        metal_parts.append(tube("wire_" + side, [(p.x, p.y, z_lens) for p in pts], WIRE, cyclic=True))
        frame_parts.append(ring("brow_" + side, side, s, brow=True))
        k = 0.985
    else:
        frame_parts.append(ring("rim_" + side, side, s))
        k = 1.0
    me = bpy.data.meshes.new("lens_" + side)
    bm = bmesh.new()
    c = Vector((eyes[side].x, eye_y))
    vs = [bm.verts.new(gl2bl((c.x + (p.x - c.x) * k, c.y + (p.y - c.y) * k, z_lens))) for p in pts]
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    lenses.append(link("lens_" + side, me))

# the bridge, at the traced height between the lenses' inner edges
br = TR.get("bridge") or {"top": 0.3, "bottom": 0.15}
if "bridge_v" in SP:  # (the spec's own bridge height range, v of the lens: [top, bottom])
    br = {"top": SP["bridge_v"][0], "bottom": SP["bridge_v"][1]}
by_top, by_bot = eye_y + br["top"] * H, eye_y + br["bottom"] * H
# (an arch meets the rims ARCH_DROP of the lens's height below its crown, as the concepts draw it)
foot = (by_top + by_bot) / 2 - (SP.get("arch_drop", 0.3) * H if SP.get("bridge", "arch") == "arch" else 0.0)
inner = {side: min(lens_pts(side, s), key=lambda p, s=s: s * p.x + abs(p.y - foot) * 3) for side, s in (("l", 1), ("r", -1))}
xl, xr = inner["l"].x + 0.002, inner["r"].x - 0.002
if SP.get("bridge", "arch") == "arch":
    yb = (by_top + by_bot) / 2
    lift = (inner["l"].y + inner["r"].y) / 2
    pts = [((xr * (1 - t) + xl * t), lift + (yb - lift) * math.sin(math.pi * t), z_lens) for t in [i / 14 for i in range(15)]]
    if STYLE == "wire":
        frame_parts.append(tube("bridge", pts, WIRE))
    elif STYLE == "browline":
        metal_parts.append(tube("bridge", pts, WIRE))
    else:
        frame_parts.append(bar("bridge", pts, DEPTH * 0.5, max(0.002, (by_top - by_bot) * 0.5)))
else:
    yc = (by_top + by_bot) / 2
    frame_parts.append(bar("bridge", [(xr - 0.003, yc, z_lens), (xl + 0.003, yc, z_lens)], DEPTH * 0.5, max(0.002, (by_top - by_bot) * 0.5)))
if SP.get("top_bar"):
    tops = {side: max(lens_pts(side, s), key=lambda p, s=s: p.y - 0.6 * s * p.x) for side, s in (("l", 1), ("r", -1))}
    yt = max(tops["l"].y, tops["r"].y)
    frame_parts.append(tube("top_bar", [(tops["r"].x, yt, z_lens), (tops["l"].x, yt, z_lens)], WIRE))

# hinges / end pieces and the arms: level back to the ear's top, over it, hooked down behind
for side, s in (("l", 1), ("r", -1)):
    pts = lens_pts(side, s)
    hinge = max(pts, key=lambda p: s * p.x + 0.5 * (p.y - eye_y))
    if PLASTIC and "outer" in TR:  # (the end piece on the silhouette's outside, at the lens's upper half)
        c = Vector((eyes[side].x, eye_y))
        ring_out = [Vector((c.x + s * ou * W, c.y + ov * H)) for ou, ov in TR["outer"] if -0.1 < ov < 0.6]
        hinge = max(ring_out, key=lambda p: s * p.x)
    out = RIM["outer"] if PLASTIC else WIRE
    hx, hy = (abs(hinge.x) - 0.002, hinge.y) if (PLASTIC and "outer" in TR) else (abs(hinge.x) + out * 0.6, hinge.y)
    if PLASTIC:
        e = SP.get("end", [0.006, 0.010, DEPTH + 0.010])  # (the end piece: across, up, back)
        frame_parts.append(block("hinge_" + side, (s * hx, hy, z_lens - e[2] * 0.5 + DEPTH * 0.5), e))
    else:
        frame_parts.append(block("hinge_" + side, (s * hx, hy, z_lens - 0.003), (0.008, 0.009, 0.012)))
    ear = Vector(fp["ear_" + side])
    ear_top = ear.y
    for k in range(60):
        y = eye_y + 0.03 - k * 0.001
        if head_x(y, ear.z) > abs(ear.x) - 0.008:
            ear_top = y
            break
    th = SP.get("arm", [0.0018, 0.0035] if PLASTIC else None)
    arm_r = th[1] if th else WIRE
    arm_y = ear_top + arm_r + 0.002
    z0 = z_lens - 0.010
    path = []
    for i in range(19):
        t = i / 18
        z = z0 * (1 - t) + ear.z * t
        y = hy * (1 - t) + arm_y * t
        x = hx * (1 - t) + (abs(ear.x) + CLEAR) * t
        x = max(x, head_x(y, z) + CLEAR + (th[0] if th else WIRE))
        path.append(Vector((s * x, y, z)))
    last = path[-1]
    for k in range(1, 7):
        a = k / 6 * math.pi / 2
        path.append(last + Vector((-s * 0.006 * (1 - math.cos(a)), -0.03 * (1 - math.cos(a)) - 0.004 * k / 6, -0.016 * math.sin(a))))
    if th:
        frame_parts.append(bar("arm_" + side, path, th[0], th[1]))
    else:
        frame_parts.append(tube("arm_" + side, path, WIRE))

F = SP.get("frame", {})
mf = bpy.data.materials.new(ID + "_frame")
mf.use_nodes = True
b = mf.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (*lin(F.get("hex", "#202020")), 1)
b.inputs["Metallic"].default_value = 0.6 if F.get("metal", STYLE == "wire") else 0.0
b.inputs["Roughness"].default_value = F.get("rough", 0.35 if STYLE == "wire" else 0.45)
if F.get("tex"):
    tx = mf.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = bpy.data.images.load(os.path.join(ROOT, F["tex"]))
    mf.node_tree.links.new(tx.outputs["Color"], b.inputs["Base Color"])
MT = SP.get("metal_frame", {"hex": "#8D969C"})  # (a browline's wire)
mm = bpy.data.materials.new(ID + "_metal")
mm.use_nodes = True
b = mm.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (*lin(MT["hex"]), 1)
b.inputs["Metallic"].default_value = 0.7
b.inputs["Roughness"].default_value = 0.3
for p in frame_parts:
    p.data.materials.append(mf)
for p in metal_parts:
    p.data.materials.append(mm)
frame_parts += metal_parts
for ob in list(bpy.context.selected_objects):
    ob.select_set(False)
for p in frame_parts:
    p.select_set(True)
bpy.context.view_layer.objects.active = frame_parts[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
frame = bpy.context.view_layer.objects.active
frame.name = frame.data.name = ID + "_frame"
for p in frame.data.polygons:  # (round wire smooth, flat plastic flat)
    p.use_smooth = STYLE == "wire" or frame.data.materials[p.material_index] == mm
for ob in list(bpy.context.selected_objects):
    ob.select_set(False)
for p in lenses:
    p.select_set(True)
bpy.context.view_layer.objects.active = lenses[0]
bpy.ops.object.join()
lens = bpy.context.view_layer.objects.active
lens.name = lens.data.name = ID + "_lens"

L = SP.get("lens", {"hex": "#CFE6F5", "alpha": 0.12})
ml = bpy.data.materials.new(ID + "_lens")
ml.use_nodes = True
b = ml.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (*lin(L["hex"]), 1)
b.inputs["Roughness"].default_value = 0.05
if L.get("alpha", 1.0) < 1.0:
    b.inputs["Alpha"].default_value = L["alpha"]
    ml.surface_render_method = "BLENDED"
lens.data.materials.append(ml)

o = gl2bl(bridge_pt)
pair = [frame, lens]
for ob in pair:
    ob.data.transform(Matrix.Translation(-o))
    ob.location = o
os.makedirs(os.path.join(EYES, "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(EYES, "src", "glasses_%s.blend" % ID))
for ob in bpy.data.objects:
    ob.select_set(ob in pair)
for ob in pair:
    ob.location = (0, 0, 0)
bpy.ops.export_scene.gltf(filepath=os.path.join(EYES, "glasses_%s.glb" % ID), export_format="GLB", use_selection=True)
print("GLASSES", ID, STYLE, "half-width %.4f half-height %.4f" % (W, H), len(frame.data.polygons), "frame faces")
