"""The missile-delivered supply container (the Developer 2026-11-06: "instead of the arty ammo round things ... a kind of
missile ... the fairings come off and they land" on "its own little thrusters" (no chute, for now); canon's Supply Container,
their anime still art-inbox/supply/ref_still.jpg).

blender -b --python tools/blender/supply_pod.py -- [out.glb] [--shots=<dir>]
  The shell: assets/resupply/src/supply_container_meshy.glb (GPT's clean drawing of the still through Meshy: a rigid prop),
  its cleanest quarter mirrored round (Meshy's other faces had a broken groove and smears), scaled to H, the front panel cut
  off as the door. Its texture: assets/resupply/supply_pod_shell.png.
  Everything else is authored here on one bake: assets/resupply/supply_pod_albedo.png.
  Writes assets/resupply/supply_pod.glb, each part its own object about its own pivot (the node's position). Metres, game axes:
  y up, -z the door's side, the origin on the ground under the container's middle:
    "shell"     the container (shell texture)
    "door"      its front panel (shell texture), slid straight out on rails to open (the Developer 2026-11-21: "one of the
                faces slides out showing a weapons rack")
    "door_in"   the door's inside (same pivot)
    "bay"       the dark interior behind the door
    "slide_s" / "slide_m" / "slide_i"  the door's four telescoping rails (real metres): the sleeves fixed in the bay, the middle
                stage (slides half the door's way), the inner stage (on the door)
    "thrusters" the four retro nozzles in the underside (their exits: RETRO_AT, scripts/resupply.gd)
    "rack"      the slide-out weapons rack (a frame, cradles, a tray of magazines; the weapons are the game's own meshes,
                scripts/resupply.gd _rack_gear), the pivot at its back (slides along -z)
    "rail"      its telescoping runners (slide half as far)
    "fairing_l" / "fairing_r"  the missile's clamshell halves with the nose, thrown off sideways (+-x)
    "booster"   the spent motor and fins under the container, dropped with the fairings
    "flame"     one unit exhaust cone, tip at -y 1 m, the origin at its root (the game scales and places it; unshaded)
    "leg"       one landing leg (the Developer 2026-11-21: "little legs that fold out from the corners for stability when
                landing"), deployed: its hinge at the origin, the strut out along +x and down to its pad on the ground LEG_H0
                below; the game puts one at each lower corner and folds it up about z (LEG_FOLD) for the flight
  SIZE (the Developer 2026-11-21: "about 15 metres tall and about the width of a TSF"): everything is built at the old size
  (W, D, H below) and scaled SX across, SY up at the end; the leg and the flame are authored at their real size and aren't.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "resupply", "supply_pod.glb"))
SHOTS = next((x.split("=", 1)[1] for x in a if x.startswith("--shots=")), "")
os.makedirs(os.path.dirname(OUT), exist_ok=True)
TEX = 1024

W, D, H = 3.94, 3.12, 10.0  # the container
DOOR_T = 0.42  # (the door's depth: behind its grooves' floors)
DOOR_Y0 = 1.02  # (the door's foot, above the plinth)
DOOR_Y1 = 9.72  # (its top, under the top lugs)
SHELL_SRC = os.path.join(ROOT, "assets", "resupply", "src", "supply_container_meshy.glb")
R_M = 3.0  # the missile's radius (the container's corners inside it)
FAIR_TOP = 12.2  # the fairing's shoulder, the nose above it
NOSE = 4.2
BOOST = 3.6
SX, SY = 7.0 / W, 15.0 / H  # (the real size: about a TSF's width, 15 m tall; scripts/resupply.gd POD_KXZ / POD_KY)
LEG_H0, LEG_OUT = 1.25, 2.9  # (a leg's hinge above the ground, its pad out from the hinge: real metres)

C_PANEL = (0.74, 0.76, 0.76)
C_PANEL2 = (0.58, 0.6, 0.61)
C_GROOVE = (0.05, 0.055, 0.065)
C_DARK = (0.09, 0.1, 0.12)
C_BAND = (0.36, 0.1, 0.6)  # (the still's purple)
C_METAL = (0.32, 0.33, 0.36)
C_YEL = (0.86, 0.66, 0.12)
C_MAG = (0.14, 0.17, 0.13)
C_TANK = (0.42, 0.44, 0.38)
C_FAIR = (0.78, 0.78, 0.74)
C_FAIR2 = (0.08, 0.08, 0.09)
C_MOTOR = (0.2, 0.21, 0.23)
C_SOOT = (0.03, 0.03, 0.03)
C_FLAME = (1.0, 0.72, 0.32)
C_CHUTE = (0.72, 0.5, 0.16)
C_CHUTE2 = (0.82, 0.8, 0.72)
C_LINE = (0.55, 0.55, 0.5)
KIND = {C_PANEL: "paint", C_PANEL2: "paint", C_FAIR: "paint", C_BAND: "paint", C_DARK: "metal", C_METAL: "metal", C_MOTOR: "metal", C_MAG: "metal",
        C_TANK: "paint", C_CHUTE: "cloth", C_CHUTE2: "cloth"}

PARTS = ["bay", "door_in", "thrusters", "rack", "rail", "fairing_l", "fairing_r", "booster", "flame", "leg", "slide_s", "slide_m", "slide_i"]
PIVOT = {"bay": (0, 0, 0), "door_in": (-W / 2, 0, -D / 2), "door": (-W / 2, 0, -D / 2), "shell": (0, 0, 0), "thrusters": (0, 0, 0), "rack": (0, 0, D / 2 - 0.2),
         "rail": (0, 0, D / 2 - 0.2), "fairing_l": (0, 0, 0), "fairing_r": (0, 0, 0), "booster": (0, 0, 0), "flame": (0, 0, 0), "leg": (0, 0, 0),
         "slide_s": (0, 0, 0), "slide_m": (0, 0, 0), "slide_i": (0, 0, 0)}
REAL = ("leg", "flame", "slide_s", "slide_m", "slide_i")  # (authored at their real size: not scaled at the end)

bpy.ops.wm.read_factory_settings(use_empty=True)
BM = bmesh.new()
COL = BM.loops.layers.color.new("Col")
PART = BM.faces.layers.int.new("part")


def bl(p):
    return (p[0], -p[2], p[1])


def hull(pts, c, part="bay"):
    tb = bmesh.new()
    vs = [tb.verts.new(bl(p)) for p in pts]
    res = bmesh.ops.convex_hull(tb, input=vs)
    bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(tb, angle_limit=0.01, verts=tb.verts[:], edges=tb.edges[:])
    bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
    m = {v: BM.verts.new(v.co) for v in tb.verts}
    for f in tb.faces:
        nf = BM.faces.new([m[v] for v in f.verts])
        nf[PART] = PARTS.index(part)
        for lp in nf.loops:
            lp[COL] = (*c, 1.0)
    tb.free()


def box(c0, c1, col, part="bay", ch=0.0):
    (x0, y0, z0), (x1, y1, z1) = c0, c1
    x0, x1 = min(x0, x1), max(x0, x1)
    y0, y1 = min(y0, y1), max(y0, y1)
    z0, z1 = min(z0, z1), max(z0, z1)
    if ch <= 0.0:
        hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, part)
        return
    pts = []
    for x in (x0, x1):
        for y in (y0, y1):
            for z in (z0, z1):
                dx, dy, dz = (ch if x == x0 else -ch), (ch if y == y0 else -ch), (ch if z == z0 else -ch)
                pts += [(x + dx, y, z), (x, y + dy, z), (x, y, z + dz)]
    hull(pts, col, part)


def cyl(p0, p1, r, col, part="bay", n=8, r1=None):
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    pts = []
    for k in range(n):
        t = 2 * math.pi * (k + 0.5) / n
        o = u * math.cos(t) + v * math.sin(t)
        pts += [tuple(p0 + o * r), tuple(p1 + o * (r if r1 is None else r1))]
    hull(pts, col, part)


# --- the bay: the dark inside behind the door; the door's back; hinges ---------------------------------------------------
BZ = -D / 2 + DOOR_T
box((-W / 2 + 0.1, DOOR_Y0 - 0.02, BZ + 0.08), (W / 2 - 0.1, DOOR_Y1 + 0.02, D / 2 - 0.25), C_SOOT)
# (its frame round the opening, covering the cut edge of the shell)
for x0, x1 in ((-W / 2 + 0.04, -W / 2 + 0.2), (W / 2 - 0.2, W / 2 - 0.04)):
    box((x0, DOOR_Y0, BZ - 0.005), (x1, DOOR_Y1, BZ + 0.2), C_DARK)
for y0, y1 in ((DOOR_Y0 - 0.1, DOOR_Y0 + 0.1), (DOOR_Y1 - 0.1, DOOR_Y1 + 0.1)):
    box((-W / 2 + 0.04, y0, BZ - 0.005), (W / 2 - 0.04, y1, BZ + 0.2), C_DARK)
box((-W / 2 + 0.04, DOOR_Y0 + 0.04, -D / 2 + DOOR_T - 0.01), (W / 2 - 0.04, DOOR_Y1 - 0.04, -D / 2 + DOOR_T + 0.05), C_PANEL2, "door_in", ch=0.02)
# --- the door's rails (real metres: the container's 7 m across, its door face 2.77 m out): four of them, two heights a side,
# each a sleeve in the bay, a middle stage and an inner stage on the door; closed, all three nested inside --------------------
for rx in (-2.98, 2.98):
    for ry in (4.6, 10.6):
        box((rx - 0.24, ry - 0.3, -2.6), (rx + 0.24, ry + 0.3, 2.0), C_DARK, "slide_s", ch=0.04)
        box((rx - 0.18, ry - 0.23, -2.7), (rx + 0.18, ry + 0.23, 0.9), C_METAL, "slide_m", ch=0.03)
        box((rx - 0.12, ry - 0.16, -2.75), (rx + 0.12, ry + 0.16, 0.83), C_PANEL2, "slide_i", ch=0.02)
        box((rx - 0.22, ry - 0.26, -2.76), (rx + 0.22, ry + 0.26, -2.5), C_YEL, "slide_i")  # (its plate on the door)
# --- the retro thrusters: four nozzles in the underside, nothing on the sides (the Developer 2026-11-06) ---------------------
RX, RZ_ = 1.38, 0.98
for sx in (-1, 1):
    for sz in (-1, 1):
        cyl((sx * RX, 0.28, sz * RZ_), (sx * RX, 0.03, sz * RZ_), 0.2, C_MOTOR, "thrusters", n=8, r1=0.34)
        cyl((sx * RX, 0.06, sz * RZ_), (sx * RX, 0.02, sz * RZ_), 0.29, C_SOOT, "thrusters", n=8)
# --- the flame ---------------------------------------------------------------------------------------------------------------
cyl((0, 0, 0), (0, -1, 0), 1.0, C_FLAME, "flame", n=8, r1=0.02)
# --- the weapons rack (built at the old size like the rest): a back frame, a floor tray of magazines, cradle bars and clamps
# (the shield to the left, the swords to the right, the rifles in front of the shield: scripts/resupply.gd _rack_gear) -------
RZ0, RZ1 = -D / 2 + DOOR_T + 0.12, D / 2 - 0.35
for sx in (-1, 1):
    box((sx * 1.5 - 0.07, 0.75, RZ1 - 0.07), (sx * 1.5 + 0.07, 9.4, RZ1 + 0.07), C_METAL, "rack")
    box((sx * 1.5 - 0.07, 0.75, RZ0 - 0.07), (sx * 1.5 + 0.07, 1.6, RZ0 + 0.07), C_METAL, "rack")
for sx in (-1, 1):  # (the runners)
    box((sx * 1.3 - 0.1, 0.56, RZ0 - 0.1), (sx * 1.3 + 0.1, 0.72, RZ1), C_DARK, "rail")
box((-1.6, 0.75, RZ0 - 0.05), (1.6, 0.9, RZ1 + 0.05), C_METAL, "rack")  # (the floor)
box((-1.6, 1.5, RZ0 - 0.05), (1.6, 1.6, RZ0 + 0.1), C_METAL, "rack")  # (the tray's lip)
for y in (3.0, 5.6, 8.2, 9.3):  # (the back's cross bars)
    box((-1.6, y - 0.06, RZ1 - 0.06), (1.6, y + 0.06, RZ1 + 0.06), C_METAL, "rack")
for y in (3.0, 5.6, 8.2):  # (the clamps' arms off them, toward the gear)
    for x in (-1.15, -0.2, 0.95, 1.4):
        box((x - 0.05, y - 0.05, RZ1 - 1.0), (x + 0.05, y + 0.05, RZ1), C_DARK, "rack")
        box((x - 0.09, y - 0.12, RZ1 - 1.08), (x + 0.09, y + 0.12, RZ1 - 0.92), C_YEL, "rack")
for k in range(7):  # (a row of magazines along the tray's front)
    cu = -1.38 + k * 0.46
    box((cu - 0.17, 0.9, RZ0 + 0.05), (cu + 0.17, 1.45, RZ0 + 0.85), C_MAG, "rack", ch=0.03)

# --- a landing leg (real metres): the hinge block, a box strut with a piston along it, the pad -----------------------------
_LA = math.atan2(LEG_H0, LEG_OUT)
_LL = math.hypot(LEG_H0, LEG_OUT)
_ld = Vector((math.cos(_LA), -math.sin(_LA), 0.0))
_lp = Vector((-_ld.y, _ld.x, 0.0))  # (the strut's up side)
box((-0.3, -0.3, -0.36), (0.3, 0.3, 0.36), C_DARK, "leg", ch=0.05)


def _strut(a, b, r, col):
    a, b = Vector(a), Vector(b)
    pts = []
    for e in (-r, r):
        for f in (-r, r):
            for q in (a, b):
                pts.append(tuple(q + _lp * e + Vector((0, 0, f))))
    hull(pts, col, "leg")


_strut((0, 0, 0), tuple(_ld * (_LL - 0.2)), 0.17, C_MOTOR)
_strut(tuple(_ld * 0.5 + _lp * 0.3), tuple(_ld * (_LL * 0.72) + _lp * 0.3), 0.08, C_METAL)  # (its damper)
box((-0.1 + _ld.x * 0.4, 0.22 + _ld.y * 0.4, -0.12), (0.1 + _ld.x * 0.4, 0.42 + _ld.y * 0.4, 0.12), C_YEL, "leg")
_ft = _ld * _LL
box((_ft.x - 0.55, _ft.y, -0.55), (_ft.x + 0.55, _ft.y + 0.16, 0.55), C_DARK, "leg", ch=0.04)
box((_ft.x - 0.2, _ft.y + 0.1, -0.2), (_ft.x + 0.2, _ft.y + 0.45, 0.2), C_METAL, "leg")
# --- the missile: the clamshell, split down x = 0; a black roll pattern, a yellow seam ------------------------------------------
PROF = [(-0.1, R_M), (FAIR_TOP, R_M), (FAIR_TOP + NOSE * 0.42, R_M * 0.76), (FAIR_TOP + NOSE * 0.76, R_M * 0.4), (FAIR_TOP + NOSE, 0.22)]
N_HALF = 8
for side, part in ((-1.0, "fairing_l"), (1.0, "fairing_r")):
    for (y0, r0), (y1, r1) in zip(PROF, PROF[1:]):
        for k in range(N_HALF):
            a0, a1 = math.pi * k / N_HALF, math.pi * (k + 1) / N_HALF
            roll = (k in (2, 3)) if y1 <= FAIR_TOP else False
            q = []
            for (y, r) in ((y0, r0), (y1, r1)):
                for ang in (a0, a1):
                    q.append((side * r * math.sin(ang), y, r * math.cos(ang)))
                    q.append((side * (r - 0.1) * math.sin(ang), y, (r - 0.1) * math.cos(ang)))
            hull(q, C_FAIR2 if roll else C_FAIR, part)
    # (its seam and the frames that hold the container)
    for z in (-1, 1):
        box((side * 0.0, -0.1, z * R_M * 0.97 - 0.08), (side * 0.1, FAIR_TOP, z * R_M * 0.97 + 0.08), C_YEL, part)
    for y in (0.6, 6.0, 11.4):
        box((side * 2.5, y - 0.08, -1.45), (side * 2.82, y + 0.08, 1.45), C_METAL, part)
# --- the motor ---------------------------------------------------------------------------------------------------------------
cyl((0, -0.1, 0), (0, -BOOST * 0.72, 0), R_M, C_MOTOR, "booster", n=16)
cyl((0, -BOOST * 0.72, 0), (0, -BOOST, 0), R_M * 0.5, C_METAL, "booster", n=12, r1=R_M * 0.78)
cyl((0, -BOOST + 0.03, 0), (0, -BOOST - 0.02, 0), R_M * 0.66, C_SOOT, "booster", n=12)
for k in range(4):
    t = math.pi * 0.25 + k * math.pi * 0.5
    ca, sa = math.cos(t), math.sin(t)
    fin = [(R_M - 0.1, -0.5), (R_M - 0.1, -BOOST * 0.72), (R_M + 2.2, -BOOST - 0.7), (R_M + 2.2, -BOOST + 0.2)]
    hull([(ca * r + (-sa) * e, y, sa * r + ca * e) for (r, y) in fin for e in (-0.05, 0.05)], C_FAIR, "booster")

# --- the bake: one map, a pattern per surface, ambient occlusion over all -----------------------------------------------------
bmesh.ops.remove_doubles(BM, verts=BM.verts, dist=1e-6)
me = bpy.data.meshes.new("pod")
BM.to_mesh(me)
BM.free()
for p in me.polygons:
    p.use_smooth = False
ca_ = me.attributes["Col"]
me.color_attributes.active_color_name = "Col"
ob = bpy.data.objects.new("pod", me)
sc = bpy.context.scene
sc.collection.objects.link(ob)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50.0), island_margin=0.004, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")


def mix_mul(nt, a_, b_):
    m = nt.nodes.new("ShaderNodeMixRGB")
    m.blend_type = "MULTIPLY"
    m.inputs[0].default_value = 1.0
    nt.links.new(a_, m.inputs[1])
    nt.links.new(b_, m.inputs[2])
    return m.outputs[0]


def ramp(nt, src, stops):
    r = nt.nodes.new("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    els[0].position, els[0].color = stops[0][0], (stops[0][1],) * 3 + (1,)
    els[1].position, els[1].color = stops[-1][0], (stops[-1][1],) * 3 + (1,)
    for pos, v in stops[1:-1]:
        e = els.new(pos)
        e.color = (v,) * 3 + (1,)
    nt.links.new(src, r.inputs[0])
    return r.outputs[0]


def noise(nt, tc, scale, detail=2.0, stretch=None):
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = detail
    if stretch:
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        nt.links.new(tc.outputs["Object"], mp.inputs[0])
        nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    else:
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    return nz.outputs["Fac"]


def pat_paint(nt, tc):  # (worn paint: a soft mottle, streaks down the face (grime runs down), a fine grain)
    a_ = ramp(nt, noise(nt, tc, 1.6, 4.0), [(0.36, 0.92), (0.66, 1.04)])
    b_ = ramp(nt, noise(nt, tc, 5.0, 3.0, (9.0, 9.0, 0.5)), [(0.42, 0.8), (0.6, 1.02)])  # (Blender z is up)
    c_ = ramp(nt, noise(nt, tc, 150.0), [(0.3, 0.92), (0.7, 1.05)])
    return mix_mul(nt, mix_mul(nt, a_, b_), c_)


def pat_metal(nt, tc):
    return mix_mul(nt, ramp(nt, noise(nt, tc, 40.0, 2.0, (1.0, 1.0, 12.0)), [(0.3, 0.8), (0.7, 1.15)]), ramp(nt, noise(nt, tc, 3.0, 3.0), [(0.4, 0.8), (0.65, 1.05)]))


def pat_cloth(nt, tc):
    return ramp(nt, noise(nt, tc, 60.0, 1.0), [(0.35, 0.9), (0.65, 1.04)])


def pat_plain(nt, tc):
    v = nt.nodes.new("ShaderNodeValue")
    v.outputs[0].default_value = 1.0
    return v.outputs[0]


def nodes_mat(name, pattern):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out_ = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "Col"
    tc = nt.nodes.new("ShaderNodeTexCoord")
    fac = pattern(nt, tc)
    nt.links.new(mix_mul(nt, at.outputs["Color"], fac), em.inputs["Color"])
    nt.links.new(em.outputs[0], out_.inputs["Surface"])
    return m


MATS = {"paint": nodes_mat("paint", pat_paint), "metal": nodes_mat("metal", pat_metal), "cloth": nodes_mat("cloth", pat_cloth), "plain": nodes_mat("plain", pat_plain)}
ORDER = list(MATS)
for m in MATS.values():
    me.materials.append(m)
_cd = me.attributes["Col"].data
_fc = [tuple(_cd[poly.loop_indices[0]].color[:3]) for poly in me.polygons]  # (read first: setting material_index moves the attributes)
for poly, c in zip(me.polygons, _fc):
    best = min(KIND, key=lambda k: sum((c[i] - k[i]) ** 2 for i in range(3)))
    poly.material_index = ORDER.index(KIND[best]) if sum((c[i] - best[i]) ** 2 for i in range(3)) < 0.002 else ORDER.index("plain")

import numpy as np  # noqa: E402

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 16
sc.render.bake.margin = 5
sc.world = bpy.data.worlds.new("w")
sc.world.light_settings.distance = 0.5


def bake(kind, img):
    for m in MATS.values():
        tn = m.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        m.node_tree.nodes.active = tn
    bpy.ops.object.bake(type=kind)
    for m in MATS.values():
        m.node_tree.nodes.remove(m.node_tree.nodes.active)


emit = bpy.data.images.new("e", TEX, TEX, alpha=False, float_buffer=True)
ao = bpy.data.images.new("a", TEX, TEX, alpha=False, float_buffer=True)
bake("EMIT", emit)
bake("AO", ao)
E = np.array(emit.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
A = np.array(ao.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
F = E.copy()
F[..., :3] = np.clip(E[..., :3] * (0.42 + 0.58 * A[..., :1]), 0.0, 1.0)
F[..., :3] = np.where(F[..., :3] <= 0.0031308, F[..., :3] * 12.92, 1.055 * np.power(F[..., :3], 1 / 2.4) - 0.055)
albedo = bpy.data.images.new("supply_pod_albedo", TEX, TEX, alpha=False)
albedo.pixels[:] = F.reshape(-1)
PNG = os.path.join(os.path.dirname(OUT), "supply_pod_albedo.png")
albedo.filepath_raw = PNG
albedo.file_format = "PNG"
albedo.save()

# --- out: each part its own object, about its pivot ---------------------------------------------------------------------
me.materials.clear()
tex_mat = bpy.data.materials.new("supply_pod")
tex_mat.use_nodes = True
_ti = tex_mat.node_tree.nodes.new("ShaderNodeTexImage")
_ti.image = albedo
tex_mat.node_tree.links.new(_ti.outputs[0], tex_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
objs = {}
tris = {}
src = bmesh.new()
src.from_mesh(me)
for i, part in enumerate(PARTS):
    b2 = src.copy()
    pl2 = b2.faces.layers.int["part"]
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if f[pl2] != i], context="FACES")
    piv = Vector(bl(PIVOT[part]))
    for v in b2.verts:
        v.co -= piv
    m2 = bpy.data.meshes.new(part)
    b2.to_mesh(m2)
    b2.free()
    m2.materials.append(tex_mat)
    for p in m2.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new(part, m2)
    o.location = piv
    sc.collection.objects.link(o)
    objs[part] = o
    tris[part] = sum(len(p.vertices) - 2 for p in m2.polygons)
src.free()
bpy.data.objects.remove(ob)

# --- the shell: Meshy's, its cleanest quarter mirrored round, the door cut off ---------------------------------------------
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=SHELL_SRC)
imp = [o for o in bpy.data.objects if o not in before and o.type == "MESH"][0]
shell_img = next(n.image for mt in imp.data.materials for n in mt.node_tree.nodes if n.type == "TEX_IMAGE")
hb = bmesh.new()
hb.from_mesh(imp.data)
hb.transform(imp.matrix_world)
bmesh.ops.remove_doubles(hb, verts=hb.verts[:], dist=1e-6)
lo = Vector([min(v.co[k] for v in hb.verts) for k in range(3)])
hi = Vector([max(v.co[k] for v in hb.verts) for k in range(3)])
k_ = H / (hi.z - lo.z)
for v in hb.verts:
    v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * k_, (v.co.y - (lo.y + hi.y) / 2) * k_, (v.co.z - lo.z) * k_))
# (the quarter x < 0, y > 0: the other three had a broken groove, jagged arches, smears)
bmesh.ops.bisect_plane(hb, geom=hb.verts[:] + hb.edges[:] + hb.faces[:], plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_outer=True)
bmesh.ops.bisect_plane(hb, geom=hb.verts[:] + hb.edges[:] + hb.faces[:], plane_co=(0, 0, 0), plane_no=(0, -1, 0), clear_outer=True)
for ax in ("X", "Y"):
    bmesh.ops.mirror(hb, geom=hb.verts[:] + hb.edges[:] + hb.faces[:], axis=ax, merge_dist=0.002)
bmesh.ops.recalc_face_normals(hb, faces=hb.faces[:])
# (flat areas merged, the UV islands kept: the shape and the texture untouched)
bmesh.ops.dissolve_limit(hb, angle_limit=math.radians(1.5), use_dissolve_boundaries=False, verts=hb.verts[:], edges=hb.edges[:], delimit={"UV"})
bmesh.ops.triangulate(hb, faces=hb.faces[:])
real_w = max(abs(v.co.x) for v in hb.verts) * 2
real_d = max(abs(v.co.y) for v in hb.verts) * 2
# (the door: the front skin, the game's -z is Blender's +y, between the plinth and the top lugs)
by = D / 2 - DOOR_T
for co, no in (((0, by, 0), (0, 1, 0)), ((0, 0, DOOR_Y0), (0, 0, 1)), ((0, 0, DOOR_Y1), (0, 0, 1))):
    bmesh.ops.bisect_plane(hb, geom=hb.verts[:] + hb.edges[:] + hb.faces[:], plane_co=co, plane_no=no)
hb.faces.ensure_lookup_table()
hb.faces.index_update()
door_i = {f.index for f in hb.faces if f.calc_center_median().y > by and DOOR_Y0 < f.calc_center_median().z < DOOR_Y1}
shell_mat = bpy.data.materials.new("supply_pod_shell")
shell_mat.use_nodes = True
_ts = shell_mat.node_tree.nodes.new("ShaderNodeTexImage")
_ts.image = shell_img
shell_mat.node_tree.links.new(_ts.outputs[0], shell_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
for part, want_door in (("shell", False), ("door", True)):
    b2 = hb.copy()
    b2.faces.ensure_lookup_table()
    b2.faces.index_update()
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if (f.index in door_i) != want_door], context="FACES")
    piv = Vector(bl(PIVOT[part]))
    for v in b2.verts:
        v.co -= piv
    m2 = bpy.data.meshes.new(part)
    b2.to_mesh(m2)
    b2.free()
    m2.materials.clear()
    m2.materials.append(shell_mat)
    for p in m2.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new(part, m2)
    o.location = piv
    sc.collection.objects.link(o)
    objs[part] = o
    tris[part] = sum(len(p.vertices) - 2 for p in m2.polygons)
hb.free()
bpy.data.objects.remove(imp)
print("SUPPLY POD shell: %.2f x %.2f m (W %.2f, D %.2f)" % (real_w, real_d, W, D))
shell_png = os.path.join(os.path.dirname(OUT), "supply_pod_shell.png")
_si = shell_img.copy()
_si.scale(1024, 1024)
_si.filepath_raw = shell_png
_si.file_format = "PNG"
_si.save()

# --- the real size: everything but the leg and the flame (authored at theirs) scaled SX across, SY up --------------------
from mathutils import Matrix  # noqa: E402

for nm, o in objs.items():
    if nm in REAL:
        continue
    o.data.transform(Matrix.Diagonal((SX, SX, SY, 1.0)))
    o.location = Vector((o.location.x * SX, o.location.y * SX, o.location.z * SY))
print("SUPPLY POD real size: %.2f x %.2f x %.2f m" % (W * SX, D * SX, H * SY))

for o in sc.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_normals=True, export_materials="NONE", export_vertex_color="NONE")
print("SUPPLY POD wrote %s: %s, %d tris" % (OUT, tris, sum(tris.values())))

# --- previews -----------------------------------------------------------------------------------------------------------
if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 800, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 60
    CLOSED = ("shell", "door", "door_in", "bay", "thrusters")

    def show(*names):
        for n, o in objs.items():
            o.hide_render = n not in names

    def shot(name, game_pos, game_tgt):
        cam.location = Vector(bl(game_pos)) * 1.6
        cam.rotation_euler = (Vector(bl(game_tgt)) * 1.6 - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    for k_, (cx, cz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        lo = objs["leg"] if k_ == 0 else objs["leg"].copy()
        if k_:
            sc.collection.objects.link(lo)
            objs["leg%d" % k_] = lo
        lo.location = Vector(bl((cx * (W * SX / 2 + 0.1), LEG_H0, cz * (D * SX / 2 + 0.1))))
        lo.rotation_euler = (0, 0, math.atan2(cz * D, cx * W) * -1.0 + 0.0)
    CLOSED = CLOSED + ("leg", "leg1", "leg2", "leg3")
    show(*CLOSED)
    shot("closed_front", (9, 7, -22), (0, 5, 0))
    shot("closed_back", (-9, 7, 22), (0, 5, 0))
    show(*CLOSED, "rack", "rail")
    for dn in ("door", "door_in"):
        objs[dn].rotation_euler[2] = math.radians(115)
    objs["rack"].location = Vector(bl((0, 0, D / 2 - 0.2 - 2.2)))
    objs["rail"].location = Vector(bl((0, 0, D / 2 - 0.2 - 1.1)))
    shot("open", (9, 7, -22), (0, 5, -1))
    for dn in ("door", "door_in"):
        objs[dn].rotation_euler[2] = 0.0
    objs["rack"].location = Vector(bl(PIVOT["rack"]))
    objs["rail"].location = Vector(bl(PIVOT["rail"]))
    show(*CLOSED, "fairing_l", "fairing_r", "booster")
    shot("missile", (26, 10, -38), (0, 6, 0))
    objs["fairing_l"].location = Vector(bl((-7, 1, 0)))
    objs["fairing_l"].rotation_euler[1] = math.radians(14)
    objs["fairing_r"].location = Vector(bl((7, 1, 0)))
    objs["fairing_r"].rotation_euler[1] = math.radians(-14)
    objs["booster"].location = Vector(bl((0, -5, 0)))
    shot("separation", (22, 8, -46), (0, 6, 0))
