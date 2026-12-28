"""THE SEAWALL's wall turret, wrecked (the Developer's playtest: "turrets have a wrecked/destroyed model"): the real wall_turret.glb
torn apart by claws: its housing slumped over on its ring, the side plates peeled back, the rear ripped open, three claw rakes down
the front-left, the top hatch knocked askew and the barrel folded over. Same origin, scale and facing as the turret (barrel
along Blender -y, ring on z = 0), one mesh with two surfaces (steel, barrel), no armature, so it draws through a MultiMesh per part
like the turret. The burn is baked: darkened copies of the turret's two tiles in the glb and vertex colours (char around every tear).

Writes assets/seawall/turret_wreck.glb from assets/seawall/wall_turret.glb:

    blender -b -P tools/blender/seawall_turret_wreck.py
"""
import bpy
import bmesh
import math
import os
import random
import numpy as np
from mathutils import Vector, Matrix, kdtree, noise, bvhtree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets", "seawall", "wall_turret.glb")
OUT = os.path.join(ROOT, "assets", "seawall", "turret_wreck.glb")
STEEL_TEX = os.path.join(ROOT, "assets", "seawall", "turret_steel.png")
BARREL_TEX = os.path.join(ROOT, "assets", "seawall", "turret_barrel.png")
TILE = 5.0  # (as seawall_turret_skin.py)
BARREL_TILE = 4.0
TRI_LIMIT = 2500  # (the intact turret's)
RING_TRIS = 640  # the base ring's triangles above its foot (it was 1 300 of decimation noise and the tears need the budget)

CX, CY = -0.12, 2.47  # the housing's axis on the ground plane
RING_TOP = 3.08  # (below: the base ring; above: the housing, which is what slumps)
LID_Z = 9.86  # (above: the hatch on top)
M_PER_DEG = 5.0 * math.pi / 180.0
L_EDGE = 1.15  # triangle edges along a tear
L_FLAP = 2.8  # inside a peeled plate (enough to curl it)
RIM = 0.3  # the armour's thickness at a tear

random.seed(87)


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def nz(p, f=1.0, off=0.0):
    return noise.noise(Vector((p[0] * f + off, p[1] * f - off * 0.7, p[2] * f + off * 1.3)))


def theta(p):
    return math.degrees(math.atan2(p[0] - CX, -(p[1] - CY)))  # 0 = the barrel's side, +90 = +x, 180 = the back


def radial(p):
    return Vector((p[0] - CX, p[1] - CY, 0.0))


# ---- the damage, drawn on the housing unrolled: (degrees round it, height) ----
class Region:
    def __init__(self, name, pts, kind, hinge=None, ang=(0.0, 0.0)):
        self.name = name
        self.kind = kind  # "flap" stays on by its hinge; "hole" is removed
        self.t0 = sum(p[0] for p in pts) / len(pts)
        self.poly = [(p[0] * M_PER_DEG, p[1]) for p in pts]
        self.hinge = hinge
        self.ang = ang

    def uv(self, p):
        d = ((theta(p) - self.t0 + 180.0) % 360.0) - 180.0
        return ((self.t0 + d) * M_PER_DEG, p[2])

    def sd(self, p, jag=0.0):
        """Signed distance inside the outline (+ inside), metres, on the unrolled housing."""
        u, v = self.uv(p)
        best = 1e9
        inside = False
        n = len(self.poly)
        for i in range(n):
            ax, ay = self.poly[i]
            bx, by = self.poly[(i + 1) % n]
            ex, ey = bx - ax, by - ay
            k = max(0.0, min(1.0, ((u - ax) * ex + (v - ay) * ey) / (ex * ex + ey * ey)))
            best = min(best, math.hypot(u - ax - ex * k, v - ay - ey * k))
            if (ay > v) != (by > v) and u < ax + (v - ay) / (by - ay) * (bx - ax):
                inside = not inside
        s = best if inside else -best
        return s + jag * nz(p, 1.3, 11.0) + jag * 0.5 * nz(p, 3.1, 37.0)

    def s(self, p):
        """How far from the hinge along the plate, metres."""
        u, v = self.uv(p)
        h = self.hinge
        if h[0] == "bottom":
            return v - h[1]
        return abs(u - h[1] * M_PER_DEG)


FLAPS = [
    # the +x side's plate: torn free on three sides, peeled down and out from its foot
    Region("peel_side", [(46, 4.7), (98, 4.7), (104, 6.6), (94, 8.8), (76, 8.3), (60, 9.0), (44, 7.0)], "flap",
           ("bottom", 4.85), (0.25, 0.13)),
    # the left-rear plate: a door wrenched open on its forward edge
    Region("peel_rear", [(-150, 5.2), (-118, 4.9), (-114, 7.0), (-122, 9.0), (-138, 8.5), (-150, 9.1), (-154, 7.0)], "flap",
           ("side", -116.0), (0.45, 0.2)),
]
HOLES = [
    # the rear: the plate gone, the inside open
    Region("rip_rear", [(138, 6.0), (155, 5.0), (178, 5.5), (190, 7.0), (184, 9.0), (165, 8.6), (150, 9.2), (135, 7.8)], "hole"),
    # three claw rakes down the front-left (the claws came down the gun's left shoulder)
    Region("rake_1", [(-92, 9.2), (-86, 9.3), (-60, 5.0), (-63, 4.7)], "hole"),
    Region("rake_2", [(-74, 9.3), (-67, 9.3), (-42, 5.2), (-45, 4.9)], "hole"),
    Region("rake_3", [(-57, 9.2), (-51, 9.1), (-30, 6.0), (-33, 5.7)], "hole"),
]
RAKES = [r for r in HOLES if r.name.startswith("rake")]
REGIONS = FLAPS + HOLES


# ---- the source ----
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
if len(ob.data.materials) != 2:
    raise RuntimeError("expected the turret's two surfaces (steel, barrel)")
SRC_TRIS = sum(len(p.vertices) - 2 for p in ob.data.polygons)
bm = bmesh.new()
bm.from_mesh(ob.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)  # (flat-shaded: every corner split; welded so the skin tears as one)

# (triangles for the tears: the ring's underside is never seen, and the decimated source's near-coplanar triangles merge without changing its shape)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < 0.12 and f.normal.z < -0.5], context="FACES")
bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(5.0), use_dissolve_boundaries=False, verts=bm.verts[:], edges=bm.edges[:], delimit={"MATERIAL"})
ring_vs = [v for v in bm.verts if v.co.z < RING_TOP]
bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(11.0), use_dissolve_boundaries=False, verts=ring_vs, edges=[e for e in bm.edges if all(v.co.z < RING_TOP for v in e.verts)], delimit={"MATERIAL"})
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])


def collapse_shortest(pred, max_len=None, keep_tris=None):
    """Collapse the shortest edges that pass pred (a greedy pass of disjoint ones at a time), until keep_tris triangles pass or none is under max_len."""
    for _ in range(40):
        count = sum(1 for f in bm.faces if all(pred(v) for v in f.verts))
        if keep_tris is not None and count <= keep_tris:
            break
        es = sorted((e for e in bm.edges if pred(e.verts[0]) and pred(e.verts[1])), key=lambda e: e.calc_length())
        if max_len is not None:
            es = [e for e in es if e.calc_length() < max_len]
        if not es:
            break
        used = set()
        batch = []
        for e in es:
            if e.verts[0] in used or e.verts[1] in used:
                continue
            batch.append(e)
            if keep_tris is not None and len(batch) * 2 >= count - keep_tris:
                break
            for v in e.verts:
                used.add(v)
                used.update(x.other_vert(v) for x in v.link_edges)
        bmesh.ops.collapse(bm, edges=batch, uvs=False)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])


collapse_shortest(lambda v: 0.3 < v.co.z < RING_TOP, keep_tris=RING_TRIS)  # (the ring's small noise; its foot stays a clean circle on the wall)
collapse_shortest(lambda v: v.co.z >= RING_TOP and all(f.material_index == 0 for f in v.link_faces), max_len=0.16)
print("after clean-up:", len(bm.faces), "ring", sum(1 for f in bm.faces if max(v.co.z for v in f.verts) < RING_TOP))


def is_shell(f):
    c = f.calc_center_median()
    return f.material_index == 0 and c.z > RING_TOP + 1.0 and c.z < LID_Z and radial(c).length > 2.8


# ---- finer triangles where it tears ----
def target(p):
    best = 99.0
    for r in REGIONS:
        s = r.sd(p)
        if abs(s) < 0.75:
            best = min(best, L_EDGE)
        elif s > 0.0 and r.kind == "flap":
            best = min(best, L_FLAP)
    return best


for _pass in range(5):
    cut = []
    for e in bm.edges:
        if not e.link_faces or not all(is_shell(f) for f in e.link_faces):
            continue
        if e.calc_length() > target((e.verts[0].co + e.verts[1].co) * 0.5):
            cut.append(e)
    if not cut:
        break
    bmesh.ops.subdivide_edges(bm, edges=cut, cuts=1, use_grid_fill=False)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])

# the barrel: rings along it for the fold
barrel = [f for f in bm.faces if f.material_index == 1]
AX_X = sum(f.calc_center_median().x for f in barrel) / len(barrel)
AX_Z = sum(f.calc_center_median().z for f in barrel) / len(barrel)
ROOT_Y = -4.75
for y in (-5.75, -6.05, -6.35, -6.65):
    fs = [f for f in bm.faces if f.material_index == 1]
    es = list({e for f in fs for e in f.edges})
    vs = list({v for f in fs for v in f.verts})
    bmesh.ops.bisect_plane(bm, geom=fs + es + vs, dist=0.0005, plane_co=(0, y, 0), plane_no=(0, 1, 0))
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])

# ---- tear it ----
bm.edges.ensure_lookup_table()
flap_of_face = {}
for f in bm.faces:
    if not is_shell(f):
        continue
    c = f.calc_center_median()
    for r in FLAPS:
        if r.sd(c, 0.18) > 0.0:
            flap_of_face[f] = r
hole_faces = set()
for f in bm.faces:
    if is_shell(f) and f not in flap_of_face:
        c = f.calc_center_median()
        if any(r.sd(c, 0.18) > 0.0 for r in HOLES):
            hole_faces.add(f)

# the hatch on top: everything above the housing's shoulder, wrenched up on one edge
lid_faces = {f for f in bm.faces if f.calc_center_median().z > LID_Z and f.material_index == 0}
torn = [e for e in bm.edges if sum(1 for f in e.link_faces if f in lid_faces) == 1 and len(e.link_faces) == 2 and (e.verts[0].co.x + e.verts[1].co.x) * 0.5 > CX - 2.8]
for r in FLAPS:
    for e in bm.edges:
        n = sum(1 for f in e.link_faces if flap_of_face.get(f) is r)
        if len(e.link_faces) == 2 and n == 1 and r.s((e.verts[0].co + e.verts[1].co) * 0.5) > 0.35:
            torn.append(e)
hole_rims = [e for e in bm.edges if sum(1 for f in e.link_faces if f in hole_faces) == 1 and len(e.link_faces) == 2]
ret = bmesh.ops.split_edges(bm, edges=torn)
rims = [e for e in ret["edges"] if e.is_boundary] + hole_rims
bmesh.ops.delete(bm, geom=list(hole_faces), context="FACES_ONLY")
rims = sorted((e for e in set(rims) if e.is_valid and e.is_boundary and max(v.co.z for v in e.verts) < LID_Z - 0.2), key=lambda e: tuple(e.verts[0].co + e.verts[1].co))  # (the hatch's edge stays its own; sorted: the same teeth every build)

flap_of_v = {}
lid_v = set()
for f, r in flap_of_face.items():
    for v in f.verts:
        flap_of_v[v] = r
for f in lid_faces:
    lid_v.update(f.verts)
for v in bm.verts:
    if v.co.z > 10.4:  # (the periscope, standing on the hatch: pushed into it so it stays on)
        lid_v.add(v)
        if v.co.x < 0.3 and v.co.y > 4.3 and v.co.y < 5.2:
            v.co.z -= 0.55

# (saw teeth: the tear's edge in and out along the plate)
jag_v = {}
for e in rims:
    for v in e.verts:
        jag_v.setdefault(v, []).append(e)
for v, es in jag_v.items():
    if v.co.z <= RING_TOP or radial(v.co).length < 1.0:
        continue
    d = (es[0].verts[0].co - es[0].verts[1].co).normalized()
    t = d.cross(radial(v.co).normalized())
    if t.length > 0.01:
        v.co += t.normalized() * random.choice((-1, 1)) * random.uniform(0.06, 0.26)

# (the armour's thickness at every tear)
rim_faces = set()
rake_v = [v for e in rims if any(r.sd((e.verts[0].co + e.verts[1].co) * 0.5) > -0.8 for r in RAKES) for v in e.verts]
rims = [e for e in rims if not any(r.sd((e.verts[0].co + e.verts[1].co) * 0.5) > -0.8 for r in RAKES)]  # (the claw slits stay thin: no rim on them)
res = bmesh.ops.extrude_edge_only(bm, edges=rims)
new_v = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
newset = set(new_v)
for v in new_v:
    old = None
    for e in v.link_edges:
        o = e.other_vert(v)
        if o not in newset:
            old = o
            break
    if old is not None:
        if old in flap_of_v:
            flap_of_v[v] = flap_of_v[old]
        if old in lid_v:
            lid_v.add(v)
    rad = radial(v.co)
    v.co -= (rad.normalized() if rad.length > 0.3 else Vector((0, 0, 1))) * RIM
    v.co.z -= 0.04
for g in res["geom"]:
    if isinstance(g, bmesh.types.BMFace):
        rim_faces.add(g)
damage_pts = [v.co.copy() for v in new_v]  # (before anything moves: re-read below)
damage_v = list(set(new_v) | set(rake_v))

# the insides the tears show: the gun's breech slewed off its mount, the sheared frames of the rear (steel, charred)
inner_faces = set()


def box(center, size, rot=(0.0, 0.0, 0.0)):
    m = Matrix.Translation(center) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X") @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    fs = list({f for v in r["verts"] for f in v.link_faces})
    bmesh.ops.triangulate(bm, faces=fs)
    fs = list({f for v in r["verts"] for f in v.link_faces})
    for f in fs:
        f.material_index = 0
        inner_faces.add(f)
    return r["verts"]


box((AX_X - 0.2, 0.5, 6.0), (1.9, 6.0, 1.7), (0.42, 0.1, 0.16))  # the breech, dropped off its trunnions onto the floor
box((AX_X + 1.5, 2.2, 4.3), (1.0, 3.0, 1.1), (-0.25, 0.3, 0.5))
# (the frames at the rear rip: sheared stumps standing up off the floor)
box((CX + 2.3, CY + 4.2, 5.2), (0.42, 0.42, 4.2), (0.22, 0.14, 0.3))
box((CX - 0.8, CY + 4.9, 5.0), (0.42, 0.42, 3.6), (0.3, -0.1, -0.2))
box((CX + 0.75, CY + 4.55, 6.2), (5.0, 0.5, 0.42), (0.0, 0.2, 0.12))

bm.verts.index_update()
bm.faces.index_update()

# ---- the skin: as seawall_turret_skin.py, on the new triangles (before anything moves, so the tile stays on the plates) ----
while bm.loops.layers.uv:
    bm.loops.layers.uv.remove(bm.loops.layers.uv[0])
uv = bm.loops.layers.uv.new("UVMap")
for f in bm.faces:
    if f.material_index == 1:
        for lp in f.loops:
            c = lp.vert.co
            a = math.atan2(c.x - AX_X, -(c.z - AX_Z))
            r = math.hypot(c.x - AX_X, c.z - AX_Z)
            lp[uv].uv = (-c.y / BARREL_TILE, a * max(r, 0.3) / BARREL_TILE)
        continue
    n = f.normal
    ax = max(range(3), key=lambda i: abs(n[i]))
    for lp in f.loops:
        c = lp.vert.co
        u, v = ((c.x, c.y) if ax == 2 else ((c.x, c.z) if ax == 1 else (c.y, c.z)))
        lp[uv].uv = (u / TILE, v / TILE)


# ---- bend it ----
def rotate_about(p, a, b, angle):
    axis = (b - a).normalized()
    return a + Matrix.Rotation(angle, 3, axis) @ (p - a)


def surface_point(deg, z):
    r = 6.0 - (z - 3.5) * 0.28
    a = math.radians(deg)
    return Vector((CX + math.sin(a) * r, CY - math.cos(a) * r, z))


def outward(r, a, b, s):
    """Which way round the hinge opens the plate outward."""
    u, _v = (0.0, 0.0)
    pts = [v for v, q in flap_of_v.items() if q is r and r.s(v.co) > 1.0]
    c = sum((v.co for v in pts), Vector()) / max(len(pts), 1)
    return 1.0 if radial(rotate_about(c, a, b, 0.3)).length > radial(c).length else -1.0


for r in FLAPS:
    if r.hinge[0] == "bottom":
        a, b = surface_point(r.t0 - 45.0, r.hinge[1]), surface_point(r.t0 + 45.0, r.hinge[1])
    else:
        a, b = surface_point(r.hinge[1], 4.2), surface_point(r.hinge[1], 9.9)
    sign = outward(r, a, b, 0)
    for v, q in flap_of_v.items():
        if q is not r:
            continue
        s = max(0.0, r.s(v.co))
        ang = smooth(0.0, 0.8, s) * r.ang[0] + r.ang[1] * s + 0.13 * nz(v.co, 0.7, 5.0) * smooth(0.5, 3.0, s)
        v.co = rotate_about(v.co, a, b, sign * ang)
        v.co += radial(v.co).normalized() * 0.12 * nz(v.co, 1.6, 9.0)

# the hatch knocked askew: still on its -x edge, the rest dropped into the hull
ha = Vector((CX - 3.6, CY - 3.0, LID_Z))
hb = Vector((CX - 3.6, CY + 3.0, LID_Z))
sign = -1.0 if rotate_about(Vector((CX + 3.0, CY, 10.5)), ha, hb, 0.2).z > 10.5 else 1.0  # (the far side going down into the hull)
for v in lid_v:
    v.co = rotate_about(v.co, ha, hb, sign * 0.13)

# the barrel: down off its mount, then folded over; a spine laid along the old axis
KINK = 1.55  # m along from the root
def bend_angle(t):
    return 0.42 * smooth(0.0, 0.7, t) + 1.12 * smooth(KINK - 0.35, KINK + 0.35, t)


ts, cy, cz, ang = [0.0], [ROOT_Y], [AX_Z], [0.0]
dt = 0.02
while ts[-1] < 8.0:
    a = bend_angle(ts[-1])
    ts.append(ts[-1] + dt)
    cy.append(cy[-1] - math.cos(a) * dt)
    cz.append(cz[-1] - math.sin(a) * dt)
    ang.append(a)
for v in bm.verts:
    if v.co.y > ROOT_Y or v.co.z <= RING_TOP:
        continue
    t = -(v.co.y - ROOT_Y)
    i = min(int(t / dt), len(ts) - 1)
    dz = v.co.z - AX_Z
    dx = v.co.x - AX_X
    w = math.exp(-((t - KINK) / 0.34) ** 2)
    dz *= 1.0 - 0.5 * w
    dx *= 1.0 + 0.32 * w
    a = ang[i]
    v.co = Vector((AX_X + dx + 0.28 * t * smooth(0.0, 1.0, t) * 0.5, cy[i] - math.sin(a) * dz, cz[i] + math.cos(a) * dz))

# the housing over on its ring: it pivots on the rear-right of the ring, the front-left going down
TILT_DIR = Vector((-0.55, -0.83, 0.0)).normalized()  # (the way it falls)
TILT = math.radians(10.5)
piv = Vector((CX, CY, 2.92)) - TILT_DIR * 6.3
axis = Vector((0, 0, 1)).cross(TILT_DIR).normalized()
R = Matrix.Rotation(TILT, 3, axis)
if (R @ TILT_DIR).z > 0.0:
    R = Matrix.Rotation(-TILT, 3, axis)
ring_v = [v for v in bm.verts if v.co.z < RING_TOP]
housing_v = [v for v in bm.verts if v.co.z >= RING_TOP]
for v in housing_v:
    v.co = piv + R @ (v.co - piv)


def low(p):
    """1 at the ring's side the housing came down on, 0 away from it."""
    rr = radial(p)
    return smooth(-0.2, 0.85, rr.normalized().dot(TILT_DIR)) if rr.length > 0.01 else 0.0


# (its skirt crushed where it hits the ring: folded flat and pushed out, not through)
for v in housing_v:
    floor_z = RING_TOP - 0.5 * low(v.co) - 0.06 + 0.12 * nz(v.co, 1.1, 2.0)
    if v.co.z < floor_z:
        over = floor_z - v.co.z
        v.co.z = floor_z + over * 0.22
        rr = radial(v.co).normalized()
        v.co.x += rr.x * over * 0.45
        v.co.y += rr.y * over * 0.45
    v.co += Vector((nz(v.co, 0.55, 21.0), nz(v.co, 0.55, 22.0), nz(v.co, 0.55, 23.0))) * 0.14

# (the ring sagging and gouged under the weight)
for v in ring_v:
    h = smooth(1.0, RING_TOP, v.co.z)
    l = low(v.co)
    v.co.z -= 0.55 * h * l * (0.7 + 0.5 * nz(v.co, 0.8, 3.0))
    v.co += Vector((nz(v.co, 0.9, 31.0), nz(v.co, 0.9, 32.0), 0.0)) * 0.1 * h
    if v.co.z < 0.0:
        v.co.z = 0.0

# ---- the burn ----
tree = kdtree.KDTree(len(damage_v) + 8)
for i, v in enumerate(damage_v):
    tree.insert(v.co, i)
tree.balance()
col = bm.loops.layers.float_color.new("Color")
for f in bm.faces:
    rim = f in rim_faces
    inner = f in inner_faces
    fj = random.uniform(0.86, 1.14)
    for lp in f.loops:
        p = lp.vert.co
        d = min(tree.find(p)[2], tree.find(p + Vector((0, 0, -1.3)))[2] * 1.1)  # (the soot goes up)
        t = smooth(0.15, 3.4, d)
        if f.material_index == 1:  # (the barrel: see the note at the materials)
            c = (1.0, 1.0, 1.0)
        elif inner:
            k = 0.1 + 0.08 * (nz(p, 1.0, 41.0) + 1.0)
            c = (k, k * 0.96, k * 0.92)
        elif rim:
            k = 0.5 + 0.2 * nz(p, 2.0, 43.0)  # (bright torn metal against the char)
            c = (k * 1.05, k * 0.82, k * 0.62)
        else:
            top = 0.86 if p.z < RING_TOP - 0.4 else 0.72  # (the ring got less of the fire)
            blot = 0.8 + 0.24 * nz(p, 0.25, 47.0)
            k = (0.07 + (top - 0.07) * t) * blot * fj
            rust = max(0.0, nz(p, 0.5, 53.0)) * 0.3 * t
            c = (k * (1.0 + rust * 0.5), k * (1.0 - rust * 0.35), k * (1.0 - rust * 0.75))
        lp[col] = (max(c[0], 0.02), max(c[1], 0.02), max(c[2], 0.02), 1.0)

bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=0.0005)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


# ---- no floating parts: every piece has to be standing on, or in, what is under it ----
def components():
    seen = set()
    out = []
    for v in bm.verts:
        if v in seen:
            continue
        seen.add(v)
        st, cur = [v], []
        while st:
            a = st.pop()
            cur.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    st.append(b)
        out.append(cur)
    return out


comps = components()
comps.sort(key=lambda c: -len(c))
bm.faces.ensure_lookup_table()
big = [c for c in comps if max(v.co.z for v in c) - min(v.co.z for v in c) > 0.0]
print("wreck pieces:", len(comps))
trees = []
for c in comps:
    idx = {v: i for i, v in enumerate(c)}
    fs = list({f for v in c for f in v.link_faces})
    trees.append(bvhtree.BVHTree.FromPolygons([v.co.copy() for v in c], [[idx[x] for x in f.verts] for f in fs], all_triangles=True))
# (grow from the piece on the ground: a piece is attached when it overlaps, or comes within 8 cm of, an attached one)
attached = {i for i, c in enumerate(comps) if min(v.co.z for v in c) < 0.05}
changed = True
while changed:
    changed = False
    for i, c in enumerate(comps):
        if i in attached:
            continue
        for j in attached:
            if trees[i].overlap(trees[j]) or any(trees[j].find_nearest(v.co, 0.08)[0] is not None for v in c):
                attached.add(i)
                changed = True
                break
loose = [i for i in range(len(comps)) if i not in attached]
# (a torn-off shard of a few triangles just goes; anything bigger floating is a mistake)
flecks = [i for i in loose if len(comps[i]) <= 12]
for i in flecks:
    bmesh.ops.delete(bm, geom=comps[i], context="VERTS")
loose = [i for i in loose if i not in flecks]
if loose:
    print("FLOATING:", [(len(comps[i]), [round(sum(v.co[k] for v in comps[i]) / len(comps[i]), 2) for k in range(3)]) for i in loose])
    raise RuntimeError("floating parts")

tris = len(bm.faces)
print("wreck triangles:", tris, "of the intact", SRC_TRIS)
if tris > TRI_LIMIT:
    raise RuntimeError("over the triangle budget: %d > %d" % (tris, TRI_LIMIT))

for f in bm.faces:
    f.smooth = False
me = bpy.data.meshes.new("turret_wreck")
bm.to_mesh(me)
bm.free()
me.validate()  # (the collapses can leave a duplicate triangle)
me.update()


# ---- the two tiles, burnt (the tile's own, darkened and blotched with soot, and still seamless) ----
def periodic_noise(n, cutoff, rng):
    f = np.fft.fft2(rng.standard_normal((n, n)))
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(n)[None, :]
    out = np.real(np.fft.ifft2(f * np.exp(-(fx * fx + fy * fy) / (2.0 * cutoff * cutoff))))
    return (out - out.mean()) / out.std()


def burnt(path, name, dark, seed):
    src = bpy.data.images.load(path)
    w, h = src.size
    px = np.empty(w * h * 4, dtype=np.float32)
    src.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rng = np.random.default_rng(seed)
    blot = np.clip(periodic_noise(w, 0.005, rng) * 0.34 + periodic_noise(w, 0.05, rng) * 0.06 + 0.4, 0.0, 1.0)  # (soot: soft and broad)
    k = dark * (1.0 - 0.45 * blot)
    rgb = px[:, :, :3].copy()
    rgb[:, :, 0] *= k
    rgb[:, :, 1] *= k * 0.97
    rgb[:, :, 2] *= k * 0.93
    px[:, :, :3] = np.clip(rgb, 0.0, 1.0)
    px[:, :, 3] = 1.0
    im = bpy.data.images.new(name, w, h, alpha=False)
    im.pixels.foreach_set(px.ravel())
    im.file_format = "PNG"
    im.update()
    im.pack()
    bpy.data.images.remove(src)
    return im


def material(name, im, rough, metal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False  # (the plates are seen from both sides now)
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = im
    # (the vertex colours multiply the tile: glTF's COLOR_0, Godot's albedo-from-vertex)
    vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Color"
    mix = m.node_tree.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    m.node_tree.links.new(t.outputs["Color"], mix.inputs["A"])
    m.node_tree.links.new(vc.outputs["Color"], mix.inputs["B"])
    m.node_tree.links.new(mix.outputs["Result"], b.inputs["Base Color"])
    return m


# (the barrel surface first: Godot 4.7's glTF import turns on albedo-from-vertex-colour only for a mesh's primitives after its first, and the
# char on the steel is the part that needs it; the barrel's burn is all in its tile, its vertex colours white)
mats = [material("turret_wreck_barrel", burnt(BARREL_TEX, "wreck_barrel", 0.5, 88), 0.8, 0.25),
        material("turret_wreck_steel", burnt(STEEL_TEX, "wreck_steel", 0.82, 87), 0.9, 0.12)]
idx = [1 - p.material_index for p in me.polygons]
me.materials.clear()
for m in mats:
    me.materials.append(m)
for p, k in zip(me.polygons, idx):
    p.material_index = k
    p.use_smooth = False
me.color_attributes.active_color = me.color_attributes["Color"]

wreck = bpy.data.objects.new("turret_wreck", me)
bpy.context.scene.collection.objects.link(wreck)
for o in list(bpy.context.scene.objects):
    if o != wreck:
        bpy.data.objects.remove(o)
wreck.select_set(True)
bpy.context.view_layer.objects.active = wreck
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, use_selection=True, export_vertex_color="MATERIAL", export_all_vertex_colors=False, export_animations=False, export_skins=False)
print("wrote", OUT, "tris", len(me.polygons), "surfaces", [(m.name, sum(1 for p in me.polygons if p.material_index == i)) for i, m in enumerate(me.materials)], "bbox z", round(min(v.co.z for v in me.vertices), 3), round(max(v.co.z for v in me.vertices), 3))
