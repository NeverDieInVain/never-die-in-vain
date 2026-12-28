"""THE HIVE'S ROCKS (THE NAVAL HIVE, the Developer 2026-11-03: "decorate the barren ground with rocks and make the area look
suitably rocky wasteland / desolate"): a kit of fractured bedrock pieces for scripts/hive_site.gd's rock scatter. The
BETA mined the land down to bedrock, so the rocks are broken bedrock: angular, faceted blocks split along flat planes (no
rounded river stones), shattered slabs, upthrust shards, and rubble.

  blender -b --factory-startup --python tools/blender/hive_rocks.py            build + export
  blender -b --factory-startup --python tools/blender/hive_rocks.py -- render=DIR  ...and a look-dev render

Out: assets/hive/hive_rocks.glb, each kind a near and a far mesh, UNIT size (the widest way across is 1 m; hive_site
scales each rock), the origin at the middle of its base, the base at y 0 (hive_site sinks them):
  rock_block_a / _b / _c   chunky boulders split on 11-14 planes (block_c low and wide)
  rock_slab                a broken plate of bedrock, tilted when placed
  rock_shard               a tall upthrust splinter (the outcrops' crags)
  rock_rubble              a 1 m patch of 14 chips, one mesh (scattered by the hundred, near only)
_lod0 the near mesh (60-200 tris), _lod1 the far one (fewer planes, the same outline). Colours linear, per vertex
(shaders/hive_mineral.gdshader): bedrock grey-brown, the split faces cooler and lighter, the tops dusted with the plain's
warm dust, the undersides dark.
FRAME: Godot's (x right, y up), metres.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import srgb  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "hive")

ROCK = srgb((0.29, 0.28, 0.27))  # (the bedrock's weathered skin: slate grey, a touch darker than the plain, never glowing pale)
ROCK_D = srgb((0.16, 0.155, 0.15))
SPLIT = srgb((0.40, 0.40, 0.40))  # (a fresh split face: cooler, lighter)
DUST = srgb((0.46, 0.41, 0.35))  # (the plain's dust on the tops)
UNDER = srgb((0.12, 0.11, 0.10))
CONC = srgb((0.45, 0.44, 0.41))  # (the scraped towns' concrete: pale, stained)
CONC_S = srgb((0.54, 0.53, 0.50))
RUST = srgb((0.36, 0.20, 0.12))

# kind: (size x, y, z before the cuts, cuts near, cuts far, seed)
KINDS = {
    "block_a": ((1.0, 0.8, 0.9), 22, 11, 11),
    "block_b": ((1.0, 0.65, 0.75), 20, 10, 23),
    "block_c": ((1.0, 0.45, 0.85), 18, 9, 37),
    "slab": ((1.0, 0.22, 0.7), 16, 9, 41),
    "shard": ((0.55, 1.8, 0.5), 16, 9, 53),
    # the human land's leavings (the scraped towns: rocks.ruins): broken concrete, a box split on a few planes
    "conc_block": ((1.0, 0.7, 0.8), 6, 4, 61),
    "conc_slab": ((1.0, 0.16, 0.75), 4, 3, 67),
}
CONCRETE = ("conc_block", "conc_slab")


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(c, k):
    return tuple(min(1.0, x * k) for x in c)


def chunk(size, cuts, seed, sub=2, box=False):
    """A convex lump: an ellipsoid-ish polyhedron cut by `cuts` random planes, each through a point a little inside it.
    Returns [(face points, normal, split?)]: the cut faces are the fresh splits."""
    rng = random.Random(seed)
    bm = bmesh.new()
    if box:
        bmesh.ops.create_cube(bm, size=2.0)
    else:
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    tall = size[1] > 1.2  # (a shard: tapering to a crooked point)
    lean = Vector((rng.uniform(-0.25, 0.25), 0.0, rng.uniform(-0.25, 0.25)))
    for v in bm.verts:
        t = (v.co.y + 1.0) * 0.5
        k = (1.0 - 0.75 * t) if tall else 1.0
        j = 1.0 if box else rng.uniform(0.9, 1.1)  # (a lumpy skin under the cuts)
        v.co = Vector((v.co.x * size[0] * 0.5 * k * j, v.co.y * size[1] * 0.5 * j, v.co.z * size[2] * 0.5 * k * j)) + lean * t * size[1]
    for k in range(cuts):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-0.6, 1.0), rng.uniform(-1, 1))).normalized()
        depth = rng.uniform(0.35, 0.72) if box else rng.uniform(0.62, 0.9)  # (how far out the plane cuts, x its reach along n)
        ext = max(v.co.dot(n) for v in bm.verts)  # (the lump's own reach along n: every plane really cuts)
        co = n * ext * depth
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=n, clear_outer=True)
        cut_edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if cut_edges:
            f = bmesh.ops.edgeloop_fill(bm, edges=cut_edges)
            for nf in f.get("faces", []):
                nf.tag = True  # (a fresh split face)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # the base: flatten what's under 0.15 of the height to the bottom (it sits on the ground)
    lo = min(v.co.y for v in bm.verts)
    hi = max(v.co.y for v in bm.verts)
    out = []
    for f in bm.faces:
        pts = [Vector((v.co.x, v.co.y - lo, v.co.z)) for v in f.verts]
        out.append((pts, f.normal.copy(), f.tag))
    bm.free()
    return out, hi - lo


def normalise(faces):
    """Widest way across = 1, the base's middle at the origin."""
    xs = [p.x for f in faces for p in f[0]]
    zs = [p.z for f in faces for p in f[0]]
    cx, cz = (min(xs) + max(xs)) * 0.5, (min(zs) + max(zs)) * 0.5
    s = 1.0 / max(max(xs) - min(xs), max(zs) - min(zs))
    return [([Vector(((p.x - cx) * s, p.y * s, (p.z - cz) * s)) for p in pts], n, sp) for pts, n, sp in faces]


def colour(n, sp, y, top, rng, conc=False):
    c = (CONC_S if sp else CONC) if conc else (SPLIT if sp and rng.random() < 0.75 else ROCK)
    c = shade(c, rng.uniform(0.82, 1.12))
    if n.y > 0.45:
        c = mix(c, DUST, min(1.0, (n.y - 0.45) * 1.6) * 0.75)  # (the dust settled on the tops)
    if n.y < -0.3:
        c = mix(c, UNDER, 0.7)
    c = mix(ROCK_D, c, 0.35 + 0.65 * min(1.0, y / max(top * 0.35, 1e-4)))  # (darker where it meets the ground)
    return c


def model(name, faces, seed, conc=False, lod=0):
    rng = random.Random(seed)
    m = L.Model(name)
    top = max(p.y for f in faces for p in f[0])
    for pts, n, sp in faces:
        if n.y < -0.9 and max(p.y for p in pts) < 0.02:
            continue  # (the flat base: never seen)
        fc = colour(n, sp, sum(p.y for p in pts) / len(pts), top, rng, conc)
        cols = [mix(fc, shade(fc, 0.8), 0.0 if p.y > top * 0.2 else 0.6) for p in pts]
        m.face(pts, col=cols)
    if conc and lod == 0:
        # rebar out of the broken faces: a few thin rusty bars, bent a little
        for i in range(4):
            a = rng.uniform(0, math.tau)
            base = Vector((math.cos(a) * 0.36, top * rng.uniform(0.3, 0.8), math.sin(a) * 0.3))
            tip = base + Vector((math.cos(a) * rng.uniform(0.15, 0.3), rng.uniform(-0.05, 0.2), math.sin(a) * rng.uniform(0.15, 0.3)))
            w = 0.012
            side = Vector((-math.sin(a), 0, math.cos(a))) * w
            up = Vector((0, w, 0))
            for q in ([base - side, tip - side, tip + side, base + side], [base - up, base + up, tip + up, tip - up]):
                m.face(q, col=RUST)
                m.face(list(reversed(q)), col=RUST)
    return m


def rubble(name, lod):
    rng = random.Random(77)
    m = L.Model(name)
    n = 14 if lod == 0 else 7
    for i in range(n):
        a = rng.uniform(0, math.tau)
        r = 0.42 * math.sqrt(rng.random())
        s = rng.uniform(0.08, 0.2)
        faces, _ = chunk((1.0, rng.uniform(0.4, 0.8), rng.uniform(0.6, 1.0)), 6 if lod == 0 else 4, 1000 + i, sub=1)
        faces = normalise(faces)
        off = Vector((math.cos(a) * r, -0.02, math.sin(a) * r))
        yaw = rng.uniform(0, math.tau)
        cy, sy = math.cos(yaw), math.sin(yaw)
        top = max(p.y for f in faces for p in f[0])
        for pts, nn, sp in faces:
            if nn.y < -0.9:
                continue
            q = [Vector((p.x * cy - p.z * sy, p.y, p.x * sy + p.z * cy)) * s + off for p in pts]
            fc = colour(nn, sp, top * 0.5, top, rng)
            m.face(q, col=fc)
    return m


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    models = []
    for kind, (size, cn, cf, seed) in KINDS.items():
        conc = kind in CONCRETE
        for lod, cuts in ((0, cn), (1, cf)):
            faces, _ = chunk(size, cuts, seed, sub=2 if lod == 0 else 1, box=conc)
            models.append(model("rock_%s_lod%d" % (kind, lod), normalise(faces), seed + lod, conc, lod))
    models += [rubble("rock_rubble_lod0", 0), rubble("rock_rubble_lod1", 1)]
    for m in models:
        print("  %-20s %5d tris" % (m.name, m.tris()))
    obs = [m.build() for m in models]
    os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
    L.export(obs, os.path.join(OUT, "hive_rocks.glb"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "hive_rocks.blend"))
    print("HIVE ROCKS exported")
    for a in args:
        if a.startswith("render="):
            render(obs, a[7:])


def render(obs, out):
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    near = [o for o in obs if o.name.endswith("_lod0")]
    for o in obs:
        o.hide_render = o not in near
    for i, o in enumerate(near):
        o.location = Vector(((i - len(near) / 2) * 1.5, 0, 0))
        mat = bpy.data.materials.new(o.name)
        mat.use_nodes = True
        nt = mat.node_tree
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        nt.links.new(attr.outputs[0], nt.nodes["Principled BSDF"].inputs[0])
        o.data.materials.append(mat)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.location = Vector((0, -10.5, 3.4))
    cam.rotation_euler = (math.radians(78), 0, 0)
    sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.55, 0.5, 0.45)
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 600
    sc.render.filepath = os.path.join(out, "hive_rocks_kit.png")
    bpy.ops.render.render(write_still=True)


main()
