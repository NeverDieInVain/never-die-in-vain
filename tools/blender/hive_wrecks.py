"""THE HIVE'S WRECKS (docs/maps/hive_plan.md): the burnt-out machines of the failed offensives on the Hive's plain,
for scripts/hive_site.gd (one MultiMesh a kind, ~240 placed). They REPLACE hive_kit.py's old box hulks. Made from
the real models, never new primitives: the TSF wrecks from the Type-89 Kagerou's own plates (k89_torso.glb and
the plain jump units, k89_jump_plain.glb), the vehicles from the army's (army_vehicles.glb), decimated, posed by
moving whole parts (no rig), then damaged as meshes: torn off with a bisect and a jagged, filled cut, crumpled
with noise, dented, bent along an axis; the paint burnt per vertex.

  blender -b --factory-startup --python tools/blender/hive_wrecks.py                    build + export
  blender -b --factory-startup --python tools/blender/hive_wrecks.py -- render=DIR      ...and look-dev renders
    (debug: -- only=wreck_tank,wreck_ifv render=DIR  builds and renders just those, no export;
            -- kitshot=DIR  the Kagerou kit at full detail and decimated, side by side)

HOW: the Kagerou's plates are grouped by part (torso, head, pauldrons, arms, forearms + fists, hips, thighs, shins,
feet, jump units), each plate (connected piece) decimated ON ITS OWN (decimate_shells: a whole-group collapse
leaves slivers; detail pieces under MIN_SHELL dropped), cached per kit scale; a wreck over its budget is rebuilt
from a coarser kit. Parts are posed by rotating about their joints (the glb's pivots) down the chain, cut with
cut() (bisect, the hole filled with the charred TORN colour, the rim jagged), dented / bent / crumpled, the
whole laid down and settled (settle()). Vehicles use the army parts as they are (the decal overlays dropped,
the open bottoms filled), a few cuts through their big faces, the same damage; their far LODs are the army's
own _far parts put through the same steps. TSF far LODs: a voxel remesh of the near, decimated.

Out:
  assets/hive/hive_wrecks.glb   per kind "<kind>" (near) and "<kind>_far" (far LOD):
                                wreck_tsf_torso   torso + head on its back, rolled; an arm stump, the other torn off
                                wreck_tsf_down    a whole machine face-down, nose-first in the ground, legs splayed,
                                                  one arm reaching up, a forearm torn off
                                wreck_tsf_kneel   knelt on its knee stumps (shins gone), slumped, head bowed
                                wreck_tsf_arm     a torn-off arm, bent at the elbow, lying
                                wreck_tsf_leg     a torn-off leg (half thigh, shin, foot), knee bent, on its side
                                wreck_tank        a burnt Type-90-ish MBT, turret blown off and lying upside-down beside it
                                wreck_ifv         a burnt IFV, slewed nose-down into a crater, turret skewed
                                wreck_truck       a cargo truck on its side, cab crushed, canvas burnt away
  assets/hive/src/hive_wrecks.blend
FRAME: Godot's (x right, y up, -z the model's front), metres. Origin on the ground (y 0 where the wreck rests),
centred on its footprint; transforms applied. Parts below y -0.6 are cut away (the ground hides them).
Per vertex: COLOR the burnt paint (linear). One material slot (none exported: the game's vertex-colour shader).
Flat shaded, faces outward (hive_mineral.gdshader culls back faces: every cut is filled).
BUDGETS: TSF near <= 2,500 tris (arm / leg <= 900), vehicles <= 1,000; far LOD ~10% of near (80-250).
PAINT: the Kagerou's stock (scripts/livery.gd KAGEROU: slate blue-grey main, charcoal trim), the army's olive drab
and brown camouflage straight from its vertex colours; soot blotches, rust on the torn edges and verticals, ash on
the tops, a few patches of the paint surviving.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import srgb  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
K89 = os.path.join(ROOT, "assets", "tsf", "k89")
ARMY = os.path.join(ROOT, "assets", "allies", "army_vehicles.glb")
OUT = os.path.join(ROOT, "assets", "hive")
GLB = os.path.join(OUT, "hive_wrecks.glb")
BLEND = os.path.join(OUT, "src", "hive_wrecks.blend")

# --- palette ---------------------------------------------------------------------------------------------------------
# (Blender's frame from here on: x right, y = Godot -z (the FRONT), z up. The exporter turns it back.)
PAL = []  # linear colours; faces carry an index ("paint")
_PAL_KEY = {}


def pid(c):
    k = tuple(round(x, 3) for x in c[:3])
    if k not in _PAL_KEY:
        _PAL_KEY[k] = len(PAL)
        PAL.append(k)
    return _PAL_KEY[k]


def hexc(h):
    return srgb(tuple(int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5)))


TORN = pid(srgb((0.13, 0.11, 0.095)))  # (a cut's fill: the torn inside, charred)
SOOT = srgb((0.035, 0.032, 0.03))
SOOT_B = srgb((0.11, 0.08, 0.06))
RUST = srgb((0.36, 0.18, 0.08))
ASH = srgb((0.43, 0.42, 0.40))
# The Kagerou's stock paint (scripts/livery.gd KAGEROU; mech_v3.gd plates() maps the suffixes).
K_MAIN = hexc("#6a7eae")
K_TRIM = hexc("#2a2e38")
K_FRAME = hexc("#363940")
K_COLS = {"lt": K_MAIN, "dk": K_TRIM, "fr": K_FRAME, "groove": hexc("#24262b"), "intake": hexc("#1a1c21"),
          "slot": hexc("#141519"), "bay": hexc("#0d0e10"), "nose": hexc("#20232b"), "glow": hexc("#1a1c21"),
          "amber": hexc("#3a2a14"), "lamp": hexc("#4a4740"), "hazard": hexc("#6e5a1c"), "red": hexc("#6a1a16")}

# --- the Kagerou's parts ---------------------------------------------------------------------------------------------
GROUPS = {"torso": ["torso", "hatch", "door", "bdoorl", "bdoorr"], "head": ["head"], "padl": ["padl"],
          "padr": ["padr"], "arml": ["arml"], "armr": ["armr"], "forel": ["forel", "fistl"],
          "forer": ["forer", "fistr"], "hips": ["hips", "hipf", "hipb", "tasl", "tasr"], "thighl": ["thighl"],
          "thighr": ["thighr"], "shinl": ["shinl"], "shinr": ["shinr"], "footl": ["footl"], "footr": ["footr"],
          "unitl": ["unitl"], "unitr": ["unitr"]}
PARENT = {"head": "torso", "padl": "torso", "padr": "torso", "arml": "torso", "armr": "torso", "hips": "torso",
          "forel": "arml", "forer": "armr", "thighl": "hips", "thighr": "hips", "unitl": "hips", "unitr": "hips",
          "shinl": "thighl", "shinr": "thighr", "footl": "shinl", "footr": "shinr"}
# Each group's decimation target (tris) at kit scale 1: the whole machine ~2,200 (the head kept dense: its fin
# and ear pods are the Kagerou's read).
TARGET = {"torso": 480, "head": 240, "padl": 90, "padr": 90, "arml": 90, "armr": 90, "forel": 100, "forer": 100,
          "hips": 120, "thighl": 70, "thighr": 70, "shinl": 110, "shinr": 110, "footl": 110, "footr": 110,
          "unitl": 110, "unitr": 110}
UNIT_AT = {"unitl": Vector((-2.2, -1.8, -0.1)), "unitr": Vector((2.2, -1.8, -0.1))}  # (MechModel.RIG "unit", hips
UNIT_PITCH = 35.0  # frame -> torso frame); the exhaust pitched down this much


def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def load_k89_full():
    """{group: (bmesh in the rest torso frame, the group's pivot)} at full detail; faces carry "paint"."""
    obs = import_glb(os.path.join(K89, "k89_torso.glb")) + import_glb(os.path.join(K89, "k89_jump_plain.glb"))
    out = {}
    for g, members in GROUPS.items():
        bm = bmesh.new()
        lay = bm.faces.layers.int.new("paint")
        pivot = None
        for ob in obs:
            if ob.type != "MESH" or "_" not in ob.name:
                continue
            part, suf = ob.name.split("_", 1)
            suf = suf.split(".")[0]
            if part not in members:
                continue
            if pivot is None or part == members[0]:
                pivot = ob.matrix_world.translation.copy()
            mw = ob.matrix_world.copy()
            if g in UNIT_AT:
                mw = Matrix.Translation(UNIT_AT[g]) @ Euler((math.radians(UNIT_PITCH), 0, 0)).to_matrix().to_4x4() @ mw
                pivot = UNIT_AT[g].copy()
            tmp = bmesh.new()
            tmp.from_mesh(ob.data)
            tmp.transform(mw)
            p = pid(K_COLS.get(suf, K_TRIM))
            off = len(bm.verts)
            vs = [bm.verts.new(v.co) for v in tmp.verts]
            for f in tmp.faces:
                try:
                    nf = bm.faces.new([vs[v.index] for v in f.verts])
                    nf[lay] = p
                except ValueError:
                    pass
            tmp.free()
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        out[g] = [bm, pivot if pivot is not None else Vector()]
    for ob in obs:
        bpy.data.objects.remove(ob)
    return out


def tri_count(bm):
    return sum(len(f.verts) - 2 for f in bm.faces)


def to_mesh(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    return me


def decimate(bm, target, name="dec"):
    """A copy of bm collapsed to ~target tris (the Decimate modifier); "paint" carried over by nearest face."""
    n = tri_count(bm)
    if n <= target:
        return bm.copy()
    me = to_mesh(bm, name)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    md = ob.modifiers.new("d", "DECIMATE")
    md.decimate_type = "COLLAPSE"
    md.ratio = max(0.01, target / n)
    md.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    out = bmesh.new()
    out.from_mesh(me2)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    bpy.data.meshes.remove(me2)
    transfer_paint(bm, out)
    return out


def remesh(bm, voxel):
    """A voxel remesh of bm (one closed skin: the far LOD's start), "paint" carried over by nearest face."""
    me = to_mesh(bm, "rm")
    ob = bpy.data.objects.new("rm", me)
    bpy.context.scene.collection.objects.link(ob)
    md = ob.modifiers.new("r", "REMESH")
    md.mode = "VOXEL"
    md.voxel_size = voxel
    md.adaptivity = 0.0
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    out = bmesh.new()
    out.from_mesh(me2)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    bpy.data.meshes.remove(me2)
    out.faces.layers.int.new("paint")
    transfer_paint(bm, out)
    return out


def transfer_paint(src, dst):
    """Each of dst's faces takes the paint of src's nearest face (to its centre)."""
    src.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(src)
    ls = src.faces.layers.int.get("paint")
    ld = dst.faces.layers.int.get("paint") or dst.faces.layers.int.new("paint")
    for f in dst.faces:
        hit = tree.find_nearest(f.calc_center_median())
        f[ld] = src.faces[hit[2]][ls] if hit[2] is not None else TORN


_KIT = {}
MIN_SHELL = 0.9  # m: the plates' detail shells smaller than this (bolts, vents, lamps, slots) are dropped
SHELL_MIN_TRIS = 10


def shells(bm):
    """bm's connected pieces: [[face, ...], ...]."""
    seen, out = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        stack, comp = [f], []
        seen.add(f)
        while stack:
            x = stack.pop()
            comp.append(x)
            for e in x.edges:
                for y in e.link_faces:
                    if y not in seen:
                        seen.add(y)
                        stack.append(y)
        out.append(comp)
    return out


def sub_bm(faces, ls):
    """A new bmesh of these faces (with their paint, read through the layer ls)."""
    out = bmesh.new()
    lay = out.faces.layers.int.new("paint")
    vmap = {}
    for f in faces:
        vs = []
        for v in f.verts:
            if v not in vmap:
                vmap[v] = out.verts.new(v.co)
            vs.append(vmap[v])
        try:
            nf = out.faces.new(vs)
            nf[lay] = f[ls]
        except ValueError:
            pass
    return out


def diag(faces):
    vs = {v for f in faces for v in f.verts}
    lo = [min(v.co[i] for v in vs) for i in range(3)]
    hi = [max(v.co[i] for v in vs) for i in range(3)]
    return math.dist(lo, hi)


def decimate_shells(bm, target, name):
    """Each plate (connected piece) decimated on its own, the group's target shared by size (diagonal squared),
    never under SHELL_MIN_TRIS: chunky plates, not the slivers a whole-group collapse leaves; the small detail
    shells dropped."""
    ls = bm.faces.layers.int.get("paint")
    parts = [(diag(c), c) for c in shells(bm)]
    parts = [p for p in parts if p[0] >= MIN_SHELL] or sorted(parts, key=lambda p: -p[0])[:1]
    w = sum(d * d for d, c in parts)
    out = bmesh.new()
    out.faces.layers.int.new("paint")
    for d, c in parts:
        n = sum(len(f.verts) - 2 for f in c)
        t = max(SHELL_MIN_TRIS, int(target * d * d / w))
        sb = sub_bm(c, ls)
        if n > t:
            db = decimate(sb, t, name)
            sb.free()
            sb = db
        merge_into(out, sb)
        sb.free()
    return out


def kit(scale):
    """The Kagerou's groups decimated (TARGET x scale), cached: {group: [bmesh, pivot]}."""
    scale = round(scale, 3)
    if scale not in _KIT:
        if "full" not in _KIT:
            _KIT["full"] = load_k89_full()
            print("k89 full detail:", {g: tri_count(b) for g, (b, p) in _KIT["full"].items()})
        _KIT[scale] = {g: [decimate_shells(b, int(TARGET[g] * scale), g), p] for g, (b, p) in _KIT["full"].items()}
    return _KIT[scale]


# --- damage ---------------------------------------------------------------------------------------------------------

def cut(bm, co, no, rng, jag=0.35):
    """Tear bm off along a plane: everything on no's side goes, the hole is filled (TORN) and the edge jagged."""
    co, no = Vector(co), Vector(no).normalized()
    res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4, plane_co=co,
                                 plane_no=no, clear_outer=True)
    cut_v = [g for g in res["geom_cut"] if isinstance(g, bmesh.types.BMVert) and g.is_valid]
    edges = [e for e in bm.edges if e.is_boundary and all(v in set(cut_v) for v in e.verts)]
    lay = bm.faces.layers.int.get("paint")
    if edges:
        fill = bmesh.ops.holes_fill(bm, edges=edges, sides=0)["faces"]
        tri = bmesh.ops.triangulate(bm, faces=fill)["faces"]
        for f in tri:
            f[lay] = TORN
    # jag: the cut's points pushed in and out along the plane, and a little across it (a ragged rim)
    t = Vector((1, 0, 0)) if abs(no.x) < 0.9 else Vector((0, 1, 0))
    u = no.cross(t).normalized()
    w = no.cross(u)
    for v in cut_v:
        if v.is_valid:
            v.co += no * rng.uniform(-jag, jag * 0.4) - no * jag * 0.5 + (u * rng.uniform(-1, 1) + w * rng.uniform(-1, 1)) * jag * 0.25


def crumple(bm, amp, freq, seed, centre=None, radius=None):
    """Noise displacement (by position: shells that touch move together). Within radius of centre if given."""
    off = Vector((seed * 7.31, seed * 3.17, seed * 5.53))
    for v in bm.verts:
        k = 1.0
        if centre is not None:
            d = (v.co - Vector(centre)).length
            if d > radius:
                continue
            k = 1.0 - d / radius
        v.co += noise.noise_vector(v.co * freq + off) * amp * k


def dent(bm, centre, radius, depth, direction):
    """Push a round dent: points within radius moved along direction, most at the centre."""
    c, d = Vector(centre), Vector(direction).normalized()
    for v in bm.verts:
        r = (v.co - c).length
        if r < radius:
            v.co += d * depth * (1.0 - (r / radius) ** 2)


def bend(bm, co, axis, along, angle):
    """Bend the part beyond the plane through co (normal along) about an axis through co, more the further out."""
    co, axis, along = Vector(co), Vector(axis).normalized(), Vector(along).normalized()
    for v in bm.verts:
        s = (v.co - co).dot(along)
        if s > 0:
            a = math.radians(angle) * min(1.0, s / 3.0)
            v.co = co + Matrix.Rotation(a, 3, axis) @ (v.co - co)


def stave(bm, rng, n, depth=0.25):
    """Missing / stove-in panels: n faces pushed in along their normals, recoloured as the torn inside."""
    lay = bm.faces.layers.int.get("paint")
    bm.faces.ensure_lookup_table()
    cand = [f for f in bm.faces if f.calc_area() > 0.15]
    for f in rng.sample(cand, min(n, len(cand))):
        nrm = f.normal.copy()
        for v in f.verts:
            v.co -= nrm * depth * rng.uniform(0.6, 1.2)
        f[lay] = TORN


def xform(bm, m):
    bm.transform(m)


def R(x=0.0, y=0.0, z=0.0, order="XYZ"):
    return Euler((math.radians(x), math.radians(y), math.radians(z)), order).to_matrix().to_4x4()


def T(v):
    return Matrix.Translation(Vector(v))


def pose_tsf(groups, rot, cuts, rng, scale=1.0, damage=None):
    """The chosen groups posed and joined into one bmesh (rest torso frame, posed): rot {group: 4x4 about its
    pivot}, cuts {group: [(co, no), ...]} in the rest frame, damage {group: fn(bm)} before posing."""
    K = kit(scale)
    world = {}

    def wm(g):
        if g in world:
            return world[g]
        piv = K[g][1]
        local = T(piv) @ rot.get(g, Matrix.Identity(4)) @ T(-piv)
        m = (wm(PARENT[g]) if g in PARENT else Matrix.Identity(4)) @ local
        world[g] = m
        return m
    out = bmesh.new()
    lay = out.faces.layers.int.new("paint")
    for g in groups:
        b = K[g][0].copy()
        for co, no in cuts.get(g, []):
            cut(b, co, no, rng)
        if damage and g in damage:
            damage[g](b)
        b.transform(wm(g))
        merge_into(out, b)
        b.free()
    return out


def merge_into(dst, src):
    ls = src.faces.layers.int.get("paint")
    ld = dst.faces.layers.int.get("paint") or dst.faces.layers.int.new("paint")
    vs = [dst.verts.new(v.co) for v in src.verts]
    src.verts.index_update()
    for f in src.faces:
        try:
            nf = dst.faces.new([vs[v.index] for v in f.verts])
            nf[ld] = f[ls] if ls is not None else TORN
        except ValueError:
            pass


def settle(bm, sink, floor=-0.6, fixed=None, zmin=None):
    """Rest it on the ground: its lowest point (or zmin: the part it rests on) sink m under y 0, everything below
    floor cut away; centred on its footprint. Returns the offsets (dz, cx, cy); fixed: replay those instead (a far
    LOD built alongside)."""
    if fixed is not None:
        dz, cx, cy = fixed
        bm.transform(T((-cx, -cy, dz)))
        if floor is not None:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4,
                                   plane_co=(0, 0, floor), plane_no=(0, 0, -1), clear_outer=True)
        return fixed
    if zmin is None:
        zmin = min(v.co.z for v in bm.verts)
    dz = -zmin - sink
    bm.transform(T((0, 0, dz)))
    if floor is not None and min(v.co.z for v in bm.verts) < floor:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4, plane_co=(0, 0, floor),
                               plane_no=(0, 0, -1), clear_outer=True)
    vs = [v.co for v in bm.verts if v.co.z > -0.05] or [v.co for v in bm.verts]
    cx = (min(p.x for p in vs) + max(p.x for p in vs)) * 0.5
    cy = (min(p.y for p in vs) + max(p.y for p in vs)) * 0.5
    bm.transform(T((-cx, -cy, 0)))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    for f in [f for f in bm.faces if f.calc_area() < 1e-7]:
        bm.faces.remove(f)
    return dz, cx, cy


# --- burning ---------------------------------------------------------------------------------------------------------

def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def scorch(bm, seed, burn=0.55, keep=0.4):
    """Per corner colours from the paint, burnt: soot blotches (black-brown), rust on torn edges and steep faces,
    ash on the tops; keep: how much paint survives where the soot noise is low. Returns [(face, [rgb per loop])]."""
    lay = bm.faces.layers.int.get("paint")
    rng = random.Random(seed)
    o1 = Vector((seed * 1.7, seed * 2.3, seed * 0.9))
    o2 = Vector((seed * 4.1, seed * 0.3, seed * 3.3))
    cols = []
    for f in bm.faces:
        base = tuple(x * 0.82 for x in mix(PAL[f[lay]], ASH, 0.12))  # (the paint dulled by the heat)
        torn = f[lay] == TORN
        jit = rng.uniform(0.85, 1.12)
        fs = rng.uniform(-0.18, 0.18)
        nz = f.normal.z
        fc = []
        for lp in f.loops:
            p = lp.vert.co
            n1 = noise.noise(p * 0.22 + o1)  # big blotches
            n2 = noise.noise(p * 0.9 + o2)  # fine grain
            s = burn + n1 * 1.1 + n2 * 0.35 + fs  # soot amount
            if n1 < -keep:
                s *= 0.4  # (a patch of paint survives)
            s = max(0.3, s)
            c = mix(base, mix(SOOT, SOOT_B, 0.5 + 0.5 * n2), s * 0.95)
            r = 0.5 + 0.8 * noise.noise(p * 0.5 + o2 * 1.3) - 0.3
            if torn:
                c = mix(c, RUST, 0.35 + 0.5 * max(0.0, r))
            elif abs(nz) < 0.5:
                c = mix(c, RUST, max(0.0, r) * 0.45)
            if nz > 0.55:
                c = mix(c, ASH, max(0.0, n2 + 0.2) * 0.5)
            fc.append(tuple(x * jit for x in c))
        cols.append(fc)
    return cols


def build(bm, name, cols=None, face_cols=None):
    """bm -> a flat-shaded mesh object with a COLOR (float, corner) attribute "Col"."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    me.validate()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    i = 0
    for k, poly in enumerate(me.polygons):
        for j, li in enumerate(poly.loop_indices):
            c = cols[k][j] if cols is not None else face_cols[k]
            ca.data[li].color = (c[0], c[1], c[2], 1.0)
            i += 1
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = me.color_attributes.find("Col")
    for p in me.polygons:
        p.use_smooth = False
    for a in [a for a in me.attributes if a.name == "paint"]:
        me.attributes.remove(a)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def fill_budget(bm, budget):
    """Cut through the biggest faces while the budget has room (the soot's blotches and dents need points)."""
    for area in (12.0, 8.0, 5.0, 3.5, 2.5, 1.8, 1.3, 1.0, 0.75):
        trial = bm.copy()
        subdivide_big(trial, area)
        if tri_count(trial) > budget:
            trial.free()
            break
        bm.free()
        bm = trial
    return bm


def finish(bm, name, budget, seed, burn=0.55, far_target=None, voxel=0.3, redo=None, scale=1.0, far_bm=None):
    """Over the budget: rebuilt from a coarser kit (redo(scale)) or else decimated; spare room filled with cuts
    (fill_budget); then burnt, built, and its far LOD made (far_bm, else a voxel remesh of it decimated)."""
    n = tri_count(bm)
    if n > budget and redo is not None and scale > 0.3:
        bm.free()
        return redo(scale * min(0.95, budget / n))
    print("  %s: kit scale %.2f" % (name, scale))
    if tri_count(bm) > budget:
        b2 = decimate(bm, int(budget * 0.97), name)
        bm.free()
        bm = b2
    bm = fill_budget(bm, budget)
    bm.normal_update()
    cols = scorch(bm, seed, burn)
    near = build(bm, name, cols)
    # far: collapsed, each face the average of the near face nearest it
    nt = tri_count(bm)
    ft = far_target or max(80, min(250, int(nt * 0.1)))
    if far_bm is not None:
        fb = far_bm
        if tri_count(fb) > ft:
            fb = decimate(far_bm, ft, name + "_far")
            far_bm.free()
    else:
        rb = remesh(bm, voxel)
        fb = decimate(rb, ft, name + "_far")
        rb.free()
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    avg = [tuple(sum(c[i] for c in fc) / len(fc) for i in range(3)) for fc in cols]
    fcols = []
    for f in fb.faces:
        hit = tree.find_nearest(f.calc_center_median())
        fcols.append(avg[hit[2]] if hit[2] is not None else PAL[TORN])
    far = build(fb, name + "_far", face_cols=fcols)
    bm.free()
    fb.free()
    return near, far


# --- the TSF wrecks --------------------------------------------------------------------------------------------------
# (rest torso frame, Blender axes: x the machine's right, y its FRONT, z up; the waist joint at 0, the shoulders
# at z 3.9, the hip joints at z -0.9, the knees -5.3, the ankles -9.9, the soles -11.1)

def wreck_tsf_torso(scale=1.4, seed=11):
    rng = random.Random(seed)
    groups = ["torso", "head", "padl", "padr", "arml", "armr", "forer", "hips", "thighl", "thighr", "unitl"]
    # (joint senses, rest frame: R(x) on a limb hanging down: + swings it forward; elbows and hips flex +, knees -;
    # R(0, y): + swings a limb to -x, i.e. the left limbs out)
    rot = {"head": R(28, 0, -32),  # thrown back, turned
           "armr": R(-6, -75, 0), "forer": R(14, 0, -20),  # the right arm flung out, bent
           "arml": R(-10, 48, 0), "padl": R(0, 18, 0),  # the left arm torn off half way, its stump out
           "hips": R(-8, 0, 0), "thighl": R(14, 18, 0), "thighr": R(-4, -20, 0),  # thigh stubs, splayed
           "unitl": R(-20, 0, -12)}
    cuts = {"arml": [((-3.0, 0, 2.0), (0.15, 0.2, -1))],  # the left upper arm torn half way
            "thighl": [((-1.4, 0, -3.4), (0, 0.15, -1))], "thighr": [((1.4, 0, -2.8), (0.1, -0.15, -1))]}

    def torso_dmg(b):
        crumple(b, 0.1, 0.4, seed)
        dent(b, (-1.0, 1.7, 3.0), 1.5, 0.65, (0.3, -1, -0.2))  # the chest stove in
        dent(b, (1.3, 1.3, 1.0), 1.0, 0.4, (-0.3, -1, 0.1))
        stave(b, rng, 4, 0.3)
    dmg = {"torso": torso_dmg, "head": lambda b: dent(b, (0.7, 0.8, 5.5), 0.7, 0.3, (-1, -0.3, 0)),
           "padr": lambda b: dent(b, (3.9, 0.3, 4.7), 1.1, 0.5, (-1, 0, -0.5)), "hips": lambda b: crumple(b, 0.1, 0.5, seed + 3),
           "forer": lambda b: dent(b, (3.6, 0.4, -1.0), 0.8, 0.3, (-1, 0, 0)),
           "unitl": lambda b: bend(b, (-2.2, -1.8, -0.1), (1, 0, 0), (0, -1, -0.3), 22)}
    bm = pose_tsf(groups, rot, cuts, rng, scale=scale, damage=dmg)
    # on its back (the chest up), rolled a little onto its left side
    bm.transform(R(0, -16, 18) @ R(92, 0, 0))
    settle(bm, 0.9)
    return finish(bm, "wreck_tsf_torso", 2450, seed, burn=0.9, redo=lambda s: wreck_tsf_torso(s, seed), scale=scale)


def wreck_tsf_down(scale=1.0, seed=12):
    rng = random.Random(seed)
    groups = [g for g in GROUPS if g != "footl"]
    rot = {"head": R(0, 0, -30),
           "armr": R(-128, -10, 0), "forer": R(38, 0, 0),  # reaching up (face down, up is its back) and back
           "arml": R(0, 70, 0),  # the left arm out to the side, its forearm torn off
           "hips": R(6, 0, 0), "thighl": R(-4, 24, 0), "thighr": R(10, -22, 0),  # splayed
           "shinl": R(-20, 0, 0), "shinr": R(-62, 0, 0), "footr": R(25, 0, 0),  # the right shin bent up in the air
           "unitl": R(-15, 0, 15), "unitr": R(25, 0, -30)}
    cuts = {"forel": [((-3.0, 0, -0.6), (0, 0.1, -1))],  # the left forearm torn off below the elbow
            "shinl": [((-1.4, 0, -8.4), (0, -0.25, -1))]}  # the left shin snapped above the ankle (no foot)

    def torso_dmg(b):
        crumple(b, 0.1, 0.4, seed)
        dent(b, (0.8, -2.4, 2.4), 1.4, 0.6, (0, 1, 0))  # the pack stove in
        stave(b, rng, 4, 0.3)
    dmg = {"torso": torso_dmg, "hips": lambda b: crumple(b, 0.1, 0.5, seed + 1),
           "shinr": lambda b: dent(b, (1.6, 0.8, -7.0), 0.9, 0.4, (0, -1, 0)),
           "unitr": lambda b: bend(b, (2.2, -1.8, -0.1), (1, 0, 0), (0, -1, -0.3), -30),
           "padl": lambda b: dent(b, (-3.9, 0.3, 4.7), 1.1, 0.5, (1, 0, -0.5))}
    bm = pose_tsf(groups, rot, cuts, rng, scale=scale, damage=dmg)
    # face down, nose-first: the chest and head dug into the ground, the hips and legs lying out behind
    bm.transform(R(0, 0, 14) @ R(0, 8, 0) @ R(-99, 0, 0))
    settle(bm, 1.6)
    return finish(bm, "wreck_tsf_down", 2450, seed, burn=0.8, redo=lambda s: wreck_tsf_down(s, seed), scale=scale)


def wreck_tsf_kneel(scale=1.15, seed=13):
    rng = random.Random(seed)
    groups = ["torso", "head", "padl", "padr", "arml", "armr", "forel", "hips", "thighl", "thighr", "unitl", "unitr"]
    rot = {"hips": R(28, 0, -4), "thighl": R(-46, 0, -6), "thighr": R(-38, 0, 8),  # (the thighs back to near upright)
           "head": R(-42, 0, 14),  # bowed
           "arml": R(8, 0, -8), "forel": R(-18, 0, 0), "armr": R(14, 0, 10),
           "unitl": R(-30, 0, 0), "unitr": R(-45, 0, 0), "padl": R(-6, 0, 0)}
    rot["torso"] = Matrix.Identity(4)
    cuts = {"thighl": [((-1.4, 0, -5.0), (0, 0.15, -1))], "thighr": [((1.4, 0, -4.9), (0, -0.1, -1))],
            "armr": [((3.0, 0, 1.4), (0.15, 0.1, -1))]}  # the right arm gone at the elbow

    def torso_dmg(b):
        crumple(b, 0.1, 0.4, seed)
        dent(b, (0.5, 2.2, 2.0), 1.5, 0.75, (-0.2, -1, 0))  # the chest caved in (the hit that killed it)
        stave(b, rng, 4, 0.3)
    dmg = {"torso": torso_dmg, "padr": lambda b: dent(b, (3.6, 0.6, 4.6), 1.0, 0.5, (-1, -0.4, -0.3)),
           "head": lambda b: crumple(b, 0.05, 0.8, seed + 1), "unitr": lambda b: bend(b, (2.2, -1.8, -0.1), (0, 0, 1), (0, -1, -0.3), 20),
           "thighl": lambda b: crumple(b, 0.1, 0.5, seed + 2), "thighr": lambda b: crumple(b, 0.1, 0.5, seed + 3)}
    bm = pose_tsf(groups, rot, cuts, rng, scale=scale, damage=dmg)
    # the whole machine leant forward (slumped), a lean to its right
    bm.transform(R(-14, 6, 0))
    settle(bm, 0.5)
    return finish(bm, "wreck_tsf_kneel", 2450, seed, burn=0.8, redo=lambda s: wreck_tsf_kneel(s, seed), scale=scale)


def wreck_tsf_arm(scale=3.6, seed=14):
    rng = random.Random(seed)
    rot = {"forer": R(-55, 0, 0)}  # bent at the elbow
    cuts = {"armr": [((3.0, 0, 3.3), (0.2, 0.3, 1))]}  # torn out at the shoulder
    dmg = {"armr": lambda b: crumple(b, 0.18, 1.0, seed), "forer": lambda b: (crumple(b, 0.14, 1.1, seed + 1), dent(b, (3.6, 0.2, -1.0), 0.7, 0.3, (-1, 0, 0)))}
    bm = pose_tsf(["armr", "forer"], rot, cuts, rng, scale=scale, damage=dmg)
    bm.transform(R(0, 80, 0) @ R(-82, 0, 0))  # lying along the ground, on its side
    settle(bm, 0.35)
    return finish(bm, "wreck_tsf_arm", 880, seed, burn=0.9, redo=lambda s: wreck_tsf_arm(s, seed), scale=scale)


def wreck_tsf_leg(scale=2.4, seed=15):
    rng = random.Random(seed)
    rot = {"shinl": R(48, 0, 0), "footl": R(-25, 0, 8)}
    cuts = {"thighl": [((-1.4, 0, -2.6), (0.1, -0.2, 1))]}  # torn through the thigh
    dmg = {"thighl": lambda b: crumple(b, 0.22, 0.9, seed), "shinl": lambda b: (crumple(b, 0.15, 0.9, seed + 1), dent(b, (-1.4, 1.2, -7.2), 1.0, 0.4, (0, -1, 0))),
           "footl": lambda b: crumple(b, 0.12, 1.2, seed + 2)}
    bm = pose_tsf(["thighl", "shinl", "footl"], rot, cuts, rng, scale=scale, damage=dmg)
    bm.transform(R(0, 0, 25) @ R(0, 88, 0) @ R(-90, 0, 0))  # on its side, the knee bent
    settle(bm, 0.4)
    return finish(bm, "wreck_tsf_leg", 880, seed, burn=0.9, redo=lambda s: wreck_tsf_leg(s, seed), scale=scale)


# --- the vehicles ----------------------------------------------------------------------------------------------------
PIVOTS = {"mbt": ((0, 1.62, -0.25), (0, 0.5, -2.0)), "ifv": ((-0.2, 2.05, -0.7), (0, 0.38, -1.05))}  # (ally_meshes.gd,
# Godot frame: turret_at in the hull, gun_at in the turret)
DARK = pid(srgb((0.06, 0.06, 0.055)))


def G(v):
    """A Godot-frame point in Blender's frame."""
    return Vector((v[0], -v[2], v[1]))


_ARMY = {}


def army_part(name):
    """army_vehicles.glb's object as a bmesh with "paint" (the face's average vertex colour); the decals' overlay
    quads (a face with another just behind it) dropped, or blacked if big (the windscreens, the grilles: burnt
    out); holes filled (the hulls' left-out bottoms and the wheels' inner sides: a wreck shows them)."""
    if not _ARMY:
        for ob in import_glb(ARMY):
            if ob.type == "MESH":
                _ARMY[ob.name.split(".")[0]] = ob
    ob = _ARMY[name]
    me = ob.data
    ca = me.color_attributes[0]
    bm = bmesh.new()
    lay = bm.faces.layers.int.new("paint")
    vs = [bm.verts.new(ob.matrix_world @ v.co) for v in me.vertices]
    for p in me.polygons:
        li = list(p.loop_indices)
        if ca.domain == "CORNER":
            cs = [ca.data[i].color for i in li]
        else:
            cs = [ca.data[me.loops[i].vertex_index].color for i in li]
        c = tuple(sum(x[k] for x in cs) / len(cs) for k in range(3))
        try:
            f = bm.faces.new([vs[i] for i in p.vertices])
        except ValueError:
            continue
        f[lay] = pid(c)
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    drop = []
    for f in bm.faces:
        c, n = f.calc_center_median(), f.normal
        hit = tree.ray_cast(c - n * 0.001, -n, 0.03)
        if hit[2] is not None and hit[2] != f.index:
            if f.calc_area() < 0.6:
                drop.append(f)
            else:
                f[lay] = DARK
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    edges = [e for e in bm.edges if e.is_boundary]
    if edges:
        for f in bmesh.ops.holes_fill(bm, edges=edges, sides=0)["faces"]:
            f[lay] = DARK
    return bm


def subdivide_big(bm, area=2.0):
    """One cut through the big faces' edges (room for dents, crumpling and the soot's blotches); the new faces
    keep their face's paint."""
    lay = bm.faces.layers.int.get("paint")
    big = set()
    for f in bm.faces:
        if f.calc_area() > area:
            big.update(f.edges)
    if big:
        old = bm.copy()
        bmesh.ops.subdivide_edges(bm, edges=list(big), cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        transfer_paint(old, bm)
        old.free()


def char_disc(bm, c, r, n=8):
    """A charred disc (the open turret ring) on a hull top, Blender frame, facing up."""
    lay = bm.faces.layers.int.get("paint")
    vs = [bm.verts.new(Vector(c) + Vector((math.cos(a) * r, math.sin(a) * r, 0.02)))
          for a in [k * math.tau / n for k in range(n)]]
    f = bm.faces.new(vs)
    f[lay] = DARK


def vehicle(name, budget, seed, burn, steps):
    """steps(far) -> a settled bmesh (far: from the army's _far parts, its settle replayed from the near's)."""
    near, fixed = steps(False, None)
    far, _ = steps(True, fixed)
    return finish(near, name, budget, seed, burn=burn, far_bm=far)


def wreck_tank(seed=21):
    def steps(far, fixed):
        rng = random.Random(seed)
        sfx = "_far" if far else ""
        hull, tur, gun = army_part("mbt_hull" + sfx), army_part("mbt_turret" + sfx), army_part("mbt_gun" + sfx)
        ta, ga = G(PIVOTS["mbt"][0]), G(PIVOTS["mbt"][1])
        # the gun on the turret, drooped, bent half way down the barrel
        gun.transform(R(-14, 0, 6))
        bend(gun, (0, 3.0, 0), (1, 0, 0.2), (0, 1, 0), -16)
        gun.transform(T(ga))
        merge_into(tur, gun)
        if not far:
            subdivide_big(tur, 1.2)
            subdivide_big(hull, 2.0)
        crumple(tur, 0.1, 0.8, seed)
        dent(tur, (-1.0, 1.0, 0.6), 1.0, 0.35, (1, 0, -0.3))
        # the hull: the left track's run sagging (the road wheels gone), a dent in the glacis, the deck warped
        crumple(hull, 0.1, 0.7, seed + 1)
        dent(hull, (0.6, 3.8, 1.2), 1.2, 0.4, (0, -1, -0.3))
        for v in hull.verts:
            if v.co.x < -1.0:
                v.co.z -= 0.25 * max(0.0, (v.co.x + 1.0) / -1.0) * (0.6 + 0.4 * math.sin(v.co.y * 0.9))
        char_disc(hull, (ta.x, ta.y, ta.z), 1.15)
        if not far:
            stave(hull, rng, 3, 0.15)
        # the hull canted (the sagging track), resting on its tracks
        hull.transform(R(-1.5, 2.5, 0))
        zh = min(v.co.z for v in hull.verts)
        # the turret blown off: upside down and canted, lying beside the hull, its gun dug into the ground
        tur.transform(T((4.6, -1.2, 1.25)) @ R(0, 152, -38))
        merge_into(hull, tur)
        return hull, settle(hull, 0.15, fixed=fixed, zmin=zh)
    return vehicle("wreck_tank", 980, seed, 0.75, steps)


def wreck_ifv(seed=22):
    def steps(far, fixed):
        rng = random.Random(seed)
        sfx = "_far" if far else ""
        hull, tur, gun = army_part("ifv_hull" + sfx), army_part("ifv_turret" + sfx), army_part("ifv_gun" + sfx)
        ta, ga = G(PIVOTS["ifv"][0]), G(PIVOTS["ifv"][1])
        gun.transform(R(-10, 0, 0))
        bend(gun, (0, 1.2, 0), (1, 0, 0), (0, 1, 0), -12)
        gun.transform(T(ga))
        merge_into(tur, gun)
        if not far:
            subdivide_big(tur, 1.0)
            subdivide_big(hull, 1.6)
            subdivide_big(hull, 1.6)
        tur.transform(T(ta) @ R(-4, 3, 32))  # skewed on its ring
        crumple(tur, 0.08, 1.0, seed)
        crumple(hull, 0.1, 0.7, seed + 1)
        dent(hull, (1.6, 0.4, 1.4), 1.3, 0.5, (-1, 0, 0))  # holed in the right side
        dent(hull, (-0.3, 3.3, 1.7), 1.0, 0.45, (0, -1, -0.4))  # the glacis
        dent(hull, (-1.6, -1.8, 1.6), 1.1, 0.4, (1, 0, -0.3))
        if not far:
            stave(hull, rng, 4, 0.15)
        merge_into(hull, tur)
        # slewed and nose-down into a crater
        hull.transform(R(-13, 5, 24))
        return hull, settle(hull, 1.0, fixed=fixed)
    return vehicle("wreck_ifv", 980, seed, 0.75, steps)


def wreck_truck(seed=23):
    def steps(far, fixed):
        rng = random.Random(seed)
        hull = army_part("truck_hull" + ("_far" if far else ""))
        if not far:
            subdivide_big(hull, 1.8)
        # the cab crushed (its roof stove in, the front bent), the tilt burnt down onto its hoops
        dent(hull, (0, 2.6, 2.9), 1.6, 0.6, (0.2, 0, -1))
        dent(hull, (0.8, 3.5, 1.6), 1.0, 0.4, (-0.3, -1, 0))
        for v in hull.verts:
            if v.co.z > 1.8 and v.co.y < 1.2:  # (the canvas: slumped between the hoops)
                v.co.z -= 0.35 * (0.5 + 0.5 * math.sin(v.co.y * 2.4)) * (v.co.z - 1.75) / 1.45
        crumple(hull, 0.1, 0.8, seed)
        if not far:
            stave(hull, rng, 4, 0.15)
        # on its left side, slewed
        hull.transform(R(0, 0, -30) @ R(0, -86, 0))
        return hull, settle(hull, 0.2, fixed=fixed)
    return vehicle("wreck_truck", 980, seed, 0.75, steps)


# --- build ----------------------------------------------------------------------------------------------------------

def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    clear_scene()
    for a in args:
        if a.startswith("kitshot="):  # (debug: the decimated kit, undamaged, at rest, beside the full detail)
            rng = random.Random(1)
            obs = []
            for sc_, x in (("full", 0), (1.0, 9), (0.6, 18)):
                if sc_ == "full":
                    kit(1.0)
                    K = _KIT["full"]
                else:
                    K = kit(sc_)
                b = bmesh.new()
                b.faces.layers.int.new("paint")
                for g in GROUPS:
                    merge_into(b, K[g][0])
                b.transform(T((x, 0, 0)))
                print("kit", sc_, tri_count(b))
                b.normal_update()
                obs.append(build(b, "kit_%s" % sc_, scorch(b, 1, burn=-2.0)))
            render([(o, o) for o in obs], a[8:], sheet=False)
            return
    builders = [wreck_tsf_torso, wreck_tsf_down, wreck_tsf_kneel, wreck_tsf_arm, wreck_tsf_leg, wreck_tank, wreck_ifv,
                wreck_truck]
    only = [a[5:].split(",") for a in args if a.startswith("only=")]  # (debug: only=wreck_tank,... no export)
    if only:
        builders = [f for f in builders if f.__name__ in only[0]]
    pairs = [f() for f in builders]
    for ob in list(_ARMY.values()):
        bpy.data.objects.remove(ob)
    _ARMY.clear()
    obs = [o for p in pairs for o in p]
    print("\n  %-18s %8s %8s %24s" % ("kind", "near", "far", "footprint x * z, height (m)"))
    for near, far in pairs:
        tn = sum(len(p.vertices) - 2 for p in near.data.polygons)
        tf = sum(len(p.vertices) - 2 for p in far.data.polygons)
        xs = [v.co.x for v in near.data.vertices]
        ys = [v.co.y for v in near.data.vertices]
        zs = [v.co.z for v in near.data.vertices]
        print("  %-18s %8d %8d %10.1f x %4.1f, %4.1f" % (near.name, tn, tf, max(xs) - min(xs), max(ys) - min(ys), max(zs)))
    if not only:
        os.makedirs(os.path.dirname(BLEND), exist_ok=True)
        L.export(obs, GLB)
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        print("HIVE WRECKS exported to", GLB)
    for a in args:
        if a.startswith("render="):
            render(pairs, a[7:])


def render(pairs, out, sheet=True):
    """Look-dev stills (Workbench, vertex colours) to the folder out: the near sheet, the far sheet, a close-up
    a kind."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX"
    sc.display.shading.show_shadows = True
    sc.display.shading.show_cavity = True
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.exposure = 1.3
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 1000
    sc.world = bpy.data.worlds.new("w") if sc.world is None else sc.world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 5000
    gme = bpy.data.meshes.new("ground")
    gme.from_pydata([(-400, -400, 0), (400, -400, 0), (400, 400, 0), (-400, 400, 0)], [], [(0, 1, 2, 3)])
    ga = gme.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in ga.data:
        d.color = (0.16, 0.14, 0.12, 1)
    ground = bpy.data.objects.new("ground", gme)
    sc.collection.objects.link(ground)
    allobs = [o for p in pairs for o in p]

    def shot(name, show, loc, target, lens=35):
        for ob in allobs:
            ob.hide_render = ob not in show
        cam.location = loc
        d = Vector(target) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = os.path.join(out, name + ".png")
        bpy.ops.render.render(write_still=True)
    # the sheet: 4 x 2, TSFs on the back row
    if not sheet:
        shot("kit", allobs, (14, 30, 4), (9, 0, -2), 30)
        shot("kit_back", allobs, (14, -30, 4), (9, 0, -2), 30)
        return
    for i, (near, far) in enumerate(pairs):
        x = (i % 4) * 26 - 39 if i < 4 else ((i - 4) % 4) * 26 - 39
        y = 14 if i < 4 else -14
        near.location = (x, y, 0)
        far.location = (x, y, 0)
    shot("sheet_near", [p[0] for p in pairs], (30, -72, 46), (0, 0, 0), 34)
    shot("sheet_far", [p[1] for p in pairs], (30, -72, 46), (0, 0, 0), 34)
    for near, far in pairs:
        loc = near.location.copy()
        for o in (near, far):
            o.location = (0, 0, 0)
        vs = [v.co for v in near.data.vertices]
        lo = Vector([min(p[i] for p in vs) for i in range(3)])
        hi = Vector([max(p[i] for p in vs) for i in range(3)])
        c = (lo + hi) * 0.5
        r = (hi - lo).length * 0.5
        for sfx, ob, dv in (("", near, (0.62, -0.62, 0.48)), ("_b", near, (-0.62, 0.62, 0.48)), ("_far", far, (0.62, -0.62, 0.48)), ("_low", near, (0.75, -0.66, 0.04))):
            d = Vector(dv).normalized() * r * 2.6
            shot(near.name + sfx, [ob], c + d, c, 35)
        for o in (near, far):
            o.location = loc

if __name__ == "__main__":
    main()
