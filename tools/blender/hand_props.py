"""Builds the four hand-held props (Croaka can, mug, cigarette, cigar).
Run: blender --background --python tools/blender/hand_props.py
Blender Z-up -> glTF +Y up. Origins per spec (grip centre / one third from mouth end)."""
import bpy, bmesh, math
from mathutils import Vector

ROOT = "C:/Claude Code/Fourth Project"
OUT = ROOT + "/assets/iso/props/hand"
BLEND = OUT + "/src/hand_props.blend"
LABEL = ROOT + "/art-inbox/croaka-label-20261102200759.png"
PREVIEW = ROOT + "/docs/art/props/hand_props_preview.png"

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, col, rough=0.6, metal=0.0, tex=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*col, 1)
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = tex
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    return m


def lathe(name, profile, mats, n, uvmode=None):
    """profile: list of (r, z, material index of the segment leading TO this point), traced bottom -> top."""
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for m in mats:
        me.materials.append(m)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for r, z, _ in profile:
        if r < 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), z)) for i in range(n)])
    for k in range(1, len(profile)):
        a, b = rings[k - 1], rings[k]
        mi = profile[k][2]
        for i in range(n):
            j = (i + 1) % n
            if len(a) == 1:
                vs = [a[0], b[j], b[i]]
            elif len(b) == 1:
                vs = [a[i], a[j], b[0]]
            else:
                vs = [a[i], a[j], b[j], b[i]]
            f = bm.faces.new(vs)
            f.material_index = mi
            if uvmode:
                for l in f.loops:
                    l[uv].uv = uvmode(l.vert.co)
    if uvmode:
        for f in bm.faces:
            us = [l[uv].uv.x for l in f.loops]
            if max(us) - min(us) > 0.5:
                for l in f.loops:
                    if l[uv].uv.x < 0.5:
                        l[uv].uv.x += 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return ob


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


# ---------------- CAN ----------------
img = bpy.data.images.load(LABEL)
img.scale(1024, 683)
img.pack()
img.name = "croaka_label"
m_label = mat("croaka_label", (1, 1, 1), 0.35, 0.3, img)
m_alu = mat("can_aluminium", (0.78, 0.78, 0.8), 0.32, 0.7)
H = 0.115
hh = H / 2
R = 0.033
bandlo, bandhi = -0.046, 0.046


def can_uv(co):
    ang = math.atan2(co.y, co.x)
    # label centre faces -Y (towards the viewer in a front view); u grows left->right seen from outside
    return ((ang / (2 * math.pi)) + 0.75) % 1.0, (co.z - bandlo) / (bandhi - bandlo)


can_prof = [
    (0, -hh, 1), (0.022, -hh, 1), (0.026, -hh + 0.003, 1), (0.0285, -hh + 0.008, 1), (R - 0.002, -0.050, 1),
    (R, -0.046, 0), (R, 0.046, 0),
    (R - 0.002, 0.050, 1), (0.0285, hh - 0.008, 1), (0.0265, hh - 0.003, 1), (0.0235, hh - 0.0005, 1),
    (0.0225, hh - 0.004, 1), (0.0, hh - 0.004, 1)]
can = lathe("croaka_can", can_prof, [m_label, m_alu], 24, uvmode=can_uv)
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.016, v.co.y * 0.010, v.co.z * 0.0012)) + Vector((0.003, 0, hh - 0.0035))
me = bpy.data.meshes.new("tab")
bm.to_mesh(me)
bm.free()
tab = bpy.data.objects.new("tab", me)
bpy.context.scene.collection.objects.link(tab)
me.materials.append(m_alu)
can = join([can, tab], "croaka_can")

# ---------------- MUG ----------------
m_cer = mat("mug_ceramic", (0.62, 0.64, 0.50), 0.55)
m_cof = mat("mug_coffee", (0.07, 0.04, 0.025), 0.25)
mh = 0.0475
cl = mh - 0.012
mug_prof = [(0, -mh, 0), (0.034, -mh, 0), (0.038, -mh + 0.004, 0), (0.040, -mh + 0.010, 0), (0.040, mh - 0.002, 0),
            (0.0385, mh, 0), (0.0365, mh - 0.0015, 0), (0.0365, cl, 0), (0.0, cl, 1)]
mug = lathe("mug_body", mug_prof, [m_cer, m_cof], 24)
path = []
for k in range(9):
    t = math.pi * (-0.5 + k / 8.0)
    path.append(Vector((0.039 + 0.026 * math.cos(t), 0, 0.001 + 0.027 * math.sin(t))))
bm = bmesh.new()
rr = 0.0045
sides = 5
ringsv = []
for k, p in enumerate(path):
    tan = (path[min(k + 1, 8)] - path[max(k - 1, 0)]).normalized()
    side = Vector((0, 1, 0))
    up = tan.cross(side).normalized()
    ringsv.append([bm.verts.new(p + side * rr * 1.15 * math.cos(2 * math.pi * i / sides) + up * rr * math.sin(2 * math.pi * i / sides)) for i in range(sides)])
for k in range(8):
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new([ringsv[k][i], ringsv[k][j], ringsv[k + 1][j], ringsv[k + 1][i]])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
me = bpy.data.meshes.new("handle")
bm.to_mesh(me)
bm.free()
me.materials.append(m_cer)
hd = bpy.data.objects.new("handle", me)
bpy.context.scene.collection.objects.link(hd)
mug = join([mug, hd], "coffee_mug")

# ---------------- CIGARETTE ----------------
m_paper = mat("cig_paper", (0.93, 0.92, 0.88), 0.9)
m_filter = mat("cig_filter", (0.82, 0.55, 0.25), 0.8)
m_ash = mat("cig_ash", (0.28, 0.27, 0.26), 0.95)
L = 0.085
r = 0.004
zm = -L / 3
zl = L * 2 / 3
fz = zm + 0.022
cig = lathe("cigarette", [(0, zm, 0), (r * 0.95, zm, 0), (r * 0.95, fz, 0), (r, fz, 1), (r, zl - 0.004, 1),
                          (r, zl - 0.004, 2), (r * 0.8, zl - 0.0005, 2), (0, zl, 2)],
            [m_filter, m_paper, m_ash], 12)

# ---------------- CIGAR ----------------
m_leaf = mat("cigar_leaf", (0.30, 0.17, 0.08), 0.85)
m_band = mat("cigar_band", (0.75, 0.55, 0.12), 0.5)
m_cash = mat("cigar_ash", (0.5, 0.5, 0.48), 0.95)
L2 = 0.14
r2 = 0.009
zm2 = -L2 / 3
zl2 = L2 * 2 / 3
bz = zm2 + 0.026
cigar = lathe("cigar", [(0, zm2, 0), (0.0055, zm2, 0), (0.0072, zm2 + 0.004, 0), (0.0085, zm2 + 0.014, 0),
                        (r2, bz - 0.004, 0), (r2 * 1.03, bz - 0.004, 1), (r2 * 1.03, bz + 0.004, 1), (r2, bz + 0.004, 0),
                        (r2 * 1.01, zl2 - 0.008, 0), (r2 * 0.98, zl2 - 0.008, 2), (r2 * 0.8, zl2 - 0.0015, 2), (0, zl2, 2)],
              [m_leaf, m_band, m_cash], 14)

props = {"croaka_can": can, "coffee_mug": mug, "cigarette": cig, "cigar": cigar}
for o in props.values():
    for p in o.data.polygons:
        p.use_smooth = True

bpy.ops.wm.save_as_mainfile(filepath=BLEND)

for name, o in props.items():
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True)
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    bb = [Vector(c) for c in o.bound_box]
    lo = [min(v[i] for v in bb) for i in range(3)]
    hi = [max(v[i] for v in bb) for i in range(3)]
    print(f"STAT {name} tris={tris} min={[round(x, 4) for x in lo]} max={[round(x, 4) for x in hi]} (blender xyz; glTF y = blender z)")

# ---------------- preview ----------------
xs = {"croaka_can": -0.15, "coffee_mug": -0.05, "cigarette": 0.05, "cigar": 0.12}
for n, o in props.items():
    o.location = (xs[n], 0, 0)
sc = bpy.context.scene
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.35, 0.37, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.ortho_scale = 0.42
cam.location = (-0.01, -1, 0.0)
cam.rotation_euler = (math.pi / 2, 0, 0)
sc.camera = cam
for e, rz in ((2.5, 30), (1.2, -40)):
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN"))
    sc.collection.objects.link(l)
    l.data.energy = e
    l.rotation_euler = (math.radians(60), 0, math.radians(rz))
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x = 1600
sc.render.resolution_y = 800
sc.render.filepath = PREVIEW
bpy.ops.render.render(write_still=True)
