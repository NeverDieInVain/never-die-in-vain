"""The ejected cockpit block, the Kagerou's (the Developer 2026-10-22: "resize the ejected pod realistically to the
actual cockpit block ... the same block that slides out for boarding should be what flies"; 2026-11-09: "texture the
pod / sarcophagus and shape it to be lore accurate", then "make it a bit more of a sleek sarcophagus").

The block is the 1.6 x 1.5 x 2.2 m CockpitBlock MechModel slides out of the chest to board (MechModel._build_boarding);
here closed up for the eject. The lore (docs/cockpit_access_eject_rescue.md, 1): the Control Unit (Japan: Type-92) is
one sealed armoured block, ejected out of the back of the machine, cushioned by airbags, carried off whole by allied
machines; nothing says what its outside looks like. So: a sealed armoured sarcophagus, one smooth lofted shell with
a crowned lid, its shoulders at the hatch end (the full 1.6 x 1.5 m) tapering to the foot (the tail, 1.25 x 1.3 m),
the floor level and the lid sloping down to the foot; no window (the suit's retinal projectors). What the lore and
the code need is sunk into it: the hatch, the airbag bays, the rail channels and the hatch's release are PAINTED
panel lines (tools/blender/k89_pod_bake.py, by world position); the floor rails it rides the torso rails on, a keel
under the floor housing the solid motor with its nozzle in the keel's nose (angled down and forward: it shoves the
block back and up), four low lug bars in pockets on the lid's shoulders (a machine's hand, a hoist), the drogue
housing a faired blister on the lid's front with the riser's mount at its lip, and the emergency camera a lens sunk
in the tail face.

Parts (objects "<part>_<key>", the key the bake's material; the Godot block frame: x right, y up, z back (the block's
front faces -z), the block's centre at the origin):
  pod     the block ("shell" the loft, smooth-shaded; "fr" / "groove" / "scorch" / "lens" the fittings)
  bags    the four airbags, FULLY INFLATED (EjectPod scales them up from their housings just before the ground)
  chute   the drogue: its riser at the origin, streaming along -z (off the block's front, which trails: EjectPod.RISER)
Fixed points EjectPod reads: the nozzle's mouth (0, -1.08, -0.22) along (0, -0.55, -0.83); the riser's mount
(0, 0.8, -1.02); the camera (0.3, 0.4, 1.12); the bags' pivot (0, -0.75, 0).
Out: assets/tsf/k89/src/k89_pod.blend (the bake reads it) and, as a fallback with no bake, assets/tsf/k89/k89_pod.glb.
Run: blender -b --python tools/blender/k89_pod.py [-- --shots=DIR] [--glb]
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_pod.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)

W, H, L = 1.6, 1.5, 2.2  # the block (MechModel._build_boarding: 1.6 x 1.5 x 2.2)
HX, HY, HZ = W / 2, H / 2, L / 2
parts = {"pod": [], "bags": [], "chute": []}
# the keys (the bake's materials; these colours only for the untextured fallback and the preview)
COL = {"shell": (0.22, 0.23, 0.21), "fr": (0.2, 0.21, 0.2), "groove": (0.08, 0.08, 0.09), "lens": (0.1, 0.25, 0.3),
       "bag": (0.74, 0.68, 0.52), "chute": (0.95, 0.42, 0.08), "chute2": (0.92, 0.9, 0.86), "line": (0.85, 0.85, 0.8),
       "scorch": (0.15, 0.13, 0.12)}


def add(bm, col, part):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    parts[part].append((col, [[tuple(v.co) for v in f.verts] for f in bm.faces]))


def hull(pts, col, part="pod", bevel=0.0):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(25.0)]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col, part)
    bm.free()


def box(c, s, col, part="pod", bevel=0.0):
    hull([(c[0] + sx * s[0] / 2, c[1] + sy * s[1] / 2, c[2] + sz * s[2] / 2) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)], col, part, bevel)


def prism(c, r, h, axis, col, part="pod", sides=10, r2=None):
    """A drum (or a cone frustum, r2) centred at c, length h along the unit vector axis."""
    a = Vector(axis).normalized()
    u = a.orthogonal().normalized()
    v = a.cross(u).normalized()
    pts = []
    for k in range(sides):
        t = 2 * math.pi * (k + 0.5) / sides
        for e, rr in ((-h / 2, r), (h / 2, r if r2 is None else r2)):
            p = Vector(c) + a * e + (u * math.cos(t) + v * math.sin(t)) * rr
            pts.append(tuple(p))
    hull(pts, col, part)


# --- the shell: a loft of superellipse sections from the hatch end (s 0, the shoulders) to the foot (s 1), the lid
# crowned (N_UP), the floor flat with soft chamfers (N_LO), the floor level, both ends rounded in
N_RING, N_UP, N_LO = 28, 3.0, 5.0
STATIONS = [0.0, 0.02, 0.05, 0.1, 0.17, 0.26, 0.36, 0.47, 0.58, 0.69, 0.79, 0.88, 0.94, 0.975, 0.992, 1.0]


def sstep(a, b, v):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def dims(s):
    """(half width, half height, the section's centre y) at s along the block (0 the front, 1 the tail)."""
    hw = HX * (1.0 - 0.22 * sstep(0.18, 1.0, s))
    hh = HY * (1.0 - 0.13 * sstep(0.3, 1.0, s))
    e0 = max(0.0, 1.0 - s / 0.06)
    e1 = max(0.0, (s - 0.94) / 0.06)
    hw *= 1.0 - 0.08 * e0 * e0 - 0.1 * e1 * e1
    hh *= 1.0 - 0.06 * e0 * e0 - 0.1 * e1 * e1
    return hw, hh, hh - HY  # (the floor at -HY all along; the lid slopes down to the foot)


def section(s):
    hw, hh, cy = dims(s)
    z = -HZ + s * L
    pts = []
    for k in range(N_RING):
        t = 2 * math.pi * (k + 0.5) / N_RING
        c, si = math.cos(t), math.sin(t)
        n = N_UP if si > 0 else N_LO
        pts.append((hw * math.copysign(abs(c) ** (2.0 / n), c), cy + hh * math.copysign(abs(si) ** (2.0 / n), si), z))
    return pts


def lid_y(x, s):
    """The lid's height over the point (x, s)."""
    hw, hh, cy = dims(s)
    u = min(abs(x) / hw, 0.999)
    return cy + hh * (1.0 - u ** N_UP) ** (1.0 / N_UP)


def s_of(z):
    return (z + HZ) / L


bm = bmesh.new()
rings = [[bm.verts.new(p) for p in section(s)] for s in STATIONS]
for r0, r1 in zip(rings, rings[1:]):
    for k in range(N_RING):
        bm.faces.new((r0[k], r0[(k + 1) % N_RING], r1[(k + 1) % N_RING], r1[k]))
bm.faces.new(list(reversed(rings[0])))
bm.faces.new(rings[-1])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
add(bm, "shell", "pod")
bm.free()
# the hatch's rim at the shoulders and the charge frame's collar at the foot: the section a hair proud, short along z
for s0, s1 in ((0.02, 0.075), (0.945, 0.985)):
    hull([(px * 1.022, (py + HY) * 1.016 - HY, pz) for s in (s0, s1) for (px, py, pz) in section(s)], "fr")

# --- under the floor: the two rails it rides the torso's rails on, their shoes at the tail; the keel housing the solid
# motor, its nozzle in the keel's nose (angled down and forward: it shoves the block back and up), scorched
for sx in (-1, 1):
    box((sx * 0.5, -HY - 0.045, 0.0), (0.1, 0.09, 1.9), "groove")
    box((sx * 0.5, -HY - 0.06, HZ - 0.2), (0.14, 0.12, 0.1), "fr")
hull([(sx * 0.27, -1.0, z) for sx in (-1, 1) for z in (-0.42, 0.6)] + [(sx * 0.34, -HY + 0.02, z) for sx in (-1, 1) for z in (-0.78, 0.82)],
     "fr", bevel=0.02)
NZ = Vector((0, -0.55, -0.83)).normalized()
prism((0, -HY - 0.3, -0.1), 0.15, 0.3, NZ, "scorch", r2=0.22)  # (its mouth at EjectPod.NOZZLE (0, -1.08, -0.22))
prism((0, -HY - 0.4, -0.25), 0.16, 0.04, NZ, "groove")
# --- the lid: four low lug bars in pockets on the shoulders (the pockets painted), the drogue housing a faired blister
# on the front with the riser's mount at its lip
for sx in (-1, 1):
    for z in (-0.62, 0.62):
        box((sx * 0.42, lid_y(0.42, s_of(z)) + 0.012, z), (0.035, 0.04, 0.18), "groove")
pts = []
for x in (-0.26, 0.0, 0.26):
    for z in (-0.98, -0.75, -0.5):
        pts.append((x, lid_y(x, s_of(z)) - 0.015, z))
for x in (-0.19, 0.0, 0.19):
    for z in (-0.92, -0.75, -0.56):
        pts.append((x, lid_y(x, s_of(z)) + 0.065, z))
hull(pts, "fr")
box((0, 0.78, -1.02), (0.12, 0.1, 0.1), "groove")  # the riser's mount (EjectPod.RISER (0, 0.8, -1.02))
# --- the emergency camera, a lens sunk in the tail face, upper right, looking back the way the block flies
prism((0.3, 0.4, HZ - 0.012), 0.065, 0.024, (0, 0, 1), "groove", sides=8)
prism((0.3, 0.4, HZ - 0.005), 0.045, 0.03, (0, 0, 1), "lens", sides=8)  # (EjectPod.CAM_MOUNT (0.3, 0.4, 1.12))

# --- the airbags (inflated): four fat lobes from the flank housings, down and out round the floor's corners
for sx in (-1, 1):
    for sz in (-1, 1):
        bmb = bmesh.new()
        bmesh.ops.create_uvsphere(bmb, u_segments=10, v_segments=6, radius=1.0)
        for v in bmb.verts:
            v.co = Vector((v.co.x * 0.42, v.co.y * 0.36, v.co.z * 0.55)) + Vector((sx * 0.62, -HY - 0.12, sz * 0.58))
        add(bmb, "bag", "bags")
        bmb.free()

# --- the drogue: the riser from the mount, four suspension lines out to a small ribbon canopy 5 m off the front
CZ, CR = -6.0, 1.15
prism((0, 0, -0.7), 0.025, 1.4, (0, 0, 1), "line", "chute", sides=4)
for k in range(4):
    a = math.pi / 4 + k * math.pi / 2
    tip = Vector((CR * math.cos(a), CR * math.sin(a), CZ))
    base = Vector((0, 0, -1.4))
    prism(tuple((tip + base) / 2), 0.012, (tip - base).length, tip - base, "line", "chute", sides=3)
GORES = 8
for k in range(GORES):
    a0, a1 = 2 * math.pi * k / GORES, 2 * math.pi * (k + 1) / GORES
    pts = []
    for (r, z) in ((CR, CZ), (CR * 0.82, CZ - 0.35), (CR * 0.45, CZ - 0.55), (0.12, CZ - 0.6)):
        for a in (a0, a1):
            pts.append((r * math.cos(a), r * math.sin(a), z))
    pts += [(0, 0, CZ - 0.62)]
    hull(pts, "chute" if k % 2 == 0 else "chute2", "chute")

# --- write: the same as the torso build (vertices (x, -z, y) into Blender's frame, its winding back)
sc = bpy.context.scene
mats = {}
tris = 0
for part, items in parts.items():
    by_col = {}
    for col, faces in items:
        by_col.setdefault(col, []).extend(faces)
    for col, faces in by_col.items():
        me = bpy.data.meshes.new("%s_%s" % (part, col))
        vs = []
        fs = []
        for f in faces:
            i0 = len(vs)
            vs += [(p[0], -p[2], p[1]) for p in f]
            fs.append(tuple(range(i0, i0 + len(f))))
        me.from_pydata(vs, [], fs)
        me.validate()
        if col not in mats:
            m = bpy.data.materials.new(col)
            m.diffuse_color = COL[col] + (1.0,)
            mats[col] = m
        me.materials.append(mats[col])
        o = bpy.data.objects.new("%s_%s" % (part, col), me)
        o.color = COL[col] + (1.0,)
        sc.collection.objects.link(o)
        tris += len(fs)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "k89_pod.blend"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--glb" in argv:  # (the untextured fallback: the bake writes the real glb)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("K89 POD: %s (%d triangles; pod %d)" % (OUT, tris, sum(len(f) for _, f in parts["pod"])))

shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x = sc.render.resolution_y = 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(shots, exist_ok=True)
    for view, loc, chute in (("front", (2.6, 4.2, 1.6), False), ("rear", (-2.6, -4.5, 2.0), False), ("under", (3.0, -2.5, -2.2), False),
                             ("chute", (11.0, 1.0, 3.5), True)):
        for o in sc.objects:
            if o.name.startswith("chute_") or o.name.startswith("bags_"):
                o.hide_render = not chute
        cam.location = loc
        tgt = Vector((0, 3.2, 0.3)) if chute else Vector((0, 0, 0))
        cam.rotation_euler = (tgt - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 35 if chute else 40
        sc.render.filepath = os.path.join(shots, "pod_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("POD SHOTS: %s" % shots)
