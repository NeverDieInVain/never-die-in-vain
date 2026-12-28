# The Developer's notes on their Type-89 Meshy model (models-inbox/dev/t89_dev.glb), 2026-10-13: the thigh
# guards are oversized and, with the codpiece and the chest / cockpit block, stick out too far; their target
# side view pulls all three in (the chest over the hips, guards and codpiece close to the body, a slimmer
# front-to-back silhouette). Done here on the raw model, before the build (tools/blender/t89n_build.py), as
# smooth weighted moves of the welded surface (no cut, nothing torn):
#   chest      the cockpit block's front (ahead of the chest's front line) pressed back: CHEST_K of its depth
#   hip front  everything ahead of the thighs' front line (the guards, the long slab over the thigh, the
#              codpiece) pressed back: HIP_K of its depth
#   guards     what hangs in front of the thighs below the hip, shortened up toward the hip (GUARD_Z) and
#              narrowed about its own middle (GUARD_X): the guards read ~75-80% of their size
#   blender -b --python tools/blender/t89n_dev_edit.py -- IN.glb OUT.glb [--render=DIR]
# Raw Meshy coordinates: +x the machine's left, -y its front, z up (soles at -0.952).
import bpy, bmesh, sys, os, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = a[0], a[1]
RENDER = next((x[9:] for x in a if x.startswith("--render=")), "")

CHEST_K = 0.35  # the chest's projection ahead of its front line kept
CHEST_LINE = -0.05
HIP_K = 0.4  # the hip front's projection ahead of the thighs' front line kept
HIP_LINE = -0.105
GUARD_S = 0.78  # the thigh guards' size kept
GUARD_HINGE = (0.2, 0.46, 0.0)  # their hinge at the hip: |x|, z, y


def ramp(v, lo, hi):
    """0 at lo .. 1 at hi (either order), smooth."""
    t = max(0.0, min(1.0, (v - lo) / (hi - lo)))
    return t * t * (3 - 2 * t)


def box_w(v, lo, hi, f):
    """1 inside [lo, hi], falling to 0 over f outside."""
    return ramp(v, lo - f, lo) * ramp(v, hi + f, hi)


STATS = []


def edit(p):
    x, y, z = p.x, p.y, p.z
    ax = abs(x)
    # the thigh guards (the "US" hip boxes and the panel under them, over the front of each thigh):
    # scaled about their hinge at the hip (GUARD_HINGE: x from the middle, z at the top), GUARD_S
    g = box_w(ax, 0.075, 0.345, 0.025) * box_w(z, 0.06, 0.47, 0.03)
    g *= ramp(z, 0.18, 0.24) * ramp(y, 0.04, 0.0) + (1.0 - ramp(z, 0.18, 0.24)) * ramp(y, -0.115, -0.14)
    if g > 0:
        STATS.append((z, y, x))
        cx = GUARD_HINGE[0] if x > 0 else -GUARD_HINGE[0]
        x = x + g * ((cx + (x - cx) * GUARD_S) - x)
        z = z + g * ((GUARD_HINGE[1] + (z - GUARD_HINGE[1]) * GUARD_S) - z)
        y = y + g * ((GUARD_HINGE[2] + (y - GUARD_HINGE[2]) * GUARD_S) - y)
    # chest / cockpit block: its projection ahead of the chest's front line pressed back
    w = box_w(ax, -1, 0.14, 0.04) * box_w(z, 0.49, 0.80, 0.03) * ramp(y, CHEST_LINE + 0.01, CHEST_LINE - 0.02)
    if w > 0:
        y = y + w * ((CHEST_LINE + (y - CHEST_LINE) * CHEST_K) - y)
    # the hip front (codpiece, the guards' faces): pressed back toward the thighs' front line
    w = box_w(ax, -1, 0.35, 0.03) * box_w(z, -0.25, 0.46, 0.03) * ramp(y, HIP_LINE + 0.01, HIP_LINE - 0.02)
    if w > 0:
        y = y + w * ((HIP_LINE + (y - HIP_LINE) * HIP_K) - y)
    return Vector((x, y, z))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
o = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
o.data.transform(o.matrix_world)
o.matrix_world.identity()
moved = 0
for v in o.data.vertices:
    q = edit(v.co)
    if (q - v.co).length > 1e-6:
        moved += 1
    v.co = q
o.data.update()
print("EDIT guard verts", len(STATS), "z", min(t[0] for t in STATS) if STATS else None, max(t[0] for t in STATS) if STATS else None)
print("EDIT moved", moved, "of", len(o.data.vertices), "vertices")
bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", export_yup=True)
print("EDIT wrote", DST)
