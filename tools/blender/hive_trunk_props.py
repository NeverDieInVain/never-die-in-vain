"""THE HIVE'S TRUNK, what's in the way (the Developer 2026-11-06: "lots of environmental hazards / risk of crashing into
stuff"): the raw Meshy props (models-inbox/hive-prop-*.glb, from the approved concept sheets in art-inbox/tunnels) cleaned
to a budget, stood on their base, scaled to metres, into one kit for tools/gen_hive_trunk.py.

  blender -b --factory-startup --python tools/blender/hive_trunk_props.py -- [render=DIR]

Out: assets/hive/trunk/hive_trunk_props.glb (<name>_lod0 / _lod1, each with a dark solid core as a second surface) and
hive_trunk_props.json ({name: {w, d, h, tris}} in metres). Origin on the floor at the base's centre; the front (Meshy's) faces
Godot's +z, so a prop placed with a piece's frame looks back along the way you came.
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGS = dict(a.split("=", 1) for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []))
# name: (height m, or width when wide, tris)
PROPS = {
    "column": {"h": 190.0},
    "spindle": {"h": 130.0},
    "slab": {"w": 170.0},
    "arches": {"h": 170.0},
    "ovoids": {"h": 75.0},
    "gate_drum": {"wh": (270.0, 235.0)},
    "gate_open": {"wh": (270.0, 235.0), "core": False},
    "gate_shell": {"wh": (270.0, 235.0)},
}
# (set=factory: the factory caverns' machines and the deep defences, the Developer 2026-11-06, concepts art-inbox/hive-factory-machines-r5, hive-defences-r1.
# "cut": only what's under this share of its height (the turret's tail is the game's own, a cord like the Fort-class's)
# "hole": a copy, <name>_open, with its middle gone: the sealer shot through)
FACTORY = {
    "crusher": {"h": 150.0, "file": "hive-factory-crusher", "core": False},
    "conveyor": {"w": 420.0, "file": "hive-factory-conveyor", "core": False},
    "lattice": {"h": 190.0, "file": "hive-factory-lattice", "core": False},
    "tower": {"h": 200.0, "file": "hive-factory-tower", "core": False},
    "vats": {"h": 150.0, "file": "hive-factory-vats", "core": False},
    "conduits": {"h": 170.0, "file": "hive-factory-conduits", "core": False},
    "pustules": {"h": 34.0, "file": "hive-factory-pustules", "core": False},
    "turret": {"h": 60.0, "file": "hive-factory-turret", "core": False, "cut": 0.42},
    "sealer": {"wh": (280.0, 262.0), "file": "hive-factory-sealer", "core": False, "hole": 0.62},
}
FACTORY_SET = ARGS.get("set") == "factory"
KIT_NAME = "hive_factory_props" if FACTORY_SET else "hive_trunk_props"
if FACTORY_SET:
    PROPS = FACTORY
TEX = 1024
TRIS0 = 45000 if FACTORY_SET else 12000  # near (the Developer 2026-11-06, "lots of seams, see through": cut to 4-6k they came apart; the factory's thin roots shred under 40k)
TRIS1 = 12000 if FACTORY_SET else 3000  # far
CORE_TRIS = 1500
OUT = "assets/hive/trunk"


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def clean(name, spec):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath("models-inbox/%s.glb" % spec.get("file", "hive-prop-" + name.replace("_", "-"))))
    o = [x for x in bpy.data.objects if x not in before and x.type == "MESH"][0]
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    v = np.zeros(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3)
    lo, hi = v.min(0), v.max(0)
    size = hi - lo
    # (base on the floor, centred)
    mx = Matrix.Translation(Vector((-(lo[0] + hi[0]) * 0.5, -(lo[1] + hi[1]) * 0.5, -lo[2])))
    if "wh" in spec:
        sc = Matrix.Diagonal((spec["wh"][0] / size[0], min(spec["wh"][0], spec["wh"][1]) / size[0], spec["wh"][1] / size[2], 1.0))
    elif "w" in spec:
        k = spec["w"] / max(size[0], size[1])
        sc = Matrix.Scale(k, 4)
    else:
        sc = Matrix.Scale(spec["h"] / size[2], 4)
    o.data.transform(sc @ mx)
    o.data.update()
    for x in list(bpy.data.objects):
        if x not in before and x is not o:
            bpy.data.objects.remove(x)
    if "cut" in spec:
        cut_above(o, spec["cut"])
    core = make_core(o, spec) if spec.get("core", True) else None
    far = o.copy()
    far.data = o.data.copy()
    bpy.context.scene.collection.objects.link(far)
    out = []
    for ob, tr, nm in ((o, TRIS0, name + "_lod0"), (far, TRIS1, name + "_lod1")):
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio = min(1.0, tr / max(1, tris(ob)))
        bpy.ops.object.modifier_apply(modifier="d")
        for pl in ob.data.polygons:
            pl.use_smooth = True
        if core is not None:
            c2 = core.copy()
            c2.data = core.data.copy()
            bpy.context.scene.collection.objects.link(c2)
            bpy.ops.object.select_all(action="DESELECT")
            c2.select_set(True)
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.join()
        ob.name = nm
        ob.data.name = nm
        out.append(ob)
    if core is not None:
        bpy.data.objects.remove(core)
    return out


def cut_above(o, share):
    """Everything over this share of its height gone."""
    import bmesh
    zs = [v.co.z for v in o.data.vertices]
    top = min(zs) + (max(zs) - min(zs)) * share
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if sum(v.co.z for v in f.verts) / len(f.verts) > top], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def holed(o, name, share):
    """A copy with the disc's middle gone (it's upright, facing along Y): what's left when it's been shot through."""
    import bmesh
    c = o.copy()
    c.data = o.data.copy()
    bpy.context.scene.collection.objects.link(c)
    xs = [v.co.x for v in c.data.vertices]
    zs = [v.co.z for v in c.data.vertices]
    cx, cz = (min(xs) + max(xs)) * 0.5, (min(zs) + max(zs)) * 0.5
    rr = (max(xs) - min(xs)) * 0.5 * share
    bm = bmesh.new()
    bm.from_mesh(c.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if math.hypot(f.calc_center_median().x - cx, f.calc_center_median().z - cz) < rr], context="FACES")
    bm.to_mesh(c.data)
    bm.free()
    c.name = name
    c.data.name = name
    return c


def make_core(o, spec):
    """THE CORE: a dark solid just inside the plates, so what's between them is rock, never the far side of the tunnel.
    A voxel skin of the shape pulled in a little, so an arch keeps its hole."""
    c = o.copy()
    c.data = o.data.copy()
    bpy.context.scene.collection.objects.link(c)
    bpy.ops.object.select_all(action="DESELECT")
    c.select_set(True)
    bpy.context.view_layer.objects.active = c
    d = c.dimensions
    r = c.modifiers.new("r", "REMESH")
    r.mode = "VOXEL"
    r.voxel_size = max(d.x, d.y, d.z) / 45.0
    bpy.ops.object.modifier_apply(modifier="r")
    s = c.modifiers.new("s", "DISPLACE")
    s.strength = -max(d.x, d.y, d.z) * 0.012
    s.mid_level = 0.0
    bpy.ops.object.modifier_apply(modifier="s")
    m = c.modifiers.new("d", "DECIMATE")
    m.ratio = min(1.0, CORE_TRIS / max(1, tris(c)))
    bpy.ops.object.modifier_apply(modifier="d")
    c.data.materials.clear()
    mat = bpy.data.materials.get("hive_core") or bpy.data.materials.new("hive_core")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.012, 0.013, 0.014, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    c.data.materials.append(mat)
    return c


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs, info = [], {}
    for name, spec in PROPS.items():
        o, far = clean(name, spec)
        objs += [o, far]
        if "hole" in spec:
            objs.append(holed(o, name + "_open_lod0", spec["hole"]))
            objs.append(holed(far, name + "_open_lod1", spec["hole"]))
        d = o.dimensions
        info[name] = {"w": round(d.x, 1), "d": round(d.y, 1), "h": round(d.z, 1), "tris": tris(o), "tris_far": tris(far)}
    print("props", info)
    for img in bpy.data.images:
        if max(img.size) > TEX:
            img.scale(TEX, TEX)
            img.pack()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(OUT, KIT_NAME + ".glb")), use_selection=True, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=85)
    json.dump(info, open(os.path.join(OUT, KIT_NAME + ".json"), "w"), indent=1)
    if ARGS.get("render"):
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.light = "STUDIO"
        sc.display.shading.color_type = "TEXTURE"
        sc.display.shading.show_backface_culling = False
        sc.render.resolution_x, sc.render.resolution_y = 1600, 800
        x = 0.0
        for o in objs:
            o.location = (x, 0, 0)
            x += o.dimensions.x + 40.0
        cam = bpy.data.cameras.new("c")
        co = bpy.data.objects.new("c", cam)
        sc.collection.objects.link(co)
        sc.camera = co
        cam.lens = 35
        cam.clip_end = 50000
        co.location = (x * 0.5, -x * 0.95, 180)
        co.rotation_euler = (Vector((x * 0.5, 0, 90)) - Vector(co.location)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.abspath(ARGS["render"])
        bpy.ops.render.render(write_still=True)


main()
