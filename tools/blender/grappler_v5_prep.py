"""The Grappler v5 source (the Developer 2026-11-14: their GPT-simplified Meshy model, "Pale Horned Horror",
models-inbox/grappler/horror: the chest's tangle of cables gone, claws posed high) decimated for a texture try ("textures
first lets see what you can do"): imported, centred, scaled so the head's crown (the pale top; the raised claws are
taller) stands at 16.7 m as v3/v4, decimated to N triangles keeping Meshy's own UVs, saved as horror_<N>.blend beside the
source, and dumped (per triangle corner: position, uv, the texture's darkness) for tools/grappler_v5_retexture.py.

  blender -b --python tools/blender/grappler_v5_prep.py -- [tris] [dump dir]
"""
import os
import sys

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MD = os.path.join(ROOT, "models-inbox", "grappler", "horror")
SUB = os.path.join(MD, "Meshy_AI_Pale_Horned_Horror_20261114_texture_fbx")
FBX = os.path.join(SUB, "Meshy_AI_Pale_Horned_Horror_20261114_texture.fbx")
TEX = os.path.join(SUB, "Meshy_AI_Pale_Horned_Horror_20261114_texture.png")
CROWN = 16.7
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
TRIS = int(argv[0]) if argv else 15000
DUMP = argv[1] if len(argv) > 1 else os.path.join(MD, "dump_%d" % TRIS)


def tex_lum():
    img = bpy.data.images.load(TEX, check_existing=True)
    W, H = img.size
    px = np.empty(W * H * 4, np.float32)
    img.pixels.foreach_get(px)
    im = px.reshape(H, W, 4)
    return 0.3 * im[..., 0] + 0.59 * im[..., 1] + 0.11 * im[..., 2], W, H


def load_full():
    """The full Meshy model imported, centred, its crown at CROWN (the object, named Horror)."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.fbx(filepath=FBX)
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH" and o not in before][0]
    ob.name = "Horror"
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    lum, W, H = tex_lum()
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    nl = len(me.loops)
    uv = np.empty(nl * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lv = np.empty(nl, np.int32)
    me.loops.foreach_get("vertex_index", lv)
    lx = np.clip((uv[:, 0] % 1.0 * W).astype(int), 0, W - 1)
    ly = np.clip((uv[:, 1] % 1.0 * H).astype(int), 0, H - 1)
    vl = np.bincount(lv, lum[ly, lx], n) / np.maximum(np.bincount(lv, None, n), 1)
    pale = vl > 0.3
    z0 = co[:, 2].min()
    s = CROWN / (co[pale, 2].max() - z0)
    off = np.array([(co[:, 0].min() + co[:, 0].max()) / 2, (co[:, 1].min() + co[:, 1].max()) / 2, z0])
    co = (co - off) * s
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    print("SCALE %.3f dims %s" % (s, co.max(0) - co.min(0)))
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = load_full()
    tot = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    m = ob.modifiers.new("dec", "DECIMATE")
    m.ratio = TRIS / tot
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="dec")
    m = ob.modifiers.new("tri", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier="tri")
    me = ob.data
    print("TRIS", len(me.polygons))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(MD, "horror_%d.blend" % TRIS))
    # the dump: per triangle corner
    nl = len(me.loops)
    lv = np.empty(nl, np.int32)
    me.loops.foreach_get("vertex_index", lv)
    uv = np.empty(nl * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    os.makedirs(DUMP, exist_ok=True)
    co[lv].astype("<f4").tofile(os.path.join(DUMP, "pos.bin"))  # (Blender frame, z up)
    uv.astype("<f4").tofile(os.path.join(DUMP, "uv.bin"))
    print("DUMP", DUMP, nl // 3, "tris")


if __name__ == "__main__":
    main()
