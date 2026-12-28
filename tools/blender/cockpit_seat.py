"""The pilot's seat (the Developer 2026-10-23: "the cockpit seat needs a slight remodel, its currently a very square low
texture seat with no head or proper backrest ... a bit more sculpted for a TSF pilot cockpit seat, proper head rest,
stuff on the back the fortified suit would link to to secure the pilot in place etc, not too expensive and detailed").

blender -b --python tools/blender/cockpit_seat.py -- [out.glb] [--shots=<dir>]
  writes assets/cockpit/seat.glb (scripts/cockpit_dress.gd CockpitDress._seat_model): one mesh "seat", vertex-coloured
  (one material), faceted, in the cockpit's own space (game: Y up, -Z forward; the eye at the origin; the pilot's hips at
  (0, -0.87, 0.14), the pan's top at y -0.95, the floor and the pedal tracks at y -1.65):
    the bucket: a dark composite shell, a contoured cushion (a dished centre between raised thigh bolsters, a front lip);
    the backrest: a tall shell tilted back, narrowing at the lumbar and widening at the shoulders, a lumbar and an upper
      pad each with side bolsters wrapping the ribs;
    the headrest: a padded block with forward wings either side of the head, on two posts off the backrest's top;
    the suit's locks (the fortified suit docks into the seat; no belts: the pilot sits in the suit alone): a clamp at
      each shoulder and each hip (a block, a jaw reaching forward, an amber ready strip), and the spine dock between
      the pads (a rail, the umbilical port with a hazard collar and a status lamp);
    behind: the seat's life-support pack and two hoses down into the pedestal; under: the pedestal on its floor rail
      with the height lever.
  About 1.5k triangles, flat shaded.
"""
import bmesh
import bpy
import math
import os
import sys

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "cockpit", "seat.glb"))
SHOTS = next((x.split("=", 1)[1] for x in a if x.startswith("--shots=")), "")
os.makedirs(os.path.dirname(OUT), exist_ok=True)

# (the cockpit's own palette: CockpitDress C_DARK, C_PAD, C_FRAME, C_YEL)
C_SHELL = (0.13, 0.14, 0.16)
C_SHELL2 = (0.1, 0.105, 0.12)
C_PAD = (0.22, 0.22, 0.24)
C_PAD2 = (0.17, 0.17, 0.19)  # the cushions' seams and recesses
C_FRAME = (0.27, 0.285, 0.32)
C_METAL = (0.4, 0.41, 0.44)
C_YEL = (0.86, 0.68, 0.16)
C_BLK = (0.03, 0.03, 0.035)
C_AMBER = (1.0, 0.55, 0.08)
C_HOSE = (0.06, 0.062, 0.07)

bpy.ops.wm.read_factory_settings(use_empty=True)
BM = bmesh.new()
COL = BM.loops.layers.color.new("Col")


def bl(p):  # game -> Blender
    return (p[0], -p[2], p[1])


RAKE_Z, RAKE_K = 0.14, 0.36  # the bucket's rake: ahead of the hips (z), its points dropped 0.36 m per m forward
_raking = False


def hull(pts, c, mirror=False):
    """A closed convex piece (its hull), flat, one colour; mirror: and its twin at -x."""
    if _raking:  # (the bucket raked down to the thighs' slope: hips to knees ~0.18 m down; flat, the knees sank in)
        pts = [(x, y - max(0.0, RAKE_Z - z) * RAKE_K, z) for (x, y, z) in pts]
    for sgn in ((1.0, -1.0) if mirror else (1.0,)):
        tb = bmesh.new()
        vs = [tb.verts.new(bl((sgn * x, y, z))) for (x, y, z) in pts]
        res = bmesh.ops.convex_hull(tb, input=vs)
        bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
        bmesh.ops.dissolve_limit(tb, angle_limit=0.01, verts=tb.verts[:], edges=tb.edges[:])
        bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
        m = {v: BM.verts.new(v.co) for v in tb.verts}
        for f in tb.faces:
            nf = BM.faces.new([m[v] for v in f.verts])
            for lp in nf.loops:
                lp[COL] = (*c, 1.0)
        tb.free()


def box(c0, c1, c, mirror=False, ch=0.0):
    """An axis box from corner c0 to c1, its edges chamfered by ch."""
    (x0, y0, z0), (x1, y1, z1) = c0, c1
    if ch <= 0.0:
        hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], c, mirror)
        return
    pts = []
    for x in (x0, x1):
        for y in (y0, y1):
            for z in (z0, z1):
                dx, dy, dz = (ch if x == x0 else -ch), (ch if y == y0 else -ch), (ch if z == z0 else -ch)
                pts += [(x + dx, y, z), (x, y + dy, z), (x, y, z + dz)]
    hull(pts, c, mirror)


def cyl(p0, p1, r, c, n=8, mirror=False):
    """A closed prism of n sides from p0 to p1 (radius r)."""
    import mathutils
    a_ = mathutils.Vector(p0)
    b_ = mathutils.Vector(p1)
    d = (b_ - a_).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    pts = []
    for k in range(n):
        t = 2 * math.pi * (k + 0.5) / n
        o = u * (r * math.cos(t)) + v * (r * math.sin(t))
        pts += [tuple(a_ + o), tuple(b_ + o)]
    hull(pts, c, mirror)


def back_z(y):  # (the backrest's front face: tilted back ~7 degrees from the pan up)
    return 0.34 + (y + 0.95) * 0.12


# --- the bucket ---------------------------------------------------------------------------------------------------
# (raked: the Developer 2026-10-31, the legs clipped through the seat's front edge; the back by the hips unchanged)
_raking = True
# the shell: a dark tub under the cushion, its sides rising round the thighs, a front lip
hull([(x, y, z) for x in (-0.31, 0.31) for (y, z) in ((-1.07, -0.26), (-1.07, 0.38), (-1.0, -0.3), (-0.99, 0.4))], C_SHELL)
for sx in (-1.0, 1.0):  # (its side walls: up round the thigh bolsters, raked down to the front)
    hull([(sx * x, y, z) for x in (0.29, 0.335) for (y, z) in ((-1.05, -0.24), (-0.97, -0.27), (-0.86, 0.02), (-0.84, 0.36), (-1.05, 0.38))], C_SHELL)
# the cushion: a dished centre between raised thigh bolsters, the front edge rolled down
hull([(x, y, z) for x in (-0.17, 0.17) for (y, z) in ((-1.0, -0.24), (-0.965, -0.2), (-0.95, -0.02), (-0.955, 0.3), (-1.0, 0.33))], C_PAD)
hull([(x, y, z) for (x, y, z) in ((0.17, -1.0, -0.26), (0.17, -0.94, -0.21), (0.29, -0.9, -0.16), (0.29, -0.99, -0.28),
                                  (0.17, -0.935, 0.12), (0.29, -0.885, 0.12), (0.17, -0.94, 0.32), (0.29, -0.9, 0.34), (0.29, -1.0, 0.34), (0.17, -1.0, 0.33))], C_PAD, mirror=True)
box((-0.17, -0.958, -0.06), (0.17, -0.945, -0.04), C_PAD2)  # (a seam across the cushion)
for sx in (-1.0, 1.0):
    hull([(sx * x, y, z) for x in (0.165, 0.178) for (y, z) in ((-0.95, -0.2), (-0.93, 0.3), (-0.97, 0.3), (-0.99, -0.22))], C_PAD2)
_raking = False

# --- the backrest ---------------------------------------------------------------------------------------------------
# the shell: one tilted plate, wider at the hips, in at the lumbar, out at the shoulders, in at the neck
BACK = ((-1.0, 0.33), (-0.72, 0.29), (-0.52, 0.3), (-0.36, 0.335), (-0.22, 0.3), (-0.13, 0.2))  # (y, half width)
for (y0, w0), (y1, w1) in zip(BACK, BACK[1:]):
    hull([(sx * w, y, back_z(y) + dz) for sx in (-1, 1) for (y, w) in ((y0, w0), (y1, w1)) for dz in (0.03, 0.1)], C_SHELL)
# the shell's rim: its edges turned forward a little (a tub, not a board)
for (y0, w0), (y1, w1) in zip(BACK, BACK[1:]):
    hull([(sx * (w - d), y, back_z(y) + dz) for sx in (1,) for (y, w) in ((y0, w0), (y1, w1)) for (d, dz) in ((0.0, 0.03), (0.035, 0.03), (0.0, -0.03), (0.02, -0.03))], C_SHELL2, mirror=True)
# the pads: the lumbar and the upper back, each a centre pad and side bolsters raked forward round the ribs; a gap
# between the two halves for the spine dock
for (ya, yb), wc, wb in (((-0.9, -0.58), 0.2, 0.27), ((-0.52, -0.25), 0.21, 0.29)):
    for sx in (-1.0, 1.0):
        hull([(sx * x, y, back_z(y) + dz) for x in (0.045, wc) for y in (ya, yb) for dz in (0.0, 0.035)], C_PAD)
        hull([(sx * x, y, back_z(y) + dz) for (x, dz) in ((wc, 0.035), (wc, -0.03), (wb, -0.07), (wb, 0.035)) for y in (ya + 0.02, yb - 0.02)], C_PAD)
    box((-wc, ya - 0.012, back_z(ya) - 0.004), (wc, ya + 0.004, back_z(ya) + 0.03), C_PAD2)

# --- the headrest ---------------------------------------------------------------------------------------------------
HY0, HY1, HZ = -0.09, 0.15, 0.23
hull([(x, y, z) for x in (-0.13, 0.13) for (y, z) in ((HY0, HZ + 0.02), (HY0 + 0.03, HZ), (HY1 - 0.03, HZ), (HY1, HZ + 0.025), (HY1, HZ + 0.1), (HY0, HZ + 0.1))], C_PAD)
hull([(x, y, z) for x in (0.13, 0.2) for (y, z) in ((HY0 + 0.02, HZ - 0.01), (HY1 - 0.03, HZ), (HY1 - 0.01, HZ + 0.1), (HY0, HZ + 0.1))] +
     [(0.13, y, HZ + 0.03) for y in (HY0 + 0.02, HY1 - 0.02)], C_PAD, mirror=True)  # the wings either side of the head (kept behind
# the eye: looking round, the pilot's view clears them, as the old box wings at x 0.25)
hull([(x, y, z) for x in (-0.17, 0.17) for (y, z) in ((HY0 - 0.01, HZ + 0.1), (HY1 + 0.01, HZ + 0.1), (HY1 - 0.02, HZ + 0.15), (HY0 + 0.01, HZ + 0.15))], C_SHELL)
cyl((0.075, -0.17, back_z(-0.17) + 0.06), (0.075, HY0 + 0.01, HZ + 0.12), 0.016, C_METAL, 6, mirror=True)  # its posts

# --- the suit's locks -------------------------------------------------------------------------------------------------
# the shoulder clamps: on the backrest's shoulders, a jaw reaching forward over the suit's shoulder hardpoint
for (y, x, zf) in ((-0.38, 0.3, back_z(-0.38)),):
    box((x - 0.045, y - 0.05, zf - 0.02), (x + 0.04, y + 0.05, zf + 0.09), C_FRAME, mirror=True, ch=0.012)
    hull([(sx_ * xx, y + dy, zf + dz) for sx_ in (1,) for xx in (x - 0.03, x + 0.02) for (dy, dz) in ((0.035, -0.02), (0.035, -0.1), (-0.035, -0.02), (-0.035, -0.09))], C_METAL, mirror=True)
    box((x + 0.041, y - 0.035, zf + 0.0), (x + 0.046, y + 0.035, zf + 0.06), C_AMBER, mirror=True)
# the hip clamps: on the bucket's walls by the hips, a jaw reaching in over the suit's hip hardpoint
box((0.3, -0.92, 0.12), (0.36, -0.82, 0.26), C_FRAME, mirror=True, ch=0.012)
hull([(x, y, z) for x in (0.27, 0.32) for (y, z) in ((-0.86, 0.15), (-0.86, 0.23), (-0.83, 0.15), (-0.83, 0.23))] + [(0.25, -0.845, z) for z in (0.17, 0.21)], C_METAL, mirror=True)
box((0.361, -0.9, 0.15), (0.366, -0.84, 0.23), C_AMBER, mirror=True)
# the spine dock: a rail down the gap between the pads, the umbilical port between the shoulder blades
for y0, y1 in ((-0.92, -0.55), (-0.53, -0.27)):
    hull([(x, y, back_z(y) + dz) for x in (-0.03, 0.03) for y in (y0, y1) for dz in (0.0, 0.03)], C_FRAME)
PY = -0.44
cyl((0.0, PY, back_z(PY) + 0.01), (0.0, PY, back_z(PY) - 0.045), 0.06, C_YEL, 10)  # the hazard collar
cyl((0.0, PY, back_z(PY) - 0.045), (0.0, PY, back_z(PY) - 0.055), 0.048, C_BLK, 10)
cyl((0.0, PY, back_z(PY) - 0.055), (0.0, PY, back_z(PY) - 0.065), 0.032, C_METAL, 8)  # the coupling
box((-0.012, PY - 0.1, back_z(PY - 0.1) - 0.012), (0.012, PY - 0.08, back_z(PY - 0.1) + 0.005), C_AMBER)  # its status lamp

# --- behind and under -------------------------------------------------------------------------------------------------
# the life-support pack on the backrest's rear, and its two hoses down into the pedestal
box((-0.2, -0.82, back_z(-0.8) + 0.1), (0.2, -0.4, back_z(-0.4) + 0.2), C_SHELL2, ch=0.025)
box((-0.16, -0.75, back_z(-0.6) + 0.2), (0.16, -0.48, back_z(-0.6) + 0.215), C_FRAME)
for sx in (-1.0, 1.0):
    for k in range(3):  # (its vent slots)
        box((sx * 0.07 - 0.04, -0.72 + k * 0.05, back_z(-0.6) + 0.214), (sx * 0.07 + 0.04, -0.7 + k * 0.05, back_z(-0.6) + 0.22), C_BLK)
    cyl((sx * 0.12, -0.8, back_z(-0.8) + 0.16), (sx * 0.1, -1.2, 0.3), 0.022, C_HOSE, 6)
# the pedestal: an angular column on a floor rail, the height lever at its front
hull([(x, y, z) for (y, w, z0, z1) in ((-1.07, 0.2, -0.12, 0.34), (-1.4, 0.14, -0.02, 0.3), (-1.6, 0.17, -0.06, 0.34)) for x in (-w, w) for z in (z0, z1)], C_SHELL)
for sx in (-1.0, 1.0):
    box((sx * 0.2 - 0.03, -1.65, -0.2), (sx * 0.2 + 0.03, -1.6, 0.45), C_FRAME)
box((0.17, -1.3, -0.06), (0.19, -1.27, -0.2), C_YEL)
box((0.165, -1.31, -0.21), (0.2, -1.26, -0.24), C_BLK)

# --- out -----------------------------------------------------------------------------------------------------------
bmesh.ops.remove_doubles(BM, verts=BM.verts, dist=1e-6)
me = bpy.data.meshes.new("seat")
BM.to_mesh(me)
BM.free()
for p in me.polygons:
    p.use_smooth = False
if me.color_attributes:
    me.color_attributes.active_color = me.color_attributes[0]
ob = bpy.data.objects.new("seat", me)
bpy.context.scene.collection.objects.link(ob)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob

# --- the texture (the Developer 2026-10-23: "bang a proper simple texture on it"): the seat unwrapped and baked to
# one map (TEX px): its colours with a pattern per surface - the cushions quilted (diagonal stitch lines, a fabric
# grain), the shell a mottled composite with a fine grain, the metal brushed; ambient occlusion over all (the seams,
# the pads' edges, the clamps in their housings dark). assets/cockpit/seat_albedo.png; the glb carries the UVs.
TEX = 1024
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50.0), island_margin=0.006, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
KIND = {C_PAD: 0, C_PAD2: 0, C_SHELL: 1, C_SHELL2: 1, C_HOSE: 1, C_METAL: 2, C_FRAME: 2}
col_attr = me.color_attributes[0]


def face_col(poly):
    c = col_attr.data[poly.loop_indices[0]].color
    return min(KIND, key=lambda k: sum((c[i] - k[i]) ** 2 for i in range(3)))


def nodes_mat(name, pattern):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = col_attr.name
    mul = nt.nodes.new("ShaderNodeMixRGB")
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    nt.links.new(at.outputs["Color"], mul.inputs[1])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    fac = pattern(nt, tc)
    nt.links.new(fac, mul.inputs[2])
    nt.links.new(mul.outputs[0], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def ramp(nt, src, stops):
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].position, r.color_ramp.elements[0].color = stops[0][0], (stops[0][1],) * 3 + (1,)
    r.color_ramp.elements[1].position, r.color_ramp.elements[1].color = stops[-1][0], (stops[-1][1],) * 3 + (1,)
    for pos, v in stops[1:-1]:
        e = r.color_ramp.elements.new(pos)
        e.color = (v,) * 3 + (1,)
    nt.links.new(src, r.inputs[0])
    return r.outputs[0]


def mix_mul(nt, a_, b_):
    mm = nt.nodes.new("ShaderNodeMixRGB")
    mm.blend_type = "MULTIPLY"
    mm.inputs[0].default_value = 1.0
    nt.links.new(a_, mm.inputs[1])
    nt.links.new(b_, mm.inputs[2])
    return mm.outputs[0]


def pat_pad(nt, tc):  # quilted: two diagonal stitch-line sets (a 7 cm diamond), a fabric grain
    lines = []
    for rot in (0.785, -0.785):
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Rotation"].default_value = (0.0, rot, 0.0)
        nt.links.new(tc.outputs["Object"], mp.inputs[0])
        w = nt.nodes.new("ShaderNodeTexWave")
        w.wave_type = "BANDS"
        w.bands_direction = "X"
        w.inputs["Scale"].default_value = 1.0 / 0.07
        w.inputs["Distortion"].default_value = 0.0
        nt.links.new(mp.outputs[0], w.inputs["Vector"])
        lines.append(ramp(nt, w.outputs["Fac"], [(0.0, 0.72), (0.06, 1.0), (0.94, 1.0), (1.0, 0.72)]))
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 260.0
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    grain = ramp(nt, nz.outputs["Fac"], [(0.3, 0.9), (0.7, 1.06)])
    return mix_mul(nt, mix_mul(nt, lines[0], lines[1]), grain)


def pat_shell(nt, tc):  # composite: a soft mottle, a fine grain
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 9.0
    nz.inputs["Detail"].default_value = 4.0
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    n2 = nt.nodes.new("ShaderNodeTexNoise")
    n2.inputs["Scale"].default_value = 420.0
    nt.links.new(tc.outputs["Object"], n2.inputs["Vector"])
    return mix_mul(nt, ramp(nt, nz.outputs["Fac"], [(0.35, 0.86), (0.65, 1.1)]), ramp(nt, n2.outputs["Fac"], [(0.3, 0.92), (0.7, 1.05)]))


def pat_metal(nt, tc):  # brushed: a noise stretched along one axis
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.0, 1.0, 40.0)
    nt.links.new(tc.outputs["Object"], mp.inputs[0])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 60.0
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    return ramp(nt, nz.outputs["Fac"], [(0.3, 0.82), (0.7, 1.15)])


def pat_plain(nt, tc):
    v = nt.nodes.new("ShaderNodeValue")
    v.outputs[0].default_value = 1.0
    return v.outputs[0]


mats = [nodes_mat("pad", pat_pad), nodes_mat("shell", pat_shell), nodes_mat("metal", pat_metal), nodes_mat("plain", pat_plain)]
for m in mats:
    me.materials.append(m)
for poly in me.polygons:
    poly.material_index = KIND.get(face_col(poly), 3) if face_col(poly) in KIND else 3
# (plain: the faces whose colour is none of the above - yellow, black, amber)
for poly in me.polygons:
    c = col_attr.data[poly.loop_indices[0]].color
    best = min(KIND, key=lambda k: sum((c[i] - k[i]) ** 2 for i in range(3)))
    poly.material_index = KIND[best] if sum((c[i] - best[i]) ** 2 for i in range(3)) < 0.002 else 3
import numpy as np
sc0 = bpy.context.scene
sc0.render.engine = "CYCLES"
sc0.cycles.device = "CPU"
sc0.cycles.samples = 16
sc0.render.bake.margin = 6


def bake(kind, img):
    for m in mats:
        tn = m.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        m.node_tree.nodes.active = tn
    bpy.ops.object.bake(type=kind)
    for m in mats:
        m.node_tree.nodes.remove(m.node_tree.nodes.active)


emit = bpy.data.images.new("seat_emit", TEX, TEX, alpha=False, float_buffer=True)
ao = bpy.data.images.new("seat_ao", TEX, TEX, alpha=False, float_buffer=True)
bake("EMIT", emit)
sc0.world = bpy.data.worlds.new("w")
sc0.world.light_settings.distance = 0.12
bake("AO", ao)
E = np.array(emit.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
A = np.array(ao.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
F = E.copy()
F[..., :3] = np.clip(E[..., :3] * (0.45 + 0.55 * A[..., :1]), 0.0, 1.0)
F[..., :3] = np.where(F[..., :3] <= 0.0031308, F[..., :3] * 12.92, 1.055 * np.power(F[..., :3], 1 / 2.4) - 0.055)  # (linear -> sRGB)
out = bpy.data.images.new("seat_albedo", TEX, TEX, alpha=False)
out.pixels[:] = F.reshape(-1)
PNG = os.path.join(os.path.dirname(OUT), "seat_albedo.png")
out.filepath_raw = PNG
out.file_format = "PNG"
out.save()
print("CKSEAT texture %s" % PNG)
me.materials.clear()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE")
print("CKSEAT wrote %s: %d tris" % (OUT, sum(len(p.vertices) - 2 for p in me.polygons)))

if SHOTS:
    from mathutils import Vector
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "VERTEX"
    sh.show_cavity = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.5, 0.5, 0.5)
    sc.render.resolution_x, sc.render.resolution_y = 700, 800
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(SHOTS, exist_ok=True)
    tgt = Vector(bl((0.0, -0.75, 0.25)))
    for name, p in (("front", (0.9, -0.3, -1.8)), ("side", (2.2, -0.6, 0.2)), ("back", (-1.1, -0.2, 2.0))):
        cam.location = Vector(bl(p))
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(SHOTS, "seat_%s.png" % name)
        bpy.ops.render.render(write_still=True)
