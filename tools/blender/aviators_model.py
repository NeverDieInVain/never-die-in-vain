"""THE AVIATORS, MODELLED (2026-11-04, the Developer: "meshy is butchering these models... ask GPT for new concept art,
something simple", then "can you try yourself?"): the simplified chunky pair of the GPT sheet
(docs/gpt/images/bald-head-aviators-simple-sheet-20261104084334.png) built here in Blender round the reference face
(master_, assets/wardrobe/eyes/face_points.json), the way the glasses blueprint was:

  * two teardrop rims of pencil-thick gold tube (TUBE), the lens plane LENS_OUT in front of the eye's surface;
  * flat lenses filling them, G-15 green-grey (#35463E), a little see-through;
  * ONE straight top bar between the rims' tops, a separate nose bridge arched below it, a box hinge at each outer top;
  * straight arms back from the hinges, kept CLEAR off the head all the way, over the ear and hooked down behind it;
  * gold #C9A84A (GPT's classic aviator gold); the ORIGIN at the bridge, worn by Set4Hat.wear_eyes like every pair.

    blender -b -P tools/blender/aviators_model.py   -> assets/wardrobe/eyes/glasses_aviators.glb,
                                                       assets/wardrobe/eyes/src/glasses_aviators.blend (with the head)
"""
import json
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EYES = os.path.join(ROOT, "assets", "wardrobe", "eyes")
BODY = os.path.join(ROOT, "assets", "pilots", "set4", "master_cap.glb")
LENS_OUT = 0.020   # m: the lens plane in front of the eye's surface
RIM_W = 0.052      # m: a lens's half-width
RIM_TOP = 0.036    # m: its top above the eye
RIM_BOT = 0.048    # m: its lowest point below the eye (the teardrop's drop, toward the nose)
TUBE = 0.0041      # m: the frame tube's radius (2026-11-04 the Developer: 25% thinner than the first 0.0055)
CLEAR = 0.006      # m: an arm off the head
GOLD = "#C9A84A"
LENS = "#0B0C0D"  # (the Developer: "add black lenses (flat probably fine)": flat, opaque)
LENS_ALPHA = 1.0
WITH_LENSES = True
GOLD_TEX = os.path.join(EYES, "aviators_gold.png")  # (GPT brushed gold, docs/gpt/images/gold-frame-texture-*, toned to GOLD, 256 px)


def lin(h):  # sRGB hex -> linear rgb
    c = [int(h.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]


def gl2bl(v):  # glTF (y up, z front) -> Blender (z up, -y front)
    return Vector((v[0], -v[2], v[1]))


def tube(name, pts, cyclic=False, r=TUBE):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 2
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p.x, p.y, p.z, 1.0)
    sp.use_cyclic_u = cyclic
    ob = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# the lens outline (her left lens; u out toward the temple, v up, in rim half-sizes): the aviator teardrop, a nearly
# straight top, a round outside, the bottom dropping deepest a little in from the middle and sweeping up to the nose
OUTLINE = [(-0.86, 0.82), (-0.30, 0.95), (0.35, 0.94), (0.78, 0.80), (0.98, 0.48), (1.02, 0.02), (0.88, -0.45),
           (0.58, -0.80), (0.18, -0.98), (-0.25, -0.97), (-0.62, -0.72), (-0.88, -0.30), (-0.97, 0.25)]


def teardrop(cx, cy, s, per=6):
    """An aviator lens round (cx, cy), s = +1 her left, -1 her right: OUTLINE, closed Catmull-Rom smoothed."""
    n = len(OUTLINE)
    out = []
    for i in range(n):
        p0, p1, p2, p3 = (Vector(OUTLINE[(i + k) % n]) for k in (-1, 0, 1, 2))
        for j in range(per):
            t = j / per
            q = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                       + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)
            out.append((cx + s * q.x * RIM_W, cy + q.y * (RIM_TOP if q.y > 0 else RIM_BOT)))
    return out


bpy.ops.wm.read_factory_settings(use_empty=True)
fp = json.load(open(os.path.join(EYES, "face_points.json")))["master_"]
bpy.ops.import_scene.gltf(filepath=BODY)
ref = list(bpy.data.objects)
body = max((o for o in ref if o.type == "MESH" and not o.name.startswith("hair")), key=lambda o: len(o.data.vertices))
dg = bpy.context.evaluated_depsgraph_get()
bvh = BVHTree.FromObject(body, dg)
bmw, bmi = body.matrix_world, body.matrix_world.inverted()

bridge = Vector(fp["bridge"])
z_lens = fp["eye_front"] + LENS_OUT
eyes = {"l": Vector(fp["eye_l"]), "r": Vector(fp["eye_r"])}
eye_y = (eyes["l"].y + eyes["r"].y) / 2
parts, rims = [], {}
for side, s in (("l", 1), ("r", -1)):
    ol = teardrop(eyes[side].x, eye_y, s)
    rims[side] = ol
    parts.append(tube("rim_" + side, [gl2bl((x, y, z_lens)) for x, y in ol], cyclic=True))
    if not WITH_LENSES:
        continue
    me = bpy.data.meshes.new("lens_" + side)
    bm = bmesh.new()
    c = Vector((eyes[side].x, eye_y))
    vs = [bm.verts.new(gl2bl((c.x + (x - c.x) * 0.98, c.y + (y - c.y) * 0.98, z_lens))) for x, y in ol]
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    lo = bpy.data.objects.new("lens_" + side, me)
    bpy.context.scene.collection.objects.link(lo)
    parts.append(lo)

# the top bar: straight across between the rims' inner tops, a little above them
inner_top = {side: max(rims[side], key=lambda p, s=s: p[1] - 0.6 * s * p[0]) for side, s in (("l", 1), ("r", -1))}
bar_y = max(inner_top["l"][1], inner_top["r"][1]) + TUBE * 0.6
bar = [gl2bl((inner_top["r"][0] - 0.004, bar_y, z_lens)), gl2bl((inner_top["l"][0] + 0.004, bar_y, z_lens))]
parts.append(tube("top_bar", bar))
# the nose bridge: an arch between the rims' inner sides, well below the bar (an open gap between them)
def inner_at(side, s, y):
    return min((p for p in rims[side] if abs(p[1] - y) < 0.006), key=lambda p: s * p[0])
nb_y = eye_y + RIM_TOP * 0.25
il, ir = inner_at("l", 1, nb_y), inner_at("r", -1, nb_y)
arch = [gl2bl((ir[0] * (1 - t) + il[0] * t, nb_y + 0.009 * math.sin(math.pi * t), z_lens + 0.002 * math.sin(math.pi * t)))
        for t in [i / 12 for i in range(13)]]
parts.append(tube("nose_bridge", arch))


def head_x(y, z):
    """The head's half-width at this height and depth (rays in from both sides), or 0."""
    best = 0.0
    for s in (1, -1):
        o = bmi @ gl2bl((0.4 * s, y, z))
        d = (bmi.to_3x3() @ gl2bl((-s, 0, 0))).normalized()
        h = bvh.ray_cast(o, d, 1.0)
        if h[0] is not None:
            best = max(best, abs((bmw @ h[0]).x))
    return best


# hinges and arms
for side, s in (("l", 1), ("r", -1)):
    hinge = max(rims[side], key=lambda p: s * p[0] + 0.5 * p[1])
    hx, hy = abs(hinge[0]) + TUBE * 0.5, hinge[1]
    bpy.ops.mesh.primitive_cube_add(size=1, location=gl2bl((s * hx, hy, z_lens - 0.004)))
    hb = bpy.context.active_object
    hb.name = "hinge_" + side
    hb.scale = (0.014, 0.020, 0.015)  # (Blender: across, along (back), up)
    bpy.ops.object.transform_apply(scale=True)
    bev = hb.modifiers.new("b", "BEVEL")
    bev.width = 0.002
    bev.segments = 2
    parts.append(hb)
    ear = Vector(fp["ear_" + side])
    # the ear's top: the highest height at the ear's depth where the head still reaches out to the ear
    ear_top = ear.y
    for k in range(60):
        y = eye_y + 0.03 - k * 0.001
        if head_x(y, ear.z) > abs(ear.x) - 0.008:
            ear_top = y
            break
    arm_y = ear_top + TUBE + 0.002  # (resting on it)
    print("EAR", side, "top %.4f (ear point %.4f, hinge %.4f)" % (ear_top, ear.y, hy))
    pts = []
    n = 18
    z0 = z_lens - 0.012
    for i in range(n + 1):
        t = i / n
        z = z0 * (1 - t) + ear.z * t
        y = hy * (1 - t) + arm_y * t
        x = hx * (1 - t) + (abs(ear.x) + CLEAR) * t
        x = max(x, head_x(y, z) + CLEAR + TUBE)
        pts.append(gl2bl((s * x, y, z)))
    last = pts[-1]
    # behind the ear: a short thick hook, down and in
    for k in range(1, 7):
        a = k / 6 * math.pi / 2
        pts.append(last + Vector((-s * 0.006 * (1 - math.cos(a)), 0.016 * math.sin(a), -0.03 * (1 - math.cos(a)) - 0.004 * k / 6)))
    parts.append(tube("arm_" + side, pts))

# one mesh per material: the frame, the lenses
for ob in bpy.context.selected_objects:
    ob.select_set(False)
frame_parts = [p for p in parts if not p.name.startswith("lens")]
lenses = [p for p in parts if p.name.startswith("lens")]
for p in frame_parts:
    p.select_set(True)
bpy.context.view_layer.objects.active = frame_parts[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
frame = bpy.context.view_layer.objects.active
frame.name = frame.data.name = "aviators_frame"
lens = None
if lenses:
    for ob in bpy.context.selected_objects:
        ob.select_set(False)
    for p in lenses:
        p.select_set(True)
    bpy.context.view_layer.objects.active = lenses[0]
    bpy.ops.object.join()
    lens = bpy.context.view_layer.objects.active
    lens.name = lens.data.name = "aviators_lens"

mf = bpy.data.materials.new("gold")
mf.use_nodes = True
b = mf.node_tree.nodes["Principled BSDF"]
tx = mf.node_tree.nodes.new("ShaderNodeTexImage")
tx.image = bpy.data.images.load(GOLD_TEX)
mf.node_tree.links.new(tx.outputs["Color"], b.inputs["Base Color"])
b.inputs["Metallic"].default_value = 0.6
b.inputs["Roughness"].default_value = 0.35
frame.data.materials.append(mf)
ml = bpy.data.materials.new("lens_g15")
ml.use_nodes = True
b = ml.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (*lin(LENS), 1)
b.inputs["Roughness"].default_value = 0.15
if LENS_ALPHA < 1.0:
    b.inputs["Alpha"].default_value = LENS_ALPHA
    ml.surface_render_method = "BLENDED"
if lens:
    lens.data.materials.append(ml)
for p in frame.data.polygons:
    p.use_smooth = True

# origin at the bridge point
o = gl2bl(bridge)
pair = [ob for ob in (frame, lens) if ob]
for ob in pair:
    ob.data.transform(Matrix.Translation(-o))
    ob.location = o
os.makedirs(os.path.join(EYES, "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(EYES, "src", "glasses_aviators.blend"))
for ob in bpy.data.objects:
    ob.select_set(ob in pair)
for ob in pair:
    ob.location = (0, 0, 0)
bpy.ops.export_scene.gltf(filepath=os.path.join(EYES, "glasses_aviators.glb"), export_format="GLB", use_selection=True)
print("UV", [u.name for u in frame.data.uv_layers])
print("AVIATORS", len(frame.data.polygons), "frame faces,", len(lens.data.polygons) if lens else 0, "lens faces; lens plane z %.4f" % z_lens)
