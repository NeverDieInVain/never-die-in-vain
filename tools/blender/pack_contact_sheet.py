# Blender: render one tile per military-forest prefab (assembled from its .tscn), palette texture applied.
# blender -b -P mil_sheet.py -- <pack_root> <out_dir> <list_file>
import bpy, sys, os, re, math, mathutils
argv = sys.argv[sys.argv.index("--") + 1:]
ROOT, OUT, LST = argv
MF = os.path.join(ROOT, "ithappy", "military_forest")
TEX = os.path.join(MF, "textures", "Demonstration_Textures1.png")
os.makedirs(OUT, exist_ok=True)

GLB = {}
for d, _, fs in os.walk(os.path.join(MF, "meshes")):
    for f in fs:
        if f.endswith(".glb"):
            GLB[f[:-4]] = os.path.join(d, f)
PREF = {}
for d, _, fs in os.walk(os.path.join(MF, "prefabs")):
    for f in fs:
        if f.endswith(".tscn"):
            PREF[f[:-5]] = os.path.join(d, f)

C = mathutils.Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CI = C.inverted()

def gmat(s):
    a = [float(x) for x in s.split(",")]
    return mathutils.Matrix(((a[0], a[3], a[6], a[9]), (a[1], a[4], a[7], a[10]), (a[2], a[5], a[8], a[11]), (0, 0, 0, 1)))

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
MATS = {}
def tex_mat(png):
    if png in MATS:
        return MATS[png]
    m = bpy.data.materials.new(os.path.basename(png))
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(png)
    t.interpolation = "Closest"
    m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.6
    MATS[png] = m
    return m
mat = tex_mat(TEX)
def tres_png(res_path):
    f = os.path.join(ROOT, res_path.replace("res://", ""))
    m = re.search(r'path="(res://[^"]+\.png)"', open(f, encoding="utf-8").read())
    return os.path.join(ROOT, m.group(1).replace("res://", "")) if m else TEX

def import_glb(name, world, over=None):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=GLB[name])
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.parent is None:
            o.matrix_world = C @ world @ CI @ o.matrix_world
    for o in new:
        if o.type == "MESH":
            for sl in o.material_slots:
                nm = sl.material.name if sl.material else ""
                mm = re.match(r"picture_(\d)", nm)
                png = os.path.join(MF, "textures", f"Demonstration_picture_{mm.group(1)}.png") if mm else TEX
                sl.link = "OBJECT"
                sl.material = tex_mat(png)
    return new

def build(prefab, world):
    txt = open(PREF[prefab], encoding="utf-8").read()
    mres = {m.group(2): m.group(1) for m in re.finditer(r'\[ext_resource type="Material"[^\]]*path="([^"]+)" id="([^"]+)"', txt)}
    ext = {m.group(2): m.group(1) for m in re.finditer(r'\[ext_resource type="PackedScene"[^\]]*path="([^"]+)" id="([^"]+)"', txt)}
    nodes = re.split(r"\n(?=\[node )", txt)
    paths = {}
    objs = []
    for blk in nodes:
        m = re.match(r'\[node name="([^"]+)"(?: type="(\w+)")?(?: parent="([^"]+)")?([^\]]*)\]', blk)
        if not m:
            continue
        name, typ, parent, rest = m.groups()
        im = re.search(r'instance=ExtResource\("([^"]+)"\)', rest)
        inst = im.group(1) if im else None
        t = re.search(r"\ntransform = Transform3D\(([^)]+)\)", blk)
        local = gmat(t.group(1)) if t else mathutils.Matrix.Identity(4)
        if parent is None:
            paths["."] = world
            continue
        pw = paths.get(parent, world)
        w = pw @ local
        paths[name if parent == "." else parent + "/" + name] = w
        if inst:
            sub = os.path.basename(ext[inst])[:-5]
            objs += build(sub, w)
        elif typ == "MeshInstance3D":
            key = name if name in GLB else re.sub(r"\d+$", "", name)
            if key in GLB:
                over = {int(k): tres_png(mres[v]) for k, v in re.findall(r'surface_material_override/(\d+) = ExtResource\("([^"]+)"\)', blk) if v in mres}
                objs += import_glb(key, w, over)
    return objs

scn = bpy.context.scene
scn.render.engine = "BLENDER_EEVEE"
scn.render.resolution_x, scn.render.resolution_y = 480, 360
scn.render.film_transparent = False
scn.world = bpy.data.worlds.new("w")
scn.world.use_nodes = True
scn.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.66, 1)
scn.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
scn.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
scn.collection.objects.link(cam)
scn.camera = cam
bpy.ops.mesh.primitive_plane_add(size=400)
ground = bpy.context.active_object
gm = bpy.data.materials.new("g"); gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.36, 0.33, 1)
ground.data.materials.append(gm)

for line in open(LST):
    pf = line.strip()
    if not pf or pf not in PREF:
        if pf: print("MISSING", pf)
        continue
    objs = build(pf, mathutils.Matrix.Identity(4))
    meshes = [o for o in objs if o.type == "MESH"]
    pts = [o.matrix_world @ mathutils.Vector(c) for o in meshes for c in o.bound_box]
    lo = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (lo + hi) / 2
    size = (hi - lo).length
    d = mathutils.Vector((1.0, -1.3, 0.85)).normalized()
    cam.location = ctr + d * size * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = size * 1.05
    cam.data.clip_end = size * 10
    ground.location.z = lo.z - 0.01
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
    scn.render.filepath = os.path.join(OUT, f"{pf}__{tris}__{hi.x-lo.x:.1f}x{hi.y-lo.y:.1f}x{hi.z-lo.z:.1f}.png")
    bpy.ops.render.render(write_still=True)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    print("DONE", pf, tris)
