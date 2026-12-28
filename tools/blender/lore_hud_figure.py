"""THE LORE HUD's damage figure (scripts/hud_lore.gd, scripts/damage_holo.gd; the Developer 2026-12-09: "redraw as a static TSF
model"): the Gekishin standing in its rest pose, seen straight on through an orthographic camera, drawn as line art alone
(Freestyle: silhouette, borders, creases) on a transparent ground, then cut into one image per damage part so the HUD can tint
each by its state.

Run: blender -b art-inbox/kagerou/sketchy/rig/f4_excalibur_rig.blend -P tools/blender/lore_hud_figure.py
Out: assets/hud/lore_figure/<part>.png (white lines, alpha; head torso l_arm r_arm l_leg r_leg l_jump r_jump) and parts.json
     (the image size and each part's box in it, for the call-out's marks). The machine's left (its ".L" bones) is on the
     image's right, as seen from the front.
"""
import json
import os

import bpy
import numpy as np
from mathutils import Quaternion, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "hud", "lore_figure")
os.makedirs(OUT, exist_ok=True)
W, H = 480, 524  # 2x the HUD's box (DamageHolo.LORE_BOX 240 x 262): drawn down to it, the lines anti-aliased
LINE_PX = 1.9

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name.endswith("_excalibur_rig"))
rig.animation_data_clear() if rig.animation_data else None
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.location, pb.rotation_quaternion, pb.scale = Vector(), Quaternion(), Vector((1, 1, 1))
bpy.context.view_layer.update()


def part_of(o):
    b = o.parent_bone or ""
    if not b and o.parent is not None and o.parent.type != "ARMATURE":
        return part_of(o.parent)
    side = "l" if b.endswith(".L") else "r"
    base = b.split(".")[0]
    if base in ("unit_mount", "unit"):
        return side + "_jump"
    if base in ("spine", "clavicle", "pelvis"):
        return "torso"
    if base == "head":
        return "head"
    if base in ("upper_arm", "forearm", "hand") or base.startswith("finger"):
        return side + "_arm"
    if base in ("thigh", "shin", "foot", "toe"):
        return side + "_leg"
    return None


PARTS = ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]
meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get()]
part = {}
for o in meshes:
    pn = part_of(o)
    if pn is None:
        o.hide_render = True
    else:
        part[o.name] = pn
print("LOREFIG parts:", {p: sum(1 for v in part.values() if v == p) for p in PARTS}, "unplaced:", [o.name for o in meshes if o.name not in part][:20])

# The machine's bounds (evaluated, rest pose) and the camera straight on to its front (the model faces -Y).
lo = Vector((1e9, 1e9, 1e9))
hi = -lo
dg = bpy.context.evaluated_depsgraph_get()
for o in meshes:
    if o.name not in part:
        continue
    for c in o.evaluated_get(dg).bound_box:
        wc = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, wc))
        hi = Vector(map(max, hi, wc))
mid = (lo + hi) * 0.5
sc = bpy.context.scene
for o in list(sc.objects):
    if o.type in ("CAMERA", "LIGHT"):
        o.hide_render = True
cd = bpy.data.cameras.new("lorefig_cam")
cd.type = "ORTHO"
ht = hi.z - lo.z
wd = hi.x - lo.x
cd.ortho_scale = max(ht * 1.04, wd * 1.04 * H / W)  # (ortho_scale spans the longer side: the height here)
cam = bpy.data.objects.new("lorefig_cam", cd)
sc.collection.objects.link(cam)
cam.location = (mid.x, lo.y - 50.0, mid.z)
cam.rotation_euler = (1.5707963, 0.0, 0.0)  # looking +Y, at the front
cd.clip_end = 200.0
sc.camera = cam
r = sc.render
r.resolution_x, r.resolution_y, r.resolution_percentage = W, H, 100
r.film_transparent = True
r.image_settings.file_format = "PNG"
r.image_settings.color_mode = "RGBA"


def render(path):
    r.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path, check_existing=False)
    a = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)[::-1]
    bpy.data.images.remove(img)
    return a


# 1. The id map: each part a flat colour (Workbench, flat lighting, object colour, no anti-aliasing).
ID = {p: ((i + 1) * 0.11, 0.5, 0.0) for i, p in enumerate(PARTS)}
r.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "FLAT"
sc.display.shading.color_type = "OBJECT"
sc.display.render_aa = "OFF"
sc.view_settings.view_transform = "Standard"
for o in meshes:
    if o.name in part:
        o.color = (*ID[part[o.name]], 1.0)
idm = render(os.path.join(OUT, "_id.png"))

# 2. The lines: Freestyle over a holdout (the faces themselves leave nothing), white.
r.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
hold = bpy.data.materials.new("lorefig_hold")
hold.use_nodes = True
nt = hold.node_tree
nt.nodes.clear()
ho = nt.nodes.new("ShaderNodeHoldout")
mo = nt.nodes.new("ShaderNodeOutputMaterial")
nt.links.new(ho.outputs[0], mo.inputs["Surface"])
vl = sc.view_layers[0]
vl.material_override = hold
r.use_freestyle = True
r.line_thickness_mode = "ABSOLUTE"
r.line_thickness = LINE_PX
vl.use_freestyle = True
fs = vl.freestyle_settings
for ls in list(fs.linesets):
    fs.linesets.remove(ls)
ls = fs.linesets.new("lorefig")
ls.select_by_visibility = True
ls.visibility = "VISIBLE"
ls.select_by_edge_types = True
ls.select_silhouette = True
ls.select_border = True
ls.select_crease = True
ls.select_contour = True
fs.crease_angle = 2.4  # (radians: ~137 deg, the armour's hard edges)
lst = ls.linestyle
lst.color = (1.0, 1.0, 1.0)
lst.thickness = LINE_PX
lst.alpha = 1.0
lines = render(os.path.join(OUT, "_lines.png"))

# 3. Each line pixel to the part under or nearest it (the id map spread a few pixels out: the silhouette's lines lie on its edge).
key = np.full((H, W), -1, dtype=np.int32)
for i, p in enumerate(PARTS):
    enc = 1.055 * ID[p][0] ** (1.0 / 2.4) - 0.055  # (the saved image is sRGB-encoded)
    m = (idm[..., 3] > 0.5) & (np.abs(idm[..., 0] - enc) < 0.02)
    key[m] = i
for _ in range(8):
    k2 = key.copy()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        sh = np.roll(np.roll(key, dy, 0), dx, 1)
        fill = (k2 < 0) & (sh >= 0)
        k2[fill] = sh[fill]
    key = k2
la = lines[..., 3]
print("LOREFIG lines alpha sum", float(la.sum()), "id R values", sorted(set(np.round(idm[idm[..., 3] > 0.5][:, 0], 3).tolist()))[:12])
boxes = {}
for i, p in enumerate(PARTS):
    m = (key == i) & (la > 0.02)
    out = np.zeros((H, W, 4), dtype=np.float32)
    out[..., 0:3] = 1.0
    out[..., 3] = np.where(m, la, 0.0)
    img = bpy.data.images.new("lorefig_" + p, W, H, alpha=True)
    img.pixels = out[::-1].ravel()
    img.filepath_raw = os.path.join(OUT, p + ".png")
    img.file_format = "PNG"
    img.save()
    ys, xs = np.nonzero(key == i)
    if xs.size:
        boxes[p] = [int(xs.min()), int(ys.min()), int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1)]
    print("LOREFIG", p, "line px", int(m.sum()), "box", boxes.get(p))
with open(os.path.join(OUT, "parts.json"), "w") as fh:
    json.dump({"size": [W, H], "boxes": boxes}, fh, indent=1)
for f in ("_id.png", "_lines.png"):
    print("LOREFIG kept", f)
