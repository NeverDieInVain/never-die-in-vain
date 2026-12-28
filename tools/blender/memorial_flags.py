"""THE MEMORIAL'S FLAGS (the Developer 2026-10-30: "put a japanese flag and a shogunate flag if you can find one
suitable for muv luv lore"): two parade flags on gilt-topped poles for the lobby's Hall of Heroes, standing either end
of the granite wall. The Empire's Hinomaru, and the Shogunate's: the historical Tokugawa ensign (white, black, white),
the Shogun's government in Muv-Luv being the Seii Taishogun's.

  blender -b --python tools/blender/memorial_flags.py   -> assets/iso/props/flag_jp.glb, flag_shogun.glb

Built here, not by Meshy: a pole (steel, weighted round foot, gilt spear finial), the cloth a rippled sheet hung from
the pole along +x, drooping a little at the fly, both faces textured (assets/iso/tex/flag_cloth_<name>.png, drawn here
at the kit's ~64 texels a metre, nearest sampling), a gold fringe round its free edges. Front to -y as every prop.
"""
import math, os, sys
import bpy
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

ROOT = K.ROOT
TEX = os.path.join(ROOT, "assets", "iso", "tex")
PROPS = os.path.join(ROOT, "assets", "iso", "props")
W, H = 72, 48  # the cloth's texels (1.05 x 0.7 m)
CW, CH = 1.05, 0.7
POLE_H = 2.5
TOP = 2.3  # m: the cloth's top edge at the pole


def cloth_png(name, paint):
    img = np.ones((H, W, 3))
    paint(img)
    x = np.arange(W)
    img *= (0.94 + 0.06 * np.cos(x / W * math.pi * 6.0))[None, :, None]  # (the weave's soft folds, also the ripples)
    path = os.path.join(TEX, "flag_cloth_%s.png" % name)
    im = bpy.data.images.new("cloth_" + name, W, H, alpha=True)
    px = np.ones((H, W, 4))
    px[:, :, :3] = img[::-1]
    im.pixels = px.ravel()
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    return path


def hinomaru(img):
    img[:] = (0.96, 0.95, 0.92)
    yy, xx = np.mgrid[0:H, 0:W]
    disc = (xx - (W - 1) / 2.0) ** 2 + (yy - (H - 1) / 2.0) ** 2 <= (H * 0.3) ** 2  # (the disc: 3/5 of the height)
    img[disc] = (0.74, 0.0, 0.18)


def shogun(img):
    img[:] = (0.96, 0.95, 0.92)
    img[H // 3: H - H // 3] = (0.07, 0.07, 0.08)


def mat(name, rgb, metal=0.0, rough=0.5):
    m = K.mat(name, color=(rgb[0], rgb[1], rgb[2], 1.0), rough=rough)
    bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Metallic"].default_value = metal
    return m


def cloth_mat(name, path):
    m = K.mat_file("cloth_" + name, path, rough=0.95)
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            n.interpolation = "Closest"
    m.use_backface_culling = False
    return m


def part(mesh_op, name, m, **kw):
    mesh_op(**kw)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    return o


def flag(name, paint):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    steel = mat("steel", (0.55, 0.57, 0.6), 0.8, 0.35)
    gold = mat("gold", (0.85, 0.66, 0.3), 0.9, 0.3)
    root = bpy.data.objects.new("flag_" + name, None)
    bpy.context.collection.objects.link(root)
    bits = [
        part(bpy.ops.mesh.primitive_cylinder_add, "foot", steel, vertices=16, radius=0.17, depth=0.05, location=(0, 0, 0.025)),
        part(bpy.ops.mesh.primitive_cone_add, "foot_cone", steel, vertices=16, radius1=0.12, radius2=0.035, depth=0.12, location=(0, 0, 0.11)),
        part(bpy.ops.mesh.primitive_cylinder_add, "pole", steel, vertices=10, radius=0.02, depth=POLE_H, location=(0, 0, POLE_H / 2)),
        part(bpy.ops.mesh.primitive_uv_sphere_add, "ball", gold, segments=10, ring_count=6, radius=0.04, location=(0, 0, POLE_H + 0.03)),
        part(bpy.ops.mesh.primitive_cone_add, "spear", gold, vertices=4, radius1=0.045, radius2=0.0, depth=0.16, location=(0, 0, POLE_H + 0.14)),
    ]
    # the cloth: a grid off the pole along +x, rippled in y, its fly drooping
    nx, nz = 24, 10
    verts, uvs, faces = [], [], []
    for j in range(nz + 1):
        for i in range(nx + 1):
            u, v = i / nx, j / nz
            x = 0.03 + u * CW
            y = 0.06 * math.sin(u * math.pi * 3.0) * u ** 0.6
            z = TOP - (1.0 - v) * CH - 0.14 * u ** 1.6
            verts.append((x, y, z))
            uvs.append((u, v))
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    me = bpy.data.meshes.new("cloth")
    me.from_pydata(verts, [], faces)
    uvl = me.uv_layers.new()
    for poly in me.polygons:
        for li in poly.loop_indices:
            uvl.data[li].uv = uvs[me.loops[li].vertex_index]
    me.materials.append(cloth_mat(name, cloth_png(name, paint)))
    for poly in me.polygons:
        poly.use_smooth = True
    cl = bpy.data.objects.new("cloth", me)
    bpy.context.collection.objects.link(cl)
    bits.append(cl)
    # the gold fringe along the free edges: the bottom and the fly
    fringe = []
    for i in range(nx + 1):
        fringe.append(verts[i])
    for j in range(nz + 1):
        fringe.append(verts[j * (nx + 1) + nx])
    fv, ff = [], []
    for k in range(len(fringe) - 1):
        if k == nx:  # (the corner: bottom row ends, fly begins)
            continue
        p, q = fringe[k], fringe[k + 1]
        n = len(fv)
        drop = (0, 0, -0.035) if k < nx else (0.035, 0, 0)
        fv += [p, q, tuple(q[t] + drop[t] for t in range(3)), tuple(p[t] + drop[t] for t in range(3))]
        ff.append((n, n + 1, n + 2, n + 3))
    fm = bpy.data.meshes.new("fringe")
    fm.from_pydata(fv, [], ff)
    g2 = mat("fringe", (0.85, 0.66, 0.3), 0.6, 0.5)
    g2.use_backface_culling = False
    fm.materials.append(g2)
    fo = bpy.data.objects.new("fringe", fm)
    bpy.context.collection.objects.link(fo)
    bits.append(fo)
    for b in bits:
        b.parent = root
    bpy.ops.object.select_all(action="DESELECT")
    for o in [root] + bits:
        o.select_set(True)
    path = os.path.join(PROPS, "flag_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True,
                              export_lights=False, export_cameras=False)
    print("exported", os.path.relpath(path, ROOT))


flag("jp", hinomaru)
flag("shogun", shogun)
