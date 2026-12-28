"""Samples the Developer's Meshy Destroyer (models-inbox/destroyer-meshy.fbx: third-party, raw, never
committed) for tools/destroyer_ref_fit.py: nothing of its geometry is kept but measurements.

  blender -b --python tools/blender/destroyer_ref_sample.py -- <fbx> <out.pkl> [height m = 20.15]

Scaled to the height, in Godot's frame (x right, y up, z back: the creature faces -z; ground 0; the
length centred on 0). Writes:
  cyl:   every surface crossing along rays cast inward onto a curved axis inside the creature
         (AXIS_Y(z)), per (z, phi) cell (phi 0 straight up, + toward +x): the radii, outermost first,
         and the outermost hit's normal (the crest's plates are the layers outside the body);
  vox:   occupancy on a VOX m grid (inside along both the y columns and the x rows, by crossing parity);
  low:   the surface points under 1.2 m (the feet).
"""
import math
import pickle
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
HEIGHT = float(argv[2]) if len(argv) > 2 else 20.15
VOX = 0.35
Z_STEP, PHI_STEP = 0.2, 1.0


def AXIS_Y(z):
    """The axis' height at z: low in the prow (inside the beak's lens), the body's middle behind."""
    pts = [(-30.0, 4.5), (-17.8, 4.5), (-16.0, 6.5), (-13.0, 8.0), (-10.0, 9.0), (30.0, 9.0)]
    for (z0, y0), (z1, y1) in zip(pts, pts[1:]):
        if z <= z1:
            k = (z - z0) / (z1 - z0)
            return y0 + (y1 - y0) * k
    return pts[-1][1]


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC)
o = [o for o in bpy.data.objects if o.type == 'MESH'][0]
me = o.data
co = [v.co for v in me.vertices]
mn = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
mx = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
s = HEIGHT / (mx.z - mn.z)
centre = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
me.calc_loop_triangles()
# Godot (x, y, z) = Blender (x, z, y), scaled
V = [((c.x - centre.x) * s, (c.z - centre.z) * s, (c.y - centre.y) * s) for c in co]
T = [tuple(t.vertices) for t in me.loop_triangles]
print("REF", len(V), "verts", len(T), "tris; scale", s)
bvh = BVHTree.FromPolygons([Vector(v) for v in V], T, all_triangles=True)
xs = [v[0] for v in V]
ys = [v[1] for v in V]
zs = [v[2] for v in V]
bounds = ((min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs)))
print("BOUNDS", bounds)


def all_hits(o, d, length):
    out = []
    t = 0.0
    while t < length:
        h = bvh.ray_cast(o + d * t, d, length - t)
        if h[0] is None:
            break
        t += h[3]
        out.append((t, tuple(h[1])))
        t += 1e-3
    return out


# cylindrical map
R = 30.0
nz = int((bounds[2][1] - bounds[2][0]) / Z_STEP) + 3
z0 = bounds[2][0] - Z_STEP
phis = [math.radians(-178.0 + PHI_STEP * k) for k in range(int(356 / PHI_STEP) + 1)]
cyl = []
for i in range(nz):
    z = z0 + i * Z_STEP
    ay = AXIS_Y(z)
    row = []
    for ph in phis:
        d = Vector((math.sin(ph), math.cos(ph), 0.0))
        o_ = Vector((0.0, ay, z)) + d * R
        hs = all_hits(o_, -d, R)
        row.append(([R - t for t, _ in hs], hs[0][1] if hs else None))
    cyl.append(row)
print("CYL", nz, "x", len(phis))

# voxels: crossing parity along y columns and x rows
gx = [bounds[0][0] - VOX + VOX * k for k in range(int((bounds[0][1] - bounds[0][0]) / VOX) + 3)]
gy = [bounds[1][0] + VOX * 0.5 + VOX * k for k in range(int((bounds[1][1] - bounds[1][0]) / VOX) + 2)]
gz = [bounds[2][0] - VOX + VOX * k for k in range(int((bounds[2][1] - bounds[2][0]) / VOX) + 3)]


def intervals(hs):
    ts = [t for t, _ in hs]
    return [(ts[k], ts[k + 1]) for k in range(0, len(ts) - 1, 2)]


coly = {}
top = bounds[1][1] + 2.0
for ix, x in enumerate(gx):
    for iz, z in enumerate(gz):
        hs = all_hits(Vector((x, top, z)), Vector((0, -1, 0)), top + 2.0)
        if hs:
            coly[(ix, iz)] = [(top - b, top - a) for a, b in intervals(hs)]
rowx = {}
left = bounds[0][0] - 2.0
span = bounds[0][1] - bounds[0][0] + 4.0
for iy, y in enumerate(gy):
    for iz, z in enumerate(gz):
        hs = all_hits(Vector((left, y, z)), Vector((1, 0, 0)), span)
        if hs:
            rowx[(iy, iz)] = [(left + a, left + b) for a, b in intervals(hs)]
low = [v for v in V[::7] if v[1] < 1.2]
pickle.dump({"bounds": bounds, "cyl": cyl, "cyl_z0": z0, "cyl_dz": Z_STEP, "phis": phis, "axis": [AXIS_Y(z0 + i * Z_STEP) for i in range(nz)],
             "gx": gx, "gy": gy, "gz": gz, "coly": coly, "rowx": rowx, "low": low, "vox": VOX, "scale": s}, open(OUT, "wb"))
print("SAMPLED ->", OUT)
