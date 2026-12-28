"""REFUGEE (NEW)'s fleeing civilian cars, v2: Meshy models (the Developer 2026-11-02: "you can meshy the cars, get GPT
to do a low triangle concept art for some jap cars"). Replaces tools/blender/civ_cars.py's hand-built boxes (that
build's file kept as assets/allies/src/civ_cars_boxes.glb).

Concepts: docs/art/civ_cars/{sedan,kei,van}.png (GPT image, prompts beside them). Meshy image-to-3D (~10k tris,
tools/gpt-room/meshy.mjs) -> models-inbox/civcar-<car>-<take>.glb (raw, git-ignored). This script, per car:
  1. imports the raw model into Godot's frame (x right, y up, -z the FRONT; Blender: +y the front), scaled to the real
     car (length, height, body width without the mirrors), the origin on the ground under its middle; exactly
     symmetric (the left half mirrored);
  2. reads Meshy's texture per triangle and clusters the colours (k-means, area weighted; near-identical tones merged)
     into a handful of flat tones: paint, glass, trim / bumpers, greys, lamps; the paint inside a wheel is HUB;
  3. voxel-remeshes the shell (Meshy's has non-manifold seams the decimator won't collapse across), presses Meshy's
     wheels flat into the body side and brings it to PRE triangles;
  4. NEAR: gives the shell RELIEF (glass set in, dark trim out, lamps in: real steps the quadric decimator keeps edges
     along, so the windows stay windows), collapse-decimates it (x-symmetric) to `near` less the wheels, tones each
     face by the high faces under it, then adds authored 8-sided wheels (tread, tyre ring, hubcap);
     FAR: a loft of the car's own cross-sections (sill, belt, window line, roof edge) at `stations` places chosen where
     the roof line bends most, each quad toned whole, hexagon wheel faces;
  5. vertex colours only (shaders/ally_vehicle.gdshader: albedo = vertex colour; every UV on the army atlas's CLEAR
     cell), linear, flat faces with the mild top-lit shade civ_cars.py used; the paint variants recolour the paint
     tones (their shading against the main paint kept as a ratio), one mesh per kind.
Tuning knobs (env, for trials): CIV_NEAR_TRIS, CIV_RELIEF, CIV_VOXEL, CIV_PRE, CIV_MERGE, CIV_SMOOTH, CIV_ISLAND.

  blender -b --factory-startup --python tools/blender/civ_cars_meshy.py [-- preview <dir>]

Out: assets/allies/civ_cars.glb: "<kind>_hull" and "<kind>_hull_far" per kind (civ_sedan_w, civ_sedan_n, civ_sedan_r,
civ_kei_w, civ_kei_y, civ_van_w, civ_van_b); assets/allies/src/civ_cars_meshy.blend (civ_cars.blend stays the
boxes' source). `preview <dir>`: Workbench renders of each car's white near / far mesh and the toned high mesh too.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import army_atlas_layout as A  # noqa: E402
import lowpoly_lib as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
INBOX = os.path.join(ROOT, "models-inbox")
OUT = os.path.join(ROOT, "assets", "allies")
GLB = os.path.join(OUT, "civ_cars.glb")
BLEND = os.path.join(OUT, "src", "civ_cars_meshy.blend")

# car: raw file, real size (length, width without mirrors, height) in m, which raw axis end is the front (+1: +x,
# -1: -x), wheel radius and tyre width (m), the near LOD's triangles (wheels included), the far loft's stations.
CARS = {
    "sedan": {"src": "civcar-sedan-a.glb", "size": (4.5, 1.7, 1.4), "front": -1, "wheel": 0.29, "tyre_w": 0.18, "near": 750, "stations": 8},
    "kei": {"src": "civcar-kei-a.glb", "size": (3.3, 1.4, 1.55), "front": -1, "wheel": 0.26, "tyre_w": 0.16, "near": 720, "stations": 6},
    "van": {"src": "civcar-van-a.glb", "size": (3.4, 1.45, 1.85), "front": -1, "wheel": 0.26, "tyre_w": 0.16, "near": 720, "stations": 6},
}
# kind: car, paint (sRGB design colour)
KINDS = {
    "civ_sedan_w": ("sedan", (0.86, 0.86, 0.83)),
    "civ_sedan_n": ("sedan", (0.14, 0.2, 0.36)),
    "civ_sedan_r": ("sedan", (0.42, 0.11, 0.12)),
    "civ_kei_w": ("kei", (0.86, 0.86, 0.83)),
    "civ_kei_y": ("kei", (0.86, 0.72, 0.22)),
    "civ_van_w": ("van", (0.86, 0.86, 0.83)),
    "civ_van_b": ("van", (0.42, 0.58, 0.72)),
}
K = 9            # colour clusters per car
HUB_C = (0.7, 0.7, 0.69)    # the authored wheels' hubcaps and tyres (sRGB)
TYRE_C = (0.1, 0.1, 0.1)
VOXEL = float(os.environ.get("CIV_VOXEL", "0.02"))  # the remesh's voxel (m)
PRE = int(os.environ.get("CIV_PRE", "24000"))     # the remeshed shell brought down to this before toning
RELIEF = [float(x) for x in os.environ.get("CIV_RELIEF", "0.045,0.02,0.015").split(",")]  # glass in, trim out, lamps in (m)
MERGE = float(os.environ.get("CIV_MERGE", "0.1"))  # tones closer than this (sRGB) merged
SMOOTH = int(os.environ.get("CIV_SMOOTH", "2"))   # majority passes over the remeshed shell's tones
ISLAND = float(os.environ.get("CIV_ISLAND", "0.006"))  # smaller patches of a tone merged away (m2)
CLEAR_UV = A.centre(A.CLEAR)


# --- 1. import + frame --------------------------------------------------------------------------------------------

def import_raw(car, cfg):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(INBOX, cfg["src"]))
    obs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    img = None
    for o in obs:
        for m in o.data.materials:
            if m and m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "TEX_IMAGE" and n.image:
                        img = n.image
    bm = bmesh.new()
    for o in obs:
        t = bmesh.new()
        t.from_mesh(o.data)
        t.transform(o.matrix_world)
        me = bpy.data.meshes.new("tmp")
        t.to_mesh(me)
        t.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    for o in [o for o in bpy.data.objects if o not in before]:
        bpy.data.objects.remove(o, do_unlink=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # raw: long axis x, up z. Blender target: +y the front, x right (seen from behind, Godot's +x), z up.
    co = np.array([v.co[:] for v in bm.verts])
    mn, mx = co.min(0), co.max(0)
    Lr, Hr = mx[0] - mn[0], mx[2] - mn[2]
    low = co[co[:, 2] < mn[2] + 0.55 * Hr]
    half_w = np.abs(low[:, 1] - (mn[1] + mx[1]) / 2).max()
    Lm, Wm, Hm = cfg["size"]
    sx, sy, sz = Lm / Lr, Wm / (2 * half_w), Hm / Hr
    cx, cy = (mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2
    f = cfg["front"]
    for v in bm.verts:
        x, y, z = v.co
        X = (x - cx) * sx * f      # along: + the front
        Y = (y - cy) * sy
        Z = (z - mn[2]) * sz
        # the front on +y; right-handed turn of (along, across) -> (y, -x) keeps the mesh unmirrored
        v.co = Vector((-f * Y, X, Z))  # (a turn about z, not a mirror)
    # truly symmetric: the left half (Godot -x) kept and mirrored (Meshy's halves differ a little; the decimator's
    # symmetry needs exact pairs)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_outer=True)
    for v in bm.verts:
        if abs(v.co.x) < 1e-5:
            v.co.x = 0.0
    bmesh.ops.mirror(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], axis="X", merge_dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.normal_update()
    bm.verts.index_update()
    bm.faces.index_update()
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    return bm, img


# --- 2. colours ---------------------------------------------------------------------------------------------------

def tex_array(img):
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(h, w, 4)[:, :, :3], w, h


BARY = np.array([[1 / 3, 1 / 3, 1 / 3], [0.6, 0.2, 0.2], [0.2, 0.6, 0.2], [0.2, 0.2, 0.6],
                 [0.45, 0.45, 0.1], [0.1, 0.45, 0.45], [0.45, 0.1, 0.45]])


def face_colours(bm, img):
    tex, w, h = tex_array(img)
    uvl = bm.loops.layers.uv.active
    out = np.zeros((len(bm.faces), 3))
    area = np.zeros(len(bm.faces))
    for i, f in enumerate(bm.faces):
        uv = np.array([lp[uvl].uv[:] for lp in f.loops])
        pts = BARY @ uv
        xs = np.clip((pts[:, 0] % 1.0) * w, 0, w - 1).astype(int)
        ys = np.clip((pts[:, 1] % 1.0) * h, 0, h - 1).astype(int)
        out[i] = np.median(tex[ys, xs], axis=0)
        area[i] = f.calc_area()
    return out, area


def kmeans(X, wts, k, iters=40, seed=3):
    rng = np.random.default_rng(seed)
    p = wts / wts.sum()
    C = X[rng.choice(len(X), 1, p=p)]
    for _ in range(k - 1):  # k-means++
        d = ((X[:, None, :] - C[None]) ** 2).sum(-1).min(1)
        q = d * wts
        C = np.vstack([C, X[rng.choice(len(X), 1, p=q / q.sum())]])
    for _ in range(iters):
        lab = ((X[:, None, :] - C[None]) ** 2).sum(-1).argmin(1)
        for j in range(k):
            m = lab == j
            if m.any():
                C[j] = (X[m] * wts[m, None]).sum(0) / wts[m].sum()
    return C, lab


def merge_tones(C, lab, area, d):
    """Tones closer than d (sRGB distance) made one (the area-weighted mean), so near-identical darks (glass, trim,
    shadowed bumper) don't each draw a border. The label numbers stay 0..K-1 (unused ones simply empty)."""
    C = C.copy()
    lab = lab.copy()
    while True:
        tot = np.array([area[lab == j].sum() for j in range(len(C))])
        best = None
        for i in range(len(C)):
            for j in range(i + 1, len(C)):
                if tot[i] > 0 and tot[j] > 0:
                    e = np.linalg.norm(C[i] - C[j])
                    if e < d and (best is None or e < best[0]):
                        best = (e, i, j)
        if best is None:
            return C, lab
        _, i, j = best
        C[i] = (C[i] * tot[i] + C[j] * tot[j]) / (tot[i] + tot[j])
        lab[lab == j] = i


def wheel_zones(bm, r):
    """The two axles: the tyres' ground contact (the lowest few cm: only tyres reach the ground), front and back half;
    (y, z, r) each, r the car's wheel radius."""
    ys = np.array([v.co.y for v in bm.verts if v.co.z < 0.04])
    axles = []
    for sel in (ys > 0, ys <= 0):
        y = ys[sel]
        if len(y):
            axles.append(((y.min() + y.max()) / 2, r, r))
    return axles


def in_wheel(c, axles, Wm):
    if abs(c.x) < Wm * 0.25:
        return False
    for ay, az, r in axles:
        if (c.y - ay) ** 2 + (c.z - az) ** 2 < (r * 1.02) ** 2:
            return True
    return False


# --- 3. decimate + transfer ---------------------------------------------------------------------------------------

def remeshed(hi_bm, voxel, axles, x_in, r):
    """A clean closed manifold copy of the high shell (Meshy's has non-manifold seams the decimator won't collapse
    across): voxel remesh. Its colours come from the high mesh by nearest point, so the UVs aren't needed."""
    me = bpy.data.meshes.new("remesh_src")
    hi_bm.to_mesh(me)
    ob = bpy.data.objects.new("remesh_src", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("rm", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    m.use_smooth_shade = False
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me)
    # exactly symmetric again (the voxel grid needn't be centred on x = 0)
    bm = bmesh.new()
    bm.from_mesh(me2)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6, plane_co=(0, 0, 0),
                           plane_no=(1, 0, 0), clear_outer=True)
    for v in bm.verts:
        if abs(v.co.x) < 1e-5:
            v.co.x = 0.0
    bmesh.ops.mirror(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], axis="X", merge_dist=1e-5)
    # Meshy's wheels pressed flat into the body side (x_in): the authored wheels (add_wheels) cover them, and the
    # decimator spends nothing on them
    for v in bm.verts:
        if abs(v.co.x) > x_in and any((v.co.y - ay) ** 2 + (v.co.z - az) ** 2 < (r * 1.04) ** 2 for ay, az, _ in axles):
            v.co.x = math.copysign(x_in, v.co.x)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me2)
    bm.free()
    # brought down to PRE triangles (symmetric collapse) so the colour borders aren't voxel staircases
    ob = bpy.data.objects.new("remesh_pre", me2)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = min(1.0, PRE / len(me2.polygons))
    m.use_symmetry = True
    m.symmetry_axis = "X"
    m.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    me3 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me2)
    return me3


def base_labels(bm, hi_bvh, hi_lab, axles, x_in, island):
    """Each remeshed face's tone (the high face nearest its middle); the pressed-flat wheel discs TYRE (hidden by the
    authored tyres); islands of a tone smaller than `island` m2 (speckle, door handles) given to the neighbour they
    share most edge with."""
    bm.faces.ensure_lookup_table()
    lab = []
    for f in bm.faces:
        c = f.calc_center_median()
        if abs(c.x) >= x_in - 1e-4 and any((c.y - ay) ** 2 + (c.z - az) ** 2 < (r * 1.04) ** 2 for ay, az, r in axles):
            lab.append(TYRE)
            continue
        idx = hi_bvh.find_nearest(c)[2]
        lab.append(hi_lab[idx] if idx is not None else 0)
    for _ in range(SMOOTH):  # majority filter: a face takes the tone most of its edge neighbours have
        new = list(lab)
        for f in bm.faces:
            if lab[f.index] == TYRE:
                continue
            nb = [lab[g.index] for e in f.edges for g in e.link_faces if g is not f]
            best = max(set(nb), key=nb.count) if nb else lab[f.index]
            if nb.count(best) >= 2 and best != TYRE:
                new[f.index] = best
        lab = new
    for _ in range(4):
        seen = [False] * len(bm.faces)
        changed = 0
        for f in bm.faces:
            if seen[f.index]:
                continue
            comp, st, area, nb = [], [f], 0.0, {}
            seen[f.index] = True
            while st:
                g = st.pop()
                comp.append(g)
                area += g.calc_area()
                for e in g.edges:
                    for h in e.link_faces:
                        if h is g:
                            continue
                        if lab[h.index] == lab[f.index]:
                            if not seen[h.index]:
                                seen[h.index] = True
                                st.append(h)
                        else:
                            nb[lab[h.index]] = nb.get(lab[h.index], 0) + 1
            if area < island and nb:
                to = max(nb, key=nb.get)
                for g in comp:
                    lab[g.index] = to
                changed += 1
        if not changed:
            break
    return lab


def near_body(base, hi_bvh, hi_lab, axles, x_in, tris, tones, height):
    """The near LOD's body (the wheels added after): the shell collapse-decimated (x-symmetric), then each face toned by the high faces under
    it (transfer) and speckle tidied. So the decimator keeps edges along the colour borders that matter, the shell
    is given RELIEF first: the glass (a dark tone above half height) set in RELIEF[0] m, dark trim below it (bumpers,
    rubbing strips) out RELIEF[1] m, the lamps (saturated tones) in RELIEF[2] m: real steps for the quadric to follow
    (a vertex moves only when all its faces agree, so each step is one ring of the shell wide)."""
    bm = bmesh.new()
    bm.from_mesh(base)
    bm.faces.ensure_lookup_table()
    bm.faces.index_update()
    bm.verts.index_update()
    bm.normal_update()
    lab = base_labels(bm, hi_bvh, hi_lab, axles, x_in, ISLAND)
    off = []
    for f in bm.faces:
        j = lab[f.index]
        c = np.array(tones.get(j, (0.5, 0.5, 0.5)))
        o = 0.0
        if j not in (HUB, TYRE):
            if c.max() < 0.3:
                o = -RELIEF[0] if f.calc_center_median().z > 0.5 * height and f.normal.z > -0.3 else RELIEF[1]
            elif c.max() - c.min() > 0.25:
                o = -RELIEF[2]
        off.append(o)
    moves = []
    for v in bm.verts:
        os_ = {off[f.index] for f in v.link_faces}
        if len(os_) == 1:
            o = os_.pop()
            if o:
                moves.append((v, v.normal * o))
    for v, d in moves:
        v.co += d
    me0 = bpy.data.meshes.new("near_src")
    bm.to_mesh(me0)
    bm.free()
    ob = bpy.data.objects.new("near_src", me0)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = tris / len(me0.polygons)
    m.use_symmetry = True
    m.symmetry_axis = "X"
    m.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me0)
    labs = tidy(me, transfer(me, None, hi_bvh, hi_lab))
    return me, labs


def transfer(me, hi_bm, hi_bvh, hi_lab):
    bm = bmesh.new()
    bm.from_mesh(me)
    labs = []
    for f in bm.faces:
        vs = [v.co for v in f.verts]
        votes = {}
        for b in BARY:
            p = vs[0] * b[0] + vs[1] * b[1] + vs[2] * b[2]
            loc, nrm, idx, d = hi_bvh.find_nearest(p)
            if idx is not None:
                votes[hi_lab[idx]] = votes.get(hi_lab[idx], 0) + 1
        labs.append(max(votes, key=votes.get) if votes else 0)
    bm.free()
    return labs


def tidy(me, labs, passes=2):
    """A face whose tone none of its three neighbours share takes theirs if two of them agree (speckle)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    for _ in range(passes):
        new = list(labs)
        for f in bm.faces:
            nb = [labs[g.index] for e in f.edges for g in e.link_faces if g is not f]
            if nb and labs[f.index] not in nb:
                best = max(set(nb), key=nb.count)
                if nb.count(best) >= 2:
                    new[f.index] = best
        labs = new
    bm.free()
    return labs


HUB, TYRE = K, K + 1  # (their own labels: never repainted)


def poly_ring(n, R):
    """n points round a circle in the (y, z) plane, a flat edge at the bottom (R = r / cos(pi / n) puts that edge
    on the ground)."""
    out = []
    for k in range(n):
        a = -math.pi / 2 + math.pi / n + k * math.tau / n
        out.append((R * math.cos(a), R * math.sin(a)))
    return out


def add_face(bm, pts, outward):
    """A face from Blender-frame points, wound so its normal agrees with outward."""
    vs = [bm.verts.new(p) for p in pts]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.dot(Vector(outward)) < 0:
        f.normal_flip()
    return f


def add_wheels(me, labs, axles, x_in, x_out, r, n=8, hub=0.62, tread=True):
    """Authored wheels on both sides of each axle: an n-sided tyre (the tread band x_in..x_out, the outer face a
    tyre ring round a hubcap); the inner face left out (against the body). tread=False (far): the outer face only."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    flabs = list(labs)
    R = r / math.cos(math.pi / n)
    for ay, az, _ in axles:
        for sx in (-1, 1):
            ring_o = [Vector((sx * x_out, ay + y, az + z)) for y, z in poly_ring(n, R)]
            ring_i = [Vector((sx * x_in, ay + y, az + z)) for y, z in poly_ring(n, R)]
            ring_h = [Vector((sx * (x_out + 0.004), ay + y, az + z)) for y, z in poly_ring(n, R * hub)]
            if tread:
                for k in range(n):
                    k1 = (k + 1) % n
                    mid = (ring_o[k] + ring_o[k1]) / 2
                    add_face(bm, [ring_i[k], ring_i[k1], ring_o[k1], ring_o[k]], Vector((0, mid.y - ay, mid.z - az)))
                    flabs.append(TYRE)
                for k in range(n):
                    k1 = (k + 1) % n
                    add_face(bm, [ring_o[k], ring_o[k1], ring_h[k1], ring_h[k]], (sx, 0, 0))
                    flabs.append(TYRE)
                add_face(bm, ring_h, (sx, 0, 0))
                flabs.append(HUB)
            else:
                add_face(bm, ring_o, (sx, 0, 0))
                flabs.append(TYRE)
    bm.faces.index_update()
    lab_of = {f: flabs[i] for i, f in enumerate(bm.faces)}
    res = bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for tri, src in res["face_map"].items():
        lab_of[tri] = lab_of[src]
    out = bpy.data.meshes.new(me.name)
    bm.faces.index_update()
    labs2 = [lab_of[f] for f in bm.faces]
    bm.to_mesh(out)
    bm.free()
    return out, labs2


def far_hull(base, axles, Wm, stations, zw, hi_bvh):
    """The far LOD: a loft of the car's own cross-sections (sill, belt line, the side windows' bottom edge zw, roof
    edge each side) at `stations` places along it, chosen where the roof / bonnet and belt profiles bend most; capped
    at the ends (the caps split at zw too: glass above, body below)."""
    co = np.empty(len(base.vertices) * 3)
    base.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)  # (the remeshed shell: dense, even points)
    keep = np.array([not in_wheel(Vector(c), axles, Wm) for c in co])
    co = co[keep]
    y0, y1 = co[:, 1].min(), co[:, 1].max()
    fine = np.linspace(y0 + 0.03, y1 - 0.03, 72)
    band = (fine[1] - fine[0]) * 0.75

    def section(y):
        sl = co[np.abs(co[:, 1] - y) < band]
        if len(sl) < 8:
            sl = co[np.argsort(np.abs(co[:, 1] - y))[:64]]
        top, bot = sl[:, 2].max(), sl[:, 2].min()
        for x in (0.0, 0.25):  # (the decimated shell is sparse on flat roofs: the top straight off the high mesh)
            hit = hi_bvh.ray_cast(Vector((x, y, 5.0)), Vector((0, 0, -1)), 10.0)[0]
            if hit is not None:
                top = max(top, hit.z)
        zs = np.arange(bot, top + 1e-6, 0.03)
        hw = []
        for z in zs:
            m = np.abs(sl[:, 2] - z) < 0.03
            hw.append(np.abs(sl[m][:, 0]).max() if m.any() else 0.0)
        hw = np.array(hw)
        low = hw[zs < bot + 0.6 * (top - bot)]
        wb = low.max() if len(low) else hw.max()
        ok = zs[hw >= 0.93 * wb]
        zb = ok.max() if len(ok) else bot + 0.5 * (top - bot)
        zb = min(zb, top - 0.04)
        wt = np.abs(sl[sl[:, 2] > top - 0.08][:, 0]).max() if (sl[:, 2] > top - 0.08).any() else wb
        zw_ = min(zw, top - 0.02)
        zb = min(zb, zw_ - 0.02)
        m = np.abs(sl[:, 2] - zw_) < 0.04
        ww = np.abs(sl[m][:, 0]).max() if m.any() else wb
        return bot, zb, top, wb, min(wt, wb), zw_, min(ww, wb)

    secs = [section(y) for y in fine]
    prof = np.array([[sc[2], 0.3 * sc[1]] for sc in secs])  # the roof / bonnet line (and a little the belt line)
    pick = [0, len(fine) - 1]
    while len(pick) < stations:
        pick.sort()
        best, bi = -1.0, None
        for a, b in zip(pick, pick[1:]):
            for i in range(a + 1, b):
                t = (fine[i] - fine[a]) / (fine[b] - fine[a])
                e = np.abs(prof[i] - (prof[a] * (1 - t) + prof[b] * t)).sum()
                if e > best:
                    best, bi = e, i
        if bi is None:
            break
        pick.append(bi)
    pick.sort()
    bm = bmesh.new()
    rings = []
    for i in pick:
        bot, zb, top, wb, wt, zw_, ww = secs[i]
        y = fine[i]
        rings.append([Vector((-wb, y, bot)), Vector((-wb, y, zb)), Vector((-ww, y, zw_)), Vector((-wt, y, top)),
                      Vector((wt, y, top)), Vector((ww, y, zw_)), Vector((wb, y, zb)), Vector((wb, y, bot))])
    for a, b in zip(rings, rings[1:]):
        zc = (a[0].z + a[3].z) / 2
        for k in range(7):
            pts = [a[k], a[k + 1], b[k + 1], b[k]]
            mid = sum(pts, Vector()) / 4
            add_face(bm, pts, Vector((mid.x, 0, mid.z - zc)))
    for rg, d in ((rings[-1], (0, 1, 0)), (rings[0], (0, -1, 0))):
        add_face(bm, [rg[0], rg[1], rg[2], rg[5], rg[6], rg[7]], d)
        add_face(bm, [rg[2], rg[3], rg[4], rg[5]], d)  # (left as quads / hexagons: toned whole, triangulated by add_wheels)
    me = bpy.data.meshes.new("far")
    bm.to_mesh(me)
    bm.free()
    return me


def transfer_far(me, hi_bvh, hi_lab, axles, Wm):
    """transfer() for the loft: samples spread over each (large) face, ones inside a wheel ignored, each finding the
    high surface along the face's normal (the loft runs inside / outside the shell in places)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    labs = []
    grid = [(a, b) for a in np.linspace(0.05, 0.9, 6) for b in np.linspace(0.05, 0.9, 6) if a + b < 0.95]
    for f in bm.faces:
        vs = [v.co for v in f.verts]
        votes = {}
        pts = [vs[0] + (vs[i] - vs[0]) * a + (vs[i + 1] - vs[0]) * b for i in range(1, len(vs) - 1) for a, b in grid]
        for p in pts:
            if in_wheel(p, axles, Wm):
                continue
            idx = hi_bvh.ray_cast(p + f.normal * 0.3, -f.normal, 0.6)[2]
            if idx is None:
                idx = hi_bvh.find_nearest(p)[2]
            if idx is not None:
                votes[hi_lab[idx]] = votes.get(hi_lab[idx], 0) + 1
        labs.append(max(votes, key=votes.get) if votes else 0)
    bm.free()
    return labs


# --- 4. build the game meshes -------------------------------------------------------------------------------------

def srgb_to_lin(c):
    return np.array(L.srgb(tuple(c)))


def shade(n):
    s = 0.86 + 0.14 * max(n.z, 0.0)
    if n.z < -0.5:
        s *= 0.72
    return s


def build_object(me_src, labs, tones, name):
    """tones: label -> linear rgb."""
    me = me_src.copy()
    me.name = name
    bm = bmesh.new()
    bm.from_mesh(me)
    for lay in list(bm.loops.layers.uv.values()):
        bm.loops.layers.uv.remove(lay)
    for lay in list(bm.loops.layers.float_color.values()) + list(bm.loops.layers.color.values()):
        try:
            bm.loops.layers.float_color.remove(lay)
        except Exception:
            bm.loops.layers.color.remove(lay)
    uvl = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.float_color.new("Col")
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        f.smooth = False
        c = tones[labs[f.index]] * shade(f.normal)
        for lp in f.loops:
            lp[uvl].uv = (CLEAR_UV[0], 1.0 - CLEAR_UV[1])
            lp[col] = (c[0], c[1], c[2], 1.0)
    bm.to_mesh(me)
    bm.free()
    for a in list(me.attributes):
        if a.name not in ("position", "Col", "UVMap", ".edge_verts", ".corner_vert", ".corner_edge") and not a.name.startswith("."):
            if a.name in ("sharp_face", "material_index"):
                continue
            try:
                me.attributes.remove(a)
            except Exception:
                pass
    me.materials.clear()
    ca = me.color_attributes.get("Col")
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = me.color_attributes.find("Col")
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def tris_of(me):
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview = args[args.index("preview") + 1] if "preview" in args else None
    L.reset_scene() if hasattr(L, "reset_scene") else bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = []
    report = []
    built = {}
    hi_obs = []
    for car, cfg in CARS.items():
        hi, img = import_raw(car, cfg)
        fc, area = face_colours(hi, img)
        C, lab = kmeans(fc, area, K)
        C, lab = merge_tones(C, lab, area, MERGE)
        axles = wheel_zones(hi, cfg["wheel"])
        Wm = cfg["size"][1]
        # the paint: the biggest bright, grey-ish tone(s) not on a wheel; hubcaps (bright inside a wheel) their own
        sat = C.max(1) - C.min(1)
        tot = np.array([area[lab == j].sum() for j in range(K)])
        bright = [j for j in range(K) if C[j].min() > 0.62 and sat[j] < 0.12]
        main_j = max(bright, key=lambda j: tot[j]) if bright else int(tot.argmax())
        paint = [j for j in bright if C[j].mean() > C[main_j].mean() * 0.86]
        # hubcap faces: a paint tone inside a wheel -> a new label K (grey), so the paint swap leaves them
        hi.faces.ensure_lookup_table()
        lab = lab.copy()
        for i, f in enumerate(hi.faces):
            if lab[i] in paint and in_wheel(f.calc_center_median(), axles, Wm):
                lab[i] = K
        tones_srgb = {j: C[j] for j in range(K)}
        tones_srgb[HUB] = np.array(HUB_C)
        tones_srgb[TYRE] = np.array(TYRE_C)
        print("CAR", car, "axles", [tuple(round(x, 2) for x in a) for a in axles], "paint", paint)
        for j in range(K):
            print("   tone", j, np.round(C[j], 2), "area %.2f" % tot[j], "PAINT" if j in paint else "")
        hi_bvh = BVHTree.FromBMesh(hi)
        meshes = {}
        r = cfg["wheel"]
        x_out = max(abs(v.co.x) for v in hi.verts if v.co.z < 0.05)
        x_in = x_out - cfg["tyre_w"]
        base = remeshed(hi, VOXEL, axles, x_in, r)
        near_tris = int(os.environ.get("CIV_NEAR_TRIS", cfg["near"]))
        me, labs = near_body(base, hi_bvh, lab, axles, x_in, near_tris - 4 * 38, tones_srgb, cfg["size"][2])
        meshes["near"] = add_wheels(me, labs, axles, x_in, x_out, r)
        # the side windows' bottom edge: the lowest height above 0.45 H from which up the car's sides (side-facing
        # faces) are mostly dark (glass), by 2 cm bins
        Hm = cfg["size"][2]
        zs_, dk_, ar_ = [], [], []
        for f in hi.faces:
            if abs(f.normal.x) > 0.6 and lab[f.index] not in (HUB, TYRE):
                zs_.append(f.calc_center_median().z)
                dk_.append(C[lab[f.index]].max() < 0.3)
                ar_.append(f.calc_area())
        zs_, dk_, ar_ = np.array(zs_), np.array(dk_), np.array(ar_)
        zw = 0.6 * Hm
        for z in np.arange(0.45 * Hm, 0.9 * Hm, 0.02):
            m = (zs_ >= z) & (zs_ < z + 0.06)
            if m.any() and (ar_[m] * dk_[m]).sum() > 0.45 * ar_[m].sum():
                zw = float(z)
                break
        print("   window line %.2f m" % zw)
        me = far_hull(base, axles, Wm, cfg["stations"], zw, hi_bvh)
        labs = transfer_far(me, hi_bvh, lab, axles, Wm)
        x_far = max(x_out, max(abs(v.co.x) for v in me.vertices) + 0.01)  # (the hexagons just outside the loft)
        meshes["far"] = add_wheels(me, labs, axles, x_in, x_far, r, n=6, tread=False)
        built[car] = (meshes, tones_srgb, paint, C[main_j])
        if preview:  # (the symmetrised high mesh in its tones, for the preview only: not exported)
            me_hi = bpy.data.meshes.new(car + "_hi")
            hi.to_mesh(me_hi)
            hi_obs.append(build_object(me_hi, list(lab), {j: srgb_to_lin(c) for j, c in tones_srgb.items()}, f"civ_{car}_w_hi"))
        hi.free()
    for kind, (car, paint_c) in KINDS.items():
        meshes, tones_srgb, paint, base = built[car]
        for lod, suffix in (("near", "_hull"), ("far", "_hull_far")):
            me, labs = meshes[lod]
            tones = {}
            for j, c in tones_srgb.items():
                if j in paint:
                    # keep the tone's shading against the main paint as a ratio
                    r = float(np.mean(c) / np.mean(base))
                    tones[j] = srgb_to_lin(np.clip(np.array(paint_c) * r, 0, 1))
                else:
                    tones[j] = srgb_to_lin(c)
            ob = build_object(me, labs, tones, kind + suffix)
            objs.append(ob)
            report.append((kind + suffix, tris_of(ob.data)))
    for name, t in report:
        print("TRIS", name, t)
    for ob in hi_obs:
        ob.hide_set(True)
    L.export(objs, GLB)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.data.orphans_purge(do_recursive=True)  # (Meshy's packed textures, the working meshes)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True)
    print("EXPORTED", GLB)
    if preview:
        render_preview(objs + hi_obs, preview)


def render_preview(objs, out):
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX"
    sc.render.resolution_x, sc.render.resolution_y = 640, 400
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for ob in objs:
        ob.hide_render = True
    for ob in objs:
        if not (ob.name.endswith("_w_hull") or ob.name.endswith("_w_hull_far") or ob.name.endswith("_w_hi")):
            continue
        ob.hide_render = False
        for tag, ang in (("q34", 35), ("side", 90), ("back", 150)):
            r = math.radians(ang)
            d = 9.0
            # Blender +y = the front: look from the front-left
            cam.location = Vector((-math.sin(r) * d, math.cos(r) * d, 3.2))
            direction = Vector((0, 0, 0.7)) - cam.location
            cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
            cam.data.lens = 50
            sc.render.filepath = os.path.join(out, f"{ob.name}_{tag}.png")
            bpy.ops.render.render(write_still=True)
        ob.hide_render = True


main()
