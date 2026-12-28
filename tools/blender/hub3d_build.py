"""The hub (the lobby's painted room) in 3D, built from the measured layout so that, seen from the solved painting
camera, it reproduces the painting; split into a fixed shell and movable props. See docs/hub3d_match_test.md.

In : assets/lounge/hub3d/src/mesh_spec.json  (tools/hub3d/layout.py -> shadows.py -> scene_mesh.py)
     assets/lounge/hub3d/camera.json
Out: assets/lounge/hub3d/src/hub3d.blend      the room: collection "shell" (shell_<group>_a<k>, shell_void) and
                                              collection "props" (set_<set> empties > prop_<name> > shadow_<name>),
                                              each prop's origin at the middle of its footprint on the floor, so
                                              moving one is a drag; the materials (the baked textures) and the
                                              painting's camera (hub_painting_camera: render canvases from it)
     assets/lounge/hub3d/hub3d.glb            the same hierarchy for Godot (materials as placeholders: the game
                                              binds the textures by object name: objects.json)
     assets/lounge/hub3d/objects.json         object -> texture, kind (shell / prop / shadow / void)
     assets/lounge/hub3d/src/mesh_dump.json   the exported triangles in world space (Godot axes), UVs, texture, face
                                              index: what tools/hub3d/bake.py bakes for

Axes: built in Godot's axes (X east, Y up, Z south) mapped to Blender's Z-up as (X, -Z, Y); the glTF export
(+Y up) maps them back.

Run: blender -b --python tools/blender/hub3d_build.py
"""
import bmesh
import bpy
import json
import math
import os
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_CFG = json.load(open(os.path.join(ROOT, "tools", "hub3d", "rooms", os.environ.get("HUB3D_ROOM", "hub") + ".json")))
D = os.path.join(ROOT, _CFG["out"])  # (the room: HUB3D_ROOM, tools/hub3d/rooms/<room>.json)
SRC = os.path.join(D, "src")
spec = json.load(open(os.path.join(SRC, "mesh_spec.json")))
cam = json.load(open(os.path.join(D, "camera.json")))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene


def bl(p):
    return Vector((p[0], -p[2], p[1]))


col_shell = bpy.data.collections.new("shell")
col_props = bpy.data.collections.new("props")
scene.collection.children.link(col_shell)
scene.collection.children.link(col_props)

# ------------------------------------------------------------------ materials: one per texture
mats = {}
for a in spec["atlases"]:
    m = bpy.data.materials.new(a["name"])
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.interpolation = "Closest"
    path = os.path.join(D, "tex", a["name"] + ".png")
    img = bpy.data.images.load(path, check_existing=True) if os.path.exists(path) else bpy.data.images.new(a["name"], *a["size"])
    img.filepath = "//../tex/" + a["name"] + ".png"
    img.source = "FILE"
    tex.image = img
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    if a["kind"] in ("prop",):
        mix = nt.nodes.new("ShaderNodeMixShader")
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        nt.links.new(tex.outputs["Alpha"], mix.inputs[0])
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs["Emission"], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
    if a["kind"] == "glow":  # (additive: the light it throws, over whatever is under it)
        add = nt.nodes.new("ShaderNodeAddShader")
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        nt.links.new(tr.outputs[0], add.inputs[0])
        nt.links.new(em.outputs["Emission"], add.inputs[1])
        nt.links.new(add.outputs[0], out.inputs["Surface"])
    mats[a["name"]] = m

# ------------------------------------------------------------------ the props' groups (empties) and origins
sets = {}
for s, o in spec["sets"].items():
    e = bpy.data.objects.new("set_" + s, None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.5
    e.location = bl(o)
    col_props.objects.link(e)
    sets[s] = e

# ------------------------------------------------------------------ meshes
groups = {}
for i, f in enumerate(spec["faces"]):
    groups.setdefault(f["object"], []).append((i, f))
objects = {}
info = {}
for oname, faces in groups.items():
    f0 = faces[0][1]
    kind = f0["kind"]
    if kind == "prop":
        origin = spec["props"][f0["prop"]]["origin"]
    elif kind in ("shadow", "glow"):  # (a glow decal: additive light on the floor, parented to its prop like a shadow)
        origin = spec["props"][f0["prop"]]["origin"]
    else:
        origin = [0.0, 0.0, 0.0]
    org = bl(origin)
    me = bpy.data.meshes.new(oname)
    ob = bpy.data.objects.new(oname, me)
    (col_shell if kind in ("shell", "void") else col_props).objects.link(ob)
    used = sorted(set(f["atlas"] for _, f in faces))
    for a in used:
        me.materials.append(mats[a])
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    fidx = bm.faces.layers.int.new("hub_face")
    for i, f in faces:
        vs = [bm.verts.new(bl(p) - org) for p in f["corners"]]
        uv = f["uv"]
        for tri in ((0, 1, 2), (0, 2, 3)):
            try:
                bf = bm.faces.new([vs[t] for t in tri])
            except ValueError:
                continue
            bf.material_index = used.index(f["atlas"])
            bf[fidx] = i
            for loop, t in zip(bf.loops, tri):
                loop[uvl].uv = (uv[t][0], 1.0 - uv[t][1])  # glTF (top-left origin) -> Blender (bottom-left)
    bm.to_mesh(me)
    bm.free()
    ob.location = org
    objects[oname] = ob
    info[oname] = {"kind": kind, "textures": used, "prop": f0.get("prop")}
# parenting: prop -> its set; shadow -> its prop (keeping world positions)
for want in ("prop", "shadow", "glow"):
    bpy.context.view_layer.update()
    for oname, ob in objects.items():
        if info[oname]["kind"] != want:
            continue
        par = sets[spec["props"][info[oname]["prop"]]["set"]] if want == "prop" else objects["prop_" + info[oname]["prop"]]
        mw = ob.matrix_world.copy()
        ob.parent = par
        ob.matrix_world = mw  # (keeps it where it is; its local transform becomes relative to the parent)
bpy.context.view_layer.update()

# ------------------------------------------------------------------ the painting's camera
W, Hh = cam["image"]
cd = bpy.data.cameras.new("hub_painting_camera")
cd.sensor_fit = "HORIZONTAL"
cd.sensor_width = 36.0
cd.lens = cam["f"] * 36.0 / W
cd.shift_x = (W / 2 - cam["cx"]) / W
cd.shift_y = -(Hh / 2 - cam["cy"]) / W
cd.clip_start = float(cam.get("near", 100.0))  # (a far camera: tools/hub3d/cam_parallel.py)
cd.clip_end = float(cam.get("far", 1000.0))
co = bpy.data.objects.new("hub_painting_camera", cd)
co.location = bl(cam["C"])
co.rotation_euler = (math.radians(90), 0, 0)
scene.collection.objects.link(co)
scene.camera = co
scene.render.resolution_x, scene.render.resolution_y = W, Hh
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "Standard"

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "hub3d.blend"), relative_remap=True)

# ------------------------------------------------------------------ export
for o in scene.objects:
    o.select_set(o.type in ("MESH", "EMPTY"))
bpy.ops.export_scene.gltf(filepath=os.path.join(D, "hub3d.glb"), export_format="GLB", use_selection=True,
                          export_yup=True, export_apply=True, export_materials="PLACEHOLDER",
                          export_normals=True, export_texcoords=True)
json.dump({"objects": info, "sets": {"set_" + s: spec["sets"][s] for s in spec["sets"]}},
          open(os.path.join(D, "objects.json"), "w"), indent=1)

# ------------------------------------------------------------------ dump what was exported (world space, Godot axes)
dump = {"objects": []}
for o in scene.objects:
    if o.type != "MESH":
        continue
    me = o.data
    me.calc_loop_triangles()
    uvd = me.uv_layers["UVMap"].data
    fa = me.attributes["hub_face"].data
    mw = o.matrix_world
    V = []
    for v in me.vertices:
        w = mw @ v.co
        V.append((w.x, w.z, -w.y))
    tris = []
    for lt in me.loop_triangles:
        fi = fa[lt.polygon_index].value
        tris.append({"v": list(lt.vertices), "uv": [[uvd[l].uv[0], 1.0 - uvd[l].uv[1]] for l in lt.loops],
                     "atlas": spec["faces"][fi]["atlas"], "face": fi})
    dump["objects"].append({"name": o.name, "group": info[o.name]["kind"], "verts": V, "tris": tris})
json.dump(dump, open(os.path.join(SRC, "mesh_dump.json"), "w"))
print("hub3d: %d objects, %d triangles" % (len(dump["objects"]), sum(len(o["tris"]) for o in dump["objects"])))
