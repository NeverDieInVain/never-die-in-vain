"""The Grappler v5's fold shadow (the Developer 2026-11-14: the skin "still reads as just very plain pink"): ambient
occlusion baked from the full Meshy model (1.5M triangles, its sculpted folds and creases) onto the decimated mesh's own
UVs (models-inbox/grappler/horror/horror_<N>.blend, tools/blender/grappler_v5_prep.py), Cycles selected-to-active. The
result (white open, dark in the folds) goes into tools/grappler_v5_retexture.py's albedo.

  blender -b --python tools/blender/grappler_v5_ao.py -- [tris] [size] [out.png]
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import grappler_v5_prep as prep  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
TRIS = int(argv[0]) if argv else 15000
SIZE = int(argv[1]) if len(argv) > 1 else 2048
OUT = argv[2] if len(argv) > 2 else os.path.join(prep.MD, "horror_%d_ao.png" % TRIS)
AO_DIST = 1.2  # (m: the folds and the creases between the lobes, not the whole body's mass)
SAMPLES = 64


def main():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(prep.MD, "horror_%d.blend" % TRIS))
    low = bpy.data.objects["Horror"]
    low.name = "Low"
    hi = prep.load_full()
    hi.name = "High"
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
            try:
                prefs.compute_device_type = kind
                prefs.get_devices()
                if any(d.type == kind for d in prefs.devices):
                    for d in prefs.devices:
                        d.use = True
                    sc.cycles.device = "GPU"
                    print("BAKE on", kind)
                    break
            except TypeError:
                continue
    except Exception as e:  # (no GPU: the CPU)
        print("BAKE on CPU", e)
    sc.cycles.samples = SAMPLES
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.light_settings.distance = AO_DIST
    img = bpy.data.images.new("ao", SIZE, SIZE, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    mat = low.data.materials[0]
    nt = mat.node_tree
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    for n in nt.nodes:
        n.select = False
    tn.select = True
    nt.nodes.active = tn
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bk = sc.render.bake
    bk.use_selected_to_active = True
    bk.cage_extrusion = 0.25
    bk.max_ray_distance = 0.6
    bk.margin = 8
    for o in (hi, low):
        print("OBJ", o.name, o.visible_get(), o.select_get(), o.hide_render, o.type, [c.name for c in o.users_collection])
    bpy.ops.object.bake(type="AO")
    img.filepath_raw = OUT
    img.file_format = "PNG"
    img.save()
    print("AO ->", OUT)


main()
