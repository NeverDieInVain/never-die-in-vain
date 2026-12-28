"""The Kagerou's forearm knife, a tidy placeholder (the Developer 2026-10-20: the Type-65 in the sheath had huge
ridged bumps and its point clipped through the scabbard): a slim clipped-point blade with a fuller, a small
guard, a low-profile grip with a fine shallow diagonal groove pattern, a pommel cap. Sized to the scabbard
(tools/blender/k89_torso.py FORE_DAGGER): the blade 1.5 m and at most 0.36 deep, so it stays inside.

Frame: metres, Godot's axes, as the Type-65: the grip's axis along y (the pommel down), the handle's middle at
the origin, the blade up +y, its flat across x (thin in x), the spine +z, the edge -z.
Colours: steel (the blade), fr (the guard, pommel), grip (dark), groove (the pattern).

Run: blender -b --python tools/blender/k89_sheath_knife.py [-- --shots=<dir>]
Out: assets/tsf/k89/k89_knife.glb (objects "knife_<colour>"), assets/tsf/k89/src/k89_knife.blend
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_knife.glb")
H0, H1 = -0.5, 0.5  # the handle (y)
GUARD = (0.5, 0.6)
BL = 1.5  # the blade's length past the guard
BD = 0.34  # its depth (z, spine to edge)
BT = 0.07  # its thickness (x)

bpy.ops.wm.read_factory_settings(use_empty=True)
pieces = []


def hull(pts, col):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    pieces.append((bm, col))


# --- The blade: a flat clipped-point profile (z across), bevelled to an edge (-z), a fuller groove ---------
y0 = GUARD[1]
prof = [(y0, 0.17), (y0, -0.17), (y0 + BL * 0.72, -0.17), (y0 + BL, 0.04), (y0 + BL * 0.82, 0.17)]  # (y, z): spine, edge, the clip
# the body: full thickness down the spine half, thinning to the edge
spine = [(sx * BT * 0.5, y, z) for sx in (-1, 1) for (y, z) in prof if z > -0.05]
edge = [(0.0, y, z) for (y, z) in prof if z <= -0.05] + [(0.0, y0 + BL, 0.04)]
hull(spine + [(sx * BT * 0.5, y, 0.0) for sx in (-1, 1) for y in (y0, y0 + BL * 0.85)] + edge, "steel")
for sx in (-1, 1):  # the fuller, a shallow dark groove down each face near the spine
    hull([(sx * (BT * 0.5 + 0.004), y, z) for y in (y0 + 0.12, y0 + BL * 0.62) for z in (0.06, 0.11)] +
         [(sx * (BT * 0.5 - 0.01), y, z) for y in (y0 + 0.12, y0 + BL * 0.62) for z in (0.06, 0.11)], "groove")
# --- The guard, the handle, the pommel (stylised, the Developer 2026-10-20) ---------------------------------
def octa(y, rx, rz):
    """An octagonal section of the grip at y, half widths rx (x) and rz (z), corners cut."""
    c = 0.3
    return [(rx, y, rz * (1 - c)), (rx * (1 - c), y, rz), (-rx * (1 - c), y, rz), (-rx, y, rz * (1 - c)),
            (-rx, y, -rz * (1 - c)), (-rx * (1 - c), y, -rz), (rx * (1 - c), y, -rz), (rx, y, -rz * (1 - c))]


# the guard: swept, thicker at the spine, a short quillon dropping forward under the edge
hull([(x, y, z) for x in (-0.12, 0.12) for (y, z) in ((GUARD[0], 0.2), (GUARD[1], 0.2), (GUARD[0], -0.2), (GUARD[1], -0.16))]
     + [(x, GUARD[0] - 0.06, -0.3) for x in (-0.08, 0.08)] + [(x, GUARD[0] + 0.02, -0.3) for x in (-0.08, 0.08)], "fr")
# the ferrule: a metal band below the guard
hull(octa(GUARD[0], 0.105, 0.15) + octa(GUARD[0] - 0.12, 0.1, 0.145), "fr")
# the grip: an octagonal body, a slight swell for the palm, tapering to the pommel
gp = [(GUARD[0] - 0.12, 0.092, 0.135), (0.1, 0.1, 0.15), (-0.2, 0.098, 0.145), (H0 + 0.05, 0.088, 0.128)]
for (ya, ra, za), (yb, rb, zb) in zip(gp, gp[1:]):
    hull(octa(ya, ra, za) + octa(yb, rb, zb), "grip")
# the grip scales: an inset panel each side carrying the fine diagonal groove pattern
for sx in (-1, 1):
    hull([(sx * xx, y, z) for xx in (0.085, 0.103) for y in (GUARD[0] - 0.18, H0 + 0.12) for z in (-0.09, 0.09)], "grip2")
    for j in range(8):
        yc = GUARD[0] - 0.24 - j * 0.1
        hull([(sx * xx, yc + dz * 0.25 + dy, dz) for xx in (0.1, 0.108) for dz in (-0.08, 0.08) for dy in (-0.011, 0.011)], "groove")
# the pommel: angled, steel (plain: the Developer, "not a super fancy thing")
hull(octa(H0 + 0.05, 0.1, 0.145) + [(x, H0 - 0.14, z) for x in (-0.09, 0.09) for z in (-0.12, 0.06)] + [(x, H0 - 0.06, 0.15) for x in (-0.09, 0.09)], "fr")

# --- Into Blender --------------------------------------------------------------------------------------
COL = {"steel": (0.62, 0.63, 0.65), "fr": (0.3, 0.31, 0.33), "grip": (0.1, 0.1, 0.11), "grip2": (0.16, 0.15, 0.13), "groove": (0.05, 0.05, 0.055)}
# (one mesh, its parts' colours as "Col", UV-unwrapped and baked with the blades' steel bake (steel_bake.py: the
# Type-79's / Type-65's): brushed steel, bright worn edges, scratches along the blade, grime and AO; the Developer
# 2026-10-20: a better texture for the knife)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import steel_bake  # noqa: E402

sc = bpy.context.scene
tris = 0
parts = []
for bm, col in pieces:
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.verts.index_update()
    verts = [(v.co.x, -v.co.z, v.co.y) for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    me = bpy.data.meshes.new("knife_" + col)
    me.from_pydata(verts, [], faces)
    me.validate()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in ca.data:
        d.color = COL[col] + (1.0,)
    o = bpy.data.objects.new(me.name, me)
    sc.collection.objects.link(o)
    parts.append(o)
    tris += len(faces)
for o in sc.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
knife = bpy.context.view_layer.objects.active
knife.name = knife.data.name = "knife"
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for poly in knife.data.polygons:
    poly.use_smooth = False
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.device = "CPU"
PNG = os.path.join(os.path.dirname(OUT), "k89_knife_albedo.png")
steel_bake.bake(knife, PNG, os.path.join(ROOT, "assets", "tsf", "v3", "src", "t79_steel_tile.png"), tex=512, tile_m=1.0,
                edge_r=0.012, ao_d=0.12)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "k89_knife.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("K89 KNIFE: %s (%d triangles)" % (OUT, tris))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 600, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(shots, exist_ok=True)
    for name, loc in (("side", (5.0, 0.0, 0.6)), ("quarter", (3.5, -3.0, 1.0))):
        cam.location = loc
        cam.rotation_euler = (Vector((0.0, 0.0, 0.6)) - Vector(loc)).to_track_quat("-Z", "Z").to_euler()
        sc.render.filepath = os.path.join(shots, "knife_%s.png" % name)
        bpy.ops.render.render(write_still=True)
