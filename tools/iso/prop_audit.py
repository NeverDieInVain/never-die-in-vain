# THE ISO BASE'S PROP AUDIT (the Developer 2026-11-30: "a lot of models made in meshy are blurry and mushy and not even
# 90 degreed (e.g. filing cabinets)"). Blender, headless:
#   blender -b --python tools/iso/prop_audit.py -- <out dir> <glb> [<glb> ...]
# For each prop: its size, triangles, texture size and texel density (px a metre), and how square it is:
#   off   degrees its upright faces' main direction sits off the model's own axes (0: on the grid)
#   box   share of its surface within 10 degrees of one of the six box directions once turned by `off` (1.0: a clean box)
#   wob   degrees its near-flat faces wander about their box direction (area-weighted RMS; a hard-surface model: under 2)
# and two pictures: <out>/<name>_iso.png (the game's view: 45 round, 30 down) and <out>/<name>_top.png (straight down).
# Writes <out>/props.json. Reads only.
import bpy, sys, math, json, os
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
out = os.path.abspath(a[0])  # (Blender resolves a relative render path against the drive's root)
os.makedirs(out, exist_ok=True)
res = []


def scene_setup():
    sc = bpy.context.scene
    eng = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in eng else 'BLENDER_EEVEE'
    sc.render.resolution_x = 420
    sc.render.resolution_y = 420
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.30, 0.31, 0.34, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(20))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    try:
        sc.view_settings.view_transform = 'Standard'
    except Exception:
        pass
    return sc, cam


for src in a[1:]:
    name = os.path.splitext(os.path.basename(src))[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    try:
        bpy.ops.import_scene.gltf(filepath=src)
    except Exception as e:
        res.append({"name": name, "error": str(e)})
        continue
    sc, cam = scene_setup()
    objs = [o for o in sc.objects if o.type == 'MESH']
    for m in bpy.data.materials:  # (hard pixels, as the game draws them)
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE':
                    n.interpolation = 'Closest'
    mn = Vector((1e9,) * 3)
    mx = Vector((-1e9,) * 3)
    tris = 0
    area = 0.0
    uv_area = 0.0
    c4 = 0.0
    s4 = 0.0
    faces = []  # (normal, area)
    for o in objs:
        me = o.data
        mw = o.matrix_world
        nm = mw.to_3x3().inverted().transposed()
        me.calc_loop_triangles()
        uv = me.uv_layers.active.data if me.uv_layers.active else None
        for v in me.vertices:
            w = mw @ v.co
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
        for t in me.loop_triangles:
            p = [mw @ me.vertices[i].co for i in t.vertices]
            cr = (p[1] - p[0]).cross(p[2] - p[0])
            ar = cr.length * 0.5
            if ar < 1e-9:
                continue
            n = cr.normalized()
            tris += 1
            area += ar
            faces.append((n, ar))
            if uv:
                q = [uv[i].uv for i in t.loops]
                uv_area += abs((q[1] - q[0]).cross(q[2] - q[0])) * 0.5
            if abs(n.z) < 0.3:  # an upright face: its direction round the vertical, folded to a quarter turn
                th = math.atan2(n.y, n.x)
                c4 += math.cos(4 * th) * ar
                s4 += math.sin(4 * th) * ar
    off = math.degrees(math.atan2(s4, c4) / 4.0) if (c4 or s4) else 0.0
    ro = math.radians(off)
    axes = [Vector((math.cos(ro), math.sin(ro), 0)), Vector((-math.sin(ro), math.cos(ro), 0)), Vector((0, 0, 1))]
    box = 0.0
    wob_n = 0.0
    wob_a = 0.0
    for n, ar in faces:
        best = max(abs(n.dot(ax)) for ax in axes)
        ang = math.degrees(math.acos(min(1.0, best)))
        if ang < 10.0:
            box += ar
        if ang < 20.0:
            wob_n += ang * ang * ar
            wob_a += ar
    tex = []
    px = 0.0
    for im in bpy.data.images:
        if im.size[0] > 0 and im.name not in ("Render Result", "Viewer Node"):
            tex.append([im.name, im.size[0], im.size[1]])
            px = max(px, im.size[0] * im.size[1])
    dens = math.sqrt(uv_area * px / area) if area > 0 and uv_area > 0 else 0.0
    size = mx - mn
    res.append({"name": name, "size": [round(size.x, 2), round(size.y, 2), round(size.z, 2)], "tris": tris,
                "tex": tex, "px_per_m": round(dens), "off": round(off, 1), "box": round(box / area, 3) if area else 0,
                "wob": round(math.sqrt(wob_n / wob_a), 2) if wob_a else 0})
    ctr = (mn + mx) / 2
    r = max(size.length, 0.2)
    cam.data.ortho_scale = r * 1.05
    for tag, rot, d in (("iso", (math.radians(60), 0, math.radians(45)), None), ("top", (0, 0, 0), None)):
        cam.rotation_euler = rot
        cam.location = ctr + cam.rotation_euler.to_matrix() @ Vector((0, 0, r * 3))
        cam.data.ortho_scale = (r if tag == "iso" else max(size.x, size.y, 0.2)) * 1.08
        sc.render.filepath = os.path.join(out, f"{name}_{tag}.png")
        bpy.ops.render.render(write_still=True)
    print("PROP", json.dumps(res[-1]))
json.dump(res, open(os.path.join(out, "props.json"), "w"), indent=1)
print("DONE", len(res))
