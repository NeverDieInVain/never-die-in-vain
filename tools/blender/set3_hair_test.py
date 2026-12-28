"""Set 3 (2026-11-01, the Developer: "see if you can tell meshy a consistent size, triangle count etc ... so they can be
blown up and then attached to the baldos"): every figure comes out of Meshy at 15k triangles and Resized to 1.65 m,
feet at the origin. This test measures how well those sizes agree BEFORE any fitting, then puts each hairstyle on each
bald figure twice: RAW (Meshy's sizing as delivered, no fit at all) and FIT (pilot_hair_from_figure.py's whole-surface
fits: the hair figure's body onto the bald base's body, then the base's head onto that bald figure's head), with the
scalp tucked under the hair. Renders front / side / back of every combination for review.

    blender -b -P tools/blender/set3_hair_test.py -- <out_dir> <bald_under.glb> <bald_x.glb,...> <hair.glb>:<split.glb>,...
"""
import sys
from pathlib import Path
import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

SKIN_R, SKIN_G = 0.65, 0.45  # (as pilot_hair_from_figure.py: bright warm texels are skin or eyes, not dark hair)
TUCK_GAP = 0.004
args = sys.argv[sys.argv.index("--") + 1:]
out_dir = Path(args[0]).resolve()  # (absolute: Blender reads a relative render path against the .blend, not the cwd)
base_path = args[1]
balds = args[2].split(",")
hairs = [h.split(":") for h in args[3].split(",")]
out_dir.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    m = next(o for o in new if o.type == "MESH")
    m.data.transform(m.matrix_world)  # bake the file's node transforms into the mesh
    m.parent = None
    m.matrix_world = Matrix.Identity(4)
    for o in new:
        if o is not m:
            bpy.data.objects.remove(o, do_unlink=True)
    return m


def pts(o):
    return np.array([tuple(v.co) for v in o.data.vertices])


def kdt(p):
    kd = KDTree(len(p))
    for j, q in enumerate(p):
        kd.insert(Vector(q), j)
    kd.balance()
    return kd


def sample(p, n=4000):
    return p[np.random.default_rng(1).choice(len(p), min(n, len(p)), replace=False)]


def icp(src, kd, iters=40, trim=0.03):
    M = np.eye(4)
    for it in range(iters):
        cur = src @ M[:3, :3].T + M[:3, 3]
        hits = [kd.find(Vector(q)) for q in cur]
        near = np.array([tuple(h[0]) for h in hits])
        d = np.array([h[2] for h in hits])
        ok = d < (trim if it > 5 else 10.0)
        a, b = src[ok], near[ok]
        cs, cn = a.mean(0), b.mean(0)
        sc = ((a - cs) * (b - cn)).sum() / ((a - cs) ** 2).sum()
        M = np.eye(4)
        M[:3, :3] *= sc
        M[:3, 3] = cn - sc * cs
    return M, sc, d[ok].mean()


def gap(src, kd):
    return float(np.mean([kd.find(Vector(q))[2] for q in src]))


def dims(o):
    p = pts(o)
    lo, hi = p.min(0), p.max(0)
    return "x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f (h %.3f)" % (lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], hi[2] - lo[2])


report = []
base = imported(base_path)
bp = pts(base)
zlo, zhi = bp[:, 2].min(), bp[:, 2].max()
cut = zlo + 0.55 * (zhi - zlo)  # below the bust: no hair anywhere down there
neck = zlo + 0.84 * (zhi - zlo)  # above the collar: the head
kd_base_body = kdt(sample(bp[bp[:, 2] < cut], 20000))
report.append("base %s: %s" % (Path(base_path).name, dims(base)))
base.hide_render = True

bald_objs = []
for bpath in balds:
    b = base if bpath == base_path else imported(bpath)
    b.hide_render = True
    q = pts(b)
    head = q[q[:, 2] > neck]
    kd_head = kdt(head)
    # the base's head onto this bald figure's head (the identity when it IS the base)
    H, sh, gh = icp(sample(bp[bp[:, 2] > neck]), kd_head)
    raw_h = gap(sample(bp[bp[:, 2] > neck], 2000), kd_head)
    report.append("bald %s: %s\n   head vs base: raw mean gap %.4f m; fit scale %.4f move (%.3f %.3f %.3f) gap %.4f" % (
        Path(bpath).name, dims(b), raw_h, sh, H[0, 3], H[1, 3], H[2, 3], gh))
    bald_objs.append((Path(bpath).stem, b, H))

hair_objs = []
for hpath, spath in hairs:
    hf = imported(hpath)
    hp = pts(hf)
    body_src = sample(hp[hp[:, 2] < cut])
    raw_g = gap(body_src[:2000], kd_base_body)
    A, sa, ga = icp(body_src, kd_base_body)
    report.append("hair figure %s: %s\n   body vs base: raw mean gap %.4f m; fit scale %.4f move (%.3f %.3f %.3f) gap %.4f" % (
        Path(hpath).name, dims(hf), raw_g, sa, A[0, 3], A[1, 3], A[2, 3], ga))
    # the split parts (Meshy's raw frame) onto this figure by box, then the hair part = the highest top
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=spath)
    parts = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    allp = [o.matrix_world @ v.co for o in parts for v in o.data.vertices]
    s_lo = Vector([min(p[i] for p in allp) for i in range(3)])
    s_hi = Vector([max(p[i] for p in allp) for i in range(3)])
    f_lo, f_hi = Vector(hp.min(0)), Vector(hp.max(0))
    Ts = Matrix.Translation((f_lo + f_hi) / 2) @ Matrix.Scale((f_hi.z - f_lo.z) / (s_hi.z - s_lo.z), 4) @ Matrix.Translation(-(s_lo + s_hi) / 2)
    sp, owner = [], []
    for i, o in enumerate(parts):
        for v in o.data.vertices:
            sp.append(Ts @ (o.matrix_world @ v.co))
            owner.append(i)
    kd = kdt(sp)
    tops = [max((Ts @ (o.matrix_world @ v.co)).z for v in o.data.vertices) for o in parts]
    hair_i = max(range(len(parts)), key=lambda i: tops[i])
    report.append("   split: %d parts %s, hair = %d" % (len(parts), [len(o.data.vertices) for o in parts], hair_i))
    for o in [o for o in bpy.data.objects if o not in before]:
        bpy.data.objects.remove(o, do_unlink=True)
    is_hair = [owner[kd.find(v.co)[1]] == hair_i for v in hf.data.vertices]
    img = next(n.image for n in hf.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    iw, ih = img.size
    px = np.empty(iw * ih * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(ih, iw, 4)
    uv = hf.data.uv_layers.active.data
    light = [False] * len(hf.data.vertices)
    for lp in hf.data.loops:
        u, v = uv[lp.index].uv
        c = px[min(ih - 1, max(0, int(v * ih))), min(iw - 1, max(0, int(u * iw))), :3]
        if c[0] > SKIN_R and c[1] > SKIN_G:
            light[lp.vertex_index] = True
    is_hair = [h and not l for h, l in zip(is_hair, light)]
    bm = bmesh.new()
    bm.from_mesh(hf.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(is_hair[v.index] for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(hf.data)
    bm.free()
    hf.hide_render = True
    report.append("   hair tris %d" % sum(len(p.vertices) - 2 for p in hf.data.polygons))
    hair_objs.append((Path(hpath).stem, hf, A))


def tucked_copy(b, hair, name):
    """A copy of bald figure b with its crown pulled in under the hair copy (ray cast from the head's centre)."""
    bc = b.copy()
    bc.data = b.data.copy()
    bc.name = name
    bpy.context.collection.objects.link(bc)
    q = pts(bc)
    head = q[q[:, 2] > neck]
    c = head.mean(0)
    c[2] = head[:, 2].min() + 0.55 * (head[:, 2].max() - head[:, 2].min())
    bmh = bmesh.new()
    bmh.from_mesh(hair.data)
    bvh = BVHTree.FromBMesh(bmh)
    cv, moved = Vector(c), 0
    for v in bc.data.vertices:
        if v.co.z <= neck:
            continue
        d = v.co - cv
        r = d.length
        hit = bvh.ray_cast(cv, d.normalized(), r + 0.05)
        if hit[0] is None:
            continue
        r_in = (hit[0] - cv).length - TUCK_GAP
        if r > r_in:
            v.co = cv + d * (r_in / r)
            moved += 1
    bmh.free()
    return bc, moved


combos = []
for bname, b, H in bald_objs:
    for hname, hf, A in hair_objs:
        for mode in ("raw", "fit"):
            h = hf.copy()
            h.data = hf.data.copy()
            bpy.context.collection.objects.link(h)
            if mode == "fit":
                h.data.transform(Matrix(H.tolist()) @ Matrix(A.tolist()))
            bc, moved = tucked_copy(b, h, "%s_%s_%s" % (bname, hname, mode))
            report.append("%s + %s %s: scalp vertices tucked %d" % (bname, hname, mode, moved))
            bc.hide_render = h.hide_render = True
            combos.append(("%s__%s__%s" % (bname, hname.replace("_15k_1.65m", ""), mode), bc, h))
            for o in (bc, h):
                o.select_set(False)
            # export the pair
            for o in bpy.data.objects:
                o.select_set(o in (bc, h))
            bpy.ops.export_scene.gltf(filepath=str(out_dir / (combos[-1][0] + ".glb")), export_format="GLB", use_selection=True)

# renders: flat-lit, ortho, front / side / back of each combination, and a head close-up
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "FLAT"
sc.display.shading.color_type = "TEXTURE"
sc.render.resolution_x, sc.render.resolution_y = 600, 900
sc.world = bpy.data.worlds.new("w")
sc.display.shading.background_type = "VIEWPORT" if False else "WORLD"
sc.world.color = (0.35, 0.36, 0.38)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
for name, bc, h in combos:
    bc.hide_render = h.hide_render = False
    for view, ang in (("front", 0), ("side", 90), ("back", 180)):
        for crop, (zc, size) in (("full", (0.85, 1.9)), ("head", (1.5, 0.45))):
            a = np.radians(ang)
            cam.data.ortho_scale = size
            cam.location = (5 * np.sin(a), -5 * np.cos(a), zc)
            cam.rotation_euler = (np.pi / 2, 0, a)
            sc.render.filepath = str(out_dir / "render" / ("%s_%s_%s.png" % (name, crop, view)))
            bpy.ops.render.render(write_still=True)
    bc.hide_render = h.hide_render = True
(out_dir / "report.txt").write_text("\n".join(report))
print("\n".join(report))
