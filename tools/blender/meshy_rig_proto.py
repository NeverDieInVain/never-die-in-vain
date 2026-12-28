"""Meshy's auto-rigged pilot (docs/pilot_meshy_rig.md) -> a small skinned GLB for the game.

blender -b --python tools/blender/meshy_rig_proto.py -- <female|male> <rigged.glb> <out.glb> name=anim.glb ...

  1. Import Meshy's rigged GLB (its armature: 24 bones, Mixamo-like, the mesh skinned, 4 influences)
     and every animation GLB given (name=path: Meshy's /animations output, the same skeleton): each
     one's action renamed <name>, kept on the armature for the export (all actions go out).
  2. Feet (the standing rule: flat boots, never heels). Meshy's female has heels: as
     tools/blender/meshy_pilot.py, her foot is cut off at the top of the boot cuff and the male raw
     Meshy model's flat boot grafted on (x0.92), placed in the rigged mesh's space (the rigged mesh
     is the raw one, scaled to height_meters: the bbox maps one to the other). The grafted boot's
     skin weights come over from the original heeled foot (Data Transfer, nearest face).
  3. Welded (glTF splits at UV seams), then decimated in two passes: the body (verts mostly on
     bones other than the head and neck) to BODY_TRIS, the head to HEAD_TRIS; decimation keeps the
     vertex groups (weights interpolated), UVs dropped first (collapse bends round UV seams).
  4. A fresh UV layout and the colour baked from the full-detail mesh (TEX px, rest pose).
  5. A far LOD (FAR_TRIS) skinned to the same armature (object "<sex>_far"; Godot: visibility range).
  6. Export GLB: the armature, the near and far meshes, all actions.
Env: BODY_TRIS (3600), HEAD_TRIS (3000), FAR_TRIS (900), TEX (1024).
"""
import bpy, bmesh, sys, os, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
SEX, SRC, DST = a[0], a[1], a[2]
ANIMS = [x.split("=", 1) for x in a[3:]]
BODY_TRIS = int(os.environ.get("BODY_TRIS", "3600"))
HEAD_TRIS = int(os.environ.get("HEAD_TRIS", "3000"))
FAR_TRIS = int(os.environ.get("FAR_TRIS", "900"))
TEX = int(os.environ.get("TEX", "1024"))
INBOX = os.path.dirname(os.path.dirname(os.path.abspath(SRC)))  # (models-inbox: the raw models)

# The raw models' feet (tools/blender/meshy_pilot.py's landmarks, raw Meshy units, Z up)
HEEL = dict(raw="pilot-female-concept.glb", foot_cut=-0.79, donor="pilot-male-concept.glb",
            donor_cut=-0.765, donor_k=0.92, overlap=0.02) if SEX == "female" else None

bpy.ops.wm.read_factory_settings(use_empty=True)


def imp(path):
    seen = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in seen]


def tris(m):
    m.calc_loop_triangles()
    return len(m.loop_triangles)


objs = imp(SRC)
arm = [o for o in objs if o.type == "ARMATURE"][0]
skinned = [o for o in objs if o.type == "MESH" and o.vertex_groups]
for o in objs:  # (a stray helper mesh with no skin rides along in Meshy's GLB: dropped)
    if o.type == "MESH" and o not in skinned:
        bpy.data.objects.remove(o)
ob = skinned[0]
print("RIG mesh", ob.name, "tris", tris(ob.data), "bones", len(arm.data.bones))
for act in list(bpy.data.actions):
    bpy.data.actions.remove(act)  # (the rig's own one-frame clip)

# 1. the animations
for name, path in ANIMS:
    before = set(bpy.data.actions)
    new = imp(path)
    acts = [x for x in bpy.data.actions if x not in before]
    for act in acts:
        act.name = name if len(acts) == 1 else "%s_%s" % (name, act.name)
        act.use_fake_user = True
        print("RIG anim", act.name, "frames", tuple(act.frame_range))
    for o in new:
        bpy.data.objects.remove(o)
arm.animation_data_create()
arm.animation_data.action = None
arm.data.pose_position = "REST"

# 2. flat boots on the heeled figure
mw = ob.matrix_world.copy()
mwi = mw.inverted()
orig = ob.copy()
orig.data = ob.data.copy()
bpy.context.scene.collection.objects.link(orig)
orig.modifiers.clear()


def world_bbox(o):
    ps = [o.matrix_world @ v.co for v in o.data.vertices]
    return Vector([min(p[i] for p in ps) for i in range(3)]), Vector([max(p[i] for p in ps) for i in range(3)])


def leg_centre(verts, z, side, dz=0.012):
    p = [v for v in verts if abs(v.z - z) < dz and side * v.x > 0.03]
    xs, ys = [q.x for q in p], [q.y for q in p]
    return Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, z))


def cut(b, z, keep_below):
    bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
    if keep_below:
        kill = [f for f in b.faces if any(v.co.z > z + 1e-5 for v in f.verts)]
    else:
        kill = [f for f in b.faces if all(v.co.z < z + 1e-5 for v in f.verts)]
    bmesh.ops.delete(b, geom=kill, context="FACES")
    bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context="VERTS")


if HEEL:
    # the raw model's bbox -> the rigged mesh's (world): a uniform scale and an offset
    raw = imp(os.path.join(INBOX, HEEL["raw"]))
    rob = [o for o in raw if o.type == "MESH"][0]
    rlo, rhi = world_bbox(rob)
    for o in raw:
        bpy.data.objects.remove(o)
    glo, ghi = world_bbox(ob)
    s = (ghi.z - glo.z) / (rhi.z - rlo.z)
    toG = lambda p: Vector((((p.x - (rlo.x + rhi.x) / 2) * s + (glo.x + ghi.x) / 2),
                            ((p.y - (rlo.y + rhi.y) / 2) * s + (glo.y + ghi.y) / 2),
                            (p.z - rlo.z) * s + glo.z))
    print("RIG raw->rigged scale %.4f (raw h %.3f, rigged h %.3f)" % (s, rhi.z - rlo.z, ghi.z - glo.z))
    fc = toG(Vector((0, 0, HEEL["foot_cut"]))).z
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(mw)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    at = {sd: leg_centre([v.co for v in bm.verts], fc + 0.012 * s, sd) for sd in (1.0, -1.0)}
    cut(bm, fc, False)
    # the donor boot, raw units -> its own cut, placed under each ankle (k x the rigged scale)
    don = imp(os.path.join(INBOX, HEEL["donor"]))
    dob = [o for o in don if o.type == "MESH"][0]
    db = bmesh.new()
    db.from_mesh(dob.data)
    db.transform(dob.matrix_world)
    dmats = list(dob.data.materials)  # (the boot keeps its own texture for the bake)
    for o in don:
        bpy.data.objects.remove(o)
    bmesh.ops.remove_doubles(db, verts=db.verts[:], dist=1e-5)
    dc, k = HEEL["donor_cut"], HEEL["donor_k"] * s
    dat = {sd: leg_centre([v.co for v in db.verts], dc - 0.012, sd) for sd in (1.0, -1.0)}
    cut(db, dc, True)
    top = fc + HEEL["overlap"] * s
    dmesh = bpy.data.meshes.new("boots")
    for v in db.verts:
        sd = 1.0 if v.co.x > 0 else -1.0
        d0, f0 = dat[sd], at[sd]
        v.co = Vector((f0.x + (v.co.x - d0.x) * k, f0.y + (v.co.y - d0.y) * k, top + (v.co.z - dc) * k))
    db.to_mesh(dmesh)
    db.free()
    for mt in dmats:
        dmesh.materials.append(mt)
    # join: the body (its welded, cut copy) and the boots, back in the mesh's own space
    bm.transform(mwi)
    bm.to_mesh(ob.data)
    bm.free()
    dmesh.transform(mwi)
    bob = bpy.data.objects.new("boots", dmesh)
    bpy.context.scene.collection.objects.link(bob)
    bob.matrix_world = mw
    bpy.ops.object.select_all(action="DESELECT")
    bob.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    # sole: the boots' lowest point to the ground (z = the old heel's)
    print("RIG grafted flat boots: sole %.3f m (was %.3f)" % (world_bbox(ob)[0].z, glo.z))
else:
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bm.to_mesh(ob.data)
    bm.free()


def transfer_weights(dst, src):
    """Every vertex group from src (the original rigged mesh) by nearest face (interpolated)."""
    for vg in src.vertex_groups:
        if vg.name not in dst.vertex_groups:
            dst.vertex_groups.new(name=vg.name)
    md = dst.modifiers.new("dt", "DATA_TRANSFER")
    md.object = src
    md.use_vert_data = True
    md.data_types_verts = {"VGROUP_WEIGHTS"}
    md.vert_mapping = "POLYINTERP_NEAREST"
    md.layers_vgroup_select_src = "ALL"
    md.layers_vgroup_select_dst = "NAME"
    bpy.context.view_layer.objects.active = dst
    with bpy.context.temp_override(object=dst, active_object=dst):
        bpy.ops.object.modifier_move_to_index(modifier="dt", index=0)
        bpy.ops.object.modifier_apply(modifier="dt")


if HEEL:
    transfer_weights(ob, orig)  # (the boots' verts had none; the rest get their own back)
bpy.data.objects.remove(orig)

# the full-detail source for the bake (rest pose, the armature off)
hi = ob.copy()
hi.data = ob.data.copy()
bpy.context.scene.collection.objects.link(hi)
for m in list(hi.modifiers):
    hi.modifiers.remove(m)
ob_mod = [m for m in ob.modifiers if m.type == "ARMATURE"]
for m in ob_mod:
    m.show_viewport = False
    m.show_render = False
print("RIG welded/grafted tris", tris(ob.data))

# 3. decimate: the body and the head separately (the face keeps more)
HEADB = {"Head", "neck", "head_end", "headfront"}
hidx = {vg.index for vg in ob.vertex_groups if vg.name in HEADB}


def head_share(v):
    return sum(g.weight for g in v.groups if g.group in hidx)


def decimate(o, ratio, verts):
    vg = o.vertex_groups.new(name="dec")
    vg.add(verts, 1.0, "REPLACE")
    md = o.modifiers.new("dec", "DECIMATE")
    md.ratio = max(0.01, min(1.0, ratio))
    md.use_collapse_triangulate = True
    md.vertex_group = "dec"
    md.vertex_group_factor = 1.0
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_move_to_index(modifier="dec", index=0)
        bpy.ops.object.modifier_apply(modifier="dec")
    o.vertex_groups.remove(o.vertex_groups["dec"])


def split_tris(o):
    me = o.data
    me.calc_loop_triangles()
    hv = [head_share(v) > 0.5 for v in me.vertices]
    h = sum(1 for t in me.loop_triangles if all(hv[i] for i in t.vertices))
    return len(me.loop_triangles) - h, h


def low_copy(name, body_t, head_t):
    o = ob.copy()
    o.data = ob.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    # (the decimate ratio is of the whole mesh, the vertex group only says where it may collapse:
    # so the ratio is (this part's target + the rest) / all; iterated, the split is approximate)
    for _ in range(3):
        b, h = split_tris(o)
        hv = [v.index for v in o.data.vertices if head_share(v) > 0.5]
        bv = [v.index for v in o.data.vertices if head_share(v) <= 0.5]
        if b > body_t * 1.08:
            decimate(o, (body_t + h) / (b + h), bv)
        b, h = split_tris(o)
        if h > head_t * 1.08:
            decimate(o, (head_t + b) / (b + h), hv)
    print("RIG", name, "body/head tris", split_tris(o))
    return o


lo = low_copy(SEX, BODY_TRIS, HEAD_TRIS)
far = low_copy(SEX + "_far", FAR_TRIS * 0.6, FAR_TRIS * 0.4)
bpy.data.objects.remove(ob)

# 4. UVs and the bake
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4


def bake(o, px, tag):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new("%s_%s" % (SEX, tag), px, px, alpha=False)
    mat = bpy.data.materials.new("%s_%s" % (SEX, tag))
    mat.use_nodes = True
    nt = mat.node_tree
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    bsdf = nt.nodes["Principled BSDF"]
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    nt.nodes.active = tn
    o.data.materials.clear()
    o.data.materials.append(mat)
    hi.select_set(True)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    # (the distances are in the mesh's own units: Meshy's rigged mesh is in cm under a 0.01 scale)
    u = 1.0 / o.matrix_world.to_scale().x
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True, cage_extrusion=0.012 * u,
                        max_ray_distance=0.04 * u, margin=6)
    img.pack()
    print("RIG baked", tag, px, "(units x%.1f)" % u)
    return mat


bake(lo, TEX, "skin")
fmat = bake(far, TEX // 4, "skin_far")
bpy.data.objects.remove(hi)
for o in (lo, far):
    for m in o.modifiers:
        if m.type == "ARMATURE":
            m.show_viewport = True
            m.show_render = True
            m.object = arm
arm.data.pose_position = "POSE"
print("RIG near tris", tris(lo.data), "far tris", tris(far.data))

# 6. export
for o in list(bpy.data.objects):
    if o not in (arm, lo, far):
        bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", export_animation_mode="ACTIONS",
                          export_skins=True, export_def_bones=False, export_yup=True,
                          export_image_format="JPEG", export_jpeg_quality=88, export_apply=False,
                          export_force_sampling=True, export_frame_step=1)
print("RIG wrote", DST, "%.2f MB" % (os.path.getsize(DST) / 1e6))
