"""The Grappler-class BETA v3 (2026-10-15): the Meshy 'Crustacean Nightmare' the Developer made
(models-inbox/grappler; "start a new grappler model (to be the default if it goes well), and try to
copy the meshy one, using blender ... OR mod the meshy one down to managable triangles"), cut down
here to a game budget, recoloured from its own texture into vertex colours, and put on the
Grappler v2 skeleton and cycles (tools/blender/grappler_v2.py: the same bones, parts, corpse
groups and timings, so it is a drop-in for the swarm's Grappler VAT) with the joints moved to
where this body has them. Baked to a VAT the same way (docs/art/beta/vat_pipeline.md).

  blender -b --python tools/blender/grappler_v3.py -- build [--tris N] [--bake <pack>] [--render <dir> [cycles]]
  blender -b --python tools/blender/grappler_v3.py -- render <dir> [cycle,cycle|none|parts]
  blender -b --python tools/blender/grappler_v3.py -- bake <pack>      (its LODs in it: LODS, lod_lists)
  blender -b --python tools/blender/grappler_v3.py -- far <pack>       (the far stand-in: a static pack)
  blender -b --python tools/blender/grappler_v3.py -- cap              (close the pincers' open rims on the saved .blend: cap_holes, orient_seen, skin_caps)
  blender -b --python tools/blender/grappler_v3.py -- freelegs [<pack>] (the pincers cut free of the front legs: free_legs, then cap; then bake)
  blender -b --python tools/blender/grappler_v3.py -- capskin [<pack>] (the caps alone onto the shoulder plates' grey: skin_caps; then bake)

The .blend lands in docs/art/beta/blender/grappler_v3.blend. The source FBX + texture stay in
models-inbox/grappler (git-ignored); tools/blender/grappler_v3_prep.py renders the measuring views.

The thing (Godot metres, front -z, 16.7 m to the head's crown): a hunched pale body of cream
bone-and-muscle masses, black horn cones and pale black-tipped rods off the shoulders; a thick
ribbed neck rising from the rear-middle to a bald pale head with a grin of yellow human teeth,
facing forward; two long black chitin pincers (asymmetric, as Meshy made them: the -x one a broad
crescent sweeping in to cross the middle, the +x one a long blade ending low in front) on short
dark arms off the chest; four pillar legs on black hoof caps; a pale tusk hanging under the belly.

Mesh: the Meshy surface decimated (DECIMATE collapse; the head and face kept denser), one Godot
vertex per Blender vertex, smooth. Col: the Meshy albedo averaged over the patch of the source
surface each kept vertex stands for (sRGB as the game's COLOR); part / surf / grp worked out from
where each vertex is and its colour (the pincers: the black within reach of their spines; the
hooves: the black at the feet; teeth: the yellow; ...), weights from the v3 joints, smoothed over
the mesh (the pincers and hooves rigid: they break off / plant whole).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.kdtree import KDTree
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G, rot_about, euler3, two_bone_ik  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v3.blend")
V2_BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v2.blend")
TANK_BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "tank_v2.blend")
SRC_DIR = os.path.join(ROOT, "models-inbox", "grappler", "unzipped", "Meshy_AI_Crustacean_Nightmare_1015155036_texture_fbx")
SRC_FBX = os.path.join(SRC_DIR, "Meshy_AI_Crustacean_Nightmare_1015155036_texture.fbx")
SRC_TEX = os.path.join(SRC_DIR, "Meshy_AI_Crustacean_Nightmare_1015155036_texture.png")

SURF_CHITIN, SURF_SKIN, SURF_RIDGE, SURF_ROCK, SURF_PLAIN, SURF_TOOTH, SURF_GUM, SURF_LIP, SURF_HUMAN = range(9)

# Corpse damage groups (BetaMeshes.GV_*), as v2's.
GV_BODY, GV_PLATES, GV_FACE, GV_SPIKES, GV_STALK, GV_BULB, GV_OVI, GV_ARM_L, GV_ARM_R = 1, 2, 3, 4, 5, 6, 7, 8, 9
GV_LEG = 10  # + (0 front, 1 rear) + (0 -x, 2 +x)
GV_CLUB_L, GV_CLUB_R = 20, 21

# --- the source, into the game's frame (as grappler_v3_prep.py) -------------------------------
HEIGHT = 16.7  # (v2's crown in idle)
YAW = 13.5  # (deg about Blender Z: Meshy made it turned; this is its most mirror-symmetric yaw)
MIRROR_X = 0.25
TRIS = 15000  # (2026-11-14, the Developer: "try a less brutal decimation. It looks a bit too scuffed": was 7600; 8000 put it just over 8192 vertices with the seams: a third VAT row a frame, +50 % texture)  # (the full LOD; the VAT import's LODs below it: --lods)

# --- the skeleton's joints (Godot metres), measured off the source (grappler_v3_prep.py renders,
# height slices) -----------------------------------------------------------------------------------
PIV_BODY = (0.0, 6.8, 3.0)
PIV_CHEST = (0.0, 7.4, -0.5)
MAW_HINGE = (0.0, 7.4, -3.6)
LIFT = 0.0  # (v2 authored its body low and stretched it; v3 is measured where it stands)
STALK = [(0.0, 9.6, 6.6), (0.0, 11.2, 6.2), (0.0, 12.6, 5.3), (0.0, 13.6, 4.4)]
BULB_C = (0.0, 15.1, 3.4)
MOUTH = (0.5, 13.8, 1.9)  # (the grin's middle: a little to +x, as Meshy made it)
BULB_JAW = (0.5, 13.85, 2.9)
OVI = [(0.0, 4.6, 1.2), (-0.3, 3.4, -0.6), (0.4, 2.6, -2.5), (1.2, 1.9, -4.1)]
SHOULDER = (3.6, 6.9, -2.2)  # (x: +-)
WRIST = {-1: (-6.4, 6.4, -1.6), 1: (6.2, 6.4, -1.4)}
# the pincers' spines (the -x one, the +x one: Meshy made them different), wrist end first
CLAW = {-1: [(-9.4, 6.4, -0.6), (-7.6, 5.7, -3.8), (-4.8, 4.9, -6.0), (-1.4, 4.4, -7.8), (2.6, 4.3, -8.6)],
        1: [(8.8, 6.1, 1.4), (8.5, 5.1, -2.0), (7.6, 4.0, -4.6), (5.9, 2.8, -7.5), (4.1, 1.9, -10.0)]}
CLAW_REACH = 3.3  # (m from a spine: the black within it is the pincer)
LEGDEF = {  # hip, knee hint, foot (hoof's bottom middle), outward-positive: x * s puts them on
    # side s (-1: the "L" legs at -x, as the pincers; v2's table was written negative, so its "L"
    # legs stand at +x - not carried over)
    # (Meshy's legs stand near straight; the knees are set out from them so the bones have ~10-18 %
    # slack: a foot moved out or down (the gait, the death sprawl) stays on its leg)
    "F": {"H": (5.0, 5.9, -0.6), "K": (7.6, 3.5, -1.0), "F": (7.15, 0.0, -1.5), "pole": (1.0, 0.4, 0.0)},
    "B": {"H": (6.0, 6.9, 7.3), "K": (7.4, 4.1, 7.9), "F": (6.3, 0.0, 8.9), "pole": (1.0, 0.2, 0.6)},
}
HOOF_H = 1.6
# The head and the proboscis in the cycles (Poser.pose; not the death): the neck tilted back (rad), its
# nodding and sway scaled, the ovipositor (the "proboscis" under the belly) held still with the body.
STALK_UP = 0.2
STALK_PITCH_K = 0.15
STALK_ROLL_K = 0.7
OVI_MOVE = 0.0
LEGS = ["FL", "FR", "BL", "BR"]  # (L: -x, R: +x)


def V(t):
    return G(*t)


def wz(z):
    return z


def uwz(z):
    return z


def body_pt(co):
    return co.copy()


def VL(t):
    return G(*t)


def VF(t):
    return G(*t)


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def sstep(a, b, x):
    if a == b:
        return 1.0 if x >= b else 0.0
    return smooth((x - a) / (b - a))


def bump(u, c, w):
    d = (u - c + 0.5) % 1.0 - 0.5
    if abs(d) >= w:
        return 0.0
    return 0.5 + 0.5 * math.cos(math.pi * d / w)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[k] + (b[k] - a[k]) * t for k in range(3))


def mirror_x(t, s):
    return (t[0] * s, t[1], t[2])


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def _seg_t(p, a, b):
    ab = b - a
    return max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))


def _poly_dist(p, pts):
    return min(_seg_dist(p, pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def club_path(s):
    """The pincer's spine (Blender vectors, wrist end first) and rough half-sizes (across, up) along
    it (v2's interface: the bone's tail, the ground clamp's fallback)."""
    pts = [V(p) for p in CLAW[s]]
    return pts, [1.4, 1.6, 1.4, 1.0, 0.4], [1.4, 1.6, 1.3, 0.9, 0.4]


# --- the source mesh ---------------------------------------------------------------------------

def load_source():
    """The Meshy FBX imported, transforms applied, stood in the game's frame (as the prep)."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.fbx(filepath=SRC_FBX)
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o not in before][0]
    ob.name = "MeshySrc"
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    n = len(me.vertices)
    co = [0.0] * (n * 3)
    me.vertices.foreach_get("co", co)
    xs, ys, zs = co[0::3], co[1::3], co[2::3]
    s = HEIGHT / (max(zs) - min(zs))
    off = Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, min(zs)))
    R = Matrix.Rotation(math.radians(YAW), 3, 'Z')
    for v in me.vertices:
        v.co = R @ ((v.co - off) * s)
    ys2 = [v.co.y for v in me.vertices]
    sh = Vector((MIRROR_X, (min(ys2) + max(ys2)) * 0.5, 0.0))
    for v in me.vertices:
        v.co -= sh
    me.update()
    return ob


def source_colours(src):
    """Each source vertex's albedo (sRGB 0..1), the texture sampled at its loops' UVs, averaged."""
    img = bpy.data.images.load(SRC_TEX, check_existing=True)
    W, H = img.size
    px = [0.0] * (W * H * 4)
    img.pixels.foreach_get(px)
    me = src.data
    uv = me.uv_layers.active.data
    nl = len(me.loops)
    luv = [0.0] * (nl * 2)
    uv.foreach_get("uv", luv)
    lv = [0] * nl
    me.loops.foreach_get("vertex_index", lv)
    n = len(me.vertices)
    acc = [[0.0, 0.0, 0.0, 0] for _ in range(n)]
    for li in range(nl):
        u = luv[li * 2] % 1.0
        w = luv[li * 2 + 1] % 1.0
        x = min(W - 1, int(u * W))
        y = min(H - 1, int(w * H))
        k = (y * W + x) * 4
        a = acc[lv[li]]
        a[0] += px[k]
        a[1] += px[k + 1]
        a[2] += px[k + 2]
        a[3] += 1
    out = []
    # (Blender holds a PNG's pixels as stored: sRGB already, unless it was tagged linear)
    lin = img.colorspace_settings.name.lower().startswith("linear") or img.is_float
    for a in acc:
        c = a[3] or 1
        r, g, b = a[0] / c, a[1] / c, a[2] / c
        if lin:
            r, g, b = (max(0.0, t) ** (1 / 2.2) for t in (r, g, b))
        out.append((r, g, b))
    return out


def protect_weights(src, src_col):
    """A vertex group steering the decimate (weight 0: never collapsed, 1: freely): the head and
    face kept denser (the Meshy faces must not be decimated away: meshy-pipeline), and so are the
    source's colour edges (hoof rims, the pincers' edges, spike tips, the teeth, the darker
    seams), so they stay crisp in the vertex colours instead of smearing over a big triangle."""
    vg = src.vertex_groups.new(name="keep")
    bc = V(BULB_C)
    mc = V(MOUTH)
    me = src.data
    n = len(me.vertices)
    L = [lum(c) for c in src_col]
    edge = [0.0] * n
    ev = [0] * (len(me.edges) * 2)
    me.edges.foreach_get("vertices", ev)
    for k in range(0, len(ev), 2):
        a, b = ev[k], ev[k + 1]
        d = abs(L[a] - L[b])
        if d > edge[a]:
            edge[a] = d
        if d > edge[b]:
            edge[b] = d
    for v in me.vertices:
        p = v.co
        d = Vector(((p.x - bc.x) / 2.4, (p.y - bc.y) / 3.0, (p.z - bc.z) / 2.6)).length
        k = 1.0 - sstep(0.8, 1.15, d)
        k = max(k, 1.0 - sstep(0.6, 1.4, (p - mc).length))
        k = max(k, 0.85 * sstep(0.04, 0.2, edge[v.index]))
        # (the thin black tendrils across the chest's front: shredded into shards at the rest's
        # density)
        if is_dark(src_col[v.index]) and in_tendrils(p):
            k = max(k, 0.97)
        w = 1.0 - 0.96 * k
        # (the grin itself: densest of all, Meshy's own teeth - not 0: never-collapsed, it alone takes ~3400 vertices)
        m = Vector(((p.x - mc.x) / 1.5, (p.y - mc.y) / 0.6, (p.z - mc.z) / 0.8)).length
        if m < 1.0:
            w = min(w, 0.015)
        vg.add([v.index], w, 'REPLACE')
    return vg


def decimate(src, tris):
    ob = bpy.data.objects.new("dec", src.data.copy())
    bpy.context.scene.collection.objects.link(ob)
    for g in src.vertex_groups:
        ob.vertex_groups.new(name=g.name)
    # (the copy keeps the vertex group data on the mesh: just the names were needed)
    n0 = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    dm = ob.modifiers.new("dec", 'DECIMATE')
    dm.decimate_type = 'COLLAPSE'
    dm.ratio = min(1.0, tris / max(n0, 1))
    dm.use_collapse_triangulate = True
    dm.vertex_group = "keep"
    dm.vertex_group_factor = 20.0
    dm.invert_vertex_group = False
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    # (one shell: weld anything the collapse left a hair apart, drop loose bits)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    # (no beautify_fill: tried 2026-10-15, its edge flips crumpled the curved masses into lumps)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    print("DECIMATE %d -> %d tris, %d verts" % (n0, sum(len(p.vertices) - 2 for p in me.polygons), len(me.vertices)))
    return me


def low_colours(me, src, src_col):
    """Each kept vertex's two colours: the mean albedo of the dark and of the light source vertices
    nearest to it (its patch of the source surface: every source vertex votes for its nearest kept
    vertex, dark and light votes apart), and each face's class (dark / light: the source's colour
    at its middle). split_colours() then gives every face one class, so a black / cream border
    stays a hard edge instead of a grey smear over a big triangle."""
    kd = KDTree(len(me.vertices))
    for v in me.vertices:
        kd.insert(v.co, v.index)
    kd.balance()
    acc = [[[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]] for _ in me.vertices]
    for v in src.data.vertices:
        _, i, _ = kd.find(v.co)
        c = src_col[v.index]
        a = acc[i][1 if is_dark(c) else 0]
        a[0] += c[0]
        a[1] += c[1]
        a[2] += c[2]
        a[3] += 1.0
    kd2 = KDTree(len(src.data.vertices))
    for v in src.data.vertices:
        kd2.insert(v.co, v.index)
    kd2.balance()
    vcol = []
    for i, pair in enumerate(acc):
        cs = []
        for a in pair:
            cs.append((a[0] / a[3], a[1] / a[3], a[2] / a[3]) if a[3] > 0 else None)
        near = src_col[kd2.find(me.vertices[i].co)[1]]
        if cs[0] is None and cs[1] is None:
            cs = [None if is_dark(near) else near, near if is_dark(near) else None]
        vcol.append({"light": cs[0], "dark": cs[1], "major": 1 if pair[1][3] > pair[0][3] else 0})
    fcls = []
    for f in me.polygons:
        # (the middle and three points toward its corners: the class most of them fall in)
        c = f.center
        pts = [c] + [c.lerp(me.vertices[v].co, 0.6) for v in f.vertices[:3]]
        dk = sum(1 for q in pts if is_dark(src_col[kd2.find(q)[1]]))
        if dk * 2 > len(pts) and not allowed_dark(c):
            fcls.append(2)  # (a black fleck on the pale body: cream - see allowed_dark; split_colours)
        elif in_tendrils(c):
            fcls.append(-1)  # (the chest's thin tendrils: a hard split saws them into shards; blended)
        else:
            fcls.append(1 if dk * 2 > len(pts) else 0)
    # (a lone triangle of the other colour, or a sawtooth along a border: a face whose edge
    # neighbours are mostly of the other class takes theirs - twice)
    fnb = [[] for _ in me.polygons]
    owner = {}
    for f in me.polygons:
        for ek in f.edge_keys:
            owner.setdefault(ek, []).append(f.index)
    for fs in owner.values():
        for a in fs:
            for b in fs:
                if a != b:
                    fnb[a].append(b)
    for _ in range(2):
        new = list(fcls)
        for i, c in enumerate(fcls):
            if c < 0 or c == 2:
                continue  # (blended tendrils, painted-over flecks: as they are)
            ns = [min(fcls[j], 1) if fcls[j] != 2 else 0 for j in fnb[i] if fcls[j] >= 0]
            if len(ns) >= 2 and sum(1 for n in ns if n != c) * 3 > len(ns) * 2:
                new[i] = 1 - c
        fcls = new
    return vcol, fcls


def split_colours(me, vcol, fcls):
    """A new mesh where each face has one colour class: a vertex whose faces are of both classes is
    doubled (one copy per class, at the same place: they animate together, their weights are
    worked out from the same position). Returns the mesh and each vertex's colour."""
    keyidx = {}
    verts = []
    cols = []
    faces = []
    for f, cls in zip(me.polygons, fcls):
        ids = []
        for v in f.vertices:
            k = (v, cls)
            if k not in keyidx:
                vc = vcol[v]
                if cls == -1:
                    c = vc["dark"] if vc["major"] == 1 and vc["dark"] else vc["light"] or vc["dark"]
                    if vc["dark"] and vc["light"]:
                        c = mix(vc["light"], vc["dark"], 0.65 if vc["major"] == 1 else 0.35)
                    keyidx[k] = len(verts)
                    verts.append(me.vertices[v].co.copy())
                    cols.append(c)
                    ids.append(keyidx[k])
                    continue
                if cls == 2:
                    # (a fleck painted over: the vertex's own light colour if it's the cream, else
                    # the body's - Meshy's lighter samples among black are grey-blue)
                    lt = vc["light"]
                    c = lt if lt is not None and lum(lt) > 0.6 else PALE
                    keyidx[k] = len(verts)
                    verts.append(me.vertices[v].co.copy())
                    cols.append(c)
                    ids.append(keyidx[k])
                    continue
                c = vc["dark"] if cls == 1 else vc["light"]
                if c is None:
                    # (no source vote of that class near it: the other's, darkened or lightened)
                    o = vc["light"] if cls == 1 else vc["dark"]
                    c = tuple(x * 0.25 for x in o) if cls == 1 else PALE  # (a fleck turned cream: the body's own)
                keyidx[k] = len(verts)
                verts.append(me.vertices[v].co.copy())
                cols.append(c)
            ids.append(keyidx[k])
        faces.append(ids)
    out = bpy.data.meshes.new("Grappler")
    out.from_pydata([tuple(v) for v in verts], [], faces)
    out.validate()
    assert len(out.vertices) == len(verts)
    # (no recalc_face_normals here: the faces keep the welded shell's outward winding - recomputed
    # per split piece, open pieces came out inside-out and the game, culling back faces, showed
    # their insides as black shards)
    print("SPLIT %d -> %d verts (hard colour edges)" % (len(me.vertices), len(verts)))
    return out, cols


def grin_box(src, src_col):
    """Meshy's grin, measured: the yellow teeth's extent (Godot x0 x1 y0 y1) and their mean colour,
    and its red lips' mean colour."""
    ys, rs = [], []
    for v in src.data.vertices:
        c = src_col[v.index]
        if (v.co - V(MOUTH)).length < 2.2:
            if is_yellow(c):
                ys.append((v.co.x, v.co.z, c))
            elif is_red(c):
                rs.append(c)
    if len(ys) < 20:
        return None
    xs = sorted(t[0] for t in ys)
    hs = sorted(t[1] for t in ys)
    k = len(xs) // 50
    mean = lambda cs: tuple(sum(c[j] for c in cs) / len(cs) for j in range(3))
    return {"x0": xs[k], "x1": xs[-1 - k], "y0": hs[k], "y1": hs[-1 - k], "tooth": mean([t[2] for t in ys]),
            "lip": mean(rs) if rs else (0.75, 0.2, 0.25)}


def add_grin(me, cols, box):
    """The grin built crisp on the decimated head (its teeth don't survive the decimate as
    colours): a dark slot, two rows of square yellow teeth (the upper on the head, the lower on
    the jaw), red lips above and below; each piece sat just proud of the head's front, following
    its curve. Returns the new vertices' indices."""
    bvh = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons])
    out = Vector((0, -1, 0))  # (Blender -Y: its front)

    zcache = {}

    def front(x):
        # (one depth per column, from the head's front at the grin's middle: each tooth flat,
        # the row following the head's curve across)
        k = round(x, 3)
        if k not in zcache:
            hs = [bvh.ray_cast(G(x, y, -30.0), Vector((0, 1, 0)), 60.0)[0] for y in (y0, (y0 + y1) * 0.5, y1)]
            zs = [h.y for h in hs if h is not None]
            zcache[k] = min(zs) if zs else V(MOUTH).y
        return zcache[k]

    def at(x, y, proud):
        return Vector((x, front(x) - proud, y))

    def on(x, y, sink):
        # (a point ON the head at its own x, y, `sink` m into it: the lips' outer edges and the
        # corners hug the surface - placed at the column's depth they stood off the head where it
        # curves back, and from the side the lip came away at the corner: art-inbox/grappler/lips.png)
        h = bvh.ray_cast(G(x, y, -30.0), Vector((0, 1, 0)), 60.0)[0]
        z = h.y if h is not None else front(x)
        return Vector((x, z + sink, y))

    x0, x1, y0, y1 = box["x0"], box["x1"], box["y0"], box["y1"]
    bm = bmesh.new()
    bm.from_mesh(me)
    cl = bm.verts.layers.float_color.new("tmpcol")
    base = len(bm.verts)
    new_cols = []

    def quad(pts, col):
        cs = col if isinstance(col, list) else [col] * 4
        vs = [bm.verts.new(p) for p in pts]
        f = bm.faces.new(vs)
        f.normal_update()
        if f.normal.dot(out) < 0:
            f.normal_flip()
        for c4 in cs:
            new_cols.append(c4)
        f.smooth = True

    x0, x1, y0, y1 = box["x0"], box["x1"], box["y0"], box["y1"]
    xm = (x0 + x1) * 0.5
    hw = (x1 - x0) * 0.5

    def arch(x):
        # (the opening taller in the middle, pinched at the corners)
        u = (x - xm) / hw
        return y0 + 0.07 * u * u, y1 - 0.1 * u * u

    n = 10
    xs = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
    slot = (0.12, 0.03, 0.035)
    # (the Developer 2026-10-15: the lips "look a bit clownish" - Meshy's hot pink and bright yellow:
    # a muted flesh lip, darker and wetter where it meets the teeth, paling into the skin outside;
    # aged, stained ivory teeth)
    lip = mix(box["lip"], (0.6, 0.38, 0.36), 0.65)
    lip_in = mix(lip, (0.3, 0.09, 0.1), 0.45)
    lip_out = mix(lip, PALE, 0.4)
    tooth = mix(box["tooth"], (0.76, 0.68, 0.5), 0.6)
    for i in range(n):
        a, b = xs[i], xs[i + 1]
        (la0, la1), (lb0, lb1) = arch(a), arch(b)
        ma, mb = (la0 + la1) * 0.5, (lb0 + lb1) * 0.5
        quad([at(a, la0 - 0.03, 0.01), at(b, lb0 - 0.03, 0.01), at(b, lb1 + 0.03, 0.01), at(a, la1 + 0.03, 0.01)], slot)
        gap = (b - a) * 0.09
        tc = mix(tooth, (0.52, 0.4, 0.25), 0.12 + 0.3 * (0.5 + 0.5 * math.sin(i * 2.9)))
        quad([at(a + gap, ma + 0.02, 0.035), at(b - gap, mb + 0.02, 0.035), at(b - gap, lb1 - 0.01, 0.035), at(a + gap, la1 - 0.01, 0.035)], tc)
        tc = mix(tooth, (0.52, 0.4, 0.25), 0.12 + 0.3 * (0.5 + 0.5 * math.sin(i * 1.7 + 1.0)))
        quad([at(a + gap, la0 + 0.01, 0.035), at(b - gap, lb0 + 0.01, 0.035), at(b - gap, mb - 0.02, 0.035), at(a + gap, ma - 0.02, 0.035)], tc)
        # the lips: a raised rim round the opening, thicker toward the corners
        ta = 0.08 + 0.05 * abs((a - xm) / hw)
        tb = 0.08 + 0.05 * abs((b - xm) / hw)
        quad([at(a, la1, 0.05), at(b, lb1, 0.05), on(b, lb1 + tb, 0.02), on(a, la1 + ta, 0.02)], [lip_in, lip_in, lip_out, lip_out])
        quad([on(a, la0 - ta, 0.02), on(b, lb0 - tb, 0.02), at(b, lb0, 0.05), at(a, la0, 0.05)], [lip_out, lip_out, lip_in, lip_in])
    # the corners: the lips closing round them, onto the cheek (inner edge at the teeth's depth, the
    # outer point sunk into the head), and a dark cheek wall behind each end of the slot so no gap
    # shows from the side
    for x, sg in ((x0, -1), (x1, 1)):
        l0, l1 = arch(x)
        e = x + sg * 0.16
        ym = (l0 + l1) * 0.5
        lo_t, hi_t = l0 - (0.08 + 0.05), l1 + (0.08 + 0.05)
        quad([at(x, lo_t, 0.03), on(e, ym - 0.04, 0.03), on(e, ym + 0.04, 0.03), at(x, hi_t, 0.03)], [lip_out, lip_out, lip_out, lip_out])
        quad([at(x, lo_t, 0.03), at(x, hi_t, 0.03), on(x, hi_t, 0.03), on(x, lo_t, 0.03)], [lip_out, lip_out, lip_out, lip_out])
        quad([at(x, l0 - 0.03, 0.01), at(x, l1 + 0.03, 0.01), on(x, l1 + 0.03, 0.04), on(x, l0 - 0.03, 0.04)], slot)
    bm.verts.layers.float_color.remove(cl)
    bm.to_mesh(me)
    bm.free()
    cols.extend(new_cols)
    print("GRIN x %.2f..%.2f y %.2f..%.2f: %d quads" % (x0, x1, y0, y1, n * 5 + 6))
    return list(range(base, base + len(new_cols)))


PALE = (0.86, 0.78, 0.74)  # (the body's cream, where a black fleck is painted over)


def allowed_dark(p):
    """Where v3 keeps Meshy's black (Blender vector): the pincers (their spines' reach, off the
    ground), their arms, the hooves, and up top the cones and the rods' tips. Anywhere else on the
    pale body the black is a small Meshy detail (a hook, a spur, a knee band, the chest's thin
    tendrils) that the cut-down mesh turns into jagged black flecks (the Developer 2026-10-15: "fix
    the flecks"): cream there."""
    gx, gy, gz = p.x, p.z, p.y
    if in_tendrils(p):
        return False  # (the chest's tendrils: inside the pincers' and arms' reach, but shards all the same)
    if 0.4 < gy < 8.9 and min(_poly_dist(p, [V(q) for q in CLAW[-1]]), _poly_dist(p, [V(q) for q in CLAW[1]])) < CLAW_REACH:
        return True
    sx = 1 if gx > 0 else -1
    if _seg_dist(p, V(mirror_x(SHOULDER, sx)), V(WRIST[sx])) < 1.6:
        return True
    if gy < HOOF_H + 0.3:
        return True
    return gy > 8.4


def in_tendrils(p):
    """The chest's front, where the thin black tendrils hang (Blender vector)."""
    if not (abs(p.x) < 6.0 and 4.8 < p.z < 8.4 and p.y < -1.5):
        return False
    return min(_poly_dist(p, [V(q) for q in CLAW[-1]]), _poly_dist(p, [V(q) for q in CLAW[1]])) > 1.6


def lum(c):
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def is_dark(c):
    return lum(c) < 0.3


def is_yellow(c):
    return c[0] > 0.55 and c[1] > 0.45 and c[2] < 0.42 and c[0] - c[2] > 0.3


def is_red(c):
    return c[0] > 0.5 and c[1] < 0.35 and c[2] < 0.4


def leg_joints(key, s):
    L = LEGDEF[key[0]]
    H = VF(mirror_x(L["H"], s))
    F = V(mirror_x(L["F"], s))
    K0 = V(mirror_x(L["K"], s))
    axis = (K0 - F).normalized()
    A = F + axis * HOOF_H  # (the hoof's top: the ankle)
    la = (K0 - H).length
    lb = (A - K0).length
    pole = V(mirror_x(L["pole"], s))
    K = two_bone_ik(H, A, la, lb, pole)
    return H, K, A, F, la, lb, pole


def classify(me, col):
    """Per vertex: (part, surf, grp, rigid bone or None, weight hints). Where it is and its colour."""
    n = len(me.vertices)
    part = [0.0] * n
    surf = [float(SURF_HUMAN)] * n
    grp = [GV_BODY] * n
    rigid = [None] * n
    claw = {s: [V(p) for p in CLAW[s]] for s in (-1, 1)}
    legs = {}
    for s, sn in ((-1, "L"), (1, "R")):
        for key in ("F", "B"):
            legs[key + sn] = (s, key) + leg_joints(key, s)
    stalk = [V(p) for p in STALK] + [V(BULB_C)]
    ovi = [V(p) for p in OVI]
    for i, v in enumerate(me.vertices):
        p = v.co
        gx, gy, gz = p.x, p.z, p.y
        c = col[i]
        dark = is_dark(c)
        if is_yellow(c):
            surf[i] = float(SURF_TOOTH)
        elif is_red(c):
            surf[i] = float(SURF_GUM)
        elif dark:
            surf[i] = float(SURF_CHITIN)
        # the pincers: the black within reach of a spine, off the ground, below the shoulder cones
        dl, dr = _poly_dist(p, claw[-1]), _poly_dist(p, claw[1])
        s = -1 if dl < dr else 1
        feet_far = min((p - lj[5]).length for lj in legs.values()) > 2.6
        if dark and min(dl, dr) < CLAW_REACH and 0.5 < gy < 8.9 and feet_far:
            rigid[i] = "club." + ("L" if s < 0 else "R")
            grp[i] = GV_CLUB_L if s < 0 else GV_CLUB_R
            part[i] = 3.0
            surf[i] = float(SURF_CHITIN)
            continue
        # the legs: near a leg's line, below its hip
        best = None
        for name, (ls, key, H, K, A, F, la, lb, pole) in legs.items():
            d = min(_seg_dist(p, H, K), _seg_dist(p, K, A), _seg_dist(p, A, F))
            if gy < (H.z + 0.3) and gx * ls > 1.5 and d < 2.2 and (best is None or d < best[0]):
                best = (d, name, ls, key, H, K, A, F)
        if best is not None and gy < best[4].z - 0.4 or (best is not None and best[0] < 1.3 and gy < best[4].z):
            d, name, ls, key, H, K, A, F = best
            grp[i] = GV_LEG + (0 if key == "F" else 1) + (2 if ls > 0 else 0)
            part[i] = 10.0 if key == "F" else 11.0
            if gy < HOOF_H + 0.15 and (p - F).length < 2.4:
                rigid[i] = "hoof." + name
                surf[i] = float(SURF_CHITIN)
            continue
        # the stalk and the head
        if gy > 9.0 and abs(gx) < 2.4 and gz > 0.4 and _poly_dist(p, stalk) < 2.7:
            if gy > 12.9 or (p - V(BULB_C)).length < 2.6:
                grp[i] = GV_BULB
            else:
                grp[i] = GV_STALK
            part[i] = 4.0
            continue
        # the ovipositor
        if gy < 4.8 and _poly_dist(p, ovi) < 1.25:
            grp[i] = GV_OVI
            part[i] = 5.0
            continue
        # the arms (whatever is left round the shoulder-wrist line)
        sx = 1 if gx > 0 else -1
        if _seg_dist(p, V(mirror_x(SHOULDER, sx)), V(WRIST[sx])) < 1.3 and abs(gx) > 2.6:
            grp[i] = GV_ARM_R if sx > 0 else GV_ARM_L
            part[i] = 2.0
            continue
        # the body: the cones and rods on top are spikes, the front face, the rest
        if dark and gy > 8.0:
            grp[i] = GV_SPIKES
        elif gz < -3.0 and gy > 4.8:
            grp[i] = GV_FACE
        elif gy > 8.2 and not dark:
            grp[i] = GV_PLATES
        part[i] = 1.0 if (gy > 6.8 or gz < -1.5) else 0.0
    # (the pincers' lighter flecks and rims, left out above by colour, are pincer too: grown over
    # the mesh from the black, along the pincer, away from its wrist - else they stay on the chest
    # and stretch into slivers when it swings)
    nb = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nb[a].append(b)
        nb[b].append(a)
    for _ in range(4):
        add = []
        for i, v in enumerate(me.vertices):
            if rigid[i] is not None or GV_LEG <= grp[i] <= GV_LEG + 3:
                continue
            cl = [rigid[j] for j in nb[i] if rigid[j] and rigid[j].startswith("club.")]
            if not cl:
                continue
            sn = max(set(cl), key=cl.count)
            sx = -1 if sn == "club.L" else 1
            p = v.co
            if _poly_dist(p, claw[sx]) < CLAW_REACH + 0.6 and (p - V(WRIST[sx])).length > 1.6 and 0.4 < p.z < 9.2 and \
                    min((p - lj[5]).length for lj in legs.values()) > 2.6:
                add.append((i, sn, sx))
        for i, sn, sx in add:
            rigid[i] = sn
            grp[i] = GV_CLUB_L if sx < 0 else GV_CLUB_R
            part[i] = 3.0
        if not add:
            break
    # (and split copies of one vertex all on the pincer when one is)
    same = {}
    for v in me.vertices:
        same.setdefault((round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)), []).append(v.index)
    for ids in same.values():
        r = [rigid[i] for i in ids if rigid[i] and rigid[i].startswith("club.")]
        if r:
            for i in ids:
                if rigid[i] is None and not (GV_LEG <= grp[i] <= GV_LEG + 3) and (me.vertices[i].co - V(WRIST[-1 if r[0] == "club.L" else 1])).length > 1.6:
                    rigid[i] = r[0]
                    grp[i] = GV_CLUB_L if r[0] == "club.L" else GV_CLUB_R
                    part[i] = 3.0
    return part, surf, grp, rigid


def build_armature():
    ad = bpy.data.armatures.new("GrapplerRig")
    ob = bpy.data.objects.new("GrapplerRig", ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones

    def bone(name, h, t, parent=None, deform=True):
        b = eb.new(name)
        b.head = h
        b.tail = t
        b.roll = 0.0
        b.use_connect = False
        b.use_deform = deform
        if parent:
            b.parent = eb[parent]
        return b

    bone("root", V((0, 0, 0)), V((0, 0, -3)), deform=False)
    bone("body", VL(PIV_BODY), VL((0, 6.8, -0.5)), "root")
    bone("chest", VL(PIV_CHEST), VL((0, 7.6, -3.8)), "body")
    bone("maw", VL(MAW_HINGE), VL((0, 5.8, -5.0)), "chest")
    bone("stalk1", VL(STALK[0]), VL(STALK[1]), "body")
    bone("stalk2", VL(STALK[1]), VL(STALK[2]), "stalk1")
    bone("stalk3", VL(STALK[2]), VL(STALK[3]), "stalk2")
    bone("bulb", VL(STALK[3]), VL((0, 16.6, 3.2)), "stalk3")
    bone("bulbjaw", VL(BULB_JAW), VL((0, 13.9, 1.3)), "bulb")
    bone("ovi1", VL(OVI[0]), VL(OVI[1]), "body")
    bone("ovi2", VL(OVI[1]), VL(OVI[3]), "ovi1")
    for s, sn in ((-1, "L"), (1, "R")):
        S = VL(mirror_x(SHOULDER, s))
        W = VL(WRIST[s])
        bone("arm." + sn, S, W, "chest")
        pts, _, _ = club_path(s)
        bone("club." + sn, W, pts[-1], "arm." + sn)
        for key in ("F", "B"):
            H, K, A, F, la, lb, pole = leg_joints(key, s)
            name = key + sn
            bone("thigh." + name, H, K, "body")
            bone("shin." + name, K, A, "thigh." + name)
            bone("hoof." + name, A, F, "shin." + name)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob


def soft_weights(me, part, grp, rigid, arm):
    """Weights for every vertex not rigid: from its region and where it stands along its bones,
    then smoothed over the mesh (rigid ones held) so the joins bend, not tear."""
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
    W = {}
    for i, v in enumerate(me.vertices):
        if rigid[i] is not None:
            W[i] = {rigid[i]: 1.0}
            continue
        p = v.co
        gx, gy, gz = p.x, p.z, p.y
        g = grp[i]
        side = "R" if gx > 0 else "L"
        ws = {}
        if GV_LEG <= g <= GV_LEG + 3:
            key = "F" if g in (GV_LEG, GV_LEG + 2) else "B"
            nm = key + side
            h, k = bones["thigh." + nm]
            _, a = bones["shin." + nm]
            dt, ds = _seg_dist(p, h, k), _seg_dist(p, k, a)
            kn = sstep(-0.6, 0.6, dt - ds)  # (0 thigh, 1 shin)
            ws["thigh." + nm] = 1.0 - kn
            ws["shin." + nm] = kn
            hb = sstep(h.z - 1.6, h.z + 0.2, gy)  # (the hip's top rides the body)
            if hb > 0:
                ws = {n: w * (1.0 - hb) for n, w in ws.items()}
                ws["body"] = hb
        elif g in (GV_STALK, GV_BULB):
            if g == GV_BULB:
                ws["bulb"] = 1.0
                mc = V(MOUTH)
                # (the lower lip and teeth under the mouth's middle: the jaw)
                if gy < MOUTH[1] - 0.02 and gz < BULB_C[2] - 0.4 and (p - mc).length < 1.6:
                    ws = {"bulbjaw": 1.0}
            else:
                pts = [bones["stalk1"][0], bones["stalk2"][0], bones["stalk3"][0], bones["bulb"][0]]
                best = min(range(3), key=lambda k: _seg_dist(p, pts[k], pts[k + 1]))
                t = _seg_t(p, pts[best], pts[best + 1])
                names = ["stalk1", "stalk2", "stalk3", "bulb"]
                ws[names[best]] = 1.0 - 0.5 * sstep(0.6, 1.0, t)
                ws[names[best + 1]] = 0.5 * sstep(0.6, 1.0, t)
                if best == 0:
                    rb = 1.0 - sstep(0.0, 0.5, t)  # (its root: on the body)
                    ws = {n: w * (1.0 - rb) for n, w in ws.items()}
                    ws["body"] = rb
        elif g == GV_OVI:
            h1, t1 = bones["ovi1"]
            h2, t2 = bones["ovi2"]
            k = sstep(-0.4, 0.4, _seg_dist(p, h1, t1) - _seg_dist(p, h2, t2))
            ws["ovi1"] = 1.0 - k
            ws["ovi2"] = k
        elif g in (GV_ARM_L, GV_ARM_R):
            h, t = bones["arm." + side]
            ws["arm." + side] = sstep(0.0, 0.4, _seg_t(p, h, t))
            ws["chest"] = 1.0 - ws["arm." + side]
        else:
            wc = sstep(2.5, -1.5, gz)
            if g == GV_FACE and gy < MAW_HINGE[1] - 0.2:
                wm = sstep(MAW_HINGE[1] - 0.2, MAW_HINGE[1] - 1.4, gy) * sstep(-3.0, -4.2, gz)
                ws["maw"] = wm
                wc *= (1.0 - wm)
            ws["chest"] = wc
            ws["body"] = max(1e-4, 1.0 - wc - ws.get("maw", 0.0))
        W[i] = ws
    nb = [set() for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nb[a].add(b)
        nb[b].add(a)
    for _ in range(3):
        W2 = {}
        for i in range(len(me.vertices)):
            if rigid[i] is not None:
                W2[i] = W[i]
                continue
            acc = {n: w * 0.5 for n, w in W[i].items()}
            ns = [j for j in nb[i] if rigid[j] is None]
            for j in ns:
                for n, w in W[j].items():
                    acc[n] = acc.get(n, 0.0) + 0.5 * w / len(ns)
            W2[i] = acc
        W = W2
    # (split_colours' copies of one vertex: the same weights, or the colour seams would open as it
    # moves - a rigid copy's (pincer, hoof) wins, else their mean)
    same = {}
    for v in me.vertices:
        same.setdefault((round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)), []).append(v.index)
    for ids in same.values():
        if len(ids) < 2:
            continue
        r = [i for i in ids if rigid[i] is not None]
        if r:
            ws = dict(W[r[0]])
        else:
            ws = {}
            for i in ids:
                tot = sum(W[i].values()) or 1.0
                for nme, w in W[i].items():
                    ws[nme] = ws.get(nme, 0.0) + w / tot / len(ids)
        for i in ids:
            W[i] = dict(ws)
    out = {}
    for i, ws in W.items():
        top = sorted(ws.items(), key=lambda t: -t[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        out[i] = [(n, w / tot) for n, w in top if w / tot > 0.01]
    return out


def make_object(me, col, part, surf, grp, weights, arm):
    me.name = "Grappler"
    n = len(me.vertices)
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", [x for i in range(n) for x in (col[i][0], col[i][1], col[i][2], 0.5 if surf[i] == SURF_CHITIN else 1.0)])
    pa = me.attributes.new("part", 'FLOAT', 'POINT')
    sa = me.attributes.new("surf", 'FLOAT', 'POINT')
    ga = me.attributes.new("grp", 'INT', 'POINT')
    pa.data.foreach_set("value", part)
    sa.data.foreach_set("value", surf)
    ga.data.foreach_set("value", grp)
    for p in me.polygons:
        p.use_smooth = True
    me.materials.clear()
    me.materials.append(vatlib.vertex_colour_material())
    ob = bpy.data.objects.new("Grappler", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    vg = {b.name: ob.vertex_groups.new(name=b.name) for b in arm.data.bones if b.use_deform}
    for i in range(n):
        for name, w in weights[i]:
            vg[name].add([i], w, 'REPLACE')
    return ob


# --- the animation (v2's cycles, on these joints) ------------------------------------------------
class Poser:
    """Every bone's rigid transform for a pose described in the creature's terms."""

    def __init__(self, arm):
        self.rig = vatlib.Rig(arm)
        self.bones = arm.data.bones
        self.legs = {}
        # (the ground clamp: the pincers' own lowest vertices, at rest)
        ob = bpy.data.objects["Grappler"]
        g = [d.value for d in ob.data.attributes["grp"].data]
        self.club_low = {}
        for sn, gv in (("L", GV_CLUB_L), ("R", GV_CLUB_R)):
            vs = sorted((ob.data.vertices[i].co.copy() for i in range(len(g)) if g[i] == gv), key=lambda c: c.z)
            self.club_low[sn] = vs[:: max(1, len(vs) // 80)][:80] if vs else [V(CLAW[-1 if sn == "L" else 1][-1])]
        for s, sn in ((-1, "L"), (1, "R")):
            for key in ("F", "B"):
                H, K, A, F, la, lb, pole = leg_joints(key, s)
                self.legs[key + sn] = {"H": H, "K": K, "A": A, "F": F, "la": la, "lb": lb, "pole": pole, "side": s, "front": key == "F",
                                       "names": ["thigh." + key + sn, "shin." + key + sn, "hoof." + key + sn]}

    loose = False  # (the death: the head and neck flop as they will)

    def head(self, name):
        return self.bones[name].head_local.copy()

    def pose(self, p):
        """p: body dx dy dz (m, Godot axes) pitch roll yaw; chest c_pitch c_yaw c_roll; maw (open,
        rad); breathe; stalk [(pitch, roll)] x 3 + bulb (b_pitch, b_roll), bulbjaw; ovi (pitch,
        roll); arms {L/R: (raise, out, roll, flex)}; feet {key: Godot position of the hoof's
        bottom, or None (rest)}, hoof_tilt {key: rad}."""
        R = self.rig
        R.reset()
        g = p.get
        piv = VL(PIV_BODY)
        Tb = Matrix.Translation(Vector((g("dx", 0.0), g("dz", 0.0), g("dy", 0.0)))) @ rot_about(piv, euler3(g("pitch", 0.0), g("yaw", 0.0), g("roll", 0.0)))
        br = g("breathe", 0.0)
        R.set("root", Matrix.Identity(4))
        R.set("body", Tb @ rot_about(piv, Matrix.Diagonal((1 + br, 1 + br * 0.5, 1 + br))))
        pc = VL(PIV_CHEST)
        Tc = Tb @ rot_about(pc, euler3(g("c_pitch", 0.0), g("c_yaw", 0.0), g("c_roll", 0.0)))
        R.set("chest", Tc @ rot_about(pc, Matrix.Diagonal((1 + br * 0.7, 1 + br * 0.4, 1 + br * 0.7))))
        R.set("maw", Tc @ rot_about(VL(MAW_HINGE), euler3(-g("maw", 0.0), 0, 0)))
        st = g("stalk", [(0.0, 0.0)] * 3)
        # (the Developer 2026-10-16: the head "should be more upright not leaning forward, can move
        # around a bit sideways, turning"; "moves too much". Outside the death: the neck tilted back
        # STALK_UP, its nodding all but gone, its sway and the head's turning kept, a little less)
        calm = not self.loose
        T = Tb
        for k, name in enumerate(("stalk1", "stalk2", "stalk3")):
            pk, rk = st[k]
            if calm:
                pk = pk * STALK_PITCH_K + (STALK_UP if k == 0 else 0.0)
                rk = rk * STALK_ROLL_K
            T = T @ rot_about(self.head(name), euler3(pk, 0.0, rk))
            R.set(name, T)
        bp, by, brl = g("b_pitch", 0.0), g("b_yaw", 0.0), g("b_roll", 0.0)
        if calm:
            bp, brl = bp * STALK_PITCH_K - STALK_UP * 0.5, brl * STALK_ROLL_K
        Tbu = T @ rot_about(self.head("bulb"), euler3(bp, by, brl))
        R.set("bulb", Tbu)
        R.set("bulbjaw", Tbu @ rot_about(VL(BULB_JAW), euler3(-g("bulbjaw", 0.0), 0, 0)))
        ov = g("ovi", (0.0, 0.0))
        ov = (ov[0] * OVI_MOVE, ov[1] * OVI_MOVE)  # (the Developer: the proboscis "shouldn't move")
        To = Tb @ rot_about(self.head("ovi1"), euler3(ov[0], 0.0, ov[1]))
        R.set("ovi1", To)
        R.set("ovi2", To @ rot_about(self.head("ovi2"), euler3(ov[0] * 1.3, 0.0, ov[1] * 1.3)))
        arms = g("arms", {})
        for s, sn in ((-1, "L"), (1, "R")):
            a = arms.get(sn, (0.0, 0.0, 0.0, 0.0))
            raise_, out, roll, flex = a[:4]
            still = a[4] if len(a) > 4 else 0.0  # (0..1 of the chest's turn taken off the arm: it only rides the shoulder)
            S = self.head("arm." + sn)
            W = self.head("club." + sn)
            low = self.club_low[sn]
            for _ in range(60):
                Ta = Tc @ rot_about(S, euler3(raise_, out * s, roll * s))
                if still > 0.0:
                    Sw = Tc @ S
                    Ts = Matrix.Translation(Sw - S) @ rot_about(S, euler3(raise_, out * s, roll * s))
                    q = Ta.to_quaternion().slerp(Ts.to_quaternion(), still)
                    Ta = Matrix.Translation(Sw) @ q.to_matrix().to_4x4() @ Matrix.Translation(-S)
                Tcl = Ta @ rot_about(W, euler3(flex, 0.0, 0.0))
                if min((Tcl @ q).z for q in low) >= 0.2:
                    break
                raise_ += 0.025  # (the club rests on the ground, never through it)
            R.set("arm." + sn, Ta)
            R.set("club." + sn, Tcl)
        feet = g("feet", {})
        tilt = g("hoof_tilt", {})
        for key, L in self.legs.items():
            R.set("root", Matrix.Identity(4))
            H = Tb @ L["H"]
            f = feet.get(key)
            Fp = V(f) if f is not None else L["F"]
            off = Fp - L["F"]
            ta = tilt.get(key, 0.0)
            Th = Matrix.Translation(off) @ rot_about(L["F"], Matrix.Rotation(ta, 3, 'X'))
            A = Th @ L["A"]
            reach = (L["la"] + L["lb"]) * 0.995
            if (A - H).length > reach:
                # (a foot asked beyond the leg's reach (the death sprawl): drawn in to it, the hoof
                # staying on its leg)
                pull = H + (A - H).normalized() * reach - A
                Th = Matrix.Translation(pull) @ Th
                A = A + pull
            pole = Tb.to_3x3() @ L["pole"]
            K = two_bone_ik(H, A, L["la"], L["lb"], pole)
            hint_r = (L["K"] - L["H"]).cross(L["A"] - L["K"])
            hint_r = hint_r.normalized() if hint_r.length > 1e-6 else Vector((1, 0, 0))
            hint_p = (K - H).cross(A - K)
            hint_p = hint_p.normalized() if hint_p.length > 1e-6 else Tb.to_3x3() @ hint_r
            R.set(L["names"][0], vatlib.frame(H, K, hint_p) @ vatlib.frame(L["H"], L["K"], hint_r).inverted())
            R.set(L["names"][1], vatlib.frame(K, A, hint_p) @ vatlib.frame(L["K"], L["A"], hint_r).inverted())
            R.set(L["names"][2], Th)
        return R


def rest_feet(P):
    return {k: None for k in P.legs}


def foot_at(P, key, dx=0.0, dy=0.0, dz=0.0):
    F = P.legs[key]["F"]
    return (F.x + dx, max(0.0, F.z + dy), F.y + dz)


def stalk_sway(t, amp=1.0, ph=0.0):
    """The stalk's segments swaying, each lagging the one below (rad: pitch, roll)."""
    out = []
    for k in range(3):
        out.append((amp * (0.05 * math.sin(t * 1.3 + ph - k * 0.6) - 0.02),
                    amp * (0.07 * math.sin(t * 0.9 + ph - k * 0.7) + 0.03 * math.sin(t * 2.3 - k))))
    return out


IDLE_T = 3.2


def pose_idle(P, u):
    w = math.tau * u
    br = 0.5 + 0.5 * math.sin(w)  # one slow heaving breath a cycle
    t = w
    maw = 0.06 + 0.12 * (0.5 + 0.5 * math.sin(2 * w + 0.4)) + 0.08 * bump(u, 0.62, 0.08)
    feet = rest_feet(P)
    k = bump(u, 0.75, 0.09)  # (a front foot shifted, set down again)
    feet["FL"] = foot_at(P, "FL", 0.0, 0.7 * k, -0.4 * k)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (0.05 * math.sin(w + sg) + 0.03 * math.sin(3 * w + sg * 2), 0.04 * math.sin(w * 2 + sg), 0.0,
                    0.12 * bump(u, 0.3 if sg > 0 else 0.55, 0.07))  # (a club flexed at the wrist now and then)
    return {"feet": feet, "dy": -0.1 + 0.18 * br, "breathe": 0.025 * br, "pitch": 0.01 * math.sin(w), "roll": 0.012 * math.sin(w + 0.7),
            "c_pitch": 0.02 * br, "c_yaw": 0.03 * math.sin(w), "maw": maw, "arms": arms,
            "stalk": stalk_sway(t, 1.6), "b_pitch": 0.08 * math.sin(t * 1.0 + 1.0), "b_yaw": 0.15 * math.sin(t * 1.0 - 0.6),
            "b_roll": 0.05 * math.sin(t * 2.0),
            "bulbjaw": 0.05 + 0.08 * max(0.0, math.sin(4 * w)) ** 2,  # (the teeth working, grinding)
            "ovi": (0.06 * math.sin(w + 0.4), 0.05 * math.sin(2 * w))}


# The gaits: in-place cycles, diagonal pairs (FL + BR, FR + BL), the feet sliding back at the
# body's speed while down. STRIDE (m a cycle), DUTY.
WALK = {"stride": 4.2, "duty": 0.6, "lift": 1.4, "period": 1.1}
CHARGE = {"stride": 9.0, "duty": 0.42, "lift": 1.9, "period": 0.78}
PLANT = {"FL": 0.0, "BR": 0.04, "FR": 0.5, "BL": 0.54}


def gait_feet(P, u, gt):
    feet = {}
    tilt = {}
    for key in P.legs:
        s = (u - PLANT[key]) % 1.0
        sw = gt["stride"]
        front = P.legs[key]["front"]
        # (the front pair under the clubs' reach: a shorter step, set back, swung out wide and low:
        # clipcheck_legs)
        z0 = 0.0
        if front:
            sw *= 0.6
            z0 = 0.25 * sw
        if s < gt["duty"]:
            k = s / gt["duty"]
            dz = z0 - sw * 0.5 + sw * k  # (Godot z: back +)
            feet[key] = foot_at(P, key, 0.0, 0.0, dz)
            tilt[key] = 0.0
        else:
            k = (s - gt["duty"]) / (1.0 - gt["duty"])
            e = smooth(k)
            dz = z0 + sw * 0.5 - sw * e
            h = gt["lift"] * (0.7 if front else 1.0) * math.sin(math.pi * k) ** 0.8
            side = P.legs[key]["side"]
            feet[key] = foot_at(P, key, (0.6 if front else -0.5) * side * math.sin(math.pi * k), h, dz)
            tilt[key] = 0.35 * math.sin(math.pi * k)
    return feet, tilt


def pose_walk(P, u):
    w = math.tau * u
    feet, tilt = gait_feet(P, u, WALK)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (0.06 + 0.05 * math.sin(w + (0 if sg > 0 else math.pi)), 0.05 * math.sin(w + sg), 0.04 * math.sin(w), 0.05 * math.sin(2 * w + sg))
    return {"feet": feet, "hoof_tilt": tilt, "dy": -0.15 + 0.22 * abs(math.sin(w)), "roll": 0.05 * math.sin(w), "pitch": 0.025 * math.cos(2 * w),
            "yaw": 0.03 * math.sin(w), "c_pitch": 0.03 * math.cos(2 * w), "c_roll": -0.03 * math.sin(w), "maw": 0.1 + 0.06 * math.sin(2 * w),
            "arms": arms, "stalk": [(0.04 * math.cos(2 * w - k * 0.8) - 0.03, 0.08 * math.sin(w - 0.6 - k * 0.7)) for k in range(3)],
            "b_pitch": 0.06 * math.cos(2 * w - 2.4), "b_roll": 0.06 * math.sin(w - 2.6), "bulbjaw": 0.06 + 0.07 * max(0.0, math.sin(3 * w)) ** 2,
            "ovi": (0.12 * math.cos(2 * w - 0.6), 0.1 * math.sin(w - 0.8))}


def pose_charge(P, u):
    """Low and driving: the body pitched forward, the clubs held forward and low like rams, the
    stalk swept back and whipping, the maws gaping."""
    w = math.tau * u
    feet, tilt = gait_feet(P, u, CHARGE)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (-0.12 + 0.08 * math.sin(w + (0 if sg > 0 else math.pi)), -0.04, 0.05 * math.sin(w), -0.1)
    return {"feet": feet, "hoof_tilt": tilt, "dy": -0.55 + 0.45 * abs(math.sin(w)), "dz": -0.3, "roll": 0.07 * math.sin(w),
            "pitch": -0.09 + 0.05 * math.cos(2 * w), "yaw": 0.04 * math.sin(w), "c_pitch": -0.04 + 0.04 * math.cos(2 * w),
            "c_roll": -0.05 * math.sin(w), "maw": 0.3 + 0.1 * math.sin(2 * w), "arms": arms,
            "stalk": [(-0.14 + 0.08 * math.cos(2 * w - 0.8 - k * 0.9), 0.12 * math.sin(w - 0.8 - k * 0.8)) for k in range(3)],
            "b_pitch": 0.1 * math.cos(2 * w - 3.0), "b_roll": 0.1 * math.sin(w - 3.0), "bulbjaw": 0.25 + 0.15 * math.sin(4 * w),
            "ovi": (0.25 + 0.15 * math.cos(2 * w - 0.6), 0.15 * math.sin(w - 1.0))}


PIN_T = 3.0


def pose_pin(P, u):
    """Braced over a downed machine: the clubs hooked down onto it in front, low, and hauling back
    on it - the body leaning back with each heave, the legs dug in, the maws working at it."""
    w = math.tau * u
    pull = max(0.0, math.sin(w)) ** 1.5
    feet = rest_feet(P)
    for key in feet:
        L = P.legs[key]
        feet[key] = foot_at(P, key, 0.5 * L["side"], 0.0, 0.6 if L["front"] else 1.0)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (-0.2 + 0.12 * pull + 0.03 * math.sin(3 * w + sg), -0.12 + 0.05 * pull, 0.0, -0.45 - 0.2 * pull)
    return {"feet": feet, "dy": -0.7 - 0.2 * pull, "dz": 0.4 * pull, "pitch": -0.08 + 0.09 * pull, "c_pitch": -0.12 + 0.12 * pull,
            "roll": 0.02 * math.sin(w * 2), "maw": 0.25 + 0.2 * (0.5 + 0.5 * math.sin(3 * w)), "arms": arms,
            "stalk": [(0.08 - 0.05 * pull - 0.02 * k, 0.05 * math.sin(w - k * 0.8)) for k in range(3)], "b_pitch": -0.15,
            "bulbjaw": 0.2 + 0.2 * max(0.0, math.sin(5 * w)), "ovi": (0.1 - 0.1 * pull, 0.0), "breathe": 0.02 * pull}


SWIPE_T = 1.05  # Swarm SWIPE_END
SWIPE_WIND = 0.50
SWIPE_STRIKE = 0.18
# The swipe on the move (the Developer 2026-10-17: "for their quick attack, let them keep moving forward
# (but reduce their speed slightly for this), they should only stop for their bigger windup attack"):
# swipe_rm / swipe_lm, the legs running through it - two strides of the charge's gait in SWIPE_T (the
# game moves it on at Swarm.G_SWIPE_V while it swings); swipe_r / swipe_l planted (up against its prey).
SWIPE_RUN = {"stride": 9.25, "duty": 0.42, "lift": 1.7, "period": SWIPE_T / 2.0}


# A hook (the Developer 2026-10-29: "the strike doesn't read, it should be like a left or right hook, the claw
# pulls back and then swipes in. At the moment it just raises up"): the claw drawn back out to its side at
# chest height, not hoisted overhead; then swung level in across its front.
SW_RAISE, SW_OUT, SW_FLEX = 0.9, 1.1, -0.8    # (the drawn-back claw: a little up, swung out and back, the blade curled in)
SW_LOW, SW_ACROSS = 0.75, -1.2                  # (the hook's end: still level, swept across its front)
SW_TWIST = 0.45                                # (the upper body wound back on the strike side: + c_yaw * side draws that shoulder back)
SW_LIFT = 0.5                                  # (rad the shoulder lifts the elbow at the cock: ~2.2 m)
SW_STILL = 1.0                                 # (the other claw: this much of the chest's turn taken off it, so it holds still)


def pose_swipe(P, t, side, moving=False):
    """The quick side swipe with the claw on `side` (+1 the +x claw), made to read (the Developer
    2026-10-17: "very hard to read attacks ... a quick left or right side swipe with their claw which
    should telegraph for 0.4"): the claw hauled up high and back over its shoulder, its point to the
    sky, the upper body wound away and the head held on its prey (the tell, SWIPE_WIND); then the claw
    scythes down and across its front at a TSF's waist, the body unwinding behind it, the other claw
    tucked in out of its way; the follow-through, the recovery to the guard."""
    # (posed for the cockpit, the Developer 2026-10-17: from a TSF's seat 11.7 m off, level at ~16 m,
    # anything under ~10 m is below the screen - the claw is hoisted high above its head on its side
    # and tipped forward over it, then chopped down diagonally across in front of the cockpit)
    rear = 0.0
    if t < SWIPE_WIND:
        e = sstep(0.0, SWIPE_WIND * 0.75, t)
        q = 0.025 * math.sin(t * math.tau * 9.0) * sstep(0.2, SWIPE_WIND, t)  # (quivering, cocked)
        raise_, out, flex, twist, lean = SW_RAISE * e + q, SW_OUT * e, SW_FLEX * e, SW_TWIST * e, 0.15 * e
        lift = e
        rear = e
    elif t < SWIPE_WIND + SWIPE_STRIKE:
        k = (t - SWIPE_WIND) / SWIPE_STRIKE
        k = k * k * (3 - 2 * k)
        raise_ = SW_RAISE + (SW_LOW - SW_RAISE) * k
        out = SW_OUT + (SW_ACROSS - SW_OUT) * k
        flex = SW_FLEX + (-0.15 - SW_FLEX) * k
        twist = SW_TWIST - (0.5 + SW_TWIST) * k
        lean = 0.15 - 0.27 * k
        lift = 1.0 - 0.4 * k
        rear = 1.0 - k
    else:
        k = sstep(SWIPE_WIND + SWIPE_STRIKE, SWIPE_T, t)
        raise_, out, flex, twist, lean = SW_LOW * (1 - k), SW_ACROSS * (1 - k), -0.15 * (1 - k), -0.5 * (1 - k), -0.12 * (1 - k)
        lift = 0.6 * (1 - k)
    sn = "R" if side > 0 else "L"
    on = "L" if side > 0 else "R"
    tuck = sstep(0.0, SWIPE_WIND * 0.6, t) * (1.0 - sstep(SWIPE_WIND + SWIPE_STRIKE + 0.05, SWIPE_T, t))
    # (the other claw held low where it is (no longer tucked in: that swung it 2 m), and still: the chest's turn mostly taken
    # off it - the Developer 2026-10-29: "the claw that isn't swiping should remain a bit more still")
    # (the shoulder lifts the elbow up off its front leg - the Developer 2026-10-29: "that left claw appears stuck to the
    # leg still, the arm doesn't seem to articulate": the old roll, 0.25 * out, pressed the elbow down onto the knee)
    arms = {sn: (raise_, out, -SW_LIFT * lift, flex), on: (0.05, 0.0, 0.0, 0.15 * tuck, SW_STILL)}
    st = sstep(0.0, 0.3, t) - sstep(0.6, 0.9, t)
    if moving:
        feet, tilt = gait_feet(P, (t / SWIPE_RUN["period"]) % 1.0, SWIPE_RUN)
        dy = -0.45 + 0.35 * abs(math.sin(math.tau * t / SWIPE_RUN["period"]))
        pitch = -0.05
    else:
        feet = rest_feet(P)
        tilt = {}
        fk = "F" + sn
        feet[fk] = foot_at(P, fk, 0.5 * (1 if side > 0 else -1), 0.0, 0.8 * st)  # (braced back, out of the claw's path)
        dy = -0.25 * st
        pitch = 0.0
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms, "c_yaw": twist * side, "yaw": 0.3 * twist * side, "c_pitch": lean + 0.08 * rear, "pitch": pitch + 0.1 * rear,
            "dy": dy + 0.5 * rear,  # (barely rearing: the hook reads from the arm drawn back, not the body rising) "dz": 0.6 * rear, "roll": -0.06 * twist * side,
            "maw": 0.15 + 0.5 * sstep(0.2, SWIPE_WIND, t) * (1 - sstep(0.65, 0.9, t)),
            "stalk": [(0.03 * k, 0.16 * twist * side * (1 + k * 0.4)) for k in range(3)],  # (the head held on its prey as the body winds away)
            "b_roll": 0.15 * twist * side, "bulbjaw": 0.35 * st,
            "ovi": (0.1 * st, 0.2 * twist * side)}


# The claw shield (the Developer 2026-10-17: "a claw shield if its being shot at (the claws are basically
# big rocky things) where it covers itself best it can, it can either stop still for better protection
# or advance under fire for less protection (again at slower than full speed)"): both claws brought up
# and in before it, their broad backs to the guns, crossed over its face, the body hunkered down
# behind them, the head ducked. guard: planted, braced, flinching as rounds strike; guard_walk: the same
# cover a little open, the legs walking it in slowly (WALK's gait, Swarm.G_GUARD_V).
GUARD_T = 1.6


def _guard_upper(P, u, open_k, flinch):
    w = math.tau * u
    tr = flinch * (0.6 * math.sin(w * 7.0) + 0.4 * math.sin(w * 11.0 + 1.0))
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (1.05 - 0.2 * open_k + 0.03 * tr, -0.74 + 0.25 * open_k + 0.02 * math.sin(w + sg), 0.35, 0.55 - 0.15 * open_k)
    return {"arms": arms, "c_pitch": -0.1 + 0.02 * tr, "maw": 0.08 + 0.05 * math.sin(2 * w),
            "stalk": [(0.22 - 0.05 * k + 0.02 * tr, 0.03 * math.sin(w - k)) for k in range(3)],
            "b_pitch": 0.25, "bulbjaw": 0.05, "ovi": (0.1, 0.0), "roll": 0.01 * tr}


def pose_guard(P, u):
    p = _guard_upper(P, u, 0.0, 1.0)
    br = 0.5 + 0.5 * math.sin(math.tau * u)
    feet = rest_feet(P)
    for key in feet:
        L = P.legs[key]
        feet[key] = foot_at(P, key, 0.6 * L["side"], 0.0, -0.4 if L["front"] else 0.3)  # (wide, braced)
    p.update({"feet": feet, "dy": -0.9 + 0.05 * br, "pitch": -0.06, "breathe": 0.01 * br})
    return p


def pose_guard_walk(P, u):
    p = _guard_upper(P, u, 0.35, 0.4)
    feet, tilt = gait_feet(P, u, WALK)
    w = math.tau * u
    p.update({"feet": feet, "hoof_tilt": tilt, "dy": -0.6 + 0.18 * abs(math.sin(w)), "pitch": -0.05, "yaw": 0.03 * math.sin(w),
              "roll": p["roll"] + 0.04 * math.sin(w)})
    return p


# The dash (the Developer 2026-10-17: "quite mobile, it has a short range jump / sprint, very short range
# but makes it more unpredictable, give it a 5 second cool down where it can rush forward with a quick
# side swipe attack"): a crouch, a spring forward on all four legs, the claws swept back, a short flight,
# the landing driving it straight into the swipe (the game's G_DASH: the distance covered in DASH_T, then
# a moving swipe).
DASH_T = 0.5


def pose_dash(P, t):
    crouch = sstep(0.0, 0.12, t) * (1 - sstep(0.12, 0.2, t))
    air = sstep(0.12, 0.2, t) * (1 - sstep(0.38, 0.48, t))
    land = bump(min(1.0, max(0.0, (t - 0.38) / 0.12)), 0.5, 0.5) if t > 0.38 else 0.0
    feet = rest_feet(P)
    tilt = {}
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            feet[key] = foot_at(P, key, 0.3 * L["side"] * air, 1.6 * air, -2.2 * air + 0.6 * crouch)  # (reaching forward)
        else:
            feet[key] = foot_at(P, key, 0.2 * L["side"] * air, 1.0 * air, 2.0 * air - 0.5 * crouch)  # (kicked out behind)
        tilt[key] = 0.5 * air
    arms = {sn: (0.2 + 0.25 * air, 0.35 * air, 0.0, 0.3 * air - 0.1 * crouch) for sn in ("L", "R")}
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms, "dy": -0.8 * crouch + 1.8 * air - 0.5 * land, "dz": 0.4 * crouch - 0.8 * air,
            "pitch": 0.08 * crouch - 0.14 * air + 0.06 * land, "c_pitch": -0.06 * air, "maw": 0.2 + 0.5 * air,
            "stalk": [(-0.18 * air + 0.06 * crouch, 0.0) for k in range(3)], "b_pitch": -0.1 * air, "bulbjaw": 0.4 * air, "ovi": (0.2 * air, 0.0)}


def clipcheck_swipe(verbose=True):
    """Through every frame of swipe_r / swipe_l: the striking club's vertices inside the other club
    or the body and face (a ray's hit count, odd: inside). Prints each cycle's worst frame; returns
    the total of the worst frames."""
    from mathutils.bvhtree import BVHTree
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    polys = [list(pl.vertices) for pl in me.polygons]
    total = 0
    sc = bpy.context.scene
    for c in cycles_for_bake():
        if not c["name"].startswith("swipe"):
            continue
        mine = GV_CLUB_R if c["name"] == "swipe_r" else GV_CLUB_L
        other = GV_CLUB_L if mine == GV_CLUB_R else GV_CLUB_R
        test = [i for i in range(len(grp)) if grp[i] == mine]
        targets = {"club": [pl for pl in polys if all(grp[v] == other for v in pl)],
                   "body": [pl for pl in polys if all(grp[v] in (GV_BODY, GV_PLATES, GV_FACE) for v in pl)]}
        vatlib.use_action(arm, c["action"])
        worst = (0, -1, {})
        for k in range(c["frames"]):
            sc.frame_set(c["first"] + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            m2 = ev.to_mesh()
            co = [v.co.copy() for v in m2.vertices]
            ev.to_mesh_clear()
            hits = {}
            for name, pl in targets.items():
                bvh = BVHTree.FromPolygons(co, pl)
                n_in = 0
                for i in test:
                    o = co[i]
                    cnt = 0
                    d = Vector((0.0123, 0.0217, 1.0)).normalized()
                    for _ in range(12):
                        h = bvh.ray_cast(o, d, 200.0)
                        if h[0] is None:
                            break
                        cnt += 1
                        o = h[0] + d * 0.01
                    if cnt % 2 == 1:
                        n_in += 1
                hits[name] = n_in
            n = sum(hits.values())
            if n > worst[0]:
                worst = (n, k, hits)
        total += worst[0]
        if verbose:
            print("CLIPSWIPE %-8s worst frame %d: %d club vertices inside %s" % (c["name"], worst[1], worst[0], worst[2]))
    print("CLIPSWIPE total %d" % total)
    return total


SLAM_T = 2.0  # Swarm G_SLAM_BAKED
SLAM_WIND = 1.3  # (Swarm SLAM_WINDUP: the long tell)
SLAM_STRIKE = 0.2
SLAM_HIT = SLAM_WIND + SLAM_STRIKE * 0.7  # (the blow lands: Swarm _do_swing, Story._blow_tick)


SL_RAISE, SL_OUT, SL_FLEX = 1.12, -0.32, -0.4


def pose_slam(P, t):
    """The big two-claw smash, made to read (the Developer 2026-10-17: "a dual more raised up claw smash
    with a longer telegraph"; it stops for this one): it rears right up on its hind legs, both claws
    hoisted high over its head, spread wide, their points cocked back to the sky (up by ~0.55 s), and
    holds there straining and trembling, the head thrown back, the maws wide (the tell, to SLAM_WIND);
    then both claws come down together in front of it (the impact at SLAM_HIT, the body pitched down
    over them), a shudder, and the recovery (a miss holds the impact frame: the game's)."""
    up = sstep(0.05, 0.55, t)
    trem = sstep(0.45, 0.7, t) * (1 - sstep(SLAM_WIND, SLAM_WIND + 0.05, t))
    tr = trem * (math.sin(t * math.tau * 7.0) * 0.6 + math.sin(t * math.tau * 11.0 + 1.0) * 0.4)
    down = sstep(SLAM_WIND, SLAM_HIT, t) ** 1.6
    rec = sstep(1.7, SLAM_T, t)
    shud = bump(min(1.0, max(0.0, (t - SLAM_HIT) / 0.4)), 0.25, 0.25) if t > SLAM_HIT else 0.0
    hold = (1 - rec)
    # (posed for the cockpit: both claws hoisted together over its head, close, their blades tipped
    # forward so they loom over the TSF it's facing; past ~1.1 they fold back over its back, out of sight)
    raise_ = (SL_RAISE * up + 0.04 * tr) * (1 - down) + (-0.22) * down * hold
    out = SL_OUT * up * (1 - down) + 0.05 * down * hold
    flex = SL_FLEX * up * (1 - down) - 0.35 * down * hold
    pitch = (0.38 * up + 0.012 * tr) * (1 - down) - 0.16 * down * hold
    c_pitch = (0.32 * up + 0.015 * tr) * (1 - down) - 0.22 * down * hold
    dy = (1.8 * up) * (1 - down) - 0.75 * down * hold + 0.1 * shud
    dz = 0.9 * up * (1 - down) - 0.6 * down * hold
    feet = rest_feet(P)
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            fl = sstep(0.05, 0.45, t) * (1 - down)
            feet[key] = foot_at(P, key, 1.0 * L["side"] * fl, 0.7 * fl * (1 - down), 2.2 * fl)  # (lifted, back and out from under the claws)
        else:
            feet[key] = foot_at(P, key, 0.5 * L["side"] * up, 0.0, 0.7 * up * (1 - down))
    arms = {sn: (raise_, out, 0.0, flex) for sn in ("L", "R")}
    return {"feet": feet, "arms": arms, "pitch": pitch, "c_pitch": c_pitch, "dy": dy, "dz": dz, "roll": 0.012 * tr,
            "maw": 0.15 + 0.6 * up * (1 - down) + 0.3 * shud + 0.04 * tr, "breathe": 0.025 * up * (1 - down),
            "stalk": [(-0.16 * up * (1 - down) + 0.18 * down * hold - 0.02 * k + 0.012 * tr, 0.03 * tr) for k in range(3)],
            "b_pitch": -0.28 * up * (1 - down) + 0.2 * down * hold, "bulbjaw": 0.45 * up * (1 - down) + 0.2 * shud,
            "ovi": (-0.2 * up * (1 - down) + 0.25 * down * hold, 0.02 * tr)}


HSWIPE_T = 1.6  # Swarm HSWIPE_END
HSWIPE_WIND = 0.70
HSWIPE_STRIKE = 0.20
# The rearing swipe (the Developer 2026-10-29: "another attack that allows for slightly higher up hits, it kinda
# rears up on its back legs and attempts a swipe higher up"): for prey hanging in the air over the hook.
HS_RAISE, HS_OUT, HS_FLEX = 0.6, 1.1, 0.5     # (the drawn-back claw, its blade cocked up, the chest reared up under it)
HS_LOW, HS_ACROSS = 0.2, -1.2                 # (the hook's end: level across its front, the reared body pitching the arm up)
HS_LAND = (1.3, 0.09, 0.07)                    # (the landing's sag at its deepest: m down, front pitched down, chest pitched down)
HS_REAR = (0.75, 0.2, 0.8, 0.0)                # (reared: pitch about the hind hips, chest pitch, haunches sunk (m), shifted back (m))


def pose_hswipe(P, t, side):
    """The rearing swipe: it rocks back up onto its hind legs, the front legs lifted off the ground, one claw
    drawn back high out to its side, the body wound back on that side (the tell, HSWIPE_WIND: longer than
    the hook's, and a different shape from the slam's two claws overhead); then the claw hooks level
    across its front at a hovering machine's legs and hull, the body unwinding behind it; then it drops
    back onto its front legs, heavily, and takes a moment to gather itself (the opening on a miss)."""
    up = sstep(0.0, HSWIPE_WIND * 0.8, t)
    hit = HSWIPE_WIND + HSWIPE_STRIKE
    down = sstep(hit + 0.05, hit + 0.35, t)
    # (the landing, the Developer 2026-10-29: "a bit of landing oomph suspension to the front legs ... to help sell
    # its weight": as the front hooves touch down the body keeps coming, the front legs giving under it, then
    # springing back a little past level and settling - a damped spring from touchdown)
    land = t - (hit + 0.35)
    sag = math.exp(-6.5 * land) * math.sin(15.0 * land) if land > 0.0 else 0.0
    thud = max(0.0, sag)
    if t < HSWIPE_WIND:
        q = 0.025 * math.sin(t * math.tau * 9.0) * sstep(0.35, HSWIPE_WIND, t)  # (quivering, cocked)
        raise_, out, flex, twist = HS_RAISE * up + q, HS_OUT * up, HS_FLEX * up, SW_TWIST * up
        lift = up
    elif t < hit:
        k = (t - HSWIPE_WIND) / HSWIPE_STRIKE
        k = k * k * (3 - 2 * k)
        raise_ = HS_RAISE + (HS_LOW - HS_RAISE) * k
        out = HS_OUT + (HS_ACROSS - HS_OUT) * k
        flex = HS_FLEX + (-0.15 - HS_FLEX) * k
        twist = SW_TWIST - (0.5 + SW_TWIST) * k
        lift = 1.0 - 0.4 * k
    else:
        k = sstep(hit, HSWIPE_T - 0.2, t)
        raise_, out, flex, twist = HS_LOW * (1 - k), HS_ACROSS * (1 - k), -0.15 * (1 - k), -0.5 * (1 - k)
        lift = 0.6 * (1 - k)
    rear = up * (1 - down)
    pr, cpr, dyr, dzr = HS_REAR
    # (reared about its hind hips, not its middle: the body's pitch about PIV_BODY moved to pivot there, so the
    # front comes right up and the hind legs keep their bend; the haunches then sink by dyr)
    hip = sum((P.legs[k]["H"] for k in P.legs if not P.legs[k]["front"]), Vector()) / 2.0
    pv = VL(PIV_BODY) - hip
    off = euler3(pr * rear, 0.0, 0.0) @ pv - pv
    sn = "R" if side > 0 else "L"
    on = "L" if side > 0 else "R"
    arms = {sn: (raise_, out, -SW_LIFT * lift, flex), on: (0.1 * rear, 0.0, 0.0, 0.2 * rear, SW_STILL)}
    feet = rest_feet(P)
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            fl = sstep(0.05, 0.5, t) * (1 - down)
            feet[key] = foot_at(P, key, 0.8 * L["side"] * fl + 0.35 * L["side"] * thud, 4.0 * fl, 1.0 * fl)  # (lifted clear, tucked up under its chest; splayed a touch as they take its weight)
        else:
            feet[key] = foot_at(P, key, 0.6 * L["side"] * rear, 0.0, -1.2 * rear)  # (stepped in under its weight, haunches bent)
    return {"feet": feet, "arms": arms, "c_yaw": twist * side, "yaw": 0.3 * twist * side,
            "pitch": pr * rear - HS_LAND[1] * sag, "c_pitch": cpr * rear - HS_LAND[2] * sag, "dy": off.z - dyr * rear - HS_LAND[0] * sag, "dz": off.y + dzr * rear,
            "roll": -0.06 * twist * side,
            "maw": 0.15 + 0.55 * sstep(0.3, HSWIPE_WIND, t) * (1 - down) + 0.2 * thud,
            "stalk": [(-0.1 * rear + 0.03 * k, 0.16 * twist * side * (1 + k * 0.4)) for k in range(3)],
            "b_roll": 0.15 * twist * side, "bulbjaw": 0.4 * rear, "breathe": 0.02 * rear,
            "ovi": (0.1 * rear, 0.2 * twist * side)}


DEATH_T = 2.5


def pose_death(P, t):
    """Killed: a jerk, the clubs drop, the legs give (front, then back) and slide out, the body
    crashes onto its belly, the stalk flops over to one side and thrashes, legs kicking; then
    still, in the pose its corpses keep (BetaMeshes.grappler_dead builds them from the last frame)."""
    jerk = bump(min(1.0, t / 0.5), 0.3, 0.3)
    gf = sstep(0.12, 0.7, t)
    gb = sstep(0.35, 0.95, t)
    flat = sstep(0.6, 1.1, t)
    thr = sstep(0.9, 1.1, t) * (1.0 - sstep(1.8, 2.3, t))
    tt = t * math.tau
    feet = {}
    tilt = {}
    for key in P.legs:
        L = P.legs[key]
        side = L["side"]
        k = gf if L["front"] else gb
        ph = {"FL": 0.0, "FR": 2.1, "BL": 4.0, "BR": 1.1}[key]
        kick = thr * (0.6 if L["front"] else 1.0)
        feet[key] = foot_at(P, key, side * (2.4 * k + 0.4 * math.sin(tt * 2.3 + ph) * kick), 0.0 + 0.7 * max(0.0, math.sin(tt * 2.1 + ph)) * kick,
                            (0.9 if L["front"] else 1.4) * k + 0.8 * math.sin(tt * 1.9 + ph) * kick)
        tilt[key] = -0.9 * k * (1 if L["front"] else -1)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (0.25 * jerk - 0.12 * gf + 0.08 * math.sin(tt * 1.7 + sg) * thr, 0.35 * flat + 0.06 * math.sin(tt * 2.1 + sg) * thr, -0.1 * flat, -0.3 * gf)
    sl = 1.0 if True else -1.0
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms,
            "dy": 0.35 * jerk - 1.15 * gf - 1.6 * gb + 0.15 * math.sin(tt * 3.0) * thr, "dz": 0.4 * gf,
            "pitch": 0.08 * jerk - 0.12 * gf + 0.16 * gb + 0.02 * math.sin(tt * 2.0) * thr,
            "roll": 0.1 * flat * sl + 0.04 * math.sin(tt * 1.6) * thr, "yaw": 0.05 * flat,
            "c_pitch": 0.15 * jerk - 0.12 * flat + 0.03 * math.sin(tt * 2.4) * thr,
            "maw": 0.25 + 0.4 * jerk + 0.35 * thr * (0.5 + 0.5 * math.sin(tt * 3.3)) + 0.2 * flat,
            # (the stalk flops over to its side across the back, draped down onto the ground beside it)
            "stalk": [(0.12 * jerk - 0.12 * flat + 0.12 * math.sin(tt * 2.6 - k) * thr,
                       (0.62 - 0.1 * k) * flat * sl + 0.22 * math.sin(tt * 2.1 - k * 0.9) * thr) for k in range(3)],
            "b_pitch": -0.1 * flat, "b_roll": 0.35 * flat * sl, "bulbjaw": 0.35 * flat + 0.3 * thr * max(0.0, math.sin(tt * 4.0)),
            "ovi": (0.9 * gf, 0.4 * flat * sl + 0.2 * math.sin(tt * 2.5) * thr),
            "breathe": 0.03 * math.sin(tt * 4.0) * thr - 0.02 * flat}


# [name, pose fn, frames, fps, loop, duration (s, one-shots) or period (s, loops)]
CYCLES = [
    ("idle", pose_idle, 32, 10, True, IDLE_T),
    ("walk", pose_walk, 24, 0, True, WALK["period"]),
    ("charge", pose_charge, 20, 0, True, CHARGE["period"]),
    ("pin", pose_pin, 30, 10, True, PIN_T),
    ("swipe_r", lambda P, t: pose_swipe(P, t, 1.0), 32, 30, False, SWIPE_T),
    ("swipe_l", lambda P, t: pose_swipe(P, t, -1.0), 32, 30, False, SWIPE_T),
    ("slam", pose_slam, 61, 30, False, SLAM_T),
    ("death", pose_death, 51, 20, False, DEATH_T),
    # (after the rest, so the cycles above keep their places) the swipes on the move, the claw shield,
    # the dash
    ("swipe_rm", lambda P, t: pose_swipe(P, t, 1.0, True), 32, 30, False, SWIPE_T),
    ("swipe_lm", lambda P, t: pose_swipe(P, t, -1.0, True), 32, 30, False, SWIPE_T),
    ("guard", pose_guard, 32, 20, True, GUARD_T),
    ("guard_walk", pose_guard_walk, 24, 0, True, WALK["period"]),
    ("dash", pose_dash, 16, 30, False, DASH_T),
    ("hswipe_r", lambda P, t: pose_hswipe(P, t, 1.0), 48, 30, False, HSWIPE_T),
    ("hswipe_l", lambda P, t: pose_hswipe(P, t, -1.0), 48, 30, False, HSWIPE_T),
]


def author_actions(arm):
    P = Poser(arm)
    sc = bpy.context.scene
    first = 1
    for name, fn, n, fps, loop, dur in CYCLES:
        P.loose = name.startswith("death")  # (every death variant: grappler_v5 DEATHS)
        act = vatlib.new_action(arm, "G_" + name)
        for k in range(n + (1 if loop else 0)):
            arg = (k % n) / n if loop else dur * k / (n - 1)
            P.pose(fn(P, arg))
            P.rig.key(first + k)
        act["vat_first"] = first
        act["vat_frames"] = n
        act["vat_loop"] = loop
        act["vat_fps"] = fps
        act["vat_len"] = dur
        first += n + 8
        print("ACTION", name, n)
    sc.frame_start = 1
    sc.frame_end = first
    sc.render.fps = 30



# --- the texture: Meshy's surface baked onto v3's own UVs ------------------------------------------
TEX = int(os.environ.get("V3_TEX", "2048"))  # (V3_TEX: a quick low-res try; the Developer's friend: "could use a better texture" - 1024 went soft up close)
TEX_PNG = os.environ.get("V3_TEXPNG") or os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v3_albedo.png")
AO_DIST = 0.7  # (m: the occlusion's reach - the wrinkles, folds and ribbing, not the big masses)
AO_K = 0.82  # (how much of it is multiplied into the colour: the folds a little deeper)
UV_SMOOTH = 4  # (smoothing passes before the unwrap: 60 all but swallowed the cones and spines - their texels; 0: 9.7k vertices)
UV_ANGLE = 80.0  # (deg: smart_project's island split; on this surface the angle hardly matters, the smoothing does)


def _islands_true_scale(me):
    """Each UV island scaled about its middle to its faces' real area (uv.average_islands_scale
    collapsed them here: headless, its layout came back near-empty and overlapping)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    ul = bm.loops.layers.uv.active
    par = list(range(len(bm.faces)))

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a

    for e in bm.edges:
        if len(e.link_loops) != 2:
            continue
        l1, l2 = e.link_loops
        if (l1[ul].uv - l2.link_loop_next[ul].uv).length < 1e-5 and (l1.link_loop_next[ul].uv - l2[ul].uv).length < 1e-5:
            a, b = find(l1.face.index), find(l2.face.index)
            if a != b:
                par[a] = b
    isl = {}
    for f in bm.faces:
        isl.setdefault(find(f.index), []).append(f)
    for fs in isl.values():
        a3 = sum(f.calc_area() for f in fs)
        a2 = 0.0
        for f in fs:
            u = [l[ul].uv for l in f.loops]
            for k in range(1, len(u) - 1):
                a2 += abs((u[k] - u[0]).cross(u[k + 1] - u[0])) * 0.5
        if a2 < 1e-12:
            continue
        sc = math.sqrt(a3 / a2)
        n = sum(len(f.loops) for f in fs)
        cen = Vector((sum(l[ul].uv.x for f in fs for l in f.loops) / n, sum(l[ul].uv.y for f in fs for l in f.loops) / n))
        for f in fs:
            for l in f.loops:
                l[ul].uv = cen + (l[ul].uv - cen) * sc
    bm.to_mesh(me)
    bm.free()
    print("UV islands %d scaled to their real areas" % len(isl))


def unwrap_split(me, col, vc):
    """v3's own UV layout (Meshy's is hundreds of slivers: no use to a decimated surface), and a
    vertex per (vertex, uv) so a UV seam is two vertices (the game: one uv a vertex). The copies
    stand at the same place: the weights tie them (soft_weights). Returns the mesh, its colours,
    vertex-colour flags and each vertex's uv."""
    # (unwrapped on a smoothed copy - the same faces, gentler normals: fewer, bigger islands, so
    # fewer seam vertices (~8.7k against ~10.4k); its UVs then go onto the real faces)
    sm = me.copy()
    bm = bmesh.new()
    bm.from_mesh(sm)
    for _ in range(UV_SMOOTH):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(sm)
    bm.free()
    ob = bpy.data.objects.new("unwrap_tmp", sm)
    bpy.context.scene.collection.objects.link(ob)
    for o in list(bpy.context.scene.objects):
        if o is not None and o != ob:
            o.select_set(False)
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if not sm.uv_layers:
        sm.uv_layers.new(name="TexUV")
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(UV_ANGLE), island_margin=0.004, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    # (the islands' sizes, though, from the real surface: the smoothing all but swallowed the cones
    # and spines, and their islands came out a few texels each - no room for any detail on them)
    for v, w in zip(sm.vertices, me.vertices):
        v.co = w.co
    sm.update()
    _islands_true_scale(sm)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    uvl = sm.uv_layers.active.data
    key = {}
    verts, cols, vcs, vuv, faces = [], [], [], [], []
    for f in me.polygons:
        ids = []
        for li in f.loop_indices:
            v = me.loops[li].vertex_index
            uv = uvl[li].uv.copy()
            k = (v, round(uv.x * 8192), round(uv.y * 8192))
            if k not in key:
                key[k] = len(verts)
                verts.append(me.vertices[v].co.copy())
                cols.append(col[v])
                vcs.append(vc[v])
                vuv.append(uv)
            ids.append(key[k])
        faces.append(ids)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(sm)
    out = bpy.data.meshes.new("Grappler")
    out.from_pydata([tuple(v) for v in verts], [], faces)
    out.validate()
    assert len(out.vertices) == len(verts)
    # (the winding kept as it came: see split_colours)
    ul = out.uv_layers.new(name="TexUV")
    for li, lp in enumerate(out.loops):
        ul.data[li].uv = vuv[lp.vertex_index]
    print("UNWRAP %d -> %d verts (uv seams)" % (len(me.vertices), len(verts)))
    return out, cols, vcs, vuv


def warm_source(src):
    """Meshy's material on the 1.2M source rebuilt for the bake (the Developer 2026-10-15: "the color
    is lore accurate, but you could add slightly warmer tones as highlights or something to vary
    it"): its own albedo, on the pale flesh only (the black chitin left black), varied in 3D (no
    UV seams: worked out on the source, then baked down) by
    - broad warm patches (two noises in object space): peach over the cream;
    - warm highlights on what bulges out (Cycles pointiness);
    - warm, ruddier shading down in the folds (short-range AO).
    """
    img = bpy.data.images.load(SRC_TEX, check_existing=True)
    m = bpy.data.materials.new("meshy_warm")
    m.use_nodes = True
    nt = m.node_tree
    N = nt.nodes
    L = nt.links
    bsdf = N["Principled BSDF"]
    uv = N.new("ShaderNodeUVMap")
    uv.uv_map = src.data.uv_layers.active.name
    tex = N.new("ShaderNodeTexImage")
    tex.image = img
    L.new(uv.outputs["UV"], tex.inputs["Vector"])
    tc = N.new("ShaderNodeTexCoord")

    def noise(scale, lo, hi, seed):
        nz = N.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = scale
        nz.inputs["Detail"].default_value = 3.0
        nz.inputs["Roughness"].default_value = 0.55
        if "W" in nz.inputs:
            nz.noise_dimensions = '4D'
            nz.inputs["W"].default_value = seed
        L.new(tc.outputs["Object"], nz.inputs["Vector"])
        mr = N.new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = lo
        mr.inputs["From Max"].default_value = hi
        L.new(nz.outputs["Fac"], mr.inputs["Value"])
        return mr.outputs["Result"]

    def mx(a, b, fac, mode='MIX'):
        n = N.new("ShaderNodeMix")
        n.data_type = 'RGBA'
        n.blend_type = mode
        n.clamp_result = True
        L.new(fac, n.inputs["Factor"]) if not isinstance(fac, float) else None
        if isinstance(fac, float):
            n.inputs["Factor"].default_value = fac
        L.new(a, n.inputs[6]) if not isinstance(a, tuple) else None
        if isinstance(a, tuple):
            n.inputs[6].default_value = a
        L.new(b, n.inputs[7]) if not isinstance(b, tuple) else None
        if isinstance(b, tuple):
            n.inputs[7].default_value = b
        return n.outputs[2]

    def sub_one(a):
        n = N.new("ShaderNodeMath")
        n.operation = 'SUBTRACT'
        n.inputs[0].default_value = 1.0
        L.new(a, n.inputs[1])
        return n.outputs[0]

    def mul(a, k):
        n = N.new("ShaderNodeMath")
        n.operation = 'MULTIPLY'
        n.use_clamp = True
        L.new(a, n.inputs[0])
        if isinstance(k, float):
            n.inputs[1].default_value = k
        else:
            L.new(k, n.inputs[1])
        return n.outputs[0]

    # the pale flesh only (the black chitin, the teeth and lips left as Meshy made them)
    bw = N.new("ShaderNodeRGBToBW")
    L.new(tex.outputs["Color"], bw.inputs["Color"])
    pale = N.new("ShaderNodeMapRange")
    pale.inputs["From Min"].default_value = 0.25
    pale.inputs["From Max"].default_value = 0.45
    L.new(bw.outputs["Val"], pale.inputs["Value"])
    pale = pale.outputs["Result"]
    # broad warm patches: a big slow one (~6 m) and a smaller blotchy one (~2 m) (object space:
    # load_source stood it in the game's metres)
    big = noise(0.17, 0.4, 0.62, 1.3)
    blot = noise(0.5, 0.48, 0.66, 7.7)
    mxp = N.new("ShaderNodeMath")
    mxp.operation = 'MAXIMUM'
    L.new(big, mxp.inputs[0])
    L.new(mul(blot, 0.7), mxp.inputs[1])
    warm_k = mul(mul(mxp.outputs[0], pale), 1.0)
    c = mx(tex.outputs["Color"], (1.0, 0.7, 0.55, 1.0), warm_k, 'MULTIPLY')
    # warm highlights on the bulges (pointiness ~0.5 flat, more on convex)
    geo = N.new("ShaderNodeNewGeometry")
    hl = N.new("ShaderNodeMapRange")
    hl.inputs["From Min"].default_value = 0.52
    hl.inputs["From Max"].default_value = 0.6
    L.new(geo.outputs["Pointiness"], hl.inputs["Value"])
    c = mx(c, (1.0, 0.78, 0.62, 1.0), mul(mul(hl.outputs["Result"], pale), 0.7))
    # ruddier in the folds
    ao = N.new("ShaderNodeAmbientOcclusion")
    ao.only_local = True
    ao.inputs["Distance"].default_value = 0.6
    inv = N.new("ShaderNodeMath")
    inv.operation = 'SUBTRACT'
    inv.inputs[0].default_value = 1.0
    L.new(ao.outputs["AO"], inv.inputs[1])
    fold = N.new("ShaderNodeMapRange")
    fold.inputs["From Min"].default_value = 0.15
    fold.inputs["From Max"].default_value = 0.7
    L.new(inv.outputs[0], fold.inputs["Value"])
    c = mx(c, (0.72, 0.4, 0.38, 1.0), mul(mul(fold.outputs["Result"], pale), 0.85), 'MULTIPLY')
    # The black chitin (the Developer: "the claws and black bits don't have any texture ... just
    # solid"): its ribbing is Meshy's geometry, not its colours - so its ridges (pointiness) lit
    # to a pale slate, its grooves (the folds) near black, broad patches between blue-slate and a
    # brownish black
    dark = N.new("ShaderNodeMath")
    dark.operation = 'SUBTRACT'
    dark.inputs[0].default_value = 1.0
    L.new(pale, dark.inputs[1])
    dark = dark.outputs[0]
    cvar = noise(0.35, 0.4, 0.66, 3.3)
    c = mx(c, (1.25, 0.95, 0.72, 1.0), mul(mul(cvar, dark), 0.7), 'MULTIPLY')
    rg = N.new("ShaderNodeMapRange")
    rg.inputs["From Min"].default_value = 0.5
    rg.inputs["From Max"].default_value = 0.57
    L.new(geo.outputs["Pointiness"], rg.inputs["Value"])
    c = mx(c, (0.34, 0.38, 0.4, 1.0), mul(mul(rg.outputs["Result"], dark), 0.75))
    c = mx(c, (0.25, 0.25, 0.27, 1.0), mul(mul(fold.outputs["Result"], dark), 0.85), 'MULTIPLY')
    # The black cones and the spines' tips up on the body (the Developer: "need texture on the black
    # triangly pointy bits sticking out its body and on those spines"): smooth on Meshy, nothing for
    # the ridges above to find - growth rings up them (wave bands in height, warped), mottled slate /
    # brown-black, lighter glossy streaks along them
    sxyz = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sxyz.inputs["Vector"])
    up = N.new("ShaderNodeMapRange")
    up.inputs["From Min"].default_value = 7.8
    up.inputs["From Max"].default_value = 8.4
    L.new(sxyz.outputs["Z"], up.inputs["Value"])
    horn = mul(up.outputs["Result"], dark)
    wv = N.new("ShaderNodeTexWave")
    wv.wave_type = 'BANDS'
    wv.bands_direction = 'Z'
    wv.inputs["Scale"].default_value = 0.9
    wv.inputs["Distortion"].default_value = 3.0
    wv.inputs["Detail"].default_value = 3.0
    L.new(tc.outputs["Object"], wv.inputs["Vector"])
    rings = N.new("ShaderNodeMapRange")
    rings.inputs["From Min"].default_value = 0.35
    rings.inputs["From Max"].default_value = 0.85
    L.new(wv.outputs["Fac"], rings.inputs["Value"])
    c = mx(c, (0.3, 0.33, 0.35, 1.0), mul(mul(rings.outputs["Result"], horn), 0.55))
    mot = noise(1.4, 0.35, 0.7, 5.1)
    c = mx(c, (1.3, 0.95, 0.7, 1.0), mul(mul(mot, horn), 0.6), 'MULTIPLY')
    st = N.new("ShaderNodeTexWave")
    st.wave_type = 'BANDS'
    st.bands_direction = 'X'
    st.inputs["Scale"].default_value = 6.0
    st.inputs["Distortion"].default_value = 9.0
    L.new(tc.outputs["Object"], st.inputs["Vector"])
    strk = N.new("ShaderNodeMapRange")
    strk.inputs["From Min"].default_value = 0.8
    strk.inputs["From Max"].default_value = 0.98
    L.new(st.outputs["Fac"], strk.inputs["Value"])
    c = mx(c, (0.42, 0.45, 0.47, 1.0), mul(mul(strk.outputs["Result"], horn), 0.6))
    c = mx(c, (0.05, 0.05, 0.06, 1.0), mul(mul(sub_one(rings.outputs["Result"]), horn), 0.35))
    # Meshy's own hot-pink lips round its grin (under and beside the built one): muted flesh
    sp = N.new("ShaderNodeSeparateColor")
    L.new(tex.outputs["Color"], sp.inputs["Color"])
    rd = N.new("ShaderNodeMath")
    rd.operation = 'SUBTRACT'
    L.new(sp.outputs[0], rd.inputs[0])
    L.new(sp.outputs[1], rd.inputs[1])
    rm = N.new("ShaderNodeMapRange")
    rm.inputs["From Min"].default_value = 0.25
    rm.inputs["From Max"].default_value = 0.45
    L.new(rd.outputs[0], rm.inputs["Value"])
    c = mx(c, (0.42, 0.24, 0.24, 1.0), mul(rm.outputs["Result"], 0.75))
    L.new(c, bsdf.inputs["Base Color"])
    src.data.materials.clear()
    src.data.materials.append(m)
    return m


def _fill(a, holes, good, size):
    """The texels in `holes` (flat index masks) replaced by the mean of the `good` ones round them
    (normalized box blurs, wider until every hole has some)."""
    import numpy as np
    img = a.reshape(size, size, 4)
    hm = holes.reshape(size, size)
    gm = good.reshape(size, size).astype(np.float32)

    def box(x, r):
        c = np.cumsum(np.cumsum(np.pad(x, ((r + 1, r), (r + 1, r)) + ((0, 0),) * (x.ndim - 2)), 0), 1)
        return c[2 * r + 1:, 2 * r + 1:] - c[:-2 * r - 1, 2 * r + 1:] - c[2 * r + 1:, :-2 * r - 1] + c[:-2 * r - 1, :-2 * r - 1]

    left = hm.copy()
    for r in (4, 10, 24, 60):
        if not left.any():
            break
        num = box(img[..., :3] * gm[..., None], r)
        den = box(gm, r)
        ok = left & (den > 0.5)
        img[..., :3][ok] = num[ok] / den[ok][:, None]
        left &= ~ok
    return img.reshape(-1, 4)


def bake_texture(ob, src):
    """Meshy's albedo and its own short-range occlusion (the wrinkles and folds, from the 1.2M
    surface: selected-to-active, cast from just outside v3's surface back onto Meshy's), multiplied
    into TEX_PNG. Cycles, headless."""
    import numpy as np
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.35  # (0.15 / 0.6 tried: missed Meshy where the cut surface stands off it - streaks)
    sc.render.bake.max_ray_distance = 0.9
    sc.render.bake.margin = 6
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.light_settings.distance = AO_DIST
    imgs = {}
    warm_source(src)
    mat = bpy.data.materials.new("bake_target")
    mat.use_nodes = True
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "TexUV"
    nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for o in list(bpy.context.scene.objects):
        if o is not None:
            o.select_set(False)
    src.hide_render = False
    src.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    # (a texel whose ray misses Meshy keeps the image's own colour: magenta / white mark the misses -
    # the cut-down cones and spine tips don't sit close enough on Meshy's thin ones, and those came
    # out flat black; a second, wider-reaching albedo bake fills them, v3's own colour after that)
    for name, kind, samples, cage, reach in (("albedo", 'DIFFUSE', 4, 0.35, 0.9), ("albedo_far", 'DIFFUSE', 4, 1.2, 3.0), ("ao", 'AO', 64, 0.35, 0.9)):
        # (the albedo in a byte image as ever: its pixels come back as the PNG will hold them; a float
        # one came back linear and the body came out orange)
        img = bpy.data.images.new("grappler_v3_" + name, TEX, TEX, alpha=False, float_buffer=(kind != 'DIFFUSE'))
        img.generated_color = (1.0, 0.0, 1.0, 1.0) if kind == 'DIFFUSE' else (1.0, 1.0, 1.0, 1.0)
        if name == "ao":
            img.colorspace_settings.name = "Non-Color"
        tex.image = img
        nt.nodes.active = tex
        sc.cycles.samples = samples
        sc.render.bake.cage_extrusion = cage
        sc.render.bake.max_ray_distance = reach
        if kind == 'DIFFUSE':
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'})
        else:
            bpy.ops.object.bake(type='AO')
        imgs[name] = img
        print("BAKED", name)
    sc.render.bake.cage_extrusion = 0.35
    sc.render.bake.max_ray_distance = 0.9
    # where Meshy itself is black (its albedo's value: the chitin highlights above lift it, so the
    # baked colour can't tell)
    img_src = bpy.data.images.load(SRC_TEX, check_existing=True)
    km = bpy.data.materials.new("black_mask")
    km.use_nodes = True
    kt = km.node_tree
    for nd in list(kt.nodes):
        kt.nodes.remove(nd)
    ko = kt.nodes.new("ShaderNodeOutputMaterial")
    ke = kt.nodes.new("ShaderNodeEmission")
    ku = kt.nodes.new("ShaderNodeUVMap")
    ku.uv_map = src.data.uv_layers.active.name
    kx = kt.nodes.new("ShaderNodeTexImage")
    kx.image = img_src
    kt.links.new(ku.outputs["UV"], kx.inputs["Vector"])
    kb = kt.nodes.new("ShaderNodeRGBToBW")
    kt.links.new(kx.outputs["Color"], kb.inputs["Color"])
    kr = kt.nodes.new("ShaderNodeMapRange")
    kr.inputs["From Min"].default_value = 0.25
    kr.inputs["From Max"].default_value = 0.15
    kt.links.new(kb.outputs["Val"], kr.inputs["Value"])
    kt.links.new(kr.outputs["Result"], ke.inputs["Strength"])
    kt.links.new(ke.outputs["Emission"], ko.inputs["Surface"])
    src.data.materials.clear()
    src.data.materials.append(km)
    kimg = bpy.data.images.new("grappler_v3_black", TEX, TEX, alpha=False, float_buffer=True)
    kimg.colorspace_settings.name = "Non-Color"
    tex.image = kimg
    nt.nodes.active = tex
    sc.cycles.samples = 1
    bpy.ops.object.bake(type='EMIT')
    print("BAKED black mask")
    # v3's own vertex colours, flat (EMIT, not from Meshy): where they're cream the texture may not
    # be black (allowed_dark: black there is a fleck)
    sc.render.bake.use_selected_to_active = False
    vm = bpy.data.materials.new("vc_emit")
    vm.use_nodes = True
    vt = vm.node_tree
    for nd in list(vt.nodes):
        vt.nodes.remove(nd)
    vo = vt.nodes.new("ShaderNodeOutputMaterial")
    em = vt.nodes.new("ShaderNodeEmission")
    va = vt.nodes.new("ShaderNodeVertexColor")
    va.layer_name = "Col"
    vt.links.new(va.outputs["Color"], em.inputs["Color"])
    vt.links.new(em.outputs["Emission"], vo.inputs["Surface"])
    vtex = vt.nodes.new("ShaderNodeTexImage")
    vimg = bpy.data.images.new("grappler_v3_vc", TEX, TEX, alpha=False, float_buffer=True)
    vimg.colorspace_settings.name = "Non-Color"
    vtex.image = vimg
    vt.nodes.active = vtex
    ob.data.materials.clear()
    ob.data.materials.append(vm)
    sc.cycles.samples = 1
    bpy.ops.object.bake(type='EMIT')
    sc.render.bake.use_selected_to_active = True
    print("BAKED vc")
    a = np.array(imgs["albedo"].pixels[:], dtype=np.float32).reshape(-1, 4)
    o = np.array(imgs["ao"].pixels[:], dtype=np.float32).reshape(-1, 4)[:, :1]
    v = np.array(vimg.pixels[:], dtype=np.float32).reshape(-1, 4)[:, :3]
    a2 = np.array(imgs["albedo_far"].pixels[:], dtype=np.float32).reshape(-1, 4)

    def missed(x):
        return (x[:, 0] > 0.99) & (x[:, 1] < 0.01) & (x[:, 2] > 0.99)

    m1 = missed(a)
    a[m1] = a2[m1]
    m2 = missed(a)
    a[m2, :3] = np.clip(v[m2], 0.0, 1.0)  # (v3's own colour: sRGB, as the albedo's pixels)
    print("MISSES %d texels refilled from the wider bake, %d from v3's colour" % (int(m1.sum() - m2.sum()), int(m2.sum())))
    vl = v @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    al = a[:, :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    kblk = np.array(kimg.pixels[:], dtype=np.float32).reshape(-1, 4)[:, 0]
    fleck = (vl > 0.35) & ((kblk > 0.5) | (al < 0.06))
    cov = v.sum(1) > 0.003
    good = cov & ~fleck
    print("FLECKS %d texels (%.2f %% of the covered)" % (fleck.sum(), 100.0 * fleck.sum() / max(cov.sum(), 1)))
    fill_later = (fleck, good)  # (filled after the occlusion: deep in their folds, it darkened them back)
    k = 1.0 - AO_K + AO_K * np.clip(o, 0.0, 1.0) ** 1.3
    # (a byte sRGB image's pixels come as linear floats: occlusion multiplies light, so in linear)
    a[:, :3] = a[:, :3] * k
    a = _fill(a, fill_later[0], fill_later[1], TEX)
    o[fill_later[0]] = 1.0  # (and not wet as a crevice)
    # (alpha: how wet - the swarm shader's sheen (tx.a): the black chitin glossy, the cream bone and
    # muscle damp, the crevices wetter)
    lumv = a[:, 0] * 0.2126 + a[:, 1] * 0.7152 + a[:, 2] * 0.0722
    a[:, 3] = np.clip(0.18 + 0.4 * (lumv < 0.04) + 0.25 * (1.0 - np.clip(o[:, 0], 0.0, 1.0)), 0.0, 1.0)
    out = bpy.data.images.new("grappler_v3_albedo", TEX, TEX, alpha=True)
    out.pixels[:] = a.ravel().tolist()
    out.filepath_raw = TEX_PNG
    out.file_format = 'PNG'
    out.save()
    print("TEXTURE ->", TEX_PNG)
    ob.data.materials.clear()
    return out


def vcol_from_texture(ob, img):
    """Each vertex's colour (Col: what the game draws past the texture's fade, tex_fade, and on the
    lower LODs) from the baked texture itself, blurred (an 1/8 size mean): the far look the same as
    the near, so the texture fading out isn't a change of colour (the Developer 2026-10-16: the
    Grappler "popped in to a higher texture quality very close"). The grin's own colours kept."""
    import numpy as np
    W = img.size[0]
    px = np.array(img.pixels[:], dtype=np.float32).reshape(W, W, 4)[..., :3]
    f = 8
    small = px.reshape(W // f, f, W // f, f, 3).mean(axis=(1, 3))
    n = W // f
    me = ob.data
    vc = [d.value for d in me.attributes["vcflag"].data] if "vcflag" in me.attributes else [0.0] * len(me.vertices)
    uv = [None] * len(me.vertices)
    for lp, d in zip(me.loops, me.uv_layers["TexUV"].data):
        uv[lp.vertex_index] = d.uv
    ca = me.color_attributes["Col"]
    k = 0
    for i, u in enumerate(uv):
        if u is None or vc[i] > 0.5:
            continue
        x = min(n - 1, max(0, int(u.x * n)))
        y = min(n - 1, max(0, int(u.y * n)))
        c = small[y, x]
        old = ca.data[i].color
        ca.data[i].color = (float(c[0]), float(c[1]), float(c[2]), old[3])
        k += 1
    print("VCOL from the texture: %d vertices" % k)


# The claws made a pair and a little longer (the Developer 2026-10-16: "test equalising the
# grapplers claws and making them sliiightly longer to make them able to melee more easily"): the
# CLAW_KEEP side's pincer copied, mirrored, over the other's (Meshy made them different), both
# stretched CLAW_LEN along their length from the wrist. "" leaves them as Meshy made them.
CLAW_KEEP = os.environ.get("V3_CLAW_KEEP", "R")  # (the long blade both sides: the Developer picked it, 2026-10-16)
CLAW_LEN = float(os.environ.get("V3_CLAW_LEN", "1.12"))
# (the matched blades at rest went through the front legs at their roots: each set out CLAW_OUT m and
# up CLAW_UP m, its arm stretched with it from the shoulder and its wrist pivot moved: 138 leg
# vertices inside the blades at rest -> 4)
CLAW_OUT = 1.8
CLAW_UP = 1.0


def pair_claws(ob, keep=None, length=None):
    keep = CLAW_KEEP if keep is None else keep
    length = CLAW_LEN if length is None else length
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    gl = bm.verts.layers.int["grp"]
    pl = bm.verts.layers.float["part"]
    cl = bm.verts.layers.float_color["Col"]
    dl = bm.verts.layers.deform.active
    ul = bm.loops.layers.uv["TexUV"]
    vg = {g.name: g.index for g in ob.vertex_groups}
    if keep in ("L", "R"):
        src_g, dst_g = (GV_CLUB_L, GV_CLUB_R) if keep == "L" else (GV_CLUB_R, GV_CLUB_L)
        src_b, dst_b = ("club.L", "club.R") if keep == "L" else ("club.R", "club.L")
        # the other pincer out (faces all on it; its verts after)
        gone = [v for v in bm.verts if v[gl] == dst_g]
        bmesh.ops.delete(bm, geom=gone, context='VERTS')
        bm.verts.ensure_lookup_table()
        src = [v for v in bm.verts if v[gl] == src_g]
        nv = {}
        for v in src:
            n = bm.verts.new(Vector((-v.co.x, v.co.y, v.co.z)), v)  # (copies its layers)
            n[gl] = dst_g
            d = n[dl]
            w = d.get(vg[src_b], 1.0)
            d.clear()
            d[vg[dst_b]] = w
            nv[v] = n
        faces = {f for v in src for f in v.link_faces if all(x in nv for x in f.verts)}
        made = 0
        for f in faces:
            loops = list(f.loops)
            nf = bm.faces.new([nv[l.vert] for l in reversed(loops)], f)  # (mirrored: wound back)
            for nl, ol in zip(nf.loops, reversed(loops)):
                nl[ul].uv = ol[ul].uv.copy()
            made += 1
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context='VERTS')  # (the copied rim's verts with no whole face: no uv)
        print("CLAWS paired: %s's pincer mirrored over the other (%d verts, %d faces, %d loose dropped)" % (keep, len(src), made, len(loose)))
    if length != 1.0:
        bm.verts.ensure_lookup_table()
        for s_, gv in ((-1, GV_CLUB_L), (1, GV_CLUB_R)):
            pts = [v for v in bm.verts if v[gl] == gv]
            if not pts:
                continue
            w = V(WRIST[s_])
            tip = max(pts, key=lambda v: (v.co - w).length).co.copy()
            d = (tip - w).normalized()
            for v in pts:
                a = (v.co - w).dot(d)
                if a > 0.0:
                    v.co += d * a * (length - 1.0)
        print("CLAWS %.2fx longer from the wrist" % length)
    if keep in ("L", "R") and (CLAW_OUT or CLAW_UP):
        bm.verts.ensure_lookup_table()
        for s_, gc, ga in ((-1, GV_CLUB_L, GV_ARM_L), (1, GV_CLUB_R, GV_ARM_R)):
            o = V((CLAW_OUT * s_, CLAW_UP, 0.0)) - V((0.0, 0.0, 0.0))
            sh = V(mirror_x(SHOULDER, s_))
            w = V(WRIST[s_])
            for v in bm.verts:
                if v[gl] == gc:
                    v.co += o
                elif v[gl] == ga:
                    t = max(0.0, min(1.0, (v.co - sh).dot(w - sh) / max((w - sh).length_squared, 1e-6)))
                    v.co += o * t
        arm = ob.parent
        if arm is not None and arm.type == 'ARMATURE':
            bpy.context.view_layer.objects.active = arm
            bpy.ops.object.mode_set(mode='EDIT')
            for s_, sn in ((-1, "L"), (1, "R")):
                o = V((CLAW_OUT * s_, CLAW_UP, 0.0)) - V((0.0, 0.0, 0.0))
                eb = arm.data.edit_bones
                eb["arm." + sn].tail = eb["arm." + sn].tail + o
                eb["club." + sn].head = eb["club." + sn].head + o
                eb["club." + sn].tail = eb["club." + sn].tail + o
            bpy.ops.object.mode_set(mode='OBJECT')
        print("CLAWS set out %.1f m, up %.1f m (arms stretched, wrists moved)" % (CLAW_OUT, CLAW_UP))
    bm.to_mesh(me)
    bm.free()
    me.update()


def cap_holes(ob, split=True):
    """Close the open rims pair_claws leaves (the Developer 0.6.7 bug report #10, 2026-10-22: "I
    think grapplers might have see through shoulder spike things"): the deleted pincer's faces took
    the shoulder's, arm's and front leg's round its root with them, the mirrored pincer's root is open,
    and set out / up (CLAW_OUT, CLAW_UP) each pincer tore off the colour-split copies it shared with
    the arm and leg - holes into the hollow shell at both shoulders, seen as see-through. Each rim of
    the welded shell (the grin's own quads left out) is cut into runs by moving piece (lod_class: a
    pincer, a leg, the rest - so no cap is stretched between a pincer and its arm when it swings), and
    each run of 3+ is closed by a cap of its own new vertices (copies of the rim's: the same weights,
    groups and part; no edge shared, so the rim's smooth normals are untouched), wound as the shell,
    the rim's own mean vertex colour (the far look) and one texel over it (the middle of the
    neighbouring face of that piece nearest that colour). Nothing else moves. Then once more unsplit (split
    False): the little gaps left between two pieces' caps where a pincer tore off its neighbours
    closed whole. Idempotent: no rims, no caps."""
    me = ob.data
    vc = [d.value for d in me.attributes["vcflag"].data] if "vcflag" in me.attributes else [0.0] * len(me.vertices)
    grp = [d.value for d in me.attributes["grp"].data]
    # (the welded view: where the holes are)
    w = bmesh.new()
    w.from_mesh(me)
    w.verts.ensure_lookup_table()
    bmesh.ops.delete(w, geom=[v for v in w.verts if vc[v.index] > 0.5], context='VERTS')
    bmesh.ops.remove_doubles(w, verts=w.verts, dist=1e-4)
    wgl = w.verts.layers.int["grp"]
    nxt = {}
    for e in w.edges:
        if not e.is_boundary:
            continue
        f = e.link_faces[0]
        for lp in f.loops:
            if lp.edge == e:
                a, b = lp.vert, lp.link_loop_next.vert  # (the face runs a -> b; the cap b -> a)
                nxt.setdefault(b, []).append(a)
                break
    rims = []
    used = set()
    for start in list(nxt):
        for first in nxt[start]:
            if (start, first) in used:
                continue
            loop = [start]
            cur, nx = start, first
            closed = False
            while (cur, nx) not in used:
                used.add((cur, nx))
                if nx == start:
                    closed = True
                    break
                loop.append(nx)
                cand = [x for x in nxt.get(nx, []) if (nx, x) not in used]
                if not cand:
                    break
                cur, nx = nx, cand[0]
            lone = len(loop) == 3 and any(set(f.verts) == set(loop) for f in loop[0].link_faces)
            if closed and len(loop) >= 3 and not lone:  # (an open chain: a flap of a face hanging off the shell; lone: a loose triangle - not holes)
                rims.append([(v.co.copy(), lod_class(v[wgl])) for v in loop])
    w.free()
    if not rims:
        print("CAPS none (no open rims)")
        return 0
    # (each rim into runs of one moving piece, in rim order)
    runs = []
    for rim in rims:
        cls = [c for _, c in rim]
        if len(set(cls)) == 1 or not split:
            runs.append(rim)
            continue
        k0 = next(i for i in range(len(rim)) if cls[i] != cls[i - 1])
        rot = rim[k0:] + rim[:k0]
        cur = [rot[0]]
        for p in rot[1:]:
            if p[1] == cur[-1][1]:
                cur.append(p)
            else:
                runs.append(cur)
                cur = [p]
        runs.append(cur)
    runs = [r for r in runs if len(r) >= 3]
    kd = KDTree(len(me.vertices))
    for v in me.vertices:
        if vc[v.index] < 0.5:
            kd.insert(v.co, v.index)
    kd.balance()
    if "capflag" not in me.attributes:  # (the caps' own vertices: skin_caps lays them on the shoulder plates' grey)
        me.attributes.new("capflag", 'FLOAT', 'POINT')
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    cl = bm.verts.layers.float_color["Col"]
    ul = bm.loops.layers.uv["TexUV"]
    capl = bm.verts.layers.float["capflag"]
    made_f = made_v = 0
    for run in runs:
        bm.verts.ensure_lookup_table()  # (the caps' new vertices go on the end: the old indices hold)
        reps = [bm.verts[kd.find(co)[1]] for co, _ in run]
        cls = run[0][1]
        # (the colour: the rim's own, its vertices' mean; the texel: the middle of the face beside
        # the run, of the same piece and not a sliver, whose colour is nearest it)
        col = [sum(r[cl][k] for r in reps) / len(reps) for k in range(3)]
        side = {f for r in reps for f in r.link_faces if lod_class(grp[f.verts[0].index]) == cls} or set(reps[0].link_faces)
        amax = max(f.calc_area() for f in side)

        def off(f):
            return sum((sum(v[cl][k] for v in f.verts) / len(f.verts) - col[k]) ** 2 for k in range(3))
        bf = min((f for f in side if f.calc_area() >= 0.25 * amax), key=off)
        uv = Vector((0.0, 0.0))
        for lp in bf.loops:
            uv += lp[ul].uv
        uv /= len(bf.loops)
        new = []
        for (co, _), r in zip(run, reps):
            n = bm.verts.new(co, r)  # (its layers: weights, grp, part, surf, vcflag)
            n[cl] = (col[0], col[1], col[2], r[cl][3])
            n[capl] = 1.0
            new.append(n)
        try:
            f = bm.faces.new(new, bf)
        except ValueError:
            bmesh.ops.delete(bm, geom=new, context='VERTS')
            continue
        f.smooth = True
        res = bmesh.ops.triangulate(bm, faces=[f], quad_method='BEAUTY', ngon_method='BEAUTY')
        for tf in res["faces"]:
            tf.smooth = True
            for lp in tf.loops:
                lp[ul].uv = uv
            made_f += 1
        made_v += len(new)
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("CAPS %d rims -> %d runs capped: %d tris, %d verts%s" % (len(rims), len(runs), made_f, made_v, "" if split else " (the gaps between)"))
    if split:
        made_f += cap_holes(ob, split=False)
    return made_f


def orient_seen(ob):
    """Wind every face the way it is seen (the 0.6.7 bug report #10 too): a face that is seen from
    outside on its back - a cap's triangle where its rim twists, the arm's wrist collar folded over
    where pair_claws set the pincers out - is turned round (its winding only: nothing moves), so the
    game's lighting (the VAT's normals) shades it as a surface instead of a dark inside. Seen: rays from
    a sphere of viewpoints 40 m out (above the ground) over the whole body, in the rest pose; a face
    hit on its back more than twice as often as on its front (3+ times) is flipped. Returns how many."""
    from mathutils.bvhtree import BVHTree
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    bvh = BVHTree.FromBMesh(bm)
    c = Vector((0.0, 1.0, 7.0))
    back, front = {}, {}
    n = 300
    for i in range(n):
        z = 1.0 - 2.0 * (i + 0.5) / n
        if z < -0.3:
            continue
        r = math.sqrt(1.0 - z * z)
        d = Vector((r * math.cos(i * 2.39996), r * math.sin(i * 2.39996), z))
        eye = c + d * 40.0
        right = d.cross(Vector((0.0, 0.0, 1.0)))
        right = right.normalized() if right.length > 1e-3 else Vector((1.0, 0.0, 0.0))
        up = right.cross(d).normalized()
        for u in range(-28, 29):
            for v in range(-16, 21):
                ray = (c + right * (u * 0.5) + up * (v * 0.5) - eye).normalized()
                hit = bvh.ray_cast(eye, ray)
                if hit[2] is None:
                    continue
                k = hit[2]
                if bm.faces[k].normal.dot(ray) > 0.0:
                    back[k] = back.get(k, 0) + 1
                else:
                    front[k] = front.get(k, 0) + 1
    flip = [k for k, b in back.items() if b >= 3 and b > 2 * front.get(k, 0)]
    for k in flip:
        bm.faces[k].normal_flip()
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("ORIENT %d faces seen on their back turned round" % len(flip))
    return len(flip)


def _grey_mask(px):
    """The texture's slate-grey chitin (the shoulder plates', the cones' and pincers' growth rings):
    not the black gutter, not the pink / cream flesh (red over blue)."""
    import numpy as np
    r, g, b = px[..., 0], px[..., 1], px[..., 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    return (lum > 0.07) & (lum < 0.6) & (r - b < 0.04) & (np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b) < 0.18)


def skin_caps(ob):
    """The caps' texture (the Developer 2026-10-23: the shoulder caps showed a flat pink skin; they
    should be the grey of the shoulder plates round them): cap_holes gave each cap one texel (the
    nearest-coloured face beside it, often the flesh). Each connected cap (its own vertices, capflag)
    is now laid on the nearest shoulder plate's grey (the striped horn cones, the "shoulder spike
    things" round the holes): that plate's UV island in the texture,
    the deepest grey spot of it, the cap projected flat onto it at the plate's own texel density
    (shrunk to stay inside the grey), its vertex colours (the far look) from the texture there as
    vcol_from_texture, its surface (detail) the plate's. Positions, winding, weights untouched; only
    the caps' own vertices change. Idempotent (the same caps, the same plates)."""
    import numpy as np
    me = ob.data
    n = len(me.vertices)
    if "capflag" not in me.attributes:
        # (a .blend capped before capflag: the caps are the faces cap_holes gave one texel, on
        # vertices of their own at the end)
        uvl = me.uv_layers["TexUV"].data
        flag = [0.0] * n
        for p in me.polygons:
            us = {(round(uvl[li].uv.x, 6), round(uvl[li].uv.y, 6)) for li in p.loop_indices}
            if len(us) == 1:
                for vi in p.vertices:
                    flag[vi] = 1.0
        fa = me.attributes.new("capflag", 'FLOAT', 'POINT')
        fa.data.foreach_set("value", flag)
    cap = [d.value > 0.5 for d in me.attributes["capflag"].data]
    vc = [d.value for d in me.attributes["vcflag"].data] if "vcflag" in me.attributes else [0.0] * n
    img = bpy.data.images.load(TEX_PNG, check_existing=True)
    W = img.size[0]
    px = np.array(img.pixels[:], dtype=np.float32).reshape(W, W, 4)[..., :3]
    grey = _grey_mask(px)
    small = px.reshape(W // 8, 8, W // 8, 8, 3).mean(axis=(1, 3))
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    ul = bm.loops.layers.uv["TexUV"]
    cl = bm.verts.layers.float_color["Col"]
    sl = bm.verts.layers.float["surf"]
    vuv = [None] * n
    for f in bm.faces:
        for lp in f.loops:
            vuv[lp.vert.index] = lp[ul].uv.copy()
    cap_f = [f for f in bm.faces if all(cap[v.index] for v in f.verts)]
    plate_f = [f for f in bm.faces if not any(cap[v.index] or vc[v.index] > 0.5 for v in f.verts)]

    def tex_at(uv):
        x = min(W - 1, max(0, int(uv.x * W)))
        y = min(W - 1, max(0, int(uv.y * W)))
        return x, y

    def is_grey_face(f):
        pts = [vuv[v.index] for v in f.verts]
        pts.append(sum(pts, Vector((0.0, 0.0))) / len(pts))
        return sum(1 for p in pts if grey[tex_at(p)[1], tex_at(p)[0]]) >= len(pts) - 1

    grp = [d.value for d in me.attributes["grp"].data]
    # (the shoulder plates: the striped grey horn cones over the shoulders, GV_SPIKES / GV_PLATES -
    # not the pincers' darker blue-black)
    grey_f = [f for f in plate_f if grp[f.verts[0].index] in (GV_PLATES, GV_SPIKES) and is_grey_face(f)]
    kd = KDTree(len(grey_f))
    for i, f in enumerate(grey_f):
        kd.insert(f.calc_center_median(), i)
    kd.balance()
    # (a plate face's UV island: the faces joined through their (split) vertices, one uv a vertex)
    vfaces = {}
    for f in plate_f:
        for v in f.verts:
            vfaces.setdefault(v.index, []).append(f)
    island_of = {}

    def island(f0):
        if f0.index in island_of:
            return island_of[f0.index]
        seen = {f0.index}
        st = [f0]
        fs = []
        while st:
            f = st.pop()
            fs.append(f)
            for v in f.verts:
                for g in vfaces.get(v.index, []):
                    if g.index not in seen:
                        seen.add(g.index)
                        st.append(g)
        a3 = sum(f.calc_area() for f in fs)
        mask = np.zeros((W, W), dtype=bool)
        a2 = 0.0
        for f in fs:
            u = [vuv[v.index] * W for v in f.verts]
            for k in range(1, len(u) - 1):
                A, B, C = u[0], u[k], u[k + 1]
                a2 += abs((B - A).cross(C - A)) * 0.5
                x0, x1 = int(max(0, min(A.x, B.x, C.x))), int(min(W - 1, max(A.x, B.x, C.x) + 1))
                y0, y1 = int(max(0, min(A.y, B.y, C.y))), int(min(W - 1, max(A.y, B.y, C.y) + 1))
                if x1 < x0 or y1 < y0:
                    continue
                X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                d = (B.y - C.y) * (A.x - C.x) + (C.x - B.x) * (A.y - C.y)
                if abs(d) < 1e-9:
                    continue
                l1 = ((B.y - C.y) * (X - C.x) + (C.x - B.x) * (Y - C.y)) / d
                l2 = ((C.y - A.y) * (X - C.x) + (A.x - C.x) * (Y - C.y)) / d
                inside = (l1 >= 0) & (l2 >= 0) & (l1 + l2 <= 1)
                mask[y0:y1 + 1, x0:x1 + 1] |= inside
        mask &= grey
        # (the deepest grey spot: erode until it's gone; r texels clear all round)
        r = 0
        m = mask.copy()
        last = m
        while m.any() and r < 200:
            last = m
            e = m.copy()
            e[1:, :] &= m[:-1, :]
            e[:-1, :] &= m[1:, :]
            e[:, 1:] &= m[:, :-1]
            e[:, :-1] &= m[:, 1:]
            m = e
            r += 1
        ys, xs = np.nonzero(last)
        if len(xs) == 0:
            res = None
        else:
            cx, cy = xs.mean(), ys.mean()
            k = int(np.argmin((xs - cx) ** 2 + (ys - cy) ** 2))
            dens = math.sqrt(a2 / max(a3, 1e-9))  # (texels a metre)
            surf = [v[sl] for f in fs for v in f.verts]
            res = (Vector(((xs[k] + 0.5) / W, (ys[k] + 0.5) / W)), max(r - 1, 0), dens, max(set(surf), key=surf.count))
        for f in fs:
            island_of[f.index] = res
        return res

    # (the caps, each connected one on its own)
    seen = set()
    comps = []
    cvf = {}
    for f in cap_f:
        for v in f.verts:
            cvf.setdefault(v.index, []).append(f)
    for f0 in cap_f:
        if f0.index in seen:
            continue
        seen.add(f0.index)
        st = [f0]
        fs = []
        while st:
            f = st.pop()
            fs.append(f)
            for v in f.verts:
                for g in cvf[v.index]:
                    if g.index not in seen:
                        seen.add(g.index)
                        st.append(g)
        comps.append(fs)
    done = 0
    for fs in comps:
        vs = list({v for f in fs for v in f.verts})
        c = sum((v.co for v in vs), Vector()) / len(vs)
        nrm = sum((f.normal * f.calc_area() for f in fs), Vector())
        nrm = nrm.normalized() if nrm.length > 1e-6 else Vector((0.0, 0.0, 1.0))
        tx = nrm.cross(Vector((0.0, 0.0, 1.0)))
        tx = tx.normalized() if tx.length > 1e-3 else Vector((1.0, 0.0, 0.0))
        ty = nrm.cross(tx).normalized()
        p2 = [Vector(((v.co - c).dot(tx), (v.co - c).dot(ty))) for v in vs]
        R = max(max(p.length for p in p2), 1e-3)
        # (the nearest plate with room for the cap at its own texel density; else the roomiest near)
        pick = None
        for co, i, dist in kd.find_n(c, 60):
            res = island(grey_f[i])
            if res is None or res[1] < 6:
                continue
            if 0.85 * res[1] >= R * res[2]:
                pick = res
                break
            if pick is None or res[1] / (R * res[2]) > pick[1] / (R * pick[2]):
                pick = res
        if pick is None:
            print("  cap at (%.1f %.1f %.1f): no grey plate near, left as it was" % tuple(c))
            continue
        cen, r, dens, surf = pick
        s = min(dens, 0.85 * r / R) / W  # (uv a metre: the plate's own, or less to stay inside the grey)
        for v, p in zip(vs, p2):
            uv = cen + p * s
            for lp in v.link_loops:
                lp[ul].uv = uv
            x, y = tex_at(uv)
            sc = small[min(W // 8 - 1, y // 8), min(W // 8 - 1, x // 8)]
            v[cl] = (float(sc[0]), float(sc[1]), float(sc[2]), v[cl][3])
            v[sl] = surf
        done += 1
        print("  cap %d faces at (%.1f %.1f %.1f) R %.2f m -> plate grey at uv (%.3f %.3f) r %d px, %.0f px/m%s" % (
            len(fs), c.x, c.y, c.z, R, cen.x, cen.y, r, s * W, "" if s * W >= dens - 1e-6 else " (shrunk from %.0f)" % dens))
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("SKIN CAPS %d / %d caps on the shoulder plates' grey" % (done, len(comps)))
    return done


def preview_material(img):
    """The review renders' look: the baked texture, the vertex colour where the flag says so (the
    built grin)."""
    m = bpy.data.materials.new("v3_tex")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    img.alpha_mode = 'NONE'  # (its alpha is the game's wetness, not coverage)
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "TexUV"
    nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
    vcn = nt.nodes.new("ShaderNodeVertexColor")
    vcn.layer_name = "Col"
    gam = nt.nodes.new("ShaderNodeGamma")
    gam.inputs[1].default_value = 2.2
    nt.links.new(vcn.outputs["Color"], gam.inputs[0])
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "vcflag"
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = 'RGBA'
    nt.links.new(at.outputs["Fac"], mx.inputs["Factor"])
    nt.links.new(tex.outputs["Color"], mx.inputs[6])
    nt.links.new(gam.outputs[0], mx.inputs[7])
    nt.links.new(mx.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    return m


def build(tris=TRIS, grin=True):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = load_source()
    src_col = source_colours(src)
    protect_weights(src, src_col)
    me = decimate(src, tris)
    vcol, fcls = low_colours(me, src, src_col)
    me, col = split_colours(me, vcol, fcls)
    box = grin_box(src, src_col) if grin else None
    vc = [0.0] * len(me.vertices)
    if box:
        gi = add_grin(me, col, box)
        vc.extend([0.0] * (len(me.vertices) - len(vc)))
        for k in gi:
            vc[k] = 1.0
    me, col, vc, vuv = unwrap_split(me, col, vc)
    part, surf, grp, rigid = classify(me, col)
    arm = build_armature()
    w = soft_weights(me, part, grp, rigid, arm)
    ob = make_object(me, col, part, surf, grp, w, arm)
    fa = me.attributes.new("vcflag", 'FLOAT', 'POINT')
    fa.data.foreach_set("value", vc)
    img = bake_texture(ob, src)
    vcol_from_texture(ob, img)
    pair_claws(ob)
    cap_holes(ob)
    orient_seen(ob)
    skin_caps(ob)
    ob.data.materials.clear()
    ob.data.materials.append(preview_material(img))
    bpy.data.objects.remove(src)
    bpy.data.orphans_purge(do_recursive=True)
    counts = {}
    for g in grp:
        counts[g] = counts.get(g, 0) + 1
    print("MESH verts %d tris %d groups %s" % (len(me.vertices), sum(len(p.vertices) - 2 for p in me.polygons), sorted(counts.items())))
    author_actions(arm)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


def fix_club_skin(ob):
    """The Developer 2026-10-29: "that left claw appears stuck to the leg still, the arm doesn't seem to
    articulate". A patch of body / face skin between the -x shoulder, its front leg and the body rode the
    club whole (club weight 1), dragging a web of skin from the leg after the claw; and the legs' hip rings
    carried arm weight, pulling the leg top with the arm. Here: no leg vertex weighted to an arm or club;
    any body / face / spike vertex on a club takes its non-club neighbours' weights instead (grown in from
    the edge of the patch). Returns (leg verts cleaned, patch verts reskinned)."""
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    names = {g.index: g.name for g in ob.vertex_groups}
    limb = lambda n: n.startswith(("arm.", "club."))
    W = [{names[w.group]: w.weight for w in v.groups if w.weight > 0.0} for v in me.vertices]
    n_leg = 0
    for i in range(len(grp)):
        if GV_LEG <= grp[i] <= GV_LEG + 3 and any(limb(n) for n in W[i]):
            keep = {n: w for n, w in W[i].items() if not limb(n)}
            tot = sum(keep.values()) or 1.0
            W[i] = {n: w / tot for n, w in keep.items()}
            n_leg += 1
    patch = set(i for i in range(len(grp)) if grp[i] in (GV_BODY, GV_FACE, GV_SPIKES)
                and sum(w for n, w in W[i].items() if n.startswith("club.")) > 0.3)
    nbr = {i: set() for i in patch}
    for e in me.edges:
        a, b = e.vertices
        if a in patch:
            nbr[a].add(b)
        if b in patch:
            nbr[b].add(a)
    todo = set(patch)
    while todo:
        done = {}
        for i in todo:
            src = [j for j in nbr[i] if j not in todo and not any(n.startswith("club.") for n in W[j])]
            if src:
                acc = {}
                for j in src:
                    for n, w in W[j].items():
                        acc[n] = acc.get(n, 0.0) + w / len(src)
                done[i] = acc
        if not done:
            break
        for i, w in done.items():
            W[i] = w
        todo -= set(done)
    for i in range(len(grp)):
        if not (i in patch or GV_LEG <= grp[i] <= GV_LEG + 3):
            continue
        for vg in ob.vertex_groups:
            vg.remove([i])
        for n, w in W[i].items():
            if w > 0.001:
                ob.vertex_groups[n].add([i], w, 'REPLACE')
    return n_leg, len(patch) - len(todo)


def free_legs(ob, arm):
    """(the Developer 2026-10-29: "its claw is actually attached to its leg for some reason, the claw should be
    totally free of the leg") Meshy fused each pincer's root onto its front leg: a patch of the leg's shell
    (~3.5-6 m up, 79 / 63 vertices) was skinned to the club bone, so the leg's skin rode out with every
    swipe, and faces ran from the one to the other. Each leg vertex on a club: the black (the pincer's own
    chitin) goes to the pincer whole; the rest gets back its leg's weights (thigh / shin by where it stands
    along them, the hip's top on the body: as soft_weights). Then every face with corners on both a leg
    and a pincer is cut out, so nothing joins them (cap_holes closes the rims after). Idempotent."""
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    part = me.attributes["part"]
    col = [tuple(d.color) for d in me.color_attributes["Col"].data]
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
    vg = {g.name: g for g in ob.vertex_groups}
    names = {g.index: g.name for g in ob.vertex_groups}
    to_club = to_leg = 0
    for v in me.vertices:
        g = grp[v.index]
        if not (GV_LEG <= g <= GV_LEG + 3):
            continue
        cl = [names[e.group] for e in v.groups if names[e.group].startswith("club.") and e.weight > 0.0]
        if not cl:
            continue
        p = v.co
        if is_dark(col[v.index]):
            ws = {cl[0]: 1.0}
            grp[v.index] = GV_CLUB_L if cl[0] == "club.L" else GV_CLUB_R
            part.data[v.index].value = 3.0
            to_club += 1
        else:
            side = "R" if p.x > 0 else "L"
            nm = ("F" if g in (GV_LEG, GV_LEG + 2) else "B") + side
            h, k = bones["thigh." + nm]
            _, a = bones["shin." + nm]
            kn = sstep(-0.6, 0.6, _seg_dist(p, h, k) - _seg_dist(p, k, a))
            ws = {"thigh." + nm: 1.0 - kn, "shin." + nm: kn}
            hb = sstep(h.z - 1.6, h.z + 0.2, p.z)
            if hb > 0:
                ws = {b: w * (1.0 - hb) for b, w in ws.items()}
                ws["body"] = hb
            to_leg += 1
        for e in list(v.groups):
            vg[names[e.group]].remove([v.index])
        for b, w in ws.items():
            if w > 0.0:
                vg[b].add([v.index], w, 'REPLACE')
    ga = me.attributes["grp"]
    for i, g in enumerate(grp):
        ga.data[i].value = g
    n_cut, n_loose = cut_leg_club(me)
    print("FREELEGS: %d leg vertices onto the pincers (black), %d back on the legs; %d joining faces cut, %d loose verts" % (to_club, to_leg, n_cut, n_loose))
    return to_club + to_leg + n_cut


def free_arms(ob):
    """(the Developer 2026-11-14: in the rearing swipe a sheet of the shoulder stretched up to the raised claw; "try
    to fix it but leave both separated areas blended to their surroundings") The arms were soft-skinned into the chest,
    so a claw hauled high dragged the shoulder's faces with it. Each arm (with its pincer) is split off the body along
    the faces' own boundary: a face is the arm's when most of its corners are (arm, pincer), the edges between an arm's
    faces and the body's split (no faces lost: at rest the two shells still meet exactly). The arm's side rides only its
    arm and pincer bones, the body's side only the body's; then cap_holes closes each opened rim with a cap of the
    rim's own colour (the neighbouring skin's texel, not skin_caps' grey), so whichever opens shows the skin round it.
    Returns (edges split, verts reweighted)."""
    me = ob.data
    sides = {GV_ARM_L: "L", GV_CLUB_L: "L", GV_ARM_R: "R", GV_CLUB_R: "R"}
    bm = bmesh.new()
    bm.from_mesh(me)
    fl = bm.faces.layers.int.new("fside")
    bm.faces.ensure_lookup_table()
    gl = bm.verts.layers.int["grp"]
    def face_side(f):
        c = {"L": 0, "R": 0}
        for v in f.verts:
            sd = sides.get(v[gl])
            if sd:
                c[sd] += 1
        for sd in ("L", "R"):
            if c[sd] * 2 > len(f.verts):
                return sd
        return ""
    fs = {f.index: face_side(f) for f in bm.faces}
    cut = [e for e in bm.edges if len(e.link_faces) == 2 and fs[e.link_faces[0].index] != fs[e.link_faces[1].index]]
    for f in bm.faces:
        f[fl] = {"": 0, "L": 1, "R": 2}[fs[f.index]]
    bmesh.ops.split_edges(bm, edges=cut)
    bm.verts.ensure_lookup_table()
    vside = {}
    for v in bm.verts:
        ss = {f[fl] for f in v.link_faces}
        vside[v.index] = ss.pop() if len(ss) == 1 else 0
    bm.faces.layers.int.remove(fl)
    bm.to_mesh(me)
    bm.free()
    me.update()
    names = {g.index: g.name for g in ob.vertex_groups}
    vg = {g.name: g for g in ob.vertex_groups}
    ga = me.attributes["grp"]
    n = 0
    for v in me.vertices:
        sd = vside.get(v.index, 0)
        ws = {names[e.group]: e.weight for e in v.groups if e.weight > 0.0}
        if sd:
            x = "L" if sd == 1 else "R"
            keep = {b: w for b, w in ws.items() if b in ("arm." + x, "club." + x)}
            if not keep:
                keep = {"arm." + x: 1.0}
            if ga.data[v.index].value not in (GV_ARM_L, GV_ARM_R, GV_CLUB_L, GV_CLUB_R):
                ga.data[v.index].value = GV_ARM_L if x == "L" else GV_ARM_R
        else:
            keep = {b: w for b, w in ws.items() if not (b.startswith("arm.") or b.startswith("club."))}
            if not keep:
                keep = {"chest": 1.0}
            if ga.data[v.index].value in (GV_ARM_L, GV_ARM_R):
                ga.data[v.index].value = GV_BODY
        if keep != ws:
            n += 1
            t = sum(keep.values())
            for e in list(v.groups):
                vg[names[e.group]].remove([v.index])
            for b, w in keep.items():
                vg[b].add([v.index], w / t, 'REPLACE')
    # The rims: cap_holes finds holes in a welded copy, so the arms are set aside while it caps (their rims and the
    # body's then never weld back together), and brought back with their new caps (which copy the rims' groups).
    away = Vector((1000.0, 0.0, 0.0))
    ga = me.attributes["grp"]
    for v in me.vertices:
        if ga.data[v.index].value in sides:
            v.co += away
    me.update()
    cap_holes(ob)
    me = ob.data
    ga = me.attributes["grp"]
    for v in me.vertices:
        if ga.data[v.index].value in sides:
            v.co -= away
    me.update()
    print("FREEARMS: %d edges split, %d verts reweighted" % (len(cut), n))
    return len(cut), n


def blend_caps(ob):
    """(the Developer 2026-11-14: "leave both separated areas blended to their surroundings") Every cap (capflag) takes
    its texture from the skin at its own edge instead of skin_caps' grey slab or cap_holes' one texel: each cap corner
    is a copy of a rim vertex, so it gets that rim vertex's uv and colour (from a face of the same moving piece beside
    it), and the cap is the surrounding skin drawn across. Positions, winding, weights untouched. Returns caps' corners
    set."""
    from mathutils.kdtree import KDTree
    me = ob.data
    cap = [d.value > 0.5 for d in me.attributes["capflag"].data]
    grp = [d.value for d in me.attributes["grp"].data]
    uvl = me.uv_layers["TexUV"].data
    col = me.color_attributes["Col"].data
    rim_uv = {}
    for p in me.polygons:
        if any(cap[v] for v in p.vertices):
            continue
        for li, vi in zip(p.loop_indices, p.vertices):
            rim_uv.setdefault(vi, uvl[li].uv.copy())
    kd = {}
    for vi in rim_uv:
        kd.setdefault(lod_class(grp[vi]), []).append(vi)
    trees = {}
    for c, vs in kd.items():
        t = KDTree(len(vs))
        for vi in vs:
            t.insert(me.vertices[vi].co, vi)
        t.balance()
        trees[c] = t
    # (one uv per cap, the skin texel beside its middle: the game holds one uv a vertex, and corners taken from rim
    # vertices on different islands stretched a cap across the whole atlas - streaks in game, the retexture fooled)
    capf = [p for p in me.polygons if all(cap[v] for v in p.vertices)]
    owner = {}
    comps = []
    for p in capf:
        hit = {owner[v] for v in p.vertices if v in owner}
        if not hit:
            comps.append([p]); k = len(comps) - 1
        else:
            k = min(hit)
            comps[k].append(p)
            for o in hit - {k}:
                comps[k].extend(comps[o]); comps[o] = []
                for q in comps[k]:
                    for v in q.vertices:
                        owner[v] = k
        for v in p.vertices:
            owner[v] = k
    n = 0
    for faces in comps:
        if not faces:
            continue
        vs = {v for f in faces for v in f.vertices}
        c = sum((me.vertices[v].co for v in vs), Vector()) / len(vs)
        t = trees.get(lod_class(grp[next(iter(vs))])) or trees.get(0)
        co, src, d = t.find(c)
        for f in faces:
            for li, vi in zip(f.loop_indices, f.vertices):
                uvl[li].uv = rim_uv[src]
                col[vi].color = col[src].color
                n += 1
    me.update()
    print("BLENDCAPS %d cap corners on their rims' skin" % n)
    return n


def cut_leg_club(me):
    """Every face with corners on both a leg and a pincer cut out (free_legs; again after cap_holes, whose
    unsplit pass bridges the little gaps between pieces' caps)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    gl = bm.verts.layers.int["grp"]
    cut = [f for f in bm.faces if any(GV_LEG <= v[gl] <= GV_LEG + 3 for v in f.verts) and any(v[gl] in (GV_CLUB_L, GV_CLUB_R) for v in f.verts)]
    bmesh.ops.delete(bm, geom=cut, context='FACES_ONLY')
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(me)
    bm.free()
    me.update()
    return len(cut), len(loose)


def find():
    return bpy.data.objects["GrapplerRig"], bpy.data.objects["Grappler"]


def cycles_for_bake():
    out = []
    for name, fn, n, fps, loop, dur in CYCLES:
        act = bpy.data.actions["G_" + name]
        out.append({"name": name, "action": act, "frames": n, "fps": fps, "loop": loop, "first": int(act["vat_first"])})
    return out


def anchors(ob):
    """The vertex each arm's stump shrinks onto (a shoulder: the arm's first ring's nearest to
    its joint), Godot -x then +x (BetaMeshes.grappler_setup: g_anchor)."""
    out = []
    part = [d.value for d in ob.data.attributes["part"].data]
    for s in (-1, 1):
        S = VL(mirror_x(SHOULDER, s))
        best = min((i for i in range(len(part)) if abs(part[i] - 2.0) < 0.1 and ob.data.vertices[i].co.x * s > 0),
                   key=lambda i: (ob.data.vertices[i].co - S).length)
        out.append(best)
    return out


def custom0(ob):
    """Per vertex (the pack's "custom0", ARRAY_CUSTOM0 in Godot; as the Tank-class v2's): the
    texture's u, v (Godot's v runs down), 0 (no shader-rig weight), 1 where the vertex colour is the
    colour (the built grin)."""
    me = ob.data
    uv = [None] * len(me.vertices)
    for lp, d in zip(me.loops, me.uv_layers["TexUV"].data):
        uv[lp.vertex_index] = d.uv
    vc = [d.value for d in me.attributes["vcflag"].data]
    return [x for i in range(len(uv)) for x in (round(uv[i].x, 5), round(1.0 - uv[i].y, 5), 0.0, vc[i])]


# --- levels of detail -------------------------------------------------------------------------------
# The LODs the game draws further out (tools/vat_import.gd --lods, mesh.json "lod_lists"): the rest
# mesh decimated in Blender (as the full mesh was cut from Meshy's), then every corner snapped back
# onto one of v3's own vertices (so the VAT animates the LOD unchanged), all three corners of a
# triangle onto the same moving piece (lod_class: a pincer, a leg, the rest), so nothing is
# stitched across parts that move apart. The built grin left out (too small past ~100 m: the
# head's own colours there). [triangles, switch distance (m, 1080p, fov 66)].
LODS = [(7600, 60.0), (2400, 95.0), (900, 190.0), (650, 330.0)]  # (2026-11-14: the full model 15k tris, "a less brutal decimation"; the old 7.6k from 60 m, so a herd past that costs what it did)
FAR_TRIS = 280  # (the far stand-in past the swarm's beta_mid edge)


def lod_class(grp):
    if grp in (GV_CLUB_L, GV_CLUB_R, GV_ARM_L, GV_ARM_R):  # (the arms: their own pieces since free_arms, 2026-11-14)
        return grp
    if GV_LEG <= grp <= GV_LEG + 3:
        return grp
    return 0


def _welded_copy(ob, drop_vc=True):
    """The rest mesh welded back into one shell (the colour and UV seams' copies merged), the grin
    dropped: a bmesh."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    if drop_vc and "vcflag" in ob.data.attributes:
        vc = [d.value for d in ob.data.attributes["vcflag"].data]
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if vc[v.index] > 0.5], context='VERTS')
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    return bm


def _decimated(ob, tris, voxel=0.0, push=False):
    bm = _welded_copy(ob)
    me = bpy.data.meshes.new("lod_tmp")
    bm.to_mesh(me)
    bm.free()
    tmp = bpy.data.objects.new("lod_tmp", me)
    bpy.context.scene.collection.objects.link(tmp)
    n0 = sum(len(p.vertices) - 2 for p in me.polygons)
    if voxel > 0.0:
        # (the far stand-in: a blob first - the collapse won't fold the thin rods and cones below
        # ~400 triangles; at 1.6 km they're sub-pixel anyway)
        rm = tmp.modifiers.new("vox", 'REMESH')
        rm.mode = 'VOXEL'
        rm.voxel_size = voxel
        dg = bpy.context.evaluated_depsgraph_get()
        blob = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
        tmp.modifiers.remove(rm)
        tmp.data = blob
        bpy.data.meshes.remove(me)
        me = blob
        n0 = sum(len(p.vertices) - 2 for p in me.polygons)
    dm = tmp.modifiers.new("dec", 'DECIMATE')
    dm.decimate_type = 'COLLAPSE'
    dm.use_collapse_triangulate = True
    # (the collapse stalls short of a low target - the thin rods and cones: asked ratios halve
    # until it lands within 10 %)
    ratio = min(1.0, tris / max(n0, 1))
    out = None
    for k in range(8):
        dm.ratio = ratio
        dg = bpy.context.evaluated_depsgraph_get()
        m = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
        got = len(m.polygons)
        if out is not None:
            bpy.data.meshes.remove(out)
        out = m
        if not push or got <= tris * 1.1 or ratio < 1e-4:
            break
        ratio *= max(0.3, min(0.9, tris / got))
    print("  decimate to %d: %d (ratio %.5f)" % (tris, len(out.polygons), ratio))
    bpy.data.objects.remove(tmp)
    bpy.data.meshes.remove(me)
    return out


def lod_lists(ob):
    """Each LODS level as an index list over ob's own vertices (Blender winding), from one
    progressive half-edge collapse (_qem_chain): every collapse moves a vertex onto one of its own
    neighbours, so each LOD is made of v3's vertices as they are - no new positions to snap back
    (decimating and snapping back crumpled the 450-triangle level: neck broken off, legs gone)."""
    lists = _qem_chain(ob, [t for t, d in LODS])
    for (tris, dist), idx in zip(LODS, lists):
        print("LOD %d tris (asked %d) at %.0f m" % (len(idx) // 3, tris, dist))
    return lists


def _qem_chain(ob, targets):
    """Garland-Heckbert quadric error, half-edge collapses only (u onto its neighbour v: v stays
    where it is), never across moving pieces (lod_class), never turning a face over or pinching
    the surface (the edge's link: exactly its two faces' third corners in common). The welded rest
    shell (the colour / UV seams' copies one vertex; the grin left out); a snapshot of the faces at
    each target (descending), mapped back to one copy of each vertex."""
    import heapq
    import numpy as np
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    vc = [d.value for d in me.attributes["vcflag"].data] if "vcflag" in me.attributes else [0.0] * len(me.vertices)
    key = {}
    rep = []
    of = [0] * len(me.vertices)
    for v in me.vertices:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        if k not in key:
            key[k] = len(rep)
            rep.append(v.index)
        of[v.index] = key[k]
    n = len(rep)
    P = np.array([tuple(me.vertices[r].co) for r in rep], dtype=np.float64)
    cls = [lod_class(grp[r]) for r in rep]
    me.calc_loop_triangles()
    F = []
    for lt in me.loop_triangles:
        if any(vc[k] > 0.5 for k in lt.vertices):
            continue
        f = [of[k] for k in lt.vertices]
        if len(set(f)) == 3:
            F.append(f)
    alive = [True] * len(F)
    vf = [set() for _ in range(n)]
    for fi, f in enumerate(F):
        for v in f:
            vf[v].add(fi)
    Q = np.zeros((n, 4, 4))
    for f in F:
        a, b, c = P[f[0]], P[f[1]], P[f[2]]
        nr = np.cross(b - a, c - a)
        ar = np.linalg.norm(nr)
        if ar < 1e-12:
            continue
        nr /= ar
        pl = np.array([nr[0], nr[1], nr[2], -np.dot(nr, a)])
        K = np.outer(pl, pl) * ar
        for v in f:
            Q[v] += K
    ver = [0] * n
    gone = [False] * n

    def nbrs(u):
        out = set()
        for fi in vf[u]:
            out.update(F[fi])
        out.discard(u)
        return out

    def cost(u, v):
        h = np.append(P[v], 1.0)
        return float(h @ (Q[u] + Q[v]) @ h)

    heap = []

    def push(u):
        for v in nbrs(u):
            if cls[u] == cls[v]:
                heapq.heappush(heap, (cost(u, v), u, v, ver[u], ver[v]))

    for u in range(n):
        push(u)

    def valid(u, v):
        shared = vf[u] & vf[v]
        if len(shared) != 2:
            return False
        third = set()
        for fi in shared:
            third.update(F[fi])
        third -= {u, v}
        if (nbrs(u) & nbrs(v)) != third:
            return False
        for fi in vf[u] - shared:
            f = F[fi]
            a, b, c = (P[x] for x in f)
            n0 = np.cross(b - a, c - a)
            f2 = [v if x == u else x for x in f]
            a, b, c = (P[x] for x in f2)
            n1 = np.cross(b - a, c - a)
            l0, l1 = np.linalg.norm(n0), np.linalg.norm(n1)
            if l1 < 1e-10 or (l0 > 1e-12 and np.dot(n0, n1) < 0.2 * l0 * l1):
                return False
        return True

    faces = len(F)
    out = []
    want = sorted(targets, reverse=True)
    wi = 0
    while wi < len(want):
        if faces <= want[wi]:
            out.append([rep[x] for fi, f in enumerate(F) if alive[fi] for x in f])
            wi += 1
            continue
        if not heap:
            out.append([rep[x] for fi, f in enumerate(F) if alive[fi] for x in f])
            wi += 1
            continue
        c, u, v, vu, vv = heapq.heappop(heap)
        if gone[u] or gone[v] or vu != ver[u] or vv != ver[v] or not valid(u, v):
            continue
        for fi in list(vf[u]):
            f = F[fi]
            if v in f:
                alive[fi] = False
                for x in f:
                    vf[x].discard(fi)
                faces -= 1
            else:
                F[fi] = [v if x == u else x for x in f]
                vf[v].add(fi)
        vf[u] = set()
        gone[u] = True
        Q[v] += Q[u]
        ver[v] += 1
        for x in nbrs(v):
            ver[x] += 1
        push(v)
        for x in nbrs(v):
            push(x)
    order = sorted(range(len(targets)), key=lambda k: -targets[k])
    res = [None] * len(targets)
    # (each welded corner back onto one of its own copies - the colour / UV seams split them - the
    # three a triangle's copies chosen to sit together in the texture: the first copy straddled UV
    # islands across a seam and smeared the texture over the LOD, so it could only be shown close up)
    copies = {}
    for v in me.vertices:
        if vc[v.index] > 0.5:
            continue
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        copies.setdefault(key[k], []).append(v.index)
    vuv = [None] * len(me.vertices)
    if "TexUV" in me.uv_layers:
        for lp, d in zip(me.loops, me.uv_layers["TexUV"].data):
            vuv[lp.vertex_index] = d.uv.copy()
    rep_of = {r: w for w, r in enumerate(rep)}

    cap = [d.value > 0.5 for d in me.attributes["capflag"].data] if "capflag" in me.attributes else [False] * len(me.vertices)

    def best(tri):
        cs = [copies.get(rep_of[x], [x]) for x in tri]
        # (the caps' own copies (skin_caps: on the shoulder plates' grey) only for a triangle all on a
        # cap's rim; any other keeps the surface's own copies - a leg's triangle reaching up to a cap
        # took its grey down the leg)
        cc = [[x for x in c if cap[x]] for c in cs]
        if all(cc):
            cs = cc
        else:
            cs = [[x for x in c if not cap[x]] or c for c in cs]
        if vuv[cs[0][0]] is None or all(len(c) == 1 for c in cs):
            return [c[0] for c in cs]
        bestv, bestc = None, None
        for a in cs[0]:
            for b in cs[1]:
                for c in cs[2]:
                    d = (vuv[a] - vuv[b]).length + (vuv[b] - vuv[c]).length + (vuv[c] - vuv[a]).length
                    if bestv is None or d < bestv:
                        bestv, bestc = d, [a, b, c]
        return bestc

    for k, o in zip(order, out):
        fixed = []
        for i in range(0, len(o), 3):
            fixed.extend(best(o[i:i + 3]))
        res[k] = fixed
    return res


def far_pack(ob, pack_dir):
    """The far stand-in (FAR_TRIS, flat-shaded: each triangle its own corners, one colour: its
    corners' original vertices' colours, the majority dark / light) as a static pack (mesh.json,
    "static": tools/vat_import.gd -> <out>_mesh.res), in the idle pose's rest. Godot frame."""
    import json
    me = ob.data
    col = [tuple(d.color) for d in me.color_attributes["Col"].data]
    part = [d.value for d in me.attributes["part"].data]
    vc = [d.value for d in me.attributes["vcflag"].data] if "vcflag" in me.attributes else [0.0] * len(me.vertices)
    t = KDTree(len(me.vertices))
    for i, v in enumerate(me.vertices):
        if vc[i] < 0.5:
            t.insert(v.co, i)
    t.balance()
    dec = _decimated(ob, FAR_TRIS, voxel=0.6, push=True)
    dec.calc_loop_triangles()
    verts, norms, cols, uvs, tris = [], [], [], [], []
    for lt in dec.loop_triangles:
        pts = [dec.vertices[k].co.copy() for k in lt.vertices]
        n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
        if n.length < 1e-9:
            continue
        n.normalize()
        c = (pts[0] + pts[1] + pts[2]) / 3.0
        near = [i for (_, i, _) in t.find_n(c, 12)]
        dk = [i for i in near if is_dark(col[i])]
        use = dk if len(dk) * 2 > len(near) else [i for i in near if not is_dark(col[i])]
        cc = tuple(sum(col[i][k] for i in use) / len(use) for k in range(3))
        pa = part[near[0]]
        base = len(verts) // 3
        for q in pts:
            verts.extend(vatlib.to_godot(q))
            norms.extend(vatlib.to_godot(n))
            cols.extend([cc[0], cc[1], cc[2], 1.0])
            uvs.extend([pa, float(SURF_HUMAN)])
        tris.extend([base, base + 2, base + 1])  # (the axis swap mirrors: wound back)
    bpy.data.meshes.remove(dec)
    os.makedirs(pack_dir, exist_ok=True)
    data = {"static": True, "vertex_count": len(verts) // 3, "verts": [round(x, 4) for x in verts], "normals": [round(x, 4) for x in norms],
            "colors": [round(x, 4) for x in cols], "uv": uvs, "groups": [0] * (len(verts) // 3), "tris": tris}
    with open(os.path.join(pack_dir, "mesh.json"), "w") as f:
        json.dump(data, f)
    print("FAR %d tris -> %s" % (len(tris) // 3, pack_dir))


def bake(pack_dir):
    arm, ob = find()
    lens = {name: dur for name, fn, n, fps, loop, dur in CYCLES}
    info = vatlib.bake_vat(arm, ob, cycles_for_bake(), pack_dir,
                           {"len": lens, "walk_stride": WALK["stride"], "charge_stride": CHARGE["stride"], "death_t": DEATH_T,
                            "slam_hit": SLAM_HIT, "anchors": anchors(ob),
                            "note": "len: a loop's period / a one-shot's length (s); anchors: the arms' stump vertices (-x, +x)"},
                           mesh_extra={"custom0": custom0(ob), "lod_lists": lod_lists(ob)})
    print("BAKED", info["vertex_count"], "verts", info["total_frames"], "frames ->", pack_dir)



# --- review renders ---------------------------------------------------------------------------

def tsf_standin(at):
    """An 18 m TSF silhouette (grey blocks) for scale (as destroyer_v2.py's)."""
    bm = bmesh.new()
    parts = [((0, 0, 4.5), (3.0, 2.2, 9.0), 2.2), ((0, 0, 9.6), (5.0, 3.0, 2.2), 0.0), ((0, 0, 12.6), (5.4, 3.4, 4.2), 0.0),
             ((0, 0, 15.6), (1.6, 1.8, 1.8), 0.0), ((0, 0, 13.6), (2.2, 2.6, 2.6), 4.0), ((0, 0, 10.0), (1.4, 1.6, 6.0), 4.2),
             ((0, 0, 17.3), (1.2, 1.4, 1.4), 0.0)]
    for c, sz, off in parts:
        for sx in ((-1, 1) if off > 0 else (0,)):
            m = Matrix.Translation(at + Vector((c[0] + sx * off * (0.5 if sz[2] == 9.0 else 1.0), c[1], c[2]))) @ Matrix.Diagonal((sz[0], sz[1], sz[2], 1.0))
            bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    me = bpy.data.meshes.new("TSF_standin")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("TSF_standin", me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new("tsf")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.37, 0.4, 1)
    me.materials.append(mat)
    return ob


def tank_for_scale(at):
    """The Tank-class v2 (its .blend) beside it, for scale."""
    if not os.path.exists(TANK_BLEND):
        return []
    with bpy.data.libraries.load(TANK_BLEND, link=False) as (src, dst):
        dst.objects = [n for n in src.objects]
    out = []
    for o in dst.objects:
        if o is None:
            continue
        if o.type in ('MESH', 'ARMATURE'):
            bpy.context.scene.collection.objects.link(o)
            out.append(o)
    roots = [o for o in out if o.parent is None]
    for o in roots:
        o.location = o.location + at
    for o in out:
        if o.type == 'MESH' and o.parent is None and o.name.lower().startswith(("lod", "corpse", "hand")):
            o.hide_render = True
    print("TANK for scale:", [o.name for o in out])
    return out


def render(out_dir, only=None):
    os.makedirs(out_dir, exist_ok=True)
    arm, ob = find()
    cam = vatlib.setup_render((1000, 750), bg=(0.82, 0.82, 0.83))
    sc = bpy.context.scene
    if "Ground" not in bpy.data.objects:
        bpy.ops.mesh.primitive_plane_add(size=600, location=(0, 0, 0))
        gp = bpy.context.active_object
        gp.name = "Ground"
        gm = bpy.data.materials.new("ground")
        gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.72, 0.73, 1)
        gp.data.materials.append(gm)
    if os.environ.get("V3_PREVIEW_TEX"):  # (a try at the texture: another PNG on the same UVs, the .blend untouched)
        for im in bpy.data.images:
            if im.filepath and "albedo" in os.path.basename(bpy.path.abspath(im.filepath)):
                im.filepath = os.environ["V3_PREVIEW_TEX"]
                im.reload()
    tgt = G(0, 7.0, -1.0)
    idle = bpy.data.actions["G_idle"]
    vatlib.use_action(arm, idle)
    sc.frame_set(int(idle["vat_first"]))
    views = {
        "ref_match": (G(15.0, 9.0, -40.0), 48, G(-0.6, 7.4, -1.0)),
        "front": (G(0, 8.0, -52), 40, tgt),
        "three_quarter": (G(-36, 16, -38), 40, tgt),
        "side": (G(-54, 8.0, 0.0), 38, tgt),
        "back_three_quarter": (G(34, 18, 40), 40, tgt),
        "top": (G(0.01, 70, 0.5), 40, G(0, 0, 0.5)),
        "face_closeup": (G(-6, 7.5, -22), 50, G(0, 7.0, -4.0)),
        "bulb_closeup": (G(-3.5, 14.8, -7.5), 55, G(0, 14.6, 2.6)),
    }
    for name, (eye, lens, t) in views.items():
        if only is not None and name not in only and "stills" not in only:
            continue
        vatlib.look_at(cam, eye, t, lens)
        vatlib.render_still(os.path.join(out_dir, "model_%s.png" % name))
    if only is None or "scale" in only or "stills" in only:
        tsf = tsf_standin(G(24.0, 0.0, 2.0))
        tank = tank_for_scale(G(-17.0, 0.0, -2.0))
        vatlib.look_at(cam, G(1.5, 9, -170), G(1.5, 9, 0), 40, ortho=60.0)
        vatlib.render_still(os.path.join(out_dir, "model_scale.png"))
        tsf.hide_render = True
        for o in tank:
            o.hide_render = True
    cam_side = (G(-34, 12, -30), G(0, 7.0, -2.0), 40)
    for name, fn, n, fps, loop, dur in CYCLES:
        if only is not None and name not in only:
            continue
        act = bpy.data.actions["G_" + name]
        vatlib.use_action(arm, act)
        d = os.path.join(out_dir, "frames_" + name)
        os.makedirs(d, exist_ok=True)
        vatlib.look_at(cam, *cam_side)
        for k in range(n):
            sc.frame_set(int(act["vat_first"]) + k)
            vatlib.render_still(os.path.join(d, "%03d.png" % k))
    print("RENDERED ->", out_dir)


def clipcheck_legs(verbose=True):
    """The Developer: "the Grappler's legs clip through his claws". Through every frame of every
    cycle: the legs' vertices inside a club (a ray's hit count, odd: inside) or inside an arm (within
    its radius of the posed arm bone). Prints each cycle's worst frame; returns the total of the
    worst frames."""
    from mathutils.bvhtree import BVHTree
    arm, ob = find()
    me = ob.data
    grp = [d.value for d in me.attributes["grp"].data]
    polys = [list(pl.vertices) for pl in me.polygons]
    legs = [i for i in range(len(grp)) if GV_LEG <= grp[i] <= GV_LEG + 3]
    clubs = [pl for pl in polys if all(grp[v] in (GV_CLUB_L, GV_CLUB_R) for v in pl)]
    total = 0
    sc = bpy.context.scene
    d = Vector((0.0123, 0.0217, 1.0)).normalized()
    for c in cycles_for_bake():
        vatlib.use_action(arm, c["action"])
        worst = (0, -1, 0, 0)
        for k in range(c["frames"]):
            sc.frame_set(c["first"] + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            m2 = ev.to_mesh()
            co = [v.co.copy() for v in m2.vertices]
            ev.to_mesh_clear()
            bvh = BVHTree.FromPolygons(co, clubs)
            n_club = 0
            for i in legs:
                # (inside: behind the nearest club face, against its outward normal; the faces are
                # wound outward: make_object. A ray's hit count is fooled by the crust's open cones.)
                h = bvh.find_nearest(co[i], 2.5)
                if h[0] is not None and (co[i] - h[0]).dot(h[1]) < -0.02:
                    n_club += 1
            n_arm = 0
            for sn in ("L", "R"):
                pb = arm.pose.bones["arm." + sn]
                a = arm.matrix_world @ pb.head
                b = arm.matrix_world @ pb.tail
                n_arm += sum(1 for i in legs if _seg_dist(co[i], a, b) < 1.15)
            if n_club + n_arm > worst[0]:
                worst = (n_club + n_arm, k, n_club, n_arm)
        total += worst[0]
        if verbose:
            print("CLIPLEGS %-8s worst frame %3d: %d leg vertices inside the clubs (%d) / arms (%d)" % (c["name"], worst[1], worst[0], worst[2], worst[3]))
    print("CLIPLEGS total %d" % total)
    return total


STALK_SHOTS = {"idle": [0, 8, 16, 24], "walk": [0, 6, 12, 18], "charge": [0, 5, 10, 15], "pin": [0, 7, 15, 22],
               "swipe_r": [0, 12, 15, 28], "swipe_l": [12, 15], "slam": [0, 22, 36, 40, 45, 60], "death": [0, 15, 30, 50]}


def stalkcheck(out_dir=None):
    """The stalk's root against the body in every cycle: for each frame, how far the stalk's
    lowest ring stands off the body surface round it (its vertices' distance to the nearest body
    vertex: a gap opening shows as a jump), and (out_dir) a close-up of the root at STALK_SHOTS."""
    from mathutils.kdtree import KDTree
    arm, ob = find()
    me = ob.data
    part = [d.value for d in me.attributes["part"].data]
    grp = [d.value for d in me.attributes["grp"].data]
    body = [i for i in range(len(part)) if grp[i] in (GV_BODY, GV_PLATES) and part[i] < 4.5]
    root = VL(STALK[0])
    ring = sorted((i for i in range(len(part)) if grp[i] == GV_STALK), key=lambda i: (me.vertices[i].co - root).length)[:9]
    sc = bpy.context.scene
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
        cam = vatlib.setup_render((640, 480), bg=(0.82, 0.82, 0.83))
    worst = 0.0
    for c in cycles_for_bake():
        vatlib.use_action(arm, c["action"])
        cw = 0.0
        for k in range(c["frames"]):
            sc.frame_set(c["first"] + k)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = ob.evaluated_get(dg)
            m2 = ev.to_mesh()
            co = [v.co.copy() for v in m2.vertices]
            ev.to_mesh_clear()
            kd = KDTree(len(body))
            for n, i in enumerate(body):
                kd.insert(co[i], n)
            kd.balance()
            gap = max(kd.find(co[i])[2] for i in ring)
            cw = max(cw, gap)
            if out_dir and k in STALK_SHOTS.get(c["name"], []):
                mid = sum((co[i] for i in ring), Vector()) / len(ring)
                vatlib.look_at(cam, mid + Vector((-7.5, 6.5, 3.0)), mid + Vector((0, 0, 0.6)), 45)
                vatlib.render_still(os.path.join(out_dir, "%s_%03d.png" % (c["name"], k)))
        worst = max(worst, cw)
        print("STALKROOT %-8s the root ring's worst stand-off from the body: %.2f m" % (c["name"], cw))
    print("STALKROOT worst %.2f m" % worst)
    return worst


PART_COLS = {0: (0.75, 0.7, 0.6), 1: (0.95, 0.85, 0.55), 2: (0.2, 0.7, 0.3), 3: (0.15, 0.15, 0.9), 4: (0.9, 0.3, 0.8),
             5: (0.9, 0.55, 0.1), 10: (0.1, 0.8, 0.8), 11: (0.9, 0.15, 0.15)}


def render_parts(out_dir):
    """The segmentation, for checking: each vertex coloured by its rig part (pincer blue, arm
    green, stalk/head magenta, ovipositor orange, front legs cyan, rear legs red, body cream/tan,
    spikes grey; hooves darkened)."""
    arm, ob = find()
    me = ob.data
    part = [d.value for d in me.attributes["part"].data]
    grp = [d.value for d in me.attributes["grp"].data]
    surf = [d.value for d in me.attributes["surf"].data]
    ca = me.color_attributes["Col"]
    keep = [tuple(d.color) for d in ca.data]
    for i in range(len(part)):
        c = PART_COLS.get(int(round(part[i])), (1, 1, 1))
        if grp[i] == GV_SPIKES:
            c = (0.3, 0.3, 0.3)
        if int(round(part[i])) >= 10 and surf[i] == SURF_CHITIN:
            c = tuple(x * 0.4 for x in c)
        ca.data[i].color = (c[0], c[1], c[2], 1.0)
    render(out_dir, ["front", "three_quarter", "side", "back_three_quarter", "top"])
    for i, c in enumerate(keep):
        ca.data[i].color = c


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "build"
    if cmd == "build":
        build(int(argv[argv.index("--tris") + 1]) if "--tris" in argv else TRIS, "--nogrin" not in argv)
        if "--bake" in argv:
            bake(argv[argv.index("--bake") + 1])
        if "--render" in argv:
            i = argv.index("--render")
            render(argv[i + 1], argv[i + 2].split(",") if len(argv) > i + 2 and not argv[i + 2].startswith("--") else None)
    elif cmd == "render":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        if len(argv) > 2 and argv[2] == "parts":
            render_parts(argv[1])
        else:
            render(argv[1], argv[2].split(",") if len(argv) > 2 else None)
    elif cmd == "bake":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        bake(argv[1])
    elif cmd == "reanimate":
        # (the cycles alone re-authored on the saved model: the mesh, rig and texture as they are)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        for act in list(bpy.data.actions):
            if act.name.startswith("G_"):
                bpy.data.actions.remove(act)
        author_actions(arm)
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        if len(argv) > 1:
            bake(argv[1])
    elif cmd == "retex":
        # (the texture alone, onto the saved mesh's UVs: TEX_PNG and the .blend's preview)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        src = load_source()
        img = bake_texture(ob, src)
        vcol_from_texture(ob, img)
        ob.data.materials.clear()
        ob.data.materials.append(preview_material(img))
        bpy.data.objects.remove(src)
        bpy.data.orphans_purge(do_recursive=True)
        if not os.environ.get("V3_TEXPNG"):  # (a try into another PNG leaves the .blend alone)
            bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    elif cmd == "cap":
        # (the open rims round the pincers' roots closed on the saved model: cap_holes; then bake / far)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        cap_holes(ob)
        orient_seen(ob)
        skin_caps(ob)
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    elif cmd == "capskin":
        # (the caps alone re-textured on the saved model: skin_caps; then bake)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        skin_caps(ob)
        if not os.environ.get("V3_NOSAVE"):
            bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        if len(argv) > 1:
            bake(argv[1])
    elif cmd == "freelegs":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        free_legs(ob, arm)
        cap_holes(ob)
        print("FREELEGS after the caps: %d joining faces cut, %d loose verts" % cut_leg_club(ob.data))
        orient_seen(ob)
        skin_caps(ob)
        if not os.environ.get("V3_NOSAVE"):
            bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        if len(argv) > 1:
            bake(argv[1])
    elif cmd == "freearms":
        # (the arms split off the body, each side capped in its own skin: free_arms; saved, baked with a pack)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        if "--blendonly" not in argv:
            free_arms(ob)
        blend_caps(ob)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(ob.data)
        bm.free()
        print("FREEARMS %d loose verts dropped" % len(loose))
        if not os.environ.get("V3_NOSAVE"):
            bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        if len(argv) > 1 and argv[1] != "--blendonly":
            bake(argv[1])
    elif cmd == "fixskin":
        # (the claws' skin off the legs and body: fix_club_skin; saved, and baked with a pack)
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        print("FIXSKIN %d leg verts cleaned, %d patch verts reskinned" % fix_club_skin(ob))
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        if len(argv) > 1:
            bake(argv[1])
    elif cmd == "far":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        arm, ob = find()
        far_pack(ob, argv[1])
    elif cmd == "clipcheck":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        clipcheck_swipe()
        clipcheck_legs()
    elif cmd == "stalkcheck":
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        stalkcheck(argv[1] if len(argv) > 1 else None)


if __name__ == "__main__":  # (importable: destroyer_v3.py / laser_v3.py reuse its parts)
    main()
