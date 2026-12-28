import bpy, sys, math, mathutils
argv = sys.argv[sys.argv.index("--")+1:]
name, outdir = argv[0], argv[1]
glb = argv[2] if len(argv) > 2 else None
if glb:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
sc = bpy.context.scene
meshes = [o for o in sc.objects if o.type == 'MESH' and not o.hide_render]
dg = bpy.context.evaluated_depsgraph_get()
pts = []
for o in meshes:
    ev = o.evaluated_get(dg); me = ev.to_mesh()
    pts += [o.matrix_world @ v.co for v in me.vertices]; ev.to_mesh_clear()
mn = mathutils.Vector([min(p[i] for p in pts) for i in range(3)]); mx = mathutils.Vector([max(p[i] for p in pts) for i in range(3)])
ctr = (mn+mx)/2; size = max(mx-mn)
for o in list(sc.objects):
    if o.type in ('CAMERA','LIGHT'): bpy.data.objects.remove(o)
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = size*1.15
sc.render.engine = 'BLENDER_WORKBENCH'; sc.render.resolution_x = sc.render.resolution_y = 1024
sc.render.film_transparent = False
if sc.world is None: sc.world = bpy.data.worlds.new("W")
sh = sc.display.shading
sc.render.film_transparent = True
for mode in ("sil",):
    if mode == "shaded":
        sh.light = 'STUDIO'; sh.color_type = 'TEXTURE' if not glb else 'MATERIAL'; sh.show_cavity = True
        sc.world.color = (0.85,0.82,0.78)
    else:
        sh.light = 'FLAT'; sh.color_type = 'SINGLE'; sh.single_color = (0.02,0.01,0.01); sh.show_cavity = False
        sc.world.color = (0.9,0.35,0.15)
    sh.background_type = 'WORLD'
    for az in (0,30,60,90,270,300,330):
        a = math.radians(az); el = math.radians(15)
        d = mathutils.Vector((math.sin(a)*math.cos(el), -math.cos(a)*math.cos(el), math.sin(el)))
        cam.location = ctr + d*size*3
        cam.rotation_euler = (-d).to_track_quat('-Z','Y').to_euler()
        cam.data.clip_end = size*10
        sc.render.filepath = f"{outdir}/{name}_{mode}_{az:03d}.png"
        bpy.ops.render.render(write_still=True)
