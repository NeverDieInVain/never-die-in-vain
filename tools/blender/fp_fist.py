"""The cockpit's own hands (the Developer 2026-10-16: the cockpit "wrists and hands still bad": the first fists
were boxes on a dark block). Rebuilt as proper mechanical hands in V3's style (v3_sword_fist.py: segmented
fingers on joint drums, the thumb closed over them, a navy back plate and a knuckle guard), in the cockpit
forearm's colours (fp_forearm.py: off-white armour, navy, dark frame; FpArms swaps in the livery), one
closed fist each side, sized to the forearm's wrist cuff (half 0.6 x 0.54):
  - the WRIST: a frame collar seated in the cuff, a hinge drum across it, a jointed boot (three rings) and
    an actuator either side from the cuff to the palm, so the hand reads as joined to the arm at any angle;
  - the HAND: a chamfered palm block, a navy plate over the back, the navy knuckle guard over the
    knuckles (no white plating: the machine's own hands have none);
  - FOUR FINGERS of three segments on joint drums, curled round a channel across the fist (local x) at
    GRIP_Z, GRIP_R round: over the top, down the front, back underneath (the little finger shorter);
  - the THUMB: two segments from the palm's inner side across the front of the fingers.
The channel is where FpArms puts the Type-79's grip (its x along the handle) and the Type-65's handle.

Godot axes: the fist runs along -z from the wrist joint at the origin; +y the back of the hand; the thumb on
the inner side (-x for the right hand, +x for the left: the left mirrored).

An OPEN hand too, the cradle (the Developer 2026-11-09: the left hand under a two-handed gun, "wrist facing up ... open handed, not a
fist"): the same wrist and palm, the fingers long and only cupped (toward -y, the palm's side) so they come up round the far side of
the gun, the thumb spread on the near side. With --cradle only that is written (fp_cradle_l.glb); the fists are left as they are.

Run: blender -b --python tools/blender/fp_fist.py [-- --shots=<dir>] [--cradle]
Out: assets/tsf/fp/fp_fist_r.glb, fp_fist_l.glb (objects "fpf_<colour>": lt, dk, fr, gr the joints).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "fp")
COL = {"lt": (0.84, 0.83, 0.78), "dk": (0.17, 0.2, 0.28), "fr": (0.12, 0.13, 0.16), "gr": (0.07, 0.075, 0.09)}
CH = 0.3
GRIP_Z = -0.95  # the channel the fingers close round (and the sword's grip runs through)
GRIP_Y = 0.04
GRIP_R = 0.24


def octa(w, h, cx=0.0, cy=0.0):
    cw, chh = w * CH, h * CH
    return [(cx + w, cy + h - chh), (cx + w - cw, cy + h), (cx - w + cw, cy + h), (cx - w, cy + h - chh),
            (cx - w, cy - h + chh), (cx - w + cw, cy - h), (cx + w - cw, cy - h), (cx + w, cy - h + chh)]


def around(t, r, x):
    """A point on the circle round the channel at angle t (deg: 0 straight up +y, 90 the front -z, 180
    underneath, 270 back toward the palm), radius r, across the fist at x."""
    a = math.radians(t)
    return Vector((x, GRIP_Y + r * math.cos(a), GRIP_Z - r * math.sin(a)))


def build(mirror, cradle=False):
    tris = {}

    def add(bm, col):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        out = tris.setdefault(col, [])
        for f in bm.faces:
            vs = [Vector((v.co.x * mirror, v.co.y, v.co.z)) for v in f.verts]
            out += vs if mirror > 0 else vs[::-1]  # (mirrored: the winding flipped back, faces still outward)
        bm.free()

    def hull(pts, col, bevel=0.03):
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in pts]
        res = bmesh.ops.convex_hull(bm, input=vs)
        bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
        if bevel > 0.0:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.5]
            bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        add(bm, col)

    def drum(c, r, ln, axis, col, sides=8):
        a = Vector(axis).normalized()
        u = a.orthogonal().normalized()
        v = a.cross(u)
        pts = []
        for k in range(sides):
            t = 2 * math.pi * (k + 0.5) / sides
            for s in (-0.5, 0.5):
                pts.append(Vector(c) + (u * math.cos(t) + v * math.sin(t)) * r + a * (s * ln))
        hull(pts, col, 0.0)

    def rod(p0, p1, r, col, sides=6):
        p0, p1 = Vector(p0), Vector(p1)
        a = (p1 - p0).normalized()
        u = a.orthogonal().normalized()
        v = a.cross(u)
        pts = []
        for p in (p0, p1):
            for k in range(sides):
                t = 2 * math.pi * k / sides
                pts.append(p + (u * math.cos(t) + v * math.sin(t)) * r)
        hull(pts, col, 0.0)

    def ring(z0, z1, w, h, col):
        pts = [Vector((x, y, z)) for z in (z0, z1) for (x, y) in octa(w, h)]
        hull(pts, col, 0.0)

    # --- The wrist: the collar in the forearm's cuff, the hinge drum, the jointed boot, the actuators.
    ring(0.28, -0.02, 0.5, 0.45, "fr")
    drum((0.0, -0.02, -0.14), 0.3, 1.08, (1, 0, 0), "gr")
    drum((0.0, -0.02, -0.14), 0.2, 1.2, (1, 0, 0), "fr")  # (the hinge pin's caps standing out either side)
    ring(-0.04, -0.12, 0.47, 0.41, "gr")
    ring(-0.12, -0.2, 0.5, 0.43, "fr")
    ring(-0.2, -0.27, 0.47, 0.41, "gr")
    for sx in (-1.0, 1.0):
        rod((sx * 0.56, 0.08, 0.42), (sx * 0.54, 0.04, -0.42), 0.075, "dk")  # the actuator's body ...
        rod((sx * 0.56, 0.08, 0.42), (sx * 0.56, 0.08, 0.1), 0.11, "fr")  # ... its cylinder on the cuff
        drum((sx * 0.54, 0.04, -0.44), 0.1, 0.12, (1, 0, 0), "gr")  # its pin on the palm
    # --- The hand: the palm block (frame), the back's navy plate with a joint-dark band, the knuckle guard (navy). No
    # white plating: the machine's own hands have none (the Developer 2026-10-16).
    palm = [Vector((x, y, z)) for (x, y) in octa(0.6, 0.38, 0.0, 0.04) for z in (-0.26, -0.72)]
    palm += [Vector((x * 0.95, y, -0.8)) for (x, y) in octa(0.6, 0.3, 0.0, 0.06)]
    hull(palm, "fr", 0.05)
    back = [Vector((x, y, z)) for x in (-0.55, 0.55) for (y, z) in ((0.38, -0.24), (0.5, -0.36), (0.52, -0.74), (0.4, -0.84))]
    hull(back, "dk", 0.05)
    band = [Vector((x, y, z)) for x in (-0.5, 0.5) for (y, z) in ((0.49, -0.46), (0.54, -0.46), (0.545, -0.58), (0.495, -0.58))]
    hull(band, "gr", 0.0)
    # --- The fingers: four, three segments each on joint drums, curled round the channel; the knuckle row
    # leads (-z), the index at the inner side (-x), the little finger shorter.
    xs = [-0.42, -0.14, 0.14, 0.42]
    if cradle:
        # (open: knuckle, then three straight segments on drums, bending toward the palm's side: up round the gun when the palm's up)
        for j, x in enumerate(xs):
            f = 0.82 if j == 3 else (1.06 if j == 1 else 1.0)
            p = Vector((x, -0.02, -0.82))
            bend = 0.0
            hw = 0.115 if j in (1, 2) else 0.105
            for a, (ln, add_deg) in enumerate(((0.56, 18.0), (0.46, 38.0), (0.36, 34.0))):
                drum(p, 0.13 - 0.015 * a, hw * 2.0 + 0.04, (1, 0, 0), "gr")
                bend += add_deg
                r = math.radians(bend)
                d = Vector((0.0, -math.sin(r), -math.cos(r)))
                n = Vector((0.0, math.cos(r), -math.sin(r)))
                q = p + d * ln * f
                th = 0.15 - 0.02 * a
                pts = [c + n * sn * th + Vector((sx * hw, 0, 0)) for c in (p + d * 0.05, q - d * 0.05) for sn in (-1, 1) for sx in (-1, 1)]
                hull(pts, "fr", 0.025)
                if a == 0:
                    g = [c + n * (th + dr) + Vector((sx * (hw + 0.01), 0, 0)) for c in (p + d * 0.02, p + d * ln * f * 0.8) for dr in (0.0, 0.08) for sx in (-1, 1)]
                    hull(g, "dk", 0.02)
                p = q
        t0 = Vector((-0.62, -0.1, -0.42))
        t1 = Vector((-0.86, -0.42, -0.78))
        t2 = Vector((-0.8, -0.86, -1.12))
        for (p0, p1, w) in ((t0, t1, 0.2), (t1, t2, 0.17)):
            d = (p1 - p0).normalized()
            u = d.orthogonal().normalized()
            v = d.cross(u)
            pts = [p + u * su * w + v * sv * w * 0.8 for p in (p0, p1) for su in (-1, 1) for sv in (-1, 1)]
            hull(pts, "fr", 0.03)
        drum(t1, 0.17, 0.38, (0, 1, 0), "gr")
        drum(t0, 0.18, 0.38, (0, 1, 0), "gr")
        return tris
    for j, x in enumerate(xs):
        r = GRIP_R + 0.17
        f = 0.86 if j == 3 else 1.0
        cuts = [-28.0, 52.0, 128.0, 128.0 + 72.0 * f]
        hw = 0.115 if j in (1, 2) else 0.105
        for a in range(3):
            t0, t1 = cuts[a], cuts[a + 1]
            th = 0.16 - 0.022 * a
            pts = []
            for t in (t0 + 5.0, t1 - 5.0):
                for rr in (r - th, r + th):
                    for dx in (-hw, hw):
                        pts.append(around(t, rr, x + dx))
            hull(pts, "fr", 0.025)
            drum(around(t0, r, x), 0.12 - 0.015 * a, hw * 2.0 + 0.04, (1, 0, 0), "gr")
        # the knuckle guard's plate over the first segment (navy, as the machine's own hands)
        g = [around(t, r + 0.17 + dr, x + dx) for t in (-20.0, 40.0) for dr in (0.0, 0.08) for dx in (-hw - 0.01, hw + 0.01)]
        hull(g, "dk", 0.02)
    # --- The thumb: from the palm's inner side, across the front of the fingers' middle segments.
    t0 = Vector((-0.62, -0.06, -0.5))
    t1 = Vector((-0.6, -0.12, -1.05))
    t2 = around(100.0, GRIP_R + 0.38, -0.18)
    for (p0, p1, w) in ((t0, t1, 0.2), (t1, t2, 0.17)):  # (2026-10-16: bigger, it read as a stub)
        d = (p1 - p0).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        pts = [p + u * su * w + v * sv * w * 0.8 for p in (p0, p1) for su in (-1, 1) for sv in (-1, 1)]
        hull(pts, "fr", 0.03)
    drum(t1, 0.17, 0.38, (0, 1, 0), "gr")
    drum(t0, 0.18, 0.38, (0, 1, 0), "gr")
    return tris


def export(tris, name):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    n = 0
    for col, t in tris.items():
        me = bpy.data.meshes.new("fpf_%s" % col)
        vs = [(p.x, -p.z, p.y) for p in t]
        me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
        me.validate()
        for poly in me.polygons:
            poly.use_smooth = False
        m = bpy.data.materials.new(col)
        m.diffuse_color = COL[col] + (1.0,)
        me.materials.append(m)
        o = bpy.data.objects.new(me.name, me)
        o.color = COL[col] + (1.0,)
        sc.collection.objects.link(o)
        n += len(vs) // 3
    path = os.path.join(OUT, name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
    print("FP FIST: %s (%d triangles)" % (path, n))


bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(OUT, exist_ok=True)
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--cradle" in argv:
    export(build(-1.0, True), "fp_cradle_l.glb")
else:
    export(build(1.0), "fp_fist_r.glb")
    export(build(-1.0), "fp_fist_l.glb")

shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    tris = build(1.0)
    for col, t in tris.items():
        me = bpy.data.meshes.new("v_%s" % col)
        vs = [(p.x, -p.z, p.y) for p in t]
        me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
        o = bpy.data.objects.new(me.name, me)
        o.color = COL[col] + (1.0,)
        sc.collection.objects.link(o)
    # the forearm's cuff for context, and a grip through the channel
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.58, depth=1.2, location=(0, -0.85, 0), rotation=(math.pi / 2, 0, 0))
    bpy.context.active_object.color = (0.84, 0.83, 0.78, 1.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=GRIP_R, depth=2.2, location=(0, -GRIP_Z, GRIP_Y), rotation=(0, math.pi / 2, 0))
    bpy.context.active_object.color = (0.3, 0.3, 0.32, 1.0)
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 600, 600
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.0
    os.makedirs(shots, exist_ok=True)
    tgt = Vector((0, 0.6, 0.0))
    for view, loc in (("q34", (2.6, 2.6, 2.2)), ("front", (0.0, 5.0, 0.1)), ("side", (5.0, 0.6, 0.1)), ("seat", (1.2, -3.0, 2.0)), ("under", (1.0, 2.0, -3.0))):
        cam.location = loc
        cam.rotation_euler = (tgt - Vector(loc)).to_track_quat("-Z", "Y" if view != "under" else "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "fpfist_%s.png" % view)
        bpy.ops.render.render(write_still=True)
