"""Blender: assemble a baked BoZo preset (bake_preset.py) into one rigged GLB.

usage: blender -b --factory-startup --python tools/bozo/build_preset.py -- <baked dir> <out.glb> [<preview.png>]
Every piece is skinned to the same Unreal-style skeleton; the pieces are re-pointed at one
armature (the head's, which has the face bones too), the body regions the clothes cover are
deleted, and each piece gets one plain material with its baked texture.
"""
import bpy, json, math, os, sys

args = sys.argv[sys.argv.index("--") + 1:]
baked, out_glb = args[0], args[1]
preview = args[2] if len(args) > 2 else None
spec = json.load(open(os.path.join(baked, "parts.json")))

bpy.ops.wm.read_factory_settings(use_empty=True)
rig = None
meshes = []
for part in spec["parts"]:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=part["fbx"], use_custom_normals=True)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    if rig is None or len(arm.data.bones) > len(rig.data.bones):
        rig = arm
    img = bpy.data.images.load(part["texture"])
    mat = bpy.data.materials.new(part["outfit"].split("/")[-1])
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    # alpha through a Round node = glTF MASK (cutout); a plain link exports as BLEND and breaks depth sorting
    rnd = mat.node_tree.nodes.new("ShaderNodeMath")
    rnd.operation = "ROUND"
    mat.node_tree.links.new(tex.outputs["Alpha"], rnd.inputs[0])
    mat.node_tree.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.85
    mat.surface_render_method = "DITHERED"
    for o in new:
        if o.type != "MESH":
            continue
        if part["body"] and o.name.split(".")[0] in spec["hide_body"]:
            bpy.data.objects.remove(o)
            continue
        if part["outfit"].startswith("Eyes/"):
            # Unity's eye shader does its own iris placement; here the discs are wound facing into
            # the head and their UVs don't land on the iris, so flip them and project UVs flat from
            # the front onto the iris art (centre 1120,895 px of the 2048 map, ~8500 px per metre)
            o.data.flip_normals()
            uvl = o.data.uv_layers[0].data
            for poly in o.data.polygons:
                for li in poly.loop_indices:
                    co = o.matrix_world @ o.data.vertices[o.data.loops[li].vertex_index].co
                    side = 1 if co.x > 0 else -1
                    dx, dz = (co.x - side * 0.0425) * side, co.z - 1.635
                    uvl[li].uv = ((1120 + dx * 8500) / 2048, 1 - (895 - dz * 8500) / 2048)
        if part["outfit"].startswith("Head/"):
            # the head's eye-white shell sits in front of the iris discs; drop it (the iris map has its own white)
            import bmesh
            bm = bmesh.new(); bm.from_mesh(o.data); uvk = bm.loops.layers.uv[0]
            shell = [f for f in bm.faces if all(0.2 < l[uvk].uv.x < 0.26 and l[uvk].uv.y > 0.95 for l in f.loops)]
            bmesh.ops.delete(bm, geom=shell, context="FACES"); bm.to_mesh(o.data); bm.free()
        o.data.materials.clear()
        o.data.materials.append(mat)
        o["bozo_arm"] = arm.name
        meshes.append(o)

# one armature: re-point every mesh, then drop the spare rigs and empties
missing = set()
for o in meshes:
    for m in o.modifiers:
        if m.type == "ARMATURE":
            m.object = rig
    missing |= {g.name for g in o.vertex_groups} - {b.name for b in rig.data.bones}
    mw = o.matrix_world.copy()
    o.parent = rig
    o.matrix_world = mw
keep = set(meshes) | {rig}
top = rig
while top.parent:
    keep.add(top.parent)
    top = top.parent
for o in list(bpy.data.objects):
    if o not in keep:
        bpy.data.objects.remove(o)
print("rig", rig.name, "bones", len(rig.data.bones), "meshes", len(meshes),
      "tris", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes))
if missing:
    print("WARNING vertex groups with no bone:", sorted(missing)[:20])

bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", export_skins=True,
                          export_morph=True, export_animations=False, export_yup=True)
print("wrote", out_glb)

if preview:  # front / side / back turnaround, flat lit, for a quick look
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    scn.render.resolution_x, scn.render.resolution_y = 1500, 900
    scn.world = bpy.data.worlds.new("w")
    scn.world.use_nodes = True
    scn.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.55, 0.58, 1)
    scn.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.4
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    scn.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.3
    scn.collection.objects.link(cam)
    scn.camera = cam
    cam.location = (0, -6, 0.9)
    cam.rotation_euler = (math.radians(90), 0, 0)
    # three copies side by side: front, side, back
    for i, rot in enumerate((0, 90, 180)):
        if i == 0:
            r = rig
        else:
            r = rig.copy()
            scn.collection.objects.link(r)
            for o in meshes:
                c = o.copy()
                scn.collection.objects.link(c)
                c.parent = r
                for m in c.modifiers:
                    if m.type == "ARMATURE":
                        m.object = r
        from mathutils import Matrix
        top_obj = r if r.parent is None else r.parent
        if i:  # copies get their own parent-free world transform
            mw = r.matrix_world.copy()
            r.parent = None
            r.matrix_world = mw
            top_obj = r
        top_obj.matrix_world = Matrix.Translation(((i - 1) * 1.1, 0, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z") @ top_obj.matrix_world
    scn.render.filepath = preview
    bpy.ops.render.render(write_still=True)
    print("preview", preview)
