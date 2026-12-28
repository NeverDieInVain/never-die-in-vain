"""Froge "Ace" Ribbit's 3D head from Meshy (the frog meme head on PilotFigure; Pepe benched 2026-10-20).

blender -b --python tools/blender/ace_meshy_head.py -- [renders_prefix]

Source: models-inbox/ace-ribbit-head.glb, Meshy's image-to-3D of the Ace portrait (docs/art/ace_meshy_input.png;
it invented a body, only the head is used). Steps:
  1. the head cut off at the collar: the faces above the collar's top whose texture is not the suit's navy
     (skin, the pale throat, the eyes); loose bits dropped;
  2. turned to face Godot -Z and scaled / placed in PilotFigure's head space (the neck's base at y 0, the
     head about as big as the old frog head);
  3. the face kept as Meshy made it (the Developer's rule: never decimate a Meshy face); the back of the
     skull, the top and the throat decimated around it; a far LOD decimated whole;
  4. the 2048 texture re-baked onto a fresh 512 map of the head alone (the body's texels dropped).
Writes assets/pilots/ace_head_meshy.glb (head, head_far; one textured material) and the work file
assets/pilots/src/ace_head_meshy.blend. With a renders prefix: front / 3-4 / side / back renders.
"""
import bpy, bmesh, sys, os, math, colorsys
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = os.path.join(ROOT, "models-inbox/ace-ribbit-head.glb")
OUT = os.path.join(ROOT, "assets/pilots/ace_head_meshy.glb")
BLEND = os.path.join(ROOT, "assets/pilots/src/ace_head_meshy.blend")
HEAD_W = 0.27         # m: the head's width in head space (the old frog head: ~0.26; Meshy's frog is wider than tall)
BASE_Y = 0.0          # m: the cut's bottom (inside the figure's collar)
REST_TRIS = 1100      # the skull's back, top and throat after decimation (the face on top of this, as made)
FAR_TRIS = 500
TEX = 512


def navy(c):
    h, s, v = colorsys.rgb_to_hsv(*c[:3])
    return 0.52 < h < 0.75 and s > 0.18 and v < 0.55  # (the suit / collar)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    img = bpy.data.images[0]
    W, H = img.size
    px = list(img.pixels)
    me = ob.data
    uv = me.uv_layers.active.data

    def tex(u, v):
        x = min(W - 1, max(0, int(u * W)))
        y = min(H - 1, max(0, int(v * H)))
        i = (y * W + x) * 4
        return px[i:i + 4]

    mw = ob.matrix_world
    zs = [(mw @ v.co).z for v in me.vertices]
    z1 = max(zs)
    # 1. the head: faces above the shoulders that are not navy; the collar's top found as the highest navy face
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0002)  # (the glTF's UV seams welded: real parts, not UV islands)
    uvl = bm.loops.layers.uv.active
    col = {}
    for f in bm.faces:
        u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops)
        v = sum(l[uvl].uv.y for l in f.loops) / len(f.loops)
        col[f] = tex(u, v)
    top = z1 - 0.42
    navy_z = sorted((mw @ f.calc_center_median()).z for f in bm.faces if (mw @ f.calc_center_median()).z > top and navy(col[f]))
    collar_top = navy_z[int(len(navy_z) * 0.995)] if navy_z else top
    # a clean level cut 2 cm under the collar's rim (the throat inside the figure's own collar), then the
    # collar's own faces above it out
    cut = collar_top - 0.02
    inv = mw.inverted()
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=inv @ Vector((0, 0, cut)),
                           plane_no=(inv.to_3x3().transposed() @ Vector((0, 0, 1))).normalized(), clear_inner=True)
    uvl = bm.loops.layers.uv.active
    for f in bm.faces:
        if f not in col:
            u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops)
            v = sum(l[uvl].uv.y for l in f.loops) / len(f.loops)
            col[f] = tex(u, v)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if (mw @ f.calc_center_median()).z < collar_top and navy(col[f])], context="FACES")
    # drop loose islands (bits of collar trim, strap ends): keep the islands with most faces
    bm.faces.ensure_lookup_table()
    seen, islands = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        st, isl = [f], []
        seen.add(f)
        while st:
            g = st.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        st.append(h)
        islands.append(isl)
    islands.sort(key=len, reverse=True)
    big = len(islands[0])
    drop = [f for isl in islands if len(isl) < big * 0.03 for f in isl]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    print("CUT collar_top", round(collar_top, 3), "islands", len(islands), "kept", len(me.polygons))
    # 2. into head space: apply the transform, face toward Blender +Y (Godot -Z), scaled and placed
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vs = [v.co for v in me.vertices]
    mn = Vector((min(p.x for p in vs), min(p.y for p in vs), min(p.z for p in vs)))
    mx = Vector((max(p.x for p in vs), max(p.y for p in vs), max(p.z for p in vs)))
    s = HEAD_W / (mx.x - mn.x)
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    R = Matrix.Rotation(math.pi, 4, "Z")  # (Meshy's face looks down Blender -Y)
    M = Matrix.Translation((0, 0, BASE_Y)) @ R @ Matrix.Scale(s, 4) @ Matrix.Translation((-cx, -cy, -mn.z))
    me.transform(M)
    me.update()
    # 3. the face kept: its front (eyes, lids, nostrils, mouth) as made; the rest decimated
    vs = [v.co for v in me.vertices]
    ymin, ymax = min(p.y for p in vs), max(p.y for p in vs)
    zmin, zmax = min(p.z for p in vs), max(p.z for p in vs)
    face = lambda p: p.y > ymin + (ymax - ymin) * 0.55 and p.z > zmin + (zmax - zmin) * 0.32  # (the front, mouth and up)
    vg = ob.vertex_groups.new(name="rest")
    vg.add([v.index for v in me.vertices if not face(v.co)], 1.0, "REPLACE")
    n_all = sum(len(p.vertices) - 2 for p in me.polygons)
    n_face = sum(len(p.vertices) - 2 for p in me.polygons if all(face(me.vertices[i].co) for i in p.vertices))
    far = ob.copy()
    far.data = me.copy()
    far.name = "head_far"
    bpy.context.scene.collection.objects.link(far)
    d = ob.modifiers.new("dec", "DECIMATE")
    d.ratio = min(1.0, (n_face + REST_TRIS) / max(n_all, 1))
    d.vertex_group = "rest"
    d.use_collapse_triangulate = True
    _apply(ob)
    d = far.modifiers.new("dec", "DECIMATE")
    d.ratio = min(1.0, FAR_TRIS / max(n_all, 1))
    d.use_collapse_triangulate = True
    _apply(far)
    ob.name = "head"
    print("TRIS raw head", n_all, "face kept", n_face, "-> near", _tris(ob), "far", _tris(far))
    if len(ARGS) > 1:
        _render(ARGS[1], ob, far, raw=True)
        far.hide_render = False
    # 4. the texture re-baked onto a fresh map of the head alone
    new = bpy.data.images.new("ace_head_meshy", TEX, TEX, alpha=False)
    for o in (ob, far):
        o.data.uv_layers.active = o.data.uv_layers["UVMap"]
        bk = o.data.uv_layers.new(name="bake")
    _bake(ob, img, new)
    for o in (ob, far):
        o.data.uv_layers.remove(o.data.uv_layers["UVMap"])
        o.data.uv_layers["bake"].name = "UVMap"
    far.data.uv_layers.active = far.data.uv_layers["UVMap"]
    # (the far LOD shares the near's map: its own UVs re-projected onto the near's by nearest surface)
    _transfer_uv(ob, far)
    new.filepath_raw = os.path.join(ROOT, "assets/pilots/src/ace_head_meshy.png")
    new.file_format = "PNG"
    new.save()
    mat = bpy.data.materials.new("ace_head_meshy")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.75
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = new
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    for o in (ob, far):
        o.data.materials.clear()
        o.data.materials.append(mat)
        for p in o.data.polygons:
            p.use_smooth = True
        o.vertex_groups.clear()
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    for o in bpy.context.scene.objects:
        o.select_set(o in (ob, far))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_image_format="AUTO")
    print("SAVED", OUT)
    if ARGS:
        _render(ARGS[0], ob, far)


def _apply(o):
    bpy.context.view_layer.objects.active = o
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def _tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def _bake(ob, src_img, dst_img):
    """Smart-projects ob's "bake" map and bakes Meshy's texture (read through the old UVMap) onto it."""
    bpy.context.view_layer.objects.active = ob
    for x in bpy.context.scene.objects:
        x.select_set(x == ob)
    ob.data.uv_layers.active = ob.data.uv_layers["bake"]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = bpy.data.materials.new("bake_src")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "UVMap"
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = src_img
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(uvn.outputs["UV"], t.inputs["Vector"])
    nt.links.new(t.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    dst = nt.nodes.new("ShaderNodeTexImage")
    dst.image = dst_img
    nt.nodes.active = dst
    ob.data.materials.clear()
    ob.data.materials.append(m)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 4
    sc.render.bake.margin = 16
    bpy.ops.object.bake(type="EMIT")
    print("BAKED")


def _transfer_uv(src, dst):
    m = dst.modifiers.new("uvt", "DATA_TRANSFER")
    m.object = src
    m.use_loop_data = True
    m.data_types_loops = {"UV"}
    m.loop_mapping = "POLYINTERP_NEAREST"
    m.layers_uv_select_src = "UVMap"
    m.layers_uv_select_dst = "UVMap"
    _apply(dst)


def _render(prefix, near, far, raw=False):
    far.hide_render = True
    if raw:
        for c in [o for o in bpy.context.scene.objects if o.type == "CAMERA"]:
            bpy.data.objects.remove(c)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = sc.render.resolution_y = 640
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 0.36
    ctr = Vector((0.0, 0.0, 0.08))
    for i, ang in enumerate([0, 40, 90, 180]):
        r = math.radians(ang)
        cam.location = ctr + Vector((math.sin(r), math.cos(r), 0.0))
        cam.rotation_euler = (math.radians(90), 0, math.radians(180 - ang))
        sc.render.filepath = f"{prefix}_{i}.png"
        bpy.ops.render.render(write_still=True)
    print("RENDERED")


main()
