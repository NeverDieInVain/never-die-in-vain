"""Every texture of a rigged pilot re-laid with room round each UV island (2026-11-01, the Developer, of the zoomed-out
specks: "I think it needs it all over"). Meshy packs its textures as a jigsaw of small islands edge to edge (hair beside
skin beside jeans), so at lobby zoom the small mipmaps average one island's colour into the next: specks in the hair,
light lines on the arms. pilot_hair_texfix.py fixed the hair alone.

Per mesh: a new UV map, the same islands repacked with a margin (never rotated, so the tangent-space normal map stays
true), then each of its textures (colour, normal, metal/rough) baked across from the old UVs into the new layout by
Cycles (an emission bake: the values copied as they are), the margins filled outward from each island (EXTEND) so every
island is ringed by its own colour. The old UVs go; the model, bones and weights are untouched.

    blender -b -P tools/blender/pilot_texture_pad.py -- <pilot .glb> <out .glb>
"""
import sys
import bpy

MARGIN = 0.006   # UV space between islands (about 12 texels at 2048)
BAKE_FILL = 64   # texels each island's edge colour is pushed out into the gaps

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 1
sc.render.bake.margin = BAKE_FILL
sc.render.bake.margin_type = "EXTEND"
sc.render.bake.use_clear = True

meshes = [o for o in bpy.data.objects if o.type == "MESH"]
done = {}  # (material, image) -> baked image (materials shared between meshes bake once)
for ob in meshes:
    me = ob.data
    old = me.uv_layers.active
    old_name = old.name
    new = me.uv_layers.new(name="padded")
    me.uv_layers.active = new
    for o in bpy.data.objects:
        o.select_set(o is ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=False, margin_method="FRACTION", margin=MARGIN)
    bpy.ops.object.mode_set(mode="OBJECT")
    for mat in me.materials:
        if mat is None or not mat.use_nodes:
            continue
        nt = mat.node_tree
        outn = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
        surf = outn.inputs["Surface"].links[0].from_socket if outn.inputs["Surface"].links else None
        uvn = nt.nodes.new("ShaderNodeUVMap")
        uvn.uv_map = old_name
        em = nt.nodes.new("ShaderNodeEmission")
        tgt = nt.nodes.new("ShaderNodeTexImage")
        texs = [n for n in nt.nodes if n.type == "TEX_IMAGE" and n is not tgt and n.image is not None]
        for tn in texs:
            key = (mat.name, tn.image.name)
            if key not in done:
                w, h = tn.image.size
                img = bpy.data.images.new(tn.image.name + "_pad", w, h, float_buffer=False)
                img.colorspace_settings.name = tn.image.colorspace_settings.name
                old_vec = tn.inputs["Vector"].links[0].from_socket if tn.inputs["Vector"].links else None
                nt.links.new(uvn.outputs["UV"], tn.inputs["Vector"])
                nt.links.new(tn.outputs["Color"], em.inputs["Color"])
                nt.links.new(em.outputs["Emission"], outn.inputs["Surface"])
                tgt.image = img
                nt.nodes.active = tgt
                tgt.select = True
                bpy.ops.object.bake(type="EMIT", uv_layer="padded", margin=BAKE_FILL, margin_type="EXTEND")
                img.pack()
                for l in list(tn.inputs["Vector"].links):
                    nt.links.remove(l)
                if old_vec is not None:
                    nt.links.new(old_vec, tn.inputs["Vector"])
                done[key] = img
                print("BAKED %s / %s -> %s (%dx%d)" % (ob.name, tn.image.name, img.name, w, h))
        if surf is not None:
            nt.links.new(surf, outn.inputs["Surface"])
        for n in (uvn, em, tgt):
            nt.nodes.remove(n)
        for tn in texs:
            tn.image = done[(mat.name, tn.image.name)]
    me.uv_layers.remove(me.uv_layers[old_name])
    me.uv_layers["padded"].name = old_name
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
