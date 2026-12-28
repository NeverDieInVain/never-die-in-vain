"""V3's sword fists (the Developer 2026-10-15: the sword was held in the rifle's hand, its trigger finger
out): a closed fist round the Type-79's grip, all four fingers wrapped, the thumb closed over the index,
kept close to V3's bare hands (the Developer: the same palm block, navy back plate and knuckle
guard, the same finger segments and joint drums, the machine's own colours), in their style (tools/blender/v3_torso.py: segmented fingers on dark joint drums, a navy plate
on the back of the hand, the knuckle guard).

Frame (Godot axes): the fist's own, the sword's: the grip's axis along +y (toward the guard), the grip's
middle at the origin, the edge's side -z (the front). The right hand's back faces +x (out), its fingers
curl round the front (-z) to finish on the -x side; the left hand is its mirror (x flipped). The grip
it closes on is GRIP_R thick (the sword at scale 1; MechV3 scales the fists with the sword's square root).

Run: blender -b --python tools/blender/v3_sword_fist.py [-- --shots=<dir>]
Out: assets/tsf/v3/v3_sword_fist.glb (objects "fistr_<colour>", "fistl_<colour>": fr frame, dk navy,
groove the joints).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_sword_fist.glb")
GRIP_R = 0.21
COL = {"fr": (0.2, 0.22, 0.27), "dk": (0.17, 0.2, 0.28), "groove": (0.09, 0.1, 0.12), "lt": (0.84, 0.83, 0.78)}

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


def add(bm, key):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(key, [])
    for f in bm.faces:
        out += [v.co.copy() for v in f.verts]
    bm.free()


def hull(pts, key, bevel=0.03):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    if bevel > 0.0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.5]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    add(bm, key)


def drum(c, r, ln, axis, key, sides=6):
    """A short cylinder (a joint drum) at c along axis ("y" or a unit Vector), radius r, length ln."""
    a = Vector((0, 1, 0)) if axis == "y" else Vector(axis).normalized()
    u = a.orthogonal().normalized()
    v = a.cross(u)
    pts = []
    for k in range(sides):
        t = 2 * math.pi * k / sides
        for s in (-0.5, 0.5):
            pts.append(Vector(c) + (u * math.cos(t) + v * math.sin(t)) * r + a * (s * ln))
    hull(pts, key, 0.0)


def around(t, r, y):
    """A point on a circle round the grip (in x / z) at angle t (deg: 0 the hand's back side +x, 90 the
    front -z, 180 the far side -x), radius r, height y."""
    a = math.radians(t)
    return Vector((r * math.cos(a), y, -r * math.sin(a)))


def build(side, tag):
    """One fist (side +1 right, -1 left: x mirrored)."""
    def m(p):
        return Vector((side * p.x, p.y, p.z))

    key = lambda col: "fist%s_%s" % (tag, col)
    # The back of the hand: a block on the outer side (+x), the palm round the grip's back; a navy plate
    # on it, the knuckle guard along its front edge.
    back = [Vector((x, y, z)) for x in (GRIP_R + 0.02, GRIP_R + 0.32) for y in (-0.5, 0.5) for z in (-0.22, 0.42)]
    hull([m(p) for p in back], key("fr"), 0.05)
    plate = [Vector((x, y, z)) for x in (GRIP_R + 0.3, GRIP_R + 0.42) for (y, zs) in ((-0.42, (-0.12, 0.34)), (0.44, (-0.16, 0.36))) for z in zs]
    hull([m(p) for p in plate], key("dk"), 0.04)
    palm = [around(t, rr, y) for t in (-110.0, -60.0, -5.0) for rr in (GRIP_R + 0.02, GRIP_R + 0.2) for y in (-0.48, 0.48)]
    hull([m(p) for p in palm], key("fr"), 0.04)
    guard = [around(t, GRIP_R + rr, y) for t in (-5.0, 35.0) for rr in (0.12, 0.3) for y in (-0.52, 0.52)]
    hull([m(p) for p in guard], key("dk"), 0.04)
    # Four fingers round the grip's front (a little apart along it, the index at the top, the little
    # finger shorter), three segments each on joint drums.
    for j, (y, f) in enumerate(((0.36, 1.0), (0.12, 1.02), (-0.12, 0.98), (-0.36, 0.86))):
        r = GRIP_R + 0.08
        cuts = [25.0, 95.0, 160.0, 160.0 + 70.0 * f]  # (round the front and well onto the far side)
        for a in range(3):
            t0, t1 = cuts[a], cuts[a + 1]
            th = 0.075 - 0.0075 * a  # (radial half thickness, thinning to the tip: the bare hand's 0.15 / 0.135 / 0.12)
            hw = 0.1 * (0.9 if j == 3 else 1.0)
            pts = []
            for t in (t0 + 3.0, t1 - 3.0):
                for rr in (r - th, r + th):
                    for dy in (-hw, hw):
                        pts.append(around(t, rr, y + dy))
            hull([m(p) for p in pts], key("fr"), 0.03)
            drum(m(around(t0, r, y)), 0.085 - a * 0.01, 0.19, "y", key("groove"))
    # The thumb: from the palm's front corner up over the index finger's back, closed across the grip.
    th0 = around(-25.0, GRIP_R + 0.16, 0.48)
    th1 = around(30.0, GRIP_R + 0.2, 0.56)
    th2 = around(95.0, GRIP_R + 0.17, 0.52)
    for (p0, p1, w) in ((th0, th1, 0.13), (th1, th2, 0.11)):
        pts = []
        for p in (p0, p1):
            pts += [p + Vector((dx, dy, dz)) for dx in (-w, w) for dy in (-0.09, 0.09) for dz in (-w * 0.6, w * 0.6)]
        hull([m(p) for p in pts], key("fr"), 0.03)
    drum(m(th1), 0.08, 0.2, "y", key("groove"))


build(1.0, "r")
build(-1.0, "l")

# --- Out (Godot (x, y, z) -> Blender (x, -z, y)) ----------------------------------------------------
sc = bpy.context.scene
tris = 0
for name, t in tris_out.items():
    col = name.split("_", 1)[1]
    me = bpy.data.meshes.new(name)
    vs = [(p.x, -p.z, p.y) for p in t]
    me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
    me.validate()
    for poly in me.polygons:
        poly.use_smooth = False
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = COL[col] + (1.0,)
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    o.color = COL[col] + (1.0,)
    sc.collection.objects.link(o)
    tris += len(vs) // 3
# A stand-in grip for the shots only (not exported: added after).
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 SWORD FIST: %s (%d triangles, both)" % (OUT, tris))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    bpy.ops.mesh.primitive_cylinder_add(radius=GRIP_R, depth=2.6, location=(0, 0, 0))
    g = bpy.context.active_object
    g.color = (0.07, 0.07, 0.08, 1.0)
    for o in sc.objects:
        if o.name.startswith("fistl"):
            o.location.x -= 1.6
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 900, 600
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.4
    os.makedirs(shots, exist_ok=True)
    for view, loc in (("front", (-0.8, -6.0, 0.4)), ("q34", (3.5, -4.0, 2.5)), ("top", (-0.8, 0.0, 6.0)), ("back", (-0.8, 6.0, 0.4))):
        cam.location = loc
        tgt = Vector((-0.8, 0, 0))
        cam.rotation_euler = (tgt - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "fist_%s.png" % view)
        bpy.ops.render.render(write_still=True)
