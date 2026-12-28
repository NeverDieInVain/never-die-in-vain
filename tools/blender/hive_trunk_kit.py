"""THE HIVE'S TRUNK KIT, trial (the Developer 2026-11-06: "id start from scratch and meshy big pieces to kit, like a long
tunnel section", "try a long trunk section, and a modular way to connect em"). One short Meshy section becomes kit
pieces whose two ends share ONE standard opening (THE PORT), so any piece snaps to any other. Meshy can't make a long
tube (a 3:1 section came back collapsed), so length comes from chaining.

  blender -b --factory-startup --python tools/blender/hive_trunk_kit.py -- src=models-inbox/hive-trunk-short.glb out=DIR

What it does to the raw section:
  1. level it: the bore along +Y, world up kept (Meshy keeps the concept's up)
  2. keep only the lining: delete the faces with nothing further out (the rock outside is never seen)
  3. turn it onto the bore's true axis, cut square ends where the ring is whole
  4. pull a band at each end onto THE PORT, a left-right symmetric profile of radius by angle, so the ends match each
     other, flipped or mirrored too
  5. decimate with the ends pinned
  6. scale to the bore's size
Pieces: straight, bend (the straight curved along an arc), hall and squeeze (its middle scaled): the ports stay true,
so a chain snaps port to port. export=1 writes assets/hive/trunk/hive_trunk_kit.glb + .json for tools/gen_hive_trunk.py.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ARGS = dict(a.split("=", 1) for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []))
SRC = ARGS.get("src", "models-inbox/hive-trunk-short.glb")
OUT = ARGS.get("out", "deliverables/hive_map/tunnels_v2")
BORE = float(ARGS.get("bore", 246.0))  # m: the trunk's width
TRIS = int(ARGS.get("tris", 40000))  # one piece's lining
BAND = 0.22  # the band pulled onto the port, as a share of the kept length
N_ANG = 96
PROF_N = 37
BEND_DEG = 18.0
CHAIN = ["s", "b+", "s", "b-", "s", "b+", "b+", "s"]
HALL_K = 2.6  # a hall: the piece's middle scaled about the floor, and
HALL_LEN = 2.0  # its length x this
SQUEEZE_K = 0.24  # a squeeze
NARROW_K = 0.55  # a narrowing
VEER_DEG = 40.0  # a sharp bend
JOG = 110.0  # m sideways over a piece
DROP = 45.0  # m down over a piece
# (the Developer 2026-11-06: "stitch on more with a few large open cavern sections (like ant hive) that will be some kind of factory type area,
# keep the tunnels descending, then eventually the final goal would be the hive core ... beneath the stab in a huge open room")
DEEP_DROP = 150.0  # m down over a piece: the long ramps
CAVERN_K = 4.4  # a cavern: over a kilometre across
CAVERN_LEN = 4.0  # its length x this
CAVERN_TRIS = 70000
CORE_K = 8.5  # the core's room: about two kilometres across
CORE_LEN = 8.0
CORE_TRIS = 90000
LOD1_TRIS = 6000
JUNC_DEG = 60.0  # THE JUNCTION: the side bore's angle off the main one
JUNC_TRIS = 60000
JUNC_LOD1 = 9000
TEX = 2048


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    o = [x for x in bpy.context.scene.objects if x.type == "MESH"][0]
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return o


def verts(o):
    v = np.zeros(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", v)
    return v.reshape(-1, 3)


def level(o):
    """The bore (the principal axis rays run freely along) onto +Y, up kept; the origin on the rock's centre."""
    v = verts(o)
    c = v.mean(0)
    _, E = np.linalg.eigh(np.cov((v - c).T))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bvh = BVHTree.FromBMesh(bm)
    best, ax = -1, None
    for i in range(3):
        A = Vector(E[:, i])
        U = A.orthogonal().normalized()
        W = A.cross(U)
        free = 0
        for dx in np.linspace(-0.1, 0.1, 5):
            for dz in np.linspace(-0.1, 0.1, 5):
                if bvh.ray_cast(Vector(c) + U * dx + W * dz - A * 3.0, A, 6.0)[0] is None:
                    free += 1
        if free > best:
            best, ax = free, A
    bm.free()
    if ax.y < 0:
        ax = -ax
    R1 = Matrix.Rotation(math.atan2(ax.x, ax.y), 4, "Z")  # the axis into the YZ plane
    a2 = R1 @ ax
    R2 = Matrix.Rotation(-math.atan2(a2.z, a2.y), 4, "X")  # and level
    o.data.transform(R2 @ R1 @ Matrix.Translation(-Vector(c)))
    o.data.update()


def centreline(o):
    """Recentre on the bore's own middle (rays out from a first guess, the hits' midpoint), not the rock's."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bvh = BVHTree.FromBMesh(bm)
    p = Vector((0, 0, 0))
    for _ in range(4):
        hx = [bvh.ray_cast(p, Vector((s, 0, 0)), 10)[3] or 0 for s in (1, -1)]
        hz = [bvh.ray_cast(p, Vector((0, 0, s)), 10)[3] or 0 for s in (1, -1)]
        p += Vector(((hx[0] - hx[1]) * 0.5, 0, (hz[0] - hz[1]) * 0.5))
    bm.free()
    o.data.transform(Matrix.Translation(-p))
    o.data.update()


def keep_lining(o):
    """Delete only the rock's outside: a face with nothing further out along the radius. Every face of the lining has
    the shell behind it, so it stays, overhangs and all (asking what the axis can SEE instead tore holes in the walls:
    every plate's hidden underlap went, the Developer 2026-11-06: "what about the massive gaps in the walls")."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bvh = BVHTree.FromBMesh(bm)
    dead = []
    for f in bm.faces:
        c = f.calc_center_median()
        d = Vector((c.x, 0.0, c.z))
        if d.length < 1e-6:
            continue
        d.normalize()
        if bvh.ray_cast(c + d * 0.002, d, 10.0)[0] is None:
            dead.append(f)
    print("lining: kept", len(bm.faces) - len(dead), "of", len(bm.faces))
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(o.data)
    bm.free()


def leaks(o, stage):
    """How much of the wall a ray from the bore can get straight through: 0 is a sealed tube."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bvh = BVHTree.FromBMesh(bm)
    ys = [v.co.y for v in bm.verts]
    y0, y1 = min(ys), max(ys)
    miss = n = 0
    for y in np.linspace(y0 + (y1 - y0) * 0.02, y1 - (y1 - y0) * 0.02, 60):
        for t in np.linspace(0, 2 * math.pi, 180, endpoint=False):
            n += 1
            if bvh.ray_cast(Vector((0, y, 0)), Vector((math.cos(t), 0, math.sin(t))), 1e6)[0] is None:
                miss += 1
    bm.free()
    print("leaks %s: %d of %d rays (%.2f%%)" % (stage, miss, n, 100.0 * miss / n))


def bore_centre(bvh, y):
    """The bore's middle at a station: the mean of the wall hits round the current axis."""
    pts = []
    for t in np.linspace(0, 2 * math.pi, 72, endpoint=False):
        h = bvh.ray_cast(Vector((0, y, 0)), Vector((math.cos(t), 0, math.sin(t))), 1e6)
        if h[0] is not None:
            pts.append((h[0].x, h[0].z))
    return (np.mean(pts, axis=0), len(pts)) if pts else (None, 0)


def align_bore(o):
    """Turn the tube onto the bore's true axis. The rock's own long axis is off it, and a cut square to that one leaves
    a bite out of each end, on opposite sides (the Developer 2026-11-06: "what about the massive gaps in the walls")."""
    for _ in range(5):
        v = verts(o)
        y0, y1 = float(v[:, 1].min()), float(v[:, 1].max())
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bvh = BVHTree.FromBMesh(bm)
        ys, xs, zs = [], [], []
        for f in np.linspace(0.3, 0.7, 7):
            y = y0 + f * (y1 - y0)
            c, n = bore_centre(bvh, y)
            if n >= 70:
                ys.append(y)
                xs.append(c[0])
                zs.append(c[1])
        bm.free()
        if len(ys) < 3:
            break
        kx, x0 = np.polyfit(ys, xs, 1)
        kz, z0 = np.polyfit(ys, zs, 1)
        ym = float(np.mean(ys))
        px, pz = kx * ym + x0, kz * ym + z0
        ax = Vector((kx, 1.0, kz)).normalized()
        q = ax.rotation_difference(Vector((0, 1, 0))).to_matrix().to_4x4()
        o.data.transform(q @ Matrix.Translation(Vector((-px, -ym, -pz))))
        o.data.update()
        print("align: off the axis by %.2f deg" % math.degrees(math.acos(min(1.0, ax.y))))


def cut_ends(o):
    """Cut where the ring is whole: the longest run of stations with the wall all the way round."""
    v = verts(o)
    y0, y1 = float(v[:, 1].min()), float(v[:, 1].max())
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bvh = BVHTree.FromBMesh(bm)
    st = np.linspace(y0, y1, 240)
    whole = [bore_centre(bvh, float(y))[1] >= 72 for y in st]
    best, cur, start, bs = 0, 0, 0, 0
    for i, w in enumerate(whole):
        if w:
            if cur == 0:
                start = i
            cur += 1
            if cur > best:
                best, bs = cur, start
        else:
            cur = 0
    a, b = float(st[bs]), float(st[bs + best - 1])
    inset = (b - a) * 0.01
    a, b = a + inset, b - inset
    print("whole ring from %.3f to %.3f, of %.3f to %.3f (%d%% of the length)" % (a, b, y0, y1, 100 * (b - a) / (y1 - y0)))
    mid, half = (a + b) * 0.5, (b - a) * 0.5
    for yy, side in ((a, "clear_inner"), (b, "clear_outer")):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector((0, yy, 0)), plane_no=Vector((0, 1, 0)), **{side: True})
    bm.to_mesh(o.data)
    bm.free()
    o.data.transform(Matrix.Translation(Vector((0, -mid, 0))))
    o.data.update()
    return half * 2.0


def profile(v, y, width):
    """Radius by angle round the axis at a station (the median of the band's verts per sector)."""
    b = v[np.abs(v[:, 1] - y) < width]
    ang = (np.arctan2(b[:, 2], b[:, 0]) % (2 * math.pi)) / (2 * math.pi) * N_ANG
    r = np.hypot(b[:, 0], b[:, 2])
    out = np.full(N_ANG, np.nan)
    for i in range(N_ANG):
        s = r[np.floor(ang).astype(int) == i]
        if len(s):
            out[i] = np.median(s)
    idx = np.arange(N_ANG)
    ok = ~np.isnan(out)
    return np.interp(idx, idx[ok], out[ok], period=N_ANG)


def smooth(p, n):
    k = np.ones(n) / n
    return np.convolve(np.r_[p[-n:], p, p[:n]], k, "same")[n:-n]


def make_port(o, length):
    """THE PORT: both ends' mean profile, made left-right symmetric and smoothed."""
    v = verts(o)
    w = length * 0.04
    p = 0.5 * (profile(v, -length * 0.5 + w, w) + profile(v, length * 0.5 - w, w))
    mir = np.array([p[int(round(N_ANG * 0.5 - i)) % N_ANG] for i in range(N_ANG)])  # x -> -x: angle -> pi - angle
    return smooth(0.5 * (p + mir), 7)


def to_port(o, port, length):
    v = verts(o)
    t = np.abs(v[:, 1]) / (length * 0.5)  # 0 middle .. 1 the ends
    k = np.clip((t - (1.0 - 2.0 * BAND)) / (2.0 * BAND), 0.0, 1.0)
    k = k * k * (3 - 2 * k)
    ang = np.arctan2(v[:, 2], v[:, 0]) % (2 * math.pi)
    r = np.hypot(v[:, 0], v[:, 2])
    tgt = np.interp(ang / (2 * math.pi) * N_ANG, np.arange(N_ANG + 1), np.r_[port, port[0]])
    nr = r + (tgt - r) * k
    s = nr / np.maximum(r, 1e-6)
    v[:, 0] *= s
    v[:, 2] *= s
    o.data.vertices.foreach_set("co", v.ravel())
    o.data.update()


def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def decimate(o, tris, length):
    vg = o.vertex_groups.new(name="free")
    vg.add([i for i, x in enumerate(o.data.vertices) if abs(x.co.y) < length * 0.496], 1.0, "REPLACE")
    m = o.modifiers.new("d", "DECIMATE")
    m.ratio = min(1.0, tris / max(1, tri_count(o)))
    m.vertex_group = "free"
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="d")
    print("tris", tri_count(o))


def piece(src, name):
    o = src.copy()
    o.data = src.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    return o


def bend(o, length, deg):
    """Curve along an arc: the entry at the origin heading +Y, the exit turned by deg towards +X. Ports stay true."""
    a = math.radians(deg)
    R = length / a
    for x in o.data.vertices:
        th = x.co.y / R  # (y runs 0..length from the entry)
        rr = R - x.co.x
        x.co.x = R - rr * math.cos(th)
        x.co.y = rr * math.sin(th)
    o.data.update()


def measure(o, length):
    """The piece as the game's collision needs it: the floor's height, the walls' radius (from the bore's axis)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bvh = BVHTree.FromBMesh(bm)
    floors, walls = [], []
    for y in np.linspace(length * 0.06, length * 0.94, 24):
        for x in np.linspace(-45.0, 45.0, 13):
            h = bvh.ray_cast(Vector((x, y, 0)), Vector((0, 0, -1)), 1e6)
            if h[0] is not None:
                floors.append(h[0].z)
        for t in np.linspace(-0.1, math.pi + 0.1, 40):
            h = bvh.ray_cast(Vector((0, y, 0)), Vector((math.cos(t), 0, math.sin(t))), 1e6)
            if h[0] is not None:
                walls.append(h[3])
    bm.free()
    # the wall's reach by the angle from straight up (0) to straight down (pi), both sides: the collision follows it
    prof = []
    for a in np.linspace(0.0, math.pi, PROF_N):
        rs = []
        for y in np.linspace(length * 0.03, length * 0.97, 40):
            for sg in (1, -1):
                h = bvh.ray_cast(Vector((0, y, 0)), Vector((sg * math.sin(a), 0, math.cos(a))), 1e6)
                if h[0] is not None:
                    rs.append(h[3])
        prof.append(round(float(np.percentile(rs, 12)), 1))
    fl, wl = np.array(floors), np.array(walls)
    return {"floor": float(np.median(fl)), "floor_lo": float(np.percentile(fl, 5)), "floor_hi": float(np.percentile(fl, 95)),
            "wall": float(np.percentile(wl, 10)), "wall_med": float(np.median(wl)), "prof": prof}


def flatten(o, floor):
    """The floor pressed to within a couple of metres of the flat one the feet stand on (it ran 15 m high to low)."""
    for v in o.data.vertices:
        d = v.co.z - floor
        if d < 22.0:
            b = max(0.0, min(1.0, (22.0 - d) / 10.0))
            v.co.z = floor + d * (1.0 - 0.85 * b * b * (3 - 2 * b))
    o.data.update()


def swell(o, length, floor, k, lk):
    """A hall (k > 1) or a squeeze (k < 1) from the same piece: the middle's walls and crown scaled about the floor's
    centre, the ends untouched, so the ports stay true. lk: its length x this."""
    for x in o.data.vertices:
        t = max(0.0, min(1.0, x.co.y / length))
        b = min(1.0, max(0.0, min(t, 1.0 - t) / 0.3))
        b = b * b * (3 - 2 * b)
        sc = 1.0 + (k - 1.0) * b
        x.co.x *= sc
        x.co.z = floor + (x.co.z - floor) * sc
        x.co.y *= lk
    o.data.update()


def lod1(o, name, tris):
    q = piece(o, name)
    q.matrix_world = Matrix.Identity(4)
    m = q.modifiers.new("d", "DECIMATE")
    m.ratio = min(1.0, tris / max(1, tri_count(q)))
    bpy.context.view_layer.objects.active = q
    bpy.ops.object.modifier_apply(modifier="d")
    return q


def junction(o, length, prof):
    """THE JUNCTION (the Developer 2026-11-06): a tee made of the kit's own lining. The main bore is two straights end to end, so the opening
    has room: a bore as wide as a piece is long would otherwise bite into the ports. A third straight leaves from the main bore's axis at
    JUNC_DEG to the right, its far end a true port. Each loses the faces that stand in the other's open bore; both are left reaching right up
    to the other's clear radius, so the plates cross at the rim instead of leaving a crack. The main bore's floor is kept across the mouth
    (the side bore's own floor takes over beyond it). Mirrored in the layout for a left turn."""
    a = math.radians(JUNC_DEG)
    pivot = Vector((0.0, length, 0.0))
    dr = Vector((math.sin(a), math.cos(a), 0.0))
    pp = Vector((-math.cos(a), math.sin(a), 0.0))
    floor = float(prof["floor"])
    pa = np.array(prof["prof"])

    def reach(dx, dz):
        return float(np.interp(math.atan2(abs(dx), dz) / math.pi * (len(pa) - 1), np.arange(len(pa)), pa))

    def in_main(c):
        return -2.0 < c.y < length * 2.0 + 2.0 and math.hypot(c.x, c.z) < reach(c.x, c.z)

    def in_side(c):
        r = c - pivot
        u, w = r.dot(dr), r.dot(pp)
        return -2.0 < u < length + 2.0 and math.hypot(w, c.z) < reach(w, c.z)

    def cut(ob, test, keep_floor):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        dead = [f for f in bm.faces if test(f.calc_center_median()) and not (keep_floor and f.calc_center_median().z < floor + 3.0)]
        print("junction: %s loses %d of %d" % (ob.name, len(dead), len(bm.faces)))
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.update()

    m0 = piece(o, "trunk_t_a")
    m1 = piece(o, "trunk_t_b")
    m1.data.transform(Matrix.Translation(Vector((0.0, length, 0.0))))
    side = piece(o, "trunk_t_c")
    side.data.transform(Matrix.Translation(pivot) @ Matrix.Rotation(-a, 4, "Z"))
    for ob in (m0, m1, side):
        ob.matrix_world = Matrix.Identity(4)
        ob.data.update()
    cut(m0, in_side, True)
    cut(m1, in_side, True)
    cut(side, in_main, False)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in (m0, m1, side):
        ob.select_set(True)
    bpy.context.view_layer.objects.active = m0
    bpy.ops.object.join()
    j = bpy.context.view_layer.objects.active
    j.name = "trunk_t"
    # the ports stay as they are; the rest comes down
    bm = bmesh.new()
    bm.from_mesh(j.data)
    pins = set()
    for v in bm.verts:
        u = (v.co - pivot).dot(dr)
        if v.co.y < 3.0 or (v.co.y > length * 2.0 - 3.0 and abs(v.co.x) < length) or u > length - 3.0:
            pins.add(v.index)
    n = len(bm.verts)
    bm.free()
    for g in list(j.vertex_groups):
        j.vertex_groups.remove(g)
    vg = j.vertex_groups.new(name="free")
    vg.add([i for i in range(n) if i not in pins], 1.0, "REPLACE")
    m = j.modifiers.new("d", "DECIMATE")
    m.ratio = min(1.0, JUNC_TRIS / max(1, tri_count(j)))
    m.vertex_group = "free"
    bpy.context.view_layer.objects.active = j
    bpy.ops.object.modifier_apply(modifier="d")
    print("junction tris", tri_count(j))
    # sealed? rays out from both axes, anything getting through
    bm = bmesh.new()
    bm.from_mesh(j.data)
    bvh = BVHTree.FromBMesh(bm)
    miss = tot = ported = 0

    def out_a_port(b, d):
        """A ray with no wall to hit: did it leave down an open end of the piece? (Those are meant to be open.)"""
        for org2, ax, ln2 in ((Vector((0, 0, 0)), Vector((0, 1, 0)), length * 2.0), (pivot, dr, length)):
            for plane, sgn in ((0.0, -1.0), (ln2, 1.0)):
                if plane == 0.0 and org2 is pivot:
                    continue
                den = d.dot(ax)
                if abs(den) < 1e-6:
                    continue
                t = (plane - (b - org2).dot(ax)) / den
                if t > 0.0 and ((b + d * t - org2) - ax * plane).length < 135.0:
                    return True
        return False

    for org, ds, ang in ((Vector((0, 1, 0)), None, 0.0), (dr, pivot, 1.0)):
        for st in np.linspace(6.0, (length * 2.0 if ang == 0.0 else length) - 6.0, 70):
            if ang and st < length * 0.45:
                continue
            base = (ds + org * st) if ds is not None else org * st
            sidev = Vector((1, 0, 0)) if ang == 0.0 else pp
            for t in np.linspace(0, 2 * math.pi, 120, endpoint=False):
                tot += 1
                dv = sidev * math.cos(t) + Vector((0, 0, 1)) * math.sin(t)
                # (out through the mouth is meant to be open: those run on down the other bore and hit it, or get out at its far end)
                if bvh.ray_cast(base, dv, 1e5)[0] is None:
                    if out_a_port(base, dv):
                        ported += 1
                    else:
                        miss += 1
    bm.free()
    print("junction leaks: %d of %d rays through a wall (%d more ran out of an open port)" % (miss, tot, ported))
    return j, {"deg": JUNC_DEG, "len": length * 2.0, "pivot": length, "side_len": length}


def export_kit(o, b0, length, port):
    """assets/hive/trunk/hive_trunk_kit.glb: trunk_<kind>_lod0 / _lod1; its manifest for tools/gen_hive_trunk.py."""
    dest = ARGS.get("kit", "assets/hive/trunk")
    os.makedirs(dest, exist_ok=True)
    me = measure(o, length)
    print("measure", {k: (round(v, 1) if k != "prof" else v) for k, v in me.items()})
    flatten(o, me["floor"])
    flatten(b0, me["floor"])
    # (the wall's reach measured again on the pressed floor: taken before it, the floor's old high spots counted as wall, and a machine on
    # foot met an invisible one 28 m from the middle of a floor over 100 m wide. The test that found it: NAV TEST floor)
    bm_pr = measure(o, length)["prof"]
    print("prof before", me["prof"], "after", bm_pr)
    me["prof"] = bm_pr
    hall = piece(o, "trunk_h")
    swell(hall, length, me["floor"], HALL_K, HALL_LEN)
    sq = piece(o, "trunk_q")
    swell(sq, length, me["floor"], SQUEEZE_K, 1.0)
    # (the Developer 2026-11-06: "to prevent just an easy NOE run sections taper, veer oddly both left and right and also
    # down slightly": a sharp bend, a jog sideways, a stepped drop, a narrowing; all with true ports. Mirrored for the left)
    veer = piece(o, "trunk_v")
    bend(veer, length, VEER_DEG)
    jog = piece(o, "trunk_j")
    drop = piece(o, "trunk_d")
    for v in jog.data.vertices:
        t = max(0.0, min(1.0, v.co.y / length))
        v.co.x += JOG * t * t * (3 - 2 * t)
    for v in drop.data.vertices:
        t = max(0.0, min(1.0, v.co.y / length))
        v.co.z -= DROP * t * t * (3 - 2 * t)
    nar = piece(o, "trunk_n")
    swell(nar, length, me["floor"], NARROW_K, 1.0)
    ramp = piece(o, "trunk_r")
    for v in ramp.data.vertices:
        t = max(0.0, min(1.0, v.co.y / length))
        v.co.z -= DEEP_DROP * t * t * (3 - 2 * t)
    cav = piece(o, "trunk_c")
    swell(cav, length, me["floor"], CAVERN_K, CAVERN_LEN)
    core = piece(o, "trunk_k")
    swell(core, length, me["floor"], CORE_K, CORE_LEN)
    pieces = {"s": (o, length, 1.0), "b": (b0, length, 1.0), "h": (hall, length * HALL_LEN, HALL_K), "q": (sq, length, SQUEEZE_K),
              "v": (veer, length, 1.0), "j": (jog, length, 1.0), "d": (drop, length, 1.0), "n": (nar, length, NARROW_K),
              "r": (ramp, length, 1.0), "c": (cav, length * CAVERN_LEN, CAVERN_K), "k": (core, length * CORE_LEN, CORE_K)}
    junc, junc_info = junction(o, length, me)
    pieces["t"] = (junc, length * 2.0, 1.0)
    objs = []
    for kind, (ob, _ln, _k) in pieces.items():
        ob.name = "trunk_%s_lod0" % kind
        ob.data.name = ob.name
        ob.matrix_world = Matrix.Identity(4)
        ob.hide_render = False
        objs.append(ob)
        l1 = lod1(ob, "trunk_%s_lod1" % kind, JUNC_LOD1 if kind == "t" else LOD1_TRIS)
        l1.data.name = l1.name
        objs.append(l1)
    for ob in objs:
        for pl in ob.data.polygons:
            pl.use_smooth = True
    for img in bpy.data.images:
        if img.size[0] > TEX:
            img.scale(TEX, TEX)
            img.pack()
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(dest, "hive_trunk_kit.glb")), use_selection=True, export_format="GLB",
                              export_apply=False, export_image_format="JPEG", export_jpeg_quality=88)
    json.dump({"_doc": "tools/blender/hive_trunk_kit.py: the trunk kit. Metres. Blender frame: a piece's entry port at the origin, on the bore's axis, heading +Y; floor and wall from that axis.",
               "bore": BORE, "length": length, "bend_deg": BEND_DEG, "bend_r": length / math.radians(BEND_DEG), "hall_k": HALL_K, "hall_len": HALL_LEN, "squeeze_k": SQUEEZE_K,
               "junction": junc_info, "veer_deg": VEER_DEG, "jog": JOG, "drop": DROP, "narrow_k": NARROW_K, "deep_drop": DEEP_DROP, "cavern_k": CAVERN_K, "cavern_len": CAVERN_LEN, "core_k": CORE_K, "core_len": CORE_LEN,
               "floor": me["floor"], "floor_lo": me["floor_lo"], "floor_hi": me["floor_hi"], "wall": me["wall"], "wall_med": me["wall_med"], "prof": me["prof"],
               "tris": {ob.name: tri_count(ob) for ob in objs}}, open(os.path.join(dest, "hive_trunk_kit.json"), "w"), indent=1)
    print("kit tris", {ob.name: tri_count(ob) for ob in objs})


def main():
    o = load()
    level(o)
    centreline(o)
    align_bore(o)
    leaks(o, "raw")
    keep_lining(o)
    leaks(o, "trimmed")
    length = cut_ends(o)
    centreline(o)
    leaks(o, "cut")
    port = make_port(o, length)
    to_port(o, port, length)
    leaks(o, "ported")
    decimate(o, TRIS, length)
    leaks(o, "decimated")
    k = BORE / (2.0 * float(port.max()))
    o.data.transform(Matrix.Scale(k, 4))
    length *= k
    port = port * k
    print("length m", round(length, 1), "port radius m", round(float(port.min()), 1), round(float(port.max()), 1))
    os.makedirs(OUT, exist_ok=True)
    json.dump({"bore": BORE, "length": length, "port": [round(float(x), 2) for x in port], "bend_deg": BEND_DEG},
              open(os.path.join(OUT, "trunk_port.json"), "w"))
    # the straight piece: origin at the entry port's axis, heading +Y
    o.data.transform(Matrix.Translation(Vector((0, length * 0.5, 0))))
    o.data.update()
    o.name = "trunk_s"
    b0 = piece(o, "trunk_b")
    bend(b0, length, BEND_DEG)
    if ARGS.get("export", "") == "1":
        export_kit(o, b0, length, port)
        return
    # the chain: each piece's entry snapped to the last one's exit
    M = Matrix.Identity(4)
    a = math.radians(BEND_DEG)
    R = length / a
    parts = []
    for i, kind in enumerate(CHAIN):
        p = piece(o if kind == "s" else b0, "c%02d" % i)
        if kind == "s":
            p.matrix_world = M
            M = M @ Matrix.Translation(Vector((0, length, 0)))
        else:
            sgn = 1.0 if kind == "b+" else -1.0
            p.matrix_world = M @ Matrix.Scale(sgn, 4, Vector((1, 0, 0)))
            M = M @ Matrix.Translation(Vector((sgn * (R - R * math.cos(a)), R * math.sin(a), 0))) @ Matrix.Rotation(-sgn * a, 4, "Z")
        parts.append(p)
    o.hide_render = True
    b0.hide_render = True
    render(parts, length, port)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(OUT, "trunk_trial.blend")))


def render(parts, length, port):
    sc = bpy.context.scene
    ids = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in ids else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1400, 800
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.004, 0.005, 0.006, 1)
    sc.world = w
    for m in bpy.data.materials:
        m.use_backface_culling = False
    bm = bmesh.new()
    bm.from_mesh(parts[0].data)
    bvh = BVHTree.FromBMesh(bm)
    h = bvh.ray_cast(Vector((0, length * 0.5, 0)), Vector((0, 0, -1)), 10000)
    floor_z = h[0].z if h[0] else -float(port.max()) * 0.6
    bm.free()
    print("floor z", round(floor_z, 1), "port max", round(float(port.max()), 1))
    cam = bpy.data.cameras.new("c")
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    cam.clip_start = 1.0
    cam.clip_end = 20000

    def lamp(loc, tgt, e, spot):
        d = bpy.data.lights.new("l", "SPOT")
        d.energy = e
        d.spot_size = math.radians(spot)
        d.shadow_soft_size = 1
        d.color = (0.85, 0.92, 1.0)
        l = bpy.data.objects.new("l", d)
        sc.collection.objects.link(l)
        l.location = loc
        l.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    def shot(pos, tgt, fn, lens):
        cam.lens = lens
        co.location = pos
        co.rotation_euler = (Vector(tgt) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.abspath(os.path.join(OUT, fn))
        bpy.ops.render.render(write_still=True)

    y = length * 0.5
    # a TSF: 17 m, a plain stand-in figure
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, y + 120, floor_z + 8.5))
    q = bpy.context.object
    q.scale = (6, 4, 17)
    mt = bpy.data.materials.new("tsf")
    mt.diffuse_color = (0.8, 0.8, 0.75, 1)
    q.data.materials.append(mt)
    lamp((-40, y - 95, floor_z + 30), (0, y + 800, floor_z + 40), 1.6e7, 48)  # (the machine's own lamp)
    lamp((70, y + 200, floor_z + 16), (0, y + 900, floor_z + 70), 1.2e7, 60)  # (a wingman's, further on)
    shot((-60, y - 90, floor_z + 22), (0, y + 400, floor_z + 28), "trunk_inside_lamp.png", 22)
    # flat, no lamps: every joint shows
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.display.shading.show_backface_culling = False
    shot((-40, y - 90, floor_z + 22), (0, y + 400, floor_z + 28), "trunk_inside_flat.png", 22)
    shot((length * 0.4, length * 3.6, length * 11), (length * 0.4, length * 3.6, 0), "trunk_chain_top.png", 30)


main()
