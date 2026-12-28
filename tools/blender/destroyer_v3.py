"""The Destroyer-class BETA v3 (2026-10-17): the Developer's new Meshy Destroyer (models-inbox/destroyer/
destroyerv3.glb: "destroyer then laser, do the full job ... triangle count has to come down, also do
the sequential far distance models too"), cut down here to a game budget with its own texture baked
down (as tools/blender/grappler_v3.py did the Grappler), and put on the Destroyer v2 skeleton and
gaits (tools/blender/destroyer_v2.py: the same bones, cycles, footfalls and corpse groups, so it is a
drop-in for the swarm's Destroyer VAT) with the joints moved to where this body has them.

  blender -b --python tools/blender/destroyer_v3.py -- prep                 (the source, mended: SRC_BLEND)
  blender -b --python tools/blender/destroyer_v3.py -- srcrender <dir>      (its review views)
  blender -b --python tools/blender/destroyer_v3.py -- build [--tris N] [--bake <pack>] [--far <pack>]
  blender -b --python tools/blender/destroyer_v3.py -- render <dir> [cycle,cycle|none|parts]
  blender -b --python tools/blender/destroyer_v3.py -- bake <pack> | far <pack>

The source mended (the Developer 2026-10-16: "the destroyers left leg came out a bit garbled in meshy
but the mouth pieces were better, so look at the old model for reference on the leg"): Meshy's
creature-left (+x) side came out wrong - the front leg a merged lump with two stubs, that side's feet
off the ground and its middle leg a stride back of the other's. Its right half (-x: whole, clean, the
feet planted, the legs as the old Meshy model's columns) mirrored over it about the crest's own plane
of symmetry (found by fitting), so the legs pair up as six, as the old model and the lore have them.
The mouth under the crest's prow sits on the middle line: kept.

Frames: Godot metres (x right, y up, front -z) as V(); Blender (vatlib.G). The game draws it at
Swarm.SIZE_K["destroyer"] of HEIGHT (v2's height: the game's hit volumes are in these metres).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC_GLB = os.path.join(ROOT, "models-inbox", "destroyer", "destroyerv3.glb")
SRC_BLEND = os.path.join(ROOT, "models-inbox", "destroyer", "destroyer_v3_src.blend")
SRC_TEX = os.path.join(ROOT, "models-inbox", "destroyer", "destroyerv3_albedo.png")
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "destroyer_v3.blend")
TEX_PNG = os.path.join(ROOT, "docs", "art", "beta", "blender", "destroyer_v3_albedo.png")

HEIGHT = 20.15  # (v2's: the crest's top; the game's hit volumes are in these metres, drawn at SIZE_K)


def V(t):
    return G(*t)


# --- the source -------------------------------------------------------------------------------------

def _points(me, step=1):
    n = len(me.vertices)
    co = [0.0] * (n * 3)
    me.vertices.foreach_get("co", co)
    return [Vector((co[i * 3], co[i * 3 + 1], co[i * 3 + 2])) for i in range(0, n, step)]


def _mirror_error(pts, kd, yaw, x0):
    """Mean distance from each point (yawed about z, then mirrored over x = x0) to the surface's nearest."""
    R = Matrix.Rotation(math.radians(yaw), 3, 'Z')
    Ri = R.inverted()
    tot = 0.0
    for p in pts:
        q = R @ p
        m = Ri @ Vector((2.0 * x0 - q.x, q.y, q.z))
        tot += kd.find(m)[2]
    return tot / len(pts)


def fit_symmetry(me):
    """The crest's plane of symmetry: the yaw (about z) and the x of the plane that make the upper
    half (the crest: Meshy's legs are the broken part, so they don't vote) most its own mirror image."""
    allp = _points(me, 7)
    zmax = max(p.z for p in allp)
    zmin = min(p.z for p in allp)
    top = [p for p in allp if p.z > zmin + 0.55 * (zmax - zmin)]
    kd = KDTree(len(top))
    for i, p in enumerate(top):
        kd.insert(p, i)
    kd.balance()
    sample = top[::max(1, len(top) // 3000)]
    best = (1e9, 0.0, 0.0)
    span = max(p.x for p in top) - min(p.x for p in top)
    for yaw in [y * 1.0 for y in range(-6, 7)]:
        for k in range(-8, 9):
            x0 = k * span * 0.01
            e = _mirror_error(sample, kd, yaw, x0)
            if e < best[0]:
                best = (e, yaw, x0)
    e, yaw, x0 = best
    for yaw2 in [yaw + d * 0.25 for d in range(-4, 5)]:
        for k in range(-5, 6):
            x2 = x0 + k * span * 0.002
            e2 = _mirror_error(sample, kd, yaw2, x2)
            if e2 < best[0]:
                best = (e2, yaw2, x2)
    print("SYMMETRY yaw %.2f deg, plane x %.4f (source units), mean mirror error %.4f (span %.3f)" % (best[1], best[2], best[0], span))
    return best[1], best[2]


def prep():
    """The GLB imported, its texture written out (SRC_TEX), stood square on its plane of symmetry,
    its -x half mirrored over +x (bmesh symmetrize: the plane's own vertices welded), scaled to
    HEIGHT, its feet on the ground, centred on its length; saved as SRC_BLEND."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC_GLB)
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
    ob.name = "MeshySrc"
    for o in list(bpy.context.scene.objects):
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if ob.parent:
        par = ob.parent
        mw = ob.matrix_world.copy()
        ob.parent = None
        ob.matrix_world = mw
        bpy.data.objects.remove(par)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    for img in bpy.data.images:
        if img.size[0] > 0:
            img.filepath_raw = SRC_TEX
            img.file_format = 'PNG'
            img.save()
            print("TEXTURE out ->", SRC_TEX, tuple(img.size))
            break
    yaw, x0 = fit_symmetry(me)
    R = Matrix.Rotation(math.radians(yaw), 3, 'Z')
    for v in me.vertices:
        q = R @ v.co
        v.co = Vector((q.x - x0, q.y, q.z))
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    n0 = len(bm.faces)
    bmesh.ops.symmetrize(bm, input=bm.verts[:] + bm.edges[:] + bm.faces[:], direction='-X', dist=1e-4)
    bm.to_mesh(me)
    bm.free()
    xs = [v.co.x for v in me.vertices]
    print("SYMMETRIZE (-x over +x) %d -> %d faces; x %.3f .. %.3f" % (n0, len(me.polygons), min(xs), max(xs)))
    pts = _points(me)
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    s = HEIGHT / (hi.z - lo.z)
    cy = (lo.y + hi.y) * 0.5
    for v in me.vertices:
        v.co = Vector((v.co.x * s, (v.co.y - cy) * s, (v.co.z - lo.z) * s))
    me.update()
    drop_forelimbs(ob)
    plug_shoulders(ob)
    pts = _points(me)
    print("SOURCE %d verts %d faces; %.2f wide (x), %.2f long, %.2f high (m)" % (
        len(me.vertices), len(me.polygons), max(p.x for p in pts) - min(p.x for p in pts),
        max(p.y for p in pts) - min(p.y for p in pts), max(p.z for p in pts)))
    os.makedirs(os.path.dirname(SRC_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=SRC_BLEND)
    print("SAVED", SRC_BLEND)


def drop_forelimbs(ob):
    """Meshy's extra pair of forelimbs out (the Developer 2026-10-17: "cut off the 2 mutant extra legs at
    the front so its back to 6 legs"): the loose shells (Meshy's model is ~1300 of them) wholly ahead
    of the front legs (Blender y < FORE_Y), out at the sides (|x| > FORE_X) and off the ground
    (z > FORE_Z): the forelimbs reaching forward under the crest's sides. Blender frame, metres."""
    import grappler_v3 as G3m
    G3m.SRC_TEX = SRC_TEX
    me = ob.data
    col = G3m.source_colours(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    kill = []
    n = 0
    for f in bm.faces:
        if f.index in seen:
            continue
        st = [f]
        seen.add(f.index)
        fs = []
        while st:
            g = st.pop()
            fs.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        vs = {v for x in fs for v in x.verts}
        c = sum((v.co for v in vs), Vector()) / len(vs)
        whole = min(abs(v.co.x) for v in vs) > FORE_X and max(v.co.y for v in vs) < FORE_Y and min(v.co.z for v in vs) > FORE_Z
        # (and their shoulders: the lumps standing out sideways from under the crest's flanks, by
        # their middle - checked in red on the source before cutting, the Developer 2026-10-17)
        shoulder = abs(c.x) > 8.5 and c.y < -3.3 and c.z > 2.5 and min(v.co.z for v in vs) > 1.0
        if shoulder:
            # (never a piece of the crest: the wide cut took the lower side leaves too - a hole torn in
            # the plating; the crest's sea-green and purple by the source's own colours)
            n_ch = sum(1 for v in vs if _is_chitin(col[v.index]))
            shoulder = n_ch < 0.25 * len(vs)
        if whole or shoulder:
            kill += fs
            n += 1
            lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
            hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
            print("FORELIMB shell %d faces: x %.1f..%.1f, ahead %.1f..%.1f, up %.1f..%.1f" % (len(fs), lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(me)
    bm.free()
    print("FORELIMBS %d shells, %d faces out" % (n, len(kill)))


# The hole the forelimbs' shoulders left (the Developer 2026-10-17: "repair any holes in the armoured
# head plating"): a dark gap into the hollow under the crest's side leaves, above each front leg, a torn
# flap of skin in it. Filled with a flesh shoulder each side (an ellipsoid the skin's remesh fuses into
# the body and the flap), wearing the Meshy skin of the flesh round it (each of its vertices the UV of
# the nearest flesh vertex of the source). Blender frame: (x, y ahead -, z up), radii.
PLUG_C = (10.6, -2.6, 7.0)
PLUG_R = (1.9, 2.5, 2.1)


def plug_shoulders(ob):
    """The two flesh shoulders: lumpy ellipsoids (noise-displaced), mapped onto one continuous patch of
    the Meshy texture's flank skin (the UV island holding the most of the flank's flesh faces, its
    middle half), so the bake gives them the same knobbly ochre skin as round them."""
    from mathutils import noise
    import grappler_v3 as G3m
    G3m.SRC_TEX = SRC_TEX
    me = ob.data
    col = G3m.source_colours(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    ul = bm.loops.layers.uv.active
    # (the flank's flesh faces, and the UV islands they lie in: islands by shared UVs over edges)
    flank = [f for f in bm.faces if 11.0 < abs(f.calc_center_median().x) and 2.0 < f.calc_center_median().y < 9.0
             and 3.0 < f.calc_center_median().z < 7.0 and not any(_is_chitin(col[v.index]) for v in f.verts)]
    par = {}

    def find(a):
        while par.setdefault(a, a) != a:
            par[a] = par[par[a]]
            a = par[a]
        return a

    fset = set(flank)
    for f in flank:
        for e in f.edges:
            for g in e.link_faces:
                if g is not f and g in fset:
                    la = [lp for lp in f.loops if lp.edge == e][0]
                    lb = [lp for lp in g.loops if lp.edge == e][0]
                    if (la[ul].uv - lb.link_loop_next[ul].uv).length < 1e-5:
                        par[find(f.index)] = find(g.index)
    isl = {}
    for f in flank:
        isl.setdefault(find(f.index), []).append(f)
    best = max(isl.values(), key=len)
    us = [lp[ul].uv.x for f in best for lp in f.loops]
    vs_ = [lp[ul].uv.y for f in best for lp in f.loops]
    u0, u1, v0, v1 = min(us), max(us), min(vs_), max(vs_)
    cu, cv = (u0 + u1) * 0.5, (v0 + v1) * 0.5
    hu, hv = (u1 - u0) * 0.25, (v1 - v0) * 0.25
    print("PLUG skin patch: island of %d flank faces, uv %.3f..%.3f x %.3f..%.3f" % (len(best), u0, u1, v0, v1))
    for s in (1, -1):
        r = bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
        for v in r["verts"]:
            d = v.co.copy()
            lump = 1.0 + 0.16 * noise.noise(d * 2.2 + Vector((s * 3.1, 0.7, 1.3))) + 0.08 * noise.noise(d * 5.0)
            v.co = Vector((PLUG_C[0] * s + d.x * PLUG_R[0] * lump, PLUG_C[1] + d.y * PLUG_R[1] * lump, PLUG_C[2] + d.z * PLUG_R[2] * lump))
        fs = {f for v in r["verts"] for f in v.link_faces}
        for f in fs:
            for lp in f.loops:
                d = lp.vert.co - Vector((PLUG_C[0] * s, PLUG_C[1], PLUG_C[2]))
                # (projected from its outer side: y, z across the patch)
                lp[ul].uv = (cu + hu * max(-1.0, min(1.0, d.y / PLUG_R[1])), cv + hv * max(-1.0, min(1.0, d.z / PLUG_R[2])))
    bm.to_mesh(me)
    bm.free()
    print("PLUGS flesh shoulders at x +-%.1f" % PLUG_C[0])


FORE_X = 9.5   # (m: the forelimbs' inner side; the body's flank under the crest is inside it)
FORE_Y = -3.0  # (m, Blender y: length, front -: the front legs' columns reach -4.5 .. -1.3, their feet on the ground)
FORE_Z = 2.5   # (m: height - the front feet stand on the ground, the forelimbs hang above it)


def feet_report(me):
    """The ground contacts (clusters of vertices within 1.2 m of the ground), Godot frame."""
    pts = [p for p in _points(me) if p.z < 1.2]
    cells = {}
    for p in pts:
        cells.setdefault((int(math.floor(p.x)), int(math.floor(p.y))), []).append(p)
    seen = set()
    out = []
    for key in cells:
        if key in seen:
            continue
        st = [key]
        seen.add(key)
        cl = []
        while st:
            kk = st.pop()
            cl += cells[kk]
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    nk = (kk[0] + dx, kk[1] + dy)
                    if nk in cells and nk not in seen:
                        seen.add(nk)
                        st.append(nk)
        if len(cl) > 50:
            n = len(cl)
            out.append((sum(p.x for p in cl) / n, sum(p.z for p in cl) / n, sum(p.y for p in cl) / n, min(p.z for p in cl), n))
    out.sort(key=lambda t: t[2])
    for x, ym, z, ymin, n in out:
        print("FOOT x %6.2f z %6.2f (Godot; y mean %.2f min %.2f) %d verts" % (x, z, ym, ymin, n))
    return out


def src_render(out_dir):
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    ob = bpy.data.objects["MeshySrc"]
    feet_report(ob.data)
    same_views(out_dir)


def v3_render(out_dir):
    """The cut-down model in its idle's first frame from the source's own review views (side by side
    with srcrender's for the appraisal)."""
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    arm, ob = find()
    idle = bpy.data.actions["D_idle"]
    vatlib.use_action(arm, idle)
    bpy.context.scene.frame_set(int(idle["vat_first"]))
    for o in list(bpy.context.scene.objects):
        if o.type not in ('MESH', 'ARMATURE') or (o.type == 'MESH' and o != ob):
            o.hide_render = True
    same_views(out_dir)


def same_views(out_dir):
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image:
                    n.image.alpha_mode = 'NONE'
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = 900
    sc.render.resolution_y = 700
    try:
        sc.view_settings.view_transform = 'Standard'
    except TypeError:
        pass
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.58, 0.62, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    for nm, rot, en in (("key", (50, 0, -30), 3.0), ("fill", (110, 0, 150), 1.4)):
        ld = bpy.data.lights.new(nm, 'SUN')
        ld.energy = en
        lo = bpy.data.objects.new(nm, ld)
        lo.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(lo)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(out_dir, exist_ok=True)
    mid = Vector((0, 0, HEIGHT * 0.4))
    R = 52.0
    for name, ang, el in (("front", -90, 10), ("left", 0, 8), ("right", 180, 8), ("back", 90, 12), ("tq", -50, 25), ("below", -90, -70)):
        t = math.radians(ang)
        e = math.radians(el)
        cam.location = mid + Vector((math.cos(t) * math.cos(e), math.sin(t) * math.cos(e), math.sin(e))) * R
        cam.rotation_euler = (mid - cam.location).to_track_quat('-Z', 'Y').to_euler()
        cam.data.lens = 45
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
    print("SRCRENDER", out_dir)


# --- the build ---------------------------------------------------------------------------------------
# Grappler v3's pieces (tools/blender/grappler_v3.py: the decimate, the unwrap, the texture bake from
# the source, the colours from the texture, the LOD chain, the far stand-in) pointed at this source;
# Destroyer v2's skeleton and gaits (tools/blender/destroyer_v2.py) with its joints moved here.
import grappler_v3 as G3  # noqa: E402
import destroyer_v2 as D2  # noqa: E402

TRIS = int(os.environ.get("D3_TRIS", "6400"))  # (under 8192 vertices with the UV seams: two VAT rows a frame)
SURF_CHITIN, SURF_SKIN, SURF_RIDGE, SURF_ROCK, SURF_PLAIN = 0, 1, 2, 3, 4
D_BODY, D_FRILL, D_SPINE, D_FACES, D_LEG = D2.D_BODY, D2.D_FRILL, D2.D_SPINE, D2.D_FACES, D2.D_LEG

# The joints (Godot metres), measured off the mended source (height slices: the feet's ground
# contacts, the legs' columns rising in and back to the body's underside at ~4 m, its back ~13-15 m,
# the crest to 20.15 m at z ~+1..5, the prow's tip at z -17.5 a metre off the ground, the mouth under
# the lens at z ~-10). Six legs, the feet: (x, z) per pair, +x side (the -x mirrors).
FEET = {"F": (13.0, -3.3), "M": (13.7, 5.0), "H": (13.9, 11.85)}
HIPS = {"F": (8.6, 6.4, -1.4), "M": (9.2, 6.4, 4.6), "H": (8.8, 6.2, 11.0)}
SPINE3 = {
    "body": ((0, 9.0, 2.0), (0, 9.0, -2.0)),
    "pelvis": ((0, 9.0, 2.0), (0, 9.0, 12.5)),
    "tail1": ((0, 9.0, 13.5), (0, 8.4, 16.0)),
    "tail2": ((0, 8.4, 16.0), (0, 7.6, 17.4)),
    "spine1": ((0, 9.0, 2.0), (0, 9.4, -4.0)),
    "chest": ((0, 9.4, -4.0), (0, 7.6, -6.0)),
    "neck": ((0, 7.6, -6.0), (0, 5.4, -8.0)),
    "head": ((0, 5.4, -8.0), (0, 3.2, -11.0)),
    "jaw": ((0, 4.4, -8.4), (0, 2.6, -11.0)),
    "crest": ((0, 12.0, 2.0), (0, 12.6, -6.0)),
}
MOUTH = (0.0, 3.0, -10.4)  # (the lips' middle under the lens: BetaMeshes mouth_at)


def legdef3():
    out = {}
    for pair, key in enumerate("FMH"):
        fx, fz = FEET[key]
        hx, hy, hz = HIPS[key]
        S = {s: (hx * s, hy, hz) for s in (-1, 1)}
        W = {s: (fx * s * 0.98, 1.6, fz + 0.3) for s in (-1, 1)}
        T = {s: (fx * s, 0.15, fz - 1.0) for s in (-1, 1)}
        d = math.dist(S[1], W[1])
        out[key] = {"S": S, "W": W, "T": T, "la": 0.56 * d, "lb": 0.52 * d,
                    "pole": (0.6, 0.3, -0.75 if key == "H" else 0.75),
                    "parent": {"F": "chest", "M": "spine1", "H": "pelvis"}[key], "pair": pair}
    return out


def setup_d2():
    """Destroyer v2's rig and gaits pointed at this body: its legs, spine, and the side panels' bones
    (v2's crest leaves flared on them; this crest is one Meshy surface on the crest bone: they stay,
    unskinned, so the gaits' blade keys still have their bones)."""
    D2.LEGDEF = legdef3()
    D2.SPINE = SPINE3
    D2.PLATE_INFO.clear()
    for side, sn in ((1, "L"), (-1, "R")):
        for name, y in (("panelU", 15.0), ("panelL", 11.0)):
            a, b = V((5.0 * side, y, -8.0)), V((7.0 * side, y - 1.0, 2.0))
            D2.PLATE_INFO["%s.%s" % (name, sn)] = {"bone": (a, b), "hinge": (a, (b - a).normalized())}


def _hsv(c):
    import colorsys
    return colorsys.rgb_to_hsv(max(0.0, min(1.0, c[0])), max(0.0, min(1.0, c[1])), max(0.0, min(1.0, c[2])))


def _is_chitin(c):
    """The crest's sea-green and bruise-purple (and the flank shards' dark green) against the body's tan."""
    h, s, v = _hsv(c)
    if s < 0.12:
        return False
    return (0.3 < h < 0.95) and not (0.02 < h < 0.15)


def source_vcols(me, src):
    """Each kept vertex's colour: the mean of the source vertices nearest it (sRGB), held under 0.34
    luminance (Grappler v3's bake reads a light vertex colour over a black texel as a fleck to paint
    out: this crest's dark pits are real)."""
    G3.SRC_TEX = SRC_TEX
    sc = G3.source_colours(src)
    kd = KDTree(len(src.data.vertices))
    for i, v in enumerate(src.data.vertices):
        kd.insert(v.co, i)
    kd.balance()
    out = []
    for v in me.vertices:
        near = kd.find_n(v.co, 8)
        r = sum(sc[i][0] for _, i, _ in near) / len(near)
        g = sum(sc[i][1] for _, i, _ in near) / len(near)
        b = sum(sc[i][2] for _, i, _ in near) / len(near)
        L = 0.2126 * r + 0.7152 * g + 0.0722 * b
        k = min(1.0, 0.34 / max(L, 1e-4))
        out.append((r * k, g * k, b * k, 1.0))
    return out


SKIN_THICK = 0.25  # (m: each open sheet thickened inward this much before the remesh - a creature this size's scale)
VOXEL = float(os.environ.get("D3_VOXEL", "0.08"))  # (m: the skin's grain - finer than the crest's plates are thick)


def _skin(ob):
    """The overlapping shells fused into one outer skin (a voxel remesh at VOXEL): Meshy built the
    creature as ~1300 loose overlapping lumps - cut down as they were, a third of the triangles went on
    faces hidden inside other lumps and the small lumps came out as stray cards sticking out (the
    Developer's review via GPT, 2026-10-17: "read as mesh corruption"). The texture is still baked
    from the whole source."""
    # (Meshy's lumps are open sheets, not volumes: a remesh of them alone came out a 47k-face scrap -
    # each is given some thickness inward first, so the voxels see its volume)
    sd = ob.modifiers.new("solid", 'SOLIDIFY')
    sd.thickness = SKIN_THICK
    sd.offset = -1.0
    rm = ob.modifiers.new("skin", 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = VOXEL
    rm.use_smooth_shade = True
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.remove(rm)
    ob.modifiers.remove(sd)
    ob.data = me
    bpy.data.meshes.remove(old)
    print("SKIN voxel %.3f m: %d faces" % (VOXEL, len(me.polygons)))
    return ob


CRUMB_FACES = 16  # (a cut piece this small: a sliver of an overlap, a needle of a tendril - noise, not shape)


def _drop_crumbs(me):
    """The cut's crumbs out: loose pieces of under CRUMB_FACES faces (the overlapping shells' slivers,
    the scraps of the tendrils: they read as broken mesh - the Developer's review via GPT, 2026-10-17)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    kill = []
    for f in bm.faces:
        if f.index in seen:
            continue
        st = [f]
        seen.add(f.index)
        fs = []
        while st:
            g = st.pop()
            fs.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        if len(fs) < CRUMB_FACES:
            kill += fs
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(me)
    bm.free()
    print("CRUMBS %d faces of loose bits dropped; %d tris left" % (len(kill), sum(len(p.vertices) - 2 for p in me.polygons)))


def protect(src):
    """The decimate's steer (G3.decimate reads the 'keep' group: 0 never collapsed, 1 freely): the
    mouth kept denser (the Developer: Meshy's mouth pieces were the better)."""
    vg = src.vertex_groups.new(name="keep")
    mc = V(MOUTH)
    for v in src.data.vertices:
        p = v.co
        m = Vector(((p.x - mc.x) / 4.0, (p.y - mc.y) / 2.5, (p.z - mc.z) / 3.0)).length
        w = 1.0 - 0.9 * (1.0 - G3.sstep(0.7, 1.2, m))
        # (the triangles to the limbs and the body's outline, from the crest's broad plates (GPT's
        # appraisal: the feet chopped square, the rump flattened): the legs and the forelimbs (low and
        # out at the sides), the rear (Blender y: length) kept denser)
        if p.z < 6.5 and abs(p.x) > 6.8:
            w = min(w, 0.35)
        elif p.y > 10.0:
            w = min(w, 0.6)
        vg.add([v.index], w, 'REPLACE')


SMALL_SHELL = 0.8  # (m2: Meshy's model is ~1300 loose overlapping shells; under this the hair tendrils, flank shards, little knobs)


def _without_small_shells(src):
    """A copy of the source without its small loose shells (they cut down to stray slivers and eat
    the vertex budget; the texture is still baked from the whole source, so the shards stay painted
    on). The 'keep' group goes along."""
    ob = bpy.data.objects.new("src_big", src.data.copy())
    bpy.context.scene.collection.objects.link(ob)
    for g in src.vertex_groups:
        ob.vertex_groups.new(name=g.name)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    kill = []
    n = 0
    for f in bm.faces:
        if f.index in seen:
            continue
        st = [f]
        seen.add(f.index)
        fs = []
        while st:
            g = st.pop()
            fs.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        if sum(x.calc_area() for x in fs) < SMALL_SHELL:
            kill += fs
            n += 1
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(ob.data)
    bm.free()
    print("SHELLS %d small ones (%d faces) left out of the cut" % (n, len(kill)))
    return ob


def welded_adjacency(me):
    """Neighbours over the welded surface (the UV seams' copies one vertex): each vertex's welded
    index, and the welded neighbours."""
    key = {}
    of = []
    for v in me.vertices:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        of.append(key.setdefault(k, len(key)))
    nb = [set() for _ in range(len(key))]
    for e in me.edges:
        a, b = of[e.vertices[0]], of[e.vertices[1]]
        if a != b:
            nb[a].add(b)
            nb[b].add(a)
    return of, nb


def classify(me):
    """Per vertex (Godot frame): its class - 'crest', 'shard' (the flank's scale shards and bristles:
    small chitin patches), 'leg' + F/M/H + L/R, 'arm' (Meshy's forelimbs reaching forward under the
    crest), 'face' (the mouth under the lens), 'body'."""
    col = [tuple(d.color) for d in me.color_attributes["Col"].data]
    of, nb = welded_adjacency(me)
    nw = len(nb)
    pos = [None] * nw
    chit = [False] * nw
    for i, v in enumerate(me.vertices):
        pos[of[i]] = Vector(vatlib.to_godot(v.co))
        if _is_chitin(col[i]):
            chit[of[i]] = True
    comp = [-1] * nw
    sizes = []
    for i in range(nw):
        if not chit[i] or comp[i] >= 0:
            continue
        c = len(sizes)
        st = [i]
        comp[i] = c
        n = 0
        while st:
            j = st.pop()
            n += 1
            for k in nb[j]:
                if chit[k] and comp[k] < 0:
                    comp[k] = c
                    st.append(k)
        sizes.append(n)
    big = max(sizes) if sizes else 0
    cls_w = []
    for i in range(nw):
        p = pos[i]
        ax = abs(p.x)
        side = 1 if p.x >= 0 else -1
        if chit[i] and sizes[comp[i]] > 0.04 * big and (p.y > 6.0 or p.z < -6.0):
            cls_w.append("crest")
        elif p.z < -4.6 and p.y < 8.0 and ax > 7.0 and not chit[i]:
            cls_w.append("arm")
        elif p.y < 6.0 and ax > 6.8:
            best = min("FMH", key=lambda k: (p.z - (FEET[k][1] + HIPS[k][2]) * 0.5) ** 2)
            cls_w.append("leg%s%s" % (best, "L" if side > 0 else "R"))
        elif p.z < -7.5 and p.y < 6.5 and ax < 6.0 and not chit[i]:
            cls_w.append("face")
        else:
            cls_w.append("shard" if chit[i] else "body")
    # (the crest is Meshy's overlapping plates: tan bits caught inside it - flesh showing between
    # plates - go with it, or they'd tear off it when it moves: islands of anything else wholly
    # ringed by crest, and any vertex most of whose neighbours are crest)
    for _ in range(3):
        flip = [j for j in range(nw) if cls_w[j] != "crest" and nb[j] and sum(1 for k in nb[j] if cls_w[k] == "crest") >= 0.7 * len(nb[j])]
        for j in flip:
            cls_w[j] = "crest"
    seen = [False] * nw
    for i in range(nw):
        if cls_w[i] == "crest" or seen[i]:
            continue
        st = [i]
        seen[i] = True
        isl = []
        rim = 0
        while st:
            j = st.pop()
            isl.append(j)
            for k in nb[j]:
                if cls_w[k] == "crest":
                    rim += 1
                    continue
                if not seen[k]:
                    seen[k] = True
                    st.append(k)
        # (only an island the crest rings: a loose shell of body with no crest round it stays body)
        if rim > 0 and len(isl) < 0.01 * nw:
            for j in isl:
                cls_w[j] = "crest"
    out = [cls_w[of[i]] for i in range(len(me.vertices))]
    counts = {}
    for c in out:
        counts[c] = counts.get(c, 0) + 1
    print("CLASSES", sorted(counts.items()))
    return out, of, nb


def weights(me, cls, of, nb, arm):
    """Skin weights: the crest rigid on its bone, a leg on its own three bones (by distance down its
    column) blending into its girdle's spine bone at the hip, the forelimbs on the chest, the face on
    the head and jaw, the rest on the spine (pelvis .. chest, the tail) by distance; smoothed over
    the welded surface, never across the crest's or a leg's edge."""
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones if b.use_deform}
    sig = {"pelvis": 6.0, "tail1": 3.0, "tail2": 2.4, "spine1": 6.0, "chest": 5.5, "neck": 3.0, "head": 2.6, "jaw": 2.0,
           "upper": 2.4, "lower": 1.9, "foot": 1.6}
    nw = len(nb)
    pos = [None] * nw
    wcls = [None] * nw
    for i, v in enumerate(me.vertices):
        pos[of[i]] = v.co.copy()
        wcls[of[i]] = cls[i]

    def by_dist(p, names):
        ws = {}
        for n in names:
            a, b = bones[n]
            d = D2._seg_dist(p, a, b)
            ws[n] = 1.0 / (0.02 + (d / sig[D2._base(n)]) ** 4)
        return ws

    W = []
    fixed = [False] * nw
    for j in range(nw):
        c = wcls[j]
        p = pos[j]
        if c == "crest":
            W.append({"crest": 1.0})
            fixed[j] = True
        elif c.startswith("leg"):
            key, sn = c[3], c[4]
            ws = by_dist(p, ["upper%s.%s" % (key, sn), "lower%s.%s" % (key, sn), "foot%s.%s" % (key, sn)])
            par = D2.LEGDEF[key]["parent"]
            k = D2.sstep(4.5, 6.0, p.z)  # (Blender z: height - the leg's root blends into its girdle's spine bone)
            if k > 0.0:
                ws[par] = ws.get(par, 0.0) + sum(ws.values()) * k * 2.0
            W.append(ws)
        elif c == "arm":
            W.append({"chest": 1.0})
        elif c == "face":
            W.append(by_dist(p, ["head", "jaw", "neck"]))
        else:
            names = ["pelvis", "spine1", "chest", "neck"] + (["tail1", "tail2"] if p.y > 13.0 else [])  # (Blender y: length)
            W.append(by_dist(p, names))
    for _ in range(4):
        W2 = []
        for j in range(nw):
            if fixed[j]:
                W2.append(W[j])
                continue
            tot = sum(W[j].values()) or 1.0
            acc = {n: w / tot * 0.5 for n, w in W[j].items()}
            ns = [k for k in nb[j] if not (wcls[k] == "crest" or wcls[k].startswith("leg") != wcls[j].startswith("leg"))]
            for k in ns:
                tk = sum(W[k].values()) or 1.0
                for n, w in W[k].items():
                    acc[n] = acc.get(n, 0.0) + 0.5 * w / tk / len(ns)
            if not ns:
                acc = {n: w / tot for n, w in W[j].items()}
            W2.append(acc)
        W = W2
    out = []
    for i in range(len(me.vertices)):
        ws = W[of[i]]
        top = sorted(ws.items(), key=lambda t: -t[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        out.append([(n, w / tot) for n, w in top if w / tot > 0.01])
    return out


def make_object(me, col, vc):
    """The mesh as the game's: Col, vcflag, part / surf / grp (filled by finish_object)."""
    ob = bpy.data.objects.new("Destroyer", me)
    bpy.context.scene.collection.objects.link(ob)
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", [c for cc in col for c in cc])
    fa = me.attributes.new("vcflag", 'FLOAT', 'POINT')
    fa.data.foreach_set("value", vc)
    for nm, tp in (("part", 'FLOAT'), ("surf", 'FLOAT'), ("grp", 'INT')):
        me.attributes.new(nm, tp, 'POINT')
    return ob


def finish_object(ob, cls, w, arm):
    me = ob.data
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    vg = {}
    parts, surfs, grps = [], [], []
    for i in range(len(me.vertices)):
        for name, wt in w[i]:
            if name not in vg:
                vg[name] = ob.vertex_groups.new(name=name)
            vg[name].add([i], wt, 'REPLACE')
        c = cls[i]
        if c.startswith("leg"):
            key, sn = c[3], c[4]
            parts.append(2.0 if key == "H" else 1.0)
            surfs.append(float(SURF_ROCK))
            grps.append(D_LEG + D2.LEGDEF[key]["pair"] * 2 + (1 if sn == "L" else 0))
        else:
            parts.append(0.0)
            surfs.append(float({"crest": SURF_CHITIN, "shard": SURF_RIDGE, "face": SURF_SKIN}.get(c, SURF_ROCK)))
            grps.append({"crest": D_FRILL, "shard": D_SPINE, "face": D_FACES}.get(c, D_BODY))
    me.attributes["part"].data.foreach_set("value", parts)
    me.attributes["surf"].data.foreach_set("value", surfs)
    me.attributes["grp"].data.foreach_set("value", grps)
    counts = {}
    for g in grps:
        counts[g] = counts.get(g, 0) + 1
    print("GROUPS", sorted(counts.items()))


def build(tris=TRIS):
    bpy.ops.wm.open_mainfile(filepath=SRC_BLEND)
    for o in list(bpy.context.scene.objects):
        if o.name != "MeshySrc":
            bpy.data.objects.remove(o)
    src = bpy.data.objects["MeshySrc"]
    G3.SRC_TEX = SRC_TEX
    G3.TEX_PNG = TEX_PNG
    G3.warm_source = lambda s: None  # (Meshy's own material as it came: its albedo baked down as it is)
    big = _skin(_without_small_shells(src))
    protect(big)
    me = G3.decimate(big, tris)
    bpy.data.objects.remove(big)
    _drop_crumbs(me)
    col = source_vcols(me, src)
    vc = [0.0] * len(me.vertices)
    me, col, vc, vuv = G3.unwrap_split(me, col, vc)
    me.name = "Destroyer"
    for p in me.polygons:
        p.use_smooth = True  # (the game's normals are the vertices' own, smooth: the reviews the same)
    setup_d2()
    arm = D2.build_armature()
    ob = make_object(me, col, vc)
    img = G3.bake_texture(ob, src)
    G3.vcol_from_texture(ob, img)
    cls, of, nb = classify(me)
    w = weights(me, cls, of, nb, arm)
    finish_object(ob, cls, w, arm)
    ob.data.materials.clear()
    ob.data.materials.append(G3.preview_material(img))
    bpy.data.objects.remove(src)
    bpy.data.orphans_purge(do_recursive=True)
    print("MESH verts %d tris %d" % (len(me.vertices), sum(len(p.vertices) - 2 for p in me.polygons)))
    D2.author_actions(arm)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND)


# --- the bake, the LODs, the far stand-in -----------------------------------------------------------
LODS = [(2400, 95.0), (900, 190.0), (650, 330.0)]
LOD_VOXEL = 0.6  # (m: the far LODs' tunnel-closing pass)
FAR_TRIS = 280


def lod_class(grp):
    """What moves apart (G3._qem_chain never collapses across it): each leg, the rest (the crest is one
    skin with the body since the remesh: held apart, its long rim stalled the chain at ~1500)."""
    if grp >= D_LEG:
        return grp
    return 0


def find():
    return bpy.data.objects["DestroyerRig"], bpy.data.objects["Destroyer"]


def lod_lists(ob, lods=None, cls_fn=None):
    """The LODs as index lists over the mesh's own vertices (the VAT animates them unchanged). The
    first from G3._qem_chain (half-edge collapses: exact, its texture clean); the far ones - past the
    texture's fade (tex_fade 150-190 m: vertex colours only there, so no UV island matters) - from
    Blender's collapse on the welded shell with every corner snapped back onto the nearest of the
    mesh's vertices of its own moving piece (the chain stalls on this fused skin at ~1300-1500)."""
    lods = lods or LODS
    G3.lod_class = cls_fn or lod_class
    out = G3._qem_chain(ob, [lods[0][0]])
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    cls = [G3.lod_class(g) for g in grp]
    trees = {}
    for c in set(cls):
        idx = [i for i in range(len(me.vertices)) if cls[i] == c]
        t = KDTree(len(idx))
        for i in idx:
            t.insert(me.vertices[i].co, i)
        t.balance()
        trees[c] = t
    allt = KDTree(len(me.vertices))
    for i, v in enumerate(me.vertices):
        allt.insert(v.co, i)
    allt.balance()
    for tris, dist in lods[1:]:
        # (a coarse voxel pass first closes the skin's ~110 small tunnels - the gaps between crest
        # plates, the tendrils' loops: no collapse ever closes one, they held it at ~1300)
        dec = G3._decimated(ob, tris, voxel=LOD_VOXEL, push=True)
        dec.calc_loop_triangles()
        lst = []
        for lt in dec.loop_triangles:
            pts = [dec.vertices[k].co for k in lt.vertices]
            # (the triangle's piece: its middle's nearest vertex's; each corner onto that piece's nearest)
            c = cls[allt.find((pts[0] + pts[1] + pts[2]) / 3.0)[1]]
            ids = [trees[c].find(q)[1] for q in pts]
            if len(set(ids)) == 3:
                lst.extend(ids)
        bpy.data.meshes.remove(dec)
        out.append(lst)
    return out


def bake(pack_dir):
    arm, ob = find()
    # (the crest and the shards marked chitin in the colour's alpha (0.5: the swarm shader's oily
    # sheen and its chitin detail; d_tex keeps v2's painted spots off them - the texture has its own))
    grp = [d.value for d in ob.data.attributes["grp"].data]
    ca = ob.data.color_attributes["Col"]
    for i, g in enumerate(grp):
        c = ca.data[i].color
        ca.data[i].color = (c[0], c[1], c[2], 0.5 if g in (D_FRILL, D_SPINE) else 1.0)
    lists = lod_lists(ob)
    for (t, d), idx in zip(LODS, lists):
        print("LOD %d tris (asked %d) at %.0f m" % (len(idx) // 3, t, d))
    feet = {k: [D2.GAIT[k]["plants"][f] for f in D2.LEGS] for k in D2.GAIT}
    duty = {k: D2.GAIT[k]["duty"] for k in D2.GAIT}
    info = vatlib.bake_vat(arm, ob, D2.cycles_for_bake(), pack_dir,
                           {"stride": D2.STRIDE, "feet": feet, "duty": duty, "windup_t": D2.WINDUP_T, "death_t": D2.DEATH_T,
                            "feet_order": D2.LEGS, "feet_note": "F front, M middle, H hind pair; L the creature's left (+x)",
                            "mouth": list(MOUTH)},
                           mesh_extra={"custom0": G3.custom0(ob), "lod_lists": lists})
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)


def far(pack_dir):
    arm, ob = find()
    G3.FAR_TRIS = FAR_TRIS
    G3.SURF_HUMAN = SURF_PLAIN
    G3.far_pack(ob, pack_dir)


def render_parts(out_dir):
    """The classes in flat colours (crest, each leg, forelimbs, face, shards, body), four views."""
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    pal = {D_BODY: (0.75, 0.68, 0.5), D_FRILL: (0.2, 0.7, 0.55), D_SPINE: (0.1, 0.3, 0.2), D_FACES: (0.95, 0.3, 0.3)}
    lp = [(0.9, 0.2, 0.2), (0.9, 0.5, 0.2), (0.2, 0.3, 0.95), (0.3, 0.6, 0.95), (0.8, 0.2, 0.8), (0.95, 0.5, 0.9)]
    ca = me.color_attributes["Col"]
    for i, g in enumerate(grp):
        c = lp[g - D_LEG] if g >= D_LEG else pal.get(g, (1, 1, 1))
        ca.data[i].color = (c[0], c[1], c[2], 1.0)
    ob.data.materials.clear()
    ob.data.materials.append(vatlib.vertex_colour_material())
    cam = vatlib.setup_render((900, 700))
    os.makedirs(out_dir, exist_ok=True)
    tgt = G(0, 7.0, 0.0)
    for name, eye in (("front", G(0, 8, -70)), ("side", G(-70, 8, 0)), ("tq", G(-45, 22, -48)), ("below", G(-8, -40, -20))):
        vatlib.look_at(cam, eye, tgt, 38)
        vatlib.render_still(os.path.join(out_dir, "parts_%s.png" % name))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "build"
    if cmd == "prep":
        prep()
    elif cmd == "srcrender":
        src_render(argv[1])
    elif cmd == "v3render":
        setup_d2()
        v3_render(argv[1])
    elif cmd == "build":
        build(int(argv[argv.index("--tris") + 1]) if "--tris" in argv else TRIS)
        setup_d2()
        if "--bake" in argv:
            bake(argv[argv.index("--bake") + 1])
        if "--far" in argv:
            far(argv[argv.index("--far") + 1])
    else:
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        setup_d2()
        if cmd == "bake":
            bake(argv[1])
        elif cmd == "far":
            far(argv[1])
        elif cmd == "parts":
            render_parts(argv[1])
        elif cmd == "render":
            D2.render(argv[1], argv[2].split(",") if len(argv) > 2 else None)


if __name__ == "__main__":
    main()
