"""THE HONOUR GUARD'S RIFLE (2026-11-06, the Developer: "You have a gun pack for the soldiers to shoot"): one rifle from the
Quaternius Ultimate Gun Pack (assets/quaternius/guns, CC0) made ready for the drill clips (tools/blender/drill_anims.py):
its six flat materials folded into one small painted atlas (one draw call a rifle; a soft top-lit tone per material,
no flat colours), its origin on the barrel line above the pistol grip, the muzzle along -Z, its top +Y (glTF: Godot's
own axes), LENGTH long.

    blender -b -P tools/blender/funeral_rifle.py  -> assets/iso/props/hand/drill_rifle.glb, drill_rifle.json {muzzle, butt}
"""
import json
import math
import os

import bpy
from mathutils import Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "quaternius", "guns", "AssaultRifle2_1.fbx")
OUT = os.path.join(ROOT, "assets", "iso", "props", "hand", "drill_rifle.glb")
LENGTH = 1.0  # m, on the pack's mannequin (the clips' skeleton): a pilot's scale brings it to about 0.8 m beside 1.44 m
GRIP_AT = 0.34  # of the length from the butt: the pistol grip
TONES = {"Main": (0.34, 0.36, 0.33), "MainDark": (0.24, 0.26, 0.24), "MainLight": (0.44, 0.46, 0.42),
         "DarkMetal": (0.29, 0.29, 0.28), "Metal": (0.5, 0.5, 0.49), "DarkWood": (0.38, 0.28, 0.2)}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC)
ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
xs = [v.co.x for v in me.vertices]
x0, x1 = min(xs), max(xs)


def spread(lo, hi):
    zz = [v.co.z for v in me.vertices if lo <= v.co.x <= hi]
    return (max(zz) - min(zz)) if zz else 0.0


# which end is the muzzle: the thin end
k = (x1 - x0) * 0.1
muzzle_sign = 1.0 if spread(x1 - k, x1) < spread(x0, x0 + k) else -1.0
zs = [v.co.z for v in me.vertices]
print("RIFLE x", x0, x1, "z", min(zs), max(zs), "muzzle", muzzle_sign)
L = x1 - x0
s = LENGTH / L
butt = x0 if muzzle_sign > 0 else x1
zc = min(zs) + (max(zs) - min(zs)) * 0.62  # (the barrel line's height)
# the muzzle along Blender +Y (glTF -Z, Godot -Z), the top +Z (Godot +Y)
M = Matrix.Scale(s, 4) @ Matrix.Rotation(math.radians(90.0 * muzzle_sign), 4, 'Z') @ Matrix.Translation((-(butt + muzzle_sign * L * GRIP_AT), 0, -zc))
me.transform(M)
me.update()
names = [m.name for m in me.materials]
N = len(names)
W, H = 16 * N, 16
px = [0.0] * (W * H * 4)
for i, n in enumerate(names):
    c = TONES.get(n, (0.2, 0.2, 0.2))
    for x in range(16):
        for y in range(16):
            t = 0.82 + 0.3 * (y / 15.0)
            o = (y * W + i * 16 + x) * 4
            px[o:o + 4] = [c[0] * t, c[1] * t, c[2] * t, 1.0]
img = bpy.data.images.new("drill_rifle_atlas", W, H)
img.colorspace_settings.name = 'sRGB'
img.pixels = px
img.pack()
uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UV")
zmin = min(v.co.z for v in me.vertices)
zmax = max(v.co.z for v in me.vertices)
for p in me.polygons:
    for li in p.loop_indices:
        z = me.vertices[me.loops[li].vertex_index].co.z
        uv.data[li].uv = ((p.material_index + 0.5) / N, 0.1 + 0.8 * (z - zmin) / max(zmax - zmin, 1e-4))
mat = bpy.data.materials.new("drill_rifle")
mat.use_nodes = True
b = mat.node_tree.nodes["Principled BSDF"]
tx = mat.node_tree.nodes.new("ShaderNodeTexImage")
tx.image = img
tx.interpolation = 'Closest'
mat.node_tree.links.new(tx.outputs[0], b.inputs[0])
b.inputs["Roughness"].default_value = 0.65
b.inputs["Metallic"].default_value = 0.0
me.materials.clear()
me.materials.append(mat)
for p in me.polygons:
    p.material_index = 0
ob.name = me.name = "drill_rifle"
ys = [v.co.y for v in me.vertices]
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_apply=True, export_animations=False)
meta = {"muzzle": [0.0, 0.0, -max(ys)], "butt": [0.0, 0.0, -min(ys)], "tris": sum(len(p.vertices) - 2 for p in me.polygons)}
with open(OUT.replace(".glb", ".json"), "w") as f:
    json.dump(meta, f, indent=1)
print("RIFLE", OUT, meta)
