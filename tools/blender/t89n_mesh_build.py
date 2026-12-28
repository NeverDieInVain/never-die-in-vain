# The Type-89 "t89n" body (docs/tsf_t89n_mesh.md): the Developer's Meshy model of the SIMPLIFIED design
# (models-inbox/t89n/t89-simplified-splitapart.fbx: 9 closed parts: torso with the shoulder units and the pelvis,
# head, the two shoulder caps, the waist core, each arm with its hand, each leg with its foot; not in git) as ONE
# SKINNED MESH of RIGID PIECES on the t89n skeleton (MechModel.RIG_T89N), its shape kept as Meshy made it.
#
#   blender -b --python tools/blender/t89n_mesh_build.py -- SPLIT.fbx OUT_DIR [--work=DIR] [--stage=all|reduce|rig]
#   (OUT_DIR: assets/tsf/t89n; --work: where the reduced and rigged .blends are kept between stages)
#
# reduce: the FBX into game space (pod tops at 19.2 m; Blender axes: x the machine's right, y its front, z up);
#         the shoulder units hollowed; each part CUT into its bones' pieces by booleans against clean cutters
#         (planes and boxes, the knee / elbow / ankle cylinders round each hinge: CUTS), so every piece is a closed
#         shell with flat caps on straight cut edges and an arc round each hinge; modelled joint parts (the drums on
#         the knee, elbow and ankle hinges, the hip balls) fill the joints. Each piece rebuilt on a grid (SHARP
#         octree: flat plates flat, hard edges hard; small specks dropped) and decimated to its share of T89N_TRIS
#         by area; the mid and far LODs from coarser VOXEL remeshes of the cut pieces.
# rig:    one bone per MechModel pivot that carries armour (plus MechT89N's: the shoulder units, hip guards,
#         front and rear skirts, toes, hands); every piece wholly on its bone (rigid: nothing bends or stretches).
#         Livery roles per plate (the surface split at its creases), the cut caps dark, AO per vertex; export:
#         OUT_DIR/t89n_skin.glb (the near, mid and far meshes on the armature) and OUT_DIR/rig.json.
import bpy, bmesh, sys, os, json, math
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
WORK = next((x[7:] for x in a if x.startswith("--work=")), OUT)
STAGE = next((x[8:] for x in a if x.startswith("--stage=")), "all")
os.makedirs(OUT, exist_ok=True)
os.makedirs(WORK, exist_ok=True)
REDUCED = os.path.join(WORK, "t89n_reduced.blend")
RIGGED = os.path.join(WORK, "t89n_rigged.blend")

POD_TOP = 19.2  # m: the shoulder pods' tops (the scale every t89n measurement uses)
TOTAL = int(os.environ.get("T89N_TRIS", "12000"))  # (the cut pieces; the drums and hubs add ~2k)
MID = int(os.environ.get("T89N_MID", "5000"))
FAR = int(os.environ.get("T89N_FAR", "2200"))
RAW_MAX = 200000  # (the raw parts pre-decimated to this before the booleans: they are remeshed after anyway)

# Meshy's parts (FBX object -> name). Meshy's model faces -Y with its right on -X; it is turned to face +Y.
PARTS = {"model_part0": "torso", "model_part1": "arm_r", "model_part8": "arm_l", "model_part2": "leg_r",
         "model_part6": "leg_l", "model_part3": "cap_r", "model_part7": "cap_l", "model_part4": "head",
         "model_part5": "waist"}

# --- The joints (game space, Blender axes; metres; the right side, the left mirrored), measured off the
# model's own joint drums (grid renders and cross-sections: the shoulder cap's drum, the elbow's ring, the
# ankle's through-drum, the toe cap's seam); the knee at the kneecap block's level.
J = {
    "hips": Vector((0.0, 0.0, 12.45)),  # (MechModel's hips node: the hip joints 0.5 m under it)
    "waist": Vector((0.0, -0.1, 13.9)),  # the narrow waist core between the chest and the pelvis
    "neck": Vector((0.0, 0.1, 16.6)),
    "hipj": Vector((1.5, 0.0, 11.95)),
    "knee": Vector((2.34, -0.3, 7.1)),  # (the thigh's rounded end, centred at 8.2, gave a 3.85 m thigh on a 6.6 m shin)
    "ankle": Vector((3.39, -1.13, 1.75)),  # the drum through the foot's cuff (caps on both faces)
    "ball": Vector((3.39, 0.42, 0.35)),  # the toe cap's hinge, on the sole at its seam
    "shoulder": Vector((2.6, -0.55, 16.9)),  # the shoulder cap's drum (the upper arm's axis runs up into it)
    "elbow": Vector((4.0, -0.5, 13.85)),  # the elbow's ring
    "wrist": Vector((5.2, -0.4, 10.55)),
    "grip": Vector((5.35, -0.3, 9.95)),  # the palm (MechModel's rifle node)
    "guard": Vector((1.5, 0.0, 11.95)),  # the hip guard's hinge (at the hip joint: it wraps the thigh's top)
    "skirt": Vector((0.0, 1.3, 13.1)),  # the front skirt's hinge, along its top edge
    "rskirt": Vector((0.0, -1.3, 12.7)),  # the rear skirt's hinge, along its top edge
    "hatch": Vector((0.0, 1.2, 16.2)),  # the chest hatch's hinge, along its top edge
}
if os.environ.get("T89N_J"):
    for k, v in json.loads(os.environ["T89N_J"]).items():
        J[k] = Vector(v)

# --- The cuts (right side; mirrored for the left). Planes are (point, normal): a region is where
# normal . (p - point) > 0; a cutter is the convex intersection of its planes.
BLOCK_X, BLOCK_Z = 2.12, 15.25  # the shoulder unit: outboard of x, above z (the torso part)
GUARD_X, GUARD_Z = 1.27, 13.55  # the hip guards: outboard of x, below z
SKIRT = (0.82, 0.8, 13.45)  # the front skirt: |x| under, y ahead of, z under
RSKIRT = (0.85, -0.95, 12.65)  # the rear skirt (the tail plate over the seat): |x| under, y behind, z under
FOOT_Z = 2.72  # the foot's cuff: under this, rising 0.1 m a metre forward
# Holes round the hinges (radius; m) and the modelled drums filling them (radius, overhang past the limb's sides).
KNEE_R, ELBOW_R, ANKLE_R = 0.7, 0.44, 0.56
KNEE_ARC, ANKLE_ARC = 1.2, 1.05  # the arcs round the knee and ankle hinges (the thigh's / shin's lower edges)
# The drums' visible faces (radius, a hub's radius; m): smaller than the knee's hole (a hub, not a centrepiece), a
# big disc at the ankle as the reference's; an octagon, its rim chamfered, the hub standing proud of it.
DRUM_FACE = {"kdrum": (0.5, 0.22), "edrum": (0.36, 0.17), "adrum": (0.62, 0.26)}
HUB_OVER = 0.06  # m the hub stands proud of the face
DRUM_INSET = 0.1  # m the drum's faces sit inside the limb's sides (the Developer: never outside the silhouette; the armour overlaps them)
HATCH = (1.15, 1.0, 14.3, 16.2)  # the chest hatch (the breastplate block): |x| under, y ahead of, z between
DRUM_OVER = 0.04  # m a drum's face stands proud of its core's end (both inside the limb's sides: DRUM_INSET)
HIP_BALL = (0.62, 1.1)  # radius, length along x
CLEAR = 0.02  # m between a hole and its drum
SPECK = 60
SHARE_BOOST = {"head": 1.4, "hand": 0.4}  # (budget by area, times this)
LOD_VOX = {"mid": 0.08, "far": 0.16}
REMESH_SMALL = {"head": 0.022, "cap": 0.03, "waist": 0.03, "hand": 0.03}  # voxel (manifold: the octree's pinches stopped decimation short)


def mirror(v):
    return Vector((-v.x, v.y, v.z))


def sj(name, sd):
    return J[name] if sd == "r" else mirror(J[name])


def sp(planes, sd):
    """Planes on a side (the left mirrored)."""
    return [(p, n) if sd == "r" else (mirror(p), mirror(n)) for p, n in planes]


def log(*x):
    print("P", *x, flush=True)


def kind(n):
    return n.split("_")[0].split(".")[0]


# The pieces and their bones (piece name: bone). The name's kind decides the remesh and the budget.
def piece_bone(n):
    k = kind(n)
    sd = n[-1] if n[-2:] in ("_l", "_r") else ""
    return {"cap": "block_" + sd, "waist": "hips", "kdrum": "leg_" + sd, "hball": "leg_" + sd, "edrum": "arm_" + sd,
            "adrum": "foot_" + sd, "chest": "torso", "khub": "leg_" + sd, "ehub": "arm_" + sd, "ahub": "foot_" + sd}.get(k, n)


# ------------------------------------------------------------------------------------------------
def stage_reduce():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SRC)
    objs = {}
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            bpy.data.objects.remove(o)
            continue
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix()
        objs[o.name] = o
    allv = [v.co for o in objs.values() for v in o.data.vertices]
    zmin = min(v.z for v in allv)
    hw = max(abs(v.x) for v in allv)
    podtop = max(v.z for v in allv if abs(v.x) > 0.52 * hw)
    k = POD_TOP / (podtop - zmin)
    cx = 0.5 * (min(v.x for v in allv) + max(v.x for v in allv))
    log("scale", k)
    M = Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Scale(k, 4) @ Matrix.Translation(Vector((-cx, 0, -zmin)))
    named = {}
    for n, o in objs.items():
        o.data.transform(M)
        o.name = PARTS[n]
        o.data.name = o.name
        if len(o.data.polygons) > RAW_MAX:
            decimate(o, RAW_MAX)
        named[o.name] = o
    if HOLLOW:
        hollow(named["torso"])  # (on Meshy's own closed shell: the remesh keeps the cavity)
    pieces = cut_all(named)  # name -> (object, [cut planes], [cut cylinders])
    joint_parts(pieces)
    for n, (o, planes, cyls) in pieces.items():
        o["cuts"] = json.dumps({"planes": [[list(p), list(nn)] for p, nn in planes], "cyls": [[list(c), list(ax), r] for c, ax, r in cyls]})
    area = {n: sum(p.area for p in o.data.polygons) * SHARE_BOOST.get(kind(n), 1.0) for n, (o, _, _) in pieces.items() if not kind(n).endswith("drum") and not kind(n).endswith("hub") and kind(n) != "hball"}
    atot = sum(area.values())
    for n, (o, planes, cyls) in list(pieces.items()):
        if n not in area:
            for lvl in ("near", "mid", "far"):  # (the modelled parts: already low; one copy a level)
                c = o.copy()
                c.data = o.data.copy()
                c.name = c.data.name = n + "." + lvl
                bpy.context.scene.collection.objects.link(c)
            bpy.data.objects.remove(o)
            continue
        budget = max(int(TOTAL * area[n] / atot), 120)
        raw = o
        raw.name = n + ".raw"
        for lvl in ("near", "mid", "far"):
            c = raw.copy()
            c.data = raw.data.copy()
            c.name = c.data.name = n + "." + lvl
            bpy.context.scene.collection.objects.link(c)
            if lvl == "near":
                if kind(n) in REMESH_SMALL:
                    remesh(c, "voxel", REMESH_SMALL[kind(n)])
                else:
                    remesh(c, "sharp", 8)
                triangulate(c.data)
                decimate(c, budget)
            else:
                remesh(c, "voxel", LOD_VOX[lvl] * (0.5 if kind(n) in REMESH_SMALL else 1.0))
                triangulate(c.data)
                decimate(c, max(int(budget * (MID if lvl == "mid" else FAR) / TOTAL), 24))
            if n == "block_r" and HOLLOW and lvl != "far":
                pod_drums(c, 1)
            if n == "block_l" and HOLLOW and lvl != "far":
                pod_drums(c, -1)
        log("piece", n, "tris", len(bpy.data.objects[n + ".near"].data.polygons), "of", budget)
    bpy.ops.wm.save_as_mainfile(filepath=REDUCED)


# --- Cutting --------------------------------------------------------------------------------------
def convex(planes, name="cutter"):
    """A closed convex cutter: a big cube cut down by the planes (the region normal . (p - point) > 0)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=80.0, matrix=Matrix.Translation(Vector((0, 0, 10))))
    for p, n in planes:
        r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=p, plane_no=n, clear_inner=True)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def cylinder(c, axis, r, length, seg=24, name="cyl"):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=length, matrix=Matrix.Translation(c) @ rot)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def boolean(o, cutter, op):
    """o (in place) = o INTERSECT / DIFFERENCE cutter (exact). False (o kept) if the result came out empty."""
    keep = o.data.copy()
    n0 = len(o.data.polygons)
    for solver in ('EXACT', 'FLOAT'):  # (the exact solver now and then loses a mirrored part: the fast one as a fallback)
        mod = o.modifiers.new("b", 'BOOLEAN')
        mod.operation = op
        mod.object = cutter
        mod.solver = solver
        if solver == 'EXACT':
            mod.use_hole_tolerant = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier="b")
        n1 = len(o.data.polygons)
        ok = n1 >= 4 and (op != 'DIFFERENCE' or n1 > 0.2 * n0)
        log("bool", o.name, op, solver, n0, "->", n1, "" if ok else "(rejected)")
        if ok:
            bpy.data.meshes.remove(keep)
            return True
        o.data = keep.copy()
    if op == 'INTERSECT':
        o.data = bpy.data.meshes.new(o.name)  # (nothing there: an empty piece, dropped later)
    bpy.data.meshes.remove(keep)
    return False


def split(part, planes, name):
    """part -> (piece = part inside the planes' region, part = the rest); both closed, the cut faces flat."""
    cut = convex(planes, "cut_" + name)
    piece = part.copy()
    piece.data = part.data.copy()
    piece.name = piece.data.name = name
    bpy.context.scene.collection.objects.link(piece)
    boolean(piece, cut, 'INTERSECT')
    boolean(part, cut, 'DIFFERENCE')
    bpy.data.objects.remove(cut)
    return piece


def arc_split(part, planes, c, axis, r, name):
    """part -> (piece = part inside the planes' region, plus the part of a cylinder of radius r round the hinge
    on the far side; part = the rest): the cut is the plane, and round the hinge an arc (the rest's edge concave,
    the piece's a convex cradle that turns inside it)."""
    cut = convex(planes, "cut_" + name)
    cy = cylinder(c, axis, r, 12.0, seg=32, name="arc_" + name)
    a_ = part.copy()
    a_.data = part.data.copy()
    a_.name = a_.data.name = name
    bpy.context.scene.collection.objects.link(a_)
    boolean(a_, cut, 'INTERSECT')  # (the piece's side of the plane)
    b_ = part.copy()
    b_.data = part.data.copy()
    b_.name = b_.data.name = name + "_arc"
    bpy.context.scene.collection.objects.link(b_)
    boolean(b_, cut, 'DIFFERENCE')
    boolean(b_, cy, 'INTERSECT')  # (the cradle: inside the arc, on the far side)
    boolean(part, cut, 'DIFFERENCE')
    boolean(part, cy, 'DIFFERENCE')  # (the rest: the arc taken out of its edge)
    bpy.data.objects.remove(cut)
    bpy.data.objects.remove(cy)
    bpy.ops.object.select_all(action='DESELECT')
    a_.select_set(True)
    b_.select_set(True)
    bpy.context.view_layer.objects.active = a_
    bpy.ops.object.join()
    return a_


def drill(o, c, axis, r):
    cy = cylinder(c, axis, r + CLEAR, 12.0, name="hole")
    boolean(o, cy, 'DIFFERENCE')
    bpy.data.objects.remove(cy)


Z = Vector((0, 0, 1))
X = Vector((1, 0, 0))


def hinge_axis(at, to):
    """A limb's hinge axis: x square to the limb (MechModel bends knees and elbows about the node's X)."""
    y = (at - to).normalized()
    return (X - y * y.x).normalized()


def cut_all(named):
    P = {}  # name -> (object, planes, cyls)
    # The torso: the shoulder units, the hip guards, the skirts, then the chest above the waist; the rest the hips.
    t = named["torso"]
    for sd in "rl":
        s = 1 if sd == "r" else -1
        pl = sp([(Vector((BLOCK_X, 0, 0)), X), (Vector((0, 0, BLOCK_Z)), Z)], sd)
        P["block_" + sd] = (split(t, pl, "block_" + sd), pl, [])
    for sd in "rl":
        pl = sp([(Vector((GUARD_X, 0, 0)), X), (Vector((0, 0, GUARD_Z)), -Z)], sd)
        P["guard_" + sd] = (split(t, pl, "guard_" + sd), pl, [])
    pl = [(Vector((SKIRT[0], 0, 0)), -X), (Vector((-SKIRT[0], 0, 0)), X), (Vector((0, SKIRT[1], 0)), Vector((0, 1, 0))), (Vector((0, 0, SKIRT[2])), -Z)]
    P["skirt"] = (split(t, pl, "skirt"), pl, [])
    pl = [(Vector((RSKIRT[0], 0, 0)), -X), (Vector((-RSKIRT[0], 0, 0)), X), (Vector((0, RSKIRT[1], 0)), Vector((0, -1, 0))), (Vector((0, 0, RSKIRT[2])), -Z)]
    P["rskirt"] = (split(t, pl, "rskirt"), pl, [])
    pl = [(J["waist"], Z)]
    P["chest"] = (split(t, pl, "chest"), pl, [])
    pl = [(Vector((HATCH[0], 0, 0)), -X), (Vector((-HATCH[0], 0, 0)), X), (Vector((0, HATCH[1], 0)), Vector((0, 1, 0))),
          (Vector((0, 0, HATCH[2])), Z), (Vector((0, 0, HATCH[3])), -Z)]
    P["hatch"] = (split(P["chest"][0], pl, "hatch"), pl, [])
    P["chest"] = (P["chest"][0], P["chest"][1] + pl, [])
    t.name = t.data.name = "hips"
    allp = [pp for n in ("block_r", "block_l", "guard_r", "guard_l", "skirt", "rskirt") for pp in P[n][1]] + [(J["waist"], Z)]
    P["hips"] = (t, allp, [])
    for n in ("head", "waist", "cap_r", "cap_l"):
        P[n] = (named[n], [], [])
    for sd in "rl":
        # The hand: its own piece, cut square to the forearm at the wrist.
        arm = named["arm_" + sd]
        sh, el, wr, gp = sj("shoulder", sd), sj("elbow", sd), sj("wrist", sd), sj("grip", sd)
        d = (wr - el).normalized()
        pl = [(wr, d)]
        P["hand_" + sd] = (split(arm, pl, "hand_" + sd), pl, [])
        # The upper arm above the elbow (square to the upper arm), the forearm below; the elbow drilled for its drum.
        pl_e = [(el, (sh - el).normalized())]
        up = split(arm, pl_e, "arm_" + sd)
        arm.name = arm.data.name = "fore_" + sd
        ax = hinge_axis(el, gp)
        for o in (up, arm):
            drill(o, el, ax, ELBOW_R)
        cy = [(el, ax, ELBOW_R + CLEAR)]
        P["arm_" + sd] = (up, pl_e, cy)
        P["fore_" + sd] = (arm, pl_e + pl, cy)
        # The leg: the foot under its cuff (the toe cap ahead of its seam), the thigh above the knee, the shin between;
        # the knee and the ankle drilled for their drums.
        leg = named["leg_" + sd]
        an, bl, kn, hp = sj("ankle", sd), sj("ball", sd), sj("knee", sd), sj("hipj", sd)
        kax = hinge_axis(kn, an)
        aax = X
        # (each joint's cut: a plane, and round the hinge an arc: the upper piece's edge concave, the lower's top a
        # matching convex cradle turning inside it; clean arcs, no shards)
        pl_f = [(Vector((0, an.y, FOOT_Z)), Vector((0, 0.1, -1)).normalized())]
        foot = arc_split(leg, pl_f, an, aax, ANKLE_ARC, "foot_" + sd)
        pl_t = [(Vector((0, bl.y, 0.45)), Vector((0, 1, -0.55)).normalized()), (Vector((0, 0, 1.35)), -Z)]
        toe = split(foot, pl_t, "toe_" + sd)
        pl_k = [(kn, -Z)]
        shin = arc_split(leg, pl_k, kn, kax, KNEE_ARC, "shin_" + sd)
        thigh = leg
        thigh.name = thigh.data.name = "leg_" + sd
        leg = shin
        for o in (thigh, leg):
            drill(o, kn, kax, KNEE_R)
        for o in (leg, foot):
            drill(o, an, aax, ANKLE_R)
        P["leg_" + sd] = (thigh, pl_k, [(kn, kax, KNEE_R + CLEAR), (kn, kax, KNEE_ARC)])
        P["shin_" + sd] = (leg, pl_k + pl_f, [(kn, kax, KNEE_R + CLEAR), (an, aax, ANKLE_R + CLEAR), (kn, kax, KNEE_ARC), (an, aax, ANKLE_ARC)])
        P["foot_" + sd] = (foot, pl_f + pl_t, [(an, aax, ANKLE_R + CLEAR), (an, aax, ANKLE_ARC)])
        P["toe_" + sd] = (toe, pl_t, [])
    for n, (o, _, _) in P.items():
        log("cut", n, len(o.data.polygons))
    return P


def width_at(objs, c, axis, r):
    """The limb's sides along the hinge axis round its hole (its pieces' vertices in a ring r..r+0.6 m off the axis:
    the 10th and 90th percentiles, so a bulge elsewhere doesn't widen the drum past the side)."""
    ts = []
    for o in objs:
        for v in o.data.vertices:
            d = v.co - c
            t = d.dot(axis)
            if r < (d - axis * t).length < r + 0.6:
                ts.append(t)
    if len(ts) < 10:
        return (-0.8, 0.8)
    ts.sort()
    return ts[len(ts) // 10], ts[len(ts) * 9 // 10]


def octo(bm, c, axis, r, length, bevel=0.0):
    """An octagonal prism on the axis (its end rims chamfered by bevel m)."""
    rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
    g = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=r, radius2=r, depth=length, matrix=Matrix.Translation(c) @ rot)
    if bevel > 0.0:
        vs = set(g["verts"])
        es = [e for e in bm.edges if e.verts[0] in vs and e.verts[1] in vs and abs((e.verts[0].co - e.verts[1].co).normalized().dot(axis.normalized())) < 0.5]
        bmesh.ops.bevel(bm, geom=es, offset=bevel, segments=1, affect='EDGES', profile=0.5)


def joint_parts(P):
    """The modelled joint parts: on each knee, elbow and ankle hinge a drum filling the hole drilled for it (the
    joints' mid grey), its visible faces octagonal discs with chamfered rims standing DRUM_OVER proud of the shells
    on both faces, a hub cap HUB_OVER prouder (the armour's colour); a ball in each hip socket."""
    for sd in "rl":
        kn, an, el, gp = sj("knee", sd), sj("ankle", sd), sj("elbow", sd), sj("grip", sd)
        for nm, c, ax, r, objs in (("kdrum_" + sd, kn, hinge_axis(kn, an), KNEE_R, ["leg_" + sd, "shin_" + sd]),
                                   ("edrum_" + sd, el, hinge_axis(el, gp), ELBOW_R, ["arm_" + sd, "fore_" + sd]),
                                   ("adrum_" + sd, an, X, ANKLE_R, ["shin_" + sd, "foot_" + sd])):
            t0, t1 = width_at([P[o][0] for o in objs], c, ax, r)
            mid = c + ax * ((t0 + t1) / 2)
            w = max(t1 - t0 - 2 * DRUM_INSET, 0.4)
            rf, rh = DRUM_FACE[kind(nm)]
            me = bpy.data.meshes.new(nm)
            bm = bmesh.new()
            octo(bm, mid, ax, r, w)  # (the core, in the hole)
            for e in (-1, 1):
                octo(bm, mid + ax * (e * w / 2), ax, rf, 2 * DRUM_OVER, bevel=rf * 0.08)  # (the faces, proud of the shells)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            bm.to_mesh(me)
            bm.free()
            dr = bpy.data.objects.new(nm, me)
            bpy.context.scene.collection.objects.link(dr)
            P[nm] = (dr, [], [])
            hn = nm.replace("drum", "hub")
            me = bpy.data.meshes.new(hn)
            bm = bmesh.new()
            octo(bm, mid, ax, rh, w + 2 * (DRUM_OVER + HUB_OVER), bevel=rh * 0.15)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            bm.to_mesh(me)
            bm.free()
            hb = bpy.data.objects.new(hn, me)
            bpy.context.scene.collection.objects.link(hb)
            P[hn] = (hb, [], [])
            log("drum", nm, "core", r, "face", rf, "hub", rh, "width %.2f" % w)
        me = bpy.data.meshes.new("hball_" + sd)
        bm = bmesh.new()
        octo(bm, sj("hipj", sd), X, HIP_BALL[0], HIP_BALL[1])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        hb = bpy.data.objects.new("hball_" + sd, me)
        bpy.context.scene.collection.objects.link(hb)
        P["hball_" + sd] = (hb, [], [])


# The shoulder units hollowed as the figure kit's (art-inbox/kagerou/shoulderinside.png: a thick-walled shell open
# underneath its outer half, a dark interior with a drum inside): Meshy made them solid. A box carved up into each
# pod's outer underside (walls ~0.25 m front and back, ~0.3 m at the outer end, the roof 0.6 m), a drum inside.
HOLLOW = os.environ.get("T89N_HOLLOW", "1") == "1"
POD_CUT = ((4.45, 5.74), (-1.8, -0.62), (16.4, 18.6))  # x, y, z ranges (right side; m)
POD_DRUM = (Vector((5.1, -1.21, 18.0)), 0.36, 1.0)  # centre, radius, length along x
# ... and its outer end open (the Developer's pauldron reference, art-inbox/kagerou/pauldronreference.png: the pod's
# end an open box, a thick rim round a deep recess you look into): x from, to; y; z (right side; m).
POD_END = ((4.95, 7.0), (-1.83, -0.6), (17.3, 18.95))


def hollow(o):
    for sd, box in ((1, POD_CUT), (-1, POD_CUT), (1, POD_END), (-1, POD_END)):
        (x0, x1), (y0, y1), (z0, z1) = box
        bpy.ops.mesh.primitive_cube_add(size=1.0)
        cut = bpy.context.active_object
        cut.location = (sd * (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        cut.scale = (x1 - x0, y1 - y0, z1 - z0)
        boolean(o, cut, 'DIFFERENCE')
        bpy.data.objects.remove(cut)
    log("hollowed the shoulder units", o.name, len(o.data.polygons))


def pod_drums(o, sd):
    """The drum inside a hollow shoulder unit (added after the remesh, which drops loose pieces)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    c, r, ln = POD_DRUM
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=r, radius2=r, depth=ln,
                          matrix=Matrix.Translation(Vector((sd * c.x, c.y, c.z))) @ Matrix.Rotation(math.pi / 2, 4, 'Y'))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(o.data)
    bm.free()


def in_pod(c, grow=0.0):
    """Inside a shoulder unit's cavity (either side)."""
    for (x0, x1), (y0, y1), (z0, z1) in (POD_CUT, POD_END):
        if x0 - grow < abs(c.x) < x1 + grow and y0 - grow < c.y < y1 + grow and z0 - grow < c.z < z1 + grow:
            return True
    return False


def remesh(o, mode, arg):
    mod = o.modifiers.new("rm", 'REMESH')
    if mode == "sharp":
        mod.mode = 'SHARP'
        mod.octree_depth = arg
        mod.sharpness = 1.0
        mod.use_remove_disconnected = True  # (the booleans' stray slivers go)
        mod.threshold = 0.05
    else:
        mod.mode = 'VOXEL'
        mod.voxel_size = arg
        mod.adaptivity = 0.0
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="rm")


def triangulate(me):
    """Triangulated and cleaned: welded (the octree remesh leaves coincident vertices: non-manifold edges a
    quadric decimation will not collapse), loose specks (under SPECK faces) dropped."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.003)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.faces.ensure_lookup_table()
    seen = set()
    drop = []
    for f in bm.faces:
        if f.index in seen:
            continue
        st = [f]
        isl = [f]
        seen.add(f.index)
        while st:
            g = st.pop()
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
                        isl.append(h)
        if len(isl) < SPECK:
            drop += isl
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    nm = sum(1 for e in bm.edges if not e.is_manifold)
    bm.to_mesh(me)
    bm.free()
    return nm


def decimate(o, target):
    mod = o.modifiers.new("dec", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = min(1.0, target / max(len(o.data.polygons), 1))
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")


# ------------------------------------------------------------------------------------------------
# The skeleton: one bone per MechModel pivot that carries armour, plus MechT89N's own pivots (the shoulder
# units, the hip guards, the front and rear skirts, the toes) and the hands. Godot drives every bone from its pivot.
SEAM_DEG = float(os.environ.get("T89N_SEAM", "35"))  # creases sharper than this bound the plates (the livery roles)
SHARP_DEG = float(os.environ.get("T89N_SHARP", "22"))  # shading: sharp edges past this (flat faceted planes)
ROLE_KEYS = ["lt", "lo", "dk", "fr", "red", "glow", "jt"]  # (scripts/mech_t89n.gd; jt: the joints' mid grey)
LOWER = ("hips", "guard", "skirt", "rskirt", "leg", "shin", "foot", "toe")  # the two-tone's lower armour
DEEP_AO = float(os.environ.get("T89N_DEEP_AO", "0.12"))  # a plate this occluded (mean) is dark (only real recesses)
AO_DIST = float(os.environ.get("T89N_AO_DIST", "1.2"))  # m: the AO rays (local crevices, not the next limb)
CAP_TOL = 0.06  # m: a face this near a cut plane (and facing along it) or a hole's wall is a cut face
Yv = Vector((0, 1, 0))


def bones():
    """name -> (head, tail): the limb bones run joint to joint, the rest point up."""
    B = {"hips": (J["hips"], J["hips"] + Z * 0.8), "torso": (J["waist"], J["neck"]), "head": (J["neck"], J["neck"] + Z),
         "skirt": (J["skirt"], J["skirt"] + Z * 0.5), "rskirt": (J["rskirt"], J["rskirt"] + Z * 0.5),
         "hatch": (J["hatch"], J["hatch"] + Z * 0.5)}
    for sd in "lr":
        B["block_" + sd] = (sj("shoulder", sd), sj("shoulder", sd) + Z)
        B["arm_" + sd] = (sj("shoulder", sd), sj("elbow", sd))
        B["fore_" + sd] = (sj("elbow", sd), sj("wrist", sd))
        B["hand_" + sd] = (sj("wrist", sd), sj("grip", sd))
        B["guard_" + sd] = (sj("guard", sd), sj("guard", sd) + Z)
        B["leg_" + sd] = (sj("hipj", sd), sj("knee", sd))
        B["shin_" + sd] = (sj("knee", sd), sj("ankle", sd))
        B["foot_" + sd] = (sj("ankle", sd), sj("ankle", sd) + Yv)
        B["toe_" + sd] = (sj("ball", sd), sj("ball", sd) + Yv)
    return B


def parents():
    P = {"torso": "hips", "head": "torso", "skirt": "hips", "rskirt": "hips", "hatch": "torso"}
    for sd in "lr":
        P.update({"block_" + sd: "torso", "arm_" + sd: "torso", "fore_" + sd: "arm_" + sd, "hand_" + sd: "fore_" + sd,
                  "guard_" + sd: "hips", "leg_" + sd: "hips", "shin_" + sd: "leg_" + sd, "foot_" + sd: "shin_" + sd,
                  "toe_" + sd: "foot_" + sd})
    return P


def hemisphere(n=32):
    """Cosine-weighted directions about +Z (a fixed spiral: the same AO every build)."""
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        r = math.sqrt((i + 0.5) / n)
        t = i * ga
        out.append(Vector((r * math.cos(t), r * math.sin(t), math.sqrt(max(0.0, 1 - r * r)))))
    return out


def is_cut(f, cuts):
    c = f.calc_center_median()
    n = f.normal
    for p, nn in cuts["planes"]:
        p, nn = Vector(p), Vector(nn)
        if abs(nn.dot(c - p)) < CAP_TOL and abs(nn.dot(n)) > 0.85:
            return True
    for cc, ax, r in cuts["cyls"]:
        cc, ax = Vector(cc), Vector(ax)
        d = c - cc
        rad = d - ax * d.dot(ax)
        if abs(rad.length - r) < CAP_TOL * 2 and abs(n.dot(ax)) < 0.4:
            return True
    return False


def stage_rig():
    from mathutils.bvhtree import BVHTree
    bpy.ops.wm.open_mainfile(filepath=REDUCED)
    scn = bpy.context.scene
    names = sorted({o.name.rsplit(".", 1)[0] for o in bpy.data.objects if o.name.endswith(".near")})
    arm_data = bpy.data.armatures.new("t89n_rig")
    arm = bpy.data.objects.new("t89n_rig", arm_data)
    scn.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for bn, (hd, tl) in bones().items():
        eb = arm_data.edit_bones.new(bn)
        eb.head = hd
        eb.tail = tl
    # (The hierarchy is for posing previews in Blender only: Godot sets every bone's pose in the hips' frame.)
    for bn, pa in parents().items():
        arm_data.edit_bones[bn].parent = arm_data.edit_bones[pa]
    bpy.ops.object.mode_set(mode='OBJECT')
    hemi = hemisphere()
    stats = {}
    bl_names = list(bones().keys())
    for lvl in ("near", "mid", "far"):
        objs = []
        cuts = {}
        for n in names:
            o = bpy.data.objects[n + "." + lvl]
            me = o.data
            at = me.attributes.new("part", 'INT', 'FACE')
            at.data.foreach_set("value", [names.index(n)] * len(me.polygons))
            cuts[n] = json.loads(o.get("cuts", '{"planes": [], "cyls": []}'))
            objs.append(o)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
        ob = bpy.context.active_object
        ob.name = "t89n_" + lvl
        ob.data.name = ob.name
        me = ob.data
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bm.verts.ensure_lookup_table()
        pl = bm.faces.layers.int.get("part")
        fpart = [names[f[pl]] for f in bm.faces]
        fcut = [is_cut(f, cuts[fpart[f.index]]) for f in bm.faces]
        # Plates (the livery roles): the surface split at its creases, within a piece; cut faces apart.
        cos_seam = math.cos(math.radians(SEAM_DEG))
        patch = [-1] * len(bm.faces)
        np_ = 0
        for f in bm.faces:
            if patch[f.index] >= 0:
                continue
            st = [f]
            patch[f.index] = np_
            while st:
                g = st.pop()
                for e in g.edges:
                    for h in e.link_faces:
                        if patch[h.index] < 0 and fpart[h.index] == fpart[g.index] and fcut[h.index] == fcut[g.index] and g.normal.dot(h.normal) > cos_seam:
                            patch[h.index] = np_
                            st.append(h)
            np_ += 1
        bvh = BVHTree.FromBMesh(bm)
        ao = []
        for v in bm.verts:
            nn = v.normal
            if nn.length < 0.5:
                ao.append(1.0)
                continue
            q = nn.to_track_quat('Z', 'Y')
            o_ = v.co + nn * 0.04
            hit = 0
            for d in hemi:
                if bvh.ray_cast(o_, q @ d, AO_DIST)[0] is not None:
                    hit += 1
            ao.append(1.0 - hit / len(hemi))
        pao = [0.0] * np_
        parea = [0.0] * np_
        for f in bm.faces:
            a_ = f.calc_area()
            pao[patch[f.index]] += sum(ao[v.index] for v in f.verts) / len(f.verts) * a_
            parea[patch[f.index]] += a_
        froles = []
        for f in bm.faces:
            n = fpart[f.index]
            k = kind(n)
            i = patch[f.index]
            if k in ("kdrum", "edrum", "adrum", "hball"):
                r = 6  # (the modelled joint parts: the joints' mid grey, lit: a part, never a hole)
            elif k in ("khub", "ehub", "ahub"):
                r = 0  # (the hub caps: the armour's colour)
            elif fcut[f.index]:
                r = 1  # (a cut face: flat, the lower armour's tone: a bent joint opens onto solid faces, not a dark slash)
            elif k == "waist":
                r = 3
            elif k == "cap":
                r = 0  # (the shoulder caps: the armour's colour, as the design's)
            elif HOLLOW and k == "block" and in_pod(f.calc_center_median(), 0.03):
                r = 3  # (the shoulder unit's dark interior)
            elif parea[i] > 0 and pao[i] / parea[i] < DEEP_AO:
                r = 2
            else:
                r = 1 if piece_bone(n).split("_")[0] in LOWER else 0
            froles.append(r)
        log("roles", lvl, {ROLE_KEYS[r]: froles.count(r) for r in set(froles)}, "cut faces", sum(fcut))
        uvl = bm.loops.layers.uv.new("roles")
        for f in bm.faces:
            r = froles[f.index]
            for lp in f.loops:
                lp[uvl].uv = (r + 0.5, 0.65 + 0.35 * ao[lp.vert.index])  # (glTF flips v: Godot reads 1 - shade)
        vbone = [piece_bone(fpart[v.link_faces[0].index]) if v.link_faces else "hips" for v in bm.verts]
        bm.to_mesh(me)
        bm.free()
        for bn in bl_names:
            ob.vertex_groups.new(name=bn)
        for i, bn in enumerate(vbone):
            ob.vertex_groups[bn].add([i], 1.0, 'REPLACE')
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.set_sharp_from_angle(angle=math.radians(SHARP_DEG))
        mod = ob.modifiers.new("arm", 'ARMATURE')
        mod.object = arm
        ob.parent = arm
        stats[lvl] = len(me.polygons)
        log("rig", lvl, "tris", len(me.polygons), "pieces", len(names), "plates", np_)
    for o in list(bpy.data.objects):
        if o.name.endswith(".raw"):
            o.hide_render = True
    bpy.ops.wm.save_as_mainfile(filepath=RIGGED)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    for lvl in ("near", "mid", "far"):
        bpy.data.objects["t89n_" + lvl].select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "t89n_skin.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_materials="NONE", export_normals=True, export_texcoords=True,
                              export_apply=False, export_skins=True, export_animations=False, export_def_bones=False)
    # The joints for Godot (its axes: x right, y up, z back = Blender (x, z, -y)).
    g = lambda v: [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]
    js = {k: g(v) for k, v in J.items()}
    with open(os.path.join(OUT, "rig.json"), "w") as fh:
        json.dump({"joints": js, "tris": stats}, fh, indent=1)
    log("joints", json.dumps(js))


if STAGE in ("all", "reduce"):
    stage_reduce()
if STAGE in ("all", "rig"):
    stage_rig()
