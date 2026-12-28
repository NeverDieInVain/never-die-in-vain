"""Clash check for the Kagerou's pylon (the Developer 2026-10-17: "is it plausible, does it defy physics (parts sliding
through each other)"): opens assets/tsf/k89/src/k89_pintle.blend, poses its pivots as MechV3.pose_pintle / pose_t87 /
_pose_posts do through the deploy, and reports every pair of parts whose meshes intersect (BVH overlap, after
shrinking each part a hair so faces merely touching don't count).

Run: blender -b --python tools/blender/pylon_clash.py
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "assets", "tsf", "k89", "src", "k89_pintle.blend"))
P = {o.name[len("pivot_"):]: o for o in bpy.data.objects if o.name.startswith("pivot_")}
REST = {k: o.location.copy() for k, o in P.items()}
SHRINK = 0.006  # m: faces within this of each other are "touching", not through each other


def gvec(x, y, z):  # Godot (x, y, z) -> Blender
    return Vector((x, -z, y))


def pose(fold, plate_run, slide_dz, pitch=0.0, yaw=0.0):
    """fold 0..1 (1 stowed: 45 degrees at each knuckle), the plate's run forward (m), the slide along the rail (m, +
    back), the gun's pitch / yaw (degrees: the posts and turntable)."""
    f = math.radians(45.0 * fold)
    P["knuckle"].rotation_euler = (f, 0, 0)  # (Godot's rotation.x = f: the same sign about Blender's x)
    P["carrier"].rotation_euler = (f, 0, 0)
    P["plate"].location = REST["plate"] + Vector((0, plate_run, 0))  # (Godot -z: Blender +y)
    P["slide"].location = REST["slide"] + gvec(0, 0, slide_dz)
    P["turn"].rotation_euler = (0, 0, math.radians(yaw))
    e = 0.4 * math.sin(math.radians(pitch))
    e = max(-0.17, min(0.17, e))
    lift = abs(e) + 0.15 * abs(math.sin(math.radians(pitch)))  # (MechV3.POST_CLEAR)
    for k, s in (("postf", 1.0), ("postr", -1.0)):
        rz = -0.4 if k == "postf" else 0.4
        dz = rz * math.cos(math.radians(pitch)) - rz
        P[k].location = REST[k] + gvec(0, lift + s * e, dz)  # (along the slotted gland)
        st = "stagef" if k == "postf" else "stager"
        if st in P:
            P[st].location = REST[st] + gvec(0, (lift + s * e) * 0.5, dz)
        hd = "headf" if k == "postf" else "headr"
        (P[hd] if hd in P else P[k]).rotation_euler = (math.radians(pitch), 0, 0)
    # the jaws ride the gun: T(seat + lift) * Ry(yaw) * Rx(pitch) * T(+-0.3), in the slide's frame (MechV3._pose_posts)
    C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Godot -> Blender axes
    seat = Vector((0, SEAT + lift, 0))
    for k, sx in (("jawl", -1.0), ("jawr", 1.0)):
        g = Matrix.Translation(seat) @ Matrix.Rotation(math.radians(yaw), 4, "Y") @ Matrix.Rotation(math.radians(pitch), 4, "X") @ Matrix.Translation(Vector((sx * 0.3, 0, 0)))
        P[k].matrix_parent_inverse = Matrix.Identity(4)
        P[k].matrix_basis = C @ g @ C.inverted()
    bpy.context.view_layer.update()


def part_of(o):
    p = o.parent
    return p.name[len("pivot_"):] if p is not None and p.name.startswith("pivot_") else None


def trees():
    out = {}
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        part = part_of(o)
        if part is None or part == "pins":  # (the sword's fixed pins: hidden on a gun's pylon)
            continue
        bm = bmesh.new()
        bm.from_object(o, dg)
        bm.transform(o.matrix_world)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        # (each object is one or more convex hulls: shrink each vertex toward its hull's centre, whatever way the
        # exported normals face)
        islands = []
        seen = set()
        for v0 in bm.verts:
            if v0.index in seen:
                continue
            stack, isl = [v0], []
            seen.add(v0.index)
            while stack:
                v = stack.pop()
                isl.append(v)
                for e in v.link_edges:
                    w = e.other_vert(v)
                    if w.index not in seen:
                        seen.add(w.index)
                        stack.append(w)
            islands.append(isl)
        for isl in islands:
            c = sum((v.co for v in isl), Vector()) / len(isl)
            for v in isl:
                d = c - v.co
                if d.length > SHRINK:
                    v.co += d.normalized() * SHRINK
        bm.faces.ensure_lookup_table()
        out.setdefault(part, []).append((BVHTree.FromBMesh(bm), [f.calc_center_median().copy() for f in bm.faces]))
        bm.free()
    return out


def clashes():
    t = trees()
    names = sorted(t)
    found = []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            n = 0
            at = Vector()
            for ta, ca in t[a]:
                for tb, cb in t[b]:
                    for fa, fb in ta.overlap(tb):
                        n += 1
                        at += ca[fa]
            if n and DETAIL and (a, b) in DETAIL:
                for ta, ca in t[a]:
                    for tb, cb in t[b]:
                        pts = [ca[fa] for fa, fb in ta.overlap(tb)] + [cb[fb] for fa, fb in ta.overlap(tb)]
                        if pts:
                            lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
                            hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
                            print("DETAIL %s x %s godot x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (a, b, lo.x, hi.x, lo.z, hi.z, -hi.y, -lo.y))
            if n:
                c = at / n
                found.append("%s x %s (%d @ godot %.2f,%.2f,%.2f)" % (a, b, n, c.x, c.z, -c.y))
    return found


DETAIL = [tuple(x.split(":")) for x in os.environ.get("CLASH_DETAIL", "").split(",") if ":" in x]
TUCK, FWD, RUN = 1.1, 1.15, float(os.environ.get("CLASH_RUN", "2.4"))
SEAT = float(os.environ.get("CLASH_SEAT", "0.58"))
STEPS = [
    ("stowed", (1.0, 0.0, TUCK)),
    ("half folded", (0.5, 0.0, TUCK * 0.6)),
    ("deployed, plate back", (0.0, 0.0, 0.0)),
    ("plate half run", (0.0, RUN * 0.5, 0.0)),
    ("plate full run", (0.0, RUN, 0.0)),
    ("carriage half way", (0.0, RUN, -FWD * 0.5)),
    ("carriage forward", (0.0, RUN, -FWD)),
    ("aim 20 up, 35 across", (0.0, RUN, -FWD, 20.0, 35.0)),
    ("aim 20 down, -35 across", (0.0, RUN, -FWD, -20.0, -35.0)),
    ("aim 20 up, 70 across", (0.0, RUN, -FWD, 20.0, 70.0)),
]
total = 0
for name, args in STEPS:
    pose(*args)
    c = clashes()
    total += len(c)
    print("CLASH %-26s %s" % (name, ", ".join(c) if c else "none"))
print("CLASH total pairs: %d" % total)
