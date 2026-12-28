"""Prints the armatures, key bone positions and meshes in GLB files, as Blender sees them.
Usage: blender -b --python tools/blender/inspect_rigs.py -- file1.glb [file2.glb ...]
"""
import sys
import bpy

files = sys.argv[sys.argv.index("--") + 1:]
for path in files:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    print("==", path)
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE":
            print(f"  armature {ob.name!r} loc={tuple(round(v, 3) for v in ob.location)} scale={tuple(round(v, 3) for v in ob.scale)} rot={tuple(round(v, 3) for v in ob.rotation_euler)} bones={len(ob.data.bones)}")
            for name in ("root", "Root", "DEF-hips", "pelvis", "DEF-head", "head", "DEF-upper_arm.L", "upperarm_l", "DEF-forearm.L", "lowerarm_l", "DEF-hand.L", "hand_l", "DEF-thigh.L", "thigh_l", "DEF-foot.L", "foot_l"):
                b = ob.data.bones.get(name)
                if b:
                    h = ob.matrix_world @ b.head_local
                    t = ob.matrix_world @ b.tail_local
                    print(f"    {name:18s} head=({h.x:.3f},{h.y:.3f},{h.z:.3f}) tail=({t.x:.3f},{t.y:.3f},{t.z:.3f}) parent={b.parent.name if b.parent else None}")
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    print(f"  meshes: {len(meshes)}; e.g. " + ", ".join(f"{m.name}({len(m.data.polygons)}f)" for m in meshes[:6]))
    print(f"  actions: {len(bpy.data.actions)}")
